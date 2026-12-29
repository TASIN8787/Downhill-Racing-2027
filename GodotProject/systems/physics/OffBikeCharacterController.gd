class_name OffBikeCharacterController
extends CharacterBody3D

## Full Non-Vehicle / On-Foot Jolt 3D Character Controller for Downhill Racing 2027.
## Walk, Sprint/Run, buffered Jump, Slope Traversal, Push-Bike trigger, Mount proximity & Victory emote.

signal out_of_bounds_recovered(reason: String)

const LAYER_ROAD_TERRAIN_OBS: int = 1 | 2 | 4

@export var is_player_controlled: bool = true
@export var walk_speed: float = 2.8
@export var run_speed: float = 6.2
@export var jump_velocity: float = 4.9
@export var gravity: float = 11.5

var map_loader: MapLoader = null
var world_loading: bool = false
var active_control: bool = false
var is_running: bool = false
var stamina_allow_run: bool = true
var want_sprint_input: bool = false
var horizontal_speed: float = 0.0
var is_airborne: bool = false
var _external_move: Vector3 = Vector3.ZERO
var _external_jump: bool = false
var _external_run: bool = false
var _use_external: bool = false
var _jump_buf_t: float = 0.0
var _oob_timer: float = 0.0
var _foot_col: CollisionShape3D

func _ready() -> void:
	collision_layer = 16 # Layer 5: Riders
	collision_mask = LAYER_ROAD_TERRAIN_OBS
	floor_max_angle = deg_to_rad(52.0)
	floor_snap_length = 0.28
	_foot_col = get_node_or_null("FootCol") as CollisionShape3D
	if _foot_col == null:
		_foot_col = CollisionShape3D.new()
		_foot_col.name = "FootCol"
		var cap := CapsuleShape3D.new()
		cap.radius = 0.30
		cap.height = 1.72
		_foot_col.shape = cap
		_foot_col.position = Vector3(0.0, 0.86, 0.0)
		add_child(_foot_col)

func set_world_loading(loading: bool) -> void:
	world_loading = loading
	if loading:
		velocity = Vector3.ZERO
		horizontal_speed = 0.0
		is_running = false
		is_airborne = false
		_jump_buf_t = 0.0
		_oob_timer = 0.0
		active_control = false
		_use_external = false
		_external_jump = false

func set_active_collider(enabled: bool) -> void:
	if _foot_col != null:
		_foot_col.disabled = not enabled
	collision_layer = 16 if enabled else 0
	collision_mask = LAYER_ROAD_TERRAIN_OBS if enabled else 0

func set_external_input(move_dir_world: Vector3, run: bool, jump: bool, enabled: bool) -> void:
	_external_move = move_dir_world
	_external_run = run
	if jump:
		_external_jump = true
	_use_external = enabled

func _unhandled_input(event: InputEvent) -> void:
	if world_loading or get_tree().paused:
		return
	if is_player_controlled and active_control and event.is_action_pressed("jump_hop"):
		_jump_buf_t = 0.14

func _physics_process(delta: float) -> void:
	if world_loading:
		return
	if _jump_buf_t > 0.0:
		_jump_buf_t -= delta

	if not active_control and not _use_external:
		horizontal_speed = 0.0
		is_running = false
		return

	var move_dir := Vector3.ZERO
	var want_jump: bool = false
	var want_run: bool = false

	if not is_player_controlled and not _use_external:
		horizontal_speed = 0.0
		is_running = false
		return

	if _use_external:
		move_dir = _external_move
		want_run = _external_run
		want_jump = _external_jump
		_external_jump = false
	else:
		var inp_z: float = Input.get_action_strength("brake_rear") - Input.get_action_strength("throttle_forward")
		var inp_x: float = Input.get_action_strength("steer_right") - Input.get_action_strength("steer_left")
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			var cf: Vector3 = -cam.global_transform.basis.z
			cf.y = 0.0; cf = cf.normalized()
			var cr: Vector3 = cam.global_transform.basis.x
			cr.y = 0.0; cr = cr.normalized()
			move_dir = cr * inp_x - cf * inp_z
		else:
			move_dir = Vector3(inp_x, 0.0, inp_z)
		want_run = Input.is_action_pressed("sprint_tuck")
		want_jump = _jump_buf_t > 0.0

	if move_dir.length() > 1.0:
		move_dir = move_dir.normalized()

	var w_depth: float = map_loader.get_water_depth_at(global_position) if (map_loader != null and map_loader.has_method("get_water_depth_at")) else 0.0
	if w_depth > 1.05:
		_recover_to_nearest_waypoint("deep_water_submerged")
		horizontal_speed = 0.0
		return

	want_sprint_input = want_run
	is_running = want_run and stamina_allow_run and move_dir.length() > 0.1
	var target_spd: float = run_speed if is_running else walk_speed
	if w_depth > 0.05:
		target_spd *= lerpf(0.85, 0.42, clampf(w_depth, 0.0, 1.0))
	velocity.x = lerpf(velocity.x, move_dir.x * target_spd, 1.0 - exp(-12.0 * delta))
	velocity.z = lerpf(velocity.z, move_dir.z * target_spd, 1.0 - exp(-12.0 * delta))

	if is_on_floor():
		is_airborne = false
		if want_jump:
			velocity.y = jump_velocity
			is_airborne = true
			_jump_buf_t = 0.0
	else:
		is_airborne = true
		velocity.y -= gravity * delta

	move_and_slide()
	if map_loader != null and (map_loader.is_out_of_bounds(global_position) or global_position.y < -25.0):
		_recover_to_nearest_waypoint("on_foot_bounds")
		horizontal_speed = 0.0
		return
	if not is_on_floor() and velocity.y < -14.0:
		_oob_timer += delta
		if _oob_timer > 1.2 and map_loader != null:
			_recover_to_nearest_waypoint("on_foot_bounds")
			horizontal_speed = 0.0
			return
	else:
		_oob_timer = 0.0

	horizontal_speed = Vector2(velocity.x, velocity.z).length()
	if move_dir.length() > 0.12:
		var tgt_yaw: float = atan2(-move_dir.x, -move_dir.z)
		rotation.y = lerp_angle(rotation.y, tgt_yaw, 1.0 - exp(-8.5 * delta))

func _recover_to_nearest_waypoint(reason: String) -> void:
	if map_loader == null:
		return
	var wp_idx: int = map_loader.find_nearest_waypoint_idx(global_position)
	var wp: Dictionary = map_loader.get_waypoint_pose(wp_idx)
	var wp_pos: Vector3 = wp["pos"] as Vector3
	var safe_y: float = wp_pos.y + 0.05
	var space := get_world_3d().direct_space_state
	var ray_q := PhysicsRayQueryParameters3D.create(wp_pos + Vector3(0.0, 14.0, 0.0), wp_pos + Vector3(0.0, -28.0, 0.0), 1 | 2)
	ray_q.hit_from_inside = true
	ray_q.exclude = [get_rid()]
	var hit := space.intersect_ray(ray_q)
	if not hit.is_empty():
		safe_y = (hit["position"] as Vector3).y + 0.05
	global_position = Vector3(wp_pos.x, safe_y, wp_pos.z)
	velocity = Vector3.ZERO
	is_airborne = false
	_oob_timer = 0.0
	reset_physics_interpolation()
	emit_signal("out_of_bounds_recovered", reason)
