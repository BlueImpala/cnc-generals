extends TestCase
## Module 8: combat and weapons. Goal: each unit wins and loses its expected matchups.
## Fights are simulated with real targeting, projectiles and the damage chart, stepped with a fixed delta.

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


## Open flat ground in the first base (x from -78 to -50 at z = 62 is clear).
func _at(x: float, z := 62.0) -> Vector3:
	return map.ground(Vector2(x, z))


func _step(seconds: float) -> void:
	for i in int(ceil(seconds / DT)):
		session.step(DT)


func _step_until(cond: Callable, max_seconds: float) -> float:
	var t := 0.0
	while t < max_seconds and not cond.call():
		session.step(DT)
		t += DT
	return t


func _tough(u: Unit) -> Unit:
	u.max_health = 1e6
	u.health = 1e6
	return u


func _shots(u: Unit) -> int:
	var n := 0
	for w in u.weapons:
		n += w.shots_fired
	return n


func test_damage_uses_the_damage_chart() -> void:
	await _setup()
	var marine := session.spawn_unit("al_marine", me, _at(-70))
	var tank := session.spawn_unit("fd_heavy_tank", enemy, _at(-60))
	var before := tank.health
	marine.give_order(Order.make(Order.Type.ATTACK, tank.global_position, tank))
	_step_until(func(): return tank.health < before, 3.0)
	var expected := float(GameData.weapon("al_rifle")["damage"]) * 0.15     # rifle damage x bullet-vs-heavy 15%
	check(absf((before - tank.health) - expected) < 0.01, "one rifle bullet does %.2f to a heavy tank (did %.2f)" % [expected, before - tank.health])
	var conscript := session.spawn_unit("fd_conscript", enemy, _at(-62, 66))
	var h0 := conscript.health
	var p := Projectile.new()
	p.setup(Weapon.new("al_tank_cannon"), me, conscript.center() + Vector3(0, 0, 1), conscript, conscript.center(), map)
	session.add_child(p)
	session.projectiles.append(p)
	_step(0.2)
	check(absf((h0 - conscript.health) - 45.0 * 0.45) < 0.01, "a tank shell does 45% damage to infantry")
	await _teardown()


func test_fire_rate_and_bursts() -> void:
	await _setup()
	var marine := _tough(session.spawn_unit("al_marine", me, _at(-70)))   # the dummy shoots back
	var dummy := _tough(session.spawn_unit("fd_conscript", enemy, _at(-60)))
	marine.give_order(Order.make(Order.Type.ATTACK, dummy.global_position, dummy))
	_step(10.0)
	var n := _shots(marine)
	check(n >= 18 and n <= 21, "rifle (0.5 s reload) fires about 20 shots in 10 s (fired %d)" % n)
	var arty := session.spawn_unit("al_rocket_artillery", me, _at(-75, 70), PI * 0.75)
	var far := _tough(session.spawn_unit("fd_conscript", enemy, _at(-52, 52)))
	arty.give_order(Order.make(Order.Type.ATTACK, far.global_position, far))
	_step(9.0)
	check_eq(_shots(arty), 12, "rocket artillery fires two bursts of 6 rockets in 9 s")
	await _teardown()


func test_idle_units_shoot_what_comes_into_range() -> void:
	await _setup()
	var tank := session.spawn_unit("al_hunter_tank", me, _at(-72))
	var foe := _tough(session.spawn_unit("fd_conscript", enemy, _at(-48)))     # 24 m: out of range (18)
	_step(2.0)
	check(tank.target == null, "idle tank ignores an enemy out of range")
	check_eq(_shots(tank), 0, "and doesn't fire")
	foe.give_order(Order.make(Order.Type.MOVE, _at(-58)))
	_step(4.0)
	check(tank.target == foe, "targets the enemy once it is in range")
	check(_shots(tank) > 0, "and fires at it")
	check_eq(tank.state, Unit.State.ATTACKING, "state is attacking")
	check(tank.global_position.distance_to(_at(-72)) < 0.5, "idle units don't wander off to fight")
	await _teardown()


