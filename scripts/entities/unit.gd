class_name Unit
extends Entity
## A mobile unit: current order, state, movement and simple animation (turrets, rotors, tilt, death).
##
## Movement is stepped by GameSession.step(): every unit first moves (tick), then the session pushes
## overlapping units apart, then each unit is put back on walkable ground (post_move).
##   Ground units follow navmesh paths. Vehicles turn toward where they go before driving (tracks turn
##   in place, everything slows down in sharp turns); they accelerate and brake.
##   Aircraft fly straight to the target at fly_height above the terrain and ignore obstacles.
## Firing comes in Module 8; this module only aims turrets at an attack target.

signal order_changed(unit: Unit)
signal state_changed(unit: Unit)

enum State { IDLE, MOVING, ATTACKING, GUARDING, DEAD }
const STATE_NAMES := {State.IDLE: "idle", State.MOVING: "moving", State.ATTACKING: "attacking",
	State.GUARDING: "guarding", State.DEAD: "dead"}

const WAYPOINT_REACH := 1.5        # corner waypoints count as reached this close
const ARRIVE_DISTANCE := 0.35      # the final point
const REPATH_INTERVAL := 1.0       # while chasing a moving target
const STUCK_TIME := 1.5            # seconds without getting closer before we repath / give up
const GUARD_LEASH := 3.0           # guards walk back when pushed further than this
const TURRET_TURN_SPEED := 2.6     # rad/s
const DEATH_TIME := 2.0
const OFF_MESH_TOLERANCE := 0.15
const NEAR_GOAL := 6.0

var order: Order = Order.make(Order.Type.NONE)
var state := State.IDLE
var map: GameMap
var session: GameSession
var path := PackedVector3Array()
var path_index := 0
var goal := Vector3.ZERO           # end of the current path
var velocity := Vector3.ZERO       # horizontal, m/s
var current_speed := 0.0
var speed := 5.0
var turn_speed := deg_to_rad(180.0)
var accel := 8.0
var mass := 1.0
var fly_height := 0.0
var aim_target: Entity             # what the turret / body points at (Module 8 picks targets itself)
var turret: Node3D
var turret_yaw := 0.0              # relative to the hull
var rotor: Node3D
var tail_rotor: Node3D

var _turret_rest := Basis.IDENTITY
var _repath_timer := 0.0
var _stuck_timer := 0.0
var _best_dist := INF
var _repaths := 0
var _guard_pos := Vector3.ZERO
var _tilt := Quaternion.IDENTITY
var _death_timer := 0.0
var _settled_pos := Vector3.INF     # where post_move last left us
var _bob_phase := 0.0


func setup(p_def: Dictionary, p_player: Player) -> void:
	super.setup(p_def, p_player)
	speed = float(def.get("speed", 5.0))
	turn_speed = deg_to_rad(float(def.get("turn_speed", 180.0)))
	fly_height = float(def.get("fly_height", 0.0))
	match def.get("category", ""):
		"infantry":
			accel = 18.0
			mass = 1.0
		"aircraft":
			accel = 9.0
			mass = 2.0
		_:
			accel = 7.0
			mass = 6.0 if def.get("armor", "") == "heavy" else 3.5
	_bob_phase = float(get_instance_id() % 1000) * 0.37


func _ready() -> void:
	super._ready()
	if model:
		if def.get("turret", false):
			turret = ModelUtils.part(model, "Turret")
			if turret:
				_turret_rest = turret.transform.basis
		rotor = ModelUtils.part(model, "Rotor")
		tail_rotor = ModelUtils.part(model, "TailRotor")


func is_unit() -> bool:
	return true


func is_flying() -> bool:
	return def.get("movement", "") == "air"


func is_infantry() -> bool:
	return def.get("category", "") == "infantry"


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


## Moving and less than NEAR_GOAL metres from where we are going.
func is_near_goal() -> bool:
	return is_moving() and _flat_distance(goal) < NEAR_GOAL


func state_name() -> String:
	return STATE_NAMES[state]


