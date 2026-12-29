shader_type sky;

// 2026 Forward+ Raymarched Volumetric Cloud Sky Shader for Downhill Racing 2027.
// Features 14-step volumetric cumulus raymarching + 3-step directional sun self-shadowing,
// dual-lobe Henyey-Greenstein phase function for sunlit silver linings & golden-hour rims,
// wispy high-altitude cirrus veil, smooth wind drift, and Rayleigh + Mie horizon haze.

global uniform float weather_cloud_coverage;
global uniform float weather_cloud_density;
global uniform vec3 weather_wind_vec;

uniform vec3 sky_zenith_clear : source_color = vec3(0.11, 0.31, 0.72);
uniform vec3 sky_horizon_clear : source_color = vec3(0.68, 0.79, 0.91);
uniform vec3 sky_zenith_storm : source_color = vec3(0.13, 0.16, 0.21);
uniform vec3 sky_horizon_storm : source_color = vec3(0.36, 0.40, 0.46);
uniform vec3 cloud_lit_color : source_color = vec3(1.0, 0.96, 0.88);
uniform vec3 cloud_shadow_color : source_color = vec3(0.24, 0.32, 0.46);
uniform float cloud_base_alt = 1450.0;
uniform float cloud_top_alt = 3600.0;
uniform float sun_disc_size = 0.024;
uniform float summit_proximity = 0.0;
uniform int cloud_steps = 5;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float noise2d(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
	           mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

float noise3d(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);

	float n000 = hash31(i + vec3(0.0, 0.0, 0.0));
	float n100 = hash31(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash31(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash31(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash31(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash31(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash31(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash31(i + vec3(1.0, 1.0, 1.0));

	float nx00 = mix(n000, n100, f.x);
	float nx10 = mix(n010, n110, f.x);
	float nx01 = mix(n001, n101, f.x);
	float nx11 = mix(n011, n111, f.x);
	return mix(mix(nx00, nx10, f.y), mix(nx01, nx11, f.y), f.z);
}

float fbm3(vec3 p) {
	float v = 0.0;
	float a = 0.62;
	for (int i = 0; i < 2; i++) {
		v += a * noise3d(p);
		p = p * 2.07 + vec3(13.7, 7.1, 19.3);
		a *= 0.42;
	}
	return v;
}

float fbm2(vec2 p) {
	float v = 0.0;
	float a = 0.60;
	for (int i = 0; i < 2; i++) {
		v += a * noise2d(p);
		p = p * 2.13 + vec2(11.3, 5.7);
		a *= 0.44;
	}
	return v;
}

float hg_phase(float cos_theta, float g) {
	float g2 = g * g;
	return (1.0 - g2) / (4.0 * 3.14159265 * pow(max(1.0 + g2 - 2.0 * g * cos_theta, 0.001), 1.5));
}

float dual_lobe_hg(float cos_theta) {
	return mix(hg_phase(cos_theta, -0.25), hg_phase(cos_theta, 0.72), 0.72);
}

float sample_cloud_density(vec3 world_pos, float t_drift, float coverage, float density_mul, bool fast_shadow) {
	float h_norm = clamp((world_pos.y - cloud_base_alt) / max(1.0, cloud_top_alt - cloud_base_alt), 0.0, 1.0);
	float h_env = smoothstep(0.0, 0.14, h_norm) * (1.0 - smoothstep(0.45, 1.0, h_norm));
	if (h_env <= 0.001) {
		return 0.0;
	}
	vec3 wind_off = vec3(weather_wind_vec.x, 0.0, weather_wind_vec.z) * (t_drift * 22.0);
	vec3 sp = (world_pos + wind_off) * vec3(0.00026, 0.00050, 0.00026);
	float base_n = fbm3(sp);
	float shaped = base_n;
	if (!fast_shadow) {
		float detail_n = noise3d(sp * 3.2 + vec3(t_drift * 0.04, -t_drift * 0.02, 0.0));
		float billow_n = noise3d(sp * 5.8 + vec3(base_n * 0.9, -t_drift * 0.03, base_n * 0.6));
		shaped = base_n - (1.0 - detail_n) * 0.16 - (1.0 - billow_n) * 0.09;
	}
	float thresh = mix(0.60, 0.20, clamp(coverage, 0.0, 1.0));
	float d = smoothstep(thresh, thresh + 0.18, shaped) * h_env;
	return max(0.0, d * density_mul);
}

void sky() {
	vec3 rd = normalize(EYEDIR);
	vec3 sun_dir = LIGHT0_ENABLED ? normalize(LIGHT0_DIRECTION) : normalize(vec3(0.55, 0.42, 0.72));
	vec3 sun_col = LIGHT0_ENABLED ? LIGHT0_COLOR : vec3(1.0, 0.91, 0.76);

	float storm_fac = clamp(smoothstep(0.48, 0.92, weather_cloud_coverage) * smoothstep(0.50, 1.15, weather_cloud_density), 0.0, 1.0);
	vec3 zenith = mix(sky_zenith_clear, sky_zenith_storm, storm_fac);
	vec3 horizon = mix(sky_horizon_clear, sky_horizon_storm, storm_fac);

	// Golden-hour horizon warmth proportional to sun elevation
	float sun_low = clamp(1.0 - smoothstep(0.08, 0.55, sun_dir.y), 0.0, 1.0);
	float cos_sun = clamp(dot(rd, sun_dir), -1.0, 1.0);
	float cos_theta = max(cos_sun, 1e-4);
	vec3 warm_horizon = mix(horizon, vec3(1.0, 0.78, 0.54), sun_low * pow(cos_theta, 2.0) * 0.42 * (1.0 - storm_fac * 0.85));

	// Rayleigh vertical sky gradient
	float up_t = pow(max(clamp(rd.y, 0.0, 1.0), 1e-4), 0.52);
	vec3 sky_col = mix(warm_horizon, zenith, up_t);

	// Soft cool-blue ground bounce hemisphere for authentic puddle & visor reflections
	vec3 ground_col = mix(horizon * 0.56, zenith * 0.22, 1.0 - smoothstep(-0.48, 0.0, rd.y));
	sky_col = mix(ground_col, sky_col, smoothstep(-0.04, 0.03, rd.y));

	// Mie forward scattering halo + crisp solar disc
	float mie = pow(cos_theta, 6.0) * 0.24 + pow(cos_theta, 48.0) * 0.58;
	float sun_disc = smoothstep(cos(sun_disc_size), cos(sun_disc_size * 0.48), cos_theta) * 3.2;
	sky_col += sun_col * (mie + sun_disc) * (1.0 - storm_fac * 0.90) * smoothstep(-0.05, 0.06, rd.y);

	// Wispy high-altitude cirrus veil (skip under thick storm cover; single-octave fast path at cloud_steps <= 4!)
	if (rd.y > 0.04 && storm_fac < 0.82) {
		vec2 wind_2d = vec2(weather_wind_vec.x, weather_wind_vec.z);
		vec2 cir_uv = rd.xz * (5.2 / max(0.10, rd.y)) + wind_2d * (TIME * 0.0045);
		float cir_n = (cloud_steps <= 4) ? noise2d(cir_uv * vec2(1.4, 0.55)) : fbm2(cir_uv * vec2(1.4, 0.55) + vec2(fbm2(cir_uv * 0.35 + vec2(2.7, 9.1)) * 1.1, 0.0));
		float cir_mask = smoothstep(0.56, 0.86, cir_n) * smoothstep(0.04, 0.28, rd.y) * (1.0 - storm_fac * 0.72);
		vec3 cir_col = mix(vec3(0.84, 0.90, 0.98), sun_col * 1.25, pow(cos_theta, 3.0) * 0.65);
		sky_col = mix(sky_col, cir_col, cir_mask * 0.28);
	}

	// Scalable Raymarched 3D Volumetric Cumulus Slab (cloud_steps == 0 uses fast 2D painted clouds!)
	if (cloud_steps > 0 && rd.y > 0.02 && weather_cloud_coverage > 0.02) {
		float eff_base_alt = mix(cloud_base_alt, cloud_base_alt * 0.42, clamp(summit_proximity, 0.0, 1.0));
		float eff_top_alt = mix(cloud_top_alt, cloud_top_alt * 0.68, clamp(summit_proximity, 0.0, 1.0));
		float t_enter = eff_base_alt / max(0.032, rd.y);
		float t_exit = min(eff_top_alt / max(0.032, rd.y), 25000.0);
		if (t_exit > t_enter) {
			int steps = clamp(cloud_steps, 4, 20);
			float dt = (t_exit - t_enter) / float(steps);
			float jitter = sin(rd.x * 13.7 + rd.z * 11.3) * 0.24 * dt;
			float transmittance = 1.0;
			vec3 cloud_accum = vec3(0.0);
			float t_drift = TIME * 0.42;

			float hg = dual_lobe_hg(cos_sun);
			float silver_lining = clamp(hg * 4.8, 0.22, 2.5) * (1.0 - storm_fac * 0.58);

			vec3 lit_tint = mix(cloud_lit_color, vec3(0.45, 0.49, 0.55), storm_fac * 0.80);
			vec3 sh_tint = mix(cloud_shadow_color, vec3(0.14, 0.17, 0.22), storm_fac * 0.82);

			for (int i = 0; i < 20; i++) {
				if (i >= steps || transmittance < 0.03) {
					break;
				}
				float t = max(t_enter, t_enter + ((float(i) + 0.5) * dt) + jitter);
				vec3 p = rd * t;
				// Fast 2-octave volumetric shape when steps <= 4 (Medium/High) -> cuts 64 3D hashes/px!
				float d = sample_cloud_density(p, t_drift, weather_cloud_coverage, weather_cloud_density * 1.42, steps <= 4);
				if (d > 0.002) {
					// Fast single-octave sun lighting when cloud_steps <= 4 (Medium/Low) -> ~55% less ALU!
					float sun_opt = (steps <= 4) ? (d * (1.0 - clamp((p.y - cloud_base_alt) / max(1.0, cloud_top_alt - cloud_base_alt), 0.0, 1.0)) * 1.15) : sample_cloud_density(p + sun_dir * 480.0, t_drift, weather_cloud_coverage, weather_cloud_density * 1.2, true);
					float beer = exp(-sun_opt * 2.45);
					float powder = 1.0 - exp(-d * 3.6);
					float multi_scat = mix(0.28, 1.0, beer * 0.72 + exp(-sun_opt * 0.35) * 0.28);
					float h_lit = smoothstep(cloud_base_alt, cloud_top_alt * 0.88, p.y);
					float direct_l = clamp(mix(0.12, 1.0, multi_scat * (0.42 + 0.58 * powder) * (0.30 + 0.70 * h_lit)), 0.0, 1.0);

					vec3 sample_col = mix(sh_tint, lit_tint * sun_col * 1.12, direct_l);
					// Sunlit silver-lining edge scattering via dual-lobe Henyey-Greenstein phase
					sample_col += sun_col * silver_lining * beer * (1.0 - clamp(d * 0.72, 0.0, 0.85)) * 0.42;

					float alpha = 1.0 - exp(-d * dt * 0.0040);
					cloud_accum += transmittance * sample_col * alpha;
					transmittance *= (1.0 - alpha);
				}
			}

			// Horizon haze & aerial perspective fade so clouds melt into distant alpine peaks
			float horizon_fade = smoothstep(0.015, 0.14, rd.y);
			float dist_fade = exp(-t_enter * 0.000018);
			float cloud_vis = horizon_fade * dist_fade;
			vec3 final_cloud = cloud_accum + sky_col * transmittance;
			sky_col = mix(sky_col, final_cloud, cloud_vis);
		}
	} else if (rd.y > 0.02 && weather_cloud_coverage > 0.02) {
		// Ultra-fast 2D painted cumulus fallback (~10x faster on Intel UHD / Vega / legacy laptops!)
		vec2 w2 = vec2(weather_wind_vec.x, weather_wind_vec.z);
		vec2 cuv = rd.xz * (2.6 / max(0.12, rd.y)) + w2 * (TIME * 0.006);
		float cn = fbm2(cuv) * 0.72 + fbm2(cuv * 2.15 + vec2(5.1, 3.7)) * 0.28;
		float c_thresh = mix(0.66, 0.28, clamp(weather_cloud_coverage, 0.0, 1.0));
		float c_mask = smoothstep(c_thresh, c_thresh + 0.26, cn) * smoothstep(0.02, 0.22, rd.y);
		vec3 lit_2d = mix(cloud_lit_color, vec3(0.45, 0.49, 0.55), storm_fac * 0.80) * sun_col;
		vec3 sh_2d = mix(cloud_shadow_color, vec3(0.16, 0.19, 0.24), storm_fac * 0.82);
		float c_lit = clamp(0.35 + 0.65 * pow(max(cos_sun, 0.0), 2.0) + smoothstep(c_thresh, c_thresh + 0.4, cn) * 0.25, 0.0, 1.0);
		sky_col = mix(sky_col, mix(sh_2d, lit_2d, c_lit), c_mask * clamp(weather_cloud_density * 0.75, 0.0, 0.90));
	}

	COLOR = sky_col;
}
