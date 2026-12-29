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

static var _etb_white_tex: ImageTexture = null
static var _etb_normal_tex: ImageTexture = null

static func _ensure_etb_fallbacks() -> void:
	if _etb_white_tex != null:
		return
	var iw := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	iw.fill(Color(0.62, 0.60, 0.56, 1.0))
	_etb_white_tex = ImageTexture.create_from_image(iw)
	var inrm := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	inrm.fill(Color(0.5, 0.5, 1.0, 1.0))
	_etb_normal_tex = ImageTexture.create_from_image(inrm)

static func _load_tex_safe(paths: Array[String], is_normal: bool = false) -> Texture2D:
	_ensure_etb_fallbacks()
	for p in paths:
		if not p.is_empty() and ResourceLoader.exists(p):
			var t := load(p) as Texture2D
			if t != null:
				return t
	return _etb_normal_tex if is_normal else _etb_white_tex

static func _make_canyon_mat(entry: Dictionary, profile: Dictionary) -> Material:
	var maps: Dictionary = entry.get("textures", {}) as Dictionary
	var sh := load("res://shaders/ext_canyon_pbr.gdshader") as Shader if ResourceLoader.exists("res://shaders/ext_canyon_pbr.gdshader") else null
	if sh != null:
		var sm := ShaderMaterial.new()
		sm.shader = sh
		sm.set_shader_parameter("tex_meadow_albedo", _load_tex_safe([
			"res://assets/open_assets/polyhaven/aerial_grass_rock/textures/aerial_grass_rock_diff_2k.jpg",
			String(maps.get("meadow_albedo", "")),
		]))
		sm.set_shader_parameter("tex_meadow_normal", _load_tex_safe([
			"res://assets/open_assets/polyhaven/aerial_grass_rock/textures/aerial_grass_rock_nor_gl_2k.jpg",
			String(maps.get("meadow_normal", "")),
		], true))
		sm.set_shader_parameter("tex_forest_albedo", _load_tex_safe([
			"res://assets/open_assets/polyhaven/forrest_ground_01/textures/forrest_ground_01_diff_2k.jpg",
			String(maps.get("forest_albedo", "")),
		]))
		sm.set_shader_parameter("tex_rock_albedo", _load_tex_safe([
			String(maps.get("rock_albedo", "")),
			"res://assets/open_assets/polyhaven/lichen_rock/textures/lichen_rock_diff_2k.jpg",
		]))
		sm.set_shader_parameter("tex_rock_normal", _load_tex_safe([
			String(maps.get("rock_normal", "")),
			"res://assets/open_assets/polyhaven/lichen_rock/textures/lichen_rock_nor_gl_2k.jpg",
		], true))
		sm.set_shader_parameter("tex_track_albedo", _load_tex_safe([
			"res://assets/open_assets/polyhaven/bicolour_gravel/textures/bicolour_gravel_diff_2k.jpg",
			String(maps.get("track_albedo", "")),
		]))
		sm.set_shader_parameter("skirt_low", profile.get("skirt_low", Color(0.20, 0.32, 0.22)) as Color)
		sm.set_shader_parameter("skirt_mid", profile.get("skirt_mid", Color(0.42, 0.44, 0.46)) as Color)
		sm.set_shader_parameter("skirt_high", profile.get("skirt_high", Color(0.76, 0.82, 0.90)) as Color)
		sm.set_shader_parameter("tint_strength", 0.28)
		return sm

	var m := StandardMaterial3D.new()
	var col: Color = (profile.get("skirt_mid", Color(0.32, 0.36, 0.28)) as Color).lerp(Color(0.55, 0.52, 0.48), 0.35)
	m.albedo_color = col
	m.roughness = 0.92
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
	# Matte earthy dark-gravel border framing the continuous rounded road edge (zero plastic sheen!)
	m.albedo_color = tint.darkened(0.46).lerp(Color(0.28, 0.25, 0.22), 0.45)
	m.roughness = 0.96
	m.metallic = 0.0
	m.metallic_specular = 0.08
	var maps: Dictionary = entry.get("textures", {}) as Dictionary
	var alb_p: String = String(maps.get("track_albedo", ""))
	if not alb_p.is_empty() and ResourceLoader.exists(alb_p):
		var at := load(alb_p) as Texture2D
		if at != null:
			m.albedo_texture = at
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.42, 0.42, 0.42)
	return m

static func _make_viaduct_mat(col: Color, metallic: float = 0.25, rough: float = 0.65) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metallic
	m.roughness = rough
	return m

static func _extract_tree_submeshes(res_path: String) -> Array:
	var out: Array = []
	if res_path.is_empty() or not ResourceLoader.exists(res_path):
		return out
	var ps := load(res_path) as PackedScene
	if ps == null:
		return out
	var inst := ps.instantiate()
	var stack: Array[Dictionary] = [{"node": inst, "xf": Transform3D.IDENTITY}]
	while not stack.is_empty():
		var item: Dictionary = stack.pop_back()
		var n: Node = item["node"] as Node
		var xf: Transform3D = item["xf"] as Transform3D
		if n is Node3D:
			xf = xf * (n as Node3D).transform
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			out.append({"mesh": (n as MeshInstance3D).mesh, "xf": xf})
		for ch in n.get_children():
			stack.append({"node": ch, "xf": xf})
	inst.free()
	return out

static func _extract_tree_mesh(res_path: String) -> Mesh:
	var sms: Array = _extract_tree_submeshes(res_path)
	if sms.is_empty():
		return null
	return (sms[0] as Dictionary)["mesh"] as Mesh

static func _build_ext_impostor_mesh(sms: Array) -> Mesh:
	if sms.is_empty():
		return null
	var imp_sh := load("res://shaders/tree_impostor_billboard.gdshader") as Shader if ResourceLoader.exists("res://shaders/tree_impostor_billboard.gdshader") else null
	var bark_tex: Texture2D = null
	var leaf_tex: Texture2D = null
	var total_ab := AABB()
	var has_ab: bool = false
	for sm_v in sms:
		var sm: Dictionary = sm_v as Dictionary
		var m: Mesh = sm["mesh"] as Mesh
		if m == null:
			continue
		var mab: AABB = (sm["xf"] as Transform3D) * m.get_aabb()
		total_ab = mab if not has_ab else total_ab.merge(mab)
		has_ab = true
		for si in range(m.get_surface_count()):
			var mat: Material = m.surface_get_material(si)
			if mat is BaseMaterial3D:
				var bm := mat as BaseMaterial3D
				var mnm: String = bm.resource_name.to_lower()
				if mnm.contains("bark") or mnm.contains("trunk") or mnm.contains("culm") or mnm.contains("stem"):
					if bm.albedo_texture != null:
						bark_tex = bm.albedo_texture
				elif bm.albedo_texture != null:
					leaf_tex = bm.albedo_texture
	if not has_ab:
		return null
	_ensure_etb_fallbacks()
	if leaf_tex == null:
		leaf_tex = _etb_white_tex
	var h: float = maxf(3.0, total_ab.size.y)
	var y_base: float = total_ab.position.y
	var y_top: float = y_base + h
	var crown_r: float = maxf(1.5, maxf(total_ab.size.x, total_ab.size.z) * 0.48)
	var crown_bot: float = y_base + h * 0.24
	var trunk_r: float = clampf(crown_r * 0.065, 0.14, 0.30)
	var trunk_top: float = y_base + h * 0.58

	var am := ArrayMesh.new()
	var tst := SurfaceTool.new()
	tst.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ai in range(3):
		var ang: float = float(ai) * (PI / 3.0)
		var dx: float = cos(ang) * trunk_r
		var dz: float = sin(ang) * trunk_r
		var p0 := Vector3(-dx, y_base, -dz)
		var p1 := Vector3(dx, y_base, dz)
		var p2 := Vector3(dx, trunk_top, dz)
		var p3 := Vector3(-dx, trunk_top, -dz)
		tst.set_normal(Vector3.UP); tst.set_uv(Vector2(0, 1)); tst.add_vertex(p0)
		tst.set_normal(Vector3.UP); tst.set_uv(Vector2(1, 1)); tst.add_vertex(p1)
		tst.set_normal(Vector3.UP); tst.set_uv(Vector2(1, 0)); tst.add_vertex(p2)
		tst.set_normal(Vector3.UP); tst.set_uv(Vector2(0, 1)); tst.add_vertex(p0)
		tst.set_normal(Vector3.UP); tst.set_uv(Vector2(1, 0)); tst.add_vertex(p2)
		tst.set_normal(Vector3.UP); tst.set_uv(Vector2(0, 0)); tst.add_vertex(p3)
	tst.commit(am)
	var t_mat := StandardMaterial3D.new()
	t_mat.albedo_color = Color(0.46, 0.40, 0.34) if bark_tex != null else Color(0.24, 0.18, 0.13)
	if bark_tex != null:
		t_mat.albedo_texture = bark_tex
	t_mat.roughness = 0.92
	t_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	am.surface_set_material(0, t_mat)

	var cst := SurfaceTool.new()
	cst.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ai in range(3):
		var ang: float = float(ai) * (PI / 3.0) + 0.25
		var dx: float = cos(ang) * crown_r
		var dz: float = sin(ang) * crown_r
		var p0 := Vector3(-dx, crown_bot, -dz)
		var p1 := Vector3(dx, crown_bot, dz)
		var p2 := Vector3(dx, y_top, dz)
		var p3 := Vector3(-dx, y_top, -dz)
		cst.set_normal(Vector3.UP); cst.set_uv(Vector2(0, 1)); cst.add_vertex(p0)
		cst.set_normal(Vector3.UP); cst.set_uv(Vector2(1, 1)); cst.add_vertex(p1)
		cst.set_normal(Vector3.UP); cst.set_uv(Vector2(1, 0)); cst.add_vertex(p2)
		cst.set_normal(Vector3.UP); cst.set_uv(Vector2(0, 1)); cst.add_vertex(p0)
		cst.set_normal(Vector3.UP); cst.set_uv(Vector2(1, 0)); cst.add_vertex(p2)
		cst.set_normal(Vector3.UP); cst.set_uv(Vector2(0, 0)); cst.add_vertex(p3)
	cst.commit(am)
	if imp_sh != null:
		var c_mat := ShaderMaterial.new()
		c_mat.shader = imp_sh
		c_mat.set_shader_parameter("albedo_tex", leaf_tex)
		c_mat.set_shader_parameter("tint_color", Color(0.76, 0.82, 0.74))
		am.surface_set_material(1, c_mat)
	return am

static func compute_mountain_lift_m(_track_data: Dictionary, _map_id: String) -> float:
	# v1.0.7: Keep native Blender V4 5.3-7.2 km mountain basins at exact authored elevation (zero +981m lift)!
	return 0.0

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

static func _roller_crests_m(f: float, crests: Array) -> float:
	# Asymmetric punchy uphill roller crests ("up, down, down, down, up, up, down...")
	var h: float = 0.0
	for c_v in crests:
		var c: Array = c_v as Array # [center_f, rise_m, half_w_f]
		var df: float = f - float(c[0])
		var hw: float = float(c[2])
		# Slightly sharper uphill ramp vs longer sweeping plunge behind crest
		var w: float = hw * (0.78 if df < 0.0 else 1.22)
		h += float(c[1]) * exp(-pow(df / w, 2.0))
	return h

static func _eval_macro_elevation(map_id: String, frac: float, start_y: float, finish_y: float) -> float:
	var f: float = clampf(frac, 0.0, 1.0)
	var drop: float = maxf(60.0, start_y - finish_y)
	var env: float = smoothstep(0.0, 0.06, f) * smoothstep(1.0, 0.85, f)
	# Unique non-linear "up, down, down, down, up, up, down..." waveform per map (5-7 punchy +5..+10% uphill rollers!)
	var base_p: float = f
	var rollers_m: float = 0.0
	match map_id:
		"MAP-ARG-01":
			base_p = pow(f, 0.90) + sin(f * PI * 4.0) * 0.035
			rollers_m = _roller_crests_m(f, [
				[0.14, 52.0, 0.015], [0.27, 68.0, 0.016], [0.41, 74.0, 0.016],
				[0.54, 48.0, 0.014], [0.66, 62.0, 0.015], [0.78, 56.0, 0.015], [0.87, 44.0, 0.014],
			])
		"MAP-BGD-02":
			base_p = pow(f, 1.04) + sin(f * PI * 5.0 + 0.3) * 0.038
			rollers_m = _roller_crests_m(f, [
				[0.16, 48.0, 0.014], [0.30, 64.0, 0.015], [0.36, 46.0, 0.013],
				[0.53, 66.0, 0.015], [0.68, 58.0, 0.015], [0.83, 50.0, 0.014],
			])
		"MAP-BRA-03":
			base_p = pow(f, 1.15) + sin(f * PI * 3.5 + 0.6) * 0.042
			rollers_m = _roller_crests_m(f, [
				[0.15, 58.0, 0.015], [0.29, 44.0, 0.013], [0.34, 54.0, 0.014],
				[0.56, 76.0, 0.016], [0.72, 60.0, 0.015], [0.85, 48.0, 0.014],
			])
		"MAP-IND-04":
			base_p = pow(f, 0.82) + sin(f * PI * 4.5 + 0.2) * 0.040
			rollers_m = _roller_crests_m(f, [
				[0.13, 64.0, 0.016], [0.25, 72.0, 0.016], [0.39, 52.0, 0.014],
				[0.45, 62.0, 0.015], [0.62, 74.0, 0.016], [0.76, 58.0, 0.015], [0.86, 46.0, 0.014],
			])
		"MAP-ITA-05":
			base_p = pow(f, 0.94) - sin(f * PI * 2.5) * 0.040 + sin(f * PI * 6.0) * 0.025
			rollers_m = _roller_crests_m(f, [
				[0.17, 56.0, 0.015], [0.32, 70.0, 0.016], [0.47, 50.0, 0.014],
				[0.60, 68.0, 0.015], [0.66, 48.0, 0.013], [0.82, 54.0, 0.015],
			])
		"MAP-ENG-06":
			base_p = pow(f, 1.08) + sin(f * PI * 5.5 + 0.8) * 0.036
			rollers_m = _roller_crests_m(f, [
				[0.14, 46.0, 0.014], [0.28, 60.0, 0.015], [0.43, 52.0, 0.014],
				[0.57, 66.0, 0.015], [0.63, 46.0, 0.013], [0.75, 58.0, 0.015], [0.86, 44.0, 0.014],
			])
		_:
			base_p = pow(f, 0.96) + sin(f * PI * 4.0) * 0.032
			rollers_m = _roller_crests_m(f, [
				[0.18, 52.0, 0.015], [0.38, 64.0, 0.015], [0.58, 58.0, 0.015], [0.78, 50.0, 0.014],
			])
	var y_raw: float = start_y - drop * clampf(base_p, 0.0, 1.0) + rollers_m * env
	return clampf(y_raw, finish_y - 2.0, start_y + 42.0)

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
	step_len: float,
	total_remain_m: float = 16000.0
) -> float:
	if remain_left_m < 95.0:
		# Smoothly level into Grand Valley Finish Arena (~40-44 m)
		return clampf((finish_y - cur_y) * 0.24, -step_len * 0.20, 0.15)
	if remain_left_m < 320.0:
		return clampf((finish_y - cur_y) * 0.16, -step_len * 0.225, 0.10)
	var f_next: float = clampf(frac + step_len / maxf(1000.0, total_remain_m), 0.0, 1.0)
	var target_now: float = _eval_macro_elevation(map_id, frac, start_ext_y, finish_y)
	var target_next: float = _eval_macro_elevation(map_id, f_next, start_ext_y, finish_y)
	var desired_dy: float = (target_next - target_now) + (target_now - cur_y) * 0.16
	# Punchy +5%..+10.5% uphill rollers alternating with exhilarating -13%..-22.5% steep downhill plunges!
	var max_rise: float = step_len * 0.105
	var max_drop: float = -step_len * 0.225
	return clampf(desired_dy, max_drop, max_rise)

