class_name Building
extends Entity
## A building: footprint on the map (blocks movement), power, and named parts (Exit, Dock, Radar).
## Buildings are put up by Builders (construction progress), production buildings train units from a
## queue, and defenses shoot at enemies in range.

signal completed(building: Building)
signal queue_changed(building: Building)
signal unit_produced(building: Building, unit: Unit)

const QUEUE_LIMIT := 9
const START_HEALTH := 0.1         # fraction of max health a new construction site has
const DEFENSE_SCAN := 0.4

var footprint := Vector2(8, 8)      # metres (x, z) before rotation
var role := ""                      # hq, power, production, refinery, defense
var power := 0                      # + produces, - uses (only while complete)
var is_complete := true
var build_progress := 1.0           # 0..1
var session: GameSession
var map: GameMap
var radar: Node3D
var queue: Array[String] = []       # unit ids waiting to be trained; the first one is in progress
var queue_progress := 0.0           # 0..1 for queue[0]
var rally_point := Vector3.INF      # new units drive here
var weapons: Array[Weapon] = []     # defenses
var target: Entity
var turret: Node3D
var muzzle: Node3D
var sold := false
var parts: PartAnimator            # doors, fans, flags... (Module 18); presentation only
var damage: DamageLook             # soot, smoke and fire in three stages (Module 18)
var scaffold: MeshInstance3D       # while under construction
var _door_hold := 0.0              # seconds the door stays open after a unit came out

const BUILDING_SAVE_FIELDS := ["is_complete", "build_progress", "queue", "queue_progress", "rally_point", "target", "sold",
	"_death_timer", "_scan_timer", "_turret_yaw", "sw_charge"]

const BUILDING_NET_FIELDS := ["is_complete", "build_progress", "queue", "queue_progress", "rally_point", "target", "sold",
	"_turret_yaw", "sw_charge"]

var _death_timer := -1.0
var sw_charge := 0.0               # superweapons (Module 28): seconds charged since built or last fired
var _scan_timer := 0.0
var _turret_yaw := 0.0
var _turret_rest := Basis.IDENTITY


func setup(p_def: Dictionary, p_player: Player) -> void:
	super.setup(p_def, p_player)
	var fp: Array = def.get("footprint", [8, 8])
	footprint = Vector2(fp[0], fp[1])
	role = def.get("role", "")
	power = int(def.get("power", 0))
	weapons.clear()
	for wid in def.get("weapons", []):
		weapons.append(Weapon.new(wid))


func _ready() -> void:
	super._ready()
	if model:
		radar = ModelUtils.part(model, "Radar")
		muzzle = ModelUtils.part(model, "Muzzle")
		if def.get("turret", false):
			turret = ModelUtils.part(model, "Turret")
			if turret:
				_turret_rest = turret.transform.basis
	add_to_group("buildings")
	if model:
		parts = PartAnimator.for_model(model)
		var spots: Array[Vector3] = [Vector3(footprint.x * 0.2, height * 0.85, footprint.y * 0.15),
			Vector3(-footprint.x * 0.25, height * 0.7, -footprint.y * 0.2),
			Vector3(footprint.x * 0.05, height * 0.6, -footprint.y * 0.3)]
		damage = DamageLook.new(model, spots, clampf(maxf(footprint.x, footprint.y) / 6.0, 0.6, 2.2))
	_update_construction_look()


func save_state(s: GameSession) -> Dictionary:
	var d := super.save_state(s)
	d.merge(SaveCodec.pack(self, BUILDING_SAVE_FIELDS, s))
	d["weapons"] = weapons.map(func(w: Weapon): return w.save_state(s))
	if turret:
		d["turret"] = turret.transform
	return d


