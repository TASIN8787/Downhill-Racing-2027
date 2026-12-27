class_name CrashPhysicsController
extends Node3D

## True 11-Body World-Space IK Human Ragdoll for Downhill Racing 2027 Crashes/Bailouts.
## Bodies: pelvis, chest, head, elbow_l, hand_l, elbow_r, hand_r, knee_l, foot_l, knee_r, foot_r.
## Connected via anatomical Generic6DOFJoint3D limits. Every physics tick converts all 11 Jolt
## world positions into Skeleton3D space and solves spine + head + ALL 4 limbs via TwoBoneIK!

const LAYER_ENV: int = 1 | 2 | 4
const PELVIS_REST_Y: float = 0.92

var active: bool = false
var _bodies: Dictionary = {}
var _joints: Array[Joint3D] = []
var _holder: Node3D
var _target_skel: Skeleton3D
var _b: Dictionary = {}
var _rest_q: Dictionary = {}
var _nan_count: int = 0
var start_pelvis_pos: Vector3 = Vector3.ZERO
var _elapsed: float = 0.0
var _settle_time: float = 0.0

func start_ragdoll(
	holder: Node3D,
	skel: Skeleton3D,
	rider_world_xf: Transform3D,
	inherit_vel: Vector3,
	eject_impulse: Vector3
) -> void:
	stop_ragdoll()
	_holder = holder
	_target_skel = skel
	active = true
	_nan_count = 0
	_elapsed = 0.0
	_settle_time = 0.0
	_cache_bones(skel)

	var basis_o: Basis = rider_world_xf.basis.orthonormalized()
	var bike_left: Vector3 = basis_o.x.normalized()
	var bike_up: Vector3 = basis_o.y.normalized()
	var bike_fwd: Vector3 = basis_o.z.normalized()
	var pitch_omega: float = clampf(inherit_vel.length() * 0.55 + 2.5, 2.5, 7.5)
	var base_roll: float = randf_range(-1.6, 1.6)
	var base_yaw: float = randf_range(-1.2, 1.2)
	var p_base: Vector3 = rider_world_xf.origin + basis_o * Vector3(0.0, PELVIS_REST_Y, 0.0)
	var space := get_world_3d().direct_space_state
	var gq := PhysicsRayQueryParameters3D.create(p_base + Vector3(0.0, 2.0, 0.0), p_base + Vector3(0.0, -3.0, 0.0), LAYER_ENV)
	gq.hit_from_inside = true
	var gh := space.intersect_ray(gq)
	if not gh.is_empty():
		var min_pel_y: float = (gh["position"] as Vector3).y + PELVIS_REST_Y + 0.04
		if p_base.y < min_pel_y:
			p_base.y = min_pel_y
	start_pelvis_pos = p_base

	# 11 anatomical Jolt 3D bodies in rider local space (+X Left, +Y Up, +Z Forward)
	# Asymmetric initial limb flexion/spread + per-limb eject impulse bias eliminates flat-plank ragdolls!
	var rb_specs := {
		"pelvis":  {"off": Vector3(0.0, 0.0, 0.0),        "r": 0.14, "h": 0.22, "m": 16.0, "em": 0.90, "eb": Vector3(0.0, 0.2, 0.0)},
		"chest":   {"off": Vector3(0.0, 0.36, 0.04),      "r": 0.15, "h": 0.28, "m": 22.0, "em": 1.18, "eb": Vector3(0.15, 0.35, 0.2)},
		"head":    {"off": Vector3(0.0, 0.68, 0.06),      "r": 0.12, "h": 0.16, "m": 5.0,  "em": 1.28, "eb": Vector3(-0.2, 0.55, 0.15)},
		"elbow_l": {"off": Vector3(0.42, 0.26, 0.24),     "r": 0.07, "h": 0.18, "m": 3.5,  "em": 1.14, "eb": Vector3(1.1, 0.5, 0.8)},
		"hand_l":  {"off": Vector3(0.62, 0.18, 0.42),     "r": 0.06, "h": 0.12, "m": 1.8,  "em": 1.38, "eb": Vector3(1.9, 1.1, 1.2)},
		"elbow_r": {"off": Vector3(-0.40, 0.30, 0.20),    "r": 0.07, "h": 0.18, "m": 3.5,  "em": 1.06, "eb": Vector3(-1.0, 0.4, 0.7)},
		"hand_r":  {"off": Vector3(-0.58, 0.20, 0.38),    "r": 0.06, "h": 0.12, "m": 1.8,  "em": 1.28, "eb": Vector3(-1.7, 0.6, 1.4)},
		"knee_l":  {"off": Vector3(0.18, -0.38, 0.20),    "r": 0.09, "h": 0.26, "m": 7.0,  "em": 0.88, "eb": Vector3(0.7, 0.6, 0.6)},
		"foot_l":  {"off": Vector3(0.20, -0.78, -0.04),   "r": 0.08, "h": 0.18, "m": 4.0,  "em": 0.74, "eb": Vector3(0.9, 0.3, -0.7)},
		"knee_r":  {"off": Vector3(-0.16, -0.46, -0.06),  "r": 0.09, "h": 0.26, "m": 7.0,  "em": 0.82, "eb": Vector3(-0.8, 0.9, -0.4)},
		"foot_r":  {"off": Vector3(-0.20, -0.82, 0.14),   "r": 0.08, "h": 0.18, "m": 4.0,  "em": 0.70, "eb": Vector3(-1.0, 1.0, 0.5)},
	}

	var pm := PhysicsMaterial.new()
	pm.friction = 0.78
	pm.bounce = 0.08

	for k_v in rb_specs.keys():
		var k: String = String(k_v)
		var sp: Dictionary = rb_specs[k]
		var rb := RigidBody3D.new()
		rb.name = "Ragdoll_" + k
		rb.mass = float(sp["m"])
		rb.collision_layer = 16 # Layer 5: Riders
		rb.collision_mask = LAYER_ENV
		rb.linear_damp = 0.22
		rb.angular_damp = 0.35
		rb.continuous_cd = true
		rb.physics_material_override = pm
		var cs := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = float(sp["r"])
		cap.height = maxf(float(sp["r"]) * 2.1, float(sp["h"]))
		cs.shape = cap
		rb.add_child(cs)
		add_child(rb)
		var off: Vector3 = sp["off"] as Vector3
		rb.global_transform = Transform3D(basis_o, p_base + basis_o * off)
		var mult: float = float(sp["em"])
		var eb: Vector3 = sp["eb"] as Vector3
		var is_core: bool = k == "pelvis" or k == "chest" or k == "head"
		var limb_jitter := Vector3.ZERO if is_core else Vector3(randf_range(-0.6, 0.6), randf_range(-0.4, 0.7), randf_range(-0.6, 0.6))
		rb.linear_velocity = inherit_vel + eject_impulse * mult + basis_o * (eb + limb_jitter)
		var flail_scale: float = 0.55 if is_core else 1.55
		var local_flail: Vector3 = (
			bike_left * randf_range(-1.6, 2.4) * flail_scale
			+ bike_up * (base_yaw + randf_range(-2.0, 2.0) * flail_scale)
			+ bike_fwd * (base_roll + randf_range(-2.4, 2.4) * flail_scale)
		)
		rb.angular_velocity = bike_left * (pitch_omega * (1.0 if is_core else randf_range(0.75, 1.45))) + local_flail
		_bodies[k] = rb

	var links := [
		["pelvis", "chest", 0.78],
		["chest", "head", 0.72],
		["chest", "elbow_l", 1.28],
		["elbow_l", "hand_l", 1.52],
		["chest", "elbow_r", 1.28],
		["elbow_r", "hand_r", 1.52],
		["pelvis", "knee_l", 1.05],
		["knee_l", "foot_l", 1.55],
		["pelvis", "knee_r", 1.05],
		["knee_r", "foot_r", 1.55],
	]
	for lnk in links:
		var a_b: RigidBody3D = _bodies[lnk[0]]
		var b_b: RigidBody3D = _bodies[lnk[1]]
		var lim: float = float(lnk[2])
		var j := Generic6DOFJoint3D.new()
		var mid: Vector3 = (a_b.global_position + b_b.global_position) * 0.5
		add_child(j)
		j.global_position = mid
		j.node_a = j.get_path_to(a_b)
		j.node_b = j.get_path_to(b_b)
		j.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, -lim)
		j.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, lim)
		j.set_param_y(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, -lim)
		j.set_param_y(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, lim)
		j.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, -lim)
		j.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, lim)
		_joints.append(j)

