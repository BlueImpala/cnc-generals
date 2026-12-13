extends TestCase
## Module 19: command-driven simulation. Goal: a game saved mid-fight and loaded again plays on the same, and
## nothing outside the simulation changes game state.

const MAP_SCENE := "res://scenes/maps/desert_crossing.tscn"
const DT := GameSession.TICK

var map: GameMap
var session: GameSession


func _new_map() -> void:
	map = (load(MAP_SCENE) as PackedScene).instantiate() as GameMap
	tree.root.add_child(map)
	while not map.is_navigation_ready:
		await tree.process_frame
	await tree.physics_frame


func _new_session(players: Array[Player]) -> void:
	session = GameSession.new()
	tree.root.add_child(session)
	session.set_physics_process(false)   # after add_child: entering the tree turns it back on
	session.setup(map, players)
	session.effects.enabled = false


## Two computer players with their bases, plus an army each sent at the other, so the save catches shots in
## flight, units on paths, trucks hauling oil and production under way.
func _setup_fight() -> void:
	await _new_map()
	var a := Player.new(0, "A", "alliance", 0, true)
	var b := Player.new(1, "B", "federation", 1)
	var players: Array[Player] = [a, b]
	_new_session(players)
	var starts := map.get_start_positions()
	for i in 2:
		var p := session.players[i]
		var toward := (-starts[i]).normalized()
		for bid in GameData.faction(p.faction_id)["start_buildings"]:
			session.spawn_building(bid, p, starts[i], atan2(toward.x, toward.z))
		for uid in GameData.faction(p.faction_id)["start_units"]:
			session.spawn_unit(uid, p, starts[i] + toward * 10.0)
		session.add_ai(p, "normal")
	var army := {0: ["al_hunter_tank", "al_hunter_tank", "al_marine", "al_missile_trooper", "al_rocket_artillery", "al_attack_helicopter"],
		1: ["fd_heavy_tank", "fd_heavy_tank", "fd_conscript", "fd_flame_trooper", "fd_siege_tank", "fd_flak_truck"]}
	for i in 2:
		var p := session.players[i]
		var units: Array = []
		for k in army[i].size():
			var id: String = army[i][k]
			if GameData.unit(id).is_empty():
				continue
			units.append(session.spawn_unit(id, p, Vector3(-12.0 + k * 5.0, 0, 35.0 if i == 0 else -35.0)))
		session.issue(Command.order_all(p, units, Order.Type.ATTACK_MOVE, Vector3(0, 0, -40.0 if i == 0 else 40.0)))
	session.step(DT)
	await map.navigation_changed


func _teardown() -> void:
	if is_instance_valid(session):
		session.queue_free()
	if is_instance_valid(map):
		map.queue_free()
	await wait_frames(2)


## Step `ticks` times. A step that starts a navmesh rebuild waits for the navigation server to take the new
## mesh, so both runs query the same navigation at the same tick. (In the real game the server catches up
## within a frame or two of the step; the host decides what happened, so that timing doesn't matter there.)
func _run(ticks: int) -> void:
	var end := session.tick + ticks
	while session.tick < end:
		session.step(DT)
		if session.navigation_pending:
			await map.navigation_changed


