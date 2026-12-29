class_name WorldContinuityBuilder
extends RefCounted

## World Continuity, Regional Art Identity, Start Launch Ramp & Finish Arena Builder
## for Downhill Racing 2027.
## - Defines distinct geographic color/sky/terrain art profiles for all 6 global downhill tracks.
## - Seals the abrupt square terrain drop-off into HorizonMountains with a seamless 64x8 continuous
##   multi-ring outer foothill/ridge skirt and a 7400 m outer valley water floor (zero sky gaps,
##   zero shadows, Iris Xe-friendly).
## - Builds a clean Start Chute Dirt Apron + solid Weathered-Timber Launch Ramp connecting
##   the elevated StartGate_12Rider deck smoothly down to the trail (zero jagged terrain poke-through).
## - Constructs a festive World Cup Finish Arena & Run-Off Stadium anchored cleanly at FinishArch_Arena
##   with 56 m wide solid LAYER_ROAD deck collision, batched MultiMesh U-shaped LAYER_OBSTACLES
##   catch-barriers, zero-Z-fight deceleration stripes, upgraded 1/2/3 metallic podium with truss backdrop
##   and numerals, corner floodlight masts, stepped bleachers, paddock tents, and backdrop treeline.
## - Builds 4 tall invisible world perimeter boundary walls keeping riders safely in bounds.

const TGU := preload("res://systems/world/TrackGeoUtil.gd")

const LAYER_ROAD: int = 1
const LAYER_OBSTACLES: int = 4
static var _godray_shader: Shader = null
static var _backdrop_mesh_cache: Dictionary = {}

static func _apply_vis_range_recursive(node: Node, range_end: float) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).visibility_range_end = range_end
	for ch in node.get_children():
		_apply_vis_range_recursive(ch, range_end)

const MAP_ART_PROFILES: Dictionary = {
	"MAP-ARG-01": {
		"default_weather": "clear",
		"sky_zenith": Color(0.08, 0.30, 0.80),
		"sky_horizon": Color(0.62, 0.80, 0.96),
		"sun_tint": Color(1.0, 0.94, 0.84),
		"track_tint": Color(0.56, 0.43, 0.30),
		"skirt_low": Color(0.16, 0.32, 0.20),
		"skirt_mid": Color(0.40, 0.43, 0.47),
		"skirt_high": Color(0.84, 0.88, 0.94),
		"water_color": Color(0.03, 0.38, 0.48),
		"accent": Color("#38BDF8"),
		"grade_name": "Patagonian Golden Alpine",
		"wb_temp_k": 5750.0,
		"wb_tint": 0.02,
		"grade_shadow": Color(0.02, 0.05, 0.10),
		"grade_mid": Color(0.46, 0.48, 0.50),
		"grade_hi": Color(0.92, 0.90, 0.84),
		"grade_brightness": 0.96,
		"grade_contrast": 1.09,
		"grade_saturation": 1.12,
	},
	"MAP-BGD-02": {
		"default_weather": "valley_fog",
		"sky_zenith": Color(0.24, 0.48, 0.66),
		"sky_horizon": Color(0.72, 0.82, 0.78),
		"sun_tint": Color(1.0, 0.94, 0.80),
		"track_tint": Color(0.80, 0.36, 0.20),
		"skirt_low": Color(0.10, 0.26, 0.12),
		"skirt_mid": Color(0.16, 0.34, 0.14),
		"skirt_high": Color(0.28, 0.42, 0.24),
		"water_color": Color(0.11, 0.24, 0.16),
		"accent": Color("#22C55E"),
		"grade_name": "Tropical Emerald & Laterite Film",
		"wb_temp_k": 5450.0,
		"wb_tint": -0.04,
		"grade_shadow": Color(0.02, 0.06, 0.05),
		"grade_mid": Color(0.47, 0.49, 0.45),
		"grade_hi": Color(0.93, 0.90, 0.82),
		"grade_brightness": 0.96,
		"grade_contrast": 1.08,
		"grade_saturation": 1.15,
	},
	"MAP-BRA-03": {
		"default_weather": "clear",
		"sky_zenith": Color(0.12, 0.42, 0.82),
		"sky_horizon": Color(0.84, 0.80, 0.70),
		"sun_tint": Color(1.0, 0.92, 0.76),
		"track_tint": Color(0.90, 0.52, 0.32),
		"skirt_low": Color(0.12, 0.28, 0.14),
		"skirt_mid": Color(0.22, 0.34, 0.18),
		"skirt_high": Color(0.46, 0.42, 0.36),
		"water_color": Color(0.08, 0.26, 0.28),
		"accent": Color("#F59E0B"),
		"grade_name": "Vibrant Sun-Drenched Freeride",
		"wb_temp_k": 5300.0,
		"wb_tint": 0.03,
		"grade_shadow": Color(0.03, 0.04, 0.06),
		"grade_mid": Color(0.49, 0.49, 0.45),
		"grade_hi": Color(0.94, 0.91, 0.81),
		"grade_brightness": 0.98,
		"grade_contrast": 1.09,
		"grade_saturation": 1.16,
	},
	"MAP-IND-04": {
		"default_weather": "alpine_snow",
		"sky_zenith": Color(0.16, 0.30, 0.56),
		"sky_horizon": Color(0.76, 0.82, 0.90),
		"sun_tint": Color(0.92, 0.96, 1.0),
		"track_tint": Color(0.64, 0.54, 0.44),
		"skirt_low": Color(0.26, 0.34, 0.28),
		"skirt_mid": Color(0.48, 0.52, 0.56),
		"skirt_high": Color(0.88, 0.92, 0.96),
		"water_color": Color(0.16, 0.34, 0.40),
		"accent": Color("#E2E8F0"),
		"grade_name": "Cold Himalayan Summit Cinema",
		"wb_temp_k": 6800.0,
		"wb_tint": -0.02,
		"grade_shadow": Color(0.03, 0.06, 0.14),
		"grade_mid": Color(0.43, 0.48, 0.55),
		"grade_hi": Color(0.84, 0.89, 0.94),
		"grade_brightness": 0.93,
		"grade_contrast": 1.10,
		"grade_saturation": 0.98,
	},
	"MAP-ITA-05": {
		"default_weather": "overcast",
		"sky_zenith": Color(0.11, 0.36, 0.80),
		"sky_horizon": Color(0.76, 0.82, 0.90),
		"sun_tint": Color(1.0, 0.96, 0.88),
		"track_tint": Color(0.88, 0.84, 0.76),
		"skirt_low": Color(0.20, 0.34, 0.18),
		"skirt_mid": Color(0.56, 0.54, 0.50),
		"skirt_high": Color(0.82, 0.82, 0.80),
		"water_color": Color(0.05, 0.32, 0.34),
		"accent": Color("#F97316"),
		"grade_name": "Dolomite Warm Limestone & Storm",
		"wb_temp_k": 5950.0,
		"wb_tint": 0.04,
		"grade_shadow": Color(0.02, 0.04, 0.09),
		"grade_mid": Color(0.45, 0.46, 0.46),
		"grade_hi": Color(0.90, 0.88, 0.84),
		"grade_brightness": 0.95,
		"grade_contrast": 1.11,
		"grade_saturation": 1.05,
	},
	"MAP-ENG-06": {
		"default_weather": "wet_mud",
		"sky_zenith": Color(0.18, 0.24, 0.32),
		"sky_horizon": Color(0.52, 0.58, 0.64),
		"sun_tint": Color(0.88, 0.92, 0.96),
		"track_tint": Color(0.50, 0.44, 0.38),
		"skirt_low": Color(0.18, 0.24, 0.18),
		"skirt_mid": Color(0.28, 0.29, 0.24),
		"skirt_high": Color(0.38, 0.40, 0.42),
		"water_color": Color(0.05, 0.14, 0.18),
		"accent": Color("#94A3B8"),
		"grade_name": "Moody Lake District Wet Slate",
		"wb_temp_k": 6550.0,
		"wb_tint": -0.05,
		"grade_shadow": Color(0.02, 0.04, 0.06),
		"grade_mid": Color(0.43, 0.45, 0.47),
		"grade_hi": Color(0.88, 0.91, 0.93),
		"grade_brightness": 0.95,
		"grade_contrast": 1.11,
		"grade_saturation": 0.94,
	},
}


static func get_profile(map_id: String) -> Dictionary:
	if MAP_ART_PROFILES.has(map_id):
		return MAP_ART_PROFILES[map_id] as Dictionary
	return MAP_ART_PROFILES["MAP-ARG-01"] as Dictionary


