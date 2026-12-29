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
	var used_wps: Array[int] = []
	var candidate_wps: Array[int] = []

	# 1. Collect all track_data "ramp" placements mapped onto nearest downhill waypoint
	var placements: Array = track_data.get("placements", []) as Array
	for rec_v in placements:
		var rec: Dictionary = rec_v as Dictionary
		if String(rec.get("category", "")) != "ramp":
			continue
		var r_pos: Vector3 = TGU.blender_to_godot(rec.get("pos", [0.0, 0.0, 0.0]) as Array)
		var wi: int = TGU.find_nearest_waypoint_idx(wp_positions, r_pos)
		if wi < 12 or wi > wps.size() - 22:
			continue
		if abs(wi - bridge_idx) < 12:
			continue
		candidate_wps.append(wi)
		used_wps.append(wi)

	# 2. Add scenic mega ramps, cliff drops & tabletops across BOTH base track & 22 km extension!
	var loop_ranges: Array = track_data.get("loop_wp_ranges", []) as Array
	var cliff_wps: Array = track_data.get("cliff_wp_indices", []) as Array
	var is_in_loop := func(wi_chk: int) -> bool:
		for lr in loop_ranges:
			var v2: Vector2i = lr as Vector2i
			if wi_chk >= v2.x - 10 and wi_chk <= v2.y + 10:
				return true
		return false

	var is_straight_enough := func(wi_s: int) -> bool:
		var i_a: int = maxi(2, wi_s - 3)
		var i_b: int = mini(wps.size() - 3, wi_s + 3)
		var fa: Vector3 = (TGU.get_waypoint_pose(track_data, i_a)["fwd"] as Vector3)
		var fb: Vector3 = (TGU.get_waypoint_pose(track_data, i_b)["fwd"] as Vector3)
		fa.y = 0.0; fb.y = 0.0
		if fa.length_squared() < 0.01 or fb.length_squared() < 0.01:
			return false
		return fa.normalized().angle_to(fb.normalized()) < 0.16

	# Ensure every extended cliff chute gets a dramatic rock-faced CLIFF_DROP_LAUNCH feature!
	var forced_cliff_wps: Dictionary = {}
	for cwi_v in cliff_wps:
		var cwi: int = int(cwi_v)
		if cwi >= 16 and cwi <= wps.size() - 26 and not is_in_loop.call(cwi):
			candidate_wps.append(cwi)
			used_wps.append(cwi)
			forced_cliff_wps[cwi] = true

	var bonus_target: int = 18 if wps.size() >= 1500 else (4 if wps.size() >= 680 else 3)
	var bonus_added: int = 0
	var search_targets: Array[int] = []
	for bi_s in range(bonus_target):
		var frac_s: float = lerpf(0.06, 0.94, float(bi_s) / maxf(1.0, float(bonus_target - 1)))
		search_targets.append(int(float(wps.size()) * frac_s))
	for target_wi in search_targets:
		if bonus_added >= bonus_target:
			break
		var best_wi: int = -1
		for offset in range(0, 34):
			for sgn in [1, -1]:
				var test_wi: int = clampi(target_wi + offset * sgn, 16, wps.size() - 26)
				if abs(test_wi - bridge_idx) < 18 or is_in_loop.call(test_wi) or not is_straight_enough.call(test_wi):
					continue
				var too_close: bool = false
				for uw in used_wps:
					if abs(test_wi - uw) < 28:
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
			bonus_added += 1

	candidate_wps.sort()

	# Shared materials (reused across all obstacles in this map for low draw calls!)
	var accent: Color = profile.get("accent", Color("#38BDF8")) as Color
	var track_tint: Color = profile.get("track_tint", Color(0.76, 0.62, 0.48)) as Color
	var mat_timber := _make_timber_mat(Color(0.58, 0.44, 0.30))
	var mat_timber_dark := _make_timber_mat(Color(0.30, 0.22, 0.15))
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
		"STEP_DOWN_DROP",
		"DOUBLE_SPEED_ROLLERS",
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
		var max_road_w: float = clampf(float(pose.get("width_m", 7.6)) - 0.6, 4.6, 7.2)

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
	var segs: int = 12
	match kind:
		"MEGA_KICKER":
			length_m = 16.5; width_m = 7.0; segs = 12
		"SKY_CANYON_KICKER":
			length_m = 20.5; width_m = 7.2; segs = 14
		"CLIFF_DROP_LAUNCH":
			length_m = 18.0; width_m = 7.0; segs = 12
		"BIG_TABLETOP":
			length_m = 23.0; width_m = 6.8; segs = 16
		"STEP_DOWN_DROP":
			length_m = 15.0; width_m = 6.4; segs = 12
		"DOUBLE_SPEED_ROLLERS":
			length_m = 19.5; width_m = 6.4; segs = 18
		"NORTH_SHORE_ARCH_BRIDGE":
			length_m = 17.5; width_m = 5.8; segs = 14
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
				# Flush embedded entry (-0.12 m) ramping smoothly in parabolic curve up to +3.85 m high launch lip!
				lift = lerpf(-0.12, 3.85, pow(t, 1.50))
			"SKY_CANYON_KICKER":
				# Towering 5.10 m pro-line mega ramp for high-speed canyon flight!
				lift = lerpf(-0.12, 5.10, pow(t, 1.48))
			"CLIFF_DROP_LAUNCH":
				# Dramatic granite cliff overhang rising smoothly to +4.65 m sheer cliff ledge!
				if t < 0.68:
					var u_cl: float = t / 0.68
					lift = lerpf(-0.12, 4.65, pow(u_cl, 1.25))
				else:
					lift = 4.65
			"BIG_TABLETOP":
				# Giant 23m freeride tabletop rising to +3.50 m flat deck + smooth down-landing!
				if t < 0.35:
					var u: float = t / 0.35
					lift = lerpf(-0.12, 3.50, smoothstep(0.0, 1.0, u))
				elif t <= 0.65:
					lift = 3.50
				else:
					var d: float = (t - 0.65) / 0.35
					lift = lerpf(3.50, -0.12, smoothstep(0.0, 1.0, d))
			"STEP_DOWN_DROP":
				# Flush ramp climb up to elevated horizontal timber drop platform (+3.40 m at t=1.0)!
				if t < 0.62:
					var u2: float = t / 0.62
					lift = lerpf(-0.12, 3.40, pow(u2, 1.15))
				else:
					lift = 3.40
			"DOUBLE_SPEED_ROLLERS":
				# Twin sculpted dirt/timber rollers: 1.85 m crest #1 & 2.45 m crest #2!
				if t < 0.5:
					lift = lerpf(-0.10, 1.85, sin((t / 0.5) * PI))
				else:
					lift = lerpf(-0.10, 2.45, sin(((t - 0.5) / 0.5) * PI))
				if si == 0 or si == segs:
					lift = -0.12
			"NORTH_SHORE_ARCH_BRIDGE":
				# Dramatic curved sky-arch rising to +2.80 m mid-span with exit lip!
				var arch: float = sin(t * PI) * 2.80
				var kick: float = maxf(0.0, (t - 0.72) / 0.28) * 0.75
				lift = (arch + kick) if (si > 0 and si < segs) else -0.12

		zs.append(z_local)
		ys_top.append(road_y + lift)
		ys_base.append(road_y - (SKIRT_DEPTH_M + 2.8 if kind == "CLIFF_DROP_LAUNCH" else SKIRT_DEPTH_M))

	var use_dirt_body: bool = (kind == "BIG_TABLETOP" or kind == "DOUBLE_SPEED_ROLLERS" or kind == "CLIFF_DROP_LAUNCH")
	var mat_deck: Material = (mats["rock"] if kind == "CLIFF_DROP_LAUNCH" else (mats["dirt"] if use_dirt_body else mats["timber"])) as Material
	var mat_side: Material = (mats["rock"] if kind == "CLIFF_DROP_LAUNCH" else (mats["dirt"] if use_dirt_body else mats["timber_dark"])) as Material

	# 1. Rideable curved top deck mesh + LAYER_ROAD = 1 trimesh collider!
	var dst := SurfaceTool.new()
	dst.begin(Mesh.PRIMITIVE_TRIANGLES)
	for si in range(segs):
		var z0: float = zs[si]
		var z1: float = zs[si + 1]
		var y0: float = ys_top[si]
		var y1: float = ys_top[si + 1]
		var v0: float = float(si) * 0.45
		var v1: float = float(si + 1) * 0.45
		var l0 := Vector3(-half_w, y0, z0)
		var r0 := Vector3(half_w, y0, z0)
		var l1 := Vector3(-half_w, y1, z1)
		var r1 := Vector3(half_w, y1, z1)
		# +Y facing (Godot CW winding: l0, l1, r1)
		dst.set_uv(Vector2(0.0, v0)); dst.add_vertex(l0)
		dst.set_uv(Vector2(0.0, v1)); dst.add_vertex(l1)
		dst.set_uv(Vector2(1.5, v1)); dst.add_vertex(r1)
		dst.set_uv(Vector2(0.0, v0)); dst.add_vertex(l0)
		dst.set_uv(Vector2(1.5, v1)); dst.add_vertex(r1)
		dst.set_uv(Vector2(1.5, v0)); dst.add_vertex(r0)
	dst.generate_normals()
	var deck_mesh: ArrayMesh = dst.commit()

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

	# 2. Solid deep skirts / earthen side banks extending -3.8 m into slopes (ZERO floating edges!)
	var sst := SurfaceTool.new()
	sst.begin(Mesh.PRIMITIVE_TRIANGLES)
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
	sst.generate_normals()
	var skirt_mi := MeshInstance3D.new()
	skirt_mi.name = "Skirt"
	skirt_mi.mesh = sst.commit()
	skirt_mi.material_override = mat_side
	skirt_mi.visibility_range_end = 220.0
	skirt_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	obs_root.add_child(skirt_mi)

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

	# Outer low side curb rails + HDR LED strips batched into MultiMeshInstance3Ds!
	for si in range(segs):
		var z0: float = zs[si]
		var z1: float = zs[si + 1]
		var y0: float = ys_top[si]
		var y1: float = ys_top[si + 1]
		var dz: float = z0 - z1
		var dy: float = y1 - y0
		var seg_l: float = sqrt(dz * dz + dy * dy)
		var pitch_s: float = atan2(dy, dz)
		var rb := Basis(Vector3.RIGHT, pitch_s).scaled_local(Vector3(0.24, 0.22, seg_l + 0.08))
		var lb := Basis(Vector3.RIGHT, pitch_s).scaled_local(Vector3(0.06, 0.045, seg_l + 0.04))
		for side_s in [-1.0, 1.0]:
			var rx: float = float(side_s) * (half_w + 0.08)
			var rz: float = (z0 + z1) * 0.5
			var ry: float = (y0 + y1) * 0.5
			if (si % 2 == 0):
				accent_xfs.append(Transform3D(rb, Vector3(rx, ry + 0.08, rz)))
			else:
				white_xfs.append(Transform3D(rb, Vector3(rx, ry + 0.08, rz)))
			led_xfs.append(Transform3D(lb, Vector3(rx, ry + 0.21, rz)))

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

	# Emit batched obstacle detail MultiMeshes (collapses ~75 meshes/obstacle -> 5 draw calls!)
	_emit_mm(obs_root, "ObsDarkMM", unit_box, mat_dark, dark_xfs, 180.0)
	_emit_mm(obs_root, "ObsAccentMM", unit_box, mats["accent"] as Material, accent_xfs, 180.0)
	_emit_mm(obs_root, "ObsWhiteMM", unit_box, mats["white"] as Material, white_xfs, 150.0)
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
