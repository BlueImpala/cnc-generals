class_name VehicleMotion
extends RefCounted
## Module 18: what makes a ground vehicle look alive. Wheels turn and treads scroll with the ground it covers,
## the body rocks on its suspension (nose up when speeding up, down when braking, leaning in turns, small
## bumps on the move, a kick back when the gun fires), the gun recoils, the engine smokes and the wheels or
## tracks raise dust. Damage stages show as soot, smoke and fire (DamageLook).
##
## Presentation only. Shots leave from Unit.muzzle_position(), which ignores the sway and recoil, so the
## simulation plays the same with or without this.

const SPRING := 60.0          # suspension stiffness (1/s^2)
const DAMPING := 9.0          # suspension damping (1/s)
const PITCH_PER_ACCEL := 0.012    # rad of nose-up per m/s^2 of acceleration
const ROLL_PER_TURN := 0.02       # rad of lean per (rad/s * m/s) of turning
const BUMP := 0.006               # rad of random bumps at full speed
const RECOIL_DISTANCE := 0.3      # m the turret slides back on a shot
const RECOIL_RETURN := 2.5        # 1/s
const DUST_ABOVE := 1.2           # m/s

var unit: Unit
var parts: PartAnimator
var pitch := 0.0
var roll := 0.0
var recoil := 0.0
var damage: DamageLook
var _pitch_v := 0.0
var _roll_v := 0.0
var _last_speed := 0.0
var _last_yaw := 0.0
var _exhaust: CPUParticles3D
var _dust: CPUParticles3D
var _half_track := 1.0
var _bump_phase := 0.0
var _effects_ready := false


func _init(u: Unit, p: PartAnimator) -> void:
	unit = u
	parts = p
	_last_yaw = u.rotation.y
	_bump_phase = randf() * 10.0
	var b := ModelUtils.bounds(u.model)
	_half_track = maxf(b.size.x * 0.4, 0.5)
	var spots: Array[Vector3] = [Vector3(0, b.end.y * 0.8, b.position.z * 0.4)]
	damage = DamageLook.new(u.model, spots, clampf(u.radius * 0.6, 0.6, 1.4))


## Emitters need the unit in the tree with its session (created on the first update).
func _make_effects() -> void:
	_effects_ready = true
	var fx := unit._effects()
	if fx == null:
		return
	var b := ModelUtils.bounds(unit.model)
	_exhaust = fx.exhaust(unit.model, Vector3(b.end.x * 0.45, b.end.y * 0.75, b.position.z + 0.25))
	var color := unit.map.dust_color() if unit.map else Color(0.62, 0.52, 0.38)
	_dust = fx.dust(unit.model, Vector3(0, 0.15, b.position.z + 0.2), color, clampf(b.size.x / 2.4, 0.6, 1.6))


## Once a step or frame, after the unit has moved.
func update(delta: float) -> void:
	if delta <= 0.0:
		return
	if not _effects_ready:
		_make_effects()
	var forward := unit.global_transform.basis.z
	var speed := unit.velocity.dot(Vector3(forward.x, 0, forward.z).normalized())
	var yaw_rate := angle_difference(_last_yaw, unit.rotation.y) / delta
	_last_yaw = unit.rotation.y
	if parts:
		# tracks turning on the spot run in opposite directions
		parts.roll((speed - yaw_rate * _half_track) * delta, (speed + yaw_rate * _half_track) * delta)
	var accel := clampf((speed - _last_speed) / delta, -20.0, 20.0)
	_last_speed = speed
	var moving := clampf(absf(speed) / maxf(unit.speed, 1.0), 0.0, 1.0)
	_bump_phase += delta * (4.0 + 6.0 * moving)
	var bump := sin(_bump_phase * 2.3) * sin(_bump_phase * 0.7) * BUMP * moving
	var want_pitch := -accel * PITCH_PER_ACCEL + bump
	var want_roll := clampf(-yaw_rate * speed * ROLL_PER_TURN, -0.08, 0.08)
	_pitch_v += ((want_pitch - pitch) * SPRING - _pitch_v * DAMPING) * delta
	_roll_v += ((want_roll - roll) * SPRING - _roll_v * DAMPING) * delta
	pitch = clampf(pitch + _pitch_v * delta, -0.15, 0.15)
	roll = clampf(roll + _roll_v * delta, -0.12, 0.12)
	recoil = move_toward(recoil, 0.0, RECOIL_RETURN * RECOIL_DISTANCE * delta)
	if _exhaust:
		_exhaust.speed_scale = 0.7 + clampf(absf(accel) * 0.15, 0.0, 1.5)
	if _dust:
		_dust.emitting = absf(speed) > DUST_ABOVE
	damage.update(unit.health / maxf(unit.max_health, 1.0), unit._effects())


## Rotation added on top of the slope tilt (model space).
func sway() -> Basis:
	return Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, roll)


## The gun fired: the turret slides back and the body rocks.
func fired(weapon: Weapon) -> void:
	var heavy := weapon.projectile in ["shell", "rocket"]
	recoil = RECOIL_DISTANCE * (1.0 if heavy else 0.35)
	_pitch_v -= 1.2 if heavy else 0.3      # nose up: the shot pushes the vehicle back


## The unit died: stop the engine and dust (the wreck keeps its damage look).
func stop() -> void:
	for p in [_exhaust, _dust]:
		if p and is_instance_valid(p):
			p.emitting = false
