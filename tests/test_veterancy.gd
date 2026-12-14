extends TestCase
## Module 26: veterancy and commander powers. Goal: veterans clearly beat new units of the same type, and the AI
## uses its powers.

const MAP_SCENE := "res://scenes/maps/desert_crossing.tscn"
const DT := GameSession.TICK

var map: GameMap
var session: GameSession
var me: Player
var enemy: Player


func _new_map() -> void:
	map = (load(MAP_SCENE) as PackedScene).instantiate() as GameMap
	tree.root.add_child(map)
	while not map.is_navigation_ready:
		await tree.process_frame
	await tree.physics_frame


func _new_session(players: Array[Player]) -> void:
	session = GameSession.new()
	tree.root.add_child(session)
	session.set_physics_process(false)
	session.setup(map, players)


func _setup() -> void:
	await _new_map()
	me = Player.new(0, "Me", "alliance", 0, true)
	enemy = Player.new(1, "Enemy", "federation", 1)
	var players: Array[Player] = [me, enemy]
	_new_session(players)


## Both bases, as in a real game.
func _setup_bases(with_ai := false) -> void:
	await _setup()
	session.effects.enabled = false
	var starts := map.get_start_positions()
	for i in 2:
		var p := session.players[i]
		var toward := (-starts[i]).normalized()
		for bid in GameData.faction(p.faction_id)["start_buildings"]:
			session.spawn_building(bid, p, starts[i], atan2(toward.x, toward.z))
		for uid in GameData.faction(p.faction_id)["start_units"]:
			session.spawn_unit(uid, p, starts[i] + toward * 10.0)
		if with_ai:
			session.add_ai(p, "normal")
	session.step(DT)
	await map.navigation_changed


func _teardown() -> void:
	if is_instance_valid(session):
		session.queue_free()
	if is_instance_valid(map):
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


## Run with navigation rebuilds (games with bases).
func _run(seconds: float, stop := Callable()) -> float:
	var t := 0.0
	while t < seconds:
		session.step(DT)
		t += DT
		if session.navigation_pending:
			await map.navigation_changed
		if stop.is_valid() and int(t / DT) % 30 == 0 and stop.call():
			break
	return t


func _alerts(p: Player) -> Array:
	var out := []
	session.alert.connect(func(who, kind, _t, _pos):
		if who == p:
			out.append(kind))
	return out


# ------------------------------------------------------------------ veterancy

func test_kills_promote_units() -> void:
	await _setup()
	var alerts := _alerts(me)
	var tank := session.spawn_unit("al_hunter_tank", me, _at(-70))
	var victim := session.spawn_unit("fd_heavy_tank", enemy, _at(-58))
	victim.health = 1.0
	check_eq(tank.rank, 0, "new units are recruits")
	tank.give_order(Order.make(Order.Type.ATTACK, victim.global_position, victim))
	_step_until(func(): return not victim.is_alive(), 10.0)
	check(not victim.is_alive(), "the tank destroys the enemy")
	check_eq(tank.xp, float(GameData.unit("fd_heavy_tank")["cost"]), "xp = the cost of what it destroyed")
	check_eq(tank.rank, 1, "a kill worth more than its own cost makes it a Veteran")
	check(alerts.has("unit_promoted"), "the owner hears about the promotion (%s)" % [alerts])
	check(tank._badge != null and tank._badge.visible, "veterans wear a badge")
	check_eq(Unit.rank_name(tank.rank), "Veteran", "rank names come from the rules")
	check(tank.damage_factor() > 1.0 and tank.reload_factor() < 1.0 and tank.damage_taken_factor() < 1.0,
		"veterans hit harder, reload faster and take less damage")
	tank.gain_xp(100000.0)
	check_eq(tank.rank, Unit.MAX_RANK, "Heroic is the top rank")
	check(not tank.gain_xp(100000.0), "no promotion past the top")
	# the badge shows the rank: 3 chevrons = 3 times the triangles of 1
	check_eq(Unit._badge_mesh(3).get_faces().size(), Unit._badge_mesh(1).get_faces().size() * 3, "one chevron per rank")
	await _teardown()


func test_veterans_hit_harder_and_take_less() -> void:
	await _setup()
	var vet := session.spawn_unit("al_marine", me, _at(-70))
	vet.set_rank(2)
	var target := session.spawn_unit("fd_heavy_tank", enemy, _at(-60))
	var before := target.health
	vet.give_order(Order.make(Order.Type.ATTACK, target.global_position, target))
	_step_until(func(): return target.health < before, 3.0)
	var expected := float(GameData.weapon("al_rifle")["damage"]) * 0.15 * Unit.vet_value("damage", 2)
	check(absf((before - target.health) - expected) < 0.01, "an Elite rifle bullet does %.2f (did %.2f)" % [expected, before - target.health])
	var h := vet.health
	vet.take_damage(10.0)
	check(absf((h - vet.health) - 10.0 * Unit.vet_value("damage_taken", 2)) < 0.01, "Elite units take less damage")
	vet.give_order(Order.make(Order.Type.STOP))
	target.queue_free()
	await wait_frames(1)
	h = vet.health
	_step(5.0)
	check(vet.health > h, "Elite units heal on their own (%.1f -> %.1f)" % [h, vet.health])
	await _teardown()


