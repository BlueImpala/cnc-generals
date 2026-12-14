class_name GameMap
extends Node3D
## A playable map, built at load time from a definition file in data/maps/.
##
## Builds: terrain (mesh + collision), lighting, oil fields, start markers, fixed props, scattered trees and
## rocks, then bakes a navigation mesh over everything. `navigation_ready` fires once paths can be queried.

signal navigation_ready
signal navigation_changed      # after buildings were added/removed and the navmesh was rebaked

const NAV_AGENT_RADIUS := 1.0
const NAV_MAX_SLOPE := 35.0
const PROP_DIR := "res://models/props/"
const FOLIAGE_SHADER := preload("res://scripts/core/foliage.gdshader")
const TERRAIN_ALBEDO := "res://textures/terrain/terrain_albedo.png"
const TERRAIN_NORMAL := "res://textures/terrain/terrain_normal.png"

@export_file("*.json") var definition_path := "res://data/maps/desert_crossing.json"

var def: Dictionary = {}
var map_name := "Unnamed Map"
var map_size := Vector2(200, 200)
var terrain: TerrainBuilder
var terrain_material: ShaderMaterial
var ground_marks: GroundMarks
var nav_region: NavigationRegion3D
var is_navigation_ready := false
var build_time_ms := 0
var bake_time_ms := 0
## Everything that blocks movement: [{pos: Vector2, radius: float, kind: String}]
var obstacles: Array[Dictionary] = []
var oil_field_nodes: Array[Node3D] = []
## Scattered trees. They don't block anything: vehicles drive through and knock them down (presentation only).
## [{pos: Vector2, radius: float, mm: MultiMesh, index: int, xform: Transform3D (standing), now: Transform3D,
##   state: TreeState, t: float (fall time so far), axis: Vector3 (it falls around)}]
var trees: Array[Dictionary] = []
const TREE_CELL := 4.0
const TREE_FALL_TIME := 1.3
enum TreeState { STANDING, FALLING, DOWN }
var _tree_grid := {}             # Vector2i -> Array of tree dicts
var _falling_trees: Array[Dictionary] = []

var _static_body: StaticBody3D
const WALK_CELL := 0.5
var _walk_grid := PackedByteArray()
var _source_vertices := PackedFloat32Array()
var _source_indices := PackedInt32Array()
var obstruction_count := 0
var last_rebake_ms := 0
var _walk_origin := Vector2.ZERO
var _walk_size := Vector2i.ZERO
var _rebake_task := -1          # the worker task baking now, or -1
var _rebake_serial := 0          # set_obstructions calls so far (an older one still baking drops its result)


func _ready() -> void:
	var t0 := Time.get_ticks_msec()
	def = _load_definition(definition_path)
	if def.is_empty():
		return
	map_name = def.get("name", map_name)
	map_size = Vector2(def["size"][0], def["size"][1])
	terrain = TerrainBuilder.new(def)
	terrain.build()
	_build_environment()
	_build_terrain()
	ground_marks = GroundMarks.new()
	ground_marks.name = "GroundMarks"
	add_child(ground_marks)
	ground_marks.setup(self)
	_place_oil_fields()
	_place_start_markers()
	_place_props()
	_scatter()
	build_time_ms = Time.get_ticks_msec() - t0
	_bake_navigation()
	print("Map '%s' built in %d ms, navigation baked in %d ms (%d polygons, %d obstacles)" % [
		map_name, build_time_ms, bake_time_ms, nav_region.navigation_mesh.get_polygon_count(), obstacles.size()])
	# The navigation map merges new regions on physics frames, possibly over several updates on a worker
	# thread. Wait until a query at a start position actually lands on our navigation mesh.
	var probe := get_start_positions()[0]
	var frames := 0
	while NavigationServer3D.map_get_iteration_id(navigation_map()) == 0 and frames < 600:
		await get_tree().physics_frame
		frames += 1
	while closest_walkable(probe).distance_to(probe) > 2.0 and frames < 600:
		await get_tree().physics_frame
		frames += 1
	if frames >= 600:
		push_error("GameMap: navigation map did not update")
	is_navigation_ready = true
	navigation_ready.emit()