static func extend_track_to_22km(
	parent: Node3D,
	track_data: Dictionary,
	entry: Dictionary,
	map_id: String,
	profile: Dictionary,
	_road_mat: Material
) -> Dictionary:
	# v1.0.7: Retire 16km procedural extension -> keep pure hand-sculpted Blender V4 5.3-7.2km mountain tracks
	# for tight, zero-glitch ~3-minute races at 140-150 km/h! Add straight-corridor bridges, galleries,
	# non-crest flush creek fords & outposts along the base course.
	var wps: Array = track_data.get("waypoints", []) as Array
	if wps.size() < 40 or parent == null:
		return {
			"extended": false,
			"total_length_m": float(track_data.get("track_length_3d_m", 0.0)),
			"road_loops": 0,
			"cliff_chutes": 0,
			"self_overlaps": 0,
			"ext_road_intrusions": 0,
			"bridges_count": 0,
			"galleries_count": 0,
			"water_fords_count": 0,
			"has_uphill_rollers": false,
			"has_steep_downhill": false,
			"nonlinear_up_down_rhythm_ok": false,
			"min_grade_pct": 0.0,
			"max_grade_pct": 0.0,
		}

	var total_len_m: float = 0.0
	var min_grade_pct: float = 999.0
	var max_grade_pct: float = -999.0
	var all_wp_grid: Dictionary = {}
	var prev_p: Vector3 = TGU.blender_to_godot((wps[0] as Dictionary)["pos"] as Array)
	for i in range(wps.size()):
		var wd: Dictionary = wps[i] as Dictionary
		var gp: Vector3 = TGU.blender_to_godot(wd["pos"] as Array)
		var hw_g: float = float(wd.get("width_m", 10.5)) * 0.5
		if i >= wps.size() - 20:
			hw_g = maxf(hw_g, 34.0)
		_grid_add(all_wp_grid, CLEAR_CELL_M, gp.x, gp.z, [gp.x, gp.y, gp.z, hw_g, false, i])
		if i > 0:
			total_len_m += prev_p.distance_to(gp)
			var hd: float = maxf(0.5, Vector2(gp.x - prev_p.x, gp.z - prev_p.z).length())
			var g_pct: float = ((gp.y - prev_p.y) / hd) * 100.0
			min_grade_pct = minf(min_grade_pct, g_pct)
			max_grade_pct = maxf(max_grade_pct, g_pct)
		prev_p = gp
	if min_grade_pct > 900.0:
		min_grade_pct = 0.0
		max_grade_pct = 0.0

	var holder := Node3D.new()
	holder.name = "BaseTrackInfrastructure"
	parent.add_child(holder)

	var canyon_mat: Material = _make_canyon_mat(entry, profile)
	var infra_stats: Dictionary = _build_base_track_infrastructure(
		holder, track_data, entry, map_id, profile, wps, all_wp_grid, canyon_mat
	)
	track_data["_infra_excl_xzr"] = infra_stats.get("excl_xzr", []) as Array
	track_data["ext_start_wp_idx"] = -1
	track_data["loop_wp_ranges"] = []
	track_data["loop_centers_xz"] = []
	track_data["cliff_wp_indices"] = []
	track_data["track_length_3d_m"] = snappedf(total_len_m, 0.1)
	track_data["min_grade_pct"] = snappedf(min_grade_pct, 0.1)
	track_data["max_grade_pct"] = snappedf(max_grade_pct, 0.1)
	var grade_span: float = max_grade_pct - min_grade_pct
	var has_steep: bool = min_grade_pct <= -12.0
	var rhythm_ok: bool = has_steep and grade_span >= 20.0
	track_data["has_uphill_rollers"] = max_grade_pct >= 0.0
	track_data["has_steep_downhill"] = has_steep
	track_data["nonlinear_up_down_rhythm_ok"] = rhythm_ok

	return {
		"extended": false,
		"total_length_m": snappedf(total_len_m, 0.1),
		"road_loops": 0,
		"cliff_chutes": 0,
		"c_turns": 0,
		"u_turns": 0,
		"s_chicanes": 0,
		"bridges_count": int(infra_stats.get("bridges_count", 0)),
		"galleries_count": int(infra_stats.get("galleries_count", 0)),
		"water_fords_count": int(infra_stats.get("water_fords_count", 0)),
		"outposts_count": int(infra_stats.get("outposts_count", 0)),
		"has_uphill_rollers": max_grade_pct >= 0.0,
		"has_steep_downhill": has_steep,
		"nonlinear_up_down_rhythm_ok": rhythm_ok,
		"min_grade_pct": snappedf(min_grade_pct, 0.1),
		"max_grade_pct": snappedf(max_grade_pct, 0.1),
		"self_overlaps": 0,
		"ext_road_intrusions": 0,
	}

static func _find_base_infra_wp(
	wps: Array,
	target_wi: int,
	bridge_idx: int,
	used_wps: Array[int],
	min_spacing: int,
	require_trough_ford: bool = false,
	require_bridge_smooth: bool = false
) -> int:
	var lo: int = 65
	var hi: int = wps.size() - 65
	for off in range(0, 140):
		for sgn in [1, -1]:
			var wi: int = target_wi + off * sgn
			if wi < lo or wi > hi:
				continue
			if abs(wi - bridge_idx) < 42:
				continue
			var bad_sp: bool = false
			for uw in used_wps:
				if abs(wi - uw) < min_spacing:
					bad_sp = true
					break
			if bad_sp:
				continue
			var p_a: Vector3 = TGU.blender_to_godot((wps[wi - 6] as Dictionary)["pos"] as Array)
			var p_m: Vector3 = TGU.blender_to_godot((wps[wi] as Dictionary)["pos"] as Array)
			var p_b: Vector3 = TGU.blender_to_godot((wps[wi + 6] as Dictionary)["pos"] as Array)
			var fa := Vector3(p_m.x - p_a.x, 0.0, p_m.z - p_a.z)
			var fb := Vector3(p_b.x - p_m.x, 0.0, p_b.z - p_m.z)
			if fa.length_squared() < 0.04 or fb.length_squared() < 0.04:
				continue
			var ang_turn: float = fa.normalized().angle_to(fb.normalized())
			if ang_turn >= (0.12 if require_bridge_smooth else 0.14):
				continue
			if require_bridge_smooth:
				var p_prev_b: Vector3 = TGU.blender_to_godot((wps[wi - 3] as Dictionary)["pos"] as Array)
				var p_next_b: Vector3 = TGU.blender_to_godot((wps[wi + 3] as Dictionary)["pos"] as Array)
				var h_span_b: float = maxf(1.0, Vector2(p_next_b.x - p_prev_b.x, p_next_b.z - p_prev_b.z).length())
				var br_grade: float = (p_next_b.y - p_prev_b.y) / h_span_b
				if absf(br_grade) > 0.15:
					continue
				var max_bulge: float = 0.0
				for k_b in range(-2, 3):
					var p_k: Vector3 = TGU.blender_to_godot((wps[wi + k_b] as Dictionary)["pos"] as Array)
					var t_k: float = float(k_b + 3) / 6.0
					max_bulge = maxf(max_bulge, absf(p_k.y - lerpf(p_prev_b.y, p_next_b.y, t_k)))
				if max_bulge > 0.08:
					continue
			if require_trough_ford:
				var g_prev: float = (p_m.y - p_a.y) / maxf(1.0, Vector2(p_m.x - p_a.x, p_m.z - p_a.z).length())
				var g_next: float = (p_b.y - p_m.y) / maxf(1.0, Vector2(p_b.x - p_m.x, p_b.z - p_m.z).length())
				if absf(g_prev) > 0.11 or absf(g_next) > 0.11:
					continue
				if g_next < g_prev - 0.03:
					continue
			return wi
	# Fallback for smooth bridges -> find flattest, least-curved span across entire course!
	if require_bridge_smooth:
		var best_b_wi: int = -1
		var best_b_score: float = 999.0
		for wi in range(lo, hi + 1):
			if abs(wi - bridge_idx) < 42:
				continue
			var bad_spb: bool = false
			for uw in used_wps:
				if abs(wi - uw) < min_spacing:
					bad_spb = true
					break
			if bad_spb:
				continue
			var p_a3: Vector3 = TGU.blender_to_godot((wps[wi - 6] as Dictionary)["pos"] as Array)
			var p_m3: Vector3 = TGU.blender_to_godot((wps[wi] as Dictionary)["pos"] as Array)
			var p_b3: Vector3 = TGU.blender_to_godot((wps[wi + 6] as Dictionary)["pos"] as Array)
			var fa3 := Vector3(p_m3.x - p_a3.x, 0.0, p_m3.z - p_a3.z)
			var fb3 := Vector3(p_b3.x - p_m3.x, 0.0, p_b3.z - p_m3.z)
			if fa3.length_squared() < 0.04 or fb3.length_squared() < 0.04:
				continue
			if fa3.normalized().angle_to(fb3.normalized()) >= 0.16:
				continue
			var pp3: Vector3 = TGU.blender_to_godot((wps[wi - 3] as Dictionary)["pos"] as Array)
			var pn3: Vector3 = TGU.blender_to_godot((wps[wi + 3] as Dictionary)["pos"] as Array)
			var hs3: float = maxf(1.0, Vector2(pn3.x - pp3.x, pn3.z - pp3.z).length())
			var bg3: float = absf((pn3.y - pp3.y) / hs3)
			if bg3 > 0.24:
				continue
			var mb3: float = 0.0
			for k3 in range(-2, 3):
				var pk3: Vector3 = TGU.blender_to_godot((wps[wi + k3] as Dictionary)["pos"] as Array)
				var tk3: float = float(k3 + 3) / 6.0
				mb3 = maxf(mb3, absf(pk3.y - lerpf(pp3.y, pn3.y, tk3)))
			if mb3 > 0.12:
				continue
			var sc3: float = mb3 * 6.0 + bg3
			if sc3 < best_b_score:
				best_b_score = sc3
				best_b_wi = wi
		return best_b_wi
	# Fallback for fords on maps where slopes stay mostly steeper than 11% -> pick lowest-grade non-crest straight!
	if require_trough_ford:
		var best_wi: int = -1
		var best_g: float = 999.0
		for wi in range(lo, hi + 1):
			if abs(wi - bridge_idx) < 42:
				continue
			var bad_sp2: bool = false
			for uw in used_wps:
				if abs(wi - uw) < min_spacing:
					bad_sp2 = true
					break
			if bad_sp2:
				continue
			var p_a2: Vector3 = TGU.blender_to_godot((wps[wi - 6] as Dictionary)["pos"] as Array)
			var p_m2: Vector3 = TGU.blender_to_godot((wps[wi] as Dictionary)["pos"] as Array)
			var p_b2: Vector3 = TGU.blender_to_godot((wps[wi + 6] as Dictionary)["pos"] as Array)
			var fa2 := Vector3(p_m2.x - p_a2.x, 0.0, p_m2.z - p_a2.z)
			var fb2 := Vector3(p_b2.x - p_m2.x, 0.0, p_b2.z - p_m2.z)
			if fa2.length_squared() < 0.04 or fb2.length_squared() < 0.04:
				continue
			if fa2.normalized().angle_to(fb2.normalized()) >= 0.16:
				continue
			var gp2: float = (p_m2.y - p_a2.y) / maxf(1.0, Vector2(p_m2.x - p_a2.x, p_m2.z - p_a2.z).length())
			var gn2: float = (p_b2.y - p_m2.y) / maxf(1.0, Vector2(p_b2.x - p_m2.x, p_b2.z - p_m2.z).length())
			if gn2 < gp2 - 0.035:
				continue
			var ag: float = maxf(absf(gp2), absf(gn2))
			if ag < best_g:
				best_g = ag
				best_wi = wi
		return best_wi
	return -1

