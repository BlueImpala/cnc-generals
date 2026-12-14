class_name GameSession
extends Node3D
## One match: the map, the players, and every entity on the battlefield.
## Steps the simulation on a fixed tick (TICK_RATE per second, on physics frames): every unit moves, then
## overlapping units are pushed apart (heavier and moving units push lighter and idle ones), then units are put
## back on walkable ground.
##
## Module 19: game state only changes through commands handed to issue() (see Command), recorded in
## command_log with the tick they took effect. Every entity has a stable entity_id. save_state() / load_state()
## turn the whole match into a Dictionary and back (save games, network state, replays, mission checkpoints).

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
## A commander power was used (Module 26).
signal power_used(player: Player, power_id: String, pos: Vector3)
signal stepped(tick: int)                    # after every simulation step (NetSync sends news from here)
## Replays (Module 24): the replay reached a sync check that doesn't match the recorded game.
signal replay_desynced(tick: int)
signal replay_finished
## Superweapons (Module 28): one was fired (the strike lands `delay` seconds later).
signal superweapon_fired(player: Player, building: Building, pos: Vector3)

const ALERT_TEXT := {
	"base_attacked": "Our base is under attack", "units_attacked": "Our units are under attack",
	"low_power": "Low power", "construction_complete": "Construction complete", "unit_ready": "Unit ready",
	"building_lost": "Building lost", "unit_lost": "Unit lost",
	"unit_promoted": "Unit promoted", "command_point": "Command point earned",
	"airstrike_inbound": "Airstrike inbound", "enemy_airstrike": "Enemy airstrike incoming",
	"superweapon_detected": "Enemy superweapon detected", "superweapon_ready": "Superweapon ready",
	"enemy_superweapon_ready": "Warning: enemy superweapon ready", "superweapon_launch": "Enemy superweapon launched",
}
const ALERT_COOLDOWN := {"base_attacked": 15.0, "units_attacked": 20.0, "unit_lost": 10.0, "unit_promoted": 6.0}

const TICK_RATE := 30                # simulation steps per second (physics ticks per second match it)
const TICK := 1.0 / TICK_RATE
const SAVE_VERSION := 2               # 2: superweapon charge (Module 28)
const SAVE_FIELDS := ["tick", "sim_time", "_next_id", "_alert_times", "_low_power", "_power_check", "_defeat_check", "is_over",
	"check_victory", "winner_team", "_obstructions_dirty", "_commander_check", "_strikes", "_rebel_check"]
const REPLAY_VERSION := 1
const SYNC_EVERY := 150              # ticks between replay sync checks (5 s)
const NAV_WAIT_LIMIT := 90           # physics frames the game waits for a navmesh change before going on anyway
const NET_INTERVAL := 0.1            # seconds between the host's news to network clients (NetSync)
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
var tick := 0                         # simulation steps taken
var command_log: Array[Dictionary] = []  # every command applied, with its tick
var record_commands := true
var _next_id := 1
var _by_id := {}                      # entity_id -> Entity (alive or dying)
var _loading := false                 # true while load_state() restores a match
## Online games (Module 20). The host's session is the real game. A network client's session is a `replica`:
## it doesn't simulate, it shows what the host sends (apply_net_delta) and sends its player's commands to the
## host through `command_sink`.
var replica := false
var command_sink := Callable()
var record_events := false            # host: keep what clients must see happen (shots, alerts) in `events`
var events: Array = []

var _obstacle_grid := {}
var _obstructions_dirty := false
var navigation_pending := false              # a navmesh rebuild is under way (the server takes the new mesh a frame or more later)
var ais: Array[AIPlayer] = []                # computer players, ticked every step
var mission: Mission                         # Module 29: the mission being played, or null
var fog: FogOfWar                            # Module 31: fog of war, or null (everything is seen)
var fog_team := -1                           # the team whose fog is shown on this screen (-1: none)
var _alert_times := {}                       # "player_id:kind" -> sim_time last sent
var _low_power := {}                         # player id -> was low last check
var _power_check := 0.0
var _defeat_check := 0.0
var is_over := false
var check_victory := false                   # the real game turns this on; unit-only test setups leave it off
var winner_team := -1
var _commander_check := 0.0
var _rebel_check := 0.0                      # Module 27: once a second, income and tunnel healing
var _strikes: Array = []                     # airstrikes on their way: {at, player, power, pos, dir}
## Replays (Module 24). While recording, `replay_start` is the state the game started from and `command_log`
## every command since, so start + commands plays the whole game again (computer players are not needed:
## they only act through commands). `sync` holds a checksum every SYNC_EVERY ticks to tell if a replay went
## off course. While playing one back (`replaying`), commands come only from the replay.
var replay_start := {}
var sync := {}                               # tick -> sync_hash() while recording
var replaying := false
var replay := {}                             # the replay being played
var replay_speed := 1                        # steps per physics frame while playing back (0 = paused)
var replay_desync_tick := -1                 # first tick whose sync check failed, -1 while all match
var _replay_index := 0
var _feeding := false
var _in_step := false
var _nav_wait := 0
var _pending_free_units: Array = []          # [building, unit_id]: spawned once the footprint is cut out             # Vector2i -> Array of obstacle dicts (static, built once)


func _ready() -> void:
	# Units and projectiles move on simulation ticks and are drawn interpolated between them; effects move per
	# frame and are not.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	effects = Effects.new()
	effects.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(effects)


func setup(p_map: GameMap, p_players: Array[Player]) -> void:
	map = p_map
	effects.marks = map.ground_marks
	effects.dust_color = map.dust_color()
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
	u.reset_physics_interpolation()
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
	b.reset_physics_interpolation()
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
	if not superweapon_of(b).is_empty():
		b.sw_charge = 0.0
		for other in players:
			if other.is_enemy_of(b.player):
				send_alert(other, "superweapon_detected", b.global_position)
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


