class_name Sfx
extends Node
## Game sound (Module 25): CC0 recordings for weapons, explosions and the interface, generated voices for units
## and the announcer, and music that changes with the fighting. Files and their sources: sounds/manifest.json
## and sounds/CREDITS.md, built by tools/build_sounds.sh.
##
## Battle sounds play in 3D at their position; interface sounds, voices and music play flat. Everything goes
## through one of the buses SFX, Voice and Music (created here if the project has none), for volume settings.
## Randomness here (which recording, pitch) is presentation only and never touches the simulation.

const MANIFEST := "res://sounds/manifest.json"
const POOL := 24                     # 3D voices at once
const BUSES := ["SFX", "Voice", "Music"]
const VOICE_GAP := 0.35              # seconds between unit lines
const ANNOUNCE_REPEAT := 4.0         # the same announcement isn't repeated within this time
const BATTLE_RANGE := 50.0           # shots this close to your forces mean you're in a fight
const BATTLE_HOLD := 25.0            # battle music keeps going this long after the last nearby fight
const FADE := 2.5                    # music crossfade, seconds
const MUSIC_DB := -9.0

var enabled := true
var played := 0                      # for tests
var voices_played := 0               # for tests
var announced: Array[String] = []    # for tests: announcer lines, in order
var mood := "calm"                   # music: "calm" or "battle"
var session: GameSession

var music: AudioStreamPlayer         # the track playing now
var _music_old: AudioStreamPlayer    # the track fading out
var _music_index := {"calm": 0, "battle": 0}
var _fade := 1.0
var _last_fight := -INF
var _voices: Array[AudioStreamPlayer3D] = []
var _ui: AudioStreamPlayer
var _voice: AudioStreamPlayer        # unit lines
var _announcer: AudioStreamPlayer
var _announce_queue: Array[String] = []
var _announce_times := {}
var _next := 0
var _voice_ready_at := 0.0
var _my_positions: Array[Vector2] = []
var _positions_age := 99.0
var _last_selection: Array = []


func _ready() -> void:
	ensure_buses()
	for i in POOL:
		var v := AudioStreamPlayer3D.new()
		v.unit_size = 25.0
		v.max_distance = 160.0
		v.bus = "SFX"
		add_child(v)
		_voices.append(v)
	_ui = _flat("SFX")
	_voice = _flat("Voice")
	_announcer = _flat("Voice")
	_announcer.finished.connect(_next_announcement)
	music = _flat("Music")
	_music_old = _flat("Music")
	for m in [music, _music_old]:
		m.finished.connect(_on_track_finished.bind(m))


func _flat(bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	add_child(p)
	return p


func _exit_tree() -> void:
	for v in _voices:
		v.stop()
		v.stream = null
	for p in [_ui, _voice, _announcer, music, _music_old]:
		p.stop()
		p.stream = null


## The SFX, Voice and Music buses (children of Master), so each can get its own volume.
static func ensure_buses() -> void:
	for b in BUSES:
		if AudioServer.get_bus_index(b) == -1:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, b)
			AudioServer.set_bus_send(i, "Master")


# ------------------------------------------------------------------ the sound files

## What sounds/manifest.json lists: {sfx: {name: [paths]}, music: {calm, battle}, voice: {unit_id: {event:
## [paths]}}, announcer: {faction: {line: path}}}. Read once per run.
static func manifest() -> Dictionary:
	var cache: Dictionary = _cache()
	if not cache.has("_manifest"):
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
		cache["_manifest"] = data if data is Dictionary else {}
	return cache["_manifest"]


static func _cache() -> Dictionary:
	return (Engine.get_main_loop() as SceneTree).root.get_node("Game").sound_cache


## The recordings of an effect (e.g. "cannon"): one is picked at random each time it plays.
static func variants(name: String) -> Array:
	return manifest().get("sfx", {}).get(name, [])


static func load_stream(path: String) -> AudioStream:
	var cache := _cache()
	if not cache.has(path):
		cache[path] = load(path) if ResourceLoader.exists(path) else null
	return cache[path]


## One recording of an effect, or null if there is none.
static func stream(name: String) -> AudioStream:
	var list := variants(name)
	return load_stream(list[randi() % list.size()]) if not list.is_empty() else null


