extends Node
## Entry point. Loads the map, starts a game session (players + starting units),
## the selection/order controls, the HUD and an optional debug overlay (F3).
## Command-line options (after --):
##   battle              (with sandbox) both squads start close to the middle and attack-move at each other
##   army                (with sandbox) three times as many Alliance units, starting in the base
##   veterans            (with sandbox) units get ranks 0-3 and you get 5 command points and an HQ (Module 26)
##   superweapon         (with sandbox) both sides get their superweapon, ready; yours fires at the enemy squad
##   select_all          (with sandbox) start with your squad selected and heading toward the enemy
##   rebels              (with sandbox) the enemy side plays the Rebels instead of the Federation (screenshots)
##   base                start with a built Alliance base, a building going up and the Builder placing a turret
##   damaged             (with base) base buildings at the three damage stages (Module 18 screenshots)
##   endscreen           show the victory screen right away (screenshots)
##   nomusic             no music
##   noai                the enemy does nothing (default: computer player on Normal)
##   ai=easy|normal|hard computer difficulty
##   sandbox             spawn mixed squads for both sides near the middle of the map (testing orders)
##   overview            fixed top-down camera over the whole map (screenshots)
##   showpaths           draw computed routes from base 1 to base 2 and to every oil field
##   cam_zoom=0.5        start zoom (0 = closest, 1 = farthest)
##   cam_yaw=45          start rotation in degrees
##   cam_focus=x,z       start looking at this map position instead of the home base
##   perflog             print frame time, draw calls and live effects every 2 seconds (performance checks)
##   nethost=URL / netjoin=URL  (main menu) host or join an online game automatically (testing)
##   netai               online: a computer player plays your side through commands (testing)
##   quit_on_end         print the result and quit when the game ends (testing)
##   netlog              online: print the connection state every 5 seconds
##   map=NAME            play on data/maps/NAME (e.g. frozen_valley), with that map's default players
##   watch               all slots are computer players; you watch (testing, with map=)
##   nofog               no fog of war (Module 31)
##   mission=ID          play data/missions/ID.json (Module 29); with nobriefing, start without the briefing
##   load=PATH           load a saved game (a file from the Load game list; Module 24)
##   replay=PATH         watch a replay (a file from the Replays list; Module 24)
## A game started from Game.load_game() continues a saved game; one from Game.watch_replay() plays a replay.

@export_file("*.tscn") var map_path := "res://scenes/maps/desert_crossing.tscn"

var map: GameMap
var camera: Camera3D          # the active camera
var rts_camera: RTSCamera     # null in overview mode
var session: GameSession
var selection: SelectionManager
var placer: BuildPlacer
var command_panel: CommandPanel
var hud: Hud
var sfx: Sfx
var menus: GameMenus
var net_sync: NetSync          # online games only
var online := false
var _net_ai: AIPlayer          # netai: plays the local side of an online client
var _debug_label: Label
var _starts: Array[int] = []    # start position index per player
var loading := {}               # the saved game being continued (SaveFiles), else empty
var replay := {}                # the replay being watched, else empty
var replay_bar: ReplayBar
var mission: Mission            # Module 29: the mission being played, or null
var mission_panel: MissionPanel
var fog_view: FogView                # Module 31


