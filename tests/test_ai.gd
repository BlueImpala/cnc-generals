extends TestCase
## Module 12: AI opponent. Goal: the AI beats an idle player.

const MAP_SCENE := "res://scenes/maps/desert_crossing.tscn"
const DT := 1.0 / 30.0

var map: GameMap
var session: GameSession
var me: Player
var cpu: Player


var factions := ["alliance", "federation"]


func _setup() -> void:
	map = (load(MAP_SCENE) as PackedScene).instantiate() as GameMap
	tree.root.add_child(map)
	while not map.is_navigation_ready:
		await tree.process_frame
	await tree.physics_frame
	session = GameSession.new()
	session.set_physics_process(false)
	tree.root.add_child(session)
	me = Player.new(0, "Me", factions[0], 0, true)
	cpu = Player.new(1, "CPU", factions[1], 1)
	var players: Array[Player] = [me, cpu]
	session.setup(map, players)
	session.effects.enabled = false
	var starts := map.get_start_positions()
	for i in 2:
		var p := session.players[i]
		var toward := (-starts[i]).normalized()
		for bid in GameData.faction(p.faction_id)["start_buildings"]:
			session.spawn_building(bid, p, starts[i], atan2(toward.x, toward.z))
		for uid in GameData.faction(p.faction_id)["start_units"]:
			session.spawn_unit(uid, p, starts[i] + toward * 10.0)
	session.step(DT)
	await map.navigation_changed


func _teardown() -> void:
	session.queue_free()
	map.queue_free()
	await wait_frames(2)


## Run the game for `seconds` (or until `stop` is true), letting navigation rebuilds finish.
func _run(seconds: float, stop := Callable()) -> float:
	var t := 0.0
	while t < seconds:
		session.step(DT)
		t += DT
		if session._obstructions_dirty:
			session.step(DT)
			t += DT
			await map.navigation_changed
		if stop.is_valid() and int(t / DT) % 30 == 0 and stop.call():
			break
	return t


func _alive_buildings(p: Player) -> int:
	return session.buildings_of(p).size()


func test_ai_beats_an_idle_player() -> void:
	await _setup()
	var ai := session.add_ai(cpu, "normal")
	var t0 := Time.get_ticks_msec()
	var t := await _run(900.0, func(): return _alive_buildings(me) == 0)
	print("    idle player lost everything after %d:%02d game time (%.0f s real)" % [int(t) / 60, int(t) % 60, (Time.get_ticks_msec() - t0) / 1000.0])
	for line in ai.decisions:
		print("      ", line)
	check_eq(_alive_buildings(me), 0, "the AI destroys the idle player's base")
	check(t < 900.0, "within 15 minutes")
	await _teardown()


func _complete(p: Player, id: String) -> int:
	return session.buildings_of(p, "", true).filter(func(b): return b.def_id == id).size()


func test_ai_builds_a_working_base() -> void:
	await _setup()
	var ai := session.add_ai(cpu, "normal")
	await _run(240.0)
	for id in ["fd_power_plant", "fd_refinery", "fd_barracks", "fd_war_factory"]:
		check(_complete(cpu, id) >= 1, "has a %s after 4 minutes" % GameData.building(id)["name"])
	check(not session.is_low_power(cpu), "keeps its power up (%s)" % session.power_of(cpu))
	var trucks := session.units_of(cpu).filter(func(u): return u.harvester != null)
	check(trucks.size() >= 2, "runs %d Oil Trucks" % trucks.size())
	check(trucks.all(func(u): return u.order.type == Order.Type.HARVEST), "all of them harvesting")
	check(cpu.income_total >= 1500, "and earns from oil ($%d)" % cpu.income_total)
	check(ai.army().size() >= 4, "and trains an army (%d units)" % ai.army().size())
	var kinds := {}
	for u in ai.army():
		kinds[u.def_id] = true
	check(kinds.size() >= 3, "a mixed one (%s)" % [kinds.keys()])
	await _teardown()


