class_name RaceAudienceSystem
extends RefCounted

## Procedural 2026 UCI Downhill World Cup Race Audience & Trackside Atmosphere System.
## Builds lean GPU-instanced MultiMeshInstance3D layers for Intel Iris Xe (OpenGL 3.3):
##   - Cheering, jumping, arm-waving spectator crowds (~280-340 fans, 1 draw call!)
##   - Grounded soft AO contact shadow discs under every fan (1 draw call!)
##   - Fluttering curved feather flags (2 draw calls: poles + wind-rippled cloth!)
##   - Team paddock pop-up tents (2 draw calls: aluminum frames + pitched canopies!)
##   - Angled sponsor A-frame boards (1 draw call!)
##   - Downhill course tape with wooden/plastic stakes (2 draw calls!)
##
## Public API:
##   RaceAudienceSystem.populate_map(map_root, track_data, wp_positions, map_id, finish_info, accent_color) -> Dictionary
##   RaceAudienceSystem.resnap_to_ground(map_root, world_3d) -> int

const TGU := preload("res://systems/world/TrackGeoUtil.gd")
const CROWD_SHADER_PATH: String = "res://shaders/crowd_cheer.gdshader"
const FLAG_SHADER_PATH: String = "res://shaders/race_flag_wind.gdshader"

const AUDIENCE_NODE_NAME: String = "RaceAudience"
const RAY_MASK_GROUND: int = 3 # Layer 1 (Road) | Layer 2 (Terrain)

const MAP_PROFILES: Dictionary = {
	"MAP-ARG-01": {"start": 56, "pocket": 32, "finish": 180, "start_flag_pairs": 4, "pocket_flag_pairs": 2, "fin_flag_pairs": 9, "fin_tent_pairs": 2, "fin_board_pairs": 8},
	"MAP-BGD-02": {"start": 42, "pocket": 26, "finish": 145, "start_flag_pairs": 3, "pocket_flag_pairs": 2, "fin_flag_pairs": 7, "fin_tent_pairs": 2, "fin_board_pairs": 6},
	"MAP-BRA-03": {"start": 60, "pocket": 36, "finish": 192, "start_flag_pairs": 4, "pocket_flag_pairs": 3, "fin_flag_pairs": 10, "fin_tent_pairs": 3, "fin_board_pairs": 8},
	"MAP-IND-04": {"start": 38, "pocket": 24, "finish": 140, "start_flag_pairs": 3, "pocket_flag_pairs": 1, "fin_flag_pairs": 6, "fin_tent_pairs": 1, "fin_board_pairs": 6},
	"MAP-ITA-05": {"start": 54, "pocket": 34, "finish": 186, "start_flag_pairs": 4, "pocket_flag_pairs": 2, "fin_flag_pairs": 9, "fin_tent_pairs": 2, "fin_board_pairs": 7},
	"MAP-ENG-06": {"start": 46, "pocket": 28, "finish": 158, "start_flag_pairs": 3, "pocket_flag_pairs": 2, "fin_flag_pairs": 8, "fin_tent_pairs": 2, "fin_board_pairs": 7},
}
const DEFAULT_PROFILE: Dictionary = {
	"start": 48, "pocket": 30, "finish": 160,
	"start_flag_pairs": 4, "pocket_flag_pairs": 2,
	"fin_flag_pairs": 8, "fin_tent_pairs": 2, "fin_board_pairs": 7,
}

# Cached procedural assets so switching maps is instantaneous
static var _spectator_mesh: ArrayMesh
static var _shadow_disc_mesh: ArrayMesh
static var _flag_pole_mesh: ArrayMesh
static var _flag_cloth_mesh: ArrayMesh
static var _tent_frame_mesh: ArrayMesh
static var _tent_canopy_mesh: ArrayMesh
static var _sponsor_board_mesh: ArrayMesh
static var _tape_strip_mesh: ArrayMesh
static var _tape_stakes_mesh: ArrayMesh
static var _banner_pole_mesh: ArrayMesh
static var _banner_cloth_mesh: ArrayMesh

static var _crowd_mat: ShaderMaterial
static var _shadow_mat: ShaderMaterial
static var _flag_pole_mat: StandardMaterial3D
static var _flag_cloth_mat: ShaderMaterial
static var _tent_frame_mat: StandardMaterial3D
static var _tent_canopy_mat: StandardMaterial3D
static var _sponsor_mat: StandardMaterial3D
static var _tape_strip_mat: StandardMaterial3D
static var _tape_stake_mat: StandardMaterial3D

