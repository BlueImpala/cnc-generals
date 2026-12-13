class_name NetClient
extends Node
## Connection to the relay server (autoload "Net"; tests make their own). Handles the room operations and
## passes game messages on (see RelayServer for the protocol). If the connection drops while in a room it
## reconnects by itself with its token for up to RelayServer.RECONNECT_GRACE seconds.
## Game messages are Dictionaries of plain values. Large ones are compressed.

signal connected                                  # welcomed by the server (also after a reconnect)
signal connection_failed(text: String)
signal connection_lost(reconnecting: bool)
signal rooms_listed(rooms: Array)
signal joined_room
signal left_room(text: String)                     # the host closed it, or we left
signal member_joined(id: int, name: String)
signal member_left(id: int, reconnecting: bool)
signal member_back(id: int)
signal server_error(text: String)
signal message(from: int, data: Dictionary)        # a game message from another player in the room

const COMPRESS_OVER := 2048
const RETRY_EVERY := 2.0
const BUFFER := 8 * 1024 * 1024

var url := ""
var player_name := "Player"
var peer_id := 0
var token := ""
var room_code := ""
var room_name := ""
var host_id := 0
var room_max := 0
var members := {}                 # peer id -> name (including us)
var bytes_in := 0
var bytes_out := 0

var _ws: WebSocketPeer
var _was_open := false
var _retry_until := 0.0
var _retry_at := 0.0
var _backlog: Array = []          # game messages that arrived before anything listened


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS      # keep the connection alive while a menu pauses the game


func is_online() -> bool:
	return _ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN and peer_id != 0


func in_room() -> bool:
	return room_code != ""


func is_host() -> bool:
	return in_room() and host_id == peer_id


func is_reconnecting() -> bool:
	return _retry_until > 0.0


func connect_to(p_url: String, p_name: String) -> void:
	url = p_url
	player_name = p_name
	token = ""
	_open()


func disconnect_from_server() -> void:
	_retry_until = 0.0
	room_code = ""
	members.clear()
	peer_id = 0
	if _ws:
		_ws.close()
	_ws = null
	_was_open = false


func list_rooms() -> void:
	_send({"op": "list"})


func create_room(p_name := "", max_players := 4) -> void:
	_send({"op": "create", "name": p_name, "max": max_players})


func join_room(code: String) -> void:
	_send({"op": "join", "code": code.strip_edges().to_upper()})


func leave_room() -> void:
	_send({"op": "leave"})
	_clear_room()
	left_room.emit("You left the game")


func mark_started() -> void:
	_send({"op": "start"})


## Send a game message to one player (peer id) or everyone else in the room (0).
func send_to(to: int, data: Dictionary) -> void:
	var raw := var_to_bytes(data)
	var packed := PackedByteArray([0])
	if raw.size() > COMPRESS_OVER:
		packed[0] = 1
		packed.resize(5)
		packed.encode_u32(1, raw.size())
		packed.append_array(raw.compress(FileAccess.COMPRESSION_DEFLATE))
	else:
		packed.append_array(raw)
	_send({"op": "send", "to": to, "data": packed})


## Game messages received before anything was connected to `message` (e.g. while the game scene loads).
func take_backlog() -> Array:
	var out := _backlog
	_backlog = []
	return out


func _open() -> void:
	_ws = WebSocketPeer.new()
	_ws.inbound_buffer_size = BUFFER
	_ws.outbound_buffer_size = BUFFER
	_ws.max_queued_packets = 4096
	_was_open = false
	var err := _ws.connect_to_url(url)
	if err != OK:
		_ws = null
		if not is_reconnecting():
			connection_failed.emit("Can't connect to %s (error %d)" % [url, err])


func _process(_delta: float) -> void:
	poll()


func poll() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if _ws == null:
		if is_reconnecting():
			if now > _retry_until:
				_retry_until = 0.0
				_clear_room()
				connection_lost.emit(false)
			elif now >= _retry_at:
				_retry_at = now + RETRY_EVERY
				_open()
		return
	_ws.poll()
	var st := _ws.get_ready_state()
	if st == WebSocketPeer.STATE_OPEN:
		if not _was_open:
			_was_open = true
			_send({"op": "hello", "name": player_name, "token": token})
		while _ws.get_available_packet_count() > 0:
			var pkt := _ws.get_packet()
			bytes_in += pkt.size()
			var m: Variant = bytes_to_var(pkt)
			if m is Dictionary:
				_handle(m)
	elif st == WebSocketPeer.STATE_CLOSED:
		var had := _was_open
		_ws = null
		_was_open = false
		peer_id = 0
		if is_reconnecting():
			return               # this retry failed; try again later
		if had and in_room() and token != "":
			_retry_until = now + RelayServer.RECONNECT_GRACE
			_retry_at = now + RETRY_EVERY
			connection_lost.emit(true)
		elif had:
			_clear_room()
			connection_lost.emit(false)
		else:
			connection_failed.emit("Can't reach the server at %s" % url)


func _handle(m: Dictionary) -> void:
	match String(m.get("op", "")):
		"welcome":
			peer_id = m["id"]
			token = m["token"]
			_retry_until = 0.0
			connected.emit()
		"error":
			server_error.emit(m.get("text", "Error"))
		"rooms":
			rooms_listed.emit(m["rooms"])
		"joined":
			room_code = m["code"]
			room_name = m["name"]
			host_id = m["host"]
			room_max = m["max"]
			members = m["members"]
			joined_room.emit()
		"member_joined":
			members[m["id"]] = m["name"]
			member_joined.emit(m["id"], m["name"])
		"member_left":
			if not m["reconnecting"]:
				members.erase(m["id"])
			member_left.emit(m["id"], m["reconnecting"])
		"member_back":
			member_back.emit(m["id"])
		"room_closed":
			_clear_room()
			left_room.emit("The host left the game")
		"msg":
			var data: Variant = _unpack(m["data"])
			if data is Dictionary:
				if message.get_connections().is_empty():
					_backlog.append([m["from"], data])
				else:
					message.emit(m["from"], data)


func _unpack(packed: PackedByteArray) -> Variant:
	if packed.is_empty():
		return null
	if packed[0] == 1:
		return bytes_to_var(packed.slice(5).decompress(packed.decode_u32(1), FileAccess.COMPRESSION_DEFLATE))
	return bytes_to_var(packed.slice(1))


func _send(msg: Dictionary) -> void:
	if _ws and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		var pkt := var_to_bytes(msg)
		bytes_out += pkt.size()
		_ws.send(pkt)


func _clear_room() -> void:
	room_code = ""
	host_id = 0
	members.clear()
	_backlog.clear()
