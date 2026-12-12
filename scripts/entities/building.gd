class_name Building
extends Entity
## A building: footprint on the map (blocks movement), power, and named parts (Exit, Dock, Radar).
## Construction progress, production queues and defenses are added in Module 10.

signal completed(building: Building)

var footprint := Vector2(8, 8)      # metres (x, z) before rotation
var role := ""                      # hq, power, production, refinery, defense
var power := 0                      # + produces, - uses (only while complete)
var is_complete := true
var build_progress := 1.0           # 0..1
var session: GameSession
var map: GameMap
var radar: Node3D

var _death_timer := -1.0


func setup(p_def: Dictionary, p_player: Player) -> void:
	super.setup(p_def, p_player)
	var fp: Array = def.get("footprint", [8, 8])
	footprint = Vector2(fp[0], fp[1])
	role = def.get("role", "")
	power = int(def.get("power", 0))


func _ready() -> void:
	super._ready()
	if model:
		radar = ModelUtils.part(model, "Radar")
	add_to_group("buildings")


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
	if radar and is_complete:
		radar.rotate_object_local(Vector3.UP, 1.5 * delta)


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
	var fx: Effects = session.effects if session else null
	if fx:
		var r := maxf(footprint.x, footprint.y)
		fx.explosion(center(), 1.0 + r * 0.12)
		for i in 3:
			var off := Vector3((i - 1) * footprint.x * 0.3, 0, ((i % 2) - 0.5) * footprint.y * 0.4)
			fx.explosion(global_position + off + Vector3(0, height * 0.4, 0), 0.8 + r * 0.06)
		fx.burning(self, Vector3(0, height * 0.5, 0), 4.0, r * 0.25)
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