func _ready() -> void:
	# only the simulation (GameSession) is interpolated between ticks; camera, cursors and ghosts move per frame
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("map="):
			Game.settings["map"] = "res://scenes/maps/%s.tscn" % a.get_slice("=", 1)
			Game.settings["others"] = []
			Game.game_setup = Game.skirmish_match()
	if "watch" in args:
		if Game.game_setup.is_empty():
			Game.game_setup = Game.skirmish_match()
		Game.game_setup["slots"][0]["kind"] = "ai"
	for a in args:
		if a.begins_with("load="):
			Game.pending_load = SaveFiles.read_body(a.get_slice("=", 1))
		elif a.begins_with("replay="):
			Game.pending_replay = SaveFiles.read_body(a.get_slice("=", 1))
	loading = Game.pending_load
	replay = Game.pending_replay
	Game.pending_load = {}
	Game.pending_replay = {}
	if not loading.is_empty():
		Game.game_setup = loading["setup"]
	elif not replay.is_empty():
		Game.game_setup = replay["setup"]
	if not Game.game_setup.is_empty():
		map_path = Game.game_setup.get("map", map_path)
	map = (load(map_path) as PackedScene).instantiate() as GameMap
	add_child(map)
	_place_camera("overview" in args)
	if "overview" in args:
		var env := (map.get_node("WorldEnvironment") as WorldEnvironment).environment
		env.fog_enabled = false
	if "showpaths" in args:
		map.navigation_ready.connect(_draw_debug_paths)
	_start_session("sandbox" in args)
	_build_debug_overlay()
	print("Iron Front: loaded '%s' (%d start positions)" % [map.map_name, map.get_start_positions().size()])


func _place_camera(overview: bool) -> void:
	if overview:
		camera = Camera3D.new()
		camera.far = 600.0
		camera.fov = 60
		add_child(camera)
		var k := maxf(map.map_size.x, map.map_size.y) / 200.0
		camera.position = Vector3(0, 190, 40) * k
		camera.look_at(Vector3(0, 0, 4) * k)
		camera.current = true
		return
	rts_camera = RTSCamera.new()
	rts_camera.name = "RTSCamera"
	add_child(rts_camera)
	var starts := map.get_start_positions()
	var slots: Array = Game.game_setup.get("slots", [])
	var mine := clampi(int(Game.game_setup.get("local_slot", 0)), 0, starts.size() - 1)
	if mine < slots.size():
		mine = clampi(int(slots[mine].get("start", mine)), 0, starts.size() - 1)
	rts_camera.setup(map, starts[mine])        # start looking at our own base
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("cam_zoom="):
			rts_camera.set_zoom(float(arg.get_slice("=", 1)), true)
		elif arg.begins_with("cam_yaw="):
			rts_camera.set_yaw_degrees(float(arg.get_slice("=", 1)), true)
		elif arg.begins_with("cam_focus="):
			var xz := arg.get_slice("=", 1).split(",")
			rts_camera.focus_on(map.ground(Vector2(float(xz[0]), float(xz[1]))), true)
	camera = rts_camera.camera


