class_name BuildPlacer
extends Node3D
## Building placement mode: a see-through copy of the building follows the mouse, green where it can
## go and red where it can't. Left click places it (Shift keeps placing). To turn it: hold the left
## button and drag toward where its front should face, then let go to place it; or press R (90° steps).
## Right click or Esc cancels.

signal placed(building: Building)
signal ended

const OK_COLOR := Color(0.2, 1.0, 0.35, 0.45)
const BAD_COLOR := Color(1.0, 0.2, 0.15, 0.45)

var session: GameSession
var rts_camera: RTSCamera
var active := false
var building_id := ""
var builder: Unit
var yaw := 0.0
var spot := Vector3.ZERO
var problem := ""                   # "" when the building can go at `spot`
var turning := false                # left button held: the ghost stays put and turns toward the mouse

const TURN_THRESHOLD := 12.0        # pixels the mouse must move while held before it turns the building
const TURN_SNAP := PI / 12.0        # turning snaps to 15° steps
const HINT := "Left click: place   ·   Hold left + drag: turn   ·   R: turn 90°   ·   Shift: keep placing   ·   Right click / Esc: cancel"

var _press_pos := Vector2.ZERO
var _pressing := false
var _shift := false

var _ghost: Node3D
var _base: MeshInstance3D
var _material: StandardMaterial3D


func setup(p_session: GameSession, p_camera: RTSCamera) -> void:
	session = p_session
	rts_camera = p_camera


func _ready() -> void:
	_material = StandardMaterial3D.new()
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_material.no_depth_test = false


## Start placing `id` with `p_builder`. Returns false if the player can't build it now.
func begin(p_builder: Unit, id: String) -> bool:
	cancel()
	if p_builder == null or session.build_problem(p_builder.player, id) != "":
		return false
	builder = p_builder
	building_id = id
	active = true
	# face the middle of the map by default, like the starting buildings
	var c := -builder.global_position
	yaw = snappedf(atan2(c.x, c.z), PI / 2.0)
	_ghost = ModelUtils.load_model(GameData.building(id).get("model", ""))
	if _ghost == null:
		_ghost = Node3D.new()
	add_child(_ghost)
	_apply_material(_ghost)
	var fp: Array = GameData.building(id).get("footprint", [8, 8])
	var plane := PlaneMesh.new()
	plane.size = Vector2(fp[0], fp[1])
	_base = MeshInstance3D.new()
	_base.mesh = plane
	_base.material_override = _material
	_base.position.y = 0.15
	_ghost.add_child(_base)
	var mouse := get_viewport().get_mouse_position() if is_inside_tree() else Vector2.ZERO
	update_screen(mouse)
	return true


func _apply_material(n: Node) -> void:
	if n is GeometryInstance3D:
		n.material_override = _material
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for ch in n.get_children():
		_apply_material(ch)


func update_screen(screen_pos: Vector2) -> void:
	if not active or rts_camera == null:
		return
	var g: Variant = rts_camera.screen_to_ground(screen_pos)
	if g != null:
		update_at(g)


## Move the ghost to a ground point (snapped to a 1 m grid) and check the spot.
func update_at(ground: Vector3) -> void:
	if not active:
		return
	spot = Vector3(roundf(ground.x), 0, roundf(ground.z))
	spot.y = session.map.height_at(spot.x, spot.z) if session.map else 0.0
	problem = session.build_problem(builder.player, building_id)
	if problem == "":
		problem = session.placement_problem(building_id, spot, yaw)
	_ghost.global_position = spot
	_ghost.rotation.y = yaw
	_material.albedo_color = OK_COLOR if problem == "" else BAD_COLOR


func rotate_step() -> void:
	yaw = wrapf(snappedf(yaw, PI / 2.0) + PI / 2.0, -PI, PI)
	update_at(spot)


## Turn the building so its front faces a ground point (snapped to 15°). Does nothing right on the spot.
func face_toward(ground: Vector3) -> void:
	var d := Vector2(ground.x - spot.x, ground.z - spot.z)
	if d.length() < 1.0:
		return
	yaw = wrapf(snappedf(atan2(d.x, d.y), TURN_SNAP), -PI, PI)
	update_at(spot)


## Place the building at the current spot. Returns it, or null if it can't go there.
func confirm(keep_placing := false) -> Building:
	if not active or not is_instance_valid(builder) or not builder.is_alive():
		cancel()
		return null
	update_at(spot)
	if problem != "":
		return null
	var result: Variant = session.issue(Command.place(builder.player, builder, building_id, spot, yaw))
	if result == null:
		return null
	var b := result as Building       # null in an online game's client: the host places it
	if b:
		placed.emit(b)
	if not keep_placing or session.build_problem(builder.player, building_id) != "":
		cancel()
	return b


func cancel() -> void:
	_pressing = false
	turning = false
	if _ghost:
		_ghost.queue_free()
		_ghost = null
	var was := active
	active = false
	if was:
		ended.emit()


## Mouse and keys while placing. Returns true when the event was used.
func handle_input(event: InputEvent) -> bool:
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _pressing:
			if not turning and mm.position.distance_to(_press_pos) > TURN_THRESHOLD:
				turning = true
			if turning and rts_camera:
				var g: Variant = rts_camera.screen_to_ground(mm.position)
				if g != null:
					face_toward(g)
			return true
		update_screen(mm.position)
		return false
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			update_screen(mb.position)
			_pressing = true
			turning = false
			_press_pos = mb.position
			_shift = mb.shift_pressed
		elif _pressing:
			_pressing = false
			turning = false
			confirm(_shift or mb.shift_pressed)
		return true
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		cancel()
		return true
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_R:
			rotate_step()
			return true
		if event.keycode == KEY_ESCAPE:
			cancel()
			return true
	return false
