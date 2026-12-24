class_name ScriptedCommandSource
extends CommandSource
## Drives a player from a test.

var move := Vector3.ZERO
var jump_held := false
var pull_held := false

var _jump_queued := false


func press_jump() -> void:
	_jump_queued = true
	jump_held = true


func next_command() -> PlayerCommand:
	var command := PlayerCommand.new()
	command.move = move
	command.jump_pressed = _jump_queued
	command.jump_held = jump_held
	command.pull_held = pull_held
	_jump_queued = false
	return command
