extends Node
## Autoload "Game": the settings of the match being set up or played, and switching between the main
## menu and a game.

const MENU_SCENE := "res://scenes/menu.tscn"
const GAME_SCENE := "res://scenes/main.tscn"
const COLORS := {"Blue": Color("#2f6fe0"), "Red": Color("#d83a2e"), "Green": Color("#3aa845"),
	"Yellow": Color("#e0c02f"), "Orange": Color("#e57a1f"), "Purple": Color("#8a46c9")}
const DIFFICULTIES := ["easy", "normal", "hard"]
const DEFAULT_MAP := "res://scenes/maps/desert_crossing.tscn"
const MAPS := ["res://scenes/maps/desert_crossing.tscn", "res://scenes/maps/canyon_pass.tscn",
	"res://scenes/maps/four_corners.tscn", "res://scenes/maps/frozen_valley.tscn"]

## Skirmish settings: your faction, color and team, the map, and the other slots. `others` holds one entry per
## other start position: {kind: "ai" | "none", faction, color, team, difficulty}; empty means the map's default
## (computers in its default teams). `enemy_faction` and `difficulty` are the first computer's (and the
## defaults for new ones).
var settings := {"faction": "alliance", "color": "Blue", "enemy_faction": "federation", "difficulty": "normal",
	"map": DEFAULT_MAP, "team": 0, "others": [], "fog": true}
var sound_cache := {}                # name -> AudioStreamWAV, built once per run (see Sfx)
var games_started := 0
var in_menu_flow := false            # false when the game scene was started directly (tests, sandbox)
## The game to play: the map and one slot per player, used by the game scene to set up players. Skirmish
## fills it from `settings`; an online lobby (Lobby) sends the same thing to every player.
##   {map, slots: [{kind: "human"|"ai", peer, name, faction, color, team, difficulty}], online, local_slot,
##    host_peer, seed}
var game_setup := {}
## Module 24: a saved game (SaveFiles body) to continue, or a replay to watch, in the next game scene.
var pending_load := {}
var pending_replay := {}
var last_replay := ""                # the replay file watched last (Watch again)
var _map_infos := {}


func start_skirmish(new_settings := {}) -> void:
	settings.merge(new_settings, true)
	if not new_settings.has("enemy_faction"):
		settings["enemy_faction"] = "federation" if settings["faction"] == "alliance" else "alliance"
	game_setup = skirmish_match()
	in_menu_flow = true
	games_started += 1
	get_tree().paused = false
	_switch(GAME_SCENE)


## The match for a skirmish with the current settings: you and the computer players picked for the map.
func skirmish_match() -> Dictionary:
	var map_path: String = settings.get("map", DEFAULT_MAP)
	var slots := [    # color: a name from COLORS, or a Color
		{"kind": "human", "peer": 0, "name": "Player", "faction": settings["faction"], "color": player_color(),
			"team": int(settings.get("team", 0)), "difficulty": "normal"},
	]
	var others: Array = settings.get("others", [])
	if others.is_empty():
		others = default_others(map_path)
	var n := 0
	for o in others:
		if o.get("kind", "ai") != "ai":
			continue
		n += 1
		var c: Variant = o.get("color", "")
		slots.append({"kind": "ai", "peer": 0, "name": "Computer" if n == 1 else "Computer %d" % n,
			"faction": o.get("faction", settings["enemy_faction"]), "color": c if c is Color or COLORS.has(c) else "",
			"team": int(o.get("team", n)), "difficulty": o.get("difficulty", settings["difficulty"])})
	if slots.size() == 2 and str(slots[1]["color"]) == "":
		slots[1]["color"] = enemy_color()
	unique_colors(slots)
	var m := {"map": map_path, "slots": slots, "online": false, "local_slot": 0, "host_peer": 0, "seed": 0,
		"fog": settings.get("fog", true)}
	assign_starts(m)
	return m


## The computer players a map starts with in skirmish: one per other start position, in the map's default
## teams ("default_teams" in its definition; else everyone against you).
func default_others(map_path: String) -> Array:
	var info := map_info(map_path)
	var teams: Array = info.get("default_teams", [])
	var out := []
	for i in range(1, int(info["players"])):
		var f: String = settings["enemy_faction"] if i % 2 == 1 else settings["faction"]
		out.append({"kind": "ai", "faction": f, "color": "", "team": int(teams[i]) if i < teams.size() else 1,
			"difficulty": settings["difficulty"]})
	return out


## Give every slot without a color (or with one taken) a free one from COLORS.
static func unique_colors(slots: Array) -> void:
	var taken := []
	for s in slots:
		var c: Variant = s.get("color", "")
		if c is Color:
			taken.append(c)
	for s in slots:
		var c: Variant = s.get("color", "")
		if c is Color:
			continue
		var col: Color = COLORS.get(c, Color.TRANSPARENT)
		if col == Color.TRANSPARENT or taken.any(func(t): return t.is_equal_approx(col)):
			for name in COLORS:
				if not taken.any(func(t): return t.is_equal_approx(COLORS[name])):
					col = COLORS[name]
					break
		s["color"] = col
		taken.append(col)