static func build_continuous_world_skirt(parent: Node3D, track_data: Dictionary, profile: Dictionary) -> void:
	var half_b: float = maxf(250.0, float(track_data.get("basin_size_m", 1520.0)) * 0.5)
	var water_z: float = float(track_data.get("_effective_water_y", track_data.get("water_z_m", 14.2)))
	var map_id: String = String(track_data.get("id", "MAP-ARG-01"))
	var seed_f: float = float(absi(map_id.hash() % 997)) * 0.173

	var min_wp_y: float = water_z + 4.0
	var wps: Array = track_data.get("waypoints", []) as Array
	if not wps.is_empty():
		min_wp_y = 1e9
		for wp_v in wps:
			var wp: Dictionary = wp_v as Dictionary
			var pos_arr: Array = wp.get("pos", [0.0, 0.0, 18.0]) as Array
			var y_v: float = float(pos_arr[2]) if pos_arr.size() > 2 else 18.0
			if y_v < min_wp_y:
				min_wp_y = y_v

	var floor_y: float = minf(water_z - 0.6, min_wp_y - 14.0)
	var seam_y: float = floor_y - 3.0
	track_data["_valley_water_y"] = floor_y

	var skirt_low: Color = profile.get("skirt_low", Color(0.20, 0.30, 0.20)) as Color
	var skirt_mid: Color = profile.get("skirt_mid", Color(0.42, 0.44, 0.46)) as Color
	var skirt_high: Color = profile.get("skirt_high", Color(0.76, 0.82, 0.90)) as Color
	var water_col: Color = profile.get("water_color", Color(0.05, 0.26, 0.32)) as Color

	var holder := Node3D.new()
	holder.name = "WorldContinuity"
	parent.add_child(holder)

	# 1. Multi-ring continuous outer terrain skirt (64 angular segments x 8 radial rings)
	# Strictly monotonic outside half_b so the outer ridge skirt NEVER folds inward over the 22 km course!
	const NUM_SEG: int = 64
	const NUM_RINGS: int = 8
	var r_outer_start: float = maxf(half_b * 1.04, 1500.0)
	var radii: Array[float] = [
		maxf(half_b * 0.98, 1200.0),
		r_outer_start,
		r_outer_start + 520.0,
		r_outer_start + 1180.0,
		r_outer_start + 2050.0,
		r_outer_start + 3100.0,
		r_outer_start + 4350.0,
		r_outer_start + 5800.0,
	]
	var env_h: Array[float] = [0.0, 0.0, 0.16, 0.38, 0.62, 0.86, 1.0, 0.84]
	var max_ridge_h: float = clampf(float(track_data.get("height_max_m", 1100.0)) * 0.72, 420.0, 1180.0)
	if map_id == "MAP-BGD-02":
		max_ridge_h = clampf(max_ridge_h, 300.0, 560.0)
	elif map_id == "MAP-ENG-06":
		max_ridge_h = clampf(max_ridge_h, 340.0, 620.0)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var grid_verts: Array = []
	var grid_cols: Array = []
	for r_idx in range(NUM_RINGS):
		var rad: float = radii[r_idx]
		var env: float = env_h[r_idx]
		var ring_v: Array[Vector3] = []
		var ring_c: Array[Color] = []
		for s_idx in range(NUM_SEG + 1):
			var ang: float = (float(s_idx) / float(NUM_SEG)) * TAU
			var cx: float = cos(ang)
			var sz: float = sin(ang)
			var h1: float = 0.5 + 0.5 * sin(ang * 3.0 + seed_f + float(r_idx) * 0.32)
			var h2: float = 0.5 + 0.5 * cos(ang * 7.0 - seed_f * 1.4 + float(r_idx) * 0.55)
			var h3: float = 0.5 + 0.5 * sin(ang * 13.0 + seed_f * 2.1 - float(r_idx) * 0.41)
			var ridge_01: float = clampf(h1 * 0.50 + h2 * 0.32 + h3 * 0.18, 0.0, 1.0)
			var y_pos: float = seam_y
			if env > 0.001:
				var hill_y: float = (0.18 + ridge_01 * 0.82) * max_ridge_h * env
				y_pos = seam_y + hill_y
			elif r_idx == 1:
				y_pos = seam_y - 1.2

			ring_v.append(Vector3(cx * rad, y_pos, sz * rad))

			var elev_t: float = clampf((y_pos - seam_y) / maxf(1.0, max_ridge_h * 0.88), 0.0, 1.0)
			var vcol: Color
			if elev_t < 0.48:
				vcol = skirt_low.lerp(skirt_mid, elev_t / 0.48)
			else:
				vcol = skirt_mid.lerp(skirt_high, (elev_t - 0.48) / 0.52)
			ring_c.append(vcol)
		grid_verts.append(ring_v)
		grid_cols.append(ring_c)

	for r_idx in range(NUM_RINGS - 1):
		var r0_v: Array = grid_verts[r_idx] as Array
		var r1_v: Array = grid_verts[r_idx + 1] as Array
		var r0_c: Array = grid_cols[r_idx] as Array
		var r1_c: Array = grid_cols[r_idx + 1] as Array
		for s_idx in range(NUM_SEG):
			var v00: Vector3 = r0_v[s_idx] as Vector3
			var v01: Vector3 = r0_v[s_idx + 1] as Vector3
			var v10: Vector3 = r1_v[s_idx] as Vector3
			var v11: Vector3 = r1_v[s_idx + 1] as Vector3
			var c00: Color = r0_c[s_idx] as Color
			var c01: Color = r0_c[s_idx + 1] as Color
			var c10: Color = r1_c[s_idx] as Color
			var c11: Color = r1_c[s_idx + 1] as Color

			st.set_color(c00); st.add_vertex(v00)
			st.set_color(c10); st.add_vertex(v10)
			st.set_color(c11); st.add_vertex(v11)

			st.set_color(c00); st.add_vertex(v00)
			st.set_color(c11); st.add_vertex(v11)
			st.set_color(c01); st.add_vertex(v01)

	st.generate_normals()
	var skirt_mesh: ArrayMesh = st.commit()

	var skirt_mat := StandardMaterial3D.new()
	skirt_mat.vertex_color_use_as_albedo = true
	skirt_mat.roughness = 0.92
	skirt_mat.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	skirt_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var skirt_mi := MeshInstance3D.new()
	skirt_mi.name = "OuterTerrainSkirt"
	skirt_mi.mesh = skirt_mesh
	skirt_mi.material_override = skirt_mat
	skirt_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(skirt_mi)

	# 2. Continuous outer valley floor / water expanse disk spanning full outer skirt radius
	var dst := SurfaceTool.new()
	dst.begin(Mesh.PRIMITIVE_TRIANGLES)
	var disk_r: float = maxf(7400.0, radii[NUM_RINGS - 1])
	var center_v := Vector3(0.0, floor_y, 0.0)
	for s_idx in range(NUM_SEG):
		var a0: float = (float(s_idx) / float(NUM_SEG)) * TAU
		var a1: float = (float(s_idx + 1) / float(NUM_SEG)) * TAU
		var p0 := Vector3(cos(a0) * disk_r, floor_y, sin(a0) * disk_r)
		var p1 := Vector3(cos(a1) * disk_r, floor_y, sin(a1) * disk_r)
		dst.set_normal(Vector3.UP); dst.add_vertex(center_v)
		dst.set_normal(Vector3.UP); dst.add_vertex(p1)
		dst.set_normal(Vector3.UP); dst.add_vertex(p0)
	var disk_mesh: ArrayMesh = dst.commit()

	var disk_mat := StandardMaterial3D.new()
	disk_mat.albedo_color = water_col
	disk_mat.roughness = 0.38
	disk_mat.metallic = 0.08
	disk_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var disk_mi := MeshInstance3D.new()
	disk_mi.name = "OuterValleyFloor"
	disk_mi.mesh = disk_mesh
	disk_mi.material_override = disk_mat
	disk_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(disk_mi)


