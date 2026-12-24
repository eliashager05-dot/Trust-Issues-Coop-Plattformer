class_name Player
extends CharacterBody3D
## Movement and jumping for one character.
##
## Player does not move by itself. CoopSimulation calls apply_command(), lets the
## rope change the velocity, then calls move(), so the order is always the same.

signal jumped
signal landed(impact_speed: float)

## How long a pull from the rope still counts as "held up by the rope".
const ROPE_SUPPORT_TIME := 0.15

@export var display_name := "Player"
@export var settings: MovementSettings

## Pull of the rope during the last tick, as an acceleration in m/s².
var rope_pull := Vector3.ZERO

var _coyote_left := 0.0
var _jump_buffer_left := 0.0
var _rope_support_left := 0.0
var _wall_kick_cooldown_left := 0.0
var _can_cut_jump := false
var _wants_to_move := false

@onready var rope_anchor: Marker3D = $RopeAnchor


func apply_command(command: PlayerCommand, delta: float) -> void:
	_update_timers(command, delta)
	_wants_to_move = not command.move.is_zero_approx()
	if is_on_floor():
		_run_on_ground(command.move, delta)
	else:
		_steer_in_air(command.move, delta)
		velocity.y = maxf(velocity.y - settings.gravity * delta, -settings.max_fall_speed)
	_handle_jump(command)


## Adds a velocity change caused by the rope.
func apply_rope_impulse(impulse: Vector3, delta: float) -> void:
	velocity += impulse
	rope_pull = impulse / delta
	if not impulse.is_zero_approx():
		_rope_support_left = ROPE_SUPPORT_TIME


func move() -> void:
	_grip_ground()
	var was_on_floor := is_on_floor()
	var fall_speed := -velocity.y
	var velocity_before := velocity
	move_and_slide()
	_push_props(velocity_before)
	if is_on_floor() and not was_on_floor:
		landed.emit(maxf(fall_speed, 0.0))


func teleport(target: Transform3D) -> void:
	global_transform = target
	velocity = Vector3.ZERO
	rope_pull = Vector3.ZERO
	_coyote_left = 0.0
	_jump_buffer_left = 0.0
	_rope_support_left = 0.0
	_can_cut_jump = false
	reset_physics_interpolation()


func is_held_by_rope() -> bool:
	return _rope_support_left > 0.0 and not is_on_floor()


func _update_timers(command: PlayerCommand, delta: float) -> void:
	_coyote_left = settings.coyote_time if is_on_floor() else _coyote_left - delta
	_jump_buffer_left = (
		settings.jump_buffer_time if command.jump_pressed else _jump_buffer_left - delta
	)
	_rope_support_left -= delta
	_wall_kick_cooldown_left -= delta


func _run_on_ground(wish: Vector3, delta: float) -> void:
	var rate := settings.ground_friction if wish.is_zero_approx() else settings.ground_acceleration
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	flat = flat.move_toward(wish * settings.max_speed, rate * delta)
	velocity.x = flat.x
	velocity.z = flat.z


## Static friction: a player who stands still can hold a dangling partner without
## slowly sliding towards the edge. A hard yank still breaks the grip.
func _grip_ground() -> void:
	if _wants_to_move or not is_on_floor():
		return
	if Vector2(velocity.x, velocity.z).length() < settings.grip_speed:
		velocity.x = 0.0
		velocity.z = 0.0


## Steers without ever braking a player who is already faster than running speed,
## so the momentum of a swing survives letting go of the ground.
func _steer_in_air(wish: Vector3, delta: float) -> void:
	if wish.is_zero_approx():
		if is_held_by_rope():
			var keep := exp(-settings.swing_damping * delta)
			velocity.x *= keep
			velocity.z *= keep
		return
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var speed_limit := maxf(settings.max_speed, flat.length())
	flat = (flat + wish * settings.air_acceleration * delta).limit_length(speed_limit)
	velocity.x = flat.x
	velocity.z = flat.z


func _handle_jump(command: PlayerCommand) -> void:
	if _jump_buffer_left > 0.0:
		if _coyote_left > 0.0:
			_start_jump(settings.jump_speed)
		elif is_held_by_rope() and is_on_wall() and _wall_kick_cooldown_left <= 0.0:
			_wall_kick_cooldown_left = settings.wall_kick_cooldown
			_start_jump(settings.wall_kick_up_speed)
	if _can_cut_jump and not command.jump_held:
		_can_cut_jump = false
		if velocity.y > 0.0:
			velocity.y *= settings.short_hop_factor
	if velocity.y <= 0.0:
		_can_cut_jump = false


func _start_jump(speed: float) -> void:
	velocity.y = maxf(velocity.y, speed)
	_coyote_left = 0.0
	_jump_buffer_left = 0.0
	_can_cut_jump = true
	jumped.emit()


func _push_props(velocity_before: Vector3) -> void:
	for i in get_slide_collision_count():
		var collision := get_slide_collision(i)
		var prop := collision.get_collider() as RigidBody3D
		if prop == null:
			continue
		var direction := -collision.get_normal()
		var closing_speed := (velocity_before - prop.linear_velocity).dot(direction)
		# Standing on a prop must not hammer it into the ground.
		if closing_speed <= 0.0 or direction.y < -0.7:
			continue
		var offset := collision.get_position() - prop.global_position
		prop.apply_impulse(
			direction * closing_speed * settings.push_strength * get_physics_process_delta_time()
			* prop.mass, offset
		)
