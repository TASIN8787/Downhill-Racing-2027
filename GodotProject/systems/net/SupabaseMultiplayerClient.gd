class_name SupabaseMultiplayerClient
extends Node

## 24/7 Free Worldwide Online Multiplayer Client for Downhill Racing 2027.
## Uses ONLY the public Supabase publishable client key (never a secret/service key!).
## - REST Lobby Directory (`public.mp_lobbies` with strict RLS & hidden `host_token`).
## - Real room-code REST lookup validation before joining WebSocket channels.
## - Supabase Realtime Phoenix Channels WebSocket (`WebSocketPeer`) optimized for
##   international / high-latency connections: tuned buffers, 20s heartbeat, capped
##   per-frame drain, and same-frame state coalescing to eliminate lag-burst spikes.

signal public_lobbies_received(lobbies: Array)
signal lobby_created_ok(code: String)
signal lobby_lookup_result(found: bool, lobby_data: Dictionary, error_msg: String)
signal cloud_error(msg: String)
signal ws_connected(room_code: String)
signal broadcast_received(event_name: String, payload: Dictionary)

const SUPABASE_URL: String = "https://ouksjumdormoacdpyasm.supabase.co"
const SUPABASE_KEY: String = "sb_publishable_D1SgaJraorHbOhtowd64bQ_HLqlV45s"
const MAX_PACKETS_PER_FRAME: int = 64
const WS_HEARTBEAT_SEC: float = 18.0
const HOST_HEARTBEAT_SEC: float = 20.0

var current_room_code: String = ""
var current_host_token: String = ""
var is_room_joined: bool = false

var _ws: WebSocketPeer = null
var _ws_topic: String = ""
var _ws_join_sent: bool = false
var _ws_hb_accum: float = 0.0
var _host_hb_accum: float = 0.0
var _ws_want_connected: bool = false
var _ws_reconnect_accum: float = 0.0
var _ws_reconnect_delay: float = 1.5
var _ws_reconnect_attempts: int = 0
var _ref_counter: int = 1
var _http_create: HTTPRequest
var _http_list: HTTPRequest
var _http_lookup: HTTPRequest
var _http_patch: HTTPRequest
var _http_del: HTTPRequest
var _pending_lookup_code: String = ""
var _host_hb_active: bool = false
var _host_hb_count: int = 1
var _host_hb_status: String = "waiting"
var _host_lobby_name: String = ""
var _host_map_idx: int = 0
var _host_weather_id: String = "auto"
var _host_ai_fill: bool = false
var _host_max_players: int = 12

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_http_create = _make_http("HttpCreate", _on_create_done)
	_http_list = _make_http("HttpList", _on_list_done)
	_http_lookup = _make_http("HttpLookup", _on_lookup_done)
	_http_patch = _make_http("HttpPatch", _on_patch_done)
	_http_del = _make_http("HttpDelete", _on_del_done)

func _make_http(nm: String, cb: Callable) -> HTTPRequest:
	var h := HTTPRequest.new()
	h.name = nm
	h.timeout = 8.0
	h.use_threads = true # Offload DNS/TLS/HTTP off the render thread for zero frame stutter!
	h.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(h)
	h.request_completed.connect(cb)
	return h

static func is_configured() -> bool:
	return SUPABASE_URL.begins_with("https://") and SUPABASE_KEY.length() > 16

func _base_headers(extra: PackedStringArray = PackedStringArray()) -> PackedStringArray:
	var h := PackedStringArray([
		"apikey: " + SUPABASE_KEY,
		"Authorization: Bearer " + SUPABASE_KEY,
		"Content-Type: application/json",
	])
	for ex in extra:
		h.append(ex)
	return h

func _generate_host_token() -> String:
	var crypto := Crypto.new()
	return crypto.generate_random_bytes(16).hex_encode()

