class_name DownhillAudioEngine
extends Node

## Downhill Racing 2027 — Sound Engineering, Random Always-On BGM & Voice Dialogue Engine.
## - Dedicated BGM -> Master, SFX -> Master, and VOICE -> SFX buses (pause ducking supported).
## - Gapless dual-deck Fisher-Yates shuffled BGM engine cycling all 4 MP3 tracks continuously
##   across both Main Menu and In-Game, with random mid-session crossfades.
## - Continuous physics & weather Foley: bike riding pedal/chain loop, mid-air chain loop,
##   dirt/mud/snow tire roll, freewheel hub clicker, wind rush, brake skid, crowd ambient roar,
##   pure rain loop, and full rain+thunder storm loop.
## - Dedicated non-overlapping VOICE & ANNOUNCER channels for gender-aware overtake taunts,
##   combat yells (paired with punch/kick SFX), synced 3-2-1-GO countdown, and victory voice.

const AUDIO_DIR := "res://assets/audio/"

const BGM_FILES: Array[String] = [
	"bgm_track_01.mp3",
	"bgm_track_02.mp3",
	"bgm_track_03.mp3",
	"bgm_track_04.mp3",
]

const LOOP_FILES: Dictionary = {
	"tire_dirt": "sfx_tire_dirt_loop.wav",
	"tire_mud": "sfx_tire_mud_loop.wav",
	"tire_snow": "sfx_tire_snow_loop.wav",
	"hub_click": "sfx_freewheel_hub_loop.wav",
	"wind": "sfx_wind_rush_loop.wav",
	"skid": "sfx_brake_skid_loop.wav",
	"crowd": "sfx_crowd_cheer_loop.wav",
	"bike_ride": "sfx_bike_ride_loop.wav",
	"bike_midair": "sfx_bike_midair_loop.wav",
	"rain_only": "sfx_rain_loop.wav",
	"rain_thunder": "sfx_rain_thunder_loop.wav",
}

const ONESHOT_FILES: Dictionary = {
	"landing": "sfx_landing_thud.wav",
	"susp_hiss": "sfx_susp_hiss.wav",
	"hop": "sfx_hop_pop.wav",
	"stunt_whoosh": "sfx_stunt_whoosh.wav",
	"stunt_land": "sfx_stunt_land_chime.wav",
	"combat_whoosh": "sfx_combat_whoosh.wav",
	"combat_hit": "sfx_combat_hit.wav",
	"punch_hit": "sfx_punch_hit.wav",
	"kick_hit": "sfx_kick_hit.wav",
	"bike_collision": "sfx_bike_collision.wav",
	"bike_bump": "sfx_bike_bump.wav",
	"midair_launch": "sfx_bike_midair_launch.wav",
	"thunder_crack": "sfx_thunder_crack.wav",
	"crash": "sfx_crash_impact.wav",
	"cd_beep": "sfx_countdown_beep.wav",
	"cd_go": "sfx_countdown_go.wav",
	"checkpoint": "sfx_checkpoint_ding.wav",
	"finish": "sfx_finish_fanfare.wav",
	"ui_hover": "sfx_ui_hover.wav",
	"ui_click": "sfx_ui_click.wav",
	"ui_confirm": "sfx_ui_confirm.wav",
	"crowd_cheer_burst": "sfx_crowd_cheer_burst.wav",
	"crowd_boo": "sfx_crowd_boo.wav",
	"voice_male_pass": "sfx_voice_male_pass.wav",
	"voice_female_pass": "sfx_voice_female_pass.wav",
	"voice_male_combat": "sfx_voice_male_combat.wav",
	"voice_female_combat": "sfx_voice_female_combat.wav",
	"voice_you_win": "sfx_voice_you_win.wav",
	"voice_cd_3": "sfx_voice_cd_3.wav",
	"voice_cd_2": "sfx_voice_cd_2.wav",
	"voice_cd_1": "sfx_voice_cd_1.wav",
	"voice_cd_go": "sfx_voice_cd_go.wav",
}

const VOICE_KEYS: Array[String] = [
	"voice_male_pass",
	"voice_female_pass",
	"voice_male_combat",
	"voice_female_combat",
	"voice_you_win",
	"voice_cd_3",
	"voice_cd_2",
	"voice_cd_1",
	"voice_cd_go",
]

var loaded_clip_count: int = 0
var bgm_track_count: int = 0
var voice_clip_count: int = 0
var active_bgm_name: String = ""
var music_volume_01: float = 0.75
var sfx_volume_01: float = 0.90

