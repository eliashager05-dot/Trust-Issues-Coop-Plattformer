extends Node
## Plays the real game between two processes on this PC. Run in real time with:
##   godot --headless --path . res://tests/online_test.tscn -- --fake-lag=60 --fake-loss=3
## Add --chaos for 20 seconds of random play instead of the fixed moves.
## The first process hosts, starts the second one and compares notes with it.

const MOVES := [
	# seconds, host direction, host pulls, guest direction, guest pulls
	[1.0, Vector3.ZERO, false, Vector3.ZERO, false],
	[1.2, Vector3.LEFT, false, Vector3.RIGHT, false],
	[1.5, Vector3.ZERO, true, Vector3.ZERO, false],
	[0.5, Vector3.FORWARD, false, Vector3.FORWARD, false],
	[1.0, Vector3.RIGHT, false, Vector3.LEFT, false],
	[0.4, Vector3.FORWARD, false, Vector3.BACK, true],
	[2.0, Vector3.ZERO, false, Vector3.ZERO, false],
]

var _guest := false
var _failures := 0
var _chaos := "--chaos" in OS.get_cmdline_user_args()
var _result_path := ""


func _ready() -> void:
	_result_path = "user://online_test_%d.json" % Net.port
	_guest = "--guest" in OS.get_cmdline_user_args()
	# The scene changes below would remove this node.
	get_parent().remove_child.call_deferred(self)
	await tree_exited
	(Engine.get_main_loop() as SceneTree).root.add_child(self)
	if _guest:
		Net.join("127.0.0.1:%d" % Net.port)
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_result_path))
		if Net.host() != OK:
			_quit_with("cannot host")
			return
		var arguments := ["--headless", "--path", ProjectSettings.globalize_path("res://")]
		arguments += ["res://tests/online_test.tscn", "--", "--guest"]
		arguments += Array(OS.get_cmdline_user_args())
		OS.create_process(OS.get_executable_path(), arguments)
	get_tree().create_timer(50.0).timeout.connect(_quit_with.bind("timeout"))
	await Net.both_ready
	await _play(get_tree().current_scene as Game)


func _play(game: Game) -> void:
	var own := 1 if _guest else 0
	var input := ScriptedCommandSource.new()
	add_child(input)
	game.simulation.sources[own] = input
	var player := game.players[own]
	var errors: Array[float] = []
	var jumped := [0, 0]
	for i in 2:
		game.players[i].landed.connect(func(impact: float) -> void:
			if impact > 2.0:
				jumped[i] += 1
		)

	var moves := _random_moves() if _chaos else MOVES
	for move: Array in moves:
		input.move = move[3 if _guest else 1]
		input.pull_held = move[4 if _guest else 2]
		input.press_jump()
		var before := player.velocity.y
		await get_tree().physics_frame
		await get_tree().physics_frame
		if _guest and not _chaos and move == MOVES[1]:
			errors.append(0.0)
			_check("own jump starts at once", player.velocity.y > before + 5.0)
		var left: float = move[0]
		while left > 0.0:
			await get_tree().physics_frame
			left -= 1.0 / Engine.physics_ticks_per_second
			errors.append(game.online_sync.last_error)
	var settled := errors.slice(-60)
	settled.sort()
	errors.sort()
	var result := {
		"a": _to_list(game.players[0].global_position),
		"b": _to_list(game.players[1].global_position),
		"ball": _to_list(game.level.get_node("Props/BeachBall").global_position),
		"settled_error": settled[settled.size() / 2],
		"typical_error": errors[errors.size() / 2],
		"bad_error": errors[errors.size() * 95 / 100],
		"landings": jumped,
		"failures": _failures,
	}

	# The guest falls off. Both have to be back at the start afterwards.
	if not _guest:
		game.players[1].teleport(Transform3D(Basis.IDENTITY, Vector3(30, -20, 0)))
	await _seconds(3.0)
	result["falls"] = game.falls
	result["respawned"] = _to_list(game.players[1].global_position)
	if _guest:
		FileAccess.open(_result_path, FileAccess.WRITE).store_string(JSON.stringify(result))
		await _seconds(1.0)
		# Leaving must send the host back to the menu.
		game.leave()
		await _seconds(0.5)
		get_tree().quit()
		return
	await _seconds(4.0)
	_check("host returns to the menu", get_tree().current_scene is not Game and not Net.is_online())
	if not FileAccess.file_exists(_result_path):
		_quit_with("guest wrote no result")
		return
	var theirs: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_result_path))
	print("host  ", result)
	print("guest ", theirs)
	_check("guest checks passed", theirs.failures == 0)
	# After random play somebody may still dangle and swing, and the two copies
	# do not look at the same moment. The error compares equal moments.
	_check("both agree after settling (%.3f m)" % theirs.settled_error, theirs.settled_error < 0.15)
	for key: String in ["respawned"] if _chaos else ["a", "b", "ball", "respawned"]:
		var distance := _to_vector(result[key]).distance_to(_to_vector(theirs[key]))
		# The ball may still be rolling when the two copies look at it.
		var limit := 0.5 if key == "ball" else 0.15
		_check("both agree on %s (%.3f m)" % [key, distance], distance < limit)
	_check("both counted the same falls", result.falls >= 1 and theirs.falls == result.falls)
	# The friend's moves cannot be known before they arrive, so more lag means
	# more error. Someone running covers 0.6 m in 100 ms.
	_check("typical error is small", _chaos or theirs.typical_error < 0.1 + Net.fake_lag * 2.0)
	_check("bad errors are bearable", _chaos or theirs.bad_error < 1.0)
	print("%d failed" % _failures)
	get_tree().quit(mini(_failures, 1))


## The same on both machines, because both use the same seed.
func _random_moves() -> Array:
	var random := RandomNumberGenerator.new()
	random.seed = 99
	var moves := []
	for i in 45:
		moves.append([
			0.4,
			Vector3.FORWARD.rotated(Vector3.UP, random.randf_range(-1.2, 1.2)),
			random.randf() < 0.2,
			Vector3.FORWARD.rotated(Vector3.UP, random.randf_range(-1.2, 1.2)),
			random.randf() < 0.2,
		])
	moves.append([3.0, Vector3.ZERO, false, Vector3.ZERO, false])
	return moves


func _check(what: String, ok: bool) -> void:
	print("  %s %s" % ["ok  " if ok else "FAIL", what])
	_failures += 0 if ok else 1


func _seconds(time: float) -> void:
	await get_tree().create_timer(time).timeout


func _quit_with(reason: String) -> void:
	print("FAIL ", reason)
	get_tree().quit(1)


func _to_list(point: Vector3) -> Array:
	return [point.x, point.y, point.z]


func _to_vector(list: Array) -> Vector3:
	return Vector3(list[0], list[1], list[2])
