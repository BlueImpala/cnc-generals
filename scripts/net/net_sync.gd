class_name NetSync
extends Node
## Runs an online game over a NetClient (Module 20). Host-authoritative:
##   Host    simulates. Takes commands from the other players (as their own player only), sends each of
##           them the whole game once they have loaded (and again after a reconnect), then every
##           SNAPSHOT_TICKS steps the values that changed plus what happened (shots, alerts).
##   Client  its session is a replica (see GameSession): shows the host's game, sends its commands.
## A player who leaves for good is handed to a computer player so the others can play on.
##
## Messages (data of NetClient.send_to): {t: "loaded"} {t: "resync"} {t: "cmd", cmd} {t: "full", state}
## {t: "delta", ...GameSession.net_delta()}

signal status(text: String)          # for the interface: waiting, someone dropped, ...
signal started                       # the game is running for everyone

const SNAPSHOT_TICKS := 3            # 10 news a second at 30 ticks
const LOAD_TIMEOUT := 30.0

var net: NetClient
var session: GameSession
var game_setup: Dictionary
var is_host := false
var running := false
var peer_player := {}                # host: peer id -> player id
var commands_received := 0
var deltas_sent := 0
var deltas_received := 0
var full_received := 0

var host_ready := false             # host: start units are placed (set by the game scene)
var _cache := {}
var _team_caches := {}             # fog of war: team -> news cache
var _loaded := {}
var _loading_full := false
var _buffer: Array = []              # client: news that came while a full game was loading
var log_every := 0.0                 # seconds between status lines in the output (netlog option), 0 = off
var _log_timer := 0.0
var _wait := 0.0
var _ticks := 0


func setup(p_net: NetClient, p_session: GameSession, p_match: Dictionary) -> void:
	net = p_net
	session = p_session
	game_setup = p_match
	is_host = net.peer_id == int(game_setup.get("host_peer", 0))
	for i in game_setup["slots"].size():
		var s: Dictionary = game_setup["slots"][i]
		if s["kind"] == "human" and s["peer"] != net.peer_id:
			peer_player[int(s["peer"])] = i
	net.message.connect(_on_message)
	net.member_left.connect(_on_member_left)
	net.member_back.connect(_on_member_back)
	net.connected.connect(_on_reconnected)
	net.left_room.connect(_on_left_room)
	if is_host:
		session.record_events = true
		session.set_physics_process(false)        # wait until everyone has loaded
		session.stepped.connect(_on_stepped)
		session.game_over.connect(func(_team): _send_delta())     # the result goes out at once
		status.emit("Waiting for the other players to load...")
	else:
		session.replica = true
		session.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		session.command_sink = _send_command
		status.emit("Waiting for the host...")
	for entry in net.take_backlog():
		_on_message(entry[0], entry[1])


## Client: the game scene is ready; ask for the game.
func announce_loaded() -> void:
	if not is_host:
		net.send_to(net.host_id, {"t": "loaded"})


func _process(delta: float) -> void:
	if log_every > 0.0:
		_log_timer += delta
		if _log_timer >= log_every:
			_log_timer = 0.0
			print("net %s: running %s, tick %d, game time %.0f s, %d entities, deltas in %d / out %d, %d KB in, fps %d" % [
				"host" if is_host else "client", running, session.tick, session.sim_time, session.entities.size(),
				deltas_received, deltas_sent, net.bytes_in / 1024, Engine.get_frames_per_second()])
	if is_host and not running and host_ready:
		_wait += delta
		if _wait > LOAD_TIMEOUT or _loaded.size() >= peer_player.size():
			_start()


func _start() -> void:
	running = true
	for peer in peer_player:
		_send_full(peer)
	session.set_physics_process(true)
	status.emit("")
	started.emit()


func _send_full(peer: int) -> void:
	# a full save, taken between steps, so the next news (also sent from between steps) follows on from it
	if session.fog:
		net.send_to(peer, {"t": "full", "state": session.state_for_team(_team_of(peer))})
	else:
		net.send_to(peer, {"t": "full", "state": session.save_state()})


func _team_of(peer: int) -> int:
	var p := session.player_by_id(peer_player.get(peer, -1))
	return p.team if p else -1


func _on_stepped(_tick: int) -> void:
	_ticks += 1
	if _ticks % SNAPSHOT_TICKS == 0:
		_send_delta()


func _send_delta() -> void:
	if peer_player.is_empty() or not running:
		return
	if session.fog:
		# fog of war (Module 31): every team's players get only what their team knows
		var by_team := {}
		for peer in peer_player:
			var team := _team_of(peer)
			if not by_team.has(team):
				var td := session.net_delta(_team_caches.get_or_add(team, {}), team, true)
				td["t"] = "delta"
				by_team[team] = td
			net.send_to(peer, by_team[team])
			deltas_sent += 1
		session.events = []
		return
	var d := session.net_delta(_cache)
	d["t"] = "delta"
	net.send_to(0, d)
	deltas_sent += 1


func _send_command(cmd: Dictionary) -> void:
	net.send_to(net.host_id, {"t": "cmd", "cmd": cmd})


func _on_message(from: int, data: Dictionary) -> void:
	match String(data.get("t", "")):
		"loaded":
			if is_host:
				_loaded[from] = true
				if running:
					_send_full(from)        # loaded late (after the timeout)
		"resync":
			if is_host and running:
				_send_full(from)
		"cmd":
			if is_host and peer_player.has(from) and data.get("cmd") is Dictionary:
				var cmd: Dictionary = data["cmd"]
				cmd["player"] = peer_player[from]      # a player can only command their own side
				commands_received += 1
				session.issue(cmd)
		"full":
			if not is_host and from == net.host_id:
				full_received += 1
				_load_full(data["state"])
		"delta":
			if not is_host and from == net.host_id:
				if _loading_full:
					_buffer.append(data)
				elif running:
					deltas_received += 1
					session.apply_net_delta(data)


func _load_full(state: Dictionary) -> void:
	running = false
	_loading_full = true
	_buffer.clear()
	for list in [session.entities, session.dying]:
		for e in list.duplicate():
			if is_instance_valid(e):
				e.queue_free()
	for p in session.projectiles:
		if is_instance_valid(p):
			p.queue_free()
	session.entities.clear()
	session.dying.clear()
	session.projectiles.clear()
	await session.load_state(state)
	for e in session.entities:
		e.set_net_pose(e.net_pose(), true)
	_loading_full = false
	for d in _buffer:
		if d["tick"] > int(state["tick"]):
			deltas_received += 1
			session.apply_net_delta(d)
	_buffer.clear()
	running = true
	status.emit("")
	started.emit()


func _player_name(peer: int) -> String:
	return String(net.members.get(peer, "A player"))


func _on_member_left(peer: int, reconnecting: bool) -> void:
	if not is_host or not peer_player.has(peer):
		return
	if reconnecting:
		status.emit("%s lost connection; waiting for them to come back..." % _player_name(peer))
		return
	var p := session.player_by_id(peer_player[peer])
	peer_player.erase(peer)
	if p and not p.defeated:
		session.add_ai(p, "normal")
		status.emit("%s left; the computer takes over their side" % p.name)


func _on_member_back(peer: int) -> void:
	if is_host and peer_player.has(peer):
		status.emit("")


func _on_reconnected() -> void:
	if not is_host:
		net.send_to(net.host_id, {"t": "resync"})


func _on_left_room(text: String) -> void:
	if log_every > 0.0:
		print("net: left the room: ", text)
	running = false
	session.set_physics_process(false)
	status.emit(text)
