class_name AIPlayer
extends RefCounted
## Computer opponent. Plays through the same commands the human's interface issues (GameSession.issue: place,
## train, unit orders, rally points) and never gets free money or vision.
##
##   Base     follows a build order (rebuilding anything lost), keeps power positive, keeps a Builder,
##            repairs damaged buildings
##   Economy  keeps Oil Trucks harvesting
##   Army     trains a mix of units (more anti-air when the enemy has aircraft), gathers them at a staging
##            point and attacks in waves that grow over time; pulls everything back to defend the base
##   Powers   (Module 26) airstrikes on the richest group of enemies, field repair where its forces are hurt,
##            a supply drop when broke, a recon sweep ahead of its attack; saves up for the airstrike
##   Superweapon (Module 28) built late in the build order, fired at the richest enemy group when ready
##   Rebels   (Module 27) keeps a few Hijackers that steal enemy vehicles near them; builds a Black Market
##            and Tunnels (factions without Power Plants skip the power checks)
##   Team     with teammates (Module 21): attacks what an allied computer's wave is attacking, joins an
##            ally's wave early with a smaller one, and sends its home army to a teammate's base under attack

const DIFFICULTY := {
	"easy":   {"think": 2.5, "trucks": 1, "builders": 1, "first_wave": 420.0, "wave": 5, "wave_growth": 1, "queue": 1, "defenses": 1, "hijackers": 0},
	"normal": {"think": 1.0, "trucks": 2, "builders": 1, "first_wave": 270.0, "wave": 8, "wave_growth": 2, "queue": 2, "defenses": 2, "hijackers": 1},
	"hard":   {"think": 0.5, "trucks": 3, "builders": 2, "first_wave": 200.0, "wave": 8, "wave_growth": 3, "queue": 2, "defenses": 3, "hijackers": 3},
}
## Build order by building name (the faction prefix is added); entries the faction doesn't have are skipped.
## Counts are cumulative: the second "power_plant" means "have two".
const BUILD_ORDER := ["power_plant", "refinery", "barracks", "power_plant", "refinery", "war_factory",
	"DEFENSE", "helipad", "black_market", "power_plant", "war_factory", "tunnel", "DEFENSE", "power_plant", "DEFENSE",
	"barracks", "tunnel", "orbital_uplink", "missile_silo", "scud_battery"]
const HIJACK_RANGE := 70.0
const COUNTER_BASE := 0.3
const AIR_DEMAND := 0.5          # anti-air wanted per known enemy aircraft (x damage vs air)
const REFERENCE_UNIT_COST := 680.0  # average fighting unit cost of the Alliance and the Federation           # unit choice weight = this + how well it hurts the enemy army          # hijackers go after enemy vehicles this close
const BASE_RADIUS := 45.0           # enemies this close to the HQ mean the base is under attack
const MAX_TRUCKS := 5
const CORE_STEPS := 5               # the first build order steps get money before the army
const POWER_MARGIN := 2             # build a Power Plant before power would drop below this
const HELP_RANGE := 230.0           # help teammates whose base is at most this far away
const STRIKE_MIN_VALUE := 1800.0    # an airstrike needs at least this much enemy value under it
const SUPERWEAPON_MIN_VALUE := 3000.0  # ...and a superweapon this much
const REPAIR_MIN_MISSING := 700.0   # field repair needs at least this much missing health in range
const SUPPLY_BELOW := 600           # supply drop when money is below this
const WAVE_PATIENCE := 150.0        # seconds after a wave: attack with at least the first wave's size even if
                                    # the army never reaches the (growing) wave size, so a beaten-back AI
                                    # keeps attacking instead of waiting forever

var session: GameSession
var player: Player
var difficulty := "normal"
var settings: Dictionary
var waves_sent := 0
var wave_units: Array[Unit] = []    # the attack in progress
var defending := false
var helping := false                # the home army is helping a teammate's base
var wave_target: Entity = null      # what the current wave was sent at
var last_wave_time := 0.0           # when the last wave was launched (game seconds)
var decisions: Array[String] = []   # what the AI decided, for tests and debugging
var powers_used: Array[String] = []  # commander powers used, in order

