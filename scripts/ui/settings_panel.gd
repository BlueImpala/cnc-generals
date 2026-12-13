class_name SettingsPanel
extends VBoxContainer
## The settings screen (Module 24), used by the main menu and the pause menu: Graphics (the preset and single
## options; see Graphics), Sound (volume per bus), Controls (camera speeds, edge panning, key bindings).
## Every change applies and is saved at once. `closed` fires when Back is pressed.

signal closed

const LABEL_W := 200.0
## Single graphics options shown, in order: option -> [name, [values], [value names]].
const GRAPHICS_ROWS := {
	"shadows": ["Shadows", [false, true], ["Off", "On"]],
	"shadow_distance": ["Shadow distance", [110.0, 160.0, 220.0], ["Short", "Medium", "Far"]],
	"msaa": ["Anti-aliasing", [0, 2, 4], ["Off", "2×", "4×"]],
	"glow": ["Glow", [false, true], ["Off", "On"]],
	"ssao": ["Ambient occlusion", [false, true], ["Off", "On"]],
	"terrain_detail": ["Terrain detail", [false, true], ["Off", "On"]],
	"effects": ["Effects amount", [0.5, 1.0, 1.3], ["Low", "Normal", "High"]],
	"haze": ["Heat haze", [false, true], ["Off", "On"]],
}
const DESKTOP_ONLY := ["ssao", "haze"]

var tabs: TabContainer
var _graphics_picks := {}      # option -> OptionButton
var _key_buttons := {}         # action -> Button
var _waiting_action := ""      # the action whose key is being changed
var _note: Label


func _ready() -> void:
	name = "Settings"
	add_theme_constant_override("separation", 10)
	var title := Label.new()
	title.text = "Settings"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	add_child(title)
	tabs = TabContainer.new()
	tabs.custom_minimum_size = Vector2(540, 420)
	add_child(tabs)
	_build_graphics()
	_build_sound()
	_build_controls()
	_note = Label.new()
	_note.add_theme_color_override("font_color", Color(1.0, 0.85, 0.5))
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_note)
	var back := Button.new()
	back.name = "Back"
	back.text = "Back"
	back.custom_minimum_size = Vector2(0, 40)
	back.pressed.connect(func():
		_waiting_action = ""
		closed.emit())
	add_child(back)
	Graphics.changed.connect(_sync_graphics)
	_sync_graphics()


func _exit_tree() -> void:
	if Graphics.changed.is_connected(_sync_graphics):
		Graphics.changed.disconnect(_sync_graphics)


func _page(title: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 8)
	scroll.add_child(box)
	return box


func _row(parent: Node, label: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(LABEL_W, 0)
	row.add_child(l)
	parent.add_child(row)
	return row


# ------------------------------------------------------------------ graphics

func _build_graphics() -> void:
	var box := _page("Graphics")
	box.add_child(Graphics.make_quality_row(LABEL_W))
	var info := Label.new()
	info.text = "Renderer: %s. Choosing a preset resets the options below." % Graphics.renderer_name()
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_theme_font_size_override("font_size", 13)
	info.modulate = Color(1, 1, 1, 0.7)
	box.add_child(info)
	for key in GRAPHICS_ROWS:
		var spec: Array = GRAPHICS_ROWS[key]
		var row := _row(box, spec[0])
		var o := OptionButton.new()
		o.name = "Pick_" + key
		o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for n in spec[2]:
			o.add_item(n)
		if key in DESKTOP_ONLY and not Graphics.is_forward_plus():
			o.disabled = true
			o.tooltip_text = "Desktop (Forward+) only"
		o.item_selected.connect(func(i: int): Graphics.set_option(key, spec[1][i]))
		row.add_child(o)
		_graphics_picks[key] = o


func _sync_graphics() -> void:
	var o := Graphics.options()
	for key in _graphics_picks:
		var values: Array = GRAPHICS_ROWS[key][1]
		var best := 0
		for i in values.size():     # nearest value (presets have in-between ones)
			if absf(float(values[i]) - float(o[key])) < absf(float(values[best]) - float(o[key])):
				best = i
		_graphics_picks[key].select(best)


# ------------------------------------------------------------------ sound

func _build_sound() -> void:
	var box := _page("Sound")
	for bus in Prefs.BUSES:
		var row := _row(box, Prefs.BUS_NAMES[bus])
		var s := HSlider.new()
		s.name = "Volume_" + bus
		s.min_value = 0
		s.max_value = 100
		s.step = 5
		s.value = roundf(Prefs.volume[bus] * 100.0)
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var pct := Label.new()
		pct.custom_minimum_size = Vector2(50, 0)
		pct.text = "%d%%" % int(s.value)
		s.value_changed.connect(func(v: float):
			pct.text = "%d%%" % int(v)
			Prefs.set_volume(bus, v / 100.0))
		row.add_child(s)
		row.add_child(pct)


# ------------------------------------------------------------------ controls

func _build_controls() -> void:
	var box := _page("Controls")
	var pan := _speed_row(box, "Camera pan speed", Prefs.camera_pan)
	var rot := _speed_row(box, "Camera rotate speed", Prefs.camera_rotate)
	var edge_row := _row(box, "Pan at screen edges")
	var edge := CheckButton.new()
	edge.name = "EdgePan"
	edge.button_pressed = Prefs.edge_pan
	edge_row.add_child(edge)
	var store := func(_v = null): Prefs.set_camera(pan.value, rot.value, edge.button_pressed)
	pan.value_changed.connect(store)
	rot.value_changed.connect(store)
	edge.toggled.connect(store)
	var keys_title := Label.new()
	keys_title.text = "Keys (click, then press a key; Esc cancels)"
	keys_title.add_theme_font_size_override("font_size", 15)
	box.add_child(keys_title)
	for action in Prefs.BINDABLE:
		var row := _row(box, Prefs.BINDABLE[action])
		var b := Button.new()
		b.name = "Key_" + action
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func(): _start_rebind(action))
		row.add_child(b)
		_key_buttons[action] = b
	var reset := Button.new()
	reset.text = "Reset keys to defaults"
	reset.pressed.connect(func():
		Prefs.reset_keys()
		_sync_keys())
	box.add_child(reset)
	_sync_keys()


func _speed_row(parent: Node, label: String, value: float) -> HSlider:
	var row := _row(parent, label)
	var s := HSlider.new()
	s.name = label.replace(" ", "")
	s.min_value = 0.4
	s.max_value = 2.5
	s.step = 0.1
	s.value = value
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var l := Label.new()
	l.custom_minimum_size = Vector2(50, 0)
	l.text = "%.1f×" % value
	s.value_changed.connect(func(v: float): l.text = "%.1f×" % v)
	row.add_child(s)
	row.add_child(l)
	return s


func _sync_keys() -> void:
	for action in _key_buttons:
		_key_buttons[action].text = "Press a key..." if action == _waiting_action else Prefs.key_name(action)


func _start_rebind(action: String) -> void:
	_waiting_action = action
	_note.text = ""
	_sync_keys()


func _input(event: InputEvent) -> void:
	if _waiting_action == "" or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	get_viewport().set_input_as_handled()
	var action := _waiting_action
	_waiting_action = ""
	var key: int = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
	if key == KEY_ESCAPE:
		_sync_keys()
		return
	var clash := Prefs.bind(action, key)
	_note.text = "" if clash == "" else "%s was on %s; it has no key now." % [Prefs.BINDABLE[clash], OS.get_keycode_string(key)]
	_sync_keys()