func _load_definition(path: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary:
		push_error("GameMap: cannot read map definition %s: %s" % [path, json.get_error_message()])
		return {}
	return json.data


# ------------------------------------------------------------------ queries

func get_start_positions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for sp in def.get("start_positions", []):
		out.append(ground(Vector2(sp[0], sp[1])))
	return out


func get_oil_field_positions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for of in def.get("oil_fields", []):
		out.append(ground(Vector2(of[0], of[1])))
	return out


## Playable area (inside the edge rim), centred on the origin.
## Colour of the dust vehicles kick up (Module 18): the ground's main colour.
func dust_color() -> Color:
	var tints: Array = def.get("look", {}).get("layer_tint", [])
	if not tints.is_empty():
		return Color(tints[0][0], tints[0][1], tints[0][2])
	return Color(0.62, 0.52, 0.38)


func get_bounds() -> Rect2:
	var ew: float = def.get("edge", {}).get("width", 0.0)
	return Rect2(-map_size / 2.0 + Vector2(ew, ew), map_size - Vector2(ew, ew) * 2.0)


func height_at(x: float, z: float) -> float:
	return terrain.height_at(x, z) if terrain else 0.0


## A point on the ground at (x, z).
func ground(p: Vector2) -> Vector3:
	return Vector3(p.x, height_at(p.x, p.y), p.y)


func navigation_map() -> RID:
	return get_world_3d().navigation_map


## Closest point units can stand on.
func closest_walkable(p: Vector3) -> Vector3:
	return NavigationServer3D.map_get_closest_point(navigation_map(), p)


## Closest walkable point to the vertical line through `p`. Unlike closest_walkable() this doesn't slide
## sideways where the navigation mesh floats above or below the terrain; xz only changes when `p` is off it.
func walkable_below(p: Vector3) -> Vector3:
	return NavigationServer3D.map_get_closest_point_to_segment(navigation_map(), p + Vector3(0, 6, 0), p - Vector3(0, 6, 0))


func find_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	return NavigationServer3D.map_get_path(navigation_map(), from, to, true)


# ------------------------------------------------------------------ building

func _build_environment() -> void:
	var env := Environment.new()
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	add_child(sun)
	Graphics.register_world(env, sun, def.get("look", {}))


func _build_terrain() -> void:
	_static_body = StaticBody3D.new()
	_static_body.name = "Terrain"
	add_child(_static_body)
	var mi := MeshInstance3D.new()
	mi.name = "TerrainMesh"
	mi.mesh = terrain.build_mesh()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://scripts/core/terrain.gdshader")
	mat.set_shader_parameter("layer_albedo", load(TERRAIN_ALBEDO))
	mat.set_shader_parameter("layer_normal", load(TERRAIN_NORMAL))
	mi.material_override = mat
	terrain_material = mat
	var tints: Array = def.get("look", {}).get("layer_tint", [])
	if tints.size() == TerrainBuilder.LAYER_COUNT:
		mat.set_shader_parameter("has_tint", true)
		mat.set_shader_parameter("layer_tint", PackedVector4Array(tints.map(func(t): return Vector4(t[0], t[1], t[2], t[3]))))
	_static_body.add_child(mi)
	var col := CollisionShape3D.new()
	col.name = "TerrainCollision"
	col.shape = terrain.build_collision()
	_static_body.add_child(col)


func _add_collider(shape: Shape3D, xform: Transform3D) -> void:
	var col := CollisionShape3D.new()
	col.shape = shape
	col.transform = xform
	_static_body.add_child(col)


func _place_oil_fields() -> void:
	var holder := Node3D.new()
	holder.name = "OilFields"
	add_child(holder)
	for pos in get_oil_field_positions():
		var m := ModelUtils.load_model(PROP_DIR + "oil_field.glb")
		m.position = pos
		# turn the pump jack away from the map centre so trucks approach the open side
		m.rotation.y = atan2(pos.x, pos.z)
		holder.add_child(m)
		oil_field_nodes.append(m)
		# the pump jack blocks movement; the pool itself does not
		var pump_local := Vector3(1.8, 1.5, 1.6)
		var box := BoxShape3D.new()
		box.size = Vector3(1.6, 3.0, 3.6)
		var xform := Transform3D(Basis(Vector3.UP, m.rotation.y), pos + pump_local.rotated(Vector3.UP, m.rotation.y))
		_add_collider(box, xform)
		var pump_pos := xform.origin
		obstacles.append({"pos": Vector2(pump_pos.x, pump_pos.z), "radius": 2.0, "kind": "oil_pump"})


func _place_start_markers() -> void:
	var holder := Node3D.new()
	holder.name = "StartPositions"
	add_child(holder)
	var i := 0
	for pos in get_start_positions():
		var flag := ModelUtils.load_model("res://models/common/start_flag.glb")
		flag.name = "Start%d" % (i + 1)
		flag.position = pos
		holder.add_child(flag)
		i += 1


func _place_props() -> void:
	var holder := Node3D.new()
	holder.name = "Props"
	add_child(holder)
	for p in def.get("props", []):
		var m := ModelUtils.load_model(PROP_DIR + p["model"] + ".glb")
		if m == null:
			continue
		var pos := ground(Vector2(p["pos"][0], p["pos"][1]))
		var yaw := deg_to_rad(float(p.get("rot", 0.0)))
		m.position = pos
		m.rotation.y = yaw
		holder.add_child(m)
		var b := ModelUtils.bounds(m)
		var box := BoxShape3D.new()
		box.size = Vector3(b.size.x, maxf(b.size.y, 2.0), b.size.z)
		var center := b.get_center().rotated(Vector3.UP, yaw)
		_add_collider(box, Transform3D(Basis(Vector3.UP, yaw), pos + center))
		obstacles.append({"pos": Vector2(pos.x + center.x, pos.z + center.z),
			"radius": Vector2(b.size.x, b.size.z).length() / 2.0, "kind": p["model"]})


## Scatter trees and rocks with a fixed seed, away from bases, oil, roads, ridges and each other.
## Rendered with one MultiMesh per model type; each gets a cylinder collider.
func _scatter() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(def.get("seed", 1)) * 31
	var clump_noise := FastNoiseLite.new()
	clump_noise.seed = int(def.get("seed", 1)) + 5
	clump_noise.frequency = 0.03
	var bounds := get_bounds().grow(-2.0)
	var base_r: float = def.get("base_radius", 30)
	var oil_r: float = def.get("oil_radius", 10)
	var starts: Array = def.get("start_positions", []).map(func(s): return Vector2(s[0], s[1]))
	var oils: Array = def.get("oil_fields", []).map(func(s): return Vector2(s[0], s[1]))
	for entry in def.get("scatter", []):
		var model := ModelUtils.load_model(PROP_DIR + entry["model"] + ".glb")
		var body := ModelUtils.part(model, "Body") as MeshInstance3D
		if body == null:
			push_error("scatter model has no Body: " + entry["model"])
			model.free()
			continue
		var transforms: Array[Transform3D] = []
		var is_tree := String(entry["model"]).begins_with("tree")
		var new_trees: Array[Dictionary] = []
		var radius: float = entry["radius"]
		var clump: float = entry.get("clump", -1.0)
		var tries := 0
		while transforms.size() < int(entry["count"]) and tries < int(entry["count"]) * 40:
			tries += 1
			var p := Vector2(rng.randf_range(bounds.position.x, bounds.end.x), rng.randf_range(bounds.position.y, bounds.end.y))
			var scl := rng.randf_range(entry["min_scale"], entry["max_scale"])
			var r := radius * scl
			if clump >= 0.0 and clump_noise.get_noise_2d(p.x, p.y) < clump:
				continue
			if terrain.is_blocked(p.x, p.y) or terrain.road_at(p.x, p.y) > 0.05:
				continue
			if terrain.normal_at(p.x, p.y).y < 0.85:
				continue
			if starts.any(func(s): return p.distance_to(s) < base_r + 4.0):
				continue
			if oils.any(func(o): return p.distance_to(o) < oil_r + 4.0):
				continue
			if obstacles.any(func(o): return p.distance_to(o["pos"]) < o["radius"] + r + 1.5):
				continue
			if trees.any(func(o): return p.distance_to(o["pos"]) < o["radius"] + r + 1.5):
				continue
			var yaw := rng.randf() * TAU
			var pos := ground(p) - Vector3(0, 0.15, 0)
			var xform := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scl), pos)
			if is_tree:
				# trees don't block movement or the navigation mesh: vehicles knock them over instead
				new_trees.append({"pos": p, "radius": r, "index": transforms.size(), "xform": xform, "now": xform,
					"state": TreeState.STANDING, "t": 0.0, "axis": Vector3.ZERO})
				trees.append(new_trees.back())
			else:
				var cyl := CylinderShape3D.new()
				cyl.radius = r
				cyl.height = 3.0
				_add_collider(cyl, Transform3D(Basis(), pos + Vector3(0, 1.5, 0)))
				obstacles.append({"pos": p, "radius": r, "kind": entry["model"]})
			transforms.append(xform)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = is_tree
		mm.mesh = _swaying(body.mesh) if is_tree else body.mesh
		mm.instance_count = transforms.size()
		for i in transforms.size():
			mm.set_instance_transform(i, transforms[i])
		for t in new_trees:
			t["mm"] = mm
			var c := Vector2i(floori(t["pos"].x / TREE_CELL), floori(t["pos"].y / TREE_CELL))
			_tree_grid.get_or_add(c, []).append(t)
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Scatter_" + entry["model"]
		mmi.multimesh = mm
		add_child(mmi)
		model.free()


