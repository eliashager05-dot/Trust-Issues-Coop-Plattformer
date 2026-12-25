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

## Highest number of falls for each verdict.
const VERDICTS: Dictionary[int, String] = {
	0: "Zero falls. Which one of you is the robot?",
	5: "Suspiciously competent. Friendship status: engaged.",
	15: "Only a few betrayals. Friendship status: stable.",
	30: "That was mostly falling. Friendship status: it's complicated.",
	60: "Gravity would like to thank its sponsors. Friendship status: on a break.",
}
const WORST_VERDICT := "The rope has asked for a new pair. Friendship status: legally disputed."

## Where the network label sits without and with the duck counter above it.
const NETWORK_TOP := 60.0
const NETWORK_TOP_BELOW_DUCKS := 92.0

var _message_left := 0.0

@onready var _message: Label = $Message
@onready var _falls: Label = $Falls
@onready var _help: Control = $Help
@onready var _network: Label = $Network
@onready var _ducks: Label = $Ducks
@onready var _finish: Control = $Finish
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


## Hidden ducks found so far. Levels without ducks do not show the counter.
func show_ducks(found: int, total: int) -> void:
	_ducks.text = "Ducks: %d/%d" % [found, total]
	_ducks.visible = total > 0
	var height := _network.offset_bottom - _network.offset_top
	_network.offset_top = NETWORK_TOP_BELOW_DUCKS if _ducks.visible else NETWORK_TOP
	_network.offset_bottom = _network.offset_top + height


## The end card. Stays until hide_finish().
func show_finish(seconds: float, falls: int, found: int, total: int) -> void:
	var whole := floori(seconds)
	var lines := PackedStringArray([
		"Time  %d:%02d" % [whole / 60, whole % 60],
		"Falls  %d" % falls,
	])
	if total > 0:
		lines.append("Ducks  %d of %d" % [found, total])
	(%FinishStats as Label).text = "\n".join(lines)
	(%FinishVerdict as Label).text = _verdict(falls)
	_message_left = 0.0
	_finish.show()


func hide_finish() -> void:
	_finish.hide()


func _verdict(falls: int) -> String:
	for limit in VERDICTS:
		if falls <= limit:
			return VERDICTS[limit]
	return WORST_VERDICT


func toggle_help() -> void:
	_help.visible = not _help.visible
