class_name WeatherSystem
extends Node3D

## Runtime Dynamic Weather Controller for Downhill Racing 2027.
## Drives volumetric cloud sky shader, bounded drifting valley FogVolumes, DirectionalLight3D,
## distance/volumetric fog, GPU rain streaks, snow flurries, road puddle splashes, and global
## shader uniforms (weather_wetness, weather_puddle_level, weather_rain_intensity, weather_snow_cover).

signal preset_changed(preset: WeatherPreset)

const SKY_SHADER_PATH := "res://shaders/volumetric_cloud_sky.gdshader"
const MIST_SHADER_PATH := "res://shaders/valley_cloud_mist.gdshader"
const WHITE_BALANCE_NAMES: Array[String] = [
	"Auto Map",
	"Cool",
	"Warm",
	"Daylight",
]

var white_balance_mode: int = 0 # 0=Auto Map, 1=Cool -600K, 2=Warm +600K, 3=Daylight 6500K
var active_wb_temp_k: float = 5800.0
var active_grade_name: String = "Patagonian Golden Alpine"
var _active_map_grade: Dictionary = {}
var _active_grade_lut: GradientTexture1D = null

var presets: Dictionary = {}
var preset_order: PackedStringArray = PackedStringArray(["clear", "overcast", "wet_mud", "heavy_rain", "alpine_snow", "valley_fog"])
var current_preset: WeatherPreset
var target_preset: WeatherPreset

var world_env: WorldEnvironment
var sun_light: DirectionalLight3D
var sky_material: ShaderMaterial
var env_res: Environment

var follow_target: Node3D
var _rain_particles: GPUParticles3D
var _snow_particles: GPUParticles3D
var _splash_particles: GPUParticles3D
var _is_forward_plus: bool = false
var _valley_volumes: Array[FogVolume] = []
var _valley_base_positions: Array[Vector3] = []
var _valley_mat: FogMaterial
var _mist_cards: Array[MeshInstance3D] = []
var _mist_base_positions: Array[Vector3] = []
var _mist_mat: ShaderMaterial
var _mist_budget: int = 5
var _refl_probe: ReflectionProbe
var _elapsed: float = 0.0
var _transition_speed: float = 1.6
var _summit_alt_01: float = 0.0
var _last_alt_fog_mul: float = 1.0

var _cur_wetness: float = 0.0
var _cur_puddle: float = 0.0
var _cur_rain: float = 0.0
var _cur_snow_cov: float = 0.0
var _cur_snow_rate: float = 0.0
var _cur_cloud_cov: float = 0.40
var _cur_cloud_den: float = 0.65
var _cur_wind: Vector3 = Vector3(5.0, 0.0, 2.0)
var _grip_cache: Dictionary = {}
var _map_sun_tint: Color = Color.WHITE
var _has_map_override: bool = false

func _ready() -> void:
	_is_forward_plus = (RenderingServer.get_current_rendering_method() == "forward_plus")
	_init_presets()
	_ensure_environment_and_sun()
	_build_valley_fog_volumes()
	_build_precipitation_particles()
	apply_preset("clear", true)

func _init_presets() -> void:
	presets = {
		"clear": WeatherPreset.make_preset(
			"clear", "Clear Alpine (Golden Hour)",
			0.48, 1.04, Vector3(4.5, 0.0, 1.8),
			0.00, 0.00, 0.00, 0.00, 0.00,
			1.36, Color(1.0, 0.91, 0.78), -24.0, -50.0,
			Color(0.58, 0.70, 0.85), 0.00022, 0.0065, Color(0.80, 0.85, 0.92), 0.14, 0.90
		),
		"overcast": WeatherPreset.make_preset(
			"overcast", "Overcast Ridge",
			0.78, 1.15, Vector3(6.8, 0.0, 3.2),
			0.22, 0.08, 0.00, 0.00, 0.00,
			1.05, Color(0.84, 0.88, 0.94), -38.0, -40.0,
			Color(0.54, 0.59, 0.67), 0.00048, 0.0105, Color(0.72, 0.76, 0.82), 0.34, 1.02
		),
		"wet_mud": WeatherPreset.make_preset(
			"wet_mud", "Wet Mud & Road Puddles",
			0.68, 1.08, Vector3(5.6, 0.0, 2.4),
			0.94, 0.68, 0.18, 0.00, 0.00,
			1.35, Color(0.92, 0.93, 0.96), -26.0, -52.0,
			Color(0.50, 0.57, 0.66), 0.00045, 0.0115, Color(0.70, 0.75, 0.82), 0.32, 1.00
		),
		"heavy_rain": WeatherPreset.make_preset(
			"heavy_rain", "Heavy Rainstorm & Flooded Ruts",
			0.92, 1.40, Vector3(11.5, 0.0, 4.8),
			1.00, 0.88, 1.00, 0.00, 0.00,
			0.82, Color(0.68, 0.76, 0.86), -42.0, -34.0,
			Color(0.34, 0.39, 0.46), 0.00105, 0.0155, Color(0.48, 0.53, 0.61), 0.54, 1.06
		),
		"alpine_snow": WeatherPreset.make_preset(
			"alpine_snow", "Alpine Snowfall",
			0.78, 1.08, Vector3(7.2, 0.0, -3.5),
			0.18, 0.00, 0.00, 0.88, 0.95,
			0.98, Color(0.84, 0.90, 0.98), -30.0, -56.0,
			Color(0.54, 0.63, 0.75), 0.00062, 0.0090, Color(0.72, 0.79, 0.88), 0.36, 0.85
		),
		"valley_fog": WeatherPreset.make_preset(
			"valley_fog", "Low Valley Cloud & Mist",
			0.58, 0.88, Vector3(2.8, 0.0, 1.2),
			0.48, 0.30, 0.06, 0.00, 0.00,
			1.18, Color(0.96, 0.90, 0.80), -20.0, -60.0,
			Color(0.64, 0.70, 0.78), 0.00120, 0.0135, Color(0.76, 0.82, 0.89), 0.72, 0.90
		),
	}

