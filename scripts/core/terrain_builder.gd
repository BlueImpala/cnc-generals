class_name TerrainBuilder
extends RefCounted
## Builds terrain heights, colors, render mesh and collision shape from a map definition (data/maps/*.json).
##
## Heights are sampled on a 1 m grid centred on the origin. The grid is shared by the render mesh,
## the HeightMapShape3D collision and height_at(), so units, physics and visuals always agree.
##
## Feature types:
##   hills   - gentle cosine bumps; walkable.
##   ridges  - sharp rocky ridges (a segment, or a point for a rock spire). Linear sides steeper than the
##             navigation slope limit, so they block movement and have no walkable top.
##   edge    - a steep rim around the map border.
##   bases / oil fields - flattened areas for building.
##   roads   - smoothed, darker paths (visual guidance; also remove bumps).

const RIDGE_SLOPE_WIDTH := 3.0   # extra metres beyond half-width over which a ridge falls to the ground
const FLATTEN_FALLOFF := 12.0    # metres over which flattened areas blend back into the terrain

# colors (linear) for the vertex-colored terrain shader
const C_SAND := Color(0.34, 0.25, 0.14)
const C_SAND_DARK := Color(0.27, 0.19, 0.105)
const C_SCRUB := Color(0.17, 0.165, 0.075)
const C_ROCK := Color(0.16, 0.13, 0.10)
const C_ROCK_DARK := Color(0.09, 0.075, 0.06)
const C_ROAD := Color(0.22, 0.165, 0.10)
const C_BASE := Color(0.30, 0.24, 0.155)

var def: Dictionary
var size := Vector2i(200, 200)
var width := 0          # samples along x
var depth := 0          # samples along z
var heights := PackedFloat32Array()
var blocked := PackedByteArray()     # 1 where ridges/edge make the ground impassable
var road := PackedFloat32Array()     # 0..1 road strength
var _noise := PackedFloat32Array()
var _height_noise := FastNoiseLite.new()
var _color_noise := FastNoiseLite.new()


func _init(definition: Dictionary) -> void:
	def = definition
	var s: Array = def.get("size", [200, 200])
	size = Vector2i(int(s[0]), int(s[1]))
	width = size.x + 1
	depth = size.y + 1
	var seed: int = int(def.get("seed", 1))
	_height_noise.seed = seed
	_height_noise.frequency = 0.035
	_height_noise.fractal_octaves = 3
	_color_noise.seed = seed + 17
	_color_noise.frequency = 0.02
	_color_noise.fractal_octaves = 2


# ------------------------------------------------------------------ coordinates

func sample_pos(ix: int, iz: int) -> Vector2:
	return Vector2(ix - size.x / 2.0, iz - size.y / 2.0)


func _index(ix: int, iz: int) -> int:
	return iz * width + ix


## Grid index range covering a world-space rectangle (clamped to the map).
func _range(center: Vector2, radius: float) -> Rect2i:
	var x0 := clampi(int(floor(center.x - radius + size.x / 2.0)), 0, width - 1)
	var x1 := clampi(int(ceil(center.x + radius + size.x / 2.0)), 0, width - 1)
	var z0 := clampi(int(floor(center.y - radius + size.y / 2.0)), 0, depth - 1)
	var z1 := clampi(int(ceil(center.y + radius + size.y / 2.0)), 0, depth - 1)
	return Rect2i(x0, z0, x1 - x0, z1 - z0)


static func _v2(a: Array) -> Vector2:
	return Vector2(float(a[0]), float(a[1]))


static func dist_to_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var len2 := ab.length_squared()
	if len2 < 0.0001:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / len2, 0.0, 1.0)
	return p.distance_to(a + ab * t)


# ------------------------------------------------------------------ heights

