class_name PlayerVisual
extends Node3D
## Procedural animation: waddling, squash and stretch, flailing, googly eyes,
## and the hand-over to a ragdoll while the player tumbles.
##
## Purely cosmetic. It reads the player and never writes to it.

@export var turn_speed := 12.0
@export var stride_length := 0.55
@export var spring_stiffness := 260.0
@export var spring_damping := 13.0
## Seconds it takes to unfold from the ragdoll into a standing pose.
@export var get_up_time := 0.35
@export var dizzy_time := 1.6

var _stride := 0.0
var _squash := 0.0
var _squash_speed := 0.0
var _time := 0.0
var _pupil_offset := Vector2.ZERO
var _pupil_speed := Vector2.ZERO
var _last_velocity := Vector3.ZERO
var _lean := Vector2.ZERO
var _dizzy_left := 0.0
var _get_up_left := 0.0
var _ragdoll := PlayerRagdoll.new()
## Pose at the end of the last tumble, relative to this node.
var _fallen_pose := Transform3D.IDENTITY

@onready var _player: Player = get_parent()
@onready var _body: Node3D = $Body
@onready var _left_foot: Node3D = $LeftFoot
@onready var _right_foot: Node3D = $RightFoot
@onready var _left_arm: Node3D = $Body/LeftArm
@onready var _right_arm: Node3D = $Body/RightArm
@onready var _pupils: Array[Node3D] = [$Body/LeftEye/Pupil, $Body/RightEye/Pupil]
@onready var _pupil_rest: Vector3 = _pupils[0].position
@onready var _foot_rest: Vector3 = _right_foot.position
@onready var _limbs: Array[Node3D] = [_left_arm, _right_arm, _left_foot, _right_foot]
@onready var _limb_rest: Array[Transform3D] = [
	_left_arm.transform, _right_arm.transform, _left_foot.transform, _right_foot.transform
]


func _ready() -> void:
	add_child(_ragdoll)
	# Follows the smoothed player by hand, because the limbs are animated per
	# frame while the player itself only moves on physics ticks.
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_player.jumped.connect(func() -> void: _squash_speed += 5.0)
	_player.landed.connect(func(impact: float) -> void: _squash_speed -= minf(impact, 18.0) * 0.55)


func _physics_process(_delta: float) -> void:
	var tumbling := _player.state == Player.State.TUMBLING
	if tumbling and not _ragdoll.is_active():
		var hips := Vector3(_foot_rest.x, 0.32, 0.0)
		_ragdoll.start(_player, _body, _limbs, [
			_limb_rest[0].origin, _limb_rest[1].origin, Vector3(-hips.x, hips.y, 0.0), hips
		])
	elif not tumbling and _ragdoll.is_active():
		_end_tumble()


func _process(delta: float) -> void:
	# Long frames would make the springs below overshoot.
	delta = minf(delta, 1.0 / 30.0)
	_time += delta
	global_position = _player.get_global_transform_interpolated().origin
	if _ragdoll.is_active():
		_follow_ragdoll()
		_animate_eyes(delta)
		return
	var flat := Vector3(_player.velocity.x, 0.0, _player.velocity.z)
	var facing := flat if flat.length() > 0.4 else Vector3.ZERO
	if _player.state == Player.State.HANGING or _player.state == Player.State.CLIMBING:
		facing = _player.ledge_direction
	elif _player.is_pulling:
		facing = Vector3(_player.rope_pull.x, 0.0, _player.rope_pull.z)
	if facing.length() > 0.1:
		var target_yaw := atan2(-facing.x, -facing.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, 1.0 - exp(-turn_speed * delta))
	_body.position = Vector3.ZERO
	_animate_squash(delta)
	_animate_limbs(flat.length(), delta)
	_animate_lean(delta)
	_animate_eyes(delta)
	_animate_getting_up(delta)


func _animate_squash(delta: float) -> void:
	_squash_speed += (-_squash * spring_stiffness - _squash_speed * spring_damping) * delta
	_squash = clampf(_squash + _squash_speed * delta, -0.4, 0.4)
	var side := 1.0 / sqrt(1.0 + _squash)
	_body.scale = Vector3(side, 1.0 + _squash, side)


