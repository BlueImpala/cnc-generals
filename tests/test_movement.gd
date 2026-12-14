extends TestCase
## Module 7: unit movement and behavior. Goal: 30+ units move together without getting stuck.
## The session is stepped manually with a fixed delta so results don't depend on frame rate.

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


func _home(i := 0) -> Vector3:
	return map.get_start_positions()[i]


func _step(seconds: float) -> void:
	for i in int(ceil(seconds / DT)):
		session.step(DT)


## Step until every unit in `units` has finished moving, or `max_seconds` pass. Returns seconds taken.
func _run_until_idle(units: Array, max_seconds: float) -> float:
	var t := 0.0
	while t < max_seconds:
		session.step(DT)
		t += DT
		if units.all(func(u): return not u.is_moving()):
			break
	return t


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _order_move(units: Array, target: Vector3) -> Array[Vector3]:
	var slots := session.formation_points(units, target)
	for i in units.size():
		units[i].give_order(Order.make(Order.Type.MOVE, slots[i]))
	return slots


func _check_no_overlaps(units: Array, label: String) -> void:
	var worst := 1.0
	for i in units.size():
		for j in range(i + 1, units.size()):
			var a: Unit = units[i]
			var b: Unit = units[j]
			if a.is_flying() != b.is_flying():
				continue
			worst = minf(worst, _flat(a.global_position, b.global_position) / GameSession.spacing(a, b))
	check(worst > 0.8, "%s: no units overlap (closest pair at %d%% of their spacing)" % [label, int(worst * 100)])


func _check_on_ground(units: Array, label: String) -> void:
	for u in units:
		if u.is_flying():
			continue
		var cw := map.walkable_below(u.global_position)
		check(_flat(cw, u.global_position) <= Unit.OFF_MESH_TOLERANCE + 0.05, "%s: %s is on walkable ground" % [label, u.def_id])
		check(absf(u.global_position.y - map.height_at(u.global_position.x, u.global_position.z)) < 0.05, "%s: %s sits on the terrain" % [label, u.def_id])


func _army(owner: Player, origin: Vector3, ids: Array, spacing := 4.0) -> Array[Unit]:
	var out: Array[Unit] = []
	var cols := int(ceil(sqrt(ids.size())))
	for k in ids.size():
		var off := Vector3((k % cols - (cols - 1) / 2.0) * spacing, 0, (k / cols - (cols - 1) / 2.0) * spacing)
		out.append(session.spawn_unit(ids[k], owner, origin + off))
	return out


func _mixed_ids(n: int) -> Array:
	var kinds := ["al_marine", "al_marine", "al_missile_trooper", "al_hunter_tank", "al_rocket_artillery",
		"al_oil_truck", "al_builder", "al_marine", "al_hunter_tank"]
	var out := []
	for i in n:
		out.append(kinds[i % kinds.size()])
	return out


func test_thirty_six_units_cross_the_map_together() -> void:
	await _setup()
	var ids := _mixed_ids(32)
	ids.append_array(["al_attack_helicopter", "al_attack_helicopter", "al_attack_helicopter", "al_attack_helicopter"])
	var home := _home()
	var army := _army(me, home + (Vector3.ZERO - home).normalized() * 6.0, ids, 5.0)
	check_eq(army.size(), 36, "36 units spawned")
	_check_no_overlaps(army, "spawn")
	var target := map.ground(Vector2(0, 0))
	var slots := _order_move(army, target)
	var t0 := Time.get_ticks_msec()
	var took := _run_until_idle(army, 90.0)
	var ms_per_step := float(Time.get_ticks_msec() - t0) / (took / DT)
	print("    36 units reached the centre in %.1f s game time (%.2f ms per simulation step)" % [took, ms_per_step])
	check(took < 60.0, "everyone finished moving within 60 s (took %.1f s)" % took)
	var far := 0
	var total := 0.0
	for i in army.size():
		var d := _flat(army[i].global_position, slots[i])
		total += d
		if d > 6.0:
			far += 1
			print("    far from slot: %s %.1f m at %s (slot %s)" % [army[i].def_id, d, army[i].global_position, slots[i]])
	check_eq(far, 0, "every unit ended within 6 m of its formation slot")
	check(total / army.size() < 2.0, "units ended close to their slots on average (%.1f m)" % (total / army.size()))
	_step(1.0)
	_check_no_overlaps(army, "after arriving")
	_check_on_ground(army, "after arriving")
	await _teardown()


