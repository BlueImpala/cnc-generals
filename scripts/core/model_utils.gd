class_name ModelUtils
extends RefCounted
## Helpers for the Blender-made models (naming contract: see tools/blender/kit.py).

const TEAM_MATERIAL := "TeamColor"
## Faction detail textures (Module 22, made by tools/blender/models_detail.py) and how many metres one tile covers.
const DETAIL_DIR := "res://models/common/detail_%s.jpg"
const DETAIL_TILE := {"alliance": 4.0, "federation": 3.0, "rebels": 3.0}

static var _detailed := {}       # meshes whose materials already carry the detail layer
static var _detail_copies := {}  # source material -> copy with the detail layer (shared by every model)


## Instantiate a model scene by path. Returns null (and reports) if it is missing.
static func load_model(path: String) -> Node3D:
	if not ResourceLoader.exists(path):
		push_error("model not found: " + path)
		return null
	var model := (load(path) as PackedScene).instantiate() as Node3D
	var faction := path.get_base_dir().get_file()
	if DETAIL_TILE.has(faction):
		add_detail(model, faction)
	return model


## Lay the faction's tiling detail texture (panel lines, rivets, scratches) over every baked material of the
## model, projected along the model's own axes. Done once per mesh resource: all instances share the result.
## Skinned models (soldiers) are left out: the projection would slide over them as they move.
static func add_detail(model: Node3D, faction: String) -> void:
	if not model.find_children("*", "Skeleton3D", true, false).is_empty():
		return
	var tex := load(DETAIL_DIR % faction) as Texture2D
	if tex == null:
		return
	var b := bounds(model)
	var tile: float = DETAIL_TILE[faction] * (2.0 if maxf(b.size.x, b.size.z) > 7.5 else 1.0)   # bigger panels on buildings
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := (mi as MeshInstance3D).mesh
		if mesh == null or _detailed.has(mesh):
			continue
		_detailed[mesh] = true
		for i in mesh.get_surface_count():
			var mat := mesh.surface_get_material(i) as StandardMaterial3D
			if mat == null or mat.albedo_texture == null:
				continue
			if not _detail_copies.has(mat):
				var copy := mat.duplicate() as StandardMaterial3D
				copy.detail_enabled = true
				copy.detail_albedo = tex
				copy.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
				copy.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
				copy.uv2_triplanar = true
				copy.uv2_triplanar_sharpness = 8.0
				copy.uv2_scale = Vector3.ONE / tile
				copy.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
				_detail_copies[mat] = copy
			mesh.surface_set_material(i, _detail_copies[mat])


## Recolor every surface that uses the TeamColor material. Other materials are left untouched.
## Returns the number of surfaces recolored.
static func apply_team_color(root: Node, color: Color) -> int:
	var count := 0
	var cache := {}   # source material -> recolored copy, so a model shares one copy
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := mi as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		for i in mesh_instance.mesh.get_surface_count():
			var mat := mesh_instance.mesh.surface_get_material(i)
			if mat == null or mat.resource_name != TEAM_MATERIAL:
				continue
			if not cache.has(mat):
				var copy := mat.duplicate() as BaseMaterial3D
				copy.albedo_color = color
				cache[mat] = copy
			mesh_instance.set_surface_override_material(i, cache[mat])
			count += 1
	return count


## Named part (Turret, Muzzle, Rotor, Exit, Dock, ...) or null.
static func part(root: Node, part_name: String) -> Node3D:
	return root.find_child(part_name, true, false) as Node3D


## Transform of `node` relative to `root` (works outside the scene tree).
static func relative_transform(root: Node, node: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var n: Node = node
	while n != null and n != root:
		if n is Node3D:
			t = (n as Node3D).transform * t
		n = n.get_parent()
	return t


## Bounding box of all meshes, in the root's local space. The "Detail" meshes (antennas, masts, lamps, clutter added
## in Module 22 and 33) are left out, so sizes the game measures from models stay the same.
static func bounds(root: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.name.begins_with("Detail"):
			continue
		var box := relative_transform(root, m) * m.get_aabb()
		out = box if first else out.merge(box)
		first = false
	return out
