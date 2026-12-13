extends Node
## Autoload "Prefs": the player's settings that aren't graphics (Graphics keeps those): sound volumes, camera
## speeds and key bindings. Everything is saved in user://settings.cfg as soon as it changes and loaded at
## start, so settings stick between runs. Presentation only: nothing here may change game state.

signal changed

const BUSES := ["Master", "SFX", "Voice", "Music"]
const BUS_NAMES := {"Master": "Master volume", "SFX": "Effects", "Voice": "Voices", "Music": "Music"}
## Keys a player can rebind, in menu order: action -> name. Rebinding changes the action's first key; other
## keys (arrow keys for panning) and mouse buttons stay.
const BINDABLE := {
	"cam_pan_up": "Camera up", "cam_pan_down": "Camera down", "cam_pan_left": "Camera left",
	"cam_pan_right": "Camera right", "cam_rotate_left": "Rotate left", "cam_rotate_right": "Rotate right",
	"cam_jump_base": "Jump to base", "order_attack_move": "Attack-move", "order_stop": "Stop",
	"order_guard": "Guard", "pause": "Pause menu",
}
const DEFAULTS := {"volume": {"Master": 1.0, "SFX": 1.0, "Voice": 1.0, "Music": 0.8},
	"camera_pan": 1.0, "camera_rotate": 1.0, "edge_pan": true}

var path := "user://settings.cfg"
var volume := {}                  # bus -> 0..1
var camera_pan := 1.0             # multiplier for RTSCamera.pan_speed (0.4 - 2.5)
var camera_rotate := 1.0          # multiplier for RTSCamera.rotate_speed_deg
var edge_pan := true              # pan when the mouse touches a screen edge
var keys := {}                    # action -> physical keycode, only for keys changed from the default
var _default_keys := {}           # action -> physical keycode as the project defines it
var _default_events := {}         # action -> its input events as the project defines them


func _ready() -> void:
	for action in BINDABLE:
		_default_keys[action] = _first_key(action)
		_default_events[action] = InputMap.action_get_events(action) if InputMap.has_action(action) else []
	load_from(path)


## Read settings from a file (missing values get defaults) and apply them.
func load_from(file: String) -> void:
	path = file
	var cfg := ConfigFile.new()
	cfg.load(file)
	volume = {}
	for b in BUSES:
		volume[b] = clampf(float(cfg.get_value("audio", b, DEFAULTS["volume"][b])), 0.0, 1.0)
	camera_pan = clampf(float(cfg.get_value("controls", "camera_pan", DEFAULTS["camera_pan"])), 0.4, 2.5)
	camera_rotate = clampf(float(cfg.get_value("controls", "camera_rotate", DEFAULTS["camera_rotate"])), 0.4, 2.5)
	edge_pan = bool(cfg.get_value("controls", "edge_pan", DEFAULTS["edge_pan"]))
	keys = {}
	if cfg.has_section("keys"):
		for action in cfg.get_section_keys("keys"):
			if BINDABLE.has(action):
				keys[action] = int(cfg.get_value("keys", action))
	apply()


func save() -> void:
	var cfg := ConfigFile.new()
	cfg.load(path)        # keep what others keep there (graphics, multiplayer name)
	for b in BUSES:
		cfg.set_value("audio", b, volume[b])
	cfg.set_value("controls", "camera_pan", camera_pan)
	cfg.set_value("controls", "camera_rotate", camera_rotate)
	cfg.set_value("controls", "edge_pan", edge_pan)
	if cfg.has_section("keys"):
		cfg.erase_section("keys")
	for action in keys:
		cfg.set_value("keys", action, keys[action])
	cfg.save(path)


func apply() -> void:
	Sfx.ensure_buses()
	for b in BUSES:
		var i := AudioServer.get_bus_index(b)
		if i >= 0:
			AudioServer.set_bus_volume_db(i, linear_to_db(maxf(volume[b], 0.0001)))
			AudioServer.set_bus_mute(i, volume[b] <= 0.001)
	for action in BINDABLE:
		_set_first_key(action, keys.get(action, _default_keys[action]))
	changed.emit()


func set_volume(bus: String, value: float) -> void:
	volume[bus] = clampf(value, 0.0, 1.0)
	apply()
	save()


func set_camera(pan: float, rotate: float, edge: bool) -> void:
	camera_pan = clampf(pan, 0.4, 2.5)
	camera_rotate = clampf(rotate, 0.4, 2.5)
	edge_pan = edge
	apply()
	save()


## Bind an action's main key. Returns the action that had this key before (now unbound from it), or "".
func bind(action: String, physical_keycode: int) -> String:
	var clash := ""
	for other in BINDABLE:
		if other != action and key_of(other) == physical_keycode:
			clash = other
			keys[other] = KEY_NONE
	keys[action] = physical_keycode
	if keys[action] == _default_keys[action]:
		keys.erase(action)
	apply()
	save()
	return clash


func key_of(action: String) -> int:
	return keys.get(action, _default_keys.get(action, KEY_NONE))


func key_name(action: String) -> String:
	var k := key_of(action)
	return "—" if k == KEY_NONE else OS.get_keycode_string(k)


func reset_keys() -> void:
	keys = {}
	apply()
	save()


func reset_all() -> void:
	volume = DEFAULTS["volume"].duplicate()
	camera_pan = DEFAULTS["camera_pan"]
	camera_rotate = DEFAULTS["camera_rotate"]
	edge_pan = DEFAULTS["edge_pan"]
	keys = {}
	apply()
	save()


func _first_key(action: String) -> int:
	if not InputMap.has_action(action):
		return KEY_NONE
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey:
			return ev.physical_keycode if ev.physical_keycode != KEY_NONE else ev.keycode
	return KEY_NONE


## The action's events as the project defines them, with `key` in place of its first key (none if KEY_NONE).
func _set_first_key(action: String, key: int) -> void:
	if not InputMap.has_action(action):
		return
	InputMap.action_erase_events(action)
	var placed := false
	for ev in _default_events[action]:
		if ev is InputEventKey and not placed:
			placed = true
			if key != KEY_NONE:
				InputMap.action_add_event(action, _key_event(key))
		else:
			InputMap.action_add_event(action, ev)
	if not placed and key != KEY_NONE:
		InputMap.action_add_event(action, _key_event(key))


static func _key_event(key: int) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.physical_keycode = key
	return ev