func _ensure_environment_and_sun() -> void:
	world_env = get_node_or_null("WorldEnvironment") as WorldEnvironment
	if world_env == null:
		world_env = WorldEnvironment.new()
		world_env.name = "WorldEnvironment"
		add_child(world_env)

	env_res = Environment.new()
	env_res.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	sky_material = ShaderMaterial.new()
	sky_material.shader = load(SKY_SHADER_PATH) as Shader
	sky.sky_material = sky_material
	env_res.sky = sky

	# Cool blue-grey sky bounce light so shadows stay crisp and natural (Fixed Lighting baseline)
	env_res.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env_res.ambient_light_sky_contribution = 0.58
	env_res.ambient_light_energy = 0.50
	env_res.ambient_light_color = Color(0.52, 0.64, 0.82)
	env_res.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

	# ACES Filmic tonemapping + tightly controlled anti-whiteout HDR bloom
	env_res.tonemap_mode = Environment.TONE_MAPPER_ACES
	env_res.tonemap_white = 6.5
	env_res.tonemap_exposure = 0.88
	env_res.glow_enabled = true
	env_res.glow_hdr_threshold = 1.48
	env_res.glow_hdr_scale = 2.0
	env_res.glow_intensity = 0.14
	env_res.glow_bloom = 0.02
	env_res.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env_res.glow_normalized = true
	env_res.set_glow_level(0, 0.40)
	env_res.set_glow_level(1, 0.22)
	env_res.set_glow_level(2, 0.08)
	env_res.set_glow_level(3, 0.0)
	env_res.set_glow_level(4, 0.0)
	env_res.set_glow_level(5, 0.0)
	env_res.set_glow_level(6, 0.0)

	# Gentle height-based valley fog (misty deep valleys, crystal-clear summit & mid-track!)
	env_res.fog_enabled = true
	env_res.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env_res.fog_density = 0.00022
	env_res.fog_height = -120.0
	env_res.fog_height_density = 0.00045
	env_res.fog_sky_affect = 0.18

	# Fixed Lighting: disable heavy SDFGI, SSIL & volumetric fog for locked 1080p 60 FPS
	env_res.ssil_enabled = false
	env_res.sdfgi_enabled = false
	env_res.volumetric_fog_enabled = false

	if _is_forward_plus:
		# Lightweight Screen-Space Ambient Occlusion on Forward+
		env_res.ssao_enabled = true
		env_res.ssao_radius = 1.6
		env_res.ssao_intensity = 1.65
		env_res.ssao_power = 1.6
		env_res.ssao_detail = 0.65
		env_res.ssao_horizon = 0.08

	world_env.environment = env_res

	sun_light = get_node_or_null("SunLight") as DirectionalLight3D
	if sun_light == null:
		sun_light = DirectionalLight3D.new()
		sun_light.name = "SunLight"
		add_child(sun_light)
	sun_light.shadow_enabled = true
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun_light.directional_shadow_split_1 = 0.06
	sun_light.directional_shadow_split_2 = 0.18
	sun_light.directional_shadow_split_3 = 0.45
	sun_light.directional_shadow_max_distance = 95.0
	sun_light.directional_shadow_blend_splits = true
	sun_light.shadow_blur = 1.0
	sun_light.shadow_bias = 0.03
	sun_light.shadow_normal_bias = 1.4
	sun_light.light_angular_distance = 0.65
	sun_light.light_volumetric_fog_energy = 1.65

	# Zero per-frame cost dynamic ReflectionProbe (UPDATE_ONCE -> refreshes on map load/weather change!)
	_refl_probe = get_node_or_null("SceneReflectionProbe") as ReflectionProbe
	if _refl_probe == null:
		_refl_probe = ReflectionProbe.new()
		_refl_probe.name = "SceneReflectionProbe"
		_refl_probe.update_mode = ReflectionProbe.UPDATE_ONCE
		_refl_probe.size = Vector3(260.0, 140.0, 260.0)
		_refl_probe.interior = false
		_refl_probe.ambient_mode = ReflectionProbe.AMBIENT_ENVIRONMENT
		_refl_probe.box_projection = false
		_refl_probe.intensity = 0.92
		add_child(_refl_probe)

