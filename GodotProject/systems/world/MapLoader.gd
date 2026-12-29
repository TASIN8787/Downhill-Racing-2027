class_name MapLoader
extends Node3D

## Unified Godot 4.8 Runtime Map Loader for Downhill Racing 2027 (All 6 V4 Maps).
## - Upgrades TerrainMesh -> terrain_splat_v3.gdshader, TrackRibbon -> road_wet_puddles.gdshader, Water -> water_ripples.gdshader
## - Guaranteed 2x2 neutral fallback texture + flat normal (NEVER binds null into ShaderMaterial!)
## - Atomic load_map() validation: validates catalog, JSON & GLB BEFORE destroying previous map!
## - Adds Jolt Physics static trimesh collision on TrackRibbon (Layer 1 Road), TerrainMesh (Layer 2 Terrain),
##   bridges (Layer 1 Road), start chute dirt apron & launch ramp (Layer 1 Road), and ramps/barriers (Layer 3 Obstacles)
## - Chunks real MultiMeshInstance3D trees & rocks from track_data.json across spatial sectors (sub-mesh extraction cached once!)
## - Raycast-snaps boulders & RockColliders solidly onto actual Layer 2 Terrain via resnap_rocks_to_ground()

const CATALOG_PATH: String = "res://assets/maps/map_catalog.json"
const TGU := preload("res://systems/world/TrackGeoUtil.gd")
const WCB_SCRIPT := preload("res://systems/world/WorldContinuityBuilder.gd")
const AUD_SCRIPT := preload("res://systems/world/RaceAudienceSystem.gd")
const TOB_SCRIPT := preload("res://systems/world/TrackObstacleBuilder.gd")
const TGB_SCRIPT := preload("res://systems/world/TrackGuardrailBuilder.gd")
const ETB_SCRIPT := preload("res://systems/world/ExtendedTrackBuilder.gd")
const PLB_SCRIPT := preload("res://systems/world/PropLibraryBuilder.gd")
const TERRAIN_SHADER_PATH: String = "res://shaders/terrain_splat_v3.gdshader"
const ROAD_SHADER_PATH: String = "res://shaders/road_wet_puddles.gdshader"
const WATER_SHADER_PATH: String = "res://shaders/water_ripples.gdshader"
const FOLIAGE_SHADER_PATH: String = "res://shaders/foliage_3d_canopy.gdshader"

const LAYER_ROAD: int = 1
const LAYER_TERRAIN: int = 2
const LAYER_OBSTACLES: int = 4

var catalog: Dictionary = {}
var current_map_id: String = ""
var current_track_data: Dictionary = {}
var current_root: Node3D
var road_material: ShaderMaterial
var terrain_material: ShaderMaterial
var current_map_bounds_half: float = 760.0
var last_load_stats: Dictionary = {}
var _finish_arena_info: Dictionary = {}
var _map_accent_color: Color = Color("#38BDF8")
var _effective_water_y: float = 14.2
var _tex_cache: Dictionary = {}
var _scene_cache: Dictionary = {}
var _asset_rad_cache: Dictionary = {}
var _fallback_white: ImageTexture
var _fallback_normal: ImageTexture
var _fallback_gray: ImageTexture
var _wp_positions_godot: Array[Vector3] = []
var _wp_poses_cached: Array[Dictionary] = []
var _last_prog_wp_idx: int = 0
var _foliage_shader: Shader = null
var _impostor_shader: Shader = null
var _foliage_mat_cache: Dictionary = {}
var _impostor_mesh_cache: Dictionary = {}
static var _terrain_chunk_cache: Dictionary = {} # map_id -> Array[ArrayMesh]
var _rock_convex_cache: Dictionary = {}
var _bark_normal_tex: Texture2D = null
var _spawned_rock_positions: Array[Vector3] = []
var _current_y_scale: float = 1.0
var _current_catalog_entry: Dictionary = {}
var _current_profile: Dictionary = {}
var _last_max_tree_h: float = 0.0
var _lod_scale: float = 1.0
var _veg_density: float = 1.0
var _road_grid: Dictionary = {}
var _lake_bounds_list: Array[AABB] = []
var _lake_tris_world: PackedVector3Array = PackedVector3Array()
var _water_fords: Array = []
var _valley_water_y: float = -9999.0
const ROAD_CELL_M: float = 24.0
const MAP_CHECKPOINT_COUNTS: Dictionary = {
	"MAP-ARG-01": 14,
	"MAP-BGD-02": 12,
	"MAP-BRA-03": 14,
	"MAP-IND-04": 15,
	"MAP-ITA-05": 13,
	"MAP-ENG-06": 12,
}

func get_checkpoint_fracs(map_id: String = "") -> PackedFloat32Array:
	var mid: String = map_id if not map_id.is_empty() else current_map_id
	var cnt: int = clampi(int(MAP_CHECKPOINT_COUNTS.get(mid, 12)), 12, 15)
	var out := PackedFloat32Array()
	out.resize(cnt)
	for i in range(cnt):
		out[i] = lerpf(0.068, 0.932, float(i) / float(maxi(1, cnt - 1)))
	return out

func _ready() -> void:
	_init_fallbacks()
	_load_catalog()

func _init_fallbacks() -> void:
	if _fallback_white != null:
		return
	var iw := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	iw.fill(Color(0.65, 0.62, 0.58, 1.0))
	_fallback_white = ImageTexture.create_from_image(iw)

	var inrm := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	inrm.fill(Color(0.5, 0.5, 1.0, 1.0))
	_fallback_normal = ImageTexture.create_from_image(inrm)

	var ig := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	ig.fill(Color(0.5, 0.5, 0.5, 1.0))
	_fallback_gray = ImageTexture.create_from_image(ig)

func _load_catalog() -> void:
	if not FileAccess.file_exists(CATALOG_PATH):
		push_error("MapLoader: missing catalog at %s" % CATALOG_PATH)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(CATALOG_PATH))
	if parsed is Dictionary:
		catalog = parsed as Dictionary

func _load_tex(res_path: String, kind: String = "albedo") -> Texture2D:
	_init_fallbacks()
	if res_path.is_empty():
		return _fallback_normal if kind == "normal" else (_fallback_gray if kind == "rough" else _fallback_white)
	if _tex_cache.has(res_path):
		return _tex_cache[res_path] as Texture2D
	if ResourceLoader.exists(res_path):
		var tex := load(res_path) as Texture2D
		if tex != null:
			_tex_cache[res_path] = tex
			return tex
	return _fallback_normal if kind == "normal" else (_fallback_gray if kind == "rough" else _fallback_white)

func _load_scene(res_path: String) -> PackedScene:
	if res_path.is_empty() or not ResourceLoader.exists(res_path):
		return null
	if _scene_cache.has(res_path):
		return _scene_cache[res_path] as PackedScene
	var ps := load(res_path) as PackedScene
	if ps != null:
		_scene_cache[res_path] = ps
	return ps

func _clear_per_map_textures() -> void:
	_tex_cache.clear()
	_scene_cache.clear()
	_foliage_mat_cache.clear()
	_impostor_mesh_cache.clear()
	_rock_convex_cache.clear()

func unload_current_map() -> void:
	if current_root != null:
		if current_root.get_parent() == self:
			remove_child(current_root)
		current_root.free()
		current_root = null
	road_material = null
	_lake_bounds_list.clear()
	_lake_tris_world.clear()
	_water_fords.clear()
	_valley_water_y = -9999.0
	_clear_per_map_textures()

static func blender_to_godot(arr: Array) -> Vector3:
	return TGU.blender_to_godot(arr)

func load_map(map_id: String) -> bool:
	if catalog.is_empty():
		_load_catalog()
	if not catalog.has(map_id):
		push_error("MapLoader: unknown map_id '%s'" % map_id)
		return false

	# Validate JSON & GLB FIRST into local variables before touching active map state!
	var entry: Dictionary = catalog[map_id] as Dictionary
	var new_track_data: Dictionary = {}
	var tdata_path: String = String(entry.get("track_data_res", ""))
	if tdata_path.is_empty() or not FileAccess.file_exists(tdata_path):
		push_error("MapLoader: missing track_data at %s" % tdata_path)
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(tdata_path))
	if not (parsed is Dictionary):
		push_error("MapLoader: invalid JSON track_data at %s" % tdata_path)
		return false
	new_track_data = parsed as Dictionary

	var glb_path: String = String(entry.get("glb_res", ""))
	var scene_res: PackedScene = load(glb_path) as PackedScene if (not glb_path.is_empty() and ResourceLoader.exists(glb_path)) else null
	if scene_res == null:
		push_error("MapLoader: missing GLB %s" % glb_path)
		return false

	# Validation succeeded — now safely tear down previous map & clear all per-map caches
	unload_current_map()

	_wp_positions_godot.clear()
	_wp_poses_cached.clear()
	_last_prog_wp_idx = 0
	_finish_arena_info = {}
	_lake_bounds_list.clear()
	_lake_tris_world.clear()
	_water_fords.clear()
	_valley_water_y = -9999.0
	last_load_stats = {}

	current_map_id = map_id
	current_track_data = new_track_data
	_current_catalog_entry = entry
	var profile: Dictionary = WCB_SCRIPT.get_profile(map_id)
	_current_profile = profile
	_map_accent_color = profile.get("accent", Color("#38BDF8")) as Color

	# Lift base mountain atomically so the ENTIRE 22 km race descends gradually from summit to valley!
	var base_mountain_lift_y: float = ETB_SCRIPT.compute_mountain_lift_m(current_track_data, map_id)
	if base_mountain_lift_y > 0.1:
		ETB_SCRIPT.shift_base_track_data_y(current_track_data, base_mountain_lift_y)

	current_map_bounds_half = maxf(250.0, float(current_track_data.get("basin_size_m", 1520.0)) * 0.5)
	_effective_water_y = float(current_track_data.get("water_z_m", 14.2))

	current_root = Node3D.new()
	current_root.name = map_id
	add_child(current_root)

	var inst := scene_res.instantiate() as Node3D
	inst.name = "TerrainAndTrack"
	inst.position.y = base_mountain_lift_y
	current_root.add_child(inst)

	# Lift & slim selected mountain courses (Argentina & Bangladesh) atomically BEFORE caching waypoints/meshes!
	_current_y_scale = _apply_map_height_and_width_profile(inst, map_id)

	var min_wp_y: float = 1e9
	var wps: Array = current_track_data.get("waypoints", []) as Array
	for wi_c in range(wps.size()):
		var wp: Dictionary = wps[wi_c] as Dictionary
		var gpos: Vector3 = TGU.blender_to_godot(wp["pos"] as Array)
		_wp_positions_godot.append(gpos)
		_wp_poses_cached.append(TGU.get_waypoint_pose(current_track_data, wi_c))
		if gpos.y < min_wp_y:
			min_wp_y = gpos.y
	if wps.is_empty():
		min_wp_y = _effective_water_y + 4.0
	_build_road_clearance_grid()

	var terrain_mat: ShaderMaterial = _build_terrain_material(entry)
	terrain_material = terrain_mat
	road_material = _build_road_material(entry, profile)
	var water_mat: ShaderMaterial = _build_water_material(entry, profile)

	var water_meshes: Array[MeshInstance3D] = []
	var terrain_meshes: Array[MeshInstance3D] = []
	var min_ribbon_y: float = 1e9
	min_ribbon_y = _upgrade_meshes_recursive(inst, terrain_mat, road_material, water_mat, water_meshes, terrain_meshes, min_ribbon_y)
	var base_min_road_y: float = minf(min_wp_y, (min_ribbon_y + base_mountain_lift_y) if min_ribbon_y < 1e8 else min_wp_y)

	# Extend every mountain course seamlessly to ~22.0 km with 360-deg downhill road loops & cliff drops!
	var ext_stats: Dictionary = ETB_SCRIPT.extend_track_to_22km(
		current_root, current_track_data, entry, current_map_id, profile, road_material
	)
	if bool(ext_stats.get("extended", false)):
		_wp_positions_godot.clear()
		_wp_poses_cached.clear()
		min_wp_y = 1e9
		wps = current_track_data.get("waypoints", []) as Array
		for wi_e in range(wps.size()):
			var wp_e: Dictionary = wps[wi_e] as Dictionary
			var gpos_e: Vector3 = TGU.blender_to_godot(wp_e["pos"] as Array)
			_wp_positions_godot.append(gpos_e)
			_wp_poses_cached.append(TGU.get_waypoint_pose(current_track_data, wi_e))
			if gpos_e.y < min_wp_y:
				min_wp_y = gpos_e.y
		current_map_bounds_half = maxf(current_map_bounds_half, float(current_track_data.get("basin_size_m", 2400.0)) * 0.5)
		_build_road_clearance_grid()

	# Fix HorizonMountains floating dark ceiling: expand inner hole outside entire 22 km course & anchor to valley floor!
	var finish_y: float = float(ETB_SCRIPT.TARGET_MAP_FINISH_Y.get(current_map_id, 42.0))
	var zero_horizon_ceiling_ok: bool = _fix_horizon_mountains(inst, current_map_bounds_half, finish_y)

	# Carve/clamp base TerrainMesh strictly BELOW TrackRibbon so terrain NEVER pokes through roads!
	var ext_start_i: int = int(current_track_data.get("ext_start_wp_idx", -1))
	for t_mi in terrain_meshes:
		if ext_start_i > 0:
			_carve_base_terrain_for_extended_road(t_mi, ext_start_i, base_mountain_lift_y)
		_ensure_base_terrain_below_road(t_mi, base_mountain_lift_y)
		_add_trimesh_collision(t_mi, LAYER_TERRAIN)
		_build_chunked_terrain_visuals(t_mi, terrain_mat)
	var ext_track_len_m: float = float(ext_stats.get("total_length_m", current_track_data.get("track_length_3d_m", 0.0)))
	var ext_road_loops: int = int(ext_stats.get("road_loops", 0))
	var ext_cliff_chutes: int = int(ext_stats.get("cliff_chutes", 0))
	var ext_self_overlaps: int = int(ext_stats.get("self_overlaps", 0))
	var ext_road_intrusions: int = int(ext_stats.get("ext_road_intrusions", 0))
	var ext_c_turns: int = int(ext_stats.get("c_turns", 0))
	var ext_u_turns: int = int(ext_stats.get("u_turns", 0))
	var ext_s_chicanes: int = int(ext_stats.get("s_chicanes", 0))
	var ext_bridges_count: int = int(ext_stats.get("bridges_count", 0))
	var ext_galleries_count: int = int(ext_stats.get("galleries_count", 0))
	var ext_fords_count: int = int(ext_stats.get("water_fords_count", 0))
	var ext_has_uphill: bool = bool(ext_stats.get("has_uphill_rollers", false))
	var ext_has_steep: bool = bool(ext_stats.get("has_steep_downhill", false))
	var ext_nonlinear_ok: bool = bool(ext_stats.get("nonlinear_up_down_rhythm_ok", false))
	var ext_min_grade: float = float(ext_stats.get("min_grade_pct", 0.0))
	var ext_max_grade: float = float(ext_stats.get("max_grade_pct", 0.0))

	# Keep upper mountain glacial lake flush inside its alpine bowl & trim floating ocean triangles over extended road!
	var raw_water_z: float = float(current_track_data.get("water_z_m", 14.2))
	_effective_water_y = raw_water_z
	if raw_water_z > base_min_road_y - 1.5:
		var shift_y: float = (base_min_road_y - 1.8) - raw_water_z
		_effective_water_y = base_min_road_y - 1.8
		for w_mi in water_meshes:
			w_mi.position.y += shift_y
	current_track_data["_effective_water_y"] = _effective_water_y
	terrain_mat.set_shader_parameter("shoreline_y", _effective_water_y)
	var zero_road_underwater_ok: bool = _filter_water_meshes(water_meshes, ext_start_i)

	WCB_SCRIPT.build_continuous_world_skirt(current_root, current_track_data, profile)
	_valley_water_y = float(current_track_data.get("_valley_water_y", -9999.0))
	_water_fords = current_track_data.get("_water_fords", []) as Array
	WCB_SCRIPT.build_start_chute_pad(current_root, current_track_data, entry, profile)
	_finish_arena_info = WCB_SCRIPT.build_finish_arena_plaza(current_root, current_track_data, entry, current_map_id, profile)
	_prune_ext_trees_against_road()
	_place_bridge_and_props(entry)
	WCB_SCRIPT.build_world_perimeter_walls(current_root, current_map_bounds_half)

	var aud_stats: Dictionary = AUD_SCRIPT.populate_map(
		current_root,
		current_track_data,
		_wp_positions_godot,
		current_map_id,
		_finish_arena_info,
		_map_accent_color,
		get_checkpoint_fracs(current_map_id)
	)
	last_load_stats["track_length_m"] = ext_track_len_m
	last_load_stats["road_loops"] = ext_road_loops
	last_load_stats["cliff_chutes"] = ext_cliff_chutes
	last_load_stats["self_overlaps"] = ext_self_overlaps
	last_load_stats["ext_road_intrusions"] = ext_road_intrusions
	last_load_stats["c_turns"] = ext_c_turns
	last_load_stats["u_turns"] = ext_u_turns
	last_load_stats["s_chicanes"] = ext_s_chicanes
	last_load_stats["bridges_count"] = int(last_load_stats.get("bridge", 0)) + ext_bridges_count
	last_load_stats["galleries_count"] = ext_galleries_count
	last_load_stats["water_fords_count"] = ext_fords_count
	last_load_stats["has_uphill_rollers"] = ext_has_uphill
	last_load_stats["has_steep_downhill"] = ext_has_steep
	last_load_stats["nonlinear_up_down_rhythm_ok"] = ext_nonlinear_ok
	last_load_stats["min_grade_pct"] = ext_min_grade
	last_load_stats["max_grade_pct"] = ext_max_grade
	last_load_stats["zero_horizon_ceiling_ok"] = zero_horizon_ceiling_ok
	last_load_stats["zero_road_underwater_ok"] = zero_road_underwater_ok
	last_load_stats["audience"] = int(aud_stats.get("spectators", 0))
	last_load_stats["flags"] = int(aud_stats.get("flags", 0))
	last_load_stats["tents"] = int(aud_stats.get("tents", 0))
	last_load_stats["tape_segments"] = int(aud_stats.get("tape_segments", 0))
	last_load_stats["effective_water_y"] = _effective_water_y
	last_load_stats["bounds_half_m"] = current_map_bounds_half
	last_load_stats["road_intrusions"] = _audit_road_intrusions()
	return true

func _build_road_clearance_grid() -> void:
	_road_grid.clear()
	var wps: Array = current_track_data.get("waypoints", []) as Array
	var n_pts: int = _wp_positions_godot.size()
	if n_pts == 0:
		return
	var get_hw := func(idx: int) -> float:
		var hw_v: float = 6.2
		if idx >= 0 and idx < wps.size() and wps[idx] is Dictionary:
			hw_v = float((wps[idx] as Dictionary).get("width_m", 12.0)) * 0.5
		if idx <= 10:
			hw_v = maxf(hw_v, 14.0)
		elif idx >= n_pts - 18:
			hw_v = maxf(hw_v, 28.0)
		return hw_v
	# Store EXACT 2D road segments (Array [p0.x, p0.z, p1.x, p1.z, max_hw]) across every crossed grid cell!
	for i in range(0, maxi(0, n_pts - 1)):
		var p0: Vector3 = _wp_positions_godot[i]
		var p1: Vector3 = _wp_positions_godot[mini(i + 1, n_pts - 1)]
		var hw_seg: float = maxf(float(get_hw.call(i)), float(get_hw.call(mini(i + 1, n_pts - 1))))
		var cmin_x: int = int(floor(minf(p0.x, p1.x) / ROAD_CELL_M))
		var cmax_x: int = int(floor(maxf(p0.x, p1.x) / ROAD_CELL_M))
		var cmin_z: int = int(floor(minf(p0.z, p1.z) / ROAD_CELL_M))
		var cmax_z: int = int(floor(maxf(p0.z, p1.z) / ROAD_CELL_M))
		var seg_rec := [p0.x, p0.z, p1.x, p1.z, hw_seg]
		for cx_s in range(cmin_x, cmax_x + 1):
			for cz_s in range(cmin_z, cmax_z + 1):
				var ck: int = (cx_s + 2048) * 4096 + (cz_s + 2048)
				if not _road_grid.has(ck):
					_road_grid[ck] = []
				(_road_grid[ck] as Array).append(seg_rec)

func _is_clear_of_road(wx: float, wz: float, extra_margin: float) -> bool:
	if _road_grid.is_empty():
		return true
	var loop_centers: Array = current_track_data.get("loop_centers_xz", []) as Array
	for lc_v in loop_centers:
		if lc_v is Vector3:
			var lc: Vector3 = lc_v as Vector3
			var ddx_l: float = wx - lc.x
			var ddz_l: float = wz - lc.y
			if ddx_l * ddx_l + ddz_l * ddz_l < 3136.0: # 56 m full 360-deg loop clearance!
				return false
	var cx: int = int(floor(wx / ROAD_CELL_M))
	var cz: int = int(floor(wz / ROAD_CELL_M))
	for dx in range(-2, 3):
		for dz in range(-2, 3):
			var ck: int = (cx + dx + 2048) * 4096 + (cz + dz + 2048)
			if not _road_grid.has(ck):
				continue
			for item_v in (_road_grid[ck] as Array):
				var sr: Array = item_v as Array
				var x0: float = float(sr[0]); var z0: float = float(sr[1])
				var x1: float = float(sr[2]); var z1: float = float(sr[3])
				var hw_s: float = float(sr[4])
				var abx: float = x1 - x0; var abz: float = z1 - z0
				var ab2: float = abx * abx + abz * abz
				var t: float = clampf(((wx - x0) * abx + (wz - z0) * abz) / ab2, 0.0, 1.0) if ab2 > 1e-4 else 0.0
				var px: float = x0 + abx * t; var pz: float = z0 + abz * t
				var r: float = hw_s + extra_margin
				var ddx: float = wx - px; var ddz: float = wz - pz
				if ddx * ddx + ddz * ddz < r * r:
					return false
	if not _finish_arena_info.is_empty():
		var ap: Vector3 = _finish_arena_info.get("arch_pos", Vector3.ZERO) as Vector3
		var af: Vector3 = _finish_arena_info.get("fwd", Vector3.FORWARD) as Vector3
		var ar: Vector3 = _finish_arena_info.get("right", Vector3.RIGHT) as Vector3
		af.y = 0.0; ar.y = 0.0
		if af.length_squared() > 0.01 and ar.length_squared() > 0.01:
			af = af.normalized(); ar = ar.normalized()
			var rel := Vector3(wx - ap.x, 0.0, wz - ap.z)
			var fwd_d: float = rel.dot(af)
			var lat_d: float = absf(rel.dot(ar))
			if fwd_d >= -16.0 and fwd_d <= 96.0 and lat_d <= 22.0 + extra_margin:
				return false
	return true

func _prune_ext_trees_against_road() -> void:
	if current_root == null:
		return
	var ext_h: Node = current_root.get_node_or_null("Extended22kmCanyon")
	if ext_h == null:
		return
	var zero_xf := Transform3D(Basis.IDENTITY.scaled(Vector3(0.0001, 0.0001, 0.0001)), Vector3(0.0, -9999.0, 0.0))
	for c_node in ext_h.get_children():
		var et_mmi := c_node.get_node_or_null("ExtTreesMM") as MultiMeshInstance3D
		if et_mmi == null or et_mmi.multimesh == null:
			continue
		var emm: MultiMesh = et_mmi.multimesh
		var imp_mmi := c_node.get_node_or_null("ExtTreesImpostorMM") as MultiMeshInstance3D
		var imp_mm: MultiMesh = imp_mmi.multimesh if imp_mmi != null else null
		var wpts: PackedVector3Array = et_mmi.get_meta("inst_world_pts", PackedVector3Array()) as PackedVector3Array
		var has_wpts: bool = wpts.size() == emm.instance_count
		for i in range(emm.instance_count):
			var wp_e: Vector3
			if has_wpts:
				wp_e = wpts[i]
				if wp_e.y < -5000.0:
					continue
			else:
				var xf_e: Transform3D = emm.get_instance_transform(i)
				if xf_e.origin.y < -5000.0:
					continue
				wp_e = c_node.position + xf_e.origin
			if not _is_clear_of_road(wp_e.x, wp_e.z, 5.5):
				emm.set_instance_transform(i, zero_xf)
				if imp_mm != null and i < imp_mm.instance_count:
					imp_mm.set_instance_transform(i, zero_xf)
				if has_wpts:
					wpts[i] = Vector3(0.0, -9999.0, 0.0)
		if has_wpts:
			et_mmi.set_meta("inst_world_pts", wpts)

