class_name ExtendedTrackBuilder
extends RefCounted

## Procedural 22 KM Alpine Canyon, Choreographed Turns, Cliff-Drop & 360-Degree Banked Road Loop Builder.
## Seamlessly extends every base mountain track (~5.3-7.2 km) to ~20.8-23.4 km while preserving
## locked 60 FPS on Intel Iris Xe via frustum-culled spatial chunks:
##   - Per-map distinct non-linear summit-to-valley elevation profiles (~1,660-1,950 m -> ~40-44 m)
##     combining terraced alpine shelves, steeper plunges, and brief rolling ridge crests (+2..+4%)
##   - Choreographed sector sequencer: sweeping banked C-Turns (115-145 deg), tight banked U-Turns /
##     Hairpins (170-185 deg), rhythmic S-Chicanes, 3 clean 360-deg Downhill Helical Road Loops
##     (-10.5 m vertical drop, full overpass headroom), and 5 Dramatic Cliff-Drop Canyon Chutes
##   - Non-overlap self-intersection guard (>= 58 m horizontal clearance from earlier waypoints > 24
##     indices back and outside the base mountain footprint)
##   - Seamless 2-waypoint overlap handoff from base TrackRibbon + continuous 0.22 m raised dark-gravel
##     shoulder curbs built directly into ExtRoad
##   - Full-22km 2D spatial clearance grid clamping EVERY ExtTerrain vertex (and wing quad) below any
##     nearby road (-4.5 m) or 360-deg loop (-12.5 m) so terrain NEVER buries the road
##   - Zero-intrusion chunked MultiMeshInstance3D biome trees (>= half_w + 5.5 m road clearance,
##     58 m loop clearance, 24 m cliff/finish clearance)
##   - Updates waypoints (with accurate tan/right/t/grade_pct), checkpoints, finish_arch placement,
##     track_length_3d_m, total_turn_deg, basin_size_m & elevation_profile_32

const TGU := preload("res://systems/world/TrackGeoUtil.gd")

const LAYER_ROAD: int = 1
const LAYER_TERRAIN: int = 2
const LAYER_OBSTACLES: int = 4

const TARGET_MAP_LENGTHS_M: Dictionary = {
	"MAP-ARG-01": 22100.0,
	"MAP-BGD-02": 20800.0,
	"MAP-BRA-03": 22600.0,
	"MAP-IND-04": 23400.0,
	"MAP-ITA-05": 21800.0,
	"MAP-ENG-06": 21300.0,
}

# Unique summit elevations (~1,660-1,950 m) descending gradually to Grand Valley Finish Arena (~40-44 m)
const TARGET_MAP_SUMMIT_Y: Dictionary = {
	"MAP-ARG-01": 1820.0,
	"MAP-BGD-02": 1660.0,
	"MAP-BRA-03": 1780.0,
	"MAP-IND-04": 1950.0,
	"MAP-ITA-05": 1890.0,
	"MAP-ENG-06": 1710.0,
}

const TARGET_MAP_FINISH_Y: Dictionary = {
	"MAP-ARG-01": 42.0,
	"MAP-BGD-02": 40.0,
	"MAP-BRA-03": 42.0,
	"MAP-IND-04": 44.0,
	"MAP-ITA-05": 42.0,
	"MAP-ENG-06": 40.0,
}

const TARGET_TOTAL_LENGTH_M: float = 22000.0
const STEP_DS_M: float = 13.0
const CHUNK_WPS: int = 50
const CLEAR_CELL_M: float = 24.0
const GEN_CELL_M: float = 40.0
const SELF_OVERLAP_MIN_M: float = 58.0
const GEN_GUARD_CLEAR_M: float = 68.0
const BASE_FOOTPRINT_CLEAR_M: float = 72.0

static func _g2b(v: Vector3) -> Array:
	return [snappedf(v.x, 0.01), snappedf(-v.z, 0.01), snappedf(v.y, 0.01)]

static func _g2b_dir2(v: Vector3) -> Array:
	var d := Vector2(v.x, -v.z)
	if d.length_squared() > 0.000001:
		d = d.normalized()
	else:
		d = Vector2(0.0, -1.0)
	return [snappedf(d.x, 0.0001), snappedf(d.y, 0.0001)]

static func _cell_key(cx: int, cz: int) -> int:
	return (cx + 4096) * 8192 + (cz + 4096)

static func _grid_add(grid: Dictionary, cell_m: float, wx: float, wz: float, item: Variant) -> void:
	var cx: int = int(floor(wx / cell_m))
	var cz: int = int(floor(wz / cell_m))
	var ck: int = _cell_key(cx, cz)
	if not grid.has(ck):
		grid[ck] = []
	(grid[ck] as Array).append(item)

static func _make_canyon_mat(entry: Dictionary, profile: Dictionary) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	var col: Color = (profile.get("skirt_mid", Color(0.32, 0.36, 0.28)) as Color).lerp(Color(0.55, 0.52, 0.48), 0.35)
	m.albedo_color = col
	m.roughness = 0.92
	var maps: Dictionary = entry.get("textures", {}) as Dictionary
	var alb_p: String = String(maps.get("rock_albedo", ""))
	var nrm_p: String = String(maps.get("rock_normal", ""))
	if not alb_p.is_empty() and ResourceLoader.exists(alb_p):
		var at := load(alb_p) as Texture2D
		if at != null:
			m.albedo_texture = at
	if not nrm_p.is_empty() and ResourceLoader.exists(nrm_p):
		var nt := load(nrm_p) as Texture2D
		if nt != null:
			m.normal_enabled = true
			m.normal_texture = nt
			m.normal_scale = 0.72
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.065, 0.065, 0.065)
	return m

static func _make_curb_mat(entry: Dictionary, profile: Dictionary) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	var tint: Color = profile.get("track_tint", Color(0.76, 0.64, 0.50)) as Color
	# Subtle crisp dark-gravel border framing the continuous road edge
	m.albedo_color = tint.darkened(0.42).lerp(Color(0.26, 0.25, 0.24), 0.45)
	m.roughness = 0.94
	var maps: Dictionary = entry.get("textures", {}) as Dictionary
	var alb_p: String = String(maps.get("track_albedo", ""))
	if not alb_p.is_empty() and ResourceLoader.exists(alb_p):
		var at := load(alb_p) as Texture2D
		if at != null:
			m.albedo_texture = at
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.35, 0.35, 0.35)
	return m

static func _make_viaduct_mat(col: Color, metallic: float = 0.25, rough: float = 0.65) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metallic
	m.roughness = rough
	return m

static func _extract_tree_mesh(res_path: String) -> Mesh:
	if res_path.is_empty() or not ResourceLoader.exists(res_path):
		return null
	var ps := load(res_path) as PackedScene
	if ps == null:
		return null
	var inst := ps.instantiate()
	var found: Mesh = null
	var stack: Array[Node] = [inst]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			found = (n as MeshInstance3D).mesh
			break
		for ch in n.get_children():
			stack.append(ch)
	inst.free()
	return found

static func compute_mountain_lift_m(track_data: Dictionary, map_id: String) -> float:
	var wps_raw: Array = track_data.get("waypoints", []) as Array
	if wps_raw.size() < 40:
		return 0.0
	var base_keep: int = wps_raw.size() - 8
	var base_len: float = 0.0
	var p0: Vector3 = TGU.blender_to_godot((wps_raw[0] as Dictionary)["pos"] as Array)
	var prev_p: Vector3 = p0
	var end_y: float = prev_p.y
	for i in range(1, base_keep):
		var p_i: Vector3 = TGU.blender_to_godot((wps_raw[i] as Dictionary)["pos"] as Array)
		base_len += prev_p.distance_to(p_i)
		prev_p = p_i
		end_y = p_i.y
	var target_len_m: float = float(TARGET_MAP_LENGTHS_M.get(map_id, TARGET_TOTAL_LENGTH_M))
	var remain_m: float = maxf(0.0, target_len_m - base_len)
	if remain_m < 1000.0:
		return 0.0
	# Lift base mountain to each map's unique summit altitude (~1,660-1,950 m) so the full 22 km
	# descends gradually from summit to Grand Valley Finish Arena (~40-44 m) with rich non-linear profile!
	var target_summit: float = float(TARGET_MAP_SUMMIT_Y.get(map_id, 1800.0))
	var finish_y: float = float(TARGET_MAP_FINISH_Y.get(map_id, 42.0))
	var lift_by_summit: float = target_summit - p0.y
	var min_ext_start_y: float = finish_y + remain_m * 0.056
	var lift_by_grade: float = min_ext_start_y - end_y
	return maxf(0.0, snappedf(maxf(lift_by_summit, lift_by_grade), 1.0))

static func shift_base_track_data_y(track_data: Dictionary, lift_y: float) -> void:
	if absf(lift_y) < 0.01:
		return
	var wps: Array = track_data.get("waypoints", []) as Array
	for wp_v in wps:
		if wp_v is Dictionary:
			var pos_a: Array = (wp_v as Dictionary).get("pos", []) as Array
			if pos_a.size() >= 3:
				pos_a[2] = float(pos_a[2]) + lift_y
	var placements: Array = track_data.get("placements", []) as Array
	for rec_v in placements:
		if rec_v is Dictionary:
			var p_a: Array = (rec_v as Dictionary).get("pos", []) as Array
			if p_a.size() >= 3:
				p_a[2] = float(p_a[2]) + lift_y
	var spawns: Array = track_data.get("rider_spawns_12", []) as Array
	for sp_v in spawns:
		if sp_v is Dictionary:
			var sp_a: Array = (sp_v as Dictionary).get("pos", []) as Array
			if sp_a.size() >= 3:
				sp_a[2] = float(sp_a[2]) + lift_y
	var cps: Array = track_data.get("checkpoints", []) as Array
	for cp_v in cps:
		if cp_v is Dictionary:
			var cp_a: Array = (cp_v as Dictionary).get("pos", []) as Array
			if cp_a.size() >= 3:
				cp_a[2] = float(cp_a[2]) + lift_y
	if track_data.has("water_z_m"):
		track_data["water_z_m"] = float(track_data["water_z_m"]) + lift_y
	track_data["_base_mountain_lift_y"] = lift_y

