class_name Unit
extends Entity
## A mobile unit: current order, state, movement and simple animation (turrets, rotors, tilt, death).
##
## Movement is stepped by GameSession.step(): every unit first moves (tick), then the session pushes
## overlapping units apart, then each unit is put back on walkable ground (post_move).
##   Ground units follow navmesh paths. Vehicles turn toward where they go before driving (tracks turn
##   in place, everything slows down in sharp turns); they accelerate and brake.
##   Aircraft fly straight to the target at fly_height above the terrain and ignore obstacles.
##
## Combat: each unit has Weapons. It picks a target depending on its order (see _update_target):
##   ATTACK: the ordered target, chased anywhere.  ATTACK_MOVE / GUARD: the nearest enemy within sight.
##   Idle: enemies within weapon range, and it fights back (within a leash) when shot from further away.
##   MOVE: turreted units shoot at enemies in range on the way without stopping.
## It moves into range (or out of a minimum range), aims (turret or hull) and fires when reloaded.

signal order_changed(unit: Unit)
signal state_changed(unit: Unit)
signal promoted(unit: Unit)

enum State { IDLE, MOVING, ATTACKING, GUARDING, DEAD }
const STATE_NAMES := {State.IDLE: "idle", State.MOVING: "moving", State.ATTACKING: "attacking",
	State.GUARDING: "guarding", State.DEAD: "dead"}

const WAYPOINT_REACH := 1.5        # corner waypoints count as reached this close
const ARRIVE_DISTANCE := 0.35      # the final point
const REPATH_INTERVAL := 1.0       # while chasing a moving target
const STUCK_TIME := 1.5            # seconds without getting closer before we repath / give up
const GUARD_LEASH := 3.0           # guards walk back when pushed further than this
const TURRET_TURN_SPEED := 2.6     # rad/s
const SCAN_INTERVAL := 0.4         # seconds between target searches
const RETALIATE_LEASH := 1.5       # idle units chase an attacker up to sight x this from where they stood
const OFF_MESH_TOLERANCE := 0.15
const NEAR_GOAL := 6.0
const WORK_REACH := 2.5            # builders work on a building from this far from its edge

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
var weapons: Array[Weapon] = []
var harvester: Harvester           # oil trucks only
var target: Entity                 # current combat target (ordered or picked automatically)
var sight := 20.0
var muzzle: Node3D
var half_length := 0.0             # vehicles: half the length of the straight part of their capsule shape
var turret: Node3D
var turret_yaw := 0.0              # relative to the hull
var rotor: Node3D
var tail_rotor: Node3D
var animator: InfantryAnimator     # soldiers: plays the rig's clips (Module 17); presentation only
var parts: PartAnimator            # wheels, treads (Module 18); presentation only
var motion: VehicleMotion          # ground vehicles: suspension, recoil, exhaust, dust, damage look (Module 18)
var _turret_origin := Vector3.ZERO
var _muzzle_rel := Transform3D.IDENTITY   # muzzle relative to the turret (or the model), from the rest pose

const UNIT_SAVE_FIELDS := ["state", "path", "path_index", "goal", "velocity", "current_speed", "target", "turret_yaw",
	"_repath_timer", "_stuck_timer", "_best_dist", "_repaths", "_guard_pos", "_tilt", "_death_timer", "_settled_pos",
	"_bob_phase", "_scan_timer", "_anchor", "_slot", "_has_slot", "_retaliating", "_chasing", "_crashed", "_mark_pos", "_repair_money", "xp", "rank"]

const UNIT_NET_FIELDS := ["state", "target", "turret_yaw", "velocity", "current_speed", "rank"]
const MAX_RANK := 3

## Veterancy (Module 26): xp from destroying enemies (their cost); ranks 1-3 hit harder, reload faster, take less
## damage and (from Elite) heal. Numbers in rules.json "veterancy".
var xp := 0.0
var rank := 0
var _badge: MeshInstance3D
static var _badge_meshes := {}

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
var _scan_timer := 0.0
var _anchor := Vector3.ZERO         # where an idle unit stands; it returns here after fighting back
var _slot := Vector3.ZERO           # where the last move order sent us; idle units shoved far off it drive back
var _has_slot := false
var _retaliating := false
var _chasing := false
var _crashed := false
var _mark_pos := Vector3.INF        # where the last track mark ended (vehicles)
var _repair_money := 0.0            # repair cost owed but not yet paid (paid in whole credits)


