class_name GroundMarks
extends Node
## Ground marks (Module 16): craters, scorch, wreck stains and vehicle tracks, painted into a top-down mark map
## that the terrain shader reads (R = scorch, G = crater depth, B = tracks). Works on every renderer, unlike
## Godot's Decal nodes (not available in the Compatibility/web renderer). Presentation only.
##
## The mark map is a SubViewport that is never cleared. New marks are drawn into it once and then dropped; once a
## second a faint subtractive rectangle fades everything a little, tracks faster than craters and scorch.

const PIXELS_PER_METRE := 8.0
const MAX_SIZE := 2048
const FADE_INTERVAL := 1.0
## Subtracted per FADE_INTERVAL from scorch, crater and track channels (8-bit steps): a full-strength crater or
## scorch mark lasts about 4 minutes, tracks about a minute.
const FADE := Color(1.0 / 255.0, 1.0 / 255.0, 4.0 / 255.0, 1.0)
const MAX_PENDING := 3000

enum Kind { CRATER, SCORCH, STAIN, TRACK }

var enabled := true
var map: GameMap
var viewport: SubViewport
var pending: Array[Array] = []     # [Kind, ...] waiting to be drawn
var total_marks := 0               # every mark ever added (for tests)
var draws := 0                     # times the mark map was redrawn
var origin := Vector2.ZERO          # world xz of the map's corner
var scale := PIXELS_PER_METRE       # pixels per metre
var size_px := Vector2i.ZERO

var _painter: _Painter
var _fade_timer := 0.0
var _fade_due := false

static var _textures := {}


func setup(p_map: GameMap) -> void:
	map = p_map
	var world := map.map_size
	scale = minf(PIXELS_PER_METRE, MAX_SIZE / maxf(world.x, world.y))
	size_px = Vector2i(ceili(world.x * scale), ceili(world.y * scale))
	origin = -world * 0.5
	viewport = SubViewport.new()
	viewport.name = "MarkMap"
	viewport.size = size_px
	viewport.disable_3d = true
	viewport.transparent_bg = true
	viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(viewport)
	_painter = _Painter.new()
	_painter.marks = self
	viewport.add_child(_painter)
	var mat := map.terrain_material
	if mat:
		mat.set_shader_parameter("marks", viewport.get_texture())
		mat.set_shader_parameter("has_marks", true)
		mat.set_shader_parameter("marks_rect", Vector4(origin.x, origin.y, 1.0 / world.x, 1.0 / world.y))


# ------------------------------------------------------------------ public

## A blast crater with soot; `size` 1 = a tank shell. Skipped when the blast is well above the ground.
func crater(pos: Vector3, size := 1.0) -> void:
	if not _near_ground(pos, 1.0 + size):
		return
	_add([Kind.CRATER, _px(pos), clampf(1.1 + size * 1.3, 1.0, 6.0) * scale, randf() * TAU, clampf(0.55 + size * 0.3, 0.4, 1.0)])


## Soot without a hole: flame hits, burning buildings. `radius` in metres.
func scorch(pos: Vector3, radius := 1.5, strength := 0.8) -> void:
	if not _near_ground(pos, 2.0):
		return
	_add([Kind.SCORCH, _px(pos), radius * scale, randf() * TAU, strength])


## A blotch of oil and soot where a vehicle burned out. `radius` in metres.
func stain(pos: Vector3, radius := 2.0) -> void:
	if not _near_ground(pos, 3.0):
		return
	_add([Kind.STAIN, _px(pos), radius * scale, randf() * TAU, 0.85])


## Track (or tire) prints from `a` to `b`: two strips `gauge` metres apart, `width` metres wide.
func track(a: Vector3, b: Vector3, gauge: float, width: float, tracked: bool) -> void:
	var pa := _px(a)
	var pb := _px(b)
	if pa.distance_squared_to(pb) < 1.0:
		return
	_add([Kind.TRACK, pa, pb, gauge * scale, maxf(width * scale, 1.5), tracked, 0.75 if tracked else 0.45])


## World position -> mark map pixel.
func to_pixel(pos: Vector3) -> Vector2:
	return _px(pos)


# ------------------------------------------------------------------ internals

func _add(mark: Array) -> void:
	if not enabled or viewport == null:
		return
	total_marks += 1
	pending.append(mark)
	if pending.size() > MAX_PENDING:
		pending.pop_front()


func _px(pos: Vector3) -> Vector2:
	return (Vector2(pos.x, pos.z) - origin) * scale


func _near_ground(pos: Vector3, max_height: float) -> bool:
	if map == null or map.terrain == null:
		return false
	return pos.y - map.height_at(pos.x, pos.z) <= max_height