var _paused_duck: bool = false
var _in_menu_bgm: bool = true
var _streams: Dictionary = {}
var _bgm_streams: Array[AudioStream] = []
var _bgm_queue: Array[int] = []
var _last_bgm_idx: int = -1
var _active_bgm_idx: int = -1
var _active_deck: int = 0
var _bgm_xfade_t: float = 1.0 # 1.0 = fade complete
var _bgm_xfade_dur: float = 2.0
var _bgm_random_switch_timer: float = 95.0
var _bgm_started: bool = false
var _rng := RandomNumberGenerator.new()

var _bgm_a: AudioStreamPlayer
var _bgm_b: AudioStreamPlayer
var _tire_dirt_p: AudioStreamPlayer
var _tire_mud_p: AudioStreamPlayer
var _tire_snow_p: AudioStreamPlayer
var _hub_click_p: AudioStreamPlayer
var _wind_p: AudioStreamPlayer
var _skid_p: AudioStreamPlayer
var _crowd_p: AudioStreamPlayer
var _bike_ride_p: AudioStreamPlayer
var _midair_p: AudioStreamPlayer
var _rain_p: AudioStreamPlayer
var _rain_thunder_p: AudioStreamPlayer
var _voice_player: AudioStreamPlayer
var _announcer_player: AudioStreamPlayer
var _pool: Array[AudioStreamPlayer] = []
var _pool_idx: int = 0

var _bgm_bus_idx: int = -1
var _sfx_bus_idx: int = -1
var _voice_bus_idx: int = -1

var _target_bgm_db: float = -4.5
var _cur_bgm_db: float = -10.0
var _deck_a_gain: float = 0.0
var _deck_b_gain: float = 0.0

var _skid_gain: float = 0.0
var _tire_dirt_gain: float = 0.0
var _tire_mud_gain: float = 0.0
var _tire_snow_gain: float = 0.0
var _hub_gain: float = 0.0
var _wind_gain: float = 0.0
var _crowd_gain: float = 0.0
var _bike_ride_gain: float = 0.0
var _midair_gain: float = 0.0
var _rain_gain: float = 0.0
var _rain_thunder_gain: float = 0.0

var _was_airborne: bool = false
var _was_heavy_rain: bool = false

var _combat_voice_cd: float = 0.0
var _overtake_voice_cd: float = 0.0
var _rival_overtake_cd: float = 0.0
var _collision_cd: float = 0.0
var _bump_cd: float = 0.0
var _midair_launch_cd: float = 0.0
var _thunder_cd: float = 0.0
var _crowd_cheer_cd: float = 0.0
var _crowd_boo_cd: float = 0.0
var _voice_active_timer: float = 0.0

static func is_char_female(char_idx: int) -> bool:
	var m: int = posmod(char_idx, 6)
	return m == 0 or m == 3

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	_ensure_buses()
	_preload_all_streams()
	_build_players()
	set_volumes(music_volume_01, sfx_volume_01)
	_bgm_random_switch_timer = _rng.randf_range(70.0, 140.0)

func _ensure_buses() -> void:
	AudioServer.set_bus_mute(0, false)
	AudioServer.set_bus_volume_db(0, 0.0)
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
	_voice_bus_idx = AudioServer.get_bus_index("VOICE")
	if _voice_bus_idx < 0:
		AudioServer.add_bus()
		_voice_bus_idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(_voice_bus_idx, "VOICE")
		AudioServer.set_bus_send(_voice_bus_idx, "SFX")

func _load_audio_stream(res_path: String, looping: bool) -> AudioStream:
	if not ResourceLoader.exists(res_path):
		return null
	var base := load(res_path)
	if base is AudioStreamWAV:
		var wav := (base as AudioStreamWAV).duplicate() as AudioStreamWAV
		if looping:
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			var len_s: float = wav.get_length()
			var frames: int = 0
			if len_s > 0.0 and wav.mix_rate > 0:
				frames = maxi(1, int(round(len_s * float(wav.mix_rate))))
			else:
				var bps: int = 2 if wav.format == AudioStreamWAV.FORMAT_16_BITS else 1
				var ch: int = 2 if wav.stereo else 1
				frames = maxi(1, wav.data.size() / max(1, bps * ch))
			wav.loop_end = max(0, frames - 1)
		else:
			wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
		return wav
	if base is AudioStreamMP3:
		var mp3 := (base as AudioStreamMP3).duplicate() as AudioStreamMP3
		mp3.loop = looping
		return mp3
	return base as AudioStream

