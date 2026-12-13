class_name Hud
extends CanvasLayer
## The in-game interface for the local player:
##   top bar      money, power (red when low), game time
##   alerts       short messages under the top bar ("Our base is under attack"); Space jumps to the last one
##   bottom bar   selection info | command panel (build / train / orders) | minimap

signal menu_pressed

const ALERT_TIME := 4.0
const MONEY_SPEED := 4000.0           # $/s the counter rolls at

var session: GameSession
var selection: SelectionManager
var rts_camera: RTSCamera
var placer: BuildPlacer

var command_panel: CommandPanel
var minimap: Minimap
var commander_bar: CommanderBar
var money_label: Label
var power_label: Label
var power_bar: ProgressBar
var time_label: Label
var alert_label: Label
var place_hint: Label
var info_title: Label
var info_text: Label
var info_health: ProgressBar
var superweapon_box: VBoxContainer     # every superweapon's countdown, for every player (Module 28)
var last_alert_pos := Vector3.INF
var alerts_shown: Array[String] = []  # every alert text shown, for tests

var _shown_money := -1.0
var _alert_timer := 0.0


func setup(p_session: GameSession, p_selection: SelectionManager, p_camera: RTSCamera, p_placer: BuildPlacer) -> void:
	session = p_session
	selection = p_selection
	rts_camera = p_camera
	placer = p_placer
	_build()
	command_panel.setup(session, selection, placer)
	command_panel.message.connect(show_alert)
	minimap.setup(session, rts_camera, selection)
	commander_bar.setup(session, selection)
	commander_bar.message.connect(show_alert)
	selection.power_result.connect(func(_id, problem): if problem != "": show_alert(problem))
	session.alert.connect(_on_alert)
	selection.selection_changed.connect(func(_s): _update_info())
	refresh(true)


func _build() -> void:
	layer = 20
	var root := Control.new()
	root.name = "HudRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = make_theme()
	add_child(root)
	# top bar
	var top := PanelContainer.new()
	top.name = "TopBar"
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	root.add_child(top)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	top.add_child(row)
	money_label = _label(row, 20)
	money_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.35))
	var pbox := HBoxContainer.new()
	row.add_child(pbox)
	power_label = _label(pbox, 16)
	power_bar = ProgressBar.new()
	power_bar.custom_minimum_size = Vector2(120, 14)
	power_bar.show_percentage = false
	power_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pbox.add_child(power_bar)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	time_label = _label(row, 16)
	var menu_btn := Button.new()
	menu_btn.text = "Menu (F10)"
	menu_btn.focus_mode = Control.FOCUS_NONE
	menu_btn.pressed.connect(func(): menu_pressed.emit())
	row.add_child(menu_btn)
	# alerts
	alert_label = Label.new()
	alert_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	alert_label.offset_top = 44
	alert_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	alert_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	alert_label.add_theme_font_size_override("font_size", 22)
	alert_label.add_theme_color_override("font_outline_color", Color.BLACK)
	alert_label.add_theme_constant_override("outline_size", 6)
	alert_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(alert_label)
	# building placement help, shown while placing
	place_hint = Label.new()
	place_hint.name = "PlaceHint"
	place_hint.set_anchors_preset(Control.PRESET_CENTER_TOP)
	place_hint.offset_top = 76
	place_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	place_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	place_hint.add_theme_font_size_override("font_size", 16)
	place_hint.add_theme_color_override("font_outline_color", Color.BLACK)
	place_hint.add_theme_constant_override("outline_size", 5)
	place_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	place_hint.text = BuildPlacer.HINT
	place_hint.visible = false
	root.add_child(place_hint)
	# superweapon countdowns, top right: everyone sees everyone's
	superweapon_box = VBoxContainer.new()
	superweapon_box.name = "Superweapons"
	superweapon_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	superweapon_box.offset_top = 48
	superweapon_box.offset_right = -10
	superweapon_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	superweapon_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(superweapon_box)
	# commander powers, on the left
	commander_bar = CommanderBar.new()
	commander_bar.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	commander_bar.grow_vertical = Control.GROW_DIRECTION_BOTH
	commander_bar.offset_left = 6
	root.add_child(commander_bar)
	# bottom bar
	var bottom := HBoxContainer.new()
	bottom.name = "BottomBar"
	bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	root.add_child(bottom)
	var info := PanelContainer.new()
	info.custom_minimum_size = Vector2(230, 0)
	bottom.add_child(info)
	var ibox := VBoxContainer.new()
	info.add_child(ibox)
	info_title = _label(ibox, 16)
	info_health = ProgressBar.new()
	info_health.custom_minimum_size = Vector2(200, 12)
	info_health.show_percentage = false
	ibox.add_child(info_health)
	info_text = _label(ibox, 13)
	info_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	command_panel = CommandPanel.new()
	bottom.add_child(command_panel)
	minimap = Minimap.new()
	var mm_panel := PanelContainer.new()
	mm_panel.add_child(minimap)
	bottom.add_child(mm_panel)


## Dark see-through panels, green health bars.
static func make_theme() -> Theme:
	var t := Theme.new()
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color(0.07, 0.08, 0.09, 0.9)
	panel.border_color = Color(0.35, 0.4, 0.45, 0.9)
	panel.set_border_width_all(1)
	panel.set_content_margin_all(6)
	panel.set_corner_radius_all(3)
	t.set_stylebox("panel", "PanelContainer", panel)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.3, 0.85, 0.35)
	t.set_stylebox("fill", "ProgressBar", fill)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.2, 0.2, 0.2)
	t.set_stylebox("background", "ProgressBar", bg)
	return t