func create_cloud_lobby(code: String, lobby_name: String, host_name: String, map_idx: int, weather_id: String, ai_fill: bool, max_players: int = 12) -> void:
	if not is_configured():
		emit_signal("cloud_error", "Cloud multiplayer is not configured.")
		return
	current_room_code = code.to_upper().strip_edges()
	current_host_token = _generate_host_token()
	_host_hb_active = true
	_host_hb_count = 1
	_host_hb_status = "waiting"
	_host_lobby_name = lobby_name.left(48)
	_host_map_idx = clampi(map_idx, 0, 5)
	_host_weather_id = weather_id if not weather_id.is_empty() else "auto"
	_host_ai_fill = false # Multiplayer is strictly human-vs-human (zero AI!)
	_host_max_players = clampi(max_players, 2, 12)
	_host_hb_accum = 0.0
	var payload := {
		"code": current_room_code,
		"lobby_name": _host_lobby_name,
		"host_name": host_name.left(32),
		"host_token": current_host_token,
		"map_idx": _host_map_idx,
		"weather_id": _host_weather_id,
		"ai_fill": _host_ai_fill,
		"status": "waiting",
		"player_count": 1,
		"max_players": _host_max_players,
	}
	var err: Error = _http_create.request(
		SUPABASE_URL + "/rest/v1/mp_lobbies",
		_base_headers(PackedStringArray(["Prefer: return=minimal"])),
		HTTPClient.METHOD_POST,
		JSON.stringify(payload)
	)
	if err != OK:
		emit_signal("cloud_error", "Cloud create request failed (%d)" % int(err))
		return
	connect_realtime_room(current_room_code)

func lookup_lobby_by_code(code: String) -> void:
	if not is_configured():
		emit_signal("lobby_lookup_result", false, {}, "Cloud multiplayer is not configured.")
		return
	_pending_lookup_code = code.to_upper().strip_edges()
	if _http_lookup.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		_http_lookup.cancel_request()
	var q: String = "/rest/v1/mp_lobbies?select=code,lobby_name,host_name,map_idx,weather_id,ai_fill,status,player_count,max_players,updated_at&code=eq.%s&limit=1" % _pending_lookup_code.uri_encode()
	var err: Error = _http_lookup.request(SUPABASE_URL + q, _base_headers(), HTTPClient.METHOD_GET)
	if err != OK:
		emit_signal("lobby_lookup_result", false, {}, "Could not reach server to verify room code.")

func fetch_public_lobbies() -> void:
	if not is_configured():
		return
	if _http_list.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	# Filter out stale/crashed rooms older than 90s UTC so only live waiting lobbies appear!
	var cutoff_unix: int = int(Time.get_unix_time_from_system()) - 90
	var cutoff_iso: String = Time.get_datetime_string_from_unix_time(cutoff_unix) + "Z"
	var q: String = "/rest/v1/mp_lobbies?select=code,lobby_name,host_name,map_idx,weather_id,ai_fill,status,player_count,max_players,updated_at&status=eq.waiting&updated_at=gt.%s&order=updated_at.desc&limit=16" % cutoff_iso.uri_encode()
	_http_list.request(SUPABASE_URL + q, _base_headers(), HTTPClient.METHOD_GET)

func set_host_lobby_state(player_count: int, status_str: String) -> void:
	_host_hb_count = clampi(player_count, 1, _host_max_players)
	_host_hb_status = status_str
	if not _host_hb_active or current_room_code.is_empty() or current_host_token.is_empty():
		return
	if _http_patch.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	var body := {
		"player_count": _host_hb_count,
		"status": _host_hb_status,
		"updated_at": Time.get_datetime_string_from_system(true) + "Z",
	}
	_http_patch.request(
		SUPABASE_URL + "/rest/v1/mp_lobbies?code=eq." + current_room_code.uri_encode(),
		_base_headers(PackedStringArray(["x-host-token: " + current_host_token, "Prefer: return=minimal"])),
		HTTPClient.METHOD_PATCH,
		JSON.stringify(body)
	)

func update_cloud_lobby_settings(p_lobby_name: String, p_map_idx: int, p_weather_id: String, p_ai_fill: bool, p_max_players: int) -> void:
	_host_lobby_name = p_lobby_name.strip_edges().left(48) if not p_lobby_name.strip_edges().is_empty() else _host_lobby_name
	_host_map_idx = clampi(p_map_idx, 0, 5)
	_host_weather_id = p_weather_id if not p_weather_id.is_empty() else "auto"
	_host_ai_fill = false # Strictly human-vs-human in multiplayer!
	_host_max_players = clampi(p_max_players, 2, 12)
	if not _host_hb_active or current_room_code.is_empty() or current_host_token.is_empty():
		return
	if _http_patch.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		_http_patch.cancel_request()
	var body := {
		"lobby_name": _host_lobby_name,
		"map_idx": _host_map_idx,
		"weather_id": _host_weather_id,
		"ai_fill": _host_ai_fill,
		"max_players": _host_max_players,
		"player_count": clampi(_host_hb_count, 1, _host_max_players),
		"updated_at": Time.get_datetime_string_from_system(true) + "Z",
	}
	_http_patch.request(
		SUPABASE_URL + "/rest/v1/mp_lobbies?code=eq." + current_room_code.uri_encode(),
		_base_headers(PackedStringArray(["x-host-token: " + current_host_token, "Prefer: return=minimal"])),
		HTTPClient.METHOD_PATCH,
		JSON.stringify(body)
	)

