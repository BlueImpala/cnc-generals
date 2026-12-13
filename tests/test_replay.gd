extends TestCase
## Module 24: settings, saved games and replays. Goal: settings stick between runs, a saved game loads
## exactly, and a replay plays a whole game.

const MAP_SCENE := "res://scenes/maps/desert_crossing.tscn"
const DT := GameSession.TICK
const TEST_DIR := "user://test_module24"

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
	session.set_physics_process(false)
	session.setup(map, players)
	session.effects.enabled = false


func _teardown() -> void:
	if is_instance_valid(session):
		session.queue_free()
	if is_instance_valid(map):
		map.queue_free()
	await wait_frames(2)


## Step like the game does (GameSession._physics_process): wait while the navigation catches up.
func _run_until(done: Callable, max_ticks: int) -> void:
	var end := session.tick + max_ticks
	while session.tick < end and not done.call():
		if session.can_step():
			session.step(DT)
		else:
			await tree.physics_frame


func _clean_dir(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))


# ------------------------------------------------------------------ settings

func test_settings_stick_between_runs() -> void:
	var path := TEST_DIR.path_join("settings.cfg")
	DirAccess.make_dir_recursive_absolute(TEST_DIR)
	DirAccess.remove_absolute(path)
	var real_path := Prefs.path
	Prefs.load_from(path)                   # a fresh install: defaults
	check_eq(Prefs.volume["Music"], 0.8, "defaults without a settings file")
	check_eq(Prefs.key_of("order_attack_move"), KEY_F, "default key")
	Prefs.set_volume("Music", 0.3)
	Prefs.set_volume("SFX", 0.0)
	Prefs.set_camera(1.7, 0.6, false)
	var clash := Prefs.bind("order_attack_move", KEY_T)
	check_eq(clash, "", "T was free")
	clash = Prefs.bind("order_stop", KEY_G)
	check_eq(clash, "order_guard", "G was Guard's: Guard loses it")
	# applied now
	var music := AudioServer.get_bus_index("Music")
	check(absf(db_to_linear(AudioServer.get_bus_volume_db(music)) - 0.3) < 0.01, "music bus volume set")
	check(AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")), "effects at 0 are muted")
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_T
	ev.pressed = true
	check(InputMap.event_is_action(ev, "order_attack_move"), "T now does attack-move")
	ev.physical_keycode = KEY_F
	check(not InputMap.event_is_action(ev, "order_attack_move"), "F no longer does")
	var up := InputEventKey.new()
	up.physical_keycode = KEY_UP
	up.pressed = true
	check(InputMap.event_is_action(up, "cam_pan_up"), "other keys of an action stay (arrow keys)")
	# "the next run": forget everything and read the file again
	Prefs.path = TEST_DIR.path_join("other.cfg")
	Prefs.reset_all()
	Prefs.load_from(path)
	check_eq(Prefs.volume["Music"], 0.3, "music volume sticks")
	check_eq(Prefs.volume["SFX"], 0.0, "effects volume sticks")
	check_eq([Prefs.camera_pan, Prefs.camera_rotate, Prefs.edge_pan], [1.7, 0.6, false], "camera settings stick")
	check_eq(Prefs.key_of("order_attack_move"), KEY_T, "key binding sticks")
	check_eq(Prefs.key_of("order_guard"), KEY_NONE, "the unbound key stays unbound")
	ev.physical_keycode = KEY_T
	check(InputMap.event_is_action(ev, "order_attack_move"), "and is applied at load")
	Prefs.reset_keys()
	check_eq(Prefs.key_of("order_guard"), KEY_G, "reset puts default keys back")
	# the camera uses them
	var cam := RTSCamera.new()
	tree.root.add_child(cam)
	Prefs.set_camera(2.0, 1.0, true)
	cam.target_focus = Vector2.ZERO
	cam.target_distance = 50.0
	Input.action_press("cam_pan_right")
	cam._process(0.1)
	var fast := cam.target_focus.length()
	cam.target_focus = Vector2.ZERO
	Prefs.set_camera(1.0, 1.0, true)
	cam._process(0.1)
	var normal := cam.target_focus.length()
	Input.action_release("cam_pan_right")
	check(fast > normal * 1.9 and normal > 0.0, "camera pan speed follows the setting (%.2f vs %.2f)" % [fast, normal])
	cam.queue_free()
	Prefs.load_from(real_path)
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(TEST_DIR.path_join("other.cfg"))
	await wait_frames(1)


func test_graphics_options_stick() -> void:
	var file := ConfigFile.new()
	var had_file := file.load(Graphics.SETTINGS_PATH) == OK
	var before_q := Graphics.quality
	var before_o := Graphics.overrides.duplicate()
	Graphics.set_quality("medium")
	Graphics.set_option("glow", false)
	Graphics.set_option("effects", 1.3)
	check_eq(Graphics.options()["glow"], false, "a single option overrides the preset")
	check_eq(Graphics.effects_scale, 1.3, "and is applied")
	var saved := ConfigFile.new()
	saved.load(Graphics.SETTINGS_PATH)
	check_eq(saved.get_value("graphics", "overrides", {}), {"glow": false, "effects": 1.3}, "overrides are saved")
	# what the next run reads
	var g: Node = load("res://scripts/core/graphics.gd").new()
	tree.root.add_child(g)
	check_eq([g.quality, g.options()["glow"], g.options()["effects"]], ["medium", false, 1.3], "a new run starts with them")
	g.free()
	Graphics.set_option("glow", true)
	check(not Graphics.overrides.has("glow"), "setting the preset's own value drops the override")
	Graphics.set_quality("high")
	check(Graphics.overrides.is_empty(), "choosing a preset clears single options")
	# settings screen: builds, and its pickers follow the options
	var panel := SettingsPanel.new()
	tree.root.add_child(panel)
	await wait_frames(1)
	var pick := panel.find_child("Pick_shadow_distance", true, false) as OptionButton
	check(pick != null, "the settings screen has the graphics options")
	Graphics.set_quality("low", false)
	check_eq(pick.selected, 0, "and follows the preset")
	check(panel.find_child("Volume_Music", true, false) != null, "sound page")
	check(panel.find_child("Key_order_stop", true, false) != null, "key bindings page")
	panel.queue_free()
	Graphics.overrides = before_o
	Graphics.set_quality(before_q, false)
	if had_file:
		file.save(Graphics.SETTINGS_PATH)
	else:
		DirAccess.remove_absolute(Graphics.SETTINGS_PATH)
	await wait_frames(1)


# ------------------------------------------------------------------ replays

## A short whole game: two computer players with their bases, and a big army for A sent at B's base.
func _setup_game() -> void:
	await _new_map()
	var a := Player.new(0, "A", "alliance", 0, true)
	var b := Player.new(1, "B", "federation", 1)
	var players: Array[Player] = [a, b]
	_new_session(players)
	session.check_victory = true
	var starts := map.get_start_positions()
	for i in 2:
		var p := session.players[i]
		var toward := (-starts[i]).normalized()
		for bid in GameData.faction(p.faction_id)["start_buildings"]:
			session.spawn_building(bid, p, starts[i], atan2(toward.x, toward.z))
		for uid in GameData.faction(p.faction_id)["start_units"]:
			session.spawn_unit(uid, p, starts[i] + toward * 10.0)
		session.add_ai(p, "hard" if i == 0 else "easy")
	var army := []
	var toward_b := (starts[1] - starts[0]).normalized()
	for k in 14:
		var id: String = ["al_hunter_tank", "al_hunter_tank", "al_rocket_artillery", "al_marine"][k % 4]
		army.append(session.spawn_unit(id, session.players[0], starts[1] * 0.45 + Vector3((k % 5) * 4.0 - 8.0, 0, (k / 5) * 4.0) - toward_b * 10.0))
	session.issue(Command.order_all(session.players[0], army, Order.Type.ATTACK_MOVE, starts[1]))
	await session.settle_navigation()
	session.begin_recording()


func test_replay_plays_a_whole_game() -> void:
	await _setup_game()
	var t0 := Time.get_ticks_msec()
	await _run_until(func(): return session.is_over, 30 * 60 * 6)
	check(session.is_over, "the game ends (tick %d, %d s real)" % [session.tick, (Time.get_ticks_msec() - t0) / 1000])
	var replay_data := session.make_replay({"map": MAP_SCENE})
	var end_hash := session.sync_hash()
	var winner := session.winner_team
	var cmds: Array = replay_data["commands"].filter(func(c): return c["type"] != "_normalize")
	print("    game over at %d:%02d, %d commands, %d sync checks" % [session.tick / 1800, session.tick / 30 % 60, cmds.size(), replay_data["sync"].size()])
	check(cmds.size() > 20, "the computer players gave plenty of commands")
	check(cmds.any(func(c): return c.get("in_step", false)), "commands issued inside steps are marked")
	# through a file and back
	DirAccess.make_dir_recursive_absolute(TEST_DIR)
	var path := TEST_DIR.path_join("game.replay")
	check(SaveFiles.write(path, SaveFiles.header_for("replay", session, {"map": MAP_SCENE}), replay_data), "written")
	var header := SaveFiles.read_header(path)
	check_eq(header.get("map_name"), "Desert Crossing", "the header names the map")
	var loaded := SaveFiles.read_body(path)
	check_eq(SaveCodec.diff(replay_data, loaded), "", "the replay survives the file")
	session.queue_free()
	map.queue_free()
	await wait_frames(2)

	await _new_map()
	_new_session(GameSession.players_from_replay(loaded))
	await session.start_replay(loaded)
	check(session.ais.is_empty(), "no computer players in a replay")
	check(session.issue(Command.order_all(session.players[0], [], Order.Type.STOP, Vector3.ZERO)) == null,
		"commands from outside are refused")
	var finished := [false]
	session.replay_finished.connect(func(): finished[0] = true)
	await _run_until(func(): return finished[0], loaded["end_tick"] + 10)
	check(finished[0], "the replay reports that it finished")
	check_eq(session.replay_desync_tick, -1, "every sync check matches")
	check_eq(session.tick, int(loaded["end_tick"]), "it ends at the same tick")
	check(session.is_over and session.winner_team == winner, "with the same winner")
	check(session.sync_hash() == end_hash, "and the same final state")
	var replayed: Array = session.command_log.filter(func(c): return c["type"] != "_normalize")
	check_eq(replayed.size(), cmds.size(), "every command was applied again")
	await _teardown()
	_clean_dir(TEST_DIR)


## A replay that goes off course says so (here: a unit is moved by hand before it plays).
func test_replay_notices_when_off_course() -> void:
	await _setup_game()
	await _run_until(func(): return false, GameSession.SYNC_EVERY * 2 + 1)
	var r := session.make_replay({"map": MAP_SCENE})
	session.queue_free()
	map.queue_free()
	await wait_frames(2)
	await _new_map()
	_new_session(GameSession.players_from_replay(r))
	var broken: Dictionary = r.duplicate(true)
	for d in broken["start"]["entities"]:
		if d["kind"] == "unit":
			d["transform"].origin += Vector3(6, 0, 0)
			break
	await session.start_replay(broken)
	var seen := [-1]
	session.replay_desynced.connect(func(t): seen[0] = t)
	await _run_until(func(): return session.replay_speed == 0, r["end_tick"] + 5)
	check_eq(seen[0], GameSession.SYNC_EVERY * (session.replay["start"]["tick"] / GameSession.SYNC_EVERY + 1), "the first sync check after the change fails")
	await _teardown()


# ------------------------------------------------------------------ saved games in the real game scene

func test_saved_game_loads_exactly() -> void:
	var old_dir := SaveFiles.save_dir
	SaveFiles.save_dir = TEST_DIR.path_join("saves")
	_clean_dir(SaveFiles.save_dir)
	Game.settings["map"] = MAP_SCENE
	Game.settings["others"] = []
	Game.game_setup = Game.skirmish_match()
	var game: Node = (load(Game.GAME_SCENE) as PackedScene).instantiate()
	tree.root.add_child(game)
	tree.current_scene = game
	while not game.map.is_navigation_ready or game.session.replay_start.is_empty():
		await tree.physics_frame
	var s: GameSession = game.session
	while s.sim_time < 20.0:
		await tree.physics_frame
	game.menus.toggle_pause()
	game.rts_camera.set_yaw_degrees(30.0, true)
	var path: String = game.save_game()
	check(path != "", "saved")
	var saved := SaveFiles.read_body(path)
	check_eq(SaveFiles.list(SaveFiles.save_dir, SaveFiles.SAVE_EXT).size(), 1, "the Load game list shows it")
	check(saved["state"]["entities"].size() >= 6, "with the bases in it")
	var cmds_before := s.command_log.size()
	Game.load_game(path)
	tree.paused = true          # look before anything moves (loading goes on while paused)
	await wait_frames(2)
	game = tree.current_scene
	check(game != null and not game.loading.is_empty(), "a game is loading")
	while game.session._loading or game.session.entities.is_empty():
		await tree.process_frame
	s = game.session
	check_eq(SaveCodec.diff(saved["state"], s.save_state()), "", "the loaded game is exactly the saved one")
	check_eq(s.ais.size(), 1, "the computer player is back")
	check(absf(game.rts_camera.target_yaw - deg_to_rad(30.0)) < 0.001, "the camera is where it was")
	check(s.command_log.size() >= cmds_before, "its replay goes on from the saved one")
	check_eq(s.replay_start.get("tick"), saved["replay"]["start"]["tick"], "from the same start")
	tree.paused = false
	Game.to_menu()
	await wait_frames(3)
	SaveFiles.save_dir = old_dir
	_clean_dir(TEST_DIR.path_join("saves"))
