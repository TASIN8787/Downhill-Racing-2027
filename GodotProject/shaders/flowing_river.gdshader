shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Realistic directional flowing mountain river shader (GL Compatibility fixed-lighting safe).
// Dual-phase downstream UV flow advection, whitewater rapids/bank foam, raindrop ripples,
// Fresnel sky/horizon reflection, sun specular sparkle, and soft feathered upstream/downstream edges!

global uniform float weather_rain_intensity;
global uniform vec3 weather_wind_vec;

uniform vec2 flow_dir = vec2(1.0, 0.0);
uniform float flow_speed = 0.52;
uniform vec3 water_shallow : source_color = vec3(0.08, 0.34, 0.42);
uniform vec3 water_deep : source_color = vec3(0.02, 0.14, 0.22);
uniform vec3 sky_reflect_color : source_color = vec3(0.58, 0.72, 0.90);
uniform vec3 foam_color : source_color = vec3(0.92, 0.96, 0.99);

varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

float river_h(vec2 p) {
	float h = vnoise(p * 1.1) * 0.50;
	h += vnoise(p * 2.7 + vec2(4.2, -1.9)) * 0.30;
	h += vnoise(p * 6.3 - vec2(1.3, 3.7)) * 0.20;
	return h;
}

vec2 rain_rip(vec2 p_w, float sc, float spd) {
	vec2 p = p_w * sc;
	vec2 id = floor(p);
	vec2 f = fract(p) - 0.5;
	float h = hash21(id);
	vec2 d = f - (vec2(h, hash21(id + 7.3)) - 0.5) * 0.4;
	float r = length(d);
	float ph = fract(TIME * spd + h * 9.1);
	float ring = sin((r - ph * 0.42) * 50.0) * exp(-abs(r - ph * 0.42) * 18.0) * (1.0 - ph);
	return (r > 0.001 ? d / r : vec2(0.0)) * ring;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 fdir = length(flow_dir) > 0.001 ? normalize(flow_dir) : vec2(1.0, 0.0);
	float edge_v = abs(UV.y - 0.5) * 2.0; // 0=center channel, 1=bank edge
	float bank_fade = 1.0 - smoothstep(0.76, 0.99, edge_v);
	float end_fade = 1.0 - smoothstep(0.86, 0.995, abs(UV.x - 0.5) * 2.0);
	if (bank_fade * end_fade <= 0.01) {
		discard;
	}

	// Dual-phase downstream UV flow advection (continuous rushing mountain stream!)
	float fp0 = fract(TIME * flow_speed);
	float fp1 = fract(TIME * flow_speed + 0.5);
	float fw = abs(fp0 * 2.0 - 1.0);
	vec2 base_uv = vec2(UV.x * 7.5, UV.y * 3.8);
	vec2 p0 = base_uv - fdir * fp0 * 3.8;
	vec2 p1 = base_uv - fdir * fp1 * 3.8 + vec2(0.37, 0.61);

	float eps = 0.09;
	float h0 = mix(river_h(p0), river_h(p1), fw);
	float hx = mix(river_h(p0 + vec2(eps, 0.0)), river_h(p1 + vec2(eps, 0.0)), fw);
	float hz = mix(river_h(p0 + vec2(0.0, eps)), river_h(p1 + vec2(0.0, eps)), fw);
	vec2 grad = vec2((h0 - hx) / eps, (h0 - hz) / eps) * 0.42;

	// Flowing whitewater foam streaks + bank froth
	float streak = vnoise(vec2(base_uv.x * 0.85 - TIME * flow_speed * 2.6, base_uv.y * 3.2 + sin(base_uv.x * 1.4) * 0.3));
	float bank_foam = smoothstep(0.56, 0.82, edge_v + (h0 - 0.5) * 0.25) * (0.45 + 0.55 * streak);
	float rapid_foam = smoothstep(0.68, 0.88, h0 * 0.68 + streak * 0.46) * (0.35 + 0.45 * (1.0 - edge_v));
	float total_foam = clamp(max(bank_foam, rapid_foam * 0.72), 0.0, 0.92);

	float rain_g = clamp(weather_rain_intensity, 0.0, 1.0);
	vec2 rip = rain_rip(v_world_pos.xz, 1.15, 1.7) * (0.06 + rain_g * 0.52);

	vec3 n_tan = normalize(vec3(grad.x + rip.x, grad.y + rip.y, 1.0));
	NORMAL_MAP = n_tan * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 0.82;

	vec3 N = normalize(NORMAL);
	vec3 V = normalize(VIEW);
	float fresnel = pow(max(1.0 - clamp(dot(N, V), 0.0, 1.0), 1e-4), 3.1);
	float depth_fac = clamp(1.0 - edge_v * 0.92, 0.0, 1.0);
	vec3 body_col = mix(water_shallow, water_deep, depth_fac * 0.76);
	vec3 refl_dir = reflect(-V, N);
	vec3 sky_r = mix(sky_reflect_color * 0.72, sky_reflect_color * 1.32, clamp(refl_dir.y * 0.95 + 0.22, 0.0, 1.0));
	vec3 water_col = mix(body_col, sky_r, clamp(0.18 + fresnel * 0.66, 0.0, 0.78));

	ALBEDO = mix(water_col, foam_color, total_foam);
	ROUGHNESS = mix(0.045, 0.38, total_foam);
	SPECULAR = mix(0.86, 0.28, total_foam);
	METALLIC = mix(0.16, 0.0, total_foam);
	ALPHA = clamp(bank_fade * end_fade * mix(0.88, 0.96, total_foam), 0.0, 0.96);
}