func _preload_all_streams() -> void:
	loaded_clip_count = 0
	bgm_track_count = 0
	voice_clip_count = 0
	_bgm_streams.clear()
	_streams.clear()

	for fn in BGM_FILES:
		var s := _load_audio_stream(AUDIO_DIR + fn, false)
		if s != null:
			_bgm_streams.append(s)
			bgm_track_count += 1
			loaded_clip_count += 1

	for k in LOOP_FILES.keys():
		var w := _load_audio_stream(AUDIO_DIR + String(LOOP_FILES[k]), true)
		if w != null:
			_streams[k] = w
			loaded_clip_count += 1

	for k in ONESHOT_FILES.keys():
		var w := _load_audio_stream(AUDIO_DIR + String(ONESHOT_FILES[k]), false)
		if w != null:
			_streams[k] = w
			loaded_clip_count += 1
			if VOICE_KEYS.has(String(k)):
				voice_clip_count += 1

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
	_bgm_a = AudioStreamPlayer.new()
	_bgm_a.name = "Audio_BGM_A"
	_bgm_a.bus = "BGM"
	_bgm_a.volume_db = -80.0
	_bgm_a.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_bgm_a)
	_bgm_a.finished.connect(_on_bgm_deck_finished.bind(0))

	_bgm_b = AudioStreamPlayer.new()
	_bgm_b.name = "Audio_BGM_B"
	_bgm_b.bus = "BGM"
	_bgm_b.volume_db = -80.0
	_bgm_b.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_bgm_b)
	_bgm_b.finished.connect(_on_bgm_deck_finished.bind(1))

	_tire_dirt_p = _make_loop_player("tire_dirt", "SFX")
	_tire_mud_p = _make_loop_player("tire_mud", "SFX")
	_tire_snow_p = _make_loop_player("tire_snow", "SFX")
	_hub_click_p = _make_loop_player("hub_click", "SFX")
	_wind_p = _make_loop_player("wind", "SFX")
	_skid_p = _make_loop_player("skid", "SFX")
	_crowd_p = _make_loop_player("crowd", "SFX")
	_bike_ride_p = _make_loop_player("bike_ride", "SFX")
	_midair_p = _make_loop_player("bike_midair", "SFX")
	_rain_p = _make_loop_player("rain_only", "SFX")
	_rain_thunder_p = _make_loop_player("rain_thunder", "SFX")

	_voice_player = AudioStreamPlayer.new()
	_voice_player.name = "Audio_Voice"
	_voice_player.bus = "VOICE"
	_voice_player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_voice_player)

	_announcer_player = AudioStreamPlayer.new()
	_announcer_player.name = "Audio_Announcer"
	_announcer_player.bus = "VOICE"
	_announcer_player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_announcer_player)

	_pool.clear()
	for i in range(12):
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
	if _voice_bus_idx >= 0:
		AudioServer.set_bus_mute(_voice_bus_idx, sfx_volume_01 <= 0.001)
		AudioServer.set_bus_volume_db(_voice_bus_idx, 0.0)

func set_paused_duck(paused: bool) -> void:
	_paused_duck = paused
	_refresh_bgm_target_db()

func _refresh_bgm_target_db() -> void:
	if _paused_duck:
		_target_bgm_db = -9.0
	elif _in_menu_bgm:
		_target_bgm_db = -4.5
	else:
		_target_bgm_db = -2.5

func _refill_bgm_queue() -> void:
	_bgm_queue.clear()
	var n: int = _bgm_streams.size()
	for i in range(n):
		_bgm_queue.append(i)
	# Fisher-Yates shuffle
	for i in range(n - 1, 0, -1):
		var j: int = _rng.randi_range(0, i)
		var tmp: int = _bgm_queue[i]
		_bgm_queue[i] = _bgm_queue[j]
		_bgm_queue[j] = tmp
	# Avoid repeating the track that just finished
	if n > 1 and _bgm_queue[0] == _last_bgm_idx:
		var swap_i: int = _rng.randi_range(1, n - 1)
		var tmp2: int = _bgm_queue[0]
		_bgm_queue[0] = _bgm_queue[swap_i]
		_bgm_queue[swap_i] = tmp2

