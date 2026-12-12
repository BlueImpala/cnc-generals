extends Node
## Entry point. Loads the map and an on-screen debug overlay (F3).
## Later modules add the game session (players, economy, units) here.
## Command-line options (after --): overview = top-down camera over the whole map,
## showpaths = draw computed routes from base 1 to base 2 and to every oil field.

@export_file("*.tscn") var map_path := "res://scenes/maps/desert_crossing.tscn"

var map: GameMap
var camera: Camera3D
var _debug_label: Label


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	map = (load(map_path) as PackedScene).instantiate() as GameMap
	add_child(map)
	_place_camera("overview" in args)
	if "overview" in args:
		var env := (map.get_node("WorldEnvironment") as WorldEnvironment).environment
		env.fog_enabled = false
	if "showpaths" in args:
		map.navigation_ready.connect(_draw_debug_paths)
	_build_debug_overlay()
	print("Iron Front: loaded '%s' (%d start positions)" % [map.map_name, map.get_start_positions().size()])


## Temporary fixed camera; replaced by the RTS camera in Module 5.
func _place_camera(overview: bool) -> void:
	camera = Camera3D.new()
	camera.far = 600.0
	add_child(camera)
	if overview:
		camera.fov = 60
		camera.position = Vector3(0, 190, 40)
		camera.look_at(Vector3(0, 0, 4))
	else:
		var start := map.get_start_positions()[0]
		camera.fov = 50
		camera.position = start + Vector3(0, 38, 34)
		camera.look_at(start + Vector3(0, 0, -6))
	camera.current = true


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


func _draw_debug_paths() -> void:
	var starts := map.get_start_positions()
	var targets: Array[Vector3] = [starts[1]]
	targets.append_array(map.get_oil_field_positions())
	var mesh := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.15, 0.6)
	mat.no_depth_test = true
	for t in targets:
		var path := map.find_path(starts[0], t)
		mesh.surface_begin(Mesh.PRIMITIVE_LINES, mat)
		for i in range(1, path.size()):
			for off in [Vector3.ZERO, Vector3(0.4, 0, 0), Vector3(0, 0, 0.4)]:   # thicker line
				mesh.surface_add_vertex(path[i - 1] + Vector3(0, 0.6, 0) + off)
				mesh.surface_add_vertex(path[i] + Vector3(0, 0.6, 0) + off)
		mesh.surface_end()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	add_child(mi)
