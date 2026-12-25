extends Node
## Two simple bots play the first level together, section by section. Run with:
##   godot --headless --fixed-fps 120 --path . res://tests/climb_test.tscn -- 0
## The number is the section, 0 to 3. The bots are clumsy. After a fall they go on
## from the last solid ground both have reached, so the test shows that every jump
## can be made, and the falls per stop show which ones are hard.

const LEVEL := preload("res://levels/first_climb.tscn")
const TIME_LIMIT := 240.0
## Stops of every section. "wall" and "piston" need teamwork and have their own code.
const ROUTES := [
	["IslandOne", "IslandTwo", "GrabIsland", "Ferry", "FerryLanding", "Plank", "Plank2",
		"Plank3", "Plank4", "CourseEnd"],
	["CourseEnd", "Girder", "Foundation", "Lift", "SecondFloor", "wall", "CranePlatform",
		"PistonYard", "piston"],
	["SiteOffice", "ToasterPad", "Counter", "Plate2", "PastryBoard", "CuttingBoard", "JarOne",
		"JarTwo", "TableEnd"],
	["TableEnd", "Donut", "Donut2", "Donut3", "Donut4", "Breather", "ShuffleOne", "ShuffleTwo",
		"Landing", "Arena", "FalseFinish", "RealFloor", "LastSwing", "Finish"],
]

var _world: TestWorld
var _level: Level
var _time := 0.0
var _falls := 0
var _falls_at := {}
## Stop each bot is heading for.
var _stops: Array[int] = [0, 0]
var _route: Array = []


func _ready() -> void:
	var section := OS.get_cmdline_user_args()[0].to_int()
	_route = ROUTES[section]
	_world = TestWorld.new()
	add_child(_world)
	_level = LEVEL.instantiate()
	_world.add_child(_level)
	_world.start(Vector3(-1.2, 0.1, 2), Vector3(1.2, 0.1, 2))
	_world.simulation.level = _level
	if section > 0:
		_level._activate_checkpoint(section - 1)
	_respawn()
	var last := [0, 0]
	while mini(_stops[0], _stops[1]) < _route.size() and _time < TIME_LIMIT:
		await _tick()
		if _stops[0] != last[0] or _stops[1] != last[1]:
			last = _stops.duplicate()
			print("  %6.1f s  %d falls  %s" % [_time, _falls, _stops.map(func(stop: int) -> String:
				return _route[stop] if stop < _route.size() else "done")])
	var ok := mini(_stops[0], _stops[1]) >= _route.size()
	print("%s section %d in %.0f s with %d falls" % ["ok  " if ok else "FAIL", section, _time, _falls])
	print("falls on the way to: ", _falls_at)
	get_tree().quit(0 if ok else 1)


func _tick() -> void:
	await get_tree().physics_frame
	_time += 1.0 / Engine.physics_ticks_per_second
	for player: Player in [_world.a, _world.b]:
		if player.global_position.y < _level.get_fall_height():
			_falls += 1
			_respawn()
			return
	for i in 2:
		_steer(i)
	if _stops[0] == _stops[1] and _stops[0] < _route.size():
		if _route[_stops[0]] == "wall":
			await _climb_wall()
		elif _route[_stops[0]] == "piston":
			await _ride_piston()


func _respawn() -> void:
	var stop := mini(_stops[0], _stops[1])
	if stop < _route.size() and _time > 0.0:
		_falls_at[_route[stop]] = _falls_at.get(_route[stop], 0) + 1
	# Back to the last stop that stays where it is.
	while stop > 0 and _floor_before_stop(stop) is MovingBlock:
		stop -= 1
	_stops = [stop, stop]
	if stop == 0:
		_world.simulation.teleport(_level.get_spawn_transforms())
		return
	var ground := _floor_before_stop(stop).global_position + Vector3.UP * 0.1
	var side := _floor_before_stop(stop).global_basis.x * minf(
		_size(_floor_before_stop(stop)).x * 0.25, 1.0
	)
	_world.simulation.teleport([
		Transform3D(Basis.IDENTITY, ground - side), Transform3D(Basis.IDENTITY, ground + side)
	])