static func populate_map(
	map_root: Node3D,
	track_data: Dictionary,
	wp_positions: Array[Vector3],
	map_id: String,
	finish_info: Dictionary,
	accent_color: Color,
	checkpoint_fracs: PackedFloat32Array = PackedFloat32Array()
) -> Dictionary:
	if map_root == null or track_data.is_empty():
		return {"spectators": 0, "flags": 0, "tents": 0, "tape_segments": 0}

	var prev: Node = map_root.get_node_or_null(AUDIENCE_NODE_NAME)
	if prev != null:
		map_root.remove_child(prev)
		prev.queue_free()

	_ensure_assets()

	var wps: Array = track_data.get("waypoints", [])
	if wps.is_empty():
		return {"spectators": 0, "flags": 0, "tents": 0, "tape_segments": 0}

	var profile: Dictionary = MAP_PROFILES.get(map_id, DEFAULT_PROFILE)
	var target_start_fans: int = int(profile["start"])
	var target_pocket_fans: int = int(profile["pocket"])
	var target_fin_fans: int = int(profile["finish"])
	var start_flag_pairs: int = int(profile["start_flag_pairs"])
	var pocket_flag_pairs: int = int(profile["pocket_flag_pairs"])
	var fin_flag_pairs: int = int(profile["fin_flag_pairs"])
	var fin_tent_pairs: int = int(profile["fin_tent_pairs"])
	var fin_board_pairs: int = int(profile["fin_board_pairs"])

	var map_accent: Color = accent_color
	var accent_hex: String = String(track_data.get("accent_hex", ""))
	if map_accent.a <= 0.01 and not accent_hex.is_empty():
		map_accent = Color.html(accent_hex)

	var rng := RandomNumberGenerator.new()
	rng.seed = absi(map_id.hash()) + 2027

	var spec_xforms: Array[Transform3D] = []
	var spec_custom: Array[Color] = []
	var shadow_xforms: Array[Transform3D] = []

	var mid_spec_xforms: Array[Transform3D] = []
	var mid_spec_custom: Array[Color] = []
	var mid_shadow_xforms: Array[Transform3D] = []

	var fin_spec_xforms: Array[Transform3D] = []
	var fin_spec_custom: Array[Color] = []
	var fin_shadow_xforms: Array[Transform3D] = []

	var flag_xforms: Array[Transform3D] = []
	var flag_colors: Array[Color] = []
	var flag_custom: Array[Color] = []
	var fin_flag_xforms: Array[Transform3D] = []
	var fin_flag_colors: Array[Color] = []
	var fin_flag_custom: Array[Color] = []

	var tent_xforms: Array[Transform3D] = []
	var tent_colors: Array[Color] = []
	var fin_tent_xforms: Array[Transform3D] = []
	var fin_tent_colors: Array[Color] = []

	var board_xforms: Array[Transform3D] = []
	var board_colors: Array[Color] = []

	var tape_xforms: Array[Transform3D] = []
	var fin_tape_xforms: Array[Transform3D] = []

	var cp_spec_xforms: Array[Transform3D] = []
	var cp_spec_custom: Array[Color] = []
	var cp_shadow_xforms: Array[Transform3D] = []
	var big_banner_xforms: Array[Transform3D] = []
	var big_banner_colors: Array[Color] = []
	var big_banner_custom: Array[Color] = []

	# Palette variations derived from track accent + grounded UCI motorsport hues
	var flag_palette: Array[Color] = [
		map_accent,
		Color(0.94, 0.95, 0.97, 1.0),
		Color(0.11, 0.16, 0.25, 1.0),
		Color(0.84, 0.17, 0.17, 1.0),
		Color(0.92, 0.56, 0.12, 1.0),
	]
	var tent_palette: Array[Color] = [
		Color(0.13, 0.18, 0.28, 1.0),
		Color(0.88, 0.89, 0.91, 1.0),
		Color(0.68, 0.14, 0.14, 1.0),
		Color(0.76, 0.42, 0.12, 1.0),
	]
	var board_palette: Array[Color] = [
		map_accent,
		Color(0.10, 0.14, 0.22, 1.0),
		Color(0.86, 0.15, 0.16, 1.0),
		Color(0.93, 0.94, 0.95, 1.0),
	]

	var wp_count: int = wps.size()

	# =========================================================================
	# ZONE 1: START GATE CHUTE (wp 1 .. 14)
	# Organic per-map fan count, continuous course tape every 1 waypoint
	# =========================================================================
	var start_end: int = mini(14, wp_count - 1)
	var start_spec_count: int = 0
	for wi in range(1, start_end + 1):
		var pose: Dictionary = TGU.get_waypoint_pose(track_data, wi)
		var pos: Vector3 = pose["pos"]
		var fwd: Vector3 = _flat_dir(pose["fwd"])
		var rgt: Vector3 = _flat_dir(pose["right"])
		var half_w: float = float(pose["width_m"]) * 0.5

		for side_i in range(2):
			var side_sign: float = -1.0 if side_i == 0 else 1.0
			# Continuous course tape stepping every 1 waypoint along outer lip
			if wi < start_end:
				var tape_pos: Vector3 = pos + rgt * (side_sign * (half_w + 1.95))
				var face_dir: Vector3 = -rgt * side_sign
				tape_xforms.append(_make_oriented_xf(tape_pos, fwd, face_dir, 1.0))

			# Two to three rows of cheering spectators behind the tape
			if start_spec_count < target_start_fans:
				var max_rows: int = 3 if (target_start_fans > 56 and wi % 3 == 1) else 2
				for row in range(max_rows):
					if start_spec_count >= target_start_fans:
						break
					var lateral: float = half_w + 2.55 + float(row) * 1.35 + rng.randf_range(-0.18, 0.25)
					var along: float = rng.randf_range(-1.1, 1.1)
					var s_pos: Vector3 = pos + rgt * (side_sign * lateral) + fwd * along
					var to_track: Vector3 = -rgt * side_sign
					var yaw_jit: float = rng.randf_range(-0.28, 0.28)
					var basis: Basis = _basis_facing_plus_z(to_track.rotated(Vector3.UP, yaw_jit))
					spec_xforms.append(Transform3D(basis, s_pos))
					shadow_xforms.append(Transform3D(Basis.IDENTITY, s_pos + Vector3(0.0, 0.025, 0.0)))
					spec_custom.append(Color(
						rng.randf_range(0.0, TAU),
						rng.randf_range(0.45, 1.0),
						rng.randf(),
						rng.randf_range(0.90, 1.12)
					))
					start_spec_count += 1

	# Start chute feather flags (varied per map)
	var start_flag_indices: Array[int] = []
	if start_flag_pairs >= 4:
		start_flag_indices = [1, 5, 9, 13]
	else:
		start_flag_indices = [2, 7, 12]
	for f_idx in start_flag_indices:
		var wi_f: int = clampi(f_idx, 0, wp_count - 1)
		var pf: Dictionary = TGU.get_waypoint_pose(track_data, wi_f)
		var pos_f: Vector3 = pf["pos"]
		var fwd_f: Vector3 = _flat_dir(pf["fwd"])
		var rgt_f: Vector3 = _flat_dir(pf["right"])
		var hw_f: float = float(pf["width_m"]) * 0.5
		for side_i in range(2):
			var side_sign: float = -1.0 if side_i == 0 else 1.0
			var f_pos: Vector3 = pos_f + rgt_f * (side_sign * (hw_f + 2.35))
			var f_yaw: float = atan2(fwd_f.x, fwd_f.z) + (0.28 if side_sign > 0.0 else -0.28)
			flag_xforms.append(Transform3D(Basis(Vector3.UP, f_yaw), f_pos))
			flag_colors.append(flag_palette[(f_idx + side_i) % flag_palette.size()])
			flag_custom.append(Color(rng.randf_range(0.0, TAU), 1.0, rng.randf(), 1.0))

	# 2 Start staging team paddock tents + giant championship banners flanking the Start Platform
	var p_st: Dictionary = TGU.get_waypoint_pose(track_data, mini(3, wp_count - 1))
	var st_pos: Vector3 = p_st["pos"]
	var st_fwd: Vector3 = _flat_dir(p_st["fwd"])
	var st_rgt: Vector3 = _flat_dir(p_st["right"])
	var st_hw: float = float(p_st["width_m"]) * 0.5
	for side_i in range(2):
		var side_sign: float = -1.0 if side_i == 0 else 1.0
		var t_pos: Vector3 = st_pos + st_rgt * (side_sign * (st_hw + 7.2)) - st_fwd * 2.5
		var t_basis: Basis = _basis_facing_plus_z(-st_rgt * side_sign)
		tent_xforms.append(Transform3D(t_basis, t_pos))
		tent_colors.append(tent_palette[side_i % tent_palette.size()])
		for b_off in [-4.0, 9.0]:
			var bp_s: Vector3 = st_pos + st_rgt * (side_sign * (st_hw + 3.2)) + st_fwd * b_off
			big_banner_xforms.append(Transform3D(Basis(Vector3.UP, atan2(st_fwd.x, st_fwd.z) + (0.15 * side_sign)), bp_s))
			big_banner_colors.append(flag_palette[(side_i + (0 if b_off < 0.0 else 3)) % flag_palette.size()])
			big_banner_custom.append(Color(rng.randf_range(0.0, TAU), 1.0, rng.randf(), 1.0))

	# =========================================================================
	# ZONE 2: MID-TRACK SPECTATOR POCKETS (bridge + up to 2 ramp waypoints)
	# Organic per-map fan count, flags & continuous tape per pocket
	# =========================================================================
	var pocket_indices: Array[int] = _choose_mid_pocket_indices(track_data, wp_positions, wp_count)
	var pocket_flag_offsets: Array[int] = [-3, 3]
	if pocket_flag_pairs == 1:
		pocket_flag_offsets = [0]
	elif pocket_flag_pairs >= 3:
		pocket_flag_offsets = [-4, 0, 4]

	for p_i in range(pocket_indices.size()):
		var center_wi: int = pocket_indices[p_i]
		var win_start: int = maxi(18, center_wi - 4)
		var win_end: int = mini(wp_count - 18, center_wi + 4)
		var pocket_fans: int = 0
		for wi in range(win_start, win_end + 1):
			var pose: Dictionary = TGU.get_waypoint_pose(track_data, wi)
			var pos: Vector3 = pose["pos"]
			var fwd: Vector3 = _flat_dir(pose["fwd"])
			var rgt: Vector3 = _flat_dir(pose["right"])
			var half_w: float = float(pose["width_m"]) * 0.5

			for side_i in range(2):
				var side_sign: float = -1.0 if side_i == 0 else 1.0
				if wi % 2 == 0:
					var tape_pos: Vector3 = pos + rgt * (side_sign * (half_w + 2.1))
					tape_xforms.append(_make_oriented_xf(tape_pos, fwd, -rgt * side_sign, 1.0))

				if pocket_fans < target_pocket_fans:
					var dist_from_center: int = absi(wi - center_wi)
					var count_here: int = 3 if dist_from_center <= 1 else (2 if dist_from_center <= 3 else 1)
					for c in range(count_here):
						if pocket_fans >= target_pocket_fans:
							break
						var lateral: float = half_w + 2.65 + float(c) * 1.15 + rng.randf_range(-0.15, 0.35)
						var along: float = rng.randf_range(-1.3, 1.3)
						var s_pos: Vector3 = pos + rgt * (side_sign * lateral) + fwd * along
						var to_track: Vector3 = -rgt * side_sign
						var basis: Basis = _basis_facing_plus_z(to_track.rotated(Vector3.UP, rng.randf_range(-0.35, 0.35)))
						mid_spec_xforms.append(Transform3D(basis, s_pos))
						mid_shadow_xforms.append(Transform3D(Basis.IDENTITY, s_pos + Vector3(0.0, 0.025, 0.0)))
						mid_spec_custom.append(Color(
							rng.randf_range(0.0, TAU),
							rng.randf_range(0.55, 1.0),
							rng.randf(),
							rng.randf_range(0.89, 1.13)
						))
						pocket_fans += 1

		# Feather flags + giant banner pair per pocket
		for f_off_i in range(pocket_flag_offsets.size()):
			var wi_pf: int = clampi(center_wi + pocket_flag_offsets[f_off_i], 0, wp_count - 1)
			var pf: Dictionary = TGU.get_waypoint_pose(track_data, wi_pf)
			var pf_pos: Vector3 = pf["pos"]
			var pf_fwd: Vector3 = _flat_dir(pf["fwd"])
			var pf_rgt: Vector3 = _flat_dir(pf["right"])
			var pf_hw: float = float(pf["width_m"]) * 0.5
			for side_i in range(2):
				var side_sign: float = -1.0 if side_i == 0 else 1.0
				var f_pos: Vector3 = pf_pos + pf_rgt * (side_sign * (pf_hw + 2.6))
				var f_yaw: float = atan2(pf_fwd.x, pf_fwd.z) + rng.randf_range(-0.35, 0.35)
				flag_xforms.append(Transform3D(Basis(Vector3.UP, f_yaw), f_pos))
				flag_colors.append(flag_palette[(p_i + f_off_i + side_i) % flag_palette.size()])
				flag_custom.append(Color(rng.randf_range(0.0, TAU), 1.0, rng.randf(), 1.0))
				if f_off_i == 0:
					var bb_p: Vector3 = pf_pos + pf_rgt * (side_sign * (pf_hw + 4.0))
					big_banner_xforms.append(Transform3D(Basis(Vector3.UP, f_yaw), bb_p))
					big_banner_colors.append(flag_palette[(p_i + side_i + 2) % flag_palette.size()])
					big_banner_custom.append(Color(rng.randf_range(0.0, TAU), 1.0, rng.randf(), 1.0))

	# =========================================================================
	# ZONE 2B: CHECKPOINT SPECTATORS & GIANT BANNERS (12-15 checkpoints/map!)
	# =========================================================================
	for cp_i in range(checkpoint_fracs.size()):
		var cp_wi: int = clampi(int(round(checkpoint_fracs[cp_i] * float(wp_count - 1))), 12, wp_count - 14)
		var pcp: Dictionary = TGU.get_waypoint_pose(track_data, cp_wi)
		var cp_pos: Vector3 = pcp["pos"]
		var cp_fwd: Vector3 = _flat_dir(pcp["fwd"])
		var cp_rgt: Vector3 = _flat_dir(pcp["right"])
		var cp_hw: float = float(pcp["width_m"]) * 0.5
		for side_i in range(2):
			var side_sign: float = -1.0 if side_i == 0 else 1.0
			# Giant vertical race banner framing every checkpoint gate
			var b_pos: Vector3 = cp_pos + cp_rgt * (side_sign * (cp_hw + 3.15)) - cp_fwd * 1.4
			big_banner_xforms.append(Transform3D(Basis(Vector3.UP, atan2(cp_fwd.x, cp_fwd.z)), b_pos))
			big_banner_colors.append(flag_palette[(cp_i + side_i) % flag_palette.size()])
			big_banner_custom.append(Color(rng.randf_range(0.0, TAU), 1.0, rng.randf(), 1.0))
			# Small cheering crowd cluster (3-4 fans per side -> 6-8 per checkpoint)
			for fi_cp in range(3 + (cp_i % 2)):
				var lat_c: float = cp_hw + 2.85 + float(fi_cp % 2) * 1.25 + rng.randf_range(-0.15, 0.25)
				var al_c: float = lerpf(-3.8, 3.8, float(fi_cp) / 3.0) + rng.randf_range(-0.4, 0.4)
				var sp_c: Vector3 = cp_pos + cp_rgt * (side_sign * lat_c) + cp_fwd * al_c
				var to_trk: Vector3 = (-cp_rgt * side_sign).rotated(Vector3.UP, rng.randf_range(-0.30, 0.30))
				cp_spec_xforms.append(Transform3D(_basis_facing_plus_z(to_trk), sp_c))
				cp_shadow_xforms.append(Transform3D(Basis.IDENTITY, sp_c + Vector3(0.0, 0.025, 0.0)))
				cp_spec_custom.append(Color(rng.randf_range(0.0, TAU), rng.randf_range(0.65, 1.0), rng.randf(), rng.randf_range(0.90, 1.12)))

	# =========================================================================
	# ZONE 3: FINISH ARENA STADIUM (finish_info)
	# Dedicated FinishSpectators + FinishSpectatorShadows MultiMesh layers
	# =========================================================================
	var has_finish: bool = (not finish_info.is_empty()) and finish_info.has("arch_pos")
	if has_finish:
		var arch_pos: Vector3 = finish_info["arch_pos"]
		var fin_fwd: Vector3 = _flat_dir(finish_info.get("fwd", Vector3.FORWARD))
		var fin_rgt: Vector3 = _flat_dir(finish_info.get("right", Vector3.RIGHT))
		var apron_y: float = float(finish_info.get("apron_y", arch_pos.y))
		var fin_len: float = float(finish_info.get("length_m", 88.0))
		var barrier_half_w: float = float(finish_info.get("barrier_half_w", 17.4))

		# 1. Dense stadium crowd on 3-tier bleachers (barrier_half_w + 1.2, +2.6, +4.0 m)
		var fin_fans: int = 0
		var rows: int = 3
		var max_dist: float = minf(72.0, fin_len - 14.0)
		var step_d: float = 2.02 if target_fin_fans > 175 else 2.25
		var d: float = 2.5
		while d <= max_dist and fin_fans < target_fin_fans:
			for side_i in range(2):
				var side_sign: float = -1.0 if side_i == 0 else 1.0
				for row in range(rows):
					if fin_fans >= target_fin_fans:
						break
					if row == 2 and d > 56.0 and target_fin_fans < 178 and rng.randf() > 0.55:
						continue
					var lat: float = (barrier_half_w + 1.2) + float(row) * 1.40 + rng.randf_range(-0.18, 0.18)
					var along: float = d + rng.randf_range(-0.45, 0.45)
					var base_pt: Vector3 = arch_pos + fin_fwd * along + fin_rgt * (side_sign * lat)
					base_pt.y = apron_y + 0.35 + float(row) * 0.40
					var to_center: Vector3 = (-fin_rgt * side_sign).rotated(Vector3.UP, rng.randf_range(-0.30, 0.30))
					fin_spec_xforms.append(Transform3D(_basis_facing_plus_z(to_center), base_pt))
					fin_shadow_xforms.append(Transform3D(Basis.IDENTITY, base_pt + Vector3(0.0, 0.025, 0.0)))
					var energy_bias: float = 0.92 if d < 28.0 else 0.72
					fin_spec_custom.append(Color(
						rng.randf_range(0.0, TAU),
						clampf(rng.randf_range(energy_bias - 0.25, 1.0), 0.35, 1.0),
						rng.randf(),
						rng.randf_range(0.88, 1.14)
					))
					fin_fans += 1
			d += step_d

		# 2. Team paddock tents cleanly outside crowd rows (avoiding arena tents at d=34,44)
		var tent_dists: Array[float] = [14.0, 60.0]
		if fin_tent_pairs == 1:
			tent_dists = [16.0]
		elif fin_tent_pairs >= 3:
			tent_dists = [12.0, 24.0, 60.0]
		for ti in range(tent_dists.size()):
			var td: float = tent_dists[ti]
			for side_i in range(2):
				var side_sign: float = -1.0 if side_i == 0 else 1.0
				var tp: Vector3 = arch_pos + fin_fwd * td + fin_rgt * (side_sign * (barrier_half_w + 7.2))
				tp.y = apron_y
				fin_tent_xforms.append(Transform3D(_basis_facing_plus_z(-fin_rgt * side_sign), tp))
				fin_tent_colors.append(tent_palette[(ti * 2 + side_i) % tent_palette.size()])

		# 3. Vibrant World Cup feather flags (varied per map)
		var flag_div: float = maxf(1.0, float(fin_flag_pairs - 1))
		for fi in range(fin_flag_pairs):
			var fd: float = 2.0 + float(fi) * (max_dist - 4.0) / flag_div
			for side_i in range(2):
				var side_sign: float = -1.0 if side_i == 0 else 1.0
				var fp: Vector3 = arch_pos + fin_fwd * fd + fin_rgt * (side_sign * (barrier_half_w + 0.65))
				fp.y = apron_y
				var f_yaw: float = atan2(fin_fwd.x, fin_fwd.z) + (0.20 if side_sign > 0.0 else -0.20)
				fin_flag_xforms.append(Transform3D(Basis(Vector3.UP, f_yaw), fp))
				fin_flag_colors.append(flag_palette[(fi + side_i) % flag_palette.size()])
				fin_flag_custom.append(Color(rng.randf_range(0.0, TAU), 1.0, rng.randf(), 1.0))

		# 4. Angled sponsor A-frame boards right inside the catch barrier
		var board_div: float = maxf(1.0, float(fin_board_pairs - 1))
		for bi in range(fin_board_pairs):
			var bd: float = 5.0 + float(bi) * (max_dist - 10.0) / board_div
			for side_i in range(2):
				var side_sign: float = -1.0 if side_i == 0 else 1.0
				var bp: Vector3 = arch_pos + fin_fwd * bd + fin_rgt * (side_sign * (barrier_half_w - 0.72))
				bp.y = apron_y
				# Front face (+Z) angled toward center of run-off corridor
				board_xforms.append(Transform3D(_basis_facing_plus_z(-fin_rgt * side_sign), bp))
				board_colors.append(board_palette[(bi + side_i) % board_palette.size()])

	# 5. Giant Finish Arena Banner Towers + Continuous fluttering course tape
		for bf_d in [4.0, 26.0, 50.0]:
			for side_i in range(2):
				var side_sign: float = -1.0 if side_i == 0 else 1.0
				var bfp: Vector3 = arch_pos + fin_fwd * bf_d + fin_rgt * (side_sign * (barrier_half_w + 5.8))
				bfp.y = apron_y
				big_banner_xforms.append(Transform3D(Basis(Vector3.UP, atan2(fin_fwd.x, fin_fwd.z)), bfp))
				big_banner_colors.append(flag_palette[(int(bf_d) + side_i) % flag_palette.size()])
				big_banner_custom.append(Color(rng.randf_range(0.0, TAU), 1.0, rng.randf(), 1.0))
		var t_d: float = 2.0
		while t_d <= max_dist:
			for side_i in range(2):
				var side_sign: float = -1.0 if side_i == 0 else 1.0
				var tp: Vector3 = arch_pos + fin_fwd * t_d + fin_rgt * (side_sign * (barrier_half_w + 0.55))
				tp.y = apron_y
				fin_tape_xforms.append(_make_oriented_xf(tp, fin_fwd, -fin_rgt * side_sign, 1.0))
			t_d += 4.0

	# =========================================================================
	# ASSEMBLE LEAN MULTIMESH SCENE TREE (shadowless + centroid-culled by zone!)
	# =========================================================================
	var holder := Node3D.new()
	holder.name = AUDIENCE_NODE_NAME
	map_root.add_child(holder)

	_create_mmi(holder, "Spectators", _spectator_mesh, _crowd_mat, spec_xforms, [], spec_custom, false, 220.0)
	_create_mmi(holder, "SpectatorShadows", _shadow_disc_mesh, _shadow_mat, shadow_xforms, [], [], false, 170.0)
	_create_mmi(holder, "MidSpectators", _spectator_mesh, _crowd_mat, mid_spec_xforms, [], mid_spec_custom, false, 220.0)
	_create_mmi(holder, "MidSpectatorShadows", _shadow_disc_mesh, _shadow_mat, mid_shadow_xforms, [], [], false, 170.0)
	_create_mmi(holder, "FinishSpectators", _spectator_mesh, _crowd_mat, fin_spec_xforms, [], fin_spec_custom, false, 250.0)
	_create_mmi(holder, "FinishSpectatorShadows", _shadow_disc_mesh, _shadow_mat, fin_shadow_xforms, [], [], false, 170.0)
	_create_mmi(holder, "CheckpointSpectators", _spectator_mesh, _crowd_mat, cp_spec_xforms, [], cp_spec_custom, false, 200.0)
	_create_mmi(holder, "CheckpointSpectatorShadows", _shadow_disc_mesh, _shadow_mat, cp_shadow_xforms, [], [], false, 150.0)
	_create_mmi(holder, "BigBannerPoles", _banner_pole_mesh, _flag_pole_mat, big_banner_xforms, [], [], false, 340.0)
	_create_mmi(holder, "BigBannerCloths", _banner_cloth_mesh, _flag_cloth_mat, big_banner_xforms, big_banner_colors, big_banner_custom, false, 340.0)
	_create_mmi(holder, "FlagPoles", _flag_pole_mesh, _flag_pole_mat, flag_xforms, [], [], false, 260.0)
	_create_mmi(holder, "FlagCloths", _flag_cloth_mesh, _flag_cloth_mat, flag_xforms, flag_colors, flag_custom, false, 260.0)
	_create_mmi(holder, "FinishFlagPoles", _flag_pole_mesh, _flag_pole_mat, fin_flag_xforms, [], [], false, 260.0)
	_create_mmi(holder, "FinishFlagCloths", _flag_cloth_mesh, _flag_cloth_mat, fin_flag_xforms, fin_flag_colors, fin_flag_custom, false, 260.0)
	_create_mmi(holder, "TentFrames", _tent_frame_mesh, _tent_frame_mat, tent_xforms, [], [], false, 260.0)
	_create_mmi(holder, "TentCanopies", _tent_canopy_mesh, _tent_canopy_mat, tent_xforms, tent_colors, [], false, 260.0)
	_create_mmi(holder, "FinishTentFrames", _tent_frame_mesh, _tent_frame_mat, fin_tent_xforms, [], [], false, 260.0)
	_create_mmi(holder, "FinishTentCanopies", _tent_canopy_mesh, _tent_canopy_mat, fin_tent_xforms, fin_tent_colors, [], false, 260.0)
	_create_mmi(holder, "SponsorBoards", _sponsor_board_mesh, _sponsor_mat, board_xforms, board_colors, [], false, 260.0)
	_create_mmi(holder, "CourseTapeStakes", _tape_stakes_mesh, _tape_stake_mat, tape_xforms, [], [], false, 220.0)
	_create_mmi(holder, "CourseTapeStrips", _tape_strip_mesh, _tape_strip_mat, tape_xforms, [], [], false, 220.0)
	_create_mmi(holder, "FinishCourseTapeStakes", _tape_stakes_mesh, _tape_stake_mat, fin_tape_xforms, [], [], false, 260.0)
	_create_mmi(holder, "FinishCourseTapeStrips", _tape_strip_mesh, _tape_strip_mat, fin_tape_xforms, [], [], false, 260.0)

	return {
		"spectators": spec_xforms.size() + mid_spec_xforms.size() + fin_spec_xforms.size() + cp_spec_xforms.size(),
		"flags": flag_xforms.size() + fin_flag_xforms.size() + big_banner_xforms.size(),
		"tents": tent_xforms.size() + fin_tent_xforms.size(),
		"tape_segments": tape_xforms.size() + fin_tape_xforms.size(),
	}