func _process(delta: float) -> void:
	if viewport == null:
		return
	_fade_timer += delta
	if _fade_timer >= FADE_INTERVAL:
		_fade_timer = 0.0
		_fade_due = true
	if pending.is_empty() and not _fade_due:
		return
	# Both canvas items are redrawn before this frame renders the map once: the painter with exactly what's
	# pending (maybe nothing), the fader with or without its rectangle. Old draw commands never linger.
	_painter.fader.fade = _fade_due
	_painter.fader.size = Vector2(size_px)
	_painter.fader.queue_redraw()
	_fade_due = false
	_painter.queue_redraw()
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


## Called from _Painter._draw: hands over the pending marks and forgets them.
func _take() -> Array:
	var out := pending
	pending = []
	draws += 1
	return out


# ------------------------------------------------------------------ stamp textures (built once)

static func _texture(kind: String) -> Texture2D:
	if _textures.has(kind):
		return _textures[kind]
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = kind.hash()
	noise.frequency = 0.09
	for y in n:
		for x in n:
			var v := Vector2(x + 0.5, y + 0.5) / n * 2.0 - Vector2.ONE
			var ang := atan2(v.y, v.x)
			var wobble := 1.0 + noise.get_noise_2d(cos(ang) * 20.0, sin(ang) * 20.0) * 0.35
			var r := v.length() / wobble
			var c := Color(0, 0, 0, 1)
			match kind:
				"crater":
					# bowl depth (G) with soot (R) spraying out further
					c.g = clampf(1.0 - (r / 0.62) * (r / 0.62), 0.0, 1.0)
					c.r = clampf(1.0 - r, 0.0, 1.0) * (0.75 + 0.25 * noise.get_noise_2d(x * 3.0, y * 3.0))
				"scorch":
					c.r = clampf(1.0 - r, 0.0, 1.0) * clampf(0.7 + noise.get_noise_2d(x * 2.0, y * 2.0) * 0.6, 0.0, 1.0)
				"stain":
					c.r = clampf((1.0 - r) * 1.6, 0.0, 1.0) * 0.8
					c.g = clampf((1.0 - r) * 1.2, 0.0, 1.0) * 0.25
				"tread":
					# track links across the strip, repeating along it
					var link := fmod(float(x), 4.0) < 2.5
					c.b = 1.0 if link else 0.45
			img.set_pixel(x, y, c)
	var tex := ImageTexture.create_from_image(img)
	_textures[kind] = tex
	return tex


## Draws pending marks into the mark map. Additive for marks, subtractive for the fade.
class _Painter extends Node2D:
	var marks: GroundMarks
	var fader := _Fader.new()

	func _ready() -> void:
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		material = m
		texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		add_child(fader)

	func _draw() -> void:
		for m in marks._take():
			match m[0]:
				Kind.CRATER:
					_stamp("crater", m[1], m[2], m[3], m[4])
				Kind.SCORCH:
					_stamp("scorch", m[1], m[2], m[3], m[4])
				Kind.STAIN:
					_stamp("stain", m[1], m[2], m[3], m[4])
				Kind.TRACK:
					_track(m[1], m[2], m[3], m[4], m[5], m[6])
		draw_set_transform_matrix(Transform2D.IDENTITY)

	func _stamp(kind: String, at: Vector2, radius: float, angle: float, strength: float) -> void:
		draw_set_transform(at, angle, Vector2.ONE)
		draw_texture_rect(GroundMarks._texture(kind), Rect2(-radius, -radius, radius * 2.0, radius * 2.0), false,
			Color(strength, strength, strength, 1.0))

	func _track(a: Vector2, b: Vector2, gauge: float, width: float, tracked: bool, strength: float) -> void:
		var d := b - a
		var length := d.length() + width * 0.5
		draw_set_transform((a + b) * 0.5, d.angle(), Vector2.ONE)
		var col := Color(strength, strength, strength, 1.0)
		for side in [-1.0, 1.0]:
			var r := Rect2(-length * 0.5, side * gauge * 0.5 - width * 0.5, length, width)
			if tracked:
				draw_texture_rect(GroundMarks._texture("tread"), r, true, col)
			else:
				draw_rect(r, Color(0, 0, strength, 1.0))


## Full-map subtractive rectangle drawn on fade ticks (its own canvas item, so it can blend differently).
class _Fader extends Node2D:
	var fade := false
	var size := Vector2.ZERO

	func _ready() -> void:
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_SUB
		material = m
		show_behind_parent = true

	func _draw() -> void:
		if fade:
			draw_rect(Rect2(Vector2.ZERO, size), GroundMarks.FADE)