func _ensure_base_terrain_below_road(mi: MeshInstance3D, base_lift_y: float) -> void:
	if mi == null or mi.mesh == null or mi.mesh.get_surface_count() < 1 or _wp_positions_godot.is_empty():
		return
	var wps: Array = current_track_data.get("waypoints", []) as Array
	var arrs: Array = mi.mesh.surface_get_arrays(0)
	if arrs.size() <= Mesh.ARRAY_VERTEX:
		return
	var verts: PackedVector3Array = (arrs[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
	var modified: bool = false
	var n_wps: int = _wp_positions_godot.size()
	# Sample ACTUAL sculpted TrackRibbon heights per waypoint so terrain stays flush (<=0.12m) under lifted base ribbons!
	var wp_road_pts: PackedVector3Array = _wp_positions_godot.duplicate()
	var rgrid: Dictionary = {}
	for wi in range(n_wps):
		var gp: Vector3 = wp_road_pts[wi]
		var cx: int = int(floor(gp.x / 24.0))
		var cz: int = int(floor(gp.z / 24.0))
		var ck: int = (cx + 2048) * 4096 + (cz + 2048)
		if not rgrid.has(ck):
			rgrid[ck] = []
		(rgrid[ck] as Array).append(wi)
	if current_root != null:
		var rib_mi := current_root.find_child("*TrackRibbon*", true, false) as MeshInstance3D
		if rib_mi != null and rib_mi.mesh != null and rib_mi.mesh.get_surface_count() > 0:
			var r_arrs: Array = rib_mi.mesh.surface_get_arrays(0)
			if r_arrs.size() > Mesh.ARRAY_VERTEX:
				var r_verts: PackedVector3Array = r_arrs[Mesh.ARRAY_VERTEX] as PackedVector3Array
				var has_rib := PackedByteArray()
				has_rib.resize(n_wps)
				has_rib.fill(0)
				for rv in r_verts:
					var rcx: int = int(floor(rv.x / 24.0))
					var rcz: int = int(floor(rv.z / 24.0))
					for ddx in range(-1, 2):
						for ddz in range(-1, 2):
							var rck: int = (rcx + ddx + 2048) * 4096 + (rcz + ddz + 2048)
							if not rgrid.has(rck):
								continue
							for wi_v in (rgrid[rck] as Array):
								var wi_r: int = int(wi_v)
								var gp_r: Vector3 = _wp_positions_godot[wi_r]
								var d2_r: float = (rv.x - gp_r.x) * (rv.x - gp_r.x) + (rv.z - gp_r.z) * (rv.z - gp_r.z)
								if d2_r < 20.25:
									var wy_r: float = rv.y + base_lift_y
									if has_rib[wi_r] == 0 or wy_r > wp_road_pts[wi_r].y:
										has_rib[wi_r] = 1
										wp_road_pts[wi_r] = Vector3(gp_r.x, wy_r, gp_r.z)
	for vi in range(verts.size()):
		var v: Vector3 = verts[vi]
		var cx: int = int(floor(v.x / 24.0))
		var cz: int = int(floor(v.z / 24.0))
		var nearest_d2: float = 1e20
		var nearest_y: float = v.y
		var nearest_hw: float = 4.0
		var found_near: bool = false
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var ck: int = (cx + dx + 2048) * 4096 + (cz + dz + 2048)
				if not rgrid.has(ck):
					continue
				for wi_v in (rgrid[ck] as Array):
					var wi: int = int(wi_v)
					var p0: Vector3 = wp_road_pts[wi]
					var hw0: float = float((wps[wi] as Dictionary).get("width_m", 8.0)) * 0.5 if (wi < wps.size() and wps[wi] is Dictionary) else 4.0
					var soft_r: float = hw0 + 4.0
					if wi < n_wps - 1:
						var p1: Vector3 = wp_road_pts[wi + 1]
						var abx: float = p1.x - p0.x
						var abz: float = p1.z - p0.z
						var ab2: float = abx * abx + abz * abz
						var t: float = clampf(((v.x - p0.x) * abx + (v.z - p0.z) * abz) / ab2, 0.0, 1.0) if ab2 > 1e-4 else 0.0
						var px: float = p0.x + abx * t
						var pz: float = p0.z + abz * t
						var ddx: float = v.x - px
						var ddz: float = v.z - pz
						var d2: float = ddx * ddx + ddz * ddz
						if d2 < soft_r * soft_r and d2 < nearest_d2:
							nearest_d2 = d2
							nearest_y = lerpf(p0.y, p1.y, t) - base_lift_y
							nearest_hw = hw0
							found_near = true
					else:
						var ddx: float = v.x - p0.x
						var ddz: float = v.z - p0.z
						var d2: float = ddx * ddx + ddz * ddz
						if d2 < soft_r * soft_r and d2 < nearest_d2:
							nearest_d2 = d2
							nearest_y = p0.y - base_lift_y
							nearest_hw = hw0
							found_near = true
		if not found_near:
			continue
		# Only clamp vertices actually poking noticeably ABOVE the true TrackRibbon height (+0.08 m tolerance)!
		var road_y_near: float = nearest_y
		if v.y <= road_y_near + 0.08:
			continue
		var hard_r: float = maxf(2.0, nearest_hw - 0.25)
		var soft_r2: float = nearest_hw + 1.4
		var target_y: float = road_y_near - 0.02
		var new_y: float = target_y if nearest_d2 <= hard_r * hard_r else lerpf(target_y, v.y, smoothstep(hard_r, soft_r2, sqrt(nearest_d2)))
		if new_y < v.y - 0.005:
			verts[vi] = Vector3(v.x, new_y, v.z)
			modified = true
	if modified:
		arrs[Mesh.ARRAY_VERTEX] = verts
		var clamped := ArrayMesh.new()
		clamped.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrs)
		mi.mesh = clamped
		_terrain_chunk_cache.erase(current_map_id)

func _carve_base_terrain_for_extended_road(mi: MeshInstance3D, ext_start_wp_idx: int, base_lift_y: float) -> void:
	if mi == null or mi.mesh == null or mi.mesh.get_surface_count() < 1:
		return
	var ab: AABB = mi.mesh.get_aabb()
	var min_x: float = ab.position.x - 45.0
	var max_x: float = ab.position.x + ab.size.x + 45.0
	var min_z: float = ab.position.z - 45.0
	var max_z: float = ab.position.z + ab.size.z + 45.0

	var wps: Array = current_track_data.get("waypoints", []) as Array
	var carve_pts: Array[Vector4] = [] # (x, local_y, z, hw)
	var start_i: int = maxi(0, ext_start_wp_idx - 2)
	for wi in range(start_i, _wp_positions_godot.size()):
		var gp: Vector3 = _wp_positions_godot[wi]
		if gp.x >= min_x and gp.x <= max_x and gp.z >= min_z and gp.z <= max_z:
			var hw: float = float((wps[wi] as Dictionary).get("width_m", 10.5)) * 0.5
			carve_pts.append(Vector4(gp.x, gp.y - base_lift_y, gp.z, hw))
	if carve_pts.is_empty():
		return

	var arrs: Array = mi.mesh.surface_get_arrays(0)
	if arrs.size() <= Mesh.ARRAY_VERTEX:
		return
	var verts: PackedVector3Array = (arrs[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
	var modified: bool = false
	for vi in range(verts.size()):
		var v: Vector3 = verts[vi]
		var best_y: float = v.y
		for cp in carve_pts:
			var ddx: float = v.x - cp.x
			var ddz: float = v.z - cp.z
			var hard_r: float = cp.w + 13.0
			var soft_r: float = cp.w + 72.0
			var d2: float = ddx * ddx + ddz * ddz
			if d2 >= soft_r * soft_r:
				continue
			var target_y: float = cp.y - 0.55
			if d2 <= hard_r * hard_r:
				if target_y < best_y:
					best_y = target_y
			else:
				var t_b: float = smoothstep(hard_r, soft_r, sqrt(d2))
				var blend_y: float = lerpf(target_y, v.y, t_b)
				if blend_y < best_y:
					best_y = blend_y
		if best_y < v.y - 0.001:
			verts[vi] = Vector3(v.x, best_y, v.z)
			modified = true

	if modified:
		arrs[Mesh.ARRAY_VERTEX] = verts
		var carved := ArrayMesh.new()
		carved.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrs)
		mi.mesh = carved
		_terrain_chunk_cache.erase(current_map_id)

func _audit_road_intrusions() -> int:
	if current_root == null:
		return 0
	var is_dummy_render: bool = DisplayServer.get_name() == "headless"
	var intr: int = 0
	for holder_nm in ["Trees_ChunkedMM", "Rocks_ChunkedMM", "TrackEdgeUnderstory"]:
		var h := current_root.get_node_or_null(holder_nm)
		if h == null:
			continue
		for ch in h.get_children():
			if ch is MultiMeshInstance3D and not bool(ch.get_meta("is_impostor", false)):
				var mmi := ch as MultiMeshInstance3D
				var mm := mmi.multimesh
				if mm == null:
					continue
				var wpts: PackedVector3Array = mmi.get_meta("inst_world_pts", PackedVector3Array()) as PackedVector3Array
				if wpts.size() == mm.instance_count:
					for i in range(wpts.size()):
						var wp: Vector3 = wpts[i]
						if wp.y < -5000.0:
							continue
						if not _is_clear_of_road(wp.x, wp.z, 0.25):
							intr += 1
					continue
				if is_dummy_render:
					continue
				var local_inv: Transform3D = (mmi.get_meta("local_xf", Transform3D.IDENTITY) as Transform3D).affine_inverse()
				for i in range(mm.instance_count):
					var xf: Transform3D = mm.get_instance_transform(i)
					if xf.origin.y < -5000.0:
						continue
					var base_xf: Transform3D = xf * local_inv
					var wp: Vector3 = mmi.position + base_xf.origin
					if not _is_clear_of_road(wp.x, wp.z, 0.25):
						intr += 1
	var ext_h := current_root.get_node_or_null("Extended22kmCanyon")
	if ext_h != null:
		for c_node in ext_h.get_children():
			var et_mmi := c_node.get_node_or_null("ExtTreesMM") as MultiMeshInstance3D
			if et_mmi == null or et_mmi.multimesh == null:
				continue
			var emm: MultiMesh = et_mmi.multimesh
			var ewpts: PackedVector3Array = et_mmi.get_meta("inst_world_pts", PackedVector3Array()) as PackedVector3Array
			if ewpts.size() == emm.instance_count:
				for i in range(ewpts.size()):
					var wp_e: Vector3 = ewpts[i]
					if wp_e.y < -5000.0:
						continue
					if not _is_clear_of_road(wp_e.x, wp_e.z, 0.25):
						intr += 1
				continue
			if is_dummy_render:
				continue
			for i in range(emm.instance_count):
				var xf_e: Transform3D = emm.get_instance_transform(i)
				if xf_e.origin.y < -5000.0:
					continue
				var wp_e: Vector3 = c_node.position + xf_e.origin
				if not _is_clear_of_road(wp_e.x, wp_e.z, 0.25):
					intr += 1
	return intr

func _clear_vegetation_around_obstacles(obs_positions: Array, clear_r: float = 22.0) -> void:
	if current_root == null or obs_positions.is_empty():
		return
	var r2: float = clear_r * clear_r
	var zero_xf := Transform3D(Basis.IDENTITY.scaled(Vector3(0.0001, 0.0001, 0.0001)), Vector3(0.0, -9999.0, 0.0))
	for holder_nm in ["Trees_ChunkedMM", "Shrubs_ChunkedMM", "Rocks_ChunkedMM", "Walls_ChunkedMM", "TrackEdgeUnderstory"]:
		var h := current_root.get_node_or_null(holder_nm)
		if h == null:
			continue
		for ch in h.get_children():
			if not (ch is MultiMeshInstance3D):
				continue
			var mmi := ch as MultiMeshInstance3D
			var mm: MultiMesh = mmi.multimesh
			if mm == null:
				continue
			if bool(mmi.get_meta("is_impostor", false)):
				continue
			var imp_pair: MultiMeshInstance3D = (mmi.get_meta("impostor_node") as MultiMeshInstance3D) if mmi.has_meta("impostor_node") else null
			var imp_mm: MultiMesh = imp_pair.multimesh if imp_pair != null else null
			var wpts: PackedVector3Array = mmi.get_meta("inst_world_pts", PackedVector3Array()) as PackedVector3Array
			var has_wpts: bool = wpts.size() == mm.instance_count
			var local_inv: Transform3D = (mmi.get_meta("local_xf", Transform3D.IDENTITY) as Transform3D).affine_inverse()
			for i in range(mm.instance_count):
				var wp: Vector3
				if has_wpts:
					wp = wpts[i]
					if wp.y < -5000.0:
						continue
				else:
					var xf: Transform3D = mm.get_instance_transform(i)
					if xf.origin.y < -5000.0:
						continue
					var base_xf: Transform3D = xf * local_inv
					wp = mmi.position + base_xf.origin
				for op_v in obs_positions:
					if op_v is Vector3:
						var op: Vector3 = op_v as Vector3
						var ddx: float = wp.x - op.x
						var ddz: float = wp.z - op.z
						if ddx * ddx + ddz * ddz < r2:
							mm.set_instance_transform(i, zero_xf)
							if imp_mm != null and i < imp_mm.instance_count:
								imp_mm.set_instance_transform(i, zero_xf)
							if has_wpts:
								wpts[i] = Vector3(0.0, -9999.0, 0.0)
							break
			if has_wpts:
				mmi.set_meta("inst_world_pts", wpts)
	var ext_h := current_root.get_node_or_null("Extended22kmCanyon")
	if ext_h != null:
		for c_node in ext_h.get_children():
			var et_mmi := c_node.get_node_or_null("ExtTreesMM") as MultiMeshInstance3D
			var imp_mmi := c_node.get_node_or_null("ExtTreesImpostorMM") as MultiMeshInstance3D
			var imp_mm: MultiMesh = imp_mmi.multimesh if imp_mmi != null else null
			if et_mmi != null and et_mmi.multimesh != null:
				var emm: MultiMesh = et_mmi.multimesh
				var ewpts: PackedVector3Array = et_mmi.get_meta("inst_world_pts", PackedVector3Array()) as PackedVector3Array
				var has_ewpts: bool = ewpts.size() == emm.instance_count
				for i in range(emm.instance_count):
					var wp_e: Vector3
					if has_ewpts:
						wp_e = ewpts[i]
						if wp_e.y < -5000.0:
							continue
					else:
						var xf_e: Transform3D = emm.get_instance_transform(i)
						if xf_e.origin.y < -5000.0:
							continue
						wp_e = c_node.position + xf_e.origin
					for op_v in obs_positions:
						if op_v is Vector3:
							var op: Vector3 = op_v as Vector3
							var ddx: float = wp_e.x - op.x
							var ddz: float = wp_e.z - op.z
							if ddx * ddx + ddz * ddz < r2:
								emm.set_instance_transform(i, zero_xf)
								if imp_mm != null and i < imp_mm.instance_count:
									imp_mm.set_instance_transform(i, zero_xf)
								if has_ewpts:
									ewpts[i] = Vector3(0.0, -9999.0, 0.0)
								break
				if has_ewpts:
					et_mmi.set_meta("inst_world_pts", ewpts)
			var etc_node := c_node.get_node_or_null("ExtTreeCols")
			if etc_node != null:
				for cnode in etc_node.get_children():
					if not (cnode is CollisionShape3D):
						continue
					var cs_e := cnode as CollisionShape3D
					var cs_w: Vector3 = (c_node as Node3D).position + cs_e.position
					for op_v in obs_positions:
						if op_v is Vector3:
							var op: Vector3 = op_v as Vector3
							var ddx: float = cs_w.x - op.x
							var ddz: float = cs_w.z - op.z
							if ddx * ddx + ddz * ddz < r2:
								cs_e.disabled = true
								break
	# Also disable any RockCollider within clear_r of an obstacle so rocks never snag mega ramps!
	var rc_h := current_root.get_node_or_null("RockColliders")
	if rc_h != null:
		for ch in rc_h.get_children():
			if not (ch is StaticBody3D):
				continue
			var sb_r := ch as StaticBody3D
			for op_v in obs_positions:
				if op_v is Vector3:
					var op: Vector3 = op_v as Vector3
					var ddx: float = sb_r.position.x - op.x
					var ddz: float = sb_r.position.z - op.z
					if ddx * ddx + ddz * ddz < r2:
						sb_r.collision_layer = 0
						break
	var wc_h := current_root.get_node_or_null("WallColliders")
	if wc_h != null:
		for ch in wc_h.get_children():
			if not (ch is StaticBody3D):
				continue
			var sb_w := ch as StaticBody3D
			for op_v in obs_positions:
				if op_v is Vector3:
					var op: Vector3 = op_v as Vector3
					var ddx_w: float = sb_w.position.x - op.x
					var ddz_w: float = sb_w.position.z - op.z
					if ddx_w * ddx_w + ddz_w * ddz_w < r2:
						sb_w.collision_layer = 0
						break
	var tc_h := current_root.get_node_or_null("TreeColliders")
	if tc_h != null:
		for ch in tc_h.get_children():
			if not (ch is StaticBody3D):
				continue
			for cnode in ch.get_children():
				if not (cnode is CollisionShape3D):
					continue
				var cs := cnode as CollisionShape3D
				for op_v in obs_positions:
					if op_v is Vector3:
						var op: Vector3 = op_v as Vector3
						var ddx: float = cs.position.x - op.x
						var ddz: float = cs.position.z - op.z
						if ddx * ddx + ddz * ddz < r2:
							cs.disabled = true
							break

func apply_vegetation_density(density_01: float) -> void:
	_veg_density = clampf(density_01, 0.25, 1.0)
	if current_root == null:
		return
	for holder_nm in ["Trees_ChunkedMM", "Shrubs_ChunkedMM", "Rocks_ChunkedMM", "TrackEdgeUnderstory"]:
		var h: Node = current_root.get_node_or_null(holder_nm)
		if h == null:
			continue
		for ch in h.get_children():
			if ch is MultiMeshInstance3D:
				var mmi := ch as MultiMeshInstance3D
				var mm := mmi.multimesh
				if mm != null and mm.instance_count > 0:
					mm.visible_instance_count = -1 if _veg_density >= 0.99 else maxi(1, int(round(float(mm.instance_count) * _veg_density)))
	var ext_h_v: Node = current_root.get_node_or_null("Extended22kmCanyon")
	if ext_h_v != null:
		for c_node in ext_h_v.get_children():
			for ch in c_node.get_children():
				if ch is MultiMeshInstance3D:
					var nm_c: String = String(ch.name)
					if nm_c == "ExtTreesMM" or nm_c == "ExtTreesImpostorMM" or nm_c.begins_with("ExtShrubsMM_") or nm_c.begins_with("ExtClutterMM_") or nm_c == "VergeGrassMM":
						var mm_e: MultiMesh = (ch as MultiMeshInstance3D).multimesh
						if mm_e != null and mm_e.instance_count > 0:
							mm_e.visible_instance_count = -1 if _veg_density >= 0.99 else maxi(1, int(round(float(mm_e.instance_count) * _veg_density)))

func apply_lod_scale(scale_val: float) -> void:
	_lod_scale = clampf(scale_val, 0.75, 2.5)
	if current_root == null:
		return
	for holder_nm in ["Trees_ChunkedMM", "Shrubs_ChunkedMM", "Rocks_ChunkedMM", "Walls_ChunkedMM", "TrackEdgeUnderstory", "TrackGuardrails", "BarriersBatchedMM", "RaceAudience", "Architecture", "Chairlifts", "HDPropLibrary"]:
		var h: Node = current_root.get_node_or_null(holder_nm)
		if h == null:
			continue
		for ch in h.get_children():
			if ch is GeometryInstance3D:
				var gi := ch as GeometryInstance3D
				if gi.has_meta("base_chunk_r"):
					var cr: float = float(gi.get_meta("base_chunk_r", 0.0))
					var vd: float = float(gi.get_meta("base_vis_dist", 0.0))
					var vb: float = float(gi.get_meta("base_vis_begin_dist", 0.0))
					if vd > 0.0:
						gi.visibility_range_end = cr + vd * _lod_scale
					if vb > 0.0:
						gi.visibility_range_begin = cr + vb * _lod_scale
				else:
					if not gi.has_meta("base_vis_end"):
						gi.set_meta("base_vis_end", gi.visibility_range_end)
						gi.set_meta("base_vis_begin", gi.visibility_range_begin)
					var b_end: float = float(gi.get_meta("base_vis_end", gi.visibility_range_end))
					var b_beg: float = float(gi.get_meta("base_vis_begin", gi.visibility_range_begin))
					if b_end > 0.0:
						gi.visibility_range_end = b_end * _lod_scale
					if b_beg > 0.0:
						gi.visibility_range_begin = b_beg * _lod_scale
	var ext_h_l: Node = current_root.get_node_or_null("Extended22kmCanyon")
	if ext_h_l != null:
		for c_node in ext_h_l.get_children():
			for ch in c_node.get_children():
				if ch is GeometryInstance3D:
					var gi_e := ch as GeometryInstance3D
					if not gi_e.has_meta("base_vis_end"):
						gi_e.set_meta("base_vis_end", gi_e.visibility_range_end)
						gi_e.set_meta("base_vis_begin", gi_e.visibility_range_begin)
					var b_end_e: float = float(gi_e.get_meta("base_vis_end", gi_e.visibility_range_end))
					var b_beg_e: float = float(gi_e.get_meta("base_vis_begin", gi_e.visibility_range_begin))
					if b_end_e > 0.0:
						gi_e.visibility_range_end = b_end_e * _lod_scale
					if b_beg_e > 0.0:
						gi_e.visibility_range_begin = b_beg_e * _lod_scale

func apply_shadow_tier(shadow_q: int) -> void:
	if current_root == null:
		return
	var h: Node = current_root.get_node_or_null("Trees_ChunkedMM")
	if h == null:
		return
	var enable_sh: bool = shadow_q >= 1
	for ch in h.get_children():
		if ch is MultiMeshInstance3D and not bool(ch.get_meta("is_impostor", false)):
			var mmi := ch as MultiMeshInstance3D
			if int(mmi.get_meta("submesh_idx", -1)) == 0:
				var cr_sh: float = float(mmi.get_meta("base_chunk_r", 0.0))
				var near_road_sh: bool = cr_sh < 110.0 and _is_within_wp_distance_xz(mmi.position, cr_sh + 48.0)
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if (enable_sh and near_road_sh) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func resnap_audience_to_ground() -> int:
	if current_root == null or not is_inside_tree():
		return 0
	return int(AUD_SCRIPT.resnap_to_ground(current_root, get_world_3d()))

func _set_mm_xf(mmi: MultiMeshInstance3D, idx: int, xf: Transform3D) -> void:
	var mm: MultiMesh = mmi.multimesh
	if mm == null or idx < 0 or idx >= mm.instance_count:
		return
	mm.set_instance_transform(idx, xf)
	var cpu: Array
	if mmi.has_meta("_cpu_xfs"):
		cpu = mmi.get_meta("_cpu_xfs") as Array
	else:
		cpu = []
	if cpu.size() != mm.instance_count:
		cpu.resize(mm.instance_count)
	cpu[idx] = xf
	mmi.set_meta("_cpu_xfs", cpu)

func _get_mm_xf(mmi: MultiMeshInstance3D, idx: int) -> Transform3D:
	if mmi.has_meta("_cpu_xfs"):
		var cpu: Array = mmi.get_meta("_cpu_xfs") as Array
		if idx >= 0 and idx < cpu.size() and cpu[idx] != null:
			return cpu[idx] as Transform3D
	return mmi.multimesh.get_instance_transform(idx)

func resnap_rocks_to_ground() -> int:
	if current_root == null or not is_inside_tree():
		return 0
	var world_3d: World3D = get_world_3d()
	if world_3d == null:
		return 0
	var space: PhysicsDirectSpaceState3D = world_3d.direct_space_state
	var q_terr := PhysicsRayQueryParameters3D.new()
	q_terr.collision_mask = LAYER_TERRAIN
	q_terr.collide_with_areas = false
	q_terr.collide_with_bodies = true
	var q_any := PhysicsRayQueryParameters3D.new()
	q_any.collision_mask = LAYER_ROAD | LAYER_TERRAIN
	q_any.collide_with_areas = false
	q_any.collide_with_bodies = true

	# 1. Ground-snap ALL rock MultiMesh instances AND sync matching RockColliders
	var rocks_snapped: int = 0
	_spawned_rock_positions.clear()
	var rocks_holder: Node = current_root.get_node_or_null("Rocks_ChunkedMM")
	if rocks_holder != null:
		for ch in rocks_holder.get_children():
			if not (ch is MultiMeshInstance3D):
				continue
			var mmi := ch as MultiMeshInstance3D
			var mm: MultiMesh = mmi.multimesh
			if mm == null:
				continue
			var local_xf: Transform3D = mmi.get_meta("local_xf", Transform3D.IDENTITY) as Transform3D
			var local_inv: Transform3D = local_xf.affine_inverse()
			for idx in range(mm.instance_count):
				var inst_xf: Transform3D = _get_mm_xf(mmi, idx)
				if inst_xf.origin.y < -5000.0:
					continue
				var base_xf: Transform3D = inst_xf * local_inv
				var sc_y: float = maxf(0.4, base_xf.basis.get_scale().y)
				var world_pt: Vector3 = mmi.position + base_xf.origin
				q_terr.from = Vector3(world_pt.x, world_pt.y + 40.0, world_pt.z)
				q_terr.to = Vector3(world_pt.x, world_pt.y - 50.0, world_pt.z)
				var hit: Dictionary = space.intersect_ray(q_terr)
				if not hit.is_empty():
					base_xf.origin.y = (hit["position"] as Vector3).y - 0.45 * sc_y - mmi.position.y
					rocks_snapped += 1
				else:
					base_xf.origin.y -= 0.35 * sc_y
				_set_mm_xf(mmi, idx, base_xf * local_xf)
				_spawned_rock_positions.append(mmi.position + base_xf.origin)

	var col_holder: Node = current_root.get_node_or_null("RockColliders")
	if col_holder != null:
		for ch in col_holder.get_children():
			if not (ch is StaticBody3D):
				continue
			var sb := ch as StaticBody3D
			var sc_rk: float = float(sb.get_meta("rock_scale", 1.0))
			q_terr.from = Vector3(sb.position.x, sb.position.y + 40.0, sb.position.z)
			q_terr.to = Vector3(sb.position.x, sb.position.y - 50.0, sb.position.z)
			var chit: Dictionary = space.intersect_ray(q_terr)
			if not chit.is_empty():
				sb.position.y = (chit["position"] as Vector3).y - 0.45 * sc_rk
			else:
				sb.position.y -= 0.35 * sc_rk

	# 2. Ground-snap ALL tree MultiMesh instances (hide misses + deeper root sink; impostors copy LOD0 in 2nd pass!)
	var trees_snapped: int = 0
	var trees_holder: Node = current_root.get_node_or_null("Trees_ChunkedMM")
	if trees_holder != null:
		for ch in trees_holder.get_children():
			if not (ch is MultiMeshInstance3D):
				continue
			var mmi := ch as MultiMeshInstance3D
			var mm: MultiMesh = mmi.multimesh
			if mm == null or bool(mmi.get_meta("is_impostor", false)):
				continue
			var local_xf: Transform3D = mmi.get_meta("local_xf", Transform3D.IDENTITY) as Transform3D
			var local_inv: Transform3D = local_xf.affine_inverse()
			for idx in range(mm.instance_count):
				var inst_xf: Transform3D = _get_mm_xf(mmi, idx)
				if inst_xf.origin.y < -5000.0:
					continue
				var base_xf: Transform3D = inst_xf * local_inv
				var world_pt: Vector3 = mmi.position + base_xf.origin
				q_terr.from = Vector3(world_pt.x, world_pt.y + 120.0, world_pt.z)
				q_terr.to = Vector3(world_pt.x, world_pt.y - 180.0, world_pt.z)
				var hit_t: Dictionary = space.intersect_ray(q_terr)
				if not hit_t.is_empty():
					base_xf.origin.y = (hit_t["position"] as Vector3).y - 0.55 - mmi.position.y
					trees_snapped += 1
					_set_mm_xf(mmi, idx, base_xf * local_xf)
				else:
					_set_mm_xf(mmi, idx, Transform3D(Basis.IDENTITY, Vector3(0.0, -99999.0, 0.0)))
		for ch in trees_holder.get_children():
			if not (ch is MultiMeshInstance3D):
				continue
			var mmi := ch as MultiMeshInstance3D
			var mm: MultiMesh = mmi.multimesh
			if mm == null or not bool(mmi.get_meta("is_impostor", false)):
				continue
			var l0_node := mmi.get_meta("lod0_node", null) as MultiMeshInstance3D
			if l0_node != null and l0_node.multimesh != null:
				var l0_inv: Transform3D = (l0_node.get_meta("local_xf", Transform3D.IDENTITY) as Transform3D).affine_inverse()
				var cnt: int = mini(mm.instance_count, l0_node.multimesh.instance_count)
				for idx in range(cnt):
					var xf_l0: Transform3D = _get_mm_xf(l0_node, idx)
					if xf_l0.origin.y < -5000.0:
						_set_mm_xf(mmi, idx, Transform3D(Basis.IDENTITY, Vector3(0.0, -99999.0, 0.0)))
					else:
						_set_mm_xf(mmi, idx, xf_l0 * l0_inv)

	var tcol_holder: Node = current_root.get_node_or_null("TreeColliders")
	if tcol_holder != null:
		for ch in tcol_holder.get_children():
			if not (ch is StaticBody3D):
				continue
			var sb := ch as StaticBody3D
			for cnode in sb.get_children():
				if not (cnode is CollisionShape3D):
					continue
				var cs := cnode as CollisionShape3D
				var sc_t: float = float(cs.get_meta("tree_scale", 1.0))
				q_terr.from = Vector3(cs.position.x, cs.position.y + 120.0, cs.position.z)
				q_terr.to = Vector3(cs.position.x, cs.position.y - 180.0, cs.position.z)
				var thit: Dictionary = space.intersect_ray(q_terr)
				if not thit.is_empty():
					cs.position.y = (thit["position"] as Vector3).y - 0.55 + 2.8 * sc_t
				else:
					cs.disabled = true

	# 3. Ground-snap ALL shrubs so zero bushes float on steep hillsides!
	var shrubs_snapped: int = 0
	var shrubs_holder: Node = current_root.get_node_or_null("Shrubs_ChunkedMM")
	if shrubs_holder != null:
		for ch in shrubs_holder.get_children():
			if not (ch is MultiMeshInstance3D):
				continue
			var mmi := ch as MultiMeshInstance3D
			var mm: MultiMesh = mmi.multimesh
			if mm == null:
				continue
			var local_xf: Transform3D = mmi.get_meta("local_xf", Transform3D.IDENTITY) as Transform3D
			var local_inv: Transform3D = local_xf.affine_inverse()
			for idx in range(mm.instance_count):
				var inst_xf: Transform3D = _get_mm_xf(mmi, idx)
				if inst_xf.origin.y < -5000.0:
					continue
				var base_xf: Transform3D = inst_xf * local_inv
				var world_pt: Vector3 = mmi.position + base_xf.origin
				q_terr.from = Vector3(world_pt.x, world_pt.y + 120.0, world_pt.z)
				q_terr.to = Vector3(world_pt.x, world_pt.y - 180.0, world_pt.z)
				var hit_s: Dictionary = space.intersect_ray(q_terr)
				if not hit_s.is_empty():
					base_xf.origin.y = (hit_s["position"] as Vector3).y - 0.24 - mmi.position.y
					shrubs_snapped += 1
					_set_mm_xf(mmi, idx, base_xf * local_xf)
				else:
					_set_mm_xf(mmi, idx, Transform3D(Basis.IDENTITY, Vector3(0.0, -99999.0, 0.0)))

	# 4. Ground-snap & slope-align safety fences; nudge/hide segments overlapping boulders!
	var barriers_snapped: int = 0
	var barrier_holder: Node = current_root.get_node_or_null("Barriers")
	if barrier_holder != null:
		for ch in barrier_holder.get_children():
			if not (ch is Node3D):
				continue
			var b_inst := ch as Node3D
			var sc_b: float = maxf(0.5, b_inst.basis.get_scale().x)
			var bx_axis: Vector3 = b_inst.basis.x.normalized()
			var bz_axis: Vector3 = b_inst.basis.z.normalized()
			var pos_b: Vector3 = b_inst.position

			# Check overlap against snapped rocks -> nudge 1.8m toward nearest waypoint or hide if buried
			var rock_clash: bool = false
			for rp in _spawned_rock_positions:
				var dx_r: float = pos_b.x - rp.x
				var dz_r: float = pos_b.z - rp.z
				if (dx_r * dx_r + dz_r * dz_r) < 6.76 and absf(pos_b.y - rp.y) < 3.5: # 2.6 m radius
					rock_clash = true
					break
			if rock_clash:
				var wi_b: int = find_nearest_waypoint_idx(pos_b)
				var wp_b: Vector3 = get_waypoint_pose(wi_b)["pos"] as Vector3
				var to_wp: Vector3 = Vector3(wp_b.x - pos_b.x, 0.0, wp_b.z - pos_b.z)
				if to_wp.length() > 0.5:
					pos_b += to_wp.normalized() * 1.8
				var still_clash: bool = false
				for rp in _spawned_rock_positions:
					var dx_r2: float = pos_b.x - rp.x
					var dz_r2: float = pos_b.z - rp.z
					if (dx_r2 * dx_r2 + dz_r2 * dz_r2) < 5.76 and absf(pos_b.y - rp.y) < 3.5:
						still_clash = true
						break
				if still_clash:
					b_inst.visible = false
					var col_n := b_inst.get_node_or_null("BarrierCol") as StaticBody3D
					if col_n != null:
						col_n.collision_layer = 0
					continue

			var left_pt: Vector3 = pos_b - bx_axis * (2.6 * sc_b)
			var right_pt: Vector3 = pos_b + bx_axis * (2.6 * sc_b)
			q_any.from = Vector3(left_pt.x, pos_b.y + 18.0, left_pt.z)
			q_any.to = Vector3(left_pt.x, pos_b.y - 24.0, left_pt.z)
			var hl: Dictionary = space.intersect_ray(q_any)
			q_any.from = Vector3(pos_b.x, pos_b.y + 18.0, pos_b.z)
			q_any.to = Vector3(pos_b.x, pos_b.y - 24.0, pos_b.z)
			var hm: Dictionary = space.intersect_ray(q_any)
			q_any.from = Vector3(right_pt.x, pos_b.y + 18.0, right_pt.z)
			q_any.to = Vector3(right_pt.x, pos_b.y - 24.0, right_pt.z)
			var hr: Dictionary = space.intersect_ray(q_any)

			if not hm.is_empty():
				var mid_y: float = (hm["position"] as Vector3).y
				var ly: float = (hl["position"] as Vector3).y if not hl.is_empty() else mid_y
				var ry: float = (hr["position"] as Vector3).y if not hr.is_empty() else mid_y
				pos_b.y = minf(mid_y, (ly + ry) * 0.5) - 0.18
				var slope_vec := Vector3(right_pt.x - left_pt.x, clampf(ry - ly, -3.2 * sc_b, 3.2 * sc_b), right_pt.z - left_pt.z)
				if slope_vec.length() > 0.2:
					var new_x: Vector3 = slope_vec.normalized()
					var new_z: Vector3 = new_x.cross(Vector3.UP).normalized()
					if new_z.dot(bz_axis) < 0.0:
						new_z = -new_z
						new_x = -new_x
					var new_y: Vector3 = new_z.cross(new_x).normalized()
					b_inst.basis = Basis(new_x, new_y, new_z).scaled(Vector3(sc_b, sc_b, sc_b))
				barriers_snapped += 1
			b_inst.position = pos_b
		# Batch all visible barrier sub-meshes into MultiMeshInstance3Ds (collapses ~70 draw calls -> 2!)
		_batch_barriers_to_multimesh(barrier_holder)

	# 4b. Snap ALL Bridges (incl. RegionalBridge gorge span) & build continuous terrain-grounded Avalanche Galleries BEFORE ramps/checkpoints/vegetation!
	var bridges_snapped: int = _snap_bridges_to_road(space)
	var galleries_built: int = _build_continuous_galleries(space, q_terr)

	# 5. Build BIG slope-conforming 3D Downhill Obstacles directly onto Jolt Road/Terrain!
	var obs_stats: Dictionary = TOB_SCRIPT.build_map_obstacles(
		current_root,
		world_3d,
		current_track_data,
		_current_catalog_entry,
		current_map_id,
		_current_profile
	)
	last_load_stats["obstacles"] = int(obs_stats.get("count", 0))
	last_load_stats["obstacles_grounded"] = int(obs_stats.get("grounded", 0))
	last_load_stats["ramps"] = int(obs_stats.get("count", 0))
	last_load_stats["first_kicker_wp"] = int(obs_stats.get("first_kicker_wp", -1))
	last_load_stats["first_kicker_pos"] = obs_stats.get("first_kicker_pos", Vector3.ZERO)

	# 5a-pre. Build checkpoint gates snapped cleanly away from ALL bridges, galleries, ramps, rivers & potholes!
	var cp_gates_built: int = _build_checkpoint_gates(space, q_terr, q_any)

	var obs_positions: Array = obs_stats.get("obstacle_positions", []) as Array
	var clear_pts: Array = obs_positions.duplicate()
	for ex_v in (current_track_data.get("_infra_excl_xzr", []) as Array):
		if ex_v is Vector3:
			var ex: Vector3 = ex_v as Vector3
			clear_pts.append(Vector3(ex.x, 0.0, ex.y))
	for cp_v in (current_track_data.get("_checkpoint_gates", []) as Array):
		if cp_v is Dictionary:
			var cpos: Vector3 = (cp_v as Dictionary).get("pos", Vector3.ZERO) as Vector3
			clear_pts.append(Vector3(cpos.x, 0.0, cpos.z))
	# 5a. Clear any trees, shrubs, walls, or understory within 26 m of EVERY mega ramp / bridge / gallery / ford / checkpoint!
	_clear_vegetation_around_obstacles(clear_pts, 26.0)

	# 5b. Build alternating SOFT (orange B-net / tape) & HARD (timber / steel + chevrons) track-edge guardrails
	#     with strict 23m clearance around EVERY mega ramp, tabletop, bridge & cliff drop!
	var gr_stats: Dictionary = TGB_SCRIPT.build_map_guardrails(
		current_root,
		world_3d,
		current_track_data,
		current_map_id,
		_current_profile,
		obs_positions
	)
	last_load_stats["guardrails_soft"] = int(gr_stats.get("soft_segments", 0))
	last_load_stats["guardrails_hard"] = int(gr_stats.get("hard_segments", 0))
	last_load_stats["guardrails_total"] = int(gr_stats.get("total_segments", 0))
	last_load_stats["road_intrusions"] = _audit_road_intrusions()

	last_load_stats["rocks_resnapped"] = rocks_snapped
	last_load_stats["trees_resnapped"] = trees_snapped
	last_load_stats["shrubs_resnapped"] = shrubs_snapped
	last_load_stats["barriers_resnapped"] = barriers_snapped

	# 6. Ground-snap extra track-edge understory & towering corridor MultiMeshes (impostors copy LOD0 in 2nd pass!)
	var edge_holder: Node = current_root.get_node_or_null("TrackEdgeUnderstory")
	if edge_holder != null:
		for ch in edge_holder.get_children():
			if not (ch is MultiMeshInstance3D):
				continue
			var mmi := ch as MultiMeshInstance3D
			var mm: MultiMesh = mmi.multimesh
			if mm == null or bool(mmi.get_meta("is_impostor", false)):
				continue
			var local_xf: Transform3D = mmi.get_meta("local_xf", Transform3D.IDENTITY) as Transform3D
			var local_inv: Transform3D = local_xf.affine_inverse()
			var y_off: float = float(mmi.get_meta("y_sink", -0.25))
			if mmi.name.to_lower().contains("tree") or mmi.name.to_lower().contains("pine") or mmi.name.to_lower().contains("conifer") or mmi.name.to_lower().contains("beech") or mmi.name.to_lower().contains("larch") or mmi.name.to_lower().contains("spruce") or mmi.name.to_lower().contains("cedar") or mmi.name.to_lower().contains("oak") or mmi.name.to_lower().contains("birch") or mmi.name.to_lower().contains("bamboo"):
				y_off = minf(y_off, -0.55)
			for idx in range(mm.instance_count):
				var inst_xf: Transform3D = _get_mm_xf(mmi, idx)
				if inst_xf.origin.y < -5000.0:
					continue
				var base_xf: Transform3D = inst_xf * local_inv
				var world_pt: Vector3 = mmi.position + base_xf.origin
				q_terr.from = Vector3(world_pt.x, world_pt.y + 120.0, world_pt.z)
				q_terr.to = Vector3(world_pt.x, world_pt.y - 180.0, world_pt.z)
				var eh: Dictionary = space.intersect_ray(q_terr)
				if not eh.is_empty():
					base_xf.origin.y = (eh["position"] as Vector3).y + y_off - mmi.position.y
					_set_mm_xf(mmi, idx, base_xf * local_xf)
				else:
					_set_mm_xf(mmi, idx, Transform3D(Basis.IDENTITY, Vector3(0.0, -99999.0, 0.0)))
		for ch in edge_holder.get_children():
			if not (ch is MultiMeshInstance3D):
				continue
			var mmi := ch as MultiMeshInstance3D
			var mm: MultiMesh = mmi.multimesh
			if mm == null or not bool(mmi.get_meta("is_impostor", false)):
				continue
			var l0_node := mmi.get_meta("lod0_node", null) as MultiMeshInstance3D
			if l0_node != null and l0_node.multimesh != null:
				var l0_inv: Transform3D = (l0_node.get_meta("local_xf", Transform3D.IDENTITY) as Transform3D).affine_inverse()
				var cnt: int = mini(mm.instance_count, l0_node.multimesh.instance_count)
				for idx in range(cnt):
					var xf_l0: Transform3D = _get_mm_xf(l0_node, idx)
					if xf_l0.origin.y < -5000.0:
						_set_mm_xf(mmi, idx, Transform3D(Basis.IDENTITY, Vector3(0.0, -99999.0, 0.0)))
					else:
						_set_mm_xf(mmi, idx, xf_l0 * l0_inv)

	# 7. Ground-snap ALL Houses, Outposts, Chairlift Pylons, Walls, Start/Finish Gates & Backdrop Trees!
	var props_grounded: int = _ground_all_structures_and_props(space, q_terr, q_any)
	var potholes_conformed: int = _conform_road_potholes(space)
	var san_stats: Dictionary = _sanitize_all_world_objects(space, q_terr)
	var synced_tree_cols: int = _rebuild_synced_tree_colliders()
	var edge_cols_built: int = _build_track_edge_colliders(space, q_terr)
	var prop_stats: Dictionary = PLB_SCRIPT.populate_map(
		current_root,
		world_3d,
		current_track_data,
		current_map_id,
		_current_profile,
		_finish_arena_info,
		obs_positions,
		Callable(self, "_is_clear_of_road")
	)
	last_load_stats["props_grounded"] = props_grounded
	last_load_stats["bridges_snapped"] = bridges_snapped
	last_load_stats["potholes_conformed"] = potholes_conformed
	last_load_stats["checkpoint_gates"] = cp_gates_built
	last_load_stats["checkpoints_count"] = get_checkpoint_fracs(current_map_id).size()
	last_load_stats["edge_colliders"] = edge_cols_built
	last_load_stats["sanitized_pruned_road"] = int(san_stats.get("pruned_road", 0))
	last_load_stats["sanitized_snapped_float"] = int(san_stats.get("snapped_float", 0))
	last_load_stats["tree_colliders"] = synced_tree_cols
	last_load_stats["hd_props_total"] = int(prop_stats.get("total", 0))
	last_load_stats["hd_prop_colliders"] = int(prop_stats.get("colliders", 0))
	last_load_stats["hd_prop_categories"] = int(prop_stats.get("categories", 0))

	return rocks_snapped

func set_puddle_sky_reflect(col: Color) -> void:
	if road_material != null:
		road_material.set_shader_parameter("puddle_sky_reflect", col)
	if current_root == null:
		return
	var infra_h: Node = current_root.find_child("ExtendedInfrastructure", true, false)
	if infra_h == null:
		return
	var stack: Array[Node] = [infra_h]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if (bool(mi.get_meta("is_road_pothole", false)) or bool(mi.get_meta("is_flowing_river", false))) and mi.material_override is ShaderMaterial:
				(mi.material_override as ShaderMaterial).set_shader_parameter("sky_reflect_color", col)
		for ch in n.get_children():
			stack.append(ch)

func _build_terrain_material(entry: Dictionary) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load(TERRAIN_SHADER_PATH) as Shader
	var maps: Dictionary = entry.get("textures", {}) as Dictionary
	mat.set_shader_parameter("splatmap_1", _load_tex(String(maps.get("splatmap_1", ""))))
	mat.set_shader_parameter("splatmap_2", _load_tex(String(maps.get("splatmap_2", ""))))
	mat.set_shader_parameter("macro_albedo", _load_tex(String(maps.get("macro_albedo", ""))))
	mat.set_shader_parameter("tex_track_albedo", _load_tex("res://assets/open_assets/polyhaven/bicolour_gravel/textures/bicolour_gravel_diff_2k.jpg") if ResourceLoader.exists("res://assets/open_assets/polyhaven/bicolour_gravel/textures/bicolour_gravel_diff_2k.jpg") else _load_tex(String(maps.get("track_albedo", ""))))
	mat.set_shader_parameter("tex_rock_albedo", _load_tex(String(maps.get("rock_albedo", ""))))
	mat.set_shader_parameter("tex_forest_albedo", _load_tex("res://assets/open_assets/polyhaven/forrest_ground_03/textures/forrest_ground_03_diff_2k.jpg") if ResourceLoader.exists("res://assets/open_assets/polyhaven/forrest_ground_03/textures/forrest_ground_03_diff_2k.jpg") else (_load_tex("res://assets/open_assets/polyhaven/forrest_ground_01/textures/forrest_ground_01_diff_2k.jpg") if ResourceLoader.exists("res://assets/open_assets/polyhaven/forrest_ground_01/textures/forrest_ground_01_diff_2k.jpg") else _load_tex(String(maps.get("forest_albedo", "")))))
	mat.set_shader_parameter("tex_meadow_albedo", _load_tex("res://assets/open_assets/polyhaven/aerial_grass_rock/textures/aerial_grass_rock_diff_2k.jpg") if ResourceLoader.exists("res://assets/open_assets/polyhaven/aerial_grass_rock/textures/aerial_grass_rock_diff_2k.jpg") else _load_tex(String(maps.get("meadow_albedo", ""))))
	mat.set_shader_parameter("tex_snow_albedo", _load_tex("res://assets/open_assets/polyhaven/snow_02/textures/snow_02_diff_2k.jpg") if ResourceLoader.exists("res://assets/open_assets/polyhaven/snow_02/textures/snow_02_diff_2k.jpg") else _load_tex(String(maps.get("snow_albedo", ""))))
	mat.set_shader_parameter("tex_signature_albedo", _load_tex(String(maps.get("signature_albedo", ""))))
	mat.set_shader_parameter("tex_mud_albedo", _load_tex("res://assets/open_assets/polyhaven/brown_mud_leaves_01/textures/brown_mud_leaves_01_diff_2k.jpg") if ResourceLoader.exists("res://assets/open_assets/polyhaven/brown_mud_leaves_01/textures/brown_mud_leaves_01_diff_2k.jpg") else _load_tex(String(maps.get("mud_albedo", ""))))
	mat.set_shader_parameter("tex_rock_normal", _load_tex(String(maps.get("rock_normal", "")), "normal"))
	mat.set_shader_parameter("tex_meadow_normal", _load_tex("res://assets/open_assets/polyhaven/aerial_grass_rock/textures/aerial_grass_rock_nor_gl_2k.jpg", "normal") if ResourceLoader.exists("res://assets/open_assets/polyhaven/aerial_grass_rock/textures/aerial_grass_rock_nor_gl_2k.jpg") else _load_tex(String(maps.get("meadow_normal", "")), "normal"))
	mat.set_shader_parameter("tex_snow_normal", _load_tex("res://assets/open_assets/polyhaven/snow_02/textures/snow_02_nor_gl_2k.jpg", "normal") if ResourceLoader.exists("res://assets/open_assets/polyhaven/snow_02/textures/snow_02_nor_gl_2k.jpg") else _load_tex(String(maps.get("snow_normal", "")), "normal"))
	mat.set_shader_parameter("tex_mud_normal", _load_tex("res://assets/open_assets/polyhaven/brown_mud_leaves_01/textures/brown_mud_leaves_01_nor_gl_2k.jpg", "normal") if ResourceLoader.exists("res://assets/open_assets/polyhaven/brown_mud_leaves_01/textures/brown_mud_leaves_01_nor_gl_2k.jpg") else _load_tex(String(maps.get("mud_normal", "")), "normal"))
	mat.set_shader_parameter("tile_scale", float(entry.get("tile_scale", 38.0)))
	mat.set_shader_parameter("macro_blend", float(entry.get("macro_blend", 0.28)))
	return mat

func _build_road_material(entry: Dictionary, profile: Dictionary = {}) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load(ROAD_SHADER_PATH) as Shader
	var maps: Dictionary = entry.get("textures", {}) as Dictionary
	mat.set_shader_parameter("tex_track_albedo", _load_tex("res://assets/open_assets/polyhaven/asphalt_02/textures/asphalt_02_diff_2k.jpg") if (current_map_id == "MAP-ENG-06" and ResourceLoader.exists("res://assets/open_assets/polyhaven/asphalt_02/textures/asphalt_02_diff_2k.jpg")) else (_load_tex("res://assets/open_assets/polyhaven/bicolour_gravel/textures/bicolour_gravel_diff_2k.jpg") if ResourceLoader.exists("res://assets/open_assets/polyhaven/bicolour_gravel/textures/bicolour_gravel_diff_2k.jpg") else _load_tex(String(maps.get("track_albedo", "")))))
	mat.set_shader_parameter("tex_track_normal", _load_tex("res://assets/open_assets/polyhaven/asphalt_02/textures/asphalt_02_nor_gl_2k.jpg", "normal") if (current_map_id == "MAP-ENG-06" and ResourceLoader.exists("res://assets/open_assets/polyhaven/asphalt_02/textures/asphalt_02_nor_gl_2k.jpg")) else (_load_tex("res://assets/open_assets/polyhaven/bicolour_gravel/textures/bicolour_gravel_nor_gl_2k.jpg", "normal") if ResourceLoader.exists("res://assets/open_assets/polyhaven/bicolour_gravel/textures/bicolour_gravel_nor_gl_2k.jpg") else _load_tex(String(maps.get("track_normal", "")), "normal")))
	mat.set_shader_parameter("tex_mud_albedo", _load_tex("res://assets/open_assets/polyhaven/brown_mud_leaves_01/textures/brown_mud_leaves_01_diff_2k.jpg") if ResourceLoader.exists("res://assets/open_assets/polyhaven/brown_mud_leaves_01/textures/brown_mud_leaves_01_diff_2k.jpg") else _load_tex(String(maps.get("mud_albedo", ""))))
	mat.set_shader_parameter("tex_mud_normal", _load_tex("res://assets/open_assets/polyhaven/brown_mud_leaves_01/textures/brown_mud_leaves_01_nor_gl_2k.jpg", "normal") if ResourceLoader.exists("res://assets/open_assets/polyhaven/brown_mud_leaves_01/textures/brown_mud_leaves_01_nor_gl_2k.jpg") else _load_tex(String(maps.get("mud_normal", "")), "normal"))
	mat.set_shader_parameter("tex_mud_roughness", _load_tex(String(maps.get("mud_roughness", "")), "rough"))
	mat.set_shader_parameter("tex_snow_albedo", _load_tex("res://assets/open_assets/polyhaven/snow_02/textures/snow_02_diff_2k.jpg") if ResourceLoader.exists("res://assets/open_assets/polyhaven/snow_02/textures/snow_02_diff_2k.jpg") else _load_tex(String(maps.get("snow_albedo", ""))))
	mat.set_shader_parameter("tex_snow_normal", _load_tex("res://assets/open_assets/polyhaven/snow_02/textures/snow_02_nor_gl_2k.jpg", "normal") if ResourceLoader.exists("res://assets/open_assets/polyhaven/snow_02/textures/snow_02_nor_gl_2k.jpg") else _load_tex(String(maps.get("snow_normal", "")), "normal"))
	var tint_col: Color
	if profile.has("track_tint"):
		tint_col = profile["track_tint"] as Color
	else:
		var tint_arr: Array = entry.get("track_tint", [0.88, 0.76, 0.62]) as Array
		tint_col = Color(float(tint_arr[0]), float(tint_arr[1]), float(tint_arr[2]))
	mat.set_shader_parameter("track_tint", tint_col)
	return mat

func _build_water_material(entry: Dictionary, profile: Dictionary = {}) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load(WATER_SHADER_PATH) as Shader
	var water_col: Color
	if profile.has("water_color"):
		water_col = profile["water_color"] as Color
	else:
		var wc: Array = entry.get("water_color", [0.09, 0.30, 0.38]) as Array
		water_col = Color(float(wc[0]), float(wc[1]), float(wc[2]))
	mat.set_shader_parameter("water_shallow", water_col)
	mat.set_shader_parameter("water_deep", Color(water_col.r * 0.35, water_col.g * 0.42, water_col.b * 0.50))
	return mat

func _upgrade_meshes_recursive(
	node: Node,
	terrain_mat: ShaderMaterial,
	road_mat: ShaderMaterial,
	water_mat: ShaderMaterial,
	water_meshes: Array[MeshInstance3D],
	terrain_meshes: Array[MeshInstance3D],
	min_ribbon_y: float
) -> float:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var nm: String = mi.name.to_lower()
		if nm.contains("trackribbon"):
			var rib_off_y: float = 0.0 if bool(mi.get_meta("pre_lifted_ribbon", false)) else clampf(0.145 - 0.065 * _current_y_scale, 0.056, 0.062)
			mi.position.y += rib_off_y
			mi.material_override = road_mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_add_trimesh_collision(mi, LAYER_ROAD)
			if mi.mesh != null:
				var aabb: AABB = mi.mesh.get_aabb()
				var world_min_y: float = mi.position.y + aabb.position.y
				if world_min_y < min_ribbon_y:
					min_ribbon_y = world_min_y
		elif nm.contains("water"):
			mi.material_override = water_mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			water_meshes.append(mi)
		elif nm.contains("horizon"):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif nm.contains("terrain") and not nm.contains("horizon") and not nm.contains("chunk"):
			mi.material_override = terrain_mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			terrain_meshes.append(mi)
			return min_ribbon_y
	for ch in node.get_children():
		min_ribbon_y = _upgrade_meshes_recursive(ch, terrain_mat, road_mat, water_mat, water_meshes, terrain_meshes, min_ribbon_y)
	return min_ribbon_y

func _apply_map_height_and_width_profile(inst: Node3D, map_id: String) -> float:
	var y_scale: float = 1.0
	var max_mid_width_m: float = 0.0
	if map_id == "MAP-ARG-01":
		y_scale = 1.15      # Summit 838m -> ~961m (-943m drop, matching India!)
		max_mid_width_m = 6.2
	elif map_id == "MAP-BGD-02":
		y_scale = 1.36      # Summit 668m -> ~902m (-884m drop, matching Italy!)
		max_mid_width_m = 5.4
	if absf(y_scale - 1.0) < 0.001 and max_mid_width_m <= 0.0:
		return 1.0

	var y_pivot: float = 18.0
	var wps: Array = current_track_data.get("waypoints", []) as Array
	var n_wps: int = wps.size()
	var w_ratios: PackedFloat32Array = PackedFloat32Array()
	w_ratios.resize(n_wps)

	# 1. Scale waypoint elevations + slim mid-course widths (keeping start/finish aprons wide!)
	var new_len_m: float = 0.0
	var prev_p := Vector3.ZERO
	for wi in range(n_wps):
		var wp: Dictionary = wps[wi] as Dictionary
		var pos_a: Array = wp["pos"] as Array
		pos_a[2] = y_pivot + (float(pos_a[2]) - y_pivot) * y_scale
		wp["pos"] = pos_a
		var cur_p := Vector3(float(pos_a[0]), float(pos_a[2]), -float(pos_a[1]))
		if wi > 0:
			new_len_m += prev_p.distance_to(cur_p)
		prev_p = cur_p

		var orig_w: float = float(wp.get("width_m", 8.0))
		var wr: float = 1.0
		if max_mid_width_m > 0.0 and n_wps > 40:
			var t_start: float = clampf(float(wi - 10) / 14.0, 0.0, 1.0)
			var t_end: float = clampf(float((n_wps - 16) - wi) / 14.0, 0.0, 1.0)
			var apron_t: float = minf(t_start, t_end)
			var target_w: float = lerpf(orig_w, minf(orig_w, max_mid_width_m), apron_t)
			wr = clampf(target_w / maxf(orig_w, 0.5), 0.60, 1.0)
			wp["width_m"] = snappedf(orig_w * wr, 0.02)
		w_ratios[wi] = wr

	if new_len_m > 100.0:
		current_track_data["track_length_3d_m"] = snappedf(new_len_m, 0.1)

	# 2. Scale track_data auxiliary metadata & placements uniformly (skip null entries like BGD treeline/snowline!)
	for k in ["height_max_m", "treeline_m", "snowline_m", "snow_full_m"]:
		if current_track_data.has(k):
			var kv: Variant = current_track_data[k]
			if kv is float or kv is int:
				current_track_data[k] = y_pivot + (float(kv) - y_pivot) * y_scale
	if current_track_data.has("elevation_drop_m"):
		var edv: Variant = current_track_data["elevation_drop_m"]
		if edv is float or edv is int:
			current_track_data["elevation_drop_m"] = snappedf(float(edv) * y_scale, 0.1)
	for sp_k in ["rider_spawns_12", "checkpoints"]:
		if current_track_data.has(sp_k) and current_track_data[sp_k] is Array:
			for item_v in (current_track_data[sp_k] as Array):
				if item_v is Dictionary and (item_v as Dictionary).has("pos"):
					var pa: Array = (item_v as Dictionary)["pos"] as Array
					if pa.size() >= 3:
						pa[2] = y_pivot + (float(pa[2]) - y_pivot) * y_scale
	if current_track_data.has("elevation_profile_32") and current_track_data["elevation_profile_32"] is Array:
		for ep_v in (current_track_data["elevation_profile_32"] as Array):
			if ep_v is Array and (ep_v as Array).size() >= 2:
				(ep_v as Array)[1] = y_pivot + (float((ep_v as Array)[1]) - y_pivot) * y_scale
	var placements_v: Variant = current_track_data.get("placements", [])
	if placements_v is Array:
		for rec_v in (placements_v as Array):
			if rec_v is Dictionary and (rec_v as Dictionary).has("pos"):
				var rpa: Array = (rec_v as Dictionary)["pos"] as Array
				if rpa.size() >= 3:
					rpa[2] = y_pivot + (float(rpa[2]) - y_pivot) * y_scale
	elif placements_v is Dictionary:
		var placements_d: Dictionary = placements_v as Dictionary
		for grp_k in placements_d.keys():
			var recs_v: Variant = placements_d[grp_k]
			if not (recs_v is Array):
				continue
			for rec_v in (recs_v as Array):
				if rec_v is Dictionary and (rec_v as Dictionary).has("pos"):
					var rpa: Array = (rec_v as Dictionary)["pos"] as Array
					if rpa.size() >= 3:
						rpa[2] = y_pivot + (float(rpa[2]) - y_pivot) * y_scale

	# 3. Scale Terrain first (build fast XZ triangle lookup), then scale & order-independently slim TrackRibbon!
	var terr_verts_s := PackedVector3Array()
	var terr_idxs_s := PackedInt32Array()
	var terr_grid: Dictionary = {}
	var terr_cell: float = 24.0
	var road_mi: MeshInstance3D = null
	var stack: Array[Node] = [inst]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			var mi := n as MeshInstance3D
			var nm: String = mi.name.to_lower()
			if nm.contains("trackribbon"):
				road_mi = mi
			elif nm.contains("terrain") and not nm.contains("horizon") and not nm.contains("chunk") and mi.mesh.get_surface_count() >= 1:
				var t_arrs: Array = mi.mesh.surface_get_arrays(0)
				if t_arrs.size() > Mesh.ARRAY_VERTEX:
					var t_verts: PackedVector3Array = (t_arrs[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
					for vi in range(t_verts.size()):
						var v: Vector3 = t_verts[vi]
						t_verts[vi] = Vector3(v.x, y_pivot + (v.y - y_pivot) * y_scale, v.z)
					t_arrs[Mesh.ARRAY_VERTEX] = t_verts
					if t_arrs.size() > Mesh.ARRAY_NORMAL and t_arrs[Mesh.ARRAY_NORMAL] is PackedVector3Array:
						var t_norms: PackedVector3Array = (t_arrs[Mesh.ARRAY_NORMAL] as PackedVector3Array).duplicate()
						if t_norms.size() == t_verts.size():
							var inv_ys: float = 1.0 / y_scale
							for ni in range(t_norms.size()):
								var nn: Vector3 = t_norms[ni]
								t_norms[ni] = Vector3(nn.x, nn.y * inv_ys, nn.z).normalized()
							t_arrs[Mesh.ARRAY_NORMAL] = t_norms
					var new_tm := ArrayMesh.new()
					new_tm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, t_arrs)
					mi.mesh = new_tm
					_terrain_chunk_cache.erase(map_id)
					terr_verts_s = t_verts
					if t_arrs.size() > Mesh.ARRAY_INDEX and t_arrs[Mesh.ARRAY_INDEX] is PackedInt32Array:
						terr_idxs_s = t_arrs[Mesh.ARRAY_INDEX] as PackedInt32Array
		for ch in n.get_children():
			stack.append(ch)

	# Build spatial cell index ONLY for triangles within ~18m of road waypoints (blazing fast < 10ms!)
	var wp_cell: float = 28.0
	var wp_grid: Dictionary = {}
	var wp_pts_g: PackedVector3Array = PackedVector3Array()
	wp_pts_g.resize(n_wps)
	for wi in range(n_wps):
		var pa_g: Array = (wps[wi] as Dictionary)["pos"] as Array
		var gp_w := Vector3(float(pa_g[0]), float(pa_g[2]), -float(pa_g[1]))
		wp_pts_g[wi] = gp_w
		var wcx: int = int(floor(gp_w.x / wp_cell))
		var wcz: int = int(floor(gp_w.z / wp_cell))
		var wck: int = (wcx + 2048) * 4096 + (wcz + 2048)
		if not wp_grid.has(wck):
			wp_grid[wck] = []
		(wp_grid[wck] as Array).append(wi)

	if max_mid_width_m > 0.0 and not terr_verts_s.is_empty():
		var tri_count: int = (terr_idxs_s.size() / 3) if not terr_idxs_s.is_empty() else (terr_verts_s.size() / 3)
		for ti in range(tri_count):
			var i0: int = terr_idxs_s[ti * 3] if not terr_idxs_s.is_empty() else (ti * 3)
			var i1: int = terr_idxs_s[ti * 3 + 1] if not terr_idxs_s.is_empty() else (ti * 3 + 1)
			var i2: int = terr_idxs_s[ti * 3 + 2] if not terr_idxs_s.is_empty() else (ti * 3 + 2)
			var v0: Vector3 = terr_verts_s[i0]
			var v1: Vector3 = terr_verts_s[i1]
			var v2: Vector3 = terr_verts_s[i2]
			var tcx: int = int(floor(((v0.x + v1.x + v2.x) / 3.0) / wp_cell))
			var tcz: int = int(floor(((v0.z + v1.z + v2.z) / 3.0) / wp_cell))
			var near_rd: bool = false
			for dx in range(-1, 2):
				for dz in range(-1, 2):
					if wp_grid.has((tcx + dx + 2048) * 4096 + (tcz + dz + 2048)):
						near_rd = true
						break
				if near_rd:
					break
			if not near_rd:
				continue
			var c_min_x: int = int(floor(minf(v0.x, minf(v1.x, v2.x)) / terr_cell))
			var c_max_x: int = int(floor(maxf(v0.x, maxf(v1.x, v2.x)) / terr_cell))
			var c_min_z: int = int(floor(minf(v0.z, minf(v1.z, v2.z)) / terr_cell))
			var c_max_z: int = int(floor(maxf(v0.z, maxf(v1.z, v2.z)) / terr_cell))
			for cx_t in range(c_min_x, c_max_x + 1):
				for cz_t in range(c_min_z, c_max_z + 1):
					var gk: int = (cx_t + 2048) * 4096 + (cz_t + 2048)
					if not terr_grid.has(gk):
						terr_grid[gk] = []
					(terr_grid[gk] as Array).append(ti)

	if road_mi != null and road_mi.mesh.get_surface_count() >= 1:
		var r_arrs: Array = road_mi.mesh.surface_get_arrays(0)
		if r_arrs.size() > Mesh.ARRAY_VERTEX:
			var r_verts: PackedVector3Array = (r_arrs[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
			var has_idx: bool = not terr_idxs_s.is_empty()
			for vi in range(r_verts.size()):
				var v: Vector3 = r_verts[vi]
				var vy: float = y_pivot + (v.y - y_pivot) * y_scale
				var nx: float = v.x
				var nz: float = v.z
				if max_mid_width_m > 0.0 and n_wps >= 2:
					var rcx: int = int(floor(v.x / wp_cell))
					var rcz: int = int(floor(v.z / wp_cell))
					var best_d2: float = 1e20
					var best_cx: float = v.x
					var best_cz: float = v.z
					var best_wr: float = 1.0
					for dx in range(-1, 2):
						for dz in range(-1, 2):
							var wck: int = (rcx + dx + 2048) * 4096 + (rcz + dz + 2048)
							if not wp_grid.has(wck):
								continue
							for wi_v in (wp_grid[wck] as Array):
								var wi: int = int(wi_v)
								if wi >= n_wps - 1:
									continue
								var p0: Vector3 = wp_pts_g[wi]
								var p1: Vector3 = wp_pts_g[wi + 1]
								var abx: float = p1.x - p0.x
								var abz: float = p1.z - p0.z
								var ab2: float = abx * abx + abz * abz
								var t: float = clampf(((v.x - p0.x) * abx + (v.z - p0.z) * abz) / ab2, 0.0, 1.0) if ab2 > 1e-4 else 0.0
								var px: float = p0.x + abx * t
								var pz: float = p0.z + abz * t
								var ddx: float = v.x - px
								var ddz: float = v.z - pz
								var d2: float = ddx * ddx + ddz * ddz
								if d2 < best_d2:
									best_d2 = d2
									best_cx = px
									best_cz = pz
									best_wr = lerpf(w_ratios[wi], w_ratios[wi + 1], t)
					if best_d2 < 900.0 and best_wr < 0.999:
						nx = lerpf(best_cx, v.x, best_wr)
						nz = lerpf(best_cz, v.z, best_wr)
						# Sample exact terrain height at new (nx, nz) so road sits flush +0.075m above terrain!
						var t_ck: int = (int(floor(nx / terr_cell)) + 2048) * 4096 + (int(floor(nz / terr_cell)) + 2048)
						var sampled_ok: bool = false
						if terr_grid.has(t_ck):
							var best_ty: float = -1e20
							for ti_v in (terr_grid[t_ck] as Array):
								var ti_i: int = int(ti_v)
								var a: Vector3 = terr_verts_s[terr_idxs_s[ti_i * 3] if has_idx else (ti_i * 3)]
								var b: Vector3 = terr_verts_s[terr_idxs_s[ti_i * 3 + 1] if has_idx else (ti_i * 3 + 1)]
								var c: Vector3 = terr_verts_s[terr_idxs_s[ti_i * 3 + 2] if has_idx else (ti_i * 3 + 2)]
								var det: float = (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z)
								if absf(det) < 1e-6:
									continue
								var l1: float = ((b.z - c.z) * (nx - c.x) + (c.x - b.x) * (nz - c.z)) / det
								var l2: float = ((c.z - a.z) * (nx - c.x) + (a.x - c.x) * (nz - c.z)) / det
								var l3: float = 1.0 - l1 - l2
								if l1 >= -0.002 and l2 >= -0.002 and l3 >= -0.002:
									var sy: float = l1 * a.y + l2 * b.y + l3 * c.y
									if sy > best_ty:
										best_ty = sy
							if best_ty > -1e19:
								vy = best_ty + 0.075
								sampled_ok = true
						if not sampled_ok:
							vy += 0.06
					else:
						vy += 0.06
				r_verts[vi] = Vector3(nx, vy, nz)
			r_arrs[Mesh.ARRAY_VERTEX] = r_verts
			if r_arrs.size() > Mesh.ARRAY_NORMAL and r_arrs[Mesh.ARRAY_NORMAL] is PackedVector3Array:
				var r_norms: PackedVector3Array = (r_arrs[Mesh.ARRAY_NORMAL] as PackedVector3Array).duplicate()
				if r_norms.size() == r_verts.size():
					var inv_ys_r: float = 1.0 / y_scale
					for ni in range(r_norms.size()):
						var nn: Vector3 = r_norms[ni]
						r_norms[ni] = Vector3(nn.x, nn.y * inv_ys_r, nn.z).normalized()
					r_arrs[Mesh.ARRAY_NORMAL] = r_norms
			var new_rm := ArrayMesh.new()
			new_rm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, r_arrs)
			road_mi.mesh = new_rm
			if max_mid_width_m > 0.0:
				road_mi.set_meta("pre_lifted_ribbon", true)
	return y_scale

func _snap_bridges_to_road(space: PhysicsDirectSpaceState3D) -> int:
	if current_root == null:
		return 0
	var excl_rids: Array[RID] = []
	var br_nodes: Array[Node3D] = []
	var infra_h: Node = current_root.find_child("ExtendedInfrastructure", true, false)
	if infra_h != null:
		for ch in infra_h.get_children():
			if ch is Node3D and ch.name.begins_with("ExtBridge"):
				br_nodes.append(ch as Node3D)
				var dsb := ch.get_node_or_null("BridgeDeckRoadCol") as CollisionObject3D
				if dsb != null:
					excl_rids.append(dsb.get_rid())
	var reg_br := current_root.find_child("RegionalBridge", true, false) as Node3D
	var reg_rig: Node3D = null
	if reg_br != null and reg_br.has_meta("rail_holder"):
		reg_rig = reg_br.get_meta("rail_holder") as Node3D
		if reg_rig != null:
			var rdsb := reg_rig.get_node_or_null("RegBridgeDeckRoadCol") as CollisionObject3D
			if rdsb != null:
				excl_rids.append(rdsb.get_rid())

	var qr := PhysicsRayQueryParameters3D.new()
	qr.collision_mask = LAYER_ROAD
	qr.collide_with_areas = false
	qr.collide_with_bodies = true
	qr.hit_from_inside = true
	qr.exclude = excl_rids

	var snapped: int = 0
	var wps: Array = current_track_data.get("waypoints", []) as Array
	for bn in br_nodes:
		var br_len: float = float(bn.get_meta("bridge_len_z", 20.0))
		var br_w: float = float(bn.get_meta("bridge_road_w", 8.0))
		var half_l: float = maxf(6.0, br_len * 0.45)
		var half_lat: float = clampf(br_w * 0.42, 1.8, 5.2)
		var b_fwd: Vector3 = -bn.basis.z
		b_fwd.y = 0.0
		b_fwd = b_fwd.normalized() if b_fwd.length_squared() > 0.001 else Vector3.FORWARD
		var b_rgt: Vector3 = b_fwd.cross(Vector3.UP).normalized()
		var p_c: Vector3 = bn.position
		var p_e: Vector3 = p_c - b_fwd * half_l
		var p_x: Vector3 = p_c + b_fwd * half_l
		qr.from = Vector3(p_e.x, p_e.y + 8.0, p_e.z); qr.to = Vector3(p_e.x, p_e.y - 8.0, p_e.z)
		var he: Dictionary = space.intersect_ray(qr)
		qr.from = Vector3(p_c.x, p_c.y + 8.0, p_c.z); qr.to = Vector3(p_c.x, p_c.y - 8.0, p_c.z)
		var hm: Dictionary = space.intersect_ray(qr)
		qr.from = Vector3(p_x.x, p_x.y + 8.0, p_x.z); qr.to = Vector3(p_x.x, p_x.y - 8.0, p_x.z)
		var hx: Dictionary = space.intersect_ray(qr)
		if he.is_empty() or hx.is_empty():
			continue
		var ye: float = (he["position"] as Vector3).y
		var yx: float = (hx["position"] as Vector3).y
		var ym: float = (hm["position"] as Vector3).y if not hm.is_empty() else (ye + yx) * 0.5
		# Sample banked left/right road shoulders across entry, mid & exit so ZERO asphalt pokes through planks!
		var roll_sum: float = 0.0
		var roll_cnt: float = 0.0
		var max_over_chord: float = 0.0
		var p_chord_base: float = (ye + yx) * 0.5
		for frac_idx in range(3):
			var sp_pt: Vector3 = p_e if frac_idx == 0 else (p_c if frac_idx == 1 else p_x)
			var chord_y: float = ye if frac_idx == 0 else (p_chord_base if frac_idx == 1 else yx)
			var p_l: Vector3 = sp_pt - b_rgt * half_lat
			var p_r: Vector3 = sp_pt + b_rgt * half_lat
			qr.from = Vector3(p_l.x, p_l.y + 8.0, p_l.z); qr.to = Vector3(p_l.x, p_l.y - 8.0, p_l.z)
			var hl: Dictionary = space.intersect_ray(qr)
			qr.from = Vector3(p_r.x, p_r.y + 8.0, p_r.z); qr.to = Vector3(p_r.x, p_r.y - 8.0, p_r.z)
			var hr: Dictionary = space.intersect_ray(qr)
			if not hl.is_empty() and not hr.is_empty():
				var yl: float = (hl["position"] as Vector3).y
				var yr: float = (hr["position"] as Vector3).y
				roll_sum += clampf(atan2(yr - yl, 2.0 * half_lat), -0.18, 0.18)
				roll_cnt += 1.0
				var mid_lr: float = (yl + yr) * 0.5
				max_over_chord = maxf(max_over_chord, mid_lr - chord_y)
		var roll_s: float = (roll_sum / roll_cnt) if roll_cnt > 0.0 else 0.0
		var max_res_bank: float = 0.0
		for frac_idx2 in range(3):
			var sp2: Vector3 = p_e if frac_idx2 == 0 else (p_c if frac_idx2 == 1 else p_x)
			var ch2: float = (ye if frac_idx2 == 0 else (p_chord_base if frac_idx2 == 1 else yx)) + maxf(0.0, max_over_chord)
			for s_sgn in [-1.0, 1.0]:
				var ps2: Vector3 = sp2 + b_rgt * (float(s_sgn) * half_lat)
				qr.from = Vector3(ps2.x, ps2.y + 8.0, ps2.z); qr.to = Vector3(ps2.x, ps2.y - 8.0, ps2.z)
				var hs2: Dictionary = space.intersect_ray(qr)
				if not hs2.is_empty():
					var plane_y: float = ch2 + float(s_sgn) * half_lat * tan(roll_s)
					max_res_bank = maxf(max_res_bank, (hs2["position"] as Vector3).y - plane_y)
		var y_tgt: float = maxf(ym, p_chord_base + maxf(0.0, max_over_chord)) + maxf(0.0, max_res_bank) + 0.11
		var pitch_s: float = clampf(atan2(yx - ye, 2.0 * half_l), -0.45, 0.45)
		bn.position = Vector3(p_c.x, y_tgt, p_c.z)
		bn.basis = Basis(b_rgt, Vector3.UP, -b_fwd) * Basis(Vector3.RIGHT, pitch_s) * Basis(Vector3.FORWARD, -roll_s)
		snapped += 1

	if reg_br != null and reg_rig != null and wps.size() > 10:
		var bi: int = clampi(int(reg_br.get_meta("bridge_wi", int(current_track_data.get("bridge_idx", 0)))), 4, wps.size() - 5)
		var nat_len_b: float = maxf(4.0, float(reg_br.get_meta("bridge_len_z", 16.36)))
		var is_stone_b: bool = bool(reg_br.get_meta("is_stone_bridge", false))
		var road_w_reg: float = float(reg_br.get_meta("bridge_road_w", 8.0))
		# Detect TRUE gorge by scanning BOTH LAYER_ROAD dip AND LAYER_TERRAIN depression (prevents false 40m stretch on curved roads!)
		var qt_gorge := PhysicsRayQueryParameters3D.new()
		qt_gorge.collision_mask = LAYER_TERRAIN
		qt_gorge.collide_with_areas = false
		qt_gorge.collide_with_bodies = true
		qt_gorge.hit_from_inside = true
		var scan_lo: int = maxi(1, bi - 5)
		var scan_hi: int = mini(wps.size() - 2, bi + 5)
		var gorge_min: int = 999999
		var gorge_max: int = -1
		for idx in range(scan_lo, scan_hi + 1):
			var wp_c: Dictionary = wps[idx] as Dictionary
			var pc_cand: Vector3 = TGU.blender_to_godot(wp_c["pos"] as Array)
			qr.from = Vector3(pc_cand.x, pc_cand.y + 8.0, pc_cand.z)
			qr.to = Vector3(pc_cand.x, pc_cand.y - 8.0, pc_cand.z)
			var hc: Dictionary = space.intersect_ray(qr)
			var road_dipped: bool = hc.is_empty() or (pc_cand.y - (hc["position"] as Vector3).y) >= 1.25
			qt_gorge.from = Vector3(pc_cand.x, pc_cand.y + 12.0, pc_cand.z)
			qt_gorge.to = Vector3(pc_cand.x, pc_cand.y - 25.0, pc_cand.z)
			var ht: Dictionary = space.intersect_ray(qt_gorge)
			var terr_dipped: bool = ht.is_empty() or (pc_cand.y - (ht["position"] as Vector3).y) >= 2.2
			if road_dipped or terr_dipped:
				if idx < gorge_min:
					gorge_min = idx
				if idx > gorge_max:
					gorge_max = idx
		var bi_a: int = maxi(1, gorge_min - 1) if gorge_min <= gorge_max else maxi(1, bi - 2)
		var bi_b: int = mini(wps.size() - 2, gorge_max + 1) if gorge_min <= gorge_max else mini(wps.size() - 2, bi + 2)
		# Clamp span to <= 6 wps max (prevents spanning curves) and >= 3 wps min
		if bi_b - bi_a > 6:
			bi_a = clampi(bi - 3, 1, wps.size() - 5)
			bi_b = clampi(bi + 3, bi_a + 3, wps.size() - 2)
		while bi_b - bi_a < 3 and (bi_a > 1 or bi_b < wps.size() - 2):
			if bi_a > 1:
				bi_a -= 1
			if bi_b - bi_a < 3 and bi_b < wps.size() - 2:
				bi_b += 1
		var pa: Vector3 = TGU.blender_to_godot((wps[bi_a] as Dictionary)["pos"] as Array)
		var pb: Vector3 = TGU.blender_to_godot((wps[bi_b] as Dictionary)["pos"] as Array)
		qr.from = Vector3(pa.x, pa.y + 8.0, pa.z); qr.to = Vector3(pa.x, pa.y - 8.0, pa.z)
		var ha: Dictionary = space.intersect_ray(qr)
		qr.from = Vector3(pb.x, pb.y + 8.0, pb.z); qr.to = Vector3(pb.x, pb.y - 8.0, pb.z)
		var hb: Dictionary = space.intersect_ray(qr)
		if not ha.is_empty() and not hb.is_empty():
			var ya: float = (ha["position"] as Vector3).y
			var yb: float = (hb["position"] as Vector3).y
			var pa_w := Vector3(pa.x, ya, pa.z)
			var pb_w := Vector3(pb.x, yb, pb.z)
			var mid_w: Vector3 = (pa_w + pb_w) * 0.5 + Vector3(0.0, 0.05, 0.0)
			var bank_d: float = maxf(nat_len_b, Vector2(pb.x - pa.x, pb.z - pa.z).length())
			var reg_yaw: float = atan2(pb.x - pa.x, pb.z - pa.z)
			var reg_pitch: float = clampf(-atan2(yb - ya, bank_d), -0.45, 0.45)
			var reg_rot: Basis = Basis(Vector3.UP, reg_yaw) * Basis(Vector3.RIGHT, reg_pitch)
			var sc_save: Vector3 = reg_br.scale
			var sc_z_new: float = clampf((bank_d + 1.0) / nat_len_b, 1.0, 2.4)
			reg_br.position = mid_w
			reg_br.basis = reg_rot.scaled_local(Vector3(sc_save.x, sc_save.y, sc_z_new))
			reg_rig.position = mid_w
			reg_rig.basis = reg_rot
			var rdsb_resize := reg_rig.get_node_or_null("RegBridgeDeckRoadCol") as StaticBody3D
			if rdsb_resize != null:
				if is_stone_b:
					# Smooth 5-segment arched deck matching StonePackhorse humpback (+0.74 * sc_y) so tires never sink into stone!
					for old_c in rdsb_resize.get_children():
						old_c.queue_free()
					var arch_h: float = 0.72 * sc_save.y
					var n_seg: int = 5
					var seg_z: float = (bank_d + 3.0) / float(n_seg)
					var half_sp: float = (bank_d + 3.0) * 0.5
					for si in range(n_seg):
						var t0: float = -1.0 + 2.0 * (float(si) / float(n_seg))
						var t1: float = -1.0 + 2.0 * (float(si + 1) / float(n_seg))
						var y0: float = arch_h * pow(maxf(0.0, cos(t0 * PI * 0.5)), 1.35)
						var y1: float = arch_h * pow(maxf(0.0, cos(t1 * PI * 0.5)), 1.35)
						var z0: float = t0 * half_sp
						var z1: float = t1 * half_sp
						var dy_s: float = y1 - y0
						var dz_s: float = maxf(0.1, z1 - z0)
						var slen: float = sqrt(dy_s * dy_s + dz_s * dz_s) + 0.35
						var spitch: float = -atan2(dy_s, dz_s)
						var acs := CollisionShape3D.new()
						acs.name = "RegStoneArch_%d" % si
						var abox := BoxShape3D.new()
						abox.size = Vector3(road_w_reg + 1.8, 0.28, slen)
						acs.shape = abox
						acs.position = Vector3(0.0, (y0 + y1) * 0.5 - 0.13, (z0 + z1) * 0.5)
						acs.basis = Basis(Vector3.RIGHT, spitch)
						rdsb_resize.add_child(acs)
				else:
					for ch in rdsb_resize.get_children():
						if ch is CollisionShape3D and (ch as CollisionShape3D).shape is BoxShape3D:
							var rcs := ch as CollisionShape3D
							var rbox := rcs.shape as BoxShape3D
							if rcs.name == "RegDeckCenterCol":
								rbox.size = Vector3(rbox.size.x, rbox.size.y, bank_d + 2.4)
								rcs.position = Vector3(0.0, -0.13, 0.0)
							elif rcs.name == "RegDeckWedge_Neg" or rcs.name == "RegDeckWedge_Pos":
								var w_sgn: float = -1.0 if rcs.name == "RegDeckWedge_Neg" else 1.0
								rbox.size = Vector3(rbox.size.x, 0.28, 4.2)
								rcs.position = Vector3(0.0, -0.18, w_sgn * (bank_d * 0.5 + 3.10))
								rcs.basis = Basis(Vector3.RIGHT, w_sgn * 0.030)
			for rn in ["RegBridgeRail_L", "RegBridgeRail_R"]:
				var rsb_r := reg_rig.get_node_or_null(rn) as StaticBody3D
				if rsb_r != null and rsb_r.get_child_count() > 0:
					var rcs_r := rsb_r.get_child(0) as CollisionShape3D
					if rcs_r != null and rcs_r.shape is BoxShape3D:
						var rbox_r := rcs_r.shape as BoxShape3D
						rbox_r.size = Vector3(rbox_r.size.x, rbox_r.size.y, bank_d + 1.2)
			# Add RegionalBridge footprint to _infra_excl_xzr so vegetation, guardrails & props clear it cleanly!
			var ex_arr: Array = current_track_data.get("_infra_excl_xzr", []) as Array
			ex_arr.append(Vector3(mid_w.x, mid_w.z, maxf(32.0, bank_d * 0.5 + 14.0)))
			current_track_data["_infra_excl_xzr"] = ex_arr
			snapped += 1
	return snapped

func _build_continuous_galleries(space: PhysicsDirectSpaceState3D, q_terr: PhysicsRayQueryParameters3D) -> int:
	if current_root == null:
		return 0
	var infra_h: Node = current_root.find_child("ExtendedInfrastructure", true, false)
	if infra_h == null:
		return 0
	var wps: Array = current_track_data.get("waypoints", []) as Array
	if wps.size() < 20:
		return 0
	var q_rd := PhysicsRayQueryParameters3D.new()
	q_rd.collision_mask = LAYER_ROAD
	q_rd.collide_with_areas = false
	q_rd.collide_with_bodies = true
	q_rd.hit_from_inside = true
	var built: int = 0
	for ch in infra_h.get_children():
		if not (ch is Node3D) or not ch.name.begins_with("AvalancheGallery"):
			continue
		var gal_node := ch as Node3D
		if not gal_node.has_meta("gal_wi"):
			continue
		for old_ch in gal_node.get_children():
			old_ch.queue_free()
		var wi: int = clampi(int(gal_node.get_meta("gal_wi", 0)), 4, wps.size() - 6)
		var mat_timber: Material = gal_node.get_meta("gal_mat_timber", null) as Material
		var mat_rock: Material = gal_node.get_meta("gal_mat_rock", null) as Material
		var origin_w: Vector3 = TGU.blender_to_godot((wps[wi + 2] as Dictionary)["pos"] as Array)
		gal_node.position = origin_w

		# Sample 5 stations along road + sample terrain on BOTH sides to auto-pick uphill cliff side!
		var st_pos: Array[Vector3] = []
		var st_rgt: Array[Vector3] = []
		var st_hw: Array[float] = []
		var st_l_terr: Array[float] = []
		var st_r_terr: Array[float] = []
		var left_elev_sum: float = 0.0
		var right_elev_sum: float = 0.0
		for k in range(5):
			var idx: int = wi + k
			var wp_d: Dictionary = wps[idx] as Dictionary
			var wp_p: Vector3 = TGU.blender_to_godot(wp_d["pos"] as Array)
			var p_prev: Vector3 = TGU.blender_to_godot((wps[maxi(0, idx - 1)] as Dictionary)["pos"] as Array)
			var p_next: Vector3 = TGU.blender_to_godot((wps[mini(wps.size() - 1, idx + 1)] as Dictionary)["pos"] as Array)
			var fwd := Vector3(p_next.x - p_prev.x, 0.0, p_next.z - p_prev.z)
			fwd = fwd.normalized() if fwd.length_squared() > 0.001 else Vector3.FORWARD
			var rgt: Vector3 = fwd.cross(Vector3.UP).normalized()
			var hw: float = float(wp_d.get("width_m", 9.0)) * 0.5
			# Raycast true road Y so roof headroom is always exact 6.2 m above drivable road!
			q_rd.from = Vector3(wp_p.x, wp_p.y + 8.0, wp_p.z); q_rd.to = Vector3(wp_p.x, wp_p.y - 8.0, wp_p.z)
			var hr: Dictionary = space.intersect_ray(q_rd)
			var ry: float = (hr["position"] as Vector3).y if not hr.is_empty() else wp_p.y
			var lp_w: Vector3 = Vector3(wp_p.x, ry, wp_p.z) - rgt * (hw + 2.3)
			var rp_w: Vector3 = Vector3(wp_p.x, ry, wp_p.z) + rgt * (hw + 2.3)
			q_terr.from = Vector3(lp_w.x, ry + 35.0, lp_w.z); q_terr.to = Vector3(lp_w.x, ry - 35.0, lp_w.z)
			var hl: Dictionary = space.intersect_ray(q_terr)
			var ly: float = (hl["position"] as Vector3).y if not hl.is_empty() else (ry - 2.0)
			q_terr.from = Vector3(rp_w.x, ry + 35.0, rp_w.z); q_terr.to = Vector3(rp_w.x, ry - 35.0, rp_w.z)
			var hrt: Dictionary = space.intersect_ray(q_terr)
			var rty: float = (hrt["position"] as Vector3).y if not hrt.is_empty() else (ry - 2.0)
			left_elev_sum += ly - ry
			right_elev_sum += rty - ry
			st_pos.append(Vector3(wp_p.x, ry, wp_p.z) - origin_w)
			st_rgt.append(rgt)
			st_hw.append(hw)
			st_l_terr.append(ly - origin_w.y)
			st_r_terr.append(rty - origin_w.y)

		# Solid rock wall ALWAYS hugs the uphill mountain cliff; timber columns face the open valley!
		var wall_side: float = -1.0 if left_elev_sum >= right_elev_sum else 1.0
		var col_side: float = -wall_side
		var roof_h: float = 6.35
		var slab_h: float = 7.15

		# Helper to append a quad with consistent outward winding
		var add_quad := func(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
			st.add_vertex(a); st.add_vertex(b); st.add_vertex(c)
			st.add_vertex(a); st.add_vertex(c); st.add_vertex(d)

		# 1. Single continuous Rock Retaining Wall + Sloped Avalanche Rock Roof Slab (ZERO segment overlap!)
		var st_rock := SurfaceTool.new()
		st_rock.begin(Mesh.PRIMITIVE_TRIANGLES)
		var st_roof := SurfaceTool.new()
		st_roof.begin(Mesh.PRIMITIVE_TRIANGLES)
		for k in range(4):
			var p0: Vector3 = st_pos[k]; var p1: Vector3 = st_pos[k + 1]
			var r0: Vector3 = st_rgt[k]; var r1: Vector3 = st_rgt[k + 1]
			var hw0: float = st_hw[k]; var hw1: float = st_hw[k + 1]
			var wt0: float = st_l_terr[k] if wall_side < 0.0 else st_r_terr[k]
			var wt1: float = st_l_terr[k + 1] if wall_side < 0.0 else st_r_terr[k + 1]
			var w_bot0: float = minf(p0.y, wt0) - 4.5
			var w_bot1: float = minf(p1.y, wt1) - 4.5
			var w_top0: float = p0.y + roof_h + 0.45
			var w_top1: float = p1.y + roof_h + 0.45
			var wi_in0: Vector3 = p0 + r0 * (wall_side * (hw0 + 1.85))
			var wi_in1: Vector3 = p1 + r1 * (wall_side * (hw1 + 1.85))
			var wi_out0: Vector3 = p0 + r0 * (wall_side * (hw0 + 3.05))
			var wi_out1: Vector3 = p1 + r1 * (wall_side * (hw1 + 3.05))
			# Inner face, outer face & top cap of continuous retaining wall
			var bi0 := Vector3(wi_in0.x, w_bot0, wi_in0.z); var bi1 := Vector3(wi_in1.x, w_bot1, wi_in1.z)
			var ti0 := Vector3(wi_in0.x, w_top0, wi_in0.z); var ti1 := Vector3(wi_in1.x, w_top1, wi_in1.z)
			var bo0 := Vector3(wi_out0.x, w_bot0, wi_out0.z); var bo1 := Vector3(wi_out1.x, w_bot1, wi_out1.z)
			var to0 := Vector3(wi_out0.x, w_top0, wi_out0.z); var to1 := Vector3(wi_out1.x, w_top1, wi_out1.z)
			if wall_side < 0.0:
				add_quad.call(st_rock, bi0, ti0, ti1, bi1)
				add_quad.call(st_rock, bo1, to1, to0, bo0)
				add_quad.call(st_rock, to0, to1, ti1, ti0)
				if k == 0:
					add_quad.call(st_rock, bo0, to0, ti0, bi0)
				if k == 3:
					add_quad.call(st_rock, bi1, ti1, to1, bo1)
			else:
				add_quad.call(st_rock, bi1, ti1, ti0, bi0)
				add_quad.call(st_rock, bo0, to0, to1, bo1)
				add_quad.call(st_rock, ti0, ti1, to1, to0)
				if k == 0:
					add_quad.call(st_rock, bi0, ti0, to0, bo0)
				if k == 3:
					add_quad.call(st_rock, bo1, to1, ti1, bi1)
			# Continuous timber ceiling beam deck (bottom + top + valley fascia + portal caps)
			var rl0: Vector3 = Vector3(p0.x, p0.y + roof_h, p0.z) - r0 * (hw0 + 2.45)
			var rr0: Vector3 = Vector3(p0.x, p0.y + roof_h, p0.z) + r0 * (hw0 + 2.45)
			var rl1: Vector3 = Vector3(p1.x, p1.y + roof_h, p1.z) - r1 * (hw1 + 2.45)
			var rr1: Vector3 = Vector3(p1.x, p1.y + roof_h, p1.z) + r1 * (hw1 + 2.45)
			var rlt0: Vector3 = rl0 + Vector3(0.0, 0.45, 0.0); var rrt0: Vector3 = rr0 + Vector3(0.0, 0.45, 0.0)
			var rlt1: Vector3 = rl1 + Vector3(0.0, 0.45, 0.0); var rrt1: Vector3 = rr1 + Vector3(0.0, 0.45, 0.0)
			add_quad.call(st_roof, rl0, rl1, rr1, rr0)
			add_quad.call(st_roof, rlt0, rrt0, rrt1, rlt1)
			add_quad.call(st_roof, rr0, rr1, rrt1, rrt0)
			add_quad.call(st_roof, rl1, rl0, rlt0, rlt1)
			if k == 0:
				add_quad.call(st_roof, rl0, rr0, rrt0, rlt0)
			if k == 3:
				add_quad.call(st_roof, rr1, rl1, rlt1, rrt1)
			# Continuous sloped rock avalanche roof cap above timber deck (tilted away from cliff!)
			var s_up_lift: float = 0.65
			var s_dn_lift: float = 0.15
			var sl0: Vector3 = rlt0 + Vector3(0.0, s_up_lift if wall_side < 0.0 else s_dn_lift, 0.0) - r0 * 0.35
			var sr0: Vector3 = rrt0 + Vector3(0.0, s_dn_lift if wall_side < 0.0 else s_up_lift, 0.0) + r0 * 0.35
			var sl1: Vector3 = rlt1 + Vector3(0.0, s_up_lift if wall_side < 0.0 else s_dn_lift, 0.0) - r1 * 0.35
			var sr1: Vector3 = rrt1 + Vector3(0.0, s_dn_lift if wall_side < 0.0 else s_up_lift, 0.0) + r1 * 0.35
			var slb0: Vector3 = rlt0 - r0 * 0.35; var srb0: Vector3 = rrt0 + r0 * 0.35
			var slb1: Vector3 = rlt1 - r1 * 0.35; var srb1: Vector3 = rrt1 + r1 * 0.35
			add_quad.call(st_rock, sl0, sr0, sr1, sl1)
			add_quad.call(st_rock, srb0, srb1, sr1, sr0)
			add_quad.call(st_rock, slb1, slb0, sl0, sl1)
			# Segment wall collider strictly outside road edge
			var seg_v: Vector3 = p1 - p0
			var seg_l: float = maxf(2.0, seg_v.length())
			var sfwd := Vector3(seg_v.x, 0.0, seg_v.z).normalized()
			var srgt: Vector3 = sfwd.cross(Vector3.UP).normalized()
			var w_sb := StaticBody3D.new()
			w_sb.collision_layer = LAYER_OBSTACLES
			w_sb.collision_mask = 0
			w_sb.set_meta("obstacle_kind", "hard_rail")
			var w_cs := CollisionShape3D.new()
			var w_bx := BoxShape3D.new()
			w_bx.size = Vector3(1.15, 7.2, seg_l)
			w_cs.shape = w_bx
			var wmid: Vector3 = (wi_in0 + wi_in1) * 0.5 + srgt * (wall_side * 0.55)
			w_cs.transform = Transform3D(Basis(srgt, Vector3.UP, -sfwd), Vector3(wmid.x, ((p0.y + p1.y) * 0.5) + 3.2, wmid.z))
			w_sb.add_child(w_cs)
			gal_node.add_child(w_sb)

		st_rock.generate_normals()
		var rock_mi := MeshInstance3D.new()
		rock_mi.name = "GalleryRockContinuous"
		rock_mi.mesh = st_rock.commit()
		rock_mi.material_override = mat_rock
		rock_mi.visibility_range_end = 480.0
		rock_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gal_node.add_child(rock_mi)

		st_roof.generate_normals()
		var roof_mi := MeshInstance3D.new()
		roof_mi.name = "GalleryRoofContinuous"
		roof_mi.mesh = st_roof.commit()
		roof_mi.material_override = mat_timber
		roof_mi.visibility_range_end = 460.0
		roof_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gal_node.add_child(roof_mi)

		# 2. Grounded Timber Columns strictly on valley side, extending -3.8 m into actual terrain (ZERO floating columns!)
		for k in range(5):
			var pk: Vector3 = st_pos[k]
			var rk: Vector3 = st_rgt[k]
			var hwk: float = st_hw[k]
			var col_terr: float = st_l_terr[k] if col_side < 0.0 else st_r_terr[k]
			var c_bot: float = minf(pk.y, col_terr) - 3.8
			var c_top: float = pk.y + roof_h + 0.08
			var c_h: float = maxf(4.0, c_top - c_bot)
			var c_xz: Vector3 = pk + rk * (col_side * (hwk + 2.05))
			var col_mi := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.28; cm.bottom_radius = 0.34; cm.height = c_h; cm.radial_segments = 10
			col_mi.mesh = cm
			col_mi.material_override = mat_timber
			col_mi.position = Vector3(c_xz.x, (c_bot + c_top) * 0.5, c_xz.z)
			col_mi.visibility_range_end = 420.0
			col_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			gal_node.add_child(col_mi)
			var col_sb := StaticBody3D.new()
			col_sb.collision_layer = LAYER_OBSTACLES
			col_sb.collision_mask = 0
			col_sb.set_meta("obstacle_kind", "prop")
			var col_cs := CollisionShape3D.new()
			var col_sh := CylinderShape3D.new()
			col_sh.radius = 0.32; col_sh.height = c_h
			col_cs.shape = col_sh
			col_cs.position = col_mi.position
			col_sb.add_child(col_cs)
			gal_node.add_child(col_sb)

		# 3. Single warm interior overhead light
		var gl := OmniLight3D.new()
		gl.position = st_pos[2] + Vector3(0.0, roof_h - 0.65, 0.0)
		gl.omni_range = 19.0
		gl.light_energy = 2.0
		gl.light_color = Color(1.0, 0.85, 0.58)
		gl.shadow_enabled = false
		gl.distance_fade_enabled = true
		gl.distance_fade_begin = 55.0
		gl.distance_fade_length = 16.0
		gal_node.add_child(gl)
		built += 1
	return built

func _ground_all_structures_and_props(space: PhysicsDirectSpaceState3D, q_terr: PhysicsRayQueryParameters3D, q_any: PhysicsRayQueryParameters3D) -> int:
	var grounded_cnt: int = 0
	var plinth_mat := StandardMaterial3D.new()
	plinth_mat.albedo_color = Color(0.28, 0.27, 0.25)
	plinth_mat.roughness = 0.94

	# A. Houses & Outposts (Architecture + ExtInfrastructure/Outpost_*)
	var bldg_nodes: Array[Node3D] = []
	var arch_h: Node = current_root.get_node_or_null("Architecture")
	if arch_h != null:
		for ch in arch_h.get_children():
			if ch is Node3D:
				bldg_nodes.append(ch as Node3D)
	var infra_h: Node = current_root.find_child("ExtendedInfrastructure", true, false)
	if infra_h != null:
		for ch in infra_h.get_children():
			if ch is Node3D and ch.name.begins_with("Outpost_") and not ch.name.begins_with("OutpostPylon"):
				bldg_nodes.append(ch as Node3D)

	for b in bldg_nodes:
		var bp: Vector3 = b.global_position
		q_terr.from = Vector3(bp.x, bp.y + 120.0, bp.z)
		q_terr.to = Vector3(bp.x, bp.y - 180.0, bp.z)
		var hc: Dictionary = space.intersect_ray(q_terr)
		if hc.is_empty():
			b.visible = false
			continue
		var center_y: float = (hc["position"] as Vector3).y
		var min_cy: float = center_y
		var max_cy: float = center_y
		var bx: Vector3 = b.global_transform.basis.x.normalized()
		var bz: Vector3 = b.global_transform.basis.z.normalized()
		for sx in [-3.5, 3.5]:
			for sz in [-3.5, 3.5]:
				var cp: Vector3 = bp + bx * float(sx) + bz * float(sz)
				q_terr.from = Vector3(cp.x, center_y + 120.0, cp.z)
				q_terr.to = Vector3(cp.x, center_y - 180.0, cp.z)
				var h_c: Dictionary = space.intersect_ray(q_terr)
				if not h_c.is_empty():
					var cy: float = (h_c["position"] as Vector3).y
					min_cy = minf(min_cy, cy)
					max_cy = maxf(max_cy, cy)
		var drop_m: float = center_y - min_cy
		if drop_m <= 1.8:
			b.global_position.y = min_cy - 0.35
		else:
			b.global_position.y = center_y - 0.55
			# Add solid stone foundation plinth so downhill corners NEVER float in mid-air!
			var old_pl := b.get_node_or_null("FoundationPlinth")
			if old_pl != null:
				old_pl.queue_free()
			var p_h: float = maxf(6.5, drop_m + 3.5)
			var foot_w: float = 8.4
			var foot_d: float = 8.4
			var plinth_parent: Node = b.get_parent()
			if plinth_parent != null:
				var plinth := MeshInstance3D.new()
				plinth.name = "FoundationPlinth_" + b.name
				var pbox := BoxMesh.new()
				pbox.size = Vector3(foot_w, p_h, foot_d)
				plinth.mesh = pbox
				plinth.material_override = plinth_mat
				plinth.global_transform = Transform3D(Basis(bx, Vector3.UP, bz), Vector3(bp.x, b.global_position.y + 0.35 - p_h * 0.5, bp.z))
				plinth.visibility_range_end = 420.0
				plinth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				plinth_parent.add_child(plinth)
			b.set_meta("has_foundation_plinth", true)
		grounded_cnt += 1

	# B. Chairlifts & Outpost Pylons
	var pylon_nodes: Array[Node3D] = []
	var lift_h: Node = current_root.get_node_or_null("Chairlifts")
	if lift_h != null:
		for ch in lift_h.get_children():
			if ch is Node3D:
				pylon_nodes.append(ch as Node3D)
	if infra_h != null:
		for ch in infra_h.get_children():
			if ch is Node3D and ch.name.begins_with("OutpostPylon"):
				pylon_nodes.append(ch as Node3D)
	for p in pylon_nodes:
		var pp: Vector3 = p.global_position
		q_terr.from = Vector3(pp.x, pp.y + 120.0, pp.z)
		q_terr.to = Vector3(pp.x, pp.y - 180.0, pp.z)
		var hp: Dictionary = space.intersect_ray(q_terr)
		if hp.is_empty():
			p.visible = false
			continue
		p.global_position.y = (hp["position"] as Vector3).y - 0.85
		grounded_cnt += 1

	# C. Dry-Stone Walls & WallColliders
	var walls_h: Node = current_root.get_node_or_null("Walls_ChunkedMM")
	if walls_h != null:
		for ch in walls_h.get_children():
			if not (ch is MultiMeshInstance3D):
				continue
			var mmi := ch as MultiMeshInstance3D
			var mm: MultiMesh = mmi.multimesh
			if mm == null:
				continue
			var local_xf: Transform3D = mmi.get_meta("local_xf", Transform3D.IDENTITY) as Transform3D
			var local_inv: Transform3D = local_xf.affine_inverse()
			for idx in range(mm.instance_count):
				var inst_xf: Transform3D = mm.get_instance_transform(idx)
				if inst_xf.origin.y < -5000.0:
					continue
				var base_xf: Transform3D = inst_xf * local_inv
				var wp_w: Vector3 = mmi.position + base_xf.origin
				q_terr.from = Vector3(wp_w.x, wp_w.y + 80.0, wp_w.z)
				q_terr.to = Vector3(wp_w.x, wp_w.y - 120.0, wp_w.z)
				var hw: Dictionary = space.intersect_ray(q_terr)
				if not hw.is_empty():
					base_xf.origin.y = (hw["position"] as Vector3).y - 0.30 - mmi.position.y
					mm.set_instance_transform(idx, base_xf * local_xf)
					grounded_cnt += 1
				else:
					mm.set_instance_transform(idx, Transform3D(Basis.IDENTITY, Vector3(0.0, -99999.0, 0.0)))
	var wcol_h: Node = current_root.get_node_or_null("WallColliders")
	if wcol_h != null:
		for ch in wcol_h.get_children():
			if not (ch is StaticBody3D):
				continue
			var sb := ch as StaticBody3D
			q_terr.from = Vector3(sb.position.x, sb.position.y + 80.0, sb.position.z)
			q_terr.to = Vector3(sb.position.x, sb.position.y - 120.0, sb.position.z)
			var hwc: Dictionary = space.intersect_ray(q_terr)
			if not hwc.is_empty():
				sb.position.y = (hwc["position"] as Vector3).y + 0.35
			else:
				sb.collision_layer = 0

	# D. Start Gate & Finish Arch
	var gates_h: Node = current_root.get_node_or_null("StartFinishGates")
	if gates_h != null:
		for ch in gates_h.get_children():
			if not (ch is Node3D):
				continue
			var g := ch as Node3D
			var gp: Vector3 = g.global_position
			var gx: Vector3 = g.global_transform.basis.x.normalized()
			var min_gy: float = 1e9
			for px in [-4.8, 0.0, 4.8]:
				var pt_g: Vector3 = gp + gx * float(px)
				q_any.from = Vector3(pt_g.x, gp.y + 20.0, pt_g.z)
				q_any.to = Vector3(pt_g.x, gp.y - 30.0, pt_g.z)
				var hg: Dictionary = space.intersect_ray(q_any)
				if not hg.is_empty():
					min_gy = minf(min_gy, (hg["position"] as Vector3).y)
			if min_gy < 1e8:
				g.global_position.y = min_gy - 0.25
				grounded_cnt += 1

	# E. Arena Backdrop Trees (anywhere under current_root)
	var bstack: Array[Node] = [current_root]
	while not bstack.is_empty():
		var bn: Node = bstack.pop_back()
		if bn.name == "ArenaBackdropTrees":
			for bch in bn.get_children():
				if not (bch is MultiMeshInstance3D):
					continue
				var bmmi := bch as MultiMeshInstance3D
				var bmm: MultiMesh = bmmi.multimesh
				if bmm == null:
					continue
				var bl_xf: Transform3D = bmmi.get_meta("local_xf", Transform3D.IDENTITY) as Transform3D
				var bl_inv: Transform3D = bl_xf.affine_inverse()
				for idx in range(bmm.instance_count):
					var inst_xf: Transform3D = bmm.get_instance_transform(idx)
					if inst_xf.origin.y < -5000.0:
						continue
					var base_xf: Transform3D = inst_xf * bl_inv
					var wpt: Vector3 = bmmi.global_transform * base_xf.origin
					q_terr.from = Vector3(wpt.x, wpt.y + 120.0, wpt.z)
					q_terr.to = Vector3(wpt.x, wpt.y - 180.0, wpt.z)
					var hb: Dictionary = space.intersect_ray(q_terr)
					if not hb.is_empty():
						var local_hit_y: float = (bmmi.global_transform.affine_inverse() * (hb["position"] as Vector3)).y
						base_xf.origin.y = local_hit_y - 0.55
						bmm.set_instance_transform(idx, base_xf * bl_xf)
						grounded_cnt += 1
					else:
						bmm.set_instance_transform(idx, Transform3D(Basis.IDENTITY, Vector3(0.0, -99999.0, 0.0)))
		else:
			for c in bn.get_children():
				bstack.append(c)
	return grounded_cnt

func _conform_road_potholes(space: PhysicsDirectSpaceState3D) -> int:
	var infra_h: Node = current_root.find_child("ExtendedInfrastructure", true, false)
	if infra_h == null:
		return 0
	var q_road := PhysicsRayQueryParameters3D.new()
	q_road.collision_mask = LAYER_ROAD
	q_road.collide_with_areas = false
	q_road.collide_with_bodies = true
	var q_fb := PhysicsRayQueryParameters3D.new()
	q_fb.collision_mask = LAYER_ROAD | LAYER_TERRAIN
	q_fb.collide_with_areas = false
	q_fb.collide_with_bodies = true
	var q_terr := PhysicsRayQueryParameters3D.new()
	q_terr.collision_mask = LAYER_TERRAIN
	q_terr.collide_with_areas = false
	q_terr.collide_with_bodies = true
	var count: int = 0
	var stack: Array[Node] = [infra_h]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Node3D and bool((n as Node3D).get_meta("snap_bank_rock", false)):
			var br := n as Node3D
			var bp: Vector3 = br.global_position
			q_terr.from = Vector3(bp.x, bp.y + 40.0, bp.z)
			q_terr.to = Vector3(bp.x, bp.y - 60.0, bp.z)
			var hbr: Dictionary = space.intersect_ray(q_terr)
			if not hbr.is_empty():
				br.global_position.y = (hbr["position"] as Vector3).y - 0.30
			else:
				br.visible = false
		elif n is MeshInstance3D and (bool((n as MeshInstance3D).get_meta("is_road_pothole", false)) or bool((n as MeshInstance3D).get_meta("is_flowing_river", false))):
			var mi := n as MeshInstance3D
			var is_riv: bool = bool(mi.get_meta("is_flowing_river", false))
			var riv_off: float = float(mi.get_meta("river_y_off", 0.032))
			if mi.mesh != null and mi.mesh.get_surface_count() >= 1:
				var arrs: Array = mi.mesh.surface_get_arrays(0)
				if arrs.size() > Mesh.ARRAY_VERTEX:
					var verts: PackedVector3Array = (arrs[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
					var uvs: PackedVector2Array = (arrs[Mesh.ARRAY_TEX_UV] as PackedVector2Array) if arrs.size() > Mesh.ARRAY_TEX_UV else PackedVector2Array()
					var xf_w: Transform3D = mi.global_transform
					var xf_inv: Transform3D = xf_w.affine_inverse()
					for vi in range(verts.size()):
						var wp_v: Vector3 = xf_w * verts[vi]
						q_road.from = Vector3(wp_v.x, wp_v.y + 12.0, wp_v.z)
						q_road.to = Vector3(wp_v.x, wp_v.y - 12.0, wp_v.z)
						var h: Dictionary = space.intersect_ray(q_road)
						if h.is_empty():
							q_fb.from = q_road.from
							q_fb.to = q_road.to
							h = space.intersect_ray(q_fb)
						if not h.is_empty():
							var lift: float = riv_off
							if not is_riv:
								var uv_r: float = (uvs[vi] - Vector2(0.5, 0.5)).length() * 2.0 if vi < uvs.size() else 1.0
								lift = 0.015 if uv_r < 0.55 else 0.025
							var target_w := Vector3(wp_v.x, (h["position"] as Vector3).y + lift, wp_v.z)
							verts[vi] = xf_inv * target_w
					arrs[Mesh.ARRAY_VERTEX] = verts
					var new_m := ArrayMesh.new()
					new_m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrs)
					mi.mesh = new_m
					count += 1
		for ch in n.get_children():
			stack.append(ch)
	return count

func set_start_light_phase(phase: String) -> void:
	if current_root == null:
		return
	var tl: Node = current_root.find_child("StartTrafficLights", true, false)
	if tl == null:
		return
	var p_low: String = phase.to_lower()
	for ch in tl.get_children():
		if not (ch is MeshInstance3D):
			continue
		var nm: String = String(ch.name)
		var is_red: bool = nm.begins_with("RedLens_")
		var is_yel: bool = nm.begins_with("YellowLens_")
		var is_grn: bool = nm.begins_with("GreenLens_")
		if not (is_red or is_yel or is_grn):
			continue
		var mat := (ch as MeshInstance3D).material_override as StandardMaterial3D
		if mat == null:
			continue
		var on: bool = (is_red and p_low == "red") or (is_yel and p_low == "yellow") or (is_grn and p_low == "green")
		var base_c: Color = Color(0.95, 0.12, 0.12) if is_red else (Color(0.98, 0.80, 0.10) if is_yel else Color(0.10, 0.92, 0.28))
		mat.albedo_color = base_c if on else base_c.darkened(0.70)
		mat.emission_energy_multiplier = 4.2 if on else 0.15

func _build_checkpoint_gates(_space: PhysicsDirectSpaceState3D, q_terr: PhysicsRayQueryParameters3D, q_any: PhysicsRayQueryParameters3D) -> int:
	var old_cg := current_root.get_node_or_null("CheckpointGates")
	if old_cg != null:
		old_cg.queue_free()
	var wps: Array = current_track_data.get("waypoints", []) as Array
	if wps.size() < 30:
		return 0
	var fracs: PackedFloat32Array = get_checkpoint_fracs(current_map_id)
	var holder := Node3D.new()
	holder.name = "CheckpointGates"
	current_root.add_child(holder)

	var post_mat := StandardMaterial3D.new()
	post_mat.albedo_color = Color(0.16, 0.19, 0.23)
	post_mat.metallic = 0.86
	post_mat.roughness = 0.22
	post_mat.clearcoat_enabled = true
	post_mat.clearcoat = 0.85

	var strip_mat := StandardMaterial3D.new()
	strip_mat.albedo_color = Color(0.0, 0.90, 1.0)
	strip_mat.metallic = 0.65
	strip_mat.roughness = 0.14
	strip_mat.emission_enabled = true
	strip_mat.emission = _map_accent_color
	strip_mat.emission_energy_multiplier = 1.65

	var post_mesh := CylinderMesh.new()
	post_mesh.top_radius = 0.14; post_mesh.bottom_radius = 0.18; post_mesh.height = 5.6; post_mesh.radial_segments = 10
	var strip_mesh := BoxMesh.new()
	strip_mesh.size = Vector3(0.30, 0.16, 0.30)

	var built: int = 0
	var cp_records: Array = []
	var space_g: PhysicsDirectSpaceState3D = _space
	var pylon_col_shape := CylinderShape3D.new()
	pylon_col_shape.radius = 0.20
	pylon_col_shape.height = 5.6
	var reserved_wps: Array = current_track_data.get("_reserved_feature_wps", []) as Array
	var last_cp_wi: int = -999
	for ci in range(fracs.size()):
		var target_wi: int = clampi(int(round(fracs[ci] * float(wps.size() - 1))), 16, wps.size() - 16)
		var wi: int = target_wi
		var found_clean: bool = false
		for off_c in range(0, 26):
			for sgn_c in [1, -1]:
				var cand_wi: int = clampi(target_wi + off_c * sgn_c, 16, wps.size() - 16)
				if cand_wi <= last_cp_wi + 18:
					continue
				var blocked_cp: bool = false
				for rv in reserved_wps:
					if rv is Dictionary:
						var rd: Dictionary = rv as Dictionary
						var ra: int = int(rd.get("wi_a", -999))
						var rb: int = int(rd.get("wi_b", -999))
						var rpre: int = int(rd.get("pre", 8))
						var rpost: int = int(rd.get("post", 8))
						if cand_wi >= (ra - rpre) and cand_wi <= (rb + rpost):
							blocked_cp = true
							break
				if not blocked_cp:
					wi = cand_wi
					found_clean = true
					break
			if found_clean:
				break
		last_cp_wi = wi
		reserved_wps.append({"kind": "cp", "wi_a": wi, "wi_b": wi, "pre": 6, "post": 6})
		var pose: Dictionary = get_waypoint_pose(wi)
		var p: Vector3 = pose["pos"] as Vector3
		var fwd: Vector3 = pose.get("fwd", Vector3.FORWARD) as Vector3
		fwd.y = 0.0
		fwd = fwd.normalized() if fwd.length_squared() > 0.001 else Vector3.FORWARD
		var rgt: Vector3 = fwd.cross(Vector3.UP).normalized()
		var hw: float = float(pose.get("width_m", 7.0)) * 0.5
		var gate_half_w: float = hw + 1.05
		var g_basis := Basis(rgt, Vector3.UP, -fwd)
		var gate_n := Node3D.new()
		gate_n.name = "CPGate_%02d" % (ci + 1)
		holder.add_child(gate_n)

		var max_py: float = p.y
		for s_side in [-1.0, 1.0]:
			var pp: Vector3 = p + rgt * (float(s_side) * gate_half_w)
			q_any.from = Vector3(pp.x, p.y + 18.0, pp.z)
			q_any.to = Vector3(pp.x, p.y - 24.0, pp.z)
			var h_p: Dictionary = space_g.intersect_ray(q_any)
			var py: float = (h_p["position"] as Vector3).y if not h_p.is_empty() else p.y
			max_py = maxf(max_py, py)
			var pmi := MeshInstance3D.new()
			pmi.mesh = post_mesh
			pmi.material_override = post_mat
			pmi.position = Vector3(pp.x, py + 2.55, pp.z)
			pmi.visibility_range_end = 360.0
			pmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			gate_n.add_child(pmi)
			# Exact physical pylon collider on LAYER_OBSTACLES (outside road edge!)
			var psb := StaticBody3D.new()
			psb.collision_layer = LAYER_OBSTACLES
			psb.collision_mask = 0
			psb.set_meta("obstacle_kind", "prop")
			var pcs := CollisionShape3D.new()
			pcs.shape = pylon_col_shape
			pcs.position = Vector3(pp.x, py + 2.55, pp.z)
			psb.add_child(pcs)
			gate_n.add_child(psb)
			# Small reflective beacon cap at top of each checkpoint pylon
			var smi := MeshInstance3D.new()
			smi.mesh = strip_mesh
			smi.material_override = strip_mat
			smi.position = Vector3(pp.x, py + 5.38, pp.z)
			smi.visibility_range_end = 360.0
			smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			gate_n.add_child(smi)

		# High-clearance overhead reflective crossbar banner (5.38 m above road -> zero hit!)
		var bar_mi := MeshInstance3D.new()
		var bar_bm := BoxMesh.new()
		bar_bm.size = Vector3(gate_half_w * 2.0 + 0.35, 0.32, 0.24)
		bar_mi.mesh = bar_bm
		bar_mi.material_override = strip_mat
		bar_mi.transform = Transform3D(g_basis, Vector3(p.x, max_py + 5.38, p.z))
		bar_mi.visibility_range_end = 360.0
		bar_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gate_n.add_child(bar_mi)

		# Crisp overhead checkpoint number sign (CP 01 .. CP 15)
		var cp_lbl := Label3D.new()
		cp_lbl.text = "CP %02d" % (ci + 1)
		cp_lbl.font_size = 72
		cp_lbl.pixel_size = 0.012
		cp_lbl.modulate = Color("#DFFF00")
		cp_lbl.outline_size = 14
		cp_lbl.outline_modulate = Color(0.04, 0.06, 0.10)
		cp_lbl.shaded = false
		cp_lbl.transform = Transform3D(Basis(-rgt, Vector3.UP, fwd), Vector3(p.x, max_py + 5.95, p.z))
		cp_lbl.visibility_range_end = 220.0
		gate_n.add_child(cp_lbl)

		cp_records.append({
			"index": ci + 1,
			"wp_idx": wi,
			"frac": float(wi) / float(maxi(1, wps.size() - 1)),
			"pos": p,
			"fwd": fwd,
			"rgt": rgt,
			"half_w": gate_half_w,
		})
		built += 1
	current_track_data["_reserved_feature_wps"] = reserved_wps
	current_track_data["_checkpoint_gates"] = cp_records
	return built

func _sanitize_all_world_objects(space: PhysicsDirectSpaceState3D, q_terr: PhysicsRayQueryParameters3D) -> Dictionary:
	# Authoritative post-Jolt sanitizer:
	# 1. Raycasts LAYER_ROAD directly under every tree/rock/wall/shrub/prop (center + ring for solids)
	#    and PRUNES any object intruding onto the drivable road surface (and its impostor!).
	# 2. Raycasts LAYER_TERRAIN under every surviving object across Trees/Shrubs/Rocks/Walls/
	#    TrackEdgeUnderstory/Extended22kmCanyon and SNAPS any floating object (>0.12m) solidly into terrain!
	var q_road := PhysicsRayQueryParameters3D.new()
	q_road.collision_mask = LAYER_ROAD
	q_road.collide_with_areas = false
	q_road.collide_with_bodies = true
	q_road.hit_from_inside = true
	var zero_xf := Transform3D(Basis.IDENTITY.scaled(Vector3(0.0001, 0.0001, 0.0001)), Vector3(0.0, -99999.0, 0.0))
	var pruned_road: int = 0
	var snapped_float: int = 0

	var is_on_road := func(wx: float, wy: float, wz: float, check_rad: float) -> bool:
		var offs: Array = [Vector2(0.0, 0.0)]
		if check_rad > 0.2:
			offs.append(Vector2(check_rad, 0.0))
			offs.append(Vector2(-check_rad, 0.0))
			offs.append(Vector2(0.0, check_rad))
			offs.append(Vector2(0.0, -check_rad))
		for ov in offs:
			var o: Vector2 = ov as Vector2
			q_road.from = Vector3(wx + o.x, wy + 18.0, wz + o.y)
			q_road.to = Vector3(wx + o.x, wy - 18.0, wz + o.y)
			var hr: Dictionary = space.intersect_ray(q_road)
			if not hr.is_empty():
				var hy: float = (hr["position"] as Vector3).y
				if absf(hy - wy) < 12.0:
					return true
		return false

	# Helper to sanitize any MultiMeshInstance3D array holder
	var sanitize_mmi := func(mmi: MultiMeshInstance3D, imp_node: MultiMeshInstance3D, check_rad: float, y_sink: float) -> void:
		var mm: MultiMesh = mmi.multimesh
		if mm == null or bool(mmi.get_meta("is_impostor", false)):
			return
		var imp_mm: MultiMesh = imp_node.multimesh if imp_node != null else null
		var l_xf: Transform3D = mmi.get_meta("local_xf", Transform3D.IDENTITY) as Transform3D
		var l_inv: Transform3D = l_xf.affine_inverse()
		var gt: Transform3D = mmi.global_transform
		var gt_inv: Transform3D = gt.affine_inverse()
		for idx in range(mm.instance_count):
			var inst_xf: Transform3D = _get_mm_xf(mmi, idx)
			if inst_xf.origin.y < -5000.0:
				continue
			var base_xf: Transform3D = inst_xf * l_inv
			var w_pt: Vector3 = gt * base_xf.origin
			if bool(is_on_road.call(w_pt.x, w_pt.y, w_pt.z, check_rad)):
				_set_mm_xf(mmi, idx, zero_xf)
				if imp_mm != null and idx < imp_mm.instance_count:
					_set_mm_xf(imp_node, idx, zero_xf)
				pruned_road += 1
				continue
			q_terr.from = Vector3(w_pt.x, w_pt.y + 45.0, w_pt.z)
			q_terr.to = Vector3(w_pt.x, w_pt.y - 80.0, w_pt.z)
			var ht: Dictionary = space.intersect_ray(q_terr)
			if ht.is_empty():
				_set_mm_xf(mmi, idx, zero_xf)
				if imp_mm != null and idx < imp_mm.instance_count:
					_set_mm_xf(imp_node, idx, zero_xf)
				pruned_road += 1
				continue
			var ty: float = (ht["position"] as Vector3).y
			if (w_pt.y - ty) > 0.12:
				var snapped_w := Vector3(w_pt.x, ty + y_sink, w_pt.z)
				base_xf.origin = gt_inv * snapped_w
				_set_mm_xf(mmi, idx, base_xf * l_xf)
				if imp_mm != null and idx < imp_mm.instance_count:
					var ixf: Transform3D = _get_mm_xf(imp_node, idx)
					ixf.origin = base_xf.origin
					_set_mm_xf(imp_node, idx, ixf)
				snapped_float += 1

	for hnm in ["Trees_ChunkedMM", "Shrubs_ChunkedMM", "Rocks_ChunkedMM", "Walls_ChunkedMM", "TrackEdgeUnderstory"]:
		var h: Node = current_root.get_node_or_null(hnm)
		if h == null:
			continue
		for ch in h.get_children():
			if ch is MultiMeshInstance3D and not bool(ch.get_meta("is_impostor", false)):
				var mmi := ch as MultiMeshInstance3D
				var imp_p := (mmi.get_meta("impostor_node") as MultiMeshInstance3D) if mmi.has_meta("impostor_node") else null
				var rad_c: float = 0.0 if (hnm == "Shrubs_ChunkedMM" or mmi.name.to_lower().contains("grass")) else (1.4 if hnm == "Trees_ChunkedMM" else 1.1)
				var sink_c: float = -0.55 if (hnm == "Trees_ChunkedMM" or String(mmi.get_meta("edge_kind", "")) == "tree") else (-0.42 if hnm == "Rocks_ChunkedMM" else -0.22)
				sanitize_mmi.call(mmi, imp_p, rad_c, sink_c)

	var ext_h := current_root.get_node_or_null("Extended22kmCanyon")
	if ext_h != null:
		for c_node in ext_h.get_children():
			var et_mmi := c_node.get_node_or_null("ExtTreesMM") as MultiMeshInstance3D
			var imp_mmi := c_node.get_node_or_null("ExtTreesImpostorMM") as MultiMeshInstance3D
			if et_mmi != null:
				sanitize_mmi.call(et_mmi, imp_mmi, 1.4, -0.58)
			for ch in c_node.get_children():
				if ch is MultiMeshInstance3D and (ch.name.begins_with("ExtShrubsMM_") or ch.name.begins_with("ExtClutterMM_") or ch.name == "VergeGrassMM"):
					sanitize_mmi.call(ch as MultiMeshInstance3D, null, 0.9 if ch.name.begins_with("ExtClutterMM_") else 0.0, -0.25)

	# Also sync standalone Architecture / Chairlifts / RiverBankRock_* against LAYER_ROAD
	for s_hnm in ["Architecture", "Chairlifts"]:
		var sh: Node = current_root.get_node_or_null(s_hnm)
		if sh == null:
			continue
		for sn in sh.get_children():
			if sn is Node3D and (sn as Node3D).visible and not sn.name.begins_with("FoundationPlinth"):
				var sp: Vector3 = (sn as Node3D).global_position
				if bool(is_on_road.call(sp.x, sp.y, sp.z, 2.5)):
					(sn as Node3D).visible = false
					pruned_road += 1
	return {"pruned_road": pruned_road, "snapped_float": snapped_float}

func _rebuild_synced_tree_colliders() -> int:
	# Rebuilds TreeColliders 1-to-1 directly from surviving, ground-snapped, road-cleared
	# Trees_ChunkedMM (within 40m of road) so ZERO visible trackside trees are ghosts!
	var old_tc := current_root.get_node_or_null("TreeColliders")
	if old_tc != null:
		old_tc.queue_free()
	var t_holder := Node3D.new()
	t_holder.name = "TreeColliders"
	current_root.add_child(t_holder)
	var trees_h: Node = current_root.get_node_or_null("Trees_ChunkedMM")
	if trees_h == null:
		return 0
	var count: int = 0
	var buckets: Dictionary = {}
	var half_b_t: float = current_map_bounds_half
	var csize_t: float = maxf(1.0, (half_b_t * 2.0) / 8.0)
	for ch in trees_h.get_children():
		if not (ch is MultiMeshInstance3D) or bool(ch.get_meta("is_impostor", false)):
			continue
		var mmi := ch as MultiMeshInstance3D
		if int(mmi.get_meta("submesh_idx", -1)) != 0 or mmi.multimesh == null:
			continue
		var l_inv: Transform3D = (mmi.get_meta("local_xf", Transform3D.IDENTITY) as Transform3D).affine_inverse()
		var mm: MultiMesh = mmi.multimesh
		for idx in range(mm.instance_count):
			var xf: Transform3D = _get_mm_xf(mmi, idx)
			if xf.origin.y < -5000.0:
				continue
			var b_xf: Transform3D = xf * l_inv
			var w_pt: Vector3 = mmi.position + b_xf.origin
			if not _is_within_wp_distance_xz(w_pt, 95.0):
				continue
			var sc_m: float = maxf(0.4, maxf(b_xf.basis.get_scale().x, b_xf.basis.get_scale().z))
			var cx_t: int = clampi(int((w_pt.x + half_b_t) / csize_t), 0, 7)
			var cz_t: int = clampi(int((w_pt.z + half_b_t) / csize_t), 0, 7)
			var ckey: String = "%d_%d" % [cx_t, cz_t]
			var chunk_sb: StaticBody3D
			if buckets.has(ckey):
				chunk_sb = buckets[ckey] as StaticBody3D
			else:
				chunk_sb = StaticBody3D.new()
				chunk_sb.name = "TreeChunk_%s" % ckey
				chunk_sb.collision_layer = LAYER_OBSTACLES
				chunk_sb.collision_mask = 0
				chunk_sb.set_meta("obstacle_kind", "tree")
				t_holder.add_child(chunk_sb)
				buckets[ckey] = chunk_sb
			var cs := CollisionShape3D.new()
			var cyl := CylinderShape3D.new()
			cyl.radius = clampf(0.26 * sc_m, 0.20, 0.56)
			cyl.height = 8.5 * sc_m
			cs.shape = cyl
			cs.position = Vector3(w_pt.x, w_pt.y + 4.0 * sc_m, w_pt.z)
			chunk_sb.add_child(cs)
			count += 1
	return count

func _build_track_edge_colliders(space: PhysicsDirectSpaceState3D, q_terr: PhysicsRayQueryParameters3D) -> int:
	var old_tc := current_root.get_node_or_null("TrackEdgeTreeColliders")
	if old_tc != null:
		old_tc.queue_free()
	var old_rc := current_root.get_node_or_null("TrackEdgeRockColliders")
	if old_rc != null:
		old_rc.queue_free()
	var old_pr := current_root.get_node_or_null("TrackEdgePropColliders")
	if old_pr != null:
		old_pr.queue_free()
	var edge_h: Node = current_root.get_node_or_null("TrackEdgeUnderstory")
	if edge_h == null:
		return 0
	var tc_root := Node3D.new()
	tc_root.name = "TrackEdgeTreeColliders"
	current_root.add_child(tc_root)
	var tc_buckets: Dictionary = {}

	var rc_root := Node3D.new()
	rc_root.name = "TrackEdgeRockColliders"
	current_root.add_child(rc_root)
	var rc_buckets: Dictionary = {}

	var pr_root := Node3D.new()
	pr_root.name = "TrackEdgePropColliders"
	current_root.add_child(pr_root)
	var pr_buckets: Dictionary = {}

	var half_b_e: float = current_map_bounds_half
	var csize_e: float = maxf(1.0, (half_b_e * 2.0) / 8.0)
	var get_ebucket := func(root_n: Node3D, bdict: Dictionary, kind_s: String, wx: float, wz: float) -> StaticBody3D:
		var cx_e: int = clampi(int((wx + half_b_e) / csize_e), 0, 7)
		var cz_e: int = clampi(int((wz + half_b_e) / csize_e), 0, 7)
		var ck_e: String = "%d_%d" % [cx_e, cz_e]
		if bdict.has(ck_e):
			return bdict[ck_e] as StaticBody3D
		var sb_e := StaticBody3D.new()
		sb_e.name = "%s_%s" % [kind_s, ck_e]
		sb_e.collision_layer = LAYER_OBSTACLES
		sb_e.collision_mask = 0
		sb_e.set_meta("obstacle_kind", kind_s)
		root_n.add_child(sb_e)
		bdict[ck_e] = sb_e
		return sb_e

	var count: int = 0
	for ch in edge_h.get_children():
		if not (ch is MultiMeshInstance3D):
			continue
		var mmi := ch as MultiMeshInstance3D
		if bool(mmi.get_meta("is_impostor", false)) or mmi.multimesh == null:
			continue
		if int(mmi.get_meta("edge_sm_idx", 0)) != 0:
			continue
		var ek: String = String(mmi.get_meta("edge_kind", ""))
		var lnm: String = mmi.name.to_lower()
		var is_tree_c: bool = (ek == "tree") or lnm.contains("tree") or lnm.contains("pine") or lnm.contains("conifer") or lnm.contains("beech") or lnm.contains("larch") or lnm.contains("spruce") or lnm.contains("cedar") or lnm.contains("oak") or lnm.contains("birch")
		var is_rock_c: bool = (ek == "rock") or lnm.contains("boulder") or lnm.contains("coast_land_rocks")
		var is_prop_c: bool = lnm.contains("wooden_crate") or lnm.contains("barrel") or lnm.contains("fallenlogs")
		if not is_tree_c and not is_rock_c and not is_prop_c:
			continue
		var l_inv: Transform3D = (mmi.get_meta("local_xf", Transform3D.IDENTITY) as Transform3D).affine_inverse()
		var gt_e: Transform3D = mmi.global_transform
		var mm: MultiMesh = mmi.multimesh
		for idx in range(mm.instance_count):
			var xf_i: Transform3D = _get_mm_xf(mmi, idx)
			if xf_i.origin.y < -5000.0:
				continue
			var b_xf: Transform3D = xf_i * l_inv
			var w_pt: Vector3 = gt_e * b_xf.origin
			# _sanitize_all_world_objects() already raycast-pruned every on-road instance,
			# so give ALL surviving trackside trees, rocks & props 1-to-1 Jolt colliders!
			var sc_v: Vector3 = b_xf.basis.get_scale()
			var sc_m: float = maxf(0.4, maxf(sc_v.x, sc_v.z))
			if is_tree_c:
				var cs := CollisionShape3D.new()
				var cyl := CylinderShape3D.new()
				cyl.radius = clampf(0.28 * sc_m, 0.22, 0.56)
				cyl.height = 8.0 * sc_m
				cs.shape = cyl
				cs.position = Vector3(w_pt.x, w_pt.y + 4.0 * sc_m, w_pt.z)
				(get_ebucket.call(tc_root, tc_buckets, "tree", w_pt.x, w_pt.z) as StaticBody3D).add_child(cs)
				count += 1
			elif is_rock_c:
				var cs_r := CollisionShape3D.new()
				var raabb: AABB = mm.mesh.get_aabb() if mm.mesh != null else AABB(Vector3(-0.7, 0.0, -0.7), Vector3(1.4, 1.0, 1.4))
				var rsz: Vector3 = raabb.size * sc_v.abs()
				rsz.x = clampf(rsz.x, 0.7, 4.5)
				rsz.y = clampf(rsz.y, 0.6, 3.8)
				rsz.z = clampf(rsz.z, 0.7, 4.5)
				var rbox := BoxShape3D.new()
				rbox.size = rsz
				cs_r.shape = rbox
				var rc_off: Vector3 = raabb.get_center() * sc_v.abs()
				cs_r.position = Vector3(w_pt.x, w_pt.y + rc_off.y, w_pt.z)
				cs_r.basis = Basis(Vector3.UP, b_xf.basis.get_euler().y)
				(get_ebucket.call(rc_root, rc_buckets, "rock", w_pt.x, w_pt.z) as StaticBody3D).add_child(cs_r)
				count += 1
			elif is_prop_c:
				var cs_p := CollisionShape3D.new()
				var paabb: AABB = mm.mesh.get_aabb() if mm.mesh != null else AABB(Vector3(-0.4, 0.0, -0.4), Vector3(0.8, 0.9, 0.8))
				var psz: Vector3 = paabb.size * sc_v.abs()
				psz.x = clampf(psz.x, 0.45, 4.5)
				psz.y = clampf(psz.y, 0.45, 3.2)
				psz.z = clampf(psz.z, 0.45, 4.5)
				var pbox := BoxShape3D.new()
				pbox.size = psz
				cs_p.shape = pbox
				var pc_off: Vector3 = paabb.get_center() * sc_v.abs()
				cs_p.position = Vector3(w_pt.x, w_pt.y + pc_off.y, w_pt.z)
				cs_p.basis = Basis(Vector3.UP, b_xf.basis.get_euler().y)
				(get_ebucket.call(pr_root, pr_buckets, "prop", w_pt.x, w_pt.z) as StaticBody3D).add_child(cs_p)
				count += 1
	return count

func _add_trimesh_collision(mi: MeshInstance3D, layer_mask: int) -> void:
	if mi.mesh == null:
		return
	var sb := StaticBody3D.new()
	sb.name = mi.name + "_Col"
	sb.collision_layer = layer_mask
	sb.collision_mask = 0
	var cs := CollisionShape3D.new()
	var shape: ConcavePolygonShape3D = mi.mesh.create_trimesh_shape()
	if shape != null:
		shape.backface_collision = true
	cs.shape = shape
	sb.add_child(cs)
	mi.add_child(sb)

func _add_collision_recursive(node: Node, layer_mask: int) -> void:
	if node is MeshInstance3D:
		_add_trimesh_collision(node as MeshInstance3D, layer_mask)
	for ch in node.get_children():
		_add_collision_recursive(ch, layer_mask)

func _set_visibility_range_recursive(node: Node, range_end: float) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).visibility_range_end = range_end
	for ch in node.get_children():
		_set_visibility_range_recursive(ch, range_end)

func _get_asset_rad_xz(res_p: String) -> float:
	if res_p.is_empty():
		return 1.0
	if _asset_rad_cache.has(res_p):
		return float(_asset_rad_cache[res_p])
	var ps: PackedScene = _load_scene(res_p)
	if ps == null:
		_asset_rad_cache[res_p] = 1.0
		return 1.0
	var tmp: Node = ps.instantiate()
	var sms: Array = []
	_collect_meshes_with_local_xform(tmp, Transform3D.IDENTITY, sms)
	tmp.free()
	var max_r: float = 0.5
	for sm_v in sms:
		var sm: Dictionary = sm_v as Dictionary
		var m: Mesh = sm["mesh"] as Mesh
		var xf: Transform3D = sm["xf"] as Transform3D
		if m == null:
			continue
		var a: AABB = m.get_aabb()
		for cx_i in range(2):
			for cy_i in range(2):
				for cz_i in range(2):
					var pt_c: Vector3 = xf * Vector3(
						a.position.x + a.size.x * float(cx_i),
						a.position.y + a.size.y * float(cy_i),
						a.position.z + a.size.z * float(cz_i)
					)
					max_r = maxf(max_r, Vector2(pt_c.x, pt_c.z).length())
	_asset_rad_cache[res_p] = max_r
	return max_r

func _collect_meshes_with_local_xform(node: Node, parent_xf: Transform3D, out_list: Array) -> void:
	var cur_xf: Transform3D = parent_xf
	if node is Node3D:
		cur_xf = parent_xf * (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		out_list.append({"mesh": (node as MeshInstance3D).mesh, "xf": cur_xf})
	for ch in node.get_children():
		_collect_meshes_with_local_xform(ch, cur_xf, out_list)

func _asset_to_res(raw_path: String) -> String:
	var clean: String = raw_path.replace("\\", "/")
	var fn: String = clean.get_file()
	if fn.is_empty():
		return ""
	if clean.contains("Vegetation"):
		return "res://assets/environment/vegetation/" + fn
	if clean.contains("Rocks"):
		return "res://assets/environment/rocks/" + fn
	if clean.contains("Architecture"):
		return "res://assets/environment/architecture/" + fn
	if clean.contains("Bridges"):
		return "res://assets/props/bridges/" + fn
	if clean.contains("Obstacles"):
		return "res://assets/props/obstacles/" + fn
	if clean.contains("TrackObjects"):
		return "res://assets/props/track_objects/" + fn
	return ""

func _is_within_wp_distance_xz(pos: Vector3, max_dist: float) -> bool:
	var d2_max: float = max_dist * max_dist
	for wp_p in _wp_positions_godot:
		var dx: float = pos.x - wp_p.x
		var dz: float = pos.z - wp_p.z
		if (dx * dx + dz * dz) <= d2_max:
			return true
	return false

func _place_bridge_and_props(entry: Dictionary) -> void:
	var wps: Array = current_track_data.get("waypoints", []) as Array
	if wps.is_empty():
		return

	var tree_recs: Array = []
	var shrub_recs: Array = []
	var rock_recs: Array = []
	var wall_recs: Array = []
	var barrier_recs: Array = []
	var ramp_recs: Array = []
	var arch_recs: Array = []
	var chairlift_recs: Array = []
	var start_gate_recs: Array = []
	var finish_arch_recs: Array = []
	var bridge_recs: Array = []

	var placements: Array = current_track_data.get("placements", []) as Array
	for rec_v in placements:
		var rec: Dictionary = rec_v as Dictionary
		var cat: String = String(rec.get("category", ""))
		match cat:
			"tree": tree_recs.append(rec)
			"shrub": shrub_recs.append(rec)
			"rock": rock_recs.append(rec)
			"wall": wall_recs.append(rec)
			"barrier": barrier_recs.append(rec)
			"ramp": ramp_recs.append(rec)
			"architecture": arch_recs.append(rec)
			"chairlift": chairlift_recs.append(rec)
			"start_gate": start_gate_recs.append(rec)
			"finish_arch": finish_arch_recs.append(rec)
			"bridge": bridge_recs.append(rec)

	# 1. Flush regional bridge with solid Road collision (rot_z aligns local +Z to track tangent)
	var b_idx: int = clampi(int(current_track_data.get("bridge_idx", 0)), 0, wps.size() - 1)
	var b_scene: PackedScene = _load_scene(String(entry.get("bridge_res", "")))
	var bridge_count: int = 0
	if b_scene != null:
		var b_inst := b_scene.instantiate() as Node3D
		var wp: Dictionary = wps[b_idx] as Dictionary
		var t_pos: Vector3 = TGU.blender_to_godot(wp["pos"] as Array)
		var fwd: Vector3 = TGU.blender_to_godot(wp.get("tan", [0, -1]) as Array)
		fwd.y = 0.0
		if fwd.length() < 0.01:
			fwd = Vector3.FORWARD
		fwd = fwd.normalized()
		var bridge_yaw: float = atan2(fwd.x, fwd.z)
		if not bridge_recs.is_empty():
			var b_rec: Dictionary = bridge_recs[0] as Dictionary
			bridge_yaw = float(b_rec.get("rot_z", bridge_yaw))
		var bp_prev: Vector3 = TGU.blender_to_godot((wps[maxi(0, b_idx - 2)] as Dictionary)["pos"] as Array)
		var bp_next: Vector3 = TGU.blender_to_godot((wps[mini(wps.size() - 1, b_idx + 2)] as Dictionary)["pos"] as Array)
		var b_seg: Vector3 = bp_next - bp_prev
		var b_hlen: float = maxf(0.1, Vector2(b_seg.x, b_seg.z).length())
		var b_pitch: float = clampf(-atan2(b_seg.y, b_hlen), -0.45, 0.45)
		var road_w_b: float = float(wp.get("width_m", 6.0))
		var br_res_s: String = String(entry.get("bridge_res", ""))
		var is_bam_b: bool = br_res_s.contains("BambooSuspension")
		var is_st_b: bool = br_res_s.contains("StonePackhorse")
		var nat_w_b: float = 4.2 if is_bam_b else (3.8 if is_st_b else 4.8)
		var nat_len_b: float = 16.36 if is_bam_b else (14.06 if is_st_b else 18.4)
		var sc_xb: float = clampf((road_w_b + 1.6) / nat_w_b, 1.30, 2.65)
		var sc_yb: float = 1.48 if is_bam_b else 1.15
		b_inst.name = "RegionalBridge"
		b_inst.position = t_pos + Vector3(0.0, 0.02, 0.0)
		b_inst.basis = Basis(Vector3.UP, bridge_yaw) * Basis(Vector3.RIGHT, b_pitch)
		b_inst.scale = Vector3(sc_xb, sc_yb, 1.0)
		# Visual bridge only — unscaled rail holder owns deck-only LAYER_ROAD span + side rails!
		var b_rail_holder := Node3D.new()
		b_rail_holder.name = "RegionalBridgeRails"
		b_rail_holder.set_meta("is_reg_bridge_rig", true)
		b_rail_holder.position = t_pos + Vector3(0.0, 0.02, 0.0)
		b_rail_holder.basis = Basis(Vector3.UP, bridge_yaw) * Basis(Vector3.RIGHT, b_pitch)
		b_inst.set_meta("bridge_wi", b_idx)
		b_inst.set_meta("bridge_len_z", nat_len_b)
		b_inst.set_meta("bridge_road_w", road_w_b)
		b_inst.set_meta("is_stone_bridge", is_st_b)
		b_inst.set_meta("rail_holder", b_rail_holder)
		var b_deck_sb := StaticBody3D.new()
		b_deck_sb.name = "RegBridgeDeckRoadCol"
		b_deck_sb.collision_layer = LAYER_ROAD
		b_deck_sb.collision_mask = 0
		var b_deck_cs := CollisionShape3D.new()
		b_deck_cs.name = "RegDeckCenterCol"
		var b_deck_box := BoxShape3D.new()
		b_deck_box.size = Vector3(road_w_b + 1.8, 0.30, nat_len_b + 8.0)
		b_deck_cs.shape = b_deck_box
		b_deck_cs.position = Vector3(0.0, -0.13, 0.0)
		b_deck_sb.add_child(b_deck_cs)
		for bw_sgn in [-1.0, 1.0]:
			var bw_cs := CollisionShape3D.new()
			bw_cs.name = "RegDeckWedge_Neg" if bw_sgn < 0.0 else "RegDeckWedge_Pos"
			var w_box := BoxShape3D.new()
			w_box.size = Vector3(road_w_b + 1.8, 0.28, 4.2)
			bw_cs.shape = w_box
			bw_cs.position = Vector3(0.0, -0.18, float(bw_sgn) * (nat_len_b * 0.5 + 3.10))
			bw_cs.basis = Basis(Vector3.RIGHT, float(bw_sgn) * 0.030)
			b_deck_sb.add_child(bw_cs)
		b_rail_holder.add_child(b_deck_sb)
		for rb_sgn in [-1.0, 1.0]:
			var rsb_b := StaticBody3D.new()
			rsb_b.name = "RegBridgeRail_%s" % ("L" if rb_sgn < 0.0 else "R")
			rsb_b.collision_layer = LAYER_OBSTACLES
			rsb_b.collision_mask = 0
			rsb_b.set_meta("guardrail_type", "hard")
			rsb_b.set_meta("obstacle_kind", "hard_rail")
			rsb_b.position = Vector3(float(rb_sgn) * (road_w_b * 0.5 + 0.65), 0.85, 0.0)
			var rcs_b := CollisionShape3D.new()
			var rbox_b := BoxShape3D.new()
			rbox_b.size = Vector3(0.55, 1.5, nat_len_b)
			rcs_b.shape = rbox_b
			rsb_b.add_child(rcs_b)
			b_rail_holder.add_child(rsb_b)
		current_root.add_child(b_rail_holder)
		# Forward+ bridge entry emissive lanterns, warm fill light & misty god-ray FogVolume
		var b_led_mat := StandardMaterial3D.new()
		b_led_mat.albedo_color = Color(1.0, 0.90, 0.72)
		b_led_mat.emission_enabled = true
		b_led_mat.emission = Color(1.0, 0.88, 0.65)
		b_led_mat.emission_energy_multiplier = 3.2
		var b_post_mat := StandardMaterial3D.new()
		b_post_mat.albedo_color = Color(0.16, 0.17, 0.19)
		b_post_mat.metallic = 0.65
		b_post_mat.roughness = 0.42
		var b_post_mesh := CylinderMesh.new()
		b_post_mesh.top_radius = 0.06
		b_post_mesh.bottom_radius = 0.08
		b_post_mesh.height = 2.6
		var b_lamp_mesh := BoxMesh.new()
		b_lamp_mesh.size = Vector3(0.28, 0.22, 0.28)
		var b_post_x: float = road_w_b * 0.5 + 0.85
		for b_side in [-b_post_x, b_post_x]:
			var bp_mi := MeshInstance3D.new()
			bp_mi.mesh = b_post_mesh
			bp_mi.material_override = b_post_mat
			bp_mi.position = Vector3(float(b_side), 1.3, -4.5)
			bp_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			b_rail_holder.add_child(bp_mi)
			var bl_mi := MeshInstance3D.new()
			bl_mi.mesh = b_lamp_mesh
			bl_mi.material_override = b_led_mat
			bl_mi.position = Vector3(float(b_side), 2.68, -4.5)
			bl_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			b_rail_holder.add_child(bl_mi)
		var br_omni := OmniLight3D.new()
		br_omni.name = "BridgeWarmLight"
		br_omni.position = Vector3(0.0, 3.2, 0.0)
		br_omni.omni_range = 16.0
		br_omni.light_energy = 2.0
		br_omni.light_color = Color(1.0, 0.90, 0.72)
		br_omni.light_volumetric_fog_energy = 2.0
		br_omni.shadow_enabled = false
		br_omni.distance_fade_enabled = true
		br_omni.distance_fade_begin = 45.0
		br_omni.distance_fade_length = 15.0
		b_rail_holder.add_child(br_omni)
		var br_beam := MeshInstance3D.new()
		br_beam.name = "Bridge_GodRayBeam"
		var bcm := CylinderMesh.new()
		bcm.top_radius = 1.2
		bcm.bottom_radius = 4.2
		bcm.height = 5.0
		bcm.radial_segments = 14
		bcm.rings = 1
		bcm.cap_top = false
		bcm.cap_bottom = false
		br_beam.mesh = bcm
		br_beam.position = Vector3(0.0, 2.3, 0.0)
		br_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var b_sh := load("res://shaders/light_beam_godray.gdshader") as Shader
		if b_sh != null:
			var bsm := ShaderMaterial.new()
			bsm.shader = b_sh
			bsm.set_shader_parameter("beam_color", Color(1.0, 0.92, 0.78))
			bsm.set_shader_parameter("beam_opacity", 0.075)
			br_beam.material_override = bsm
		b_inst.add_child(br_beam)
		if RenderingServer.get_current_rendering_method() == "forward_plus":
			var br_fv := FogVolume.new()
			br_fv.name = "BridgeGodRayFog"
			br_fv.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
			br_fv.size = Vector3(9.0, 5.0, 14.0)
			br_fv.position = Vector3(0.0, 2.2, 0.0)
			var br_fm := FogMaterial.new()
			br_fm.density = 0.016
			br_fm.albedo = Color(0.92, 0.94, 0.97)
			br_fm.edge_fade = 0.85
			br_fv.material = br_fm
			b_inst.add_child(br_fv)
		current_root.add_child(b_inst)
		bridge_count = 1

	# 2. Super High Vegetation chunked MultiMeshInstance3D scatter (8x8 Trees LOD0 3D / LOD1 Impostors to 680m+)
	_last_max_tree_h = 0.0
	var trees_spawned: int = _spawn_chunked_multimesh_group("Trees", tree_recs, 2100, 195.0, true, 10)
	var shrubs_spawned: int = _spawn_chunked_multimesh_group("Shrubs", shrub_recs, 720, 115.0, false, 8)
	var rocks_spawned: int = _spawn_chunked_multimesh_group("Rocks", rock_recs, 240, 220.0, false, 5, -0.45)
	var walls_spawned: int = _spawn_chunked_multimesh_group("Walls", wall_recs, 140, 200.0, false, 6)

	# 2b. Solid chunked TreeColliders (LAYER_OBSTACLES = 4) with tree-shaking corridor prune (>180 m)!
	var tree_col_holder := Node3D.new()
	tree_col_holder.name = "TreeColliders"
	current_root.add_child(tree_col_holder)
	var tree_col_count: int = 0
	if not tree_recs.is_empty():
		var t_step: int = maxi(1, int(ceil(float(tree_recs.size()) / 1600.0)))
		var half_b_t: float = current_map_bounds_half
		var csize_t: float = maxf(1.0, (half_b_t * 2.0) / 8.0)
		var t_chunks: Dictionary = {}
		var kept_indices: Array[int] = []
		for i in range(0, tree_recs.size(), t_step):
			var tp_chk: Vector3 = TGU.blender_to_godot((tree_recs[i] as Dictionary)["pos"] as Array)
			if _is_within_wp_distance_xz(tp_chk, 180.0):
				kept_indices.append(i)
		if kept_indices.size() < 520:
			kept_indices.clear()
			for i in range(0, tree_recs.size(), t_step):
				kept_indices.append(i)
		for i in kept_indices:
			var rec: Dictionary = tree_recs[i] as Dictionary
			var res_t: String = _asset_to_res(String(rec.get("asset", "")))
			var t_pos: Vector3 = TGU.blender_to_godot(rec["pos"] as Array)
			if not _is_clear_of_road(t_pos.x, t_pos.z, 5.5):
				continue
			var sc_t: float = _get_effective_tree_scale(res_t, i, float(rec.get("scale", 1.0)))
			var cx_t: int = clampi(int((t_pos.x + half_b_t) / csize_t), 0, 7)
			var cz_t: int = clampi(int((t_pos.z + half_b_t) / csize_t), 0, 7)
			var ckey: String = "%d_%d" % [cx_t, cz_t]
			var chunk_sb: StaticBody3D
			if t_chunks.has(ckey):
				chunk_sb = t_chunks[ckey] as StaticBody3D
			else:
				chunk_sb = StaticBody3D.new()
				chunk_sb.name = "TreeChunk_%s" % ckey
				chunk_sb.collision_layer = LAYER_OBSTACLES
				chunk_sb.collision_mask = 0
				chunk_sb.set_meta("obstacle_kind", "tree")
				tree_col_holder.add_child(chunk_sb)
				t_chunks[ckey] = chunk_sb
			var cs_t := CollisionShape3D.new()
			var cyl_t := CylinderShape3D.new()
			cyl_t.radius = clampf(0.24 * sc_t, 0.18, 0.52)
			cyl_t.height = 8.5 * sc_t
			cs_t.shape = cyl_t
			cs_t.position = t_pos + Vector3(0.0, 4.0 * sc_t, 0.0)
			cs_t.set_meta("tree_scale", sc_t)
			chunk_sb.add_child(cs_t)
			tree_col_count += 1

	# 2e. Dense track-edge towering corridor (+240 trees), ferns/bushes (+420), fallen logs (+80), boulders (+60)
	_spawn_track_edge_understory_multimesh(entry, _current_profile)

	# 2c. Exact convex RockColliders (LAYER_OBSTACLES = 4) for EVERY spawned rock (NO 14m filter!)
	var rock_col_holder := Node3D.new()
	rock_col_holder.name = "RockColliders"
	current_root.add_child(rock_col_holder)
	var rock_col_count: int = 0
	var r_step: int = maxi(1, int(ceil(float(rock_recs.size()) / 200.0))) if not rock_recs.is_empty() else 1
	for i in range(0, rock_recs.size(), r_step):
		var rec: Dictionary = rock_recs[i] as Dictionary
		var res_rk: String = _asset_to_res(String(rec.get("asset", "")))
		var r_pos: Vector3 = TGU.blender_to_godot(rec["pos"] as Array)
		var sc_rk: float = float(rec.get("scale", 1.0))
		if not _is_clear_of_road(r_pos.x, r_pos.z, maxf(5.2, _get_asset_rad_xz(res_rk) * sc_rk + 1.35)):
			continue
		var yaw_rk: float = float(rec.get("rot_z", 0.0))
		var sb := StaticBody3D.new()
		sb.collision_layer = LAYER_OBSTACLES
		sb.collision_mask = 0
		sb.position = r_pos + Vector3(0.0, -0.45 * sc_rk, 0.0)
		sb.basis = Basis(Vector3.UP, yaw_rk).scaled(Vector3(sc_rk, sc_rk, sc_rk))
		sb.set_meta("rock_scale", sc_rk)
		sb.set_meta("obstacle_kind", "rock")
		var cs := CollisionShape3D.new()
		var cvx: Shape3D = _get_or_build_rock_convex_shape(res_rk)
		if cvx != null:
			cs.shape = cvx
		else:
			var sph := SphereShape3D.new()
			sph.radius = 1.4
			cs.shape = sph
		sb.add_child(cs)
		rock_col_holder.add_child(sb)
		rock_col_count += 1

	# 2d. Solid colliders for Dry-Stone Walls (LAYER_OBSTACLES = 4)
	var wall_col_holder := Node3D.new()
	wall_col_holder.name = "WallColliders"
	current_root.add_child(wall_col_holder)
	var w_step: int = maxi(1, int(ceil(float(wall_recs.size()) / 120.0))) if not wall_recs.is_empty() else 1
	for i in range(0, wall_recs.size(), w_step):
		var rec: Dictionary = wall_recs[i] as Dictionary
		var w_pos: Vector3 = TGU.blender_to_godot(rec["pos"] as Array)
		var sc_w: float = float(rec.get("scale", 1.0))
		var yaw_w: float = float(rec.get("rot_z", 0.0))
		if not _is_clear_of_road(w_pos.x, w_pos.z, maxf(4.6, 4.9 * sc_w)):
			continue
		var dir_wc := Vector3(cos(yaw_w), 0.0, -sin(yaw_w)) * (3.8 * sc_w)
		if not _is_clear_of_road(w_pos.x + dir_wc.x, w_pos.z + dir_wc.z, 1.55) or not _is_clear_of_road(w_pos.x - dir_wc.x, w_pos.z - dir_wc.z, 1.55):
			continue
		var w_sb := StaticBody3D.new()
		w_sb.collision_layer = LAYER_OBSTACLES
		w_sb.collision_mask = 0
		w_sb.position = w_pos + Vector3(0.0, 0.62 * sc_w, 0.0)
		w_sb.basis = Basis(Vector3.UP, yaw_w)
		var w_cs := CollisionShape3D.new()
		var w_box := BoxShape3D.new()
		w_box.size = Vector3(8.0 * sc_w, 1.3 * sc_w, 0.72 * sc_w)
		w_cs.shape = w_box
		w_sb.add_child(w_cs)
		wall_col_holder.add_child(w_sb)

	# 3. Ramps are now built post-Jolt-register by TrackObstacleBuilder in resnap_rocks_to_ground()!
	#    (Replaces old small floating PROP_Ramp_WoodenDropRoll.glb meshes!)
	var ramp_count: int = 0

	# 4. Legacy Blender barriers disabled — TrackGuardrailBuilder is the single road-aligned guardrail system
	#    (eliminates overlapping/misplaced duplicate orange barricades along track edges & ramps!)
	var barrier_holder := Node3D.new()
	barrier_holder.name = "Barriers"
	current_root.add_child(barrier_holder)
	var barrier_count: int = 0

	# 5. Regional architecture & chairlift pylons (visibility_range_end = 520 m for Iris Xe headroom)
	var arch_holder := Node3D.new()
	arch_holder.name = "Architecture"
	current_root.add_child(arch_holder)
	var arch_count: int = 0
	for rec_v in arch_recs:
		var rec: Dictionary = rec_v as Dictionary
		var res_a: String = _asset_to_res(String(rec.get("asset", "")))
		var ps: PackedScene = _load_scene(res_a)
		if ps == null:
			continue
		var a_pos: Vector3 = TGU.blender_to_godot(rec["pos"] as Array)
		var yaw_a: float = float(rec.get("rot_z", 0.0))
		var sc_a: float = float(rec.get("scale", 1.0))
		var rad_a: float = _get_asset_rad_xz(res_a) * sc_a
		if not _is_clear_of_road(a_pos.x, a_pos.z, maxf(6.0, rad_a + 1.8)):
			continue
		var a_inst := ps.instantiate() as Node3D
		a_inst.position = a_pos
		a_inst.basis = Basis(Vector3.UP, yaw_a).scaled(Vector3(sc_a, sc_a, sc_a))
		_set_visibility_range_recursive(a_inst, 380.0)
		if _is_within_wp_distance_xz(a_pos, 35.0):
			_add_collision_recursive(a_inst, LAYER_OBSTACLES)
		if not _is_within_wp_distance_xz(a_pos, 45.0):
			var a_stack: Array[Node] = [a_inst]
			while not a_stack.is_empty():
				var an: Node = a_stack.pop_back()
				if an is GeometryInstance3D:
					(an as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				for ach in an.get_children():
					a_stack.append(ach)
		arch_holder.add_child(a_inst)
		arch_count += 1

	var lift_holder := Node3D.new()
	lift_holder.name = "Chairlifts"
	current_root.add_child(lift_holder)
	var lift_count: int = 0
	for rec_v in chairlift_recs:
		var rec: Dictionary = rec_v as Dictionary
		var res_l: String = _asset_to_res(String(rec.get("asset", "")))
		var ps: PackedScene = _load_scene(res_l)
		if ps == null:
			continue
		var l_pos: Vector3 = TGU.blender_to_godot(rec["pos"] as Array)
		var yaw_l: float = float(rec.get("rot_z", 0.0))
		var sc_l: float = float(rec.get("scale", 1.0))
		var rad_l: float = _get_asset_rad_xz(res_l) * sc_l
		if not _is_clear_of_road(l_pos.x, l_pos.z, maxf(4.2, rad_l + 1.5)):
			continue
		var l_inst := ps.instantiate() as Node3D
		l_inst.position = l_pos
		l_inst.basis = Basis(Vector3.UP, yaw_l).scaled(Vector3(sc_l, sc_l, sc_l))
		_set_visibility_range_recursive(l_inst, 380.0)
		var l_stack: Array[Node] = [l_inst]
		while not l_stack.is_empty():
			var ln: Node = l_stack.pop_back()
			if ln is GeometryInstance3D:
				(ln as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for lch in ln.get_children():
				l_stack.append(lch)
		if _is_within_wp_distance_xz(l_pos, 18.0):
			_add_collision_recursive(l_inst, LAYER_OBSTACLES)
		lift_holder.add_child(l_inst)
		lift_count += 1

	# 6. Start gate & Finish arch (side-pillar-only colliders so center roadway stays 100% open!)
	var gates_holder := Node3D.new()
	gates_holder.name = "StartFinishGates"
	current_root.add_child(gates_holder)
	var sg_count: int = 0
	for rec_v in start_gate_recs:
		var rec: Dictionary = rec_v as Dictionary
		var ps: PackedScene = _load_scene(_asset_to_res(String(rec.get("asset", ""))))
		if ps == null:
			continue
		var g_inst := ps.instantiate() as Node3D
		g_inst.name = "StartGate_12Rider"
		var yaw_g: float = float(rec.get("rot_z", 0.0)) + PI
		var sc_g: float = float(rec.get("scale", 1.0))
		g_inst.position = TGU.blender_to_godot(rec["pos"] as Array)
		g_inst.basis = Basis(Vector3.UP, yaw_g).scaled(Vector3(sc_g, sc_g, sc_g))
		for px in [-5.8, 5.8]:
			var psb := StaticBody3D.new()
			psb.collision_layer = LAYER_OBSTACLES
			psb.collision_mask = 0
			var pcs := CollisionShape3D.new()
			var pbox := BoxShape3D.new()
			pbox.size = Vector3(0.75, 5.8, 1.2)
			pcs.shape = pbox
			pcs.position = Vector3(float(px), 2.9, 0.0)
			psb.add_child(pcs)
			g_inst.add_child(psb)
		gates_holder.add_child(g_inst)
		sg_count += 1

	var fa_count: int = 0
	for rec_v in finish_arch_recs:
		var rec: Dictionary = rec_v as Dictionary
		var ps: PackedScene = _load_scene(_asset_to_res(String(rec.get("asset", ""))))
		if ps == null:
			continue
		var f_inst := ps.instantiate() as Node3D
		f_inst.name = "FinishArch_Arena"
		var yaw_f: float = float(rec.get("rot_z", 0.0))
		var sc_f: float = float(rec.get("scale", 1.0))
		f_inst.position = TGU.blender_to_godot(rec["pos"] as Array)
		f_inst.basis = Basis(Vector3.UP, yaw_f).scaled(Vector3(sc_f, sc_f, sc_f))
		for px in [-4.7, 4.7]:
			var fsb := StaticBody3D.new()
			fsb.collision_layer = LAYER_OBSTACLES
			fsb.collision_mask = 0
			var fcs := CollisionShape3D.new()
			var fbox := BoxShape3D.new()
			fbox.size = Vector3(0.82, 5.5, 1.25)
			fcs.shape = fbox
			fcs.position = Vector3(float(px), 2.75, 0.0)
			fsb.add_child(fcs)
			f_inst.add_child(fsb)
		gates_holder.add_child(f_inst)
		fa_count += 1

	last_load_stats = {
		"map_id": current_map_id,
		"bridge": bridge_count,
		"trees": trees_spawned,
		"tree_colliders": tree_col_count,
		"shrubs": shrubs_spawned,
		"rocks": rocks_spawned,
		"rock_colliders": rock_col_count,
		"walls": walls_spawned,
		"ramps": ramp_count,
		"barriers": barrier_count,
		"architecture": arch_count,
		"chairlifts": lift_count,
		"start_gates": sg_count,
		"finish_arches": fa_count,
		"max_tree_height_m": snappedf(_last_max_tree_h, 0.1),
	}

func _get_tree_native_height(res_p: String) -> float:
	var fn: String = res_p.get_file()
	if fn.contains("DeodarCedar"): return 18.87
	if fn.contains("AraucariaPine"): return 17.73
	if fn.contains("NorwaySpruce"): return 15.78
	if fn.contains("BluePine"): return 14.70
	if fn.contains("CoihueConifer"): return 14.68
	if fn.contains("TropicalBroadleaf"): return 14.56
	if fn.contains("AlpineLarch"): return 13.66
	if fn.contains("SessileOak"): return 13.07
	if fn.contains("SilverBirch"): return 11.02
	if fn.contains("BambooGrove"): return 10.07
	if fn.contains("LengaBeech"): return 9.77
	if fn.contains("TreeFern"): return 3.10
	if fn.contains("BananaPlant"): return 2.61
	return 14.0

func _get_tree_tower_multiplier(res_p: String) -> float:
	var fn: String = res_p.get_file()
	# Scale alpine conifers, firs, cedars & tall broadleafs into 15m-35m towering silhouettes
	if fn.contains("DeodarCedar"): return 1.38
	if fn.contains("AraucariaPine"): return 1.44
	if fn.contains("NorwaySpruce"): return 1.56
	if fn.contains("BluePine"): return 1.62
	if fn.contains("CoihueConifer"): return 1.64
	if fn.contains("AlpineLarch"): return 1.68
	if fn.contains("TropicalBroadleaf"): return 1.52
	if fn.contains("SessileOak"): return 1.55
	if fn.contains("SilverBirch"): return 1.60
	if fn.contains("LengaBeech"): return 1.72
	if fn.contains("BambooGrove"): return 1.58
	if fn.contains("TreeFern"): return 1.30
	if fn.contains("BananaPlant"): return 1.25
	return 1.50

func _get_effective_tree_scale(res_p: String, idx: int, base_sc: float) -> float:
	# Deterministic 0.7x-1.3x randomized multiplier layered over tower multiplier
	var h: float = fposmod(sin(float(idx) * 12.9898 + float(absi(current_map_id.hash() % 97)) * 78.233) * 43758.5453, 1.0)
	var rand_fac: float = lerpf(0.70, 1.30, h)
	var sc: float = _get_tree_tower_multiplier(res_p) * rand_fac * clampf(base_sc, 0.85, 1.15)
	var est_h: float = _get_tree_native_height(res_p) * sc
	if est_h > _last_max_tree_h:
		_last_max_tree_h = est_h
	return sc

func _spawn_track_edge_understory_multimesh(entry: Dictionary, _profile: Dictionary) -> void:
	var wps: Array = current_track_data.get("waypoints", []) as Array
	if wps.size() < 20:
		return
	var bridge_idx: int = int(current_track_data.get("bridge_idx", -999))
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(current_map_id.hash()) + 4099

	var holder := Node3D.new()
	holder.name = "TrackEdgeUnderstory"
	current_root.add_child(holder)

	var tree_paths: Array = entry.get("trees_res", []) as Array
	var valid_trees: Array[String] = []
	for tp_v in tree_paths:
		var tp: String = String(tp_v)
		if ResourceLoader.exists(tp):
			valid_trees.append(tp)

	var flora_candidates: Array[String] = [
		"res://assets/environment/vegetation/ENV_Flora_HeatherBracken.glb",
		"res://assets/environment/vegetation/ENV_Flora_Rhododendron.glb",
		"res://assets/environment/vegetation/ENV_Flora_TussockGrass.glb",
		"res://assets/environment/vegetation/ENV_Tree_TreeFern.glb",
	]
	var valid_flora: Array[String] = []
	for fp in flora_candidates:
		if ResourceLoader.exists(fp):
			valid_flora.append(fp)

	const UNDERSTORY_SEGS: int = 12
	var tree_chunks: Dictionary = {}
	for tp in valid_trees:
		var seg_arr: Array = []
		for _s in range(UNDERSTORY_SEGS):
			seg_arr.append([])
		tree_chunks[tp] = seg_arr
	var flora_chunks: Dictionary = {}
	for fp in valid_flora:
		var seg_arr_f: Array = []
		for _s in range(UNDERSTORY_SEGS):
			seg_arr_f.append([])
		flora_chunks[fp] = seg_arr_f
	var grass_chunks: Array = []
	var log_chunks: Array = []
	var boulder_chunks: Array = []
	for _s in range(UNDERSTORY_SEGS):
		grass_chunks.append([])
		log_chunks.append([])
		boulder_chunks.append([])

	var wi_max: int = wps.size() - 16
	# 1. Dense towering corridor trees flanking track edges (+720 trees, strictly road-cleared across ALL switchbacks!)
	for ti in range(720):
		var wi: int = rng.randi_range(10, wi_max)
		if abs(wi - bridge_idx) < 9:
			continue
		var seg: int = clampi(wi * UNDERSTORY_SEGS / wps.size(), 0, UNDERSTORY_SEGS - 1)
		var pose: Dictionary = get_waypoint_pose(wi)
		var wpos: Vector3 = pose["pos"] as Vector3
		var rgt: Vector3 = pose["right"] as Vector3
		rgt.y = 0.0
		rgt = rgt.normalized() if rgt.length_squared() > 0.01 else Vector3.RIGHT
		var half_w: float = float(pose.get("width_m", 10.0)) * 0.5
		var side_s: float = -1.0 if (ti % 2 == 0) else 1.0
		var dist_lat: float = half_w + rng.randf_range(6.2, 22.0)
		var cand_t: Vector3 = wpos + rgt * (side_s * dist_lat)
		if not _is_clear_of_road(cand_t.x, cand_t.z, 5.5):
			continue
		var tp: String = valid_trees[rng.randi() % valid_trees.size()]
		var sc: float = _get_effective_tree_scale(tp, 10000 + ti, rng.randf_range(0.88, 1.15))
		var b := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc, sc, sc))
		((tree_chunks[tp] as Array)[seg] as Array).append(Transform3D(b, cand_t))

	# 1b. Clean young native-tree saplings flanking trail (0.34-0.54x scale — replaces shattered decimated needle meshes!)
	if not valid_trees.is_empty():
		for si in range(380):
			var wi_s: int = rng.randi_range(8, wi_max)
			if abs(wi_s - bridge_idx) < 7:
				continue
			var seg_s: int = clampi(wi_s * UNDERSTORY_SEGS / wps.size(), 0, UNDERSTORY_SEGS - 1)
			var pose_s: Dictionary = get_waypoint_pose(wi_s)
			var wpos_s: Vector3 = pose_s["pos"] as Vector3
			var rgt_s: Vector3 = pose_s["right"] as Vector3
			rgt_s.y = 0.0
			rgt_s = rgt_s.normalized() if rgt_s.length_squared() > 0.01 else Vector3.RIGHT
			var half_w_s: float = float(pose_s.get("width_m", 10.0)) * 0.5
			var side_ss: float = -1.0 if (si % 2 == 1) else 1.0
			var dist_s: float = half_w_s + rng.randf_range(5.8, 17.5)
			var cand_s: Vector3 = wpos_s + rgt_s * (side_ss * dist_s)
			if not _is_clear_of_road(cand_s.x, cand_s.z, 5.5):
				continue
			var tps: String = valid_trees[rng.randi() % valid_trees.size()]
			var scs: float = _get_effective_tree_scale(tps, 20000 + si, rng.randf_range(0.34, 0.54))
			var bs := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(scs, scs, scs))
			((tree_chunks[tps] as Array)[seg_s] as Array).append(Transform3D(bs, cand_s))

	# 2. Super lush mid-tier bushes & native ferns (+1,200 road-cleared instances!)
	if not valid_flora.is_empty():
		for fi in range(1200):
			var wi: int = rng.randi_range(8, wi_max)
			if abs(wi - bridge_idx) < 6:
				continue
			var seg: int = clampi(wi * UNDERSTORY_SEGS / wps.size(), 0, UNDERSTORY_SEGS - 1)
			var pose: Dictionary = get_waypoint_pose(wi)
			var wpos: Vector3 = pose["pos"] as Vector3
			var rgt: Vector3 = pose["right"] as Vector3
			rgt.y = 0.0
			rgt = rgt.normalized() if rgt.length_squared() > 0.01 else Vector3.RIGHT
			var half_w: float = float(pose.get("width_m", 10.0)) * 0.5
			var side_s: float = -1.0 if (fi % 2 == 0) else 1.0
			var fp: String = valid_flora[rng.randi() % valid_flora.size()]
			var sc: float = rng.randf_range(0.65, 1.15) if not fp.contains("TreeFern") else rng.randf_range(0.75, 1.10)
			var f_rad: float = _get_asset_rad_xz(fp) * sc
			var dist_lat: float = half_w + f_rad + rng.randf_range(1.6, 12.5)
			var cand_f: Vector3 = wpos + rgt * (side_s * dist_lat)
			if not _is_clear_of_road(cand_f.x, cand_f.z, f_rad + 1.15):
				continue
			var b := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc, sc, sc))
			((flora_chunks[fp] as Array)[seg] as Array).append(Transform3D(b, cand_f))

	# 2b. Dense 3D Verge Botanical Grass-Tuft Carpet (+2,400 fuller 5-blade curved tufts!)
	for gi in range(2400):
		var wi: int = rng.randi_range(6, wi_max)
		if abs(wi - bridge_idx) < 5:
			continue
		var seg: int = clampi(wi * UNDERSTORY_SEGS / wps.size(), 0, UNDERSTORY_SEGS - 1)
		var pose: Dictionary = get_waypoint_pose(wi)
		var wpos: Vector3 = pose["pos"] as Vector3
		var rgt: Vector3 = pose["right"] as Vector3
		rgt.y = 0.0
		rgt = rgt.normalized() if rgt.length_squared() > 0.01 else Vector3.RIGHT
		var half_w: float = float(pose.get("width_m", 10.0)) * 0.5
		var side_s: float = -1.0 if (gi % 2 == 0) else 1.0
		var dist_lat: float = half_w + rng.randf_range(1.25, 8.5)
		var cand_g: Vector3 = wpos + rgt * (side_s * dist_lat)
		if not _is_clear_of_road(cand_g.x, cand_g.z, 1.05):
			continue
		var sc_g: float = rng.randf_range(0.85, 1.65)
		var b_g := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc_g, sc_g * rng.randf_range(0.85, 1.35), sc_g))
		(grass_chunks[seg] as Array).append(Transform3D(b_g, cand_g))

	# 3. Mossy fallen logs (+140 road-cleared decimated photo-scanned trunks!)
	for li in range(140):
		var wi: int = rng.randi_range(12, wi_max)
		if abs(wi - bridge_idx) < 8:
			continue
		var seg: int = clampi(wi * UNDERSTORY_SEGS / wps.size(), 0, UNDERSTORY_SEGS - 1)
		var pose: Dictionary = get_waypoint_pose(wi)
		var wpos: Vector3 = pose["pos"] as Vector3
		var rgt: Vector3 = pose["right"] as Vector3
		rgt.y = 0.0
		rgt = rgt.normalized() if rgt.length_squared() > 0.01 else Vector3.RIGHT
		var half_w: float = float(pose.get("width_m", 10.0)) * 0.5
		var side_s: float = -1.0 if (li % 2 == 0) else 1.0
		var dist_lat: float = half_w + rng.randf_range(3.2, 12.5)
		var cand_l: Vector3 = wpos + rgt * (side_s * dist_lat)
		if not _is_clear_of_road(cand_l.x, cand_l.z, 2.8):
			continue
		var sc_l: float = rng.randf_range(0.75, 1.40)
		var b_l := Basis(Vector3.UP, rng.randf_range(0.0, TAU)) * Basis(Vector3.BACK, PI * 0.5).scaled(Vector3(sc_l, sc_l, sc_l))
		(log_chunks[seg] as Array).append(Transform3D(b_l, cand_l))

	# 4. Trailside scatter boulders (+180 road-cleared COMPACT photo-scanned boulders — NEVER flat shelf slabs!)
	for bi in range(180):
		var wi: int = rng.randi_range(10, wi_max)
		if abs(wi - bridge_idx) < 7:
			continue
		var seg: int = clampi(wi * UNDERSTORY_SEGS / wps.size(), 0, UNDERSTORY_SEGS - 1)
		var pose: Dictionary = get_waypoint_pose(wi)
		var wpos: Vector3 = pose["pos"] as Vector3
		var rgt: Vector3 = pose["right"] as Vector3
		rgt.y = 0.0
		rgt = rgt.normalized() if rgt.length_squared() > 0.01 else Vector3.RIGHT
		var half_w: float = float(pose.get("width_m", 8.0)) * 0.5
		var side_s: float = -1.0 if (bi % 2 == 0) else 1.0
		var sc_b := Vector3(rng.randf_range(0.75, 1.48), rng.randf_range(0.60, 1.25), rng.randf_range(0.75, 1.45))
		var b_rad_xz: float = maxf(sc_b.x, sc_b.z) * 1.02
		var dist_lat: float = half_w + b_rad_xz + rng.randf_range(2.4, 12.0)
		var cand_b: Vector3 = wpos + rgt * (side_s * dist_lat)
		if not _is_clear_of_road(cand_b.x, cand_b.z, b_rad_xz + 1.6):
			continue
		var b_b := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(sc_b)
		(boulder_chunks[seg] as Array).append(Transform3D(b_b, cand_b))

	# Emit chunk-centered MultiMeshInstance3Ds (full 3D corridor trees up to 100m + seamless impostors beyond!)
	for tp in valid_trees:
		var seg_arr: Array = tree_chunks[tp] as Array
		for seg in range(UNDERSTORY_SEGS):
			_emit_edge_glb_multimesh(holder, tp, seg_arr[seg] as Array, 185.0, false, -0.35, true)
	for fp in valid_flora:
		var seg_arr_f: Array = flora_chunks[fp] as Array
		for seg in range(UNDERSTORY_SEGS):
			_emit_edge_glb_multimesh(holder, fp, seg_arr_f[seg] as Array, 74.0, false, -0.14, false)

	# Build shared 5-blade curved tapered 3D grass tuft mesh with root-to-tip AO colors (30 tris/clump!)
	var g_st := SurfaceTool.new()
	g_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ai in range(5):
		var ang: float = float(ai) * (PI / 5.0) + float(ai % 2) * 0.14
		var dx: float = cos(ang) * 0.36
		var dz: float = sin(ang) * 0.36
		var lx: float = -sin(ang) * 0.10
		var lz: float = cos(ang) * 0.10
		var ht: float = 0.72 + float(ai % 3) * 0.12
		var p0 := Vector3(-dx, 0.0, -dz)
		var p1 := Vector3(dx, 0.0, dz)
		var p2 := Vector3(dx * 0.62 + lx, ht, dz * 0.62 + lz)
		var p3 := Vector3(-dx * 0.62 + lx, ht, -dz * 0.62 + lz)
		var c_root := Color(0.55, 0.62, 0.50)
		var c_tip := Color(1.0, 1.0, 0.92)
		g_st.set_color(c_root); g_st.set_normal(Vector3.UP); g_st.set_uv(Vector2(0, 1)); g_st.add_vertex(p0)
		g_st.set_color(c_root); g_st.set_normal(Vector3.UP); g_st.set_uv(Vector2(1, 1)); g_st.add_vertex(p1)
		g_st.set_color(c_tip);  g_st.set_normal(Vector3.UP); g_st.set_uv(Vector2(1, 0)); g_st.add_vertex(p2)
		g_st.set_color(c_root); g_st.set_normal(Vector3.UP); g_st.set_uv(Vector2(0, 1)); g_st.add_vertex(p0)
		g_st.set_color(c_tip);  g_st.set_normal(Vector3.UP); g_st.set_uv(Vector2(1, 0)); g_st.add_vertex(p2)
		g_st.set_color(c_tip);  g_st.set_normal(Vector3.UP); g_st.set_uv(Vector2(0, 0)); g_st.add_vertex(p3)
	var grass_mesh: ArrayMesh = g_st.commit()
	var grass_mat: Material
	var sk_low: Color = _current_profile.get("skirt_low", Color(0.20, 0.36, 0.16)) as Color
	if ResourceLoader.exists("res://shaders/grass_instanced_wind.gdshader") and ResourceLoader.exists("res://assets/textures/foliage/grass_clump_alpha.png"):
		var gsm := ShaderMaterial.new()
		gsm.shader = load("res://shaders/grass_instanced_wind.gdshader") as Shader
		gsm.set_shader_parameter("grass_tex", load("res://assets/textures/foliage/grass_clump_alpha.png") as Texture2D)
		gsm.set_shader_parameter("base_tint", sk_low.lightened(0.32))
		gsm.set_shader_parameter("tip_tint", sk_low.lightened(0.55).lerp(Color(0.95, 0.90, 0.56), 0.38))
		grass_mat = gsm
	else:
		var gm_fb := StandardMaterial3D.new()
		gm_fb.albedo_color = sk_low.lightened(0.18)
		gm_fb.roughness = 0.86
		gm_fb.cull_mode = BaseMaterial3D.CULL_DISABLED
		grass_mat = gm_fb
	for seg in range(UNDERSTORY_SEGS):
		var gxfs: Array = grass_chunks[seg] as Array
		if gxfs.is_empty():
			continue
		var g_avg := Vector3.ZERO
		for xf_v in gxfs:
			g_avg += (xf_v as Transform3D).origin
		g_avg /= float(gxfs.size())
		var g_rad: float = 0.0
		for xf_v in gxfs:
			g_rad = maxf(g_rad, (xf_v as Transform3D).origin.distance_to(g_avg))
		var gmm := MultiMesh.new()
		gmm.transform_format = MultiMesh.TRANSFORM_3D
		gmm.mesh = grass_mesh
		gmm.instance_count = gxfs.size()
		for i in range(gxfs.size()):
			var xf: Transform3D = gxfs[i] as Transform3D
			gmm.set_instance_transform(i, Transform3D(xf.basis, xf.origin - g_avg))
		var gmmi := MultiMeshInstance3D.new()
		gmmi.name = "VergeGrassMM_%d" % seg
		gmmi.position = g_avg
		gmmi.multimesh = gmm
		gmmi.material_override = grass_mat
		gmmi.visibility_range_end = 46.0 + g_rad
		gmmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gmmi.set_meta("y_sink", -0.06)
		holder.add_child(gmmi)

	var log_gltf := "res://assets/open_assets/optimized/dead_tree_trunk_opt.glb"
	if ResourceLoader.exists(log_gltf):
		for seg in range(UNDERSTORY_SEGS):
			_emit_edge_glb_multimesh(holder, log_gltf, log_chunks[seg] as Array, 72.0, false, 0.08, false)
	else:
		var log_mesh := CylinderMesh.new()
		log_mesh.top_radius = 0.24
		log_mesh.bottom_radius = 0.30
		log_mesh.height = 4.2
		log_mesh.radial_segments = 8
		var log_mat := StandardMaterial3D.new()
		log_mat.albedo_color = Color(0.55, 0.44, 0.34)
		log_mat.roughness = 0.90
		if ResourceLoader.exists("res://assets/textures/pbr_2026/bark_brown_02/bark_brown_02_1K_Color.png"):
			log_mat.albedo_texture = load("res://assets/textures/pbr_2026/bark_brown_02/bark_brown_02_1K_Color.png") as Texture2D
		for seg in range(UNDERSTORY_SEGS):
			var lxfs: Array = log_chunks[seg] as Array
			if lxfs.is_empty():
				continue
			var l_avg := Vector3.ZERO
			for xf_v in lxfs:
				l_avg += (xf_v as Transform3D).origin
			l_avg /= float(lxfs.size())
			var l_rad: float = 0.0
			for xf_v in lxfs:
				l_rad = maxf(l_rad, (xf_v as Transform3D).origin.distance_to(l_avg))
			var lmm := MultiMesh.new()
			lmm.transform_format = MultiMesh.TRANSFORM_3D
			lmm.mesh = log_mesh
			lmm.instance_count = lxfs.size()
			for i in range(lxfs.size()):
				var xf: Transform3D = lxfs[i] as Transform3D
				lmm.set_instance_transform(i, Transform3D(xf.basis, xf.origin - l_avg))
			var lmmi := MultiMeshInstance3D.new()
			lmmi.name = "FallenLogsMM_%d" % seg
			lmmi.position = l_avg
			lmmi.multimesh = lmm
			lmmi.material_override = log_mat
			lmmi.visibility_range_end = 72.0 + l_rad
			lmmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			lmmi.set_meta("y_sink", 0.08)
			holder.add_child(lmmi)

	# STRICTLY use compact boulder_01_opt.glb (radXZ=0.95m) — NEVER coast_land_rocks_02 (radXZ=5.46m slab!)
	var boulder_gltf := "res://assets/open_assets/optimized/boulder_01_opt.glb"
	if ResourceLoader.exists(boulder_gltf):
		for seg in range(UNDERSTORY_SEGS):
			_emit_edge_glb_multimesh(holder, boulder_gltf, boulder_chunks[seg] as Array, 95.0, false, -0.22, false)

	# 5. Saturated CC0 Poly Haven Roadside Props: Decimated Supply Crates & Reflective Metallic Marker Drums!
	var crate_gltf := "res://assets/open_assets/optimized/wooden_crate_01_opt.glb"
	var barrel_gltf := "res://assets/open_assets/optimized/Barrel_01_opt.glb"
	var crate_chunks: Array = []
	var barrel_chunks: Array = []
	for _s in range(UNDERSTORY_SEGS):
		crate_chunks.append([])
		barrel_chunks.append([])
	var cp_fracs_p: PackedFloat32Array = get_checkpoint_fracs(current_map_id)
	for pi_c in range(cp_fracs_p.size()):
		var cwi: int = clampi(int(round(cp_fracs_p[pi_c] * float(wps.size() - 1))), 12, wps.size() - 14)
		var seg_p: int = clampi(cwi * UNDERSTORY_SEGS / wps.size(), 0, UNDERSTORY_SEGS - 1)
		var p_pose: Dictionary = get_waypoint_pose(cwi)
		var p_pos: Vector3 = p_pose["pos"] as Vector3
		var p_rgt: Vector3 = p_pose["right"] as Vector3
		p_rgt.y = 0.0
		p_rgt = p_rgt.normalized() if p_rgt.length_squared() > 0.01 else Vector3.RIGHT
		var p_hw: float = float(p_pose.get("width_m", 8.0)) * 0.5
		var s_p: float = -1.0 if (pi_c % 2 == 0) else 1.0
		var c_pos: Vector3 = p_pos + p_rgt * (s_p * (p_hw + 3.2))
		var b_pos: Vector3 = p_pos - p_rgt * (s_p * (p_hw + 3.0))
		if _is_clear_of_road(c_pos.x, c_pos.z, 2.4):
			(crate_chunks[seg_p] as Array).append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * 1.15), c_pos))
		if _is_clear_of_road(b_pos.x, b_pos.z, 2.4):
			(barrel_chunks[seg_p] as Array).append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * 1.25), b_pos))
	for xi in range(60):
		var xwi: int = rng.randi_range(12, wi_max)
		if abs(xwi - bridge_idx) < 8:
			continue
		var seg_x: int = clampi(xwi * UNDERSTORY_SEGS / wps.size(), 0, UNDERSTORY_SEGS - 1)
		var x_pose: Dictionary = get_waypoint_pose(xwi)
		var x_pos: Vector3 = x_pose["pos"] as Vector3
		var x_rgt: Vector3 = x_pose["right"] as Vector3
		x_rgt.y = 0.0
		x_rgt = x_rgt.normalized() if x_rgt.length_squared() > 0.01 else Vector3.RIGHT
		var x_hw: float = float(x_pose.get("width_m", 8.0)) * 0.5
		var xs: float = -1.0 if (xi % 2 == 0) else 1.0
		var xp: Vector3 = x_pos + x_rgt * (xs * (x_hw + rng.randf_range(3.0, 6.2)))
		if not _is_clear_of_road(xp.x, xp.z, 2.4):
			continue
		if xi % 2 == 0:
			(barrel_chunks[seg_x] as Array).append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * rng.randf_range(1.10, 1.38)), xp))
		else:
			(crate_chunks[seg_x] as Array).append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * rng.randf_range(1.0, 1.28)), xp))
	if ResourceLoader.exists(crate_gltf):
		for seg in range(UNDERSTORY_SEGS):
			_emit_edge_glb_multimesh(holder, crate_gltf, crate_chunks[seg] as Array, 120.0, false, -0.05, false)
	if ResourceLoader.exists(barrel_gltf):
		for seg in range(UNDERSTORY_SEGS):
			_emit_edge_glb_multimesh(holder, barrel_gltf, barrel_chunks[seg] as Array, 130.0, false, -0.05, false)
	if false:
		var b_mesh := SphereMesh.new()
		b_mesh.radius = 0.55
		b_mesh.height = 0.85
		b_mesh.radial_segments = 10
		b_mesh.rings = 6
		var b_mat := StandardMaterial3D.new()
		b_mat.albedo_color = Color(0.32, 0.31, 0.29)
		b_mat.roughness = 0.90
		b_mat.metallic_specular = 0.22
		for seg in range(UNDERSTORY_SEGS):
			var bxfs: Array = boulder_chunks[seg] as Array
			if bxfs.is_empty():
				continue
			var b_avg := Vector3.ZERO
			for xf_v in bxfs:
				b_avg += (xf_v as Transform3D).origin
			b_avg /= float(bxfs.size())
			var b_rad: float = 0.0
			for xf_v in bxfs:
				b_rad = maxf(b_rad, (xf_v as Transform3D).origin.distance_to(b_avg))
			var bmm := MultiMesh.new()
			bmm.transform_format = MultiMesh.TRANSFORM_3D
			bmm.mesh = b_mesh
			bmm.instance_count = bxfs.size()
			for i in range(bxfs.size()):
				var xf: Transform3D = bxfs[i] as Transform3D
				bmm.set_instance_transform(i, Transform3D(xf.basis, xf.origin - b_avg))
			var bmmi := MultiMeshInstance3D.new()
			bmmi.name = "EdgeBouldersMM_%d" % seg
			bmmi.position = b_avg
			bmmi.multimesh = bmm
			bmmi.material_override = b_mat
			bmmi.visibility_range_end = 80.0 + b_rad
			bmmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			bmmi.set_meta("y_sink", -0.18)
			holder.add_child(bmmi)