static func resnap_to_ground(map_root: Node3D, world_3d: World3D) -> int:
	## Raycasts downward onto Road (1) + Terrain (2) AFTER Jolt registers newly loaded trimeshes.
	## Keeps paired MultiMesh layers (spectator+shadow, pole+cloth, frame+canopy, stakes+tape) 100% locked.
	if map_root == null or world_3d == null:
		return 0
	var holder: Node3D = map_root.get_node_or_null(AUDIENCE_NODE_NAME) as Node3D
	if holder == null:
		return 0
	var space: PhysicsDirectSpaceState3D = world_3d.direct_space_state
	if space == null:
		return 0

	var snapped: int = 0
	snapped += _resnap_pair(holder, space, "Spectators", "SpectatorShadows", 0.025)
	snapped += _resnap_pair(holder, space, "MidSpectators", "MidSpectatorShadows", 0.025)
	snapped += _resnap_pair(holder, space, "CheckpointSpectators", "CheckpointSpectatorShadows", 0.025)
	snapped += _resnap_pair(holder, space, "FlagPoles", "FlagCloths", 0.0)
	snapped += _resnap_pair(holder, space, "BigBannerPoles", "BigBannerCloths", 0.0)
	snapped += _resnap_pair(holder, space, "FinishFlagPoles", "FinishFlagCloths", 0.0)
	snapped += _resnap_pair(holder, space, "TentFrames", "TentCanopies", 0.0)
	snapped += _resnap_pair(holder, space, "FinishTentFrames", "FinishTentCanopies", 0.0)
	snapped += _resnap_pair(holder, space, "SponsorBoards", "", 0.0)
	snapped += _resnap_pair(holder, space, "CourseTapeStakes", "CourseTapeStrips", 0.0)
	snapped += _resnap_pair(holder, space, "FinishCourseTapeStakes", "FinishCourseTapeStrips", 0.0)
	return snapped

