extends Node
## Physics tests. Run with:
##   godot --headless --fixed-fps 120 --path . res://tests/run_tests.tscn
## Add "-- hang" to run only the tests whose name contains "hang".

const LEVEL := preload("res://levels/playground.tscn")
const GAME := preload("res://scenes/game.tscn")

var _failures := 0
var _checks := 0


func _ready() -> void:
	var filter := "" if OS.get_cmdline_user_args().is_empty() else OS.get_cmdline_user_args()[0]
	for method in get_method_list():
		var test_name: String = method.name
		if test_name.begins_with("test_") and (filter.is_empty() or test_name.contains(filter)):
			print(test_name)
			await call(test_name)
	print("%d checks, %d failed" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 or _checks == 0 else 0)


func test_rope_rests_on_floor() -> void:
	var world := _flat_world(3.0)
	await world.seconds(3.0)
	_check_less("rope is slack", world.rope.stretch(), 0.0)
	var lowest := INF
	for link in world.rope.get_links():
		lowest = minf(lowest, link.global_position.y)
	_check_greater("no link sinks into the floor", lowest, 0.0)
	world.reset_stats()
	await world.seconds(1.0)
	_check_less("rope comes to rest", world.max_link_speed, 0.3)
	_finish(world)


func test_run_and_jump() -> void:
	var world := _flat_world(2.0)
	world.input_a.move = Vector3.FORWARD
	world.input_b.move = Vector3.FORWARD
	await world.seconds(1.0)
	_check_near("running speed", -world.a.velocity.z, 6.0, 0.2)
	world.input_a.press_jump()
	var top := 0.0
	for i in 60:
		await world.seconds(1.0 / 120.0)
		top = maxf(top, world.a.global_position.y)
	_check_near("full jump height", top, 1.75, 0.2)
	await world.seconds(0.5)
	world.input_a.press_jump()
	await world.seconds(0.05)
	world.input_a.jump_held = false
	top = 0.0
	for i in 60:
		await world.seconds(1.0 / 120.0)
		top = maxf(top, world.a.global_position.y)
	_check_less("tapping gives a lower jump", top, 1.1)
	_finish(world)


func test_tug_of_war() -> void:
	var world := _flat_world(2.0)
	world.input_a.move = Vector3.LEFT
	world.input_b.move = Vector3.RIGHT
	await world.seconds(4.0)
	var limit := world.rope.rest_length() + world.rope.hard_limit
	_check_less("rope holds both players", world.distance(), limit)
	_check_near("nobody wins", world.a.global_position.x + world.b.global_position.x, 0.0, 0.5)
	world.input_b.move = Vector3.ZERO
	await world.seconds(2.0)
	_check_less("a player who stops pulling is dragged", world.b.global_position.x, 1.0)
	_finish(world)


func test_hang_from_partner() -> void:
	var world := _cliff_world()
	world.input_b.move = Vector3.RIGHT
	await world.seconds(1.5)
	world.input_b.move = Vector3.ZERO
	await world.seconds(2.0)
	var holder_at := world.a.global_position
	await world.seconds(3.0)
	_check_true("holder still stands", world.a.is_on_floor())
	_check_less("partner hangs below the ledge", world.b.global_position.y, -1.0)
	_check_less("holder does not creep to the edge", holder_at.distance_to(world.a.global_position), 0.1)
	_check_near("partner stops moving", world.b.velocity.length(), 0.0, 0.4)
	world.reset_stats()
	await world.seconds(1.0)
	_check_less("rope stays calm", world.max_link_speed, 1.5)
	_check_less("stretch under one player", world.max_stretch, 0.35)
	_finish(world)


func test_haul_partner_up() -> void:
	var world := _cliff_world()
	world.input_b.move = Vector3.RIGHT
	await world.seconds(1.5)
	world.input_b.move = Vector3.LEFT
	await world.seconds(1.5)
	var hanging_at := world.b.global_position.y
	world.input_a.move = Vector3.LEFT
	await world.seconds(1.0)
	_check_greater("walking away lifts the partner", world.b.global_position.y, hanging_at + 1.0)
	for i in 8:
		if world.b.is_on_floor():
			break
		world.input_b.press_jump()
		await world.seconds(0.5)
	world.input_a.move = Vector3.ZERO
	world.input_b.move = Vector3.ZERO
	await world.seconds(1.0)
	_check_true("partner gets back on the ledge", world.b.is_on_floor())
	_check_greater("partner is on top", world.b.global_position.y, -0.1)
	_finish(world)


