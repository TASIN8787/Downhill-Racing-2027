class_name TrackGuardrailBuilder
extends RefCounted

## Alternating SOFT & HARD Track-Edge Guardrail Builder for Downhill Racing 2027.
## - HARD guardrails (solid timber split-rail / galvanized W-beam steel + hairpin chevrons):
##     placed automatically on cliff/ravine drop-offs (>2.2m), outside of sharp banked
##     hairpins (|bank_deg| > 6), bridge approaches, and rocky chute edges.
## - SOFT guardrails (World-Cup orange B-net safety netting & red/white course tape):
##     placed along medium curves (|bank_deg| > 2.2), spectator pockets, and alternating
##     trailside runs (~55% coverage on non-cliff sides) so gentle straights keep open sightlines.
## - Chunk-centered MultiMeshInstance3Ds (8 spatial segments along track progress) with
##   visibility_range_end = 185 + chunk_r and shadow casting OFF for locked 60 FPS on Iris Xe.
## - Separate HardGuardrailCol / SoftGuardrailCol StaticBody3D nodes on LAYER_OBSTACLES (4)
##   tagged with metadata "guardrail_type" = "hard" | "soft" for physics response tuning.

const TGU := preload("res://systems/world/TrackGeoUtil.gd")

const LAYER_GROUND: int = 3 # LAYER_ROAD (1) | LAYER_TERRAIN (2)
const LAYER_OBSTACLES: int = 4
const NUM_CHUNKS: int = 24
const VIS_END_BASE: float = 135.0

const WOOD_ALB_PATH: String = "res://assets/textures/pbr_2026/dark_wooden_planks/dark_wooden_planks_1K_Color.png"
const WOOD_NRM_PATH: String = "res://assets/textures/pbr_2026/dark_wooden_planks/dark_wooden_planks_1K_NormalGL.png"
const WOOD_RGH_PATH: String = "res://assets/textures/pbr_2026/dark_wooden_planks/dark_wooden_planks_1K_Roughness.png"

static var _cached_mats_ready: bool = false
static var _mat_timber: StandardMaterial3D
static var _mat_steel: StandardMaterial3D
static var _mat_post_dark: StandardMaterial3D
static var _mat_chevron: StandardMaterial3D
static var _mat_bnet: StandardMaterial3D
static var _mat_tape: StandardMaterial3D
static var _mat_stake: StandardMaterial3D

static var _mesh_post: CylinderMesh
static var _mesh_rail_wood: ArrayMesh
static var _mesh_rail_steel: ArrayMesh
static var _mesh_chevron: BoxMesh
static var _mesh_bnet_panel: BoxMesh
static var _mesh_tape_strip: BoxMesh
static var _mesh_stake: CylinderMesh

static func _make_beveled_rail_mesh(half_w: float, half_h: float, is_w_beam: bool) -> ArrayMesh:
	# Smooth 10-point beveled/rounded rail profile extruded along Z in [-0.5..+0.5]
	var prof: Array[Vector2] = []
	if is_w_beam:
		# Classic contoured galvanized W-beam cross-section facing inward (-X/+X)
		prof = [
			Vector2(-half_w * 0.4, -half_h),
			Vector2(half_w * 0.65, -half_h * 0.85),
			Vector2(half_w, -half_h * 0.45),
			Vector2(half_w * 0.25, 0.0),
			Vector2(half_w, half_h * 0.45),
			Vector2(half_w * 0.65, half_h * 0.85),
			Vector2(-half_w * 0.4, half_h),
			Vector2(-half_w, half_h * 0.65),
			Vector2(-half_w * 0.65, 0.0),
			Vector2(-half_w, -half_h * 0.65),
		]
	else:
		# Smooth rounded 10-segment timber split-rail cross-section
		for i in range(10):
			var ang: float = (float(i) / 10.0) * TAU
			prof.append(Vector2(cos(ang) * half_w, sin(ang) * half_h))
	var n: int = prof.size()
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for z_i in range(2):
		var z_val: float = -0.5 if z_i == 0 else 0.5
		for i in range(n):
			var p: Vector2 = prof[i]
			verts.append(Vector3(p.x, p.y, z_val))
			var nrm := Vector3(p.x / maxf(0.01, half_w), p.y / maxf(0.01, half_h), 0.0).normalized()
			norms.append(nrm)
			uvs.append(Vector2(float(z_i), float(i) / float(n)))
	for i in range(n):
		var ni: int = (i + 1) % n
		var a: int = i
		var b: int = ni
		var c: int = n + ni
		var d: int = n + i
		indices.append(a); indices.append(d); indices.append(c)
		indices.append(a); indices.append(c); indices.append(b)
	var arrs: Array = []
	arrs.resize(Mesh.ARRAY_MAX)
	arrs[Mesh.ARRAY_VERTEX] = verts
	arrs[Mesh.ARRAY_NORMAL] = norms
	arrs[Mesh.ARRAY_TEX_UV] = uvs
	arrs[Mesh.ARRAY_INDEX] = indices
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrs)
	return am

