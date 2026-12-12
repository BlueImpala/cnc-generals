extends TestCase
## Module 9: economy. Goal: money goes up from harvesting and spending works.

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


func _trucks(p: Player) -> Array[Unit]:
	var out: Array[Unit] = []
	for u in session.units_of(p):
		if u.harvester:
			out.append(u)
	return out


func test_starting_money_and_spending() -> void:
	await _setup()
	check_eq(me.money, 5000, "players start with the money from rules.json")
	check(me.spend(800), "can spend what we have")
	check_eq(me.money, 4200, "money goes down")
	check(not me.spend(99999), "can't spend more than we have")
	check_eq(me.money, 4200, "a failed purchase takes nothing")
	me.earn(100)
	check_eq(me.money, 4300, "earning adds money")
	check_eq(me.income_total, 100, "oil income is counted")
	await _teardown()


func test_refinery_truck_harvests_and_money_goes_up() -> void:
	await _setup()
	var ref: Building = await _build("al_refinery", me, -70, 52)
	var trucks := _trucks(me)
	check_eq(trucks.size(), 1, "a refinery comes with a free Oil Truck")
	var truck := trucks[0]
	check_eq(truck.order.type, Order.Type.HARVEST, "the truck starts harvesting by itself")
	var field := truck.harvester.field
	check(field != null and field.position.distance_to(map.ground(Vector2(-82, 40))) < 1.0, "at the nearest oil field")
	var steps := {}
	var money0 := me.money
	var t := 0.0
	while t < 90.0 and truck.harvester.trips < 3:
		session.step(DT)
		t += DT
		steps[truck.harvester.step_name()] = true
	print("    3 loads delivered in %.1f s" % t)
	check_eq(truck.harvester.trips, 3, "truck made 3 trips in 90 s")
	check_eq(me.money - money0, 300, "each load pays 100")
	check_eq(field.amount, field.start_amount - 300, "the field lost the oil that was sold")
	for s in ["to field", "pumping", "to refinery", "unloading"]:
		check(steps.has(s), "truck went through '%s'" % s)
	check(ref.surface_distance(truck.global_position) >= 0.0, "(refinery still standing)")
	await _teardown()


func test_empty_field_sends_truck_to_the_next_one() -> void:
	await _setup()
	await _build("al_refinery", me, -70, 52)
	var truck := _trucks(me)[0]
	var first := truck.harvester.field
	first.amount = 150
	var t := 0.0
	while t < 120.0 and truck.harvester.trips < 3:
		session.step(DT)
		t += DT
	check(first.is_empty(), "the first field ran dry")
	check(truck.harvester.field != first and not truck.harvester.field.is_empty(), "the truck moved on to another field")
	check_eq(truck.harvester.trips, 3, "and kept delivering (%d trips)" % truck.harvester.trips)
	await _teardown()


func test_truck_waits_without_refinery() -> void:
	await _setup()
	var truck := session.spawn_unit("al_oil_truck", me, map.ground(Vector2(-75, 45)))
	truck.give_order(Order.make(Order.Type.HARVEST, map.ground(Vector2(-82, 40))))
	_step(15.0)
	check_eq(truck.harvester.cargo, 100, "truck filled up")
	check_eq(truck.harvester.step, Harvester.Step.WAITING, "and waits: no refinery to unload at")
	var money0 := me.money
	await _build("al_refinery", me, -70, 52)
	var t := 0.0
	while t < 30.0 and me.money - money0 < 100:
		session.step(DT)
		t += DT
	check(me.money - money0 >= 100, "once a refinery exists the waiting load is delivered")
	await _teardown()


func test_power() -> void:
	await _setup()
	await _build("al_hq", me, -65, 65)
	check_eq(session.power_of(me), Vector2i(0, 0), "HQ uses no power")
	await _build("al_power_plant", me, -50, 72)
	await _build("al_barracks", me, -78, 52)
	check_eq(session.power_of(me), Vector2i(10, 1), "power plant +10, barracks -1")
	check(not session.is_low_power(me), "enough power")
	var unfinished: Building = await _build("al_war_factory", me, -50, 52, 0.0, false)
	check_eq(session.power_of(me), Vector2i(10, 1), "unfinished buildings use no power")
	session.building_completed(unfinished)
	check_eq(session.power_of(me), Vector2i(10, 4), "war factory -3 once complete")
	for i in 3:
		await _build("al_helipad", me, -80 + i * 11, 80)
	check_eq(session.power_of(me).y, 10, "helipads -2 each")
	check(not session.is_low_power(me), "exactly enough is not low")
	await _build("al_missile_turret", me, -50, 85)
	check(session.is_low_power(me), "using more than produced is low power")
	await _teardown()


func test_buildings_block_movement() -> void:
	await _setup()
	var a := map.ground(Vector2(-77, 62))
	var b_pos := map.ground(Vector2(-53, 62))
	var straight := map.find_path(a, b_pos)
	var tank := session.spawn_unit("al_hunter_tank", me, map.ground(Vector2(-65, 62)))     # stands where the building goes
	var hq: Building = await _build("al_hq", me, -65, 62)
	check(not map.is_walkable(-65, 62), "the footprint is no longer walkable")
	var path := map.find_path(a, b_pos)
	var inside := 0
	for i in range(1, path.size()):
		for k in 10:
			if hq.contains_point(path[i - 1].lerp(path[i], k / 10.0), -0.3):
				inside += 1
	check_eq(inside, 0, "paths go around the building")
	check(straight.size() <= path.size(), "(the route bends around it)")
	_step(1.0)
	check(hq.surface_distance(tank.global_position) > 0.5, "a unit standing on the spot is pushed out")
	hq.die()
	session.step(DT)
	await map.navigation_changed
	check(map.is_walkable(-65, 62), "a destroyed building frees the ground")
	await _teardown()


func test_oil_field_pump_stops_when_empty() -> void:
	await _setup()
	var f := session.oil_fields[0]
	check(session.oil_fields.size() == 7 and f.amount == 10000, "7 oil fields with 10000 oil each")
	var arm := ModelUtils.part(f.node, "PumpArm")
	var b0 := arm.transform.basis
	_step(0.5)
	check(not arm.transform.basis.is_equal_approx(b0), "pump jack moves while there is oil")
	f.amount = 0
	var b1 := arm.transform.basis
	_step(0.5)
	check(arm.transform.basis.is_equal_approx(b1), "and stops when the field is empty")
	await _teardown()