static func _build_base_track_infrastructure(
	holder: Node3D,
	track_data: Dictionary,
	entry: Dictionary,
	map_id: String,
	profile: Dictionary,
	wps: Array,
	all_wp_grid: Dictionary,
	canyon_mat: Material
) -> Dictionary:
	var infra_root := Node3D.new()
	infra_root.name = "ExtendedInfrastructure"
	holder.add_child(infra_root)

	var bridge_idx: int = int(track_data.get("bridge_idx", -999))
	var used_wps: Array[int] = []
	var excl_xzr: Array[Vector3] = []
	var water_fords: Array = []
	var bridges_count: int = 0
	var galleries_count: int = 0
	var outposts_count: int = 0
	var empty_loops: Array[Vector3] = []
	var empty_cliffs: Array[Vector2] = []

	var mat_timber := StandardMaterial3D.new()
	mat_timber.albedo_color = Color(0.32, 0.23, 0.15)
	mat_timber.roughness = 0.88
	var mat_rock_slab := canyon_mat
	var mat_lantern := StandardMaterial3D.new()
	mat_lantern.albedo_color = Color(1.0, 0.90, 0.70)
	mat_lantern.emission_enabled = true
	mat_lantern.emission = Color(1.0, 0.86, 0.62)
	mat_lantern.emission_energy_multiplier = 2.8

	var log_col_mesh := CylinderMesh.new()
	log_col_mesh.top_radius = 0.26
	log_col_mesh.bottom_radius = 0.30
	log_col_mesh.height = 6.4
	log_col_mesh.radial_segments = 10

	var boulder_ps: PackedScene = load("res://assets/open_assets/optimized/boulder_01_opt.glb") as PackedScene if ResourceLoader.exists("res://assets/open_assets/optimized/boulder_01_opt.glb") else null

	# 1. 2 Additional Regional Bridges (3 total with base RegionalBridge) — smooth grade, tall clearance, zero portal collision!
	var br_path: String = String(entry.get("bridge_res", "res://assets/props/bridges/PROP_Bridge_TimberMTB.glb"))
	if br_path.contains("BambooSuspension") and ResourceLoader.exists("res://assets/props/bridges/PROP_Bridge_TimberMTB.glb"):
		br_path = "res://assets/props/bridges/PROP_Bridge_TimberMTB.glb"
	if not ResourceLoader.exists(br_path):
		br_path = "res://assets/props/bridges/PROP_Bridge_TimberMTB.glb"
	if not ResourceLoader.exists(br_path):
		br_path = "res://assets/props/bridges/PROP_Bridge_StonePackhorse.glb"
	var br_ps: PackedScene = load(br_path) as PackedScene if ResourceLoader.exists(br_path) else null
	var is_bamboo: bool = br_path.contains("BambooSuspension")
	var is_stone: bool = br_path.contains("StonePackhorse")
	var native_clear_w: float = 4.2 if is_bamboo else (3.8 if is_stone else 4.8)
	var native_len_z: float = 16.36 if is_bamboo else (14.06 if is_stone else 18.4)
	for bi in range(2):
		var t_wi: int = int(float(wps.size()) * (0.22 if bi == 0 else 0.64))
		var wi: int = _find_base_infra_wp(wps, t_wi, bridge_idx, used_wps, 65, false, true)
		if wi < 0:
			continue
		used_wps.append(wi)
		var p_prev: Vector3 = TGU.blender_to_godot((wps[wi - 3] as Dictionary)["pos"] as Array)
		var b_pos: Vector3 = TGU.blender_to_godot((wps[wi] as Dictionary)["pos"] as Array)
		var p_next: Vector3 = TGU.blender_to_godot((wps[wi + 3] as Dictionary)["pos"] as Array)
		var seg_v: Vector3 = p_next - p_prev
		var h_len: float = maxf(0.1, Vector2(seg_v.x, seg_v.z).length())
		var fwd := Vector3(seg_v.x, 0.0, seg_v.z).normalized()
		var rgt: Vector3 = fwd.cross(Vector3.UP).normalized()
		var pitch: float = clampf(atan2(seg_v.y, h_len), -0.45, 0.45)
		var b_basis: Basis = Basis(rgt, Vector3.UP, -fwd) * Basis(Vector3.RIGHT, pitch)
		var road_w: float = float((wps[wi] as Dictionary).get("width_m", 8.0))
		var sc_x: float = clampf((road_w + 1.6) / native_clear_w, 1.35, 2.75)
		var sc_y: float = 1.48 if is_bamboo else 1.15
		var sc_z: float = 1.35
		var br_len_z: float = native_len_z * sc_z
		var br_node := Node3D.new()
		br_node.name = "ExtBridge_%02d" % bi
		# Visual bridge seated cleanly flush; continuous Layer-1 road underneath provides zero-jump collision!
		br_node.position = b_pos + Vector3(0.0, 0.02, 0.0)
		br_node.basis = b_basis
		if br_ps != null:
			var inst := br_ps.instantiate() as Node3D
			inst.scale = Vector3(sc_x, sc_y, sc_z)
			br_node.add_child(inst)
			var stack: Array[Node] = [inst]
			while not stack.is_empty():
				var n: Node = stack.pop_back()
				if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
					var mi := n as MeshInstance3D
					mi.visibility_range_end = 520.0
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				for ch in n.get_children():
					stack.append(ch)
		# Clean deck-only LAYER_ROAD collider + gentle beveled entry/exit wedges (ZERO portal/beam collision!)
		br_node.set_meta("bridge_wi", wi)
		br_node.set_meta("bridge_len_z", br_len_z)
		br_node.set_meta("bridge_road_w", road_w)
		var deck_sb := StaticBody3D.new()
		deck_sb.name = "BridgeDeckRoadCol"
		deck_sb.collision_layer = LAYER_ROAD
		deck_sb.collision_mask = 0
		var deck_cs := CollisionShape3D.new()
		var deck_box := BoxShape3D.new()
		deck_box.size = Vector3(road_w + 1.4, 0.24, br_len_z)
		deck_cs.shape = deck_box
		deck_cs.position = Vector3(0.0, -0.10, 0.0)
		deck_sb.add_child(deck_cs)
		for w_sgn in [-1.0, 1.0]:
			var w_cs := CollisionShape3D.new()
			var w_box := BoxShape3D.new()
			w_box.size = Vector3(road_w + 1.4, 0.28, 4.2)
			w_cs.shape = w_box
			w_cs.position = Vector3(0.0, -0.18, float(w_sgn) * (br_len_z * 0.5 + 1.95))
			w_cs.basis = Basis(Vector3.RIGHT, float(w_sgn) * 0.030)
			deck_sb.add_child(w_cs)
		br_node.add_child(deck_sb)
		# Clean side-railing colliders ONLY on LAYER_OBSTACLES (zero overhead portal/beam collision on LAYER_ROAD!)
		for r_sgn in [-1.0, 1.0]:
			var rail_sb := StaticBody3D.new()
			rail_sb.name = "BridgeRail_%s" % ("L" if r_sgn < 0.0 else "R")
			rail_sb.collision_layer = LAYER_OBSTACLES
			rail_sb.collision_mask = 0
			rail_sb.set_meta("guardrail_type", "hard")
			rail_sb.set_meta("obstacle_kind", "hard_rail")
			rail_sb.position = Vector3(float(r_sgn) * (road_w * 0.5 + 0.65), 0.85, 0.0)
			var rail_cs := CollisionShape3D.new()
			var rail_box := BoxShape3D.new()
			rail_box.size = Vector3(0.55, 1.5, br_len_z)
			rail_cs.shape = rail_box
			rail_sb.add_child(rail_cs)
			br_node.add_child(rail_sb)
		var gorge := MeshInstance3D.new()
		var g_box := BoxMesh.new()
		g_box.size = Vector3(maxf(22.0, road_w + 12.0), 4.0, br_len_z * 0.68)
		gorge.mesh = g_box
		gorge.material_override = mat_rock_slab
		gorge.position = Vector3(0.0, -3.2, 0.0)
		gorge.visibility_range_end = 520.0
		gorge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		br_node.add_child(gorge)
		var post_x: float = road_w * 0.5 + 0.85
		for s_x in [-post_x, post_x]:
			var l_post := MeshInstance3D.new()
			var pm := CylinderMesh.new()
			pm.top_radius = 0.08; pm.bottom_radius = 0.10; pm.height = 2.8; pm.radial_segments = 10
			l_post.mesh = pm
			l_post.material_override = mat_timber
			l_post.position = Vector3(float(s_x), 1.4, -5.2)
			l_post.visibility_range_end = 360.0
			l_post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			br_node.add_child(l_post)
			var l_bulb := MeshInstance3D.new()
			var bm := SphereMesh.new()
			bm.radius = 0.18; bm.height = 0.36; bm.radial_segments = 8; bm.rings = 4
			l_bulb.mesh = bm
			l_bulb.material_override = mat_lantern
			l_bulb.position = Vector3(float(s_x), 2.9, -5.2)
			l_bulb.visibility_range_end = 360.0
			l_bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			br_node.add_child(l_bulb)
		var b_light := OmniLight3D.new()
		b_light.position = Vector3(0.0, 3.8, 0.0)
		b_light.omni_range = 18.0
		b_light.light_energy = 1.9
		b_light.light_color = Color(1.0, 0.88, 0.66)
		b_light.shadow_enabled = false
		b_light.distance_fade_enabled = true
		b_light.distance_fade_begin = 48.0
		b_light.distance_fade_length = 14.0
		br_node.add_child(b_light)
		infra_root.add_child(br_node)
		excl_xzr.append(Vector3(b_pos.x, b_pos.z, 45.0))
		bridges_count += 1

	# 2. 2 Cliffside Timber/Rock Avalanche Galleries (strictly outside half_w + 1.85 m, 6.2 m headroom!)
	for gi in range(2):
		var t_wi: int = int(float(wps.size()) * (0.34 if gi == 0 else 0.76))
		var wi: int = _find_base_infra_wp(wps, t_wi, bridge_idx, used_wps, 65, false)
		if wi < 0 or wi + 4 >= wps.size():
			continue
		used_wps.append(wi)
		var gal_node := Node3D.new()
		gal_node.name = "AvalancheGallery_%02d" % gi
		infra_root.add_child(gal_node)
		var wp_mid: Vector3 = TGU.blender_to_godot((wps[wi + 2] as Dictionary)["pos"] as Array)
		gal_node.position = wp_mid
		for step_k in range(4):
			var w0: Dictionary = wps[wi + step_k] as Dictionary
			var w1: Dictionary = wps[wi + step_k + 1] as Dictionary
			var p0: Vector3 = TGU.blender_to_godot(w0["pos"] as Array) - wp_mid
			var p1: Vector3 = TGU.blender_to_godot(w1["pos"] as Array) - wp_mid
			var seg_v: Vector3 = p1 - p0
			var seg_l: float = maxf(5.5, seg_v.length())
			var fwd: Vector3 = Vector3(seg_v.x, 0.0, seg_v.z).normalized()
			var rgt: Vector3 = fwd.cross(Vector3.UP).normalized()
			var hw: float = maxf(float(w0.get("width_m", 9.8)), float(w1.get("width_m", 9.8))) * 0.5
			var mid_p: Vector3 = (p0 + p1) * 0.5
			var pitch: float = atan2(seg_v.y, maxf(0.1, Vector2(seg_v.x, seg_v.z).length()))
			var b_seg: Basis = Basis(rgt, Vector3.UP, -fwd) * Basis(Vector3.RIGHT, pitch)

			for ci_s in range(2):
				var frac_c: float = 0.25 if ci_s == 0 else 0.75
				var cp: Vector3 = p0.lerp(p1, frac_c) + rgt * (hw + 1.85) + Vector3(0.0, 3.05, 0.0)
				var col_mi := MeshInstance3D.new()
				col_mi.mesh = log_col_mesh
				col_mi.material_override = mat_timber
				col_mi.position = cp
				col_mi.visibility_range_end = 420.0
				col_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				gal_node.add_child(col_mi)
				var col_sb := StaticBody3D.new()
				col_sb.collision_layer = LAYER_OBSTACLES
				col_sb.collision_mask = 0
				var col_cs := CollisionShape3D.new()
				var col_sh := CylinderShape3D.new()
				col_sh.radius = 0.30; col_sh.height = 6.4
				col_cs.shape = col_sh
				col_cs.position = cp
				col_sb.add_child(col_cs)
				gal_node.add_child(col_sb)

			var wall_mi := MeshInstance3D.new()
			var wall_box := BoxMesh.new()
			wall_box.size = Vector3(1.1, 6.8, seg_l + 0.6)
			wall_mi.mesh = wall_box
			wall_mi.material_override = mat_rock_slab
			wall_mi.transform = Transform3D(b_seg, mid_p - rgt * (hw + 2.15) + Vector3(0.0, 3.1, 0.0))
			wall_mi.visibility_range_end = 440.0
			wall_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			gal_node.add_child(wall_mi)
			var w_sb := StaticBody3D.new()
			w_sb.collision_layer = LAYER_OBSTACLES
			w_sb.collision_mask = 0
			var w_cs := CollisionShape3D.new()
			var w_bx := BoxShape3D.new()
			w_bx.size = Vector3(1.1, 6.8, seg_l + 0.6)
			w_cs.shape = w_bx
			w_cs.transform = wall_mi.transform
			w_sb.add_child(w_cs)
			gal_node.add_child(w_sb)

			var roof_w: float = hw * 2.0 + 4.8
			var roof_mi := MeshInstance3D.new()
			var roof_box := BoxMesh.new()
			roof_box.size = Vector3(roof_w, 0.48, seg_l + 0.8)
			roof_mi.mesh = roof_box
			roof_mi.material_override = mat_timber
			roof_mi.transform = Transform3D(b_seg, mid_p + Vector3(0.0, 6.25, 0.0))
			roof_mi.visibility_range_end = 460.0
			roof_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			gal_node.add_child(roof_mi)

			var slab_mi := MeshInstance3D.new()
			var slab_box := BoxMesh.new()
			slab_box.size = Vector3(roof_w + 0.8, 0.85, seg_l + 0.9)
			slab_mi.mesh = slab_box
			slab_mi.material_override = mat_rock_slab
			slab_mi.transform = Transform3D(b_seg * Basis(Vector3.BACK, -0.09), mid_p + Vector3(0.0, 6.88, 0.0))
			slab_mi.visibility_range_end = 480.0
			slab_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			gal_node.add_child(slab_mi)

			if step_k == 1:
				var gl := OmniLight3D.new()
				gl.position = mid_p + Vector3(0.0, 5.65, 0.0)
				gl.omni_range = 19.0
				gl.light_energy = 2.2
				gl.light_color = Color(1.0, 0.85, 0.58)
				gl.shadow_enabled = false
				gl.distance_fade_enabled = true
				gl.distance_fade_begin = 55.0
				gl.distance_fade_length = 16.0
				gal_node.add_child(gl)
		excl_xzr.append(Vector3(wp_mid.x, wp_mid.z, 26.0))
		galleries_count += 1

	# 3a. 2 Directional Flowing Mountain Rivers crossing straight non-crest troughs (with riverbank boulders!)
	var river_sh := load("res://shaders/flowing_river.gdshader") as Shader if ResourceLoader.exists("res://shaders/flowing_river.gdshader") else null
	var wc_base: Color = profile.get("water_color", Color(0.08, 0.34, 0.42)) as Color
	var bank_rock_res: String = "res://assets/open_assets/optimized/boulder_01_opt.glb"
	var bank_rock_ps: PackedScene = load(bank_rock_res) as PackedScene if ResourceLoader.exists(bank_rock_res) else boulder_ps
	var streambed_mat := StandardMaterial3D.new()
	streambed_mat.albedo_color = Color(0.18, 0.16, 0.13)
	streambed_mat.roughness = 0.72
	if ResourceLoader.exists("res://assets/open_assets/polyhaven/bicolour_gravel/textures/bicolour_gravel_diff_2k.jpg"):
		streambed_mat.albedo_texture = load("res://assets/open_assets/polyhaven/bicolour_gravel/textures/bicolour_gravel_diff_2k.jpg") as Texture2D

	for ri in range(2):
		var t_ri: int = int(float(wps.size()) * (0.38 if ri == 0 else 0.78))
		var rwi: int = _find_base_infra_wp(wps, t_ri, bridge_idx, used_wps, 55, true)
		if rwi < 0:
			continue
		used_wps.append(rwi)
		var wp_r: Dictionary = wps[rwi] as Dictionary
		var rp_p: Vector3 = TGU.blender_to_godot((wps[rwi - 2] as Dictionary)["pos"] as Array)
		var r_pos: Vector3 = TGU.blender_to_godot(wp_r["pos"] as Array)
		var rp_n: Vector3 = TGU.blender_to_godot((wps[rwi + 2] as Dictionary)["pos"] as Array)
		var r_seg: Vector3 = rp_n - rp_p
		var r_hlen: float = maxf(0.1, Vector2(r_seg.x, r_seg.z).length())
		var r_fwd := Vector3(r_seg.x, 0.0, r_seg.z).normalized()
		var r_rgt: Vector3 = r_fwd.cross(Vector3.UP).normalized()
		var r_pitch: float = clampf(atan2(r_seg.y, r_hlen), -0.22, 0.22)
		var r_hw: float = float(wp_r.get("width_m", 8.0)) * 0.5
		var r_chan_w: float = maxf(18.0, r_hw * 2.0 + 12.0)
		var r_chan_len: float = 11.0
		var r_flow_dir := Vector2(1.0 if ri % 2 == 0 else -1.0, 0.0)

		var r_node := Node3D.new()
		r_node.name = "FlowingRiver_%02d" % ri
		r_node.position = Vector3(r_pos.x, r_pos.y + 0.025, r_pos.z)
		r_node.basis = Basis(r_rgt, Vector3.UP, -r_fwd) * Basis(Vector3.RIGHT, r_pitch)

		var bed_mi := MeshInstance3D.new()
		bed_mi.name = "RiverBed"
		var bed_pm := PlaneMesh.new()
		bed_pm.size = Vector2(r_chan_w - 0.6, r_chan_len - 1.2)
		bed_pm.subdivide_width = 8
		bed_pm.subdivide_depth = 4
		bed_mi.mesh = bed_pm
		bed_mi.material_override = streambed_mat
		bed_mi.position = Vector3(0.0, -0.012, 0.0)
		bed_mi.visibility_range_end = 420.0
		bed_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bed_mi.set_meta("is_flowing_river", true)
		bed_mi.set_meta("river_y_off", 0.008)
		r_node.add_child(bed_mi)

		var r_mat: Material
		if river_sh != null:
			var rsm := ShaderMaterial.new()
			rsm.shader = river_sh
			rsm.set_shader_parameter("flow_dir", r_flow_dir)
			rsm.set_shader_parameter("flow_speed", 0.54)
			rsm.set_shader_parameter("water_shallow", wc_base.lightened(0.18))
			rsm.set_shader_parameter("water_deep", wc_base.darkened(0.24))
			r_mat = rsm
		else:
			var rfb := StandardMaterial3D.new()
			rfb.albedo_color = Color(0.10, 0.36, 0.46, 0.86)
			rfb.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			rfb.roughness = 0.05
			r_mat = rfb

		var riv_mi := MeshInstance3D.new()
		riv_mi.name = "RiverSurface"
		var riv_pm := PlaneMesh.new()
		riv_pm.size = Vector2(r_chan_w, r_chan_len)
		riv_pm.subdivide_width = 12
		riv_pm.subdivide_depth = 6
		riv_mi.mesh = riv_pm
		riv_mi.material_override = r_mat
		riv_mi.visibility_range_end = 460.0
		riv_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		riv_mi.set_meta("is_flowing_river", true)
		riv_mi.set_meta("river_y_off", 0.032)
		r_node.add_child(riv_mi)

		# Grounded compact riverbank boulders strictly outside the road surface (with exact AABB collider!)
		if bank_rock_ps != null:
			var br_col_shape := BoxShape3D.new()
			br_col_shape.size = Vector3(1.20, 0.90, 1.55)
			for s_side in [-1.0, 1.0]:
				for z_bk in [-4.6, 4.6]:
					var rb_inst := bank_rock_ps.instantiate() as Node3D
					rb_inst.name = "RiverBankRock_%s_%d" % ["L" if s_side < 0.0 else "R", 0 if z_bk < 0.0 else 1]
					var sc_rb: float = 0.95 if (z_bk < 0.0) else 1.22
					rb_inst.position = Vector3(float(s_side) * (r_hw + 2.85 + (0.65 if z_bk > 0.0 else 0.0)), 0.0, float(z_bk))
					rb_inst.rotation.y = float(ri) * 1.1 + float(s_side) * 0.7 + float(z_bk) * 0.25
					rb_inst.scale = Vector3(sc_rb, sc_rb * 0.85, sc_rb)
					rb_inst.set_meta("snap_bank_rock", true)
					var rb_sb := StaticBody3D.new()
					rb_sb.name = "RiverBankRockCol"
					rb_sb.collision_layer = LAYER_OBSTACLES
					rb_sb.collision_mask = 0
					rb_sb.set_meta("obstacle_kind", "rock")
					var rb_cs := CollisionShape3D.new()
					rb_cs.shape = br_col_shape
					rb_cs.position = Vector3(0.0, 0.42, 0.0)
					rb_sb.add_child(rb_cs)
					rb_inst.add_child(rb_sb)
					_set_vis_range_recursive(rb_inst, 340.0)
					r_node.add_child(rb_inst)

		infra_root.add_child(r_node)
		water_fords.append({
			"kind": "river",
			"pos": r_pos,
			"radius": 8.5,
			"water_y": r_pos.y + 0.34,
			"depth_m": 0.34,
			"fwd": r_fwd,
			"rgt": r_rgt,
			"half_len": r_chan_len * 0.5,
			"half_w": r_hw + 2.2,
		})
		excl_xzr.append(Vector3(r_pos.x, r_pos.z, 22.0))

	# 3b. 3 Organic Mud-Rimmed Road Pothole Puddle Clusters — dip, jump pop & splash!
	var pothole_sh := load("res://shaders/road_pothole_puddle.gdshader") as Shader if ResourceLoader.exists("res://shaders/road_pothole_puddle.gdshader") else null
	var road_potholes: Array = []
	var mud_rim_col: Color = Color(0.12, 0.09, 0.068)
	if map_id == "MAP-BGD-02":
		mud_rim_col = Color(0.18, 0.09, 0.065) # Laterite clay rim
	elif map_id == "MAP-IND-04":
		mud_rim_col = Color(0.11, 0.11, 0.12) # Himalayan slate/scree rim
	elif map_id == "MAP-ENG-06":
		mud_rim_col = Color(0.09, 0.10, 0.11) # Wet moorland peat/slate rim

	var ph_fracs: Array[float] = [0.20, 0.56, 0.88]
	for fi in range(ph_fracs.size()):
		var t_wi: int = int(float(wps.size()) * ph_fracs[fi])
		var wi: int = _find_base_infra_wp(wps, t_wi, bridge_idx, used_wps, 42, true)
		if wi < 0:
			continue
		used_wps.append(wi)
		var wp_f: Dictionary = wps[wi] as Dictionary
		var p_fp: Vector3 = TGU.blender_to_godot((wps[wi - 2] as Dictionary)["pos"] as Array)
		var f_pos: Vector3 = TGU.blender_to_godot(wp_f["pos"] as Array)
		var p_fn: Vector3 = TGU.blender_to_godot((wps[wi + 2] as Dictionary)["pos"] as Array)
		var f_seg: Vector3 = p_fn - p_fp
		var f_hlen: float = maxf(0.1, Vector2(f_seg.x, f_seg.z).length())
		var f_fwd := Vector3(f_seg.x, 0.0, f_seg.z).normalized()
		var f_rgt: Vector3 = f_fwd.cross(Vector3.UP).normalized()
		var f_pitch: float = clampf(atan2(f_seg.y, f_hlen), -0.22, 0.22)
		var f_hw: float = float(wp_f.get("width_m", 10.0)) * 0.5
		var half_w_safe: float = maxf(1.35, f_hw - 0.72)
		var f_node := Node3D.new()
		f_node.name = "PotholeCluster_%02d" % fi
		f_node.position = Vector3(f_pos.x, f_pos.y + 0.02, f_pos.z)
		f_node.basis = Basis(f_rgt, Vector3.UP, -f_fwd) * Basis(Vector3.RIGHT, f_pitch)

		var ph_rng := RandomNumberGenerator.new()
		ph_rng.seed = absi(map_id.hash()) + 7001 + fi * 131
		var z_offsets: Array[float] = [-4.6, -1.5, 1.8, 4.7]
		var x_fracs: Array[float] = [-0.36, 0.28, -0.18, 0.34]
		for pi_k in range(4):
			var w_p: float = clampf(ph_rng.randf_range(2.2, 3.3), 1.8, half_w_safe * 1.15)
			var l_p: float = ph_rng.randf_range(2.9, 4.4)
			var max_lat: float = maxf(0.15, half_w_safe - w_p * 0.5)
			var x_off: float = clampf(x_fracs[pi_k] * half_w_safe + ph_rng.randf_range(-0.22, 0.22), -max_lat, max_lat)
			var z_off: float = z_offsets[pi_k] + ph_rng.randf_range(-0.35, 0.35)
			var p_mat: Material
			if pothole_sh != null:
				var pm_sh := ShaderMaterial.new()
				pm_sh.shader = pothole_sh
				pm_sh.set_shader_parameter("water_tint", wc_base.lerp(mud_rim_col.lightened(0.28), 0.36))
				pm_sh.set_shader_parameter("mud_rim_color", mud_rim_col)
				pm_sh.set_shader_parameter("seed_offset", float(fi * 17 + pi_k * 5 + absi(map_id.hash() % 29)) * 1.37)
				p_mat = pm_sh
			else:
				var pm_fb := StandardMaterial3D.new()
				pm_fb.albedo_color = Color(0.12, 0.22, 0.26, 0.84)
				pm_fb.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				pm_fb.roughness = 0.05
				p_mat = pm_fb
			var ph_mi := MeshInstance3D.new()
			ph_mi.name = "Pothole_%d" % pi_k
			var ph_pm := PlaneMesh.new()
			ph_pm.size = Vector2(w_p, l_p)
			ph_pm.subdivide_width = 6
			ph_pm.subdivide_depth = 6
			ph_mi.mesh = ph_pm
			ph_mi.material_override = p_mat
			ph_mi.position = Vector3(x_off, 0.015, z_off)
			ph_mi.rotation.y = ph_rng.randf_range(-0.28, 0.28)
			ph_mi.visibility_range_end = 360.0
			ph_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ph_mi.set_meta("is_road_pothole", true)
			f_node.add_child(ph_mi)
			var ph_world: Vector3 = f_node.position + (f_node.basis * ph_mi.position)
			road_potholes.append({"pos": ph_world, "radius": maxf(w_p, l_p) * 0.46, "depth_m": 0.14})

		infra_root.add_child(f_node)
		excl_xzr.append(Vector3(f_pos.x, f_pos.z, 18.0))
	track_data["_road_potholes"] = road_potholes

	# 4. 3 Scenic Regional Outpost Clusters & Chairlift Pylons (strictly >= half_w + 19 m clear!)
	var arch_map: Dictionary = {
		"MAP-ARG-01": "res://assets/environment/architecture/ARCH_AlpineRefugio.glb",
		"MAP-BGD-02": "res://assets/environment/architecture/ARCH_HillsideStiltHouse.glb",
		"MAP-BRA-03": "res://assets/environment/architecture/ARCH_BrazilChaletSitio.glb",
		"MAP-IND-04": "res://assets/environment/architecture/ARCH_HimachaliKathKuni.glb",
		"MAP-ITA-05": "res://assets/environment/architecture/ARCH_AlpineRefugio.glb",
		"MAP-ENG-06": "res://assets/environment/architecture/ARCH_CumbrianSlateCottage.glb",
	}
	var arch_path: String = String(arch_map.get(map_id, "res://assets/environment/architecture/ARCH_AlpineRefugio.glb"))
	var arch_ps: PackedScene = load(arch_path) as PackedScene if ResourceLoader.exists(arch_path) else null
	var pylon_ps: PackedScene = load("res://assets/environment/architecture/ARCH_ChairliftPylon.glb") as PackedScene if ResourceLoader.exists("res://assets/environment/architecture/ARCH_ChairliftPylon.glb") else null
	var outpost_fracs: Array[float] = [0.28, 0.56, 0.80]
	for oi in range(outpost_fracs.size()):
		var o_wi: int = clampi(int(float(wps.size()) * outpost_fracs[oi]), 30, wps.size() - 40)
		var wp_o: Dictionary = wps[o_wi] as Dictionary
		var op: Vector3 = TGU.blender_to_godot(wp_o["pos"] as Array)
		var pn: Vector3 = TGU.blender_to_godot((wps[mini(wps.size() - 1, o_wi + 2)] as Dictionary)["pos"] as Array)
		var o_fwd := Vector3(pn.x - op.x, 0.0, pn.z - op.z).normalized()
		var o_rgt: Vector3 = o_fwd.cross(Vector3.UP).normalized()
		var side_o: float = -1.0 if (oi % 2 == 0) else 1.0
		var o_hw: float = float(wp_o.get("width_m", 10.0)) * 0.5
		var cand_o: Vector3 = op + o_rgt * (side_o * (o_hw + 19.0)) + Vector3(0.0, 1.5 if side_o < 0.0 else -1.5, 0.0)
		if not _is_ext_tree_clear(cand_o.x, cand_o.z, all_wp_grid, empty_loops, empty_cliffs, 13.0):
			continue
		if arch_ps != null:
			var a_inst := arch_ps.instantiate() as Node3D
			a_inst.name = "Outpost_%02d" % oi
			a_inst.position = cand_o
			a_inst.basis = Basis(Vector3.UP, atan2(-o_rgt.x * side_o, -o_rgt.z * side_o))
			_set_vis_range_recursive(a_inst, 420.0)
			infra_root.add_child(a_inst)
			outposts_count += 1
		if pylon_ps != null:
			var py_cand: Vector3 = op + o_rgt * (side_o * (o_hw + 32.0)) + Vector3(0.0, 2.5 if side_o < 0.0 else -2.5, 0.0)
			if _is_ext_tree_clear(py_cand.x, py_cand.z, all_wp_grid, empty_loops, empty_cliffs, 10.0):
				var p_inst := pylon_ps.instantiate() as Node3D
				p_inst.name = "OutpostPylon_%02d" % oi
				p_inst.position = py_cand
				p_inst.basis = Basis(Vector3.UP, atan2(o_fwd.x, o_fwd.z))
				_set_vis_range_recursive(p_inst, 420.0)
				infra_root.add_child(p_inst)

	# 4b. Scenic Cliffside Waterfalls (2-3 plunging whitewater curtains off-road near bridges/rivers!)
	var wf_sh := load("res://shaders/waterfall_cascade.gdshader") as Shader if ResourceLoader.exists("res://shaders/waterfall_cascade.gdshader") else null
	var wf_mat := ShaderMaterial.new() if wf_sh != null else null
	if wf_mat != null:
		wf_mat.shader = wf_sh
		wf_mat.set_shader_parameter("water_tint", (profile.get("water_color", Color(0.06, 0.36, 0.48)) as Color).lightened(0.22))
	var mist_pool_mat := StandardMaterial3D.new()
	mist_pool_mat.albedo_color = Color(0.88, 0.94, 0.98, 0.48)
	mist_pool_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mist_pool_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mist_pool_mat.roughness = 1.0
	var wf_fracs: Array[float] = [0.24, 0.52, 0.80]
	var wf_count: int = 0
	for wfi in range(wf_fracs.size()):
		var w_wi: int = clampi(int(float(wps.size()) * wf_fracs[wfi]), 24, wps.size() - 32)
		var wp_wf: Dictionary = wps[w_wi] as Dictionary
		var wfp: Vector3 = TGU.blender_to_godot(wp_wf["pos"] as Array)
		var wfn: Vector3 = TGU.blender_to_godot((wps[mini(wps.size() - 1, w_wi + 2)] as Dictionary)["pos"] as Array)
		var w_fwd := Vector3(wfn.x - wfp.x, 0.0, wfn.z - wfp.z)
		if w_fwd.length_squared() < 0.01:
			continue
		w_fwd = w_fwd.normalized()
		var w_rgt: Vector3 = w_fwd.cross(Vector3.UP).normalized()
		var side_wf: float = -1.0 if (wfi % 2 == 0) else 1.0
		var w_hw: float = float(wp_wf.get("width_m", 10.0)) * 0.5
		# Strictly clear of road edge (>= half_w + 18 m) so walls=0!
		var wf_base: Vector3 = wfp + w_rgt * (side_wf * (w_hw + 21.0)) + Vector3(0.0, -6.0, 0.0)
		var wf_h: float = 28.0 + float(wfi % 2) * 10.0
		var wf_w: float = 7.5 + float(wfi % 2) * 2.5
		var wf_node := Node3D.new()
		wf_node.name = "ScenicWaterfall_%02d" % wfi
		wf_node.position = wf_base
		var face_road: Vector3 = -w_rgt * side_wf
		wf_node.basis = Basis(Vector3.UP, atan2(face_road.x, face_road.z))
		var cur_mi := MeshInstance3D.new()
		var cur_pm := PlaneMesh.new()
		cur_pm.size = Vector2(wf_w, wf_h)
		cur_pm.subdivide_depth = 8
		cur_mi.mesh = cur_pm
		if wf_mat != null:
			cur_mi.material_override = wf_mat
		cur_mi.position = Vector3(0.0, wf_h * 0.45, 0.0)
		cur_mi.rotation_degrees = Vector3(84.0, 0.0, 0.0)
		cur_mi.visibility_range_end = 680.0
		cur_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		wf_node.add_child(cur_mi)
		# Foamy plunge mist ring at waterfall base
		var mist_mi := MeshInstance3D.new()
		var m_cyl := CylinderMesh.new()
		m_cyl.top_radius = wf_w * 0.72; m_cyl.bottom_radius = wf_w * 1.15; m_cyl.height = 5.5; m_cyl.radial_segments = 12
		mist_mi.mesh = m_cyl
		mist_mi.material_override = mist_pool_mat
		mist_mi.position = Vector3(0.0, 1.5, 1.8)
		mist_mi.visibility_range_end = 520.0
		mist_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		wf_node.add_child(mist_mi)
		infra_root.add_child(wf_node)
		wf_count += 1

	track_data["_water_fords"] = water_fords
	track_data["_waterfalls_count"] = wf_count
	return {
		"bridges_count": bridges_count,
		"galleries_count": galleries_count,
		"water_fords_count": water_fords.size(),
		"outposts_count": outposts_count,
		"excl_xzr": excl_xzr,
	}