static func _resnap_pair(
	holder: Node3D,
	space: PhysicsDirectSpaceState3D,
	primary_name: String,
	paired_name: String,
	paired_y_offset: float
) -> int:
	var mmi_a: MultiMeshInstance3D = holder.get_node_or_null(primary_name) as MultiMeshInstance3D
	if mmi_a == null or mmi_a.multimesh == null:
		return 0
	var mmi_b: MultiMeshInstance3D = null
	if not paired_name.is_empty():
		mmi_b = holder.get_node_or_null(paired_name) as MultiMeshInstance3D

	var mm_a: MultiMesh = mmi_a.multimesh
	var mm_b: MultiMesh = mmi_b.multimesh if mmi_b != null else null
	var count: int = mm_a.instance_count
	var query := PhysicsRayQueryParameters3D.new()
	query.collision_mask = RAY_MASK_GROUND
	query.collide_with_areas = false
	query.collide_with_bodies = true

	var hit_count: int = 0
	for i in range(count):
		var xf: Transform3D = mm_a.get_instance_transform(i)
		var world_origin: Vector3 = mmi_a.position + xf.origin
		query.from = Vector3(world_origin.x, world_origin.y + 24.0, world_origin.z)
		query.to = Vector3(world_origin.x, world_origin.y - 32.0, world_origin.z)
		var hit: Dictionary = space.intersect_ray(query)
		if not hit.is_empty():
			var hit_pos: Vector3 = hit["position"]
			var target_y: float = hit_pos.y
			# 4-corner slope sampling for tents: keep roof level while all 4 extended legs plunge cleanly into terrain!
			if primary_name.ends_with("TentFrames"):
				var min_cy: float = hit_pos.y
				for corner in [Vector3(-2.15, 0.0, -2.15), Vector3(2.15, 0.0, -2.15), Vector3(2.15, 0.0, 2.15), Vector3(-2.15, 0.0, 2.15)]:
					var cw: Vector3 = world_origin + (xf.basis * (corner as Vector3))
					query.from = Vector3(cw.x, world_origin.y + 24.0, cw.z)
					query.to = Vector3(cw.x, world_origin.y - 32.0, cw.z)
					var ch_hit: Dictionary = space.intersect_ray(query)
					if not ch_hit.is_empty():
						min_cy = minf(min_cy, (ch_hit["position"] as Vector3).y)
				target_y = clampf(hit_pos.y, min_cy, min_cy + 1.55)
			# Prevent Finish Arena tents/flags from teleporting up onto steep flanking hillsides
			if (primary_name.ends_with("TentFrames") or primary_name.ends_with("FlagPoles")) and target_y > world_origin.y + 1.2:
				continue
			xf.origin.y = target_y - mmi_a.position.y
			mm_a.set_instance_transform(i, xf)
			if mm_b != null and i < mm_b.instance_count:
				if primary_name.ends_with("Spectators"):
					var hit_nrm: Vector3 = hit.get("normal", Vector3.UP)
					var shadow_basis: Basis = _basis_align_up(hit_nrm)
					var rel_b := Vector3(world_origin.x - mmi_b.position.x, target_y + paired_y_offset - mmi_b.position.y, world_origin.z - mmi_b.position.z)
					mm_b.set_instance_transform(i, Transform3D(shadow_basis, rel_b))
				else:
					var xfb: Transform3D = mm_b.get_instance_transform(i)
					xfb.origin.y = target_y + paired_y_offset - mmi_b.position.y
					mm_b.set_instance_transform(i, xfb)
			hit_count += 1
	return hit_count