func setup(p_def: Dictionary, p_player: Player) -> void:
	super.setup(p_def, p_player)
	speed = float(def.get("speed", 5.0))
	turn_speed = deg_to_rad(float(def.get("turn_speed", 180.0)))
	fly_height = float(def.get("fly_height", 0.0))
	sight = float(def.get("sight", 20.0))
	weapons.clear()
	for wid in def.get("weapons", []):
		weapons.append(Weapon.new(wid))
	harvester = Harvester.new(self) if "harvest" in def.get("abilities", []) else null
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


func _ready() -> void:
	super._ready()
	if model:
		if def.get("turret", false):
			turret = ModelUtils.part(model, "Turret")
			if turret:
				_turret_rest = turret.transform.basis
		muzzle = ModelUtils.part(model, "Muzzle")
		half_length = _hull_half_length()
		rotor = ModelUtils.part(model, "Rotor")
		tail_rotor = ModelUtils.part(model, "TailRotor")
		if is_infantry():
			animator = InfantryAnimator.for_model(model)
		else:
			parts = PartAnimator.for_model(model)
			if not is_flying():
				motion = VehicleMotion.new(self, parts)
		if turret:
			_turret_origin = turret.position
		if muzzle:
			_muzzle_rel = ModelUtils.relative_transform(turret if turret and turret.is_ancestor_of(muzzle) else model, muzzle)


func assign_id(id: int) -> void:
	super.assign_id(id)
	_bob_phase = float(id % 1000) * 0.37
	_scan_timer = float(id % 13) / 13.0 * SCAN_INTERVAL   # spread target searches over ticks


func save_state(s: GameSession) -> Dictionary:
	var d := super.save_state(s)
	d.merge(SaveCodec.pack(self, UNIT_SAVE_FIELDS, s))
	d["order"] = [order.type, order.target_pos, SaveCodec.encode(order.target, s)]
	d["weapons"] = weapons.map(func(w: Weapon): return w.save_state(s))
	if harvester:
		d["harvester"] = harvester.save_state(s)
	if turret:
		d["turret"] = Transform3D(turret.basis, _turret_origin) if motion else turret.transform   # without recoil
	return d


func load_state(d: Dictionary, s: GameSession) -> void:
	super.load_state(d, s)
	SaveCodec.unpack(self, d, UNIT_SAVE_FIELDS, s)
	var o: Array = d["order"]
	order = Order.make(o[0], o[1], SaveCodec.decode(o[2], s))
	for i in mini(weapons.size(), d["weapons"].size()):
		weapons[i].load_state(d["weapons"][i], s)
	if harvester and d.has("harvester"):
		harvester.load_state(d["harvester"], s)
	if turret and d.has("turret"):
		turret.transform = d["turret"]
	_update_badge()
	if state == State.DEAD:
		_ring.visible = false
		_bar.visible = false
	else:
		_refresh_markers()


func net_state(s: GameSession) -> Dictionary:
	var d := super.net_state(s)
	d.merge(SaveCodec.pack(self, UNIT_NET_FIELDS, s))
	d["order"] = [order.type, order.target_pos, SaveCodec.encode(order.target, s)]
	if harvester:
		d["harvest"] = [harvester.step, harvester.cargo, harvester.trips]
	return d


func apply_net_state(d: Dictionary, s: GameSession) -> void:
	if state == State.DEAD:
		return               # the wreck plays out here on its own
	super.apply_net_state(d, s)
	var was := state
	var old_rank := rank
	SaveCodec.unpack(self, d, UNIT_NET_FIELDS, s)
	if rank != old_rank:
		_update_badge()
		promoted.emit(self)
	if d.has("order"):
		var o: Array = d["order"]
		order = Order.make(o[0], o[1], SaveCodec.decode(o[2], s))
		order_changed.emit(self)
	if d.has("harvest") and harvester:
		harvester.step = d["harvest"][0]
		harvester.cargo = d["harvest"][1]
		harvester.trips = d["harvest"][2]
	if state == State.DEAD and was != State.DEAD:
		state = was
		die()
	elif state != was:
		state_changed.emit(self)


## Network clients: the parts of a step that are only for show.
func view_tick(delta: float) -> void:
	if state == State.DEAD:
		_tick_death(delta)
		return
	_animate(delta)
	if is_flying():
		if model:
			model.transform = Transform3D(Basis(_tilt), Vector3(0, sin((session.sim_time if session else 0.0) * 1.6 + _bob_phase) * 0.15, 0))
	elif map:
		_update_tilt(global_position, delta)


func is_unit() -> bool:
	return true


