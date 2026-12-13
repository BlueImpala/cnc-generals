class_name Entity
extends Node3D
## Anything on the map that a player owns and can select: units now, buildings in Module 10.
## Handles the shared parts: data definition, owner, health, model with team color, selection ring and health bar.

signal died(entity: Entity)
signal health_changed(entity: Entity)

const RING_COLORS := {"own": Color(0.25, 1.0, 0.35), "ally": Color(0.3, 0.7, 1.0), "enemy": Color(1.0, 0.25, 0.2), "neutral": Color(1.0, 0.9, 0.3)}

static var _ring_meshes := {}      # radius (rounded) -> ArrayMesh
static var _ring_materials := {}   # relation -> material

var def: Dictionary = {}
var def_id := ""
var entity_id := 0         # stable id from the session (commands, saves and the network use it)
var player: Player
var health := 1.0
var max_health := 1.0
var radius := 1.0          # footprint radius for picking and the selection ring
var height := 2.0          # model height for picking and the health bar
var is_selected := false
var is_hovered := false
var model: Node3D
var last_attacker: Entity

var spotted_until := -1.0  # recon sweep (Module 26): takes spotted_factor x damage until this sim time
var spotted_factor := 1.0

const SAVE_FIELDS := ["health", "max_health", "last_attacker", "spotted_until", "spotted_factor"]
const NET_FIELDS := ["health", "max_health", "spotted_until"]   # what network clients need to show it (see NetSync)

## Network clients: where the host last said this entity is (x, y, z, yaw), and where it was drawn when that
## news came; GameSession draws it in between.
var net_from := Vector4.ZERO
var net_to := Vector4.ZERO
var net_time := -1.0

var _ring: MeshInstance3D
var _bar: MeshInstance3D
var _bar_material: ShaderMaterial


## Call before adding to the tree.
func setup(p_def: Dictionary, p_player: Player) -> void:
	def = p_def
	def_id = def.get("id", "")
	player = p_player
	max_health = float(def.get("health", 100.0))
	health = max_health
	name = "%s_%d" % [def_id, get_instance_id()]


func _ready() -> void:
	add_to_group("entities")
	model = ModelUtils.load_model(def.get("model", ""))
	if model:
		model.name = "Model"
		add_child(model)
		if player:
			ModelUtils.apply_team_color(model, player.color)
		var b := ModelUtils.bounds(model)
		height = maxf(b.end.y, 1.0)
	radius = _footprint_radius()
	_build_ring()
	_build_health_bar()
	_refresh_markers()


func _footprint_radius() -> float:
	return float(def.get("radius", 1.0))


## Called by the session when the entity is registered.
func assign_id(id: int) -> void:
	entity_id = id
	name = "%s_%d" % [def_id, id]


# ------------------------------------------------------------------ save / load (GameSession.save_state)

func save_state(s: GameSession) -> Dictionary:
	var d := SaveCodec.pack(self, SAVE_FIELDS, s)
	d["transform"] = transform       # entities are children of the session, which sits at the origin
	if model:
		d["model"] = _saved_model_transform()
	return d


## The model transform kept in saves; units leave out the presentation-only suspension sway.
func _saved_model_transform() -> Transform3D:
	return model.transform


## Called after every entity of the save exists, so references resolve.
func load_state(d: Dictionary, s: GameSession) -> void:
	SaveCodec.unpack(self, d, SAVE_FIELDS, s)
	transform = d["transform"]
	if model and d.has("model"):
		model.transform = d["model"]
	reset_physics_interpolation()


# ------------------------------------------------------------------ network (NetSync)

## Network clients: one tick of the parts that are only for show (Unit and Building fill it in).
func view_tick(_delta: float) -> void:
	pass


func net_pose() -> Vector4:
	return Vector4(global_position.x, global_position.y, global_position.z, rotation.y)


func net_state(s: GameSession) -> Dictionary:
	var d := SaveCodec.pack(self, NET_FIELDS, s)
	d["pose"] = net_pose()
	return d


## Apply news from the host (only the keys that changed are present).
func apply_net_state(d: Dictionary, s: GameSession) -> void:
	var hp := health
	SaveCodec.unpack(self, d, NET_FIELDS, s)
	if d.has("pose"):
		set_net_pose(d["pose"], net_time < 0.0)
	if health != hp:
		health_changed.emit(self)
		_refresh_markers()


func set_net_pose(pose: Vector4, snap: bool) -> void:
	net_from = pose if snap else net_pose()
	net_to = pose
	net_time = Time.get_ticks_msec() / 1000.0
	if snap:
		show_net_pose(1.0)