func _emit_edge_glb_multimesh(holder: Node3D, res_p: String, xforms: Array, vis_end: float, cast_shadow: bool, y_sink: float, with_impostor: bool = false) -> void:
	if xforms.is_empty():
		return
	var ps: PackedScene = _load_scene(res_p)
	if ps == null:
		return
	var avg_pos := Vector3.ZERO
	for xf_v in xforms:
		avg_pos += (xf_v as Transform3D).origin
	avg_pos /= float(xforms.size())
	var chunk_r: float = 0.0
	for xf_v in xforms:
		chunk_r = maxf(chunk_r, (xf_v as Transform3D).origin.distance_to(avg_pos))
	var tmp: Node = ps.instantiate()
	var sms: Array = []
	_collect_meshes_with_local_xform(tmp, Transform3D.IDENTITY, sms)
	tmp.free()
	var first_lod0: MultiMeshInstance3D = null
	for sm_idx in range(sms.size()):
		var sm: Dictionary = sms[sm_idx] as Dictionary
		var mesh_res: Mesh = sm["mesh"] as Mesh
		var local_xf: Transform3D = sm["xf"] as Transform3D
		var patched: Mesh = _get_foliage_patched_mesh(res_p, sm_idx, mesh_res)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = patched if patched != null else mesh_res
		mm.instance_count = xforms.size()
		for i in range(xforms.size()):
			var xf: Transform3D = xforms[i] as Transform3D
			mm.set_instance_transform(i, Transform3D(xf.basis, xf.origin - avg_pos) * local_xf)
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "%s_SM%d_%d" % [res_p.get_file().get_basename(), sm_idx, holder.get_child_count()]
		mmi.position = avg_pos
		mmi.multimesh = mm
		mmi.visibility_range_end = vis_end + chunk_r
		mmi.set_meta("base_chunk_r", chunk_r)
		mmi.set_meta("base_vis_dist", vis_end)
		mmi.set_meta("base_vis_begin_dist", 0.0)
		var l_res: String = res_p.to_lower()
		mmi.set_meta("edge_kind", "tree" if with_impostor else ("rock" if (l_res.contains("rock") or l_res.contains("boulder")) else "flora"))
		mmi.set_meta("edge_sm_idx", sm_idx)
		if with_impostor:
			mmi.visibility_range_end_margin = 18.0
		# Cast shadows ONLY from trunk/branches (sm_idx == 0) — skips costly alpha-scissor foliage cascades!
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if (cast_shadow and sm_idx == 0) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.set_meta("local_xf", local_xf)
		mmi.set_meta("y_sink", y_sink)
		holder.add_child(mmi)
		if first_lod0 == null:
			first_lod0 = mmi
	if with_impostor and first_lod0 != null:
		var imp_mesh: Mesh = _get_tree_impostor_mesh(res_p, sms)
		if imp_mesh != null:
			var imm := MultiMesh.new()
			imm.transform_format = MultiMesh.TRANSFORM_3D
			imm.mesh = imp_mesh
			imm.instance_count = xforms.size()
			for i in range(xforms.size()):
				var xf: Transform3D = xforms[i] as Transform3D
				imm.set_instance_transform(i, Transform3D(xf.basis, xf.origin - avg_pos))
			var immi := MultiMeshInstance3D.new()
			var imp_beg_d: float = maxf(140.0, vis_end - 20.0)
			immi.position = avg_pos
			immi.multimesh = imm
			immi.visibility_range_begin = imp_beg_d + chunk_r
			immi.visibility_range_begin_margin = 18.0
			immi.visibility_range_end = 920.0 + chunk_r
			immi.set_meta("base_chunk_r", chunk_r)
			immi.set_meta("base_vis_dist", 920.0)
			immi.set_meta("base_vis_begin_dist", imp_beg_d)
			immi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			immi.set_meta("is_impostor", true)
			immi.set_meta("lod0_node", first_lod0)
			first_lod0.set_meta("impostor_node", immi)
			holder.add_child(immi)