var _prefix := ""
var _think_timer := 0.0
var _home := Vector3.ZERO
var _toward := Vector3.FORWARD      # from the base toward the middle of the map
var _staging := Vector3.ZERO
# what the enemy builds: the types of the last SEEN_SAMPLE different enemy fighting units we have seen
const SEEN_SAMPLE := 40
var _seen_kinds: Array[String] = []
var _seen_ids: Array[int] = []


func _init(p_session: GameSession, p_player: Player, p_difficulty := "normal") -> void:
	session = p_session
	player = p_player
	player.is_ai = true
	difficulty = p_difficulty if DIFFICULTY.has(p_difficulty) else "normal"
	settings = DIFFICULTY[difficulty]
	_prefix = GameData.faction(player.faction_id).get("builder", "").get_slice("_", 0) + "_"
	_think_timer = float(player.id) * 0.13      # don't think on the same step as other AIs


const SAVE_FIELDS := ["waves_sent", "wave_units", "defending", "helping", "wave_target", "decisions", "powers_used", "_think_timer", "_home", "_toward", "_staging", "last_wave_time", "_seen_kinds", "_seen_ids"]


func save_state(s: GameSession) -> Dictionary:
	var d := SaveCodec.pack(self, SAVE_FIELDS, s)
	d["player"] = player.id
	d["difficulty"] = difficulty
	return d


func load_state(d: Dictionary, s: GameSession) -> void:
	SaveCodec.unpack(self, d, SAVE_FIELDS, s)


func tick(delta: float) -> void:
	_think_timer -= delta
	if _think_timer > 0.0:
		return
	_think_timer = settings["think"]
	_update_home()
	if hq() == null and _builders().is_empty():
		return        # nothing left to run a base with
	_manage_builders()
	_manage_base()
	_manage_trucks()
	_manage_production()
	_manage_army()
	_manage_hijackers()
	_manage_powers()
	_manage_superweapons()


# ------------------------------------------------------------------ helpers

# ------------------------------------------------------------------ commands (all changes go through these)

func _order(units: Array, type: Order.Type, pos: Vector3, target: Entity = null) -> void:
	session.issue(Command.order_all(player, units, type, pos, target))


func _train(b: Building, unit_id: String) -> String:
	var r: Variant = session.issue(Command.train(player, b, unit_id))
	return r if r is String else "refused"


## True if the site was placed (or, in an online game's client, sent to the host).
func _place(builder: Unit, building_id: String, pos: Vector3, yaw: float) -> bool:
	return session.issue(Command.place(player, builder, building_id, pos, yaw)) != null


func hq() -> Building:
	var list := session.buildings_of(player, "hq")
	return list[0] if not list.is_empty() else null


func _update_home() -> void:
	var h := hq()
	if h:
		_home = h.global_position
	elif not _builders().is_empty():
		_home = _builders()[0].global_position
	var c := Vector3(-_home.x, 0, -_home.z)
	_toward = c.normalized() if c.length() > 1.0 else Vector3.FORWARD
	_staging = session.map.closest_walkable(_home + _toward * 30.0) if session.map else _home


func _id(name: String) -> String:
	if name == "DEFENSE":
		for d in GameData.buildings_of(player.faction_id):
			if d.get("role", "") == "defense":
				return d["id"]
		return ""
	var id := _prefix + name
	return id if not GameData.building(id).is_empty() else ""


func _builders() -> Array[Unit]:
	return _units_where(func(u): return u.has_ability("build"))


func _trucks() -> Array[Unit]:
	return _units_where(func(u): return u.harvester != null)


func army() -> Array[Unit]:
	return _units_where(func(u): return u.can_attack() and not u.has_ability("build") and u.harvester == null)


func _units_where(cond: Callable) -> Array[Unit]:
	var out: Array[Unit] = []
	for u in session.units_of(player):
		if cond.call(u):
			out.append(u)
	return out


func _count(building_id: String, include_sites := true) -> int:
	return session.buildings_of(player, "", not include_sites).filter(func(b): return b.def_id == building_id).size()


func _yaw() -> float:
	return snappedf(atan2(_toward.x, _toward.z), PI / 2.0)


func _note(text: String) -> void:
	decisions.append("%.0fs %s" % [session.sim_time, text])


