class_name TrackObstacleBuilder
extends RefCounted

## Slope-Conforming Downhill MTB Obstacle & Big-Air Feature Builder for Downhill Racing 2027.
## Replaces tiny floating generic ramps with 5 BIG, dramatic, Downhill-Domination-inspired
## features grounded flush into actual Jolt 3D road/terrain raycasts (ZERO floating entry lips,
## support piers plunging -3.8 m into slopes, painted forward chevrons, warning stripes & flags!):
##   1. MEGA_KICKER            (11.0 m L x 6.4 m W x 2.55 m parabolic takeoff lip)
##   2. BIG_TABLETOP           (18.5 m L x 6.2 m W x 2.25 m table deck w/ smooth down-landing)
##   3. STEP_DOWN_DROP         (12.0 m L x 5.8 m W x 2.35 m drop platform + catch mound)
##   4. DOUBLE_SPEED_ROLLERS   (16.5 m L x 6.0 m W sinusoidal twin rollers 1.25 m / 1.65 m)
##   5. NORTH_SHORE_ARCH_BRIDGE(14.5 m L x 5.2 m W x 1.90 m arched timber sky-bridge + kicker)

const TGU := preload("res://systems/world/TrackGeoUtil.gd")

const LAYER_ROAD: int = 1
const LAYER_TERRAIN: int = 2
const LAYER_OBSTACLES: int = 4
const SKIRT_DEPTH_M: float = 3.8
static var _cached_godray_mat: ShaderMaterial = null

static func _emit_mm(parent: Node3D, nm: String, mesh: Mesh, mat: Material, xforms: Array[Transform3D], vis_end: float = 260.0) -> void:
	if xforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = nm
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.visibility_range_end = vis_end
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)

