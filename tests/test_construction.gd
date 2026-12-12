extends TestCase
## Module 10: buildings and construction. Goal: a full base can be built from just an HQ.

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
	session.effects.enabled = false


func _teardown() -> void:
	session.queue_free()
	map.queue_free()
	await wait_frames(2)


func _step(seconds: float) -> void:
	for i in int(ceil(seconds / DT)):
		session.step(DT)


## Place a building and wait until the navigation mesh has the footprint cut out.
func _build(id: String, owner: Player, x: float, z: float, yaw := 0.0, complete := true) -> Building:
	var b := session.spawn_building(id, owner, map.ground(Vector2(x, z)), yaw, complete)
	session.step(DT)
	await map.navigation_changed
	return b


const BASE := Vector2(-65, 65)


## HQ at our base (finished, footprint cut out) and a Builder next to it.
func _start_base() -> Unit:
	await _build("al_hq", me, BASE.x, BASE.y, PI * 0.75)
	return session.spawn_unit("al_builder", me, map.ground(BASE + Vector2(10, -10)))


## Run until `cond` is true or `limit` seconds pass. Returns the time taken.
func _until(cond: Callable, limit: float) -> float:
	var t := 0.0
	while t < limit and not cond.call():
		session.step(DT)
		t += DT
		if session._obstructions_dirty:
			session.step(DT)
			t += DT
			await map.navigation_changed
	return t


func _place(builder: Unit, id: String, near: Vector2) -> Building:
	var spot := session.find_building_spot(id, map.ground(near))
	check(spot != Vector3.INF, "found room for %s" % id)
	var b := session.place_building(builder, id, spot)
	check(b != null, "%s placed" % id)
	return b


func test_tech_requirements() -> void:
	await _setup()
	await _start_base()
	check_eq(session.build_problem(me, "al_power_plant"), "", "an HQ unlocks the Power Plant")
	check_eq(session.build_problem(me, "al_barracks"), "Needs Power Plant", "the Barracks needs a Power Plant")
	check_eq(session.build_problem(me, "fd_barracks"), "Not available", "can't build the other faction's buildings")
	await _build("al_power_plant", me, -45, 70)
	check_eq(session.build_problem(me, "al_barracks"), "", "with a Power Plant the Barracks is open")
	check_eq(session.build_problem(me, "al_war_factory"), "Needs Barracks, Oil Refinery", "the War Factory needs both")
	var site: Building = await _build("al_barracks", me, -45, 50, 0.0, false)
	site.start_construction()
	check_eq(session.build_problem(me, "al_missile_turret"), "Needs Barracks", "an unfinished building doesn't count")
	me.money = 100
	check_eq(session.build_problem(me, "al_power_plant"), "Not enough money", "money is checked")
	await _teardown()


func test_placement_rules() -> void:
	await _setup()
	await _start_base()
	check_eq(session.placement_problem("al_power_plant", map.ground(Vector2(-45, 70)), 0.0), "", "open flat ground is fine")
	check_eq(session.placement_problem("al_power_plant", map.ground(BASE + Vector2(3, 3)), 0.0), "Blocked by a building", "not on top of the HQ")
	var oil := session.oil_fields[0].position
	check_eq(session.placement_problem("al_power_plant", oil + Vector3(3, 0, 0), 0.0), "Too close to an oil field", "not on an oil field")
	var b := map.get_bounds()
	check_eq(session.placement_problem("al_power_plant", Vector3(b.end.x - 1, 0, 0), 0.0), "Outside the map", "not off the edge")
	var rocks := map.obstacles.filter(func(o): return o["kind"] != "oil_pump")
	check(not rocks.is_empty(), "(the map has props)")
	var rock: Vector2 = rocks[0]["pos"]
	check(session.placement_problem("al_power_plant", map.ground(rock), 0.0) != "", "not on rocks or props")
	var spot := session.find_building_spot("al_war_factory", map.ground(BASE))
	check(spot != Vector3.INF and session.placement_problem("al_war_factory", spot, 0.0) == "", "the spot finder finds a free spot")
	await _teardown()


