class_name DownhillAudioEngine
extends Node

## Downhill Domination (2003)-inspired Sound Engineering & Dynamic Music Engine.
## - Manages dedicated BGM and SFX AudioServer buses with pause ducking (-7 dB).
## - Seamlessly crossfades 3 extreme-sports BGM tracks (Menu Anthem + 2 Race Rock/DnB tracks).
## - Layered continuous physics Foley: dirt/mud/snow tire roll, angry-bee MTB rear freewheel hub,
##   wind rush, brake/handbrake skid tear, and Start/Finish crowd ambient roar.
## - 8-voice round-robin one-shot pool for landings, hops, stunts, combat, crashes, countdown & UI.

const AUDIO_DIR := "res://assets/audio/"

const LOOP_FILES: Dictionary = {
	"bgm_menu": "bgm_menu_anthem.wav",
	"bgm_rock": "bgm_race_adrenaline.wav",
	"bgm_dnb": "bgm_race_summit_dnb.wav",
	"tire_dirt": "sfx_tire_dirt_loop.wav",
	"tire_mud": "sfx_tire_mud_loop.wav",
	"tire_snow": "sfx_tire_snow_loop.wav",
	"hub_click": "sfx_freewheel_hub_loop.wav",
	"wind": "sfx_wind_rush_loop.wav",
	"skid": "sfx_brake_skid_loop.wav",
	"crowd": "sfx_crowd_cheer_loop.wav",
}

const ONESHOT_FILES: Dictionary = {
	"landing": "sfx_landing_thud.wav",
	"susp_hiss": "sfx_susp_hiss.wav",
	"hop": "sfx_hop_pop.wav",
	"stunt_whoosh": "sfx_stunt_whoosh.wav",
	"stunt_land": "sfx_stunt_land_chime.wav",
	"combat_whoosh": "sfx_combat_whoosh.wav",
	"combat_hit": "sfx_combat_hit.wav",
	"crash": "sfx_crash_impact.wav",
	"cd_beep": "sfx_countdown_beep.wav",
	"cd_go": "sfx_countdown_go.wav",
	"checkpoint": "sfx_checkpoint_ding.wav",
	"finish": "sfx_finish_fanfare.wav",
	"ui_hover": "sfx_ui_hover.wav",
	"ui_click": "sfx_ui_click.wav",
	"ui_confirm": "sfx_ui_confirm.wav",
}

var loaded_clip_count: int = 0
var music_volume_01: float = 0.75
var sfx_volume_01: float = 0.90
var _paused_duck: bool = false
var _streams: Dictionary = {}
var _active_bgm_key: String = ""

var _bgm_player: AudioStreamPlayer
var _tire_dirt_p: AudioStreamPlayer
var _tire_mud_p: AudioStreamPlayer
var _tire_snow_p: AudioStreamPlayer
var _hub_click_p: AudioStreamPlayer
var _wind_p: AudioStreamPlayer
var _skid_p: AudioStreamPlayer
var _crowd_p: AudioStreamPlayer
var _pool: Array[AudioStreamPlayer] = []
var _pool_idx: int = 0
var _bgm_bus_idx: int = 0
var _sfx_bus_idx: int = 0
var _cur_bgm_db: float = -40.0
var _target_bgm_db: float = -6.0
var _skid_gain: float = 0.0
var _tire_dirt_gain: float = 0.0
var _tire_mud_gain: float = 0.0
var _tire_snow_gain: float = 0.0
var _hub_gain: float = 0.0
var _wind_gain: float = 0.0
var _crowd_gain: float = 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_buses()
	_preload_all_streams()
	_build_players()
	set_volumes(music_volume_01, sfx_volume_01)

func _ensure_buses() -> void:
	_bgm_bus_idx = AudioServer.get_bus_index("BGM")
	if _bgm_bus_idx < 0:
		AudioServer.add_bus()
		_bgm_bus_idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(_bgm_bus_idx, "BGM")
		AudioServer.set_bus_send(_bgm_bus_idx, "Master")
	_sfx_bus_idx = AudioServer.get_bus_index("SFX")
	if _sfx_bus_idx < 0:
		AudioServer.add_bus()
		_sfx_bus_idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(_sfx_bus_idx, "SFX")
		AudioServer.set_bus_send(_sfx_bus_idx, "Master")

