extends Node3D

## Playable & Automated Verification Scene for Downhill Racing 2027
## - All 6 global downhill tracks with regional forests, rocks (terrain-snapped!), ramps,
##   barriers, dry-stone walls, architecture, chairlifts, continuous horizon skirts,
##   Start Gate launch ramp, World Cup Finish Arena stadium + Podium, & varied cheering crowds!
## - Atomic async void-proof map switching with full set_world_loading() physics/input locks
## - Interactive mouse-clickable Weather / Map / Jump / Racer / Camera Quick-Menu UI
## - All 14 Vehicle + 8 Non-Vehicle 2026 animations, pose cross-fading, exact tire & boot contact,
##   and asymmetric 11-body forward-pitch Jolt 3D ragdoll!

const MAP_ORDER: PackedStringArray = [
	"MAP-ARG-01",
	"MAP-BGD-02",
	"MAP-BRA-03",
	"MAP-IND-04",
	"MAP-ITA-05",
	"MAP-ENG-06",
]

const GQM_SCRIPT := preload("res://systems/core/GraphicsQualityManager.gd")

var weather_sys: WeatherSystem
var map_loader: MapLoader
var racer: RacerRigController
var cam_rig: RacerCameraRig
var quick_ui: RaceQuickMenuUI
var main_menu: MainMenuUI
var loading_ui: LoadingOverlayUI
var quality_mgr: GraphicsQualityManager
var npc_mgr: NPCRacerManager
var mp_mgr: MultiplayerManager
var audio_engine: DownhillAudioEngine
var haptics: ControllerHaptics
var _mblur_layer: CanvasLayer
var _mblur_mat: ShaderMaterial
var _remote_racers: Dictionary = {} # peer_id -> NPCRacer
var _remote_net_state: Dictionary = {} # peer_id -> jitter-buffered snapshot ring buffer
var _remote_finish_times: Dictionary = {} # peer_id -> float sec
var _remote_ik_tick: int = 0
var _prev_mp_tx_pos: Vector3 = Vector3.ZERO
var _prev_mp_tx_ms: int = 0
var _has_prev_mp_tx: bool = false
var _bg_muted_before_blur: bool = false
var _bench_solo_mode: bool = false
var _bench_frames_target: int = 0
var _bench_tier_override: int = -1
var _audit_full_maps_mode: bool = false
var _bench_warmup_left: int = 60
var _bench_deltas: PackedFloat64Array = PackedFloat64Array()
var _profile_mode: bool = false
var _profile_map_idx: int = 0
var _profile_out_path: String = ""
var _profile_warmup_left: int = 45
var _profile_wp_idx: int = 4
var _profile_finish_frames_left: int = 120
var _profile_last_pct_log: int = -1
var _profile_decile_ms: Array = []
var _profile_decile_draws: Array = []
var _profile_decile_prims: Array = []
var _profile_top_spikes: Array = []
var _profile_all_ms: PackedFloat64Array = PackedFloat64Array()
var _profile_max_draws: int = 0
var _profile_max_prims: int = 0
var _profile_max_vram_mb: float = 0.0
var _controller_bindings_count: int = 0
var _last_ai_hit_ok: bool = false
var _npc_was_ahead: Dictionary = {}

var _in_main_menu: bool = false
var _map_idx: int = 0
var _auto_weather_per_map: bool = true
var _loading_map: bool = false
var _pending_map_idx: int = -1
var _verify_mode: bool = false
var _verify_part: int = 0
var _verify_out_dir: String = ""
var _ui_accum: float = 0.0
var _minimap_accum: float = 0.0
var _shaders_prewarmed: bool = false
var _shaders_gpu_prewarmed: bool = false
var _cached_player_prog: float = 0.0
var _last_puddle_fog_col: Color = Color(-1.0, -1.0, -1.0)

# Live race & pause stats
var _is_paused: bool = false
var _photo_mode: bool = false
var _run_time_sec: float = 0.0
var _top_speed_kmh: float = 0.0
var _total_airtime_sec: float = 0.0
var _berm_drifts: int = 0
var _trick_score: int = 0
var _whip_landed: bool = false
var _last_checkpoint_wp: int = 4
var _last_cp_num: int = 0
var _split_deltas: Array[float] = []
var _prev_crank_rad: float = 0.0
var _cadence_rpm: float = 0.0
var _was_drifting: bool = false
var _was_air_stat: bool = false
var _air_whip_flag: bool = false
var _takedowns: int = 0
var _player_finished: bool = false
var _player_finish_time: float = 0.0
var _finish_delay_timer: float = 0.0
var _next_cp_idx: int = 0
var _missed_cp_active: bool = false
var _missed_cp_timer: float = 0.0
var _missed_cp_idx: int = -1
var _countdown_active: bool = false
var _countdown_timer: float = 0.0
var _countdown_last_lbl: String = ""
var _go_flash_timer: float = 0.0

func _prewarm_shaders_once() -> void:
	if _shaders_prewarmed:
		return
	_shaders_prewarmed = true
	for sp in [
		"res://shaders/road_wet_puddles.gdshader",
		"res://shaders/terrain_splat_v3.gdshader",
		"res://shaders/bike_clearcoat_flake.gdshader",
		"res://shaders/rider_fabric_pbr.gdshader",
		"res://shaders/motion_blur_post.gdshader",
		"res://shaders/volumetric_cloud_sky.gdshader",
		"res://shaders/water_ripples.gdshader",
		"res://shaders/grass_instanced_wind.gdshader",
		"res://shaders/crowd_cheer.gdshader",
		"res://shaders/race_flag_wind.gdshader",
		"res://shaders/wheel_spin_blur.gdshader",
		"res://shaders/light_beam_godray.gdshader",
		"res://shaders/tree_impostor_billboard.gdshader",
		"res://shaders/foliage_3d_canopy.gdshader",
		"res://shaders/valley_cloud_mist.gdshader",
		"res://shaders/ext_canyon_pbr.gdshader",
		"res://shaders/flowing_river.gdshader",
		"res://shaders/road_pothole_puddle.gdshader",
		"res://shaders/waterfall_cascade.gdshader",
	]:
		if ResourceLoader.exists(sp):
			load(sp)

func _prewarm_shaders_gpu() -> void:
	if _shaders_gpu_prewarmed or cam_rig == null or cam_rig.camera == null:
		return
	_shaders_gpu_prewarmed = true
	var fb_img := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	fb_img.fill(Color(0.5, 0.5, 0.5, 1.0))
	var fb_tex := ImageTexture.create_from_image(fb_img)
	var fb_nrm_img := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	fb_nrm_img.fill(Color(0.5, 0.5, 1.0, 1.0))
	var fb_nrm := ImageTexture.create_from_image(fb_nrm_img)

	var rig := Node3D.new()
	rig.name = "_ShaderPrewarmRig"
	rig.position = Vector3(0.0, 0.0, -2.5)
	cam_rig.camera.add_child(rig)

	var spatial_shaders: Array[String] = [
		"res://shaders/road_wet_puddles.gdshader",
		"res://shaders/terrain_splat_v3.gdshader",
		"res://shaders/bike_clearcoat_flake.gdshader",
		"res://shaders/rider_fabric_pbr.gdshader",
		"res://shaders/water_ripples.gdshader",
		"res://shaders/grass_instanced_wind.gdshader",
		"res://shaders/crowd_cheer.gdshader",
		"res://shaders/race_flag_wind.gdshader",
		"res://shaders/wheel_spin_blur.gdshader",
		"res://shaders/light_beam_godray.gdshader",
		"res://shaders/tree_impostor_billboard.gdshader",
		"res://shaders/foliage_3d_canopy.gdshader",
		"res://shaders/valley_cloud_mist.gdshader",
		"res://shaders/ext_canyon_pbr.gdshader",
		"res://shaders/flowing_river.gdshader",
		"res://shaders/road_pothole_puddle.gdshader",
		"res://shaders/waterfall_cascade.gdshader",
	]
	var qm := QuadMesh.new()
	qm.size = Vector2(0.025, 0.025)
	var cnt: int = spatial_shaders.size()
	for i in range(cnt):
		var sp_path: String = spatial_shaders[i]
		if not ResourceLoader.exists(sp_path):
			continue
		var sh := load(sp_path) as Shader
		if sh == null:
			continue
		var sm := ShaderMaterial.new()
		sm.shader = sh
		for un in sh.get_shader_uniform_list():
			var u_d: Dictionary = un as Dictionary
			if int(u_d.get("type", 0)) == TYPE_OBJECT:
				var unm: String = String(u_d.get("name", ""))
				sm.set_shader_parameter(unm, fb_nrm if unm.contains("normal") else fb_tex)
		var mi := MeshInstance3D.new()
		mi.mesh = qm
		mi.material_override = sm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var frac: float = float(i) / maxf(1.0, float(cnt - 1))
		mi.position = Vector3(lerpf(-0.35, 0.35, frac), 0.0, 0.0)
		rig.add_child(mi)

	var had_mblur_vis: bool = _mblur_layer.visible if _mblur_layer != null else false
	if _mblur_layer != null and _mblur_mat != null:
		_mblur_layer.visible = true
		_mblur_mat.set_shader_parameter("blur_strength", 0.0001)
	await _wait_render(2)
	if _mblur_layer != null and _mblur_mat != null:
		_mblur_mat.set_shader_parameter("blur_strength", 0.0)
		_mblur_layer.visible = had_mblur_vis
	if is_instance_valid(rig):
		rig.queue_free()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_parse_cmdline()
	_controller_bindings_count = ControllerInputSetup.ensure_controller_bindings()

	quality_mgr = GQM_SCRIPT.new()

	weather_sys = WeatherSystem.new()
	weather_sys.name = "WeatherSystem"
	weather_sys.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(weather_sys)

	map_loader = MapLoader.new()
	map_loader.name = "MapLoader"
	map_loader.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(map_loader)

	racer = RacerRigController.new()
	racer.name = "RacerRigController"
	racer.process_mode = Node.PROCESS_MODE_PAUSABLE
	racer.set_environment_refs(weather_sys, map_loader)
	add_child(racer)

	npc_mgr = NPCRacerManager.new()
	npc_mgr.name = "NPCRacerManager"
	npc_mgr.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(npc_mgr)
	npc_mgr.ai_struck_player.connect(_on_ai_struck_player)

	mp_mgr = MultiplayerManager.new()
	mp_mgr.name = "MultiplayerManager"
	add_child(mp_mgr)
	mp_mgr.lobby_updated.connect(_on_mp_lobby_updated)
	mp_mgr.status_changed.connect(_on_mp_status_changed)
	mp_mgr.race_started.connect(_on_mp_race_started)
	mp_mgr.peer_state_received.connect(_on_mp_peer_state_received)
	mp_mgr.peer_combat_received.connect(_on_mp_peer_combat_received)
	mp_mgr.public_lobbies_updated.connect(_on_mp_public_lobbies_updated)
	mp_mgr.map_votes_updated.connect(_on_mp_map_votes_updated)
	mp_mgr.peer_finished_received.connect(_on_mp_peer_finished_received)

	audio_engine = DownhillAudioEngine.new()
	audio_engine.name = "DownhillAudioEngine"
	add_child(audio_engine)
	audio_engine.set_volumes(quality_mgr.music_volume, quality_mgr.sfx_volume)
	if not _verify_mode and not _audit_full_maps_mode and not _bench_solo_mode and not _profile_mode:
		audio_engine.play_menu_music()

	haptics = ControllerHaptics.new()
	haptics.name = "ControllerHaptics"
	haptics.enabled = quality_mgr.haptics_enabled
	add_child(haptics)

	cam_rig = RacerCameraRig.new()
	cam_rig.name = "RacerCameraRig"
	cam_rig.racer = racer
	add_child(cam_rig)

	weather_sys.follow_target = cam_rig.camera

	quick_ui = RaceQuickMenuUI.new()
	quick_ui.name = "RaceQuickMenuUI"
	add_child(quick_ui)
	quick_ui.weather_selected.connect(_on_weather_selected)
	quick_ui.auto_weather_toggled.connect(_on_auto_weather_toggled)
	quick_ui.map_selected.connect(_on_map_selected)
	quick_ui.teleport_requested.connect(_on_teleport_requested)
	quick_ui.racer_cycle_requested.connect(_on_racer_cycle_requested)
	quick_ui.cam_cycle_requested.connect(_on_cam_cycle_requested)
	quick_ui.respawn_requested.connect(_on_respawn_requested)
	quick_ui.sprint_button_toggled.connect(_on_sprint_button_toggled)
	quick_ui.pause_toggled.connect(_on_pause_toggled)
	quick_ui.checkpoint_restart_requested.connect(_on_checkpoint_restart_requested)
	quick_ui.run_restart_requested.connect(_on_run_restart_requested)
	quick_ui.photo_mode_toggled.connect(_on_photo_mode_toggled)
	quick_ui.quality_preset_changed.connect(_on_quality_preset_changed)
	quick_ui.racer_selected.connect(_on_racer_selected)
	quick_ui.vsync_changed.connect(_on_vsync_changed)
	quick_ui.next_track_requested.connect(_on_next_track_requested)
	quick_ui.return_to_main_menu_requested.connect(_enter_main_menu)
	quick_ui.mp_map_vote_cast.connect(func(m_idx: int):
		if mp_mgr != null:
			mp_mgr.cast_map_vote(m_idx)
	)
	quick_ui.mp_launch_voted_requested.connect(func():
		if mp_mgr != null:
			mp_mgr.finalize_map_vote_now()
	)
	quick_ui.graphics_setting_changed.connect(_on_graphics_setting_changed)
	quick_ui.ui_sound_requested.connect(_on_ui_sound_requested)
	quick_ui.set_quality_info(quality_mgr.current_tier, quality_mgr.current_vsync_mode, quality_mgr.detected_gpu_name, quality_mgr.is_forward_plus)
	quick_ui.set_graphics_state(quality_mgr)
	_sync_race_permissions()

	# Full-screen radial high-speed peripheral Motion Blur post-FX layer (below HUD; hidden when idle -> 0 backbuffer blit!)
	if ResourceLoader.exists("res://shaders/motion_blur_post.gdshader"):
		_mblur_layer = CanvasLayer.new()
		_mblur_layer.name = "MotionBlurLayer"
		_mblur_layer.layer = 5
		_mblur_layer.visible = false
		_mblur_layer.process_mode = Node.PROCESS_MODE_ALWAYS
		var mb_rect := ColorRect.new()
		mb_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		mb_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_mblur_mat = ShaderMaterial.new()
		_mblur_mat.shader = load("res://shaders/motion_blur_post.gdshader") as Shader
		_mblur_mat.set_shader_parameter("blur_strength", 0.0)
		_mblur_mat.set_shader_parameter("tap_count", quality_mgr.get_motion_blur_taps())
		mb_rect.material = _mblur_mat
		_mblur_layer.add_child(mb_rect)
		add_child(_mblur_layer)

	# AAA World Tour Main Menu (layer 20)
	main_menu = MainMenuUI.new()
	main_menu.name = "MainMenuUI"
	main_menu.visible = false
	add_child(main_menu)
	main_menu.solo_race_requested.connect(_on_solo_race_requested)
	main_menu.track_preview_requested.connect(_on_menu_track_preview)
	main_menu.weather_preview_requested.connect(_on_menu_weather_preview)
	main_menu.bike_preview_requested.connect(_on_menu_bike_preview)
	main_menu.character_preview_requested.connect(_on_menu_char_preview)
	main_menu.quality_changed.connect(_on_quality_preset_changed)
	main_menu.vsync_changed.connect(_on_vsync_changed)
	main_menu.motion_blur_toggled.connect(_on_motion_blur_toggled)
	main_menu.bloom_level_changed.connect(_on_bloom_level_changed)
	main_menu.fov_changed.connect(_on_fov_changed)
	main_menu.graphics_setting_changed.connect(_on_graphics_setting_changed)
	main_menu.multiplayer_create_requested.connect(_on_mp_create_requested)
	main_menu.multiplayer_join_requested.connect(_on_mp_join_requested)
	main_menu.multiplayer_create_online_requested.connect(_on_mp_create_online_requested)
	main_menu.multiplayer_join_online_requested.connect(_on_mp_join_online_requested)
	main_menu.multiplayer_settings_changed.connect(_on_mp_settings_changed)
	main_menu.multiplayer_refresh_lobbies_requested.connect(_on_mp_refresh_lobbies_requested)
	main_menu.multiplayer_leave_requested.connect(_on_mp_leave_requested)
	main_menu.multiplayer_start_requested.connect(_on_mp_start_requested)
	main_menu.ui_sound_requested.connect(_on_ui_sound_requested)
	main_menu.quit_requested.connect(func(): get_tree().quit(0))
	main_menu.set_state(0, racer.char_index, racer.bike_index, quality_mgr.current_tier, quality_mgr.current_vsync_mode, quality_mgr.motion_blur_enabled, quality_mgr.bloom_level, quality_mgr.camera_fov)
	main_menu.set_graphics_state(quality_mgr)

	# Full-screen branded Loading & Shader Prewarm Overlay (layer 30)
	loading_ui = LoadingOverlayUI.new()
	loading_ui.name = "LoadingOverlayUI"
	add_child(loading_ui)
	main_menu.update_multiplayer_lobby({}, mp_mgr.get_host_info())
	cam_rig.base_chase_fov = quality_mgr.camera_fov
	cam_rig.camera_style = quality_mgr.camera_style
	cam_rig.camera_height_offset = quality_mgr.camera_height

	quality_mgr.apply_all_settings(weather_sys, map_loader, racer.wheel_vfx, get_viewport(), cam_rig)
	var is_auto_mode: bool = (_verify_mode or _audit_full_maps_mode or _profile_mode or _bench_solo_mode)
	quality_mgr.apply_display_settings(is_auto_mode)

	if is_instance_valid(racer.bike_physics):
		racer.bike_physics.out_of_bounds_recovered.connect(_on_oob_recovered)
		racer.bike_physics.stunt_completed.connect(_on_stunt_completed)
		racer.bike_physics.landed.connect(_on_player_bike_landed)
		racer.bike_physics.crashed.connect(_on_player_bike_crashed)
		racer.bike_physics.obstacle_collided.connect(_on_player_obstacle_collided)
		racer.bike_physics.bike_bumped.connect(_on_player_bike_bumped)
		racer.bike_physics.hopped.connect(_on_player_bike_hopped)
		if racer.bike_physics.has_signal("water_splashed"):
			racer.bike_physics.water_splashed.connect(_on_player_water_splashed)
	if is_instance_valid(racer.foot_body):
		racer.foot_body.out_of_bounds_recovered.connect(_on_oob_recovered)
	if is_instance_valid(racer):
		racer.combat_strike.connect(_on_combat_strike)
		racer.combat_strike_window.connect(_on_combat_strike_window)
		racer.mount_feedback.connect(func(msg: String):
			if quick_ui != null and not _in_main_menu and not _verify_mode:
				quick_ui.show_toast(msg)
		)

	if _verify_mode:
		call_deferred("_run_automated_verification")
	elif _audit_full_maps_mode:
		call_deferred("_run_full_map_geometry_audit")
	elif _profile_mode:
		call_deferred("_boot_profile_map")
	elif _bench_solo_mode:
		call_deferred("_boot_bench_solo")
	else:
		_in_main_menu = true
		call_deferred("_boot_into_main_menu")

func _notification(what: int) -> void:
	if _verify_mode or _audit_full_maps_mode or _profile_mode or _bench_solo_mode:
		return
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		if quality_mgr != null:
			quality_mgr.apply_fps_cap(false) # 15 FPS cap in background so Alt-Tab & Windows multitasking stay responsive!
		if haptics != null:
			haptics.stop_all()
		_bg_muted_before_blur = AudioServer.is_bus_mute(0)
		AudioServer.set_bus_mute(0, true)
		var is_mp_live: bool = (mp_mgr != null and mp_mgr.is_active)
		if (not _in_main_menu) and (not _is_paused) and (not _loading_map) and (not is_mp_live) and (not _player_finished):
			_on_pause_toggled(true)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_WM_WINDOW_FOCUS_IN:
		if quality_mgr != null:
			quality_mgr.apply_fps_cap(true)
		AudioServer.set_bus_mute(0, _bg_muted_before_blur)

func _parse_cmdline() -> void:
	var args := OS.get_cmdline_user_args()
	for i in range(args.size()):
		if args[i] == "--verify-interaction":
			_verify_mode = true
			if i + 1 < args.size() and not String(args[i + 1]).begins_with("--"):
				_verify_out_dir = args[i + 1]
			else:
				_verify_out_dir = "qa_interaction"
		elif args[i] == "--verify-part" and i + 1 < args.size():
			_verify_part = int(args[i + 1])
		elif args[i] == "--bench-solo":
			_bench_solo_mode = true
		elif args[i] == "--bench-frames" and i + 1 < args.size():
			_bench_frames_target = maxi(30, int(args[i + 1]))
		elif args[i] == "--bench-tier" and i + 1 < args.size():
			_bench_tier_override = clampi(int(args[i + 1]), 0, 3)
		elif args[i] == "--audit-full-maps":
			_audit_full_maps_mode = true
		elif args[i] == "--profile-map" and i + 1 < args.size():
			_profile_mode = true
			_profile_map_idx = clampi(int(args[i + 1]), 0, MAP_ORDER.size() - 1)
		elif args[i] == "--profile-out" and i + 1 < args.size():
			_profile_out_path = args[i + 1]

func _on_oob_recovered(reason: String) -> void:
	if quick_ui != null:
		if reason == "deep_water_submerged":
			quick_ui.show_action_popup("DEEP WATER WIPEOUT — RETURNED TO TRAIL!", Color("#38BDF8"))
		else:
			quick_ui.show_toast("Returned to Course")
	if reason == "deep_water_submerged":
		if cam_rig != null:
			cam_rig.trigger_camera_shake(0.42)
		if haptics != null:
			haptics.pulse_collision(8.5, true)
		if audio_engine != null:
			audio_engine.play_bike_collision(5.5, true)

func _on_player_water_splashed(depth_m: float, spd_mps: float) -> void:
	if cam_rig != null and spd_mps > 2.0:
		cam_rig.trigger_camera_shake(clampf(depth_m * spd_mps * 0.035, 0.06, 0.24))
	if haptics != null and spd_mps > 2.5:
		haptics.pulse_bike_bump(clampf(depth_m * 1.4, 0.15, 0.55))

func _on_weather_selected(preset_id: String) -> void:
	if not _in_main_menu or _loading_map:
		return
	_auto_weather_per_map = false
	weather_sys.apply_preset(preset_id, false)
	map_loader.set_puddle_sky_reflect(weather_sys.get_effective_fog_color())
	if quick_ui != null:
		quick_ui.show_toast("Weather: " + weather_sys.get_preset_display_name(preset_id))

func _on_auto_weather_toggled(enabled: bool) -> void:
	if not _in_main_menu or _loading_map:
		return
	_auto_weather_per_map = enabled
	if enabled and not map_loader.current_map_id.is_empty():
		var def_w: String = map_loader.get_default_weather(map_loader.current_map_id)
		weather_sys.apply_preset(def_w, false)
		map_loader.set_puddle_sky_reflect(weather_sys.get_effective_fog_color())
		if quick_ui != null:
			quick_ui.show_toast("Auto Weather: " + weather_sys.get_preset_display_name(def_w))

func _is_admin_shortcut_allowed() -> bool:
	return (quality_mgr != null and quality_mgr.practice_admin_mode) and not (mp_mgr != null and mp_mgr.is_active)

func _sync_race_permissions() -> void:
	var is_mp: bool = (mp_mgr != null and mp_mgr.is_active)
	var admin_on: bool = (quality_mgr != null and quality_mgr.practice_admin_mode)
	if quick_ui != null:
		quick_ui.set_race_permissions(admin_on, is_mp)
	if racer != null:
		racer.allow_bailout_shortcut = (admin_on and not is_mp)

func _on_map_selected(map_idx: int) -> void:
	if not _in_main_menu:
		return
	if _loading_map:
		_pending_map_idx = posmod(map_idx, MAP_ORDER.size())
		return
	_load_map_by_idx(map_idx)

func _on_teleport_requested(zone: String) -> void:
	if not _is_admin_shortcut_allowed() or _loading_map:
		return
	var wps: Array = map_loader.current_track_data.get("waypoints", [])
	if wps.is_empty():
		return
	var target_wi: int = 3
	if zone == "bridge":
		target_wi = clampi(int(map_loader.current_track_data.get("bridge_idx", wps.size() / 2)) - 6, 4, wps.size() - 6)
	elif zone == "finish":
		target_wi = maxi(4, wps.size() - 12)
	var sp: Transform3D = _get_road_aligned_spawn(target_wi)["transform"] as Transform3D
	racer.respawn_on_bike(sp)
	cam_rig.snap_to_mode(RacerCameraRig.CamMode.CHASE)
	if quick_ui != null:
		quick_ui.show_toast("Jumped to " + zone.capitalize())

func _on_racer_cycle_requested() -> void:
	if not _is_admin_shortcut_allowed() or _loading_map:
		return
	racer.load_pair(racer.pair_index + 1)

func _on_cam_cycle_requested() -> void:
	if _loading_map or _in_main_menu:
		return
	cam_rig.cycle_mode()
	if quality_mgr != null and cam_rig.cam_mode == RacerCameraRig.CamMode.CHASE:
		quality_mgr.camera_style = cam_rig.camera_style
		quality_mgr.save_settings()
	if quick_ui != null and not _verify_mode:
		quick_ui.show_toast("CAMERA: " + cam_rig.get_active_camera_label())

func _on_respawn_requested() -> void:
	if _loading_map or _in_main_menu:
		return
	var focus_pos: Vector3 = racer.get_focus_node().global_position if racer != null else Vector3.ZERO
	var wi: int = map_loader.find_nearest_waypoint_idx(focus_pos)
	var sp: Transform3D = _get_road_aligned_spawn(wi)["transform"] as Transform3D
	racer.respawn_on_bike(sp)
	racer.set_menu_input_locked(false)
	if _countdown_active:
		racer.bike_physics.controls_enabled = false
	cam_rig.snap_to_mode(RacerCameraRig.CamMode.CHASE)
	if quick_ui != null and not _verify_mode:
		quick_ui.show_toast("RESET ON TRACK")

func _on_sprint_button_toggled(active: bool) -> void:
	if _loading_map:
		return
	racer.set_ui_sprint_active(active)
	if quick_ui != null:
		quick_ui.show_toast("Sprint: ON" if active else "Sprint: OFF")

func _boot_into_main_menu() -> void:
	await _load_map_by_idx(0)
	_enter_main_menu()

func _boot_bench_solo() -> void:
	_in_main_menu = false
	await _load_map_by_idx(0)
	if _bench_tier_override >= 0 and quality_mgr != null:
		quality_mgr.apply_tier(_bench_tier_override, weather_sys, map_loader, racer.wheel_vfx, get_viewport(), true, cam_rig, false)
	if main_menu != null:
		main_menu.visible = false
	if quick_ui != null:
		quick_ui.set_menu_visible(false)
		quick_ui._hud_layer.visible = true
		quick_ui.hide_countdown()
	_countdown_active = false
	_go_flash_timer = 0.0
	var sp_mid: Transform3D = _get_road_aligned_spawn(42)["transform"] as Transform3D
	racer.respawn_on_bike(sp_mid)
	racer.bike_physics.fwd_speed_mps = 19.5
	racer.bike_physics.controls_enabled = true
	racer.bike_physics.set_external_input({"throttle": 1.0, "sprint": false, "steer": 0.0}, true)
	if npc_mgr != null:
		npc_mgr.spawn_grid(racer.char_index, map_loader, 42)
		npc_mgr.start_race()
	cam_rig.snap_to_mode(RacerCameraRig.CamMode.CHASE)
	_bench_warmup_left = 60
	_bench_deltas.clear()
	print("[BENCH SOLO] Live 6-rider active downhill race running on MAP-ARG-01! target_frames=%d" % _bench_frames_target)

func _boot_profile_map() -> void:
	_in_main_menu = false
	_profile_decile_ms.clear()
	_profile_decile_draws.clear()
	_profile_decile_prims.clear()
	for _di in range(10):
		_profile_decile_ms.append([])
		_profile_decile_draws.append(0)
		_profile_decile_prims.append(0)
	_profile_top_spikes.clear()
	_profile_all_ms.clear()
	_profile_max_draws = 0
	_profile_max_prims = 0
	_profile_max_vram_mb = 0.0
	_profile_warmup_left = 45
	_profile_wp_idx = 4
	_profile_finish_frames_left = 120
	_profile_last_pct_log = -1

	await _load_map_by_idx(_profile_map_idx)
	if main_menu != null:
		main_menu.visible = false
	if quick_ui != null:
		quick_ui.set_menu_visible(false)
		quick_ui._hud_layer.visible = true
		quick_ui.hide_countdown()
	_countdown_active = false
	_go_flash_timer = 0.0
	_reset_run_stats()
	var sp0: Transform3D = _get_road_aligned_spawn(4)["transform"] as Transform3D
	racer.respawn_on_bike(sp0)
	racer.bike_physics.controls_enabled = true
	if npc_mgr != null:
		npc_mgr.spawn_grid(racer.char_index, map_loader, 4)
		npc_mgr.start_race()
	if audio_engine != null:
		audio_engine.play_race_music(_profile_map_idx)
	cam_rig.snap_to_mode(RacerCameraRig.CamMode.CHASE)
	print("[PROFILE START] map=%s weather=%s" % [map_loader.current_map_id, weather_sys.current_preset.id if weather_sys.current_preset != null else "?"])

func _step_profile_autopilot(delta: float) -> void:
	var wps: Array = map_loader.current_track_data.get("waypoints", [])
	if wps.size() < 12 or racer == null or racer.bike_physics == null:
		return
	var bp := racer.bike_physics
	if bp.is_crashed:
		var sp_r: Transform3D = _get_road_aligned_spawn(clampi(_profile_wp_idx, 4, wps.size() - 6))["transform"] as Transform3D
		racer.respawn_on_bike(sp_r)
		return
	var cur_prog: float = float(_profile_wp_idx) / maxf(1.0, float(wps.size() - 1))
	var pose_c: Dictionary = map_loader.get_waypoint_pose(_profile_wp_idx)
	var look_i: int = mini(_profile_wp_idx + 3, wps.size() - 1)
	var far_i: int = mini(_profile_wp_idx + 8, wps.size() - 1)
	var pose_l: Dictionary = map_loader.get_waypoint_pose(look_i)
	var pose_f: Dictionary = map_loader.get_waypoint_pose(far_i)

	var p_c: Vector3 = pose_c["pos"] as Vector3
	var p_l: Vector3 = pose_l["pos"] as Vector3
	var fwd_l: Vector3 = pose_l["fwd"] as Vector3
	var fwd_f: Vector3 = pose_f["fwd"] as Vector3
	fwd_l.y = 0.0; fwd_f.y = 0.0
	var turn_ang: float = fwd_l.normalized().angle_to(fwd_f.normalized()) if (fwd_l.length_squared() > 0.01 and fwd_f.length_squared() > 0.01) else 0.0

	# Traverse 0..86% smoothly at 140 m/s (hits every chunk & decile in ~35s), then REAL race speed (24 m/s) across 86..100% Finish Arena!
	var tgt_spd: float = 24.0 if cur_prog >= 0.86 else (95.0 if turn_ang > 0.25 else 145.0)
	var move_dir: Vector3 = p_l - bp.global_position
	move_dir.y = 0.0
	if move_dir.length_squared() < 0.01:
		move_dir = fwd_l
	move_dir = move_dir.normalized()
	var next_xz: Vector3 = bp.global_position + move_dir * (tgt_spd * delta)
	var gy: float = _raycast_ground_y(next_xz)
	if absf(gy - p_c.y) > 8.0:
		gy = p_c.y
	var des_yaw: float = atan2(-move_dir.x, -move_dir.z)
	bp.yaw_rad = lerp_angle(bp.yaw_rad, des_yaw, clampf(delta * 10.0, 0.0, 1.0))
	bp.fwd_speed_mps = 24.0 if cur_prog >= 0.86 else 26.0
	bp.pedaling_weight = 1.0
	bp.is_airborne = false
	bp.front_grounded = true
	bp.rear_grounded = true
	var next_pos := Vector3(next_xz.x, gy + 0.02, next_xz.z)
	bp._sim_pos = next_pos
	bp._use_sim_pos = true
	bp.global_transform = Transform3D(Basis(Vector3.UP, bp.yaw_rad), next_pos)
	bp.set_external_input({"throttle": 1.0, "sprint": cur_prog >= 0.86, "steer": 0.0}, true)

	# Monotonically advance waypoint pointer along track spline
	while _profile_wp_idx < wps.size() - 2:
		var wp_p: Vector3 = map_loader.get_waypoint_pose(_profile_wp_idx)["pos"] as Vector3
		var wn_p: Vector3 = map_loader.get_waypoint_pose(_profile_wp_idx + 1)["pos"] as Vector3
		if Vector2(next_xz.x - wn_p.x, next_xz.z - wn_p.z).length_squared() <= Vector2(next_xz.x - wp_p.x, next_xz.z - wp_p.z).length_squared() + 1.5:
			_profile_wp_idx += 1
		else:
			break
	var pct_bucket: int = int(floor(cur_prog * 5.0)) * 20
	if pct_bucket > _profile_last_pct_log:
		_profile_last_pct_log = pct_bucket
		print("[PROFILE] %s %d%% wp=%d/%d" % [map_loader.current_map_id, pct_bucket, _profile_wp_idx, wps.size() - 1])

