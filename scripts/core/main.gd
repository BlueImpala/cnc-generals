extends Node
## Entry point. Loads the map and an on-screen debug overlay (F3).
## Later modules add the game session (players, economy, units) here.

@export_file("*.tscn") var map_path := "res://scenes/maps/test_map.tscn"

var map: GameMap
var _debug_label: Label


func _ready() -> void:
	map = (load(map_path) as PackedScene).instantiate() as GameMap
	add_child(map)
	_build_debug_overlay()
	print("Iron Front: loaded '%s' (%d start positions)" % [map.map_name, map.get_start_positions().size()])


func _build_debug_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	_debug_label = Label.new()
	_debug_label.position = Vector2(12, 8)
	_debug_label.add_theme_font_size_override("font_size", 18)
	_debug_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_debug_label.add_theme_constant_override("outline_size", 6)
	layer.add_child(_debug_label)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_toggle"):
		_debug_label.visible = not _debug_label.visible
	elif event.is_action_pressed("debug_reload_data"):
		var ok := GameData.reload()
		print("GameData reloaded: ", "OK" if ok else "%d error(s)" % GameData.errors.size())


func _process(_delta: float) -> void:
	if _debug_label.visible:
		_debug_label.text = "IRON FRONT  |  %s  |  FPS %d  |  data: %d units, %d buildings, %d weapons%s  |  F3: debug  F5: reload data" % [
			map.map_name, Engine.get_frames_per_second(), GameData.units.size(), GameData.buildings.size(),
			GameData.weapons.size(), "" if GameData.errors.is_empty() else "  (%d DATA ERRORS)" % GameData.errors.size()]
