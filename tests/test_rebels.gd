extends TestCase
## Module 27: the Rebels. Hijackers steal vehicles, tunnels move troops, the Black Market pays, no power needed.

const MAP_SCENE := "res://scenes/maps/desert_crossing.tscn"
const DT := GameSession.TICK

var map: GameMap
var session: GameSession
var me: Player
var enemy: Player
var my_faction := "rebels"
var enemy_faction := "federation"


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
	me = Player.new(0, "Me", my_faction, 0, true)
	enemy = Player.new(1, "Enemy", enemy_faction, 1)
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



# ------------------------------------------------------------------ hijacking

func test_hijacker_steals_a_vehicle() -> void:
	await _setup()
	session.effects.enabled = false
	var thief := session.spawn_unit("rb_hijacker", me, _at(-70))
	var tank := session.spawn_unit("fd_heavy_tank", enemy, _at(-58))
	tank.weapons.clear()                 # it shouldn't shoot the hijacker in this test
	tank.health = tank.max_health * 0.6
	tank.set_rank(1)
	var conscript := session.spawn_unit("fd_conscript", enemy, _at(-56, 70))
	conscript.weapons.clear()
	check(not session.can_hijack(thief, conscript), "infantry can't be hijacked")
	session.remove_quietly(conscript)     # the stolen tank would shoot it
	var my_alerts := _alerts(me)
	var their_alerts := _alerts(enemy)
	session.issue(Command.order(me, [thief], Order.Type.HIJACK, [tank.global_position], tank))
	var tank_id := tank.entity_id
	await _run(15.0, func(): return session.entity(tank_id) == null)
	check(session.entity(tank_id) == null and not is_instance_valid(thief) or not session.has_entity(thief), "hijacker and the old tank are gone")
	var mine := session.units_of(me).filter(func(u): return u.def_id == "fd_heavy_tank")
	check_eq(mine.size(), 1, "the tank is ours now")
	if mine.size() == 1:
		check(absf(mine[0].health - mine[0].max_health * 0.6) < 1.0, "with the same health")
		check_eq(mine[0].rank, 1, "and rank")
	check("vehicle_hijacked" in my_alerts and "vehicle_stolen" in their_alerts, "both sides are told")
	check_eq(enemy.units_lost, 1, "counts as a loss for them")
	await _teardown()


# ------------------------------------------------------------------ tunnels

func test_tunnel_network() -> void:
	await _setup()
	session.effects.enabled = false
	var a := session.spawn_building("rb_tunnel", me, _at(-75, 50))
	var b := session.spawn_building("rb_tunnel", me, _at(-40, 80))
	session.step(DT)
	await map.navigation_changed
	var squad: Array[Unit] = []
	for i in 4:
		squad.append(session.spawn_unit("rb_militia", me, _at(-70 + i * 1.5, 62)))
	squad[0].health = squad[0].max_health * 0.5
	squad[1].set_rank(2)
	var heli := session.spawn_unit("rb_technical", me, _at(-62, 66))
	session.issue(Command.order_all(me, squad, Order.Type.ENTER, a.global_position, a))
	await _run(20.0, func(): return me.tunnel.size() == 4)
	check_eq(me.tunnel.size(), 4, "all four went in")
	check(squad.all(func(u): return not is_instance_valid(u) or not session.has_entity(u)), "and left the map")
	await _run(12.0)
	check(me.tunnel.all(func(r): return r[1] >= 0.99), "they heal inside")
	check_eq(session.issue(Command.unload(me, b)), 4, "unload at the other tunnel")
	var out := session.units_of(me).filter(func(u): return u.def_id == "rb_militia")
	check_eq(out.size(), 4, "four came out")
	check(out.all(func(u): return u.global_position.distance_to(b.global_position) < 14.0), "at the far tunnel")
	check(out.any(func(u): return u.rank == 2), "ranks kept")
	check(me.tunnel.is_empty(), "the network is empty again")
	# capacity
	var crowd: Array[Unit] = []
	for i in 12:
		crowd.append(session.spawn_unit("rb_militia", me, _at(-72 + (i % 6) * 1.5, 58 + (i / 6) * 1.5)))
	session.issue(Command.order_all(me, crowd, Order.Type.ENTER, a.global_position, a))
	await _run(25.0)
	check_eq(me.tunnel.size(), session.tunnel_capacity(), "the network holds at most %d" % session.tunnel_capacity())
	# losing every tunnel loses whoever is inside
	var lost := me.units_lost
	a.die()
	b.die()
	await _run(2.0)
	check(me.tunnel.is_empty(), "with no tunnels left the network is lost")
	check_eq(me.units_lost - lost, session.tunnel_capacity(), "and counted as losses")
	heli.queue_free()
	await _teardown()


func test_black_market_income_and_no_power() -> void:
	await _setup()
	session.spawn_building("rb_hq", me, _at(-70, 40))
	var money := me.money
	await _run(10.0)
	check_eq(me.money, money, "no income without a Black Market")
	session.spawn_building("rb_black_market", me, _at(-50, 75))
	money = me.money
	await _run(10.0)
	var per_s := int(GameData.building("rb_black_market")["income"])
	check(absi(me.money - money - per_s * 10) <= per_s, "a Black Market pays %d a second (got %d in 10 s)" % [per_s, me.money - money])
	check(not session.is_low_power(me), "Rebels never run low on power")
	await _teardown()


func test_tunnel_contents_survive_a_save() -> void:
	await _setup()
	session.effects.enabled = false
	var t := session.spawn_building("rb_tunnel", me, _at(-70, 50))
	session.step(DT)
	await map.navigation_changed
	me.tunnel = [["rb_rpg_team", 0.5, 30.0, 1], ["rb_militia", 1.0, 0.0, 0]]
	var saved := session.save_state()
	saved = bytes_to_var(var_to_bytes(saved))
	var tid := t.entity_id
	session.queue_free()
	map.queue_free()
	await wait_frames(2)
	await _new_map()
	_new_session(GameSession.players_from_state(saved))
	await session.load_state(saved)
	check_eq(SaveCodec.diff(saved, session.save_state()), "", "loading and saving again gives the same save")
	var p := session.player_by_id(0)
	check_eq(p.tunnel.size(), 2, "tunnel contents restored")
	var out: Array = session.unload_tunnel(session.entity(tid))
	check_eq(out.size(), 2, "and they come out")
	await _teardown()


# ------------------------------------------------------------------ AI

func test_rebel_ai_builds_its_base_and_hijacks() -> void:
	await _setup_bases(true)
	var ai: AIPlayer = session.ais[0]
	await _run(540.0)
	var built := {}
	for b in session.buildings_of(me):
		built[b.def_id] = true
	for id in ["rb_barracks", "rb_refinery", "rb_war_factory", "rb_black_market", "rb_rocket_nest"]:
		check(built.has(id), "the Rebel AI built a %s" % id)
	check(ai.decisions.any(func(d): return "train hijacker" in d), "it trained hijackers")
	check(ai.decisions.any(func(d): return "wave" in d), "and attacked")
	print("    rebel AI decisions: ", ai.decisions.filter(func(d): return "hijack" in d or "wave" in d).slice(0, 8))
	await _teardown()
