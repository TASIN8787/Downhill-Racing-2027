class_name DownhillBikePhysics
extends RigidBody3D

## Physically Coupled Downhill Mountain Bike Physics for Downhill Racing 2027.
## - Active riding: continuous coupled drivetrain (7-speed virtual DH ratios, freewheel coasting,
##   slope resistance & gravity), longitudinal weight transfer + independent front/rear braking,
##   2nd-order cornering lean spring-damper (CORRECT SIGN: turn LEFT -> lean LEFT +roll!),
##   independent front/rear spring-damper suspension driven by real terrain height deltas,
##   and full-speed capsule sweep collisions against LAYER_OBSTACLES (trees, rocks, podium, fences).
## - Crashed state (is_crashed == true): hands off seamlessly to Jolt 3D RigidBody3D with the
##   4-shape compound collider and roll-aware anti-sink guard.

signal crashed(impact_speed_mps: float, impact_pos: Vector3)
signal landed(impact_speed_mps: float)
signal obstacle_collided(impact_speed_mps: float, is_soft: bool, side_sign: float)
signal bike_bumped(intensity: float, side_sign: float)
signal hopped()
signal out_of_bounds_recovered(reason: String)
signal stunt_completed(stunt_name: String, points: int)
signal water_splashed(depth_m: float, speed_mps: float)

const LAYER_ROAD_TERRAIN_OBS: int = 1 | 2 | 4
const LAYER_ROAD_TERRAIN: int = 1 | 2
const LAYER_OBSTACLES: int = 4
const R_WHEEL: float = 0.36
const MAX_TRAVEL: float = 0.20
const WHEELBASE_M: float = 1.28
const GRAVITY_AIR: float = 18.2
const GRAVITY_AIR_RISE: float = 15.2 # Velocity-based responsive MTB rise gravity (no moon bounce!)
const GRAVITY_AIR_FALL: float = 21.5 # Crisp physical parabolic descent past apex!

@export var pedal_accel_normal: float = 14.8
@export var pedal_accel_sprint: float = 19.8
@export var max_pedal_speed_flat: float = 30.0
@export var max_sprint_speed_flat: float = 33.6
@export var brake_decel_rear: float = 16.5
@export var brake_decel_front: float = 22.0

var bike_profile_idx: int = 0
var bike_stats: Dictionary = {}
var bike_aero_cda: float = 0.315
var bike_grip_mul: float = 1.0
var bike_susp_mul: float = 1.0
var bike_air_ctrl: float = 1.0
var bike_wet_res: float = 1.0
var bike_snow_res: float = 1.0
var hydroplane_01: float = 0.0
var weather_drift_rad: float = 0.0

var weather_system: WeatherSystem
var map_loader: MapLoader = null
var world_loading: bool = false
var current_surface: String = "dirt"
var controls_enabled: bool = true
var push_mode: bool = false
var push_target_pos: Vector3 = Vector3.ZERO
var push_target_yaw: float = 0.0
var is_crashed: bool = false
var last_input: Dictionary = {}

# Live kinematic state (also read by RacerCameraRig for locked chase framing)
var yaw_rad: float = 0.0
var pitch_rad: float = 0.0
var visual_roll_rad: float = 0.0
var roll_vel: float = 0.0
var yaw_rate_rad_s: float = 0.0
var pitch_vel: float = 0.0
var fwd_speed_mps: float = 0.0
var vert_vel: float = 0.0

# Coupled biomechanics telemetry read by BikeRigDriver & RiderAnimationController
var lat_accel_mps2: float = 0.0
var long_accel_mps2: float = 0.0
var slope_sin: float = 0.0
var gear_ratio: float = 2.0
var pedaling_weight: float = 0.0
var standing_sprint_weight: float = 0.0
var weight_transfer_f: float = 0.46
var front_comp_vel: float = 0.0
var rear_comp_vel: float = 0.0
var roughness_energy: float = 0.0
var chassis_vert_accel: float = 0.0

# Stamina & explosive sprint state (shared cleanly with HUD & off-bike sprint!)
var stamina: float = 100.0
var stamina_max: float = 100.0
var stamina_exhausted: bool = false
var is_sprinting: bool = false
var ui_sprint_active: bool = false
var _sprint_regen_delay: float = 0.0
var _peak_up_pitch: float = 0.0
var _sim_pos: Vector3 = Vector3.ZERO
var _use_sim_pos: bool = false

# Stunts, Handbrake Drift, Wheelie, Stoppie ("strappy"), Mid-Air Spins/Flips & Anti-Shortcut
var is_handbraking: bool = false
var drift_slip_rad: float = 0.0
var is_stoppie: bool = false
var wheelie_pitch_rad: float = 0.0
var wheelie_sec: float = 0.0
var stoppie_pitch_rad: float = 0.0
var stoppie_sec: float = 0.0
var air_spin_yaw_rad: float = 0.0
var air_spin_accum_deg: float = 0.0
var _air_spin_rate_rad_s: float = 0.0
var air_flip_pitch_rad: float = 0.0
var air_flip_accum_deg: float = 0.0
var _air_flip_rate_rad_s: float = 0.0
var _last_flip_dir: float = 1.0
var active_air_stunt: String = ""
var water_submerge_depth: float = 0.0
var _water_splash_cd: float = 0.0
var _prev_in_pothole: bool = false
var _pothole_pop_cd: float = 0.0
var _pothole_dip_impulse: float = 0.0
var in_river_now: bool = false
var pothole_jumps_count: int = 0
var last_obstacle_kind: String = ""
var _special_alt: bool = false
var _special_prev: bool = false
var _off_track_timer: float = 0.0
var _last_safe_wp_idx: int = 4
var _wheelie_awarded: bool = false
var _stoppie_awarded: bool = false
var _bump_roll_imp: float = 0.0
var instability: float = 0.0
var trick_combo: int = 0
var combo_timer: float = 0.0

# Live mechanical state
var front_grounded: bool = true
var rear_grounded: bool = true
var front_comp_m: float = 0.02
var rear_comp_m: float = 0.025
var steer_rad: float = 0.0
var lean_norm: float = 0.0
var whip_norm: float = 0.0
var front_wheel_rad: float = 0.0
var rear_wheel_rad: float = 0.0
var crank_rad: float = 0.0
var speed_mps: float = 0.0
var hop_charge: float = 0.0
var is_manual: bool = false
var is_airborne: bool = false
var airtime_sec: float = 0.0
var current_grip: Dictionary = {"traction": 1.0, "lateral_grip": 1.05, "braking": 1.0, "rolling_drag": 0.018, "vfx_kind": "dry_dust", "tire_state_label": "DRY GRIP"}

func apply_bike_profile(idx: int) -> void:
	bike_profile_idx = posmod(idx, BikeStatsDB.get_count())
	bike_stats = BikeStatsDB.get_bike(bike_profile_idx)
	mass = float(bike_stats.get("mass_kg", 90.0))
	bike_aero_cda = float(bike_stats.get("cda", 0.315))
	var acc_m: float = float(bike_stats.get("pedal_accel_mul", 1.0))
	pedal_accel_normal = 13.8 * acc_m
	pedal_accel_sprint = 18.6 * acc_m
	max_pedal_speed_flat = float(bike_stats.get("flat_top_speed_mps", 30.0))
	max_sprint_speed_flat = max_pedal_speed_flat * 1.12
	var brk_m: float = float(bike_stats.get("brake_mul", 1.0))
	brake_decel_front = 22.0 * brk_m
	brake_decel_rear = 16.5 * brk_m
	bike_grip_mul = float(bike_stats.get("grip_mul", 1.0))
	bike_susp_mul = float(bike_stats.get("susp_mul", 1.0))
	bike_air_ctrl = float(bike_stats.get("air_ctrl", 1.0))
	bike_wet_res = float(bike_stats.get("wet_res", 1.0))
	bike_snow_res = float(bike_stats.get("snow_res", 1.0))
var current_slip_norm: float = 0.0

var _was_airborne: bool = false
var _prev_ground_y: float = 0.0
var _prev_pf_y: float = 0.0
var _prev_pr_y: float = 0.0
var _has_prev_ground: bool = false
var _prev_vert_vel: float = 0.0
var _external_input: Dictionary = {}
var _use_external_input: bool = false
var _crash_cooldown: float = 0.0
var _obs_hit_cd: float = 0.0
var _no_ground_time: float = 0.0
var _oob_check_tick: int = 0
var _pedal_phase_lock: float = 0.0

var _body_col: CollisionShape3D
var _front_wheel_col: CollisionShape3D
var _rear_wheel_col: CollisionShape3D
var _bar_col: CollisionShape3D
var _ray_f: PhysicsRayQueryParameters3D
var _ray_r: PhysicsRayQueryParameters3D
var _ray_obs: PhysicsRayQueryParameters3D
var _ray_guard: PhysicsRayQueryParameters3D
var _shape_sweep: PhysicsShapeQueryParameters3D
var _sweep_capsule: CapsuleShape3D
var _sweep_box: BoxShape3D