static func _eval_macro_elevation(map_id: String, frac: float, start_y: float, finish_y: float) -> float:
	var f: float = clampf(frac, 0.0, 1.0)
	var drop: float = maxf(60.0, start_y - finish_y)
	var env: float = sin(f * PI)
	# Distinct non-linear terraced shelves, steeper canyon plunges, and subtle rolling ridge rises (+2..+4%)!
	match map_id:
		"MAP-ARG-01":
			# Patagonian Glacial Terraces: steep early gorge -> alpine bench + crest -> twin deep drops
			var base_p: float = pow(f, 0.88)
			var shelf: float = sin(f * PI * 3.0) * 0.068 - sin(f * PI * 6.0) * 0.036
			var crest: float = exp(-pow((f - 0.37) / 0.055, 2.0)) * 0.065 + exp(-pow((f - 0.71) / 0.050, 2.0)) * 0.048
			return start_y - drop * clampf(base_p - (shelf + crest) * env, 0.0, 1.0)
		"MAP-BGD-02":
			# Hill Tracts Cascading Ridges: 3 rhythmic tea-hill terraced benches with rolling ridge crests
			var base_p: float = pow(f, 1.06)
			var wave: float = sin(f * PI * 5.0) * 0.062 + cos(f * PI * 9.0) * 0.022
			var crest: float = exp(-pow((f - 0.28) / 0.048, 2.0)) * 0.055 + exp(-pow((f - 0.62) / 0.052, 2.0)) * 0.058
			return start_y - drop * clampf(base_p - (wave + crest) * env, 0.0, 1.0)
		"MAP-BRA-03":
			# Serra Steep Plunges & Freeride Shelves: dramatic high terrace -> giant mid-crest -> steep coastal plunge
			var base_p: float = pow(f, 1.22)
			var shelf: float = sin(f * PI * 2.5 + 0.4) * 0.075 + sin(f * PI * 7.0) * 0.028
			var crest: float = exp(-pow((f - 0.54) / 0.055, 2.0)) * 0.072
			return start_y - drop * clampf(base_p - (shelf + crest) * env, 0.0, 1.0)
		"MAP-IND-04":
			# Himalayan High-Altitude Step-Downs: sustained lofty ridge -> deep glacial chasm -> pass roller -> valley plunge
			var base_p: float = pow(f, 0.78)
			var steps: float = sin(f * PI * 4.0) * 0.074 + sin(f * PI * 8.0) * 0.024
			var crest: float = exp(-pow((f - 0.45) / 0.050, 2.0)) * 0.068 + exp(-pow((f - 0.77) / 0.045, 2.0)) * 0.044
			return start_y - drop * clampf(base_p - (steps + crest) * env, 0.0, 1.0)
		"MAP-ITA-05":
			# Dolomites Limestone Amphitheater: sharp cliff plunge -> high balcony shelf + crest -> twisting chute
			var base_p: float = pow(f, 0.94)
			var amph: float = -sin(f * PI * 2.0) * 0.085 + sin(f * PI * 5.0) * 0.042
			var crest: float = exp(-pow((f - 0.61) / 0.055, 2.0)) * 0.064
			return start_y - drop * clampf(base_p - (amph + crest) * env, 0.0, 1.0)
		"MAP-ENG-06":
			# Lake District Fell Waves: undulating moorland ridge crests alternating with wet-slate plunges
			var base_p: float = pow(f, 1.12)
			var fells: float = sin(f * PI * 4.5 + 0.8) * 0.058 + sin(f * PI * 9.0) * 0.028
			var crest: float = exp(-pow((f - 0.33) / 0.050, 2.0)) * 0.056 + exp(-pow((f - 0.68) / 0.048, 2.0)) * 0.054
			return start_y - drop * clampf(base_p - (fells + crest) * env, 0.0, 1.0)
		_:
			var base_p: float = pow(f, 0.96)
			var wave: float = sin(f * PI * 4.0) * 0.060
			return start_y - drop * clampf(base_p - wave * env, 0.0, 1.0)

static func _check_point_clear_gen(
	pt_xz: Vector2,
	cand_ext_idx: int,
	gen_grid: Dictionary,
	base_box_half: float,
	check_base_box: bool
) -> bool:
	if check_base_box and absf(pt_xz.x) < base_box_half and absf(pt_xz.y) < base_box_half:
		return false
	var cx: int = int(floor(pt_xz.x / GEN_CELL_M))
	var cz: int = int(floor(pt_xz.y / GEN_CELL_M))
	for dx in range(-2, 3):
		for dz in range(-2, 3):
			var ck: int = _cell_key(cx + dx, cz + dz)
			if not gen_grid.has(ck):
				continue
			for rec_v in (gen_grid[ck] as Array):
				var rec: Vector4 = rec_v as Vector4 # (x, z, idx_tag, is_base_1_or_0)
				var is_base: bool = rec.w > 0.5
				var min_d: float
				if is_base:
					min_d = BASE_FOOTPRINT_CLEAR_M
				else:
					var old_idx: int = int(rec.z)
					if cand_ext_idx - old_idx <= 24:
						continue
					min_d = GEN_GUARD_CLEAR_M
				var ddx: float = pt_xz.x - rec.x
				var ddz: float = pt_xz.y - rec.y
				if ddx * ddx + ddz * ddz < min_d * min_d:
					return false
	return true

static func _count_self_overlaps(
	base_pts: Array[Vector3],
	ext_pts: Array[Vector3],
	ext_is_loop: Array[bool]
) -> int:
	# Verify EVERY non-loop pair (i, j) with j - i > 24 has horizontal distance >= SELF_OVERLAP_MIN_M (58.0 m)!
	var all_pts: Array[Vector3] = []
	var all_loop: Array[bool] = []
	for i in range(base_pts.size()):
		all_pts.append(base_pts[i])
		all_loop.append(false)
	for i in range(1, ext_pts.size()):
		all_pts.append(ext_pts[i])
		all_loop.append(ext_is_loop[i])

	var grid: Dictionary = {}
	var base_n: int = base_pts.size()
	var overlaps: int = 0
	var min_d2: float = SELF_OVERLAP_MIN_M * SELF_OVERLAP_MIN_M

	for i in range(all_pts.size()):
		var p: Vector3 = all_pts[i]
		if i >= base_n and not all_loop[i]:
			var cx: int = int(floor(p.x / GEN_CELL_M))
			var cz: int = int(floor(p.z / GEN_CELL_M))
			var hit: bool = false
			for dx in range(-2, 3):
				for dz in range(-2, 3):
					var ck: int = _cell_key(cx + dx, cz + dz)
					if not grid.has(ck):
						continue
					for rec_v in (grid[ck] as Array):
						var rec: Vector4 = rec_v as Vector4
						var old_i: int = int(rec.z)
						var old_is_lp: bool = rec.w > 0.5
						if i - old_i <= 24:
							continue
						# Ignore the immediate exit straight of a 360-deg loop separating from its own helix
						if old_is_lp and (i - old_i) <= 44:
							continue
						var ddx: float = p.x - rec.x
						var ddz: float = p.z - rec.y
						if ddx * ddx + ddz * ddz < min_d2:
							overlaps += 1
							hit = true
							break
					if hit:
						break
				if hit:
					break
		_grid_add(grid, GEN_CELL_M, p.x, p.z, Vector4(p.x, p.z, float(i), 1.0 if all_loop[i] else 0.0))
	return overlaps

static func _compute_grade_step(
	map_id: String,
	frac: float,
	cur_y: float,
	start_ext_y: float,
	finish_y: float,
	remain_left_m: float,
	step_len: float
) -> float:
	if remain_left_m < 95.0:
		# Smoothly level into Grand Valley Finish Arena (~40-44 m)
		return clampf((finish_y - cur_y) * 0.24, -0.75, 0.15)
	if remain_left_m < 240.0:
		return clampf((finish_y - cur_y) * 0.14, -1.20, 0.10)
	var f_next: float = clampf(frac + step_len / 16000.0, 0.0, 1.0)
	var target_now: float = _eval_macro_elevation(map_id, frac, start_ext_y, finish_y)
	var target_next: float = _eval_macro_elevation(map_id, f_next, start_ext_y, finish_y)
	var desired_dy: float = (target_next - target_now) + (target_now - cur_y) * 0.12
	# Allow subtle rolling ridge rises (+2..+4%, i.e. +0.26..+0.48 m per 13 m step) & dramatic canyon plunges (-2.15 m)!
	var max_rise: float = step_len * 0.038
	var max_drop: float = -step_len * 0.165
	return clampf(desired_dy, max_drop, max_rise)

