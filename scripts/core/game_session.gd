class_name GameSession
extends Node3D
## One match: the map, the players, and every entity on the battlefield.
## Steps the simulation on physics frames: every unit moves, then overlapping units are pushed apart
## (heavier and moving units push lighter and idle ones), then units are put back on walkable ground.

signal entity_added(entity: Entity)
signal entity_removed(entity: Entity)

const GRID_CELL := 9.0               # must cover the furthest two touching units can be apart (see test)
const SEPARATION_ITERATIONS := 3
const OVERLAP_FACTOR := 0.9        # infantry may touch a little
const VEHICLE_SPACING := 1.08      # vehicle hulls are longer than their footprint radius suggests

var map: GameMap
var players: Array[Player] = []
var local_player: Player
var entities: Array[Entity] = []     # alive entities
var dying: Array[Unit] = []          # playing their death animation
var projectiles: Array[Projectile] = []
var effects: Effects
var rng := RandomNumberGenerator.new()   # simulation randomness (rocket scatter); seeded for repeatability
var sim_time := 0.0

var _obstacle_grid := {}             # Vector2i -> Array of obstacle dicts (static, built once)


func _ready() -> void:
	effects = Effects.new()
	add_child(effects)


func setup(p_map: GameMap, p_players: Array[Player]) -> void:
	map = p_map
	rng.seed = 20261212
	players = p_players
	for p in players:
		if p.is_local:
			local_player = p
	_obstacle_grid.clear()
	if map:
		for o in map.obstacles:
			var c := _cell(o["pos"])
			var reach := int(ceil(o["radius"] / GRID_CELL))
			for x in range(c.x - reach, c.x + reach + 1):
				for y in range(c.y - reach, c.y + reach + 1):
					_obstacle_grid.get_or_add(Vector2i(x, y), []).append(o)


func spawn_unit(unit_id: String, owner: Player, pos: Vector3, yaw := 0.0) -> Unit:
	var d := GameData.unit(unit_id)
	if d.is_empty():
		push_error("GameSession: unknown unit '%s'" % unit_id)
		return null
	var u := Unit.new()
	u.setup(d, owner)
	u.map = map
	u.session = self
	add_child(u)
	var ground := map.closest_walkable(pos) if (map and not u.is_flying()) else pos
	u.global_position = Vector3(ground.x, 0, ground.z)
	u.rotation.y = yaw
	u.snap_to_ground()
	_register(u)
	return u


func _register(e: Entity) -> void:
	entities.append(e)
	e.died.connect(_on_entity_died)
	e.tree_exiting.connect(_on_entity_exiting.bind(e))
	entity_added.emit(e)


func _on_entity_died(e: Entity) -> void:
	if e in entities:
		entities.erase(e)
		if e is Unit:
			dying.append(e)
		entity_removed.emit(e)


func _on_entity_exiting(e: Entity) -> void:
	dying.erase(e)
	if e in entities:
		entities.erase(e)
		entity_removed.emit(e)


func _physics_process(delta: float) -> void:
	step(delta)


## Advance the simulation by `delta` seconds (tests call this directly with physics processing off).
func step(delta: float) -> void:
	sim_time += delta
	var units: Array[Unit] = []
	for e in entities:
		if e is Unit:
			units.append(e)
	for u in units:
		u.tick(delta)
	units = units.filter(func(u): return u.state != Unit.State.DEAD)
	_separate(units)
	for u in units:
		u.post_move(delta)
	for p in projectiles.duplicate():
		if p.tick(delta):
			projectiles.erase(p)
			resolve_hit(p)
			p.queue_free()
	for u in dying.duplicate():
		if is_instance_valid(u):
			u.tick(delta)


# ------------------------------------------------------------------ separation

func _cell(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / GRID_CELL), floori(p.y / GRID_CELL))


