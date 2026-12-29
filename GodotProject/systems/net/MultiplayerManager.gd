class_name MultiplayerManager
extends Node

## Unified 24/7 Worldwide Online (Supabase Cloud) + Local LAN (ENet) Multiplayer Manager.
## - Online Cloud Mode: Zero port forwarding, works globally on Supabase Free Tier 24/7!
##   Players create rooms with 6-char codes (e.g. DH-4829), pick Map/Weather/AI Fill/Max Riders,
##   share the code, validate rooms via REST lookup before joining, sync live settings, and
##   race worldwide with cross-country network optimizations:
##     * Compact short-key quantized state packets (~45% smaller JSON payloads)
##     * Velocity vector inclusion for bounded client-side dead-reckoning
##     * Monotonic sequence numbers dropping stale/out-of-order packets
##     * Adaptive send rate (15 Hz moving / 3.3 Hz idle on Cloud, 20 Hz on LAN)
##     * Live 2s ping/pong RTT latency tracking per peer + ghost-peer timeout cleanup

signal lobby_updated(players: Dictionary, host_info: Dictionary)
signal status_changed(message: String, is_error: bool)
signal race_started(map_idx: int, weather_id: String, ai_fill: bool)
signal peer_state_received(peer_id: int, state: Dictionary)
signal peer_combat_received(from_peer: int, target_peer: int, side: float, heavy: bool)
signal public_lobbies_updated(lobbies: Array)
signal map_votes_updated(tally: Dictionary, seconds_left: float, my_vote: int)
signal peer_finished_received(peer_id: int, finish_time_sec: float)

enum TransportMode { ONLINE_CLOUD, LAN_ENET }

const DEFAULT_PORT: int = 7777
const MAX_PLAYERS: int = 12
const CLOUD_SEND_INTERVAL_MOVING: float = 0.055 # ~18 Hz low-latency base for 2-4p
const CLOUD_SEND_INTERVAL_IDLE: float = 0.28    # ~3.5 Hz idle
const LAN_SEND_INTERVAL: float = 0.033          # 30 Hz crisp LAN tick on channel 1!
const JOIN_RETRY_INTERVAL_SEC: float = 1.5
const JOIN_RETRY_MAX: int = 5
const PING_INTERVAL_SEC: float = 2.0
const PEER_TIMEOUT_MS: int = 20000

var transport_mode: TransportMode = TransportMode.ONLINE_CLOUD
var is_active: bool = false
var is_host: bool = false
var room_code: String = ""
var lobby_name: String = "Downhill Pro Room"
var port: int = DEFAULT_PORT
var selected_map_idx: int = 0
var selected_weather_id: String = "auto"
var ai_fill_enabled: bool = false # Strictly ZERO AI in multiplayer!
var max_players: int = MAX_PLAYERS
var local_player_name: String = "Player 1"
var local_char_idx: int = 0
var local_bike_idx: int = 0
var local_peer_id: int = 1
var host_rtt_ms: int = 0
var peer_rtts: Dictionary = {} # peer_id -> int ms
var players: Dictionary = {}   # peer_id (int) -> {name, char_idx, bike_idx, is_host, ready}
var map_vote_active: bool = false
var map_votes: Dictionary = {} # peer_id -> map_idx
var vote_timer_sec: float = 0.0
var _my_map_vote: int = -1
var _last_vote_sec_emitted: int = -1

var _peer: ENetMultiplayerPeer = null
var _cloud: SupabaseMultiplayerClient = null
var _sync_accum: float = 0.0
var _signals_wired: bool = false
var _tx_seq: int = 0
var _peer_last_seq: Dictionary = {}
var _peer_last_seen_ms: Dictionary = {}
var _join_retry_active: bool = false
var _join_retry_accum: float = 0.0
var _join_retry_count: int = 0
var _ping_accum: float = 0.0
var _last_sent_pos: Vector3 = Vector3.ZERO
var _last_sent_vel: Vector3 = Vector3.ZERO
var _last_sent_yaw: float = 0.0
var _last_sent_anim: int = -1
var _in_race: bool = false
var _pending_join_code: String = ""

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_cloud = SupabaseMultiplayerClient.new()
	_cloud.name = "SupabaseCloudClient"
	add_child(_cloud)
	_cloud.public_lobbies_received.connect(func(list: Array): emit_signal("public_lobbies_updated", list))
	_cloud.lobby_created_ok.connect(_on_cloud_lobby_created)
	_cloud.lobby_lookup_result.connect(_on_cloud_lobby_lookup)
	_cloud.cloud_error.connect(func(m: String): emit_signal("status_changed", m, true))
	_cloud.ws_connected.connect(_on_cloud_ws_connected)
	_cloud.broadcast_received.connect(_on_cloud_broadcast)
	_wire_multiplayer_signals()