func set_bloom_level(level: int) -> void:
	if env_res == null:
		return
	match clampi(level, 0, 3):
		0:
			env_res.glow_enabled = false
		1:
			env_res.glow_enabled = true; env_res.glow_intensity = 0.14; env_res.glow_bloom = 0.02; env_res.glow_hdr_threshold = 1.52
		2:
			env_res.glow_enabled = true; env_res.glow_intensity = 0.24; env_res.glow_bloom = 0.045; env_res.glow_hdr_threshold = 1.40
		3:
			env_res.glow_enabled = true; env_res.glow_intensity = 0.34; env_res.glow_bloom = 0.075; env_res.glow_hdr_threshold = 1.30

func set_shadow_quality(level: int) -> void:
	if sun_light == null:
		return
	match clampi(level, 0, 4):
		0:
			sun_light.shadow_enabled = false
		1:
			sun_light.shadow_enabled = true
			sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			sun_light.directional_shadow_split_1 = 0.28
			sun_light.directional_shadow_blend_splits = false
			sun_light.directional_shadow_max_distance = 65.0
			sun_light.shadow_blur = 0.65
		2:
			# Medium/High (100+ FPS RTX 3060 / 60 FPS GTX 1650): crisp 78m / 2-split directional shadows
			sun_light.shadow_enabled = true
			sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			sun_light.directional_shadow_split_1 = 0.25
			sun_light.directional_shadow_blend_splits = false
			sun_light.directional_shadow_max_distance = 78.0
			sun_light.shadow_blur = 0.85
		3:
			# High (1080p 60 FPS): 120m / 4-split blended directional shadows
			sun_light.shadow_enabled = true
			sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			sun_light.directional_shadow_split_1 = 0.08
			sun_light.directional_shadow_blend_splits = true
			sun_light.directional_shadow_max_distance = 120.0
			sun_light.shadow_blur = 1.25
		4:
			# Ultra: 175m / 4-split blended directional shadows
			sun_light.shadow_enabled = true
			sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			sun_light.directional_shadow_split_1 = 0.06
			sun_light.directional_shadow_blend_splits = true
			sun_light.directional_shadow_max_distance = 175.0
			sun_light.shadow_blur = 1.55

func set_particle_quality_scale(scale_01: float) -> void:
	var r: float = clampf(scale_01, 0.25, 1.0)
	if _rain_particles != null:
		_rain_particles.amount_ratio = r
	if _snow_particles != null:
		_snow_particles.amount_ratio = r
	if _splash_particles != null:
		_splash_particles.amount_ratio = r

func set_mist_card_budget(max_cards: int) -> void:
	_mist_budget = clampi(max_cards, 0, _mist_cards.size())
	var cur_op: float = float(_mist_mat.get_shader_parameter("mist_opacity")) if _mist_mat != null else 0.0
	var show_mist: bool = cur_op > 0.015
	for i in range(_mist_cards.size()):
		_mist_cards[i].visible = show_mist and (i < _mist_budget)

func set_cloud_quality(level: int) -> void:
	if sky_material == null:
		return
	var st_tbl := [0, 4, 8, 10]
	sky_material.set_shader_parameter("cloud_steps", st_tbl[clampi(level, 0, 3)])

func _kelvin_to_wb_gain(temp_k: float, tint_shift: float) -> Color:
	# Physically inspired Kelvin + green/magenta tint balance normalized around 6000K neutral white
	var delta_k: float = clampf((temp_k - 6000.0) / 2200.0, -0.85, 0.85)
	var r_gain: float = clampf(1.0 - delta_k * 0.11 + tint_shift * 0.08, 0.82, 1.18)
	var g_gain: float = clampf(1.0 - tint_shift * 0.12, 0.88, 1.14)
	var b_gain: float = clampf(1.0 + delta_k * 0.13 + tint_shift * 0.06, 0.82, 1.20)
	return Color(r_gain, g_gain, b_gain)

func _scale_col(c: Color, gain: Color) -> Color:
	return Color(clampf(c.r * gain.r, 0.0, 1.0), clampf(c.g * gain.g, 0.0, 1.0), clampf(c.b * gain.b, 0.0, 1.0))

func _apply_map_color_grade_and_wb() -> void:
	if env_res == null:
		return
	var g_name: String = String(_active_map_grade.get("grade_name", "Patagonian Golden Alpine"))
	var base_k: float = float(_active_map_grade.get("wb_temp_k", 5750.0))
	var base_tint: float = float(_active_map_grade.get("wb_tint", 0.02))
	var eff_k: float = base_k
	match clampi(white_balance_mode, 0, 3):
		1: eff_k = base_k + 650.0   # Cooler cinema shift
		2: eff_k = base_k - 650.0   # Warmer golden shift
		3: eff_k = 6500.0           # Neutral daylight reference
	active_wb_temp_k = eff_k
	active_grade_name = g_name

	var wb_gain: Color = _kelvin_to_wb_gain(eff_k, base_tint)
	var sh_c: Color = _active_map_grade.get("grade_shadow", Color(0.02, 0.05, 0.09)) as Color
	var md_c: Color = _active_map_grade.get("grade_mid", Color(0.48, 0.49, 0.50)) as Color
	var hi_c: Color = _active_map_grade.get("grade_hi", Color(1.00, 0.96, 0.86)) as Color

	# Smooth 5-point filmic S-curve 128-px 1D LUT per map with Kelvin/Tint White Balance baked in!
	var q1_c: Color = sh_c.lerp(md_c, 0.44)
	var q3_c: Color = md_c.lerp(hi_c, 0.56)
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.25, 0.50, 0.75, 1.0])
	g.colors = PackedColorArray([
		_scale_col(sh_c, wb_gain),
		_scale_col(q1_c, wb_gain),
		_scale_col(md_c, wb_gain),
		_scale_col(q3_c, wb_gain),
		_scale_col(hi_c, wb_gain),
	])
	if _active_grade_lut == null:
		_active_grade_lut = GradientTexture1D.new()
		_active_grade_lut.width = 128
	_active_grade_lut.gradient = g

	env_res.adjustment_enabled = true
	env_res.adjustment_color_correction = _active_grade_lut
	env_res.adjustment_brightness = float(_active_map_grade.get("grade_brightness", 1.02))
	env_res.adjustment_contrast = float(_active_map_grade.get("grade_contrast", 1.12))
	env_res.adjustment_saturation = float(_active_map_grade.get("grade_saturation", 1.14))

