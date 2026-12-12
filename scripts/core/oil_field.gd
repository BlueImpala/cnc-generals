class_name OilField
extends RefCounted
## An oil field on the map: a fixed amount of oil that Oil Trucks pump out. The pump jack moves while
## there is oil left and stops when the field runs dry.

var position := Vector3.ZERO
var amount := 0
var start_amount := 0
var node: Node3D               # the oil_field model (pool + pump jack)
var _arm: Node3D
var _arm_rest := Basis.IDENTITY
var _phase := 0.0


func _init(pos: Vector3, p_amount: int, p_node: Node3D) -> void:
	position = pos
	amount = p_amount
	start_amount = p_amount
	node = p_node
	if node:
		_arm = ModelUtils.part(node, "PumpArm")
		if _arm:
			_arm_rest = _arm.transform.basis


func is_empty() -> bool:
	return amount <= 0


## Take up to `wanted` oil. Returns how much was taken.
func take(wanted: int) -> int:
	var got := mini(wanted, amount)
	amount -= got
	return got


func animate(delta: float) -> void:
	if _arm == null or is_empty():
		return
	_phase += delta * 2.2
	_arm.transform.basis = Basis(Vector3.RIGHT, sin(_phase) * 0.35) * _arm_rest
