extends TestCase
## Module 18: vehicle and building animation. Every unit and building has a moving part; wheels and treads
## follow the ground covered; doors open for new units; scaffolding stands around construction sites; damage
## shows in three stages; and all of it is presentation only.

const MAP_SCENE := "res://scenes/maps/desert_crossing.tscn"
const DT := 1.0 / 30.0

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


func test_every_unit_and_building_has_a_moving_part() -> void:
	await _setup()
	var x := -78.0
	for id in GameData.units:
		var u := session.spawn_unit(id, me, _at(x, 40))
		x += 0.5
		var moving := u.animator != null or u.turret != null or u.rotor != null \
			or (u.parts != null and (u.parts.has("Wheel") or not u.parts.treads.is_empty()))
		check(moving, id + ": has a moving part")
		if not u.is_infantry() and not u.is_flying():
			check(u.motion != null, id + ": ground vehicles get suspension, exhaust and dust")
		session.remove_quietly(u)
	for id in GameData.buildings:
		var m := ModelUtils.load_model(GameData.buildings[id]["model"])
		var p := PartAnimator.for_model(m)
		var moving := p != null or ModelUtils.part(m, "Radar") != null or ModelUtils.part(m, "Turret") != null
		check(moving, id + ": has a moving part")
		m.free()
	await _teardown()


func test_wheels_and_treads_follow_the_ground_covered() -> void:
	await _setup()
	var truck := session.spawn_unit("al_oil_truck", me, _at(-75))
	var tank := session.spawn_unit("fd_heavy_tank", enemy, _at(-75, 70))
	var wheel := ModelUtils.part(truck.model, "Wheel0L")
	var rest := wheel.transform.basis
	check(not tank.parts.treads.is_empty(), "the tank's tracks have the tread material")
	truck.give_order(Order.make(Order.Type.MOVE, _at(-55)))
	tank.give_order(Order.make(Order.Type.MOVE, _at(-55, 70)))
	_step(3.0)
	check(not wheel.transform.basis.is_equal_approx(rest), "the truck's wheels turned")
	check(truck.parts.rolled_l > 3.0, "the wheels rolled forwards with the truck (%.1f m)" % truck.parts.rolled_l)
	check(tank.parts.rolled_r > 3.0, "the treads scrolled with the tank (%.1f m)" % tank.parts.rolled_r)
	var offset: float = tank.parts.treads[0].get_shader_parameter("offset_r")
	check(absf(offset - tank.parts.rolled_r) < 0.01, "the tread pattern moved")
	await _teardown()


func test_suspension_and_recoil() -> void:
	await _setup()
	var tank := session.spawn_unit("al_hunter_tank", me, _at(-75))
	tank.give_order(Order.make(Order.Type.MOVE, _at(-40)))
	var lowest := 0.0
	for i in 20:
		session.step(DT)
		lowest = minf(lowest, tank.motion.pitch)
	check(lowest < -0.005, "the nose lifts when the tank speeds up (pitch %.3f)" % lowest)
	tank.give_order(Order.make(Order.Type.STOP))
	_step(3.0)
	var dummy := session.spawn_unit("fd_heavy_tank", enemy, _at(tank.global_position.x + 14, tank.global_position.z))
	dummy.max_health = 1e6
	dummy.health = 1e6
	tank.give_order(Order.make(Order.Type.ATTACK, dummy.global_position, dummy))
	var kicked := false
	var muzzle_moved := false
	for i in 240:
		session.step(DT)
		if tank.motion.recoil > 0.05:
			kicked = true
			session.step(DT)      # the turret is drawn slid back from the next step
			# the turret slid back, but shots still leave from the simulation's muzzle point
			var shown := tank.muzzle.global_position
			muzzle_moved = muzzle_moved or shown.distance_to(tank.muzzle_position()) > 0.05
			break
	check(kicked, "the gun recoils when it fires")
	check(muzzle_moved, "the drawn muzzle moves with the recoil while shots use the fixed point")
	await _teardown()


