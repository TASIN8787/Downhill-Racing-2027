class_name RiderAnimationController
extends Node3D

## Complete 2026-Standard Physics-Driven Rider Biomechanics & Animation System
## (All 6 V2 Riders, 53-bone game_engine rig):
##   - 14 Vehicle (On-Bike) states driven directly by live physics telemetry (lean, lateral/long
##     accel, slope_sin, gear pedaling_weight, standing_sprint_weight, real wheel bump velocities,
##     roughness_energy, weight_transfer_f, crank_rad) — ZERO inverted cornering leans!
##   - 8 Non-Vehicle (Off-Bike) states with rest-aligned flat boot soles, true ball_l/r toe-hinge
##     roll, relaxed adducted/cascaded fingers (ZERO jazz-hand splay!), and natural arm swing!
##   - 2nd-order biomechanical body-absorption spring-damper & full-skeleton smoothstep blender!

enum AnimState {
	# 14 Vehicle / On-Bike states
	START_STRADDLE,
	MOUNT_BIKE,
	DISMOUNT_BIKE,
	ATTACK_COAST,
	SEATED_CRUISE,
	SPRINT_PEDAL,
	CORNER_LEAN,
	HARD_BRAKING,
	MANUAL_WHEELIE,
	BUNNY_HOP_PRELOAD,
	AIRBORNE_NEUTRAL,
	AIRBORNE_WHIP,
	LANDING_ABSORB,
	CRASH_RAGDOLL,
	# 8 Non-Vehicle / Off-Bike states
	OFF_IDLE,
	OFF_WALK,
	OFF_RUN,
	OFF_PUSH_BIKE,
	OFF_JUMP,
	OFF_GET_UP,
	OFF_VICTORY,
	OFF_LOOK_BACK,
	# 4 New Stunt / Combat States (appended to preserve all 22 enum indices!)
	STOPPIE_ENDO,
	HANDBRAKE_DRIFT,
	AIRBORNE_SUPERMAN,
	AIRBORNE_NO_HANDER,
}

const CHAR_SLUGS: PackedStringArray = [
	"CHAR-001_pessi_penlassino",
	"CHAR-002_shahi_padnan",
	"CHAR-003_tassi_junior",
	"CHAR-004_samira_samiri",
	"CHAR-005_anito_papareo",
	"CHAR-006_rijlo_puff",
]

static var _scene_cache: Dictionary = {}

var char_slug: String = ""
var model_root: Node3D
var skeleton: Skeleton3D
var state: AnimState = AnimState.ATTACK_COAST
var state_time: float = 0.0
var cycle_phase: float = 0.0
var landing_squash: float = 0.0
var look_back_weight: float = 0.0

# Cached bone indices & rest transforms (body + all 30 finger bones + global rest bases!)
var _b: Dictionary = {}
var _rest_pelvis_pos: Vector3 = Vector3(0.0, 0.92, 0.0)
var _rest_ankle_y: float = 0.10
var _rest_quats: Dictionary = {}
var _rest_pos: Dictionary = {}
var _rest_foot_g_l: Basis = Basis.IDENTITY
var _rest_foot_g_r: Basis = Basis.IDENTITY
var _rest_hand_g_l: Basis = Basis.IDENTITY
var _rest_hand_g_r: Basis = Basis.IDENTITY
var _rest_ball_g_l: Basis = Basis.IDENTITY
var _rest_ball_g_r: Basis = Basis.IDENTITY
var _hand_cache_l: Dictionary = {}
var _hand_cache_r: Dictionary = {}
var _arm_cache_l: Dictionary = {}
var _arm_cache_r: Dictionary = {}
var _off_land_squash: float = 0.0
var _was_off_air: bool = false

# Full-skeleton pose cross-fade blender (smoothstep slerp/lerp)
var _blend_from_rot: Dictionary = {}
var _blend_from_pos: Dictionary = {}
var _blend_t: float = 0.0
var _blend_dur: float = 0.20
var _blend_active: bool = false
var _blend_externally_armed: bool = false

# 2nd-order biomechanical body-absorption spring-damper (driven by real suspension & bump velocities!)
var _absorb_y: float = 0.0
var _absorb_vy: float = 0.0
var _absorb_pitch: float = 0.0
var _absorb_vp: float = 0.0

# Live diagnostic target tracking
var _last_target_gl: Vector3 = Vector3.ZERO
var _last_target_gr: Vector3 = Vector3.ZERO
var _last_target_pl: Vector3 = Vector3.ZERO
var _last_target_pr: Vector3 = Vector3.ZERO
var _ik_active: bool = false

# 3-Phase biomechanical combat strike + hit-react stagger overlay!
var _combat_kind: String = ""
var _combat_t: float = 0.0
const COMBAT_DUR: float = 0.44
var _hit_react_side: float = 0.0
var _hit_react_t: float = 0.0
const HIT_REACT_DUR: float = 0.46

# Smooth pose state
var _cur_hip_offset: Vector3 = Vector3.ZERO
var _cur_torso_pitch: float = 0.0
var _cur_torso_roll: float = 0.0
var _cur_head_pitch: float = 0.0
var _cur_head_yaw: float = 0.0
var _cur_head_roll: float = 0.0
var _cur_hip_yaw: float = 0.0

static func is_on_bike_state(st: AnimState) -> bool:
	match st:
		AnimState.START_STRADDLE, AnimState.MOUNT_BIKE, AnimState.DISMOUNT_BIKE, \
		AnimState.ATTACK_COAST, AnimState.SEATED_CRUISE, AnimState.SPRINT_PEDAL, \
		AnimState.CORNER_LEAN, AnimState.HARD_BRAKING, AnimState.MANUAL_WHEELIE, \
		AnimState.BUNNY_HOP_PRELOAD, AnimState.AIRBORNE_NEUTRAL, \
		AnimState.AIRBORNE_WHIP, AnimState.LANDING_ABSORB, \
		AnimState.STOPPIE_ENDO, AnimState.HANDBRAKE_DRIFT, \
		AnimState.AIRBORNE_SUPERMAN, AnimState.AIRBORNE_NO_HANDER:
			return true
		_:
			return false

static func _get_packed(res_path: String) -> PackedScene:
	if _scene_cache.has(res_path):
		return _scene_cache[res_path]
	if ResourceLoader.exists(res_path):
		var ps := load(res_path) as PackedScene
		if ps != null:
			_scene_cache[res_path] = ps
			return ps
	return null

