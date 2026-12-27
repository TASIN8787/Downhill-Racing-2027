shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_lambert, specular_disabled;

// Ultra-lightweight LOD1 Tree Cross-Card Impostor Shader (90m - 560m, 12 tris/tree crown + 12 tris trunk!).
// Matches LOD0 foliage color, weather wetness & snow dusting at ~1/100th GPU cost.
global uniform float weather_snow_cover;
global uniform float weather_wetness;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 tint_color : source_color = vec3(0.92, 0.96, 0.90);

varying float v_height_t;

void vertex() {
	v_height_t = clamp(UV.y, 0.0, 1.0);
	// Soft upward-biased spherical normal so cross-cards never show flat dark seams
	NORMAL = normalize(vec3(VERTEX.x * 0.35, 0.85, VERTEX.z * 0.35));
}

void fragment() {
	vec4 tex = texture(albedo_tex, UV);
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = 0.36;

	float wet_g = clamp(weather_wetness, 0.0, 1.0);
	float snow_g = clamp(weather_snow_cover, 0.0, 1.0);
	vec3 col = tex.rgb * tint_color * mix(0.68, 1.05, 1.0 - v_height_t);
	col *= mix(1.0, 0.78, wet_g);

	float snow_w = clamp(snow_g * smoothstep(0.15, 0.70, 1.0 - v_height_t) * 0.82, 0.0, 0.85);
	ALBEDO = mix(col, vec3(0.90, 0.94, 0.98), snow_w);
	ROUGHNESS = 0.88;
}
