class_name SelectionManager
extends Node
## Turns mouse and keyboard input into selections and orders for the local player.
##
##   Left click          select one (own, enemy or neutral; only own units take orders)
##   Shift + click       add/remove from the selection
##   Drag                box-select own units (Shift adds)
##   Double click        select all own units of that type on screen
##   Right click         context order: attack an enemy, harvest an oil field (oil trucks),
##                       build/repair an own building (builders), otherwise move in formation;
##                       with a production building selected: set its rally point
##   F then click        attack-move;  X stop;  G guard;  Esc cancel mode / clear selection
##   Commander power     (from the power bar) left click uses it there; right click / Esc cancels
##   Ctrl + 1-9          assign control group;  1-9 recall (press twice to centre the camera)
##
## Every action is also a public method (click, box_select, command, ...) so tests and the AI-free
## sandbox can drive it without real mouse events.

signal selection_changed(selected: Array)
signal order_issued(order_type: Order.Type, units: Array)
signal power_result(power_id: String, problem: String)   # problem "" = used

const DRAG_THRESHOLD := 6.0          # pixels before a click becomes a box drag
const DOUBLE_CLICK_TIME := 0.35
const DOUBLE_TAP_TIME := 0.4
const OIL_PICK_RADIUS := 7.0

enum Mode { NORMAL, ATTACK_MOVE, POWER }

var session: GameSession
var rts_camera: RTSCamera
var selected: Array[Entity] = []
var groups := {}                     # int -> Array[Entity]
var mode := Mode.NORMAL
var hovered: Entity

var _press_pos := Vector2.ZERO
var _pressing := false
var _dragging := false
var _rpressing := false              # right button held: a quick click gives an order, a drag pans the map
var _rdragging := false
var _rpress_pos := Vector2.ZERO
var _last_click_time := -10.0
var _last_click_entity: Entity
var _last_group_key := -1
var _last_group_time := -10.0
var _overlay: _BoxOverlay
var _markers: Node3D
var placer: BuildPlacer              # building placement mode (takes the mouse while active)
var power_id := ""                   # the commander power being aimed (Mode.POWER)
var _power_ring: MeshInstance3D


func setup(p_session: GameSession, p_camera: RTSCamera) -> void:
	session = p_session
	rts_camera = p_camera
	session.entity_removed.connect(_on_entity_removed)


func _ready() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	_overlay = _BoxOverlay.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_overlay)
	_markers = Node3D.new()
	_markers.name = "OrderMarkers"
	add_child(_markers)


func _camera() -> Camera3D:
	return rts_camera.camera


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


# ------------------------------------------------------------------ picking

## Entity under a screen position (closest to the cursor), or null.
func pick(screen_pos: Vector2) -> Entity:
	var cam := _camera()
	var best: Entity = null
	var best_d := INF
	for e in session.entities:
		if not e.is_alive() or not e.visible:      # (hidden by the fog of war)
			continue
		var c := e.center()
		if cam.is_position_behind(c):
			continue
		var sp := cam.unproject_position(c)
		var edge := cam.unproject_position(c + cam.global_transform.basis.x * maxf(e.radius, e.height * 0.5))
		var r := maxf(sp.distance_to(edge) * 1.15, 12.0)
		var d := sp.distance_to(screen_pos)
		if d <= r and d < best_d:
			best = e
			best_d = d
	return best


func on_screen(e: Entity) -> bool:
	var cam := _camera()
	if cam.is_position_behind(e.center()):
		return false
	return cam.get_viewport().get_visible_rect().has_point(cam.unproject_position(e.center()))


func _local() -> Player:
	return session.local_player


func _is_own_unit(e: Entity) -> bool:
	return e != null and e.is_unit() and e.player == _local() and e.is_alive()


## Own units in the current selection (only these take orders).
func commandable() -> Array[Unit]:
	var out: Array[Unit] = []
	for e in selected:
		if _is_own_unit(e):
			out.append(e)
	return out


# ------------------------------------------------------------------ selection

func set_selection(list: Array) -> void:
	for e in selected:
		if is_instance_valid(e):
			e.set_selected(false)
	selected.clear()
	for e in list:
		if is_instance_valid(e) and e.is_alive() and not e in selected:
			selected.append(e)
			e.set_selected(true, _local())
	selection_changed.emit(selected)


func click(screen_pos: Vector2, add := false) -> void:
	var e := pick(screen_pos)
	var now := _now()
	var double := e != null and e == _last_click_entity and now - _last_click_time < DOUBLE_CLICK_TIME
	_last_click_time = now
	_last_click_entity = e
	if e == null:
		if not add:
			set_selection([])
		return
	if double and _is_own_unit(e):
		select_all_of_type_on_screen(e.def_id, add)
		return
	if add:
		# shift-click toggles own units; foreign entities can't be mixed into a group
		if not _is_own_unit(e):
			return
		var list := selected.filter(func(s): return _is_own_unit(s))
		if e in list:
			list.erase(e)
		else:
			list.append(e)
		set_selection(list)
	else:
		set_selection([e])