func build() -> void:
	var n := width * depth
	heights.resize(n)
	blocked.resize(n)
	road.resize(n)
	_noise.resize(n)
	blocked.fill(0)
	road.fill(0.0)
	var noise_h: float = def.get("noise_height", 0.4)
	for iz in depth:
		for ix in width:
			var p := sample_pos(ix, iz)
			var v := _height_noise.get_noise_2d(p.x, p.y) * noise_h
			_noise[_index(ix, iz)] = v
			heights[_index(ix, iz)] = v

	for hill in def.get("hills", []):
		var c := _v2(hill["pos"])
		var r: float = hill["radius"]
		var h: float = hill["height"]
		var rect := _range(c, r)
		for iz in range(rect.position.y, rect.end.y + 1):
			for ix in range(rect.position.x, rect.end.x + 1):
				var d := sample_pos(ix, iz).distance_to(c)
				if d < r:
					heights[_index(ix, iz)] += h * 0.5 * (1.0 + cos(PI * d / r))

	for ridge in def.get("ridges", []):
		var a := _v2(ridge["from"])
		var b := _v2(ridge["to"])
		var reach: float = float(ridge["width"]) / 2.0 + RIDGE_SLOPE_WIDTH
		var h: float = ridge["height"]
		var rect := _range((a + b) / 2.0, a.distance_to(b) / 2.0 + reach)
		for iz in range(rect.position.y, rect.end.y + 1):
			for ix in range(rect.position.x, rect.end.x + 1):
				var d := dist_to_segment(sample_pos(ix, iz), a, b)
				if d < reach:
					var i := _index(ix, iz)
					# linear sides, rough rocky surface
					var rh := h * (1.0 - d / reach) + absf(_noise[i]) * 1.5
					heights[i] = maxf(heights[i], rh)
					blocked[i] = 1

	var edge: Dictionary = def.get("edge", {"width": 8, "height": 10})
	var ew: float = edge["width"]
	var eh: float = edge["height"]
	for iz in depth:
		for ix in width:
			var p := sample_pos(ix, iz)
			var e := minf(size.x / 2.0 - absf(p.x), size.y / 2.0 - absf(p.y))
			if e < ew:
				var i := _index(ix, iz)
				heights[i] = maxf(heights[i], eh * (1.0 - e / ew) + absf(_noise[i]) * 2.0)
				blocked[i] = 1

	# flatten bases and oil fields (overrides ridges and the edge)
	var base_r: float = def.get("base_radius", 30)
	var oil_r: float = def.get("oil_radius", 10)
	for sp in def.get("start_positions", []):
		_flatten(_v2(sp), base_r)
	for of in def.get("oil_fields", []):
		_flatten(_v2(of), oil_r)

	# roads: mark strength, and smooth away the small bumps
	var road_w: float = def.get("road_width", 6)
	for line in def.get("roads", []):
		for k in range(line.size() - 1):
			var a := _v2(line[k])
			var b := _v2(line[k + 1])
			var rect := _range((a + b) / 2.0, a.distance_to(b) / 2.0 + road_w)
			for iz in range(rect.position.y, rect.end.y + 1):
				for ix in range(rect.position.x, rect.end.x + 1):
					var d := dist_to_segment(sample_pos(ix, iz), a, b)
					var s := 1.0 - smoothstep(road_w * 0.35, road_w * 0.5 + 0.5, d)
					var i := _index(ix, iz)
					if s > road[i]:
						road[i] = s
	for i in heights.size():
		if road[i] > 0.0 and blocked[i] == 0:
			heights[i] -= _noise[i] * road[i] * 0.9


func _flatten(c: Vector2, r: float) -> void:
	var rect := _range(c, r + FLATTEN_FALLOFF)
	for iz in range(rect.position.y, rect.end.y + 1):
		for ix in range(rect.position.x, rect.end.x + 1):
			var d := sample_pos(ix, iz).distance_to(c)
			var k := 1.0 - smoothstep(r, r + FLATTEN_FALLOFF, d)
			if k > 0.0:
				var i := _index(ix, iz)
				heights[i] = lerpf(heights[i], 0.0, k)
				if k > 0.5:
					blocked[i] = 0


