shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// 2026 Forward+ Multi-Layered Road / Dirt / Wet Mud / Puddle PBR Shader for TrackRibbon.
// - Procedural micro-grain normal relief + pebble scatter
// - Edge-wear gravel blending along outer track shoulders with organic FBM breakup
// - Intermittent tire skid marks & deep dual wheel-rut normal shoulders
// - Physically calibrated roughness: 0.75-0.92 DRY (zero plastic shine!), 0.15-0.30 in WET PUDDLES
// - Soft wide-feathered puddle borders (no harsh dark ring outlines!) + animated raindrop ripples

global uniform float weather_wetness;
global uniform float weather_puddle_level;
global uniform float weather_rain_intensity;
global uniform float weather_snow_cover;
global uniform vec3 weather_wind_vec;

uniform sampler2D tex_track_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_track_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_mud_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_mud_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_mud_roughness : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_snow_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_snow_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

uniform vec3 track_tint : source_color = vec3(0.86, 0.74, 0.60);
uniform vec3 mud_tint : source_color = vec3(0.56, 0.44, 0.33);
uniform vec3 gravel_edge_tint : source_color = vec3(0.62, 0.58, 0.52);
uniform vec3 edge_grass_tint : source_color = vec3(0.26, 0.33, 0.17);
uniform vec3 puddle_sky_reflect : source_color = vec3(0.56, 0.68, 0.84);
uniform float uv_tile = 2.8;
uniform int pom_steps = 4;
uniform float pom_height = 0.028;
uniform int detail_level = 1;

varying vec3 v_world_pos;
varying vec3 v_world_normal;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm2(vec2 p) {
	float s = 0.0;
	float a = 0.54;
	for (int i = 0; i < 3; i++) {
		s += a * value_noise(p);
		p = p * 2.04 + vec2(17.1, 31.7);
		a *= 0.50;
	}
	return s;
}

float fbm2_fast(vec2 p) {
	float s = 0.62 * value_noise(p);
	s += 0.38 * value_noise(p * 2.04 + vec2(17.1, 31.7));
	return s;
}

