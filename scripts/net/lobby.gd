class_name Lobby
extends Node
## The setup of an online game before it starts (child of a NetClient). The host owns it: players ask the host
## for changes (faction, color, team, ready), the host checks them and sends everyone the new state. The host
## also fills or empties slots and adds computer players. When the host starts, everyone gets the same match
## description (see Game.game_setup) and loads the game.
##
## Slot: {kind: "human" | "ai" | "open" | "closed", peer, name, faction, color, team, difficulty, ready}

signal changed
signal chat_received(name: String, text: String)
signal match_started(setup: Dictionary)

const KINDS := ["open", "ai", "closed"]

var net: NetClient
var map_path := ""
var slots: Array = []
var chat_log: Array = []           # [name, text]


func _init(p_net: NetClient = null) -> void:
	net = p_net


func _ready() -> void:
	if net == null:
		net = get_parent() as NetClient
	net.message.connect(_on_message)
	net.member_joined.connect(_on_member_joined)
	net.member_left.connect(_on_member_left)


## Host: a fresh lobby on the default map, with us in the first slot and the rest open.
func host_setup(p_map := "") -> void:
	map_path = p_map if p_map != "" else Game.DEFAULT_MAP
	slots.clear()
	var count := Game.map_info(map_path).get("players", 2) as int
	for i in count:
		slots.append(_slot("open"))
	slots[0] = _slot("human", net.peer_id, net.player_name)
	slots[0]["faction"] = Game.settings.get("faction", "alliance")
	slots[0]["color"] = Game.settings.get("color", "Blue")
	_fix_colors()
	for id in net.members:
		if id != net.peer_id:
			_on_member_joined(id, net.members[id])
	_publish()


## Host: play on another map. Players and computers keep their settings and move into the first slots;
## refused if there are more of them than the map has start positions.
func set_map(p_map: String) -> String:
	if not net.is_host() or p_map == map_path:
		return ""
	var count := Game.map_info(p_map).get("players", 2) as int
	var taken := slots.filter(func(s): return s["kind"] in ["human", "ai"])
	if taken.size() > count:
		return "%s is for %d players" % [Game.map_info(p_map)["name"], count]
	map_path = p_map
	var closed := slots.filter(func(s): return s["kind"] == "closed").size()
	slots = taken
	while slots.size() < count:
		slots.append(_slot("closed" if closed > 0 and slots.size() >= count - closed else "open"))
	_publish()
	return ""


func my_slot() -> int:
	for i in slots.size():
		if slots[i]["kind"] == "human" and slots[i]["peer"] == net.peer_id:
			return i
	return -1


## Ask the host to change our own slot (the host applies it at once).
func request(changes: Dictionary) -> void:
	if net.is_host():
		_apply_request(net.peer_id, changes)
	else:
		net.send_to(net.host_id, {"t": "lobby_req", "changes": changes})


## Host: change any slot. `changes` may set kind ("open", "ai", "closed"), faction, color, team, difficulty.
func set_slot(i: int, changes: Dictionary) -> void:
	if not net.is_host() or i <= 0 or i >= slots.size():
		return
	var s: Dictionary = slots[i]
	if changes.has("kind") and s["kind"] != "human" and changes["kind"] in KINDS:
		var keep := s.duplicate()
		slots[i] = _slot(changes["kind"])
		if changes["kind"] == "ai":
			slots[i]["name"] = "Computer"
			slots[i]["faction"] = keep.get("faction", "federation")
			slots[i]["team"] = i
			slots[i]["ready"] = true
		s = slots[i]
	if s["kind"] in ["ai", "human"]:
		_apply_fields(s, changes)
	_fix_colors()
	_publish()


func say(text: String) -> void:
	text = text.strip_edges().left(200)
	if text == "":
		return
	net.send_to(0, {"t": "chat", "name": net.player_name, "text": text})
	_add_chat(net.player_name, text)


## Host: everyone human is ready and there are at least two sides.
func can_start() -> String:
	var teams := {}
	var players := 0
	for s in slots:
		if s["kind"] in ["human", "ai"]:
			players += 1
			teams[s["team"]] = true
			if s["kind"] == "human" and not s["ready"] and s["peer"] != net.peer_id:
				return "Waiting for %s to be ready" % s["name"]
	if players < 2:
		return "Add another player or a computer"
	if teams.size() < 2:
		return "Everyone is on the same team"
	return ""