static func _make_chevron_tex() -> ImageTexture:
	var w := 128
	var h := 32
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var red := Color(0.88, 0.14, 0.14, 1.0)
	var wht := Color(0.96, 0.96, 0.98, 1.0)
	for y in range(h):
		for x in range(w):
			var band: int = ((x + abs(y - h / 2)) / 22) % 2
			img.set_pixel(x, y, red if band == 0 else wht)
	return ImageTexture.create_from_image(img)

static func _make_bnet_tex() -> ImageTexture:
	var s := 64
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var orange := Color(0.98, 0.34, 0.05, 0.94)
	var clear := Color(0.98, 0.34, 0.05, 0.18)
	for y in range(s):
		for x in range(s):
			var border: bool = (y < 6 or y > s - 7)
			var mesh_l: bool = (((x + y) % 10) < 2) or (((x - y + s * 2) % 10) < 2)
			img.set_pixel(x, y, orange if (border or mesh_l) else clear)
	return ImageTexture.create_from_image(img)

static func _make_tape_tex() -> ImageTexture:
	var w := 128
	var h := 16
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var red := Color(0.90, 0.12, 0.14, 1.0)
	var wht := Color(0.97, 0.97, 0.98, 1.0)
	for y in range(h):
		for x in range(w):
			var stripe: int = ((x + y) / 18) % 2
			img.set_pixel(x, y, red if stripe == 0 else wht)
	return ImageTexture.create_from_image(img)

