class_name Player
extends CharacterBody3D
## Movement and jumping for one character.
##
## Player does not move by itself. CoopSimulation calls apply_command(), lets the
## rope change the velocity, then calls move(), so the order is always the same.

signal jumped
signal landed(impact_speed: float)
## Knocked over. Impact is the speed that did it, in m/s.
signal tumbled(impact_speed: float)
## Bounced off something while tumbling.
signal bumped(impact_speed: float)
## Back on their feet after a tumble.
signal recovered
signal ledge_grabbed
signal climbed

enum State { NORMAL, TUMBLING, HANGING, CLIMBING }

## How long a pull from the rope still counts as "held up by the rope".
const ROPE_SUPPORT_TIME := 0.15
const WORLD_LAYER := 1
const RADIUS := 0.4
## A tumbling player curls up into a ball of this height.
const TUMBLE_HEIGHT := 0.8
const MAX_CLIMB_TIME := 0.8

@export var display_name := "Player"
@export var settings: MovementSettings

## Pull of the rope during the last tick, as an acceleration in m/s².
var rope_pull := Vector3.ZERO
var state := State.NORMAL
## True while the player hauls in the rope.
var is_pulling := false
## Horizontal direction from a hanging player into the wall.
var ledge_direction := Vector3.ZERO
## What the player landed on or walked onto in the last tick, or null.
var floor_body: Node3D

var _coyote_left := 0.0
var _jump_buffer_left := 0.0
var _rope_support_left := 0.0
var _wall_kick_cooldown_left := 0.0
var _can_cut_jump := false
var _wants_to_move := false
var _tumble_time := 0.0
var _tumble_grace_left := 0.0
var _ledge_point := Vector3.ZERO
## The thing the ledge belongs to, which may move, and the point in its space.
var _ledge_body: Node3D
var _ledge_local := Vector3.ZERO
var _ledge_cooldown_left := 0.0
var _climb_time := 0.0
var _standing_height := 0.0

@onready var _collider: CollisionShape3D = $CollisionShape3D
@onready var rope_anchor: Marker3D = $RopeAnchor


func _ready() -> void:
	# Each player changes size on their own.
	_collider.shape = _collider.shape.duplicate()
	_standing_height = (_collider.shape as CapsuleShape3D).height


func apply_command(command: PlayerCommand, delta: float) -> void:
	_update_timers(command, delta)
	_wants_to_move = not command.move.is_zero_approx()
	is_pulling = command.pull_held and state != State.TUMBLING and state != State.CLIMBING
	match state:
		State.NORMAL:
			_apply_normal(command, delta)
		State.TUMBLING:
			_apply_tumble(command, delta)
		State.HANGING:
			_apply_hang(command)
		State.CLIMBING:
			_apply_climb(delta)


func _apply_normal(command: PlayerCommand, delta: float) -> void:
	if is_on_floor():
		_run_on_ground(command.move, delta)
	else:
		_steer_in_air(command.move, delta)
		velocity.y = maxf(velocity.y - settings.gravity * delta, -settings.max_fall_speed)
	_handle_jump(command)
	if velocity.y < -settings.tumble_fall_speed:
		tumble(-velocity.y)
	else:
		_try_grab_ledge(command.move)


## Adds a velocity change caused by the rope.
func apply_rope_impulse(impulse: Vector3, delta: float) -> void:
	velocity += impulse
	rope_pull = impulse / delta
	if not impulse.is_zero_approx():
		_rope_support_left = ROPE_SUPPORT_TIME


func move() -> void:
	floor_body = null
	if state == State.HANGING or state == State.CLIMBING:
		_move_on_ledge()
		return
	_grip_ground()
	var was_on_floor := is_on_floor()
	var fall_speed := -velocity.y
	var velocity_before := velocity
	move_and_slide()
	velocity = velocity.limit_length(settings.max_flung_speed)
	_push_props(velocity_before)
	_find_floor()
	if state == State.TUMBLING:
		_bounce(velocity_before)
	elif is_on_floor() and not was_on_floor:
		_land(maxf(fall_speed, 0.0))


## Knocks the player over. They lose control and bounce around until they get up.
func tumble(impact_speed: float) -> void:
	if state == State.TUMBLING or _tumble_grace_left > 0.0:
		return
	state = State.TUMBLING
	is_pulling = false
	_tumble_time = 0.0
	_can_cut_jump = false
	_set_height(TUMBLE_HEIGHT)
	tumbled.emit(impact_speed)


## Hit by something big. Returns false if the player is already down.
func knock(new_velocity: Vector3) -> bool:
	if state == State.TUMBLING or _tumble_grace_left > 0.0:
		return false
	velocity = new_velocity
	tumble(new_velocity.length())
	return true


