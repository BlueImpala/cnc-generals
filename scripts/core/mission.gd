class_name Mission
extends RefCounted
## Mission scripting (Module 29). A mission file (data/missions/<id>.json) gives the map, the players, the
## forces they start with, named areas, objectives, a briefing and triggers: when a condition holds, a list of
## actions runs.
##
## The mission's "brain" (checking triggers, twice a second) runs only where the game is decided: offline or
## on the online host, like a computer player. Every action it takes is a command ({"type": "mission",
## "action": {...}}) handed to GameSession.issue(), so it is logged (replays play it back without the brain),
## and what players must see (objectives, dialogue, the end) also goes to network clients as events. That is
## what lets missions be played co-op online.
##
## Conditions (all JSON objects; `player` is a slot index, `area` a name from "areas"):
##   {"time": s}                         at least s seconds into the mission
##   {"after": [trigger id, s]}          s seconds after that trigger fired
##   {"fired": trigger id}
##   {"in_area": {player, area, count=1, tag?}}   that many of the player's units (or tagged ones) in the area
##   {"destroyed": tag}                  everything with the tag is gone (and there was something)
##   {"lost": [tag, n=1]}                at least n of the tagged entities are gone
##   {"units": {player, at_most}}        the player has at most that many units left
##   {"buildings": {player, at_most}}
##   {"objective": [id, state]}          an objective is in that state ("active", "done", "failed")
##   {"built": {player, id, count=1}}   the player has that many finished buildings of that kind
##   {"all": [...]}, {"any": [...]}, {"not": {...}}
## Actions:
##   {"say": {speaker, text, seconds=6}}                   a line of dialogue (subtitles)
##   {"objective": {id, state}}                            show, complete or fail an objective
##   {"spawn": {player, units: [ids], at: area, tag?, spacing=4}}   reinforcements (as one command)
##   {"order": {player, tag, type: "move"|"attack_move", to: area}}  orders for tagged units (a normal command)
##   {"money": {player, amount}}
##   {"ai": {player, difficulty}}                          hand a scripted player to the computer
##   {"victory": {}}, {"defeat": {}}                       end the mission for the human players' team
## Players (Module 30): "base": true starts them with their faction's HQ and Builder at their start position
## (tagged "base_<slot>"); "tech": [ids] limits what they may build and train to that list.

signal objective_changed(id: String, state: String)
signal said(speaker: String, text: String, seconds: float)
signal ended(won: bool)

const CHECK_EVERY := 0.5
const DIR := "res://data/missions"

var session: GameSession
var data := {}
var id := ""
## State (saved; see save_state): objective id -> {text, primary, state ("hidden" until shown)}, triggers fired
## (id -> sim_time), tags (tag -> entity ids ever given it), and when triggers are checked next.
var objectives := {}
var fired := {}
var tags := {}
var lines: Array = []               # [speaker, text] said so far, for the interface and tests
var brain := true                   # false on network clients and in replays: only commands drive it
var _next_check := 0.0
var started := false                # true once the starting forces are placed (or a saved game loaded)


static func path_of(mission_id: String) -> String:
	return "%s/%s.json" % [DIR, mission_id]


## A mission file, or {} if it doesn't exist or doesn't parse.
static func load_data(mission_id: String) -> Dictionary:
	var p := path_of(mission_id)
	if not FileAccess.file_exists(p):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(p)) != OK or not json.data is Dictionary:
		push_error("Mission: %s doesn't parse: %s" % [p, json.get_error_message()])
		return {}
	var d: Dictionary = json.data
	d["id"] = mission_id
	return d


## The match for a mission (what Game.game_setup holds): the map and one slot per mission player.
static func match_for(d: Dictionary) -> Dictionary:
	var slots := []
	for i in d["players"].size():
		var p: Dictionary = d["players"][i]
		slots.append({"kind": "human" if p.get("kind", "") == "human" else "ai", "peer": 0, "name": p.get("name", "Player %d" % (i + 1)),
			"faction": p["faction"], "color": p.get("color", ""), "team": int(p.get("team", i)), "difficulty": p.get("difficulty", "normal"),
			"start": int(p.get("start", i)), "scripted": p.get("kind", "") == "scripted"})
	Game.unique_colors(slots)
	return {"map": "res://scenes/maps/%s.tscn" % d["map"], "slots": slots, "online": false, "local_slot": 0,
		"host_peer": 0, "seed": 0, "mission": d["id"], "fog": d.get("fog", true)}