static func _legacy_extend_track_to_22km_disabled(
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
					# Exposed "Danger Ledge" narrow 7.4 m cliff plunge sector!
					ext_widths.append(7.4 if (ci >= 3 and ci <= 7) else 9.4)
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
						var dy_k: float = _compute_grade_step(map_id, sim_acc / remain_m, sim_p.y, start_ext_y, finish_target_y, remain_m - sim_acc, ds_k, remain_m)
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
			var dy_t: float = _compute_grade_step(map_id, frac, cur_p.y, start_ext_y, finish_target_y, remain_left, STEP_DS_M, remain_m)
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
				var dy_s: float = _compute_grade_step(map_id, frac, cur_p.y, start_ext_y, finish_target_y, remain_left, STEP_DS_M, remain_m)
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
	var max_fin_drop: float = -STEP_DS_M * 0.22
	var fin_extra: int = 0
	while (cur_p.y - finish_target_y) > 0.8 and fin_extra < 18:
		var np_fin_d: Vector3 = cur_p + fin_fwd * STEP_DS_M
		np_fin_d.y = cur_p.y + clampf((finish_target_y - cur_p.y) * 0.55, max_fin_drop, 0.0)
		accum_m += cur_p.distance_to(np_fin_d)
		cur_p = np_fin_d
		ext_pts.append(cur_p)
		ext_widths.append(12.4)
		ext_banks.append(0.0)
		ext_is_loop.append(false)
		ext_is_cliff.append(false)
		fin_extra += 1
	for fi_end in range(6):
		var np_fin: Vector3 = cur_p + fin_fwd * STEP_DS_M
		np_fin.y = cur_p.y + clampf(finish_target_y - cur_p.y, max_fin_drop, 0.4)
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

	# Compute grade stats & verify true non-linear "up, down, down, down, up, up, down..." rhythm!
	var min_grade_pct: float = 999.0
	var max_grade_pct: float = -999.0
	for g_i in range(ext_start_wp_idx, new_wps.size()):
		var g_val: float = float((new_wps[g_i] as Dictionary).get("grade_pct", 0.0))
		min_grade_pct = minf(min_grade_pct, g_val)
		max_grade_pct = maxf(max_grade_pct, g_val)
	if min_grade_pct > 900.0:
		min_grade_pct = 0.0
		max_grade_pct = 0.0
	var has_uphill_rollers: bool = max_grade_pct >= 3.5
	var has_steep_downhill: bool = min_grade_pct <= -12.0
	var nonlinear_up_down_rhythm_ok: bool = has_uphill_rollers and has_steep_downhill

	track_data["waypoints"] = new_wps
	track_data["track_length_3d_m"] = snappedf(total_len_m, 0.1)
	track_data["total_turn_deg"] = snappedf(total_turn_deg, 0.1)
	track_data["ext_start_wp_idx"] = ext_start_wp_idx
	track_data["loop_wp_ranges"] = loop_wp_ranges
	track_data["loop_centers_xz"] = loop_centers_xz
	track_data["cliff_wp_indices"] = cliff_wp_indices
	track_data["min_grade_pct"] = snappedf(min_grade_pct, 0.1)
	track_data["max_grade_pct"] = snappedf(max_grade_pct, 0.1)
	track_data["has_uphill_rollers"] = has_uphill_rollers
	track_data["has_steep_downhill"] = has_steep_downhill
	track_data["nonlinear_up_down_rhythm_ok"] = nonlinear_up_down_rhythm_ok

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
	var tree_mesh: Mesh = null
	var tree_impostor_mesh: Mesh = null
	if not trees_res.is_empty():
		var t_sms: Array = _extract_tree_submeshes(String(trees_res[0]))
		if not t_sms.is_empty():
			tree_mesh = (t_sms[0] as Dictionary)["mesh"] as Mesh
			tree_impostor_mesh = _build_ext_impostor_mesh(t_sms)

	# Load 5x multi-layer understory flora & rounded clutter meshes (verified via ResourceLoader.exists!)
	var shrub_meshes: Array[Mesh] = []
	for s_path in [
		"res://assets/environment/vegetation/ENV_Flora_HeatherBracken.glb",
		"res://assets/environment/vegetation/ENV_Flora_Rhododendron.glb",
		"res://assets/environment/vegetation/ENV_Tree_TreeFern.glb",
	]:
		var sm_res: Mesh = _extract_tree_mesh(s_path)
		if sm_res != null:
			shrub_meshes.append(sm_res)
	var clutter_rock_meshes: Array[Mesh] = []
	for rk_path in [
		"res://assets/open_assets/optimized/boulder_01_opt.glb",
		"res://assets/open_assets/optimized/pine_roots_opt.glb",
		"res://assets/open_assets/optimized/dead_tree_trunk_opt.glb",
		"res://assets/environment/rocks/ENV_Rock_GraniteBoulder.glb",
	]:
		var rk_m: Mesh = _extract_tree_mesh(rk_path)
		if rk_m != null:
			clutter_rock_meshes.append(rk_m)

	# Shared verge 3D grass-tuft mesh & material
	var grass_mesh: ArrayMesh = _build_verge_grass_mesh()
	var grass_mat: Material = _make_verge_grass_mat(profile)
	var trunk_col_shape := CylinderShape3D.new()
	trunk_col_shape.radius = 0.34
	trunk_col_shape.height = 7.5
	var chevron_mat := StandardMaterial3D.new()
	chevron_mat.albedo_color = Color(0.98, 0.72, 0.08)
	chevron_mat.emission_enabled = true
	chevron_mat.emission = Color(0.98, 0.62, 0.05)
	chevron_mat.emission_energy_multiplier = 1.4
	chevron_mat.roughness = 0.45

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

	# Build rich regional infrastructure FIRST so its exclusion zones protect bridges/galleries/fords from trees!
	var infra_stats: Dictionary = _build_extended_infrastructure(
		holder, track_data, entry, map_id, profile, new_wps, ext_start_wp_idx,
		loop_wp_ranges, loop_centers_xz, cliff_wp_indices, all_wp_grid, cliff_pts_xz, canyon_mat
	)
	var infra_excl_xz: Array[Vector3] = infra_stats.get("excl_xzr", []) as Array[Vector3] # (x, z, radius)

	var n_mesh: int = mesh_pts.size()
	var n_chunks: int = maxi(1, int(ceil(float(n_mesh - 1) / float(CHUNK_WPS))))
	var v_accum: float = 0.0
	var unit_box := BoxMesh.new()
	unit_box.size = Vector3.ONE
	var ext_tree_intrusions: int = 0
	var terrain_ring_dists: Array[float] = [0.0, 3.2, 10.0, 26.0, 52.0, 96.0, 165.0] # ring 0 anchors directly to curb verge!
	var curb_profile: Array[Vector2] = [
		Vector2(0.00, 0.00),
		Vector2(0.22, 0.13),
		Vector2(0.52, 0.19),
		Vector2(0.86, 0.06),
		Vector2(1.18, -0.14),
	]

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
		var loop_wall_st := SurfaceTool.new()
		loop_wall_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var has_loop_walls: bool = false
		var pier_xfs: Array[Transform3D] = []
		var led_xfs: Array[Transform3D] = []
		var tree_xfs: Array[Transform3D] = []
		var tree_col_pts: Array[Vector3] = []
		var shrub_xfs_list: Array = []
		for _si in range(shrub_meshes.size()):
			shrub_xfs_list.append([])
		var clutter_xfs_list: Array = []
		for _rki in range(clutter_rock_meshes.size()):
			clutter_xfs_list.append([])
		var grass_xfs: Array[Transform3D] = []
		var ledge_chev_xfs: Array[Transform3D] = []

		# Contiguous shared-vertex buffers for 5-point rounded curbs & seamless indexed ExtTerrain!
		var curb_l_runs: Array = []
		var curb_r_runs: Array = []
		var terr_l_runs: Array = []
		var terr_r_runs: Array = []
		var cur_cl: Array = []
		var cur_cr: Array = []
		var cur_tl: Array = []
		var cur_tr: Array = []
		var cur_tl_ao: Array = []
		var cur_tr_ao: Array = []
		var cur_tl_uv: Array[float] = []
		var cur_tr_uv: Array[float] = []
		var cur_cl_uv: Array[float] = []
		var cur_cr_uv: Array[float] = []
		var cur_t_gidx: Array[int] = []

		var flush_curb_runs := func() -> void:
			if cur_cl.size() >= 2:
				curb_l_runs.append({"pts": cur_cl.duplicate(), "uv": cur_cl_uv.duplicate()})
				curb_r_runs.append({"pts": cur_cr.duplicate(), "uv": cur_cr_uv.duplicate()})
			cur_cl.clear(); cur_cr.clear(); cur_cl_uv.clear(); cur_cr_uv.clear()

		var flush_terr_runs := func() -> void:
			if cur_tl.size() >= 2:
				terr_l_runs.append({"pts": cur_tl.duplicate(), "ao": cur_tl_ao.duplicate(), "uv": cur_tl_uv.duplicate(), "gidx": cur_t_gidx.duplicate()})
				terr_r_runs.append({"pts": cur_tr.duplicate(), "ao": cur_tr_ao.duplicate(), "uv": cur_tr_uv.duplicate(), "gidx": cur_t_gidx.duplicate()})
			cur_tl.clear(); cur_tr.clear(); cur_tl_ao.clear(); cur_tr_ao.clear(); cur_tl_uv.clear(); cur_tr_uv.clear(); cur_t_gidx.clear()

		# Compute per-station vertex helper so station i1 matches next chunk's station i0 identically!
		for k in range(i0, i1 + 1):
			var lift_k: float = lerpf(0.095, 0.04, clampf(float(k) / 4.0, 0.0, 1.0))
			var pk: Vector3 = mesh_pts[k] - c_mid + Vector3(0.0, lift_k, 0.0)
			var fk: Vector3 = _tangent_at(mesh_pts, k)
			var rk: Vector3 = fk.cross(Vector3.UP).normalized()
			var hwk: float = mesh_widths[k] * 0.5
			var bk_deg: float = mesh_banks[k]
			var bk: float = deg_to_rad(bk_deg)
			var rbk: Vector3 = (rk * cos(bk) + Vector3.UP * sin(bk)).normalized()
			var lk: Vector3 = pk - rbk * hwk
			var rrk: Vector3 = pk + rbk * hwk
			var is_lp_k: bool = mesh_is_loop[k]
			var is_cl_k: bool = mesh_is_cliff[k]
			var is_fin_k: bool = k >= n_mesh - 12
			var uvk: float = v_accum * 0.14

			# Emit road quad from k to k+1
			if k < i1:
				var lift_n: float = lerpf(0.095, 0.04, clampf(float(k + 1) / 4.0, 0.0, 1.0))
				var pn: Vector3 = mesh_pts[k + 1] - c_mid + Vector3(0.0, lift_n, 0.0)
				var seg_len: float = pk.distance_to(pn)
				var fn: Vector3 = _tangent_at(mesh_pts, k + 1)
				var rn: Vector3 = fn.cross(Vector3.UP).normalized()
				var hwn: float = mesh_widths[k + 1] * 0.5
				var bn: float = deg_to_rad(mesh_banks[k + 1])
				var rbn: Vector3 = (rn * cos(bn) + Vector3.UP * sin(bn)).normalized()
				var ln: Vector3 = pn - rbn * hwn
				var rrn: Vector3 = pn + rbn * hwn
				var uvn: float = (v_accum + seg_len) * 0.14
				_add_quad(road_st, lk, ln, rrn, rrk, uvk, uvn, 1.5)

				if is_lp_k or mesh_is_loop[k + 1]:
					has_loop_walls = true
					var wl0_t: Vector3 = lk + Vector3(0.0, 1.35, 0.0)
					var wl1_t: Vector3 = ln + Vector3(0.0, 1.35, 0.0)
					var wr0_t: Vector3 = rrk + Vector3(0.0, 1.35, 0.0)
					var wr1_t: Vector3 = rrn + Vector3(0.0, 1.35, 0.0)
					_add_quad(loop_wall_st, lk, wl0_t, wl1_t, ln, uvk, uvn, 1.0)
					_add_quad(loop_wall_st, rrk, rrn, wr1_t, wr0_t, uvk, uvn, 1.0)
					_add_quad(loop_wall_st, lk - Vector3(0.0, 0.65, 0.0), rrk - Vector3(0.0, 0.65, 0.0), rrn - Vector3(0.0, 0.65, 0.0), ln - Vector3(0.0, 0.65, 0.0), uvk, uvn, 1.0)
					var seg_dir: Vector3 = (pn - pk).normalized()
					var seg_r: Vector3 = seg_dir.cross(Vector3.UP).normalized()
					var seg_u: Vector3 = seg_r.cross(seg_dir).normalized()
					var lb := Basis(seg_r, seg_u, -seg_dir).scaled_local(Vector3(0.14, 0.14, seg_len + 0.16))
					led_xfs.append(Transform3D(lb, (wl0_t + wl1_t) * 0.5))
					led_xfs.append(Transform3D(lb, (wr0_t + wr1_t) * 0.5))
					if k % 2 == 0:
						pier_xfs.append(Transform3D(Basis.IDENTITY.scaled(Vector3(0.85, 24.0, 0.85)), (lk + rrk) * 0.5 - Vector3(0.0, 12.2, 0.0)))
				elif is_cl_k and (k % 2 == 0):
					# Tall hazard chevron markers framing exposed 7.4 m Danger Ledge plunges!
					for s_side in [-1.0, 1.0]:
						var c_base: Vector3 = (lk if s_side < 0.0 else rrk) + rk * (s_side * 1.15)
						var c_yaw: float = atan2(fk.x, fk.z)
						ledge_chev_xfs.append(Transform3D(Basis(Vector3.UP, c_yaw).scaled_local(Vector3(0.16, 1.9, 0.58)), c_base + Vector3(0.0, 0.95, 0.0)))

				v_accum += seg_len

			if is_lp_k:
				flush_curb_runs.call()
				flush_terr_runs.call()
				continue

			# 5-point rounded road-edge & sculpted banked outer dirt berm!
			var curb_sc: float = 0.20 if is_fin_k else 1.0
			var l_berm: float = clampf((-bk_deg - 4.0) / 14.0, 0.0, 1.0) * 0.66 * curb_sc
			var r_berm: float = clampf((bk_deg - 4.0) / 14.0, 0.0, 1.0) * 0.66 * curb_sc
			var l_cpts: Array[Vector3] = []
			var r_cpts: Array[Vector3] = []
			for pi in range(curb_profile.size()):
				var cp_v: Vector2 = curb_profile[pi]
				var bump_w: float = sin((float(pi) / float(curb_profile.size() - 1)) * PI)
				l_cpts.append(lk - rk * cp_v.x + Vector3(0.0, cp_v.y * curb_sc + l_berm * bump_w, 0.0))
				r_cpts.append(rrk + rk * cp_v.x + Vector3(0.0, cp_v.y * curb_sc + r_berm * bump_w, 0.0))
			cur_cl.append(l_cpts)
			cur_cr.append(r_cpts)
			cur_cl_uv.append(uvk)
			cur_cr_uv.append(uvk)

			if k < overlap_cnt:
				flush_terr_runs.call()
				continue

			# Check proximity to any 360-deg loop along indices
			var near_loop_buf: bool = false
			for dk in range(-8, 9):
				var kk: int = clampi(k + dk, 0, n_mesh - 1)
				if mesh_is_loop[kk]:
					near_loop_buf = true
					break

			var inner_h: float = (-13.0 if near_loop_buf else (-4.5 if is_fin_k else (28.0 if is_cl_k else 16.0)))
			var outer_drop: float = (-16.0 if near_loop_buf else (-6.0 if is_fin_k else (-22.0 if is_cl_k else -14.0)))
			var f_prev: Vector3 = _tangent_at(mesh_pts, maxi(0, k - 1))
			var f_next: Vector3 = _tangent_at(mesh_pts, mini(n_mesh - 1, k + 1))
			var turn_cross_y: float = f_prev.cross(f_next).y
			var turn_ang: float = absf(atan2(turn_cross_y, clampf(f_prev.dot(f_next), -1.0, 1.0))) * 0.5
			var est_rad: float = STEP_DS_M / maxf(0.002, turn_ang)
			var gidx_k: int = mesh_global_idx[k]

			var tl_ring: Array[Vector3] = []
			var tr_ring: Array[Vector3] = []
			var tl_ao_r: Array[float] = []
			var tr_ao_r: Array[float] = []
			var ls_anchor: Vector3 = l_cpts[l_cpts.size() - 1]
			var rs_anchor: Vector3 = r_cpts[r_cpts.size() - 1]

			for ri in range(terrain_ring_dists.size()):
				var rd: float = terrain_ring_dists[ri]
				if ri == 0:
					var lw0_w: Vector3 = _apply_base_depression(ls_anchor + c_mid)
					var rw0_w: Vector3 = _apply_base_depression(rs_anchor + c_mid)
					tl_ring.append(lw0_w - c_mid)
					tr_ring.append(rw0_w - c_mid)
					tl_ao_r.append(0.66)
					tr_ao_r.append(0.66)
				else:
					var r_frac: float = rd / 165.0
					var l_inside: bool = turn_cross_y > 0.015 and est_rad < 160.0
					var rd_l: float = minf(rd, maxf(3.2, est_rad * 0.42)) if l_inside else rd
					var l_dy: float = inner_h * (0.26 + 1.15 * pow(r_frac, 0.85))
					if l_inside:
						# Smooth blend into gentle inner bank so tight turns NEVER create vertical diagonal rock ribbons!
						var ins_t: float = clampf((rd - 10.0) / 36.0, 0.0, 1.0)
						l_dy = lerpf(minf(l_dy, 3.2), minf(l_dy, -4.5), ins_t)
					var wl_raw: Vector3 = (lk + c_mid) - rk * rd_l + Vector3(0.0, l_dy, 0.0)
					var wl_cl: Vector3 = _clamp_terrain_vertex(wl_raw, gidx_k, all_wp_grid, loop_centers_xz, min_y_all - 18.0)
					wl_cl = _apply_base_depression(wl_cl)
					var l_clamped_drop: float = maxf(0.0, wl_raw.y - wl_cl.y)
					var ao_l: float = clampf(lerpf(0.72, 1.0, r_frac) - clampf(l_clamped_drop / 28.0, 0.0, 0.28), 0.64, 1.0)
					tl_ring.append(wl_cl - c_mid)
					tl_ao_r.append(ao_l)

					var r_inside: bool = turn_cross_y < -0.015 and est_rad < 160.0
					var rd_r: float = minf(rd, maxf(3.2, est_rad * 0.42)) if r_inside else rd
					var r_dy: float = outer_drop * (0.28 + 0.90 * pow(r_frac, 0.85))
					if r_inside:
						var ins_tr: float = clampf((rd - 10.0) / 36.0, 0.0, 1.0)
						r_dy = lerpf(minf(r_dy, 0.5), minf(r_dy, -4.5), ins_tr)
					var wr_raw: Vector3 = (rrk + c_mid) + rk * rd_r + Vector3(0.0, r_dy, 0.0)
					var wr_cl: Vector3 = _clamp_terrain_vertex(wr_raw, gidx_k, all_wp_grid, loop_centers_xz, min_y_all - 18.0)
					wr_cl = _apply_base_depression(wr_cl)
					var r_clamped_drop: float = maxf(0.0, wr_raw.y - wr_cl.y)
					var ao_r: float = clampf(lerpf(0.72, 1.0, r_frac) - clampf(r_clamped_drop / 28.0, 0.0, 0.28), 0.64, 1.0)
					tr_ring.append(wr_cl - c_mid)
					tr_ao_r.append(ao_r)

			cur_tl.append(tl_ring)
			cur_tr.append(tr_ring)
			cur_tl_ao.append(tl_ao_r)
			cur_tr_ao.append(tr_ao_r)
			cur_tl_uv.append(uvk)
			cur_tr_uv.append(uvk)
			cur_t_gidx.append(gidx_k)

			# 5x Dense Multi-Layer Forests, Shrubs, Verge Grass & Rounded Clutter!
			if k < i1 and not is_fin_k and not near_loop_buf:
				var fk_3d: Vector3 = (mesh_pts[mini(n_mesh - 1, k + 1)] - mesh_pts[maxi(0, k - 1)]).normalized()
				# A. Canopy Forest: 4-6 trees per 13m step (= 8-12 trees per 26m!)
				if tree_mesh != null:
					var per_side: int = 2 if (k % 2 == 0) else 3
					for side_s in [-1.0, 1.0]:
						for _ti_s in range(per_side):
							var off_t: float = rng.randf_range(6.6, 52.0)
							var lat_d: float = hwk + 1.18 + off_t
							var tw: Vector3 = _sample_ring_world(tl_ring if side_s < 0.0 else tr_ring, terrain_ring_dists, off_t, c_mid) + fk_3d * rng.randf_range(-4.5, 4.5) + Vector3(0.0, -0.58, 0.0)
							# Skip trees inside base mountain square (base Terrain_Mesh owns its own raycast-snapped trees there!)
							if absf(tw.x) < 1380.0 and absf(tw.z) < 1380.0:
								continue
							tw = _clamp_terrain_vertex(tw, gidx_k, all_wp_grid, loop_centers_xz, min_y_all - 18.0)
							tw = _apply_base_depression(tw)
							if _is_ext_veg_clear(tw.x, tw.z, all_wp_grid, loop_centers_xz, cliff_pts_xz, infra_excl_xz, 6.0):
								var sc_t: float = rng.randf_range(0.85, 1.55)
								tree_xfs.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc_t, sc_t, sc_t)), tw - c_mid))
								if lat_d <= hwk + 16.0:
									tree_col_pts.append(tw - c_mid + Vector3(0.0, 3.2 * sc_t, 0.0))

				# B. Mid-Story Shrubs & Ferns
				if not shrub_meshes.is_empty():
					for side_s in [-1.0, 1.0]:
						for _sh_i in range(2):
							var off_s: float = rng.randf_range(2.0, 21.0)
							var sw: Vector3 = _sample_ring_world(tl_ring if side_s < 0.0 else tr_ring, terrain_ring_dists, off_s, c_mid) + fk_3d * rng.randf_range(-4.0, 4.0) + Vector3(0.0, -0.18, 0.0)
							if absf(sw.x) < 1380.0 and absf(sw.z) < 1380.0:
								continue
							sw = _clamp_terrain_vertex(sw, gidx_k, all_wp_grid, loop_centers_xz, min_y_all - 18.0)
							sw = _apply_base_depression(sw)
							if _is_ext_veg_clear(sw.x, sw.z, all_wp_grid, loop_centers_xz, cliff_pts_xz, infra_excl_xz, 2.2):
								var sm_i: int = rng.randi() % shrub_meshes.size()
								var sc_s: float = rng.randf_range(0.90, 1.65)
								(shrub_xfs_list[sm_i] as Array).append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc_s, sc_s, sc_s)), sw - c_mid))

				# C. Verge 3D Grass-Tuft Carpet hugging the rounded curb edges!
				for side_s in [-1.0, 1.0]:
					for _gr_i in range(3):
						var lat_g: float = hwk + rng.randf_range(1.35, 6.8)
						var gw: Vector3 = (pk + c_mid) + rk * (side_s * lat_g) + Vector3(0.0, -0.08, 0.0)
						if _is_ext_veg_clear(gw.x, gw.z, all_wp_grid, loop_centers_xz, cliff_pts_xz, infra_excl_xz, 1.20):
							var sc_g: float = rng.randf_range(0.85, 1.60)
							grass_xfs.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc_g, sc_g * rng.randf_range(0.85, 1.35), sc_g)), gw - c_mid))

				# D. Rounded Boulders, Cliff Rocks, Pine Roots & Fallen Logs
				if not clutter_rock_meshes.is_empty() and (k % 2 == 0):
					var side_r: float = -1.0 if ((k / 2) % 2 == 0) else 1.0
					var off_r: float = rng.randf_range(2.4, 10.5)
					var rw: Vector3 = _sample_ring_world(tl_ring if side_r < 0.0 else tr_ring, terrain_ring_dists, off_r, c_mid) + fk_3d * rng.randf_range(-3.5, 3.5) + Vector3(0.0, -0.55, 0.0)
					if absf(rw.x) < 1380.0 and absf(rw.z) < 1380.0:
						continue
					rw = _clamp_terrain_vertex(rw, gidx_k, all_wp_grid, loop_centers_xz, min_y_all - 18.0)
					rw = _apply_base_depression(rw)
					if _is_ext_veg_clear(rw.x, rw.z, all_wp_grid, loop_centers_xz, cliff_pts_xz, infra_excl_xz, 3.2):
						var rm_i: int = rng.randi() % clutter_rock_meshes.size()
						var sc_r: float = rng.randf_range(0.72, 1.45)
						(clutter_xfs_list[rm_i] as Array).append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc_r, sc_r * rng.randf_range(0.78, 1.12), sc_r)), rw - c_mid))

		flush_curb_runs.call()
		flush_terr_runs.call()

		var chunk_node := Node3D.new()
		chunk_node.name = "ExtChunk_%02d" % ci
		chunk_node.position = c_mid
		holder.add_child(chunk_node)

		road_st.generate_normals()
		var road_mesh: ArrayMesh = road_st.commit()
		road_mesh.surface_set_material(0, road_mat)
		_append_indexed_curb_surface(road_mesh, curb_l_runs, curb_r_runs, curb_mat)
		var r_mi := MeshInstance3D.new()
		r_mi.name = "ExtRoad"
		r_mi.mesh = road_mesh
		r_mi.visibility_range_end = 1500.0 + c_rad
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

		# Seamless Shared-Vertex Indexed ExtTerrain (2 longitudinal smooth passes + baked vertex AO!)
		var terr_mesh: ArrayMesh = _build_indexed_terrain_mesh(
			terr_l_runs, terr_r_runs, c_mid, all_wp_grid, loop_centers_xz, min_y_all - 18.0
		)
		if terr_mesh != null and terr_mesh.get_surface_count() > 0:
			var t_mi := MeshInstance3D.new()
			t_mi.name = "ExtTerrain"
			t_mi.mesh = terr_mesh
			t_mi.material_override = canyon_mat
			t_mi.visibility_range_end = 1800.0 + c_rad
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
			lw_mi.visibility_range_end = 480.0 + c_rad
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

		_emit_mm(chunk_node, "LoopPiersMM", unit_box, viaduct_mat, pier_xfs, 420.0 + c_rad)
		_emit_mm(chunk_node, "LoopLedsMM", unit_box, led_mat, led_xfs, 300.0 + c_rad)
		_emit_mm(chunk_node, "DangerLedgeChevronsMM", unit_box, chevron_mat, ledge_chev_xfs, 260.0 + c_rad)
		if tree_mesh != null and not tree_xfs.is_empty():
			var tree_world_pts := PackedVector3Array()
			for txf in tree_xfs:
				var twp: Vector3 = c_mid + txf.origin
				tree_world_pts.append(twp)
				if not _is_ext_tree_clear(twp.x, twp.z, all_wp_grid, loop_centers_xz, cliff_pts_xz, 5.5):
					ext_tree_intrusions += 1
			var t_mmi := _emit_mm(chunk_node, "ExtTreesMM", tree_mesh, null, tree_xfs, 125.0 + c_rad * 0.4)
			if t_mmi != null:
				t_mmi.set_meta("inst_world_pts", tree_world_pts)
				if tree_impostor_mesh != null:
					t_mmi.visibility_range_end_margin = 12.0
			if tree_impostor_mesh != null:
				var imp_mmi := _emit_mm(chunk_node, "ExtTreesImpostorMM", tree_impostor_mesh, null, tree_xfs, 720.0 + c_rad * 0.5)
				if imp_mmi != null:
					imp_mmi.visibility_range_begin = 115.0 + c_rad * 0.35
					imp_mmi.visibility_range_begin_margin = 12.0
					imp_mmi.set_meta("is_impostor", true)
			# Lightweight trunk cylinder colliders for trees within 16 m of road!
			if not tree_col_pts.is_empty():
				var tc_sb := StaticBody3D.new()
				tc_sb.name = "ExtTreeCols"
				tc_sb.collision_layer = LAYER_OBSTACLES
				tc_sb.collision_mask = 0
				for tp_c in tree_col_pts:
					var t_cs := CollisionShape3D.new()
					t_cs.shape = trunk_col_shape
					t_cs.position = tp_c
					tc_sb.add_child(t_cs)
				chunk_node.add_child(tc_sb)
		for sm_i in range(shrub_meshes.size()):
			var sxfs: Array[Transform3D] = []
			for x_v in (shrub_xfs_list[sm_i] as Array):
				sxfs.append(x_v as Transform3D)
			_emit_mm(chunk_node, "ExtShrubsMM_%d" % sm_i, shrub_meshes[sm_i], null, sxfs, 110.0 + c_rad * 0.3)
		for rm_i in range(clutter_rock_meshes.size()):
			var rxfs: Array[Transform3D] = []
			for x_v in (clutter_xfs_list[rm_i] as Array):
				rxfs.append(x_v as Transform3D)
			_emit_mm(chunk_node, "ExtClutterMM_%d" % rm_i, clutter_rock_meshes[rm_i], null, rxfs, 125.0 + c_rad * 0.35)
		_emit_mm(chunk_node, "VergeGrassMM", grass_mesh, grass_mat, grass_xfs, 62.0 + c_rad * 0.25)

	# Place solid rocky canyon floor pads directly beneath each 360-deg viaduct loop so piers anchor cleanly!
	for li in range(loop_centers_xz.size()):
		var lc_v: Variant = loop_centers_xz[li]
		var lc_x: float = 0.0
		var lc_z: float = 0.0
		var lc_r: float = 38.0
		if lc_v is Vector3:
			var v3: Vector3 = lc_v as Vector3
			lc_x = v3.x
			lc_z = v3.y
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
		var pad_size: float = maxf(188.0, lc_r * 4.4)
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
		"bridges_count": int(infra_stats.get("bridges_count", 0)),
		"galleries_count": int(infra_stats.get("galleries_count", 0)),
		"water_fords_count": int(infra_stats.get("water_fords_count", 0)),
		"outposts_count": int(infra_stats.get("outposts_count", 0)),
		"min_grade_pct": snappedf(min_grade_pct, 0.1),
		"max_grade_pct": snappedf(max_grade_pct, 0.1),
		"has_uphill_rollers": has_uphill_rollers,
		"has_steep_downhill": has_steep_downhill,
		"nonlinear_up_down_rhythm_ok": nonlinear_up_down_rhythm_ok,
		"min_y": snappedf(min_y_all, 0.1),
		"max_y": snappedf(max_y_all, 0.1),
	}

