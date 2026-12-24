class_name CommandSource
extends Node
## Base class for anything that can drive a player.


## Called exactly once per physics tick by the simulation.
func next_command() -> PlayerCommand:
	return PlayerCommand.new()