func set_white_balance_mode(mode: int) -> void:
	white_balance_mode = clampi(mode, 0, 3)
	_apply_map_color_grade_and_wb()

func set_color_grading(_preset_idx: int) -> void:
	# Kept strictly as a backwards-compatible no-op alias; grading is now automatic per map!
	_apply_map_color_grade_and_wb()

func refresh_reflection_probe(anchor_pos: Vector3) -> void:
	if _refl_probe == null:
		return
	_refl_probe.global_position = anchor_pos + Vector3(0.0, 8.0, 0.0)
	_refl_probe.update_mode = ReflectionProbe.UPDATE_ONCE

func _build_valley_fog_volumes() -> void:
	# Cross-renderer drifting soft 3D valley cloud mist banks (works on GL Compatibility AND Forward+!)
	_mist_mat = ShaderMaterial.new()
	_mist_mat.shader = load(MIST_SHADER_PATH) as Shader
	_mist_mat.set_shader_parameter("mist_opacity", 0.22)
	_mist_mat.set_shader_parameter("mist_color", Color(0.84, 0.89, 0.95))

	var card_offsets: Array[Vector3] = [
		Vector3(-140.0, 28.0, -180.0),
		Vector3(120.0, 12.0, -140.0),
		Vector3(-25.0, 46.0, -290.0),
		Vector3(185.0, 34.0, -240.0),
		Vector3(-190.0, 18.0, -90.0),
	]
	var card_sizes: Array[Vector2] = [
		Vector2(420.0, 260.0),
		Vector2(480.0, 280.0),
		Vector2(540.0, 310.0),
		Vector2(400.0, 240.0),
		Vector2(380.0, 230.0),
	]
	for i in range(card_offsets.size()):
		var mi := MeshInstance3D.new()
		mi.name = "ValleyMistBank_%d" % i
		var qm := PlaneMesh.new()
		qm.size = card_sizes[i]
		mi.mesh = qm
		mi.material_override = _mist_mat
		mi.position = card_offsets[i]
		mi.rotation_degrees = Vector3(8.0 + float(i) * 2.5, float(i) * 32.0, 0.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_mist_cards.append(mi)
		_mist_base_positions.append(card_offsets[i])

	if not _is_forward_plus:
		return

	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.025
	noise.fractal_octaves = 2
	var ntex := NoiseTexture3D.new()
	ntex.width = 24
	ntex.height = 12
	ntex.depth = 24
	ntex.noise = noise
	ntex.seamless = true

	_valley_mat = FogMaterial.new()
	_valley_mat.density = 0.008
	_valley_mat.albedo = Color(0.86, 0.90, 0.95)
	_valley_mat.edge_fade = 0.35
	_valley_mat.density_texture = ntex

	var offsets: Array[Vector3] = [
		Vector3(-120.0, 14.0, -130.0),
	]
	var sizes: Array[Vector3] = [
		Vector3(440.0, 82.0, 340.0),
	]
	for i in range(offsets.size()):
		var fv := FogVolume.new()
		fv.name = "ValleyCloud_%d" % i
		fv.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
		fv.size = sizes[i]
		fv.position = offsets[i]
		fv.material = _valley_mat
		add_child(fv)
		_valley_volumes.append(fv)
		_valley_base_positions.append(offsets[i])

func _build_soft_radial_tex(col: Color, max_alpha: float) -> GradientTexture2D:
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(col.r, col.g, col.b, max_alpha), Color(col.r, col.g, col.b, 0.0)])
	grad.offsets = PackedFloat32Array([0.0, 1.0])
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.fill = GradientTexture2D.FILL_RADIAL
	gtex.fill_from = Vector2(0.5, 0.5)
	gtex.fill_to = Vector2(0.5, 0.0)
	gtex.width = 64
	gtex.height = 64
	return gtex