static func _make_emissive_strip_mat(col: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.25
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = energy
	return mat


static func _add_local_fog_volume(
	parent: Node3D,
	nm: String,
	pos: Vector3,
	sz: Vector3,
	density: float,
	col: Color
) -> Node3D:
	# Cross-renderer lightweight volumetric god-ray light-beam cone (runs smoothly on GL Compatibility & Forward+)
	var beam_mi := MeshInstance3D.new()
	beam_mi.name = nm + "_GodRayBeam"
	var cm := CylinderMesh.new()
	var base_r: float = minf(sz.x, sz.z)
	cm.top_radius = base_r * 0.14
	cm.bottom_radius = base_r * 0.48
	cm.height = sz.y
	cm.radial_segments = 16
	cm.rings = 1
	cm.cap_top = false
	cm.cap_bottom = false
	beam_mi.mesh = cm
	beam_mi.position = pos
	beam_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _godray_shader == null:
		_godray_shader = load("res://shaders/light_beam_godray.gdshader") as Shader
	if _godray_shader != null:
		var sm := ShaderMaterial.new()
		sm.shader = _godray_shader
		sm.set_shader_parameter("beam_color", col)
		sm.set_shader_parameter("beam_opacity", clampf(density * 4.2, 0.05, 0.12))
		beam_mi.material_override = sm
	parent.add_child(beam_mi)

	if RenderingServer.get_current_rendering_method() == "forward_plus":
		var fv := FogVolume.new()
		fv.name = nm
		fv.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
		fv.size = sz
		fv.position = pos
		var fm := FogMaterial.new()
		fm.density = density
		fm.albedo = col
		fm.edge_fade = 0.85
		fv.material = fm
		parent.add_child(fv)
	return beam_mi


static func _build_triplanar_ground_mat(catalog_entry: Dictionary, profile: Dictionary, darken: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	var maps: Dictionary = catalog_entry.get("textures", {}) as Dictionary
	var is_snow_map: bool = String(profile.get("default_weather", "")) == "alpine_snow"
	var alb_path: String = String(maps.get("snow_albedo" if is_snow_map else "track_albedo", ""))
	var nrm_path: String = String(maps.get("snow_normal" if is_snow_map else "track_normal", ""))
	var rgh_path: String = String(maps.get("snow_roughness" if is_snow_map else "track_roughness", maps.get("mud_roughness", "")))
	var track_tint: Color = profile.get("track_tint", Color(0.80, 0.68, 0.54)) as Color
	mat.albedo_color = Color(0.92, 0.95, 0.99) if is_snow_map else track_tint.darkened(darken)
	if not alb_path.is_empty() and ResourceLoader.exists(alb_path):
		var atex := load(alb_path) as Texture2D
		if atex != null:
			mat.albedo_texture = atex
	if not nrm_path.is_empty() and ResourceLoader.exists(nrm_path):
		var ntex := load(nrm_path) as Texture2D
		if ntex != null:
			mat.normal_enabled = true
			mat.normal_texture = ntex
			mat.normal_scale = 0.62 if is_snow_map else 0.68
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(0.32, 0.32, 0.32)
	mat.roughness = 0.82 if is_snow_map else 0.94
	mat.metallic_specular = 0.16
	mat.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	return mat


static func build_start_chute_pad(parent: Node3D, track_data: Dictionary, catalog_entry: Dictionary, profile: Dictionary) -> void:
	var wps: Array = track_data.get("waypoints", []) as Array
	if wps.size() < 4:
		return

	var wp0_pose: Dictionary = TGU.get_waypoint_pose(track_data, 0)
	var wp0_pos: Vector3 = wp0_pose["pos"] as Vector3
	var wp3_pose: Dictionary = TGU.get_waypoint_pose(track_data, 3)
	var wp3_pos: Vector3 = wp3_pose["pos"] as Vector3

	var flat_fwd: Vector3 = wp3_pos - wp0_pos
	flat_fwd.y = 0.0
	if flat_fwd.length_squared() < 0.01:
		flat_fwd = wp0_pose["fwd"] as Vector3
		flat_fwd.y = 0.0
	if flat_fwd.length_squared() < 0.01:
		flat_fwd = Vector3.FORWARD
	flat_fwd = flat_fwd.normalized()
	var right: Vector3 = flat_fwd.cross(Vector3.UP).normalized()

	# Locate start_gate placement so ramp attaches flush to the elevated deck edge
	var gate_pos: Vector3 = wp0_pos + Vector3(0.0, 0.35, 0.0)
	var placements: Array = track_data.get("placements", []) as Array
	for rec_v in placements:
		var rec: Dictionary = rec_v as Dictionary
		if String(rec.get("category", "")) == "start_gate":
			gate_pos = TGU.blender_to_godot(rec.get("pos", [0.0, 0.0, 0.0]) as Array)
			break

	var chute_root := Node3D.new()
	chute_root.name = "StartChutePad"
	parent.add_child(chute_root)

	var mat_dirt: StandardMaterial3D = _build_triplanar_ground_mat(catalog_entry, profile, 0.14)

	# Bright high-contrast illuminated SUMMIT START banner sign facing downhill
	var gate_label := Label3D.new()
	gate_label.name = "StartGateLabel"
	gate_label.text = "SUMMIT START"
	gate_label.font_size = 96
	gate_label.pixel_size = 0.0098
	gate_label.modulate = Color(1.0, 0.98, 0.92)
	gate_label.outline_size = 18
	gate_label.outline_modulate = Color(0.04, 0.06, 0.10)
	gate_label.shaded = false
	gate_label.double_sided = false
	gate_label.position = gate_pos + flat_fwd * 1.65 + Vector3(0.0, 5.78, 0.0)
	gate_label.basis = Basis(-right, Vector3.UP, flat_fwd)
	chute_root.add_child(gate_label)

	# -------------------------------------------------------------------------
	# 1. Flush Start Chute Dirt Apron covering wp[0..5] (+6 m behind gate)
	#    Top raised to +0.31 m across wp[0..3] to completely bury measured +0.264 m
	#    jagged terrain triangles, tapering smoothly beneath TrackRibbon at wp[5..6].
	# -------------------------------------------------------------------------
	var max_wi: int = mini(5, wps.size() - 1)
	var left_pts: Array[Vector3] = []
	var right_pts: Array[Vector3] = []
	var left_skirt: Array[Vector3] = []
	var right_skirt: Array[Vector3] = []

	# Anchor station behind gate stilts so packed dirt fills completely beneath the deck
	var w0_half: float = float(wp0_pose.get("width_m", 12.4)) * 0.5 + 1.1
	var p_back: Vector3 = wp0_pos - flat_fwd * 6.0
	var y_back: float = wp0_pos.y + 0.31
	left_pts.append(Vector3(p_back.x, y_back, p_back.z) - right * w0_half)
	right_pts.append(Vector3(p_back.x, y_back, p_back.z) + right * w0_half)
	left_skirt.append(Vector3(p_back.x, y_back - 0.75, p_back.z) - right * (w0_half + 0.5))
	right_skirt.append(Vector3(p_back.x, y_back - 0.75, p_back.z) + right * (w0_half + 0.5))

	for wi in range(max_wi + 1):
		var pose: Dictionary = TGU.get_waypoint_pose(track_data, wi)
		var wpos: Vector3 = pose["pos"] as Vector3
		var wrgt: Vector3 = pose["right"] as Vector3
		wrgt.y = 0.0
		if wrgt.length_squared() < 0.01:
			wrgt = right
		else:
			wrgt = wrgt.normalized()
		var half_w: float = float(pose.get("width_m", 11.0)) * 0.5 + (1.1 if wi <= 3 else (0.55 if wi == 4 else 0.05))
		# MatchTrackRibbon (+0.085) smoothly past wp[3] while burying wp[0..3] terrain spikes
		var y_lift: float = 0.31
		if wi == 4:
			y_lift = 0.19
		elif wi >= 5:
			y_lift = 0.06
		var top_y: float = wpos.y + y_lift
		var lp := Vector3(wpos.x, top_y, wpos.z) - wrgt * half_w
		var rp := Vector3(wpos.x, top_y, wpos.z) + wrgt * half_w
		left_pts.append(lp)
		right_pts.append(rp)
		left_skirt.append(Vector3(lp.x, top_y - 0.75, lp.z) - wrgt * 0.5)
		right_skirt.append(Vector3(rp.x, top_y - 0.75, rp.z) + wrgt * 0.5)

	var ast := SurfaceTool.new()
	ast.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(left_pts.size() - 1):
		var l0: Vector3 = left_pts[i]
		var r0: Vector3 = right_pts[i]
		var l1: Vector3 = left_pts[i + 1]
		var r1: Vector3 = right_pts[i + 1]
		# Top dirt surface (+Y facing, Godot CW winding)
		ast.set_normal(Vector3.UP); ast.add_vertex(l0)
		ast.set_normal(Vector3.UP); ast.add_vertex(l1)
		ast.set_normal(Vector3.UP); ast.add_vertex(r1)
		ast.set_normal(Vector3.UP); ast.add_vertex(l0)
		ast.set_normal(Vector3.UP); ast.add_vertex(r1)
		ast.set_normal(Vector3.UP); ast.add_vertex(r0)
		# Left earthen skirt (-X facing, Godot CW winding)
		var ls0: Vector3 = left_skirt[i]
		var ls1: Vector3 = left_skirt[i + 1]
		ast.add_vertex(ls0); ast.add_vertex(ls1); ast.add_vertex(l1)
		ast.add_vertex(ls0); ast.add_vertex(l1); ast.add_vertex(l0)
		# Right earthen skirt (+X facing, Godot CW winding)
		var rs0: Vector3 = right_skirt[i]
		var rs1: Vector3 = right_skirt[i + 1]
		ast.add_vertex(rs0); ast.add_vertex(r0); ast.add_vertex(r1)
		ast.add_vertex(rs0); ast.add_vertex(r1); ast.add_vertex(rs1)

	ast.generate_normals()
	var apron_mesh: ArrayMesh = ast.commit()

	var apron_mi := MeshInstance3D.new()
	apron_mi.name = "StartChuteDirtApron"
	apron_mi.mesh = apron_mesh
	apron_mi.material_override = mat_dirt
	apron_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chute_root.add_child(apron_mi)

	var apron_sb := StaticBody3D.new()
	apron_sb.name = "StartChuteDirtApron_Col"
	apron_sb.collision_layer = LAYER_ROAD
	apron_sb.collision_mask = 0
	var apron_cs := CollisionShape3D.new()
	var apron_shape: ConcavePolygonShape3D = apron_mesh.create_trimesh_shape()
	apron_shape.backface_collision = true
	apron_cs.shape = apron_shape
	apron_sb.add_child(apron_cs)
	apron_mi.add_child(apron_sb)

	# -------------------------------------------------------------------------
	# 2. Solid Weathered-Timber Launch Ramp (11.2 m wide)
	#    PROP_StartGate_12Rider rotated by rot_z + PI has its flat deck edge
	#    facing downhill at local z = -5.0 (+5.0 m along flat_fwd), top y = gate_pos.y + 0.90.
	#    Ramp slopes smoothly down to the Start Chute Dirt Apron at wp0_pos.y + 0.31.
	# -------------------------------------------------------------------------
	var ramp_root := Node3D.new()
	ramp_root.name = "StartLaunchRamp"
	ramp_root.transform = Transform3D(Basis(right, Vector3.UP, -flat_fwd), Vector3(gate_pos.x, 0.0, gate_pos.z))
	chute_root.add_child(ramp_root)

	var mat_timber := StandardMaterial3D.new()
	mat_timber.albedo_color = Color(0.30, 0.21, 0.14)
	mat_timber.roughness = 0.88

	var mat_timber_dark := StandardMaterial3D.new()
	mat_timber_dark.albedo_color = Color(0.18, 0.12, 0.08)
	mat_timber_dark.roughness = 0.92

	var mat_steel := StandardMaterial3D.new()
	mat_steel.albedo_color = Color(0.42, 0.45, 0.49)
	mat_steel.roughness = 0.38
	mat_steel.metallic = 0.78

	const RAMP_HALF_W: float = 5.6 # 11.2 m total width
	const RAMP_Z_TOP: float = -4.85 # Local -Z faces +flat_fwd downhill; tucked 0.15 m inside deck
	const RAMP_Z_BOT: float = -10.25 # 5.40 m run -> gentle ~10 deg launch slope
	var y_top: float = gate_pos.y + 0.90
	var y_bot: float = wp0_pos.y + 0.31
	var y_base: float = wp0_pos.y - 0.55

	# Build solid wedge body (top deck + vertical side skirts + rear bulkhead)
	var rst := SurfaceTool.new()
	rst.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tl := Vector3(-RAMP_HALF_W, y_top, RAMP_Z_TOP)
	var tr := Vector3(RAMP_HALF_W, y_top, RAMP_Z_TOP)
	var bl := Vector3(-RAMP_HALF_W, y_bot, RAMP_Z_BOT)
	var br := Vector3(RAMP_HALF_W, y_bot, RAMP_Z_BOT)
	var tl_d := Vector3(-RAMP_HALF_W, y_base, RAMP_Z_TOP)
	var tr_d := Vector3(RAMP_HALF_W, y_base, RAMP_Z_TOP)
	var bl_d := Vector3(-RAMP_HALF_W, y_base, RAMP_Z_BOT)
	var br_d := Vector3(RAMP_HALF_W, y_base, RAMP_Z_BOT)

	# Top sloped deck (+Y facing, Godot CW winding)
	rst.add_vertex(tl); rst.add_vertex(bl); rst.add_vertex(br)
	rst.add_vertex(tl); rst.add_vertex(br); rst.add_vertex(tr)
	# Left side skirt (-X facing, Godot CW winding)
	rst.add_vertex(tl_d); rst.add_vertex(bl_d); rst.add_vertex(bl)
	rst.add_vertex(tl_d); rst.add_vertex(bl); rst.add_vertex(tl)
	# Right side skirt (+X facing, Godot CW winding)
	rst.add_vertex(tr_d); rst.add_vertex(tr); rst.add_vertex(br)
	rst.add_vertex(tr_d); rst.add_vertex(br); rst.add_vertex(br_d)
	# Rear bulkhead tucked under gate deck (+Z facing, Godot CW winding)
	rst.add_vertex(tl_d); rst.add_vertex(tl); rst.add_vertex(tr)
	rst.add_vertex(tl_d); rst.add_vertex(tr); rst.add_vertex(tr_d)
	rst.generate_normals()
	var ramp_mesh: ArrayMesh = rst.commit()

	var ramp_mi := MeshInstance3D.new()
	ramp_mi.name = "LaunchRampBody"
	ramp_mi.mesh = ramp_mesh
	ramp_mi.material_override = mat_timber
	ramp_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	ramp_root.add_child(ramp_mi)

	# Road collision covering the launch ramp slope (LAYER_ROAD = 1)
	var ramp_sb := StaticBody3D.new()
	ramp_sb.name = "LaunchRamp_Col"
	ramp_sb.collision_layer = LAYER_ROAD
	ramp_sb.collision_mask = 0
	var ramp_cs := CollisionShape3D.new()
	var ramp_shape: ConcavePolygonShape3D = ramp_mesh.create_trimesh_shape()
	ramp_shape.backface_collision = true
	ramp_cs.shape = ramp_shape
	ramp_sb.add_child(ramp_cs)
	ramp_mi.add_child(ramp_sb)

	var dz: float = RAMP_Z_BOT - RAMP_Z_TOP # negative
	var dy: float = y_bot - y_top # negative
	var slope_len: float = sqrt(dz * dz + dy * dy)
	var slope_pitch: float = atan2(y_top - y_bot, absf(dz)) # negate around +X so -Z tilts DOWN

	# Transverse dark-timber grip planks along the slope (1 MultiMeshInstance3D draw call!)
	const PLANK_COUNT: int = 12
	var plank_mm := MultiMesh.new()
	plank_mm.transform_format = MultiMesh.TRANSFORM_3D
	var plank_box := BoxMesh.new()
	plank_box.size = Vector3(RAMP_HALF_W * 2.0 - 0.36, 0.035, 0.14)
	plank_mm.mesh = plank_box
	plank_mm.instance_count = PLANK_COUNT
	var plank_basis := Basis(Vector3.RIGHT, -slope_pitch)
	for pi in range(PLANK_COUNT):
		var frac: float = (float(pi) + 0.5) / float(PLANK_COUNT)
		var pz: float = lerpf(RAMP_Z_TOP, RAMP_Z_BOT, frac)
		var py: float = lerpf(y_top, y_bot, frac) + 0.014
		plank_mm.set_instance_transform(pi, Transform3D(plank_basis, Vector3(0.0, py, pz)))
	var plank_mmi := MultiMeshInstance3D.new()
	plank_mmi.name = "LaunchRampPlanks"
	plank_mmi.multimesh = plank_mm
	plank_mmi.material_override = mat_timber_dark
	plank_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ramp_root.add_child(plank_mmi)

	# Low side curb rails along both edges of the ramp (x = +/-5.51 m)
	var curb_box := BoxMesh.new()
	curb_box.size = Vector3(0.18, 0.28, slope_len)
	var mid_z: float = (RAMP_Z_TOP + RAMP_Z_BOT) * 0.5
	var mid_y: float = (y_top + y_bot) * 0.5 + 0.12
	for side_s in [-1.0, 1.0]:
		var curb_mi := MeshInstance3D.new()
		curb_mi.mesh = curb_box
		curb_mi.material_override = mat_timber_dark
		curb_mi.transform = Transform3D(plank_basis, Vector3(float(side_s) * (RAMP_HALF_W - 0.09), mid_y, mid_z))
		curb_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ramp_root.add_child(curb_mi)

	# Galvanized steel threshold strips at top deck seam & bottom dirt transition
	var lip_box := BoxMesh.new()
	lip_box.size = Vector3(RAMP_HALF_W * 2.0, 0.04, 0.24)
	for lip_pair in [[y_top + 0.012, RAMP_Z_TOP], [y_bot + 0.012, RAMP_Z_BOT]]:
		var lp_arr: Array = lip_pair as Array
		var lip_mi := MeshInstance3D.new()
		lip_mi.mesh = lip_box
		lip_mi.material_override = mat_steel
		lip_mi.position = Vector3(0.0, float(lp_arr[0]), float(lp_arr[1]))
		lip_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ramp_root.add_child(lip_mi)

	# Forward+ Start Gate & Launch Ramp interior lighting, emissive LED guides & god-ray FogVolume
	var gate_accent: Color = profile.get("accent", Color("#38BDF8")) as Color
	var mat_gate_led := _make_emissive_strip_mat(Color(1.0, 0.94, 0.80), 3.6)
	var mat_ramp_led := _make_emissive_strip_mat(gate_accent, 2.6)
	var guide_box := BoxMesh.new()
	guide_box.size = Vector3(0.07, 0.06, slope_len * 0.96)
	for side_s in [-1.0, 1.0]:
		var gui_mi := MeshInstance3D.new()
		gui_mi.mesh = guide_box
		gui_mi.material_override = mat_ramp_led
		gui_mi.transform = Transform3D(plank_basis, Vector3(float(side_s) * (RAMP_HALF_W - 0.14), mid_y + 0.16, mid_z))
		gui_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ramp_root.add_child(gui_mi)

	var bar_box := BoxMesh.new()
	bar_box.size = Vector3(3.4, 0.10, 0.18)
	for sx in [-3.1, 3.1]:
		var led_mi := MeshInstance3D.new()
		led_mi.mesh = bar_box
		led_mi.material_override = mat_gate_led
		led_mi.position = Vector3(float(sx), y_top + 4.05, RAMP_Z_TOP + 2.4)
		led_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ramp_root.add_child(led_mi)

		var spot := SpotLight3D.new()
		spot.name = "StartGateSpot_%s" % ("L" if sx < 0.0 else "R")
		spot.position = Vector3(float(sx), y_top + 3.92, RAMP_Z_TOP + 2.2)
		spot.rotation_degrees = Vector3(-68.0, 0.0, 0.0)
		spot.spot_range = 24.0
		spot.spot_angle = 58.0
		spot.light_energy = 2.4
		spot.light_color = Color(1.0, 0.93, 0.80)
		spot.light_volumetric_fog_energy = 1.6
		spot.shadow_enabled = false
		spot.distance_fade_enabled = true
		spot.distance_fade_begin = 38.0
		spot.distance_fade_length = 12.0
		ramp_root.add_child(spot)

	# -------------------------------------------------------------------------
	# 3. Starting Line Platform: 12 Square Starting Boxes + Checkered Line
	#    + Overhead Red / Yellow / Green Traffic-Light Gantry (StartTrafficLights)
	# -------------------------------------------------------------------------
	var grid_root := Node3D.new()
	grid_root.name = "StartGridPlatform"
	chute_root.add_child(grid_root)

	var wp4_pose: Dictionary = TGU.get_waypoint_pose(track_data, mini(4, wps.size() - 1))
	var wp4_pos: Vector3 = wp4_pose["pos"] as Vector3
	var g_hw: float = maxf(4.6, float(wp4_pose.get("width_m", 10.0)) * 0.5)
	var g_basis := Basis(right, Vector3.UP, -flat_fwd)
	var pad_y: float = maxf(wp4_pos.y, wp3_pos.y) + 0.08
	# Slight downward slope pitch matching the start chute
	var grid_pitch: float = clampf(atan2(wp4_pos.y - wp3_pos.y, maxf(1.0, Vector2(wp4_pos.x - wp3_pos.x, wp4_pos.z - wp3_pos.z).length())), -0.35, 0.35)
	var box_basis: Basis = g_basis * Basis(Vector3.RIGHT, grid_pitch)

	var pad_mat := StandardMaterial3D.new()
	pad_mat.albedo_color = Color(0.11, 0.13, 0.16)
	pad_mat.roughness = 0.86

	var line_white_mat := StandardMaterial3D.new()
	line_white_mat.albedo_color = Color(0.95, 0.96, 0.98)
	line_white_mat.roughness = 0.52

	var line_volt_mat := StandardMaterial3D.new()
	line_volt_mat.albedo_color = Color("#DFFF00")
	line_volt_mat.roughness = 0.45
	line_volt_mat.emission_enabled = true
	line_volt_mat.emission = Color("#DFFF00")
	line_volt_mat.emission_energy_multiplier = 0.55

	# Subtle dark slate traction pad under grid boxes
	var deck_mi := MeshInstance3D.new()
	deck_mi.name = "GridDeckPad"
	var d_bm := BoxMesh.new()
	d_bm.size = Vector3(minf(g_hw * 1.9, 9.6), 0.05, 13.8)
	deck_mi.mesh = d_bm
	deck_mi.material_override = pad_mat
	deck_mi.transform = Transform3D(box_basis, wp4_pos - flat_fwd * 4.2 + Vector3(0.0, 0.25, 0.0))
	deck_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	grid_root.add_child(deck_mi)

	# 12 Square Starting Boxes (3 columns x 4 rows matching MP & Solo start grid!)
	var bar_w_m := BoxMesh.new(); bar_w_m.size = Vector3(1.88, 0.025, 0.12)
	var bar_s_m := BoxMesh.new(); bar_s_m.size = Vector3(0.12, 0.025, 2.28)
	for s_idx in range(12):
		var col_i: int = s_idx % 3
		var row_i: int = s_idx / 3
		var lat_o: float = -2.8 + float(col_i) * 2.8
		var back_o: float = float(row_i) * 2.8
		var b_center: Vector3 = wp4_pos + right * lat_o - flat_fwd * back_o + Vector3(0.0, 0.285, 0.0)
		var b_mat: Material = line_volt_mat if row_i == 0 else line_white_mat
		var b_xf := Transform3D(box_basis, b_center)
		for edge_d in [
			[bar_w_m, Vector3(0.0, 0.0, -1.14)],
			[bar_w_m, Vector3(0.0, 0.0, 1.14)],
			[bar_s_m, Vector3(-0.90, 0.0, 0.0)],
			[bar_s_m, Vector3(0.90, 0.0, 0.0)],
		]:
			var emi := MeshInstance3D.new()
			emi.mesh = edge_d[0] as Mesh
			emi.material_override = b_mat
			emi.transform = b_xf * Transform3D(Basis.IDENTITY, edge_d[1] as Vector3)
			emi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			grid_root.add_child(emi)

	# Crisp Checkered Start Line stripe ahead of Row 0
	var chk_bm := BoxMesh.new(); chk_bm.size = Vector3(0.62, 0.026, 0.56)
	var dark_chk_mat := StandardMaterial3D.new(); dark_chk_mat.albedo_color = Color(0.06, 0.07, 0.09); dark_chk_mat.roughness = 0.72
	for ci_k in range(14):
		var x_k: float = lerpf(-4.0, 4.0, float(ci_k) / 13.0)
		for r_k in range(2):
			var cmi := MeshInstance3D.new()
			cmi.mesh = chk_bm
			cmi.material_override = line_white_mat if ((ci_k + r_k) % 2 == 0) else dark_chk_mat
			var cpos: Vector3 = wp4_pos + right * x_k + flat_fwd * (1.85 + float(r_k) * 0.56) + Vector3(0.0, 0.29, 0.0)
			cmi.transform = Transform3D(box_basis, cpos)
			cmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			grid_root.add_child(cmi)

	# Overhead Starting Traffic-Light Gantry (Red / Yellow / Green pods, pylons clear of road!)
	var tl_root := Node3D.new()
	tl_root.name = "StartTrafficLights"
	var tl_center: Vector3 = wp4_pos + flat_fwd * 3.8
	tl_root.transform = Transform3D(g_basis, Vector3(tl_center.x, wp4_pos.y, tl_center.z))
	chute_root.add_child(tl_root)

	var gantry_hw: float = g_hw + 1.25
	var pylon_m := CylinderMesh.new(); pylon_m.top_radius = 0.16; pylon_m.bottom_radius = 0.22; pylon_m.height = 6.2; pylon_m.radial_segments = 10
	var house_mat := StandardMaterial3D.new(); house_mat.albedo_color = Color(0.08, 0.09, 0.11); house_mat.metallic = 0.65; house_mat.roughness = 0.34
	for ss in [-1.0, 1.0]:
		var px_mi := MeshInstance3D.new()
		px_mi.mesh = pylon_m
		px_mi.material_override = mat_steel
		px_mi.position = Vector3(float(ss) * gantry_hw, 2.35, 0.0)
		px_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tl_root.add_child(px_mi)

	var truss_mi := MeshInstance3D.new()
	var t_bm := BoxMesh.new(); t_bm.size = Vector3(gantry_hw * 2.0 + 0.5, 0.42, 0.42)
	truss_mi.mesh = t_bm
	truss_mi.material_override = house_mat
	truss_mi.position = Vector3(0.0, 5.38, 0.0)
	truss_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tl_root.add_child(truss_mi)

	var lens_m := SphereMesh.new(); lens_m.radius = 0.24; lens_m.height = 0.48; lens_m.radial_segments = 14; lens_m.rings = 8
	var pod_bm := BoxMesh.new(); pod_bm.size = Vector3(0.72, 1.72, 0.52)
	var pod_xs: Array[float] = [-2.2, 0.0, 2.2]
	var color_defs: Array = [
		["RedLens", 0.54, Color(0.95, 0.12, 0.12)],
		["YellowLens", 0.0, Color(0.98, 0.80, 0.10)],
		["GreenLens", -0.54, Color(0.10, 0.92, 0.28)],
	]
	for pi_t in range(pod_xs.size()):
		var p_mi := MeshInstance3D.new()
		p_mi.name = "LightPod_%d" % pi_t
		p_mi.mesh = pod_bm
		p_mi.material_override = house_mat
		p_mi.position = Vector3(pod_xs[pi_t], 4.62, 0.0)
		p_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tl_root.add_child(p_mi)
		for cd in color_defs:
			var l_mat := StandardMaterial3D.new()
			var base_c: Color = cd[2] as Color
			l_mat.albedo_color = base_c.darkened(0.68)
			l_mat.roughness = 0.16
			l_mat.emission_enabled = true
			l_mat.emission = base_c
			l_mat.emission_energy_multiplier = 0.18
			var lm := MeshInstance3D.new()
			lm.name = "%s_%d" % [String(cd[0]), pi_t]
			lm.mesh = lens_m
			lm.material_override = l_mat
			lm.position = Vector3(pod_xs[pi_t], 4.62 + float(cd[1]), 0.20)
			lm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			tl_root.add_child(lm)
			var lm_b := MeshInstance3D.new()
			lm_b.name = "%s_%d_Back" % [String(cd[0]), pi_t]
			lm_b.mesh = lens_m
			lm_b.material_override = l_mat
			lm_b.position = Vector3(pod_xs[pi_t], 4.62 + float(cd[1]), -0.20)
			lm_b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			tl_root.add_child(lm_b)

	_add_local_fog_volume(
		ramp_root,
		"StartGateGodRayFog",
		Vector3(0.0, y_top + 3.2, RAMP_Z_TOP - 1.0),
		Vector3(12.0, 6.0, 12.0),
		0.018,
		Color(0.96, 0.93, 0.88)
	)
	_apply_vis_range_recursive(chute_root, 260.0)


static func build_finish_arena_plaza(
	parent: Node3D,
	track_data: Dictionary,
	catalog_entry: Dictionary,
	map_id: String,
	profile: Dictionary
) -> Dictionary:
	var wps: Array = track_data.get("waypoints", []) as Array
	if wps.is_empty():
		return {}

	var last_i: int = wps.size() - 1
	var arch_wp_i: int = maxi(0, last_i - 4) if wps.size() >= 5 else last_i
	if wps.size() >= 6:
		arch_wp_i = last_i - 4 # matches wp[-5] in Python indexing
	var wp_arch_dict: Dictionary = wps[arch_wp_i] as Dictionary
	var wp_last_dict: Dictionary = wps[last_i] as Dictionary
	var wp_arch_pos: Vector3 = TGU.blender_to_godot(wp_arch_dict.get("pos", [0.0, 0.0, 0.0]) as Array)
	var finish_end_pos: Vector3 = TGU.blender_to_godot(wp_last_dict.get("pos", [0.0, 0.0, 0.0]) as Array)

	# Anchor plaza squarely at finish_arch placement so overhead gantry sits at fwd = 0.0 m!
	var arch_pos: Vector3 = wp_arch_pos
	var placements: Array = track_data.get("placements", []) as Array
	for rec_v in placements:
		var rec: Dictionary = rec_v as Dictionary
		if String(rec.get("category", "")) == "finish_arch":
			var fa_pos: Vector3 = TGU.blender_to_godot(rec.get("pos", [0.0, 0.0, 0.0]) as Array)
			arch_pos = Vector3(fa_pos.x, wp_arch_pos.y, fa_pos.z)
			break

	var flat_fwd: Vector3 = finish_end_pos - arch_pos
	flat_fwd.y = 0.0
	if flat_fwd.length_squared() < 0.01:
		var tan_arr: Array = wp_arch_dict.get("tan", [0.0, -1.0]) as Array
		flat_fwd = TGU.blender_to_godot(tan_arr)
		flat_fwd.y = 0.0
	if flat_fwd.length_squared() < 0.01:
		flat_fwd = Vector3.FORWARD
	flat_fwd = flat_fwd.normalized()
	var right: Vector3 = flat_fwd.cross(Vector3.UP).normalized()

	var arena_root := Node3D.new()
	arena_root.name = "FinishArenaPlaza"
	# Right-handed basis: +X = right, +Y = UP, -Z = flat_fwd
	arena_root.transform = Transform3D(Basis(right, Vector3.UP, -flat_fwd), arch_pos)
	parent.add_child(arena_root)

	var track_tint: Color = profile.get("track_tint", Color(0.80, 0.70, 0.56)) as Color
	var accent: Color = profile.get("accent", Color("#38BDF8")) as Color

	# Shared textured PBR deck matching regional ground/snow + bright Finish Arch branding
	var mat_deck: StandardMaterial3D = _build_triplanar_ground_mat(catalog_entry, profile, 0.12)

	# Illuminated World Cup FINISH gantry fascia + non-shadowing fill light under FinishArch_Arena
	var fascia_mat := StandardMaterial3D.new()
	fascia_mat.albedo_color = Color(0.09, 0.13, 0.22)
	fascia_mat.roughness = 0.45
	fascia_mat.metallic = 0.25
	var fascia_mi := MeshInstance3D.new()
	fascia_mi.name = "FinishArchFascia"
	var fascia_box := BoxMesh.new()
	fascia_box.size = Vector3(10.6, 1.32, 1.28)
	fascia_mi.mesh = fascia_box
	fascia_mi.material_override = fascia_mat
	fascia_mi.position = Vector3(0.0, 4.76, 0.0)
	fascia_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arena_root.add_child(fascia_mi)

	var fascia_stripe := MeshInstance3D.new()
	var fs_box := BoxMesh.new()
	fs_box.size = Vector3(10.68, 0.16, 1.34)
	fascia_stripe.mesh = fs_box
	var mat_fs_acc := _make_emissive_strip_mat(accent, 3.8)
	fascia_stripe.material_override = mat_fs_acc
	fascia_stripe.position = Vector3(0.0, 5.42, 0.0)
	fascia_stripe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arena_root.add_child(fascia_stripe)

	# Underside truss LED light strip & dual shadow-casting gantry spotlights + god-ray FogVolume
	var mat_arch_led := _make_emissive_strip_mat(Color(1.0, 0.95, 0.84), 4.0)
	var arch_led_mi := MeshInstance3D.new()
	var arch_led_box := BoxMesh.new()
	arch_led_box.size = Vector3(9.4, 0.08, 0.22)
	arch_led_mi.mesh = arch_led_box
	arch_led_mi.material_override = mat_arch_led
	arch_led_mi.position = Vector3(0.0, 4.08, 0.0)
	arch_led_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arena_root.add_child(arch_led_mi)

	for fsx in [-2.8, 2.8]:
		var f_spot := SpotLight3D.new()
		f_spot.name = "FinishArchSpot_%s" % ("L" if fsx < 0.0 else "R")
		f_spot.position = Vector3(float(fsx), 4.02, 0.0)
		f_spot.rotation_degrees = Vector3(-80.0, 0.0, 0.0)
		f_spot.spot_range = 24.0
		f_spot.spot_angle = 60.0
		f_spot.light_energy = 2.8
		f_spot.light_color = Color(1.0, 0.95, 0.86)
		f_spot.light_volumetric_fog_energy = 1.8
		f_spot.shadow_enabled = false
		f_spot.distance_fade_enabled = true
		f_spot.distance_fade_begin = 38.0
		f_spot.distance_fade_length = 12.0
		arena_root.add_child(f_spot)

	_add_local_fog_volume(
		arena_root,
		"FinishArchGodRayFog",
		Vector3(0.0, 3.2, 0.0),
		Vector3(12.5, 6.0, 11.0),
		0.018,
		Color(0.95, 0.93, 0.90)
	)

	for lbl_z in [0.68, -0.68]:
		var f_lbl := Label3D.new()
		f_lbl.text = "FINISH"
		f_lbl.font_size = 128
		f_lbl.pixel_size = 0.0085
		f_lbl.modulate = Color(1.0, 0.99, 0.95)
		f_lbl.outline_size = 20
		f_lbl.outline_modulate = Color(0.04, 0.06, 0.12)
		f_lbl.shaded = false
		f_lbl.double_sided = false
		f_lbl.position = Vector3(0.0, 4.76, lbl_z)
		if lbl_z < 0.0:
			f_lbl.rotation = Vector3(0.0, PI, 0.0)
		arena_root.add_child(f_lbl)

	var arch_fill := OmniLight3D.new()
	arch_fill.name = "FinishArchFillLight"
	arch_fill.position = Vector3(0.0, 4.15, 0.0)
	arch_fill.omni_range = 22.0
	arch_fill.light_energy = 1.65
	arch_fill.light_color = Color(1.0, 0.96, 0.90)
	arch_fill.shadow_enabled = false
	arch_fill.distance_fade_enabled = true
	arch_fill.distance_fade_begin = 42.0
	arch_fill.distance_fade_length = 14.0
	arena_root.add_child(arch_fill)

	var mat_stripe := StandardMaterial3D.new()
	mat_stripe.albedo_color = Color(0.95, 0.96, 0.97)
	mat_stripe.roughness = 0.78

	var mat_accent := StandardMaterial3D.new()
	mat_accent.albedo_color = accent
	mat_accent.roughness = 0.74

	var mat_dark := StandardMaterial3D.new()
	mat_dark.albedo_color = Color(0.11, 0.13, 0.16)
	mat_dark.roughness = 0.62
	mat_dark.metallic = 0.28

	var mat_metal := StandardMaterial3D.new()
	mat_metal.albedo_color = Color(0.46, 0.49, 0.55)
	mat_metal.roughness = 0.36
	mat_metal.metallic = 0.80

	var mat_light_bulb := _make_emissive_strip_mat(Color(1.0, 0.94, 0.78), 4.6)

	# 1. Extended solid gravel/dirt run-off apron (56 m wide x 104 m long, -14 m to +90 m)
	#    Full 56 m width guarantees barriers (+/-17.4), bleachers (+/-18.6..21.4), and
	#    paddock tents (+/-25.8) ALL sit solidly above ArenaDeck_Col!
	const APRON_START: float = -14.0
	const APRON_END: float = 90.0
	const APRON_LEN: float = APRON_END - APRON_START
	const APRON_MID_FWD: float = (APRON_START + APRON_END) * 0.5
	const APRON_WIDTH: float = 56.0
	const APRON_THICK: float = 6.0
	const DECK_TOP_Y: float = 0.04

	var deck_mi := MeshInstance3D.new()
	deck_mi.name = "ArenaDeck"
	var deck_box := BoxMesh.new()
	deck_box.size = Vector3(APRON_WIDTH, APRON_THICK, APRON_LEN)
	deck_mi.mesh = deck_box
	deck_mi.material_override = mat_deck
	deck_mi.position = Vector3(0.0, DECK_TOP_Y - APRON_THICK * 0.5, -APRON_MID_FWD)
	deck_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arena_root.add_child(deck_mi)

	var deck_sb := StaticBody3D.new()
	deck_sb.name = "ArenaDeck_Col"
	deck_sb.collision_layer = LAYER_ROAD
	deck_sb.collision_mask = 0
	var deck_cs := CollisionShape3D.new()
	var deck_shape := BoxShape3D.new()
	deck_shape.size = Vector3(APRON_WIDTH, APRON_THICK, APRON_LEN)
	deck_cs.shape = deck_shape
	deck_sb.add_child(deck_cs)
	deck_mi.add_child(deck_sb)

	# 2. Flush painted markings (height = 0.008 m — crisp paint, NOT hovering boards!)
	#    Finish-line double-row checker bar cleanly seated flush over TrackRibbon (+0.085 m)
	var sq_mesh := BoxMesh.new()
	sq_mesh.size = Vector3(1.4, 0.008, 1.0)
	var sq_white_mm := MultiMesh.new()
	sq_white_mm.transform_format = MultiMesh.TRANSFORM_3D
	sq_white_mm.mesh = sq_mesh
	var sq_black_mm := MultiMesh.new()
	sq_black_mm.transform_format = MultiMesh.TRANSFORM_3D
	sq_black_mm.mesh = sq_mesh
	var white_xforms: Array[Transform3D] = []
	var black_xforms: Array[Transform3D] = []
	for row_i in range(2):
		var rz: float = -0.5 + float(row_i) * 1.0
		for k in range(10):
			var xf := Transform3D(Basis.IDENTITY, Vector3(-6.3 + float(k) * 1.4, 0.092, rz))
			if ((k + row_i) % 2) == 0:
				white_xforms.append(xf)
			else:
				black_xforms.append(xf)
	sq_white_mm.instance_count = white_xforms.size()
	for i in range(white_xforms.size()):
		sq_white_mm.set_instance_transform(i, white_xforms[i])
	sq_black_mm.instance_count = black_xforms.size()
	for i in range(black_xforms.size()):
		sq_black_mm.set_instance_transform(i, black_xforms[i])
	for pair in [[sq_white_mm, mat_stripe, "FinishCheckerWhite"], [sq_black_mm, mat_dark, "FinishCheckerDark"]]:
		var pa: Array = pair as Array
		var c_mmi := MultiMeshInstance3D.new()
		c_mmi.name = String(pa[2])
		c_mmi.multimesh = pa[0] as MultiMesh
		c_mmi.material_override = pa[1] as Material
		c_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		arena_root.add_child(c_mmi)

	# Deceleration stripes (batched into 2 MultiMeshes instead of 5 MeshInstance3Ds!)
	var line_mesh := BoxMesh.new()
	line_mesh.size = Vector3(14.0, 0.008, 0.9)
	var stripe_white_xforms: Array[Transform3D] = []
	var stripe_acc_xforms: Array[Transform3D] = []
	for idx in range(5):
		var fwd_z: float = 12.0 + float(idx) * 14.0
		var s_xf := Transform3D(Basis.IDENTITY, Vector3(0.0, DECK_TOP_Y + 0.005, -fwd_z))
		if idx % 2 == 0:
			stripe_white_xforms.append(s_xf)
		else:
			stripe_acc_xforms.append(s_xf)
	_emit_barrier_multimesh(arena_root, "DecelStripesWhiteMM", line_mesh, mat_stripe, stripe_white_xforms)
	_emit_barrier_multimesh(arena_root, "DecelStripesAccentMM", line_mesh, mat_accent, stripe_acc_xforms)

	# Side lane strips (flush painted at DECK_TOP_Y + 0.005 m)
	var side_strip_mesh := BoxMesh.new()
	side_strip_mesh.size = Vector3(0.45, 0.008, 92.0)
	var side_strip_xforms: Array[Transform3D] = []
	for side_s in [-1.0, 1.0]:
		side_strip_xforms.append(Transform3D(Basis.IDENTITY, Vector3(float(side_s) * 15.8, DECK_TOP_Y + 0.005, -40.0)))
	_emit_barrier_multimesh(arena_root, "SideLaneStripsMM", side_strip_mesh, mat_stripe, side_strip_xforms)

	# Center lane chevrons pointing ^ FORWARD along -Z (+flat_fwd) — flush painted!
	# Keep FinishChevron_0_L / FinishChevron_0_R named MeshInstance3Ds for automated orientation check; batch idx 1..3!
	var chev_bar := BoxMesh.new()
	chev_bar.size = Vector3(2.8, 0.008, 0.45)
	var chev_rest_xforms: Array[Transform3D] = []
	for idx in range(4):
		var cz: float = 19.0 + float(idx) * 14.0
		for side_s in [-1.0, 1.0]:
			var cyaw: float = -float(side_s) * 0.58
			var cpos := Vector3(float(side_s) * 1.05, DECK_TOP_Y + 0.006, -cz)
			if idx == 0:
				var cv := MeshInstance3D.new()
				cv.name = "FinishChevron_%d_%s" % [idx, "L" if side_s < 0.0 else "R"]
				cv.mesh = chev_bar
				cv.material_override = mat_stripe
				cv.position = cpos
				cv.rotation = Vector3(0.0, cyaw, 0.0)
				cv.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				arena_root.add_child(cv)
			else:
				chev_rest_xforms.append(Transform3D(Basis(Vector3.UP, cyaw), cpos))
	_emit_barrier_multimesh(arena_root, "FinishChevronsRest", chev_bar, mat_stripe, chev_rest_xforms)

	# 3. U-shaped wrap-around Safety Catch-Barriers (LAYER_OBSTACLES = 4)
	#    Batched into just 3 MultiMeshInstance3D draw calls instead of ~86 MeshInstance3Ds!
	var accent_panel_xforms: Array[Transform3D] = []
	var stripe_panel_xforms: Array[Transform3D] = []
	var rail_xforms: Array[Transform3D] = []
	_collect_barrier_wall(arena_root, Vector3(-17.4, DECK_TOP_Y, 8.0), Vector3(-17.4, DECK_TOP_Y, -78.0), accent_panel_xforms, stripe_panel_xforms, rail_xforms)
	_collect_barrier_wall(arena_root, Vector3(17.4, DECK_TOP_Y, 8.0), Vector3(17.4, DECK_TOP_Y, -78.0), accent_panel_xforms, stripe_panel_xforms, rail_xforms)
	_collect_barrier_wall(arena_root, Vector3(-17.4, DECK_TOP_Y, -78.0), Vector3(-10.0, DECK_TOP_Y, -86.0), accent_panel_xforms, stripe_panel_xforms, rail_xforms)
	_collect_barrier_wall(arena_root, Vector3(-10.0, DECK_TOP_Y, -86.0), Vector3(10.0, DECK_TOP_Y, -86.0), accent_panel_xforms, stripe_panel_xforms, rail_xforms)
	_collect_barrier_wall(arena_root, Vector3(10.0, DECK_TOP_Y, -86.0), Vector3(17.4, DECK_TOP_Y, -78.0), accent_panel_xforms, stripe_panel_xforms, rail_xforms)

	var unit_box := BoxMesh.new()
	unit_box.size = Vector3(1.0, 1.0, 1.0)
	_emit_barrier_multimesh(arena_root, "BarrierPanelsAccent", unit_box, mat_accent, accent_panel_xforms)
	_emit_barrier_multimesh(arena_root, "BarrierPanelsStripe", unit_box, mat_stripe, stripe_panel_xforms)
	_emit_barrier_multimesh(arena_root, "BarrierRails", unit_box, mat_dark, rail_xforms)

	# 4. Upgraded World Cup Podium Stage (+50 m forward, slight right offset)
	var podium := Node3D.new()
	podium.name = "PodiumStage"
	podium.position = Vector3(8.5, DECK_TOP_Y, -50.0)
	podium.rotation = Vector3(0.0, -0.24, 0.0)
	arena_root.add_child(podium)

	var mat_gold := StandardMaterial3D.new()
	mat_gold.albedo_color = Color("#F59E0B")
	mat_gold.roughness = 0.24
	mat_gold.metallic = 0.85

	var mat_silver := StandardMaterial3D.new()
	mat_silver.albedo_color = Color("#E2E8F0")
	mat_silver.roughness = 0.26
	mat_silver.metallic = 0.80

	var mat_bronze := StandardMaterial3D.new()
	mat_bronze.albedo_color = Color("#C2671D")
	mat_bronze.roughness = 0.32
	mat_bronze.metallic = 0.74

	var mat_slate := StandardMaterial3D.new()
	mat_slate.albedo_color = Color(0.14, 0.16, 0.20)
	mat_slate.roughness = 0.52
	mat_slate.metallic = 0.32

	var mat_spot_bar := _make_emissive_strip_mat(Color(1.0, 0.93, 0.76), 4.2)

	# Dark-slate stage deck (8.4 m x 3.2 m x 0.25 m) + solid Road & Obstacle collider + rim
	const DECK_H: float = 0.25
	var pdeck_mi := MeshInstance3D.new()
	pdeck_mi.name = "PodiumDeck"
	var pdeck_box := BoxMesh.new()
	pdeck_box.size = Vector3(8.4, DECK_H, 3.2)
	pdeck_mi.mesh = pdeck_box
	pdeck_mi.material_override = mat_slate
	pdeck_mi.position = Vector3(0.0, DECK_H * 0.5, 0.0)
	pdeck_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	podium.add_child(pdeck_mi)
	var pdeck_sb := StaticBody3D.new()
	pdeck_sb.name = "PodiumDeck_Col"
	pdeck_sb.collision_layer = LAYER_ROAD | LAYER_OBSTACLES
	pdeck_sb.collision_mask = 0
	var pdeck_cs := CollisionShape3D.new()
	var pdeck_sh := BoxShape3D.new()
	pdeck_sh.size = Vector3(8.4, DECK_H, 3.2)
	pdeck_cs.shape = pdeck_sh
	pdeck_sb.add_child(pdeck_cs)
	pdeck_mi.add_child(pdeck_sb)

	var pdeck_rim := MeshInstance3D.new()
	var pdeck_rim_box := BoxMesh.new()
	pdeck_rim_box.size = Vector3(8.48, 0.05, 3.28)
	pdeck_rim.mesh = pdeck_rim_box
	pdeck_rim.material_override = _make_emissive_strip_mat(accent, 2.2)
	pdeck_rim.position = Vector3(0.0, DECK_H - 0.017, 0.0)
	pdeck_rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	podium.add_child(pdeck_rim)

	# 3 gleaming metallic-trimmed riser steps + batched 1 / 2 / 3 numerals (ALL SOLID COLLIDERS!)
	var pod_num_xforms: Array[Transform3D] = []
	_add_podium_step(podium, Vector3(0.0, DECK_H, 0.15), Vector3(2.15, 1.15, 1.75), mat_slate, mat_gold, mat_stripe, 1, true, pod_num_xforms)
	_add_podium_step(podium, Vector3(-2.22, DECK_H, 0.15), Vector3(2.0, 0.80, 1.65), mat_slate, mat_silver, mat_stripe, 2, true, pod_num_xforms)
	_add_podium_step(podium, Vector3(2.22, DECK_H, 0.15), Vector3(2.0, 0.56, 1.65), mat_slate, mat_bronze, mat_stripe, 3, true, pod_num_xforms)
	_emit_barrier_multimesh(podium, "PodiumNumeralsMM", unit_box, mat_stripe, pod_num_xforms)

	# Aluminum truss backdrop frame (batched into 1 MultiMesh draw call!)
	var truss_xforms: Array[Transform3D] = []
	var col_sc := Basis.IDENTITY.scaled(Vector3(0.14, 4.82, 0.14))
	for cx in [-3.85, -3.55, 3.55, 3.85]:
		truss_xforms.append(Transform3D(col_sc, Vector3(float(cx), DECK_H + 2.41, -1.22)))
	var beam_sc := Basis.IDENTITY.scaled(Vector3(7.9, 0.14, 0.18))
	for by in [DECK_H + 4.56, DECK_H + 4.83]:
		truss_xforms.append(Transform3D(beam_sc, Vector3(0.0, float(by), -1.22)))
	_emit_barrier_multimesh(podium, "PodiumTrussMM", unit_box, mat_metal, truss_xforms)

	# Branded broadcast-grade metallic navy podium backdrop (solid obstacle collider!)
	var mat_podium_back := StandardMaterial3D.new()
	mat_podium_back.albedo_color = Color(0.11, 0.16, 0.26)
	mat_podium_back.roughness = 0.42
	mat_podium_back.metallic = 0.28

	var board_mi := MeshInstance3D.new()
	board_mi.name = "PodiumBackdrop"
	var board_box := BoxMesh.new()
	board_box.size = Vector3(6.95, 4.02, 0.16)
	board_mi.mesh = board_box
	board_mi.material_override = mat_podium_back
	board_mi.position = Vector3(0.0, DECK_H + 2.31, -1.22)
	board_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	podium.add_child(board_mi)
	var board_sb := StaticBody3D.new()
	board_sb.name = "PodiumBackdrop_Col"
	board_sb.collision_layer = LAYER_OBSTACLES
	board_sb.collision_mask = 0
	var board_cs := CollisionShape3D.new()
	var board_sh := BoxShape3D.new()
	board_sh.size = Vector3(7.8, 4.85, 0.35)
	board_cs.shape = board_sh
	board_sb.add_child(board_cs)
	board_mi.add_child(board_sb)

	var board_band := MeshInstance3D.new()
	var band_box := BoxMesh.new()
	band_box.size = Vector3(7.02, 0.36, 0.22)
	board_band.mesh = band_box
	board_band.material_override = mat_accent
	board_band.position = Vector3(0.0, DECK_H + 4.18, -1.20)
	board_band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	podium.add_child(board_band)

	var vbanner_box := BoxMesh.new()
	vbanner_box.size = Vector3(0.46, 4.04, 0.20)
	for bx in [-3.28, 3.28]:
		var vb_mi := MeshInstance3D.new()
		vb_mi.mesh = vbanner_box
		vb_mi.material_override = mat_accent
		vb_mi.position = Vector3(float(bx), DECK_H + 2.31, -1.18)
		vb_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		podium.add_child(vb_mi)

	var pod_title := Label3D.new()
	pod_title.text = "DOWNHILL RACING 2027"
	pod_title.font_size = 74
	pod_title.pixel_size = 0.0052
	pod_title.modulate = Color(0.98, 0.99, 1.0)
	pod_title.outline_size = 10
	pod_title.outline_modulate = Color(0.04, 0.06, 0.12)
	pod_title.shaded = false
	pod_title.position = Vector3(0.0, DECK_H + 3.84, -1.11)
	podium.add_child(pod_title)

	var pod_sub := Label3D.new()
	pod_sub.text = "WORLD CUP PODIUM"
	pod_sub.font_size = 46
	pod_sub.pixel_size = 0.0046
	pod_sub.modulate = accent.lightened(0.28)
	pod_sub.outline_size = 8
	pod_sub.outline_modulate = Color(0.04, 0.06, 0.12)
	pod_sub.shaded = false
	pod_sub.position = Vector3(0.0, DECK_H + 3.48, -1.11)
	podium.add_child(pod_sub)

	# Subtle warm overhead spot-glow bar overhanging front of the podium
	var hood_arm := MeshInstance3D.new()
	var arm_box := BoxMesh.new()
	arm_box.size = Vector3(7.2, 0.08, 0.95)
	hood_arm.mesh = arm_box
	hood_arm.material_override = mat_metal
	hood_arm.position = Vector3(0.0, DECK_H + 4.79, -0.78)
	hood_arm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	podium.add_child(hood_arm)

	var glow_bar := MeshInstance3D.new()
	var glow_box := BoxMesh.new()
	glow_box.size = Vector3(6.6, 0.07, 0.22)
	glow_bar.mesh = glow_box
	glow_bar.material_override = mat_spot_bar
	glow_bar.position = Vector3(0.0, DECK_H + 4.71, -0.45)
	glow_bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	podium.add_child(glow_bar)

	# Single centered non-shadowing podium spotlight illuminating steps 1/2/3 & victory rider + god-ray FogVolume
	var p_spot := SpotLight3D.new()
	p_spot.name = "PodiumSpot_L"
	p_spot.position = Vector3(0.0, DECK_H + 4.62, 1.05)
	p_spot.rotation_degrees = Vector3(-56.0, 0.0, 0.0)
	p_spot.spot_range = 17.0
	p_spot.spot_angle = 58.0
	p_spot.light_energy = 3.8
	p_spot.light_color = Color(1.0, 0.94, 0.82)
	p_spot.light_volumetric_fog_energy = 1.6
	p_spot.shadow_enabled = false
	p_spot.distance_fade_enabled = true
	p_spot.distance_fade_begin = 38.0
	p_spot.distance_fade_length = 12.0
	podium.add_child(p_spot)

	_add_local_fog_volume(
		podium,
		"PodiumGodRayFog",
		Vector3(0.0, DECK_H + 2.8, 0.2),
		Vector3(8.5, 5.2, 5.8),
		0.016,
		Color(0.96, 0.94, 0.90)
	)

	# 5. Festival Floodlight Masts, Stepped Bleachers & Paddock Canopy Tents (ALL batched into MultiMeshes!)
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.09
	pole_mesh.bottom_radius = 0.15
	pole_mesh.height = 8.4
	var lamp_head := BoxMesh.new()
	lamp_head.size = Vector3(1.5, 0.36, 0.42)
	var mast_positions: Array[Vector3] = [
		Vector3(-20.0, DECK_TOP_Y, -18.0),
		Vector3(-20.0, DECK_TOP_Y, -56.0),
		Vector3(-12.0, DECK_TOP_Y, -89.0),
		Vector3(12.0, DECK_TOP_Y, -89.0),
		Vector3(20.0, DECK_TOP_Y, -56.0),
		Vector3(20.0, DECK_TOP_Y, -18.0),
	]
	var pole_xforms: Array[Transform3D] = []
	var head_xforms: Array[Transform3D] = []
	var mast_cyl := CylinderShape3D.new()
	mast_cyl.radius = 0.16
	mast_cyl.height = 8.4
	for mp in mast_positions:
		pole_xforms.append(Transform3D(Basis.IDENTITY, mp + Vector3(0.0, 4.2, 0.0)))
		var m_sb := StaticBody3D.new()
		m_sb.collision_layer = LAYER_OBSTACLES
		m_sb.collision_mask = 0
		m_sb.position = mp + Vector3(0.0, 4.2, 0.0)
		var m_cs := CollisionShape3D.new()
		m_cs.shape = mast_cyl
		m_sb.add_child(m_cs)
		arena_root.add_child(m_sb)
		var head_b := Basis(Vector3.UP, atan2(-mp.x, -42.0 - mp.z)) * Basis(Vector3.RIGHT, 0.35)
		head_xforms.append(Transform3D(head_b, mp + Vector3(0.0, 8.45, 0.0)))
	_emit_barrier_multimesh(arena_root, "FloodlightPolesMM", pole_mesh, mat_metal, pole_xforms)
	_emit_barrier_multimesh(arena_root, "FloodlightHeadsMM", lamp_head, mat_light_bulb, head_xforms)

	# Team canopy tents flanking outside bleachers at +/-25.8 m (batched: 2 roof MMs + 1 leg MM!)
	var tent_accent_xforms: Array[Transform3D] = []
	var tent_stripe_xforms: Array[Transform3D] = []
	var tent_leg_xforms: Array[Transform3D] = []
	_collect_paddock_tent(arena_root, Vector3(-25.8, DECK_TOP_Y, -34.0), tent_accent_xforms, tent_leg_xforms)
	_collect_paddock_tent(arena_root, Vector3(-25.8, DECK_TOP_Y, -44.0), tent_stripe_xforms, tent_leg_xforms)
	_collect_paddock_tent(arena_root, Vector3(25.8, DECK_TOP_Y, -34.0), tent_stripe_xforms, tent_leg_xforms)
	_collect_paddock_tent(arena_root, Vector3(25.8, DECK_TOP_Y, -44.0), tent_accent_xforms, tent_leg_xforms)
	var roof_prism := CylinderMesh.new()
	roof_prism.top_radius = 0.05
	roof_prism.bottom_radius = 3.2
	roof_prism.height = 1.35
	roof_prism.radial_segments = 4
	_emit_barrier_multimesh(arena_root, "PaddockTentRoofsAccentMM", roof_prism, mat_accent, tent_accent_xforms)
	_emit_barrier_multimesh(arena_root, "PaddockTentRoofsStripeMM", roof_prism, mat_stripe, tent_stripe_xforms)
	_emit_barrier_multimesh(arena_root, "PaddockTentLegsMM", unit_box, mat_metal, tent_leg_xforms)

	# 3-tier stepped wooden spectator bleachers (batched into 1 MultiMesh!)
	var mat_bleacher := StandardMaterial3D.new()
	mat_bleacher.albedo_color = Color(0.36, 0.28, 0.20)
	mat_bleacher.roughness = 0.88
	var tier_heights: Array[float] = [0.35, 0.75, 1.15]
	var tier_xs: Array[float] = [18.6, 20.0, 21.4]
	var bleacher_xforms: Array[Transform3D] = []
	for side_s in [-1.0, 1.0]:
		for ti in range(3):
			var th: float = tier_heights[ti]
			var tx: float = tier_xs[ti] * float(side_s)
			bleacher_xforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(1.38, th, 72.0)), Vector3(tx, DECK_TOP_Y + th * 0.5, -38.0)))
		var bl_sb := StaticBody3D.new()
		bl_sb.collision_layer = LAYER_OBSTACLES
		bl_sb.collision_mask = 0
		bl_sb.position = Vector3(20.0 * float(side_s), DECK_TOP_Y + 0.65, -38.0)
		var bl_cs := CollisionShape3D.new()
		var bl_sh := BoxShape3D.new()
		bl_sh.size = Vector3(4.2, 1.3, 72.0)
		bl_cs.shape = bl_sh
		bl_sb.add_child(bl_cs)
		arena_root.add_child(bl_sb)
	_emit_barrier_multimesh(arena_root, "BleacherTiersMM", unit_box, mat_bleacher, bleacher_xforms)

	# 6. Lush regional backdrop treeline behind the finish arena (+94..+115 m forward)
	_apply_vis_range_recursive(arena_root, 360.0)
	_spawn_backdrop_treeline(arena_root, catalog_entry, map_id)

	var podium_world_pos: Vector3 = arena_root.transform * podium.position
	var podium_world_fwd: Vector3 = (arena_root.transform.basis * podium.transform.basis.z).normalized()
	var podium_step1_local := Vector3(0.0, DECK_H + 1.15, 0.15)
	var podium_step1_world: Vector3 = arena_root.transform * (podium.transform * podium_step1_local)

	return {
		"center": arch_pos + flat_fwd * 40.0,
		"arch_pos": arch_pos,
		"podium_pos": podium_world_pos,
		"podium_step1_top": podium_step1_world,
		"podium_fwd": podium_world_fwd,
		"fwd": flat_fwd,
		"right": right,
		"apron_y": arch_pos.y + DECK_TOP_Y,
		"length_m": 90.0,
		"width_m": 36.0,
		"barrier_half_w": 17.4,
	}


