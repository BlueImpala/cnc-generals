extends TestCase
## Module 30: the campaign. Goal: a campaign can be played from the first mission to the last. Here: the three
## campaigns and their missions are valid and on walkable ground, progress opens missions in order and is
## saved, missions can give a base and limit what may be built, the first missions are won by the autopilot,
## and in the game a won mission is recorded and offers the next. (tools/campaign_check.sh plays all 18.)

const DT := GameSession.TICK

var map: GameMap
var session: GameSession
var mission: Mission


func _start(mission_id: String) -> void:
	var d := Mission.load_data(mission_id)
	var m := Mission.match_for(d)
	map = (load(m["map"]) as PackedScene).instantiate() as GameMap
	tree.root.add_child(map)
	while not map.is_navigation_ready:
		await tree.process_frame
	await tree.physics_frame
	session = GameSession.new()
	tree.root.add_child(session)
	session.set_physics_process(false)
	var players: Array[Player] = []
	for i in m["slots"].size():
		var s: Dictionary = m["slots"][i]
		var p := Player.new(i, s["name"], s["faction"], s["team"], i == 0)
		p.color = s["color"]
		players.append(p)
	session.setup(map, players)
	session.effects.enabled = false
	session.check_victory = d.get("elimination", false)
	mission = Mission.new(session, d)
	session.mission = mission
	for i in m["slots"].size():
		if m["slots"][i]["kind"] == "ai" and not m["slots"][i]["scripted"]:
			session.add_ai(players[i], m["slots"][i]["difficulty"])
	mission.place_start()
	await session.settle_navigation()


func _teardown() -> void:
	if is_instance_valid(session):
		session.queue_free()
	if is_instance_valid(map):
		map.queue_free()
	await wait_frames(2)


func _run_until(done: Callable, seconds: float, each := Callable()) -> void:
	var end := session.tick + int(seconds * GameSession.TICK_RATE)
	while session.tick < end and not done.call():
		if session.can_step():
			if each.is_valid():
				each.call()
			session.step(DT)
		else:
			await tree.physics_frame


func _use_test_progress() -> void:
	Campaign.path = "user://test_campaign.cfg"
	Campaign.reset()


func test_campaigns_and_missions_are_valid() -> void:
	var all := Campaign.all()
	check_eq(all.map(func(c): return c["faction"]), ["alliance", "federation", "rebels"], "a campaign for each faction")
	var by_map := {}
	for c in all:
		check(c["missions"].size() >= 6, "%s: at least 6 missions" % c["faction"])
		for mid in c["missions"]:
			var d := Mission.load_data(mid)
			check(not d.is_empty(), "%s exists" % mid)
			check_eq(Mission.check(d), [] as Array[String], "%s checks out" % mid)
			check_eq(d["players"][0]["faction"], c["faction"], "%s: you play the campaign's faction" % mid)
			by_map.get_or_add(d["map"], []).append(d)
	# every area, and every place something starts, is on walkable ground
	for map_id in by_map:
		var gm := (load("res://scenes/maps/%s.tscn" % map_id) as PackedScene).instantiate() as GameMap
		tree.root.add_child(gm)
		while not gm.is_navigation_ready:
			await tree.process_frame
		for d in by_map[map_id]:
			var bad := []
			for a in d.get("areas", {}):
				var c: Array = d["areas"][a]["center"]
				if not gm.is_walkable(c[0], c[1]):
					bad.append(a)
			for s in d.get("start", {}).get("units", []) + d.get("start", {}).get("buildings", []):
				if s["at"] is Array and not gm.is_walkable(s["at"][0], s["at"][1]):
					bad.append("%s at %s" % [s["id"], s["at"]])
			check(bad.is_empty(), "%s: everything on walkable ground %s" % [d["id"], bad])
		gm.queue_free()
		await wait_frames(2)


func test_progress_opens_missions_in_order() -> void:
	_use_test_progress()
	var ms: Array = Campaign.load_data("alliance")["missions"]
	check(Campaign.is_open(ms[0]) and not Campaign.is_open(ms[1]), "only the first mission is open")
	check_eq(Campaign.find(ms[2]), {"faction": "alliance", "index": 2, "count": ms.size()}, "a mission knows its place")
	check_eq(Campaign.mark_won(ms[0], 300.0, 1), ms[1], "winning a mission opens the next")
	check(Campaign.is_won(ms[0]) and Campaign.is_open(ms[1]) and not Campaign.is_open(ms[2]), "and only that one")
	Campaign.mark_won(ms[0], 400.0, 0)
	check_eq(Campaign.record(ms[0]), {"time": 300.0, "bonus": 1}, "the best time and bonus are kept")
	check_eq(Campaign.won_count("alliance"), 1, "progress per campaign")
	check_eq(Campaign.mark_won(ms[ms.size() - 1], 100.0, 0), "", "the last mission opens nothing")
	var cfg := ConfigFile.new()
	check(cfg.load(Campaign.path) == OK and cfg.has_section_key("won", ms[0]), "progress is saved to disk")
	Campaign.reset()
	check_eq(Campaign.won_count("alliance"), 0, "and can be reset")
	await wait_frames(1)


