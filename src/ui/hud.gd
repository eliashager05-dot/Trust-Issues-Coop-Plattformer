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
@onready var _network: Label = $Network
@onready var _names: Array[Label] = [$NameBlame, $NameExcuse]


func _process(delta: float) -> void:
	_message_left -= delta
	_message.modulate.a = clampf(_message_left * 2.0, 0.0, 1.0)


func show_message(text: String, seconds: float) -> void:
	_message.text = text
	_message_left = seconds


func show_fall(player_name: String, count: int) -> void:
	_falls.text = "Falls: %d" % count
	show_message(FALL_LINES.pick_random() % player_name, 3.5)


## Online, this screen belongs to one player: no split, no second set of keys.
func show_single_view(player_index: int) -> void:
	($Divider as Control).hide()
	for i in _names.size():
		_names[i].visible = i == player_index
	var own_name := _names[player_index]
	var width := own_name.size.x
	own_name.anchor_left = 0.0
	own_name.anchor_right = 0.0
	own_name.offset_left = 24.0
	own_name.offset_right = 24.0 + width
	($Help/Blame as Control).hide()
	($Help/Excuse as Control).hide()
	($Help/Single as Control).show()


## Connection details under the fall counter. An empty text hides them.
func show_network(text: String) -> void:
	_network.text = text
	_network.visible = not text.is_empty()


func toggle_help() -> void:
	_help.visible = not _help.visible