func close_cloud_lobby() -> void:
	if _host_hb_active and not current_room_code.is_empty() and not current_host_token.is_empty():
		_http_del.request(
			SUPABASE_URL + "/rest/v1/mp_lobbies?code=eq." + current_room_code.uri_encode(),
			_base_headers(PackedStringArray(["x-host-token: " + current_host_token])),
			HTTPClient.METHOD_DELETE
		)
	_host_hb_active = false
	disconnect_realtime_room()
	current_room_code = ""
	current_host_token = ""

func connect_realtime_room(room_code: String) -> void:
	disconnect_realtime_room()
	current_room_code = room_code.to_upper().strip_edges()
	_ws_want_connected = true
	_ws_reconnect_attempts = 0
	_ws_reconnect_delay = 1.5
	_ws_reconnect_accum = 0.0
	_open_ws_socket()

func _open_ws_socket() -> void:
	if current_room_code.is_empty():
		return
	_ws_topic = "realtime:lobby-" + current_room_code
	var wss_url: String = SUPABASE_URL.replace("https://", "wss://") + "/realtime/v1/websocket?apikey=" + SUPABASE_KEY + "&vsn=1.0.0"
	_ws = WebSocketPeer.new()
	# Larger buffers absorb cross-country jitter bursts cleanly without dropping packets
	_ws.inbound_buffer_size = 131072
	_ws.outbound_buffer_size = 65536
	_ws_join_sent = false
	_ws_hb_accum = 0.0
	is_room_joined = false
	var err: Error = _ws.connect_to_url(wss_url)
	if err != OK:
		emit_signal("cloud_error", "WebSocket connect failed (%d)" % int(err))
		_ws = null

func disconnect_realtime_room() -> void:
	_ws_want_connected = false
	_ws_reconnect_attempts = 0
	if _ws != null:
		_ws.close()
		_ws = null
	_ws_join_sent = false
	is_room_joined = false

func send_broadcast(event_name: String, payload: Dictionary) -> void:
	if _ws == null or not is_room_joined or _ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	var msg := {
		"topic": _ws_topic,
		"event": "broadcast",
		"payload": {
			"type": "broadcast",
			"event": event_name,
			"payload": payload,
		},
		"ref": str(_ref_counter),
	}
	_ref_counter += 1
	_ws.send_text(JSON.stringify(msg))
	# Immediate non-blocking poll flushes outbound WS frame on the same tick (saves up to 16ms latency!)
	_ws.poll()

func _physics_process(delta: float) -> void:
	# Poll WebSocket at fixed 60 Hz cadence so inbound state & ping/pong never stall behind render FPS!
	if _ws != null:
		_poll_ws_step(delta)

func _process(delta: float) -> void:
	if _host_hb_active:
		_host_hb_accum += delta
		var hb_period: float = 45.0 if _host_hb_status == "racing" else HOST_HEARTBEAT_SEC
		if _host_hb_accum >= hb_period:
			_host_hb_accum = 0.0
			set_host_lobby_state(_host_hb_count, _host_hb_status)

	if _ws == null:
		if _ws_want_connected and not current_room_code.is_empty():
			_ws_reconnect_accum += delta
			if _ws_reconnect_accum >= _ws_reconnect_delay:
				_ws_reconnect_accum = 0.0
				_ws_reconnect_attempts += 1
				if _ws_reconnect_attempts <= 6:
					_ws_reconnect_delay = minf(_ws_reconnect_delay * 1.8, 10.0)
					_open_ws_socket()
				else:
					_ws_want_connected = false
					emit_signal("cloud_error", "Lost connection to room %s after retries." % current_room_code)
		return
	_poll_ws_step(0.0)

