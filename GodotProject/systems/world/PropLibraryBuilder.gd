class_name PropLibraryBuilder
extends RefCounted

## High-HD Modular 3D Prop Ecosystem Builder for Downhill Racing 2027.
## Populates every map post-Jolt-register with strictly grounded, zero-clipping, GPU-instanced
## (MultiMeshInstance3D) props across ALL biome, safety, event, resort, transport, water &
## weather dressing categories, paired with exact AABB-matched tiered hitboxes:
##   - Solid:            "concrete_barrier", "vehicle", "building", "rock", "tree", "prop"
##   - Soft cushioning:  "soft_pad" (foam safety pads, tree wraps, inflatable arches)
##   - Knockable light:  "knockable" (traffic cones, boundary stakes, course poles, warning signs)
## Every placement checks:
##   1. True scaled XZ AABB radius clear of the drivable road corridor + finish arena + loops
##   2. Spatial occupancy grid so NO props clip into each other, ramps, bridges, or rivers
##   3. Real Jolt terrain/road raycast grounding (multi-point for buildings/vehicles)
## Performance: GL Compatibility (OpenGL 3.3) budget — chunked MultiMeshes, ZERO positional shadows,
## shared PBR materials, base_chunk_r / base_vis_dist metadata for MapLoader.apply_lod_scale().

const TGU := preload("res://systems/world/TrackGeoUtil.gd")

const LAYER_ROAD: int = 1
const LAYER_TERRAIN: int = 2
const LAYER_OBSTACLES: int = 4

const PROP_NODE_NAME: String = "HDPropLibrary"
const OCC_CELL_M: float = 8.0

# Cached procedural PBR meshes & materials
static var _mat_cache: Dictionary = {}
static var _mesh_cache: Dictionary = {}
static var _scene_cache: Dictionary = {}
static var _aabb_cache: Dictionary = {}

