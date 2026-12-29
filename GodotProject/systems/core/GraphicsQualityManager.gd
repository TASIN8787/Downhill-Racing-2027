class_name GraphicsQualityManager
extends RefCounted

## Scalable Multi-Hardware Graphics Quality Tier Manager for Downhill Racing 2027.
## Auto-detects Potato/Legacy GPUs (Intel UHD/HD, AMD Vega/R5/R7, NVIDIA GT/MX, <=4 threads),
## Modern iGPUs (Intel Iris Xe, Radeon 660M/680M/760M/780M/890M), Entry/Mid dGPUs (GTX 1050-1660,
## RX 570-590, RX 5500, target 1080p 60 FPS Fixed Lighting), Performance dGPUs (RX 6600-7700, Arc),
## and Enthusiast GPUs. Includes zero-allocation Adaptive Dynamic Resolution.

enum QualityTier { LOW_IGPU, MEDIUM, HIGH, ULTRA }

const SETTINGS_PATH: String = "user://settings.cfg"
const TIER_NAMES: Array[String] = [
	"Low (iGPU Safe)",
	"Medium (1080p 60)",
	"High (1080p 60)",
	"Ultra",
]
const RESOLUTION_PRESETS: Array[Vector2i] = [
	Vector2i(1280, 720),
	Vector2i(1366, 768),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
	Vector2i(2560, 1440),
]
const RESOLUTION_LABELS: Array[String] = ["1280×720", "1366×768", "1600×900", "1920×1080", "2560×1440"]
const DISPLAY_MODE_NAMES: Array[String] = ["Windowed", "Borderless", "Fullscreen"]
const FPS_CAP_VALUES: Array[int] = [60, 90, 120, 144, 0]
const FPS_CAP_LABELS: Array[String] = ["60 FPS", "90 FPS", "120 FPS", "144 FPS", "Uncapped"]

var current_tier: int = QualityTier.LOW_IGPU
var current_vsync_mode: int = DisplayServer.VSYNC_ENABLED
var resolution_idx: int = 0
var display_mode: int = 1 # 0=Windowed, 1=Borderless Fullscreen (default: smooth Alt-Tab!), 2=Fullscreen
var fps_cap_idx: int = 0 # Default 60 FPS lock for rock-solid frame pacing; 15 FPS when unfocused!
var _window_focused: bool = true
var render_scale: float = 0.85
var shadow_quality: int = 1
var vegetation_density: float = 0.80
var draw_distance_scale: float = 0.85
var pom_quality: int = 0
var cloud_quality: int = 1
var anisotropic_level: int = 2 # 0=Off, 1=2x, 2=4x, 3=8x, 4=16x
var aa_mode: int = 1 # 0=Off, 1=FXAA, 2=MSAA 2x, 3=MSAA 4x
var white_balance_mode: int = 0 # 0=Auto Map, 1=Cool, 2=Warm, 3=Daylight
var motion_blur_level: int = 1
var motion_blur_enabled: bool = true
var bloom_level: int = 1
var camera_style: int = 0 # 0=Pro Chase, 1=Close Chase, 2=Handlebar POV, 3=Cinematic Drift
var camera_fov: float = 64.0
var camera_height: float = 0.45 # -0.30m (Low) .. +0.85m (High) chase camera height slider!
var player_name: String = "" # Registered multiplayer / racer display name
var show_fps: bool = false # HIDDEN by default per user request!
var music_volume: float = 0.75
var sfx_volume: float = 0.90
var haptics_enabled: bool = true
var practice_admin_mode: bool = false # Locked OFF by default; unlock only in Main Menu Options!
var detected_gpu_name: String = ""
var detected_cpu_threads: int = 4
var is_forward_plus: bool = false
var is_potato_hardware: bool = false
var dynamic_res_enabled: bool = true
var shader_detail_level: int = 1 # 0=Low/Fast, 1=Balanced, 2=Full