## Push overlapping units apart. Ground and air units are separate layers. Heavier units push lighter
## ones, and units standing still give way to moving ones. Big vehicles are also kept off obstacles a
## little more than the navigation mesh (built for 1 m-radius units) does.
func _separate(units: Array[Unit]) -> void:
	for iteration in SEPARATION_ITERATIONS:
		var grid := {}
		for i in units.size():
			var u := units[i]
			grid.get_or_add(_cell(Vector2(u.global_position.x, u.global_position.z)), []).append(i)
		for i in units.size():
			var a := units[i]
			var pa := Vector2(a.global_position.x, a.global_position.z)
			var c := _cell(pa)
			for x in range(c.x - 1, c.x + 2):
				for y in range(c.y - 1, c.y + 2):
					for j in grid.get(Vector2i(x, y), []):
						if j <= i:
							continue
						var b := units[j]
						if a.is_flying() != b.is_flying():
							continue
						_push_apart(a, b)
			if not a.is_flying() and a.radius > GameMap.NAV_AGENT_RADIUS:
				_push_off_obstacles(a)


## How close the centres of two units may get.
static func spacing(a: Unit, b: Unit) -> float:
	var f := OVERLAP_FACTOR if (a.is_infantry() or b.is_infantry()) else VEHICLE_SPACING
	return (a.radius + b.radius) * f


func _push_apart(a: Unit, b: Unit) -> void:
	# closest points of the two capsule centre lines (plain circles when half_length is 0)
	var sa := a.capsule()
	var sb := b.capsule()
	var pts := Geometry2D.get_closest_points_between_segments(sa[0], sa[1], sb[0], sb[1])
	var d: Vector2 = pts[1] - pts[0]
	var min_dist := spacing(a, b)
	var dist := d.length()
	if dist >= min_dist:
		return
	var n: Vector2
	if dist < 0.001:
		# exactly on top of each other: split along a direction that is stable for this pair
		var ang := float((a.get_instance_id() * 7 + b.get_instance_id() * 13) % 628) / 100.0
		n = Vector2(cos(ang), sin(ang))
	else:
		n = d / dist
	var ma := a.mass * _yield_factor(a, b)
	var mb := b.mass * _yield_factor(b, a)
	var overlap := (min_dist - dist) * 0.5     # resolve gradually over the iterations
	var dir_a := -_step_aside(a, b, -n)
	var dir_b := _step_aside(b, a, n)
	var share_a := mb / (ma + mb)
	# Ground units can't be pushed off walkable ground (the clamp would put them straight back on top of each
	# other). If one side is against an edge, the other one takes the whole push.
	if map and not a.is_flying():
		var a_ok := _walkable_after(a, -dir_a * overlap * share_a)
		var b_ok := _walkable_after(b, dir_b * overlap * (1.0 - share_a))
		if not a_ok and b_ok:
			share_a = 0.0
		elif a_ok and not b_ok:
			share_a = 1.0
	var move_a := dir_a * overlap * share_a
	var move_b := dir_b * overlap * (1.0 - share_a)
	a.global_position -= Vector3(move_a.x, 0, move_a.y)
	b.global_position += Vector3(move_b.x, 0, move_b.y)


func _walkable_after(u: Unit, move: Vector2) -> bool:
	return map.is_walkable(u.global_position.x + move.x, u.global_position.z + move.y)


## Direction a standing unit `u` is pushed in when `other` bumps it along `n`. If `other` is driving past,
## `u` steps sideways out of its way instead of being shoved ahead of it all the way to its destination.
func _step_aside(u: Unit, other: Unit, n: Vector2) -> Vector2:
	if u.is_moving() or not other.is_moving() or other.velocity.length() < 0.3:
		return n
	var v := Vector2(other.velocity.x, other.velocity.z).normalized()
	var side := Vector2(-v.y, v.x)
	if side.dot(n) < 0.0:
		side = -side
	return (side * 0.85 + n * 0.15).normalized()


## Standing units step aside for units passing through, but not for units arriving at a spot right next to
## them (those should settle where they are instead of bulldozing the units that got there first).
func _yield_factor(u: Unit, other: Unit) -> float:
	if u.is_moving() or (other.is_moving() and other.is_near_goal()):
		return 1.0
	return 0.4