func _load_wav(res_path: String, looping: bool) -> AudioStreamWAV:
	if not ResourceLoader.exists(res_path):
		return null
	var base := load(res_path)
	if not (base is AudioStreamWAV):
		return null
	var wav := (base as AudioStreamWAV).duplicate() as AudioStreamWAV
	if looping:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		var bps: int = 2 if wav.format == AudioStreamWAV.FORMAT_16_BITS else 1
		var ch: int = 2 if wav.stereo else 1
		var frames: int = wav.data.size() / max(1, bps * ch)
		wav.loop_end = max(0, frames - 1)
	else:
		wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return wav

func _preload_all_streams() -> void:
	loaded_clip_count = 0
	for k in LOOP_FILES.keys():
		var w := _load_wav(AUDIO_DIR + String(LOOP_FILES[k]), true)
		if w != null:
			_streams[k] = w
			loaded_clip_count += 1
	for k in ONESHOT_FILES.keys():
		var w := _load_wav(AUDIO_DIR + String(ONESHOT_FILES[k]), false)
		if w != null:
			_streams[k] = w
			loaded_clip_count += 1

func _make_loop_player(key: String, bus_name: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = "Audio_" + key
	p.bus = bus_name
	p.volume_db = -80.0
	p.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(p)
	if _streams.has(key):
		p.stream = _streams[key] as AudioStream
		p.play()
	return p

func _build_players() -> void:
	_bgm_player = AudioStreamPlayer.new()
	_bgm_player.name = "Audio_BGM"
	_bgm_player.bus = "BGM"
	_bgm_player.volume_db = -40.0
	_bgm_player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_bgm_player)

	_tire_dirt_p = _make_loop_player("tire_dirt", "SFX")
	_tire_mud_p = _make_loop_player("tire_mud", "SFX")
	_tire_snow_p = _make_loop_player("tire_snow", "SFX")
	_hub_click_p = _make_loop_player("hub_click", "SFX")
	_wind_p = _make_loop_player("wind", "SFX")
	_skid_p = _make_loop_player("skid", "SFX")
	_crowd_p = _make_loop_player("crowd", "SFX")

	_pool.clear()
	for i in range(8):
		var sp := AudioStreamPlayer.new()
		sp.name = "AudioOneShot_%d" % i
		sp.bus = "SFX"
		sp.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(sp)
		_pool.append(sp)

func set_volumes(music_01: float, sfx_01: float) -> void:
	music_volume_01 = clampf(music_01, 0.0, 1.0)
	sfx_volume_01 = clampf(sfx_01, 0.0, 1.0)
	if _bgm_bus_idx >= 0:
		AudioServer.set_bus_mute(_bgm_bus_idx, music_volume_01 <= 0.001)
		AudioServer.set_bus_volume_db(_bgm_bus_idx, linear_to_db(maxf(0.001, music_volume_01)))
	if _sfx_bus_idx >= 0:
		AudioServer.set_bus_mute(_sfx_bus_idx, sfx_volume_01 <= 0.001)
		AudioServer.set_bus_volume_db(_sfx_bus_idx, linear_to_db(maxf(0.001, sfx_volume_01)))

func set_paused_duck(paused: bool) -> void:
	_paused_duck = paused
	_target_bgm_db = -13.0 if paused else -6.5

func _play_bgm(key: String) -> void:
	if key == _active_bgm_key and _bgm_player.playing:
		return
	if not _streams.has(key):
		return
	_active_bgm_key = key
	_bgm_player.stream = _streams[key] as AudioStream
	_bgm_player.volume_db = -26.0
	_cur_bgm_db = -26.0
	_target_bgm_db = -13.0 if _paused_duck else (-8.5 if key == "bgm_menu" else -6.0)
	_bgm_player.play()