static func _choose_mid_pocket_indices(track_data: Dictionary, wp_positions: Array[Vector3], wp_count: int) -> Array[int]:
	var out: Array[int] = []
	var b_idx: int = clampi(int(track_data.get("bridge_idx", int(wp_count * 0.65))), 20, maxi(20, wp_count - 20))
	out.append(b_idx)

	var ramp_candidates: Array[int] = []
	var placements: Array = track_data.get("placements", [])
	for rec_v in placements:
		var rec: Dictionary = rec_v
		if String(rec.get("category", "")) == "ramp":
			var pos_arr: Array = rec.get("pos", [])
			if pos_arr.size() >= 3:
				var r_pos: Vector3 = TGU.blender_to_godot(pos_arr)
				var r_idx: int = TGU.find_nearest_waypoint_idx(wp_positions, r_pos)
				if r_idx >= 22 and r_idx <= wp_count - 22:
					ramp_candidates.append(r_idx)

	for rc in ramp_candidates:
		if out.size() >= 3:
			break
		var far_enough: bool = true
		for existing in out:
			if absi(rc - existing) < 35:
				far_enough = false
				break
		if far_enough:
			out.append(rc)

	var fallbacks: Array[int] = [120, 240]
	for fb in fallbacks:
		if out.size() >= 3:
			break
		var idx_fb: int = clampi(fb, 22, maxi(22, wp_count - 22))
		var far_enough: bool = true
		for existing in out:
			if absi(idx_fb - existing) < 35:
				far_enough = false
				break
		if far_enough:
			out.append(idx_fb)

	return out

static func _flat_dir(v: Vector3) -> Vector3:
	var out := Vector3(v.x, 0.0, v.z)
	if out.length_squared() < 0.0001:
		return Vector3.FORWARD
	return out.normalized()

static func _basis_facing_plus_z(dir_xz: Vector3) -> Basis:
	var d: Vector3 = _flat_dir(dir_xz)
	return Basis(Vector3.UP, atan2(d.x, d.z))

static func _basis_align_up(up_n: Vector3) -> Basis:
	var n: Vector3 = up_n.normalized()
	if n.length_squared() < 0.001 or n.y < 0.35:
		return Basis.IDENTITY
	var right: Vector3 = n.cross(Vector3.BACK)
	if right.length_squared() < 0.0001:
		right = n.cross(Vector3.RIGHT)
	right = right.normalized()
	var back: Vector3 = right.cross(n).normalized()
	return Basis(right, n, back)

static func _make_oriented_xf(pos: Vector3, tangent_dir: Vector3, _inward_dir: Vector3, sc: float) -> Transform3D:
	var fwd: Vector3 = _flat_dir(tangent_dir)
	var yaw: float = atan2(fwd.x, fwd.z) - PI * 0.5
	return Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc, sc)), pos)

static func _create_mmi(
	parent: Node3D,
	node_name: String,
	mesh: ArrayMesh,
	mat: Material,
	xforms: Array[Transform3D],
	colors: Array[Color],
	customs: Array[Color],
	cast_shadow: bool,
	vis_end: float = 260.0
) -> MultiMeshInstance3D:
	if xforms.is_empty():
		return null
	var avg_pos := Vector3.ZERO
	for xf_v in xforms:
		avg_pos += xf_v.origin
	avg_pos /= float(xforms.size())
	var chunk_r: float = 0.0
	for xf_v in xforms:
		chunk_r = maxf(chunk_r, xf_v.origin.distance_to(avg_pos))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not colors.is_empty()
	mm.use_custom_data = not customs.is_empty()
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		var xf: Transform3D = xforms[i]
		mm.set_instance_transform(i, Transform3D(xf.basis, xf.origin - avg_pos))
		if not colors.is_empty() and i < colors.size():
			mm.set_instance_color(i, colors[i])
		if not customs.is_empty() and i < customs.size():
			mm.set_instance_custom_data(i, customs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.position = avg_pos
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.visibility_range_end = (vis_end + chunk_r) if vis_end > 0.0 else 0.0
	mmi.extra_cull_margin = 16.0
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)
	return mmi

# =============================================================================
# ASSET & MATERIAL INITIALIZATION
# =============================================================================
static func _ensure_assets() -> void:
	if _spectator_mesh != null:
		return

	_spectator_mesh = _build_spectator_mesh()
	_shadow_disc_mesh = _build_shadow_disc_mesh()
	_flag_pole_mesh = _build_feather_flag_pole_mesh()
	_flag_cloth_mesh = _build_feather_flag_cloth_mesh()
	_tent_frame_mesh = _build_paddock_tent_frame_mesh()
	_tent_canopy_mesh = _build_paddock_tent_canopy_mesh()
	_sponsor_board_mesh = _build_sponsor_board_mesh()
	_tape_stakes_mesh = _build_tape_stakes_mesh()
	_tape_strip_mesh = _build_tape_strip_mesh()
	_banner_pole_mesh = _build_banner_pole_mesh()
	_banner_cloth_mesh = _build_banner_cloth_mesh()

	# Crowd shader material
	_crowd_mat = ShaderMaterial.new()
	_crowd_mat.shader = load(CROWD_SHADER_PATH) as Shader

	# Grounded contact AO shadow disc (subtle dark oval under feet, stays anchored on jumps)
	var shadow_shader := Shader.new()
	shadow_shader.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, unshaded;