func is_flying() -> bool:
	return def.get("movement", "") == "air"


func is_infantry() -> bool:
	return def.get("category", "") == "infantry"


func has_ability(ability: String) -> bool:
	return ability in def.get("abilities", [])


## Vehicles are capsules for separation: a circle of `radius` swept `half_length` forward and back.
## From the unit data ("hull", so a more detailed model doesn't change how units crowd and path), else measured
## from the hull mesh (Body), so barrels and rotors don't count.
func _hull_half_length() -> float:
	if is_infantry() or is_flying():
		return 0.0
	if def.has("hull"):
		return float(def["hull"])
	var body := ModelUtils.part(model, "Body") as MeshInstance3D
	if body == null:
		return 0.0
	var box := ModelUtils.relative_transform(model, body) * body.get_aabb()
	return maxf(box.size.z * 0.5 - radius, 0.0) * 0.9


## The capsule's centre line (two points on the ground plane, x/z).
func capsule() -> PackedVector2Array:
	var c := Vector2(global_position.x, global_position.z)
	var f := Vector2(sin(rotation.y), cos(rotation.y)) * half_length
	return PackedVector2Array([c - f, c + f])


## Furthest a unit's shape reaches from its centre.
func extent() -> float:
	return radius + half_length


func can_attack() -> bool:
	return not weapons.is_empty()


## Can any of our weapons shoot at `t` (air/ground) and actually hurt it?
func can_attack_target(t: Entity) -> bool:
	if t == null:
		return false
	for w in weapons:
		if w.can_hit(t) and GameData.damage_against(w.id, t.def.get("armor", "")) > 0.0:
			return true
	return false


## Longest range of the unit's weapons (0 if unarmed).
func attack_range() -> float:
	var r := 0.0
	for w in weapons:
		r = maxf(r, w.max_range)
	return r


## Longest range of the weapons that can hit `t`.
func range_vs(t: Entity) -> float:
	var r := 0.0
	for w in weapons:
		if w.can_hit(t):
			r = maxf(r, w.max_range)
	return r


## Smallest minimum range of the weapons that can hit `t`.
func min_range_vs(t: Entity) -> float:
	var r := INF
	for w in weapons:
		if w.can_hit(t):
			r = minf(r, w.min_range)
	return 0.0 if r == INF else r


## Distance used for weapon range: flat distance to the target's centre minus half its footprint.
func distance_to_target(t: Entity) -> float:
	return t.surface_distance(global_position)


## Can some weapon fire at `t` from here right now (range only, not aim or reload)?
func in_fire_range(t: Entity) -> bool:
	var d := distance_to_target(t)
	for w in weapons:
		if w.can_hit(t) and w.in_range(d):
			return true
	return false


## Where shots leave. Ground vehicles work it out from the simulation's own pose (slope tilt and turret aim),
## so the suspension sway and gun recoil that are only for show never move a shot.
func muzzle_position() -> Vector3:
	if muzzle == null or not muzzle.is_inside_tree():
		return center()
	if motion == null:
		return muzzle.global_position
	var xf := Transform3D(Basis(_tilt), Vector3.ZERO)
	if turret and turret.is_ancestor_of(muzzle):
		xf = xf * Transform3D(Basis(Vector3.UP, turret_yaw) * _turret_rest, _turret_origin)
	return global_transform * (xf * _muzzle_rel).origin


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


# ------------------------------------------------------------------ veterancy (Module 26)

## A veterancy number for a rank from rules.json (e.g. vet_value("damage", 2)).
static func vet_value(key: String, r: int) -> float:
	var list: Array = GameData.rule("veterancy." + key, [])
	if list.is_empty():
		return 1.0 if key != "heal_per_second" else 0.0
	return float(list[clampi(r, 0, list.size() - 1)])


static func rank_name(r: int) -> String:
	var names: Array = GameData.rule("veterancy.rank_names", ["Recruit", "Veteran", "Elite", "Heroic"])
	return names[clampi(r, 0, names.size() - 1)]


## Xp needed to reach rank `r` (1-3).
func xp_for_rank(r: int) -> float:
	var needed: Array = GameData.rule("veterancy.xp_needed", [1.0, 2.5, 5.0])
	var base := maxf(float(def.get("cost", 0)), float(GameData.rule("veterancy.min_cost", 300)))
	return float(needed[clampi(r - 1, 0, needed.size() - 1)]) * base


