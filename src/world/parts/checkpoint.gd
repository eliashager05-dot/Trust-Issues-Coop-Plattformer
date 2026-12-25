class_name Checkpoint
extends Node3D
## A flag. Once one player has touched it, the pair starts over from here.
##
## Its -Z axis points towards the next part of the level.

@export var radius := 2.2

var is_active := false

var _flag: Node3D


func _ready() -> void:
	add_child(LevelPartShapes.rod(
		Vector3.ZERO, Vector3.UP * 3.2, 0.07, LevelPartShapes.paint(Color("fff4e0"))
	))
	var knob := LevelPartShapes.ball(0.16, LevelPartShapes.paint(Color("ffd23f"), 0.3))
	knob.position.y = 3.3
	add_child(knob)
	var cloth := MeshInstance3D.new()
	var mesh := PrismMesh.new()
	mesh.size = Vector3(0.9, 1.4, 0.06)
	cloth.mesh = mesh
	cloth.material_override = LevelPartShapes.paint(Color("9aa5b1"))
	cloth.rotation_degrees.z = -90.0
	cloth.position.x = 0.72
	_flag = Node3D.new()
	_flag.position.y = 0.6
	_flag.add_child(cloth)
	add_child(_flag)


func _process(delta: float) -> void:
	var height := 2.6 if is_active else 0.6
	_flag.position.y = lerpf(_flag.position.y, height, 1.0 - exp(-5.0 * delta))
	if is_active:
		_flag.rotation.y = sin(Time.get_ticks_msec() * 0.004) * 0.35


func activate() -> void:
	is_active = true
	_paint_flag(Color("ff4f79"))


func deactivate() -> void:
	is_active = false
	_paint_flag(Color("9aa5b1"))


func _paint_flag(color: Color) -> void:
	(_flag.get_child(0) as MeshInstance3D).material_override = LevelPartShapes.paint(color)


func is_touched_by(player: Player) -> bool:
	var offset := player.global_position - global_position
	return (
		player.is_on_floor() and absf(offset.y) < 1.0
		and Vector2(offset.x, offset.z).length() < radius
	)


func get_spawn_transforms() -> Array[Transform3D]:
	var spawns: Array[Transform3D] = []
	for side: float in [-1.2, 1.2]:
		spawns.append(global_transform.translated_local(Vector3(side, 0.1, 0.3)))
	return spawns