# Rolling Adaptive Dynamic Resolution state (zero per-frame heap allocations)
var _drs_accum_t: float = 0.0
var _drs_frames: int = 0
var _drs_active_scale: float = 0.85
var _drs_high_fps_streak: int = 0

func _init() -> void:
	detected_gpu_name = RenderingServer.get_video_adapter_name()
	detected_cpu_threads = maxi(1, OS.get_processor_count())
	is_forward_plus = (RenderingServer.get_current_rendering_method() == "forward_plus")
	_load_or_detect()

func _detect_default_tier() -> int:
	var low_gpu: String = detected_gpu_name.to_lower()
	is_potato_hardware = false

	# Enthusiast GPUs
	if (
		low_gpu.contains("rtx 3080") or low_gpu.contains("rtx 3090")
		or low_gpu.contains("rtx 4070") or low_gpu.contains("rtx 4080") or low_gpu.contains("rtx 4090")
		or low_gpu.contains("rtx 50")
		or low_gpu.contains("rx 7800") or low_gpu.contains("rx 7900")
		or low_gpu.contains("rx 6800") or low_gpu.contains("rx 6900")
		or low_gpu.contains("rx 9070")
	):
		return QualityTier.ULTRA

	# Performance Dedicated GPUs (1080p 60 FPS High target)
	if (
		low_gpu.contains("rtx 3060") or low_gpu.contains("rtx 3070")
		or low_gpu.contains("rtx 4050") or low_gpu.contains("rtx 4060")
		or low_gpu.contains("rx 6600") or low_gpu.contains("rx 6700")
		or low_gpu.contains("rx 7600") or low_gpu.contains("rx 7700")
		or low_gpu.contains("arc a750") or low_gpu.contains("arc a770") or low_gpu.contains("arc b580")
	):
		return QualityTier.HIGH

	# Entry / Mid Dedicated GPUs (GTX 1650 / 1660 / 1060 / 1070 / RX 570-590 / RX 5500 -> 1080p 60 FPS Medium)
	if (
		low_gpu.contains("gtx 10") or low_gpu.contains("gtx 16")
		or low_gpu.contains("rtx 20") or low_gpu.contains("rtx 3050")
		or low_gpu.contains("rx 570") or low_gpu.contains("rx 580") or low_gpu.contains("rx 590")
		or low_gpu.contains("rx 5500") or low_gpu.contains("rx 6500")
		or low_gpu.contains("radeon rx")
	):
		return QualityTier.MEDIUM

	# Potato / Legacy integrated & low-power laptops (UHD/HD/Vega/GT/MX or <=4-thread iGPU)
	var is_iris_or_modern_igpu: bool = (
		low_gpu.contains("iris") or low_gpu.contains("arc")
		or low_gpu.contains("660m") or low_gpu.contains("680m")
		or low_gpu.contains("760m") or low_gpu.contains("780m") or low_gpu.contains("890m")
	)
	var is_legacy_igpu: bool = (
		low_gpu.contains("uhd") or low_gpu.contains("intel(r) hd") or low_gpu.contains("hd graphics")
		or low_gpu.contains("gma") or low_gpu.contains("pentium") or low_gpu.contains("celeron")
		or low_gpu.contains("vega 3") or low_gpu.contains("vega 6") or low_gpu.contains("vega 8")
		or low_gpu.contains("vega") or low_gpu.contains("radeon r5") or low_gpu.contains("radeon r7")
		or low_gpu.contains("geforce gt") or low_gpu.contains("geforce mx")
		or low_gpu.contains("gtx 750") or low_gpu.contains("gtx 850") or low_gpu.contains("gtx 860")
		or low_gpu.contains("gtx 950") or low_gpu.contains("gtx 960")
	)
	if is_legacy_igpu or (low_gpu.contains("intel") and not is_iris_or_modern_igpu) or (not is_iris_or_modern_igpu and detected_cpu_threads <= 4):
		is_potato_hardware = true
		return QualityTier.LOW_IGPU

	if is_iris_or_modern_igpu or low_gpu.contains("intel"):
		return QualityTier.LOW_IGPU

	return QualityTier.MEDIUM