func is_cloud_configured() -> bool:
	return SupabaseMultiplayerClient.is_configured()

static func normalize_room_code(raw: String) -> String:
	var s: String = raw.to_upper().strip_edges()
	var cleaned := ""
	for i in range(s.length()):
		var ch: String = s[i]
		if (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9") or ch == "-":
			cleaned += ch
	if cleaned.length() == 4 and not cleaned.contains("-"):
		cleaned = "DH-" + cleaned
	return cleaned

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
		"max_players": max_players,
		"host_rtt_ms": host_rtt_ms,
		"peer_rtts": peer_rtts.duplicate(),
	}

func get_peer_rtt_ms(pid: int) -> int:
	if is_host:
		return clampi(int(peer_rtts.get(str(pid), 110)), 20, 600)
	var p_rtt: int = int(peer_rtts.get(str(pid), host_rtt_ms))
	return clampi(maxi(host_rtt_ms, p_rtt), 20, 600)

func _process(delta: float) -> void:
	if map_vote_active:
		vote_timer_sec = maxf(0.0, vote_timer_sec - delta)
		var sec_i: int = int(ceil(vote_timer_sec))
		if sec_i != _last_vote_sec_emitted or vote_timer_sec <= 0.0:
			_last_vote_sec_emitted = sec_i
			emit_signal("map_votes_updated", get_vote_tally(), vote_timer_sec, _my_map_vote)
		if vote_timer_sec <= 0.0:
			if is_host:
				finalize_map_vote_now()
			else:
				map_vote_active = false
	if not is_active or transport_mode != TransportMode.ONLINE_CLOUD or _cloud == null:
		return
	if _join_retry_active:
		_join_retry_accum += delta
		if _join_retry_accum >= JOIN_RETRY_INTERVAL_SEC:
			_join_retry_accum = 0.0
			_join_retry_count += 1
			if _join_retry_count > JOIN_RETRY_MAX:
				_join_retry_active = false
				leave_lobby(false)
				emit_signal("status_changed", "Host did not respond — room may have closed.", true)
				emit_signal("lobby_updated", {}, get_host_info())
				return
			_send_cloud_join_req()
			emit_signal("status_changed", "Connecting to host in %s... (attempt %d/%d)" % [room_code, _join_retry_count, JOIN_RETRY_MAX], false)

	if players.size() > 1:
		_ping_accum += delta
		if _ping_accum >= PING_INTERVAL_SEC:
			_ping_accum = 0.0
			if not is_host:
				_cloud.send_broadcast("ping", {"i": local_peer_id, "t": Time.get_ticks_msec()})
			elif _in_race:
				var now_ms: int = Time.get_ticks_msec()
				var stale_ids: Array[int] = []
				for pid_k in _peer_last_seen_ms.keys():
					var pid_i: int = int(pid_k)
					if pid_i != 1 and (now_ms - int(_peer_last_seen_ms[pid_i])) > PEER_TIMEOUT_MS:
						stale_ids.append(pid_i)
				for sid in stale_ids:
					_peer_last_seen_ms.erase(sid)
					_peer_last_seq.erase(sid)
					peer_rtts.erase(sid)
					if players.has(sid):
						var nm: String = String((players[sid] as Dictionary).get("name", "Rider"))
						players.erase(sid)
						_cloud.set_host_lobby_state(maxi(1, players.size()), "racing" if _in_race else "waiting")
						_broadcast_cloud_roster()
						emit_signal("status_changed", "%s timed out." % nm, true)
						emit_signal("lobby_updated", players.duplicate(true), get_host_info())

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
	p_bike_idx: int,
	p_weather_id: String = "auto",
	p_max_players: int = 12
) -> String:
	leave_lobby(false)
	transport_mode = TransportMode.ONLINE_CLOUD
	room_code = _generate_room_code()
	lobby_name = p_lobby_name.strip_edges() if not p_lobby_name.strip_edges().is_empty() else "World Tour Room"
	selected_map_idx = clampi(p_map_idx, 0, 5)
	selected_weather_id = p_weather_id if not p_weather_id.is_empty() else "auto"
	ai_fill_enabled = false # Strictly zero AI in multiplayer!
	max_players = clampi(p_max_players, 2, MAX_PLAYERS)
	local_player_name = p_player_name.strip_edges() if not p_player_name.strip_edges().is_empty() else "Host Rider"
	local_char_idx = posmod(p_char_idx, 6)
	local_bike_idx = posmod(p_bike_idx, 6)
	local_peer_id = 1
	host_rtt_ms = 0
	peer_rtts.clear()
	_peer_last_seq.clear()
	_peer_last_seen_ms.clear()
	_tx_seq = 0
	_in_race = false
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
	_cloud.create_cloud_lobby(room_code, lobby_name, local_player_name, selected_map_idx, selected_weather_id, ai_fill_enabled, max_players)
	emit_signal("status_changed", "ONLINE CODE %s — Creating worldwide room..." % room_code, false)
	emit_signal("lobby_updated", players.duplicate(true), get_host_info())
	return room_code

