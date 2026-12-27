shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

// Cross-renderer (OpenGL 3.3 Compatibility + Forward+) drifting soft valley cloud mist layer.
global uniform vec3 weather_wind_vec;

uniform vec3 mist_color : source_color = vec3(0.84, 0.88, 0.94);
uniform float mist_opacity : hint_range(0.0, 1.0) = 0.28;
uniform float noise_scale = 2.6;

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

float fbm3(vec2 p) {
	float s = 0.0;
	float a = 0.54;
	for (int i = 0; i < 3; i++) {
		s += a * vnoise(p);
		p = p * 2.05 + vec2(13.1, 7.7);
		a *= 0.48;
	}
	return s;
}

void fragment() {
	vec2 centered = UV * 2.0 - 1.0;
	float r = length(centered);
	float radial_fade = 1.0 - smoothstep(0.22, 1.0, r);
	vec2 drift = weather_wind_vec.xz * TIME * 0.008;
	float n = fbm3(UV * noise_scale + drift);
	float puffs = smoothstep(0.30, 0.78, n);
	ALBEDO = mist_color;
	ALPHA = clamp(radial_fade * puffs * mist_opacity, 0.0, 0.85);
}
