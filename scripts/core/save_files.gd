class_name SaveFiles
extends RefCounted
## Saved games and replays on disk (Module 24). Each file holds two values, compressed: a small header for
## the lists in the menus ({kind, name, map, map_name, date, time, players}) and then the body.
##   saved game: {setup (Game.game_setup), state (GameSession.save_state), replay (see GameSession.make_replay,
##                so a loaded game still gets a whole replay), camera: {focus, yaw, zoom}}
##   replay:     GameSession.make_replay(): {version, setup, start, commands, sync, end_tick, winner_team}
## Replays of finished games are kept automatically; the oldest go once there are more than MAX_REPLAYS.

const SAVE_DIR := "user://saves"
const REPLAY_DIR := "user://replays"
const SAVE_EXT := "save"
const REPLAY_EXT := "replay"
const MAX_REPLAYS := 20
const MAX_SAVES := 50

## Tests point these elsewhere so they don't touch the player's files.
static var save_dir := SAVE_DIR
static var replay_dir := REPLAY_DIR


static func write(path: String, header: Dictionary, body: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open_compressed(path, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		push_error("SaveFiles: can't write %s (%s)" % [path, error_string(FileAccess.get_open_error())])
		return false
	f.store_var(header)
	f.store_var(body)
	f.close()
	return true


static func read_header(path: String) -> Dictionary:
	var f := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return {}
	var h: Variant = f.get_var()
	return h if h is Dictionary else {}


static func read_body(path: String) -> Dictionary:
	var f := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return {}
	f.get_var()
	var b: Variant = f.get_var()
	return b if b is Dictionary else {}


## Headers of the files in `dir`, newest first, each with its "path".
static func list(dir: String, ext: String) -> Array:
	var out := []
	if not DirAccess.dir_exists_absolute(dir):
		return out
	for name in DirAccess.get_files_at(dir):
		if name.get_extension() != ext:
			continue
		var h := read_header(dir.path_join(name))
		if h.is_empty():
			continue
		h["path"] = dir.path_join(name)
		h["modified"] = FileAccess.get_modified_time(h["path"])
		out.append(h)
	out.sort_custom(func(a, b): return [a.get("date", ""), a["path"]] > [b.get("date", ""), b["path"]])
	return out


static func delete(path: String) -> void:
	DirAccess.remove_absolute(path)


## The header for a game in progress or finished.
static func header_for(kind: String, session: GameSession, setup: Dictionary, name := "") -> Dictionary:
	var map_path: String = setup.get("map", session.map.scene_file_path if session.map else "")
	var t := int(session.sim_time)
	var players := []
	for p in session.players:
		players.append("%s (%s)" % [p.name, GameData.faction(p.faction_id).get("name", p.faction_id)])
	return {"kind": kind, "name": name, "map": map_path, "map_name": Game.map_info(map_path)["name"],
		"date": Time.get_datetime_string_from_system(false, true), "time": "%d:%02d" % [t / 60, t % 60],
		"players": players, "tick": session.tick}


## A file name from the date and map, unique in `dir`.
static func new_path(dir: String, ext: String, map_name: String) -> String:
	var stamp := Time.get_datetime_string_from_system(false, false).replace(":", "-").replace("T", "_")
	var base := "%s_%s" % [stamp, map_name.to_snake_case()]
	var path := dir.path_join("%s.%s" % [base, ext])
	var n := 2
	while FileAccess.file_exists(path):
		path = dir.path_join("%s_%d.%s" % [base, n, ext])
		n += 1
	return path


## Keep the newest `keep` files of a kind.
static func prune(dir: String, ext: String, keep: int) -> void:
	var all := list(dir, ext)
	for i in range(keep, all.size()):
		delete(all[i]["path"])