func play_menu_music() -> void:
	_paused_duck = false
	_play_bgm("bgm_menu")

func play_race_music(map_idx: int) -> void:
	_paused_duck = false
	var track_key: String = "bgm_rock" if (posmod(map_idx, 2) == 0) else "bgm_dnb"
	_play_bgm(track_key)

func _lin_to_safe_db(gain_01: float, ceiling_db: float = 0.0) -> float:
	if gain_01 <= 0.004:
		return -80.0
	return clampf(linear_to_db(gain_01) + ceiling_db, -80.0, ceiling_db)

func update_physics_audio(delta: float, bike_phys: DownhillBikePhysics, is_in_menu: bool, is_paused: bool, crowd_prox_01: float) -> void:
	var dt_smooth: float = 1.0 - exp(-10.0 * delta)
	_cur_bgm_db = lerpf(_cur_bgm_db, _target_bgm_db, 1.0 - exp(-4.0 * delta))
	if _bgm_player != null:
		_bgm_player.volume_db = _cur_bgm_db

	if bike_phys == null or is_in_menu or is_paused:
		_tire_dirt_gain = lerpf(_tire_dirt_gain, 0.0, dt_smooth)
		_tire_mud_gain = lerpf(_tire_mud_gain, 0.0, dt_smooth)
		_tire_snow_gain = lerpf(_tire_snow_gain, 0.0, dt_smooth)
		_hub_gain = lerpf(_hub_gain, 0.0, dt_smooth)
		_wind_gain = lerpf(_wind_gain, 0.0, dt_smooth)
		_skid_gain = lerpf(_skid_gain, 0.0, dt_smooth)
		_crowd_gain = lerpf(_crowd_gain, 0.0, dt_smooth)
	else:
		var spd: float = bike_phys.speed_mps
		var spd_01: float = clampf(spd / 25.0, 0.0, 1.2)
		var grounded: bool = (bike_phys.front_grounded or bike_phys.rear_grounded) and (not bike_phys.is_airborne)
		var snow_cov: float = float(bike_phys.current_grip.get("snow_cover", 0.0))
		var wet_cov: float = float(bike_phys.current_grip.get("wetness", 0.0))

		var roll_base: float = clampf(spd / 14.0, 0.0, 1.0) if grounded else 0.0
		var want_snow: float = roll_base * clampf(snow_cov * 1.4, 0.0, 1.0)
		var want_mud: float = roll_base * clampf(wet_cov * 1.25, 0.0, 1.0) * (1.0 - want_snow * 0.8)
		var want_dirt: float = roll_base * clampf(1.0 - want_snow * 0.85 - want_mud * 0.55, 0.0, 1.0)

		_tire_dirt_gain = lerpf(_tire_dirt_gain, want_dirt * 0.55, dt_smooth)
		_tire_mud_gain = lerpf(_tire_mud_gain, want_mud * 0.62, dt_smooth)
		_tire_snow_gain = lerpf(_tire_snow_gain, want_snow * 0.52, dt_smooth)

		# Angry-bee rear hub clicker when coasting fast!
		var coasting: bool = grounded and spd > 3.5 and bike_phys.pedaling_weight < 0.28 and not bike_phys.is_crashed
		_hub_gain = lerpf(_hub_gain, clampf((spd - 3.0) / 18.0, 0.0, 1.0) * 0.36 if coasting else 0.0, dt_smooth)

		# Speed wind rush (+ sprint adrenaline whoosh)
		var w_tgt: float = clampf((spd - 6.0) / 22.0, 0.0, 1.0) * (0.62 if bike_phys.is_sprinting else 0.48)
		_wind_gain = lerpf(_wind_gain, w_tgt, dt_smooth)

		# Skid / Handbrake gravel tear
		var sk_tgt: float = clampf(bike_phys.current_slip_norm * 0.9, 0.0, 1.0) if (grounded and spd > 4.0) else 0.0
		if absf(bike_phys.drift_slip_rad) > deg_to_rad(5.0) and grounded:
			sk_tgt = maxf(sk_tgt, 0.72)
		_skid_gain = lerpf(_skid_gain, sk_tgt * 0.68, dt_smooth)

		# Start / Finish cheering crowd proximity!
		_crowd_gain = lerpf(_crowd_gain, clampf(crowd_prox_01, 0.0, 1.0) * 0.46, dt_smooth)

		_tire_dirt_p.pitch_scale = lerpf(0.75, 1.45, spd_01)
		_tire_mud_p.pitch_scale = lerpf(0.80, 1.32, spd_01)
		_tire_snow_p.pitch_scale = lerpf(0.78, 1.36, spd_01)
		_hub_click_p.pitch_scale = clampf(0.68 + spd * 0.036, 0.68, 1.65)
		_wind_p.pitch_scale = lerpf(0.78, 1.42, spd_01)
		_skid_p.pitch_scale = lerpf(0.88, 1.25, clampf(spd / 22.0, 0.0, 1.0))

	_tire_dirt_p.volume_db = _lin_to_safe_db(_tire_dirt_gain, -4.0)
	_tire_mud_p.volume_db = _lin_to_safe_db(_tire_mud_gain, -3.5)
	_tire_snow_p.volume_db = _lin_to_safe_db(_tire_snow_gain, -4.5)
	_hub_click_p.volume_db = _lin_to_safe_db(_hub_gain, -5.0)
	_wind_p.volume_db = _lin_to_safe_db(_wind_gain, -5.0)
	_skid_p.volume_db = _lin_to_safe_db(_skid_gain, -2.5)
	_crowd_p.volume_db = _lin_to_safe_db(_crowd_gain, -4.0)