## The next building the build order wants (power first if it would run short), or "".
func next_building() -> String:
	var pw := session.power_of(player)
	var sites_power := 0
	for b in session.buildings_of(player):
		if not b.is_complete:
			sites_power += b.power
	var want := {}
	var defenses := 0
	for name in BUILD_ORDER:
		var id := _id(name)
		if id == "" or (session.mission and not session.mission.allows(player, id)):
			continue
		if name == "DEFENSE":
			defenses += 1
			if defenses > settings["defenses"]:
				continue
		want[id] = want.get(id, 0) + 1
		if _count(id) < want[id]:
			if _id("power_plant") != "" and id != _id("power_plant"):
				var after: int = pw.x - pw.y + sites_power + int(GameData.building(id).get("power", 0))
				if after < POWER_MARGIN and _count(_id("power_plant")) == _count(_id("power_plant"), false):
					return _id("power_plant")
			return id
	return ""


## Where a new building goes: refineries near oil, defenses out front, the rest around the HQ.
func _spot_for(id: String) -> Vector3:
	var near := _home + _toward * 16.0
	var role: String = GameData.building(id).get("role", "")
	if role == "refinery":
		# the nearest field with oil that doesn't have one of our refineries yet
		var best_d := INF
		for f in session.oil_fields:
			if f.is_empty():
				continue
			var served := session.buildings_of(player, "refinery").any(func(r): return r.surface_distance(f.position) < 20.0)
			var d := f.position.distance_to(_home)
			if not served and d < best_d:
				best_d = d
				near = f.position + (_home - f.position).normalized() * 13.0
	elif role == "defense":
		var side := Vector3(-_toward.z, 0, _toward.x) * (float(_count(id)) - 0.5) * 14.0
		near = _home + _toward * 28.0 + side
	return session.find_building_spot(id, near, _yaw(), 50.0)


# ------------------------------------------------------------------ base

func _manage_builders() -> void:
	var h := hq()
	if h == null or not h.is_complete:
		return
	var have := _builders().size() + h.queue.count(GameData.faction(player.faction_id)["builder"])
	if have < settings["builders"]:
		var problem := _train(h, GameData.faction(player.faction_id)["builder"])
		if problem == "":
			_note("train builder")


func _manage_base() -> void:
	var builders := _builders()
	if builders.is_empty():
		return
	var idle := builders.filter(func(u): return u.order.type == Order.Type.NONE)
	if idle.is_empty():
		return
	# finish construction sites first (their builder may have died)
	for b in session.buildings_of(player):
		if not b.is_complete:
			_order([idle[0]], Order.Type.BUILD, b.global_position, b)
			return
	var id := next_building()
	if id != "" and session.build_problem(player, id) == "":
		var spot := _spot_for(id)
		if spot != Vector3.INF and _place(idle[0], id, spot, _yaw()):
			_note("build %s" % id)
			return
	# repair
	for b in session.buildings_of(player, "", true):
		if b.health < b.max_health * 0.7 and player.money > 300:
			_order([idle[0]], Order.Type.REPAIR, b.global_position, b)
			return
	# stay out of the way near the HQ
	if idle[0].global_position.distance_to(_home) > 30.0:
		_order([idle[0]], Order.Type.MOVE, session.map.closest_walkable(_home + _toward * 8.0))


func _manage_trucks() -> void:
	var trucks := _trucks()
	for t in trucks:
		if t.order.type == Order.Type.NONE:
			var f := session.best_oil_field_for(t, t.global_position)
			if f:
				_order([t], Order.Type.HARVEST, f.position)
	var refineries := session.buildings_of(player, "refinery", true)
	if refineries.is_empty():
		return
	var queued := 0
	for r in refineries:
		queued += r.queue.size()
	if trucks.size() + queued < mini(settings["trucks"] * refineries.size(), MAX_TRUCKS):
		if _train(refineries[0], GameData.faction(player.faction_id)["harvester"]) == "":
			_note("train truck")


# ------------------------------------------------------------------ army

## Money to keep back from the army: for a new Builder, or the next core building (power, refinery,
## barracks, war factory). Extras (defenses, more factories) wait until the army has what it needs.
func _reserve() -> int:
	if _builders().is_empty():
		return int(GameData.unit(GameData.faction(player.faction_id)["builder"]).get("cost", 0))
	var id := next_building()
	if id == "" or session.build_problem(player, id).begins_with("Needs"):
		return 0
	if army().size() >= wave_size():
		return int(GameData.building(id).get("cost", 0))     # army is big enough: grow the base
	var core := id == _id("power_plant")
	for name in BUILD_ORDER.slice(0, CORE_STEPS):
		if _id(name) == id and _count(id) == 0:
			core = true
	return int(GameData.building(id).get("cost", 0)) if core else 0