func _animate_limbs(speed: float, delta: float) -> void:
	if _player.state == Player.State.HANGING:
		# Both hands on the edge, feet looking for something to stand on.
		var kick := sin(_time * 5.0)
		_place_foot(_left_foot, -1.0, kick, 0.7)
		_place_foot(_right_foot, 1.0, -kick, 0.7)
		_left_arm.rotation = Vector3(0.25, 0.0, -2.95)
		_right_arm.rotation = Vector3(0.25, 0.0, 2.95)
		_body.position.y = 0.0
	elif _player.state == Player.State.CLIMBING:
		_place_foot(_left_foot, -1.0, 1.0, 1.0)
		_place_foot(_right_foot, 1.0, -0.5, 1.0)
		_left_arm.rotation = Vector3(1.1, 0.0, -0.5)
		_right_arm.rotation = Vector3(1.1, 0.0, 0.5)
		_body.position.y = 0.0
	elif _player.is_on_floor():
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
	if _player.is_pulling and _player.state == Player.State.NORMAL:
		# Hand over hand.
		var tug := sin(_time * 11.0) * 0.45
		_left_arm.rotation = Vector3(1.35 + tug, 0.0, 0.25)
		_right_arm.rotation = Vector3(1.35 - tug, 0.0, -0.25)


func _place_foot(foot: Node3D, side: float, phase: float, amount: float) -> void:
	foot.position = Vector3(
		_foot_rest.x * side,
		_foot_rest.y + maxf(phase, 0.0) * 0.16 * amount,
		_foot_rest.z + cos(asin(clampf(phase, -1.0, 1.0))) * -0.04 * amount - phase * 0.2 * amount
	)


## Leans into running and towards whatever the rope is doing to the player.
func _animate_lean(delta: float) -> void:
	# Whoever pulls leans against the rope, everybody else gets bent by it.
	var give := -0.02 if _player.is_pulling and _player.is_on_floor() else 0.014
	var lean := _player.velocity * 0.03 + _player.rope_pull.limit_length(30.0) * give
	lean.y = 0.0
	var local := lean.rotated(Vector3.UP, -global_rotation.y).limit_length(0.6)
	var blend := 1.0 - exp(-10.0 * delta)
	_lean = _lean.lerp(Vector2(local.z, -local.x), blend)
	var sway := sin(_time * 7.0) * 0.16 * clampf(_dizzy_left, 0.0, 1.0)
	_body.rotation = Vector3(_lean.x, 0.0, _lean.y + sway)


func _animate_eyes(delta: float) -> void:
	var jolt := (_player.velocity - _last_velocity).rotated(Vector3.UP, -global_rotation.y)
	_last_velocity = _player.velocity
	_pupil_speed -= Vector2(jolt.x, jolt.y) * 0.12
	_pupil_speed += (-_pupil_offset * 180.0 - _pupil_speed * 6.0) * delta
	_pupil_offset = (_pupil_offset + _pupil_speed * delta).limit_length(0.055)
	_dizzy_left -= delta
	if _dizzy_left > 0.0 or _ragdoll.is_active():
		_pupil_offset = Vector2.from_angle(_time * 13.0) * 0.05
	for pupil in _pupils:
		pupil.position = _pupil_rest + Vector3(_pupil_offset.x, _pupil_offset.y, 0.0)


func _follow_ragdoll() -> void:
	_body.global_transform = _ragdoll.torso.get_global_transform_interpolated().translated_local(
		-PlayerRagdoll.TORSO_CENTER
	)
	for i in _limbs.size():
		var limb := _ragdoll.limbs[i].get_global_transform_interpolated()
		_limbs[i].global_transform = Transform3D(
			limb.basis.scaled_local(_limb_rest[i].basis.get_scale()), limb.origin
		)


func _end_tumble() -> void:
	_follow_ragdoll()
	_ragdoll.stop()
	_fallen_pose = _body.transform.orthonormalized()
	for i in _limbs.size():
		_limbs[i].transform = _limb_rest[i]
	_body.transform = Transform3D.IDENTITY
	_get_up_left = get_up_time
	_dizzy_left = dizzy_time


func _animate_getting_up(delta: float) -> void:
	if _get_up_left <= 0.0:
		return
	_get_up_left -= delta
	var fallen := smoothstep(0.0, 1.0, clampf(_get_up_left / get_up_time, 0.0, 1.0))
	# Turn around the middle of the body and take the feet along.
	var center := PlayerRagdoll.TORSO_CENTER
	var turn := Quaternion.IDENTITY.slerp(_fallen_pose.basis.get_rotation_quaternion(), fallen)
	var pose := Transform3D(Basis(turn), center.lerp(_fallen_pose * center, fallen))
	pose = pose.translated_local(-center)
	_body.transform = pose * _body.transform
	for i: int in [2, 3]:
		_limbs[i].transform = pose * Transform3D(_limb_rest[i].basis, _limbs[i].position)