## Same unit types, same numbers, both ways round: the side with the veterans wins.
func test_veterans_beat_recruits() -> void:
	await _setup()
	session.effects.enabled = false
	var fights := [["al_hunter_tank", 2, 1], ["fd_heavy_tank", 2, 1], ["al_marine", 4, 1], ["fd_conscript", 4, 1],
		["al_hunter_tank", 2, 3], ["al_marine", 4, 3]]
	for f in fights:
		for swap in [false, true]:
			var vets: Array[Unit] = []
			var recruits: Array[Unit] = []
			for i in int(f[1]):
				var a := session.spawn_unit(f[0], me, _at(-76 + i * 4.0 if not swap else -52 - i * 4.0, 58))
				a.set_rank(f[2])
				vets.append(a)
				recruits.append(session.spawn_unit(f[0], enemy, _at(-52 - i * 4.0 if not swap else -76 + i * 4.0, 66)))
			for u in vets:
				u.give_order(Order.make(Order.Type.ATTACK_MOVE, recruits[0].global_position))
			for u in recruits:
				u.give_order(Order.make(Order.Type.ATTACK_MOVE, vets[0].global_position))
			var alive := func(list: Array) -> int:
				return list.filter(func(u): return is_instance_valid(u) and u.is_alive()).size()
			var t := _step_until(func(): return alive.call(vets) == 0 or alive.call(recruits) == 0, 90.0)
			var left: int = alive.call(vets)
			print("    %d x %s, %s vs Recruit%s: %s in %.1f s, %d veterans left" % [f[1], f[0], Unit.rank_name(f[2]),
				" (swapped)" if swap else "", "veterans win" if left > 0 else "recruits win", t, left])
			check(left > 0 and alive.call(recruits) == 0, "%s %s beat recruits%s" % [Unit.rank_name(f[2]), f[0], " (swapped)" if swap else ""])
			for u in vets + recruits:
				if is_instance_valid(u):
					u.queue_free()
			await wait_frames(1)
			_step(7.0)      # wrecks clear
	await _teardown()


# ------------------------------------------------------------------ commander powers

func test_command_points_are_earned() -> void:
	await _setup_bases()
	var alerts := _alerts(me)
	check_eq(me.command_points, 0, "no command points at the start")
	var every := float(GameData.rule("commander.points_every"))
	await _run(every + 2.0)
	check_eq(me.command_points, 1, "one point after %d s with an HQ" % every)
	check(alerts.has("command_point"), "and an alert says so")
	# destroying enemy value earns points too
	var tank := session.spawn_unit("al_hunter_tank", me, _at(-70))
	for i in 3:
		var victim := session.spawn_unit("fd_heavy_tank", enemy, _at(-60 + i * 3.0))
		victim.health = 1.0
		tank.give_order(Order.make(Order.Type.ATTACK, victim.global_position, victim))
		_step_until(func(): return not victim.is_alive(), 15.0)
	check_eq(me.command_points, 2, "3 x $1000 of enemy tanks destroyed is one more point")
	check_eq(enemy.command_points, 1, "the enemy earns its time point too")
	await _teardown()


