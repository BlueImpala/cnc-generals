extends TestCase
## Module 6: selection and orders. Goal: a group of units can be selected and given orders smoothly.
## Mouse actions are driven through SelectionManager's public methods with real screen positions
## (projected through the RTS camera); unit movement is stepped manually with a fixed delta.

const MAP_SCENE := "res://scenes/maps/desert_crossing.tscn"
const DT := 1.0 / 30.0

var map: GameMap
var cam: RTSCamera
var session: GameSession
var sel: SelectionManager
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


func _teardown() -> void:
	sel.queue_free()
	session.queue_free()
	cam.queue_free()
	map.queue_free()
	await wait_frames(2)


## A point near the first base, offset toward the map centre (open ground).
func _spot(x: float, z: float) -> Vector3:
	var home := map.get_start_positions()[0]
	return map.ground(Vector2(home.x + 22 + x, home.z - 22 + z))


func _spawn(id: String, owner: Player, x: float, z: float) -> Unit:
	return session.spawn_unit(id, owner, _spot(x, z))


func _screen(e: Entity) -> Vector2:
	return cam.camera.unproject_position(e.center())


func _ground_screen(p: Vector3) -> Vector2:
	return cam.camera.unproject_position(p)


func _step(seconds: float) -> void:
	for i in int(ceil(seconds / DT)):
		session.step(DT)


func _squad() -> Array[Unit]:
	var out: Array[Unit] = []
	for i in 4:
		out.append(_spawn("al_marine", me, -3 + i * 2.5, 0))
	out.append(_spawn("al_hunter_tank", me, 0, 5))
	return out


func test_click_selects_one_and_shows_ring() -> void:
	await _setup()
	var squad := _squad()
	sel.click(_screen(squad[1]))
	check_eq(sel.selected.size(), 1, "one unit selected")
	check(squad[1] in sel.selected, "the clicked unit is selected")
	check(squad[1].get_node("SelectionRing").visible, "selection ring shown")
	check(squad[1].get_node("HealthBar").visible, "health bar shown when selected")
	check(not squad[0].get_node("SelectionRing").visible, "other units have no ring")
	check(not squad[0].get_node("HealthBar").visible, "healthy unselected unit hides its bar")
	sel.click(_ground_screen(_spot(30, 30)))
	check(sel.selected.is_empty(), "clicking empty ground clears the selection")
	check(not squad[1].get_node("SelectionRing").visible, "ring hidden after deselect")
	await _teardown()


func test_damaged_unit_shows_health_bar() -> void:
	await _setup()
	var u := _spawn("al_marine", me, 0, 0)
	u.take_damage(30)
	check(u.get_node("HealthBar").visible, "damaged unit shows its health bar")
	check(u.health < u.max_health, "took damage")
	await _teardown()


func test_shift_click_adds_and_removes() -> void:
	await _setup()
	var squad := _squad()
	sel.click(_screen(squad[0]))
	sel._last_click_entity = null            # not a double click
	sel.click(_screen(squad[4]), true)
	check_eq(sel.selected.size(), 2, "shift-click adds")
	sel._last_click_entity = null
	sel.click(_screen(squad[0]), true)
	check_eq(sel.selected.size(), 1, "shift-click on a selected unit removes it")
	check(squad[4] in sel.selected, "the tank stays selected")
	await _teardown()


func test_box_select_takes_own_units_only() -> void:
	await _setup()
	var squad := _squad()
	var foe := _spawn("fd_conscript", enemy, 2, 2)
	var far := _spawn("al_marine", me, 40, -40)
	var r := Rect2(_screen(squad[0]), Vector2.ZERO)
	for u in squad:
		r = r.expand(_screen(u))
	r = r.grow(25)
	check(r.has_point(_screen(foe)), "the enemy is inside the box")
	sel.box_select(r)
	check_eq(sel.selected.size(), squad.size(), "box selects the whole squad")
	check(not foe in sel.selected, "enemies are not box-selected")
	check(not far in sel.selected, "units outside the box are not selected")
	# shift + box adds
	sel.box_select(Rect2(_screen(far) - Vector2(10, 10), Vector2(20, 20)), true)
	check_eq(sel.selected.size(), squad.size() + 1, "shift-box adds to the selection")
	await _teardown()


func test_double_click_selects_type_on_screen() -> void:
	await _setup()
	var squad := _squad()
	sel.click(_screen(squad[2]))
	sel.click(_screen(squad[2]))            # second click within the double-click time
	check_eq(sel.selected.size(), 4, "double-click selects every marine on screen")
	check(not squad[4] in sel.selected, "the tank is a different type")
	await _teardown()