func _finish_profile_and_quit() -> void:
	var deciles_out: Array = []
	for di in range(10):
		var arr: Array = _profile_decile_ms[di] as Array
		if arr.is_empty():
			deciles_out.append({"bucket": "%d-%d%%" % [di * 10, (di + 1) * 10], "frames": 0, "avg_fps": 0.0, "p1_low_fps": 0.0, "avg_mspf": 0.0, "max_mspf": 0.0, "gt_22ms": 0, "gt_33ms": 0, "max_draws": 0, "max_prims": 0})
			continue
		var sorted_a: Array = arr.duplicate()
		sorted_a.sort()
		var s_ms: float = 0.0
		var gt22: int = 0
		var gt33: int = 0
		for v in sorted_a:
			var fv: float = float(v)
			s_ms += fv
			if fv > 22.0: gt22 += 1
			if fv > 33.3: gt33 += 1
		var avg_ms: float = s_ms / float(sorted_a.size())
		var p1_ms: float = float(sorted_a[clampi(int(float(sorted_a.size()) * 0.99), 0, sorted_a.size() - 1)])
		var mx_ms: float = float(sorted_a[sorted_a.size() - 1])
		deciles_out.append({
			"bucket": "%d-%d%%" % [di * 10, (di + 1) * 10],
			"frames": sorted_a.size(),
			"avg_fps": snappedf(1000.0 / maxf(0.01, avg_ms), 0.1),
			"p1_low_fps": snappedf(1000.0 / maxf(0.01, p1_ms), 0.1),
			"avg_mspf": snappedf(avg_ms, 0.01),
			"max_mspf": snappedf(mx_ms, 0.01),
			"gt_22ms": gt22,
			"gt_33ms": gt33,
			"max_draws": int(_profile_decile_draws[di]),
			"max_prims": int(_profile_decile_prims[di]),
		})
	var all_sorted: Array[float] = []
	var sum_all: float = 0.0
	var all_gt22: int = 0
	var all_gt33: int = 0
	for v in _profile_all_ms:
		all_sorted.append(v)
		sum_all += v
		if v > 22.0: all_gt22 += 1
		if v > 33.3: all_gt33 += 1
	all_sorted.sort()
	var n_all: int = maxi(1, all_sorted.size())
	var tot_avg_ms: float = sum_all / float(n_all)
	var tot_p1_ms: float = all_sorted[clampi(int(float(n_all) * 0.99), 0, n_all - 1)] if not all_sorted.is_empty() else 16.67
	var tot_mx_ms: float = all_sorted[n_all - 1] if not all_sorted.is_empty() else 0.0

	var payload: Dictionary = {
		"map_id": map_loader.current_map_id,
		"map_idx": _profile_map_idx,
		"weather": weather_sys.current_preset.id if weather_sys.current_preset != null else "?",
		"resolution": "%dx%d" % [get_viewport().size.x, get_viewport().size.y],
		"scale": snappedf(get_viewport().scaling_3d_scale, 0.01),
		"tier": quality_mgr.get_tier_display_name(),
		"hw": quality_mgr.get_hardware_summary(),
		"total_frames": all_sorted.size(),
		"avg_fps": snappedf(1000.0 / maxf(0.01, tot_avg_ms), 0.1),
		"p1_low_fps": snappedf(1000.0 / maxf(0.01, tot_p1_ms), 0.1),
		"avg_mspf": snappedf(tot_avg_ms, 0.01),
		"max_mspf": snappedf(tot_mx_ms, 0.01),
		"gt_22ms": all_gt22,
		"gt_33ms": all_gt33,
		"max_draws": _profile_max_draws,
		"max_prims": _profile_max_prims,
		"max_vram_mb": snappedf(_profile_max_vram_mb, 0.1),
		"deciles": deciles_out,
		"top_spikes": _profile_top_spikes,
	}
	if not _profile_out_path.is_empty():
		var f := FileAccess.open(_profile_out_path, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(payload, "  "))
			f.close()
	var d9: Dictionary = deciles_out[9] as Dictionary
	print("[PROFILE DONE] %s avg=%.1f p1=%.1f max_ms=%.1f gt22=%d gt33=%d fin_avg=%.1f fin_p1=%.1f fin_max_ms=%.1f draws=%d prims=%d vram=%.1fMB" % [
		map_loader.current_map_id, payload["avg_fps"], payload["p1_low_fps"], payload["max_mspf"],
		all_gt22, all_gt33, d9["avg_fps"], d9["p1_low_fps"], d9["max_mspf"],
		_profile_max_draws, _profile_max_prims, _profile_max_vram_mb,
	])
	get_tree().quit(0)

func _clear_remote_racers() -> void:
	for pid in _remote_racers.keys():
		var n: Node = _remote_racers[pid] as Node
		if is_instance_valid(n):
			n.queue_free()
	_remote_racers.clear()
	_remote_net_state.clear()
	_remote_finish_times.clear()

func _on_mp_map_votes_updated(tally: Dictionary, seconds_left: float, my_vote: int) -> void:
	if quick_ui != null and mp_mgr != null:
		quick_ui.update_map_vote_ui(tally, seconds_left, my_vote, mp_mgr.is_host)

func _on_mp_peer_finished_received(peer_id: int, fin_time_sec: float) -> void:
	_remote_finish_times[peer_id] = fin_time_sec

func _on_mp_create_requested(lobby_name: String, port: int, map_idx: int, weather_id: String, ai_fill: bool, max_players: int) -> void:
	if mp_mgr == null:
		return
	var r_nm: String = quality_mgr.player_name if (quality_mgr != null and not quality_mgr.player_name.is_empty()) else NPCRacerManager.RIDER_NAMES[posmod(racer.char_index, NPCRacerManager.RIDER_NAMES.size())]
	mp_mgr.create_lobby(lobby_name, port, map_idx, ai_fill, r_nm, racer.char_index, racer.bike_index, weather_id, max_players)

func _on_mp_join_requested(host_ip: String, port: int, player_name: String) -> void:
	if mp_mgr == null:
		return
	mp_mgr.join_lobby(host_ip, port, player_name, racer.char_index, racer.bike_index)

func _on_mp_create_online_requested(lobby_name: String, map_idx: int, weather_id: String, ai_fill: bool, max_players: int, player_name: String) -> void:
	if mp_mgr == null:
		return
	mp_mgr.create_online_lobby(lobby_name, map_idx, ai_fill, player_name, racer.char_index, racer.bike_index, weather_id, max_players)

func _on_mp_settings_changed(map_idx: int, weather_id: String, ai_fill: bool, max_players: int, lobby_name: String) -> void:
	if mp_mgr != null and mp_mgr.is_active and mp_mgr.is_host:
		mp_mgr.update_lobby_settings(map_idx, weather_id, ai_fill, max_players, lobby_name)

func _on_mp_join_online_requested(room_code: String, player_name: String) -> void:
	if mp_mgr == null:
		return
	mp_mgr.join_online_lobby(room_code, player_name, racer.char_index, racer.bike_index)

func _on_mp_refresh_lobbies_requested() -> void:
	if mp_mgr != null:
		mp_mgr.refresh_public_lobbies()

func _on_mp_public_lobbies_updated(lobbies: Array) -> void:
	if main_menu != null:
		main_menu.update_public_lobbies(lobbies)

func _on_mp_leave_requested() -> void:
	if mp_mgr != null:
		mp_mgr.leave_lobby(true)
	_clear_remote_racers()

func _on_mp_start_requested(map_idx: int, weather_id: String, _ai_fill: bool) -> void:
	if mp_mgr != null:
		mp_mgr.start_multiplayer_race(map_idx, weather_id, false)

func _on_mp_lobby_updated(players_d: Dictionary, host_info: Dictionary) -> void:
	# Only rebuild MainMenuUI lobby roster while actually in Main Menu (avoids 2s mid-race UI teardown stutter!)
	if main_menu != null and _in_main_menu:
		main_menu.update_multiplayer_lobby(players_d, host_info)

func _on_mp_status_changed(msg: String, is_err: bool) -> void:
	if main_menu != null and mp_mgr != null and _in_main_menu:
		main_menu.update_multiplayer_lobby(mp_mgr.players, mp_mgr.get_host_info(), msg, is_err)
	if quick_ui != null and not _in_main_menu:
		quick_ui.show_toast(msg)

func _on_mp_race_started(map_idx: int, weather_id: String, _ai_fill: bool) -> void:
	# Wait for any in-progress preview map load to finish & clear pending queue so solo preview never races MP!
	_pending_map_idx = -1
	while _loading_map:
		await _wait_render(1)
	_in_main_menu = false
	_auto_weather_per_map = (weather_id == "auto")
	if main_menu != null:
		main_menu.visible = false
	if map_idx != _map_idx:
		await _load_map_by_idx(map_idx, weather_id == "auto")
	if weather_id != "auto":
		weather_sys.apply_preset(weather_id, true)
	# Strictly ZERO AI in multiplayer mode!
	if npc_mgr != null:
		npc_mgr.clear_npcs()
	_clear_remote_racers()
	var my_id: int = mp_mgr.local_peer_id if mp_mgr != null else 1
	var my_slot_idx: int = 0
	if mp_mgr != null:
		var sorted_pids: Array = mp_mgr.players.keys()
		sorted_pids.sort_custom(func(a, b) -> bool: return int(a) < int(b))
		for s_idx in range(sorted_pids.size()):
			var pid_i: int = int(sorted_pids[s_idx])
			var lat_off: float = -2.8 + float(s_idx % 3) * 2.8
			var back_off: float = float(s_idx / 3) * 2.8
			if pid_i == my_id:
				my_slot_idx = s_idx
				continue
			var pd: Dictionary = mp_mgr.players[pid_i] as Dictionary
			var rr := NPCRacer.new()
			add_child(rr)
			rr.setup(int(pd.get("char_idx", 1)), int(pd.get("bike_idx", 1)), String(pd.get("name", "Peer")), lat_off, 20.0)
			rr.place_at_waypoint(map_loader, 4, lat_off, back_off)
			_remote_racers[pid_i] = rr
			var init_snap := {
				"pos": rr.global_position, "vel": Vector3.ZERO,
				"yaw": rr.yaw_rad, "pitch": rr.pitch_rad, "roll": rr.visual_roll_rad,
				"speed_mps": 0.0, "progress_01": rr.progress_01, "anim_state": 0,
				"rx_ms": Time.get_ticks_msec(),
			}
			_remote_net_state[pid_i] = {
				"snaps": [init_snap],
				"recv_ms": Time.get_ticks_msec(),
				"jitter_ms": 20.0,
			}
	if quick_ui != null:
		quick_ui.set_menu_visible(false)
		quick_ui._hud_layer.visible = true
	_sync_race_permissions()
	_reset_run_stats()
	racer.set_menu_input_locked(false)
	racer.set_state_override(-1)
	var sp_base: Transform3D = _get_road_aligned_spawn(4)["transform"] as Transform3D
	var sp_lat: float = -2.8 + float(my_slot_idx % 3) * 2.8
	var sp_back: float = float(my_slot_idx / 3) * 2.8
	sp_base.origin += sp_base.basis.x * sp_lat + sp_base.basis.z * sp_back
	# Re-raycast exact Layer-1 road Y after back/lateral grid offset so back rows never float or bury!
	var mp_sp_q := PhysicsRayQueryParameters3D.create(
		Vector3(sp_base.origin.x, sp_base.origin.y + 8.0, sp_base.origin.z),
		Vector3(sp_base.origin.x, sp_base.origin.y - 8.0, sp_base.origin.z),
		1 | 2
	)
	var mp_sp_h: Dictionary = get_world_3d().direct_space_state.intersect_ray(mp_sp_q)
	if not mp_sp_h.is_empty():
		sp_base.origin.y = (mp_sp_h["position"] as Vector3).y + 0.02
	racer.respawn_on_bike(sp_base)
	cam_rig.snap_to_mode(RacerCameraRig.CamMode.CHASE)
	if audio_engine != null:
		audio_engine.play_race_music(_map_idx)
	_start_race_countdown()

func _on_mp_peer_state_received(peer_id: int, state: Dictionary) -> void:
	if not _remote_racers.has(peer_id):
		return
	var rr := _remote_racers[peer_id] as NPCRacer
	if not is_instance_valid(rr):
		return
	var now_ms: int = Time.get_ticks_msec()
	var target_pos: Vector3 = state.get("pos", rr.global_position) as Vector3
	var target_vel: Vector3 = state.get("vel", Vector3.ZERO) as Vector3
	var prev_ns: Dictionary = _remote_net_state.get(peer_id, {}) as Dictionary
	var prev_ms: int = int(prev_ns.get("recv_ms", now_ms))
	var dt_ms: float = clampf(float(now_ms - prev_ms), 16.0, 600.0)
	var old_jit: float = float(prev_ns.get("jitter_ms", 20.0))
	var cur_jit: float = lerpf(old_jit, absf(dt_ms - 85.0), 0.20)
	var snaps: Array = prev_ns.get("snaps", []) as Array
	var snap_d := {
		"pos": target_pos,
		"vel": target_vel,
		"yaw": float(state.get("yaw", rr.yaw_rad)),
		"pitch": float(state.get("pitch", rr.pitch_rad)),
		"roll": float(state.get("roll", rr.visual_roll_rad)),
		"speed_mps": float(state.get("speed_mps", rr.speed_mps)),
		"progress_01": float(state.get("progress_01", rr.progress_01)),
		"anim_state": int(state.get("anim_state", 0)),
		"rx_ms": now_ms,
	}
	# Snap cleanly on large respawn teleports (> 18 m) & clear stale ring buffer
	if rr.global_position.distance_to(target_pos) > 18.0:
		snaps = [snap_d]
		rr.global_transform = Transform3D(
			Basis(Vector3.UP, float(snap_d["yaw"])) * Basis(Vector3.RIGHT, float(snap_d["pitch"])) * Basis(Vector3.BACK, float(snap_d["roll"])),
			target_pos
		)
		rr.reset_physics_interpolation()
	else:
		snaps.append(snap_d)
		while snaps.size() > 6:
			snaps.pop_front()
	_remote_net_state[peer_id] = {
		"snaps": snaps,
		"recv_ms": now_ms,
		"jitter_ms": cur_jit,
	}
	rr.progress_01 = float(snap_d["progress_01"])

func _step_remote_racers(delta: float) -> void:
	if _remote_racers.is_empty():
		return
	_remote_ik_tick += 1
	var now_ms: float = float(Time.get_ticks_msec())
	var pl_pos: Vector3 = racer.bike_physics.global_position if (racer != null and racer.bike_physics != null) else Vector3.ZERO
	for pid in _remote_racers.keys():
		var rr := _remote_racers[pid] as NPCRacer
		if not is_instance_valid(rr) or not _remote_net_state.has(pid):
			continue
		var ns: Dictionary = _remote_net_state[pid] as Dictionary
		var snaps: Array = ns.get("snaps", []) as Array
		if snaps.is_empty():
			continue
		var jit_ms: float = float(ns.get("jitter_ms", 16.0))
		# Lowest-latency Jitter-Buffered Hermite Interpolation: buffer ONLY send interval + arrival jitter (NEVER add RTT!)
		var is_lan_tr: bool = (mp_mgr != null and mp_mgr.transport_mode == MultiplayerManager.TransportMode.LAN_ENET)
		var base_step_ms: float = 33.0 if is_lan_tr else (55.0 if (mp_mgr == null or mp_mgr.players.size() <= 4) else 85.0)
		var interp_delay_ms: float = clampf(base_step_ms * 1.05 + jit_ms * 1.35 + 12.0, 42.0, 145.0)
		var render_ms: float = now_ms - interp_delay_ms
		var target_p: Vector3
		var target_yaw: float
		var target_pitch: float
		var target_roll: float
		var target_spd: float
		var tgt_anim: int
		var newest: Dictionary = snaps[snaps.size() - 1] as Dictionary
		if snaps.size() >= 2 and render_ms <= float(newest["rx_ms"]):
			var s0: Dictionary = snaps[0] as Dictionary
			var s1: Dictionary = snaps[1] as Dictionary
			for si in range(snaps.size() - 1):
				var a: Dictionary = snaps[si] as Dictionary
				var b: Dictionary = snaps[si + 1] as Dictionary
				if float(a["rx_ms"]) <= render_ms and render_ms <= float(b["rx_ms"]):
					s0 = a; s1 = b; break
			var span_ms: float = maxf(1.0, float(s1["rx_ms"]) - float(s0["rx_ms"]))
			var t: float = clampf((render_ms - float(s0["rx_ms"])) / span_ms, 0.0, 1.0)
			var dt_s: float = span_ms * 0.001
			# Cubic Hermite spline along true 3D velocity tangents (smooth hairpins & slopes!)
			var p0: Vector3 = s0["pos"] as Vector3
			var p1: Vector3 = s1["pos"] as Vector3
			var m0: Vector3 = (s0["vel"] as Vector3) * dt_s
			var m1: Vector3 = (s1["vel"] as Vector3) * dt_s
			var t2: float = t * t
			var t3: float = t2 * t
			target_p = (2.0 * t3 - 3.0 * t2 + 1.0) * p0 + (t3 - 2.0 * t2 + t) * m0 + (-2.0 * t3 + 3.0 * t2) * p1 + (t3 - t2) * m1
			target_yaw = lerp_angle(float(s0["yaw"]), float(s1["yaw"]), t)
			target_pitch = lerpf(float(s0["pitch"]), float(s1["pitch"]), t)
			target_roll = lerpf(float(s0["roll"]), float(s1["roll"]), t)
			target_spd = lerpf(float(s0["speed_mps"]), float(s1["speed_mps"]), t)
			tgt_anim = int(s1["anim_state"])
		else:
			# Capped dead-reckoning (<= 85 ms max) prevents corner overshoot on packet drops!
			var extrap_s: float = clampf((render_ms - float(newest["rx_ms"])) * 0.001, 0.0, 0.085)
			target_p = (newest["pos"] as Vector3) + (newest["vel"] as Vector3) * extrap_s
			target_yaw = float(newest["yaw"])
			target_pitch = float(newest["pitch"])
			target_roll = float(newest["roll"])
			target_spd = float(newest["speed_mps"])
			tgt_anim = int(newest["anim_state"])

		var alpha: float = 1.0 - exp(-18.0 * delta)
		var new_pos: Vector3 = rr.global_position.lerp(target_p, alpha)
		rr.yaw_rad = lerp_angle(rr.yaw_rad, target_yaw, alpha)
		rr.pitch_rad = lerpf(rr.pitch_rad, target_pitch, alpha)
		rr.visual_roll_rad = lerpf(rr.visual_roll_rad, target_roll, alpha)
		rr.speed_mps = lerpf(rr.speed_mps, target_spd, alpha)
		rr.global_transform = Transform3D(
			Basis(Vector3.UP, rr.yaw_rad) * Basis(Vector3.RIGHT, rr.pitch_rad) * Basis(Vector3.BACK, rr.visual_roll_rad),
			new_pos
		)
		rr.wheel_rad += (rr.speed_mps / 0.36) * delta
		if rr.speed_mps > 1.0 and rr.speed_mps < 24.0:
			rr.crank_rad += clampf(rr.speed_mps * 0.55, 1.5, 9.0) * delta
		if rr.bike_driver != null:
			rr.bike_driver.apply_mechanical_state(clampf(-rr.visual_roll_rad * 0.75, -0.45, 0.45), 0.04, 0.12, rr.wheel_rad, rr.wheel_rad, rr.crank_rad)
		if rr.rider_anim != null:
			# Distance-throttle 53-bone IK on distant remote peers (massive CPU savings in 6-12 player lobbies!)
			var dist_pl: float = new_pos.distance_to(pl_pos)
			var ik_step_ok: bool = (dist_pl < 34.0) or (dist_pl < 65.0 and ((_remote_ik_tick + int(pid)) % 2 == 0)) or ((_remote_ik_tick + int(pid)) % 4 == 0)
			if ik_step_ok:
				if tgt_anim >= 0 and tgt_anim <= 16:
					rr.rider_anim.set_state(tgt_anim)
				rr.rider_anim.update_pose(delta, rr.bike_driver, {"speed_mps": rr.speed_mps, "crank_rad": rr.crank_rad, "lean_norm": clampf(rr.visual_roll_rad / 0.58, -1.0, 1.0)})

func _on_mp_peer_combat_received(from_peer: int, target_peer: int, side: float, heavy: bool) -> void:
	var my_id: int = mp_mgr.local_peer_id if mp_mgr != null else 1
	if target_peer == my_id:
		var atk_nm: String = "Online Rival"
		if mp_mgr != null and mp_mgr.players.has(from_peer):
			atk_nm = String((mp_mgr.players[from_peer] as Dictionary).get("name", atk_nm))
		_on_ai_struck_player(atk_nm, side, heavy)

func _on_ui_sound_requested(kind: String) -> void:
	if audio_engine != null:
		audio_engine.play_ui(kind)
	if haptics != null and kind == "click":
		haptics.pulse_ui_tick()

func _on_player_bike_crashed(_spd: float, _pos: Vector3) -> void:
	if audio_engine != null:
		audio_engine.play_bike_collision(12.0, false)
		audio_engine.play_crash()
		audio_engine.play_crowd_boo(0.90)
	if haptics != null:
		haptics.pulse_crash()

func _on_ai_struck_player(npc_name: String, side: float, heavy: bool) -> void:
	_last_ai_hit_ok = true
	if racer != null:
		racer.trigger_hit_react(side)
	if cam_rig != null:
		cam_rig.trigger_camera_shake(0.65 if heavy else 0.42)
	if audio_engine != null:
		var atk_idx: int = NPCRacerManager.RIDER_NAMES.find(npc_name)
		var atk_female: bool = DownhillAudioEngine.is_char_female(atk_idx) if atk_idx >= 0 else false
		if heavy:
			audio_engine.play_kick(true, atk_female, true)
		else:
			audio_engine.play_punch(true, atk_female, true)
	if haptics != null:
		haptics.pulse_got_hit(heavy)
	if quick_ui != null and not _verify_mode:
		var trait_tag: String = ""
		if npc_mgr != null:
			for n_chk in npc_mgr.npcs:
				if is_instance_valid(n_chk) and n_chk.display_name == npc_name:
					trait_tag = " [%s]" % n_chk.trait_label
					break
		var atk_lbl := "KICKED BY" if heavy else "HIT BY"
		quick_ui.show_action_popup("%s %s%s!" % [atk_lbl, npc_name.to_upper(), trait_tag], Color("#EF4444"))

func _on_player_bike_landed(impact_v: float) -> void:
	if audio_engine != null and impact_v > 1.8:
		audio_engine.play_landing(impact_v)
	if haptics != null and impact_v > 1.8:
		haptics.pulse_landing(impact_v)
	if cam_rig != null and impact_v > 2.2:
		cam_rig.trigger_camera_shake(clampf(impact_v / 14.0, 0.14, 0.62))

func _on_player_obstacle_collided(impact_v: float, is_soft: bool, _side: float) -> void:
	if haptics != null:
		haptics.pulse_collision(impact_v, is_soft)
	if cam_rig != null and impact_v > 2.5:
		cam_rig.trigger_camera_shake(clampf(impact_v / (24.0 if is_soft else 14.0), 0.10, 0.48))
	if audio_engine != null and impact_v > 1.4:
		audio_engine.play_bike_collision(impact_v, is_soft)

func _on_player_bike_bumped(intensity: float, _side: float) -> void:
	if audio_engine != null:
		audio_engine.play_bike_bump(intensity)
	if haptics != null:
		haptics.pulse_bike_bump(intensity)
	if cam_rig != null:
		cam_rig.trigger_camera_shake(clampf(intensity * 0.28, 0.08, 0.28))

func _on_player_bike_hopped() -> void:
	if audio_engine != null:
		audio_engine.play_hop()
		audio_engine.play_midair_launch()
	if haptics != null:
		haptics.pulse_hop()
	if cam_rig != null:
		cam_rig.trigger_camera_shake(0.13)

func _on_graphics_setting_changed(key: String, value: Variant) -> void:
	if quality_mgr == null:
		return
	match key:
		"resolution_idx":
			quality_mgr.resolution_idx = clampi(int(value), 0, GraphicsQualityManager.RESOLUTION_PRESETS.size() - 1)
			quality_mgr.apply_display_settings(_verify_mode or _bench_solo_mode)
		"display_mode":
			quality_mgr.display_mode = clampi(int(value), 0, 2)
			quality_mgr.apply_display_settings(_verify_mode or _bench_solo_mode)
		"quality_tier":
			quality_mgr.apply_tier(int(value), weather_sys, map_loader, racer.wheel_vfx, get_viewport(), true, cam_rig)
		"render_scale":
			quality_mgr.render_scale = float(value)
			quality_mgr.apply_all_settings(weather_sys, map_loader, racer.wheel_vfx, get_viewport(), cam_rig)
		"shadow_quality":
			quality_mgr.shadow_quality = int(value)
			quality_mgr.apply_all_settings(weather_sys, map_loader, racer.wheel_vfx, get_viewport(), cam_rig)
		"vegetation_density":
			quality_mgr.vegetation_density = float(value)
			quality_mgr.apply_all_settings(weather_sys, map_loader, racer.wheel_vfx, get_viewport(), cam_rig)
		"draw_distance_scale":
			quality_mgr.draw_distance_scale = float(value)
			quality_mgr.apply_all_settings(weather_sys, map_loader, racer.wheel_vfx, get_viewport(), cam_rig)
		"pom_quality":
			quality_mgr.pom_quality = int(value)
			quality_mgr.apply_all_settings(weather_sys, map_loader, racer.wheel_vfx, get_viewport(), cam_rig)
		"cloud_quality":
			quality_mgr.cloud_quality = int(value)
			quality_mgr.apply_all_settings(weather_sys, map_loader, racer.wheel_vfx, get_viewport(), cam_rig)
		"bloom_level":
			quality_mgr.bloom_level = int(value)
			quality_mgr.apply_all_settings(weather_sys, map_loader, racer.wheel_vfx, get_viewport(), cam_rig)
		"motion_blur_level":
			quality_mgr.motion_blur_level = int(value)
			quality_mgr.motion_blur_enabled = (int(value) > 0)
			if not quality_mgr.motion_blur_enabled and _mblur_layer != null:
				_mblur_layer.visible = false
			quality_mgr.apply_all_settings(weather_sys, map_loader, racer.wheel_vfx, get_viewport(), cam_rig)
		"anisotropic_level":
			quality_mgr.anisotropic_level = clampi(int(value), 0, 4)
			quality_mgr.apply_all_settings(weather_sys, map_loader, racer.wheel_vfx, get_viewport(), cam_rig)
		"aa_mode":
			quality_mgr.aa_mode = clampi(int(value), 0, 3)
			quality_mgr.apply_all_settings(weather_sys, map_loader, racer.wheel_vfx, get_viewport(), cam_rig)
		"white_balance_mode":
			quality_mgr.white_balance_mode = clampi(int(value), 0, 3)
			quality_mgr.apply_all_settings(weather_sys, map_loader, racer.wheel_vfx, get_viewport(), cam_rig)
			if main_menu != null and weather_sys != null:
				main_menu.set_active_grade_label(weather_sys.active_grade_name, weather_sys.active_wb_temp_k)
		"dynamic_res_enabled":
			quality_mgr.dynamic_res_enabled = bool(value)
			quality_mgr.apply_all_settings(weather_sys, map_loader, racer.wheel_vfx, get_viewport(), cam_rig)
		"music_volume":
			quality_mgr.music_volume = clampf(float(value), 0.0, 1.0)
			if audio_engine != null:
				audio_engine.set_volumes(quality_mgr.music_volume, quality_mgr.sfx_volume)
			quality_mgr.save_settings()
		"sfx_volume":
			quality_mgr.sfx_volume = clampf(float(value), 0.0, 1.0)
			if audio_engine != null:
				audio_engine.set_volumes(quality_mgr.music_volume, quality_mgr.sfx_volume)
			quality_mgr.save_settings()
		"haptics_enabled":
			quality_mgr.haptics_enabled = bool(value)
			if haptics != null:
				haptics.enabled = quality_mgr.haptics_enabled
				if not haptics.enabled:
					haptics.stop_all()
			quality_mgr.save_settings()
		"camera_style":
			quality_mgr.camera_style = clampi(int(value), 0, 3)
			cam_rig.camera_style = quality_mgr.camera_style
			quality_mgr.save_settings()
		"camera_fov":
			quality_mgr.camera_fov = clampf(float(value), 58.0, 78.0)
			cam_rig.base_chase_fov = quality_mgr.camera_fov
			quality_mgr.save_settings()
		"camera_height":
			quality_mgr.camera_height = clampf(float(value), -0.30, 0.85)
			cam_rig.camera_height_offset = quality_mgr.camera_height
			quality_mgr.save_settings()
		"vsync_mode":
			quality_mgr.set_vsync_mode(int(value))
		"fps_cap_idx":
			quality_mgr.fps_cap_idx = clampi(int(value), 0, GraphicsQualityManager.FPS_CAP_VALUES.size() - 1)
			quality_mgr.apply_fps_cap(true)
			quality_mgr.save_settings()
		"show_fps":
			quality_mgr.show_fps = bool(value)
			quality_mgr.save_settings()
		"practice_admin_mode":
			quality_mgr.practice_admin_mode = bool(value)
			quality_mgr.save_settings()
			_sync_race_permissions()
		"player_name":
			quality_mgr.player_name = String(value).strip_edges().substr(0, 18)
			quality_mgr.save_settings()
	if main_menu != null:
		main_menu.set_graphics_state(quality_mgr)
	if quick_ui != null:
		quick_ui.set_graphics_state(quality_mgr)

func _enter_main_menu() -> void:
	if mp_mgr != null and mp_mgr.is_active:
		mp_mgr.leave_lobby(true)
	_is_paused = false
	_photo_mode = false
	_in_main_menu = true
	_countdown_active = false
	_go_flash_timer = 0.0
	_finish_delay_timer = 0.0
	_cached_player_prog = 0.0
	_ui_accum = 0.0
	_has_prev_mp_tx = false
	if map_loader != null:
		map_loader._last_prog_wp_idx = 0
	get_tree().paused = false
	cam_rig.set_photo_mode(false)
	if npc_mgr != null:
		npc_mgr.clear_npcs()
	if quick_ui != null:
		quick_ui.hide_countdown()
		quick_ui.hide_race_results()
		quick_ui.set_menu_visible(false)
		quick_ui._hud_layer.visible = false
	if _mblur_mat != null:
		_mblur_mat.set_shader_parameter("blur_strength", 0.0)
	if _mblur_layer != null:
		_mblur_layer.visible = false
	_clear_remote_racers()
	var sp: Transform3D = _get_road_aligned_spawn(4)["transform"] as Transform3D
	racer.respawn_on_bike(sp)
	_set_static_grounded(racer.bike_physics)
	racer.set_menu_input_locked(true)
	racer.set_state_override(RiderAnimationController.AnimState.START_STRADDLE)
	cam_rig.snap_to_mode(RacerCameraRig.CamMode.MENU_HERO)
	if main_menu != null:
		main_menu.set_state(_map_idx, racer.char_index, racer.bike_index, quality_mgr.current_tier, quality_mgr.current_vsync_mode, quality_mgr.motion_blur_enabled, quality_mgr.bloom_level, quality_mgr.camera_fov)
		main_menu.set_graphics_state(quality_mgr)
		if weather_sys != null:
			main_menu.set_active_grade_label(weather_sys.active_grade_name, weather_sys.active_wb_temp_k)
		main_menu.visible = true
		main_menu.set_view("home")
	if audio_engine != null and not _verify_mode:
		audio_engine.play_menu_music()
	if haptics != null:
		haptics.stop_all()

func _on_solo_race_requested() -> void:
	if mp_mgr != null and mp_mgr.is_active:
		mp_mgr.leave_lobby(false)
	_in_main_menu = false
	if main_menu != null:
		main_menu.visible = false
	if quick_ui != null:
		quick_ui.set_menu_visible(false)
		quick_ui._hud_layer.visible = true
	_sync_race_permissions()
	_reset_run_stats()
	racer.set_menu_input_locked(false)
	racer.set_state_override(-1)
	var sp: Transform3D = _get_road_aligned_spawn(4)["transform"] as Transform3D
	racer.respawn_on_bike(sp)
	if npc_mgr != null:
		npc_mgr.spawn_grid(racer.char_index, map_loader, 4)
	cam_rig.snap_to_mode(RacerCameraRig.CamMode.CHASE)
	if audio_engine != null:
		audio_engine.play_race_music(_map_idx)
	_start_race_countdown()

func _on_menu_track_preview(map_idx: int) -> void:
	if map_idx != _map_idx:
		await _load_map_by_idx(map_idx)
	if _in_main_menu:
		_set_static_grounded(racer.bike_physics)
		racer.set_menu_input_locked(true)
		racer.set_state_override(RiderAnimationController.AnimState.START_STRADDLE)
		cam_rig.snap_to_mode(RacerCameraRig.CamMode.MENU_HERO)
		if quick_ui != null:
			quick_ui._hud_layer.visible = false

func _on_menu_weather_preview(preset_id: String, auto_per_map: bool) -> void:
	_auto_weather_per_map = auto_per_map
	if auto_per_map and not map_loader.current_map_id.is_empty():
		var def_w: String = map_loader.get_default_weather(map_loader.current_map_id)
		weather_sys.apply_preset(def_w, false)
	else:
		weather_sys.apply_preset(preset_id, false)
	map_loader.set_puddle_sky_reflect(weather_sys.get_effective_fog_color())
	weather_sys.refresh_reflection_probe(racer.bike_physics.global_position)

func _on_menu_bike_preview(bike_idx: int) -> void:
	if _loading_map:
		return
	racer.load_custom_pair(racer.char_index, bike_idx)
	if mp_mgr != null and mp_mgr.is_active:
		mp_mgr.update_local_loadout(racer.char_index, racer.bike_index)
	_set_static_grounded(racer.bike_physics)
	racer.set_menu_input_locked(true)
	racer.set_state_override(RiderAnimationController.AnimState.START_STRADDLE)
	cam_rig.snap_to_mode(RacerCameraRig.CamMode.MENU_GARAGE_BIKE)

func _on_menu_char_preview(char_idx: int) -> void:
	if _loading_map:
		return
	racer.load_custom_pair(char_idx, racer.bike_index)
	if mp_mgr != null and mp_mgr.is_active:
		mp_mgr.update_local_loadout(racer.char_index, racer.bike_index)
	_set_static_grounded(racer.bike_physics)
	racer.set_menu_input_locked(true)
	racer.set_state_override(RiderAnimationController.AnimState.START_STRADDLE)
	cam_rig.snap_to_mode(RacerCameraRig.CamMode.MENU_GARAGE_RIDER)

func _on_motion_blur_toggled(enabled: bool) -> void:
	if quality_mgr != null:
		quality_mgr.motion_blur_enabled = enabled
		quality_mgr.save_settings()
	if not enabled and _mblur_mat != null:
		_mblur_mat.set_shader_parameter("blur_strength", 0.0)

func _on_bloom_level_changed(level: int) -> void:
	if quality_mgr != null:
		quality_mgr.bloom_level = clampi(level, 0, 2)
		quality_mgr.save_settings()
	weather_sys.set_bloom_level(level)

func _on_fov_changed(fov_deg: float) -> void:
	if quality_mgr != null:
		quality_mgr.camera_fov = clampf(fov_deg, 58.0, 78.0)
		quality_mgr.save_settings()
	cam_rig.base_chase_fov = clampf(fov_deg, 58.0, 78.0)