func get_hardware_summary() -> String:
	var gpu_short: String = detected_gpu_name if not detected_gpu_name.is_empty() else "Unknown GPU"
	var renderer_lbl: String = "Forward+" if is_forward_plus else "Fixed Lighting"
	return "%s • %d Threads • %s" % [gpu_short, detected_cpu_threads, renderer_lbl]

func _load_or_detect() -> void:
	var def_tier: int = _detect_default_tier()
	var def_res_idx: int = 0 if def_tier == QualityTier.LOW_IGPU else 3 # 1280x720 iGPU, 1920x1080 dGPU
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		var perf_ver: int = int(cfg.get_value("graphics", "perf_tune_ver", 1))
		current_tier = clampi(int(cfg.get_value("graphics", "quality_tier", def_tier)), 0, 3)
		current_vsync_mode = clampi(int(cfg.get_value("graphics", "vsync_mode", DisplayServer.VSYNC_ENABLED)), 0, 2)
		if perf_ver < 3 and current_vsync_mode == DisplayServer.VSYNC_ADAPTIVE:
			current_vsync_mode = DisplayServer.VSYNC_ENABLED
		resolution_idx = clampi(int(cfg.get_value("display", "resolution_idx", def_res_idx)), 0, RESOLUTION_PRESETS.size() - 1)
		display_mode = clampi(int(cfg.get_value("display", "display_mode", 1)), 0, 2)
		fps_cap_idx = clampi(int(cfg.get_value("display", "fps_cap_idx", 0)), 0, FPS_CAP_VALUES.size() - 1)
		if perf_ver < 3:
			fps_cap_idx = 0 # Enforce constant 60 FPS lock for rock-solid frame pacing!
		render_scale = clampf(float(cfg.get_value("graphics", "render_scale", 0.75 if is_potato_hardware else (0.85 if def_tier == 0 else 1.0))), 0.5, 1.0)
		shadow_quality = clampi(int(cfg.get_value("graphics", "shadow_quality", 1 if def_tier == 0 else 2)), 0, 4)
		vegetation_density = clampf(float(cfg.get_value("graphics", "vegetation_density", 0.55 if is_potato_hardware else (0.80 if def_tier == 0 else (0.90 if def_tier == 1 else 1.00)))), 0.25, 1.0)
		draw_distance_scale = clampf(float(cfg.get_value("graphics", "draw_distance_scale", 0.75 if is_potato_hardware else (0.85 if def_tier == 0 else (1.00 if def_tier == 1 else 1.15)))), 0.55, 1.6)
		pom_quality = clampi(int(cfg.get_value("graphics", "pom_quality", 0 if def_tier <= 2 else 1)), 0, 2)
		cloud_quality = clampi(int(cfg.get_value("graphics", "cloud_quality", 0 if is_potato_hardware else (1 if def_tier <= 2 else 2))), 0, 3)
		anisotropic_level = clampi(int(cfg.get_value("graphics", "anisotropic_level", 2 if def_tier == 0 else 3)), 0, 4)
		aa_mode = clampi(int(cfg.get_value("graphics", "aa_mode", 0 if is_potato_hardware else 1)), 0, 3)
		white_balance_mode = clampi(int(cfg.get_value("graphics", "white_balance_mode", 0)), 0, 3)
		motion_blur_level = clampi(int(cfg.get_value("graphics", "motion_blur_level", 0)), 0, 2)
		if perf_ver < 3 and current_tier <= QualityTier.HIGH:
			# Migrate v1.0.7 RTX 3060 HIGH bottleneck defaults (FBO motion blur, 8-step clouds, 4-step POM) to locked-60 defaults!
			motion_blur_level = 0
			pom_quality = 0
			cloud_quality = mini(cloud_quality, 1)
		motion_blur_enabled = (motion_blur_level > 0)
		bloom_level = clampi(int(cfg.get_value("graphics", "bloom_level", 1)), 0, 3)
		dynamic_res_enabled = bool(cfg.get_value("graphics", "dynamic_res_enabled", is_forward_plus and def_tier <= QualityTier.MEDIUM))
		camera_style = clampi(int(cfg.get_value("graphics", "camera_style", 0)), 0, 3)
		camera_fov = clampf(float(cfg.get_value("graphics", "camera_fov", 64.0)), 58.0, 78.0)
		var ch_def_ver: int = int(cfg.get_value("graphics", "cam_height_default_ver", 1))
		camera_height = clampf(float(cfg.get_value("graphics", "camera_height", 0.45)), -0.30, 0.85)
		if ch_def_ver < 2 and absf(camera_height - 0.18) < 0.015:
			camera_height = 0.45
		player_name = String(cfg.get_value("profile", "player_name", "")).strip_edges()
		show_fps = bool(cfg.get_value("graphics", "show_fps", false))
		music_volume = clampf(float(cfg.get_value("audio", "music_volume", 0.75)), 0.0, 1.0)
		sfx_volume = clampf(float(cfg.get_value("audio", "sfx_volume", 0.90)), 0.0, 1.0)
		haptics_enabled = bool(cfg.get_value("controls", "haptics_enabled", true))
		practice_admin_mode = bool(cfg.get_value("gameplay", "practice_admin_mode", false))
		shader_detail_level = 0 if (is_potato_hardware and current_tier == QualityTier.LOW_IGPU) else (1 if current_tier <= QualityTier.HIGH else 2)
	else:
		current_tier = def_tier
		resolution_idx = def_res_idx
		_populate_defaults_for_tier(current_tier)
	_drs_active_scale = render_scale

