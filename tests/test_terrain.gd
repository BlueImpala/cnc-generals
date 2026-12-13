extends TestCase
## Module 16: terrain textures and ground marks. Goal: the map no longer looks like flat colors (textured
## layers in the right places, on both renderers), and battles leave fading marks on the ground.

const MAP_SCENE := "res://scenes/maps/desert_crossing.tscn"
const DT := 1.0 / 30.0
const L := TerrainBuilder.Layer

var map: GameMap
var session: GameSession
var me: Player
var enemy: Player


func _setup() -> void:
	map = (load(MAP_SCENE) as PackedScene).instantiate() as GameMap
	tree.root.add_child(map)
	while not map.is_navigation_ready:
		await tree.process_frame
	await tree.physics_frame
	session = GameSession.new()
	session.set_physics_process(false)
	tree.root.add_child(session)
	me = Player.new(0, "Me", "alliance", 0, true)
	enemy = Player.new(1, "Enemy", "federation", 1)
	var players: Array[Player] = [me, enemy]
	session.setup(map, players)


func _teardown() -> void:
	session.queue_free()
	map.queue_free()
	await wait_frames(2)


func _at(x: float, z: float) -> Vector3:
	return map.ground(Vector2(x, z))


func _weights_at(x: float, z: float) -> PackedFloat32Array:
	var t := map.terrain
	return t.layer_weights(roundi(x + t.size.x / 2.0), roundi(z + t.size.y / 2.0))


func test_texture_arrays() -> void:
	for path in [GameMap.TERRAIN_ALBEDO, GameMap.TERRAIN_NORMAL]:
		var tex := load(path) as TextureLayered
		check(tex != null and tex.get_layered_type() == TextureLayered.LAYERED_TYPE_2D_ARRAY,
			"%s imports as a texture array" % path)
		if tex:
			check_eq(tex.get_layers(), TerrainBuilder.LAYER_COUNT, "%s has one layer per ground type" % path)
			check_eq(tex.get_width(), 512, "%s layers are 512 px" % path)
			check(tex.has_mipmaps(), "%s has mipmaps" % path)


func test_layer_weights_sum_to_one() -> void:
	await _setup()
	var t := map.terrain
	var worst := 0.0
	for iz in range(0, t.depth, 7):
		for ix in range(0, t.width, 7):
			var w := t.layer_weights(ix, iz)
			var sum := 0.0
			for k in TerrainBuilder.LAYER_COUNT:
				check(w[k] >= -0.0001 and w[k] <= 1.0001, "weights stay in 0..1")
				sum += w[k]
			worst = maxf(worst, absf(sum - 1.0))
			check(absf(w[TerrainBuilder.LAYER_COUNT]) <= 1.0, "tint stays in -1..1")
	check(worst < 0.001, "weights sum to 1 everywhere (worst error %.4f)" % worst)
	await _teardown()


func test_layers_go_where_they_belong() -> void:
	await _setup()
	# ridge flank (steep, blocked) -> rock
	var t := map.terrain
	var rock_found := false
	for iz in t.depth:
		for ix in t.width:
			if t.blocked[iz * t.width + ix] == 1:
				var p := t.sample_pos(ix, iz)
				if t.normal_at(p.x, p.y).y < 0.7:
					var w := t.layer_weights(ix, iz)
					rock_found = true
					check(w[L.ROCK] > 0.9, "steep blocked ground is rock")
					break
		if rock_found:
			break
	check(rock_found, "found a steep ridge flank")
	# road centre between the bases
	var road := _weights_at(-30, 41.5)
	check(map.terrain.road_at(-30, 41.5) > 0.8, "test point is on the road")
	check(road[L.ROAD] > 0.7, "roads use the road texture (%.2f)" % road[L.ROAD])
	# base centre -> compacted dirt
	var base := _weights_at(-75, 72)   # open base ground beside the road pad
	check(map.terrain.road_at(-75, 72) < 0.2, "base test point is off the road")
	check(base[L.DIRT] > 0.6, "base ground is compacted dirt (%.2f)" % base[L.DIRT])
	# most of the open map is sand
	var sand_samples := 0
	var total := 0
	for iz in range(10, t.depth - 10, 9):
		for ix in range(10, t.width - 10, 9):
			var w := t.layer_weights(ix, iz)
			total += 1
			if _argmax(w) == L.SAND:
				sand_samples += 1
	check(sand_samples > total * 0.3, "sand is the main ground (%d of %d)" % [sand_samples, total])
	check(sand_samples < total * 0.9, "but not the only one (%d of %d)" % [sand_samples, total])
	await _teardown()