func _register(e: Entity, id := 0, alive := true) -> void:
	if id <= 0:
		id = _next_id
	_next_id = maxi(_next_id, id + 1)
	e.assign_id(id)
	_by_id[id] = e
	e.died.connect(_on_entity_died)
	if e is Unit:
		e.promoted.connect(_on_promoted)
	e.tree_exiting.connect(_on_entity_exiting.bind(e))
	if alive:
		entities.append(e)
		entity_added.emit(e)
	else:
		dying.append(e)


func _on_entity_died(e: Entity) -> void:
	if replica:
		pass        # the host counts losses and sends the alerts
	elif e.player and not (e is Building and e.sold):
		var killer: Player = e.last_attacker.player if is_instance_valid(e.last_attacker) and e.last_attacker is Entity else null
		if e is Building:
			e.player.buildings_lost += 1
			if killer and killer.is_enemy_of(e.player):
				killer.buildings_destroyed += 1
		else:
			e.player.units_lost += 1
			if killer and killer.is_enemy_of(e.player):
				killer.units_killed += 1
		if killer and killer.is_enemy_of(e.player):
			var value := float(e.def.get("cost", 0))
			if e.last_attacker is Unit and is_instance_valid(e.last_attacker):
				e.last_attacker.gain_xp(value)
			_add_command_value(killer, value)
	if e.player and not (e is Building and e.sold) and not replica:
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
	navigation_pending = false
	if _loading or replica:
		return    # a loaded match keeps the routes it was saved with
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
	if _by_id.get(e.entity_id) == e:
		_by_id.erase(e.entity_id)
	if e in entities:
		entities.erase(e)
		entity_removed.emit(e)


func _physics_process(_delta: float) -> void:
	if replica:
		view_step(TICK)
		return
	var steps := replay_speed if replaying else 1
	for i in steps:
		if not can_step():
			return
		step(TICK)


## Whether the next step can run now. While a load is under way, or the navigation server hasn't taken a
## rebaked navmesh yet, the game waits (one or two physics frames): every step then sees the same navigation
## in every run, which keeps replays exact. After NAV_WAIT_LIMIT frames it goes on regardless.
func can_step() -> bool:
	if _loading:
		return false
	if replaying and (tick >= int(replay.get("end_tick", 0)) or is_over and _replay_index >= replay["commands"].size()):
		if replay_speed != 0:
			replay_speed = 0
			replay_finished.emit()
		return false
	if navigation_pending and _nav_wait < NAV_WAIT_LIMIT:
		_nav_wait += 1
		return false
	_nav_wait = 0
	return true


## Advance the simulation by `delta` seconds (tests call this directly with physics processing off).
## The game always steps by TICK.
func step(delta: float) -> void:
	if replaying:
		_feed(false)
	tick += 1
	sim_time += delta
	_in_step = true
	if replaying:
		_feed(true)
	for ai in ais:
		ai.tick(delta)
	if mission and not replaying:
		mission.tick()
	if fog:
		fog.step(self)
	var units: Array[Unit] = []
	for e in entities:
		if e is Unit:
			units.append(e)
	for u in units:
		u.tick(delta)
	units = units.filter(func(u): return u.state != Unit.State.DEAD and u in entities)
	_separate(units)
	for u in units:
		u.post_move(delta)
	if map:
		for u in units:
			# vehicles flatten the trees they drive into (trees never block paths; looks only)
			if not u.is_flying() and not u.is_infantry() and u.velocity.length() > 0.5:
				var v := Vector2(u.velocity.x, u.velocity.z)
				map.knock_trees(Vector2(u.global_position.x, u.global_position.z), u.radius + u.half_length, v)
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
	_check_rebels(delta)
	_check_commander(delta)
	_check_superweapons(delta)
	_check_strikes()
	_check_defeat(delta)
	for u in dying.duplicate():
		if is_instance_valid(u):
			u.tick(delta)
	if _obstructions_dirty and map and map.is_navigation_ready:
		_obstructions_dirty = false
		navigation_pending = true
		map.set_obstructions(_building_footprints())
	_in_step = false
	if tick % SYNC_EVERY == 0:
		_sync_check()
	stepped.emit(tick)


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
		var ang := float((a.entity_id * 7 + b.entity_id * 13) % 628) / 100.0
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
	if shooter is Unit:
		p.damage *= shooter.damage_factor()      # veterans hit harder
	add_child(p)
	p.reset_physics_interpolation()
	projectiles.append(p)
	if record_events:
		events.append(["shot", weapon.id, shooter.entity_id if shooter is Entity else 0,
			target.entity_id if is_instance_valid(target) else 0, from, point, scatter])
	shot_fired.emit(weapon, from)
	_muzzle_effects(weapon, p, from)
	if shooter is Unit:
		shooter.on_fired(weapon)
	return p


func _muzzle_effects(weapon: Weapon, p: Projectile, from: Vector3) -> void:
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
	_impact_effects(p)


func _impact_effects(p: Projectile) -> void:
	var point := p.aim_point
	match p.kind:
		"bullet":
			effects.spark(point)
		"flame":
			effects.spark(point)
			effects.scorch(point, 1.2)
		"shell":
			effects.explosion(point, (1.5 if not p.homing else 0.8) * maxf(p.splash / 5.0, 1.0))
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
	if record_events:
		events.append(["alert", p.id, kind, pos])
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
			if record_events:
				events.append(["defeated", p.id])
			player_defeated.emit(p)
	var teams := {}
	for p in players:
		if not p.defeated:
			teams[p.team] = true
	if teams.size() <= 1:
		is_over = true
		winner_team = teams.keys()[0] if teams.size() == 1 else -1
		if record_events:
			events.append(["over", winner_team])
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
	if mission and not mission.allows(p, building_id):
		return "Not available in this mission"
	if d.get("unique", false) and buildings_of(p).any(func(b): return b.def_id == building_id):
		return "Only one allowed"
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
# ------------------------------------------------------------------ commands (Module 19)

## The entity with this id, or null (gone, or never existed).
# ------------------------------------------------------------------ veterancy and commander powers (Module 26)

const POWER_COLORS := {"spot": Color(1.0, 0.35, 0.25), "repair": Color(0.35, 1.0, 0.45), "bombard": Color(1.0, 0.7, 0.2)}


