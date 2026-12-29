shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, specular_schlick_ggx;

// GL Compatibility safe Cliffside Waterfall Cascade Shader for Downhill Racing 2027.
// Features downward scrolling whitewater streaks, foaming turbulence, soft feathered sides,
// splash mist plume near the base, and bright Fresnel sky reflection.

uniform vec3 water_tint : source_color = vec3(0.18, 0.56, 0.72);
uniform vec3 foam_color : source_color = vec3(0.92, 0.97, 1.0);
uniform float flow_speed = 1.65;

varying vec2 v_uv;

float wf_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float wf_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(wf_hash(i), wf_hash(i + vec2(1.0, 0.0)), f.x),
	           mix(wf_hash(i + vec2(0.0, 1.0)), wf_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	v_uv = UV;
	// Subtle animated billow ripple along falling curtain
	float billow = sin(UV.y * 10.0 + TIME * 5.0 + UV.x * 4.0) * 0.14 * sin(UV.y * 3.14159);
	VERTEX.z += billow;
}

void fragment() {
	// v_uv.y = 0 at top lip, 1 at plunge pool base
	vec2 uv_a = vec2(v_uv.x * 5.5, v_uv.y * 2.2 - TIME * flow_speed);
	vec2 uv_b = vec2(v_uv.x * 11.0 + 1.3, v_uv.y * 3.8 - TIME * (flow_speed * 1.48));
	float n_a = wf_noise(uv_a);
	float n_b = wf_noise(uv_b);
	float streak = smoothstep(0.28, 0.85, n_a * 0.62 + n_b * 0.38);

	// Bright lip aeration at top and surging mist foam at bottom plunge
	float top_foam = smoothstep(0.18, 0.0, v_uv.y);
	float bot_foam = smoothstep(0.68, 1.0, v_uv.y);
	float foam = clamp(streak * 0.78 + top_foam * 0.75 + bot_foam * 0.90, 0.0, 1.0);

	// Soft feathered left/right edge fade so curtain blends cleanly onto rock wall
	float edge_x = smoothstep(0.0, 0.16, v_uv.x) * smoothstep(1.0, 0.84, v_uv.x);
	float fresnel = pow(max(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 0.0), 2.5);

	ALBEDO = mix(water_tint, foam_color, foam) + vec3(0.12, 0.18, 0.24) * fresnel;
	ROUGHNESS = mix(0.12, 0.68, foam);
	SPECULAR = 0.85;
	METALLIC = 0.08;
	EMISSION = foam_color * (foam * 0.16 + bot_foam * 0.18);
	ALPHA = clamp((0.68 + foam * 0.30) * edge_x * smoothstep(0.0, 0.05, v_uv.y), 0.0, 0.96);
}
