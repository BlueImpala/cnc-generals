extends SceneTree
## Rendering benchmark for model detail (Module 33): many copies of a faction's models seen from the game's camera
## angle, average frame time over a few hundred frames. Compare runs with each other only (software renderers).
## Run: xvfb-run godot --path . --rendering-driver opengl3 --script res://tools/render_bench.gd -- [faction=alliance]
##      [count=100] [frames=300] [lod=1.0 (the viewport's mesh LOD threshold in pixels)]

var faction := "alliance"
var count := 100
var frames := 300
var _frame := 0
var _start := 0
var _times: Array[float] = []
var _last := 0


func _initialize() -> void:
	_setup.call_deferred()


func _setup() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("faction="):
			faction = a.trim_prefix("faction=")
		elif a.begins_with("count="):
			count = a.trim_prefix("count=").to_int()
		elif a.begins_with("frames="):
			frames = a.trim_prefix("frames=").to_int()
		elif a.begins_with("lod="):
			get_root().mesh_lod_threshold = a.trim_prefix("lod=").to_float()
	var root3d := Node3D.new()
	get_root().add_child(root3d)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	sun.shadow_enabled = true
	root3d.add_child(env)
	root3d.add_child(sun)
	get_root().get_node("Graphics").setup_look(env.environment, sun)
	var units: Array[String] = []
	var buildings: Array[String] = []
	var data := get_root().get_node("GameData")
	for id in data.units:
		var u: Dictionary = data.units[id]
		if u.get("faction", "") == faction and u.get("category", "") != "infantry":
			units.append(u["model"])
	for id in data.buildings:
		var b: Dictionary = data.buildings[id]
		if b.get("faction", "") == faction:
			buildings.append(b["model"])
	# a base of buildings behind a grid of vehicles, as a battle fills the screen
	for i in buildings.size():
		var m := ModelUtils.load_model(buildings[i])
		m.position = Vector3(-40 + i * 14.0, 0, -30)
		root3d.add_child(m)
	for i in count:
		var m := ModelUtils.load_model(units[i % units.size()])
		m.position = Vector3(-30 + (i % 10) * 6.0, 0, -12 + (i / 10) * 5.0)
		m.rotation.y = 0.4 * i
		root3d.add_child(m)
	var cam := Camera3D.new()
	cam.fov = 45
	root3d.add_child(cam)
	cam.look_at_from_position(Vector3(0, 55, 55), Vector3(0, 0, -5))
	_last = Time.get_ticks_usec()


func _process(_delta: float) -> bool:
	var now := Time.get_ticks_usec()
	_frame += 1
	if _frame > 5:      # skip warm-up (shader compiles)
		_times.append((now - _last) / 1000.0)
	_last = now
	if _frame >= frames + 5:
		_times.sort()
		var avg := 0.0
		for t in _times:
			avg += t
		avg /= _times.size()
		print("BENCH %s count=%d: frame avg %.2f ms, median %.2f ms, 95%% %.2f ms; %d triangles, %d draw calls a frame" % [
			faction, count, avg, _times[_times.size() / 2], _times[int(_times.size() * 0.95)],
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
		return true
	return false
