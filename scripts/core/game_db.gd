class_name GameDB
extends Node
## Loads and validates all game data from data/*.json. Available everywhere as the `GameData` autoload.
##
## Nothing about units, buildings, weapons or rules is hard-coded in game code: it all comes from here.
## Entries are plain Dictionaries with every optional field filled in, plus "id" (and "faction" for
## units/buildings). Call reload() to re-read the files at runtime.

signal data_reloaded

const DEFAULT_DIR := "res://data"
const TARGET_KINDS := ["ground", "air"]
const PROJECTILES := ["instant", "bullet", "rocket", "shell", "flame", "missile"]
const UNIT_CATEGORIES := ["infantry", "vehicle", "aircraft"]
const MOVEMENTS := ["foot", "wheels", "tracks", "air"]
const ABILITIES := ["build", "repair", "harvest", "hijack"]
const POWER_EFFECTS := ["spot", "repair", "money", "bombard"]
const BUILDING_ROLES := ["hq", "power", "production", "refinery", "defense", "support", "superweapon"]

const WEAPON_DEFAULTS := {"min_range": 0.0, "splash": 0.0, "burst": 1, "burst_delay": 0.0, "projectile_speed": 0.0,
	"animation": "fire"}
const WEAPON_ANIMATIONS := ["fire", "throw"]   # the soldier clip played on each shot (Module 17)
const UNIT_DEFAULTS := {"requires": [], "weapons": [], "abilities": [], "turret": false, "fly_height": 0.0}
const BUILDING_DEFAULTS := {"requires": [], "weapons": [], "turret": false, "free_unit": "", "tunnel": false, "income": 0}

# field -> expected Variant type, for required-field checks
const WEAPON_FIELDS := {"name": TYPE_STRING, "type": TYPE_STRING, "damage": TYPE_FLOAT, "reload": TYPE_FLOAT,
	"range": TYPE_FLOAT, "projectile": TYPE_STRING, "targets": TYPE_ARRAY}
const UNIT_FIELDS := {"name": TYPE_STRING, "category": TYPE_STRING, "movement": TYPE_STRING, "armor": TYPE_STRING,
	"health": TYPE_FLOAT, "speed": TYPE_FLOAT, "turn_speed": TYPE_FLOAT, "sight": TYPE_FLOAT, "radius": TYPE_FLOAT,
	"cost": TYPE_FLOAT, "build_time": TYPE_FLOAT, "built_at": TYPE_STRING}
const BUILDING_FIELDS := {"name": TYPE_STRING, "role": TYPE_STRING, "armor": TYPE_STRING, "health": TYPE_FLOAT,
	"power": TYPE_FLOAT, "footprint": TYPE_ARRAY, "sight": TYPE_FLOAT, "cost": TYPE_FLOAT, "build_time": TYPE_FLOAT}
const FACTION_FIELDS := {"id": TYPE_STRING, "name": TYPE_STRING, "color": TYPE_STRING, "builder": TYPE_STRING,
	"harvester": TYPE_STRING, "start_buildings": TYPE_ARRAY, "start_units": TYPE_ARRAY, "units": TYPE_DICTIONARY,
	"buildings": TYPE_DICTIONARY}

var data_dir := DEFAULT_DIR
var rules: Dictionary = {}
var weapons: Dictionary = {}
var units: Dictionary = {}
var buildings: Dictionary = {}
var factions: Dictionary = {}
var powers: Dictionary = {}          # commander powers (Module 26), from powers.json if present
var errors: Array[String] = []

## When false (tests that load broken data on purpose), problems are collected in `errors`
## without calling push_error.
var report_errors := true


func _ready() -> void:
	if rules.is_empty():
		load_from(DEFAULT_DIR)


## Re-read every data file from the current data_dir.
func reload() -> bool:
	return load_from(data_dir)