## Terrain height at a world position (bilinear, same as the collision shape).
func height_at(x: float, z: float) -> float:
	var fx := clampf(x + size.x / 2.0, 0.0, size.x - 0.0001)
	var fz := clampf(z + size.y / 2.0, 0.0, size.y - 0.0001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	var h00 := heights[_index(ix, iz)]
	var h10 := heights[_index(ix + 1, iz)]
	var h01 := heights[_index(ix, iz + 1)]
	var h11 := heights[_index(ix + 1, iz + 1)]
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)


func normal_at(x: float, z: float) -> Vector3:
	var hx := height_at(x + 0.5, z) - height_at(x - 0.5, z)
	var hz := height_at(x, z + 0.5) - height_at(x, z - 0.5)
	return Vector3(-hx, 1.0, -hz).normalized()


func is_blocked(x: float, z: float) -> bool:
	var ix := clampi(roundi(x + size.x / 2.0), 0, width - 1)
	var iz := clampi(roundi(z + size.y / 2.0), 0, depth - 1)
	return blocked[_index(ix, iz)] == 1


func road_at(x: float, z: float) -> float:
	var ix := clampi(roundi(x + size.x / 2.0), 0, width - 1)
	var iz := clampi(roundi(z + size.y / 2.0), 0, depth - 1)
	return road[_index(ix, iz)]


# ------------------------------------------------------------------ mesh + collision

func build_mesh() -> ArrayMesh:
	var n := width * depth
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	verts.resize(n)
	normals.resize(n)
	colors.resize(n)
	var base_r: float = def.get("base_radius", 30)
	var starts: Array = def.get("start_positions", []).map(func(s): return _v2(s))
	for iz in depth:
		for ix in width:
			var i := _index(ix, iz)
			var p := sample_pos(ix, iz)
			var h := heights[i]
			verts[i] = Vector3(p.x, h, p.y)
			var hl := heights[_index(maxi(ix - 1, 0), iz)]
			var hr := heights[_index(mini(ix + 1, width - 1), iz)]
			var hu := heights[_index(ix, maxi(iz - 1, 0))]
			var hd := heights[_index(ix, mini(iz + 1, depth - 1))]
			var nrm := Vector3((hl - hr) * 0.5, 1.0, (hu - hd) * 0.5).normalized()
			normals[i] = nrm
			# color: sand with patches, scrub, rock on slopes, roads, compacted base ground
			var cn := _color_noise.get_noise_2d(p.x, p.y)
			var c := C_SAND.lerp(C_SAND_DARK, clampf(cn * 1.5 + 0.5, 0.0, 1.0) * 0.6)
			if cn > 0.25:
				c = c.lerp(C_SCRUB, clampf((cn - 0.25) * 3.0, 0.0, 0.7))
			for s in starts:
				var d: float = p.distance_to(s)
				if d < base_r:
					c = c.lerp(C_BASE, 0.5 * (1.0 - smoothstep(base_r * 0.6, base_r, d)))
			c = c.lerp(C_ROAD, road[i] * 0.85)
			var steep := 1.0 - smoothstep(0.72, 0.9, nrm.y)
			c = c.lerp(C_ROCK.lerp(C_ROCK_DARK, clampf(_noise[i] * 2.0 + 0.5, 0.0, 1.0)), steep)
			colors[i] = c
	var indices := PackedInt32Array()
	indices.resize((width - 1) * (depth - 1) * 6)
	var k := 0
	for iz in depth - 1:
		for ix in width - 1:
			var a := _index(ix, iz)
			var b := a + 1
			var c2 := a + width
			var d2 := c2 + 1
			indices[k] = a; indices[k + 1] = b; indices[k + 2] = c2
			indices[k + 3] = b; indices[k + 4] = d2; indices[k + 5] = c2
			k += 6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func build_collision() -> HeightMapShape3D:
	var shape := HeightMapShape3D.new()
	shape.map_width = width
	shape.map_depth = depth
	shape.map_data = heights
	return shape
