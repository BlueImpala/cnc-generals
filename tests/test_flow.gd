extends TestCase
## Module 13: game flow. Goal: several games can be played in a row.

const MAP_SCENE := "res://scenes/maps/desert_crossing.tscn"
const DT := 1.0 / 30.0

var map: GameMap
var session: GameSession
var me: Player
var cpu: Player


func _setup() -> void:
	map = (load(MAP_SCENE) as PackedScene).instantiate() as GameMap
	tree.root.add_child(map)
	while not map.is_navigation_ready:
		await tree.process_frame
	await tree.physics_frame
	session = GameSession.new()
	session.set_physics_process(false)
	tree.root.add_child(session)
	me = Player.new(0, "Me", "alliance", 0, true)
	cpu = Player.new(1, "CPU", "federation", 1)
	var players: Array[Player] = [me, cpu]
	session.setup(map, players)
	session.effects.enabled = false
	session.check_victory = true


func _teardown() -> void:
	session.queue_free()
	map.queue_free()
	await wait_frames(2)


func _step(seconds: float) -> void:
	for i in int(ceil(seconds / DT)):
		session.step(DT)


func test_defeat_and_victory() -> void:
	await _setup()
	var hq := session.spawn_building("al_hq", me, map.ground(Vector2(-65, 65)))
	var builder := session.spawn_unit("fd_builder", cpu, map.ground(Vector2(40, -40)))
	var tank := session.spawn_unit("fd_heavy_tank", cpu, map.ground(Vector2(45, -40)))
	var over: Array = []
	session.game_over.connect(func(w): over.append(w))
	_step(2.0)
	check(over.is_empty(), "nobody has lost while they have a building or a Builder")
	builder.last_attacker = hq
	builder.die()
	_step(1.5)
	check(cpu.defeated, "no buildings and no Builder: defeated (a tank alone can't win)")
	check(not tank.is_alive(), "their leftover units give up")
	check_eq(over, [0], "the game ends with team 0 winning")
	check(session.is_over and session.winner_team == 0, "(session knows)")
	check_eq(me.units_killed, 1, "the kill is counted for the player who made it")
	check_eq(cpu.units_lost, 2, "and the losses")
	await _teardown()


func test_stats_are_counted() -> void:
	await _setup()
	session.check_victory = false
	session.spawn_building("al_hq", me, map.ground(Vector2(-65, 65)))
	var builder := session.spawn_unit("al_builder", me, map.ground(Vector2(-50, 50)))
	session.step(DT)
	await map.navigation_changed
	var spot := session.find_building_spot("al_power_plant", map.ground(Vector2(-45, 60)))
	var pp := session.place_building(builder, "al_power_plant", spot)
	for i in 900:
		session.step(DT)
		if pp.is_complete:
			break
	check_eq(me.buildings_built, 1, "buildings built")
	check_eq(me.spent_total, 600, "money spent")
	var hq: Building = session.buildings_of(me, "hq")[0]
	session.queue_unit(hq, "al_builder")
	_step(11.0)
	check_eq(me.units_built, 1, "units built")
	pp.die()
	_step(0.1)
	check_eq(me.buildings_lost, 1, "buildings lost")
	await _teardown()


func test_sounds_are_made() -> void:
	for name in Sfx.SOUNDS:
		var s := Sfx.stream(name)
		check(s != null and s.data.size() > 500, "sound '%s' (%d bytes)" % [name, s.data.size() if s else 0])
	var m := Sfx.stream("music")
	check(m.loop_mode == AudioStreamWAV.LOOP_FORWARD and m.get_length() >= 15.0, "music loops (%.0f s)" % m.get_length())
	await _setup()
	var sfx := Sfx.new()
	tree.root.add_child(sfx)
	sfx.listen_to(session)
	var a := session.spawn_unit("al_hunter_tank", me, map.ground(Vector2(0, 0)))
	session.spawn_unit("fd_heavy_tank", cpu, map.ground(Vector2(12, 0)))
	_step(4.0)
	check(sfx.played > 0, "battle makes sounds (%d)" % sfx.played)
	check(a != null, "")
	sfx.queue_free()
	await _teardown()


## Done when: several games can be played in a row (menu -> game -> end -> again).
func test_several_games_in_a_row() -> void:
	var menu := (load(Game.MENU_SCENE) as PackedScene).instantiate()
	tree.root.add_child(menu)
	tree.current_scene = menu
	await wait_frames(2)
	menu.show_setup()
	menu.faction_pick.select(GameData.faction_ids().find("federation"))
	menu.color_pick.select(Game.COLORS.keys().find("Green"))
	menu.difficulty_pick.select(0)
	var picked: Dictionary = menu.picked_settings()
	check_eq([picked["faction"], picked["color"], picked["difficulty"], picked["map"]], ["federation", "Green", "easy", Game.DEFAULT_MAP], "skirmish setup picks")
	check_eq(picked["others"].size(), 1, "one other slot on a 2-player map")
	var started := Game.games_started
	menu.start_game()
	for round in 3:
		await wait_frames(2)
		var game: Node = tree.current_scene
		check(game != null and game.has_method("_start_session"), "game %d is running" % (round + 1))
		while not game.map.is_navigation_ready or game.session.entities.is_empty():
			await tree.process_frame
		var s: GameSession = game.session
		check_eq(s.local_player.faction_id, "federation", "playing the picked faction")
		check(s.local_player.color.is_equal_approx(Game.COLORS["Green"]), "in the picked color")
		check_eq(s.ais.size(), 1, "against one computer player")
		check_eq(s.ais[0].difficulty, "easy", "at the picked difficulty")
		# pause and resume
		game.menus.toggle_pause()
		check(tree.paused, "the game pauses")
		var t := s.sim_time
		await wait_frames(3)
		check_eq(s.sim_time, t, "nothing moves while paused")
		game.menus.resume()
		await tree.physics_frame
		await tree.physics_frame
		check(s.sim_time > t, "and goes on after")
		# win: wipe out the computer
		for e in s.entities.duplicate():
			if e.player != s.local_player:
				e.die()
		var waited := 0
		while not s.is_over and waited < 120:
			await tree.physics_frame
			waited += 1
		check(s.is_over and game.menus.end_panel.visible, "the victory screen shows")
		check_eq(game.menus.end_title.text, "VICTORY", "it says Victory")
		check(game.menus.end_stats.get_child_count() > 10, "with stats")
		if round < 2:
			Game.restart()
	Game.to_menu()
	await wait_frames(3)
	check(tree.current_scene.has_method("start_game"), "back at the main menu")
	check(not tree.paused, "(not paused)")
	check_eq(Game.games_started, started + 3, "3 games started")
	tree.current_scene.queue_free()
	tree.current_scene = null
	await wait_frames(2)
	check_eq(tree.root.get_children().filter(func(n): return n is GameSession or n is GameMap or n.name == "Main").size(), 0, "nothing left over from old games")