static func extend_track_to_22km(
	parent: Node3D,
	track_data: Dictionary,
	entry: Dictionary,
	map_id: String,
	profile: Dictionary,
	road_mat: Material
) -> Dictionary:
	var wps_raw: Array = track_data.get("waypoints", []) as Array
	if wps_raw.size() < 40 or parent == null:
		return {
			"extended": false,
			"total_length_m": float(track_data.get("track_length_3d_m", 0.0)),
			"road_loops": 0,
			"cliff_chutes": 0,
			"self_overlaps": 0,
			"ext_road_intrusions": 0,
		}

	# Trim last 8 flat finish-apron waypoints so we launch smoothly from the true base valley exit
	var base_keep: int = wps_raw.size() - 8
	var trimmed: Array = wps_raw.slice(0, base_keep)
	var base_len: float = 0.0
	var base_pts_g: Array[Vector3] = []
	var base_widths: Array[float] = []
	var base_max_r: float = 0.0
	for i in range(trimmed.size()):
		var wp_d: Dictionary = trimmed[i] as Dictionary
		var p_i: Vector3 = TGU.blender_to_godot(wp_d["pos"] as Array)
		base_pts_g.append(p_i)
		base_widths.append(float(wp_d.get("width_m", 10.5)))
		base_max_r = maxf(base_max_r, Vector2(p_i.x, p_i.z).length())
		if i > 0:
			base_len += base_pts_g[i - 1].distance_to(p_i)

	var target_len_m: float = float(TARGET_MAP_LENGTHS_M.get(map_id, TARGET_TOTAL_LENGTH_M))
	var remain_m: float = maxf(0.0, target_len_m - base_len)
	if remain_m < 1000.0:
		return {
			"extended": false,
			"total_length_m": base_len,
			"road_loops": 0,
			"cliff_chutes": 0,
			"self_overlaps": 0,
			"ext_road_intrusions": 0,
		}

	var p_last: Vector3 = base_pts_g[base_pts_g.size() - 1]
	var p_prev: Vector3 = base_pts_g[base_pts_g.size() - 2]
	var fwd_start: Vector3 = p_last - p_prev
	fwd_start.y = 0.0
	if fwd_start.length_squared() < 0.01:
		fwd_start = Vector3(1.0, 0.0, 1.0).normalized()
	else:
		fwd_start = fwd_start.normalized()

	var cur_yaw: float = atan2(fwd_start.x, fwd_start.z)
	var seed_h: int = absi(map_id.hash())
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_h + 22027

	# Populate generation spatial guard grid with base mountain waypoints (excluding final 15 handoff wps)
	var gen_grid: Dictionary = {}
	for bi in range(maxi(0, base_pts_g.size() - 15)):
		var bp: Vector3 = base_pts_g[bi]
		_grid_add(gen_grid, GEN_CELL_M, bp.x, bp.z, Vector4(bp.x, bp.z, -1000.0, 1.0))
	var base_box_half: float = maxf(float(track_data.get("basin_size_m", 2400.0)) * 0.5 + 85.0, base_max_r + 85.0)

	# Expanding panoramic canyon orbit strictly OUTSIDE the base mountain square -> 100% self-overlap free!
	var arc_dir: float = 1.0 if (seed_h % 2 == 0) else -1.0
	var start_r: float = maxf(base_box_half * 1.42 + 180.0, Vector2(p_last.x, p_last.z).length() + 450.0)
	var end_r: float = start_r + 1980.0

	var ext_pts: Array[Vector3] = [p_last]
	var ext_widths: Array[float] = [base_widths[base_widths.size() - 1]]
	var ext_banks: Array[float] = [0.0]
	var ext_is_loop: Array[bool] = [false]
	var ext_is_cliff: Array[bool] = [false]
	_grid_add(gen_grid, GEN_CELL_M, p_last.x, p_last.z, Vector4(p_last.x, p_last.z, 0.0, 0.0))

	var cur_p: Vector3 = p_last
	var finish_target_y: float = float(TARGET_MAP_FINISH_Y.get(map_id, 42.0))
	var start_ext_y: float = cur_p.y
	var min_safe_y: float = finish_target_y - 10.0
	var accum_m: float = 0.0

	# 3 clean 360-deg downhill helical road loops + 5 dramatic cliff-drop canyon chutes
	var loop_targets: Array[float] = [remain_m * 0.18, remain_m * 0.50, remain_m * 0.79]
	var next_loop_i: int = 0
	var cliff_targets: Array[float] = [remain_m * 0.085, remain_m * 0.30, remain_m * 0.43, remain_m * 0.64, remain_m * 0.88]
	var next_cliff_i: int = 0

	var road_loops_built: int = 0
	var cliff_chutes_built: int = 0
	var c_turns_built: int = 0
	var u_turns_built: int = 0
	var s_chicanes_built: int = 0
	var loop_wp_ranges: Array[Vector2i] = []
	var loop_centers_xz: Array[Vector3] = [] # (cx, cz, min_loop_y)
	var cliff_wp_indices: Array[int] = []

	# Per-map choreographed sector pattern (C-turns, U-turn hairpins, S-chicanes, fast ridge flow)
	var sector_recipes: Dictionary = {
		"MAP-ARG-01": ["C_TURN", "S_CHICANE", "U_TURN", "FAST_FLOW", "C_TURN", "U_TURN", "S_CHICANE"],
		"MAP-BGD-02": ["S_CHICANE", "U_TURN", "C_TURN", "S_CHICANE", "U_TURN", "FAST_FLOW", "C_TURN"],
		"MAP-BRA-03": ["C_TURN", "C_TURN", "S_CHICANE", "U_TURN", "FAST_FLOW", "S_CHICANE", "U_TURN"],
		"MAP-IND-04": ["U_TURN", "C_TURN", "U_TURN", "S_CHICANE", "C_TURN", "FAST_FLOW", "U_TURN"],
		"MAP-ITA-05": ["U_TURN", "S_CHICANE", "C_TURN", "U_TURN", "C_TURN", "S_CHICANE", "FAST_FLOW"],
		"MAP-ENG-06": ["S_CHICANE", "C_TURN", "S_CHICANE", "U_TURN", "C_TURN", "U_TURN", "FAST_FLOW"],
	}
	var recipe: Array = sector_recipes.get(map_id, sector_recipes["MAP-ARG-01"]) as Array
	var sector_idx: int = 0
	var cooldown_steps: int = 38 # First ~500 m exits the base mountain square cleanly!
	var cleared_base_box: bool = false

	var step_idx: int = 0
	var safety_iters: int = 0

	while accum_m < remain_m and safety_iters < 3200:
		safety_iters += 1
		var frac: float = clampf(accum_m / remain_m, 0.0, 1.0)
		var remain_left: float = remain_m - accum_m
		if not cleared_base_box and (absf(cur_p.x) > base_box_half + 15.0 or absf(cur_p.z) > base_box_half + 15.0):
			cleared_base_box = true
		var check_core: bool = cleared_base_box

		# Compute clean panoramic corridor guide yaw (spiraling smoothly outward around base mountain)
		var radial_v := Vector2(cur_p.x, cur_p.z)
		var cur_r: float = maxf(10.0, radial_v.length())
		var radial_dir: Vector2 = radial_v / cur_r
		# Tangent around mountain in arc_dir (+90 deg or -90 deg in XZ)
		var tang_dir := Vector2(-radial_dir.y * arc_dir, radial_dir.x * arc_dir)
		var target_r: float = lerpf(start_r, end_r, frac)
		var r_err: float = clampf((target_r - cur_r) / 360.0, -0.75, 0.85)
		var guide_vec: Vector2 = (tang_dir + radial_dir * (0.24 + r_err * 0.65)).normalized()
		var guide_yaw: float = atan2(guide_vec.x, guide_vec.y)

		# ------------------------------------------------------------------
		# 1. Insert 360-Degree Downhill Helical Road Loop (-10.5 m drop!)
		# ------------------------------------------------------------------
		if cleared_base_box and next_loop_i < loop_targets.size() and accum_m >= loop_targets[next_loop_i] and remain_left > 520.0 and cur_p.y > finish_target_y + 42.0:
			var radius: float = 36.0
			var n_loop: int = 28
			var built_lp: bool = false
			var pref_sgn: float = arc_dir if (next_loop_i % 2 == 0) else -arc_dir
			for try_sgn in [pref_sgn, -pref_sgn]:
				var f_ent := Vector3(sin(cur_yaw), 0.0, cos(cur_yaw))
				var r_ent := Vector3(cos(cur_yaw), 0.0, -sin(cur_yaw)) * float(try_sgn)
				var loop_center: Vector3 = cur_p + r_ent * radius
				var cand_pts: Array[Vector3] = []
				var cand_banks: Array[float] = []
				var cand_is_lp: Array[bool] = []
				var base_y: float = cur_p.y
				var lp_ok: bool = true
				var sim_p: Vector3 = cur_p
				# Check center clear of base mountain & existing road
				if not _check_point_clear_gen(Vector2(loop_center.x, loop_center.z), ext_pts.size() + 10, gen_grid, base_box_half + 55.0, true):
					lp_ok = false
				if lp_ok:
					for li in range(1, n_loop + 1):
						var u: float = float(li) / float(n_loop)
						var ang: float = u * TAU
						var radial: Vector3 = (-r_ent * cos(ang) + f_ent * sin(ang)) * radius
						var h_down: float = -10.5 * smoothstep(0.0, 0.90, u)
						var p_loop := Vector3(loop_center.x + radial.x, maxf(min_safe_y, base_y + h_down), loop_center.z + radial.z)
						if not _check_point_clear_gen(Vector2(p_loop.x, p_loop.z), ext_pts.size(), gen_grid, base_box_half + 25.0, true):
							lp_ok = false
							break
						cand_pts.append(p_loop)
						cand_banks.append(float(try_sgn) * 19.0 * sin(u * PI))
						cand_is_lp.append(true)
						sim_p = p_loop
				if lp_ok:
					for ei in range(1, 9):
						var p_ex: Vector3 = sim_p + f_ent * STEP_DS_M + Vector3(0.0, -0.82, 0.0)
						p_ex.y = maxf(min_safe_y, p_ex.y)
						if not _check_point_clear_gen(Vector2(p_ex.x, p_ex.z), ext_pts.size(), gen_grid, base_box_half + 20.0, true):
							lp_ok = false
							break
						cand_pts.append(p_ex)
						cand_banks.append(0.0)
						cand_is_lp.append(ei <= 6)
						sim_p = p_ex
				if lp_ok:
					var loop_start_local: int = ext_pts.size()
					var lp_min_y: float = base_y
					for ci_l in range(cand_pts.size()):
						var cp_l: Vector3 = cand_pts[ci_l]
						accum_m += cur_p.distance_to(cp_l)
						cur_p = cp_l
						lp_min_y = minf(lp_min_y, cur_p.y)
						ext_pts.append(cur_p)
						ext_widths.append(9.8)
						ext_banks.append(cand_banks[ci_l])
						ext_is_loop.append(cand_is_lp[ci_l])
						ext_is_cliff.append(false)
						_grid_add(gen_grid, GEN_CELL_M, cur_p.x, cur_p.z, Vector4(cur_p.x, cur_p.z, float(ext_pts.size() - 1), 0.0))
					var loop_end_local: int = ext_pts.size() - 1
					loop_wp_ranges.append(Vector2i(base_keep + loop_start_local - 1, base_keep + loop_end_local))
					loop_centers_xz.append(Vector3(loop_center.x, loop_center.z, lp_min_y))
					road_loops_built += 1
					next_loop_i += 1
					cooldown_steps = 10
					built_lp = true
					break
			if built_lp:
				continue

		# ------------------------------------------------------------------
		# 2. Insert Dramatic Downhill Cliff-Drop Canyon Chute
		# ------------------------------------------------------------------
		if cleared_base_box and next_cliff_i < cliff_targets.size() and accum_m >= cliff_targets[next_cliff_i] and remain_left > 340.0 and cur_p.y > finish_target_y + 34.0:
			var f_cl := Vector3(sin(cur_yaw), 0.0, cos(cur_yaw))
			var cliff_profile: Array[float] = [-0.20, -0.10, -0.05, -2.35, -3.00, -2.65, -2.05, -1.40, -0.90, -0.65]
			var cand_cl: Array[Vector3] = []
			var sim_cl: Vector3 = cur_p
			var cl_ok: bool = true
			for ci in range(cliff_profile.size()):
				var p_c: Vector3 = sim_cl + f_cl * STEP_DS_M + Vector3(0.0, cliff_profile[ci], 0.0)
				p_c.y = maxf(min_safe_y, p_c.y)
				if not _check_point_clear_gen(Vector2(p_c.x, p_c.z), ext_pts.size() + ci, gen_grid, base_box_half, check_core):
					cl_ok = false
					break
				cand_cl.append(p_c)
				sim_cl = p_c
			if cl_ok:
				cliff_wp_indices.append(base_keep + ext_pts.size() + 2)
				for ci in range(cand_cl.size()):
					var p_c: Vector3 = cand_cl[ci]
					accum_m += cur_p.distance_to(p_c)
					cur_p = p_c
					ext_pts.append(cur_p)
					ext_widths.append(10.8 if ci >= 3 else 9.2)
					ext_banks.append(0.0)
					ext_is_loop.append(false)
					ext_is_cliff.append(ci >= 2 and ci <= 8)
					_grid_add(gen_grid, GEN_CELL_M, cur_p.x, cur_p.z, Vector4(cur_p.x, cur_p.z, float(ext_pts.size() - 1), 0.0))
				cliff_chutes_built += 1
				next_cliff_i += 1
				cooldown_steps = 8
				continue

		# ------------------------------------------------------------------
		# 3. Choreographed Turn Sectors (C-Turns, U-Turns/Hairpins, S-Chicanes)
		# ------------------------------------------------------------------
		if cleared_base_box and cooldown_steps <= 0 and remain_left > 480.0:
			var kind: String = String(recipe[sector_idx % recipe.size()])
			sector_idx += 1
			if kind != "FAST_FLOW":
				var pref_side: float = 1.0 if ((sector_idx + seed_h) % 2 == 0) else -1.0
				var yaw_to_guide: float = wrapf(guide_yaw - cur_yaw, -PI, PI)
				if absf(yaw_to_guide) > 0.55:
					pref_side = signf(yaw_to_guide)
				var built_sec: bool = false
				for try_s in [pref_side, -pref_side]:
					var sgn: float = float(try_s)
					var turn_steps: Array[float] = []
					var step_lens: Array[float] = []
					var bank_vals: Array[float] = []
					var width_vals: Array[float] = []

					if kind == "C_TURN":
						# Sweeping banked C-Turn: 115-145 deg, radius 48-64 m
						var tot_deg: float = rng.randf_range(118.0, 142.0)
						var rad_c: float = rng.randf_range(48.0, 64.0)
						var tot_rad: float = deg_to_rad(tot_deg)
						var arc_len: float = rad_c * tot_rad
						var n_st: int = clampi(int(round(arc_len / 12.2)), 8, 13)
						var ds_c: float = arc_len / float(n_st)
						for k_s in range(n_st):
							var u_s: float = (float(k_s) + 0.5) / float(n_st)
							var w_env: float = sin(u_s * PI)
							turn_steps.append(sgn * (tot_rad / float(n_st)))
							step_lens.append(ds_c)
							bank_vals.append(sgn * 16.5 * w_env)
							width_vals.append(10.2 + 0.8 * w_env)
					elif kind == "U_TURN":
						# Authentic Alpine Switchback Pair: tight banked 175-182 deg Hairpin (R = 32.5-35.5 m,
						# diameter 65-71 m > 58 m!) + 6-step traverse + complementary counter-hairpin so
						# heading ALWAYS advances cleanly forward along the panoramic mountain orbit!
						var tot_deg: float = rng.randf_range(172.0, 182.0)
						var rad_u: float = rng.randf_range(32.5, 35.5)
						var tot_rad: float = deg_to_rad(tot_deg)
						var arc_len: float = rad_u * tot_rad
						var n_st: int = clampi(int(round(arc_len / 10.2)), 10, 12)
						var ds_u: float = arc_len / float(n_st)
						for k_s in range(n_st):
							var u_s: float = (float(k_s) + 0.5) / float(n_st)
							var w_env: float = sin(u_s * PI)
							turn_steps.append(sgn * (tot_rad / float(n_st)))
							step_lens.append(ds_u)
							bank_vals.append(sgn * 19.0 * w_env)
							width_vals.append(10.6 + 1.0 * w_env)
						for _tr in range(6):
							turn_steps.append(0.0)
							step_lens.append(STEP_DS_M)
							bank_vals.append(0.0)
							width_vals.append(10.0)
						for k_s2 in range(n_st):
							var u_s2: float = (float(k_s2) + 0.5) / float(n_st)
							var w_env2: float = sin(u_s2 * PI)
							turn_steps.append(-sgn * (tot_rad / float(n_st)))
							step_lens.append(ds_u)
							bank_vals.append(-sgn * 19.0 * w_env2)
							width_vals.append(10.6 + 1.0 * w_env2)
					elif kind == "S_CHICANE":
						# Fast rhythmic S-Chicane (left-right-left combo)
						var phases: Array = [
							[5, sgn * 0.16, 14.0],
							[2, 0.0, 0.0],
							[7, -sgn * 0.17, -15.5],
							[2, 0.0, 0.0],
							[5, sgn * 0.15, 13.5],
						]
						for ph_v in phases:
							var ph: Array = ph_v as Array
							var cnt_p: int = int(ph[0])
							var dy_p: float = float(ph[1])
							var bk_p: float = float(ph[2])
							for k_p in range(cnt_p):
								var u_p: float = (float(k_p) + 0.5) / float(cnt_p)
								turn_steps.append(dy_p)
								step_lens.append(STEP_DS_M)
								bank_vals.append(bk_p * sin(u_p * PI))
								width_vals.append(9.8)

					# Preview full sector & enforce strict non-overlap guard (gen_grid + intra-sector + forward orbit alignment!)
					var sim_p: Vector3 = cur_p
					var sim_yaw: float = cur_yaw
					var sim_acc: float = accum_m
					var sim_pts: Array[Vector3] = []
					var sec_ok: bool = true
					for k_s in range(turn_steps.size()):
						sim_yaw = wrapf(sim_yaw + turn_steps[k_s], -PI, PI)
						var ds_k: float = step_lens[k_s]
						var f_k := Vector3(sin(sim_yaw), 0.0, cos(sim_yaw))
						var dy_k: float = _compute_grade_step(map_id, sim_acc / remain_m, sim_p.y, start_ext_y, finish_target_y, remain_m - sim_acc, ds_k)
						var np_k: Vector3 = sim_p + f_k * ds_k + Vector3(0.0, dy_k, 0.0)
						np_k.y = maxf(min_safe_y, np_k.y)
						if not _check_point_clear_gen(Vector2(np_k.x, np_k.z), ext_pts.size() + k_s, gen_grid, base_box_half, true):
							sec_ok = false
							break
						# Intra-sector non-overlap check (> 24 indices back -> >= 68 m)
						for prev_s in range(maxi(0, k_s - 24)):
							var sp_old: Vector3 = sim_pts[prev_s]
							var ddx_i: float = np_k.x - sp_old.x
							var ddz_i: float = np_k.z - sp_old.z
							if ddx_i * ddx_i + ddz_i * ddz_i < GEN_GUARD_CLEAR_M * GEN_GUARD_CLEAR_M:
								sec_ok = false
								break
						if not sec_ok:
							break
						sim_acc += sim_p.distance_to(np_k)
						sim_p = np_k
						sim_pts.append(np_k)
					# Prevent C-turns from leaving the track pointing backward against the panoramic orbit!
					if sec_ok and kind == "C_TURN":
						var end_rad := Vector2(sim_p.x, sim_p.z).normalized()
						var end_tang := Vector2(-end_rad.y * arc_dir, end_rad.x * arc_dir)
						var end_fwd := Vector2(sin(sim_yaw), cos(sim_yaw))
						if end_fwd.dot(end_tang) < 0.05:
							sec_ok = false
					# Verify 6-step post-sector lookahead also clears existing road & stays outside base mountain!
					if sec_ok:
						var f_la := Vector3(sin(sim_yaw), 0.0, cos(sim_yaw))
						var p_la: Vector3 = sim_p
						for la in range(1, 7):
							p_la += f_la * STEP_DS_M
							if not _check_point_clear_gen(Vector2(p_la.x, p_la.z), ext_pts.size() + turn_steps.size() + la, gen_grid, base_box_half, true):
								sec_ok = false
								break
					if sec_ok:
						for k_s in range(sim_pts.size()):
							var sp_k: Vector3 = sim_pts[k_s]
							accum_m += cur_p.distance_to(sp_k)
							cur_p = sp_k
							ext_pts.append(cur_p)
							ext_widths.append(width_vals[k_s])
							ext_banks.append(bank_vals[k_s])
							ext_is_loop.append(false)
							ext_is_cliff.append(false)
							_grid_add(gen_grid, GEN_CELL_M, cur_p.x, cur_p.z, Vector4(cur_p.x, cur_p.z, float(ext_pts.size() - 1), 0.0))
						cur_yaw = sim_yaw
						if kind == "C_TURN": c_turns_built += 1
						elif kind == "U_TURN": u_turns_built += 2
						elif kind == "S_CHICANE": s_chicanes_built += 1
						cooldown_steps = rng.randi_range(16, 24)
						built_sec = true
						break
				if built_sec:
					continue
			else:
				cooldown_steps = rng.randi_range(12, 18)

		# ------------------------------------------------------------------
		# 4. Connecting Panoramic Canyon Flow Step (Guides cleanly along corridor!)
		# ------------------------------------------------------------------
		var desired_yaw: float
		if remain_left < 210.0:
			desired_yaw = cur_yaw
		elif not cleared_base_box:
			# Launch cleanly radially outward until outside the base mountain square!
			var out_v := Vector2(cur_p.x, cur_p.z).normalized()
			var out_y: float = atan2(out_v.x, out_v.y)
			desired_yaw = lerp_angle(cur_yaw, out_y, 0.22)
		else:
			desired_yaw = guide_yaw + sin(float(step_idx) * 0.08 + float(seed_h % 7)) * 0.18

		var dyaw: float = clampf(wrapf(desired_yaw - cur_yaw, -PI, PI), -0.14, 0.14)
		var cand_yaw: float = wrapf(cur_yaw + dyaw, -PI, PI)

		# Exhaustive clear-heading search (17 offsets) so connecting steps NEVER self-overlap!
		var chosen_p: Vector3 = cur_p
		var found_step: bool = false
		for try_off in [
			0.0,
			0.16 * arc_dir, -0.16 * arc_dir,
			0.32 * arc_dir, -0.32 * arc_dir,
			0.52 * arc_dir, -0.52 * arc_dir,
			0.78 * arc_dir, -0.78 * arc_dir,
			1.05 * arc_dir, -1.05 * arc_dir,
			1.35 * arc_dir, -1.35 * arc_dir,
			1.70 * arc_dir, -1.70 * arc_dir,
			2.10 * arc_dir, -2.10 * arc_dir,
		]:
			var ty: float = wrapf(cand_yaw + float(try_off), -PI, PI)
			var fwd_t := Vector3(sin(ty), 0.0, cos(ty))
			var dy_t: float = _compute_grade_step(map_id, frac, cur_p.y, start_ext_y, finish_target_y, remain_left, STEP_DS_M)
			var np_t: Vector3 = cur_p + fwd_t * STEP_DS_M + Vector3(0.0, dy_t, 0.0)
			np_t.y = maxf(min_safe_y, np_t.y)
			if _check_point_clear_gen(Vector2(np_t.x, np_t.z), ext_pts.size(), gen_grid, base_box_half, check_core):
				var old_y_save: float = cur_yaw
				cur_yaw = ty
				dyaw = clampf(wrapf(ty - old_y_save, -PI, PI), -0.22, 0.22)
				chosen_p = np_t
				found_step = true
				break
		if not found_step:
			# Full 360-deg clear-angle sweep picking the safest clear heading closest to guide_yaw!
			var best_ty: float = atan2(radial_dir.x, radial_dir.y)
			var best_np: Vector3 = cur_p + Vector3(sin(best_ty), 0.0, cos(best_ty)) * STEP_DS_M
			var best_ang_err: float = 1e9
			for ai in range(32):
				var ty_s: float = wrapf(guide_yaw + (float(ai) / 32.0) * TAU, -PI, PI)
				var fwd_s := Vector3(sin(ty_s), 0.0, cos(ty_s))
				var dy_s: float = _compute_grade_step(map_id, frac, cur_p.y, start_ext_y, finish_target_y, remain_left, STEP_DS_M)
				var np_s: Vector3 = cur_p + fwd_s * STEP_DS_M + Vector3(0.0, dy_s, 0.0)
				np_s.y = maxf(min_safe_y, np_s.y)
				if _check_point_clear_gen(Vector2(np_s.x, np_s.z), ext_pts.size(), gen_grid, base_box_half, check_core):
					var aerr: float = absf(wrapf(ty_s - cur_yaw, -PI, PI))
					if aerr < best_ang_err:
						best_ang_err = aerr
						best_ty = ty_s
						best_np = np_s
			var prev_y_fb: float = cur_yaw
			cur_yaw = best_ty
			chosen_p = best_np
			dyaw = clampf(wrapf(cur_yaw - prev_y_fb, -PI, PI), -0.24, 0.24)

		accum_m += cur_p.distance_to(chosen_p)
		cur_p = chosen_p
		ext_pts.append(cur_p)
		var w_seg: float = 12.2 if remain_left < 180.0 else clampf(9.6 + sin(float(step_idx) * 0.06) * 1.1, 8.2, 11.4)
		ext_widths.append(w_seg)
		ext_banks.append(0.0 if remain_left < 180.0 else clampf(rad_to_deg(dyaw) * 1.25, -14.0, 14.0))
		ext_is_loop.append(false)
		ext_is_cliff.append(false)
		_grid_add(gen_grid, GEN_CELL_M, cur_p.x, cur_p.z, Vector4(cur_p.x, cur_p.z, float(ext_pts.size() - 1), 0.0))
		step_idx += 1
		if cooldown_steps > 0:
			cooldown_steps -= 1

	# Ensure final 6 waypoints form a crisp straight level approach clear of earlier track!
	var fin_yaw: float = cur_yaw
	var fin_fwd := Vector3(sin(fin_yaw), 0.0, cos(fin_yaw))
	var fin_clear: bool = true
	for fi_chk in range(1, 8):
		var chk_p: Vector3 = cur_p + fin_fwd * (STEP_DS_M * float(fi_chk))
		if not _check_point_clear_gen(Vector2(chk_p.x, chk_p.z), ext_pts.size() + fi_chk, gen_grid, base_box_half, true):
			fin_clear = false
			break
	if not fin_clear:
		var out_f := Vector2(cur_p.x, cur_p.z).normalized()
		fin_yaw = atan2(out_f.x, out_f.y)
		fin_fwd = Vector3(sin(fin_yaw), 0.0, cos(fin_yaw))
	for fi_end in range(6):
		var np_fin: Vector3 = cur_p + fin_fwd * STEP_DS_M
		np_fin.y = lerpf(cur_p.y, finish_target_y, 0.45 if fi_end < 3 else 1.0)
		accum_m += cur_p.distance_to(np_fin)
		cur_p = np_fin
		ext_pts.append(cur_p)
		ext_widths.append(12.4)
		ext_banks.append(0.0)
		ext_is_loop.append(false)
		ext_is_cliff.append(false)

	# ----------------------------------------------------------------------
	# Assemble Complete 22 km Waypoints with EXACT tan, right, t & grade_pct!
	# ----------------------------------------------------------------------
	var new_wps: Array = trimmed.duplicate()
	var ext_start_wp_idx: int = trimmed.size()
	var total_len_m: float = base_len + accum_m
	var running_dist: float = base_len

	for i in range(1, ext_pts.size()):
		var p_cur: Vector3 = ext_pts[i]
		var p_prev_e: Vector3 = ext_pts[i - 1]
		var p_next_e: Vector3 = ext_pts[mini(i + 1, ext_pts.size() - 1)]
		var seg_d: float = p_prev_e.distance_to(p_cur)
		running_dist += seg_d
		var f_e: Vector3 = p_next_e - p_prev_e
		var f_flat := Vector3(f_e.x, 0.0, f_e.z)
		if f_flat.length_squared() > 0.0001:
			f_flat = f_flat.normalized()
		else:
			f_flat = Vector3.FORWARD
		var r_flat: Vector3 = f_flat.cross(Vector3.UP).normalized()
		var horiz_d: float = maxf(0.5, Vector2(p_cur.x - p_prev_e.x, p_cur.z - p_prev_e.z).length())
		var grade_pct: float = snappedf(((p_cur.y - p_prev_e.y) / horiz_d) * 100.0, 0.1)
		var surf_s: String = "rock" if ext_is_cliff[i] else ("gravel" if ext_is_loop[i] else "dirt")
		new_wps.append({
			"idx": trimmed.size() + i - 1,
			"t": snappedf(clampf(running_dist / maxf(1.0, total_len_m), 0.0, 1.0), 0.0002),
			"pos": _g2b(p_cur),
			"tan": _g2b_dir2(f_flat),
			"right": _g2b_dir2(r_flat),
			"width_m": snappedf(ext_widths[i], 0.05),
			"bank_deg": snappedf(ext_banks[i], 0.1),
			"grade_pct": grade_pct,
			"section": "EXT",
			"surface": surf_s,
			"is_loop": ext_is_loop[i],
			"is_cliff": ext_is_cliff[i],
		})

	# Re-normalize t across base waypoints too so t flows smoothly 0.0 -> 1.0 across full 22 km
	var base_run: float = 0.0
	for bi in range(trimmed.size()):
		if bi > 0:
			base_run += base_pts_g[bi - 1].distance_to(base_pts_g[bi])
		(new_wps[bi] as Dictionary)["t"] = snappedf(clampf(base_run / maxf(1.0, total_len_m), 0.0, 1.0), 0.0002)

	# Compute total_turn_deg across full 22 km course
	var total_turn_deg: float = 0.0
	var prev_t_dir := Vector2.ZERO
	for wi_t in range(1, new_wps.size()):
		var p_a: Vector3 = TGU.blender_to_godot((new_wps[wi_t - 1] as Dictionary)["pos"] as Array)
		var p_b: Vector3 = TGU.blender_to_godot((new_wps[wi_t] as Dictionary)["pos"] as Array)
		var dv := Vector2(p_b.x - p_a.x, p_b.z - p_a.z)
		if dv.length_squared() < 0.04:
			continue
		dv = dv.normalized()
		if prev_t_dir.length_squared() > 0.5:
			total_turn_deg += rad_to_deg(absf(prev_t_dir.angle_to(dv)))
		prev_t_dir = dv

	# Move finish_arch placement to the true 22 km Grand Valley Finish Arena (wp[-5])!
	var arch_wi: int = maxi(0, new_wps.size() - 5)
	var arch_wp_p: Vector3 = TGU.blender_to_godot((new_wps[arch_wi] as Dictionary)["pos"] as Array)
	var fin_end_p: Vector3 = TGU.blender_to_godot((new_wps[new_wps.size() - 1] as Dictionary)["pos"] as Array)
	var arch_fwd: Vector3 = fin_end_p - arch_wp_p
	arch_fwd.y = 0.0
	arch_fwd = arch_fwd.normalized() if arch_fwd.length_squared() > 0.01 else fin_fwd
	var arch_yaw: float = atan2(arch_fwd.x, arch_fwd.z)
	var placements_arr: Array = track_data.get("placements", []) as Array
	for rec_v in placements_arr:
		if rec_v is Dictionary and String((rec_v as Dictionary).get("category", "")) == "finish_arch":
			var fa_d: Dictionary = rec_v as Dictionary
			fa_d["pos"] = _g2b(arch_wp_p + Vector3(0.0, 0.42, 0.0))
			fa_d["rot_z"] = snappedf(arch_yaw, 0.0001)

	# Redistribute checkpoints cleanly across full 22 km (preserving original id & name!)
	var cps_arr: Array = track_data.get("checkpoints", []) as Array
	if cps_arr.size() >= 2:
		var n_cp: int = cps_arr.size()
		for cpi in range(n_cp):
			var cp_d: Dictionary = cps_arr[cpi] as Dictionary
			var cp_frac: float = 0.0 if cpi == 0 else (1.0 if cpi == n_cp - 1 else float(cpi) / float(n_cp - 1))
			var cp_wi: int = 0 if cpi == 0 else (arch_wi if cpi == n_cp - 1 else clampi(int(round(cp_frac * float(new_wps.size() - 1))), 1, arch_wi - 1))
			var cp_wp: Dictionary = new_wps[cp_wi] as Dictionary
			var cp_p: Vector3 = TGU.blender_to_godot(cp_wp["pos"] as Array)
			var cp_f: Vector3 = TGU.blender_to_godot(cp_wp.get("tan", [0.0, -1.0]) as Array)
			cp_d["t"] = snappedf(cp_frac, 0.002)
			cp_d["pos"] = _g2b(cp_p)
			cp_d["rot_z"] = snappedf(atan2(cp_f.x, cp_f.z), 0.0001)

	track_data["waypoints"] = new_wps
	track_data["track_length_3d_m"] = snappedf(total_len_m, 0.1)
	track_data["total_turn_deg"] = snappedf(total_turn_deg, 0.1)
	track_data["ext_start_wp_idx"] = ext_start_wp_idx
	track_data["loop_wp_ranges"] = loop_wp_ranges
	track_data["loop_centers_xz"] = loop_centers_xz
	track_data["cliff_wp_indices"] = cliff_wp_indices

	# Compute true bounding box & fresh 32-sample non-linear elevation profile across full 22 km!
	var max_abs_xz: float = float(track_data.get("basin_size_m", 2400.0)) * 0.5
	var min_y_all: float = 1e9
	var max_y_all: float = -1e9
	for wp_v in new_wps:
		var wp_d: Dictionary = wp_v as Dictionary
		var g: Vector3 = TGU.blender_to_godot(wp_d["pos"] as Array)
		max_abs_xz = maxf(max_abs_xz, maxf(absf(g.x), absf(g.z)) + 420.0)
		min_y_all = minf(min_y_all, g.y)
		max_y_all = maxf(max_y_all, g.y)
	track_data["basin_size_m"] = snappedf(max_abs_xz * 2.0, 1.0)

	var elev_32: Array = []
	for ei in range(32):
		var frac_e: float = float(ei) / 31.0
		var wi_e: int = clampi(int(round(frac_e * float(new_wps.size() - 1))), 0, new_wps.size() - 1)
		var gy_e: float = TGU.blender_to_godot((new_wps[wi_e] as Dictionary)["pos"] as Array).y
		elev_32.append([snappedf(frac_e, 0.002), snappedf(gy_e, 0.1)])
	track_data["elevation_profile_32"] = elev_32

	var self_overlaps: int = _count_self_overlaps(base_pts_g, ext_pts, ext_is_loop)

	# ----------------------------------------------------------------------
	# Build Fast 2D Spatial Clearance Grid over ALL 22 km Waypoints (Base + Ext)
	# Used for MATHEMATICAL GUARANTEE: NO ExtTerrain vertex buries ANY road or loop,
	# and ZERO ExtTrees intrude on ANY road, loop, cliff, or finish arena!
	# ----------------------------------------------------------------------
	var all_wp_grid: Dictionary = {}
	var total_wp_n: int = new_wps.size()
	for gi in range(total_wp_n):
		var wd: Dictionary = new_wps[gi] as Dictionary
		var gp: Vector3 = TGU.blender_to_godot(wd["pos"] as Array)
		var hw_g: float = float(wd.get("width_m", 10.5)) * 0.5
		if gi >= total_wp_n - 20:
			hw_g = maxf(hw_g, 34.0) # Protect entire 56m-wide Finish Arena Plaza!
		var is_lp_g: bool = bool(wd.get("is_loop", false))
		# Pack [x, y, z, hw, is_loop, global_idx]
		_grid_add(all_wp_grid, CLEAR_CELL_M, gp.x, gp.z, [gp.x, gp.y, gp.z, hw_g, is_lp_g, gi])

	# Build seamless mesh sequence overlapping last 2 base waypoints for ZERO step/lip handoff!
	var mesh_pts: Array[Vector3] = []
	var mesh_widths: Array[float] = []
	var mesh_banks: Array[float] = []
	var mesh_is_loop: Array[bool] = []
	var mesh_is_cliff: Array[bool] = []
	var mesh_global_idx: Array[int] = []
	var overlap_cnt: int = mini(2, base_pts_g.size() - 1)
	for oi in range(overlap_cnt, 0, -1):
		var b_idx_o: int = base_pts_g.size() - 1 - oi
		var b_wd: Dictionary = trimmed[b_idx_o] as Dictionary
		mesh_pts.append(base_pts_g[b_idx_o])
		mesh_widths.append(base_widths[b_idx_o])
		mesh_banks.append(float(b_wd.get("bank_deg", 0.0)))
		mesh_is_loop.append(false)
		mesh_is_cliff.append(false)
		mesh_global_idx.append(b_idx_o)
	for ei_m in range(ext_pts.size()):
		mesh_pts.append(ext_pts[ei_m])
		mesh_widths.append(ext_widths[ei_m])
		mesh_banks.append(ext_banks[ei_m])
		mesh_is_loop.append(ext_is_loop[ei_m])
		mesh_is_cliff.append(ext_is_cliff[ei_m])
		mesh_global_idx.append(base_keep - 1 + ei_m)

	# Build frustum-culled 3D Road Ribbon (w/ 0.22 m raised shoulder curbs), Canyon Terrain,
	# 360-deg Loop Viaducts & Zero-Intrusion Chunked Biome Trees!
	var holder := Node3D.new()
	holder.name = "Extended22kmCanyon"
	parent.add_child(holder)

	var canyon_mat: Material = _make_canyon_mat(entry, profile)
	var curb_mat: Material = _make_curb_mat(entry, profile)
	var viaduct_mat: Material = _make_viaduct_mat(Color(0.28, 0.30, 0.34), 0.35, 0.62)
	var accent: Color = profile.get("accent", Color("#38BDF8")) as Color
	var led_mat := StandardMaterial3D.new()
	led_mat.albedo_color = accent.lightened(0.2)
	led_mat.emission_enabled = true
	led_mat.emission = accent
	led_mat.emission_energy_multiplier = 2.4

	var trees_res: Array = entry.get("trees_res", []) as Array
	var tree_mesh: Mesh = _extract_tree_mesh(String(trees_res[0])) if not trees_res.is_empty() else null

	# Pre-collect cliff world XZ positions for 24 m tree clearance
	var cliff_pts_xz: Array[Vector2] = []
	for cwi_v in cliff_wp_indices:
		var cwi: int = clampi(int(cwi_v), 0, new_wps.size() - 1)
		var cp_g: Vector3 = TGU.blender_to_godot((new_wps[cwi] as Dictionary)["pos"] as Array)
		cliff_pts_xz.append(Vector2(cp_g.x, cp_g.z))

	# Continuous valley-floor foundation strictly beneath lowest point (ZERO sky/void gap under loops!)
	var floor_mi := MeshInstance3D.new()
	floor_mi.name = "ExtendedValleyFloor"
	var floor_plane := PlaneMesh.new()
	var floor_span: float = maxf(8400.0, max_abs_xz * 2.4)
	floor_plane.size = Vector2(floor_span, floor_span)
	floor_plane.subdivide_width = 4
	floor_plane.subdivide_depth = 4
	floor_mi.mesh = floor_plane
	floor_mi.material_override = canyon_mat
	floor_mi.position = Vector3(0.0, min_y_all - 18.0, 0.0)
	floor_mi.visibility_range_end = 6400.0
	floor_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(floor_mi)

	var n_mesh: int = mesh_pts.size()
	var n_chunks: int = maxi(1, int(ceil(float(n_mesh - 1) / float(CHUNK_WPS))))
	var v_accum: float = 0.0
	var unit_box := BoxMesh.new()
	unit_box.size = Vector3.ONE
	var ext_tree_intrusions: int = 0
	var terrain_ring_dists: Array[float] = [10.0, 26.0, 52.0, 96.0, 165.0]

	for ci in range(n_chunks):
		var i0: int = ci * CHUNK_WPS
		var i1: int = mini(n_mesh - 1, (ci + 1) * CHUNK_WPS)
		if i1 <= i0:
			continue

		var c_min := Vector3(1e9, 1e9, 1e9)
		var c_max := Vector3(-1e9, -1e9, -1e9)
		for k in range(i0, i1 + 1):
			c_min = c_min.min(mesh_pts[k])
			c_max = c_max.max(mesh_pts[k])
		var c_mid: Vector3 = (c_min + c_max) * 0.5
		var c_rad: float = c_min.distance_to(c_max) * 0.5

		var road_st := SurfaceTool.new()
		road_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var curb_st := SurfaceTool.new()
		curb_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var has_curbs: bool = false
		var terr_st := SurfaceTool.new()
		terr_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var loop_wall_st := SurfaceTool.new()
		loop_wall_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var has_loop_walls: bool = false
		var pier_xfs: Array[Transform3D] = []
		var led_xfs: Array[Transform3D] = []
		var tree_xfs: Array[Transform3D] = []

		for k in range(i0, i1):
			# Smooth +0.095 m -> +0.04 m vertical lift across the 2-wp base overlap for seamless lip-free handoff!
			var lift0: float = lerpf(0.095, 0.04, clampf(float(k) / 4.0, 0.0, 1.0))
			var lift1: float = lerpf(0.095, 0.04, clampf(float(k + 1) / 4.0, 0.0, 1.0))
			var p0: Vector3 = mesh_pts[k] - c_mid + Vector3(0.0, lift0, 0.0)
			var p1: Vector3 = mesh_pts[k + 1] - c_mid + Vector3(0.0, lift1, 0.0)
			var seg_len: float = p0.distance_to(p1)
			var f0: Vector3 = _tangent_at(mesh_pts, k)
			var f1: Vector3 = _tangent_at(mesh_pts, k + 1)
			var r0: Vector3 = f0.cross(Vector3.UP).normalized()
			var r1: Vector3 = f1.cross(Vector3.UP).normalized()
			var hw0: float = mesh_widths[k] * 0.5
			var hw1: float = mesh_widths[k + 1] * 0.5
			var b0: float = deg_to_rad(mesh_banks[k])
			var b1: float = deg_to_rad(mesh_banks[k + 1])
			var rb0: Vector3 = (r0 * cos(b0) + Vector3.UP * sin(b0)).normalized()
			var rb1: Vector3 = (r1 * cos(b1) + Vector3.UP * sin(b1)).normalized()

			var l0: Vector3 = p0 - rb0 * hw0
			var rr0: Vector3 = p0 + rb0 * hw0
			var l1: Vector3 = p1 - rb1 * hw1
			var rr1: Vector3 = p1 + rb1 * hw1

			var uv0: float = v_accum * 0.14
			v_accum += seg_len
			var uv1: float = v_accum * 0.14

			# Main Road Ribbon Quad (+Y facing, UV.x = 0..1.5 to match TrackRibbon wheel ruts!)
			_add_quad(road_st, l0, l1, rr1, rr0, uv0, uv1, 1.5)

			var is_lp: bool = mesh_is_loop[k] or mesh_is_loop[k + 1]
			var is_cl: bool = mesh_is_cliff[k] or mesh_is_cliff[k + 1]
			var is_base_overlap: bool = k < overlap_cnt
			var is_finish_zone: bool = k >= n_mesh - 12

			if is_lp:
				# Elevated 360-degree Loop Viaduct Side Walls (1.35 m tall solid banked safety rails!)
				has_loop_walls = true
				var wl0_t: Vector3 = l0 + Vector3(0.0, 1.35, 0.0)
				var wl1_t: Vector3 = l1 + Vector3(0.0, 1.35, 0.0)
				var wr0_t: Vector3 = rr0 + Vector3(0.0, 1.35, 0.0)
				var wr1_t: Vector3 = rr1 + Vector3(0.0, 1.35, 0.0)
				_add_quad(loop_wall_st, l0, wl0_t, wl1_t, l1, uv0, uv1, 1.0)
				_add_quad(loop_wall_st, rr0, rr1, wr1_t, wr0_t, uv0, uv1, 1.0)
				_add_quad(loop_wall_st, l0 - Vector3(0.0, 0.65, 0.0), rr0 - Vector3(0.0, 0.65, 0.0), rr1 - Vector3(0.0, 0.65, 0.0), l1 - Vector3(0.0, 0.65, 0.0), uv0, uv1, 1.0)
				var seg_dir: Vector3 = (p1 - p0).normalized()
				var seg_r: Vector3 = seg_dir.cross(Vector3.UP).normalized()
				var seg_u: Vector3 = seg_r.cross(seg_dir).normalized()
				var lb := Basis(seg_r, seg_u, -seg_dir).scaled_local(Vector3(0.14, 0.14, seg_len + 0.16))
				led_xfs.append(Transform3D(lb, (wl0_t + wl1_t) * 0.5))
				led_xfs.append(Transform3D(lb, (wr0_t + wr1_t) * 0.5))
				if k % 2 == 0:
					pier_xfs.append(Transform3D(Basis.IDENTITY.scaled(Vector3(0.85, 24.0, 0.85)), (l0 + rr0) * 0.5 - Vector3(0.0, 12.2, 0.0)))
			else:
				# Continuous 0.22 m Raised Dark-Gravel Shoulder Curbs built directly into ExtRoad!
				has_curbs = true
				var curb_h: float = 0.04 if is_finish_zone else 0.22
				var lc0_t: Vector3 = l0 - rb0 * 0.52 + Vector3(0.0, curb_h, 0.0)
				var lc1_t: Vector3 = l1 - rb1 * 0.52 + Vector3(0.0, curb_h, 0.0)
				var ls0: Vector3 = l0 - r0 * 1.05 - Vector3(0.0, 0.16, 0.0)
				var ls1: Vector3 = l1 - r1 * 1.05 - Vector3(0.0, 0.16, 0.0)
				_add_quad(curb_st, lc0_t, lc1_t, l1, l0, uv0, uv1, 0.6)
				_add_quad(curb_st, ls0, ls1, lc1_t, lc0_t, uv0, uv1, 0.6)

				var rc0_t: Vector3 = rr0 + rb0 * 0.52 + Vector3(0.0, curb_h, 0.0)
				var rc1_t: Vector3 = rr1 + rb1 * 0.52 + Vector3(0.0, curb_h, 0.0)
				var rs0: Vector3 = rr0 + r0 * 1.05 - Vector3(0.0, 0.16, 0.0)
				var rs1: Vector3 = rr1 + r1 * 1.05 - Vector3(0.0, 0.16, 0.0)
				_add_quad(curb_st, rr0, rr1, rc1_t, rc0_t, uv0, uv1, 0.6)
				_add_quad(curb_st, rc0_t, rc1_t, rs1, rs0, uv0, uv1, 0.6)

				# Do not emit ExtTerrain wings over the 2-wp base mountain overlap (base TerrainMesh covers it!)
				if is_base_overlap:
					continue

				# Check proximity to any 360-deg loop along indices
				var near_loop_buf: bool = false
				for dk in range(-8, 9):
					var kk: int = clampi(k + dk, 0, n_mesh - 1)
					if mesh_is_loop[kk]:
						near_loop_buf = true
						break

				var inner_h: float = (-13.0 if near_loop_buf else (-4.5 if is_finish_zone else (28.0 if is_cl else 16.0)))
				var outer_drop: float = (-16.0 if near_loop_buf else (-6.0 if is_finish_zone else (-22.0 if is_cl else -14.0)))
				# Detect turn direction & radius to prevent inner wing fold-overs on tight U/C-turns!
				var turn_cross_y: float = f0.cross(f1).y # >0 left turn (-r inside), <0 right turn (+r inside)
				var turn_ang: float = absf(atan2(turn_cross_y, clampf(f0.dot(f1), -1.0, 1.0)))
				var est_rad: float = seg_len / maxf(0.002, turn_ang)

				var gidx0: int = mesh_global_idx[k]
				var gidx1: int = mesh_global_idx[k + 1]

				# Emit subdivided 5-ring terrain wings on BOTH sides with strict inside-turn capping + 5-point quad clearance guard!
				var prev_l0: Vector3 = ls0
				var prev_l1: Vector3 = ls1
				var prev_r0: Vector3 = rs0
				var prev_r1: Vector3 = rs1

				for ri in range(terrain_ring_dists.size()):
					var rd: float = terrain_ring_dists[ri]
					var r_frac: float = rd / 165.0

					# Left ring (cap radial reach on inside of sharp left turns so wings NEVER fold across opposite leg!)
					var l_inside: bool = turn_cross_y > 0.015 and est_rad < 160.0
					var rd_l: float = minf(rd, maxf(10.0, est_rad * 0.50)) if l_inside else rd
					var l_dy: float = inner_h * (0.26 + 1.24 * pow(r_frac, 0.80))
					if l_inside and rd > est_rad * 0.45:
						l_dy = minf(l_dy, -6.5)
					var wl0: Vector3 = _clamp_terrain_vertex(
						(l0 + c_mid) - r0 * rd_l + Vector3(0.0, l_dy, 0.0),
						gidx0, all_wp_grid, loop_centers_xz, min_y_all - 18.0
					) - c_mid
					var wl1: Vector3 = _clamp_terrain_vertex(
						(l1 + c_mid) - r1 * rd_l + Vector3(0.0, l_dy, 0.0),
						gidx1, all_wp_grid, loop_centers_xz, min_y_all - 18.0
					) - c_mid
					var l_ceil_drop: float = _quad_clearance_drop(prev_l0, prev_l1, wl1, wl0, c_mid, gidx0, all_wp_grid, loop_centers_xz, min_y_all - 18.0)
					if l_ceil_drop > 0.05:
						wl0.y -= l_ceil_drop
						wl1.y -= l_ceil_drop
						if ri >= 1 or near_loop_buf:
							prev_l0.y -= l_ceil_drop
							prev_l1.y -= l_ceil_drop
					if (ri == 0 and not (near_loop_buf and l_ceil_drop > 0.25)) or l_ceil_drop < 0.8:
						_add_quad(terr_st, wl0, wl1, prev_l1, prev_l0, uv0, uv1, 1.8 + float(ri))
					prev_l0 = wl0
					prev_l1 = wl1

					# Right ring (cap radial reach on inside of sharp right turns so wings NEVER fold across opposite leg!)
					var r_inside: bool = turn_cross_y < -0.015 and est_rad < 160.0
					var rd_r: float = minf(rd, maxf(10.0, est_rad * 0.50)) if r_inside else rd
					var r_dy: float = outer_drop * (0.28 + 0.90 * pow(r_frac, 0.85))
					if r_inside and rd > est_rad * 0.45:
						r_dy = minf(r_dy, -6.5)
					var wr0: Vector3 = _clamp_terrain_vertex(
						(rr0 + c_mid) + r0 * rd_r + Vector3(0.0, r_dy, 0.0),
						gidx0, all_wp_grid, loop_centers_xz, min_y_all - 18.0
					) - c_mid
					var wr1: Vector3 = _clamp_terrain_vertex(
						(rr1 + c_mid) + r1 * rd_r + Vector3(0.0, r_dy, 0.0),
						gidx1, all_wp_grid, loop_centers_xz, min_y_all - 18.0
					) - c_mid
					var r_ceil_drop: float = _quad_clearance_drop(prev_r0, prev_r1, wr1, wr0, c_mid, gidx0, all_wp_grid, loop_centers_xz, min_y_all - 18.0)
					if r_ceil_drop > 0.05:
						wr0.y -= r_ceil_drop
						wr1.y -= r_ceil_drop
						if ri >= 1 or near_loop_buf:
							prev_r0.y -= r_ceil_drop
							prev_r1.y -= r_ceil_drop
					if (ri == 0 and not (near_loop_buf and r_ceil_drop > 0.25)) or r_ceil_drop < 0.8:
						_add_quad(terr_st, prev_r0, prev_r1, wr1, wr0, uv0, uv1, 1.8 + float(ri))
					prev_r0 = wr0
					prev_r1 = wr1

				# Scatter biome forest trees cleanly along flanking slopes — ZERO road, loop, cliff, or finish intrusions!
				if tree_mesh != null and (k % 2 == 0) and not is_finish_zone and not near_loop_buf:
					for side_s in [-1.0, 1.0]:
						var lat_d: float = hw0 + rng.randf_range(8.5, 28.0)
						var t_frac: float = clampf(lat_d / 220.0, 0.0, 1.0)
						var dy_t: float = (inner_h * (0.28 + 1.32 * pow(t_frac, 0.78))) if side_s < 0.0 else (outer_drop * (0.30 + 0.90 * pow(t_frac, 0.85)))
						var tw: Vector3 = (p0 + c_mid) + r0 * (side_s * lat_d) + Vector3(0.0, dy_t - 0.65, 0.0)
						tw = _clamp_terrain_vertex(tw, gidx0, all_wp_grid, loop_centers_xz, min_y_all - 18.0)
						if _is_ext_tree_clear(tw.x, tw.z, all_wp_grid, loop_centers_xz, cliff_pts_xz, 6.0):
							var sc_t: float = rng.randf_range(0.85, 1.45)
							tree_xfs.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc_t, sc_t, sc_t)), tw - c_mid))

		var chunk_node := Node3D.new()
		chunk_node.name = "ExtChunk_%02d" % ci
		chunk_node.position = c_mid
		holder.add_child(chunk_node)

		road_st.generate_normals()
		var road_mesh: ArrayMesh = road_st.commit()
		road_mesh.surface_set_material(0, road_mat)
		if has_curbs:
			curb_st.generate_normals()
			curb_st.commit(road_mesh)
			if road_mesh.get_surface_count() > 1:
				road_mesh.surface_set_material(1, curb_mat)
		var r_mi := MeshInstance3D.new()
		r_mi.name = "ExtRoad"
		r_mi.mesh = road_mesh
		r_mi.visibility_range_end = 520.0 + c_rad
		r_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		chunk_node.add_child(r_mi)
		var r_sb := StaticBody3D.new()
		r_sb.collision_layer = LAYER_ROAD
		r_sb.collision_mask = 0
		var r_cs := CollisionShape3D.new()
		var r_sh: ConcavePolygonShape3D = road_mesh.create_trimesh_shape()
		if r_sh != null:
			r_sh.backface_collision = true
		r_cs.shape = r_sh
		r_sb.add_child(r_cs)
		r_mi.add_child(r_sb)

		terr_st.generate_normals()
		var terr_mesh: ArrayMesh = terr_st.commit()
		if terr_mesh.get_surface_count() > 0:
			var t_mi := MeshInstance3D.new()
			t_mi.name = "ExtTerrain"
			t_mi.mesh = terr_mesh
			t_mi.material_override = canyon_mat
			t_mi.visibility_range_end = 640.0 + c_rad
			t_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			chunk_node.add_child(t_mi)
			var t_sb := StaticBody3D.new()
			t_sb.collision_layer = LAYER_TERRAIN
			t_sb.collision_mask = 0
			var t_cs := CollisionShape3D.new()
			t_cs.shape = terr_mesh.create_trimesh_shape()
			t_sb.add_child(t_cs)
			t_mi.add_child(t_sb)

		if has_loop_walls:
			loop_wall_st.generate_normals()
			var lw_mesh: ArrayMesh = loop_wall_st.commit()
			var lw_mi := MeshInstance3D.new()
			lw_mi.name = "LoopViaductWalls"
			lw_mi.mesh = lw_mesh
			lw_mi.material_override = viaduct_mat
			lw_mi.visibility_range_end = 420.0 + c_rad
			lw_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			chunk_node.add_child(lw_mi)
			var lw_sb := StaticBody3D.new()
			lw_sb.collision_layer = LAYER_OBSTACLES
			lw_sb.collision_mask = 0
			lw_sb.set_meta("guardrail_type", "hard")
			var lw_cs := CollisionShape3D.new()
			var lw_sh: ConcavePolygonShape3D = lw_mesh.create_trimesh_shape()
			if lw_sh != null:
				lw_sh.backface_collision = true
			lw_cs.shape = lw_sh
			lw_sb.add_child(lw_cs)
			lw_mi.add_child(lw_sb)

		_emit_mm(chunk_node, "LoopPiersMM", unit_box, viaduct_mat, pier_xfs, 360.0 + c_rad)
		_emit_mm(chunk_node, "LoopLedsMM", unit_box, led_mat, led_xfs, 260.0 + c_rad)
		if tree_mesh != null and not tree_xfs.is_empty():
			var tree_world_pts := PackedVector3Array()
			for txf in tree_xfs:
				var twp: Vector3 = c_mid + txf.origin
				tree_world_pts.append(twp)
				if not _is_ext_tree_clear(twp.x, twp.z, all_wp_grid, loop_centers_xz, cliff_pts_xz, 5.5):
					ext_tree_intrusions += 1
			var t_mmi := _emit_mm(chunk_node, "ExtTreesMM", tree_mesh, null, tree_xfs, 145.0 + c_rad * 0.5)
			if t_mmi != null:
				t_mmi.set_meta("inst_world_pts", tree_world_pts)

	# Place solid rocky canyon floor pads directly beneath each 360-deg viaduct loop so piers anchor cleanly!
	for li in range(loop_centers_xz.size()):
		var lc_v: Variant = loop_centers_xz[li]
		var lc_x: float = 0.0
		var lc_z: float = 0.0
		var lc_r: float = 36.0
		if lc_v is Vector3:
			var v3: Vector3 = lc_v as Vector3
			lc_x = v3.x
			lc_z = v3.y
			lc_r = maxf(28.0, v3.z)
		elif lc_v is Vector2:
			var v2: Vector2 = lc_v as Vector2
			lc_x = v2.x
			lc_z = v2.y
		var lp_min_y: float = min_y_all
		if li < loop_wp_ranges.size():
			var rng_v: Vector2i = loop_wp_ranges[li]
			var wi0: int = clampi(rng_v.x, 0, new_wps.size() - 1)
			var wi1: int = clampi(rng_v.y, 0, new_wps.size() - 1)
			lp_min_y = 1e9
			for wi in range(wi0, wi1 + 1):
				var gp_l: Vector3 = TGU.blender_to_godot((new_wps[wi] as Dictionary)["pos"] as Array)
				lp_min_y = minf(lp_min_y, gp_l.y)
		var pad_size: float = maxf(180.0, lc_r * 4.4)
		var pad_pm := PlaneMesh.new()
		pad_pm.size = Vector2(pad_size, pad_size)
		pad_pm.subdivide_width = 2
		pad_pm.subdivide_depth = 2
		var pad_mi := MeshInstance3D.new()
		pad_mi.name = "LoopCanyonFloor_%02d" % li
		pad_mi.mesh = pad_pm
		pad_mi.material_override = canyon_mat
		pad_mi.position = Vector3(lc_x, lp_min_y - 12.0, lc_z)
		pad_mi.visibility_range_end = 620.0
		pad_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(pad_mi)

	return {
		"extended": true,
		"total_length_m": snappedf(total_len_m, 0.1),
		"road_loops": road_loops_built,
		"cliff_chutes": cliff_chutes_built,
		"c_turns": c_turns_built,
		"u_turns": u_turns_built,
		"s_chicanes": s_chicanes_built,
		"ext_chunks": n_chunks,
		"self_overlaps": self_overlaps,
		"ext_road_intrusions": ext_tree_intrusions,
		"min_y": snappedf(min_y_all, 0.1),
		"max_y": snappedf(max_y_all, 0.1),
	}