func _argmax(w: PackedFloat32Array) -> int:
	var best := 0
	for k in TerrainBuilder.LAYER_COUNT:
		if w[k] > w[best]:
			best = k
	return best


func test_mesh_carries_weights_and_material_is_set() -> void:
	await _setup()
	var mesh := (map.get_node("Terrain/TerrainMesh") as MeshInstance3D).mesh as ArrayMesh
	var arrays := mesh.surface_get_arrays(0)
	check(arrays[Mesh.ARRAY_COLOR] != null and (arrays[Mesh.ARRAY_COLOR] as PackedColorArray).size() > 0, "vertex weights")
	check(arrays[Mesh.ARRAY_TEX_UV] != null and (arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array).size() > 0, "scrub/tint channel")
	var mat := map.terrain_material
	check(mat.get_shader_parameter("layer_albedo") is TextureLayered, "albedo array bound")
	check(mat.get_shader_parameter("layer_normal") is TextureLayered, "normal array bound")
	check(mat.get_shader_parameter("has_marks") == true, "ground marks bound")
	check(mat.get_shader_parameter("marks") is Texture2D, "mark map texture bound")
	var rect: Vector4 = mat.get_shader_parameter("marks_rect")
	check(is_equal_approx(rect.x, -map.map_size.x / 2.0) and is_equal_approx(rect.z, 1.0 / map.map_size.x), "mark map covers the map")
	await _teardown()


func test_terrain_detail_follows_preset() -> void:
	check_eq(ProjectSettings.get_setting("shader_globals/terrain_detail")["type"], "bool", "terrain_detail global declared")
	check(not Graphics.OPTIONS["low"]["terrain_detail"], "Low turns terrain detail off")
	for q in ["medium", "high", "ultra"]:
		check(Graphics.OPTIONS[q]["terrain_detail"], "%s keeps terrain detail" % q)
	# the headless test renderer can't read globals back; on a real renderer the preset must reach the shader
	var before := Graphics.quality
	Graphics.set_quality("low", false)
	var v: Variant = RenderingServer.global_shader_parameter_get("terrain_detail")
	if v != null:
		check_eq(v, false, "Low reaches the shader")
	Graphics.set_quality(before, false)


func test_mark_map_api() -> void:
	await _setup()
	var gm := map.ground_marks
	check(gm.size_px.x >= 1024 and gm.size_px.x <= GroundMarks.MAX_SIZE, "mark map resolution (%d px)" % gm.size_px.x)
	check(gm.to_pixel(Vector3(-map.map_size.x / 2.0, 0, -map.map_size.y / 2.0)).is_equal_approx(Vector2.ZERO), "map corner is pixel 0")
	check(gm.to_pixel(Vector3(0, 0, 0)).is_equal_approx(Vector2(gm.size_px) / 2.0), "map centre is the middle pixel")
	var n := gm.total_marks
	gm.crater(_at(-60, 60), 1.0)
	check_eq(gm.total_marks, n + 1, "a crater on the ground is added")
	gm.crater(_at(-60, 60) + Vector3(0, 12, 0), 1.0)
	check_eq(gm.total_marks, n + 1, "an air burst leaves no crater")
	gm.track(_at(-60, 60), _at(-60, 60) + Vector3(0.05, 0, 0), 2.0, 0.5, true)
	check_eq(gm.total_marks, n + 1, "a track shorter than a pixel is skipped")
	gm.track(_at(-60, 60), _at(-58, 60), 2.0, 0.5, true)
	gm.scorch(_at(-55, 60), 2.0)
	gm.stain(_at(-50, 60), 2.0)
	check_eq(gm.total_marks, n + 4, "tracks, scorch and stains are added")
	gm.enabled = false
	gm.crater(_at(-60, 60), 1.0)
	check_eq(gm.total_marks, n + 4, "nothing is added while disabled")
	gm.enabled = true
	for i in GroundMarks.MAX_PENDING + 50:
		gm.scorch(_at(-55, 60), 1.0)
	check(gm.pending.size() <= GroundMarks.MAX_PENDING, "the pending queue is capped")
	await wait_frames(3)
	check(gm.pending.is_empty(), "pending marks are drawn into the map and dropped")
	check(gm.draws > 0, "the mark map was redrawn")
	await _teardown()