static func _collect_barrier_wall(
	parent: Node3D,
	p_start: Vector3,
	p_end: Vector3,
	accent_xforms: Array[Transform3D],
	stripe_xforms: Array[Transform3D],
	rail_xforms: Array[Transform3D]
) -> void:
	var delta: Vector3 = p_end - p_start
	var wall_len: float = delta.length()
	if wall_len < 0.5:
		return
	var mid: Vector3 = (p_start + p_end) * 0.5
	var dir: Vector3 = delta / wall_len
	var yaw: float = atan2(dir.x, dir.z)

	const WALL_H: float = 1.10
	const WALL_T: float = 0.55

	# Single collision box covering full wall segment on LAYER_OBSTACLES = 4
	var sb := StaticBody3D.new()
	sb.collision_layer = LAYER_OBSTACLES
	sb.collision_mask = 0
	sb.position = mid + Vector3(0.0, WALL_H * 0.5, 0.0)
	sb.rotation = Vector3(0.0, yaw, 0.0)
	var cs := CollisionShape3D.new()
	var bshape := BoxShape3D.new()
	bshape.size = Vector3(WALL_T, WALL_H, wall_len)
	cs.shape = bshape
	sb.add_child(cs)
	parent.add_child(sb)

	var panel_count: int = maxi(1, int(round(wall_len / 5.0)))
	var panel_len: float = wall_len / float(panel_count)
	var panel_h: float = WALL_H - 0.18
	var panel_basis := Basis(Vector3.UP, yaw).scaled_local(Vector3(WALL_T, panel_h, panel_len - 0.06))
	var rail_basis := Basis(Vector3.UP, yaw).scaled_local(Vector3(WALL_T + 0.10, 0.18, panel_len))

	for i in range(panel_count):
		var frac: float = (float(i) + 0.5) / float(panel_count)
		var p_pos: Vector3 = p_start.lerp(p_end, frac)
		var p_xf := Transform3D(panel_basis, p_pos + Vector3(0.0, panel_h * 0.5, 0.0))
		if (i % 2) == 0:
			accent_xforms.append(p_xf)
		else:
			stripe_xforms.append(p_xf)
		rail_xforms.append(Transform3D(rail_basis, p_pos + Vector3(0.0, WALL_H - 0.09, 0.0)))