func _ready() -> void:
	mass = 90.0
	continuous_cd = true
	can_sleep = false
	collision_layer = 8 # Layer 4: Bikes
	collision_mask = LAYER_ROAD_TERRAIN_OBS
	angular_damp = 1.6
	linear_damp = 0.08
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, 0.55, 0.04)

	_body_col = get_node_or_null("ChassisCol") as CollisionShape3D
	if _body_col == null:
		_body_col = CollisionShape3D.new()
		_body_col.name = "ChassisCol"
		var box := BoxShape3D.new()
		box.size = Vector3(0.34, 0.48, 1.16)
		_body_col.shape = box
		_body_col.position = Vector3(0.0, 0.68, 0.0)
		add_child(_body_col)

	_front_wheel_col = get_node_or_null("FrontWheelCol") as CollisionShape3D
	if _front_wheel_col == null:
		_front_wheel_col = CollisionShape3D.new()
		_front_wheel_col.name = "FrontWheelCol"
		var fc := CylinderShape3D.new()
		fc.radius = 0.352
		fc.height = 0.11
		_front_wheel_col.shape = fc
		_front_wheel_col.rotation = Vector3(0.0, 0.0, PI * 0.5)
		_front_wheel_col.position = Vector3(0.0, R_WHEEL, -0.64)
		add_child(_front_wheel_col)

	_rear_wheel_col = get_node_or_null("RearWheelCol") as CollisionShape3D
	if _rear_wheel_col == null:
		_rear_wheel_col = CollisionShape3D.new()
		_rear_wheel_col.name = "RearWheelCol"
		var rc := CylinderShape3D.new()
		rc.radius = 0.352
		rc.height = 0.11
		_rear_wheel_col.shape = rc
		_rear_wheel_col.rotation = Vector3(0.0, 0.0, PI * 0.5)
		_rear_wheel_col.position = Vector3(0.0, R_WHEEL, 0.64)
		add_child(_rear_wheel_col)

	_bar_col = get_node_or_null("HandlebarCol") as CollisionShape3D
	if _bar_col == null:
		_bar_col = CollisionShape3D.new()
		_bar_col.name = "HandlebarCol"
		var bc := CapsuleShape3D.new()
		bc.radius = 0.055
		bc.height = 0.78
		_bar_col.shape = bc
		_bar_col.rotation = Vector3(0.0, 0.0, PI * 0.5)
		_bar_col.position = Vector3(0.0, 1.06, -0.27)
		add_child(_bar_col)

	var pm := PhysicsMaterial.new()
	pm.friction = 0.55
	pm.bounce = 0.0
	physics_material_override = pm

	var excl: Array[RID] = [get_rid()]
	_ray_f = PhysicsRayQueryParameters3D.new()
	_ray_f.collision_mask = LAYER_ROAD_TERRAIN
	_ray_f.exclude = excl
	_ray_f.hit_from_inside = true
	_ray_r = PhysicsRayQueryParameters3D.new()
	_ray_r.collision_mask = LAYER_ROAD_TERRAIN
	_ray_r.exclude = excl
	_ray_r.hit_from_inside = true
	_ray_obs = PhysicsRayQueryParameters3D.new()
	_ray_obs.collision_mask = LAYER_OBSTACLES
	_ray_obs.exclude = excl
	_ray_obs.hit_from_inside = false
	_ray_guard = PhysicsRayQueryParameters3D.new()
	_ray_guard.collision_mask = LAYER_ROAD_TERRAIN
	_ray_guard.exclude = excl
	_ray_guard.hit_from_inside = true

	_sweep_capsule = CapsuleShape3D.new()
	_sweep_capsule.radius = 0.34
	_sweep_capsule.height = 1.18
	_sweep_box = BoxShape3D.new()
	_sweep_box.size = Vector3(0.56, 1.02, 1.60)
	_shape_sweep = PhysicsShapeQueryParameters3D.new()
	_shape_sweep.shape = _sweep_box
	_shape_sweep.collision_mask = LAYER_OBSTACLES
	_shape_sweep.exclude = excl
	_shape_sweep.margin = 0.015

	freeze = true
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC

func set_world_loading(loading: bool) -> void:
	world_loading = loading
	if loading:
		fwd_speed_mps = 0.0
		vert_vel = 0.0
		speed_mps = 0.0
		roll_vel = 0.0
		yaw_rate_rad_s = 0.0
		pitch_vel = 0.0
		lat_accel_mps2 = 0.0
		long_accel_mps2 = 0.0
		front_comp_vel = 0.0
		rear_comp_vel = 0.0
		roughness_energy = 0.0
		chassis_vert_accel = 0.0
		pedaling_weight = 0.0
		standing_sprint_weight = 0.0
		is_airborne = false
		_was_airborne = false
		airtime_sec = 0.0
		push_mode = false
		_use_external_input = false
		hop_charge = 0.0
		is_manual = false
		is_handbraking = false
		drift_slip_rad = 0.0
		is_stoppie = false
		wheelie_pitch_rad = 0.0
		wheelie_sec = 0.0
		stoppie_pitch_rad = 0.0
		stoppie_sec = 0.0
		air_spin_yaw_rad = 0.0
		air_spin_accum_deg = 0.0
		_air_spin_rate_rad_s = 0.0
		air_flip_pitch_rad = 0.0
		air_flip_accum_deg = 0.0
		_air_flip_rate_rad_s = 0.0
		active_air_stunt = ""
		water_submerge_depth = 0.0
		_water_splash_cd = 0.0
		_off_track_timer = 0.0
		_no_ground_time = 0.0
		instability = 0.0
		_has_prev_ground = false
		_use_sim_pos = false
		last_input = {}
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO
		freeze = true
		freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC

func set_external_input(inp: Dictionary, enabled: bool) -> void:
	_external_input = inp
	_use_external_input = enabled

func _read_input() -> Dictionary:
	if _use_external_input:
		return _external_input
	if not controls_enabled:
		return {}
	var thr: float = Input.get_action_strength("throttle_forward")
	var brk_r: float = Input.get_action_strength("brake_rear")
	var brk_f: float = Input.get_action_strength("brake_front")
	var str_l: float = Input.get_action_strength("steer_left")
	var str_r: float = Input.get_action_strength("steer_right")
	var whip_btn: bool = Input.is_action_pressed("trick_whip")
	var handbrake_btn: bool = Input.is_action_pressed("handbrake_drift")
	var wheelie_btn: bool = Input.is_action_pressed("trick_wheelie")
	var stoppie_btn: bool = Input.is_action_pressed("trick_stoppie")
	var spin_l: float = Input.get_action_strength("trick_spin_left")
	var spin_r: float = Input.get_action_strength("trick_spin_right")
	var special_btn: bool = Input.is_action_pressed("stunt_special")
	return {
		"throttle": thr,
		"brake_rear": brk_r,
		"brake_front": brk_f,
		"steer": str_l - str_r,
		"spin": spin_l - spin_r,
		"sprint": Input.is_action_pressed("sprint_tuck") or ui_sprint_active,
		"hop_held": Input.is_action_pressed("jump_hop"),
		"whip": whip_btn,
		"manual": wheelie_btn,
		"handbrake": handbrake_btn,
		"wheelie": wheelie_btn,
		"stoppie": stoppie_btn,
		"stunt_special": special_btn,
	}

func reset_at(xform: Transform3D) -> void:
	freeze = true
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	global_transform = xform
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, xform)
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
	_sim_pos = xform.origin
	_use_sim_pos = true
	var fwd: Vector3 = -xform.basis.z
	yaw_rad = atan2(-fwd.x, -fwd.z)
	pitch_rad = asin(clampf(fwd.y, -0.8, 0.8))
	visual_roll_rad = 0.0
	roll_vel = 0.0
	yaw_rate_rad_s = 0.0
	pitch_vel = 0.0
	fwd_speed_mps = 0.0
	vert_vel = 0.0
	_prev_vert_vel = 0.0
	lat_accel_mps2 = 0.0
	long_accel_mps2 = 0.0
	slope_sin = clampf(-fwd.y, -0.55, 0.62)
	gear_ratio = 1.6
	pedaling_weight = 0.0
	standing_sprint_weight = 0.0
	weight_transfer_f = 0.46
	front_comp_vel = 0.0
	rear_comp_vel = 0.0
	roughness_energy = 0.0
	chassis_vert_accel = 0.0
	stamina = stamina_max
	stamina_exhausted = false
	is_sprinting = false
	ui_sprint_active = false
	_sprint_regen_delay = 0.0
	_peak_up_pitch = 0.0
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	is_crashed = false
	push_mode = false
	front_comp_m = 0.020
	rear_comp_m = 0.025
	front_grounded = true
	rear_grounded = true
	steer_rad = 0.0
	lean_norm = 0.0
	whip_norm = 0.0
	hop_charge = 0.0
	airtime_sec = 0.0
	is_airborne = false
	is_manual = false
	is_handbraking = false
	drift_slip_rad = 0.0
	is_stoppie = false
	wheelie_pitch_rad = 0.0
	wheelie_sec = 0.0
	stoppie_pitch_rad = 0.0
	stoppie_sec = 0.0
	air_spin_yaw_rad = 0.0
	air_spin_accum_deg = 0.0
	_air_spin_rate_rad_s = 0.0
	air_flip_pitch_rad = 0.0
	air_flip_accum_deg = 0.0
	_air_flip_rate_rad_s = 0.0
	_last_flip_dir = 1.0
	active_air_stunt = ""
	water_submerge_depth = 0.0
	_water_splash_cd = 0.0
	_special_prev = false
	_off_track_timer = 0.0
	_last_safe_wp_idx = 4
	_wheelie_awarded = false
	_stoppie_awarded = false
	_bump_roll_imp = 0.0
	instability = 0.0
	trick_combo = 0
	combo_timer = 0.0
	_was_airborne = false
	_has_prev_ground = false
	current_slip_norm = 0.0
	front_wheel_rad = 0.0
	rear_wheel_rad = 0.0
	crank_rad = 0.0
	speed_mps = 0.0
	last_input = {}
	_crash_cooldown = 0.8
	_no_ground_time = 0.0
	_oob_check_tick = 0
	freeze = true
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	_sync_wheel_colliders()
	reset_physics_interpolation()

func _sync_wheel_colliders() -> void:
	if _front_wheel_col == null or _rear_wheel_col == null:
		return
	_front_wheel_col.position = Vector3(0.0, R_WHEEL, -0.64)
	_rear_wheel_col.position = Vector3(0.0, R_WHEEL, 0.64)

func _enforce_no_sink_guard(max_allowed_pen_m: float) -> void:
	var space := get_world_3d().direct_space_state
	var up: Vector3 = global_transform.basis.y
	var eff_r: float = 0.352 * absf(up.y) + 0.055 * sqrt(maxf(0.0, 1.0 - up.y * up.y))
	var max_lift: float = 0.0
	for local_ax in [Vector3(0.0, R_WHEEL, -0.64), Vector3(0.0, R_WHEEL, 0.64)]:
		var ax_w: Vector3 = global_transform * (local_ax as Vector3)
		_ray_guard.from = ax_w + Vector3(0.0, 3.0, 0.0)
		_ray_guard.to = ax_w + Vector3(0.0, -2.5, 0.0)
		var hit := space.intersect_ray(_ray_guard)
		if not hit.is_empty():
			var gy: float = (hit["position"] as Vector3).y
			var pen: float = gy - (ax_w.y - eff_r)
			if pen > max_allowed_pen_m:
				max_lift = maxf(max_lift, pen)
	if max_lift > 0.0:
		global_position.y += max_lift
		if linear_velocity.y < 0.0:
			linear_velocity.y = 0.0

func trigger_crash(eject_bonus: float = 0.0) -> void:
	if is_crashed:
		return
	is_crashed = true
	_use_sim_pos = false
	var fwd_v := Vector3(-sin(yaw_rad), 0.0, -cos(yaw_rad))
	var launch_spd: float = maxf(fwd_speed_mps, eject_bonus * 0.5)
	freeze = false
	_sync_wheel_colliders()
	linear_velocity = fwd_v * launch_spd + Vector3(0.0, maxf(vert_vel, 0.8), 0.0)
	angular_velocity = Vector3(randf_range(-2.2, 2.2), randf_range(-1.8, 1.8), randf_range(-3.5, 3.5))
	emit_signal("crashed", maxf(speed_mps, eject_bonus), global_position)

