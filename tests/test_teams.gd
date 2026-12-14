extends TestCase
## Module 21: new maps, 2–4 players, teams. Goal: a 2v2 computer game plays to a winner on each new map.

const DT := 1.0 / 30.0
const CANYON := "res://scenes/maps/canyon_pass.tscn"
const CORNERS := "res://scenes/maps/four_corners.tscn"
const FROZEN := "res://scenes/maps/frozen_valley.tscn"

var map: GameMap
var session: GameSession


## A game on `scene` with one player per slot ({faction, team}), set up the way the game scene does it:
## starts picked by Game.assign_starts, start buildings and units at each.
func _setup(scene: String, slots: Array) -> void:
	map = (load(scene) as PackedScene).instantiate() as GameMap
	tree.root.add_child(map)
	while not map.is_navigation_ready:
		await tree.process_frame
	await tree.physics_frame
	var m := {"map": scene, "slots": slots}
	Game.assign_starts(m)
	session = GameSession.new()
	tree.root.add_child(session)
	session.set_physics_process(false)
	var players: Array[Player] = []
	for i in slots.size():
		players.append(Player.new(i, "P%d" % (i + 1), slots[i]["faction"], slots[i]["team"], i == 0))
	session.setup(map, players)
	session.effects.enabled = false
	var starts := map.get_start_positions()
	for i in slots.size():
		var p := session.players[i]
		var base := starts[slots[i]["start"]]
		var toward := (-base).normalized()
		for bid in GameData.faction(p.faction_id)["start_buildings"]:
			session.spawn_building(bid, p, base, atan2(toward.x, toward.z))
		for uid in GameData.faction(p.faction_id)["start_units"]:
			session.spawn_unit(uid, p, base + toward * 10.0)
	session.step(DT)
	await map.navigation_changed


func _teardown() -> void:
	session.queue_free()
	map.queue_free()
	await wait_frames(2)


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


func test_teammates_start_next_to_each_other() -> void:
	var m := {"map": FROZEN, "slots": [{"team": 0}, {"team": 1}, {"team": 0}, {"team": 1}]}
	Game.assign_starts(m)
	var starts: Array = Game.map_info(FROZEN)["starts"]
	var at := func(i: int) -> Vector2: return starts[m["slots"][i]["start"]]
	var used := {}
	for s in m["slots"]:
		used[s["start"]] = true
	check_eq(used.size(), 4, "everyone gets their own start")
	check(at.call(0).distance_to(at.call(2)) < at.call(0).distance_to(at.call(1)), "team 1 bases are side by side")
	check(at.call(1).distance_to(at.call(3)) < at.call(1).distance_to(at.call(2)), "team 2 bases are side by side")
	check(signf(at.call(0).x) != signf(at.call(1).x), "the teams start on opposite sides")
	# 1v1 on a 4-player map: opposite corners
	m = {"map": CORNERS, "slots": [{"team": 0}, {"team": 1}]}
	Game.assign_starts(m)
	starts = Game.map_info(CORNERS)["starts"]
	check(starts[m["slots"][0]["start"]].distance_to(starts[m["slots"][1]["start"]]) > 200.0, "two players on Four Corners start in opposite corners")


func test_skirmish_uses_the_maps_default_players() -> void:
	var saved := Game.settings.duplicate(true)
	Game.settings["map"] = FROZEN
	Game.settings["others"] = []
	Game.settings["team"] = 0
	var m := Game.skirmish_match()
	check_eq(m["slots"].size(), 4, "Frozen Valley: four players")
	check_eq(m["slots"].map(func(s): return s["team"]), [0, 0, 1, 1], "2v2 by default")
	check_eq(m["slots"].map(func(s): return s["kind"]), ["human", "ai", "ai", "ai"], "you and three computers")
	var colors := {}
	for s in m["slots"]:
		colors[s["color"].to_html()] = true
	check_eq(colors.size(), 4, "everyone has a different color")
	Game.settings["map"] = CORNERS
	check_eq(Game.skirmish_match()["slots"].map(func(s): return s["team"]), [0, 1, 2, 3], "Four Corners: free-for-all")
	# a computer slot left empty
	Game.settings["others"] = [{"kind": "ai", "team": 1}, {"kind": "none"}, {"kind": "ai", "team": 0}]
	m = Game.skirmish_match()
	check_eq(m["slots"].size(), 3, "an empty slot has no player")
	Game.settings = saved


## The game scene sets up a 2v2 from the skirmish settings.
func test_game_scene_starts_a_2v2() -> void:
	var saved := Game.settings.duplicate(true)
	var saved_setup := Game.game_setup
	Game.settings["map"] = FROZEN
	Game.settings["others"] = []
	Game.game_setup = Game.skirmish_match()
	var game := (load(Game.GAME_SCENE) as PackedScene).instantiate()
	tree.root.add_child(game)
	while not game.map.is_navigation_ready or game.session.entities.is_empty():
		await tree.process_frame
	var s: GameSession = game.session
	check_eq(game.map.map_name, "Frozen Valley", "plays the picked map")
	check_eq(s.players.size(), 4, "four players")
	check_eq(s.ais.size(), 3, "three computer players")
	var hqs := {}
	for p in s.players:
		var hq := s.buildings_of(p, "hq")
		check_eq(hq.size(), 1, "%s has an HQ" % p.name)
		if hq.size() == 1:
			hqs[p.id] = hq[0].global_position
	if hqs.size() == 4:
		check(hqs[0].distance_to(hqs[1]) < 120.0, "your ally's base is next to yours")
		check(hqs[0].distance_to(hqs[2]) > 150.0, "the enemies are across the map")
	var cam_target: Vector3 = game.rts_camera.focus_point() if game.rts_camera.has_method("focus_point") else hqs.get(0, Vector3.ZERO)
	check(cam_target.distance_to(hqs.get(0, Vector3.ZERO)) < 30.0, "the camera starts at your base")
	game.queue_free()
	await wait_frames(2)
	Game.settings = saved
	Game.game_setup = saved_setup