func _manage_production() -> void:
	var enemy_air := 0
	var enemy_armor := {}                # armor type -> how many enemy units have it
	var enemy_units := 0
	# what the enemy fields, as far as we know: with fog of war we rarely see much of its army at once, so
	# like a player we remember the last units we've seen (alive or not) as a sample of what it builds
	for e in session.entities:
		if e is Unit and e.player and e.player.is_enemy_of(player) and e.can_attack() and knows(e) \
				and not e.entity_id in _seen_ids:
			_seen_ids.append(e.entity_id)
			_seen_kinds.append(e.def_id)
			if _seen_ids.size() > SEEN_SAMPLE:
				_seen_ids.remove_at(0)
				_seen_kinds.remove_at(0)
	for kind in _seen_kinds:
		var d := GameData.unit(kind)
		if d.get("movement", "") == "air":
			enemy_air += 1
		var a: String = d.get("armor", "")
		enemy_armor[a] = enemy_armor.get(a, 0) + 1
		enemy_units += 1
	var mine := army()
	var reserve := _reserve()
	var factories := session.buildings_of(player, "production", true)
	for b in factories:
		session.issue(Command.rally(player, b, _staging))
	# pick the unit the army needs most across all factories, and save up for it rather than
	# filling up on whatever is cheapest
	for i in factories.size():
		var best := ""
		var best_b: Building = null
		var best_score := INF
		for b in factories:
			if b.queue.size() >= settings["queue"]:
				continue
			for d in GameData.units_built_at(b.def_id):
				var id: String = d["id"]
				if d.get("weapons", []).is_empty() or session.production_problem(b, id) in ["Not ready", "Not built here", "Queue full"] \
						or session.production_problem(b, id).begins_with("Needs"):
					continue
				var weight := 1.0
				# favour what hurts the enemy's army most (Module 27)
				if enemy_units >= 4:
					weight = COUNTER_BASE + _effectiveness(d, enemy_armor, enemy_units)
				var anti_air: bool = d["weapons"].any(func(w): return "air" in GameData.weapon(w).get("targets", []))
				if anti_air:
					if enemy_air >= 2:
						# the more aircraft the enemy has, the more anti-air we want, weighted by how hard this
						# unit hits aircraft (a flak gun far more than a rocket team)
						var vs_air := GameData.multiplier(GameData.weapon(d["weapons"][0]).get("type", ""), "air")
						weight = maxf(weight, 1.0 + AIR_DEMAND * enemy_air * vs_air)
					elif GameData.weapon(d["weapons"][0]).get("type", "") == "anti_air":
						# a dedicated anti-air unit is a poor buy with no aircraft about; dual-purpose
						# weapons such as rocket teams keep their anti-ground weight
						weight *= 0.5
				var have := 0
				for u in mine:
					if u.def_id == id:
						have += 1
				for f in factories:
					have += f.queue.count(id)
				var score := (have + 1.0) / weight
				if score < best_score:
					best_score = score
					best = id
					best_b = b
		if best == "" or player.money - reserve < int(GameData.unit(best).get("cost", 0)):
			return
		_train(best_b, best)


## How hard a unit's main weapon hits the enemy army on average (1 = full damage against everything).
func _effectiveness(d: Dictionary, armor: Dictionary, total: int) -> float:
	var w := GameData.weapon(d["weapons"][0])
	var sum := 0.0
	for a in armor:
		sum += GameData.multiplier(w.get("type", ""), a) * armor[a]
	return sum / maxf(total, 1.0)


func _enemies_near(p: Vector3, r: float) -> Array[Entity]:
	var out: Array[Entity] = []
	for e in session.entities:
		if e.player and e.player.is_enemy_of(player) and e.is_alive() and knows(e) \
				and Vector2(e.global_position.x - p.x, e.global_position.z - p.z).length() < r:
			out.append(e)
	return out


## Whether our team knows about this entity (fog of war, Module 31): seen now, or a building seen before.
func knows(e: Entity) -> bool:
	return session.fog == null or session.fog.knows(player.team, e)


