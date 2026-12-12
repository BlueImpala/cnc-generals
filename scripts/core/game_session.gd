class_name GameSession
extends Node3D
## One match: the map, the players, and every entity on the battlefield.

signal entity_added(entity: Entity)
signal entity_removed(entity: Entity)

var map: GameMap
var players: Array[Player] = []
var local_player: Player
var entities: Array[Entity] = []


func setup(p_map: GameMap, p_players: Array[Player]) -> void:
	map = p_map
	players = p_players
	for p in players:
		if p.is_local:
			local_player = p


func spawn_unit(unit_id: String, owner: Player, pos: Vector3, yaw := 0.0) -> Unit:
	var d := GameData.unit(unit_id)
	if d.is_empty():
		push_error("GameSession: unknown unit '%s'" % unit_id)
		return null
	var u := Unit.new()
	u.setup(d, owner)
	u.map = map
	add_child(u)
	var ground := map.closest_walkable(pos) if (map and not u.is_flying()) else pos
	u.global_position = Vector3(ground.x, 0, ground.z)
	u.rotation.y = yaw
	u._snap_height()
	_register(u)
	return u


func _register(e: Entity) -> void:
	entities.append(e)
	e.tree_exiting.connect(_on_entity_exiting.bind(e))
	entity_added.emit(e)


func _on_entity_exiting(e: Entity) -> void:
	entities.erase(e)
	entity_removed.emit(e)


func units_of(p: Player) -> Array[Unit]:
	var out: Array[Unit] = []
	for e in entities:
		if e is Unit and e.player == p and e.is_alive():
			out.append(e)
	return out


## Spread a group of units around a target point so they don't all stop on the same spot.
## Rows face the direction of travel; every slot is moved onto walkable ground.
func formation_points(units: Array, target: Vector3) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var n := units.size()
	if n == 0:
		return out
	var center := Vector3.ZERO
	var max_r := 0.5
	for u in units:
		center += u.global_position
		max_r = maxf(max_r, u.radius)
	center /= n
	var forward := Vector3(target.x - center.x, 0, target.z - center.z)
	forward = forward.normalized() if forward.length() > 0.5 else Vector3.FORWARD
	var right := forward.cross(Vector3.UP).normalized()
	var spacing := maxf(max_r * 2.4, 2.2)
	var cols := int(ceil(sqrt(n)))
	var rows := int(ceil(float(n) / cols))
	var slots: Array[Vector3] = []
	for r in rows:
		for c in cols:
			if slots.size() >= n:
				break
			var in_row := mini(cols, n - r * cols)
			var x := (c - (in_row - 1) / 2.0) * spacing
			var z := (r - (rows - 1) / 2.0) * spacing
			slots.append(target + right * x - forward * z)
	# assign: units sorted left-to-right / front-to-back get the matching slots (avoids crossing paths)
	var order := range(n)
	order.sort_custom(func(a, b):
		var pa: Vector3 = units[a].global_position - center
		var pb: Vector3 = units[b].global_position - center
		var ka := roundf(pa.dot(-forward) / spacing) * 1000.0 + pa.dot(right)
		var kb := roundf(pb.dot(-forward) / spacing) * 1000.0 + pb.dot(right)
		return ka < kb)
	var slot_order := range(n)
	slot_order.sort_custom(func(a, b):
		var sa := slots[a] - target
		var sb := slots[b] - target
		var ka := roundf(sa.dot(-forward) / spacing) * 1000.0 + sa.dot(right)
		var kb := roundf(sb.dot(-forward) / spacing) * 1000.0 + sb.dot(right)
		return ka < kb)
	out.resize(n)
	for i in n:
		var slot := slots[slot_order[i]]
		var u: Unit = units[order[i]]
		out[order[i]] = slot if (u.is_flying() or map == null) else map.closest_walkable(slot)
	return out
