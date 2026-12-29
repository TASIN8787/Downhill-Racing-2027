shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// 2026 Forward+ Rider Fabric PBR Shader for Downhill Racing 2027.
// - Preserves original GLB jersey/trouser/glove/shoe albedo textures & tints
// - High-frequency tiled fabric weave micro-normal & roughness maps (0.75-0.92 matte cloth!)
// - Subtle cloth sheen rim lighting
// - Procedural height-masked dirt & mud splatter near boots & lower legs, scaled by weather_wetness

global uniform float weather_wetness;
global uniform float weather_snow_cover;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 albedo_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform sampler2D fabric_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D fabric_roughness : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

uniform float fabric_uv_scale = 14.0;
uniform float normal_depth : hint_range(0.0, 1.5) = 0.52;
uniform float roughness_min : hint_range(0.5, 1.0) = 0.76;
uniform float roughness_max : hint_range(0.5, 1.0) = 0.92;
uniform float mud_base_amount : hint_range(0.0, 1.0) = 0.25;
uniform float mud_height_max = 0.74;
uniform float sheen_amount : hint_range(0.0, 0.5) = 0.14;

varying float v_local_y;
varying vec3 v_local_pos;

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

void vertex() {
	v_local_y = VERTEX.y;
	v_local_pos = VERTEX;
}

void fragment() {
	vec3 base_col = texture(albedo_tex, UV).rgb * albedo_tint.rgb;
	// Per-element color separation: crisp rider chroma so athlete stands out cleanly vs road & terrain
	float r_luma0 = dot(base_col, vec3(0.299, 0.587, 0.114));
	base_col = mix(vec3(r_luma0), base_col, 1.12);
	vec2 fuv = UV * fabric_uv_scale;
	vec3 f_nrm = texture(fabric_normal, fuv).rgb * 2.0 - 1.0;
	float f_rgh_raw = texture(fabric_roughness, fuv).r;
	float f_rgh = mix(roughness_min, roughness_max, clamp(f_rgh_raw, 0.0, 1.0));

	// Height-masked organic dirt & mud splatter near boots & shins
	float wet_g = clamp(weather_wetness, 0.0, 1.0);
	float snow_g = clamp(weather_snow_cover, 0.0, 1.0);
	// Anchor overly bright white jerseys/helmets so riders always stay readable against snowy/bright maps!
	float base_luma = dot(base_col, vec3(0.299, 0.587, 0.114));
	base_col *= mix(1.0, 0.80, smoothstep(0.62, 0.94, base_luma) * (0.65 + snow_g * 0.35));
	float h_mask = 1.0 - smoothstep(0.08, mud_height_max, v_local_y);
	float sp_n = vnoise(v_local_pos.xz * 24.0 + vec2(v_local_y * 12.0, 3.1));
	float sp_fine = vnoise(v_local_pos.xz * 58.0 - vec2(1.7, v_local_y * 28.0));
	float splatter = smoothstep(0.46, 0.78, sp_n * 0.65 + sp_fine * 0.35);
	float mud_w = clamp(h_mask * (0.28 + splatter * 0.72) * (mud_base_amount + wet_g * 0.55), 0.0, 0.88);

	vec3 mud_col = texture(mud_albedo, v_local_pos.xz * 4.5 + vec2(0.0, v_local_y * 3.5)).rgb * vec3(0.48, 0.37, 0.28);
	mud_col *= mix(1.0, 0.62, wet_g);

	vec3 final_col = mix(base_col, mud_col, mud_w);
	// Subtle dark figure-ground silhouette rim contour so white-jersey riders pop crisply on snow & fog!
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float sil_rim = pow(1.0 - ndv, 2.2);
	final_col *= mix(1.0, 0.64, sil_rim * (0.45 + snow_g * 0.55));
	final_col += base_col * (pow(1.0 - ndv, 3.8) * sheen_amount * 0.35 * (1.0 - snow_g * 0.85));

	ALBEDO = final_col;
	NORMAL_MAP = f_nrm * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = normal_depth * (1.0 - mud_w * 0.35);
	ROUGHNESS = mix(f_rgh, mix(0.84, 0.44, wet_g), mud_w);
	SPECULAR = mix(0.22, 0.38, mud_w * wet_g);
	METALLIC = 0.0;
}
