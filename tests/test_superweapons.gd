extends TestCase
## Module 28: superweapons. Goal: one late-game superweapon per faction, with a countdown everyone sees and
## alerts; firing one changes the game but doesn't instantly decide it.

const MAP_SCENE := "res://scenes/maps/desert_crossing.tscn"
const DT := GameSession.TICK
const SUPERWEAPONS := {"alliance": "al_orbital_uplink", "federation": "fd_missile_silo", "rebels": "rb_scud_battery"}

var map: GameMap
var session: GameSession
var alerts: Array = []       # [player id, kind]


func _setup() -> void:
	map = (load(MAP_SCENE) as PackedScene).instantiate() as GameMap
	tree.root.add_child(map)
	while not map.is_navigation_ready:
		await tree.process_frame
	await tree.physics_frame


func _session(fa: String, fb: String) -> void:
	session = GameSession.new()
	tree.root.add_child(session)
	session.set_physics_process(false)
	var players: Array[Player] = [Player.new(0, "A", fa, 0, true), Player.new(1, "B", fb, 1)]
	session.setup(map, players)
	session.effects.enabled = false
	alerts.clear()
	session.alert.connect(func(p, kind, _t, _pos): alerts.append([p.id, kind]))


func _teardown() -> void:
	if is_instance_valid(session):
		session.queue_free()
	if is_instance_valid(map):
		map.queue_free()
	await wait_frames(2)


func _steps(seconds: float) -> void:
	for i in int(ceil(seconds / DT)):
		session.step(DT)


## A's superweapon (with power to run it) behind its HQ at the south start.
func _superweapon_for(p: Player) -> Building:
	var base := Vector3(0, 0, 70) if p.id == 0 else Vector3(0, 0, -70)
	for k in 2:
		var plant: String = GameData.faction(p.faction_id)["builder"].get_slice("_", 0) + "_power_plant"
		if not GameData.building(plant).is_empty():
			session.spawn_building(plant, p, base + Vector3(-25 + k * 10, 0, 0))
	var b := session.spawn_building(SUPERWEAPONS[p.faction_id], p, base + Vector3(14, 0, 0), 0.0, false)
	return b


## A base for B in the north: HQ, two production buildings and a crowd of units around them.
func _target_base(p: Player) -> Dictionary:
	var f := GameData.faction(p.faction_id)
	var center := Vector3(0, 0, -40)
	var hq := session.spawn_building(f["start_buildings"][0], p, center)
	var others: Array = []
	var prefix: String = String(f["builder"]).get_slice("_", 0)
	for k in 2:
		var id: String = prefix + ("_barracks" if k == 0 else "_refinery")
		others.append(session.spawn_building(id, p, center + Vector3(-15 + k * 30, 0, 4)))
	# Units are placed on the navigation mesh: wait until it has these buildings cut out (and the last
	# session's taken away), or a slow rebake moves them somewhere else.
	session.step(DT)
	await map.navigation_changed
	var units: Array = []
	var fighters: Array = f["units"].keys().filter(func(u): return GameData.unit(u).get("category", "") != "air" \
		and not GameData.unit(u).get("abilities", []).has("build"))
	for k in 10:
		units.append(session.spawn_unit(fighters[k % fighters.size()], p, center + Vector3(-9 + (k % 5) * 4.5, 0, 9 + (k / 5) * 4.0)))
	session.spawn_unit(f["builder"], p, center + Vector3(0, 0, -30))     # far away: B can rebuild
	return {"hq": hq, "buildings": others, "units": units, "center": center}


func test_one_superweapon_per_faction() -> void:
	check_eq(GameData.errors, [] as Array[String], "the data checks out")
	for f in SUPERWEAPONS:
		var list := GameData.buildings_of(f).filter(func(d): return d.has("superweapon"))
		check_eq(list.size(), 1, "%s has one superweapon" % f)
		if list.size() != 1:
			continue
		var d: Dictionary = list[0]
		check_eq(d["id"], SUPERWEAPONS[f], "%s: %s" % [f, d["name"]])
		check(d.get("unique", false), "it is unique")
		check(int(d["cost"]) >= 3000 and not d.get("requires", []).is_empty(), "late game: expensive, with requirements")
		check(float(d["superweapon"]["charge"]) >= 300.0, "and charges for at least 5 minutes")
		check(FileAccess.file_exists(d["model"]), "it has a model")
	await wait_frames(1)


