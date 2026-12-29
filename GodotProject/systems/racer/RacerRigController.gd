class_name RacerRigController
extends Node3D

## Unified Character + Bike Interaction Coordinator for Downhill Racing 2027.
## Manages seamless transitions between ALL vehicle & non-vehicle modes:
##   MODE_ON_BIKE <-> MODE_MOUNTING / MODE_DISMOUNTING <-> MODE_ON_FOOT <-> MODE_PUSHING_BIKE <-> MODE_CRASHED_RAGDOLL
## Shares exact VisualPivot (rot.y = PI) so Bike + Rider operate in identical local space (+X Left, +Y Up, +Z Fwd)
## while physics bodies travel along standard Godot -Z forward!

signal combat_strike(side: float, kind: String, world_pos: Vector3)
signal combat_strike_window(side: float, kind: String, world_pos: Vector3)
signal mount_feedback(msg: String)

enum Mode {
	MODE_ON_BIKE,
	MODE_MOUNTING,
	MODE_DISMOUNTING,
	MODE_ON_FOOT,
	MODE_PUSHING_BIKE,
	MODE_CRASHED_RAGDOLL,
}

@export var is_player_controlled: bool = true

var allow_bailout_shortcut: bool = false
var menu_input_locked: bool = false
var mode: Mode = Mode.MODE_ON_BIKE
var pair_index: int = 0
var char_index: int = 0
var bike_index: int = 0
var world_loading: bool = false
var weather_system: WeatherSystem
var map_loader: MapLoader
var _has_wp_hint: bool = false

var bike_physics: DownhillBikePhysics
var bike_pivot: Node3D
var bike_driver: BikeRigDriver

var foot_body: OffBikeCharacterController
var rider_pivot: Node3D
var rider_anim: RiderAnimationController

var crash_ctrl: CrashPhysicsController
var wheel_vfx: WheelSurfaceVFX

var _transition_t: float = 0.0
var _combat_cd: float = 0.0
var _active_combat_window: float = 0.0
var _active_combat_side: float = 1.0
var _active_combat_kind: String = ""
var _active_combat_landed: bool = false
var _force_state_override: int = -1 # >= 0 locks a specific AnimState for QA/verification shots
var _last_wp_idx: int = 0
var _ui_sprint_foot: bool = false
var _rest_fa_y: float = 0.3594
var _rest_ra_y: float = 0.3594
var _rest_wheelbase: float = 1.28
var _ray_foot: PhysicsRayQueryParameters3D
var _pose_telemetry: Dictionary = {}

func _ready() -> void:
	bike_physics = DownhillBikePhysics.new()
	bike_physics.name = "BikePhysics"
	bike_physics.weather_system = weather_system
	bike_physics.controls_enabled = is_player_controlled
	add_child(bike_physics)
	bike_physics.crashed.connect(_on_bike_crashed)
	bike_physics.landed.connect(_on_bike_landed)

	bike_pivot = Node3D.new()
	bike_pivot.name = "BikeVisualPivot"
	bike_pivot.rotation.y = PI # glTF +Z fwd -> Godot -Z fwd
	bike_physics.add_child(bike_pivot)

	bike_driver = BikeRigDriver.new()
	bike_driver.name = "BikeRigDriver"
	bike_pivot.add_child(bike_driver)

	foot_body = OffBikeCharacterController.new()
	foot_body.name = "OffBikeCharacter"
	foot_body.is_player_controlled = is_player_controlled
	add_child(foot_body)
	foot_body.visible = false
	foot_body.set_active_collider(false)

	rider_pivot = Node3D.new()
	rider_pivot.name = "RiderVisualPivot"
	rider_pivot.rotation.y = PI
	bike_physics.add_child(rider_pivot)

	rider_anim = RiderAnimationController.new()
	rider_anim.name = "RiderAnimationController"
	rider_pivot.add_child(rider_anim)

	crash_ctrl = CrashPhysicsController.new()
	crash_ctrl.name = "CrashPhysicsController"
	add_child(crash_ctrl)

	wheel_vfx = WheelSurfaceVFX.new()
	wheel_vfx.name = "WheelSurfaceVFX"
	add_child(wheel_vfx)

	_ray_foot = PhysicsRayQueryParameters3D.new()
	_ray_foot.collision_mask = 1 | 2
	_ray_foot.hit_from_inside = true

	_sync_environment_refs()
	load_pair(pair_index)

