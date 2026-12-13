class_name GameSession
extends Node3D
## One match: the map, the players, and every entity on the battlefield.
## Steps the simulation on physics frames: every unit moves, then overlapping units are pushed apart
## (heavier and moving units push lighter and idle ones), then units are put back on walkable ground.

signal entity_added(entity: Entity)
signal entity_removed(entity: Entity)
## Messages for a player's HUD and sounds: kind is one of base_attacked, units_attacked, low_power,
## construction_complete, unit_ready, building_lost, unit_lost.
signal alert(player: Player, kind: String, text: String, pos: Vector3)
## For sound: a weapon fired from / hit at a position.
signal shot_fired(weapon: Weapon, pos: Vector3)
signal impact(kind: String, splash: float, pos: Vector3)
## A player has no buildings and no Builders left.
signal player_defeated(player: Player)
## Only one team is left (winner_team = -1 if nobody is).
signal game_over(winner_team: int)

const ALERT_TEXT := {
	"base_attacked": "Our base is under attack", "units_attacked": "Our units are under attack",
	"low_power": "Low power", "construction_complete": "Construction complete", "unit_ready": "Unit ready",
	"building_lost": "Building lost", "unit_lost": "Unit lost",
}
const ALERT_COOLDOWN := {"base_attacked": 15.0, "units_attacked": 20.0, "unit_lost": 10.0}

const GRID_CELL := 9.0               # must cover the furthest two touching units can be apart (see test)
const SEPARATION_ITERATIONS := 3
const OVERLAP_FACTOR := 0.9        # infantry may touch a little
const VEHICLE_SPACING := 1.08      # vehicle hulls are longer than their footprint radius suggests
const CROWD_PENALTY := 18.0       # see best_oil_field_for
const PLACE_GAP := 1.0             # metres kept free between buildings
const PLACE_OIL_CLEARANCE := 6.0   # no building this close to an oil derrick
const PLACE_MAX_SLOPE := 2.0       # height difference allowed under a footprint

var map: GameMap
var players: Array[Player] = []
var local_player: Player
var entities: Array[Entity] = []     # alive entities
var dying: Array[Entity] = []        # playing their death animation
var projectiles: Array[Projectile] = []
var oil_fields: Array[OilField] = []
var effects: Effects
var rng := RandomNumberGenerator.new()   # simulation randomness (rocket scatter); seeded for repeatability
var sim_time := 0.0

var _obstacle_grid := {}
var _obstructions_dirty := false
var ais: Array[AIPlayer] = []                # computer players, ticked every step
var _alert_times := {}                       # "player_id:kind" -> sim_time last sent
var _low_power := {}                         # player id -> was low last check
var _power_check := 0.0
var _defeat_check := 0.0
var is_over := false
var check_victory := false                   # the real game turns this on; unit-only test setups leave it off
var winner_team := -1
var _pending_free_units: Array = []          # [building, unit_id]: spawned once the footprint is cut out             # Vector2i -> Array of obstacle dicts (static, built once)


func _ready() -> void:
	effects = Effects.new()
	add_child(effects)


func setup(p_map: GameMap, p_players: Array[Player]) -> void:
	map = p_map
	effects.marks = map.ground_marks
	rng.seed = 20261212
	players = p_players
	for p in players:
		if p.is_local:
			local_player = p
	oil_fields.clear()
	if map:
		var amount := int(GameData.rule("economy.oil_field_amount", 10000))
		var positions := map.get_oil_field_positions()
		for i in positions.size():
			oil_fields.append(OilField.new(positions[i], amount, map.oil_field_nodes[i] if i < map.oil_field_nodes.size() else null))
		if not map.navigation_changed.is_connected(_on_navigation_changed):
			map.navigation_changed.connect(_on_navigation_changed)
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


## Place a building (complete by default). Its footprint is cut out of the navigation mesh on the next step.
func spawn_building(building_id: String, owner: Player, pos: Vector3, yaw := 0.0, complete := true) -> Building:
	var d := GameData.building(building_id)
	if d.is_empty():
		push_error("GameSession: unknown building '%s'" % building_id)
		return null
	var b := Building.new()
	b.setup(d, owner)
	b.session = self
	b.map = map
	b.is_complete = complete
	b.build_progress = 1.0 if complete else 0.0
	add_child(b)
	b.global_position = Vector3(pos.x, map.height_at(pos.x, pos.z) if map else pos.y, pos.z)
	b.rotation.y = yaw
	_register(b)
	_obstructions_dirty = true
	if complete:
		building_completed(b)
	return b