func apply_external_bump(lateral_n: Vector3, push_m: float, wobble_roll: float, speed_mul: float = 0.90, instability_add: float = 0.32) -> void:
	if is_crashed or world_loading:
		return
	var ln: Vector3 = Vector3(lateral_n.x, 0.0, lateral_n.z)
	if ln.length_squared() > 0.001:
		ln = ln.normalized()
		if _use_sim_pos:
			_sim_pos += ln * push_m
		global_position += ln * push_m
	roll_vel += wobble_roll
	_bump_roll_imp = clampf(_bump_roll_imp + wobble_roll * 0.12, -0.45, 0.45)
	fwd_speed_mps = maxf(0.0, fwd_speed_mps * clampf(speed_mul, 0.35, 1.0))
	front_comp_vel += absf(wobble_roll) * 0.18
	rear_comp_vel += absf(wobble_roll) * 0.14
	instability = clampf(instability + instability_add, 0.0, 1.4)
	if instability >= 1.0 and _crash_cooldown <= 0.0 and not _use_external_input and fwd_speed_mps > 3.5:
		trigger_crash(maxf(fwd_speed_mps, 5.5))
		return
	emit_signal("bike_bumped", clampf(push_m * 1.4 + absf(wobble_roll) * 0.14, 0.35, 1.0), signf(wobble_roll))

func _award_stunt(stunt_name: String, base_pts: int) -> void:
	trick_combo = mini(trick_combo + 1, 6)
	combo_timer = 4.2
	var pts: int = int(round(float(base_pts) * (1.0 + float(trick_combo - 1) * 0.25)))
	stamina = minf(stamina_max, stamina + 18.0) # Stunt Stamina Burst reward!
	if stamina >= 20.0:
		stamina_exhausted = false
	var tag: String = "%s (x%d)" % [stunt_name, trick_combo] if trick_combo > 1 else stunt_name
	emit_signal("stunt_completed", tag, pts)