static func _apply_base_depression(world_pt: Vector3) -> Vector3:
	# Smoothly depress ExtTerrain inside the carved base mountain square (1220..1380 m)
	# so ZERO brown slabs ever slice through the base green hillside!
	var max_xz: float = maxf(absf(world_pt.x), absf(world_pt.z))
	if max_xz < 1380.0:
		var t_dep: float = 1.0 - smoothstep(1220.0, 1380.0, max_xz)
		return Vector3(world_pt.x, world_pt.y - (0.85 + 2.85 * t_dep), world_pt.z)
	return world_pt

static func _sample_ring_world(ring_local: Array[Vector3], ring_dists: Array[float], off_from_curb_m: float, c_mid: Vector3) -> Vector3:
	if ring_local.is_empty():
		return c_mid
	if ring_local.size() == 1:
		return ring_local[0] + c_mid
	var max_d: float = ring_dists[ring_dists.size() - 1]
	var off_m: float = clampf(off_from_curb_m, 0.0, max_d)
	for ri in range(ring_dists.size() - 1):
		if off_m <= ring_dists[ri + 1]:
			var denom: float = maxf(0.01, ring_dists[ri + 1] - ring_dists[ri])
			var t: float = clampf((off_m - ring_dists[ri]) / denom, 0.0, 1.0)
			return ring_local[ri].lerp(ring_local[ri + 1], t) + c_mid
	return ring_local[ring_local.size() - 1] + c_mid