func _spawn_chunked_multimesh_group(
	group_name: String,
	records: Array,
	max_count: int,
	vis_end: float,
	cast_shadow_near: bool,
	num_chunks: int,
	y_sink: float = 0.0
) -> int:
	if records.is_empty():
		return 0
	var step: int = maxi(1, int(ceil(float(records.size()) / float(max_count))))
	var road_margin: float = 5.5 if group_name == "Trees" else (5.2 if group_name == "Rocks" else (4.6 if group_name == "Walls" else (2.8 if group_name == "Shrubs" else 0.0)))

	# First filter valid records and compute TIGHT actual bounding box (prevents giant 650m chunk_r buckets!)
	var filtered: Array = []
	var min_x: float = 1e9
	var max_x: float = -1e9
	var min_z: float = 1e9
	var max_z: float = -1e9
	for i in range(0, records.size(), step):
		var rec: Dictionary = records[i] as Dictionary
		var res_p: String = _asset_to_res(String(rec.get("asset", "")))
		if res_p.is_empty():
			continue
		var pos: Vector3 = TGU.blender_to_godot(rec["pos"] as Array) + Vector3(0.0, y_sink, 0.0)
		var sc_chk: float = float(rec.get("scale", 1.0))
		var eff_margin: float = road_margin
		if group_name == "Rocks":
			eff_margin = maxf(road_margin, _get_asset_rad_xz(res_p) * sc_chk + 1.35)
		elif group_name == "Shrubs":
			eff_margin = maxf(road_margin, _get_asset_rad_xz(res_p) * sc_chk + 0.85)
		elif group_name == "Walls":
			eff_margin = maxf(road_margin, _get_asset_rad_xz(res_p) * sc_chk + 0.90)
		if eff_margin > 0.0 and not _is_clear_of_road(pos.x, pos.z, eff_margin):
			continue
		if group_name == "Walls":
			var yaw_wchk: float = float(rec.get("rot_z", 0.0))
			var dir_w := Vector3(cos(yaw_wchk), 0.0, -sin(yaw_wchk)) * (3.8 * sc_chk)
			if not _is_clear_of_road(pos.x + dir_w.x, pos.z + dir_w.z, 1.55) or not _is_clear_of_road(pos.x - dir_w.x, pos.z - dir_w.z, 1.55):
				continue
		min_x = minf(min_x, pos.x); max_x = maxf(max_x, pos.x)
		min_z = minf(min_z, pos.z); max_z = maxf(max_z, pos.z)
		filtered.append({"idx": i, "rec": rec, "res": res_p, "pos": pos})
	if filtered.is_empty():
		return 0
	var cx_span: float = maxf(1.0, (max_x - min_x) / float(num_chunks))
	var cz_span: float = maxf(1.0, (max_z - min_z) / float(num_chunks))

	var buckets: Dictionary = {}
	var total_spawned: int = 0
	for fv in filtered:
		var fe: Dictionary = fv as Dictionary
		var i: int = int(fe["idx"])
		var rec: Dictionary = fe["rec"] as Dictionary
		var res_p: String = String(fe["res"])
		var pos: Vector3 = fe["pos"] as Vector3
		var chunk_x: int = clampi(int((pos.x - min_x) / cx_span), 0, num_chunks - 1)
		var chunk_z: int = clampi(int((pos.z - min_z) / cz_span), 0, num_chunks - 1)
		var key: String = "%s|%d_%d" % [res_p, chunk_x, chunk_z]
		if not buckets.has(key):
			buckets[key] = {"res": res_p, "xforms": []}
		var sc: float = float(rec.get("scale", 1.0))
		if group_name == "Trees":
			sc = _get_effective_tree_scale(res_p, i, sc)
		var yaw: float = float(rec.get("rot_z", 0.0))
		if group_name == "Trees":
			yaw = fposmod(yaw + float(i) * 2.399963, TAU)
		var b := Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc, sc))
		(buckets[key]["xforms"] as Array).append(Transform3D(b, pos))
		total_spawned += 1

	var holder := Node3D.new()
	holder.name = group_name + "_ChunkedMM"
	current_root.add_child(holder)

	# Cache sub-mesh extraction ONCE per res_p (not once per chunk bucket!)
	var submesh_cache: Dictionary = {}

	for key in buckets.keys():
		var b_entry: Dictionary = buckets[key] as Dictionary
		var res_p: String = String(b_entry["res"])
		var xforms: Array = b_entry["xforms"] as Array
		if xforms.is_empty():
			continue
		var sub_meshes: Array
		if submesh_cache.has(res_p):
			sub_meshes = submesh_cache[res_p] as Array
		else:
			var ps: PackedScene = _load_scene(res_p)
			if ps == null:
				continue
			var tmp_inst: Node = ps.instantiate()
			sub_meshes = []
			_collect_meshes_with_local_xform(tmp_inst, Transform3D.IDENTITY, sub_meshes)
			tmp_inst.free()
			submesh_cache[res_p] = sub_meshes
		var avg_pos := Vector3.ZERO
		for xf_v in xforms:
			avg_pos += (xf_v as Transform3D).origin
		avg_pos /= float(xforms.size())
		var chunk_r: float = 0.0
		for xf_v in xforms:
			chunk_r = maxf(chunk_r, (xf_v as Transform3D).origin.distance_to(avg_pos))
		var first_lod0_t: MultiMeshInstance3D = null
		for sm_idx in range(sub_meshes.size()):
			var sm: Dictionary = sub_meshes[sm_idx] as Dictionary
			var mesh_res: Mesh = sm["mesh"] as Mesh
			var local_xf: Transform3D = sm["xf"] as Transform3D
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mesh_res
			mm.instance_count = xforms.size()
			for idx in range(xforms.size()):
				var xf: Transform3D = xforms[idx] as Transform3D
				mm.set_instance_transform(idx, Transform3D(xf.basis, xf.origin - avg_pos) * local_xf)
			var mmi := MultiMeshInstance3D.new()
			mmi.position = avg_pos
			mmi.multimesh = mm
			mmi.visibility_range_end = vis_end + chunk_r
			mmi.set_meta("base_chunk_r", chunk_r)
			mmi.set_meta("base_vis_dist", vis_end)
			mmi.set_meta("base_vis_begin_dist", 0.0)
			mmi.set_meta("local_xf", local_xf)
			mmi.set_meta("submesh_idx", sm_idx)
			if group_name == "Trees" or group_name == "Shrubs":
				var patched_mesh: Mesh = _get_foliage_patched_mesh(res_p, sm_idx, mesh_res)
				if patched_mesh != null:
					mm.mesh = patched_mesh
				if group_name == "Trees":
					mmi.visibility_range_begin = 0.0
					mmi.visibility_range_end_margin = 18.0
				# Cast shadows ONLY from trunk/branches (sm_idx == 0) on chunks near the road!
				var nr_sh_c: bool = chunk_r < 140.0 and _is_within_wp_distance_xz(avg_pos, chunk_r + 75.0)
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if (cast_shadow_near and sm_idx == 0 and nr_sh_c) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			else:
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if (cast_shadow_near and sm_idx == 0) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			holder.add_child(mmi)
			if first_lod0_t == null:
				first_lod0_t = mmi
		if group_name == "Trees" and first_lod0_t != null:
			var imp_mesh: Mesh = _get_tree_impostor_mesh(res_p, sub_meshes)
			if imp_mesh != null:
				var imm := MultiMesh.new()
				imm.transform_format = MultiMesh.TRANSFORM_3D
				imm.mesh = imp_mesh
				imm.instance_count = xforms.size()
				for idx in range(xforms.size()):
					var xf: Transform3D = xforms[idx] as Transform3D
					imm.set_instance_transform(idx, Transform3D(xf.basis, xf.origin - avg_pos))
				var immi := MultiMeshInstance3D.new()
				var imp_beg_d_t: float = maxf(150.0, vis_end - 20.0)
				immi.position = avg_pos
				immi.multimesh = imm
				immi.visibility_range_begin = imp_beg_d_t + chunk_r
				immi.visibility_range_begin_margin = 18.0
				immi.visibility_range_end = 920.0 + chunk_r
				immi.set_meta("base_chunk_r", chunk_r)
				immi.set_meta("base_vis_dist", 920.0)
				immi.set_meta("base_vis_begin_dist", imp_beg_d_t)
				immi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				immi.set_meta("is_impostor", true)
				immi.set_meta("lod0_node", first_lod0_t)
				first_lod0_t.set_meta("impostor_node", immi)
				holder.add_child(immi)
	return total_spawned

