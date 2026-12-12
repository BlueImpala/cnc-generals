class_name ModelUtils
extends RefCounted
## Helpers for the Blender-made models (naming contract: see tools/blender/kit.py).

const TEAM_MATERIAL := "TeamColor"


## Instantiate a model scene by path. Returns null (and reports) if it is missing.
static func load_model(path: String) -> Node3D:
	if not ResourceLoader.exists(path):
		push_error("model not found: " + path)
		return null
	return (load(path) as PackedScene).instantiate() as Node3D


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


## Bounding box of all meshes, in the root's local space.
static func bounds(root: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var box := relative_transform(root, m) * m.get_aabb()
		out = box if first else out.merge(box)
		first = false
	return out