func test_ai_attacks_in_waves() -> void:
	await _setup()
	var ai := session.add_ai(cpu, "normal")
	var first: float = ai.settings["first_wave"]
	await _run(first - 5.0)
	check_eq(ai.waves_sent, 0, "no attack before %d s" % first)
	await _run(90.0, func(): return ai.waves_sent > 0)
	check_eq(ai.waves_sent, 1, "the first wave goes out")
	check(ai.wave_units.size() >= ai.settings["wave"], "with at least %d units (%d)" % [ai.settings["wave"], ai.wave_units.size()])
	check(ai.wave_units.all(func(u): return u.order.type == Order.Type.ATTACK_MOVE), "attack-moving")
	check(ai.wave_size() > ai.settings["wave"], "later waves are bigger (%d)" % ai.wave_size())
	await _teardown()


func test_ai_defends_its_base() -> void:
	await _setup()
	var ai := session.add_ai(cpu, "normal")
	await _run(200.0)
	var home := ai.hq().global_position
	var raiders: Array[Unit] = []
	for i in 4:
		raiders.append(session.spawn_unit("al_marine", me, session.map.closest_walkable(home + (-home).normalized() * 30.0 + Vector3(i * 2, 0, 0))))
	await _run(3.0)
	check(ai.defending or ai.decisions.any(func(d): return d.contains("defend")), "the AI notices raiders in its base")
	await _run(40.0, func(): return raiders.all(func(u): return not u.is_alive()))
	check(raiders.all(func(u): return not u.is_alive()), "and kills them")
	await _run(3.0)
	check(not ai.defending, "then stands down")
	await _teardown()


func test_ai_rebuilds_lost_buildings() -> void:
	await _setup()
	var ai := session.add_ai(cpu, "normal")
	await _run(120.0)
	var rax := session.buildings_of(cpu, "", true).filter(func(b): return b.def_id == "fd_barracks")
	check(not rax.is_empty(), "(has a Barracks)")
	rax[0].die()
	await _run(1.0)
	check_eq(_complete(cpu, "fd_barracks"), 0, "(Barracks destroyed)")
	await _run(60.0, func(): return _complete(cpu, "fd_barracks") >= 1)
	check(_complete(cpu, "fd_barracks") >= 1, "the AI builds a new Barracks")
	var builder := session.units_of(cpu).filter(func(u): return u.has_ability("build"))
	builder[0].die()
	await _run(45.0, func(): return session.units_of(cpu).any(func(u): return u.has_ability("build") and u.is_alive()))
	check(session.units_of(cpu).any(func(u): return u.has_ability("build") and u.is_alive()), "and trains a new Builder when it loses its own")
	if not session.units_of(cpu).any(func(u): return u.has_ability("build")):
		print("      money $%d, HQ queue %s, last: %s" % [cpu.money, ai.hq().queue, ai.decisions.slice(-5)])
	check(ai.decisions.size() > 0, "(%d decisions)" % ai.decisions.size())
	await _teardown()


func test_difficulty_levels() -> void:
	var results := {}
	for level in ["easy", "hard"]:
		await _setup()
		var ai := session.add_ai(cpu, level)
		await _run(300.0)
		results[level] = {"waves": ai.waves_sent, "army": ai.army().size() + ai.wave_units.size(),
			"trucks": session.units_of(cpu).filter(func(u): return u.harvester != null).size(), "income": cpu.income_total}
		print("    %s after 5 min: %s" % [level, results[level]])
		await _teardown()
	check(results["easy"]["waves"] == 0 and results["hard"]["waves"] >= 1, "Hard attacks within 5 minutes, Easy doesn't yet")
	check(results["hard"]["trucks"] > results["easy"]["trucks"], "Hard runs more trucks")
	check(results["hard"]["income"] > results["easy"]["income"], "and earns more")


func test_alliance_ai_beats_an_idle_player_too() -> void:
	factions = ["federation", "alliance"]
	await _setup()
	var ai := session.add_ai(cpu, "normal")
	var t := await _run(900.0, func(): return _alive_buildings(me) == 0)
	factions = ["alliance", "federation"]
	print("    Alliance AI won in %d:%02d; %s" % [int(t) / 60, int(t) % 60, ai.decisions.filter(func(d): return d.contains("helipad") or d.contains("wave"))])
	check_eq(_alive_buildings(me), 0, "the Alliance AI destroys an idle Federation base")
	await _teardown()