func _pop_next_bgm_idx() -> int:
	if _bgm_streams.is_empty():
		return -1
	if _bgm_queue.is_empty():
		_refill_bgm_queue()
	var idx: int = _bgm_queue.pop_front()
	_last_bgm_idx = idx
	return idx

func _get_deck(deck_idx: int) -> AudioStreamPlayer:
	return _bgm_a if deck_idx == 0 else _bgm_b

func _start_random_bgm_track(instant: bool = false) -> void:
	if _bgm_streams.is_empty():
		return
	var next_idx: int = _pop_next_bgm_idx()
	if next_idx < 0:
		return
	var prev_deck: int = _active_deck
	var new_deck: int = 1 - prev_deck if (_bgm_started and not instant) else prev_deck
	var p_new: AudioStreamPlayer = _get_deck(new_deck)
	var p_old: AudioStreamPlayer = _get_deck(prev_deck)

	_active_deck = new_deck
	_active_bgm_idx = next_idx
	active_bgm_name = BGM_FILES[next_idx] if next_idx < BGM_FILES.size() else ""
	_bgm_started = true

	p_new.stream = _bgm_streams[next_idx]
	p_new.play()

	if instant or p_old == p_new or not p_old.playing:
		_bgm_xfade_t = 1.0
		if new_deck == 0:
			_deck_a_gain = 1.0
			_deck_b_gain = 0.0
		else:
			_deck_a_gain = 0.0
			_deck_b_gain = 1.0
		if p_old != p_new and p_old.playing:
			p_old.stop()
	else:
		_bgm_xfade_t = 0.0
		_bgm_xfade_dur = 2.0

	_bgm_random_switch_timer = _rng.randf_range(70.0, 140.0)
	_apply_bgm_deck_volumes()

func _on_bgm_deck_finished(deck_idx: int) -> void:
	if deck_idx == _active_deck and _bgm_started:
		_start_random_bgm_track(false)

func is_bgm_playing() -> bool:
	return (_bgm_a != null and _bgm_a.playing) or (_bgm_b != null and _bgm_b.playing)

func play_menu_music() -> void:
	_paused_duck = false
	_in_menu_bgm = true
	_refresh_bgm_target_db()
	if not is_bgm_playing():
		_start_random_bgm_track(true)

func play_race_music(_map_idx: int = 0) -> void:
	_paused_duck = false
	_in_menu_bgm = false
	_refresh_bgm_target_db()
	if not is_bgm_playing():
		_start_random_bgm_track(true)
	elif _rng.randf() < 0.55:
		_start_random_bgm_track(false)

func _apply_bgm_deck_volumes() -> void:
	if _bgm_a != null:
		_bgm_a.volume_db = _lin_to_safe_db(_deck_a_gain, _cur_bgm_db)
	if _bgm_b != null:
		_bgm_b.volume_db = _lin_to_safe_db(_deck_b_gain, _cur_bgm_db)

func _process(delta: float) -> void:
	_combat_voice_cd = maxf(0.0, _combat_voice_cd - delta)
	_overtake_voice_cd = maxf(0.0, _overtake_voice_cd - delta)
	_rival_overtake_cd = maxf(0.0, _rival_overtake_cd - delta)
	_collision_cd = maxf(0.0, _collision_cd - delta)
	_bump_cd = maxf(0.0, _bump_cd - delta)
	_midair_launch_cd = maxf(0.0, _midair_launch_cd - delta)
	_thunder_cd = maxf(0.0, _thunder_cd - delta)
	_crowd_cheer_cd = maxf(0.0, _crowd_cheer_cd - delta)
	_crowd_boo_cd = maxf(0.0, _crowd_boo_cd - delta)
	_voice_active_timer = maxf(0.0, _voice_active_timer - delta)

	# Keep BGM volume & crossfades silky smooth even when paused or in menu
	_cur_bgm_db = lerpf(_cur_bgm_db, _target_bgm_db, 1.0 - exp(-4.0 * delta))
	if _bgm_xfade_t < 1.0:
		_bgm_xfade_t = minf(1.0, _bgm_xfade_t + delta / maxf(0.1, _bgm_xfade_dur))
		var ang: float = _bgm_xfade_t * PI * 0.5
		var g_in: float = sin(ang)
		var g_out: float = cos(ang)
		if _active_deck == 0:
			_deck_a_gain = g_in
			_deck_b_gain = g_out
		else:
			_deck_a_gain = g_out
			_deck_b_gain = g_in
		if _bgm_xfade_t >= 1.0:
			var inactive: AudioStreamPlayer = _get_deck(1 - _active_deck)
			if inactive != null and inactive.playing:
				inactive.stop()
	_apply_bgm_deck_volumes()

	# Random mid-session track rotation so background music stays fresh and never stops
	if _bgm_started and not _bgm_streams.is_empty():
		if not is_bgm_playing():
			_start_random_bgm_track(true)
		elif not _paused_duck:
			_bgm_random_switch_timer -= delta
			if _bgm_random_switch_timer <= 0.0:
				_start_random_bgm_track(false)

