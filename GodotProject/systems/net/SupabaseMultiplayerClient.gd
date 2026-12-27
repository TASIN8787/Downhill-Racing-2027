class_name SupabaseMultiplayerClient
extends Node

## 24/7 Free Worldwide Online Multiplayer Client for Downhill Racing 2027.
## Uses ONLY the public Supabase publishable client key (never a secret/service key!).
## - REST Lobby Directory (`public.mp_lobbies` with strict RLS & hidden `host_token`).
## - Supabase Realtime Phoenix Channels WebSocket (`WebSocketPeer`) for zero-port-forward
##   worldwide room signaling, live rosters, synchronized race start, 18 Hz racer states & combat!

signal public_lobbies_received(lobbies: Array)
signal lobby_created_ok(code: String)
signal cloud_error(msg: String)
signal ws_connected(room_code: String)
signal broadcast_received(event_name: String, payload: Dictionary)

const SUPABASE_URL: String = "https://ouksjumdormoacdpyasm.supabase.co"
const SUPABASE_KEY: String = "sb_publishable_D1SgaJraorHbOhtowd64bQ_HLqlV45s"

var current_room_code: String = ""
var current_host_token: String = ""
var is_room_joined: bool = false

var _ws: WebSocketPeer = null
var _ws_topic: String = ""
var _ws_join_sent: bool = false
var _ws_hb_accum: float = 0.0
var _host_hb_accum: float = 0.0
var _ref_counter: int = 1
var _http_create: HTTPRequest
var _http_list: HTTPRequest
var _http_patch: HTTPRequest
var _http_del: HTTPRequest
var _host_hb_active: bool = false
var _host_hb_count: int = 1
var _host_hb_status: String = "waiting"

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_http_create = _make_http("HttpCreate", _on_create_done)
	_http_list = _make_http("HttpList", _on_list_done)
	_http_patch = _make_http("HttpPatch", _on_patch_done)
	_http_del = _make_http("HttpDelete", _on_del_done)

func _make_http(nm: String, cb: Callable) -> HTTPRequest:
	var h := HTTPRequest.new()
	h.name = nm
	h.timeout = 8.0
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
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var s := ""
	for _i in range(24):
		s += "abcdefghijkmnpqrstuvwxyz0123456789"[rng.randi_range(0, 33)]
	return s

func create_cloud_lobby(code: String, lobby_name: String, host_name: String, map_idx: int, weather_id: String, ai_fill: bool) -> void:
	if not is_configured():
		emit_signal("cloud_error", "Cloud multiplayer is not configured.")
		return
	current_room_code = code.to_upper().strip_edges()
	current_host_token = _generate_host_token()
	_host_hb_active = true
	_host_hb_count = 1
	_host_hb_status = "waiting"
	_host_hb_accum = 0.0
	var payload := {
		"code": current_room_code,
		"lobby_name": lobby_name.left(48),
		"host_name": host_name.left(32),
		"host_token": current_host_token,
		"map_idx": clampi(map_idx, 0, 5),
		"weather_id": weather_id,
		"ai_fill": ai_fill,
		"status": "waiting",
		"player_count": 1,
		"max_players": 6,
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

func fetch_public_lobbies() -> void:
	if not is_configured():
		return
	var q: String = "/rest/v1/mp_lobbies?select=code,lobby_name,host_name,map_idx,weather_id,ai_fill,status,player_count,max_players,updated_at&status=eq.waiting&order=updated_at.desc&limit=12"
	_http_list.request(SUPABASE_URL + q, _base_headers(), HTTPClient.METHOD_GET)

func set_host_lobby_state(player_count: int, status_str: String) -> void:
	_host_hb_count = clampi(player_count, 1, 6)
	_host_hb_status = status_str
	if not _host_hb_active or current_room_code.is_empty() or current_host_token.is_empty():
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
	_ws_topic = "realtime:lobby-" + current_room_code
	var wss_url: String = SUPABASE_URL.replace("https://", "wss://") + "/realtime/v1/websocket?apikey=" + SUPABASE_KEY + "&vsn=1.0.0"
	_ws = WebSocketPeer.new()
	_ws_join_sent = false
	_ws_hb_accum = 0.0
	is_room_joined = false
	var err: Error = _ws.connect_to_url(wss_url)
	if err != OK:
		emit_signal("cloud_error", "WebSocket connect failed (%d)" % int(err))
		_ws = null

func disconnect_realtime_room() -> void:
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

func _process(delta: float) -> void:
	if _host_hb_active:
		_host_hb_accum += delta
		if _host_hb_accum >= 20.0:
			_host_hb_accum = 0.0
			set_host_lobby_state(_host_hb_count, _host_hb_status)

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
		if _ws_hb_accum >= 25.0:
			_ws_hb_accum = 0.0
			var hb := {"topic": "phoenix", "event": "heartbeat", "payload": {}, "ref": str(_ref_counter)}
			_ref_counter += 1
			_ws.send_text(JSON.stringify(hb))

		while _ws.get_available_packet_count() > 0:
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
					emit_signal("ws_connected", current_room_code)
			elif ev == "broadcast":
				var b_pl: Dictionary = d.get("payload", {}) as Dictionary
				var b_ev: String = String(b_pl.get("event", ""))
				var b_data: Variant = b_pl.get("payload", {})
				if b_data is Dictionary:
					emit_signal("broadcast_received", b_ev, b_data as Dictionary)
	elif st == WebSocketPeer.STATE_CLOSED:
		if is_room_joined:
			emit_signal("cloud_error", "Disconnected from Supabase Realtime room.")
		disconnect_realtime_room()

func _on_create_done(result: int, code: int, _hdrs: PackedStringArray, body: PackedByteArray) -> void:
	if result == HTTPRequest.RESULT_SUCCESS and (code == 200 or code == 201 or code == 204):
		emit_signal("lobby_created_ok", current_room_code)
	else:
		emit_signal("cloud_error", "Cloud lobby create HTTP %d (%s)" % [code, body.get_string_from_utf8().left(80)])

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