static func _emit_barrier_multimesh(
	parent: Node3D,
	node_name: String,
	mesh: Mesh,
	mat: Material,
	xforms: Array[Transform3D]
) -> void:
	if xforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.visibility_range_end = 240.0
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)


static func _add_podium_step(
	parent: Node3D,
	base_pos: Vector3,
	dims: Vector3,
	mat_body: StandardMaterial3D,
	mat_trim: StandardMaterial3D,
	mat_num: StandardMaterial3D,
	rank_num: int,
	add_collider: bool = false,
	num_xforms_out: Array[Transform3D] = []
) -> void:
	var body_mi := MeshInstance3D.new()
	var body_box := BoxMesh.new()
	body_box.size = dims
	body_mi.mesh = body_box
	body_mi.material_override = mat_body
	body_mi.position = base_pos + Vector3(0.0, dims.y * 0.5, 0.0)
	body_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(body_mi)
	if add_collider:
		var sb := StaticBody3D.new()
		sb.collision_layer = LAYER_ROAD | LAYER_OBSTACLES
		sb.collision_mask = 0
		var cs := CollisionShape3D.new()
		var bsh := BoxShape3D.new()
		bsh.size = dims
		cs.shape = bsh
		sb.add_child(cs)
		body_mi.add_child(sb)

	var trim_mi := MeshInstance3D.new()
	var trim_box := BoxMesh.new()
	trim_box.size = Vector3(dims.x + 0.08, 0.14, dims.z + 0.08)
	trim_mi.mesh = trim_box
	trim_mi.material_override = mat_trim
	trim_mi.position = base_pos + Vector3(0.0, dims.y - 0.062, 0.0)
	trim_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(trim_mi)

	# Crisp painted front rank numeral ("1", "2", "3") built from tiny white bars
	var fz: float = base_pos.z + dims.z * 0.5 + 0.02
	var cy: float = base_pos.y + minf(dims.y - 0.30, dims.y * 0.48)
	var cx: float = base_pos.x
	var h: float = 0.36 if rank_num == 1 else (0.30 if rank_num == 2 else 0.24)
	var w: float = h * 0.58
	var t: float = 0.055
	var bars: Array[Array] = []
	if rank_num == 1:
		bars.append([0.0, 0.0, t, h])
		bars.append([-w * 0.22, h * 0.34, w * 0.42, t])
		bars.append([0.0, -h * 0.44, w * 0.72, t])
	elif rank_num == 2:
		bars.append([0.0, h * 0.44, w, t])
		bars.append([w * 0.42, h * 0.22, t, h * 0.46])
		bars.append([0.0, 0.0, w, t])
		bars.append([-w * 0.42, -h * 0.22, t, h * 0.46])
		bars.append([0.0, -h * 0.44, w, t])
	else:
		bars.append([0.0, h * 0.44, w, t])
		bars.append([0.0, 0.0, w * 0.85, t])
		bars.append([0.0, -h * 0.44, w, t])
		bars.append([w * 0.42, 0.0, t, h])

	for bar_v in bars:
		var bar: Array = bar_v as Array
		var b_xf := Transform3D(
			Basis.IDENTITY.scaled(Vector3(float(bar[2]), float(bar[3]), 0.03)),
			Vector3(cx + float(bar[0]), cy + float(bar[1]), fz)
		)
		num_xforms_out.append(b_xf)


