class_name MultiplayerManager
extends Node

## Unified 24/7 Worldwide Online (Supabase Cloud) + Local LAN (ENet) Multiplayer Manager.
## - Online Cloud Mode: Zero port forwarding, works globally on Supabase Free Tier 24/7!
##   Players create rooms with 6-char codes (e.g. DH-4829), browse Public Lobbies,
##   and race worldwide over Supabase Realtime WebSocket Broadcast (18 Hz state + combat).
## - LAN Mode: Keeps direct Godot 4 ENetMultiplayerPeer host/join intact!

signal lobby_updated(players: Dictionary, host_info: Dictionary)
signal status_changed(message: String, is_error: bool)
signal race_started(map_idx: int, weather_id: String, ai_fill: bool)
signal peer_state_received(peer_id: int, state: Dictionary)
signal peer_combat_received(from_peer: int, target_peer: int, side: float, heavy: bool)
signal public_lobbies_updated(lobbies: Array)

enum TransportMode { ONLINE_CLOUD, LAN_ENET }

const DEFAULT_PORT: int = 7777
const MAX_PLAYERS: int = 6

var transport_mode: TransportMode = TransportMode.ONLINE_CLOUD
var is_active: bool = false
var is_host: bool = false
var room_code: String = ""
var lobby_name: String = "Downhill Pro Room"
var port: int = DEFAULT_PORT
var selected_map_idx: int = 0
var selected_weather_id: String = "auto"
var ai_fill_enabled: bool = true
var local_player_name: String = "Pessi Penlassino"
var local_char_idx: int = 0
var local_bike_idx: int = 0
var local_peer_id: int = 1
var players: Dictionary = {} # peer_id (int) -> {name, char_idx, bike_idx, is_host, ready}

var _peer: ENetMultiplayerPeer = null
var _cloud: SupabaseMultiplayerClient = null
var _sync_accum: float = 0.0
var _signals_wired: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_cloud = SupabaseMultiplayerClient.new()
	_cloud.name = "SupabaseCloudClient"
	add_child(_cloud)
	_cloud.public_lobbies_received.connect(func(list: Array): emit_signal("public_lobbies_updated", list))
	_cloud.lobby_created_ok.connect(_on_cloud_lobby_created)
	_cloud.cloud_error.connect(func(m: String): emit_signal("status_changed", m, true))
	_cloud.ws_connected.connect(_on_cloud_ws_connected)
	_cloud.broadcast_received.connect(_on_cloud_broadcast)
	_wire_multiplayer_signals()

func is_cloud_configured() -> bool:
	return SupabaseMultiplayerClient.is_configured()

func _wire_multiplayer_signals() -> void:
	if _signals_wired or multiplayer == null:
		return
	_signals_wired = true
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

func _generate_room_code() -> String:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var chars := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
	var code := "DH-"
	for _i in range(4):
		code += chars[rng.randi_range(0, chars.length() - 1)]
	return code

func get_local_lan_ip() -> String:
	var addrs: PackedStringArray = IP.get_local_addresses()
	for a in addrs:
		if a.begins_with("192.168.") or a.begins_with("10."):
			return a
	for a in addrs:
		if a.begins_with("172.") and a.contains("."):
			return a
	return "127.0.0.1"

func get_host_info() -> Dictionary:
	return {
		"transport": "online" if transport_mode == TransportMode.ONLINE_CLOUD else "lan",
		"is_active": is_active,
		"is_host": is_host,
		"room_code": room_code,
		"lobby_name": lobby_name,
		"lan_ip": get_local_lan_ip(),
		"port": port,
		"map_idx": selected_map_idx,
		"weather_id": selected_weather_id,
		"ai_fill": ai_fill_enabled,
		"player_count": players.size(),
		"max_players": MAX_PLAYERS,
	}

# ---------------------------------------------------------------------------
# 24/7 Worldwide Online Multiplayer (Supabase Cloud)
# ---------------------------------------------------------------------------
func refresh_public_lobbies() -> void:
	if _cloud != null:
		_cloud.fetch_public_lobbies()