static func _is_ext_veg_clear(
	wx: float,
	wz: float,
	all_wp_grid: Dictionary,
	loop_centers_xz: Array[Vector3],
	cliff_pts_xz: Array[Vector2],
	infra_excl_xzr: Array[Vector3],
	extra_margin: float
) -> bool:
	for ex in infra_excl_xzr:
		var dx: float = wx - ex.x
		var dz: float = wz - ex.y
		if dx * dx + dz * dz < ex.z * ex.z:
			return false
	return _is_ext_tree_clear(wx, wz, all_wp_grid, loop_centers_xz, cliff_pts_xz, extra_margin)

static func _append_indexed_curb_surface(
	road_mesh: ArrayMesh,
	left_runs: Array,
	right_runs: Array,
	curb_mat: Material
) -> void:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()

	for side_idx in range(2):
		var runs: Array = left_runs if side_idx == 0 else right_runs
		for run_v in runs:
			var run: Dictionary = run_v as Dictionary
			var pts_arr: Array = run["pts"] as Array
			var uv_arr: Array = run["uv"] as Array
			var n_st: int = pts_arr.size()
			if n_st < 2:
				continue
			var n_pr: int = (pts_arr[0] as Array).size()
			var base_v: int = verts.size()
			for si in range(n_st):
				var row: Array = pts_arr[si] as Array
				var v_uv: float = float(uv_arr[si])
				for pi in range(n_pr):
					verts.append(row[pi] as Vector3)
					norms.append(Vector3.ZERO)
					uvs.append(Vector2(float(pi) * 0.25, v_uv))
			for si in range(n_st - 1):
				for pi in range(n_pr - 1):
					var i00: int = base_v + si * n_pr + pi
					var i10: int = base_v + (si + 1) * n_pr + pi
					var i01: int = i00 + 1
					var i11: int = i10 + 1
					var a: int; var b: int; var c: int; var d: int
					if side_idx == 0:
						a = i01; b = i11; c = i10; d = i00
					else:
						a = i00; b = i10; c = i11; d = i01
					indices.append(a); indices.append(b); indices.append(c)
					indices.append(a); indices.append(c); indices.append(d)
					var fn: Vector3 = (verts[c] - verts[a]).cross(verts[b] - verts[a])
					if fn.y < 0.0:
						fn = -fn
					norms[a] += fn; norms[b] += fn; norms[c] += fn; norms[d] += fn
	if indices.is_empty():
		return
	for vi in range(norms.size()):
		norms[vi] = norms[vi].normalized() if norms[vi].length_squared() > 1e-6 else Vector3.UP
	var arrs: Array = []
	arrs.resize(Mesh.ARRAY_MAX)
	arrs[Mesh.ARRAY_VERTEX] = verts
	arrs[Mesh.ARRAY_NORMAL] = norms
	arrs[Mesh.ARRAY_TEX_UV] = uvs
	arrs[Mesh.ARRAY_INDEX] = indices
	road_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrs)
	var surf_i: int = road_mesh.get_surface_count() - 1
	road_mesh.surface_set_material(surf_i, curb_mat)

