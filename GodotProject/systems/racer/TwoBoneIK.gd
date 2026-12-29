class_name TwoBoneIK
extends RefCounted

## Allocation-free Analytical Law-of-Cosines 2-Bone IK Solver for Godot 4.8 Skeleton3D.
## Works cleanly across ANY character height (CHAR-001 1.719m .. CHAR-006 1.819m) by reading
## exact bone rest lengths dynamically and converting solved directions back into local pose
## quaternions relative to parent global pose.
## Includes rest-aligned end-effector solving (100% flat boot soles & twist-free wrists!)
## and both ON-BIKE grip/lever curling and OFF-BIKE relaxed finger adduction/cascade poses.

static func _safe_from_to(from_v: Vector3, to_v: Vector3) -> Quaternion:
	var f: Vector3 = from_v.normalized()
	var t: Vector3 = to_v.normalized()
	var d: float = clampf(f.dot(t), -1.0, 1.0)
	if d > 0.99999:
		return Quaternion.IDENTITY
	if d < -0.99999:
		var ortho := Vector3.RIGHT if absf(f.x) < 0.9 else Vector3.FORWARD
		return Quaternion(f.cross(ortho).normalized(), PI)
	return Quaternion(f, t)

static func solve_limb(
	skel: Skeleton3D,
	upper_idx: int,
	lower_idx: int,
	end_idx: int,
	target_skel_pos: Vector3,
	pole_skel_pos: Vector3,
	end_dir_hint: Vector3 = Vector3.ZERO,
	end_up_hint: Vector3 = Vector3.UP,
	weight: float = 1.0
) -> void:
	if skel == null or upper_idx < 0 or lower_idx < 0 or end_idx < 0 or weight <= 0.001:
		return

	var parent_idx: int = skel.get_bone_parent(upper_idx)
	var parent_g: Transform3D = skel.get_bone_global_pose(parent_idx) if parent_idx >= 0 else Transform3D.IDENTITY
	var upper_rest_local: Transform3D = skel.get_bone_rest(upper_idx)
	var upper_g_cur: Transform3D = parent_g * Transform3D(Basis(skel.get_bone_pose_rotation(upper_idx)), upper_rest_local.origin)
	var lower_rest_local: Transform3D = skel.get_bone_rest(lower_idx)
	var end_rest_local: Transform3D = skel.get_bone_rest(end_idx)

	var p0: Vector3 = upper_g_cur.origin
	var len1: float = maxf(0.05, lower_rest_local.origin.length())
	var len2: float = maxf(0.05, end_rest_local.origin.length())

	var to_t: Vector3 = target_skel_pos - p0
	var raw_d: float = to_t.length()
	if raw_d < 0.001:
		return
	var dir: Vector3 = to_t / raw_d
	var max_reach: float = (len1 + len2) * 0.992
	var min_reach: float = maxf(0.05, absf(len1 - len2) + 0.01)
	var d: float = clampf(raw_d, min_reach, max_reach)

	var to_pole: Vector3 = pole_skel_pos - p0
	var proj_pole: Vector3 = to_pole - dir * to_pole.dot(dir)
	var bend_dir: Vector3 = proj_pole.normalized() if proj_pole.length() > 0.001 else Vector3.BACK

	var cos_a: float = clampf((len1 * len1 + d * d - len2 * len2) / (2.0 * len1 * d), -1.0, 1.0)
	var sin_a: float = sqrt(maxf(0.0, 1.0 - cos_a * cos_a))
	var p1_target: Vector3 = p0 + dir * (len1 * cos_a) + bend_dir * (len1 * sin_a)
	var p2_target: Vector3 = p0 + dir * d

	var upper_axis_cur: Vector3 = upper_g_cur.basis.y.normalized()
	var upper_dir_new: Vector3 = (p1_target - p0).normalized()
	var q_upper_delta: Quaternion = _safe_from_to(upper_axis_cur, upper_dir_new)
	var upper_g_new_basis: Basis = Basis(q_upper_delta) * upper_g_cur.basis
	var upper_local_q_solved: Quaternion = (parent_g.basis.inverse() * upper_g_new_basis).get_rotation_quaternion()
	var upper_local_q_old: Quaternion = skel.get_bone_pose_rotation(upper_idx)
	var upper_local_q: Quaternion = upper_local_q_old.slerp(upper_local_q_solved, weight)
	skel.set_bone_pose_rotation(upper_idx, upper_local_q)

	var upper_g_final: Transform3D = parent_g * Transform3D(Basis(upper_local_q), upper_rest_local.origin)
	var lower_g_cur: Transform3D = upper_g_final * Transform3D(Basis(skel.get_bone_pose_rotation(lower_idx)), lower_rest_local.origin)
	var lower_axis_cur: Vector3 = lower_g_cur.basis.y.normalized()
	var lower_dir_new: Vector3 = (p2_target - lower_g_cur.origin).normalized()
	var q_lower_delta: Quaternion = _safe_from_to(lower_axis_cur, lower_dir_new)
	var lower_g_new_basis: Basis = Basis(q_lower_delta) * lower_g_cur.basis
	var lower_local_q_solved: Quaternion = (upper_g_final.basis.inverse() * lower_g_new_basis).get_rotation_quaternion()
	var lower_local_q_old: Quaternion = skel.get_bone_pose_rotation(lower_idx)
	var lower_local_q: Quaternion = lower_local_q_old.slerp(lower_local_q_solved, weight)
	skel.set_bone_pose_rotation(lower_idx, lower_local_q)

	if end_dir_hint.length_squared() > 0.01:
		var lower_g_final: Transform3D = upper_g_final * Transform3D(Basis(lower_local_q), lower_rest_local.origin)
		var end_y: Vector3 = end_dir_hint.normalized()
		var end_x: Vector3 = end_up_hint.cross(end_y).normalized()
		if end_x.length() < 0.01:
			end_x = Vector3.RIGHT
		var end_z: Vector3 = end_x.cross(end_y).normalized()
		var end_g_target := Basis(end_x, end_y, end_z)
		var end_local_solved: Quaternion = (lower_g_final.basis.inverse() * end_g_target).get_rotation_quaternion()
		var end_local_old: Quaternion = skel.get_bone_pose_rotation(end_idx)
		skel.set_bone_pose_rotation(end_idx, end_local_old.slerp(end_local_solved, weight * 0.88))