## Called when this unit destroys an enemy worth `value`. Returns true if it was promoted.
func gain_xp(value: float) -> bool:
	if state == State.DEAD or rank >= MAX_RANK:
		return false
	xp += value
	var before := rank
	while rank < MAX_RANK and xp >= xp_for_rank(rank + 1):
		rank += 1
	if rank == before:
		return false
	set_rank(rank)
	promoted.emit(self)
	return true


## Set the rank directly (scripted veterans, tests). Keeps xp at least at the rank's need.
func set_rank(r: int) -> void:
	rank = clampi(r, 0, MAX_RANK)
	if rank > 0:
		xp = maxf(xp, xp_for_rank(rank))
	_update_badge()


func damage_factor() -> float:
	return vet_value("damage", rank)


func reload_factor() -> float:
	return vet_value("reload", rank)


func damage_taken_factor() -> float:
	return super.damage_taken_factor() * vet_value("damage_taken", rank)


## Gold chevrons over the health bar, one per rank.
func _update_badge() -> void:
	if not is_inside_tree() and _badge == null and rank == 0:
		return
	if rank <= 0 or state == State.DEAD:
		if _badge:
			_badge.visible = false
		return
	if _badge == null:
		_badge = MeshInstance3D.new()
		_badge.name = "RankBadge"
		_badge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.albedo_color = Color(1.0, 0.82, 0.25)
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.no_depth_test = true
		m.render_priority = 2
		_badge.material_override = m
		add_child(_badge)
	_badge.mesh = _badge_mesh(rank)
	_badge.position.y = height + 1.5
	var s := clampf(radius * 0.8, 0.7, 2.0)
	_badge.scale = Vector3(s, s, s)
	_badge.visible = true


## `n` stacked chevrons (V shapes pointing up) in a unit square.
static func _badge_mesh(n: int) -> ArrayMesh:
	if _badge_meshes.has(n):
		return _badge_meshes[n]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := 0.5
	var t := 0.13
	for i in n:
		var y := i * 0.24 - (n - 1) * 0.12
		var tip := Vector3(0, y + 0.12, 0)
		var l := Vector3(-w, y - 0.12, 0)
		var r := Vector3(w, y - 0.12, 0)
		var down := Vector3(0, -t, 0)
		for v in [l, tip, tip + down, l, tip + down, l + down, tip, r, r + down, tip, r + down, tip + down]:
			st.add_vertex(v)
	var mesh := st.commit()
	_badge_meshes[n] = mesh
	return mesh


# ------------------------------------------------------------------ orders

func give_order(new_order: Order) -> void:
	if state == State.DEAD:
		return
	if new_order.type == Order.Type.ATTACK and not (_alive(new_order.target) and can_attack_target(new_order.target)):
		return     # can't hurt that target: ignore the order
	order = new_order
	_has_slot = false
	_repaths = 0
	_retaliating = false
	_chasing = false
	match order.type:
		Order.Type.MOVE, Order.Type.ATTACK_MOVE:
			_move_to(order.target_pos)
		Order.Type.HARVEST:
			if harvester and session:
				harvester.start(order.target_pos)
			else:
				_move_to(order.target_pos)
		Order.Type.GUARD:
			_guard_pos = order.target_pos
			_move_to(order.target_pos)
		Order.Type.ATTACK:
			target = order.target
			_repath_timer = 0.0
			_engage(0.0)
		Order.Type.REPAIR, Order.Type.BUILD, Order.Type.HIJACK, Order.Type.ENTER:
			_repath_timer = REPATH_INTERVAL
			_repair_money = 0.0
			_chase()
		Order.Type.STOP, Order.Type.NONE:
			_clear_path()
			order = Order.make(Order.Type.NONE)
			_anchor = global_position
	if order.type != Order.Type.ATTACK:
		target = null
		_scan_timer = 0.0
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
		_slot = goal
		_has_slot = _flat_distance(goal) <= _settle_distance()
		order = Order.make(Order.Type.NONE)
		_anchor = global_position
		order_changed.emit(self)


## Close enough to a crowded destination to stop trying.
func _settle_distance() -> float:
	return maxf(4.0, radius * 3.0)


static func _alive(e: Entity) -> bool:
	return is_instance_valid(e) and e.is_alive()


func _target_valid() -> bool:
	return _alive(order.target)


## For building and repair: close enough to the building to work on it.
func _in_reach() -> bool:
	return order.target.surface_distance(global_position) - extent() <= WORK_REACH