## Hand a player to the computer.
func add_ai(p: Player, difficulty := "normal") -> AIPlayer:
	var ai := AIPlayer.new(self, p, difficulty)
	ais.append(ai)
	return ai


## Called when a building finishes (at once for complete spawns; Module 10 calls it after construction).
func building_completed(b: Building) -> void:
	b.is_complete = true
	b.build_progress = 1.0
	b.completed.emit(b)
	var free_unit: String = b.def.get("free_unit", "")
	if free_unit != "":
		if _obstructions_dirty:
			# the navmesh is about to be rebuilt; spawn after that so the unit lands outside the footprint
			_pending_free_units.append([b, free_unit])
		else:
			_spawn_free_unit(b, free_unit)


func _spawn_free_unit(b: Building, free_unit: String) -> void:
	if is_instance_valid(b) and b.is_alive():
		produce_unit(b, free_unit)


func _register(e: Entity) -> void:
	entities.append(e)
	e.died.connect(_on_entity_died)
	e.tree_exiting.connect(_on_entity_exiting.bind(e))
	entity_added.emit(e)


func _on_entity_died(e: Entity) -> void:
	if e.player and not (e is Building and e.sold):
		var killer: Player = e.last_attacker.player if is_instance_valid(e.last_attacker) and e.last_attacker is Entity else null
		if e is Building:
			e.player.buildings_lost += 1
			if killer and killer.is_enemy_of(e.player):
				killer.buildings_destroyed += 1
		else:
			e.player.units_lost += 1
			if killer and killer.is_enemy_of(e.player):
				killer.units_killed += 1
	if e.player and not (e is Building and e.sold):
		send_alert(e.player, "building_lost" if e is Building else "unit_lost", e.global_position)
	if e in entities:
		entities.erase(e)
		dying.append(e)
		if e is Building:
			_obstructions_dirty = true
		entity_removed.emit(e)


func _building_footprints() -> Array:
	var out := []
	for e in entities:
		if e is Building:
			out.append(e.footprint_polygon())
	return out


## The navmesh changed under the units: moving ground units find new routes.
func _on_navigation_changed() -> void:
	for e in entities:
		if e is Unit and not e.is_flying():
			e._settled_pos = Vector3.INF   # re-check the ground: a new building may cover it
			if e.is_moving():
				e._move_to(e.goal)
	if not _obstructions_dirty:
		var pending := _pending_free_units
		_pending_free_units = []
		for entry in pending:
			_spawn_free_unit(entry[0], entry[1])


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
	for ai in ais:
		ai.tick(delta)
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
	for e in entities:
		if e is Building:
			e.tick(delta)
	for f in oil_fields:
		f.animate(delta)
	_check_power_alerts(delta)
	_check_defeat(delta)
	for u in dying.duplicate():
		if is_instance_valid(u):
			u.tick(delta)
	if _obstructions_dirty and map and map.is_navigation_ready:
		_obstructions_dirty = false
		map.set_obstructions(_building_footprints())


# ------------------------------------------------------------------ separation

func _cell(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / GRID_CELL), floori(p.y / GRID_CELL))


## Push overlapping units apart. Ground and air units are separate layers. Heavier units push lighter
## ones, and units standing still give way to moving ones. Big vehicles are also kept off obstacles a
## little more than the navigation mesh (built for 1 m-radius units) does.
func _separate(units: Array[Unit]) -> void:
	# per-unit values that don't change during separation
	var n := units.size()
	var flying := PackedByteArray()
	var reach := PackedFloat32Array()      # radius + capsule half length: nothing of it sticks out further
	flying.resize(n)
	reach.resize(n)
	for i in n:
		var u := units[i]
		flying[i] = 1 if u.is_flying() else 0
		reach[i] = u.radius * VEHICLE_SPACING + u.half_length
	for iteration in SEPARATION_ITERATIONS:
		var grid := {}
		for i in n:
			var u := units[i]
			grid.get_or_add(_cell(Vector2(u.global_position.x, u.global_position.z)), []).append(i)
		for i in n:
			var a := units[i]
			var pa := a.global_position
			var c := _cell(Vector2(pa.x, pa.z))
			for x in range(c.x - 1, c.x + 2):
				for y in range(c.y - 1, c.y + 2):
					for j in grid.get(Vector2i(x, y), []):
						if j <= i or flying[i] != flying[j]:
							continue
						var pb := units[j].global_position
						var r := reach[i] + reach[j]
						var dx := pb.x - pa.x
						var dz := pb.z - pa.z
						if dx * dx + dz * dz >= r * r:
							continue      # too far apart to touch, whichever way they face
						_push_apart(a, units[j])
						pa = a.global_position
			if flying[i] == 0 and a.radius > GameMap.NAV_AGENT_RADIUS:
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
	shot_fired.emit(weapon, from)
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
	impact.emit(p.kind, p.splash, point)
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
			effects.scorch(point, 1.2)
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
		if e.player and p.owner_player and e.player.is_enemy_of(p.owner_player):
			send_alert(e.player, "base_attacked" if e.is_building() else "units_attacked", e.global_position)


