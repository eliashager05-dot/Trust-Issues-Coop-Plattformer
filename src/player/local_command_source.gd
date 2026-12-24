class_name LocalCommandSource
extends CommandSource
## Turns this machine's keyboard, mouse and gamepads into commands.
##
## Actions are looked up by prefix ("p1" reads "p1_left", "p1_jump", ...), so
## both players share this script.

@export var action_prefix := "p1"
@export var camera: OrbitCamera
@export var use_mouse_look := false
@export var mouse_sensitivity := 0.0028
## Turn rate for keys and sticks, in radians per second.
@export var look_speed := 2.8


func _input(event: InputEvent) -> void:
	if not use_mouse_look or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	var motion := event as InputEventMouseMotion
	if motion:
		camera.rotate_view(-motion.screen_relative * mouse_sensitivity)


func _process(delta: float) -> void:
	var look := Input.get_vector(
		_action("look_left"), _action("look_right"), _action("look_up"), _action("look_down")
	)
	camera.rotate_view(-look * look_speed * delta)


func next_command() -> PlayerCommand:
	var command := PlayerCommand.new()
	var stick := Input.get_vector(
		_action("left"), _action("right"), _action("forward"), _action("back")
	)
	command.move = Vector3(stick.x, 0.0, stick.y).rotated(Vector3.UP, camera.yaw)
	command.jump_pressed = Input.is_action_just_pressed(_action("jump"))
	command.jump_held = Input.is_action_pressed(_action("jump"))
	command.pull_held = Input.is_action_pressed(_action("pull"))
	return command


func _action(action: String) -> StringName:
	return StringName(action_prefix + "_" + action)
