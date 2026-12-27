shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Vibrant 2026 UCI Downhill World Cup spectator shader for MultiMesh crowds.
// OpenGL 3.3 (gl_compatibility) safe. Zero Vulkan-only intrinsics.
// INSTANCE_CUSTOM: r = phase [0..6.28], g = cheer_energy [0.2..1.0],
//                  b = palette_seed [0..1], a = height_scale [0.88..1.14]
// Vertex COLOR.r part masks:
//   0.00 = boots/shoes
//   0.20 = trousers/pants
//   0.45 = jacket/torso (COLOR.g > 0.5 = outdoor daypack)
//   0.72 = raised waving arms (COLOR.g = 0.0 left arm, 1.0 right arm)
//   0.90 = head/neck skin
//   1.00 = beanie/cap/helmet

varying vec4 v_custom;
varying vec3 v_part_col;
varying float v_mask;
varying float v_local_y;

float hash11(float p) {
	return fract(sin(p * 127.1 + 311.7) * 43758.5453123);
}

vec3 pick_jacket_color(float seed) {
	int idx = int(floor(clamp(seed, 0.0, 0.9999) * 8.0));
	if (idx == 0) return vec3(0.82, 0.18, 0.18); // vibrant crimson alpine jacket
	if (idx == 1) return vec3(0.92, 0.68, 0.16); // ochre gold
	if (idx == 2) return vec3(0.18, 0.56, 0.28); // alpine green
	if (idx == 3) return vec3(0.18, 0.36, 0.72); // bright royal navy
	if (idx == 4) return vec3(0.18, 0.62, 0.68); // bright slate teal
	if (idx == 5) return vec3(0.92, 0.42, 0.12); // bright racing orange
	if (idx == 6) return vec3(0.36, 0.39, 0.44); // light charcoal shell
	return vec3(0.88, 0.85, 0.78);               // cream fleece
}

vec3 pick_trouser_color(float seed) {
	int idx = int(floor(clamp(hash11(seed * 3.71 + 1.3), 0.0, 0.9999) * 4.0));
	if (idx == 0) return vec3(0.24, 0.34, 0.52); // denim blue
	if (idx == 1) return vec3(0.36, 0.40, 0.26); // olive outdoor pants
	if (idx == 2) return vec3(0.26, 0.28, 0.32); // slate charcoal
	return vec3(0.46, 0.41, 0.33);               // trail khaki
}

vec3 pick_skin_color(float seed) {
	int idx = int(floor(clamp(hash11(seed * 7.13 + 2.9), 0.0, 0.9999) * 5.0));
	if (idx == 0) return vec3(0.84, 0.67, 0.56);
	if (idx == 1) return vec3(0.76, 0.57, 0.44);
	if (idx == 2) return vec3(0.64, 0.44, 0.31);
	if (idx == 3) return vec3(0.46, 0.30, 0.20);
	return vec3(0.88, 0.73, 0.62);
}

vec3 pick_cap_color(float seed) {
	int idx = int(floor(clamp(hash11(seed * 5.29 + 4.7), 0.0, 0.9999) * 6.0));
	if (idx == 0) return vec3(0.70, 0.12, 0.14); // alpine red beanie
	if (idx == 1) return vec3(0.82, 0.60, 0.12); // mustard beanie
	if (idx == 2) return vec3(0.13, 0.28, 0.52); // cobalt cap
	if (idx == 3) return vec3(0.14, 0.15, 0.16); // charcoal beanie
	if (idx == 4) return vec3(0.15, 0.44, 0.40); // spruce teal cap
	return vec3(0.80, 0.78, 0.74);               // off-white cap
}

vec3 pick_pack_color(float seed) {
	int idx = int(floor(clamp(hash11(seed * 9.47 + 6.1), 0.0, 0.9999) * 4.0));
	if (idx == 0) return vec3(0.11, 0.12, 0.14);
	if (idx == 1) return vec3(0.22, 0.25, 0.19);
	if (idx == 2) return vec3(0.14, 0.20, 0.30);
	return vec3(0.32, 0.18, 0.12);
}

vec2 rot2(vec2 v, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(v.x * c - v.y * s, v.x * s + v.y * c);
}

