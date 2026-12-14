extends TestCase
## Module 31: fog of war. Goal: you can't see the enemy until you scout, and the AI still beats an idle player.
## Also: explored ground and last-seen buildings are remembered, units only shoot at what their team sees,
## computer players only know what their team knows, the fog is saved and replays stay in sync, the online
## host sends each team only what it knows, and the game scene shows it (terrain, hidden enemies, minimap).

const MAP_SCENE := "res://scenes/maps/desert_crossing.tscn"
const DT := 1.0 / 30.0

var map: GameMap
var session: GameSession
var me: Player
var cpu: Player


func _setup(with_bases := true) -> void:
	map = (load(MAP_SCENE) as PackedScene).instantiate() as GameMap
	tree.root.add_child(map)
	while not map.is_navigation_ready:
		await tree.process_frame
	await tree.physics_frame
	session = GameSession.new()
	session.set_physics_process(false)
	tree.root.add_child(session)
	me = Player.new(0, "Me", "alliance", 0, true)
	cpu = Player.new(1, "CPU", "federation", 1)
	var players: Array[Player] = [me, cpu]
	session.setup(map, players)
	session.effects.enabled = false
	if with_bases:
		var starts := map.get_start_positions()
		for i in 2:
			var p := session.players[i]
			var toward := (-starts[i]).normalized()
			for bid in GameData.faction(p.faction_id)["start_buildings"]:
				session.spawn_building(bid, p, starts[i], atan2(toward.x, toward.z))
			for uid in GameData.faction(p.faction_id)["start_units"]:
				session.spawn_unit(uid, p, starts[i] + toward * 10.0)
	session.enable_fog()
	await session.settle_navigation()


func _teardown() -> void:
	if is_instance_valid(session):
		session.queue_free()
	if is_instance_valid(map):
		map.queue_free()
	await wait_frames(2)


func _run(seconds: float, stop := Callable()) -> float:
	var end := session.tick + int(seconds / DT)
	var start := session.tick
	while session.tick < end:
		if session.can_step():
			session.step(DT)
		else:
			await tree.physics_frame
		if stop.is_valid() and session.tick % 30 == 0 and stop.call():
			break
	return (session.tick - start) * DT


func _at(x: float, z: float) -> Vector3:
	return map.closest_walkable(Vector3(x, 0, z))


func test_you_cant_see_the_enemy_until_you_scout() -> void:
	await _setup()
	var fog := session.fog
	var starts := map.get_start_positions()
	var their_hq: Building = session.buildings_of(cpu)[0]
	check(fog.sees(0, starts[0]) and fog.knows(0, session.buildings_of(me)[0]), "you see your own base")
	check(not fog.sees(0, starts[1]) and not fog.knows(0, their_hq), "but not the enemy's")
	check(not fog.is_explored(0, Vector3.ZERO), "the middle of the map is unexplored")
	# a scout drives over
	var scout := session.spawn_unit("al_hunter_tank", me, _at(starts[1].x * 0.6, starts[1].z * 0.6))
	scout.give_order(Order.make(Order.Type.MOVE, _at(starts[1].x * 0.75, starts[1].z * 0.75)))
	await _run(10.0, func(): return fog.knows(0, their_hq))
	check(fog.knows(0, their_hq) and fog.sees(0, their_hq.global_position), "scouting finds the enemy HQ")
	check(fog.is_explored(0, scout.global_position), "and explores the ground on the way")
	# the scout leaves (removed): the ground stays explored, the HQ is remembered, units in the open are not
	var guard := session.spawn_unit("fd_conscript", cpu, _at(starts[1].x * 0.8, starts[1].z * 0.8))
	await _run(0.5)
	var saw_guard := fog.knows(0, guard)
	session.remove_quietly(scout)
	await _run(0.5)
	check(saw_guard and not fog.knows(0, guard), "an enemy unit disappears into the fog when no one sees it")
	check(fog.knows(0, their_hq) and not fog.sees(0, their_hq.global_position), "the HQ is remembered where it was seen")
	check(fog.is_explored(0, their_hq.global_position), "and its ground stays explored")
	# the enemy can't see us either, but a recon sweep lights up an area for a while
	check(not fog.sees(1, starts[0]), "the enemy doesn't see your base")
	cpu.command_points = 5
	check_eq(session.use_power(cpu, "recon_sweep", starts[0]), "", "the enemy uses a recon sweep on your base")
	await _run(0.5)
	check(fog.sees(1, starts[0]), "which lets them see it")
	await _run(21.0)
	check(not fog.sees(1, starts[0]), "for 20 seconds")
	await _teardown()


