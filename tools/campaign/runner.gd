extends RefCounted
## The work of tools/campaign/check.gd, loaded by path once the game's autoloads exist.

const LIMIT := 45 * 60.0          # game seconds before a mission counts as not won

var tree: SceneTree
var root: Window


func run(p_tree: SceneTree, ids: Array) -> int:
	tree = p_tree
	root = tree.root
	if ids.is_empty():
		for c in Campaign.all():
			ids.append_array(c["missions"])
	var won := 0
	for mid in ids:
		var r := await _play(mid)
		if r["won"]:
			won += 1
		print("%-14s %-6s %2d:%02d  %s  (%d s real)" % [mid, "WON" if r["won"] else "LOST", int(r["time"]) / 60, int(r["time"]) % 60, r["objectives"], r["real"]])
	print("%d of %d missions won" % [won, ids.size()])
	return 0 if won == ids.size() else 1


func _play(mid: String) -> Dictionary:
	var started := Time.get_ticks_msec()
	var d := Mission.load_data(mid)
	var m := Mission.match_for(d)
	var map := (load(m["map"]) as PackedScene).instantiate() as GameMap
	root.add_child(map)
	while not map.is_navigation_ready:
		await tree.process_frame
	await tree.physics_frame
	var session := GameSession.new()
	root.add_child(session)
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
	var mission := Mission.new(session, d)
	session.mission = mission
	for i in m["slots"].size():
		if m["slots"][i]["kind"] == "ai" and not m["slots"][i]["scripted"]:
			session.add_ai(players[i], m["slots"][i]["difficulty"])
	mission.place_start()
	await session.settle_navigation()
	var pilot := MissionAutopilot.new(session, mission)
	var report := 60.0
	while not session.is_over and session.sim_time < LIMIT:
		if session.sim_time >= report:
			report += 60.0
			var counts := session.players.map(func(p): return "%s %du/%db $%d" % [p.faction_id.left(2), session.units_of(p).size(), session.buildings_of(p).size(), p.money])
			printerr("  %s %d:00 %s" % [mid, int(session.sim_time) / 60, " | ".join(counts)])
		if session.can_step():
			pilot.tick()
			session.step(GameSession.TICK)
		else:
			await tree.physics_frame
	var r := {"won": session.is_over and session.winner_team == 0, "time": session.sim_time,
		"objectives": " ".join(mission.visible_objectives().map(func(o): return "%s=%s" % [o["id"], o["state"]])),
		"real": (Time.get_ticks_msec() - started) / 1000}
	session.queue_free()
	map.queue_free()
	await tree.process_frame
	await tree.process_frame
	return r
