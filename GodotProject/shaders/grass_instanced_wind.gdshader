shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// 2026 Alpha-Masked GPU-Instanced Grass Shader (Downhill Racing 2027)
// - Crisp alpha-scissor multi-blade botanical tufts
// - Dual-frequency wind sway driven by weather_wind_vec
// - Root-to-tip Ambient Occlusion + warm sunlit Leaf Translucency (BACKLIGHT)
// - Dynamic wetness, snow dusting & seamless distance scale-down fade (no popping!)

global uniform vec3 weather_wind_vec;
global uniform float weather_snow_cover;
global uniform float weather_wetness;

uniform sampler2D grass_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 base_tint : source_color = vec3(0.92, 0.98, 0.80);
uniform vec3 tip_tint : source_color = vec3(1.12, 1.08, 0.72);
uniform vec3 backlight_col : source_color = vec3(0.55, 0.72, 0.24);
uniform float wind_strength = 0.22;
uniform float fade_start_m = 48.0;
uniform float fade_end_m = 62.0;

varying float v_tip;
varying float v_tint_hash;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 41.3);
	return fract(p.x * p.y);
}

void vertex() {
	vec3 inst_p = MODEL_MATRIX[3].xyz;
	float cam_d = length(CAMERA_POSITION_WORLD - inst_p);
	float d_scale = 1.0 - smoothstep(fade_start_m, fade_end_m, cam_d);
	VERTEX *= d_scale;

	float tip = clamp(1.0 - UV.y, 0.0, 1.0);
	v_tip = tip;
	v_tint_hash = hash21(inst_p.xz * 0.37);

	vec2 w_raw = weather_wind_vec.xz;
	float w_spd = clamp(length(w_raw) / 5.5, 0.4, 2.4);
	vec2 w_dir = length(w_raw) > 0.01 ? normalize(w_raw) : vec2(0.85, 0.52);
	float ph = TIME * 2.1 * w_spd + inst_p.x * 0.42 + inst_p.z * 0.33;
	float gust = (sin(ph) * 0.65 + sin(ph * 2.3 + v_tint_hash * 6.28) * 0.35) * wind_strength * w_spd;
	float bend = tip * tip;
	VERTEX.x += (w_dir.x * (0.06 * w_spd + gust)) * bend;
	VERTEX.z += (w_dir.y * (0.06 * w_spd + gust)) * bend;
	VERTEX.y -= abs(gust) * 0.08 * bend;

	// Soft upward-biased normals prevent harsh flat-card lighting flips
	NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), 0.78));
}

void fragment() {
	vec4 tex = texture(grass_tex, UV);
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = 0.42;

	float wet_g = clamp(weather_wetness, 0.0, 1.0);
	float snow_g = clamp(weather_snow_cover, 0.0, 1.0);
	vec3 tint = mix(base_tint, tip_tint, v_tip * 0.72) * mix(0.82, 1.16, v_tint_hash);
	float root_ao = mix(0.45, 1.0, smoothstep(0.0, 0.72, v_tip));
	vec3 col = tex.rgb * tint * root_ao;
	col *= mix(1.0, 0.74, wet_g);
	float snow_w = clamp(snow_g * smoothstep(0.35, 0.90, v_tip) * 0.78, 0.0, 0.80);
	col = mix(col, vec3(0.90, 0.94, 0.98), snow_w);

	ALBEDO = col;
	AO = root_ao;
	ROUGHNESS = mix(mix(0.80, 0.38, wet_g), 0.72, snow_w);
	SPECULAR = mix(0.20, 0.42, wet_g);
	BACKLIGHT = col * backlight_col * (0.45 + 0.95 * v_tip) * (1.0 - snow_w);
}
