class_name PauseMenu
extends CanvasLayer
## Pauses the game and frees the mouse.

signal restart_requested

@onready var _resume: Button = %Resume


func _ready() -> void:
	hide()
	_resume.pressed.connect(set_open.bind(false))
	(%Restart as Button).pressed.connect(func() -> void: restart_requested.emit())
	(%Quit as Button).pressed.connect(func() -> void: get_tree().quit())


func _input(event: InputEvent) -> void:
	if event.is_action_pressed(&"pause"):
		set_open(not visible)
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready() and not visible:
		set_open(true)


func set_open(open: bool) -> void:
	visible = open
	get_tree().paused = open
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED
	if open:
		_resume.grab_focus()
