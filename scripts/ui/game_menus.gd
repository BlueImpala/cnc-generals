class_name GameMenus
extends CanvasLayer
## Pause menu (P or F10, or the Menu button) and the victory / defeat screen with end-of-game stats.
## Keeps running while the game is paused.

var session: GameSession
var pause_panel: PanelContainer
var end_panel: PanelContainer
var next_mission := ""           # Module 30: the campaign mission after a won one
var _next_button: Button
var end_title: Label
var end_stats: GridContainer
var sfx: Sfx
var online := false            # online games never pause, and can't be restarted
var status_label: Label        # online: waiting for players, someone dropped...
var _offline_only: Array[Button] = []
var replay_mode := false       # watching a replay: no saving, restarting is "Watch again"
var save_callback := Callable()  # main.save_game(): returns the file written, or ""
var pause_box: VBoxContainer   # the pause menu's buttons (a page of pause_pages)
var pause_pages: VBoxContainer
var settings_page: SettingsPanel
var load_page: FileList
var _save_button: Button
var _replay_button: Button     # end screen: watch this game's replay
var _again_button: Button      # end screen in a replay: watch it again
var _play_again: Button
var replay_path := ""          # this game's replay, once main has saved it


func setup(p_session: GameSession, p_sfx: Sfx = null) -> void:
	session = p_session
	sfx = p_sfx
	session.game_over.connect(_on_game_over)
	session.player_defeated.connect(_on_player_defeated)


func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = Hud.make_theme()
	add_child(root)
	pause_panel = _panel(root)
	pause_pages = pause_panel.get_child(0)
	pause_box = VBoxContainer.new()
	pause_box.add_theme_constant_override("separation", 10)
	pause_pages.add_child(pause_box)
	var pbox := pause_box
	_title(pbox, "Paused")
	_button(pbox, "Resume", resume)
	_save_button = _button(pbox, "Save game", save_game)
	_offline_only.append(_save_button)
	_offline_only.append(_button(pbox, "Load game", func(): _show_page(load_page)))
	_button(pbox, "Settings", func(): _show_page(settings_page))
	_offline_only.append(_button(pbox, "Restart", func(): Game.restart()))
	_button(pbox, "Main menu", func(): Game.to_menu())
	_button(pbox, "Quit", func(): Game.quit())
	settings_page = SettingsPanel.new()
	settings_page.visible = false
	settings_page.closed.connect(func(): _show_page(pause_box))
	pause_pages.add_child(settings_page)
	load_page = FileList.new().setup("save")
	load_page.visible = false
	load_page.closed.connect(func(): _show_page(pause_box))
	load_page.opened.connect(func(path: String): Game.load_game(path))
	pause_pages.add_child(load_page)
	end_panel = _panel(root)
	var ebox := end_panel.get_child(0)
	end_title = _title(ebox, "")
	end_stats = GridContainer.new()
	end_stats.columns = 3
	end_stats.add_theme_constant_override("h_separation", 28)
	ebox.add_child(end_stats)
	_next_button = _button(ebox, "Next mission", func(): Game.start_mission(next_mission))
	_next_button.name = "Next mission"
	_next_button.visible = false
	_play_again = _button(ebox, "Play again", func(): Game.restart())
	_offline_only.append(_play_again)
	_replay_button = _button(ebox, "Watch replay", func(): Game.watch_replay(replay_path))
	_again_button = _button(ebox, "Watch again", func(): Game.watch_replay(Game.last_replay))
	_again_button.visible = false
	_button(ebox, "Main menu", func(): Game.to_menu())
	status_label = Label.new()
	status_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	status_label.position.y = 90
	status_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.add_theme_font_size_override("font_size", 22)
	status_label.add_theme_color_override("font_outline_color", Color.BLACK)
	status_label.add_theme_constant_override("outline_size", 8)
	status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(status_label)


## Online games: a message across the top of the screen ("" hides it).
## In games with more than two players: say who is out (for a few seconds), and that your team plays on
## if it was you.
func _on_player_defeated(p: Player) -> void:
	if session.is_over or session.players.size() <= 2:
		return
	var text := "You have been defeated. Your team plays on." if p == session.local_player else "%s has been defeated." % p.name
	show_status(text)
	get_tree().create_timer(6.0, true).timeout.connect(func():
		if is_instance_valid(status_label) and status_label.text == text:
			show_status(""))