func _build_chunked_terrain_visuals(mi: MeshInstance3D, terrain_mat: ShaderMaterial) -> void:
	if mi == null or mi.mesh == null:
		return
	var chunk_meshes: Array[ArrayMesh] = []
	if _terrain_chunk_cache.has(current_map_id):
		chunk_meshes = _terrain_chunk_cache[current_map_id] as Array[ArrayMesh]
	else:
		if mi.mesh.get_surface_count() < 1:
			return
		var arrs: Array = mi.mesh.surface_get_arrays(0)
		if arrs.size() <= Mesh.ARRAY_INDEX:
			return
		var verts: PackedVector3Array = arrs[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var indices: PackedInt32Array = arrs[Mesh.ARRAY_INDEX] as PackedInt32Array
		if verts.is_empty() or indices.size() < 3:
			return
		var norms: PackedVector3Array = arrs[Mesh.ARRAY_NORMAL] if (arrs[Mesh.ARRAY_NORMAL] is PackedVector3Array) else PackedVector3Array()
		var uvs: PackedVector2Array = arrs[Mesh.ARRAY_TEX_UV] if (arrs[Mesh.ARRAY_TEX_UV] is PackedVector2Array) else PackedVector2Array()
		var uv2s: PackedVector2Array = arrs[Mesh.ARRAY_TEX_UV2] if (arrs[Mesh.ARRAY_TEX_UV2] is PackedVector2Array) else PackedVector2Array()
		var cols: PackedColorArray = arrs[Mesh.ARRAY_COLOR] if (arrs[Mesh.ARRAY_COLOR] is PackedColorArray) else PackedColorArray()
		var tans: PackedFloat32Array = arrs[Mesh.ARRAY_TANGENT] if (arrs[Mesh.ARRAY_TANGENT] is PackedFloat32Array) else PackedFloat32Array()
		var has_n: bool = norms.size() == verts.size()
		var has_uv: bool = uvs.size() == verts.size()
		var has_uv2: bool = uv2s.size() == verts.size()
		var has_col: bool = cols.size() == verts.size()
		var has_tan: bool = tans.size() == verts.size() * 4

		var ab: AABB = mi.mesh.get_aabb()
		var x0: float = ab.position.x
		var z0: float = ab.position.z
		var inv_sx: float = 1.0 / maxf(1.0, ab.size.x)
		var inv_sz: float = 1.0 / maxf(1.0, ab.size.z)
		const TGRID: int = 4
		const NUM_BUCKETS: int = TGRID * TGRID
		var tri_count: int = indices.size() / 3
		var tri_bucket := PackedByteArray()
		tri_bucket.resize(tri_count)
		var counts := PackedInt32Array()
		counts.resize(NUM_BUCKETS)
		counts.fill(0)
		for ti in range(tri_count):
			var base_i: int = ti * 3
			var v0: Vector3 = verts[indices[base_i]]
			var v1: Vector3 = verts[indices[base_i + 1]]
			var v2: Vector3 = verts[indices[base_i + 2]]
			var cx: float = (v0.x + v1.x + v2.x) * 0.3333333
			var cz: float = (v0.z + v1.z + v2.z) * 0.3333333
			var gx: int = clampi(int(((cx - x0) * inv_sx) * float(TGRID)), 0, TGRID - 1)
			var gz: int = clampi(int(((cz - z0) * inv_sz) * float(TGRID)), 0, TGRID - 1)
			var bi: int = gz * TGRID + gx
			tri_bucket[ti] = bi
			counts[bi] += 1

		var offsets := PackedInt32Array()
		offsets.resize(NUM_BUCKETS)
		var cursors := PackedInt32Array()
		cursors.resize(NUM_BUCKETS)
		var run_off: int = 0
		for bi in range(NUM_BUCKETS):
			offsets[bi] = run_off
			cursors[bi] = run_off
			run_off += counts[bi] * 3

		var sorted_ind := PackedInt32Array()
		sorted_ind.resize(tri_count * 3)
		for ti in range(tri_count):
			var bi: int = tri_bucket[ti]
			var dst: int = cursors[bi]
			var src: int = ti * 3
			sorted_ind[dst] = indices[src]
			sorted_ind[dst + 1] = indices[src + 1]
			sorted_ind[dst + 2] = indices[src + 2]
			cursors[bi] = dst + 3

		var remap := PackedInt32Array()
		remap.resize(verts.size())
		remap.fill(-1)
		var touched := PackedInt32Array()
		for bi in range(NUM_BUCKETS):
			var ind_cnt: int = counts[bi] * 3
			if ind_cnt < 3:
				continue
			var start_off: int = offsets[bi]
			var cv := PackedVector3Array()
			var cn := PackedVector3Array()
			var cuv := PackedVector2Array()
			var cuv2 := PackedVector2Array()
			var ccol := PackedColorArray()
			var ctan := PackedFloat32Array()
			var cind := PackedInt32Array()
			cind.resize(ind_cnt)
			touched.clear()
			for k in range(ind_cnt):
				var old_i: int = sorted_ind[start_off + k]
				var ni: int = remap[old_i]
				if ni < 0:
					ni = cv.size()
					remap[old_i] = ni
					touched.append(old_i)
					cv.append(verts[old_i])
					if has_n: cn.append(norms[old_i])
					if has_uv: cuv.append(uvs[old_i])
					if has_uv2: cuv2.append(uv2s[old_i])
					if has_col: ccol.append(cols[old_i])
					if has_tan:
						var t4: int = old_i * 4
						ctan.append(tans[t4]); ctan.append(tans[t4 + 1]); ctan.append(tans[t4 + 2]); ctan.append(tans[t4 + 3])
				cind[k] = ni
			for old_i in touched:
				remap[old_i] = -1
			var c_arrs: Array = []
			c_arrs.resize(Mesh.ARRAY_MAX)
			c_arrs[Mesh.ARRAY_VERTEX] = cv
			if has_n: c_arrs[Mesh.ARRAY_NORMAL] = cn
			if has_uv: c_arrs[Mesh.ARRAY_TEX_UV] = cuv
			if has_uv2: c_arrs[Mesh.ARRAY_TEX_UV2] = cuv2
			if has_col: c_arrs[Mesh.ARRAY_COLOR] = ccol
			if has_tan: c_arrs[Mesh.ARRAY_TANGENT] = ctan
			c_arrs[Mesh.ARRAY_INDEX] = cind
			var am := ArrayMesh.new()
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, c_arrs)
			chunk_meshes.append(am)
		if chunk_meshes.is_empty():
			return
		_terrain_chunk_cache[current_map_id] = chunk_meshes

	var old_tc := mi.get_node_or_null("TerrainChunks")
	if old_tc != null:
		mi.remove_child(old_tc)
		old_tc.queue_free()
	var tc_holder := Node3D.new()
	tc_holder.name = "TerrainChunks"
	mi.add_child(tc_holder)
	for ci in range(chunk_meshes.size()):
		var cmi := MeshInstance3D.new()
		cmi.name = "TerrainChunk_%02d" % ci
		cmi.mesh = chunk_meshes[ci]
		cmi.material_override = terrain_mat
		cmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tc_holder.add_child(cmi)
	mi.mesh = null