func _build_precipitation_particles() -> void:
	# 1. Rain Streaks (camera-attached GPU particles, thin wind-slanted soft streaks)
	_rain_particles = GPUParticles3D.new()
	_rain_particles.name = "RainParticles"
	_rain_particles.amount = 1900
	_rain_particles.lifetime = 0.82
	_rain_particles.visibility_aabb = AABB(Vector3(-32, -26, -32), Vector3(64, 52, 64))
	_rain_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var r_proc := ParticleProcessMaterial.new()
	r_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	r_proc.emission_box_extents = Vector3(24.0, 4.0, 24.0)
	r_proc.direction = Vector3(0.18, -1.0, 0.08)
	r_proc.spread = 4.0
	r_proc.initial_velocity_min = 24.0
	r_proc.initial_velocity_max = 31.0
	r_proc.gravity = Vector3(0.0, -9.8, 0.0)
	r_proc.particle_flag_align_y = true
	_rain_particles.process_material = r_proc
	var r_quad := QuadMesh.new()
	r_quad.size = Vector2(0.010, 0.92)
	var r_mat := StandardMaterial3D.new()
	r_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	r_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	r_mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	r_mat.albedo_color = Color(0.76, 0.84, 0.94, 0.24)
	r_quad.material = r_mat
	_rain_particles.draw_pass_1 = r_quad
	_rain_particles.emitting = false
	add_child(_rain_particles)

	# 2. Snow Flurries (soft radial circular flakes — zero square quads!)
	_snow_particles = GPUParticles3D.new()
	_snow_particles.name = "SnowParticles"
	_snow_particles.amount = 1250
	_snow_particles.lifetime = 4.2
	_snow_particles.preprocess = 2.0
	_snow_particles.visibility_aabb = AABB(Vector3(-34, -26, -34), Vector3(68, 52, 68))
	_snow_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var s_proc := ParticleProcessMaterial.new()
	s_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	s_proc.emission_box_extents = Vector3(26.0, 6.0, 26.0)
	s_proc.direction = Vector3(0.35, -1.0, -0.15)
	s_proc.spread = 22.0
	s_proc.initial_velocity_min = 2.6
	s_proc.initial_velocity_max = 4.6
	s_proc.gravity = Vector3(0.0, -0.9, 0.0)
	s_proc.turbulence_enabled = true
	s_proc.turbulence_noise_strength = 1.6
	_snow_particles.process_material = s_proc
	var s_quad := QuadMesh.new()
	s_quad.size = Vector2(0.14, 0.14)
	var s_mat := StandardMaterial3D.new()
	s_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	s_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	s_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	s_mat.albedo_texture = _build_soft_radial_tex(Color(0.96, 0.98, 1.0), 0.88)
	s_quad.material = s_mat
	_snow_particles.draw_pass_1 = s_quad
	_snow_particles.emitting = false
	add_child(_snow_particles)

	# 3. Road Puddle Splash Mist (subtle low translucent droplets near road level!)
	_splash_particles = GPUParticles3D.new()
	_splash_particles.name = "SplashParticles"
	_splash_particles.amount = 140
	_splash_particles.lifetime = 0.28
	_splash_particles.visibility_aabb = AABB(Vector3(-22, -6, -22), Vector3(44, 16, 44))
	_splash_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sp_proc := ParticleProcessMaterial.new()
	sp_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	sp_proc.emission_box_extents = Vector3(12.0, 0.15, 12.0)
	sp_proc.direction = Vector3(0.0, 1.0, 0.0)
	sp_proc.spread = 32.0
	sp_proc.initial_velocity_min = 0.6
	sp_proc.initial_velocity_max = 1.3
	sp_proc.gravity = Vector3(0.0, -9.8, 0.0)
	_splash_particles.process_material = sp_proc
	var sp_quad := QuadMesh.new()
	sp_quad.size = Vector2(0.032, 0.032)
	var sp_mat := StandardMaterial3D.new()
	sp_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sp_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sp_mat.albedo_texture = _build_soft_radial_tex(Color(0.68, 0.75, 0.84), 0.14)
	sp_quad.material = sp_mat
	_splash_particles.draw_pass_1 = sp_quad
	_splash_particles.emitting = false
	add_child(_splash_particles)

func set_follow_target(node: Node3D) -> void:
	follow_target = node
	_sync_particle_origins()

func set_valley_anchor(anchor_pos: Vector3) -> void:
	if env_res != null:
		# Anchor height fog deep in the valley gorge so summit AND mid-track stay razor-sharp!
		env_res.fog_height = anchor_pos.y - 320.0
	var local_offsets: Array[Vector3] = [
		Vector3(-90.0, 14.0, -110.0),
		Vector3(95.0, 6.0, -60.0),
		Vector3(10.0, 26.0, -210.0),
	]
	for i in range(min(_valley_volumes.size(), local_offsets.size())):
		_valley_base_positions[i] = anchor_pos + local_offsets[i]
		_valley_volumes[i].position = _valley_base_positions[i]

	var mist_offsets: Array[Vector3] = [
		Vector3(-120.0, 42.0, -150.0),
		Vector3(110.0, 26.0, -130.0),
		Vector3(-20.0, 64.0, -240.0),
		Vector3(160.0, 48.0, -210.0),
		Vector3(-155.0, 30.0, -70.0),
	]
	for i in range(min(_mist_cards.size(), mist_offsets.size())):
		_mist_base_positions[i] = anchor_pos + mist_offsets[i]
		_mist_cards[i].position = _mist_base_positions[i]