func show_status(text: String) -> void:
	status_label.text = text
	status_label.visible = text != ""


func set_online(value: bool) -> void:
	online = value
	for b in _offline_only:
		b.visible = not value and not replay_mode


## Watching a replay: nothing to save, load or restart; the end screen offers to watch it again.
func set_replay(value: bool) -> void:
	replay_mode = value
	set_online(online)
	_again_button.visible = value


## main saved this game's replay: the end screen can offer it.
func replay_ready(path: String) -> void:
	replay_path = path
	_replay_button.visible = not replay_mode and path != ""


func _show_page(page: Control) -> void:
	for c in pause_pages.get_children():
		c.visible = c == page
	if page == load_page:
		load_page.refresh()


## The pause menu's Save game: saves and says where (or that it couldn't).
func save_game() -> void:
	var path: String = save_callback.call() if save_callback.is_valid() else ""
	_save_button.text = "Game saved" if path != "" else "Can't save now"
	get_tree().create_timer(2.0, true).timeout.connect(func():
		if is_instance_valid(_save_button):
			_save_button.text = "Save game")


func _panel(root: Control) -> PanelContainer:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(360, 0)
	p.visible = false
	center.add_child(p)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	p.add_child(box)
	return p


func _title(parent: Node, text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 36)
	parent.add_child(l)
	return l


func _button(parent: Node, text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 40)
	b.add_theme_font_size_override("font_size", 18)
	b.pressed.connect(func():
		if sfx:
			sfx.play_ui("click")
		on_press.call())
	parent.add_child(b)
	return b


func is_paused() -> bool:
	return pause_panel.visible


func toggle_pause() -> void:
	if end_panel.visible:
		return
	if pause_panel.visible:
		resume()
	else:
		pause_panel.visible = true
		_show_page(pause_box)
		if not online:
			get_tree().paused = true


func resume() -> void:
	pause_panel.visible = false
	_show_page(pause_box)
	get_tree().paused = false


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.is_action("pause") or event.keycode == KEY_F10 or (event.keycode == KEY_ESCAPE and pause_panel.visible and pause_box.visible):
			toggle_pause()
			get_viewport().set_input_as_handled()


func _on_game_over(winner: int) -> void:
	var me := session.local_player
	var won := me != null and winner == me.team
	if won and session.mission and not replay_mode and not online:
		_record_campaign_win()
	show_end(won)


## A won mission (Module 30): note it in the campaign progress and offer the next one.
func _record_campaign_win() -> void:
	var m: Mission = session.mission
	var bonus := 0
	for o in m.objectives.values():
		if not o["primary"] and o["state"] == "done":
			bonus += 1
	if Campaign.find(m.id).is_empty():
		return
	next_mission = Campaign.mark_won(m.id, session.sim_time, bonus)
	_next_button.visible = next_mission != ""


## The end screen: Victory or Defeat and a table of stats for every player.
func show_end(won: bool) -> void:
	pause_panel.visible = false
	end_title.text = ("REPLAY: " if replay_mode else "") + ("VICTORY" if won else "DEFEAT")
	_replay_button.visible = not replay_mode and replay_path != ""
	end_title.add_theme_color_override("font_color", Color(0.5, 1.0, 0.5) if won else Color(1.0, 0.45, 0.4))
	for c in end_stats.get_children():
		c.queue_free()
	var t := int(session.sim_time)
	end_stats.columns = 1 + session.players.size()
	_cell("Game time")
	_cell("%d:%02d" % [t / 60, t % 60])
	for i in session.players.size() - 1:
		_cell("")
	_cell("")
	for p in session.players:
		_cell(p.name, p.color)
	var rows := [["Units built", "units_built"], ["Units lost", "units_lost"], ["Enemy units destroyed", "units_killed"],
		["Buildings built", "buildings_built"], ["Buildings lost", "buildings_lost"],
		["Enemy buildings destroyed", "buildings_destroyed"], ["Money from oil", "income_total"], ["Money spent", "spent_total"]]
	for r in rows:
		_cell(r[0])
		for p in session.players:
			_cell(str(p.get(r[1])))
	end_panel.visible = true
	if not online:
		get_tree().paused = true


func _cell(text: String, color := Color.WHITE) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", color)
	end_stats.add_child(l)