func _physics_process(delta: float) -> void:
	if world_loading:
		return
	if _crash_cooldown > 0.0 and (controls_enabled or _use_external_input or is_crashed):
		_crash_cooldown -= delta
	if _obs_hit_cd > 0.0:
		_obs_hit_cd -= delta
	if _water_splash_cd > 0.0:
		_water_splash_cd -= delta
	instability = maxf(0.0, instability - 0.55 * delta)
	if combo_timer > 0.0:
		combo_timer -= delta
		if combo_timer <= 0.0:
			trick_combo = 0

	if weather_system != null:
		current_grip = weather_system.get_surface_grip_profile(current_surface)

	if push_mode:
		_use_sim_pos = false
		last_input = {}
		pedaling_weight = lerpf(pedaling_weight, 0.0, 1.0 - exp(-10.0 * delta))
		standing_sprint_weight = lerpf(standing_sprint_weight, 0.0, 1.0 - exp(-10.0 * delta))
		_step_push_mode(delta)
		return

	if is_crashed:
		_use_sim_pos = false
		last_input = {}
		_sync_wheel_colliders()
		_enforce_no_sink_guard(0.012)
		if global_position.y < -35.0:
			_recover_crashed_from_abyss()
		speed_mps = linear_velocity.length()
		front_comp_m = lerpf(front_comp_m, 0.0, 1.0 - exp(-10.0 * delta))
		rear_comp_m = lerpf(rear_comp_m, 0.0, 1.0 - exp(-10.0 * delta))
		return

	if not controls_enabled and not _use_external_input and fwd_speed_mps <= 0.01 and not is_airborne:
		last_input = {}
		return

	freeze = true
	_sync_wheel_colliders()

	var inp: Dictionary = _read_input()
	last_input = inp
	var throttle: float = clampf(float(inp.get("throttle", 0.0)), 0.0, 1.0)
	var b_rear: float = clampf(float(inp.get("brake_rear", 0.0)), 0.0, 1.0)
	var b_front: float = clampf(float(inp.get("brake_front", 0.0)), 0.0, 1.0)
	var steer_in: float = clampf(float(inp.get("steer", 0.0)), -1.0, 1.0)
	var spin_in: float = clampf(float(inp.get("spin", 0.0)), -1.0, 1.0)
	var sprint: bool = bool(inp.get("sprint", false))
	var hop_held: bool = bool(inp.get("hop_held", false))
	var whip_in: bool = bool(inp.get("whip", false))
	var handbrake_in: bool = bool(inp.get("handbrake", false))
	var wheelie_in: bool = bool(inp.get("wheelie", false))
	var stoppie_in: bool = bool(inp.get("stoppie", false))
	var special_in: bool = bool(inp.get("stunt_special", false))
	var special_just: bool = special_in and not _special_prev
	_special_prev = special_in
	is_handbraking = (not is_airborne) and handbrake_in
	is_manual = (not is_airborne) and (bool(inp.get("manual", false)) or wheelie_in) and fwd_speed_mps > 3.2 and not stoppie_in
	is_stoppie = (not is_airborne) and stoppie_in and fwd_speed_mps > 4.0

	var raw_trac: float = float(current_grip.get("traction", 1.0))
	var raw_lat: float = float(current_grip.get("lateral_grip", 1.05))
	var raw_brk: float = float(current_grip.get("braking", 1.0))
	var raw_drag: float = float(current_grip.get("rolling_drag", 0.018))
	var wet_i: float = float(current_grip.get("wetness", 0.0))
	var snow_i: float = float(current_grip.get("snow_cover", 0.0))
	var rain_i: float = float(current_grip.get("rain_intensity", 0.0))
	var snow_drag_mul: float = float(current_grip.get("snow_drag_mul", 1.0))
	var hydro_onset: float = float(current_grip.get("hydroplane_onset_mps", 999.0)) * bike_wet_res
	var hydro_sev: float = float(current_grip.get("hydroplane_severity", 0.0))
	# Modulate weather grip losses by bike tire compound (wet_res / snow_res)!
	var wet_bonus: float = clampf(1.0 + (bike_wet_res - 1.0) * wet_i, 0.90, 1.28)
	var snow_bonus: float = clampf(1.0 + (bike_snow_res - 1.0) * snow_i, 0.90, 1.32)
	var trac: float = clampf(raw_trac * bike_grip_mul * wet_bonus * snow_bonus, 0.30, 1.28)
	var lat_grip: float = clampf(raw_lat * bike_grip_mul * wet_bonus * snow_bonus, 0.28, 1.30)
	var brk_mul: float = clampf(raw_brk * wet_bonus * snow_bonus, 0.30, 1.26)
	var roll_drag: float = raw_drag * (snow_drag_mul / maxf(0.85, bike_snow_res) if snow_i >= 0.20 else 1.0)
	# Heavy-rain speed-dependent HYDROPLANING physics!
	if (not is_airborne) and rain_i >= 0.25 and fwd_speed_mps > hydro_onset:
		hydroplane_01 = clampf(((fwd_speed_mps - hydro_onset) / 14.0) * maxf(0.55, hydro_sev), 0.0, 0.68)
		lat_grip *= (1.0 - hydroplane_01 * 0.42)
		brk_mul *= (1.0 - hydroplane_01 * 0.38)
		if absf(steer_in) > 0.35:
			instability = clampf(instability + hydroplane_01 * 0.48 * delta, 0.0, 1.4)
	else:
		hydroplane_01 = lerpf(hydroplane_01, 0.0, 1.0 - exp(-8.0 * delta))

	# 1. Steering angle & rotational inertia yaw rate (A/+1 = Left -> +yaw_rate -> +visual_roll = LEAN LEFT!)
	var speed_t: float = clampf(fwd_speed_mps / 22.0, 0.0, 1.0)
	var max_steer: float = lerpf(0.46, 0.14, speed_t)
	var steer_tgt: float = steer_in * max_steer
	var steer_step: float = 10.0 * delta
	steer_rad = clampf(steer_rad + clampf(steer_tgt - steer_rad, -steer_step, steer_step), -max_steer, max_steer)

	var grip_auth: float = clampf(lat_grip, 0.58, 1.15)
	var turn_auth: float = lerpf(2.30, 1.15, speed_t) * grip_auth
	if is_handbraking and fwd_speed_mps > 2.5:
		turn_auth *= 1.62 # locked-rear handbrake drift carve!
	elif b_rear > 0.35 and fwd_speed_mps > 3.0:
		turn_auth *= 1.32 # progressive rear-brake oversteer drift carve!
	var steer_scale: float = clampf(0.28 + fwd_speed_mps / 4.2, 0.28, 1.0)
	if is_airborne:
		# Mid-air separation: A/D/L-Stick X applies ONLY subtle aerodynamic air-steer (never spins/whips!)
		yaw_rate_rad_s = lerpf(yaw_rate_rad_s, steer_in * 0.36, 1.0 - exp(-10.0 * delta))
		yaw_rad += steer_in * 0.36 * delta
	else:
		var target_yaw_rate: float = steer_in * turn_auth * steer_scale
		yaw_rate_rad_s = lerpf(yaw_rate_rad_s, target_yaw_rate, 1.0 - exp(-10.5 * delta))
		yaw_rad += yaw_rate_rad_s * delta
	lat_accel_mps2 = fwd_speed_mps * yaw_rate_rad_s # + = left turn centripetal accel
	var w_drift_tgt: float = 0.0
	if (not is_airborne) and fwd_speed_mps > 6.0 and absf(steer_in) > 0.25:
		if snow_i >= 0.35:
			w_drift_tgt = -steer_in * deg_to_rad(14.0) * clampf(snow_i, 0.35, 1.0) / maxf(0.85, bike_snow_res)
		elif hydroplane_01 > 0.08:
			w_drift_tgt = -steer_in * deg_to_rad(18.0) * hydroplane_01
		elif rain_i >= 0.25:
			w_drift_tgt = -steer_in * deg_to_rad(8.0) * rain_i / maxf(0.85, bike_wet_res)
	weather_drift_rad = lerpf(weather_drift_rad, w_drift_tgt, 1.0 - exp(-7.5 * delta))
	var drift_tgt: float = (-steer_in * deg_to_rad(25.0)) if (is_handbraking and fwd_speed_mps > 3.0) else weather_drift_rad
	drift_slip_rad = lerpf(drift_slip_rad, drift_tgt, 1.0 - exp(-9.5 * delta))

	var flat_fwd := Vector3(-sin(yaw_rad), 0.0, -cos(yaw_rad))
	var pos: Vector3 = _sim_pos if _use_sim_pos else global_position

	# 2a. Hydrodynamic water depth query (flowing river heavy drag, pothole dip/jump/splash, deep-lake recovery)
	if _pothole_pop_cd > 0.0:
		_pothole_pop_cd -= delta
	var prev_w_depth: float = water_submerge_depth
	var w_depth: float = map_loader.get_water_depth_at(pos) if (map_loader != null and map_loader.has_method("get_water_depth_at")) else 0.0
	water_submerge_depth = w_depth
	if w_depth > 0.92:
		_recover_active_to_waypoint("deep_water_submerged")
		return
	var ph_info: Dictionary = map_loader.get_pothole_interaction_at(pos) if (map_loader != null and map_loader.has_method("get_pothole_interaction_at")) else {"in_pothole": false, "r_norm": 1.0, "depth_m": 0.0}
	var in_ph: bool = bool(ph_info.get("in_pothole", false))
	var ph_r: float = float(ph_info.get("r_norm", 1.0))
	in_river_now = (w_depth >= 0.22 and w_depth <= 0.58 and not in_ph)
	if in_ph and not is_airborne:
		# Pothole entry/basin dip + water splash!
		if not _prev_in_pothole:
			front_comp_vel += clampf(fwd_speed_mps * 0.11, 0.8, 2.2)
			rear_comp_vel += clampf(fwd_speed_mps * 0.09, 0.6, 1.8)
			_pothole_dip_impulse = 0.14
			if fwd_speed_mps > 2.5 and _water_splash_cd <= 0.0:
				_water_splash_cd = 0.22
				emit_signal("water_splashed", 0.18, fwd_speed_mps)
		# Exit-lip upward kick / mini-jump when blasting across pothole lip!
		if ph_r >= 0.56 and _pothole_pop_cd <= 0.0 and fwd_speed_mps > 7.5:
			_pothole_pop_cd = 0.65
			vert_vel = maxf(vert_vel, clampf(fwd_speed_mps * 0.14, 1.8, 4.0))
			is_airborne = true
			pitch_vel -= 0.85
			pothole_jumps_count += 1
			emit_signal("water_splashed", 0.24, fwd_speed_mps)
	elif _prev_in_pothole and not in_ph and not is_airborne and _pothole_pop_cd <= 0.0 and fwd_speed_mps > 7.5:
		_pothole_pop_cd = 0.65
		vert_vel = maxf(vert_vel, clampf(fwd_speed_mps * 0.135, 1.7, 3.8))
		is_airborne = true
		pitch_vel -= 0.80
		pothole_jumps_count += 1
		emit_signal("water_splashed", 0.22, fwd_speed_mps)
	_prev_in_pothole = in_ph
	_pothole_dip_impulse = lerpf(_pothole_dip_impulse, 0.0, 1.0 - exp(-10.0 * delta))

	var f_water: float = 0.0
	if w_depth > 0.04 and not is_airborne:
		if in_river_now:
			trac *= 0.66
			f_water = minf(0.5 * 28.0 * fwd_speed_mps * fwd_speed_mps * clampf(w_depth / 0.34, 0.45, 1.25), mass * 16.0)
			front_comp_vel *= exp(-4.0 * delta)
			rear_comp_vel *= exp(-4.0 * delta)
		elif w_depth <= 0.44:
			trac *= 0.78
			f_water = minf(0.5 * 16.0 * fwd_speed_mps * fwd_speed_mps * clampf(w_depth / 0.40, 0.15, 1.0), mass * 10.5)
		else:
			trac *= 0.52
			f_water = minf(0.5 * 42.0 * fwd_speed_mps * fwd_speed_mps, mass * 22.0)
			front_comp_vel *= exp(-6.0 * delta)
			rear_comp_vel *= exp(-6.0 * delta)
		if (prev_w_depth <= 0.04 or _water_splash_cd <= 0.0) and fwd_speed_mps > 2.0:
			_water_splash_cd = 0.22
			emit_signal("water_splashed", w_depth, fwd_speed_mps)

	# 2. Dual-axle ground probe directly beneath front (+0.64m) & rear (-0.64m) axles
	var space := get_world_3d().direct_space_state
	var probe_down_y: float = -48.0 if is_airborne else -7.5
	var probe_up_y: float = 3.5 if is_airborne else 2.2
	var f_xy: Vector3 = pos + flat_fwd * 0.64
	var r_xy: Vector3 = pos - flat_fwd * 0.64
	_ray_f.from = Vector3(f_xy.x, pos.y + probe_up_y, f_xy.z)
	_ray_f.to = Vector3(f_xy.x, pos.y + probe_down_y, f_xy.z)
	var hf := space.intersect_ray(_ray_f)
	_ray_r.from = Vector3(r_xy.x, pos.y + probe_up_y, r_xy.z)
	_ray_r.to = Vector3(r_xy.x, pos.y + probe_down_y, r_xy.z)
	var hr := space.intersect_ray(_ray_r)

	var has_ground: bool = (not hf.is_empty() and not hr.is_empty())
	var ground_y: float = pos.y
	var target_pitch: float = pitch_rad
	var pf_y: float = pos.y
	var pr_y: float = pos.y

	if has_ground:
		var pf: Vector3 = hf["position"] as Vector3
		var pr: Vector3 = hr["position"] as Vector3
		pf_y = pf.y
		pr_y = pr.y
		ground_y = (pf_y + pr_y) * 0.5
		var diff_fr: Vector3 = pf - pr
		if diff_fr.length_squared() > 0.0001:
			var s_fwd: Vector3 = diff_fr.normalized()
			target_pitch = asin(clampf(s_fwd.y, -0.58, 0.58))
			slope_sin = clampf(-s_fwd.y, -0.55, 0.62) # positive downhill!

	# 3. Coupled drivetrain + Stamina-gated Sprint + ALWAYS-VISIBLE pedaling when holding W/Shift!
	if ui_sprint_active and not stamina_exhausted and stamina > 0.5 and not is_airborne and not _use_external_input:
		throttle = maxf(throttle, 1.0)
	var sprint_allowed: bool = sprint and (not stamina_exhausted) and (stamina > 0.5) and (throttle > 0.08 or ui_sprint_active) and (not is_airborne)
	is_sprinting = sprint_allowed

	if is_sprinting:
		stamina = maxf(0.0, stamina - 22.0 * delta)
		_sprint_regen_delay = 0.65
		if stamina <= 0.1:
			stamina = 0.0
			stamina_exhausted = true
			is_sprinting = false
			ui_sprint_active = false
	else:
		if _sprint_regen_delay > 0.0:
			_sprint_regen_delay -= delta
		else:
			var regen_rate: float = 22.0 if throttle <= 0.08 else (4.0 if slope_sin < -0.10 else 11.0)
			stamina = minf(stamina_max, stamina + regen_rate * delta)
			if stamina_exhausted and stamina >= 20.0:
				stamina_exhausted = false

	var tgt_gear: float = clampf(1.25 + (fwd_speed_mps / 24.0) * 2.35 + maxf(0.0, slope_sin) * 0.45 - maxf(0.0, -slope_sin) * 0.55, 1.25, 3.60)
	gear_ratio = lerpf(gear_ratio, tgt_gear, 1.0 - exp(-4.5 * delta))

	var is_pedaling: bool = (not is_airborne) and ((throttle > 0.08) or is_sprinting)
	var want_stand: bool = is_sprinting or (is_pedaling and ((slope_sin < -0.09 and throttle > 0.65) or (fwd_speed_mps < 4.5 and throttle > 0.85)))
	pedaling_weight = lerpf(pedaling_weight, 1.0 if is_pedaling else 0.0, 1.0 - exp(-9.0 * delta))
	standing_sprint_weight = lerpf(standing_sprint_weight, 1.0 if want_stand else 0.0, 1.0 - exp(-7.5 * delta))

	var f_drive: float = 0.0
	var f_brake: float = 0.0
	var f_grav: float = mass * 9.81 * slope_sin
	var f_roll: float = 0.0
	var aero_scale: float = bike_aero_cda / 0.315
	var dh_tuck: float = clampf((slope_sin - 0.04) / 0.16, 0.0, 1.0)
	var cda: float = (lerpf(0.20, 0.122, dh_tuck) if is_sprinting else (lerpf(0.24, 0.138, dh_tuck) if (not is_pedaling and slope_sin > 0.05) else (0.36 if want_stand else lerpf(0.32, 0.162, dh_tuck)))) * aero_scale
	var f_aero: float = 0.5 * 1.225 * cda * fwd_speed_mps * fwd_speed_mps
	var f_hydro: float = 0.5 * 0.42 * hydroplane_01 * fwd_speed_mps * fwd_speed_mps if hydroplane_01 > 0.01 else 0.0

	if not is_airborne:
		var p_max: float = maxf(12.0, (max_sprint_speed_flat if is_sprinting else max_pedal_speed_flat) + minf(0.0, slope_sin) * 42.0)
		if is_pedaling:
			var base_thrust: float = (pedal_accel_sprint * 1.38 if is_sprinting else (pedal_accel_sprint if want_stand else pedal_accel_normal)) * mass
			# Pedal drive tapers smoothly to 0 at bike's own flat-line top speed (gravity can push far beyond it!)
			var spinout_taper: float = clampf(1.0 - maxf(0.0, fwd_speed_mps - (p_max - 4.0)) / 4.0, 0.0, 1.0)
			var cadence_pulse: float = 1.0 + 0.08 * sin(crank_rad * 2.0) * pedaling_weight
			f_drive = maxf(throttle, 1.0 if is_sprinting else 0.0) * base_thrust * trac * spinout_taper * cadence_pulse
		# Longitudinal weight transfer from previous tick accel & slope
		var dw: float = clampf((-long_accel_mps2 * 0.88) / WHEELBASE_M, -0.32, 0.38)
		weight_transfer_f = 0.90 if is_stoppie else clampf(0.46 + dw + slope_sin * 0.22, 0.15, 0.86)
		var wr: float = 1.0 - weight_transfer_f
		var f_brk_front: float = ((10.5 * mass) if is_stoppie else (b_front * weight_transfer_f * 1.85 * (brake_decel_front * mass))) * brk_mul
		var f_brk_rear: float = (b_rear * wr * 1.65 * (brake_decel_rear * mass)) * brk_mul
		var f_brk_hb: float = (8.5 * mass * brk_mul) if is_handbraking else 0.0
		f_brake = f_brk_front + f_brk_rear + f_brk_hb
		f_roll = mass * 9.81 * cos(pitch_rad) * (roll_drag * 1.15) * clampf(fwd_speed_mps / 0.8, 0.0, 1.0)

	var net_accel: float = (f_drive + f_grav - f_brake - f_roll - f_aero - f_water - f_hydro) / mass
	if is_airborne:
		net_accel = (-f_aero) / mass
	long_accel_mps2 = lerpf(long_accel_mps2, net_accel, 1.0 - exp(-10.0 * delta))
	# UNCAPPED speed! Bounded strictly by real physics (gravity, slope, aero drag, water/snow drag).
	# Only a non-gameplay numerical explosion guard (110.0 m/s = 396 km/h) remains.
	if w_depth > 0.44 and fwd_speed_mps > 4.2:
		fwd_speed_mps = clampf(fwd_speed_mps + net_accel * delta, 4.2, 110.0)
	else:
		fwd_speed_mps = clampf(fwd_speed_mps + net_accel * delta, 0.0, 110.0)

	# 4. Oriented Full-Footprint Bike Obstacle Sweep (front wheel, handlebars & rear wheel accurate contact!)
	var move_vec: Vector3 = flat_fwd * (fwd_speed_mps * delta)
	if move_vec.length_squared() > 1e-8:
		var bike_basis := Basis(Vector3.UP, yaw_rad)
		var sweep_xf := Transform3D(bike_basis, pos + Vector3(0.0, 0.74, 0.0))
		_shape_sweep.transform = sweep_xf
		_shape_sweep.motion = move_vec
		var cast_res: PackedFloat32Array = space.cast_motion(_shape_sweep)
		var safe_frac: float = cast_res[0] if cast_res.size() >= 2 else 1.0
		if safe_frac < 0.999:
			var hit_xf := Transform3D(bike_basis, sweep_xf.origin + move_vec * cast_res[1])
			_shape_sweep.transform = hit_xf
			_shape_sweep.motion = Vector3.ZERO
			var rest: Dictionary = space.get_rest_info(_shape_sweep)
			var n_obs: Vector3 = (rest.get("normal", -flat_fwd) as Vector3) if not rest.is_empty() else -flat_fwd
			var hit_obj: Object = instance_from_id(int(rest.get("collider_id", 0))) if not rest.is_empty() else null
			var obs_kind: String = String(hit_obj.get_meta("obstacle_kind", "")) if (hit_obj != null and hit_obj.has_meta("obstacle_kind")) else ""
			var is_soft_rail: bool = (hit_obj != null and hit_obj.has_meta("guardrail_type") and String(hit_obj.get_meta("guardrail_type")) == "soft")
			var is_hard_rail: bool = (hit_obj != null and hit_obj.has_meta("guardrail_type") and String(hit_obj.get_meta("guardrail_type")) == "hard")
			var is_soft_pad: bool = (obs_kind == "soft_pad")
			var is_knockable: bool = (obs_kind == "knockable")
			var is_soft_like: bool = is_soft_rail or is_soft_pad
			last_obstacle_kind = obs_kind if not obs_kind.is_empty() else ("soft_rail" if is_soft_rail else ("hard_rail" if is_hard_rail else "solid"))
			n_obs.y = 0.0
			if n_obs.length_squared() < 0.01:
				n_obs = -flat_fwd
			else:
				n_obs = n_obs.normalized()
			var v_into: float = maxf(0.0, (flat_fwd * fwd_speed_mps).dot(-n_obs))
			if is_knockable:
				# Knockable light props (cones, boundary stakes, course poles, warning signs): NEVER crash!
				pos += move_vec * 0.96
				fwd_speed_mps *= 0.93
				var kn_side: float = signf(flat_fwd.cross(n_obs).y)
				steer_rad += kn_side * clampf(v_into * 0.008, 0.0, 0.06)
				roll_vel += kn_side * clampf(v_into * 0.10, 0.2, 1.2)
				instability = clampf(instability + 0.08, 0.0, 1.4)
				if v_into > 0.8 and _obs_hit_cd <= 0.0:
					_obs_hit_cd = 0.16
					emit_signal("obstacle_collided", minf(v_into, 4.5), true, kn_side)
			else:
				var base_hard_thr: float = 9.5 if is_hard_rail else (8.5 if (obs_kind == "ramp_wall" or obs_kind == "prop") else (6.8 if (obs_kind == "tree" or obs_kind == "rock" or obs_kind == "concrete_barrier" or obs_kind == "vehicle" or obs_kind == "building") else 7.4))
				var hard_thr: float = (base_hard_thr - 1.8) if (absf(visual_roll_rad) > deg_to_rad(18.0) or instability > 0.45) else base_hard_thr
				var soft_thr: float = 18.5 if is_soft_pad else (12.5 if instability > 0.45 else 16.5)
				var crash_thr: float = soft_thr if is_soft_like else hard_thr
				if _crash_cooldown <= 0.0 and v_into > crash_thr:
					pos += move_vec * maxf(0.0, safe_frac - 0.015)
					global_position = pos
					trigger_crash(fwd_speed_mps)
					return
				# Advance to exact contact, re-sweep tangent slide along surface normal!
				pos += move_vec * maxf(0.0, safe_frac - 0.015)
				var rem: Vector3 = move_vec * (1.0 - safe_frac)
				var slide_damp: float = 0.92 if is_soft_pad else (0.90 if is_soft_rail else (0.84 if is_hard_rail else 0.72))
				var slide: Vector3 = (rem - n_obs * rem.dot(n_obs)) * slide_damp
				if slide.length_squared() > 1e-8:
					_shape_sweep.transform = Transform3D(bike_basis, pos + Vector3(0.0, 0.74, 0.0))
					_shape_sweep.motion = slide
					var s_res: PackedFloat32Array = space.cast_motion(_shape_sweep)
					var s_frac: float = s_res[0] if s_res.size() >= 2 else 1.0
					pos += slide * maxf(0.0, s_frac - 0.015)
				var abs_frac: float = clampf(v_into / 20.0, 0.10, 0.34) if is_soft_pad else (clampf(v_into / 18.0, 0.08, 0.42) if is_soft_rail else (clampf(v_into / 12.0, 0.12, 0.65) if is_hard_rail else clampf(v_into / 8.8, 0.18, 0.94)))
				fwd_speed_mps *= (1.0 - abs_frac)
				front_comp_vel += v_into * (0.16 if is_soft_pad else (0.20 if is_soft_rail else (0.35 if is_hard_rail else 0.52)))
				var obs_side: float = signf(flat_fwd.cross(n_obs).y)
				steer_rad += obs_side * clampf(v_into * (0.022 if is_soft_like else 0.018), 0.0, 0.12)
				roll_vel += obs_side * clampf(v_into * (0.22 if is_soft_pad else (0.26 if is_soft_rail else 0.58)), 0.5, 4.4)
				instability = clampf(instability + (clampf(v_into * 0.035, 0.05, 0.24) if is_soft_pad else (clampf(v_into * 0.045, 0.06, 0.32) if is_soft_rail else clampf(v_into * 0.095, 0.16, 0.65))), 0.0, 1.4)
				if instability >= 1.0 and fwd_speed_mps > 4.5 and _crash_cooldown <= 0.0 and not _use_external_input:
					global_position = pos
					trigger_crash(fwd_speed_mps)
					return
				if v_into > 1.2 and _obs_hit_cd <= 0.0:
					_obs_hit_cd = 0.18
					emit_signal("obstacle_collided", v_into, is_soft_like, obs_side)
		else:
			pos += move_vec

	# Low-speed depenetration guard using oriented full-footprint sweep box (matches motion sweep!)
	var bike_basis_dp := Basis(Vector3.UP, yaw_rad)
	_shape_sweep.transform = Transform3D(bike_basis_dp, pos + Vector3(0.0, 0.74, 0.0))
	_shape_sweep.motion = Vector3.ZERO
	var depen: Dictionary = space.get_rest_info(_shape_sweep)
	if not depen.is_empty():
		var dn: Vector3 = depen.get("normal", Vector3.ZERO) as Vector3
		dn.y = 0.0
		if dn.length_squared() > 0.001:
			dn = dn.normalized()
			var cp: Vector3 = depen.get("point", pos) as Vector3
			var rad_dist: float = Vector2(cp.x - pos.x, cp.z - pos.z).length()
			var box_half_w: float = (_sweep_box.size.x * 0.5) if _sweep_box != null else 0.28
			var pen_depth: float = clampf(box_half_w - rad_dist, 0.015, 0.10)
			pos += dn * pen_depth

	# Re-probe ground at new XZ for crisp zero-lag surface tracking
	var probe_down_y2: float = -65.0 if is_airborne else -7.5
	var probe_up_y2: float = 3.5 if is_airborne else 2.2
	var nf_xy: Vector3 = pos + flat_fwd * 0.64
	var nr_xy: Vector3 = pos - flat_fwd * 0.64
	_ray_f.from = Vector3(nf_xy.x, pos.y + probe_up_y2, nf_xy.z)
	_ray_f.to = Vector3(nf_xy.x, pos.y + probe_down_y2, nf_xy.z)
	var nhf := space.intersect_ray(_ray_f)
	_ray_r.from = Vector3(nr_xy.x, pos.y + probe_up_y2, nr_xy.z)
	_ray_r.to = Vector3(nr_xy.x, pos.y + probe_down_y2, nr_xy.z)
	var nhr := space.intersect_ray(_ray_r)
	var npf_y: float = pf_y
	var npr_y: float = pr_y
	var on_road_l1: bool = false
	if not nhf.is_empty():
		var cf_obj: Object = nhf.get("collider", null)
		if cf_obj is CollisionObject3D and (((cf_obj as CollisionObject3D).collision_layer & 1) != 0):
			on_road_l1 = true
	if not nhr.is_empty():
		var cr_obj: Object = nhr.get("collider", null)
		if cr_obj is CollisionObject3D and (((cr_obj as CollisionObject3D).collision_layer & 1) != 0):
			on_road_l1 = true
	if not nhf.is_empty() and not nhr.is_empty():
		var npf: Vector3 = nhf["position"] as Vector3
		var npr: Vector3 = nhr["position"] as Vector3
		npf_y = npf.y
		npr_y = npr.y
		ground_y = (npf_y + npr_y) * 0.5
		# Hollow-Interior Escape Guard: NEVER let the bike sink inside a ramp, bridge, or prop shell!
		if not is_airborne and on_road_l1 and (ground_y > pos.y + 0.35 and ground_y < pos.y + 1.85):
			pos.y = ground_y + 0.02
			vert_vel = maxf(vert_vel, 0.0)
		var ndiff: Vector3 = npf - npr
		if ndiff.length_squared() > 0.0001:
			target_pitch = asin(clampf(ndiff.normalized().y, -0.58, 0.58))
		has_ground = true

	# Active void / out-of-bounds recovery guard (NEVER triggers while on Layer-1 road!)
	if has_ground:
		_no_ground_time = 0.0
	else:
		_no_ground_time += delta

	var is_oob: bool = false
	var oob_reason: String = ""
	if _no_ground_time > (5.5 if is_airborne else 1.8):
		is_oob = true
		oob_reason = "no_ground"
	elif map_loader != null and not on_road_l1:
		if map_loader.is_out_of_bounds(pos):
			is_oob = true
			oob_reason = "map_edge"
		else:
			_oob_check_tick += 1
			var need_wp_check: bool = (_oob_check_tick >= 10) or (_has_prev_ground and pos.y < _prev_ground_y - 26.0 and _oob_check_tick >= 4) or (pos.y < -35.0 and _oob_check_tick >= 8)
			if need_wp_check:
				_oob_check_tick = 0
				var wp_idx_chk: int = map_loader.find_nearest_waypoint_idx_hint(pos, _last_safe_wp_idx)
				var wp_chk: Dictionary = map_loader.get_waypoint_pose(wp_idx_chk)
				var wp_pos_c: Vector3 = wp_chk["pos"] as Vector3
				var wp_y: float = wp_pos_c.y
				var lat_dist_c: float = Vector2(pos.x - wp_pos_c.x, pos.z - wp_pos_c.z).length()
				var half_w_c: float = float(wp_chk.get("half_w", 6.5))
				if lat_dist_c <= half_w_c + 24.0:
					_last_safe_wp_idx = wp_idx_chk
				if pos.y < wp_y - 45.0:
					is_oob = true
					oob_reason = "fell_below_track"
				elif not _use_external_input and lat_dist_c > half_w_c + 44.0:
					_off_track_timer += delta * 10.0
					if _off_track_timer > 3.0:
						_off_track_timer = 0.0
						is_oob = true
						oob_reason = "off_track_shortcut"
				else:
					_off_track_timer = maxf(0.0, _off_track_timer - delta * 6.0)
	elif map_loader != null and on_road_l1:
		_off_track_timer = 0.0
		_oob_check_tick += 1
		if _oob_check_tick >= 6:
			_oob_check_tick = 0
			_last_safe_wp_idx = map_loader.find_nearest_waypoint_idx_hint(pos, _last_safe_wp_idx)

	if is_oob:
		_recover_active_to_waypoint(oob_reason)
		return

	# 5. Real terrain-bump excitation & independent wheel suspension ODE (no fake sine-wave bounce!)
	var v_bump_f: float = 0.0
	var v_bump_r: float = 0.0
	if _has_prev_ground and has_ground and not is_airborne:
		var baseline_dy: float = fwd_speed_mps * sin(pitch_rad) * delta
		v_bump_f = clampf(((npf_y - _prev_pf_y) - baseline_dy) / maxf(delta, 0.008), -5.5, 5.5)
		v_bump_r = clampf(((npr_y - _prev_pr_y) - baseline_dy) / maxf(delta, 0.008), -5.5, 5.5)
		front_comp_vel += v_bump_f * 0.42
		rear_comp_vel += v_bump_r * 0.42
	var raw_rough: float = clampf((absf(v_bump_f) + absf(v_bump_r)) * 0.25, 0.0, 1.0)
	roughness_energy = lerpf(roughness_energy, raw_rough, 1.0 - exp(-6.0 * delta))

	# 6. Vertical motion: grounded, bunny-hop, real ramp/drop big-air launch & impact-angle landing
	var drop_gap: float = (pos.y - ground_y) if has_ground else 0.0
	if not is_airborne:
		if has_ground and drop_gap < 0.15:
			_peak_up_pitch = maxf(maxf(0.0, maxf(pitch_rad, target_pitch)), lerpf(_peak_up_pitch, maxf(0.0, pitch_rad), 1.0 - exp(-4.5 * delta)))
		else:
			_peak_up_pitch = lerpf(_peak_up_pitch, 0.0, 1.0 - exp(-3.0 * delta))
		var ramp_launch: bool = (_peak_up_pitch > 0.11 and drop_gap > 0.24 and fwd_speed_mps > 5.0)
		var drop_launch: bool = (not ramp_launch) and (drop_gap > 0.45 and fwd_speed_mps > 6.5)
		if has_ground and (ramp_launch or drop_launch):
			is_airborne = true
			_was_airborne = true
			if ramp_launch:
				# Purely velocity- & ramp-angle-based launch: rolling slowly gives a small lip hop,
				# charging a steep mega kicker/cliff at 24+ m/s launches massive clean air!
				var launch_ang: float = clampf(maxf(pitch_rad, _peak_up_pitch), 0.16, 0.54)
				vert_vel = clampf(fwd_speed_mps * sin(launch_ang) * 0.72 + 0.55, 2.2, 10.4)
				pitch_vel = clampf(launch_ang * 1.35, 0.20, 0.85)
			else:
				# Cliff / step-down drop: carry exact vertical exit velocity (no artificial upward pop!)
				vert_vel = clampf(fwd_speed_mps * sin(pitch_rad), -7.5, 1.4)
				pitch_vel = clampf((target_pitch - pitch_rad) * 2.0, -0.9, 0.5)
			airtime_sec = 0.0
			hop_charge = 0.0
			_peak_up_pitch = 0.0
		else:
			if hop_held:
				hop_charge = minf(1.0, hop_charge + delta * 3.4)
			elif hop_charge > 0.12:
				# Velocity-scaled MTB bunny-hop — clears rivers & potholes cleanly when timed well!
				var spd_hop_bonus: float = clampf(fwd_speed_mps * 0.065, 0.0, 1.55)
				vert_vel = lerpf(4.9, 7.1, hop_charge) + spd_hop_bonus
				pitch_vel = 0.55 * hop_charge
				is_airborne = true
				_was_airborne = true
				airtime_sec = 0.0
				hop_charge = 0.0
				emit_signal("hopped")
			else:
				hop_charge = 0.0

			if not is_airborne and has_ground:
				pos.y = ground_y
				vert_vel = 0.0
				front_grounded = not is_manual
				rear_grounded = not is_stoppie
				# Wheelie (+26..+33 deg nose-up) & Stoppie (-25 deg nose-down) physics
				if is_manual:
					wheelie_sec += delta
					var w_tgt: float = deg_to_rad(lerpf(26.0, 33.0, clampf(wheelie_sec / 0.8, 0.0, 1.0)))
					wheelie_pitch_rad = lerpf(wheelie_pitch_rad, w_tgt, 1.0 - exp(-8.5 * delta))
					if not _wheelie_awarded and wheelie_sec >= 1.2:
						_wheelie_awarded = true
						_award_stunt("WHEELIE", 650)
				else:
					if wheelie_sec >= 1.2 and not _wheelie_awarded:
						_award_stunt("WHEELIE", int(clampf(wheelie_sec * 420.0, 400.0, 1800.0)))
					wheelie_sec = 0.0
					_wheelie_awarded = false
					wheelie_pitch_rad = lerpf(wheelie_pitch_rad, 0.0, 1.0 - exp(-10.0 * delta))

				if is_stoppie and fwd_speed_mps > 2.2:
					stoppie_sec += delta
					stoppie_pitch_rad = lerpf(stoppie_pitch_rad, deg_to_rad(-25.0), 1.0 - exp(-9.0 * delta))
					if not _stoppie_awarded and stoppie_sec >= 0.9:
						_stoppie_awarded = true
						_award_stunt("STOPPIE", 700)
				else:
					is_stoppie = false
					stoppie_sec = 0.0
					_stoppie_awarded = false
					stoppie_pitch_rad = lerpf(stoppie_pitch_rad, 0.0, 1.0 - exp(-11.0 * delta))

				whip_norm = lerpf(whip_norm, 0.0, 1.0 - exp(-12.0 * delta))
				air_spin_yaw_rad = lerpf(air_spin_yaw_rad, 0.0, 1.0 - exp(-12.0 * delta))
				_air_spin_rate_rad_s = 0.0
				air_flip_pitch_rad = lerpf(air_flip_pitch_rad, 0.0, 1.0 - exp(-12.0 * delta))
				_air_flip_rate_rad_s = 0.0
				active_air_stunt = ""
	else:
		front_grounded = false
		rear_grounded = false
		airtime_sec += delta
		wheelie_pitch_rad = lerpf(wheelie_pitch_rad, 0.0, 1.0 - exp(-8.0 * delta))
		stoppie_pitch_rad = lerpf(stoppie_pitch_rad, 0.0, 1.0 - exp(-8.0 * delta))
		wheelie_sec = 0.0
		stoppie_sec = 0.0
		var eff_g: float = GRAVITY_AIR_RISE if vert_vel > -2.5 else GRAVITY_AIR_FALL
		vert_vel -= eff_g * delta
		pos.y += vert_vel * delta
		# Tail whip responds strictly to dedicated whip_in (U / Num 7 / X), NEVER steer_in!
		var whip_tgt: float = 1.0 if whip_in else 0.0
		whip_norm = lerpf(whip_norm, whip_tgt, 1.0 - exp(-10.0 * delta))
		# Dedicated inertial stunt controls: J/L / Num 4/6 / R-Stick X for 360/720 spins; I/K / Num 8/5 / R-Stick Y for flips; O / Num 9 / Y for special!
		if airtime_sec > 0.10:
			var tgt_spin_rate: float = spin_in * deg_to_rad(350.0) * bike_air_ctrl
			var spin_resp: float = 9.0 if absf(spin_in) > 0.05 else 4.2
			_air_spin_rate_rad_s = lerpf(_air_spin_rate_rad_s, tgt_spin_rate, 1.0 - exp(-spin_resp * delta))
			if absf(_air_spin_rate_rad_s) > 0.01:
				var d_yaw: float = _air_spin_rate_rad_s * delta
				air_spin_yaw_rad = wrapf(air_spin_yaw_rad + d_yaw, -PI, PI)
				air_spin_accum_deg += absf(rad_to_deg(d_yaw))
			var flip_in: float = (1.0 if wheelie_in else 0.0) - (1.0 if stoppie_in else 0.0)
			if absf(flip_in) > 0.05:
				_last_flip_dir = signf(flip_in)
			var tgt_flip_rate: float = flip_in * deg_to_rad(360.0) * bike_air_ctrl
			var flip_resp: float = 9.5 if absf(flip_in) > 0.05 else 4.5
			_air_flip_rate_rad_s = lerpf(_air_flip_rate_rad_s, tgt_flip_rate, 1.0 - exp(-flip_resp * delta))
			if absf(_air_flip_rate_rad_s) > 0.01:
				var d_fl: float = _air_flip_rate_rad_s * delta
				air_flip_pitch_rad = wrapf(air_flip_pitch_rad + d_fl, -PI, PI)
				air_flip_accum_deg += absf(rad_to_deg(d_fl))
			# Gentle auto-align assist when nearing touchdown within ±34 deg of full 360/720 rotation
			if vert_vel < 0.0 and has_ground and (pos.y - ground_y) < 1.25:
				if absf(spin_in) < 0.05 and air_spin_accum_deg >= 285.0 and absf(air_spin_yaw_rad) <= deg_to_rad(34.0):
					air_spin_yaw_rad = lerpf(air_spin_yaw_rad, 0.0, 1.0 - exp(-10.0 * delta))
				if absf(flip_in) < 0.05 and air_flip_accum_deg >= 275.0 and absf(air_flip_pitch_rad) <= deg_to_rad(34.0):
					air_flip_pitch_rad = lerpf(air_flip_pitch_rad, 0.0, 1.0 - exp(-10.0 * delta))
			if special_just:
				_special_alt = not _special_alt
				active_air_stunt = "SUPERMAN" if _special_alt else "NO_HANDER"
		# Ballistic pitch angular momentum + gentle rider air control
		var air_pitch_tgt: float = clampf(atan2(vert_vel, maxf(fwd_speed_mps, 5.0)) * 0.90, -0.50, 0.48)
		pitch_vel = lerpf(pitch_vel, (air_pitch_tgt - pitch_rad) * 4.2, 1.0 - exp(-6.0 * delta))
		target_pitch = clampf(pitch_rad + pitch_vel * delta, -0.52, 0.52)

		if has_ground and vert_vel <= 0.0:
			var f_clear: float = (pos.y + sin(pitch_rad) * 0.64) - npf_y
			var r_clear: float = (pos.y - sin(pitch_rad) * 0.64) - npr_y
			var f_touch: bool = f_clear <= 0.0
			var r_touch: bool = r_clear <= 0.0
			if f_touch or r_touch or pos.y <= ground_y:
				var impact_v: float = absf(vert_vel)
				# Generous ±34 deg auto-level forgiveness so big tricks feel responsive & exhilarating!
				var bad_pitch: bool = absf(air_flip_pitch_rad) > deg_to_rad(72.0) and air_flip_accum_deg > 95.0 and air_flip_accum_deg < 275.0
				var bad_yaw: bool = absf(air_spin_yaw_rad) > deg_to_rad(82.0) and air_spin_accum_deg > 105.0 and air_spin_accum_deg < 265.0
				var bad_roll_land: bool = (absf(visual_roll_rad) > deg_to_rad(30.0) and impact_v > 7.8)
				if f_touch and not r_touch:
					front_comp_vel += impact_v * 0.92
					rear_comp_vel += impact_v * 0.38
				elif r_touch and not f_touch:
					rear_comp_vel += impact_v * 0.92
					front_comp_vel += impact_v * 0.38
				else:
					front_comp_vel += impact_v * 0.72
					rear_comp_vel += impact_v * 0.76
				pos.y = ground_y
				vert_vel = 0.0
				pitch_vel = 0.0
				is_airborne = false
				front_grounded = true
				rear_grounded = true
				if (bad_pitch or bad_yaw or bad_roll_land) and _crash_cooldown <= 0.0 and not _use_external_input:
					air_spin_yaw_rad = 0.0; air_spin_accum_deg = 0.0; _air_spin_rate_rad_s = 0.0
					air_flip_pitch_rad = 0.0; air_flip_accum_deg = 0.0; _air_flip_rate_rad_s = 0.0
					active_air_stunt = ""
					trick_combo = 0
					trigger_crash(fwd_speed_mps)
					return
				# Award clean mid-air stunts with Combo Multiplier, Stamina Refill & +1.8 m/s Landing Pump!
				var clean_snap_spin: bool = (air_spin_accum_deg >= 285.0 and absf(air_spin_yaw_rad) <= deg_to_rad(34.0))
				var clean_snap_flip: bool = (air_flip_accum_deg >= 275.0 and absf(air_flip_pitch_rad) <= deg_to_rad(34.0))
				var completed_stunt: bool = false
				if air_spin_accum_deg >= 600.0:
					_award_stunt("720° SPIN", 3200)
					completed_stunt = true
				elif air_spin_accum_deg >= 285.0:
					_award_stunt("360° SPIN", 1500)
					completed_stunt = true
				if air_flip_accum_deg >= 275.0:
					_award_stunt("BACKFLIP" if _last_flip_dir >= 0.0 else "FRONTFLIP", 2200)
					completed_stunt = true
				if active_air_stunt == "SUPERMAN":
					_award_stunt("SUPERMAN", 1800)
					completed_stunt = true
				elif active_air_stunt == "NO_HANDER":
					_award_stunt("NO-HANDER", 1600)
					completed_stunt = true
				elif absf(whip_norm) > 0.35 and airtime_sec > 0.16:
					_award_stunt("TAIL WHIP", 1200)
					completed_stunt = true
				if completed_stunt and (clean_snap_spin or clean_snap_flip or (air_spin_accum_deg < 90.0 and air_flip_accum_deg < 90.0)):
					fwd_speed_mps = minf(fwd_speed_mps + 1.8, 110.0) # Uncapped gravity landing pump!
				air_spin_yaw_rad = 0.0
				air_spin_accum_deg = 0.0
				_air_spin_rate_rad_s = 0.0
				air_flip_pitch_rad = 0.0
				air_flip_accum_deg = 0.0
				_air_flip_rate_rad_s = 0.0
				active_air_stunt = ""
				if _was_airborne and airtime_sec > 0.14 and impact_v > 1.8:
					emit_signal("landed", impact_v)
				_was_airborne = false
				airtime_sec = 0.0

	chassis_vert_accel = lerpf(chassis_vert_accel, clampf((vert_vel - _prev_vert_vel) / maxf(delta, 0.008), -22.0, 22.0), 1.0 - exp(-12.0 * delta))
	_prev_vert_vel = vert_vel

	# Progressive 2nd-order suspension ODE with asymmetric compression / rebound damping
	var sag_f: float = 0.015 if is_airborne else clampf(0.022 + (weight_transfer_f - 0.46) * 0.13 + b_front * 0.072 + hop_charge * 0.095, 0.005, 0.16)
	var sag_r: float = 0.015 if is_airborne else clampf(0.028 + ((1.0 - weight_transfer_f) - 0.54) * 0.12 + hop_charge * 0.10, 0.005, 0.16)
	var prog_f: float = 1.0 + 2.4 * pow(clampf(front_comp_m / MAX_TRAVEL, 0.0, 1.0), 2.0)
	var prog_r: float = 1.0 + 2.4 * pow(clampf(rear_comp_m / MAX_TRAVEL, 0.0, 1.0), 2.0)
	var c_f: float = 15.0 if front_comp_vel >= 0.0 else 20.0
	var c_r: float = 15.0 if rear_comp_vel >= 0.0 else 20.0
	var impact_snow_cushion: float = 0.88 if snow_i >= 0.35 else 1.0
	front_comp_vel += (95.0 * bike_susp_mul * prog_f * (sag_f - front_comp_m) - c_f * impact_snow_cushion * front_comp_vel) * delta
	rear_comp_vel += (90.0 * bike_susp_mul * prog_r * (sag_r - rear_comp_m) - c_r * impact_snow_cushion * rear_comp_vel) * delta
	front_comp_m = clampf(front_comp_m + front_comp_vel * delta, 0.0, MAX_TRAVEL)
	rear_comp_m = clampf(rear_comp_m + rear_comp_vel * delta, 0.0, MAX_TRAVEL)
	if front_comp_m <= 0.0005 or front_comp_m >= MAX_TRAVEL - 0.0005:
		front_comp_vel *= 0.2
	if rear_comp_m <= 0.0005 or rear_comp_m >= MAX_TRAVEL - 0.0005:
		rear_comp_vel *= 0.2

	# 7. Physical 2nd-order lean spring-damper (CORRECT SIGN: +roll_rad = LEAN LEFT on LEFT turn!)
	var lean_eq: float = 0.0
	if is_airborne:
		lean_eq = steer_in * deg_to_rad(6.0)
	elif fwd_speed_mps > 0.5:
		var dynamic_lean: float = atan2(lat_accel_mps2 * 1.15, 9.81) # + when turning LEFT -> +roll = LEAN LEFT!
		var steer_init_lean: float = steer_in * deg_to_rad(14.0) * clampf(fwd_speed_mps / 3.5, 0.0, 1.0)
		lean_eq = dynamic_lean + steer_init_lean
	var max_lean: float = deg_to_rad(38.0) * clampf(grip_auth, 0.78, 1.12)
	var frame_rock: float = sin(crank_rad) * deg_to_rad(5.2) * standing_sprint_weight
	lean_eq = clampf(lean_eq + frame_rock, -max_lean, max_lean)
	var roll_accel: float = 115.0 * (lean_eq - visual_roll_rad) - 18.0 * roll_vel
	roll_vel += roll_accel * delta
	visual_roll_rad = clampf(visual_roll_rad + roll_vel * delta, -max_lean * 1.05, max_lean * 1.05)
	lean_norm = clampf(visual_roll_rad / deg_to_rad(30.0), -1.0, 1.0)

	pitch_rad = lerpf(pitch_rad, target_pitch, 1.0 - exp(-12.0 * delta))

	# Clean transform update (keep yaw_rad clean so chase camera stays locked along trail during tail-whips/spins!)
	_bump_roll_imp = lerpf(_bump_roll_imp, 0.0, 1.0 - exp(-9.0 * delta))
	var whip_active_air: bool = is_airborne and absf(whip_norm) > 0.05
	var whip_yaw: float = (whip_norm * deg_to_rad(36.0)) if whip_active_air else 0.0
	var whip_roll: float = (whip_norm * deg_to_rad(30.0)) if whip_active_air else (whip_norm * deg_to_rad(18.0))
	var tot_yaw: float = yaw_rad + whip_yaw + drift_slip_rad + air_spin_yaw_rad
	var trick_pitch: float = wheelie_pitch_rad + stoppie_pitch_rad
	var tot_pitch: float = pitch_rad + trick_pitch + air_flip_pitch_rad
	# Exact geometric axle-pivot lift so the grounded wheel stays millimeter-flush on the road during wheelie/stoppie!
	var pivot_lift_y: float = (0.0 if is_airborne else ((WHEELBASE_M * 0.5) * sin(absf(trick_pitch)) + R_WHEEL * (1.0 - cos(absf(trick_pitch)))))
	var render_pos: Vector3 = pos + Vector3(0.0, pivot_lift_y, 0.0)
	var basis_new: Basis = Basis(Vector3.UP, tot_yaw) * Basis(Vector3.RIGHT, tot_pitch) * Basis(Vector3.BACK, visual_roll_rad + whip_roll + _bump_roll_imp)
	_sim_pos = pos
	_use_sim_pos = true
	global_transform = Transform3D(basis_new, render_pos)
	linear_velocity = flat_fwd * fwd_speed_mps + Vector3(0.0, vert_vel, 0.0)
	speed_mps = fwd_speed_mps
	var rear_lock: float = 1.0 if is_handbraking else clampf((b_rear - 0.55) / 0.45, 0.0, 1.0) * (1.0 - trac * 0.25)
	current_slip_norm = 1.0 if (is_handbraking and fwd_speed_mps > 2.5) else clampf(maxf(rear_lock * 0.9, absf(lean_norm) * (0.95 if b_rear > 0.35 else 0.40)) * clampf(fwd_speed_mps / 12.0, 0.0, 1.0), 0.0, 1.0)

	# 8. Spin wheels & coupled freewheel crankset!
	var w_omega: float = fwd_speed_mps / R_WHEEL
	front_wheel_rad += w_omega * delta
	var rear_spin_fac: float = 0.0 if is_handbraking else clampf(1.0 - rear_lock * 0.92, 0.08, 1.0)
	rear_wheel_rad += w_omega * rear_spin_fac * delta
	if is_pedaling:
		var crank_omega: float = (12.8 if is_sprinting else clampf(5.5 + fwd_speed_mps * 0.28, 5.5, 10.2)) * maxf(throttle, 1.0 if is_sprinting else 0.0)
		crank_rad += crank_omega * delta
	else:
		# Freewheel disengages! Glide smoothly toward nearest level horizontal pedal (0 or PI),
		# or drop outside pedal slightly during hard cornering!
		var mod_c: float = fposmod(crank_rad, TAU)
		var base_lvl: float = 0.0 if (mod_c < PI * 0.5 or mod_c >= PI * 1.5) else PI
		if absf(lean_norm) > 0.35:
			base_lvl += (0.28 if lean_norm > 0.0 else -0.28)
		var diff_c: float = wrapf(base_lvl - crank_rad, -PI, PI)
		crank_rad += diff_c * (1.0 - exp(-5.5 * delta))

	_prev_ground_y = ground_y
	_prev_pf_y = npf_y
	_prev_pr_y = npr_y
	_has_prev_ground = has_ground