## Load all data from `dir`. Returns true when everything loaded and validated without errors.
func load_from(dir: String) -> bool:
	data_dir = dir
	errors.clear()
	rules = {}
	weapons = {}
	units = {}
	buildings = {}
	factions = {}
	powers = {}

	rules = _read_json(dir.path_join("rules.json"))
	var raw_weapons := _read_json(dir.path_join("weapons.json"))
	for id in raw_weapons:
		if str(id).begins_with("_"):
			continue
		weapons[id] = _with_defaults(raw_weapons[id], WEAPON_DEFAULTS, {"id": id})

	if FileAccess.file_exists(dir.path_join("powers.json")):
		var raw_powers := _read_json(dir.path_join("powers.json"))
		for id in raw_powers:
			if not str(id).begins_with("_"):
				powers[id] = _with_defaults(raw_powers[id], {"radius": 0.0}, {"id": id})

	var faction_dir := dir.path_join("factions")
	var files := DirAccess.get_files_at(faction_dir)
	if files.is_empty():
		_error("no faction files found in " + faction_dir)
	for file in files:
		if not file.ends_with(".json"):
			continue
		var f := _read_json(faction_dir.path_join(file))
		if f.is_empty():
			continue
		var fid: String = f.get("id", file.get_basename())
		if factions.has(fid):
			_error("duplicate faction id '%s' (%s)" % [fid, file])
			continue
		factions[fid] = f
		for uid in f.get("units", {}):
			_add_entry(units, uid, _with_defaults(f["units"][uid], UNIT_DEFAULTS,
					{"id": uid, "faction": fid, "model": _default_model(fid, uid)}), "unit")
		for bid in f.get("buildings", {}):
			_add_entry(buildings, bid, _with_defaults(f["buildings"][bid], BUILDING_DEFAULTS,
					{"id": bid, "faction": fid, "model": _default_model(fid, bid)}), "building")

	_validate()
	data_reloaded.emit()
	return errors.is_empty()


# ------------------------------------------------------------------ lookups

func unit(id: String) -> Dictionary:
	return units.get(id, {})


func building(id: String) -> Dictionary:
	return buildings.get(id, {})


func weapon(id: String) -> Dictionary:
	return weapons.get(id, {})


func faction(id: String) -> Dictionary:
	return factions.get(id, {})


## A unit or a building with this id.
func entity(id: String) -> Dictionary:
	return units.get(id, buildings.get(id, {}))


func power(id: String) -> Dictionary:
	return powers.get(id, {})


## The commander powers a faction has, in data-file order (the faction's "powers" list, or every power).
func powers_of(faction_id: String) -> Array:
	var ids: Array = faction(faction_id).get("powers", powers.keys())
	return ids.filter(func(id): return powers.has(id)).map(func(id): return powers[id])


func faction_ids() -> Array:
	var ids := factions.keys()
	ids.sort()
	return ids


func units_of(faction_id: String) -> Array:
	return units.values().filter(func(u): return u["faction"] == faction_id)


func buildings_of(faction_id: String) -> Array:
	return buildings.values().filter(func(b): return b["faction"] == faction_id)


## Units produced by a building, in data-file order.
func units_built_at(building_id: String) -> Array:
	return units.values().filter(func(u): return u["built_at"] == building_id)


## Read a rule by dotted path, e.g. rule("economy.starting_money").
func rule(path: String, default: Variant = null) -> Variant:
	var node: Variant = rules
	for key in path.split("."):
		if node is Dictionary and node.has(key):
			node = node[key]
		else:
			return default
	return node


func color_of(faction_id: String) -> Color:
	return Color.html(faction(faction_id).get("color", "#ffffff"))


# ------------------------------------------------------------------ combat math

## Damage percentage (0-1+) a weapon type does to an armor type, from rules.damage_chart.
func multiplier(weapon_type: String, armor: String) -> float:
	return float(rules.get("damage_chart", {}).get(weapon_type, {}).get(armor, 0.0)) / 100.0