static func _ensure_assets() -> void:
	if _cached_mats_ready:
		return
	_cached_mats_ready = true

	_mat_timber = StandardMaterial3D.new()
	_mat_timber.albedo_color = Color(0.68, 0.56, 0.44)
	_mat_timber.roughness = 0.88
	if ResourceLoader.exists(WOOD_ALB_PATH):
		_mat_timber.albedo_texture = load(WOOD_ALB_PATH) as Texture2D
	if ResourceLoader.exists(WOOD_NRM_PATH):
		_mat_timber.normal_enabled = true
		_mat_timber.normal_texture = load(WOOD_NRM_PATH) as Texture2D
		_mat_timber.normal_scale = 0.85
	if ResourceLoader.exists(WOOD_RGH_PATH):
		_mat_timber.roughness_texture = load(WOOD_RGH_PATH) as Texture2D

	_mat_steel = StandardMaterial3D.new()
	_mat_steel.albedo_color = Color(0.64, 0.68, 0.72)
	_mat_steel.metallic = 0.78
	_mat_steel.roughness = 0.42

	_mat_post_dark = StandardMaterial3D.new()
	_mat_post_dark.albedo_color = Color(0.24, 0.20, 0.16)
	_mat_post_dark.roughness = 0.92

	_mat_chevron = StandardMaterial3D.new()
	_mat_chevron.albedo_texture = _make_chevron_tex()
	_mat_chevron.roughness = 0.48
	_mat_chevron.cull_mode = BaseMaterial3D.CULL_DISABLED

	_mat_bnet = StandardMaterial3D.new()
	_mat_bnet.albedo_texture = _make_bnet_tex()
	_mat_bnet.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	_mat_bnet.alpha_scissor_threshold = 0.35
	_mat_bnet.roughness = 0.68
	_mat_bnet.cull_mode = BaseMaterial3D.CULL_DISABLED

	_mat_tape = StandardMaterial3D.new()
	_mat_tape.albedo_texture = _make_tape_tex()
	_mat_tape.roughness = 0.55
	_mat_tape.cull_mode = BaseMaterial3D.CULL_DISABLED

	_mat_stake = StandardMaterial3D.new()
	_mat_stake.albedo_color = Color(0.86, 0.88, 0.90)
	_mat_stake.roughness = 0.62

	_mesh_post = CylinderMesh.new()
	_mesh_post.top_radius = 0.088
	_mesh_post.bottom_radius = 0.098
	_mesh_post.height = 1.85
	_mesh_post.radial_segments = 10
	_mesh_post.rings = 1

	_mesh_rail_wood = _make_beveled_rail_mesh(0.055, 0.12, false)
	_mesh_rail_steel = _make_beveled_rail_mesh(0.068, 0.17, true)

	_mesh_chevron = BoxMesh.new()
	_mesh_chevron.size = Vector3(0.06, 0.36, 1.55)

	_mesh_bnet_panel = BoxMesh.new()
	_mesh_bnet_panel.size = Vector3(0.05, 0.95, 1.0)

	_mesh_tape_strip = BoxMesh.new()
	_mesh_tape_strip.size = Vector3(0.03, 0.11, 1.0)

	_mesh_stake = CylinderMesh.new()
	_mesh_stake.top_radius = 0.032
	_mesh_stake.bottom_radius = 0.038
	_mesh_stake.height = 1.40
	_mesh_stake.radial_segments = 6

static func _emit_chunk_mm(holder: Node3D, nm: String, mesh: Mesh, mat: Material, xforms: Array) -> void:
	if xforms.is_empty():
		return
	var avg := Vector3.ZERO
	for xf_v in xforms:
		avg += (xf_v as Transform3D).origin
	avg /= float(xforms.size())
	var chunk_r: float = 0.0
	for xf_v in xforms:
		chunk_r = maxf(chunk_r, (xf_v as Transform3D).origin.distance_to(avg))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		var xf: Transform3D = xforms[i] as Transform3D
		mm.set_instance_transform(i, Transform3D(xf.basis, xf.origin - avg))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = nm
	mmi.position = avg
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.visibility_range_end = VIS_END_BASE + chunk_r
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(mmi)

static func _span_basis(p0: Vector3, p1: Vector3) -> Basis:
	var dir: Vector3 = p1 - p0
	if dir.length_squared() < 0.0001:
		return Basis.IDENTITY
	var z_ax: Vector3 = dir.normalized()
	var x_ax: Vector3 = Vector3.UP.cross(z_ax)
	if x_ax.length_squared() < 0.0001:
		x_ax = Vector3.RIGHT
	x_ax = x_ax.normalized()
	var y_ax: Vector3 = z_ax.cross(x_ax).normalized()
	return Basis(x_ax, y_ax, z_ax)