## Knock down standing trees within `reach` of `p` (a vehicle driving through). They fall along `dir`
## (or away from `p` when it's zero). Presentation only: trees never block movement.
func knock_trees(p: Vector2, reach: float, dir := Vector2.ZERO) -> void:
	if trees.is_empty():
		return
	var c := Vector2i(floori(p.x / TREE_CELL), floori(p.y / TREE_CELL))
	var span := int(ceil((reach + 1.5) / TREE_CELL))
	for x in range(c.x - span, c.x + span + 1):
		for y in range(c.y - span, c.y + span + 1):
			for t in _tree_grid.get(Vector2i(x, y), []):
				if t["state"] != TreeState.STANDING:
					continue
				var off: Vector2 = t["pos"] - p
				if off.length() > reach + t["radius"] * 0.5:
					continue
				var d := dir
				if d.length() < 0.01:
					d = off
				if d.length() < 0.01:
					d = Vector2.RIGHT
				d = d.normalized().rotated(randf_range(-0.35, 0.35))
				_fell(t, d)


## Knock down the trees inside a ground polygon (x/z), e.g. under a newly placed building.
func knock_trees_in(poly: PackedVector2Array) -> void:
	var centre := Vector2.ZERO
	for q in poly:
		centre += q
	centre /= maxf(poly.size(), 1)
	for t in trees:
		if t["state"] == TreeState.STANDING and Geometry2D.is_point_in_polygon(t["pos"], poly):
			_fell(t, t["pos"] - centre if t["pos"] != centre else Vector2.RIGHT)


