class_name Unit
extends Entity
## A mobile unit. Holds the current order and (for now) a simple path-following mover.
## Module 7 replaces the mover with full movement (avoidance, turrets, states); Module 8 adds firing.

signal order_changed(unit: Unit)

const ARRIVE_DISTANCE := 0.6
const REPATH_INTERVAL := 1.0

var order: Order = Order.make(Order.Type.NONE)
var map: GameMap
var path := PackedVector3Array()
var path_index := 0
var speed := 5.0
var turn_speed := deg_to_rad(180.0)
var fly_height := 0.0
var _repath_timer := 0.0


func setup(p_def: Dictionary, p_player: Player) -> void:
	super.setup(p_def, p_player)
	speed = float(def.get("speed", 5.0))
	turn_speed = deg_to_rad(float(def.get("turn_speed", 180.0)))
	fly_height = float(def.get("fly_height", 0.0))


func is_unit() -> bool:
	return true


func is_flying() -> bool:
	return def.get("movement", "") == "air"


func has_ability(ability: String) -> bool:
	return ability in def.get("abilities", [])


func can_attack() -> bool:
	return not def.get("weapons", []).is_empty()


## Longest range of the unit's weapons (0 if unarmed).
func attack_range() -> float:
	var r := 0.0
	for w in def.get("weapons", []):
		r = maxf(r, float(GameData.weapon(w).get("range", 0.0)))
	return r


func is_moving() -> bool:
	return path_index < path.size()


func give_order(new_order: Order) -> void:
	order = new_order
	_repath_timer = 0.0
	match order.type:
		Order.Type.MOVE, Order.Type.ATTACK_MOVE, Order.Type.HARVEST, Order.Type.GUARD:
			_move_to(order.target_pos)
		Order.Type.ATTACK, Order.Type.REPAIR:
			_chase()
		Order.Type.STOP, Order.Type.NONE:
			path = PackedVector3Array()
			path_index = 0
			order = Order.make(Order.Type.NONE)
	order_changed.emit(self)


func _move_to(target: Vector3) -> void:
	if is_flying() or map == null:
		path = PackedVector3Array([target])
	else:
		path = map.find_path(global_position, target)
	path_index = 0
	# the first point is usually where we stand
	while path_index < path.size() and _flat_distance(path[path_index]) < ARRIVE_DISTANCE:
		path_index += 1


func _chase() -> void:
	if order.target == null or not is_instance_valid(order.target) or not order.target.is_alive():
		give_order(Order.make(Order.Type.STOP))
		return
	var reach := attack_range() if order.type == Order.Type.ATTACK else 2.0
	var dist := _flat_distance(order.target.global_position) - order.target.radius
	if dist > reach * 0.9:
		_move_to(order.target.global_position)
	else:
		path = PackedVector3Array()
		path_index = 0
		_face(order.target.global_position, 1.0)


func _physics_process(delta: float) -> void:
	if order.type in [Order.Type.ATTACK, Order.Type.REPAIR]:
		_repath_timer -= delta
		if _repath_timer <= 0.0:
			_repath_timer = REPATH_INTERVAL
			_chase()
	if not is_moving():
		if order.type in [Order.Type.MOVE, Order.Type.ATTACK_MOVE]:
			order = Order.make(Order.Type.NONE)
			order_changed.emit(self)
		_snap_height()
		return
	var target := path[path_index]
	var to := Vector3(target.x - global_position.x, 0, target.z - global_position.z)
	var dist := to.length()
	var step := speed * delta
	if dist <= maxf(step, ARRIVE_DISTANCE):
		global_position.x = target.x
		global_position.z = target.z
		path_index += 1
	else:
		var dir := to / dist
		_face(global_position + dir, delta)
		global_position += dir * step
	_snap_height()


func _face(point: Vector3, delta: float) -> void:
	var to := point - global_position
	if Vector2(to.x, to.z).length() < 0.01:
		return
	var want := atan2(to.x, to.z)
	rotation.y = rotate_toward(rotation.y, want, turn_speed * delta)


func _snap_height() -> void:
	if map:
		global_position.y = map.height_at(global_position.x, global_position.z) + fly_height


func _flat_distance(p: Vector3) -> float:
	return Vector2(p.x - global_position.x, p.z - global_position.z).length()