func load_state(d: Dictionary, s: GameSession) -> void:
	super.load_state(d, s)
	SaveCodec.unpack(self, d, BUILDING_SAVE_FIELDS, s)
	for i in mini(weapons.size(), d["weapons"].size()):
		weapons[i].load_state(d["weapons"][i], s)
	if turret and d.has("turret"):
		turret.transform = d["turret"]
	if _death_timer >= 0.0:
		_ring.visible = false
		_bar.visible = false
	else:
		_refresh_markers()


func net_state(s: GameSession) -> Dictionary:
	var d := super.net_state(s)
	d.merge(SaveCodec.pack(self, BUILDING_NET_FIELDS, s))
	d["alive_b"] = _death_timer < 0.0
	return d


func apply_net_state(d: Dictionary, s: GameSession) -> void:
	if _death_timer >= 0.0:
		return
	var was_complete := is_complete
	var queue_before := queue.duplicate()
	super.apply_net_state(d, s)
	SaveCodec.unpack(self, d, BUILDING_NET_FIELDS, s)
	_update_construction_look()
	if is_complete and not was_complete:
		completed.emit(self)
	if queue != queue_before:
		queue_changed.emit(self)
	if d.has("alive_b") and not d["alive_b"]:
		die()


## Network clients: the parts of a step that are only for show.
func view_tick(delta: float) -> void:
	if _death_timer >= 0.0:
		_tick_death(delta)
		return
	_animate(delta)
	if radar and is_complete:
		radar.rotate_object_local(Vector3.UP, 1.5 * delta)
	if turret:
		turret.transform.basis = Basis(Vector3.UP, _turret_yaw) * _turret_rest


func cost() -> int:
	return int(def.get("cost", 0))


func build_time() -> float:
	return maxf(float(def.get("build_time", 10.0)), 0.1)


func is_production() -> bool:
	return not GameData.units_built_at(def_id).is_empty()


func is_defense() -> bool:
	return not weapons.is_empty()


## Low power switches off defenses that use power.
func is_powered() -> bool:
	if power >= 0 or session == null or not GameData.rule("power.low_power_disables_defenses", true):
		return true
	return not session.is_low_power(player)


# ------------------------------------------------------------------ construction

## Turn this into a fresh construction site (Builders call add_build_progress()).
func start_construction() -> void:
	is_complete = false
	build_progress = 0.0
	health = maxf(max_health * START_HEALTH, 1.0)
	health_changed.emit(self)
	_update_construction_look()


## Builders call this every step they work. Health grows with progress. Returns true when it finishes.
func add_build_progress(amount: float) -> bool:
	if is_complete or not is_alive():
		return false
	var before := build_progress
	build_progress = minf(build_progress + amount, 1.0)
	heal(max_health * (1.0 - START_HEALTH) * (build_progress - before))
	_update_construction_look()
	if build_progress >= 1.0:
		if session:
			session.building_completed(self)
			session.send_alert(player, "construction_complete", global_position)
			player.buildings_built += 1
		else:
			is_complete = true
		_update_construction_look()
		return true
	return false


## Construction sites rise out of the ground inside scaffolding as they are built.
func _update_construction_look() -> void:
	if model:
		model.scale = Vector3(1.0, lerpf(0.08, 1.0, build_progress) if not is_complete else 1.0, 1.0)
	if not is_complete and scaffold == null and model and _death_timer < 0.0:
		var b := ModelUtils.bounds(model)
		scaffold = Scaffold.make(Vector2(b.size.x, b.size.z), height)
		scaffold.position = Vector3(b.get_center().x, 0, b.get_center().z)
		add_child(scaffold)
	elif is_complete and scaffold:
		scaffold.queue_free()
		scaffold = null


func _exit_tree() -> void:
	if damage:
		damage.release()


## The parts that are only for show, once a step (host) or frame (network clients).
func _animate(delta: float) -> void:
	if parts:
		var producing := not queue.is_empty()
		if producing and queue_progress > 0.8:
			_door_hold = 1.6
		_door_hold = maxf(_door_hold - delta, 0.0)
		var run := 0.0
		if is_complete:
			run = 1.0 if is_powered() else 0.3
		parts.tick(delta, run, producing and is_complete, _door_hold > 0.0)
	if damage and is_complete:
		damage.update(health / maxf(max_health, 1.0), session.effects if session else null)