## Builders: walk to the building, then put it up or repair it (repairs cost money as they go).
func _work(delta: float) -> void:
	var b := order.target as Building
	if not _alive(b) or (order.type == Order.Type.BUILD and b.is_complete) \
			or (order.type == Order.Type.REPAIR and b.health >= b.max_health and b.is_complete):
		give_order(Order.make(Order.Type.STOP))
		return
	if order.type == Order.Type.REPAIR and not b.is_complete:
		order.type = Order.Type.BUILD      # repairing a construction site means finishing it
	if not _in_reach():
		_repath_timer -= delta
		if _repath_timer <= 0.0 or not is_moving():
			_repath_timer = REPATH_INTERVAL
			_chase()
		return
	if is_moving():
		_clear_path()
	_face(b.global_position, delta)
	if order.type == Order.Type.BUILD:
		b.add_build_progress(delta / b.build_time())
	else:
		var amount := minf(b.max_health * float(GameData.rule("economy.repair_rate", 0.04)) * delta, b.max_health - b.health)
		_repair_money += amount / b.max_health * b.cost() * float(GameData.rule("economy.repair_cost_factor", 0.3))
		var pay := floori(_repair_money)
		if pay > 0:
			if not player.spend(pay):
				give_order(Order.make(Order.Type.STOP))    # out of money
				return
			_repair_money -= pay
		b.heal(amount)


## Hijackers: get to an enemy vehicle and take it over. Any unit: get to an own tunnel and go in.
func _board(delta: float) -> void:
	var t := order.target
	var ok := _alive(t) and session != null
	if ok and order.type == Order.Type.HIJACK:
		ok = session.can_hijack(self, t)
	elif ok:
		ok = session.can_enter(self, t)
	if not ok:
		give_order(Order.make(Order.Type.STOP))
		return
	var reach := WORK_REACH if t is Building else 1.2
	if t.surface_distance(global_position) - extent() > reach:
		_repath_timer -= delta
		if _repath_timer <= 0.0 or not is_moving():
			_repath_timer = REPATH_INTERVAL * (0.5 if t is Unit else 1.0)
			_move_to(t.global_position)
		return
	if order.type == Order.Type.HIJACK:
		session.hijack(self, t as Unit)
	else:
		session.enter_tunnel(self, t as Building)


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
	for w in weapons:
		w.tick(delta, self, session)
	var regen := float(vet_value("heal_per_second", rank))
	if regen > 0.0 and health < max_health:
		heal(max_health * regen * delta)
	if order.type == Order.Type.HARVEST and harvester and session:
		harvester.tick(delta)
	elif order.type == Order.Type.REPAIR or order.type == Order.Type.BUILD:
		_work(delta)
	elif order.type == Order.Type.HIJACK or order.type == Order.Type.ENTER:
		_board(delta)
		if state == State.DEAD or not is_inside_tree() or session == null or not session.has_entity(self):
			return       # gone into a tunnel or a stolen vehicle
	else:
		_update_target(delta)
		_engage(delta)
	var desired := _desired_velocity()
	if is_flying():
		_move_air(desired, delta)
	else:
		_move_ground(desired, delta)
		_check_progress(delta)
	_animate(delta)
	_try_fire()
	_update_state()


# ------------------------------------------------------------------ combat

## Pick (or drop) the combat target for the current order.
func _update_target(delta: float) -> void:
	if weapons.is_empty():
		target = null
		return
	if order.type == Order.Type.ATTACK:
		if not _alive(order.target):
			give_order(Order.make(Order.Type.STOP))
		else:
			target = order.target
		return
	if order.type == Order.Type.HARVEST:
		target = null
		return
	if target != null and not _keep_target(target):
		target = null
		_retaliating = false
	_scan_timer -= delta
	if _scan_timer > 0.0:
		return
	_scan_timer = SCAN_INTERVAL
	var r := _scan_radius()
	if r <= 0.0:
		return
	var best := _find_target(r)
	if best == null:
		return
	# take a target if we have none, or swap to one we can shoot right now
	if target == null or (best != target and in_fire_range(best) and not in_fire_range(target)):
		target = best
		_retaliating = false


func _scan_radius() -> float:
	match order.type:
		Order.Type.MOVE:
			return attack_range() if turret else 0.0     # turrets shoot on the move
		Order.Type.NONE:
			return attack_range() + 2.0
		Order.Type.GUARD, Order.Type.ATTACK_MOVE:
			return maxf(sight, attack_range())
	return 0.0


