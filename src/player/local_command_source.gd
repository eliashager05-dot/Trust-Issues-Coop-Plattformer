class_name LocalCommandSource
extends CommandSource
## Turns this machine's keyboard, mouse and gamepads into commands.
##
## Actions are looked up by prefix ("p1" reads "p1_left", "p1_jump", ...), so
## both players share this script. Whoever plays online has the machine to
## themselves and may use both sets of controls.

@export var action_prefixes: Array[String] = ["p1"]
@export var camera: OrbitCamera
@export var use_mouse_look := false
@export var mouse_sensitivity := 0.0028
## Turn rate for keys and sticks, in radians per second.
@export var look_speed := 2.8

## Off while a menu is open and the game goes on behind it.
var enabled := true


func _input(event: InputEvent) -> void:
	if not use_mouse_look or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	var motion := event as InputEventMouseMotion
	if motion:
		camera.rotate_view(-motion.screen_relative * mouse_sensitivity)


func _process(delta: float) -> void:
	if not enabled:
		return
	var look := _vector("look_left", "look_right", "look_up", "look_down")
	camera.rotate_view(-look * look_speed * delta)


func next_command() -> PlayerCommand:
	var command := PlayerCommand.new()
	if not enabled:
		return command
	var stick := _vector("left", "right", "forward", "back")
	command.move = Vector3(stick.x, 0.0, stick.y).rotated(Vector3.UP, camera.yaw)
	command.jump_pressed = _any("jump", Input.is_action_just_pressed)
	command.jump_held = _any("jump", Input.is_action_pressed)
	command.pull_held = _any("pull", Input.is_action_pressed)
	return command


func _vector(left: String, right: String, up: String, down: String) -> Vector2:
	var sum := Vector2.ZERO
	for prefix in action_prefixes:
		sum += Input.get_vector(
			_name(prefix, left), _name(prefix, right), _name(prefix, up), _name(prefix, down)
		)
	return sum.limit_length()


func _any(action: String, check: Callable) -> bool:
	for prefix in action_prefixes:
		if check.call(_name(prefix, action)):
			return true
	return false


func _name(prefix: String, action: String) -> StringName:
	return StringName(prefix + "_" + action)
