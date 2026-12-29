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
var _current_catalog_entry: Dictionary = {}
var _current_profile: Dictionary = {}
var _last_max_tree_h: float = 0.0
var _lod_scale: float = 1.0
var _veg_density: float = 1.0
var _road_grid: Dictionary = {}
const ROAD_CELL_M: float = 24.0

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

	current_root = Node3D.new()
	current_root.name = map_id
	add_child(current_root)

	var inst := scene_res.instantiate() as Node3D
	inst.name = "TerrainAndTrack"
	inst.position.y = base_mountain_lift_y
	current_root.add_child(inst)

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

	# Carve natural exit canyon pass through base TerrainMesh where the 22 km road exits the base square!
	var ext_start_i: int = int(current_track_data.get("ext_start_wp_idx", -1))
	for t_mi in terrain_meshes:
		if ext_start_i > 0:
			_carve_base_terrain_for_extended_road(t_mi, ext_start_i, base_mountain_lift_y)
		_add_trimesh_collision(t_mi, LAYER_TERRAIN)
		_build_terrain_occluder(t_mi)
		_build_chunked_terrain_visuals(t_mi, terrain_mat)
	var ext_track_len_m: float = float(ext_stats.get("total_length_m", current_track_data.get("track_length_3d_m", 0.0)))
	var ext_road_loops: int = int(ext_stats.get("road_loops", 0))
	var ext_cliff_chutes: int = int(ext_stats.get("cliff_chutes", 0))
	var ext_self_overlaps: int = int(ext_stats.get("self_overlaps", 0))
	var ext_road_intrusions: int = int(ext_stats.get("ext_road_intrusions", 0))
	var ext_c_turns: int = int(ext_stats.get("c_turns", 0))
	var ext_u_turns: int = int(ext_stats.get("u_turns", 0))
	var ext_s_chicanes: int = int(ext_stats.get("s_chicanes", 0))

	# Keep upper mountain glacial lake flush inside its alpine bowl (never submerged over base TrackRibbon!)
	var raw_water_z: float = float(current_track_data.get("water_z_m", 14.2))
	_effective_water_y = raw_water_z
	if raw_water_z > base_min_road_y - 1.5:
		var shift_y: float = (base_min_road_y - 1.8) - raw_water_z
		_effective_water_y = base_min_road_y - 1.8
		for w_mi in water_meshes:
			w_mi.position.y += shift_y
	current_track_data["_effective_water_y"] = _effective_water_y
	terrain_mat.set_shader_parameter("shoreline_y", _effective_water_y)

	WCB_SCRIPT.build_continuous_world_skirt(current_root, current_track_data, profile)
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
		_map_accent_color
	)
	last_load_stats["track_length_m"] = ext_track_len_m
	last_load_stats["road_loops"] = ext_road_loops
	last_load_stats["cliff_chutes"] = ext_cliff_chutes
	last_load_stats["self_overlaps"] = ext_self_overlaps
	last_load_stats["ext_road_intrusions"] = ext_road_intrusions
	last_load_stats["c_turns"] = ext_c_turns
	last_load_stats["u_turns"] = ext_u_turns
	last_load_stats["s_chicanes"] = ext_s_chicanes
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
	for i in range(_wp_positions_godot.size()):
		var p: Vector3 = _wp_positions_godot[i]
		var hw: float = 6.2
		if i < wps.size() and wps[i] is Dictionary:
			hw = float((wps[i] as Dictionary).get("width_m", 12.0)) * 0.5
		if i <= 10:
			hw = maxf(hw, 14.0)
		elif i >= _wp_positions_godot.size() - 18:
			hw = maxf(hw, 28.0)
		var cx: int = int(floor(p.x / ROAD_CELL_M))
		var cz: int = int(floor(p.z / ROAD_CELL_M))
		var ck: int = (cx + 2048) * 4096 + (cz + 2048)
		if not _road_grid.has(ck):
			_road_grid[ck] = []
		(_road_grid[ck] as Array).append(Vector3(p.x, p.z, hw))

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
				var v: Vector3 = item_v as Vector3
				var r: float = v.z + extra_margin
				var ddx: float = wx - v.x
				var ddz: float = wz - v.y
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
				if has_wpts:
					wpts[i] = Vector3(0.0, -9999.0, 0.0)
		if has_wpts:
			et_mmi.set_meta("inst_world_pts", wpts)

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
			var hard_r: float = cp.w + 11.0
			var soft_r: float = cp.w + 36.0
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
	for holder_nm in ["Trees_ChunkedMM", "Shrubs_ChunkedMM", "Rocks_ChunkedMM", "TrackEdgeUnderstory"]:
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
							if has_wpts:
								wpts[i] = Vector3(0.0, -9999.0, 0.0)
							break
			if has_wpts:
				mmi.set_meta("inst_world_pts", wpts)
	var ext_h := current_root.get_node_or_null("Extended22kmCanyon")
	if ext_h != null:
		for c_node in ext_h.get_children():
			var et_mmi := c_node.get_node_or_null("ExtTreesMM") as MultiMeshInstance3D
			if et_mmi == null or et_mmi.multimesh == null:
				continue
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
							if has_ewpts:
								ewpts[i] = Vector3(0.0, -9999.0, 0.0)
							break
			if has_ewpts:
				et_mmi.set_meta("inst_world_pts", ewpts)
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

