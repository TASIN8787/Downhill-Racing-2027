shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

// Ultra-lightweight cross-renderer volumetric light-beam cone for Start Gate, Finish Arch, Podium, Bridge & Mega Kicker.
uniform vec3 beam_color : source_color = vec3(1.0, 0.94, 0.80);
uniform float beam_opacity : hint_range(0.0, 0.5) = 0.085;

void fragment() {
	float v_fade = smoothstep(0.0, 0.16, UV.y) * pow(1.0 - smoothstep(0.18, 1.0, UV.y), 1.6);
	float ndv = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float edge_fade = pow(clamp(ndv, 0.0, 1.0), 1.8);
	ALBEDO = beam_color;
	ALPHA = clamp(v_fade * edge_fade * beam_opacity, 0.0, 0.24);
}
