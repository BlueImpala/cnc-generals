extends Node
## Entry point. Loads the map and an on-screen debug overlay (F3).
## Later modules add the game session (players, economy, units) here.
## Command-line options (after --):
##   overview            fixed top-down camera over the whole map (screenshots)
##   showpaths           draw computed routes from base 1 to base 2 and to every oil field
##   cam_zoom=0.5        start zoom (0 = closest, 1 = farthest)
##   cam_yaw=45          start rotation in degrees
##   cam_focus=x,z       start looking at this map position instead of the home base

@export_file("*.tscn") var map_path := "res://scenes/maps/desert_crossing.tscn"

var map: GameMap
var camera: Camera3D          # the active camera
var rts_camera: RTSCamera     # null in overview mode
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


func _place_camera(overview: bool) -> void:
	if overview:
		camera = Camera3D.new()
		camera.far = 600.0
		camera.fov = 60
		add_child(camera)
		camera.position = Vector3(0, 190, 40)
		camera.look_at(Vector3(0, 0, 4))
		camera.current = true
		return
	rts_camera = RTSCamera.new()
	rts_camera.name = "RTSCamera"
	add_child(rts_camera)
	rts_camera.setup(map, map.get_start_positions()[0])
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("cam_zoom="):
			rts_camera.set_zoom(float(arg.get_slice("=", 1)), true)
		elif arg.begins_with("cam_yaw="):
			rts_camera.set_yaw_degrees(float(arg.get_slice("=", 1)), true)
		elif arg.begins_with("cam_focus="):
			var xz := arg.get_slice("=", 1).split(",")
			rts_camera.focus_on(map.ground(Vector2(float(xz[0]), float(xz[1]))), true)
	camera = rts_camera.camera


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
		var cam_info := ""
		if rts_camera:
			var f := rts_camera.focus_point()
			cam_info = "  |  camera (%.0f, %.0f) zoom %d%% yaw %d°" % [f.x, f.z, rts_camera.zoom_fraction() * 100, wrapi(roundi(rad_to_deg(rts_camera.yaw)), 0, 360)]
		_debug_label.text = "IRON FRONT  |  %s  |  FPS %d%s  |  data: %d units, %d buildings, %d weapons%s  |  F3: debug  F5: reload data" % [
			map.map_name, Engine.get_frames_per_second(), cam_info, GameData.units.size(), GameData.buildings.size(),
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