func _populate_defaults_for_tier(t: int) -> void:
	match clampi(t, 0, 3):
		QualityTier.LOW_IGPU:
			if is_potato_hardware:
				render_scale = 0.75; shadow_quality = 1; vegetation_density = 0.55; draw_distance_scale = 0.75
				pom_quality = 0; cloud_quality = 0; bloom_level = 1; motion_blur_level = 0
				anisotropic_level = 2; aa_mode = 0; dynamic_res_enabled = is_forward_plus; shader_detail_level = 0
			else:
				render_scale = 0.85; shadow_quality = 1; vegetation_density = 0.80; draw_distance_scale = 0.85
				pom_quality = 0; cloud_quality = 1; bloom_level = 1; motion_blur_level = 0
				anisotropic_level = 2; aa_mode = 1; dynamic_res_enabled = is_forward_plus; shader_detail_level = 1
		QualityTier.MEDIUM:
			render_scale = 1.00; shadow_quality = 2; vegetation_density = 0.85; draw_distance_scale = 0.95
			pom_quality = 0; cloud_quality = 1; bloom_level = 1; motion_blur_level = 0
			anisotropic_level = 3; aa_mode = 1; dynamic_res_enabled = false; shader_detail_level = 1
		QualityTier.HIGH:
			render_scale = 1.00; shadow_quality = 2; vegetation_density = 0.95; draw_distance_scale = 1.05
			pom_quality = 0; cloud_quality = 1; bloom_level = 1; motion_blur_level = 0
			anisotropic_level = 3; aa_mode = 1; dynamic_res_enabled = false; shader_detail_level = 1
		QualityTier.ULTRA:
			render_scale = 1.00; shadow_quality = 3; vegetation_density = 1.00; draw_distance_scale = 1.20
			pom_quality = 1; cloud_quality = 2; bloom_level = 1; motion_blur_level = 0
			anisotropic_level = 4; aa_mode = 2; dynamic_res_enabled = false; shader_detail_level = 2
	motion_blur_enabled = (motion_blur_level > 0)
	_drs_active_scale = render_scale
	_drs_accum_t = 0.0
	_drs_frames = 0
	_drs_high_fps_streak = 0