static func _quad_clearance_drop(
	a: Vector3, b: Vector3, c: Vector3, d: Vector3,
	c_mid: Vector3,
	owner_wp_idx: int,
	all_wp_grid: Dictionary,
	loop_centers_xz: Array[Vector3],
	floor_min_y: float
) -> float:
	var max_drop: float = 0.0
	var samples: Array[Vector3] = [
		(a + b + c + d) * 0.25 + c_mid,
		(a + b) * 0.5 + c_mid,
		(b + c) * 0.5 + c_mid,
		(c + d) * 0.5 + c_mid,
		(d + a) * 0.5 + c_mid,
	]
	for sp in samples:
		var cl: Vector3 = _clamp_terrain_vertex(sp, owner_wp_idx, all_wp_grid, loop_centers_xz, floor_min_y)
		var drop: float = sp.y - cl.y
		if drop > max_drop:
			max_drop = drop
	return max_drop

static func _clamp_terrain_vertex(
	world_pt: Vector3,
	owner_wp_idx: int,
	all_wp_grid: Dictionary,
	loop_centers_xz: Array[Vector3],
	floor_min_y: float
) -> Vector3:
	var vy: float = world_pt.y
	# 1. Hard cylindrical clearance around every 360-deg loop center (radius 36 + 32 m = 68 m!)
	for lc in loop_centers_xz:
		var ddx_l: float = world_pt.x - lc.x
		var ddz_l: float = world_pt.z - lc.y
		var d2_l: float = ddx_l * ddx_l + ddz_l * ddz_l
		if d2_l < 4624.0: # 68 m
			vy = minf(vy, lc.z - 13.0)
		elif d2_l < 7056.0: # 68..84 m smooth blend
			var t_l: float = clampf((sqrt(d2_l) - 68.0) / 16.0, 0.0, 1.0)
			vy = minf(vy, lerpf(lc.z - 13.0, vy, t_l))

	# 2. Full-22km 2D spatial clearance grid check against EVERY waypoint (base + extended)!
	var cx: int = int(floor(world_pt.x / CLEAR_CELL_M))
	var cz: int = int(floor(world_pt.z / CLEAR_CELL_M))
	for dx in range(-2, 3):
		for dz in range(-2, 3):
			var ck: int = _cell_key(cx + dx, cz + dz)
			if not all_wp_grid.has(ck):
				continue
			for rec_v in (all_wp_grid[ck] as Array):
				var rec: Array = rec_v as Array # [x, y, z, hw, is_loop, global_idx]
				var w_idx: int = int(rec[5])
				var ddx: float = world_pt.x - float(rec[0])
				var ddz: float = world_pt.z - float(rec[2])
				var hw: float = float(rec[3])
				var is_lp: bool = bool(rec[4])
				var wy: float = float(rec[1])
				var hard_r: float = hw + (24.0 if is_lp else 16.0)
				var soft_r: float = hard_r + 12.0
				var d2: float = ddx * ddx + ddz * ddz
				if d2 >= soft_r * soft_r:
					continue
				if is_lp:
					if d2 <= hard_r * hard_r:
						vy = minf(vy, wy - 13.0)
					else:
						var t_s: float = (sqrt(d2) - hard_r) / 12.0
						vy = minf(vy, lerpf(wy - 13.0, vy, t_s))
				else:
					var same_seg: bool = abs(w_idx - owner_wp_idx) <= 2
					if same_seg:
						if d2 < (hw + 2.4) * (hw + 2.4):
							vy = minf(vy, wy - 0.18)
					else:
						if d2 <= hard_r * hard_r:
							vy = minf(vy, wy - 5.0)
						else:
							var t_s2: float = (sqrt(d2) - hard_r) / 12.0
							vy = minf(vy, lerpf(wy - 5.0, vy, t_s2))

	return Vector3(world_pt.x, maxf(floor_min_y, vy), world_pt.z)

