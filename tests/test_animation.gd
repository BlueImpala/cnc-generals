extends TestCase
## Module 17: animated infantry. Every soldier shares one skeleton and one set of clips; the clip follows the
## unit's state, and animation is presentation only (the simulation plays the same without it).

const MAP_SCENE := "res://scenes/maps/desert_crossing.tscn"
const DT := 1.0 / 30.0
const BONES := ["Root", "Hips", "Spine", "Head", "Weapon", "ArmL", "ArmR", "ThighL", "ShinL", "ThighR", "ShinR"]

var map: GameMap
var session: GameSession
var me: Player
var enemy: Player


func _setup() -> void:
	map = (load(MAP_SCENE) as PackedScene).instantiate() as GameMap
	tree.root.add_child(map)
	while not map.is_navigation_ready:
		await tree.process_frame
	await tree.physics_frame
	_new_session()


func _new_session() -> void:
	session = GameSession.new()
	session.set_physics_process(false)
	tree.root.add_child(session)
	me = Player.new(0, "Me", "alliance", 0, true)
	enemy = Player.new(1, "Enemy", "federation", 1)
	var players: Array[Player] = [me, enemy]
	session.setup(map, players)


func _teardown() -> void:
	session.queue_free()
	map.queue_free()
	await wait_frames(2)


func _at(x: float, z := 62.0) -> Vector3:
	return map.ground(Vector2(x, z))


func _step(seconds: float) -> void:
	for i in int(ceil(seconds / DT)):
		session.step(DT)


func _infantry_ids() -> Array:
	return GameData.units.keys().filter(func(id): return GameData.units[id]["category"] == "infantry")


func test_every_soldier_shares_the_rig_and_clips() -> void:
	var ids := _infantry_ids()
	check(ids.size() >= 7, "all three factions have soldiers (%d)" % ids.size())
	for id in ids:
		var m := ModelUtils.load_model(GameData.units[id]["model"])
		var skel := m.find_children("*", "Skeleton3D", true, false)
		check(skel.size() == 1, id + ": has one skeleton")
		if skel.size() == 1:
			var s := skel[0] as Skeleton3D
			var names := []
			for i in s.get_bone_count():
				names.append(s.get_bone_name(i))
			names.sort()
			var want := BONES.duplicate()
			want.sort()
			check_eq(names, want, id + ": the shared bone set")
			var body := ModelUtils.part(m, "Body") as MeshInstance3D
			check(body != null and body.skin != null, id + ": Body is one skinned mesh")
		var players := m.find_children("*", "AnimationPlayer", true, false)
		check(players.size() == 1, id + ": has an AnimationPlayer")
		if players.size() == 1:
			var ap := players[0] as AnimationPlayer
			for c in InfantryAnimator.CLIPS:
				check(ap.has_animation(c), "%s: has the '%s' clip" % [id, c])
		# shots come from a fixed point, not from an animated bone
		var muzzle := ModelUtils.part(m, "Muzzle")
		check(muzzle != null and muzzle.get_parent() == m, id + ": Muzzle is fixed to the model root")
		m.free()


func test_vehicles_have_no_animator() -> void:
	await _setup()
	var tank := session.spawn_unit("al_hunter_tank", me, _at(-70))
	var marine := session.spawn_unit("al_marine", me, _at(-65))
	check(tank.animator == null, "vehicles are not animated by the soldier animator")
	check(marine.animator != null, "soldiers get an animator")
	await _teardown()