func _label(parent: Node, size: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	parent.add_child(l)
	return l


func _process(delta: float) -> void:
	if session == null:
		return
	if _alert_timer > 0.0:
		_alert_timer -= delta
		alert_label.modulate.a = clampf(_alert_timer, 0.0, 1.0)
	place_hint.visible = placer != null and placer.active
	if place_hint.visible and placer.problem != "":
		place_hint.text = "%s\n%s" % [placer.problem, BuildPlacer.HINT]
	elif place_hint.visible:
		place_hint.text = BuildPlacer.HINT
	var target := float(session.local_player.money)
	_shown_money = move_toward(_shown_money, target, MONEY_SPEED * delta)
	refresh(false)


## Update the top bar and selection info. `instant` skips the rolling money counter.
func refresh(instant: bool) -> void:
	var me := session.local_player
	if instant or _shown_money < 0.0:
		_shown_money = me.money
	money_label.text = "$ %d" % roundi(_shown_money)
	var pw := session.power_of(me)
	var low := pw.y > pw.x
	power_label.text = "Power %d / %d%s" % [pw.y, pw.x, "  LOW" if low else ""]
	# factions without Power Plants (Rebels) don't need power
	power_bar.get_parent().visible = GameData.buildings_of(me.faction_id).any(func(d): return d.get("role", "") == "power")
	power_label.add_theme_color_override("font_color", Color(1.0, 0.35, 0.3) if low else Color(0.6, 1.0, 0.6))
	power_bar.max_value = maxf(pw.x, 1.0)
	power_bar.value = minf(pw.y, power_bar.max_value)
	var t := int(session.sim_time)
	time_label.text = "%d:%02d" % [t / 60, t % 60]
	_update_superweapons()
	_update_info()


func _update_superweapons() -> void:
	var list := session.superweapons()
	while superweapon_box.get_child_count() < list.size():
		var l := Label.new()
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		l.add_theme_font_size_override("font_size", 16)
		l.add_theme_color_override("font_outline_color", Color.BLACK)
		l.add_theme_constant_override("outline_size", 6)
		superweapon_box.add_child(l)
	for i in superweapon_box.get_child_count():
		var l: Label = superweapon_box.get_child(i)
		l.visible = i < list.size()
		if not l.visible:
			continue
		var b: Building = list[i]
		var left := session.superweapon_time_left(b)
		var when := "READY" if left <= 0.0 else "%d:%02d" % [int(ceil(left)) / 60, int(ceil(left)) % 60]
		l.text = "%s (%s)  %s" % [session.superweapon_of(b)["name"], b.player.name, when]
		l.add_theme_color_override("font_color", b.player.color.lightened(0.35))


## Name, health and details of the selection.
func _update_info() -> void:
	var sel: Array = selection.selected.filter(func(e): return is_instance_valid(e) and e.is_alive())
	info_health.visible = not sel.is_empty()
	if sel.is_empty():
		info_title.text = "Nothing selected"
		info_text.text = "Left click or drag to select."
		return
	if sel.size() == 1:
		var e: Entity = sel[0]
		info_title.text = e.def.get("name", e.def_id) + ("" if e.player == session.local_player else "  (%s)" % (e.player.name if e.player else "neutral"))
		info_health.max_value = e.max_health
		info_health.value = e.health
		var lines: Array[String] = ["Health %d / %d" % [roundi(e.health), roundi(e.max_health)]]
		if e is Unit:
			if e.rank > 0 or (e.can_attack() and e.player == session.local_player):
				lines.append("Rank: %s%s" % [Unit.rank_name(e.rank), "" if e.rank >= Unit.MAX_RANK else
					"  (xp %d / %d)" % [e.xp, e.xp_for_rank(e.rank + 1)]])
			lines.append("Order: %s" % e.order.type_name())
			if e.harvester:
				lines.append("Oil: %s, carrying %d" % [e.harvester.step_name(), e.harvester.cargo])
			if not e.weapons.is_empty():
				lines.append("Weapons: " + ", ".join(e.weapons.map(func(w): return w.def.get("name", w.id))))
		elif e is Building:
			if e.power != 0:
				lines.append("Power %+d" % e.power)
		info_text.text = "\n".join(lines)
		return
	var counts := {}
	var hp := 0.0
	var hp_max := 0.0
	for e in sel:
		var n: String = e.def.get("name", e.def_id)
		counts[n] = counts.get(n, 0) + 1
		hp += e.health
		hp_max += e.max_health
	info_title.text = "%d selected" % sel.size()
	info_health.max_value = hp_max
	info_health.value = hp
	info_text.text = "\n".join(counts.keys().map(func(k): return "%d x %s" % [counts[k], k]))


func show_alert(text: String, pos := Vector3.INF) -> void:
	alert_label.text = text
	alert_label.modulate.a = 1.0
	_alert_timer = ALERT_TIME
	alerts_shown.append(text)
	if pos != Vector3.INF:
		last_alert_pos = pos


func _on_alert(p: Player, _kind: String, text: String, pos: Vector3) -> void:
	if p == session.local_player:
		show_alert(text, pos)


## Space: look at where the last alert happened.
func jump_to_last_alert() -> void:
	if last_alert_pos != Vector3.INF and rts_camera:
		rts_camera.focus_on(last_alert_pos)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE:
		jump_to_last_alert()
		get_viewport().set_input_as_handled()