func test_builder_constructs_a_building() -> void:
	await _setup()
	var builder: Unit = await _start_base()
	var money := me.money
	var site := _place(builder, "al_power_plant", BASE + Vector2(20, 5))
	check_eq(me.money, money - 600, "the cost is paid when the building is placed")
	check(not site.is_complete and site.health <= site.max_health * 0.11, "it starts as a construction site with little health")
	check_eq(builder.order.type, Order.Type.BUILD, "the Builder goes to build it")
	check_eq(session.power_of(me).x, 0, "no power until it's finished")
	var t := await _until(func(): return site.is_complete, 40.0)
	print("    power plant built in %.1f s (build time 12 s)" % t)
	check(site.is_complete, "the building gets finished")
	check(t >= 12.0 and t < 25.0, "it takes the build time plus the drive (%.1f s)" % t)
	check_eq(site.health, site.max_health, "finished at full health")
	check_eq(session.power_of(me).x, 10, "and now gives power")
	session.step(DT)
	check_eq(builder.order.type, Order.Type.NONE, "the Builder is free again")
	# a site whose builder left can be finished by another one
	var site2 := _place(builder, "al_barracks", BASE + Vector2(5, 20))
	_step(4.0)
	builder.give_order(Order.make(Order.Type.STOP))
	var p := site2.build_progress
	_step(2.0)
	check(site2.build_progress == p, "construction pauses without a Builder")
	builder.give_order(Order.make(Order.Type.BUILD, site2.global_position, site2))
	await _until(func(): return site2.is_complete, 30.0)
	check(site2.is_complete, "and goes on when one comes back")
	await _teardown()


func test_production_queue_and_rally_point() -> void:
	await _setup()
	await _start_base()
	await _build("al_power_plant", me, -45, 70)
	var rax: Building = await _build("al_barracks", me, -50, 48, PI * 0.75)
	var money := me.money
	check_eq(session.queue_unit(rax, "al_marine"), "", "queue a Marine")
	check_eq(session.queue_unit(rax, "al_marine"), "", "and another")
	check_eq(session.queue_unit(rax, "al_hunter_tank"), "Not built here", "tanks come from the War Factory")
	check_eq(me.money, money - 300, "units are paid for when queued")
	check(session.cancel_unit(rax), "cancel the last one")
	check_eq(me.money, money - 150, "cancelling gives the money back")
	rax.rally_point = map.ground(Vector2(-30, 40))
	var produced: Array = []
	rax.unit_produced.connect(func(_b, u): produced.append(u))
	var t := await _until(func(): return produced.size() >= 1, 20.0)
	check_eq(produced.size(), 1, "the Marine comes out")
	check(absf(t - 5.0) < 0.5, "after its build time (%.1f s of 5)" % t)
	var marine: Unit = produced[0]
	check(not rax.contains_point(marine.global_position), "outside the building")
	await _until(func(): return not marine.is_moving(), 20.0)
	check(marine.global_position.distance_to(rax.rally_point) < 3.0, "and walks to the rally point")
	for i in Building.QUEUE_LIMIT:
		session.queue_unit(rax, "al_marine")
	check_eq(session.production_problem(rax, "al_marine"), "Queue full", "queues have a limit")
	await _teardown()


func test_low_power_slows_production() -> void:
	await _setup()
	await _start_base()
	var wf: Building = await _build("al_war_factory", me, -40, 60, PI * 0.75)
	check(session.is_low_power(me), "a War Factory without a Power Plant is low on power")
	var produced: Array = []
	wf.unit_produced.connect(func(_b, u): produced.append(u))
	session.queue_unit(wf, "al_hunter_tank")
	var t := await _until(func(): return produced.size() >= 1, 40.0)
	check(absf(t - 24.0) < 1.0, "production runs at half speed (%.1f s instead of 12)" % t)
	await _teardown()