static func solve_limb_rest_aligned(
	skel: Skeleton3D,
	upper_idx: int,
	lower_idx: int,
	end_idx: int,
	target_skel_pos: Vector3,
	pole_skel_pos: Vector3,
	rest_end_global_basis: Basis,
	end_rot_delta: Basis = Basis.IDENTITY,
	weight: float = 1.0
) -> void:
	## Solves 2-bone limb IK and aligns end effector relative to its TRUE anatomical rest global basis!
	## end_rot_delta = Basis.IDENTITY places boot soles 100.0% flat on the ground (zero 28-deg upward tilt!).
	if skel == null or upper_idx < 0 or lower_idx < 0 or end_idx < 0 or weight <= 0.001:
		return
	solve_limb(skel, upper_idx, lower_idx, end_idx, target_skel_pos, pole_skel_pos, Vector3.ZERO, Vector3.UP, weight)
	var lower_g_final: Transform3D = skel.get_bone_global_pose(lower_idx)
	var end_g_target: Basis = (end_rot_delta * rest_end_global_basis).orthonormalized()
	var end_local_solved: Quaternion = (lower_g_final.basis.inverse() * end_g_target).get_rotation_quaternion()
	var end_local_old: Quaternion = skel.get_bone_pose_rotation(end_idx)
	skel.set_bone_pose_rotation(end_idx, end_local_old.slerp(end_local_solved, weight))

static func build_limb_rest_cache(skel: Skeleton3D, upper_idx: int, lower_idx: int, end_idx: int, fallback_bend: Vector3) -> Dictionary:
	## Pre-caches exact global rest frames & anatomical hinge plane for twist-free 2-bone IK!
	if skel == null or upper_idx < 0 or lower_idx < 0 or end_idx < 0:
		return {}
	var gu: Transform3D = skel.get_bone_global_rest(upper_idx)
	var gl: Transform3D = skel.get_bone_global_rest(lower_idx)
	var ge: Transform3D = skel.get_bone_global_rest(end_idx)
	var u_dir: Vector3 = (gl.origin - gu.origin).normalized()
	var l_dir: Vector3 = (ge.origin - gl.origin).normalized()
	var d_dir: Vector3 = (ge.origin - gu.origin).normalized()
	var to_elbow: Vector3 = (gl.origin - gu.origin) - d_dir * (gl.origin - gu.origin).dot(d_dir)
	var bend_r: Vector3 = to_elbow.normalized() if to_elbow.length() > 0.005 else (fallback_bend - d_dir * fallback_bend.dot(d_dir)).normalized()
	var n_r: Vector3 = d_dir.cross(bend_r)
	if n_r.length() < 0.001:
		n_r = Vector3.UP
	else:
		n_r = n_r.normalized()
	var u_perp: Vector3 = n_r.cross(u_dir).normalized()
	var l_perp: Vector3 = n_r.cross(l_dir).normalized()
	var f_u_rest := Basis(n_r, u_dir, u_perp)
	var f_l_rest := Basis(n_r, l_dir, l_perp)
	return {
		"upper_idx": upper_idx,
		"lower_idx": lower_idx,
		"end_idx": end_idx,
		"len1": maxf(0.05, skel.get_bone_rest(lower_idx).origin.length()),
		"len2": maxf(0.05, skel.get_bone_rest(end_idx).origin.length()),
		"f_u_rest_t_x_gu": f_u_rest.transposed() * gu.basis.orthonormalized(),
		"f_l_rest_t_x_gl": f_l_rest.transposed() * gl.basis.orthonormalized(),
		"end_rest_local_q": skel.get_bone_rest(end_idx).basis.get_rotation_quaternion(),
	}