func _steer(index: int) -> void:
	var player: Player = [_world.a, _world.b][index]
	var input: ScriptedCommandSource = [_world.input_a, _world.input_b][index]
	input.move = Vector3.ZERO
	input.pull_held = false
	if _stops[index] >= _route.size() or not _is_block(_route[_stops[index]]):
		return
	if player.state == Player.State.HANGING:
		input.press_jump()
		return
	# Do not run away from the partner.
	if _stops[index] > _stops[1 - index]:
		var partner: Player = [_world.b, _world.a][index]
		var here := _floor_before(index)
		var is_safe := not here is CollapsingBlock
		if is_safe and player.is_on_floor() and _gap(player, partner.global_position) > 1.5:
			input.move = _way(player, _closest(here, player.global_position, 1.2))
			return
	# Skipping a stop is fine.
	for later in range(_stops[index] + 1, mini(_stops[index] + 3, _route.size())):
		if not _is_block(_route[later]):
			break
		var block := _block(_route[later])
		var height := player.global_position.y - block.global_position.y
		if player.is_on_floor() and absf(height) < 0.25 and _is_over(block, player.global_position):
			_stops[index] = later
	var target := _block(_route[_stops[index]])
	var side := (0.55 if index == 0 else -0.55) if _size(target).x > 2.0 else 0.0
	var aim := _closest(target, player.global_position + player.global_basis.x * side, 0.7)
	var above: float = aim.y - player.global_position.y
	var on_target := _is_over(target, player.global_position) and absf(above) < 0.25
	if on_target and player.is_on_floor():
		_stops[index] += 1
		return
	if player.is_on_floor():
		var moving := target is MovingBlock and not target is CollapsingBlock
		var edge := _closest(target, player.global_position, 0.0)
		var ride := _floor_before(index) if _stops[index] > 0 else null
		moving = moving or (ride is MovingBlock and not ride is CollapsingBlock)
		if moving and (_gap(player, edge) > 3.4 or absf(above) > 2.6):
			# Wait at the edge for the platform.
			if ride:
				var wait_at := _closest(ride, target.global_position, 0.8)
				if _gap(player, wait_at) > 0.3:
					input.move = _way(player, wait_at)
			return
		input.move = _way(player, aim)
		var ahead := player.global_position + input.move * 0.45
		var is_far := above > 0.35 or _gap(player, edge) > 2.2
		if (above > 0.35 and _gap(player, edge) < 1.7) or _is_swatter_near(player):
			input.press_jump()
		elif not _has_floor(ahead) and _gap(player, edge) > 0.7:
			input.press_jump()
			# A short hop is enough for a short gap.
			input.jump_held = is_far
		return
	# Steer to where the target will be when the bot comes down.
	var fall := maxf(player.velocity.y, 0.0) / 24.0
	fall += sqrt(2.0 * maxf(-above + player.velocity.y ** 2 / 48.0, 0.0) / 24.0)
	if target is MovingBlock:
		var later := (target as MovingBlock).pose_at(_level.clock + fall).origin
		aim += later - (target as MovingBlock).position
	var wanted := (aim - player.global_position) * Vector3(1, 0, 1) / maxf(fall, 0.15)
	var change := wanted.limit_length(6.0) - player.velocity * Vector3(1, 0, 1)
	input.move = (change * 0.8).limit_length()
	# Hands only reach for an edge the player steers at.
	if above > 0.6 and player.velocity.y < 1.0:
		input.move = _way(player, _closest(target, player.global_position, 0.7))


## Too high for one: A starts on B's head, climbs up and pulls B after.
func _climb_wall() -> void:
	var foot := _block("SecondFloor")
	var wall := _block("TallWall")
	var forward := (wall.global_position - foot.global_position) * Vector3(1, 0, 1)
	forward = forward.normalized()
	var base := foot.global_position + forward * 3.0
	_world.simulation.teleport([
		Transform3D(Basis.IDENTITY, base + Vector3.UP * 1.5), Transform3D(Basis.IDENTITY, base)
	])
	await _hold(0.3)
	_world.input_a.move = forward
	_world.input_a.press_jump()
	await _hold(1.0)
	_world.input_a.press_jump()
	await _hold(0.8)
	await _pull_up(_world.a, _world.input_a, _world.b, _world.input_b, forward, wall)