func _recover_crashed_from_abyss() -> void:
	if map_loader == null:
		global_position.y = -35.0
		if linear_velocity.y < 0.0:
			linear_velocity.y = 0.0
		return
	var wp_idx: int = map_loader.find_nearest_waypoint_idx(global_position)
	var wp: Dictionary = map_loader.get_waypoint_pose(wp_idx)
	var wp_pos: Vector3 = wp["pos"] as Vector3
	var wp_fwd: Vector3 = wp["fwd"] as Vector3
	wp_fwd.y = 0.0
	if wp_fwd.length() < 0.01:
		wp_fwd = Vector3.FORWARD
	else:
		wp_fwd = wp_fwd.normalized()
	var safe_y: float = wp_pos.y + 1.0
	var space := get_world_3d().direct_space_state
	var ray_q := PhysicsRayQueryParameters3D.create(wp_pos + Vector3(0.0, 14.0, 0.0), wp_pos + Vector3(0.0, -28.0, 0.0), 1 | 2)
	ray_q.hit_from_inside = true
	ray_q.exclude = [get_rid()]
	var hit := space.intersect_ray(ray_q)
	if not hit.is_empty():
		safe_y = (hit["position"] as Vector3).y + 1.0
	var safe_yaw: float = atan2(-wp_fwd.x, -wp_fwd.z)
	global_transform = Transform3D(Basis(Vector3.UP, safe_yaw), Vector3(wp_pos.x, safe_y, wp_pos.z))
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	reset_physics_interpolation()
	emit_signal("out_of_bounds_recovered", "crashed_abyss")