func test_enemy_can_be_selected_but_not_ordered() -> void:
	await _setup()
	var foe := _spawn("fd_conscript", enemy, 0, 0)
	sel.click(_screen(foe))
	check(foe in sel.selected, "enemy can be selected to inspect it")
	check(sel.commandable().is_empty(), "enemy units take no orders")
	var before := foe.global_position
	sel.command(_ground_screen(_spot(10, 10)))
	_step(2.0)
	check(foe.global_position.distance_to(before) < 0.01, "enemy did not move (%.3f)" % foe.global_position.distance_to(before))
	check_eq(foe.order.type, Order.Type.NONE, "enemy has no order")
	await _teardown()


func test_control_groups() -> void:
	await _setup()
	var squad := _squad()
	sel.set_selection([squad[0], squad[1]])
	sel.assign_group(1)
	sel.set_selection([squad[4]])
	sel.assign_group(2)
	sel.set_selection([])
	sel.recall_group(1)
	check_eq(sel.selected.size(), 2, "group 1 recalled")
	check(squad[0] in sel.selected and squad[1] in sel.selected, "group 1 has the right units")
	sel.recall_group(2)
	check_eq(sel.selected.size(), 1, "group 2 recalled")
	# pressing the same number twice quickly centres the camera on the group
	cam.focus_on(_spot(-30, 30), true)
	sel.recall_group(2)
	check(Vector2(cam.target_focus.x, cam.target_focus.y).distance_to(Vector2(squad[4].global_position.x, squad[4].global_position.z)) < 1.0,
		"double-tap centres the camera on the group")
	# dead units drop out of groups
	squad[0].die()
	await wait_frames(1)
	sel.recall_group(1)
	check_eq(sel.selected.size(), 1, "dead units leave the group")
	await _teardown()


func test_group_move_spreads_out_and_arrives() -> void:
	await _setup()
	var squad := _squad()
	sel.set_selection(squad)
	var target := _spot(12, 18)
	sel.command(_ground_screen(target))
	var slots: Array[Vector3] = []
	for u in squad:
		check_eq(u.order.type, Order.Type.MOVE, "%s got a move order" % u.def_id)
		slots.append(u.order.target_pos)
		check(u.is_moving(), "%s has a path" % u.def_id)
	for i in slots.size():
		for j in range(i + 1, slots.size()):
			check(Vector2(slots[i].x, slots[i].z).distance_to(Vector2(slots[j].x, slots[j].z)) > 1.5,
				"move targets are spread out (%d, %d)" % [i, j])
	_step(12.0)
	for i in squad.size():
		var u := squad[i]
		var d := Vector2(u.global_position.x, u.global_position.z).distance_to(Vector2(slots[i].x, slots[i].z))
		check(d < 1.0, "%s arrived (%.1f m off)" % [u.def_id, d])
		check_eq(u.order.type, Order.Type.NONE, "%s is idle after arriving" % u.def_id)
		check(absf(u.global_position.y - map.height_at(u.global_position.x, u.global_position.z)) < 0.05, "%s stays on the ground" % u.def_id)
	await _teardown()


func test_right_click_enemy_attacks() -> void:
	await _setup()
	var squad := _squad()
	var builder := _spawn("al_builder", me, -6, 0)
	var foe := _spawn("fd_conscript", enemy, 6, 25)
	foe.max_health = 1e6      # keep it alive while we check the chase
	foe.health = 1e6
	sel.set_selection(squad + [builder])
	sel.command(_screen(foe))
	for u in squad:
		check_eq(u.order.type, Order.Type.ATTACK, "%s attacks" % u.def_id)
		check(u.order.target == foe, "attack target is the enemy")
	check(builder.order.type != Order.Type.ATTACK, "unarmed builder does not attack")
	_step(6.0)
	var tank := squad[4]
	var dist := Vector2(tank.global_position.x - foe.global_position.x, tank.global_position.z - foe.global_position.z).length()
	check(dist <= tank.attack_range(), "tank closed to weapon range (%.1f <= %.1f)" % [dist, tank.attack_range()])
	foe.die()
	await wait_frames(1)
	_step(1.5)
	check_eq(tank.order.type, Order.Type.NONE, "attack ends when the target dies")
	await _teardown()


func test_right_click_oil_field_harvests() -> void:
	await _setup()
	var truck := _spawn("al_oil_truck", me, 0, 0)
	var marine := _spawn("al_marine", me, 3, 0)
	var oil := map.get_oil_field_positions()[0]
	var best := INF
	for f in map.get_oil_field_positions():
		var d := f.distance_to(truck.global_position)
		if d < best:
			best = d
			oil = f
	cam.focus_on(oil, true)
	sel.set_selection([truck, marine])
	sel.command(_ground_screen(oil + Vector3(2, 0, 1)))
	check_eq(truck.order.type, Order.Type.HARVEST, "oil truck harvests")
	check(truck.order.target_pos.distance_to(oil) < 0.5, "harvest target is the oil field")
	check_eq(marine.order.type, Order.Type.MOVE, "other units just move")
	await _teardown()