## A holds the button, B rides up and pulls A after.
func _ride_piston() -> void:
	var piston := _block("Piston")
	var office := _block("SiteOffice")
	var plate := _level.find_child("Plate", true, false) as Node3D
	_world.simulation.teleport([
		Transform3D(Basis.IDENTITY, plate.global_position + Vector3.UP * 0.1),
		Transform3D(Basis.IDENTITY, piston.global_position + Vector3.UP * 0.1),
	])
	await _hold(2.5)
	var forward := (office.global_position - plate.global_position) * Vector3(1, 0, 0)
	forward = forward.normalized()
	_world.input_b.move = forward
	_world.input_b.press_jump()
	await _hold(0.7)
	_world.input_b.move = Vector3.ZERO
	await _hold(0.6)
	await _pull_up(_world.b, _world.input_b, _world.a, _world.input_a, forward, office)


func _pull_up(
	top: Player, top_input: ScriptedCommandSource, low: Player, low_input: ScriptedCommandSource,
	forward: Vector3, wall: Node3D
) -> void:
	var reached := top.is_on_floor() and _is_over(wall, top.global_position)
	print("    first one up: ", reached)
	top_input.move = Vector3.ZERO
	top_input.pull_held = true
	low_input.move = forward
	for i in 24:
		if low.is_on_floor() and _is_over(wall, low.global_position):
			break
		low_input.press_jump()
		await _hold(0.4)
	var both := (
		_is_over(wall, low.global_position)
		and low.global_position.y > wall.global_position.y - 0.2 and reached
	)
	print("    both up: ", both)
	if both:
		_stops = [_stops[0] + 1, _stops[1] + 1]
	else:
		_falls += 1
		_respawn()


func _hold(seconds: float) -> void:
	await _world.seconds(seconds)
	_time += seconds


func _is_block(stop: String) -> bool:
	return stop != "wall" and stop != "piston"


func _block(block_name: String) -> Node3D:
	for parent: String in ["Blocks/", "Parts/"]:
		var node := _level.get_node_or_null(parent + block_name) as Node3D
		if node:
			return node
	push_error("No block called " + block_name)
	return null


## What a bot stands on while it heads for its current stop.
func _floor_before(index: int) -> Node3D:
	return _floor_before_stop(_stops[index])


func _floor_before_stop(next: int) -> Node3D:
	var stop: String = _route[next - 1]
	return _block({"wall": "TallWall", "piston": "SiteOffice"}.get(stop, stop))


func _size(block: Node3D) -> Vector3:
	return block.get("size")


## Closest point on the top of a block, staying margin away from its edges.
func _closest(block: Node3D, point: Vector3, margin: float) -> Vector3:
	var local := block.global_transform.affine_inverse() * point
	var half := _size(block) * 0.5
	var x := maxf(half.x - margin, 0.0)
	var z := maxf(half.z - margin, 0.0)
	return block.global_transform * Vector3(clampf(local.x, -x, x), 0.0, clampf(local.z, -z, z))


func _is_over(block: Node3D, point: Vector3) -> bool:
	return Vector2(point.x, point.z).distance_to(
		Vector2(_closest(block, point, 0.0).x, _closest(block, point, 0.0).z)
	) < 0.1


func _gap(player: Player, point: Vector3) -> float:
	return Vector2(player.global_position.x - point.x, player.global_position.z - point.z).length()


func _way(player: Player, point: Vector3) -> Vector3:
	return ((point - player.global_position) * Vector3(1, 0, 1)).normalized()


func _has_floor(point: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(
		point + Vector3.UP * 0.3, point + Vector3.DOWN * 0.6, 1
	)
	return not _world.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _is_swatter_near(player: Player) -> bool:
	for swatter in _level._swatters:
		if swatter.kind == Swatter.Kind.SPINNING_BAR:
			var local := swatter.global_transform.affine_inverse() * player.global_position
			if absf(local.x) < swatter.length + 0.4 and absf(local.z) < 1.1:
				return true
	return false