func test_two_groups_pass_through_each_other() -> void:
	await _setup()
	var a_pos := map.ground(Vector2(-74, 70))
	var b_pos := map.ground(Vector2(-54, 56))
	var group_a := _army(me, a_pos, _mixed_ids(12))
	var ally := Player.new(2, "Ally", "federation", 0)     # same team: the groups must pass, not fight
	var group_b := _army(ally, b_pos, ["fd_conscript", "fd_conscript", "fd_heavy_tank", "fd_flak_truck", "fd_conscript", "fd_siege_tank",
		"fd_conscript", "fd_flame_trooper", "fd_heavy_tank", "fd_oil_truck", "fd_conscript", "fd_builder"])
	var slots_a := _order_move(group_a, b_pos)
	var slots_b := _order_move(group_b, a_pos)
	var all: Array = group_a + group_b
	var took := _run_until_idle(all, 60.0)
	check(took < 45.0, "head-on groups sorted themselves out within 45 s (took %.1f s)" % took)
	for i in group_a.size():
		check(_flat(group_a[i].global_position, slots_a[i]) < 6.0, "group A unit %d got across" % i)
	for i in group_b.size():
		check(_flat(group_b[i].global_position, slots_b[i]) < 6.0, "group B unit %d got across" % i)
	_step(1.0)
	_check_no_overlaps(all, "after crossing")
	await _teardown()


func test_moving_tank_shoves_idle_infantry_aside() -> void:
	await _setup()
	var start := map.ground(Vector2(-76, 66))
	var goal := map.ground(Vector2(-52, 66))
	var tank := session.spawn_unit("al_hunter_tank", me, start)
	var marine := session.spawn_unit("al_marine", me, start.lerp(goal, 0.5))
	var marine_start := marine.global_position
	tank.give_order(Order.make(Order.Type.MOVE, goal))
	var closest := INF
	var t := 0.0
	while t < 15.0 and tank.is_moving():
		session.step(DT)
		t += DT
		closest = minf(closest, _flat(tank.global_position, marine.global_position))
	check(not tank.is_moving(), "tank reached its goal")
	check(_flat(tank.global_position, goal) < 1.0, "tank stopped on the goal")
	check(_flat(marine.global_position, marine_start) > 0.5, "the idle marine was pushed out of the way")
	check(closest > GameSession.spacing(tank, marine) * 0.75, "they never overlapped much")
	await _teardown()


