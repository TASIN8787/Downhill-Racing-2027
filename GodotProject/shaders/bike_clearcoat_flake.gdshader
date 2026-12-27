shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// 2026 Clear Coat Metallic Flake Automotive/Pro-MTB Frame Shader (Downhill Racing 2027)
// - Preserves original livery texture & color tint
// - Micro-metallic sparkle flakes in tangent normal
// - Glossy automotive Fresnel Clear Coat (CLEARCOAT = 0.92, CLEARCOAT_ROUGHNESS = 0.06)
// - Height-masked wet mud / trail dust splatter near bottom bracket & chainstays!

global uniform float weather_wetness;
global uniform float weather_snow_cover;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D micro_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 albedo_tint : source_color = vec4(1.0);
uniform float metallic_base : hint_range(0.0, 1.0) = 0.48;
uniform float roughness_base : hint_range(0.05, 0.95) = 0.24;
uniform float flake_density = 460.0;
uniform float flake_strength : hint_range(0.0, 1.0) = 0.28;
uniform float mud_amount : hint_range(0.0, 1.0) = 0.26;
uniform vec3 emission_accent : source_color = vec3(0.0);
uniform float emission_energy = 0.0;

varying vec3 v_obj_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

vec3 hash32(vec2 p) {
	vec3 q = vec3(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)), dot(p, vec2(419.2, 371.9)));
	return fract(sin(q) * 43758.5453);
}

void vertex() {
	v_obj_pos = VERTEX;
}

void fragment() {
	vec3 base = texture(albedo_tex, UV).rgb * albedo_tint.rgb;
	vec3 m_nrm = texture(micro_normal, UV * 16.0).rgb * 2.0 - 1.0;

	// Procedural metallic paint flake sparkle perturbation
	vec2 f_cell = floor(UV * flake_density);
	vec3 fh = hash32(f_cell);
	float sparkle = step(0.58, fh.z);
	vec2 f_tilt = (fh.xy - 0.5) * flake_strength * sparkle;
	vec3 n_flake = normalize(vec3(m_nrm.x * 0.14 + f_tilt.x, m_nrm.y * 0.14 + f_tilt.y, 1.0));

	// Height-masked trail dust / wet mud splatter along lower frame tubes
	float h_mask = 1.0 - smoothstep(0.22, 0.72, v_obj_pos.y);
	float sp_n = hash21(floor(v_obj_pos.xz * 26.0)) * 0.45 + hash21(floor(UV * 38.0)) * 0.55;
	float wet_g = clamp(weather_wetness, 0.0, 1.0);
	float snow_g = clamp(weather_snow_cover, 0.0, 1.0);
	float mud_m = clamp(h_mask * smoothstep(0.46, 0.80, sp_n) * (mud_amount + wet_g * 0.36), 0.0, 0.72);
	vec3 mud_col = texture(mud_albedo, UV * 4.5).rgb * mix(vec3(0.56, 0.46, 0.36), vec3(0.32, 0.24, 0.18), wet_g);

	vec3 final_col = mix(base, mud_col, mud_m);
	final_col = mix(final_col, vec3(0.90, 0.94, 0.98), snow_g * 0.16 * smoothstep(0.55, 0.95, NORMAL.y));
	// Flake glint tint boost
	final_col += base * (sparkle * 0.10 * flake_strength * (1.0 - mud_m));

	ALBEDO = final_col;
	NORMAL_MAP = n_flake * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 0.75;
	METALLIC = mix(metallic_base + sparkle * 0.18 * flake_strength, 0.02, mud_m);
	ROUGHNESS = clamp(mix(roughness_base, mix(0.86, 0.42, wet_g), mud_m), 0.06, 0.92);
	CLEARCOAT = (1.0 - mud_m) * 0.92;
	CLEARCOAT_ROUGHNESS = mix(0.06, 0.24, wet_g * 0.4);
	AO = mix(0.82, 1.0, smoothstep(0.18, 0.65, v_obj_pos.y));
	if (emission_energy > 0.01) {
		EMISSION = emission_accent * emission_energy;
	}
}
