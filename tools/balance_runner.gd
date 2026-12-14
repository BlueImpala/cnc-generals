extends RefCounted
## The games for tools/balance.gd (loaded at run time, once the GameData autoload exists).

const DT := 1.0 / 30.0

var results: Array = []
var gd: Node
var tree: SceneTree
var fog := true


func _arg(name: String, default: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(name + "="):
			return a.substr(name.length() + 1)
	return default


func run(p_tree: SceneTree) -> void:
	tree = p_tree
	gd = tree.root.get_node("GameData")
	var factions := _arg("factions", "alliance,federation,rebels").split(",")
	var maps := _arg("maps", "desert_crossing,canyon_pass,four_corners,frozen_valley").split(",")
	var seeds := _arg("seeds", "1").split(",")
	var level := _arg("level", "normal")
	var limit := float(_arg("limit", "2400"))
	var only := _arg("only", "")
	fog = _arg("fog", "1") == "1"
	for i in factions.size():
		for j in range(i + 1, factions.size()):
			if only != "" and only != factions[i] and only != factions[j]:
				continue
			for m in maps:
				for sd in seeds:
					for sides in [[factions[i], factions[j]], [factions[j], factions[i]]]:
						await _game(m, sides, int(sd), level, limit)
	_summary()


func _game(map_name: String, sides: Array, seed: int, level: String, limit: float) -> void:
	var map := (load("res://scenes/maps/%s.tscn" % map_name) as PackedScene).instantiate() as GameMap
	tree.root.add_child(map)
	while not map.is_navigation_ready:
		await tree.process_frame
	await tree.physics_frame
	var session := GameSession.new()
	session.set_physics_process(false)
	tree.root.add_child(session)
	var players: Array[Player] = [Player.new(0, "A", sides[0], 0), Player.new(1, "B", sides[1], 1)]
	session.setup(map, players)
	# army make-up: units built and lost per type, per side
	var built := [{}, {}]
	var lost := [{}, {}]
	session.entity_added.connect(func(e):
		if e is Unit and e.player:
			built[e.player.id][e.def_id] = built[e.player.id].get(e.def_id, 0) + 1)
	session.entity_removed.connect(func(e):
		if e is Unit and e.player and not e.is_alive():
			lost[e.player.id][e.def_id] = lost[e.player.id].get(e.def_id, 0) + 1)
	session.rng.seed = seed
	session.effects.enabled = false
	session.check_victory = true
	var all_starts := map.get_start_positions()
	var starts := [all_starts[0], all_starts[2] if all_starts.size() >= 4 else all_starts[1]]
	for i in 2:
		var p := players[i]
		var toward: Vector3 = (-starts[i]).normalized()
		for bid in gd.faction(p.faction_id)["start_buildings"]:
			session.spawn_building(bid, p, starts[i], atan2(toward.x, toward.z))
		for uid in gd.faction(p.faction_id)["start_units"]:
			session.spawn_unit(uid, p, starts[i] + toward * 10.0)
		var ai := session.add_ai(p, level)
		ai._think_timer = 0.1 * seed * (i + 1)     # small offsets so seeds differ in more than rocket scatter
	if fog:
		session.enable_fog()
	session.step(DT)
	await map.navigation_changed
	var t0 := Time.get_ticks_msec()
	var t := 0.0
	while t < limit and not session.is_over:
		session.step(DT)
		t += DT
		if session._obstructions_dirty:
			session.step(DT)
			t += DT
			await map.navigation_changed
	var winner := session.winner_team
	var how := "won"
	if not session.is_over:
		how = "time"
		var v := [0.0, 0.0]
		for k in 2:
			v[k] = players[k].units_killed * 1.0 + players[k].buildings_destroyed * 3.0
		winner = 0 if v[0] > v[1] else (1 if v[1] > v[0] else -1)
	var r := {"map": map_name, "a": sides[0], "b": sides[1], "seed": seed, "winner": sides[winner] if winner >= 0 else "draw",
		"how": how, "time": int(t), "real": (Time.get_ticks_msec() - t0) / 1000.0,
		"a_stats": [players[0].units_built, players[0].units_killed, players[0].buildings_destroyed, players[0].income_total],
		"b_stats": [players[1].units_built, players[1].units_killed, players[1].buildings_destroyed, players[1].income_total],
		"a_built": built[0], "b_built": built[1], "a_lost": lost[0], "b_lost": lost[1]}
	results.append(r)
	print("GAME ", JSON.stringify(r))
	session.queue_free()
	map.queue_free()
	await tree.process_frame
	await tree.process_frame


func _summary() -> void:
	var pairs := {}
	for r in results:
		var key := " vs ".join([r["a"], r["b"]].duplicate() if r["a"] < r["b"] else [r["b"], r["a"]])
		var e: Dictionary = pairs.get_or_add(key, {})
		e[r["winner"]] = e.get(r["winner"], 0) + 1
		e["games"] = e.get("games", 0) + 1
	for k in pairs:
		print("PAIR ", k, " ", JSON.stringify(pairs[k]))
