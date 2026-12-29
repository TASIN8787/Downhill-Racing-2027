class_name RacerCameraRig
extends Node3D

## Locked-Behind Racing Chase Camera Rig for Downhill Racing 2027.
## Collision-safe SpringArm3D (scans Layers 1+2+3 ONLY — never collides with bike/rider!).
## In CHASE mode, camera stays firmly anchored behind the bike/rider heading so A/D steer
## the bike cleanly in front of you instead of spinning the camera independently!

enum CamMode { CHASE, SIDE_ORTHO, COCKPIT_GRIP, CORNER_34, OFF_BIKE_FOLLOW, MENU_HERO, MENU_GARAGE_BIKE, MENU_GARAGE_RIDER }
const CAMERA_STYLE_NAMES: Array[String] = ["Pro Chase", "Close Chase", "Handlebar POV", "Cinematic Drift"]

var racer: RacerRigController
var cam_mode: CamMode = CamMode.CHASE
var camera_style: int = 0 # 0=Pro Chase (Default!), 1=Close Chase, 2=Handlebar POV, 3=Cinematic Drift
var camera: Camera3D
var spring_arm: SpringArm3D
var locked_override: bool = false
var photo_mode_active: bool = false
var base_chase_fov: float = 64.0
var camera_height_offset: float = 0.45 # Player-adjustable chase camera height slider (-0.30m .. +0.85m)
var _menu_orbit_yaw: float = 0.0
var _menu_dragging: bool = false
var _exclusions_added: bool = false
var _chase_yaw: float = 0.0
var _chase_roll: float = 0.0
var _drift_swing_yaw: float = 0.0
var _surge_dist: float = 0.0
var _speed_lag_dist: float = 0.0
var _lat_lag: float = 0.0
var _shake_trauma: float = 0.0
var _shake_time: float = 0.0
var _photo_yaw: float = 0.0
var _photo_pitch: float = -0.22
var _photo_dist: float = 3.8
var _photo_dragging: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	spring_arm = SpringArm3D.new()
	spring_arm.name = "CameraSpringArm"
	spring_arm.collision_mask = 1 | 2 | 4 # Road + Terrain + Obstacles only
	spring_arm.spring_length = 4.2
	spring_arm.margin = 0.25
	add_child(spring_arm)

	camera = Camera3D.new()
	camera.name = "MainCamera"
	camera.near = 0.10
	camera.far = 10000.0
	camera.fov = 64.0
	camera.current = true
	camera.transform = Transform3D.IDENTITY
	spring_arm.add_child(camera)

func _ensure_exclusions() -> void:
	if _exclusions_added or racer == null:
		return
	if is_instance_valid(racer.bike_physics) and is_instance_valid(racer.foot_body):
		spring_arm.add_excluded_object(racer.bike_physics.get_rid())
		spring_arm.add_excluded_object(racer.foot_body.get_rid())
		_exclusions_added = true

func trigger_camera_shake(trauma: float) -> void:
	_shake_trauma = clampf(_shake_trauma + trauma, 0.0, 1.0)

func cycle_mode() -> void:
	if cam_mode == CamMode.CHASE:
		camera_style = (camera_style + 1) % CAMERA_STYLE_NAMES.size()
	else:
		cam_mode = CamMode.CHASE
		camera_style = 0

func get_active_camera_label() -> String:
	if cam_mode == CamMode.CHASE:
		if racer != null and racer.mode in [RacerRigController.Mode.MODE_ON_FOOT, RacerRigController.Mode.MODE_PUSHING_BIKE]:
			return "On-Foot Close" if (camera_style % 2 == 1) else "On-Foot Follow"
		return CAMERA_STYLE_NAMES[posmod(camera_style, CAMERA_STYLE_NAMES.size())]
	return CamMode.keys()[cam_mode]