func _on_promoted(u: Unit) -> void:
	if not replica and u.player:
		send_alert(u.player, "unit_promoted", u.global_position)


## Command points: one every commander.points_every seconds for players with an HQ.
func _check_commander(delta: float) -> void:
	_commander_check -= delta
	if _commander_check > 0.001:      # (1/30 added up 30 times isn't exactly 1)
		return
	_commander_check += 1.0
	var every := float(GameData.rule("commander.points_every", 150))
	for p in players:
		if p.defeated or buildings_of(p, "hq", true).is_empty():
			continue
		p.cp_time += 1.0
		if p.cp_time >= every:
			p.cp_time -= every
			_give_command_point(p)


func _add_command_value(p: Player, value: float) -> void:
	var per := float(GameData.rule("commander.value_per_point", 2500))
	p.cp_value += value
	while p.cp_value >= per:
		p.cp_value -= per
		_give_command_point(p)


func _give_command_point(p: Player) -> void:
	if p.command_points >= int(GameData.rule("commander.max_points", 10)):
		return
	p.command_points += 1
	send_alert(p, "command_point")


## Why a player can't use this power now ("" = they can).
func power_problem(p: Player, power_id: String) -> String:
	var d := GameData.power(power_id)
	if d.is_empty() or not GameData.powers_of(p.faction_id).any(func(x): return x["id"] == power_id):
		return "Not available"
	if buildings_of(p, "hq", true).is_empty():
		return "Needs Headquarters"
	var cd := p.power_cooldown(power_id, sim_time)
	if cd > 0.0:
		return "Ready in %d s" % ceili(cd)
	if p.command_points < int(d["cost"]):
		return "Needs %d command points" % int(d["cost"])
	return ""


## Use a commander power at `pos` (ignored by powers without a target). Returns "" or the problem.
func use_power(p: Player, power_id: String, pos: Vector3) -> String:
	var problem := power_problem(p, power_id)
	if problem != "":
		return problem
	var d := GameData.power(power_id)
	p.command_points -= int(d["cost"])
	p.power_ready[power_id] = sim_time + float(d["cooldown"])
	p.powers_used += 1
	var r := float(d.get("radius", 0.0))
	if map and d["target"] == "point":
		pos.y = map.height_at(pos.x, pos.z)
	match String(d["effect"]):
		"spot":
			if fog:
				fog.reveal(p.team, pos, r, sim_time + float(d.get("duration", 20.0)))
			for e in entities:
				if e.player and e.player.is_enemy_of(p) and _flat_distance(e.global_position, pos) <= r + e.radius:
					e.spotted_until = sim_time + float(d.get("duration", 20.0))
					e.spotted_factor = float(d.get("spotted_damage", 1.25))
		"repair":
			for e in entities:
				if e.player == p and e.is_alive() and _flat_distance(e.global_position, pos) <= r + e.radius \
						and not (e is Building and not e.is_complete):
					e.heal(e.max_health * float(d.get("heal", 0.5)))
		"money":
			p.earn(int(d.get("money", 1000)), false)
		"bombard":
			var h := buildings_of(p, "hq", true)
			var from: Vector3 = h[0].global_position if not h.is_empty() else pos + Vector3(0, 0, 50)
			var dir := Vector3(pos.x - from.x, 0, pos.z - from.z)
			dir = dir.normalized() if dir.length() > 1.0 else Vector3.FORWARD
			_strikes.append({"at": sim_time + float(d.get("delay", 4.0)), "player": p.id, "power": power_id, "pos": pos, "dir": dir})
			send_alert(p, "airstrike_inbound", pos)
			for other in players:
				if other.is_enemy_of(p) and _has_entities_near(other, pos, r + 25.0):
					send_alert(other, "enemy_airstrike", pos)
	if record_events:
		events.append(["power", p.id, power_id, pos])
	_power_effects(power_id, pos)
	power_used.emit(p, power_id, pos)
	return ""


func _has_entities_near(p: Player, pos: Vector3, r: float) -> bool:
	for e in entities:
		if e.player == p and _flat_distance(e.global_position, pos) <= r:
			return true
	return false


static func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## A ring on the ground where a power was used (here and on network clients).
func _power_effects(power_id: String, pos: Vector3) -> void:
	var d := GameData.power(power_id)
	if effects and d.get("target", "") == "point":
		effects.pulse(pos, float(d.get("radius", 5.0)), POWER_COLORS.get(d.get("effect", ""), Color.WHITE))


## Airstrikes whose delay is over drop their bombs: a line through the target along the flight direction.
func _check_strikes() -> void:
	if _strikes.is_empty():
		return
	for s in _strikes.duplicate():
		if sim_time < float(s["at"]):
			continue
		_strikes.erase(s)
		var p := player_by_id(int(s["player"]))
		var d: Dictionary = s["spec"] if s.has("spec") else GameData.power(String(s.get("power", "")))
		if p == null or d.is_empty():
			continue
		var w := Weapon.new(String(d["weapon"]))
		var r := float(d.get("radius", 10.0))
		var n := int(d.get("bombs", 8))
		var dir: Vector3 = s["dir"]
		# bombs spread over the circle, dropped in order along the flight path
		var points: Array[Vector3] = []
		for i in n:
			var a := rng.randf() * TAU
			var dist := sqrt((i + rng.randf()) / n) * r       # evenly spread from the middle out
			points.append(s["pos"] + Vector3(cos(a), 0, sin(a)) * dist)
		points.sort_custom(func(x, y): return x.dot(dir) < y.dot(dir))
		for i in n:
			var point := points[i]
			if map:
				point.y = map.height_at(point.x, point.z)
			var from := point - dir * (20.0 + i * 2.5) + Vector3(0, 35.0 + i * 1.5, 0)
			match String(d.get("drop", "")):
				"vertical":      # from straight above, one after another
					from = point - dir * 3.0 + Vector3(0, 70.0 + i * 9.0, 0)
				"arc":           # rockets coming in steeply from the launcher's side
					from = point - dir * (30.0 + i * 3.0) + Vector3(0, 45.0 + i * 4.0, 0)
			var shot := Projectile.new()
			shot.setup(w, p, from, null, point, map)
			add_child(shot)
			shot.reset_physics_interpolation()
			projectiles.append(shot)
			if record_events:
				events.append(["shot", w.id, 0, 0, from, point, Vector2.ZERO, p.id])
			shot_fired.emit(w, from)


