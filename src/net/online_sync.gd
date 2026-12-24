class_name OnlineSync
extends Node
## Keeps two copies of the game in agreement.
##
## Both machines run the whole simulation, rope included. The host's copy is the
## truth. The friend's copy runs ahead by the travel time of a message, so their
## own controls respond at once. The host sends snapshots that say "this is where
## you both were after your command number N". The friend compares that with their
## own memory of command N and gently corrects the present by the difference.

const TICKS_PER_COMMAND_PACKET := 2
const TICKS_PER_SNAPSHOT := 3
const TICKS_PER_PROPS := 12
## Ticks the friend remembers. Two seconds is far beyond any playable lag.
const MEMORY := 240
## Position errors above this, in metres, are fixed at once instead of smoothly.
const SNAP_DISTANCE := 2.0
## Differences below these are left alone, so that nobody jitters while standing.
const POSITION_TOLERANCE := 0.01
const VELOCITY_TOLERANCE := 0.05
## Share of an error that one snapshot corrects.
const POSITION_BLEND := 0.25
const OWN_VELOCITY_BLEND := 0.3
## Snapshots in a row that must disagree about a state before it is changed.
## Falling over one tick earlier or later than the host is no disagreement.
const STATE_PATIENCE := 3

## Largest position error of the latest snapshot, for display and tests.
var last_error := 0.0

var _simulation: CoopSimulation
var _own_index := 0
var _remote := RemoteCommandSource.new()
var _echo := EchoCommandSource.new()
var _sent: Array[PlayerCommand] = []
## One entry per tick: Array of [position, velocity, state] for both players.
var _memory: Dictionary[int, Array] = {}
var _disagreements: Array[int] = [0, 0]
var _life := 0
var _newest_ack := -1
var _props: Array[RigidBody3D] = []
var _respawn: Callable


## Respawn is called with the number of falls when the host has reset the pair.
func setup(simulation: CoopSimulation, props: Array[RigidBody3D], respawn: Callable) -> void:
	_simulation = simulation
	_props = props
	_respawn = respawn
	_own_index = 0 if Net.is_host() else 1
	add_child(_remote)
	add_child(_echo)
	simulation.sources[1 - _own_index] = _remote if Net.is_host() else _echo
	simulation.ticked.connect(_on_ticked)
	if Net.is_host():
		Net.commands_received.connect(_remote.receive)
	else:
		simulation.quantize_index = _own_index
		Net.snapshot_received.connect(_on_snapshot)
		Net.props_received.connect(_on_props)


## On the host: tells the friend that a new life has begun.
func announce_respawn() -> void:
	_life += 1


func _on_ticked(tick: int) -> void:
	if Net.is_host():
		if tick % TICKS_PER_SNAPSHOT == 0:
			Net.send_snapshot(_take_snapshot())
		if tick % TICKS_PER_PROPS == 0:
			Net.send_props(_props.map(func(prop: RigidBody3D) -> Array:
				return [prop.global_transform, prop.linear_velocity, prop.angular_velocity]
			))
		return
	_sent.append(_simulation.last_commands[_own_index])
	if _sent.size() > RemoteCommandSource.COMMANDS_PER_PACKET:
		_sent.pop_front()
	if tick % TICKS_PER_COMMAND_PACKET == 0:
		Net.send_commands(RemoteCommandSource.pack(tick - _sent.size() + 1, _sent))
	var entry := []
	for player in _simulation.players:
		entry.append([player.global_position, player.velocity, player.state])
	_memory[tick] = entry
	_memory.erase(tick - MEMORY)


func _take_snapshot() -> Array:
	var host_command := _simulation.last_commands[_own_index]
	return [
		_remote.acknowledged,
		_remote.acknowledged + _remote.starved,
		_life,
		_simulation.falls,
		_simulation.rope.reel,
		RemoteCommandSource.pack(0, [host_command]),
		_simulation.players[0].save_state(),
		_simulation.players[1].save_state(),
	]


func _on_snapshot(snapshot: Array) -> void:
	var acknowledged: int = snapshot[0]
	var tick: int = snapshot[1]
	var life: int = snapshot[2]
	if life < _life or acknowledged < _newest_ack:
		return
	_newest_ack = acknowledged
	if life > _life:
		_life = life
		_memory.clear()
		_disagreements = [0, 0]
		_respawn.call(snapshot[3])
		return
	_echo.latest = RemoteCommandSource.unpack_one(snapshot[5])
	if not _memory.has(tick):
		return
	_simulation.rope.reel = lerpf(_simulation.rope.reel, snapshot[4], 0.1)
	last_error = 0.0
	for i in 2:
		_correct(i, tick, snapshot[6 + i])


func _correct(index: int, tick: int, truth: Array) -> void:
	var player := _simulation.players[index]
	var remembered: Array = _memory[tick][index]
	var position_error: Vector3 = truth[0] - remembered[0]
	var velocity_error: Vector3 = truth[1] - remembered[1]
	last_error = maxf(last_error, position_error.length())

	var state: int = truth[2]
	_disagreements[index] = _disagreements[index] + 1 if state != remembered[2] else 0
	var change_state := _disagreements[index] >= STATE_PATIENCE

	if (
		not change_state
		and position_error.length() < POSITION_TOLERANCE
		and velocity_error.length() < VELOCITY_TOLERANCE
	):
		return

	var snap := position_error.length() > SNAP_DISTANCE
	var is_own := index == _own_index
	var position_fix := position_error * (1.0 if snap else POSITION_BLEND)
	var velocity_fix := velocity_error * (OWN_VELOCITY_BLEND if is_own and not snap else 1.0)
	if not is_own and player.is_on_floor() and not snap:
		# Already landed here. Old news about the fall would make them land again.
		velocity_fix.y = maxf(velocity_fix.y, 0.0)
	player.global_position += position_fix
	player.velocity += velocity_fix
	if change_state:
		_disagreements[index] = 0
		player.load_state(truth)
	if snap:
		player.reset_physics_interpolation()

	# The past has to match the corrected present, or the next snapshot, which
	# describes a moment before this correction, would correct it again.
	for past: int in _memory:
		if past >= tick:
			var entry: Array = _memory[past][index]
			entry[0] += position_fix
			entry[1] += velocity_fix
			if change_state:
				entry[2] = state


func _on_props(props: Array) -> void:
	for i in mini(props.size(), _props.size()):
		var truth: Transform3D = props[i][0]
		var prop := _props[i]
		if prop.global_position.distance_to(truth.origin) < 0.05:
			continue
		prop.global_transform = truth
		prop.linear_velocity = props[i][1]
		prop.angular_velocity = props[i][2]