func test_idle_units_fight_back_and_return() -> void:
	await _setup()
	var marine := session.spawn_unit("al_marine", me, _at(-72))
	var post := marine.global_position
	var tank := _tough(session.spawn_unit("fd_heavy_tank", enemy, _at(-56)))   # 16 m: tank reaches, rifle (14) doesn't
	marine.max_health = 1e5
	marine.health = 1e5
	tank.give_order(Order.make(Order.Type.ATTACK, marine.global_position, marine))
	_step(6.0)
	check(marine.target == tank, "marine fights back against what shoots it")
	check(_shots(marine) > 0, "and moved into range to shoot back")
	tank.die()
	_step(6.0)
	check(_flat(marine.global_position, post) < 3.5, "then walks back to where it stood (%.1f m)" % _flat(marine.global_position, post))
	await _teardown()


func test_air_and_ground_targeting() -> void:
	await _setup()
	var heli := _tough(session.spawn_unit("al_attack_helicopter", me, _at(-62)))
	var conscript := _tough(session.spawn_unit("fd_conscript", enemy, _at(-70)))
	var tank := _tough(session.spawn_unit("fd_heavy_tank", enemy, _at(-60, 70)))
	conscript.give_order(Order.make(Order.Type.ATTACK, heli.global_position, heli))
	check_eq(conscript.order.type, Order.Type.NONE, "rifles can't be ordered to attack aircraft")
	_step(4.0)
	check(conscript.target == null and _shots(conscript) == 0, "conscript ignores the helicopter overhead")
	check(tank.target == null and _shots(tank) == 0, "tank can't target aircraft")
	check(_shots(heli) > 0, "the helicopter attacks ground targets")
	heli.die()
	var trooper := _tough(session.spawn_unit("al_missile_trooper", me, _at(-74, 56)))
	var enemy_heli := _tough(session.spawn_unit("al_attack_helicopter", enemy, _at(-64, 52)))
	conscript.die()
	tank.die()
	_step(5.0)
	check(trooper.target == enemy_heli, "missile trooper targets the enemy helicopter")
	check(enemy_heli.health < enemy_heli.max_health, "its missiles hit aircraft")
	await _teardown()


func test_splash_hits_nearby_enemies_but_not_friends() -> void:
	await _setup()
	var siege := session.spawn_unit("fd_siege_tank", enemy, _at(-52, 52), -PI * 0.25)
	var cluster: Array[Unit] = []
	for i in 4:
		var u := _tough(session.spawn_unit("al_marine", me, _at(-74 + (i % 2) * 1.6, 68 + (i / 2) * 1.6)))
		u.weapons[0].cooldown = 1e9      # they'd shoot the builder next to them
		cluster.append(u)
	var friend := session.spawn_unit("fd_builder", enemy, _at(-71, 66.5))    # unarmed, right next to the target
	siege.give_order(Order.make(Order.Type.ATTACK, cluster[0].global_position, cluster[0]))
	_step_until(func(): return cluster.any(func(u): return u.health < u.max_health), 15.0)
	_step(0.1)
	var hurt := cluster.filter(func(u): return u.health < u.max_health).size()
	check(hurt >= 2, "one artillery shell damages several clustered enemies (%d of 4)" % hurt)
	check(friend.health == friend.max_health, "splash doesn't hurt friendly units")
	await _teardown()


func test_artillery_arcs_and_respects_minimum_range() -> void:
	await _setup()
	var siege := session.spawn_unit("fd_siege_tank", enemy, _at(-70))
	var close := _tough(session.spawn_unit("al_marine", me, _at(-64)))     # 6 m: inside the 12 m minimum range
	siege.give_order(Order.make(Order.Type.ATTACK, close.global_position, close))
	_step(1.0)
	check_eq(_shots(siege), 0, "doesn't fire inside its minimum range")
	var t := 0.0
	while t < 20.0 and _shots(siege) == 0:
		session.step(DT)
		t += DT
	check(_shots(siege) > 0, "backs off and fires once far enough (after %.1f s)" % t)
	check(siege.distance_to_target(close) >= siege.min_range_vs(close), "is outside its minimum range when firing")
	var shell: Projectile = null
	for p in session.projectiles:
		if p.weapon_id == "fd_siege_cannon":
			shell = p
	check(shell != null and not shell.homing, "artillery shells are ballistic")
	var start := shell.position
	var aim := shell.aim_point
	var lift := 0.0     # height above the straight line from muzzle to impact
	while is_instance_valid(shell) and not shell.done:
		session.step(DT)
		if not is_instance_valid(shell):
			break
		var along := Vector2(shell.position.x - start.x, shell.position.z - start.z).length() / maxf(Vector2(aim.x - start.x, aim.z - start.z).length(), 0.01)
		lift = maxf(lift, shell.position.y - lerpf(start.y, aim.y, clampf(along, 0.0, 1.0)))
	check(lift > 2.0, "the shell flies in an arc (%.1f m above the straight line)" % lift)
	await _teardown()


