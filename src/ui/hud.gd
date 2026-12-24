class_name Hud
extends CanvasLayer
## Controls help, fall counter and the game's running commentary.

const WIN_LINE := "You made it! Together! Nobody is more surprised than us."
const FALL_LINES: Array[String] = [
	"%s would like to blame the rope.",
	"%s fell. The other one was \"just standing there\".",
	"%s tested gravity. It still works.",
	"%s has left the platform. Trust issues: justified.",
	"%s insists that was a strategy.",
]

var _message_left := 0.0

@onready var _message: Label = $Message
@onready var _falls: Label = $Falls
@onready var _help: Control = $Help


func _process(delta: float) -> void:
	_message_left -= delta
	_message.modulate.a = clampf(_message_left * 2.0, 0.0, 1.0)


func show_message(text: String, seconds: float) -> void:
	_message.text = text
	_message_left = seconds


func show_fall(player_name: String, count: int) -> void:
	_falls.text = "Falls: %d" % count
	show_message(FALL_LINES.pick_random() % player_name, 3.5)


func toggle_help() -> void:
	_help.visible = not _help.visible
