@tool
class_name MovingBlock
extends AnimatableBody3D
## A platform whose pose depends only on the level clock.
##
## Because nothing else moves it, two machines that agree on the clock agree on
## the platform. The origin is the centre of the top face, like for Block.

@export var size := Vector3(3.0, 0.5, 3.0):
	set(value):
		size = value.max(Vector3.ONE * 0.1)
		_rebuild()
@export var top_color := Color("ffd166"):
	set(value):
		top_color = value
		_rebuild()
@export var side_color := Color("e07a5f"):
	set(value):
		side_color = value
		_rebuild()

@export_group("Motion")
## The block glides from its start to this offset and back, in its own axes.
@export var travel := Vector3.ZERO
## Length of the chain it hangs from. With one, it swings along travel instead,
## as far to each side as travel is long.
@export var swing_length := 0.0
## Seconds for one round trip.
@export var period := 6.0
## Where in the round trip it starts, 0..1.
@export var phase := 0.0
## Turning speed around the vertical axis, in radians per second.
@export var spin := 0.0

var _mesh: MeshInstance3D
var _shape: CollisionShape3D

@onready var _start := transform


func _ready() -> void:
	sync_to_physics = false
	collision_layer = 1
	collision_mask = 0
	_mesh = MeshInstance3D.new()
	_mesh.mesh = BoxMesh.new()
	var material := ShaderMaterial.new()
	material.shader = Block.SHADER
	_mesh.material_override = material
	_shape = CollisionShape3D.new()
	_shape.shape = BoxShape3D.new()
	add_child(_mesh)
	add_child(_shape)
	_rebuild()
	if not Engine.is_editor_hint():
		transform = pose_at(0.0)
		if swing_length > 0.0:
			_add_chains()


## Called by Level once per tick, before the players move.
func advance(clock: float, _delta: float) -> void:
	transform = pose_at(clock)


## Where the block is at a given time, in its parent's space.
func pose_at(clock: float) -> Transform3D:
	var pose := _start
	var turn := TAU * (clock / period + phase)
	if swing_length > 0.0:
		var angle := sin(turn) * asin(clampf(travel.length() / swing_length, 0.0, 1.0))
		pose = pose.translated_local(
			travel.normalized() * sin(angle) * swing_length
			+ Vector3.UP * (1.0 - cos(angle)) * swing_length
		)
	else:
		pose = pose.translated_local(travel * (0.5 - 0.5 * cos(turn)))
	return pose.rotated_local(Vector3.UP, fposmod(spin * clock, TAU))


func _rebuild() -> void:
	if _mesh == null:
		return
	(_mesh.mesh as BoxMesh).size = size
	(_shape.shape as BoxShape3D).size = size
	_mesh.position.y = -size.y * 0.5
	_shape.position.y = -size.y * 0.5
	var material := _mesh.material_override as ShaderMaterial
	material.set_shader_parameter(&"size", size)
	material.set_shader_parameter(&"top_color", top_color)
	material.set_shader_parameter(&"side_color", side_color)


## Four chains that meet in one hook. Drawn only, nobody can bump into them.
func _add_chains() -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("3b4252")
	var hook := Vector3.UP * 4.0
	for x: float in [-0.45, 0.45]:
		for z: float in [-0.45, 0.45]:
			var corner := Vector3(size.x * x, 0.0, size.z * z)
			add_child(LevelPartShapes.rod(corner, hook, 0.04, material))
	add_child(LevelPartShapes.rod(hook, Vector3.UP * swing_length, 0.06, material))