func _start_session(sandbox: bool) -> void:
	session = GameSession.new()
	session.name = "Session"
	add_child(session)
	# one player per slot of the match (a skirmish when the scene was started directly)
	var m: Dictionary = Game.game_setup if not Game.game_setup.is_empty() else Game.skirmish_match()
	if sandbox and "rebels" in OS.get_cmdline_user_args() and m["slots"].size() > 1:
		m = m.duplicate(true)
		m["slots"][1]["faction"] = "rebels"
	online = m.get("online", false) and Net.in_room() and loading.is_empty() and replay.is_empty()
	var players: Array[Player] = []
	if not loading.is_empty():
		players = GameSession.players_from_state(loading["state"])
	elif not replay.is_empty():
		players = GameSession.players_from_replay(replay)
	for i in (m["slots"].size() if players.is_empty() else 0):
		var slot: Dictionary = m["slots"][i]
		var p := Player.new(i, slot["name"], slot["faction"], slot["team"], i == int(m.get("local_slot", 0)))
		var c: Variant = slot.get("color", "")
		p.color = c if c is Color else Game.COLORS.get(c, GameData.color_of(slot["faction"]))
		p.is_ai = slot["kind"] == "ai"
		players.append(p)
		_starts.append(int(slot.get("start", i)))
	session.setup(map, players)
	var args := OS.get_cmdline_user_args()
	if m.has("mission"):
		var md := Mission.load_data(m["mission"])
		if not md.is_empty():
			mission = Mission.new(session, md)
			mission.brain = replay.is_empty()       # (network clients never step the game, so never run it)
			session.mission = mission
			session.check_victory = md.get("elimination", false)
	if online:
		net_sync = NetSync.new()
		net_sync.name = "NetSync"
		add_child(net_sync)
		net_sync.setup(Net, session, m)
		if "netlog" in args:
			net_sync.log_every = 5.0
		if net_sync.is_host:
			for i in m["slots"].size():
				if m["slots"][i]["kind"] == "ai":
					session.add_ai(players[i], m["slots"][i].get("difficulty", "normal"))
			session.check_victory = true
	elif not loading.is_empty() or not replay.is_empty():
		pass                      # the save brings its computer players; a replay needs none
	elif mission:
		for i in m["slots"].size():     # computer players; "scripted" ones only do what the mission says
			if m["slots"][i]["kind"] == "ai" and not m["slots"][i].get("scripted", false):
				session.add_ai(players[i], m["slots"][i].get("difficulty", "normal"))
	elif not sandbox and not "noai" in args and not "base" in args:
		for i in m["slots"].size():
			if m["slots"][i]["kind"] == "ai":
				var level: String = m["slots"][i].get("difficulty", "normal")
				for a in args:
					if a.begins_with("ai="):
						level = a.get_slice("=", 1)
				session.add_ai(players[i], level)
		session.check_victory = true
	# fog of war (Module 31): on unless the match turns it off; a saved game or the host's game brings its own
	if m.get("fog", true) and not sandbox and not "nofog" in args and loading.is_empty() and replay.is_empty() \
			and (net_sync == null or net_sync.is_host):
		session.enable_fog()
	if replay.is_empty() and session.local_player:
		fog_view = FogView.new()
		fog_view.name = "FogView"
		add_child(fog_view)
		fog_view.setup(session, session.local_player.team)
	sfx = Sfx.new()
	sfx.name = "Sfx"
	add_child(sfx)
	sfx.listen_to(session)
	if not "nomusic" in args:
		sfx.play_music()
	menus = GameMenus.new()
	menus.name = "Menus"
	add_child(menus)
	menus.setup(session, sfx)
	menus.save_callback = save_game
	if mission:
		mission_panel = MissionPanel.new()
		mission_panel.name = "MissionPanel"
		add_child(mission_panel)
		mission_panel.setup(mission, loading.is_empty() and replay.is_empty() and not "nobriefing" in args)
	if not replay.is_empty():
		menus.set_replay(true)
	elif not online or (net_sync and net_sync.is_host):
		session.game_over.connect(func(_team): _save_replay())
	if "quit_on_end" in args:
		session.game_over.connect(func(team):
			var t := int(session.sim_time)
			print("GAME OVER at %d:%02d, winner team %d, I am team %d" % [t / 60, t % 60, team, session.local_player.team])
			for p in session.players:
				print("  %s: built %d units / %d buildings, killed %d / %d" % [p.name, p.units_built, p.buildings_built, p.units_killed, p.buildings_destroyed])
			get_tree().create_timer(1.0).timeout.connect(get_tree().quit))
	if net_sync and "netai" in args:
		if net_sync.is_host:
			session.add_ai(session.local_player, "hard")
		else:
			_net_ai = session.add_ai(session.local_player, "easy")
			session.ais.erase(_net_ai)        # a replica doesn't step; main ticks it
	if net_sync:
		menus.set_online(true)
		net_sync.status.connect(menus.show_status)
		menus.show_status("Waiting for the host..." if not net_sync.is_host else "Waiting for the other players to load...")
	if rts_camera:
		selection = SelectionManager.new()
		selection.name = "Selection"
		add_child(selection)
		selection.setup(session, rts_camera)
		placer = BuildPlacer.new()
		placer.name = "BuildPlacer"
		add_child(placer)
		placer.setup(session, rts_camera)
		selection.placer = placer
		hud = Hud.new()
		hud.name = "Hud"
		add_child(hud)
		hud.setup(session, selection, rts_camera, placer)
		hud.menu_pressed.connect(func(): menus.toggle_pause())
		command_panel = hud.command_panel
		sfx.listen_to_ui(selection, command_panel, placer)
		if not replay.is_empty():
			command_panel.visible = false     # nothing can be ordered in a replay
			replay_bar = ReplayBar.new()
			replay_bar.name = "ReplayBar"
			add_child(replay_bar)
			replay_bar.setup(session, replay)
	if map.is_navigation_ready:
		_spawn_start_units(sandbox)
	else:
		map.navigation_ready.connect(_spawn_start_units.bind(sandbox), CONNECT_ONE_SHOT)


