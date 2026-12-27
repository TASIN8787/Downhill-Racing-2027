shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// World Cup feather flag & course banner wind shader for MultiMesh instances.
// OpenGL 3.3 (gl_compatibility) safe. Zero Vulkan-only intrinsics.
// UV.x = 0.0 pinned flush at pole edge, UV.x = 1.0 free trailing edge.
// INSTANCE_CUSTOM.r = per-instance wind phase [0..6.28].

global uniform vec3 weather_wind_vec;

uniform vec3 flag_color : source_color = vec3(0.88, 0.14, 0.16);
uniform vec3 stripe_color : source_color = vec3(0.97, 0.97, 0.98);
uniform float use_instance_color : hint_range(0.0, 1.0) = 1.0;

varying vec2 v_uv;
varying vec3 v_inst_col;
varying float v_phase;

void vertex() {
	v_uv = UV;
	v_inst_col = COLOR.rgb;
	v_phase = INSTANCE_CUSTOM.r;

	float wind_spd = clamp(length(weather_wind_vec), 2.0, 14.0);
	float u = clamp(UV.x, 0.0, 1.0);
	float v = clamp(UV.y, 0.0, 1.0);

	// Smoothly pinned at pole (u == 0.0), ripples vigorously toward trailing edge (u == 1.0)
	float pin = pow(max(u, 1e-4), 1.35);
	float freq = 3.2 + wind_spd * 0.42;
	float t = TIME * freq + v_phase;

	float wave1 = sin(u * 5.8 - t + v * 1.15);
	float wave2 = sin(u * 11.4 - t * 1.65 - v * 2.10) * 0.35;
	float amp = (0.045 + wind_spd * 0.011) * pin;

	vec3 pos = VERTEX;
	pos.z += (wave1 + wave2) * amp;
	// Subtle fabric tension pull inward on peaks
	pos.x -= abs(wave1) * amp * 0.18;
	pos.y += sin(t * 0.8 + u * 3.1) * amp * 0.12;

	// Approximate slope along UV.x to make sunlight ripple cleanly across folds
	float dw_du = (5.8 * cos(u * 5.8 - t + v * 1.15) + 3.99 * cos(u * 11.4 - t * 1.65 - v * 2.10)) * amp;
	vec3 n_mod = normalize(NORMAL + vec3(-dw_du * 0.85, 0.0, 0.0));

	VERTEX = pos;
	NORMAL = n_mod;
}

void fragment() {
	vec3 base_col = mix(flag_color, v_inst_col, use_instance_color);

	// Crisp dark pole sleeve along the mast edge
	float sleeve = 1.0 - smoothstep(0.070, 0.095, v_uv.x);

	// Bold diagonal World Cup racing chevrons
	float chev_coord = v_uv.y * 2.6 + abs(v_uv.x - 0.52) * 1.35;
	float chev1 = 1.0 - smoothstep(0.0, 0.03, abs(fract(chev_coord) - 0.5) - 0.11);
	float chev_mask = chev1 * (1.0 - sleeve);

	// Crisp top/bottom/trailing edge border
	float border_y = (1.0 - smoothstep(0.03, 0.06, v_uv.y)) + smoothstep(0.94, 0.97, v_uv.y);
	float border_x = smoothstep(0.91, 0.95, v_uv.x);
	float border = clamp(border_y + border_x, 0.0, 1.0) * (1.0 - sleeve);

	vec3 col = mix(base_col, stripe_color, clamp(chev_mask * 0.92 + border * 0.78, 0.0, 1.0));
	// Secondary thin racing accent band near mid-height
	float band = (1.0 - smoothstep(0.005, 0.025, abs(v_uv.y - 0.24))) * (1.0 - sleeve);
	col = mix(col, vec3(0.08, 0.09, 0.12), band * 0.65);

	// Apply mast sleeve charcoal fabric
	col = mix(col, vec3(0.08, 0.09, 0.11), sleeve);

	// Subtle ripstop nylon weave sheen modulation
	float weave = 0.96 + 0.04 * sin(v_uv.x * 160.0) * sin(v_uv.y * 240.0);
	ALBEDO = col * weave;
	ROUGHNESS = 0.68;
	SPECULAR = 0.30;
}
