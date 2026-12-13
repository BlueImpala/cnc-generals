extends TestCase
## Module 25: real audio and unit voices. Goal: none of the placeholder sounds are left.

const MAP_SCENE := "res://scenes/maps/desert_crossing.tscn"
const DT := 1.0 / 30.0
const EFFECTS := ["rifle", "mg", "cannon", "rocket", "missile", "flame", "explosion", "big_explosion", "collapse",
	"infantry_death", "place", "click", "select", "error", "radio", "victory_jingle", "defeat_jingle"]

var map: GameMap
var session: GameSession
var me: Player
var cpu: Player


func _setup() -> void:
	map = (load(MAP_SCENE) as PackedScene).instantiate() as GameMap
	tree.root.add_child(map)
	while not map.is_navigation_ready:
		await tree.process_frame
	session = GameSession.new()
	tree.root.add_child(session)
	session.set_physics_process(false)
	me = Player.new(0, "Me", "alliance", 0, true)
	cpu = Player.new(1, "CPU", "federation", 1)
	var players: Array[Player] = [me, cpu]
	session.setup(map, players)


func _teardown() -> void:
	session.queue_free()
	map.queue_free()
	await wait_frames(2)


func _step(seconds: float) -> void:
	for i in int(seconds / DT):
		session.step(DT)


func test_every_effect_is_a_recording() -> void:
	for name in EFFECTS:
		var list := Sfx.variants(name)
		check(not list.is_empty(), "'%s' has recordings" % name)
		for path in list:
			var s := Sfx.load_stream(path)
			check(s is AudioStreamOggVorbis and s.get_length() > 0.05, "%s loads (%s)" % [path, s])
	var weapons := ["rifle", "cannon", "explosion", "big_explosion", "infantry_death"]
	for name in weapons:
		check(Sfx.variants(name).size() >= 2, "'%s' has variety (%d recordings)" % [name, Sfx.variants(name).size()])


func test_no_placeholder_sounds_are_left() -> void:
	var code := FileAccess.get_file_as_string("res://scripts/audio/sfx.gd")
	for word in ["AudioStreamWAV", "AudioStreamGenerator", "_noise_burst", "_sweep", "sin("]:
		check(not code.contains(word), "the sound code doesn't synthesize anything (%s)" % word)
	# every sound the game can play comes from a file listed in the credits
	var credits := FileAccess.get_file_as_string("res://sounds/CREDITS.md")
	var m := Sfx.manifest()
	var paths: Array = []
	for list in m["sfx"].values():
		paths.append_array(list)
	for list in m["music"].values():
		paths.append_array(list)
	for unit in m["voice"].values():
		for list in unit.values():
			paths.append_array(list)
	for faction in m["announcer"].values():
		paths.append_array(faction.values())
	var missing := paths.filter(func(p): return not credits.contains("`%s`" % p.trim_prefix("res://sounds/")))
	check(missing.is_empty(), "every sound file is credited (%d not: %s)" % [missing.size(), missing.slice(0, 3)])
	check(paths.size() > 180, "%d sound files" % paths.size())


func test_music_has_calm_and_battle_tracks() -> void:
	for mood in ["calm", "battle"]:
		var tracks: Array = Sfx.manifest()["music"].get(mood, [])
		check(tracks.size() >= 2, "%d %s tracks" % [tracks.size(), mood])
		for t in tracks:
			var s := Sfx.load_stream(t)
			check(s != null and s.get_length() > 60.0, "%s is a full track (%.0f s)" % [t, s.get_length() if s else 0.0])


func test_every_unit_and_alert_has_a_voice() -> void:
	var m := Sfx.manifest()
	for f in GameData.faction_ids():
		for d in GameData.units_of(f):
			for event in ["select", "move", "attack"]:
				var lines: Array = m["voice"].get(d["id"], {}).get(event, [])
				check(lines.size() >= 2, "%s has %s lines (%d)" % [d["id"], event, lines.size()])
				for path in lines:
					check(Sfx.load_stream(path) != null, "%s loads" % path)
		var announcer: Dictionary = m["announcer"].get(f, {})
		for kind in GameSession.ALERT_TEXT.keys() + ["victory", "defeat", "insufficient_funds", "player_defeated"]:
			check(announcer.has(kind) and Sfx.load_stream(announcer[kind]) != null, "the %s announcer says '%s'" % [f, kind])


func test_buses_for_volume_settings() -> void:
	Sfx.ensure_buses()
	for b in Sfx.BUSES:
		check(AudioServer.get_bus_index(b) > 0, "bus %s exists" % b)
	var sfx := Sfx.new()
	tree.root.add_child(sfx)
	check_eq(sfx.music.bus, &"Music", "music plays on the Music bus")
	sfx.queue_free()
	await wait_frames(1)


func test_a_battle_sounds_like_one() -> void:
	await _setup()
	var sfx := Sfx.new()
	tree.root.add_child(sfx)
	sfx.listen_to(session)
	sfx.play_music()
	check_eq(sfx.mood, "calm", "calm music before the fight")
	var tank := session.spawn_unit("al_hunter_tank", me, map.ground(Vector2(0, 0)))
	session.spawn_unit("fd_heavy_tank", cpu, map.ground(Vector2(14, 0)))
	var trooper := session.spawn_unit("fd_conscript", cpu, map.ground(Vector2(10, 6)))
	_step(4.0)
	sfx._process(0.1)
	check(sfx.played > 3, "weapons and hits make sounds (%d)" % sfx.played)
	check_eq(sfx.mood, "battle", "battle music while your tank fights")
	var before := sfx.played
	if is_instance_valid(trooper) and trooper.is_alive():
		trooper.die()
	check(sfx.played > before, "a dying soldier makes a sound")
	# far from the fight and long after it: calm again
	sfx._last_fight = session.sim_time - Sfx.BATTLE_HOLD - 1.0
	sfx._process(0.1)
	check_eq(sfx.mood, "calm", "calm again once the fighting is over")
	# unit lines and the announcer
	sfx.unit_voice("al_hunter_tank", "select")
	check_eq(sfx.voices_played, 1, "the tank answers when selected")
	sfx.unit_voice("al_hunter_tank", "move")
	check_eq(sfx.voices_played, 1, "lines don't talk over each other")
	session.send_alert(me, "base_attacked", map.ground(Vector2(0, 0)))
	session.send_alert(cpu, "low_power", map.ground(Vector2(0, 0)))
	check(sfx.announced.has("base_attacked"), "the announcer reports your alerts (%s)" % [sfx.announced])
	check(not sfx.announced.has("low_power"), "and not the enemy's")
	sfx.announce("base_attacked")
	check_eq(sfx.announced.count("base_attacked"), 1, "and doesn't repeat itself at once")
	check(tank != null, "")
	sfx.queue_free()
	await _teardown()


func test_victory_is_announced() -> void:
	await _setup()
	var sfx := Sfx.new()
	tree.root.add_child(sfx)
	sfx.listen_to(session)
	session.check_victory = true
	session.spawn_building("al_hq", me, map.ground(Vector2(-65, 65)))
	session.spawn_building("fd_hq", cpu, map.ground(Vector2(65, -65)))
	_step(0.5)
	for b in session.buildings_of(cpu):
		b.die()
	_step(1.5)
	check(session.is_over, "the game ends")
	check(sfx.announced.has("victory"), "'Mission accomplished' (%s)" % [sfx.announced])
	sfx.queue_free()
	await _teardown()
