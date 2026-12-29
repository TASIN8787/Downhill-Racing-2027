shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Animated alpine lake & stream surface shader with wind drift and raindrop ripples.

global uniform float weather_rain_intensity;
global uniform vec3 weather_wind_vec;

uniform vec3 water_shallow : source_color = vec3(0.09, 0.32, 0.39);
uniform vec3 water_deep : source_color = vec3(0.03, 0.13, 0.20);
uniform vec3 sky_reflect_color : source_color = vec3(0.56, 0.70, 0.88);
uniform float wave_scale = 0.14;
uniform float ripple_strength = 0.36;
uniform float swell_amp = 0.12;

varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float wave_h(vec2 p, vec2 wind, float t) {
	float w = 0.0;
	w += sin(dot(p, normalize(wind + vec2(0.4, 0.2))) * 2.1 + t * 2.1) * 0.40;
	w += cos(dot(p, vec2(-0.62, 0.78)) * 3.7 - t * 1.7) * 0.28;
	w += sin(dot(p, vec2(0.84, 0.54)) * 6.3 + t * 3.2) * 0.16;
	w += cos(dot(p, vec2(-0.31, -0.95)) * 11.2 + t * 4.4) * 0.10;
	return w;
}

vec2 rain_rip(vec2 p_w, float sc, float spd) {
	vec2 p = p_w * sc;
	vec2 id = floor(p);
	vec2 f = fract(p) - 0.5;
	float h = hash21(id);
	vec2 d = f - (vec2(h, hash21(id + 7.3)) - 0.5) * 0.4;
	float r = length(d);
	float ph = fract(TIME * spd + h * 9.1);
	float ring = sin((r - ph * 0.45) * 52.0) * exp(-abs(r - ph * 0.45) * 18.0) * (1.0 - ph);
	return (r > 0.001 ? d / r : vec2(0.0)) * ring;
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Gerstner-inspired animated wave swell displacement
	float g0 = sin(wp.x * 0.26 + TIME * 1.45) * cos(wp.z * 0.22 - TIME * 1.15);
	float g1 = sin((wp.x * 0.58 - wp.z * 0.41) + TIME * 2.15) * 0.42;
	VERTEX.y += (g0 + g1) * swell_amp;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 wind = length(weather_wind_vec.xz) > 0.01 ? normalize(weather_wind_vec.xz) : vec2(1.0, 0.3);
	// Dual-phase downstream flow map advection for natural moving rivers/lakes
	float fp0 = fract(TIME * 0.16);
	float fp1 = fract(TIME * 0.16 + 0.5);
	float fw = abs(fp0 * 2.0 - 1.0);
	vec2 p0 = (v_world_pos.xz + wind * fp0 * 4.5) * wave_scale;
	vec2 p1 = (v_world_pos.xz + wind * fp1 * 4.5) * wave_scale;
	vec2 p = mix(p0, p1, fw);
	float eps = 0.08;
	float h0 = wave_h(p, wind, TIME);
	float hx = wave_h(p + vec2(eps, 0.0), wind, TIME);
	float hz = wave_h(p + vec2(0.0, eps), wind, TIME);
	vec2 grad = vec2((h0 - hx) / eps, (h0 - hz) / eps) * ripple_strength;

	float rain_g = clamp(weather_rain_intensity, 0.0, 1.0);
	vec2 rip = (rain_rip(v_world_pos.xz, 0.9, 1.5) + rain_rip(v_world_pos.xz + vec2(2.3, 5.1), 1.4, 1.8) * 0.7) * (0.08 + rain_g * 0.58);

	vec3 n_tan = normalize(vec3(grad.x + rip.x, grad.y + rip.y, 1.0));
	float fresnel = pow(max(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 1e-4), 3.6);
	// Planar-style mirrored sky dome & horizon reflection tint + crest foam sparkle
	vec3 refl_dir = reflect(-normalize(VIEW), normalize(NORMAL));
	vec3 sky_r = mix(sky_reflect_color * 0.65, sky_reflect_color * 1.24, clamp(refl_dir.y * 0.9 + 0.25, 0.0, 1.0));
	float crest_foam = smoothstep(0.72, 0.96, h0) * 0.12;
	vec3 base_w = mix(water_deep, water_shallow, clamp(0.32 + fresnel * 0.50, 0.0, 1.0));
	vec3 refl_w = mix(base_w, sky_r, clamp(0.24 + fresnel * 0.66, 0.0, 0.80));
	ALBEDO = mix(refl_w, vec3(0.92, 0.96, 1.0), crest_foam);
	NORMAL_MAP = n_tan * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 0.72;
	ROUGHNESS = mix(0.035, 0.12, max(rain_g * 0.35, crest_foam));
	SPECULAR = 0.86;
	METALLIC = 0.18;
	ALPHA = 0.88;
}