func test_repair_costs_money() -> void:
	await _setup()
	var builder: Unit = await _start_base()
	var hq: Building = session.buildings_of(me, "hq")[0]
	hq.take_damage(1500)
	var money := me.money
	builder.give_order(Order.make(Order.Type.REPAIR, hq.global_position, hq))
	var t := await _until(func(): return hq.health >= hq.max_health, 60.0)
	check_eq(hq.health, hq.max_health, "the Builder repairs the HQ to full")
	print("    repaired 1500 hp in %.1f s for $%d" % [t, money - me.money])
	check(money - me.money >= 250 and money - me.money <= 310, "repairs cost money (30%% of the cost for full health: $%d)" % (money - me.money))
	session.step(DT)
	check_eq(builder.order.type, Order.Type.NONE, "the Builder stops when it's done")
	await _teardown()


func test_defenses_shoot_enemies() -> void:
	await _setup()
	await _start_base()
	var turret: Building = await _build("al_missile_turret", me, -45, 55)
	await _build("al_power_plant", me, -45, 72)
	var heli := session.spawn_unit("fd_attack_helicopter", enemy, map.ground(Vector2(-45, 40))) if not GameData.unit("fd_attack_helicopter").is_empty() else null
	var tank := session.spawn_unit("fd_heavy_tank", enemy, map.ground(Vector2(-30, 55)))
	_step(4.0)
	check(tank.health < tank.max_health, "the turret shoots ground units in range")
	check(turret.weapons[0].shots_fired > 0, "(it fired %d missiles)" % turret.weapons[0].shots_fired)
	if heli:
		check(heli.health < heli.max_health, "and aircraft")
	await _teardown()


func test_low_power_switches_off_defenses() -> void:
	await _setup()
	await _start_base()
	var turret: Building = await _build("al_missile_turret", me, -45, 55)
	check(session.is_low_power(me), "no Power Plant: low power")
	session.spawn_unit("fd_heavy_tank", enemy, map.ground(Vector2(-30, 55)))
	_step(3.0)
	check_eq(turret.weapons[0].shots_fired, 0, "the turret is off")
	await _teardown()


func test_selling_refunds() -> void:
	await _setup()
	await _start_base()
	var pp: Building = await _build("al_power_plant", me, -45, 70)
	var money := me.money
	check_eq(session.sell(pp), 300, "selling gives back half the cost")
	check_eq(me.money, money + 300, "money goes up")
	check(not pp.is_alive(), "the building is gone")
	await _teardown()


## Done when: a full base can be built from just an HQ.
func test_full_base_from_just_an_hq() -> void:
	await _setup()
	var builder: Unit = await _start_base()
	var order := ["al_power_plant", "al_refinery", "al_barracks", "al_war_factory", "al_power_plant", "al_helipad", "al_missile_turret"]
	var t_total := 0.0
	for id in order:
		await _until(func(): return session.build_problem(me, id) == "", 120.0)
		var b := _place(builder, id, BASE + Vector2(18, -18))
		if b == null:
			break
		t_total += await _until(func(): return b.is_complete, 90.0)
		check(b.is_complete, "%s finished" % id)
	check(me.income_total > 0, "the Refinery's truck paid for part of it ($%d from oil)" % me.income_total)
	me.money += 10000      # now check every production building works
	var trained := {}
	for b in session.buildings_of(me, "", true):
		for d in GameData.units_built_at(b.def_id):
			if session.queue_unit(b, d["id"]) == "":
				trained[d["id"]] = false
	for b in session.buildings_of(me, "", true):
		b.unit_produced.connect(func(_b, u): trained[u.def_id] = true)
	await _until(func(): return trained.values().all(func(v): return v), 120.0)
	print("    base built in %.0f s; trained %s; money left $%d" % [t_total, trained.keys(), me.money])
	for id in ["al_marine", "al_missile_trooper", "al_hunter_tank", "al_rocket_artillery", "al_attack_helicopter", "al_builder"]:
		check(trained.get(id, false), "the base can train a %s" % GameData.unit(id)["name"])
	await _teardown()
