shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// 2026 Forward+ Dual-Splat Multi-Layered PBR Terrain Shader V4 for Downhill Racing 2027.
// - Full triplanar rock ALBEDO & NORMAL projection on slopes steeper than 35 deg (zero stretching!)
// - Lush alpine grass blended with dry straw patches transitioning crisply into exposed rock (>35 deg)
// - Multi-octave mud/dirt rut relief & low-crevice wetness darkening/roughness mask
// - Soft-feathered puddles w/ rain ripples & dynamic global snow accumulation

global uniform float weather_wetness;
global uniform float weather_puddle_level;
global uniform float weather_rain_intensity;
global uniform float weather_snow_cover;

uniform sampler2D splatmap_1 : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D splatmap_2 : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D macro_albedo : source_color, filter_linear_mipmap, repeat_disable;

uniform sampler2D tex_track_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_forest_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_meadow_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_snow_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_signature_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_mud_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

uniform sampler2D tex_rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_meadow_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_snow_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_mud_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

uniform float tile_scale : hint_range(8.0, 96.0) = 38.0;
uniform float cliff_triplanar_scale = 0.048;
uniform float macro_blend : hint_range(0.0, 1.0) = 0.24;
uniform float shoreline_y = 14.2;
uniform vec3 mud_tint : source_color = vec3(0.54, 0.43, 0.33);
uniform vec3 dry_straw_color : source_color = vec3(0.64, 0.56, 0.34);
uniform int pom_steps = 0;
uniform int detail_level = 1;

varying vec3 v_world_pos;
varying vec3 v_world_normal;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
	           mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm2(vec2 p) {
	float v = 0.0;
	float a = 0.62;
	for (int i = 0; i < 2; i++) {
		v += a * vnoise(p);
		p = p * 2.07 + vec2(17.3, 9.1);
		a *= 0.42;
	}
	return v;
}

vec3 sample_triplanar_rock(vec3 wp, vec3 wn) {
	vec3 bw = max(abs(wn), vec3(1e-4));
	bw = pow(bw, vec3(4.0));
	bw /= max(0.001, bw.x + bw.y + bw.z);
	vec3 rx = texture(tex_rock_albedo, wp.zy * cliff_triplanar_scale).rgb;
	vec3 ry = texture(tex_rock_albedo, wp.xz * cliff_triplanar_scale).rgb;
	vec3 rz = texture(tex_rock_albedo, wp.xy * cliff_triplanar_scale).rgb;
	return rx * bw.x + ry * bw.y + rz * bw.z;
}

