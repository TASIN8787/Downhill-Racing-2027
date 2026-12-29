shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Organic mud-rimmed road pothole puddle shader (GL Compatibility safe).
// Renders irregular rounded edges, wet asphalt/mud outer halo, sunken bevel lip,
// and rippling sediment-tinted puddle water — zero flat rectangular corners!

global uniform float weather_rain_intensity;
global uniform vec3 weather_wind_vec;

uniform vec3 water_tint : source_color = vec3(0.11, 0.24, 0.28);
uniform vec3 mud_rim_color : source_color = vec3(0.11, 0.085, 0.065);
uniform vec3 sky_reflect_color : source_color = vec3(0.56, 0.70, 0.88);
uniform float seed_offset = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

vec2 rain_rip(vec2 p_w, float sc, float spd) {
	vec2 p = p_w * sc;
	vec2 id = floor(p);
	vec2 f = fract(p) - 0.5;
	float h = hash21(id);
	vec2 d = f - (vec2(h, hash21(id + 7.3)) - 0.5) * 0.4;
	float r = length(d);
	float ph = fract(TIME * spd + h * 9.1);
	float ring = sin((r - ph * 0.42) * 48.0) * exp(-abs(r - ph * 0.42) * 19.0) * (1.0 - ph);
	return (r > 0.001 ? d / r : vec2(0.0)) * ring;
}

void fragment() {
	// Centered UV in [-1, 1] with organic irregular contour distortion
	vec2 uv_c = (UV - 0.5) * 2.0;
	float n1 = vnoise(uv_c * 2.3 + vec2(seed_offset, seed_offset * 0.73));
	float n2 = vnoise(uv_c * 5.2 - vec2(seed_offset * 0.41, seed_offset * 1.17));
	float warp = (n1 - 0.5) * 0.34 + (n2 - 0.5) * 0.14;
	float r = length(uv_c) + warp;
	if (r >= 0.99) {
		discard;
	}

	// Concentric pothole zones: wet halo (0.72..0.99), depressed rim (0.50..0.74), water basin (<0.56)
	float wet_halo_a = 1.0 - smoothstep(0.68, 0.98, r);
	float rim_mask = smoothstep(0.46, 0.60, r) * (1.0 - smoothstep(0.68, 0.86, r));
	float water_mask = 1.0 - smoothstep(0.45, 0.60, r);
	float depth_fac = clamp(1.0 - r / 0.58, 0.0, 1.0);

	// Inward-sloping bevel normal for depressed pothole lip
	vec2 dir_c = length(uv_c) > 0.001 ? normalize(uv_c) : vec2(1.0, 0.0);
	float lip_slope = sin(clamp((r - 0.46) / 0.28, 0.0, 1.0) * 3.14159) * 0.55;
	vec2 lip_grad = -dir_c * lip_slope * rim_mask;

	// Subtle animated wind + raindrop ripples inside water basin only
	vec2 wind = length(weather_wind_vec.xz) > 0.01 ? normalize(weather_wind_vec.xz) : vec2(1.0, 0.3);
	float rain_g = clamp(weather_rain_intensity, 0.0, 1.0);
	float wave = sin(dot(uv_c * 9.0, wind) + TIME * 2.1 + seed_offset) * 0.04;
	float wave_dx = cos(dot(uv_c * 9.0, wind) + TIME * 2.1 + seed_offset) * wind.x * 0.12;
	float wave_dz = cos(dot(uv_c * 9.0, wind) + TIME * 2.1 + seed_offset) * wind.y * 0.12;
	vec2 rip = rain_rip(uv_c * 3.2 + vec2(seed_offset, 1.7), 1.35, 1.6) * (0.10 + rain_g * 0.55);
	vec2 w_grad = (vec2(wave_dx, wave_dz) + rip) * water_mask;

	vec3 n_tan = normalize(vec3(lip_grad.x + w_grad.x, lip_grad.y + w_grad.y, 1.0));
	NORMAL_MAP = n_tan * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 0.72;

	// Dark wet sediment rim -> murky shallow brown-teal -> crisp sky Fresnel reflection
	float fresnel = pow(max(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 1e-4), 3.2);
	vec3 rim_col = mud_rim_color * mix(0.68, 1.08, n2);
	vec3 basin_col = mix(mud_rim_color * 0.60, water_tint * 0.72, 0.48 + depth_fac * 0.42 + wave);
	vec3 sky_r = mix(sky_reflect_color * 0.76, sky_reflect_color * 1.34, clamp(reflect(-normalize(VIEW), normalize(NORMAL)).y * 0.9 + 0.25, 0.0, 1.0));
	vec3 water_col = mix(basin_col, sky_r, clamp(0.20 + fresnel * 0.52, 0.0, 0.70));

	ALBEDO = mix(rim_col, water_col, water_mask);
	ROUGHNESS = mix(mix(0.42, 0.22, rim_mask), 0.038, water_mask);
	SPECULAR = mix(0.38, 0.88, water_mask);
	METALLIC = mix(0.02, 0.16, water_mask);
	ALPHA = clamp(max(wet_halo_a * 0.62, water_mask * 0.94), 0.0, 0.95);
}
