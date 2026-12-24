@tool
class_name Block
extends StaticBody3D
## A solid platform with a size and a colour, for building levels quickly.
##
## The origin is the centre of the top face, so the y position of a block is the
## height players stand at.

const SHADER := preload("res://shaders/block.gdshader")

@export var size := Vector3(4.0, 1.0, 4.0):
	set(value):
		size = value.max(Vector3.ONE * 0.1)
		_rebuild()
@export var top_color := Color("7bd389"):
	set(value):
		top_color = value
		_rebuild()
@export var side_color := Color("b5784a"):
	set(value):
		side_color = value
		_rebuild()

var _mesh: MeshInstance3D
var _collider: CollisionShape3D


func _ready() -> void:
	_mesh = MeshInstance3D.new()
	_mesh.mesh = BoxMesh.new()
	var material := ShaderMaterial.new()
	material.shader = SHADER
	_mesh.material_override = material
	_collider = CollisionShape3D.new()
	_collider.shape = BoxShape3D.new()
	add_child(_mesh)
	add_child(_collider)
	_rebuild()


func _rebuild() -> void:
	if _mesh == null:
		return
	(_mesh.mesh as BoxMesh).size = size
	(_collider.shape as BoxShape3D).size = size
	_mesh.position.y = -size.y * 0.5
	_collider.position.y = -size.y * 0.5
	var material := _mesh.material_override as ShaderMaterial
	material.set_shader_parameter(&"size", size)
	material.set_shader_parameter(&"top_color", top_color)
	material.set_shader_parameter(&"side_color", side_color)