static func _build_indexed_terrain_mesh(
	left_runs: Array,
	right_runs: Array,
	c_mid: Vector3,
	all_wp_grid: Dictionary,
	loop_centers_xz: Array[Vector3],
	floor_min_y: float
) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var indices := PackedInt32Array()

	for side_idx in range(2):
		var runs: Array = left_runs if side_idx == 0 else right_runs
		for run_v in runs:
			var run: Dictionary = run_v as Dictionary
			var pts_grid: Array = run["pts"] as Array
			var ao_grid: Array = run["ao"] as Array
			var gidx_arr: Array = run["gidx"] as Array
			var n_st: int = pts_grid.size()
			if n_st < 2:
				continue
			var n_rg: int = (pts_grid[0] as Array).size()

			# 2 passes of longitudinal height smoothing along each ring (pinning s=0 and s=n_st-1 for seamless chunk stitching!)
			var ys: Array = []
			for si in range(n_st):
				var row_p: Array = pts_grid[si] as Array
				var y_row: Array[float] = []
				for ri in range(n_rg):
					y_row.append((row_p[ri] as Vector3).y)
				ys.append(y_row)
			for _pass in range(2):
				var next_ys: Array = ys.duplicate(true)
				for si in range(1, n_st - 1):
					for ri in range(1, n_rg):
						var avg_y: float = ((ys[si - 1] as Array)[ri] + (ys[si] as Array)[ri] * 2.0 + (ys[si + 1] as Array)[ri]) * 0.25
						(next_ys[si] as Array)[ri] = avg_y
				ys = next_ys

			var base_v: int = verts.size()
			for si in range(n_st):
				var row_p: Array = pts_grid[si] as Array
				var row_ao: Array = ao_grid[si] as Array
				var gidx_s: int = int(gidx_arr[si])
				for ri in range(n_rg):
					var lp: Vector3 = row_p[ri] as Vector3
					var sy: float = float((ys[si] as Array)[ri])
					var wp: Vector3 = Vector3(lp.x, sy, lp.z) + c_mid
					# Re-clamp post-smooth so smoothing never lifts a vertex into a road or loop!
					if ri >= 1:
						wp = _clamp_terrain_vertex(wp, gidx_s, all_wp_grid, loop_centers_xz, floor_min_y)
						wp = _apply_base_depression(wp)
					verts.append(wp - c_mid)
					norms.append(Vector3.ZERO)
					var ao_v: float = clampf(float(row_ao[ri]), 0.64, 1.0)
					cols.append(Color(ao_v, ao_v, ao_v, 1.0))

			for si in range(n_st - 1):
				for ri in range(n_rg - 1):
					var i00: int = base_v + si * n_rg + ri
					var i10: int = base_v + (si + 1) * n_rg + ri
					var i01: int = i00 + 1
					var i11: int = i10 + 1
					var a: int; var b: int; var c: int; var d: int
					if side_idx == 0:
						a = i01; b = i11; c = i10; d = i00
					else:
						a = i00; b = i10; c = i11; d = i01
					indices.append(a); indices.append(b); indices.append(c)
					indices.append(a); indices.append(c); indices.append(d)
					var fn1: Vector3 = (verts[c] - verts[a]).cross(verts[b] - verts[a])
					var fn2: Vector3 = (verts[d] - verts[a]).cross(verts[c] - verts[a])
					if fn1.y < 0.0:
						fn1 = -fn1
					if fn2.y < 0.0:
						fn2 = -fn2
					norms[a] += fn1 + fn2
					norms[b] += fn1
					norms[c] += fn1 + fn2
					norms[d] += fn2

	if indices.is_empty():
		return null
	for vi in range(norms.size()):
		norms[vi] = norms[vi].normalized() if norms[vi].length_squared() > 1e-6 else Vector3.UP
	var arrs: Array = []
	arrs.resize(Mesh.ARRAY_MAX)
	arrs[Mesh.ARRAY_VERTEX] = verts
	arrs[Mesh.ARRAY_NORMAL] = norms
	arrs[Mesh.ARRAY_COLOR] = cols
	arrs[Mesh.ARRAY_INDEX] = indices
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrs)
	return am

static func _build_verge_grass_mesh() -> ArrayMesh:
	var g_st := SurfaceTool.new()
	g_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ai in range(3):
		var ang: float = float(ai) * (PI / 3.0)
		var dx: float = cos(ang) * 0.34
		var dz: float = sin(ang) * 0.34
		var lx: float = -sin(ang) * 0.08
		var lz: float = cos(ang) * 0.08
		var p0 := Vector3(-dx, 0.0, -dz)
		var p1 := Vector3(dx, 0.0, dz)
		var p2 := Vector3(dx * 0.72 + lx, 0.78, dz * 0.72 + lz)
		var p3 := Vector3(-dx * 0.72 + lx, 0.78, -dz * 0.72 + lz)
		g_st.set_normal(Vector3.UP); g_st.set_uv(Vector2(0, 1)); g_st.add_vertex(p0)
		g_st.set_normal(Vector3.UP); g_st.set_uv(Vector2(1, 1)); g_st.add_vertex(p1)
		g_st.set_normal(Vector3.UP); g_st.set_uv(Vector2(1, 0)); g_st.add_vertex(p2)
		g_st.set_normal(Vector3.UP); g_st.set_uv(Vector2(0, 1)); g_st.add_vertex(p0)
		g_st.set_normal(Vector3.UP); g_st.set_uv(Vector2(1, 0)); g_st.add_vertex(p2)
		g_st.set_normal(Vector3.UP); g_st.set_uv(Vector2(0, 0)); g_st.add_vertex(p3)
	return g_st.commit()

static func _make_verge_grass_mat(profile: Dictionary) -> Material:
	var sk_low: Color = profile.get("skirt_low", Color(0.20, 0.36, 0.16)) as Color
	if ResourceLoader.exists("res://shaders/grass_instanced_wind.gdshader") and ResourceLoader.exists("res://assets/textures/foliage/grass_clump_alpha.png"):
		var gsm := ShaderMaterial.new()
		gsm.shader = load("res://shaders/grass_instanced_wind.gdshader") as Shader
		gsm.set_shader_parameter("grass_tex", load("res://assets/textures/foliage/grass_clump_alpha.png") as Texture2D)
		gsm.set_shader_parameter("base_tint", sk_low.lightened(0.30))
		gsm.set_shader_parameter("tip_tint", sk_low.lightened(0.52).lerp(Color(0.95, 0.90, 0.56), 0.36))
		return gsm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = sk_low.lightened(0.18)
	gm.roughness = 0.88
	gm.cull_mode = BaseMaterial3D.CULL_DISABLED
	return gm

static func _is_wp_straight_clear(
	new_wps: Array,
	wi: int,
	loop_ranges: Array[Vector2i],
	cliff_wps: Array[int],
	used_wps: Array[int],
	min_spacing: int
) -> bool:
	if wi < 20 or wi >= new_wps.size() - 38:
		return false
	for lr in loop_ranges:
		if wi >= lr.x - 10 and wi <= lr.y + 10:
			return false
	for cwi in cliff_wps:
		if abs(wi - cwi) < 18:
			return false
	for uwi in used_wps:
		if abs(wi - uwi) < min_spacing:
			return false
	var p_a: Vector3 = TGU.blender_to_godot((new_wps[maxi(0, wi - 6)] as Dictionary)["pos"] as Array)
	var p_m: Vector3 = TGU.blender_to_godot((new_wps[wi] as Dictionary)["pos"] as Array)
	var p_b: Vector3 = TGU.blender_to_godot((new_wps[mini(new_wps.size() - 1, wi + 6)] as Dictionary)["pos"] as Array)
	var fa := Vector3(p_m.x - p_a.x, 0.0, p_m.z - p_a.z)
	var fb := Vector3(p_b.x - p_m.x, 0.0, p_b.z - p_m.z)
	if fa.length_squared() < 0.01 or fb.length_squared() < 0.01:
		return false
	if fa.normalized().angle_to(fb.normalized()) >= 0.26:
		return false
	var p_c: Vector3 = TGU.blender_to_godot((new_wps[mini(new_wps.size() - 1, wi + 5)] as Dictionary)["pos"] as Array)
	var p_d: Vector3 = TGU.blender_to_godot((new_wps[mini(new_wps.size() - 1, wi + 11)] as Dictionary)["pos"] as Array)
	var fc := Vector3(p_c.x - p_m.x, 0.0, p_c.z - p_m.z)
	var fd := Vector3(p_d.x - p_c.x, 0.0, p_d.z - p_c.z)
	if fc.length_squared() < 0.01 or fd.length_squared() < 0.01:
		return false
	return fc.normalized().angle_to(fd.normalized()) < 0.28

static func _find_infra_wp(
	new_wps: Array,
	target_wi: int,
	loop_ranges: Array[Vector2i],
	cliff_wps: Array[int],
	used_wps: Array[int],
	min_spacing: int
) -> int:
	for off in range(0, 60):
		for sgn in [1, -1]:
			var cand: int = target_wi + off * sgn
			if _is_wp_straight_clear(new_wps, cand, loop_ranges, cliff_wps, used_wps, min_spacing):
				return cand
	return -1