void vertex() {
	v_custom = INSTANCE_CUSTOM;
	float phase = v_custom.r;
	float energy = clamp(v_custom.g > 0.001 ? v_custom.g : 0.6, 0.2, 1.0);
	float p_seed = v_custom.b;
	float h_scale = clamp(v_custom.a > 0.05 ? v_custom.a : 1.0, 0.88, 1.14);

	// Compute part mask & sub-channel directly from rest-pose VERTEX coordinates
	// (immune to OpenGL 3.3 MultiMesh COLOR sRGB/default-white quirks!).
	bool is_arm = (abs(VERTEX.x) > 0.205 && VERTEX.y > 1.24);
	bool is_hand = (is_arm && VERTEX.y > 1.61);
	bool is_pack = (!is_arm && VERTEX.z < -0.105 && VERTEX.y >= 0.92 && VERTEX.y < 1.39);
	float mask = 0.45;
	float sub = 0.0;
	if (is_arm) {
		mask = 0.72;
		sub = VERTEX.x > 0.0 ? 1.0 : 0.0;
	} else if (VERTEX.y < 0.105) {
		mask = 0.0;
	} else if (VERTEX.y < 0.835) {
		mask = 0.20;
	} else if (VERTEX.y < 1.39) {
		mask = 0.45;
		sub = is_pack ? 1.0 : 0.0;
	} else if (VERTEX.y < 1.585) {
		mask = 0.90;
	} else {
		mask = 1.0;
	}
	v_mask = mask;
	v_local_y = VERTEX.y;

	vec3 pos = VERTEX;
	vec3 nrm = NORMAL;

	// 4 distinct spectator pose archetypes per instance (no cloned Y-pose crowd!):
	//   0 = One-Arm Fist Pump (right arm cheering overhead, left arm relaxed down)
	//   1 = Both-Arms Overhead Cheer (full celebratory bounce)
	//   2 = Relaxed Rail Watcher (both arms lowered, slight forward pitch, grounded)
	//   3 = Left-Arm Wave (left arm waving overhead, right arm relaxed down)
	float pose_id = floor(clamp(hash11(p_seed * 23.7 + 1.1), 0.0, 0.9999) * 4.0);
	bool is_both_up = (pose_id >= 0.5 && pose_id < 1.5);
	bool is_watcher = (pose_id >= 1.5 && pose_id < 2.5);

	// 1. Articulated arms around shoulder pivot (y = 1.32 m)
	if (mask >= 0.62 && mask <= 0.82) {
		float side = sub; // 0.0 = left (-X), 1.0 = right (+X)
		float side_sign = mix(-1.0, 1.0, side);
		vec3 pivot = vec3(0.20 * side_sign, 1.32, 0.0);

		bool arm_raised = is_both_up
			|| (pose_id < 0.5 && side > 0.5)
			|| (pose_id >= 2.5 && side < 0.5);

		vec3 rel = pos - pivot;
		if (arm_raised) {
			float wave_t = TIME * (5.0 + energy * 4.0) + phase + side * 1.4;
			float wave_z = sin(wave_t) * (0.24 + 0.24 * energy);
			float wave_x = sin(wave_t * 0.63 + side * 0.9) * (0.14 + 0.12 * energy);
			float pump_y = max(0.0, sin(TIME * (3.2 + energy * 3.0) + phase + side * 0.6)) * 0.055 * energy;

			vec2 rxy = rot2(rel.xy, wave_z);
			rel.xy = rxy;
			vec2 ryz = rot2(rel.yz, wave_x);
			rel.yz = ryz;
			pos = pivot + rel + vec3(0.0, pump_y, 0.0);

			vec2 nxy = rot2(nrm.xy, wave_z);
			nrm.xy = nxy;
			vec2 nyz = rot2(nrm.yz, wave_x);
			nrm.yz = nyz;
		} else {
			// Lowered arm: +2.45 rad left (-X) / -2.45 rad right (+X) brings hands cleanly outside hips
			// (|x| ~= 0.25..0.28 m, y ~= 0.88..0.94 m) while gentle mid-arm arc keeps elbows clear of ribs.
			float idle_sway_z = sin(TIME * 1.4 + phase + side * 1.1) * 0.045;
			float idle_sway_x = sin(TIME * 1.1 + phase * 0.7 + side * 0.9) * 0.035;
			float drop_z = -side_sign * 2.45 + idle_sway_z;
			float pitch_x = (is_watcher ? -0.25 : -0.10) + idle_sway_x;

			vec2 rxy = rot2(rel.xy, drop_z);
			rel.xy = rxy;
			float arm_frac = clamp(-rel.y / 0.42, 0.0, 1.0);
			rel.x += side_sign * 0.04 * sin(arm_frac * 3.14159265);
			vec2 ryz = rot2(rel.yz, pitch_x);
			rel.yz = ryz;
			pos = pivot + rel;

			vec2 nxy = rot2(nrm.xy, drop_z);
			nrm.xy = nxy;
			vec2 nyz = rot2(nrm.yz, pitch_x);
			nrm.yz = nyz;
		}
	}

	// 2. Upper-body forward/back cheering lean & subtle torso twist
	float upper_w = smoothstep(0.76, 1.04, pos.y);
	if (upper_w > 0.001) {
		float lean_mul = is_watcher ? 0.35 : (is_both_up ? 1.0 : 0.70);
		float twist = sin(TIME * (1.8 + energy * 1.6) + phase * 0.87) * (0.09 + 0.09 * energy) * upper_w * lean_mul;
		float lean = sin(TIME * (2.6 + energy * 2.2) + phase * 1.31) * (0.05 + 0.06 * energy) * upper_w * lean_mul;

		vec2 txz = rot2(pos.xz, twist);
		pos.xz = txz;
		vec2 ntxz = rot2(nrm.xz, twist);
		nrm.xz = ntxz;

		vec3 hip_rel = pos - vec3(0.0, 0.84, 0.0);
		vec2 lyz = rot2(hip_rel.yz, lean);
		hip_rel.yz = lyz;
		pos = hip_rel + vec3(0.0, 0.84, 0.0);
		vec2 nlyz = rot2(nrm.yz, lean);
		nrm.yz = nlyz;
	}

	// 3. Enthusiastic celebratory head bob (attentive nod for relaxed watchers)
	if (mask > 0.84) {
		float nod_mul = is_watcher ? 0.45 : 1.0;
		float nod = sin(TIME * (4.4 + energy * 3.1) + phase * 1.1) * 0.015 * energy * nod_mul;
		pos.y += nod;
	}

	// 4. Organic cheering hop/bounce lifted cleanly from grounded boot soles (y = 0.0)
	//    Full bounce only for both-arms fans; mild 45% bounce for one-arm; grounded sway for watchers.
	float hop_wave = max(0.0, sin(TIME * (3.2 + energy * 3.0) + phase));
	float bounce_mul = is_both_up ? 1.0 : (is_watcher ? 0.0 : 0.45);
	float jump = (hop_wave * hop_wave) * 0.14 * energy * bounce_mul;
	float width_var = mix(0.92, 1.09, hash11(p_seed * 13.7));
	float depth_var = mix(0.93, 1.07, hash11(p_seed * 17.3));
	float shoulder_var = mix(0.96, 1.06, hash11(p_seed * 29.1 + 0.4));
	float sx = mix(width_var, width_var * shoulder_var, smoothstep(0.84, 1.32, pos.y));
	pos *= vec3(sx, h_scale, depth_var);
	pos.y += jump;

	VERTEX = pos;
	NORMAL = normalize(nrm);

	// 5. Realistic outdoor spectator palette lookup per body part
	if (mask < 0.10) {
		float boot_v = hash11(p_seed * 11.3 + 0.5);
		v_part_col = mix(vec3(0.11, 0.09, 0.08), vec3(0.22, 0.15, 0.10), boot_v);
	} else if (mask < 0.32) {
		v_part_col = pick_trouser_color(p_seed);
	} else if (mask < 0.60) {
		v_part_col = sub > 0.5 ? pick_pack_color(p_seed) : pick_jacket_color(p_seed);
	} else if (mask < 0.82) {
		v_part_col = is_hand ? pick_skin_color(p_seed) : pick_jacket_color(p_seed) * 0.98;
	} else if (mask < 0.95) {
		v_part_col = pick_skin_color(p_seed);
	} else {
		v_part_col = pick_cap_color(p_seed);
	}
}

void fragment() {
	// Subtle fabric vertical fold/AO shading so crowds read crisply in sunlight
	float ao = mix(0.84, 1.04, clamp((v_local_y - 0.12) * 0.62, 0.0, 1.0));
	float shade = ao;
	if (v_mask >= 0.32 && v_mask < 0.60) {
		// Gentle horizontal micro-variation on jacket body
		shade *= 0.96 + 0.04 * sin(v_local_y * 28.0 + v_custom.r * 2.0);
	}
	ALBEDO = v_part_col * shade;

	if (v_mask < 0.10) {
		ROUGHNESS = 0.85;
		SPECULAR = 0.25;
	} else if (v_mask >= 0.82 && v_mask < 0.95) {
		ROUGHNESS = 0.62;
		SPECULAR = 0.35;
	} else {
		ROUGHNESS = 0.78;
		SPECULAR = 0.22;
	}
}
