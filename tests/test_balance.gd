extends TestCase
## Module 14: whole-game outcomes, balance and performance.

const MAP_SCENE := "res://scenes/maps/desert_crossing.tscn"
const DT := 1.0 / 30.0

var map: GameMap
var session: GameSession


## Two computer players. `sides` = [faction at start 0, faction at start 1], `levels` likewise.
func _setup(sides: Array, levels: Array) -> void:
	map = (load(MAP_SCENE) as PackedScene).instantiate() as GameMap
	tree.root.add_child(map)
	while not map.is_navigation_ready:
		await tree.process_frame
	await tree.physics_frame
	session = GameSession.new()
	session.set_physics_process(false)
	tree.root.add_child(session)
	var players: Array[Player] = [Player.new(0, "A", sides[0], 0), Player.new(1, "B", sides[1], 1)]
	session.setup(map, players)
	session.effects.enabled = false
	session.check_victory = true
	var starts := map.get_start_positions()
	for i in 2:
		var p := players[i]
		var toward := (-starts[i]).normalized()
		for bid in GameData.faction(p.faction_id)["start_buildings"]:
			session.spawn_building(bid, p, starts[i], atan2(toward.x, toward.z))
		for uid in GameData.faction(p.faction_id)["start_units"]:
			session.spawn_unit(uid, p, starts[i] + toward * 10.0)
		if levels[i] != "":
			session.add_ai(p, levels[i])
	session.step(DT)
	await map.navigation_changed


func _teardown() -> void:
	session.queue_free()
	map.queue_free()
	await wait_frames(2)


## Play until someone wins or `limit` game seconds pass. Returns the game time.
func _play(limit: float) -> float:
	var t := 0.0
	while t < limit and not session.is_over:
		session.step(DT)
		t += DT
		if session._obstructions_dirty:
			session.step(DT)
			t += DT
			await map.navigation_changed
	return t


func _summary(t: float) -> String:
	var parts := []
	for p in session.players:
		parts.append("%s %s(%s): built %d units/%d buildings, killed %d/%d, oil $%d" % [p.name, p.faction_id,
			session.ais[p.id].difficulty, p.units_built, p.buildings_built, p.units_killed, p.buildings_destroyed, p.income_total])
	return "%d:%02d winner team %d | %s" % [int(t) / 60, int(t) % 60, session.winner_team, " | ".join(parts)]


func test_hard_ai_beats_easy_ai() -> void:
	for sides in [["alliance", "federation"], ["federation", "alliance"]]:
		await _setup(sides, ["hard", "easy"])
		var t0 := Time.get_ticks_msec()
		var t := await _play(1800.0)
		print("    %s  (%.0f s real)" % [_summary(t), (Time.get_ticks_msec() - t0) / 1000.0])
		check(session.is_over, "the game ends (%s Hard vs %s Easy)" % sides)
		check_eq(session.winner_team, 0, "Hard %s beats Easy %s" % sides)
		await _teardown()


## Balance: Normal vs Normal, every pairing of the three factions, each on each side. Every game must end (or
## run 40 minutes), none may be a walkover, and every faction must win at least once. The real balance check is
## tools/balance.sh, which plays many more games (every map, several seeds): see PLAN.md, Module 27.
func test_normal_mirror_matches_are_close() -> void:
	var wins := {}
	var factions := ["alliance", "federation", "rebels"]
	for i in factions.size():
		for j in range(i + 1, factions.size()):
			for sides in [[factions[i], factions[j]], [factions[j], factions[i]]]:
				await _setup(sides, ["normal", "normal"])
				var t0 := Time.get_ticks_msec()
				var t := await _play(2400.0)
				print("    %s  (%.0f s real)" % [_summary(t), (Time.get_ticks_msec() - t0) / 1000.0])
				if session.is_over:
					var winner: Player = session.players[session.winner_team]
					wins[winner.faction_id] = wins.get(winner.faction_id, 0) + 1
					check(t > 300.0, "%s vs %s isn't a walkover (%d:%02d)" % [sides[0], sides[1], int(t) / 60, int(t) % 60])
				await _teardown()
	print("    wins by faction: %s" % wins)
	for f in factions:
		check(wins.get(f, 0) >= 1, "%s wins at least one of its 4 games" % f)


## 100 units fighting at once: the simulation step must stay well inside a 30 fps frame.
func test_performance_with_100_units() -> void:
	await _setup(["alliance", "federation"], ["", ""])
	var a := ["al_marine", "al_marine", "al_missile_trooper", "al_hunter_tank", "al_rocket_artillery", "al_attack_helicopter"]
	var f := ["fd_conscript", "fd_conscript", "fd_flame_trooper", "fd_heavy_tank", "fd_siege_tank", "fd_flak_truck"]
	for i in 50:
		var row := i / 10
		var col := i % 10
		var ua := session.spawn_unit(a[i % a.size()], session.players[0], map.ground(Vector2(-30 + col * 3.0 - row, -10 + row * 3.0 + col)))
		var uf := session.spawn_unit(f[i % f.size()], session.players[1], map.ground(Vector2(30 - col * 3.0 + row, 10 - row * 3.0 - col)))
		ua.give_order(Order.make(Order.Type.ATTACK_MOVE, map.ground(Vector2(30, 10))))
		uf.give_order(Order.make(Order.Type.ATTACK_MOVE, map.ground(Vector2(-30, -10))))
	check_eq(session.units_of(session.players[0]).size() + session.units_of(session.players[1]).size(), 102, "100 fighting units (and 2 Builders)")
	var times: Array[float] = []
	for i in 600:
		var t0 := Time.get_ticks_usec()
		session.step(DT)
		times.append((Time.get_ticks_usec() - t0) / 1000.0)
	times.sort()
	var avg := 0.0
	for x in times:
		avg += x
	avg /= times.size()
	var p95 := times[int(times.size() * 0.95)]
	print("    100-unit battle: step avg %.2f ms, 95%% %.2f ms, max %.2f ms; %d projectiles flying at the end" % [avg, p95, times[-1], session.projectiles.size()])
	check(avg < 8.0, "average step under 8 ms (%.2f)" % avg)
	check(p95 < 16.0, "95%% of steps under 16 ms (%.2f)" % p95)
	await _teardown()
