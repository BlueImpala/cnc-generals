extends TestCase
## Module 23: effects overhaul. Layered explosions (fireball, shockwave, dust ring, debris, light), lit muzzle
## flashes within a light budget, glowing tracers, heat haze on desktop only; presentation only.

const MAP_SCENE := "res://scenes/maps/desert_crossing.tscn"
const DT := 1.0 / 30.0


func _kinds(fx: Effects) -> Dictionary:
	var out := {"particles": 0, "debris": 0, "ring": 0, "light": 0, "haze": 0}
	for n in fx.get_children():
		if n is CPUParticles3D:
			out["particles"] += 1
			if (n as CPUParticles3D).mesh == Effects._debris_mesh():
				out["debris"] += 1
		elif n is OmniLight3D:
			out["light"] += 1
		elif n is MeshInstance3D and (n as MeshInstance3D).mesh.get_class() == "PlaneMesh":   # not QuadMesh
			out["ring"] += 1
		elif n is MeshInstance3D and (n as MeshInstance3D).material_override is ShaderMaterial:
			out["haze"] += 1
	return out


func _with_renderer(renderer: String, quality: String) -> Array:
	var before := [Graphics.renderer, Graphics.quality]
	Graphics.renderer = renderer
	Graphics.set_quality(quality, false)
	return before


func _restore(before: Array) -> void:
	Graphics.renderer = before[0]
	Graphics.set_quality(before[1], false)


func test_explosion_has_all_layers() -> void:
	var fx := Effects.new()
	tree.root.add_child(fx)
	fx.explosion(Vector3(0, 0, 0), 1.5)
	var k := _kinds(fx)
	check(k["particles"] >= 6, "fire, core, smoke, embers, dust ring and debris (%d emitters)" % k["particles"])
	check_eq(k["debris"], 1, "debris chunks are thrown")
	check_eq(k["ring"], 1, "a shockwave ring runs over the ground")
	check(k["light"] >= 1, "the blast lights up its surroundings")
	await tree.create_timer(0.8).timeout
	check_eq(_kinds(fx)["ring"], 0, "the shockwave is gone after half a second")
	fx.queue_free()
	await wait_frames(1)


func test_effect_lights_stay_within_budget() -> void:
	var before := _with_renderer("gl_compatibility", "ultra")
	var fx := Effects.new()
	tree.root.add_child(fx)
	for i in 50:
		fx.muzzle_flash(Vector3(i, 1, 0), 1.0)
		fx.explosion(Vector3(i, 0, 5), 1.0)
	check_eq(fx.lights_alive, 6, "the web/Compatibility renderer keeps at most 6 effect lights")
	check_eq(_kinds(fx)["light"], 6, "no more light nodes than the budget")
	await tree.create_timer(0.8).timeout
	check_eq(fx.lights_alive, 0, "lights go out and free their slots")
	Graphics.renderer = "forward_plus"
	Graphics.set_quality("ultra", false)
	for i in 50:
		fx.muzzle_flash(Vector3(i, 1, 0), 1.0)
	check_eq(fx.lights_alive, 16, "desktop Ultra allows 16")
	fx.queue_free()
	_restore(before)
	await wait_frames(1)


func test_heat_haze_on_desktop_only() -> void:
	var fx := Effects.new()
	tree.root.add_child(fx)
	var before := _with_renderer("gl_compatibility", "ultra")
	fx.explosion(Vector3.ZERO, 1.5)
	check_eq(fx.hazes, 0, "no heat haze on Compatibility (web), even on Ultra")
	Graphics.renderer = "forward_plus"
	Graphics.set_quality("medium", false)
	fx.explosion(Vector3.ZERO, 1.5)
	check_eq(fx.hazes, 0, "no heat haze on Medium")
	Graphics.set_quality("high", false)
	fx.explosion(Vector3.ZERO, 1.5)
	check_eq(fx.hazes, 1, "heat haze over a big blast on desktop High")
	fx.explosion(Vector3.ZERO, 0.3)
	check_eq(fx.hazes, 1, "small blasts make no haze")
	fx.queue_free()
	_restore(before)
	await wait_frames(1)


func test_tracers_glow() -> void:
	var map := (load(MAP_SCENE) as PackedScene).instantiate() as GameMap
	tree.root.add_child(map)
	while not map.is_navigation_ready:
		await tree.process_frame
	var session := GameSession.new()
	session.set_physics_process(false)
	tree.root.add_child(session)
	var me := Player.new(0, "Me", "alliance", 0, true)
	var enemy := Player.new(1, "Enemy", "federation", 1)
	var players: Array[Player] = [me, enemy]
	session.setup(map, players)
	check(session.effects.dust_color.is_equal_approx(map.dust_color()), "explosion dust takes the map's colour")
	var marine := session.spawn_unit("al_marine", me, map.ground(Vector2(-70, 62)))
	var tank := session.spawn_unit("al_hunter_tank", me, map.ground(Vector2(-70, 58)))
	var target := session.spawn_unit("fd_heavy_tank", enemy, map.ground(Vector2(-60, 62)))
	for u in [marine, tank]:
		u.give_order(Order.make(Order.Type.ATTACK, Vector3.ZERO, target))
	var kinds := {}
	for i in 150:
		session.step(DT)
		for p in session.projectiles:
			if kinds.has(p.kind):
				continue
			var glow := p.get_children().filter(func(c): return c is MeshInstance3D and c.material_override is ShaderMaterial)
			kinds[p.kind] = glow.size()
	check(kinds.get("bullet", 0) >= 1, "bullets fly as glowing tracers")
	check(kinds.get("shell", 0) >= 2, "shells glow and leave a streak")
	session.queue_free()
	map.queue_free()
	await wait_frames(2)