func test_tank_drives_straight_through_a_tree_and_knocks_it_down() -> void:
	await _setup()
	check(not map.trees.is_empty(), "the map has trees")
	# a tree with open, walkable ground on a straight line through it
	var pick := {}
	var from := Vector2.ZERO
	var to := Vector2.ZERO
	for t in map.trees:
		var c: Vector2 = t["pos"]
		var ok := true
		for k in range(-12, 13):
			var q := c + Vector2(k, 0)
			if not map.is_walkable(q.x, q.y) or map.trees.any(func(o): return o != t and o["pos"].distance_to(q) < 4.0):
				ok = false
				break
		if ok:
			pick = t
			from = c - Vector2(12, 0)
			to = c + Vector2(12, 0)
			break
	check(not pick.is_empty(), "found a tree in the open")
	if pick.is_empty():
		await _teardown()
		return
	var path := map.find_path(map.ground(from), map.ground(to))
	var length := 0.0
	for i in range(1, path.size()):
		length += _flat(path[i - 1], path[i])
	check(length < 24.0 * 1.05, "the path goes straight through the tree (%.1f m for 24 m)" % length)
	var tank := session.spawn_unit("al_hunter_tank", me, map.ground(from), PI * 0.5)
	tank.give_order(Order.make(Order.Type.MOVE, map.ground(to)))
	var t := _run_until_idle([tank], 15.0)
	check(_flat(tank.global_position, map.ground(to)) < 1.0, "the tank got there (%.1f s)" % t)
	check(t < 10.0, "without slowing down for the tree (%.1f s)" % t)
	check(pick["state"] != GameMap.TreeState.STANDING, "the tree was knocked down")
	await tree.create_timer(GameMap.TREE_FALL_TIME + 0.3).timeout
	var x: Transform3D = pick["now"]
	check(x.basis.y.normalized().y < 0.3, "it fell over (up axis y = %.2f)" % x.basis.y.normalized().y)
	var marine := session.spawn_unit("al_marine", me, map.ground(from))
	var standing := map.standing_tree_count()
	marine.give_order(Order.make(Order.Type.MOVE, map.ground(from + Vector2(0, 8))))
	_run_until_idle([marine], 10.0)
	check_eq(map.standing_tree_count(), standing, "infantry don't knock trees over")
	await _teardown()


func test_tracked_vehicle_turns_in_place() -> void:
	await _setup()
	var p := map.ground(Vector2(-62, 62))
	var tank := session.spawn_unit("al_hunter_tank", me, p, 0.0)    # facing +Z
	var start := tank.global_position
	tank.give_order(Order.make(Order.Type.MOVE, tank.global_position - Vector3(0, 0, 12)))   # straight behind
	_step(0.5)
	check(_flat(tank.global_position, start) < 0.6, "tank turns before driving off (moved %.2f m)" % _flat(tank.global_position, start))
	check(absf(tank.rotation.y) > 0.8, "tank is turning")
	_run_until_idle([tank], 10.0)
	check(_flat(tank.global_position, start - Vector3(0, 0, 12)) < 1.0, "then drives there")
	await _teardown()


func test_units_accelerate_and_brake() -> void:
	await _setup()
	var p := map.ground(Vector2(-62, 62))
	var tank := session.spawn_unit("al_hunter_tank", me, p, PI * 0.25)
	tank.give_order(Order.make(Order.Type.MOVE, map.ground(Vector2(-10, 10))))
	session.step(DT)
	check(tank.current_speed < tank.speed * 0.2, "starts slowly")
	_step(2.0)
	check(tank.current_speed > tank.speed * 0.9, "reaches full speed (%.1f of %.1f)" % [tank.current_speed, tank.speed])
	_run_until_idle([tank], 30.0)
	check(tank.current_speed < tank.speed * 0.4, "slows down for the goal (%.1f)" % tank.current_speed)
	_step(0.5)
	check(tank.current_speed < 0.01, "and stops")
	await _teardown()


func test_helicopter_flies_straight_over_obstacles() -> void:
	await _setup()
	var from := _home(0)
	var to := _home(1)
	var heli := session.spawn_unit("al_attack_helicopter", me, from)
	check(absf(heli.global_position.y - (map.height_at(from.x, from.z) + heli.fly_height)) < 0.1, "spawns at flying height")
	heli.give_order(Order.make(Order.Type.MOVE, to))
	var line := Vector2(to.x - from.x, to.z - from.z).normalized()
	var worst_side := 0.0
	var lowest := INF
	var t := 0.0
	while t < 40.0 and heli.is_moving():
		session.step(DT)
		t += DT
		var rel := Vector2(heli.global_position.x - from.x, heli.global_position.z - from.z)
		worst_side = maxf(worst_side, absf(rel.cross(line)))
		lowest = minf(lowest, heli.global_position.y - map.height_at(heli.global_position.x, heli.global_position.z))
	check(not heli.is_moving(), "helicopter arrived")
	check(worst_side < 1.0, "flew in a straight line, ignoring ridges and obstacles (%.1f m off)" % worst_side)
	check(lowest > heli.fly_height * 0.6, "stayed well above the ground (lowest %.1f m)" % lowest)
	check(t < (from.distance_to(to) / heli.speed) * 1.3 + 3.0, "took a direct route (%.1f s)" % t)
	# rotors spin
	var rotor_before := heli.rotor.transform.basis
	_step(0.2)
	check(not heli.rotor.transform.basis.is_equal_approx(rotor_before), "main rotor spins")
	await _teardown()