func apply_preset(preset_id: String, immediate: bool = false) -> void:
	if not presets.has(preset_id):
		push_warning("WeatherSystem: unknown preset '%s'" % preset_id)
		return
	var p: WeatherPreset = presets[preset_id] as WeatherPreset
	target_preset = p
	current_preset = p
	if immediate:
		_cur_wetness = p.wetness
		_cur_puddle = p.puddle_level
		_cur_rain = p.rain_intensity
		_cur_snow_cov = p.snow_cover
		_cur_snow_rate = p.snowfall_rate
		_cur_cloud_cov = p.cloud_coverage
		_cur_cloud_den = p.cloud_density
		_cur_wind = p.wind_vec
		_push_globals()
		_apply_env_and_sun(p, 1.0)
		var show_r: bool = _cur_rain > 0.08
		var show_s: bool = _cur_snow_rate > 0.08
		var show_sp: bool = _cur_rain > 0.35
		_rain_particles.visible = show_r
		if show_r and not _rain_particles.emitting:
			_rain_particles.restart()
		_rain_particles.emitting = show_r
		_snow_particles.visible = show_s
		if show_s and not _snow_particles.emitting:
			_snow_particles.restart()
		_snow_particles.emitting = show_s
		_splash_particles.visible = show_sp
		if show_sp and not _splash_particles.emitting:
			_splash_particles.restart()
		_splash_particles.emitting = show_sp
		_grip_cache.clear()
	elif p.snowfall_rate <= 0.08:
		_snow_particles.visible = false
		_snow_particles.emitting = false
	emit_signal("preset_changed", p)

func apply_map_atmosphere(profile: Dictionary) -> void:
	if profile.is_empty():
		return
	if profile.has("sky_zenith"):
		var zenith_col: Color = profile["sky_zenith"] as Color
		if sky_material != null:
			sky_material.set_shader_parameter("sky_zenith_clear", zenith_col)
	if profile.has("sky_horizon"):
		var horizon_col: Color = profile["sky_horizon"] as Color
		if sky_material != null:
			sky_material.set_shader_parameter("sky_horizon_clear", horizon_col)
	if profile.has("sun_tint"):
		_map_sun_tint = profile["sun_tint"] as Color
		_has_map_override = true
		if sun_light != null and current_preset != null:
			sun_light.light_color = current_preset.sun_color.lerp(current_preset.sun_color * _map_sun_tint, 0.65)
	_has_map_override = true
	_active_map_grade = profile.duplicate()
	_apply_map_color_grade_and_wb()
	if _refl_probe != null:
		_refl_probe.update_mode = ReflectionProbe.UPDATE_ONCE

func get_preset_display_name(preset_id: String) -> String:
	if presets.has(preset_id):
		var p: WeatherPreset = presets[preset_id] as WeatherPreset
		if p != null:
			return p.display_name
	return preset_id.capitalize()

func _process(delta: float) -> void:
	_elapsed += delta
	_sync_particle_origins()

	# Drift valley cloud banks slowly across mountain gorges
	for i in range(_valley_volumes.size()):
		var drift := Vector3(_cur_wind.x, 0.0, _cur_wind.z) * sin(_elapsed * 0.08 + float(i) * 2.1) * 6.5
		_valley_volumes[i].position = _valley_base_positions[i] + drift
	for i in range(_mist_cards.size()):
		if _mist_cards[i].visible:
			var m_drift := Vector3(_cur_wind.x, 0.0, _cur_wind.z) * sin(_elapsed * 0.06 + float(i) * 1.7) * 5.0
			_mist_cards[i].position = _mist_base_positions[i] + m_drift

	if target_preset == null:
		return
	var converged: bool = (
		absf(_cur_wetness - target_preset.wetness) < 0.001
		and absf(_cur_puddle - target_preset.puddle_level) < 0.001
		and absf(_cur_rain - target_preset.rain_intensity) < 0.001
		and absf(_cur_snow_cov - target_preset.snow_cover) < 0.001
		and absf(_cur_snow_rate - target_preset.snowfall_rate) < 0.001
		and absf(_cur_cloud_cov - target_preset.cloud_coverage) < 0.001
		and absf(_cur_cloud_den - target_preset.cloud_density) < 0.001
		and _cur_wind.distance_to(target_preset.wind_vec) < 0.01
	)
	if converged:
		return
	var t := 1.0 - exp(-_transition_speed * delta)
	_cur_wetness = lerp(_cur_wetness, target_preset.wetness, t)
	_cur_puddle = lerp(_cur_puddle, target_preset.puddle_level, t)
	_cur_rain = lerp(_cur_rain, target_preset.rain_intensity, t)
	_cur_snow_cov = lerp(_cur_snow_cov, target_preset.snow_cover, t)
	_cur_snow_rate = lerp(_cur_snow_rate, target_preset.snowfall_rate, t)
	_cur_cloud_cov = lerp(_cur_cloud_cov, target_preset.cloud_coverage, t)
	_cur_cloud_den = lerp(_cur_cloud_den, target_preset.cloud_density, t)
	_cur_wind = _cur_wind.lerp(target_preset.wind_vec, t)
	_push_globals()
	_apply_env_and_sun(target_preset, t)

