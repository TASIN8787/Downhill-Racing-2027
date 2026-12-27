shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

// Per-Object Wheel Motion Blur Disc Shader (fades in smoothly 25 -> 75 km/h)
uniform float spin_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float wheel_phase = 0.0;
uniform vec3 spoke_color : source_color = vec3(0.80, 0.84, 0.90);

void fragment() {
	if (spin_intensity < 0.02) {
		discard;
	}
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float ring = smoothstep(0.14, 0.26, r) * (1.0 - smoothstep(0.84, 0.96, r));
	float ang = atan(p.y, p.x) + wheel_phase;
	float streaks = 0.42 + 0.58 * abs(sin(ang * 14.0));
	float rotor = smoothstep(0.16, 0.22, r) * (1.0 - smoothstep(0.30, 0.34, r)) * 0.35;
	float rim_edge = smoothstep(0.80, 0.86, r) * (1.0 - smoothstep(0.90, 0.96, r)) * 0.45;
	float alpha = clamp((ring * streaks * 0.24 + rotor + rim_edge) * spin_intensity, 0.0, 0.48);
	ALBEDO = mix(spoke_color, vec3(0.22, 0.24, 0.28), rim_edge * 0.8);
	ALPHA = alpha;
}