func box_select(rect: Rect2, add := false) -> void:
	rect = rect.abs()
	var cam := _camera()
	var list: Array = selected.filter(func(s): return _is_own_unit(s)) if add else []
	for e in session.entities:
		if not _is_own_unit(e) or cam.is_position_behind(e.center()):
			continue
		if rect.has_point(cam.unproject_position(e.center())) and not e in list:
			list.append(e)
	if list.is_empty() and add:
		return
	set_selection(list)


func select_all_of_type_on_screen(type_id: String, add := false) -> void:
	var list: Array = selected.filter(func(s): return _is_own_unit(s)) if add else []
	for e in session.entities:
		if _is_own_unit(e) and e.def_id == type_id and on_screen(e) and not e in list:
			list.append(e)
	set_selection(list)


func assign_group(n: int) -> void:
	groups[n] = commandable()


func recall_group(n: int) -> void:
	var list: Array = groups.get(n, []).filter(func(e): return is_instance_valid(e) and e.is_alive())
	groups[n] = list
	if list.is_empty():
		return
	var now := _now()
	if _last_group_key == n and now - _last_group_time < DOUBLE_TAP_TIME:
		rts_camera.focus_on(_center_of(list))
	_last_group_key = n
	_last_group_time = now
	set_selection(list)


func _center_of(list: Array) -> Vector3:
	var c := Vector3.ZERO
	for e in list:
		c += e.global_position
	return c / max(list.size(), 1)


func _on_entity_removed(e: Entity) -> void:
	if e in selected:
		selected.erase(e)
		selection_changed.emit(selected)
	if e == hovered:
		hovered = null
	for k in groups:
		groups[k].erase(e)


# ------------------------------------------------------------------ orders

## Right-click at a screen position: the order depends on what is under the cursor.
func command(screen_pos: Vector2) -> void:
	var units := commandable()
	if units.is_empty():
		var b := selected_building()
		if b and b.is_production():
			var g: Variant = rts_camera.screen_to_ground(screen_pos)
			if g != null:
				set_rally_point(b, g)
		return
	var target := pick(screen_pos)
	if target and target is Unit and target.player and target.player.is_enemy_of(_local()):
		var thieves := units.filter(func(u): return session.can_hijack(u, target))
		if not thieves.is_empty():
			_issue([thieves[0]], Order.Type.HIJACK, target.global_position, target)    # one is enough
			_flash(target.global_position, Color(1.0, 0.6, 0.1))
			var rest := units.filter(func(u): return u != thieves[0])
			if not rest.is_empty():
				var attackers := rest.filter(func(u): return u.can_attack_target(target))
				if not attackers.is_empty():
					_issue(attackers, Order.Type.ATTACK, target.global_position, target)
			return
	if target and target.player and target.player.is_enemy_of(_local()):
		attack(target)
		return
	if target and session.is_tunnel(target) and target.player == _local() and target.is_complete:
		var going := units.filter(func(u): return not u.is_flying())
		if not going.is_empty():
			_issue(going, Order.Type.ENTER, target.global_position, target)
			_flash(target.global_position, Color(0.6, 0.9, 0.4))
			return
	if target and target.is_building() and target.player == _local() and not target.is_complete:
		var builders := units.filter(func(u): return u.has_ability("build"))
		if not builders.is_empty():
			_issue(builders, Order.Type.BUILD, target.global_position, target)
			_flash(target.global_position, Color(0.3, 0.8, 1.0))
			return
	if target and target.is_building() and target.player == _local() and target.health < target.max_health:
		var builders := units.filter(func(u): return u.has_ability("repair"))
		if not builders.is_empty():
			_issue(builders, Order.Type.REPAIR, target.global_position, target)
			_flash(target.global_position, Color(0.3, 0.8, 1.0))
			return
	var ground: Variant = rts_camera.screen_to_ground(screen_pos)
	if ground == null:
		return
	var oil := _oil_field_near(ground)
	if oil != Vector3.INF:
		var trucks := units.filter(func(u): return u.has_ability("harvest"))
		if not trucks.is_empty():
			_issue(trucks, Order.Type.HARVEST, oil)
			_flash(oil, Color(1.0, 0.85, 0.2))
			var others := units.filter(func(u): return not u.has_ability("harvest"))
			if not others.is_empty():
				move(others, ground)
			return
	move(units, ground)


## The one own building selected, or null.
func selected_building() -> Building:
	if selected.size() == 1 and selected[0] is Building and selected[0].player == _local() and selected[0].is_alive():
		return selected[0]
	return null


