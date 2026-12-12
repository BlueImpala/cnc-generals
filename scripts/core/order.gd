class_name Order
extends RefCounted
## An order given to a unit. Units carry one current order.

enum Type { NONE, MOVE, ATTACK, ATTACK_MOVE, STOP, GUARD, HARVEST, REPAIR, BUILD }

const NAMES := {
	Type.NONE: "idle", Type.MOVE: "move", Type.ATTACK: "attack", Type.ATTACK_MOVE: "attack-move",
	Type.STOP: "stop", Type.GUARD: "guard", Type.HARVEST: "harvest", Type.REPAIR: "repair", Type.BUILD: "build",
}

var type: Type = Type.NONE
var target_pos := Vector3.ZERO       # ground point (move, attack-move, guard, harvest)
var target: Entity = null            # attack / repair / build target


static func make(p_type: Type, p_pos := Vector3.ZERO, p_target: Entity = null) -> Order:
	var o := Order.new()
	o.type = p_type
	o.target_pos = p_pos
	o.target = p_target
	return o


func type_name() -> String:
	return NAMES[type]