# ------------------------------------------------------------------ production

func can_produce(unit_id: String) -> bool:
	return GameData.unit(unit_id).get("built_at", "") == def_id


## Add a unit to the queue (the session checks money and requirements; see GameSession.queue_unit).
func enqueue(unit_id: String) -> void:
	queue.append(unit_id)
	queue_changed.emit(self)


## Remove a queued unit (default: the last). Returns its id, or "".
func dequeue(index := -1) -> String:
	if queue.is_empty():
		return ""
	if index < 0 or index >= queue.size():
		index = queue.size() - 1
	var id := queue[index]
	queue.remove_at(index)
	if index == 0:
		queue_progress = 0.0
	queue_changed.emit(self)
	return id


func current_unit_time() -> float:
	return maxf(float(GameData.unit(queue[0]).get("build_time", 10.0)), 0.1) if not queue.is_empty() else 0.0


func _tick_production(delta: float) -> void:
	if queue.is_empty() or session == null:
		return
	var rate := 1.0
	if session.is_low_power(player):
		rate = float(GameData.rule("power.low_power_production_factor", 0.5))
	queue_progress += delta * rate / current_unit_time()
	if queue_progress >= 1.0:
		var id := queue[0]
		var u := session.produce_unit(self, id)
		if u == null:
			queue_progress = 1.0     # no room / error: try again next step
			return
		queue.remove_at(0)
		queue_progress = 0.0
		queue_changed.emit(self)
		unit_produced.emit(self, u)
		session.send_alert(player, "unit_ready", u.global_position)


# ------------------------------------------------------------------ defense

func muzzle_position() -> Vector3:
	if muzzle and muzzle.is_inside_tree():
		return muzzle.global_position
	return global_position + Vector3(0, height * 0.8, 0)


func attack_range() -> float:
	var r := 0.0
	for w in weapons:
		r = maxf(r, w.max_range)
	return r


func can_attack_target(t: Entity) -> bool:
	if t == null:
		return false
	for w in weapons:
		if w.can_hit(t) and GameData.damage_against(w.id, t.def.get("armor", "")) > 0.0:
			return true
	return false


func _in_fire_range(t: Entity) -> bool:
	var d := t.surface_distance(muzzle_position())
	for w in weapons:
		if w.can_hit(t) and w.in_range(d):
			return true
	return false


func _tick_defense(delta: float) -> void:
	for w in weapons:
		w.tick(delta, self, session)
	if not is_powered():
		target = null
		return
	if target and not (is_instance_valid(target) and target.is_alive() and _in_fire_range(target)):
		target = null
	_scan_timer -= delta
	if target == null and _scan_timer <= 0.0:
		_scan_timer = DEFENSE_SCAN
		var best_d := INF
		for e in session.entities:
			if e.player == null or not e.player.is_enemy_of(player) or not can_attack_target(e) \
					or (session.fog and not session.fog.sees(player.team, e.global_position)):
				continue
			var d := e.surface_distance(global_position) + (30.0 if e.is_building() else 0.0)
			if d < best_d and _in_fire_range(e):
				best_d = d
				target = e
	if target == null:
		return
	var aimed := true
	if turret:
		var to := target.global_position - global_position
		var want := angle_difference(rotation.y, atan2(to.x, to.z))
		_turret_yaw = rotate_toward(_turret_yaw, want, 2.5 * delta)
		turret.transform.basis = Basis(Vector3.UP, _turret_yaw) * _turret_rest
		aimed = absf(angle_difference(_turret_yaw, want)) < 0.12
	if aimed:
		var d := target.surface_distance(muzzle_position())
		for w in weapons:
			if w.can_hit(target) and w.in_range(d):
				w.try_fire(target, self, session)


func is_building() -> bool:
	return true


