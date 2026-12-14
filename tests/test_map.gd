extends TestCase
## Module 4: terrain, map features and navigation. Goal: a unit can reach any open spot on the map.

const MAP_SCENE := "res://scenes/maps/desert_crossing.tscn"
const SAMPLE_STEP := 5.0
const CLEARANCE := 1.5   # extra margin around obstacles/ridges when picking "open" test spots


func _spawn_map(scene := MAP_SCENE) -> GameMap:
	var map := (load(scene) as PackedScene).instantiate() as GameMap
	tree.root.add_child(map)
	var waited := 0
	while not map.is_navigation_ready and waited < 300:
		await tree.process_frame
		waited += 1
	check(map.is_navigation_ready, "navigation became ready")
	return map


func _free(map: GameMap) -> void:
	map.queue_free()
	await wait_frames(2)
	# the navigation server drops the old map's region on a later physics frame; until then it would join
	# the next map's paths
	for i in 4:
		await tree.physics_frame


## Distance from the end of a path to the target, or INF if no path.
func _miss(map: GameMap, from: Vector3, to: Vector3) -> float:
	var path := map.find_path(from, to)
	if path.is_empty():
		return INF
	var end := path[path.size() - 1]
	return Vector2(end.x, end.z).distance_to(Vector2(to.x, to.z))


func test_map_builds_quickly_and_matches_definition() -> void:
	var map: GameMap = await _spawn_map()
	check_eq(map.map_name, "Desert Crossing", "map name")
	check_eq(map.get_start_positions().size(), 2, "two start positions")
	check_eq(map.get_oil_field_positions().size(), 7, "seven oil fields")
	check(map.build_time_ms + map.bake_time_ms < 3000, "map loads in under 3 s (%d ms)" % (map.build_time_ms + map.bake_time_ms))
	check(map.trees.size() > 60, "trees were placed (%d)" % map.trees.size())
	check(map.obstacles.size() > 25, "rocks and props were placed (%d)" % map.obstacles.size())
	check(map.get_bounds().size.x > 150.0, "playable area is large")
	await _free(map)


func test_bases_and_oil_are_flat() -> void:
	var map: GameMap = await _spawn_map()
	for p in map.get_start_positions() + map.get_oil_field_positions():
		for off in [Vector2.ZERO, Vector2(8, 0), Vector2(0, -8), Vector2(-6, 6)]:
			var q: Vector2 = Vector2(p.x, p.z) + off
			check(absf(map.height_at(q.x, q.y)) < 0.25, "flat ground at %s (h=%.2f)" % [q, map.height_at(q.x, q.y)])
			check(map.terrain.normal_at(q.x, q.y).y > 0.98, "level ground at %s" % q)
	await _free(map)


func test_terrain_height_matches_collision() -> void:
	var map: GameMap = await _spawn_map()
	# new collision shapes join the physics space on the next physics steps
	await tree.physics_frame
	await tree.physics_frame
	var space := map.get_world_3d().direct_space_state
	for p in [Vector2(-20, -20), Vector2(30, 5), Vector2(-50, 20), Vector2(0, 47)]:
		var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 50, p.y), Vector3(p.x, -50, p.y))
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			check(false, "ray hits terrain at %s" % p)
			continue
		check(absf(hit["position"].y - map.height_at(p.x, p.y)) < 0.15,
			"height_at agrees with collision at %s (%.2f vs %.2f)" % [p, map.height_at(p.x, p.y), hit["position"].y])
	await _free(map)


