extends Control
## Main menu → Skirmish setup (map, then faction, color and team for you and every computer player) → game, or Multiplayer → server, games, lobby → game.
## Started with game options on the command line (e.g. `-- sandbox`), it goes straight to the game.

const GAME_ARGS := ["sandbox", "base", "overview", "showpaths", "noai", "battle", "army", "select_all", "endscreen"]

var main_page: VBoxContainer
var setup_page: VBoxContainer
var faction_pick: OptionButton
var color_pick: OptionButton
var difficulty_pick: OptionButton      # the first computer player's
var team_pick: OptionButton
var fog_pick: OptionButton             # Module 31
var map_pick: OptionButton
var others_box: GridContainer
var setup_status: Label
var start_button: Button
## one per other start position: {kind, faction, color, team, difficulty} pickers
var other_rows: Array[Dictionary] = []
var multiplayer_page: MultiplayerMenu
var settings_page: SettingsPanel
var load_page: FileList
var replays_page: FileList
var campaign_page: CampaignPage
var _pages: VBoxContainer
var sfx: Sfx


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("mission="):
			Game.call_deferred("start_mission", a.get_slice("=", 1))
			return
		if a in GAME_ARGS or a.begins_with("cam_") or a.begins_with("ai=") or a.begins_with("replay=") or a.begins_with("load="):
			Game.call_deferred("_switch", Game.GAME_SCENE)
			return
	_build()
	sfx = Sfx.new()
	add_child(sfx)
	multiplayer_page.sfx = sfx
	for a in args:
		if a.begins_with("nethost=") or a.begins_with("netjoin="):
			show_multiplayer()
			multiplayer_page.autostart("host" if a.begins_with("nethost=") else "guest", a.get_slice("=", 1))
	sfx.play_music()
	for a in args:
		if a.begins_with("page="):         # screenshots: open Settings, Load game or Replays
			var page: Control = {"settings": settings_page, "load": load_page, "replays": replays_page, "campaign": campaign_page}.get(a.get_slice("=", 1))
			if page:
				_show(page)
			if a.begins_with("page=settings_"):
				_show(settings_page)
				settings_page.tabs.current_tab = int(a.get_slice("_", 1))


func _build() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = Hud.make_theme()
	var bg := ColorRect.new()
	bg.color = Color(0.09, 0.08, 0.07)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var stripe := ColorRect.new()
	stripe.color = Color(0.55, 0.42, 0.22, 0.25)
	stripe.set_anchors_preset(Control.PRESET_HCENTER_WIDE)
	stripe.offset_top = -160
	stripe.offset_bottom = 160
	add_child(stripe)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	center.add_child(col)
	var title := Label.new()
	title.text = "IRON FRONT"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 72)
	title.add_theme_color_override("font_color", Color(0.95, 0.82, 0.5))
	title.add_theme_color_override("font_outline_color", Color.BLACK)
	title.add_theme_constant_override("outline_size", 10)
	col.add_child(title)
	var sub := Label.new()
	sub.text = "Alliance · Federation · Rebels"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 20)
	col.add_child(sub)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(420, 0)
	col.add_child(panel)
	var pages := VBoxContainer.new()
	panel.add_child(pages)
	# main page
	main_page = VBoxContainer.new()
	main_page.add_theme_constant_override("separation", 10)
	pages.add_child(main_page)
	_pages = pages
	_button(main_page, "Campaign", func(): _show(campaign_page))
	_button(main_page, "Skirmish", show_setup)
	_button(main_page, "Multiplayer", show_multiplayer)
	_button(main_page, "Load game", func(): _show(load_page))
	_button(main_page, "Replays", func(): _show(replays_page))
	_button(main_page, "Settings", func(): _show(settings_page))
	_button(main_page, "Quit", Game.quit)
	settings_page = SettingsPanel.new()
	settings_page.closed.connect(show_main)
	load_page = FileList.new().setup("save")
	load_page.closed.connect(show_main)
	load_page.opened.connect(func(path: String): Game.load_game(path))
	replays_page = FileList.new().setup("replay")
	replays_page.closed.connect(show_main)
	replays_page.opened.connect(func(path: String): Game.watch_replay(path))
	campaign_page = CampaignPage.new()
	campaign_page.closed.connect(show_main)
	for page in [settings_page, load_page, replays_page, campaign_page]:
		page.visible = false
		pages.add_child(page)
	# skirmish setup
	setup_page = VBoxContainer.new()
	setup_page.add_theme_constant_override("separation", 10)
	setup_page.visible = false
	pages.add_child(setup_page)
	map_pick = _option(setup_page, "Map", Game.MAPS.map(func(m): return "%s (%d players)" % [Game.map_info(m)["name"], Game.map_info(m)["players"]]))
	map_pick.select(maxi(Game.MAPS.find(Game.settings.get("map", Game.DEFAULT_MAP)), 0))
	map_pick.item_selected.connect(func(_i): _build_other_rows(true))
	faction_pick = _option(setup_page, "Your faction", GameData.faction_ids().map(func(f): return GameData.faction(f)["name"]))
	color_pick = _option(setup_page, "Your color", Game.COLORS.keys())
	team_pick = _option(setup_page, "Your team", ["1", "2", "3", "4"])
	fog_pick = _option(setup_page, "Fog of war", ["On", "Off"])
	fog_pick.select(0 if Game.settings.get("fog", true) else 1)
	faction_pick.select(GameData.faction_ids().find(Game.settings["faction"]))
	color_pick.select(Game.COLORS.keys().find(Game.settings["color"]))
	team_pick.select(int(Game.settings.get("team", 0)))
	team_pick.item_selected.connect(func(_i): _check_setup())
	others_box = GridContainer.new()
	others_box.columns = 5
	others_box.add_theme_constant_override("h_separation", 6)
	setup_page.add_child(others_box)
	_build_other_rows(false)
	setup_status = Label.new()
	setup_status.add_theme_color_override("font_color", Color(1.0, 0.6, 0.4))
	setup_page.add_child(setup_status)
	start_button = _button(setup_page, "Start game", start_game)
	_button(setup_page, "Back", show_main)
	_check_setup()
	multiplayer_page = MultiplayerMenu.new(null, sfx)
	multiplayer_page.visible = false
	multiplayer_page.back.connect(show_main)
	pages.add_child(multiplayer_page)