## True when the turret (or the hull, for units without one) points at `point` within `tolerance` radians.
func is_aimed_at(point: Vector3, tolerance := 0.08) -> bool:
	var want := atan2(point.x - global_position.x, point.z - global_position.z)
	var facing := rotation.y + (turret_yaw if turret else 0.0)
	return absf(angle_difference(facing, want)) <= tolerance


# ------------------------------------------------------------------ orders

func give_order(new_order: Order) -> void:
	if state == State.DEAD:
		return
	order = new_order
	_repaths = 0
	match order.type:
		Order.Type.MOVE, Order.Type.ATTACK_MOVE, Order.Type.HARVEST:
			_move_to(order.target_pos)
		Order.Type.GUARD:
			_guard_pos = order.target_pos
			_move_to(order.target_pos)
		Order.Type.ATTACK, Order.Type.REPAIR:
			_repath_timer = REPATH_INTERVAL
			_chase()
		Order.Type.STOP, Order.Type.NONE:
			_clear_path()
			order = Order.make(Order.Type.NONE)
	aim_target = order.target if order.type == Order.Type.ATTACK else null
	_update_state()
	order_changed.emit(self)


func _move_to(target: Vector3) -> void:
	goal = target
	if is_flying() or map == null:
		path = PackedVector3Array([target])
	else:
		path = map.find_path(global_position, target)
		if path.is_empty():
			path = PackedVector3Array([map.closest_walkable(target)])
	path_index = 0
	# the first point is usually where we stand
	while path_index < path.size() - 1 and _flat_distance(path[path_index]) < WAYPOINT_REACH:
		path_index += 1
	_stuck_timer = 0.0
	_best_dist = INF
	if path.is_empty() or (path_index == path.size() - 1 and _flat_distance(path[path_index]) <= ARRIVE_DISTANCE):
		_finish_path()     # already there


func _clear_path() -> void:
	path = PackedVector3Array()
	path_index = 0


func _finish_path() -> void:
	_clear_path()
	if order.type in [Order.Type.MOVE, Order.Type.ATTACK_MOVE]:
		order = Order.make(Order.Type.NONE)
		order_changed.emit(self)


func _target_valid() -> bool:
	return order.target != null and is_instance_valid(order.target) and order.target.is_alive()


func _in_reach() -> bool:
	var reach := attack_range() if order.type == Order.Type.ATTACK else 2.0
	return _flat_distance(order.target.global_position) - order.target.radius - radius * 0.5 <= reach * 0.9


func _chase() -> void:
	if not _target_valid():
		give_order(Order.make(Order.Type.STOP))
		return
	if _in_reach():
		_clear_path()
	elif not is_moving() or order.target.global_position.distance_to(goal) > 1.5:
		_move_to(order.target.global_position)


# ------------------------------------------------------------------ simulation

## One simulation step: orders, steering and moving. Overlaps and ground snapping happen in post_move().
func tick(delta: float) -> void:
	if state == State.DEAD:
		_tick_death(delta)
		return
	match order.type:
		Order.Type.ATTACK, Order.Type.REPAIR:
			_repath_timer -= delta
			if _repath_timer <= 0.0 or not _target_valid() or (is_moving() and _in_reach()):
				_repath_timer = REPATH_INTERVAL
				_chase()
		Order.Type.GUARD:
			if not is_moving() and _flat_distance(_guard_pos) > GUARD_LEASH:
				_move_to(_guard_pos)
	var desired := _desired_velocity()
	if is_flying():
		_move_air(desired, delta)
	else:
		_move_ground(desired, delta)
		_check_progress(delta)
	_animate(delta)
	_update_state()


## Where we want to go this step, as a horizontal velocity.
func _desired_velocity() -> Vector3:
	while is_moving():
		var last := path_index == path.size() - 1
		var to := _flat(path[path_index] - global_position)
		var d := to.length()
		if last:
			if d <= ARRIVE_DISTANCE:
				_finish_path()
				return Vector3.ZERO
			# brake so we stop on the point instead of overshooting
			var s := minf(speed, sqrt(2.0 * accel * d) + 0.3)
			return to / d * s
		if d <= WAYPOINT_REACH:
			path_index += 1
			_best_dist = INF
			continue
		return to / d * speed
	return Vector3.ZERO