func test_bases_connect_to_each_other_and_to_every_oil_field() -> void:
	var map: GameMap = await _spawn_map()
	var starts := map.get_start_positions()
	var miss := _miss(map, starts[0], starts[1])
	check(miss < 1.5, "path from base 1 to base 2 (miss %.2f m)" % miss)
	var path := map.find_path(starts[0], starts[1])
	var length := 0.0
	for i in range(1, path.size()):
		length += path[i - 1].distance_to(path[i])
	var straight := starts[0].distance_to(starts[1])
	check(length < straight * 1.5, "route between bases is direct enough (%.0f m vs %.0f m straight)" % [length, straight])
	for oil in map.get_oil_field_positions():
		for s in starts:
			# trucks drive to the edge of the field, not onto the pump jack
			var target := oil + Vector3(-4, 0, 0).rotated(Vector3.UP, atan2(oil.x, oil.z))
			var m := _miss(map, s, target)
			check(m < 1.5, "oil field %s reachable from %s (miss %.2f m)" % [oil, s, m])
	await _free(map)


func test_ridges_and_edges_block_movement() -> void:
	var map: GameMap = await _spawn_map()
	# crest points of the long ridges and the rim
	for p in [Vector2(-50, 16.5), Vector2(50, -16.5), Vector2(12.5, 61.5), Vector2(-12.5, -61.5), Vector2(-98, 0), Vector2(0, 98)]:
		var q := map.ground(p)
		var closest := map.closest_walkable(q)
		check(Vector2(closest.x, closest.z).distance_to(p) > 2.5, "not walkable at %s" % p)
	# going around a ridge is longer than going straight through it
	var a := map.ground(Vector2(-50, 4))
	var b := map.ground(Vector2(-50, 30))
	var path := map.find_path(a, b)
	var length := 0.0
	for i in range(1, path.size()):
		length += path[i - 1].distance_to(path[i])
	check(length > a.distance_to(b) * 1.5, "path detours around the ridge (%.0f m vs %.0f m)" % [length, a.distance_to(b)])
	await _free(map)


func test_every_open_spot_is_reachable() -> void:
	var map: GameMap = await _spawn_map()
	var start := map.get_start_positions()[0]
	var bounds := map.get_bounds().grow(-3.0)
	var tested := 0
	var failed: Array[String] = []
	var x := bounds.position.x
	while x <= bounds.end.x:
		var z := bounds.position.y
		while z <= bounds.end.y:
			var p := Vector2(x, z)
			z += SAMPLE_STEP
			if not _is_open(map, p):
				continue
			tested += 1
			var target := map.ground(p)
			var closest := map.closest_walkable(target)
			if Vector2(closest.x, closest.z).distance_to(p) > 1.0:
				failed.append("%s: not on the navigation mesh" % p)
				continue
			var miss := _miss(map, start, target)
			if miss > 1.5:
				failed.append("%s: path ends %.1f m short" % [p, miss])
		x += SAMPLE_STEP
	check(tested >= 600, "tested a dense grid of open spots (%d)" % tested)
	check(failed.is_empty(), "%d of %d open spots unreachable, e.g. %s" % [failed.size(), tested, failed.slice(0, 5)])
	await _free(map)


func _is_open(map: GameMap, p: Vector2) -> bool:
	var t := map.terrain
	for dx in [-CLEARANCE - 1.0, 0.0, CLEARANCE + 1.0]:
		for dz in [-CLEARANCE - 1.0, 0.0, CLEARANCE + 1.0]:
			if t.is_blocked(p.x + dx, p.y + dz):
				return false
	if t.normal_at(p.x, p.y).y < cos(deg_to_rad(GameMap.NAV_MAX_SLOPE - 8.0)):
		return false
	for o in map.obstacles:
		if p.distance_to(o["pos"]) < o["radius"] + GameMap.NAV_AGENT_RADIUS + CLEARANCE:
			return false
	return true


func test_map_is_deterministic() -> void:
	var a := TerrainBuilder.new(_def())
	a.build()
	var b := TerrainBuilder.new(_def())
	b.build()
	check(a.heights == b.heights, "same definition gives the same terrain")
	var d := _def()
	d["seed"] = 99
	var c := TerrainBuilder.new(d)
	c.build()
	check(a.heights != c.heights, "a different seed gives different terrain")


func _def() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/desert_crossing.json"))


