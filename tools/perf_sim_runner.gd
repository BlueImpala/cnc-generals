extends RefCounted
## The benchmark for tools/perf_sim.gd (loaded at run time, once the GameData autoload exists).

var tree: SceneTree


func _arg(name: String, default: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(name + "="):
			return a.substr(name.length() + 1)
	return default


func run(p_tree: SceneTree) -> void:
	tree = p_tree
	var gd: Node = tree.root.get_node("GameData")
	var map_name := _arg("map", "four_corners")
	var minutes := float(_arg("minutes", "15"))
	var level := _arg("level", "hard")
	var map := (load("res://scenes/maps/%s.tscn" % map_name) as PackedScene).instantiate() as GameMap
	tree.root.add_child(map)
	while not map.is_navigation_ready:
		await tree.process_frame
	await tree.physics_frame
	var session: Node = load("res://scripts/core/game_session.gd").new()
	session.set_physics_process(false)
	tree.root.add_child(session)
	var factions := ["alliance", "federation", "rebels", "alliance"]
	var starts := map.get_start_positions()
	var n := mini(4, starts.size())
	var players: Array[Player] = []
	for i in n:
		players.append(Player.new(i, "P%d" % i, factions[i], i))
	session.setup(map, players)
	session.rng.seed = 7
	session.effects.enabled = false
	session.check_victory = true
	for i in n:
		var p := players[i]
		var toward: Vector3 = (-starts[i]).normalized()
		for bid in gd.faction(p.faction_id)["start_buildings"]:
			session.spawn_building(bid, p, starts[i], atan2(toward.x, toward.z))
		for uid in gd.faction(p.faction_id)["start_units"]:
			session.spawn_unit(uid, p, starts[i] + toward * 10.0)
		session.add_ai(p, level)
	if _arg("fog", "1") == "1":
		session.enable_fog()
	session.step(1.0 / 30.0)
	await map.navigation_changed
	var t := 0.0
	var total_ms := 0.0
	var worst := 0.0
	var steps := 0
	var all_ms := 0.0
	var all_steps := 0
	var all_worst := 0.0
	var next_report := 60.0
	while t < minutes * 60.0 and not session.is_over:
		var t0 := Time.get_ticks_usec()
		session.step(1.0 / 30.0)
		var ms := (Time.get_ticks_usec() - t0) / 1000.0
		total_ms += ms
		worst = maxf(worst, ms)
		steps += 1
		t += 1.0 / 30.0
		if session._obstructions_dirty:
			await map.navigation_changed
		if t >= next_report:
			next_report += 60.0
			print("SIM %2d min  entities %4d  projectiles %4d  step avg %.2f ms  worst %.2f ms" % [
				int(t / 60.0), session.entities.size(), session.projectiles.size(), total_ms / steps, worst])
			all_ms += total_ms
			all_steps += steps
			all_worst = maxf(all_worst, worst)
			total_ms = 0.0
			worst = 0.0
			steps = 0
	all_ms += total_ms
	all_steps += steps
	all_worst = maxf(all_worst, worst)
	print("SIM done at %d:%02d (%s)  step avg %.2f ms  worst %.2f ms  (budget 33.3 ms)" % [
		int(t) / 60, int(t) % 60, "game over" if session.is_over else "time limit", all_ms / maxi(all_steps, 1), all_worst])
