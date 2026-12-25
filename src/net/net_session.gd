extends Node
## The connection between two copies of the game. Autoloaded as "Net".
##
## Net only moves messages and decides when both sides are ready. What the
## messages mean is up to OnlineSync. All RPCs live here, because this node
## exists on both machines at all times, whatever scene each of them shows.
##
## For trying out a bad connection, start the game with "-- --fake-lag=80"
## (milliseconds, each way) and "--fake-loss=5" (percent).

## Could not connect, while still on the menu.
signal failed(reason: String)
## Both machines have loaded the level.
signal both_ready
signal commands_received(packet: PackedByteArray)
signal snapshot_received(snapshot: Array)
signal props_received(props: Array)
signal respawn_requested
signal restart_requested

const DEFAULT_PORT := 24565
## Raise this whenever messages change, so that mismatched games refuse politely.
const PROTOCOL := 2
const CONNECT_TIMEOUT := 10.0
const GAME_SCENE := "res://scenes/game.tscn"
const MENU_SCENE := "res://scenes/main_menu.tscn"

## Why the last session ended. The menu shows and clears it.
var last_message := ""
var fake_lag := 0.0
var fake_loss := 0.0
## Port to host on. "--port=1234" changes it.
var port := DEFAULT_PORT

var _online := false
var _hosting := false
var _playing := false
var _partner := 0
var _local_ready := false
var _partner_ready := false
var _connect_left := 0.0
var _delayed: Array[Dictionary] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connection_failed.connect(_fail.bind("Nobody answered at that address."))
	multiplayer.server_disconnected.connect(_on_peer_disconnected.bind(1))
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--fake-lag="):
			fake_lag = argument.get_slice("=", 1).to_float() / 1000.0
		elif argument.begins_with("--fake-loss="):
			fake_loss = argument.get_slice("=", 1).to_float() / 100.0
		elif argument.begins_with("--port="):
			port = argument.get_slice("=", 1).to_int()


func _process(delta: float) -> void:
	if _connect_left > 0.0:
		_connect_left -= delta
		if _connect_left <= 0.0:
			_fail("Nobody answered at that address.")
	var now := Time.get_ticks_usec() / 1e6
	while not _delayed.is_empty() and _delayed[0].due <= now:
		var message: Dictionary = _delayed.pop_front()
		_send_now(message.method, message.arguments)


func host() -> Error:
	leave()
	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_server(port, 1)
	if error != OK:
		return error
	multiplayer.multiplayer_peer = peer
	_online = true
	_hosting = true
	return OK


func join(address: String) -> Error:
	leave()
	var ip := address.strip_edges()
	var to_port := DEFAULT_PORT
	# "ip:port", but leave IPv6 addresses alone.
	if ip.count(":") == 1:
		to_port = ip.get_slice(":", 1).to_int()
		ip = ip.get_slice(":", 0)
	if ip.is_empty() or to_port < 1 or to_port > 65535:
		return ERR_INVALID_PARAMETER
	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_client(ip, to_port)
	if error != OK:
		return error
	multiplayer.multiplayer_peer = peer
	_online = true
	_connect_left = CONNECT_TIMEOUT
	return OK


## Ends the session on this side. The other side notices by itself.
func leave() -> void:
	if _online:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_online = false
	_hosting = false
	_playing = false
	_partner = 0
	_local_ready = false
	_partner_ready = false
	_connect_left = 0.0
	_delayed.clear()


func is_online() -> bool:
	return _online


func is_host() -> bool:
	return _online and _hosting


func is_everyone_ready() -> bool:
	return _local_ready and _partner_ready


## The level is loaded here. Call once from the game scene.
func report_ready() -> void:
	_local_ready = true
	_send(&"_receive_ready", [])
	if _partner_ready:
		both_ready.emit()


func send_commands(packet: PackedByteArray) -> void:
	_send(&"_receive_commands", [packet], true)


func send_snapshot(snapshot: Array) -> void:
	_send(&"_receive_snapshot", [snapshot], true)


func send_props(props: Array) -> void:
	_send(&"_receive_props", [props], true)


func request_respawn() -> void:
	_send(&"_receive_respawn_request", [])


func request_restart() -> void:
	_send(&"_receive_restart_request", [])


## Round trip time in milliseconds.
func ping() -> int:
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if enet == null or _partner == 0:
		return 0
	var peer := enet.get_peer(_partner)
	return roundi(
		peer.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME) + fake_lag * 2000.0
	) if peer else 0


func _send(method: StringName, arguments: Array, may_get_lost := false) -> void:
	if _partner == 0 or (may_get_lost and randf() < fake_loss):
		return
	if fake_lag > 0.0:
		var due := Time.get_ticks_usec() / 1e6 + fake_lag
		_delayed.append({"due": due, "method": method, "arguments": arguments})
	else:
		_send_now(method, arguments)


func _send_now(method: StringName, arguments: Array) -> void:
	if _partner != 0:
		rpc_id.callv([_partner, method] + arguments)


func _on_peer_connected(id: int) -> void:
	_partner = id
	_connect_left = 0.0
	# Without this it takes half a minute to notice that a friend's PC is gone.
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	enet.get_peer(id).set_timeout(0, 3000, 8000)
	_receive_hello.rpc_id(id, PROTOCOL)


func _on_peer_disconnected(_id: int) -> void:
	if not _online:
		return
	if _playing:
		_end("Your friend is gone. The rope took it well.")
	elif not _hosting:
		_fail("The other game hung up.")
	else:
		_partner = 0


func _fail(reason: String) -> void:
	leave()
	failed.emit(reason)


func _end(reason: String) -> void:
	leave()
	last_message = reason
	get_tree().paused = false
	get_tree().change_scene_to_file(MENU_SCENE)


@rpc("any_peer", "reliable")
func _receive_hello(protocol: int) -> void:
	if protocol != PROTOCOL:
		if not _hosting:
			_fail("You two have different versions of the game.")
		return
	_playing = true
	get_tree().change_scene_to_file.call_deferred(GAME_SCENE)


@rpc("any_peer", "reliable")
func _receive_ready() -> void:
	_partner_ready = true
	if _local_ready:
		both_ready.emit()


@rpc("any_peer", "unreliable")
func _receive_commands(packet: PackedByteArray) -> void:
	commands_received.emit(packet)


@rpc("any_peer", "unreliable")
func _receive_snapshot(snapshot: Array) -> void:
	if not _hosting:
		snapshot_received.emit(snapshot)


@rpc("any_peer", "unreliable")
func _receive_props(props: Array) -> void:
	if not _hosting:
		props_received.emit(props)


@rpc("any_peer", "reliable")
func _receive_respawn_request() -> void:
	if _hosting:
		respawn_requested.emit()


@rpc("any_peer", "reliable")
func _receive_restart_request() -> void:
	if _hosting:
		restart_requested.emit()