func _build_terrain_occluder(mi: MeshInstance3D) -> void:
	if mi == null or mi.mesh == null:
		return
	var faces: PackedVector3Array = mi.mesh.get_faces()
	if faces.size() < 9:
		return
	var ab: AABB = mi.mesh.get_aabb()
	var x0: float = ab.position.x
	var z0: float = ab.position.z
	var sx: float = maxf(1.0, ab.size.x)
	var sz: float = maxf(1.0, ab.size.z)
	const GRID: int = 36
	var stride: int = GRID + 1
	var min_y := PackedFloat32Array()
	var has_v := PackedByteArray()
	min_y.resize(stride * stride)
	has_v.resize(stride * stride)
	min_y.fill(1e9)
	has_v.fill(0)
	var step_v: int = maxi(1, faces.size() / 45000)
	for vi in range(0, faces.size(), step_v):
		var v: Vector3 = faces[vi]
		var gx: int = clampi(int(((v.x - x0) / sx) * float(GRID)), 0, GRID)
		var gz: int = clampi(int(((v.z - z0) / sz) * float(GRID)), 0, GRID)
		var cell: int = gz * stride + gx
		if v.y < min_y[cell]:
			min_y[cell] = v.y
			has_v[cell] = 1
	var verts := PackedVector3Array()
	var indices := PackedInt32Array()
	var cell_dx: float = sx / float(GRID)
	var cell_dz: float = sz / float(GRID)
	verts.resize(stride * stride)
	for gz in range(stride):
		for gx in range(stride):
			var idx: int = gz * stride + gx
			var vy: float = (min_y[idx] - 3.5) if has_v[idx] != 0 else (ab.position.y - 4.0)
			verts[idx] = Vector3(x0 + float(gx) * cell_dx, vy, z0 + float(gz) * cell_dz)
	for gz in range(GRID):
		for gx in range(GRID):
			var i00: int = gz * stride + gx
			if has_v[i00] == 0 or has_v[i00 + 1] == 0 or has_v[i00 + stride] == 0 or has_v[i00 + stride + 1] == 0:
				continue
			var i10: int = i00 + 1
			var i01: int = i00 + stride
			var i11: int = i01 + 1
			indices.append(i00); indices.append(i01); indices.append(i11)
			indices.append(i00); indices.append(i11); indices.append(i10)
	if indices.size() < 6:
		return
	var occ_res := ArrayOccluder3D.new()
	occ_res.set_arrays(verts, indices)
	var occ_inst := OccluderInstance3D.new()
	occ_inst.name = "TerrainRidgeOccluder"
	occ_inst.occluder = occ_res
	occ_inst.transform = mi.transform
	mi.add_child(occ_inst)

