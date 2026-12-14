extends TestCase
## Module 11: HUD and interface. Goal: a full game can be played with mouse and hotkeys, no debug keys.

const MAP_SCENE := "res://scenes/maps/desert_crossing.tscn"
const DT := 1.0 / 30.0

var map: GameMap
var cam: RTSCamera
var session: GameSession
var sel: SelectionManager
var hud: Hud
var placer: BuildPlacer
var me: Player
var enemy: Player


func _setup() -> void:
	map = (load(MAP_SCENE) as PackedScene).instantiate() as GameMap
	tree.root.add_child(map)
	while not map.is_navigation_ready:
		await tree.process_frame
	await tree.physics_frame
	cam = RTSCamera.new()
	cam.edge_pan_enabled = false
	tree.root.add_child(cam)
	cam.set_process(false)
	session = GameSession.new()
	session.set_physics_process(false)   # stepped manually
	tree.root.add_child(session)
	me = Player.new(0, "Me", "alliance", 0, true)
	enemy = Player.new(1, "Enemy", "federation", 1)
	var players: Array[Player] = [me, enemy]
	session.setup(map, players)
	sel = SelectionManager.new()
	tree.root.add_child(sel)
	sel.set_process(false)
	sel.setup(session, cam)
	var home := map.get_start_positions()[0]
	cam.setup(map, home)
	cam.focus_on(_spot(0, 0), true)
	cam.set_zoom(0.35, true)
	placer = BuildPlacer.new()
	tree.root.add_child(placer)
	placer.setup(session, cam)
	sel.placer = placer
	hud = Hud.new()
	tree.root.add_child(hud)
	hud.setup(session, sel, cam, placer)


func _teardown() -> void:
	hud.queue_free()
	placer.queue_free()
	sel.queue_free()
	session.queue_free()
	cam.queue_free()
	map.queue_free()
	await wait_frames(2)


## A point near the first base, offset toward the map centre (open ground).
func _spot(x: float, z: float) -> Vector3:
	var home := map.get_start_positions()[0]
	return map.ground(Vector2(home.x + 22 + x, home.z - 22 + z))


func _build(id: String, owner: Player, x: float, z: float, complete := true) -> Building:
	var b := session.spawn_building(id, owner, _spot(x, z), 0.0, complete)
	session.step(DT)
	await map.navigation_changed
	return b