# ------------------------------------------------------------------ playing

func play_at(name: String, pos: Vector3, volume_db := 0.0) -> void:
	if not enabled or not is_inside_tree():
		return
	var s := stream(name)
	if s == null:
		return
	var v := _voices[_next]
	_next = (_next + 1) % POOL
	v.stream = s
	v.volume_db = volume_db
	v.pitch_scale = randf_range(0.93, 1.07)
	v.global_position = pos
	v.play()
	played += 1


func play_ui(name: String, volume_db := -4.0) -> void:
	if not enabled or not is_inside_tree():
		return
	var s := stream(name)
	if s == null:
		return
	_ui.stream = s
	_ui.volume_db = volume_db
	_ui.play()
	played += 1


## A unit answering: `event` is "select", "move" or "attack". Lines don't overlap; a new one waits for a
## short gap after the last.
func unit_voice(unit_id: String, event: String) -> void:
	if not enabled or not is_inside_tree():
		return
	var now := Time.get_ticks_msec() / 1000.0
	if _voice.playing or now < _voice_ready_at:
		return
	var lines: Array = manifest().get("voice", {}).get(unit_id, {}).get(event, [])
	if lines.is_empty():
		return
	_voice.stream = load_stream(lines[randi() % lines.size()])
	_voice.volume_db = -2.0
	_voice.play()
	_voice_ready_at = now + _voice.stream.get_length() + VOICE_GAP
	voices_played += 1


## The announcer of the local player's faction says `line` (see tools/audio/voices.json), after a radio beep.
## Announcements queue up instead of talking over each other; the same one isn't repeated within a few seconds.
func announce(line: String) -> void:
	if not enabled or not is_inside_tree():
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_announce_times.get(line, -INF)) < ANNOUNCE_REPEAT or line in _announce_queue:
		return
	_announce_times[line] = now
	announced.append(line)
	_announce_queue.append(line)
	if not _announcer.playing:
		_next_announcement()


func _next_announcement() -> void:
	if _announce_queue.is_empty() or not is_inside_tree():
		return
	var line: String = _announce_queue.pop_front()
	var faction := session.local_player.faction_id if session and session.local_player else "alliance"
	var by_faction: Dictionary = manifest().get("announcer", {})
	var lines: Dictionary = by_faction.get(faction, by_faction.get("alliance", {}))
	if not lines.has(line):
		_next_announcement()
		return
	play_ui("radio", -12.0)
	_announcer.stream = load_stream(lines[line])
	_announcer.play()


# ------------------------------------------------------------------ music

## Start the music (calm). In a game, it turns to battle music while fighting goes on near your forces.
func play_music() -> void:
	if not enabled or not is_inside_tree():
		return
	if not music.playing:
		_start_track(mood)


func set_mood(new_mood: String) -> void:
	if new_mood == mood:
		return
	mood = new_mood
	if music.playing:
		_start_track(mood)


func _start_track(m: String) -> void:
	var tracks: Array = manifest().get("music", {}).get(m, [])
	if tracks.is_empty():
		return
	var s := load_stream(tracks[_music_index[m] % tracks.size()])
	_music_index[m] += 1
	if s == null:
		return
	# crossfade: the playing track becomes the old one and fades out
	var old := music
	music = _music_old
	_music_old = old
	music.stream = s
	music.volume_db = -60.0 if _music_old.playing else MUSIC_DB
	music.play()
	_fade = 0.0 if _music_old.playing else 1.0


func _on_track_finished(player: AudioStreamPlayer) -> void:
	if player == music:
		_start_track(mood)


func _process(delta: float) -> void:
	if _fade < 1.0:
		_fade = minf(_fade + delta / FADE, 1.0)
		music.volume_db = lerpf(-40.0, MUSIC_DB, sqrt(_fade))
		_music_old.volume_db = lerpf(MUSIC_DB, -60.0, _fade)
		if _fade >= 1.0:
			_music_old.stop()
	if session and not session.is_over:
		_positions_age += delta
		var fighting := session.sim_time - _last_fight < BATTLE_HOLD
		set_mood("battle" if fighting else "calm")