func _push_off_obstacles(u: Unit) -> void:
	var p := Vector2(u.global_position.x, u.global_position.z)
	var extra := (u.radius - GameMap.NAV_AGENT_RADIUS) * 0.7
	for o in _obstacle_grid.get(_cell(p), []):
		var d: Vector2 = p - o["pos"]
		var want: float = o["radius"] + GameMap.NAV_AGENT_RADIUS + extra
		var dist := d.length()
		if dist < want and dist > 0.001:
			var push := d / dist * (want - dist) * 0.3
			u.global_position += Vector3(push.x, 0, push.y)
			p += push


# ------------------------------------------------------------------ combat

## Launch one shot from `shooter` (anything with player, center() and optionally muzzle_position()).
func fire(weapon: Weapon, shooter: Node3D, target: Entity, point: Vector3) -> Projectile:
	var from: Vector3 = shooter.muzzle_position() if shooter.has_method("muzzle_position") else shooter.center()
	var scatter := Vector2.ZERO
	if weapon.projectile == "rocket":
		var a := rng.randf() * TAU
		scatter = Vector2(cos(a), sin(a)) * sqrt(rng.randf()) * maxf(weapon.splash * 0.6, 1.0)
	var p := Projectile.new()
	p.setup(weapon, shooter.player, from, target, point, map, scatter)
	p.shooter = shooter
	add_child(p)
	projectiles.append(p)
	match weapon.projectile:
		"bullet":
			effects.muzzle_flash(from, 0.5)
		"flame":
			pass
		"shell":
			effects.muzzle_flash(from, 1.3)
		_:
			effects.muzzle_flash(from, 0.8)
			effects.smoke_trail(p, 8.0)
	return p


## A projectile landed: damage the target it was aimed at, and every enemy within its splash radius
## (less at the edge). Damage = weapon damage x damage chart % for the target's armor.
func resolve_hit(p: Projectile) -> void:
	var point := p.aim_point
	var direct: Entity = p.target if (p.homing and is_instance_valid(p.target) and p.target.is_alive()) else null
	if direct:
		_damage(direct, p, 1.0)
	if p.splash > 0.0:
		for e in entities.duplicate():
			if e == direct or not e.is_alive() or e.player == null or not e.player.is_enemy_of(p.owner_player):
				continue
			var d: float = e.center().distance_to(point) - e.radius * 0.5
			if d <= p.splash:
				_damage(e, p, 1.0 - 0.5 * clampf(d / p.splash, 0.0, 1.0))
	match p.kind:
		"bullet":
			effects.spark(point)
		"flame":
			effects.spark(point)
		"shell":
			effects.explosion(point, 1.5 if not p.homing else 0.8)
		"rocket":
			effects.explosion(point, 0.9)
		"missile":
			effects.explosion(point, 0.7)


func _damage(e: Entity, p: Projectile, factor: float) -> void:
	var amount := p.damage * GameData.multiplier(p.damage_type, e.def.get("armor", "")) * factor
	if amount > 0.0:
		e.take_damage(amount, p.shooter if is_instance_valid(p.shooter) else null)


## Units near a point, for queries (Module 8 target search uses this too).
func units_near(p: Vector3, r: float) -> Array[Unit]:
	var out: Array[Unit] = []
	for e in entities:
		if e is Unit and Vector2(e.global_position.x - p.x, e.global_position.z - p.z).length() <= r:
			out.append(e)
	return out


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
		out[order[i]] = slot if (u.is_flying() or map == null) else reachable_point(u.global_position, slot)
	return out


## The walkable point closest to `to` that can actually be reached from `from`. (A slot can snap onto a
## small separate piece of navigation mesh, e.g. on top of a prop; then the path ends short of it.)
func reachable_point(from: Vector3, to: Vector3) -> Vector3:
	var p := map.closest_walkable(to)
	var path := map.find_path(from, p)
	if not path.is_empty() and Vector2(path[-1].x - p.x, path[-1].z - p.z).length() > 0.5:
		return path[-1]
	return p