func _sync_particle_origins() -> void:
	if follow_target == null or not is_instance_valid(follow_target):
		return
	var gp: Vector3 = follow_target.global_position
	var cam_fwd: Vector3 = -follow_target.global_transform.basis.z
	cam_fwd.y = 0.0
	cam_fwd = cam_fwd.normalized() if cam_fwd.length() > 0.05 else Vector3.FORWARD
	_rain_particles.global_position = gp + cam_fwd * 10.0 + Vector3(0.0, 12.0, 0.0)
	_snow_particles.global_position = gp + cam_fwd * 10.0 + Vector3(0.0, 11.0, 0.0)
	_splash_particles.global_position = gp + cam_fwd * 9.0 + Vector3(0.0, -2.35, 0.0)

func _push_globals() -> void:
	RenderingServer.global_shader_parameter_set("weather_wetness", _cur_wetness)
	RenderingServer.global_shader_parameter_set("weather_puddle_level", _cur_puddle)
	RenderingServer.global_shader_parameter_set("weather_rain_intensity", _cur_rain)
	RenderingServer.global_shader_parameter_set("weather_snow_cover", _cur_snow_cov)
	RenderingServer.global_shader_parameter_set("weather_cloud_coverage", _cur_cloud_cov)
	RenderingServer.global_shader_parameter_set("weather_cloud_density", _cur_cloud_den)
	RenderingServer.global_shader_parameter_set("weather_wind_vec", _cur_wind)

	var show_r: bool = _cur_rain > 0.08
	if _rain_particles.visible != show_r:
		_rain_particles.visible = show_r
	if _rain_particles.emitting != show_r:
		_rain_particles.emitting = show_r
	_rain_particles.speed_scale = lerp(0.7, 1.35, _cur_rain)
	var r_proc := _rain_particles.process_material as ParticleProcessMaterial
	if r_proc != null:
		r_proc.direction = Vector3(_cur_wind.x * 0.028, -1.0, _cur_wind.z * 0.028).normalized()

	var show_s: bool = _cur_snow_rate > 0.08 and target_preset != null and target_preset.snowfall_rate > 0.08
	if _snow_particles.visible != show_s:
		_snow_particles.visible = show_s
	if _snow_particles.emitting != show_s:
		_snow_particles.emitting = show_s
	var show_sp: bool = _cur_rain > 0.35
	if _splash_particles.visible != show_sp:
		_splash_particles.visible = show_sp
	if _splash_particles.emitting != show_sp:
		_splash_particles.emitting = show_sp

func _apply_env_and_sun(p: WeatherPreset, t: float) -> void:
	sun_light.light_energy = lerp(sun_light.light_energy, p.sun_energy, t)
	var target_sun_col: Color = p.sun_color
	if _has_map_override:
		target_sun_col = p.sun_color.lerp(p.sun_color * _map_sun_tint, 0.65)
	sun_light.light_color = sun_light.light_color.lerp(target_sun_col, t)
	sun_light.rotation.x = lerp_angle(sun_light.rotation.x, deg_to_rad(p.sun_pitch_deg), t)
	sun_light.rotation.y = lerp_angle(sun_light.rotation.y, deg_to_rad(p.sun_yaw_deg), t)
	sun_light.rotation.z = 0.0

	env_res.fog_enabled = p.fog_enabled
	env_res.fog_light_color = env_res.fog_light_color.lerp(p.fog_color, t)
	env_res.fog_density = lerp(env_res.fog_density, p.fog_density, t)
	env_res.volumetric_fog_enabled = false
	env_res.tonemap_exposure = lerp(env_res.tonemap_exposure, p.exposure, t)

	if _valley_mat != null:
		_valley_mat.density = lerp(_valley_mat.density, p.valley_cloud_density * 0.022, t)
		_valley_mat.albedo = _valley_mat.albedo.lerp(p.vol_fog_albedo, t)
	if _mist_mat != null:
		var cur_op: float = float(_mist_mat.get_shader_parameter("mist_opacity"))
		var mist_scale: float = 0.18 if _is_forward_plus else 0.42
		var new_op: float = lerp(cur_op, p.valley_cloud_density * mist_scale, t)
		_mist_mat.set_shader_parameter("mist_opacity", new_op)
		var cur_col: Color = _mist_mat.get_shader_parameter("mist_color") as Color
		_mist_mat.set_shader_parameter("mist_color", cur_col.lerp(p.vol_fog_albedo, t))
		var show_mist: bool = new_op > 0.015
		for i in range(_mist_cards.size()):
			_mist_cards[i].visible = show_mist and (i < _mist_budget)