func _lin_to_safe_db(gain_01: float, ceiling_db: float = 0.0) -> float:
	if gain_01 <= 0.004:
		return -80.0
	return clampf(linear_to_db(gain_01) + ceiling_db, -80.0, ceiling_db)

func _apply_loop_level(p: AudioStreamPlayer, gain_01: float, ceiling_db: float) -> void:
	if p == null:
		return
	if gain_01 <= 0.004:
		p.volume_db = -80.0
		if not p.stream_paused:
			p.stream_paused = true
	else:
		if p.stream_paused:
			p.stream_paused = false
		if not p.playing and p.stream != null:
			p.play()
		p.volume_db = _lin_to_safe_db(gain_01, ceiling_db)

func update_physics_audio(
	delta: float,
	bike_phys: DownhillBikePhysics,
	is_in_menu: bool,
	is_paused: bool,
	crowd_prox_01: float,
	weather_rain_01: float = 0.0,
	weather_preset_id: String = "clear"
) -> void:
	var dt_smooth: float = 1.0 - exp(-10.0 * delta)
	var wx_smooth: float = 1.0 - exp(-2.5 * delta)

	# Weather Rain & Thunder ambient beds (attenuated gracefully in menu/pause)
	var wx_atten: float = 0.42 if (is_in_menu or is_paused) else 1.0
	var is_heavy_rain: bool = (weather_preset_id == "heavy_rain") or (weather_rain_01 >= 0.55)
	var is_light_rain: bool = (not is_heavy_rain) and ((weather_preset_id == "wet_mud") or (weather_rain_01 > 0.05))

	var tgt_rain: float = 0.0
	var tgt_thunder: float = 0.0
	if is_heavy_rain:
		tgt_thunder = 0.92 * wx_atten
		tgt_rain = 0.45 * wx_atten
		if not _was_heavy_rain and not is_in_menu and _thunder_cd <= 0.0:
			_play_oneshot("thunder_crack", -4.5, _rng.randf_range(0.92, 1.08))
			_thunder_cd = 6.0
	elif is_light_rain:
		tgt_rain = clampf(maxf(weather_rain_01, 0.55), 0.35, 1.0) * 0.78 * wx_atten
		tgt_thunder = 0.0
	_was_heavy_rain = is_heavy_rain

	_rain_gain = lerpf(_rain_gain, tgt_rain, wx_smooth)
	_rain_thunder_gain = lerpf(_rain_thunder_gain, tgt_thunder, wx_smooth)

	if bike_phys == null or is_in_menu or is_paused:
		_tire_dirt_gain = lerpf(_tire_dirt_gain, 0.0, dt_smooth)
		_tire_mud_gain = lerpf(_tire_mud_gain, 0.0, dt_smooth)
		_tire_snow_gain = lerpf(_tire_snow_gain, 0.0, dt_smooth)
		_hub_gain = lerpf(_hub_gain, 0.0, dt_smooth)
		_wind_gain = lerpf(_wind_gain, 0.0, dt_smooth)
		_skid_gain = lerpf(_skid_gain, 0.0, dt_smooth)
		_crowd_gain = lerpf(_crowd_gain, 0.0, dt_smooth)
		_bike_ride_gain = lerpf(_bike_ride_gain, 0.0, dt_smooth)
		_midair_gain = lerpf(_midair_gain, 0.0, dt_smooth)
		_was_airborne = false
	else:
		var spd: float = bike_phys.speed_mps
		var spd_01: float = clampf(spd / 25.0, 0.0, 1.2)
		var grounded: bool = (bike_phys.front_grounded or bike_phys.rear_grounded) and (not bike_phys.is_airborne)
		var snow_cov: float = float(bike_phys.current_grip.get("snow_cover", 0.0))
		var wet_cov: float = float(bike_phys.current_grip.get("wetness", 0.0))

		# Takeoff trigger for Bike Mid-Air chain/whoosh
		if bike_phys.is_airborne and (not _was_airborne) and spd > 4.0:
			play_midair_launch()
		_was_airborne = bike_phys.is_airborne

		# Real bike riding pedal/drivetrain loop blended with speed & pedaling effort
		var ride_tgt: float = 0.0
		if grounded and spd > 0.6 and not bike_phys.is_crashed:
			var base_roll: float = clampf(spd / 16.0, 0.16, 1.0)
			var ped_boost: float = 0.52 + 0.48 * clampf(bike_phys.pedaling_weight, 0.0, 1.0)
			ride_tgt = clampf(base_roll * ped_boost, 0.0, 1.0)
			if bike_phys.is_sprinting:
				ride_tgt = minf(1.0, ride_tgt * 1.18)
		_bike_ride_gain = lerpf(_bike_ride_gain, ride_tgt * 0.92, dt_smooth)

		# Continuous mid-air chain spin/buzz while airborne
		var air_tgt: float = 0.0
		if bike_phys.is_airborne and not bike_phys.is_crashed:
			air_tgt = clampf(0.45 + spd_01 * 0.48, 0.40, 0.95)
		_midair_gain = lerpf(_midair_gain, air_tgt, dt_smooth)

		var roll_base: float = clampf(spd / 14.0, 0.0, 1.0) if grounded else 0.0
		var want_snow: float = roll_base * clampf(snow_cov * 1.4, 0.0, 1.0)
		var want_mud: float = roll_base * clampf(wet_cov * 1.25, 0.0, 1.0) * (1.0 - want_snow * 0.8)
		var want_dirt: float = roll_base * clampf(1.0 - want_snow * 0.85 - want_mud * 0.55, 0.0, 1.0)

		_tire_dirt_gain = lerpf(_tire_dirt_gain, want_dirt * 0.38, dt_smooth)
		_tire_mud_gain = lerpf(_tire_mud_gain, want_mud * 0.48, dt_smooth)
		_tire_snow_gain = lerpf(_tire_snow_gain, want_snow * 0.42, dt_smooth)

		# Angry-bee rear hub clicker when coasting fast!
		var coasting: bool = grounded and spd > 3.5 and bike_phys.pedaling_weight < 0.28 and not bike_phys.is_crashed
		_hub_gain = lerpf(_hub_gain, clampf((spd - 3.0) / 18.0, 0.0, 1.0) * 0.30 if coasting else 0.0, dt_smooth)

		# Speed wind rush (+ sprint adrenaline whoosh)
		var w_tgt: float = clampf((spd - 6.0) / 22.0, 0.0, 1.0) * (0.58 if bike_phys.is_sprinting else 0.44)
		_wind_gain = lerpf(_wind_gain, w_tgt, dt_smooth)

		# Skid / Handbrake gravel tear
		var sk_tgt: float = clampf(bike_phys.current_slip_norm * 0.9, 0.0, 1.0) if (grounded and spd > 4.0) else 0.0
		if absf(bike_phys.drift_slip_rad) > deg_to_rad(5.0) and grounded:
			sk_tgt = maxf(sk_tgt, 0.72)
		_skid_gain = lerpf(_skid_gain, sk_tgt * 0.65, dt_smooth)

		# Start / Checkpoint / Finish chanting crowd proximity!
		_crowd_gain = lerpf(_crowd_gain, clampf(crowd_prox_01, 0.0, 1.0) * 0.56, dt_smooth)

		_bike_ride_p.pitch_scale = clampf(lerpf(0.78, 1.38, spd_01) + (0.08 if bike_phys.is_sprinting else 0.0), 0.72, 1.50)
		_midair_p.pitch_scale = clampf(0.95 + spd_01 * 0.20, 0.90, 1.25)
		_tire_dirt_p.pitch_scale = lerpf(0.75, 1.45, spd_01)
		_tire_mud_p.pitch_scale = lerpf(0.80, 1.32, spd_01)
		_tire_snow_p.pitch_scale = lerpf(0.78, 1.36, spd_01)
		_hub_click_p.pitch_scale = clampf(0.68 + spd * 0.036, 0.68, 1.65)
		_wind_p.pitch_scale = lerpf(0.78, 1.42, spd_01)
		_skid_p.pitch_scale = lerpf(0.88, 1.25, clampf(spd / 22.0, 0.0, 1.0))

	_apply_loop_level(_bike_ride_p, _bike_ride_gain, -3.5)
	_apply_loop_level(_midair_p, _midair_gain, -4.0)
	_apply_loop_level(_rain_p, _rain_gain, -6.0)
	_apply_loop_level(_rain_thunder_p, _rain_thunder_gain, -3.5)
	_apply_loop_level(_tire_dirt_p, _tire_dirt_gain, -5.0)
	_apply_loop_level(_tire_mud_p, _tire_mud_gain, -4.0)
	_apply_loop_level(_tire_snow_p, _tire_snow_gain, -4.5)
	_apply_loop_level(_hub_click_p, _hub_gain, -5.5)
	_apply_loop_level(_wind_p, _wind_gain, -5.5)
	_apply_loop_level(_skid_p, _skid_gain, -2.5)
	_apply_loop_level(_crowd_p, _crowd_gain, -3.5)

