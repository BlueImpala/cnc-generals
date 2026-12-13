extends Node
## Autoload "Graphics": quality presets and the lighting look, for every renderer.
##
## Desktop builds run on Forward+ (Vulkan) and fall back to Compatibility (OpenGL) where Vulkan is missing;
## the web build always uses Compatibility. Each preset sets viewport, shadow, ambient-occlusion and effect
## options; options a renderer doesn't have are skipped. The chosen preset is saved in user://settings.cfg,
## and `-- quality=low|medium|high|ultra` on the command line overrides it for one run (not saved).
## Presentation only: nothing here may change game state.

signal changed

const PRESETS := ["low", "medium", "high", "ultra"]
const PRESET_NAMES := {"low": "Low", "medium": "Medium", "high": "High", "ultra": "Ultra"}
const SETTINGS_PATH := "user://settings.cfg"

## Per-preset options. Keys:
## shadows (sun shadows on/off), shadow_atlas (directional shadow map size), shadow_splits (2 or 4),
## shadow_distance (m), soft_shadows (RenderingServer soft shadow filter quality 0-5), msaa (0/2/4/8),
## fxaa, ssao, ssil (Forward+ only), glow, effects (particle amount multiplier), terrain_detail (second texture
## scale, rock side projection and crater relief in the terrain shader), lod (mesh LOD threshold, px),
## haze (heat haze over explosions and fires; Forward+ only), lights (most short-lived effect lights at once).
const OPTIONS := {
	"low": {"shadows": true, "shadow_atlas": 2048, "shadow_splits": 2, "shadow_distance": 110.0, "soft_shadows": 1,
		"msaa": 0, "fxaa": true, "ssao": false, "ssil": false, "glow": false, "effects": 0.5, "terrain_detail": false, "lod": 4.0, "haze": false, "lights": 4},
	"medium": {"shadows": true, "shadow_atlas": 4096, "shadow_splits": 4, "shadow_distance": 160.0, "soft_shadows": 2,
		"msaa": 2, "fxaa": false, "ssao": false, "ssil": false, "glow": true, "effects": 1.0, "terrain_detail": true, "lod": 1.0, "haze": false, "lights": 8},
	"high": {"shadows": true, "shadow_atlas": 4096, "shadow_splits": 4, "shadow_distance": 180.0, "soft_shadows": 3,
		"msaa": 2, "fxaa": false, "ssao": true, "ssil": false, "glow": true, "effects": 1.0, "terrain_detail": true, "lod": 1.0, "haze": true, "lights": 12},
	"ultra": {"shadows": true, "shadow_atlas": 8192, "shadow_splits": 4, "shadow_distance": 220.0, "soft_shadows": 4,
		"msaa": 4, "fxaa": false, "ssao": true, "ssil": true, "glow": true, "effects": 1.3, "terrain_detail": true, "lod": 1.0, "haze": true, "lights": 16},
}

var quality := "medium"
## "forward_plus", "mobile" or "gl_compatibility" — what is actually running (after any fallback).
var renderer := ""
## Multiplier for particle counts (Effects uses it).
var effects_scale := 1.0
## Single options the player changed from the preset (Module 24 settings): option -> value. Choosing a
## preset clears them.
var overrides := {}

var _env: Environment
var _sun: DirectionalLight3D


func _ready() -> void:
	renderer = RenderingServer.get_current_rendering_method()
	quality = default_quality()
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		var saved := String(cfg.get_value("graphics", "quality", ""))
		if saved in PRESETS:
			quality = saved
		var o: Variant = cfg.get_value("graphics", "overrides", {})
		if o is Dictionary:
			for k in o:
				if OPTIONS["low"].has(k):
					overrides[k] = o[k]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("quality="):
			var q := a.get_slice("=", 1)
			if q in PRESETS:
				quality = q
	_apply()


## The preset a fresh install starts on: High on Forward+, Medium on Compatibility (web and fallback).
## Heat haze needs the screen texture, which only Forward+ (desktop) gives cheaply; never on the web.
func haze_enabled() -> bool:
	return bool(options().get("haze", false)) and is_forward_plus()