func test_doors_open_for_new_units() -> void:
	await _setup()
	var barracks := session.spawn_building("al_barracks", me, _at(-70))
	check(barracks.parts != null and barracks.parts.has("Door"), "the barracks has a door")
	_step(0.5)
	check_eq(barracks.parts.door, 0.0, "the door is shut while nothing is being trained")
	me.money = 5000
	barracks.enqueue("al_marine")
	var opened := 0.0
	for i in 600:
		session.step(DT)
		opened = maxf(opened, barracks.parts.door)
		if session.units_of(me).size() > 0 and opened > 0.5:
			break
	check(opened > 0.5, "the door rolled up as the marine came out (%.2f)" % opened)
	_step(4.0)
	check_eq(barracks.parts.door, 0.0, "and closed again")
	await _teardown()


func test_scaffolding_while_building() -> void:
	await _setup()
	var site := session.spawn_building("al_power_plant", me, _at(-70), 0.0, false)
	site.start_construction()
	check(site.scaffold != null and site.scaffold.is_inside_tree(), "a construction site stands in scaffolding")
	site.add_build_progress(1.0)
	check(site.is_complete, "the building finished")
	check(site.scaffold == null, "the scaffolding comes down when it is done")
	await _teardown()


func test_three_damage_stages() -> void:
	await _setup()
	var hq := session.spawn_building("al_hq", me, _at(-70))
	var body := ModelUtils.part(hq.model, "Body") as MeshInstance3D
	_step(0.1)
	check_eq(hq.damage.stage, 0, "a healthy building looks clean")
	check(body.material_overlay == null, "no soot on a healthy building")
	hq.take_damage(hq.max_health * 0.45)
	_step(0.1)
	check_eq(hq.damage.stage, 1, "under 2/3 health: damaged")
	check(body.material_overlay != null, "soot shows on the damaged building")
	var smoke := hq.model.find_children("*DamageSmoke*", "", true, false).size()
	check(smoke == 1, "one smoke column (%d)" % smoke)
	hq.take_damage(hq.max_health * 0.3)
	_step(0.1)
	check_eq(hq.damage.stage, 2, "under 1/3 health: badly damaged")
	await wait_frames(1)
	var smoke2 := hq.model.find_children("*DamageSmoke*", "", true, false).size()
	check(smoke2 >= 2, "more smoke and fire (%d columns)" % smoke2)
	hq.heal(hq.max_health)
	_step(0.1)
	await wait_frames(1)
	check_eq(hq.damage.stage, 0, "repaired: clean again")
	check(hq.model.find_children("*DamageSmoke*", "", true, false).is_empty(), "the smoke stops after repairs")
	var tank := session.spawn_unit("fd_heavy_tank", enemy, _at(-60, 70))
	tank.take_damage(tank.max_health * 0.8)
	_step(0.1)
	check_eq(tank.motion.damage.stage, 2, "vehicles show damage too")
	await _teardown()


## The same tank fight with and without vehicle motion ends in exactly the same state.
func test_vehicle_motion_is_presentation_only() -> void:
	await _setup()
	var results := []
	var spots := []      # the same spawn points for both runs
	for i in 3:
		spots.append([_at(-78, 56 + i * 5.0), _at(-48, 56 + i * 5.0)])
	var target := _at(-63, 62)
	for animated in [true, false]:
		session.queue_free()       # both runs on a fresh session
		await wait_frames(3)
		# let the navigation map catch up with the freed nodes before spawning (spawns snap to it)
		for k in 120:
			await tree.physics_frame
			if k >= 3 and map.closest_walkable(spots[0][0]).distance_to(spots[0][0]) < 1.0:
				break
		_new_session()
		var squad := []
		for i in 3:
			squad.append(session.spawn_unit("al_hunter_tank", me, spots[i][0]))
			squad.append(session.spawn_unit("fd_heavy_tank", enemy, spots[i][1]))
		if not animated:
			for u in squad:
				u.motion = null
		for u in squad:
			u.give_order(Order.make(Order.Type.ATTACK_MOVE, target))
		for i in 600:
			session.step(DT)
		var out := []
		for u in squad:
			if is_instance_valid(u):
				out.append([u.entity_id, snappedf(u.health, 0.001), u.global_position.snapped(Vector3.ONE * 0.001)])
			else:
				out.append("gone")
		results.append(out)
		print("    fight: %s" % str(out).left(140))
	check_eq(str(results[0]), str(results[1]), "the fight plays the same with and without vehicle motion")
	await _teardown()