## Damage of one hit of `weapon_id` against `armor`.
func damage_against(weapon_id: String, armor: String) -> float:
	var w := weapon(weapon_id)
	if w.is_empty():
		return 0.0
	return float(w["damage"]) * multiplier(w["type"], armor)


## Whether a weapon can shoot at a target definition (unit or building dictionary).
func can_target(weapon_id: String, target: Dictionary) -> bool:
	var kind := "air" if target.get("movement", "") == "air" else "ground"
	return kind in weapon(weapon_id).get("targets", [])


## Average damage per second of one weapon against an armor type (bursts included).
func weapon_dps(weapon_id: String, armor: String) -> float:
	var w := weapon(weapon_id)
	if w.is_empty():
		return 0.0
	return damage_against(weapon_id, armor) * float(w["burst"]) / float(w["reload"])


## Total damage per second an attacker (unit/building id) does to a target id, counting only
## weapons that can hit it.
func dps_vs(attacker_id: String, target_id: String) -> float:
	var a := entity(attacker_id)
	var t := entity(target_id)
	var total := 0.0
	for wid in a.get("weapons", []):
		if can_target(wid, t):
			total += weapon_dps(wid, t["armor"])
	return total


## Seconds for one attacker to destroy one target (INF if it can't hurt it).
func time_to_kill(attacker_id: String, target_id: String) -> float:
	var dps := dps_vs(attacker_id, target_id)
	return INF if dps <= 0.0 else float(entity(target_id)["health"]) / dps


# ------------------------------------------------------------------ loading helpers

func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		_error("missing data file: " + path)
		return {}
	var json := JSON.new()
	var err := json.parse(FileAccess.get_file_as_string(path))
	if err != OK:
		_error("%s: JSON error on line %d: %s" % [path, json.get_error_line(), json.get_error_message()])
		return {}
	if not json.data is Dictionary:
		_error("%s: top level must be an object" % path)
		return {}
	return json.data


func _with_defaults(entry: Variant, defaults: Dictionary, extra: Dictionary) -> Dictionary:
	var out: Dictionary = (entry as Dictionary).duplicate(true) if entry is Dictionary else {}
	for k in defaults:
		if not out.has(k):
			out[k] = defaults[k].duplicate() if defaults[k] is Array else defaults[k]
	for k in extra:
		if not out.has(k):
			out[k] = extra[k]
	return out


func _add_entry(table: Dictionary, id: String, entry: Dictionary, kind: String) -> void:
	if units.has(id) or buildings.has(id) or weapons.has(id):
		_error("duplicate id '%s' (%s)" % [id, kind])
		return
	table[id] = entry


func _default_model(faction_id: String, id: String) -> String:
	var short := id.split("_", true, 1)[1] if id.contains("_") else id
	return "res://models/%s/%s.glb" % [faction_id, short]


func _error(msg: String) -> void:
	errors.append(msg)
	if report_errors:
		push_error("GameData: " + msg)


# ------------------------------------------------------------------ validation

