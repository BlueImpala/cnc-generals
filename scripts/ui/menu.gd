extends Control
## Main menu → Skirmish setup (faction, color, difficulty) → game, or Multiplayer → server, games, lobby → game.
## Started with game options on the command line (e.g. `-- sandbox`), it goes straight to the game.

const GAME_ARGS := ["sandbox", "base", "overview", "showpaths", "noai", "battle", "army", "select_all", "endscreen"]

var main_page: VBoxContainer
var setup_page: VBoxContainer
var faction_pick: OptionButton
var color_pick: OptionButton
var difficulty_pick: OptionButton
var multiplayer_page: MultiplayerMenu
var sfx: Sfx


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a in GAME_ARGS or a.begins_with("cam_") or a.begins_with("ai="):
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
	sub.text = "Alliance vs Federation"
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
	_button(main_page, "Skirmish", show_setup)
	_button(main_page, "Multiplayer", show_multiplayer)
	main_page.add_child(Graphics.make_quality_row(120))
	_button(main_page, "Quit", Game.quit)
	# skirmish setup
	setup_page = VBoxContainer.new()
	setup_page.add_theme_constant_override("separation", 10)
	setup_page.visible = false
	pages.add_child(setup_page)
	faction_pick = _option(setup_page, "Your faction", GameData.faction_ids().map(func(f): return GameData.faction(f)["name"]))
	color_pick = _option(setup_page, "Your color", Game.COLORS.keys())
	difficulty_pick = _option(setup_page, "Enemy (computer)", ["Easy", "Normal", "Hard"])
	faction_pick.select(GameData.faction_ids().find(Game.settings["faction"]))
	color_pick.select(Game.COLORS.keys().find(Game.settings["color"]))
	difficulty_pick.select(Game.DIFFICULTIES.find(Game.settings["difficulty"]))
	var map := Label.new()
	map.text = "Map: Desert Crossing (2 players)"
	setup_page.add_child(map)
	_button(setup_page, "Start game", start_game)
	_button(setup_page, "Back", show_main)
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


func show_setup() -> void:
	main_page.visible = false
	setup_page.visible = true


func show_main() -> void:
	main_page.visible = true
	setup_page.visible = false
	multiplayer_page.visible = false


func show_multiplayer() -> void:
	main_page.visible = false
	setup_page.visible = false
	multiplayer_page.open()


## The settings picked on the setup page.
func picked_settings() -> Dictionary:
	return {
		"faction": GameData.faction_ids()[faction_pick.selected],
		"color": Game.COLORS.keys()[color_pick.selected],
		"difficulty": Game.DIFFICULTIES[difficulty_pick.selected],
	}


func start_game() -> void:
	var s := picked_settings()
	s["enemy_faction"] = "federation" if s["faction"] == "alliance" else "alliance"
	Game.start_skirmish(s)