func test_fading() -> void:
	await _setup()
	var gm := map.ground_marks
	check(GroundMarks.FADE.b > GroundMarks.FADE.g, "tracks fade faster than craters")
	var crater_life := 1.0 / GroundMarks.FADE.g * GroundMarks.FADE_INTERVAL
	var track_life := 1.0 / GroundMarks.FADE.b * GroundMarks.FADE_INTERVAL
	check(crater_life > 120.0 and crater_life < 600.0, "craters last a few minutes (%.0f s)" % crater_life)
	check(track_life > 30.0 and track_life < 120.0, "tracks last about a minute (%.0f s)" % track_life)
	var d := gm.draws
	gm._fade_timer = GroundMarks.FADE_INTERVAL   # a fade tick is due
	await wait_frames(3)
	check(gm.draws > d, "a fade tick redraws the mark map even with no new marks")
	await _teardown()


func test_battle_effects_leave_marks() -> void:
	await _setup()
	var gm := map.ground_marks
	var fx := session.effects
	check(fx.marks == gm, "the session's effects paint the map's ground marks")
	var n := gm.total_marks
	fx.explosion(_at(-60, 60), 1.0)
	check_eq(gm.total_marks, n + 1, "an explosion on the ground leaves a crater")
	fx.enabled = false
	fx.explosion(_at(-60, 60), 1.0)
	fx.scorch(_at(-60, 60), 1.0)
	check_eq(gm.total_marks, n + 1, "no marks while effects are off")
	fx.enabled = true
	# a vehicle dying leaves a stain (and a crater from its explosion)
	var tank := session.spawn_unit("al_hunter_tank", me, _at(-60, 55))
	n = gm.total_marks
	tank.die()
	check(gm.total_marks >= n + 2, "a destroyed vehicle leaves a crater and a stain")
	# a destroyed building scorches the ground
	var plant := session.spawn_building("al_power_plant", me, _at(-72, 48))
	n = gm.total_marks
	plant.take_damage(plant.max_health * 2.0, null)
	check(gm.total_marks > n, "a destroyed building scorches the ground")
	await _teardown()


func test_vehicles_leave_tracks_infantry_dont() -> void:
	await _setup()
	var gm := map.ground_marks
	var tank := session.spawn_unit("al_hunter_tank", me, _at(-75, 70))
	var truck := session.spawn_unit("al_oil_truck", me, _at(-75, 60))
	var marine := session.spawn_unit("al_marine", me, _at(-75, 50))
	var heli := session.spawn_unit("al_attack_helicopter", me, _at(-75, 40))
	var counts := {}
	for u in [tank, truck, marine, heli]:
		var before := gm.total_marks
		u.give_order(Order.make(Order.Type.MOVE, u.global_position + Vector3(14, 0, 0)))
		for i in int(4.0 / DT):
			session.step(DT)
		counts[u.def["name"]] = gm.total_marks - before
	check(counts["Hunter Tank"] >= 5, "a tank leaves tracks (%d)" % counts["Hunter Tank"])
	check(counts["Oil Truck"] >= 5, "a wheeled truck leaves tire marks (%d)" % counts["Oil Truck"])
	check_eq(counts["Marine"], 0, "infantry leave no tracks")
	check_eq(counts["Attack Helicopter"], 0, "helicopters leave no tracks")
	await _teardown()