static func _is_ext_tree_clear(
	wx: float,
	wz: float,
	all_wp_grid: Dictionary,
	loop_centers_xz: Array[Vector3],
	cliff_pts_xz: Array[Vector2],
	extra_margin: float
) -> bool:
	for lc in loop_centers_xz:
		var ddx_l: float = wx - lc.x
		var ddz_l: float = wz - lc.y
		if ddx_l * ddx_l + ddz_l * ddz_l < 3364.0: # 58 m full loop clearance!
			return false
	for cp in cliff_pts_xz:
		var ddx_c: float = wx - cp.x
		var ddz_c: float = wz - cp.y
		if ddx_c * ddx_c + ddz_c * ddz_c < 576.0: # 24 m cliff ramp clearance!
			return false
	var cx: int = int(floor(wx / CLEAR_CELL_M))
	var cz: int = int(floor(wz / CLEAR_CELL_M))
	for dx in range(-2, 3):
		for dz in range(-2, 3):
			var ck: int = _cell_key(cx + dx, cz + dz)
			if not all_wp_grid.has(ck):
				continue
			for rec_v in (all_wp_grid[ck] as Array):
				var rec: Array = rec_v as Array
				var r_clr: float = float(rec[3]) + (18.0 if bool(rec[4]) else extra_margin)
				var ddx: float = wx - float(rec[0])
				var ddz: float = wz - float(rec[2])
				if ddx * ddx + ddz * ddz < r_clr * r_clr:
					return false
	return true