func test_each_power_works() -> void:
	await _setup()
	session.effects.enabled = false
	me.command_points = 10
	check_eq(session.power_problem(me, "supply_drop"), "Needs Headquarters", "powers need an HQ")
	session.spawn_building("al_hq", me, _at(-120, 100))
	session.spawn_building("fd_hq", enemy, _at(100, -100))
	check_eq(session.power_problem(me, "nuke"), "Not available", "unknown powers are refused")
	# supply drop
	var money := me.money
	check_eq(session.issue(Command.power(me, "supply_drop")), "", "supply drop through a command")
	check_eq(me.money, money + 2000, "it gives $2000")
	check_eq(me.command_points, 8, "it costs 2 points")
	check(session.power_problem(me, "supply_drop").begins_with("Ready in"), "then it cools down (%s)" % session.power_problem(me, "supply_drop"))
	# field repair: own units only
	var mine := session.spawn_unit("al_hunter_tank", me, _at(-70))
	var theirs := session.spawn_unit("fd_heavy_tank", enemy, _at(-62))
	mine.health = mine.max_health * 0.2
	theirs.health = theirs.max_health * 0.2
	check_eq(session.issue(Command.power(me, "field_repair", _at(-66))), "", "field repair")
	check(absf(mine.health - mine.max_health * 0.7) < 1.0, "own units are repaired by half their health")
	check(absf(theirs.health - theirs.max_health * 0.2) < 0.01, "enemy units aren't")
	# recon sweep: spotted enemies take more damage, for a while
	check_eq(session.issue(Command.power(me, "recon_sweep", _at(-62))), "", "recon sweep")
	check(theirs.is_spotted() and not mine.is_spotted(), "it spots the enemies in the area")
	var h := theirs.health
	theirs.take_damage(40.0)
	check(absf(h - theirs.health - 50.0) < 0.01, "spotted units take 25% more damage")
	_step(21.0)
	check(not theirs.is_spotted(), "the spotting wears off")
	theirs.queue_free()
	# airstrike: a few seconds later, enemies in the area are hit hard; own units aren't touched. (Everyone is
	# disarmed so that only the bombs do damage.)
	var group: Array[Unit] = []
	for i in 4:
		group.append(session.spawn_unit("fd_conscript", enemy, _at(-60 + i * 2.0, 70)))
	var heavy := session.spawn_unit("fd_heavy_tank", enemy, _at(-56, 66))
	for u in group + [heavy, mine]:
		u.weapons.clear()
	var own_hp := mine.health
	var alerts_me := _alerts(me)
	var alerts_enemy := _alerts(enemy)
	check_eq(me.command_points, 6, "points left before the airstrike")
	check_eq(session.issue(Command.power(me, "airstrike", _at(-62, 66))), "", "airstrike")
	check(alerts_me.has("airstrike_inbound") and alerts_enemy.has("enemy_airstrike"), "both sides are warned (%s / %s)" % [alerts_me, alerts_enemy])
	check_eq(me.command_points, 3, "it costs 3 points")
	_step(2.0)
	check(group.all(func(u): return u.health == u.max_health), "nothing happens before the planes arrive")
	_step(6.0)
	var dead := group.filter(func(u): return not is_instance_valid(u) or not u.is_alive()).size()
	print("    airstrike: %d of 4 conscripts killed, heavy tank at %d%%" % [dead, 100.0 * heavy.health / heavy.max_health if is_instance_valid(heavy) else 0.0])
	check(dead >= 3, "the airstrike wipes out infantry in the area (%d of 4)" % dead)
	check(not is_instance_valid(heavy) or heavy.health < heavy.max_health * 0.75, "and badly damages tanks")
	check_eq(mine.health, own_hp, "own units in the area aren't hurt")
	check_eq(me.powers_used, 4, "4 powers used")
	check(session.command_log.filter(func(c): return c["type"] == "power").size() == 4, "every use is in the command log")
	await _teardown()


func test_ranks_and_powers_survive_a_save() -> void:
	await _setup_bases()
	var vet := session.spawn_unit("al_hunter_tank", me, _at(-70))
	vet.set_rank(2)
	vet.gain_xp(123.0)
	var targets: Array = []
	for i in 3:
		targets.append(session.spawn_unit("fd_heavy_tank", enemy, Vector3(-10.0 + i * 4.0, 0, 0)))
	me.command_points = 5
	check_eq(session.issue(Command.power(me, "airstrike", Vector3(-6, 0, 0))), "", "airstrike called")
	await _run(1.0)
	var saved := session.save_state()
	check_eq(saved["_strikes"].size(), 1, "the airstrike on its way is in the save")
	var bytes := var_to_bytes(saved)
	saved = bytes_to_var(bytes)
	var after := {}
	await _run(8.0)
	for t in targets:
		after[t.entity_id] = t.health if is_instance_valid(t) and t.is_alive() else 0.0
	var vet_id := vet.entity_id
	var vet_xp := vet.xp
	session.queue_free()
	map.queue_free()
	await wait_frames(2)

	await _new_map()
	_new_session(GameSession.players_from_state(saved))
	session.effects.enabled = false
	await session.load_state(saved)
	check_eq(SaveCodec.diff(saved, session.save_state()), "", "loading and saving again gives the same save")
	var v := session.entity(vet_id) as Unit
	check(v != null and v.rank == 2 and v.xp == vet_xp, "rank and xp are restored")
	check(v._badge != null and v._badge.visible, "with the badge")
	var p := session.player_by_id(0)
	check_eq(p.command_points, 2, "command points are restored")
	check(p.power_cooldown("airstrike", session.sim_time) > 100.0, "and the cooldown")
	await _run(8.0)
	var same := true
	for id in after:
		var t := session.entity(id)
		var hp: float = t.health if t and t.is_alive() else 0.0
		if absf(hp - after[id]) > 0.001:
			same = false
	check(same, "the airstrike lands the same after loading")
	check(after.values().any(func(hp): return hp < GameData.unit("fd_heavy_tank")["health"]), "and it hit")
	await _teardown()


func test_ai_uses_its_powers() -> void:
	await _setup_bases(true)
	var kinds := func() -> int:
		var seen := {}
		for ai in session.ais:
			for id in ai.powers_used:
				seen[id] = true
		return seen.size()
	var t := await _run(900.0, func(): return session.ais.all(func(a): return a.powers_used.size() >= 1) and kinds.call() >= 2)
	for ai in session.ais:
		print("    %s AI: %d command points left, powers used at %d:%02d: %s" % [ai.player.faction_id, ai.player.command_points,
			int(t) / 60, int(t) % 60, ai.powers_used])
	for ai in session.ais:
		check(ai.powers_used.size() >= 1, "the %s AI uses its powers (%s)" % [ai.player.faction_id, ai.powers_used])
	var effects := {}
	for ai in session.ais:
		for id in ai.powers_used:
			effects[id] = true
	check(effects.size() >= 2, "more than one kind of power gets used (%s)" % [effects.keys()])
	await _teardown()
