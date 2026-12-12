extends TestCase
## Module 5: RTS camera. Goal: the whole map is easy to reach and look around.
## The camera's _process is stepped manually with a fixed delta so results don't depend on frame rate.

const MAP_SCENE := "res://scenes/maps/desert_crossing.tscn"
const DT := 1.0 / 30.0

var map: GameMap
var cam: RTSCamera


func _setup() -> void:
	map = (load(MAP_SCENE) as PackedScene).instantiate() as GameMap
	tree.root.add_child(map)
	while not map.is_navigation_ready:
		await tree.process_frame
	await tree.physics_frame
	await tree.physics_frame
	cam = RTSCamera.new()
	cam.edge_pan_enabled = false      # the headless mouse sits at (0, 0), which would edge-pan
	tree.root.add_child(cam)
	cam.set_process(false)            # stepped manually
	cam.setup(map, map.get_start_positions()[0])


func _teardown() -> void:
	for a in ["cam_pan_up", "cam_pan_down", "cam_pan_left", "cam_pan_right", "cam_rotate_left", "cam_rotate_right"]:
		Input.action_release(a)
	cam.queue_free()
	map.queue_free()
	await wait_frames(2)


func _step(seconds: float) -> void:
	for i in int(ceil(seconds / DT)):
		cam._process(DT)


func _hold(actions: Array, seconds: float) -> void:
	for a in actions:
		Input.action_press(a)
	_step(seconds)
	for a in actions:
		Input.action_release(a)
	_step(1.0)   # let smoothing settle


func _wheel(button: MouseButton, notches: int) -> void:
	for i in notches:
		var ev := InputEventMouseButton.new()
		ev.button_index = button
		ev.pressed = true
		cam._unhandled_input(ev)
	_step(1.5)


func test_starts_at_home_looking_down() -> void:
	await _setup()
	var home := map.get_start_positions()[0]
	check(Vector2(cam.focus.x, cam.focus.y).distance_to(Vector2(home.x, home.z)) < 0.5, "starts at the home base")
	var forward := -cam.camera.global_transform.basis.z
	var to_focus := (cam.focus_point() - cam.camera.global_position).normalized()
	check(forward.dot(to_focus) > 0.999, "camera looks at the focus point")
	check(forward.y < -0.6, "camera looks down at the battlefield (forward.y %.2f)" % forward.y)
	check(cam.camera.current, "RTS camera is the active camera")
	await _teardown()


func test_pan_moves_relative_to_view() -> void:
	await _setup()
	cam.focus_on(Vector3.ZERO, true)
	var before := cam.focus
	_hold(["cam_pan_right"], 0.5)
	check(cam.focus.x - before.x > 5.0, "D/right pans east when facing north (moved %.1f)" % (cam.focus.x - before.x))
	check(absf(cam.focus.y - before.y) < 0.5, "...and not north/south")
	# rotate the view 90 degrees; "up" should now pan along the new view direction
	cam.set_yaw_degrees(90, true)
	before = cam.focus
	_hold(["cam_pan_up"], 0.5)
	var moved := (cam.focus - before).normalized()
	var expected := Vector2(-sin(cam.yaw), -cos(cam.yaw))
	check(moved.dot(expected) > 0.95, "W/up pans toward where the camera looks (dot %.2f)" % moved.dot(expected))
	await _teardown()


func test_zoom_is_clamped_and_changes_angle() -> void:
	await _setup()
	_wheel(MOUSE_BUTTON_WHEEL_UP, 20)
	check(is_equal_approx(snappedf(cam.distance, 0.1), cam.min_distance), "zoom in stops at the minimum (%.1f)" % cam.distance)
	var close_pitch := cam.current_pitch()
	var close_height := cam.camera.global_position.y
	_wheel(MOUSE_BUTTON_WHEEL_DOWN, 20)
	check(is_equal_approx(snappedf(cam.distance, 0.1), cam.max_distance), "zoom out stops at the maximum (%.1f)" % cam.distance)
	check(cam.current_pitch() > close_pitch + deg_to_rad(10), "view gets steeper when zoomed out")
	check(cam.camera.global_position.y > close_height * 3.0, "camera rises when zooming out")
	var page := InputEventKey.new()
	page.physical_keycode = KEY_PAGEUP
	page.pressed = true
	var d := cam.target_distance
	cam._unhandled_input(page)
	check(cam.target_distance < d, "Page Up zooms in")
	await _teardown()


