class_name CoopSimulation
extends Node
## Runs one tick of the shared gameplay simulation in a fixed order.
##
## This is the only node that advances the players and the rope. Online, both
## machines run it, and OnlineSync keeps the two in agreement.

## One tick is done. Ticks are counted from 0.
signal ticked(tick: int)

var players: Array[Player] = []
var sources: Array[CommandSource] = []
var rope: Rope
## What each player did in the last tick.
var last_commands: Array[PlayerCommand] = [PlayerCommand.new(), PlayerCommand.new()]
## Player whose commands get rounded the way sending them does, or -1.
var quantize_index := -1
var falls := 0
## Optional. Tests can run without one.
var level: Level

var _tick := 0


func setup(new_players: Array[Player], new_sources: Array[CommandSource], new_rope: Rope) -> void:
	players = new_players
	sources = new_sources
	rope = new_rope
	rope.attach(players[0], players[1])
	for player in players:
		rope.snapped_tight.connect(player.take_yank)


func _physics_process(delta: float) -> void:
	if rope == null:
		return
	if level:
		level.advance(delta)
	for i in players.size():
		var command := sources[i].next_command()
		if i == quantize_index:
			command = RemoteCommandSource.quantize(command)
		last_commands[i] = command
		players[i].apply_command(command, delta)
	rope.apply_tension(delta)
	for player in players:
		player.move()
	if level:
		level.react(players)
	ticked.emit(_tick)
	_tick += 1


## Moves both players at once and gives them a fresh rope.
func teleport(targets: Array[Transform3D]) -> void:
	for i in players.size():
		players[i].teleport(targets[i])
	rope.rebuild()