static func build_map_obstacles(
	parent: Node3D,
	world_3d: World3D,
	track_data: Dictionary,
	catalog_entry: Dictionary,
	map_id: String,
	profile: Dictionary
) -> Dictionary:
	if parent == null or world_3d == null:
		return {"count": 0, "grounded": 0, "first_kicker_wp": -1, "first_kicker_pos": Vector3.ZERO}

	# Clear any previous obstacles holder
	var old := parent.get_node_or_null("TrackObstacles")
	if old != null:
		parent.remove_child(old)
		old.queue_free()

	var wps: Array = track_data.get("waypoints", []) as Array
	if wps.size() < 25:
		return {"count": 0, "grounded": 0, "first_kicker_wp": -1, "first_kicker_pos": Vector3.ZERO}

	var wp_positions: Array[Vector3] = []
	for wp_v in wps:
		var wp: Dictionary = wp_v as Dictionary
		wp_positions.append(TGU.blender_to_godot(wp.get("pos", [0.0, 0.0, 0.0]) as Array))

	var bridge_idx: int = int(track_data.get("bridge_idx", -999))
	var infra_excl: Array = track_data.get("_infra_excl_xzr", []) as Array
	var reserved_wps: Array = track_data.get("_reserved_feature_wps", []) as Array
	var used_wps: Array[int] = []
	var candidate_wps: Array[int] = []

	var is_wp_clear_of_reserved := func(wi_c: int, pre_need: int, post_need: int) -> bool:
		for rv in reserved_wps:
			if not (rv is Dictionary):
				continue
			var rd: Dictionary = rv as Dictionary
			var ra: int = int(rd.get("wi_a", -999))
			var rb: int = int(rd.get("wi_b", -999))
			var rpre: int = int(rd.get("pre", 8))
			var rpost: int = int(rd.get("post", 8))
			if (wi_c + post_need) >= (ra - rpre) and (wi_c - pre_need) <= (rb + rpost):
				return false
		return true

	var is_straight_enough := func(wi_s: int) -> bool:
		var i_a: int = maxi(2, wi_s - 4)
		var i_b: int = mini(wps.size() - 3, wi_s + 4)
		var fa: Vector3 = (TGU.get_waypoint_pose(track_data, i_a)["fwd"] as Vector3)
		var fb: Vector3 = (TGU.get_waypoint_pose(track_data, i_b)["fwd"] as Vector3)
		fa.y = 0.0; fb.y = 0.0
		if fa.length_squared() < 0.01 or fb.length_squared() < 0.01:
			return false
		return fa.normalized().angle_to(fb.normalized()) < 0.14

	var is_clear_of_infra := func(pos_c: Vector3) -> bool:
		for ex_v in infra_excl:
			if ex_v is Vector3:
				var ex: Vector3 = ex_v as Vector3
				var dx_e: float = pos_c.x - ex.x
				var dz_e: float = pos_c.z - ex.y
				var min_r: float = maxf(26.0, ex.z + 8.0)
				if dx_e * dx_e + dz_e * dz_e < min_r * min_r:
					return false
		return true

	# 1. Collect all track_data "ramp" placements — strictly enforce straightness, spacing >= 36 wps & infra clearance!
	var placements: Array = track_data.get("placements", []) as Array
	for rec_v in placements:
		var rec: Dictionary = rec_v as Dictionary
		if String(rec.get("category", "")) != "ramp":
			continue
		var r_pos: Vector3 = TGU.blender_to_godot(rec.get("pos", [0.0, 0.0, 0.0]) as Array)
		var wi: int = TGU.find_nearest_waypoint_idx(wp_positions, r_pos)
		if wi < 20 or wi > wps.size() - 28:
			continue
		if abs(wi - bridge_idx) < 22:
			continue
		if not is_straight_enough.call(wi):
			continue
		if not is_clear_of_infra.call(wp_positions[wi]) or not is_wp_clear_of_reserved.call(wi, 10, 14):
			continue
		var too_close_l: bool = false
		for uw in used_wps:
			if abs(wi - uw) < 36:
				too_close_l = true
				break
		if too_close_l:
			continue
		candidate_wps.append(wi)
		used_wps.append(wi)
		reserved_wps.append({"kind": "ramp", "wi_a": wi - 1, "wi_b": wi + 1, "pre": 10, "post": 14})

	# 2. Add scenic mega ramps, cliff drops & tabletops cleanly along straight corridors!
	var loop_ranges: Array = track_data.get("loop_wp_ranges", []) as Array
	var cliff_wps: Array = track_data.get("cliff_wp_indices", []) as Array
	var is_in_loop := func(wi_chk: int) -> bool:
		for lr in loop_ranges:
			var v2: Vector2i = lr as Vector2i
			if wi_chk >= v2.x - 10 and wi_chk <= v2.y + 10:
				return true
		return false

	# Ensure every extended cliff chute gets a dramatic rock-faced CLIFF_DROP_LAUNCH feature!
	var forced_cliff_wps: Dictionary = {}
	for cwi_v in cliff_wps:
		var cwi: int = int(cwi_v)
		if cwi >= 16 and cwi <= wps.size() - 26 and not is_in_loop.call(cwi) and is_clear_of_infra.call(wp_positions[cwi]) and is_wp_clear_of_reserved.call(cwi, 10, 14):
			candidate_wps.append(cwi)
			used_wps.append(cwi)
			reserved_wps.append({"kind": "ramp", "wi_a": cwi - 1, "wi_b": cwi + 1, "pre": 10, "post": 14})
			forced_cliff_wps[cwi] = true

	var bonus_target: int = 8 if wps.size() >= 680 else 6
	var bonus_added: int = 0
	var search_targets: Array[int] = []
	for bi_s in range(bonus_target):
		var frac_s: float = lerpf(0.08, 0.90, float(bi_s) / maxf(1.0, float(bonus_target - 1)))
		search_targets.append(int(float(wps.size()) * frac_s))
	for target_wi in search_targets:
		if bonus_added >= bonus_target:
			break
		var best_wi: int = -1
		for offset in range(0, 48):
			for sgn in [1, -1]:
				var test_wi: int = clampi(target_wi + offset * sgn, 20, wps.size() - 28)
				if abs(test_wi - bridge_idx) < 22 or is_in_loop.call(test_wi) or not is_straight_enough.call(test_wi):
					continue
				if not is_clear_of_infra.call(wp_positions[test_wi]) or not is_wp_clear_of_reserved.call(test_wi, 10, 14):
					continue
				var too_close: bool = false
				for uw in used_wps:
					if abs(test_wi - uw) < 36:
						too_close = true
						break
				if not too_close:
					best_wi = test_wi
					break
			if best_wi >= 0:
				break
		if best_wi >= 0:
			candidate_wps.append(best_wi)
			used_wps.append(best_wi)
			reserved_wps.append({"kind": "ramp", "wi_a": best_wi - 1, "wi_b": best_wi + 1, "pre": 10, "post": 14})
			bonus_added += 1
	track_data["_reserved_feature_wps"] = reserved_wps

	candidate_wps.sort()

	# Shared materials (reused across all obstacles in this map for low draw calls!)
	var accent: Color = profile.get("accent", Color("#38BDF8")) as Color
	var track_tint: Color = profile.get("track_tint", Color(0.76, 0.62, 0.48)) as Color
	var mat_timber := _make_timber_mat(Color(0.56, 0.39, 0.24))
	var mat_timber_dark := _make_timber_mat(Color(0.28, 0.19, 0.12))
	var mat_dirt := _make_dirt_mat(catalog_entry, track_tint)
	var mat_rock := _make_rock_mat(catalog_entry)
	var mat_stripe_white := _make_paint_mat(Color(0.95, 0.96, 0.98))
	var mat_stripe_accent := _make_paint_mat(accent)
	var mat_hazard_yellow := _make_paint_mat(Color("#F59E0B"))
	var mat_hazard_dark := _make_paint_mat(Color(0.08, 0.09, 0.12))
	var mat_pole := _make_metal_mat(Color(0.24, 0.27, 0.31))

	var mat_led := StandardMaterial3D.new()
	mat_led.albedo_color = accent.lightened(0.18)
	mat_led.roughness = 0.22
	mat_led.emission_enabled = true
	mat_led.emission = accent
	mat_led.emission_energy_multiplier = 2.6

	var mats := {
		"timber": mat_timber,
		"timber_dark": mat_timber_dark,
		"dirt": mat_dirt,
		"rock": mat_rock,
		"white": mat_stripe_white,
		"accent": mat_stripe_accent,
		"yellow": mat_hazard_yellow,
		"dark": mat_hazard_dark,
		"pole": mat_pole,
		"led": mat_led,
		"accent_col": accent,
	}

	var holder := Node3D.new()
	holder.name = "TrackObstacles"
	parent.add_child(holder)

	var space: PhysicsDirectSpaceState3D = world_3d.direct_space_state
	var q_road := PhysicsRayQueryParameters3D.new()
	q_road.collision_mask = LAYER_ROAD
	q_road.hit_from_inside = true
	var q_any := PhysicsRayQueryParameters3D.new()
	q_any.collision_mask = LAYER_ROAD | LAYER_TERRAIN
	q_any.hit_from_inside = true

	var archetypes: Array[String] = [
		"MEGA_KICKER",
		"CLIFF_DROP_LAUNCH",
		"SKY_CANYON_KICKER",
		"BIG_TABLETOP",
		"TRIPLE_RHYTHM_WHOOPS",
		"ROCK_GARDEN_SLAB",
		"STEP_DOWN_DROP",
		"DOUBLE_SPEED_ROLLERS",
		"WOODEN_STEP_UP_BOARDWALK",
		"NORTH_SHORE_ARCH_BRIDGE",
	]
	var map_rot: int = absi(map_id.hash()) % archetypes.size()

	var count: int = 0
	var grounded: int = 0
	var first_kicker_wp: int = -1
	var first_kicker_pos: Vector3 = Vector3.ZERO
	var obstacle_positions: Array[Vector3] = []

	for idx in range(candidate_wps.size()):
		var wi: int = candidate_wps[idx]
		var pose_p: Dictionary = TGU.get_waypoint_pose(track_data, maxi(0, wi - 2))
		var pose: Dictionary = TGU.get_waypoint_pose(track_data, wi)
		var pose_n: Dictionary = TGU.get_waypoint_pose(track_data, mini(wi + 2, wps.size() - 1))
		var center: Vector3 = pose["pos"] as Vector3
		# True centered road chord tangent so 16-23m ramps sit 100% aligned inside the road!
		var fwd_raw: Vector3 = (pose_n["pos"] as Vector3) - (pose_p["pos"] as Vector3)
		fwd_raw.y = 0.0
		if fwd_raw.length_squared() < 0.01:
			fwd_raw = pose["fwd"] as Vector3
			fwd_raw.y = 0.0
		if fwd_raw.length_squared() < 0.01:
			fwd_raw = Vector3.FORWARD
		var flat_fwd: Vector3 = fwd_raw.normalized()
		var right: Vector3 = flat_fwd.cross(Vector3.UP).normalized()
		var max_road_w: float = clampf(float(pose.get("width_m", 7.6)) - 1.5, 4.2, 6.2)

		# Early showcase sequence: #0 MEGA_KICKER, #1 CLIFF_DROP_LAUNCH, #2 SKY_CANYON_KICKER!
		var kind: String
		if forced_cliff_wps.has(wi):
			kind = "CLIFF_DROP_LAUNCH"
		elif idx == 0:
			kind = "MEGA_KICKER"
		elif idx == 1:
			kind = "CLIFF_DROP_LAUNCH"
		elif idx == 2:
			kind = "SKY_CANYON_KICKER"
		else:
			kind = archetypes[(idx + map_rot) % archetypes.size()]
		var built_ok: bool = _build_single_obstacle(
			holder, space, q_road, q_any, center, flat_fwd, right, kind, idx, mats, max_road_w
		)
		if built_ok:
			count += 1
			grounded += 1
			obstacle_positions.append(center)
			if first_kicker_wp < 0 and (kind == "MEGA_KICKER" or kind == "BIG_TABLETOP"):
				first_kicker_wp = wi
				first_kicker_pos = center

	return {
		"count": count,
		"grounded": grounded,
		"first_kicker_wp": first_kicker_wp,
		"first_kicker_pos": first_kicker_pos,
		"obstacle_positions": obstacle_positions,
	}