func _play_oneshot(key: String, vol_db: float = 0.0, pitch: float = 1.0) -> void:
	if _pool.is_empty() or not _streams.has(key):
		return
	var p: AudioStreamPlayer = _pool[_pool_idx]
	_pool_idx = (_pool_idx + 1) % _pool.size()
	p.stream = _streams[key] as AudioStream
	p.volume_db = vol_db
	p.pitch_scale = pitch
	p.play()

func _play_voice(key: String, vol_db: float = -0.5, pitch: float = 1.0, is_announcer: bool = false) -> void:
	var target: AudioStreamPlayer = _announcer_player if is_announcer else _voice_player
	if target == null or not _streams.has(key):
		return
	target.stream = _streams[key] as AudioStream
	target.volume_db = vol_db
	target.pitch_scale = pitch
	target.play()
	if not is_announcer:
		_voice_active_timer = 1.4

func play_punch(did_hit: bool, is_female: bool, is_rival: bool = false) -> void:
	if did_hit:
		_play_oneshot("punch_hit", -1.5 if is_rival else 0.0, _rng.randf_range(0.93, 1.07))
	else:
		_play_oneshot("combat_whoosh", -3.5, _rng.randf_range(0.94, 1.12))
		_play_oneshot("punch_hit", -6.5, _rng.randf_range(1.04, 1.16))
	if _combat_voice_cd <= 0.0:
		var v_key: String = "voice_female_combat" if is_female else "voice_male_combat"
		_play_voice(v_key, -2.5 if is_rival else -0.5, _rng.randf_range(0.96, 1.05), false)
		_combat_voice_cd = 1.65