func _batch_barriers_to_multimesh(barrier_holder: Node) -> void:
	if barrier_holder == null or current_root == null:
		return
	var wps_n: int = maxi(1, (current_track_data.get("waypoints", []) as Array).size())
	var groups: Dictionary = {}
	for ch in barrier_holder.get_children():
		if not (ch is Node3D) or not (ch as Node3D).visible:
			continue
		var b_root := ch as Node3D
		var b_inv: Transform3D = b_root.global_transform.affine_inverse()
		var wi_b: int = find_nearest_waypoint_idx(b_root.global_position)
		var seg_b: int = clampi(wi_b * 8 / wps_n, 0, 7)
		var stack: Array[Node] = [b_root]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
				var mi := n as MeshInstance3D
				var m: Mesh = mi.mesh
				var key: String = "%s|%d" % [str(m.get_rid().get_id()), seg_b]
				if not groups.has(key):
					groups[key] = {"mesh": m, "xforms": []}
				var rel: Transform3D = b_inv * mi.global_transform
				(groups[key]["xforms"] as Array).append(b_root.global_transform * rel)
				mi.visible = false
			for sub in n.get_children():
				stack.append(sub)
	var out_holder := Node3D.new()
	out_holder.name = "BarriersBatchedMM"
	current_root.add_child(out_holder)
	for k in groups.keys():
		var g: Dictionary = groups[k] as Dictionary
		var xfs: Array = g["xforms"] as Array
		if xfs.is_empty():
			continue
		var avg_pos := Vector3.ZERO
		for xf_v in xfs:
			avg_pos += (xf_v as Transform3D).origin
		avg_pos /= float(xfs.size())
		var chunk_r: float = 0.0
		for xf_v in xfs:
			chunk_r = maxf(chunk_r, (xf_v as Transform3D).origin.distance_to(avg_pos))
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = g["mesh"] as Mesh
		mm.instance_count = xfs.size()
		for i in range(xfs.size()):
			var xf: Transform3D = xfs[i] as Transform3D
			mm.set_instance_transform(i, Transform3D(xf.basis, xf.origin - avg_pos))
		var mmi := MultiMeshInstance3D.new()
		mmi.position = avg_pos
		mmi.multimesh = mm
		mmi.visibility_range_end = 165.0 + chunk_r
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out_holder.add_child(mmi)