static func populate_map(
	map_root: Node3D,
	world_3d: World3D,
	track_data: Dictionary,
	map_id: String,
	profile: Dictionary,
	finish_arena_info: Dictionary,
	obs_positions: Array,
	is_clear_fn: Callable
) -> Dictionary:
	if map_root == null or world_3d == null or track_data.is_empty():
		return {"total": 0, "colliders": 0, "categories": 0}

	var prev: Node = map_root.get_node_or_null(PROP_NODE_NAME)
	if prev != null:
		map_root.remove_child(prev)
		prev.queue_free()

	var wps: Array = track_data.get("waypoints", []) as Array
	if wps.size() < 30:
		return {"total": 0, "colliders": 0, "categories": 0}

	var root := Node3D.new()
	root.name = PROP_NODE_NAME
	map_root.add_child(root)

	var space: PhysicsDirectSpaceState3D = world_3d.direct_space_state
	var q_terr := PhysicsRayQueryParameters3D.new()
	q_terr.collision_mask = LAYER_TERRAIN
	q_terr.collide_with_areas = false
	q_terr.collide_with_bodies = true
	var q_any := PhysicsRayQueryParameters3D.new()
	q_any.collision_mask = LAYER_ROAD | LAYER_TERRAIN
	q_any.collide_with_areas = false
	q_any.collide_with_bodies = true

	var rng := RandomNumberGenerator.new()
	rng.seed = absi(map_id.hash()) + 9027
	var accent: Color = profile.get("accent", Color("#38BDF8")) as Color
	var is_snowy: bool = (map_id == "MAP-IND-04")
	var is_stormy: bool = (map_id == "MAP-ENG-06" or map_id == "MAP-BGD-02")
	var is_arid_mix: bool = (map_id == "MAP-ARG-01" or map_id == "MAP-BRA-03")
	var bridge_idx: int = int(track_data.get("bridge_idx", -999))
	var cp_gates: Array = track_data.get("_checkpoint_gates", []) as Array
	var water_fords: Array = track_data.get("_water_fords", []) as Array
	var infra_excl: Array = track_data.get("_infra_excl_xzr", []) as Array
	var guardrail_xz: Array = track_data.get("_guardrail_xz", []) as Array

	# Spatial occupancy grid (stores Vector3(x, z, radius)) preventing prop-prop & prop-feature clipping!
	var occ_grid: Dictionary = {}
	# Reserve mega ramps, bridges, galleries, checkpoints, rivers & guardrail line in occ grid
	for op_v in obs_positions:
		if op_v is Vector3:
			var op: Vector3 = op_v as Vector3
			_occ_add(occ_grid, op.x, op.z, 11.5)
	for ex_v in infra_excl:
		if ex_v is Vector3:
			var ex: Vector3 = ex_v as Vector3
			_occ_add(occ_grid, ex.x, ex.y, maxf(13.0, ex.z))
	for cg_v in cp_gates:
		if cg_v is Dictionary:
			var cpos: Variant = (cg_v as Dictionary).get("pos", null)
			if cpos is Vector3:
				_occ_add(occ_grid, (cpos as Vector3).x, (cpos as Vector3).z, 9.0)
	for wf_v in water_fords:
		if wf_v is Dictionary:
			var fpos: Variant = (wf_v as Dictionary).get("pos", null)
			if fpos is Vector3:
				_occ_add(occ_grid, (fpos as Vector3).x, (fpos as Vector3).z, 12.0)
	for gr_v in guardrail_xz:
		if gr_v is Vector2:
			_occ_add(occ_grid, (gr_v as Vector2).x, (gr_v as Vector2).y, 1.35)

	# Tiered static collision bodies
	var col_bodies: Dictionary = {}
	for k in ["concrete_barrier", "vehicle", "building", "rock", "tree", "prop", "soft_pad", "knockable"]:
		var sb := StaticBody3D.new()
		sb.name = "HDCol_" + k
		sb.collision_layer = LAYER_OBSTACLES
		sb.collision_mask = 0
		sb.set_meta("obstacle_kind", k)
		root.add_child(sb)
		col_bodies[k] = sb

	# Instance buckets: key -> Array[Transform3D]
	var buckets: Dictionary = {}
	var stats := {
		"total": 0,
		"colliders": 0,
		"categories": 0,
		"by_kind": {},
	}
	var count_add := func(cat: String, n: int) -> void:
		stats["total"] = int(stats["total"]) + n
		var bk: Dictionary = stats["by_kind"] as Dictionary
		bk[cat] = int(bk.get(cat, 0)) + n

	var add_inst := func(bname: String, xf: Transform3D) -> void:
		if not buckets.has(bname):
			buckets[bname] = []
		(buckets[bname] as Array).append(xf)

	var try_place_ground := func(cand: Vector3, rad_xz: float, road_extra: float, y_sink: float = -0.04, allow_slope: bool = true, max_corner_drop: float = 0.0) -> Dictionary:
		var eff_road_extra: float = maxf(road_extra, 1.85 if rad_xz >= 0.55 else 1.25)
		if not bool(is_clear_fn.call(cand.x, cand.z, rad_xz + eff_road_extra)):
			return {}
		if not _occ_is_free(occ_grid, cand.x, cand.z, rad_xz):
			return {}
		# Tightly bounded vertical raycast around road elevation prevents snapping onto overhanging cliff ledges!
		q_terr.from = Vector3(cand.x, cand.y + 14.0, cand.z)
		q_terr.to = Vector3(cand.x, cand.y - 18.0, cand.z)
		var h: Dictionary = space.intersect_ray(q_terr)
		if h.is_empty():
			return {}
		var nrm: Vector3 = h.get("normal", Vector3.UP) as Vector3
		if not allow_slope and nrm.y < 0.88:
			return {}
		if allow_slope and nrm.y < 0.72:
			return {}
		var cy0: float = (h["position"] as Vector3).y
		if absf(cy0 - cand.y) > 7.5:
			return {}
		var min_cy: float = cy0
		if max_corner_drop > 0.0:
			var r_c: float = maxf(0.8, rad_xz * 0.85)
			var max_cy: float = cy0
			for sx in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					var cx_p: float = cand.x + float(sx) * r_c
					var cz_p: float = cand.z + float(sz) * r_c
					q_terr.from = Vector3(cx_p, cy0 + 10.0, cz_p)
					q_terr.to = Vector3(cx_p, cy0 - 12.0, cz_p)
					var hc: Dictionary = space.intersect_ray(q_terr)
					if hc.is_empty():
						return {}
					var hy_c: float = (hc["position"] as Vector3).y
					min_cy = minf(min_cy, hy_c)
					max_cy = maxf(max_cy, hy_c)
			if (max_cy - min_cy) > max_corner_drop:
				return {}
		var hy: float = (min_cy if max_corner_drop > 0.0 else cy0) + y_sink - (1.0 - clampf(nrm.y, 0.72, 1.0)) * rad_xz * 0.65
		return {"pos": Vector3(cand.x, hy, cand.z), "normal": nrm, "ground_y": cy0}

	var add_box_col := func(kind: String, xf_center: Transform3D, sz: Vector3) -> void:
		var sb := col_bodies.get(kind, null) as StaticBody3D
		if sb == null:
			return
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = sz
		cs.shape = box
		cs.transform = xf_center
		sb.add_child(cs)
		stats["colliders"] = int(stats["colliders"]) + 1

	var add_cyl_col := func(kind: String, pos_center: Vector3, rad: float, ht: float) -> void:
		var sb := col_bodies.get(kind, null) as StaticBody3D
		if sb == null:
			return
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = rad
		cyl.height = ht
		cs.shape = cyl
		cs.position = pos_center
		sb.add_child(cs)
		stats["colliders"] = int(stats["colliders"]) + 1

	var wps_count: int = wps.size()
	var end_pos: Vector3 = (TGU.get_waypoint_pose(track_data, wps_count - 1)["pos"] as Vector3)

	# Helper for waypoint pose
	var get_p := func(wi: int) -> Dictionary:
		return TGU.get_waypoint_pose(track_data, clampi(wi, 0, wps_count - 1))

	# =========================================================================
	# 1. START PADDOCK, TIMING, BROADCAST, TRANSPORT & PARKING VILLAGE
	# =========================================================================
	var sp_pose: Dictionary = get_p.call(5)
	var sp_pos: Vector3 = sp_pose["pos"] as Vector3
	var sp_fwd: Vector3 = sp_pose["fwd"] as Vector3; sp_fwd.y = 0.0; sp_fwd = sp_fwd.normalized() if sp_fwd.length_squared() > 0.01 else Vector3.FORWARD
	var sp_rgt: Vector3 = sp_fwd.cross(Vector3.UP).normalized()
	var sp_hw: float = float(sp_pose.get("width_m", 10.0)) * 0.5

	# Timing laser tripods & digital race clock right outside Start Gate
	for side_s in [-1.0, 1.0]:
		var ts_c: Vector3 = sp_pos + sp_rgt * (float(side_s) * (sp_hw + 2.4)) + sp_fwd * 4.0
		var ts_h: Dictionary = try_place_ground.call(ts_c, 0.55, 1.25, -0.02, true)
		if not ts_h.is_empty():
			var tp: Vector3 = ts_h["pos"] as Vector3
			var tb := Basis(Vector3.UP, atan2(sp_fwd.x, sp_fwd.z) + (0.0 if side_s < 0.0 else PI))
			add_inst.call("timing_tripod", Transform3D(tb, tp))
			_occ_add(occ_grid, tp.x, tp.z, 0.8)
			add_cyl_col.call("knockable", tp + Vector3(0.0, 0.75, 0.0), 0.38, 1.5)
			count_add.call("timing_gear", 1)

	# Race Control / Tech / Medical / Media tents + Parking Bays with Trucks, Vans, Trailers, Shuttles & ATVs!
	var vehicle_types: Array[String] = ["veh_truck", "veh_van", "veh_pickup", "veh_trailer", "veh_shuttle", "veh_car", "veh_atv"]
	var vehicle_sizes: Dictionary = {
		"veh_truck": Vector3(2.45, 2.85, 6.40),
		"veh_van": Vector3(2.05, 2.25, 4.95),
		"veh_pickup": Vector3(1.98, 1.88, 5.15),
		"veh_trailer": Vector3(2.15, 2.05, 4.40),
		"veh_shuttle": Vector3(2.50, 2.95, 7.60),
		"veh_car": Vector3(1.82, 1.48, 4.35),
		"veh_atv": Vector3(1.22, 1.18, 2.05),
	}
	for zone_i in range(2):
		var is_finish_zone: bool = (zone_i == 1)
		var base_p: Vector3
		var base_f: Vector3
		var base_r: Vector3
		var zone_hw: float
		if is_finish_zone and not finish_arena_info.is_empty():
			base_p = finish_arena_info.get("arch_pos", end_pos) as Vector3
			base_f = (finish_arena_info.get("fwd", Vector3.FORWARD) as Vector3)
			base_f.y = 0.0; base_f = base_f.normalized() if base_f.length_squared() > 0.01 else Vector3.FORWARD
			base_r = base_f.cross(Vector3.UP).normalized()
			zone_hw = 28.0
		else:
			base_p = sp_pos - sp_fwd * 8.0
			base_f = sp_fwd
			base_r = sp_rgt
			zone_hw = sp_hw + 6.5

		var yaw_z: float = atan2(base_f.x, base_f.z)
		# Paddock Resort Buildings (Cabins, Rental Workshop, Ticket Booth, Info Kiosk, Ranger Station, Tower, Toilets, Maintenance Shed)
		var bldg_defs: Array = [
			{"b": "bldg_chalet", "r": 5.2, "sz": Vector3(7.4, 5.2, 6.0), "side": -1.0, "lat": zone_hw + 14.0, "fwd": 14.0 if is_finish_zone else -6.0},
			{"b": "bldg_workshop", "r": 4.8, "sz": Vector3(6.8, 4.0, 5.2), "side": 1.0, "lat": zone_hw + 13.5, "fwd": 16.0 if is_finish_zone else -8.0},
			{"b": "bldg_booth", "r": 2.4, "sz": Vector3(2.8, 2.9, 2.8), "side": -1.0, "lat": zone_hw + 6.5, "fwd": 26.0 if is_finish_zone else 8.0},
			{"b": "bldg_kiosk", "r": 2.5, "sz": Vector3(3.2, 3.0, 2.6), "side": 1.0, "lat": zone_hw + 6.5, "fwd": 28.0 if is_finish_zone else 10.0},
			{"b": "bldg_tower", "r": 3.0, "sz": Vector3(3.4, 9.5, 3.4), "side": -1.0, "lat": zone_hw + 20.0, "fwd": 36.0 if is_finish_zone else 18.0},
			{"b": "bldg_toilet", "r": 2.4, "sz": Vector3(3.4, 2.6, 2.4), "side": 1.0, "lat": zone_hw + 18.0, "fwd": 36.0 if is_finish_zone else -22.0},
		]
		for bd_v in bldg_defs:
			var bd: Dictionary = bd_v as Dictionary
			var bc: Vector3 = base_p + base_r * (float(bd["side"]) * float(bd["lat"])) + base_f * float(bd["fwd"])
			var bh: Dictionary = try_place_ground.call(bc, float(bd["r"]), 2.8, -0.45, false, 1.35)
			if bh.is_empty() and is_finish_zone:
				bc += base_r * (float(bd["side"]) * 6.0)
				bh = try_place_ground.call(bc, float(bd["r"]), 2.8, -0.55, false, 1.65)
			if not bh.is_empty():
				var bp: Vector3 = bh["pos"] as Vector3
				var byaw: float = yaw_z + (PI * 0.5 if float(bd["side"]) < 0.0 else -PI * 0.5)
				var bxf := Transform3D(Basis(Vector3.UP, byaw), bp)
				add_inst.call(String(bd["b"]), bxf)
				_occ_add(occ_grid, bp.x, bp.z, float(bd["r"]))
				var bsz: Vector3 = bd["sz"] as Vector3
				add_box_col.call("building", Transform3D(Basis(Vector3.UP, byaw), bp + Vector3(0.0, bsz.y * 0.5, 0.0)), bsz)
				count_add.call("buildings", 1)

		# Parked Vehicles in clean off-road parking bay rows
		for vi in range(vehicle_types.size()):
			var vkind: String = vehicle_types[vi]
			var vsz: Vector3 = vehicle_sizes[vkind] as Vector3
			var v_rad: float = maxf(vsz.x, vsz.z) * 0.54
			var s_v: float = 1.0 if (vi % 2 == 0) else -1.0
			var vc: Vector3 = base_p + base_r * (s_v * (zone_hw + 9.5 + float(vi / 4) * 7.5)) + base_f * ((22.0 if is_finish_zone else -4.0) + float(vi - 3) * 7.2)
			var vh: Dictionary = try_place_ground.call(vc, v_rad, 2.5, -0.08, false, 0.85)
			if not vh.is_empty():
				var vp: Vector3 = vh["pos"] as Vector3
				var vyaw: float = yaw_z + (PI * 0.5 if s_v > 0.0 else -PI * 0.5) + rng.randf_range(-0.08, 0.08)
				add_inst.call(vkind, Transform3D(Basis(Vector3.UP, vyaw), vp))
				_occ_add(occ_grid, vp.x, vp.z, v_rad + 0.6)
				add_box_col.call("vehicle", Transform3D(Basis(Vector3.UP, vyaw), vp + Vector3(0.0, vsz.y * 0.5, 0.0)), vsz)
				count_add.call("vehicles", 1)

		# Competition Broadcast & Utility Infrastructure (LED Scoreboard, Race Clock, PA Towers, Generators, Water Tanks, Satellite Dish, Streetlights, Trophies)
		var comp_defs: Array = [
			{"b": "led_scoreboard", "r": 2.8, "sz": Vector3(5.6, 4.4, 0.8), "kind": "prop", "side": 1.0, "lat": zone_hw + 4.8, "fwd": 10.0 if is_finish_zone else 12.0},
			{"b": "race_clock", "r": 1.4, "sz": Vector3(2.4, 4.2, 0.7), "kind": "prop", "side": -1.0, "lat": zone_hw + 4.5, "fwd": 6.0 if is_finish_zone else 6.0},
			{"b": "pa_tower", "r": 1.0, "sz": Vector3(0.9, 5.2, 0.9), "kind": "prop", "side": -1.0, "lat": zone_hw + 5.2, "fwd": 20.0 if is_finish_zone else 2.0},
			{"b": "pa_tower", "r": 1.0, "sz": Vector3(0.9, 5.2, 0.9), "kind": "prop", "side": 1.0, "lat": zone_hw + 5.2, "fwd": 22.0 if is_finish_zone else 2.0},
			{"b": "generator", "r": 1.4, "sz": Vector3(2.1, 1.35, 1.2), "kind": "prop", "side": 1.0, "lat": zone_hw + 11.5, "fwd": 11.0 if is_finish_zone else -14.0},
			{"b": "water_tank", "r": 1.6, "sz": Vector3(2.6, 3.0, 2.6), "kind": "prop", "side": -1.0, "lat": zone_hw + 15.0, "fwd": 2.0 if is_finish_zone else -18.0},
			{"b": "comm_antenna", "r": 1.3, "sz": Vector3(1.6, 11.0, 1.6), "kind": "prop", "side": 1.0, "lat": zone_hw + 22.0, "fwd": 8.0 if is_finish_zone else -24.0},
			{"b": "satellite_dish", "r": 1.6, "sz": Vector3(2.6, 3.2, 2.6), "kind": "prop", "side": -1.0, "lat": zone_hw + 18.0, "fwd": 26.0 if is_finish_zone else -16.0},
			{"b": "streetlight", "r": 0.65, "sz": Vector3(0.45, 6.2, 0.45), "kind": "prop", "side": -1.0, "lat": zone_hw + 4.4, "fwd": 14.0 if is_finish_zone else 0.0},
			{"b": "streetlight", "r": 0.65, "sz": Vector3(0.45, 6.2, 0.45), "kind": "prop", "side": 1.0, "lat": zone_hw + 4.4, "fwd": 14.0 if is_finish_zone else 0.0},
			{"b": "trophy_display", "r": 1.5, "sz": Vector3(2.4, 1.6, 1.2), "kind": "prop", "side": 0.0, "lat": 0.0, "fwd": 40.0 if is_finish_zone else -14.0},
			{"b": "elec_box", "r": 0.75, "sz": Vector3(1.0, 1.4, 0.65), "kind": "prop", "side": -1.0, "lat": zone_hw + 8.5, "fwd": 10.0 if is_finish_zone else -10.0},
		]
		for cd_v in comp_defs:
			var cd: Dictionary = cd_v as Dictionary
			if String(cd["b"]) == "trophy_display" and not is_finish_zone:
				continue
			var cc: Vector3 = base_p + base_r * (float(cd["side"]) * float(cd["lat"])) + base_f * float(cd["fwd"])
			var ch_h: Dictionary = try_place_ground.call(cc, float(cd["r"]), 2.0, -0.10, false, 0.95)
			if not ch_h.is_empty():
				var cp_w: Vector3 = ch_h["pos"] as Vector3
				var cyaw: float = yaw_z + (PI * 0.18 if float(cd["side"]) > 0.0 else -PI * 0.18)
				add_inst.call(String(cd["b"]), Transform3D(Basis(Vector3.UP, cyaw), cp_w))
				_occ_add(occ_grid, cp_w.x, cp_w.z, float(cd["r"]))
				var csz: Vector3 = cd["sz"] as Vector3
				add_box_col.call(String(cd["kind"]), Transform3D(Basis(Vector3.UP, cyaw), cp_w + Vector3(0.0, csz.y * 0.5, 0.0)), csz)
				count_add.call("competition_infra", 1)

	# =========================================================================
	# 2. CHECKPOINT TIMING SENSORS, CAMERAS, CONES, BARRIERS & INFLATABLE ARCHES
	# =========================================================================
	for ci in range(cp_gates.size()):
		var cg: Dictionary = cp_gates[ci] as Dictionary
		var gp: Vector3 = cg.get("pos", Vector3.ZERO) as Vector3
		var gf: Vector3 = (cg.get("fwd", Vector3.FORWARD) as Vector3).normalized()
		var gr: Vector3 = (cg.get("rgt", Vector3.RIGHT) as Vector3).normalized()
		var ghw: float = float(cg.get("half_w", 5.0))
		var gyaw: float = atan2(gf.x, gf.z)
		for s_c in [-1.0, 1.0]:
			# Timing sensor tripod just outside pylon
			var tsc: Vector3 = gp + gr * (float(s_c) * (ghw + 1.85)) - gf * 1.8
			var tsh: Dictionary = try_place_ground.call(tsc, 0.52, 1.15, -0.03, true)
			if not tsh.is_empty():
				var tsp: Vector3 = tsh["pos"] as Vector3
				add_inst.call("timing_tripod", Transform3D(Basis(Vector3.UP, gyaw + (0.0 if s_c < 0.0 else PI)), tsp))
				_occ_add(occ_grid, tsp.x, tsp.z, 0.65)
				add_cyl_col.call("knockable", tsp + Vector3(0.0, 0.72, 0.0), 0.34, 1.44)
				count_add.call("timing_gear", 1)
			# High-vis orange traffic cone lead-in pair (strictly off drivable road!)
			for c_off in [-8.0, -4.5]:
				var conc: Vector3 = gp + gr * (float(s_c) * (ghw + 1.45)) + gf * float(c_off)
				var conh: Dictionary = try_place_ground.call(conc, 0.32, 1.35, -0.04, true)
				if not conh.is_empty():
					var conp: Vector3 = conh["pos"] as Vector3
					add_inst.call("traffic_cone", Transform3D(Basis.IDENTITY, conp))
					_occ_add(occ_grid, conp.x, conp.z, 0.42)
					add_cyl_col.call("knockable", conp + Vector3(0.0, 0.38, 0.0), 0.24, 0.76)
					count_add.call("safety_knockable", 1)
		# Finish-style padded foam cushion wraps on checkpoint pylon approaches
		if ci % 2 == 0:
			var pad_c: Vector3 = gp + gr * (ghw + 1.05) - gf * 0.6
			var padh: Dictionary = try_place_ground.call(pad_c, 0.55, 0.90, -0.02, true)
			if not padh.is_empty():
				var pp: Vector3 = padh["pos"] as Vector3
				add_inst.call("foam_pad", Transform3D(Basis(Vector3.UP, gyaw), pp))
				_occ_add(occ_grid, pp.x, pp.z, 0.70)
				add_box_col.call("soft_pad", Transform3D(Basis(Vector3.UP, gyaw), pp + Vector3(0.0, 0.78, 0.0)), Vector3(0.75, 1.56, 0.52))
				count_add.call("soft_padding", 1)

	# =========================================================================
	# 3. TRACKSIDE SAFETY SIGNS, BOUNDARY STAKES, CONCRETE BARRIERS, FOAM PADS
	#    & CC0 UTILITY POLES / CHAINLINK FENCES
	# =========================================================================
	var sign_types: Array[String] = ["sign_arrow", "sign_danger", "sign_jump", "sign_drop", "sign_cliff", "sign_rock"]
	var barrier_gltf := "res://assets/open_assets/optimized/concrete_road_barrier_opt.glb"
	var fence_gltf := "res://assets/open_assets/optimized/modular_chainlink_fence_opt.glb"
	var pole_gltf := "res://assets/open_assets/optimized/modular_electricity_poles_opt.glb"
	var dead_trunk_gltf := "res://assets/open_assets/optimized/dead_tree_trunk_02_opt.glb"
	var branch_gltf := "res://assets/open_assets/optimized/dry_branches_medium_01_opt.glb"
	var bark_gltf := "res://assets/open_assets/optimized/bark_debris_01_opt.glb"
	var dand_gltf := "res://assets/open_assets/optimized/dandelion_01_opt.glb"
	var roots_gltf := "res://assets/open_assets/optimized/pine_roots_opt.glb"
	# Replace raw 6.98M-tri fir_tree_01_1k.gltf with native game-ready 2.28K-tri Norway Spruce!
	var fir_gltf := "res://assets/environment/vegetation/ENV_Tree_NorwaySpruce.glb"
	var boulder_gltf := "res://assets/open_assets/optimized/boulder_01_opt.glb"

	var glb_buckets: Dictionary = {}
	var add_glb := func(res_p: String, xf: Transform3D) -> void:
		if not ResourceLoader.exists(res_p):
			return
		if not glb_buckets.has(res_p):
			glb_buckets[res_p] = []
		(glb_buckets[res_p] as Array).append(xf)

	var wi_step_signs: int = maxi(8, wps_count / 38)
	var sign_i: int = 0
	for wi in range(14, wps_count - 18, wi_step_signs):
		if abs(wi - bridge_idx) < 8:
			continue
		var pose: Dictionary = get_p.call(wi)
		var pp: Vector3 = pose["pos"] as Vector3
		var pf: Vector3 = (pose["fwd"] as Vector3); pf.y = 0.0; pf = pf.normalized() if pf.length_squared() > 0.01 else Vector3.FORWARD
		var pr: Vector3 = pf.cross(Vector3.UP).normalized()
		var hw: float = float(pose.get("width_m", 8.0)) * 0.5
		var side_s: float = -1.0 if (sign_i % 2 == 0) else 1.0
		var pyaw: float = atan2(pf.x, pf.z)

		# HD Warning / Direction Sign (knockable!)
		var s_cand: Vector3 = pp + pr * (side_s * (hw + 2.15))
		var sh: Dictionary = try_place_ground.call(s_cand, 0.52, 1.35, -0.08, true)
		if not sh.is_empty():
			var s_pos: Vector3 = sh["pos"] as Vector3
			var stype: String = sign_types[sign_i % sign_types.size()]
			add_inst.call(stype, Transform3D(Basis(Vector3.UP, pyaw + PI), s_pos))
			_occ_add(occ_grid, s_pos.x, s_pos.z, 0.85)
			add_cyl_col.call("knockable", s_pos + Vector3(0.0, 1.05, 0.0), 0.25, 2.1)
			count_add.call("warning_signs", 1)

		# Alternating Concrete Jersey Barrier (solid!) or Padded Safety Foam Block (soft_pad!)
		var bc: Vector3 = pp - pr * (side_s * (hw + 2.45))
		if sign_i % 3 == 0 and ResourceLoader.exists(barrier_gltf):
			var bh: Dictionary = try_place_ground.call(bc, 0.95, 1.65, -0.04, true)
			if not bh.is_empty():
				var bp: Vector3 = bh["pos"] as Vector3
				var byaw: float = pyaw + PI * 0.5
				add_glb.call(barrier_gltf, Transform3D(Basis(Vector3.UP, byaw), bp))
				_occ_add(occ_grid, bp.x, bp.z, 1.25)
				add_box_col.call("concrete_barrier", Transform3D(Basis(Vector3.UP, byaw), bp + Vector3(0.0, 0.42, 0.0)), Vector3(1.55, 0.84, 0.64))
				count_add.call("concrete_barriers", 1)
		elif sign_i % 3 == 1:
			var fh: Dictionary = try_place_ground.call(bc, 0.65, 1.45, -0.03, true)
			if not fh.is_empty():
				var fp_p: Vector3 = fh["pos"] as Vector3
				add_inst.call("foam_pad", Transform3D(Basis(Vector3.UP, pyaw), fp_p))
				_occ_add(occ_grid, fp_p.x, fp_p.z, 0.80)
				add_box_col.call("soft_pad", Transform3D(Basis(Vector3.UP, pyaw), fp_p + Vector3(0.0, 0.78, 0.0)), Vector3(0.75, 1.56, 0.52))
				count_add.call("soft_padding", 1)
		else:
			var ph: Dictionary = try_place_ground.call(bc, 0.72, 1.35, -0.03, true)
			if not ph.is_empty():
				var pp_p: Vector3 = ph["pos"] as Vector3
				add_inst.call("plastic_barrier", Transform3D(Basis(Vector3.UP, pyaw + PI * 0.5), pp_p))
				_occ_add(occ_grid, pp_p.x, pp_p.z, 0.90)
				add_box_col.call("knockable", Transform3D(Basis(Vector3.UP, pyaw + PI * 0.5), pp_p + Vector3(0.0, 0.46, 0.0)), Vector3(1.45, 0.92, 0.48))
				count_add.call("safety_knockable", 1)
		sign_i += 1

	# Course Boundary Stakes & Course Poles (knockable rhythm along track shoulders!)
	var wi_step_stk: int = maxi(5, wps_count / 78)
	for wi in range(12, wps_count - 16, wi_step_stk):
		if abs(wi - bridge_idx) < 6:
			continue
		var pose: Dictionary = get_p.call(wi)
		var pp: Vector3 = pose["pos"] as Vector3
		var pf: Vector3 = (pose["fwd"] as Vector3); pf.y = 0.0; pf = pf.normalized() if pf.length_squared() > 0.01 else Vector3.FORWARD
		var pr: Vector3 = pf.cross(Vector3.UP).normalized()
		var hw: float = float(pose.get("width_m", 8.0)) * 0.5
		var side_st: float = -1.0 if ((wi / wi_step_stk) % 2 == 0) else 1.0
		var stc: Vector3 = pp + pr * (side_st * (hw + 1.55))
		var sth: Dictionary = try_place_ground.call(stc, 0.25, 1.15, -0.10, true)
		if not sth.is_empty():
			var stp: Vector3 = sth["pos"] as Vector3
			add_inst.call("course_pole", Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)), stp))
			_occ_add(occ_grid, stp.x, stp.z, 0.35)
			add_cyl_col.call("knockable", stp + Vector3(0.0, 0.72, 0.0), 0.14, 1.44)
			count_add.call("course_poles", 1)

	# Roadside CC0 Mountain Electricity / Utility Poles along track shoulder (every ~120 m)
	if ResourceLoader.exists(pole_gltf):
		var wi_step_pol: int = maxi(28, wps_count / 18)
		for wi in range(22, wps_count - 26, wi_step_pol):
			var pose: Dictionary = get_p.call(wi)
			var pp: Vector3 = pose["pos"] as Vector3
			var pf: Vector3 = (pose["fwd"] as Vector3); pf.y = 0.0; pf = pf.normalized() if pf.length_squared() > 0.01 else Vector3.FORWARD
			var pr: Vector3 = pf.cross(Vector3.UP).normalized()
			var hw: float = float(pose.get("width_m", 8.0)) * 0.5
			var plc: Vector3 = pp - pr * (hw + 5.6)
			var plh: Dictionary = try_place_ground.call(plc, 1.55, 3.8, -0.12, true)
			if not plh.is_empty():
				var plp: Vector3 = plh["pos"] as Vector3
				var plyaw: float = atan2(pf.x, pf.z)
				add_glb.call(pole_gltf, Transform3D(Basis(Vector3.UP, plyaw), plp))
				_occ_add(occ_grid, plp.x, plp.z, 1.8)
				add_cyl_col.call("prop", plp + Vector3(0.0, 3.5, 0.0), 0.32, 7.0)
				count_add.call("utility_poles", 1)

	# CC0 Chainlink perimeter fence runs flanking Start & Finish paddocks
	if ResourceLoader.exists(fence_gltf):
		for fi in range(6):
			var f_cand: Vector3 = sp_pos + sp_rgt * (sp_hw + 5.8) + sp_fwd * (-2.0 - float(fi) * 4.1)
			var fh_f: Dictionary = try_place_ground.call(f_cand, 2.05, 2.8, -0.15, true)
			if not fh_f.is_empty():
				var fp_f: Vector3 = fh_f["pos"] as Vector3
				var fyaw: float = atan2(sp_fwd.x, sp_fwd.z) + PI * 0.5
				add_glb.call(fence_gltf, Transform3D(Basis(Vector3.UP, fyaw), fp_f))
				_occ_add(occ_grid, fp_f.x, fp_f.z, 1.9)
				add_box_col.call("prop", Transform3D(Basis(Vector3.UP, fyaw), fp_f + Vector3(0.0, 1.15, 0.0)), Vector3(3.85, 2.3, 0.35))
				count_add.call("fences", 1)

	# =========================================================================
	# 4. FOREST MICRO-DETAILS, DEAD TRUNKS, STUMPS, ROOTS, MUSHROOMS, FLOWERS,
	#    REEDS, CACTI, ROCK CLUSTERS, GRAVEL PILES & WEATHER DRESSING
	# =========================================================================
	var wi_max: int = wps_count - 16
	# 4a. CC0 Alpine Fir Accent Trees (strictly outside road!)
	if ResourceLoader.exists(fir_gltf):
		for fi in range(42):
			var wi: int = rng.randi_range(12, wi_max)
			var pose: Dictionary = get_p.call(wi)
			var pp: Vector3 = pose["pos"] as Vector3
			var pr: Vector3 = (pose["right"] as Vector3); pr.y = 0.0; pr = pr.normalized() if pr.length_squared() > 0.01 else Vector3.RIGHT
			var hw: float = float(pose.get("width_m", 8.0)) * 0.5
			var side_f: float = -1.0 if (fi % 2 == 0) else 1.0
			var sc_f: float = rng.randf_range(0.75, 1.25)
			var fc: Vector3 = pp + pr * (side_f * (hw + rng.randf_range(7.8, 19.5)))
			var fh: Dictionary = try_place_ground.call(fc, 3.6 * sc_f, 4.8, -0.35, true)
			if not fh.is_empty():
				var fp_t: Vector3 = fh["pos"] as Vector3
				add_glb.call(fir_gltf, Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * sc_f), fp_t))
				_occ_add(occ_grid, fp_t.x, fp_t.z, 2.6)
				add_cyl_col.call("tree", fp_t + Vector3(0.0, 4.0 * sc_f, 0.0), 0.34 * sc_f, 8.0 * sc_f)
				count_add.call("fir_accents", 1)

	# 4b. Broken Dead Tree Trunks (CC0 dead_tree_trunk_02, radXZ=2.13) + Exposed Roots (pine_roots_opt, radXZ=0.95)
	for di in range(64):
		var wi: int = rng.randi_range(10, wi_max)
		if abs(wi - bridge_idx) < 7:
			continue
		var pose: Dictionary = get_p.call(wi)
		var pp: Vector3 = pose["pos"] as Vector3
		var pr: Vector3 = (pose["right"] as Vector3); pr.y = 0.0; pr = pr.normalized() if pr.length_squared() > 0.01 else Vector3.RIGHT
		var hw: float = float(pose.get("width_m", 8.0)) * 0.5
		var side_d: float = -1.0 if (di % 2 == 0) else 1.0
		if di % 2 == 0 and ResourceLoader.exists(dead_trunk_gltf):
			var sc_d: float = rng.randf_range(0.70, 1.15)
			var dc: Vector3 = pp + pr * (side_d * (hw + rng.randf_range(5.2, 13.5)))
			var dh: Dictionary = try_place_ground.call(dc, 2.2 * sc_d, 2.2, -0.18, true)
			if not dh.is_empty():
				var dp: Vector3 = dh["pos"] as Vector3
				var dyaw: float = rng.randf_range(0.0, TAU)
				add_glb.call(dead_trunk_gltf, Transform3D(Basis(Vector3.UP, dyaw).scaled(Vector3.ONE * sc_d), dp))
				_occ_add(occ_grid, dp.x, dp.z, 2.1 * sc_d)
				add_box_col.call("tree", Transform3D(Basis(Vector3.UP, dyaw), dp + Vector3(0.0, 0.42 * sc_d, 0.0)), Vector3(3.8 * sc_d, 0.85 * sc_d, 0.9 * sc_d))
				count_add.call("dead_trunks", 1)
		elif ResourceLoader.exists(roots_gltf):
			var sc_r: float = rng.randf_range(0.9, 1.55)
			var rc: Vector3 = pp + pr * (side_d * (hw + rng.randf_range(3.2, 10.5)))
			var rh: Dictionary = try_place_ground.call(rc, 1.0 * sc_r, 1.6, -0.05, true)
			if not rh.is_empty():
				var rp: Vector3 = rh["pos"] as Vector3
				add_glb.call(roots_gltf, Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * sc_r), rp))
				count_add.call("pine_roots", 1)

	# 4c. Compact HD Boulders (boulder_01_opt.glb, radXZ=0.95) + Stone Pillars / Slate Outcrops / Gravel Piles
	for ri in range(110):
		var wi: int = rng.randi_range(10, wi_max)
		if abs(wi - bridge_idx) < 7:
			continue
		var pose: Dictionary = get_p.call(wi)
		var pp: Vector3 = pose["pos"] as Vector3
		var pr: Vector3 = (pose["right"] as Vector3); pr.y = 0.0; pr = pr.normalized() if pr.length_squared() > 0.01 else Vector3.RIGHT
		var hw: float = float(pose.get("width_m", 8.0)) * 0.5
		var side_r: float = -1.0 if (ri % 2 == 0) else 1.0
		var mode_r: int = ri % 4
		if mode_r == 0 and ResourceLoader.exists(boulder_gltf):
			var sc_b: float = rng.randf_range(0.75, 1.45)
			var bc_r: Vector3 = pp + pr * (side_r * (hw + rng.randf_range(3.4, 12.0)))
			var bh_r: Dictionary = try_place_ground.call(bc_r, 1.05 * sc_b, 2.0, -0.18, true)
			if not bh_r.is_empty():
				var bp_r: Vector3 = bh_r["pos"] as Vector3
				var by_r: float = rng.randf_range(0.0, TAU)
				add_glb.call(boulder_gltf, Transform3D(Basis(Vector3.UP, by_r).scaled(Vector3.ONE * sc_b), bp_r))
				_occ_add(occ_grid, bp_r.x, bp_r.z, 1.15 * sc_b)
				add_box_col.call("rock", Transform3D(Basis(Vector3.UP, by_r), bp_r + Vector3(0.0, 0.48 * sc_b, 0.0)), Vector3(1.22 * sc_b, 0.94 * sc_b, 1.72 * sc_b))
				count_add.call("boulders", 1)
		elif mode_r == 1:
			var sc_sp: float = rng.randf_range(0.8, 1.65)
			var spc: Vector3 = pp + pr * (side_r * (hw + rng.randf_range(6.8, 17.5)))
			var sph: Dictionary = try_place_ground.call(spc, 1.3 * sc_sp, 3.0, -0.45, true)
			if not sph.is_empty():
				var spp: Vector3 = sph["pos"] as Vector3
				add_inst.call("stone_pillar", Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc_sp, sc_sp * rng.randf_range(0.9, 1.45), sc_sp)), spp))
				_occ_add(occ_grid, spp.x, spp.z, 1.35 * sc_sp)
				add_cyl_col.call("rock", spp + Vector3(0.0, 1.65 * sc_sp, 0.0), 0.72 * sc_sp, 3.3 * sc_sp)
				count_add.call("stone_pillars", 1)
		elif mode_r == 2:
			var sc_gr: float = rng.randf_range(0.9, 1.6)
			var grc: Vector3 = pp + pr * (side_r * (hw + rng.randf_range(2.8, 8.2)))
			var grh: Dictionary = try_place_ground.call(grc, 1.15 * sc_gr, 1.6, -0.08, true)
			if not grh.is_empty():
				var grp: Vector3 = grh["pos"] as Vector3
				add_inst.call("gravel_pile", Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc_gr, sc_gr * 0.78, sc_gr)), grp))
				count_add.call("gravel_piles", 1)
		else:
			var sc_st: float = rng.randf_range(0.85, 1.30)
			var stc_2: Vector3 = pp + pr * (side_r * (hw + rng.randf_range(3.2, 11.5)))
			var sth_2: Dictionary = try_place_ground.call(stc_2, 0.65 * sc_st, 1.6, -0.06, true)
			if not sth_2.is_empty():
				var stp_2: Vector3 = sth_2["pos"] as Vector3
				add_inst.call("tree_stump", Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * sc_st), stp_2))
				_occ_add(occ_grid, stp_2.x, stp_2.z, 0.75 * sc_st)
				add_cyl_col.call("tree", stp_2 + Vector3(0.0, 0.42 * sc_st, 0.0), 0.44 * sc_st, 0.84 * sc_st)
				count_add.call("tree_stumps", 1)

	# 4d. Dense Forest Floor Micro-Details (mushrooms, dry branches, bark debris, wildflowers, dandelions, snow piles, desert cacti!)
	for mi in range(360):
		var wi: int = rng.randi_range(8, wi_max)
		if abs(wi - bridge_idx) < 5:
			continue
		var pose: Dictionary = get_p.call(wi)
		var pp: Vector3 = pose["pos"] as Vector3
		var pr: Vector3 = (pose["right"] as Vector3); pr.y = 0.0; pr = pr.normalized() if pr.length_squared() > 0.01 else Vector3.RIGHT
		var hw: float = float(pose.get("width_m", 8.0)) * 0.5
		var side_m: float = -1.0 if (mi % 2 == 0) else 1.0
		var mc: Vector3 = pp + pr * (side_m * (hw + rng.randf_range(2.1, 10.5)))
		var mh: Dictionary = try_place_ground.call(mc, 0.55, 1.25, -0.03, true)
		if mh.is_empty():
			continue
		var mp: Vector3 = mh["pos"] as Vector3
		var myaw: float = rng.randf_range(0.0, TAU)
		var pick: int = mi % 6
		if pick == 0 and ResourceLoader.exists(branch_gltf):
			add_glb.call(branch_gltf, Transform3D(Basis(Vector3.UP, myaw).scaled(Vector3.ONE * rng.randf_range(0.85, 1.35)), mp))
			count_add.call("branches", 1)
		elif pick == 1 and ResourceLoader.exists(bark_gltf):
			add_glb.call(bark_gltf, Transform3D(Basis(Vector3.UP, myaw).scaled(Vector3.ONE * rng.randf_range(1.1, 1.8)), mp))
			count_add.call("bark_debris", 1)
		elif pick == 2 and ResourceLoader.exists(dand_gltf):
			add_glb.call(dand_gltf, Transform3D(Basis(Vector3.UP, myaw).scaled(Vector3.ONE * rng.randf_range(1.4, 2.2)), mp))
			count_add.call("wildflowers", 1)
		elif pick == 3:
			add_inst.call("mushroom_cluster", Transform3D(Basis(Vector3.UP, myaw).scaled(Vector3.ONE * rng.randf_range(0.85, 1.35)), mp))
			count_add.call("mushrooms", 1)
		elif pick == 4:
			add_inst.call("wildflower_tuft", Transform3D(Basis(Vector3.UP, myaw).scaled(Vector3.ONE * rng.randf_range(0.95, 1.5)), mp))
			count_add.call("wildflowers", 1)
		else:
			if is_snowy:
				var sc_sp_x: float = rng.randf_range(1.1, 1.8)
				var sp_rad_x: float = 1.25 * sc_sp_x
				var mh_sn: Dictionary = try_place_ground.call(mc, sp_rad_x, 1.85, -0.12, true)
				if not mh_sn.is_empty():
					add_inst.call("snow_pile", Transform3D(Basis(Vector3.UP, myaw).scaled(Vector3(sc_sp_x, rng.randf_range(0.65, 1.05), sc_sp_x)), mh_sn["pos"] as Vector3))
					count_add.call("snow_piles", 1)
			elif is_arid_mix:
				add_inst.call("cactus_agave", Transform3D(Basis(Vector3.UP, myaw).scaled(Vector3.ONE * rng.randf_range(0.85, 1.35)), mp))
				count_add.call("desert_flora", 1)
			elif is_stormy:
				add_inst.call("wet_leaves_patch", Transform3D(Basis(Vector3.UP, myaw).scaled(Vector3.ONE * rng.randf_range(1.0, 1.6)), mp))
				count_add.call("weather_dressing", 1)
			else:
				add_inst.call("pine_cones_patch", Transform3D(Basis(Vector3.UP, myaw).scaled(Vector3.ONE * rng.randf_range(1.0, 1.5)), mp))
				count_add.call("forest_detail", 1)

	# 4e. Waterline reeds & wet stones around every flowing river / pond
	for fv in water_fords:
		if not (fv is Dictionary):
			continue
		var fd: Dictionary = fv as Dictionary
		var fp_w: Vector3 = fd.get("pos", Vector3.ZERO) as Vector3
		var fr_rgt: Vector3 = (fd.get("rgt", Vector3.RIGHT) as Vector3).normalized()
		var fr_fwd: Vector3 = (fd.get("fwd", Vector3.FORWARD) as Vector3).normalized()
		var fhw: float = float(fd.get("half_w", 6.0))
		for s_rw in [-1.0, 1.0]:
			for zo in [-4.0, -1.5, 1.5, 4.0]:
				var rwc: Vector3 = fp_w + fr_rgt * (float(s_rw) * (fhw + rng.randf_range(1.4, 4.0))) + fr_fwd * float(zo)
				var rwh: Dictionary = try_place_ground.call(rwc, 0.45, 1.6, -0.05, true)
				if not rwh.is_empty():
					add_inst.call("river_reeds", Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * rng.randf_range(0.95, 1.45)), rwh["pos"] as Vector3))
					count_add.call("reeds", 1)

	# =========================================================================
	# 5. EMIT CHUNKED MULTIMESHINSTANCE3Ds (Shared Meshes + Materials + LOD Meta)
	# =========================================================================
	var vis_map: Dictionary = {
		"bldg_chalet": 360.0, "bldg_workshop": 360.0, "bldg_booth": 280.0, "bldg_kiosk": 280.0,
		"bldg_tower": 400.0, "bldg_toilet": 260.0,
		"veh_truck": 260.0, "veh_van": 240.0, "veh_pickup": 240.0, "veh_trailer": 220.0,
		"veh_shuttle": 280.0, "veh_car": 220.0, "veh_atv": 180.0,
		"led_scoreboard": 320.0, "race_clock": 300.0, "pa_tower": 260.0, "generator": 180.0,
		"water_tank": 260.0, "comm_antenna": 380.0, "satellite_dish": 300.0,
		"streetlight": 260.0, "trophy_display": 180.0, "elec_box": 160.0, "timing_tripod": 160.0,
		"traffic_cone": 120.0, "foam_pad": 150.0, "plastic_barrier": 170.0, "course_pole": 135.0,
		"sign_arrow": 160.0, "sign_danger": 160.0, "sign_jump": 160.0, "sign_drop": 160.0,
		"sign_cliff": 160.0, "sign_rock": 160.0,
		"stone_pillar": 200.0, "gravel_pile": 110.0, "tree_stump": 130.0,
		"mushroom_cluster": 38.0, "wildflower_tuft": 44.0, "snow_pile": 100.0,
		"cactus_agave": 120.0, "wet_leaves_patch": 40.0, "pine_cones_patch": 38.0, "river_reeds": 82.0,
	}

	var cat_count: int = 0
	for bname in buckets.keys():
		var xfs: Array = buckets[bname] as Array
		if xfs.is_empty():
			continue
		var parts: Array = _get_or_build_prop_parts(String(bname), accent)
		var v_end: float = float(vis_map.get(String(bname), 160.0))
		_emit_chunked_parts(root, String(bname), parts, xfs, v_end)
		cat_count += 1

	for res_p in glb_buckets.keys():
		var gxfs: Array = glb_buckets[res_p] as Array
		if gxfs.is_empty():
			continue
		var v_g: float = 175.0
		if String(res_p).contains("dandelion") or String(res_p).contains("bark_debris"):
			v_g = 42.0
		elif String(res_p).contains("branches"):
			v_g = 56.0
		elif String(res_p).contains("NorwaySpruce") or String(res_p).contains("fir_tree"):
			v_g = 195.0
		_emit_chunked_glb(root, String(res_p), gxfs, v_g)
		cat_count += 1

	stats["categories"] = cat_count
	return stats