func join_online_lobby(
	p_code: String,
	p_player_name: String,
	p_char_idx: int,
	p_bike_idx: int
) -> bool:
	var c: String = normalize_room_code(p_code)
	if c.length() < 6:
		emit_signal("status_changed", "Enter a valid Room Code (e.g. DH-4K9P).", true)
		return false
	leave_lobby(false)
	transport_mode = TransportMode.ONLINE_CLOUD
	_pending_join_code = c
	local_player_name = p_player_name.strip_edges() if not p_player_name.strip_edges().is_empty() else "Guest Rider"
	local_char_idx = posmod(p_char_idx, 6)
	local_bike_idx = posmod(p_bike_idx, 6)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	local_peer_id = rng.randi_range(100, 999999)
	emit_signal("status_changed", "Checking room code %s..." % c, false)
	_cloud.lookup_lobby_by_code(c)
	return true

func _on_cloud_lobby_lookup(found: bool, ld: Dictionary, err_msg: String) -> void:
	if not found:
		is_active = false
		is_host = false
		room_code = ""
		_pending_join_code = ""
		emit_signal("status_changed", err_msg, true)
		emit_signal("lobby_updated", {}, get_host_info())
		return
	var st_s: String = String(ld.get("status", "waiting"))
	var c_code: String = String(ld.get("code", _pending_join_code)).to_upper()
	if st_s != "waiting":
		room_code = ""
		_pending_join_code = ""
		emit_signal("status_changed", "Room %s is already racing!" % c_code, true)
		emit_signal("lobby_updated", {}, get_host_info())
		return
	var cur_p: int = int(ld.get("player_count", 1))
	var max_p: int = clampi(int(ld.get("max_players", 12)), 2, MAX_PLAYERS)
	if cur_p >= max_p:
		room_code = ""
		_pending_join_code = ""
		emit_signal("status_changed", "Room %s is full (%d/%d)!" % [c_code, cur_p, max_p], true)
		emit_signal("lobby_updated", {}, get_host_info())
		return

	room_code = c_code
	_pending_join_code = ""
	lobby_name = String(ld.get("lobby_name", "World Tour Room"))
	selected_map_idx = clampi(int(ld.get("map_idx", 0)), 0, 5)
	selected_weather_id = String(ld.get("weather_id", "auto"))
	ai_fill_enabled = false # Strictly zero AI in multiplayer!
	max_players = max_p
	host_rtt_ms = 0
	peer_rtts.clear()
	_peer_last_seq.clear()
	_peer_last_seen_ms.clear()
	_tx_seq = 0
	_in_race = false
	is_active = true
	is_host = false
	players.clear()
	_cloud.connect_realtime_room(room_code)
	emit_signal("status_changed", "Found '%s' — Joining room %s..." % [lobby_name, room_code], false)
	emit_signal("lobby_updated", players.duplicate(true), get_host_info())

func update_lobby_settings(p_map_idx: int, p_weather_id: String, _p_ai_fill: bool, p_max_players: int = -1, p_lobby_name: String = "") -> void:
	if not is_active or not is_host:
		return
	selected_map_idx = clampi(p_map_idx, 0, 5)
	selected_weather_id = p_weather_id if not p_weather_id.is_empty() else "auto"
	ai_fill_enabled = false # Strictly zero AI in multiplayer!
	if p_max_players > 0:
		max_players = clampi(p_max_players, maxi(2, players.size()), MAX_PLAYERS)
	if not p_lobby_name.strip_edges().is_empty():
		lobby_name = p_lobby_name.strip_edges().left(48)
	if transport_mode == TransportMode.ONLINE_CLOUD and _cloud != null:
		_cloud.update_cloud_lobby_settings(lobby_name, selected_map_idx, selected_weather_id, ai_fill_enabled, max_players)
		_broadcast_cloud_roster()
	elif multiplayer != null and multiplayer.multiplayer_peer != null:
		_rpc_sync_lobby.rpc(players, get_host_info())
	emit_signal("lobby_updated", players.duplicate(true), get_host_info())

