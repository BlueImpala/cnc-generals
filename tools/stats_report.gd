extends SceneTree
## Writes docs/STATS.md from the data files: units, buildings, weapons, damage chart and 1v1 matchups.
## Run: tools/stats_report.sh   (re-run after changing anything in data/)

const OUT := "res://docs/STATS.md"

var db: GameDB
var lines: PackedStringArray = []


func _init() -> void:
	db = GameDB.new()
	if not db.load_from(GameDB.DEFAULT_DIR):
		printerr("data has errors, not writing report:\n  " + "\n  ".join(db.errors))
		db.free()
		quit(1)
		return
	_write_report()
	var f := FileAccess.open(OUT, FileAccess.WRITE)
	f.store_string("\n".join(lines) + "\n")
	f.close()
	print("wrote ", ProjectSettings.globalize_path(OUT))
	db.free()
	quit(0)


func _row(cells: Array) -> void:
	lines.append("| " + " | ".join(cells.map(func(c): return str(c))) + " |")


func _header(cells: Array) -> void:
	_row(cells)
	_row(cells.map(func(_c): return "---"))


func _n(v: float) -> String:
	if is_equal_approx(v, roundf(v)):
		return str(int(roundf(v)))
	return String.num(v, 2) if absf(v) < 1.0 else String.num(v, 1)


func _write_report() -> void:
	lines.append("# Iron Front — Unit & Building Stats")
	lines.append("")
	lines.append("_Generated from `data/` by `tools/stats_report.sh`. Do not edit by hand._")
	lines.append("")
	lines.append("Starting money **%s**, oil per field **%s**, truck carries **%s** per trip. Low power slows production to **%d%%**." % [
		_n(db.rule("economy.starting_money")), _n(db.rule("economy.oil_field_amount")),
		_n(db.rule("economy.truck_capacity")), int(db.rule("power.low_power_production_factor") * 100)])
	lines.append("")

	lines.append("## Damage chart (% of weapon damage dealt to each armor type)")
	lines.append("")
	var armors: Array = db.rules["armor_types"]
	_header(["Weapon type"] + armors.map(func(a): return a.capitalize()))
	for wt in db.rules["weapon_types"]:
		_row([wt.capitalize()] + armors.map(func(a): return "%d%%" % int(db.multiplier(wt, a) * 100)))
	lines.append("")

	for fid in db.faction_ids():
		var f := db.faction(fid)
		lines.append("## %s" % f["name"])
		lines.append("")
		lines.append(f.get("description", ""))
		lines.append("")
		lines.append("### Units")
		lines.append("")
		_header(["Unit", "Cost", "Build s", "Health", "Armor", "Speed", "Sight", "Built at", "Weapon", "DPS vs Inf / Light / Heavy / Bldg / Air"])
		for u in db.units_of(fid):
			var wnames := ", ".join(u["weapons"].map(func(w): return db.weapon(w)["name"]))
			var dps := armors.map(func(a): return _n(u["weapons"].reduce(func(acc, w):
				var target := {"movement": "air" if a == "air" else "ground"}
				return acc + (db.weapon_dps(w, a) if db.can_target(w, target) else 0.0), 0.0)))
			_row([u["name"], _n(u["cost"]), _n(u["build_time"]), _n(u["health"]), u["armor"], _n(u["speed"]),
				_n(u["sight"]), db.building(u["built_at"])["name"], wnames if wnames != "" else "—",
				" / ".join(dps) if wnames != "" else "—"])
		lines.append("")
		lines.append("### Buildings")
		lines.append("")
		_header(["Building", "Cost", "Build s", "Health", "Power", "Size (m)", "Requires", "Produces"])
		for b in db.buildings_of(fid):
			var req := ", ".join(b["requires"].map(func(r): return db.building(r)["name"]))
			var prod := ", ".join(db.units_built_at(b["id"]).map(func(u): return u["name"]))
			if b["weapons"].size() > 0:
				prod = "defense: " + ", ".join(b["weapons"].map(func(w): return db.weapon(w)["name"]))
			_row([b["name"], _n(b["cost"]), _n(b["build_time"]), _n(b["health"]),
				("+" if b["power"] > 0 else "") + _n(b["power"]), "%s × %s" % [_n(b["footprint"][0]), _n(b["footprint"][1])],
				req if req != "" else "—", prod if prod != "" else "—"])
		lines.append("")

	lines.append("## Weapons")
	lines.append("")
	_header(["Weapon", "Type", "Damage", "Burst", "Reload s", "Range", "Min range", "Splash", "Hits"])
	var wids := db.weapons.keys()
	wids.sort()
	for wid in wids:
		var w := db.weapon(wid)
		_row([w["name"], w["type"], _n(w["damage"]), _n(w["burst"]), _n(w["reload"]), _n(w["range"]),
			_n(w["min_range"]) if w["min_range"] > 0 else "—", _n(w["splash"]) if w["splash"] > 0 else "—",
			" + ".join(w["targets"])])
	lines.append("")

	lines.append("## 1v1 matchups: seconds for the row unit to destroy the column unit")
	lines.append("")
	lines.append("Lower is better for the row unit. `—` = can't damage it. Ignores range, movement and splash.")
	lines.append("")
	var fids := db.faction_ids()
	for i in fids.size():
		var a_units := db.units_of(fids[i]).filter(func(u): return u["weapons"].size() > 0)
		var b_units := db.units_of(fids[(i + 1) % fids.size()]).filter(func(u): return u["weapons"].size() > 0)
		lines.append("**%s attacking %s**" % [db.faction(fids[i])["name"], db.faction(fids[(i + 1) % fids.size()])["name"]])
		lines.append("")
		_header([""] + b_units.map(func(u): return u["name"]))
		for a in a_units:
			_row(["**%s**" % a["name"]] + b_units.map(func(b):
				var t := db.time_to_kill(a["id"], b["id"])
				return "—" if t == INF else _n(t)))
		lines.append("")
