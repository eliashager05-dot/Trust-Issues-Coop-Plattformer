class_name Goal
extends Area3D
## The end of a level. Counts only when every player is inside.

signal reached

@export var players_needed := 2

var _done := false


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func reset() -> void:
	_done = false


func _on_body_entered(_body: Node3D) -> void:
	if not _done and get_overlapping_bodies().size() >= players_needed:
		_done = true
		reached.emit()