func update_dynamic_resolution(delta: float, viewport: Viewport, active: bool) -> void:
	if viewport == null:
		return
	# OpenGL 3.3 GL Compatibility stalls 125-145ms reallocating MSAA FBOs on live scale changes;
	# reserve dynamic resolution strictly for Vulkan Forward+!
	if not is_forward_plus:
		return
	if not active or not dynamic_res_enabled:
		_drs_accum_t = 0.0
		_drs_frames = 0
		_drs_high_fps_streak = 0
		if absf(_drs_active_scale - render_scale) >= 0.01:
			_drs_active_scale = render_scale
			viewport.scaling_3d_scale = clampf(render_scale, 0.5, 1.0)
		return
	_drs_accum_t += delta
	_drs_frames += 1
	if _drs_accum_t < 0.55:
		return
	var avg_ms: float = (_drs_accum_t / float(maxi(1, _drs_frames))) * 1000.0
	_drs_accum_t = 0.0
	_drs_frames = 0
	var prev_scale: float = _drs_active_scale
	if avg_ms > 18.8: # < 53 FPS -> gently reduce internal 3D scale to hold smooth pacing
		_drs_high_fps_streak = 0
		_drs_active_scale = maxf(0.55, _drs_active_scale - 0.05)
	elif avg_ms < 15.8: # > 63 FPS -> step back up toward target render_scale after 3 stable windows
		_drs_high_fps_streak += 1
		if _drs_high_fps_streak >= 3:
			_drs_high_fps_streak = 0
			_drs_active_scale = minf(render_scale, _drs_active_scale + 0.05)
	else:
		_drs_high_fps_streak = 0
	if absf(_drs_active_scale - prev_scale) >= 0.04:
		viewport.scaling_3d_scale = clampf(_drs_active_scale, 0.55, 1.0)

func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("graphics", "quality_tier", current_tier)
	cfg.set_value("graphics", "vsync_mode", current_vsync_mode)
	cfg.set_value("display", "resolution_idx", resolution_idx)
	cfg.set_value("display", "display_mode", display_mode)
	cfg.set_value("display", "fps_cap_idx", fps_cap_idx)
	cfg.set_value("graphics", "perf_tune_ver", 3)
	cfg.set_value("graphics", "render_scale", render_scale)
	cfg.set_value("graphics", "shadow_quality", shadow_quality)
	cfg.set_value("graphics", "vegetation_density", vegetation_density)
	cfg.set_value("graphics", "draw_distance_scale", draw_distance_scale)
	cfg.set_value("graphics", "pom_quality", pom_quality)
	cfg.set_value("graphics", "cloud_quality", cloud_quality)
	cfg.set_value("graphics", "anisotropic_level", anisotropic_level)
	cfg.set_value("graphics", "aa_mode", aa_mode)
	cfg.set_value("graphics", "white_balance_mode", white_balance_mode)
	cfg.set_value("graphics", "motion_blur_level", motion_blur_level)
	cfg.set_value("graphics", "motion_blur_enabled", motion_blur_enabled)
	cfg.set_value("graphics", "bloom_level", bloom_level)
	cfg.set_value("graphics", "dynamic_res_enabled", dynamic_res_enabled)
	cfg.set_value("graphics", "camera_style", camera_style)
	cfg.set_value("graphics", "camera_fov", camera_fov)
	cfg.set_value("graphics", "camera_height", camera_height)
	cfg.set_value("graphics", "cam_height_default_ver", 2)
	cfg.set_value("profile", "player_name", player_name)
	cfg.set_value("graphics", "show_fps", show_fps)
	cfg.set_value("audio", "music_volume", music_volume)
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	cfg.set_value("controls", "haptics_enabled", haptics_enabled)
	cfg.set_value("gameplay", "practice_admin_mode", practice_admin_mode)
	cfg.save(SETTINGS_PATH)