func standing_tree_count() -> int:
	return trees.filter(func(t): return t["state"] == TreeState.STANDING).size()


func _fell(t: Dictionary, d: Vector2) -> void:
	t["state"] = TreeState.FALLING
	t["t"] = 0.0
	t["axis"] = Vector3.UP.cross(Vector3(d.x, 0, d.y).normalized())
	(t["mm"] as MultiMesh).set_instance_custom_data(t["index"], Color(1, 0, 0, 0))     # stop swaying
	_falling_trees.append(t)


func _process(delta: float) -> void:
	if _falling_trees.is_empty():
		return
	for t in _falling_trees.duplicate():
		t["t"] = minf(t["t"] + delta, TREE_FALL_TIME)
		var k: float = t["t"] / TREE_FALL_TIME
		var angle := 1.48 * k * k                         # speeds up as it goes over, like a real fall
		if k >= 1.0:
			t["state"] = TreeState.DOWN
			_falling_trees.erase(t)
		var x: Transform3D = t["xform"]
		var sink := Vector3(0, -0.25 * k, 0)             # settle into the ground a little as it lands
		t["now"] = Transform3D(Basis(t["axis"], angle) * x.basis, x.origin + sink)
		(t["mm"] as MultiMesh).set_instance_transform(t["index"], t["now"])