func _get_tree_impostor_mesh(res_p: String, sub_meshes: Array) -> Mesh:
	if _impostor_mesh_cache.has(res_p):
		return _impostor_mesh_cache[res_p] as Mesh
	if sub_meshes.is_empty():
		return null
	if _impostor_shader == null:
		_impostor_shader = load("res://shaders/tree_impostor_billboard.gdshader") as Shader
	var trunk_col := Color(0.24, 0.18, 0.13)
	var bark_tex: Texture2D = null
	var leaf_tex: Texture2D = _fallback_white
	var total_ab := AABB()
	var has_ab: bool = false
	for sm_v in sub_meshes:
		var sm: Dictionary = sm_v as Dictionary
		var m: Mesh = sm["mesh"] as Mesh
		if m == null:
			continue
		var lxf: Transform3D = sm["xf"] as Transform3D
		var mab: AABB = lxf * m.get_aabb()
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
					else:
						trunk_col = bm.albedo_color.darkened(0.18)
				elif bm.albedo_texture != null:
					leaf_tex = bm.albedo_texture
	if not has_ab:
		return null
	var h: float = maxf(2.5, total_ab.size.y)
	var y_base: float = total_ab.position.y
	var y_top: float = y_base + h
	var crown_r: float = maxf(1.4, maxf(total_ab.size.x, total_ab.size.z) * 0.48)
	var crown_bot: float = y_base + h * 0.24
	var trunk_r: float = clampf(crown_r * 0.065, 0.12, 0.28)
	var trunk_top: float = y_base + h * 0.58

	var am := ArrayMesh.new()
	# Surface 0: 3-plane vertical cross-card trunk (12 tris)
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
	if bark_tex != null:
		t_mat.albedo_color = Color(0.46, 0.40, 0.34)
		t_mat.albedo_texture = bark_tex
	else:
		t_mat.albedo_color = Color(0.24, 0.18, 0.13)
	t_mat.roughness = 0.92
	t_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	am.surface_set_material(0, t_mat)

	# Surface 1: 3-plane vertical cross-card foliage crown (12 tris)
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
	if _impostor_shader != null:
		var c_mat := ShaderMaterial.new()
		c_mat.shader = _impostor_shader
		c_mat.set_shader_parameter("albedo_tex", leaf_tex)
		c_mat.set_shader_parameter("tint_color", Color(0.76, 0.82, 0.74))
		am.surface_set_material(1, c_mat)

	_impostor_mesh_cache[res_p] = am
	return am

func _get_foliage_patched_mesh(res_p: String, sm_idx: int, mesh_res: Mesh) -> Mesh:
	var ckey: String = "%s|%d" % [res_p, sm_idx]
	if _foliage_mat_cache.has(ckey):
		return _foliage_mat_cache[ckey] as Mesh
	if mesh_res == null or mesh_res.get_surface_count() == 0:
		return null
	if _foliage_shader == null:
		_foliage_shader = load(FOLIAGE_SHADER_PATH) as Shader
	if _bark_normal_tex == null and ResourceLoader.exists("res://assets/textures/pbr/Rock035/Rock035_1K_NormalGL.png"):
		_bark_normal_tex = load("res://assets/textures/pbr/Rock035/Rock035_1K_NormalGL.png") as Texture2D
	var dup_mesh: Mesh = mesh_res.duplicate() as Mesh
	var ab: AABB = mesh_res.get_aabb()
	var cy: float = maxf(0.6, ab.position.y + ab.size.y * 0.56)
	var crad: float = maxf(0.8, maxf(ab.size.x, maxf(ab.size.y, ab.size.z)) * 0.52)
	var any_patched: bool = false
	for si in range(dup_mesh.get_surface_count()):
		var raw_m: Material = dup_mesh.surface_get_material(si)
		if raw_m is BaseMaterial3D:
			var bm := raw_m as BaseMaterial3D
			var mnm: String = bm.resource_name.to_lower()
			var is_bark: bool = mnm.contains("bark") or mnm.contains("culm") or mnm.contains("stem") or mnm.contains("trunk")
			if is_bark:
				var bmat := bm.duplicate() as BaseMaterial3D
				bmat.roughness = 0.90
				bmat.metallic = 0.0
				if bmat.normal_texture != null:
					bmat.normal_enabled = true
					bmat.normal_scale = 1.15
				elif _bark_normal_tex != null:
					bmat.normal_enabled = true
					bmat.normal_texture = _bark_normal_tex
					bmat.normal_scale = 0.85
				dup_mesh.surface_set_material(si, bmat)
				any_patched = true
			elif _foliage_shader != null and (mnm.contains("leaves") or mnm.contains("needles") or mnm.contains("fronds") or mnm.contains("blades") or mnm.contains("flora") or bm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED):
				var smat := ShaderMaterial.new()
				smat.shader = _foliage_shader
				var tex: Texture2D = bm.albedo_texture if bm.albedo_texture != null else _fallback_white
				smat.set_shader_parameter("albedo_tex", tex)
				smat.set_shader_parameter("canopy_center_y", cy)
				smat.set_shader_parameter("canopy_radius", crad)
				dup_mesh.surface_set_material(si, smat)
				any_patched = true
	var out_m: Mesh = dup_mesh if any_patched else mesh_res
	_foliage_mat_cache[ckey] = out_m
	return out_m

func _get_or_build_rock_convex_shape(res_rk: String) -> Shape3D:
	if _rock_convex_cache.has(res_rk):
		return _rock_convex_cache[res_rk] as Shape3D
	var ps: PackedScene = _load_scene(res_rk)
	if ps == null:
		return null
	var tmp: Node = ps.instantiate()
	var sms: Array = []
	_collect_meshes_with_local_xform(tmp, Transform3D.IDENTITY, sms)
	tmp.free()
	if sms.is_empty():
		return null
	var m: Mesh = (sms[0] as Dictionary)["mesh"] as Mesh
	if m == null:
		return null
	var cvx: ConvexPolygonShape3D = m.create_convex_shape(true, true)
	if cvx != null:
		_rock_convex_cache[res_rk] = cvx
	return cvx

func _fix_barrier_net_material_recursive(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for si in range(mi.mesh.get_surface_count()):
				var mat: Material = mi.get_active_material(si)
				if mat is BaseMaterial3D:
					var bm := mat as BaseMaterial3D
					if bm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or bm.resource_name.to_lower().contains("net") or bm.resource_name.to_lower().contains("mesh"):
						var dup := bm.duplicate() as BaseMaterial3D
						dup.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
						dup.alpha_scissor_threshold = 0.35
						dup.cull_mode = BaseMaterial3D.CULL_DISABLED
						mi.set_surface_override_material(si, dup)
	for ch in node.get_children():
		_fix_barrier_net_material_recursive(ch)

func get_waypoint_pose(idx: int) -> Dictionary:
	if not _wp_poses_cached.is_empty():
		return _wp_poses_cached[clampi(idx, 0, _wp_poses_cached.size() - 1)]
	return TGU.get_waypoint_pose(current_track_data, idx)

func get_start_spawn(slot: int = 1) -> Transform3D:
	var spawns: Array = current_track_data.get("rider_spawns_12", []) as Array
	if spawns.is_empty():
		var p0: Dictionary = get_waypoint_pose(2)
		var f0: Vector3 = p0["fwd"] as Vector3
		f0.y = 0.0
		return Transform3D(Basis.looking_at(f0.normalized(), Vector3.UP), (p0["pos"] as Vector3) + Vector3(0.0, 0.72, 0.0))
	var idx: int = clampi(slot - 1, 0, spawns.size() - 1)
	var sp: Dictionary = spawns[idx] as Dictionary
	var pos: Vector3 = TGU.blender_to_godot(sp["pos"] as Array) + Vector3(0.0, 0.65, 0.0)
	var yaw: float = float(sp.get("rot_z", 0.0))
	return Transform3D(Basis(Vector3.UP, yaw), pos)

func get_checkpoints() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var cps: Array = current_track_data.get("checkpoints", []) as Array
	for cp_v in cps:
		var cp: Dictionary = cp_v as Dictionary
		out.append({
			"name": String(cp.get("name", "CP")),
			"pos": TGU.blender_to_godot(cp["pos"] as Array),
			"t": float(cp.get("t", 0.0)),
		})
	return out

func find_nearest_waypoint_idx(world_pos: Vector3) -> int:
	return TGU.find_nearest_waypoint_idx(_wp_positions_godot, world_pos)

func find_nearest_waypoint_idx_hint(world_pos: Vector3, hint_idx: int) -> int:
	return TGU.find_nearest_waypoint_idx_hint(_wp_positions_godot, world_pos, hint_idx)

func get_map_art_profile(map_id: String = "") -> Dictionary:
	var target_id: String = current_map_id if map_id.is_empty() else map_id
	return WCB_SCRIPT.get_profile(target_id)

func get_default_weather(map_id: String = "") -> String:
	var prof: Dictionary = get_map_art_profile(map_id)
	return String(prof.get("default_weather", "clear"))

func get_track_progress_01(world_pos: Vector3) -> float:
	if _wp_positions_godot.size() < 2:
		return 0.0
	var idx: int = find_nearest_waypoint_idx_hint(world_pos, _last_prog_wp_idx)
	_last_prog_wp_idx = idx
	return clampf(float(idx) / float(_wp_positions_godot.size() - 1), 0.0, 1.0)

func get_finish_arena_info() -> Dictionary:
	return _finish_arena_info

func _xf_rel_to_root(node: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != current_root and cur is Node3D:
		xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf

func _fix_horizon_mountains(inst: Node, bounds_half: float, finish_y: float) -> bool:
	var h_sc: float = maxf(1.0, (bounds_half + 240.0) / 1280.0)
	var all_ok: bool = true
	var stack: Array[Node] = [inst]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and n.name.to_lower().contains("horizon"):
			var hmi := n as MeshInstance3D
			hmi.scale = Vector3(h_sc, 1.0, h_sc)
			var parent_y: float = 0.0
			if hmi.get_parent() is Node3D:
				parent_y = _xf_rel_to_root(hmi.get_parent() as Node3D).origin.y
			var lp: Vector3 = hmi.position
			hmi.position = Vector3(lp.x, (finish_y - 18.0) - parent_y, lp.z)
			hmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var world_y: float = _xf_rel_to_root(hmi).origin.y
			if world_y > finish_y:
				all_ok = false
		for ch in n.get_children():
			stack.append(ch)
	return all_ok

func _is_pt_clear_of_water_roads(wx: float, wz: float, water_check_wps: Array[Vector4]) -> bool:
	for rec in water_check_wps:
		var dx: float = wx - rec.x
		var dz: float = wz - rec.y
		var min_d: float = rec.z
		if dx * dx + dz * dz < min_d * min_d:
			return false
	return true

func _filter_water_meshes(water_meshes: Array[MeshInstance3D], ext_start_i: int) -> bool:
	_lake_bounds_list.clear()
	_lake_tris_world.clear()
	if water_meshes.is_empty():
		return true

	# Precompute waypoints to avoid: (a) any wp <= _effective_water_y + 3.5, (b) ALL extended wps >= ext_start_i - 8
	var wps: Array = current_track_data.get("waypoints", []) as Array
	var water_check_wps: Array[Vector4] = [] # (x, z, clear_r, wp_y)
	for wi in range(_wp_positions_godot.size()):
		var wp_p: Vector3 = _wp_positions_godot[wi]
		var hw: float = float((wps[wi] as Dictionary).get("width_m", 11.0)) * 0.5 if (wi < wps.size() and wps[wi] is Dictionary) else 6.0
		var is_ext: bool = (ext_start_i > 0 and wi >= ext_start_i - 8)
		if is_ext or wp_p.y <= _effective_water_y + 3.5:
			water_check_wps.append(Vector4(wp_p.x, wp_p.z, hw + 26.0, wp_p.y))

	for w_mi in water_meshes:
		if w_mi == null or w_mi.mesh == null or w_mi.mesh.get_surface_count() < 1:
			continue
		var xf: Transform3D = _xf_rel_to_root(w_mi)
		var arrs: Array = w_mi.mesh.surface_get_arrays(0)
		if arrs.size() <= Mesh.ARRAY_VERTEX:
			continue
		var src_v: PackedVector3Array = arrs[Mesh.ARRAY_VERTEX] as PackedVector3Array
		if src_v.is_empty():
			w_mi.visible = false
			continue
		var src_n: PackedVector3Array = arrs[Mesh.ARRAY_NORMAL] if (arrs.size() > Mesh.ARRAY_NORMAL and arrs[Mesh.ARRAY_NORMAL] is PackedVector3Array) else PackedVector3Array()
		var src_uv: PackedVector2Array = arrs[Mesh.ARRAY_TEX_UV] if (arrs.size() > Mesh.ARRAY_TEX_UV and arrs[Mesh.ARRAY_TEX_UV] is PackedVector2Array) else PackedVector2Array()
		var src_i: PackedInt32Array = arrs[Mesh.ARRAY_INDEX] if (arrs.size() > Mesh.ARRAY_INDEX and arrs[Mesh.ARRAY_INDEX] is PackedInt32Array) else PackedInt32Array()
		var has_n: bool = src_n.size() == src_v.size()
		var has_uv: bool = src_uv.size() == src_v.size()
		var use_idx: bool = src_i.size() >= 3
		var tri_count: int = (src_i.size() / 3) if use_idx else (src_v.size() / 3)

		var out_v := PackedVector3Array()
		var out_n := PackedVector3Array()
		var out_uv := PackedVector2Array()
		var has_aabb: bool = false
		var lake_aabb := AABB()

		for ti in range(tri_count):
			var i0: int = src_i[ti * 3] if use_idx else (ti * 3)
			var i1: int = src_i[ti * 3 + 1] if use_idx else (ti * 3 + 1)
			var i2: int = src_i[ti * 3 + 2] if use_idx else (ti * 3 + 2)
			var v0: Vector3 = src_v[i0]
			var v1: Vector3 = src_v[i1]
			var v2: Vector3 = src_v[i2]
			var w0: Vector3 = xf * v0
			var w1: Vector3 = xf * v1
			var w2: Vector3 = xf * v2
			var wc: Vector3 = (w0 + w1 + w2) * 0.3333333

			# Must lie strictly inside upper-mountain alpine lake basin (< 760 m)
			if maxf(absf(w0.x), absf(w0.z)) >= 760.0 or maxf(absf(w1.x), absf(w1.z)) >= 760.0 or maxf(absf(w2.x), absf(w2.z)) >= 760.0 or maxf(absf(wc.x), absf(wc.z)) >= 760.0:
				continue

			# Must stay at least half_w + 26.0 m horizontally clear of any low road or extended road!
			if not _is_pt_clear_of_water_roads(wc.x, wc.z, water_check_wps):
				continue
			if not _is_pt_clear_of_water_roads(w0.x, w0.z, water_check_wps):
				continue
			if not _is_pt_clear_of_water_roads(w1.x, w1.z, water_check_wps):
				continue
			if not _is_pt_clear_of_water_roads(w2.x, w2.z, water_check_wps):
				continue
			var m01: Vector3 = (w0 + w1) * 0.5
			var m12: Vector3 = (w1 + w2) * 0.5
			var m20: Vector3 = (w2 + w0) * 0.5
			if not _is_pt_clear_of_water_roads(m01.x, m01.z, water_check_wps) or not _is_pt_clear_of_water_roads(m12.x, m12.z, water_check_wps) or not _is_pt_clear_of_water_roads(m20.x, m20.z, water_check_wps):
				continue

			out_v.append(v0); out_v.append(v1); out_v.append(v2)
			if has_n:
				out_n.append(src_n[i0]); out_n.append(src_n[i1]); out_n.append(src_n[i2])
			else:
				out_n.append(Vector3.UP); out_n.append(Vector3.UP); out_n.append(Vector3.UP)
			if has_uv:
				out_uv.append(src_uv[i0]); out_uv.append(src_uv[i1]); out_uv.append(src_uv[i2])
			_lake_tris_world.append(w0); _lake_tris_world.append(w1); _lake_tris_world.append(w2)
			if not has_aabb:
				lake_aabb = AABB(w0, Vector3.ZERO).expand(w1).expand(w2)
				has_aabb = true
			else:
				lake_aabb = lake_aabb.expand(w0).expand(w1).expand(w2)

		if out_v.is_empty():
			w_mi.visible = false
			w_mi.mesh = null
		else:
			var new_arrs: Array = []
			new_arrs.resize(Mesh.ARRAY_MAX)
			new_arrs[Mesh.ARRAY_VERTEX] = out_v
			new_arrs[Mesh.ARRAY_NORMAL] = out_n
			if has_uv:
				new_arrs[Mesh.ARRAY_TEX_UV] = out_uv
			var filtered := ArrayMesh.new()
			filtered.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, new_arrs)
			w_mi.mesh = filtered
			w_mi.visible = true
			_lake_bounds_list.append(lake_aabb)

	# Audit zero_road_underwater_ok: verify no retained lake triangle sits above any waypoint within half_w + 4.0 m!
	var retained_tris: int = _lake_tris_world.size() / 3
	if retained_tris == 0:
		return true
	for wi in range(_wp_positions_godot.size()):
		var wp_p: Vector3 = _wp_positions_godot[wi]
		var hw: float = float((wps[wi] as Dictionary).get("width_m", 11.0)) * 0.5 if (wi < wps.size() and wps[wi] is Dictionary) else 6.0
		var clr_r: float = hw + 4.0
		var clr_r2: float = clr_r * clr_r
		# Quick AABB reject per lake
		var any_aabb_hit: bool = false
		for lb in _lake_bounds_list:
			if wp_p.x >= lb.position.x - clr_r and wp_p.x <= lb.end.x + clr_r and wp_p.z >= lb.position.z - clr_r and wp_p.z <= lb.end.z + clr_r:
				any_aabb_hit = true
				break
		if not any_aabb_hit:
			continue
		for ti in range(retained_tris):
			var a: Vector3 = _lake_tris_world[ti * 3]
			var b: Vector3 = _lake_tris_world[ti * 3 + 1]
			var c: Vector3 = _lake_tris_world[ti * 3 + 2]
			var max_y: float = maxf(a.y, maxf(b.y, c.y))
			if max_y <= wp_p.y:
				continue
			var min_tx: float = minf(a.x, minf(b.x, c.x)) - clr_r
			var max_tx: float = maxf(a.x, maxf(b.x, c.x)) + clr_r
			var min_tz: float = minf(a.z, minf(b.z, c.z)) - clr_r
			var max_tz: float = maxf(a.z, maxf(b.z, c.z)) + clr_r
			if wp_p.x < min_tx or wp_p.x > max_tx or wp_p.z < min_tz or wp_p.z > max_tz:
				continue
			var cen := (a + b + c) * 0.3333333
			for pt in [a, b, c, cen]:
				var ddx: float = wp_p.x - pt.x
				var ddz: float = wp_p.z - pt.z
				if ddx * ddx + ddz * ddz <= clr_r2:
					return false
	return true

func get_pothole_interaction_at(world_pos: Vector3) -> Dictionary:
	var phs: Array = current_track_data.get("_road_potholes", []) as Array
	for pv in phs:
		if not (pv is Dictionary):
			continue
		var pd: Dictionary = pv as Dictionary
		var pp: Vector3 = pd.get("pos", Vector3.ZERO) as Vector3
		var pr: float = float(pd.get("radius", 1.8))
		var dx: float = world_pos.x - pp.x
		var dz: float = world_pos.z - pp.z
		var d2: float = dx * dx + dz * dz
		if d2 <= pr * pr and world_pos.y <= pp.y + 0.16 and world_pos.y >= pp.y - 1.2:
			return {"in_pothole": true, "r_norm": sqrt(d2) / maxf(0.1, pr), "depth_m": float(pd.get("depth_m", 0.14))}
	return {"in_pothole": false, "r_norm": 1.0, "depth_m": 0.0}

func get_water_depth_at(world_pos: Vector3) -> float:
	# 1a. Flowing mountain rivers crossing road (0.24..0.36 m deep — heavy drag + splashes, jumpable cleanly!)
	for ford_v in _water_fords:
		if ford_v is Dictionary:
			var f: Dictionary = ford_v as Dictionary
			var fpos: Vector3 = f.get("pos", Vector3.ZERO) as Vector3
			var kind_f: String = String(f.get("kind", "ford"))
			if kind_f == "river":
				var fwd_r: Vector3 = f.get("fwd", Vector3.FORWARD) as Vector3
				var rgt_r: Vector3 = f.get("rgt", Vector3.RIGHT) as Vector3
				var rel := Vector3(world_pos.x - fpos.x, 0.0, world_pos.z - fpos.z)
				var al: float = absf(rel.dot(fwd_r))
				var aw: float = absf(rel.dot(rgt_r))
				var hlen: float = float(f.get("half_len", 3.6))
				var hwid: float = float(f.get("half_w", 6.5))
				var d_max_r: float = float(f.get("depth_m", 0.34))
				if al <= hlen and aw <= hwid and world_pos.y <= fpos.y + d_max_r + 0.08 and world_pos.y >= fpos.y - 1.5:
					var bank_fall: float = clampf(1.0 - maxf(0.0, (al / maxf(0.5, hlen)) - 0.65) / 0.35, 0.35, 1.0)
					return minf(0.38, d_max_r * bank_fall)
			else:
				var frad: float = float(f.get("radius", 10.5))
				var fwy: float = float(f.get("water_y", fpos.y + 0.22))
				var dx: float = world_pos.x - fpos.x
				var dz: float = world_pos.z - fpos.z
				var d2: float = dx * dx + dz * dz
				if d2 <= frad * frad:
					var falloff: float = clampf(1.0 - (sqrt(d2) / maxf(1.0, frad)) * 0.45, 0.25, 1.0)
					return minf(0.24, maxf(0.0, fwy - world_pos.y) * falloff)
	# 1b. Shallow organic road pothole puddles (0.14 m splash depth)
	var ph: Dictionary = get_pothole_interaction_at(world_pos)
	if bool(ph.get("in_pothole", false)):
		return float(ph.get("depth_m", 0.14)) * (1.0 - clampf(float(ph.get("r_norm", 0.0)), 0.0, 1.0) * 0.4)
	# 2. Retained upper-mountain alpine lake basin (never triggers on roads or bridges!)
	if world_pos.y < _effective_water_y and not _lake_bounds_list.is_empty():
		for lb in _lake_bounds_list:
			if world_pos.x >= lb.position.x and world_pos.x <= lb.end.x and world_pos.z >= lb.position.z and world_pos.z <= lb.end.z:
				if _is_clear_of_road(world_pos.x, world_pos.z, 2.0):
					return maxf(0.0, _effective_water_y - world_pos.y)
	# 3. Outer valley water expanse beyond course perimeter
	if world_pos.y < _valley_water_y and maxf(absf(world_pos.x), absf(world_pos.z)) > current_map_bounds_half - 100.0:
		return _valley_water_y - world_pos.y
	return 0.0

func is_out_of_bounds(world_pos: Vector3) -> bool:
	var limit: float = maxf(100.0, current_map_bounds_half - 42.0)
	return absf(world_pos.x) > limit or absf(world_pos.z) > limit