vec2 rain_ripples_layer(vec2 uv_world, float t_speed, float scale) {
	vec2 p = uv_world * scale;
	vec2 cell = floor(p);
	vec2 local = fract(p) - 0.5;
	float h = hash21(cell);
	float h2 = hash21(cell + vec2(19.3, 7.1));
	vec2 drop_center = vec2(h - 0.5, h2 - 0.5) * 0.44;
	float phase = fract(TIME * t_speed + h * 11.37);
	vec2 diff = local - drop_center;
	float dist = length(diff);
	float ring_r = phase * 0.46;
	float wave = sin((dist - ring_r) * 58.0) * exp(-abs(dist - ring_r) * 20.0);
	float env = (1.0 - phase) * (1.0 - phase) * (1.0 - smoothstep(0.12, 0.48, dist));
	return (dist > 0.0005 ? (diff / dist) : vec2(0.0)) * wave * env;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	float road_lat = clamp((UV.x / 1.5) * 2.0 - 1.0, -1.0, 1.0);
	float abs_lat = abs(road_lat);
	// Close-range Parallax Occlusion Mapping (early-outs beyond 22m -> zero wasted GPU taps!)
	vec2 t_uv = UV * uv_tile;
	float cam_d = length(CAMERA_POSITION_WORLD - v_world_pos);
	if (pom_steps > 0 && cam_d < 22.0) {
		float pom_fade = 1.0 - smoothstep(10.0, 22.0, cam_d);
		vec2 v_tan = normalize(VIEW.xy + vec2(1e-4, 1e-4));
		float h_step = 1.0 / float(pom_steps);
		vec2 d_uv = -v_tan * (pom_height * pom_fade * h_step);
		float cur_layer = 0.0;
		float cur_h = value_noise(t_uv * 2.4);
		for (int pi = 0; pi < 12; pi++) {
			if (pi >= pom_steps || cur_layer >= cur_h) {
				break;
			}
			t_uv += d_uv;
			cur_h = value_noise(t_uv * 2.4);
			cur_layer += h_step;
		}
	}

	// Dual bike wheel-rut profile & raised rut shoulder derivative for 3D normal sculpting
	float rut_ld = (road_lat + 0.24) / 0.14;
	float rut_rd = (road_lat - 0.24) / 0.14;
	float rut_l = exp(-(rut_ld * rut_ld));
	float rut_r = exp(-(rut_rd * rut_rd));
	float rut_mask = clamp(rut_l + rut_r, 0.0, 1.0);
	float rut_slope_x = (-2.0 * rut_ld * rut_l - 2.0 * rut_rd * rut_r) * 0.16;
	float cw_d = road_lat / 0.42;
	float center_wear = exp(-(cw_d * cw_d));

	bool use_fast_fbm = (detail_level <= 1 || cam_d > 24.0);
	bool near_grain = cam_d < (detail_level == 0 ? 18.0 : (detail_level == 1 ? 26.0 : 40.0));
	bool near_road_nrm = cam_d < (detail_level == 0 ? 45.0 : (detail_level == 1 ? 65.0 : 120.0));

	// Edge-wear gravel breakup + organic grassy feathered shoulder blend along abs_lat > 0.68
	float edge_noise = (cam_d < 95.0) ? (use_fast_fbm ? fbm2_fast(v_world_pos.xz * 0.34) : fbm2(v_world_pos.xz * 0.34)) : 0.5;
	float gravel_edge = smoothstep(0.50, 0.86, abs_lat + (edge_noise - 0.5) * 0.24);
	float grass_edge = smoothstep(0.68, 1.00, abs_lat + (edge_noise - 0.5) * 0.22);

	// Distance-gated procedural micro-grain normal relief + scattered fine pebbles
	float g_c = near_grain ? value_noise(v_world_pos.xz * 5.2) : 0.5;
	float g_dx = 0.0;
	float g_dz = 0.0;
	float pebble = 0.0;
	if (near_grain) {
		g_dx = value_noise((v_world_pos.xz + vec2(0.09, 0.0)) * 5.2) - g_c;
		g_dz = value_noise((v_world_pos.xz + vec2(0.0, 0.09)) * 5.2) - g_c;
		pebble = smoothstep(0.70, 0.92, value_noise(v_world_pos.xz * 11.5)) * (0.42 + 0.58 * gravel_edge);
	}
	vec3 micro_grain_n = vec3(-g_dx * 0.48 + rut_slope_x, -g_dz * 0.48, 0.0);

	// Intermittent racing-line tire skid marks (subtle dark rubber streaks along braking/corner zones)
	float skid_seg = smoothstep(0.58, 0.78, use_fast_fbm ? fbm2_fast(vec2(UV.y * 0.42, road_lat * 1.4)) : fbm2(vec2(UV.y * 0.42, road_lat * 1.4)));
	float skid_mask = clamp(rut_mask * skid_seg * (0.55 + 0.45 * center_wear), 0.0, 1.0);

	// Base dry road/track albedo & distance-gated tangent normal
	vec3 track_col = texture(tex_track_albedo, t_uv).rgb * track_tint;
	vec3 track_nrm = near_road_nrm ? (texture(tex_track_normal, t_uv).rgb * 2.0 - 1.0) : vec3(0.0, 0.0, 1.0);

	// Gravel edge-wear blend & fine pebble tone breakup
	vec3 gravel_col = track_col * mix(vec3(0.84, 0.82, 0.80), gravel_edge_tint, 0.55) * mix(0.84, 1.14, g_c);
	track_col = mix(track_col, gravel_col, gravel_edge * 0.72);
	track_col = mix(track_col, track_col * 1.16, pebble * 0.30);
	track_col = mix(track_col, edge_grass_tint * mix(0.85, 1.15, edge_noise), grass_edge * 0.42);

	// Rut darkening + subtle braking tire skid marks + clean chroma separation from hillside terrain
	track_col *= mix(1.0, 0.78, rut_mask * 0.58);
	track_col *= mix(1.0, 0.70, skid_mask * 0.46);
	track_col *= mix(0.95, 1.05, g_c);
	track_col = mix(track_col, track_col * 1.12 + vec3(0.03, 0.03, 0.035), smoothstep(0.74, 0.96, abs_lat) * 0.45);

	float wet_global = clamp(weather_wetness, 0.0, 1.0);
	float pud_global = clamp(weather_puddle_level, 0.0, 1.0);
	float rain_global = clamp(weather_rain_intensity, 0.0, 1.0);
	float snow_global = clamp(weather_snow_cover, 0.0, 1.0);

	// Strictly matte dry roughness: 0.75-0.92 (zero plastic shine!) + crevice Ambient Occlusion
	float dry_rough = clamp(mix(mix(0.88, 0.76, rut_mask * 0.7 + skid_mask * 0.3), 0.92, gravel_edge), 0.75, 0.92);
	float rut_ao = mix(1.0, 0.72, rut_mask * 0.68 + pebble * 0.25);

	if (wet_global < 0.01 && pud_global < 0.01 && snow_global < 0.01) {
		ALBEDO = track_col;
		NORMAL_MAP = normalize(track_nrm + micro_grain_n) * 0.5 + 0.5;
		NORMAL_MAP_DEPTH = 0.84;
		ROUGHNESS = dry_rough;
		SPECULAR = 0.24;
		AO = rut_ao;
		CLEARCOAT = 0.0;
	} else {
		vec3 mud_col = texture(tex_mud_albedo, t_uv * 0.9).rgb * mud_tint;
		vec3 mud_nrm = texture(tex_mud_normal, t_uv * 0.9).rgb * 2.0 - 1.0;
		float mud_rough_tex = texture(tex_mud_roughness, t_uv * 0.9).r;

		// Organic domain-warped FBM drainage depressions (smooth wide transitions — zero hard rings!)
		vec2 warp = vec2(
			use_fast_fbm ? fbm2_fast(v_world_pos.xz * 0.085 + vec2(3.1, 7.4)) : fbm2(v_world_pos.xz * 0.085 + vec2(3.1, 7.4)),
			use_fast_fbm ? fbm2_fast(v_world_pos.xz * 0.085 + vec2(11.7, 2.3)) : fbm2(v_world_pos.xz * 0.085 + vec2(11.7, 2.3))
		) - 0.5;
		vec2 warped_xz = v_world_pos.xz + warp * 5.0;
		float p_noise = use_fast_fbm ? fbm2_fast(warped_xz * 0.19) : fbm2(warped_xz * 0.19);
		float micro_noise = use_fast_fbm ? value_noise(warped_xz * 0.65) : fbm2(warped_xz * 0.65);
		float crown_d = road_lat / 0.12;
		float crown_drop = exp(-(crown_d * crown_d)) * 0.16;
		float basin = p_noise * 0.72 + micro_noise * 0.20 + rut_mask * 0.18 - crown_drop - abs_lat * 0.24;
		float crevice_mask = clamp(rut_mask * 0.55 + smoothstep(0.42, 0.76, basin) * 0.65, 0.0, 1.0);

		// Wide smooth puddle feather (0.36 ramp) eliminates dark outline rings around puddles!
		float puddle_edge = mix(0.88, 0.44, pud_global);
		float puddle_mask = smoothstep(puddle_edge, puddle_edge + 0.36, basin)
			* smoothstep(0.01, 0.14, pud_global)
			* (1.0 - smoothstep(0.44, 0.88, abs_lat))
			* smoothstep(0.55, 0.86, v_world_normal.y);

		float mud_mask = clamp(max(wet_global * (0.42 + 0.58 * center_wear), puddle_mask * 1.05)
			* smoothstep(0.14, 0.62, basin + 0.24), 0.0, 1.0);

		// Crevice-weighted albedo darkening in wet mud & low ruts
		vec3 wet_mud_col = mud_col * mix(0.88, 0.54, clamp(wet_global * 0.65 + crevice_mask * 0.35, 0.0, 1.0));
		vec3 surface_col = mix(track_col, wet_mud_col, mud_mask);
		float eff_wet = clamp(max(wet_global * 0.76, mud_mask * 0.84), 0.0, 1.0);
		surface_col *= mix(1.0, 0.72, eff_wet);

		// Soft Fresnel grazing sky reflection + downhill dual-phase rainwater flow map in puddles
		vec3 refl_d = reflect(-normalize(VIEW), normalize(NORMAL));
		vec3 sky_grad_refl = mix(puddle_sky_reflect * 0.72, puddle_sky_reflect * 1.18, clamp(refl_d.y * 0.8 + 0.3, 0.0, 1.0));
		float f1 = max(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 1e-4);
		float fres = f1 * f1 * f1;
		vec3 puddle_col = mix(surface_col * 0.76, sky_grad_refl, clamp(0.16 + fres * 0.56, 0.0, 0.68));
		surface_col = mix(surface_col, puddle_col, puddle_mask * 0.88);

		vec3 soil_n = normalize(mix(track_nrm, mud_nrm, mud_mask) + micro_grain_n * (1.0 - mud_mask * 0.42));
		vec3 water_n = vec3(0.0, 0.0, 1.0);
		if (puddle_mask > 0.01 && cam_d < 45.0) {
			vec2 wind_dir = length(weather_wind_vec.xz) > 0.01 ? normalize(weather_wind_vec.xz) : vec2(1.0, 0.2);
			// Dual-phase downhill rainwater flow advection
			float fl_p0 = fract(TIME * 0.28);
			float fl_p1 = fract(TIME * 0.28 + 0.5);
			float fl_w = abs(fl_p0 * 2.0 - 1.0);
			vec2 flow_uv0 = v_world_pos.xz + vec2(0.0, fl_p0 * 0.45) + wind_dir * TIME * 0.04;
			vec2 flow_uv1 = v_world_pos.xz + vec2(0.0, fl_p1 * 0.45) + wind_dir * TIME * 0.04;
			vec2 ripple_uv = mix(flow_uv0, flow_uv1, fl_w);
			vec2 rip = rain_ripples_layer(ripple_uv, 1.35, 1.65);
			if (detail_level >= 2) {
				rip += rain_ripples_layer(ripple_uv + vec2(3.7, 9.2), 1.62, 2.55) * 0.72;
			}
			rip *= (0.10 + rain_global * 0.55);
			float wind_shimmer = sin(v_world_pos.x * 6.0 + TIME * 2.8) * cos(v_world_pos.z * 5.2 - TIME * 2.1) * 0.024;
			water_n = normalize(vec3(rip.x + wind_shimmer, rip.y - wind_shimmer * 0.7, 1.0));
		}
		vec3 final_n = normalize(mix(soil_n, water_n, puddle_mask));

		// Physically calibrated roughness: 0.75-0.92 dry, 0.08-0.20 in wet puddles (Ref Photo 1)!
		float wet_mud_rough = clamp(mix(mud_rough_tex, 0.19, eff_wet * (0.55 + 0.45 * crevice_mask)), 0.18, 0.52);
		float puddle_rough = mix(0.16, 0.045, clamp(puddle_mask * 1.2, 0.0, 1.0));
		float final_rough = mix(dry_rough, wet_mud_rough, mud_mask);
		final_rough = mix(final_rough, puddle_rough, puddle_mask);

		float final_spec = mix(0.28, 0.68, eff_wet);
		final_spec = mix(final_spec, 0.94, puddle_mask);

		float snow_w = 0.0;
		vec3 snow_col = surface_col;
		vec3 snow_nrm = final_n;
		if (snow_global > 0.01) {
			float snow_shoulder = smoothstep(0.30, 0.74, abs_lat);
			// Keep dark packed dirt / grey slush visible inside wheel ruts for clear trail reading!
			snow_w = clamp(snow_global * (0.48 + 0.58 * snow_shoulder) * (0.65 + 0.35 * p_noise) * (1.0 - puddle_mask * 0.85) * (1.0 - rut_mask * 0.42), 0.0, 1.0);
			snow_col = texture(tex_snow_albedo, t_uv * 1.1).rgb * vec3(0.74, 0.79, 0.87);
			snow_nrm = texture(tex_snow_normal, t_uv * 1.1).rgb * 2.0 - 1.0;
		}

		ALBEDO = mix(surface_col, snow_col, snow_w);
		NORMAL_MAP = normalize(mix(final_n, snow_nrm, snow_w)) * 0.5 + 0.5;
		NORMAL_MAP_DEPTH = mix(0.88, 0.48, snow_w);
		ROUGHNESS = clamp(mix(final_rough, 0.50, snow_w), 0.08, 0.92);
		SPECULAR = mix(final_spec, 0.42, snow_w);
		AO = mix(rut_ao, 1.0, max(snow_w, puddle_mask * 0.65));
		CLEARCOAT = clamp(max(eff_wet * crevice_mask * 0.36, puddle_mask * 0.92), 0.0, 1.0) * (1.0 - snow_w);
		CLEARCOAT_ROUGHNESS = mix(0.18, 0.05, puddle_mask);
	}
}