varying vec2 v_uv;
void vertex() { v_uv = UV; }
void fragment() {
	float r = length(v_uv * 2.0 - 1.0);
	float a = (1.0 - smoothstep(0.25, 1.0, r)) * 0.42;
	ALBEDO = vec3(0.02, 0.025, 0.035);
	ALPHA = a;
}
"""
	_shadow_mat = ShaderMaterial.new()
	_shadow_mat.shader = shadow_shader

	# Feather flag pole & fluttering cloth
	_flag_pole_mat = StandardMaterial3D.new()
	_flag_pole_mat.albedo_color = Color(0.11, 0.12, 0.14, 1.0)
	_flag_pole_mat.roughness = 0.42
	_flag_pole_mat.metallic = 0.55

	_flag_cloth_mat = ShaderMaterial.new()
	_flag_cloth_mat.shader = load(FLAG_SHADER_PATH) as Shader
	_flag_cloth_mat.set_shader_parameter("use_instance_color", 1.0)

	# Paddock tent aluminum frame & pitched fabric canopy
	_tent_frame_mat = StandardMaterial3D.new()
	_tent_frame_mat.albedo_color = Color(0.68, 0.71, 0.74, 1.0)
	_tent_frame_mat.metallic = 0.78
	_tent_frame_mat.roughness = 0.34

	_tent_canopy_mat = StandardMaterial3D.new()
	_tent_canopy_mat.vertex_color_use_as_albedo = true
	_tent_canopy_mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	_tent_canopy_mat.albedo_texture = _make_tent_canopy_texture()
	_tent_canopy_mat.roughness = 0.82
	_tent_canopy_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	# Sponsor A-frame board with crisp racing stripe texture tinted per instance
	_sponsor_mat = StandardMaterial3D.new()
	_sponsor_mat.vertex_color_use_as_albedo = true
	_sponsor_mat.albedo_texture = _make_sponsor_texture()
	_sponsor_mat.roughness = 0.52
	_sponsor_mat.metallic = 0.08
	_sponsor_mat.cull_mode = BaseMaterial3D.CULL_BACK

	# Course tape stakes & striped downhill tape
	_tape_stake_mat = StandardMaterial3D.new()
	_tape_stake_mat.albedo_color = Color(0.90, 0.88, 0.84, 1.0)
	_tape_stake_mat.roughness = 0.64

	_tape_strip_mat = StandardMaterial3D.new()
	_tape_strip_mat.albedo_texture = _make_course_tape_texture()
	_tape_strip_mat.roughness = 0.58
	_tape_strip_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

static func _make_sponsor_texture() -> ImageTexture:
	var w: int = 256
	var h: int = 96
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.94, 0.95, 0.96, 1.0))
	for y in range(h):
		for x in range(w):
			var u: float = float(x) / float(w)
			var v: float = float(y) / float(h)
			if v < 0.14 or v > 0.86:
				img.set_pixel(x, y, Color(0.16, 0.18, 0.22, 1.0))
			elif u < 0.22 or (u > 0.68 and u < 0.78):
				img.set_pixel(x, y, Color(0.95, 0.95, 0.97, 1.0))
			elif absf(u - 0.44 + (v - 0.5) * 0.22) < 0.07:
				img.set_pixel(x, y, Color(0.18, 0.20, 0.24, 1.0))
			elif absf(u - 0.58 + (v - 0.5) * 0.22) < 0.04:
				img.set_pixel(x, y, Color(0.90, 0.91, 0.93, 1.0))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

static func _make_tent_canopy_texture() -> ImageTexture:
	var w: int = 128
	var h: int = 128
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		for x in range(w):
			var u: float = float(x) / float(w)
			var v: float = float(y) / float(h)
			var weave: float = 0.94 + 0.06 * sin(float(x) * 1.6) * sin(float(y) * 1.6)
			var shade: float = weave * lerpf(0.76, 1.02, v)
			# Crisp white racing stripe across valance & subtle hip seam darkening
			if v < 0.22 and v > 0.11:
				img.set_pixel(x, y, Color(0.95, 0.96, 0.98, 1.0))
			elif u < 0.03 or u > 0.97 or absf(u - 0.5) < 0.015:
				img.set_pixel(x, y, Color(0.55 * shade, 0.55 * shade, 0.58 * shade, 1.0))
			else:
				img.set_pixel(x, y, Color(shade, shade, shade, 1.0))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

static func _make_course_tape_texture() -> ImageTexture:
	var w: int = 128
	var h: int = 16
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		for x in range(w):
			var diag: float = fmod(float(x) * 0.09 + float(y) * 0.12, 2.0)
			if diag < 1.0:
				img.set_pixel(x, y, Color(0.88, 0.13, 0.14, 1.0))
			else:
				img.set_pixel(x, y, Color(0.96, 0.96, 0.95, 1.0))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

# =============================================================================
# PROCEDURAL GEOMETRY HELPERS (SMOOTH NORMALS, GROUNDED AT Y = 0.000)
# =============================================================================
static func _add_lofted_tube(
	st: SurfaceTool,
	points: Array[Vector3],
	radii: Array[float],
	sides: int,
	v_col: Color,
	cap_start: bool = true,
	cap_end: bool = true,
	scale_x: float = 1.0,
	scale_z: float = 1.0
) -> void:
	var n_pts: int = points.size()
	if n_pts < 2:
		return
	var rings: Array = []
	for i in range(n_pts):
		var p: Vector3 = points[i]
		var r: float = radii[i]
		var t_dir: Vector3
		if i == 0:
			t_dir = (points[1] - points[0]).normalized()
		elif i == n_pts - 1:
			t_dir = (points[n_pts - 1] - points[n_pts - 2]).normalized()
		else:
			t_dir = (points[i + 1] - points[i - 1]).normalized()
		var up_ref: Vector3 = Vector3.FORWARD if absf(t_dir.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
		var axis_a: Vector3 = t_dir.cross(up_ref).normalized()
		var axis_b: Vector3 = t_dir.cross(axis_a).normalized()
		var ring: Array[Vector3] = []
		var nring: Array[Vector3] = []
		for s in range(sides):
			var ang: float = TAU * float(s) / float(sides)
			var local_v: Vector3 = axis_a * (cos(ang) * r * scale_x) + axis_b * (sin(ang) * r * scale_z)
			ring.append(p + local_v)
			nring.append(local_v.normalized())
		rings.append({"pts": ring, "nrms": nring})

	st.set_color(v_col)
	for i in range(n_pts - 1):
		var r0_pts: Array[Vector3] = rings[i]["pts"]
		var r0_nrms: Array[Vector3] = rings[i]["nrms"]
		var r1_pts: Array[Vector3] = rings[i + 1]["pts"]
		var r1_nrms: Array[Vector3] = rings[i + 1]["nrms"]
		for s in range(sides):
			var sn: int = (s + 1) % sides
			var v00: Vector3 = r0_pts[s]
			var v01: Vector3 = r0_pts[sn]
			var v10: Vector3 = r1_pts[s]
			var v11: Vector3 = r1_pts[sn]
			var n00: Vector3 = r0_nrms[s]
			var n01: Vector3 = r0_nrms[sn]
			var n10: Vector3 = r1_nrms[s]
			var n11: Vector3 = r1_nrms[sn]
			st.set_normal(n00); st.set_uv(Vector2.ZERO); st.add_vertex(v00)
			st.set_normal(n10); st.set_uv(Vector2.ZERO); st.add_vertex(v10)
			st.set_normal(n11); st.set_uv(Vector2.ZERO); st.add_vertex(v11)
			st.set_normal(n00); st.set_uv(Vector2.ZERO); st.add_vertex(v00)
			st.set_normal(n11); st.set_uv(Vector2.ZERO); st.add_vertex(v11)
			st.set_normal(n01); st.set_uv(Vector2.ZERO); st.add_vertex(v01)

	if cap_start:
		var c0: Vector3 = points[0]
		var n0: Vector3 = (points[0] - points[1]).normalized()
		var r0_pts: Array[Vector3] = rings[0]["pts"]
		for s in range(sides):
			var sn: int = (s + 1) % sides
			st.set_normal(n0); st.set_uv(Vector2.ZERO); st.add_vertex(c0)
			st.set_normal(n0); st.set_uv(Vector2.ZERO); st.add_vertex(r0_pts[s])
			st.set_normal(n0); st.set_uv(Vector2.ZERO); st.add_vertex(r0_pts[sn])
	if cap_end:
		var c1: Vector3 = points[n_pts - 1]
		var n1: Vector3 = (points[n_pts - 1] - points[n_pts - 2]).normalized()
		var rl_pts: Array[Vector3] = rings[n_pts - 1]["pts"]
		for s in range(sides):
			var sn: int = (s + 1) % sides
			st.set_normal(n1); st.set_uv(Vector2.ZERO); st.add_vertex(c1)
			st.set_normal(n1); st.set_uv(Vector2.ZERO); st.add_vertex(rl_pts[sn])
			st.set_normal(n1); st.set_uv(Vector2.ZERO); st.add_vertex(rl_pts[s])

static func _add_uv_sphere(
	st: SurfaceTool,
	center: Vector3,
	radii: Vector3,
	rings: int,
	segs: int,
	v_col: Color,
	y_min_frac: float = -1.0,
	y_max_frac: float = 1.0
) -> void:
	st.set_color(v_col)
	for r in range(rings):
		var t0: float = lerpf(y_min_frac, y_max_frac, float(r) / float(rings))
		var t1: float = lerpf(y_min_frac, y_max_frac, float(r + 1) / float(rings))
		var phi0: float = asin(clampf(t0, -0.999, 0.999))
		var phi1: float = asin(clampf(t1, -0.999, 0.999))
		var cp0: float = cos(phi0)
		var sp0: float = sin(phi0)
		var cp1: float = cos(phi1)
		var sp1: float = sin(phi1)
		for s in range(segs):
			var a0: float = TAU * float(s) / float(segs)
			var a1: float = TAU * float(s + 1) / float(segs)
			var ca0: float = cos(a0); var sa0: float = sin(a0)
			var ca1: float = cos(a1); var sa1: float = sin(a1)
			var n00 := Vector3(cp0 * ca0, sp0, cp0 * sa0).normalized()
			var n01 := Vector3(cp0 * ca1, sp0, cp0 * sa1).normalized()
			var n10 := Vector3(cp1 * ca0, sp1, cp1 * sa0).normalized()
			var n11 := Vector3(cp1 * ca1, sp1, cp1 * sa1).normalized()
			var v00: Vector3 = center + Vector3(n00.x * radii.x, n00.y * radii.y, n00.z * radii.z)
			var v01: Vector3 = center + Vector3(n01.x * radii.x, n01.y * radii.y, n01.z * radii.z)
			var v10: Vector3 = center + Vector3(n10.x * radii.x, n10.y * radii.y, n10.z * radii.z)
			var v11: Vector3 = center + Vector3(n11.x * radii.x, n11.y * radii.y, n11.z * radii.z)
			st.set_normal(n00); st.set_uv(Vector2.ZERO); st.add_vertex(v00)
			st.set_normal(n11); st.set_uv(Vector2.ZERO); st.add_vertex(v11)
			st.set_normal(n10); st.set_uv(Vector2.ZERO); st.add_vertex(v10)
			st.set_normal(n00); st.set_uv(Vector2.ZERO); st.add_vertex(v00)
			st.set_normal(n01); st.set_uv(Vector2.ZERO); st.add_vertex(v01)
			st.set_normal(n11); st.set_uv(Vector2.ZERO); st.add_vertex(v11)

static func _add_quad(
	st: SurfaceTool,
	p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3,
	u0: Vector2, u1: Vector2, u2: Vector2, u3: Vector2,
	nrm: Vector3
) -> void:
	st.set_normal(nrm); st.set_uv(u0); st.add_vertex(p0)
	st.set_normal(nrm); st.set_uv(u1); st.add_vertex(p1)
	st.set_normal(nrm); st.set_uv(u2); st.add_vertex(p2)
	st.set_normal(nrm); st.set_uv(u0); st.add_vertex(p0)
	st.set_normal(nrm); st.set_uv(u2); st.add_vertex(p2)
	st.set_normal(nrm); st.set_uv(u3); st.add_vertex(p3)

static func _add_box_solid(st: SurfaceTool, center: Vector3, half: Vector3) -> void:
	var p000 := center + Vector3(-half.x, -half.y, -half.z)
	var p100 := center + Vector3(half.x, -half.y, -half.z)
	var p110 := center + Vector3(half.x, half.y, -half.z)
	var p010 := center + Vector3(-half.x, half.y, -half.z)
	var p001 := center + Vector3(-half.x, -half.y, half.z)
	var p101 := center + Vector3(half.x, -half.y, half.z)
	var p111 := center + Vector3(half.x, half.y, half.z)
	var p011 := center + Vector3(-half.x, half.y, half.z)
	_add_quad(st, p001, p011, p111, p101, Vector2(0, 1), Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector3.BACK)
	_add_quad(st, p100, p110, p010, p000, Vector2(0, 1), Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector3.FORWARD)
	_add_quad(st, p101, p111, p110, p100, Vector2(0, 1), Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector3.RIGHT)
	_add_quad(st, p000, p010, p011, p001, Vector2(0, 1), Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector3.LEFT)
	_add_quad(st, p011, p010, p110, p111, Vector2(0, 1), Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector3.UP)
	_add_quad(st, p000, p001, p101, p100, Vector2(0, 1), Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector3.DOWN)

# =============================================================================
# SPECTATOR & RACE PROP MESH BUILDERS
# =============================================================================
static func _build_spectator_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var c_boot := Color(0.00, 0.0, 0.0, 1.0)
	var c_pants := Color(0.20, 0.0, 0.0, 1.0)
	var c_jacket := Color(0.45, 0.0, 0.0, 1.0)
	var c_pack := Color(0.45, 1.0, 0.0, 1.0)
	var c_arm_l := Color(0.72, 0.0, 0.0, 1.0)
	var c_arm_r := Color(0.72, 1.0, 0.0, 1.0)
	var c_skin := Color(0.90, 0.0, 0.0, 1.0)
	var c_cap := Color(1.00, 0.0, 0.0, 1.0)

	# 1. Hiking boots (strictly flush at y = 0.000!) + slightly bent athletic stance legs
	for side_i in range(2):
		var sx: float = -1.0 if side_i == 0 else 1.0
		var boot_pts: Array[Vector3] = [
			Vector3(0.115 * sx, 0.048, -0.065),
			Vector3(0.115 * sx, 0.048, 0.04),
			Vector3(0.115 * sx, 0.042, 0.145),
		]
		var boot_rad: Array[float] = [0.052, 0.054, 0.042]
		_add_lofted_tube(st, boot_pts, boot_rad, 6, c_boot, true, true, 0.88, 1.08)

		var leg_pts: Array[Vector3] = [
			Vector3(0.115 * sx, 0.075, 0.0),
			Vector3(0.118 * sx, 0.45, 0.042),
			Vector3(0.100 * sx, 0.86, 0.0),
		]
		var leg_rad: Array[float] = [0.056, 0.068, 0.088]
		_add_lofted_tube(st, leg_pts, leg_rad, 7, c_pants, true, true, 1.0, 1.02)

	# 2. Tapered athletic torso / outdoor jacket (y = 0.82 .. 1.39)
	var torso_pts: Array[Vector3] = [
		Vector3(0.0, 0.82, 0.0),
		Vector3(0.0, 1.00, 0.01),
		Vector3(0.0, 1.24, 0.005),
		Vector3(0.0, 1.38, 0.0),
	]
	var torso_rad: Array[float] = [0.165, 0.155, 0.188, 0.145]
	_add_lofted_tube(st, torso_pts, torso_rad, 10, c_jacket, true, true, 1.18, 0.72)

	# 3. Compact outdoor daypack on back (-Z side)
	_add_uv_sphere(st, Vector3(0.0, 1.14, -0.175), Vector3(0.135, 0.20, 0.095), 5, 8, c_pack)

	# 4. Raised waving cheering arms (~42-50 deg upward/outward for strong silhouette!)
	var arm_l_pts: Array[Vector3] = [
		Vector3(-0.195, 1.31, 0.0),
		Vector3(-0.34, 1.44, 0.055),
		Vector3(-0.42, 1.65, 0.095),
	]
	var arm_r_pts: Array[Vector3] = [
		Vector3(0.195, 1.31, 0.0),
		Vector3(0.35, 1.46, 0.045),
		Vector3(0.41, 1.68, 0.085),
	]
	var arm_rad: Array[float] = [0.056, 0.048, 0.040]
	_add_lofted_tube(st, arm_l_pts, arm_rad, 6, c_arm_l, true, true)
	_add_uv_sphere(st, Vector3(-0.425, 1.675, 0.10), Vector3(0.046, 0.054, 0.042), 4, 6, c_arm_l)

	_add_lofted_tube(st, arm_r_pts, arm_rad, 6, c_arm_r, true, true)
	_add_uv_sphere(st, Vector3(0.415, 1.705, 0.09), Vector3(0.046, 0.054, 0.042), 4, 6, c_arm_r)

	# 5. Neck + smooth head (y = 1.38 .. 1.66)
	var neck_pts: Array[Vector3] = [Vector3(0.0, 1.37, 0.0), Vector3(0.0, 1.46, 0.01)]
	var neck_rad: Array[float] = [0.058, 0.052]
	_add_lofted_tube(st, neck_pts, neck_rad, 7, c_skin, false, false)
	_add_uv_sphere(st, Vector3(0.0, 1.545, 0.012), Vector3(0.100, 0.118, 0.108), 6, 9, c_skin)

	# 6. Sporty beanie / cap (y = 1.57 .. 1.72) + subtle visor (+Z front)
	_add_uv_sphere(st, Vector3(0.0, 1.585, 0.008), Vector3(0.108, 0.126, 0.116), 4, 9, c_cap, 0.02, 1.0)
	var visor_pts: Array[Vector3] = [Vector3(0.0, 1.595, 0.075), Vector3(0.0, 1.582, 0.165)]
	var visor_rad: Array[float] = [0.088, 0.068]
	_add_lofted_tube(st, visor_pts, visor_rad, 6, c_cap, true, true, 0.18, 1.08)

	return st.commit()

static func _build_shadow_disc_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r: float = 0.44
	_add_quad(
		st,
		Vector3(-r, 0.0, -r), Vector3(r, 0.0, -r),
		Vector3(r, 0.0, r), Vector3(-r, 0.0, r),
		Vector2(0.0, 0.0), Vector2(1.0, 0.0),
		Vector2(1.0, 1.0), Vector2(0.0, 1.0),
		Vector3.UP
	)
	return st.commit()

static func _feather_pole_point(t: float) -> Vector3:
	# Curved 3.8 m tall UCI feather flag mast
	var y: float = t * 3.80
	var x: float = 0.0
	if t > 0.56:
		var k: float = (t - 0.56) / 0.44
		x = k * k * 0.62
		y = 3.80 * (0.56 + 0.44 * (1.0 - k * 0.18))
	return Vector3(x, y, 0.0)

static func _build_feather_flag_pole_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts: Array[Vector3] = [Vector3(0.0, -1.25, 0.0)]
	var rads: Array[float] = [0.032]
	var steps: int = 10
	for i in range(steps + 1):
		var t: float = float(i) / float(steps)
		pts.append(_feather_pole_point(t))
		rads.append(lerpf(0.028, 0.011, t))
	_add_lofted_tube(st, pts, rads, 6, Color.WHITE, true, true)
	# Compact heavy ground base plate flush at y = 0.0
	_add_box_solid(st, Vector3(0.0, 0.022, 0.0), Vector3(0.24, 0.022, 0.24))
	return st.commit()

static func _build_feather_flag_cloth_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols: int = 6
	var rows: int = 12
	var grid: Array = []
	for r in range(rows + 1):
		var v: float = float(r) / float(rows)
		var pole_t: float = lerpf(0.20, 1.0, v)
		var spine: Vector3 = _feather_pole_point(pole_t)
		# Teardrop feather profile width (widest near upper-mid, tapers to top tip)
		var w_frac: float = sin(pow(v, 0.72) * PI)
		var width: float = lerpf(0.14, 0.74, w_frac)
		if r == rows:
			width = 0.02
		var row_pts: Array[Vector3] = []
		for c in range(cols + 1):
			var u: float = float(c) / float(cols)
			row_pts.append(Vector3(spine.x + u * width, spine.y, 0.0))
		grid.append(row_pts)

	for r in range(rows):
		var v0: float = float(r) / float(rows)
		var v1: float = float(r + 1) / float(rows)
		var r0: Array[Vector3] = grid[r]
		var r1: Array[Vector3] = grid[r + 1]
		for c in range(cols):
			var u0: float = float(c) / float(cols)
			var u1: float = float(c + 1) / float(cols)
			_add_quad(
				st,
				r0[c], r0[c + 1], r1[c + 1], r1[c],
				Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v1),
				Vector3.BACK
			)
	return st.commit()

static func _build_paddock_tent_frame_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half: float = 2.25
	var eave_y: float = 2.26
	var leg_h: float = 0.045
	var corners: Array[Vector2] = [
		Vector2(-half, -half), Vector2(half, -half),
		Vector2(half, half), Vector2(-half, half),
	]
	for cp in corners:
		# Telescopic ground-planted legs extending down to -1.95 m so sloped hills NEVER float a pole!
		var leg_pts: Array[Vector3] = [Vector3(cp.x, -1.95, cp.y), Vector3(cp.x, eave_y, cp.y)]
		var leg_rad: Array[float] = [leg_h, leg_h * 0.92]
		_add_lofted_tube(st, leg_pts, leg_rad, 6, Color.WHITE, true, true)
		_add_box_solid(st, Vector3(cp.x, 0.015, cp.y), Vector3(0.14, 0.018, 0.14))
	# Horizontal eave perimeter rails
	for i in range(4):
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % 4]
		var bar_pts: Array[Vector3] = [Vector3(a.x, eave_y - 0.04, a.y), Vector3(b.x, eave_y - 0.04, b.y)]
		var bar_rad: Array[float] = [0.028, 0.028]
		_add_lofted_tube(st, bar_pts, bar_rad, 4, Color.WHITE, false, false)
	return st.commit()

static func _build_paddock_tent_canopy_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h: float = 2.28
	var eave_y: float = 2.26
	var skirt_y: float = 1.98
	var peak := Vector3(0.0, 3.28, 0.0)
	var c0 := Vector3(-h, eave_y, -h)
	var c1 := Vector3(h, eave_y, -h)
	var c2 := Vector3(h, eave_y, h)
	var c3 := Vector3(-h, eave_y, h)

	var s0 := Vector3(-h, skirt_y, -h)
	var s1 := Vector3(h, skirt_y, -h)
	var s2 := Vector3(h, skirt_y, h)
	var s3 := Vector3(-h, skirt_y, h)

	var tris: Array = [
		[c0, c1, peak], [c1, c2, peak], [c2, c3, peak], [c3, c0, peak],
	]
	for t in tris:
		var a: Vector3 = t[0]
		var b: Vector3 = t[1]
		var c: Vector3 = t[2]
		var nrm: Vector3 = (b - a).cross(c - a).normalized()
		if nrm.y < 0.0:
			nrm = -nrm
		st.set_normal(nrm); st.set_uv(Vector2(0, 0)); st.add_vertex(a)
		st.set_normal(nrm); st.set_uv(Vector2(1, 0)); st.add_vertex(b)
		st.set_normal(nrm); st.set_uv(Vector2(0.5, 1)); st.add_vertex(c)

	# Crisp hanging race valance skirt on all 4 sides
	_add_quad(st, s0, s1, c1, c0, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Vector3.FORWARD)
	_add_quad(st, s1, s2, c2, c1, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Vector3.RIGHT)
	_add_quad(st, s2, s3, c3, c2, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Vector3.BACK)
	_add_quad(st, s3, s0, c0, c3, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Vector3.LEFT)
	return st.commit()

static func _build_sponsor_board_mesh() -> ArrayMesh:
	# Angled A-frame sponsor panel (3.0m wide x 0.95m tall), front faces +Z
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw: float = 1.50
	var h: float = 0.92
	var depth: float = 0.28

	var fl0 := Vector3(-hw, 0.0, depth)
	var fr0 := Vector3(hw, 0.0, depth)
	var tl := Vector3(-hw, h, 0.0)
	var tr := Vector3(hw, h, 0.0)
	var bl0 := Vector3(-hw, 0.0, -depth)
	var br0 := Vector3(hw, 0.0, -depth)

	var n_front: Vector3 = (fr0 - fl0).cross(tl - fl0).normalized()
	if n_front.z < 0.0:
		n_front = -n_front
	var n_back: Vector3 = (bl0 - br0).cross(tr - br0).normalized()
	if n_back.z > 0.0:
		n_back = -n_back

	_add_quad(st, fl0, tl, tr, fr0, Vector2(0, 1), Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), n_front)
	_add_quad(st, br0, tr, tl, bl0, Vector2(0, 1), Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), n_back)
	# Side end-cap triangles (CW outward winding for Godot 4)
	var n_l := Vector3.LEFT
	st.set_normal(n_l); st.set_uv(Vector2(0, 1)); st.add_vertex(bl0)
	st.set_normal(n_l); st.set_uv(Vector2(0.5, 0)); st.add_vertex(tl)
	st.set_normal(n_l); st.set_uv(Vector2(1, 1)); st.add_vertex(fl0)
	var n_r := Vector3.RIGHT
	st.set_normal(n_r); st.set_uv(Vector2(0, 1)); st.add_vertex(fr0)
	st.set_normal(n_r); st.set_uv(Vector2(0.5, 0)); st.add_vertex(tr)
	st.set_normal(n_r); st.set_uv(Vector2(1, 1)); st.add_vertex(br0)
	return st.commit()

static func _build_tape_stakes_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sx in [-2.0, 2.0]:
		var pts: Array[Vector3] = [Vector3(sx, -0.95, 0.0), Vector3(sx, 1.08, 0.0)]
		var rads: Array[float] = [0.022, 0.018]
		_add_lofted_tube(st, pts, rads, 5, Color.WHITE, true, true)
	return st.commit()

static func _build_banner_pole_mesh() -> ArrayMesh:
	# Giant 5.8 m vertical championship race banner tower w/ horizontal top crossbar & buried footing
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mast_pts: Array[Vector3] = [Vector3(0.0, -1.60, 0.0), Vector3(0.0, 5.85, 0.0)]
	var mast_rads: Array[float] = [0.052, 0.036]
	_add_lofted_tube(st, mast_pts, mast_rads, 7, Color.WHITE, true, true)
	var arm_pts: Array[Vector3] = [Vector3(0.0, 5.75, 0.0), Vector3(1.52, 5.75, 0.0)]
	var arm_rads: Array[float] = [0.028, 0.024]
	_add_lofted_tube(st, arm_pts, arm_rads, 6, Color.WHITE, true, true)
	var low_pts: Array[Vector3] = [Vector3(0.0, 1.85, 0.0), Vector3(1.45, 1.85, 0.0)]
	var low_rads: Array[float] = [0.022, 0.018]
	_add_lofted_tube(st, low_pts, low_rads, 5, Color.WHITE, true, true)
	return st.commit()

static func _build_banner_cloth_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols: int = 5
	var rows: int = 10
	for r in range(rows):
		var v0: float = float(r) / float(rows)
		var v1: float = float(r + 1) / float(rows)
		var y0: float = lerpf(1.86, 5.74, v0)
		var y1: float = lerpf(1.86, 5.74, v1)
		for c in range(cols):
			var u0: float = float(c) / float(cols)
			var u1: float = float(c + 1) / float(cols)
			var x0: float = lerpf(0.06, 1.48, u0)
			var x1: float = lerpf(0.06, 1.48, u1)
			_add_quad(
				st,
				Vector3(x0, y0, 0.0), Vector3(x1, y0, 0.0),
				Vector3(x1, y1, 0.0), Vector3(x0, y1, 0.0),
				Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v1),
				Vector3.BACK
			)
	return st.commit()

static func _build_tape_strip_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs: int = 8
	var span: float = 4.0
	var half_h: float = 0.048
	for i in range(segs):
		var u0: float = float(i) / float(segs)
		var u1: float = float(i + 1) / float(segs)
		var x0: float = lerpf(-span * 0.5, span * 0.5, u0)
		var x1: float = lerpf(-span * 0.5, span * 0.5, u1)
		# Gentle realistic catenary sag between stakes
		var y0: float = 0.96 - sin(u0 * PI) * 0.11
		var y1: float = 0.96 - sin(u1 * PI) * 0.11
		_add_quad(
			st,
			Vector3(x0, y0 - half_h, 0.0), Vector3(x1, y1 - half_h, 0.0),
			Vector3(x1, y1 + half_h, 0.0), Vector3(x0, y0 + half_h, 0.0),
			Vector2(u0, 0.0), Vector2(u1, 0.0), Vector2(u1, 1.0), Vector2(u0, 1.0),
			Vector3.BACK
		)
	return st.commit()