## Own Builders in the selection.
func selected_builders() -> Array[Unit]:
	var out: Array[Unit] = []
	for u in commandable():
		if u.has_ability("build"):
			out.append(u)
	return out


func set_rally_point(b: Building, ground: Vector3) -> void:
	session.issue(Command.rally(session.local_player, b, ground))
	_flash(ground, Color(1.0, 1.0, 0.4))


func move(units: Array, ground: Vector3, order_type := Order.Type.MOVE) -> void:
	var points := session.formation_points(units, ground)
	session.issue(Command.order(session.local_player, units, order_type, points))
	order_issued.emit(order_type, units)
	_flash(ground, Color(0.3, 1.0, 0.4) if order_type == Order.Type.MOVE else Color(1.0, 0.5, 0.2))


func attack(target: Entity) -> void:
	var units := commandable().filter(func(u): return u.can_attack_target(target))
	if units.is_empty():
		return
	_issue(units, Order.Type.ATTACK, target.global_position, target)
	_flash(target.global_position, Color(1.0, 0.2, 0.2))


func attack_move_to(screen_pos: Vector2) -> void:
	mode = Mode.NORMAL
	var ground: Variant = rts_camera.screen_to_ground(screen_pos)
	var units := commandable()
	if ground == null or units.is_empty():
		return
	move(units, ground, Order.Type.ATTACK_MOVE)


## Aim a commander power: the next left click uses it there.
func begin_power(id: String) -> void:
	power_id = id
	mode = Mode.POWER
	if _power_ring == null:
		_power_ring = MeshInstance3D.new()
		_power_ring.name = "PowerTarget"
		_power_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.albedo_color = Color(1.0, 0.75, 0.25)
		_power_ring.material_override = m
		add_child(_power_ring)
	var radius := float(GameData.power(id).get("radius", 5.0))
	var sw := _aimed_superweapon(id)
	if sw:
		radius = float(session.superweapon_of(sw).get("radius", 10.0))
	_power_ring.mesh = Entity._ring_mesh(maxf(radius, 1.0))
	_power_ring.visible = false


## Aim one of our superweapons (Module 28): like a power, with the id "sw:<entity id>".
func begin_superweapon(b: Building) -> void:
	begin_power("sw:%d" % b.entity_id)


func _aimed_superweapon(id: String) -> Building:
	return session.entity(int(id.get_slice(":", 1))) as Building if id.begins_with("sw:") else null


## Use the power being aimed at a ground point. Returns "" or the problem.
func use_power_at(ground: Vector3) -> String:
	var id := power_id
	_end_power()
	var sw := _aimed_superweapon(id)
	var r: Variant = session.issue(Command.superweapon(session.local_player, sw, ground) if sw \
		else Command.power(session.local_player, id, ground))
	var problem: String = r if r is String else "Not available"
	power_result.emit(id, problem)
	return problem


func _end_power() -> void:
	power_id = ""
	if mode == Mode.POWER:
		mode = Mode.NORMAL
	if _power_ring:
		_power_ring.visible = false


func begin_attack_move() -> void:
	if not commandable().is_empty():
		mode = Mode.ATTACK_MOVE


func stop() -> void:
	_issue(commandable(), Order.Type.STOP, Vector3.ZERO)


func guard() -> void:
	var units := commandable()
	if units.is_empty():
		return
	session.issue(Command.order(session.local_player, units, Order.Type.GUARD, units.map(func(u): return u.global_position)))
	order_issued.emit(Order.Type.GUARD, units)


func cancel() -> void:
	if mode != Mode.NORMAL:
		_end_power()
		mode = Mode.NORMAL
	else:
		set_selection([])


func _issue(units: Array, type: Order.Type, pos: Vector3, target: Entity = null) -> void:
	if units.is_empty():
		return
	session.issue(Command.order_all(session.local_player, units, type, pos, target))
	order_issued.emit(type, units)


func _oil_field_near(p: Vector3) -> Vector3:
	if session.map == null:
		return Vector3.INF
	for f in session.map.get_oil_field_positions():
		if Vector2(f.x, f.z).distance_to(Vector2(p.x, p.z)) < OIL_PICK_RADIUS:
			return f
	return Vector3.INF


# ------------------------------------------------------------------ input