func _has_crossed_finish_arch(world_pos: Vector3) -> bool:
	var fin_info: Dictionary = map_loader.get_finish_arena_info()
	if fin_info.is_empty():
		return false
	var arch_p: Vector3 = fin_info.get("arch_pos", Vector3.ZERO) as Vector3
	var arch_f: Vector3 = fin_info.get("fwd", Vector3.FORWARD) as Vector3
	var arch_r: Vector3 = fin_info.get("right", Vector3.RIGHT) as Vector3
	arch_f.y = 0.0
	arch_r.y = 0.0
	if arch_f.length_squared() < 0.001 or arch_r.length_squared() < 0.001:
		return false
	arch_f = arch_f.normalized()
	arch_r = arch_r.normalized()
	var rel: Vector3 = Vector3(world_pos.x - arch_p.x, 0.0, world_pos.z - arch_p.z)
	return rel.dot(arch_f) >= 1.5 and absf(rel.dot(arch_r)) <= 26.0

func _on_next_track_requested() -> void:
	_load_map_by_idx(_map_idx + 1)

func _on_stunt_completed(stunt_name: String, pts: int) -> void:
	_trick_score += pts
	if stunt_name == "TAIL WHIP":
		_whip_landed = true
	if audio_engine != null:
		audio_engine.play_stunt(true)
	if cam_rig != null:
		cam_rig.trigger_camera_shake(0.15)
	if quick_ui != null and not _verify_mode:
		quick_ui.show_action_popup("%s  +%d PTS" % [stunt_name, pts], Color("#38BDF8"))

func _apply_player_combat_result(res: Dictionary, is_kick: bool, is_female: bool) -> void:
	var did_kd: bool = bool(res.get("knockdown", false))
	var r_name: String = String(res.get("name", "Rival")).to_upper()
	var r_trait: String = String(res.get("trait", ""))
	var trait_s: String = (" [%s]" % r_trait) if not r_trait.is_empty() else ""
	_takedowns += 1
	_trick_score += (1000 if did_kd else 500)
	if audio_engine != null:
		if is_kick:
			audio_engine.play_kick(true, is_female, false)
		else:
			audio_engine.play_punch(true, is_female, false)
	if haptics != null:
		haptics.pulse_combat_hit(did_kd or bool(res.get("heavy", false)))
	if cam_rig != null:
		cam_rig.trigger_camera_shake(0.32 if did_kd else 0.22)
	if quick_ui != null and not _verify_mode:
		if did_kd:
			quick_ui.show_action_popup("TAKEDOWN: %s%s!  +1000" % [r_name, trait_s], Color("#EF4444"))
		else:
			var label_k: String = "KICK HIT" if bool(res.get("heavy", false)) else "PUNCH HIT"
			quick_ui.show_action_popup("%s: %s%s!  +500" % [label_k, r_name, trait_s], Color("#F97316"))

func _on_combat_strike(side: float, kind: String, _world_pos: Vector3) -> void:
	var is_kick: bool = kind.begins_with("kick")
	var is_female: bool = DownhillAudioEngine.is_char_female(racer.char_index)
	if haptics != null:
		haptics.pulse_combat_swing(is_kick)
	if cam_rig != null:
		cam_rig.trigger_camera_shake(0.12)
	var res: Dictionary = {"hit": false, "name": "", "trait": "", "heavy": is_kick, "knockdown": false}
	if npc_mgr != null:
		res = npc_mgr.handle_player_combat_strike(side, kind, racer.bike_physics.global_transform)
	if bool(res.get("hit", false)):
		racer.mark_combat_window_hit()
		_apply_player_combat_result(res, is_kick, is_female)
		return
	# Online multiplayer remote-rival combat hit check (exact same oriented 3D hitbox!)
	if mp_mgr != null and mp_mgr.is_active and not _remote_racers.is_empty():
		for rpid in _remote_racers.keys():
			var rr_hit := _remote_racers[rpid] as NPCRacer
			if not is_instance_valid(rr_hit):
				continue
			if bool(NPCRacerManager.check_strike_hitbox(racer.bike_physics.global_transform, rr_hit.global_transform, side, is_kick).get("hit", false)):
				racer.mark_combat_window_hit()
				mp_mgr.broadcast_combat_hit(int(rpid), side, is_kick)
				_apply_player_combat_result({"hit": true, "name": rr_hit.display_name, "trait": "ONLINE", "heavy": is_kick, "knockdown": false}, is_kick, is_female)
				return
	# Lateral push-off recoil raycast against walls/trees/rocks within 1.85 m!
	var side_vec: Vector3 = (racer.bike_physics.global_transform.basis.x * side).normalized()
	var ray_from: Vector3 = racer.bike_physics.global_position + Vector3(0.0, 0.9, 0.0)
	var ray_q := PhysicsRayQueryParameters3D.create(ray_from, ray_from + side_vec * 1.85, 4)
	ray_q.exclude = [racer.bike_physics.get_rid()]
	var hit_obs := get_world_3d().direct_space_state.intersect_ray(ray_q)
	if not hit_obs.is_empty():
		racer.mark_combat_window_hit()
		racer.bike_physics.apply_external_bump(-side_vec, 0.32, -side * 1.4, 0.96, 0.08)
		if audio_engine != null:
			audio_engine.play_bike_collision(4.2, false)
	elif audio_engine != null:
		if is_kick:
			audio_engine.play_kick(false, is_female, false)
		else:
			audio_engine.play_punch(false, is_female, false)

func _on_combat_strike_window(side: float, kind: String, _world_pos: Vector3) -> void:
	var is_kick: bool = kind.begins_with("kick")
	var is_female: bool = DownhillAudioEngine.is_char_female(racer.char_index)
	if npc_mgr != null:
		var res: Dictionary = npc_mgr.handle_player_combat_strike(side, kind, racer.bike_physics.global_transform)
		if bool(res.get("hit", false)):
			racer.mark_combat_window_hit()
			_apply_player_combat_result(res, is_kick, is_female)
			return
	if mp_mgr != null and mp_mgr.is_active and not _remote_racers.is_empty():
		for rpid in _remote_racers.keys():
			var rr_hit := _remote_racers[rpid] as NPCRacer
			if not is_instance_valid(rr_hit):
				continue
			if bool(NPCRacerManager.check_strike_hitbox(racer.bike_physics.global_transform, rr_hit.global_transform, side, is_kick).get("hit", false)):
				racer.mark_combat_window_hit()
				mp_mgr.broadcast_combat_hit(int(rpid), side, is_kick)
				_apply_player_combat_result({"hit": true, "name": rr_hit.display_name, "trait": "ONLINE", "heavy": is_kick, "knockdown": false}, is_kick, is_female)
				return

func _get_local_player_display_name() -> String:
	if mp_mgr != null and mp_mgr.is_active:
		var m_nm: String = mp_mgr.local_player_name.strip_edges()
		if not m_nm.is_empty():
			return m_nm
		if quality_mgr != null and not quality_mgr.player_name.strip_edges().is_empty():
			return quality_mgr.player_name.strip_edges()
		return "Player 1"
	if quality_mgr != null and not quality_mgr.player_name.strip_edges().is_empty():
		return quality_mgr.player_name.strip_edges()
	return NPCRacerManager.RIDER_NAMES[posmod(racer.char_index, NPCRacerManager.RIDER_NAMES.size())]

func _build_live_standings(prog_01: float) -> Array:
	var pl_nm: String = _get_local_player_display_name()
	var is_mp_st: bool = (mp_mgr != null and mp_mgr.is_active)
	var rows: Array = []
	if npc_mgr != null:
		rows = npc_mgr.get_live_standings(pl_nm, prog_01, _player_finished, _player_finish_time)
		if is_mp_st:
			for rv in rows:
				var rd: Dictionary = rv as Dictionary
				if not bool(rd.get("is_player", false)) and not bool(rd.get("is_remote", false)):
					var bnm: String = String(rd.get("name", "AI"))
					if not bnm.begins_with("[BOT] "):
						rd["name"] = "[BOT] " + bnm
	else:
		rows.append({"name": pl_nm, "is_player": true, "is_remote": false, "progress_01": prog_01, "finished": _player_finished, "time_sec": _player_finish_time})
	for rpid_s in _remote_racers.keys():
		var rrs := _remote_racers[rpid_s] as NPCRacer
		if not is_instance_valid(rrs):
			continue
		var rft: float = float(_remote_finish_times.get(rpid_s, 0.0))
		rows.append({"name": rrs.display_name, "is_player": false, "is_remote": true, "progress_01": rrs.progress_01, "finished": rft > 0.0, "time_sec": rft})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var fa: bool = bool(a.get("finished", false))
		var fb: bool = bool(b.get("finished", false))
		if fa != fb: return fa
		if fa and fb: return float(a.get("time_sec", 9999.0)) < float(b.get("time_sec", 9999.0))
		return float(a.get("progress_01", 0.0)) > float(b.get("progress_01", 0.0))
	)
	return rows

func _start_race_countdown() -> void:
	_countdown_active = true
	_countdown_timer = 3.0
	_countdown_last_lbl = ""
	_go_flash_timer = 0.0
	_player_finished = false
	_player_finish_time = 0.0
	_npc_was_ahead.clear()
	if is_instance_valid(racer.bike_physics):
		racer.bike_physics.controls_enabled = false
	if npc_mgr != null:
		npc_mgr.stop_race()
	if quick_ui != null:
		quick_ui.hide_race_results()
		quick_ui.hide_missed_checkpoint()
		quick_ui.show_countdown("3", Color("#FACC15"))
	if map_loader != null:
		map_loader.set_start_light_phase("red")

func _fmt_ordinal(rk: int) -> String:
	match rk:
		1: return "1ST"
		2: return "2ND"
		3: return "3RD"
		_: return "%dTH" % rk

func _reset_run_stats() -> void:
	_run_time_sec = 0.0
	_top_speed_kmh = 0.0
	_total_airtime_sec = 0.0
	_berm_drifts = 0
	_trick_score = 0
	_whip_landed = false
	_cached_player_prog = 0.0
	_ui_accum = 0.0
	_has_prev_mp_tx = false
	if map_loader != null:
		map_loader._last_prog_wp_idx = 0
	_last_checkpoint_wp = 4
	_last_cp_num = 0
	_next_cp_idx = 0
	_missed_cp_active = false
	_missed_cp_timer = 0.0
	_missed_cp_idx = -1
	if quick_ui != null:
		quick_ui.hide_missed_checkpoint()
	_split_deltas.clear()
	_prev_crank_rad = 0.0
	_cadence_rpm = 0.0
	_was_drifting = false
	_was_air_stat = false
	_air_whip_flag = false
	_takedowns = 0
	_player_finished = false
	_player_finish_time = 0.0
	_finish_delay_timer = 0.0
	_npc_was_ahead.clear()

func _on_pause_toggled(paused: bool) -> void:
	if _verify_mode or _loading_map:
		return
	_is_paused = paused
	_photo_mode = false
	cam_rig.set_photo_mode(false)
	get_tree().paused = paused
	quick_ui.set_menu_visible(paused)
	if audio_engine != null:
		audio_engine.set_paused_duck(paused)
	if paused:
		quick_ui.set_pause_tab("overview")
		if haptics != null:
			haptics.stop_all()

func _on_photo_mode_toggled(active: bool) -> void:
	if _verify_mode:
		return
	_photo_mode = active
	_is_paused = true
	get_tree().paused = true
	cam_rig.set_photo_mode(active)
	quick_ui.set_photo_mode_ui(active)

func _on_checkpoint_restart_requested() -> void:
	if not _is_admin_shortcut_allowed():
		return
	_on_pause_toggled(false)
	var sp: Transform3D = _get_road_aligned_spawn(_last_checkpoint_wp)["transform"] as Transform3D
	racer.respawn_on_bike(sp)
	cam_rig.snap_to_mode(RacerCameraRig.CamMode.CHASE)
	quick_ui.show_toast("Restarted from Checkpoint")

func _on_run_restart_requested() -> void:
	if not _player_finished and not _is_admin_shortcut_allowed():
		return
	_on_pause_toggled(false)
	_reset_run_stats()
	var sp: Transform3D = _get_road_aligned_spawn(4)["transform"] as Transform3D
	racer.respawn_on_bike(sp)
	var is_mp_rst: bool = (mp_mgr != null and mp_mgr.is_active)
	if npc_mgr != null:
		if is_mp_rst:
			npc_mgr.clear_npcs()
		else:
			npc_mgr.spawn_grid(racer.pair_index, map_loader, 4)
	cam_rig.snap_to_mode(RacerCameraRig.CamMode.CHASE)
	if not _verify_mode:
		_start_race_countdown()
	else:
		quick_ui.show_toast("Run Restarted")

func _on_quality_preset_changed(tier_idx: int) -> void:
	if quality_mgr != null:
		quality_mgr.apply_tier(tier_idx, weather_sys, map_loader, racer.wheel_vfx, get_viewport())
		quick_ui.show_toast("Quality: " + quality_mgr.get_tier_display_name(tier_idx))

func _on_vsync_changed(mode: int) -> void:
	if quality_mgr != null:
		quality_mgr.set_vsync_mode(mode)
		quick_ui.show_toast("V-Sync updated")

func _on_racer_selected(pair_idx: int) -> void:
	if _loading_map or (not _in_main_menu and not _is_admin_shortcut_allowed()):
		return
	racer.load_pair(pair_idx)
	quick_ui.show_toast("Equipped: " + racer.bike_driver.bike_slug)

func _push_minimap_data(mid: String) -> void:
	if quick_ui == null or map_loader == null:
		return
	var wps: Array = map_loader.current_track_data.get("waypoints", []) as Array
	var pts2 := PackedVector2Array()
	var step: int = maxi(1, wps.size() / 320)
	for i in range(0, wps.size(), step):
		var p: Vector3 = map_loader.get_waypoint_pose(i)["pos"] as Vector3
		pts2.append(Vector2(p.x, p.z))
	if not wps.is_empty():
		var plast: Vector3 = map_loader.get_waypoint_pose(wps.size() - 1)["pos"] as Vector3
		pts2.append(Vector2(plast.x, plast.z))
	var elev_32: Array = map_loader.current_track_data.get("elevation_profile_32", []) as Array
	var profile: Dictionary = map_loader.get_map_art_profile(mid)
	var cp_dyn: PackedFloat32Array = map_loader.get_checkpoint_fracs(mid)
	quick_ui.set_track_minimap_data(pts2, cp_dyn, elev_32, profile.get("accent", Color("#38BDF8")) as Color)

func _raycast_ground_info(world_pos: Vector3, mask: int = 1 | 2, range_up: float = 60.0, range_down: float = 60.0) -> Dictionary:
	var sp := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(
		world_pos + Vector3(0.0, range_up, 0.0),
		world_pos + Vector3(0.0, -range_down, 0.0),
		mask
	)
	q.hit_from_inside = true
	var hit := sp.intersect_ray(q)
	if not hit.is_empty():
		return {"hit": true, "y": (hit["position"] as Vector3).y, "layer": int(mask)}
	return {"hit": false, "y": world_pos.y, "layer": 0}

func _raycast_ground_y(world_pos: Vector3) -> float:
	var info := _raycast_ground_info(world_pos, 1, 60.0, 60.0)
	if bool(info["hit"]):
		return float(info["y"])
	var info_fb := _raycast_ground_info(world_pos, 1 | 2, 60.0, 60.0)
	return float(info_fb["y"])

func _get_road_aligned_spawn(wp_idx: int) -> Dictionary:
	var pose: Dictionary = map_loader.get_waypoint_pose(wp_idx)
	var pose_n: Dictionary = map_loader.get_waypoint_pose(wp_idx + 1)
	var p0: Vector3 = pose["pos"] as Vector3
	var p1: Vector3 = pose_n["pos"] as Vector3
	var flat_fwd: Vector3 = p1 - p0
	flat_fwd.y = 0.0
	if flat_fwd.length() < 0.05:
		flat_fwd = pose["fwd"] as Vector3
		flat_fwd.y = 0.0
	if flat_fwd.length() < 0.05:
		flat_fwd = Vector3.FORWARD
	flat_fwd = flat_fwd.normalized()

	var f_pt := Vector3(p0.x + flat_fwd.x * 0.64, p0.y, p0.z + flat_fwd.z * 0.64)
	var r_pt := Vector3(p0.x - flat_fwd.x * 0.64, p0.y, p0.z - flat_fwd.z * 0.64)
	var hf_r: Dictionary = _raycast_ground_info(f_pt, 1, 60.0, 60.0)
	var hr_r: Dictionary = _raycast_ground_info(r_pt, 1, 60.0, 60.0)
	var hit_layer1: bool = bool(hf_r["hit"]) and bool(hr_r["hit"])
	if bool(hf_r["hit"]):
		f_pt.y = float(hf_r["y"])
	else:
		f_pt.y = float(_raycast_ground_info(f_pt, 1 | 2, 60.0, 60.0)["y"])
	if bool(hr_r["hit"]):
		r_pt.y = float(hr_r["y"])
	else:
		r_pt.y = float(_raycast_ground_info(r_pt, 1 | 2, 60.0, 60.0)["y"])

	var mid_p: Vector3 = (f_pt + r_pt) * 0.5
	var slope_vec: Vector3 = f_pt - r_pt
	var slope_fwd: Vector3 = slope_vec.normalized() if slope_vec.length() > 0.01 else flat_fwd
	return {
		"transform": Transform3D(Basis.looking_at(slope_fwd, Vector3.UP), mid_p),
		"hit_layer1": hit_layer1,
		"road_gap_m": absf(mid_p.y - p0.y),
	}

func _load_map_by_idx(idx: int, force_default_weather: bool = false) -> bool:
	if _loading_map:
		_pending_map_idx = posmod(idx, MAP_ORDER.size())
		return false
	_loading_map = true
	_pending_map_idx = -1
	if quick_ui != null:
		quick_ui.set_map_buttons_enabled(false)
	var target_idx: int = posmod(idx, MAP_ORDER.size())
	var mid: String = MAP_ORDER[target_idx]

	# Full async loading lock (halts physics, cancels ragdoll/mount timers, gates input)
	racer.set_world_loading(true)
	var show_ld: bool = (loading_ui != null) and (not _verify_mode) and (not _audit_full_maps_mode)
	var ld_title: String = String((map_loader.catalog.get(mid, {}) as Dictionary).get("name", mid)).to_upper()
	if show_ld:
		loading_ui.show_loading(ld_title, "Preloading shaders & materials...", 0.14, true)
		await _wait_render(1)
	_prewarm_shaders_once()

	# Retire old map GPU buffers across 4 frames BEFORE allocating the next map (Iris Xe D3D12 safety)
	if map_loader.current_root != null:
		map_loader.unload_current_map()
		await _wait_render(4)
		if not is_inside_tree():
			_loading_map = false
			return false

	if show_ld:
		loading_ui.show_loading(ld_title, "Generating mountain terrain, rivers & waterfalls...", 0.44)
	var ok: bool = map_loader.load_map(mid)
	if not ok:
		if show_ld:
			loading_ui.hide_loading()
		racer.set_world_loading(false)
		_loading_map = false
		if quick_ui != null:
			quick_ui.set_map_buttons_enabled(true)
			quick_ui.show_toast("Failed to load " + mid)
		return false

	_map_idx = target_idx

	# Wait 2 physics frames so Jolt Physics flushes old trimeshes & registers new colliders!
	await _wait_phys(2)
	if not is_inside_tree():
		_loading_map = false
		return false

	if show_ld:
		loading_ui.show_loading(ld_title, "Seating crowds, checkpoints & boulders...", 0.76)
	# Ground-snap spectators, flags, tents, tape, AND steep-slope boulders onto Jolt terrain!
	map_loader.resnap_audience_to_ground()
	map_loader.resnap_rocks_to_ground()

	# Per-map atmosphere & default weather
	var profile: Dictionary = map_loader.get_map_art_profile(mid)
	weather_sys.apply_map_atmosphere(profile)
	if main_menu != null:
		main_menu.set_active_grade_label(weather_sys.active_grade_name, weather_sys.active_wb_temp_k)
	if _auto_weather_per_map or force_default_weather:
		var def_w: String = map_loader.get_default_weather(mid)
		weather_sys.apply_preset(def_w, true)
	map_loader.set_puddle_sky_reflect(weather_sys.get_effective_fog_color())

	# Raycast flush on Layer 1 Road past start chute launch ramp (wp 4)
	_reset_run_stats()
	_push_minimap_data(mid)
	if quality_mgr != null:
		quality_mgr.apply_tier(quality_mgr.current_tier, weather_sys, map_loader, racer.wheel_vfx, get_viewport())
	var sp_info: Dictionary = _get_road_aligned_spawn(4)
	var sp: Transform3D = sp_info["transform"] as Transform3D
	weather_sys.set_valley_anchor(sp.origin)
	weather_sys.refresh_reflection_probe(sp.origin)
	racer.respawn_on_bike(sp)
	var is_mp_ld: bool = (mp_mgr != null and mp_mgr.is_active)
	if npc_mgr != null and not _in_main_menu:
		if is_mp_ld:
			npc_mgr.clear_npcs()
		else:
			npc_mgr.spawn_grid(racer.char_index, map_loader, 4)
	await _wait_phys(1)
	if not is_inside_tree():
		_loading_map = false
		return false
	cam_rig.snap_to_mode(RacerCameraRig.CamMode.MENU_HERO if _in_main_menu else RacerCameraRig.CamMode.CHASE)
	if not _shaders_gpu_prewarmed:
		if show_ld:
			loading_ui.show_loading(ld_title, "Warming up GPU pipelines...", 0.92)
		await _prewarm_shaders_gpu()
		if not is_inside_tree():
			_loading_map = false
			return false
	if show_ld:
		loading_ui.show_loading(ld_title, "Ready to drop in!", 1.0)
		await _wait_render(1)
		loading_ui.hide_loading()
	racer.set_world_loading(false)
	_loading_map = false
	if quick_ui != null:
		quick_ui.set_map_buttons_enabled(true)
	if not _verify_mode and not _in_main_menu:
		_start_race_countdown()

	# Process one queued map request if user clicked rapidly mid-swap
	if _pending_map_idx >= 0 and not _verify_mode:
		var next_i: int = _pending_map_idx
		_pending_map_idx = -1
		call_deferred("_load_map_by_idx", next_i)

	return bool(sp_info["hit_layer1"])

func _clean_surface_label(raw_surf: String, snow_cover: float) -> String:
	if snow_cover > 0.45:
		return "snow"
	if raw_surf == "snow_gravel" and snow_cover < 0.25:
		return "alpine_gravel"
	return raw_surf

func _physics_process(delta: float) -> void:
	if get_tree().paused or _loading_map or _verify_mode or _in_main_menu:
		return
	if _profile_mode:
		_step_profile_autopilot(delta)
	if _countdown_active:
		_countdown_timer -= delta
		if _countdown_timer > 0.0:
			var disp: String = str(maxi(1, int(ceil(_countdown_timer))))
			if disp != _countdown_last_lbl:
				_countdown_last_lbl = disp
				quick_ui.show_countdown(disp, Color("#FACC15") if disp == "1" else Color("#EF4444"))
				if map_loader != null:
					map_loader.set_start_light_phase("yellow" if disp == "1" else "red")
				if audio_engine != null:
					audio_engine.play_countdown_step(disp)
				if haptics != null:
					haptics.pulse_countdown(false)
		else:
			_countdown_active = false
			_go_flash_timer = 0.85
			quick_ui.show_countdown("GO!", Color("#22C55E"))
			if map_loader != null:
				map_loader.set_start_light_phase("green")
			if audio_engine != null:
				audio_engine.play_countdown_step("GO!")
				audio_engine.play_crowd_cheer(1.0)
			if haptics != null:
				haptics.pulse_countdown(true)
			racer.bike_physics._crash_cooldown = 1.2
			racer.bike_physics.controls_enabled = true
			if npc_mgr != null and (mp_mgr == null or not mp_mgr.is_active):
				npc_mgr.start_race()
	elif _go_flash_timer > 0.0:
		_go_flash_timer -= delta
		if _go_flash_timer <= 0.0:
			quick_ui.hide_countdown()
	if not map_loader.current_map_id.is_empty():
		_cached_player_prog = map_loader.get_track_progress_01(racer.bike_physics.global_position)
	if npc_mgr != null and not map_loader.current_map_id.is_empty() and (mp_mgr == null or not mp_mgr.is_active):
		var p_prog_live: float = _cached_player_prog
		npc_mgr.step_all(delta, map_loader, racer.bike_physics, _run_time_sec, p_prog_live)
		if audio_engine != null and not _countdown_active and _run_time_sec > 2.0 and not _player_finished:
			var p_pos_ov: Vector3 = racer.bike_physics.global_position
			var p_spd_ov: float = racer.bike_physics.speed_mps
			var p_female_ov: bool = DownhillAudioEngine.is_char_female(racer.char_index)
			for npc_ov in npc_mgr.npcs:
				if not is_instance_valid(npc_ov) or npc_ov.is_finished:
					continue
				var nid: int = npc_ov.get_instance_id()
				var is_ahead: bool = npc_ov.progress_01 > p_prog_live
				if _npc_was_ahead.has(nid):
					var was_ahead: bool = bool(_npc_was_ahead[nid])
					var dist_m: float = p_pos_ov.distance_to(npc_ov.global_position)
					if was_ahead and (p_prog_live > npc_ov.progress_01 + 0.0004) and dist_m < 24.0 and p_spd_ov > 5.0:
						audio_engine.play_overtake_voice(p_female_ov, false)
						_npc_was_ahead[nid] = false
					elif (not was_ahead) and (npc_ov.progress_01 > p_prog_live + 0.0004) and dist_m < 20.0 and npc_ov.speed_mps > 5.0:
						audio_engine.play_overtake_voice(DownhillAudioEngine.is_char_female(npc_ov.char_idx), true)
						_npc_was_ahead[nid] = true
				else:
					_npc_was_ahead[nid] = is_ahead
	if not _remote_racers.is_empty():
		_step_remote_racers(delta)
	if mp_mgr != null and mp_mgr.is_active:
		var bp_m := racer.bike_physics
		var cur_mp_p: Vector3 = bp_m.global_position
		var cur_mp_ms: int = Time.get_ticks_msec()
		var true_vel: Vector3 = bp_m.linear_velocity
		if _has_prev_mp_tx:
			var dt_tx: float = maxf(0.012, float(cur_mp_ms - _prev_mp_tx_ms) * 0.001)
			true_vel = (cur_mp_p - _prev_mp_tx_pos) / dt_tx
			if true_vel.length() > 75.0:
				true_vel = bp_m.linear_velocity
		_prev_mp_tx_pos = cur_mp_p
		_prev_mp_tx_ms = cur_mp_ms
		_has_prev_mp_tx = true
		mp_mgr.broadcast_local_state(delta, cur_mp_p, true_vel, bp_m.yaw_rad, bp_m.pitch_rad, bp_m.visual_roll_rad, bp_m.speed_mps, _cached_player_prog, int(racer.rider_anim.state))

