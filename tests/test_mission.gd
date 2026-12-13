extends TestCase
## Module 29: mission scripting. Goal: a test mission with objectives, scripted reinforcements and a win/lose
## condition plays through; mission scripts act through commands.

const DT := GameSession.TICK
const MISSION := "test_outpost"

var map: GameMap
var session: GameSession
var mission: Mission


func _start(brain := true) -> void:
	var d := Mission.load_data(MISSION)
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
	mission = Mission.new(session, d)
	mission.brain = brain
	session.mission = mission


func _teardown() -> void:
	if is_instance_valid(session):
		session.queue_free()
	if is_instance_valid(map):
		map.queue_free()
	await wait_frames(2)


func _run_until(done: Callable, seconds: float) -> void:
	var end := session.tick + int(seconds * GameSession.TICK_RATE)
	while session.tick < end and not done.call():
		if session.can_step():
			session.step(DT)
		else:
			await tree.physics_frame


func _units(tag: String) -> Array:
	return mission._alive(tag).filter(func(e): return e is Unit)


func test_mission_files_are_valid() -> void:
	var files := DirAccess.get_files_at(Mission.DIR)
	check(files.has(MISSION + ".json"), "the test mission exists")
	for f in files:
		if f.ends_with(".json"):
			var d := Mission.load_data(f.get_basename())
			check(not d.is_empty(), "%s parses" % f)
			check_eq(Mission.check(d), [] as Array[String], "%s checks out" % f)
	var bad := Mission.load_data(MISSION)
	bad["triggers"][0]["do"].append({"spawn": {"player": 0, "units": ["al_nothing"], "at": "nowhere"}})
	check_eq(Mission.check(bad).size(), 2, "a broken mission is caught (unknown unit and area)")
	await wait_frames(1)


func test_mission_plays_through() -> void:
	await _start()
	mission.place_start()
	await session.settle_navigation()
	session.begin_recording()
	var me := session.players[0]
	check_eq(mission.visible_objectives().size(), 0, "no objectives before the intro")
	await _run_until(func(): return mission.fired.has("intro"), 3.0)
	check_eq(mission.visible_objectives().map(func(o): return o["id"]), ["ridge", "tanks"], "the intro shows the first objectives")
	check(mission.lines.size() == 1 and mission.lines[0][0] == "Colonel Reyes", "and a line of dialogue")
	# the player's part: send the scouting party to the ridge
	session.issue(Command.order_all(me, _units("party"), Order.Type.MOVE, mission._point("ridge")))
	await _run_until(func(): return mission.fired.has("at_ridge"), 60.0)
	check(mission.fired.has("at_ridge"), "reaching the ridge fires its trigger (%d s)" % int(session.sim_time))
	check_eq(mission.objectives["ridge"]["state"], "done", "objective done")
	check_eq(_units("reinforcements").size(), 4, "reinforcements arrive")
	check(_units("reinforcements").all(func(u): return mission.in_area(u.global_position, "drop") or u.global_position.distance_to(mission._point("drop")) < 14.0),
		"at the drop zone")
	check_eq(mission.objectives["outpost"]["state"], "active", "the next objective")
	# everyone attacks the outpost
	var army := session.units_of(me)
	var hq: Entity = mission._alive("outpost_hq")[0]
	session.issue(Command.order(me, army, Order.Type.ATTACK, [], hq))
	await _run_until(func(): return session.is_over, 240.0)
	print("    mission over at %d:%02d: %s" % [int(session.sim_time) / 60, int(session.sim_time) % 60, mission.visible_objectives().map(func(o): return "%s=%s" % [o["id"], o["state"]])])
	check(mission.fired.has("counter"), "the counter-attack came")
	check(session.is_over and session.winner_team == 0, "the mission is won")
	check_eq(mission.objectives["outpost"]["state"], "done", "the outpost objective is done")
	check(mission.lines.any(func(l): return l[1].begins_with("Outpost destroyed")), "with a closing line")
	var mission_cmds := session.command_log.filter(func(c): return c["type"] == "mission")
	check(mission_cmds.size() >= 10, "every mission action went through commands (%d)" % mission_cmds.size())
	# replay without the mission brain: the commands alone play it the same
	var r := session.make_replay(Mission.match_for(mission.data))
	var end_tick := session.tick
	var states := mission.objectives.duplicate(true)
	session.queue_free()
	map.queue_free()
	await wait_frames(2)
	await _start(false)
	await session.start_replay(r)
	await _run_until(func(): return session.replay_speed == 0, r["end_tick"] / 30.0 + 5.0)
	check_eq(session.replay_desync_tick, -1, "the replay stays in sync")
	check(session.is_over and session.winner_team == 0 and session.tick == end_tick, "and is won at the same tick")
	check_eq(mission.objectives, states, "with the same objectives")
	await _teardown()


