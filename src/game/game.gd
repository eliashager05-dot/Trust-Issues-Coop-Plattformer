class_name Game
extends Node
## Wires level, players, rope, cameras and UI together.

@export var level_scene: PackedScene

var level: Level
var falls := 0

@onready var players: Array[Player] = [$Players/Blame, $Players/Excuse]
@onready var sources: Array[CommandSource] = [$Input/PlayerOne, $Input/PlayerTwo]
@onready var cameras: Array[OrbitCamera] = [
	$Screen/Views/Left/SubViewport/OrbitCamera, $Screen/Views/Right/SubViewport/OrbitCamera
]
@onready var rope: Rope = $Rope
@onready var simulation: CoopSimulation = $CoopSimulation
@onready var hud: Hud = $Hud
@onready var pause_menu: PauseMenu = $PauseMenu


func _ready() -> void:
	level = level_scene.instantiate()
	add_child(level)
	for i in players.size():
		players[i].teleport(level.get_spawn_transforms()[i])
	simulation.setup(players, sources, rope)
	for i in players.size():
		cameras[i].follow(players[i])
	pause_menu.restart_requested.connect(restart)
	var goal := level.get_node_or_null(^"Goal") as Goal
	if goal:
		goal.reached.connect(func() -> void: hud.show_message(hud.WIN_LINE, 6.0))
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _physics_process(_delta: float) -> void:
	for player in players:
		if player.global_position.y < level.fall_height:
			falls += 1
			hud.show_fall(player.display_name, falls)
			respawn()
			return


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"respawn"):
		respawn()
	elif event.is_action_pressed(&"toggle_help"):
		hud.toggle_help()


func respawn() -> void:
	simulation.teleport(level.get_spawn_transforms())
	for camera in cameras:
		camera.snap_to_target()


func restart() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()