func snap_to_mode(m: CamMode) -> void:
	cam_mode = m
	_chase_roll = 0.0
	_speed_lag_dist = 0.0
	_lat_lag = 0.0
	if m == CamMode.MENU_GARAGE_BIKE:
		_menu_orbit_yaw = deg_to_rad(56.0)
	elif m == CamMode.MENU_GARAGE_RIDER:
		_menu_orbit_yaw = deg_to_rad(28.0)
	elif m == CamMode.MENU_HERO:
		_menu_orbit_yaw = deg_to_rad(38.0)
	if racer != null:
		if racer.mode in [RacerRigController.Mode.MODE_ON_FOOT, RacerRigController.Mode.MODE_PUSHING_BIKE]:
			_chase_yaw = racer.foot_body.rotation.y
		else:
			_chase_yaw = racer.bike_physics.yaw_rad
	_update_cam(1.0)
	reset_physics_interpolation()
	if spring_arm != null:
		spring_arm.reset_physics_interpolation()
	if camera != null:
		camera.reset_physics_interpolation()

func set_photo_mode(active: bool) -> void:
	photo_mode_active = active
	_photo_dragging = false
	if active and racer != null:
		_photo_yaw = racer.bike_physics.yaw_rad + 0.65
		_photo_pitch = -0.20
		_photo_dist = 4.2
		_apply_photo_cam()

func _unhandled_input(event: InputEvent) -> void:
	if cam_mode in [CamMode.MENU_GARAGE_BIKE, CamMode.MENU_GARAGE_RIDER]:
		if event is InputEventMouseButton:
			var mb_m := event as InputEventMouseButton
			if mb_m.button_index == MOUSE_BUTTON_LEFT:
				_menu_dragging = mb_m.pressed
		elif event is InputEventMouseMotion and _menu_dragging:
			_menu_orbit_yaw -= (event as InputEventMouseMotion).relative.x * 0.010
		return
	if not photo_mode_active:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
			_photo_dragging = mb.pressed
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_photo_dist = maxf(1.8, _photo_dist - 0.35)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_photo_dist = minf(10.5, _photo_dist + 0.35)
	elif event is InputEventMouseMotion and _photo_dragging:
		var mm := event as InputEventMouseMotion
		_photo_yaw -= mm.relative.x * 0.008
		_photo_pitch = clampf(_photo_pitch - mm.relative.y * 0.006, -0.95, 0.25)

func _apply_photo_cam() -> void:
	if racer == null:
		return
	var focus_p: Vector3 = racer.get_focus_node().global_position + Vector3(0.0, 1.05, 0.0)
	var b := Basis(Vector3.UP, _photo_yaw) * Basis(Vector3.RIGHT, _photo_pitch)
	spring_arm.spring_length = 0.0
	spring_arm.global_position = focus_p + b.z * _photo_dist
	spring_arm.look_at(focus_p, Vector3.UP)
	camera.transform = Transform3D.IDENTITY
	camera.fov = 50.0

func _process(delta: float) -> void:
	if cam_mode in [CamMode.MENU_GARAGE_BIKE, CamMode.MENU_GARAGE_RIDER] and not _menu_dragging and not photo_mode_active:
		_menu_orbit_yaw += delta * 0.16
	if not photo_mode_active:
		return
	var turn_spd := 1.6
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		_photo_yaw += turn_spd * delta
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		_photo_yaw -= turn_spd * delta
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		_photo_dist = maxf(1.8, _photo_dist - 3.5 * delta)
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		_photo_dist = minf(10.5, _photo_dist + 3.5 * delta)
	_apply_photo_cam()

func _physics_process(delta: float) -> void:
	if racer == null or locked_override or photo_mode_active:
		return
	_shake_time += delta * 28.0
	_shake_trauma = maxf(0.0, _shake_trauma - delta * 2.2)
	var blend: float = 1.0 - exp(-10.0 * delta)
	_update_cam(blend)

