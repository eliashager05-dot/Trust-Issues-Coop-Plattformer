class_name PressurePlate
extends Node3D
## A big button. Counts as pressed while a player stands on it.

@export var radius := 0.9
@export var color := Color("ff4f79")

var is_pressed := false

var _button: Node3D


func _ready() -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius * 1.08
	mesh.height = 0.16
	mesh.radial_segments = 28
	var button := MeshInstance3D.new()
	button.mesh = mesh
	button.material_override = LevelPartShapes.paint(color, 0.35)
	button.position.y = 0.08
	add_child(button)
	_button = button


func _process(delta: float) -> void:
	var target := -0.05 if is_pressed else 0.08
	_button.position.y = lerpf(_button.position.y, target, 1.0 - exp(-18.0 * delta))


## Returns true if the state changed.
func update(players: Array[Player]) -> bool:
	var before := is_pressed
	is_pressed = players.any(_is_on_top)
	return is_pressed != before


func _is_on_top(player: Player) -> bool:
	var offset := player.global_position - global_position
	return absf(offset.y) < 0.4 and Vector2(offset.x, offset.z).length() < radius + 0.3