func play_kick(did_hit: bool, is_female: bool, is_rival: bool = false) -> void:
	if did_hit:
		_play_oneshot("kick_hit", -1.0 if is_rival else 0.5, _rng.randf_range(0.92, 1.06))
	else:
		_play_oneshot("combat_whoosh", -3.5, _rng.randf_range(0.88, 1.05))
		_play_oneshot("kick_hit", -6.0, _rng.randf_range(1.02, 1.14))
	if _combat_voice_cd <= 0.0:
		var v_key: String = "voice_female_combat" if is_female else "voice_male_combat"
		_play_voice(v_key, -2.5 if is_rival else -0.5, _rng.randf_range(0.95, 1.04), false)
		_combat_voice_cd = 1.65

func play_bike_collision(impact_v: float, is_soft: bool = false) -> void:
	if _collision_cd > 0.0:
		return
	_collision_cd = 0.16
	var norm_v: float = clampf((impact_v - 1.2) / 11.0, 0.22, 1.0)
	var vol_db: float = clampf(linear_to_db(norm_v), -10.0, 0.5)
	if is_soft or impact_v < 4.5:
		_play_oneshot("bike_bump", vol_db - 1.5, _rng.randf_range(0.92, 1.10))
	else:
		_play_oneshot("bike_collision", vol_db, _rng.randf_range(0.90, 1.08))

func play_bike_bump(intensity: float) -> void:
	if _bump_cd > 0.0:
		return
	_bump_cd = 0.20
	var g: float = clampf(intensity, 0.25, 1.0)
	var vol_db: float = clampf(linear_to_db(g) - 1.5, -9.5, 0.0)
	var key: String = "bike_collision" if intensity > 0.72 else "bike_bump"
	_play_oneshot(key, vol_db, _rng.randf_range(0.92, 1.10))

func play_midair_launch() -> void:
	if _midair_launch_cd > 0.0:
		return
	_midair_launch_cd = 0.45
	_play_oneshot("midair_launch", -2.5, _rng.randf_range(0.94, 1.08))