func _spawn_start_units(sandbox: bool) -> void:
	if net_sync and not net_sync.is_host:
		net_sync.announce_loaded()    # the host sends the whole game, start units included
		return
	if not loading.is_empty():
		await _continue_saved_game()
		return
	if not replay.is_empty():
		await session.start_replay(replay)
		return
	var starts := map.get_start_positions()
	if mission:
		mission.place_start()
	for i in (0 if mission else session.players.size()):
		var p := session.players[i]
		var base := starts[_starts[i] if i < _starts.size() else i]
		var toward := (-base).normalized()
		for bid in GameData.faction(p.faction_id).get("start_buildings", []):
			session.spawn_building(bid, p, base, atan2(toward.x, toward.z))
		var j := 0
		for uid in GameData.faction(p.faction_id).get("start_units", []):
			session.spawn_unit(uid, p, base + toward * (10.0 + j * 4.0), atan2(toward.x, toward.z))
			j += 1
	if sandbox:
		_spawn_sandbox()
	if "base" in OS.get_cmdline_user_args():
		_spawn_demo_base()
	if net_sync:
		net_sync.host_ready = true
	if "endscreen" in OS.get_cmdline_user_args():
		menus.show_end(true)     # screenshots of the end screen
	# record the replay from here: the start buildings must be in the navigation first (see GameSession)
	await session.settle_navigation()
	if is_instance_valid(session):
		session.begin_recording()


## Continue the saved game in `loading`: its state, its replay so far and where the camera was.
func _continue_saved_game() -> void:
	await session.load_state(loading["state"])
	if not is_instance_valid(session):
		return
	var r: Dictionary = loading.get("replay", {})
	if not r.is_empty():
		session.replay_start = r["start"]
		session.command_log.assign(r["commands"])
		session.sync = r["sync"].duplicate()
	var cam: Dictionary = loading.get("camera", {})
	if rts_camera and not cam.is_empty():
		rts_camera.target_yaw = cam["yaw"]
		rts_camera.target_distance = cam["distance"]
		var f: Vector2 = cam["focus"]
		rts_camera.focus_on(Vector3(f.x, 0, f.y), true)


## Save the game in progress (offline only; the pause menu's Save game). Returns the file, or "" if it failed.
func save_game(name := "") -> String:
	if online or not replay.is_empty() or session.is_over:
		return ""
	var setup: Dictionary = Game.game_setup if not Game.game_setup.is_empty() else Game.skirmish_match()
	var header := SaveFiles.header_for("save", session, setup, name)
	var body := {"setup": setup, "state": session.save_state(), "replay": session.make_replay(setup)}
	if rts_camera:
		body["camera"] = {"focus": rts_camera.target_focus, "yaw": rts_camera.target_yaw, "distance": rts_camera.target_distance}
	var path := SaveFiles.new_path(SaveFiles.save_dir, SaveFiles.SAVE_EXT, header["map_name"])
	if not SaveFiles.write(path, header, body):
		return ""
	SaveFiles.prune(SaveFiles.save_dir, SaveFiles.SAVE_EXT, SaveFiles.MAX_SAVES)
	print("Saved the game to ", path)
	return path