func create_online_lobby(
	p_lobby_name: String,
	p_map_idx: int,
	p_ai_fill: bool,
	p_player_name: String,
	p_char_idx: int,
	p_bike_idx: int
) -> String:
	leave_lobby(false)
	transport_mode = TransportMode.ONLINE_CLOUD
	room_code = _generate_room_code()
	lobby_name = p_lobby_name.strip_edges() if not p_lobby_name.strip_edges().is_empty() else "World Tour Room"
	selected_map_idx = clampi(p_map_idx, 0, 5)
	ai_fill_enabled = p_ai_fill
	local_player_name = p_player_name.strip_edges() if not p_player_name.strip_edges().is_empty() else "Host Rider"
	local_char_idx = posmod(p_char_idx, 6)
	local_bike_idx = posmod(p_bike_idx, 6)
	local_peer_id = 1
	is_active = true
	is_host = true
	players.clear()
	players[1] = {
		"name": local_player_name,
		"char_idx": local_char_idx,
		"bike_idx": local_bike_idx,
		"is_host": true,
		"ready": true,
	}
	_cloud.create_cloud_lobby(room_code, lobby_name, local_player_name, selected_map_idx, selected_weather_id, ai_fill_enabled)
	emit_signal("status_changed", "ONLINE CODE %s — Creating worldwide room..." % room_code, false)
	emit_signal("lobby_updated", players.duplicate(true), get_host_info())
	return room_code

func join_online_lobby(
	p_code: String,
	p_player_name: String,
	p_char_idx: int,
	p_bike_idx: int
) -> bool:
	var c: String = p_code.to_upper().strip_edges()
	if c.length() < 4:
		emit_signal("status_changed", "Enter a valid Room Code (e.g. DH-4K9P).", true)
		return false
	leave_lobby(false)
	transport_mode = TransportMode.ONLINE_CLOUD
	room_code = c
	local_player_name = p_player_name.strip_edges() if not p_player_name.strip_edges().is_empty() else "Guest Rider"
	local_char_idx = posmod(p_char_idx, 6)
	local_bike_idx = posmod(p_bike_idx, 6)
	var rng := RandomNumberGenerator.new(); rng.randomize()
	local_peer_id = rng.randi_range(100, 999999)
	is_active = true
	is_host = false
	players.clear()
	_cloud.connect_realtime_room(room_code)
	emit_signal("status_changed", "Joining worldwide room %s..." % room_code, false)
	emit_signal("lobby_updated", players.duplicate(true), get_host_info())
	return true

func _on_cloud_lobby_created(code: String) -> void:
	emit_signal("status_changed", "WORLDWIDE LOBBY LIVE! Share Code: %s" % code, false)
	emit_signal("lobby_updated", players.duplicate(true), get_host_info())

func _on_cloud_ws_connected(code: String) -> void:
	if is_host:
		emit_signal("status_changed", "ONLINE READY (%s) — Waiting for friends..." % code, false)
	else:
		_cloud.send_broadcast("join_req", {
			"peer_id": local_peer_id,
			"name": local_player_name,
			"char_idx": local_char_idx,
			"bike_idx": local_bike_idx,
		})
		emit_signal("status_changed", "Connected to room %s! Syncing roster..." % code, false)