## A copy of a tree mesh whose materials sway in the wind (foliage.gdshader); same look otherwise.
func _swaying(mesh: Mesh) -> Mesh:
	var copy := mesh.duplicate() as Mesh
	var h := maxf(mesh.get_aabb().end.y, 1.0)
	for i in copy.get_surface_count():
		var src := copy.surface_get_material(i) as BaseMaterial3D
		if src == null:
			continue
		var m := ShaderMaterial.new()
		m.shader = FOLIAGE_SHADER
		m.set_shader_parameter("albedo", src.albedo_color)
		m.set_shader_parameter("has_tex", src.albedo_texture != null)
		if src.albedo_texture:
			m.set_shader_parameter("albedo_tex", src.albedo_texture)
		m.set_shader_parameter("roughness", src.roughness)
		m.set_shader_parameter("height", h)
		m.set_shader_parameter("sway", 0.02 * h)
		copy.surface_set_material(i, m)
	return copy


func _bake_navigation() -> void:
	var t0 := Time.get_ticks_msec()
	var nm := NavigationMesh.new()
	nm.cell_size = 0.5
	nm.cell_height = 0.25
	nm.agent_radius = NAV_AGENT_RADIUS
	nm.agent_height = 2.0
	nm.agent_max_climb = 0.5
	nm.agent_max_slope = NAV_MAX_SLOPE
	nm.region_min_size = 8.0
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_ROOT_NODE_CHILDREN
	var source := NavigationMeshSourceGeometryData3D.new()
	# ROOT_NODE_CHILDREN scans the children of the given root, so pass the map (parent of the terrain body).
	NavigationServer3D.parse_source_geometry_data(nm, source, self)
	_source_vertices = source.get_vertices()
	_source_indices = source.get_indices()
	NavigationServer3D.bake_from_source_geometry_data(nm, source)
	nav_region = NavigationRegion3D.new()
	nav_region.name = "Navigation"
	nav_region.navigation_mesh = nm
	add_child(nav_region)
	_build_walk_grid(nm)
	bake_time_ms = Time.get_ticks_msec() - t0


## Rebake the navigation mesh with these footprints (ground polygons, x/z) cut out. Used when buildings are
## placed or destroyed. Reuses the terrain geometry parsed at load, so only the bake itself runs (~50 ms).
## Emits navigation_changed once the navigation server uses the new mesh.
func set_obstructions(polygons: Array) -> void:
	var t0 := Time.get_ticks_msec()
	var nm := nav_region.navigation_mesh.duplicate() as NavigationMesh
	nm.clear_polygons()
	var source := NavigationMeshSourceGeometryData3D.new()
	source.set_vertices(_source_vertices)
	source.set_indices(_source_indices)
	for poly in polygons:
		knock_trees_in(PackedVector2Array(poly))
		var verts := PackedVector3Array()
		var low := INF
		for p in poly:
			verts.append(Vector3(p.x, 0, p.y))
			low = minf(low, height_at(p.x, p.y))
		source.add_projected_obstruction(verts, low - 2.0, 14.0, false)
	# The bake and the walk grid take ~100 ms: they run on a worker thread so frames keep coming (the game
	# session doesn't step until navigation_changed, so every run still sees the same navigation).
	_rebake_serial += 1
	var serial := _rebake_serial
	var grid := [PackedByteArray()]
	_finish_rebake_task()
	var task := WorkerThreadPool.add_task(func():
		NavigationServer3D.bake_from_source_geometry_data(nm, source)
		grid[0] = _walk_grid_from(nm))
	_rebake_task = task
	while _rebake_task == task and not WorkerThreadPool.is_task_completed(task) and is_inside_tree():
		await get_tree().process_frame
	if _rebake_task == task:
		_finish_rebake_task()
	if serial != _rebake_serial or not is_inside_tree():
		return      # a newer rebake has started (or the map is gone): that one reports
	obstruction_count = polygons.size()
	nav_region.navigation_mesh = nm
	_walk_grid = grid[0]
	last_rebake_ms = Time.get_ticks_msec() - t0
	var before := NavigationServer3D.map_get_iteration_id(navigation_map())
	var frames := 0
	# the server syncs regions asynchronously: the map's iteration id can move before the new mesh is in,
	# so also wait until a query near a walkable vertex answers from the new mesh
	var probe := nm.get_vertices()[nm.get_polygon(0)[0]] if nm.get_polygon_count() > 0 else Vector3.ZERO
	nm = null          # don't keep these alive while we wait (the map may be freed meanwhile)
	source = null
	while is_inside_tree() and frames < 120 and (NavigationServer3D.map_get_iteration_id(navigation_map()) == before
			or closest_walkable(probe).distance_to(probe) > 1.0):
		await get_tree().physics_frame
		frames += 1
	navigation_changed.emit()


