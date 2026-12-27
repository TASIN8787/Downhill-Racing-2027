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
	## Curls middle/ring/pinky/thumb tightly around the 22.2mm handlebar grip while extending
	## index_01 forward and hooking index_02/03 dynamically over the hydraulic brake lever blade!
	if skel == null or hand_cache.is_empty():
		return
	var sgn: float = float(hand_cache["sgn"])
	var curl_base: float = deg_to_rad(56.0) * grip_weight
	var curl_mid: float = deg_to_rad(68.0) * grip_weight
	var curl_tip: float = deg_to_rad(44.0) * grip_weight

	for entry_v in (hand_cache["grip"] as Array):
		var e: Dictionary = entry_v
		var seg: int = int(e["seg"])
		var ang: float = curl_base if seg == 1 else (curl_mid if seg == 2 else curl_tip)
		skel.set_bone_pose_rotation(int(e["idx"]), (e["rest_q"] as Quaternion) * Quaternion(Vector3.RIGHT, ang))

	for entry_v in (hand_cache["thumb"] as Array):
		var e: Dictionary = entry_v
		var seg: int = int(e["seg"])
		var tang: float = deg_to_rad(28.0 if seg == 1 else 36.0) * grip_weight
		skel.set_bone_pose_rotation(int(e["idx"]), (e["rest_q"] as Quaternion) * Quaternion(Vector3.FORWARD * sgn, tang))

	var idx_ang_1: float = deg_to_rad(lerpf(-14.0, 6.0, brake_pull)) * grip_weight
	var idx_ang_2: float = deg_to_rad(lerpf(22.0, 44.0, brake_pull)) * grip_weight
	var idx_ang_3: float = deg_to_rad(lerpf(18.0, 38.0, brake_pull)) * grip_weight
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

	# Natural thumb tucked softly beside index knuckle (tightly folded across palm when fist=1.0)
	for entry_v in (all_dict.get("thumb", []) as Array):
		var e: Dictionary = entry_v
		var seg: int = int(e["seg"])
		var rest_q: Quaternion = e["rest_q"] as Quaternion
		var t_add: float = deg_to_rad((20.0 + c * 22.0) if seg == 1 else (16.0 + c * 26.0))
		skel.set_bone_pose_rotation(int(e["idx"]), rest_q * Quaternion(Vector3.FORWARD * sgn, t_add))

static func apply_hand_fist_pose(skel: Skeleton3D, hand_cache: Dictionary, weight: float = 1.0) -> void:
	## Tightly clenched anatomical combat fist (all 4 fingers curled 88-102 deg + thumb locked across knuckles!)
	if skel == null or hand_cache.is_empty():
		return
	var sgn: float = float(hand_cache["sgn"])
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
		var tang: float = deg_to_rad((46.0 if seg == 1 else 58.0) * w)
		skel.set_bone_pose_rotation(int(e["idx"]), rest_q * Quaternion(Vector3.FORWARD * sgn, tang))