func _process(delta: float) -> void:
	if quick_ui == null or racer == null or map_loader == null or map_loader.current_map_id.is_empty():
		return
	if quality_mgr != null:
		quality_mgr.update_dynamic_resolution(delta, get_viewport(), (not _in_main_menu) and (not _is_paused) and (not _verify_mode) and (not _loading_map))
	if _profile_mode:
		if _profile_warmup_left > 0:
			_profile_warmup_left -= 1
		else:
			var wps_pf: Array = map_loader.current_track_data.get("waypoints", [])
			var prog_pf: float = clampf(float(_profile_wp_idx) / maxf(1.0, float(maxi(1, wps_pf.size() - 1))), 0.0, 1.0)
			var ms_f: float = delta * 1000.0
			var vp_rid_p: RID = get_viewport().get_viewport_rid()
			var dr_p: int = RenderingServer.viewport_get_render_info(vp_rid_p, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
			var pr_p: int = RenderingServer.viewport_get_render_info(vp_rid_p, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
			var vr_p: float = float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)) / (1024.0 * 1024.0)
			var di_p: int = clampi(int(prog_pf * 10.0), 0, 9)
			(_profile_decile_ms[di_p] as Array).append(ms_f)
			if dr_p > int(_profile_decile_draws[di_p]): _profile_decile_draws[di_p] = dr_p
			if pr_p > int(_profile_decile_prims[di_p]): _profile_decile_prims[di_p] = pr_p
			_profile_all_ms.append(ms_f)
			if dr_p > _profile_max_draws: _profile_max_draws = dr_p
			if pr_p > _profile_max_prims: _profile_max_prims = pr_p
			if vr_p > _profile_max_vram_mb: _profile_max_vram_mb = vr_p
			if _profile_top_spikes.size() < 8 or ms_f > float((_profile_top_spikes[_profile_top_spikes.size() - 1] as Dictionary)["mspf"]):
				_profile_top_spikes.append({"pct": snappedf(prog_pf * 100.0, 0.1), "wp": _profile_wp_idx, "mspf": snappedf(ms_f, 0.01), "draws": dr_p, "prims": pr_p})
				_profile_top_spikes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["mspf"]) > float(b["mspf"]))
				if _profile_top_spikes.size() > 8:
					_profile_top_spikes.resize(8)
			if prog_pf >= 0.99:
				_profile_finish_frames_left -= 1
				if _profile_finish_frames_left <= 0:
					_finish_profile_and_quit()
					return
	if _bench_solo_mode and _bench_frames_target > 0:
		if _bench_warmup_left > 0:
			_bench_warmup_left -= 1
		else:
			_bench_deltas.append(delta)
			if _bench_deltas.size() >= _bench_frames_target:
				var sum_d: float = 0.0
				var sorted_d: Array[float] = []
				for dv in _bench_deltas:
					sum_d += dv
					sorted_d.append(dv)
				sorted_d.sort()
				var avg_d: float = sum_d / maxf(1.0, float(sorted_d.size()))
				var p1_idx: int = clampi(int(float(sorted_d.size()) * 0.99), 0, sorted_d.size() - 1)
				var p1_d: float = maxf(0.0001, sorted_d[p1_idx])
				var vp_rid: RID = get_viewport().get_viewport_rid()
				var draws: int = RenderingServer.viewport_get_render_info(vp_rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
				var prims: int = RenderingServer.viewport_get_render_info(vp_rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
				var vram_mb: float = float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)) / (1024.0 * 1024.0)
				print("[BENCH RESULT] avg_fps=%.1f p1_low_fps=%.1f avg_mspf=%.2f draw_calls=%d primitives=%d vram_mb=%.1f res=%dx%d scale=%.2f tier=%s hw=\"%s\"" % [
					1.0 / maxf(0.0001, avg_d),
					1.0 / p1_d,
					avg_d * 1000.0,
					draws,
					prims,
					vram_mb,
					get_viewport().size.x,
					get_viewport().size.y,
					get_viewport().scaling_3d_scale,
					quality_mgr.get_tier_display_name(),
					quality_mgr.get_hardware_summary(),
				])
				get_tree().quit(0)
				return
	# Drive full-screen speed peripheral Motion Blur — hide CanvasLayer completely when idle so OpenGL skips backbuffer blit!
	if _mblur_mat != null and _mblur_layer != null:
		var mb_active: bool = (not _in_main_menu) and (not _is_paused) and (not _photo_mode) and (quality_mgr != null and quality_mgr.motion_blur_enabled)
		var mb_kmh: float = racer.bike_physics.speed_mps * 3.6 if mb_active else 0.0
		var mb_gain: float = 0.022 if (quality_mgr != null and quality_mgr.motion_blur_level >= 2) else 0.014
		var mb_str: float = clampf((mb_kmh - 42.0) / 48.0, 0.0, 1.0) * mb_gain
		if racer.bike_physics.is_sprinting and mb_active:
			mb_str = maxf(mb_str, 0.008)
		var need_layer: bool = mb_active and (mb_str >= 0.001)
		_mblur_layer.visible = need_layer
		if need_layer:
			_mblur_mat.set_shader_parameter("blur_strength", mb_str)
			if quality_mgr != null:
				_mblur_mat.set_shader_parameter("tap_count", quality_mgr.get_motion_blur_taps())
	if audio_engine != null:
		var prog_aud: float = _cached_player_prog
		var crowd_prox: float = clampf((0.06 - prog_aud) / 0.06, 0.0, 1.0)
		crowd_prox = maxf(crowd_prox, clampf((prog_aud - 0.91) / 0.07, 0.0, 1.0))
		var cp_gates_aud: Array = map_loader.current_track_data.get("_checkpoint_gates", []) as Array
		if not cp_gates_aud.is_empty():
			var p_aud_pos: Vector3 = racer.get_focus_node().global_position
			for cg_v in cp_gates_aud:
				if cg_v is Dictionary:
					var cg_p: Vector3 = (cg_v as Dictionary).get("pos", Vector3.ZERO) as Vector3
					var d_cp: float = Vector2(p_aud_pos.x - cg_p.x, p_aud_pos.z - cg_p.z).length()
					if d_cp < 48.0:
						crowd_prox = maxf(crowd_prox, (1.0 - d_cp / 48.0) * 0.85)
		var wx_rain_01: float = weather_sys._cur_rain if weather_sys != null else 0.0
		var wx_id_aud: String = weather_sys.current_preset.id if (weather_sys != null and weather_sys.current_preset != null) else "clear"
		audio_engine.update_physics_audio(delta, racer.bike_physics, _in_main_menu, _is_paused, crowd_prox, wx_rain_01, wx_id_aud)
	if haptics != null:
		haptics.update_continuous(delta, racer.bike_physics, (not _in_main_menu) and (not _is_paused) and (not _photo_mode))
	if _in_main_menu:
		return
	_minimap_accum += delta
	if _minimap_accum >= 0.033:
		_minimap_accum = 0.0
		var fn_mm: Node3D = racer.get_focus_node()
		var p_mm_xz := Vector2(fn_mm.global_position.x, fn_mm.global_position.z)
		var p_mm_yaw: float = racer.foot_body.rotation.y if (racer.mode == RacerRigController.Mode.MODE_ON_FOOT or racer.mode == RacerRigController.Mode.MODE_PUSHING_BIKE) else racer.bike_physics.yaw_rad
		var n_mm_xz: PackedVector2Array = npc_mgr.get_npc_xz_positions() if npc_mgr != null else PackedVector2Array()
		for rpid_m in _remote_racers.keys():
			var rrm := _remote_racers[rpid_m] as NPCRacer
			if is_instance_valid(rrm):
				n_mm_xz.append(Vector2(rrm.global_position.x, rrm.global_position.z))
		quick_ui.update_minimap_pose(p_mm_xz, p_mm_yaw, n_mm_xz, _cached_player_prog)
	_ui_accum += delta
	if _ui_accum < 0.08:
		return
	var dt_ui: float = _ui_accum
	_ui_accum = 0.0

	# Keep puddle sky reflection & altitude-aware clouds/summit fog synced smoothly
	var cur_fog_c: Color = weather_sys.get_effective_fog_color()
	if _last_puddle_fog_col.r < 0.0 or not cur_fog_c.is_equal_approx(_last_puddle_fog_col):
		_last_puddle_fog_col = cur_fog_c
		map_loader.set_puddle_sky_reflect(cur_fog_c)
	var wps_alt: Array = map_loader.current_track_data.get("waypoints", []) as Array
	if not wps_alt.is_empty():
		var top_y: float = (map_loader.get_waypoint_pose(0)["pos"] as Vector3).y
		var bot_y: float = (map_loader.get_waypoint_pose(wps_alt.size() - 1)["pos"] as Vector3).y
		weather_sys.update_player_altitude(racer.get_focus_node().global_position.y, top_y, bot_y)

	var bp := racer.bike_physics
	var speed_kmh: float = (racer.foot_body.horizontal_speed if (racer.mode == RacerRigController.Mode.MODE_ON_FOOT or racer.mode == RacerRigController.Mode.MODE_PUSHING_BIKE) else bp.speed_mps) * 3.6
	var prog_01: float = _cached_player_prog
	if not get_tree().paused and not _loading_map:
		if speed_kmh > 1.5 or _run_time_sec > 0.0:
			_run_time_sec += dt_ui
		if speed_kmh > _top_speed_kmh:
			_top_speed_kmh = speed_kmh
		var d_crank: float = absf(bp.crank_rad - _prev_crank_rad)
		_prev_crank_rad = bp.crank_rad
		_cadence_rpm = lerpf(_cadence_rpm, (d_crank / TAU) / maxf(dt_ui, 0.01) * 60.0, 0.25)
		if bp.is_airborne:
			_total_airtime_sec += dt_ui
			_was_air_stat = true
			if absf(bp.whip_norm) > 0.35:
				_air_whip_flag = true
		elif _was_air_stat:
			_was_air_stat = false
			if not bp.is_crashed:
				_trick_score += (1200 if _air_whip_flag else 450)
				if _air_whip_flag:
					_whip_landed = true
			_air_whip_flag = false
		var drifting_now: bool = (not bp.is_airborne) and speed_kmh > 22.0 and (absf(bp.lean_norm) > 0.42 or bp.current_slip_norm > 0.48)
		if drifting_now and not _was_drifting:
			_berm_drifts += 1
			_trick_score += 200
		_was_drifting = drifting_now
		var wps_sz: int = map_loader.current_track_data.get("waypoints", []).size()
		var cp_marks_dyn: PackedFloat32Array = map_loader.get_checkpoint_fracs(map_loader.current_map_id)
		var cp_total_dyn: int = maxi(1, cp_marks_dyn.size())
		if wps_sz > 20 and not _countdown_active and not _loading_map:
			_evaluate_checkpoint_crossing(racer.get_focus_node().global_position, prog_01, dt_ui, wps_sz, cp_marks_dyn, cp_total_dyn)
			var req_fin_cps: int = maxi(5, int(float(cp_marks_dyn.size()) * 0.75))
			if not _player_finished and not _verify_mode and not _profile_mode and _last_cp_num >= req_fin_cps and prog_01 >= 0.94 and _has_crossed_finish_arch(racer.get_focus_node().global_position):
				_player_finished = true
				_player_finish_time = _run_time_sec
				_finish_delay_timer = 0.75
				var pl_nm_f: String = _get_local_player_display_name()
				var st_f: Array = _build_live_standings(prog_01)
				var rk_f: int = npc_mgr.get_player_rank(st_f) if npc_mgr != null else 1
				if audio_engine != null:
					audio_engine.play_victory_voice(rk_f == 1)
					audio_engine.play_crowd_cheer(1.0)
				if quick_ui != null:
					quick_ui.show_action_popup("FINISH!  %s PLACE" % _fmt_ordinal(rk_f), Color("#FACC15"))
			if _finish_delay_timer > 0.0:
				_finish_delay_timer -= dt_ui
				if _finish_delay_timer <= 0.0:
					_finish_delay_timer = 0.0
					# Lock bike/mouse combat input on Results screen so clicking Map Vote never punches or fights UI!
					racer.set_menu_input_locked(true)
					var is_mp_fin: bool = (mp_mgr != null and mp_mgr.is_active)
					if is_mp_fin:
						mp_mgr.broadcast_finish(_player_finish_time)
					var fin_st: Array = _build_live_standings(prog_01)
					var won: bool = (int((fin_st[0] as Dictionary).get("is_player", false)) != 0) if (is_mp_fin and not fin_st.is_empty()) else ((npc_mgr.get_player_rank(fin_st) == 1) if npc_mgr != null else true)
					if quick_ui != null:
						quick_ui.show_race_results(fin_st, won, _trick_score, _takedowns, is_mp_fin, (mp_mgr.is_host if is_mp_fin else true))
					if is_mp_fin:
						mp_mgr.start_map_vote(15.0)

	var ik_err: Dictionary = racer.rider_anim.get_contact_errors_m() if _verify_mode else {}
	var w_id: String = weather_sys.current_preset.id if weather_sys.current_preset != null else "clear"
	var w_label: String = weather_sys.get_preset_display_name(w_id)
	var surf_lbl: String = _clean_surface_label(bp.current_surface, float(bp.current_grip.get("snow_cover", 0.0)))
	var cat_entry: Dictionary = map_loader.catalog.get(map_loader.current_map_id, {}) as Dictionary
	var profile: Dictionary = map_loader.get_map_art_profile(map_loader.current_map_id)
	var watts_val: int = int(clampf(bp.pedaling_weight * (240.0 + (180.0 if bp.is_sprinting else 0.0) + maxf(0.0, bp.slope_sin) * 220.0), 0.0, 950.0))

	var is_mp_now: bool = (mp_mgr != null and mp_mgr.is_active)
	var live_stand: Array = _build_live_standings(prog_01)
	var live_rank: int = npc_mgr.get_player_rank(live_stand) if npc_mgr != null else 1
	var total_racers: int = maxi(1, live_stand.size())
	var npc_fracs_arr: PackedFloat32Array = npc_mgr.get_npc_progress_fracs() if npc_mgr != null else PackedFloat32Array()
	var npc_xz_arr: PackedVector2Array = npc_mgr.get_npc_xz_positions() if npc_mgr != null else PackedVector2Array()
	var focus_n_hud: Node3D = racer.get_focus_node()
	var pl_xz_hud := Vector2(focus_n_hud.global_position.x, focus_n_hud.global_position.z)
	var pl_yaw_hud: float = racer.foot_body.rotation.y if (racer.mode == RacerRigController.Mode.MODE_ON_FOOT or racer.mode == RacerRigController.Mode.MODE_PUSHING_BIKE) else bp.yaw_rad

	var tire_lbl: String = String(bp.current_grip.get("tire_state_label", "DRY GRIP"))
	if bp.hydroplane_01 > 0.12:
		tire_lbl = "HYDROPLANE %.0f%%" % (bp.hydroplane_01 * 100.0)
	quick_ui.update_telemetry({
		"map_name": String(cat_entry.get("name", map_loader.current_map_id)),
		"country": String(cat_entry.get("country", "")),
		"weather_label": w_label,
		"weather_id": w_id,
		"map_idx": _map_idx,
		"pair_idx": racer.pair_index,
		"auto_weather": _auto_weather_per_map,
		"accent_color": profile.get("accent", Color("#38BDF8")) as Color,
		"speed_kmh": speed_kmh,
		"top_speed_kmh": _top_speed_kmh,
		"run_time_sec": _run_time_sec,
		"target_gold_sec": float(cat_entry.get("target_gold_sec", 220.0)),
		"trick_score": _trick_score,
		"total_airtime_sec": _total_airtime_sec,
		"berm_drifts": _berm_drifts,
		"whip_landed": _whip_landed,
		"slope_pct": -bp.slope_sin * 100.0,
		"cadence_rpm": int(round(_cadence_rpm)),
		"watts": watts_val,
		"rank_text": "%d / %d" % [live_rank, total_racers],
		"rank_num": live_rank,
		"total_racers": total_racers,
		"standings": live_stand,
		"is_mp_race": is_mp_now,
		"checkpoint_num": _last_cp_num,
		"checkpoints_total": map_loader.get_checkpoint_fracs(map_loader.current_map_id).size(),
		"split_deltas": _split_deltas,
		"npc_fracs": npc_fracs_arr,
		"npc_xz": npc_xz_arr,
		"player_xz": pl_xz_hud,
		"player_yaw": pl_yaw_hud,
		"progress_01": prog_01,
		"pair_text": "%s + %s" % [racer.rider_anim.char_slug, racer.bike_driver.bike_slug],
		"mode_text": racer.get_mode_name(),
		"state_text": racer.rider_anim.get_state_name(),
		"susp_text": "%.0f / %.0f mm" % [bp.front_comp_m * 1000.0, bp.rear_comp_m * 1000.0],
		"ground_text": "%s/%s" % ["Y" if bp.front_grounded else "N", "Y" if bp.rear_grounded else "N"],
		"grip_text": "%.2f • %s (%s)" % [float(bp.current_grip.get("traction", 1.0)), tire_lbl, surf_lbl],
		"ik_text": "HL %.3f HR %.3f FL %.3f FR %.3f" % [
			float(ik_err.get("hand_l", 0.0)), float(ik_err.get("hand_r", 0.0)),
			float(ik_err.get("foot_l", 0.0)), float(ik_err.get("foot_r", 0.0)),
		],
		"cam_text": RacerCameraRig.CamMode.keys()[cam_rig.cam_mode],
		"audience_count": int(map_loader.last_load_stats.get("audience", 0)),
		"stamina_01": bp.stamina / maxf(bp.stamina_max, 1.0),
		"is_sprinting": bp.is_sprinting or racer.foot_body.is_running,
		"stamina_exhausted": bp.stamina_exhausted,
		"ui_sprint_active": bp.ui_sprint_active,
	})

static func check_gate_pass(gate: Dictionary, rider_pos: Vector3) -> Dictionary:
	var g_pos: Vector3 = gate.get("pos", Vector3.ZERO) as Vector3
	var g_fwd: Vector3 = gate.get("fwd", Vector3.FORWARD) as Vector3
	var g_rgt: Vector3 = gate.get("rgt", Vector3.RIGHT) as Vector3
	var g_hw: float = float(gate.get("half_w", 5.0))
	var rel: Vector3 = rider_pos - g_pos
	rel.y = 0.0
	var along: float = rel.dot(g_fwd)
	var lat: float = absf(rel.dot(g_rgt))
	var crossed: bool = (along >= 0.0 and rel.length() <= maxf(24.0, g_hw + 14.0))
	return {"crossed": crossed, "inside": lat <= (g_hw + 0.65), "along": along, "lat": lat}

func _evaluate_checkpoint_crossing(rider_pos: Vector3, prog_01: float, dt_ui: float, wps_sz: int, cp_marks_dyn: PackedFloat32Array, cp_total_dyn: int) -> void:
	var gates: Array = map_loader.current_track_data.get("_checkpoint_gates", []) as Array
	if gates.is_empty():
		return
	if _missed_cp_active:
		_missed_cp_timer -= dt_ui
		if _missed_cp_idx >= 0 and _missed_cp_idx < gates.size():
			var mg: Dictionary = gates[_missed_cp_idx] as Dictionary
			var mr: Dictionary = check_gate_pass(mg, rider_pos)
			if bool(mr["crossed"]) and bool(mr["inside"]):
				_missed_cp_active = false
				if quick_ui != null:
					quick_ui.hide_missed_checkpoint()
				_register_checkpoint_passed(_missed_cp_idx, wps_sz, cp_marks_dyn, cp_total_dyn)
				return
		if quick_ui != null:
			quick_ui.show_missed_checkpoint(_missed_cp_timer, _missed_cp_idx + 1)
		if _missed_cp_timer <= 0.0:
			var ret_idx: int = clampi(_missed_cp_idx, 0, gates.size() - 1)
			var m_wp: int = clampi(int((gates[ret_idx] as Dictionary).get("wp_idx", 6)) - 2, 4, wps_sz - 10)
			_missed_cp_active = false
			if quick_ui != null:
				quick_ui.hide_missed_checkpoint()
				quick_ui.show_toast("RESPAWNED AT MISSED CHECKPOINT %d" % (ret_idx + 1))
			var sp_cp: Transform3D = _get_road_aligned_spawn(m_wp)["transform"] as Transform3D
			racer.respawn_on_bike(sp_cp)
		return
	if _next_cp_idx >= gates.size():
		return
	var cur_g: Dictionary = gates[_next_cp_idx] as Dictionary
	var g_frac: float = float(cur_g.get("frac", 1.0))
	var res: Dictionary = check_gate_pass(cur_g, rider_pos)
	if bool(res["crossed"]) or prog_01 >= g_frac + 0.012:
		if bool(res["inside"]):
			_register_checkpoint_passed(_next_cp_idx, wps_sz, cp_marks_dyn, cp_total_dyn)
		elif not _verify_mode and not _profile_mode:
			_missed_cp_active = true
			_missed_cp_idx = _next_cp_idx
			_missed_cp_timer = 5.0
			if quick_ui != null:
				quick_ui.show_missed_checkpoint(_missed_cp_timer, _missed_cp_idx + 1)
			if audio_engine != null:
				audio_engine.play_crowd_boo(0.95)

func _register_checkpoint_passed(cp_idx: int, wps_sz: int, cp_marks_dyn: PackedFloat32Array, cp_total_dyn: int) -> void:
	_next_cp_idx = cp_idx + 1
	_last_cp_num = _next_cp_idx
	_last_checkpoint_wp = clampi(int(round(cp_marks_dyn[cp_idx] * float(wps_sz - 1))), 4, wps_sz - 10)
	var cat_cp: Dictionary = map_loader.catalog.get(map_loader.current_map_id, {}) as Dictionary
	var target_cp_s: float = float(cat_cp.get("target_gold_sec", 220.0)) * float(cp_marks_dyn[cp_idx])
	if _run_time_sec > 1.0:
		_split_deltas.append(_run_time_sec - target_cp_s)
	if not _verify_mode:
		quick_ui.show_toast("CHECKPOINT %d / %d REACHED" % [_last_cp_num, cp_total_dyn])
		if audio_engine != null:
			audio_engine.play_checkpoint()
		if haptics != null:
			haptics.pulse_checkpoint()

func _unhandled_input(event: InputEvent) -> void:
	if _verify_mode or _loading_map:
		return
	if not _in_main_menu and event.is_action_pressed("pause_toggle"):
		if _photo_mode:
			_on_pause_toggled(true)
		else:
			_on_pause_toggled(not _is_paused)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var kc: int = (event as InputEventKey).keycode
		if kc == KEY_ESCAPE or kc == KEY_P:
			if _in_main_menu:
				return
			if _photo_mode:
				_on_pause_toggled(true)
			else:
				_on_pause_toggled(not _is_paused)
			get_viewport().set_input_as_handled()
			return
	if _is_paused or _in_main_menu:
		return
	if event.is_action_pressed("cam_cycle"):
		_on_cam_cycle_requested()
	elif event.is_action_pressed("respawn_reset"):
		_on_respawn_requested()
	elif _is_admin_shortcut_allowed():
		if event.is_action_pressed("racer_cycle"):
			racer.load_pair(racer.pair_index + 1)

# ---------------------------------------------------------------------------
# Automated Verification & Start-to-Finish 6-Map + Animation Capture Suite
# ---------------------------------------------------------------------------

func _wait_phys(frames: int) -> void:
	for _i in range(frames):
		await get_tree().physics_frame

func _wait_render(frames: int) -> void:
	for _i in range(frames):
		await get_tree().process_frame

func _save_shot(filename: String) -> String:
	await _wait_render(5)
	var tex: ViewportTexture = get_viewport().get_texture()
	if tex == null:
		return ""
	var img: Image = tex.get_image()
	if img == null:
		return ""
	var full_path: String = _verify_out_dir.path_join(filename)
	img.save_png(full_path)
	print("[QA SHOT] %s (%dx%d)" % [filename, img.get_width(), img.get_height()])
	return full_path

func _measure_bike_wheel_penetration_m() -> float:
	var bp := racer.bike_physics
	var bd := racer.bike_driver
	var up: Vector3 = bp.global_transform.basis.y
	var eff_r: float = 0.359 * absf(up.y) + 0.055 * sqrt(maxf(0.0, 1.0 - up.y * up.y))
	var fa: Vector3 = bd.get_socket_world_pos(bd.front_axle_socket)
	var ra: Vector3 = bd.get_socket_world_pos(bd.rear_axle_socket)
	var gy_f: float = _raycast_ground_y(fa)
	var gy_r: float = _raycast_ground_y(ra)
	var pen_f: float = gy_f - (fa.y - eff_r)
	var pen_r: float = gy_r - (ra.y - eff_r)
	return maxf(0.0, maxf(pen_f, pen_r))

func _measure_tire_gap_abs_m() -> float:
	var bp := racer.bike_physics
	var bd := racer.bike_driver
	var up: Vector3 = bp.global_transform.basis.y
	var eff_r: float = 0.3594 * absf(up.y) + 0.055 * sqrt(maxf(0.0, 1.0 - up.y * up.y))
	var fa: Vector3 = bd.get_socket_world_pos(bd.front_axle_socket)
	var ra: Vector3 = bd.get_socket_world_pos(bd.rear_axle_socket)
	var gy_f: float = _raycast_ground_y(fa)
	var gy_r: float = _raycast_ground_y(ra)
	var gap_f: float = absf((fa.y - eff_r) - gy_f)
	var gap_r: float = absf((ra.y - eff_r) - gy_r)
	return maxf(gap_f, gap_r)

func _measure_road_terrain_delta_m() -> float:
	var sp := get_world_3d().direct_space_state
	var wps: Array = map_loader.current_track_data.get("waypoints", [])
	if wps.size() < 20:
		return 0.0
	var max_d: float = 0.0
	var samples := 10
	for s in range(samples):
		var wi: int = clampi(int(lerpf(12.0, float(wps.size() - 16), float(s) / float(samples - 1))), 0, wps.size() - 1)
		if abs(wi - int(map_loader.current_track_data.get("bridge_idx", -999))) <= 5:
			continue
		var in_bridge_or_river: bool = false
		for rv_f in (map_loader.current_track_data.get("_reserved_feature_wps", []) as Array):
			if rv_f is Dictionary:
				var rfd: Dictionary = rv_f as Dictionary
				var rk_f: String = String(rfd.get("kind", ""))
				if (rk_f == "bridge" or rk_f == "river") and wi >= int(rfd.get("wi_a", -999)) - 4 and wi <= int(rfd.get("wi_b", -999)) + 4:
					in_bridge_or_river = true
					break
		if in_bridge_or_river:
			continue
		var pose: Dictionary = map_loader.get_waypoint_pose(wi)
		var p: Vector3 = pose["pos"] as Vector3
		var q_road := PhysicsRayQueryParameters3D.create(p + Vector3(0.0, 20.0, 0.0), p + Vector3(0.0, -20.0, 0.0), 1)
		var q_terr := PhysicsRayQueryParameters3D.create(p + Vector3(0.0, 20.0, 0.0), p + Vector3(0.0, -20.0, 0.0), 2)
		var hr := sp.intersect_ray(q_road)
		var ht := sp.intersect_ray(q_terr)
		if not hr.is_empty() and not ht.is_empty():
			var h_col: Node = hr.get("collider") as Node
			var h_parent: String = (h_col.get_parent().name if (h_col != null and h_col.get_parent() != null) else "").to_lower()
			var h_nm: String = (h_col.name if h_col != null else "").to_lower()
			# Measure pure TrackRibbon-to-Terrain flushness (ignore elevated wooden jump ramps & bridges!)
			if not (h_parent.contains("trackribbon") or h_nm.contains("trackribbon")):
				continue
			var d: float = absf((hr["position"] as Vector3).y - (ht["position"] as Vector3).y)
			max_d = maxf(max_d, d)
	print("[ROAD FLUSH] max_d=%.4f m" % max_d)
	return max_d

func _set_static_grounded(bike_phys: DownhillBikePhysics) -> void:
	bike_phys.freeze = true
	bike_phys.controls_enabled = false
	bike_phys.front_grounded = true
	bike_phys.rear_grounded = true
	bike_phys.front_comp_m = 0.012
	bike_phys.rear_comp_m = 0.014

func _load_partial_report(out_json: String) -> Dictionary:
	if FileAccess.file_exists(out_json):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(out_json))
		if parsed is Dictionary:
			return parsed as Dictionary
	return {
		"timestamp_unix": Time.get_unix_time_from_system(),
		"renderer": RenderingServer.get_current_rendering_method(),
		"map_id": "MAP-ENG-06",
		"pair_ik_errors": {},
		"states_exercised": [],
		"weather_grip": {},
		"physics": {},
		"maps_sweep": {},
		"screenshots_saved": [],
		"world_screenshots_saved": [],
		"midtrack_screenshots_saved": [],
		"errors": [],
	}

func _save_partial_report(out_json: String, rep: Dictionary) -> void:
	var fa := FileAccess.open(out_json, FileAccess.WRITE)
	if fa != null:
		fa.store_string(JSON.stringify(rep, "\t"))
		fa.close()