func _on_cloud_broadcast(ev: String, pl: Dictionary) -> void:
	match ev:
		"join_req":
			if not is_host:
				return
			var pid: int = int(pl.get("peer_id", 0))
			if pid <= 1 or players.size() >= MAX_PLAYERS:
				return
			players[pid] = {
				"name": String(pl.get("name", "Rider")).left(22),
				"char_idx": posmod(int(pl.get("char_idx", 0)), 6),
				"bike_idx": posmod(int(pl.get("bike_idx", 0)), 6),
				"is_host": false,
				"ready": true,
			}
			_cloud.set_host_lobby_state(players.size(), "waiting")
			var roster_ser := {}
			for k in players.keys():
				roster_ser[str(k)] = players[k]
			_cloud.send_broadcast("roster", {"players": roster_ser, "host_info": get_host_info()})
			emit_signal("status_changed", "%s joined room %s!" % [String(players[pid]["name"]), room_code], false)
			emit_signal("lobby_updated", players.duplicate(true), get_host_info())
		"roster":
			var raw_p: Dictionary = pl.get("players", {}) as Dictionary
			players.clear()
			for ks in raw_p.keys():
				players[int(ks)] = raw_p[ks]
			var hi: Dictionary = pl.get("host_info", get_host_info()) as Dictionary
			lobby_name = String(hi.get("lobby_name", lobby_name))
			selected_map_idx = int(hi.get("map_idx", selected_map_idx))
			ai_fill_enabled = bool(hi.get("ai_fill", ai_fill_enabled))
			emit_signal("lobby_updated", players.duplicate(true), get_host_info())
		"start_race":
			emit_signal("race_started", int(pl.get("map_idx", 0)), String(pl.get("weather_id", "auto")), bool(pl.get("ai_fill", true)))
		"state":
			var sid: int = int(pl.get("peer_id", 0))
			if sid == 0 or sid == local_peer_id:
				return
			var p_arr: Array = pl.get("pos", [0.0, 0.0, 0.0]) as Array
			emit_signal("peer_state_received", sid, {
				"pos": Vector3(float(p_arr[0]), float(p_arr[1]), float(p_arr[2])),
				"yaw": float(pl.get("yaw", 0.0)),
				"pitch": float(pl.get("pitch", 0.0)),
				"roll": float(pl.get("roll", 0.0)),
				"speed_mps": float(pl.get("spd", 0.0)),
				"progress_01": float(pl.get("prog", 0.0)),
				"anim_state": int(pl.get("anim", 0)),
			})
		"combat":
			emit_signal("peer_combat_received", int(pl.get("from", 0)), int(pl.get("target", 0)), float(pl.get("side", 1.0)), bool(pl.get("heavy", false)))
		"leave":
			var lid: int = int(pl.get("peer_id", 0))
			if players.has(lid):
				players.erase(lid)
				if is_host:
					_cloud.set_host_lobby_state(maxi(1, players.size()), "waiting")
				emit_signal("lobby_updated", players.duplicate(true), get_host_info())

# ---------------------------------------------------------------------------
# Local LAN / Direct IP Multiplayer (ENet)
# ---------------------------------------------------------------------------
func create_lobby(
	p_lobby_name: String,
	p_port: int,
	p_map_idx: int,
	p_ai_fill: bool,
	p_player_name: String,
	p_char_idx: int,
	p_bike_idx: int
) -> bool:
	leave_lobby(false)
	_wire_multiplayer_signals()
	transport_mode = TransportMode.LAN_ENET
	room_code = ""
	lobby_name = p_lobby_name.strip_edges() if not p_lobby_name.strip_edges().is_empty() else "Downhill LAN Room"
	port = clampi(p_port, 1024, 65535)
	selected_map_idx = clampi(p_map_idx, 0, 5)
	ai_fill_enabled = p_ai_fill
	local_player_name = p_player_name.strip_edges() if not p_player_name.strip_edges().is_empty() else "Host Rider"
	local_char_idx = posmod(p_char_idx, 6)
	local_bike_idx = posmod(p_bike_idx, 6)
	local_peer_id = 1

	var peer := ENetMultiplayerPeer.new()
	var err: Error = peer.create_server(port, MAX_PLAYERS - 1)
	if err != OK:
		emit_signal("status_changed", "Failed to create LAN lobby on port %d (err %d)" % [port, int(err)], true)
		return false

	_peer = peer
	multiplayer.multiplayer_peer = _peer
	is_active = true
	is_host = true
	players.clear()
	players[1] = {"name": local_player_name, "char_idx": local_char_idx, "bike_idx": local_bike_idx, "is_host": true, "ready": true}
	emit_signal("status_changed", "LAN Lobby LIVE! Share IP %s:%d" % [get_local_lan_ip(), port], false)
	emit_signal("lobby_updated", players.duplicate(true), get_host_info())
	return true

