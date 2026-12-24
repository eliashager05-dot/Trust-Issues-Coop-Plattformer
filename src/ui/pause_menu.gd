class_name PauseMenu
extends CanvasLayer
## Pauses the game and frees the mouse.
##
## Online nothing pauses: a friend is still out there, attached to the rope.

signal restart_requested
signal leave_requested

const OFFLINE_TITLE := "Taking a break\nfrom each other"
const ONLINE_TITLE := "The game goes on.\nSo does your friend."

@onready var _resume: Button = %Resume


func _ready() -> void:
	hide()
	_resume.pressed.connect(set_open.bind(false))
	(%Restart as Button).pressed.connect(func() -> void: restart_requested.emit())
	(%Leave as Button).pressed.connect(func() -> void: leave_requested.emit())
	(%Quit as Button).pressed.connect(func() -> void: get_tree().quit())


func _input(event: InputEvent) -> void:
	if event.is_action_pressed(&"pause"):
		set_open(not visible)
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what != NOTIFICATION_APPLICATION_FOCUS_OUT or not is_node_ready():
		return
	if not visible and not Net.is_online():
		set_open(true)


func set_open(open: bool) -> void:
	visible = open
	get_tree().paused = open and not Net.is_online()
	(%Title as Label).text = ONLINE_TITLE if Net.is_online() else OFFLINE_TITLE
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED
	if open:
		_resume.grab_focus()
