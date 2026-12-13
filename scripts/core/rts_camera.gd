class_name RTSCamera
extends Node3D
## Angled top-down strategy camera.
##
## The node itself is the focus point on the ground (rotated by yaw); the Camera3D orbits behind it at
## `distance`, looking down at a pitch that gets steeper as you zoom out.
##
## Controls (input actions from project.godot):
##   cam_pan_*          WASD / arrow keys pan; the mouse at a screen edge pans too
##   cam_zoom_in/out    mouse wheel, Page Up / Page Down
##   cam_rotate_*       Q / E rotate; hold middle mouse (cam_rotate_drag) and move to rotate
##   cam_jump_base      H jumps back to the home position
##   right mouse drag   grabs the ground and drags the map (SelectionManager calls drag_pan; a quick right
##                      click still gives an order)
## Panning and rotation are relative to where the camera looks. Movement is smoothed.

signal moved

@export var min_distance := 18.0
@export var max_distance := 95.0
@export var zoom_step := 0.12            # fraction of the zoom range per wheel notch
@export var close_pitch_deg := 46.0      # view angle below the horizon when fully zoomed in
@export var far_pitch_deg := 64.0        # ...and fully zoomed out
@export var pan_speed := 1.1             # metres per second per metre of distance
@export var rotate_speed_deg := 100.0
@export var drag_rotate_sensitivity := 0.006
@export var edge_pan_margin := 14.0      # pixels from the window edge that trigger edge panning
@export var edge_pan_enabled := true
@export var smoothing := 12.0            # higher = snappier
@export var min_clearance := 4.0         # metres the camera keeps above the terrain

var camera: Camera3D
var map: GameMap
var bounds := Rect2(-100, -100, 200, 200)
var home := Vector3.ZERO

# targets (what input changes) and current (smoothed) state
var target_focus := Vector2.ZERO
var target_yaw := 0.0
var target_distance := 50.0
var focus := Vector2.ZERO
var yaw := 0.0
var distance := 50.0

var _dragging := false
var _ground_y := 0.0


func _ready() -> void:
	camera = Camera3D.new()
	camera.name = "Camera"
	camera.fov = 45.0
	camera.near = 0.5
	camera.far = 700.0
	add_child(camera)
	camera.current = true
	_apply(true)


## Attach to a map: bounds come from its playable area and heights from its terrain.
func setup(game_map: GameMap, home_position: Vector3, start_distance := 55.0) -> void:
	map = game_map
	bounds = map.get_bounds()
	home = home_position
	target_distance = clampf(start_distance, min_distance, max_distance)
	focus_on(home_position, true)


## Move the view to a world position. instant = no smoothing.
func focus_on(pos: Vector3, instant := false) -> void:
	target_focus = _clamp_to_bounds(Vector2(pos.x, pos.z))
	if instant:
		focus = target_focus
		yaw = target_yaw
		distance = target_distance
		_apply(true)


func set_yaw_degrees(deg: float, instant := false) -> void:
	target_yaw = deg_to_rad(deg)
	if instant:
		yaw = target_yaw
		_apply(true)


## 0 = fully zoomed in, 1 = fully zoomed out.
func set_zoom(t: float, instant := false) -> void:
	target_distance = lerpf(min_distance, max_distance, clampf(t, 0.0, 1.0))
	if instant:
		distance = target_distance
		_apply(true)


func zoom_fraction() -> float:
	return inverse_lerp(min_distance, max_distance, distance)


func current_pitch() -> float:
	return deg_to_rad(lerpf(close_pitch_deg, far_pitch_deg, zoom_fraction()))


## The focus point on the ground (where the screen centre looks).
func focus_point() -> Vector3:
	return Vector3(focus.x, _ground_y, focus.y)


## World position on the ground under a screen position (e.g. the mouse). Uses terrain collision,
## falling back to the map's height function. Returns null if the ray misses everything.
func screen_to_ground(screen_pos: Vector2) -> Variant:
	var origin := camera.project_ray_origin(screen_pos)
	var dir := camera.project_ray_normal(screen_pos)
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(origin, origin + dir * camera.far)
	var hit := space.intersect_ray(query)
	if not hit.is_empty():
		return hit["position"]
	# fallback: march along the ray against the height function (or the y=0 plane without a map)
	if map == null:
		if absf(dir.y) < 0.0001:
			return null
		var t := -origin.y / dir.y
		return origin + dir * t if t > 0.0 else null
	var step := 1.0
	var p := origin
	for i in int(camera.far / step):
		p += dir * step
		if p.y <= map.height_at(p.x, p.z):
			return Vector3(p.x, map.height_at(p.x, p.z), p.z)
	return null