func _key(keycode: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.pressed = true
	tree.root.push_input(ev)
	ev = ev.duplicate()
	ev.pressed = false
	tree.root.push_input(ev)


func test_top_bar_shows_money_and_power() -> void:
	await _setup()
	hud.refresh(true)
	check_eq(hud.money_label.text, "$ 5000", "money in the top bar")
	me.spend(1200)
	hud.refresh(true)
	check_eq(hud.money_label.text, "$ 3800", "and it follows spending")
	await _build("al_barracks", me, 0, 0)
	hud.refresh(true)
	check(hud.power_label.text.contains("LOW"), "low power is flagged (%s)" % hud.power_label.text)
	await _build("al_power_plant", me, 0, 20)
	hud.refresh(true)
	check_eq(hud.power_label.text, "Power 1 / 10", "power used / produced")
	await _teardown()


func test_selection_info() -> void:
	await _setup()
	var marine := session.spawn_unit("al_marine", me, _spot(0, 0))
	var tank := session.spawn_unit("al_hunter_tank", me, _spot(4, 0))
	var tank2 := session.spawn_unit("al_hunter_tank", me, _spot(8, 0))
	sel.set_selection([marine])
	check_eq(hud.info_title.text, "Marine", "one unit: its name")
	var hp := int(GameData.unit("al_marine")["health"])
	check(hud.info_text.text.contains("Health %d / %d" % [hp, hp]), "and health")
	sel.set_selection([marine, tank, tank2])
	check_eq(hud.info_title.text, "3 selected", "a group: the count")
	check(hud.info_text.text.contains("2 x Hunter Tank") and hud.info_text.text.contains("1 x Marine"), "and what's in it")
	var foe := session.spawn_unit("fd_heavy_tank", enemy, _spot(20, 0))
	sel.set_selection([foe])
	check(hud.info_title.text.contains("Enemy"), "enemy units are labelled")
	await _teardown()


func test_build_and_train_from_the_panel_with_hotkeys() -> void:
	await _setup()
	await _build("al_hq", me, -10, -10)
	await _build("al_power_plant", me, 10, 10)
	var builder := session.spawn_unit("al_builder", me, _spot(0, 12))
	sel.set_selection([builder])
	var btns := hud.command_panel.buttons()
	check_eq(btns.size(), GameData.buildings_of("alliance").size(), "a Builder shows every building")
	var keys := {}
	for b in btns:
		var hk: String = b.get_meta("hotkey")
		check(hk != "" and not CommandPanel.RESERVED.contains(hk) and not keys.has(hk), "%s has its own hotkey [%s]" % [b.get_meta("id"), hk])
		keys[hk] = true
	var rax_btn: Button = btns.filter(func(b): return b.get_meta("id") == "al_barracks")[0]
	var wf_btn: Button = btns.filter(func(b): return b.get_meta("id") == "al_war_factory")[0]
	hud.command_panel._refresh(false)
	check(not rax_btn.disabled, "Barracks can be built")
	check(wf_btn.disabled and wf_btn.tooltip_text.begins_with("Needs"), "War Factory shows why not (%s)" % wf_btn.tooltip_text)
	_key(OS.find_keycode_from_string(rax_btn.get_meta("hotkey")))
	await wait_frames(1)
	check(placer.active and placer.building_id == "al_barracks", "its hotkey starts placing a Barracks")
	placer.yaw = 0.0
	placer.update_at(session.find_building_spot("al_barracks", _spot(20, -10)))
	check_eq(placer.problem, "", "the ghost is green on open ground")
	var site := placer.confirm()
	check(site != null and not placer.active, "click places it")
	placer.begin(builder, "al_power_plant")
	placer.update_at(_spot(10, 10))
	check(placer.problem != "", "the ghost is red on top of another building")
	_key(KEY_ESCAPE)
	await wait_frames(1)
	check(not placer.active, "Esc cancels placing")
	# turn a building by holding the left button and dragging, then let go to place it
	placer.begin(builder, "al_power_plant")
	await wait_frames(1)
	check(hud.place_hint.visible and "drag" in hud.place_hint.text, "a hint explains how to place and turn")
	var spot := session.find_building_spot("al_power_plant", _spot(-25, 20))
	var down := cam.camera.unproject_position(spot)
	var east := cam.camera.unproject_position(spot + Vector3(10, 0, 0))
	placer.handle_input(_mouse(down, true))
	var drag := InputEventMouseMotion.new()
	drag.position = east
	placer.handle_input(drag)
	check(placer.turning, "dragging while held turns the building")
	check(absf(angle_difference(placer.yaw, PI / 2.0)) < 0.2, "it faces the mouse (yaw %.0f°)" % rad_to_deg(placer.yaw))
	check(placer.spot.distance_to(spot) < 1.5, "and stays where the button went down")
	var turned := placer.yaw
	placer.handle_input(_mouse(east, false))
	var pp: Building = null
	for e in session.buildings_of(me):
		if e.def_id == "al_power_plant":
			pp = e
	check(pp != null and not placer.active, "letting go places it")
	check(pp != null and absf(angle_difference(pp.rotation.y, turned)) < 0.01, "turned as shown")
	placer.begin(builder, "al_power_plant")
	var y0 := placer.yaw
	_key(KEY_R)
	check(absf(angle_difference(placer.yaw, y0 + PI / 2.0)) < 0.01, "R turns it 90°")
	_key(KEY_ESCAPE)
	await wait_frames(1)
	check(not hud.place_hint.visible, "the hint goes away")
	# train from the Barracks
	site.add_build_progress(1.0)
	sel.set_selection([site])
	btns = hud.command_panel.buttons()
	check_eq(btns.size(), 2, "the Barracks shows its 2 units")
	var money := me.money
	_key(OS.find_keycode_from_string(btns[0].get_meta("hotkey")))
	await wait_frames(1)
	check_eq(site.queue.size(), 1, "hotkey queues a %s" % btns[0].get_meta("id"))
	check(me.money < money, "and pays for it")
	await _teardown()


func test_minimap() -> void:
	await _setup()
	var mm := hud.minimap
	var p := map.ground(Vector2(30, -40))
	var back := mm.minimap_to_world(mm.world_to_minimap(p))
	check(Vector2(back.x, back.z).distance_to(Vector2(30, -40)) < 0.01, "minimap and world positions match")
	check(mm.world_to_minimap(map.ground(Vector2(0, 0))).distance_to(Vector2(Minimap.SIZE, Minimap.SIZE) / 2.0) < 0.5, "the map centre is in the middle")
	mm.click_at(mm.world_to_minimap(p))
	check(cam.target_focus.distance_to(Vector2(30, -40)) < 1.0, "left click moves the camera there")
	var tank := session.spawn_unit("al_hunter_tank", me, _spot(0, 0))
	sel.set_selection([tank])
	mm.click_at(mm.world_to_minimap(_spot(-20, 10)), MOUSE_BUTTON_RIGHT)
	check_eq(tank.order.type, Order.Type.MOVE, "right click sends the selection there")
	check(Vector2(tank.order.target_pos.x, tank.order.target_pos.z).distance_to(Vector2(_spot(-20, 10).x, _spot(-20, 10).z)) < 2.0, "(to that spot)")
	await _teardown()


func test_alerts() -> void:
	await _setup()
	var hq: Building = await _build("al_hq", me, 0, 0)
	var foe := session.spawn_unit("fd_heavy_tank", enemy, _spot(18, 0))
	foe.give_order(Order.make(Order.Type.ATTACK, hq.global_position, hq))
	var t := 0.0
	while t < 20.0:
		session.step(DT)
		t += DT
	var attacked := hud.alerts_shown.count("Our base is under attack")
	check_eq(attacked, 2, "'base under attack' while the HQ is hit, not every shot (20 s: %d)" % attacked)
	check(hud.last_alert_pos.distance_to(hq.global_position) < 1.0, "the alert remembers where")
	cam.focus_on(_spot(-30, 30), true)
	hud.jump_to_last_alert()
	check(cam.target_focus.distance_to(Vector2(hq.global_position.x, hq.global_position.z)) < 1.0, "Space jumps there")
	foe.queue_free()
	await _build("al_barracks", me, 0, 25)
	_step_for(1.5)
	check(hud.alerts_shown.has("Low power"), "low power is announced")
	var rax: Building = session.buildings_of(me, "production")[0]
	session.queue_unit(rax, "al_marine")
	_step_for(11.0)
	check(hud.alerts_shown.has("Unit ready"), "units announce they're ready")
	await _teardown()


func _step_for(seconds: float) -> void:
	for i in int(seconds / DT):
		session.step(DT)


## Module 26: the commander bar shows command points and powers; aimed powers are used with a click on the map.
func test_commander_powers_from_the_bar() -> void:
	await _setup()
	var bar := hud.commander_bar
	check_eq(bar.power_buttons.size(), GameData.powers_of("alliance").size(), "a button per power")
	check(bar.power_buttons.values().all(func(b): return b.disabled), "no HQ and no points: every power is greyed out")
	await _build("al_hq", me, -30, 20)
	me.command_points = 3
	bar.refresh()
	check(bar.points_label.text.contains("3"), "the bar shows the command points (%s)" % bar.points_label.text)
	check(not bar.power_buttons["airstrike"].disabled, "with an HQ and 3 points the airstrike is ready")
	# a power without a target is used at once
	var money := me.money
	bar.power_buttons["supply_drop"].pressed.emit()
	check_eq(me.money, money + 2000, "supply drop pays at once")
	check_eq(me.command_points, 1, "and costs 2 points")
	bar.refresh()
	check(bar.power_buttons["supply_drop"].text.contains(" s"), "its button counts down (%s)" % bar.power_buttons["supply_drop"].text)
	check(bar.power_buttons["airstrike"].disabled, "1 point isn't enough for the airstrike")
	# an aimed power waits for a click on the map
	bar.power_buttons["recon_sweep"].pressed.emit()
	check_eq(sel.mode, SelectionManager.Mode.POWER, "recon sweep: pick a point")
	sel.cancel()
	check_eq(sel.mode, SelectionManager.Mode.NORMAL, "Esc cancels it")
	check_eq(me.command_points, 1, "nothing used")
	var tank := session.spawn_unit("fd_heavy_tank", enemy, _spot(10, 10))
	bar.use("recon_sweep")
	check_eq(sel.use_power_at(_spot(8, 8)), "", "a click uses it there")
	check(tank.is_spotted(), "the enemy there is spotted")
	check_eq(me.command_points, 0, "the point is spent")
	check_eq(sel.mode, SelectionManager.Mode.NORMAL, "back to normal")
	bar.use("field_repair")
	check(hud.alerts_shown[-1].begins_with("Needs"), "using a power without points says why (%s)" % hud.alerts_shown[-1])
	# rank in the selection info
	var vet := session.spawn_unit("al_hunter_tank", me, _spot(-5, 5))
	vet.set_rank(2)
	sel.set_selection([vet])
	hud.refresh(true)
	check(hud.info_text.text.contains("Rank: Elite"), "the info panel shows the rank (%s)" % hud.info_text.text)
	await _teardown()


func _mouse(pos: Vector2, pressed: bool) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	ev.position = pos
	return ev