func _button(parent: Node, text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 46)
	b.add_theme_font_size_override("font_size", 20)
	b.pressed.connect(func():
		if sfx:
			sfx.play_ui("click")
		on_press.call())
	parent.add_child(b)
	return b


func _option(parent: Node, label: String, items: Array) -> OptionButton:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(170, 0)
	row.add_child(l)
	var o := OptionButton.new()
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for it in items:
		o.add_item(it)
	row.add_child(o)
	return o


## One row per other start position of the picked map: who plays there (a computer, or nobody), faction,
## color, team, difficulty. `fresh`: use the map's defaults instead of the saved settings.
func _build_other_rows(fresh: bool) -> void:
	for c in others_box.get_children():
		c.queue_free()
	other_rows.clear()
	var map_path: String = Game.MAPS[map_pick.selected]
	var saved: Array = Game.settings.get("others", [])
	var others: Array = Game.default_others(map_path) if fresh or saved.size() != Game.map_info(map_path)["players"] - 1 else saved
	if fresh:
		team_pick.select(0)
	for h in ["Player", "Faction", "Color", "Team", "Level"]:
		var l := Label.new()
		l.text = h
		l.add_theme_color_override("font_color", Color(0.8, 0.75, 0.6))
		others_box.add_child(l)
	var factions := GameData.faction_ids()
	var colors := ["Auto"] + Game.COLORS.keys()
	for i in others.size():
		var o: Dictionary = others[i]
		var row := {
			"kind": _small_pick(["Computer", "Empty"], 0 if o.get("kind", "ai") == "ai" else 1),
			"faction": _small_pick(factions.map(func(f): return GameData.faction(f)["name"]), factions.find(o.get("faction", "federation"))),
			"color": _small_pick(colors, maxi(colors.find(o.get("color", "")), 0)),
			"team": _small_pick(["1", "2", "3", "4"], int(o.get("team", 1))),
			"difficulty": _small_pick(["Easy", "Normal", "Hard"], Game.DIFFICULTIES.find(o.get("difficulty", "normal"))),
		}
		for k in ["kind", "faction", "color", "team", "difficulty"]:
			others_box.add_child(row[k])
		row["kind"].item_selected.connect(func(_i): _check_setup())
		row["team"].item_selected.connect(func(_i): _check_setup())
		other_rows.append(row)
	difficulty_pick = other_rows[0]["difficulty"] if not other_rows.is_empty() else null
	if setup_status:
		_check_setup()


func _small_pick(items: Array, selected: int) -> OptionButton:
	var o := OptionButton.new()
	for it in items:
		o.add_item(str(it))
	o.select(maxi(selected, 0))
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return o


## Why the picked setup can't start ("" if it can).
func setup_problem() -> String:
	var s := picked_settings()
	var teams := {s["team"]: true}
	var n := 0
	for o in s["others"]:
		if o["kind"] == "ai":
			n += 1
			teams[o["team"]] = true
	if n == 0:
		return "Add a computer player"
	if teams.size() < 2:
		return "Everyone is on the same team"
	return ""


func _check_setup() -> void:
	setup_status.text = setup_problem()
	start_button.disabled = setup_status.text != ""


func show_setup() -> void:
	main_page.visible = false
	setup_page.visible = true


func show_main() -> void:
	main_page.visible = true
	setup_page.visible = false
	multiplayer_page.visible = false
	for page in [settings_page, load_page, replays_page]:
		if page:
			page.visible = false


## Show one of the Settings, Load game and Replays pages.
func _show(page: Control) -> void:
	for c in _pages.get_children():
		c.visible = c == page
	if page is FileList or page is CampaignPage:
		page.refresh()


func show_multiplayer() -> void:
	main_page.visible = false
	setup_page.visible = false
	multiplayer_page.open()


## The settings picked on the setup page.
func picked_settings() -> Dictionary:
	var others := []
	var colors := ["Auto"] + Game.COLORS.keys()
	for r in other_rows:
		others.append({"kind": "ai" if r["kind"].selected == 0 else "none",
			"faction": GameData.faction_ids()[r["faction"].selected],
			"color": "" if r["color"].selected == 0 else colors[r["color"].selected],
			"team": r["team"].selected, "difficulty": Game.DIFFICULTIES[r["difficulty"].selected]})
	return {
		"faction": GameData.faction_ids()[faction_pick.selected],
		"color": Game.COLORS.keys()[color_pick.selected],
		"difficulty": Game.DIFFICULTIES[difficulty_pick.selected] if difficulty_pick else "normal",
		"map": Game.MAPS[map_pick.selected],
		"team": team_pick.selected,
		"others": others,
		"fog": fog_pick.selected == 0,
	}


func start_game() -> void:
	if setup_problem() != "":
		return
	var s := picked_settings()
	if not other_rows.is_empty():
		s["enemy_faction"] = GameData.faction_ids()[other_rows[0]["faction"].selected]
	Game.start_skirmish(s)