# ------------------------------------------------------------------ superweapons (Module 28)
# A superweapon building ("superweapon" in its definition) charges while it stands complete (and its owner
# has power), then its owner can fire it at any point: after `delay` seconds `bombs` warheads of `weapon`
# land spread over `radius`. Everyone gets alerts when one is finished, ready and fired, and the HUD shows
# every superweapon's countdown to every player.

func superweapon_of(b: Entity) -> Dictionary:
	return b.def.get("superweapon", {}) if b is Building else {}


## Every finished superweapon in the game (anyone's), in a fixed order.
func superweapons() -> Array[Building]:
	var out: Array[Building] = []
	for e in entities:
		if e is Building and e.is_complete and e.is_alive() and not superweapon_of(e).is_empty():
			out.append(e)
	return out


## Seconds until a superweapon is ready (0 = ready).
func superweapon_time_left(b: Building) -> float:
	return maxf(float(superweapon_of(b).get("charge", 0.0)) - b.sw_charge, 0.0)


## Why this superweapon can't fire now ("" = it can).
func superweapon_problem(b: Building) -> String:
	if b == null or not b.is_alive() or superweapon_of(b).is_empty():
		return "Not available"
	if not b.is_complete:
		return "Under construction"
	var left := superweapon_time_left(b)
	if left > 0.0:
		return "Ready in %d:%02d" % [int(ceil(left)) / 60, int(ceil(left)) % 60]
	return ""


func _check_superweapons(delta: float) -> void:
	for e in entities:
		if not (e is Building) or not e.is_complete or not e.is_alive():
			continue
		var sw := superweapon_of(e)
		if sw.is_empty():
			continue
		var charge := float(sw["charge"])
		if e.sw_charge >= charge or is_low_power(e.player):
			continue          # ready (or out of power: the countdown waits)
		e.sw_charge = minf(e.sw_charge + delta, charge)
		if e.sw_charge >= charge:
			send_alert(e.player, "superweapon_ready", e.global_position)
			for other in players:
				if other.is_enemy_of(e.player):
					send_alert(other, "enemy_superweapon_ready", e.global_position)


## Fire a ready superweapon at `pos`. Returns "" or the problem.
func fire_superweapon(b: Building, pos: Vector3) -> String:
	var problem := superweapon_problem(b)
	if problem != "":
		return problem
	var sw := superweapon_of(b)
	if map:
		pos.y = map.height_at(pos.x, pos.z)
	b.sw_charge = 0.0
	b.player.powers_used += 1
	var dir := Vector3(pos.x - b.global_position.x, 0, pos.z - b.global_position.z)
	dir = dir.normalized() if dir.length() > 1.0 else Vector3.FORWARD
	_strikes.append({"at": sim_time + float(sw["delay"]), "player": b.player.id, "spec": sw.duplicate(true), "pos": pos, "dir": dir})
	for other in players:
		if other.is_enemy_of(b.player):
			send_alert(other, "superweapon_launch", pos)
	if record_events:
		events.append(["superweapon", b.player.id, b.entity_id, pos, float(sw["radius"]), float(sw["delay"])])
	_superweapon_effects(pos, float(sw["radius"]), float(sw["delay"]))
	superweapon_fired.emit(b.player, b, pos)
	return ""


## The target marker everyone sees until the strike lands (here and on network clients).
func _superweapon_effects(pos: Vector3, radius: float, delay: float) -> void:
	if effects:
		effects.pulse(pos, radius, Color(1.0, 0.2, 0.15))
		effects.marker(pos, radius, delay, Color(1.0, 0.25, 0.15))


# ------------------------------------------------------------------ save / load
# A save is the whole simulation as plain values (see SaveCodec). Loading it into a fresh session on the same
# map, with players made by players_from_state(), continues the match exactly where it was saved. Effects,
# ground marks, sound, selection and the camera are not part of it.

func save_state() -> Dictionary:
	var ents := []
	for list in [entities, dying]:
		for e in list:
			if not is_instance_valid(e):
				continue
			var d: Dictionary = e.save_state(self)
			d["kind"] = "unit" if e is Unit else "building"
			d["def"] = e.def_id
			d["id"] = e.entity_id
			d["player"] = e.player.id if e.player else -1
			d["alive"] = list == entities
			ents.append(d)
	var shots := []
	for p in projectiles:
		if is_instance_valid(p):
			shots.append(p.save_state(self))
	var pending := []
	for entry in _pending_free_units:
		if is_instance_valid(entry[0]):
			pending.append([entry[0].entity_id, entry[1]])
	# Godot keeps a node's rotation and scale next to its transform; which one is current depends on what was
	# written last, and reading angles back from a basis isn't exact. Re-set every transform so that from now
	# on the original and a loaded copy both read angles from the same basis (changes nothing visible).
	_normalize_transforms()
	if record_commands and not replaying:
		command_log.append({"type": "_normalize", "tick": tick})   # a replay does the same at this point
	var state := SaveCodec.pack(self, SAVE_FIELDS, self)
	state.merge({
		"version": SAVE_VERSION,
		"map": map.scene_file_path if map else "",
		"rng": [rng.seed, rng.state],
		"players": players.map(func(p: Player): return p.save_state()),
		"oil": oil_fields.map(func(f: OilField): return [f.amount, f._phase]),
		"entities": ents,
		"projectiles": shots,
		"ais": ais.map(func(ai: AIPlayer): return ai.save_state(self)),
		"mission": mission.save_state() if mission else {},
		"fog": fog.save_state() if fog else {},
		"pending_free_units": pending,
	})
	return state


func _normalize_transforms() -> void:
	for list in [entities, dying]:
		for e in list:
			if is_instance_valid(e):
				e.transform = e.transform
				if e.model:
					e.model.transform = e.model.transform