## Most short-lived effect lights (muzzle flashes, explosions) alive at once; fewer on Compatibility/web.
func max_effect_lights() -> int:
	var n: int = options().get("lights", 8)
	return n if is_forward_plus() else mini(n, 6)


func default_quality() -> String:
	return "high" if is_forward_plus() else "medium"


## Forward+ only: the Mobile renderer (unused here) has no SSAO/SSIL.
func is_forward_plus() -> bool:
	return renderer == "forward_plus"


func is_web() -> bool:
	return OS.has_feature("web")


## Readable renderer name for menus and the debug overlay.
func renderer_name() -> String:
	match renderer:
		"forward_plus": return "Forward+ (Vulkan)"
		"mobile": return "Mobile (Vulkan)"
		"gl_compatibility": return "Compatibility (WebGL 2)" if is_web() else "Compatibility (OpenGL)"
	return renderer


func options() -> Dictionary:
	if overrides.is_empty():
		return OPTIONS[quality]
	return OPTIONS[quality].merged(overrides, true)


## Change one option on top of the preset (saved unless `save` is false).
func set_option(key: String, value: Variant, save := true) -> void:
	if not OPTIONS["low"].has(key):
		push_error("Graphics: unknown option '%s'" % key)
		return
	if OPTIONS[quality][key] == value:
		overrides.erase(key)
	else:
		overrides[key] = value
	if save:
		_save()
	_apply()


func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("graphics", "quality", quality)
	cfg.set_value("graphics", "overrides", overrides)
	cfg.save(SETTINGS_PATH)


## Change the preset; saved unless `save` is false.
func set_quality(q: String, save := true) -> void:
	if not q in PRESETS:
		push_error("Graphics: unknown quality '%s'" % q)
		return
	quality = q
	overrides.clear()
	if save:
		_save()
	_apply()


## Called by a map once it has made its sky and sun: applies the look and the preset to them and keeps
## them up to date when the preset changes.
## `look` (from the map definition) can change the sky, fog and sun colors: see data/maps/frozen_valley.json.
func register_world(env: Environment, sun: DirectionalLight3D, look := {}) -> void:
	_env = env
	_sun = sun
	setup_look(env, sun)
	apply_map_look(env, sun, look)
	_apply_world()


## The lighting look (sky, sun, tonemapping, color grading), tuned per renderer. Tools such as the model
## gallery can call it on their own environment and sun.
func setup_look(env: Environment, sun: DirectionalLight3D) -> void:
	var fplus := is_forward_plus()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.25, 0.42, 0.68)
	sky_mat.sky_horizon_color = Color(0.74, 0.7, 0.62)
	sky_mat.sky_curve = 0.12
	sky_mat.ground_horizon_color = Color(0.74, 0.7, 0.62)
	sky_mat.ground_bottom_color = Color(0.36, 0.3, 0.23)
	sky_mat.sun_angle_max = 20.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.ambient_light_energy = 0.42 if fplus else 0.38
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	# Filmic on Forward+ and AgX on Compatibility (which tonemaps in a different space) give the closest
	# look on both. Not ACES: it washes out the bright unshaded markers (health bars, selection rings,
	# the placement ghost).
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC if fplus else Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 0.95 if fplus else 1.05
	env.tonemap_white = 6.0
	env.glow_intensity = 0.3
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.1
	env.fog_enabled = true
	env.fog_light_color = Color(0.8, 0.72, 0.6)
	env.fog_density = 0.0012
	env.fog_sky_affect = 0.0
	env.fog_aerial_perspective = 0.25
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = 1.14 if fplus else 1.08
	env.adjustment_saturation = 1.05 if fplus else 1.0
	# ambient occlusion and indirect light (Forward+ only; switched on per preset)
	env.ssao_radius = 1.6
	env.ssao_intensity = 2.2
	env.ssao_power = 1.6
	env.ssao_detail = 0.5
	env.ssao_light_affect = 0.15
	env.ssil_radius = 6.0
	env.ssil_intensity = 0.8
	sun.light_color = Color(1.0, 0.93, 0.8)
	sun.light_energy = 1.55 if fplus else 1.45
	sun.rotation_degrees = Vector3(-46, -38, 0)
	sun.shadow_enabled = true
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	sun.shadow_blur = 1.0
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_fade_start = 0.85