## Thrown into the air by a bounce pad.
func launch(up_speed: float) -> void:
	velocity.y = up_speed
	_coyote_left = 0.0
	_can_cut_jump = false
	floor_body = null


func get_height() -> float:
	return (_collider.shape as CapsuleShape3D).height


## The rope just went tight. Bracing players hold on, everyone else may go flying.
func take_yank(strength: float) -> void:
	if is_pulling and is_on_floor():
		return
	var steady := is_on_floor() and not _wants_to_move
	var limit := settings.tumble_yank_standing if steady else settings.tumble_yank_moving
	if strength > limit:
		tumble(strength)


func teleport(target: Transform3D) -> void:
	global_transform = target
	velocity = Vector3.ZERO
	rope_pull = Vector3.ZERO
	_coyote_left = 0.0
	_jump_buffer_left = 0.0
	_rope_support_left = 0.0
	_can_cut_jump = false
	_tumble_grace_left = 0.0
	_ledge_cooldown_left = 0.0
	is_pulling = false
	state = State.NORMAL
	_set_height(_standing_height)
	reset_physics_interpolation()


## Everything a machine needs to know to continue this player's movement.
func save_state() -> Array:
	return [
		global_position, velocity, state, _ledge_point, ledge_direction, _tumble_time, _climb_time
	]


## Takes over what the player is doing. Position and velocity are left alone,
## because those get corrected smoothly.
func load_state(saved: Array) -> void:
	var new_state: State = saved[2]
	if new_state == State.TUMBLING:
		_tumble_grace_left = 0.0
		tumble((saved[1] as Vector3).length())
	elif state == State.TUMBLING:
		_set_height(_standing_height)
	state = new_state
	if _ledge_point.distance_to(saved[3]) > 0.5:
		# Not the ledge this machine knows about.
		_ledge_body = null
	_ledge_point = saved[3]
	ledge_direction = saved[4]
	_tumble_time = saved[5]
	_climb_time = saved[6]


func is_held_by_rope() -> bool:
	return _rope_support_left > 0.0 and not is_on_floor()


func _update_timers(command: PlayerCommand, delta: float) -> void:
	_coyote_left = settings.coyote_time if is_on_floor() else _coyote_left - delta
	_jump_buffer_left = (
		settings.jump_buffer_time if command.jump_pressed else _jump_buffer_left - delta
	)
	_rope_support_left -= delta
	_wall_kick_cooldown_left -= delta
	_tumble_grace_left -= delta
	_ledge_cooldown_left -= delta


func _run_on_ground(wish: Vector3, delta: float) -> void:
	var rate := settings.ground_friction if wish.is_zero_approx() else settings.ground_acceleration
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	flat = flat.move_toward(wish * settings.max_speed, rate * delta)
	velocity.x = flat.x
	velocity.z = flat.z


## Static friction: a player who stands still can hold a dangling partner without
## slowly sliding towards the edge. A hard yank still breaks the grip.
func _grip_ground() -> void:
	if _wants_to_move or not is_on_floor() or state != State.NORMAL:
		return
	var grip := settings.brace_grip_speed if is_pulling else settings.grip_speed
	if Vector2(velocity.x, velocity.z).length() < grip:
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
	var top_speed := settings.swing_max_speed if is_held_by_rope() else settings.max_speed
	var speed_limit := maxf(top_speed, flat.length())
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


func _find_floor() -> void:
	if not is_on_floor():
		return
	for i in get_slide_collision_count():
		if get_slide_collision(i).get_normal().y > 0.7:
			floor_body = get_slide_collision(i).get_collider() as Node3D


func _land(impact_speed: float) -> void:
	landed.emit(impact_speed)
	if impact_speed > settings.tumble_head_bonk_speed:
		for i in get_slide_collision_count():
			var victim := get_slide_collision(i).get_collider() as Player
			if victim:
				victim.tumble(impact_speed)
	if impact_speed > settings.tumble_landing_speed:
		tumble(impact_speed)


func _apply_tumble(command: PlayerCommand, delta: float) -> void:
	_tumble_time += delta
	if command.jump_pressed:
		_tumble_time += settings.tumble_mash_bonus
	velocity.y = maxf(velocity.y - settings.gravity * delta, -settings.max_fall_speed)
	if is_on_floor():
		var flat := Vector3(velocity.x, 0.0, velocity.z)
		flat = flat.move_toward(Vector3.ZERO, settings.tumble_friction * delta)
		velocity.x = flat.x
		velocity.z = flat.z
	if _can_get_up():
		state = State.NORMAL
		_set_height(_standing_height)
		_jump_buffer_left = 0.0
		_tumble_grace_left = settings.tumble_grace
		recovered.emit()


