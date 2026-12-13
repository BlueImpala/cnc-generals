class_name PartAnimator
extends RefCounted
## Module 18: moves the named moving parts of a model (naming contract in tools/blender/kit.py) and scrolls
## the tread pattern of tank tracks. Presentation only: the owner tells it what it is doing (rolled distance,
## running or not, door wanted open) and it never changes the simulation.
##
##   Wheel  spins as the vehicle rolls       Door   rolls up            Flag   waves around its pole
##   Fan    spins                            Scan   sweeps left/right   Piston moves up and down
##   Rocker rocks (pump jack)                Sway   sways in the wind   Crane  travels front to back
## Turret, Rotor, Radar and PumpArm keep their own code (Unit, Building, OilField).

const KINDS := ["Wheel", "Door", "Flag", "Fan", "Scan", "Piston", "Rocker", "Sway", "Crane"]
const TREAD_MATERIAL := "Tread"
const TREAD_SHADER := preload("res://scripts/entities/tread.gdshader")
const DOOR_SPEED := 1.2          # door open fraction per second
const FAN_SPEED := 7.0           # rad/s at full power

static var _name_re: RegEx


class Part:
	var node: Node3D
	var kind := ""
	var rest := Transform3D.IDENTITY
	var size := Vector3.ONE        # local bounds of the part's mesh
	var side := 1.0                # wheels: +1 right, -1 left (model x)
	var phase := 0.0


var parts: Array[Part] = []
var treads: Array[ShaderMaterial] = []
var time := 0.0
var door := 0.0                    # how open the doors are, 0..1
var rolled_l := 0.0                # metres the left / right side has rolled
var rolled_r := 0.0
var fan_angle := 0.0


## The animator for a model, or null if it has no moving parts and no treads.
static func for_model(model: Node3D) -> PartAnimator:
	if _name_re == null:
		_name_re = RegEx.create_from_string("^(%s)[0-9LR\\-]*$" % "|".join(KINDS))
	var a := PartAnimator.new()
	var i := 0
	for n in model.find_children("*", "Node3D", true, false):
		var m := _name_re.search(n.name)
		if m == null:
			continue
		var p := Part.new()
		p.node = n
		p.kind = m.get_string(1)
		p.rest = n.transform
		if n is MeshInstance3D and (n as MeshInstance3D).mesh:
			p.size = (n as MeshInstance3D).get_aabb().size
		p.side = 1.0 if ModelUtils.relative_transform(model, n).origin.x >= 0.0 else -1.0
		p.phase = i * 1.7
		i += 1
		a.parts.append(p)
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := (mi as MeshInstance3D).mesh
		if mesh == null:
			continue
		for s in mesh.get_surface_count():
			var mat := mesh.surface_get_material(s)
			if mat and mat.resource_name == TREAD_MATERIAL:
				var tread := ShaderMaterial.new()
				tread.shader = TREAD_SHADER
				if mat is BaseMaterial3D:
					tread.set_shader_parameter("base_color", (mat as BaseMaterial3D).albedo_color)
				(mi as MeshInstance3D).set_surface_override_material(s, tread)
				a.treads.append(tread)
	if a.parts.is_empty() and a.treads.is_empty():
		return null
	return a


func has(kind: String) -> bool:
	return parts.any(func(p: Part): return p.kind == kind)


## Vehicles: each side rolled this far (metres, negative backwards). Turns wheels and scrolls treads.
func roll(left: float, right: float) -> void:
	rolled_l += left
	rolled_r += right
	for p in parts:
		if p.kind == "Wheel":
			var r := maxf(p.size.y * 0.5, 0.1)
			var d := rolled_r if p.side > 0.0 else rolled_l
			p.node.transform.basis = Basis(Vector3.RIGHT, d / r) * p.rest.basis
	for t in treads:
		t.set_shader_parameter("offset_l", fmod(rolled_l, 1000.0))
		t.set_shader_parameter("offset_r", fmod(rolled_r, 1000.0))


## Everything else, once a frame. run: 0 (stopped, e.g. under construction) .. 1 (full power);
## busy: production is going on (cranes travel); door_open: whether doors should be open.
func tick(delta: float, run: float, busy: bool, door_open: bool) -> void:
	time += delta
	door = move_toward(door, 1.0 if door_open else 0.0, DOOR_SPEED * delta)
	fan_angle = fmod(fan_angle + FAN_SPEED * run * delta, TAU)
	var t := time
	for p in parts:
		match p.kind:
			"Door":
				var rolled := 0.85 * door
				var xf := p.rest
				xf.basis = p.rest.basis * Basis.from_scale(Vector3(1.0, 1.0 - rolled, 1.0))
				xf.origin.y += p.size.y * 0.5 * rolled
				p.node.transform = xf
			"Flag":
				var a := sin(t * 2.6 + p.phase) * 0.3 + sin(t * 6.1 + p.phase) * 0.08
				p.node.transform.basis = Basis(Vector3.UP, a) * p.rest.basis
			"Fan":
				p.node.transform.basis = Basis(Vector3.UP, fan_angle + p.phase) * p.rest.basis
			"Scan":
				if run > 0.0:
					p.node.transform.basis = Basis(Vector3.UP, sin(t * 0.6 + p.phase) * 1.1) * p.rest.basis
			"Piston":
				if run > 0.0:
					var xf := p.rest
					xf.origin.y += (sin(t * 2.4 * run + p.phase * 1.84) * 0.5 + 0.5) * minf(p.size.y * 0.45, 0.5)
					p.node.transform = xf
			"Rocker":
				if run > 0.0:
					p.node.transform.basis = Basis(Vector3.RIGHT, sin(t * 1.5 * run) * 0.3) * p.rest.basis
			"Sway":
				var a := sin(t * 1.3 + p.phase) * 0.1 + sin(t * 3.7 + p.phase) * 0.04
				p.node.transform.basis = Basis(Vector3.RIGHT, a) * p.rest.basis
			"Crane":
				if busy:
					var xf := p.rest
					xf.origin.z += sin(t * 0.5 + p.phase) * 3.0
					p.node.transform = xf