func _cache_bones(skel: Skeleton3D) -> void:
	_b.clear()
	_rest_q.clear()
	if not is_instance_valid(skel):
		return
	var names := [
		"Root", "pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "head",
		"upperarm_l", "lowerarm_l", "hand_l",
		"upperarm_r", "lowerarm_r", "hand_r",
		"thigh_l", "calf_l", "foot_l",
		"thigh_r", "calf_r", "foot_r",
	]
	for nm in names:
		var idx: int = skel.find_bone(nm)
		if idx >= 0:
			_b[nm] = idx
			_rest_q[nm] = skel.get_bone_rest(idx).basis.get_rotation_quaternion()

func stop_ragdoll() -> void:
	active = false
	for j in _joints:
		if is_instance_valid(j):
			if j.get_parent() == self:
				remove_child(j)
			j.queue_free()
	_joints.clear()
	for k in _bodies.keys():
		var rb: Node = _bodies[k]
		if is_instance_valid(rb):
			if rb.get_parent() == self:
				remove_child(rb)
			rb.queue_free()
	_bodies.clear()
	_holder = null
	_target_skel = null
	_b.clear()
	_rest_q.clear()
	_settle_time = 0.0

func is_settled() -> bool:
	return active and (_settle_time >= 1.2 or _elapsed >= 5.0)

