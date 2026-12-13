class_name Player
extends RefCounted
## One side in a game: who owns units and buildings, their faction and color.

var id := 0
var name := ""
var faction_id := ""
var color := Color.WHITE
var team := 0            # players on the same team are allies
var is_local := false    # the human at this computer
var is_ai := false
var money := 0
var income_total := 0      # all money ever earned from oil (for end-of-game stats)
var spent_total := 0
# end-of-game stats
var units_built := 0
var units_lost := 0
var units_killed := 0
var buildings_built := 0
var buildings_lost := 0
var buildings_destroyed := 0
var defeated := false
# commander powers (Module 26)
var command_points := 0
var cp_time := 0.0          # seconds towards the next free point
var cp_value := 0.0         # enemy value destroyed towards the next point
var power_ready := {}       # power id -> sim_time it can be used again
var powers_used := 0
var tunnel: Array = []          # Module 27: units inside the tunnel network: [unit id, health fraction, xp, rank]

signal money_changed(player: Player)


func _init(p_id: int, p_name: String, p_faction: String, p_team: int, p_local := false) -> void:
	id = p_id
	name = p_name
	faction_id = p_faction
	team = p_team
	is_local = p_local
	is_ai = not p_local
	color = GameData.color_of(p_faction)
	money = int(GameData.rule("economy.starting_money", 5000))
	command_points = int(GameData.rule("commander.start_points", 0))


const SAVE_FIELDS := ["name", "faction_id", "color", "team", "is_local", "is_ai", "money", "income_total", "spent_total",
	"units_built", "units_lost", "units_killed", "buildings_built", "buildings_lost", "buildings_destroyed", "defeated",
	"command_points", "cp_time", "cp_value", "power_ready", "powers_used", "tunnel"]


func save_state() -> Dictionary:
	var d := {"id": id}
	for f in SAVE_FIELDS:
		var v: Variant = get(f)
		d[f] = v.duplicate(true) if (v is Dictionary or v is Array) else v     # a copy, so changes later can be told apart
	return d


static func from_state(d: Dictionary) -> Player:
	var p := Player.new(d["id"], d["name"], d["faction_id"], d["team"], d["is_local"])
	for f in SAVE_FIELDS:
		if d.has(f):
			p.set(f, d[f].duplicate(true) if (d[f] is Dictionary or d[f] is Array) else d[f])
	return p


func is_enemy_of(other: Player) -> bool:
	return other != null and other.team != team


func can_afford(amount: int) -> bool:
	return money >= amount


## Take money if there is enough. Returns false (and takes nothing) otherwise.
func spend(amount: int) -> bool:
	if amount > money:
		return false
	money -= amount
	spent_total += amount
	money_changed.emit(self)
	return true


## Seconds until a commander power can be used again (0 = ready).
func power_cooldown(power_id: String, now: float) -> float:
	return maxf(float(power_ready.get(power_id, 0.0)) - now, 0.0)


func earn(amount: int, from_oil := true) -> void:
	money += amount
	if from_oil:
		income_total += amount
	money_changed.emit(self)