# =============================================================================
# SPATIAL OCCUPANCY GRID
# =============================================================================
static func _occ_add(grid: Dictionary, x: float, z: float, r: float) -> void:
	var cx: int = int(floor(x / OCC_CELL_M))
	var cz: int = int(floor(z / OCC_CELL_M))
	var key: int = (cx + 4096) * 8192 + (cz + 4096)
	if not grid.has(key):
		grid[key] = []
	(grid[key] as Array).append(Vector3(x, z, r))

static func _occ_is_free(grid: Dictionary, x: float, z: float, r: float) -> bool:
	var cx: int = int(floor(x / OCC_CELL_M))
	var cz: int = int(floor(z / OCC_CELL_M))
	var span: int = clampi(int(ceil((r + 2.0) / OCC_CELL_M)), 1, 2)
	for dx in range(-span, span + 1):
		for dz in range(-span, span + 1):
			var key: int = (cx + dx + 4096) * 8192 + (cz + dz + 4096)
			if not grid.has(key):
				continue
			for item_v in (grid[key] as Array):
				var v: Vector3 = item_v as Vector3
				var min_d: float = r + v.z
				var ddx: float = x - v.x
				var ddz: float = z - v.y
				if ddx * ddx + ddz * ddz < min_d * min_d:
					return false
	return true