func get_body_count() -> int:
	return _bodies.size()

func get_pelvis_world_pos() -> Vector3:
	if _bodies.has("pelvis") and is_instance_valid(_bodies["pelvis"]):
		return (_bodies["pelvis"] as RigidBody3D).global_position
	return start_pelvis_pos

func get_telemetry() -> Dictionary:
	var disp: float = get_pelvis_world_pos().distance_to(start_pelvis_pos)
	return {
		"active": active,
		"body_count": _bodies.size(),
		"displacement_m": snappedf(disp, 0.001),
		"nan_count": _nan_count,
		"elapsed_s": snappedf(_elapsed, 0.01),
		"settled": is_settled(),
	}

func _aim_bone_toward(skel: Skeleton3D, bone_nm: String, target_skel_pos: Vector3, blend_w: float) -> void:
	var idx: int = int(_b.get(bone_nm, -1))
	if idx < 0:
		return
	var p_idx: int = skel.get_bone_parent(idx)
	var parent_g: Transform3D = skel.get_bone_global_pose(p_idx) if p_idx >= 0 else Transform3D.IDENTITY
	var cur_g: Transform3D = parent_g * Transform3D(Basis(skel.get_bone_pose_rotation(idx)), skel.get_bone_rest(idx).origin)
	var to_t: Vector3 = target_skel_pos - cur_g.origin
	if to_t.length() < 0.02:
		return
	var cur_y: Vector3 = cur_g.basis.y.normalized()
	var tgt_y: Vector3 = to_t.normalized()
	var q_d: Quaternion = TwoBoneIK._safe_from_to(cur_y, tgt_y)
	var new_b: Basis = Basis(q_d) * cur_g.basis
	var local_q: Quaternion = (parent_g.basis.inverse() * new_b).get_rotation_quaternion()
	var old_q: Quaternion = skel.get_bone_pose_rotation(idx)
	skel.set_bone_pose_rotation(idx, old_q.slerp(local_q, blend_w))