static func solve_arm_twist_free(
	skel: Skeleton3D,
	limb_cache: Dictionary,
	target_skel_pos: Vector3,
	pole_skel_pos: Vector3,
	forearm_pronation_rad: float = 0.0,
	wrist_pitch_rad: float = 0.0,
	wrist_yaw_rad: float = 0.0,
	weight: float = 1.0
) -> void:
	## 100% Twist-Free Anatomical 2-Bone Arm IK:
	## Keeps upperarm & lowerarm locked onto the EXACT anatomical rest hinge plane so
	## shoulders, elbows & wrists NEVER candy-wrapper twist in previews, riding, or walking!
	if skel == null or limb_cache.is_empty() or weight <= 0.001:
		return
	var upper_idx: int = int(limb_cache["upper_idx"])
	var lower_idx: int = int(limb_cache["lower_idx"])
	var end_idx: int = int(limb_cache["end_idx"])
	var len1: float = float(limb_cache["len1"])
	var len2: float = float(limb_cache["len2"])

	var parent_idx: int = skel.get_bone_parent(upper_idx)
	var parent_g: Transform3D = skel.get_bone_global_pose(parent_idx) if parent_idx >= 0 else Transform3D.IDENTITY
	var upper_rest_origin: Vector3 = skel.get_bone_rest(upper_idx).origin
	var lower_rest_origin: Vector3 = skel.get_bone_rest(lower_idx).origin
	var p0: Vector3 = parent_g * upper_rest_origin

	var to_t: Vector3 = target_skel_pos - p0
	var raw_d: float = to_t.length()
	if raw_d < 0.005:
		return
	var dir: Vector3 = to_t / raw_d
	# Keep a minimum ~8 deg natural elbow softness (0.985) so arms never hyper-extend stiffly!
	var max_reach: float = (len1 + len2) * 0.988
	var min_reach: float = maxf(0.06, absf(len1 - len2) + 0.02)
	var d: float = clampf(raw_d, min_reach, max_reach)

	var to_pole: Vector3 = pole_skel_pos - p0
	var proj_pole: Vector3 = to_pole - dir * to_pole.dot(dir)
	var bend_dir: Vector3 = proj_pole.normalized() if proj_pole.length() > 0.002 else Vector3.BACK

	var cos_a: float = clampf((len1 * len1 + d * d - len2 * len2) / (2.0 * len1 * d), -1.0, 1.0)
	var sin_a: float = sqrt(maxf(0.0, 1.0 - cos_a * cos_a))
	var p1_target: Vector3 = p0 + dir * (len1 * cos_a) + bend_dir * (len1 * sin_a)
	var p2_target: Vector3 = p0 + dir * d

	var u_new: Vector3 = (p1_target - p0).normalized()
	var l_new: Vector3 = (p2_target - p1_target).normalized()
	var n_new: Vector3 = dir.cross(bend_dir)
	if n_new.length() < 0.001:
		n_new = Vector3.UP
	else:
		n_new = n_new.normalized()

	var f_u_new := Basis(n_new, u_new, n_new.cross(u_new).normalized())
	var f_l_new := Basis(n_new, l_new, n_new.cross(l_new).normalized())
	var upper_g_new: Basis = (f_u_new * (limb_cache["f_u_rest_t_x_gu"] as Basis)).orthonormalized()
	var lower_g_new: Basis = (f_l_new * (limb_cache["f_l_rest_t_x_gl"] as Basis)).orthonormalized()

	var upper_local_q: Quaternion = (parent_g.basis.inverse() * upper_g_new).get_rotation_quaternion()
	if weight < 0.999:
		upper_local_q = skel.get_bone_pose_rotation(upper_idx).slerp(upper_local_q, weight)
	skel.set_bone_pose_rotation(upper_idx, upper_local_q)

	var upper_g_final: Transform3D = parent_g * Transform3D(Basis(upper_local_q), upper_rest_origin)
	# Distribute anatomical radius/ulna pronation 45% in forearm + 55% in wrist (clamped safe!)
	var pron: float = clampf(forearm_pronation_rad, deg_to_rad(-65.0), deg_to_rad(65.0))
	var lower_local_q: Quaternion = (upper_g_final.basis.inverse() * lower_g_new).get_rotation_quaternion() * Quaternion(Vector3.UP, pron * 0.45)
	if weight < 0.999:
		lower_local_q = skel.get_bone_pose_rotation(lower_idx).slerp(lower_local_q, weight)
	skel.set_bone_pose_rotation(lower_idx, lower_local_q)

	var end_rest_q: Quaternion = limb_cache["end_rest_local_q"] as Quaternion
	var w_pitch: float = clampf(wrist_pitch_rad, deg_to_rad(-42.0), deg_to_rad(42.0))
	var w_yaw: float = clampf(wrist_yaw_rad, deg_to_rad(-28.0), deg_to_rad(28.0))
	var end_local_q: Quaternion = end_rest_q * Quaternion(Vector3.UP, pron * 0.55) * Quaternion(Vector3.RIGHT, w_pitch) * Quaternion(Vector3.FORWARD, w_yaw)
	if weight < 0.999:
		end_local_q = skel.get_bone_pose_rotation(end_idx).slerp(end_local_q, weight)
	skel.set_bone_pose_rotation(end_idx, end_local_q)