func get_motion_blur_taps() -> int:
	match current_tier:
		QualityTier.LOW_IGPU: return 4
		QualityTier.MEDIUM: return 6
		QualityTier.HIGH: return 8
		_: return 12

func set_vsync_mode(mode: int) -> void:
	current_vsync_mode = clampi(mode, 0, 2)
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(current_vsync_mode as DisplayServer.VSyncMode)
	save_settings()

func apply_fps_cap(focused: bool = true) -> void:
	_window_focused = focused
	if DisplayServer.get_name() == "headless":
		return
	if not focused:
		# Cap background rendering to 15 FPS so Windows Alt-Tab & multitasking never freeze or peg GPU!
		Engine.max_fps = 15
		return
	Engine.max_fps = FPS_CAP_VALUES[clampi(fps_cap_idx, 0, FPS_CAP_VALUES.size() - 1)]

func apply_display_settings(skip_window_resize: bool = false) -> void:
	save_settings()
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_vsync_mode(current_vsync_mode as DisplayServer.VSyncMode)
	apply_fps_cap(_window_focused)
	if skip_window_resize:
		return
	var target_res: Vector2i = RESOLUTION_PRESETS[clampi(resolution_idx, 0, RESOLUTION_PRESETS.size() - 1)]
	var scr_idx: int = DisplayServer.window_get_current_screen()
	match clampi(display_mode, 0, 2):
		0: # Windowed (clamped to screen usable area & centered!)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			var usable: Rect2i = DisplayServer.screen_get_usable_rect(scr_idx)
			var fit := Vector2i(mini(target_res.x, usable.size.x), mini(target_res.y, usable.size.y))
			DisplayServer.window_set_size(fit)
			DisplayServer.window_set_position(usable.position + (usable.size - fit) / 2)
		1, 2: # True Borderless Fullscreen (covers taskbar cleanly + instant zero-hang Alt-Tab on Optimus/RTX 3060!)
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
			var scr_pos: Vector2i = DisplayServer.screen_get_position(scr_idx)
			var scr_sz: Vector2i = DisplayServer.screen_get_size(scr_idx)
			DisplayServer.window_set_position(scr_pos)
			DisplayServer.window_set_size(scr_sz)

func get_tier_display_name(tier: int = -1) -> String:
	var t: int = current_tier if tier < 0 else clampi(tier, 0, 3)
	return TIER_NAMES[t]

func apply_tier(
	tier: int,
	weather_sys: WeatherSystem,
	map_loader: MapLoader,
	wheel_vfx: WheelSurfaceVFX = null,
	viewport: Viewport = null,
	reset_subsettings: bool = false,
	cam_rig: RacerCameraRig = null,
	persist: bool = true
) -> void:
	current_tier = clampi(tier, 0, 3)
	if reset_subsettings:
		_populate_defaults_for_tier(current_tier)
	apply_all_settings(weather_sys, map_loader, wheel_vfx, viewport, cam_rig, persist)