func _recover_active_to_waypoint(reason: String) -> void:
	if map_loader == null:
		if _has_prev_ground:
			global_position.y = _prev_ground_y
		elif global_position.y < -28.0:
			global_position.y = -28.0
		fwd_speed_mps = minf(fwd_speed_mps, 6.0)
		vert_vel = 0.0
		is_airborne = false
		_was_airborne = false
		airtime_sec = 0.0
		_no_ground_time = 0.0
		_oob_check_tick = 0
		speed_mps = fwd_speed_mps
		reset_physics_interpolation()
		emit_signal("out_of_bounds_recovered", reason)
		return
	var wp_idx: int = map_loader.find_nearest_waypoint_idx(global_position)
	var wp: Dictionary = map_loader.get_waypoint_pose(wp_idx)
	var wp_pos: Vector3 = wp["pos"] as Vector3
	var wp_fwd_raw: Vector3 = wp["fwd"] as Vector3
	var wp_fwd_flat: Vector3 = Vector3(wp_fwd_raw.x, 0.0, wp_fwd_raw.z)
	if wp_fwd_flat.length() < 0.01:
		wp_fwd_flat = Vector3.FORWARD
	else:
		wp_fwd_flat = wp_fwd_flat.normalized()
	var safe_y: float = wp_pos.y
	var space := get_world_3d().direct_space_state
	var ray_q := PhysicsRayQueryParameters3D.create(wp_pos + Vector3(0.0, 14.0, 0.0), wp_pos + Vector3(0.0, -28.0, 0.0), 1 | 2)
	ray_q.hit_from_inside = true
	ray_q.exclude = [get_rid()]
	var hit := space.intersect_ray(ray_q)
	if not hit.is_empty():
		safe_y = (hit["position"] as Vector3).y
	var rec_pos: Vector3 = Vector3(wp_pos.x, safe_y, wp_pos.z)
	yaw_rad = atan2(-wp_fwd_flat.x, -wp_fwd_flat.z)
	pitch_rad = clampf(asin(clampf(wp_fwd_raw.normalized().y, -0.58, 0.58)), -0.45, 0.45) if wp_fwd_raw.length() > 0.01 else 0.0
	visual_roll_rad = 0.0
	roll_vel = 0.0
	yaw_rate_rad_s = 0.0
	pitch_vel = 0.0
	fwd_speed_mps = minf(fwd_speed_mps, 6.0)
	vert_vel = 0.0
	is_airborne = false
	_was_airborne = false
	airtime_sec = 0.0
	hop_charge = 0.0
	front_grounded = true
	rear_grounded = true
	_no_ground_time = 0.0
	_oob_check_tick = 0
	_prev_ground_y = safe_y
	_prev_pf_y = safe_y
	_prev_pr_y = safe_y
	_has_prev_ground = true
	water_submerge_depth = 0.0
	_water_splash_cd = 0.0
	steer_rad = 0.0
	lean_norm = 0.0
	whip_norm = 0.0
	is_manual = false
	is_handbraking = false
	drift_slip_rad = 0.0
	is_stoppie = false
	wheelie_pitch_rad = 0.0
	wheelie_sec = 0.0
	stoppie_pitch_rad = 0.0
	stoppie_sec = 0.0
	air_spin_yaw_rad = 0.0
	air_spin_accum_deg = 0.0
	_air_spin_rate_rad_s = 0.0
	air_flip_pitch_rad = 0.0
	air_flip_accum_deg = 0.0
	_air_flip_rate_rad_s = 0.0
	active_air_stunt = ""
	instability = 0.0
	current_slip_norm = 0.0
	_off_track_timer = 0.0
	_last_safe_wp_idx = wp_idx
	var basis_rec: Basis = Basis(Vector3.UP, yaw_rad) * Basis(Vector3.RIGHT, pitch_rad)
	global_transform = Transform3D(basis_rec, rec_pos)
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, global_transform)
	_sim_pos = rec_pos
	_use_sim_pos = true
	linear_velocity = wp_fwd_flat * fwd_speed_mps
	speed_mps = fwd_speed_mps
	reset_physics_interpolation()
	emit_signal("out_of_bounds_recovered", reason)