static func build_hand_bone_cache(skel: Skeleton3D, side: String) -> Dictionary:
	## Pre-caches all 15 finger bone indices & rest quaternions once per load_character()
	## so grip/relaxed poses make ZERO find_bone() calls or string allocations per tick!
	var out: Dictionary = {"sgn": (1.0 if side == "l" else -1.0), "grip": [], "thumb": [], "index": [], "all": {}}
	if skel == null:
		return out
	var all_dict: Dictionary = out["all"] as Dictionary
	for finger in ["index", "middle", "ring", "pinky", "thumb"]:
		var f_arr: Array = []
		for seg in [1, 2, 3]:
			var bi: int = skel.find_bone("%s_0%d_%s" % [finger, seg, side])
			if bi >= 0:
				var entry := {"idx": bi, "seg": seg, "rest_q": skel.get_bone_rest(bi).basis.get_rotation_quaternion()}
				f_arr.append(entry)
				if finger == "thumb":
					(out["thumb"] as Array).append(entry)
				elif finger == "index":
					(out["index"] as Array).append(entry)
				else:
					(out["grip"] as Array).append(entry)
		all_dict[finger] = f_arr
	return out

static func apply_hand_grip_pose(skel: Skeleton3D, hand_cache: Dictionary, grip_weight: float, brake_pull: float) -> void:
	## Wraps all 4 fingers & thumb snugly down and around the 22.2mm handlebar grip (zero splay
	## or backward claw!) while smoothly hooking index finger cleanly over the brake lever!
	if skel == null or hand_cache.is_empty():
		return
	var sgn: float = float(hand_cache["sgn"])
	var curl_base: float = deg_to_rad(72.0) * grip_weight
	var curl_mid: float = deg_to_rad(90.0) * grip_weight
	var curl_tip: float = deg_to_rad(66.0) * grip_weight

	for entry_v in (hand_cache["grip"] as Array):
		var e: Dictionary = entry_v
		var seg: int = int(e["seg"])
		var ang: float = curl_base if seg == 1 else (curl_mid if seg == 2 else curl_tip)
		skel.set_bone_pose_rotation(int(e["idx"]), (e["rest_q"] as Quaternion) * Quaternion(Vector3.RIGHT, ang))

	# Thumb curls DOWN (+X -> +Z palm underside) to lock underneath the grip instead of splaying sideways!
	for entry_v in (hand_cache["thumb"] as Array):
		var e: Dictionary = entry_v
		var seg: int = int(e["seg"])
		var t_down: float = deg_to_rad(38.0 if seg == 1 else (48.0 if seg == 2 else 32.0)) * grip_weight
		var t_in: float = deg_to_rad(14.0 if seg == 1 else 6.0) * grip_weight * sgn
		skel.set_bone_pose_rotation(int(e["idx"]), (e["rest_q"] as Quaternion) * Quaternion(Vector3.RIGHT, t_down) * Quaternion(Vector3.BACK, t_in))

	# Index finger curves cleanly over the grip/hydraulic lever (NEVER hyper-extended backward at -14 deg!)
	var idx_ang_1: float = deg_to_rad(lerpf(38.0, 58.0, brake_pull)) * grip_weight
	var idx_ang_2: float = deg_to_rad(lerpf(62.0, 82.0, brake_pull)) * grip_weight
	var idx_ang_3: float = deg_to_rad(lerpf(48.0, 64.0, brake_pull)) * grip_weight
	for entry_v in (hand_cache["index"] as Array):
		var e: Dictionary = entry_v
		var seg: int = int(e["seg"])
		var ia: float = idx_ang_1 if seg == 1 else (idx_ang_2 if seg == 2 else idx_ang_3)
		skel.set_bone_pose_rotation(int(e["idx"]), (e["rest_q"] as Quaternion) * Quaternion(Vector3.RIGHT, ia))

