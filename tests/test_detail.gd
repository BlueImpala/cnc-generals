extends TestCase
## Module 22: detailed, textured models. Every model carries its own baked texture (ambient occlusion and
## weathering), vehicles and buildings get their faction's tiling detail layer and faction-styled shape detail,
## and the models stay within the download budget.

## Godot's imported model data before Module 22 (meshes, materials, textures), in bytes.
const SIZE_BEFORE := 1044 * 1024
## New content added after Module 22 (the three superweapon buildings of Module 28) is on top of that budget.
const SIZE_ADDED_SINCE := 140 * 1024
## Detailed map props and the new palm (Module 33 rendering pass).
const SIZE_PROPS_DETAILED := 300 * 1024
const SIZE_INFANTRY_DETAILED := 700 * 1024      # Module 33 soldiers: 7 models, ~4k triangles and a 256 px bake each
## Module 33: factions whose vehicles and buildings are the detailed models (tools/blender/hq_*.py). They carry
## their own hand-built detail instead of the generic dressing, with bigger bakes and more geometry.
const DETAILED_FACTIONS := ["alliance", "federation", "rebels"]
## extra download each detailed faction may add (its models were ~0.5 MB before; the detailed ones carry automatic
## LODs and shadow meshes too, to keep frame times down)
const SIZE_PER_DETAILED_FACTION := 3000 * 1024
const UNTEXTURED := ["glass", "light", "lamp", "lens", "glow", "fire", "flame", "screen", "tread"]
## materials only the shape detail (tools/blender/dress.py) uses
const VEHICLE_DRESSING := ["Emblem", "EmblemRed"]
const BUILDING_DRESSING := ["WallLamp", "DressSteel", "Crate", "Barrel", "Stripe", "Tire"]


func _models() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in GameData.units:
		out.append(GameData.units[id])
	for id in GameData.buildings:
		out.append(GameData.buildings[id])
	return out


func _materials(root: Node) -> Array[StandardMaterial3D]:
	var out: Array[StandardMaterial3D] = []
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := (mi as MeshInstance3D).mesh
		for i in mesh.get_surface_count():
			var mat := mesh.surface_get_material(i) as StandardMaterial3D
			if mat and not mat in out:
				out.append(mat)
	return out


func _textured(mat: StandardMaterial3D) -> bool:
	var n := mat.resource_name.to_lower()
	if n == "":
		return false      # the tiny unnamed anchor finalize() joins into every Body
	for s in UNTEXTURED:
		if s in n:
			return false
	return not mat.emission_enabled


func test_every_model_has_a_baked_texture() -> void:
	for d in _models():
		var m := ModelUtils.load_model(d["model"])
		var textures := {}
		for mat in _materials(m):
			if _textured(mat):
				check(mat.albedo_texture != null, "%s: material %s uses the baked texture" % [d["id"], mat.resource_name])
				if mat.albedo_texture:
					textures[mat.albedo_texture.resource_path] = true
		check_eq(textures.size(), 1, "%s: one baked texture shared by all its materials" % d["id"])
		var path: String = textures.keys()[0] if textures.size() == 1 else ""
		check(path.ends_with("_bake.jpg"), "%s: texture is the model's own bake (%s)" % [d["id"], path])
		m.free()


func test_faction_detail_layer() -> void:
	for d in _models():
		var m := ModelUtils.load_model(d["model"])
		var skinned := not m.find_children("*", "Skeleton3D", true, false).is_empty()
		for mat in _materials(m):
			if mat.albedo_texture == null:
				continue
			if skinned:
				check(not mat.detail_enabled, "%s: soldiers have no projected detail (it would slide)" % d["id"])
			else:
				check(mat.detail_enabled and mat.detail_albedo != null and mat.uv2_triplanar,
					"%s: %s has the detail layer" % [d["id"], mat.resource_name])
				if mat.detail_albedo:
					check(mat.detail_albedo.resource_path.ends_with("detail_%s.jpg" % d["faction"]),
						"%s: detail texture is its faction's" % d["id"])
		m.free()
	# shared, not copied per instance
	var a := ModelUtils.load_model("res://models/alliance/hunter_tank.glb")
	var b := ModelUtils.load_model("res://models/alliance/hunter_tank.glb")
	check(_materials(a) == _materials(b), "two tanks share the same detailed materials")
	a.free()
	b.free()


func test_faction_styled_shape_detail() -> void:
	for d in _models():
		if d.get("category", "") == "infantry":
			continue
		var m := ModelUtils.load_model(d["model"])
		var names := _materials(m).map(func(mat): return mat.resource_name)
		if d.get("faction", "") in DETAILED_FACTIONS:
			check(names.size() >= 8, "%s: detailed model has its own detail (%d materials)" % [d["id"], names.size()])
			m.free()
			continue
		var wanted: Array = BUILDING_DRESSING if GameData.buildings.has(d["id"]) else VEHICLE_DRESSING
		check(wanted.any(func(n): return n in names), "%s: has faction shape detail (%s)" % [d["id"], ", ".join(names)])
		m.free()


func test_download_stays_within_budget() -> void:
	var total := 0
	var dirs := ["res://models"]
	while not dirs.is_empty():
		var dir: String = dirs.pop_back()
		for sub in DirAccess.get_directories_at(dir):
			dirs.append(dir.path_join(sub))
		for f in DirAccess.get_files_at(dir):
			if not f.ends_with(".import"):
				continue
			var cfg := ConfigFile.new()
			if cfg.load(dir.path_join(f)) != OK:
				continue
			for dest in cfg.get_value("deps", "dest_files", []):
				var file := FileAccess.open(dest, FileAccess.READ)
				if file:
					total += file.get_length()
	print("    models in the game: %d KB (%+.0f%% vs before Module 22)" % [total / 1024, 100.0 * (total - SIZE_BEFORE) / SIZE_BEFORE])
	var budget := SIZE_BEFORE * 1.42 + SIZE_ADDED_SINCE + SIZE_PROPS_DETAILED + SIZE_INFANTRY_DETAILED + SIZE_PER_DETAILED_FACTION * DETAILED_FACTIONS.size()
	check(total <= budget, "model download stays within its budget (%d KB of %d KB)" % [total / 1024, budget / 1024])