## Problems with a mission file ("" if none): unknown units, areas, players or triggers.
static func check(d: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for k in ["name", "map", "players", "briefing", "objectives", "triggers"]:
		if not d.has(k):
			out.append("missing '%s'" % k)
	if not out.is_empty():
		return out
	var areas: Dictionary = d.get("areas", {})
	var trigger_ids: Array = d["triggers"].map(func(t): return t.get("id", ""))
	var objective_ids: Array = d["objectives"].map(func(o): return o.get("id", ""))
	var walk := func(v: Variant, rec: Callable) -> void:
		if v is Dictionary:
			for k in v:
				match k:
					"area", "at", "to":
						if v[k] is String and not areas.has(v[k]):
							out.append("unknown area '%s'" % v[k])
					"units":
						if v[k] is Array:
							for u in v[k]:
								var uid: String = u.get("id", "") if u is Dictionary else str(u)
								if GameData.unit(uid).is_empty():
									out.append("unknown unit '%s'" % uid)
					"fired":
						if not v[k] in trigger_ids:
							out.append("unknown trigger '%s'" % v[k])
					"after":
						if not v[k][0] in trigger_ids:
							out.append("unknown trigger '%s'" % v[k][0])
					"built":
						if v[k] is Dictionary and GameData.building(v[k].get("id", "")).is_empty():
							out.append("unknown building '%s'" % v[k].get("id", ""))
					"player":
						if int(v[k]) < 0 or int(v[k]) >= d["players"].size():
							out.append("unknown player %s" % v[k])
				if k == "objective" and v[k] is Dictionary and not v[k].get("id", "") in objective_ids:
					out.append("unknown objective '%s'" % v[k].get("id", ""))
				rec.call(v[k], rec)
		elif v is Array:
			for x in v:
				rec.call(x, rec)
	walk.call(d["triggers"], walk)
	walk.call(d.get("start", {}), walk)
	for pd in d["players"]:
		for t in pd.get("tech", []):
			if GameData.building(t).is_empty() and GameData.unit(t).is_empty():
				out.append("unknown tech '%s'" % t)
	for s in d.get("start", {}).get("buildings", []):
		if GameData.building(s["id"]).is_empty():
			out.append("unknown building '%s'" % s["id"])
	return out


func _init(p_session: GameSession, p_data: Dictionary) -> void:
	session = p_session
	data = p_data
	id = data.get("id", "")
	for o in data.get("objectives", []):
		objectives[o["id"]] = {"text": o["text"], "primary": o.get("primary", true), "state": "hidden"}


## Place the starting forces and money (scenario setup, before the game is recorded).
func place_start() -> void:
	started = true
	var start: Dictionary = data.get("start", {})
	var starts: Array[Vector3] = session.map.get_start_positions() if session.map else [] as Array[Vector3]
	for i in data["players"].size():
		var pd: Dictionary = data["players"][i]
		if not pd.get("base", false) or starts.is_empty():
			continue
		var p := session.players[i]
		var at := starts[int(pd.get("start", i)) % starts.size()]
		var toward := (-at).normalized()
		var yaw := atan2(toward.x, toward.z)
		for bid in GameData.faction(p.faction_id).get("start_buildings", []):
			_tag(session.spawn_building(bid, p, at, yaw), "base_%d" % i)
		var j := 0
		for uid in GameData.faction(p.faction_id).get("start_units", []):
			session.spawn_unit(uid, p, session.map.closest_walkable(at + toward * (10.0 + j * 4.0)), yaw)
			j += 1
	for s in start.get("buildings", []):
		var p := session.players[int(s["player"])]
		var b := session.spawn_building(s["id"], p, _point(s["at"]), deg_to_rad(float(s.get("yaw", 0.0))))
		_tag(b, s.get("tag", ""))
	for s in start.get("units", []):
		var p := session.players[int(s["player"])]
		var at := _point(s["at"])
		var n := int(s.get("count", 1))
		for k in n:
			var off := Vector3((k % 4) * 3.5 - 5.25, 0, (k / 4) * 3.5) if n > 1 else Vector3.ZERO
			var u := session.spawn_unit(s["id"], p, session.map.closest_walkable(at + off) if session.map else at + off,
				deg_to_rad(float(s.get("yaw", 0.0))))
			_tag(u, s.get("tag", ""))
	for i in data["players"].size():
		var pd: Dictionary = data["players"][i]
		if pd.has("money"):
			session.players[i].money = int(pd["money"])


## Whether a player may build or train this (a mission's "tech" list; Module 30).
func allows(p: Player, thing_id: String) -> bool:
	if p == null or p.id < 0 or p.id >= data["players"].size():
		return true
	var tech: Array = data["players"][p.id].get("tech", [])
	return tech.is_empty() or thing_id in tech


# ------------------------------------------------------------------ the brain

## Called every simulation step (by GameSession) where the mission is decided.
func tick() -> void:
	if not brain or not started or session.is_over or session.sim_time < _next_check:
		return
	_next_check = session.sim_time + CHECK_EVERY
	for t in data["triggers"]:
		var tid: String = t["id"]
		if fired.has(tid) and not t.get("repeat", false):
			continue
		if not test(t.get("when", {})):
			continue
		session.issue({"type": "mission", "player": -1, "action": {"fired": tid}})
		for a in t.get("do", []):
			if session.is_over:
				break
			session.issue({"type": "mission", "player": -1, "action": a})


func test(c: Dictionary) -> bool:
	for k in c:
		var v: Variant = c[k]
		var ok := true
		match k:
			"time":
				ok = session.sim_time >= float(v)
			"after":
				ok = fired.has(v[0]) and session.sim_time - float(fired[v[0]]) >= float(v[1])
			"fired":
				ok = fired.has(v)
			"in_area":
				var p := session.players[int(v["player"])]
				var tagged := _alive(v["tag"]) if v.has("tag") else []
				var n := 0
				for u in session.units_of(p):
					if (tagged.is_empty() and not v.has("tag")) or u in tagged:
						if in_area(u.global_position, v["area"]):
							n += 1
				ok = n >= int(v.get("count", 1))
			"destroyed":
				ok = tags.has(v) and not tags[v].is_empty() and _alive(v).is_empty()
			"lost":
				var tag: String = v[0] if v is Array else v
				var n := int(v[1]) if v is Array and v.size() > 1 else 1
				ok = tags.has(tag) and tags[tag].size() - _alive(tag).size() >= n
			"units":
				ok = session.units_of(session.players[int(v["player"])]).size() <= int(v["at_most"])
			"buildings":
				ok = session.buildings_of(session.players[int(v["player"])]).size() <= int(v["at_most"])
			"objective":
				ok = objectives.has(v[0]) and objectives[v[0]]["state"] == v[1]
			"built":
				var p := session.players[int(v["player"])]
				var n := 0
				for b in session.buildings_of(p, "", true):
					if b.def_id == v["id"]:
						n += 1
				ok = n >= int(v.get("count", 1))
			"all":
				ok = v.all(func(x): return test(x))
			"any":
				ok = v.any(func(x): return test(x))
			"not":
				ok = not test(v)
			_:
				push_error("Mission %s: unknown condition '%s'" % [id, k])
				ok = false
		if not ok:
			return false
	return true


# ------------------------------------------------------------------ actions (applied by GameSession.issue)

## Apply one action. Returns true if it did something.
func apply(a: Dictionary) -> bool:
	if a.has("fired"):
		fired[a["fired"]] = session.sim_time
		return true
	for k in a:
		var v: Variant = a[k]
		match k:
			"say":
				_show(["say", v.get("speaker", ""), v["text"], float(v.get("seconds", 6.0))])
			"objective":
				_show(["objective", v["id"], v.get("state", "active")])
			"spawn":
				var p := session.players[int(v["player"])]
				var at := _point(v["at"])
				var sp := float(v.get("spacing", 4.0))
				var list: Array = v["units"]
				for i in list.size():
					var off := Vector3((i % 4) * sp - sp * 1.5, 0, (i / 4) * sp)
					var u := session.spawn_unit(list[i], p, session.map.closest_walkable(at + off) if session.map else at + off)
					_tag(u, v.get("tag", ""))
			"order":
				var p := session.players[int(v["player"])]
				var units := _alive(v["tag"]).filter(func(e): return e is Unit and e.player == p)
				if not units.is_empty():
					var type := Order.Type.ATTACK_MOVE if v.get("type", "attack_move") == "attack_move" else Order.Type.MOVE
					# applied directly, not issued: the mission command itself is what the replay keeps
					session._cmd_order(p, Command.order_all(p, units, type, _point(v["to"])))
			"money":
				session.players[int(v["player"])].earn(int(v["amount"]), false)
			"ai":
				var p := session.players[int(v["player"])]
				if not session.replica and brain:
					session.add_ai(p, v.get("difficulty", "normal"))
			"victory":
				session.finish(human_team())
			"defeat":
				session.finish(_enemy_team())
			_:
				push_error("Mission %s: unknown action '%s'" % [id, k])
				return false
	return true


## The parts players see (objectives, dialogue): applied here and, through events, on network clients.
func _show(ev: Array) -> void:
	apply_event(ev)
	if session.record_events:
		session.events.append(["mission"] + ev)


func apply_event(ev: Array) -> void:
	match String(ev[0]):
		"say":
			lines.append([ev[1], ev[2]])
			said.emit(ev[1], ev[2], ev[3])
		"objective":
			if objectives.has(ev[1]):
				objectives[ev[1]]["state"] = ev[2]
				objective_changed.emit(ev[1], ev[2])


## Objectives shown so far, in file order: [{id, text, primary, state}].
func visible_objectives() -> Array:
	var out := []
	for o in data.get("objectives", []):
		var st: Dictionary = objectives[o["id"]]
		if st["state"] != "hidden":
			out.append({"id": o["id"], "text": st["text"], "primary": st["primary"], "state": st["state"]})
	return out


func human_team() -> int:
	for i in data["players"].size():
		if data["players"][i].get("kind", "") == "human":
			return int(data["players"][i].get("team", i))
	return 0


func _enemy_team() -> int:
	var mine := human_team()
	for i in data["players"].size():
		var t := int(data["players"][i].get("team", i))
		if t != mine:
			return t
	return -1


func in_area(pos: Vector3, area: String) -> bool:
	var a: Dictionary = data.get("areas", {}).get(area, {})
	if a.is_empty():
		return false
	return Vector2(pos.x - a["center"][0], pos.z - a["center"][1]).length() <= float(a.get("radius", 10.0))


func _point(at: Variant) -> Vector3:
	var xz := Vector2.ZERO
	if at is String:
		var c: Array = data.get("areas", {}).get(at, {}).get("center", [0, 0])
		xz = Vector2(c[0], c[1])
	elif at is Array:
		xz = Vector2(at[0], at[1])
	return session.map.ground(xz) if session.map else Vector3(xz.x, 0, xz.y)


func _tag(e: Entity, tag: String) -> void:
	if e and tag != "":
		tags.get_or_add(tag, []).append(e.entity_id)


func _alive(tag: String) -> Array:
	var out := []
	for eid in tags.get(tag, []):
		var e := session.entity(eid)
		if e and e.is_alive():
			out.append(e)
	return out


func save_state() -> Dictionary:
	return {"id": id, "objectives": objectives.duplicate(true), "fired": fired.duplicate(), "tags": tags.duplicate(true),
		"lines": lines.duplicate(true), "next_check": _next_check}


func load_state(d: Dictionary) -> void:
	objectives = d["objectives"].duplicate(true)
	fired = d["fired"].duplicate()
	tags = d["tags"].duplicate(true)
	lines = d["lines"].duplicate(true)
	_next_check = float(d["next_check"])
	started = true