func test_helicopters_do_not_stack() -> void:
	await _setup()
	var p := map.ground(Vector2(-62, 62))
	var helis: Array[Unit] = []
	for i in 4:
		helis.append(session.spawn_unit("al_attack_helicopter", me, p))
	_step(3.0)
	_check_no_overlaps(helis, "helicopters")
	await _teardown()


func test_turret_tracks_target_and_returns() -> void:
	await _setup()
	var p := map.ground(Vector2(-62, 62))
	var tank := session.spawn_unit("al_hunter_tank", me, p, 0.0)
	var foe := session.spawn_unit("fd_conscript", enemy, p + Vector3(12, 0, 0))   # to the side, in range
	foe.max_health = 1e6
	foe.health = 1e6
	check(tank.turret != null, "tank has a turret")
	tank.give_order(Order.make(Order.Type.ATTACK, foe.global_position, foe))
	check_eq(tank.state, Unit.State.ATTACKING, "target in range: attacking")
	_step(1.5)
	check(_flat(tank.global_position, p) < 0.1, "tank holds position while its target is in range")
	check(absf(tank.rotation.y) < 0.01, "hull does not turn")
	check(tank.is_aimed_at(foe.global_position), "turret aimed at the target (turret yaw %.2f)" % tank.turret_yaw)
	# a unit without a turret turns its whole body
	var marine := session.spawn_unit("al_marine", me, p + Vector3(0, 0, -6), 0.0)
	marine.give_order(Order.make(Order.Type.ATTACK, foe.global_position, foe))
	_step(1.0)
	check(marine.is_aimed_at(foe.global_position), "infantry face their target")
	foe.die()      # nothing left to shoot at (idle units would pick it again)
	tank.give_order(Order.make(Order.Type.STOP))
	_step(1.5)
	check(absf(tank.turret_yaw) < 0.01, "turret returns to the front")
	await _teardown()


func test_unit_states() -> void:
	await _setup()
	var p := map.ground(Vector2(-62, 62))
	var u := session.spawn_unit("al_hunter_tank", me, p)
	var seen := []
	u.state_changed.connect(func(x): seen.append(x.state))
	check_eq(u.state, Unit.State.IDLE, "starts idle")
	u.give_order(Order.make(Order.Type.MOVE, map.ground(Vector2(-52, 60))))
	check_eq(u.state, Unit.State.MOVING, "moving after a move order")
	_run_until_idle([u], 10.0)
	_step(0.1)
	check_eq(u.state, Unit.State.IDLE, "idle after arriving")
	var foe := session.spawn_unit("fd_conscript", enemy, map.ground(Vector2(10, -10)))
	foe.max_health = 1e6      # survives being shot for this test
	foe.health = 1e6
	u.give_order(Order.make(Order.Type.ATTACK, foe.global_position, foe))
	check_eq(u.state, Unit.State.MOVING, "moves toward a far target")
	_step(12.0)
	check_eq(u.state, Unit.State.ATTACKING, "attacking once in range")
	u.give_order(Order.make(Order.Type.GUARD, u.global_position))
	check_eq(u.state, Unit.State.GUARDING, "guarding")
	check(Unit.State.MOVING in seen and Unit.State.ATTACKING in seen, "state_changed signals fired")
	await _teardown()