## A finished game's replay, kept with the others (the oldest go). Returns the file, or "".
func _save_replay() -> String:
	if session.replay_start.is_empty():
		return ""
	var setup: Dictionary = Game.game_setup if not Game.game_setup.is_empty() else Game.skirmish_match()
	var header := SaveFiles.header_for("replay", session, setup)
	var me := session.local_player
	header["result"] = "" if me == null else ("Victory" if session.winner_team == me.team else "Defeat")
	var path := SaveFiles.new_path(SaveFiles.replay_dir, SaveFiles.REPLAY_EXT, header["map_name"])
	if not SaveFiles.write(path, header, session.make_replay(setup)):
		return ""
	SaveFiles.prune(SaveFiles.replay_dir, SaveFiles.REPLAY_EXT, SaveFiles.MAX_REPLAYS)
	print("Saved the replay to ", path)
	menus.replay_ready(path)
	return path


## A built-up Alliance base for screenshots: finished buildings, a Helipad under construction and the
## Builder in placement mode with a Missile Turret ghost.
func _spawn_demo_base() -> void:
	var me := session.players[0]
	var base := map.get_start_positions()[0]
	var toward := (-base).normalized()
	var yaw := snappedf(atan2(toward.x, toward.z), PI / 2.0)
	me.money = 8000
	for id in ["al_power_plant", "al_refinery", "al_barracks", "al_war_factory", "al_power_plant"]:
		var spot := session.find_building_spot(id, base + toward * 22.0, yaw)
		if spot != Vector3.INF:
			session.spawn_building(id, me, spot, yaw)
	var spot := session.find_building_spot("al_helipad", base + toward * 30.0, yaw)
	var builder := session.spawn_unit("al_builder", me, base + toward * 24.0 + Vector3(4, 0, 0), yaw)
	var heli: Building = session.issue(Command.place(me, builder, "al_helipad", spot, yaw))
	if heli:
		heli.add_build_progress(0.45)   # setup
	var b2 := session.spawn_unit("al_builder", me, base + toward * 14.0, yaw)
	var rax := session.buildings_of(me, "production").filter(func(b): return b.def_id == "al_barracks")
	if not rax.is_empty():
		session.issue(Command.train(me, rax[0], "al_marine"))
		session.issue(Command.train(me, rax[0], "al_missile_trooper"))
	if "damaged" in OS.get_cmdline_user_args():
		# Module 18 screenshots: the three damage stages side by side, nothing in placement mode
		var k := 0
		for bld in session.buildings_of(me):
			if bld.is_complete and bld.role != "hq":
				bld.take_damage(bld.max_health * [0.0, 0.45, 0.8][k % 3])   # setup
				k += 1
		rts_camera.focus_on(base + toward * 22.0, true)
		return
	if selection:
		selection.set_selection([b2])
		placer.begin(b2, "al_missile_turret")
		placer.update_at(session.find_building_spot("al_missile_turret", base + toward * 12.0 + Vector3(-6, 0, 6), yaw))
		rts_camera.focus_on(base + toward * 18.0, true)