func test_walkable_grid_matches_navigation_mesh() -> void:
	var map: GameMap = await _spawn_map()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var b := map.get_bounds()
	var on_mesh := func(x: float, z: float) -> bool:
		var q: Vector3 = map.walkable_below(Vector3(x, map.height_at(x, z), z))
		return Vector2(q.x - x, q.z - z).length() < 0.05
	var agree := 0
	var n := 0
	while n < 2000:
		var x := rng.randf_range(b.position.x, b.end.x)
		var z := rng.randf_range(b.position.y, b.end.y)
		var inside: bool = on_mesh.call(x, z)
		# skip samples near a mesh edge, where a 0.5 m cell can go either way
		var clear := true
		for off in [Vector2(0.75, 0), Vector2(-0.75, 0), Vector2(0, 0.75), Vector2(0, -0.75)]:
			if on_mesh.call(x + off.x, z + off.y) != inside:
				clear = false
		if not clear:
			continue
		n += 1
		if inside == map.is_walkable(x, z):
			agree += 1
	check(float(agree) / n > 0.99, "walkable grid agrees with the navigation mesh (%d of %d samples)" % [agree, n])
	for sp in map.get_start_positions():
		check(map.is_walkable(sp.x, sp.z), "start position is walkable")
	check(not map.is_walkable(-50, 16.5), "ridge top is not walkable")
	check(not map.is_walkable(-200, 0), "outside the map is not walkable")
	await _free(map)


## Module 21: every other map is playable too: flat bases and oil fields, every base reaches every other base
## and every oil field, nearly every open spot is reachable, and it loads fast enough.
func test_new_maps_are_playable() -> void:
	for scene in Game.MAPS:
		if scene == MAP_SCENE:
			continue
		var map: GameMap = await _spawn_map(scene)
		var name := map.map_name
		var info := Game.map_info(scene)
		check_eq(map.get_start_positions().size(), info["players"], "%s: start positions" % name)
		check(map.build_time_ms + map.bake_time_ms < 5000, "%s loads in under 5 s (%d ms)" % [name, map.build_time_ms + map.bake_time_ms])
		for p in map.get_start_positions() + map.get_oil_field_positions():
			check(absf(map.height_at(p.x, p.z)) < 0.25 and map.terrain.normal_at(p.x, p.z).y > 0.98, "%s: flat at %s" % [name, p])
		var starts := map.get_start_positions()
		for a in starts:
			for b in starts:
				if a != b:
					check(_miss(map, a, b) < 1.5, "%s: base %s reaches base %s" % [name, a, b])
			for oil in map.get_oil_field_positions():
				var target := oil + Vector3(-4, 0, 0).rotated(Vector3.UP, atan2(oil.x, oil.z))
				check(_miss(map, a, target) < 1.5, "%s: oil %s reachable from %s" % [name, oil, a])
		var bounds := map.get_bounds().grow(-3.0)
		var tested := 0
		var failed: Array[String] = []
		var x := bounds.position.x
		while x <= bounds.end.x:
			var z := bounds.position.y
			while z <= bounds.end.y:
				var p := Vector2(x, z)
				z += SAMPLE_STEP * 1.6
				if not _is_open(map, p):
					continue
				tested += 1
				var target := map.ground(p)
				if _miss(map, starts[0], target) > 1.5:
					failed.append(str(p))
			x += SAMPLE_STEP * 1.6
		check(tested >= 150, "%s: tested %d open spots" % [name, tested])
		check(failed.size() <= tested / 100, "%s: %d of %d open spots unreachable, e.g. %s" % [name, failed.size(), tested, failed.slice(0, 5)])
		print("    %s: %d players, %d oil fields, built in %d ms + baked in %d ms, %d/%d spots reachable" % [name,
			starts.size(), map.get_oil_field_positions().size(), map.build_time_ms, map.bake_time_ms, tested - failed.size(), tested])
		await _free(map)