func _unhandled_input(event: InputEvent) -> void:
	if _right_button(event):
		get_viewport().set_input_as_handled()
		return
	if placer and placer.active:
		if placer.handle_input(event):
			get_viewport().set_input_as_handled()
			return
		if event is InputEventMouse:
			return       # no selecting while placing
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if event.is_action("select"):
			if mb.pressed:
				if mode == Mode.ATTACK_MOVE:
					attack_move_to(mb.position)
					get_viewport().set_input_as_handled()
					return
				if mode == Mode.POWER:
					var ground: Variant = rts_camera.screen_to_ground(mb.position)
					if ground != null:
						use_power_at(ground)
					get_viewport().set_input_as_handled()
					return
				_pressing = true
				_dragging = false
				_press_pos = mb.position
			elif _pressing:
				_pressing = false
				if _dragging:
					_dragging = false
					_overlay.hide_box()
					box_select(Rect2(_press_pos, mb.position - _press_pos), mb.shift_pressed)
				else:
					click(mb.position, mb.shift_pressed)
	elif event is InputEventMouseMotion and _pressing:
		var pos := (event as InputEventMouseMotion).position
		if not _dragging and pos.distance_to(_press_pos) > DRAG_THRESHOLD:
			_dragging = true
		if _dragging:
			_overlay.show_box(Rect2(_press_pos, pos - _press_pos).abs())
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.is_action("order_attack_move"):
			begin_attack_move()
		elif event.is_action("order_stop"):
			stop()
		elif event.is_action("order_guard"):
			guard()
		elif event.is_action("cancel"):
			cancel()
		else:
			for n in range(1, 10):
				if event.is_action("group_%d" % n):
					if event.ctrl_pressed:
						assign_group(n)
					else:
						recall_group(n)
					break


## The right button: pressed and released without moving = a right click (orders, or cancel a mode or
## building placement); pressed and moved = drag the map. Returns true when the event was used.
func _right_button(event: InputEvent) -> bool:
	if event is InputEventMouseButton and event.is_action("command"):
		var mb := event as InputEventMouseButton
		if mb.pressed:
			_rpressing = true
			_rdragging = false
			_rpress_pos = mb.position
		elif _rpressing:
			_rpressing = false
			if _rdragging:
				_rdragging = false
			else:
				right_click(mb.position)
		return true
	if event is InputEventMouseMotion and _rpressing:
		var mm := event as InputEventMouseMotion
		if not _rdragging and mm.position.distance_to(_rpress_pos) > DRAG_THRESHOLD:
			_rdragging = true
			if rts_camera:
				rts_camera.drag_pan(mm.position - _rpress_pos)
		elif _rdragging and rts_camera:
			rts_camera.drag_pan(mm.relative)
		if placer and placer.active:
			placer.update_screen(mm.position)
		return true
	return false


## True while the right button is held and dragging the map.
func is_panning() -> bool:
	return _rdragging


## A right click: cancels building placement or an aimed mode, otherwise orders the selection.
func right_click(screen_pos: Vector2) -> void:
	if placer and placer.active:
		placer.cancel()
	elif mode != Mode.NORMAL:
		_end_power()
		mode = Mode.NORMAL
	else:
		command(screen_pos)


func _process(_delta: float) -> void:
	if session == null or rts_camera == null:
		return
	var mouse := get_viewport().get_mouse_position()
	var h := pick(mouse) if not _dragging else null
	if h != hovered:
		if is_instance_valid(hovered):
			hovered.set_hovered(false)
		hovered = h
		if hovered:
			hovered.set_hovered(true)
	if mode == Mode.POWER and _power_ring:
		var ground: Variant = rts_camera.screen_to_ground(mouse)
		_power_ring.visible = ground != null
		if ground != null:
			_power_ring.global_position = ground + Vector3(0, 0.3, 0)
	var shape := Input.CURSOR_ARROW
	if mode == Mode.ATTACK_MOVE or mode == Mode.POWER:
		shape = Input.CURSOR_CROSS
	elif hovered and not commandable().is_empty() and hovered.player and hovered.player.is_enemy_of(_local()):
		shape = Input.CURSOR_CROSS
	elif hovered:
		shape = Input.CURSOR_POINTING_HAND
	Input.set_default_cursor_shape(shape)


func _flash(pos: Vector3, color: Color) -> void:
	var m := MeshInstance3D.new()
	m.mesh = Entity._ring_mesh(1.2)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_markers.add_child(m)
	m.global_position = pos + Vector3(0, 0.15, 0)
	var tw := m.create_tween()
	tw.set_parallel(true)
	tw.tween_property(m, "scale", Vector3.ONE * 2.2, 0.5)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.5)
	tw.chain().tween_callback(m.queue_free)


## Draws the drag-selection box.
class _BoxOverlay extends Control:
	var box := Rect2()
	var visible_box := false

	func show_box(r: Rect2) -> void:
		box = r
		visible_box = true
		queue_redraw()

	func hide_box() -> void:
		visible_box = false
		queue_redraw()

	func _draw() -> void:
		if visible_box:
			draw_rect(box, Color(0.3, 1.0, 0.4, 0.12), true)
			draw_rect(box, Color(0.3, 1.0, 0.4, 0.9), false, 1.5)