func _play_oneshot(key: String, vol_db: float = 0.0, pitch: float = 1.0) -> void:
	if _pool.is_empty() or not _streams.has(key):
		return
	var p: AudioStreamPlayer = _pool[_pool_idx]
	_pool_idx = (_pool_idx + 1) % _pool.size()
	p.stream = _streams[key] as AudioStream
	p.volume_db = vol_db
	p.pitch_scale = pitch
	p.play()

func play_landing(impact_v: float) -> void:
	var g: float = clampf((impact_v - 1.5) / 10.0, 0.2, 1.0)
	_play_oneshot("landing", linear_to_db(g) - 1.0, randf_range(0.90, 1.08))
	if impact_v > 3.2:
		_play_oneshot("susp_hiss", linear_to_db(g) - 7.0, randf_range(0.95, 1.12))

func play_hop() -> void:
	_play_oneshot("hop", -4.5, randf_range(0.95, 1.08))

func play_stunt(is_land: bool) -> void:
	if is_land:
		_play_oneshot("stunt_land", -3.0, randf_range(0.97, 1.06))
	else:
		_play_oneshot("stunt_whoosh", -4.0, randf_range(0.92, 1.10))

func play_combat_whoosh() -> void:
	_play_oneshot("combat_whoosh", -3.5, randf_range(0.92, 1.12))

func play_combat_hit(heavy: bool) -> void:
	_play_oneshot("combat_hit", 0.0 if heavy else -2.5, randf_range(0.84, 0.96) if heavy else randf_range(0.98, 1.12))

func play_crash() -> void:
	_play_oneshot("crash", 0.0, randf_range(0.90, 1.05))

func play_countdown(is_go: bool) -> void:
	_play_oneshot("cd_go" if is_go else "cd_beep", -2.5 if is_go else -4.0, 1.0)

func play_checkpoint() -> void:
	_play_oneshot("checkpoint", -3.0, 1.0)

func play_finish_fanfare() -> void:
	_play_oneshot("finish", -1.5, 1.0)

func play_ui(kind: String) -> void:
	match kind:
		"hover":
			_play_oneshot("ui_hover", -14.0, randf_range(0.96, 1.05))
		"confirm":
			_play_oneshot("ui_confirm", -6.5, 1.0)
		_:
			_play_oneshot("ui_click", -9.0, randf_range(0.96, 1.04))
