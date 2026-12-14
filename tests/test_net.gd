extends TestCase
## Module 20: online multiplayer. A relay server runs inside the test; two NetClients connect to it over real
## WebSockets on localhost. Games run with a host world and a client world (the client in a SubViewport with
## its own 3D world, as if on another computer).

const MAP_SCENE := "res://scenes/maps/desert_crossing.tscn"
const FOUR_CORNERS := "res://scenes/maps/four_corners.tscn"

var relay: RelayServer
var nodes: Array[Node] = []


func _start_relay(delay_ms := 0) -> String:
	relay = RelayServer.new()
	relay.delay_ms = delay_ms
	tree.root.add_child(relay)
	nodes.append(relay)
	var port := 0
	for attempt in 20:
		port = 20000 + randi() % 20000
		if relay.start(port) == OK:
			break
	return "ws://127.0.0.1:%d" % port


func _client(url: String, p_name: String) -> NetClient:
	var c := NetClient.new()
	c.name = "Net_" + p_name
	tree.root.add_child(c)
	nodes.append(c)
	c.connect_to(url, p_name)
	await _until(func(): return c.is_online(), 5.0)
	return c


func _until(cond: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not cond.call():
		if Time.get_ticks_msec() > end:
			return false
		await tree.process_frame
	return true


func _cleanup() -> void:
	Engine.time_scale = 1.0
	for n in nodes:
		if is_instance_valid(n):
			if n is NetClient:
				n.disconnect_from_server()
			if n is RelayServer:
				n.stop()
			n.queue_free()
	nodes.clear()
	await wait_frames(3)


## Host and guest in one room; returns [host, guest].
func _room(url: String) -> Array:
	var host: NetClient = await _client(url, "Hosty")
	var guest: NetClient = await _client(url, "Guesty")
	host.create_room("Test game", 2)
	await _until(func(): return host.in_room(), 3.0)
	guest.join_room(host.room_code)
	await _until(func(): return guest.in_room() and host.members.size() == 2, 3.0)
	return [host, guest]


func test_relay_rooms_and_messages() -> void:
	var url := _start_relay()
	var host: NetClient = await _client(url, "Hosty")
	var guest: NetClient = await _client(url, "Guesty")
	check(host.is_online() and guest.is_online(), "both clients are welcomed")
	check(host.peer_id != guest.peer_id and host.token != "", "each gets an id and a token")
	host.create_room("Test game", 2)
	await _until(func(): return host.in_room(), 3.0)
	check(host.is_host(), "the creator hosts the room")
	var listed := []
	guest.rooms_listed.connect(func(r): listed.append_array(r))
	guest.list_rooms()
	await _until(func(): return not listed.is_empty(), 3.0)
	check_eq(listed.size(), 1, "the room is listed")
	if not listed.is_empty():
		check_eq(listed[0]["name"], "Test game", "with its name")
		check_eq(listed[0]["host_name"], "Hosty", "and its host")
	guest.join_room(host.room_code.to_lower())
	await _until(func(): return guest.in_room() and host.members.size() == 2, 3.0)
	check(guest.in_room() and not guest.is_host(), "the guest joins by code (any case)")
	check_eq(host.members.get(guest.peer_id), "Guesty", "the host sees the guest")
	# a third player can't join a full room
	var third: NetClient = await _client(url, "Third")
	var errors := []
	third.server_error.connect(func(t): errors.append(t))
	third.join_room(host.room_code)
	await _until(func(): return not errors.is_empty(), 3.0)
	check(not errors.is_empty() and "full" in errors[0], "a full room refuses more players")
	# messages, small and big (big ones are compressed)
	var got := []
	guest.message.connect(func(from, data): got.append([from, data]))
	host.send_to(0, {"t": "hi", "n": 1})
	var big := PackedInt32Array()
	big.resize(50000)
	for i in big.size():
		big[i] = i % 7
	host.send_to(guest.peer_id, {"t": "big", "data": big})
	await _until(func(): return got.size() >= 2, 3.0)
	check_eq(got.size(), 2, "both messages arrive")
	if got.size() >= 2:
		check(got[0][0] == host.peer_id and got[0][1]["t"] == "hi", "small message from the host")
		check(got[1][1]["data"] == big, "big message arrives whole")
	print("    big message: %d bytes raw, %d bytes sent" % [var_to_bytes({"t": "big", "data": big}).size(), host.bytes_out])
	check(host.bytes_out < 60000, "big message was compressed")
	# the host leaving closes the room
	var closed := []
	guest.left_room.connect(func(t): closed.append(t))
	host.leave_room()
	await _until(func(): return not closed.is_empty(), 3.0)
	check(not guest.in_room() and not closed.is_empty(), "the guest is told the room closed")
	check_eq(relay.room_count(), 0, "the server forgets the room")
	await _cleanup()


func test_lobby_setup_and_start() -> void:
	var url := _start_relay()
	var pair: Array = await _room(url)
	var host: NetClient = pair[0]
	var guest: NetClient = pair[1]
	var hl := Lobby.new(host)
	host.add_child(hl)
	var gl := Lobby.new(guest)
	guest.add_child(gl)
	hl.host_setup()
	await _until(func(): return gl.slots.size() == 2 and gl.slots[1]["kind"] == "human", 3.0)
	check_eq(gl.slots.size(), 2, "the guest sees the host's slots (one per start position)")
	check_eq(gl.my_slot(), 1, "the guest got the second slot")
	check(gl.slots[0]["color"] != gl.slots[1]["color"], "players get different colors")
	check(hl.can_start() != "", "can't start before the guest is ready")
	# the guest asks for a color the host has: refused; a free one: taken
	var host_color: String = hl.slots[0]["color"]
	gl.request({"color": host_color, "faction": "alliance", "team": 1})
	await _until(func(): return gl.slots[1]["faction"] == "alliance", 3.0)
	check(gl.slots[1]["color"] != host_color, "a color someone has is refused")
	check_eq(gl.slots[1]["faction"], "alliance", "faction change accepted")
	gl.request({"color": "Purple", "ready": true})
	await _until(func(): return hl.slots[1]["ready"], 3.0)
	check_eq(hl.slots[1]["color"], "Purple", "free color accepted")
	check(hl.slots[1]["ready"], "the guest is ready")
	# chat
	var heard := []
	hl.chat_received.connect(func(n, t): heard.append([n, t]))
	gl.say("  good luck  ")
	await _until(func(): return not heard.is_empty(), 3.0)
	check(not heard.is_empty() and heard[0] == ["Guesty", "good luck"], "chat reaches the host")
	# a client can't change someone else's slot or start the game
	gl.set_slot(0, {"faction": "alliance"})
	check(hl.slots[0]["faction"] != "alliance" or hl.slots[0]["faction"] == Game.settings.get("faction"), "guests can't edit other slots")
	# Module 21: the host picks a 4-player map and adds computers: a 2v2
	check_eq(hl.set_map(FOUR_CORNERS), "", "the host switches to Four Corners")
	await _until(func(): return gl.slots.size() == 4, 3.0)
	check_eq(gl.slots.size(), 4, "the guest sees four slots")
	check_eq(gl.my_slot(), 1, "and keeps its own")
	hl.set_slot(2, {"kind": "ai", "team": 0})
	hl.set_slot(3, {"kind": "ai", "team": 1, "difficulty": "hard"})
	check(hl.set_map("res://scenes/maps/canyon_pass.tscn") != "", "a 2-player map is refused with four players")
	check_eq(hl.map_path, FOUR_CORNERS, "the map stays")
	# start
	check_eq(hl.can_start(), "", "ready to start")
	var setups := {}
	hl.match_started.connect(func(m): setups["host"] = m)
	gl.match_started.connect(func(m): setups["guest"] = m)
	check_eq(hl.start(), "", "the host starts")
	await _until(func(): return setups.size() == 2, 3.0)
	check_eq(setups.size(), 2, "both get the match")
	if setups.size() == 2:
		check_eq(setups["host"]["local_slot"], 0, "host plays slot 0")
		check_eq(setups["guest"]["local_slot"], 1, "guest plays slot 1")
		check_eq(setups["guest"]["slots"], setups["host"]["slots"], "same slots for everyone")
		check_eq(setups["guest"]["host_peer"], host.peer_id, "everyone knows the host")
		check_eq(setups["guest"]["map"], FOUR_CORNERS, "on the picked map")
		var sl: Array = setups["host"]["slots"]
		check_eq(sl.size(), 4, "with four players")
		var starts: Array = Game.map_info(FOUR_CORNERS)["starts"]
		if sl.size() == 4:
			check(starts[sl[0]["start"]].distance_to(starts[sl[2]["start"]]) < 200.0, "the host's computer teammate starts next to it")
			check(starts[sl[1]["start"]].distance_to(starts[sl[3]["start"]]) < 200.0, "and the guest's next to the guest")
	await _cleanup()


## The menu pages: connect, create a game, the other player finds and joins it, both see the lobby table.
func test_multiplayer_menu_flow() -> void:
	var url := _start_relay()
	var menus := []
	for n in ["Hosty", "Guesty"]:
		var c := NetClient.new()
		tree.root.add_child(c)
		nodes.append(c)
		var m := MultiplayerMenu.new(c)
		tree.root.add_child(m)
		nodes.append(m)
		m.open()
		m._name_edit.text = n
		m._server_edit.text = url
		m._connect()
		menus.append(m)
	var hm: MultiplayerMenu = menus[0]
	var gm: MultiplayerMenu = menus[1]
	await _until(func(): return hm._rooms_page.visible and gm._rooms_page.visible, 5.0)
	check(hm._rooms_page.visible, "after connecting the game list shows")
	hm._room_list.clear()
	hm.net.create_room("", 4)
	await _until(func(): return hm._lobby_page.visible, 3.0)
	check(hm._lobby_page.visible and hm.lobby != null, "creating a game opens its lobby")
	gm.net.list_rooms()
	await _until(func(): return gm._rooms.size() == 1 and gm._rooms[0].has("code"), 3.0)
	check(gm._room_list.item_count == 1 and hm.net.room_code in gm._room_list.get_item_text(0), "the other player sees the game")
	gm._room_list.item_activated.emit(0)
	await _until(func(): return gm._lobby_page.visible and gm.lobby and gm.lobby.slots.size() == 2 and gm.lobby.my_slot() == 1, 3.0)
	check(gm._lobby_page.visible, "joining opens the lobby")
	await wait_frames(2)
	check_eq(gm._slot_box.get_child_count(), 6 * 3, "the lobby table has a header and two player rows")
	check(hm._lobby_status.text != "", "the host is told what's missing before starting")
	gm._on_start()        # Ready
	await _until(func(): return hm.lobby.slots[1]["ready"], 3.0)
	check(hm.lobby.slots[1]["ready"], "the guest's Ready reaches the host")
	await wait_frames(2)
	check_eq(hm._lobby_status.text, "", "now the host can start")
	await _cleanup()


# ------------------------------------------------------------------ online game

class World:
	var map: GameMap
	var session: GameSession
	var sync: NetSync
	var holder: Node


## A game world for one side of an online game, set up like the game scene does.
func _world(net: NetClient, setup: Dictionary, own_world: bool) -> World:
	var w := World.new()
	if own_world:
		var vp := SubViewport.new()
		vp.own_world_3d = true
		vp.size = Vector2i(64, 64)
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		tree.root.add_child(vp)
		w.holder = vp
	else:
		w.holder = Node.new()
		tree.root.add_child(w.holder)
	nodes.append(w.holder)
	w.map = (load(MAP_SCENE) as PackedScene).instantiate() as GameMap
	w.holder.add_child(w.map)
	while not w.map.is_navigation_ready:
		await tree.process_frame
	w.session = GameSession.new()
	w.holder.add_child(w.session)
	var players: Array[Player] = []
	for i in setup["slots"].size():
		var s: Dictionary = setup["slots"][i]
		players.append(Player.new(i, s["name"], s["faction"], s["team"], i == setup["local_slot"]))
	w.session.setup(w.map, players)
	w.session.effects.enabled = false
	w.sync = NetSync.new()
	w.holder.add_child(w.sync)
	w.sync.setup(net, w.session, setup)
	if w.sync.is_host:
		w.session.check_victory = true
		var starts := w.map.get_start_positions()
		for i in players.size():
			var p := players[i]
			var toward := (-starts[i]).normalized()
			for bid in GameData.faction(p.faction_id)["start_buildings"]:
				w.session.spawn_building(bid, p, starts[i], atan2(toward.x, toward.z))
			for uid in GameData.faction(p.faction_id)["start_units"]:
				w.session.spawn_unit(uid, p, starts[i] + toward * 10.0)
		if setup.get("fog", false):
			w.session.enable_fog()
		w.sync.host_ready = true
	else:
		w.sync.announce_loaded()
	return w


func _online_game(delay_ms: int, fog := false) -> Array:
	var url := _start_relay(delay_ms)
	var pair: Array = await _room(url)
	var host: NetClient = pair[0]
	var guest: NetClient = pair[1]
	var slots := [
		{"kind": "human", "peer": host.peer_id, "name": "Hosty", "faction": "alliance", "color": "Blue", "team": 0},
		{"kind": "human", "peer": guest.peer_id, "name": "Guesty", "faction": "federation", "color": "Red", "team": 1},
	]
	var hs := {"map": MAP_SCENE, "slots": slots, "online": true, "local_slot": 0, "host_peer": host.peer_id, "fog": fog}
	var gs := hs.duplicate(true)
	gs["local_slot"] = 1
	var hw: World = await _world(host, hs, false)
	var gw: World = await _world(guest, gs, true)
	await _until(func(): return gw.sync.running and hw.sync.running, 10.0)
	return [host, guest, hw, gw]


## Positions on the client trail the host by the delay plus up to one news interval.
func _compare(hw: World, gw: World, tolerance: float) -> Dictionary:
	var out := {"missing": 0, "far": 0, "worst": 0.0, "count": 0}
	for e in hw.session.entities:
		var c := gw.session.entity(e.entity_id)
		out["count"] += 1
		if c == null:
			out["missing"] += 1
			continue
		var d: float = Vector2(c.global_position.x - e.global_position.x, c.global_position.z - e.global_position.z).length()
		out["worst"] = maxf(out["worst"], d)
		if d > tolerance:
			out["far"] += 1
	return out


func test_online_game_plays_the_same_on_both_sides() -> void:
	var g: Array = await _online_game(150)
	var host: NetClient = g[0]
	var guest: NetClient = g[1]
	var hw: World = g[2]
	var gw: World = g[3]
	check(gw.sync.running, "the client gets the game from the host")
	check(gw.session.replica, "the client's session only shows the game")
	check_eq(gw.session.entities.size(), hw.session.entities.size(), "the client has every entity")
	var me := gw.session.local_player
	check(me != null and me.id == 1, "the client plays the second player")
	# the client orders its builder somewhere: the order goes to the host, and the builder moves on both sides
	var builder: Unit = null
	for e in gw.session.entities:
		if e is Unit and e.player == me:
			builder = e
	var target := gw.map.closest_walkable(builder.global_position + Vector3(12, 0, 12))
	var sent_at := Time.get_ticks_msec()
	gw.session.issue(Command.order_all(me, [builder], Order.Type.MOVE, target))
	var host_builder: Unit = hw.session.entity(builder.entity_id)
	await _until(func(): return host_builder.order.type == Order.Type.MOVE, 3.0)
	var arrived_ms := Time.get_ticks_msec() - sent_at
	print("    order reached the host after %d ms (relay adds 150 ms each way)" % arrived_ms)
	check_eq(host_builder.order.type, Order.Type.MOVE, "the host applies the client's order")
	check(hw.sync.commands_received == 1, "one command crossed")
	# a client can't command the host's units: the host overrides the player of every command
	var enemy_unit: Unit = null
	for e in gw.session.entities:
		if e is Unit and e.player != me:
			enemy_unit = e
	var fake := Command.order_all(gw.session.players[0], [enemy_unit], Order.Type.MOVE, target)
	gw.sync._send_command(fake)
	await _until(func(): return hw.sync.commands_received == 2, 3.0)
	check_eq((hw.session.entity(enemy_unit.entity_id) as Unit).order.type, Order.Type.NONE, "commands for someone else's units are ignored")
	await _until(func(): return host_builder.global_position.distance_to(target) < 3.0, 10.0)
	await _until(func(): return builder.global_position.distance_to(target) < 3.0, 3.0)
	check(builder.global_position.distance_to(target) < 3.0, "the builder arrives on the client too")
	# the client trains a unit and places a building through commands
	var hq: Building = null
	for e in gw.session.entities:
		if e is Building and e.player == me:
			hq = e
	var money := me.money
	var problem: String = gw.session.issue(Command.train(me, hq, "fd_builder"))
	check_eq(problem, "", "training is accepted on the client")
	await _until(func(): return me.money < money, 3.0)
	check(me.money < money, "the client sees its money drop (sent back by the host)")
	check_eq(hw.session.player_by_id(1).money, me.money, "same money on both sides")
	var spot := gw.session.find_building_spot("fd_power_plant", hq.global_position + Vector3(0, 0, 20))
	var placed: Variant = gw.session.issue(Command.place(me, builder, "fd_power_plant", spot, 0.0))
	check(placed == true, "placing is accepted on the client")
	await _until(func(): return hw.session.buildings_of(hw.session.players[1]).size() == 2, 3.0)
	await _until(func(): return gw.session.buildings_of(me).size() == 2, 3.0)
	check_eq(gw.session.buildings_of(me).size(), 2, "the new construction site shows up on the client")
	# run a while and compare
	var t0 := Time.get_ticks_msec()
	await _until(func(): return false, 6.0)
	var cmp := _compare(hw, gw, 4.0)
	print("    after %.0f s: %d entities, %d missing on the client, worst gap %.1f m, %d deltas (%d KB in)" % [
		(Time.get_ticks_msec() - t0) / 1000.0, cmp["count"], cmp["missing"], cmp["worst"], gw.sync.deltas_received, guest.bytes_in / 1024])
	check_eq(cmp["missing"], 0, "every host entity exists on the client")
	check_eq(cmp["far"], 0, "positions agree within 4 m")
	check(gw.sync.deltas_received > 30, "news arrives 10 times a second")
	await _cleanup()


func test_client_reconnects_and_resyncs() -> void:
	var g: Array = await _online_game(0)
	var guest: NetClient = g[1]
	var hw: World = g[2]
	var gw: World = g[3]
	var me := gw.session.local_player
	var hq: Building = null
	for e in hw.session.entities:
		if e is Building and e.player.id == 1:
			hq = e
	# drop the client's connection, change the game meanwhile, and let it come back
	var lost := []
	guest.connection_lost.connect(func(r): lost.append(r))
	guest._ws.close()
	await _until(func(): return not lost.is_empty(), 3.0)
	check(not lost.is_empty() and lost[0] == true, "the client notices and starts reconnecting")
	hw.session.issue(Command.train(hw.session.players[1], hq, "fd_oil_truck"))   # as if ordered earlier
	var fulls := gw.sync.full_received
	await _until(func(): return gw.sync.full_received > fulls and gw.sync.running, 10.0)
	check(gw.sync.full_received > fulls, "after reconnecting the client gets the whole game again")
	await _until(func(): return false, 1.0)
	check_eq(me.money, hw.session.player_by_id(1).money, "money agrees after the resync")
	var cmp := _compare(hw, gw, 4.0)
	check_eq(cmp["missing"], 0, "every entity exists after the resync")
	check_eq(gw.session.entities.size(), hw.session.entities.size(), "no leftovers from before")
	await _cleanup()


func test_leaving_player_is_replaced_by_computer() -> void:
	var g: Array = await _online_game(0)
	var guest: NetClient = g[1]
	var hw: World = g[2]
	var texts := []
	hw.sync.status.connect(func(t): texts.append(t))
	guest.leave_room()
	await _until(func(): return hw.session.ais.size() == 1, 3.0)
	check_eq(hw.session.ais.size(), 1, "the host hands the leaver's side to the computer")
	if not hw.session.ais.is_empty():
		check_eq(hw.session.ais[0].player.id, 1, "the right side")
	check(not texts.is_empty() and "computer" in texts[-1], "players are told")
	await _cleanup()


## Both sides played by computer players, the client's through the network (its commands cross the relay with
## 150 ms each way), until one wins. The host runs 4 steps per frame to save time (so the delay is 600 ms of
## game time each way). Checks the client saw the same game.
func test_full_online_game_between_computer_players() -> void:
	var g: Array = await _online_game(150)
	var hw: World = g[2]
	var gw: World = g[3]
	hw.session.add_ai(hw.session.players[0], "hard")
	var client_ai := gw.session.add_ai(gw.session.players[1], "easy")   # runs on the client, issues commands
	gw.session.ais.erase(client_ai)          # a replica doesn't step, so tick this AI ourselves
	hw.session.set_physics_process(false)
	var t0 := Time.get_ticks_msec()
	var last := 0.0
	var worst_missing := 0
	while not hw.session.is_over and hw.session.sim_time < 1800.0:
		await tree.physics_frame
		for i in 4:
			hw.session.step(GameSession.TICK)
			if gw.sync.running:
				client_ai.tick(GameSession.TICK)
		if hw.session.sim_time - last > 60.0:
			last = hw.session.sim_time
			var cmp := _compare(hw, gw, 1e9)
			worst_missing = maxi(worst_missing, cmp["missing"])
	await _until(func(): return gw.session.is_over, 3.0)
	var t := int(hw.session.sim_time)
	print("    game over at %d:%02d (%.0f s real), winner team %d; client issued %d commands" % [t / 60, t % 60,
		(Time.get_ticks_msec() - t0) / 1000.0, hw.session.winner_team, hw.sync.commands_received])
	check(hw.session.is_over, "the game ends")
	check(hw.sync.commands_received > 20, "the client's computer player played through commands")
	check(gw.session.is_over and gw.session.winner_team == hw.session.winner_team, "the client sees the same result")
	check(worst_missing <= 3, "the client never missed more than a few entities (newest ones in flight)")
	check_eq(gw.session.players[1].units_built, hw.session.players[1].units_built, "same stats on both sides")
	await _cleanup()


## Module 31: with fog of war the host sends each player only what their team knows.
func test_online_game_with_fog_of_war() -> void:
	var g: Array = await _online_game(50, true)
	var hw: World = g[2]
	var gw: World = g[3]
	await _until(func(): return gw.sync.deltas_received > 5, 5.0)
	var host_hq: Building = hw.session.buildings_of(hw.session.players[0])[0]
	check(gw.session.fog != null, "the client gets the fog with the game")
	check(gw.session.entity(host_hq.entity_id) == null, "the client isn't sent the host's base it hasn't seen")
	check_eq(gw.session.entities.size(), hw.session.entities.filter(func(e): return e.player.team == 1).size(),
		"only its own things")
	# a client unit (made on the host, as if trained) drives up to the host's base
	var scout := hw.session.spawn_unit("fd_heavy_tank", hw.session.players[1], hw.map.closest_walkable(host_hq.global_position * 0.8))
	await _until(func(): return gw.session.entity(host_hq.entity_id) != null, 5.0)
	check(gw.session.entity(host_hq.entity_id) != null, "once seen, the host's HQ is sent")
	check(gw.session.fog.knows(1, gw.session.entity(host_hq.entity_id)), "and the client's fog shows it")
	var scout_id := scout.entity_id
	hw.session.remove_quietly(scout)
	await _until(func(): return gw.session.entity(scout_id) == null, 5.0)
	await _until(func(): return false, 1.0)
	check(gw.session.entity(host_hq.entity_id) != null, "the HQ stays after the scout is gone (remembered)")
	var host_units := hw.session.units_of(hw.session.players[0])
	check(host_units.all(func(u): return gw.session.entity(u.entity_id) == null), "but the host's units in the fog aren't sent")
	await _cleanup()