func join_lobby(p_ip: String, p_port: int, p_player_name: String, p_char_idx: int, p_bike_idx: int) -> bool:
	leave_lobby(false)
	_wire_multiplayer_signals()
	transport_mode = TransportMode.LAN_ENET
	var host_ip: String = p_ip.strip_edges() if not p_ip.strip_edges().is_empty() else "127.0.0.1"
	port = clampi(p_port, 1024, 65535)
	local_player_name = p_player_name.strip_edges() if not p_player_name.strip_edges().is_empty() else "Guest Rider"
	local_char_idx = posmod(p_char_idx, 6)
	local_bike_idx = posmod(p_bike_idx, 6)

	var peer := ENetMultiplayerPeer.new()
	var err: Error = peer.create_client(host_ip, port)
	if err != OK:
		emit_signal("status_changed", "Could not connect to %s:%d (err %d)" % [host_ip, port, int(err)], true)
		return false

	_peer = peer
	multiplayer.multiplayer_peer = _peer
	is_active = true
	is_host = false
	players.clear()
	emit_signal("status_changed", "Connecting to LAN %s:%d..." % [host_ip, port], false)
	emit_signal("lobby_updated", players.duplicate(true), get_host_info())
	return true

func leave_lobby(announce: bool = true) -> void:
	if _cloud != null and is_active and transport_mode == TransportMode.ONLINE_CLOUD:
		if not is_host:
			_cloud.send_broadcast("leave", {"peer_id": local_peer_id})
		_cloud.close_cloud_lobby()
	if _peer != null:
		_peer.close()
		_peer = null
	if multiplayer != null and multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer = null
	is_active = false
	is_host = false
	room_code = ""
	players.clear()
	if announce:
		emit_signal("status_changed", "Left lobby.", false)
		emit_signal("lobby_updated", {}, get_host_info())

func start_multiplayer_race(p_map_idx: int, p_weather_id: String, p_ai_fill: bool) -> void:
	if not is_active or not is_host:
		return
	selected_map_idx = clampi(p_map_idx, 0, 5)
	selected_weather_id = p_weather_id
	ai_fill_enabled = p_ai_fill
	if transport_mode == TransportMode.ONLINE_CLOUD:
		_cloud.set_host_lobby_state(players.size(), "racing")
		_cloud.send_broadcast("start_race", {"map_idx": selected_map_idx, "weather_id": selected_weather_id, "ai_fill": ai_fill_enabled})
		emit_signal("race_started", selected_map_idx, selected_weather_id, ai_fill_enabled)
	else:
		_rpc_start_race.rpc(selected_map_idx, selected_weather_id, ai_fill_enabled)

func broadcast_local_state(delta: float, pos: Vector3, yaw: float, pitch: float, roll: float, speed_mps: float, progress_01: float, anim_state: int) -> void:
	if not is_active or players.size() <= 1:
		return
	_sync_accum += delta
	if _sync_accum < 0.056: # 18 Hz smooth network update
		return
	_sync_accum = 0.0
	if transport_mode == TransportMode.ONLINE_CLOUD:
		_cloud.send_broadcast("state", {
			"peer_id": local_peer_id,
			"pos": [snappedf(pos.x, 0.01), snappedf(pos.y, 0.01), snappedf(pos.z, 0.01)],
			"yaw": snappedf(yaw, 0.005),
			"pitch": snappedf(pitch, 0.005),
			"roll": snappedf(roll, 0.005),
			"spd": snappedf(speed_mps, 0.1),
			"prog": snappedf(progress_01, 0.001),
			"anim": anim_state,
		})
	elif multiplayer != null and multiplayer.multiplayer_peer != null:
		_rpc_peer_state.rpc(pos, yaw, pitch, roll, speed_mps, progress_01, anim_state)