## The players of a save, to pass to setup() before load_state().
static func players_from_state(state: Dictionary) -> Array[Player]:
	var out: Array[Player] = []
	for d in state["players"]:
		out.append(Player.from_state(d))
	return out


## Restore a save into this session, which must be freshly set up on the save's map with players_from_state().
## Waits until the navigation mesh has the buildings cut out of it.
func load_state(state: Dictionary) -> void:
	if int(state.get("version", 0)) != SAVE_VERSION:
		push_error("GameSession: save version %s is not %d" % [state.get("version"), SAVE_VERSION])
		return
	_loading = true
	rng.seed = state["rng"][0]
	rng.state = state["rng"][1]
	for i in mini(oil_fields.size(), state["oil"].size()):
		oil_fields[i].amount = state["oil"][i][0]
		oil_fields[i]._phase = state["oil"][i][1]
	# every entity first (same ids, same order), then their state, so references between them resolve
	var made := []
	for d in state["entities"]:
		made.append(_restore_entity(d))
	for i in made.size():
		if made[i]:
			made[i].load_state(state["entities"][i], self)
	for d in state["projectiles"]:
		var p := Projectile.new()
		p.load_state(d, self)
		add_child(p)
		p.reset_physics_interpolation()
		projectiles.append(p)
	for d in state["ais"]:
		var owner := player_by_id(d["player"])
		if owner and not replica:
			add_ai(owner, d["difficulty"]).load_state(d, self)
	for d in state["players"]:
		_apply_player(d)
	if not state.get("fog", {}).is_empty():
		if fog == null:
			enable_fog()
		fog.load_state(state["fog"], self)
	if mission and not state.get("mission", {}).is_empty():
		mission.load_state(state["mission"])
	_pending_free_units.clear()
	for entry in state["pending_free_units"]:
		var b := entity(entry[0])
		if b:
			_pending_free_units.append([b, entry[1]])
	SaveCodec.unpack(self, state, SAVE_FIELDS, self)
	for p in players:
		p.money_changed.emit(p)
	if map:
		await map.set_obstructions(_building_footprints())
	navigation_pending = false
	_loading = false


func _restore_entity(d: Dictionary) -> Entity:
	var is_unit: bool = d["kind"] == "unit"
	var def := GameData.unit(d["def"]) if is_unit else GameData.building(d["def"])
	if def.is_empty():
		push_error("GameSession: unknown %s '%s' in save" % [d["kind"], d["def"]])
		return null
	var e: Entity = Unit.new() if is_unit else Building.new()
	e.setup(def, player_by_id(d["player"]))
	e.session = self
	e.map = map
	if not is_unit:
		e.is_complete = d["is_complete"]
		e.build_progress = d["build_progress"]
	add_child(e)
	e.transform = d["transform"]
	_register(e, d["id"], d["alive"])
	return e


# ------------------------------------------------------------------ replays (Module 24)

## Start recording a replay from the current state. Call between steps, once the navigation has the
## buildings in it (see settle_navigation), e.g. right after the start units are placed.
func begin_recording() -> void:
	command_log.clear()
	sync.clear()
	record_commands = true
	replay_start = save_state()
	command_log.clear()          # (save_state logs a "_normalize"; the start state is already normalized)


## Cut every building out of the navigation now and wait until the server uses it.
func settle_navigation() -> void:
	if map == null:
		return
	_obstructions_dirty = false
	navigation_pending = true
	await map.set_obstructions(_building_footprints())
	navigation_pending = false


## The replay of this game so far (see SaveFiles for how it is stored). `setup` is the match (Game.game_setup).
func make_replay(setup: Dictionary) -> Dictionary:
	return {"version": REPLAY_VERSION, "save_version": SAVE_VERSION, "setup": setup, "start": replay_start,
		"commands": command_log.duplicate(true), "sync": sync.duplicate(), "end_tick": tick, "winner_team": winner_team}


## A checksum of what matters in the game: every entity's id, place, health, order and every player's money.
func sync_hash() -> int:
	var h := [tick, projectiles.size()]
	for e in entities:
		h.append_array([e.entity_id, snappedf(e.position.x, 0.001), snappedf(e.position.z, 0.001), snappedf(e.health, 0.01)])
	for p in players:
		h.append_array([p.money, p.defeated])
	return hash(h)


func _sync_check() -> void:
	if replaying:
		var want: Variant = replay["sync"].get(tick)
		if want != null and want != sync_hash() and replay_desync_tick < 0:
			replay_desync_tick = tick
			push_warning("GameSession: replay out of sync at tick %d" % tick)
			replay_desynced.emit(tick)
	elif not replay_start.is_empty():
		sync[tick] = sync_hash()


## The players of a replay, to pass to setup() before start_replay().
static func players_from_replay(r: Dictionary) -> Array[Player]:
	return players_from_state(r["start"])


## Play a replay in this session, freshly set up on the replay's map with players_from_replay(). Loads the
## start state (without computer players: their commands are in the replay) and then steps on its own.
func start_replay(r: Dictionary) -> void:
	var start: Dictionary = r["start"].duplicate()
	start["ais"] = []
	replay = r
	replaying = true
	_replay_index = 0
	replay_desync_tick = -1
	record_commands = true       # (so a test can compare the commands applied with the recorded ones)
	command_log.clear()
	await load_state(start)


## Apply the replay's commands for this point: before a step (`in_step` false) the ones the interface or
## network issued between steps, inside it the ones computer players issued.
func _feed(in_step: bool) -> void:
	var cmds: Array = replay["commands"]
	_feeding = true
	while _replay_index < cmds.size():
		var c: Dictionary = cmds[_replay_index]
		if int(c["tick"]) != tick or bool(c.get("in_step", false)) != in_step:
			if int(c["tick"]) < tick:
				_replay_index += 1      # (missed: can't happen with an intact replay)
				continue
			break
		_replay_index += 1
		if c["type"] == "_normalize":
			_normalize_transforms()
		else:
			var cmd := c.duplicate()
			cmd.erase("tick")
			cmd.erase("in_step")
			issue(cmd)
	_feeding = false