// Whiteout triplanar normal blend returning normalized world-space normal
vec3 sample_triplanar_rock_normal(vec3 wp, vec3 wn, float strength) {
	vec3 bw = max(abs(wn), vec3(1e-4));
	bw = pow(bw, vec3(4.0));
	bw /= max(0.001, bw.x + bw.y + bw.z);

	vec3 nx_t = texture(tex_rock_normal, wp.zy * cliff_triplanar_scale).rgb * 2.0 - 1.0;
	vec3 ny_t = texture(tex_rock_normal, wp.xz * cliff_triplanar_scale).rgb * 2.0 - 1.0;
	vec3 nz_t = texture(tex_rock_normal, wp.xy * cliff_triplanar_scale).rgb * 2.0 - 1.0;
	nx_t.xy *= strength;
	ny_t.xy *= strength;
	nz_t.xy *= strength;

	vec3 n_x = vec3(nx_t.z * sign(wn.x), nx_t.y, nx_t.x);
	vec3 n_y = vec3(ny_t.x, ny_t.z * sign(wn.y), ny_t.y);
	vec3 n_z = vec3(nz_t.x, nz_t.y, nz_t.z * sign(wn.z));

	return normalize(wn + (n_x * bw.x + n_y * bw.y + n_z * bw.z) * 0.72);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec4 s1 = texture(splatmap_1, UV);
	vec4 s2 = texture(splatmap_2, UV);
	float w_sum = max(0.001, s1.r + s1.g + s1.b + s1.a);
	s1 /= w_sum;

	vec2 tiled_uv = UV * tile_scale;
	vec3 wn = normalize(v_world_normal);
	float cam_d = length(CAMERA_POSITION_WORLD - v_world_pos);
	if (pom_steps > 0 && cam_d < 24.0) {
		float pf = 1.0 - smoothstep(10.0, 24.0, cam_d);
		vec2 vt = normalize(VIEW.xy + vec2(1e-4, 1e-4));
		float hs = 1.0 / float(pom_steps);
		vec2 duv = -vt * (0.016 * pf * hs);
		float cl = 0.0;
		float ch = vnoise(tiled_uv * 2.2);
		for (int pi = 0; pi < 10; pi++) {
			if (pi >= pom_steps || cl >= ch) {
				break;
			}
			tiled_uv += duv;
			ch = vnoise(tiled_uv * 2.2);
			cl += hs;
		}
	}

	// Slopes steeper than ~35 deg (cos(35 deg) = 0.819) transition to triplanar exposed rock
	float rock_slope_mask = smoothstep(0.84, 0.75, wn.y);
	float cliff_fac = clamp(max(rock_slope_mask, 1.0 - smoothstep(0.58, 0.82, wn.y)), 0.0, 1.0);
	float slope_stretch = 1.0 - smoothstep(0.72, 0.92, wn.y);
	bool near_micro = cam_d < (detail_level == 0 ? 34.0 : (detail_level == 1 ? 52.0 : 80.0));
	bool near_nrm = cam_d < (detail_level == 0 ? 46.0 : (detail_level == 1 ? 60.0 : 120.0));
	bool near_mid = cam_d < (detail_level == 0 ? 95.0 : (detail_level == 1 ? 135.0 : 260.0));
	bool shore_zone = (v_world_pos.y > shoreline_y - 0.5 && v_world_pos.y < shoreline_y + 3.2);

	vec3 c_track = vec3(0.36, 0.28, 0.20);
	if (s1.r > 0.01) {
		c_track = texture(tex_track_albedo, tiled_uv).rgb;
	}
	vec3 c_rock_uv = vec3(0.40, 0.40, 0.39);
	// Skip duplicate UV rock fetch when steep triplanar rock fully dominates!
	if ((cliff_fac < 0.88 && s1.g > 0.01) || (s1.r > 0.01 && near_micro) || shore_zone) {
		c_rock_uv = texture(tex_rock_albedo, tiled_uv).rgb;
	}
	vec3 c_rock_tri = c_rock_uv;
	if (cliff_fac > 0.02 || s1.g > 0.08) {
		c_rock_tri = sample_triplanar_rock(v_world_pos, wn);
	}
	vec3 c_rock = mix(c_rock_uv, c_rock_tri, max(cliff_fac, 0.55 * smoothstep(0.92, 0.76, wn.y)));

	// Distance-LOD organic variation (saves 24+ procedural hash21 ops/px on distant mountains!)
	float micro_n = near_micro ? vnoise(v_world_pos.xz * 2.8) : 0.5;
	float mid_n = near_mid ? fbm2(v_world_pos.xz * 0.22) : 0.5;
	float straw_patch = (near_mid && s1.a > 0.02) ? smoothstep(0.50, 0.78, fbm2(v_world_pos.xz * 0.075 + vec2(4.2, 8.7))) : 0.0;
	float pebble_n = (near_micro && s1.r > 0.01) ? smoothstep(0.72, 0.92, vnoise(v_world_pos.xz * 7.5)) : 0.0;

	vec3 c_forest = vec3(0.20, 0.28, 0.16);
	if (s1.b > 0.01) {
		c_forest = texture(tex_forest_albedo, mix(tiled_uv, v_world_pos.xz * 0.14, slope_stretch * 0.70)).rgb * mix(0.88, 1.12, mid_n);
	}
	vec3 c_meadow = vec3(0.28, 0.36, 0.18);
	if (s1.a > 0.01) {
		vec3 c_meadow_raw = texture(tex_meadow_albedo, mix(tiled_uv, v_world_pos.xz * 0.16, slope_stretch * 0.70)).rgb;
		vec3 c_lush_grass = c_meadow_raw * mix(0.88, 1.14, micro_n * 0.5 + mid_n * 0.5);
		c_meadow = mix(c_lush_grass, mix(c_meadow_raw, dry_straw_color, 0.62), straw_patch * 0.58);
	}

	float wet_g = clamp(weather_wetness, 0.0, 1.0);
	float pud_g = clamp(weather_puddle_level, 0.0, 1.0);
	float snow_g = clamp(weather_snow_cover, 0.0, 1.0);
	float rain_g = clamp(weather_rain_intensity, 0.0, 1.0);

	vec3 c_snow = vec3(0.75, 0.80, 0.88);
	if (s2.r > 0.01 || snow_g > 0.01) {
		c_snow = texture(tex_snow_albedo, tiled_uv).rgb * vec3(0.75, 0.80, 0.88) * mix(0.86, 1.02, mid_n);
	}
	vec3 c_sig = vec3(0.0);
	if (s2.g > 0.01) {
		c_sig = texture(tex_signature_albedo, tiled_uv).rgb;
	}
	vec3 c_mud = c_track;
	if (wet_g > 0.01 || (v_world_pos.y > shoreline_y - 0.5 && v_world_pos.y < shoreline_y + 3.2)) {
		c_mud = texture(tex_mud_albedo, tiled_uv * 1.15).rgb * mud_tint;
	}

	// Blend small pebble scatter on dirt/forest/mud edges
	c_track = mix(c_track, c_rock_uv * 0.88, pebble_n * 0.24);

	vec3 base_col = c_track * s1.r + c_rock * s1.g + c_forest * s1.b + c_meadow * s1.a;
	base_col = mix(base_col, c_sig, clamp(s2.g, 0.0, 1.0));
	// Exposed triplanar rock on all slopes steeper than 35 deg (eliminates green vertical cliff stretch!)
	base_col = mix(base_col, c_rock_tri, rock_slope_mask * 0.82);

	vec3 mac = texture(macro_albedo, UV).rgb;
	base_col = mix(base_col, mac, macro_blend * (1.0 - rock_slope_mask * 0.65));
	// Per-element color separation: temper broad terrain saturation so road, bike & props pop crisply!
	float t_luma = dot(base_col, vec3(0.299, 0.587, 0.114));
	base_col = mix(vec3(t_luma), base_col, 0.86) * 0.96;

	// Procedural rut & crevice mask for mud wetness accumulation (only compute when weather is active or near!)
	float mud_noise = (near_mid || wet_g > 0.01 || pud_g > 0.01 || snow_g > 0.01) ? fbm2(v_world_pos.xz * 0.11) : 0.5;
	float crevice_mask = 1.0 - smoothstep(0.28, 0.62, mud_noise);
	float mud_w = 0.0;
	float puddle_w = 0.0;
	if (wet_g > 0.01) {
		float slope_gentle = smoothstep(0.68, 0.89, wn.y);
		mud_w = clamp(wet_g * (s1.r * 0.95 + s1.b * 0.72 + s1.a * 0.38) * slope_gentle * (0.42 + 0.78 * mud_noise + crevice_mask * 0.32), 0.0, 1.0);
		base_col = mix(base_col, c_mud * mix(0.76, 0.56, crevice_mask), mud_w);
	}
	if (pud_g > 0.01) {
		float flat_mask = smoothstep(0.95, 0.99, wn.y);
		float pud_thresh = mix(0.92, 0.50, pud_g);
		puddle_w = smoothstep(pud_thresh, pud_thresh + 0.24, mud_noise) * flat_mask * smoothstep(0.02, 0.14, pud_g) * (1.0 - s1.g * 0.88) * (1.0 - s1.a * 0.80);
	}
	float wet_crevice = wet_g * crevice_mask;
	base_col *= mix(1.0, 0.58, clamp(wet_g * 0.65 + wet_crevice * 0.35, 0.0, 1.0));
	base_col = mix(base_col, base_col * 0.62, puddle_w);

	// Damp shoreline pebble transition band
	float shore_mask = 0.0;
	if (v_world_pos.y > shoreline_y - 0.5 && v_world_pos.y < shoreline_y + 3.2) {
		float shore_n = vnoise(v_world_pos.xz * 0.18) * 0.65 + vnoise(v_world_pos.xz * 0.65) * 0.35;
		float sy = v_world_pos.y + (shore_n - 0.5) * 0.55;
		float shore_in = smoothstep(shoreline_y - 0.5, shoreline_y + 0.12, sy);
		float shore_out = 1.0 - smoothstep(shoreline_y + 0.55, shoreline_y + 3.2, sy);
		shore_mask = clamp(shore_in * shore_out * (0.72 + 0.28 * shore_n), 0.0, 1.0);
		vec3 shore_col = mix(c_rock_uv * 0.76, c_mud * 0.84, 0.32);
		base_col = mix(base_col, shore_col, shore_mask * 0.72);
		base_col *= mix(1.0, 0.80, shore_mask);
	}

	// Permanent geographic snow + dynamic weather snow accumulation on upward-facing faces
	float dyn_snow = snow_g * smoothstep(0.45, 0.80, wn.y) * (0.70 + 0.30 * mud_noise);
	float snow_w = clamp(max(s2.r, dyn_snow), 0.0, 1.0) * (1.0 - puddle_w * 0.75);
	ALBEDO = mix(base_col, c_snow, snow_w);

	// Distance-gated tangent-space detail normals (skip unused normal map fetches!)
	vec3 detail_n = vec3(0.0, 0.0, 1.0);
	if (near_nrm) {
		float rock_n_w = max(s1.g, rock_slope_mask * 0.55);
		vec3 n_meadow = (rock_n_w < 0.96) ? (texture(tex_meadow_normal, tiled_uv).rgb * 2.0 - 1.0) : vec3(0.0, 0.0, 1.0);
		vec3 n_rock = (rock_n_w > 0.04 || shore_mask > 0.01) ? (texture(tex_rock_normal, tiled_uv).rgb * 2.0 - 1.0) : n_meadow;
		detail_n = mix(n_meadow, n_rock, rock_n_w);
		if (mud_w > 0.01) {
			vec3 n_mud = texture(tex_mud_normal, tiled_uv * 1.15).rgb * 2.0 - 1.0;
			detail_n = mix(detail_n, n_mud, mud_w);
		}
		if (shore_mask > 0.01) {
			detail_n = normalize(mix(detail_n, n_rock, shore_mask * 0.48));
		}
		if (detail_level >= 1 && cam_d < (detail_level == 1 ? 42.0 : 75.0)) {
			float eps_mb = 0.20;
			float h_cx = vnoise((v_world_pos.xz + vec2(eps_mb, 0.0)) * 3.0) - vnoise((v_world_pos.xz - vec2(eps_mb, 0.0)) * 3.0);
			float h_cz = vnoise((v_world_pos.xz + vec2(0.0, eps_mb)) * 3.0) - vnoise((v_world_pos.xz - vec2(0.0, eps_mb)) * 3.0);
			detail_n = normalize(detail_n + vec3(-h_cx * 0.26, -h_cz * 0.26, 0.0));
		}
		if (puddle_w > 0.01) {
			float rip = sin(v_world_pos.x * 5.0 + TIME * 4.5) * cos(v_world_pos.z * 5.5 - TIME * 3.8) * (0.04 + rain_g * 0.08);
			vec3 water_n = normalize(vec3(rip, -rip * 0.8, 1.0));
			detail_n = normalize(mix(detail_n, water_n, puddle_w));
		}
		if (snow_w > 0.01) {
			vec3 n_snow = texture(tex_snow_normal, tiled_uv).rgb * 2.0 - 1.0;
			detail_n = normalize(mix(detail_n, n_snow, snow_w));
		}
	}
	NORMAL_MAP = detail_n * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = near_nrm ? mix(mix(0.76, 0.35, rock_slope_mask * (1.0 - snow_w)), 1.05, snow_w) : 0.0;

	// Apply true triplanar rock normals in view space on steep rock cliffs (>35 deg), distance-gated
	if (rock_slope_mask > 0.04 && snow_w < 0.85 && cam_d < (detail_level == 0 ? 75.0 : (detail_level == 1 ? 92.0 : 155.0))) {
		vec3 tri_wn = sample_triplanar_rock_normal(v_world_pos, wn, 0.92);
		vec3 tri_vn = normalize((VIEW_MATRIX * vec4(tri_wn, 0.0)).xyz);
		NORMAL = normalize(mix(NORMAL, tri_vn, rock_slope_mask * 0.85 * (1.0 - snow_w)));
	}

	float dry_rough = s1.g * 0.85 + s1.a * 0.90 + s1.b * 0.92 + s1.r * 0.88;
	dry_rough = mix(dry_rough, 0.84, rock_slope_mask);
	float wet_crevice_r = mix(dry_rough, 0.28, mud_w * crevice_mask);
	float base_rough = mix(wet_crevice_r, 0.44, mud_w * (1.0 - crevice_mask) * 0.65);
	base_rough = mix(base_rough, 0.50, shore_mask * 0.80);
	base_rough = mix(base_rough, 0.20, puddle_w);
	base_rough = mix(base_rough, 0.70, snow_w);

	ROUGHNESS = clamp(base_rough, 0.16, 0.94);
	AO = clamp(mix(0.66, 1.0, (1.0 - crevice_mask * 0.40) * mix(0.84, 1.0, wn.y)), 0.62, 1.0);
	float base_spec = mix(0.22, 0.38, max(wet_crevice * 0.8, mud_w));
	base_spec = mix(base_spec, 0.42, shore_mask * 0.55);
	SPECULAR = mix(base_spec, 0.68, puddle_w);
	CLEARCOAT = clamp(max(mud_w * crevice_mask * 0.18, puddle_w * 0.58), 0.0, 1.0) * (1.0 - snow_w);
	CLEARCOAT_ROUGHNESS = mix(0.32, 0.14, puddle_w);
}