func test_rotation_with_keys_and_mouse_drag() -> void:
	await _setup()
	_hold(["cam_rotate_right"], 0.5)
	check(cam.yaw > deg_to_rad(30), "E rotates (yaw %.0f°)" % rad_to_deg(cam.yaw))
	var y0 := cam.target_yaw
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_MIDDLE
	press.pressed = true
	cam._unhandled_input(press)
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(-100, 0)
	cam._unhandled_input(motion)
	check(cam.target_yaw > y0 + 0.3, "middle-mouse drag rotates")
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_MIDDLE
	release.pressed = false
	cam._unhandled_input(release)
	y0 = cam.target_yaw
	cam._unhandled_input(motion)
	check(is_equal_approx(cam.target_yaw, y0), "moving the mouse without the button does not rotate")
	await _teardown()


func test_whole_map_reachable_and_bounded() -> void:
	await _setup()
	var b := map.get_bounds()
	var corners := {
		"north-west": [["cam_pan_up", "cam_pan_left"], b.position],
		"north-east": [["cam_pan_up", "cam_pan_right"], Vector2(b.end.x, b.position.y)],
		"south-west": [["cam_pan_down", "cam_pan_left"], Vector2(b.position.x, b.end.y)],
		"south-east": [["cam_pan_down", "cam_pan_right"], b.end],
	}
	for name in corners:
		_hold(corners[name][0], 6.0)
		check(cam.focus.distance_to(corners[name][1]) < 0.5, "can pan to the %s corner and stops there (%s)" % [name, cam.focus])
	cam.focus_on(Vector3(5000, 0, -5000), true)
	check(b.grow(0.01).has_point(cam.focus), "focus_on outside the map is clamped to the edge")
	# crossing the map at the default zoom is quick
	cam.focus_on(Vector3(b.position.x, 0, 0), true)
	var t := 0.0
	Input.action_press("cam_pan_right")
	while cam.focus.x < b.end.x - 1.0 and t < 20.0:
		cam._process(DT)
		t += DT
	Input.action_release("cam_pan_right")
	check(t < 5.0, "crossing the whole map takes under 5 s (%.1f s)" % t)
	# every important place can be centred on screen
	for p in map.get_start_positions() + map.get_oil_field_positions():
		cam.focus_on(p, true)
		check(cam.focus.distance_to(Vector2(p.x, p.z)) < 0.5, "can centre the view on %s" % p)
	await _teardown()


func test_camera_stays_above_terrain() -> void:
	await _setup()
	cam.set_zoom(0.0, true)
	var b := map.get_bounds()
	for yaw in [0, 90, 180, 270]:
		cam.set_yaw_degrees(yaw, true)
		for p in [b.position, b.end, Vector2(b.position.x, b.end.y), Vector2(-50, 16.5)]:
			cam.focus_on(map.ground(p), true)
			var c := cam.camera.global_position
			check(c.y >= map.height_at(c.x, c.z) + cam.min_clearance - 0.05,
				"camera above the ground at %s yaw %d (%.1f vs ground %.1f)" % [p, yaw, c.y, map.height_at(c.x, c.z)])
	await _teardown()


func test_screen_to_ground_and_edge_pan() -> void:
	await _setup()
	var size := cam.get_viewport().get_visible_rect().size
	var hit: Variant = cam.screen_to_ground(size / 2.0)
	check(hit != null, "the screen centre hits the ground")
	if hit != null:
		check(Vector2(hit.x, hit.z).distance_to(cam.focus) < 1.5, "the screen centre is the focus point (%s vs %s)" % [hit, cam.focus])
	var lower: Variant = cam.screen_to_ground(Vector2(size.x / 2.0, size.y * 0.9))
	if lower != null and hit != null:
		check(lower.z > hit.z, "lower on screen is nearer to the camera (south when facing north)")
	var vs := Vector2(1600, 900)
	check_eq(cam.edge_pan_vector(Vector2(800, 450), vs), Vector2.ZERO, "no edge pan in the middle")
	check_eq(cam.edge_pan_vector(Vector2(2, 450), vs), Vector2(-1, 0), "left edge pans left")
	check_eq(cam.edge_pan_vector(Vector2(1599, 899), vs), Vector2(1, 1), "bottom-right corner pans diagonally")
	check_eq(cam.edge_pan_vector(Vector2(-5, 450), vs), Vector2.ZERO, "mouse outside the window does not pan")
	await _teardown()


func test_jump_to_base() -> void:
	await _setup()
	cam.focus_on(Vector3(60, 0, -60), true)
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_H
	ev.pressed = true
	cam._unhandled_input(ev)
	_step(1.5)
	var home := map.get_start_positions()[0]
	check(cam.focus.distance_to(Vector2(home.x, home.z)) < 0.5, "H returns to the home base")
	await _teardown()
