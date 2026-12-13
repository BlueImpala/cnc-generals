extends Node
## Autoload "Game": the settings of the match being set up or played, and switching between the main
## menu and a game.

const MENU_SCENE := "res://scenes/menu.tscn"
const GAME_SCENE := "res://scenes/main.tscn"
const COLORS := {"Blue": Color("#2f6fe0"), "Red": Color("#d83a2e"), "Green": Color("#3aa845"),
	"Yellow": Color("#e0c02f"), "Orange": Color("#e57a1f"), "Purple": Color("#8a46c9")}
const DIFFICULTIES := ["easy", "normal", "hard"]
const DEFAULT_MAP := "res://scenes/maps/desert_crossing.tscn"

## Skirmish settings: player faction and color, enemy faction, AI difficulty.
var settings := {"faction": "alliance", "color": "Blue", "enemy_faction": "federation", "difficulty": "normal"}
var sound_cache := {}                # name -> AudioStreamWAV, built once per run (see Sfx)
var games_started := 0
var in_menu_flow := false            # false when the game scene was started directly (tests, sandbox)
## The game to play: the map and one slot per player, used by the game scene to set up players. Skirmish
## fills it from `settings`; an online lobby (Lobby) sends the same thing to every player.
##   {map, slots: [{kind: "human"|"ai", peer, name, faction, color, team, difficulty}], online, local_slot,
##    host_peer, seed}
var game_setup := {}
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


## The match for a skirmish with the current settings: you against one computer player.
func skirmish_match() -> Dictionary:
	var slots := [    # color: a name from COLORS, or a Color
		{"kind": "human", "peer": 0, "name": "Player", "faction": settings["faction"], "color": player_color(),
			"team": 0, "difficulty": "normal"},
		{"kind": "ai", "peer": 0, "name": "Computer", "faction": settings["enemy_faction"], "color": enemy_color(),
			"team": 1, "difficulty": settings["difficulty"]},
	]
	return {"map": DEFAULT_MAP, "slots": slots, "online": false, "local_slot": 0, "host_peer": 0, "seed": 0}


## Start a match (from an online lobby).
func start_match(m: Dictionary) -> void:
	game_setup = m
	in_menu_flow = true
	games_started += 1
	get_tree().paused = false
	_switch(GAME_SCENE)


func restart() -> void:
	start_skirmish()


## Name and number of players of a map scene, from its definition in data/maps.
func map_info(scene_path: String) -> Dictionary:
	if not _map_infos.has(scene_path):
		var data_path := "res://data/maps/%s.json" % scene_path.get_file().get_basename()
		var info := {"name": scene_path.get_file().get_basename().capitalize(), "players": 2}
		var json := JSON.new()
		if FileAccess.file_exists(data_path) and json.parse(FileAccess.get_file_as_string(data_path)) == OK:
			info["name"] = json.data.get("name", info["name"])
			info["players"] = json.data.get("start_positions", [[], []]).size()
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