static func _ray_y(space: PhysicsDirectSpaceState3D, q_road: PhysicsRayQueryParameters3D, q_any: PhysicsRayQueryParameters3D, pt: Vector3, ref_y: float) -> float:
	q_road.from = Vector3(pt.x, ref_y + 22.0, pt.z)
	q_road.to = Vector3(pt.x, ref_y - 26.0, pt.z)
	var hr: Dictionary = space.intersect_ray(q_road)
	if not hr.is_empty():
		return (hr["position"] as Vector3).y
	q_any.from = Vector3(pt.x, ref_y + 22.0, pt.z)
	q_any.to = Vector3(pt.x, ref_y - 26.0, pt.z)
	var ha: Dictionary = space.intersect_ray(q_any)
	if not ha.is_empty():
		return (ha["position"] as Vector3).y
	return ref_y

static func _build_single_obstacle(
	holder: Node3D,
	space: PhysicsDirectSpaceState3D,
	q_road: PhysicsRayQueryParameters3D,
	q_any: PhysicsRayQueryParameters3D,
	center: Vector3,
	flat_fwd: Vector3,
	right: Vector3,
	kind: String,
	idx: int,
	mats: Dictionary,
	max_road_w: float = 7.2
) -> bool:
	var length_m: float = 16.5
	var width_m: float = 7.0
	var segs: int = 24
	match kind:
		"MEGA_KICKER":
			length_m = 16.5; width_m = 7.0; segs = 24
		"SKY_CANYON_KICKER":
			length_m = 20.5; width_m = 7.2; segs = 24
		"CLIFF_DROP_LAUNCH":
			length_m = 18.0; width_m = 7.0; segs = 24
		"BIG_TABLETOP":
			length_m = 23.0; width_m = 6.8; segs = 24
		"STEP_DOWN_DROP":
			length_m = 15.0; width_m = 6.4; segs = 24
		"DOUBLE_SPEED_ROLLERS":
			length_m = 19.5; width_m = 6.4; segs = 24
		"TRIPLE_RHYTHM_WHOOPS":
			length_m = 21.0; width_m = 6.4; segs = 28
		"ROCK_GARDEN_SLAB":
			length_m = 17.0; width_m = 6.6; segs = 24
		"WOODEN_STEP_UP_BOARDWALK":
			length_m = 19.0; width_m = 5.4; segs = 24
		"NORTH_SHORE_ARCH_BRIDGE":
			length_m = 17.5; width_m = 5.8; segs = 24
	width_m = minf(width_m, max_road_w)

	var half_l: float = length_m * 0.5
	var half_w: float = width_m * 0.5

	var p_entry: Vector3 = center - flat_fwd * half_l
	var p_exit: Vector3 = center + flat_fwd * half_l
	var entry_y: float = _ray_y(space, q_road, q_any, p_entry, center.y)
	var mid_y: float = _ray_y(space, q_road, q_any, center, center.y)
	var exit_y: float = _ray_y(space, q_road, q_any, p_exit, center.y)

	# Local obstacle frame: +X = right, +Y = UP, -Z = flat_fwd (so z = +half_l is entry, z = -half_l is exit!)
	var obs_root := Node3D.new()
	obs_root.name = "Obstacle_%02d_%s" % [idx, kind]
	obs_root.transform = Transform3D(Basis(right, Vector3.UP, -flat_fwd), Vector3(center.x, 0.0, center.z))
	holder.add_child(obs_root)

	# Build per-station profile heights (world Y coordinates) conforming directly to road slope!
	var zs: Array[float] = []
	var ys_top: Array[float] = []
	var ys_base: Array[float] = []
	for si in range(segs + 1):
		var t: float = float(si) / float(segs) # 0.0 = entry, 1.0 = exit
		var z_local: float = lerpf(half_l, -half_l, t)
		# Quadratic Bezier interpolation through actual road entry/mid/exit Y!
		var road_y: float = (1.0 - t) * (1.0 - t) * entry_y + 2.0 * (1.0 - t) * t * mid_y + t * t * exit_y
		var lift: float = 0.0
		match kind:
			"MEGA_KICKER":
				lift = lerpf(-0.14, 3.40, pow(t, 1.50))
			"SKY_CANYON_KICKER":
				lift = lerpf(-0.14, 4.20, pow(t, 1.48))
			"CLIFF_DROP_LAUNCH":
				if t < 0.68:
					var u_cl: float = t / 0.68
					lift = lerpf(-0.14, 3.90, pow(u_cl, 1.25))
				else:
					lift = 3.90
			"BIG_TABLETOP":
				if t < 0.35:
					var u: float = t / 0.35
					lift = lerpf(-0.14, 3.10, smoothstep(0.0, 1.0, u))
				elif t <= 0.65:
					lift = 3.10
				else:
					var d: float = (t - 0.65) / 0.35
					lift = lerpf(3.10, -0.14, smoothstep(0.0, 1.0, d))
			"STEP_DOWN_DROP":
				if t < 0.62:
					var u2: float = t / 0.62
					lift = lerpf(-0.14, 2.95, pow(u2, 1.15))
				else:
					lift = 2.95
			"DOUBLE_SPEED_ROLLERS":
				if t < 0.5:
					lift = lerpf(-0.12, 1.65, sin((t / 0.5) * PI))
				else:
					lift = lerpf(-0.12, 2.15, sin(((t - 0.5) / 0.5) * PI))
				if si == 0 or si == segs:
					lift = -0.14
			"TRIPLE_RHYTHM_WHOOPS":
				var wave_p: float = sin(t * PI * 3.0)
				lift = lerpf(-0.10, 1.15 + t * 0.45, maxf(0.0, absf(wave_p))) if (si > 0 and si < segs) else -0.14
			"ROCK_GARDEN_SLAB":
				var slab_env: float = sin(t * PI)
				var crag: float = 0.22 * sin(t * PI * 7.0) + 0.14 * cos(t * PI * 11.0)
				lift = (0.85 * slab_env + crag * slab_env) if (si > 0 and si < segs) else -0.14
			"WOODEN_STEP_UP_BOARDWALK":
				if t < 0.30:
					lift = lerpf(-0.14, 1.65, smoothstep(0.0, 1.0, t / 0.30))
				elif t <= 0.72:
					lift = 1.65 + sin(((t - 0.30) / 0.42) * PI) * 0.35
				else:
					lift = lerpf(1.65, -0.14, smoothstep(0.0, 1.0, (t - 0.72) / 0.28))
			"NORTH_SHORE_ARCH_BRIDGE":
				var arch: float = sin(t * PI) * 2.45
				var kick: float = maxf(0.0, (t - 0.72) / 0.28) * 0.60
				lift = (arch + kick) if (si > 0 and si < segs) else -0.14

		zs.append(z_local)
		ys_top.append(road_y + lift)
		ys_base.append(road_y - (SKIRT_DEPTH_M + 2.8 if kind == "CLIFF_DROP_LAUNCH" else SKIRT_DEPTH_M))

	var use_dirt_body: bool = (kind == "BIG_TABLETOP" or kind == "DOUBLE_SPEED_ROLLERS" or kind == "TRIPLE_RHYTHM_WHOOPS" or kind == "ROCK_GARDEN_SLAB" or kind == "CLIFF_DROP_LAUNCH")
	var use_rock_body: bool = (kind == "CLIFF_DROP_LAUNCH" or kind == "ROCK_GARDEN_SLAB")
	var mat_deck: Material = (mats["rock"] if use_rock_body else (mats["dirt"] if use_dirt_body else mats["timber"])) as Material
	var mat_side: Material = (mats["rock"] if use_rock_body else (mats["dirt"] if use_dirt_body else mats["timber_dark"])) as Material

	# 1. Rideable curved top deck mesh with SHARED SMOOTH VERTEX NORMALS + LAYER_ROAD = 1 trimesh collider!
	var d_verts := PackedVector3Array()
	var d_norms := PackedVector3Array()
	var d_uvs := PackedVector2Array()
	var d_indices := PackedInt32Array()
	d_verts.resize((segs + 1) * 2)
	d_norms.resize((segs + 1) * 2)
	d_uvs.resize((segs + 1) * 2)
	for si in range(segs + 1):
		var z_s: float = zs[si]
		var y_s: float = ys_top[si]
		var v_s: float = float(si) * (10.0 / float(segs))
		var i_l: int = si * 2
		var i_r: int = si * 2 + 1
		d_verts[i_l] = Vector3(-half_w, y_s, z_s)
		d_verts[i_r] = Vector3(half_w, y_s, z_s)
		d_uvs[i_l] = Vector2(0.0, v_s)
		d_uvs[i_r] = Vector2(1.5, v_s)
		d_norms[i_l] = Vector3.ZERO
		d_norms[i_r] = Vector3.ZERO
	d_indices.resize(segs * 6)
	for si in range(segs):
		var l0: int = si * 2
		var r0: int = l0 + 1
		var l1: int = (si + 1) * 2
		var r1: int = l1 + 1
		var base_idx: int = si * 6
		# +Y facing (Godot CW winding: l0, l1, r1 and l0, r1, r0)
		d_indices[base_idx] = l0; d_indices[base_idx + 1] = l1; d_indices[base_idx + 2] = r1
		d_indices[base_idx + 3] = l0; d_indices[base_idx + 4] = r1; d_indices[base_idx + 5] = r0
		var e1: Vector3 = d_verts[r1] - d_verts[l0]
		var e2: Vector3 = d_verts[l1] - d_verts[l0]
		var fn: Vector3 = e1.cross(e2)
		if fn.y < 0.0:
			fn = -fn
		d_norms[l0] += fn; d_norms[l1] += fn; d_norms[r1] += fn; d_norms[r0] += fn
	for vi in range(d_norms.size()):
		d_norms[vi] = d_norms[vi].normalized() if d_norms[vi].length_squared() > 1e-6 else Vector3.UP
	var d_arrs: Array = []
	d_arrs.resize(Mesh.ARRAY_MAX)
	d_arrs[Mesh.ARRAY_VERTEX] = d_verts
	d_arrs[Mesh.ARRAY_NORMAL] = d_norms
	d_arrs[Mesh.ARRAY_TEX_UV] = d_uvs
	d_arrs[Mesh.ARRAY_INDEX] = d_indices
	var deck_mesh := ArrayMesh.new()
	deck_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, d_arrs)

	var deck_mi := MeshInstance3D.new()
	deck_mi.name = "Deck"
	deck_mi.mesh = deck_mesh
	deck_mi.material_override = mat_deck
	deck_mi.visibility_range_end = 220.0
	deck_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	obs_root.add_child(deck_mi)

	var deck_sb := StaticBody3D.new()
	deck_sb.name = "Deck_Col"
	deck_sb.collision_layer = LAYER_ROAD
	deck_sb.collision_mask = 0
	var deck_cs := CollisionShape3D.new()
	var deck_shape: ConcavePolygonShape3D = deck_mesh.create_trimesh_shape()
	if deck_shape != null:
		deck_shape.backface_collision = true
	deck_cs.shape = deck_shape
	deck_sb.add_child(deck_cs)
	deck_mi.add_child(deck_sb)

	# 2. Solid deep skirts / earthen side banks + closed rear end-cap wall + Skirt_Col (ZERO hollow clipping!)
	var sst := SurfaceTool.new()
	sst.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cst := SurfaceTool.new()
	cst.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_col_tris: bool = false
	var skirt_flare: float = 1.65 if use_dirt_body else 0.12
	for si in range(segs):
		var z0: float = zs[si]
		var z1: float = zs[si + 1]
		var y0: float = ys_top[si]
		var y1: float = ys_top[si + 1]
		var b0: float = ys_base[si]
		var b1: float = ys_base[si + 1]
		if not use_dirt_body:
			# Thick timber fascia underside (0.28 m deep) instead of solid earth wall for North-Shore look
			b0 = y0 - 0.30
			b1 = y1 - 0.30
		var l0 := Vector3(-half_w, y0, z0)
		var l1 := Vector3(-half_w, y1, z1)
		var lb0 := Vector3(-half_w - skirt_flare, b0, z0)
		var lb1 := Vector3(-half_w - skirt_flare, b1, z1)
		sst.set_uv(Vector2(0.0, 0.0)); sst.add_vertex(lb0)
		sst.set_uv(Vector2(1.0, 0.0)); sst.add_vertex(lb1)
		sst.set_uv(Vector2(1.0, 1.0)); sst.add_vertex(l1)
		sst.set_uv(Vector2(0.0, 0.0)); sst.add_vertex(lb0)
		sst.set_uv(Vector2(1.0, 1.0)); sst.add_vertex(l1)
		sst.set_uv(Vector2(0.0, 1.0)); sst.add_vertex(l0)

		var r0 := Vector3(half_w, y0, z0)
		var r1 := Vector3(half_w, y1, z1)
		var rb0 := Vector3(half_w + skirt_flare, b0, z0)
		var rb1 := Vector3(half_w + skirt_flare, b1, z1)
		sst.set_uv(Vector2(0.0, 0.0)); sst.add_vertex(rb0)
		sst.set_uv(Vector2(0.0, 1.0)); sst.add_vertex(r0)
		sst.set_uv(Vector2(1.0, 1.0)); sst.add_vertex(r1)
		sst.set_uv(Vector2(0.0, 0.0)); sst.add_vertex(rb0)
		sst.set_uv(Vector2(1.0, 1.0)); sst.add_vertex(r1)
		sst.set_uv(Vector2(1.0, 0.0)); sst.add_vertex(rb1)

		# Side-skirt solid wall collision ONLY where elevated > 0.55 m above local road Bezier curve!
		var t_mid: float = (float(si) + 0.5) / float(segs)
		var road_mid_s: float = (1.0 - t_mid) * (1.0 - t_mid) * entry_y + 2.0 * (1.0 - t_mid) * t_mid * mid_y + t_mid * t_mid * exit_y
		if ((y0 + y1) * 0.5) > road_mid_s + 0.55:
			var l_col0 := Vector3(-half_w, y0 - 0.06, z0)
			var l_col1 := Vector3(-half_w, y1 - 0.06, z1)
			var lb_col0 := Vector3(-half_w, ys_base[si], z0)
			var lb_col1 := Vector3(-half_w, ys_base[si + 1], z1)
			cst.add_vertex(lb_col0); cst.add_vertex(lb_col1); cst.add_vertex(l_col1)
			cst.add_vertex(lb_col0); cst.add_vertex(l_col1); cst.add_vertex(l_col0)
			var r_col0 := Vector3(half_w, y0 - 0.06, z0)
			var r_col1 := Vector3(half_w, y1 - 0.06, z1)
			var rb_col0 := Vector3(half_w, ys_base[si], z0)
			var rb_col1 := Vector3(half_w, ys_base[si + 1], z1)
			cst.add_vertex(rb_col0); cst.add_vertex(r_col0); cst.add_vertex(r_col1)
			cst.add_vertex(rb_col0); cst.add_vertex(r_col1); cst.add_vertex(rb_col1)
			has_col_tris = true

	# Close vertical exit/drop end-cap wall on kickers & drops so ramps are solid from behind!
	if kind == "MEGA_KICKER" or kind == "SKY_CANYON_KICKER" or kind == "CLIFF_DROP_LAUNCH" or kind == "STEP_DOWN_DROP":
		var ze: float = zs[segs]
		var ye_t: float = ys_top[segs]
		var ye_b: float = ys_base[segs]
		var e_lt := Vector3(-half_w, ye_t, ze)
		var e_rt := Vector3(half_w, ye_t, ze)
		var e_lb := Vector3(-half_w - (skirt_flare if use_dirt_body else 0.0), ye_b, ze)
		var e_rb := Vector3(half_w + (skirt_flare if use_dirt_body else 0.0), ye_b, ze)
		sst.set_uv(Vector2(0.0, 1.0)); sst.add_vertex(e_lt)
		sst.set_uv(Vector2(1.0, 1.0)); sst.add_vertex(e_rt)
		sst.set_uv(Vector2(1.0, 0.0)); sst.add_vertex(e_rb)
		sst.set_uv(Vector2(0.0, 1.0)); sst.add_vertex(e_lt)
		sst.set_uv(Vector2(1.0, 0.0)); sst.add_vertex(e_rb)
		sst.set_uv(Vector2(0.0, 0.0)); sst.add_vertex(e_lb)
		# Collision rear wall recessed 0.08 m forward so lip takeoff stays 100% snag-free!
		var ze_c: float = ze + 0.08
		var clt := Vector3(-half_w, ye_t - 0.14, ze_c)
		var crt := Vector3(half_w, ye_t - 0.14, ze_c)
		var clb := Vector3(-half_w, ye_b, ze_c)
		var crb := Vector3(half_w, ye_b, ze_c)
		cst.add_vertex(clt); cst.add_vertex(crt); cst.add_vertex(crb)
		cst.add_vertex(clt); cst.add_vertex(crb); cst.add_vertex(clb)
		has_col_tris = true

	sst.generate_normals()
	var skirt_mi := MeshInstance3D.new()
	skirt_mi.name = "Skirt"
	skirt_mi.mesh = sst.commit()
	skirt_mi.material_override = mat_side
	skirt_mi.visibility_range_end = 220.0
	skirt_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	obs_root.add_child(skirt_mi)

	if has_col_tris:
		var skirt_col_mesh: ArrayMesh = cst.commit()
		var skirt_shape: ConcavePolygonShape3D = skirt_col_mesh.create_trimesh_shape()
		if skirt_shape != null:
			skirt_shape.backface_collision = true
			var skirt_sb := StaticBody3D.new()
			skirt_sb.name = "Skirt_Col"
			skirt_sb.collision_layer = LAYER_OBSTACLES
			skirt_sb.collision_mask = 0
			skirt_sb.set_meta("obstacle_kind", "ramp_wall")
			var skirt_cs := CollisionShape3D.new()
			skirt_cs.shape = skirt_shape
			skirt_sb.add_child(skirt_cs)
			skirt_mi.add_child(skirt_sb)

	# 3. Structural timber support piers plunging -3.8 m into slope (batched into 1 MultiMesh!)
	var mat_dark := mats["timber_dark"] as Material
	var unit_box := BoxMesh.new()
	unit_box.size = Vector3.ONE
	var dark_xfs: Array[Transform3D] = []
	var accent_xfs: Array[Transform3D] = []
	var white_xfs: Array[Transform3D] = []
	var led_xfs: Array[Transform3D] = []
	var yellow_xfs: Array[Transform3D] = []
	if not use_dirt_body:
		var post_stations: Array[int] = [maxi(1, segs / 4), segs / 2, mini(segs - 1, (segs * 3) / 4), segs]
		for ps_i in post_stations:
			var pz: float = zs[ps_i]
			var py_top: float = ys_top[ps_i] - 0.14
			var py_bot: float = ys_base[ps_i]
			var ph: float = maxf(0.8, py_top - py_bot)
			for side_s in [-1.0, 1.0]:
				var px: float = float(side_s) * (half_w - 0.38)
				dark_xfs.append(Transform3D(Basis.IDENTITY.scaled(Vector3(0.32, ph, 0.32)), Vector3(px, (py_top + py_bot) * 0.5, pz)))
			# Cross brace beam linking left & right piers
			dark_xfs.append(Transform3D(Basis.IDENTITY.scaled(Vector3(width_m - 0.9, 0.24, 0.22)), Vector3(0.0, py_top - 0.32, pz)))

		# Entry dirt wedge apron pitched flush to road slope & tucked slightly under deck entry lip
		var apron_mi := MeshInstance3D.new()
		var apron_box := BoxMesh.new()
		apron_box.size = Vector3(width_m + 0.4, 0.36, 2.4)
		apron_mi.mesh = apron_box
		apron_mi.material_override = mats["dirt"] as Material
		var apron_pitch: float = atan2(mid_y - entry_y, half_l)
		apron_mi.transform = Transform3D(
			Basis(Vector3.RIGHT, apron_pitch),
			Vector3(0.0, ys_top[0] - 0.16, half_l + 0.72)
		)
		apron_mi.visibility_range_end = 220.0
		apron_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		obs_root.add_child(apron_mi)

	# 4. Transverse timber grip cleats (1 MultiMeshInstance3D draw call!) + side curb rails
	var cleat_mm := MultiMesh.new()
	cleat_mm.transform_format = MultiMesh.TRANSFORM_3D
	var cleat_box := BoxMesh.new()
	cleat_box.size = Vector3(width_m - 0.35, 0.032, 0.16)
	cleat_mm.mesh = cleat_box
	var cleat_count: int = segs * 2
	cleat_mm.instance_count = cleat_count
	for ci in range(cleat_count):
		var frac: float = (float(ci) + 0.5) / float(cleat_count)
		var f_idx: float = frac * float(segs)
		var i0: int = clampi(int(floor(f_idx)), 0, segs - 1)
		var lt: float = f_idx - float(i0)
		var cz: float = lerpf(zs[i0], zs[i0 + 1], lt)
		var cy: float = lerpf(ys_top[i0], ys_top[i0 + 1], lt) + 0.012
		var pitch_c: float = atan2(ys_top[i0 + 1] - ys_top[i0], zs[i0] - zs[i0 + 1])
		var b_c := Basis(Vector3.RIGHT, pitch_c)
		cleat_mm.set_instance_transform(ci, Transform3D(b_c, Vector3(0.0, cy, cz)))
	var cleat_mmi := MultiMeshInstance3D.new()
	cleat_mmi.name = "GripCleats"
	cleat_mmi.multimesh = cleat_mm
	cleat_mmi.material_override = mat_dark
	cleat_mmi.visibility_range_end = 120.0
	cleat_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	obs_root.add_child(cleat_mmi)

	# Rounded 10-segment side log curbs + HDR LED strips batched into MultiMeshInstance3Ds!
	var log_curb_mesh := CylinderMesh.new()
	log_curb_mesh.top_radius = 0.135
	log_curb_mesh.bottom_radius = 0.135
	log_curb_mesh.height = 1.0
	log_curb_mesh.radial_segments = 10
	log_curb_mesh.rings = 1
	var curb_accent_xfs: Array[Transform3D] = []
	var curb_white_xfs: Array[Transform3D] = []
	for si in range(segs):
		var z0: float = zs[si]
		var z1: float = zs[si + 1]
		var y0: float = ys_top[si]
		var y1: float = ys_top[si + 1]
		var dz: float = z0 - z1
		var dy: float = y1 - y0
		var seg_l: float = sqrt(dz * dz + dy * dy)
		var pitch_s: float = atan2(dy, dz)
		var cyl_b := (Basis(Vector3.RIGHT, pitch_s) * Basis(Vector3.RIGHT, PI * 0.5)).scaled_local(Vector3(1.0, seg_l + 0.10, 0.92))
		var lb := Basis(Vector3.RIGHT, pitch_s).scaled_local(Vector3(0.06, 0.045, seg_l + 0.04))
		for side_s in [-1.0, 1.0]:
			var rx: float = float(side_s) * (half_w + 0.09)
			var rz: float = (z0 + z1) * 0.5
			var ry: float = (y0 + y1) * 0.5
			if (si % 2 == 0):
				curb_accent_xfs.append(Transform3D(cyl_b, Vector3(rx, ry + 0.09, rz)))
			else:
				curb_white_xfs.append(Transform3D(cyl_b, Vector3(rx, ry + 0.09, rz)))
			led_xfs.append(Transform3D(lb, Vector3(rx, ry + 0.23, rz)))

	# 5. Bold painted forward ^ chevrons & hazard edge stripes (batched into MultiMesh!)
	var mark_idx: int = segs - 2 if kind != "BIG_TABLETOP" else segs / 2
	var mz: float = (zs[mark_idx] + zs[mark_idx + 1]) * 0.5
	var my: float = (ys_top[mark_idx] + ys_top[mark_idx + 1]) * 0.5 + 0.024
	var mpitch: float = atan2(ys_top[mark_idx + 1] - ys_top[mark_idx], zs[mark_idx] - zs[mark_idx + 1])
	for side_s in [-1.0, 1.0]:
		var cv_xf := Transform3D((Basis(Vector3.RIGHT, mpitch) * Basis(Vector3.UP, -float(side_s) * 0.58)).scaled_local(Vector3(1.65, 0.018, 0.34)), Vector3(float(side_s) * 0.65, my, mz))
		if kind == "STEP_DOWN_DROP":
			yellow_xfs.append(cv_xf)
		else:
			white_xfs.append(cv_xf)

	if kind == "STEP_DOWN_DROP" or kind == "CLIFF_DROP_LAUNCH" or kind == "SKY_CANYON_KICKER":
		# Bold alternating yellow/black hazard stripe right across the drop/launch lip!
		var lip_y: float = ys_top[segs] + 0.022
		var lip_z: float = zs[segs] + 0.28
		var seg_w: float = width_m / 8.0
		for hi in range(8):
			var h_xf := Transform3D(Basis.IDENTITY.scaled(Vector3(seg_w, 0.025, 0.56)), Vector3(-half_w + (float(hi) + 0.5) * seg_w, lip_y, lip_z))
			if (hi % 2 == 0):
				yellow_xfs.append(h_xf)
			else:
				dark_xfs.append(h_xf)
		# Sheer granite cliff drop face wall (for CLIFF_DROP_LAUNCH) + groomed catch-mound landing pad downslope!
		if kind == "CLIFF_DROP_LAUNCH":
			var cface_mi := MeshInstance3D.new()
			var cface_box := BoxMesh.new()
			var cf_h: float = maxf(4.2, ys_top[segs] - ys_base[segs])
			cface_box.size = Vector3(width_m + 3.2, cf_h, 1.4)
			cface_mi.mesh = cface_box
			cface_mi.material_override = mats["rock"] as Material
			cface_mi.position = Vector3(0.0, ys_top[segs] - cf_h * 0.5, zs[segs] + 0.65)
			cface_mi.visibility_range_end = 260.0
			cface_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			obs_root.add_child(cface_mi)
		var land_dist: float = 11.5 if kind == "SKY_CANYON_KICKER" else (10.0 if kind == "CLIFF_DROP_LAUNCH" else 8.0)
		var land_pt: Vector3 = center + flat_fwd * (half_l + land_dist)
		var land_y: float = _ray_y(space, q_road, q_any, land_pt, exit_y)
		var mound_mi := MeshInstance3D.new()
		var mound_box := BoxMesh.new()
		mound_box.size = Vector3(width_m + 1.8, 2.2, 11.0)
		mound_mi.mesh = mound_box
		mound_mi.material_override = mats["dirt"] as Material
		mound_mi.position = Vector3(0.0, land_y - 0.72, -half_l - land_dist)
		mound_mi.rotation = Vector3(-0.24, 0.0, 0.0)
		mound_mi.visibility_range_end = 260.0
		mound_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		obs_root.add_child(mound_mi)

	# 6. Twin tall race marker feather flags flanking takeoff lip (strictly outside half_w + 0.45 m!)
	var flag_z: float = zs[segs] if (kind != "BIG_TABLETOP" and kind != "DOUBLE_SPEED_ROLLERS") else zs[segs / 2]
	var flag_y: float = ys_top[segs] if (kind != "BIG_TABLETOP" and kind != "DOUBLE_SPEED_ROLLERS") else ys_top[segs / 2]
	var pole_m := CylinderMesh.new()
	pole_m.top_radius = 0.04
	pole_m.bottom_radius = 0.05
	pole_m.height = 4.2
	var pole_xfs: Array[Transform3D] = []
	for side_s in [-1.0, 1.0]:
		var fx: float = float(side_s) * (half_w + 0.55)
		var f_base_y: float = flag_y - 0.8
		pole_xfs.append(Transform3D(Basis.IDENTITY, Vector3(fx, f_base_y + 1.4, flag_z)))
		accent_xfs.append(Transform3D(Basis.IDENTITY.scaled(Vector3(0.05, 1.85, 0.65)), Vector3(fx, f_base_y + 2.55, flag_z - 0.34)))
		# Side marker collider strictly outside rideable deck width!
		var fsb := StaticBody3D.new()
		fsb.collision_layer = LAYER_OBSTACLES
		fsb.collision_mask = 0
		var fcs := CollisionShape3D.new()
		var fbx := BoxShape3D.new()
		fbx.size = Vector3(0.45, 4.2, 0.45)
		fcs.shape = fbx
		fcs.position = Vector3(fx + float(side_s) * 0.25, f_base_y + 1.4, flag_z)
		fsb.add_child(fcs)
		obs_root.add_child(fsb)

	# Emit batched obstacle detail MultiMeshes (collapses ~75 meshes/obstacle -> 7 draw calls!)
	_emit_mm(obs_root, "ObsDarkMM", unit_box, mat_dark, dark_xfs, 180.0)
	_emit_mm(obs_root, "ObsAccentMM", unit_box, mats["accent"] as Material, accent_xfs, 180.0)
	_emit_mm(obs_root, "ObsWhiteMM", unit_box, mats["white"] as Material, white_xfs, 150.0)
	_emit_mm(obs_root, "ObsCurbAccentMM", log_curb_mesh, mats["accent"] as Material, curb_accent_xfs, 180.0)
	_emit_mm(obs_root, "ObsCurbWhiteMM", log_curb_mesh, mats["white"] as Material, curb_white_xfs, 180.0)
	_emit_mm(obs_root, "ObsLedMM", unit_box, mats["led"] as Material, led_xfs, 135.0)
	_emit_mm(obs_root, "ObsYellowMM", unit_box, mats["yellow"] as Material, yellow_xfs, 150.0)
	_emit_mm(obs_root, "ObsPolesMM", pole_m, mats["pole"] as Material, pole_xfs, 180.0)

	# 7. Takeoff beacon OmniLight3D + subtle god-ray FogVolume on major air/bridge obstacles
	if kind == "MEGA_KICKER" or kind == "STEP_DOWN_DROP" or kind == "NORTH_SHORE_ARCH_BRIDGE":
		var beacon := OmniLight3D.new()
		beacon.name = "ObstacleTakeoffBeacon"
		beacon.position = Vector3(0.0, flag_y + 2.2, flag_z)
		beacon.omni_range = 11.0
		beacon.light_energy = 1.6
		beacon.light_color = (mats["accent_col"] as Color).lerp(Color(1.0, 0.96, 0.88), 0.55)
		beacon.light_volumetric_fog_energy = 2.0
		beacon.shadow_enabled = false
		beacon.distance_fade_enabled = true
		beacon.distance_fade_begin = 40.0
		beacon.distance_fade_length = 12.0
		obs_root.add_child(beacon)

		if kind == "MEGA_KICKER":
			var beam_mi := MeshInstance3D.new()
			beam_mi.name = "Obstacle_GodRayBeam"
			var cm := CylinderMesh.new()
			cm.top_radius = 0.9
			cm.bottom_radius = 3.2
			cm.height = 4.6
			cm.radial_segments = 14
			cm.rings = 1
			cm.cap_top = false
			cm.cap_bottom = false
			beam_mi.mesh = cm
			beam_mi.position = Vector3(0.0, flag_y + 2.0, flag_z)
			beam_mi.visibility_range_end = 180.0
			beam_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if _cached_godray_mat == null:
				var b_sh := load("res://shaders/light_beam_godray.gdshader") as Shader
				if b_sh != null:
					_cached_godray_mat = ShaderMaterial.new()
					_cached_godray_mat.shader = b_sh
					_cached_godray_mat.set_shader_parameter("beam_color", Color(0.94, 0.96, 1.0))
					_cached_godray_mat.set_shader_parameter("beam_opacity", 0.075)
			if _cached_godray_mat != null:
				beam_mi.material_override = _cached_godray_mat
			obs_root.add_child(beam_mi)

	return true

static func _make_timber_mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.84
	m.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	return m

static func _make_rock_mat(catalog_entry: Dictionary) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.62, 0.60, 0.58)
	var maps: Dictionary = catalog_entry.get("textures", {}) as Dictionary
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
			m.normal_scale = 0.85
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.18, 0.18, 0.18)
	m.roughness = 0.88
	return m

static func _make_dirt_mat(catalog_entry: Dictionary, tint: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint.darkened(0.08)
	var maps: Dictionary = catalog_entry.get("textures", {}) as Dictionary
	var alb_p: String = String(maps.get("track_albedo", ""))
	var nrm_p: String = String(maps.get("track_normal", ""))
	if not alb_p.is_empty() and ResourceLoader.exists(alb_p):
		var at := load(alb_p) as Texture2D
		if at != null:
			m.albedo_texture = at
	if not nrm_p.is_empty() and ResourceLoader.exists(nrm_p):
		var nt := load(nrm_p) as Texture2D
		if nt != null:
			m.normal_enabled = true
			m.normal_texture = nt
			m.normal_scale = 0.65
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.32, 0.32, 0.32)
	m.roughness = 0.90
	return m

static func _make_paint_mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.52
	return m

static func _make_metal_mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.38
	m.metallic = 0.78
	return m
