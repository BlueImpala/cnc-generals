class_name MultiplayerMenu
extends VBoxContainer
## The online pages of the main menu: connect to a server, pick or create a game, then the lobby (players,
## factions, colors, teams, computer players, ready, chat) until the host starts. Uses the Net autoload.

signal back

const SETTINGS_FILE := "user://settings.cfg"
const DEFAULT_SERVER := "ws://localhost:9080"

var net: NetClient
var lobby: Lobby
var sfx: Sfx

var _connect_page: VBoxContainer
var _rooms_page: VBoxContainer
var _lobby_page: VBoxContainer
var _name_edit: LineEdit
var _server_edit: LineEdit
var _status: Label
var _room_list: ItemList
var _rooms: Array = []
var _code_edit: LineEdit
var _lobby_title: Label
var _map_pick: OptionButton
var _slot_box: GridContainer
var _chat_text: RichTextLabel
var _chat_edit: LineEdit
var _start_button: Button
var _lobby_status: Label


func _init(p_net: NetClient = null, p_sfx: Sfx = null) -> void:
	net = p_net
	sfx = p_sfx


func _ready() -> void:
	if net == null:
		net = Net
	add_theme_constant_override("separation", 10)
	_build_connect()
	_build_rooms()
	_build_lobby()
	net.connected.connect(_on_connected)
	net.connection_failed.connect(func(t): _set_status(t))
	net.connection_lost.connect(_on_connection_lost)
	net.rooms_listed.connect(_on_rooms)
	net.joined_room.connect(_on_joined)
	net.left_room.connect(_on_left_room)
	net.server_error.connect(func(t): _set_status(t); _lobby_status.text = t)
	show_page(_connect_page)


## Developer runs (command line): nethost=URL creates a game and starts it once a guest is ready;
## netjoin=URL joins the first open game and says it's ready.
## Testing: host or join a game without clicking. With `netmap=NAME` the host plays on that map, fills the
## other slots with computers on alternating teams and puts the guest on team 2.
func autostart(mode: String, url: String) -> void:
	var map_path := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("netmap="):
			map_path = "res://scenes/maps/%s.tscn" % a.get_slice("=", 1)
	_name_edit.text = "Host" if mode == "host" else "Guest"
	_server_edit.text = url
	var started := [false]
	net.connected.connect(func():
		if net.in_room():
			return
		if mode == "host":
			net.create_room("Test game", 2)
		else:
			_auto_join(), CONNECT_ONE_SHOT)
	net.joined_room.connect(func():
		await get_tree().process_frame
		if mode == "guest":
			lobby.request({"ready": true})
		else:
			if map_path != "":
				lobby.set_map(map_path)
				for i in range(2, lobby.slots.size()):
					lobby.set_slot(i, {"kind": "ai", "team": i % 2, "faction": "alliance" if i % 2 == 0 else "federation"})
			lobby.changed.connect(func():
				if map_path != "" and lobby.slots[1]["kind"] == "human" and lobby.slots[1]["team"] != 1:
					lobby.set_slot(1, {"team": 1})
					return
				if lobby.can_start() == "" and not started[0]:
					started[0] = true
					lobby.start()), CONNECT_ONE_SHOT)
	_connect()


func _auto_join() -> void:
	for attempt in 60:
		var found := []
		net.rooms_listed.connect(func(r): found.append_array(r), CONNECT_ONE_SHOT)
		net.list_rooms()
		await get_tree().create_timer(0.5).timeout
		if not found.is_empty():
			net.join_room(found[0]["code"])
			return


func open() -> void:
	visible = true
	if net.in_room() and lobby:
		show_page(_lobby_page)
	elif net.is_online():
		show_page(_rooms_page)
		net.list_rooms()
	else:
		show_page(_connect_page)


func show_page(page: Control) -> void:
	for p in [_connect_page, _rooms_page, _lobby_page]:
		p.visible = p == page


# ------------------------------------------------------------------ pages

func _build_connect() -> void:
	_connect_page = _page()
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_FILE)
	_name_edit = _field(_connect_page, "Your name", cfg.get_value("online", "name", "Commander"))
	_server_edit = _field(_connect_page, "Server", cfg.get_value("online", "server", DEFAULT_SERVER))
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD
	_connect_page.add_child(_status)
	_button(_connect_page, "Connect", _connect)
	_button(_connect_page, "Back", func(): back.emit())