func _update_cam(blend: float) -> void:
	_ensure_exclusions()
	var focus: Node3D = racer.get_focus_node()
	var bike: DownhillBikePhysics = racer.bike_physics
	var tgt_pos: Vector3 = focus.global_position
	var b_fwd: Vector3 = Vector3(-sin(bike.yaw_rad), 0.0, -cos(bike.yaw_rad))
	var b_rgt: Vector3 = Vector3(cos(bike.yaw_rad), 0.0, -sin(bike.yaw_rad))

	camera.transform = Transform3D.IDENTITY

	var effective_mode: CamMode = cam_mode
	if cam_mode == CamMode.CHASE and racer.mode in [RacerRigController.Mode.MODE_ON_FOOT, RacerRigController.Mode.MODE_PUSHING_BIKE]:
		effective_mode = CamMode.OFF_BIKE_FOLLOW

	match effective_mode:
		CamMode.CHASE:
			# Pro Action Racing Camera: tight hero framing, boost FOV surge,
			# braking forward surge, drift swing-out yaw lag, Dutch roll & impact shake!
			var spd_fac: float = clampf(bike.speed_mps / 26.0, 0.0, 1.0)
			if camera_style == 2: # BUMPER / HANDLEBAR POV
				var gl_b: Vector3 = racer.bike_driver.get_socket_world_pos(racer.bike_driver.grip_socket_l)
				var gr_b: Vector3 = racer.bike_driver.get_socket_world_pos(racer.bike_driver.grip_socket_r)
				var bar_mid: Vector3 = (gl_b + gr_b) * 0.5
				spring_arm.spring_length = 0.0
				spring_arm.global_position = bar_mid + Vector3(0.0, 0.34, 0.0) - b_fwd * 0.14
				spring_arm.global_transform.basis = Basis(Vector3.UP, bike.yaw_rad) * Basis(Vector3.RIGHT, clampf(bike.pitch_rad * 0.55 - deg_to_rad(5.0), -0.45, 0.35)) * Basis(Vector3.BACK, bike.visual_roll_rad * 0.30)
				camera.fov = lerpf(camera.fov, base_chase_fov + 12.0 + spd_fac * 8.0, blend)
			else:
				var tgt_yaw: float = bike.yaw_rad
				var drift_max: float = deg_to_rad(15.0) if camera_style == 3 else deg_to_rad(9.5)
				var want_swing: float = clampf(bike.drift_slip_rad * 0.65 - bike.visual_roll_rad * 0.16, -drift_max, drift_max)
				_drift_swing_yaw = lerpf(_drift_swing_yaw, want_swing, clampf(blend * 0.65, 0.0, 1.0))
				_chase_yaw = lerp_angle(_chase_yaw, tgt_yaw, clampf(blend * 0.90, 0.0, 1.0))

				var roll_gain: float = 0.06 if camera_style == 3 else 0.04
				var tgt_roll: float = clampf(bike.visual_roll_rad * roll_gain, deg_to_rad(-1.6), deg_to_rad(1.6))
				_chase_roll = lerpf(_chase_roll, tgt_roll, clampf(blend * 0.72, 0.0, 1.0))

				# Elastic acceleration pull-back, speed lag & heavy-braking forward surge!
				var surge_tgt: float = clampf(bike.long_accel_mps2 * 0.014, -0.16, 0.16) + (0.10 if bike.is_sprinting else 0.0)
				_surge_dist = lerpf(_surge_dist, surge_tgt, clampf(blend * 0.55, 0.0, 1.0))
				var speed_lag_tgt: float = clampf(spd_fac * 0.20 + maxf(0.0, bike.long_accel_mps2) * 0.012 + (0.06 if bike.is_sprinting else 0.0), 0.0, 0.30)
				_speed_lag_dist = lerpf(_speed_lag_dist, speed_lag_tgt, clampf(blend * 0.45, 0.0, 1.0))
				var lat_lag_tgt: float = clampf(-bike.lat_accel_mps2 * 0.008, -0.10, 0.10)
				_lat_lag = lerpf(_lat_lag, lat_lag_tgt, clampf(blend * 0.50, 0.0, 1.0))

				var d_min: float = 2.52 if camera_style == 1 else (3.15 if camera_style == 3 else 2.85)
				var d_max: float = 2.85 if camera_style == 1 else (3.55 if camera_style == 3 else 3.22)
				var h_base: float = 0.88 if camera_style == 1 else (1.04 if camera_style == 3 else 0.94)
				var h_off: float = clampf(h_base + camera_height_offset, 0.55, 2.05)
				var base_pitch_deg: float = -13.0 if camera_style == 1 else (-12.0 if camera_style == 3 else -12.5)
				var pitch_deg: float = (base_pitch_deg + 0.7 * spd_fac) - camera_height_offset * 7.5
				var dist_cap: float = 3.05 if camera_style == 1 else (3.78 if camera_style == 3 else 3.45)
				var dist: float = clampf(lerpf(d_min, d_max, spd_fac) + _surge_dist + _speed_lag_dist, 2.35, dist_cap)

				var sprint_fov: float = 4.5 if bike.is_sprinting else 0.0
				var tgt_fov: float = lerpf(base_chase_fov, base_chase_fov + 8.5, spd_fac) + sprint_fov

				# Multi-frequency vertical landing thud + roll/horizontal combat & rough-trail chatter
				var trauma_sq: float = _shake_trauma * _shake_trauma
				var rough_chatter: float = (spd_fac * spd_fac * 0.010 + bike.roughness_energy * 0.012 * spd_fac) if not bike.is_airborne else 0.0
				var thud_y: float = (sin(_shake_time * 1.15) * 0.65 + sin(_shake_time * 2.83) * 0.35) * trauma_sq * 0.16
				var lat_x: float = (sin(_shake_time * 1.73) * 0.60 + cos(_shake_time * 3.11) * 0.40) * (trauma_sq * 0.12 + rough_chatter)
				var shake_roll: float = sin(_shake_time * 2.17) * trauma_sq * deg_to_rad(1.6)
				var shake_v: Vector3 = b_rgt * (lat_x + _lat_lag) + Vector3(0.0, thud_y + sin(_shake_time * 2.31) * rough_chatter * 0.55, 0.0)

				var pivot_pos: Vector3 = tgt_pos + Vector3(0.0, h_off, 0.0) - b_fwd * 0.15 + shake_v
				var cur_y: float = spring_arm.global_position.y
				var next_y: float = pivot_pos.y if absf(cur_y - pivot_pos.y) > 2.5 else lerpf(cur_y, pivot_pos.y, clampf(blend * 2.4, 0.0, 1.0))
				spring_arm.global_position = Vector3(pivot_pos.x, next_y, pivot_pos.z)
				spring_arm.global_transform.basis = Basis(Vector3.UP, _chase_yaw + _drift_swing_yaw) * Basis(Vector3.RIGHT, deg_to_rad(pitch_deg)) * Basis(Vector3.BACK, _chase_roll + shake_roll)
				spring_arm.spring_length = dist
				camera.fov = lerpf(camera.fov, tgt_fov, blend)
		CamMode.SIDE_ORTHO:
			spring_arm.spring_length = 0.0
			var cam_pos: Vector3 = bike.global_position + b_rgt * 3.15 + Vector3(0.0, 0.92, 0.0)
			spring_arm.global_position = spring_arm.global_position.lerp(cam_pos, blend)
			spring_arm.look_at(bike.global_position + Vector3(0.0, 0.88, 0.0), Vector3.UP)
			camera.fov = lerpf(camera.fov, 40.0, blend)
		CamMode.COCKPIT_GRIP:
			spring_arm.spring_length = 0.0
			var gl: Vector3 = racer.bike_driver.get_socket_world_pos(racer.bike_driver.grip_socket_l)
			var gr: Vector3 = racer.bike_driver.get_socket_world_pos(racer.bike_driver.grip_socket_r)
			var mid: Vector3 = (gl + gr) * 0.5
			var cam_pos: Vector3 = mid + b_fwd * 0.90 + b_rgt * 0.56 + Vector3(0.0, 0.24, 0.0)
			spring_arm.global_position = spring_arm.global_position.lerp(cam_pos, blend)
			spring_arm.look_at(mid + Vector3(0.0, 0.02, 0.0), Vector3.UP)
			camera.fov = lerpf(camera.fov, 46.0, blend)
		CamMode.CORNER_34:
			spring_arm.spring_length = 0.0
			var cam_pos: Vector3 = bike.global_position + b_fwd * 3.35 + b_rgt * 2.15 + Vector3(0.0, 1.25, 0.0)
			spring_arm.global_position = spring_arm.global_position.lerp(cam_pos, blend)
			spring_arm.look_at(bike.global_position + Vector3(0.0, 0.92, 0.0), Vector3.UP)
			camera.fov = lerpf(camera.fov, 48.0, blend)
		CamMode.OFF_BIKE_FOLLOW:
			var tgt_y: float = racer.foot_body.rotation.y
			_chase_yaw = lerp_angle(_chase_yaw, tgt_y, clampf(blend * 0.65, 0.0, 1.0))
			var close_foot: bool = (camera_style % 2 == 1)
			var pivot_p: Vector3 = focus.global_position + Vector3(0.0, (1.42 if close_foot else 1.52) + camera_height_offset * 0.6, 0.0)
			spring_arm.global_position = spring_arm.global_position.lerp(pivot_p, clampf(blend * 1.4, 0.0, 1.0))
			spring_arm.global_transform.basis = Basis(Vector3.UP, _chase_yaw) * Basis(Vector3.RIGHT, deg_to_rad(-8.0 if close_foot else -10.5))
			spring_arm.spring_length = 2.65 if close_foot else 3.75
			camera.fov = lerpf(camera.fov, 54.0 if close_foot else 58.0, blend)
		CamMode.MENU_HERO:
			# Reference Photo 1: Safe elevated wide 3/4 view framing rider+bike center-right with mountains behind!
			spring_arm.spring_length = 0.0
			var h_fwd: Vector3 = b_fwd
			var h_rgt: Vector3 = b_rgt
			var cam_h: Vector3 = bike.global_position + h_fwd * 3.05 + h_rgt * 2.25 + Vector3(0.0, 1.85, 0.0)
			if bike.get_world_3d() != null:
				var rq := PhysicsRayQueryParameters3D.create(cam_h + Vector3(0.0, 20.0, 0.0), cam_h + Vector3(0.0, -18.0, 0.0), 1 | 2)
				rq.hit_from_inside = true
				var rh := bike.get_world_3d().direct_space_state.intersect_ray(rq)
				if not rh.is_empty():
					cam_h.y = maxf(cam_h.y, (rh["position"] as Vector3).y + 1.35)
			var look_h: Vector3 = bike.global_position - h_rgt * 0.55 + Vector3(0.0, 1.05, 0.0)
			spring_arm.global_position = cam_h
			spring_arm.look_at(look_h, Vector3.UP)
			camera.fov = 52.0
		CamMode.MENU_GARAGE_BIKE:
			# Reference Photo 2: Sleek orbiting 3/4 side-front bike showcase pushed cleanly right of spec card!
			spring_arm.spring_length = 0.0
			var orb_b := Basis(Vector3.UP, bike.yaw_rad + _menu_orbit_yaw)
			var off_b: Vector3 = orb_b * Vector3(0.0, 1.05, -3.55)
			var cam_gb: Vector3 = bike.global_position + off_b
			if bike.get_world_3d() != null:
				var rq_b := PhysicsRayQueryParameters3D.create(cam_gb + Vector3(0.0, 12.0, 0.0), cam_gb + Vector3(0.0, -12.0, 0.0), 1 | 2)
				rq_b.hit_from_inside = true
				var rh_b := bike.get_world_3d().direct_space_state.intersect_ray(rq_b)
				if not rh_b.is_empty():
					cam_gb.y = maxf(cam_gb.y, (rh_b["position"] as Vector3).y + 0.65)
			var look_gb: Vector3 = bike.global_position - b_rgt * 0.90 + Vector3(0.0, 0.72, 0.0)
			spring_arm.global_position = spring_arm.global_position.lerp(cam_gb, blend)
			spring_arm.look_at(look_gb, Vector3.UP)
			camera.fov = lerpf(camera.fov, 44.0, blend)
		CamMode.MENU_GARAGE_RIDER:
			# Portrait 3/4 view showing helmet, goggles, jersey fabric, gloves & bike stance
			spring_arm.spring_length = 0.0
			var orb_r := Basis(Vector3.UP, bike.yaw_rad + _menu_orbit_yaw)
			var off_r: Vector3 = orb_r * Vector3(0.0, 1.48, -2.55)
			var cam_gr: Vector3 = bike.global_position + off_r
			var look_gr: Vector3 = bike.global_position - b_rgt * 0.35 + Vector3(0.0, 1.18, 0.0)
			spring_arm.global_position = spring_arm.global_position.lerp(cam_gr, blend)
			spring_arm.look_at(look_gr, Vector3.UP)
			camera.fov = lerpf(camera.fov, 42.0, blend)
