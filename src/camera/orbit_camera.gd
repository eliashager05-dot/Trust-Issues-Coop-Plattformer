class_name OrbitCamera
extends Node3D
## Third person camera that orbits its target and avoids walls.

@export var min_pitch := deg_to_rad(-70.0)
@export var max_pitch := deg_to_rad(35.0)
@export var height := 1.3
@export var follow_speed := 14.0

var target: Node3D
var yaw := 0.0
var pitch := deg_to_rad(-20.0)

@onready var _arm: SpringArm3D = $SpringArm3D


func follow(new_target: Node3D) -> void:
	target = new_target
	if target is CollisionObject3D:
		_arm.add_excluded_object((target as CollisionObject3D).get_rid())
	snap_to_target()


## Jumps straight to the target, for example after a respawn.
func snap_to_target() -> void:
	global_position = _focus_point()


## x turns left (positive) or right, y looks up (positive) or down. Radians.
func rotate_view(amount: Vector2) -> void:
	yaw = wrapf(yaw + amount.x, -PI, PI)
	pitch = clampf(pitch + amount.y, min_pitch, max_pitch)


func _process(delta: float) -> void:
	if target == null:
		return
	global_position = global_position.lerp(_focus_point(), 1.0 - exp(-follow_speed * delta))
	rotation = Vector3(0.0, yaw, 0.0)
	_arm.rotation.x = pitch


func _focus_point() -> Vector3:
	return target.get_global_transform_interpolated().origin + Vector3.UP * height