func play_overtake_voice(is_female: bool, is_rival: bool = false) -> void:
	if _voice_active_timer > 0.15:
		return
	if is_rival:
		if _rival_overtake_cd > 0.0:
			return
		_rival_overtake_cd = 6.5
	else:
		if _overtake_voice_cd > 0.0:
			return
		_overtake_voice_cd = 4.5
	var v_key: String = "voice_female_pass" if is_female else "voice_male_pass"
	_play_voice(v_key, -4.0 if is_rival else -0.5, _rng.randf_range(0.97, 1.04), false)

func play_countdown_step(step_label: String) -> void:
	match step_label:
		"3":
			_play_oneshot("cd_beep", -9.0, 0.96)
			_play_voice("voice_cd_3", -0.5, 1.0, true)
		"2":
			_play_oneshot("cd_beep", -9.0, 1.00)
			_play_voice("voice_cd_2", -0.5, 1.0, true)
		"1":
			_play_oneshot("cd_beep", -8.5, 1.06)
			_play_voice("voice_cd_1", -0.5, 1.0, true)
		"GO!":
			_play_oneshot("cd_go", -7.0, 1.0)
			_play_voice("voice_cd_go", -0.2, 1.0, true)
		_:
			_play_oneshot("cd_beep", -5.0, 1.0)

func play_victory_voice(player_won: bool) -> void:
	_play_oneshot("finish", -2.0, 1.0)
	if player_won:
		_play_voice("voice_you_win", -0.5, 1.0, true)

func play_landing(impact_v: float) -> void:
	var g: float = clampf((impact_v - 1.5) / 10.0, 0.2, 1.0)
	_play_oneshot("landing", linear_to_db(g) - 1.0, _rng.randf_range(0.90, 1.08))
	if impact_v > 3.2:
		_play_oneshot("susp_hiss", linear_to_db(g) - 7.0, _rng.randf_range(0.95, 1.12))

func play_hop() -> void:
	_play_oneshot("hop", -4.5, _rng.randf_range(0.95, 1.08))

func play_stunt(is_land: bool) -> void:
	if is_land:
		_play_oneshot("stunt_land", -3.0, _rng.randf_range(0.97, 1.06))
	else:
		_play_oneshot("stunt_whoosh", -4.0, _rng.randf_range(0.92, 1.10))

func play_combat_whoosh() -> void:
	_play_oneshot("combat_whoosh", -3.5, _rng.randf_range(0.92, 1.12))

func play_combat_hit(heavy: bool) -> void:
	var key: String = "kick_hit" if heavy else "punch_hit"
	if not _streams.has(key):
		key = "combat_hit"
	_play_oneshot(key, 0.0 if heavy else -2.0, _rng.randf_range(0.90, 1.04) if heavy else _rng.randf_range(0.96, 1.10))

func play_crash() -> void:
	_play_oneshot("crash", 0.0, _rng.randf_range(0.90, 1.05))

func play_countdown(is_go: bool) -> void:
	play_countdown_step("GO!" if is_go else "3")

func play_checkpoint() -> void:
	_play_oneshot("checkpoint", -3.0, 1.0)
	play_crowd_cheer(0.75)

func play_crowd_cheer(intensity: float = 1.0) -> void:
	if _crowd_cheer_cd > 0.0:
		return
	_crowd_cheer_cd = 1.4
	var g: float = clampf(intensity, 0.35, 1.0)
	_play_oneshot("crowd_cheer_burst", linear_to_db(g) - 1.5, _rng.randf_range(0.95, 1.06))

func play_crowd_boo(intensity: float = 1.0) -> void:
	if _crowd_boo_cd > 0.0:
		return
	_crowd_boo_cd = 1.6
	var g: float = clampf(intensity, 0.35, 1.0)
	_play_oneshot("crowd_boo", linear_to_db(g) - 1.0, _rng.randf_range(0.94, 1.04))

func play_finish_fanfare() -> void:
	play_victory_voice(false)

func play_ui(kind: String) -> void:
	match kind:
		"hover":
			_play_oneshot("ui_hover", -14.0, _rng.randf_range(0.96, 1.05))
		"confirm":
			_play_oneshot("ui_confirm", -6.5, 1.0)
		_:
			_play_oneshot("ui_click", -9.0, _rng.randf_range(0.96, 1.04))
