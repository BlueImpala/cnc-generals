class_name CommandPanel
extends PanelContainer
## Bottom-left panel for the local player's selection:
##   Builder selected     buttons for every building (greyed out with the reason when not possible)
##   Production building  buttons to train units (left click queues, right click cancels) and the queue
##   Any own building     construction / training progress and a Sell button
## Module 11 turns this into the full HUD.

const REFRESH := 0.2

var session: GameSession
var selection: SelectionManager
var placer: BuildPlacer

var _title: Label
var _status: Label
var _grid: GridContainer
var _sell: Button
var _key := ""                       # what the buttons were built for
var _timer := 0.0


func setup(p_session: GameSession, p_selection: SelectionManager, p_placer: BuildPlacer) -> void:
	session = p_session
	selection = p_selection
	placer = p_placer
	selection.selection_changed.connect(func(_s): _refresh(true))


func _ready() -> void:
	anchor_left = 0.0
	anchor_top = 1.0
	anchor_bottom = 1.0
	offset_left = 8
	offset_bottom = -8
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	var box := VBoxContainer.new()
	add_child(box)
	_title = Label.new()
	box.add_child(_title)
	_status = Label.new()
	_status.add_theme_font_size_override("font_size", 13)
	box.add_child(_status)
	_grid = GridContainer.new()
	_grid.columns = 4
	box.add_child(_grid)
	_sell = Button.new()
	_sell.text = "Sell"
	_sell.pressed.connect(_on_sell)
	box.add_child(_sell)
	visible = false


func _process(delta: float) -> void:
	_timer -= delta
	if _timer <= 0.0 and session:
		_timer = REFRESH
		_refresh(false)


func _refresh(rebuild: bool) -> void:
	var builders := selection.selected_builders()
	var b := selection.selected_building()
	var key := ""
	if not builders.is_empty():
		key = "build:%s" % builders[0].player.faction_id
	elif b:
		key = "bld:%d" % b.get_instance_id()
	visible = key != ""
	if not visible:
		_key = ""
		return
	if rebuild or key != _key:
		_key = key
		for c in _grid.get_children():
			c.queue_free()
		if not builders.is_empty():
			for id in session.buildable_by(builders[0]):
				_grid.add_child(_make_button(id, _on_build.bind(id)))
		elif b and b.is_production():
			for d in GameData.units_built_at(b.def_id):
				var btn := _make_button(d["id"], _on_train.bind(d["id"]))
				btn.gui_input.connect(_on_train_input.bind(d["id"]))
				_grid.add_child(btn)
	_update_states(builders, b)


func _make_button(id: String, on_press: Callable) -> Button:
	var d := GameData.entity(id)
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(108, 44)
	btn.set_meta("id", id)
	btn.text = "%s\n$%d" % [d.get("name", id), int(d.get("cost", 0))]
	btn.add_theme_font_size_override("font_size", 12)
	btn.pressed.connect(on_press)
	return btn


func _update_states(builders: Array[Unit], b: Building) -> void:
	var me := session.local_player
	var pw := session.power_of(me)
	_sell.visible = b != null
	if not builders.is_empty():
		_title.text = "Builder  |  $%d  |  Power %d/%d" % [me.money, pw.x, pw.y]
		_status.text = "Pick a building, then click to place it (R rotates)" if not placer.active else "Placing: click to build, right click to cancel"
		for btn in _grid.get_children():
			var problem := session.build_problem(me, btn.get_meta("id"))
			btn.disabled = problem != ""
			btn.tooltip_text = problem
		return
	if b == null:
		return
	_title.text = "%s  |  $%d  |  Power %d/%d" % [b.def.get("name", b.def_id), me.money, pw.x, pw.y]
	if not b.is_complete:
		_status.text = "Under construction %d%%" % roundi(b.build_progress * 100.0)
	elif not b.queue.is_empty():
		var names := b.queue.map(func(id): return GameData.unit(id).get("name", id))
		_status.text = "Training %s %d%%%s%s" % [names[0], roundi(b.queue_progress * 100.0),
				("  then " + ", ".join(names.slice(1))) if names.size() > 1 else "",
				"  (low power: half speed)" if session.is_low_power(me) else ""]
	else:
		_status.text = "Health %d/%d" % [roundi(b.health), roundi(b.max_health)]
	for btn in _grid.get_children():
		var id: String = btn.get_meta("id")
		var problem := session.production_problem(b, id)
		var n := b.queue.count(id)
		btn.disabled = problem != "" and problem != "Queue full"
		btn.tooltip_text = problem
		btn.text = "%s%s\n$%d" % [GameData.unit(id).get("name", id), "  x%d" % n if n > 0 else "", int(GameData.unit(id).get("cost", 0))]


func _on_build(id: String) -> void:
	var builders := selection.selected_builders()
	if not builders.is_empty():
		placer.begin(builders[0], id)


func _on_train(id: String) -> void:
	var b := selection.selected_building()
	if b:
		session.queue_unit(b, id)
		_refresh(false)


func _on_train_input(event: InputEvent, id: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		var b := selection.selected_building()
		if b:
			var i := b.queue.rfind(id)
			if i >= 0:
				session.cancel_unit(b, i)
				_refresh(false)


func _on_sell() -> void:
	var b := selection.selected_building()
	if b:
		session.sell(b)