static func _collect_paddock_tent(
	parent: Node3D,
	base_pos: Vector3,
	roof_xforms: Array[Transform3D],
	leg_xforms: Array[Transform3D]
) -> void:
	roof_xforms.append(Transform3D(Basis(Vector3.UP, PI * 0.25), base_pos + Vector3(0.0, 3.1, 0.0)))
	var leg_sc := Basis.IDENTITY.scaled(Vector3(0.10, 2.5, 0.10))
	var tent_sb := StaticBody3D.new()
	tent_sb.collision_layer = LAYER_OBSTACLES
	tent_sb.collision_mask = 0
	tent_sb.position = base_pos
	parent.add_child(tent_sb)
	var leg_sh := BoxShape3D.new()
	leg_sh.size = Vector3(0.24, 2.6, 0.24)
	for lx in [-2.05, 2.05]:
		for lz in [-2.05, 2.05]:
			leg_xforms.append(Transform3D(leg_sc, base_pos + Vector3(float(lx), 1.25, float(lz))))
			var l_cs := CollisionShape3D.new()
			l_cs.shape = leg_sh
			l_cs.position = Vector3(float(lx), 1.3, float(lz))
			tent_sb.add_child(l_cs)


static func _spawn_backdrop_treeline(arena_root: Node3D, catalog_entry: Dictionary, map_id: String) -> void:
	var tree_paths: Array = catalog_entry.get("trees_res", []) as Array
	if tree_paths.is_empty():
		return

	var valid_paths: Array[String] = []
	for tp_v in tree_paths:
		var tp: String = String(tp_v)
		if ResourceLoader.exists(tp):
			valid_paths.append(tp)
	if valid_paths.is_empty():
		return

	var rng := RandomNumberGenerator.new()
	rng.seed = absi(map_id.hash()) + 2027

	var xforms_by_path: Dictionary = {}
	for tp in valid_paths:
		xforms_by_path[tp] = []

	const TREE_COUNT: int = 24
	for i in range(TREE_COUNT):
		var frac: float = float(i) / float(TREE_COUNT - 1)
		var lateral: float = lerpf(-38.0, 38.0, frac) + rng.randf_range(-1.6, 1.6)
		var arch_curve: float = absf(frac - 0.5) * 16.0
		var fwd_dist: float = 94.0 + rng.randf_range(0.0, 21.0) - arch_curve
		var sc: float = rng.randf_range(1.35, 1.90)
		var yaw: float = rng.randf_range(0.0, TAU)
		var chosen: String = valid_paths[i % valid_paths.size()]
		var b := Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc, sc))
		(xforms_by_path[chosen] as Array).append(Transform3D(b, Vector3(lateral, -0.5, -fwd_dist)))

	var holder := Node3D.new()
	holder.name = "ArenaBackdropTrees"
	arena_root.add_child(holder)

	var fol_sh := load("res://shaders/foliage_3d_canopy.gdshader") as Shader
	var bark_nrm := load("res://assets/textures/pbr/Rock035/Rock035_1K_NormalGL.png") as Texture2D if ResourceLoader.exists("res://assets/textures/pbr/Rock035/Rock035_1K_NormalGL.png") else null

	for tp in valid_paths:
		var xforms: Array = xforms_by_path[tp] as Array
		if xforms.is_empty():
			continue
		var ps := load(tp) as PackedScene
		if ps == null:
			continue
		var tmp_inst: Node = ps.instantiate()
		var sub_meshes: Array = []
		_collect_submeshes(tmp_inst, Transform3D.IDENTITY, sub_meshes)
		tmp_inst.free()
		for sm_i in range(sub_meshes.size()):
			var sm: Dictionary = sub_meshes[sm_i] as Dictionary
			var raw_mesh: Mesh = sm["mesh"] as Mesh
			var local_xf: Transform3D = sm["xf"] as Transform3D
			var cache_k: String = "%s|%d" % [tp, sm_i]
			var mesh_res: Mesh = null
			if _backdrop_mesh_cache.has(cache_k):
				mesh_res = _backdrop_mesh_cache[cache_k] as Mesh
			else:
				mesh_res = raw_mesh.duplicate() as Mesh if raw_mesh != null else raw_mesh
				if mesh_res != null:
					var ab: AABB = mesh_res.get_aabb()
					var cy: float = maxf(0.6, ab.position.y + ab.size.y * 0.56)
					var crad: float = maxf(0.8, maxf(ab.size.x, maxf(ab.size.y, ab.size.z)) * 0.52)
					for si in range(mesh_res.get_surface_count()):
						var m0: Material = mesh_res.surface_get_material(si)
						if m0 is BaseMaterial3D:
							var bm := m0 as BaseMaterial3D
							var mnm: String = bm.resource_name.to_lower()
							var is_bark: bool = mnm.contains("bark") or mnm.contains("culm") or mnm.contains("stem") or mnm.contains("trunk")
							if is_bark:
								var bdup := bm.duplicate() as BaseMaterial3D
								bdup.roughness = 0.90
								bdup.metallic = 0.0
								if bdup.normal_texture != null:
									bdup.normal_enabled = true
									bdup.normal_scale = 1.15
								elif bark_nrm != null:
									bdup.normal_enabled = true
									bdup.normal_texture = bark_nrm
									bdup.normal_scale = 0.85
								mesh_res.surface_set_material(si, bdup)
							elif fol_sh != null and not is_bark and (mnm.contains("leaves") or mnm.contains("needles") or mnm.contains("fronds") or mnm.contains("blades") or mnm.contains("flora") or bm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED):
								var smat := ShaderMaterial.new()
								smat.shader = fol_sh
								if bm.albedo_texture != null:
									smat.set_shader_parameter("albedo_tex", bm.albedo_texture)
								smat.set_shader_parameter("canopy_center_y", cy)
								smat.set_shader_parameter("canopy_radius", crad)
								mesh_res.surface_set_material(si, smat)
				_backdrop_mesh_cache[cache_k] = mesh_res
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mesh_res
			mm.instance_count = xforms.size()
			for idx in range(xforms.size()):
				mm.set_instance_transform(idx, (xforms[idx] as Transform3D) * local_xf)
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.set_meta("local_xf", local_xf)
			mmi.visibility_range_end = 230.0
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			holder.add_child(mmi)