func get_surface_grip_profile(surface_name: String = "dirt") -> Dictionary:
	var ckey: String = "%s_%d_%d_%d_%d" % [surface_name, int(_cur_wetness * 20.0), int(_cur_puddle * 20.0), int(_cur_snow_cov * 20.0), int(_cur_rain * 20.0)]
	if _grip_cache.has(ckey):
		return _grip_cache[ckey]
	var base_trac: float = 1.00
	var base_lat: float = 1.05
	var base_brake: float = 1.00
	var base_drag: float = 0.018
	var sn: String = surface_name.to_lower()
	if sn.contains("gravel") or sn.contains("scree"):
		base_trac = 0.86; base_lat = 0.82; base_brake = 0.84; base_drag = 0.026
	elif sn.contains("rock"):
		base_trac = 1.08; base_lat = 1.02; base_brake = 1.05; base_drag = 0.014
	elif sn.contains("forest") or sn.contains("mud"):
		base_trac = 0.90; base_lat = 0.88; base_brake = 0.90; base_drag = 0.024

	# Dynamic weather coupling: Dry > Light Rain > Heavy Rain (hydroplaning!) > Snowpack!
	var is_heavy_rain: bool = (_cur_rain >= 0.70)
	var is_rain: bool = (_cur_rain >= 0.25)
	var rain_pen: float = _cur_rain * (0.14 if is_heavy_rain else 0.07)
	var wet_pen: float = _cur_wetness * 0.22 + _cur_puddle * 0.10 + rain_pen
	var snow_pen: float = _cur_snow_cov * 0.42
	var trac: float = clampf(base_trac - wet_pen - snow_pen, 0.30, 1.15)
	var lat: float = clampf(base_lat - _cur_wetness * 0.24 - _cur_puddle * 0.12 - rain_pen * 1.15 - _cur_snow_cov * 0.44, 0.28, 1.15)
	var brk: float = clampf(base_brake - _cur_wetness * 0.20 - _cur_puddle * 0.10 - rain_pen - _cur_snow_cov * 0.38, 0.30, 1.10)
	var drag: float = base_drag + _cur_wetness * 0.012 + _cur_puddle * 0.020 + _cur_snow_cov * 0.026
	var snow_drag_mul: float = 1.0 + _cur_snow_cov * 0.65
	var hydro_onset: float = 20.5 if is_heavy_rain else (29.0 if is_rain else 999.0)
	var hydro_sev: float = clampf(_cur_rain * 0.65 + _cur_puddle * 0.35, 0.0, 1.0) if is_rain else 0.0

	var tire_label := "DRY GRIP"
	var vfx_kind := "dry_dust"
	if _cur_snow_cov >= 0.35 or sn.contains("snow"):
		vfx_kind = "snow"
		tire_label = "SNOWPACK DRIFT"
	elif is_heavy_rain:
		vfx_kind = "water_puddle"
		tire_label = "HYDROPLANE RISK"
	elif is_rain or _cur_wetness > 0.30:
		vfx_kind = "water_puddle" if _cur_puddle > 0.72 else "wet_mud"
		tire_label = "WET SLICK"

	var result: Dictionary = {
		"traction": trac,
		"lateral_grip": lat,
		"braking": brk,
		"rolling_drag": drag,
		"wetness": _cur_wetness,
		"puddle_level": _cur_puddle,
		"snow_cover": _cur_snow_cov,
		"rain_intensity": _cur_rain,
		"is_heavy_rain": is_heavy_rain,
		"hydroplane_onset_mps": hydro_onset,
		"hydroplane_severity": hydro_sev,
		"snow_drag_mul": snow_drag_mul,
		"tire_state_label": tire_label,
		"vfx_kind": vfx_kind,
	}
	_grip_cache[ckey] = result
	return result

func update_player_altitude(player_y: float, summit_y: float, valley_y: float) -> void:
	var span: float = maxf(40.0, summit_y - valley_y)
	_summit_alt_01 = clampf((player_y - valley_y) / span, 0.0, 1.0)
	var prox: float = smoothstep(0.35, 1.0, _summit_alt_01)
	if sky_material != null:
		sky_material.set_shader_parameter("summit_proximity", prox)
	if env_res != null and current_preset != null:
		# Upper mountain peaks sit closer to clouds & alpine mist; bottom valleys stay crystal clear!
		var fog_mul: float = 1.0 + prox * 0.68
		if absf(fog_mul - _last_alt_fog_mul) > 0.02:
			_last_alt_fog_mul = fog_mul
			env_res.fog_density = current_preset.fog_density * fog_mul
	if _mist_mat != null and current_preset != null:
		var mist_scale: float = 0.18 if _is_forward_plus else 0.42
		var m_op: float = clampf((current_preset.valley_cloud_density + prox * 0.32) * mist_scale, 0.0, 0.68)
		_mist_mat.set_shader_parameter("mist_opacity", m_op)
		var show_m: bool = m_op > 0.015
		for i in range(_mist_cards.size()):
			_mist_cards[i].visible = show_m and (i < _mist_budget)

func get_current_fog_color() -> Color:
	return env_res.fog_light_color if env_res != null else Color(0.56, 0.68, 0.84)

func get_effective_fog_color() -> Color:
	return env_res.fog_light_color if env_res != null else Color(0.56, 0.68, 0.84)

func get_status_summary() -> String:
	var pname := current_preset.display_name if current_preset != null else "Unknown"
	return "%s  |  Wet %.0f%%  Puddles %.0f%%  Rain %.0f%%  Snow %.0f%%  Clouds %.0f%%" % [
		pname, _cur_wetness * 100.0, _cur_puddle * 100.0, _cur_rain * 100.0, _cur_snow_cov * 100.0, _cur_cloud_cov * 100.0
	]
