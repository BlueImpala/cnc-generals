class_name Projectile
extends Node3D
## A shot in flight, stepped by GameSession.step().
##   Homing (bullets, direct-fire shells, missiles, flame): fly at the target and hit it.
##   Ballistic (rockets, artillery shells): fly an arc to a ground point and explode there (splash).
## Damage is applied by the session when the projectile lands (GameSession.resolve_hit).

static var _meshes := {}
static var _materials := {}

var kind := "bullet"
var weapon_id := ""
var damage_type := "bullet"
var damage := 0.0
var splash := 0.0
var speed := 50.0
var owner_player: Player
var shooter: Node3D         # who fired (may be freed before the shot lands)
var target: Entity          # homing target (null for ballistic shots)
var aim_point := Vector3.ZERO
var homing := true
var done := false

var _start := Vector3.ZERO
var _arc := 0.0
var _flight_time := 1.0
var _t := 0.0


## `point` is where the target was when fired. Ballistic shots land on the ground there (plus `scatter`).
func setup(weapon: Weapon, player: Player, from: Vector3, p_target: Entity, point: Vector3, map: GameMap, scatter := Vector2.ZERO) -> void:
	kind = weapon.projectile
	weapon_id = weapon.id
	damage_type = weapon.def.get("type", "bullet")
	damage = float(weapon.def.get("damage", 0.0))
	splash = weapon.splash
	speed = maxf(float(weapon.def.get("projectile_speed", 50.0)), 1.0)
	owner_player = player
	_start = from
	homing = not (kind == "rocket" or (kind == "shell" and weapon.min_range > 0.0))
	if homing:
		target = p_target
		aim_point = point
	else:
		aim_point = point + Vector3(scatter.x, 0, scatter.y)
		if map:
			aim_point.y = map.height_at(aim_point.x, aim_point.z)
		var dist := Vector2(aim_point.x - from.x, aim_point.z - from.z).length()
		_flight_time = maxf(dist / speed, 0.2)
		_arc = (dist * 0.35 + 2.0) if kind == "shell" else (dist * 0.2 + 1.0)
	position = from
	_build_visual()


const SAVE_FIELDS := ["kind", "weapon_id", "damage_type", "damage", "splash", "speed", "owner_player", "shooter", "target",
	"aim_point", "homing", "done", "_start", "_arc", "_flight_time", "_t"]


func save_state(s: GameSession) -> Dictionary:
	var d := SaveCodec.pack(self, SAVE_FIELDS, s)
	d["transform"] = transform
	return d


## A shot from a save: call before adding it to the tree.
func load_state(d: Dictionary, s: GameSession) -> void:
	SaveCodec.unpack(self, d, SAVE_FIELDS, s)
	transform = d["transform"]
	_build_visual()


## Advance the shot. Returns true on the step it lands.
func tick(delta: float) -> bool:
	if done:
		return false
	if homing:
		if is_instance_valid(target) and target.is_alive():
			aim_point = target.center()
		var to := aim_point - position
		var step := speed * delta
		if to.length() <= step:
			position = aim_point
			done = true
			return true
		var dir := to.normalized()
		_orient(dir)
		position += dir * step
		return false
	_t += delta
	var s := clampf(_t / _flight_time, 0.0, 1.0)
	var p := _start.lerp(aim_point, s) + Vector3.UP * _arc * 4.0 * s * (1.0 - s)
	_orient(p - position)
	position = p
	if s >= 1.0:
		done = true
		return true
	return false


## Seconds left until it lands (ballistic) or an estimate (homing). For tests.
func time_left() -> float:
	if homing:
		return position.distance_to(aim_point) / speed
	return maxf(_flight_time - _t, 0.0)


func _orient(dir: Vector3) -> void:
	if dir.length_squared() < 1e-6:
		return
	var up := Vector3.UP if absf(dir.normalized().dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
	basis = Basis.looking_at(dir, up)


# ------------------------------------------------------------------ visuals

func _build_visual() -> void:
	var m := MeshInstance3D.new()
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	match kind:
		"bullet":
			m.mesh = _mesh("tracer")
			m.material_override = _glow_material("tracer", Color(1.0, 0.8, 0.35), 3.0)
		"shell":
			m.mesh = _mesh("shell")
			m.material_override = _glow_material("shell", Color(1.0, 0.7, 0.3), 2.5)
			var streak := MeshInstance3D.new()       # a glowing streak behind the shell
			streak.mesh = _mesh("streak")
			streak.material_override = _glow_material("streak", Color(1.0, 0.55, 0.2, 0.7), 2.0)
			streak.position = Vector3(0, 0, 0.7)
			streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(streak)
		"rocket", "missile":
			m.mesh = _mesh("rocket")
			m.material_override = _material("rocket", Color(0.9, 0.9, 0.85))
			var glow := MeshInstance3D.new()
			glow.mesh = _mesh("shell")
			glow.material_override = _glow_material("glow", Color(1.0, 0.6, 0.2), 3.0)
			glow.position = Vector3(0, 0, 0.45)
			add_child(glow)
		"flame":
			m.mesh = _mesh("flame")
			m.material_override = _material("flame", Color(1.0, 0.55, 0.15, 0.85))
	add_child(m)


static func _mesh(key: String) -> Mesh:
	if _meshes.has(key):
		return _meshes[key]
	var mesh: Mesh
	match key:
		"tracer":
			var b := BoxMesh.new()
			b.size = Vector3(0.05, 0.05, 2.2)
			mesh = b
		"streak":
			var st := BoxMesh.new()
			st.size = Vector3(0.09, 0.09, 1.3)
			mesh = st
		"shell":
			var s := SphereMesh.new()
			s.radius = 0.14
			s.height = 0.28
			s.radial_segments = 8
			s.rings = 4
			mesh = s
		"rocket":
			var c := CylinderMesh.new()
			c.top_radius = 0.07
			c.bottom_radius = 0.09
			c.height = 0.8
			c.radial_segments = 6
			mesh = c
		"flame":
			var f := SphereMesh.new()
			f.radius = 0.45
			f.height = 0.9
			f.radial_segments = 8
			f.rings = 4
			mesh = f
	_meshes[key] = mesh
	return mesh


static func _material(key: String, color: Color) -> StandardMaterial3D:
	if _materials.has(key):
		return _materials[key]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	if color.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_materials[key] = m
	return m


## Tracer glow (Module 23): colours brighter than white, so the glow pass makes them bloom on desktop;
## on the web (no HDR) they are simply bright.
static func _glow_material(key: String, color: Color, energy: float) -> ShaderMaterial:
	if _materials.has(key):
		return _materials[key]
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled%s;
uniform vec4 color : source_color;
uniform float energy = 3.0;
void fragment() { ALBEDO = color.rgb * energy; %s }
""" % [", blend_add, depth_draw_never" if color.a < 1.0 else "", "ALPHA = color.a;" if color.a < 1.0 else ""]
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("color", color)
	m.set_shader_parameter("energy", energy)
	_materials[key] = m
	return m


func _ready() -> void:
	# cylinders stand along Y; lay rockets along -Z (the looking_at forward axis)
	if kind in ["rocket", "missile"]:
		for c in get_children():
			if c is MeshInstance3D and c.mesh == _mesh("rocket"):
				c.rotation.x = PI * 0.5