# ------------------------------------------------------------------ Rebels (Module 27): hijacking, tunnels, income

func has_entity(e: Entity) -> bool:
	return e in entities


## Take an entity out of the game without it dying (no wreck, no losses counted): it went into a tunnel or
## was taken over. Network clients see it as gone.
func remove_quietly(e: Entity) -> void:
	if e in entities:
		entities.erase(e)
		entity_removed.emit(e)
	if e is Building:
		_obstructions_dirty = true
	e.queue_free()


## Whether `u` can take over `t`: an enemy ground vehicle, alive, that isn't a building.
func can_hijack(u: Unit, t: Entity) -> bool:
	return u != null and u.has_ability("hijack") and t is Unit and t.is_alive() and t.player != null \
			and t.player.is_enemy_of(u.player) and not t.is_infantry() and not t.is_flying()


## The hijacker climbs in: the vehicle changes sides (same health, rank and spot) and the hijacker is used up.
func hijack(u: Unit, t: Unit) -> Unit:
	if not can_hijack(u, t) or replica:
		return null
	var victim := t.player
	var stolen := spawn_unit(t.def_id, u.player, t.global_position, t.rotation.y)
	if stolen == null:
		return null
	stolen.global_position = t.global_position
	stolen.health = t.health
	stolen.xp = t.xp
	stolen.set_rank(t.rank)
	stolen.give_order(Order.make(Order.Type.STOP))
	victim.units_lost += 1
	u.player.units_killed += 1
	_add_command_value(u.player, float(t.def.get("cost", 0)))
	send_alert(victim, "vehicle_stolen", t.global_position)
	send_alert(u.player, "vehicle_hijacked", t.global_position)
	remove_quietly(t)
	remove_quietly(u)
	return stolen


func is_tunnel(b: Entity) -> bool:
	return b is Building and b.def.get("tunnel", false)


func tunnels_of(p: Player) -> Array[Building]:
	var out: Array[Building] = []
	for b in buildings_of(p, "", true):
		if is_tunnel(b):
			out.append(b)
	return out


func tunnel_capacity() -> int:
	return int(GameData.rule("rebels.tunnel_capacity", 10))


## Whether `u` can go into tunnel `b`: an own, finished tunnel with room; ground units only.
func can_enter(u: Unit, b: Entity) -> bool:
	return u != null and is_tunnel(b) and b.is_alive() and b.is_complete and b.player == u.player \
			and not u.is_flying() and u.player.tunnel.size() < tunnel_capacity()


## The unit goes into its player's tunnel network: kept as [unit id, health fraction, xp, rank], out of the game
## until the player unloads any of their tunnels.
func enter_tunnel(u: Unit, b: Building) -> bool:
	if not can_enter(u, b) or replica:
		return false
	u.player.tunnel.append([u.def_id, u.health / u.max_health, u.xp, u.rank])
	remove_quietly(u)
	return true


## Everyone in the network comes out at `b`. Returns the units.
func unload_tunnel(b: Building) -> Array[Unit]:
	var out: Array[Unit] = []
	if not is_tunnel(b) or not b.is_alive() or not b.is_complete:
		return out
	var p := b.player
	var front := b.part_position("Exit")
	var exit := map.closest_walkable(front + (front - b.global_position).normalized() * 3.0) if map else front
	for i in p.tunnel.size():
		var rec: Array = p.tunnel[i]
		# spread out in a ring in front of the exit
		var ring := Vector3.ZERO if i == 0 else Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * (1.5 + 0.35 * i)
		var spot := map.closest_walkable(exit + ring) if map else exit + ring
		var u := spawn_unit(rec[0], p, spot, b.rotation.y)
		if u == null:
			continue
		u.health = maxf(u.max_health * float(rec[1]), 1.0)
		u.xp = float(rec[2])
		u.set_rank(int(rec[3]))
		out.append(u)
	p.tunnel = []
	return out


func _check_rebels(delta: float) -> void:
	_rebel_check -= delta
	if _rebel_check > 0.0 or replica:
		return
	_rebel_check += 1.0
	var heal_rate := float(GameData.rule("rebels.tunnel_heal_per_second", 0.05))
	for p in players:
		var income := 0
		var tunnels := 0
		for b in buildings_of(p, "", true):
			income += int(b.def.get("income", 0))
			if is_tunnel(b):
				tunnels += 1
		if income > 0 and not p.defeated:
			p.earn(income, false)
		if p.tunnel.is_empty():
			continue
		if tunnels == 0:
			# the last tunnel is gone: whoever was inside is lost
			p.units_lost += p.tunnel.size()
			p.tunnel = []
			continue
		var healed := []
		for rec in p.tunnel:
			healed.append([rec[0], minf(float(rec[1]) + heal_rate, 1.0), rec[2], rec[3]])
		p.tunnel = healed


# ------------------------------------------------------------------ network (Module 20, see NetSync)

## Host: what changed since the last call, for network clients. `cache` remembers what was sent (one per
## stream of news); new entities are sent whole, then only the values that changed.
## Turn on fog of war (Module 31) for every team in the game.
func enable_fog() -> void:
	var teams := []
	for p in players:
		if not p.team in teams:
			teams.append(p.team)
	fog = FogOfWar.new(map.get_bounds() if map else Rect2(-100, -100, 200, 200), teams)
	fog.update(self)


## A full game (save_state) for a network client on `team`: without what that team doesn't know.
func state_for_team(team: int) -> Dictionary:
	var state := save_state()
	if fog == null or team < 0:
		return state
	state["entities"] = state["entities"].filter(func(d): return _knows_saved(team, d))
	state["projectiles"] = []
	return state


func _knows_saved(team: int, d: Dictionary) -> bool:
	var e := entity(int(d["id"]))
	return e == null or fog.knows(team, e)