func load_character(slug: String, use_lod1: bool = false, lod_level: int = -1) -> bool:
	char_slug = slug
	for ch in get_children():
		remove_child(ch)
		ch.queue_free()
	skeleton = null
	_b.clear()
	_rest_quats.clear()
	_rest_pos.clear()
	_hand_cache_l.clear()
	_hand_cache_r.clear()
	_arm_cache_l.clear()
	_arm_cache_r.clear()
	_off_land_squash = 0.0
	_was_off_air = false
	_cur_hip_offset = Vector3.ZERO
	_cur_torso_pitch = 0.0
	_cur_torso_roll = 0.0
	_cur_head_pitch = 0.0
	_cur_head_yaw = 0.0
	_cur_head_roll = 0.0
	_cur_hip_yaw = 0.0
	_absorb_y = 0.0
	_absorb_vy = 0.0
	_absorb_pitch = 0.0
	_absorb_vp = 0.0
	_blend_from_rot.clear()
	_blend_from_pos.clear()
	_blend_t = 0.0
	_blend_active = false
	_blend_externally_armed = false
	_rest_ankle_y = 0.10
	landing_squash = 0.0
	cycle_phase = 0.0

	var eff_lod: int = lod_level if lod_level >= 0 else (1 if use_lod1 else 0)
	var glb_path: String = "res://assets/characters/%s/%s%s.glb" % [slug, slug, "" if eff_lod == 0 else ("_lod2" if eff_lod == 2 else "_lod1")]
	if not ResourceLoader.exists(glb_path) and eff_lod == 2:
		glb_path = "res://assets/characters/%s/%s_lod1.glb" % [slug, slug]
	if not ResourceLoader.exists(glb_path):
		glb_path = "res://assets/characters/%s/%s.glb" % [slug, slug]
	var ps := _get_packed(glb_path)
	if ps == null:
		push_error("RiderAnimationController: missing GLB for %s" % slug)
		return false
	model_root = ps.instantiate() as Node3D
	model_root.name = "RiderModel"
	add_child(model_root)
	var upg_r := RacerMaterialUpgrader.upgrade_rider_materials(model_root)
	set_meta("materials_upgraded", upg_r)
	set_meta("lod_level", eff_lod)
	if eff_lod == 0:
		var r_stack: Array[Node] = [model_root]
		while not r_stack.is_empty():
			var rn: Node = r_stack.pop_back()
			if rn is MeshInstance3D:
				var low_rn: String = rn.name.to_lower()
				if low_rn.contains("gogglelens") or low_rn.contains("helmethardware") or low_rn.contains("high-poly"):
					(rn as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for ch in rn.get_children():
				r_stack.append(ch)

	skeleton = _find_skeleton(model_root)
	if skeleton == null:
		push_error("RiderAnimationController: no Skeleton3D in %s" % slug)
		return false

	var names := [
		"Root", "pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "head",
		"clavicle_l", "upperarm_l", "lowerarm_l", "hand_l",
		"clavicle_r", "upperarm_r", "lowerarm_r", "hand_r",
		"thigh_l", "calf_l", "foot_l", "ball_l",
		"thigh_r", "calf_r", "foot_r", "ball_r",
	]
	for nm in names:
		var idx: int = skeleton.find_bone(nm)
		_b[nm] = idx
		if idx >= 0:
			var r := skeleton.get_bone_rest(idx)
			_rest_quats[idx] = r.basis.get_rotation_quaternion()
			_rest_pos[idx] = r.origin

	# Pre-cache global rest bases for mathematically flat boot soles & twist-free wrists
	if int(_b.get("foot_l", -1)) >= 0:
		_rest_foot_g_l = skeleton.get_bone_global_rest(int(_b["foot_l"])).basis.orthonormalized()
		_rest_ankle_y = clampf(skeleton.get_bone_global_rest(int(_b["foot_l"])).origin.y, 0.082, 0.132)
	if int(_b.get("foot_r", -1)) >= 0:
		_rest_foot_g_r = skeleton.get_bone_global_rest(int(_b["foot_r"])).basis.orthonormalized()
	if int(_b.get("hand_l", -1)) >= 0:
		_rest_hand_g_l = skeleton.get_bone_global_rest(int(_b["hand_l"])).basis.orthonormalized()
	if int(_b.get("hand_r", -1)) >= 0:
		_rest_hand_g_r = skeleton.get_bone_global_rest(int(_b["hand_r"])).basis.orthonormalized()
	if int(_b.get("ball_l", -1)) >= 0:
		_rest_ball_g_l = skeleton.get_bone_global_rest(int(_b["ball_l"])).basis.orthonormalized()
	if int(_b.get("ball_r", -1)) >= 0:
		_rest_ball_g_r = skeleton.get_bone_global_rest(int(_b["ball_r"])).basis.orthonormalized()

	_hand_cache_l = TwoBoneIK.build_hand_bone_cache(skeleton, "l")
	_hand_cache_r = TwoBoneIK.build_hand_bone_cache(skeleton, "r")
	_arm_cache_l = TwoBoneIK.build_limb_rest_cache(skeleton, int(_b.get("upperarm_l", -1)), int(_b.get("lowerarm_l", -1)), int(_b.get("hand_l", -1)), Vector3(0.45, -0.15, -0.85))
	_arm_cache_r = TwoBoneIK.build_limb_rest_cache(skeleton, int(_b.get("upperarm_r", -1)), int(_b.get("lowerarm_r", -1)), int(_b.get("hand_r", -1)), Vector3(-0.45, -0.15, -0.85))
	for hc in [_hand_cache_l, _hand_cache_r]:
		for grp in ["grip", "thumb", "index"]:
			for entry_v in (hc[grp] as Array):
				var e: Dictionary = entry_v
				var fi: int = int(e["idx"])
				_rest_quats[fi] = e["rest_q"] as Quaternion
				_rest_pos[fi] = skeleton.get_bone_rest(fi).origin

	if int(_b.get("pelvis", -1)) >= 0:
		_rest_pelvis_pos = skeleton.get_bone_global_rest(int(_b["pelvis"])).origin
		if _rest_pelvis_pos.y < 0.65:
			_rest_pelvis_pos = Vector3(0.0, 0.92, 0.0)
	return true

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for ch in node.get_children():
		var f := _find_skeleton(ch)
		if f != null:
			return f
	return null

func start_blend_from_current(duration_s: float = 0.22) -> void:
	if skeleton == null or _rest_quats.is_empty():
		return
	_blend_from_rot.clear()
	_blend_from_pos.clear()
	for idx_v in _rest_quats.keys():
		var idx: int = int(idx_v)
		_blend_from_rot[idx] = skeleton.get_bone_pose_rotation(idx)
	var p_idx: int = int(_b.get("pelvis", -1))
	if p_idx >= 0:
		_blend_from_pos[p_idx] = skeleton.get_bone_pose_position(p_idx)
	_blend_t = 0.0
	_blend_dur = maxf(0.05, duration_s)
	_blend_active = true
	_blend_externally_armed = true

func set_state(new_state: AnimState) -> void:
	if state != new_state:
		var prev_state: AnimState = state
		if _blend_externally_armed:
			_blend_externally_armed = false
		elif new_state == AnimState.CRASH_RAGDOLL:
			_blend_active = false
			_blend_from_rot.clear()
			_blend_from_pos.clear()
		elif skeleton != null and not _rest_quats.is_empty():
			var dur: float = 0.34 if prev_state == AnimState.CRASH_RAGDOLL else 0.18
			start_blend_from_current(dur)
			_blend_externally_armed = false
		state = new_state
		state_time = 0.0
		if new_state == AnimState.OFF_PUSH_BIKE:
			cycle_phase = 1.25

func get_state_name() -> String:
	return AnimState.keys()[state]

func trigger_combat_attack(kind: String) -> void:
	_combat_kind = kind
	_combat_t = 0.0

func trigger_hit_react(side: float) -> void:
	_hit_react_side = 1.0 if side >= 0.0 else -1.0
	_hit_react_t = 0.001

func trigger_landing_impact(impact_speed_mps: float) -> void:
	var mag: float = clampf(impact_speed_mps / 10.0, 0.2, 1.0)
	landing_squash = mag
	_absorb_vy -= mag * 1.45
	_absorb_vp += mag * 2.2
	if state != AnimState.CRASH_RAGDOLL:
		set_state(AnimState.LANDING_ABSORB)

func reset_to_rest() -> void:
	if skeleton == null:
		return
	for idx in _rest_quats.keys():
		skeleton.set_bone_pose_rotation(int(idx), _rest_quats[idx])
		skeleton.set_bone_pose_position(int(idx), _rest_pos[idx])

func _add_rot_bone(nm: String, local_axis: Vector3, rad: float) -> void:
	var idx: int = int(_b.get(nm, -1))
	if idx < 0:
		return
	var cur: Quaternion = skeleton.get_bone_pose_rotation(idx)
	skeleton.set_bone_pose_rotation(idx, cur * Quaternion(local_axis, rad))

func _apply_ball_toe_bend(ball_nm: String, foot_nm: String, rest_ball_g: Basis, toe_up_rad: float) -> void:
	if absf(toe_up_rad) < 0.005:
		return
	var b_idx: int = int(_b.get(ball_nm, -1))
	var f_idx: int = int(_b.get(foot_nm, -1))
	if b_idx < 0 or f_idx < 0:
		return
	var foot_g: Basis = skeleton.get_bone_global_pose(f_idx).basis.orthonormalized()
	# In skeleton space (+X Left, +Y Up, +Z Forward), -RIGHT lifts toes UP during toe-off!
	var tgt_g: Basis = (Basis(Vector3.RIGHT, -toe_up_rad) * rest_ball_g).orthonormalized()
	var local_q: Quaternion = (foot_g.inverse() * tgt_g).get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(b_idx, local_q)

func _move_pelvis_world_skel(target_skel_pos: Vector3, pitch_rad: float, roll_rad: float, yaw_rad: float) -> void:
	var p_idx: int = int(_b.get("pelvis", -1))
	if p_idx < 0:
		return
	var r_idx: int = int(_b.get("Root", -1))
	var root_g: Transform3D = skeleton.get_bone_global_pose(r_idx) if r_idx >= 0 else Transform3D.IDENTITY
	var local_p: Vector3 = root_g.affine_inverse() * target_skel_pos
	skeleton.set_bone_pose_position(p_idx, local_p)
	var rest_q: Quaternion = _rest_quats[p_idx]
	skeleton.set_bone_pose_rotation(p_idx, rest_q * Quaternion(Vector3.RIGHT, pitch_rad) * Quaternion(Vector3.FORWARD, roll_rad) * Quaternion(Vector3.UP, yaw_rad))

func _foot_pitch_basis(dorsiflex_rad: float, toe_out_rad: float = 0.0) -> Basis:
	# +dorsiflex_rad lifts toes UP (heel strike / dropped heels on bike) around skeleton +X axis!
	return Basis(Vector3.UP, toe_out_rad) * Basis(Vector3.RIGHT, -dorsiflex_rad)

func update_pose(delta: float, bike: BikeRigDriver, inputs: Dictionary) -> void:
	if skeleton == null:
		return
	state_time += delta
	if not _combat_kind.is_empty():
		_combat_t += delta
		if _combat_t >= COMBAT_DUR:
			_combat_kind = ""
			_combat_t = 0.0
	if _hit_react_t > 0.0:
		_hit_react_t += delta
		if _hit_react_t >= HIT_REACT_DUR:
			_hit_react_t = 0.0
	landing_squash = maxf(0.0, landing_squash - delta * 2.6)
	var speed_mps: float = float(inputs.get("speed_mps", 0.0))
	var lean_norm: float = clampf(float(inputs.get("lean_norm", 0.0)), -1.0, 1.0)
	var brake_front: float = clampf(float(inputs.get("brake_front", 0.0)), 0.0, 1.0)
	var brake_rear: float = clampf(float(inputs.get("brake_rear", 0.0)), 0.0, 1.0)
	var brake_pull: float = maxf(brake_front, brake_rear)
	var whip_norm: float = clampf(float(inputs.get("whip_norm", 0.0)), -1.0, 1.0)
	var crank_rad: float = float(inputs.get("crank_rad", 0.0))
	var look_back: float = clampf(float(inputs.get("look_back", 0.0)), 0.0, 1.0)
	look_back_weight = lerpf(look_back_weight, look_back, 1.0 - exp(-10.0 * delta))

	# Step 2nd-order biomechanical body-absorption spring-damper from real suspension/bump velocities!
	var f_cvel: float = float(inputs.get("front_comp_vel", 0.0))
	var r_cvel: float = float(inputs.get("rear_comp_vel", 0.0))
	var bump_imp: float = (f_cvel + r_cvel) * 0.5
	_absorb_vy += (-bump_imp * 2.2 - 58.0 * _absorb_y - 14.0 * _absorb_vy) * delta
	_absorb_y = clampf(_absorb_y + _absorb_vy * delta, -0.14, 0.07)
	_absorb_vp += ((f_cvel - r_cvel) * 2.6 - 52.0 * _absorb_pitch - 13.0 * _absorb_vp) * delta
	_absorb_pitch = clampf(_absorb_pitch + _absorb_vp * delta, -0.22, 0.22)

	if state == AnimState.CRASH_RAGDOLL:
		_ik_active = false
		_blend_active = false
		_blend_externally_armed = false
		return

	reset_to_rest()
	if is_on_bike_state(state) and bike != null:
		_apply_on_bike_pose(delta, bike, lean_norm, brake_pull, whip_norm, crank_rad, inputs)
	else:
		_apply_off_bike_pose(delta, bike, speed_mps, inputs)

	if look_back_weight > 0.02:
		_add_rot_bone("spine_03", Vector3.UP, look_back_weight * deg_to_rad(28.0))
		_add_rot_bone("neck_01", Vector3.UP, look_back_weight * deg_to_rad(32.0))
		_add_rot_bone("head", Vector3.UP, look_back_weight * deg_to_rad(38.0))

	# Full-skeleton smoothstep cross-fade blend across pose transitions
	_blend_externally_armed = false
	if _blend_active:
		_blend_t += delta
		var t_norm: float = clampf(_blend_t / maxf(0.05, _blend_dur), 0.0, 1.0)
		var alpha: float = smoothstep(0.0, 1.0, t_norm)
		for idx_v in _blend_from_rot.keys():
			var bi: int = int(idx_v)
			var from_q: Quaternion = _blend_from_rot[idx_v] as Quaternion
			var to_q: Quaternion = skeleton.get_bone_pose_rotation(bi)
			skeleton.set_bone_pose_rotation(bi, from_q.slerp(to_q, alpha))
		for pidx_v in _blend_from_pos.keys():
			var pi: int = int(pidx_v)
			var from_p: Vector3 = _blend_from_pos[pidx_v] as Vector3
			var to_p: Vector3 = skeleton.get_bone_pose_position(pi)
			skeleton.set_bone_pose_position(pi, from_p.lerp(to_p, alpha))
		if t_norm >= 1.0:
			_blend_active = false
			_blend_from_rot.clear()
			_blend_from_pos.clear()

func _apply_on_bike_pose(delta: float, bike: BikeRigDriver, lean_norm: float, brake_pull: float, whip_norm: float, crank_rad: float, inputs: Dictionary) -> void:
	_ik_active = true
	var breathe: float = sin(state_time * 2.4) * 0.007
	var visual_roll_rad: float = float(inputs.get("visual_roll_rad", 0.0))
	var long_accel: float = clampf(float(inputs.get("long_accel_mps2", 0.0)), -18.0, 12.0)
	var slope_sin: float = clampf(float(inputs.get("slope_sin", 0.0)), -0.55, 0.62)
	var pedal_w: float = clampf(float(inputs.get("pedaling_weight", 0.0)), 0.0, 1.0)
	var stand_w: float = clampf(float(inputs.get("standing_sprint_weight", 0.0)), 0.0, 1.0)
	var rough_e: float = clampf(float(inputs.get("roughness_energy", 0.0)), 0.0, 1.0)
	var air_spin_rate: float = clampf(float(inputs.get("air_spin_rate", 0.0)), -8.0, 8.0)
	var air_flip_rate: float = clampf(float(inputs.get("air_flip_rate", 0.0)), -8.0, 8.0)
	var front_comp_m: float = clampf(float(inputs.get("front_comp_m", 0.0)), 0.0, 0.22)
	var rear_comp_m: float = clampf(float(inputs.get("rear_comp_m", 0.0)), 0.0, 0.22)
	var dy_l: float = clampf(float(inputs.get("foot_ground_dy_l", 0.0)), -0.14, 0.14)
	var dy_r: float = clampf(float(inputs.get("foot_ground_dy_r", 0.0)), -0.14, 0.14)
	var arm_absorb: float = clampf((front_comp_m + rear_comp_m) * 0.26 - _absorb_y * 0.65, 0.0, 0.10)
	var skel_inv: Transform3D = skeleton.global_transform.affine_inverse()

	# Bike socket positions in rider skeleton space (+X Left, +Y Up, +Z Forward)
	var sock_gl: Vector3 = skel_inv * bike.get_socket_world_pos(bike.grip_socket_l)
	var sock_gr: Vector3 = skel_inv * bike.get_socket_world_pos(bike.grip_socket_r)
	var sock_pl: Vector3 = skel_inv * bike.get_socket_world_pos(bike.pedal_socket_l)
	var sock_pr: Vector3 = skel_inv * bike.get_socket_world_pos(bike.pedal_socket_r)
	var sock_sad: Vector3 = skel_inv * bike.get_socket_world_pos(bike.saddle_socket)

	var ground_foot_y_l: float = _rest_ankle_y + 0.002 + dy_l
	var ground_foot_y_r: float = _rest_ankle_y + 0.002 + dy_r
	var pedal_off: Vector3 = Vector3(0.0, _rest_ankle_y * 0.88, -0.02)

	# Continuous terrain- & effort-aware posture offsets!
	var uphill_f: float = clampf(-slope_sin / 0.28, 0.0, 1.0)
	var downhill_f: float = clampf(slope_sin / 0.30, 0.0, 1.0)
	var steep_dh_f: float = clampf((slope_sin - 0.14) / 0.24, 0.0, 1.0)
	var brake_inertia: float = clampf((-long_accel - 0.8) / 10.0, 0.0, 1.0)
	var terrain_hip_y: float = -downhill_f * 0.055 - steep_dh_f * 0.050 - rough_e * 0.032 + _absorb_y
	var terrain_hip_z: float = uphill_f * 0.055 - downhill_f * 0.048 - steep_dh_f * 0.065 - brake_inertia * 0.075
	var terrain_pitch: float = uphill_f * deg_to_rad(8.0) + downhill_f * deg_to_rad(5.0) + steep_dh_f * deg_to_rad(6.0) + _absorb_pitch * 0.65

	var tgt_hip: Vector3 = sock_sad + Vector3(0.0, 0.135 + terrain_hip_y, 0.065 + terrain_hip_z)
	var torso_pitch: float = deg_to_rad(50.0) + terrain_pitch
	var torso_roll: float = 0.0
	var torso_twist: float = 0.0
	var spine3_counter_twist: float = 0.0
	var head_pitch: float = deg_to_rad(-39.0)
	var head_yaw: float = lean_norm * deg_to_rad(18.0) # +yaw turns +Z forward toward +X (left apex!)
	var head_roll: float = -visual_roll_rad * 0.42 # Gentle horizon stabilization while shoulders carve clearly!
	var foot_l_tgt: Vector3 = sock_pl + pedal_off
	var foot_r_tgt: Vector3 = sock_pr + pedal_off
	var ankle_l_deg: float = 11.0 # dropped heels brace
	var ankle_r_deg: float = 11.0
	var toe_out_l: float = 0.0
	var toe_out_r: float = 0.0
	# Pull wrist target back/up ~5.4cm from grip centerline so the PALM & CURLED FINGERS wrap
	# cleanly around the 22.2mm rubber grip (zero grip bar poking through the back of the glove!)
	var hand_l_tgt: Vector3 = sock_gl + Vector3(0.012, 0.032, -0.054)
	var hand_r_tgt: Vector3 = sock_gr + Vector3(-0.012, 0.032, -0.054)
	var arm_motion_wave: float = sin(state_time * 3.1) * 0.018
	var elbow_flare_x: float = 0.72 + steep_dh_f * 0.16 + rough_e * 0.14 + arm_absorb * 0.65
	var elbow_drop_y: float = 0.06 - arm_absorb * 0.45 - rough_e * 0.06 + arm_motion_wave
	var elbow_back_z: float = -0.34 - arm_absorb * 0.18
	var knee_out_l: float = 0.20
	var knee_out_r: float = -0.20
	var knee_y_off: float = -0.10
	var grip_w: float = 1.0
	var hip_yaw: float = 0.0

	match state:
		AnimState.START_STRADDLE:
			# Living Pro Rider Ready Stance (Garage Preview + Start Gate):
			# Natural athletic elbow bend (~32 deg), ZERO straight/twisted arms, gentle breathing & weight shift!
			var idle_sway: float = sin(state_time * 1.05) * 0.014
			var idle_breathe_p: float = sin(state_time * 2.1) * deg_to_rad(1.8)
			tgt_hip = Vector3(0.018 + idle_sway, 0.875 + breathe * 1.4, -0.015 + sin(state_time * 1.3) * 0.010)
			torso_pitch = deg_to_rad(25.0) + idle_breathe_p
			torso_roll = deg_to_rad(1.8) + sin(state_time * 1.05) * deg_to_rad(1.6)
			torso_twist = sin(state_time * 0.78) * deg_to_rad(3.2)
			head_pitch = deg_to_rad(-21.0) - idle_breathe_p * 0.6
			head_yaw = sin(state_time * 0.72) * deg_to_rad(8.5)
			head_roll = sin(state_time * 0.95) * deg_to_rad(1.8)
			foot_l_tgt = Vector3(0.26, ground_foot_y_l - 0.010, -0.04)
			foot_r_tgt = Vector3(-0.26, ground_foot_y_r - 0.010, -0.05)
			ankle_l_deg = 0.0
			ankle_r_deg = 0.0
			toe_out_l = 0.07
			toe_out_r = -0.07
			elbow_flare_x = 0.64
			elbow_drop_y = 0.08 + sin(state_time * 2.1) * 0.016
			elbow_back_z = -0.32
			arm_absorb = 0.0
		AnimState.MOUNT_BIKE:
			var t_m: float = clampf(state_time / 0.55, 0.0, 1.0)
			var ease_m: float = smoothstep(0.0, 1.0, t_m)
			tgt_hip = Vector3(0.0, lerpf(0.875, sock_sad.y + 0.135, ease_m), lerpf(-0.015, sock_sad.z + 0.065, ease_m))
			torso_pitch = lerpf(deg_to_rad(25.0), deg_to_rad(50.0), ease_m)
			head_pitch = lerpf(deg_to_rad(-21.0), deg_to_rad(-39.0), ease_m)
			var arc_y: float = sin(ease_m * PI) * 0.44
			foot_r_tgt = Vector3(-0.26, ground_foot_y_r, -0.05).lerp(sock_pr + pedal_off, ease_m) + Vector3(-arc_y * 0.35, arc_y, 0.0)
			foot_l_tgt = Vector3(0.26, ground_foot_y_l, -0.04).lerp(sock_pl + pedal_off, ease_m)
			ankle_l_deg = lerpf(0.0, 11.0, ease_m)
			ankle_r_deg = lerpf(-12.0 * sin(ease_m * PI), 11.0, ease_m)
		AnimState.DISMOUNT_BIKE:
			var t_d: float = clampf(state_time / 0.55, 0.0, 1.0)
			var ease_d: float = smoothstep(0.0, 1.0, t_d)
			tgt_hip = Vector3(lerpf(0.0, 0.28, ease_d), lerpf(sock_sad.y + 0.135, 0.88, ease_d), lerpf(sock_sad.z + 0.065, -0.04, ease_d))
			torso_pitch = lerpf(deg_to_rad(50.0), deg_to_rad(10.0), ease_d)
			head_pitch = lerpf(deg_to_rad(-39.0), deg_to_rad(-6.0), ease_d)
			var arc_d: float = sin(ease_d * PI) * 0.44
			foot_r_tgt = (sock_pr + pedal_off).lerp(Vector3(0.18, ground_foot_y_r, -0.08), ease_d) + Vector3(0.0, arc_d, -arc_d * 0.3)
			foot_l_tgt = (sock_pl + pedal_off).lerp(Vector3(0.40, ground_foot_y_l, -0.06), ease_d)
			ankle_l_deg = lerpf(11.0, 0.0, ease_d)
			ankle_r_deg = lerpf(11.0, -10.0 * sin(ease_d * PI), ease_d)
		AnimState.SEATED_CRUISE:
			# Expressive continuous pedaling synced 1:1 to live rotating 33cm crank circle + active arm pumping!
			var p_eff: float = maxf(pedal_w, 0.25)
			var ank_l: float = sin(crank_rad + 0.55) * 15.0 * p_eff + 9.0 * (1.0 - p_eff)
			var ank_r: float = sin(crank_rad + PI + 0.55) * 15.0 * p_eff + 9.0 * (1.0 - p_eff)
			tgt_hip = sock_sad + Vector3(sin(crank_rad) * 0.026 * p_eff, 0.068 + cos(crank_rad * 2.0) * 0.018 * p_eff + breathe - arm_absorb * 0.30 + _absorb_y * 0.65, 0.072 + terrain_hip_z * 0.55)
			torso_pitch = deg_to_rad(45.0) + terrain_pitch + arm_absorb * 0.35 + sin(crank_rad * 2.0) * deg_to_rad(1.6) * p_eff
			torso_roll = -sin(crank_rad) * deg_to_rad(4.6) * p_eff
			torso_twist = sin(crank_rad) * deg_to_rad(5.5) * p_eff
			hip_yaw = -sin(crank_rad) * deg_to_rad(3.8) * p_eff
			head_pitch = deg_to_rad(-36.0)
			ankle_l_deg = ank_l
			ankle_r_deg = ank_r
			elbow_flare_x = 0.72 + absf(sin(crank_rad)) * 0.06 * p_eff
			elbow_drop_y = 0.04 + cos(crank_rad * 2.0) * 0.03 * p_eff
			knee_y_off = -0.06 + cos(crank_rad * 2.0) * 0.04 * p_eff
		AnimState.SPRINT_PEDAL:
			# Explosive standing out-of-saddle sprint synced 1:1 to alternating crank power strokes!
			var s_eff: float = maxf(maxf(pedal_w, stand_w), 0.75)
			var rock: float = sin(crank_rad) * s_eff
			var rock2: float = sin(crank_rad * 2.0) * s_eff
			tgt_hip = sock_sad + Vector3(rock * 0.076, 0.188 + absf(rock) * 0.034 - arm_absorb * 0.30 + _absorb_y * 0.55, 0.145 + rock2 * 0.026 + uphill_f * 0.040)
			torso_pitch = deg_to_rad(60.0) + terrain_pitch * 0.5 + arm_absorb * 0.32
			torso_roll = -rock * deg_to_rad(12.0)
			torso_twist = rock * deg_to_rad(14.5) # Strong handlebar pull counter-twist!
			hip_yaw = -rock * deg_to_rad(8.0)
			head_pitch = deg_to_rad(-48.0)
			ankle_l_deg = sin(crank_rad + 0.55) * 17.0
			ankle_r_deg = sin(crank_rad + PI + 0.55) * 17.0
			elbow_flare_x = 0.86
			elbow_drop_y = 0.02 - absf(rock) * 0.05
			knee_y_off = -0.04 + absf(rock) * 0.06
		AnimState.ATTACK_COAST:
			# Athletic DH Attack Position: bent springy elbows absorbing bumps, aggressive crouch on steep chutes!
			var trail_pump: float = sin(state_time * 3.8) * 0.016 * clampf(float(inputs.get("speed_mps", 0.0)) / 14.0, 0.25, 1.0)
			tgt_hip = sock_sad + Vector3(0.0, 0.130 + breathe + trail_pump + terrain_hip_y - landing_squash * 0.08 - arm_absorb * 0.35, 0.070 + terrain_hip_z)
			torso_pitch = deg_to_rad(52.0) + terrain_pitch + landing_squash * deg_to_rad(10.0) + arm_absorb * 0.42
			head_pitch = deg_to_rad(-42.0)
			ankle_l_deg = 12.0 + downhill_f * 4.0 + steep_dh_f * 3.0
			ankle_r_deg = 12.0 + downhill_f * 4.0 + steep_dh_f * 3.0
			elbow_flare_x = 0.78 + steep_dh_f * 0.16 + rough_e * 0.14
			elbow_drop_y = 0.03 + trail_pump * 1.4 - arm_absorb * 0.35
		AnimState.CORNER_LEAN:
			# TRUE MTB LEAN (ZERO INVERTED SIGN!): Bike rolls +LEFT into left turn;
			# Rider shifts hips & torso INTO the apex (+X LEFT in skeleton space, +roll tilt LEFT)!
			tgt_hip = sock_sad + Vector3(lean_norm * 0.045, 0.115 + terrain_hip_y - arm_absorb * 0.35, 0.062 + terrain_hip_z * 0.5)
			torso_pitch = deg_to_rad(53.0) + terrain_pitch * 0.6 + arm_absorb * 0.38
			torso_roll = lean_norm * deg_to_rad(6.0)
			torso_twist = lean_norm * deg_to_rad(11.0)
			hip_yaw = lean_norm * deg_to_rad(10.0)
			head_pitch = deg_to_rad(-41.0)
			head_yaw = lean_norm * deg_to_rad(22.0)
			ankle_l_deg = 14.0 if lean_norm < 0.0 else 9.0
			ankle_r_deg = 14.0 if lean_norm > 0.0 else 9.0
			elbow_flare_x = 0.80
			elbow_drop_y = 0.02
			if lean_norm > 0.05:
				knee_out_l += absf(lean_norm) * 0.14
			elif lean_norm < -0.05:
				knee_out_r -= absf(lean_norm) * 0.14
		AnimState.HARD_BRAKING:
			# Authentic deceleration weight shift behind saddle + braced elbows + dropped heels!
			tgt_hip = sock_sad + Vector3(0.0, 0.048 + terrain_hip_y * 0.6 - arm_absorb * 0.30, -0.095 - brake_inertia * 0.045)
			torso_pitch = deg_to_rad(55.0) + arm_absorb * 0.32
			head_pitch = deg_to_rad(-44.0)
			ankle_l_deg = 15.0 + brake_inertia * 4.0
			ankle_r_deg = 15.0 + brake_inertia * 4.0
			elbow_drop_y = 0.15
			elbow_back_z = -0.22
			brake_pull = maxf(brake_pull, 0.85)
		AnimState.MANUAL_WHEELIE:
			tgt_hip = sock_sad + Vector3(0.0, 0.04, -0.14)
			torso_pitch = deg_to_rad(41.0)
			head_pitch = deg_to_rad(-34.0)
			ankle_l_deg = 13.0
			ankle_r_deg = 13.0
			elbow_drop_y = 0.12
			elbow_back_z = -0.20
		AnimState.BUNNY_HOP_PRELOAD:
			# Deep athletic coil: hips drop low, elbows flare out, toes load pedals for explosive pop!
			tgt_hip = sock_sad + Vector3(0.0, -0.015, 0.045)
			torso_pitch = deg_to_rad(64.0)
			head_pitch = deg_to_rad(-52.0)
			ankle_l_deg = 16.0
			ankle_r_deg = 16.0
			elbow_flare_x = 1.02
			elbow_drop_y = 0.11
		AnimState.AIRBORNE_NEUTRAL:
			# 3-Stage Natural Bike Jump Animation:
			#   0.00-0.25s Takeoff pull-up (knees tuck under chest, bars pulled up to waist)
			#   0.25-0.65s Apex hang balance (dynamic flow, elbows floating)
			#   >0.65s     Landing reach (legs extend slightly downward to meet ground smoothly!)
			var jump_pull: float = clampf(1.0 - state_time / 0.28, 0.0, 1.0)
			var land_reach: float = clampf((state_time - 0.52) / 0.35, 0.0, 1.0)
			var air_bob: float = sin(state_time * 4.5) * 0.018
			var spin_norm: float = clampf(air_spin_rate / deg_to_rad(350.0), -1.0, 1.0)
			var flip_mag: float = clampf(absf(air_flip_rate) / deg_to_rad(360.0), 0.0, 1.0)
			var flip_sgn: float = signf(air_flip_rate)
			tgt_hip = sock_sad + Vector3(0.0, 0.16 - jump_pull * 0.06 - flip_mag * 0.075 + land_reach * 0.05 + air_bob, 0.03 - jump_pull * 0.04 - flip_mag * 0.05)
			torso_pitch = deg_to_rad(44.0 + jump_pull * 10.0 + flip_mag * (22.0 if flip_sgn >= 0.0 else 16.0) - land_reach * 4.0)
			torso_twist += spin_norm * deg_to_rad(22.0)
			torso_roll += spin_norm * deg_to_rad(8.0)
			hip_yaw -= spin_norm * deg_to_rad(14.0)
			head_pitch = deg_to_rad(-34.0 - jump_pull * 8.0 + flip_mag * 18.0)
			head_yaw += spin_norm * deg_to_rad(28.0)
			ankle_l_deg = lerpf(lerpf(18.0, 5.0, 1.0 - jump_pull), -10.0, land_reach)
			ankle_r_deg = ankle_l_deg
			knee_out_l = 0.26 + jump_pull * 0.08 + flip_mag * 0.08
			knee_out_r = -0.26 - jump_pull * 0.08 - flip_mag * 0.08
			knee_y_off = -0.06 + jump_pull * 0.18 + flip_mag * 0.18
			elbow_flare_x = 0.94 + jump_pull * 0.10 + flip_mag * 0.08
		AnimState.AIRBORNE_WHIP:
			tgt_hip = sock_sad + Vector3(-whip_norm * 0.115, 0.130, 0.072)
			torso_pitch = deg_to_rad(55.0)
			torso_roll = whip_norm * deg_to_rad(18.0)
			hip_yaw = -whip_norm * deg_to_rad(28.0)
			spine3_counter_twist = -whip_norm * deg_to_rad(32.0)
			head_pitch = deg_to_rad(-24.0)
			head_yaw = whip_norm * deg_to_rad(28.0)
			ankle_l_deg = 14.0
			ankle_r_deg = 14.0
			knee_out_l = 0.36 + maxf(0.0, -whip_norm) * 0.14
			knee_out_r = -0.36 - maxf(0.0, whip_norm) * 0.14
			knee_y_off = 0.16
			elbow_flare_x = 0.94
			elbow_drop_y = 0.18
		AnimState.LANDING_ABSORB:
			tgt_hip = sock_sad + Vector3(0.0, 0.11 - landing_squash * 0.10 + _absorb_y - arm_absorb * 0.30, -0.025)
			torso_pitch = deg_to_rad(53.0) + landing_squash * deg_to_rad(11.0)
			head_pitch = deg_to_rad(-40.0) - landing_squash * deg_to_rad(8.0)
			ankle_l_deg = 16.0
			ankle_r_deg = 16.0
			elbow_drop_y = 0.10
		AnimState.STOPPIE_ENDO:
			# Aggressive nose-balance endo: hips forward-up, stiff braced arms, heels dropped!
			tgt_hip = sock_sad + Vector3(0.0, 0.165, 0.125)
			torso_pitch = deg_to_rad(62.0)
			head_pitch = deg_to_rad(-52.0)
			ankle_l_deg = 18.0
			ankle_r_deg = 18.0
			elbow_flare_x = 0.88
			elbow_drop_y = 0.24
			brake_pull = 1.0
		AnimState.HANDBRAKE_DRIFT:
			# Aggressive tail-slide whip out: weight low & centered, inside knee flared!
			var d_s: float = signf(lean_norm) if absf(lean_norm) > 0.05 else 1.0
			tgt_hip = sock_sad + Vector3(-d_s * 0.095, 0.095, -0.055)
			torso_pitch = deg_to_rad(54.0)
			torso_roll = -d_s * deg_to_rad(10.0)
			torso_twist = d_s * deg_to_rad(14.0)
			hip_yaw = d_s * deg_to_rad(18.0)
			head_pitch = deg_to_rad(-42.0)
			head_yaw = d_s * deg_to_rad(26.0)
			ankle_l_deg = 14.0
			ankle_r_deg = 14.0
			if d_s > 0.0:
				knee_out_l += 0.26
			else:
				knee_out_r -= 0.26
		AnimState.AIRBORNE_SUPERMAN:
			# Iconic Superman extension behind saddle holding grips!
			tgt_hip = sock_sad + Vector3(0.0, 0.24, -0.46)
			torso_pitch = deg_to_rad(72.0)
			head_pitch = deg_to_rad(-58.0)
			foot_l_tgt = tgt_hip + Vector3(0.18, -0.06, -0.78)
			foot_r_tgt = tgt_hip + Vector3(-0.18, -0.06, -0.78)
			ankle_l_deg = -24.0
			ankle_r_deg = -24.0
			elbow_drop_y = 0.06
		AnimState.AIRBORNE_NO_HANDER:
			# Both arms thrown wide behind in mid-air while feet stay locked on pedals!
			tgt_hip = sock_sad + Vector3(0.0, 0.14, -0.04)
			torso_pitch = deg_to_rad(22.0)
			head_pitch = deg_to_rad(-16.0)
			hand_l_tgt = tgt_hip + Vector3(0.68, 0.62, -0.18)
			hand_r_tgt = tgt_hip + Vector3(-0.68, 0.62, -0.18)
			ankle_l_deg = 12.0
			ankle_r_deg = 12.0
			grip_w = 0.25

	# 3-Phase Biomechanical Combat Strikes (Wind-up -> Explosive Snap -> Damped Recovery!)
	var c_grip_l: float = grip_w
	var c_grip_r: float = grip_w
	var fist_l: float = 0.0
	var fist_r: float = 0.0
	var clav_l_add: float = 0.0
	var clav_r_add: float = 0.0
	if not _combat_kind.is_empty():
		var cu: float = clampf(_combat_t / COMBAT_DUR, 0.0, 1.0)
		var windup: float = sin(clampf(cu / 0.24, 0.0, 1.0) * PI) * (1.0 if cu < 0.24 else 0.0)
		var strike: float = 0.0
		if cu >= 0.20 and cu <= 0.62:
			strike = sin(((cu - 0.20) / 0.42) * PI)
		elif cu > 0.62:
			strike = pow(1.0 - (cu - 0.62) / 0.38, 2.0) * 0.18
		if _combat_kind == "punch_l":
			var coil_p: Vector3 = tgt_hip + Vector3(0.28, 0.30, -0.10)
			var ext_p: Vector3 = tgt_hip + Vector3(0.94, 0.36, 0.22)
			hand_l_tgt = hand_l_tgt.lerp(coil_p, windup).lerp(ext_p, strike)
			torso_twist += windup * deg_to_rad(18.0) - strike * deg_to_rad(34.0)
			torso_roll -= strike * deg_to_rad(9.0)
			clav_l_add = strike * deg_to_rad(18.0)
			c_grip_l = lerpf(grip_w, 0.0, maxf(windup, strike))
			fist_l = clampf(maxf(windup * 0.8, strike * 1.0), 0.0, 1.0)
		elif _combat_kind == "punch_r":
			var coil_r: Vector3 = tgt_hip + Vector3(-0.28, 0.30, -0.10)
			var ext_r: Vector3 = tgt_hip + Vector3(-0.94, 0.36, 0.22)
			hand_r_tgt = hand_r_tgt.lerp(coil_r, windup).lerp(ext_r, strike)
			torso_twist += -windup * deg_to_rad(18.0) + strike * deg_to_rad(34.0)
			torso_roll += strike * deg_to_rad(9.0)
			clav_r_add = -strike * deg_to_rad(18.0)
			c_grip_r = lerpf(grip_w, 0.0, maxf(windup, strike))
			fist_r = clampf(maxf(windup * 0.8, strike * 1.0), 0.0, 1.0)
		elif _combat_kind == "kick_l":
			var k_chamber: Vector3 = tgt_hip + Vector3(0.32, -0.02, 0.24)
			var k_ext: Vector3 = tgt_hip + Vector3(0.96, -0.14, 0.20)
			foot_l_tgt = foot_l_tgt.lerp(k_chamber, windup).lerp(k_ext, strike)
			torso_roll -= strike * deg_to_rad(15.0)
			hip_yaw -= strike * deg_to_rad(16.0)
			ankle_l_deg = lerpf(ankle_l_deg, -24.0, strike)
		elif _combat_kind == "kick_r":
			var kr_chamber: Vector3 = tgt_hip + Vector3(-0.32, -0.02, 0.24)
			var kr_ext: Vector3 = tgt_hip + Vector3(-0.96, -0.14, 0.20)
			foot_r_tgt = foot_r_tgt.lerp(kr_chamber, windup).lerp(kr_ext, strike)
			torso_roll += strike * deg_to_rad(15.0)
			hip_yaw += strike * deg_to_rad(16.0)
			ankle_r_deg = lerpf(ankle_r_deg, -24.0, strike)

	# Incoming AI Hit-React Stagger Overlay (recoil away from blow + helmet whip!)
	if _hit_react_t > 0.0:
		var hu: float = clampf(_hit_react_t / HIT_REACT_DUR, 0.0, 1.0)
		var hw: float = sin(hu * PI) * exp(-hu * 1.4)
		torso_roll += _hit_react_side * hw * deg_to_rad(22.0)
		torso_twist += _hit_react_side * hw * deg_to_rad(18.0)
		head_roll -= _hit_react_side * hw * deg_to_rad(20.0)
		tgt_hip.x += _hit_react_side * hw * 0.085

	# Smooth subtle lean-into-turn overlay during mild carving in non-CORNER_LEAN states
	if (state == AnimState.ATTACK_COAST or state == AnimState.SEATED_CRUISE or state == AnimState.HARD_BRAKING or state == AnimState.SPRINT_PEDAL) and absf(lean_norm) > 0.04:
		tgt_hip.x += lean_norm * 0.028
		torso_roll += lean_norm * deg_to_rad(3.5)
		hip_yaw += lean_norm * deg_to_rad(6.0)
		head_yaw = lean_norm * deg_to_rad(16.0)

	var blend: float = 1.0 - exp(-14.0 * delta)
	_cur_hip_offset = _cur_hip_offset.lerp(tgt_hip, blend)
	_cur_torso_pitch = lerpf(_cur_torso_pitch, torso_pitch, blend)
	_cur_torso_roll = lerpf(_cur_torso_roll, torso_roll, blend)
	_cur_head_pitch = lerpf(_cur_head_pitch, head_pitch, blend)
	_cur_head_yaw = lerpf(_cur_head_yaw, head_yaw, blend)
	_cur_head_roll = lerpf(_cur_head_roll, head_roll, blend)
	_cur_hip_yaw = lerpf(_cur_hip_yaw, hip_yaw, blend)

	_move_pelvis_world_skel(_cur_hip_offset, _cur_torso_pitch * 0.42, _cur_torso_roll * 0.35, _cur_hip_yaw)
	_add_rot_bone("spine_01", Vector3.RIGHT, _cur_torso_pitch * 0.28)
	_add_rot_bone("spine_02", Vector3.RIGHT, _cur_torso_pitch * 0.22)
	_add_rot_bone("spine_03", Vector3.RIGHT, _cur_torso_pitch * 0.16)
	_add_rot_bone("spine_02", Vector3.FORWARD, _cur_torso_roll * 0.45)
	_add_rot_bone("spine_03", Vector3.FORWARD, _cur_torso_roll * 0.35)
	if absf(torso_twist) > 0.001:
		_add_rot_bone("spine_02", Vector3.UP, torso_twist * 0.40)
		_add_rot_bone("spine_03", Vector3.UP, torso_twist * 0.60)
	if absf(spine3_counter_twist) > 0.001:
		_add_rot_bone("spine_03", Vector3.UP, spine3_counter_twist)
	_add_rot_bone("neck_01", Vector3.RIGHT, _cur_head_pitch * 0.45)
	_add_rot_bone("head", Vector3.RIGHT, _cur_head_pitch * 0.55)
	_add_rot_bone("head", Vector3.UP, _cur_head_yaw)
	_add_rot_bone("head", Vector3.FORWARD, _cur_head_roll)

	# Dynamic anatomical shoulder/clavicle elevation & protraction (TRUE rest axes: Z=lift, X=protract, NEVER Y twist!)
	var clav_lift: float = clampf(arm_absorb * 0.85 + (0.04 if state == AnimState.BUNNY_HOP_PRELOAD else 0.0), 0.0, 0.12)
	var clav_reach_l: float = deg_to_rad(4.0) + clav_l_add * 0.65
	var clav_reach_r: float = -deg_to_rad(4.0) + clav_r_add * 0.65
	_add_rot_bone("clavicle_l", Vector3.RIGHT, clav_reach_l)
	_add_rot_bone("clavicle_r", Vector3.RIGHT, clav_reach_r)
	_add_rot_bone("clavicle_l", Vector3.FORWARD, clav_lift)
	_add_rot_bone("clavicle_r", Vector3.FORWARD, -clav_lift)

	var knee_pole_l: Vector3 = _cur_hip_offset + Vector3(knee_out_l, knee_y_off, 0.85)
	var knee_pole_r: Vector3 = _cur_hip_offset + Vector3(knee_out_r, knee_y_off, 0.85)
	var elbow_pole_l: Vector3 = _cur_hip_offset + Vector3(elbow_flare_x, elbow_drop_y, elbow_back_z)
	var elbow_pole_r: Vector3 = _cur_hip_offset + Vector3(-elbow_flare_x, elbow_drop_y, elbow_back_z)

	# Rest-aligned boot soles + subtle anatomical toe-ball flexion (ball_l/ball_r) under pedal/jump load!
	TwoBoneIK.solve_limb_rest_aligned(skeleton, int(_b["thigh_l"]), int(_b["calf_l"]), int(_b["foot_l"]), foot_l_tgt, knee_pole_l, _rest_foot_g_l, _foot_pitch_basis(deg_to_rad(ankle_l_deg), toe_out_l), 1.0)
	TwoBoneIK.solve_limb_rest_aligned(skeleton, int(_b["thigh_r"]), int(_b["calf_r"]), int(_b["foot_r"]), foot_r_tgt, knee_pole_r, _rest_foot_g_r, _foot_pitch_basis(deg_to_rad(ankle_r_deg), toe_out_r), 1.0)
	var toe_load_l: float = deg_to_rad(clampf(ankle_l_deg * 0.45, -10.0, 14.0))
	var toe_load_r: float = deg_to_rad(clampf(ankle_r_deg * 0.45, -10.0, 14.0))
	_apply_ball_toe_bend("ball_l", "foot_l", _rest_ball_g_l, toe_load_l)
	_apply_ball_toe_bend("ball_r", "foot_r", _rest_ball_g_r, toe_load_r)
	# 100% Twist-Free Anatomical Arm IK (ZERO elbow/wrist distortion in previews & live riding!)
	var pron_l: float = deg_to_rad(-22.0) * c_grip_l
	var pron_r: float = deg_to_rad(22.0) * c_grip_r
	var w_ext: float = deg_to_rad(-8.0) * minf(c_grip_l, c_grip_r)
	TwoBoneIK.solve_arm_twist_free(skeleton, _arm_cache_l, hand_l_tgt, elbow_pole_l, pron_l, w_ext, 0.0, 1.0)
	TwoBoneIK.solve_arm_twist_free(skeleton, _arm_cache_r, hand_r_tgt, elbow_pole_r, pron_r, w_ext, 0.0, 1.0)

	if fist_l > 0.25:
		TwoBoneIK.apply_hand_fist_pose(skeleton, _hand_cache_l, fist_l)
	else:
		TwoBoneIK.apply_hand_grip_pose(skeleton, _hand_cache_l, c_grip_l, brake_pull)
	if fist_r > 0.25:
		TwoBoneIK.apply_hand_fist_pose(skeleton, _hand_cache_r, fist_r)
	else:
		TwoBoneIK.apply_hand_grip_pose(skeleton, _hand_cache_r, c_grip_r, brake_pull)

	_last_target_gl = hand_l_tgt
	_last_target_gr = hand_r_tgt
	_last_target_pl = foot_l_tgt
	_last_target_pr = foot_r_tgt

func _eval_gait_foot(u: float, stride_z: float, lift_y: float, base_y: float, side_x: float, toe_out_x: float) -> Dictionary:
	# Authentic 55% stance / 45% swing biomechanical cycle with true ankle pitch & toe-hinge bend!
	var fy: float = base_y
	var fz: float = 0.0
	var dorsiflex_deg: float = 0.0
	var toe_bend_deg: float = 0.0
	if u < 0.55:
		var st: float = u / 0.55
		fz = lerpf(stride_z, -stride_z, st)
		if st < 0.24:
			var hs: float = smoothstep(0.0, 0.24, st)
			dorsiflex_deg = lerpf(16.0, 0.0, hs) # Heel-strike roll to flat
			toe_bend_deg = 0.0
		elif st < 0.70:
			dorsiflex_deg = 0.0 # Flat planted mid-stance
			toe_bend_deg = 0.0
		else:
			var to: float = smoothstep(0.70, 1.0, st)
			dorsiflex_deg = lerpf(0.0, -20.0, to) # Heel lifts off ground!
			fy = base_y + to * 0.045 # Lift ankle proportionally so forefoot ball stays flush on dirt!
			toe_bend_deg = 0.0 # Keep toes flat (0 deg world pitch) pressed on ground during toe-off!
	else:
		var sw: float = (u - 0.55) / 0.45
		fz = lerpf(-stride_z, stride_z, smoothstep(0.0, 1.0, sw))
		fy = base_y + pow(sin(sw * PI), 0.85) * lift_y
		dorsiflex_deg = lerpf(-20.0, 16.0, smoothstep(0.0, 0.85, sw))
		toe_bend_deg = 0.0
	return {
		"pos": Vector3(side_x, fy, fz),
		"rot": _foot_pitch_basis(deg_to_rad(dorsiflex_deg), toe_out_x),
		"toe_rad": deg_to_rad(toe_bend_deg),
	}

func _apply_off_bike_pose(delta: float, bike: BikeRigDriver, speed_mps: float, inputs: Dictionary) -> void:
	_ik_active = false
	var breathe: float = sin(state_time * 2.2) * 0.009
	var is_air: bool = bool(inputs.get("off_airborne", false))
	var foot_vy: float = float(inputs.get("foot_vel_y", 0.0))
	if _was_off_air and not is_air:
		_off_land_squash = 1.0
	_was_off_air = is_air
	_off_land_squash = maxf(0.0, _off_land_squash - delta * 4.2)

	var dy_l: float = clampf(float(inputs.get("foot_ground_dy_l", 0.0)), -0.14, 0.14)
	var dy_r: float = clampf(float(inputs.get("foot_ground_dy_r", 0.0)), -0.14, 0.14)
	var foot_y_l: float = _rest_ankle_y + 0.002 + dy_l
	var foot_y_r: float = _rest_ankle_y + 0.002 + dy_r
	var foot_flat_l: Basis = _foot_pitch_basis(0.0, 0.06)
	var foot_flat_r: Basis = _foot_pitch_basis(0.0, -0.06)
	var knee_pl: Vector3 = Vector3(0.16, 0.48, 0.78)
	var knee_pr: Vector3 = Vector3(-0.16, 0.48, 0.78)

	match state:
		AnimState.OFF_IDLE:
			# Natural athletic standing idle: relaxed bent elbows, subtle weight shift, living breathing & arm sway!
			var w_shift: float = sin(state_time * 0.75) * 0.014
			var squash_y: float = _off_land_squash * 0.095
			var hip_y: float = _rest_pelvis_pos.y - 0.022 - squash_y + breathe
			_move_pelvis_world_skel(Vector3(-0.018 + w_shift, hip_y, 0.0), deg_to_rad(3.0) + _off_land_squash * deg_to_rad(10.0), deg_to_rad(-1.6) + sin(state_time * 0.75) * deg_to_rad(1.4), deg_to_rad(-2.5))
			_add_rot_bone("spine_01", Vector3.RIGHT, deg_to_rad(1.5) + _off_land_squash * deg_to_rad(6.0))
			_add_rot_bone("spine_02", Vector3.RIGHT, deg_to_rad(2.0) + sin(state_time * 2.2) * 0.020)
			_add_rot_bone("spine_03", Vector3.FORWARD, deg_to_rad(1.8) - sin(state_time * 0.75) * deg_to_rad(1.2))
			_add_rot_bone("clavicle_l", Vector3.FORWARD, sin(state_time * 2.2) * 0.024)
			_add_rot_bone("clavicle_r", Vector3.FORWARD, -sin(state_time * 2.2) * 0.024)
			_add_rot_bone("neck_01", Vector3.UP, sin(state_time * 0.58) * deg_to_rad(5.0))
			_add_rot_bone("head", Vector3.UP, sin(state_time * 0.58) * deg_to_rad(10.0) + deg_to_rad(2.5))
			TwoBoneIK.solve_limb_rest_aligned(skeleton, int(_b["thigh_l"]), int(_b["calf_l"]), int(_b["foot_l"]), Vector3(0.155, foot_y_l, 0.05), knee_pl, _rest_foot_g_l, foot_flat_l, 1.0)
			TwoBoneIK.solve_limb_rest_aligned(skeleton, int(_b["thigh_r"]), int(_b["calf_r"]), int(_b["foot_r"]), Vector3(-0.145, foot_y_r, -0.03), knee_pr, _rest_foot_g_r, foot_flat_r, 1.0)
			# Softly bent athletic elbows (~22 deg) with living micro-sway & zero wrist kink!
			var a_sw: float = sin(state_time * 1.15) * 0.015
			var hl_idle: Vector3 = Vector3(0.245 + a_sw, hip_y - 0.025 + breathe * 1.6, 0.115 + _off_land_squash * 0.08 + cos(state_time * 1.15) * 0.012)
			var hr_idle: Vector3 = Vector3(-0.245 + a_sw, hip_y - 0.025 + breathe * 1.6, 0.115 + _off_land_squash * 0.08 - cos(state_time * 1.15) * 0.012)
			TwoBoneIK.solve_arm_twist_free(skeleton, _arm_cache_l, hl_idle, Vector3(0.36, hip_y + 0.20, -0.32), 0.0, 0.0, 0.0, 1.0)
			TwoBoneIK.solve_arm_twist_free(skeleton, _arm_cache_r, hr_idle, Vector3(-0.36, hip_y + 0.20, -0.32), 0.0, 0.0, 0.0, 1.0)
			TwoBoneIK.apply_hand_relaxed_pose(skeleton, _hand_cache_l, 0.45)
			TwoBoneIK.apply_hand_relaxed_pose(skeleton, _hand_cache_r, 0.45)

		AnimState.OFF_WALK, AnimState.OFF_RUN, AnimState.OFF_PUSH_BIKE:
			var is_run: bool = (state == AnimState.OFF_RUN)
			var is_push: bool = (state == AnimState.OFF_PUSH_BIKE and bike != null)
			var speed_ref: float = 5.6 if is_run else 2.6
			var amp: float = clampf(speed_mps / speed_ref, 0.45 if is_push else 0.40, 1.15)
			var freq: float = (10.4 if is_run else 6.0) * clampf(maxf(0.62, speed_mps / speed_ref), 0.62, 1.42)
			cycle_phase += delta * freq
			var u_l: float = fposmod(cycle_phase / TAU, 1.0)
			var u_r: float = fposmod(u_l + 0.5, 1.0)
			var stride_z: float = (0.62 if is_run else (0.44 if is_push else 0.43)) * clampf(amp, 0.55, 1.08)
			var lift_y: float = (0.28 if is_run else (0.15 if is_push else 0.145)) * clampf(amp, 0.55, 1.08)
			var bob_amp: float = (0.042 if is_run else (0.022 if is_push else 0.024)) * clampf(amp, 0.55, 1.05)
			var bob_y: float = -cos(2.0 * (cycle_phase - 0.18)) * bob_amp
			var sway_x: float = sin(cycle_phase) * (0.026 if is_run else 0.022)
			var pelvis_roll: float = sin(cycle_phase) * deg_to_rad(3.8 if is_run else 2.8)
			var fwd_lean: float = deg_to_rad(16.0 if is_run else (17.0 if is_push else 6.5))
			var twist_amp: float = deg_to_rad(13.0 if is_run else 7.8)
			var yaw_p: float = deg_to_rad(-14.0) if is_push else -cos(cycle_phase) * deg_to_rad(7.5 if is_run else 5.2)
			var thorax_twist: float = cos(cycle_phase) * twist_amp
			var hip_drop_y: float = 0.052 if is_push else (0.036 if is_run else 0.026)
			var cur_hip_y: float = _rest_pelvis_pos.y - hip_drop_y + bob_y
			_move_pelvis_world_skel(Vector3(sway_x, cur_hip_y, 0.0), fwd_lean, pelvis_roll, yaw_p)
			_add_rot_bone("spine_01", Vector3.RIGHT, fwd_lean * 0.25)
			_add_rot_bone("spine_02", Vector3.RIGHT, fwd_lean * 0.35)
			_add_rot_bone("spine_02", Vector3.UP, thorax_twist * 0.45)
			_add_rot_bone("spine_03", Vector3.UP, thorax_twist * 0.55)
			_add_rot_bone("spine_03", Vector3.FORWARD, -pelvis_roll * 0.65)
			# Subtle shoulder swing with opposite arm stride
			var sh_sw: float = cos(cycle_phase) * (0.085 if is_run else 0.042)
			_add_rot_bone("clavicle_l", Vector3.RIGHT, -sh_sw)
			_add_rot_bone("clavicle_r", Vector3.RIGHT, -sh_sw)
			_add_rot_bone("neck_01", Vector3.RIGHT, -fwd_lean * 0.40)
			_add_rot_bone("head", Vector3.RIGHT, -fwd_lean * 0.45)
			_add_rot_bone("head", Vector3.UP, -thorax_twist * 0.72)

			var g_l: Dictionary = _eval_gait_foot(u_l, stride_z, lift_y, foot_y_l, 0.132, 0.06)
			var g_r: Dictionary = _eval_gait_foot(u_r, stride_z, lift_y, foot_y_r, -0.132, -0.06)
			var kp_l: Vector3 = Vector3(0.15, 0.50 + maxf(0.0, (g_l["pos"] as Vector3).z) * 0.18, 0.85)
			var kp_r: Vector3 = Vector3(-0.15, 0.50 + maxf(0.0, (g_r["pos"] as Vector3).z) * 0.18, 0.85)
			TwoBoneIK.solve_limb_rest_aligned(skeleton, int(_b["thigh_l"]), int(_b["calf_l"]), int(_b["foot_l"]), g_l["pos"] as Vector3, kp_l, _rest_foot_g_l, g_l["rot"] as Basis, 1.0)
			TwoBoneIK.solve_limb_rest_aligned(skeleton, int(_b["thigh_r"]), int(_b["calf_r"]), int(_b["foot_r"]), g_r["pos"] as Vector3, kp_r, _rest_foot_g_r, g_r["rot"] as Basis, 1.0)
			_apply_ball_toe_bend("ball_l", "foot_l", _rest_ball_g_l, float(g_l["toe_rad"]))
			_apply_ball_toe_bend("ball_r", "foot_r", _rest_ball_g_r, float(g_r["toe_rad"]))

			if is_push:
				_ik_active = true
				var skel_inv: Transform3D = skeleton.global_transform.affine_inverse()
				var gl: Vector3 = skel_inv * bike.get_socket_world_pos(bike.grip_socket_l)
				var sad: Vector3 = skel_inv * bike.get_socket_world_pos(bike.saddle_socket) + Vector3(0.0, 0.02, 0.04)
				TwoBoneIK.solve_arm_twist_free(skeleton, _arm_cache_l, gl, Vector3(0.55, 1.10, -0.25), deg_to_rad(-18.0), 0.0, 0.0, 1.0)
				TwoBoneIK.solve_arm_twist_free(skeleton, _arm_cache_r, sad, Vector3(-0.45, 1.10, -0.30), deg_to_rad(18.0), 0.0, 0.0, 1.0)
				TwoBoneIK.apply_hand_grip_pose(skeleton, _hand_cache_l, 1.0, 0.25)
				TwoBoneIK.apply_hand_grip_pose(skeleton, _hand_cache_r, 0.9, 0.15)
				_last_target_gl = gl
				_last_target_gr = sad
				_last_target_pl = skeleton.get_bone_global_pose(int(_b["foot_l"])).origin
				_last_target_pr = skeleton.get_bone_global_pose(int(_b["foot_r"])).origin
			else:
				# Natural opposite-phase arm swing with twist-free bent elbows (ZERO straight stiff arms!)
				var sw_l: float = -cos(cycle_phase) * clampf(amp, 0.50, 1.05)
				var sw_r: float = cos(cycle_phase) * clampf(amp, 0.50, 1.05)
				if is_run:
					# Full athletic runner arms: 85-95 deg bent elbows pumping cheek-to-hip!
					var hl_run: Vector3 = Vector3(0.23 - maxf(0.0, sw_l) * 0.06, cur_hip_y + 0.19 + sw_l * 0.14, 0.16 + sw_l * 0.27)
					var hr_run: Vector3 = Vector3(-0.23 + maxf(0.0, sw_r) * 0.06, cur_hip_y + 0.19 + sw_r * 0.14, 0.16 + sw_r * 0.27)
					var el_run: Vector3 = Vector3(0.35, cur_hip_y + 0.08 - sw_l * 0.05, -0.36 + sw_l * 0.16)
					var er_run: Vector3 = Vector3(-0.35, cur_hip_y + 0.08 - sw_r * 0.05, -0.36 + sw_r * 0.16)
					TwoBoneIK.solve_arm_twist_free(skeleton, _arm_cache_l, hl_run, el_run, 0.0, 0.0, 0.0, 1.0)
					TwoBoneIK.solve_arm_twist_free(skeleton, _arm_cache_r, hr_run, er_run, 0.0, 0.0, 0.0, 1.0)
					TwoBoneIK.apply_hand_relaxed_pose(skeleton, _hand_cache_l, 0.82)
					TwoBoneIK.apply_hand_relaxed_pose(skeleton, _hand_cache_r, 0.82)
				else:
					# Relaxed natural human walk: dynamic 22-42 deg elbow flexion (more bend on forward swing!)
					var fwd_bend_l: float = maxf(0.0, sw_l)
					var fwd_bend_r: float = maxf(0.0, sw_r)
					var hl_walk: Vector3 = Vector3(0.25 - fwd_bend_l * 0.035, cur_hip_y - 0.03 + fwd_bend_l * 0.10 + absf(sw_l) * 0.03, 0.08 + sw_l * 0.26)
					var hr_walk: Vector3 = Vector3(-0.25 + fwd_bend_r * 0.035, cur_hip_y - 0.03 + fwd_bend_r * 0.10 + absf(sw_r) * 0.03, 0.08 + sw_r * 0.26)
					var el_walk: Vector3 = Vector3(0.36, cur_hip_y + 0.16, -0.34 + sw_l * 0.10)
					var er_walk: Vector3 = Vector3(-0.36, cur_hip_y + 0.16, -0.34 + sw_r * 0.10)
					TwoBoneIK.solve_arm_twist_free(skeleton, _arm_cache_l, hl_walk, el_walk, 0.0, 0.0, 0.0, 1.0)
					TwoBoneIK.solve_arm_twist_free(skeleton, _arm_cache_r, hr_walk, er_walk, 0.0, 0.0, 0.0, 1.0)
					TwoBoneIK.apply_hand_relaxed_pose(skeleton, _hand_cache_l, 0.48)
					TwoBoneIK.apply_hand_relaxed_pose(skeleton, _hand_cache_r, 0.48)

		AnimState.OFF_JUMP:
			# Full 4-Phase Athletic Skeleton Jump driven by live vertical velocity (Takeoff -> Apex -> Reach -> Land Absorb!)
			var rise_w: float = clampf((foot_vy - 0.5) / 4.0, 0.0, 1.0) if is_air else 0.0
			var fall_w: float = clampf((-foot_vy - 0.5) / 4.5, 0.0, 1.0) if is_air else 0.0
			var apex_w: float = (1.0 - maxf(rise_w, fall_w)) if is_air else 0.0
			var land_bend: float = (0.0 if is_air else clampf(1.0 - state_time * 3.5, 0.0, 1.0)) * 0.15
			var hip_j_y: float = _rest_pelvis_pos.y - land_bend + rise_w * 0.03 - apex_w * 0.04
			var torso_j_p: float = deg_to_rad(8.0 * rise_w + 18.0 * apex_w + 14.0 * fall_w) + land_bend * 1.4
			var torso_j_tw: float = deg_to_rad(8.0) * (rise_w + apex_w)
			_move_pelvis_world_skel(Vector3(0.0, hip_j_y, 0.0), torso_j_p * 0.55, deg_to_rad(-2.5) * apex_w, -torso_j_tw * 0.45)
			_add_rot_bone("spine_01", Vector3.RIGHT, torso_j_p * 0.25)
			_add_rot_bone("spine_02", Vector3.RIGHT, torso_j_p * 0.30)
			_add_rot_bone("spine_03", Vector3.UP, torso_j_tw)
			_add_rot_bone("clavicle_l", Vector3.FORWARD, rise_w * 0.14 + apex_w * 0.08)
			_add_rot_bone("clavicle_r", Vector3.FORWARD, -(rise_w * 0.14 + apex_w * 0.08))
			_add_rot_bone("neck_01", Vector3.RIGHT, -torso_j_p * 0.35)
			_add_rot_bone("head", Vector3.RIGHT, -torso_j_p * 0.35)

			var jl: Vector3
			var jr: Vector3
			var ank_jl: float
			var ank_jr: float
			if is_air:
				# Lead left knee drives up on takeoff, both tuck athletically at apex, then extend smoothly down on descent!
				var jl_rise := Vector3(0.16, 0.46, 0.24)
				var jl_apex := Vector3(0.18, 0.42, 0.16)
				var jl_fall := Vector3(0.16, 0.18, 0.20)
				var jr_rise := Vector3(-0.16, 0.24, -0.22)
				var jr_apex := Vector3(-0.18, 0.34, -0.14)
				var jr_fall := Vector3(-0.16, 0.15, -0.06)
				jl = jl_rise * rise_w + jl_apex * apex_w + jl_fall * fall_w
				jr = jr_rise * rise_w + jr_apex * apex_w + jr_fall * fall_w
				ank_jl = -22.0 * rise_w - 14.0 * apex_w + 10.0 * fall_w
				ank_jr = -28.0 * rise_w - 18.0 * apex_w + 8.0 * fall_w
			else:
				jl = Vector3(0.17, foot_y_l, 0.08)
				jr = Vector3(-0.17, foot_y_r, -0.05)
				ank_jl = 0.0
				ank_jr = 0.0

			TwoBoneIK.solve_limb_rest_aligned(skeleton, int(_b["thigh_l"]), int(_b["calf_l"]), int(_b["foot_l"]), jl, Vector3(0.20, 0.65, 0.90), _rest_foot_g_l, _foot_pitch_basis(deg_to_rad(ank_jl), 0.06), 1.0)
			TwoBoneIK.solve_limb_rest_aligned(skeleton, int(_b["thigh_r"]), int(_b["calf_r"]), int(_b["foot_r"]), jr, Vector3(-0.20, 0.60, 0.86), _rest_foot_g_r, _foot_pitch_basis(deg_to_rad(ank_jr), -0.06), 1.0)

			# Expressive twist-free jump arm drive (swing up on launch -> wide athletic balance -> forward counterbalance on landing!)
			var hl_j: Vector3
			var hr_j: Vector3
			if is_air:
				hl_j = Vector3(0.32, 1.38, 0.32) * rise_w + Vector3(0.42, 1.24, 0.20) * apex_w + Vector3(0.44, 1.08, 0.26) * fall_w
				hr_j = Vector3(-0.34, 1.26, 0.10) * rise_w + Vector3(-0.42, 1.20, 0.06) * apex_w + Vector3(-0.44, 1.08, 0.24) * fall_w
			else:
				hl_j = Vector3(0.28, hip_j_y + 0.04, 0.24)
				hr_j = Vector3(-0.28, hip_j_y + 0.04, 0.24)
			TwoBoneIK.solve_arm_twist_free(skeleton, _arm_cache_l, hl_j, Vector3(0.56, hip_j_y + 0.22, -0.22), 0.0, 0.0, 0.0, 1.0)
			TwoBoneIK.solve_arm_twist_free(skeleton, _arm_cache_r, hr_j, Vector3(-0.56, hip_j_y + 0.22, -0.22), 0.0, 0.0, 0.0, 1.0)
			TwoBoneIK.apply_hand_relaxed_pose(skeleton, _hand_cache_l, 0.62 if is_air else 0.48)
			TwoBoneIK.apply_hand_relaxed_pose(skeleton, _hand_cache_r, 0.62 if is_air else 0.48)

		AnimState.OFF_GET_UP:
			var t_g: float = clampf(state_time / 1.15, 0.0, 1.0)
			var s1: float = smoothstep(0.0, 0.42, t_g)
			var s2: float = smoothstep(0.38, 1.0, t_g)
			var hip_g: float = lerpf(lerpf(0.34, 0.62, s1), _rest_pelvis_pos.y - 0.022, s2)
			var pitch_g: float = lerpf(lerpf(deg_to_rad(62.0), deg_to_rad(30.0), s1), deg_to_rad(3.0), s2)
			_move_pelvis_world_skel(Vector3(0.0, hip_g, 0.0), pitch_g, lerpf(deg_to_rad(-6.0), 0.0, s2), lerpf(deg_to_rad(10.0), 0.0, s2))
			_add_rot_bone("spine_02", Vector3.RIGHT, pitch_g * 0.32)
			_add_rot_bone("head", Vector3.RIGHT, -pitch_g * 0.45)
			var fl_g: Vector3 = Vector3(0.18, foot_y_l, lerpf(0.28, 0.05, s2))
			var fr_g: Vector3 = Vector3(-0.18, foot_y_r, lerpf(-0.16, -0.03, s2))
			TwoBoneIK.solve_limb_rest_aligned(skeleton, int(_b["thigh_l"]), int(_b["calf_l"]), int(_b["foot_l"]), fl_g, knee_pl, _rest_foot_g_l, foot_flat_l, 1.0)
			TwoBoneIK.solve_limb_rest_aligned(skeleton, int(_b["thigh_r"]), int(_b["calf_r"]), int(_b["foot_r"]), fr_g, knee_pr, _rest_foot_g_r, foot_flat_r, 1.0)
			var hl_g: Vector3 = Vector3(0.26, lerpf(0.08, hip_g - 0.02, s2), lerpf(0.38, 0.11, s2))
			var hr_g: Vector3 = Vector3(-0.26, lerpf(0.08, hip_g - 0.02, s2), lerpf(0.38, 0.11, s2))
			TwoBoneIK.solve_arm_twist_free(skeleton, _arm_cache_l, hl_g, Vector3(0.45, hip_g + 0.18, -0.26), 0.0, 0.0, 0.0, 1.0)
			TwoBoneIK.solve_arm_twist_free(skeleton, _arm_cache_r, hr_g, Vector3(-0.45, hip_g + 0.18, -0.26), 0.0, 0.0, 0.0, 1.0)
			TwoBoneIK.apply_hand_relaxed_pose(skeleton, _hand_cache_l, 0.45)
			TwoBoneIK.apply_hand_relaxed_pose(skeleton, _hand_cache_r, 0.45)

		AnimState.OFF_VICTORY:
			var pump: float = sin(state_time * 6.8)
			var bounce: float = absf(pump) * 0.042
			_move_pelvis_world_skel(
				Vector3(-0.05 + sin(state_time * 3.4) * 0.018, _rest_pelvis_pos.y - 0.020 + bounce, 0.0),
				deg_to_rad(-4.0),
				deg_to_rad(-7.0),
				deg_to_rad(16.0)
			)
			_add_rot_bone("spine_01", Vector3.RIGHT, deg_to_rad(-3.0))
			_add_rot_bone("spine_02", Vector3.RIGHT, deg_to_rad(-6.0))
			_add_rot_bone("spine_03", Vector3.RIGHT, deg_to_rad(-8.0))
			_add_rot_bone("spine_03", Vector3.UP, deg_to_rad(-12.0) + pump * deg_to_rad(4.0))
			_add_rot_bone("spine_03", Vector3.FORWARD, deg_to_rad(4.0))
			_add_rot_bone("head", Vector3.RIGHT, deg_to_rad(-14.0) + pump * deg_to_rad(5.0))
			_add_rot_bone("head", Vector3.UP, deg_to_rad(6.0))
			TwoBoneIK.solve_limb_rest_aligned(skeleton, int(_b["thigh_l"]), int(_b["calf_l"]), int(_b["foot_l"]), Vector3(0.20, foot_y_l, 0.14), knee_pl, _rest_foot_g_l, _foot_pitch_basis(0.0, 0.08), 1.0)
			TwoBoneIK.solve_limb_rest_aligned(skeleton, int(_b["thigh_r"]), int(_b["calf_r"]), int(_b["foot_r"]), Vector3(-0.20, foot_y_r, -0.12), knee_pr, _rest_foot_g_r, _foot_pitch_basis(0.0, -0.08), 1.0)
			TwoBoneIK.solve_arm_twist_free(skeleton, _arm_cache_r, Vector3(-0.34, 1.78 + pump * 0.08, 0.18), Vector3(-0.66, 1.40, -0.14), 0.0, 0.0, 0.0, 1.0)
			TwoBoneIK.solve_arm_twist_free(skeleton, _arm_cache_l, Vector3(0.58, 1.56 - pump * 0.04, 0.20), Vector3(0.56, 1.24, -0.18), 0.0, 0.0, 0.0, 1.0)
			TwoBoneIK.apply_hand_relaxed_pose(skeleton, _hand_cache_l, 0.45)
			TwoBoneIK.apply_hand_relaxed_pose(skeleton, _hand_cache_r, 0.98)

		AnimState.OFF_LOOK_BACK:
			var hip_lb: float = _rest_pelvis_pos.y - 0.022 + breathe
			_move_pelvis_world_skel(Vector3(-0.02, hip_lb, 0.0), deg_to_rad(2.5), deg_to_rad(-1.8), deg_to_rad(10.0))
			TwoBoneIK.solve_limb_rest_aligned(skeleton, int(_b["thigh_l"]), int(_b["calf_l"]), int(_b["foot_l"]), Vector3(0.15, foot_y_l, 0.04), knee_pl, _rest_foot_g_l, foot_flat_l, 1.0)
			TwoBoneIK.solve_limb_rest_aligned(skeleton, int(_b["thigh_r"]), int(_b["calf_r"]), int(_b["foot_r"]), Vector3(-0.15, foot_y_r, -0.02), knee_pr, _rest_foot_g_r, foot_flat_r, 1.0)
			TwoBoneIK.solve_arm_twist_free(skeleton, _arm_cache_l, Vector3(0.24, hip_lb - 0.02 + breathe, 0.11), Vector3(0.36, hip_lb + 0.20, -0.32), 0.0, 0.0, 0.0, 1.0)
			TwoBoneIK.solve_arm_twist_free(skeleton, _arm_cache_r, Vector3(-0.24, hip_lb - 0.02 + breathe, 0.11), Vector3(-0.36, hip_lb + 0.20, -0.32), 0.0, 0.0, 0.0, 1.0)
			TwoBoneIK.apply_hand_relaxed_pose(skeleton, _hand_cache_l, 0.45)
			TwoBoneIK.apply_hand_relaxed_pose(skeleton, _hand_cache_r, 0.45)
			_add_rot_bone("spine_02", Vector3.UP, deg_to_rad(14.0))
			_add_rot_bone("spine_03", Vector3.UP, deg_to_rad(24.0))
			_add_rot_bone("neck_01", Vector3.UP, deg_to_rad(22.0))
			_add_rot_bone("head", Vector3.UP, deg_to_rad(32.0))

func get_contact_errors_m() -> Dictionary:
	if skeleton == null or not _ik_active:
		return {"hand_l": 0.0, "hand_r": 0.0, "foot_l": 0.0, "foot_r": 0.0, "ik_active": false}
	var hl: Vector3 = skeleton.get_bone_global_pose(int(_b["hand_l"])).origin
	var hr: Vector3 = skeleton.get_bone_global_pose(int(_b["hand_r"])).origin
	var fl: Vector3 = skeleton.get_bone_global_pose(int(_b["foot_l"])).origin
	var fr: Vector3 = skeleton.get_bone_global_pose(int(_b["foot_r"])).origin
	return {
		"hand_l": snappedf(hl.distance_to(_last_target_gl), 0.0001),
		"hand_r": snappedf(hr.distance_to(_last_target_gr), 0.0001),
		"foot_l": snappedf(fl.distance_to(_last_target_pl), 0.0001),
		"foot_r": snappedf(fr.distance_to(_last_target_pr), 0.0001),
		"ik_active": true,
	}