func update_local_loadout(p_char_idx: int, p_bike_idx: int, p_name: String = "") -> void:
	local_char_idx = posmod(p_char_idx, 6)
	local_bike_idx = posmod(p_bike_idx, 6)
	if not p_name.strip_edges().is_empty():
		local_player_name = p_name.strip_edges().left(22)
	if not is_active:
		return
	if players.has(local_peer_id):
		var pd: Dictionary = players[local_peer_id] as Dictionary
		pd["char_idx"] = local_char_idx
		pd["bike_idx"] = local_bike_idx
		pd["name"] = local_player_name
		players[local_peer_id] = pd
	if transport_mode == TransportMode.ONLINE_CLOUD and _cloud != null:
		if is_host:
			_broadcast_cloud_roster()
		else:
			_cloud.send_broadcast("player_update", {"peer_id": local_peer_id, "name": local_player_name, "char_idx": local_char_idx, "bike_idx": local_bike_idx})
	elif multiplayer != null and multiplayer.multiplayer_peer != null:
		if is_host:
			_rpc_sync_lobby.rpc(players, get_host_info())
		else:
			_rpc_register_player.rpc_id(1, local_player_name, local_char_idx, local_bike_idx)
	emit_signal("lobby_updated", players.duplicate(true), get_host_info())

func _send_cloud_join_req() -> void:
	if _cloud == null:
		return
	_cloud.send_broadcast("join_req", {
		"peer_id": local_peer_id,
		"name": local_player_name,
		"char_idx": local_char_idx,
		"bike_idx": local_bike_idx,
	})

func _broadcast_cloud_roster() -> void:
	if _cloud == null:
		return
	var roster_ser := {}
	for k in players.keys():
		roster_ser[str(k)] = players[k]
	_cloud.send_broadcast("roster", {"players": roster_ser, "host_info": get_host_info()})

func _on_cloud_lobby_created(code: String) -> void:
	emit_signal("status_changed", "WORLDWIDE LOBBY LIVE! Share Code: %s" % code, false)
	emit_signal("lobby_updated", players.duplicate(true), get_host_info())

func _on_cloud_ws_connected(code: String) -> void:
	if is_host:
		emit_signal("status_changed", "ONLINE READY (%s) — Share code with friends!" % code, false)
	else:
		_join_retry_active = true
		_join_retry_accum = 0.0
		_join_retry_count = 0
		_send_cloud_join_req()
		emit_signal("status_changed", "Connected to room %s! Syncing roster..." % code, false)