func _keep_target(t: Entity) -> bool:
	if not _alive(t) or not can_attack_target(t):
		return false
	match order.type:
		Order.Type.MOVE:
			return in_fire_range(t)
		Order.Type.NONE:
			if _retaliating:
				return _flat_dist(_anchor, t.global_position) <= sight * RETALIATE_LEASH
			return distance_to_target(t) <= attack_range() + 2.0
		Order.Type.GUARD:
			return _flat_dist(_guard_pos, t.global_position) <= maxf(sight, attack_range()) + 4.0
		Order.Type.ATTACK_MOVE:
			return distance_to_target(t) <= maxf(sight, attack_range()) + 4.0
	return true


## Nearest enemy we can hurt within `r`; ones already in weapon range win.
func _find_target(r: float) -> Entity:
	if session == null:
		return null
	var best: Entity = null
	var best_score := INF
	for e in session.entities:
		if e == self or e.player == null or not e.player.is_enemy_of(player):
			continue
		var d := distance_to_target(e)
		if d > r or not can_attack_target(e):
			continue
		if session.fog and not session.fog.sees(player.team, e.global_position):
			continue
		var score := d - (100.0 if in_fire_range(e) else 0.0) + (30.0 if e.is_building() else 0.0)   # units first
		if score < best_score:
			best_score = score
			best = e
	return best


## Move to fight the current target: close in, back off from inside a minimum range, or stop and shoot.
## Without a target: resume an attack-move, walk back to a guard post or to where we stood.
func _engage(delta: float) -> void:
	if not _alive(target):
		target = null
		match order.type:
			Order.Type.ATTACK_MOVE:
				if not is_moving():
					_move_to(order.target_pos)
			Order.Type.GUARD:
				if not is_moving() and _flat_distance(_guard_pos) > GUARD_LEASH:
					_move_to(_guard_pos)
			Order.Type.NONE:
				if _chasing:
					_chasing = false
					if _flat_distance(_anchor) > GUARD_LEASH:
						_move_to(_anchor)
				elif _has_slot and not is_moving() and _flat_distance(_slot) > _settle_distance() + 0.5:
					# shoved off the spot we were sent to by units arriving after us: drive back
					_move_to(_slot)
		return
	if order.type == Order.Type.MOVE:
		return          # keep driving; turrets shoot on the way
	if order.type == Order.Type.NONE and not _retaliating:
		return          # idle: turn and shoot, but don't wander off
	var d := distance_to_target(target)
	var r := range_vs(target)
	var mr := min_range_vs(target)
	if d <= r * 0.92 and d >= mr:
		if is_moving():
			_clear_path()      # in range: stop and shoot
		return
	if d < mr:
		if not is_moving():
			var away := _flat(global_position - target.global_position)
			away = away.normalized() if away.length() > 0.1 else Vector3.FORWARD
			_move_to(global_position + away * (mr + 4.0 - d))
		return
	_repath_timer -= delta
	if not is_moving() or (_repath_timer <= 0.0 and target.global_position.distance_to(goal) > 1.5):
		_repath_timer = REPATH_INTERVAL
		_move_to(target.global_position)
		if order.type == Order.Type.NONE:
			_chasing = true


func _try_fire() -> void:
	if not _alive(target) or session == null:
		return
	var tol := 0.3 if (is_flying() or is_infantry()) else (0.1 if turret else 0.15)
	if not is_aimed_at(target.global_position, tol):
		return
	var d := distance_to_target(target)
	for w in weapons:
		if w.can_hit(target) and w.in_range(d):
			w.try_fire(target, self, session)


## Fight back when shot while idle.
func take_damage(amount: float, source: Node3D = null) -> void:
	super.take_damage(amount, source)
	if state == State.DEAD or order.type != Order.Type.NONE:
		return
	if _alive(target) and in_fire_range(target):
		return     # already busy with something we can shoot
	if source is Entity and _alive(source) and can_attack_target(source):
		target = source
		_retaliating = true
		_scan_timer = SCAN_INTERVAL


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
		if d <= WAYPOINT_REACH or (d < 4.0 and _past_waypoint()):
			path_index += 1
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
	elif _alive(target) and turret == null:
		_face(target.global_position, delta)
	current_speed = move_toward(current_speed, want_speed, accel * (1.0 if want_speed > current_speed else 2.5) * delta)
	velocity = Vector3(sin(rotation.y), 0, cos(rotation.y)) * current_speed
	global_position += velocity * delta


