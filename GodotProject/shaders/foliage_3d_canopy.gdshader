shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// 2026 Forward+ 3D Volumetric Canopy Foliage Shader for Downhill Racing 2027.
// - Crisp ALPHA_SCISSOR sorting & shadow casting (0.38 threshold)
// - Two-tier vertex wind sway: macro crown sway + high-frequency leaf flutter
// - Spherical canopy normals + deep internal crown AO
// - Warm sunlit subsurface scattering (BACKLIGHT translucency when facing sun)
// - Dynamic weather wetness & snow dusting

global uniform vec3 weather_wind_vec;
global uniform float weather_snow_cover;
global uniform float weather_wetness;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float canopy_center_y = 3.0;
uniform float canopy_radius = 3.5;
uniform float normal_sphere_blend : hint_range(0.0, 1.0) = 0.68;
uniform float roughness_val : hint_range(0.2, 1.0) = 0.78;
uniform vec3 backlight_tint : source_color = vec3(0.48, 0.62, 0.24);
uniform float sss_strength : hint_range(0.0, 2.0) = 0.85;
uniform float wind_strength = 0.14;

varying float v_canopy_ao;
varying float v_up_dot;
varying float v_edge_light;

void vertex() {
	float h_fac = clamp(VERTEX.y / max(canopy_center_y, 0.5), 0.0, 1.8);
	vec3 inst_pos = MODEL_MATRIX[3].xyz;
	vec2 w_raw = weather_wind_vec.xz;
	float w_spd = clamp(length(w_raw) / 6.0, 0.35, 2.4);
	vec2 w_dir = length(w_raw) > 0.01 ? normalize(w_raw) : vec2(0.85, 0.52);

	// Tier 1: slow macro crown sway driven by wind direction & instance world phase
	float macro_p = TIME * 0.92 * w_spd + inst_pos.x * 0.09 + inst_pos.z * 0.07;
	float macro_sway = (sin(macro_p) * 0.68 + sin(macro_p * 1.73 + 2.1) * 0.32) * (wind_strength * 1.65) * h_fac * h_fac * 0.55;

	// Tier 2: high-frequency individual bough & leaf flutter
	float leaf_p = TIME * 2.45 * w_spd + VERTEX.x * 1.41 + VERTEX.z * 1.67 + VERTEX.y * 0.71 + inst_pos.x * 0.23;
	float flutter = (sin(leaf_p) * 0.62 + sin(leaf_p * 2.37 + 1.4) * 0.38) * wind_strength * 0.72 * h_fac;

	VERTEX.x += (w_dir.x * (0.10 * w_spd * h_fac + macro_sway) + flutter);
	VERTEX.z += (w_dir.y * (0.10 * w_spd * h_fac + macro_sway) + cos(leaf_p * 1.19) * wind_strength * 0.65 * h_fac);
	VERTEX.y += sin(leaf_p * 1.57) * wind_strength * 0.24 * h_fac;

	vec3 sph_vec = VERTEX - vec3(0.0, canopy_center_y * 0.80, 0.0) + vec3(0.0, 0.48 * canopy_radius, 0.0);
	vec3 sph_n = length(sph_vec) > 0.001 ? normalize(sph_vec) : vec3(0.0, 1.0, 0.0);
	NORMAL = normalize(mix(NORMAL, sph_n, normal_sphere_blend));

	v_up_dot = clamp((MODEL_NORMAL_MATRIX * sph_n).y, 0.0, 1.0);
	float dist_core = length(VERTEX - vec3(0.0, canopy_center_y * 0.72, 0.0));
	float rad_n = clamp(dist_core / max(canopy_radius, 0.6), 0.0, 1.35);
	v_canopy_ao = clamp(0.40 + 0.70 * rad_n, 0.40, 1.12);
	v_edge_light = smoothstep(0.35, 1.10, rad_n);
}

void fragment() {
	vec4 tex = texture(albedo_tex, UV);
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = 0.38;

	float wet_g = clamp(weather_wetness, 0.0, 1.0);
	float snow_g = clamp(weather_snow_cover, 0.0, 1.0);
	vec3 col = tex.rgb * v_canopy_ao;
	col *= mix(1.0, 0.76, wet_g);

	float snow_w = clamp(snow_g * smoothstep(0.25, 0.78, v_up_dot) * 0.84, 0.0, 0.86);
	col = mix(col, vec3(0.90, 0.94, 0.98), snow_w);

	ALBEDO = col;
	AO = v_canopy_ao;
	ROUGHNESS = mix(mix(roughness_val, 0.36, wet_g), 0.72, snow_w) * mix(0.92, 1.08, v_edge_light);
	SPECULAR = mix(0.20, 0.44, wet_g);
	// Warm subsurface scattering glow concentrated along sunlit outer canopy cards
	BACKLIGHT = col * backlight_tint * (sss_strength * 1.18) * mix(0.58, 1.38, v_edge_light) * (1.0 - snow_w);
}