func _on_cloud_broadcast(ev: String, pl: Dictionary) -> void:
	match ev:
		"join_req":
			if not is_host:
				return
			var pid: int = int(pl.get("peer_id", 0))
			if pid <= 1 or (not players.has(pid) and players.size() >= max_players):
				return
			var is_new: bool = not players.has(pid)
			players[pid] = {
				"name": String(pl.get("name", "Rider")).left(22),
				"char_idx": posmod(int(pl.get("char_idx", 0)), 6),
				"bike_idx": posmod(int(pl.get("bike_idx", 0)), 6),
				"is_host": false,
				"ready": true,
			}
			_peer_last_seen_ms[pid] = Time.get_ticks_msec()
			if is_new:
				_cloud.set_host_lobby_state(players.size(), "racing" if _in_race else "waiting")
				emit_signal("status_changed", "%s joined room %s!" % [String(players[pid]["name"]), room_code], false)
			_broadcast_cloud_roster()
			emit_signal("lobby_updated", players.duplicate(true), get_host_info())
		"player_update":
			if not is_host:
				return
			var upid: int = int(pl.get("peer_id", 0))
			if not players.has(upid):
				return
			players[upid] = {
				"name": String(pl.get("name", "Rider")).left(22),
				"char_idx": posmod(int(pl.get("char_idx", 0)), 6),
				"bike_idx": posmod(int(pl.get("bike_idx", 0)), 6),
				"is_host": false,
				"ready": true,
			}
			_broadcast_cloud_roster()
			emit_signal("lobby_updated", players.duplicate(true), get_host_info())
		"roster":
			if is_host:
				return
			var raw_p: Dictionary = pl.get("players", {}) as Dictionary
			players.clear()
			for ks in raw_p.keys():
				players[int(ks)] = raw_p[ks]
			if players.has(local_peer_id):
				_join_retry_active = false
			var hi: Dictionary = pl.get("host_info", {}) as Dictionary
			lobby_name = String(hi.get("lobby_name", lobby_name))
			selected_map_idx = clampi(int(hi.get("map_idx", selected_map_idx)), 0, 5)
			selected_weather_id = String(hi.get("weather_id", selected_weather_id))
			ai_fill_enabled = false
			max_players = clampi(int(hi.get("max_players", max_players)), 2, MAX_PLAYERS)
			if hi.has("peer_rtts") and hi["peer_rtts"] is Dictionary:
				peer_rtts = (hi["peer_rtts"] as Dictionary).duplicate()
			if not _in_race:
				emit_signal("lobby_updated", players.duplicate(true), get_host_info())
		"ping":
			if not is_host:
				return
			var src_p: int = int(pl.get("i", 0))
			_peer_last_seen_ms[src_p] = Time.get_ticks_msec()
			_cloud.send_broadcast("pong", {"to": src_p, "t": int(pl.get("t", 0)), "rtts": peer_rtts})
		"pong":
			if is_host:
				return
			if int(pl.get("to", 0)) == local_peer_id:
				var raw_rtt: int = clampi(Time.get_ticks_msec() - int(pl.get("t", 0)), 1, 2000)
				host_rtt_ms = raw_rtt if host_rtt_ms <= 0 else int(lerpf(float(host_rtt_ms), float(raw_rtt), 0.35))
				_cloud.send_broadcast("rtt_rep", {"i": local_peer_id, "ms": host_rtt_ms})
				if pl.has("rtts") and pl["rtts"] is Dictionary:
					peer_rtts = (pl["rtts"] as Dictionary).duplicate()
				if not _in_race:
					emit_signal("lobby_updated", players.duplicate(true), get_host_info())
		"rtt_rep":
			if not is_host:
				return
			var rp_id: int = int(pl.get("i", 0))
			if rp_id > 1:
				peer_rtts[str(rp_id)] = clampi(int(pl.get("ms", 0)), 1, 2000)
				_peer_last_seen_ms[rp_id] = Time.get_ticks_msec()
				if not _in_race:
					emit_signal("lobby_updated", players.duplicate(true), get_host_info())
		"start_race":
			_join_retry_active = false
			_in_race = true
			map_vote_active = false
			map_votes.clear()
			_my_map_vote = -1
			_last_vote_sec_emitted = -1
			selected_map_idx = clampi(int(pl.get("map_idx", selected_map_idx)), 0, 5)
			selected_weather_id = String(pl.get("weather_id", selected_weather_id))
			ai_fill_enabled = false
			emit_signal("race_started", selected_map_idx, selected_weather_id, false)
		"vote_open":
			var new_dur: float = maxf(3.0, float(pl.get("dur", 15.0)))
			if not map_vote_active:
				map_vote_active = true
				vote_timer_sec = new_dur
			else:
				vote_timer_sec = minf(vote_timer_sec, new_dur) if vote_timer_sec > 0.5 else new_dur
			_last_vote_sec_emitted = int(ceil(vote_timer_sec))
			# Preserve any early votes already cast instead of wiping!
			if _my_map_vote >= 0:
				map_votes[local_peer_id] = _my_map_vote
				_cloud.send_broadcast("map_vote", {"i": local_peer_id, "m": _my_map_vote})
			emit_signal("map_votes_updated", get_vote_tally(), vote_timer_sec, _my_map_vote)
		"map_vote":
			var vpid: int = int(pl.get("i", 0))
			var vm: int = clampi(int(pl.get("m", 0)), 0, 5)
			if vpid != 0:
				map_votes[vpid] = vm
				emit_signal("map_votes_updated", get_vote_tally(), vote_timer_sec, _my_map_vote)
		"peer_fin":
			emit_signal("peer_finished_received", int(pl.get("i", 0)), float(pl.get("t", 0.0)))
			# If Host receives first finisher and voting hasn't opened yet, open voting automatically for everyone!
			if is_host and not map_vote_active:
				start_map_vote(15.0)
		"s", "state":
			_ingest_cloud_state(ev, pl)
		"combat":
			emit_signal("peer_combat_received", int(pl.get("from", 0)), int(pl.get("target", 0)), float(pl.get("side", 1.0)), bool(pl.get("heavy", false)))
		"host_closed":
			var old_rc: String = room_code
			leave_lobby(false)
			emit_signal("status_changed", "Host closed room %s." % old_rc, true)
			emit_signal("lobby_updated", {}, get_host_info())
		"leave":
			var lid: int = int(pl.get("peer_id", 0))
			if players.has(lid):
				var lnm: String = String((players[lid] as Dictionary).get("name", "Rider"))
				players.erase(lid)
				peer_rtts.erase(str(lid))
				_peer_last_seq.erase(lid)
				_peer_last_seen_ms.erase(lid)
				if is_host:
					_cloud.set_host_lobby_state(maxi(1, players.size()), "racing" if _in_race else "waiting")
					_broadcast_cloud_roster()
				emit_signal("status_changed", "%s left." % lnm, false)
				emit_signal("lobby_updated", players.duplicate(true), get_host_info())