func test_swing_keeps_momentum() -> void:
	var world := TestWorld.new()
	add_child(world)
	world.add_block(Vector3(0, 0, 0), Vector3(2, 1, 2))
	# Partner starts level with the holder, one rope length away, over nothing.
	world.start(Vector3(0, 0.1, 0), Vector3(5.5, 0.1, 0))
	var fastest := 0.0
	var farthest := 0.0
	for i in 40:
		await world.seconds(0.05)
		fastest = maxf(fastest, Vector2(world.b.velocity.x, world.b.velocity.z).length())
		farthest = minf(farthest, world.b.global_position.x - world.a.global_position.x)
	_check_greater("swing builds up sideways speed", fastest, 5.0)
	_check_less("swing passes under the holder", farthest, -1.0)
	_finish(world)


func test_falling_partner_drags_holder() -> void:
	var world := TestWorld.new()
	add_child(world)
	world.add_block(Vector3.ZERO, Vector3(2, 1, 2))
	world.start(Vector3(0, 0.1, 0), Vector3(1.8, 5.5, 0))
	await world.seconds(1.5)
	_check_less("stretch after a hard fall", world.max_stretch, 1.6)
	_check_less("nobody is launched", world.max_player_speed, 25.0)
	_finish(world)


## Plays the real level badly for two minutes with a fixed seed.
func test_chaos_on_real_level() -> void:
	var world := TestWorld.new()
	add_child(world)
	var level: Level = LEVEL.instantiate()
	world.add_child(level)
	var random := RandomNumberGenerator.new()
	random.seed = 1234
	world.start(Vector3(-1.2, 0.1, 2), Vector3(1.2, 0.1, 2))
	# Drop the pair at every station, so the whole course gets abused.
	var stations: Array[Vector3] = [
		Vector3(0, 0.1, 0), Vector3(0, 1.6, -19), Vector3(0, 1.6, -25),
		Vector3(0, 0.1, -33.5), Vector3(0, 4.2, -42), Vector3(0, 4.7, -58),
	]
	for run in 24:
		var station := stations[run % stations.size()]
		world.simulation.teleport([
			Transform3D(Basis.IDENTITY, station + Vector3(0, 0, -0.6)),
			Transform3D(Basis.IDENTITY, station + Vector3(0, 0, 0.6)),
		])
		for step in 20:
			for input: ScriptedCommandSource in [world.input_a, world.input_b]:
				input.move = Vector3.FORWARD.rotated(Vector3.UP, random.randf_range(-PI, PI))
				input.jump_held = random.randf() < 0.5
				input.pull_held = random.randf() < 0.25
				if random.randf() < 0.5:
					input.press_jump()
			await world.seconds(0.25)
	print("    worst stretch %.2f m, player %.1f m/s, link %.1f m/s" % [
		world.max_stretch, world.max_player_speed, world.max_link_speed
	])
	_check_less("rope never tears", world.max_stretch, 3.0)
	_check_less("players are never launched", world.max_player_speed, 45.0)
	_finish(world)


## Runs the pair over every gap of the real level, both jumping together.
func test_every_gap_can_be_jumped() -> void:
	var world := TestWorld.new()
	add_child(world)
	world.add_child(LEVEL.instantiate())
	world.start(Vector3(-1.2, 0.1, 2), Vector3(1.2, 0.1, 2))
	var hops: Array[Array] = [
		["start to step one", Vector3(-0.5, 0.1, -3.4), Vector3(-1, 0.6, -8)],
		["step one to step two", Vector3(-1, 0.7, -7.6), Vector3(1, 1.3, -11.6)],
		["step two to warehouse", Vector3(1, 1.4, -11.2), Vector3(0, 1.5, -16.5)],
		["wall top to post one", Vector3(-1.2, 4.2, -42.5), Vector3(-1.2, 4.1, -47.4)],
		["post one to post two", Vector3(-1.2, 4.2, -47.2), Vector3(1, 4.6, -51.6)],
		["post two to finish", Vector3(1, 4.7, -51.4), Vector3(1, 4.6, -56.5)],
	]
	for hop in hops:
		var from: Vector3 = hop[1]
		var to: Vector3 = hop[2]
		# The partner is already across, standing just behind the landing spot.
		world.input_a.move = Vector3.ZERO
		world.simulation.teleport([
			Transform3D(Basis.IDENTITY, from),
			Transform3D(Basis.IDENTITY, to + Vector3(0.6, 0.1, -0.6)),
		])
		await world.seconds(0.3)
		var was_on_floor := true
		for i in 240:
			var way := to - world.a.global_position
			way.y = 0.0
			world.input_a.move = way.normalized() if way.length() > 0.3 else Vector3.ZERO
			await world.seconds(1.0 / 120.0)
			if was_on_floor and not world.a.is_on_floor():
				world.input_a.press_jump()
			was_on_floor = world.a.is_on_floor()
		var miss := world.a.global_position.distance_to(to)
		_check_less(hop[0], miss, 1.2)
	_finish(world)


