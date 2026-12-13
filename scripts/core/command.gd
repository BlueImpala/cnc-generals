class_name Command
extends RefCounted
## Builders for the commands that change a game (Module 19). A command is a plain Dictionary, so it can be
## recorded, saved, sent over the network and replayed:
##   {"type": String, "player": int, "tick": int (set by the session), ...type-specific fields}
## Entities are referred to by their stable entity ids, never by node references.
## The local interface, the AI, network peers and campaign scripts all hand commands to GameSession.issue().
##
## Types and fields:
##   order   units: Array[int], order: Order.Type, points: Array[Vector3] (one per unit, or one for all),
##           target: int (entity id, or 0)
##   rally   building: int, pos: Vector3
##   train   building: int, unit: String (unit def id)             -> issue() returns "" or the reason it can't
##   cancel  building: int, index: int (queue slot, -1 = last)     -> issue() returns true if one was cancelled
##   place   builder: int, building: String (def id), pos: Vector3, yaw: float -> issue() returns the Building or null
##   sell    building: int                                          -> issue() returns the money refunded
##   power   power: String (power id), pos: Vector3 (ignored by powers without a target)
##                                                                 -> issue() returns "" or the reason it can't
##   unload  building: int (an own tunnel)                          -> issue() returns how many units came out

const TYPES := ["order", "rally", "train", "cancel", "place", "sell", "power", "unload"]


static func order(player: Player, units: Array, order_type: Order.Type, points: Array, target: Entity = null) -> Dictionary:
	return {"type": "order", "player": player.id, "units": ids(units), "order": int(order_type),
		"points": points.duplicate(), "target": target.entity_id if target else 0}


## The same order and point for every unit (stop, attack, guard-in-place...).
static func order_all(player: Player, units: Array, order_type: Order.Type, pos: Vector3, target: Entity = null) -> Dictionary:
	return order(player, units, order_type, [pos], target)


static func rally(player: Player, building: Building, pos: Vector3) -> Dictionary:
	return {"type": "rally", "player": player.id, "building": building.entity_id, "pos": pos}


static func train(player: Player, building: Building, unit_id: String) -> Dictionary:
	return {"type": "train", "player": player.id, "building": building.entity_id, "unit": unit_id}


static func cancel(player: Player, building: Building, index := -1) -> Dictionary:
	return {"type": "cancel", "player": player.id, "building": building.entity_id, "index": index}


static func place(player: Player, builder: Unit, building_id: String, pos: Vector3, yaw := 0.0) -> Dictionary:
	return {"type": "place", "player": player.id, "builder": builder.entity_id, "building": building_id, "pos": pos, "yaw": yaw}


static func sell(player: Player, building: Building) -> Dictionary:
	return {"type": "sell", "player": player.id, "building": building.entity_id}


static func power(player: Player, power_id: String, pos := Vector3.ZERO) -> Dictionary:
	return {"type": "power", "player": player.id, "power": power_id, "pos": pos}


## Fire a charged superweapon at a point (Module 28).
static func superweapon(player: Player, building: Building, pos: Vector3) -> Dictionary:
	return {"type": "superweapon", "player": player.id, "building": building.entity_id, "pos": pos}


## Everyone in the player's tunnel network comes out at this tunnel (Module 27).
static func unload(player: Player, building: Building) -> Dictionary:
	return {"type": "unload", "player": player.id, "building": building.entity_id}


static func ids(entities: Array) -> Array:
	var out := []
	for e in entities:
		if is_instance_valid(e) and e is Entity:
			out.append(e.entity_id)
	return out