func _ingest_cloud_state(ev: String, pl: Dictionary) -> void:
	var sid: int = int(pl.get("i", pl.get("peer_id", 0)))
	if sid == 0 or sid == local_peer_id:
		return
	var seq: int = int(pl.get("q", pl.get("seq", 0)))
	if seq > 0 and seq <= int(_peer_last_seq.get(sid, 0)):
		return
	if seq > 0:
		_peer_last_seq[sid] = seq
	_peer_last_seen_ms[sid] = Time.get_ticks_msec()

	var d_arr: Variant = pl.get("d", null)
	if d_arr is Array and (d_arr as Array).size() >= 12:
		var da: Array = d_arr as Array
		emit_signal("peer_state_received", sid, {
			"pos": Vector3(float(da[0]), float(da[1]), float(da[2])),
			"vel": Vector3(float(da[3]), float(da[4]), float(da[5])),
			"yaw": float(da[6]),
			"pitch": float(da[7]),
			"roll": float(da[8]),
			"speed_mps": float(da[9]),
			"progress_01": float(da[10]),
			"anim_state": int(da[11]),
			"seq": seq,
			"t_ms": int(pl.get("t", Time.get_ticks_msec())),
		})
		return

	var p_arr: Array = pl.get("p" if ev == "s" else "pos", [0.0, 0.0, 0.0]) as Array
	var v_arr: Array = pl.get("v", [0.0, 0.0, 0.0]) as Array
	var r_arr: Array = pl.get("r", []) as Array
	var yaw_v: float = float(r_arr[0]) if r_arr.size() >= 3 else float(pl.get("yaw", 0.0))
	var pitch_v: float = float(r_arr[1]) if r_arr.size() >= 3 else float(pl.get("pitch", 0.0))
	var roll_v: float = float(r_arr[2]) if r_arr.size() >= 3 else float(pl.get("roll", 0.0))
	emit_signal("peer_state_received", sid, {
		"pos": Vector3(float(p_arr[0]), float(p_arr[1]), float(p_arr[2])),
		"vel": Vector3(float(v_arr[0]), float(v_arr[1]), float(v_arr[2])) if v_arr.size() >= 3 else Vector3.ZERO,
		"yaw": yaw_v,
		"pitch": pitch_v,
		"roll": roll_v,
		"speed_mps": float(pl.get("s" if ev == "s" else "spd", 0.0)),
		"progress_01": float(pl.get("g" if ev == "s" else "prog", 0.0)),
		"anim_state": int(pl.get("a" if ev == "s" else "anim", 0)),
		"seq": seq,
		"t_ms": int(pl.get("t", Time.get_ticks_msec())),
	})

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
	p_bike_idx: int,
	p_weather_id: String = "auto",
	p_max_players: int = 12
) -> bool:
	leave_lobby(false)
	_wire_multiplayer_signals()
	transport_mode = TransportMode.LAN_ENET
	room_code = ""
	lobby_name = p_lobby_name.strip_edges() if not p_lobby_name.strip_edges().is_empty() else "Downhill LAN Room"
	port = clampi(p_port, 1024, 65535)
	selected_map_idx = clampi(p_map_idx, 0, 5)
	selected_weather_id = p_weather_id if not p_weather_id.is_empty() else "auto"
	ai_fill_enabled = false # Strictly zero AI in multiplayer!
	max_players = clampi(p_max_players, 2, MAX_PLAYERS)
	local_player_name = p_player_name.strip_edges() if not p_player_name.strip_edges().is_empty() else "Host Rider"
	local_char_idx = posmod(p_char_idx, 6)
	local_bike_idx = posmod(p_bike_idx, 6)
	local_peer_id = 1
	peer_rtts.clear()
	_peer_last_seq.clear()
	_tx_seq = 0
	_in_race = false

	var peer := ENetMultiplayerPeer.new()
	var err: Error = peer.create_server(port, max_players - 1)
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
	_join_retry_active = false
	_pending_join_code = ""
	if _cloud != null and is_active and transport_mode == TransportMode.ONLINE_CLOUD:
		if is_host:
			_cloud.send_broadcast("host_closed", {"code": room_code})
		else:
			_cloud.send_broadcast("leave", {"peer_id": local_peer_id})
		_cloud.close_cloud_lobby()
	if _peer != null:
		_peer.close()
		_peer = null
	if multiplayer != null and multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer = null
	is_active = false
	is_host = false
	_in_race = false
	room_code = ""
	host_rtt_ms = 0
	peer_rtts.clear()
	_peer_last_seq.clear()
	_peer_last_seen_ms.clear()
	players.clear()
	if announce:
		emit_signal("status_changed", "Left lobby.", false)
		emit_signal("lobby_updated", {}, get_host_info())

func start_multiplayer_race(p_map_idx: int, p_weather_id: String, _p_ai_fill: bool) -> void:
	if not is_active or not is_host:
		return
	selected_map_idx = clampi(p_map_idx, 0, 5)
	selected_weather_id = p_weather_id if not p_weather_id.is_empty() else "auto"
	ai_fill_enabled = false # Strictly ZERO AI in multiplayer!
	_in_race = true
	map_vote_active = false
	map_votes.clear()
	_my_map_vote = -1
	_last_vote_sec_emitted = -1
	if transport_mode == TransportMode.ONLINE_CLOUD:
		_cloud.set_host_lobby_state(players.size(), "racing")
		_cloud.send_broadcast("start_race", {"map_idx": selected_map_idx, "weather_id": selected_weather_id, "ai_fill": false})
		emit_signal("race_started", selected_map_idx, selected_weather_id, false)
	else:
		_rpc_start_race.rpc(selected_map_idx, selected_weather_id, false)