func test_wall_needs_a_friend() -> void:
	var world := TestWorld.new()
	add_child(world)
	world.add_child(LEVEL.instantiate())
	# Alone from the floor: too high.
	world.start(Vector3(0, 0.1, -35.4), Vector3(2, 0.1, -34.4))
	await world.seconds(0.3)
	world.input_a.move = Vector3.FORWARD
	world.input_a.press_jump()
	await world.seconds(1.0)
	_check_less("one player cannot jump the wall", world.a.global_position.y, 2.0)
	# From the partner's head: works.
	world.input_a.move = Vector3.ZERO
	world.simulation.teleport([
		Transform3D(Basis.IDENTITY, Vector3(0, 1.55, -35.4)),
		Transform3D(Basis.IDENTITY, Vector3(0, 0.1, -35.4)),
	])
	await world.seconds(0.2)
	world.input_a.press_jump()
	await world.seconds(0.1)
	world.input_a.move = Vector3.FORWARD
	await world.seconds(0.9)
	world.input_a.press_jump()
	await world.seconds(0.6)
	_check_greater("a jump from the partner's head reaches the top", world.a.global_position.y, 4.0)
	# Then the one on top hauls the other one up.
	await world.seconds(0.3)
	for i in 12:
		if world.b.is_on_floor() and world.b.global_position.y > 4.0:
			break
		world.input_b.move = Vector3.FORWARD
		world.input_b.press_jump()
		await world.seconds(0.5)
	_check_greater("the partner can be hauled up", world.b.global_position.y, 4.0)
	_finish(world)


func test_grab_and_climb_ledge() -> void:
	var world := TestWorld.new()
	add_child(world)
	world.add_block(Vector3.ZERO, Vector3(20, 1, 20))
	world.add_block(Vector3(0, 2.8, -5), Vector3(6, 2.8, 6))
	world.start(Vector3(0, 0.1, -1.4), Vector3(2, 0.1, 1))
	await world.seconds(0.3)
	world.input_a.move = Vector3.FORWARD
	world.input_a.press_jump()
	await world.seconds(0.8)
	_check_true("falling player catches the edge", world.a.state == Player.State.HANGING)
	_check_near("hangs below the edge", world.a.global_position.y, 2.8 - 1.25, 0.1)
	await world.seconds(1.0)
	_check_true("hangs for as long as they like", world.a.state == Player.State.HANGING)
	world.input_a.press_jump()
	await world.seconds(0.8)
	_check_near("jump climbs up", world.a.global_position.y, 2.8, 0.05)
	_check_true("stands on top", world.a.is_on_floor() and world.a.state == Player.State.NORMAL)
	# And letting go by steering away.
	world.input_a.move = Vector3.ZERO
	world.simulation.teleport([
		Transform3D(Basis.IDENTITY, Vector3(0, 0.1, -1.4)),
		Transform3D(Basis.IDENTITY, Vector3(2, 0.1, 1)),
	])
	await world.seconds(0.2)
	world.input_a.move = Vector3.FORWARD
	world.input_a.press_jump()
	await world.seconds(0.8)
	world.input_a.move = Vector3.BACK
	await world.seconds(0.6)
	_check_true("steering away lets go", world.a.is_on_floor())
	_finish(world)


