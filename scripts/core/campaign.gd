class_name Campaign
extends RefCounted
## Campaigns (Module 30). data/campaigns/<faction>.json lists a faction's missions in order
## ({faction, name, description, missions: [mission ids]}); the missions themselves are ordinary mission files
## (data/missions/, Module 29), written by tools/campaign/make_missions.py. Progress (which missions are won,
## the fastest win and the optional objectives done) is kept in user://campaign.cfg. The first mission of
## each campaign is open; winning a mission opens the next.

const DIR := "res://data/campaigns"
const ORDER := ["alliance", "federation", "rebels"]

static var path := "user://campaign.cfg"


## The campaign of a faction, or {} if there is none.
static func load_data(faction: String) -> Dictionary:
	var p := "%s/%s.json" % [DIR, faction]
	if not FileAccess.file_exists(p):
		return {}
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
	return d if d is Dictionary else {}


## Every campaign, in menu order.
static func all() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for f in ORDER:
		var d := load_data(f)
		if not d.is_empty():
			out.append(d)
	return out


## The campaign a mission belongs to and its place in it: {faction, index} or {} if it is in none.
static func find(mission_id: String) -> Dictionary:
	for c in all():
		var i: int = c["missions"].find(mission_id)
		if i >= 0:
			return {"faction": c["faction"], "index": i, "count": c["missions"].size()}
	return {}


## The mission after this one in its campaign, or "".
static func next_mission(mission_id: String) -> String:
	var at := find(mission_id)
	if at.is_empty() or at["index"] + 1 >= at["count"]:
		return ""
	return load_data(at["faction"])["missions"][at["index"] + 1]


static func _progress() -> ConfigFile:
	var cfg := ConfigFile.new()
	cfg.load(path)
	return cfg


## Whether a mission has been won.
static func is_won(mission_id: String) -> bool:
	return _progress().has_section_key("won", mission_id)


## The record for a won mission: {time (s, fastest win), bonus (optional objectives done, most)}, or {}.
static func record(mission_id: String) -> Dictionary:
	return _progress().get_value("won", mission_id, {})


## Whether a mission can be played: the first of its campaign, or the one after a won mission.
static func is_open(mission_id: String) -> bool:
	var at := find(mission_id)
	if at.is_empty():
		return true
	if at["index"] == 0:
		return true
	return is_won(load_data(at["faction"])["missions"][at["index"] - 1])


## How many of a campaign's missions are won.
static func won_count(faction: String) -> int:
	var n := 0
	for m in load_data(faction).get("missions", []):
		if is_won(m):
			n += 1
	return n


## Note a won mission (keeping the best time and bonus) and save. Returns the mission that is now open next.
static func mark_won(mission_id: String, time: float, bonus: int) -> String:
	var cfg := _progress()
	var old: Dictionary = cfg.get_value("won", mission_id, {})
	cfg.set_value("won", mission_id, {"time": minf(time, old.get("time", INF)), "bonus": maxi(bonus, old.get("bonus", 0))})
	cfg.save(path)
	return next_mission(mission_id)


## Forget all progress.
static func reset() -> void:
	var cfg := ConfigFile.new()
	cfg.save(path)