func _sync_environment_refs() -> void:
	_has_wp_hint = (map_loader != null and map_loader.has_method("find_nearest_waypoint_idx_hint"))
	if bike_physics != null:
		bike_physics.weather_system = weather_system
		bike_physics.map_loader = map_loader
	if foot_body != null:
		foot_body.map_loader = map_loader

func set_environment_refs(w: WeatherSystem, m: MapLoader) -> void:
	weather_system = w
	map_loader = m
	_sync_environment_refs()

func set_ui_sprint_active(active: bool) -> void:
	_ui_sprint_foot = active
	if bike_physics != null:
		bike_physics.ui_sprint_active = active

func set_menu_input_locked(locked: bool) -> void:
	menu_input_locked = locked
	if locked:
		_active_combat_window = 0.0
		if bike_physics != null:
			bike_physics.controls_enabled = false
			bike_physics.hop_charge = 0.0
			bike_physics.last_input = {}
		if foot_body != null:
			foot_body.active_control = false
			foot_body._jump_buf_t = 0.0
			foot_body.velocity = Vector3.ZERO
			foot_body.horizontal_speed = 0.0

func set_world_loading(loading: bool) -> void:
	world_loading = loading
	if loading:
		if crash_ctrl != null:
			crash_ctrl.stop_ragdoll()
		if mode == Mode.MODE_MOUNTING or mode == Mode.MODE_DISMOUNTING:
			mode = Mode.MODE_ON_BIKE
			_transition_t = 0.0
		_force_state_override = -1
	if bike_physics != null:
		bike_physics.set_world_loading(loading)
	if foot_body != null:
		foot_body.set_world_loading(loading)

func load_pair(idx: int) -> void:
	load_custom_pair(idx, idx)

func load_custom_pair(c_idx: int, b_idx: int) -> void:
	var was_crashed: bool = (mode == Mode.MODE_CRASHED_RAGDOLL)
	crash_ctrl.stop_ragdoll()
	char_index = posmod(c_idx, RiderAnimationController.CHAR_SLUGS.size())
	bike_index = posmod(b_idx, BikeRigDriver.BIKE_SLUGS.size())
	pair_index = char_index
	if bike_physics != null and bike_physics.has_method("apply_bike_profile"):
		bike_physics.apply_bike_profile(bike_index)
	bike_driver.load_bike(BikeRigDriver.BIKE_SLUGS[bike_index])
	var socks: Dictionary = bike_driver.manifest.get("stage3_rider_sockets_blender", {})
	var fa_arr: Array = socks.get("front_axle", [0.0, -0.64, 0.3594])
	var ra_arr: Array = socks.get("rear_axle", [0.0, 0.64, 0.3594])
	_rest_fa_y = float(fa_arr[2]) if fa_arr.size() >= 3 else 0.3594
	_rest_ra_y = float(ra_arr[2]) if ra_arr.size() >= 3 else 0.3594
	_rest_wheelbase = maxf(0.95, absf(float(fa_arr[1]) - float(ra_arr[1]))) if (fa_arr.size() >= 2 and ra_arr.size() >= 2) else 1.28
	rider_anim.transform = Transform3D.IDENTITY
	rider_anim.load_character(RiderAnimationController.CHAR_SLUGS[char_index])
	wheel_vfx.bind_bike(bike_driver)
	if was_crashed:
		recover_from_crash()

func _raycast_ground_y(world_pos: Vector3) -> float:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(world_pos + Vector3(0.0, 12.0, 0.0), world_pos + Vector3(0.0, -24.0, 0.0), 1 | 2)
	q.hit_from_inside = true
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		return (hit["position"] as Vector3).y
	return world_pos.y

func respawn_on_bike(xform: Transform3D) -> void:
	crash_ctrl.stop_ragdoll()
	_force_state_override = -1
	mode = Mode.MODE_ON_BIKE
	bike_pivot.position = Vector3.ZERO
	bike_pivot.rotation = Vector3(0.0, PI, 0.0)
	rider_anim.transform = Transform3D.IDENTITY
	bike_physics.reset_at(xform)
	_reparent_rider_to(bike_pivot, Transform3D.IDENTITY)
	foot_body.active_control = false
	foot_body.visible = false
	foot_body.horizontal_speed = 0.0
	foot_body.set_active_collider(false)
	bike_physics.controls_enabled = is_player_controlled
	rider_anim.set_state(RiderAnimationController.AnimState.ATTACK_COAST)
	bike_physics.reset_physics_interpolation()
	bike_pivot.reset_physics_interpolation()
	rider_pivot.reset_physics_interpolation()
	_last_wp_idx = 0

