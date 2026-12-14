extends TestCase
## Module 2: data loading, validation, combat math, and data-driven changes.

const ALLIANCE_UNITS := ["al_builder", "al_oil_truck", "al_marine", "al_missile_trooper", "al_hunter_tank",
	"al_rocket_artillery", "al_attack_helicopter"]
const FEDERATION_UNITS := ["fd_builder", "fd_oil_truck", "fd_conscript", "fd_flame_trooper", "fd_heavy_tank",
	"fd_siege_tank", "fd_flak_truck"]
const ALLIANCE_BUILDINGS := ["al_hq", "al_power_plant", "al_barracks", "al_refinery", "al_war_factory",
	"al_helipad", "al_missile_turret"]
const FEDERATION_BUILDINGS := ["fd_hq", "fd_power_plant", "fd_barracks", "fd_refinery", "fd_war_factory", "fd_bunker"]

const TMP_DIR := "user://test_data"


func _fresh_db(dir: String = GameDB.DEFAULT_DIR, quiet := false) -> GameDB:
	var db := GameDB.new()
	db.report_errors = not quiet
	db.load_from(dir)
	return db


func test_real_data_is_valid() -> void:
	var db := _fresh_db()
	check(db.errors.is_empty(), "data has no errors: %s" % [db.errors])
	check_eq(db.faction_ids(), ["alliance", "federation", "rebels"], "factions")
	for id in ALLIANCE_UNITS + FEDERATION_UNITS:
		check(db.units.has(id), "unit exists: " + id)
	for id in ALLIANCE_BUILDINGS + FEDERATION_BUILDINGS:
		check(db.buildings.has(id), "building exists: " + id)
	db.free()


func test_autoload_is_available() -> void:
	var gd := tree.root.get_node_or_null("GameData") as GameDB
	check(gd != null, "GameData autoload exists")
	if gd:
		check(gd.units.size() > 0 and gd.errors.is_empty(), "GameData autoload loaded the data")


func test_defaults_and_lookups() -> void:
	var db := _fresh_db()
	var marine := db.unit("al_marine")
	check_eq(marine["faction"], "alliance", "faction filled in")
	check_eq(marine["model"], "res://models/alliance/marine.glb", "default model path")
	check_eq(marine["abilities"], [], "default abilities")
	check_eq(db.weapon("al_rifle")["burst"], 1, "default burst")
	check_eq(db.rule("economy.starting_money"), 5000.0, "dotted rule lookup")
	check_eq(db.rule("economy.nope", 7), 7, "missing rule returns default")
	var barracks_units := db.units_built_at("al_barracks").map(func(u): return u["id"])
	check_eq(barracks_units, ["al_marine", "al_missile_trooper"], "units built at barracks")
	check(db.color_of("alliance").b > db.color_of("alliance").r, "alliance color is blue")
	db.free()


func test_damage_chart_math() -> void:
	var db := _fresh_db()
	check(is_equal_approx(db.multiplier("bullet", "heavy"), 0.15), "bullet vs heavy = 15%")
	check(is_equal_approx(db.damage_against("al_rifle", "heavy"), float(db.weapon("al_rifle")["damage"]) * 0.15), "rifle damage vs heavy armor")
	check(is_equal_approx(db.damage_against("fd_flamethrower", "infantry"), float(db.weapon("fd_flamethrower")["damage"]) * db.multiplier("fire", "infantry")) and db.multiplier("fire", "infantry") > 1.0, "fire bonus vs infantry")
	# rocket barrage: 6 rockets x 30 dmg every 7 s vs light armor
	check(is_equal_approx(db.weapon_dps("al_rocket_barrage", "light"), 30.0 * 6.0 / 7.0), "burst counted in dps")
	db.free()


func test_targeting_air_and_ground() -> void:
	var db := _fresh_db()
	var heli := db.unit("al_attack_helicopter")
	check(not db.can_target("al_rifle", heli), "rifles can't hit aircraft")
	check(db.can_target("fd_flak_cannon", heli), "flak hits aircraft")
	check(db.can_target("al_missile_launcher", heli), "missile trooper hits aircraft")
	check_eq(db.time_to_kill("fd_conscript", "al_attack_helicopter"), INF, "conscript can't kill a helicopter")
	db.free()