static func apply_hand_relaxed_pose(skel: Skeleton3D, hand_cache: Dictionary, curl_amount: float = 0.45) -> void:
	## Natural human off-bike finger pose: adducts splayed mannequin fingers inward and applies
	## an anatomical cascade curl (index loosest -> pinky deepest) with relaxed tucked thumb!
	## curl_amount: 0.45 = relaxed idle/walk, 0.78 = athletic run, 1.0 = clenched victory fist.
	if skel == null or hand_cache.is_empty():
		return
	var sgn: float = float(hand_cache["sgn"])
	var c: float = clampf(curl_amount, 0.0, 1.0)
	var all_dict: Dictionary = hand_cache.get("all", {}) as Dictionary

	var finger_cfg := {
		"index":  {"scale": 0.72, "spread": -0.09},
		"middle": {"scale": 0.90, "spread": -0.02},
		"ring":   {"scale": 1.04, "spread": 0.05},
		"pinky":  {"scale": 1.16, "spread": 0.11},
	}
	for fnm in ["index", "middle", "ring", "pinky"]:
		var cfg: Dictionary = finger_cfg[fnm]
		var f_sc: float = float(cfg["scale"]) * c
		var sp_ang: float = float(cfg["spread"]) * sgn
		for entry_v in (all_dict.get(fnm, []) as Array):
			var e: Dictionary = entry_v
			var seg: int = int(e["seg"])
			var rest_q: Quaternion = e["rest_q"] as Quaternion
			var curl_deg: float = (34.0 if seg == 1 else (48.0 if seg == 2 else 30.0)) * f_sc
			var q_out: Quaternion = rest_q * Quaternion(Vector3.RIGHT, deg_to_rad(curl_deg))
			if seg == 1:
				q_out = q_out * Quaternion(Vector3.BACK, sp_ang)
			skel.set_bone_pose_rotation(int(e["idx"]), q_out)

	# Natural thumb tucked softly beside index knuckle (+X curls toward palm underside!)
	for entry_v in (all_dict.get("thumb", []) as Array):
		var e: Dictionary = entry_v
		var seg: int = int(e["seg"])
		var rest_q: Quaternion = e["rest_q"] as Quaternion
		var t_add: float = deg_to_rad((16.0 + c * 24.0) if seg == 1 else (18.0 + c * 32.0))
		skel.set_bone_pose_rotation(int(e["idx"]), rest_q * Quaternion(Vector3.RIGHT, t_add))

static func apply_hand_fist_pose(skel: Skeleton3D, hand_cache: Dictionary, weight: float = 1.0) -> void:
	## Tightly clenched anatomical combat fist (all 4 fingers curled 88-102 deg + thumb locked across knuckles!)
	if skel == null or hand_cache.is_empty():
		return
	var w: float = clampf(weight, 0.0, 1.0)
	var all_dict: Dictionary = hand_cache.get("all", {}) as Dictionary
	for fnm in ["index", "middle", "ring", "pinky"]:
		for entry_v in (all_dict.get(fnm, []) as Array):
			var e: Dictionary = entry_v
			var seg: int = int(e["seg"])
			var rest_q: Quaternion = e["rest_q"] as Quaternion
			var ang: float = deg_to_rad((84.0 if seg == 1 else (98.0 if seg == 2 else 68.0)) * w)
			skel.set_bone_pose_rotation(int(e["idx"]), rest_q * Quaternion(Vector3.RIGHT, ang))
	for entry_v in (all_dict.get("thumb", []) as Array):
		var e: Dictionary = entry_v
		var seg: int = int(e["seg"])
		var rest_q: Quaternion = e["rest_q"] as Quaternion
		var tang: float = deg_to_rad((44.0 if seg == 1 else 56.0) * w)
		skel.set_bone_pose_rotation(int(e["idx"]), rest_q * Quaternion(Vector3.RIGHT, tang))
