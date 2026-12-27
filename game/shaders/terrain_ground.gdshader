shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// World-space ground/terrain shader: blends grass/mud/dirt by low-frequency
// macro noise and slope, breaks tile repetition with large macro variation,
// darkens and glosses the surface with weather wetness, adds standing-water
// sheen in flat hollows and tints distant terrain toward the horizon haze.
// Texture uniforms bind the existing game/assets/textures PNGs; when absent
// (or has_textures == 0) flat palette tints keep the ground readable.

uniform sampler2D grass_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_roughness : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_roughness : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_roughness : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_ao : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_ao : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_ao : filter_linear_mipmap_anisotropic, repeat_enable;

uniform vec4 grass_tint : source_color = vec4(0.35, 0.36, 0.26, 1.0);
uniform vec4 mud_tint : source_color = vec4(0.27, 0.24, 0.19, 1.0);
uniform vec4 dirt_tint : source_color = vec4(0.45, 0.38, 0.29, 1.0);
uniform vec4 rock_tint : source_color = vec4(0.36, 0.35, 0.32, 1.0);
uniform vec4 distance_tint : source_color = vec4(0.50, 0.50, 0.47, 1.0);

uniform float detail_scale = 0.25;
uniform float macro_scale = 0.041;
uniform float mud_amount : hint_range(0.0, 1.0) = 0.34;
uniform float puddle_amount : hint_range(0.0, 1.0) = 0.10;
uniform float wetness : hint_range(0.0, 1.0) = 0.25;
uniform float rain_exposure : hint_range(0.0, 1.0) = 0.0;
uniform float normal_strength = 0.9;
uniform float macro_contrast = 0.26;
uniform float distance_fade = 0.0042;
uniform float distance_tint_strength = 0.38;
uniform float sparkle = 0.18;
uniform float has_textures = 0.0;
uniform float has_normals = 0.0;
uniform float has_roughness = 0.0;
uniform float has_ao = 0.0;
uniform float outer_grass : hint_range(0.0, 1.0) = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.7);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm2(vec2 p) {
	float v = 0.0;
	v += 0.55 * value_noise(p);
	v += 0.30 * value_noise(p * 2.07 + vec2(4.1, 9.2));
	v += 0.15 * value_noise(p * 4.11 + vec2(-7.3, 3.4));
	return v;
}