func test_clip_follows_the_unit_state() -> void:
	await _setup()
	var marine := session.spawn_unit("al_marine", me, _at(-75))
	var a := marine.animator
	_step(0.2)
	check_eq(a.clip, "idle", "a soldier standing still idles")

	marine.give_order(Order.make(Order.Type.MOVE, _at(-50)))
	_step(1.0)
	check_eq(a.clip, "run", "a soldier on the move at full speed runs")
	check(absf(a.anim.speed_scale - marine.velocity.length() / InfantryAnimator.RUN_SPEED) < 0.05,
		"the run plays at the speed the soldier moves (scale %.2f)" % a.anim.speed_scale)
	marine.velocity = marine.velocity.normalized() * 1.5
	a.update(marine)
	check_eq(a.clip, "walk", "a slow soldier walks")
	_step(6.0)
	check_eq(a.clip, "idle", "and idles again after arriving")

	var dummy := session.spawn_unit("fd_conscript", enemy, _at(-40))
	dummy.max_health = 1e6
	dummy.health = 1e6
	marine.give_order(Order.make(Order.Type.ATTACK, dummy.global_position, dummy))
	var shots := 0
	var saw_aim := false
	var saw_fire := false
	for i in 300:
		session.step(DT)
		a.anim.advance(DT)        # no frames are drawn in this loop, so move the clips on by hand
		saw_aim = saw_aim or a.clip == "aim"
		saw_fire = saw_fire or a.clip == "fire"
		shots = marine.weapons[0].shots_fired
		if saw_aim and saw_fire:
			break
	check(shots > 0, "the marine fired (%d shots)" % shots)
	check(saw_fire, "each shot kicks with the fire clip")
	check(saw_aim, "between shots the marine aims")

	marine.take_damage(1e6)
	_step(0.1)
	check(a.clip.begins_with("die_"), "a dead soldier plays a death clip (%s)" % a.clip)
	check_eq(a.clip, InfantryAnimator.death_clip(marine), "the death clip is picked from the unit id")
	await _teardown()


func test_three_different_deaths() -> void:
	await _setup()
	var clips := {}
	for i in 6:
		var u := session.spawn_unit("fd_conscript", enemy, _at(-75 + i * 2.0))
		clips[InfantryAnimator.death_clip(u)] = true
	check_eq(clips.size(), 3, "soldiers fall in three different ways")
	await _teardown()


func test_throw_weapons_play_the_throw_clip() -> void:
	await _setup()
	var marine := session.spawn_unit("al_marine", me, _at(-75))
	var w := Weapon.new("al_rifle")
	w.def = w.def.duplicate()
	w.def["animation"] = "throw"
	marine.on_fired(w)
	check_eq(marine.animator.clip, "throw", "a weapon with \"animation\": \"throw\" plays the throw clip")
	await _teardown()


## The same fight with and without animation ends in exactly the same state.
func test_animation_is_presentation_only() -> void:
	await _setup()
	var results := []
	for animated in [true, false]:
		if not animated:
			session.queue_free()
			await wait_frames(1)
			_new_session()
		var squad := []
		for i in 4:
			squad.append(session.spawn_unit("al_marine", me, _at(-75, 58 + i * 2.0)))
			squad.append(session.spawn_unit("fd_conscript", enemy, _at(-52, 58 + i * 2.0)))
		if not animated:
			for u in squad:
				u.animator = null
		for u in squad:
			u.give_order(Order.make(Order.Type.ATTACK_MOVE, _at(-63, 62)))
		for i in 450:
			session.step(DT)
			if i % 10 == 0:
				await tree.process_frame     # let the animation players run too
		var out := []
		for u in squad:
			if is_instance_valid(u):
				out.append([u.entity_id, snappedf(u.health, 0.001), u.global_position.snapped(Vector3.ONE * 0.001), u.state])
			else:
				out.append("gone")
		results.append(out)
		print("    fight result: %s" % str(out).left(160))
	check_eq(str(results[0]), str(results[1]), "the fight plays the same with and without animation")
	await _teardown()


## 100 animated soldiers: animation must stay cheap (headless, so this measures the CPU side).
func test_hundred_soldiers_stay_smooth() -> void:
	await _setup()
	var units := []
	for i in 100:
		var u := session.spawn_unit("al_marine" if i % 2 else "fd_conscript", me if i % 2 else enemy,
			_at(-78 + (i % 10) * 2.6, 50 + (i / 10) * 2.6))
		units.append(u)
	for i in range(0, 100, 2):
		units[i].give_order(Order.make(Order.Type.MOVE, _at(-60 + (i % 10), 70)))
	_step(0.5)
	await wait_frames(3)
	var t0 := Time.get_ticks_usec()
	var frames := 60
	for f in frames:
		session.step(DT)
		for u in units:
			u.animator.anim.advance(DT)
	var per_frame := float(Time.get_ticks_usec() - t0) / frames / 1000.0
	print("    100 soldiers: %.2f ms per step + animation" % per_frame)
	var t1 := Time.get_ticks_usec()
	for f in frames:
		for u in units:
			u.animator.anim.advance(DT)
	var anim_only := float(Time.get_ticks_usec() - t1) / frames / 1000.0
	print("    animation alone: %.2f ms per frame" % anim_only)
	check(anim_only < 4.0, "animating 100 soldiers takes under 4 ms a frame (%.2f ms)" % anim_only)
	await _teardown()