func _move_ground(desired: Vector3, delta: float) -> void:
	var want_speed := desired.length()
	if want_speed > 0.01:
		var want_yaw := atan2(desired.x, desired.z)
		rotation.y = rotate_toward(rotation.y, want_yaw, turn_speed * delta)
		# drive only roughly the way we face: tracks turn on the spot, everything slows in sharp turns
		var diff := absf(angle_difference(rotation.y, want_yaw))
		want_speed *= clampf(cos(diff), 0.0, 1.0)
	elif aim_target and is_instance_valid(aim_target) and turret == null:
		_face(aim_target.global_position, delta)
	current_speed = move_toward(current_speed, want_speed, accel * (1.0 if want_speed > current_speed else 2.5) * delta)
	velocity = Vector3(sin(rotation.y), 0, cos(rotation.y)) * current_speed
	global_position += velocity * delta


func _move_air(desired: Vector3, delta: float) -> void:
	velocity = velocity.move_toward(desired, accel * delta)
	global_position += velocity * delta
	var yaw_before := rotation.y
	if velocity.length() > 1.0:
		_face(global_position + velocity, delta)
	elif aim_target and is_instance_valid(aim_target):
		_face(aim_target.global_position, delta)
	current_speed = velocity.length()
	# roll into turns, nose down when flying fast
	var yaw_rate := angle_difference(yaw_before, rotation.y) / maxf(delta, 0.001)
	var pitch := clampf(current_speed / speed, 0.0, 1.0) * 0.18
	var roll := clampf(-yaw_rate * 0.12, -0.35, 0.35)
	_tilt = _tilt.slerp(Quaternion.from_euler(Vector3(pitch, 0, roll)), 1.0 - exp(-4.0 * delta))


## Repath when we stop getting closer; give up when close enough (crowded destination) or after retries.
func _check_progress(delta: float) -> void:
	if not is_moving():
		_stuck_timer = 0.0
		return
	var d := _flat_distance(path[path_index])
	if d < _best_dist - 0.2:
		_best_dist = d
		_stuck_timer = 0.0
		return
	_stuck_timer += delta
	if _stuck_timer < STUCK_TIME:
		return
	_stuck_timer = 0.0
	if _flat_distance(goal) < maxf(4.0, radius * 3.0) or _repaths >= 3:
		_finish_path()
	else:
		_repaths += 1
		_move_to(goal)


## After the session has pushed units apart: keep ground units on walkable ground and follow the terrain.
func post_move(delta: float) -> void:
	if state == State.DEAD:
		return
	if is_flying():
		if map:
			var b := map.get_bounds()
			global_position.x = clampf(global_position.x, b.position.x, b.end.x)
			global_position.z = clampf(global_position.z, b.position.y, b.end.y)
			var ahead := global_position + velocity * 1.0
			var ground := maxf(map.height_at(global_position.x, global_position.z), map.height_at(ahead.x, ahead.z))
			global_position.y = lerpf(global_position.y, ground + fly_height, 1.0 - exp(-3.0 * delta))
		if model:
			model.transform = Transform3D(Basis(_tilt), Vector3(0, sin(Time.get_ticks_msec() / 1000.0 * 1.6 + _bob_phase) * 0.15, 0))
		return
	if map:
		# Only correct units that were really pushed off walkable ground (the navmesh floats a little
		# above the terrain, so we look for it along a vertical line instead of the nearest 3D point).
		var p := global_position
		# skip the navmesh query when we didn't move or get pushed this step
		if Vector2(p.x - _settled_pos.x, p.z - _settled_pos.z).length_squared() > 1e-6:
			if not map.is_walkable(p.x, p.z):
				var cw := map.walkable_below(p)
				if Vector2(cw.x - p.x, cw.z - p.z).length() > OFF_MESH_TOLERANCE:
					p.x = cw.x
					p.z = cw.z
			global_position = Vector3(p.x, map.height_at(p.x, p.z), p.z)
			_settled_pos = global_position
		if model and not is_infantry():
			# vehicles lean with the slope (smoothed); the root stays upright for the ring and picking
			var n := map.terrain.normal_at(p.x, p.z).rotated(Vector3.UP, -rotation.y)
			_tilt = _tilt.slerp(Quaternion(Vector3.UP, n.normalized()), 1.0 - exp(-8.0 * delta))
			model.basis = Basis(_tilt)


