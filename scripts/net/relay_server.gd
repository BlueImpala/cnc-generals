class_name RelayServer
extends Node
## Lobby and relay server for online games (Module 20). Small and headless: it knows rooms and players, and
## passes messages between the players of a room. It never runs a game; the host player's game does
## (host-authoritative, see PLAN.md).
##
## Run it with tools/relay_server.sh (port 9080 by default). Web builds served over https need wss://, so put it
## behind a TLS proxy or start it with cert= and key= (PEM files).
##
## Every message is a Dictionary sent as one binary WebSocket frame (var_to_bytes, no objects).
## Client -> server:
##   {op:"hello", name, token?}          first message; a token from an earlier welcome reconnects that player
##   {op:"list"}                         -> {op:"rooms", rooms:[{code, name, host_name, players, max}]}
##   {op:"create", name, max}            the creator is the room's host -> {op:"joined", ...}
##   {op:"join", code}                   -> {op:"joined", code, name, host, max, members:{id: name}} or {op:"error"}
##   {op:"leave"}
##   {op:"start"}                        host only: the room is no longer listed or joinable (reconnects still work)
##   {op:"send", to, data}               to: peer id, 0 = everyone else in the room; data: PackedByteArray
## Server -> client:
##   {op:"welcome", id, token}, {op:"error", text}, {op:"msg", from, data}
##   {op:"member_joined", id, name}, {op:"member_left", id, reconnecting}, {op:"member_back", id}
##   {op:"room_closed"}                  the host left
## A player whose connection drops keeps their place for RECONNECT_GRACE seconds.

const RECONNECT_GRACE := 60.0
const MAX_ROOM_SIZE := 4
const BUFFER := 8 * 1024 * 1024
const CODE_CHARS := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"

var port := 9080
var delay_ms := 0               # added to every relayed message (tests and latency trials)
var verbose := false

var _tcp := TCPServer.new()
var _tls: TLSOptions
var _pending: Array = []        # [WebSocketPeer, connected_at] still handshaking
var _clients := {}              # id -> {ws, name, token, room, lost_at (-1 = connected)}
var _tokens := {}               # token -> id
var _rooms := {}                # code -> {name, host, max, members: Array[int], started}
var _queue: Array = []          # [send_at_msec, id, packet] when delay_ms > 0
var _next_id := 2
var _rng := RandomNumberGenerator.new()


func start(p_port := 9080, tls: TLSOptions = null) -> Error:
	port = p_port
	_tls = tls
	_rng.randomize()
	var err := _tcp.listen(port)
	if err == OK:
		_log("relay listening on port %d%s" % [port, " (TLS)" if tls else ""])
	return err


func stop() -> void:
	for id in _clients:
		var ws: WebSocketPeer = _clients[id]["ws"]
		if ws:
			ws.close()
	_clients.clear()
	_rooms.clear()
	_tcp.stop()


func room_count() -> int:
	return _rooms.size()


func client_count() -> int:
	return _clients.size()


func _process(_delta: float) -> void:
	poll()


func poll() -> void:
	while _tcp.is_connection_available():
		var ws := WebSocketPeer.new()
		ws.inbound_buffer_size = BUFFER
		ws.outbound_buffer_size = BUFFER
		ws.max_queued_packets = 4096
		var conn := _tcp.take_connection()
		if _tls:
			var tls := StreamPeerTLS.new()
			tls.accept_stream(conn, _tls)
			ws.accept_stream(tls)
		else:
			ws.accept_stream(conn)
		_pending.append([ws, Time.get_ticks_msec()])
	for entry in _pending.duplicate():
		var ws: WebSocketPeer = entry[0]
		ws.poll()
		var st := ws.get_ready_state()
		if st == WebSocketPeer.STATE_OPEN:
			_pending.erase(entry)
			var id := _next_id
			_next_id += 1
			_clients[id] = {"ws": ws, "name": "", "token": "", "room": "", "lost_at": -1.0}
		elif st == WebSocketPeer.STATE_CLOSED or Time.get_ticks_msec() - entry[1] > 10000:
			_pending.erase(entry)
	var now := Time.get_ticks_msec() / 1000.0
	for id in _clients.keys():
		var c: Dictionary = _clients[id]
		var ws: WebSocketPeer = c["ws"]
		if ws == null:
			if now - c["lost_at"] > RECONNECT_GRACE:
				_drop(id)
			continue
		ws.poll()
		while ws.get_available_packet_count() > 0:
			var msg: Variant = bytes_to_var(ws.get_packet())
			if msg is Dictionary:
				_handle(id, msg)
		if ws.get_ready_state() == WebSocketPeer.STATE_CLOSED:
			_lost(id)
	if not _queue.is_empty():
		var t := Time.get_ticks_msec()
		while not _queue.is_empty() and _queue[0][0] <= t:
			var q: Array = _queue.pop_front()
			_send_now(q[1], q[2])