void fragment() {
	vec3 world_pos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 world_normal = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float slope = clamp(1.0 - world_normal.y, 0.0, 1.0);

	vec2 uv = world_pos.xz * detail_scale;
	vec2 macro_uv = world_pos.xz * macro_scale;

	float macro_a = fbm2(macro_uv);
	float macro_b = fbm2(macro_uv * 2.13 + vec2(13.7, 5.2));
	float macro_c = fbm2(macro_uv * 0.46 + vec2(-4.1, 8.6));

	vec3 grass_alb = vec3(1.0);
	vec3 mud_alb = vec3(1.0);
	vec3 dirt_alb = vec3(1.0);
	vec3 grass_n = vec3(0.5, 0.5, 1.0);
	vec3 mud_n = vec3(0.5, 0.5, 1.0);
	vec3 dirt_n = vec3(0.5, 0.5, 1.0);
	float grass_r = 0.86;
	float mud_r = 0.68;
	float dirt_r = 0.90;
	float grass_a = 0.94;
	float mud_a = 0.92;
	float dirt_a = 0.95;
	vec2 mud_uv = uv * 1.1 + vec2(0.13, 0.31);
	vec2 dirt_uv = uv * 0.85 + vec2(0.47, 0.19);
	if (has_textures > 0.5) {
		grass_alb = texture(grass_albedo, uv).rgb;
		mud_alb = texture(mud_albedo, mud_uv).rgb;
		dirt_alb = texture(dirt_albedo, dirt_uv).rgb;
	}
	if (has_normals > 0.5) {
		grass_n = texture(grass_normal, uv).rgb;
		mud_n = texture(mud_normal, mud_uv).rgb;
		dirt_n = texture(dirt_normal, dirt_uv).rgb;
	}
	if (has_roughness > 0.5) {
		grass_r = texture(grass_roughness, uv).r;
		mud_r = texture(mud_roughness, mud_uv).r;
		dirt_r = texture(dirt_roughness, dirt_uv).r;
	}
	if (has_ao > 0.5) {
		grass_a = texture(grass_ao, uv).r;
		mud_a = texture(mud_ao, mud_uv).r;
		dirt_a = texture(dirt_ao, dirt_uv).r;
	}

	vec3 grass_col = grass_alb * grass_tint.rgb;
	vec3 mud_col = mud_alb * mud_tint.rgb;
	vec3 dirt_col = dirt_alb * dirt_tint.rgb;
	vec3 rock_col = mix(dirt_col, vec3(dot(dirt_col, vec3(0.33))), 0.55) * rock_tint.rgb;

	// Macro mottling breaks visible tiling across fields.
	float tone = mix(1.0 - macro_contrast, 1.0 + macro_contrast, macro_a);
	grass_col *= tone;
	mud_col *= mix(0.86, 1.12, macro_c);
	dirt_col *= mix(0.88, 1.10, macro_b);

	float mud_weight = smoothstep(0.56 - mud_amount * 0.34, 0.84 - mud_amount * 0.30, macro_b + slope * 0.55);
	mud_weight = clamp(mud_weight + smoothstep(0.55, 0.9, macro_c) * mud_amount * 0.55, 0.0, 1.0);
	// Outer terrain stays grassier away from the playable lane.
	mud_weight *= mix(1.0, 0.55, outer_grass);

	vec3 albedo = mix(grass_col, mud_col, mud_weight);
	vec3 normal_map = mix(grass_n, mud_n, mud_weight);
	float surface_rough = mix(grass_r, mud_r, mud_weight);
	float surface_ao = mix(grass_a, mud_a, mud_weight);

	float dirt_weight = clamp(smoothstep(0.60, 0.86, macro_a) * 0.42 + slope * 0.9, 0.0, 1.0);
	dirt_weight *= mix(1.0, 0.5, outer_grass * 0.5);
	albedo = mix(albedo, dirt_col, dirt_weight);
	normal_map = mix(normal_map, dirt_n, dirt_weight);
	surface_rough = mix(surface_rough, dirt_r, dirt_weight);
	surface_ao = mix(surface_ao, dirt_a, dirt_weight);

	float rock_weight = clamp(smoothstep(0.28, 0.58, slope), 0.0, 1.0);
	albedo = mix(albedo, rock_col, rock_weight * 0.65);
	normal_map = mix(normal_map, mix(dirt_n, mud_n, 0.45), rock_weight * 0.5);
	surface_rough = mix(surface_rough, min(0.96, surface_rough + 0.06), rock_weight * 0.5);
	surface_ao *= mix(0.86, 1.0, rock_weight);

	// Rain/wetness darkens soil and lowers roughness; drier compacted ground
	// still catches a light sheen on rocks/slopes. Baked roughness/AO maps
	// drive the local wet/dry and crevice response.
	float wet = clamp(wetness, 0.0, 1.0);
	albedo *= mix(1.0, 0.62, wet * 0.70);
	float roughness = mix(surface_rough, surface_rough * 0.40, wet * 0.74);
	roughness = mix(roughness, 0.30, rock_weight * wet * 0.16);
	roughness = clamp(roughness, 0.22, 0.98);

	// Standing water in flat hollows: darken, gloss and add fine ripple normal.
	float flat_mask = smoothstep(0.16, 0.015, slope);
	float puddle_noise = fbm2(world_pos.xz * 0.17 + vec2(3.7, 1.9));
	float puddle_mask = smoothstep(0.58, 0.76, puddle_noise) * puddle_amount * flat_mask;
	puddle_mask *= mix(0.55, 1.0, wet);
	vec3 puddle_tint = albedo * 0.38 + vec3(0.025, 0.035, 0.042);
	albedo = mix(albedo, puddle_tint, puddle_mask);
	roughness = mix(roughness, 0.075, puddle_mask);

	// Subtle micro-normal sparkle on wet grains/frosted mud.
	float grain = (value_noise(world_pos.xz * 5.3 + vec2(TIME * 0.03, 0.0)) - 0.5) * sparkle * (1.0 - wet * 0.45);
	vec2 ripple = vec2(
		sin(world_pos.x * 3.1 + TIME * 1.4) + sin(world_pos.z * 2.3 - TIME * 1.1),
		cos(world_pos.z * 2.7 + TIME * 1.2) + cos(world_pos.x * 3.4 - TIME * 1.3)
	) * (0.012 * puddle_mask * 9.0);
	normal_map = clamp(normal_map + vec3(grain, ripple.x * 0.5 + grain * 0.6, ripple.y * 0.5), vec3(0.0), vec3(1.0));

	// Distance tint softens far hills toward the horizon haze.
	float view_dist = length(VERTEX);
	float dist_f = (1.0 - exp(-view_dist * distance_fade)) * distance_tint_strength;
	albedo = mix(albedo, distance_tint.rgb, dist_f);

	float micro_ao = mix(0.84, 1.0, macro_a) * mix(0.34, 1.0, clamp(surface_ao, 0.0, 1.0));
	ALBEDO = clamp(albedo, vec3(0.012), vec3(0.92));
	ROUGHNESS = roughness;
	METALLIC = mix(0.0, 0.12, puddle_mask);
	SPECULAR = mix(0.38, 0.78, puddle_mask) + wet * 0.10;
	AO = clamp(mix(micro_ao, 0.70, puddle_mask), 0.22, 1.0);
	NORMAL_MAP = normal_map;
	NORMAL_MAP_DEPTH = mix(normal_strength, normal_strength * 0.25, puddle_mask);
}