# =============================================================================
# CHUNKED MULTIMESH EMITTERS
# =============================================================================
static func _emit_chunked_parts(root: Node3D, base_name: String, parts: Array, xforms: Array, vis_end: float) -> void:
	if parts.is_empty() or xforms.is_empty():
		return
	var avg := Vector3.ZERO
	for xf_v in xforms:
		avg += (xf_v as Transform3D).origin
	avg /= float(xforms.size())
	var chunk_r: float = 0.0
	for xf_v in xforms:
		chunk_r = maxf(chunk_r, (xf_v as Transform3D).origin.distance_to(avg))
	# Split oversized chunks spanning > 520 m into 4 buckets by XZ quadrant so draw calls stay ultra-lean!
	if chunk_r > 520.0 and xforms.size() >= 10:
		var q_buckets: Array = [[], [], [], []]
		for xf_v in xforms:
			var o: Vector3 = (xf_v as Transform3D).origin
			var qi: int = (1 if o.x >= avg.x else 0) + (2 if o.z >= avg.z else 0)
			(q_buckets[qi] as Array).append(xf_v)
		for qi in range(4):
			var qx: Array = q_buckets[qi] as Array
			if not qx.is_empty():
				_emit_single_parts_chunk(root, "%s_Q%d" % [base_name, qi], parts, qx, vis_end)
		return
	_emit_single_parts_chunk(root, base_name, parts, xforms, vis_end)