## Two mixed squads facing each other between the bases, plus a damaged unit to show health bars.
func _spawn_sandbox() -> void:
	var starts := map.get_start_positions()
	var squads := {
		0: ["al_marine", "al_marine", "al_marine", "al_marine", "al_missile_trooper", "al_missile_trooper",
			"al_hunter_tank", "al_hunter_tank", "al_rocket_artillery", "al_oil_truck", "al_attack_helicopter"],
		1: ["fd_conscript", "fd_conscript", "fd_conscript", "fd_conscript", "fd_flame_trooper",
			"fd_heavy_tank", "fd_heavy_tank", "fd_siege_tank", "fd_flak_truck", "fd_oil_truck"],
	}
	if "rebels" in OS.get_cmdline_user_args():
		squads[1] = ["rb_militia", "rb_militia", "rb_militia", "rb_rpg_team", "rb_rpg_team",
			"rb_technical", "rb_technical", "rb_quad_cannon", "rb_quad_cannon", "rb_oil_truck", "rb_builder"]
	var army := "army" in OS.get_cmdline_user_args()
	var battle := "battle" in OS.get_cmdline_user_args()
	if army:
		squads[0] = squads[0] + squads[0] + squads[0]
	for i in squads:
		var p := session.players[i]
		var base := starts[_starts[i] if i < _starts.size() else i]
		var toward := (-base).normalized()
		var right := toward.cross(Vector3.UP)
		var list: Array = squads[i]
		var cols := 6 if list.size() > 16 else 4
		var origin := base + toward * (4.0 if list.size() > 16 else 26.0)
		if battle:
			origin = base * 0.3
		for k in list.size():
			var pos := origin + right * ((k % cols) - (cols - 1) / 2.0) * 4.5 + toward * floorf(float(k) / cols) * 4.5
			session.spawn_unit(list[k], p, pos, atan2(toward.x, toward.z))
	if "veterans" in OS.get_cmdline_user_args():
		for i in squads:
			var k := 0
			for u in session.units_of(session.players[i]):
				u.set_rank(k % 4)
				k += 1
		session.players[0].command_points = 5
		var toward0 := (-starts[0]).normalized()
		if session.buildings_of(session.players[0], "hq").is_empty():
			session.spawn_building(GameData.faction(session.players[0].faction_id)["start_buildings"][0], session.players[0],
				starts[0] - toward0 * 8.0, atan2(toward0.x, toward0.z))
	if "superweapon" in OS.get_cmdline_user_args():
		_spawn_superweapons(starts)
	var hurt := session.units_of(session.players[0])
	if hurt.size() > 2:
		hurt[2].take_damage(hurt[2].max_health * 0.45)   # setup
	if battle:
		for i in 2:
			var fighters := session.units_of(session.players[i]).filter(func(u): return u.can_attack())
			session.issue(Command.order_all(session.players[i], fighters, Order.Type.ATTACK_MOVE, starts[1 - i] * 0.3))
	if selection and "select_all" in OS.get_cmdline_user_args():
		var mine := hurt.filter(func(u): return u.def_id != "al_builder")
		selection.set_selection(mine)
		selection.move(mine, map.ground(Vector2.ZERO).lerp(starts[0], 0.45))


## Module 28 screenshots: a ready superweapon for each side; ours fires at the enemy squad.
func _spawn_superweapons(starts: Array[Vector3]) -> void:
	for i in 2:
		var p := session.players[i]
		var id: String = GameData.buildings_of(p.faction_id).filter(func(d): return d.has("superweapon"))[0]["id"]
		var toward := (-starts[i]).normalized()
		var spot := session.find_building_spot(id, starts[i] + toward * 20.0 + toward.cross(Vector3.UP) * 18.0)
		if spot == Vector3.INF:
			continue
		var b := session.spawn_building(id, p, spot, atan2(toward.x, toward.z))
		b.sw_charge = 100000.0      # setup
	var target := session.units_of(session.players[1]).filter(func(u): return u.can_attack())
	var mine := session.superweapons().filter(func(b): return b.player == session.players[0])
	if not target.is_empty() and not mine.is_empty():
		session.issue(Command.superweapon(session.players[0], mine[0], target[0].global_position))


func _build_debug_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	_debug_label = Label.new()
	_debug_label.position = Vector2(12, 70)
	_debug_label.visible = false
	_debug_label.add_theme_font_size_override("font_size", 14)
	_debug_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_debug_label.add_theme_constant_override("outline_size", 6)
	layer.add_child(_debug_label)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_toggle"):
		_debug_label.visible = not _debug_label.visible
	elif event.is_action_pressed("debug_reload_data"):
		var ok := GameData.reload()
		print("GameData reloaded: ", "OK" if ok else "%d error(s)" % GameData.errors.size())