func test_base_and_tech_limits() -> void:
	await _start("alliance_3")        # foothold: a base, only the early buildings
	var me := session.players[0]
	check_eq(session.buildings_of(me).map(func(b): return b.def_id), ["al_hq"], "the player starts with a base")
	check(session.units_of(me).any(func(u): return u.def_id == "al_builder"), "and a builder")
	check_eq(me.money, 6000, "and the mission's money")
	check(session.build_problem(me, "al_power_plant") == "", "early buildings can be built")
	check(session.build_problem(me, "al_war_factory").contains("Not available"), "later ones can't (%s)" % session.build_problem(me, "al_war_factory"))
	check(mission.allows(me, "al_marine") and not mission.allows(me, "al_hunter_tank"), "and nor can later units")
	# the computer player in the same seat sticks to the limit
	var ai := session.add_ai(me, "hard")
	await _run_until(func(): return false, 240.0)
	var ids := session.buildings_of(me).map(func(b): return b.def_id)
	check(ids.has("al_barracks"), "a computer player builds within it: %s" % [ids])
	check(not ids.has("al_war_factory"), "and never past it")
	check_eq(mission.objectives["barracks"]["state"], "done", "the 'build a barracks' objective is done")
	session.ais.erase(ai)
	await _teardown()
	await _start("alliance_5")        # counter-offensive: both sides have a base and the enemy a computer player
	var enemy := session.players[1]
	check(session.buildings_of(enemy).any(func(b): return b.def_id == "fd_hq"), "the enemy gets a base too")
	check(mission._alive("base_1").size() >= 1, "tagged base_1")
	check_eq(session.ais.size(), 1, "run by a computer player")
	check_eq(session.buildings_of(session.players[0]).size(), 1, "and the player one HQ")
	await _teardown()


func test_autopilot_wins_the_first_missions() -> void:
	for mid in ["alliance_1", "federation_2", "rebels_4"]:
		await _start(mid)
		var pilot := MissionAutopilot.new(session, mission)
		await _run_until(func(): return session.is_over, 600.0, pilot.tick)
		var t := int(session.sim_time)
		check(session.is_over and session.winner_team == 0, "%s is won by the autopilot (%d:%02d)" % [mid, t / 60, t % 60])
		print("    %s won at %d:%02d: %s" % [mid, t / 60, t % 60, mission.visible_objectives().map(func(o): return "%s=%s" % [o["id"], o["state"]])])
		await _teardown()


func test_campaign_in_the_game() -> void:
	_use_test_progress()
	# a mission whose "lost" condition holds before anything is placed must not end at once
	check(Game.start_mission("alliance_3"), "a base mission starts")
	await wait_frames(2)
	tree.current_scene.mission_panel.start()
	while tree.current_scene.session.sim_time < 3.0:
		await tree.physics_frame
	var s: GameSession = tree.current_scene.session
	check(not s.is_over, "and doesn't end before it has begun")
	check(s.buildings_of(s.players[0]).any(func(b): return b.def_id == "al_hq"), "the player has the HQ")
	check(Game.start_mission("rebels_1"), "the first mission starts")
	await wait_frames(2)
	var game: Node = tree.current_scene
	game.mission_panel.start()
	while game.session.sim_time < 2.0:
		await tree.physics_frame
	game.session.issue({"type": "mission", "player": -1, "action": {"victory": {}}})
	await wait_frames(3)
	check(Campaign.is_won("rebels_1"), "winning records it")
	check(Campaign.is_open("rebels_2"), "and opens the next mission")
	var next: Button = game.menus.find_child("Next mission", true, false)
	check(next != null and next.visible, "the end screen offers the next mission")
	next.pressed.emit()
	await wait_frames(3)
	game = tree.current_scene
	check(game.mission != null and game.mission.id == "rebels_2", "which starts it")
	Game.to_menu()
	await wait_frames(3)
	var menu: Node = tree.current_scene
	menu._show(menu.campaign_page)
	await wait_frames(1)
	var rows: Array = menu.find_children("Mission_*", "Button", true, false)
	check(rows.size() == 18, "the campaign menu lists every mission (%d)" % rows.size())
	var open := rows.filter(func(b): return not b.disabled).map(func(b): return b.name)
	check(open.has("Mission_rebels_2") and open.has("Mission_alliance_1") and not open.has("Mission_rebels_3"),
		"open missions can be picked, locked ones not: %s" % [open])
	Campaign.reset()
	Campaign.path = "user://campaign.cfg"
	tree.paused = false
