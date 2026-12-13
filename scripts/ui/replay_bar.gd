class_name ReplayBar
extends CanvasLayer
## The bar across the top while watching a replay (Module 24): time watched and total, pause and speeds
## (1×–8×), and a warning if the replay went off course (it can't be trusted from there on).

const SPEEDS := [1, 2, 4, 8]

var session: GameSession
var total_ticks := 1
var time_label: Label
var progress: ProgressBar
var warn: Label
var _speed_buttons := {}       # speed (0 = pause) -> Button


func setup(p_session: GameSession, r: Dictionary) -> void:
	session = p_session
	total_ticks = maxi(int(r.get("end_tick", 1)) - int(r["start"].get("tick", 0)), 1)
	session.replay_desynced.connect(func(t: int):
		warn.text = "Replay out of sync at %s: what follows may differ from the game" % _clock(t)
		warn.visible = true)
	session.replay_finished.connect(func(): _mark_speed())


func _ready() -> void:
	layer = 40
	var root := PanelContainer.new()
	root.name = "Bar"
	root.set_anchors_preset(Control.PRESET_CENTER_TOP)
	root.position = Vector2(-300, 8)
	root.custom_minimum_size = Vector2(600, 0)
	root.theme = Hud.make_theme()
	add_child(root)
	var box := VBoxContainer.new()
	root.add_child(box)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	box.add_child(row)
	var title := Label.new()
	title.text = "REPLAY"
	title.add_theme_color_override("font_color", Color(1.0, 0.8, 0.3))
	row.add_child(title)
	time_label = Label.new()
	time_label.custom_minimum_size = Vector2(110, 0)
	row.add_child(time_label)
	_speed_button(row, "❚❚", 0)
	for s in SPEEDS:
		_speed_button(row, "%d×" % s, s)
	var leave := Button.new()
	leave.text = "Leave"
	leave.focus_mode = Control.FOCUS_NONE
	leave.pressed.connect(func(): Game.to_menu())
	row.add_child(leave)
	progress = ProgressBar.new()
	progress.show_percentage = false
	progress.custom_minimum_size = Vector2(0, 6)
	box.add_child(progress)
	warn = Label.new()
	warn.visible = false
	warn.add_theme_color_override("font_color", Color(1.0, 0.45, 0.35))
	box.add_child(warn)
	_mark_speed()


func _speed_button(row: Node, text: String, speed: int) -> void:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(44, 0)
	b.pressed.connect(func():
		session.replay_speed = speed
		_mark_speed())
	row.add_child(b)
	_speed_buttons[speed] = b


func _mark_speed() -> void:
	if session == null:
		return
	for s in _speed_buttons:
		_speed_buttons[s].set_pressed_no_signal(s == session.replay_speed)


func _process(_delta: float) -> void:
	if session == null:
		return
	var start := int(session.replay.get("start", {}).get("tick", 0))
	var done := clampf(float(session.tick - start) / total_ticks, 0.0, 1.0)
	progress.value = done * 100.0
	time_label.text = "%s / %s" % [_clock(session.tick), _clock(int(session.replay.get("end_tick", 0)))]


static func _clock(t: int) -> String:
	var s := t / GameSession.TICK_RATE
	return "%d:%02d" % [s / 60, s % 60]


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE:
		session.replay_speed = 1 if session.replay_speed == 0 else 0
		_mark_speed()
		get_viewport().set_input_as_handled()