## Like _run(), keeping a save after every step.
func _record(ticks: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var end := session.tick + ticks
	while session.tick < end:
		session.step(DT)
		if session.navigation_pending:
			await map.navigation_changed
		out.append(session.save_state())
	return out


func test_saved_game_plays_on_the_same() -> void:
	await _setup_fight()
	await _run(30 * 4)
	var saved := session.save_state()
	var shots: int = saved["projectiles"].size()
	var moving := 0
	for d in saved["entities"]:
		if d["kind"] == "unit" and d["velocity"].length() > 0.1:
			moving += 1
	print("    saved at tick %d: %d entities, %d moving, %d shots in flight" % [saved["tick"], saved["entities"].size(), moving, shots])
	check(saved["entities"].size() >= 15, "the save has the bases and armies")
	check(moving > 0, "some units are moving when saved")
	# survives a trip through bytes (the save file and the network use these)
	var bytes := var_to_bytes(saved)
	check_eq(SaveCodec.diff(saved, bytes_to_var(bytes)), "", "the save survives conversion to bytes")
	var history := await _record(30 * 15)
	var original: Dictionary = history[-1]
	print("    played on %d ticks: %d entities, %d shots in flight at the end" % [original["tick"] - saved["tick"], original["entities"].size(), original["projectiles"].size()])
	session.queue_free()
	map.queue_free()
	await wait_frames(2)

	await _new_map()
	_new_session(GameSession.players_from_state(saved))
	await session.load_state(saved)
	check_eq(SaveCodec.diff(saved, session.save_state()), "", "loading and saving again gives the same save")
	check_eq(session.ais.size(), 2, "the computer players are restored")
	check_eq(session.projectiles.size(), shots, "shots in flight are restored")
	var replay := await _record(30 * 15)
	var loaded: Dictionary = replay[-1]
	check(original["tick"] == loaded["tick"], "both ran to the same tick")
	for i in mini(history.size(), replay.size()):
		var d := SaveCodec.diff(history[i], replay[i])
		if d != "":
			check_eq(d, "", "the loaded game plays on exactly like the original (first difference at tick %d)" % history[i]["tick"])
			break
	await _teardown()


func test_references_survive_a_save() -> void:
	await _new_map()
	var a := Player.new(0, "A", "alliance", 0, true)
	var b := Player.new(1, "B", "federation", 1)
	var players: Array[Player] = [a, b]
	_new_session(players)
	var tank := session.spawn_unit("al_hunter_tank", a, Vector3(0, 0, 10))
	var enemy := session.spawn_unit("fd_heavy_tank", b, Vector3(0, 0, -10))
	session.issue(Command.order(a, [tank], Order.Type.ATTACK, [], enemy))
	session.step(DT)
	enemy.take_damage(1.0, tank)
	var saved := session.save_state()
	var tank_id := tank.entity_id
	var enemy_id := enemy.entity_id
	var enemy_health := enemy.health
	session.queue_free()
	await wait_frames(1)
	_new_session(GameSession.players_from_state(saved))
	await session.load_state(saved)
	var t2: Unit = session.entity(tank_id)
	var e2: Unit = session.entity(enemy_id)
	check(t2 != null and e2 != null, "entities keep their ids")
	if t2 and e2:
		check(t2.order.type == Order.Type.ATTACK and t2.order.target == e2, "the attack order points at the loaded enemy")
		check(e2.last_attacker == t2, "last attacker resolves")
		check_eq(e2.health, enemy_health, "health is kept")
		check(t2.player == session.players[0] and t2.player != a, "owners are the loaded players")
	var u := session.spawn_unit("al_marine", session.players[0], Vector3(5, 0, 10))
	check(u.entity_id > enemy_id, "new entities get fresh ids after a load")
	await _teardown()


## UI, input and AI code only issue commands; nothing there changes the simulation directly. Scenario setup
## in main.gd (spawning, a half-built site) is marked "# setup".
func test_only_commands_change_the_game() -> void:
	var files := ["res://scripts/ai/ai_player.gd", "res://scripts/core/selection_manager.gd",
		"res://scripts/core/build_placer.gd", "res://scripts/core/main.gd", "res://scripts/core/rts_camera.gd"]
	for f in DirAccess.get_files_at("res://scripts/ui"):
		if f.ends_with(".gd"):
			files.append("res://scripts/ui/" + f)
	var forbidden := RegEx.create_from_string(
		"(?<!Command)\\.(give_order|queue_unit|cancel_unit|place_building|produce_unit|enqueue|dequeue|spend|earn|take_damage|die|start_construction|add_build_progress|sell)\\(|rally_point\\s*=[^=]")
	for f in files:
		var lines := FileAccess.get_file_as_string(f).split("\n")
		for i in lines.size():
			var line := lines[i].strip_edges()
			if line.begins_with("#") or line.ends_with("# setup"):
				continue
			var m := forbidden.search(line)
			check(m == null, "%s:%d changes game state directly: %s" % [f.get_file(), i + 1, line])