func test_units_only_shoot_what_their_team_sees() -> void:
	await _setup(false)
	var arty := session.spawn_unit("al_rocket_artillery", me, _at(-40, 40))
	var target := session.spawn_unit("fd_heavy_tank", cpu, _at(-40 + 30, 40 - 15))     # in range, out of sight
	check(arty.attack_range() > arty.sight and arty.global_position.distance_to(target.global_position) < arty.attack_range(),
		"the target is in the artillery's range but out of its sight")
	await _run(4.0)
	check_eq(target.health, target.max_health, "no one sees it: no shot")
	var spotter := session.spawn_unit("al_marine", me, _at(-40 + 22, 40 - 10))
	spotter.give_order(Order.make(Order.Type.STOP, spotter.global_position))
	await _run(10.0, func(): return target.health < target.max_health)
	check(target.health < target.max_health, "a teammate spots it: the artillery fires")
	await _teardown()


func test_ai_knows_only_what_its_team_sees_and_still_wins() -> void:
	await _setup()
	var ai := session.add_ai(cpu, "normal")
	check(ai.attack_target() == null, "at the start the computer knows of no enemy")
	var sp := ai.scout_point()
	check(sp.distance_to(map.get_start_positions()[0]) < 1.0, "so it would look for you at the other start")
	var t0 := Time.get_ticks_msec()
	var t := await _run(1200.0, func(): return session.buildings_of(me).is_empty())
	print("    idle player lost everything after %d:%02d game time (%.0f s real), fog on" % [int(t) / 60, int(t) % 60, (Time.get_ticks_msec() - t0) / 1000.0])
	var waves := ai.decisions.filter(func(l): return l.contains("wave"))
	print("      ", waves.slice(0, 3))
	check(waves.size() > 0 and waves[0].contains("scouting"), "its first wave goes scouting")
	check(session.buildings_of(me).is_empty(), "and the AI still destroys the idle player's base")
	check(t < 1200.0, "within 20 minutes")
	await _teardown()


## On a four-start map, a start seen empty once is crossed off: scouting moves on to the next one instead of
## swinging back and forth between two empty corners (found by the Module 32 balance runs).
func test_scouting_crosses_off_empty_starts() -> void:
	map = (load("res://scenes/maps/four_corners.tscn") as PackedScene).instantiate() as GameMap
	tree.root.add_child(map)
	while not map.is_navigation_ready:
		await tree.process_frame
	await tree.physics_frame
	session = GameSession.new()
	session.set_physics_process(false)
	tree.root.add_child(session)
	me = Player.new(0, "Me", "alliance", 0, true)
	cpu = Player.new(1, "CPU", "federation", 1)
	var players: Array[Player] = [me, cpu]
	session.setup(map, players)
	session.effects.enabled = false
	var starts := map.get_start_positions()
	session.spawn_building("al_hq", me, starts[2])
	session.spawn_building(GameData.faction("federation")["start_buildings"][0], cpu, starts[0])
	session.enable_fog()
	await session.settle_navigation()
	var ai := session.add_ai(cpu, "normal")
	var first := ai.scout_point()
	check(first.distance_to(starts[2]) > 1.0 and first.distance_to(starts[0]) > 1.0, "it first looks at a nearer empty corner")
	# a scout has a look (revealed for a moment), then the corner is out of sight again
	session.fog.reveal(cpu.team, first, 20.0, session.sim_time + 0.5)
	await _run(2.0)
	check(not session.fog.sees(cpu.team, first) and session.fog.is_explored(cpu.team, first), "seen once, now out of sight")
	var second := ai.scout_point()
	check(second.distance_to(first) > 1.0, "the empty corner is crossed off")
	session.fog.reveal(cpu.team, second, 20.0, session.sim_time + 0.5)
	await _run(2.0)
	if second.distance_to(starts[2]) > 1.0:
		check(ai.scout_point().distance_to(starts[2]) < 1.0, "with both empty corners crossed off, it goes for your start")
	await _teardown()


