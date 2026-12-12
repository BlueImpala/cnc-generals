extends TestCase
## Module 1 smoke tests: project config, input map, model pipeline, and the main scene running.

const REQUIRED_ACTIONS := [
	"cam_pan_up", "cam_pan_down", "cam_pan_left", "cam_pan_right", "cam_rotate_left", "cam_rotate_right",
	"cam_zoom_in", "cam_zoom_out", "select", "command", "mod_add", "mod_ctrl",
	"order_attack_move", "order_stop", "cancel", "group_1", "group_9", "pause", "debug_toggle",
]


func test_project_config() -> void:
	var main_scene: String = ProjectSettings.get_setting("application/run/main_scene")
	check_eq(main_scene, "res://scenes/menu.tscn", "main scene (the menu)")
	check(ResourceLoader.exists(main_scene), "main scene file exists")
	for dir in ["res://models", "res://tools", "res://scenes", "res://scripts", "res://data", "res://ui", "res://tests"]:
		check(DirAccess.dir_exists_absolute(dir), "folder exists: " + dir)


func test_input_map() -> void:
	for action in REQUIRED_ACTIONS:
		check(InputMap.has_action(action), "input action exists: " + action)
		if InputMap.has_action(action):
			check(InputMap.action_get_events(action).size() > 0, "input action has a binding: " + action)


func test_blender_model_imports() -> void:
	var scene: PackedScene = load("res://models/common/start_flag.glb")
	check(scene != null, "start_flag.glb loads")
	if scene == null:
		return
	var flag := scene.instantiate() as Node3D
	var flag_mesh := flag.find_child("Flag", true, false) as MeshInstance3D
	check(flag_mesh != null, "model keeps named part 'Flag'")
	if flag_mesh:
		var mat := flag_mesh.get_active_material(0)
		check(mat != null and mat.resource_name == "TeamColor", "flag uses the TeamColor material")
	# Height check: the flag is ~3 m tall and stands on the ground (Blender Z-up became Godot Y-up).
	var aabb := AABB()
	for mi in flag.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		aabb = aabb.merge(m.transform * m.get_aabb()) if aabb.size != Vector3.ZERO else m.transform * m.get_aabb()
	check(aabb.size.y > 2.5 and aabb.size.y < 3.5, "flag is ~3 m tall (got %.2f)" % aabb.size.y)
	check(absf(aabb.position.y) < 0.05, "flag stands on the ground (min y %.2f)" % aabb.position.y)
	flag.free()


func test_main_scene_runs() -> void:
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	tree.root.add_child(main)
	await wait_frames(10)
	var map := main.get("map") as GameMap
	check(map != null, "map is loaded")
	if map:
		check_eq(map.get_start_positions().size(), 2, "start positions")
		check(map.get_viewport().get_camera_3d() != null, "a camera is active")
	main.queue_free()
	await wait_frames(10)     # let the audio server let go of the stopped music