func _physics_process(delta: float) -> void:
	if not active or not _bodies.has("pelvis"):
		return
	if not is_instance_valid(_holder) or not is_instance_valid(_target_skel):
		stop_ragdoll()
		return
	var pel: RigidBody3D = _bodies["pelvis"]
	if not is_instance_valid(pel):
		return
	_elapsed += delta
	if not pel.global_position.is_finite():
		_nan_count += 1
		return
	if pel.linear_velocity.length() < 0.45:
		_settle_time += delta
	else:
		_settle_time = 0.0

	var pel_b: Basis = pel.global_transform.basis.orthonormalized()
	_holder.global_transform = Transform3D(pel_b, pel.global_position - pel_b * Vector3(0.0, PELVIS_REST_Y, 0.0))

	# Convert all 11 live Jolt body world positions into Skeleton3D space!
	var skel_inv: Transform3D = _target_skel.global_transform.affine_inverse()
	for nm_v in _b.keys():
		var nm: String = String(nm_v)
		_target_skel.set_bone_pose_rotation(int(_b[nm]), _rest_q[nm] as Quaternion)

	var chest_l: Vector3 = skel_inv * (_bodies["chest"] as RigidBody3D).global_position
	var head_l: Vector3 = skel_inv * (_bodies["head"] as RigidBody3D).global_position
	var elb_l: Vector3 = skel_inv * (_bodies["elbow_l"] as RigidBody3D).global_position
	var hnd_l: Vector3 = skel_inv * (_bodies["hand_l"] as RigidBody3D).global_position
	var elb_r: Vector3 = skel_inv * (_bodies["elbow_r"] as RigidBody3D).global_position
	var hnd_r: Vector3 = skel_inv * (_bodies["hand_r"] as RigidBody3D).global_position
	var kne_l: Vector3 = skel_inv * (_bodies["knee_l"] as RigidBody3D).global_position
	var fot_l: Vector3 = skel_inv * (_bodies["foot_l"] as RigidBody3D).global_position
	var kne_r: Vector3 = skel_inv * (_bodies["knee_r"] as RigidBody3D).global_position
	var fot_r: Vector3 = skel_inv * (_bodies["foot_r"] as RigidBody3D).global_position

	# Natural bending spine & neck/head tracking chest & head bodies
	_aim_bone_toward(_target_skel, "spine_01", chest_l, 0.45)
	_aim_bone_toward(_target_skel, "spine_02", chest_l, 0.65)
	_aim_bone_toward(_target_skel, "neck_01", head_l, 0.55)
	_aim_bone_toward(_target_skel, "head", head_l, 0.75)

	# Drive ALL 4 limbs directly from live tumbling Jolt bodies via TwoBoneIK!
	TwoBoneIK.solve_limb(_target_skel, int(_b.get("upperarm_l", -1)), int(_b.get("lowerarm_l", -1)), int(_b.get("hand_l", -1)), hnd_l, elb_l, Vector3.ZERO, Vector3.UP, 1.0)
	TwoBoneIK.solve_limb(_target_skel, int(_b.get("upperarm_r", -1)), int(_b.get("lowerarm_r", -1)), int(_b.get("hand_r", -1)), hnd_r, elb_r, Vector3.ZERO, Vector3.UP, 1.0)
	TwoBoneIK.solve_limb(_target_skel, int(_b.get("thigh_l", -1)), int(_b.get("calf_l", -1)), int(_b.get("foot_l", -1)), fot_l, kne_l, Vector3.ZERO, Vector3.UP, 1.0)
	TwoBoneIK.solve_limb(_target_skel, int(_b.get("thigh_r", -1)), int(_b.get("calf_r", -1)), int(_b.get("foot_r", -1)), fot_r, kne_r, Vector3.ZERO, Vector3.UP, 1.0)