func show_net_pose(t: float) -> void:
	var p := net_from.lerp(net_to, t)
	global_position = Vector3(p.x, p.y, p.z)
	rotation.y = lerp_angle(net_from.w, net_to.w, t)


func is_alive() -> bool:
	return health > 0.0 and is_inside_tree() and not is_queued_for_deletion()


func is_unit() -> bool:
	return false


func is_building() -> bool:
	return false


## "own", "ally", "enemy" or "neutral", seen from `viewer`.
func relation_to(viewer: Player) -> String:
	if player == null or viewer == null:
		return "neutral"
	if player == viewer:
		return "own"
	return "enemy" if player.is_enemy_of(viewer) else "ally"


func set_selected(value: bool, viewer: Player = null) -> void:
	is_selected = value
	if value and viewer:
		_ring.material_override = _ring_material(relation_to(viewer))
	_refresh_markers()


func set_hovered(value: bool) -> void:
	if is_hovered != value:
		is_hovered = value
		_refresh_markers()


## `source` is whoever caused the damage (a unit or building), if known.
func take_damage(amount: float, source: Node3D = null) -> void:
	if health <= 0.0:
		return
	if source is Entity:
		last_attacker = source
	amount *= damage_taken_factor()
	health = maxf(health - amount, 0.0)
	health_changed.emit(self)
	_refresh_markers()
	if health <= 0.0:
		die()


## Multiplies damage taken: more while spotted by a recon sweep (veteran units take less, see Unit).
func damage_taken_factor() -> float:
	return spotted_factor if is_spotted() else 1.0


func is_spotted() -> bool:
	return session_time() < spotted_until


## The game time of the session this entity is in (0 outside one).
func session_time() -> float:
	var s: Variant = get("session")
	return s.sim_time if s is GameSession else 0.0


func heal(amount: float) -> void:
	health = minf(health + amount, max_health)
	health_changed.emit(self)
	_refresh_markers()


func die() -> void:
	health = 0.0
	died.emit(self)
	queue_free()


## Distance from a point to this entity's edge, for weapon ranges (buildings override with their footprint).
func surface_distance(from: Vector3) -> float:
	return maxf(Vector2(from.x - global_position.x, from.z - global_position.z).length() - radius * 0.5, 0.0)


## Centre of the model, for picking and aiming.
func center() -> Vector3:
	return global_position + Vector3(0, height * 0.5, 0)


func _refresh_markers() -> void:
	if _ring == null:
		return
	_ring.visible = is_selected
	_bar.visible = is_selected or is_hovered or health < max_health
	_bar_material.set_shader_parameter("fill", health / max_health)


func _build_ring() -> void:
	_ring = MeshInstance3D.new()
	_ring.name = "SelectionRing"
	_ring.mesh = _ring_mesh(radius * 1.15)
	_ring.material_override = _ring_material("own")
	_ring.position.y = 0.12
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)


func _build_health_bar() -> void:
	_bar = MeshInstance3D.new()
	_bar.name = "HealthBar"
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	_bar.mesh = quad
	_bar_material = ShaderMaterial.new()
	_bar_material.shader = preload("res://scripts/entities/health_bar.gdshader")
	_bar.material_override = _bar_material
	var w := clampf(radius * 1.6, 1.2, 8.0)
	_bar.scale = Vector3(w, w * 0.14, 1.0)
	_bar.position.y = height + 0.8
	_bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_bar)


static func _ring_mesh(r: float) -> ArrayMesh:
	var key := snappedf(r, 0.1)
	if _ring_meshes.has(key):
		return _ring_meshes[key]
	var thickness := clampf(r * 0.08, 0.08, 0.35)
	var segments := 40
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in segments:
		var a0 := TAU * i / segments
		var a1 := TAU * (i + 1) / segments
		var o0 := Vector3(cos(a0), 0, sin(a0)) * key
		var o1 := Vector3(cos(a1), 0, sin(a1)) * key
		var i0 := Vector3(cos(a0), 0, sin(a0)) * (key - thickness)
		var i1 := Vector3(cos(a1), 0, sin(a1)) * (key - thickness)
		for v in [i0, o0, o1, i0, o1, i1]:
			st.add_vertex(v)
	var mesh := st.commit()
	_ring_meshes[key] = mesh
	return mesh


static func _ring_material(relation: String) -> StandardMaterial3D:
	if _ring_materials.has(relation):
		return _ring_materials[relation]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = RING_COLORS[relation]
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ring_materials[relation] = m
	return m