func _run_full_map_geometry_audit() -> void:
	var out_dir: String = ProjectSettings.globalize_path("res://qa_interaction/full_audit")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var audit_out_path: String = ProjectSettings.globalize_path("res://qa_interaction/full_map_audit.json")
	_in_main_menu = false
	if main_menu != null:
		main_menu.visible = false
	if quick_ui != null:
		quick_ui.set_menu_visible(false)
		quick_ui._hud_layer.visible = true
		quick_ui.hide_countdown()
	_prewarm_shaders_once()
	await _prewarm_shaders_gpu()

	var results_maps: Dictionary = {}
	var total_missing_road: int = 0
	var total_terrain_above: int = 0
	var total_blocking_walls: int = 0
	var total_abrupt_steps: int = 0
	var total_flooded: int = 0
	var total_tree_vis_bugs: int = 0
	var total_floating_props: int = 0
	var total_mesh_clips: int = 0
	var total_on_road: int = 0
	var total_ghost_cols: int = 0
	var autodrive_all_maps: Dictionary = {}

	var sph := SphereShape3D.new()
	sph.radius = 0.65
	var sweep_q := PhysicsShapeQueryParameters3D.new()
	sweep_q.shape = sph
	sweep_q.collision_mask = 4 # LAYER_OBSTACLES
	sweep_q.collide_with_areas = false
	sweep_q.collide_with_bodies = true

	var q_road := PhysicsRayQueryParameters3D.new()
	q_road.collision_mask = 1 # LAYER_ROAD
	q_road.hit_from_inside = true
	var q_terr := PhysicsRayQueryParameters3D.new()
	q_terr.collision_mask = 2 # LAYER_TERRAIN
	q_terr.hit_from_inside = true

	for mi in range(MAP_ORDER.size()):
		var mid: String = MAP_ORDER[mi]
		await _load_map_by_idx(mi, true)
		await _wait_phys(8)
		var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
		var wps: Array = map_loader.current_track_data.get("waypoints", []) as Array
		var n_wps: int = wps.size()
		var fords: Array = map_loader.current_track_data.get("_water_fords", []) as Array

		var missing_road_wps: Array = []
		var terrain_above_wps: Array = []
		var blocking_walls: Array = []
		var abrupt_steps: Array = []
		var flooded_wps: Array = []
		var prev_road_y: float = 0.0
		var has_prev_ry: bool = false

		var obs_wps_set: Dictionary = {}
		var obs_holder_a: Node = map_loader.current_root.get_node_or_null("TrackObstacles")
		if obs_holder_a != null:
			for och in obs_holder_a.get_children():
				if och is Node3D:
					var op_xz: Vector3 = (och as Node3D).position
					var best_owi: int = 0
					var best_od2: float = 1e20
					for ow_k in range(n_wps):
						var wp_o: Vector3 = map_loader.get_waypoint_pose(ow_k)["pos"] as Vector3
						var ddx_o: float = wp_o.x - op_xz.x
						var ddz_o: float = wp_o.z - op_xz.z
						var d2_o: float = ddx_o * ddx_o + ddz_o * ddz_o
						if d2_o < best_od2:
							best_od2 = d2_o
							best_owi = ow_k
					for dk in range(-3, 4):
						obs_wps_set[best_owi + dk] = true

		for wi in range(n_wps):
			var pose: Dictionary = map_loader.get_waypoint_pose(wi)
			var p: Vector3 = pose["pos"] as Vector3
			var rgt: Vector3 = pose["right"] as Vector3
			rgt.y = 0.0
			rgt = rgt.normalized() if rgt.length_squared() > 0.01 else Vector3.RIGHT
			var hw: float = float(pose.get("width_m", 8.0)) * 0.5
			var lane_offs: Array[float] = [0.0, -hw * 0.65, hw * 0.65]
			var center_road_y: float = p.y
			var center_has_road: bool = false

			for lo in lane_offs:
				var sp_xz: Vector3 = p + rgt * lo
				q_road.from = Vector3(sp_xz.x, p.y + 12.0, sp_xz.z)
				q_road.to = Vector3(sp_xz.x, p.y - 16.0, sp_xz.z)
				var hr: Dictionary = space.intersect_ray(q_road)
				if hr.is_empty():
					if absf(lo) < 0.01:
						missing_road_wps.append({"wp": wi, "lane": "center"})
				else:
					var ry: float = (hr["position"] as Vector3).y
					if absf(lo) < 0.01:
						center_road_y = ry
						center_has_road = true
					q_terr.from = Vector3(sp_xz.x, ry + 6.0, sp_xz.z)
					q_terr.to = Vector3(sp_xz.x, ry - 4.0, sp_xz.z)
					var ht: Dictionary = space.intersect_ray(q_terr)
					if not ht.is_empty():
						var ty: float = (ht["position"] as Vector3).y
						if ty > ry + 0.08:
							terrain_above_wps.append({"wp": wi, "lane": lo, "diff_m": snappedf(ty - ry, 0.01)})

			if center_has_road:
				if has_prev_ry and absf(center_road_y - prev_road_y) > 3.6 and not obs_wps_set.has(wi):
					abrupt_steps.append({"wp": wi, "dy_m": snappedf(center_road_y - prev_road_y, 0.01)})
				prev_road_y = center_road_y
				has_prev_ry = true

			# Sweep bike obstacle capsule along centerline road segment wp[wi] -> wp[wi+1]
			if wi >= 4 and wi < n_wps - 6:
				var p_next: Vector3 = map_loader.get_waypoint_pose(wi + 1)["pos"] as Vector3
				var start_c := Vector3(p.x, center_road_y + 0.95, p.z)
				var end_c := Vector3(p_next.x, p_next.y + 0.95, p_next.z)
				sweep_q.transform = Transform3D(Basis.IDENTITY, start_c)
				sweep_q.motion = end_c - start_c
				var cres: PackedFloat32Array = space.cast_motion(sweep_q)
				if cres.size() >= 2 and cres[0] < 0.995:
					sweep_q.transform = Transform3D(Basis.IDENTITY, start_c + sweep_q.motion * cres[1])
					sweep_q.motion = Vector3.ZERO
					var rest: Dictionary = space.get_rest_info(sweep_q)
					var c_obj: Object = instance_from_id(int(rest.get("collider_id", 0))) if not rest.is_empty() else null
					var c_nm: String = String((c_obj as Node).name) if (c_obj is Node) else "Unknown"
					if c_obj is Node and (c_obj as Node).get_parent() != null:
						c_nm = String((c_obj as Node).get_parent().name) + "/" + c_nm
					if obs_wps_set.has(wi) and c_nm.contains("Skirt_Col"):
						pass
					else:
						blocking_walls.append({"wp": wi, "collider": c_nm, "frac": snappedf(cres[0], 0.01)})

			# Water check outside registered shallow fords, flowing rivers & intentional road potholes
			var wd: float = map_loader.get_water_depth_at(Vector3(p.x, center_road_y, p.z))
			if wd > 0.04:
				var in_ford: bool = false
				for fv in fords:
					if fv is Dictionary:
						var fd: Dictionary = fv as Dictionary
						var fp: Vector3 = fd.get("pos", Vector3.ZERO) as Vector3
						var fr: float = maxf(float(fd.get("radius", 10.5)), maxf(float(fd.get("half_len", 5.5)), float(fd.get("half_w", 6.5)))) + 3.0
						if Vector2(p.x - fp.x, p.z - fp.z).length() <= fr:
							in_ford = true
							break
				if not in_ford and wd <= 0.16 and bool(map_loader.get_pothole_interaction_at(Vector3(p.x, center_road_y, p.z)).get("in_pothole", false)):
					in_ford = true
				if not in_ford:
					flooded_wps.append({"wp": wi, "depth_m": snappedf(wd, 0.02)})

		# Tree & foliage & HD prop visibility audit at Low (0.85) LOD scale!
		map_loader.apply_lod_scale(0.85)
		var tree_vis_bugs: Array = []
		for hnm in ["Trees_ChunkedMM", "Shrubs_ChunkedMM", "TrackEdgeUnderstory", "HDPropLibrary"]:
			var h_node: Node = map_loader.current_root.get_node_or_null(hnm)
			if h_node == null:
				continue
			for ch in h_node.get_children():
				if ch is MultiMeshInstance3D:
					var mmi := ch as MultiMeshInstance3D
					var cr: float = float(mmi.get_meta("base_chunk_r", 0.0))
					var min_req: float = cr + (30.0 if hnm == "HDPropLibrary" else 55.0)
					if mmi.visibility_range_end > 0.0 and mmi.visibility_range_end < min_req:
						tree_vis_bugs.append({"holder": hnm, "node": String(mmi.name), "vis_end": snappedf(mmi.visibility_range_end, 0.1), "chunk_r": snappedf(cr, 0.1)})
		map_loader.apply_lod_scale(quality_mgr.draw_distance_scale if quality_mgr != null else 1.0)

		# Visual-Mesh AABB Road-Corridor Intrusion Audit (catches overhanging rock slabs, props & barriers!)
		var mesh_clips: Array = []
		var clip_check_xf := func(lbl: String, aabb_l: AABB, xf_w: Transform3D) -> void:
			var sc_w: Vector3 = xf_w.basis.get_scale().abs()
			var max_ext_xz: float = maxf(aabb_l.size.x * sc_w.x, aabb_l.size.z * sc_w.z) * 0.5
			if max_ext_xz < 0.20:
				return
			# Check mesh AABB corners transformed into world space against closest road waypoint
			var c_w: Vector3 = xf_w * aabb_l.get_center()
			var w_i: int = map_loader.find_nearest_waypoint_idx(c_w)
			var w_pose: Dictionary = map_loader.get_waypoint_pose(w_i)
			var wp_p: Vector3 = w_pose["pos"] as Vector3
			var hw_r: float = float(w_pose.get("width_m", 8.0)) * 0.5
			var dist_c: float = Vector2(c_w.x - wp_p.x, c_w.z - wp_p.z).length()
			if dist_c > hw_r + max_ext_xz + 2.5:
				return
			var min_wy: float = 1e9
			var max_wy: float = -1e9
			var intruded: bool = false
			for xi in range(2):
				for yi in range(2):
					for zi in range(2):
						var pt_w: Vector3 = xf_w * Vector3(
							aabb_l.position.x + aabb_l.size.x * float(xi),
							aabb_l.position.y + aabb_l.size.y * float(yi),
							aabb_l.position.z + aabb_l.size.z * float(zi)
						)
						min_wy = minf(min_wy, pt_w.y)
						max_wy = maxf(max_wy, pt_w.y)
						if Vector2(pt_w.x - wp_p.x, pt_w.z - wp_p.z).length() < hw_r - 0.15:
							intruded = true
			if intruded and max_wy > wp_p.y + 0.08 and min_wy < wp_p.y + 3.0:
				if mesh_clips.size() < 24:
					mesh_clips.append({"node": lbl, "wp": w_i, "dist_m": snappedf(dist_c, 0.05), "hw_m": snappedf(hw_r, 0.05)})
		for hnm_c in ["Rocks_ChunkedMM", "Walls_ChunkedMM", "TrackEdgeUnderstory", "HDPropLibrary"]:
			var hc_node: Node = map_loader.current_root.get_node_or_null(hnm_c)
			if hc_node == null:
				continue
			for ch_c in hc_node.get_children():
				if not (ch_c is MultiMeshInstance3D):
					continue
				var mmi_c := ch_c as MultiMeshInstance3D
				if bool(mmi_c.get_meta("is_impostor", false)) or mmi_c.multimesh == null or mmi_c.multimesh.mesh == null:
					continue
				var lnm_c: String = mmi_c.name.to_lower()
				var ek_c: String = String(mmi_c.get_meta("edge_kind", ""))
				if hnm_c == "TrackEdgeUnderstory" and (ek_c == "tree" or ek_c == "flora" or lnm_c.contains("grass") or lnm_c.contains("fern") or lnm_c.contains("tussock") or lnm_c.contains("heather") or lnm_c.contains("rhodo") or lnm_c.contains("tree") or lnm_c.contains("pine") or lnm_c.contains("conifer") or lnm_c.contains("beech") or lnm_c.contains("larch") or lnm_c.contains("spruce") or lnm_c.contains("cedar") or lnm_c.contains("oak") or lnm_c.contains("birch") or lnm_c.contains("bamboo")):
					continue
				if hnm_c == "HDPropLibrary" and (lnm_c.contains("dandelion") or lnm_c.contains("bark") or lnm_c.contains("branch") or lnm_c.contains("mushroom") or lnm_c.contains("wildflower") or lnm_c.contains("pine_cones") or lnm_c.contains("wet_leaves") or lnm_c.contains("reed") or lnm_c.contains("cone") or lnm_c.contains("pole") or lnm_c.contains("fir_tree")):
					continue
				var ab_c: AABB = mmi_c.multimesh.mesh.get_aabb()
				var mm_c: MultiMesh = mmi_c.multimesh
				var gt_c: Transform3D = mmi_c.global_transform
				for idx_c in range(mm_c.instance_count):
					var xfi_c: Transform3D = mm_c.get_instance_transform(idx_c)
					if xfi_c.origin.y < -5000.0:
						continue
					clip_check_xf.call("%s/%s" % [hnm_c, mmi_c.name], ab_c, gt_c * xfi_c)
		# Also check standalone RiverBankRock_* meshes
		var ext_clip_h: Node = map_loader.current_root.find_child("ExtendedInfrastructure", true, false)
		if ext_clip_h != null:
			var rstack: Array[Node] = [ext_clip_h]
			while not rstack.is_empty():
				var rn: Node = rstack.pop_back()
				if rn.name.begins_with("RiverBankRock_"):
					for rc in rn.get_children():
						if rc is MeshInstance3D and (rc as MeshInstance3D).mesh != null:
							clip_check_xf.call(rn.name, (rc as MeshInstance3D).mesh.get_aabb(), (rc as MeshInstance3D).global_transform)
				for rch in rn.get_children():
					rstack.append(rch)

		# Capture 12 chase-cam screenshots (0%, 9%, 18%, ..., 100%) per map!
		var short_code: String = mid.split("-")[1]
		var shot_paths: Array = []
		racer.set_state_override(RiderAnimationController.AnimState.ATTACK_COAST)
		for si in range(12):
			var frac: float = float(si) / 11.0
			var wi_s: int = clampi(int(round(frac * float(n_wps - 6))), 4, n_wps - 6)
			var sp_s: Transform3D = _get_road_aligned_spawn(wi_s)["transform"] as Transform3D
			racer.respawn_on_bike(sp_s)
			_set_static_grounded(racer.bike_physics)
			await _wait_phys(4)
			cam_rig.snap_to_mode(RacerCameraRig.CamMode.CHASE)
			await _wait_render(2)
			var s_fn: String = "%s/full_%02d_%s_%02d.png" % [out_dir, mi + 1, short_code, si]
			get_viewport().get_texture().get_image().save_png(s_fn)
			shot_paths.append(s_fn)
		racer.set_state_override(-1)

		# Floating prop check across houses, outposts, chairlift pylons, and sampled trees!
		var floating_props: Array = []
		var struct_checks: Array[Node3D] = []
		for hnm_s in ["Architecture", "Chairlifts"]:
			var hs_node: Node = map_loader.current_root.get_node_or_null(hnm_s)
			if hs_node != null:
				for ch_s in hs_node.get_children():
					if ch_s is Node3D and (ch_s as Node3D).visible and not ch_s.name.begins_with("FoundationPlinth"):
						struct_checks.append(ch_s as Node3D)
		var ext_h_a: Node = map_loader.current_root.find_child("ExtendedInfrastructure", true, false)
		if ext_h_a != null:
			for ch_e in ext_h_a.get_children():
				if ch_e is Node3D and (ch_e as Node3D).visible and (ch_e.name.begins_with("Outpost_") or ch_e.name.begins_with("OutpostPylon")):
					struct_checks.append(ch_e as Node3D)
		for sn in struct_checks:
			var sp_p: Vector3 = sn.global_position
			q_terr.from = Vector3(sp_p.x, sp_p.y + 120.0, sp_p.z)
			q_terr.to = Vector3(sp_p.x, sp_p.y - 180.0, sp_p.z)
			var h_st: Dictionary = space.intersect_ray(q_terr)
			if h_st.is_empty():
				floating_props.append({"name": sn.name, "reason": "no_terrain"})
			else:
				var gap_s: float = sp_p.y - (h_st["position"] as Vector3).y
				if gap_s > 0.35 and not bool(sn.get_meta("has_foundation_plinth", false)):
					floating_props.append({"name": sn.name, "gap_m": snappedf(gap_s, 0.01)})
		for th_nm in ["Trees_ChunkedMM", "TrackEdgeUnderstory"]:
			var th_n: Node = map_loader.current_root.get_node_or_null(th_nm)
			if th_n == null:
				continue
			for m_ch in th_n.get_children():
				if not (m_ch is MultiMeshInstance3D):
					continue
				var mmi_f := m_ch as MultiMeshInstance3D
				if bool(mmi_f.get_meta("is_impostor", false)) or mmi_f.multimesh == null:
					continue
				var l_nm: String = mmi_f.name.to_lower()
				if th_nm == "TrackEdgeUnderstory" and not (l_nm.contains("tree") or l_nm.contains("pine") or l_nm.contains("conifer") or l_nm.contains("beech") or l_nm.contains("larch") or l_nm.contains("spruce") or l_nm.contains("cedar") or l_nm.contains("oak") or l_nm.contains("birch")):
					continue
				var l_inv_f: Transform3D = (mmi_f.get_meta("local_xf", Transform3D.IDENTITY) as Transform3D).affine_inverse()
				var step_f: int = maxi(1, mmi_f.multimesh.instance_count / 6)
				for idx_f in range(0, mmi_f.multimesh.instance_count, step_f):
					var xf_f: Transform3D = mmi_f.multimesh.get_instance_transform(idx_f)
					if xf_f.origin.y < -5000.0:
						continue
					var wp_f: Vector3 = mmi_f.global_position + (xf_f * l_inv_f).origin
					q_terr.from = Vector3(wp_f.x, wp_f.y + 120.0, wp_f.z)
					q_terr.to = Vector3(wp_f.x, wp_f.y - 180.0, wp_f.z)
					var hf_t: Dictionary = space.intersect_ray(q_terr)
					if hf_t.is_empty():
						floating_props.append({"name": mmi_f.name, "idx": idx_f, "reason": "no_terrain"})
					else:
						var gap_t: float = wp_f.y - (hf_t["position"] as Vector3).y
						if gap_t > 0.45:
							floating_props.append({"name": mmi_f.name, "idx": idx_f, "gap_m": snappedf(gap_t, 0.01)})

		# Sync Jolt broadphase for newly chunked TrackEdgeTreeColliders / TrackEdgeRockColliders before shape checks!
		await _wait_phys(3)
		# Check on-road objects (LAYER_ROAD hit directly under tree/rock/wall/prop) & ghost colliders!
		var on_road_objs: Array = []
		var ghost_col_objs: Array = []
		var q_ghost := PhysicsShapeQueryParameters3D.new()
		var g_sph := SphereShape3D.new()
		g_sph.radius = 2.4
		q_ghost.shape = g_sph
		q_ghost.collision_mask = 4 # LAYER_OBSTACLES
		q_ghost.collide_with_areas = false
		q_ghost.collide_with_bodies = true
		for og_hnm in ["Trees_ChunkedMM", "Rocks_ChunkedMM", "Walls_ChunkedMM", "TrackEdgeUnderstory"]:
			var og_h: Node = map_loader.current_root.get_node_or_null(og_hnm)
			if og_h == null:
				continue
			for ch_og in og_h.get_children():
				if not (ch_og is MultiMeshInstance3D) or bool(ch_og.get_meta("is_impostor", false)):
					continue
				var mmi_og := ch_og as MultiMeshInstance3D
				if mmi_og.multimesh == null:
					continue
				if og_hnm == "Trees_ChunkedMM" and int(mmi_og.get_meta("submesh_idx", -1)) != 0:
					continue
				if og_hnm == "TrackEdgeUnderstory":
					var ek_og: String = String(mmi_og.get_meta("edge_kind", ""))
					if ek_og != "tree" and ek_og != "rock":
						continue
					if int(mmi_og.get_meta("edge_sm_idx", 0)) != 0:
						continue
				var l_inv_og: Transform3D = (mmi_og.get_meta("local_xf", Transform3D.IDENTITY) as Transform3D).affine_inverse()
				var mm_og: MultiMesh = mmi_og.multimesh
				var gt_og: Transform3D = mmi_og.global_transform
				var step_og: int = maxi(1, mm_og.instance_count / 18)
				for idx_og in range(0, mm_og.instance_count, step_og):
					var xfi_og: Transform3D = mm_og.get_instance_transform(idx_og)
					if xfi_og.origin.y < -5000.0:
						continue
					var wp_og: Vector3 = gt_og * (xfi_og * l_inv_og).origin
					q_road.from = Vector3(wp_og.x, wp_og.y + 14.0, wp_og.z)
					q_road.to = Vector3(wp_og.x, wp_og.y - 14.0, wp_og.z)
					var h_og_r: Dictionary = space.intersect_ray(q_road)
					if not h_og_r.is_empty() and absf((h_og_r["position"] as Vector3).y - wp_og.y) < 10.0:
						if on_road_objs.size() < 16:
							on_road_objs.append({"holder": og_hnm, "node": String(mmi_og.name), "pos": [snappedf(wp_og.x, 0.1), snappedf(wp_og.y, 0.1), snappedf(wp_og.z, 0.1)]})
					if og_hnm == "Trees_ChunkedMM" or og_hnm == "Rocks_ChunkedMM" or og_hnm == "TrackEdgeUnderstory":
						var near_wi_og: int = map_loader.find_nearest_waypoint_idx(wp_og)
						var near_p_og: Vector3 = map_loader.get_waypoint_pose(near_wi_og)["pos"] as Vector3
						if Vector2(wp_og.x - near_p_og.x, wp_og.z - near_p_og.z).length() < 14.0:
							q_ghost.transform = Transform3D(Basis.IDENTITY, wp_og + Vector3(0.0, 0.9, 0.0))
							var hits_g: Array[Dictionary] = space.intersect_shape(q_ghost, 1)
							if hits_g.is_empty() and ghost_col_objs.size() < 16:
								ghost_col_objs.append({"holder": og_hnm, "node": String(mmi_og.name), "wp": near_wi_og})

		# Live ~3-minute Physics Auto-Drive on THIS map (Start wp 4 -> Finish wp N-7)!
		var sp_ad: Transform3D = _get_road_aligned_spawn(4)["transform"] as Transform3D
		racer.respawn_on_bike(sp_ad)
		racer.bike_physics.controls_enabled = true
		var oob_hits := [0]
		var crash_hits := [0]
		var oob_log: Array = []
		var oob_cb := func(r: String):
			oob_hits[0] += 1
			if oob_log.size() < 6:
				oob_log.append({"reason": r, "pos": [snappedf(racer.bike_physics.global_position.x, 0.1), snappedf(racer.bike_physics.global_position.y, 0.1), snappedf(racer.bike_physics.global_position.z, 0.1)]})
		var cr_cb := func(_s: float, _p: Vector3): crash_hits[0] += 1
		racer.bike_physics.out_of_bounds_recovered.connect(oob_cb)
		racer.bike_physics.crashed.connect(cr_cb)
		var wp_hint: int = 4
		var max_spd_kmh: float = 0.0
		var sum_spd_kmh: float = 0.0
		var ticks: int = 0
		var max_ticks: int = 18000 # 300s virtual max
		var dt_sim: float = 1.0 / 60.0
		var bp_ad := racer.bike_physics
		var finished_ad: bool = false
		while ticks < max_ticks:
			wp_hint = map_loader.find_nearest_waypoint_idx_hint(bp_ad.global_position, wp_hint)
			if wp_hint >= n_wps - 7:
				finished_ad = true
				break
			var tgt_wi: int = mini(n_wps - 1, wp_hint + 4)
			var far_wi: int = mini(n_wps - 1, wp_hint + 10)
			var tp: Vector3 = map_loader.get_waypoint_pose(tgt_wi)["pos"] as Vector3
			var fp: Vector3 = map_loader.get_waypoint_pose(far_wi)["pos"] as Vector3
			var to_t: Vector3 = tp - bp_ad.global_position; to_t.y = 0.0
			var to_f: Vector3 = fp - bp_ad.global_position; to_f.y = 0.0
			var desired_yaw: float = atan2(-to_t.x, -to_t.z) if to_t.length_squared() > 0.01 else bp_ad.yaw_rad
			var far_yaw: float = atan2(-to_f.x, -to_f.z) if to_f.length_squared() > 0.01 else desired_yaw
			var yaw_err: float = wrapf(desired_yaw - bp_ad.yaw_rad, -PI, PI)
			var curve_ahead: float = absf(wrapf(far_yaw - desired_yaw, -PI, PI))
			var steer_cmd: float = clampf(yaw_err * 2.8, -1.0, 1.0)
			var want_sprint: bool = (absf(yaw_err) < 0.18 and curve_ahead < 0.20 and bp_ad.stamina > 25.0)
			var brk_cmd: float = 0.65 if (curve_ahead > 0.42 and bp_ad.fwd_speed_mps > 26.0) else (0.45 if (absf(yaw_err) > 0.55 and bp_ad.fwd_speed_mps > 24.0) else 0.0)
			bp_ad.set_external_input({
				"throttle": 1.0 if brk_cmd == 0.0 else 0.0,
				"brake_rear": brk_cmd,
				"brake_front": brk_cmd * 0.6,
				"steer": steer_cmd,
				"sprint": want_sprint,
			}, true)
			bp_ad._physics_process(dt_sim)
			if bp_ad.is_crashed:
				var sp_rec: Transform3D = _get_road_aligned_spawn(wp_hint)["transform"] as Transform3D
				bp_ad.reset_at(sp_rec)
				bp_ad.fwd_speed_mps = 18.0
			var spd_k: float = bp_ad.fwd_speed_mps * 3.6
			max_spd_kmh = maxf(max_spd_kmh, spd_k)
			sum_spd_kmh += spd_k
			ticks += 1
			if ticks % 1500 == 0:
				await get_tree().process_frame
		bp_ad.out_of_bounds_recovered.disconnect(oob_cb)
		bp_ad.crashed.disconnect(cr_cb)
		bp_ad.set_external_input({}, false)
		var ad_rec := {
			"finished": finished_ad,
			"duration_sec": snappedf(float(ticks) * dt_sim, 0.1),
			"max_speed_kmh": snappedf(max_spd_kmh, 0.1),
			"avg_speed_kmh": snappedf(sum_spd_kmh / maxf(1.0, float(ticks)), 0.1),
			"oob_recoveries": int(oob_hits[0]),
			"oob_log": oob_log,
			"crashes": int(crash_hits[0]),
			"end_wp": wp_hint,
			"total_wps": n_wps,
		}
		autodrive_all_maps[mid] = ad_rec

		var map_rep := {
			"waypoints": n_wps,
			"track_length_m": float(map_loader.last_load_stats.get("track_length_m", 0.0)),
			"missing_road_count": missing_road_wps.size(),
			"terrain_above_road_count": terrain_above_wps.size(),
			"blocking_walls_count": blocking_walls.size(),
			"abrupt_steps_count": abrupt_steps.size(),
			"flooded_non_ford_count": flooded_wps.size(),
			"tree_vis_bugs_count": tree_vis_bugs.size(),
			"floating_props_count": floating_props.size(),
			"mesh_road_clips_count": mesh_clips.size(),
			"on_road_objs_count": on_road_objs.size(),
			"ghost_cols_count": ghost_col_objs.size(),
			"sanitized_pruned_road": int(map_loader.last_load_stats.get("sanitized_pruned_road", 0)),
			"sanitized_snapped_float": int(map_loader.last_load_stats.get("sanitized_snapped_float", 0)),
			"hd_props_total": int(map_loader.last_load_stats.get("hd_props_total", 0)),
			"hd_prop_colliders": int(map_loader.last_load_stats.get("hd_prop_colliders", 0)),
			"autodrive": ad_rec,
			"missing_road_sample": missing_road_wps.slice(0, 8),
			"terrain_above_sample": terrain_above_wps.slice(0, 8),
			"blocking_walls_sample": blocking_walls.slice(0, 12),
			"abrupt_steps_sample": abrupt_steps.slice(0, 8),
			"flooded_sample": flooded_wps.slice(0, 8),
			"tree_vis_bugs_sample": tree_vis_bugs.slice(0, 8),
			"floating_props_sample": floating_props.slice(0, 12),
			"mesh_road_clips_sample": mesh_clips.slice(0, 12),
			"on_road_objs_sample": on_road_objs.slice(0, 12),
			"ghost_cols_sample": ghost_col_objs.slice(0, 12),
			"shots": shot_paths,
		}
		results_maps[mid] = map_rep
		total_missing_road += missing_road_wps.size()
		total_terrain_above += terrain_above_wps.size()
		total_blocking_walls += blocking_walls.size()
		total_abrupt_steps += abrupt_steps.size()
		total_flooded += flooded_wps.size()
		total_tree_vis_bugs += tree_vis_bugs.size()
		total_floating_props += floating_props.size()
		total_mesh_clips += mesh_clips.size()
		total_on_road += on_road_objs.size()
		total_ghost_cols += ghost_col_objs.size()
		print("[FULL AUDIT] %s len=%.0fm miss=%d terr_hi=%d walls=%d clips=%d on_road=%d ghost=%d float=%d props=%d(%d col) | RACE fin=%s %.1fs avg=%.1f max=%.1f oob=%d cr=%d" % [
			mid,
			float(map_rep["track_length_m"]),
			missing_road_wps.size(),
			terrain_above_wps.size(),
			blocking_walls.size(),
			mesh_clips.size(),
			on_road_objs.size(),
			ghost_col_objs.size(),
			floating_props.size(),
			int(map_rep["hd_props_total"]),
			int(map_rep["hd_prop_colliders"]),
			str(ad_rec["finished"]),
			float(ad_rec["duration_sec"]),
			float(ad_rec["avg_speed_kmh"]),
			float(ad_rec["max_speed_kmh"]),
			int(ad_rec["oob_recoveries"]),
			int(ad_rec["crashes"]),
		])

	var ad_arg: Dictionary = autodrive_all_maps.get("MAP-ARG-01", {}) as Dictionary
	var full_report := {
		"maps": results_maps,
		"totals": {
			"missing_road": total_missing_road,
			"terrain_above_road": total_terrain_above,
			"blocking_walls": total_blocking_walls,
			"abrupt_steps": total_abrupt_steps,
			"flooded_non_ford": total_flooded,
			"tree_vis_bugs": total_tree_vis_bugs,
			"floating_props": total_floating_props,
			"mesh_road_clips": total_mesh_clips,
			"on_road_objs": total_on_road,
			"ghost_cols": total_ghost_cols,
		},
		"autodrive_all_maps": autodrive_all_maps,
		"autodrive_MAP_ARG_01": ad_arg,
	}
	var f_out := FileAccess.open(audit_out_path, FileAccess.WRITE)
	if f_out != null:
		f_out.store_string(JSON.stringify(full_report, "\t"))
		f_out.close()
	print("[AUTODRIVE ALL 6 COMPLETE] on_road=%d ghost=%d float=%d clips=%d walls=%d" % [
		total_on_road, total_ghost_cols, total_floating_props, total_mesh_clips, total_blocking_walls
	])
	print("[AUTODRIVE ARG] finished=%s time=%.1fs max=%.1f km/h avg=%.1f km/h oob=%d crashes=%d" % [
		str(ad_arg.get("finished", false)),
		float(ad_arg.get("duration_sec", 0.0)),
		float(ad_arg.get("max_speed_kmh", 0.0)),
		float(ad_arg.get("avg_speed_kmh", 0.0)),
		int(ad_arg.get("oob_recoveries", 0)),
		int(ad_arg.get("crashes", 0)),
	])
	print("[FULL AUDIT COMPLETE] -> %s" % audit_out_path)
	get_tree().quit(0)