func _poll_ws_step(delta: float) -> void:
	if _ws == null:
		return
	_ws.poll()
	var st: WebSocketPeer.State = _ws.get_ready_state()
	if st == WebSocketPeer.STATE_OPEN:
		if not _ws_join_sent:
			_ws_join_sent = true
			var join_msg := {
				"topic": _ws_topic,
				"event": "phx_join",
				"payload": {"config": {"broadcast": {"self": false, "ack": false}}},
				"ref": str(_ref_counter),
			}
			_ref_counter += 1
			_ws.send_text(JSON.stringify(join_msg))

		_ws_hb_accum += delta
		if _ws_hb_accum >= WS_HEARTBEAT_SEC:
			_ws_hb_accum = 0.0
			var hb := {"topic": "phoenix", "event": "heartbeat", "payload": {}, "ref": str(_ref_counter)}
			_ref_counter += 1
			_ws.send_text(JSON.stringify(hb))

		# Cap per-frame packet drain & coalesce state packets per sender so lag bursts never hitch frame time
		var drained: int = 0
		var coalesced_states: Dictionary = {}
		while _ws.get_available_packet_count() > 0 and drained < MAX_PACKETS_PER_FRAME:
			drained += 1
			var raw: String = _ws.get_packet().get_string_from_utf8()
			var parsed: Variant = JSON.parse_string(raw)
			if not (parsed is Dictionary):
				continue
			var d := parsed as Dictionary
			var ev: String = String(d.get("event", ""))
			if ev == "phx_reply" and String(d.get("topic", "")) == _ws_topic:
				var pl: Dictionary = d.get("payload", {}) as Dictionary
				if String(pl.get("status", "")) == "ok" and not is_room_joined:
					is_room_joined = true
					_ws_reconnect_attempts = 0
					_ws_reconnect_delay = 1.5
					emit_signal("ws_connected", current_room_code)
			elif ev == "broadcast":
				var b_pl: Dictionary = d.get("payload", {}) as Dictionary
				var b_ev: String = String(b_pl.get("event", ""))
				var b_data: Variant = b_pl.get("payload", {})
				if b_data is Dictionary:
					var bd := b_data as Dictionary
					if b_ev == "s" or b_ev == "state":
						var sid: int = int(bd.get("i", bd.get("peer_id", 0)))
						if sid != 0:
							coalesced_states[sid] = {"ev": b_ev, "data": bd}
					else:
						emit_signal("broadcast_received", b_ev, bd)
		for sid_k in coalesced_states.keys():
			var cs: Dictionary = coalesced_states[sid_k] as Dictionary
			emit_signal("broadcast_received", String(cs["ev"]), cs["data"] as Dictionary)
	elif st == WebSocketPeer.STATE_CLOSED:
		var was_joined: bool = is_room_joined
		if _ws != null:
			_ws = null
		_ws_join_sent = false
		is_room_joined = false
		if _ws_want_connected and not current_room_code.is_empty():
			_ws_reconnect_accum = 0.0
			if was_joined:
				emit_signal("cloud_error", "Reconnecting to room %s..." % current_room_code)
		elif was_joined:
			emit_signal("cloud_error", "Disconnected from Supabase Realtime room.")

func _on_create_done(result: int, code: int, _hdrs: PackedStringArray, body: PackedByteArray) -> void:
	if result == HTTPRequest.RESULT_SUCCESS and (code == 200 or code == 201 or code == 204):
		emit_signal("lobby_created_ok", current_room_code)
	else:
		emit_signal("cloud_error", "Cloud lobby create HTTP %d (%s)" % [code, body.get_string_from_utf8().left(80)])

func _on_lookup_done(result: int, code: int, _hdrs: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		emit_signal("lobby_lookup_result", false, {}, "Network error verifying room %s (HTTP %d)." % [_pending_lookup_code, code])
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if parsed is Array:
		var arr := parsed as Array
		if arr.is_empty():
			emit_signal("lobby_lookup_result", false, {}, "Room code %s not found or expired!" % _pending_lookup_code)
			return
		emit_signal("lobby_lookup_result", true, arr[0] as Dictionary, "")
		return
	emit_signal("lobby_lookup_result", false, {}, "Invalid server response for room %s." % _pending_lookup_code)

func _on_list_done(result: int, code: int, _hdrs: PackedStringArray, body: PackedByteArray) -> void:
	if result == HTTPRequest.RESULT_SUCCESS and code == 200:
		var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
		if parsed is Array:
			emit_signal("public_lobbies_received", parsed as Array)
			return
	emit_signal("public_lobbies_received", [])

func _on_patch_done(_r: int, _c: int, _h: PackedStringArray, _b: PackedByteArray) -> void:
	pass

func _on_del_done(_r: int, _c: int, _h: PackedStringArray, _b: PackedByteArray) -> void:
	pass
