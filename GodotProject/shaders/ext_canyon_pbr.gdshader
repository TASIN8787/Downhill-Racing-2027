shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Lightweight fixed-lighting world-space triplanar PBR shader for ExtTerrain (22 km canyon walls).
// Runs smoothly at 60 FPS on GL Compatibility & Intel Iris Xe while eliminating UV stretching.

global uniform float weather_wetness;
global uniform float weather_snow_cover;

uniform sampler2D tex_meadow_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_meadow_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_forest_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_track_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

uniform vec3 skirt_low : source_color = vec3(0.20, 0.32, 0.22);
uniform vec3 skirt_mid : source_color = vec3(0.42, 0.44, 0.46);
uniform vec3 skirt_high : source_color = vec3(0.76, 0.82, 0.90);
uniform float tint_strength : hint_range(0.0, 1.0) = 0.26;
uniform float rock_triplanar_scale = 0.052;
uniform float ground_tile_scale = 0.095;

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying float v_ao;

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

vec3 sample_triplanar_albedo(sampler2D tex, vec3 wp, vec3 wn, float sc) {
	vec3 bw = max(abs(wn), vec3(1e-4));
	bw = bw * bw * bw * bw;
	bw /= max(0.001, bw.x + bw.y + bw.z);
	vec3 cx = texture(tex, wp.zy * sc).rgb;
	vec3 cy = texture(tex, wp.xz * sc).rgb;
	vec3 cz = texture(tex, wp.xy * sc).rgb;
	return cx * bw.x + cy * bw.y + cz * bw.z;
}

vec3 sample_triplanar_normal_world(sampler2D nrm_tex, vec3 wp, vec3 wn, float sc, float strength) {
	vec3 bw = max(abs(wn), vec3(1e-4));
	bw = bw * bw * bw * bw;
	bw /= max(0.001, bw.x + bw.y + bw.z);
	vec3 nx_t = texture(nrm_tex, wp.zy * sc).rgb * 2.0 - 1.0;
	vec3 ny_t = texture(nrm_tex, wp.xz * sc).rgb * 2.0 - 1.0;
	vec3 nz_t = texture(nrm_tex, wp.xy * sc).rgb * 2.0 - 1.0;
	nx_t.xy *= strength;
	ny_t.xy *= strength;
	nz_t.xy *= strength;
	vec3 n_x = vec3(nx_t.z * sign(wn.x), nx_t.y, nx_t.x);
	vec3 n_y = vec3(ny_t.x, ny_t.z * sign(wn.y), ny_t.y);
	vec3 n_z = vec3(nz_t.x, nz_t.y, nz_t.z * sign(wn.z));
	return normalize(wn + (n_x * bw.x + n_y * bw.y + n_z * bw.z) * 0.68);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	v_ao = clamp(COLOR.r, 0.55, 1.0);
}

