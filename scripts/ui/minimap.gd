class_name Minimap
extends Control
## The whole map from above: ground, oil fields, every unit and building in its player's color, the
## camera's view, and flashes where alerts happen. Left click/drag moves the camera there; right click
## sends the selected units there.

const SIZE := 200.0
const IMAGE_RES := 128
const REDRAW := 0.1

var session: GameSession
var rts_camera: RTSCamera
var selection: SelectionManager

var _texture: ImageTexture
var _bounds := Rect2(-100, -100, 200, 200)     # world x/z shown
var _timer := 0.0
var _dragging := false
var _pings: Array = []                          # [world pos, time left]
var _fog_image: Image
var _fog_texture: ImageTexture
var _fog_version := -1


func setup(p_session: GameSession, p_camera: RTSCamera, p_selection: SelectionManager) -> void:
	session = p_session
	rts_camera = p_camera
	selection = p_selection
	if session.map:
		_bounds = Rect2(-session.map.map_size / 2.0, session.map.map_size)
	session.alert.connect(_on_alert)


func _ready() -> void:
	custom_minimum_size = Vector2(SIZE, SIZE)
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true


func _make_ground_image() -> Image:
	var img := Image.create(IMAGE_RES, IMAGE_RES, false, Image.FORMAT_RGB8)
	var map := session.map
	for y in IMAGE_RES:
		for x in IMAGE_RES:
			var w := minimap_to_world(Vector2(x + 0.5, y + 0.5) * SIZE / IMAGE_RES)
			var h := map.height_at(w.x, w.z)
			var c := Color(0.62, 0.52, 0.34).lerp(Color(0.80, 0.70, 0.50), clampf(h / 12.0 + 0.5, 0.0, 1.0))
			if map.terrain and map.terrain.road_at(w.x, w.z) > 0.5:
				c = Color(0.45, 0.42, 0.38)
			if not map.is_walkable(w.x, w.z):
				c = c.darkened(0.45)
			img.set_pixel(x, y, c)
	return img


## World point -> position on the minimap (local pixels). North (-z) is up.
func world_to_minimap(p: Vector3) -> Vector2:
	return Vector2((p.x - _bounds.position.x) / _bounds.size.x, (p.z - _bounds.position.y) / _bounds.size.y) * SIZE


func minimap_to_world(local: Vector2) -> Vector3:
	var x := _bounds.position.x + local.x / SIZE * _bounds.size.x
	var z := _bounds.position.y + local.y / SIZE * _bounds.size.y
	return Vector3(x, session.map.height_at(x, z) if session and session.map else 0.0, z)


func _process(delta: float) -> void:
	for ping in _pings:
		ping[1] -= delta
	_pings = _pings.filter(func(pg): return pg[1] > 0.0)
	_timer -= delta
	if _timer <= 0.0:
		_timer = REDRAW
		queue_redraw()


func _draw() -> void:
	if session == null:
		return
	if _texture == null and session.map and session.map.is_navigation_ready:
		_texture = ImageTexture.create_from_image(_make_ground_image())
	if _texture:
		draw_texture_rect(_texture, Rect2(Vector2.ZERO, Vector2(SIZE, SIZE)), false)
	if session.fog and session.fog_team >= 0:
		_draw_fog()
	for f in session.oil_fields:
		if not f.is_empty():
			draw_circle(world_to_minimap(f.position), 3.0, Color(1.0, 0.85, 0.2))
	for e in session.entities:
		if not e.is_alive():
			continue
		if session.fog and session.fog_team >= 0 and not session.fog.knows(session.fog_team, e):
			continue
		var c: Color = e.player.color if e.player else Color.WHITE
		var p := world_to_minimap(e.global_position)
		if e is Building:
			var s: Vector2 = e.footprint / _bounds.size * SIZE
			draw_rect(Rect2(p - s / 2.0, s), c)
			draw_rect(Rect2(p - s / 2.0, s), Color.BLACK, false, 1.0)
		else:
			draw_rect(Rect2(p - Vector2(1.5, 1.5), Vector2(3, 3)), c.lightened(0.3) if e.is_selected else c)
	for ping in _pings:
		var r := 4.0 + (1.0 - fmod(ping[1], 1.0)) * 10.0
		draw_arc(world_to_minimap(ping[0]), r, 0.0, TAU, 20, Color(1, 0.2, 0.2), 2.0)
	_draw_camera_view()
	draw_rect(Rect2(Vector2.ZERO, Vector2(SIZE, SIZE)), Color(0, 0, 0, 0.8), false, 2.0)


## Fog of war (Module 31): dark over unexplored ground, dimmer over ground not seen now.
func _draw_fog() -> void:
	var fog := session.fog
	var v: PackedByteArray = fog.visible.get(session.fog_team, PackedByteArray())
	var x: PackedByteArray = fog.explored.get(session.fog_team, PackedByteArray())
	if v.is_empty():
		return
	if _fog_image == null:
		_fog_image = Image.create(fog.w, fog.h, false, Image.FORMAT_RGBA8)
	if fog.version != _fog_version:
		_fog_version = fog.version
		var data := PackedByteArray()
		data.resize(v.size() * 4)
		for i in v.size():
			data[i * 4 + 3] = 0 if v[i] == 1 else (110 if x[i] == 1 else 225)
		_fog_image.set_data(fog.w, fog.h, false, Image.FORMAT_RGBA8, data)
		if _fog_texture == null:
			_fog_texture = ImageTexture.create_from_image(_fog_image)
		else:
			_fog_texture.update(_fog_image)
	var tl := world_to_minimap(Vector3(fog.origin.x, 0, fog.origin.y))
	var br := world_to_minimap(Vector3(fog.origin.x + fog.w * FogOfWar.CELL, 0, fog.origin.y + fog.h * FogOfWar.CELL))
	draw_texture_rect(_fog_texture, Rect2(tl, br - tl), false)


## The ground the camera sees, as a 4-sided outline.
func _draw_camera_view() -> void:
	if rts_camera == null or not rts_camera.is_inside_tree():
		return
	var vp := rts_camera.camera.get_viewport().get_visible_rect().size
	var pts := PackedVector2Array()
	for c in [Vector2(0, 0), Vector2(vp.x, 0), vp, Vector2(0, vp.y)]:
		var g: Variant = rts_camera.screen_to_ground(c)
		if g == null:
			return
		pts.append(world_to_minimap(g))
	pts.append(pts[0])
	draw_polyline(pts, Color.WHITE, 1.5)


## Left click: look there. Right click: send the selection there.
func click_at(local: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	var w := minimap_to_world(local.clamp(Vector2.ZERO, Vector2(SIZE, SIZE)))
	if button == MOUSE_BUTTON_LEFT:
		rts_camera.focus_on(w)
	elif button == MOUSE_BUTTON_RIGHT and selection:
		var units := selection.commandable()
		if not units.is_empty():
			selection.move(units, w)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			click_at(event.position, event.button_index)
			_dragging = event.button_index == MOUSE_BUTTON_LEFT
			accept_event()
		elif not event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_dragging = false
	elif event is InputEventMouseMotion and _dragging:
		click_at(event.position)
		accept_event()


func _on_alert(p: Player, kind: String, _text: String, pos: Vector3) -> void:
	if p == session.local_player and pos != Vector3.INF and kind in ["base_attacked", "units_attacked"]:
		_pings.append([pos, 3.0])