func test_hard_landing_tumbles() -> void:
	var world := _flat_world(2.0)
	await world.seconds(0.3)
	world.input_a.press_jump()
	await world.seconds(1.0)
	_check_true("a normal jump keeps the player upright", world.a.state == Player.State.NORMAL)
	var tumbles := [0]
	world.a.tumbled.connect(func(_impact: float) -> void: tumbles[0] += 1)
	world.simulation.teleport([
		Transform3D(Basis.IDENTITY, Vector3(-1, 6.5, 0)),
		Transform3D(Basis.IDENTITY, Vector3(1, 6.5, 0)),
	])
	await world.seconds(1.0)
	_check_true("a long fall knocks the player over", world.a.state == Player.State.TUMBLING)
	world.input_a.move = Vector3.LEFT
	await world.seconds(3.0)
	_check_true("the player gets up again", world.a.state == Player.State.NORMAL)
	_check_true("and only fell over once", tumbles[0] == 1)
	_check_near("standing on the floor", world.a.global_position.y, 0.0, 0.05)
	_check_less("and can run again", world.a.velocity.x, -4.0)
	_finish(world)


func test_brace_against_yank() -> void:
	var world := _flat_world(3.0)
	await world.seconds(0.5)
	world.a.take_yank(14.0)
	_check_true("a standing player survives a medium yank", world.a.state == Player.State.NORMAL)
	world.input_a.pull_held = true
	await world.seconds(0.1)
	world.a.take_yank(30.0)
	_check_true("a bracing player survives any yank", world.a.state == Player.State.NORMAL)
	world.input_a.pull_held = false
	await world.seconds(0.1)
	world.a.take_yank(30.0)
	_check_true("a careless one does not", world.a.state == Player.State.TUMBLING)
	_finish(world)


func test_pull_partner_along_floor() -> void:
	var world := _flat_world(5.4)
	await world.seconds(0.5)
	world.input_a.pull_held = true
	await world.seconds(2.5)
	_check_less("the rope gets shorter", world.distance(), 3.6)
	_check_less("the puller stays put", absf(world.a.global_position.x + 2.7), 0.8)
	_check_less("the rope gets no slack", world.rope.stretch(), 0.6)
	world.input_a.pull_held = false
	await world.seconds(2.0)
	_check_near("the rope is paid out again", world.rope.reel, 0.0, 0.001)
	world.reset_stats()
	await world.seconds(1.0)
	_check_less("rope comes to rest", world.max_link_speed, 0.5)
	_finish(world)


func test_pull_dangling_partner_up() -> void:
	var world := _cliff_world()
	world.input_b.move = Vector3.RIGHT
	await world.seconds(1.5)
	world.input_b.move = Vector3.ZERO
	await world.seconds(3.0)
	var hanging_at := world.b.global_position.y
	world.input_a.pull_held = true
	await world.seconds(2.0)
	_check_greater("pulling lifts the partner", world.b.global_position.y, hanging_at + 1.5)
	_check_true("the puller keeps standing", world.a.is_on_floor())
	world.input_b.move = Vector3.LEFT
	for i in 10:
		if world.b.is_on_floor():
			break
		world.input_b.press_jump()
		await world.seconds(0.5)
	_check_greater("and the partner gets on top", world.b.global_position.y, -0.1)
	_finish(world)


func test_dangling_player_climbs_rope() -> void:
	var world := _cliff_world()
	world.input_b.move = Vector3.RIGHT
	await world.seconds(1.5)
	world.input_b.move = Vector3.ZERO
	await world.seconds(3.0)
	var hanging_at := world.b.global_position.y
	world.input_b.pull_held = true
	await world.seconds(2.0)
	_check_greater("pulling climbs the rope", world.b.global_position.y, hanging_at + 1.5)
	_check_true("the partner still holds", world.a.is_on_floor())
	_finish(world)


func test_pump_swing() -> void:
	var world := TestWorld.new()
	add_child(world)
	world.add_block(Vector3.ZERO, Vector3(1.2, 1, 1.2))
	world.start(Vector3(0, 0.1, 0), Vector3(0.2, -5.6, 0.9))
	await world.seconds(2.0)
	var widest := 0.0
	for i in 160:
		# Always push the way the swing already goes.
		var way := signf(world.b.velocity.x)
		world.input_b.move = Vector3(way if way != 0.0 else 1.0, 0, 0)
		await world.seconds(0.05)
		widest = maxf(widest, absf(world.b.global_position.x - world.a.global_position.x))
	_check_greater("pumping swings far out", widest, 3.0)
	_check_true("the holder stays on the post", world.a.global_position.y > -0.5)
	_finish(world)