## Where to look for the enemy when we know of none (fog of war): the nearest start position that isn't
## ours or a teammate's and that our team hasn't explored yet (a start seen empty once stays crossed off, so
## waves don't swing between two empty corners), else the farthest start that isn't ours.
func scout_point() -> Vector3:
	if session.map == null:
		return Vector3.INF
	var best := Vector3.INF
	var best_d := INF
	var far := Vector3.INF
	var far_d := -1.0
	for s in session.map.get_start_positions():
		var ours := false
		for p in session.players:
			if p.team == player.team and session.nearest_building(p, s) != null \
					and session.nearest_building(p, s).global_position.distance_to(s) < 40.0:
				ours = true
		if ours:
			continue
		if s.distance_to(_home) > far_d:
			far_d = s.distance_to(_home)
			far = s
		if session.fog and session.fog.is_explored(player.team, s):
			continue
		if s.distance_to(_home) < best_d:
			best_d = s.distance_to(_home)
			best = s
	if best != Vector3.INF:
		return best
	return far if far != Vector3.INF else session.map.closest_walkable(Vector3.ZERO)


## Where a wave goes: its target, or (knowing no enemy) the place to scout.
func _wave_point(target: Entity) -> Vector3:
	return target.global_position if target else (scout_point() if session.fog else Vector3.INF)


## The enemy thing to attack next: the closest enemy building to our base, else the closest unit.
func attack_target() -> Entity:
	var best: Entity = null
	var best_d := INF
	for e in session.entities:
		if not (e.player and e.player.is_enemy_of(player) and e.is_alive() and knows(e)):
			continue
		var d := e.global_position.distance_to(_home) + (0.0 if e is Building else 1000.0)
		if d < best_d:
			best_d = d
			best = e
	return best


# ------------------------------------------------------------------ team

## Teammates still in the game.
func allies() -> Array[Player]:
	var out: Array[Player] = []
	for p in session.players:
		if p != player and p.team == player.team and not p.defeated:
			out.append(p)
	return out


## Computer teammates.
func ally_ais() -> Array:
	return session.ais.filter(func(a): return a != self and a.player.team == player.team and not a.player.defeated)


## The target of an allied computer's wave that is on its way, or null.
func ally_wave_target() -> Entity:
	for a in ally_ais():
		if not a.wave_units.is_empty() and is_instance_valid(a.wave_target) and a.wave_target.is_alive():
			return a.wave_target
	return null


## What our wave should attack: the same as a teammate's wave if there is one, else attack_target().
func team_target() -> Entity:
	var t := ally_wave_target()
	return t if t else attack_target()


## Where a nearby teammate's base is under attack (two or more enemies by its HQ), or Vector3.INF.
func ally_under_attack() -> Vector3:
	for p in allies():
		var hqs := session.buildings_of(p, "hq")
		if hqs.is_empty() or hqs[0].global_position.distance_to(_home) > HELP_RANGE:
			continue
		var near := _enemies_near(hqs[0].global_position, BASE_RADIUS)
		if near.size() >= 2:
			return near[0].global_position
	return Vector3.INF


func wave_size() -> int:
	return roundi((int(settings["wave"]) + waves_sent * int(settings["wave_growth"])) * _cheapness())


## Factions with cheap units (Rebels) attack with more of them: wave sizes scale with REFERENCE_UNIT_COST
## over the faction's average fighting unit cost (about 1 for the Alliance and the Federation).
func _cheapness() -> float:
	var total := 0.0
	var n := 0
	for d in GameData.units_of(player.faction_id):
		if not d.get("weapons", []).is_empty():
			total += float(d.get("cost", 0))
			n += 1
	return clampf(REFERENCE_UNIT_COST / (total / n), 0.75, 2.0) if n > 0 and total > 0.0 else 1.0


