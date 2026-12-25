class_name PlayerCommand
extends RefCounted
## One tick of intent for one player.
##
## The simulation only ever sees commands, never raw input. A command can come
## from a keyboard, a gamepad, a test script or (later) the network.

## Desired direction in world space on the XZ plane, length 0..1.
var move := Vector3.ZERO
## True only on the tick the jump button went down.
var jump_pressed := false
## True for as long as the jump button is down.
var jump_held := false
## True for as long as the player hauls in the rope and braces.
var pull_held := false


## The same command one tick later: buttons are still down, but not newly so.
func duplicate_held() -> PlayerCommand:
	var copy := PlayerCommand.new()
	copy.move = move
	copy.jump_held = jump_held
	copy.pull_held = pull_held
	return copy