## Tell a player something (throttled per kind, see ALERT_COOLDOWN).
func send_alert(p: Player, kind: String, pos := Vector3.INF) -> void:
	var key := "%d:%s" % [p.id, kind]
	var cd: float = ALERT_COOLDOWN.get(kind, 0.0)
	if cd > 0.0 and _alert_times.has(key) and sim_time - _alert_times[key] < cd:
		return
	_alert_times[key] = sim_time
	alert.emit(p, kind, ALERT_TEXT.get(kind, kind), pos)


## A player is out when they have no buildings and no Builders (nothing left to rebuild with). The game
## ends when the players left are all on one team.
func _check_defeat(delta: float) -> void:
	_defeat_check -= delta
	if not check_victory or _defeat_check > 0.0 or is_over or entities.is_empty():
		return
	_defeat_check = 1.0
	for p in players:
		if p.defeated:
			continue
		var alive := false
		for e in entities:
			if e.player == p and e.is_alive() and (e is Building or (e is Unit and e.has_ability("build"))):
				alive = true
				break
		if not alive:
			p.defeated = true
			for e in entities.duplicate():
				if e.player == p and e is Unit:
					e.die()      # leftover units give up
			player_defeated.emit(p)
	var teams := {}
	for p in players:
		if not p.defeated:
			teams[p.team] = true
	if teams.size() <= 1:
		is_over = true
		winner_team = teams.keys()[0] if teams.size() == 1 else -1
		game_over.emit(winner_team)


func _check_power_alerts(delta: float) -> void:
	_power_check -= delta
	if _power_check > 0.0:
		return
	_power_check = 1.0
	for p in players:
		var low := is_low_power(p)
		if low and not _low_power.get(p.id, false):
			send_alert(p, "low_power")
		_low_power[p.id] = low


## Units near a point, for queries (Module 8 target search uses this too).
func units_near(p: Vector3, r: float) -> Array[Unit]:
	var out: Array[Unit] = []
	for e in entities:
		if e is Unit and Vector2(e.global_position.x - p.x, e.global_position.z - p.z).length() <= r:
			out.append(e)
	return out


# ------------------------------------------------------------------ economy

func oil_field_near(p: Vector3, reach := 8.0) -> OilField:
	for f in oil_fields:
		if Vector2(f.position.x - p.x, f.position.z - p.z).length() <= reach:
			return f
	return null


func nearest_oil_field(p: Vector3, with_oil := true) -> OilField:
	var best: OilField = null
	var best_d := INF
	for f in oil_fields:
		if with_oil and f.is_empty():
			continue
		var d := Vector2(f.position.x - p.x, f.position.z - p.z).length()
		if d < best_d:
			best_d = d
			best = f
	return best


## The field a player's truck should work: near, but fields that already have trucks count as further
## away (CROWD_PENALTY metres per truck), so trucks spread out instead of jamming one derrick.
func best_oil_field_for(truck: Unit, from: Vector3) -> OilField:
	var best: OilField = null
	var best_score := INF
	for f in oil_fields:
		if f.is_empty():
			continue
		var crowd := 0
		for e in entities:
			if e != truck and e is Unit and e.player == truck.player and e.harvester and e.harvester.field == f:
				crowd += 1
		var score := Vector2(f.position.x - from.x, f.position.z - from.z).length() + crowd * CROWD_PENALTY
		if score < best_score:
			best_score = score
			best = f
	return best