func _handle(id: int, m: Dictionary) -> void:
	var c: Dictionary = _clients[id]
	var op := String(m.get("op", ""))
	if op != "hello" and c["token"] == "":
		_send(id, {"op": "error", "text": "Say hello first"})
		return
	match op:
		"hello":
			var tok := String(m.get("token", ""))
			if tok != "" and _tokens.has(tok) and _clients.has(_tokens[tok]) and _tokens[tok] != id:
				_resume(id, _tokens[tok])
				return
			c["name"] = String(m.get("name", "Player")).strip_edges().left(20)
			if c["name"] == "":
				c["name"] = "Player"
			c["token"] = "%08x%08x" % [_rng.randi(), _rng.randi()]
			_tokens[c["token"]] = id
			_send(id, {"op": "welcome", "id": id, "token": c["token"]})
		"list":
			var rooms := []
			for code in _rooms:
				var r: Dictionary = _rooms[code]
				if not r["started"] and r["members"].size() < r["max"]:
					rooms.append({"code": code, "name": r["name"], "host_name": _clients[r["host"]]["name"],
						"players": r["members"].size(), "max": r["max"]})
			_send(id, {"op": "rooms", "rooms": rooms})
		"create":
			_leave_room(id)
			var code := _new_code()
			_rooms[code] = {"name": String(m.get("name", "")).strip_edges().left(30), "host": id,
				"max": clampi(int(m.get("max", MAX_ROOM_SIZE)), 2, MAX_ROOM_SIZE), "members": [id], "started": false}
			if _rooms[code]["name"] == "":
				_rooms[code]["name"] = "%s's game" % c["name"]
			c["room"] = code
			_send_joined(id, code)
			_log("room %s created by %d" % [code, id])
		"join":
			var code := String(m.get("code", "")).to_upper()
			var r: Dictionary = _rooms.get(code, {})
			if r.is_empty():
				_send(id, {"op": "error", "text": "No game with code %s" % code})
			elif r["started"]:
				_send(id, {"op": "error", "text": "That game has already started"})
			elif r["members"].size() >= r["max"]:
				_send(id, {"op": "error", "text": "That game is full"})
			else:
				_leave_room(id)
				r["members"].append(id)
				c["room"] = code
				_send_joined(id, code)
				_to_room(code, {"op": "member_joined", "id": id, "name": c["name"]}, id)
		"leave":
			_leave_room(id)
		"start":
			var r: Dictionary = _rooms.get(c["room"], {})
			if not r.is_empty() and r["host"] == id:
				r["started"] = true
		"send":
			var r: Dictionary = _rooms.get(c["room"], {})
			if r.is_empty():
				return
			var out := {"op": "msg", "from": id, "data": m.get("data", PackedByteArray())}
			var to := int(m.get("to", 0))
			if to == 0:
				_to_room(c["room"], out, id)
			elif to in r["members"]:
				_send(to, out)
		_:
			_send(id, {"op": "error", "text": "Unknown op '%s'" % op})


## A new connection presented the token of a player whose connection dropped: it becomes that player again.
func _resume(new_id: int, old_id: int) -> void:
	var old: Dictionary = _clients[old_id]
	var ws: WebSocketPeer = _clients[new_id]["ws"]
	_clients.erase(new_id)
	if old["ws"]:
		old["ws"].close()
	old["ws"] = ws
	old["lost_at"] = -1.0
	_send(old_id, {"op": "welcome", "id": old_id, "token": old["token"]})
	if old["room"] != "" and _rooms.has(old["room"]):
		_send_joined(old_id, old["room"])
		_to_room(old["room"], {"op": "member_back", "id": old_id}, old_id)
	_log("%d reconnected" % old_id)


func _lost(id: int) -> void:
	var c: Dictionary = _clients[id]
	c["ws"] = null
	c["lost_at"] = Time.get_ticks_msec() / 1000.0
	if c["room"] != "":
		_to_room(c["room"], {"op": "member_left", "id": id, "reconnecting": true}, id)
	_log("%d lost" % id)


func _drop(id: int) -> void:
	_leave_room(id)
	_tokens.erase(_clients[id]["token"])
	_clients.erase(id)


func _leave_room(id: int) -> void:
	var c: Dictionary = _clients[id]
	var code: String = c["room"]
	if code == "" or not _rooms.has(code):
		c["room"] = ""
		return
	var r: Dictionary = _rooms[code]
	r["members"].erase(id)
	c["room"] = ""
	if r["host"] == id:
		_to_room(code, {"op": "room_closed"})
		for other in r["members"]:
			_clients[other]["room"] = ""
		_rooms.erase(code)
		_log("room %s closed" % code)
	else:
		_to_room(code, {"op": "member_left", "id": id, "reconnecting": false})


func _send_joined(id: int, code: String) -> void:
	var r: Dictionary = _rooms[code]
	var members := {}
	for m in r["members"]:
		members[m] = _clients[m]["name"]
	_send(id, {"op": "joined", "code": code, "name": r["name"], "host": r["host"], "max": r["max"], "members": members})


func _to_room(code: String, msg: Dictionary, except := 0) -> void:
	var packet := var_to_bytes(msg)
	for m in _rooms[code]["members"]:
		if m != except:
			_send_packet(m, packet)


func _send(id: int, msg: Dictionary) -> void:
	_send_packet(id, var_to_bytes(msg))


func _send_packet(id: int, packet: PackedByteArray) -> void:
	if delay_ms > 0:
		_queue.append([Time.get_ticks_msec() + delay_ms, id, packet])
	else:
		_send_now(id, packet)


func _send_now(id: int, packet: PackedByteArray) -> void:
	var c: Dictionary = _clients.get(id, {})
	if c.is_empty() or c["ws"] == null:
		return
	var ws: WebSocketPeer = c["ws"]
	if ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		ws.send(packet)


func _new_code() -> String:
	while true:
		var code := ""
		for i in 5:
			code += CODE_CHARS[_rng.randi() % CODE_CHARS.length()]
		if not _rooms.has(code):
			return code
	return ""


func _log(text: String) -> void:
	if verbose:
		print("[relay] ", text)