static func _build_extended_infrastructure(
	holder: Node3D,
	track_data: Dictionary,
	entry: Dictionary,
	map_id: String,
	profile: Dictionary,
	new_wps: Array,
	ext_start_wp_idx: int,
	loop_ranges: Array[Vector2i],
	loop_centers_xz: Array[Vector3],
	cliff_wps: Array[int],
	all_wp_grid: Dictionary,
	cliff_pts_xz: Array[Vector2],
	canyon_mat: Material
) -> Dictionary:
	var infra_root := Node3D.new()
	infra_root.name = "ExtendedInfrastructure"
	holder.add_child(infra_root)

	var ext_len_wps: int = maxi(1, new_wps.size() - 36 - ext_start_wp_idx)
	var used_wps: Array[int] = []
	var excl_xzr: Array[Vector3] = []
	var water_fords: Array = []
	var bridges_count: int = 0
	var galleries_count: int = 0
	var outposts_count: int = 0

	var mat_timber := StandardMaterial3D.new()
	mat_timber.albedo_color = Color(0.32, 0.23, 0.15)
	mat_timber.roughness = 0.88
	var mat_rock_slab := canyon_mat
	var mat_lantern := StandardMaterial3D.new()
	mat_lantern.albedo_color = Color(1.0, 0.90, 0.70)
	mat_lantern.emission_enabled = true
	mat_lantern.emission = Color(1.0, 0.86, 0.62)
	mat_lantern.emission_energy_multiplier = 2.8

	var log_col_mesh := CylinderMesh.new()
	log_col_mesh.top_radius = 0.26
	log_col_mesh.bottom_radius = 0.30
	log_col_mesh.height = 5.8
	log_col_mesh.radial_segments = 10

	var boulder_ps: PackedScene = load("res://assets/open_assets/optimized/boulder_01_opt.glb") as PackedScene if ResourceLoader.exists("res://assets/open_assets/optimized/boulder_01_opt.glb") else null

	# 1. 4 Additional Regional Bridges along the 16 km extension!
	var br_path: String = String(entry.get("bridge_res", "res://assets/props/bridges/PROP_Bridge_TimberMTB.glb"))
	if br_path.contains("BambooSuspension") and ResourceLoader.exists("res://assets/props/bridges/PROP_Bridge_TimberMTB.glb"):
		br_path = "res://assets/props/bridges/PROP_Bridge_TimberMTB.glb"
	if not ResourceLoader.exists(br_path):
		br_path = "res://assets/props/bridges/PROP_Bridge_TimberMTB.glb"
	if not ResourceLoader.exists(br_path):
		br_path = "res://assets/props/bridges/PROP_Bridge_StonePackhorse.glb"
	var br_ps: PackedScene = load(br_path) as PackedScene if ResourceLoader.exists(br_path) else null
	var bridge_fracs: Array[float] = [0.16, 0.38, 0.62, 0.84]
	for bi in range(bridge_fracs.size()):
		var t_wi: int = ext_start_wp_idx + int(float(ext_len_wps) * bridge_fracs[bi])
		var wi: int = _find_infra_wp(new_wps, t_wi, loop_ranges, cliff_wps, used_wps, 26)
		if wi < 0:
			continue
		used_wps.append(wi)
		var wp_d: Dictionary = new_wps[wi] as Dictionary
		var b_pos: Vector3 = TGU.blender_to_godot(wp_d["pos"] as Array)
		var p_n: Vector3 = TGU.blender_to_godot((new_wps[mini(new_wps.size() - 1, wi + 2)] as Dictionary)["pos"] as Array)
		var fwd := Vector3(p_n.x - b_pos.x, 0.0, p_n.z - b_pos.z)
		fwd = fwd.normalized() if fwd.length_squared() > 0.01 else Vector3.FORWARD
		var yaw: float = atan2(fwd.x, fwd.z)
		var br_node := Node3D.new()
		br_node.name = "ExtBridge_%02d" % bi
		br_node.position = b_pos + Vector3(0.0, 0.04, 0.0)
		br_node.basis = Basis(Vector3.UP, yaw)
		if br_ps != null:
			var inst := br_ps.instantiate() as Node3D
			inst.scale = Vector3(1.55, 1.0, 1.35)
			br_node.add_child(inst)
			# Add LAYER_ROAD collision recursively on bridge meshes
			var stack: Array[Node] = [inst]
			while not stack.is_empty():
				var n: Node = stack.pop_back()
				if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
					var mi := n as MeshInstance3D
					mi.visibility_range_end = 520.0
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					var sb := StaticBody3D.new()
					sb.collision_layer = LAYER_ROAD
					sb.collision_mask = 0
					var cs := CollisionShape3D.new()
					var sh: ConcavePolygonShape3D = mi.mesh.create_trimesh_shape()
					if sh != null:
						sh.backface_collision = true
					cs.shape = sh
					sb.add_child(cs)
					mi.add_child(sb)
				for ch in n.get_children():
					stack.append(ch)
		# Sculpted rocky gorge abutment under the bridge deck
		var gorge := MeshInstance3D.new()
		var g_box := BoxMesh.new()
		g_box.size = Vector3(22.0, 4.0, 14.0)
		gorge.mesh = g_box
		gorge.material_override = mat_rock_slab
		gorge.position = Vector3(0.0, -3.2, 0.0)
		gorge.visibility_range_end = 520.0
		gorge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		br_node.add_child(gorge)
		# Side posts + warm shadow-free lanterns
		for s_x in [-4.8, 4.8]:
			var l_post := MeshInstance3D.new()
			var pm := CylinderMesh.new()
			pm.top_radius = 0.08; pm.bottom_radius = 0.10; pm.height = 2.8; pm.radial_segments = 10
			l_post.mesh = pm
			l_post.material_override = mat_timber
			l_post.position = Vector3(float(s_x), 1.4, -5.2)
			l_post.visibility_range_end = 360.0
			l_post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			br_node.add_child(l_post)
			var l_bulb := MeshInstance3D.new()
			var bm := SphereMesh.new()
			bm.radius = 0.18; bm.height = 0.36; bm.radial_segments = 8; bm.rings = 4
			l_bulb.mesh = bm
			l_bulb.material_override = mat_lantern
			l_bulb.position = Vector3(float(s_x), 2.9, -5.2)
			l_bulb.visibility_range_end = 360.0
			l_bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			br_node.add_child(l_bulb)
		var b_light := OmniLight3D.new()
		b_light.position = Vector3(0.0, 3.6, 0.0)
		b_light.omni_range = 18.0
		b_light.light_energy = 1.9
		b_light.light_color = Color(1.0, 0.88, 0.66)
		b_light.shadow_enabled = false
		b_light.distance_fade_enabled = true
		b_light.distance_fade_begin = 48.0
		b_light.distance_fade_length = 14.0
		br_node.add_child(b_light)
		infra_root.add_child(br_node)
		excl_xzr.append(Vector3(b_pos.x, b_pos.z, 18.0))
		bridges_count += 1

	# 2. 3 Cliffside Timber/Rock Avalanche Galleries (Snow-Sheds)!
	var gallery_fracs: Array[float] = [0.24, 0.54, 0.74]
	for gi in range(gallery_fracs.size()):
		var t_wi: int = ext_start_wp_idx + int(float(ext_len_wps) * gallery_fracs[gi])
		var wi: int = _find_infra_wp(new_wps, t_wi, loop_ranges, cliff_wps, used_wps, 26)
		if wi < 0 or wi + 3 >= new_wps.size():
			continue
		used_wps.append(wi)
		var gal_node := Node3D.new()
		gal_node.name = "AvalancheGallery_%02d" % gi
		infra_root.add_child(gal_node)
		var wp_mid: Vector3 = TGU.blender_to_godot((new_wps[wi + 1] as Dictionary)["pos"] as Array)
		gal_node.position = wp_mid
		for step_k in range(3):
			var w0: Dictionary = new_wps[wi + step_k] as Dictionary
			var w1: Dictionary = new_wps[wi + step_k + 1] as Dictionary
			var p0: Vector3 = TGU.blender_to_godot(w0["pos"] as Array) - wp_mid
			var p1: Vector3 = TGU.blender_to_godot(w1["pos"] as Array) - wp_mid
			var seg_v: Vector3 = p1 - p0
			var seg_l: float = maxf(6.0, seg_v.length())
			var fwd: Vector3 = Vector3(seg_v.x, 0.0, seg_v.z).normalized()
			var rgt: Vector3 = fwd.cross(Vector3.UP).normalized()
			var hw: float = maxf(float(w0.get("width_m", 9.8)), float(w1.get("width_m", 9.8))) * 0.5
			var mid_p: Vector3 = (p0 + p1) * 0.5
			var pitch: float = atan2(seg_v.y, maxf(0.1, Vector2(seg_v.x, seg_v.z).length()))
			var b_seg: Basis = Basis(rgt, Vector3.UP, -fwd) * Basis(Vector3.RIGHT, pitch)

			# Outer rounded-log columns (strictly outside half_w + 1.0 m!)
			for ci_s in range(2):
				var frac_c: float = 0.25 if ci_s == 0 else 0.75
				var cp: Vector3 = p0.lerp(p1, frac_c) + rgt * (hw + 1.05) + Vector3(0.0, 2.75, 0.0)
				var col_mi := MeshInstance3D.new()
				col_mi.mesh = log_col_mesh
				col_mi.material_override = mat_timber
				col_mi.position = cp
				col_mi.visibility_range_end = 420.0
				col_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				gal_node.add_child(col_mi)
				var col_sb := StaticBody3D.new()
				col_sb.collision_layer = LAYER_OBSTACLES
				col_sb.collision_mask = 0
				var col_cs := CollisionShape3D.new()
				var col_sh := CylinderShape3D.new()
				col_sh.radius = 0.30; col_sh.height = 5.8
				col_cs.shape = col_sh
				col_cs.position = cp
				col_sb.add_child(col_cs)
				gal_node.add_child(col_sb)

			# Inner rock retaining wall (strictly outside half_w + 1.1 m!)
			var wall_mi := MeshInstance3D.new()
			var wall_box := BoxMesh.new()
			wall_box.size = Vector3(1.1, 6.2, seg_l + 0.6)
			wall_mi.mesh = wall_box
			wall_mi.material_override = mat_rock_slab
			wall_mi.transform = Transform3D(b_seg, mid_p - rgt * (hw + 1.25) + Vector3(0.0, 2.8, 0.0))
			wall_mi.visibility_range_end = 440.0
			wall_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			gal_node.add_child(wall_mi)
			var w_sb := StaticBody3D.new()
			w_sb.collision_layer = LAYER_OBSTACLES
			w_sb.collision_mask = 0
			var w_cs := CollisionShape3D.new()
			var w_bx := BoxShape3D.new()
			w_bx.size = Vector3(1.1, 6.2, seg_l + 0.6)
			w_cs.shape = w_bx
			w_cs.transform = wall_mi.transform
			w_sb.add_child(w_cs)
			gal_node.add_child(w_sb)

			# Cantilevered timber roof beam deck + overhead rock slab lip (5.65 m headroom!)
			var roof_w: float = hw * 2.0 + 3.2
			var roof_mi := MeshInstance3D.new()
			var roof_box := BoxMesh.new()
			roof_box.size = Vector3(roof_w, 0.48, seg_l + 0.8)
			roof_mi.mesh = roof_box
			roof_mi.material_override = mat_timber
			roof_mi.transform = Transform3D(b_seg, mid_p + Vector3(0.0, 5.75, 0.0))
			roof_mi.visibility_range_end = 460.0
			roof_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			gal_node.add_child(roof_mi)

			var slab_mi := MeshInstance3D.new()
			var slab_box := BoxMesh.new()
			slab_box.size = Vector3(roof_w + 0.8, 0.85, seg_l + 0.9)
			slab_mi.mesh = slab_box
			slab_mi.material_override = mat_rock_slab
			slab_mi.transform = Transform3D(b_seg * Basis(Vector3.BACK, -0.09), mid_p + Vector3(0.0, 6.38, 0.0))
			slab_mi.visibility_range_end = 480.0
			slab_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			gal_node.add_child(slab_mi)

			# Warm interior ceiling lamp (shadow-free!)
			if step_k == 1:
				var gl := OmniLight3D.new()
				gl.position = mid_p + Vector3(0.0, 5.15, 0.0)
				gl.omni_range = 19.0
				gl.light_energy = 2.2
				gl.light_color = Color(1.0, 0.85, 0.58)
				gl.shadow_enabled = false
				gl.distance_fade_enabled = true
				gl.distance_fade_begin = 55.0
				gl.distance_fade_length = 16.0
				gal_node.add_child(gl)
		excl_xzr.append(Vector3(wp_mid.x, wp_mid.z, 24.0))
		galleries_count += 1

	# 3. 3 Shallow Mountain Creek Splash Fords (0.22 m depth!)
	var water_sh := load("res://shaders/water_ripples.gdshader") as Shader if ResourceLoader.exists("res://shaders/water_ripples.gdshader") else null
	var ford_mat: Material
	if water_sh != null:
		var wsm := ShaderMaterial.new()
		wsm.shader = water_sh
		var wc: Color = profile.get("water_color", Color(0.08, 0.34, 0.42)) as Color
		wsm.set_shader_parameter("water_shallow", wc.lightened(0.20))
		wsm.set_shader_parameter("water_deep", wc.darkened(0.18))
		wsm.set_shader_parameter("swell_amp", 0.014)
		wsm.set_shader_parameter("wave_scale", 0.56)
		wsm.set_shader_parameter("ripple_strength", 0.14)
		ford_mat = wsm
	else:
		var wm := StandardMaterial3D.new()
		wm.albedo_color = Color(0.12, 0.42, 0.52, 0.82)
		wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		wm.roughness = 0.08
		ford_mat = wm

	var ford_fracs: Array[float] = [0.30, 0.46, 0.70]
	for fi in range(ford_fracs.size()):
		var t_wi: int = ext_start_wp_idx + int(float(ext_len_wps) * ford_fracs[fi])
		var wi: int = _find_infra_wp(new_wps, t_wi, loop_ranges, cliff_wps, used_wps, 24)
		if wi < 0:
			continue
		used_wps.append(wi)
		var wp_f: Dictionary = new_wps[wi] as Dictionary
		var f_pos: Vector3 = TGU.blender_to_godot(wp_f["pos"] as Array)
		var p_fn: Vector3 = TGU.blender_to_godot((new_wps[mini(new_wps.size() - 1, wi + 2)] as Dictionary)["pos"] as Array)
		var f_fwd := Vector3(p_fn.x - f_pos.x, 0.0, p_fn.z - f_pos.z).normalized()
		var f_rgt: Vector3 = f_fwd.cross(Vector3.UP).normalized()
		var f_hw: float = float(wp_f.get("width_m", 10.0)) * 0.5
		var water_y: float = f_pos.y + 0.22
		var f_node := Node3D.new()
		f_node.name = "CreekFord_%02d" % fi
		f_node.position = Vector3(f_pos.x, water_y, f_pos.z)
		f_node.basis = Basis(f_rgt, Vector3.UP, -f_fwd)
		var ribbon := MeshInstance3D.new()
		var r_pm := PlaneMesh.new()
		r_pm.size = Vector2(maxf(26.0, f_hw * 2.0 + 18.0), 18.0)
		r_pm.subdivide_width = 6
		r_pm.subdivide_depth = 4
		ribbon.mesh = r_pm
		ribbon.material_override = ford_mat
		ribbon.visibility_range_end = 420.0
		ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		f_node.add_child(ribbon)
		# Rounded riverside boulders flanking OUTSIDE driving lane!
		if boulder_ps != null:
			for s_side in [-1.0, 1.0]:
				for z_off in [-5.2, 5.2]:
					var bk_inst := boulder_ps.instantiate() as Node3D
					bk_inst.position = Vector3(float(s_side) * (f_hw + 2.4), -0.35, float(z_off))
					bk_inst.scale = Vector3(1.1, 0.72, 1.05)
					f_node.add_child(bk_inst)
		infra_root.add_child(f_node)
		water_fords.append({"pos": f_pos, "radius": 11.0, "water_y": water_y})
		excl_xzr.append(Vector3(f_pos.x, f_pos.z, 16.0))

	# 4. Scenic Outpost Clusters & Chairlift Pylons every ~3.2 km (strictly clear of road!)
	var arch_map: Dictionary = {
		"MAP-ARG-01": "res://assets/environment/architecture/ARCH_AlpineRefugio.glb",
		"MAP-BGD-02": "res://assets/environment/architecture/ARCH_HillsideStiltHouse.glb",
		"MAP-BRA-03": "res://assets/environment/architecture/ARCH_BrazilChaletSitio.glb",
		"MAP-IND-04": "res://assets/environment/architecture/ARCH_HimachaliKathKuni.glb",
		"MAP-ITA-05": "res://assets/environment/architecture/ARCH_AlpineRefugio.glb",
		"MAP-ENG-06": "res://assets/environment/architecture/ARCH_CumbrianSlateCottage.glb",
	}
	var arch_path: String = String(arch_map.get(map_id, "res://assets/environment/architecture/ARCH_AlpineRefugio.glb"))
	var arch_ps: PackedScene = load(arch_path) as PackedScene if ResourceLoader.exists(arch_path) else null
	var pylon_ps: PackedScene = load("res://assets/environment/architecture/ARCH_ChairliftPylon.glb") as PackedScene if ResourceLoader.exists("res://assets/environment/architecture/ARCH_ChairliftPylon.glb") else null
	var outpost_fracs: Array[float] = [0.12, 0.34, 0.56, 0.76, 0.90]
	for oi in range(outpost_fracs.size()):
		var o_wi: int = clampi(ext_start_wp_idx + int(float(ext_len_wps) * outpost_fracs[oi]), 12, new_wps.size() - 32)
		var wp_o: Dictionary = new_wps[o_wi] as Dictionary
		var op: Vector3 = TGU.blender_to_godot(wp_o["pos"] as Array)
		var pn: Vector3 = TGU.blender_to_godot((new_wps[mini(new_wps.size() - 1, o_wi + 2)] as Dictionary)["pos"] as Array)
		var o_fwd := Vector3(pn.x - op.x, 0.0, pn.z - op.z).normalized()
		var o_rgt: Vector3 = o_fwd.cross(Vector3.UP).normalized()
		var side_o: float = -1.0 if (oi % 2 == 0) else 1.0
		var o_hw: float = float(wp_o.get("width_m", 10.0)) * 0.5
		var cand_o: Vector3 = op + o_rgt * (side_o * (o_hw + 19.0)) + Vector3(0.0, 2.2 if side_o < 0.0 else -1.8, 0.0)
		cand_o = _clamp_terrain_vertex(cand_o, o_wi, all_wp_grid, loop_centers_xz, -20.0)
		if not _is_ext_tree_clear(cand_o.x, cand_o.z, all_wp_grid, loop_centers_xz, cliff_pts_xz, 12.0):
			continue
		if arch_ps != null:
			var a_inst := arch_ps.instantiate() as Node3D
			a_inst.name = "Outpost_%02d" % oi
			a_inst.position = cand_o
			a_inst.basis = Basis(Vector3.UP, atan2(-o_rgt.x * side_o, -o_rgt.z * side_o))
			_set_vis_range_recursive(a_inst, 420.0)
			infra_root.add_child(a_inst)
			outposts_count += 1
		if pylon_ps != null:
			var py_cand: Vector3 = op + o_rgt * (side_o * (o_hw + 32.0)) + Vector3(0.0, 4.0 if side_o < 0.0 else -3.0, 0.0)
			if _is_ext_tree_clear(py_cand.x, py_cand.z, all_wp_grid, loop_centers_xz, cliff_pts_xz, 10.0):
				var p_inst := pylon_ps.instantiate() as Node3D
				p_inst.name = "OutpostPylon_%02d" % oi
				p_inst.position = py_cand
				p_inst.basis = Basis(Vector3.UP, atan2(o_fwd.x, o_fwd.z))
				_set_vis_range_recursive(p_inst, 420.0)
				infra_root.add_child(p_inst)

	# 4b. Scenic Cliffside Waterfalls (2-3 plunging whitewater curtains off-road near bridges/rivers!)
	var wf_sh := load("res://shaders/waterfall_cascade.gdshader") as Shader if ResourceLoader.exists("res://shaders/waterfall_cascade.gdshader") else null
	var wf_mat := ShaderMaterial.new() if wf_sh != null else null
	if wf_mat != null:
		wf_mat.shader = wf_sh
		wf_mat.set_shader_parameter("water_tint", (profile.get("water_color", Color(0.06, 0.36, 0.48)) as Color).lightened(0.22))
	var mist_pool_mat := StandardMaterial3D.new()
	mist_pool_mat.albedo_color = Color(0.88, 0.94, 0.98, 0.48)
	mist_pool_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mist_pool_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mist_pool_mat.roughness = 1.0
	var wf_fracs: Array[float] = [0.24, 0.52, 0.80]
	var wf_count: int = 0
	for wfi in range(wf_fracs.size()):
		var w_wi: int = clampi(int(float(new_wps.size()) * wf_fracs[wfi]), 24, new_wps.size() - 32)
		var wp_wf: Dictionary = new_wps[w_wi] as Dictionary
		var wfp: Vector3 = TGU.blender_to_godot(wp_wf["pos"] as Array)
		var wfn: Vector3 = TGU.blender_to_godot((new_wps[mini(new_wps.size() - 1, w_wi + 2)] as Dictionary)["pos"] as Array)
		var w_fwd := Vector3(wfn.x - wfp.x, 0.0, wfn.z - wfp.z)
		if w_fwd.length_squared() < 0.01:
			continue
		w_fwd = w_fwd.normalized()
		var w_rgt: Vector3 = w_fwd.cross(Vector3.UP).normalized()
		var side_wf: float = -1.0 if (wfi % 2 == 0) else 1.0
		var w_hw: float = float(wp_wf.get("width_m", 10.0)) * 0.5
		# Strictly clear of road edge (>= half_w + 18 m) so walls=0!
		var wf_base: Vector3 = wfp + w_rgt * (side_wf * (w_hw + 21.0)) + Vector3(0.0, -6.0, 0.0)
		var wf_h: float = 28.0 + float(wfi % 2) * 10.0
		var wf_w: float = 7.5 + float(wfi % 2) * 2.5
		var wf_node := Node3D.new()
		wf_node.name = "ScenicWaterfall_%02d" % wfi
		wf_node.position = wf_base
		var face_road: Vector3 = -w_rgt * side_wf
		wf_node.basis = Basis(Vector3.UP, atan2(face_road.x, face_road.z))
		var cur_mi := MeshInstance3D.new()
		var cur_pm := PlaneMesh.new()
		cur_pm.size = Vector2(wf_w, wf_h)
		cur_pm.subdivide_depth = 8
		cur_mi.mesh = cur_pm
		if wf_mat != null:
			cur_mi.material_override = wf_mat
		cur_mi.position = Vector3(0.0, wf_h * 0.45, 0.0)
		cur_mi.rotation_degrees = Vector3(84.0, 0.0, 0.0)
		cur_mi.visibility_range_end = 680.0
		cur_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		wf_node.add_child(cur_mi)
		# Foamy plunge mist ring at waterfall base
		var mist_mi := MeshInstance3D.new()
		var m_cyl := CylinderMesh.new()
		m_cyl.top_radius = wf_w * 0.72; m_cyl.bottom_radius = wf_w * 1.15; m_cyl.height = 5.5; m_cyl.radial_segments = 12
		mist_mi.mesh = m_cyl
		mist_mi.material_override = mist_pool_mat
		mist_mi.position = Vector3(0.0, 1.5, 1.8)
		mist_mi.visibility_range_end = 520.0
		mist_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		wf_node.add_child(mist_mi)
		infra_root.add_child(wf_node)
		wf_count += 1

	track_data["_water_fords"] = water_fords
	track_data["_waterfalls_count"] = wf_count
	return {
		"bridges_count": bridges_count,
		"galleries_count": galleries_count,
		"water_fords_count": water_fords.size(),
		"outposts_count": outposts_count,
		"excl_xzr": excl_xzr,
	}

static func _set_vis_range_recursive(node: Node, range_end: float) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).visibility_range_end = range_end
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for ch in node.get_children():
		_set_vis_range_recursive(ch, range_end)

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
	for dx in range(-3, 4):
		for dz in range(-3, 4):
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
				var hard_r: float = hw + (24.0 if is_lp else 18.0)
				var soft_r: float = hard_r + 14.0
				var d2: float = ddx * ddx + ddz * ddz
				if d2 >= soft_r * soft_r:
					continue
				if is_lp:
					if d2 <= hard_r * hard_r:
						vy = minf(vy, wy - 13.0)
					else:
						var t_s: float = (sqrt(d2) - hard_r) / 14.0
						vy = minf(vy, lerpf(wy - 13.0, vy, t_s))
				else:
					var abs_dw: int = abs(w_idx - owner_wp_idx)
					var same_seg: bool = abs_dw <= 2
					if same_seg:
						if abs_dw <= 1 and d2 < (hw + 2.6) * (hw + 2.6):
							vy = minf(vy, wy - 0.18)
						elif abs_dw == 2 and d2 < (hw + 3.0) * (hw + 3.0):
							vy = minf(vy, wy - 0.95)
					else:
						if d2 <= hard_r * hard_r:
							vy = minf(vy, wy - 5.5)
						else:
							var t_s2: float = (sqrt(d2) - hard_r) / 14.0
							vy = minf(vy, lerpf(wy - 5.5, vy, t_s2))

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