## Picking/ring radius: about the footprint's inner circle.
func _footprint_radius() -> float:
	return minf(footprint.x, footprint.y) * 0.5


## The footprint as a polygon on the ground (x/z), corners in order.
func footprint_polygon(grow := 0.0) -> PackedVector2Array:
	var hx := footprint.x * 0.5 + grow
	var hz := footprint.y * 0.5 + grow
	var out := PackedVector2Array()
	for c in [Vector2(-hx, -hz), Vector2(hx, -hz), Vector2(hx, hz), Vector2(-hx, hz)]:
		var r: Vector2 = c.rotated(-rotation.y)
		out.append(Vector2(global_position.x, global_position.z) + r)
	return out


## Distance from a point to the footprint's edge (0 inside). Weapons and builders measure to this.
func surface_distance(from: Vector3) -> float:
	var local := Vector2(from.x - global_position.x, from.z - global_position.z).rotated(rotation.y)
	var dx := maxf(absf(local.x) - footprint.x * 0.5, 0.0)
	var dz := maxf(absf(local.y) - footprint.y * 0.5, 0.0)
	return Vector2(dx, dz).length()


func contains_point(p: Vector3, grow := 0.0) -> bool:
	var local := Vector2(p.x - global_position.x, p.z - global_position.z).rotated(rotation.y)
	return absf(local.x) <= footprint.x * 0.5 + grow and absf(local.y) <= footprint.y * 0.5 + grow


## World position of a named empty (Exit, Dock), or the front edge if the model has none.
func part_position(part_name: String) -> Vector3:
	var p := ModelUtils.part(model, part_name) if model else null
	if p and p.is_inside_tree():
		return p.global_position
	return global_position + global_transform.basis.z * (footprint.y * 0.5 + 1.5)


## Where units come out of / trucks unload at: the reachable ground next to the part.
func approach_point(part_name: String, from: Vector3) -> Vector3:
	var p := part_position(part_name)
	if map:
		return session.reachable_point(from, p) if session else map.closest_walkable(p)
	return p


func power_output() -> int:
	return power if is_complete and is_alive() else 0


func tick(delta: float) -> void:
	if _death_timer >= 0.0:
		_tick_death(delta)
		return
	_animate(delta)
	if not is_complete:
		return
	if radar:
		radar.rotate_object_local(Vector3.UP, 1.5 * delta)
	if not queue.is_empty():
		_tick_production(delta)
	if not weapons.is_empty() and session:
		_tick_defense(delta)


# ------------------------------------------------------------------ death

func die() -> void:
	if _death_timer >= 0.0:
		return
	health = 0.0
	set_selected(false)
	set_hovered(false)
	_ring.visible = false
	_bar.visible = false
	_death_timer = 0.0
	if scaffold:
		scaffold.queue_free()
		scaffold = null
	var fx: Effects = session.effects if session else null
	if sold:
		if fx:
			fx.explosion(global_position + Vector3(0, 0.5, 0), 0.6)
	elif fx:
		var r := maxf(footprint.x, footprint.y)
		fx.explosion(center(), 1.0 + r * 0.12)
		for i in 3:
			var off := Vector3((i - 1) * footprint.x * 0.3, 0, ((i % 2) - 0.5) * footprint.y * 0.4)
			fx.explosion(global_position + off + Vector3(0, height * 0.4, 0), 0.8 + r * 0.06)
		fx.burning(self, Vector3(0, height * 0.5, 0), 4.0, r * 0.25)
		fx.scorch(global_position, r * 0.75, 1.0)
	died.emit(self)


func _refresh_markers() -> void:
	if _death_timer >= 0.0:
		return
	super._refresh_markers()


func _tick_death(delta: float) -> void:
	_death_timer += delta
	if model:
		model.position.y -= delta * height / 4.0
		model.rotation.z = lerpf(model.rotation.z, 0.06, delta)
	if _death_timer >= 4.0:
		queue_free()
