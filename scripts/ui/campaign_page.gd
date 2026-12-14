class_name CampaignPage
extends VBoxContainer
## The main menu's Campaign page (Module 30): one column per faction with its missions in order. Won missions
## are ticked, the next one is open, later ones are locked. Picking a mission shows its briefing and record;
## Play starts it (the game shows the briefing again before it begins).

signal closed

var columns: HBoxContainer
var title: Label
var briefing: Label
var record_label: Label
var play_button: Button
var selected := ""


func _init() -> void:
	name = "CampaignPage"
	add_theme_constant_override("separation", 10)
	var head := Label.new()
	head.text = "Campaign"
	head.add_theme_font_size_override("font_size", 26)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(head)
	columns = HBoxContainer.new()
	columns.add_theme_constant_override("separation", 18)
	add_child(columns)
	title = Label.new()
	title.add_theme_font_size_override("font_size", 20)
	add_child(title)
	briefing = Label.new()
	briefing.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	briefing.custom_minimum_size = Vector2(640, 70)
	add_child(briefing)
	record_label = Label.new()
	record_label.add_theme_color_override("font_color", Color(0.75, 0.75, 0.7))
	add_child(record_label)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	add_child(row)
	play_button = _button(row, "Play", func(): Game.start_mission(selected))
	play_button.name = "Play"
	_button(row, "Reset progress", func():
		Campaign.reset()
		refresh())
	_button(row, "Back", func(): closed.emit())


func _button(parent: Node, text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(on_press)
	parent.add_child(b)
	return b


## Rebuild the columns from the campaign files and the saved progress.
func refresh() -> void:
	for c in columns.get_children():
		columns.remove_child(c)
		c.queue_free()
	var first_open := ""
	for c in Campaign.all():
		var col := VBoxContainer.new()
		col.custom_minimum_size = Vector2(250, 0)
		columns.add_child(col)
		var name_label := Label.new()
		name_label.text = "%s — %s" % [GameData.faction(c["faction"]).get("name", c["faction"].capitalize()), c["name"]]
		name_label.add_theme_color_override("font_color", GameData.color_of(c["faction"]).lightened(0.3))
		col.add_child(name_label)
		var progress := Label.new()
		progress.text = "%d / %d won" % [Campaign.won_count(c["faction"]), c["missions"].size()]
		progress.add_theme_color_override("font_color", Color(0.7, 0.7, 0.65))
		col.add_child(progress)
		for i in c["missions"].size():
			var mid: String = c["missions"][i]
			var d := Mission.load_data(mid)
			var won := Campaign.is_won(mid)
			var open := Campaign.is_open(mid)
			var b := Button.new()
			b.name = "Mission_" + mid
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.text = "%d. %s%s" % [i + 1, d.get("name", mid), "  ✓" if won else ("" if open else "  (locked)")]
			b.disabled = not open
			b.pressed.connect(select.bind(mid))
			col.add_child(b)
			if open and not won and first_open == "":
				first_open = mid
	select(selected if selected != "" and Campaign.is_open(selected) else (first_open if first_open != "" else "alliance_1"))


func select(mission_id: String) -> void:
	selected = mission_id
	var d := Mission.load_data(mission_id)
	var at := Campaign.find(mission_id)
	title.text = "%s — mission %d: %s" % [Campaign.load_data(at.get("faction", "")).get("name", ""), at.get("index", 0) + 1, d.get("name", mission_id)] \
		if not at.is_empty() else d.get("name", mission_id)
	briefing.text = d.get("briefing", "")
	var rec := Campaign.record(mission_id)
	record_label.text = "Won in %d:%02d, %d optional objective%s done" % [int(rec["time"]) / 60, int(rec["time"]) % 60, rec["bonus"], "" if rec["bonus"] == 1 else "s"] \
		if not rec.is_empty() else "Not won yet"
	play_button.disabled = not Campaign.is_open(mission_id)
