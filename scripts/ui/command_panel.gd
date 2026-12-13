class_name CommandPanel
extends PanelContainer
## The middle of the bottom bar: what the local player's selection can do.
##   Units                Attack-move / Stop / Guard buttons
##   Builder selected     a button for every building (greyed out, with the reason, when not possible)
##   Production building  buttons to train units (left click queues, right click cancels) and the queue
##   Tunnel (Module 27)   Unload: everyone in the tunnel network comes out here
##   Any own building     Sell
## Every build/train button has a letter hotkey, shown in brackets.

signal message(text: String)
signal trained(unit_id: String)      # a unit was queued

const REFRESH := 0.2
## Keys already used by the camera, orders and menus; button hotkeys never take these.
const RESERVED := "WASDQEFXGHPRU"

var session: GameSession
var selection: SelectionManager
var placer: BuildPlacer

var _status: Label
var _grid: GridContainer
var _orders: HBoxContainer
var _sell: Button
var _unload: Button
var _key := ""                       # what the buttons were built for
var _timer := 0.0


func setup(p_session: GameSession, p_selection: SelectionManager, p_placer: BuildPlacer) -> void:
	session = p_session
	selection = p_selection
	placer = p_placer
	selection.selection_changed.connect(func(_s): _refresh(true))


func _ready() -> void:
	custom_minimum_size = Vector2(470, 0)
	var box := VBoxContainer.new()
	add_child(box)
	_status = Label.new()
	_status.add_theme_font_size_override("font_size", 13)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_status)
	_grid = GridContainer.new()
	_grid.columns = 4
	box.add_child(_grid)
	_orders = HBoxContainer.new()
	box.add_child(_orders)
	for spec in [["Attack-move [F]", _on_attack_move], ["Stop [X]", _on_stop], ["Guard [G]", _on_guard]]:
		var b := Button.new()
		b.text = spec[0]
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(spec[1])
		_orders.add_child(b)
	_unload = Button.new()
	_unload.name = "Unload"
	_unload.text = "Unload [U]"
	_unload.focus_mode = Control.FOCUS_NONE
	_unload.pressed.connect(unload)
	_orders.add_child(_unload)
	_sell = Button.new()
	_sell.text = "Sell"
	_sell.focus_mode = Control.FOCUS_NONE
	_sell.pressed.connect(_on_sell)
	_orders.add_child(_sell)


func _process(delta: float) -> void:
	_timer -= delta
	if _timer <= 0.0 and session:
		_timer = REFRESH
		_refresh(false)


## Buttons currently in the grid (build or train), for tests and hotkeys.
func buttons() -> Array[Button]:
	var out: Array[Button] = []
	for c in _grid.get_children():
		if c is Button and not c.is_queued_for_deletion():
			out.append(c)
	return out


func _refresh(rebuild: bool) -> void:
	if selection == null:
		return
	var builders := selection.selected_builders()
	var b := selection.selected_building()
	var units := selection.commandable()
	var key := ""
	if not builders.is_empty():
		key = "build:%s" % builders[0].player.faction_id
	elif b:
		key = "bld:%d" % b.get_instance_id()
	elif not units.is_empty():
		key = "units"
	visible = key != ""
	if rebuild or key != _key:
		_key = key
		for c in _grid.get_children():
			_grid.remove_child(c)
			c.queue_free()
		var ids: Array = []
		if not builders.is_empty():
			ids = session.buildable_by(builders[0])
		elif b and b.is_production():
			ids = GameData.units_built_at(b.def_id).map(func(d): return d["id"])
		var used := {}
		for id in ids:
			var btn := _make_button(id, _hotkey_for(GameData.entity(id).get("name", id), used))
			if not builders.is_empty():
				btn.pressed.connect(_on_build.bind(id))
			else:
				btn.pressed.connect(_on_train.bind(id))
				btn.gui_input.connect(_on_train_input.bind(id))
			_grid.add_child(btn)
	_orders.visible = not units.is_empty() or b != null
	for c in _orders.get_children():
		c.visible = (c == _sell or c == _unload) == (b != null)
	_unload.visible = b != null and session.is_tunnel(b)
	_update_states(builders, b, units)


## First letter of the name that isn't reserved or taken.
static func _hotkey_for(name: String, used: Dictionary) -> String:
	for ch in name.to_upper():
		if ch >= "A" and ch <= "Z" and not RESERVED.contains(ch) and not used.has(ch):
			used[ch] = true
			return ch
	return ""