func test_matchups_follow_the_design() -> void:
	# Rock-paper-scissors intentions from the concept, checked on the numbers (1 vs 1).
	var db := _fresh_db()
	var ttk := func(a, b): return db.time_to_kill(a, b)
	check(ttk.call("fd_flame_trooper", "al_marine") < ttk.call("al_marine", "fd_flame_trooper"), "flame trooper beats marine")
	check(ttk.call("al_missile_trooper", "fd_heavy_tank") < ttk.call("al_marine", "fd_heavy_tank") / 3.0, "missiles are the anti-tank infantry")
	check(ttk.call("fd_flak_truck", "al_attack_helicopter") < ttk.call("al_attack_helicopter", "fd_flak_truck"), "flak beats helicopter")
	check(ttk.call("al_attack_helicopter", "fd_heavy_tank") < ttk.call("fd_heavy_tank", "al_attack_helicopter"), "helicopter beats tank (tank can't shoot up)")
	check(ttk.call("fd_heavy_tank", "al_hunter_tank") < ttk.call("al_hunter_tank", "fd_heavy_tank"), "heavy tank wins 1v1 vs hunter tank")
	check(db.unit("al_hunter_tank")["speed"] > db.unit("fd_heavy_tank")["speed"], "hunter tank is faster")
	check(db.weapon("al_rocket_barrage")["range"] > db.weapon("al_tank_cannon")["range"] * 2, "artillery outranges tanks")
	db.free()


func test_changing_data_changes_the_game() -> void:
	_copy_dir(GameDB.DEFAULT_DIR, TMP_DIR)
	var path := TMP_DIR.path_join("factions/alliance.json")
	var text := FileAccess.get_file_as_string(path)
	text = text.replace('"health": %d, "speed": 4.5' % int(GameData.unit("al_marine")["health"]), '"health": 500, "speed": 4.5')   # marine health
	_write(path, text)
	var rules_path := TMP_DIR.path_join("rules.json")
	_write(rules_path, FileAccess.get_file_as_string(rules_path).replace(
		'"bullet":    { "infantry": 100', '"bullet":    { "infantry": 200'))
	var db := _fresh_db(TMP_DIR)
	check(db.errors.is_empty(), "edited data still valid: %s" % [db.errors])
	check_eq(db.unit("al_marine")["health"], 500.0, "marine health comes from the file")
	check(is_equal_approx(db.damage_against("fd_rifle", "infantry"), float(db.weapon("fd_rifle")["damage"]) * 2.0),
		"damage chart edit applies")
	var base := _fresh_db()
	check(db.time_to_kill("fd_conscript", "al_marine") != base.time_to_kill("fd_conscript", "al_marine"), "matchup changed")
	db.free()
	base.free()


func test_validation_catches_mistakes() -> void:
	_copy_dir(GameDB.DEFAULT_DIR, TMP_DIR)
	var path := TMP_DIR.path_join("factions/federation.json")
	var text := FileAccess.get_file_as_string(path)
	text = text.replace('"weapons": ["fd_tank_cannon"]', '"weapons": ["fd_laser"]')
	text = text.replace('"armor": "infantry", "health": 100', '"armor": "paper", "health": 100')
	text = text.replace('"requires": ["fd_barracks"],                "weapons": ["fd_bunker_mg"',
		'"requires": ["fd_nowhere"],                "weapons": ["fd_bunker_mg"')
	_write(path, text)
	var db := _fresh_db(TMP_DIR, true)
	var all := "\n".join(db.errors)
	check(all.contains("unknown weapon 'fd_laser'"), "catches unknown weapon")
	check(all.contains("armor 'paper'"), "catches unknown armor type")
	check(all.contains("unknown building 'fd_nowhere'"), "catches unknown requirement")
	check(all.contains("'fd_bunker' can never be built"), "catches unreachable tech")
	db.free()

	_write(TMP_DIR.path_join("weapons.json"), "{ broken json ")
	db = _fresh_db(TMP_DIR, true)
	check("\n".join(db.errors).contains("JSON error on line"), "reports JSON syntax errors with a line number")
	db.free()


# ------------------------------------------------------------------ helpers

func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _copy_dir(from: String, to: String) -> void:
	DirAccess.make_dir_recursive_absolute(to)
	for file in DirAccess.get_files_at(from):
		_write(to.path_join(file), FileAccess.get_file_as_string(from.path_join(file)))
	for sub in DirAccess.get_directories_at(from):
		_copy_dir(from.path_join(sub), to.path_join(sub))