## Wait for the worker task of a rebake, if one is running (the map must outlive it: the task reads it).
func _finish_rebake_task() -> void:
	if _rebake_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_rebake_task)
		_rebake_task = -1


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_finish_rebake_task()


## Rasterize the navigation mesh into a grid of walkable cells, so units can check "am I on walkable
## ground?" every step without a navigation server query. Pieces of mesh well above the terrain (tops of
## props) are left out.
func _build_walk_grid(nm: NavigationMesh) -> void:
	_walk_origin = -map_size / 2.0
	_walk_size = Vector2i(ceili(map_size.x / WALK_CELL), ceili(map_size.y / WALK_CELL))
	_walk_grid = _walk_grid_from(nm)


## The walk grid for `nm` (only reads the map, so it can run on a worker thread).
func _walk_grid_from(nm: NavigationMesh) -> PackedByteArray:
	var walk := PackedByteArray()
	walk.resize(_walk_size.x * _walk_size.y)
	var verts := nm.get_vertices()
	for i in nm.get_polygon_count():
		var poly := nm.get_polygon(i)
		var pts := PackedVector2Array()
		var avg_y := 0.0
		for vi in poly:
			pts.append(Vector2(verts[vi].x, verts[vi].z))
			avg_y += verts[vi].y
		avg_y /= poly.size()
		var c := _polygon_center(pts)
		if avg_y > height_at(c.x, c.y) + 1.5:
			continue
		var lo := _walk_cell(Vector2(INF, INF).min(pts[0]))
		var hi := lo
		for pt in pts:
			lo = lo.min(_walk_cell(pt))
			hi = hi.max(_walk_cell(pt))
		for y in range(maxi(lo.y, 0), mini(hi.y, _walk_size.y - 1) + 1):
			for x in range(maxi(lo.x, 0), mini(hi.x, _walk_size.x - 1) + 1):
				var centre := _walk_origin + (Vector2(x, y) + Vector2(0.5, 0.5)) * WALK_CELL
				if Geometry2D.is_point_in_polygon(centre, pts):
					walk[y * _walk_size.x + x] = 1
	return walk


func _walk_cell(p: Vector2) -> Vector2i:
	return Vector2i(floori((p.x - _walk_origin.x) / WALK_CELL), floori((p.y - _walk_origin.y) / WALK_CELL))


static func _polygon_center(pts: PackedVector2Array) -> Vector2:
	var c := Vector2.ZERO
	for p in pts:
		c += p
	return c / pts.size()


## True if (x, z) is on the walkable part of the navigation mesh (0.5 m grid; see _build_walk_grid).
func is_walkable(x: float, z: float) -> bool:
	var c := _walk_cell(Vector2(x, z))
	if c.x < 0 or c.y < 0 or c.x >= _walk_size.x or c.y >= _walk_size.y:
		return false
	return _walk_grid[c.y * _walk_size.x + c.x] == 1
