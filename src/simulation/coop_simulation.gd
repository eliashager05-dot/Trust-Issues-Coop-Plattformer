class_name CoopSimulation
extends Node
## Runs one tick of the shared gameplay simulation in a fixed order.
##
## This is the only node that advances the players and the rope. For online play
## the host runs it with commands received from the client, and nothing in the
## player or rope code has to change.

var players: Array[Player] = []
var sources: Array[CommandSource] = []
var rope: Rope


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
	for i in players.size():
		players[i].apply_command(sources[i].next_command(), delta)
	rope.apply_tension(delta)
	for player in players:
		player.move()


## Moves both players at once and gives them a fresh rope.
func teleport(targets: Array[Transform3D]) -> void:
	for i in players.size():
		players[i].teleport(targets[i])
	rope.rebuild()
