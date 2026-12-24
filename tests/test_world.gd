class_name TestWorld
extends Node3D
## The real players, rope and simulation without cameras, UI or keyboard.

const PLAYER := preload("res://src/player/player.tscn")
const ROPE := preload("res://src/rope/rope.tscn")
const BLOCK := preload("res://src/world/block.tscn")

var a: Player
var b: Player
var input_a := ScriptedCommandSource.new()
var input_b := ScriptedCommandSource.new()
var rope: Rope
var simulation := CoopSimulation.new()

# Extremes seen since the last reset_stats().
var max_stretch := 0.0
var max_player_speed := 0.0
var max_link_speed := 0.0
var saw_bad_number := false


func add_block(top_center: Vector3, size: Vector3) -> void:
	var block: Block = BLOCK.instantiate()
	block.size = size
	block.position = top_center
	add_child(block)


func start(position_a: Vector3, position_b: Vector3) -> void:
	a = PLAYER.instantiate()
	b = PLAYER.instantiate()
	a.position = position_a
	b.position = position_b
	rope = ROPE.instantiate()
	for node: Node in [a, b, input_a, input_b, rope, simulation]:
		add_child(node)
	simulation.setup([a, b], [input_a, input_b], rope)


func seconds(time: float) -> void:
	for i in roundi(time * Engine.physics_ticks_per_second):
		await get_tree().physics_frame
		_record()


func reset_stats() -> void:
	max_stretch = 0.0
	max_player_speed = 0.0
	max_link_speed = 0.0


func distance() -> float:
	return a.rope_anchor.global_position.distance_to(b.rope_anchor.global_position)


func _record() -> void:
	max_stretch = maxf(max_stretch, rope.stretch())
	for player: Player in [a, b]:
		max_player_speed = maxf(max_player_speed, player.velocity.length())
		saw_bad_number = saw_bad_number or not player.global_position.is_finite()
	for link in rope.get_links():
		max_link_speed = maxf(max_link_speed, link.linear_velocity.length())
		saw_bad_number = saw_bad_number or not link.global_position.is_finite()