## The news for network clients since `cache` was last used. With fog of war, `team` limits it to what that
## team knows: things it can't see are sent as gone (and in full again when they are seen), and so are
## shots it can't see either end of. `keep_events` leaves `events` for the next team's news.
func net_delta(cache: Dictionary, team := -1, keep_events := false) -> Dictionary:
	var sent: Dictionary = cache.get_or_add("e", {})
	var ents := {}
	var seen := {}
	for list in [entities, dying]:
		for e in list:
			if not is_instance_valid(e) or e.entity_id <= 0:
				continue
			if team >= 0 and fog and not fog.knows(team, e):
				continue
			var id: int = e.entity_id
			seen[id] = true
			var cur: Dictionary = e.net_state(self)
			var prev: Dictionary = sent.get(id, {})
			if prev.is_empty():
				cur["k"] = "unit" if e is Unit else "building"
				cur["d"] = e.def_id
				cur["p"] = e.player.id if e.player else -1
				sent[id] = cur
				ents[id] = cur.duplicate()
				continue
			var changed := {}
			for k in cur:
				if not prev.has(k) or prev[k] != cur[k]:
					changed[k] = cur[k]
					prev[k] = cur[k]
			if not changed.is_empty():
				ents[id] = changed
	var gone := []
	for id in sent.keys():
		if not seen.has(id):
			gone.append(id)
			sent.erase(id)
	var sent_players: Dictionary = cache.get_or_add("p", {})
	var pl := {}
	for p in players:
		var cur := p.save_state()
		var prev: Dictionary = sent_players.get(p.id, {})
		var changed := {}
		for k in cur:
			if not prev.has(k) or prev[k] != cur[k]:
				changed[k] = cur[k]
		if not changed.is_empty():
			changed["id"] = p.id
			pl[p.id] = changed
			sent_players[p.id] = cur
	var oil := oil_fields.map(func(f: OilField): return f.amount)
	var evs := events
	if team >= 0 and fog:
		evs = events.filter(func(ev): return ev[0] != "shot" or fog.sees(team, ev[4]) or fog.sees(team, ev[5]))
	var d := {"tick": tick, "time": sim_time, "e": ents, "gone": gone, "p": pl, "ev": evs,
		"over": [is_over, winner_team]}
	if oil != cache.get("oil", []):
		d["oil"] = oil
		cache["oil"] = oil
	if not keep_events:
		events = []
	return d


## Network client: apply news from the host.
func apply_net_delta(d: Dictionary) -> void:
	tick = d["tick"]
	sim_time = d["time"]
	var ents: Dictionary = d["e"]
	for id in ents:
		if entity(id) == null and ents[id].has("k"):
			_net_create(id, ents[id])
	for id in ents:
		var e := entity(id)
		if e:
			e.apply_net_state(ents[id], self)
	for id in d["gone"]:
		var e := entity(id)
		if e:
			e.queue_free()
	for pid in d["p"]:
		_apply_player(d["p"][pid])
	if d.has("oil"):
		for i in mini(oil_fields.size(), d["oil"].size()):
			oil_fields[i].amount = d["oil"][i]
	for ev in d["ev"]:
		_apply_event(ev)
	if d["over"][0] and not is_over:
		is_over = true
		winner_team = d["over"][1]
		game_over.emit(winner_team)
	if fog:
		fog.update(self)     # (a client works out its own fog from what it has been sent)


## A player's saved values from the host (never who is at this computer).


func _apply_player(d: Dictionary) -> void:
	var p := player_by_id(d["id"])
	if p == null:
		return
	var money := p.money
	for f in Player.SAVE_FIELDS:
		if d.has(f) and f != "is_local":
			p.set(f, d[f].duplicate(true) if (d[f] is Dictionary or d[f] is Array) else d[f])
	if p.money != money:
		p.money_changed.emit(p)


func _net_create(id: int, d: Dictionary) -> Entity:
	var is_unit: bool = d["k"] == "unit"
	var def := GameData.unit(d["d"]) if is_unit else GameData.building(d["d"])
	if def.is_empty():
		push_error("GameSession: unknown %s '%s' from the host" % [d["k"], d["d"]])
		return null
	var e: Entity = Unit.new() if is_unit else Building.new()
	e.setup(def, player_by_id(d["p"]))
	e.session = self
	e.map = map
	if not is_unit:
		e.is_complete = d.get("is_complete", true)
		e.build_progress = d.get("build_progress", 1.0)
		_obstructions_dirty = true
	add_child(e)
	e.set_net_pose(d["pose"], true)
	_register(e, id)
	return e


func _apply_event(ev: Array) -> void:
	match String(ev[0]):
		"shot":
			var w := Weapon.new(ev[1])
			var shooter := entity(ev[2])
			var p := Projectile.new()
			var owner: Player = shooter.player if shooter else (player_by_id(ev[7]) if ev.size() > 7 else null)
			p.setup(w, owner, ev[4], entity(ev[3]), ev[5], map, ev[6])
			p.shooter = shooter
			add_child(p)
			projectiles.append(p)
			shot_fired.emit(w, ev[4])
			_muzzle_effects(w, p, ev[4])
			if shooter is Unit:
				shooter.on_fired(w)
		"alert":
			var p := player_by_id(ev[1])
			if p:
				alert.emit(p, ev[2], ALERT_TEXT.get(ev[2], ev[2]), ev[3])
		"power":
			_power_effects(ev[2], ev[3])
		"superweapon":
			_superweapon_effects(ev[3], float(ev[4]), float(ev[5]))
			var b := entity(ev[2]) as Building
			var p := player_by_id(ev[1])
			if b and p:
				superweapon_fired.emit(p, b, ev[3])
		"defeated":
			var p := player_by_id(ev[1])
			if p:
				p.defeated = true
				player_defeated.emit(p)
		"mission":
			if mission:
				mission.apply_event(ev.slice(1))