func _manage_army() -> void:
	wave_units.assign(wave_units.filter(func(u): return is_instance_valid(u) and u.is_alive()))
	var units := army()
	# defend: everything near home goes for intruders
	var intruders := _enemies_near(_home, BASE_RADIUS)
	if not intruders.is_empty():
		var at := intruders[0].global_position
		for u in units:
			if u in wave_units and u.global_position.distance_to(_home) > BASE_RADIUS * 2.0:
				continue
			if u.order.type != Order.Type.ATTACK_MOVE or u.order.target_pos.distance_to(at) > 15.0:
				_order([u], Order.Type.ATTACK_MOVE, at)
		if not defending:
			_note("defend against %d" % intruders.size())
		defending = true
		return
	if defending:
		defending = false
		for u in units:
			if not u in wave_units:
				_order([u], Order.Type.MOVE, _staging)
	# keep the current wave pushing
	if not wave_units.is_empty():
		var target := team_target()
		var at := _wave_point(target)
		if at == Vector3.INF:
			return
		for u in wave_units:
			if u.order.type == Order.Type.NONE or u.order.type == Order.Type.MOVE \
					or (target == null and u.order.target_pos.distance_to(at) > 15.0):
				_order([u], Order.Type.ATTACK_MOVE, at)
		if wave_units.size() >= 3 or units.size() - wave_units.size() < wave_size() / 2:
			return
		wave_units.clear()      # wave mostly gone: start gathering the next one
	var home_army := units.filter(func(u): return not u in wave_units)
	# help a teammate whose base is under attack
	var help := ally_under_attack()
	if help != Vector3.INF and not home_army.is_empty():
		for u in home_army:
			if u.order.type != Order.Type.ATTACK_MOVE or u.order.target_pos.distance_to(help) > 15.0:
				_order([u], Order.Type.ATTACK_MOVE, help)
		if not helping:
			_note("help ally with %d units" % home_army.size())
		helping = true
		return
	helping = false
	# gather and launch
	for u in home_army:
		if u.order.type == Order.Type.NONE and u.global_position.distance_to(_staging) > 18.0:
			_order([u], Order.Type.MOVE, _staging)
	var joining := ally_wave_target() != null and session.sim_time >= float(settings["first_wave"]) * 0.75 \
		and home_army.size() >= maxi(wave_size() / 2, 3)
	var impatient := waves_sent > 0 and session.sim_time - last_wave_time >= WAVE_PATIENCE \
		and home_army.size() >= int(settings["wave"])
	if (session.sim_time >= settings["first_wave"] and home_army.size() >= wave_size()) or joining or impatient:
		var target := team_target()
		var at := _wave_point(target)
		if at != Vector3.INF:
			waves_sent += 1
			last_wave_time = session.sim_time
			wave_target = target
			wave_units.assign(home_army)
			for u in wave_units:
				_order([u], Order.Type.ATTACK_MOVE, at)
			_note("wave %d: %d units -> %s%s" % [waves_sent, wave_units.size(), target.def_id if target else "scouting", " (with ally)" if joining else ""])


# ------------------------------------------------------------------ hijackers (Module 27)

func hijackers() -> Array[Unit]:
	return _units_where(func(u): return u.has_ability("hijack"))


func _manage_hijackers() -> void:
	var kind := ""
	for d in GameData.units_of(player.faction_id):
		if "hijack" in d.get("abilities", []):
			kind = d["id"]
	if kind == "" or int(settings["hijackers"]) <= 0:
		return
	var mine := hijackers()
	var queued := 0
	var barracks: Building = null
	for b in session.buildings_of(player, "production", true):
		queued += b.queue.count(kind)
		if barracks == null and session.production_problem(b, kind) == "":
			barracks = b
	if mine.size() + queued < int(settings["hijackers"]) and barracks and army().size() >= 4 \
			and player.money - _reserve() >= int(GameData.unit(kind).get("cost", 0)):
		if _train(barracks, kind) == "":
			_note("train hijacker")
	var taken := {}
	for h in mine:
		if h.order.type == Order.Type.HIJACK and is_instance_valid(h.order.target):
			taken[h.order.target] = true
	for h in mine:
		if h.order.type == Order.Type.HIJACK:
			continue
		var best: Unit = null
		var best_d := HIJACK_RANGE
		for u in session.units_near(h.global_position, HIJACK_RANGE):
			if taken.has(u) or not session.can_hijack(h, u):
				continue
			var d := u.global_position.distance_to(h.global_position)
			if d < best_d:
				best_d = d
				best = u
		if best:
			taken[best] = true
			_order([h], Order.Type.HIJACK, best.global_position, best)
			_note("hijack %s" % best.def_id)
		elif h.order.type == Order.Type.NONE:
			# tag along behind the attack, or wait with the army
			var follow := _staging
			if not wave_units.is_empty() and is_instance_valid(wave_units[0]):
				follow = wave_units[0].global_position - _toward * 8.0
			if h.global_position.distance_to(follow) > 15.0:
				_order([h], Order.Type.MOVE, session.map.closest_walkable(follow))