func _validate() -> void:
	var armor_types: Array = rules.get("armor_types", [])
	var weapon_types: Array = rules.get("weapon_types", [])
	if armor_types.is_empty():
		_error("rules.armor_types is empty")
	if weapon_types.is_empty():
		_error("rules.weapon_types is empty")
	var chart: Dictionary = rules.get("damage_chart", {})
	for wt in weapon_types:
		for at in armor_types:
			var v: Variant = chart.get(wt, {}).get(at)
			if not (v is float or v is int) or v < 0:
				_error("damage_chart.%s.%s must be a number >= 0" % [wt, at])
	for key in ["economy.starting_money", "economy.oil_field_amount", "economy.truck_capacity",
			"economy.harvest_time", "power.low_power_production_factor"]:
		if not (rule(key) is float or rule(key) is int):
			_error("rules.%s must be a number" % key)

	for id in weapons:
		var w: Dictionary = weapons[id]
		var where := "weapon '%s'" % id
		_check_fields(w, WEAPON_FIELDS, where)
		_check_in(w, "type", weapon_types, where)
		_check_in(w, "projectile", PROJECTILES, where)
		_check_in(w, "animation", WEAPON_ANIMATIONS, where)
		_check_positive(w, ["damage", "reload", "range"], where)
		if float(w.get("min_range", 0)) >= float(w.get("range", 0)):
			_error(where + ": min_range must be less than range")
		if int(w.get("burst", 1)) < 1:
			_error(where + ": burst must be >= 1")
		# rockets and artillery shells fly to a point on the ground: only their splash does damage
		var ballistic: bool = w.get("projectile") == "rocket" or (w.get("projectile") == "shell" and float(w.get("min_range", 0)) > 0.0)
		if ballistic and float(w.get("splash", 0)) <= 0.0:
			_error(where + ": rockets and artillery shells only hurt through splash, so they need splash > 0")
		var targets: Array = w.get("targets", [])
		if targets.is_empty() or targets.any(func(t): return not t in TARGET_KINDS):
			_error(where + ": targets must be a non-empty list of %s" % [TARGET_KINDS])

	for id in powers:
		var pw: Dictionary = powers[id]
		var where := "power '%s'" % id
		_check_fields(pw, {"name": TYPE_STRING, "effect": TYPE_STRING, "cost": TYPE_FLOAT, "cooldown": TYPE_FLOAT, "target": TYPE_STRING}, where)
		_check_in(pw, "target", ["point", "none"], where)
		_check_in(pw, "effect", POWER_EFFECTS, where)
		_check_positive(pw, ["cost", "cooldown"], where)
		if pw.has("weapon") and not weapons.has(pw["weapon"]):
			_error(where + ": unknown weapon '%s'" % pw["weapon"])

	for fid in factions:
		var f: Dictionary = factions[fid]
		var where := "faction '%s'" % fid
		_check_fields(f, FACTION_FIELDS, where)
		if not units.has(f.get("builder", "")) or unit(f.get("builder", ""))["faction"] != fid:
			_error(where + ": builder must be one of its own units")
		if not units.has(f.get("harvester", "")) or unit(f.get("harvester", ""))["faction"] != fid:
			_error(where + ": harvester must be one of its own units")
		for b in f.get("start_buildings", []):
			if not buildings.has(b):
				_error(where + ": unknown start building '%s'" % b)
		for u in f.get("start_units", []):
			if not units.has(u):
				_error(where + ": unknown start unit '%s'" % u)
		if not Color.html_is_valid(str(f.get("color", ""))):
			_error(where + ": color must be an HTML color like #2f6fe0")
		_check_tech_tree(fid, f)

	for id in units:
		var u: Dictionary = units[id]
		var where := "unit '%s'" % id
		_check_fields(u, UNIT_FIELDS, where)
		_check_in(u, "category", UNIT_CATEGORIES, where)
		_check_in(u, "movement", MOVEMENTS, where)
		_check_in(u, "armor", armor_types, where)
		_check_positive(u, ["health", "speed", "turn_speed", "sight", "radius", "build_time"], where)
		if float(u.get("cost", 0)) < 0:
			_error(where + ": cost must be >= 0")
		var flying: bool = u.get("movement") == "air"
		if flying != (u.get("category") == "aircraft"):
			_error(where + ": aircraft must use movement 'air' (and only aircraft may)")
		if flying and float(u.get("fly_height", 0)) <= 0:
			_error(where + ": aircraft need a fly_height > 0")
		_check_own_building(u, u.get("built_at", ""), where + " built_at")
		for r in u.get("requires", []):
			_check_own_building(u, r, where + " requires")
		_check_weapons(u, where)
		for a in u.get("abilities", []):
			if not a in ABILITIES:
				_error(where + ": unknown ability '%s'" % a)

	for id in buildings:
		var b: Dictionary = buildings[id]
		var where := "building '%s'" % id
		_check_fields(b, BUILDING_FIELDS, where)
		_check_in(b, "role", BUILDING_ROLES, where)
		_check_in(b, "armor", armor_types, where)
		_check_positive(b, ["health", "sight", "build_time"], where)
		var fp: Array = b.get("footprint", [])
		if fp.size() != 2 or fp.any(func(v): return not (v is float or v is int) or v <= 0):
			_error(where + ": footprint must be [width, depth] in metres")
		for r in b.get("requires", []):
			_check_own_building(b, r, where + " requires")
		_check_weapons(b, where)
		if b.get("role") == "defense" and b.get("weapons", []).is_empty():
			_error(where + ": defense buildings need a weapon")
		var free: String = b.get("free_unit", "")
		if free != "" and (not units.has(free) or unit(free)["faction"] != b["faction"]):
			_error(where + ": free_unit '%s' must be one of its faction's units" % free)
		var sw: Dictionary = b.get("superweapon", {})
		if not sw.is_empty():
			for k in ["name", "charge", "radius", "delay", "bombs", "weapon"]:
				if not sw.has(k):
					_error(where + ": superweapon needs '%s'" % k)
			if not weapons.has(sw.get("weapon", "")):
				_error(where + ": superweapon weapon '%s' doesn't exist" % sw.get("weapon", ""))
			if not b.get("unique", false):
				_error(where + ": a superweapon building must be unique")
		elif b.get("role") == "superweapon":
			_error(where + ": superweapon buildings need a superweapon")
		if not b.get("tunnel", false) is bool:
			_error(where + ": tunnel must be true or false")
		if not (b.get("income", 0) is int or b.get("income", 0) is float) or float(b.get("income", 0)) < 0:
			_error(where + ": income must be a number of credits per second >= 0")


