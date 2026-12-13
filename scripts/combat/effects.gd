class_name Effects
extends Node3D
## Visual effects: muzzle flashes, hit sparks, explosions, smoke and fire. Purely cosmetic: nothing in the
## simulation depends on them. Each effect frees itself when done. One instance lives in the session.

static var _materials := {}
static var _meshes := {}

## Set false in tests that don't need visuals (keeps the scene small).
var enabled := true
## Ground marks of the map (craters, scorch, stains, tracks); may be null.
var marks: GroundMarks
var spawned := 0      # total effects created, for tests


func _ready() -> void:
	name = "Effects"


# ------------------------------------------------------------------ public

func muzzle_flash(pos: Vector3, size := 1.0) -> void:
	if not enabled:
		return
	var m := _billboard("flash", Color(1.0, 0.85, 0.4), 0.6 * size)
	_add(m, pos, 0.07)
	if size >= 1.0:
		_light(pos, Color(1.0, 0.75, 0.4), 4.0 * size, 0.07)


## Small puff where a bullet lands.
func spark(pos: Vector3) -> void:
	if not enabled:
		return
	var p := _particles("spark", 6, 0.25, Color(1.0, 0.8, 0.4), Color(1.0, 0.5, 0.1, 0.0), 0.12, 3.0, 0.0)
	_add(p, pos, 0.5)
	var d := _particles("smoke", 3, 0.6, Color(0.55, 0.5, 0.42, 0.6), Color(0.55, 0.5, 0.42, 0.0), 0.35, 0.8, 0.6)
	_add(d, pos, 1.0)


## Fireball, sparks and a smoke cloud. `size` 1 = a tank shell.
func explosion(pos: Vector3, size := 1.0) -> void:
	if not enabled:
		return
	var fire := _particles("fire", int(18 * size) + 8, 0.55, Color(1.0, 0.85, 0.35), Color(0.75, 0.15, 0.02, 0.0),
		2.0 * size, 5.0 * size, 1.0)
	_add(fire, pos + Vector3(0, 0.4, 0), 0.9)
	var smoke := _particles("smoke", int(10 * size) + 5, 2.2, Color(0.18, 0.16, 0.15, 0.85), Color(0.35, 0.33, 0.3, 0.0),
		2.2 * size, 2.4 * size, 1.4)
	_add(smoke, pos + Vector3(0, 0.6, 0), 2.6)
	var debris := _particles("spark", int(10 * size), 0.7, Color(1.0, 0.7, 0.3), Color(0.3, 0.2, 0.1, 0.0),
		0.1, 7.0 * size, 0.0, -9.8)
	_add(debris, pos + Vector3(0, 0.3, 0), 1.0)
	var flash := _billboard("flash", Color(1.0, 0.8, 0.45), 3.5 * size)
	_add(flash, pos + Vector3(0, 0.8, 0), 0.12)
	_light(pos + Vector3(0, 1.5, 0), Color(1.0, 0.6, 0.3), 10.0 * size, 0.25)
	if marks:
		marks.crater(pos, size)


## An expanding ring on the ground (commander powers). `radius` in metres.
func pulse(pos: Vector3, radius: float, color: Color) -> void:
	if not enabled:
		return
	spawned += 1
	var ring := MeshInstance3D.new()
	ring.mesh = Entity._ring_mesh(maxf(radius, 1.0))
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = color
	ring.material_override = m
	add_child(ring)
	ring.global_position = pos + Vector3(0, 0.3, 0)
	ring.scale = Vector3(0.15, 1, 0.15)
	var tw := ring.create_tween()
	tw.tween_property(ring, "scale", Vector3.ONE, 0.6).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(m, "albedo_color:a", 0.0, 1.4)
	tw.tween_callback(ring.queue_free)


## Scorched ground (flame hits, burning buildings): a ground mark only. `radius` in metres.
func scorch(pos: Vector3, radius := 1.5, strength := 0.8) -> void:
	if enabled and marks:
		marks.scorch(pos, radius, strength)


## Oil and soot left by a burned-out vehicle: a ground mark only.
func stain(pos: Vector3, radius := 2.0) -> void:
	if enabled and marks:
		marks.stain(pos, radius)


## Track or tire prints of a moving vehicle: a ground mark only.
func track(a: Vector3, b: Vector3, gauge: float, width: float, tracked: bool) -> void:
	if enabled and marks:
		marks.track(a, b, gauge, width, tracked)


## Continuous fire and smoke on a wreck (attached to `parent`), for `seconds`.
func burning(parent: Node3D, offset: Vector3, seconds: float, size := 1.0) -> void:
	if not enabled:
		return
	var fire := _particles("fire", int(10 * size) + 4, 0.7, Color(1.0, 0.8, 0.35), Color(0.8, 0.2, 0.05, 0.0),
		0.45 * size, 1.2, 1.5, 0.0, false)
	var smoke := _particles("smoke", int(10 * size) + 4, 2.5, Color(0.12, 0.11, 0.1, 0.7), Color(0.3, 0.3, 0.3, 0.0),
		0.8 * size, 0.8, 2.5, 0.0, false)
	for p in [fire, smoke]:
		p.position = offset
		parent.add_child(p)
		spawned += 1
		_free_after(p, seconds)


## A trail of smoke behind a moving node (missiles, rockets, falling aircraft).
func smoke_trail(parent: Node3D, seconds: float, size := 1.0) -> void:
	if not enabled:
		return
	var smoke := _particles("smoke", 24, 0.9 * size, Color(0.85, 0.85, 0.85, 0.7), Color(0.6, 0.6, 0.6, 0.0),
		0.25 * size, 0.3, 0.4, 0.0, false)
	smoke.local_coords = false
	parent.add_child(smoke)
	spawned += 1
	_free_after(smoke, seconds)


