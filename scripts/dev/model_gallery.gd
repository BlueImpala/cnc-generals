extends Node3D
## Developer gallery: lays out models with labels and team colors.
## Run: godot --path . res://scenes/dev/model_gallery.tscn -- <section>
## Sections: units (default), buildings, props, or a faction filter like units:alliance

const PROPS := ["oil_field", "rock_a", "rock_b", "tree_pine", "tree_broad", "ruined_building"]

var section := "units"
var faction_filter := ""


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var parts := a.split(":")
		section = parts[0]
		if parts.size() > 1:
			faction_filter = parts[1]
	_build_world()
	var rows: Array = []
	if section == "props":
		rows.append(PROPS.map(func(p): return {"name": p.capitalize(), "model": "res://models/props/%s.glb" % p, "color": Color.WHITE}))
	else:
		for fid in GameData.faction_ids():
			if faction_filter != "" and fid != faction_filter:
				continue
			var list: Array = GameData.units_of(fid) if section == "units" else GameData.buildings_of(fid)
			var color := GameData.color_of(fid)
			rows.append(list.map(func(e): return {"name": e["name"], "model": e["model"], "color": color}))
	_layout(rows)


func _build_world() -> void:
	var env := Environment.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.32, 0.45, 0.62)
	sky_mat.sky_horizon_color = Color(0.7, 0.68, 0.62)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.4
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 200.0
	add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(400, 400)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.3, 0.28, 0.21)
	plane.material = mat
	ground.mesh = plane
	add_child(ground)


func _layout(rows: Array) -> void:
	var gap := 2.5
	var z := 0.0
	var width := 0.0
	var depth_total := 0.0
	for row in rows:
		var x := 0.0
		var row_depth := 0.0
		var placed: Array[Node3D] = []
		for entry in row:
			var model := ModelUtils.load_model(entry["model"])
			if model == null:
				continue
			ModelUtils.apply_team_color(model, entry["color"])
			add_child(model)
			model.rotation.y = deg_to_rad(-30)
			var b := ModelUtils.bounds(model)
			var w := maxf(b.size.x, b.size.z) * 1.05
			model.position = Vector3(x + w / 2.0, 0, z)
			var label := Label3D.new()
			label.text = entry["name"]
			label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			label.font_size = 96
			label.pixel_size = 0.004 * clampf(w / 3.0, 1.0, 3.0)
			label.outline_size = 24
			label.position = Vector3(0, b.end.y + 0.6, 0)
			model.add_child(label)
			placed.append(model)
			x += w + gap
			row_depth = maxf(row_depth, w)
		for m in placed:
			m.position.x -= (x - gap) / 2.0
		width = maxf(width, x - gap)
		z += row_depth + gap * 2.0
		depth_total = z
	var cam := Camera3D.new()
	cam.fov = 40
	add_child(cam)
	var center := Vector3(0, 0, (depth_total - gap * 2.0) / 2.0 - 2.0)
	var dist := maxf(width * 0.8, depth_total * 1.4) + 3.0
	cam.position = center + Vector3(0, dist * 0.55, dist * 0.85)
	cam.look_at(center + Vector3(0, 1.0, 0))
	cam.current = true