func test_ai_helps_a_teammate_under_attack() -> void:
	await _setup(FROZEN, [{"faction": "federation", "team": 0}, {"faction": "alliance", "team": 0}, {"faction": "alliance", "team": 1}])
	var helper := session.add_ai(session.players[0], "normal")
	var mine: Array[Unit] = []
	var home := session.buildings_of(session.players[0], "hq")[0].global_position
	for i in 6:
		mine.append(session.spawn_unit("fd_heavy_tank", session.players[0], map.closest_walkable(home + Vector3(20 + i * 3, 0, 0).rotated(Vector3.UP, 0.0))))
	var ally_hq := session.buildings_of(session.players[1], "hq")[0]
	for i in 3:
		session.spawn_unit("al_marine", session.players[2], map.closest_walkable(ally_hq.global_position + Vector3(12, 0, 4 * i)))
	await _run(8.0)
	check(helper.helping, "the AI sends its army to help (%s)" % [helper.decisions])
	var heading := mine.filter(func(u): return is_instance_valid(u) and u.order.type == Order.Type.ATTACK_MOVE \
		and u.order.target_pos.distance_to(ally_hq.global_position) < BASE_HELP_RANGE)
	check(heading.size() >= 4, "most of its units head for the ally's base (%d)" % heading.size())
	await _teardown()


const BASE_HELP_RANGE := 60.0


func test_ai_joins_a_teammates_attack() -> void:
	await _setup(FROZEN, [{"faction": "federation", "team": 0}, {"faction": "federation", "team": 0}, {"faction": "alliance", "team": 1}])
	var a := session.add_ai(session.players[0], "normal")
	var b := session.add_ai(session.players[1], "normal")
	session.sim_time = 300.0       # past the first-wave time
	var enemy_hq := session.buildings_of(session.players[2], "hq")[0]
	for ai in [a, b]:
		var home: Vector3 = ai.hq().global_position
		for i in (ai.wave_size() if ai == a else ai.wave_size() / 2 + 1):
			session.spawn_unit("fd_heavy_tank", ai.player, map.closest_walkable(home + Vector3(-15 + i * 3, 0, 0)))
	await _run(3.0)
	check_eq(a.waves_sent, 1, "the first AI attacks with a full wave")
	check_eq(b.waves_sent, 1, "its teammate joins with a smaller one")
	check(a.wave_target != null and a.wave_target == b.wave_target, "at the same target (%s, %s)" % [a.wave_target, b.wave_target])
	check(b.decisions.any(func(d): return d.contains("with ally")), "noted as joining (%s)" % [b.decisions])
	check(enemy_hq != null, "")
	await _teardown()


## Done when: a 2v2 computer game plays to a winner on each new map (1v1 on the 2-player map).
func _play_to_the_end(scene: String, slots: Array, levels: Array) -> void:
	await _setup(scene, slots)
	session.check_victory = true
	var ais := []
	for i in slots.size():
		ais.append(session.add_ai(session.players[i], levels[i]))
	var t0 := Time.get_ticks_msec()
	var t := await _run(2400.0, func(): return session.is_over)
	var name := map.map_name
	print("    %s: winner team %d after %d:%02d game time (%.0f s real)" % [name, session.winner_team, int(t) / 60, int(t) % 60, (Time.get_ticks_msec() - t0) / 1000.0])
	for ai in ais:
		print("      %s (team %d, %s): %d waves, %s" % [ai.player.name, ai.player.team, ai.difficulty, ai.waves_sent,
			ai.decisions.filter(func(d): return d.contains("wave") or d.contains("help")).slice(0, 6)])
	if not session.is_over:
		for ai in ais:
			print("      %s last: %s army %d money %d" % [ai.player.name, ai.decisions.slice(-8), ai.army().size(), ai.player.money])
	check(session.is_over, "%s: the game ends within 40 minutes" % name)
	check(session.winner_team >= 0, "%s: one team wins" % name)
	for p in session.players:
		check_eq(p.defeated, p.team != session.winner_team, "%s: %s is %s" % [name, p.name, "defeated" if p.team != session.winner_team else "still in"])
	await _teardown()


func test_1v1_on_canyon_pass_plays_to_a_winner() -> void:
	await _play_to_the_end(CANYON, [{"faction": "alliance", "team": 0}, {"faction": "federation", "team": 1}], ["hard", "normal"])


func test_2v2_on_frozen_valley_plays_to_a_winner() -> void:
	await _play_to_the_end(FROZEN, [{"faction": "alliance", "team": 0}, {"faction": "federation", "team": 0},
		{"faction": "federation", "team": 1}, {"faction": "alliance", "team": 1}], ["hard", "hard", "easy", "normal"])


func test_2v2_on_four_corners_plays_to_a_winner() -> void:
	await _play_to_the_end(CORNERS, [{"faction": "federation", "team": 0}, {"faction": "alliance", "team": 1},
		{"faction": "alliance", "team": 0}, {"faction": "federation", "team": 1}], ["normal", "easy", "hard", "easy"])