func _build_rooms() -> void:
	_rooms_page = _page()
	var l := Label.new()
	l.text = "Open games"
	_rooms_page.add_child(l)
	_room_list = ItemList.new()
	_room_list.custom_minimum_size = Vector2(0, 160)
	_room_list.item_activated.connect(func(i): net.join_room(_rooms[i]["code"]))
	_rooms_page.add_child(_room_list)
	var row := HBoxContainer.new()
	_rooms_page.add_child(row)
	_button(row, "Refresh", func(): net.list_rooms()).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(row, "Join selected", func():
		var sel := _room_list.get_selected_items()
		if not sel.is_empty():
			net.join_room(_rooms[sel[0]]["code"])).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_code_edit = _field(_rooms_page, "Game code", "")
	_button(_rooms_page, "Join by code", func(): net.join_room(_code_edit.text))
	_button(_rooms_page, "Create game", func(): net.create_room("", 4))
	_button(_rooms_page, "Disconnect", func():
		net.disconnect_from_server()
		show_page(_connect_page))


func _build_lobby() -> void:
	_lobby_page = _page()
	_lobby_title = Label.new()
	_lobby_title.add_theme_font_size_override("font_size", 22)
	_lobby_page.add_child(_lobby_title)
	var map_row := HBoxContainer.new()
	_lobby_page.add_child(map_row)
	var ml := Label.new()
	ml.text = "Map"
	ml.custom_minimum_size = Vector2(130, 0)
	map_row.add_child(ml)
	_map_pick = _pick(Game.MAPS.map(func(m): return "%s (%d players)" % [Game.map_info(m)["name"], Game.map_info(m)["players"]]), 0,
		func(k):
			if lobby and net.is_host():
				var problem := lobby.set_map(Game.MAPS[k])
				if problem != "":
					_lobby_status.text = problem
					_refresh_lobby())
	_map_pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_row.add_child(_map_pick)
	_slot_box = GridContainer.new()
	_slot_box.columns = 6
	_slot_box.add_theme_constant_override("h_separation", 8)
	_lobby_page.add_child(_slot_box)
	_chat_text = RichTextLabel.new()
	_chat_text.custom_minimum_size = Vector2(0, 110)
	_chat_text.scroll_following = true
	_lobby_page.add_child(_chat_text)
	_chat_edit = LineEdit.new()
	_chat_edit.placeholder_text = "Say something (Enter)"
	_chat_edit.text_submitted.connect(func(t):
		if lobby:
			lobby.say(t)
		_chat_edit.text = "")
	_lobby_page.add_child(_chat_edit)
	_lobby_status = Label.new()
	_lobby_status.autowrap_mode = TextServer.AUTOWRAP_WORD
	_lobby_page.add_child(_lobby_status)
	_start_button = _button(_lobby_page, "Start game", _on_start)
	_button(_lobby_page, "Leave", func():
		net.leave_room()
		net.list_rooms())


# ------------------------------------------------------------------ actions

func _connect() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_FILE)
	cfg.set_value("online", "name", _name_edit.text)
	cfg.set_value("online", "server", _server_edit.text)
	cfg.save(SETTINGS_FILE)
	_set_status("Connecting to %s..." % _server_edit.text)
	net.connect_to(_server_edit.text.strip_edges(), _name_edit.text.strip_edges())


func _on_connected() -> void:
	if net.in_room():
		return                      # a reconnect
	_set_status("")
	show_page(_rooms_page)
	net.list_rooms()


func _on_connection_lost(reconnecting: bool) -> void:
	if not reconnecting:
		_set_status("Lost the connection to the server")
		show_page(_connect_page)


func _on_rooms(rooms: Array) -> void:
	_rooms = rooms
	_room_list.clear()
	for r in rooms:
		_room_list.add_item("%s  —  %s  (%d/%d)   [%s]" % [r["name"], r["host_name"], r["players"], r["max"], r["code"]])
	if rooms.is_empty():
		_room_list.add_item("No open games. Create one!")
		_room_list.set_item_disabled(0, true)
		_rooms = [{}]


func _on_joined() -> void:
	if lobby:
		lobby.queue_free()
	lobby = Lobby.new(net)
	net.add_child(lobby)
	lobby.changed.connect(_refresh_lobby)
	lobby.chat_received.connect(_on_chat)
	lobby.match_started.connect(func(m): Game.start_match(m))
	if net.is_host():
		lobby.host_setup()
	_chat_text.clear()
	_lobby_status.text = ""
	show_page(_lobby_page)
	_refresh_lobby()


func _on_left_room(text: String) -> void:
	if lobby:
		lobby.queue_free()
		lobby = null
	_set_status(text)
	show_page(_rooms_page if net.is_online() else _connect_page)