func test_countdown_and_alerts() -> void:
	await _setup()
	_session("alliance", "federation")
	var a := session.players[0]
	var b := session.players[1]
	var sw := _superweapon_for(a)
	check_eq(session.superweapons().size(), 0, "a construction site isn't a superweapon yet")
	session.building_completed(sw)
	check(alerts.has([1, "superweapon_detected"]), "the enemy is told when one is finished")
	check(not alerts.has([0, "superweapon_detected"]), "(not the owner)")
	check_eq(session.build_problem(a, sw.def_id), "Only one allowed", "only one per player")
	var charge := float(session.superweapon_of(sw)["charge"])
	check_eq(session.superweapon_time_left(sw), charge, "the countdown starts full")
	check(session.superweapon_problem(sw).begins_with("Ready in"), "it can't fire yet")
	_steps(10.0)
	check(absf(session.superweapon_time_left(sw) - (charge - 10.0)) < 0.1, "and counts down")
	# without power the countdown waits
	for e in session.buildings_of(a, "power"):
		e.die()
	_steps(1.0)
	var t := session.superweapon_time_left(sw)
	_steps(5.0)
	check_eq(session.superweapon_time_left(sw), t, "low power pauses the countdown")
	session.spawn_building("al_power_plant", a, Vector3(-30, 0, 85))
	session.spawn_building("al_power_plant", a, Vector3(-40, 0, 85))
	sw.sw_charge = charge - 2.0       # skip ahead
	alerts.clear()
	_steps(3.0)
	check_eq(session.superweapon_time_left(sw), 0.0, "ready")
	check(alerts.has([0, "superweapon_ready"]), "the owner is told it is ready")
	check(alerts.has([1, "enemy_superweapon_ready"]), "and so is the enemy")
	# the charge survives a save
	var saved := session.save_state()
	var d: Dictionary = saved["entities"].filter(func(x): return x["id"] == sw.entity_id)[0]
	check_eq(d["sw_charge"], charge, "the charge is saved")
	# firing: only the owner, only when ready
	check(session.issue(Command.superweapon(b, sw, Vector3.ZERO)) is String, "the enemy can't fire it")
	alerts.clear()
	check_eq(session.issue(Command.superweapon(a, sw, Vector3(0, 0, -40))), "", "the owner fires it")
	check(alerts.has([1, "superweapon_launch"]), "the enemy is warned of the launch")
	check(session.superweapon_time_left(sw) == charge, "and the countdown starts again")
	check(session.issue(Command.superweapon(a, sw, Vector3(0, 0, -40))) != "", "it can't fire twice")
	await _teardown()


## Every faction's superweapon, fired at the middle of a Rebel base (the weakest HQ): it wrecks the area but
## the base and the player survive.
func test_strike_hurts_but_does_not_decide() -> void:
	await _setup()
	for f in SUPERWEAPONS:
		_session(f, "rebels")
		session.check_victory = true
		var a := session.players[0]
		var sw := _superweapon_for(a)
		session.building_completed(sw)
		sw.sw_charge = float(session.superweapon_of(sw)["charge"])
		var target: Dictionary = await _target_base(session.players[1])
		var value_before := _value(session.players[1])
		session.step(DT)
		check_eq(session.fire_superweapon(sw, target["center"] + Vector3(0, 0, 4)), "", "%s fires" % f)
		_steps(float(session.superweapon_of(sw)["delay"]) + 6.0)
		var hq: Building = target["hq"]
		var units_dead: int = target["units"].filter(func(u): return not is_instance_valid(u) or not u.is_alive()).size()
		var lost := 1.0 - _value(session.players[1]) / value_before
		var hq_left := hq.health / hq.max_health if is_instance_valid(hq) and hq.is_alive() else 0.0
		print("    %s: %d/10 units killed, HQ at %d%%, %d%% of the base's value gone" % [f, units_dead, roundi(hq_left * 100), roundi(lost * 100)])
		check(units_dead >= 5, "%s kills most units under it" % f)
		check(lost >= 0.25, "%s destroys a good part of the base" % f)
		check(hq_left > 0.2, "%s: the HQ survives" % f)
		check(not session.players[1].defeated and not session.is_over, "%s: the game goes on" % f)
		session.queue_free()
		await wait_frames(2)
	await _teardown()