func start_map_vote(duration_sec: float = 15.0) -> void:
	var new_dur: float = maxf(3.0, duration_sec)
	if not map_vote_active:
		map_vote_active = true
		vote_timer_sec = new_dur
	elif vote_timer_sec <= 0.1:
		vote_timer_sec = new_dur
	_last_vote_sec_emitted = int(ceil(vote_timer_sec))
	if is_active:
		if transport_mode == TransportMode.ONLINE_CLOUD and _cloud != null:
			_cloud.send_broadcast("vote_open", {"dur": vote_timer_sec})
		elif is_host and multiplayer != null and multiplayer.multiplayer_peer != null:
			_rpc_vote_open.rpc(vote_timer_sec)
	emit_signal("map_votes_updated", get_vote_tally(), vote_timer_sec, _my_map_vote)

func cast_map_vote(map_idx: int) -> void:
	var m: int = clampi(map_idx, 0, 5)
	_my_map_vote = m
	map_votes[local_peer_id] = m
	if not map_vote_active:
		map_vote_active = true
		vote_timer_sec = 15.0
		_last_vote_sec_emitted = 15
		if is_active and transport_mode == TransportMode.ONLINE_CLOUD and _cloud != null:
			_cloud.send_broadcast("vote_open", {"dur": vote_timer_sec})
	if is_active:
		if transport_mode == TransportMode.ONLINE_CLOUD and _cloud != null:
			_cloud.send_broadcast("map_vote", {"i": local_peer_id, "m": m})
		elif multiplayer != null and multiplayer.multiplayer_peer != null:
			_rpc_map_vote.rpc(m)
	emit_signal("map_votes_updated", get_vote_tally(), vote_timer_sec, _my_map_vote)

func get_vote_tally() -> Dictionary:
	var tally := {0: 0, 1: 0, 2: 0, 3: 0, 4: 0, 5: 0}
	for pid in map_votes.keys():
		var m: int = clampi(int(map_votes[pid]), 0, 5)
		tally[m] = int(tally[m]) + 1
	return tally

func get_winning_map_idx(fallback_next: int = 0) -> int:
	var tally: Dictionary = get_vote_tally()
	var best_v: int = 0
	var leaders: Array[int] = []
	for m in range(6):
		var c: int = int(tally.get(m, 0))
		if c > best_v:
			best_v = c
			leaders = [m]
		elif c == best_v and c > 0:
			leaders.append(m)
	if leaders.is_empty():
		return posmod(fallback_next, 6)
	return leaders[randi() % leaders.size()]

func finalize_map_vote_now() -> void:
	if not is_active or not is_host:
		return
	var win_m: int = get_winning_map_idx(posmod(selected_map_idx + 1, 6))
	map_vote_active = false
	start_multiplayer_race(win_m, selected_weather_id, ai_fill_enabled)

func broadcast_finish(time_sec: float) -> void:
	if not is_active:
		return
	if transport_mode == TransportMode.ONLINE_CLOUD and _cloud != null:
		_cloud.send_broadcast("peer_fin", {"i": local_peer_id, "t": snappedf(time_sec, 0.01)})
	elif multiplayer != null and multiplayer.multiplayer_peer != null:
		_rpc_peer_finish.rpc(time_sec)