## Edge-pan direction for a mouse position in a viewport of the given size: x = right, y = down (screen),
## each in -1..1. Zero when the mouse is away from the edges or outside the window.
func edge_pan_vector(mouse: Vector2, viewport_size: Vector2) -> Vector2:
	if mouse.x < 0 or mouse.y < 0 or mouse.x > viewport_size.x or mouse.y > viewport_size.y:
		return Vector2.ZERO
	var v := Vector2.ZERO
	if mouse.x <= edge_pan_margin:
		v.x = -1
	elif mouse.x >= viewport_size.x - edge_pan_margin:
		v.x = 1
	if mouse.y <= edge_pan_margin:
		v.y = -1
	elif mouse.y >= viewport_size.y - edge_pan_margin:
		v.y = 1
	return v


# ------------------------------------------------------------------ input

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("cam_zoom_in"):
		_zoom_by(-zoom_step)
	elif event.is_action_pressed("cam_zoom_out"):
		_zoom_by(zoom_step)
	elif event.is_action_pressed("cam_jump_base"):
		focus_on(home)
	elif event.is_action("cam_rotate_drag") and event is InputEventMouseButton:
		_dragging = event.pressed
	elif event is InputEventMouseMotion and _dragging:
		target_yaw -= event.relative.x * drag_rotate_sensitivity


func _zoom_by(fraction: float) -> void:
	target_distance = clampf(target_distance + fraction * (max_distance - min_distance), min_distance, max_distance)


func _process(delta: float) -> void:
	var move := Vector2(
		Input.get_action_strength("cam_pan_right") - Input.get_action_strength("cam_pan_left"),
		Input.get_action_strength("cam_pan_down") - Input.get_action_strength("cam_pan_up"))
	if edge_pan_enabled and Prefs.edge_pan and DisplayServer.window_is_focused():
		var vp := get_viewport()
		move += edge_pan_vector(vp.get_mouse_position(), vp.get_visible_rect().size)
	if move != Vector2.ZERO:
		move = move.limit_length(1.0)
		# screen "up" pans toward where the camera looks (-Z rotated by yaw)
		var world := Vector2(move.x, move.y).rotated(-target_yaw)
		target_focus = _clamp_to_bounds(target_focus + world * pan_speed * Prefs.camera_pan * target_distance * delta)
	var rot := Input.get_action_strength("cam_rotate_right") - Input.get_action_strength("cam_rotate_left")
	if rot != 0.0:
		target_yaw += deg_to_rad(rotate_speed_deg * Prefs.camera_rotate) * rot * delta
	var k := 1.0 - exp(-smoothing * delta)
	var before := focus_point()
	focus = focus.lerp(target_focus, k)
	yaw = lerp_angle(yaw, target_yaw, k)
	distance = lerpf(distance, target_distance, k)
	_apply(false, delta)
	if focus_point().distance_to(before) > 0.001:
		moved.emit()


## Drag the map by a mouse movement in pixels, as if the ground were grabbed: the point under the mouse
## follows it. Applied without smoothing so the map sticks to the pointer.
func drag_pan(relative: Vector2) -> void:
	var h := 720.0
	if is_inside_tree():
		h = maxf(get_viewport().get_visible_rect().size.y, 1.0)
	var metres_per_pixel := 2.0 * distance * tan(deg_to_rad(camera.fov if camera else 45.0) * 0.5) / h
	# the ground is seen at an angle, so screen-vertical movement covers more ground
	var v := Vector2(relative.x, relative.y / maxf(sin(current_pitch()), 0.3))
	var world := (-v * metres_per_pixel).rotated(-target_yaw)
	target_focus = _clamp_to_bounds(target_focus + world)
	focus = _clamp_to_bounds(focus + world)
	_apply(true)
	moved.emit()


func _clamp_to_bounds(p: Vector2) -> Vector2:
	return Vector2(clampf(p.x, bounds.position.x, bounds.end.x), clampf(p.y, bounds.position.y, bounds.end.y))


func _apply(instant: bool, delta := 0.0) -> void:
	# follow the ground height smoothly so bumps don't make the view jitter
	var ground := map.height_at(focus.x, focus.y) if map else 0.0
	_ground_y = ground if instant else lerpf(_ground_y, ground, 1.0 - exp(-4.0 * delta))
	position = Vector3(focus.x, _ground_y, focus.y)
	rotation = Vector3(0, yaw, 0)
	if camera == null:
		return
	var pitch := current_pitch()
	var offset := Vector3(0, sin(pitch) * distance, cos(pitch) * distance)
	camera.position = offset
	# keep the camera above the terrain (e.g. when looking over the rim or a ridge)
	if map:
		var cam_world := global_transform * offset
		var floor_y := map.height_at(cam_world.x, cam_world.z) + min_clearance
		if cam_world.y < floor_y:
			camera.position.y += floor_y - cam_world.y
	camera.look_at(global_position, Vector3.UP)
