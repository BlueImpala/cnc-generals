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


const SAVE_FIELDS := ["name", "faction_id", "color", "team", "is_local", "is_ai", "money", "income_total", "spent_total",
	"units_built", "units_lost", "units_killed", "buildings_built", "buildings_lost", "buildings_destroyed", "defeated"]


func save_state() -> Dictionary:
	var d := {"id": id}
	for f in SAVE_FIELDS:
		d[f] = get(f)
	return d


static func from_state(d: Dictionary) -> Player:
	var p := Player.new(d["id"], d["name"], d["faction_id"], d["team"], d["is_local"])
	for f in SAVE_FIELDS:
		if d.has(f):
			p.set(f, d[f])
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


func earn(amount: int, from_oil := true) -> void:
	money += amount
	if from_oil:
		income_total += amount
	money_changed.emit(self)
