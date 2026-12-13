class_name DamageLook
extends RefCounted
## Module 18: three damage stages anyone can read at a glance, for buildings and vehicles.
##   stage 0 (over 2/3 health): clean.   stage 1: soot patches and a smoke column.
##   stage 2 (under 1/3 health): heavy soot with glowing embers, more smoke and fire.
## Presentation only: it follows the owner's health and never changes anything.

const SHADER := preload("res://scripts/entities/damage.gdshader")
const STAGE_1 := 2.0 / 3.0
const STAGE_2 := 1.0 / 3.0

static var _overlays := {}       # stage -> ShaderMaterial (shared by everyone)

var stage := 0
var _model: Node3D
var _smoke: Array[Node3D] = []
var _spots: Array[Vector3] = []   # where smoke columns rise (model space)
var _size := 1.0


## spots: where smoke rises, in model space (the first is used at stage 1, all of them at stage 2).
func _init(model: Node3D, spots: Array[Vector3], size: float) -> void:
	_model = model
	_spots = spots
	_size = size


static func stage_for(fraction: float) -> int:
	if fraction > STAGE_1:
		return 0
	return 1 if fraction > STAGE_2 else 2


static func overlay(s: int) -> ShaderMaterial:
	if not _overlays.has(s):
		var m := ShaderMaterial.new()
		m.shader = SHADER
		m.set_shader_parameter("amount", 0.45 if s == 1 else 0.85)
		_overlays[s] = m
	return _overlays[s]


## Call when health may have changed; `fx` may be null (no smoke then). Returns the stage.
func update(fraction: float, fx: Effects) -> int:
	var s := stage_for(fraction)
	if s == stage or _model == null:
		return stage
	stage = s
	var mat: Material = overlay(s) if s > 0 else null
	for mi in _model.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_overlay = mat
	clear_smoke()
	if fx and s > 0:
		var count := 1 if s == 1 else _spots.size()
		for i in mini(count, _spots.size()):
			var n := fx.damage_smoke(_model, _spots[i], _size * (0.8 if s == 1 else 1.0), s == 2)
			if n:
				_smoke.append(n)
	return stage


## Take the overlay off before the model is freed (freeing a mesh that still has the shared overlay upsets
## the headless renderer used by the tests).
func release() -> void:
	if _model and is_instance_valid(_model):
		for mi in _model.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).material_overlay = null


func clear_smoke() -> void:
	for n in _smoke:
		if is_instance_valid(n):
			n.queue_free()
	_smoke.clear()
