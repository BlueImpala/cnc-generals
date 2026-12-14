extends Node3D
## Developer gallery: lays out models with labels and team colors.
## Run: godot --path . res://scenes/dev/model_gallery.tscn -- <section>
## Sections: units (default), buildings, props, or a faction filter like units:alliance
## poses: every soldier in every animation clip (Module 17), frozen at a telling moment
## only=al_hunter_tank,al_hq   show only these entries (closer camera); zoom=0.7 moves the camera closer
## files=res://models/alliance/hunter_tank.glb,...   show these model files (e.g. prototypes not in the data)
## look       the game's lighting look (sky, sun, tonemapping, ambient occlusion) and a sandy ground
## yaw=-30    model turn in degrees; pitch=0.55 camera height factor

const POSES := [["idle", 0.5], ["walk", 0.0], ["walk", 0.25], ["run", 0.0], ["run", 0.166], ["aim", 0.0],
	["fire", 0.07], ["throw", 0.3], ["die_1", 2.0], ["die_2", 2.0], ["die_3", 2.0]]
const PROPS := ["oil_field", "rock_a", "rock_b", "tree_pine", "tree_broad", "tree_palm", "ruined_building"]

var section := "units"
var faction_filter := ""
var only: PackedStringArray = []
var zoom := 1.0
var files: PackedStringArray = []
var game_look := false
var yaw := -30.0
var pitch := 0.55


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("only="):
			only = a.trim_prefix("only=").split(",")
			continue
		if a.begins_with("zoom="):
			zoom = a.trim_prefix("zoom=").to_float()
			continue
		if a.begins_with("files="):
			files = a.trim_prefix("files=").split(",")
			continue
		if a.begins_with("yaw="):
			yaw = a.trim_prefix("yaw=").to_float()
			continue
		if a.begins_with("pitch="):
			pitch = a.trim_prefix("pitch=").to_float()
			continue
		if a == "look":
			game_look = true
			continue
		var parts := a.split(":")
		section = parts[0]
		if parts.size() > 1:
			faction_filter = parts[1]
	_build_world()
	var rows: Array = []
	if section == "poses":
		for fid in GameData.faction_ids():
			if faction_filter != "" and fid != faction_filter:
				continue
			for e in GameData.units_of(fid):
				if e["category"] != "infantry":
					continue
				rows.append(POSES.map(func(p): return {"name": "%s %s" % [e["name"], p[0]], "model": e["model"],
					"color": GameData.color_of(fid), "clip": p[0], "t": p[1], "w": 2.2}))
	elif not files.is_empty():
		rows.append(Array(files).map(func(f): return {"name": f.get_file().get_basename().capitalize(), "model": f,
			"color": GameData.color_of(f.get_base_dir().get_file()) if f.get_base_dir().get_file() in GameData.faction_ids() else Color.WHITE}))
	elif section == "props":
		rows.append(PROPS.map(func(p): return {"name": p.capitalize(), "model": "res://models/props/%s.glb" % p, "color": Color.WHITE}))
	else:
		for fid in GameData.faction_ids():
			if faction_filter != "" and fid != faction_filter:
				continue
			var list: Array = GameData.units_of(fid) if section == "units" else GameData.buildings_of(fid)
			var color := GameData.color_of(fid)
			if not only.is_empty():
				list = list.filter(func(e): return e["id"] in only)
			if not list.is_empty():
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
	if game_look:
		Graphics.setup_look(env, sun)
		env.ssao_enabled = true
		env.glow_enabled = true
		env.fog_enabled = false
		sun.directional_shadow_max_distance = 120.0
		# sand: a soft noise pattern over the desert ground colour
		var noise := FastNoiseLite.new()
		noise.frequency = 0.02
		var tex := NoiseTexture2D.new()
		tex.noise = noise
		tex.seamless = true
		tex.color_ramp = Gradient.new()
		tex.color_ramp.set_color(0, Color(0.42, 0.33, 0.22))
		tex.color_ramp.set_color(1, Color(0.62, 0.5, 0.36))
		mat.albedo_color = Color(1, 1, 1)
		mat.albedo_texture = tex
		mat.roughness = 0.95
		mat.uv1_scale = Vector3(30, 30, 1)
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC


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
			model.rotation.y = deg_to_rad(yaw)
			var b := ModelUtils.bounds(model)
			var w := maxf(b.size.x, b.size.z) * 1.05
			if entry.has("clip"):
				var ap := model.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
				ap.play(entry["clip"])
				ap.seek(minf(entry["t"], ap.get_animation(entry["clip"]).length), true)
				ap.pause()
				model.rotation.y = deg_to_rad(-60)
				w = entry["w"]
			model.position = Vector3(x + w / 2.0, 0, z)
			var label := Label3D.new()
			label.text = entry["name"]
			label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			label.font_size = 56 if entry.has("clip") else 96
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
	if section == "poses":
		dist = maxf(width * 0.62, depth_total * 1.2)
	dist *= zoom
	cam.position = center + Vector3(0, dist * pitch, dist * 0.85)
	cam.look_at(center + Vector3(0, 1.0, 0))
	cam.current = true