func set_state_override(st: int) -> void:
	_force_state_override = st
	if st >= 0:
		rider_anim.set_state(st as RiderAnimationController.AnimState)

func _reparent_rider_to(new_parent: Node3D, local_xf: Transform3D) -> void:
	if rider_pivot.get_parent() != new_parent:
		if rider_pivot.get_parent() != null:
			rider_pivot.get_parent().remove_child(rider_pivot)
		new_parent.add_child(rider_pivot)
	rider_pivot.transform = local_xf
	rider_pivot.reset_physics_interpolation()

func enter_on_foot_mode(push_mode: bool = false) -> void:
	crash_ctrl.stop_ragdoll()
	_force_state_override = -1
	var side_dist: float = -0.42 if push_mode else -0.95
	var back_dist: float = 0.26 if push_mode else 0.0
	var side_pos: Vector3 = bike_physics.global_position + bike_physics.global_transform.basis.x * side_dist + bike_physics.global_transform.basis.z * back_dist
	side_pos.y = _raycast_ground_y(side_pos) + 0.01
	foot_body.global_position = side_pos
	foot_body.rotation = Vector3(0.0, bike_physics.rotation.y, 0.0)
	foot_body.velocity = Vector3.ZERO
	foot_body.horizontal_speed = 0.0
	foot_body.visible = true
	foot_body.set_active_collider(true)
	foot_body.active_control = is_player_controlled
	foot_body.reset_physics_interpolation()
	rider_anim.transform = Transform3D.IDENTITY
	_reparent_rider_to(foot_body, Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO))
	bike_physics.controls_enabled = false
	bike_physics.push_mode = push_mode
	if not push_mode:
		bike_physics.linear_velocity *= 0.2
		bike_physics.angular_velocity = Vector3.ZERO
	else:
		bike_physics.steer_rad = 0.0
		bike_pivot.rotation.z = 0.0
	mode = Mode.MODE_PUSHING_BIKE if push_mode else Mode.MODE_ON_FOOT
	rider_anim.set_state(RiderAnimationController.AnimState.OFF_PUSH_BIKE if push_mode else RiderAnimationController.AnimState.OFF_IDLE)

func trigger_crash_bailout(eject_bonus: float = 4.2) -> void:
	if mode == Mode.MODE_CRASHED_RAGDOLL:
		return
	_force_state_override = -1
	mode = Mode.MODE_CRASHED_RAGDOLL
	var inherit_v: Vector3 = bike_physics.linear_velocity
	var eject: Vector3 = -bike_physics.global_transform.basis.z * eject_bonus + Vector3.UP * 2.4
	var rider_xf: Transform3D = rider_pivot.global_transform
	foot_body.active_control = false
	foot_body.visible = false
	foot_body.set_active_collider(false)
	bike_physics.freeze = false
	bike_physics.controls_enabled = false
	bike_physics.trigger_crash(eject_bonus)
	rider_anim.transform = Transform3D.IDENTITY
	_reparent_rider_to(self, global_transform.affine_inverse() * rider_xf)
	rider_anim.set_state(RiderAnimationController.AnimState.CRASH_RAGDOLL)
	crash_ctrl.start_ragdoll(rider_pivot, rider_anim.skeleton, rider_xf, inherit_v, eject)

func recover_from_crash() -> void:
	var p: Vector3 = crash_ctrl.get_pelvis_world_pos()
	# Snapshot live ragdoll skeleton pose BEFORE stopping ragdoll so OFF_GET_UP unrolls seamlessly!
	rider_anim.start_blend_from_current(0.34)
	crash_ctrl.stop_ragdoll()
	p.y = _raycast_ground_y(p) + 0.01
	foot_body.global_position = p
	foot_body.rotation = Vector3(0.0, bike_physics.rotation.y, 0.0)
	foot_body.velocity = Vector3.ZERO
	foot_body.horizontal_speed = 0.0
	foot_body.visible = true
	foot_body.set_active_collider(true)
	foot_body.active_control = is_player_controlled
	foot_body.reset_physics_interpolation()
	rider_anim.transform = Transform3D.IDENTITY
	_reparent_rider_to(foot_body, Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO))
	mode = Mode.MODE_ON_FOOT
	rider_anim.set_state(RiderAnimationController.AnimState.OFF_GET_UP)