static func _combine_parts_to_mesh(cache_key: String, parts: Array) -> ArrayMesh:
	if _mesh_cache.has(cache_key):
		return _mesh_cache[cache_key] as ArrayMesh
	var out := ArrayMesh.new()
	# Group sub-parts sharing the same material so each prop compiles into minimal surfaces!
	var by_mat: Dictionary = {}
	var mat_order: Array[Material] = []
	for pt_v in parts:
		var pt: Dictionary = pt_v as Dictionary
		var mat: Material = pt["mat"] as Material
		if not by_mat.has(mat):
			by_mat[mat] = []
			mat_order.append(mat)
		(by_mat[mat] as Array).append(pt)
	for mat in mat_order:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for pt_v in (by_mat[mat] as Array):
			var pt: Dictionary = pt_v as Dictionary
			var m: Mesh = pt["mesh"] as Mesh
			var lxf: Transform3D = pt["xf"] as Transform3D
			if m != null and m.get_surface_count() > 0:
				st.append_from(m, 0, lxf)
		st.commit(out)
		var surf_i: int = out.get_surface_count() - 1
		if surf_i >= 0:
			out.surface_set_material(surf_i, mat)
	_mesh_cache[cache_key] = out
	return out

static func _emit_single_parts_chunk(root: Node3D, name_s: String, parts: Array, xforms: Array, vis_end: float) -> void:
	var avg := Vector3.ZERO
	for xf_v in xforms:
		avg += (xf_v as Transform3D).origin
	avg /= float(xforms.size())
	var chunk_r: float = 0.0
	for xf_v in xforms:
		chunk_r = maxf(chunk_r, (xf_v as Transform3D).origin.distance_to(avg))
	# Combine all sub-parts into ONE single multi-surface ArrayMesh -> 1 MultiMeshInstance3D per prop!
	var cat_base: String = name_s.split("_Q")[0]
	var accent_tag: String = ""
	if cat_base == "bldg_kiosk" or cat_base == "led_scoreboard":
		for pt_t in parts:
			var mt: Material = (pt_t as Dictionary).get("mat", null) as Material
			if mt is StandardMaterial3D and (mt as StandardMaterial3D).emission_enabled:
				accent_tag = "_" + (mt as StandardMaterial3D).emission.to_html(false)
				break
	var combined_mesh: ArrayMesh = _combine_parts_to_mesh("comb_" + cat_base + accent_tag, parts)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = combined_mesh
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		var xf: Transform3D = xforms[i] as Transform3D
		mm.set_instance_transform(i, Transform3D(xf.basis, xf.origin - avg))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = name_s
	mmi.position = avg
	mmi.multimesh = mm
	var tuned_vis: float = minf(vis_end, 165.0) if not (cat_base.begins_with("bldg_") or cat_base.begins_with("veh_") or cat_base.contains("lift") or cat_base.contains("gondola")) else minf(vis_end, 240.0)
	mmi.visibility_range_end = chunk_r + tuned_vis
	mmi.set_meta("base_chunk_r", chunk_r)
	mmi.set_meta("base_vis_dist", tuned_vis)
	mmi.set_meta("base_vis_begin_dist", 0.0)
	mmi.set_meta("prop_category", name_s)
	mmi.set_meta("local_xf", Transform3D.IDENTITY)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mmi)