func test_ragdoll_follows_player() -> void:
	var game: Game = GAME.instantiate()
	add_child(game)
	for i in 30:
		await get_tree().physics_frame
	var player := game.players[0]
	player.velocity = Vector3(3, 5, 0)
	player.tumble(20.0)
	var ragdoll: PlayerRagdoll = player.get_node("Visual")._ragdoll
	var worst := 0.0
	for i in 90:
		await get_tree().physics_frame
		if ragdoll.is_active():
			var center := player.global_position + PlayerRagdoll.PLAYER_CENTER
			worst = maxf(worst, ragdoll.torso.global_position.distance_to(center))
	_check_true("ragdoll appeared", worst > 0.0)
	_check_less("ragdoll stays with the player", worst, 0.8)
	for i in 300:
		await get_tree().physics_frame
	_check_true("ragdoll is gone after getting up", not ragdoll.is_active())
	player.tumble(20.0)
	for i in 10:
		await get_tree().physics_frame
	game.respawn()
	for i in 5:
		await get_tree().physics_frame
	_check_true("respawning ends a tumble", player.state == Player.State.NORMAL and not ragdoll.is_active())
	game.free()


func test_checkpoints_ducks_and_fall_height() -> void:
	var game: Game = GAME.instantiate()
	add_child(game)
	for i in 10:
		await get_tree().physics_frame
	var level := game.level
	var flag := level.checkpoints[1]
	game.simulation.teleport(flag.get_spawn_transforms())
	for i in 60:
		await get_tree().physics_frame
	_check_true("touching a flag activates it", level.active_checkpoint == 1)
	# Far below this flag, but still above the bottom of the whole level.
	var below := flag.global_position + Vector3(0, -level.fall_depth - 0.5, 20)
	game.players[0].teleport(Transform3D(Basis.IDENTITY, below))
	for i in 40:
		await get_tree().physics_frame
	_check_true("falling below the flag counts", game.falls == 1)
	_check_less("and leads back to it", game.players[0].global_position.distance_to(
		flag.get_spawn_transforms()[0].origin), 0.6)
	game.simulation.teleport(level.checkpoints[0].get_spawn_transforms())
	for i in 60:
		await get_tree().physics_frame
	_check_true("an earlier flag changes nothing", level.active_checkpoint == 1)
	# Without a flag, the lowest duck is not below the fall height.
	level.reset_progress()
	for duck in level.ducks:
		game.players[0].teleport(duck.global_transform)
		for i in 3:
			await get_tree().physics_frame
	_check_true("all ducks can be collected", level.get_found_ducks() == level.ducks.size())
	level._activate_checkpoint(0)
	level.reset_progress()
	_check_true("starting over forgets everything",
		level.active_checkpoint == -1 and level.get_found_ducks() == 0)
	game.free()


func test_swatter_and_bounce_pad() -> void:
	var world := TestWorld.new()
	add_child(world)
	var level := Level.new()
	var bar := Swatter.new()
	bar.kind = Swatter.Kind.SPINNING_BAR
	bar.length = 3.0
	bar.radius = 0.2
	bar.position = Vector3(0, 0.45, 0)
	level.add_child(bar)
	world.add_child(level)
	world.add_block(Vector3.ZERO, Vector3(20, 1, 20))
	world.start(Vector3(2, 0.1, 0.5), Vector3(5, 0.1, 0))
	world.simulation.level = level
	await world.seconds(3.0)
	var hits := [0]
	level.whacked.connect(func(_player: Player) -> void: hits[0] += 1)
	world.simulation.teleport([
		Transform3D(Basis.IDENTITY, Vector3(2, 0.1, 0.5)),
		Transform3D(Basis.IDENTITY, Vector3(5, 0.1, 0)),
	])
	await world.seconds(3.0)
	_check_true("a spinning bar hits who stands in its way", hits[0] >= 1)
	_check_true("and nobody else", world.b.state == Player.State.NORMAL)
	var pad: BouncePad = BouncePad.new()
	pad.size = Vector3(3, 1, 3)
	pad.position = Vector3(-6, 1, -6)
	pad.collision_mask = 0
	level.add_child(pad)
	world.simulation.teleport([
		Transform3D(Basis.IDENTITY, Vector3(-6, 1.5, -6)),
		Transform3D(Basis.IDENTITY, Vector3(-6, 0.1, -3)),
	])
	var top := 0.0
	for i in 120:
		await world.seconds(1.0 / 120.0)
		top = maxf(top, world.a.global_position.y)
	_check_greater("a bounce pad throws high", top, 4.5)
	_finish(world)