func apply_lod_scale(scale_val: float) -> void:
	_lod_scale = clampf(scale_val, 0.75, 2.5)
	if current_root == null:
		return
	for holder_nm in ["Trees_ChunkedMM", "Shrubs_ChunkedMM", "Rocks_ChunkedMM", "TrackEdgeUnderstory", "TrackGuardrails", "BarriersBatchedMM", "RaceAudience", "Architecture", "Chairlifts"]:
		var h: Node = current_root.get_node_or_null(holder_nm)
		if h == null:
			continue
		for ch in h.get_children():
			if ch is GeometryInstance3D:
				var gi := ch as GeometryInstance3D
				if not gi.has_meta("base_vis_end"):
					gi.set_meta("base_vis_end", gi.visibility_range_end)
					gi.set_meta("base_vis_begin", gi.visibility_range_begin)
				var b_end: float = float(gi.get_meta("base_vis_end", gi.visibility_range_end))
				var b_beg: float = float(gi.get_meta("base_vis_begin", gi.visibility_range_begin))
				if b_end > 0.0:
					gi.visibility_range_end = b_end * _lod_scale
				if b_beg > 0.0:
					gi.visibility_range_begin = b_beg * _lod_scale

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
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if enable_sh else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func resnap_audience_to_ground() -> int:
	if current_root == null or not is_inside_tree():
		return 0
	return int(AUD_SCRIPT.resnap_to_ground(current_root, get_world_3d()))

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
				var inst_xf: Transform3D = mm.get_instance_transform(idx)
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
				mm.set_instance_transform(idx, base_xf * local_xf)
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

	# 2. Ground-snap ALL tree MultiMesh instances (impostors copy snapped base transforms from LOD0!)
	var trees_snapped: int = 0
	var trees_holder: Node = current_root.get_node_or_null("Trees_ChunkedMM")
	if trees_holder != null:
		for ch in trees_holder.get_children():
			if not (ch is MultiMeshInstance3D):
				continue
			var mmi := ch as MultiMeshInstance3D
			var mm: MultiMesh = mmi.multimesh
			if mm == null:
				continue
			if bool(mmi.get_meta("is_impostor", false)):
				var l0_node := mmi.get_meta("lod0_node", null) as MultiMeshInstance3D
				if l0_node != null and l0_node.multimesh != null:
					var l0_inv: Transform3D = (l0_node.get_meta("local_xf", Transform3D.IDENTITY) as Transform3D).affine_inverse()
					var cnt: int = mini(mm.instance_count, l0_node.multimesh.instance_count)
					for idx in range(cnt):
						mm.set_instance_transform(idx, l0_node.multimesh.get_instance_transform(idx) * l0_inv)
				continue
			var local_xf: Transform3D = mmi.get_meta("local_xf", Transform3D.IDENTITY) as Transform3D
			var local_inv: Transform3D = local_xf.affine_inverse()
			for idx in range(mm.instance_count):
				var inst_xf: Transform3D = mm.get_instance_transform(idx)
				if inst_xf.origin.y < -5000.0:
					continue
				var base_xf: Transform3D = inst_xf * local_inv
				var world_pt: Vector3 = mmi.position + base_xf.origin
				q_terr.from = Vector3(world_pt.x, world_pt.y + 35.0, world_pt.z)
				q_terr.to = Vector3(world_pt.x, world_pt.y - 45.0, world_pt.z)
				var hit_t: Dictionary = space.intersect_ray(q_terr)
				if not hit_t.is_empty():
					base_xf.origin.y = (hit_t["position"] as Vector3).y - 0.30 - mmi.position.y
					trees_snapped += 1
				mm.set_instance_transform(idx, base_xf * local_xf)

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
				q_terr.from = Vector3(cs.position.x, cs.position.y + 35.0, cs.position.z)
				q_terr.to = Vector3(cs.position.x, cs.position.y - 45.0, cs.position.z)
				var thit: Dictionary = space.intersect_ray(q_terr)
				if not thit.is_empty():
					cs.position.y = (thit["position"] as Vector3).y - 0.30 + 2.8 * sc_t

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
				var inst_xf: Transform3D = mm.get_instance_transform(idx)
				if inst_xf.origin.y < -5000.0:
					continue
				var base_xf: Transform3D = inst_xf * local_inv
				var world_pt: Vector3 = mmi.position + base_xf.origin
				q_terr.from = Vector3(world_pt.x, world_pt.y + 30.0, world_pt.z)
				q_terr.to = Vector3(world_pt.x, world_pt.y - 40.0, world_pt.z)
				var hit_s: Dictionary = space.intersect_ray(q_terr)
				if not hit_s.is_empty():
					base_xf.origin.y = (hit_s["position"] as Vector3).y - 0.14 - mmi.position.y
					shrubs_snapped += 1
				mm.set_instance_transform(idx, base_xf * local_xf)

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

	var obs_positions: Array = obs_stats.get("obstacle_positions", []) as Array
	# 5a. Clear any trees, shrubs, or understory within 22 m of EVERY mega ramp / tabletop / cliff drop!
	_clear_vegetation_around_obstacles(obs_positions, 22.0)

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

	# 6. Ground-snap extra track-edge understory & towering corridor MultiMeshes (impostors copy LOD0!)
	var edge_holder: Node = current_root.get_node_or_null("TrackEdgeUnderstory")
	if edge_holder != null:
		for ch in edge_holder.get_children():
			if not (ch is MultiMeshInstance3D):
				continue
			var mmi := ch as MultiMeshInstance3D
			var mm: MultiMesh = mmi.multimesh
			if mm == null:
				continue
			if bool(mmi.get_meta("is_impostor", false)):
				var l0_node := mmi.get_meta("lod0_node", null) as MultiMeshInstance3D
				if l0_node != null and l0_node.multimesh != null:
					var l0_inv: Transform3D = (l0_node.get_meta("local_xf", Transform3D.IDENTITY) as Transform3D).affine_inverse()
					var cnt: int = mini(mm.instance_count, l0_node.multimesh.instance_count)
					for idx in range(cnt):
						mm.set_instance_transform(idx, l0_node.multimesh.get_instance_transform(idx) * l0_inv)
				continue
			var local_xf: Transform3D = mmi.get_meta("local_xf", Transform3D.IDENTITY) as Transform3D
			var local_inv: Transform3D = local_xf.affine_inverse()
			var y_off: float = float(mmi.get_meta("y_sink", -0.18))
			for idx in range(mm.instance_count):
				var inst_xf: Transform3D = mm.get_instance_transform(idx)
				if inst_xf.origin.y < -5000.0:
					continue
				var base_xf: Transform3D = inst_xf * local_inv
				var world_pt: Vector3 = mmi.position + base_xf.origin
				q_terr.from = Vector3(world_pt.x, world_pt.y + 30.0, world_pt.z)
				q_terr.to = Vector3(world_pt.x, world_pt.y - 40.0, world_pt.z)
				var eh: Dictionary = space.intersect_ray(q_terr)
				if not eh.is_empty():
					base_xf.origin.y = (eh["position"] as Vector3).y + y_off - mmi.position.y
				mm.set_instance_transform(idx, base_xf * local_xf)

	return rocks_snapped

