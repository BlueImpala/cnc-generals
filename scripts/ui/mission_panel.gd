class_name MissionPanel
extends CanvasLayer
## What a mission shows (Module 29): the briefing before it starts (the game waits), the objectives at the top
## left (done ones ticked, failed ones struck through, optional ones marked), and dialogue as subtitles.

signal started

var mission: Mission
var objectives_box: VBoxContainer
var subtitle: Label
var briefing: PanelContainer
var _subtitle_timer := 0.0


func setup(p_mission: Mission, show_briefing := true) -> void:
	mission = p_mission
	mission.objective_changed.connect(func(_id, _st): _refresh())
	mission.said.connect(_on_said)
	if show_briefing:
		_show_briefing()
	_refresh()


func _ready() -> void:
	layer = 45
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.name = "MissionRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = Hud.make_theme()
	add_child(root)
	var panel := PanelContainer.new()
	panel.name = "Objectives"
	panel.position = Vector2(8, 50)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(panel)
	objectives_box = VBoxContainer.new()
	panel.add_child(objectives_box)
	subtitle = Label.new()
	subtitle.name = "Subtitle"
	subtitle.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	subtitle.offset_top = -270
	subtitle.offset_bottom = -230
	subtitle.grow_horizontal = Control.GROW_DIRECTION_BOTH
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 20)
	subtitle.add_theme_color_override("font_outline_color", Color.BLACK)
	subtitle.add_theme_constant_override("outline_size", 7)
	subtitle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(subtitle)
	briefing = PanelContainer.new()
	briefing.name = "Briefing"
	briefing.visible = false
	briefing.set_anchors_preset(Control.PRESET_CENTER)
	briefing.custom_minimum_size = Vector2(560, 0)
	briefing.grow_horizontal = Control.GROW_DIRECTION_BOTH
	briefing.grow_vertical = Control.GROW_DIRECTION_BOTH
	root.add_child(briefing)


func _process(delta: float) -> void:
	if _subtitle_timer > 0.0:
		_subtitle_timer -= delta
		subtitle.modulate.a = clampf(_subtitle_timer, 0.0, 1.0)


func _on_said(speaker: String, text: String, seconds: float) -> void:
	subtitle.text = ("%s: %s" % [speaker, text]) if speaker != "" else text
	_subtitle_timer = seconds
	subtitle.modulate.a = 1.0


func _refresh() -> void:
	if objectives_box == null:
		return
	for c in objectives_box.get_children():
		c.queue_free()
	var list := mission.visible_objectives()
	objectives_box.get_parent().visible = not list.is_empty()
	if list.is_empty():
		return
	var title := Label.new()
	title.text = "Objectives"
	title.add_theme_font_size_override("font_size", 15)
	objectives_box.add_child(title)
	for o in list:
		var l := Label.new()
		var mark: String = {"active": "•", "done": "✔", "failed": "✘"}.get(o["state"], "•")
		l.text = "%s %s%s" % [mark, o["text"], "" if o["primary"] else " (optional)"]
		l.add_theme_font_size_override("font_size", 14)
		l.add_theme_color_override("font_color", {"active": Color.WHITE, "done": Color(0.55, 1.0, 0.55),
			"failed": Color(1.0, 0.5, 0.45)}.get(o["state"], Color.WHITE))
		objectives_box.add_child(l)


## The briefing: the mission's name and text, and a Start button. The game is paused until it is pressed.
func _show_briefing() -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	briefing.add_child(box)
	var t := Label.new()
	t.text = mission.data.get("name", "Mission")
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 30)
	box.add_child(t)
	var body := Label.new()
	body.text = mission.data.get("briefing", "")
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size = Vector2(520, 0)
	box.add_child(body)
	var goals := Label.new()
	goals.text = "\n".join(PackedStringArray(mission.data.get("objectives", []).filter(func(o): return o.get("primary", true)) \
		.map(func(o): return "• " + o["text"])))
	goals.add_theme_color_override("font_color", Color(1.0, 0.85, 0.5))
	box.add_child(goals)
	var go := Button.new()
	go.name = "Start"
	go.text = "Start mission"
	go.custom_minimum_size = Vector2(0, 44)
	go.pressed.connect(start)
	box.add_child(go)
	briefing.visible = true
	get_tree().paused = true


func start() -> void:
	briefing.visible = false
	get_tree().paused = false
	started.emit()
