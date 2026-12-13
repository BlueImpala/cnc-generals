class_name Weapon
extends RefCounted
## One weapon mounted on a unit (or, in Module 10, a defense building). Tracks reload and bursts and
## asks the session to launch projectiles. Stats come from data/weapons.json.

var id := ""
var def: Dictionary
var max_range := 10.0
var min_range := 0.0
var reload := 1.0
var burst := 1
var burst_delay := 0.0
var splash := 0.0
var projectile := "bullet"

var cooldown := 0.0          # seconds until the next burst may start
var shots_fired := 0         # total, for tests and stats
var _burst_left := 0
var _burst_timer := 0.0
var _burst_target: Entity
var _burst_point := Vector3.ZERO


func _init(weapon_id: String) -> void:
	id = weapon_id
	def = GameData.weapon(weapon_id)
	max_range = float(def.get("range", 10.0))
	min_range = float(def.get("min_range", 0.0))
	reload = float(def.get("reload", 1.0))
	burst = int(def.get("burst", 1))
	burst_delay = float(def.get("burst_delay", 0.0))
	splash = float(def.get("splash", 0.0))
	projectile = def.get("projectile", "bullet")


## Can this weapon shoot at `target` at all (air/ground)?
const SAVE_FIELDS := ["cooldown", "shots_fired", "_burst_left", "_burst_timer", "_burst_target", "_burst_point"]


func save_state(s: GameSession) -> Dictionary:
	return SaveCodec.pack(self, SAVE_FIELDS, s)


func load_state(d: Dictionary, s: GameSession) -> void:
	SaveCodec.unpack(self, d, SAVE_FIELDS, s)


func can_hit(target: Entity) -> bool:
	return target != null and GameData.can_target(id, target.def)


func in_range(dist: float) -> bool:
	return dist <= max_range and dist >= min_range


## True while a burst is being fired.
func is_firing() -> bool:
	return _burst_left > 0


## Advance timers. Fires the remaining shots of a burst (at the burst's target, or where it was).
func tick(delta: float, shooter: Node3D, session: GameSession) -> void:
	cooldown = maxf(cooldown - delta, 0.0)
	if _burst_left > 0:
		_burst_timer -= delta
		while _burst_left > 0 and _burst_timer <= 0.0:
			_shoot(shooter, session)
			_burst_timer += burst_delay


## Start a burst at `target` if reloaded. Returns true if it fired.
func try_fire(target: Entity, shooter: Node3D, session: GameSession) -> bool:
	if cooldown > 0.0 or _burst_left > 0:
		return false
	_burst_target = target
	_burst_point = target.center()
	_burst_left = burst
	cooldown = reload * (shooter.reload_factor() if shooter.has_method("reload_factor") else 1.0)
	_burst_timer = 0.0
	_shoot(shooter, session)
	_burst_timer = burst_delay
	return true


func _shoot(shooter: Node3D, session: GameSession) -> void:
	_burst_left -= 1
	shots_fired += 1
	var target: Entity = _burst_target if (is_instance_valid(_burst_target) and _burst_target.is_alive()) else null
	if target:
		_burst_point = target.center()
	session.fire(self, shooter, target, _burst_point)