func _on_bike_crashed(_spd: float, _pos: Vector3) -> void:
	if mode == Mode.MODE_ON_BIKE:
		trigger_crash_bailout(3.0)

func _on_bike_landed(impact_v: float) -> void:
	if mode == Mode.MODE_ON_BIKE:
		rider_anim.trigger_landing_impact(impact_v)

func trigger_hit_react(side: float) -> void:
	if rider_anim != null:
		rider_anim.trigger_hit_react(side)

func trigger_combat(kind: String) -> bool:
	if mode != Mode.MODE_ON_BIKE or _combat_cd > 0.0 or bike_physics == null:
		return false
	if bike_physics.stamina < 6.0:
		return false
	_combat_cd = 0.55
	bike_physics.stamina = maxf(0.0, bike_physics.stamina - 8.0)
	rider_anim.trigger_combat_attack(kind)
	var side: float = -1.0 if kind.ends_with("_l") else 1.0 # -1 = left (-X in Godot -Z fwd), +1 = right
	_active_combat_window = 0.24
	_active_combat_side = side
	_active_combat_kind = kind
	_active_combat_landed = false
	emit_signal("combat_strike", side, kind, bike_physics.global_position)
	return true

func mark_combat_window_hit() -> void:
	_active_combat_landed = true
	_active_combat_window = 0.0

func _unhandled_input(event: InputEvent) -> void:
	if world_loading or menu_input_locked or not is_player_controlled or get_tree().paused:
		return
	if mode == Mode.MODE_ON_BIKE:
		if event.is_action_pressed("attack_punch_l") and not bike_physics.is_airborne:
			trigger_combat("punch_l")
			return
		elif event.is_action_pressed("attack_punch_r") and not bike_physics.is_airborne:
			trigger_combat("punch_r")
			return
		elif event.is_action_pressed("attack_kick_l") and not bike_physics.is_airborne:
			trigger_combat("kick_l")
			return
		elif event.is_action_pressed("attack_kick_r") and not bike_physics.is_airborne:
			trigger_combat("kick_r")
			return
	if mode == Mode.MODE_CRASHED_RAGDOLL:
		if event.is_action_pressed("mount_dismount") or event.is_action_pressed("jump_hop"):
			recover_from_crash()
		return
	if event.is_action_pressed("mount_dismount"):
		if mode == Mode.MODE_ON_BIKE:
			if not bike_physics.is_airborne:
				# Scrub downhill speed smoothly so players can ALWAYS dismount cleanly during a race!
				bike_physics.fwd_speed_mps = minf(bike_physics.fwd_speed_mps, 1.5)
				bike_physics.speed_mps = bike_physics.fwd_speed_mps
				bike_physics.linear_velocity *= 0.15
				bike_physics.controls_enabled = false
				mode = Mode.MODE_DISMOUNTING
				_transition_t = 0.0
				rider_anim.set_state(RiderAnimationController.AnimState.DISMOUNT_BIKE)
				emit_signal("mount_feedback", "DISMOUNTED — Press [F / D-Pad ↓] near bike to mount")
			else:
				emit_signal("mount_feedback", "Land first to dismount")
		elif mode == Mode.MODE_ON_FOOT or mode == Mode.MODE_PUSHING_BIKE:
			var dist_to_bike: float = foot_body.global_position.distance_to(bike_physics.global_position)
			if dist_to_bike <= 4.6:
				bike_physics.push_mode = false
				bike_physics.steer_rad = 0.0
				bike_pivot.rotation.z = 0.0
				bike_physics.freeze = false
				bike_physics.linear_velocity = Vector3.ZERO
				bike_physics.angular_velocity = Vector3.ZERO
				foot_body.active_control = false
				foot_body.visible = false
				foot_body.horizontal_speed = 0.0
				foot_body.set_active_collider(false)
				rider_anim.transform = Transform3D.IDENTITY
				_reparent_rider_to(bike_pivot, Transform3D.IDENTITY)
				mode = Mode.MODE_MOUNTING
				_transition_t = 0.0
				rider_anim.set_state(RiderAnimationController.AnimState.MOUNT_BIKE)
				emit_signal("mount_feedback", "MOUNTED BIKE")
			else:
				emit_signal("mount_feedback", "Walk closer to bike (%.0fm) or press [R] to reset on bike" % dist_to_bike)
	elif event.is_action_pressed("push_bike") and (mode == Mode.MODE_ON_FOOT or mode == Mode.MODE_PUSHING_BIKE):
		var new_push: bool = (mode == Mode.MODE_ON_FOOT)
		bike_physics.push_mode = new_push
		if new_push:
			bike_physics.steer_rad = 0.0
			bike_pivot.rotation.z = 0.0
		else:
			bike_physics.freeze = false
			bike_physics.linear_velocity = Vector3.ZERO
			bike_physics.angular_velocity = Vector3.ZERO
		mode = Mode.MODE_PUSHING_BIKE if new_push else Mode.MODE_ON_FOOT
		rider_anim.set_state(RiderAnimationController.AnimState.OFF_PUSH_BIKE if new_push else RiderAnimationController.AnimState.OFF_IDLE)
	elif event.is_action_pressed("bailout_crash") and mode == Mode.MODE_ON_BIKE and allow_bailout_shortcut:
		trigger_crash_bailout(4.5)
	elif event.is_action_pressed("emote_victory") and mode == Mode.MODE_ON_FOOT:
		rider_anim.set_state(RiderAnimationController.AnimState.OFF_VICTORY)