## Host: start the game for everyone.
func start() -> String:
	var problem := can_start()
	if problem != "":
		return problem
	var match_slots := []
	for s in slots:
		if s["kind"] in ["human", "ai"]:
			match_slots.append(s.duplicate())
	var m := {"map": map_path, "slots": match_slots, "online": true, "seed": randi()}
	Game.assign_starts(m)
	net.mark_started()
	net.send_to(0, {"t": "start", "match": m})
	_start(m)
	return ""


func _start(m: Dictionary) -> void:
	# from here on the game (NetSync) handles messages; ones that come before it exists wait in the backlog
	if net.message.is_connected(_on_message):
		net.message.disconnect(_on_message)
	var mine := -1
	for i in m["slots"].size():
		if m["slots"][i]["kind"] == "human" and m["slots"][i]["peer"] == net.peer_id:
			mine = i
	m["local_slot"] = mine
	m["host_peer"] = net.host_id
	match_started.emit(m)


func _slot(kind: String, peer := 0, p_name := "") -> Dictionary:
	return {"kind": kind, "peer": peer, "name": p_name, "faction": "federation", "color": "", "team": 0,
		"difficulty": "normal", "ready": kind != "human"}


func _apply_fields(s: Dictionary, c: Dictionary) -> void:
	if c.has("faction") and GameData.factions.has(c["faction"]):
		s["faction"] = c["faction"]
	if c.has("color") and Game.COLORS.has(c["color"]) and not _color_taken(c["color"], s):
		s["color"] = c["color"]
	if c.has("team"):
		s["team"] = clampi(int(c["team"]), 0, 3)
	if c.has("difficulty") and c["difficulty"] in Game.DIFFICULTIES:
		s["difficulty"] = c["difficulty"]
	if c.has("ready") and s["kind"] == "human":
		s["ready"] = bool(c["ready"])


func _apply_request(peer: int, changes: Dictionary) -> void:
	for s in slots:
		if s["kind"] == "human" and s["peer"] == peer:
			changes.erase("kind")
			_apply_fields(s, changes)
			_publish()
			return


func _color_taken(color: String, except: Dictionary) -> bool:
	for s in slots:
		if s != except and s["kind"] in ["human", "ai"] and s["color"] == color:
			return true
	return false


## Every player gets a color nobody else has.
func _fix_colors() -> void:
	for s in slots:
		if s["kind"] in ["human", "ai"] and (s["color"] == "" or _color_taken(s["color"], s)):
			for c in Game.COLORS:
				if not _color_taken(c, s):
					s["color"] = c
					break


func _publish() -> void:
	if net.is_host():
		net.send_to(0, {"t": "lobby", "map": map_path, "slots": slots})
	changed.emit()


func _add_chat(who: String, text: String) -> void:
	chat_log.append([who, text])
	if chat_log.size() > 100:
		chat_log.pop_front()
	chat_received.emit(who, text)


func _on_message(from: int, data: Dictionary) -> void:
	match String(data.get("t", "")):
		"lobby":
			if from == net.host_id:
				map_path = data["map"]
				slots = data["slots"]
				changed.emit()
		"lobby_req":
			if net.is_host():
				_apply_request(from, data.get("changes", {}))
		"chat":
			_add_chat(String(data.get("name", "?")).left(20), String(data.get("text", "")).left(200))
		"start":
			if from == net.host_id:
				_start(data["match"])


func _on_member_joined(id: int, p_name: String) -> void:
	if not net.is_host():
		return
	for s in slots:
		if s["kind"] == "human" and s["peer"] == id:
			return
	for i in slots.size():
		if slots[i]["kind"] == "open":
			slots[i] = _slot("human", id, p_name)
			slots[i]["team"] = i
			slots[i]["faction"] = "federation" if i % 2 == 1 else "alliance"
			_fix_colors()
			_publish()
			return


func _on_member_left(id: int, reconnecting: bool) -> void:
	if not net.is_host() or reconnecting:
		return
	for i in slots.size():
		if slots[i]["kind"] == "human" and slots[i]["peer"] == id:
			slots[i] = _slot("open")
			_publish()
			return