static func _emit_chunked_glb(root: Node3D, res_p: String, xforms: Array, vis_end: float) -> void:
	var ps: PackedScene = _scene_cache.get(res_p, null) as PackedScene
	if ps == null:
		ps = load(res_p) as PackedScene
		_scene_cache[res_p] = ps
	if ps == null:
		return
	var tmp: Node = ps.instantiate()
	var parts: Array = []
	_collect_glb_parts(tmp, Transform3D.IDENTITY, parts)
	tmp.free()
	var bname: String = res_p.get_file().get_basename()
	var avg := Vector3.ZERO
	for xf_v in xforms:
		avg += (xf_v as Transform3D).origin
	avg /= float(xforms.size())
	var chunk_r: float = 0.0
	for xf_v in xforms:
		chunk_r = maxf(chunk_r, (xf_v as Transform3D).origin.distance_to(avg))
	if chunk_r > 260.0 and xforms.size() >= 8:
		var q_buckets: Array = [[], [], [], []]
		for xf_v in xforms:
			var o: Vector3 = (xf_v as Transform3D).origin
			var qi: int = (1 if o.x >= avg.x else 0) + (2 if o.z >= avg.z else 0)
			(q_buckets[qi] as Array).append(xf_v)
		for qi in range(4):
			var qx: Array = q_buckets[qi] as Array
			if not qx.is_empty():
				_emit_single_glb_chunk(root, "%s_Q%d" % [bname, qi], parts, qx, vis_end)
		return
	_emit_single_glb_chunk(root, bname, parts, xforms, vis_end)

static func _combine_glb_parts_to_mesh(cache_key: String, parts: Array) -> ArrayMesh:
	if _mesh_cache.has(cache_key):
		return _mesh_cache[cache_key] as ArrayMesh
	# Merge ALL GLB sub-meshes sharing a material into ONE ArrayMesh (collapses 103-part utility poles -> ~2-3 draw calls!)
	var by_mat: Dictionary = {}
	var mat_order: Array = []
	for pt_v in parts:
		var pt: Dictionary = pt_v as Dictionary
		var m: Mesh = pt["mesh"] as Mesh
		var lxf: Transform3D = pt["xf"] as Transform3D
		if m == null:
			continue
		for si in range(m.get_surface_count()):
			var mat: Material = m.surface_get_material(si)
			var mk: Variant = mat if mat != null else &"__default_mat__"
			if not by_mat.has(mk):
				by_mat[mk] = []
				mat_order.append(mk)
			(by_mat[mk] as Array).append({"mesh": m, "si": si, "xf": lxf})
	var out := ArrayMesh.new()
	for mk in mat_order:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for entry_v in (by_mat[mk] as Array):
			var ed: Dictionary = entry_v as Dictionary
			st.append_from(ed["mesh"] as Mesh, int(ed["si"]), ed["xf"] as Transform3D)
		st.commit(out)
		var surf_i: int = out.get_surface_count() - 1
		if surf_i >= 0 and mk is Material:
			out.surface_set_material(surf_i, mk as Material)
	_mesh_cache[cache_key] = out
	return out

static func _emit_single_glb_chunk(root: Node3D, bname: String, parts: Array, xforms: Array, vis_end: float) -> void:
	var avg := Vector3.ZERO
	for xf_v in xforms:
		avg += (xf_v as Transform3D).origin
	avg /= float(xforms.size())
	var chunk_r: float = 0.0
	for xf_v in xforms:
		chunk_r = maxf(chunk_r, (xf_v as Transform3D).origin.distance_to(avg))
	var base_key: String = "glb_merged_" + bname.split("_Q")[0]
	var merged_mesh: ArrayMesh = _combine_glb_parts_to_mesh(base_key, parts)
	if merged_mesh == null or merged_mesh.get_surface_count() == 0:
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = merged_mesh
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		var xf: Transform3D = xforms[i] as Transform3D
		mm.set_instance_transform(i, Transform3D(xf.basis, xf.origin - avg))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "%s_SM0" % bname
	mmi.position = avg
	mmi.multimesh = mm
	var tuned_vis: float = minf(vis_end, 185.0)
	mmi.visibility_range_end = chunk_r + tuned_vis
	mmi.set_meta("base_chunk_r", chunk_r)
	mmi.set_meta("base_vis_dist", tuned_vis)
	mmi.set_meta("base_vis_begin_dist", 0.0)
	mmi.set_meta("prop_category", bname)
	mmi.set_meta("local_xf", Transform3D.IDENTITY)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mmi)

static func _collect_glb_parts(n: Node, pxf: Transform3D, out: Array) -> void:
	var cxf: Transform3D = pxf
	if n is Node3D:
		cxf = pxf * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		out.append({"mesh": (n as MeshInstance3D).mesh, "xf": cxf})
	for ch in n.get_children():
		_collect_glb_parts(ch, cxf, out)

# =============================================================================
# SHARED PBR MATERIALS & HD MODULAR PROP GEOMETRY BUILDERS
# =============================================================================
static func _mat(key: String, col: Color, rough: float = 0.72, metal: float = 0.0, emis: float = 0.0) -> StandardMaterial3D:
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if metal > 0.45:
		m.clearcoat_enabled = true
		m.clearcoat = 0.55
	if emis > 0.01:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = emis
	_mat_cache[key] = m
	return m

static func _box(sz: Vector3) -> BoxMesh:
	var k := "box_%.2f_%.2f_%.2f" % [sz.x, sz.y, sz.z]
	if _mesh_cache.has(k):
		return _mesh_cache[k] as BoxMesh
	var b := BoxMesh.new()
	b.size = sz
	_mesh_cache[k] = b
	return b

static func _cyl(rt: float, rb: float, h: float, segs: int = 10) -> CylinderMesh:
	var k := "cyl_%.2f_%.2f_%.2f_%d" % [rt, rb, h, segs]
	if _mesh_cache.has(k):
		return _mesh_cache[k] as CylinderMesh
	var c := CylinderMesh.new()
	c.top_radius = rt
	c.bottom_radius = rb
	c.height = h
	c.radial_segments = segs
	_mesh_cache[k] = c
	return c

static func _sph(r: float, h: float, segs: int = 10) -> SphereMesh:
	var k := "sph_%.2f_%.2f_%d" % [r, h, segs]
	if _mesh_cache.has(k):
		return _mesh_cache[k] as SphereMesh
	var s := SphereMesh.new()
	s.radius = r
	s.height = h
	s.radial_segments = segs
	s.rings = 6
	_mesh_cache[k] = s
	return s

static func _p(mesh: Mesh, mat: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO) -> Dictionary:
	return {"mesh": mesh, "mat": mat, "xf": Transform3D(Basis.from_euler(rot), pos)}

