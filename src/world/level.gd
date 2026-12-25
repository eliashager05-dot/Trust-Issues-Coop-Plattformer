class_name Level
extends Node3D
## Everything that moves or keeps score in a level.
##
## CoopSimulation calls advance() before and react() after the players move.
## Moving parts follow the clock, so online play only has to agree on the clock
## and on the few things listed in save_state().

signal checkpoint_reached(index: int)
signal duck_found(found: int, total: int)
signal bounced(player: Player)
## A collapsing block was stepped on.
signal cracked
## A player was hit by a swatter.
signal whacked(player: Player)
signal plate_pressed
signal plate_released
signal goal_reached
## Online, on the friend's machine: the host has started the level over.
signal restarted

## Players below this height have fallen out of the level.
@export var fall_height := -14.0
## Below an active checkpoint, falling this far is enough.
@export var fall_depth := 13.0
@export var spawn_points: Array[Marker3D] = []

## Seconds since the level started, in simulation time.
var clock := 0.0
var active_checkpoint := -1
## Clock time at which this attempt began.
var started_at := 0.0
## Online, only the host decides about checkpoints and ducks.
var is_authority := true

var checkpoints: Array[Checkpoint] = []
var ducks: Array[HiddenDuck] = []
var _movers: Array[MovingBlock] = []
var _collapsing: Array[CollapsingBlock] = []
var _plate_blocks: Array[PlateBlock] = []
var _swatters: Array[Swatter] = []
var _plates: Array[PressurePlate] = []
var _goal: Goal


func _ready() -> void:
	for node in find_children("*", "Node3D", true, false):
		if node is MovingBlock:
			_movers.append(node)
		if node is CollapsingBlock:
			_collapsing.append(node)
		elif node is PlateBlock:
			_plate_blocks.append(node)
		elif node is Swatter:
			_swatters.append(node)
		elif node is PressurePlate:
			_plates.append(node)
		elif node is Checkpoint:
			checkpoints.append(node)
		elif node is HiddenDuck:
			ducks.append(node)
		elif node is Goal:
			_goal = node
			_goal.reached.connect(goal_reached.emit)


func get_spawn_transforms() -> Array[Transform3D]:
	if active_checkpoint >= 0:
		return checkpoints[active_checkpoint].get_spawn_transforms()
	var transforms: Array[Transform3D] = []
	for point in spawn_points:
		transforms.append(point.global_transform)
	return transforms


func get_fall_height() -> float:
	if active_checkpoint >= 0:
		return checkpoints[active_checkpoint].global_position.y - fall_depth
	return fall_height


func get_found_ducks() -> int:
	return ducks.filter(func(duck: HiddenDuck) -> bool: return duck.is_found).size()


## Back to the very beginning, ducks included.
func reset_progress() -> void:
	active_checkpoint = -1
	started_at = clock
	for checkpoint in checkpoints:
		checkpoint.deactivate()
	for duck in ducks:
		duck.put_back()
	if _goal:
		_goal.reset()


## Moves all parts to where they belong in this tick.
func advance(delta: float) -> void:
	clock += delta
	for mover in _movers:
		mover.advance(clock, delta)
	for swatter in _swatters:
		swatter.advance(clock, delta)


## Lets the level respond to where the players are now.
func react(players: Array[Player]) -> void:
	for player in players:
		_react_to_floor(player)
		for swatter in _swatters:
			if swatter.hit(player):
				whacked.emit(player)
	for plate in _plates:
		if plate.update(players):
			(plate_pressed if plate.is_pressed else plate_released).emit()
	if is_authority:
		_look_for_progress(players)


func _react_to_floor(player: Player) -> void:
	if player.floor_body is CollapsingBlock:
		if (player.floor_body as CollapsingBlock).trigger(clock):
			cracked.emit()
	elif player.floor_body is BouncePad:
		(player.floor_body as BouncePad).bounce(player)
		bounced.emit(player)


func _look_for_progress(players: Array[Player]) -> void:
	for player in players:
		for i in range(active_checkpoint + 1, checkpoints.size()):
			if checkpoints[i].is_touched_by(player):
				_activate_checkpoint(i)
		for duck in ducks:
			if not duck.is_found and duck.is_touched_by(player):
				duck.is_found = true
				duck_found.emit(get_found_ducks(), ducks.size())


func _activate_checkpoint(index: int) -> void:
	active_checkpoint = index
	checkpoints[index].activate()
	checkpoint_reached.emit(index)


func save_state() -> Array:
	return [
		clock,
		active_checkpoint,
		ducks.map(func(duck: HiddenDuck) -> bool: return duck.is_found),
		_collapsing.map(func(block: CollapsingBlock) -> float: return block.triggered_at),
		_plate_blocks.map(func(block: PlateBlock) -> float: return block.progress),
	]


## Follows the host. ticks_ahead is how many ticks this machine is in front of the
## moment the state describes.
func load_state(state: Array, ticks_ahead: int, delta: float) -> void:
	var error: float = state[0] + ticks_ahead * delta - clock
	clock += error if absf(error) > 0.5 else error * 0.1
	if state[1] < active_checkpoint:
		reset_progress()
		restarted.emit()
	elif state[1] > active_checkpoint:
		_activate_checkpoint(state[1])
	for i in ducks.size():
		if state[2][i] and not ducks[i].is_found:
			ducks[i].is_found = true
			duck_found.emit(get_found_ducks(), ducks.size())
	for i in _collapsing.size():
		_follow_collapse(_collapsing[i], state[3][i], state[0])
	for i in _plate_blocks.size():
		var gap: float = state[4][i] - _plate_blocks[i].progress
		# While moving, the difference is mostly lag. Only ends are certain.
		_plate_blocks[i].progress += gap * 0.05


## Both machines notice a footstep by themselves. The host's version wins.
func _follow_collapse(block: CollapsingBlock, host_time: float, host_clock: float) -> void:
	if host_time > block.triggered_at + 0.01:
		block.triggered_at = host_time
	elif host_time < block.triggered_at - 0.01 and host_clock > block.triggered_at + 0.3:
		# The host would have seen this step by now, so it never happened.
		block.triggered_at = host_time