# ------------------------------------------------------------------ commander powers (Module 26)

func _manage_powers() -> void:
	if player.command_points <= 0:
		return
	var by_effect := {}
	for d in GameData.powers_of(player.faction_id):
		by_effect[d["effect"]] = d
	# keep points for the airstrike unless it is cooling down anyway
	var reserve := 0
	if by_effect.has("bombard"):
		var strike: Dictionary = by_effect["bombard"]
		if player.power_cooldown(strike["id"], session.sim_time) <= 0.0:
			if player.command_points >= int(strike["cost"]):
				var at := _strike_point(float(strike.get("radius", 10.0)))
				if at != Vector3.INF and _cast(strike, at):
					return
			reserve = int(strike["cost"])
	for effect in ["repair", "money", "spot"]:
		if not by_effect.has(effect):
			continue
		var d: Dictionary = by_effect[effect]
		if player.command_points - int(d["cost"]) < reserve:
			continue
		if session.power_problem(player, d["id"]) != "":
			continue
		var at := Vector3.INF
		match effect:
			"repair":
				at = _repair_point(float(d.get("radius", 15.0)))
			"money":
				at = _home if player.money < SUPPLY_BELOW else Vector3.INF
			"spot":
				if not wave_units.is_empty() and is_instance_valid(wave_target) and wave_target.is_alive() \
						and _enemies_near(wave_target.global_position, float(d.get("radius", 25.0))).size() >= 3:
					at = wave_target.global_position
		if at != Vector3.INF and _cast(d, at):
			return


## Fire every ready superweapon (Module 28) where it would destroy the most enemy value.
func _manage_superweapons() -> void:
	for b in session.superweapons():
		if b.player != player or session.superweapon_time_left(b) > 0.0:
			continue
		var sw := session.superweapon_of(b)
		var r := float(sw.get("radius", 10.0)) + float(GameData.weapon(sw["weapon"]).get("splash", 0.0)) * 0.5
		var at := _strike_point(r, SUPERWEAPON_MIN_VALUE)
		if at == Vector3.INF:
			continue
		var res: Variant = session.issue(Command.superweapon(player, b, at))
		if res is String and res == "":
			powers_used.append(b.def_id)
			_note("superweapon %s at (%d, %d)" % [b.def_id, at.x, at.z])


func _cast(d: Dictionary, at: Vector3) -> bool:
	var r: Variant = session.issue(Command.power(player, d["id"], at))
	if r is String and r == "":
		powers_used.append(d["id"])
		_note("power %s at (%d, %d)" % [d["id"], at.x, at.z])
		return true
	return false


## The point where an airstrike would destroy the most enemy value (by cost), or INF if nothing is worth it.
func _strike_point(r: float, min_value := STRIKE_MIN_VALUE) -> Vector3:
	var best := Vector3.INF
	var best_value := min_value
	var enemies := session.entities.filter(func(e): return e.player and e.player.is_enemy_of(player) and e.is_alive() and knows(e) \
		and not (e is Unit and e.is_flying()))
	for e in enemies:
		var value := 0.0
		for o in enemies:
			if GameSession._flat_distance(o.global_position, e.global_position) <= r * 0.8:
				value += float(o.def.get("cost", 0)) * (0.5 if o is Building else 1.0)
		if value > best_value:
			best_value = value
			best = e.global_position
	return best


## The point where field repair would restore the most missing health, or INF.
func _repair_point(r: float) -> Vector3:
	var best := Vector3.INF
	var best_missing := REPAIR_MIN_MISSING
	var mine := session.entities.filter(func(e): return e.player == player and e.is_alive() and e.health < e.max_health * 0.7 \
		and not (e is Building and not e.is_complete))
	for e in mine:
		var missing := 0.0
		for o in mine:
			if GameSession._flat_distance(o.global_position, e.global_position) <= r * 0.8:
				missing += o.max_health - o.health
		if missing > best_missing:
			best_missing = missing
			best = e.global_position
	return best
