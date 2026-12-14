class_name MissionAutopilot
extends RefCounted
## Plays a mission in the human player's seat (Module 30), for tests and tools/campaign_check.sh: proof that
## each campaign mission can be won. Objectives may carry an "auto" hint, which only the autopilot reads:
##   {"move": area, "tag"?: tag}   send the army (or the tagged units) to an area
##   {"hold": area}                keep the army in an area
##   {"attack": tag}               attack the tagged things (then any enemy building, nearest first)
## In missions where the player has a base, a hard computer player runs the base and the army instead (it
## attacks every enemy, scripted ones too). It acts through ordinary commands.

const EVERY := 3.0

var session: GameSession
var mission: Mission
var player: Player
var ai: AIPlayer
var _next := 0.0
var _target: Entity


func _init(p_session: GameSession, p_mission: Mission, slot := 0) -> void:
	session = p_session
	mission = p_mission
	player = session.players[slot]
	if mission.data["players"][slot].get("base", false):
		ai = session.add_ai(player, "hard")


func army() -> Array[Unit]:
	var out: Array[Unit] = []
	for u in session.units_of(player):
		if u.can_attack() and not u.has_ability("build") and u.harvester == null:
			out.append(u)
	return out


## The objective it works on: the first active primary objective with a hint.
func current() -> Dictionary:
	for o in mission.data.get("objectives", []):
		if o.has("auto") and o.get("primary", true) and mission.objectives[o["id"]]["state"] == "active":
			return o["auto"]
	return {}


func tick() -> void:
	if session.is_over or session.sim_time < _next:
		return
	_next = session.sim_time + EVERY
	var hint := current()
	var units := army()
	if hint.is_empty() or units.is_empty():
		return
	if ai and hint.has("attack"):
		return
	if hint.has("move"):
		var tagged := mission._alive(hint["tag"]) if hint.has("tag") else []
		var movers := units.filter(func(u): return tagged.is_empty() or u in tagged) if hint.has("tag") else units
		if hint["move"] == "pickup" or not hint.has("tag"):
			movers = session.units_of(player)          # bring everyone (prisoners too)
		var to := mission._point(hint["move"])
		var away := movers.filter(func(u): return not mission.in_area(u.global_position, hint["move"]))
		if not away.is_empty():
			session.issue(Command.order_all(player, away, Order.Type.ATTACK_MOVE if hint["move"] != "pickup" else Order.Type.MOVE, to))
	elif hint.has("hold"):
		var to := mission._point(hint["hold"])
		var away := units.filter(func(u): return not mission.in_area(u.global_position, hint["hold"]) and not u.is_moving())
		if not away.is_empty():
			session.issue(Command.order_all(player, away, Order.Type.ATTACK_MOVE, to))
	elif hint.has("attack"):
		if not _alive(_target):
			_target = _nearest(mission._alive(hint["attack"]), units[0].global_position)
			if _target == null:
				_target = _nearest(_enemy_buildings(), units[0].global_position)
		if _target == null:
			return
		# fight the way there (attack-move), then attack the target itself
		var at := _target.global_position
		var far := units.filter(func(u): return u.global_position.distance_to(at) > 22.0 and u.order.type != Order.Type.ATTACK_MOVE)
		var near := units.filter(func(u): return u.global_position.distance_to(at) <= 22.0 and u.order.type != Order.Type.ATTACK)
		if not far.is_empty():
			session.issue(Command.order_all(player, far, Order.Type.ATTACK_MOVE, at))
		if not near.is_empty():
			session.issue(Command.order(player, near, Order.Type.ATTACK, [], _target))


func _alive(e: Entity) -> bool:
	return e != null and is_instance_valid(e) and e.is_alive()


func _enemy_buildings() -> Array:
	var out := []
	for p in session.players:
		if p.team != player.team:
			out.append_array(session.buildings_of(p))
	return out


func _nearest(list: Array, from: Vector3) -> Entity:
	var best: Entity = null
	var d := INF
	for e in list:
		if _alive(e) and e.global_position.distance_to(from) < d:
			d = e.global_position.distance_to(from)
			best = e
	return best