func buildings_of(p: Player, role := "", complete_only := false) -> Array[Building]:
	var out: Array[Building] = []
	for e in entities:
		if e is Building and e.player == p and (role == "" or e.role == role) and (not complete_only or e.is_complete):
			out.append(e)
	return out


func nearest_building(p: Player, from: Vector3, role := "") -> Building:
	var best: Building = null
	var best_d := INF
	for b in buildings_of(p, role, true):
		var d := b.surface_distance(from)
		if d < best_d:
			best_d = d
			best = b
	return best


## Power produced and used by a player's complete buildings.
func power_of(p: Player) -> Vector2i:
	var produced := 0
	var used := 0
	for b in buildings_of(p, "", true):
		var pw := b.power_output()
		if pw > 0:
			produced += pw
		else:
			used -= pw
	return Vector2i(produced, used)


func is_low_power(p: Player) -> bool:
	var pw := power_of(p)
	return pw.y > pw.x


# ------------------------------------------------------------------ construction and production

## Does the player own a finished building of this type?
func has_building(p: Player, building_id: String) -> bool:
	for b in buildings_of(p, "", true):
		if b.def_id == building_id:
			return true
	return false


## Buildings still missing before `def` (a unit or building) can be made.
func missing_requirements(p: Player, def: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for req in def.get("requires", []):
		if not has_building(p, req):
			out.append(req)
	return out


## Names for messages, e.g. "Needs Barracks".
static func names_of(ids: Array) -> String:
	return ", ".join(ids.map(func(id): return GameData.entity(id).get("name", id)))


## Buildings a Builder can put up (its faction's), in data-file order.
func buildable_by(builder: Unit) -> Array:
	if builder == null or not builder.has_ability("build"):
		return []
	return GameData.buildings_of(builder.player.faction_id).map(func(d): return d["id"])


## Why a player can't start this building now ("" = they can).
func build_problem(p: Player, building_id: String) -> String:
	var d := GameData.building(building_id)
	if d.is_empty() or d.get("faction", "") != p.faction_id:
		return "Not available"
	var missing := missing_requirements(p, d)
	if not missing.is_empty():
		return "Needs " + names_of(missing)
	if not p.can_afford(int(d.get("cost", 0))):
		return "Not enough money"
	return ""


## Why a building can't go here ("" = it can): off the map, on water/cliffs/props, on rough ground,
## over another building or too close to an oil field.
func placement_problem(building_id: String, pos: Vector3, yaw: float) -> String:
	var d := GameData.building(building_id)
	if d.is_empty() or map == null:
		return "Not available"
	var fp: Array = d.get("footprint", [8, 8])
	var hx := float(fp[0]) * 0.5
	var hz := float(fp[1]) * 0.5
	var bounds := map.get_bounds().grow(-2.0)
	var poly := PackedVector2Array()
	for c in [Vector2(-hx, -hz), Vector2(hx, -hz), Vector2(hx, hz), Vector2(-hx, hz)]:
		var w: Vector2 = Vector2(pos.x, pos.z) + c.rotated(-yaw)
		if not bounds.has_point(w):
			return "Outside the map"
		poly.append(w)
	for f in oil_fields:
		var fp2 := Vector2(f.position.x, f.position.z)
		if Geometry2D.is_point_in_polygon(fp2, poly) or _distance_to_polygon(fp2, poly) < PLACE_OIL_CLEARANCE:
			return "Too close to an oil field"
	for e in entities:
		if e is Building and not Geometry2D.intersect_polygons(e.footprint_polygon(PLACE_GAP), poly).is_empty():
			return "Blocked by a building"
	# the ground under it must be open and fairly flat
	var lo := INF
	var hi := -INF
	var inner_x := maxf(hx - 1.0, 0.0)
	var inner_z := maxf(hz - 1.0, 0.0)
	var x := -inner_x
	while x <= inner_x + 0.01:
		var z := -inner_z
		while z <= inner_z + 0.01:
			var w := Vector2(pos.x, pos.z) + Vector2(x, z).rotated(-yaw)
			if not map.is_walkable(w.x, w.y):
				return "Blocked"
			var h := map.height_at(w.x, w.y)
			lo = minf(lo, h)
			hi = maxf(hi, h)
			z += 1.0
		x += 1.0
	if hi - lo > PLACE_MAX_SLOPE:
		return "Ground too rough"
	return ""


## The nearest spot to `near` where the building fits (searching outward in rings), or Vector3.INF.
func find_building_spot(building_id: String, near: Vector3, yaw := 0.0, max_radius := 60.0) -> Vector3:
	var r := 0.0
	while r <= max_radius:
		var steps := maxi(1, int(TAU * r / 3.0))
		for i in steps:
			var a := TAU * i / steps
			var p := Vector3(roundf(near.x + cos(a) * r), 0, roundf(near.z + sin(a) * r))
			if placement_problem(building_id, p, yaw) == "":
				p.y = map.height_at(p.x, p.z)
				return p
		r += 3.0
	return Vector3.INF


static func _distance_to_polygon(p: Vector2, poly: PackedVector2Array) -> float:
	var best := INF
	for i in poly.size():
		var c := Geometry2D.get_closest_point_to_segment(p, poly[i], poly[(i + 1) % poly.size()])
		best = minf(best, c.distance_to(p))
	return best


## A Builder starts a building: checks, pays, places the construction site and sends the Builder to it.
## Returns the site, or null (see build_problem / placement_problem for why).
func place_building(builder: Unit, building_id: String, pos: Vector3, yaw := 0.0) -> Building:
	if builder == null or not builder.is_alive() or not builder.has_ability("build"):
		return null
	var p := builder.player
	if build_problem(p, building_id) != "" or placement_problem(building_id, pos, yaw) != "":
		return null
	if not p.spend(int(GameData.building(building_id).get("cost", 0))):
		return null
	var b := spawn_building(building_id, p, pos, yaw, false)
	b.start_construction()
	builder.give_order(Order.make(Order.Type.BUILD, b.global_position, b))
	return b


## Why this unit can't be queued at `b` now ("" = it can).
func production_problem(b: Building, unit_id: String) -> String:
	if b == null or not b.is_alive() or not b.is_complete:
		return "Not ready"
	var d := GameData.unit(unit_id)
	if d.is_empty() or not b.can_produce(unit_id):
		return "Not built here"
	var missing := missing_requirements(b.player, d)
	if not missing.is_empty():
		return "Needs " + names_of(missing)
	if b.queue.size() >= Building.QUEUE_LIMIT:
		return "Queue full"
	if not b.player.can_afford(int(d.get("cost", 0))):
		return "Not enough money"
	return ""


## Pay for a unit and add it to the building's queue. Returns "" or the problem.
func queue_unit(b: Building, unit_id: String) -> String:
	var problem := production_problem(b, unit_id)
	if problem != "":
		return problem
	b.player.spend(int(GameData.unit(unit_id).get("cost", 0)))
	b.enqueue(unit_id)
	return ""


## Take a unit out of the queue (default: the last one) and give the money back.
func cancel_unit(b: Building, index := -1) -> bool:
	var id := b.dequeue(index)
	if id == "":
		return false
	b.player.earn(int(GameData.unit(id).get("cost", 0)), false)
	return true


## A finished unit leaves its building: it drives out of the Exit to the rally point; Oil Trucks start
## harvesting and others make room at the door.
func produce_unit(b: Building, unit_id: String) -> Unit:
	var front := b.global_position + b.global_transform.basis.z * (b.footprint.y + 10.0)
	var exit := b.approach_point("Exit", front)
	var u := spawn_unit(unit_id, b.player, exit, b.rotation.y)
	if u == null:
		return null
	b.player.units_built += 1
	if u.harvester:
		var field := best_oil_field_for(u, exit)
		if field:
			u.give_order(Order.make(Order.Type.HARVEST, field.position))
			return u
	if b.rally_point != Vector3.INF:
		u.give_order(Order.make(Order.Type.MOVE, b.rally_point))
	elif not u.is_flying():
		var out := exit + (exit - b.global_position).normalized() * 5.0
		u.give_order(Order.make(Order.Type.MOVE, Vector3(out.x, exit.y, out.z)))
	return u


## Sell a building: complete ones refund part of their cost, construction sites all of it.
func sell(b: Building) -> int:
	if b == null or not b.is_alive():
		return 0
	var refund := b.cost() if not b.is_complete else int(b.cost() * float(GameData.rule("economy.sell_refund", 0.5)))
	b.player.earn(refund, false)
	b.sold = true
	b.queue.clear()
	b.die()
	return refund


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