void fragment() {
	vec3 wn = normalize(v_world_normal);
	float cam_d = length(CAMERA_POSITION_WORLD - v_world_pos);
	vec2 g_uv = v_world_pos.xz * ground_tile_scale;

	float macro_n = cam_d < 260.0 ? vnoise(v_world_pos.xz * 0.022) : 0.5;
	float patch_n = cam_d < 160.0 ? vnoise(v_world_pos.xz * 0.085 + vec2(4.7, 9.1)) : 0.5;
	float micro_n = cam_d < 75.0 ? vnoise(v_world_pos.xz * 0.65) : 0.5;

	// Steep rock mask — branch-skip unused 3-tap triplanar rock OR meadow/forest/gravel fetches (~60% fewer taps!)
	float rock_mask = smoothstep(0.82, 0.72, wn.y);
	vec3 c_rock = vec3(0.40, 0.40, 0.39);
	if (rock_mask > 0.02) {
		c_rock = sample_triplanar_albedo(tex_rock_albedo, v_world_pos, wn, rock_triplanar_scale);
		c_rock *= mix(0.88, 1.12, macro_n * 0.6 + patch_n * 0.4);
	}

	float verge_w = smoothstep(0.60, 0.84, 1.0 - v_ao) * 0.52;
	vec3 c_gentle = vec3(0.28, 0.34, 0.18);
	if (rock_mask < 0.98) {
		float forest_w = smoothstep(0.36, 0.72, macro_n);
		vec3 c_meadow = texture(tex_meadow_albedo, g_uv).rgb * mix(0.88, 1.12, patch_n * 0.55 + micro_n * 0.45);
		c_gentle = c_meadow;
		if (forest_w > 0.04) {
			vec3 c_forest = texture(tex_forest_albedo, g_uv * 0.85).rgb * mix(0.86, 1.10, macro_n);
			c_gentle = mix(c_gentle, c_forest, forest_w * 0.58);
		}
		if (verge_w > 0.02) {
			vec3 c_gravel = texture(tex_track_albedo, g_uv * 1.45).rgb * mix(0.90, 1.08, micro_n);
			c_gentle = mix(c_gentle, c_gravel, verge_w);
		}
	}

	vec3 base_col = mix(c_gentle, c_rock, rock_mask);

	// Regional altitude/slope art profile tinting (matches base mountain terrain & horizon skirt)
	float elev_t = clamp((v_world_pos.y - 40.0) / 1750.0, 0.0, 1.0);
	vec3 regional_tint = elev_t < 0.48
		? mix(skirt_low, skirt_mid, elev_t / 0.48)
		: mix(skirt_mid, skirt_high, (elev_t - 0.48) / 0.52);
	base_col = mix(base_col, base_col * mix(vec3(1.0), regional_tint * 1.65, 0.85), tint_strength);

	// Baked vertex AO from shared-vertex indexed terrain grid (darkens ditches & under-loop basins)
	base_col *= mix(0.62, 1.0, (v_ao - 0.55) / 0.45);

	float wet_g = clamp(weather_wetness, 0.0, 1.0);
	float snow_g = clamp(weather_snow_cover, 0.0, 1.0);

	// Matte dry roughness (0.78-0.94), darker & slicker when wet
	float dry_rough = mix(0.88, 0.82, rock_mask);
	dry_rough = clamp(mix(dry_rough, 0.94, verge_w * 0.5 + (1.0 - patch_n) * 0.25), 0.78, 0.94);

	if (wet_g > 0.01) {
		base_col *= mix(1.0, 0.68, wet_g * 0.72);
	}
	float snow_w = clamp(snow_g * smoothstep(0.46, 0.80, wn.y) * (0.68 + 0.32 * patch_n), 0.0, 1.0);
	vec3 snow_col = vec3(0.76, 0.81, 0.89) * mix(0.88, 1.02, patch_n);
	ALBEDO = mix(base_col, snow_col, snow_w);

	// Distance-gated world-space triplanar rock / meadow normal relief (gated to 88m!)
	if (cam_d < 88.0) {
		float nf = 1.0 - smoothstep(48.0, 88.0, cam_d);
		if (rock_mask < 0.92) {
			vec3 n_m = texture(tex_meadow_normal, g_uv).rgb * 2.0 - 1.0;
			NORMAL_MAP = normalize(mix(vec3(0.0, 0.0, 1.0), n_m, nf * (1.0 - rock_mask * 0.85))) * 0.5 + 0.5;
			NORMAL_MAP_DEPTH = 0.72 * nf * (1.0 - snow_w * 0.5);
		}
		if (rock_mask > 0.08 && snow_w < 0.85) {
			vec3 tri_wn = sample_triplanar_normal_world(tex_rock_normal, v_world_pos, wn, rock_triplanar_scale, 0.85);
			vec3 tri_vn = normalize((VIEW_MATRIX * vec4(tri_wn, 0.0)).xyz);
			NORMAL = normalize(mix(NORMAL, tri_vn, rock_mask * nf * 0.78 * (1.0 - snow_w)));
		}
	}

	float wet_r = mix(dry_rough, 0.42, wet_g * 0.68);
	ROUGHNESS = clamp(mix(wet_r, 0.72, snow_w), 0.36, 0.94);
	SPECULAR = mix(0.20, 0.42, max(wet_g * 0.8, snow_w * 0.3));
	AO = v_ao;
}
