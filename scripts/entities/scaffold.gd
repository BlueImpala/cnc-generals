class_name Scaffold
extends RefCounted
## Module 18: the scaffolding around a building under construction. Poles, rails, planks and braces around the
## model's footprint, as one mesh (cached per size, shared by every site of that size).

const LEVEL := 1.6          # metres between plank levels
const POLE_GAP := 3.0       # metres between poles along a side
const MARGIN := 0.45        # how far outside the building it stands

static var _meshes := {}
static var _material: StandardMaterial3D


## A scaffold mesh instance for a building whose model spans `size` (x, z) and is `height` tall.
static func make(size: Vector2, height: float) -> MeshInstance3D:
	var key := "%.1f,%.1f,%.1f" % [size.x, size.y, height]
	if not _meshes.has(key):
		_meshes[key] = _build(size + Vector2.ONE * MARGIN * 2.0, height + 0.4)
	var mi := MeshInstance3D.new()
	mi.name = "Scaffold"
	mi.mesh = _meshes[key]
	mi.material_override = _mat()
	return mi


static func _mat() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.roughness = 0.8
	return _material


static func _build(size: Vector2, height: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var metal := Color(0.45, 0.45, 0.47)
	var wood := Color(0.42, 0.3, 0.17)
	var hx := size.x / 2.0
	var hz := size.y / 2.0
	var levels := maxi(int(height / LEVEL), 1)
	var top := levels * LEVEL
	# the four sides: (start, end) corners
	var sides := [[Vector2(-hx, -hz), Vector2(hx, -hz)], [Vector2(hx, -hz), Vector2(hx, hz)],
		[Vector2(hx, hz), Vector2(-hx, hz)], [Vector2(-hx, hz), Vector2(-hx, -hz)]]
	for side in sides:
		var a: Vector2 = side[0]
		var b: Vector2 = side[1]
		var length := a.distance_to(b)
		var dir := (b - a) / length
		var out := Vector2(dir.y, -dir.x)        # points away from the building
		var poles := maxi(int(ceil(length / POLE_GAP)), 1)
		for i in poles:                          # the far corner is the next side's first pole
			var p := a + dir * (length * i / poles)
			_box(st, Vector3(p.x, top / 2.0, p.y), Vector3(0.08, top, 0.08), 0.0, metal)
		var yaw := atan2(dir.x, dir.y)
		var mid := (a + b) / 2.0
		for l in range(1, levels + 1):
			var y := l * LEVEL
			_box(st, Vector3(mid.x, y, mid.y), Vector3(0.06, 0.06, length), yaw, metal)      # rail
			var plank := mid - out * 0.3
			_box(st, Vector3(plank.x, y - 0.05, plank.y), Vector3(0.6, 0.05, length), yaw, wood)
		# one brace per side, corner to corner across the bottom level
		var brace_len := sqrt(length * length + LEVEL * LEVEL)
		var t := Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -atan2(LEVEL, length)),
			Vector3(mid.x, LEVEL / 2.0, mid.y) + Vector3(out.x, 0, out.y) * 0.05)
		_box_xf(st, t, Vector3(0.05, 0.05, brace_len), metal)
	st.generate_normals()
	return st.commit()


static func _box(st: SurfaceTool, center: Vector3, size: Vector3, yaw: float, color: Color) -> void:
	_box_xf(st, Transform3D(Basis(Vector3.UP, yaw), center), size, color)


static func _box_xf(st: SurfaceTool, xf: Transform3D, size: Vector3, color: Color) -> void:
	var h := size / 2.0
	var c := [Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(-h.x, h.y, -h.z),
		Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z)]
	var faces := [[0, 3, 2, 1], [4, 5, 6, 7], [0, 4, 7, 3], [1, 2, 6, 5], [3, 7, 6, 2], [0, 1, 5, 4]]
	st.set_smooth_group(-1)
	for f in faces:
		st.set_color(color)
		for idx in [f[0], f[2], f[1], f[0], f[3], f[2]]:   # clockwise = front face in Godot
			st.add_vertex(xf * c[idx])