func test_guard_returns_when_pushed() -> void:
	await _setup()
	var p := map.ground(Vector2(-62, 62))
	var g := session.spawn_unit("al_marine", me, p)
	g.give_order(Order.make(Order.Type.GUARD, g.global_position))
	var post := g.global_position
	g.global_position += Vector3(5, 0, 0)
	_step(4.0)
	check(_flat(g.global_position, post) < 1.0, "guard walked back to its post")
	check_eq(g.state, Unit.State.GUARDING, "still guarding")
	await _teardown()


func test_death() -> void:
	await _setup()
	var p := map.ground(Vector2(-62, 62))
	var tank := session.spawn_unit("al_hunter_tank", me, p)
	var heli := session.spawn_unit("al_attack_helicopter", me, p + Vector3(8, 0, 0))
	var marine := session.spawn_unit("al_marine", me, p + Vector3(-5, 0, 0))
	var other := session.spawn_unit("al_marine", me, p + Vector3(-5, 0, 2))
	other.give_order(Order.make(Order.Type.ATTACK, marine.global_position, marine))
	tank.set_selected(true, me)
	var died := []
	tank.died.connect(func(e): died.append(e))
	for u in [tank, heli, marine]:
		u.take_damage(u.max_health + 10)
	check_eq(died.size(), 1, "died signal fired once")
	check_eq(tank.state, Unit.State.DEAD, "state is dead")
	check(not tank.is_alive(), "not alive")
	check(not tank in session.entities, "removed from the session right away")
	check(tank in session.dying, "plays its death animation")
	check(not tank.get_node("SelectionRing").visible, "ring hidden")
	tank.give_order(Order.make(Order.Type.MOVE, p + Vector3(10, 0, 0)))
	check(not tank.is_moving(), "dead units ignore orders")
	_step(0.5)
	check_eq(other.order.type, Order.Type.NONE, "attackers give up on a dead target")
	_step(1.0)
	check(heli.global_position.y < map.height_at(heli.global_position.x, heli.global_position.z) + heli.fly_height - 1.0, "helicopter falls")
	_step(tank.death_time() + 1.0)
	await wait_frames(1)
	check(not is_instance_valid(tank), "wreck removed after the animation")
	check(not is_instance_valid(marine), "infantry removed after the animation")
	check(session.dying.is_empty(), "nothing left dying")
	await _teardown()


func test_separation_grid_fits_the_biggest_units() -> void:
	await _setup()
	var biggest := 0.0
	var who := ""
	for id in GameData.units:
		var u := session.spawn_unit(id, me, map.ground(Vector2(-62, 62)))
		var reach := u.extent() * 2.0 * GameSession.VEHICLE_SPACING
		if reach > biggest:
			biggest = reach
			who = id
		u.queue_free()
	check(biggest <= GameSession.GRID_CELL,
		"separation grid cell (%.1f m) covers the widest unit pair (%s: %.1f m)" % [GameSession.GRID_CELL, who, biggest])
	await _teardown()


func test_parallel_tanks_do_not_overlap() -> void:
	await _setup()
	var a := session.spawn_unit("fd_heavy_tank", enemy, map.ground(Vector2(-62, 62)), 0.0)
	var b := session.spawn_unit("fd_heavy_tank", enemy, map.ground(Vector2(-62, 62)) + Vector3(2.5, 0, 3.0), 0.0)
	_step(2.0)
	var sa := a.capsule()
	var sb := b.capsule()
	var pts := Geometry2D.get_closest_points_between_segments(sa[0], sa[1], sb[0], sb[1])
	check(pts[0].distance_to(pts[1]) > (a.radius + b.radius) * 0.95, "side-by-side tanks offset front-to-back are pushed apart (hull gap %.2f m)" % (pts[0].distance_to(pts[1]) - a.radius - b.radius))
	check(a.half_length > 1.0, "tanks have a capsule shape (half length %.1f m)" % a.half_length)
	await _teardown()