func broadcast_local_state(delta: float, pos: Vector3, vel: Vector3, yaw: float, pitch: float, roll: float, speed_mps: float, progress_01: float, anim_state: int) -> void:
	if not is_active or players.size() <= 1:
		return
	var moving: bool = (absf(speed_mps) >= 0.35 or pos.distance_to(_last_sent_pos) > 0.05)
	# Dynamic player-count-aware cloud rate (lowest possible latency within Supabase Free Tier cap!)
	var n_pl: int = maxi(2, players.size())
	var dyn_cloud_mov: float = 0.055 if n_pl <= 4 else (0.080 if n_pl <= 8 else 0.115)
	var min_interval: float = (dyn_cloud_mov if moving else CLOUD_SEND_INTERVAL_IDLE) if transport_mode == TransportMode.ONLINE_CLOUD else LAN_SEND_INTERVAL
	# Event-driven immediate burst on sudden steering, hard brake/accel, jump, or crash (floored at 45ms!)
	var yaw_delta: float = absf(wrapf(yaw - _last_sent_yaw, -PI, PI))
	var vel_delta: float = vel.distance_to(_last_sent_vel)
	var urgent_event: bool = (anim_state != _last_sent_anim) or (yaw_delta > 0.14) or (vel_delta > 3.5)
	var eff_interval: float = minf(min_interval, 0.045) if (urgent_event and transport_mode == TransportMode.ONLINE_CLOUD) else (minf(min_interval, 0.025) if urgent_event else min_interval)
	_sync_accum += delta
	if _sync_accum < eff_interval:
		return
	_sync_accum = 0.0
	_tx_seq += 1
	_last_sent_pos = pos
	_last_sent_vel = vel
	_last_sent_yaw = yaw
	_last_sent_anim = anim_state
	if transport_mode == TransportMode.ONLINE_CLOUD:
		# Ultra-compact flat array state (~50% smaller JSON + sender timestamp t for adaptive jitter buffer!)
		_cloud.send_broadcast("s", {
			"i": local_peer_id,
			"q": _tx_seq,
			"t": Time.get_ticks_msec(),
			"d": [
				snappedf(pos.x, 0.01), snappedf(pos.y, 0.01), snappedf(pos.z, 0.01),
				snappedf(vel.x, 0.05), snappedf(vel.y, 0.05), snappedf(vel.z, 0.05),
				snappedf(yaw, 0.004), snappedf(pitch, 0.004), snappedf(roll, 0.004),
				snappedf(speed_mps, 0.1), snappedf(progress_01, 0.0005), anim_state,
			],
		})
	elif multiplayer != null and multiplayer.multiplayer_peer != null:
		_rpc_peer_state.rpc(pos, vel, yaw, pitch, roll, speed_mps, progress_01, anim_state, _tx_seq)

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
		_peer_last_seq.erase(id)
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
	selected_map_idx = clampi(int(p_host_info.get("map_idx", selected_map_idx)), 0, 5)
	selected_weather_id = String(p_host_info.get("weather_id", selected_weather_id))
	ai_fill_enabled = false
	max_players = clampi(int(p_host_info.get("max_players", max_players)), 2, MAX_PLAYERS)
	emit_signal("lobby_updated", players.duplicate(true), p_host_info)

@rpc("authority", "call_local", "reliable")
func _rpc_start_race(p_map_idx: int, p_weather_id: String, _p_ai_fill: bool) -> void:
	_in_race = true
	map_vote_active = false
	map_votes.clear()
	_my_map_vote = -1
	_last_vote_sec_emitted = -1
	ai_fill_enabled = false
	emit_signal("race_started", p_map_idx, p_weather_id, false)

@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _rpc_peer_state(pos: Vector3, vel: Vector3, yaw: float, pitch: float, roll: float, speed_mps: float, progress_01: float, anim_state: int, seq: int) -> void:
	var sid: int = multiplayer.get_remote_sender_id()
	if sid <= 0:
		return
	if seq > 0 and seq <= int(_peer_last_seq.get(sid, 0)):
		return
	if seq > 0:
		_peer_last_seq[sid] = seq
	emit_signal("peer_state_received", sid, {"pos": pos, "vel": vel, "yaw": yaw, "pitch": pitch, "roll": roll, "speed_mps": speed_mps, "progress_01": progress_01, "anim_state": anim_state, "seq": seq, "t_ms": Time.get_ticks_msec()})

@rpc("any_peer", "reliable")
func _rpc_combat_hit(target_peer: int, side: float, heavy: bool) -> void:
	emit_signal("peer_combat_received", multiplayer.get_remote_sender_id(), target_peer, side, heavy)

@rpc("authority", "call_local", "reliable")
func _rpc_vote_open(dur: float) -> void:
	var new_dur: float = maxf(3.0, dur)
	if not map_vote_active:
		map_vote_active = true
		vote_timer_sec = new_dur
	elif vote_timer_sec <= 0.1:
		vote_timer_sec = new_dur
	_last_vote_sec_emitted = int(ceil(vote_timer_sec))
	if _my_map_vote >= 0:
		map_votes[local_peer_id] = _my_map_vote
	emit_signal("map_votes_updated", get_vote_tally(), vote_timer_sec, _my_map_vote)

@rpc("any_peer", "reliable")
func _rpc_map_vote(map_idx: int) -> void:
	var sid: int = multiplayer.get_remote_sender_id()
	if sid <= 0:
		sid = local_peer_id
	map_votes[sid] = clampi(map_idx, 0, 5)
	emit_signal("map_votes_updated", get_vote_tally(), vote_timer_sec, _my_map_vote)

@rpc("any_peer", "reliable")
func _rpc_peer_finish(time_sec: float) -> void:
	emit_signal("peer_finished_received", multiplayer.get_remote_sender_id(), time_sec)
	if is_host and not map_vote_active:
		start_map_vote(15.0)