func _make_button(id: String, hotkey: String) -> Button:
	var d := GameData.entity(id)
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(112, 44)
	btn.focus_mode = Control.FOCUS_NONE
	btn.set_meta("id", id)
	btn.set_meta("hotkey", hotkey)
	btn.add_theme_font_size_override("font_size", 12)
	if hotkey != "":
		var ev := InputEventKey.new()
		ev.keycode = OS.find_keycode_from_string(hotkey)
		var sc := Shortcut.new()
		sc.events = [ev]
		btn.shortcut = sc
		btn.shortcut_in_tooltip = false
	_set_button_text(btn, d.get("name", id), 0)
	return btn


func _set_button_text(btn: Button, name: String, count: int) -> void:
	var hk: String = btn.get_meta("hotkey")
	btn.text = "%s%s%s\n$%d" % ["[%s] " % hk if hk != "" else "", name, "  x%d" % count if count > 0 else "",
			int(GameData.entity(btn.get_meta("id")).get("cost", 0))]


func _update_states(builders: Array[Unit], b: Building, units: Array[Unit]) -> void:
	var me := session.local_player
	if not builders.is_empty():
		_status.text = "Placing: click to build, hold + drag or R to turn it, Shift keeps placing, right click cancels" if placer.active \
				else "Build: pick a building, then click on the map to place it"
		for btn in buttons():
			var problem := session.build_problem(me, btn.get_meta("id"))
			btn.disabled = problem != ""
			btn.tooltip_text = problem
		return
	if b == null:
		_status.text = "Right click: move / attack. Ctrl+number: make a group." if not units.is_empty() else ""
		return
	if not b.is_complete:
		_status.text = "Under construction %d%%  (a Builder must work on it)" % roundi(b.build_progress * 100.0)
	elif not b.queue.is_empty():
		var names := b.queue.map(func(id): return GameData.unit(id).get("name", id))
		_status.text = "Training %s %d%%%s%s" % [names[0], roundi(b.queue_progress * 100.0),
				("  then " + ", ".join(names.slice(1))) if names.size() > 1 else "",
				"  (low power: half speed)" if session.is_low_power(me) else ""]
	elif b.is_production():
		_status.text = "Train units. Right click the ground to set the rally point."
	elif session.is_tunnel(b):
		_status.text = "Tunnel network: %d / %d inside. Right click a tunnel with units selected to send them in." \
				% [me.tunnel.size(), session.tunnel_capacity()]
		_unload.disabled = me.tunnel.is_empty()
	elif b.is_defense() and not b.is_powered():
		_status.text = "Offline: not enough power"
	else:
		_status.text = ""
	for btn in buttons():
		var id: String = btn.get_meta("id")
		var problem := session.production_problem(b, id)
		btn.disabled = problem != "" and problem != "Queue full" and problem != "Not enough money"
		btn.tooltip_text = problem
		_set_button_text(btn, GameData.unit(id).get("name", id), b.queue.count(id))


func _on_build(id: String) -> void:
	var builders := selection.selected_builders()
	if builders.is_empty():
		return
	var problem := session.build_problem(builders[0].player, id)
	if problem != "":
		message.emit(problem)
		return
	placer.begin(builders[0], id)


func _on_train(id: String) -> void:
	var b := selection.selected_building()
	if b:
		var problem: String = session.issue(Command.train(session.local_player, b, id))
		if problem != "":
			message.emit(problem)
		else:
			trained.emit(id)
		_refresh(false)


func _on_train_input(event: InputEvent, id: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		var b := selection.selected_building()
		if b:
			var i := b.queue.rfind(id)
			if i >= 0:
				session.issue(Command.cancel(session.local_player, b, i))
				_refresh(false)


## Tunnel selected: everyone in the network comes out of it.
func unload() -> void:
	var b := selection.selected_building()
	if b and session.is_tunnel(b) and b.is_complete:
		var n: Variant = session.issue(Command.unload(session.local_player, b))
		if n is int and n == 0:
			message.emit("The tunnel network is empty")


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_U and _unload.visible:
		unload()
		get_viewport().set_input_as_handled()


func _on_sell() -> void:
	var b := selection.selected_building()
	if b:
		session.issue(Command.sell(session.local_player, b))


func _on_attack_move() -> void:
	selection.begin_attack_move()


func _on_stop() -> void:
	selection.stop()


func _on_guard() -> void:
	selection.guard()
