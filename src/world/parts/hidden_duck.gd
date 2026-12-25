class_name HiddenDuck
extends Node3D
## A golden rubber duck. Finding all of them proves nothing, but feels great.

const DUCK := preload("res://src/world/decor/giant_duck.tscn")
const REACH := 1.1
const SCALE := 0.11

var is_found := false

var _duck: Node3D


func _ready() -> void:
	_duck = DUCK.instantiate()
	_duck.scale = Vector3.ONE * SCALE
	add_child(_duck)


func _process(delta: float) -> void:
	_duck.rotation.y += delta * 2.0
	_duck.position.y = 0.45 + sin(Time.get_ticks_msec() * 0.003) * 0.12
	if is_found and visible:
		_duck.scale = _duck.scale.lerp(Vector3.ZERO, 1.0 - exp(-9.0 * delta))
		visible = _duck.scale.x > 0.004


func put_back() -> void:
	is_found = false
	visible = true
	_duck.scale = Vector3.ONE * SCALE


func is_touched_by(player: Player) -> bool:
	return player.global_position.distance_to(global_position) < REACH
