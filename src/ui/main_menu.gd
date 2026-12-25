class_name MainMenu
extends Control
## The first screen: play here, host a game for a friend or join one.

const GAME_SCENE := "res://scenes/game.tscn"
const SETTINGS_PATH := "user://settings.cfg"
const JOKES: Array[String] = [
	"Two friends. One rope. Zero trust.",
	"Friendship: now with a load limit.",
	"It was definitely the other one's fault.",
	"No friendships were harmed. Yet.",
]

@onready var _pages: Array[Control] = [%MainPage, %HostPage, %JoinPage]
@onready var _message: Label = %Message
@onready var _addresses: Label = %Addresses
@onready var _copy: Button = %Copy
@onready var _address: LineEdit = %Address
@onready var _join: Button = %Join


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	(%Joke as Label).text = JOKES.pick_random()
	(%PlayHere as Button).pressed.connect(_play_here)
	(%HostGame as Button).pressed.connect(_host)
	(%JoinGame as Button).pressed.connect(_open_join_page)
	(%Quit as Button).pressed.connect(func() -> void: get_tree().quit())
	_copy.pressed.connect(_copy_address)
	(%HostCancel as Button).pressed.connect(_cancel)
	_join.pressed.connect(_connect_to_host)
	_address.text_submitted.connect(func(_text: String) -> void: _connect_to_host())
	(%JoinCancel as Button).pressed.connect(_cancel)
	Net.failed.connect(_on_failed)
	_address.text = _load_address()
	_show_page(%MainPage, %PlayHere)
	_message.text = Net.last_message
	Net.last_message = ""


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel") and not (%MainPage as Control).visible:
		_cancel()
		get_viewport().set_input_as_handled()


func _play_here() -> void:
	Net.leave()
	get_tree().change_scene_to_file(GAME_SCENE)


func _host() -> void:
	if Net.host() != OK:
		_message.text = (
			"Could not open the game for your friend.\nIs another copy already hosting on this PC?"
		)
		return
	var lines := PackedStringArray()
	for address in _lan_addresses():
		lines.append(_with_port(address))
	_addresses.text = "\n".join(lines) if not lines.is_empty() else "No network found"
	_copy.disabled = lines.is_empty()
	_copy.text = "Copy address"
	_message.text = ""
	_show_page(%HostPage, %HostCancel if lines.is_empty() else _copy)


func _copy_address() -> void:
	DisplayServer.clipboard_set(_addresses.text.get_slice("\n", 0))
	_copy.text = "Copied!"


func _open_join_page() -> void:
	_message.text = ""
	_set_connecting(false)
	_show_page(%JoinPage, _address)


func _connect_to_host() -> void:
	var address := _address.text.strip_edges()
	if _join.disabled:
		return
	if address.is_empty():
		_message.text = "Type the address your friend sees on their screen."
		return
	_save_address(address)
	if Net.join(address) != OK:
		_message.text = "That address does not look right. It should look like 192.168.0.12"
		return
	_message.text = ""
	_set_connecting(true)


func _set_connecting(connecting: bool) -> void:
	_join.disabled = connecting
	_join.text = "Connecting..." if connecting else "Join"
	_address.editable = not connecting
	if connecting:
		(%JoinCancel as Button).grab_focus()


func _cancel() -> void:
	Net.leave()
	_message.text = ""
	_show_page(%MainPage, %PlayHere)


func _on_failed(reason: String) -> void:
	_message.text = reason
	if (%JoinPage as Control).visible:
		_set_connecting(false)
		_address.grab_focus()
	else:
		_show_page(%MainPage, %PlayHere)


func _show_page(page: Control, focus: Control) -> void:
	for other in _pages:
		other.visible = other == page
	focus.grab_focus()


## Addresses a friend can reach, most likely one first. Home networks usually
## hand out 192.168.x.x; VPNs such as Tailscale use 100.x.x.x.
func _lan_addresses() -> Array[String]:
	var found: Array[String] = []
	for prefix: String in ["192.168.", "10.", "172.", "100."]:
		for address in IP.get_local_addresses():
			if address.begins_with(prefix) and address not in found:
				found.append(address)
	return found.slice(0, 4)


func _with_port(address: String) -> String:
	return "%s:%d" % [address, Net.DEFAULT_PORT]


func _load_address() -> String:
	var settings := ConfigFile.new()
	settings.load(SETTINGS_PATH)
	return settings.get_value("online", "last_address", "")


func _save_address(address: String) -> void:
	var settings := ConfigFile.new()
	settings.load(SETTINGS_PATH)
	settings.set_value("online", "last_address", address)
	settings.save(SETTINGS_PATH)