func _on_chat(who: String, text: String) -> void:
	_chat_text.append_text("[b]%s:[/b] %s\n" % [who.xml_escape(), text.xml_escape()])


func _on_start() -> void:
	if lobby == null:
		return
	if net.is_host():
		var problem := lobby.start()
		_lobby_status.text = problem
	else:
		var s := lobby.my_slot()
		if s >= 0:
			lobby.request({"ready": not lobby.slots[s]["ready"]})


# ------------------------------------------------------------------ lobby table

func _refresh_lobby() -> void:
	if lobby == null:
		return
	var info := Game.map_info(lobby.map_path if lobby.map_path != "" else Game.DEFAULT_MAP)
	_lobby_title.text = "%s  —  code %s  —  %s" % [net.room_name, net.room_code, info["name"]]
	_map_pick.select(maxi(Game.MAPS.find(lobby.map_path), 0))
	_map_pick.disabled = not net.is_host()
	for c in _slot_box.get_children():
		c.queue_free()
	for h in ["Player", "Faction", "Color", "Team", "Computer", "Ready"]:
		var l := Label.new()
		l.text = h
		l.add_theme_color_override("font_color", Color(0.8, 0.75, 0.6))
		_slot_box.add_child(l)
	var host := net.is_host()
	var mine := lobby.my_slot()
	for i in lobby.slots.size():
		var s: Dictionary = lobby.slots[i]
		var editable_self := i == mine
		var editable_ai: bool = host and s["kind"] == "ai"
		# player / kind
		if host and i > 0 and s["kind"] != "human":
			var kinds := ["Open", "Computer", "Closed"]
			var o := _pick(kinds, ["open", "ai", "closed"].find(s["kind"]), func(k): lobby.set_slot(i, {"kind": ["open", "ai", "closed"][k]}))
			_slot_box.add_child(o)
		else:
			var l := Label.new()
			l.text = s["name"] if s["kind"] in ["human", "ai"] else s["kind"].capitalize()
			_slot_box.add_child(l)
		if not s["kind"] in ["human", "ai"]:
			for k in 5:
				_slot_box.add_child(Control.new())
			continue
		var change := func(d: Dictionary):
			if editable_self:
				lobby.request(d)
			else:
				lobby.set_slot(i, d)
		var can_edit: bool = editable_self or editable_ai
		var factions := GameData.faction_ids()
		_slot_box.add_child(_pick(factions.map(func(f): return GameData.faction(f)["name"]), factions.find(s["faction"]),
			func(k): change.call({"faction": factions[k]}), can_edit))
		var colors := Game.COLORS.keys()
		var cp := _pick(colors, colors.find(s["color"]), func(k): change.call({"color": colors[k]}), can_edit)
		cp.add_theme_color_override("font_color", Game.COLORS.get(s["color"], Color.WHITE))
		_slot_box.add_child(cp)
		_slot_box.add_child(_pick(["1", "2", "3", "4"], s["team"], func(k): change.call({"team": k}), can_edit))
		if s["kind"] == "ai":
			_slot_box.add_child(_pick(["Easy", "Normal", "Hard"], Game.DIFFICULTIES.find(s["difficulty"]),
				func(k): change.call({"difficulty": Game.DIFFICULTIES[k]}), editable_ai))
		else:
			_slot_box.add_child(Control.new())
		var ready := Label.new()
		ready.text = "host" if s["kind"] == "human" and s["peer"] == net.host_id else ("yes" if s["ready"] else "no")
		_slot_box.add_child(ready)
	if host:
		_start_button.text = "Start game"
		_lobby_status.text = lobby.can_start()
	else:
		_start_button.text = "Not ready" if mine >= 0 and lobby.slots[mine]["ready"] else "Ready"


# ------------------------------------------------------------------ widgets

func _page() -> VBoxContainer:
	var p := VBoxContainer.new()
	p.add_theme_constant_override("separation", 10)
	add_child(p)
	return p


func _field(parent: Node, label: String, value: String) -> LineEdit:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(130, 0)
	row.add_child(l)
	var e := LineEdit.new()
	e.text = value
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(e)
	return e


func _pick(items: Array, selected: int, on_pick: Callable, enabled := true) -> OptionButton:
	var o := OptionButton.new()
	for it in items:
		o.add_item(str(it))
	o.select(maxi(selected, 0))
	o.disabled = not enabled
	o.item_selected.connect(on_pick)
	return o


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


func _set_status(text: String) -> void:
	_status.text = text
