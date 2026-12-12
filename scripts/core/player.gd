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


func _init(p_id: int, p_name: String, p_faction: String, p_team: int, p_local := false) -> void:
	id = p_id
	name = p_name
	faction_id = p_faction
	team = p_team
	is_local = p_local
	is_ai = not p_local
	color = GameData.color_of(p_faction)


func is_enemy_of(other: Player) -> bool:
	return other != null and other.team != team
