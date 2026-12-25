class_name RemoteCommandSource
extends CommandSource
## On the host: plays back the friend's commands, one per tick.
##
## Every packet repeats the last few commands, so a lost packet costs nothing.
## When commands arrive late, the last one is repeated until they do.

## Commands per packet. Has to cover a few lost packets in a row.
const COMMANDS_PER_PACKET := 12
const BYTES_PER_COMMAND := 3
const PRESSED := 1
const HELD := 2
const PULL := 4
const MOVING := 8
## How many ticks in a row the queue must be too long before it is shortened.
const PATIENCE := 120
const MAX_SPARE := 3

## Number of the last command that was used.
var acknowledged := -1
## Ticks simulated since then without a new command.
var starved := 0

var _queue: Dictionary[int, PlayerCommand] = {}
var _last := PlayerCommand.new()
var _shortest_queue := 1000
var _patience_left := PATIENCE


## Commands must be ordered. first is the number of the first one.
static func pack(first: int, commands: Array[PlayerCommand]) -> PackedByteArray:
	var packet := PackedByteArray()
	packet.resize(4)
	packet.encode_u32(0, first)
	for command in commands:
		var bits := 0
		bits |= PRESSED if command.jump_pressed else 0
		bits |= HELD if command.jump_held else 0
		bits |= PULL if command.pull_held else 0
		bits |= MOVING if not command.move.is_zero_approx() else 0
		var angle := fposmod(atan2(command.move.z, command.move.x), TAU) / TAU
		packet.append(bits)
		packet.append(roundi(angle * 255.0) % 255)
		packet.append(roundi(minf(command.move.length(), 1.0) * 255.0))
	return packet


## What a command looks like after sending it. The sender must play this one
## too, or both sides would slowly drift apart.
static func quantize(command: PlayerCommand) -> PlayerCommand:
	return unpack_one(pack(0, [command]))


static func unpack_one(packet: PackedByteArray) -> PlayerCommand:
	return _unpack(packet, 4)


func receive(packet: PackedByteArray) -> void:
	if packet.size() < 4 or (packet.size() - 4) % BYTES_PER_COMMAND != 0:
		return
	var number := packet.decode_u32(0)
	for offset in range(4, packet.size(), BYTES_PER_COMMAND):
		if number > acknowledged and number < acknowledged + 1000:
			_queue[number] = _unpack(packet, offset)
		number += 1


func next_command() -> PlayerCommand:
	_shorten_queue()
	var next := acknowledged + 1
	if not _queue.has(next) and not _queue.is_empty():
		# Lost for good if newer ones are here, because packets overlap.
		next = _queue.keys().min()
	if _queue.has(next):
		_last = _queue[next]
		_queue.erase(next)
		acknowledged = next
		starved = 0
		return _last
	starved += 1
	_last = _last.duplicate_held()
	return _last


## After a hiccup a backlog remains, which would be extra lag forever.
func _shorten_queue() -> void:
	_shortest_queue = mini(_shortest_queue, _queue.size())
	_patience_left -= 1
	if _patience_left > 0:
		return
	if _shortest_queue > MAX_SPARE:
		var numbers := _queue.keys()
		numbers.sort()
		for number: int in numbers.slice(0, _shortest_queue - MAX_SPARE + 1):
			# Never swallow a jump.
			if _queue[number].jump_pressed:
				break
			_queue.erase(number)
			acknowledged = number
	_shortest_queue = 1000
	_patience_left = PATIENCE


static func _unpack(packet: PackedByteArray, offset: int) -> PlayerCommand:
	var command := PlayerCommand.new()
	var bits := packet[offset]
	command.jump_pressed = bits & PRESSED != 0
	command.jump_held = bits & HELD != 0
	command.pull_held = bits & PULL != 0
	if bits & MOVING != 0:
		var angle := packet[offset + 1] / 255.0 * TAU
		var length := packet[offset + 2] / 255.0
		command.move = Vector3(cos(angle), 0.0, sin(angle)) * length
	return command