func _update_nearest_surface() -> void:
	if map_loader == null:
		return
	var wps: Array = map_loader.current_track_data.get("waypoints", [])
	if wps.is_empty():
		return
	var bp: Vector3 = bike_physics.global_position
	var best_i: int = map_loader.find_nearest_waypoint_idx_hint(bp, _last_wp_idx)
	_last_wp_idx = best_i
	bike_physics.current_surface = String(map_loader.get_waypoint_pose(best_i).get("surface", "dirt"))

func _sample_foot_ground_dy(local_probe: Vector3) -> float:
	if _ray_foot == null or rider_pivot == null:
		return 0.0
	var w_pt: Vector3 = rider_pivot.global_transform * local_probe
	_ray_foot.from = w_pt + Vector3(0.0, 2.0, 0.0)
	_ray_foot.to = w_pt + Vector3(0.0, -2.0, 0.0)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(_ray_foot)
	if hit.is_empty():
		return 0.0
	var g_w: Vector3 = Vector3(w_pt.x, (hit["position"] as Vector3).y, w_pt.z)
	var g_local: Vector3 = rider_pivot.global_transform.affine_inverse() * g_w
	return clampf(g_local.y, -0.14, 0.14)

func _physics_process(delta: float) -> void:
	if world_loading:
		return
	if _combat_cd > 0.0:
		_combat_cd -= delta
	if _active_combat_window > 0.0:
		_active_combat_window = maxf(0.0, _active_combat_window - delta)
		if not _active_combat_landed and mode == Mode.MODE_ON_BIKE:
			emit_signal("combat_strike_window", _active_combat_side, _active_combat_kind, bike_physics.global_position)
	_update_nearest_surface()

	# Smooth natural parked bike tilt & turned wheel when off-bike (no kickstand!)
	if mode == Mode.MODE_ON_FOOT and not bike_physics.is_crashed and not bike_physics.push_mode:
		bike_physics.steer_rad = lerpf(bike_physics.steer_rad, 0.36, 1.0 - exp(-8.0 * delta))

	# Drive bike 11-bone mechanical rig & sync BoneAttachment3D sockets immediately
	var rear_ratio: float = clampf(bike_physics.rear_comp_m / DownhillBikePhysics.MAX_TRAVEL, 0.0, 1.0)
	bike_driver.apply_mechanical_state(
		bike_physics.steer_rad,
		bike_physics.front_comp_m,
		rear_ratio,
		bike_physics.front_wheel_rad,
		bike_physics.rear_wheel_rad,
		bike_physics.crank_rad
	)

	# Compensate bike_pivot Y & pitch from exact unshifted bike_driver local axle sockets
	# (ZERO feedback loop -> guarantees 0.000 m rubber-on-road contact under ALL suspension loads!)
	var on_active_bike: bool = (
		mode == Mode.MODE_ON_BIKE
		or mode == Mode.MODE_MOUNTING
		or mode == Mode.MODE_DISMOUNTING
		or mode == Mode.MODE_PUSHING_BIKE
	)
	var ground_comp_active: bool = (
		on_active_bike
		and not bike_physics.is_crashed
		and bike_physics.front_grounded
		and bike_physics.rear_grounded
		and bike_driver.skeleton != null
		and bike_driver.front_axle_socket != null
		and bike_driver.rear_axle_socket != null
	)
	if ground_comp_active:
		var bd_inv: Transform3D = bike_driver.global_transform.affine_inverse()
		var r_fa_y: float = (bd_inv * bike_driver.get_socket_world_pos(bike_driver.front_axle_socket)).y
		var r_ra_y: float = (bd_inv * bike_driver.get_socket_world_pos(bike_driver.rear_axle_socket)).y
		var df: float = r_fa_y - _rest_fa_y
		var dr: float = r_ra_y - _rest_ra_y
		var target_drop_y: float = -((df + dr) * 0.5)
		var target_pitch: float = asin(clampf((df - dr) / _rest_wheelbase, -0.14, 0.14))
		bike_pivot.position.y = clampf(target_drop_y, -0.22, 0.06)
		bike_pivot.rotation = Vector3(target_pitch, PI, 0.0)
	else:
		var rec: float = 1.0 - exp(-12.0 * delta)
		var parked_tilt: float = deg_to_rad(16.0) if (mode == Mode.MODE_ON_FOOT and not bike_physics.is_crashed and not bike_physics.push_mode) else 0.0
		bike_pivot.position.y = lerpf(bike_pivot.position.y, 0.0, rec)
		bike_pivot.rotation = Vector3(
			lerpf(bike_pivot.rotation.x, 0.0, rec),
			PI,
			lerpf(bike_pivot.rotation.z, parked_tilt, rec)
		)

	# Keep pushed bike slightly ahead and beside walking rider
	if mode == Mode.MODE_PUSHING_BIKE:
		var side_r: Vector3 = foot_body.global_transform.basis.x * 0.42
		var fwd_off: Vector3 = -foot_body.global_transform.basis.z * 0.26
		bike_physics.push_target_pos = foot_body.global_position + side_r + fwd_off
		bike_physics.push_target_yaw = foot_body.rotation.y

	# Handle timed transitions & auto ragdoll recovery
	if mode == Mode.MODE_MOUNTING:
		_transition_t += delta
		if _transition_t >= 0.55:
			mode = Mode.MODE_ON_BIKE
			bike_physics.controls_enabled = is_player_controlled
			rider_anim.set_state(RiderAnimationController.AnimState.ATTACK_COAST)
	elif mode == Mode.MODE_DISMOUNTING:
		_transition_t += delta
		if _transition_t >= 0.55:
			enter_on_foot_mode(false)
	elif mode == Mode.MODE_CRASHED_RAGDOLL and is_player_controlled and _force_state_override < 0 and crash_ctrl.is_settled():
		recover_from_crash()
	elif _force_state_override < 0:
		_auto_select_anim_state()

	# Raycast exact road height directly beneath left & right boots for grounded-feet states
	var dy_l: float = 0.0
	var dy_r: float = 0.0
	match rider_anim.state:
		RiderAnimationController.AnimState.START_STRADDLE:
			dy_l = _sample_foot_ground_dy(Vector3(0.27, 0.0, -0.06))
			dy_r = _sample_foot_ground_dy(Vector3(-0.27, 0.0, -0.06))
		RiderAnimationController.AnimState.OFF_IDLE, \
		RiderAnimationController.AnimState.OFF_WALK, \
		RiderAnimationController.AnimState.OFF_RUN, \
		RiderAnimationController.AnimState.OFF_PUSH_BIKE, \
		RiderAnimationController.AnimState.OFF_GET_UP, \
		RiderAnimationController.AnimState.OFF_VICTORY, \
		RiderAnimationController.AnimState.OFF_LOOK_BACK:
			dy_l = _sample_foot_ground_dy(Vector3(0.14, 0.0, 0.0))
			dy_r = _sample_foot_ground_dy(Vector3(-0.14, 0.0, 0.0))

	# Shared stamina sync for on-foot running
	var is_foot_stamina: bool = (mode == Mode.MODE_ON_FOOT or mode == Mode.MODE_PUSHING_BIKE)
	if is_foot_stamina and bike_physics != null:
		foot_body.stamina_allow_run = not bike_physics.stamina_exhausted
		if _ui_sprint_foot and not bike_physics.stamina_exhausted and foot_body.horizontal_speed > 0.2:
			foot_body.is_running = true
		if foot_body.is_running:
			bike_physics.stamina = maxf(0.0, bike_physics.stamina - 16.0 * delta)
			if bike_physics.stamina <= 0.1:
				bike_physics.stamina = 0.0
				bike_physics.stamina_exhausted = true
				_ui_sprint_foot = false
				foot_body.is_running = false
		else:
			bike_physics.stamina = minf(bike_physics.stamina_max, bike_physics.stamina + 18.0 * delta)
			if bike_physics.stamina_exhausted and bike_physics.stamina >= 20.0:
				bike_physics.stamina_exhausted = false

	# Pass live physics input snapshot (AI-safe — no direct Input polling!)
	var inp: Dictionary = bike_physics.last_input
	var brake_f: float = float(inp.get("brake_front", 0.0))
	var brake_r: float = float(inp.get("brake_rear", 0.0))
	if _force_state_override == RiderAnimationController.AnimState.HARD_BRAKING:
		brake_f = 1.0
		brake_r = 1.0
	var is_foot_mode: bool = (mode == Mode.MODE_ON_FOOT or mode == Mode.MODE_PUSHING_BIKE)
	_pose_telemetry["speed_mps"] = foot_body.horizontal_speed if is_foot_mode else bike_physics.speed_mps
	_pose_telemetry["lean_norm"] = bike_physics.lean_norm
	_pose_telemetry["visual_roll_rad"] = bike_physics.visual_roll_rad
	_pose_telemetry["lat_accel_mps2"] = bike_physics.lat_accel_mps2
	_pose_telemetry["long_accel_mps2"] = bike_physics.long_accel_mps2
	_pose_telemetry["slope_sin"] = bike_physics.slope_sin
	_pose_telemetry["pedaling_weight"] = bike_physics.pedaling_weight
	_pose_telemetry["standing_sprint_weight"] = bike_physics.standing_sprint_weight
	_pose_telemetry["is_sprinting"] = bike_physics.is_sprinting or foot_body.is_running
	_pose_telemetry["stamina_01"] = bike_physics.stamina / maxf(bike_physics.stamina_max, 1.0)
	_pose_telemetry["weight_transfer_f"] = bike_physics.weight_transfer_f
	_pose_telemetry["front_comp_vel"] = bike_physics.front_comp_vel
	_pose_telemetry["rear_comp_vel"] = bike_physics.rear_comp_vel
	_pose_telemetry["roughness_energy"] = bike_physics.roughness_energy
	_pose_telemetry["brake_front"] = brake_f
	_pose_telemetry["brake_rear"] = brake_r
	_pose_telemetry["whip_norm"] = bike_physics.whip_norm
	_pose_telemetry["air_spin_rate"] = bike_physics._air_spin_rate_rad_s
	_pose_telemetry["air_flip_rate"] = bike_physics._air_flip_rate_rad_s
	_pose_telemetry["crank_rad"] = bike_physics.crank_rad
	_pose_telemetry["off_airborne"] = foot_body.is_airborne
	_pose_telemetry["foot_vel_y"] = foot_body.velocity.y
	_pose_telemetry["front_comp_m"] = bike_physics.front_comp_m
	_pose_telemetry["rear_comp_m"] = bike_physics.rear_comp_m
	_pose_telemetry["foot_ground_dy_l"] = dy_l
	_pose_telemetry["foot_ground_dy_r"] = dy_r
	rider_anim.update_pose(delta, bike_driver, _pose_telemetry)