func test_attack_move_fights_on_the_way() -> void:
	await _setup()
	var tank := session.spawn_unit("al_hunter_tank", me, _at(-77, 66))
	var foe := session.spawn_unit("fd_conscript", enemy, _at(-62, 56))     # near the route, out of the way
	var goal := _at(-52, 66)
	tank.give_order(Order.make(Order.Type.ATTACK_MOVE, goal))
	var t := _step_until(func(): return not is_instance_valid(foe) or not foe.is_alive(), 30.0)
	check(not is_instance_valid(foe) or not foe.is_alive(), "attack-moving tank destroyed the enemy on its way (%.1f s)" % t)
	_step_until(func(): return tank.order.type == Order.Type.NONE, 20.0)
	check(_flat(tank.global_position, goal) < 2.0, "then carried on to its destination")
	tank.die()
	# a plain move order doesn't stop to fight
	var conscript := session.spawn_unit("al_marine", me, _at(-52, 70))
	var foe2 := _tough(session.spawn_unit("fd_conscript", enemy, _at(-64, 70)))
	conscript.give_order(Order.make(Order.Type.MOVE, _at(-76, 70)))
	_step(6.0)
	check(_flat(conscript.global_position, _at(-76, 70)) < 1.0, "units on a move order keep going")
	check(foe2.health == foe2.max_health, "infantry on a move order don't shoot")
	await _teardown()


func test_guard_engages_within_sight_and_returns() -> void:
	await _setup()
	var tank := session.spawn_unit("al_hunter_tank", me, _at(-74))
	tank.give_order(Order.make(Order.Type.GUARD, tank.global_position))
	var post := tank.global_position
	var foe := session.spawn_unit("fd_conscript", enemy, _at(-53))    # 21 m: inside sight (22), outside range (18)
	_step(1.0)
	check(tank.target == foe, "guard picks targets within sight")
	_step_until(func(): return not foe.is_alive(), 25.0)
	check(not foe.is_alive(), "and destroys them")
	_step(6.0)
	check(_flat(tank.global_position, post) < Unit.GUARD_LEASH + 0.5, "then returns to its post")
	await _teardown()


func test_effects_and_wrecks() -> void:
	await _setup()
	var before := session.effects.spawned
	var tank := session.spawn_unit("al_hunter_tank", me, _at(-70))
	var foe := _tough(session.spawn_unit("fd_heavy_tank", enemy, _at(-58)))
	tank.give_order(Order.make(Order.Type.ATTACK, foe.global_position, foe))
	_step(3.0)
	check(session.effects.spawned > before + 2, "firing and hits make effects (%d)" % (session.effects.spawned - before))
	var n := session.effects.spawned
	tank.die()
	check(session.effects.spawned > n, "a destroyed vehicle explodes")
	var fire := tank.find_children("*", "CPUParticles3D", true, false)
	check(fire.size() >= 2, "and its wreck burns (fire + smoke)")
	var dt := tank.death_time()
	_step(dt + 0.5)
	await wait_frames(1)
	check(not is_instance_valid(tank), "wreck removed after %.0f s" % dt)
	await _teardown()


# ------------------------------------------------------------------ matchups