## Network client: one tick of the parts that are only for show (animation, wrecks, shots in flight).
func view_step(delta: float) -> void:
	sim_time += delta
	for list in [entities, dying]:
		for e in list.duplicate():
			if is_instance_valid(e):
				e.view_tick(delta)
	for p in projectiles.duplicate():
		if p.tick(delta):
			projectiles.erase(p)
			impact.emit(p.kind, p.splash, p.aim_point)
			_impact_effects(p)
			p.queue_free()
	for f in oil_fields:
		f.animate(delta)
	if _obstructions_dirty and map and map.is_navigation_ready:
		_obstructions_dirty = false
		navigation_pending = true
		map.set_obstructions(_building_footprints())


## Network client: draw units between the host's last two reports.
func _process(_delta: float) -> void:
	if not replica:
		return
	var now := Time.get_ticks_msec() / 1000.0
	for e in entities:
		if e.net_time >= 0.0:
			e.show_net_pose(clampf((now - e.net_time) / NET_INTERVAL, 0.0, 1.0))


## Network client: check a command here (so the interface can say what's wrong at once) and send it to the
## host. Returns what issue() would: "" or a problem for train, true for place, otherwise true.
func _issue_remote(p: Player, cmd: Dictionary) -> Variant:
	var result: Variant = true
	match String(cmd.get("type", "")):
		"train":
			var b := _own_building(p, cmd.get("building", 0))
			result = production_problem(b, String(cmd.get("unit", ""))) if b else "Not your building"
			if result != "":
				return result
		"power":
			result = power_problem(p, String(cmd.get("power", "")))
			if result != "":
				return result
		"place":
			var builder := entity(int(cmd.get("builder", 0))) as Unit
			if builder == null or builder.player != p:
				return null
			var bid := String(cmd.get("building", ""))
			if build_problem(p, bid) != "" or placement_problem(bid, cmd["pos"], float(cmd.get("yaw", 0.0))) != "":
				return null
	if command_sink.is_valid():
		command_sink.call(cmd)
	if record_commands:
		var logged := cmd.duplicate(true)
		logged["tick"] = tick
		command_log.append(logged)
	return result


func entity(id: int) -> Entity:
	var e: Entity = _by_id.get(id)
	return e if is_instance_valid(e) else null


func player_by_id(id: int) -> Player:
	for p in players:
		if p.id == id:
			return p
	return null


## Apply a command (see Command) for its player and record it. Entities the player doesn't own, or that are
## gone, are skipped. Returns what the command's type returns (see Command), or null if it was refused.
func issue(cmd: Dictionary) -> Variant:
	if cmd.get("type", "") == "mission":
		return _issue_mission(cmd)
	var p := player_by_id(int(cmd.get("player", -1)))
	if p == null or p.defeated or is_over:
		return null
	if replica:
		return _issue_remote(p, cmd)
	if replaying and not _feeding:
		return null              # a replay plays only its own commands
	var result: Variant = null
	match String(cmd.get("type", "")):
		"order":
			result = _cmd_order(p, cmd)
		"rally":
			var b := _own_building(p, cmd.get("building", 0))
			if b:
				b.rally_point = cmd["pos"]
				result = true
		"train":
			var b := _own_building(p, cmd.get("building", 0))
			result = queue_unit(b, String(cmd.get("unit", ""))) if b else "Not your building"
		"cancel":
			var b := _own_building(p, cmd.get("building", 0))
			result = cancel_unit(b, int(cmd.get("index", -1))) if b else false
		"place":
			var builder := entity(int(cmd.get("builder", 0))) as Unit
			if builder and builder.player == p and builder.is_alive():
				result = place_building(builder, String(cmd.get("building", "")), cmd["pos"], float(cmd.get("yaw", 0.0)))
		"sell":
			var b := _own_building(p, cmd.get("building", 0))
			result = sell(b) if b else 0
		"power":
			result = use_power(p, String(cmd.get("power", "")), cmd.get("pos", Vector3.ZERO))
		"unload":
			var b := _own_building(p, cmd.get("building", 0))
			result = unload_tunnel(b).size() if b else 0
		"superweapon":
			var b := _own_building(p, cmd.get("building", 0))
			result = fire_superweapon(b, cmd.get("pos", Vector3.ZERO)) if b else "Not your building"
		_:
			push_error("GameSession: unknown command '%s'" % cmd.get("type", ""))
			return null
	if record_commands:
		var logged := cmd.duplicate(true)
		logged["tick"] = tick
		if _in_step:
			logged["in_step"] = true
		command_log.append(logged)
	return result


## A mission action (Module 29): applied by the mission, logged like any command.
func _issue_mission(cmd: Dictionary) -> Variant:
	if mission == null or is_over or replica or (replaying and not _feeding):
		return null
	var result := mission.apply(cmd["action"])
	if record_commands:
		var logged := cmd.duplicate(true)
		logged["tick"] = tick
		if _in_step:
			logged["in_step"] = true
		command_log.append(logged)
	return result


## End the game now with this team winning (missions). -1: nobody wins.
func finish(team: int) -> void:
	if is_over:
		return
	is_over = true
	winner_team = team
	for p in players:
		if p.team != team and not p.defeated:
			p.defeated = true
	if record_events:
		events.append(["over", winner_team])
	game_over.emit(winner_team)


func _own_building(p: Player, id: Variant) -> Building:
	var b := entity(int(id)) as Building
	return b if (b and b.player == p and b.is_alive()) else null


func _cmd_order(p: Player, cmd: Dictionary) -> bool:
	var points: Array = cmd.get("points", [])
	var ids: Array = cmd.get("units", [])
	var target := entity(int(cmd.get("target", 0)))
	var type := int(cmd.get("order", Order.Type.NONE)) as Order.Type
	if type in [Order.Type.ATTACK, Order.Type.REPAIR, Order.Type.BUILD, Order.Type.HIJACK, Order.Type.ENTER] and target == null:
		return false
	var any := false
	for i in ids.size():
		var u := entity(int(ids[i])) as Unit
		if u == null or u.player != p or not u.is_alive():
			continue
		var point: Vector3 = Vector3.ZERO
		if points.size() == ids.size():
			point = points[i]
		elif not points.is_empty():
			point = points[0]
		u.give_order(Order.make(type, point, target))
		any = true
	return any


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
	if mission and not mission.allows(b.player, unit_id):
		return "Not available in this mission"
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