func _process(_delta: float) -> void:
	var vk: String = String(bike_physics.current_grip.get("vfx_kind", "dry_dust"))
	wheel_vfx.update_vfx(bike_physics.speed_mps, bike_physics.front_grounded, bike_physics.rear_grounded, bike_physics.current_slip_norm, vk)

func _auto_select_anim_state() -> void:
	var inp: Dictionary = bike_physics.last_input
	var thr: float = float(inp.get("throttle", 0.0))
	var brk_f: float = float(inp.get("brake_front", 0.0))
	var brk_r: float = float(inp.get("brake_rear", 0.0))
	match mode:
		Mode.MODE_ON_BIKE:
			if bike_physics.is_airborne:
				if bike_physics.active_air_stunt == "SUPERMAN":
					rider_anim.set_state(RiderAnimationController.AnimState.AIRBORNE_SUPERMAN)
				elif bike_physics.active_air_stunt == "NO_HANDER":
					rider_anim.set_state(RiderAnimationController.AnimState.AIRBORNE_NO_HANDER)
				elif absf(bike_physics.whip_norm) > 0.25:
					rider_anim.set_state(RiderAnimationController.AnimState.AIRBORNE_WHIP)
				else:
					rider_anim.set_state(RiderAnimationController.AnimState.AIRBORNE_NEUTRAL)
			elif bike_physics.hop_charge > 0.12:
				rider_anim.set_state(RiderAnimationController.AnimState.BUNNY_HOP_PRELOAD)
			elif bike_physics.is_stoppie:
				rider_anim.set_state(RiderAnimationController.AnimState.STOPPIE_ENDO)
			elif bike_physics.is_handbraking and bike_physics.speed_mps > 2.5:
				rider_anim.set_state(RiderAnimationController.AnimState.HANDBRAKE_DRIFT)
			elif bike_physics.is_manual:
				rider_anim.set_state(RiderAnimationController.AnimState.MANUAL_WHEELIE)
			elif brk_f > 0.2 or brk_r > 0.2:
				rider_anim.set_state(RiderAnimationController.AnimState.HARD_BRAKING)
			elif bike_physics.speed_mps < 0.8:
				rider_anim.set_state(RiderAnimationController.AnimState.START_STRADDLE)
			elif bike_physics.is_sprinting and absf(bike_physics.lean_norm) <= 0.58:
				rider_anim.set_state(RiderAnimationController.AnimState.SPRINT_PEDAL)
			elif absf(bike_physics.lean_norm) > 0.32:
				rider_anim.set_state(RiderAnimationController.AnimState.CORNER_LEAN)
			elif bike_physics.standing_sprint_weight > 0.45:
				rider_anim.set_state(RiderAnimationController.AnimState.SPRINT_PEDAL)
			elif bike_physics.pedaling_weight > 0.35:
				rider_anim.set_state(RiderAnimationController.AnimState.SEATED_CRUISE)
			elif rider_anim.state != RiderAnimationController.AnimState.LANDING_ABSORB or rider_anim.landing_squash <= 0.05:
				rider_anim.set_state(RiderAnimationController.AnimState.ATTACK_COAST)
		Mode.MODE_ON_FOOT:
			if rider_anim.state == RiderAnimationController.AnimState.OFF_GET_UP and rider_anim.state_time < 1.15:
				return
			if rider_anim.state == RiderAnimationController.AnimState.OFF_VICTORY and foot_body.horizontal_speed < 0.2:
				return
			if foot_body.is_airborne:
				rider_anim.set_state(RiderAnimationController.AnimState.OFF_JUMP)
			elif foot_body.is_running:
				rider_anim.set_state(RiderAnimationController.AnimState.OFF_RUN)
			elif foot_body.horizontal_speed > 0.25:
				rider_anim.set_state(RiderAnimationController.AnimState.OFF_WALK)
			else:
				rider_anim.set_state(RiderAnimationController.AnimState.OFF_IDLE)
		Mode.MODE_PUSHING_BIKE:
			rider_anim.set_state(RiderAnimationController.AnimState.OFF_PUSH_BIKE)
		Mode.MODE_CRASHED_RAGDOLL:
			rider_anim.set_state(RiderAnimationController.AnimState.CRASH_RAGDOLL)

func get_mode_name() -> String:
	return Mode.keys()[mode]

func get_focus_node() -> Node3D:
	if mode == Mode.MODE_ON_FOOT or mode == Mode.MODE_PUSHING_BIKE:
		return foot_body
	return bike_physics