## A 1v1 fight: both start 24 m apart with orders to attack each other. Returns the winner (or null).
func _fight(a_id: String, b_id: String, max_seconds := 120.0) -> Dictionary:
	var a := session.spawn_unit(a_id, me if a_id.begins_with("al_") else enemy, _at(-76), PI * 0.5)
	var b := session.spawn_unit(b_id, enemy if a_id.begins_with("al_") else me, _at(-52), -PI * 0.5)
	a.give_order(Order.make(Order.Type.ATTACK, b.global_position, b))
	b.give_order(Order.make(Order.Type.ATTACK, a.global_position, a))
	var t := _step_until(func(): return not a.is_alive() or not b.is_alive(), max_seconds)
	var result := {"time": t, "winner": "", "winner_health": 0.0}
	if a.is_alive() and not b.is_alive():
		result = {"time": t, "winner": a_id, "winner_health": a.health / a.max_health}
	elif b.is_alive() and not a.is_alive():
		result = {"time": t, "winner": b_id, "winner_health": b.health / b.max_health}
	# clear the field for the next fight
	for u in [a, b]:
		if is_instance_valid(u) and u.is_alive():
			u.die()
	_step(7.0)
	for p in session.projectiles.duplicate():
		session.projectiles.erase(p)
		p.queue_free()
	return result


func test_expected_matchups() -> void:
	await _setup()
	session.effects.enabled = false
	# [winner, loser, why]
	var cases := [
		["al_marine", "fd_conscript", "better rifles"],
		["fd_flame_trooper", "al_marine", "fire shreds infantry"],
		["fd_heavy_tank", "al_hunter_tank", "heavier armor and gun"],
		["al_hunter_tank", "fd_conscript", "rifles barely scratch tanks"],
		["fd_heavy_tank", "al_marine", "rifles barely scratch tanks"],
		["fd_heavy_tank", "al_missile_trooper", "one trooper alone loses to a tank"],
		["al_attack_helicopter", "fd_heavy_tank", "tanks can't shoot up"],
		["al_attack_helicopter", "fd_conscript", "rifles can't shoot up"],
		["fd_flak_truck", "al_attack_helicopter", "flak counters aircraft"],
		["fd_flak_truck", "al_missile_trooper", "flak also shreds infantry"],
		["al_hunter_tank", "fd_siege_tank", "artillery is weak up close"],
	]
	var lines := []
	for c in cases:
		var r := _fight(c[0], c[1])
		lines.append("%s vs %s -> %s in %.1f s (%d%% health left)" % [c[0], c[1], r.winner if r.winner != "" else "nobody", r.time, int(r.winner_health * 100)])
		check_eq(r.winner, c[0], "%s beats %s (%s)" % [c[0], c[1], c[2]])
	print("    " + "\n    ".join(lines))
	await _teardown()


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func test_mixed_battle_plays_out() -> void:
	await _setup()
	var al := ["al_marine", "al_marine", "al_marine", "al_missile_trooper", "al_missile_trooper", "al_hunter_tank",
		"al_hunter_tank", "al_rocket_artillery", "al_attack_helicopter"]
	var fd := ["fd_conscript", "fd_conscript", "fd_conscript", "fd_flame_trooper", "fd_heavy_tank", "fd_heavy_tank",
		"fd_siege_tank", "fd_flak_truck"]
	var a_units: Array[Unit] = []
	var b_units: Array[Unit] = []
	for i in al.size():
		a_units.append(session.spawn_unit(al[i], me, _at(-78 + (i % 3) * 4.5, 56 + (i / 3) * 5.0)))
	for i in fd.size():
		b_units.append(session.spawn_unit(fd[i], enemy, _at(-54 - (i % 3) * 4.5, 56 + (i / 3) * 5.0)))
	for u in a_units:
		u.give_order(Order.make(Order.Type.ATTACK_MOVE, _at(-52, 62)))
	for u in b_units:
		u.give_order(Order.make(Order.Type.ATTACK_MOVE, _at(-78, 62)))
	var alive := func(list: Array) -> int: return list.filter(func(u): return is_instance_valid(u) and u.is_alive()).size()
	var t := _step_until(func(): return alive.call(a_units) == 0 or alive.call(b_units) == 0, 120.0)
	print("    mixed battle over in %.1f s: Alliance %d left, Federation %d left" % [t, alive.call(a_units), alive.call(b_units)])
	check(t < 120.0, "a squad battle ends with one side destroyed within 2 minutes")
	check(session.projectiles.size() < 40, "projectiles don't pile up (%d in flight)" % session.projectiles.size())
	await _teardown()