func _move_air(desired: Vector3, delta: float) -> void:
	velocity = velocity.move_toward(desired, accel * delta)
	global_position += velocity * delta
	var yaw_before := rotation.y
	if velocity.length() > 1.0:
		_face(global_position + velocity, delta)
	elif _alive(target):
		_face(target.global_position, delta)
	current_speed = velocity.length()
	# roll into turns, nose down when flying fast
	var yaw_rate := angle_difference(yaw_before, rotation.y) / maxf(delta, 0.001)
	var pitch := clampf(current_speed / speed, 0.0, 1.0) * 0.18
	var roll := clampf(-yaw_rate * 0.12, -0.35, 0.35)
	_tilt = _tilt.slerp(Quaternion.from_euler(Vector3(pitch, 0, roll)), 1.0 - exp(-4.0 * delta))


## True when the crowd has pushed us past the current corner waypoint (we're beyond it along the next leg),
## so we head for the next one instead of turning back.
func _past_waypoint() -> bool:
	var a := path[path_index]
	var b := path[path_index + 1]
	var leg := Vector2(b.x - a.x, b.z - a.z)
	return leg.dot(Vector2(global_position.x - a.x, global_position.z - a.z)) > 0.0


## How far we still have to go along the path (flat metres).
func _remaining_path() -> float:
	var d := _flat_distance(path[path_index])
	for i in range(path_index + 1, path.size()):
		d += Vector2(path[i].x - path[i - 1].x, path[i].z - path[i - 1].z).length()
	return d


## Repath when the remaining route stops getting shorter; give up when close enough (crowded destination) or
## after 3 repaths in a row that didn't help. Progress is measured along the whole route, so a unit that is
## pushed around by the crowd but still closing in never gives up.
func _check_progress(delta: float) -> void:
	if not is_moving():
		_stuck_timer = 0.0
		return
	var d := _remaining_path()
	if d < _best_dist - 0.2:
		if d < _best_dist - 2.0:
			_repaths = 0           # real progress since the last repath: it helped
		_best_dist = d
		_stuck_timer = 0.0
		return
	_stuck_timer += delta
	if _stuck_timer < STUCK_TIME:
		return
	_stuck_timer = 0.0
	if _flat_distance(goal) < _settle_distance() or _repaths >= 3:
		if _flat_distance(goal) >= _settle_distance():
			_has_slot = false      # can't get there: don't keep trying
		_finish_path()
	else:
		_repaths += 1
		var best := _best_dist
		_move_to(goal)
		_best_dist = best          # keep the record: a repath that doesn't get us closer counts as a failure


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
			model.transform = Transform3D(Basis(_tilt), Vector3(0, sin((session.sim_time if session else 0.0) * 1.6 + _bob_phase) * 0.15, 0))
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
		_update_tilt(p, delta)


func _saved_model_transform() -> Transform3D:
	if motion:
		return Transform3D(Basis(_tilt), model.position)
	return model.transform


func _update_tilt(p: Vector3, delta: float) -> void:
	if model and not is_infantry():
		# vehicles lean with the slope (smoothed); the root stays upright for the ring and picking
		var n := map.terrain.normal_at(p.x, p.z).rotated(Vector3.UP, -rotation.y)
		_tilt = _tilt.slerp(Quaternion(Vector3.UP, n.normalized()), 1.0 - exp(-8.0 * delta))
		model.basis = Basis(_tilt) * motion.sway() if motion else Basis(_tilt)


## Put the unit on the ground (or at flying height) right away. Used when spawning.
func snap_to_ground() -> void:
	if map:
		global_position.y = map.height_at(global_position.x, global_position.z) + fly_height
	_anchor = global_position


func _animate(delta: float) -> void:
	if animator:
		animator.update(self)
	if turret:
		var want := 0.0
		if _alive(target):
			var to := target.global_position - global_position
			want = angle_difference(rotation.y, atan2(to.x, to.z))
		turret_yaw = rotate_toward(turret_yaw, want, TURRET_TURN_SPEED * delta)
		turret.transform.basis = Basis(Vector3.UP, turret_yaw) * _turret_rest
		turret.position = _turret_origin - turret.transform.basis.z.normalized() * (motion.recoil if motion else 0.0)
	if motion:
		motion.update(delta)
	if rotor:
		rotor.rotate_object_local(Vector3.UP, 28.0 * delta)
	if tail_rotor:
		tail_rotor.rotate_object_local(Vector3.UP, 40.0 * delta)
	_leave_tracks()


func _exit_tree() -> void:
	if motion:
		motion.damage.release()


## A weapon of ours fired (host and network clients): recoil or throw (presentation only).
func on_fired(weapon: Weapon) -> void:
	if animator:
		animator.fired(self, weapon)
	if motion:
		motion.fired(weapon)


