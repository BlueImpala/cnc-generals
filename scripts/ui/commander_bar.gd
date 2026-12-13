class_name CommanderBar
extends PanelContainer
## Commander powers (Module 26), on the left of the screen: the local player's command points, progress to the
## next one, and a button per power with its cost and cooldown. Powers with a target put the selection manager
## into targeting mode (left click uses it, right click or Esc cancels); others are used at once.

signal message(text: String)

const REFRESH := 0.25

var session: GameSession
var selection: SelectionManager
var points_label: Label
var next_bar: ProgressBar
var power_buttons := {}               # power id -> Button
var sw_buttons := {}                  # our superweapon building -> Button (Module 28)
var _box: VBoxContainer

var _timer := 0.0


func setup(p_session: GameSession, p_selection: SelectionManager) -> void:
	session = p_session
	selection = p_selection
	name = "CommanderBar"
	custom_minimum_size = Vector2(190, 0)
	var box := VBoxContainer.new()
	add_child(box)
	_box = box
	var title := Label.new()
	title.text = "Commander"
	title.add_theme_font_size_override("font_size", 15)
	box.add_child(title)
	points_label = Label.new()
	points_label.add_theme_font_size_override("font_size", 13)
	points_label.add_theme_color_override("font_color", Color(1.0, 0.82, 0.3))
	box.add_child(points_label)
	next_bar = ProgressBar.new()
	next_bar.custom_minimum_size = Vector2(170, 6)
	next_bar.show_percentage = false
	next_bar.max_value = 1.0
	next_bar.tooltip_text = "Next command point: one every %d s with a Headquarters, and one per $%d of enemies destroyed" % [
		int(GameData.rule("commander.points_every", 150)), int(GameData.rule("commander.value_per_point", 2500))]
	box.add_child(next_bar)
	for d in GameData.powers_of(session.local_player.faction_id):
		var b := Button.new()
		b.name = d["id"]
		b.focus_mode = Control.FOCUS_NONE
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.tooltip_text = "%s (%d command point%s, cooldown %d s)\n%s" % [d["name"], int(d["cost"]), "" if int(d["cost"]) == 1 else "s",
			int(d["cooldown"]), d.get("description", "")]
		b.pressed.connect(use.bind(d["id"]))
		box.add_child(b)
		power_buttons[d["id"]] = b
	refresh()


func _process(delta: float) -> void:
	_timer -= delta
	if _timer <= 0.0 and session:
		_timer = REFRESH
		refresh()


func refresh() -> void:
	var me := session.local_player
	points_label.text = "Command points: %d" % me.command_points
	next_bar.value = clampf(me.cp_time / float(GameData.rule("commander.points_every", 150)), 0.0, 1.0)
	for id in power_buttons:
		var d := GameData.power(id)
		var b: Button = power_buttons[id]
		var cd := me.power_cooldown(id, session.sim_time)
		b.text = "%s  [%d]%s" % [d["name"], int(d["cost"]), ("  %d s" % ceili(cd)) if cd > 0.0 else ""]
		var problem := session.power_problem(me, id)
		b.disabled = problem != ""
		b.modulate = Color(1.0, 0.85, 0.4) if selection.mode == SelectionManager.Mode.POWER and selection.power_id == id else Color.WHITE
	_refresh_superweapons()


## A button per superweapon we own, with its countdown; ready ones are aimed like a power.
func _refresh_superweapons() -> void:
	var mine := session.superweapons().filter(func(b): return b.player == session.local_player)
	for b in sw_buttons.keys():
		if not b in mine:
			sw_buttons[b].queue_free()
			sw_buttons.erase(b)
	for b in mine:
		if not sw_buttons.has(b):
			var btn := Button.new()
			btn.name = "Superweapon%d" % b.entity_id
			btn.focus_mode = Control.FOCUS_NONE
			btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			btn.tooltip_text = session.superweapon_of(b).get("description", "")
			btn.pressed.connect(fire.bind(b))
			_box.add_child(btn)
			sw_buttons[b] = btn
		var btn: Button = sw_buttons[b]
		var left := session.superweapon_time_left(b)
		var name: String = session.superweapon_of(b)["name"]
		btn.text = "%s  READY" % name if left <= 0.0 else "%s  %d:%02d" % [name, int(ceil(left)) / 60, int(ceil(left)) % 60]
		btn.disabled = left > 0.0
		var aiming := selection.mode == SelectionManager.Mode.POWER and selection.power_id == "sw:%d" % b.entity_id
		btn.modulate = Color(1.0, 0.85, 0.4) if aiming else (Color(1.0, 0.5, 0.4) if left <= 0.0 else Color.WHITE)


func fire(b: Building) -> void:
	var problem := session.superweapon_problem(b)
	if problem != "":
		message.emit(problem)
		return
	selection.begin_superweapon(b)
	refresh()


## Use a power: at once, or by picking a point on the map.
func use(id: String) -> void:
	var problem := session.power_problem(session.local_player, id)
	if problem != "":
		message.emit(problem)
		return
	if GameData.power(id).get("target", "none") == "point":
		selection.begin_power(id)
	else:
		var r: Variant = session.issue(Command.power(session.local_player, id))
		if r is String and r != "":
			message.emit(r)
	refresh()