func test_keyboard_controls() -> void:
	var game: Game = GAME.instantiate()
	add_child(game)
	for i in 60:
		await get_tree().physics_frame
	var start_a := game.players[0].global_position
	var start_b := game.players[1].global_position
	_key(KEY_W, true)
	_key(KEY_DOWN, true)
	for i in 60:
		await get_tree().physics_frame
	_check_less("W moves Blame forward", game.players[0].global_position.z - start_a.z, -1.0)
	_check_greater("Down moves Excuse back", game.players[1].global_position.z - start_b.z, 0.5)
	_key(KEY_W, false)
	_key(KEY_DOWN, false)
	_key(KEY_SPACE, true)
	_key(KEY_ENTER, true)
	for i in 20:
		await get_tree().physics_frame
	_check_true("both can jump at once", not (
		game.players[0].is_on_floor() or game.players[1].is_on_floor()
	))
	_key(KEY_SPACE, false)
	_key(KEY_ENTER, false)
	_key(KEY_E, true)
	_key(KEY_O, true)
	for i in 5:
		await get_tree().physics_frame
	_check_true("E and O pull the rope", game.players[0].is_pulling and game.players[1].is_pulling)
	_key(KEY_E, false)
	_key(KEY_O, false)
	var yaw := game.cameras[1].yaw
	var other_yaw := game.cameras[0].yaw
	_key(KEY_J, true)
	for i in 30:
		await get_tree().physics_frame
	_key(KEY_J, false)
	_check_greater("J turns Excuse's camera", game.cameras[1].yaw, yaw + 0.2)
	_check_near("Blame's camera stays put", game.cameras[0].yaw, other_yaw, 0.001)
	_key(KEY_ESCAPE, true)
	_key(KEY_ESCAPE, false)
	await get_tree().process_frame
	await get_tree().process_frame
	_check_true("Esc pauses", get_tree().paused and game.pause_menu.visible)
	game.pause_menu.set_open(false)
	_key(KEY_R, true)
	_key(KEY_R, false)
	for i in 30:
		await get_tree().physics_frame
	_check_less("R respawns", game.players[0].global_position.distance_to(start_a), 0.3)
	game.free()


func test_respawn_after_fall() -> void:
	var game: Game = GAME.instantiate()
	add_child(game)
	for i in 30:
		await get_tree().physics_frame
	game.players[1].teleport(Transform3D(Basis.IDENTITY, Vector3(30, -20, 0)))
	for i in 60:
		await get_tree().physics_frame
	_check_true("fall is counted once", game.falls == 1)
	for i in 2:
		var spawn := game.level.get_spawn_transforms()[i].origin
		var offset := game.players[i].global_position.distance_to(spawn)
		_check_less("%s is back at the start" % game.players[i].display_name, offset, 0.5)
	_check_less("rope is slack again", game.rope.stretch(), 0.0)
	game.free()


func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)


func _flat_world(spacing: float) -> TestWorld:
	var world := TestWorld.new()
	add_child(world)
	world.add_block(Vector3.ZERO, Vector3(60, 1, 60))
	world.start(Vector3(-spacing * 0.5, 0.1, 0), Vector3(spacing * 0.5, 0.1, 0))
	return world


func _cliff_world() -> TestWorld:
	var world := TestWorld.new()
	add_child(world)
	world.add_block(Vector3(-10, 0, 0), Vector3(20, 12, 6))
	world.start(Vector3(-2.5, 0.1, 0), Vector3(-1.0, 0.1, 0))
	return world


func _finish(world: TestWorld) -> void:
	_check_true("all numbers stay finite", not world.saw_bad_number)
	world.free()


func _check_true(what: String, ok: bool) -> void:
	_report(what, ok, "")


func _check_less(what: String, value: float, limit: float) -> void:
	_report(what, value < limit, "%.3f < %.3f" % [value, limit])


func _check_greater(what: String, value: float, limit: float) -> void:
	_report(what, value > limit, "%.3f > %.3f" % [value, limit])


func _check_near(what: String, value: float, expected: float, tolerance: float) -> void:
	_report(what, absf(value - expected) <= tolerance, "%.3f = %.3f +- %.2f" % [value, expected, tolerance])


func _report(what: String, ok: bool, detail: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("  %s %s  %s" % ["ok  " if ok else "FAIL", what, detail])