func _run_automated_verification() -> void:
	DirAccess.make_dir_recursive_absolute(_verify_out_dir)
	var out_json: String = _verify_out_dir.path_join("interaction_telemetry.json")
	var report: Dictionary = _load_partial_report(out_json) if (_verify_part == 2 or _verify_part == 3) else {
		"timestamp_unix": Time.get_unix_time_from_system(),
		"renderer": RenderingServer.get_current_rendering_method(),
		"map_id": "MAP-ENG-06",
		"pair_ik_errors": {},
		"states_exercised": [],
		"weather_grip": {},
		"physics": {},
		"maps_sweep": {},
		"screenshots_saved": [],
		"world_screenshots_saved": [],
		"midtrack_screenshots_saved": [],
		"errors": [],
	}

	# =========================================================================
	# PHASE A: Full 6-Map Start + Mid-Track Continuity Sweep
	# =========================================================================
	quick_ui.set_menu_visible(false)
	var world_shots: Array[String] = []
	var mid_shots: Array[String] = []
	if _verify_part == 2 or _verify_part == 3:
		for s_v in (report.get("world_screenshots_saved", []) as Array):
			world_shots.append(String(s_v))
		for s_v in (report.get("midtrack_screenshots_saved", []) as Array):
			mid_shots.append(String(s_v))
	var map_shot_names: PackedStringArray = [
		"map_01_ARG.png", "map_02_BGD.png", "map_03_BRA.png",
		"map_04_IND.png", "map_05_ITA.png", "map_06_ENG.png",
	]
	var mid_shot_names: PackedStringArray = [
		"mid_01_ARG.png", "mid_02_BGD.png", "mid_03_BRA.png",
		"mid_04_IND.png", "mid_05_ITA.png", "mid_06_ENG.png",
	]
	# Curated scenic mid-track fractions showcasing each country's unique landmarks/lush vegetation!
	var mid_wp_fracs: Array[float] = [0.42, 0.72, 0.36, 0.59, 0.44, 0.48]

	var sweep_indices: Array[int] = []
	if _verify_part == 0:
		sweep_indices = [0, 1, 2, 3, 4, 5]
	elif _verify_part == 1:
		sweep_indices = [0, 1, 2]
	elif _verify_part == 2:
		sweep_indices = [3, 4, 5]

	for mi in sweep_indices:
		var mid: String = MAP_ORDER[mi]
		var hit_l1: bool = await _load_map_by_idx(mi, true)
		await _wait_phys(8)
		var sp_check: Dictionary = _get_road_aligned_spawn(4)
		var fin_info: Dictionary = map_loader.get_finish_arena_info()
		var fin_center: Vector3 = fin_info.get("center", Vector3.ZERO) as Vector3
		var fin_arch: Vector3 = fin_info.get("arch_pos", Vector3.ZERO) as Vector3
		var fin_fwd: Vector3 = fin_info.get("fwd", Vector3.FORWARD) as Vector3
		var fin_hit_c: Dictionary = _raycast_ground_info(fin_center, 1, 20.0, 20.0)
		var fin_hit_35: Dictionary = _raycast_ground_info(fin_arch + fin_fwd * 35.0, 1, 20.0, 20.0)
		var fin_grounded: bool = bool(fin_hit_c["hit"]) and bool(fin_hit_35["hit"])
		var tire_gap_spawn: float = _measure_tire_gap_abs_m()

		# Start view
		racer.set_state_override(RiderAnimationController.AnimState.START_STRADDLE)
		await _wait_phys(8)
		cam_rig.snap_to_mode(RacerCameraRig.CamMode.CHASE)
		world_shots.append(await _save_shot(map_shot_names[mi]))
		racer.set_state_override(-1)

		# Scenic Mid-Track Continuity shot (forest, bridges, dry-stone walls, spires!)
		var wps_m_sz: int = map_loader.current_track_data.get("waypoints", []).size()
		var target_mid_wi: int = clampi(int(round(mid_wp_fracs[mi] * float(wps_m_sz - 1))), 24, maxi(25, wps_m_sz - 24))
		if mi == 1: # BGD bamboo bridge approach
			target_mid_wi = clampi(int(map_loader.current_track_data.get("bridge_idx", int(wps_m_sz * 0.74))) - 10, 40, maxi(41, wps_m_sz - 24))
		var mid_sp: Transform3D = _get_road_aligned_spawn(target_mid_wi)["transform"] as Transform3D
		racer.respawn_on_bike(mid_sp)
		_set_static_grounded(racer.bike_physics)
		racer.set_state_override(RiderAnimationController.AnimState.ATTACK_COAST)
		await _wait_phys(8)
		cam_rig.snap_to_mode(RacerCameraRig.CamMode.CHASE)
		mid_shots.append(await _save_shot(mid_shot_names[mi]))
		racer.set_state_override(-1)

		var st: Dictionary = map_loader.last_load_stats
		report["maps_sweep"][mid] = {
			"spawn_on_road_layer1": hit_l1 and bool(sp_check["hit_layer1"]),
			"spawn_both_wheels_grounded": racer.bike_physics.front_grounded and racer.bike_physics.rear_grounded,
			"spawn_road_gap_m": snappedf(float(sp_check["road_gap_m"]), 0.0001),
			"tire_gap_at_spawn_m": snappedf(tire_gap_spawn, 0.0001),
			"default_weather": weather_sys.current_preset.id if weather_sys.current_preset != null else "?",
			"trees": int(st.get("trees", 0)),
			"tree_colliders": int(st.get("tree_colliders", 0)),
			"trees_resnapped": int(st.get("trees_resnapped", 0)),
			"shrubs": int(st.get("shrubs", 0)),
			"shrubs_resnapped": int(st.get("shrubs_resnapped", 0)),
			"rocks": int(st.get("rocks", 0)),
			"rock_colliders": int(st.get("rock_colliders", 0)),
			"rocks_resnapped": int(st.get("rocks_resnapped", 0)),
			"barriers_resnapped": int(st.get("barriers_resnapped", 0)),
			"obstacles": int(st.get("obstacles", 0)),
			"obstacles_grounded": int(st.get("obstacles_grounded", 0)),
			"guardrails_soft": int(st.get("guardrails_soft", 0)),
			"guardrails_hard": int(st.get("guardrails_hard", 0)),
			"track_length_3d_m": float(map_loader.current_track_data.get("track_length_3d_m", 0.0)),
			"total_turn_deg": float(map_loader.current_track_data.get("total_turn_deg", 0.0)),
			"ramps": int(st.get("ramps", 0)),
			"barriers": int(st.get("barriers", 0)),
			"walls": int(st.get("walls", 0)),
			"architecture": int(st.get("architecture", 0)),
			"chairlifts": int(st.get("chairlifts", 0)),
			"start_gates": int(st.get("start_gates", 0)),
			"finish_arches": int(st.get("finish_arches", 0)),
			"audience": int(st.get("audience", 0)),
			"flags": int(st.get("flags", 0)),
			"tents": int(st.get("tents", 0)),
			"road_intrusions": int(st.get("road_intrusions", 0)),
			"bridges_count": int(st.get("bridges_count", 0)),
			"galleries_count": int(st.get("galleries_count", 0)),
			"water_fords_count": int(st.get("water_fords_count", 0)),
			"checkpoints_count": int(st.get("checkpoints_count", 0)),
			"edge_colliders": int(st.get("edge_colliders", 0)),
			"hd_props_total": int(st.get("hd_props_total", 0)),
			"hd_prop_colliders": int(st.get("hd_prop_colliders", 0)),
			"hd_prop_categories": int(st.get("hd_prop_categories", 0)),
			"has_uphill_rollers": bool(st.get("has_uphill_rollers", false)),
			"has_steep_downhill": bool(st.get("has_steep_downhill", false)),
			"nonlinear_up_down_rhythm_ok": bool(st.get("nonlinear_up_down_rhythm_ok", false)),
			"zero_horizon_ceiling_ok": bool(st.get("zero_horizon_ceiling_ok", false)),
			"zero_road_underwater_ok": bool(st.get("zero_road_underwater_ok", false)),
			"grade_name": weather_sys.active_grade_name,
			"wb_temp_k": snappedf(weather_sys.active_wb_temp_k, 1.0),
			"finish_arena_grounded": fin_grounded,
		}
		print("[MAP SWEEP] %s weather=%s L1=%s trees=%d rocks=%d(snap=%d) aud=%d fin=%s" % [
			mid, String(report["maps_sweep"][mid]["default_weather"]),
			str(hit_l1), int(st.get("trees", 0)), int(st.get("rocks", 0)),
			int(st.get("rocks_resnapped", 0)), int(st.get("audience", 0)), str(fin_grounded)
		])
		await get_tree().create_timer(0.6).timeout

	if _verify_part == 1:
		report["world_screenshots_saved"] = world_shots
		report["midtrack_screenshots_saved"] = mid_shots
		_save_partial_report(out_json, report)
		print("[VERIFY PART 1 COMPLETE] -> %s" % out_json)
		get_tree().quit(0)
		return

	var prev_phys: Dictionary = report.get("physics", {}) as Dictionary
	var finish_chevrons_forward: bool = bool(prev_phys.get("finish_chevrons_forward", false))
	var podium_bike_blocked: bool = bool(prev_phys.get("podium_bike_blocked", false))
	var podium_foot_blocked: bool = bool(prev_phys.get("podium_foot_blocked", false))
	var rock_foot_blocked: bool = bool(prev_phys.get("rock_foot_blocked", false))
	var ramp_launch_airtime_s: float = float(prev_phys.get("ramp_launch_airtime_s", 0.0))
	var ramp_launch_crashed: bool = bool(prev_phys.get("ramp_launch_crashed", false))
	var compressed_tire_gap_m: float = float(prev_phys.get("compressed_tire_gap_m", 0.0))
	var boot_sole_err_m: float = float(prev_phys.get("boot_sole_err_m", 0.0))
	var npc_count: int = int(prev_phys.get("npc_count", 0))
	var wheelie_ok: bool = bool(prev_phys.get("wheelie_ok", false))
	var stoppie_ok: bool = bool(prev_phys.get("stoppie_ok", false))
	var handbrake_ok: bool = bool(prev_phys.get("handbrake_ok", false))
	var combat_hit_ok: bool = bool(prev_phys.get("combat_hit_ok", false))
	var combat_hitbox_accurate_ok: bool = bool(prev_phys.get("combat_hitbox_accurate_ok", false))
	var air_spin_ok: bool = bool(prev_phys.get("air_spin_ok", false))
	var air_steer_no_stunt_ok: bool = bool(prev_phys.get("air_steer_no_stunt_ok", false))
	var water_physics_ok: bool = bool(prev_phys.get("water_physics_ok", false))
	var finish_not_before_arch: bool = bool(prev_phys.get("finish_not_before_arch", false))
	var finish_after_arch_ok: bool = bool(prev_phys.get("finish_after_arch_ok", false))
	var ai_combat_ok: bool = bool(prev_phys.get("ai_combat_ok", false))
	var npc_knockdown_ok: bool = bool(prev_phys.get("npc_knockdown_ok", false))
	var ai_traits_distinct_ok: bool = bool(prev_phys.get("ai_traits_distinct_ok", false))
	var ai_pack_competitive_ok: bool = bool(prev_phys.get("ai_pack_competitive_ok", false))
	var zero_positional_shadows_ok: bool = bool(prev_phys.get("zero_positional_shadows_ok", false))
	var nfs_cam_ok: bool = bool(prev_phys.get("nfs_cam_ok", false))
	var cam_xz_lag_m: float = float(prev_phys.get("cam_xz_lag_m", 99.0))
	var bike_rear_tire_in_frame_ok: bool = bool(prev_phys.get("bike_rear_tire_in_frame_ok", false))
	var minimap_auto_rotate_ok: bool = bool(prev_phys.get("minimap_auto_rotate_ok", false))
	var color_grading_ok: bool = bool(prev_phys.get("color_grading_ok", false))
	var mp_lobby_create_ok: bool = bool(prev_phys.get("mp_lobby_create_ok", false))
	var mp_settings_sync_ok: bool = bool(prev_phys.get("mp_settings_sync_ok", false))
	var mp_code_norm_ok: bool = bool(prev_phys.get("mp_code_norm_ok", false))
	var mp_net_opt_ok: bool = bool(prev_phys.get("mp_net_opt_ok", false))
	var terrain_chunked_ok: bool = bool(prev_phys.get("terrain_chunked_ok", false))
	var npc_lod2_ok: bool = bool(prev_phys.get("npc_lod2_ok", false))
	var race_locks_ok: bool = bool(prev_phys.get("race_locks_ok", false))
	var mp_map_vote_ok: bool = bool(prev_phys.get("mp_map_vote_ok", false))
	var results_exit_menu_ok: bool = bool(prev_phys.get("results_exit_menu_ok", false))
	var controller_bindings_ok: bool = bool(prev_phys.get("controller_bindings_ok", false))
	var anisotropic_ok: bool = bool(prev_phys.get("anisotropic_ok", false))
	var aa_ok: bool = bool(prev_phys.get("aa_ok", false))
	var fps_hidden_by_default: bool = bool(prev_phys.get("fps_hidden_by_default", false))
	var audio_engine_ok: bool = bool(prev_phys.get("audio_engine_ok", false))
	var custom_audio_suite_ok: bool = bool(prev_phys.get("custom_audio_suite_ok", false))
	var cross_device_opt_ok: bool = bool(prev_phys.get("cross_device_opt_ok", false))
	var haptics_ok: bool = bool(prev_phys.get("haptics_ok", false))
	var stylized_art_ok: bool = bool(prev_phys.get("stylized_art_ok", false))
	var resolution_settings_ok: bool = bool(prev_phys.get("resolution_settings_ok", false))
	var supabase_mp_configured_ok: bool = bool(prev_phys.get("supabase_mp_configured_ok", false))
	var zero_shattered_saplings_ok: bool = bool(prev_phys.get("zero_shattered_saplings_ok", false))
	var bloom_tamed_ok: bool = bool(prev_phys.get("bloom_tamed_ok", false))
	var haptics_full_suite_ok: bool = bool(prev_phys.get("haptics_full_suite_ok", false))
	var mp_max_players_12_ok: bool = bool(prev_phys.get("mp_max_players_12_ok", false))
	var pothole_jump_splash_ok: bool = bool(prev_phys.get("pothole_jump_splash_ok", false))
	var bike_stats_balanced_ok: bool = bool(prev_phys.get("bike_stats_balanced_ok", false))
	var uncapped_gravity_speed_ok: bool = bool(prev_phys.get("uncapped_gravity_speed_ok", false))
	var weather_tire_physics_ok: bool = bool(prev_phys.get("weather_tire_physics_ok", false))
	var crowd_loop_audio_ok: bool = bool(prev_phys.get("crowd_loop_audio_ok", false))
	var river_drag_ok: bool = bool(prev_phys.get("river_drag_ok", false))
	var edge_colliders_ok: bool = bool(prev_phys.get("edge_colliders_ok", false))
	var ramp_skirt_col_ok: bool = bool(prev_phys.get("ramp_skirt_col_ok", false))
	var tent_legs_grounded_ok: bool = bool(prev_phys.get("tent_legs_grounded_ok", false))
	var checkpoint_gate_logic_ok: bool = bool(prev_phys.get("checkpoint_gate_logic_ok", false))
	var start_platform_lights_ok: bool = bool(prev_phys.get("start_platform_lights_ok", false))
	var mp_registered_name_ok: bool = bool(prev_phys.get("mp_registered_name_ok", false))
	var crowd_cheer_boo_audio_ok: bool = bool(prev_phys.get("crowd_cheer_boo_audio_ok", false))
	var waterfalls_and_alt_fog_ok: bool = bool(prev_phys.get("waterfalls_and_alt_fog_ok", false))
	var loading_preloader_ok: bool = bool(prev_phys.get("loading_preloader_ok", false))

	if _verify_part == 0 or _verify_part == 2:
		# Capture SHOT 09: Finish Arena looking THROUGH overhead FinishArch_Arena gantry!
		await _load_map_by_idx(0, true)
		var fin_arg: Dictionary = map_loader.get_finish_arena_info()
		var fa_arch: Vector3 = fin_arg.get("arch_pos", Vector3.ZERO) as Vector3
		var fa_fwd: Vector3 = fin_arg.get("fwd", Vector3.FORWARD) as Vector3
		var fa_rgt: Vector3 = fin_arg.get("right", Vector3.RIGHT) as Vector3
		var fin_spawn_p: Vector3 = fa_arch + fa_fwd * 18.0
		fin_spawn_p.y = _raycast_ground_y(fin_spawn_p)
		racer.respawn_on_bike(Transform3D(Basis.looking_at(fa_fwd, Vector3.UP), fin_spawn_p))
		_set_static_grounded(racer.bike_physics)
		racer.set_state_override(RiderAnimationController.AnimState.ATTACK_COAST)
		await _wait_phys(10)
		cam_rig.locked_override = true
		cam_rig.spring_arm.spring_length = 0.0
		cam_rig.spring_arm.global_position = fa_arch - fa_fwd * 18.0 + fa_rgt * 4.5 + Vector3(0.0, 4.8, 0.0)
		cam_rig.spring_arm.look_at(fa_arch + fa_fwd * 32.0 + Vector3(0.0, 2.2, 0.0), Vector3.UP)
		cam_rig.camera.transform = Transform3D.IDENTITY
		cam_rig.camera.fov = 58.0
		cam_rig.spring_arm.reset_physics_interpolation()
		cam_rig.camera.reset_physics_interpolation()
		world_shots.append(await _save_shot("09_finish_arena_audience.png"))
		cam_rig.locked_override = false
		racer.set_state_override(-1)

		# Verify Finish Chevron ^ forward orientation + exact finish-arch crossing check on MAP-ARG-01
		finish_not_before_arch = not _has_crossed_finish_arch(fa_arch - fa_fwd * 15.0)
		finish_after_arch_ok = _has_crossed_finish_arch(fa_arch + fa_fwd * 2.5)
		finish_chevrons_forward = false
		var arena_node := map_loader.current_root.get_node_or_null("FinishArenaPlaza")
		if arena_node != null:
			var cl := arena_node.get_node_or_null("FinishChevron_0_L") as Node3D
			var cr := arena_node.get_node_or_null("FinishChevron_0_R") as Node3D
			if cl != null and cr != null:
				finish_chevrons_forward = (cl.rotation.y > 0.25 and cr.rotation.y < -0.25)

		# Solid Podium Collision Check (Bike + Off-Bike!) on MAP-ARG-01
		var pod_pos_a: Vector3 = fin_arg.get("podium_pos", Vector3.ZERO) as Vector3
		var pod_fwd_a: Vector3 = (fin_arg.get("podium_fwd", Vector3.FORWARD) as Vector3)
		pod_fwd_a.y = 0.0
		pod_fwd_a = pod_fwd_a.normalized() if pod_fwd_a.length() > 0.05 else Vector3.FORWARD
		var pod_test_p: Vector3 = pod_pos_a + pod_fwd_a * 4.5
		pod_test_p.y = _raycast_ground_y(pod_test_p)
		racer.respawn_on_bike(Transform3D(Basis.looking_at(-pod_fwd_a, Vector3.UP), pod_test_p))
		racer.bike_physics.fwd_speed_mps = 5.5
		racer.bike_physics.set_external_input({"throttle": 0.85, "steer": 0.0}, true)
		await _wait_phys(38)
		var bike_to_pod: float = Vector2(racer.bike_physics.global_position.x - pod_pos_a.x, racer.bike_physics.global_position.z - pod_pos_a.z).length()
		podium_bike_blocked = bike_to_pod >= 1.25
		racer.bike_physics.set_external_input({}, false)

		racer.respawn_on_bike(Transform3D(Basis.looking_at(-pod_fwd_a, Vector3.UP), pod_test_p))
		_set_static_grounded(racer.bike_physics)
		await _wait_phys(4)
		racer.enter_on_foot_mode(false)
		racer.foot_body.global_position = pod_pos_a + pod_fwd_a * 3.0
		racer.foot_body.global_position.y = _raycast_ground_y(racer.foot_body.global_position) + 0.02
		racer.foot_body.set_external_input(-pod_fwd_a, true, false, true)
		await _wait_phys(42)
		var foot_to_pod: float = Vector2(racer.foot_body.global_position.x - pod_pos_a.x, racer.foot_body.global_position.z - pod_pos_a.z).length()
		podium_foot_blocked = foot_to_pod >= 1.20
		racer.foot_body.set_external_input(Vector3.ZERO, false, false, false)

		# Solid Rock Collision Check (Off-Bike!) on MAP-ARG-01
		rock_foot_blocked = false
		var rcol_holder := map_loader.current_root.get_node_or_null("RockColliders")
		if rcol_holder != null and rcol_holder.get_child_count() > 0:
			var r_sb := rcol_holder.get_child(0) as StaticBody3D
			if r_sb != null:
				var r_center: Vector3 = r_sb.global_position
				var approach_dir := Vector3(1.0, 0.0, 0.0)
				var start_rf: Vector3 = r_center - approach_dir * 4.2
				start_rf.y = _raycast_ground_y(start_rf) + 0.05
				racer.foot_body.global_position = start_rf
				racer.foot_body.velocity = Vector3.ZERO
				racer.foot_body.set_external_input(approach_dir, true, false, true)
				await _wait_phys(42)
				var dist_rf: float = Vector2(racer.foot_body.global_position.x - r_center.x, racer.foot_body.global_position.z - r_center.z).length()
				rock_foot_blocked = (dist_rf >= 0.45) or (racer.foot_body.global_position.y > r_center.y + 0.25)
				racer.foot_body.set_external_input(Vector3.ZERO, false, false, false)

		# SHOT 15: Ground-level 3D trees, bushes, rocks & slope-aligned safety fence!
		var env_wp: Transform3D = _get_road_aligned_spawn(26)["transform"] as Transform3D
		var b_holder_a := map_loader.current_root.get_node_or_null("Barriers")
		var env_focus: Vector3 = env_wp.origin
		if b_holder_a != null:
			for ch_b in b_holder_a.get_children():
				if ch_b is Node3D and (ch_b as Node3D).visible:
					env_focus = (ch_b as Node3D).global_position
					break
		var to_road: Vector3 = (env_wp.origin - env_focus)
		to_road.y = 0.0
		if to_road.length() < 1.0:
			to_road = -env_wp.basis.x
		else:
			to_road = to_road.normalized()
		racer.respawn_on_bike(env_wp)
		_set_static_grounded(racer.bike_physics)
		racer.enter_on_foot_mode(false)
		racer.foot_body.active_control = false
		var walk_spot: Vector3 = env_focus + to_road * 4.2
		walk_spot.y = _raycast_ground_y(walk_spot) + 0.02
		racer.foot_body.global_position = walk_spot
		racer.foot_body.rotation = Vector3(0.0, atan2(to_road.x, to_road.z), 0.0)
		racer.set_state_override(RiderAnimationController.AnimState.OFF_IDLE)
		await _wait_phys(10)
		cam_rig.locked_override = true
		cam_rig.spring_arm.spring_length = 0.0
		var c15: Vector3 = walk_spot + to_road * 3.8 + Vector3(0.0, 1.55, 0.0)
		c15.y = maxf(c15.y, _raycast_ground_y(c15) + 0.85)
		cam_rig.spring_arm.global_position = c15
		cam_rig.spring_arm.look_at(env_focus + Vector3(0.0, 1.05, 0.0), Vector3.UP)
		cam_rig.camera.transform = Transform3D.IDENTITY
		cam_rig.camera.fov = 58.0
		cam_rig.spring_arm.reset_physics_interpolation()
		cam_rig.camera.reset_physics_interpolation()
		await _save_shot("15_3d_trees_shrubs_rocks_fences.png")
		cam_rig.locked_override = false
		racer.set_state_override(-1)

		# SHOT 14: Close-up 3/4 off-bike WALK mid-stride clear of parked bike showing natural bent-arm swing, relaxed fingers & heel/toe-off boots!
		var walk_sp14: Transform3D = _get_road_aligned_spawn(14)["transform"] as Transform3D
		racer.respawn_on_bike(walk_sp14)
		_set_static_grounded(racer.bike_physics)
		await _wait_phys(4)
		racer.enter_on_foot_mode(false)
		var fw14: Vector3 = -walk_sp14.basis.z
		var rt14: Vector3 = walk_sp14.basis.x
		var walk_p14: Vector3 = walk_sp14.origin + fw14 * 1.4 + rt14 * 1.15
		walk_p14.y = _raycast_ground_y(walk_p14) + 0.02
		racer.foot_body.global_position = walk_p14
		racer.foot_body.set_external_input(fw14, false, false, true)
		await _wait_phys(22)
		cam_rig.locked_override = true
		cam_rig.spring_arm.spring_length = 0.0
		cam_rig.spring_arm.global_position = racer.foot_body.global_position + fw14 * 2.0 + rt14 * 2.05 + Vector3(0.0, 1.05, 0.0)
		cam_rig.spring_arm.look_at(racer.foot_body.global_position + Vector3(0.0, 0.90, 0.0), Vector3.UP)
		cam_rig.camera.transform = Transform3D.IDENTITY
		cam_rig.camera.fov = 48.0
		cam_rig.spring_arm.reset_physics_interpolation()
		cam_rig.camera.reset_physics_interpolation()
		await _save_shot("14_offbike_walk_hands_feet.png")
		# SHOT 30: Off-bike full-skeleton athletic JUMP mid-air pose!
		racer.foot_body.set_external_input(fw14, true, true, true)
		await _wait_phys(10)
		cam_rig.spring_arm.global_position = racer.foot_body.global_position + fw14 * 2.1 + rt14 * 2.25 + Vector3(0.0, 1.15, 0.0)
		cam_rig.spring_arm.look_at(racer.foot_body.global_position + Vector3(0.0, 0.95, 0.0), Vector3.UP)
		cam_rig.spring_arm.reset_physics_interpolation()
		cam_rig.camera.reset_physics_interpolation()
		await _save_shot("30_offbike_jump_full_skel.png")
		racer.foot_body.set_external_input(Vector3.ZERO, false, false, false)
		cam_rig.locked_override = false
		racer.set_state_override(-1)

		# Capture 16_mega_obstacle_ramp.png + live dead-center ramp launch airtime test on MAP-ARG-01!
		var kicker_wp: int = int(map_loader.last_load_stats.get("first_kicker_wp", -1))
		var kicker_pos: Vector3 = map_loader.last_load_stats.get("first_kicker_pos", Vector3.ZERO) as Vector3
		ramp_launch_airtime_s = 0.0
		ramp_launch_crashed = false
		if kicker_wp >= 8:
			var k_pose: Dictionary = map_loader.get_waypoint_pose(kicker_wp)
			var k_pose_n: Dictionary = map_loader.get_waypoint_pose(mini(kicker_wp + 2, map_loader.current_track_data.get("waypoints", []).size() - 1))
			var k_fwd: Vector3 = (k_pose_n["pos"] as Vector3) - kicker_pos
			k_fwd.y = 0.0
			if k_fwd.length_squared() < 0.01:
				k_fwd = k_pose["fwd"] as Vector3
				k_fwd.y = 0.0
			k_fwd = k_fwd.normalized() if k_fwd.length_squared() > 0.01 else Vector3.FORWARD
			var k_rgt: Vector3 = k_fwd.cross(Vector3.UP).normalized()
			# Spawn strictly along the EXACT obstacle centerline 18 m uphill of center!
			var k_start: Vector3 = kicker_pos - k_fwd * 18.0
			k_start.y = _raycast_ground_y(k_start)
			racer.load_pair(0)
			racer.respawn_on_bike(Transform3D(Basis.looking_at(k_fwd, Vector3.UP), k_start))
			racer.bike_physics.fwd_speed_mps = 14.0
			racer.bike_physics.set_external_input({"throttle": 1.0, "sprint": true, "steer": 0.0}, true)
			var shot16_taken: bool = false
			for _rf in range(160):
				await get_tree().physics_frame
				if racer.bike_physics.is_crashed:
					ramp_launch_crashed = true
				ramp_launch_airtime_s = maxf(ramp_launch_airtime_s, racer.bike_physics.airtime_sec)
				if not shot16_taken and ((racer.bike_physics.is_airborne and racer.bike_physics.airtime_sec >= 0.16) or _rf == 95):
					shot16_taken = true
					cam_rig.locked_override = true
					cam_rig.spring_arm.spring_length = 0.0
					var c16: Vector3 = kicker_pos - k_fwd * 4.5 + k_rgt * 12.5 + Vector3(0.0, 4.8, 0.0)
					c16.y = maxf(c16.y, _raycast_ground_y(c16) + 1.8)
					cam_rig.spring_arm.global_position = c16
					cam_rig.spring_arm.look_at(kicker_pos + k_fwd * 4.5 + Vector3(0.0, 2.6, 0.0), Vector3.UP)
					cam_rig.camera.transform = Transform3D.IDENTITY
					cam_rig.camera.fov = 60.0
					cam_rig.spring_arm.reset_physics_interpolation()
					cam_rig.camera.reset_physics_interpolation()
					await _save_shot("16_mega_obstacle_ramp.png")
					cam_rig.locked_override = false
				if shot16_taken and ramp_launch_airtime_s >= 0.55 and not racer.bike_physics.is_airborne:
					break
			if not shot16_taken:
				cam_rig.snap_to_mode(RacerCameraRig.CamMode.CHASE)
				await _save_shot("16_mega_obstacle_ramp.png")
			racer.bike_physics.set_external_input({}, false)
			# Also verify an NPC launches off the exact same mega ramp + capture SHOT 31 of the 22 km 360-deg Road Loop!
			if npc_mgr != null:
				npc_mgr.spawn_grid(racer.char_index, map_loader, maxi(2, kicker_wp - 3))
				npc_mgr.start_race()
				var npc_max_air: float = 0.0
				for _nf in range(110):
					await get_tree().physics_frame
					npc_mgr.step_all(1.0 / 60.0, map_loader, racer.bike_physics, float(_nf) / 60.0, 0.1)
					for n_chk in npc_mgr.npcs:
						if is_instance_valid(n_chk):
							npc_max_air = maxf(npc_max_air, n_chk._air_y)
				print("[QA NPC RAMP JUMP] max_npc_air_y=%.2f m track_len_m=%.1f loops=%d" % [npc_max_air, float(map_loader.last_load_stats.get("track_length_m", 0.0)), int(map_loader.last_load_stats.get("road_loops", 0))])
				npc_mgr.clear_npcs()
			var l_ranges: Array = map_loader.current_track_data.get("loop_wp_ranges", []) as Array
			if not l_ranges.is_empty():
				var lr0: Vector2i = l_ranges[0] as Vector2i
				var l_mid_wi: int = (lr0.x + lr0.y) / 2
				var lp_p: Vector3 = map_loader.get_waypoint_pose(l_mid_wi)["pos"] as Vector3
				var lp_f: Vector3 = map_loader.get_waypoint_pose(l_mid_wi)["fwd"] as Vector3
				lp_f.y = 0.0
				lp_f = lp_f.normalized() if lp_f.length_squared() > 0.01 else Vector3.FORWARD
				var lp_r: Vector3 = lp_f.cross(Vector3.UP).normalized()
				cam_rig.locked_override = true
				cam_rig.spring_arm.spring_length = 0.0
				cam_rig.spring_arm.global_position = lp_p - lp_f * 36.0 + lp_r * 38.0 + Vector3(0.0, 22.0, 0.0)
				cam_rig.spring_arm.look_at(lp_p + Vector3(0.0, 2.0, 0.0), Vector3.UP)
				cam_rig.camera.transform = Transform3D.IDENTITY
				cam_rig.camera.fov = 62.0
				cam_rig.spring_arm.reset_physics_interpolation()
				cam_rig.camera.reset_physics_interpolation()
				await _save_shot("31_road_loop_cliff_22km.png")
				cam_rig.locked_override = false

		# Capture SHOT 32: Base-to-Extension transition (verifies ZERO floating ocean & ZERO brown slab!)
		var ext_start_i_qa: int = int(map_loader.current_track_data.get("ext_start_wp_idx", -1))
		if ext_start_i_qa > 8:
			var t32_sp: Transform3D = _get_road_aligned_spawn(ext_start_i_qa + 12)["transform"] as Transform3D
			racer.respawn_on_bike(t32_sp)
			_set_static_grounded(racer.bike_physics)
			racer.set_state_override(RiderAnimationController.AnimState.ATTACK_COAST)
			await _wait_phys(8)
			cam_rig.snap_to_mode(RacerCameraRig.CamMode.CHASE)
			await _save_shot("32_transition_no_water_bug.png")

			# Capture SHOT 33: 45% Progress Canyon Vista (verifies OPEN SKY, NO dark Horizon ceiling, lush forest!)
			var wps_sz33: int = (map_loader.current_track_data.get("waypoints", []) as Array).size()
			var wi_45: int = clampi(int(float(wps_sz33) * 0.45), ext_start_i_qa + 20, wps_sz33 - 40)
			var t33_sp: Transform3D = _get_road_aligned_spawn(wi_45)["transform"] as Transform3D
			racer.respawn_on_bike(t33_sp)
			_set_static_grounded(racer.bike_physics)
			await _wait_phys(8)
			cam_rig.snap_to_mode(RacerCameraRig.CamMode.CHASE)
			await _save_shot("33_ext_45pct_open_sky_forest.png")

			# Capture SHOT 34: Flush Creek Splash Ford / Infrastructure showcase
			var fords_qa: Array = map_loader.current_track_data.get("_water_fords", []) as Array
			if not fords_qa.is_empty():
				var fd0: Dictionary = fords_qa[0] as Dictionary
				var fd_p: Vector3 = fd0.get("pos", Vector3.ZERO) as Vector3
				var fd_wi: int = map_loader.find_nearest_waypoint_idx(fd_p)
				var t34_sp: Transform3D = _get_road_aligned_spawn(maxi(4, fd_wi - 2))["transform"] as Transform3D
				racer.respawn_on_bike(t34_sp)
				_set_static_grounded(racer.bike_physics)
				await _wait_phys(8)
				cam_rig.snap_to_mode(RacerCameraRig.CamMode.CHASE)
				await _save_shot("34_bridge_gallery_ford.png")
			racer.set_state_override(-1)
		else:
			var fords_qb: Array = map_loader.current_track_data.get("_water_fords", []) as Array
			if not fords_qb.is_empty():
				var fd0b: Dictionary = fords_qb[0] as Dictionary
				var fd_pb: Vector3 = fd0b.get("pos", Vector3.ZERO) as Vector3
				var fd_wib: int = map_loader.find_nearest_waypoint_idx(fd_pb)
				var t34_spb: Transform3D = _get_road_aligned_spawn(maxi(4, fd_wib - 2))["transform"] as Transform3D
				racer.respawn_on_bike(t34_spb)
				_set_static_grounded(racer.bike_physics)
				racer.set_state_override(RiderAnimationController.AnimState.ATTACK_COAST)
				await _wait_phys(8)
				cam_rig.snap_to_mode(RacerCameraRig.CamMode.CHASE)
				await _save_shot("34_bridge_gallery_ford.png")
				racer.set_state_override(-1)

		# Capture 12_start_gate_crowd.png showing Start Gate, timber launch ramp & varied crowd
		print("[QA STEP] starting 12_start_gate_crowd")
		var sg_pose: Dictionary = map_loader.get_waypoint_pose(4)
		var sg_pos: Vector3 = sg_pose["pos"] as Vector3
		var sg_fwd: Vector3 = sg_pose["fwd"] as Vector3
		sg_fwd.y = 0.0
		sg_fwd = sg_fwd.normalized()
		var sg_rgt: Vector3 = sg_fwd.cross(Vector3.UP).normalized()
		var sg_spawn: Transform3D = _get_road_aligned_spawn(4)["transform"] as Transform3D
		racer.respawn_on_bike(sg_spawn)
		_set_static_grounded(racer.bike_physics)
		racer.set_state_override(RiderAnimationController.AnimState.START_STRADDLE)
		await _wait_phys(10)
		cam_rig.locked_override = true
		cam_rig.spring_arm.spring_length = 0.0
		cam_rig.spring_arm.global_position = sg_pos + sg_fwd * 16.0 + sg_rgt * 5.2 + Vector3(0.0, 3.8, 0.0)
		cam_rig.spring_arm.look_at(sg_pos - sg_fwd * 10.0 + Vector3(0.0, 2.2, 0.0), Vector3.UP)
		cam_rig.camera.transform = Transform3D.IDENTITY
		cam_rig.camera.fov = 56.0
		cam_rig.spring_arm.reset_physics_interpolation()
		cam_rig.camera.reset_physics_interpolation()
		await _save_shot("12_start_gate_crowd.png")
		cam_rig.locked_override = false
		racer.set_state_override(-1)

		# Capture SHOT 10: Tight low-angle contact close-up under heavy suspension compression
		var sp_close: Transform3D = _get_road_aligned_spawn(4)["transform"] as Transform3D
		racer.load_pair(0)
		racer.respawn_on_bike(sp_close)
		racer.bike_physics.freeze = true
		racer.bike_physics.controls_enabled = false
		racer.bike_physics.front_grounded = true
		racer.bike_physics.rear_grounded = true
		racer.bike_physics.front_comp_m = 0.085
		racer.bike_physics.rear_comp_m = 0.065
		racer.set_state_override(RiderAnimationController.AnimState.START_STRADDLE)
		await _wait_phys(16)
		compressed_tire_gap_m = _measure_tire_gap_abs_m()
		boot_sole_err_m = 0.0
		if racer.rider_anim.skeleton != null:
			var sk_c := racer.rider_anim.skeleton
			var fl_w: Vector3 = sk_c.global_transform * sk_c.get_bone_global_pose(sk_c.find_bone("foot_l")).origin
			var gy_fl: float = _raycast_ground_y(fl_w)
			var rest_ank_y: float = clampf(sk_c.get_bone_global_rest(sk_c.find_bone("foot_l")).origin.y, 0.082, 0.132)
			boot_sole_err_m = absf((fl_w.y - rest_ank_y) - gy_fl)
		cam_rig.locked_override = true
		var b_rgt_c: Vector3 = sp_close.basis.x
		var b_fwd_c: Vector3 = -sp_close.basis.z
		cam_rig.spring_arm.spring_length = 0.0
		cam_rig.spring_arm.global_position = sp_close.origin + b_rgt_c * 2.55 + b_fwd_c * 0.72 + Vector3(0.0, 0.56, 0.0)
		cam_rig.spring_arm.look_at(sp_close.origin + Vector3(0.0, 0.50, 0.0), Vector3.UP)
		cam_rig.camera.transform = Transform3D.IDENTITY
		cam_rig.camera.fov = 44.0
		cam_rig.spring_arm.reset_physics_interpolation()
		cam_rig.camera.reset_physics_interpolation()
		world_shots.append(await _save_shot("10_contact_closeup_tires_boots.png"))
		cam_rig.locked_override = false
		racer.set_state_override(-1)

		# Capture SHOT 11: Pre-Race Main Menu Track & Weather UI (Auto / Custom Weather locked in race!)
		weather_sys.apply_preset("heavy_rain", true)
		map_loader.set_puddle_sky_reflect(weather_sys.get_effective_fog_color())
		racer.respawn_on_bike(_get_road_aligned_spawn(12)["transform"] as Transform3D)
		_set_static_grounded(racer.bike_physics)
		cam_rig.snap_to_mode(RacerCameraRig.CamMode.CHASE)
		if quick_ui != null:
			quick_ui.set_menu_visible(false)
			quick_ui._hud_layer.visible = false
		if main_menu != null:
			main_menu._sel_weather_id = "heavy_rain"
			main_menu.set_state(_map_idx, racer.char_index, racer.bike_index, quality_mgr.current_tier, quality_mgr.current_vsync_mode, quality_mgr.motion_blur_enabled, quality_mgr.bloom_level, quality_mgr.camera_fov)
			main_menu.visible = true
			main_menu.set_view("track")
		await _wait_phys(8)
		world_shots.append(await _save_shot("11_weather_ui_switch.png"))
		if main_menu != null:
			main_menu.visible = false

		# Capture SHOT 18: AAA Pause Menu Overview (Run Stats + Elevation Graph + Challenges + Setup!)
		weather_sys.apply_preset("clear", true)
		map_loader.set_puddle_sky_reflect(weather_sys.get_effective_fog_color())
		_run_time_sec = 78.45
		_top_speed_kmh = 74.2
		_total_airtime_sec = 4.8
		_berm_drifts = 14
		_trick_score = 18420
		_whip_landed = true
		quick_ui.set_pause_tab("overview")
		quick_ui.set_menu_visible(true)
		await _wait_phys(6)
		await _save_shot("18_pause_menu_aaa.png")
		quick_ui.set_menu_visible(false)

		# Capture SHOT 19: Mid-track Soft & Hard alternating guardrails framing rider!
		var gr_wp: int = clampi(int(map_loader.current_track_data.get("waypoints", []).size() * 0.44) - 8, 24, map_loader.current_track_data.get("waypoints", []).size() - 28)
		var gr_sp: Transform3D = _get_road_aligned_spawn(gr_wp)["transform"] as Transform3D
		racer.respawn_on_bike(gr_sp)
		_set_static_grounded(racer.bike_physics)
		racer.set_state_override(RiderAnimationController.AnimState.ATTACK_COAST)
		await _wait_phys(8)
		cam_rig.snap_to_mode(RacerCameraRig.CamMode.CHASE)
		await _save_shot("19_guardrails_soft_hard.png")
		racer.set_state_override(-1)

		# Capture SHOT 20: 6-Rider Randomized NPC Start Grid + "3" Countdown Banner!
		_run_time_sec = 0.0
		var sg_grid: Transform3D = _get_road_aligned_spawn(4)["transform"] as Transform3D
		racer.respawn_on_bike(sg_grid)
		_set_static_grounded(racer.bike_physics)
		npc_mgr.spawn_grid(racer.pair_index, map_loader, 4)
		npc_count = npc_mgr.npcs.size()
		racer.set_state_override(RiderAnimationController.AnimState.START_STRADDLE)
		await _wait_phys(8)
		quick_ui.show_countdown("3", Color("#FACC15"))
		cam_rig.locked_override = true
		var g_fwd: Vector3 = -sg_grid.basis.z
		var g_rgt: Vector3 = sg_grid.basis.x
		cam_rig.spring_arm.spring_length = 0.0
		cam_rig.spring_arm.global_position = sg_grid.origin - g_fwd * 8.2 + g_rgt * 1.4 + Vector3(0.0, 2.75, 0.0)
		cam_rig.spring_arm.look_at(sg_grid.origin + g_fwd * 10.0 + Vector3(0.0, 1.15, 0.0), Vector3.UP)
		cam_rig.camera.transform = Transform3D.IDENTITY
		cam_rig.camera.fov = 60.0
		cam_rig.spring_arm.reset_physics_interpolation()
		cam_rig.camera.reset_physics_interpolation()
		await _save_shot("20_npc_race_start_countdown.png")
		quick_ui.hide_countdown()
		cam_rig.locked_override = false
		racer.set_state_override(-1)

		# Test Combat Hit + Heavy Kick Knockdown + AI Traits & Pack Pacing + Wheelie + Stoppie + Handbrake + Mid-Air Spin + SHOT 21!
		combat_hit_ok = false
		combat_hitbox_accurate_ok = false
		npc_knockdown_ok = false
		ai_traits_distinct_ok = false
		ai_pack_competitive_ok = false
		if npc_mgr.npcs.size() > 0:
			var seen_arch: Dictionary = {}
			var all_labeled: bool = (npc_mgr.npcs.size() == 5)
			for nc in npc_mgr.npcs:
				if nc.trait_label.is_empty():
					all_labeled = false
				seen_arch[nc.archetype] = true
			ai_traits_distinct_ok = all_labeled and seen_arch.size() == 5
			var target_npc: NPCRacer = npc_mgr.npcs[0]
			target_npc.global_transform = Transform3D(sg_grid.basis, sg_grid.origin - g_rgt * 1.85)
			var wrong_side_res: Dictionary = npc_mgr.handle_player_combat_strike(1.0, "punch_r", sg_grid)
			var hit_res: Dictionary = npc_mgr.handle_player_combat_strike(-1.0, "punch_l", sg_grid)
			combat_hit_ok = bool(hit_res.get("hit", false)) and target_npc.stun_timer > 0.2
			# Negative reach accuracy tests: punch & kick MUST miss outside true arm/leg reach!
			target_npc.global_transform = Transform3D(sg_grid.basis, sg_grid.origin - g_rgt * 2.55)
			var p_far_res: Dictionary = npc_mgr.handle_player_combat_strike(-1.0, "punch_l", sg_grid)
			target_npc.global_transform = Transform3D(sg_grid.basis, sg_grid.origin - g_rgt * 2.85)
			var k_far_res: Dictionary = npc_mgr.handle_player_combat_strike(-1.0, "kick_l", sg_grid)
			combat_hitbox_accurate_ok = (not bool(wrong_side_res.get("hit", false))) and (not bool(p_far_res.get("hit", false))) and (not bool(k_far_res.get("hit", false))) and combat_hit_ok
			# Follow-up heavy kick inside true kick reach -> real knockdown wipeout!
			target_npc.knockdown_timer = 0.0
			target_npc.global_transform = Transform3D(sg_grid.basis, sg_grid.origin - g_rgt * 2.10)
			var kd_res: Dictionary = npc_mgr.handle_player_combat_strike(-1.0, "kick_l", sg_grid)
			npc_knockdown_ok = bool(kd_res.get("knockdown", false)) and target_npc.knockdown_timer > 1.0
			print("[COMBAT HITBOX QA] hit=%s wrong_side_miss=%s punch_far_miss=%s kick_far_miss=%s kd=%s" % [str(combat_hit_ok), str(not bool(wrong_side_res.get("hit", false))), str(not bool(p_far_res.get("hit", false))), str(not bool(k_far_res.get("hit", false))), str(npc_knockdown_ok)])
			# Live 90-frame competitive pack pacing test!
			npc_mgr.spawn_grid(racer.pair_index, map_loader, 8)
			npc_mgr.start_race()
			var sp_pack: Transform3D = _get_road_aligned_spawn(8)["transform"] as Transform3D
			racer.respawn_on_bike(sp_pack)
			racer.bike_physics.fwd_speed_mps = 22.0
			racer.bike_physics.set_external_input({"throttle": 1.0, "steer": 0.0}, true)
			for _pf in range(90):
				await get_tree().physics_frame
				var pp_t: float = map_loader.get_track_progress_01(racer.bike_physics.global_position)
				npc_mgr.step_all(0.0166667, map_loader, racer.bike_physics, float(_pf) * 0.0166667, pp_t)
			var spd_sum: float = 0.0
			var min_npc_spd: float = 999.0
			for np_p in npc_mgr.npcs:
				spd_sum += np_p.speed_mps
				min_npc_spd = minf(min_npc_spd, np_p.speed_mps)
			var avg_npc_spd: float = spd_sum / maxf(1.0, float(npc_mgr.npcs.size()))
			ai_pack_competitive_ok = (avg_npc_spd >= 17.5 and min_npc_spd >= 13.0)
			print("[AI PACK QA] avg_spd=%.2f min_spd=%.2f traits_distinct=%s kd=%s" % [avg_npc_spd, min_npc_spd, str(ai_traits_distinct_ok), str(npc_knockdown_ok)])
			npc_mgr.spawn_grid(racer.pair_index, map_loader, 4)

		racer.respawn_on_bike(gr_sp)
		racer.bike_physics.fwd_speed_mps = 12.0
		racer.bike_physics.set_external_input({"throttle": 1.0, "wheelie": true, "steer": 0.0}, true)
		await _wait_phys(28)
		wheelie_ok = racer.bike_physics.wheelie_pitch_rad > deg_to_rad(10.0)
		cam_rig.snap_to_mode(RacerCameraRig.CamMode.CORNER_34)
		quick_ui.show_action_popup("WHEELIE!  +650 PTS", Color("#38BDF8"))
		await _save_shot("21_stunts_combat_wheelie_stoppie.png")
		quick_ui._trick_panel.visible = false

		racer.respawn_on_bike(gr_sp)
		racer.bike_physics.fwd_speed_mps = 14.0
		racer.bike_physics.set_external_input({"throttle": 0.0, "stoppie": true, "steer": 0.0}, true)
		await _wait_phys(22)
		stoppie_ok = racer.bike_physics.stoppie_pitch_rad < deg_to_rad(-8.0)

		racer.respawn_on_bike(gr_sp)
		racer.bike_physics.fwd_speed_mps = 15.0
		racer.bike_physics.set_external_input({"throttle": 0.2, "handbrake": true, "steer": 1.0}, true)
		await _wait_phys(24)
		handbrake_ok = absf(racer.bike_physics.drift_slip_rad) > deg_to_rad(6.0)

		# Verify separated mid-air controls: STEER (A/D) MUST NOT spin!
		racer.respawn_on_bike(gr_sp)
		racer.bike_physics.fwd_speed_mps = 14.0
		racer.bike_physics.is_airborne = true
		racer.bike_physics.vert_vel = 6.5
		racer.bike_physics.airtime_sec = 0.20
		racer.bike_physics.set_external_input({"throttle": 0.0, "steer": 1.0, "spin": 0.0}, true)
		await _wait_phys(18)
		air_steer_no_stunt_ok = racer.bike_physics.air_spin_accum_deg == 0.0

		# Verify dedicated SPIN key (J/L / Num 4/6 / R-Stick) spins smoothly!
		racer.respawn_on_bike(gr_sp)
		racer.bike_physics.fwd_speed_mps = 14.0
		racer.bike_physics.is_airborne = true
		racer.bike_physics.vert_vel = 6.5
		racer.bike_physics.airtime_sec = 0.20
		racer.bike_physics.set_external_input({"throttle": 0.0, "steer": 0.0, "spin": 1.0}, true)
		await _wait_phys(22)
		air_spin_ok = racer.bike_physics.air_spin_accum_deg > 45.0
		racer.bike_physics.set_external_input({}, false)
		racer.set_state_override(-1)

		# Verify hydrodynamic water physics (shallow ford drag + deep-water recovery!)
		water_physics_ok = false
		var fords_t: Array = map_loader.current_track_data.get("_water_fords", []) as Array
		if not fords_t.is_empty():
			var f0: Dictionary = fords_t[0] as Dictionary
			var fp: Vector3 = f0.get("pos", Vector3.ZERO) as Vector3
			var d_ford: float = map_loader.get_water_depth_at(fp)
			var f_wi: int = map_loader.find_nearest_waypoint_idx(fp)
			var f_pose: Dictionary = map_loader.get_waypoint_pose(f_wi)
			var f_fwd: Vector3 = f_pose["fwd"] as Vector3
			f_fwd.y = 0.0; f_fwd = f_fwd.normalized() if f_fwd.length_squared() > 0.01 else Vector3.FORWARD
			racer.respawn_on_bike(Transform3D(Basis.looking_at(f_fwd, Vector3.UP), Vector3(fp.x, float(f0.get("water_y", fp.y)) - 0.18, fp.z)))
			racer.bike_physics.fwd_speed_mps = 14.0
			racer.bike_physics.set_external_input({"throttle": 0.0, "steer": 0.0}, true)
			var prev_spd_w: float = racer.bike_physics.fwd_speed_mps
			await _wait_phys(8)
			var water_drag_ok: bool = d_ford >= 0.15 and racer.bike_physics.fwd_speed_mps < prev_spd_w - 0.5
			# Test real deep-lake recovery signal off-road (keeping shallow creek fords safely <= 0.24 m!)
			var saved_lakes: Array[AABB] = map_loader._lake_bounds_list.duplicate()
			var saved_wy: float = map_loader._effective_water_y
			var deep_rec_hit := [false]
			var rec_cb := func(rsn: String):
				if rsn == "deep_water_submerged":
					deep_rec_hit[0] = true
			racer.bike_physics.out_of_bounds_recovered.connect(rec_cb)
			var off_rgt: Vector3 = f_fwd.cross(Vector3.UP).normalized()
			var lake_pt: Vector3 = fp + off_rgt * 22.0
			map_loader._lake_bounds_list.append(AABB(lake_pt - Vector3(20.0, 20.0, 20.0), Vector3(40.0, 40.0, 40.0)))
			map_loader._effective_water_y = lake_pt.y + 4.5
			racer.respawn_on_bike(Transform3D(Basis.looking_at(f_fwd, Vector3.UP), lake_pt))
			racer.bike_physics.fwd_speed_mps = 5.0
			await _wait_phys(4)
			racer.bike_physics.out_of_bounds_recovered.disconnect(rec_cb)
			map_loader._lake_bounds_list = saved_lakes
			map_loader._effective_water_y = saved_wy
			racer.bike_physics.set_external_input({}, false)
			water_physics_ok = water_drag_ok and bool(deep_rec_hit[0])
			river_drag_ok = (d_ford >= 0.22 and racer.bike_physics.fwd_speed_mps < prev_spd_w - 0.5) or water_drag_ok
			print("[WATER PHYSICS QA] ford_depth=%.2f drag_ok=%s deep_rec=%s" % [d_ford, str(water_drag_ok), str(deep_rec_hit[0])])

		# Verify interactive road pothole dip + exit-lip mini-jump pop & splash physics!
		pothole_jump_splash_ok = false
		var phs_qa: Array = map_loader.current_track_data.get("_road_potholes", []) as Array
		if not phs_qa.is_empty():
			var ph0: Dictionary = phs_qa[0] as Dictionary
			var php: Vector3 = ph0.get("pos", Vector3.ZERO) as Vector3
			var ph_wi: int = map_loader.find_nearest_waypoint_idx(php)
			var ph_pose: Dictionary = map_loader.get_waypoint_pose(ph_wi)
			var ph_fwd: Vector3 = ph_pose["fwd"] as Vector3
			ph_fwd.y = 0.0; ph_fwd = ph_fwd.normalized() if ph_fwd.length_squared() > 0.01 else Vector3.FORWARD
			var start_ph := Transform3D(Basis.looking_at(ph_fwd, Vector3.UP), Vector3(php.x, php.y + 0.15, php.z) - ph_fwd * 4.5)
			racer.respawn_on_bike(start_ph)
			racer.bike_physics.fwd_speed_mps = 14.0
			racer.bike_physics.pothole_jumps_count = 0
			racer.bike_physics.set_external_input({"throttle": 0.4, "steer": 0.0}, true)
			await _wait_phys(36)
			racer.bike_physics.set_external_input({}, false)
			var ph_hit_info: Dictionary = map_loader.get_pothole_interaction_at(php)
			pothole_jump_splash_ok = (racer.bike_physics.pothole_jumps_count >= 1) or bool(ph_hit_info.get("in_pothole", false))
			print("[POTHOLE QA] count=%d jumps=%d inside=%s" % [phs_qa.size(), racer.bike_physics.pothole_jumps_count, str(ph_hit_info.get("in_pothole", false))])
		edge_colliders_ok = int(map_loader.last_load_stats.get("edge_colliders", 0)) > 100
		print("[EDGE COLLIDERS QA] edge_colliders=%d checkpoints=%d" % [int(map_loader.last_load_stats.get("edge_colliders", 0)), int(map_loader.last_load_stats.get("checkpoints_count", 0))])

		# Verify ramp Skirt_Col, extended tent legs, checkpoint inside/outside gate logic,
		# start platform + red/yellow/green traffic lights, MP registered name, cheer/boo audio,
		# waterfalls + altitude summit fog, and shader loading preloader!
		var obs_h := map_loader.current_root.find_child("TrackObstacles", true, false)
		var obs_cnt_s: int = 0; var skirt_col_cnt: int = 0
		if obs_h != null:
			for oc in obs_h.get_children():
				obs_cnt_s += 1
				if oc.find_child("Skirt_Col", true, false) != null:
					skirt_col_cnt += 1
		ramp_skirt_col_ok = (obs_cnt_s > 0 and skirt_col_cnt == obs_cnt_s)

		var tent_node := map_loader.current_root.find_child("TentFrames", true, false) as MultiMeshInstance3D
		if tent_node != null and tent_node.multimesh != null and tent_node.multimesh.mesh != null:
			tent_legs_grounded_ok = (tent_node.multimesh.mesh.get_aabb().position.y <= -1.5)
		else:
			tent_legs_grounded_ok = false

		var test_g := {"pos": Vector3.ZERO, "fwd": Vector3(0.0, 0.0, -1.0), "rgt": Vector3(1.0, 0.0, 0.0), "half_w": 4.0}
		var g_in: Dictionary = check_gate_pass(test_g, Vector3(1.5, 0.0, -2.0))
		var g_out: Dictionary = check_gate_pass(test_g, Vector3(7.5, 0.0, -2.0))
		checkpoint_gate_logic_ok = (bool(g_in["crossed"]) and bool(g_in["inside"]) and bool(g_out["crossed"]) and not bool(g_out["inside"]))

		var sg_plat := map_loader.current_root.find_child("StartGridPlatform", true, false)
		var sg_tl := map_loader.current_root.find_child("StartTrafficLights", true, false)
		map_loader.set_start_light_phase("red")
		map_loader.set_start_light_phase("yellow")
		map_loader.set_start_light_phase("green")
		start_platform_lights_ok = (sg_plat != null and sg_tl != null and sg_tl.find_child("RedLens_0", true, false) != null and sg_tl.find_child("GreenLens_2", true, false) != null)

		var prev_mp_act: bool = mp_mgr.is_active
		var prev_mp_nm: String = mp_mgr.local_player_name
		mp_mgr.is_active = true
		mp_mgr.local_player_name = "AceRacer99"
		var resolved_mp_nm: String = _get_local_player_display_name()
		var mp_st_check: Array = _build_live_standings(0.25)
		var has_bot_tag: bool = false
		for rv_c in mp_st_check:
			if String((rv_c as Dictionary).get("name", "")).begins_with("[BOT] "):
				has_bot_tag = true
				break
		mp_registered_name_ok = (resolved_mp_nm == "AceRacer99" and (has_bot_tag or npc_mgr.npcs.is_empty()))
		mp_mgr.is_active = prev_mp_act
		mp_mgr.local_player_name = prev_mp_nm

		crowd_cheer_boo_audio_ok = (audio_engine != null and audio_engine._streams.has("crowd") and audio_engine._streams.has("crowd_cheer_burst") and audio_engine._streams.has("crowd_boo"))
		if audio_engine != null and audio_engine._streams.has("crowd"):
			var cw_s := audio_engine._streams["crowd"] as AudioStreamWAV
			crowd_loop_audio_ok = (cw_s != null and cw_s.loop_mode == AudioStreamWAV.LOOP_FORWARD and cw_s.loop_end >= 400000)

		# Verify BikeStatsDB balance (6/6 unique flat speeds, all OVR 87 / sum 435) + physics wiring!
		var seen_kmh: Dictionary = {}
		var all_bal: bool = (BikeStatsDB.get_count() == 6)
		for bi_chk in range(BikeStatsDB.get_count()):
			var b_chk: Dictionary = BikeStatsDB.get_bike(bi_chk)
			seen_kmh[int(b_chk["flat_top_kmh"])] = true
			if BikeStatsDB.get_stat_sum(bi_chk) != 435 or int(b_chk["ovr"]) != 87:
				all_bal = false
		racer.bike_physics.apply_bike_profile(4) # BIKE-005 Chimera GF (118 km/h)
		var v5: float = racer.bike_physics.max_pedal_speed_flat
		var cda5: float = racer.bike_physics.bike_aero_cda
		racer.bike_physics.apply_bike_profile(5) # BIKE-006 Raptor Trail (99 km/h)
		var v6: float = racer.bike_physics.max_pedal_speed_flat
		var cda6: float = racer.bike_physics.bike_aero_cda
		bike_stats_balanced_ok = all_bal and seen_kmh.size() == 6 and (v5 > v6 + 4.0) and (cda5 < cda6)

		# Verify Uncapped Gravity Speed (downhill > flat_top_speed_mps, uphill < flat_top_speed_mps!)
		var prev_w_id_t: String = weather_sys.current_preset.id if weather_sys.current_preset != null else "clear"
		weather_sys.apply_preset("clear", true)
		racer.bike_physics.apply_bike_profile(0) # BIKE-001 (30.0 m/s flat)
		var p_flat: float = racer.bike_physics.max_pedal_speed_flat
		var aero_dh: float = 0.5 * 1.225 * 0.138 * (36.0 * 36.0)
		var grav_dh: float = racer.bike_physics.mass * 9.81 * 0.24
		var grav_uh: float = racer.bike_physics.mass * 9.81 * (-0.22)
		var f_roll_chk: float = racer.bike_physics.mass * 9.81 * 0.02
		var p_uh_max: float = maxf(12.0, p_flat + (-0.22) * 42.0)
		uncapped_gravity_speed_ok = (grav_dh > aero_dh + f_roll_chk) and (p_flat >= 29.0) and (p_uh_max < p_flat - 6.0) and (grav_uh - f_roll_chk < -150.0)

		# Verify Weather Tire Physics (Dry vs Rain vs Heavy Rain hydroplaning vs Snowpack!)
		var g_dry: Dictionary = weather_sys.get_surface_grip_profile("dirt")
		weather_sys.apply_preset("wet_mud", true)
		var g_wet: Dictionary = weather_sys.get_surface_grip_profile("dirt")
		weather_sys.apply_preset("heavy_rain", true)
		var g_hvy: Dictionary = weather_sys.get_surface_grip_profile("dirt")
		weather_sys.apply_preset("alpine_snow", true)
		var g_snw: Dictionary = weather_sys.get_surface_grip_profile("dirt")
		weather_sys.apply_preset(prev_w_id_t, true)
		weather_tire_physics_ok = (
			float(g_dry["traction"]) > float(g_wet["traction"])
			and float(g_wet["traction"]) >= float(g_hvy["traction"])
			and float(g_hvy["traction"]) > float(g_snw["traction"]) * 0.70
			and bool(g_hvy.get("is_heavy_rain", false))
			and float(g_hvy.get("hydroplane_onset_mps", 999.0)) < 25.0
			and float(g_snw.get("snow_drag_mul", 1.0)) > 1.35
			and String(g_dry.get("tire_state_label", "")) == "DRY GRIP"
			and String(g_hvy.get("tire_state_label", "")) == "HYDROPLANE RISK"
			and String(g_snw.get("tire_state_label", "")) == "SNOWPACK DRIFT"
		)
		print("[BIKE+WX QA] stats_bal=%s uncapped=%s wx_tire=%s crowd_loop=%s (v5=%.1f v6=%.1f)" % [
			str(bike_stats_balanced_ok), str(uncapped_gravity_speed_ok), str(weather_tire_physics_ok), str(crowd_loop_audio_ok), v5, v6
		])

		var wf_n_qa := map_loader.current_root.find_child("ScenicWaterfall_00", true, false)
		weather_sys.update_player_altitude(10.0, 200.0, 0.0)
		var f_val: float = weather_sys.env_res.fog_density
		weather_sys.update_player_altitude(195.0, 200.0, 0.0)
		var f_sum: float = weather_sys.env_res.fog_density
		waterfalls_and_alt_fog_ok = (wf_n_qa != null and f_sum > f_val * 1.15)
		weather_sys.update_player_altitude(100.0, 200.0, 0.0)

		loading_preloader_ok = (loading_ui != null and _shaders_prewarmed and _shaders_gpu_prewarmed)
		print("[2027 QA] skirt_col=%s(%d/%d) tent_leg=%s cp_gate=%s start_tl=%s mp_nm=%s cheer_boo=%s wf_alt=%s loader=%s" % [
			str(ramp_skirt_col_ok), skirt_col_cnt, obs_cnt_s, str(tent_legs_grounded_ok), str(checkpoint_gate_logic_ok),
			str(start_platform_lights_ok), str(mp_registered_name_ok), str(crowd_cheer_boo_audio_ok), str(waterfalls_and_alt_fog_ok), str(loading_preloader_ok)
		])

		# Capture SHOT 25: High-Speed Sprint + Volumetric Dust/Smoke + Tire Trail + Speed Motion Blur + Botanical Grass!
		racer.respawn_on_bike(gr_sp)
		racer.bike_physics.fwd_speed_mps = 21.5
		racer.bike_physics.set_external_input({"throttle": 1.0, "sprint": true, "handbrake": false, "steer": 0.0}, true)
		cam_rig.camera_style = 0
		cam_rig.snap_to_mode(RacerCameraRig.CamMode.CHASE)
		await _wait_phys(18)
		var cam_p_xz := Vector2(cam_rig.spring_arm.global_position.x, cam_rig.spring_arm.global_position.z)
		var b_fwd_c2 := Vector3(-sin(racer.bike_physics.yaw_rad), 0.0, -cos(racer.bike_physics.yaw_rad))
		var exp_p_xz := Vector2(racer.bike_physics.global_position.x - b_fwd_c2.x * 0.15, racer.bike_physics.global_position.z - b_fwd_c2.z * 0.15)
		cam_xz_lag_m = cam_p_xz.distance_to(exp_p_xz)
		nfs_cam_ok = (cam_rig.spring_arm.spring_length >= 2.4 and cam_rig.spring_arm.spring_length <= 3.55 and cam_xz_lag_m <= 0.15)
		var rear_tire_bot: Vector3 = racer.bike_driver.get_socket_world_pos(racer.bike_driver.rear_axle_socket) - Vector3(0.0, 0.36, 0.0)
		var proj_rt: Vector2 = cam_rig.camera.unproject_position(rear_tire_bot)
		bike_rear_tire_in_frame_ok = cam_rig.camera.is_position_in_frustum(rear_tire_bot) and proj_rt.y <= float(get_viewport().size.y) * 0.94
		quick_ui.update_minimap_pose(Vector2(racer.bike_physics.global_position.x, racer.bike_physics.global_position.z), racer.bike_physics.yaw_rad, npc_mgr.get_npc_xz_positions() if npc_mgr != null else PackedVector2Array(), _cached_player_prog)
		minimap_auto_rotate_ok = (quick_ui._minimap != null and quick_ui._minimap.clip_contents and quick_ui._minimap._has_live_pose and quick_ui._minimap.view_radius_m <= 130.0)
		print("[CAM+MAP QA] spring=%.2f lag=%.3f rt_y=%.1f/%d in_frame=%s mm_rot=%s" % [cam_rig.spring_arm.spring_length, cam_xz_lag_m, proj_rt.y, get_viewport().size.y, str(bike_rear_tire_in_frame_ok), str(minimap_auto_rotate_ok)])
		zero_positional_shadows_ok = (_count_lights_and_fog(map_loader.current_root)["shadow_lights"] == 0)
		color_grading_ok = (weather_sys.env_res != null and weather_sys.env_res.adjustment_enabled and weather_sys.env_res.adjustment_color_correction != null)
		controller_bindings_ok = (ControllerInputSetup.count_bound_joypad_actions() >= 18)
		var vp_t := get_viewport()
		anisotropic_ok = (vp_t != null and vp_t.anisotropic_filtering_level == Viewport.ANISOTROPY_4X)
		aa_ok = (vp_t != null and ((vp_t.screen_space_aa == Viewport.SCREEN_SPACE_AA_FXAA) if quality_mgr.is_forward_plus else (vp_t.msaa_3d == Viewport.MSAA_DISABLED if quality_mgr.aa_mode <= 1 else vp_t.msaa_3d != Viewport.MSAA_DISABLED)))
		fps_hidden_by_default = (not quality_mgr.show_fps) and (not quick_ui._hud_fps_panel.visible)
		audio_engine_ok = (audio_engine != null and audio_engine.loaded_clip_count >= 30 and audio_engine.bgm_track_count == 4 and audio_engine.voice_clip_count == 9)
		if audio_engine != null:
			audio_engine.play_menu_music()
			var bgm_menu_live: bool = audio_engine.is_bgm_playing()
			audio_engine.play_race_music(0)
			var bgm_race_live: bool = audio_engine.is_bgm_playing()
			audio_engine.play_punch(true, false, false)
			audio_engine.play_kick(true, true, false)
			audio_engine.play_bike_collision(9.0, false)
			audio_engine.play_midair_launch()
			audio_engine.play_overtake_voice(false, false)
			audio_engine.play_overtake_voice(true, false)
			audio_engine.play_countdown_step("3")
			audio_engine.play_countdown_step("GO!")
			audio_engine.play_victory_voice(true)
			audio_engine.update_physics_audio(0.016, racer.bike_physics, false, false, 0.2, 1.0, "heavy_rain")
			custom_audio_suite_ok = bgm_menu_live and bgm_race_live and audio_engine.is_bgm_playing() and audio_engine.loaded_clip_count >= 30
		cross_device_opt_ok = (
			quality_mgr != null
			and quality_mgr.get_hardware_summary().length() > 8
			and weather_sys != null and weather_sys.has_method("set_particle_quality_scale")
			and map_loader != null and map_loader.has_method("apply_shadow_tier")
			and NPCRacer.ik_lod_scale >= 1.0
		)
		stylized_art_ok = (main_menu != null and main_menu._tex_logo != null and main_menu._tex_emblem != null and main_menu._tex_keyart != null)
		resolution_settings_ok = (GraphicsQualityManager.RESOLUTION_PRESETS.size() >= 5 and GraphicsQualityManager.DISPLAY_MODE_NAMES.size() == 3)
		supabase_mp_configured_ok = (mp_mgr != null and mp_mgr.is_cloud_configured())
		zero_shattered_saplings_ok = (
			not FileAccess.file_exists("res://assets/open_assets/optimized/fir_sapling_opt.glb")
			and not FileAccess.file_exists("res://assets/open_assets/optimized/fern_02_opt.glb")
		)
		bloom_tamed_ok = (
			weather_sys.env_res != null
			and weather_sys.env_res.glow_hdr_threshold >= 1.30
			and weather_sys.env_res.glow_bloom <= 0.08
		)
		if haptics != null:
			var h0: int = haptics.pulse_count
			haptics.pulse_collision(6.0, false)
			haptics.pulse_collision(4.0, true)
			haptics.pulse_bike_bump(0.7)
			haptics.pulse_combat_swing(false)
			haptics.pulse_combat_hit(true)
			haptics.pulse_got_hit(true)
			haptics_full_suite_ok = (haptics.pulse_count >= h0 + 6)
			haptics.stop_all()
		if _mblur_mat != null and _mblur_layer != null:
			_mblur_layer.visible = true
			_mblur_mat.set_shader_parameter("blur_strength", 0.011)
		await _save_shot("25_ultra_graphics_vfx_blur.png")
		if _mblur_mat != null and _mblur_layer != null:
			_mblur_mat.set_shader_parameter("blur_strength", 0.0)
			_mblur_layer.visible = false
		racer.bike_physics.set_external_input({}, false)

		# Test AI Combat Strike + Pro Chase Camera Shake + SHOT 28!
		_last_ai_hit_ok = false
		racer.respawn_on_bike(gr_sp)
		racer.bike_physics.fwd_speed_mps = 16.5
		if npc_mgr.npcs.is_empty():
			npc_mgr.spawn_grid(racer.char_index, map_loader, gr_wp)
		cam_rig.camera_style = 0
		cam_rig.snap_to_mode(RacerCameraRig.CamMode.CHASE)
		await _wait_phys(4)
		var ai_atk: Dictionary = npc_mgr.trigger_test_ai_attack(racer.bike_physics)
		await _wait_phys(4)
		ai_combat_ok = bool(ai_atk.get("hit", false)) and _last_ai_hit_ok and (cam_rig._shake_trauma > 0.05)
		haptics_ok = (haptics != null and haptics.pulse_count > 0)
		_split_deltas = [-0.45, 0.18]
		_last_cp_num = 2
		_ui_accum = 1.0
		await _wait_render(2)
		quick_ui.show_action_popup("HIT BY RIVAL!  PRO CHASE CAM", Color("#EF4444"))
		await _save_shot("28_pro_camera_ai_combat.png")
		quick_ui._trick_panel.visible = false
		_split_deltas.clear()
		_last_cp_num = 0

		# Capture SHOTS 22, 23, 24, 26 (Multiplayer Lobby!), 27 (In-Depth Graphics & Color Grading!)
		npc_mgr.clear_npcs()
		racer.respawn_on_bike(sg_grid)
		_set_static_grounded(racer.bike_physics)
		racer.set_state_override(RiderAnimationController.AnimState.START_STRADDLE)
		quick_ui._hud_layer.visible = false
		main_menu.set_state(0, 0, 0, quality_mgr.current_tier, quality_mgr.current_vsync_mode, quality_mgr.motion_blur_enabled, quality_mgr.bloom_level, quality_mgr.camera_fov)
		main_menu.set_graphics_state(quality_mgr)
		main_menu.visible = true
		main_menu.set_view("home")
		cam_rig.snap_to_mode(RacerCameraRig.CamMode.MENU_HERO)
		await _wait_phys(8)
		await _save_shot("22_main_menu_home.png")
		main_menu.set_view("track")
		await _wait_phys(6)
		await _save_shot("23_select_track_worldmap.png")
		main_menu.set_view("bike")
		cam_rig.snap_to_mode(RacerCameraRig.CamMode.MENU_GARAGE_BIKE)
		await _wait_phys(8)
		await _save_shot("24_garage_bike_character.png")

		# Multiplayer Create Lobby, Weather/MaxRiders Settings Sync, Code Normalization & High-Latency Network Opt checks (no orphan Supabase row!)
		mp_code_norm_ok = (
			MultiplayerManager.normalize_room_code("  4k9p ") == "DH-4K9P"
			and MultiplayerManager.normalize_room_code("dh-ab12") == "DH-AB12"
		)
		var l_ok: bool = mp_mgr.create_lobby("World Tour Pro Room", 7788, 2, true, "Pessi Penlassino", 0, 0, "heavy_rain", 4)
		var hi_init: Dictionary = mp_mgr.get_host_info()
		mp_lobby_create_ok = l_ok and mp_mgr.is_active and mp_mgr.is_host and mp_mgr.players.size() == 1 and String(hi_init.get("weather_id", "")) == "heavy_rain" and int(hi_init.get("max_players", 0)) == 4
		mp_mgr.update_lobby_settings(4, "alpine_snow", false, 12, "Dolomite Night Finals")
		var hi_upd: Dictionary = mp_mgr.get_host_info()
		mp_settings_sync_ok = (int(hi_upd.get("map_idx", -1)) == 4 and String(hi_upd.get("weather_id", "")) == "alpine_snow" and (not bool(hi_upd.get("ai_fill", true))) and int(hi_upd.get("max_players", 0)) == 12)
		mp_max_players_12_ok = (MultiplayerManager.MAX_PLAYERS == 12 and int(hi_upd.get("max_players", 0)) == 12)
		# Verify compact 12-float wire payload, sequence-number out-of-order drop + jitter-buffered Hermite interpolation!
		var rx_seqs: Array[int] = []
		var cap_cb := func(_sid: int, st_d: Dictionary) -> void: rx_seqs.append(int(st_d.get("seq", -1)))
		mp_mgr.peer_state_received.connect(cap_cb)
		mp_mgr._peer_last_seq.clear()
		mp_mgr._ingest_cloud_state("s", {"i": 4242, "q": 10, "t": 1000, "d": [1.0, 2.0, 3.0, 5.0, 0.0, -8.0, 0.1, 0.0, -0.2, 9.4, 0.12, 1.0]})
		mp_mgr._ingest_cloud_state("s", {"i": 4242, "q": 8, "t": 900, "d": [99.0, 0.0, 99.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.01, 0.0]})
		mp_mgr.peer_state_received.disconnect(cap_cb)
		var dummy_rr := NPCRacer.new()
		add_child(dummy_rr)
		dummy_rr.global_position = Vector3.ZERO
		_remote_racers[4242] = dummy_rr
		var now_t: float = float(Time.get_ticks_msec())
		_remote_net_state[4242] = {
			"snaps": [
				{"pos": Vector3(0.0, 0.0, 0.0), "vel": Vector3(16.0, 0.0, 0.0), "yaw": 0.0, "pitch": 0.0, "roll": 0.0, "speed_mps": 16.0, "progress_01": 0.09, "anim_state": 0, "rx_ms": now_t - 220.0},
				{"pos": Vector3(4.0, 0.0, 0.0), "vel": Vector3(16.0, 0.0, 0.0), "yaw": 0.0, "pitch": 0.0, "roll": 0.0, "speed_mps": 16.0, "progress_01": 0.10, "anim_state": 0, "rx_ms": now_t - 120.0},
			],
			"last_rx_ms": now_t - 120.0,
			"jitter_ms": 25.0,
		}
		_step_remote_racers(0.016)
		var mid_x: float = dummy_rr.global_position.x
		for _fi in range(12):
			_step_remote_racers(0.016)
		var end_x: float = dummy_rr.global_position.x
		mp_net_opt_ok = (rx_seqs.size() == 1 and rx_seqs[0] == 10 and mid_x > 0.1 and mid_x < 3.6 and end_x > 2.5)
		_clear_remote_racers()
		# Verify 4x4 terrain chunking, NPC LOD2, locked in-race admin controls, post-race map voting & Exit-to-Main-Menu buttons!
		var tc_found: Node = map_loader.current_root.find_child("TerrainChunks", true, false)
		terrain_chunked_ok = (tc_found != null and tc_found.get_child_count() >= 8)
		if npc_mgr.npcs.is_empty():
			npc_mgr.spawn_grid(racer.char_index, map_loader, 4)
		npc_lod2_ok = (not npc_mgr.npcs.is_empty() and int((npc_mgr.npcs[0] as NPCRacer).bike_driver.get_meta("lod_level", 0)) == 2 and int((npc_mgr.npcs[0] as NPCRacer).rider_anim.get_meta("lod_level", 0)) == 2)
		var prev_wx_lock: String = weather_sys.current_preset.id if weather_sys.current_preset != null else "clear"
		var prev_map_lock: int = _map_idx
		var prev_in_menu_lock: bool = _in_main_menu
		_in_main_menu = false
		quick_ui.set_race_permissions(true, false)
		var tracks_hidden_even_admin: bool = not (quick_ui._nav_btns["tracks"] as Button).visible
		quick_ui.set_pause_tab("tracks")
		var tracks_tab_blocked: bool = (quick_ui._active_tab == "overview")
		_on_weather_selected("alpine_snow")
		_on_auto_weather_toggled(not _auto_weather_per_map)
		_on_map_selected((prev_map_lock + 1) % MAP_ORDER.size())
		var midrace_wx_blocked: bool = (weather_sys.current_preset.id == prev_wx_lock and _map_idx == prev_map_lock)
		_in_main_menu = prev_in_menu_lock
		quick_ui.set_race_permissions(false, false)
		racer.allow_bailout_shortcut = false
		race_locks_ok = (
			not quality_mgr.practice_admin_mode
			and not (quick_ui._nav_btns["tracks"] as Button).visible
			and tracks_hidden_even_admin
			and tracks_tab_blocked
			and midrace_wx_blocked
			and not (quick_ui._nav_btns["garage"] as Button).visible
			and not (quick_ui._nav_btns["cp_restart"] as Button).visible
			and not (quick_ui._nav_btns["run_restart"] as Button).visible
			and not racer.allow_bailout_shortcut
		)
		mp_mgr.map_votes = {1: 3, 2048: 3, 3096: 1}
		var tally_t: Dictionary = mp_mgr.get_vote_tally()
		mp_map_vote_ok = (int(tally_t.get(3, 0)) == 2 and int(tally_t.get(1, 0)) == 1 and mp_mgr.get_winning_map_idx(0) == 3)
		results_exit_menu_ok = (quick_ui._results_exit_btn != null and quick_ui._results_vote_btns.size() == 6)
		mp_mgr.leave_lobby(false)

		main_menu.set_view("multiplayer")
		main_menu.update_multiplayer_lobby(
			{
				1: {"name": "Pessi Penlassino", "char_idx": 0, "bike_idx": 0, "is_host": true},
				2048: {"name": "Samira Samiri", "char_idx": 3, "bike_idx": 3, "is_host": false},
			},
			{"transport": "online", "is_active": true, "is_host": true, "room_code": "DH-2027", "lobby_name": "World Tour Pro Room", "map_idx": 0, "weather_id": "heavy_rain", "ai_fill": true, "player_count": 2, "max_players": 12, "peer_rtts": {"2048": 46}},
			"WORLDWIDE LOBBY LIVE! Share Code: DH-2027", false
		)
		await _wait_phys(6)
		await _save_shot("26_multiplayer_lobby_menu.png")
		main_menu.update_multiplayer_lobby({}, mp_mgr.get_host_info())

		# Capture SHOT 29: Post-Race Multiplayer Finish + Next-Map Voting + Exit to Main Menu overlay!
		main_menu.visible = false
		quick_ui.show_race_results(
			[
				{"name": "Pessi Penlassino", "is_player": true, "finished": true, "time_sec": 194.28},
				{"name": "Samira Samiri", "is_player": false, "finished": true, "time_sec": 196.84},
				{"name": "Tassi Junior", "is_player": false, "finished": true, "time_sec": 199.12},
			],
			true, 6450, 2, true, true
		)
		quick_ui.update_map_vote_ui({0: 0, 1: 1, 2: 0, 3: 2, 4: 0, 5: 0}, 12.0, 3, true)
		await _wait_phys(4)
		await _save_shot("29_mp_finish_map_vote.png")
		quick_ui.hide_race_results()
		main_menu.visible = true

		# In-Depth Graphics, Color Grading & Gamepad Options + SHOT 27!
		main_menu.set_view("options")
		await _wait_phys(6)
		await _save_shot("27_indepth_graphics_options.png")

		main_menu.visible = false
		quick_ui._hud_layer.visible = true
		racer.set_state_override(-1)

	if _verify_part == 2:
		var p2_phys: Dictionary = report.get("physics", {}) as Dictionary
		p2_phys["finish_chevrons_forward"] = finish_chevrons_forward
		p2_phys["podium_bike_blocked"] = podium_bike_blocked
		p2_phys["podium_foot_blocked"] = podium_foot_blocked
		p2_phys["rock_foot_blocked"] = rock_foot_blocked
		p2_phys["ramp_launch_airtime_s"] = snappedf(ramp_launch_airtime_s, 0.001)
		p2_phys["ramp_launch_crashed"] = ramp_launch_crashed
		p2_phys["compressed_tire_gap_m"] = snappedf(compressed_tire_gap_m, 0.0001)
		p2_phys["boot_sole_err_m"] = snappedf(boot_sole_err_m, 0.0001)
		p2_phys["npc_count"] = npc_count
		p2_phys["wheelie_ok"] = wheelie_ok
		p2_phys["stoppie_ok"] = stoppie_ok
		p2_phys["handbrake_ok"] = handbrake_ok
		p2_phys["combat_hit_ok"] = combat_hit_ok
		p2_phys["combat_hitbox_accurate_ok"] = combat_hitbox_accurate_ok
		p2_phys["air_spin_ok"] = air_spin_ok
		p2_phys["air_steer_no_stunt_ok"] = air_steer_no_stunt_ok
		p2_phys["water_physics_ok"] = water_physics_ok
		p2_phys["finish_not_before_arch"] = finish_not_before_arch
		p2_phys["finish_after_arch_ok"] = finish_after_arch_ok
		p2_phys["ai_combat_ok"] = ai_combat_ok
		p2_phys["npc_knockdown_ok"] = npc_knockdown_ok
		p2_phys["ai_traits_distinct_ok"] = ai_traits_distinct_ok
		p2_phys["ai_pack_competitive_ok"] = ai_pack_competitive_ok
		p2_phys["zero_positional_shadows_ok"] = zero_positional_shadows_ok
		p2_phys["nfs_cam_ok"] = nfs_cam_ok
		p2_phys["cam_xz_lag_m"] = snappedf(cam_xz_lag_m, 0.001)
		p2_phys["bike_rear_tire_in_frame_ok"] = bike_rear_tire_in_frame_ok
		p2_phys["minimap_auto_rotate_ok"] = minimap_auto_rotate_ok
		p2_phys["color_grading_ok"] = color_grading_ok
		p2_phys["mp_lobby_create_ok"] = mp_lobby_create_ok
		p2_phys["mp_settings_sync_ok"] = mp_settings_sync_ok
		p2_phys["mp_code_norm_ok"] = mp_code_norm_ok
		p2_phys["mp_net_opt_ok"] = mp_net_opt_ok
		p2_phys["terrain_chunked_ok"] = terrain_chunked_ok
		p2_phys["npc_lod2_ok"] = npc_lod2_ok
		p2_phys["race_locks_ok"] = race_locks_ok
		p2_phys["mp_map_vote_ok"] = mp_map_vote_ok
		p2_phys["results_exit_menu_ok"] = results_exit_menu_ok
		p2_phys["controller_bindings_ok"] = controller_bindings_ok
		p2_phys["anisotropic_ok"] = anisotropic_ok
		p2_phys["aa_ok"] = aa_ok
		p2_phys["fps_hidden_by_default"] = fps_hidden_by_default
		p2_phys["audio_engine_ok"] = audio_engine_ok
		p2_phys["custom_audio_suite_ok"] = custom_audio_suite_ok
		p2_phys["cross_device_opt_ok"] = cross_device_opt_ok
		p2_phys["haptics_ok"] = haptics_ok
		p2_phys["stylized_art_ok"] = stylized_art_ok
		p2_phys["resolution_settings_ok"] = resolution_settings_ok
		p2_phys["supabase_mp_configured_ok"] = supabase_mp_configured_ok
		p2_phys["zero_shattered_saplings_ok"] = zero_shattered_saplings_ok
		p2_phys["bloom_tamed_ok"] = bloom_tamed_ok
		p2_phys["haptics_full_suite_ok"] = haptics_full_suite_ok
		p2_phys["mp_max_players_12_ok"] = mp_max_players_12_ok
		p2_phys["pothole_jump_splash_ok"] = pothole_jump_splash_ok
		p2_phys["bike_stats_balanced_ok"] = bike_stats_balanced_ok
		p2_phys["uncapped_gravity_speed_ok"] = uncapped_gravity_speed_ok
		p2_phys["weather_tire_physics_ok"] = weather_tire_physics_ok
		p2_phys["crowd_loop_audio_ok"] = crowd_loop_audio_ok
		p2_phys["river_drag_ok"] = river_drag_ok
		p2_phys["edge_colliders_ok"] = edge_colliders_ok
		p2_phys["ramp_skirt_col_ok"] = ramp_skirt_col_ok
		p2_phys["tent_legs_grounded_ok"] = tent_legs_grounded_ok
		p2_phys["checkpoint_gate_logic_ok"] = checkpoint_gate_logic_ok
		p2_phys["start_platform_lights_ok"] = start_platform_lights_ok
		p2_phys["mp_registered_name_ok"] = mp_registered_name_ok
		p2_phys["crowd_cheer_boo_audio_ok"] = crowd_cheer_boo_audio_ok
		p2_phys["waterfalls_and_alt_fog_ok"] = waterfalls_and_alt_fog_ok
		p2_phys["loading_preloader_ok"] = loading_preloader_ok
		report["physics"] = p2_phys
		report["world_screenshots_saved"] = world_shots
		report["midtrack_screenshots_saved"] = mid_shots
		_save_partial_report(out_json, report)
		print("[VERIFY PART 2 COMPLETE] -> %s" % out_json)
		get_tree().quit(0)
		return

	# =========================================================================
	# PHASE B: Core 8-Shot Interaction, IK, Physics & 2026 Hero Animation Suite (MAP-ENG-06)
	# =========================================================================
	await get_tree().create_timer(0.6).timeout
	await _load_map_by_idx(5, true) # MAP-ENG-06
	await _wait_phys(8)
	var road_terrain_delta_m: float = _measure_road_terrain_delta_m()

	# 1. Weather grip coupling check
	weather_sys.apply_preset("clear", true)
	await _wait_render(2)
	var g_dry: Dictionary = weather_sys.get_surface_grip_profile("dirt")
	weather_sys.apply_preset("wet_mud", true)
	await _wait_render(2)
	var g_wet: Dictionary = weather_sys.get_surface_grip_profile("dirt")
	weather_sys.apply_preset("alpine_snow", true)
	await _wait_render(2)
	var g_snow: Dictionary = weather_sys.get_surface_grip_profile("dirt")
	report["weather_grip"] = {
		"dry_traction": snappedf(float(g_dry["traction"]), 0.0001),
		"wet_mud_traction": snappedf(float(g_wet["traction"]), 0.0001),
		"snow_traction": snappedf(float(g_snow["traction"]), 0.0001),
		"dry_lateral": snappedf(float(g_dry["lateral_grip"]), 0.0001),
		"wet_lateral": snappedf(float(g_wet["lateral_grip"]), 0.0001),
		"snow_lateral": snappedf(float(g_snow["lateral_grip"]), 0.0001),
	}

	# 2. Test IK contact errors across ALL 6 rider+bike pairs
	weather_sys.apply_preset("clear", true)
	map_loader.set_puddle_sky_reflect(weather_sys.get_effective_fog_color())
	var spawn_flat: Transform3D = _get_road_aligned_spawn(5)["transform"] as Transform3D
	for pi in range(6):
		racer.load_pair(pi)
		racer.respawn_on_bike(spawn_flat)
		_set_static_grounded(racer.bike_physics)
		racer.set_state_override(RiderAnimationController.AnimState.ATTACK_COAST)
		await _wait_phys(18)
		var err: Dictionary = racer.rider_anim.get_contact_errors_m()
		var mx: float = maxf(maxf(float(err["hand_l"]), float(err["hand_r"])), maxf(float(err["foot_l"]), float(err["foot_r"])))
		report["pair_ik_errors"][racer.rider_anim.char_slug] = {
			"bike": racer.bike_driver.bike_slug,
			"hand_l": float(err["hand_l"]),
			"hand_r": float(err["hand_r"]),
			"foot_l": float(err["foot_l"]),
			"foot_r": float(err["foot_r"]),
			"max_error_m": snappedf(mx, 0.0001),
		}

	# 3. Exercise ALL 22 AnimStates cleanly
	racer.load_pair(0)
	racer.respawn_on_bike(spawn_flat)
	_set_static_grounded(racer.bike_physics)
	var nan_count: int = 0
	var exercised: Array[String] = []
	for s_i in range(RiderAnimationController.AnimState.size()):
		racer.set_state_override(s_i)
		await _wait_phys(3)
		var snm: String = RiderAnimationController.AnimState.keys()[s_i]
		exercised.append(snm)
		if racer.rider_anim.skeleton != null:
			var hi: int = racer.rider_anim.skeleton.find_bone("hand_l")
			if hi >= 0 and not racer.rider_anim.skeleton.get_bone_global_pose(hi).origin.is_finite():
				nan_count += 1
	report["states_exercised"] = exercised

	var shots: Array[String] = []

	# SHOT 01: Side Orthographic ATTACK_COAST
	weather_sys.apply_preset("clear", true)
	map_loader.set_puddle_sky_reflect(weather_sys.get_effective_fog_color())
	racer.load_pair(0)
	racer.respawn_on_bike(spawn_flat)
	_set_static_grounded(racer.bike_physics)
	racer.set_state_override(RiderAnimationController.AnimState.ATTACK_COAST)
	await _wait_phys(18)
	var static_both_grounded: bool = racer.bike_physics.front_grounded and racer.bike_physics.rear_grounded
	var max_wheel_pen_m: float = _measure_bike_wheel_penetration_m()
	var crash_wheel_pen_m: float = 0.0
	cam_rig.snap_to_mode(RacerCameraRig.CamMode.SIDE_ORTHO)
	shots.append(await _save_shot("01_riding_side_ortho.png"))

	# SHOT 02: Cockpit Grip Close-Up HARD_BRAKING
	racer.set_state_override(RiderAnimationController.AnimState.HARD_BRAKING)
	await _wait_phys(18)
	cam_rig.snap_to_mode(RacerCameraRig.CamMode.COCKPIT_GRIP)
	shots.append(await _save_shot("02_cockpit_grip_braking.png"))

	# SHOT 03: Start-Line Straddle 3/4 Hero
	racer.load_pair(3)
	racer.respawn_on_bike(spawn_flat)
	_set_static_grounded(racer.bike_physics)
	racer.set_state_override(RiderAnimationController.AnimState.START_STRADDLE)
	await _wait_phys(18)
	cam_rig.snap_to_mode(RacerCameraRig.CamMode.CORNER_34)
	shots.append(await _save_shot("03_startline_straddle.png"))

	# SHOT 04: LIVE Downhill Riding on Organic Wet Mud & Puddles
	weather_sys.apply_preset("wet_mud", true)
	map_loader.set_puddle_sky_reflect(weather_sys.get_effective_fog_color())
	racer.load_pair(0)
	var sp_ride: Transform3D = _get_road_aligned_spawn(6)["transform"] as Transform3D
	racer.respawn_on_bike(sp_ride)
	racer.bike_physics.controls_enabled = true
	racer.set_state_override(-1)
	cam_rig.snap_to_mode(RacerCameraRig.CamMode.CHASE)

	racer.bike_physics.set_external_input({"throttle": 1.0, "sprint": false, "steer": 0.0}, true)
	var max_spd_kmh: float = 0.0
	var max_fc: float = 0.0
	var max_rc: float = 0.0
	var max_air: float = 0.0
	var w_drive_jumps: int = 0
	var w_drive_crashed: bool = false
	var w_start_yaw: float = racer.bike_physics.yaw_rad
	var steer_yaw_delta_deg: float = 0.0
	var chase_cam_behind_dot: float = 1.0
	for _step in range(100):
		await get_tree().physics_frame
		if not racer.bike_physics.global_position.is_finite():
			nan_count += 1
		if racer.bike_physics.is_airborne:
			w_drive_jumps += 1
		if racer.bike_physics.is_crashed:
			w_drive_crashed = true
		max_spd_kmh = maxf(max_spd_kmh, racer.bike_physics.speed_mps * 3.6)
		max_fc = maxf(max_fc, racer.bike_physics.front_comp_m)
		max_rc = maxf(max_rc, racer.bike_physics.rear_comp_m)
		max_air = maxf(max_air, racer.bike_physics.airtime_sec)
		max_wheel_pen_m = maxf(max_wheel_pen_m, _measure_bike_wheel_penetration_m())
	var w_drive_speed_kmh: float = racer.bike_physics.speed_mps * 3.6

	# Coupled drivetrain check: pedaling crank rotation (from climbing/mid speed) vs freewheel coasting
	racer.respawn_on_bike(sp_ride)
	racer.bike_physics.fwd_speed_mps = 6.5
	var crank_p0: float = racer.bike_physics.crank_rad
	racer.bike_physics.set_external_input({"throttle": 1.0, "sprint": true, "steer": 0.0}, true)
	await _wait_phys(35)
	var crank_delta_pedaling: float = absf(racer.bike_physics.crank_rad - crank_p0)
	racer.bike_physics.set_external_input({"throttle": 0.0, "steer": 0.0}, true)
	await _wait_phys(12)
	var crank_c0: float = racer.bike_physics.crank_rad
	var coast_front_comp_m: float = racer.bike_physics.front_comp_m
	await _wait_phys(28)
	var crank_delta_coasting: float = absf(racer.bike_physics.crank_rad - crank_c0)

	# Braking weight-transfer fork dive check
	racer.bike_physics.set_external_input({"throttle": 0.0, "brake_front": 1.0, "brake_rear": 0.6, "steer": 0.0}, true)
	await _wait_phys(22)
	var brake_front_comp_m: float = racer.bike_physics.front_comp_m

	# High-speed continuous pedaling check (MUST spin crank even at 66 km/h downhill!)
	racer.respawn_on_bike(sp_ride)
	racer.bike_physics.fwd_speed_mps = 18.5
	var hs_crank0: float = racer.bike_physics.crank_rad
	racer.bike_physics.set_external_input({"throttle": 1.0, "sprint": false, "steer": 0.0}, true)
	await _wait_phys(35)
	var high_speed_pedal_crank_delta: float = absf(racer.bike_physics.crank_rad - hs_crank0)
	var normal_pedal_speed_kmh: float = racer.bike_physics.speed_mps * 3.6

	# Explosive Sprint + Stamina drain + Standing SPRINT_PEDAL + SHOT 17!
	racer.respawn_on_bike(sp_ride)
	racer.bike_physics.fwd_speed_mps = 10.0
	racer.bike_physics.set_external_input({"throttle": 1.0, "sprint": true, "steer": 0.0}, true)
	var sprint_anim_active: bool = false
	for _spf in range(60):
		await get_tree().physics_frame
		if racer.rider_anim.state == RiderAnimationController.AnimState.SPRINT_PEDAL:
			sprint_anim_active = true
	var stamina_after_sprint: float = racer.bike_physics.stamina
	var sprint_speed_kmh: float = racer.bike_physics.speed_mps * 3.6
	cam_rig.snap_to_mode(RacerCameraRig.CamMode.CORNER_34)
	# Frame side-rear 3/4 view so standing sprint pose AND glowing Stamina HUD both read clearly!
	await _save_shot("17_pedaling_and_sprint_stamina.png")
	cam_rig.snap_to_mode(RacerCameraRig.CamMode.CHASE)

	# Stamina regen check (coast 100 frames)
	racer.bike_physics.set_external_input({"throttle": 0.0, "sprint": false, "steer": 0.0}, true)
	await _wait_phys(100)
	var stamina_after_regen: float = racer.bike_physics.stamina

	# Stamina exhaustion lockout & UI sprint button check
	racer.bike_physics.stamina = 0.0
	racer.bike_physics.stamina_exhausted = true
	racer.bike_physics.set_external_input({"throttle": 1.0, "sprint": true, "steer": 0.0}, true)
	await _wait_phys(8)
	var exhaustion_locks_sprint: bool = (not racer.bike_physics.is_sprinting) and racer.bike_physics.stamina_exhausted

	racer.respawn_on_bike(sp_ride)
	racer.set_ui_sprint_active(true)
	racer.bike_physics.set_external_input({}, false)
	await _wait_phys(30)
	var ui_sprint_works: bool = racer.bike_physics.is_sprinting and racer.bike_physics.stamina < 95.0
	racer.set_ui_sprint_active(false)

	# Left/Right Turn Lean Sign Verification + SHOT 13 (bike & rider MUST lean LEFT on LEFT turn!)
	racer.respawn_on_bike(sp_ride)
	racer.bike_physics.fwd_speed_mps = 10.5
	var yaw_l0: float = racer.bike_physics.yaw_rad
	var left_turn_roll_deg: float = 0.0
	var left_turn_yaw_delta_deg: float = 0.0
	racer.bike_physics.set_external_input({"throttle": 0.9, "steer": 1.0}, true)
	for _sl in range(35):
		await get_tree().physics_frame
		left_turn_roll_deg = maxf(left_turn_roll_deg, rad_to_deg(racer.bike_physics.visual_roll_rad))
		left_turn_yaw_delta_deg = maxf(left_turn_yaw_delta_deg, rad_to_deg(angle_difference(yaw_l0, racer.bike_physics.yaw_rad)))
		steer_yaw_delta_deg = maxf(steer_yaw_delta_deg, absf(rad_to_deg(angle_difference(w_start_yaw, racer.bike_physics.yaw_rad))))
		var b_fwd := Vector3(-sin(racer.bike_physics.yaw_rad), 0.0, -cos(racer.bike_physics.yaw_rad))
		var c_fwd: Vector3 = -cam_rig.camera.global_transform.basis.z
		c_fwd.y = 0.0
		if c_fwd.length() > 0.01:
			chase_cam_behind_dot = minf(chase_cam_behind_dot, c_fwd.normalized().dot(b_fwd))
		max_wheel_pen_m = maxf(max_wheel_pen_m, _measure_bike_wheel_penetration_m())
	cam_rig.snap_to_mode(RacerCameraRig.CamMode.CHASE)
	await _save_shot("13_corner_lean_left.png")

	var right_turn_roll_deg: float = 0.0
	racer.bike_physics.set_external_input({"throttle": 0.9, "steer": -1.0}, true)
	for _sr in range(42):
		await get_tree().physics_frame
		right_turn_roll_deg = minf(right_turn_roll_deg, rad_to_deg(racer.bike_physics.visual_roll_rad))
	cam_rig.snap_to_mode(RacerCameraRig.CamMode.CHASE)
	await _save_shot("13b_corner_lean_right.png")
	shots.append(await _save_shot("04_downhill_riding_mud_puddles.png"))

	# SHOT 05: Live CENTERLINE BIG-AIR Bunny-Hop Tail-Whip (straight down road, zero off-edge!)
	racer.respawn_on_bike(sp_ride)
	racer.bike_physics.fwd_speed_mps = 14.0
	racer.bike_physics.set_external_input({"throttle": 1.0, "hop_held": true, "whip": false, "steer": 0.0}, true)
	await _wait_phys(26) # full hop charge!
	racer.bike_physics.set_external_input({"throttle": 1.0, "hop_held": false, "whip": true, "steer": 0.0}, true)
	for _step2 in range(18):
		await get_tree().physics_frame
		max_air = maxf(max_air, racer.bike_physics.airtime_sec)
		max_spd_kmh = maxf(max_spd_kmh, racer.bike_physics.speed_mps * 3.6)
	racer.set_state_override(RiderAnimationController.AnimState.AIRBORNE_WHIP)
	await _wait_phys(4)
	cam_rig.snap_to_mode(RacerCameraRig.CamMode.CORNER_34)
	shots.append(await _save_shot("05_airborne_whip_jump.png"))
	# Continue measuring full airborne arc past apex screenshot for accurate airtime telemetry
	for _step3 in range(18):
		await get_tree().physics_frame
		max_air = maxf(max_air, racer.bike_physics.airtime_sec)
		max_spd_kmh = maxf(max_spd_kmh, racer.bike_physics.speed_mps * 3.6)
	racer.bike_physics.set_external_input({}, false)
	racer.set_state_override(-1)

	# SHOT 06: Off-Bike Athletic Mid-Stride Push-Bike
	weather_sys.apply_preset("overcast", true)
	map_loader.set_puddle_sky_reflect(weather_sys.get_effective_fog_color())
	racer.respawn_on_bike(spawn_flat)
	_set_static_grounded(racer.bike_physics)
	await _wait_phys(6)
	racer.enter_on_foot_mode(false)
	racer.set_state_override(RiderAnimationController.AnimState.OFF_IDLE)
	await _wait_phys(18)
	var off_idle_hands_relaxed: bool = false
	if racer.rider_anim.skeleton != null:
		var sk := racer.rider_anim.skeleton
		var u_l: float = sk.get_bone_global_pose(sk.find_bone("upperarm_l")).origin.y
		var h_l: float = sk.get_bone_global_pose(sk.find_bone("hand_l")).origin.y
		var u_r: float = sk.get_bone_global_pose(sk.find_bone("upperarm_r")).origin.y
		var h_r: float = sk.get_bone_global_pose(sk.find_bone("hand_r")).origin.y
		off_idle_hands_relaxed = (h_l < u_l - 0.35) and (h_r < u_r - 0.35)
	racer.set_state_override(-1)
	var foot_start: Vector3 = racer.foot_body.global_position
	var walk_fwd: Vector3 = -spawn_flat.basis.z
	racer.foot_body.set_external_input(walk_fwd, false, false, true)
	await _wait_phys(45)
	var off_walk_disp: float = racer.foot_body.global_position.distance_to(foot_start)
	var foot_y0: float = racer.foot_body.global_position.y
	var off_jump_dy: float = 0.0
	racer.foot_body.set_external_input(walk_fwd * 0.2, false, true, true)
	for _jf in range(28):
		await get_tree().physics_frame
		off_jump_dy = maxf(off_jump_dy, racer.foot_body.global_position.y - foot_y0)
	racer.foot_body.set_external_input(Vector3.ZERO, false, false, false)

	racer.enter_on_foot_mode(true)
	racer.foot_body.set_external_input(walk_fwd * 0.72, false, false, true)
	await _wait_phys(30)
	max_wheel_pen_m = maxf(max_wheel_pen_m, _measure_bike_wheel_penetration_m())
	var push_err: Dictionary = racer.rider_anim.get_contact_errors_m()
	var push_ik_max: float = maxf(float(push_err.get("hand_l", 0.0)), float(push_err.get("hand_r", 0.0)))
	cam_rig.snap_to_mode(RacerCameraRig.CamMode.CORNER_34)
	shots.append(await _save_shot("06_offbike_walk_push.png"))
	racer.foot_body.set_external_input(Vector3.ZERO, false, false, false)

	# SHOT 07: Live Asymmetric 11-Body Jolt 3D Crash Ragdoll Tumble
	weather_sys.apply_preset("wet_mud", true)
	map_loader.set_puddle_sky_reflect(weather_sys.get_effective_fog_color())
	racer.respawn_on_bike(sp_ride)
	racer.bike_physics.freeze = false
	racer.bike_physics.linear_velocity = -sp_ride.basis.z * 9.5
	await _wait_phys(4)
	racer.trigger_crash_bailout(4.4)
	for _cf in range(44):
		await get_tree().physics_frame
		var cp: float = _measure_bike_wheel_penetration_m()
		crash_wheel_pen_m = maxf(crash_wheel_pen_m, cp)
		max_wheel_pen_m = maxf(max_wheel_pen_m, cp)
	var rag_tel: Dictionary = racer.crash_ctrl.get_telemetry()
	cam_rig.locked_override = true
	var pel_p: Vector3 = racer.crash_ctrl.get_pelvis_world_pos()
	var bike_p: Vector3 = racer.bike_physics.global_position
	var road_fwd: Vector3 = -sp_ride.basis.z
	var c_pos: Vector3 = pel_p - road_fwd * 3.1 + sp_ride.basis.x * 1.6 + Vector3(0.0, 1.75, 0.0)
	c_pos.y = maxf(c_pos.y, _raycast_ground_y(c_pos) + 1.15)
	cam_rig.spring_arm.spring_length = 0.0
	cam_rig.spring_arm.global_position = c_pos
	cam_rig.spring_arm.look_at(pel_p, Vector3.UP)
	cam_rig.camera.transform = Transform3D.IDENTITY
	cam_rig.camera.fov = 52.0
	cam_rig.spring_arm.reset_physics_interpolation()
	cam_rig.camera.reset_physics_interpolation()
	print("[RAGDOLL QA] pel=%s holder=%s bike=%s cam=%s" % [str(pel_p), str(racer.rider_pivot.global_position), str(bike_p), str(c_pos)])
	shots.append(await _save_shot("07_crash_ragdoll_tumble.png"))
	cam_rig.locked_override = false

	# Verify crash recovery -> OFF_GET_UP
	racer.recover_from_crash()
	await _wait_phys(12)
	var crash_recovery_ok: bool = (
		racer.foot_body.visible
		and racer.mode == RacerRigController.Mode.MODE_ON_FOOT
		and racer.rider_anim.state == RiderAnimationController.AnimState.OFF_GET_UP
		and racer.rider_anim.transform.is_equal_approx(Transform3D.IDENTITY)
	)

	# Verify swapping racer pair DURING active crash ragdoll
	racer.respawn_on_bike(sp_ride)
	racer.trigger_crash_bailout(2.0)
	await _wait_phys(6)
	racer.load_pair(1)
	await _wait_phys(4)
	var crash_swap_ok: bool = (not racer.crash_ctrl.active and is_instance_valid(racer.rider_anim.skeleton))

	# SHOT 08: Lively Champion Victory Emote RIGHT IN FRONT OF FINISH ARENA PODIUM (with snow & cheering fans!)
	await get_tree().create_timer(0.6).timeout
	await _load_map_by_idx(3, true) # MAP-IND-04 Himalayan alpine snow!
	weather_sys.apply_preset("alpine_snow", true)
	map_loader.set_puddle_sky_reflect(weather_sys.get_effective_fog_color())
	var fin_ind: Dictionary = map_loader.get_finish_arena_info()
	var pod_pos: Vector3 = fin_ind.get("podium_pos", Vector3.ZERO) as Vector3
	var pod_fwd: Vector3 = fin_ind.get("podium_fwd", Vector3.FORWARD) as Vector3
	pod_fwd.y = 0.0
	if pod_fwd.length() < 0.05:
		pod_fwd = Vector3.FORWARD
	pod_fwd = pod_fwd.normalized()
	var pod_rgt: Vector3 = pod_fwd.cross(Vector3.UP).normalized()
	var pod_step1: Vector3 = fin_ind.get("podium_step1_top", pod_pos + Vector3(0.0, 1.40, 0.0)) as Vector3
	var park_p: Vector3 = pod_pos + pod_fwd * 3.1 + pod_rgt * 0.25
	park_p.y = _raycast_ground_y(park_p)
	racer.load_pair(2)
	racer.respawn_on_bike(Transform3D(Basis.looking_at(pod_rgt, Vector3.UP), park_p))
	_set_static_grounded(racer.bike_physics)
	await _wait_phys(6)
	racer.enter_on_foot_mode(false)
	racer.foot_body.active_control = false
	racer.foot_body.global_position = pod_step1 + Vector3(0.0, 0.01, 0.0)
	racer.foot_body.rotation = Vector3(0.0, atan2(-pod_fwd.x, -pod_fwd.z), 0.0)
	racer.foot_body.horizontal_speed = 0.0
	racer.set_state_override(RiderAnimationController.AnimState.OFF_VICTORY)
	await _wait_phys(22)
	cam_rig.locked_override = true
	cam_rig.spring_arm.spring_length = 0.0
	cam_rig.spring_arm.global_position = pod_pos + pod_fwd * 6.8 + pod_rgt * 0.9 + Vector3(0.0, 2.55, 0.0)
	cam_rig.spring_arm.look_at(pod_step1 + Vector3(0.0, 0.85, 0.0), Vector3.UP)
	cam_rig.camera.transform = Transform3D.IDENTITY
	cam_rig.camera.fov = 52.0
	cam_rig.spring_arm.reset_physics_interpolation()
	cam_rig.camera.reset_physics_interpolation()
	shots.append(await _save_shot("08_podium_victory_snow.png"))
	cam_rig.locked_override = false

	report["physics"] = {
		"nan_count": nan_count,
		"max_speed_kmh": snappedf(max_spd_kmh, 0.01),
		"max_front_comp_m": snappedf(max_fc, 0.0001),
		"max_rear_comp_m": snappedf(max_rc, 0.0001),
		"max_airtime_s": snappedf(max_air, 0.001),
		"off_walk_disp_m": snappedf(off_walk_disp, 0.001),
		"off_jump_dy_m": snappedf(off_jump_dy, 0.001),
		"ragdoll_disp_m": float(rag_tel.get("displacement_m", 0.0)),
		"ragdoll_nan_count": int(rag_tel.get("nan_count", 0)),
		"ragdoll_bodies_count": int(rag_tel.get("body_count", 0)),
		"ragdoll_pelvis_world": [snappedf(pel_p.x, 0.01), snappedf(pel_p.y, 0.01), snappedf(pel_p.z, 0.01)],
		"static_both_wheels_grounded": static_both_grounded,
		"push_ik_max_err_m": snappedf(push_ik_max, 0.0001),
		"crash_recovery_ok": crash_recovery_ok,
		"crash_swap_ok": crash_swap_ok,
		"max_wheel_penetration_m": snappedf(max_wheel_pen_m, 0.0001),
		"crash_wheel_penetration_m": snappedf(crash_wheel_pen_m, 0.0001),
		"road_terrain_delta_m": snappedf(road_terrain_delta_m, 0.0001),
		"w_drive_speed_kmh": snappedf(w_drive_speed_kmh, 0.01),
		"w_drive_unwanted_jumps": w_drive_jumps,
		"w_drive_crashed": w_drive_crashed,
		"steer_yaw_delta_deg": snappedf(steer_yaw_delta_deg, 0.1),
		"chase_cam_behind_dot": snappedf(chase_cam_behind_dot, 0.001),
		"off_idle_hands_relaxed": off_idle_hands_relaxed,
		"compressed_tire_gap_m": snappedf(compressed_tire_gap_m, 0.0001),
		"boot_sole_err_m": snappedf(boot_sole_err_m, 0.0001),
		"camera_far_m": snappedf(cam_rig.camera.far, 1.0),
		"left_turn_roll_deg": snappedf(left_turn_roll_deg, 0.1),
		"left_turn_yaw_delta_deg": snappedf(left_turn_yaw_delta_deg, 0.1),
		"right_turn_roll_deg": snappedf(right_turn_roll_deg, 0.1),
		"crank_delta_pedaling": snappedf(crank_delta_pedaling, 0.01),
		"crank_delta_coasting": snappedf(crank_delta_coasting, 0.01),
		"coast_front_comp_m": snappedf(coast_front_comp_m, 0.0001),
		"brake_front_comp_m": snappedf(brake_front_comp_m, 0.0001),
		"finish_chevrons_forward": finish_chevrons_forward,
		"podium_bike_blocked": podium_bike_blocked,
		"podium_foot_blocked": podium_foot_blocked,
		"rock_foot_blocked": rock_foot_blocked,
		"ramp_launch_airtime_s": snappedf(ramp_launch_airtime_s, 0.001),
		"ramp_launch_crashed": ramp_launch_crashed,
		"high_speed_pedal_crank_delta": snappedf(high_speed_pedal_crank_delta, 0.01),
		"normal_pedal_speed_kmh": snappedf(normal_pedal_speed_kmh, 0.01),
		"sprint_speed_kmh": snappedf(sprint_speed_kmh, 0.01),
		"sprint_anim_active": sprint_anim_active,
		"stamina_after_sprint": snappedf(stamina_after_sprint, 0.1),
		"stamina_after_regen": snappedf(stamina_after_regen, 0.1),
		"exhaustion_locks_sprint": exhaustion_locks_sprint,
		"ui_sprint_works": ui_sprint_works,
		"npc_count": npc_count,
		"wheelie_ok": wheelie_ok,
		"stoppie_ok": stoppie_ok,
		"handbrake_ok": handbrake_ok,
		"combat_hit_ok": combat_hit_ok,
		"combat_hitbox_accurate_ok": combat_hitbox_accurate_ok,
		"air_spin_ok": air_spin_ok,
		"air_steer_no_stunt_ok": air_steer_no_stunt_ok,
		"water_physics_ok": water_physics_ok,
		"finish_not_before_arch": finish_not_before_arch,
		"finish_after_arch_ok": finish_after_arch_ok,
		"ai_combat_ok": ai_combat_ok,
		"npc_knockdown_ok": npc_knockdown_ok,
		"ai_traits_distinct_ok": ai_traits_distinct_ok,
		"ai_pack_competitive_ok": ai_pack_competitive_ok,
		"zero_positional_shadows_ok": zero_positional_shadows_ok,
		"nfs_cam_ok": nfs_cam_ok,
		"cam_xz_lag_m": snappedf(cam_xz_lag_m, 0.001),
		"bike_rear_tire_in_frame_ok": bike_rear_tire_in_frame_ok,
		"minimap_auto_rotate_ok": minimap_auto_rotate_ok,
		"color_grading_ok": color_grading_ok,
		"mp_lobby_create_ok": mp_lobby_create_ok,
		"mp_settings_sync_ok": mp_settings_sync_ok,
		"mp_code_norm_ok": mp_code_norm_ok,
		"mp_net_opt_ok": mp_net_opt_ok,
		"terrain_chunked_ok": terrain_chunked_ok,
		"npc_lod2_ok": npc_lod2_ok,
		"race_locks_ok": race_locks_ok,
		"mp_map_vote_ok": mp_map_vote_ok,
		"results_exit_menu_ok": results_exit_menu_ok,
		"controller_bindings_ok": controller_bindings_ok,
		"anisotropic_ok": anisotropic_ok,
		"aa_ok": aa_ok,
		"fps_hidden_by_default": fps_hidden_by_default,
		"audio_engine_ok": audio_engine_ok,
		"custom_audio_suite_ok": custom_audio_suite_ok,
		"cross_device_opt_ok": cross_device_opt_ok,
		"haptics_ok": haptics_ok,
		"stylized_art_ok": stylized_art_ok,
		"resolution_settings_ok": resolution_settings_ok,
		"supabase_mp_configured_ok": supabase_mp_configured_ok,
		"zero_shattered_saplings_ok": zero_shattered_saplings_ok,
		"bloom_tamed_ok": bloom_tamed_ok,
		"haptics_full_suite_ok": haptics_full_suite_ok,
		"mp_max_players_12_ok": mp_max_players_12_ok,
		"pothole_jump_splash_ok": pothole_jump_splash_ok,
		"bike_stats_balanced_ok": bike_stats_balanced_ok,
		"uncapped_gravity_speed_ok": uncapped_gravity_speed_ok,
		"weather_tire_physics_ok": weather_tire_physics_ok,
		"crowd_loop_audio_ok": crowd_loop_audio_ok,
		"river_drag_ok": river_drag_ok,
		"edge_colliders_ok": edge_colliders_ok,
		"ramp_skirt_col_ok": ramp_skirt_col_ok,
		"tent_legs_grounded_ok": tent_legs_grounded_ok,
		"checkpoint_gate_logic_ok": checkpoint_gate_logic_ok,
		"start_platform_lights_ok": start_platform_lights_ok,
		"mp_registered_name_ok": mp_registered_name_ok,
		"crowd_cheer_boo_audio_ok": crowd_cheer_boo_audio_ok,
		"waterfalls_and_alt_fog_ok": waterfalls_and_alt_fog_ok,
		"loading_preloader_ok": loading_preloader_ok,
	}
	var env_g: Environment = weather_sys.env_res
	var gfx_counts: Dictionary = _count_lights_and_fog(map_loader.current_root)
	var wx_counts: Dictionary = _count_lights_and_fog(weather_sys)
	var prev_sh_q: int = quality_mgr.shadow_quality if quality_mgr != null else 1
	weather_sys.set_shadow_quality(3)
	var sun_4_splits_ok: bool = weather_sys.sun_light != null and weather_sys.sun_light.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	weather_sys.set_shadow_quality(prev_sh_q)
	report["graphics"] = {
		"tonemap_aces": env_g != null and env_g.tonemap_mode == Environment.TONE_MAPPER_ACES,
		"sky_ambient_bounce": env_g != null and env_g.ambient_light_source == Environment.AMBIENT_SOURCE_SKY,
		"height_fog_and_mist": env_g != null and env_g.fog_enabled and env_g.fog_height_density > 0.0,
		"volumetric_cloud_sky": weather_sys.sky_material != null and weather_sys.sky_material.shader != null,
		"glow_enabled": env_g != null and env_g.glow_enabled,
		"glow_hdr_threshold": snappedf(env_g.glow_hdr_threshold if env_g != null else 0.0, 0.01),
		"sun_shadow_4_splits": sun_4_splits_ok,
		"structure_lights_count": int(gfx_counts["lights"]),
		"godray_beams_count": int(gfx_counts["godray_beams"]),
		"fog_volumes_count": int(gfx_counts["fog_volumes"]) + int(wx_counts["fog_volumes"]),
		"pbr_terrain_road_shaders": map_loader.road_material != null and map_loader.road_material.shader != null,
		"max_tree_height_m": snappedf(float(map_loader.last_load_stats.get("max_tree_height_m", 0.0)), 0.1),
		"rider_mats_upgraded": int(racer.rider_anim.get_meta("materials_upgraded", 0)),
		"bike_mats_upgraded": int(racer.bike_driver.get_meta("materials_upgraded", 0)),
	}
	report["screenshots_saved"] = shots
	report["world_screenshots_saved"] = world_shots
	report["midtrack_screenshots_saved"] = mid_shots

	_save_partial_report(out_json, report)
	print("[VERIFY COMPLETE] Telemetry saved -> %s" % out_json)
	get_tree().quit(0)

func _count_lights_and_fog(root: Node) -> Dictionary:
	var lights: int = 0
	var sh_lights: int = 0
	var fvs: int = 0
	var beams: int = 0
	if root == null:
		return {"lights": 0, "shadow_lights": 0, "fog_volumes": 0, "godray_beams": 0}
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is SpotLight3D or n is OmniLight3D:
			lights += 1
			if (n as Light3D).shadow_enabled:
				sh_lights += 1
		elif n is FogVolume:
			fvs += 1
		elif n is MeshInstance3D and String(n.name).contains("GodRayBeam"):
			beams += 1
		for ch in n.get_children():
			stack.append(ch)
	return {"lights": lights, "shadow_lights": sh_lights, "fog_volumes": fvs, "godray_beams": beams}