static func build_map_guardrails(
	parent: Node3D,
	world_3d: World3D,
	track_data: Dictionary,
	map_id: String,
	_profile: Dictionary,
	extra_obstacle_positions: Array = []
) -> Dictionary:
	if parent == null or world_3d == null:
		return {"soft_segments": 0, "hard_segments": 0, "total_segments": 0}

	var prev := parent.get_node_or_null("TrackGuardrails")
	if prev != null:
		parent.remove_child(prev)
		prev.queue_free()

	var wps: Array = track_data.get("waypoints", []) as Array
	if wps.size() < 40:
		return {"soft_segments": 0, "hard_segments": 0, "total_segments": 0}

	_ensure_assets()

	var space: PhysicsDirectSpaceState3D = world_3d.direct_space_state
	var q := PhysicsRayQueryParameters3D.new()
	q.collision_mask = LAYER_GROUND
	q.collide_with_areas = false
	q.collide_with_bodies = true

	var bridge_idx: int = int(track_data.get("bridge_idx", -999))
	var use_steel: bool = map_id in ["MAP-ARG-01", "MAP-IND-04", "MAP-ITA-05", "MAP-ENG-06"]

	# Collect ALL obstacle positions (legacy + mega ramps/cliffs/tabletops!) so guardrails NEVER clip any ramp!
	var ramp_positions: Array[Vector3] = []
	for rec_v in (track_data.get("placements", []) as Array):
		var rec: Dictionary = rec_v as Dictionary
		if String(rec.get("category", "")) == "ramp":
			ramp_positions.append(TGU.blender_to_godot(rec.get("pos", [0.0, 0.0, 0.0]) as Array))
	for ep_v in extra_obstacle_positions:
		if ep_v is Vector3:
			ramp_positions.append(ep_v as Vector3)
	var infra_excl: Array = track_data.get("_infra_excl_xzr", []) as Array

	var root := Node3D.new()
	root.name = "TrackGuardrails"
	parent.add_child(root)

	# 8 spatial progress chunk buckets for MultiMesh & StaticBody3D colliders
	var chunks_post: Array = []
	var chunks_wood: Array = []
	var chunks_steel: Array = []
	var chunks_chev: Array = []
	var chunks_bnet: Array = []
	var chunks_tape: Array = []
	var chunks_stake: Array = []
	var hard_bodies: Array[StaticBody3D] = []
	var soft_bodies: Array[StaticBody3D] = []

	for seg in range(NUM_CHUNKS):
		chunks_post.append([])
		chunks_wood.append([])
		chunks_steel.append([])
		chunks_chev.append([])
		chunks_bnet.append([])
		chunks_tape.append([])
		chunks_stake.append([])

		var hsb := StaticBody3D.new()
		hsb.name = "HardGuardrailCol_%d" % seg
		hsb.collision_layer = LAYER_OBSTACLES
		hsb.collision_mask = 0
		hsb.set_meta("guardrail_type", "hard")
		hsb.set_meta("obstacle_kind", "guardrail")
		root.add_child(hsb)
		hard_bodies.append(hsb)

		var ssb := StaticBody3D.new()
		ssb.name = "SoftGuardrailCol_%d" % seg
		ssb.collision_layer = LAYER_OBSTACLES
		ssb.collision_mask = 0
		ssb.set_meta("guardrail_type", "soft")
		ssb.set_meta("obstacle_kind", "guardrail")
		root.add_child(ssb)
		soft_bodies.append(ssb)

	var soft_segments: int = 0
	var hard_segments: int = 0
	var wp_count: int = wps.size()
	var wi_start: int = 14
	var wi_end: int = wp_count - 22

	# Precompute raycasted waypoint poses once (skip every other waypoint if spacing is < 4m, else step 1)
	var step_wp: int = 1
	var p_a: Vector3 = TGU.get_waypoint_pose(track_data, 20)["pos"] as Vector3
	var p_b: Vector3 = TGU.get_waypoint_pose(track_data, 21)["pos"] as Vector3
	var avg_seg_m: float = maxf(0.5, p_a.distance_to(p_b))
	if avg_seg_m < 4.2:
		step_wp = 2

	var loop_ranges: Array = track_data.get("loop_wp_ranges", []) as Array
	var loop_centers: Array = track_data.get("loop_centers_xz", []) as Array
	var reserved_wps: Array = track_data.get("_reserved_feature_wps", []) as Array
	var guardrail_xz: Array = []
	# Build lightweight 2D road grid so guardrails on tight U-turns NEVER intrude onto adjacent road legs!
	var wp_grid: Dictionary = {}
	for gi in range(wp_count):
		var gp: Vector3 = TGU.get_waypoint_pose(track_data, gi)["pos"] as Vector3
		var ghw: float = float((wps[gi] as Dictionary).get("width_m", 10.0)) * 0.5
		var gcx: int = int(floor(gp.x / 24.0))
		var gcz: int = int(floor(gp.z / 24.0))
		var gck: int = (gcx + 4096) * 8192 + (gcz + 4096)
		if not wp_grid.has(gck):
			wp_grid[gck] = []
		(wp_grid[gck] as Array).append(Vector4(gp.x, gp.z, ghw, float(gi)))

	for wi in range(wi_start, wi_end - step_wp, step_wp):
		var wi1: int = wi + step_wp
		if abs(wi - bridge_idx) <= 5 or abs(wi1 - bridge_idx) <= 5:
			continue
		# Skip ALL reserved world features (bridges, galleries, rivers, ramps, checkpoint pylons) for BOTH endpoints!
		var in_feat: bool = false
		for rv_v in reserved_wps:
			if rv_v is Dictionary:
				var rd: Dictionary = rv_v as Dictionary
				var rk: String = String(rd.get("kind", ""))
				if rk in ["bridge", "gallery", "river", "ramp", "cp"]:
					var pad_f: int = 3 if rk == "cp" else 4
					var ra: int = int(rd.get("wi_a", -999)) - pad_f
					var rb: int = int(rd.get("wi_b", -999)) + pad_f
					if (wi >= ra and wi <= rb) or (wi1 >= ra and wi1 <= rb):
						in_feat = true
						break
		if in_feat:
			continue
		var in_lp: bool = false
		for lr_v in loop_ranges:
			var lr: Vector2i = lr_v as Vector2i
			if (wi >= lr.x - 4 and wi <= lr.y + 4) or (wi1 >= lr.x - 4 and wi1 <= lr.y + 4):
				in_lp = true
				break
		if in_lp:
			continue
		var pose0: Dictionary = TGU.get_waypoint_pose(track_data, wi)
		var pose1: Dictionary = TGU.get_waypoint_pose(track_data, wi1)
		var wp0: Vector3 = pose0["pos"] as Vector3
		var wp1: Vector3 = pose1["pos"] as Vector3
		var wp_mid: Vector3 = (wp0 + wp1) * 0.5

		var near_lp_c: bool = false
		for lc_v in loop_centers:
			if lc_v is Vector3:
				var lc: Vector3 = lc_v as Vector3
				if Vector2(wp0.x - lc.x, wp0.z - lc.y).length_squared() < 2704.0 or Vector2(wp1.x - lc.x, wp1.z - lc.y).length_squared() < 2704.0:
					near_lp_c = true
					break
		if near_lp_c:
			continue

		var near_ramp: bool = false
		for rp in ramp_positions:
			if Vector2(wp0.x - rp.x, wp0.z - rp.z).length_squared() < 576.0 or Vector2(wp1.x - rp.x, wp1.z - rp.z).length_squared() < 576.0: # 24m full clearance around mega ramps & cliff drops!
				near_ramp = true
				break
		if near_ramp:
			continue
		var near_infra: bool = false
		for ex_v in infra_excl:
			if ex_v is Vector3:
				var ex: Vector3 = ex_v as Vector3
				var ir: float = maxf(22.0, ex.z + 3.0)
				var ir2: float = ir * ir
				if Vector2(wp0.x - ex.x, wp0.z - ex.y).length_squared() < ir2 or Vector2(wp1.x - ex.x, wp1.z - ex.y).length_squared() < ir2 or Vector2(wp_mid.x - ex.x, wp_mid.z - ex.y).length_squared() < ir2:
					near_infra = true
					break
		if near_infra:
			continue

		var seg: int = clampi(wi * NUM_CHUNKS / wp_count, 0, NUM_CHUNKS - 1)
		var bank_deg: float = float(pose0.get("bank_deg", 0.0))
		var surf: String = String(pose0.get("surface", "dirt"))
		var fwd0: Vector3 = pose0["fwd"] as Vector3
		var fwd1: Vector3 = pose1["fwd"] as Vector3
		fwd0.y = 0.0; fwd1.y = 0.0
		var turn_signed: float = 0.0
		if fwd0.length_squared() > 0.001 and fwd1.length_squared() > 0.001:
			fwd0 = fwd0.normalized(); fwd1 = fwd1.normalized()
			turn_signed = atan2(fwd0.cross(fwd1).y, clampf(fwd0.dot(fwd1), -1.0, 1.0))
		var rgt0: Vector3 = (pose0["right"] as Vector3)
		var rgt1: Vector3 = (pose1["right"] as Vector3)
		rgt0.y = 0.0; rgt1.y = 0.0
		rgt0 = rgt0.normalized() if rgt0.length_squared() > 0.001 else Vector3.RIGHT
		rgt1 = rgt1.normalized() if rgt1.length_squared() > 0.001 else Vector3.RIGHT
		var hw0: float = float(pose0.get("width_m", 6.8)) * 0.5 + 1.18
		var hw1: float = float(pose1.get("width_m", 6.8)) * 0.5 + 1.18

		for side_i in range(2):
			var side_s: float = -1.0 if side_i == 0 else 1.0
			var e0: Vector3 = wp0 + rgt0 * (side_s * hw0)
			var e1: Vector3 = wp1 + rgt1 * (side_s * hw1)

			# Ensure BOTH guardrail endpoints & midpoint do NOT intrude on any adjacent roadway (e.g. tight hairpin)
			var hits_other_road: bool = false
			var e_mid_chk: Vector3 = (e0 + e1) * 0.5
			for ep_chk in [e0, e_mid_chk, e1]:
				var pt_c: Vector3 = ep_chk as Vector3
				var ecx: int = int(floor(pt_c.x / 24.0))
				var ecz: int = int(floor(pt_c.z / 24.0))
				for gdx in range(-1, 2):
					for gdz in range(-1, 2):
						var gck2: int = (ecx + gdx + 4096) * 8192 + (ecz + gdz + 4096)
						if not wp_grid.has(gck2):
							continue
						for gv_v in (wp_grid[gck2] as Array):
							var gv: Vector4 = gv_v as Vector4
							if abs(int(gv.w) - wi) <= 3 or abs(int(gv.w) - wi1) <= 3:
								continue
							var ddx_g: float = pt_c.x - gv.x
							var ddz_g: float = pt_c.z - gv.y
							var r_g: float = gv.z + 1.1
							if ddx_g * ddx_g + ddz_g * ddz_g < r_g * r_g:
								hits_other_road = true
								break
						if hits_other_road:
							break
					if hits_other_road:
						break
				if hits_other_road:
					break
			if hits_other_road:
				continue

			# Raycast edge ground Y tightly around road height (zero cliff-bank burial & zero floating rails!)
			q.from = Vector3(e0.x, wp0.y + 2.8, e0.z)
			q.to = Vector3(e0.x, wp0.y - 3.6, e0.z)
			var h0: Dictionary = space.intersect_ray(q)
			q.from = Vector3(e1.x, wp1.y + 2.8, e1.z)
			q.to = Vector3(e1.x, wp1.y - 3.6, e1.z)
			var h1: Dictionary = space.intersect_ray(q)
			if h0.is_empty() or h1.is_empty():
				continue
			var raw_y0: float = (h0["position"] as Vector3).y
			var raw_y1: float = (h1["position"] as Vector3).y
			if raw_y0 > wp0.y + 0.65 or raw_y1 > wp1.y + 0.65 or raw_y0 < wp0.y - 0.95 or raw_y1 < wp1.y - 0.95:
				continue
			e0.y = raw_y0
			e1.y = raw_y1
			if absf(e1.y - e0.y) > 1.85:
				continue

			var span_len: float = e0.distance_to(e1)
			if span_len < 2.5 or span_len > 22.0:
				continue

			var mid_e: Vector3 = (e0 + e1) * 0.5
			# Midpoint terrain check: prevent rails/B-nets burying into convex dirt crests OR floating across gullies!
			q.from = Vector3(mid_e.x, mid_e.y + 3.2, mid_e.z)
			q.to = Vector3(mid_e.x, mid_e.y - 3.6, mid_e.z)
			var hm_g: Dictionary = space.intersect_ray(q)
			if hm_g.is_empty():
				continue
			var mid_gy: float = (hm_g["position"] as Vector3).y
			if (mid_gy - mid_e.y) > 0.24 or (mid_e.y - mid_gy) > 0.45:
				continue
			guardrail_xz.append(Vector2(mid_e.x, mid_e.z))
			var out_pt: Vector3 = mid_e + rgt0 * (side_s * 5.5)
			q.from = Vector3(out_pt.x, mid_e.y + 14.0, out_pt.z)
			q.to = Vector3(out_pt.x, mid_e.y - 26.0, out_pt.z)
			var ho: Dictionary = space.intersect_ray(q)
			var dropoff_m: float = (mid_e.y - (ho["position"] as Vector3).y) if not ho.is_empty() else 5.0

			var is_outer_hairpin: bool = (absf(bank_deg) > 6.0 and ((bank_deg > 0.0 and side_s > 0.0) or (bank_deg < 0.0 and side_s < 0.0))) or (absf(turn_signed) > 0.095 and ((turn_signed > 0.0 and side_s > 0.0) or (turn_signed < 0.0 and side_s < 0.0)))
			var is_bridge_app: bool = abs(wi - bridge_idx) <= 18
			var is_hard: bool = (dropoff_m > 2.2) or is_outer_hairpin or is_bridge_app or (surf == "rock" and ((wi / 4) % 2 == 0))

			var is_soft: bool = false
			if not is_hard:
				var med_curve: bool = absf(bank_deg) > 2.2
				var alt_run: bool = ((wi + side_i * 7) % 14) < 8
				is_soft = med_curve or alt_run

			if not is_hard and not is_soft:
				continue

			var sp_basis: Basis = _span_basis(e0, e1)

			if is_hard:
				hard_segments += 1
				# Posts at start (embedded -0.55m into terrain)
				var post_pos: Vector3 = e0 + Vector3(0.0, 0.36, 0.0)
				(chunks_post[seg] as Array).append(Transform3D(Basis(Vector3.UP, atan2(sp_basis.z.x, sp_basis.z.z)), post_pos))

				if use_steel and (dropoff_m > 2.2 or surf == "rock"):
					var sb_s: Basis = sp_basis.scaled_local(Vector3(1.0, 1.0, maxf(0.5, span_len - 0.04)))
					(chunks_steel[seg] as Array).append(Transform3D(sb_s, mid_e + Vector3(0.0, 0.68, 0.0)))
				else:
					var sb_w1: Basis = sp_basis.scaled_local(Vector3(1.0, 1.0, maxf(0.5, span_len - 0.04)))
					(chunks_wood[seg] as Array).append(Transform3D(sb_w1, mid_e + Vector3(0.0, 0.88, 0.0)))
					(chunks_wood[seg] as Array).append(Transform3D(sb_w1, mid_e + Vector3(0.0, 0.44, 0.0)))

				if is_outer_hairpin and (wi % 3 == 0):
					var ch_off: Vector3 = -rgt0 * (side_s * 0.18)
					(chunks_chev[seg] as Array).append(Transform3D(sp_basis, mid_e + ch_off + Vector3(0.0, 0.96, 0.0)))

				# Solid collider (exact rail-face thickness for accurate contact!)
				var cs_h := CollisionShape3D.new()
				var bx_h := BoxShape3D.new()
				bx_h.size = Vector3(0.26, 1.20, maxf(0.5, span_len - 0.02))
				cs_h.shape = bx_h
				cs_h.transform = Transform3D(sp_basis, mid_e + Vector3(0.0, 0.58, 0.0))
				hard_bodies[seg].add_child(cs_h)
			else:
				soft_segments += 1
				var use_bnet: bool = ((wi / 8) % 2 == 0)
				(chunks_stake[seg] as Array).append(Transform3D(Basis.IDENTITY, e0 + Vector3(0.0, 0.42, 0.0)))
				var sb_sf: Basis = sp_basis.scaled_local(Vector3(1.0, 1.0, maxf(0.5, span_len - 0.04)))
				if use_bnet:
					(chunks_bnet[seg] as Array).append(Transform3D(sb_sf, mid_e + Vector3(0.0, 0.54, 0.0)))
				else:
					(chunks_tape[seg] as Array).append(Transform3D(sb_sf, mid_e + Vector3(0.0, 0.86, 0.0)))
					(chunks_tape[seg] as Array).append(Transform3D(sb_sf, mid_e + Vector3(0.0, 0.48, 0.0)))

				# Soft forgiving collider
				var cs_s := CollisionShape3D.new()
				var bx_s := BoxShape3D.new()
				bx_s.size = Vector3(0.20, 1.10, maxf(0.5, span_len - 0.02))
				cs_s.shape = bx_s
				cs_s.transform = Transform3D(sp_basis, mid_e + Vector3(0.0, 0.52, 0.0))
				soft_bodies[seg].add_child(cs_s)

	# Reflective cat's-eye studs on hard guardrail posts (metallic + low roughness + subtle glow!)
	var refl_mesh := BoxMesh.new()
	refl_mesh.size = Vector3(0.14, 0.10, 0.08)
	var refl_mat := StandardMaterial3D.new()
	refl_mat.albedo_color = Color(0.96, 0.98, 1.0)
	refl_mat.metallic = 0.88
	refl_mat.roughness = 0.12
	refl_mat.clearcoat_enabled = true
	refl_mat.clearcoat = 1.0
	refl_mat.clearcoat_roughness = 0.06
	refl_mat.emission_enabled = true
	refl_mat.emission = Color(1.0, 0.34, 0.18)
	refl_mat.emission_energy_multiplier = 0.95

	for seg in range(NUM_CHUNKS):
		_emit_chunk_mm(root, "GR_Posts_%d" % seg, _mesh_post, _mat_post_dark, chunks_post[seg] as Array)
		var stud_xfs: Array = []
		for px_v in (chunks_post[seg] as Array):
			var pxf: Transform3D = px_v as Transform3D
			stud_xfs.append(Transform3D(pxf.basis, pxf.origin + Vector3(0.0, 0.46, 0.0)))
		if not stud_xfs.is_empty():
			_emit_chunk_mm(root, "GR_Reflectors_%d" % seg, refl_mesh, refl_mat, stud_xfs)
		_emit_chunk_mm(root, "GR_Wood_%d" % seg, _mesh_rail_wood, _mat_timber, chunks_wood[seg] as Array)
		_emit_chunk_mm(root, "GR_Steel_%d" % seg, _mesh_rail_steel, _mat_steel, chunks_steel[seg] as Array)
		_emit_chunk_mm(root, "GR_Chevrons_%d" % seg, _mesh_chevron, _mat_chevron, chunks_chev[seg] as Array)
		_emit_chunk_mm(root, "GR_BNet_%d" % seg, _mesh_bnet_panel, _mat_bnet, chunks_bnet[seg] as Array)
		_emit_chunk_mm(root, "GR_Tape_%d" % seg, _mesh_tape_strip, _mat_tape, chunks_tape[seg] as Array)
		_emit_chunk_mm(root, "GR_Stakes_%d" % seg, _mesh_stake, _mat_stake, chunks_stake[seg] as Array)

	track_data["_guardrail_xz"] = guardrail_xz
	return {
		"soft_segments": soft_segments,
		"hard_segments": hard_segments,
		"total_segments": soft_segments + hard_segments,
	}