func _physics_process(_delta: float) -> void:
	if _net_ai and net_sync.running and not session.is_over:
		_net_ai.tick(GameSession.TICK)


var _perf_timer := 0.0
var _perf_frames := 0
var _perf_worst := 0.0


func _process(_delta: float) -> void:
	if "perflog" in OS.get_cmdline_user_args():
		_perf_log(_delta)
	if _debug_label.visible:
		var cam_info := ""
		if rts_camera:
			var f := rts_camera.focus_point()
			cam_info = "  |  camera (%.0f, %.0f) zoom %d%% yaw %d°" % [f.x, f.z, rts_camera.zoom_fraction() * 100, wrapi(roundi(rad_to_deg(rts_camera.yaw)), 0, 360)]
		if selection:
			var sel := selection.selected
			cam_info += "  |  selected %d%s" % [sel.size(), "  [ATTACK-MOVE]" if selection.mode == SelectionManager.Mode.ATTACK_MOVE else ""]
			if sel.size() == 1 and sel[0] is Unit:
				cam_info += " (%s, %s)" % [sel[0].def.get("name", ""), sel[0].order.type_name()]
		_debug_label.text = "IRON FRONT  |  %s  |  FPS %d  |  %s, %s%s  |  data: %d units, %d buildings, %d weapons%s  |  F3: debug  F5: reload data" % [
			map.map_name, Engine.get_frames_per_second(), Graphics.renderer_name(), Graphics.PRESET_NAMES[Graphics.quality],
			cam_info, GameData.units.size(), GameData.buildings.size(),
			GameData.weapons.size(), "" if GameData.errors.is_empty() else "  (%d DATA ERRORS)" % GameData.errors.size()]


func _draw_debug_paths() -> void:
	var starts := map.get_start_positions()
	var targets: Array[Vector3] = [starts[1]]
	targets.append_array(map.get_oil_field_positions())
	var mesh := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.15, 0.6)
	mat.no_depth_test = true
	for t in targets:
		var path := map.find_path(starts[0], t)
		mesh.surface_begin(Mesh.PRIMITIVE_LINES, mat)
		for i in range(1, path.size()):
			for off in [Vector3.ZERO, Vector3(0.4, 0, 0), Vector3(0, 0, 0.4)]:   # thicker line
				mesh.surface_add_vertex(path[i - 1] + Vector3(0, 0.6, 0) + off)
				mesh.surface_add_vertex(path[i] + Vector3(0, 0.6, 0) + off)
		mesh.surface_end()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	add_child(mi)


## `perflog`: one line every 2 s of real time: frames, average and worst CPU frame time, draw calls, objects,
## live particles and effect lights.
func _perf_log(_delta: float) -> void:
	var ms := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	_perf_frames += 1
	_perf_worst = maxf(_perf_worst, ms)
	_perf_timer += Performance.get_monitor(Performance.TIME_PROCESS) + 0.000001
	var now := Time.get_ticks_msec() / 1000.0
	if not has_meta("perf_t0"):
		set_meta("perf_t0", now)
	if now - float(get_meta("perf_t0")) < 2.0:
		return
	var particles := 0
	var lights := 0
	if session and session.effects:
		for n in session.effects.get_children():
			if n is CPUParticles3D:
				particles += (n as CPUParticles3D).amount
			elif n is OmniLight3D:
				lights += 1
	print("PERF frames %d  cpu avg %.2f ms worst %.2f ms  draw calls %d  objects %d  particles %d  lights %d" % [
		_perf_frames, _perf_timer * 1000.0 / _perf_frames, _perf_worst,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), particles, lights])
	set_meta("perf_t0", now)
	_perf_frames = 0
	_perf_timer = 0.0
	_perf_worst = 0.0