# ------------------------------------------------------------------ emitters owned by units and buildings (Module 18)
# These keep running until their owner stops or frees them. They return null when effects are off.

## Engine exhaust: a thin stream of grey puffs (attached to `parent`, left behind as it moves).
func exhaust(parent: Node3D, offset: Vector3) -> CPUParticles3D:
	if not enabled:
		return null
	var p := _particles("smoke", 6, 1.1, Color(0.3, 0.3, 0.3, 0.45), Color(0.45, 0.45, 0.45, 0.0), 0.35, 0.6, 0.9,
		0.0, false)
	return _attach(p, parent, offset)


## Dust kicked up by wheels and tracks.
func dust(parent: Node3D, offset: Vector3, color: Color, size := 1.0) -> CPUParticles3D:
	if not enabled:
		return null
	var c := Color(color, 0.5)
	var p := _particles("smoke", 10, 1.4, c, Color(color, 0.0), 0.9 * size, 1.2, 0.5, 0.0, false)
	p.spread = 70.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.8 * size, 0.1, 0.3)
	p.emitting = false
	return _attach(p, parent, offset)


## A column of smoke, with fire when `fire` (damaged buildings and vehicles).
func damage_smoke(parent: Node3D, offset: Vector3, size: float, fire: bool) -> Node3D:
	if not enabled:
		return null
	var root := Node3D.new()
	root.name = "DamageSmoke"
	# grey smoke when damaged, thick black smoke over flames when badly damaged
	var start := Color(0.08, 0.07, 0.06, 0.85) if fire else Color(0.32, 0.31, 0.3, 0.7)
	var smoke := _particles("smoke", int(14 * size) + 6, 3.5, start, Color(0.4, 0.4, 0.4, 0.0),
		2.2 * size, 0.9, 2.0, 0.0, false)
	smoke.local_coords = false
	smoke.spread = 15.0
	root.add_child(smoke)
	if fire:
		var flames := _particles("fire", int(12 * size) + 6, 0.7, Color(1.0, 0.8, 0.35), Color(0.8, 0.2, 0.05, 0.0),
			1.2 * size, 1.2, 1.8, 0.0, false)
		flames.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		flames.emission_sphere_radius = 0.5 * size
		root.add_child(flames)
	return _attach(root, parent, offset)


func _attach(node: Node3D, parent: Node3D, offset: Vector3) -> Node3D:
	node.position = offset
	parent.add_child(node, true)
	spawned += 1
	return node


# ------------------------------------------------------------------ building blocks

func _add(node: Node3D, pos: Vector3, seconds: float) -> void:
	add_child(node)
	node.global_position = pos
	spawned += 1
	_free_after(node, seconds)


## Free `node` after `seconds` (a Timer child, so nothing is left dangling if the node goes first).
func _free_after(node: Node, seconds: float) -> void:
	var t := Timer.new()
	t.one_shot = true
	t.wait_time = seconds
	t.autostart = true
	t.timeout.connect(node.queue_free)
	node.add_child(t)


func _light(pos: Vector3, color: Color, energy: float, seconds: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = 4.0 + energy
	l.shadow_enabled = false
	_add(l, pos, seconds)
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 0.0, seconds)


func _billboard(kind: String, color: Color, size: float) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	m.mesh = q
	var mat := _material(kind).duplicate() as StandardMaterial3D
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_color = color
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m


func _particles(kind: String, amount: int, lifetime: float, start: Color, end: Color, size: float,
		velocity: float, rise: float, gravity := 0.0, one_shot := true) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = maxi(roundi(amount * Graphics.effects_scale), 1)
	p.lifetime = lifetime
	p.one_shot = one_shot
	p.explosiveness = 0.9 if one_shot else 0.0
	p.emitting = true
	p.mesh = _quad(kind)
	p.material_override = _material(kind)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.direction = Vector3.UP
	p.spread = 180.0 if one_shot else 25.0
	p.initial_velocity_min = velocity * 0.5
	p.initial_velocity_max = velocity
	p.gravity = Vector3(0, gravity + rise, 0)
	p.damping_min = velocity * 0.6
	p.damping_max = velocity * 1.0
	p.scale_amount_min = size * 0.7
	p.scale_amount_max = size * 1.3
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.6))
	curve.add_point(Vector2(1, 1.6 if kind == "smoke" else 0.4))
	p.scale_amount_curve = curve
	var ramp := Gradient.new()
	ramp.set_color(0, start)
	ramp.set_color(1, end)
	p.color_ramp = ramp
	return p


static func _quad(kind: String) -> QuadMesh:
	if not _meshes.has(kind):
		var q := QuadMesh.new()
		q.size = Vector2.ONE
		_meshes[kind] = q
	return _meshes[kind]


static func _material(kind: String) -> StandardMaterial3D:
	if _materials.has(kind):
		return _materials[kind]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = _soft_dot()
	if kind in ["flash", "spark"]:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD     # glow; fire and smoke are blended so they show on sand
	m.no_depth_test = false
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_materials[kind] = m
	return m


## A round, soft-edged white dot used by every particle.
static func _soft_dot() -> Texture2D:
	if _materials.has("_dot"):
		return _materials["_dot"]
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			var d := Vector2(x - 15.5, y - 15.5).length() / 15.5
			var a := clampf(1.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a * a))
	var tex := ImageTexture.create_from_image(img)
	_materials["_dot"] = tex
	return tex