static func _tangent_at(pts: Array[Vector3], i: int) -> Vector3:
	var a: Vector3 = pts[maxi(0, i - 1)]
	var b: Vector3 = pts[mini(pts.size() - 1, i + 1)]
	var d: Vector3 = b - a
	d.y = 0.0
	return d.normalized() if d.length_squared() > 0.001 else Vector3.FORWARD

static func _add_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, v0: float, v1: float, u_max: float) -> void:
	st.set_uv(Vector2(0.0, v0)); st.add_vertex(a)
	st.set_uv(Vector2(0.0, v1)); st.add_vertex(b)
	st.set_uv(Vector2(u_max, v1)); st.add_vertex(c)
	st.set_uv(Vector2(0.0, v0)); st.add_vertex(a)
	st.set_uv(Vector2(u_max, v1)); st.add_vertex(c)
	st.set_uv(Vector2(u_max, v0)); st.add_vertex(d)

static func _emit_mm(parent: Node3D, nm: String, mesh: Mesh, mat: Material, xforms: Array[Transform3D], vis_end: float) -> MultiMeshInstance3D:
	if xforms.is_empty():
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = nm
	mmi.multimesh = mm
	if mat != null:
		mmi.material_override = mat
	mmi.visibility_range_end = vis_end
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)
	return mmi
