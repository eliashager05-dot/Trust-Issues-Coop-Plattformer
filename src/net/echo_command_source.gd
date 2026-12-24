class_name EchoCommandSource
extends CommandSource
## On the friend's machine: keeps repeating what the host was last seen doing.
##
## Jumps are left out. They arrive as a change of speed in the next snapshot.

var latest := PlayerCommand.new()


func next_command() -> PlayerCommand:
	return latest.duplicate_held()
