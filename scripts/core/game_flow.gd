extends Node
## Autoload "Game": the settings of the match being set up or played, and switching between the main
## menu and a game.

const MENU_SCENE := "res://scenes/menu.tscn"
const GAME_SCENE := "res://scenes/main.tscn"
const COLORS := {"Blue": Color("#2f6fe0"), "Red": Color("#d83a2e"), "Green": Color("#3aa845"),
	"Yellow": Color("#e0c02f"), "Orange": Color("#e57a1f"), "Purple": Color("#8a46c9")}
const DIFFICULTIES := ["easy", "normal", "hard"]

## Skirmish settings: player faction and color, enemy faction, AI difficulty.
var settings := {"faction": "alliance", "color": "Blue", "enemy_faction": "federation", "difficulty": "normal"}
var sound_cache := {}                # name -> AudioStreamWAV, built once per run (see Sfx)
var games_started := 0
var in_menu_flow := false            # false when the game scene was started directly (tests, sandbox)


func start_skirmish(new_settings := {}) -> void:
	settings.merge(new_settings, true)
	if not new_settings.has("enemy_faction"):
		settings["enemy_faction"] = "federation" if settings["faction"] == "alliance" else "alliance"
	in_menu_flow = true
	games_started += 1
	get_tree().paused = false
	_switch(GAME_SCENE)


func restart() -> void:
	start_skirmish()


func to_menu() -> void:
	get_tree().paused = false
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
