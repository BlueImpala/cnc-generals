class_name FogOfWar
extends RefCounted
## Fog of war (Module 31), part of the simulation: what each team can see now, the ground it has explored,
## and the enemy buildings it has seen (remembered where they were last seen, even in the fog). Updated
## inside GameSession.step a few times a second from every unit's and building's "sight", so it is the
## same on every machine and in replays; units only pick targets their team can see, and computer
## players only know what their team can see or has seen.
##
## Cells are CELL metres square. Per team: `visible` (1 = seen now) and `explored` (1 = seen at some
## point), PackedByteArrays of w * h cells, row by row from the map's north-west corner.

const CELL := 4.0
const UPDATE := 0.25                  # sim seconds between updates
const BUILDING_SIGHT := 16.0          # for buildings without a "sight" of their own

var origin := Vector2.ZERO            # world x/z of cell (0, 0)'s corner
var w := 0
var h := 0
var visible := {}                     # team -> PackedByteArray
var explored := {}                    # team -> PackedByteArray
var seen_buildings := {}              # team -> {entity id: true}: enemy buildings it has seen (and not seen destroyed)
var reveals: Array = []               # [team, Vector2 xz, radius, until sim time]: recon sweeps
var version := 0                      # goes up on every update (for the views)
var _next := 0.0
var _discs := {}                      # radius in cells -> Array of [dy, half width]


func _init(bounds: Rect2, teams: Array) -> void:
	origin = bounds.position
	w = maxi(1, ceili(bounds.size.x / CELL))
	h = maxi(1, ceili(bounds.size.y / CELL))
	for t in teams:
		add_team(int(t))


func add_team(team: int) -> void:
	if visible.has(team):
		return
	var a := PackedByteArray()
	a.resize(w * h)
	visible[team] = a
	var b := PackedByteArray()
	b.resize(w * h)
	explored[team] = b
	seen_buildings[team] = {}


func cell_of(p: Vector3) -> Vector2i:
	return Vector2i(clampi(floori((p.x - origin.x) / CELL), 0, w - 1), clampi(floori((p.z - origin.y) / CELL), 0, h - 1))


## Whether the team sees this point now.
func sees(team: int, p: Vector3) -> bool:
	var v: PackedByteArray = visible.get(team, PackedByteArray())
	if v.is_empty():
		return true
	var c := cell_of(p)
	return v[c.y * w + c.x] == 1


func is_explored(team: int, p: Vector3) -> bool:
	var v: PackedByteArray = explored.get(team, PackedByteArray())
	if v.is_empty():
		return true
	var c := cell_of(p)
	return v[c.y * w + c.x] == 1


## Whether the team knows about this entity: its own team's, seen now, or an enemy building seen before.
func knows(team: int, e: Entity) -> bool:
	if e.player == null or e.player.team == team:
		return true
	if e is Building and seen_buildings.get(team, {}).has(e.entity_id):
		return true
	return sees(team, e.global_position)


## Light up an area for a team for a while (recon sweep).
func reveal(team: int, p: Vector3, radius: float, until: float) -> void:
	reveals.append([team, Vector2(p.x, p.z), radius, until])


## Called every step; recomputes every UPDATE seconds.
func step(session: GameSession) -> void:
	if session.sim_time < _next:
		return
	_next = session.sim_time + UPDATE
	update(session)


func update(session: GameSession) -> void:
	# (packed arrays are values: work on local copies and store them back)
	var grids := {}
	for t in visible:
		var g := PackedByteArray()
		g.resize(w * h)
		grids[t] = g
	for e in session.entities:
		if e.player == null or not e.is_alive() or not grids.has(e.player.team):
			continue
		var r: float = e.sight if e is Unit else float(e.def.get("sight", BUILDING_SIGHT))
		grids[e.player.team] = _stamp(grids[e.player.team], Vector2(e.global_position.x, e.global_position.z), r)
	reveals = reveals.filter(func(rv): return float(rv[3]) > session.sim_time)
	for rv in reveals:
		if grids.has(int(rv[0])):
			grids[int(rv[0])] = _stamp(grids[int(rv[0])], rv[1], float(rv[2]))
	for t in grids:
		var v: PackedByteArray = grids[t]
		var x: PackedByteArray = explored[t]
		for i in v.size():
			if v[i] == 1:
				x[i] = 1
		visible[t] = v
		explored[t] = x
	# remember the enemy buildings each team sees; forget the ones seen to be gone
	for t in seen_buildings:
		var seen: Dictionary = seen_buildings[t]
		for id in seen.keys():
			var b := session.entity(id)
			if b == null or not b.is_alive():
				var at: Variant = seen[id]
				if at is Vector3 and sees(t, at):
					seen.erase(id)
		for e in session.entities:
			if e is Building and e.player and e.player.team != t and e.is_alive() and sees(t, e.global_position):
				seen[e.entity_id] = e.global_position
	version += 1


func _stamp(a: PackedByteArray, p: Vector2, radius: float) -> PackedByteArray:
	var rc := maxi(1, roundi(radius / CELL))
	var disc: Array = _discs.get(rc, [])
	if disc.is_empty():
		for dy in range(-rc, rc + 1):
			disc.append([dy, int(floor(sqrt(maxf(0.0, rc * rc - dy * dy))))])
		_discs[rc] = disc
	var cx := floori((p.x - origin.x) / CELL)
	var cy := floori((p.y - origin.y) / CELL)
	for row in disc:
		var y: int = cy + row[0]
		if y < 0 or y >= h:
			continue
		var x0 := maxi(0, cx - row[1])
		var x1 := mini(w - 1, cx + row[1])
		var base := y * w
		for x in range(x0, x1 + 1):
			a[base + x] = 1
	return a


func save_state() -> Dictionary:
	var ex := {}
	var vis := {}
	var sb := {}
	for t in explored:
		ex[t] = Marshalls.raw_to_base64((explored[t] as PackedByteArray).compress(FileAccess.COMPRESSION_DEFLATE))
		vis[t] = Marshalls.raw_to_base64((visible[t] as PackedByteArray).compress(FileAccess.COMPRESSION_DEFLATE))
		sb[t] = (seen_buildings[t] as Dictionary).duplicate()
	return {"explored": ex, "visible": vis, "seen": sb, "reveals": reveals.duplicate(true), "next": _next}


func load_state(d: Dictionary, session: GameSession) -> void:
	for t in d.get("explored", {}):
		var team := int(t)
		add_team(team)
		explored[team] = Marshalls.base64_to_raw(d["explored"][t]).decompress(w * h, FileAccess.COMPRESSION_DEFLATE)
	for t in d.get("seen", {}):
		var seen := {}
		for id in d["seen"][t]:
			seen[int(id)] = d["seen"][t][id]
		seen_buildings[int(t)] = seen
	reveals = d.get("reveals", []).duplicate(true)
	_next = float(d.get("next", 0.0))
	if d.has("visible"):
		# what each team saw at the last fog update, exactly: working it out again from where the units are now
		# would see (and explore) more than the saved game did until its next update
		for t in d["visible"]:
			visible[int(t)] = Marshalls.base64_to_raw(d["visible"][t]).decompress(w * h, FileAccess.COMPRESSION_DEFLATE)
		version += 1
	else:
		update(session)     # (saves from before the visible grid was kept)