## Pick a start position for every slot (slot["start"]): teammates get starts next to each other, and each new
## team takes the free start farthest from those already taken.
func assign_starts(m: Dictionary) -> void:
	var starts := map_info(m["map"]).get("starts", []) as Array
	var free := range(starts.size())
	var team_home := {}      # team -> its first start
	for s in m["slots"]:
		if free.is_empty():
			s["start"] = 0
			continue
		var best: int = free[0]
		var team: int = int(s.get("team", 0))
		var score := func(k: int) -> float:
			if team_home.has(team):
				return -starts[k].distance_to(starts[team_home[team]])
			if team_home.is_empty():
				return -float(k)        # the first team takes the first start
			var d := INF
			for t in team_home:
				for s2 in m["slots"]:
					if s2.has("start") and int(s2.get("team", 0)) == t:
						d = minf(d, starts[k].distance_to(starts[s2["start"]]))
			return d
		for k in free:
			if score.call(k) > score.call(best):
				best = k
		s["start"] = best
		free.erase(best)
		if not team_home.has(team):
			team_home[team] = best


## Start a match (from an online lobby).
func start_match(m: Dictionary) -> void:
	game_setup = m
	in_menu_flow = true
	games_started += 1
	get_tree().paused = false
	_switch(GAME_SCENE)


func restart() -> void:
	if game_setup.has("mission"):
		start_mission(game_setup["mission"])
	else:
		start_skirmish()


## Play a mission (data/missions/<id>.json; Module 29). Returns false if it doesn't exist.
func start_mission(mission_id: String) -> bool:
	var d := Mission.load_data(mission_id)
	if d.is_empty():
		push_error("Game: no mission '%s'" % mission_id)
		return false
	game_setup = Mission.match_for(d)
	in_menu_flow = true
	games_started += 1
	get_tree().paused = false
	_switch(GAME_SCENE)
	return true


## Continue a saved game (SaveFiles). Returns false if the file can't be read.
func load_game(path: String) -> bool:
	var body := SaveFiles.read_body(path)
	if body.is_empty() or not body.has("state"):
		push_error("Game: can't load '%s'" % path)
		return false
	pending_load = body
	game_setup = body["setup"]
	in_menu_flow = true
	games_started += 1
	get_tree().paused = false
	_switch(GAME_SCENE)
	return true


## Watch a replay file. Returns false if it can't be read or was made by an older version of the game.
func watch_replay(path: String) -> bool:
	var body := SaveFiles.read_body(path)
	if body.is_empty() or int(body.get("version", 0)) != GameSession.REPLAY_VERSION \
			or int(body.get("save_version", 0)) != GameSession.SAVE_VERSION:
		push_error("Game: can't play replay '%s'" % path)
		return false
	pending_replay = body
	game_setup = body["setup"]
	last_replay = path
	in_menu_flow = true
	get_tree().paused = false
	_switch(GAME_SCENE)
	return true


## Name, number of players, start positions (Vector2) and default teams of a map scene, from its definition
## in data/maps.
func map_info(scene_path: String) -> Dictionary:
	if not _map_infos.has(scene_path):
		var data_path := "res://data/maps/%s.json" % scene_path.get_file().get_basename()
		var info := {"name": scene_path.get_file().get_basename().capitalize(), "players": 2, "starts": [],
			"default_teams": [], "size": Vector2(200, 200)}
		var json := JSON.new()
		if FileAccess.file_exists(data_path) and json.parse(FileAccess.get_file_as_string(data_path)) == OK:
			info["name"] = json.data.get("name", info["name"])
			info["starts"] = json.data.get("start_positions", []).map(func(a): return Vector2(a[0], a[1]))
			info["players"] = info["starts"].size()
			info["default_teams"] = json.data.get("default_teams", [])
			var sz: Array = json.data.get("size", [200, 200])
			info["size"] = Vector2(sz[0], sz[1])
		_map_infos[scene_path] = info
	return _map_infos[scene_path]


func to_menu() -> void:
	get_tree().paused = false
	if game_setup.get("online", false):
		Net.disconnect_from_server()
	_switch(MENU_SCENE)


func quit() -> void:
	get_tree().quit()


## Color for the human player, and one for the enemy that isn't the same.
func player_color() -> Color:
	return COLORS.get(settings["color"], COLORS["Blue"])


func enemy_color() -> Color:
	var c := GameData.color_of(settings["enemy_faction"])
	if c.is_equal_approx(player_color()) or absf(c.h - player_color().h) < 0.06:
		c = COLORS["Red"] if settings["color"] != "Red" else COLORS["Blue"]
	return c


func _switch(path: String) -> void:
	var tree := get_tree()
	var old := tree.current_scene
	var scene := (load(path) as PackedScene).instantiate()
	if old:
		old.name = "_old"
		old.queue_free()
	tree.root.add_child(scene)
	tree.current_scene = scene


func _exit_tree() -> void:
	sound_cache.clear()      # loaded sounds, so they are released before the engine checks for leaks at exit