static func _get_or_build_prop_parts(kind: String, accent: Color) -> Array:
	var steel := _mat("steel", Color(0.24, 0.27, 0.32), 0.34, 0.85)
	var alum := _mat("alum", Color(0.76, 0.79, 0.83), 0.28, 0.88)
	var wood := _mat("wood", Color(0.46, 0.31, 0.19), 0.88, 0.0)
	var wood_dk := _mat("wood_dk", Color(0.28, 0.19, 0.12), 0.90, 0.0)
	var roof_slate := _mat("roof_slate", Color(0.18, 0.22, 0.27), 0.78, 0.15)
	var wall_cream := _mat("wall_cream", Color(0.86, 0.84, 0.79), 0.86, 0.0)
	var glass := _mat("glass", Color(0.14, 0.28, 0.40), 0.08, 0.72)
	var orange := _mat("safety_orange", Color(0.95, 0.38, 0.06), 0.48, 0.0)
	var yellow := _mat("safety_yellow", Color(0.96, 0.76, 0.08), 0.46, 0.0)
	var red := _mat("safety_red", Color(0.88, 0.14, 0.14), 0.42, 0.05)
	var white := _mat("white", Color(0.94, 0.95, 0.97), 0.50, 0.0)
	var tire := _mat("tire", Color(0.08, 0.08, 0.09), 0.92, 0.0)
	var led_acc := _mat("led_acc_" + accent.to_html(false), accent, 0.18, 0.2, 2.2)
	var screen := _mat("screen", Color(0.06, 0.09, 0.14), 0.15, 0.2)
	var led_grn := _mat("led_grn", Color(0.12, 0.94, 0.32), 0.18, 0.0, 2.4)
	var led_wht := _mat("led_wht", Color(1.0, 0.94, 0.82), 0.16, 0.0, 2.6)
	var paint_blue := _mat("veh_blue", Color(0.12, 0.32, 0.62), 0.26, 0.55)
	var paint_red := _mat("veh_red", Color(0.76, 0.14, 0.14), 0.26, 0.55)
	var paint_wht := _mat("veh_wht", Color(0.90, 0.92, 0.94), 0.28, 0.45)
	var paint_grn := _mat("veh_grn", Color(0.14, 0.44, 0.26), 0.30, 0.45)
	var gold := _mat("gold", Color(0.95, 0.78, 0.22), 0.18, 0.95)
	var silver := _mat("silver", Color(0.84, 0.87, 0.91), 0.20, 0.95)
	var bronze := _mat("bronze", Color(0.76, 0.48, 0.24), 0.26, 0.90)
	var stone := _mat("stone", Color(0.46, 0.45, 0.42), 0.90, 0.0)
	var moss := _mat("moss", Color(0.22, 0.38, 0.16), 0.92, 0.0)

	match kind:
		"traffic_cone":
			return [
				_p(_box(Vector3(0.42, 0.05, 0.42)), tire, Vector3(0.0, 0.025, 0.0)),
				_p(_cyl(0.04, 0.16, 0.72, 10), orange, Vector3(0.0, 0.40, 0.0)),
				_p(_cyl(0.092, 0.118, 0.16, 10), white, Vector3(0.0, 0.45, 0.0)),
			]
		"course_pole":
			return [
				_p(_cyl(0.036, 0.042, 1.48, 8), orange, Vector3(0.0, 0.74, 0.0)),
				_p(_box(Vector3(0.28, 0.34, 0.025)), white, Vector3(0.14, 1.24, 0.0)),
				_p(_cyl(0.046, 0.046, 0.18, 8), white, Vector3(0.0, 0.96, 0.0)),
			]
		"foam_pad":
			return [
				_p(_box(Vector3(0.76, 1.54, 0.48)), yellow, Vector3(0.0, 0.77, 0.0)),
				_p(_box(Vector3(0.78, 0.24, 0.50)), orange, Vector3(0.0, 1.20, 0.0)),
				_p(_box(Vector3(0.78, 0.24, 0.50)), orange, Vector3(0.0, 0.42, 0.0)),
			]
		"plastic_barrier":
			return [
				_p(_box(Vector3(1.48, 0.86, 0.44)), red, Vector3(0.0, 0.43, 0.0)),
				_p(_box(Vector3(1.36, 0.18, 0.46)), white, Vector3(0.0, 0.64, 0.0)),
			]
		"sign_arrow", "sign_danger", "sign_jump", "sign_drop", "sign_cliff", "sign_rock":
			var face_mat: Material = yellow if (kind == "sign_jump" or kind == "sign_drop" or kind == "sign_rock") else (red if (kind == "sign_danger" or kind == "sign_cliff") else orange)
			var rot_f := Vector3(0.0, 0.0, PI * 0.25 if (kind == "sign_danger" or kind == "sign_jump" or kind == "sign_rock") else 0.0)
			return [
				_p(_cyl(0.042, 0.048, 2.15, 8), steel, Vector3(0.0, 1.075, 0.0)),
				_p(_box(Vector3(0.78, 0.78, 0.06)), face_mat, Vector3(0.0, 1.88, 0.05), rot_f),
				_p(_box(Vector3(0.46, 0.14, 0.075)), white if kind == "sign_arrow" else tire, Vector3(0.0, 1.88, 0.06)),
			]
		"timing_tripod":
			return [
				_p(_cyl(0.032, 0.04, 1.38, 8), alum, Vector3(0.0, 0.69, 0.0)),
				_p(_box(Vector3(0.28, 0.22, 0.34)), steel, Vector3(0.0, 1.44, 0.0)),
				_p(_sph(0.06, 0.12, 8), led_grn, Vector3(0.0, 1.44, 0.18)),
				_p(_cyl(0.024, 0.024, 0.92, 6), steel, Vector3(-0.26, 0.40, 0.22), Vector3(-0.38, 0.0, -0.34)),
				_p(_cyl(0.024, 0.024, 0.92, 6), steel, Vector3(0.26, 0.40, 0.22), Vector3(-0.38, 0.0, 0.34)),
				_p(_cyl(0.024, 0.024, 0.92, 6), steel, Vector3(0.0, 0.40, -0.32), Vector3(0.42, 0.0, 0.0)),
			]
		"led_scoreboard":
			return [
				_p(_cyl(0.16, 0.20, 3.8, 10), steel, Vector3(-2.1, 1.9, 0.0)),
				_p(_cyl(0.16, 0.20, 3.8, 10), steel, Vector3(2.1, 1.9, 0.0)),
				_p(_box(Vector3(5.6, 2.75, 0.42)), steel, Vector3(0.0, 3.35, 0.0)),
				_p(_box(Vector3(5.2, 2.35, 0.46)), screen, Vector3(0.0, 3.35, 0.0)),
				_p(_box(Vector3(5.1, 0.24, 0.48)), led_acc, Vector3(0.0, 4.30, 0.0)),
			]
		"race_clock":
			return [
				_p(_cyl(0.10, 0.14, 3.6, 8), steel, Vector3(0.0, 1.8, 0.0)),
				_p(_box(Vector3(2.4, 1.05, 0.38)), steel, Vector3(0.0, 3.65, 0.0)),
				_p(_box(Vector3(2.1, 0.72, 0.42)), screen, Vector3(0.0, 3.65, 0.0)),
				_p(_box(Vector3(1.8, 0.14, 0.44)), led_grn, Vector3(0.0, 3.65, 0.0)),
			]
		"pa_tower":
			return [
				_p(_cyl(0.09, 0.12, 4.9, 8), steel, Vector3(0.0, 2.45, 0.0)),
				_p(_box(Vector3(0.75, 1.10, 0.62)), tire, Vector3(0.0, 4.55, 0.0)),
				_p(_box(Vector3(0.68, 0.44, 0.56)), steel, Vector3(0.0, 3.72, 0.0)),
			]
		"generator":
			return [
				_p(_box(Vector3(2.05, 1.18, 1.10)), yellow, Vector3(0.0, 0.66, 0.0)),
				_p(_box(Vector3(2.10, 0.16, 1.16)), steel, Vector3(0.0, 0.08, 0.0)),
				_p(_box(Vector3(0.72, 0.48, 0.08)), tire, Vector3(0.35, 0.76, 0.56)),
			]
		"water_tank":
			return [
				_p(_cyl(1.22, 1.25, 2.55, 14), paint_blue, Vector3(0.0, 1.45, 0.0)),
				_p(_cyl(1.30, 1.30, 0.28, 14), steel, Vector3(0.0, 0.14, 0.0)),
			]
		"comm_antenna":
			return [
				_p(_cyl(0.14, 0.34, 10.6, 8), alum, Vector3(0.0, 5.3, 0.0)),
				_p(_box(Vector3(1.6, 0.12, 0.12)), alum, Vector3(0.0, 9.2, 0.0)),
				_p(_sph(0.14, 0.28, 8), red, Vector3(0.0, 10.75, 0.0)),
			]
		"satellite_dish":
			return [
				_p(_cyl(0.14, 0.22, 1.7, 10), steel, Vector3(0.0, 0.85, 0.0)),
				_p(_cyl(1.15, 0.20, 0.42, 14), white, Vector3(0.0, 2.25, 0.18), Vector3(0.95, 0.0, 0.0)),
			]
		"streetlight":
			return [
				_p(_cyl(0.08, 0.13, 6.0, 8), steel, Vector3(0.0, 3.0, 0.0)),
				_p(_box(Vector3(0.14, 0.12, 1.55)), steel, Vector3(0.0, 5.96, 0.72)),
				_p(_box(Vector3(0.32, 0.10, 0.56)), led_wht, Vector3(0.0, 5.88, 1.35)),
			]
		"elec_box":
			return [
				_p(_box(Vector3(0.98, 1.34, 0.62)), alum, Vector3(0.0, 0.67, 0.0)),
				_p(_box(Vector3(0.24, 0.24, 0.05)), yellow, Vector3(0.0, 0.96, 0.32)),
			]
		"trophy_display":
			return [
				_p(_box(Vector3(2.4, 0.86, 1.05)), steel, Vector3(0.0, 0.43, 0.0)),
				_p(_cyl(0.18, 0.10, 0.62, 10), gold, Vector3(0.0, 1.18, 0.0)),
				_p(_cyl(0.15, 0.09, 0.50, 10), silver, Vector3(-0.72, 1.12, 0.0)),
				_p(_cyl(0.14, 0.08, 0.44, 10), bronze, Vector3(0.72, 1.09, 0.0)),
			]
		"bldg_chalet":
			return [
				_p(_box(Vector3(7.2, 3.4, 5.8)), wood, Vector3(0.0, 1.7, 0.0)),
				_p(_box(Vector3(7.8, 0.35, 3.6)), roof_slate, Vector3(0.0, 4.15, -1.5), Vector3(0.46, 0.0, 0.0)),
				_p(_box(Vector3(7.8, 0.35, 3.6)), roof_slate, Vector3(0.0, 4.15, 1.5), Vector3(-0.46, 0.0, 0.0)),
				_p(_box(Vector3(1.4, 2.2, 0.14)), wood_dk, Vector3(0.0, 1.1, 2.92)),
				_p(_box(Vector3(1.4, 1.1, 0.12)), glass, Vector3(-2.1, 2.0, 2.92)),
				_p(_box(Vector3(1.4, 1.1, 0.12)), glass, Vector3(2.1, 2.0, 2.92)),
			]
		"bldg_workshop":
			return [
				_p(_box(Vector3(6.6, 3.2, 5.0)), wall_cream, Vector3(0.0, 1.6, 0.0)),
				_p(_box(Vector3(7.1, 0.32, 5.5)), roof_slate, Vector3(0.0, 3.35, 0.0)),
				_p(_box(Vector3(3.4, 2.35, 0.14)), paint_blue, Vector3(-1.0, 1.18, 2.52)),
				_p(_box(Vector3(1.4, 1.1, 0.12)), glass, Vector3(1.9, 1.85, 2.52)),
			]
		"bldg_booth":
			return [
				_p(_box(Vector3(2.6, 2.5, 2.6)), wood, Vector3(0.0, 1.25, 0.0)),
				_p(_box(Vector3(3.2, 0.28, 3.2)), roof_slate, Vector3(0.0, 2.62, 0.0)),
				_p(_box(Vector3(1.9, 1.0, 0.12)), glass, Vector3(0.0, 1.62, 1.32)),
			]
		"bldg_kiosk":
			return [
				_p(_box(Vector3(3.0, 2.4, 2.2)), wood_dk, Vector3(0.0, 1.2, 0.0)),
				_p(_box(Vector3(3.5, 0.32, 2.8)), led_acc, Vector3(0.0, 2.65, 0.0)),
				_p(_box(Vector3(2.4, 1.05, 0.14)), white, Vector3(0.0, 1.55, 1.12)),
			]
		"bldg_tower":
			return [
				_p(_cyl(0.16, 0.22, 6.8, 8), wood_dk, Vector3(-1.3, 3.4, -1.3)),
				_p(_cyl(0.16, 0.22, 6.8, 8), wood_dk, Vector3(1.3, 3.4, -1.3)),
				_p(_cyl(0.16, 0.22, 6.8, 8), wood_dk, Vector3(-1.3, 3.4, 1.3)),
				_p(_cyl(0.16, 0.22, 6.8, 8), wood_dk, Vector3(1.3, 3.4, 1.3)),
				_p(_box(Vector3(3.5, 0.34, 3.5)), wood, Vector3(0.0, 6.8, 0.0)),
				_p(_box(Vector3(3.5, 1.15, 0.18)), wood, Vector3(0.0, 7.55, 1.66)),
				_p(_box(Vector3(3.9, 0.30, 3.9)), roof_slate, Vector3(0.0, 9.25, 0.0)),
			]
		"bldg_toilet":
			return [
				_p(_box(Vector3(3.2, 2.35, 2.2)), wall_cream, Vector3(0.0, 1.18, 0.0)),
				_p(_box(Vector3(3.6, 0.25, 2.6)), roof_slate, Vector3(0.0, 2.48, 0.0)),
				_p(_box(Vector3(0.82, 1.9, 0.10)), paint_blue, Vector3(-0.78, 0.95, 1.12)),
				_p(_box(Vector3(0.82, 1.9, 0.10)), paint_red, Vector3(0.78, 0.95, 1.12)),
			]
		"veh_truck":
			return [
				_p(_box(Vector3(2.38, 2.1, 4.4)), paint_wht, Vector3(0.0, 1.72, -0.85)),
				_p(_box(Vector3(2.26, 1.48, 1.85)), paint_blue, Vector3(0.0, 1.25, 2.25)),
				_p(_box(Vector3(2.05, 0.65, 0.12)), glass, Vector3(0.0, 1.56, 3.16)),
				_p(_cyl(0.46, 0.46, 0.34, 12), tire, Vector3(-1.08, 0.46, 2.15), Vector3(0.0, 0.0, PI * 0.5)),
				_p(_cyl(0.46, 0.46, 0.34, 12), tire, Vector3(1.08, 0.46, 2.15), Vector3(0.0, 0.0, PI * 0.5)),
				_p(_cyl(0.46, 0.46, 0.34, 12), tire, Vector3(-1.08, 0.46, -1.75), Vector3(0.0, 0.0, PI * 0.5)),
				_p(_cyl(0.46, 0.46, 0.34, 12), tire, Vector3(1.08, 0.46, -1.75), Vector3(0.0, 0.0, PI * 0.5)),
			]
		"veh_van":
			return [
				_p(_box(Vector3(2.0, 1.82, 4.75)), paint_wht, Vector3(0.0, 1.24, 0.0)),
				_p(_box(Vector3(1.78, 0.62, 0.12)), glass, Vector3(0.0, 1.58, 2.38)),
				_p(_cyl(0.38, 0.38, 0.28, 12), tire, Vector3(-0.92, 0.38, 1.55), Vector3(0.0, 0.0, PI * 0.5)),
				_p(_cyl(0.38, 0.38, 0.28, 12), tire, Vector3(0.92, 0.38, 1.55), Vector3(0.0, 0.0, PI * 0.5)),
				_p(_cyl(0.38, 0.38, 0.28, 12), tire, Vector3(-0.92, 0.38, -1.45), Vector3(0.0, 0.0, PI * 0.5)),
				_p(_cyl(0.38, 0.38, 0.28, 12), tire, Vector3(0.92, 0.38, -1.45), Vector3(0.0, 0.0, PI * 0.5)),
			]
		"veh_pickup":
			return [
				_p(_box(Vector3(1.94, 0.72, 4.95)), paint_red, Vector3(0.0, 0.86, 0.0)),
				_p(_box(Vector3(1.86, 0.72, 2.05)), paint_red, Vector3(0.0, 1.52, 0.65)),
				_p(_box(Vector3(1.68, 0.56, 0.12)), glass, Vector3(0.0, 1.52, 1.68)),
				_p(_cyl(0.42, 0.42, 0.30, 12), tire, Vector3(-0.92, 0.42, 1.55), Vector3(0.0, 0.0, PI * 0.5)),
				_p(_cyl(0.42, 0.42, 0.30, 12), tire, Vector3(0.92, 0.42, 1.55), Vector3(0.0, 0.0, PI * 0.5)),
				_p(_cyl(0.42, 0.42, 0.30, 12), tire, Vector3(-0.92, 0.42, -1.55), Vector3(0.0, 0.0, PI * 0.5)),
				_p(_cyl(0.42, 0.42, 0.30, 12), tire, Vector3(0.92, 0.42, -1.55), Vector3(0.0, 0.0, PI * 0.5)),
			]
		"veh_trailer":
			return [
				_p(_box(Vector3(2.05, 0.24, 4.2)), steel, Vector3(0.0, 0.58, 0.0)),
				_p(_box(Vector3(1.96, 1.15, 3.6)), alum, Vector3(0.0, 1.25, -0.2)),
				_p(_cyl(0.36, 0.36, 0.26, 12), tire, Vector3(-0.96, 0.36, -0.35), Vector3(0.0, 0.0, PI * 0.5)),
				_p(_cyl(0.36, 0.36, 0.26, 12), tire, Vector3(0.96, 0.36, -0.35), Vector3(0.0, 0.0, PI * 0.5)),
			]
		"veh_shuttle":
			return [
				_p(_box(Vector3(2.42, 2.32, 7.4)), paint_grn, Vector3(0.0, 1.62, 0.0)),
				_p(_box(Vector3(2.46, 0.62, 6.2)), glass, Vector3(0.0, 2.02, 0.0)),
				_p(_cyl(0.48, 0.48, 0.34, 12), tire, Vector3(-1.12, 0.48, 2.35), Vector3(0.0, 0.0, PI * 0.5)),
				_p(_cyl(0.48, 0.48, 0.34, 12), tire, Vector3(1.12, 0.48, 2.35), Vector3(0.0, 0.0, PI * 0.5)),
				_p(_cyl(0.48, 0.48, 0.34, 12), tire, Vector3(-1.12, 0.48, -2.15), Vector3(0.0, 0.0, PI * 0.5)),
				_p(_cyl(0.48, 0.48, 0.34, 12), tire, Vector3(1.12, 0.48, -2.15), Vector3(0.0, 0.0, PI * 0.5)),
			]
		"veh_car":
			return [
				_p(_box(Vector3(1.78, 0.62, 4.25)), paint_blue, Vector3(0.0, 0.64, 0.0)),
				_p(_box(Vector3(1.62, 0.54, 2.15)), paint_blue, Vector3(0.0, 1.18, -0.15)),
				_p(_box(Vector3(1.58, 0.44, 1.95)), glass, Vector3(0.0, 1.18, -0.15)),
				_p(_cyl(0.32, 0.32, 0.24, 12), tire, Vector3(-0.84, 0.32, 1.32), Vector3(0.0, 0.0, PI * 0.5)),
				_p(_cyl(0.32, 0.32, 0.24, 12), tire, Vector3(0.84, 0.32, 1.32), Vector3(0.0, 0.0, PI * 0.5)),
				_p(_cyl(0.32, 0.32, 0.24, 12), tire, Vector3(-0.84, 0.32, -1.28), Vector3(0.0, 0.0, PI * 0.5)),
				_p(_cyl(0.32, 0.32, 0.24, 12), tire, Vector3(0.84, 0.32, -1.28), Vector3(0.0, 0.0, PI * 0.5)),
			]
		"veh_atv":
			return [
				_p(_box(Vector3(1.02, 0.54, 1.85)), orange, Vector3(0.0, 0.68, 0.0)),
				_p(_cyl(0.30, 0.30, 0.26, 10), tire, Vector3(-0.56, 0.30, 0.62), Vector3(0.0, 0.0, PI * 0.5)),
				_p(_cyl(0.30, 0.30, 0.26, 10), tire, Vector3(0.56, 0.30, 0.62), Vector3(0.0, 0.0, PI * 0.5)),
				_p(_cyl(0.30, 0.30, 0.26, 10), tire, Vector3(-0.56, 0.30, -0.62), Vector3(0.0, 0.0, PI * 0.5)),
				_p(_cyl(0.30, 0.30, 0.26, 10), tire, Vector3(0.56, 0.30, -0.62), Vector3(0.0, 0.0, PI * 0.5)),
			]
		"stone_pillar":
			return [
				_p(_cyl(0.46, 0.92, 3.3, 7), stone, Vector3(0.0, 1.55, 0.0)),
				_p(_cyl(0.28, 0.50, 0.65, 7), stone, Vector3(0.0, 3.32, 0.0)),
				_p(_cyl(0.48, 0.68, 1.4, 7), stone, Vector3(0.58, 0.65, 0.28)),
			]
		"gravel_pile":
			return [
				_p(_sph(1.05, 0.72, 9), stone, Vector3(0.0, 0.16, 0.0)),
				_p(_sph(0.55, 0.44, 7), stone, Vector3(0.52, 0.12, 0.30)),
			]
		"tree_stump":
			return [
				_p(_cyl(0.42, 0.54, 0.82, 10), wood_dk, Vector3(0.0, 0.41, 0.0)),
				_p(_cyl(0.38, 0.38, 0.06, 10), wood, Vector3(0.0, 0.81, 0.0)),
			]
		"mushroom_cluster":
			return [
				_p(_cyl(0.04, 0.05, 0.28, 6), white, Vector3(-0.12, 0.14, 0.04)),
				_p(_sph(0.16, 0.14, 8), red, Vector3(-0.12, 0.28, 0.04)),
				_p(_cyl(0.03, 0.04, 0.20, 6), white, Vector3(0.14, 0.10, -0.06)),
				_p(_sph(0.11, 0.10, 8), red, Vector3(0.14, 0.20, -0.06)),
			]
		"wildflower_tuft":
			return [
				_p(_sph(0.18, 0.16, 6), yellow, Vector3(-0.16, 0.22, 0.10)),
				_p(_sph(0.16, 0.14, 6), white, Vector3(0.18, 0.20, -0.08)),
				_p(_sph(0.14, 0.14, 6), _mat("fl_purple", Color(0.68, 0.34, 0.88), 0.78), Vector3(0.0, 0.25, -0.18)),
				_p(_cyl(0.03, 0.08, 0.22, 6), moss, Vector3(0.0, 0.11, 0.0)),
			]
		"snow_pile":
			return [_p(_sph(1.15, 0.85, 10), white, Vector3(0.0, 0.16, 0.0))]
		"cactus_agave":
			return [
				_p(_cyl(0.16, 0.20, 1.85, 8), _mat("cactus", Color(0.20, 0.42, 0.22), 0.85), Vector3(0.0, 0.92, 0.0)),
				_p(_cyl(0.11, 0.13, 0.78, 8), _mat("cactus", Color(0.20, 0.42, 0.22), 0.85), Vector3(0.28, 1.15, 0.0), Vector3(0.0, 0.0, -0.62)),
			]
		"wet_leaves_patch":
			return [_p(_cyl(0.78, 0.82, 0.05, 8), _mat("wet_leaf", Color(0.38, 0.22, 0.10), 0.32), Vector3(0.0, 0.02, 0.0))]
		"pine_cones_patch":
			return [
				_p(_sph(0.10, 0.18, 6), wood_dk, Vector3(-0.18, 0.08, 0.12)),
				_p(_sph(0.09, 0.16, 6), wood_dk, Vector3(0.14, 0.07, -0.10)),
			]
		"river_reeds":
			var reed_m := _mat("reed", Color(0.28, 0.42, 0.18), 0.82)
			return [
				_p(_cyl(0.015, 0.028, 1.25, 5), reed_m, Vector3(-0.14, 0.62, 0.06), Vector3(0.08, 0.0, 0.06)),
				_p(_cyl(0.015, 0.028, 1.05, 5), reed_m, Vector3(0.12, 0.52, -0.08), Vector3(-0.07, 0.0, -0.08)),
				_p(_cyl(0.015, 0.028, 1.38, 5), reed_m, Vector3(0.02, 0.68, 0.14), Vector3(0.05, 0.0, -0.05)),
			]
	return [_p(_box(Vector3(0.6, 0.6, 0.6)), stone, Vector3(0.0, 0.3, 0.0))]