func apply_all_settings(
	weather_sys: WeatherSystem,
	map_loader: MapLoader,
	wheel_vfx: WheelSurfaceVFX = null,
	viewport: Viewport = null,
	cam_rig: RacerCameraRig = null,
	persist: bool = true
) -> void:
	motion_blur_enabled = (motion_blur_level > 0)
	shader_detail_level = 0 if (is_potato_hardware and current_tier == QualityTier.LOW_IGPU) else (1 if current_tier <= QualityTier.HIGH else 2)
	var particle_budget: int = [96, 160, 260, 380][clampi(current_tier, 0, 3)]
	var road_pom: int = [0, 4, 6][clampi(pom_quality, 0, 2)]
	var terr_pom: int = 0 # Disable terrain POM on hillsides to prevent GPU stutter
	_drs_active_scale = render_scale

	# CPU IK LOD scaling across dual-core laptops vs high-core desktops
	NPCRacer.ik_lod_scale = 1.55 if (current_tier == QualityTier.LOW_IGPU or detected_cpu_threads <= 4) else (1.20 if current_tier == QualityTier.MEDIUM else 1.0)

	if weather_sys != null:
		weather_sys.set_shadow_quality(shadow_quality)
		weather_sys.set_cloud_quality(cloud_quality)
		weather_sys.set_bloom_level(bloom_level)
		weather_sys.set_white_balance_mode(white_balance_mode)
		weather_sys.set_particle_quality_scale([0.35, 0.60, 0.85, 1.0][clampi(current_tier, 0, 3)])
		weather_sys.set_mist_card_budget([2, 3, 5, 5][clampi(current_tier, 0, 3)])
		if weather_sys.env_res != null:
			var env := weather_sys.env_res
			# Fixed Lighting mode: keep SDFGI, SSIL & VolumetricFog OFF across all tiers for locked 1080p 60 FPS!
			env.ssao_enabled = (is_forward_plus and current_tier >= QualityTier.HIGH)
			env.volumetric_fog_enabled = false
			env.ssil_enabled = false
			env.sdfgi_enabled = false

	if viewport != null:
		viewport.scaling_3d_scale = clampf(render_scale, 0.5, 1.0)
		var aniso_enums := [
			Viewport.ANISOTROPY_DISABLED,
			Viewport.ANISOTROPY_2X,
			Viewport.ANISOTROPY_4X,
			Viewport.ANISOTROPY_8X,
			Viewport.ANISOTROPY_16X,
		]
		viewport.anisotropic_filtering_level = aniso_enums[clampi(anisotropic_level, 0, 4)] as Viewport.AnisotropicFiltering
		match clampi(aa_mode, 0, 3):
			0:
				if is_forward_plus:
					viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
				viewport.msaa_3d = Viewport.MSAA_DISABLED
			1:
				if is_forward_plus:
					viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
					viewport.msaa_3d = Viewport.MSAA_DISABLED
				else:
					# GL Compatibility Medium: keep 1080p fill fast with MSAA off + crisp 8x anisotropic filtering
					viewport.msaa_3d = Viewport.MSAA_DISABLED
			2:
				if is_forward_plus:
					viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
				viewport.msaa_3d = Viewport.MSAA_2X
			3:
				if is_forward_plus:
					viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
				viewport.msaa_3d = Viewport.MSAA_4X

	if map_loader != null:
		if map_loader.has_method("apply_lod_scale"):
			map_loader.call("apply_lod_scale", draw_distance_scale)
		if map_loader.has_method("apply_vegetation_density"):
			map_loader.call("apply_vegetation_density", vegetation_density)
		if map_loader.has_method("apply_shadow_tier"):
			map_loader.call("apply_shadow_tier", shadow_quality)
		if map_loader.road_material != null:
			map_loader.road_material.set_shader_parameter("pom_steps", road_pom)
			map_loader.road_material.set_shader_parameter("detail_level", shader_detail_level)
		if map_loader.terrain_material != null:
			map_loader.terrain_material.set_shader_parameter("pom_steps", terr_pom)
			map_loader.terrain_material.set_shader_parameter("detail_level", shader_detail_level)

	if cam_rig != null and cam_rig.camera != null:
		cam_rig.camera.far = [9500.0, 9500.0, 10000.0, 10000.0][clampi(current_tier, 0, 3)]

	if wheel_vfx != null and wheel_vfx.has_method("set_quality_particle_budget"):
		wheel_vfx.call("set_quality_particle_budget", particle_budget)

	if persist:
		save_settings()