func broadcast_combat_hit(target_peer: int, side: float, heavy: bool) -> void:
	if not is_active:
		return
	if transport_mode == TransportMode.ONLINE_CLOUD:
		_cloud.send_broadcast("combat", {"from": local_peer_id, "target": target_peer, "side": side, "heavy": heavy})
	elif multiplayer != null and multiplayer.multiplayer_peer != null:
		_rpc_combat_hit.rpc(target_peer, side, heavy)

func _on_peer_connected(id: int) -> void:
	if is_host:
		emit_signal("status_changed", "Rider #%d joined LAN lobby." % id, false)

func _on_peer_disconnected(id: int) -> void:
	if players.has(id):
		var nm: String = String((players[id] as Dictionary).get("name", "Rider"))
		players.erase(id)
		emit_signal("status_changed", "%s left." % nm, false)
		if is_host and is_active and transport_mode == TransportMode.LAN_ENET:
			_rpc_sync_lobby.rpc(players, get_host_info())
		else:
			emit_signal("lobby_updated", players.duplicate(true), get_host_info())

func _on_connected_to_server() -> void:
	local_peer_id = multiplayer.get_unique_id()
	emit_signal("status_changed", "Connected to LAN Host!", false)
	_rpc_register_player.rpc_id(1, local_player_name, local_char_idx, local_bike_idx)

func _on_connection_failed() -> void:
	leave_lobby(false)
	emit_signal("status_changed", "LAN connection failed — check IP & Port %d." % port, true)
	emit_signal("lobby_updated", {}, get_host_info())

func _on_server_disconnected() -> void:
	leave_lobby(false)
	emit_signal("status_changed", "Host closed the lobby.", true)
	emit_signal("lobby_updated", {}, get_host_info())

@rpc("any_peer", "reliable")
func _rpc_register_player(p_name: String, p_char_idx: int, p_bike_idx: int) -> void:
	if not is_host:
		return
	var sid: int = multiplayer.get_remote_sender_id()
	players[sid] = {"name": p_name.strip_edges().left(22), "char_idx": posmod(p_char_idx, 6), "bike_idx": posmod(p_bike_idx, 6), "is_host": false, "ready": true}
	_rpc_sync_lobby.rpc(players, get_host_info())

@rpc("authority", "call_local", "reliable")
func _rpc_sync_lobby(p_players: Dictionary, p_host_info: Dictionary) -> void:
	players = p_players.duplicate(true)
	lobby_name = String(p_host_info.get("lobby_name", lobby_name))
	selected_map_idx = int(p_host_info.get("map_idx", selected_map_idx))
	ai_fill_enabled = bool(p_host_info.get("ai_fill", ai_fill_enabled))
	emit_signal("lobby_updated", players.duplicate(true), p_host_info)

@rpc("authority", "call_local", "reliable")
func _rpc_start_race(p_map_idx: int, p_weather_id: String, p_ai_fill: bool) -> void:
	emit_signal("race_started", p_map_idx, p_weather_id, p_ai_fill)

@rpc("any_peer", "unreliable_ordered")
func _rpc_peer_state(pos: Vector3, yaw: float, pitch: float, roll: float, speed_mps: float, progress_01: float, anim_state: int) -> void:
	var sid: int = multiplayer.get_remote_sender_id()
	if sid <= 0:
		return
	emit_signal("peer_state_received", sid, {"pos": pos, "yaw": yaw, "pitch": pitch, "roll": roll, "speed_mps": speed_mps, "progress_01": progress_01, "anim_state": anim_state})

@rpc("any_peer", "reliable")
func _rpc_combat_hit(target_peer: int, side: float, heavy: bool) -> void:
	emit_signal("peer_combat_received", multiplayer.get_remote_sender_id(), target_peer, side, heavy)
