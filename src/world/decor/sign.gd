@tool
class_name SignPost
extends Node3D
## A wooden sign with unhelpful advice.

@export_multiline var text := "Sign":
	set(value):
		text = value
		_update()


func _ready() -> void:
	_update()


func _update() -> void:
	if is_node_ready():
		($Label as Label3D).text = text