func test_mission_shows_on_an_online_client() -> void:
	await _start()
	session.record_events = true
	session.check_victory = false
	mission.place_start()
	await session.settle_navigation()
	# the client: its own world and a replica session with the same mission, no brain
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.size = Vector2i(64, 64)
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	tree.root.add_child(vp)
	var cmap := (load(Mission.match_for(mission.data)["map"]) as PackedScene).instantiate() as GameMap
	vp.add_child(cmap)
	while not cmap.is_navigation_ready:
		await tree.process_frame
	var client := GameSession.new()
	client.replica = true
	vp.add_child(client)
	client.set_physics_process(false)
	var players: Array[Player] = []
	for p in session.players:
		players.append(Player.new(p.id, p.name, p.faction_id, p.team, p.id == 1))
	client.setup(cmap, players)
	client.effects.enabled = false
	var cm := Mission.new(client, mission.data)
	cm.brain = false
	client.mission = cm
	var cache := {}
	var sync := func() -> void: client.apply_net_delta(session.net_delta(cache))
	await _run_until(func(): return mission.fired.has("intro"), 3.0)
	sync.call()
	check_eq(cm.visible_objectives(), mission.visible_objectives(), "the client sees the objectives")
	check_eq(cm.lines, mission.lines, "and hears the dialogue")
	check_eq(client.units_of(client.players[0]).size(), session.units_of(session.players[0]).size(), "and the starting forces")
	var me := session.players[0]
	session.issue(Command.order_all(me, _units("party"), Order.Type.MOVE, mission._point("ridge")))
	await _run_until(func(): return mission.fired.has("at_ridge"), 60.0)
	sync.call()
	check_eq(cm.objectives["ridge"]["state"], "done", "the client sees the objective completed")
	check_eq(client.units_of(client.players[0]).size(), session.units_of(session.players[0]).size(), "and the reinforcements")
	check(cm.fired.is_empty(), "the client never runs the mission itself")
	client.queue_free()
	vp.queue_free()
	await _teardown()


func test_mission_can_be_lost() -> void:
	await _start()
	mission.place_start()
	await session.settle_navigation()
	await _run_until(func(): return mission.fired.has("intro"), 3.0)
	var tanks := _units("tanks")
	tanks[0].die()      # setup
	await _run_until(func(): return mission.fired.has("tank_lost"), 3.0)
	check_eq(mission.objectives["tanks"]["state"], "failed", "losing a tank fails the optional objective")
	check(not session.is_over, "but the mission goes on")
	for u in session.units_of(session.players[0]):
		u.die()         # setup
	await _run_until(func(): return session.is_over, 5.0)
	check(session.is_over and session.winner_team == 1, "losing every unit loses the mission")
	check(mission.lines.back()[1].begins_with("We've lost"), "with a line saying so")
	await _teardown()


func test_mission_in_the_game() -> void:
	check(Game.start_mission(MISSION), "the mission starts")
	await wait_frames(2)
	var game: Node = tree.current_scene
	check(game.mission != null and game.mission_panel != null, "the game runs the mission")
	check(game.mission_panel.briefing.visible and tree.paused, "the briefing shows and the game waits")
	check(game.mission_panel.briefing.find_child("Start", true, false) != null, "with a Start button")
	game.mission_panel.start()
	check(not tree.paused, "Start begins the mission")
	while game.session.sim_time < 2.0:
		await tree.physics_frame
	var shown: Array = game.mission_panel.objectives_box.get_children().map(func(l): return l.text)
	check(shown.size() == 3 and shown[1].contains("Reach the ridge") and shown[2].contains("(optional)"), "objectives are listed: %s" % [shown])
	check(game.mission_panel.subtitle.text.begins_with("Colonel Reyes:"), "dialogue shows as subtitles")
	check(game.session.entities.filter(func(e): return e.player == game.session.players[0]).size() == 6, "only the mission's forces, no default base")
	check(game.session.ais.is_empty(), "the scripted enemy has no computer player")
	Game.to_menu()
	await wait_frames(3)
