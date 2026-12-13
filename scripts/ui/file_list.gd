class_name FileList
extends VBoxContainer
## A list of saved games or replays (Module 24) with Load/Watch and Delete, newest first. Used by the main
## menu and the pause menu. `opened(path)` fires for the chosen file; `closed` when Back is pressed.

signal opened(path: String)
signal closed

var kind := "save"             # "save" or "replay"
var _rows: VBoxContainer
var _empty: Label


func setup(p_kind: String) -> FileList:
	kind = p_kind
	return self


func _ready() -> void:
	name = "SaveList" if kind == "save" else "ReplayList"
	add_theme_constant_override("separation", 10)
	var title := Label.new()
	title.text = "Load game" if kind == "save" else "Replays"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	add_child(title)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(560, 360)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 6)
	scroll.add_child(_rows)
	_empty = Label.new()
	_empty.text = "No saved games yet. Save from the pause menu during a skirmish." if kind == "save" \
		else "No replays yet. Every finished game keeps one."
	_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_empty)
	var back := Button.new()
	back.text = "Back"
	back.custom_minimum_size = Vector2(0, 40)
	back.pressed.connect(func(): closed.emit())
	add_child(back)
	refresh()


func refresh() -> void:
	for c in _rows.get_children():
		c.queue_free()
	var dir := SaveFiles.save_dir if kind == "save" else SaveFiles.replay_dir
	var files := SaveFiles.list(dir, SaveFiles.SAVE_EXT if kind == "save" else SaveFiles.REPLAY_EXT)
	_empty.visible = files.is_empty()
	for h in files:
		var row := HBoxContainer.new()
		var info := Label.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var when := String(h.get("date", "")).replace("T", " ").left(16)
		var result := "  %s" % h["result"] if h.get("result", "") != "" else ""
		info.text = "%s — %s, %s%s\n%s" % [h.get("map_name", "?"), h.get("time", ""), when, result,
			", ".join(PackedStringArray(h.get("players", [])))]
		info.add_theme_font_size_override("font_size", 14)
		row.add_child(info)
		var open := Button.new()
		open.text = "Load" if kind == "save" else "Watch"
		open.custom_minimum_size = Vector2(80, 0)
		var path: String = h["path"]
		open.pressed.connect(func(): opened.emit(path))
		row.add_child(open)
		var del := Button.new()
		del.text = "Delete"
		del.pressed.connect(func():
			SaveFiles.delete(path)
			refresh())
		row.add_child(del)
		_rows.add_child(row)