static func _collect_submeshes(node: Node, parent_xf: Transform3D, out_list: Array) -> void:
	var cur_xf: Transform3D = parent_xf
	if node is Node3D:
		cur_xf = parent_xf * (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		out_list.append({"mesh": (node as MeshInstance3D).mesh, "xf": cur_xf})
	for ch in node.get_children():
		_collect_submeshes(ch, cur_xf, out_list)


static func build_world_perimeter_walls(parent: Node3D, half_b: float) -> void:
	var dist: float = maxf(180.0, half_b - 45.0)
	const WALL_H: float = 2400.0
	const WALL_T: float = 10.0
	var span: float = dist * 2.0 + WALL_T * 2.0

	var holder := Node3D.new()
	holder.name = "WorldPerimeterWalls"
	parent.add_child(holder)

	var defs: Array[Dictionary] = [
		{"name": "Wall_North", "pos": Vector3(0.0, WALL_H * 0.25, -dist), "size": Vector3(span, WALL_H, WALL_T)},
		{"name": "Wall_South", "pos": Vector3(0.0, WALL_H * 0.25, dist), "size": Vector3(span, WALL_H, WALL_T)},
		{"name": "Wall_West", "pos": Vector3(-dist, WALL_H * 0.25, 0.0), "size": Vector3(WALL_T, WALL_H, span)},
		{"name": "Wall_East", "pos": Vector3(dist, WALL_H * 0.25, 0.0), "size": Vector3(WALL_T, WALL_H, span)},
	]
	for d in defs:
		var sb := StaticBody3D.new()
		sb.name = String(d["name"])
		sb.collision_layer = LAYER_OBSTACLES
		sb.collision_mask = 0
		sb.position = d["pos"] as Vector3
		var cs := CollisionShape3D.new()
		var bshape := BoxShape3D.new()
		bshape.size = d["size"] as Vector3
		cs.shape = bshape
		sb.add_child(cs)
		holder.add_child(sb)