## Vehicles print tracks or tire marks on the ground as they drive (presentation only).
func _leave_tracks() -> void:
	var move: String = def.get("movement", "")
	if move != "tracks" and move != "wheels":
		return
	var p := global_position
	if _mark_pos == Vector3.INF or _mark_pos.distance_squared_to(p) > 25.0:
		_mark_pos = p
		return
	if _mark_pos.distance_squared_to(p) < 0.8 * 0.8:
		return
	var fx := _effects()
	if fx:
		var tracked := move == "tracks"
		fx.track(_mark_pos, p, radius * (0.95 if tracked else 0.85), 0.5 if tracked else 0.3, tracked)
	_mark_pos = p


func _update_state() -> void:
	var s := State.IDLE
	if health <= 0.0:
		s = State.DEAD
	elif _alive(target) and in_fire_range(target) and not (is_moving() and order.type == Order.Type.MOVE):
		s = State.ATTACKING
	elif is_moving():
		s = State.MOVING
	elif order.type == Order.Type.GUARD:
		s = State.GUARDING
	if s != state:
		state = s
		state_changed.emit(self)


# ------------------------------------------------------------------ death

## How long the wreck stays: infantry fall and fade quickly, vehicles burn for a while.
func death_time() -> float:
	return 2.5 if is_infantry() else 6.0


func die() -> void:
	if state == State.DEAD:
		return
	health = 0.0
	_clear_path()
	order = Order.make(Order.Type.NONE)
	target = null
	velocity = Vector3.ZERO
	set_selected(false)
	set_hovered(false)
	_ring.visible = false
	_bar.visible = false
	if _badge:
		_badge.visible = false
	state = State.DEAD
	_death_timer = 0.0
	if motion:
		motion.stop()
	var fx := _effects()
	if fx:
		if is_infantry():
			fx.spark(center())
		elif is_flying():
			fx.explosion(center(), 0.6)
			fx.smoke_trail(self, death_time(), 1.5)
		else:
			fx.explosion(center(), 0.8 + radius * 0.3)
			fx.burning(self, Vector3(0, height * 0.6, 0), death_time() * 0.8, radius * 0.6)
			fx.stain(global_position, radius * 1.3)
	died.emit(self)
	state_changed.emit(self)


func _effects() -> Effects:
	return session.effects if session and is_instance_valid(session.effects) else null


func _refresh_markers() -> void:
	if state == State.DEAD:
		return
	super._refresh_markers()


## Wrecks: infantry fall over, vehicles tip, burn and sink, aircraft crash and burn. Then the node is freed.
func _tick_death(delta: float) -> void:
	if model == null:
		queue_free()
		return
	if is_flying() and not _crashed:
		var ground := map.height_at(global_position.x, global_position.z) if map else 0.0
		_death_timer += delta
		global_position.y = maxf(global_position.y - (3.0 + _death_timer * 9.0) * delta, ground)
		rotation.y += 3.0 * delta
		model.rotation.z = lerpf(model.rotation.z, 0.5, 1.0 - exp(-2.0 * delta))
		if global_position.y <= ground + 0.05:
			_crashed = true
			_death_timer = 0.0
			var fx := _effects()
			if fx:
				fx.explosion(global_position, 1.3)
				fx.burning(self, Vector3(0, 1.0, 0), death_time() * 0.8, 1.2)
				fx.stain(global_position, 3.0)
		return
	_death_timer += delta
	if animator:
		animator.update(self)       # plays one of the death clips
	elif is_infantry():
		model.rotation.x = lerpf(model.rotation.x, -PI * 0.5, 1.0 - exp(-8.0 * delta))
	elif not is_flying():
		model.rotation.z = lerpf(model.rotation.z, 0.2, 1.0 - exp(-3.0 * delta))
	if _death_timer > death_time() * 0.7:
		model.position.y -= delta * maxf(height, 1.0) / (death_time() * 0.3)
	if _death_timer >= death_time():
		queue_free()


# ------------------------------------------------------------------ helpers

func _face(point: Vector3, delta: float) -> void:
	var to := point - global_position
	if Vector2(to.x, to.z).length() < 0.01:
		return
	rotation.y = rotate_toward(rotation.y, atan2(to.x, to.z), turn_speed * delta)


func _flat_distance(p: Vector3) -> float:
	return Vector2(p.x - global_position.x, p.z - global_position.z).length()


static func _flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z)
