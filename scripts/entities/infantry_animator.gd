class_name InfantryAnimator
extends RefCounted
## Module 17: plays a soldier model's animation clips to match what the unit is doing.
##
## Presentation only: it reads the unit (state, velocity, target) and never changes it, so the simulation,
## saves and the network don't depend on it. It runs on the host and on network clients alike (Unit._animate).
## Clips come from the shared rig in tools/blender/infantry_rig.py:
##   idle, walk, run, aim (looping)   fire, throw (once, over aim)   die_1, die_2, die_3 (once, hold)

const LOOPING := ["idle", "walk", "run", "aim"]
const CLIPS := ["idle", "walk", "run", "aim", "fire", "throw", "die_1", "die_2", "die_3"]
const DEATHS := ["die_1", "die_2", "die_3"]
const BLEND := 0.15          # seconds to cross-fade between clips
const SHOT_BLEND := 0.04
const WALK_SPEED := 1.6      # m/s at which the clips play at normal speed (infantry_rig.py WALK_SPEED / RUN_SPEED)
const RUN_SPEED := 4.5
const RUN_ABOVE := 2.6       # moving faster than this (m/s) runs, slower walks
const MOVING_ABOVE := 0.3

var anim: AnimationPlayer
var clip := ""               # what is playing now
var _shot := ""              # fire / throw playing over the base clip


## The animator for a model with the rig's clips, or null (a model without them keeps the simple fall-over).
static func for_model(model: Node) -> InfantryAnimator:
	var found := model.find_children("*", "AnimationPlayer", true, false)
	if found.is_empty():
		return null
	var ap := found[0] as AnimationPlayer
	for c in CLIPS:
		if not ap.has_animation(c):
			push_warning("infantry model without the '%s' clip: %s" % [c, model.name])
			return null
	for c in LOOPING:
		ap.get_animation(c).loop_mode = Animation.LOOP_LINEAR
	var a := InfantryAnimator.new()
	a.anim = ap
	a._play("idle", 0.0)
	# start each soldier at a different point of its idle, so a squad doesn't breathe in step
	ap.seek(randf() * ap.get_animation("idle").length, true)
	return a


## The looping clip for what the unit is doing now (deaths are handled in update()).
static func base_clip(u: Unit) -> String:
	var v := Vector2(u.velocity.x, u.velocity.z).length()
	if v > MOVING_ABOVE:
		return "run" if v > RUN_ABOVE else "walk"
	if u.state == Unit.State.ATTACKING or (is_instance_valid(u.target) and u.target.is_alive() and u.in_fire_range(u.target)):
		return "aim"
	return "idle"


static func death_clip(u: Unit) -> String:
	return DEATHS[u.entity_id % DEATHS.size()]


func update(u: Unit) -> void:
	if u.state == Unit.State.DEAD:
		if not clip.begins_with("die_"):
			_shot = ""
			_play(death_clip(u), 0.08)
		return
	var base := base_clip(u)
	if _shot != "":
		# a shot or throw finishes unless the soldier starts moving
		if anim.is_playing() and anim.current_animation == _shot and (base == "aim" or base == "idle"):
			return
		_shot = ""
	if base != clip or not anim.is_playing():
		_play(base, BLEND)
	if base == "walk" or base == "run":
		var v := Vector2(u.velocity.x, u.velocity.z).length()
		anim.speed_scale = clampf(v / (WALK_SPEED if base == "walk" else RUN_SPEED), 0.5, 1.8)
	else:
		anim.speed_scale = 1.0


## The unit fired `weapon`: kick with the recoil clip (or throw, for weapons with "animation": "throw").
func fired(u: Unit, weapon: Weapon) -> void:
	if u.state == Unit.State.DEAD:
		return
	var name: String = weapon.def.get("animation", "fire")
	if base_clip(u) == "walk" or base_clip(u) == "run":
		return       # no recoil pose while running (turreted units only shoot on the move; soldiers stop)
	_shot = name
	anim.speed_scale = 1.0
	_play(name, SHOT_BLEND)
	anim.seek(0.0, true)


func _play(name: String, blend: float) -> void:
	clip = name
	anim.play(name, blend)