func test_fog_is_saved_and_replays_stay_in_sync() -> void:
	await _setup()
	session.add_ai(me, "hard")
	session.add_ai(cpu, "normal")
	session.check_victory = true
	session.begin_recording()
	await _run(240.0)
	var explored_before: PackedByteArray = session.fog.explored[0].duplicate()
	var seen_before: Dictionary = session.fog.seen_buildings[0].duplicate()
	var state := session.save_state()
	check(not state["fog"].is_empty(), "the fog is saved")
	var replay := session.make_replay({"map": MAP_SCENE})
	var end_hash := session.sync_hash()
	var end_tick := session.tick
	# load the saved game into a fresh session
	session.queue_free()
	await wait_frames(2)
	session = GameSession.new()
	session.set_physics_process(false)
	tree.root.add_child(session)
	session.setup(map, GameSession.players_from_state(state))
	session.effects.enabled = false
	await session.load_state(state)
	check(session.fog != null, "loading turns the fog on")
	var diff := 0
	for i in explored_before.size():
		if session.fog.explored[0][i] != explored_before[i]: diff += 1
	print("    explored cells differing: ", diff, " of ", explored_before.size(), " before=", explored_before.count(1), " after=", session.fog.explored[0].count(1))
	check(session.fog.explored[0] == explored_before, "with the same explored ground")
	check_eq(session.fog.seen_buildings[0].keys(), seen_before.keys(), "and the same remembered buildings")
	session.queue_free()
	await wait_frames(2)
	# the replay (the computer players' choices depend on what they see)
	session = GameSession.new()
	session.set_physics_process(false)
	tree.root.add_child(session)
	session.setup(map, GameSession.players_from_replay(replay))
	session.effects.enabled = false
	await session.start_replay(replay)
	await _run(end_tick / 30.0 + 2.0, func(): return session.replay_speed == 0)
	check_eq(session.replay_desync_tick, -1, "the replay stays in sync with the fog on")
	check(session.tick == end_tick and session.sync_hash() == end_hash, "to the same end")
	await _teardown()


func test_host_sends_each_team_only_what_it_knows() -> void:
	await _setup()
	var their_hq: Building = session.buildings_of(cpu)[0]
	var tank := session.spawn_unit("fd_heavy_tank", cpu, _at(0, 0))
	await _run(0.5)
	var c0 := {}
	var c1 := {}
	var d0 := session.net_delta(c0, 0, true)
	var d1 := session.net_delta(c1, 1, true)
	check(not d0["e"].has(their_hq.entity_id) and not d0["e"].has(tank.entity_id), "team 0 isn't sent the enemy's things")
	check(d0["e"].has(session.buildings_of(me)[0].entity_id), "only its own")
	check(d1["e"].has(their_hq.entity_id) and d1["e"].has(tank.entity_id), "team 1 gets its own")
	var spotter := session.spawn_unit("al_marine", me, _at(8, 8))
	await _run(0.5)
	d0 = session.net_delta(c0, 0, true)
	check(d0["e"].has(tank.entity_id) and d0["e"][tank.entity_id].has("k"), "once seen, the tank is sent in full")
	session.remove_quietly(spotter)
	await _run(0.5)
	d0 = session.net_delta(c0, 0, true)
	check(tank.entity_id in d0["gone"], "and when no longer seen, as gone")
	var st := session.state_for_team(0)
	check(not st["entities"].any(func(e): return e["id"] == tank.entity_id or e["id"] == their_hq.entity_id),
		"a full game for team 0 leaves out what it doesn't know")
	await _teardown()


func test_fog_in_the_game() -> void:
	Game.settings["fog"] = true
	Game.start_skirmish({"faction": "alliance", "map": MAP_SCENE, "others": []})
	await wait_frames(3)
	var game: Node = tree.current_scene
	var s: GameSession = game.session
	while s.buildings_of(s.players[1]).is_empty():
		await tree.process_frame
	await wait_frames(3)
	check(s.fog != null and game.fog_view != null, "a skirmish has fog of war")
	check(s.map.terrain_material.get_shader_parameter("has_fog"), "the terrain shows it")
	var their_hq: Building = s.buildings_of(s.players[1])[0]
	check(not their_hq.visible, "the enemy HQ is hidden")
	check(s.buildings_of(s.players[0])[0].visible, "yours isn't")
	check(game.selection.pick(game.camera.unproject_position(their_hq.center())) != their_hq, "a hidden enemy can't be picked")
	Game.to_menu()
	await wait_frames(3)
	Game.settings["fog"] = false
	Game.start_skirmish({"faction": "alliance", "map": MAP_SCENE, "others": []})
	await wait_frames(3)
	check(tree.current_scene.session.fog == null, "and it can be turned off")
	Game.settings["fog"] = true
	Game.to_menu()
	await wait_frames(3)