func set_puddle_sky_reflect(col: Color) -> void:
	if road_material != null:
		road_material.set_shader_parameter("puddle_sky_reflect", col)

func _build_terrain_material(entry: Dictionary) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load(TERRAIN_SHADER_PATH) as Shader
	var maps: Dictionary = entry.get("textures", {}) as Dictionary
	mat.set_shader_parameter("splatmap_1", _load_tex(String(maps.get("splatmap_1", ""))))
	mat.set_shader_parameter("splatmap_2", _load_tex(String(maps.get("splatmap_2", ""))))
	mat.set_shader_parameter("macro_albedo", _load_tex(String(maps.get("macro_albedo", ""))))
	mat.set_shader_parameter("tex_track_albedo", _load_tex("res://assets/open_assets/polyhaven/bicolour_gravel/textures/bicolour_gravel_diff_2k.jpg") if ResourceLoader.exists("res://assets/open_assets/polyhaven/bicolour_gravel/textures/bicolour_gravel_diff_2k.jpg") else _load_tex(String(maps.get("track_albedo", ""))))
	mat.set_shader_parameter("tex_rock_albedo", _load_tex(String(maps.get("rock_albedo", ""))))
	mat.set_shader_parameter("tex_forest_albedo", _load_tex("res://assets/open_assets/polyhaven/forrest_ground_01/textures/forrest_ground_01_diff_2k.jpg") if ResourceLoader.exists("res://assets/open_assets/polyhaven/forrest_ground_01/textures/forrest_ground_01_diff_2k.jpg") else _load_tex(String(maps.get("forest_albedo", ""))))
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
	mat.set_shader_parameter("tex_track_albedo", _load_tex("res://assets/open_assets/polyhaven/bicolour_gravel/textures/bicolour_gravel_diff_2k.jpg") if ResourceLoader.exists("res://assets/open_assets/polyhaven/bicolour_gravel/textures/bicolour_gravel_diff_2k.jpg") else _load_tex(String(maps.get("track_albedo", ""))))
	mat.set_shader_parameter("tex_track_normal", _load_tex("res://assets/open_assets/polyhaven/bicolour_gravel/textures/bicolour_gravel_nor_gl_2k.jpg", "normal") if ResourceLoader.exists("res://assets/open_assets/polyhaven/bicolour_gravel/textures/bicolour_gravel_nor_gl_2k.jpg") else _load_tex(String(maps.get("track_normal", "")), "normal"))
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
			mi.position.y += 0.06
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
		b_inst.name = "RegionalBridge"
		b_inst.position = t_pos + Vector3(0.0, 0.04, 0.0)
		b_inst.basis = Basis(Vector3.UP, bridge_yaw)
		_add_collision_recursive(b_inst, LAYER_ROAD)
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
		for b_side in [-2.6, 2.6]:
			var bp_mi := MeshInstance3D.new()
			bp_mi.mesh = b_post_mesh
			bp_mi.material_override = b_post_mat
			bp_mi.position = Vector3(float(b_side), 1.3, -4.5)
			bp_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			b_inst.add_child(bp_mi)
			var bl_mi := MeshInstance3D.new()
			bl_mi.mesh = b_lamp_mesh
			bl_mi.material_override = b_led_mat
			bl_mi.position = Vector3(float(b_side), 2.68, -4.5)
			bl_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			b_inst.add_child(bl_mi)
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
		b_inst.add_child(br_omni)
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
	var trees_spawned: int = _spawn_chunked_multimesh_group("Trees", tree_recs, 2100, 96.0, true, 8)
	var shrubs_spawned: int = _spawn_chunked_multimesh_group("Shrubs", shrub_recs, 720, 96.0, false, 6)
	var rocks_spawned: int = _spawn_chunked_multimesh_group("Rocks", rock_recs, 240, 220.0, false, 5, -0.45)
	var walls_spawned: int = _spawn_chunked_multimesh_group("Walls", wall_recs, 140, 200.0, false, 4)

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
				tree_col_holder.add_child(chunk_sb)
				t_chunks[ckey] = chunk_sb
			var cs_t := CollisionShape3D.new()
			var cyl_t := CylinderShape3D.new()
			cyl_t.radius = clampf(0.32 * sc_t, 0.26, 0.78)
			cyl_t.height = 8.5 * sc_t
			cs_t.shape = cyl_t
			cs_t.position = t_pos + Vector3(0.0, 3.6 * sc_t, 0.0)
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
		if not _is_clear_of_road(r_pos.x, r_pos.z, 2.4):
			continue
		var sc_rk: float = float(rec.get("scale", 1.0))
		var yaw_rk: float = float(rec.get("rot_z", 0.0))
		var sb := StaticBody3D.new()
		sb.collision_layer = LAYER_OBSTACLES
		sb.collision_mask = 0
		sb.position = r_pos + Vector3(0.0, -0.45 * sc_rk, 0.0)
		sb.basis = Basis(Vector3.UP, yaw_rk).scaled(Vector3(sc_rk, sc_rk, sc_rk))
		sb.set_meta("rock_scale", sc_rk)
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
		var ps: PackedScene = _load_scene(_asset_to_res(String(rec.get("asset", ""))))
		if ps == null:
			continue
		var a_inst := ps.instantiate() as Node3D
		var a_pos: Vector3 = TGU.blender_to_godot(rec["pos"] as Array)
		var yaw_a: float = float(rec.get("rot_z", 0.0))
		var sc_a: float = float(rec.get("scale", 1.0))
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
		var ps: PackedScene = _load_scene(_asset_to_res(String(rec.get("asset", ""))))
		if ps == null:
			continue
		var l_inst := ps.instantiate() as Node3D
		var l_pos: Vector3 = TGU.blender_to_godot(rec["pos"] as Array)
		var yaw_l: float = float(rec.get("rot_z", 0.0))
		var sc_l: float = float(rec.get("scale", 1.0))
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
	# 1. Dense towering corridor trees flanking track edges (+520 trees, strictly road-cleared across ALL switchbacks!)
	for ti in range(520):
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
		for si in range(280):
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

	# 2. Super lush mid-tier bushes & native ferns (+900 road-cleared instances!)
	if not valid_flora.is_empty():
		for fi in range(900):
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
			var dist_lat: float = half_w + rng.randf_range(2.2, 14.5)
			var cand_f: Vector3 = wpos + rgt * (side_s * dist_lat)
			if not _is_clear_of_road(cand_f.x, cand_f.z, 1.8):
				continue
			var fp: String = valid_flora[rng.randi() % valid_flora.size()]
			var sc: float = rng.randf_range(0.88, 1.65) if not fp.contains("TreeFern") else rng.randf_range(0.95, 1.50)
			var b := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc, sc, sc))
			((flora_chunks[fp] as Array)[seg] as Array).append(Transform3D(b, cand_f))

	# 2b. Dense 3D Verge Botanical Grass-Tuft Carpet (+1,800 fuller road-cleared alpha-masked tufts!)
	for gi in range(1800):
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

	# 4. Trailside scatter boulders (+130 road-cleared decimated photo-scanned boulders!)
	for bi in range(130):
		var wi: int = rng.randi_range(10, wi_max)
		if abs(wi - bridge_idx) < 7:
			continue
		var seg: int = clampi(wi * UNDERSTORY_SEGS / wps.size(), 0, UNDERSTORY_SEGS - 1)
		var pose: Dictionary = get_waypoint_pose(wi)
		var wpos: Vector3 = pose["pos"] as Vector3
		var rgt: Vector3 = pose["right"] as Vector3
		rgt.y = 0.0
		rgt = rgt.normalized() if rgt.length_squared() > 0.01 else Vector3.RIGHT
		var half_w: float = float(pose.get("width_m", 10.0)) * 0.5
		var side_s: float = -1.0 if (bi % 2 == 0) else 1.0
		var dist_lat: float = half_w + rng.randf_range(3.0, 13.5)
		var cand_b: Vector3 = wpos + rgt * (side_s * dist_lat)
		if not _is_clear_of_road(cand_b.x, cand_b.z, 2.6):
			continue
		var sc_b := Vector3(rng.randf_range(0.7, 1.8), rng.randf_range(0.5, 1.25), rng.randf_range(0.7, 1.7))
		var b_b := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(sc_b)
		(boulder_chunks[seg] as Array).append(Transform3D(b_b, cand_b))

	# Emit chunk-centered MultiMeshInstance3Ds (full 3D corridor trees up to 100m + seamless impostors beyond!)
	for tp in valid_trees:
		var seg_arr: Array = tree_chunks[tp] as Array
		for seg in range(UNDERSTORY_SEGS):
			_emit_edge_glb_multimesh(holder, tp, seg_arr[seg] as Array, 100.0, false, -0.35, true)
	for fp in valid_flora:
		var seg_arr_f: Array = flora_chunks[fp] as Array
		for seg in range(UNDERSTORY_SEGS):
			_emit_edge_glb_multimesh(holder, fp, seg_arr_f[seg] as Array, 74.0, false, -0.14, false)

	# Build shared 3-crossed-blade curved 3D grass tuft mesh (18 tris/clump)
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

	var boulder_gltf := "res://assets/open_assets/optimized/boulder_01_opt.glb"
	if ResourceLoader.exists(boulder_gltf):
		for seg in range(UNDERSTORY_SEGS):
			_emit_edge_glb_multimesh(holder, boulder_gltf, boulder_chunks[seg] as Array, 80.0, false, -0.18, false)
	else:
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
		mmi.position = avg_pos
		mmi.multimesh = mm
		mmi.visibility_range_end = vis_end + chunk_r
		if with_impostor:
			mmi.visibility_range_end_margin = 10.0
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
			immi.position = avg_pos
			immi.multimesh = imm
			immi.visibility_range_begin = maxf(95.0, vis_end - 8.0) + chunk_r
			immi.visibility_range_begin_margin = 10.0
			immi.visibility_range_end = 680.0 + chunk_r
			immi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			immi.set_meta("is_impostor", true)
			immi.set_meta("lod0_node", first_lod0)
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
	var half_b: float = current_map_bounds_half
	var span: float = half_b * 2.0
	var chunk_size: float = maxf(1.0, span / float(num_chunks))

	var buckets: Dictionary = {}
	var total_spawned: int = 0
	var road_margin: float = 5.5 if group_name == "Trees" else (2.4 if group_name == "Rocks" else (2.0 if group_name == "Shrubs" else 0.0))
	for i in range(0, records.size(), step):
		var rec: Dictionary = records[i] as Dictionary
		var res_p: String = _asset_to_res(String(rec.get("asset", "")))
		if res_p.is_empty():
			continue
		var pos: Vector3 = TGU.blender_to_godot(rec["pos"] as Array) + Vector3(0.0, y_sink, 0.0)
		if road_margin > 0.0 and not _is_clear_of_road(pos.x, pos.z, road_margin):
			continue
		var chunk_x: int = clampi(int((pos.x + half_b) / chunk_size), 0, num_chunks - 1)
		var chunk_z: int = clampi(int((pos.z + half_b) / chunk_size), 0, num_chunks - 1)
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
			mmi.set_meta("local_xf", local_xf)
			mmi.set_meta("submesh_idx", sm_idx)
			if group_name == "Trees" or group_name == "Shrubs":
				var patched_mesh: Mesh = _get_foliage_patched_mesh(res_p, sm_idx, mesh_res)
				if patched_mesh != null:
					mm.mesh = patched_mesh
				if group_name == "Trees":
					mmi.visibility_range_begin = 0.0
					mmi.visibility_range_end_margin = 10.0
				# Cast shadows ONLY from trunk/branches (sm_idx == 0) — massive RTX & iGPU shadow speedup!
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if (cast_shadow_near and sm_idx == 0) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
				immi.position = avg_pos
				immi.multimesh = imm
				immi.visibility_range_begin = maxf(95.0, vis_end - 8.0) + chunk_r
				immi.visibility_range_begin_margin = 10.0
				immi.visibility_range_end = 680.0 + chunk_r
				immi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				immi.set_meta("is_impostor", true)
				immi.set_meta("lod0_node", first_lod0_t)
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

func is_out_of_bounds(world_pos: Vector3) -> bool:
	var limit: float = maxf(100.0, current_map_bounds_half - 42.0)
	return absf(world_pos.x) > limit or absf(world_pos.z) > limit