## Put the unit on the ground (or at flying height) right away. Used when spawning.
func snap_to_ground() -> void:
	if map:
		global_position.y = map.height_at(global_position.x, global_position.z) + fly_height


func _animate(delta: float) -> void:
	if turret:
		var want := 0.0
		if aim_target and is_instance_valid(aim_target) and aim_target.is_alive():
			var to := aim_target.global_position - global_position
			want = angle_difference(rotation.y, atan2(to.x, to.z))
		turret_yaw = rotate_toward(turret_yaw, want, TURRET_TURN_SPEED * delta)
		turret.transform.basis = Basis(Vector3.UP, turret_yaw) * _turret_rest
	if rotor:
		rotor.rotate_object_local(Vector3.UP, 28.0 * delta)
	if tail_rotor:
		tail_rotor.rotate_object_local(Vector3.UP, 40.0 * delta)


func _update_state() -> void:
	var s := State.IDLE
	if health <= 0.0:
		s = State.DEAD
	elif order.type == Order.Type.ATTACK and _target_valid() and _in_reach():
		s = State.ATTACKING
	elif is_moving():
		s = State.MOVING
	elif order.type == Order.Type.GUARD:
		s = State.GUARDING
	if s != state:
		state = s
		state_changed.emit(self)


# ------------------------------------------------------------------ death

func die() -> void:
	if state == State.DEAD:
		return
	health = 0.0
	_clear_path()
	order = Order.make(Order.Type.NONE)
	aim_target = null
	velocity = Vector3.ZERO
	set_selected(false)
	set_hovered(false)
	_ring.visible = false
	_bar.visible = false
	state = State.DEAD
	_death_timer = 0.0
	died.emit(self)
	state_changed.emit(self)


func _refresh_markers() -> void:
	if state == State.DEAD:
		return
	super._refresh_markers()


## Wrecks: infantry fall over, vehicles tip and sink, aircraft drop out of the sky. Then the node is freed.
func _tick_death(delta: float) -> void:
	_death_timer += delta
	if model == null:
		queue_free()
		return
	if is_flying():
		var ground := map.height_at(global_position.x, global_position.z) if map else 0.0
		if global_position.y > ground + 0.2:
			global_position.y = maxf(global_position.y - (4.0 + _death_timer * 10.0) * delta, ground)
			rotation.y += 3.0 * delta
			_death_timer = minf(_death_timer, DEATH_TIME * 0.5)
	elif is_infantry():
		model.rotation.x = lerpf(model.rotation.x, -PI * 0.5, 1.0 - exp(-8.0 * delta))
	else:
		model.rotation.z = lerpf(model.rotation.z, 0.25, 1.0 - exp(-3.0 * delta))
	if _death_timer > DEATH_TIME * 0.5:
		model.position.y -= delta * maxf(height, 1.0) * 0.6
	if _death_timer >= DEATH_TIME:
		queue_free()


# ------------------------------------------------------------------ helpers

func _face(point: Vector3, delta: float) -> void:
	var to := point - global_position
	if Vector2(to.x, to.z).length() < 0.01:
		return
	rotation.y = rotate_toward(rotation.y, atan2(to.x, to.z), turn_speed * delta)


func _flat_distance(p: Vector3) -> float:
	return Vector2(p.x - global_position.x, p.z - global_position.z).length()


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z)