func _can_get_up() -> bool:
	if _tumble_time < settings.tumble_min_time:
		return false
	var supported := is_on_floor() or is_held_by_rope()
	if not supported or (velocity.length() > 2.5 and _tumble_time < settings.tumble_max_time):
		return false
	# Not under something low.
	return not test_move(global_transform, Vector3.UP * (_standing_height - TUMBLE_HEIGHT))


func _bounce(velocity_before: Vector3) -> void:
	for i in get_slide_collision_count():
		var normal := get_slide_collision(i).get_normal()
		var impact := -velocity_before.dot(normal)
		if impact > 3.0:
			velocity += normal * impact * settings.tumble_bounce
			bumped.emit(impact)
			return


## The capsule always stands on the player's origin.
func _set_height(height: float) -> void:
	(_collider.shape as CapsuleShape3D).height = height
	_collider.position.y = height * 0.5


## Catches an edge in front of a falling player who steers towards it.
func _try_grab_ledge(wish: Vector3) -> void:
	if is_on_floor() or _ledge_cooldown_left > 0.0 or velocity.y > 1.0 or wish.length() < 0.3:
		return
	var direction := wish.normalized()
	var wall := _cast_ray(
		global_position + Vector3.UP * (settings.ledge_reach_min - 0.05), direction * 0.75
	)
	if wall.is_empty():
		return
	var wall_normal: Vector3 = wall.normal
	if absf(wall_normal.y) > 0.3 or direction.dot(wall_normal) > -0.5:
		return
	var into_wall := -Vector3(wall_normal.x, 0.0, wall_normal.z).normalized()
	var wall_position: Vector3 = wall.position
	var above := wall_position + into_wall * 0.12
	above.y = global_position.y + settings.ledge_reach_max
	var edge := _cast_ray(
		above, Vector3.DOWN * (settings.ledge_reach_max - settings.ledge_reach_min)
	)
	if edge.is_empty() or (edge.normal as Vector3).y < 0.8:
		return
	_ledge_point = Vector3(wall_position.x, (edge.position as Vector3).y, wall_position.z)
	ledge_direction = into_wall
	_ledge_body = edge.collider
	_ledge_local = _ledge_body.global_transform.affine_inverse() * _ledge_point
	# There must be room to stand on top.
	var on_top := _ledge_point + into_wall * 0.45 + Vector3.UP * 0.05
	if test_move(Transform3D(global_basis, on_top), Vector3.UP * 0.01):
		return
	state = State.HANGING
	velocity = Vector3.ZERO
	_can_cut_jump = false
	_jump_buffer_left = 0.0
	ledge_grabbed.emit()


func _cast_ray(from: Vector3, motion: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, from + motion, WORLD_LAYER)
	return get_world_3d().direct_space_state.intersect_ray(query)


## Ledges of moving platforms take the player along.
func _follow_ledge() -> void:
	if is_instance_valid(_ledge_body):
		_ledge_point = _ledge_body.global_transform * _ledge_local


func _apply_hang(command: PlayerCommand) -> void:
	_follow_ledge()
	velocity = Vector3.ZERO
	if command.jump_pressed:
		state = State.CLIMBING
		_climb_time = 0.0
		climbed.emit()
	elif command.move.dot(ledge_direction) < -0.5:
		_let_go()


func _apply_climb(delta: float) -> void:
	_climb_time += delta
	_follow_ledge()
	if global_position.y < _ledge_point.y + 0.03:
		velocity = Vector3.UP * settings.climb_speed
	else:
		velocity = ledge_direction * settings.climb_speed * 0.8
	var past_edge := (global_position - _ledge_point).dot(ledge_direction)
	if past_edge > 0.3 or _climb_time > MAX_CLIMB_TIME:
		_let_go()


func _move_on_ledge() -> void:
	if rope_pull.length() > settings.ledge_grip:
		_let_go()
		move_and_slide()
		return
	if state == State.CLIMBING:
		# Climbing arms are stronger than any rope that has not torn them off.
		velocity -= rope_pull * get_physics_process_delta_time()
		move_and_slide()
		return
	velocity = Vector3.ZERO
	var target := _ledge_point - ledge_direction * 0.43
	target.y -= settings.ledge_hang_height
	move_and_collide((target - global_position) * 0.2)


func _let_go() -> void:
	state = State.NORMAL
	_ledge_cooldown_left = settings.ledge_cooldown
