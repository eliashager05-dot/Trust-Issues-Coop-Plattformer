class_name Game
extends Node
## Wires level, players, rope, cameras and UI together.
##
## On one PC both players share a split screen. Online, each machine shows its own
## player full screen, and only the host decides when the pair has to start over.

@export var level_scene: PackedScene

var level: Level
var falls := 0
var online_sync: OnlineSync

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
	pause_menu.leave_requested.connect(leave)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if Net.is_online():
		_go_online()


func _process(_delta: float) -> void:
	if online_sync:
		_own_source().enabled = not pause_menu.visible
		if Engine.get_process_frames() % 30 == 0:
			hud.show_network("%d ms" % Net.ping())


func _go_online() -> void:
	var own := 0 if Net.is_host() else 1
	(cameras[1 - own].get_viewport().get_parent() as Control).hide()
	hud.show_single_view(own)
	var source := _own_source()
	source.action_prefixes = ["p1", "p2"]
	source.use_mouse_look = true
	# The friend's controls belong to their own machine.
	($Input.get_child(1 - own) as Node).process_mode = Node.PROCESS_MODE_DISABLED

	online_sync = OnlineSync.new()
	add_child(online_sync)
	var props: Array[RigidBody3D] = []
	props.assign(level.find_children("*", "RigidBody3D"))
	online_sync.setup(simulation, props, _on_host_respawned)
	Net.respawn_requested.connect(respawn)

	# Nobody moves until both are here.
	simulation.set_physics_process(false)
	hud.show_message("Waiting for your friend to load...", 60.0)
	Net.both_ready.connect(_on_both_ready)
	Net.report_ready()


func _on_both_ready() -> void:
	simulation.set_physics_process(true)
	hud.show_message("Connected. Now trust each other.", 3.0)


func _own_source() -> LocalCommandSource:
	return $Input.get_child(0 if Net.is_host() else 1) as LocalCommandSource


func _physics_process(_delta: float) -> void:
	if _is_guest():
		return
	for player in players:
		if player.global_position.y < level.fall_height:
			falls += 1
			simulation.falls = falls
			hud.show_fall(player.display_name, falls)
			respawn()
			return


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"respawn"):
		respawn()
	elif event.is_action_pressed(&"toggle_help"):
		hud.toggle_help()


func respawn() -> void:
	if _is_guest():
		Net.request_respawn()
		return
	if online_sync:
		online_sync.announce_respawn()
	_reset_players()


## On the friend's machine: the host has put the pair back at the start.
func _on_host_respawned(new_falls: int) -> void:
	if new_falls > falls:
		var lower := players[0]
		if players[1].global_position.y < lower.global_position.y:
			lower = players[1]
		hud.show_fall(lower.display_name, new_falls)
	falls = new_falls
	_reset_players()


func _is_guest() -> bool:
	return Net.is_online() and not Net.is_host()


func _reset_players() -> void:
	simulation.teleport(level.get_spawn_transforms())
	for camera in cameras:
		camera.snap_to_target()


func leave() -> void:
	get_tree().paused = false
	Net.leave()
	get_tree().change_scene_to_file(Net.MENU_SCENE)


func restart() -> void:
	if Net.is_online():
		pause_menu.set_open(false)
		respawn()
		return
	get_tree().paused = false
	get_tree().reload_current_scene()
