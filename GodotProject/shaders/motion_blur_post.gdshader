shader_type canvas_item;

// High-Speed Peripheral Radial Motion Blur Post-Process (Downhill Racing 2027)
// Early-outs at zero GPU cost whenever blur_strength < 0.001 (menus, stopped, low speed!).

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float blur_strength : hint_range(0.0, 0.03) = 0.0;
uniform int tap_count : hint_range(4, 12) = 4;

void fragment() {
	if (blur_strength < 0.001) {
		COLOR = texture(screen_tex, SCREEN_UV);
	} else {
		vec2 dir = SCREEN_UV - vec2(0.5, 0.48);
		float dist = length(dir);
		// Keep center rider & horizon crisp; blur outer peripheral edges for exhilarating speed!
		float edge_mask = smoothstep(0.18, 0.68, dist);
		vec2 step_uv = dir * (blur_strength * edge_mask / float(tap_count));
		vec3 acc = vec3(0.0);
		float w_sum = 0.0;
		for (int i = 0; i < 12; i++) {
			if (i >= tap_count) {
				break;
			}
			float fi = float(i);
			float w = 1.0 - fi / float(tap_count) * 0.45;
			acc += texture(screen_tex, clamp(SCREEN_UV - step_uv * fi, vec2(0.001), vec2(0.999))).rgb * w;
			w_sum += w;
		}
		COLOR = vec4(acc / max(w_sum, 0.001), 1.0);
	}
}