func _check_fields(entry: Dictionary, fields: Dictionary, where: String) -> void:
	for k in fields:
		if not entry.has(k):
			_error("%s: missing field '%s'" % [where, k])
			continue
		var t: int = fields[k]
		var v: Variant = entry[k]
		var ok := typeof(v) == t or (t == TYPE_FLOAT and typeof(v) == TYPE_INT)
		if not ok:
			_error("%s: field '%s' has the wrong type" % [where, k])


func _check_in(entry: Dictionary, key: String, allowed: Array, where: String) -> void:
	if entry.has(key) and not entry[key] in allowed:
		_error("%s: %s '%s' is not one of %s" % [where, key, str(entry[key]), allowed])


func _check_positive(entry: Dictionary, keys: Array, where: String) -> void:
	for k in keys:
		var v: Variant = entry.get(k)
		if (v is float or v is int) and v <= 0:
			_error("%s: %s must be > 0" % [where, k])


func _check_own_building(owner: Dictionary, bid: String, where: String) -> void:
	if not buildings.has(bid):
		_error("%s: unknown building '%s'" % [where, bid])
	elif buildings[bid]["faction"] != owner.get("faction"):
		_error("%s: building '%s' belongs to another faction" % [where, bid])


func _check_weapons(entry: Dictionary, where: String) -> void:
	for wid in entry.get("weapons", []):
		if not weapons.has(wid):
			_error("%s: unknown weapon '%s'" % [where, wid])


## Every building must be reachable from the faction's start buildings through `requires`.
func _check_tech_tree(fid: String, f: Dictionary) -> void:
	var have: Dictionary = {}
	for b in f.get("start_buildings", []):
		have[b] = true
	var own := buildings_of(fid)
	var changed := true
	while changed:
		changed = false
		for b in own:
			if have.has(b["id"]):
				continue
			if b["requires"].all(func(r): return have.has(r)):
				have[b["id"]] = true
				changed = true
	for b in own:
		if not have.has(b["id"]):
			_error("faction '%s': building '%s' can never be built (requirements unreachable)" % [fid, b["id"]])