## Note a fight at `pos` if it is near anything of ours (positions refreshed once a second).
func _note_fight(pos: Vector3) -> void:
	if session == null or session.local_player == null:
		return
	if _positions_age > 1.0:
		_positions_age = 0.0
		_my_positions.clear()
		for e in session.entities:
			if e.player == session.local_player and e.is_alive():
				_my_positions.append(Vector2(e.global_position.x, e.global_position.z))
	var p := Vector2(pos.x, pos.z)
	for q in _my_positions:
		if p.distance_squared_to(q) < BATTLE_RANGE * BATTLE_RANGE:
			_last_fight = session.sim_time
			return


# ------------------------------------------------------------------ game hooks

## Hook a game session up: shots, hits, deaths, the local player's alerts, defeats and the end of the game.
func listen_to(p_session: GameSession) -> void:
	session = p_session
	session.shot_fired.connect(_on_shot)
	session.impact.connect(_on_impact)
	session.entity_added.connect(func(e: Entity): e.died.connect(_on_died))
	for e in session.entities:
		e.died.connect(_on_died)
	session.alert.connect(func(p, kind, _t, _pos):
		if p == session.local_player:
			announce(kind)
			if kind in ["base_attacked", "units_attacked"]:
				_last_fight = session.sim_time)
	session.player_defeated.connect(func(p):
		if p != session.local_player and session.players.size() > 2 and not session.is_over:
			announce("player_defeated"))
	session.game_over.connect(_on_game_over)


## The local player's interface: unit lines when you select or give orders, and placement and production
## feedback. Any of the arguments may be null.
func listen_to_ui(selection: SelectionManager, panel: CommandPanel, placer: BuildPlacer) -> void:
	if selection:
		selection.selection_changed.connect(func(selected: Array):
			# only a newly picked unit answers (not a selection that shrank because a unit died)
			var fresh := selected.filter(func(e): return not e in _last_selection)
			_last_selection = selected.duplicate()
			var u := _first_own_unit(fresh)
			if u:
				unit_voice(u.def_id, "select"))
		selection.order_issued.connect(func(type: Order.Type, units: Array):
			var u := _first_own_unit(units)
			if u:
				unit_voice(u.def_id, "attack" if type in [Order.Type.ATTACK, Order.Type.ATTACK_MOVE] else "move"))
	if panel:
		panel.message.connect(func(text: String):
			if text.to_lower().contains("money") or text.to_lower().contains("fund"):
				announce("insufficient_funds")
			else:
				play_ui("error", -8.0))
		panel.trained.connect(func(_id): announce("training"))
	if placer:
		placer.placed.connect(func(b: Building):
			if b:
				play_at("place", b.global_position, -4.0)
			announce("building"))


func _first_own_unit(list: Array) -> Unit:
	for e in list:
		if e is Unit and is_instance_valid(e) and session and e.player == session.local_player:
			return e
	return null


func _on_shot(weapon: Weapon, pos: Vector3) -> void:
	match weapon.projectile:
		"bullet":
			play_at("mg" if weapon.reload < 0.4 else "rifle", pos, -8.0)
		"shell":
			play_at("cannon", pos, -3.0)
		"rocket":
			play_at("rocket", pos, -5.0)
		"missile":
			play_at("missile", pos, -5.0)
		"flame":
			play_at("flame", pos, -9.0)
	_note_fight(pos)


func _on_impact(kind: String, splash: float, pos: Vector3) -> void:
	if kind in ["shell", "rocket", "missile"]:
		play_at("big_explosion" if splash >= 3.0 else "explosion", pos, -4.0)


func _on_died(e: Entity) -> void:
	var pos := e.global_position
	if e is Building:
		play_at("collapse", pos, 0.0)
	elif e is Unit and e.def.get("armor", "") == "infantry":
		play_at("infantry_death", pos, -6.0)
	elif e is Unit:
		play_at("big_explosion", pos, -2.0)


func _on_game_over(winner: int) -> void:
	var me := session.local_player
	var won := me != null and winner == me.team
	play_ui("victory_jingle" if won else "defeat_jingle", -2.0)
	_announce_queue.clear()
	announce("victory" if won else "defeat")
