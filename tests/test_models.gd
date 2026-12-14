extends TestCase
## Module 3: every unit/building in the data has a Blender model that loads, is the right size,
## stands on the ground, faces forward (+Z in Godot), has team color, and has the named parts the game needs.

const PROPS := ["oil_field", "rock_a", "rock_b", "tree_pine", "tree_broad", "tree_palm", "ruined_building"]


func _load(path: String) -> Node3D:
	if not ResourceLoader.exists(path):
		failures.append("missing model: " + path)
		return null
	return (load(path) as PackedScene).instantiate() as Node3D


func _has_team_color(root: Node) -> bool:
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := (mi as MeshInstance3D).mesh
		for i in mesh.get_surface_count():
			var mat := mesh.surface_get_material(i)
			if mat and mat.resource_name == ModelUtils.TEAM_MATERIAL:
				return true
	return false


## Muzzle must sit in front of the model (+Z) when the turret faces forward.
func _check_muzzle(root: Node3D, id: String) -> void:
	var muzzle := ModelUtils.part(root, "Muzzle")
	check(muzzle != null, id + ": has a Muzzle")
	if muzzle:
		var pos := ModelUtils.relative_transform(root, muzzle).origin
		# in front of what it turns around (a rear-mounted launcher's muzzle can sit behind the model's centre)
		var turret := ModelUtils.part(root, "Turret")
		var base := ModelUtils.relative_transform(root, turret).origin.z if turret else 0.0
		check(pos.z > base + 0.3, id + ": Muzzle is at the front (z=%.2f, turns around z=%.2f)" % [pos.z, base])
		check(pos.y > 0.3, id + ": Muzzle is above the ground (y=%.2f)" % pos.y)


func test_unit_models() -> void:
	for id in GameData.units:
		var u: Dictionary = GameData.units[id]
		var m := _load(u["model"])
		if m == null:
			continue
		var b := ModelUtils.bounds(m)
		var radius: float = u["radius"]
		var half := maxf(maxf(absf(b.position.x), absf(b.end.x)), maxf(absf(b.position.z), absf(b.end.z)))
		check(absf(b.position.y) < 0.1, "%s: stands on the ground (min y %.2f)" % [id, b.position.y])
		check(half <= radius * 2.4 and half >= radius * 0.6,
			"%s: size fits its radius %.1f (half-extent %.2f)" % [id, radius, half])
		var height_range := Vector2(1.6, 2.4) if u["category"] == "infantry" else Vector2(1.4, 5.0)
		check(b.size.y >= height_range.x and b.size.y <= height_range.y, "%s: height %.2f" % [id, b.size.y])
		check(_has_team_color(m), id + ": has a TeamColor part")
		check(ModelUtils.part(m, "Body") != null, id + ": static parts joined into Body")
		if u["weapons"].size() > 0:
			_check_muzzle(m, id)
		if u["turret"]:
			var t := ModelUtils.part(m, "Turret")
			check(t != null, id + ": has a Turret")
			if t:
				var muzzle := ModelUtils.part(m, "Muzzle")
				check(muzzle != null and t.is_ancestor_of(muzzle), id + ": Muzzle turns with the Turret")
		if u["movement"] == "air":
			check(ModelUtils.part(m, "Rotor") != null, id + ": has a Rotor")
		m.free()


func test_building_models() -> void:
	for id in GameData.buildings:
		var bd: Dictionary = GameData.buildings[id]
		var m := _load(bd["model"])
		if m == null:
			continue
		var b := ModelUtils.bounds(m)
		var fp: Array = bd["footprint"]
		check(absf(b.position.y) < 0.1, "%s: stands on the ground (min y %.2f)" % [id, b.position.y])
		check(b.size.x <= fp[0] + 0.6 and b.size.x >= fp[0] * 0.6, "%s: width %.1f fits footprint %s" % [id, b.size.x, fp[0]])
		check(b.size.z <= fp[1] + 0.6 and b.size.z >= fp[1] * 0.6, "%s: depth %.1f fits footprint %s" % [id, b.size.z, fp[1]])
		check(b.size.y >= 2.0, "%s: tall enough (%.1f)" % [id, b.size.y])
		check(_has_team_color(m), id + ": has a TeamColor part")
		if bd["role"] in ["hq", "production", "refinery"]:
			var exit := ModelUtils.part(m, "Exit")
			check(exit != null, id + ": has an Exit")
			if exit:
				check(ModelUtils.relative_transform(m, exit).origin.z > 0.0, id + ": Exit is at the front")
		if bd["role"] == "refinery":
			check(ModelUtils.part(m, "Dock") != null, id + ": has a Dock")
		if bd["weapons"].size() > 0:
			_check_muzzle(m, id)
		if bd["turret"]:
			check(ModelUtils.part(m, "Turret") != null, id + ": has a Turret")
		m.free()


func test_prop_models() -> void:
	for p in PROPS:
		var m := _load("res://models/props/%s.glb" % p)
		if m == null:
			continue
		var b := ModelUtils.bounds(m)
		check(absf(b.position.y) < 0.1, "%s: stands on the ground (min y %.2f)" % [p, b.position.y])
		check(b.size.length() > 1.0, p + ": has visible size")
		m.free()
	var field := _load("res://models/props/oil_field.glb")
	if field:
		check(ModelUtils.part(field, "PumpArm") != null, "oil field has a moving PumpArm")
		field.free()


func test_team_color_is_applied() -> void:
	var m := _load("res://models/alliance/hunter_tank.glb")
	if m == null:
		return
	var red := Color(0.8, 0.1, 0.1)
	var n := ModelUtils.apply_team_color(m, red)
	check(n > 0, "recolored at least one surface")
	var recolored := 0
	var untouched := 0
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := mi as MeshInstance3D
		for i in mesh_instance.mesh.get_surface_count():
			var src := mesh_instance.mesh.surface_get_material(i)
			var over := mesh_instance.get_surface_override_material(i) as BaseMaterial3D
			if src.resource_name == ModelUtils.TEAM_MATERIAL:
				if over and over.albedo_color.is_equal_approx(red):
					recolored += 1
			elif over == null:
				untouched += 1
	check_eq(recolored, n, "every TeamColor surface got the color")
	check(untouched > 0, "other materials are left alone")
	m.free()