func test_attack_move_stop_guard_cancel() -> void:
	await _setup()
	var squad := _squad()
	sel.set_selection(squad)
	sel.begin_attack_move()
	check_eq(sel.mode, SelectionManager.Mode.ATTACK_MOVE, "F enters attack-move mode")
	sel.attack_move_to(_ground_screen(_spot(10, 15)))
	check_eq(sel.mode, SelectionManager.Mode.NORMAL, "mode ends after the click")
	for u in squad:
		check_eq(u.order.type, Order.Type.ATTACK_MOVE, "%s attack-moves" % u.def_id)
	_step(0.5)
	sel.stop()
	for u in squad:
		check_eq(u.order.type, Order.Type.NONE, "%s stopped" % u.def_id)
		check(not u.is_moving(), "%s has no path after stop" % u.def_id)
	_step(1.0)                                   # brake to a halt
	var where := squad[0].global_position
	_step(1.0)
	check(squad[0].global_position.distance_to(where) < 0.01, "stopped units stay put")
	sel.guard()
	check_eq(squad[0].order.type, Order.Type.GUARD, "G guards in place")
	sel.begin_attack_move()
	sel.cancel()
	check_eq(sel.mode, SelectionManager.Mode.NORMAL, "Esc cancels attack-move mode")
	check_eq(sel.selected.size(), squad.size(), "first Esc keeps the selection")
	sel.cancel()
	check(sel.selected.is_empty(), "second Esc clears the selection")
	await _teardown()


func test_input_events_drive_selection() -> void:
	await _setup()
	var squad := _squad()
	# drag a box with real mouse events
	var r := Rect2(_screen(squad[0]), Vector2.ZERO)
	for u in squad:
		r = r.expand(_screen(u))
	r = r.grow(25)
	_mouse_button(MOUSE_BUTTON_LEFT, true, r.position)
	var motion := InputEventMouseMotion.new()
	motion.position = r.end
	sel._unhandled_input(motion)
	_mouse_button(MOUSE_BUTTON_LEFT, false, r.end)
	check_eq(sel.selected.size(), squad.size(), "drag selects the squad")
	# Ctrl+3 then 3
	_key(KEY_3, true)
	sel.set_selection([])
	_key(KEY_3, false)
	check_eq(sel.selected.size(), squad.size(), "Ctrl+3 / 3 stores and recalls a group")
	# right click on the ground moves
	_mouse_button(MOUSE_BUTTON_RIGHT, true, _ground_screen(_spot(8, 12)))
	_mouse_button(MOUSE_BUTTON_RIGHT, false, _ground_screen(_spot(8, 12)))
	check_eq(squad[0].order.type, Order.Type.MOVE, "right click moves")
	_key(KEY_X, false)
	check_eq(squad[0].order.type, Order.Type.NONE, "X stops")
	await _teardown()


func test_right_drag_pans_the_map() -> void:
	await _setup()
	var squad := _squad()
	sel.set_selection(squad)
	var start := cam.focus_point()
	var a := _ground_screen(_spot(0, 0))
	var grabbed: Vector3 = cam.screen_to_ground(a)
	_mouse_button(MOUSE_BUTTON_RIGHT, true, a)
	var b := a
	for i in 10:
		var motion := InputEventMouseMotion.new()
		motion.relative = Vector2(-15, -8)
		b += motion.relative
		motion.position = b
		sel._unhandled_input(motion)
	check(sel.is_panning(), "holding right and moving drags the map")
	_mouse_button(MOUSE_BUTTON_RIGHT, false, b)
	check(cam.focus_point().distance_to(start) > 3.0, "the view moved (%.1f m)" % cam.focus_point().distance_to(start))
	var under: Vector3 = cam.screen_to_ground(b)
	check(Vector2(under.x, under.z).distance_to(Vector2(grabbed.x, grabbed.z)) < 4.0,
		"the grabbed ground stays under the mouse (off by %.1f m)" % Vector2(under.x, under.z).distance_to(Vector2(grabbed.x, grabbed.z)))
	check_eq(squad[0].order.type, Order.Type.NONE, "a drag gives no order")
	check(not sel.is_panning(), "letting go ends the drag")
	await _teardown()


func test_removed_units_leave_selection() -> void:
	await _setup()
	var squad := _squad()
	sel.set_selection(squad)
	squad[1].die()
	await wait_frames(1)
	check_eq(sel.selected.size(), squad.size() - 1, "dead unit removed from the selection")
	check_eq(session.units_of(me).size(), squad.size() - 1, "and from the session")
	await _teardown()


func _mouse_button(button: MouseButton, pressed: bool, pos: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = pressed
	ev.position = pos
	sel._unhandled_input(ev)


func _key(key: Key, ctrl: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = key
	ev.physical_keycode = key
	ev.pressed = true
	ev.ctrl_pressed = ctrl
	sel._unhandled_input(ev)