## A map's own sky, fog and sun colors on top of the standard look. Energies are multipliers.
static func apply_map_look(env: Environment, sun: DirectionalLight3D, look: Dictionary) -> void:
	var col := func(key: String) -> Variant:
		var a: Array = look.get(key, [])
		return Color(a[0], a[1], a[2]) if a.size() >= 3 else null
	var sky_mat := env.sky.sky_material as ProceduralSkyMaterial
	if col.call("sky_top") != null:
		sky_mat.sky_top_color = col.call("sky_top")
	if col.call("sky_horizon") != null:
		sky_mat.sky_horizon_color = col.call("sky_horizon")
		sky_mat.ground_horizon_color = col.call("sky_horizon")
	if col.call("ground_bottom") != null:
		sky_mat.ground_bottom_color = col.call("ground_bottom")
	if col.call("fog_color") != null:
		env.fog_light_color = col.call("fog_color")
	if col.call("sun_color") != null:
		sun.light_color = col.call("sun_color")
	env.fog_density = look.get("fog_density", env.fog_density)
	sun.light_energy *= float(look.get("sun_energy", 1.0))
	env.ambient_light_energy *= float(look.get("ambient_energy", 1.0))


func _apply() -> void:
	var o := options()
	effects_scale = o["effects"]
	var vp := get_tree().root if is_inside_tree() else null
	if vp:
		vp.msaa_3d = _msaa(o["msaa"])
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if o["fxaa"] and is_forward_plus() else Viewport.SCREEN_SPACE_AA_DISABLED   # Compatibility has no FXAA
		vp.mesh_lod_threshold = o["lod"]
	RenderingServer.global_shader_parameter_set("terrain_detail", o["terrain_detail"])
	RenderingServer.directional_shadow_atlas_set_size(o["shadow_atlas"], true)
	RenderingServer.directional_soft_shadow_filter_set_quality(o["soft_shadows"])
	RenderingServer.positional_soft_shadow_filter_set_quality(o["soft_shadows"])
	if is_forward_plus():
		var ssao_q := RenderingServer.ENV_SSAO_QUALITY_HIGH if quality == "ultra" else RenderingServer.ENV_SSAO_QUALITY_MEDIUM
		RenderingServer.environment_set_ssao_quality(ssao_q, quality != "ultra", 0.5, 2, 50.0, 300.0)
		RenderingServer.environment_set_ssil_quality(RenderingServer.ENV_SSIL_QUALITY_MEDIUM, true, 0.5, 4, 50.0, 300.0)
	_apply_world()
	changed.emit()


func _apply_world() -> void:
	var o := options()
	if is_instance_valid(_env):
		_env.glow_enabled = o["glow"]
		_env.ssao_enabled = o["ssao"] and is_forward_plus()
		_env.ssil_enabled = o["ssil"] and is_forward_plus()
	if is_instance_valid(_sun):
		_sun.shadow_enabled = o["shadows"]
		_sun.directional_shadow_max_distance = o["shadow_distance"]
		_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if o["shadow_splits"] == 4 \
			else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS


static func _msaa(samples: int) -> Viewport.MSAA:
	match samples:
		2: return Viewport.MSAA_2X
		4: return Viewport.MSAA_4X
		8: return Viewport.MSAA_8X
	return Viewport.MSAA_DISABLED


## A "Graphics: [preset]" row for menus. Changing it applies and saves the preset at once.
func make_quality_row(label_width := 170.0) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "GraphicsRow"
	var l := Label.new()
	l.text = "Graphics"
	l.custom_minimum_size = Vector2(label_width, 0)
	row.add_child(l)
	var o := OptionButton.new()
	o.name = "QualityPick"
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for q in PRESETS:
		o.add_item(PRESET_NAMES[q])
	o.select(PRESETS.find(quality))
	o.tooltip_text = "Renderer: %s" % renderer_name()
	o.item_selected.connect(func(i: int): set_quality(PRESETS[i]))
	var sync := func(): o.select(PRESETS.find(quality))
	changed.connect(sync)
	o.tree_exiting.connect(func(): changed.disconnect(sync))
	row.add_child(o)
	return row
