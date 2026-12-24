class_name PlayerVisual
extends Node3D
## Procedural animation: waddling, squash and stretch, flailing, googly eyes.
##
## Purely cosmetic. It reads the player and never writes to it.

@export var turn_speed := 12.0
@export var stride_length := 0.55
@export var spring_stiffness := 260.0
@export var spring_damping := 13.0

var _stride := 0.0
var _squash := 0.0
var _squash_speed := 0.0
var _time := 0.0
var _pupil_offset := Vector2.ZERO
var _pupil_speed := Vector2.ZERO
var _last_velocity := Vector3.ZERO

@onready var _player: Player = get_parent()
@onready var _body: Node3D = $Body
@onready var _left_foot: Node3D = $LeftFoot
@onready var _right_foot: Node3D = $RightFoot
@onready var _left_arm: Node3D = $Body/LeftArm
@onready var _right_arm: Node3D = $Body/RightArm
@onready var _pupils: Array[Node3D] = [$Body/LeftEye/Pupil, $Body/RightEye/Pupil]
@onready var _pupil_rest: Vector3 = _pupils[0].position
@onready var _foot_rest: Vector3 = _right_foot.position


func _ready() -> void:
	# Follows the smoothed player by hand, because the limbs are animated per
	# frame while the player itself only moves on physics ticks.
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_player.jumped.connect(func() -> void: _squash_speed += 5.0)
	_player.landed.connect(func(impact: float) -> void: _squash_speed -= minf(impact, 18.0) * 0.55)


func _process(delta: float) -> void:
	# Long frames would make the springs below overshoot.
	delta = minf(delta, 1.0 / 30.0)
	_time += delta
	global_position = _player.get_global_transform_interpolated().origin
	var flat := Vector3(_player.velocity.x, 0.0, _player.velocity.z)
	if flat.length() > 0.4:
		var target_yaw := atan2(-flat.x, -flat.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, 1.0 - exp(-turn_speed * delta))
	_animate_squash(delta)
	_animate_limbs(flat.length(), delta)
	_animate_lean(delta)
	_animate_eyes(delta)


func _animate_squash(delta: float) -> void:
	_squash_speed += (-_squash * spring_stiffness - _squash_speed * spring_damping) * delta
	_squash = clampf(_squash + _squash_speed * delta, -0.4, 0.4)
	var side := 1.0 / sqrt(1.0 + _squash)
	_body.scale = Vector3(side, 1.0 + _squash, side)


func _animate_limbs(speed: float, delta: float) -> void:
	if _player.is_on_floor():
		_stride += speed / stride_length * delta
		var swing := clampf(speed / 6.0, 0.0, 1.0)
		_place_foot(_left_foot, -1.0, sin(_stride), swing)
		_place_foot(_right_foot, 1.0, -sin(_stride), swing)
		var arm := sin(_stride) * 0.7 * swing
		_left_arm.rotation = Vector3(-arm, 0.0, -0.45)
		_right_arm.rotation = Vector3(arm, 0.0, 0.45)
		_body.position.y = absf(cos(_stride)) * 0.06 * swing
	else:
		# Airborne: legs pedal, arms panic. The faster the fall, the more panic.
		var panic := clampf(-_player.velocity.y / 12.0, 0.15, 1.0)
		var pedal := _time * lerpf(8.0, 24.0, panic)
		_place_foot(_left_foot, -1.0, sin(pedal), 0.8)
		_place_foot(_right_foot, 1.0, -sin(pedal), 0.8)
		var flail := sin(pedal * 1.3) * 0.6 * panic
		_left_arm.rotation = Vector3(flail, 0.0, -1.2 - 1.3 * panic)
		_right_arm.rotation = Vector3(-flail, 0.0, 1.2 + 1.3 * panic)
		_body.position.y = 0.0


func _place_foot(foot: Node3D, side: float, phase: float, amount: float) -> void:
	foot.position = Vector3(
		_foot_rest.x * side,
		_foot_rest.y + maxf(phase, 0.0) * 0.16 * amount,
		_foot_rest.z + cos(asin(clampf(phase, -1.0, 1.0))) * -0.04 * amount - phase * 0.2 * amount
	)


## Leans into running and towards whatever the rope is doing to the player.
func _animate_lean(delta: float) -> void:
	var lean := _player.velocity * 0.03 + _player.rope_pull.limit_length(30.0) * 0.014
	lean.y = 0.0
	var local := lean.rotated(Vector3.UP, -global_rotation.y).limit_length(0.6)
	var blend := 1.0 - exp(-10.0 * delta)
	_body.rotation.x = lerpf(_body.rotation.x, local.z, blend)
	_body.rotation.z = lerpf(_body.rotation.z, -local.x, blend)


func _animate_eyes(delta: float) -> void:
	var jolt := (_player.velocity - _last_velocity).rotated(Vector3.UP, -global_rotation.y)
	_last_velocity = _player.velocity
	_pupil_speed -= Vector2(jolt.x, jolt.y) * 0.12
	_pupil_speed += (-_pupil_offset * 180.0 - _pupil_speed * 6.0) * delta
	_pupil_offset = (_pupil_offset + _pupil_speed * delta).limit_length(0.055)
	for pupil in _pupils:
		pupil.position = _pupil_rest + Vector3(_pupil_offset.x, _pupil_offset.y, 0.0)