## What a player has standing, by cost weighted with health.
func _value(p: Player) -> float:
	var v := 0.0
	for e in session.entities:
		if e.player == p and e.is_alive():
			v += float(e.def.get("cost", 0)) * e.health / e.max_health
	return v


func test_ai_fires_its_superweapon() -> void:
	await _setup()
	_session("federation", "alliance")
	var a := session.players[0]
	var ai := session.add_ai(a, "normal")
	session.spawn_building("fd_hq", a, Vector3(0, 0, 80))
	var sw := _superweapon_for(a)
	session.building_completed(sw)
	await _target_base(session.players[1])
	check(not "fd_missile_silo" in ai.powers_used, "not before it is ready")
	_steps(3.0)
	check(not "fd_missile_silo" in ai.powers_used, "(still charging)")
	sw.sw_charge = float(session.superweapon_of(sw)["charge"])
	_steps(2.0)
	check("fd_missile_silo" in ai.powers_used, "the computer fires it once ready")
	check(session._strikes.size() >= 1 and session._strikes.any(func(s): return s.has("spec")), "a strike is on its way")
	var hit: Vector3 = session._strikes.filter(func(s): return s.has("spec"))[0]["pos"]
	check(hit.distance_to(Vector3(0, 0, -40)) < 25.0, "at the enemy base (%d, %d)" % [hit.x, hit.z])
	check(ai.BUILD_ORDER.has("missile_silo"), "and its build order has one")
	await _teardown()


## In the game scene: everyone's superweapons are listed with their countdowns; you can fire your own.
func test_everyone_sees_the_countdown() -> void:
	Game.settings["map"] = MAP_SCENE
	Game.settings["others"] = []
	Game.game_setup = Game.skirmish_match()
	var game: Node = (load(Game.GAME_SCENE) as PackedScene).instantiate()
	tree.root.add_child(game)
	tree.current_scene = game
	while not game.map.is_navigation_ready or game.session.entities.is_empty():
		await tree.physics_frame
	var s: GameSession = game.session
	var me := s.local_player
	var enemy := s.players[1]
	var theirs := s.spawn_building(SUPERWEAPONS[enemy.faction_id], enemy, s.map.get_start_positions()[1] * 0.8)   # setup
	await wait_frames(2)
	var box: VBoxContainer = game.hud.superweapon_box
	var shown: Array = box.get_children().filter(func(l): return l.visible).map(func(l): return l.text)
	check_eq(shown.size(), 1, "the enemy's superweapon is listed")
	check(shown.size() == 1 and shown[0].contains(s.superweapon_of(theirs)["name"]) and shown[0].contains(enemy.name), "with its name and owner: %s" % [shown])
	check(game.hud.commander_bar.sw_buttons.is_empty(), "no fire button for theirs")
	var mine := s.spawn_building(SUPERWEAPONS[me.faction_id], me, s.map.get_start_positions()[0] * 0.8)   # setup
	await wait_frames(2)
	game.hud.commander_bar.refresh()
	check_eq(game.hud.commander_bar.sw_buttons.size(), 1, "a fire button for ours")
	var btn: Button = game.hud.commander_bar.sw_buttons.values()[0] if not game.hud.commander_bar.sw_buttons.is_empty() else null
	check(btn != null and btn.disabled, "disabled while charging")
	mine.sw_charge = 10000.0     # setup
	game.hud.commander_bar.refresh()
	check(btn != null and not btn.disabled and btn.text.contains("READY"), "ready to fire")
	game.hud.commander_bar.fire(mine)
	check(game.selection.mode == SelectionManager.Mode.POWER, "clicking it aims the superweapon")
	check_eq(game.selection.use_power_at(s.map.get_start_positions()[1] * 0.7), "", "and a click on the map fires it")
	check(s.superweapon_time_left(mine) > 0.0, "it is charging again")
	Game.to_menu()
	await wait_frames(3)