func _step_push_mode(delta: float) -> void:
	freeze = true
	var space := get_world_3d().direct_space_state
	var new_p: Vector3 = global_position.lerp(push_target_pos, 1.0 - exp(-10.0 * delta))
	var yaw: float = lerp_angle(yaw_rad, push_target_yaw, 1.0 - exp(-10.0 * delta))
	yaw_rad = yaw
	var flat_fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))

	_ray_f.from = new_p + flat_fwd * 0.64 + Vector3(0.0, 2.5, 0.0)
	_ray_f.to = new_p + flat_fwd * 0.64 + Vector3(0.0, -3.5, 0.0)
	var hf := space.intersect_ray(_ray_f)
	_ray_r.from = new_p - flat_fwd * 0.64 + Vector3(0.0, 2.5, 0.0)
	_ray_r.to = new_p - flat_fwd * 0.64 + Vector3(0.0, -3.5, 0.0)
	var hr := space.intersect_ray(_ray_r)
	if not hf.is_empty() and not hr.is_empty():
		var pf: Vector3 = hf["position"] as Vector3
		var pr: Vector3 = hr["position"] as Vector3
		new_p.y = (pf.y + pr.y) * 0.5
		var diff_push: Vector3 = pf - pr
		if diff_push.length_squared() > 0.0001:
			var s_fwd: Vector3 = diff_push.normalized()
			if absf(s_fwd.dot(Vector3.UP)) < 0.99:
				global_transform = Transform3D(Basis.looking_at(s_fwd, Vector3.UP), new_p)
			else:
				global_transform = Transform3D(Basis(Vector3.UP, yaw), new_p)
		else:
			global_transform = Transform3D(Basis(Vector3.UP, yaw), new_p)
		front_grounded = true
		rear_grounded = true
		front_comp_m = 0.015
		rear_comp_m = 0.015
	else:
		global_position = new_p
		rotation = Vector3(0.0, yaw, 0.0)

	var spd: float = clampf((push_target_pos - global_position).length() / maxf(delta, 0.016), 0.0, 4.0)
	front_wheel_rad += (spd / R_WHEEL) * delta
	rear_wheel_rad += (spd / R_WHEEL) * delta
	fwd_speed_mps = spd
	speed_mps = spd
