extends TestCase
## Module 15: renderer and graphics settings. Goal: desktop runs Forward+ with a Compatibility fallback, the web
## build stays on Compatibility, and quality presets apply to the viewport, the sky and the sun.

const MAP_SCENE := "res://scenes/maps/desert_crossing.tscn"


func _restore(q: String) -> void:
	Graphics.set_quality(q, false)


func test_project_renderer_settings() -> void:
	check_eq(ProjectSettings.get_setting("rendering/renderer/rendering_method"), "forward_plus",
		"desktop builds use Forward+")
	check_eq(ProjectSettings.get_setting("rendering/renderer/rendering_method.web"), "gl_compatibility",
		"the web build uses Compatibility")
	check_eq(ProjectSettings.get_setting("rendering/renderer/rendering_method.mobile"), "gl_compatibility",
		"mobile uses Compatibility")
	check(ProjectSettings.get_setting("rendering/rendering_device/fallback_to_opengl3"),
		"desktop falls back to OpenGL when Vulkan is missing")


func test_presets_are_complete() -> void:
	var keys := (Graphics.OPTIONS["medium"] as Dictionary).keys()
	for q in Graphics.PRESETS:
		check(Graphics.OPTIONS.has(q), "preset %s has options" % q)
		check(Graphics.PRESET_NAMES.has(q), "preset %s has a name" % q)
		for k in keys:
			check(Graphics.OPTIONS[q].has(k), "preset %s sets %s" % [q, k])
	# presets get more expensive from low to ultra
	var atlas := 0
	var fx := 0.0
	for q in Graphics.PRESETS:
		check(Graphics.OPTIONS[q]["shadow_atlas"] >= atlas, "%s shadow map is not smaller than the preset below" % q)
		check(Graphics.OPTIONS[q]["effects"] >= fx, "%s effects are not fewer than the preset below" % q)
		atlas = Graphics.OPTIONS[q]["shadow_atlas"]
		fx = Graphics.OPTIONS[q]["effects"]
	# the web/fallback default (Medium) costs the same as version 1: shadows, 2x MSAA, glow, no SSAO
	var m: Dictionary = Graphics.OPTIONS["medium"]
	check(m["shadows"] and m["msaa"] == 2 and m["glow"] and not m["ssao"] and not m["ssil"],
		"Medium matches the version 1 cost")


func test_default_quality_follows_renderer() -> void:
	var saved := Graphics.renderer
	Graphics.renderer = "forward_plus"
	check_eq(Graphics.default_quality(), "high", "Forward+ starts on High")
	check(Graphics.is_forward_plus(), "forward_plus counts as Forward+")
	Graphics.renderer = "gl_compatibility"
	check_eq(Graphics.default_quality(), "medium", "Compatibility starts on Medium")
	check(not Graphics.is_forward_plus(), "Compatibility is not Forward+")
	check(Graphics.renderer_name().begins_with("Compatibility"), "readable renderer name")
	Graphics.renderer = saved


func test_presets_apply_to_viewport_and_world() -> void:
	var before := Graphics.quality
	var map := (load(MAP_SCENE) as PackedScene).instantiate() as GameMap
	tree.root.add_child(map)
	var env := (map.get_node("WorldEnvironment") as WorldEnvironment).environment
	var sun := map.get_node("Sun") as DirectionalLight3D
	check(env.sky != null, "the map has a sky")
	check(env.adjustment_enabled, "color grading is on")
	var vp := tree.root
	var renderer := Graphics.renderer
	for q in Graphics.PRESETS:
		Graphics.set_quality(q, false)
		var o: Dictionary = Graphics.OPTIONS[q]
		check_eq(Graphics.quality, q, "preset %s is current" % q)
		check_eq(vp.msaa_3d, Graphics._msaa(o["msaa"]), "%s sets MSAA" % q)
		check_eq(vp.screen_space_aa == Viewport.SCREEN_SPACE_AA_FXAA, o["fxaa"], "%s sets FXAA" % q)
		check_eq(env.glow_enabled, o["glow"], "%s sets glow" % q)
		check_eq(sun.shadow_enabled, o["shadows"], "%s sets sun shadows" % q)
		check_eq(sun.directional_shadow_max_distance, o["shadow_distance"], "%s sets shadow distance" % q)
		check_eq(Graphics.effects_scale, o["effects"], "%s sets the effects amount" % q)
		# SSAO only where the renderer has it
		check_eq(env.ssao_enabled, o["ssao"] and Graphics.is_forward_plus(), "%s sets SSAO for %s" % [q, renderer])
	# Compatibility never turns on Forward+-only effects
	Graphics.renderer = "gl_compatibility"
	Graphics.set_quality("ultra", false)
	check(not env.ssao_enabled and not env.ssil_enabled, "no SSAO/SSIL on Compatibility, even on Ultra")
	Graphics.renderer = renderer
	_restore(before)
	map.queue_free()
	await wait_frames(2)


func test_effects_follow_preset() -> void:
	var before := Graphics.quality
	var fx := Effects.new()
	tree.root.add_child(fx)
	Graphics.set_quality("low", false)
	var low := fx._particles("smoke", 20, 1.0, Color.WHITE, Color.WHITE, 1.0, 1.0, 1.0)
	Graphics.set_quality("ultra", false)
	var ultra := fx._particles("smoke", 20, 1.0, Color.WHITE, Color.WHITE, 1.0, 1.0, 1.0)
	check_eq(low.amount, 10, "Low halves particle counts")
	check_eq(ultra.amount, 26, "Ultra raises particle counts")
	low.free()
	ultra.free()
	fx.queue_free()
	_restore(before)
	await wait_frames(1)


func test_quality_row_follows_changes() -> void:
	var before := Graphics.quality
	var file := ConfigFile.new()
	var had_file := file.load(Graphics.SETTINGS_PATH) == OK
	var row := Graphics.make_quality_row()
	tree.root.add_child(row)
	var pick := row.get_node("QualityPick") as OptionButton
	check_eq(pick.item_count, Graphics.PRESETS.size(), "one entry per preset")
	Graphics.set_quality("low", false)
	check_eq(pick.selected, 0, "the picker follows preset changes")
	pick.select(3)
	pick.item_selected.emit(3)   # what a click does; this saves, so restore the file afterwards
	check_eq(Graphics.quality, "ultra", "picking an entry changes the preset")
	row.queue_free()
	await wait_frames(1)
	Graphics.set_quality("high", false)   # the picker is gone: no errors from the old connection
	_restore(before)
	# the click saved a preset: put the settings file back the way it was
	if had_file:
		file.save(Graphics.SETTINGS_PATH)
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Graphics.SETTINGS_PATH))
