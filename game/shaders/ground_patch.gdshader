shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Conforming ground overlays (fields, mud patches, craters, puddles, roads,
// rail ballast and site pads). Reuses the terrain blend recipes and adds a
// vertex-alpha edge feather with world-space noise so hard overlay polygons
// settle into the surrounding ground instead of ending in straight seams.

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
uniform sampler2D forest_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D forest_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D forest_roughness : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D forest_ao : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_roughness : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_ao : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D single_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D single_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D single_roughness : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D single_ao : filter_linear_mipmap_anisotropic, repeat_enable;

uniform vec4 grass_tint : source_color = vec4(0.35, 0.36, 0.26, 1.0);
uniform vec4 mud_tint : source_color = vec4(0.27, 0.24, 0.19, 1.0);
uniform vec4 dirt_tint : source_color = vec4(0.45, 0.38, 0.29, 1.0);
uniform vec4 rock_tint : source_color = vec4(0.36, 0.35, 0.32, 1.0);
uniform vec4 forest_tint : source_color = vec4(0.34, 0.31, 0.24, 1.0);
uniform vec4 distance_tint : source_color = vec4(0.50, 0.50, 0.47, 1.0);
uniform vec4 single_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);

uniform float detail_scale = 0.25;
uniform float macro_scale = 0.041;
uniform float mud_amount : hint_range(0.0, 1.0) = 0.34;
uniform float puddle_amount : hint_range(0.0, 1.0) = 0.10;
uniform float wetness : hint_range(0.0, 1.0) = 0.25;
uniform float rain_exposure : hint_range(0.0, 1.0) = 0.0;
uniform float normal_strength = 0.9;
uniform float macro_contrast = 0.16;
uniform float distance_fade = 0.0042;
uniform float distance_tint_strength = 0.38;
uniform float sparkle = 0.18;
uniform float has_textures = 0.0;
uniform float has_normals = 0.0;
uniform float has_roughness = 0.0;
uniform float has_ao = 0.0;
uniform float has_rock = 0.0;
uniform float has_forest = 0.0;
uniform float env_maps = 0.0;
uniform float forest_amount : hint_range(0.0, 1.0) = 0.24;
uniform float outer_grass : hint_range(0.0, 1.0) = 0.0;
uniform float patch_opacity : hint_range(0.0, 1.0) = 1.0;
uniform float edge_noise_scale = 0.37;
uniform float single_mode = 0.0;
uniform float has_single = 0.0;
uniform float single_scale = 0.35;
uniform float single_roughness_scale = 1.0;

varying float v_alpha;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.7);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

vec2 rotate_noise(vec2 p) {
	return vec2(p.x * 0.80 - p.y * 0.60, p.x * 0.60 + p.y * 0.80);
}

float fbm2(vec2 p) {
	vec2 r = rotate_noise(p) + vec2(3.1, 1.7);
	float v = 0.0;
	v += 0.52 * value_noise(r);
	v += 0.28 * value_noise(rotate_noise(r * 2.03) + vec2(5.3, 1.7));
	v += 0.14 * value_noise(rotate_noise(r * 4.01) + vec2(-3.1, 7.9));
	v += 0.06 * value_noise(rotate_noise(r * 7.90) + vec2(1.3, -2.7));
	return v;
}

void vertex() {
	v_alpha = COLOR.a;
}

void fragment() {
	vec3 world_pos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 world_normal = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float slope = clamp(1.0 - world_normal.y, 0.0, 1.0);
	vec2 uv = world_pos.xz * detail_scale;
	vec2 macro_uv = world_pos.xz * macro_scale;
	vec2 macro_warp = vec2(
		fbm2(macro_uv * 0.61 + vec2(1.7, 4.2)),
		fbm2(macro_uv * 0.61 + vec2(8.3, 2.6))
	) - 0.5;
	vec2 warped_macro_uv = macro_uv + macro_warp * 1.05;
	float macro_a = fbm2(warped_macro_uv);
	float macro_b = fbm2(warped_macro_uv * 2.13 + vec2(13.7, 5.2));
	float macro_c = fbm2(warped_macro_uv * 0.46 + vec2(-4.1, 8.6));

	vec3 albedo = vec3(0.5);
	vec3 normal_map = vec3(0.5, 0.5, 1.0);
	float roughness = 0.9;
	float surface_ao = 0.9;
	if (single_mode > 0.5) {
		vec3 single_col = single_tint.rgb;
		if (has_single > 0.5) {
			vec2 suv = world_pos.xz * single_scale;
			single_col *= texture(single_albedo, suv).rgb;
			normal_map = texture(single_normal, suv).rgb;
			roughness = texture(single_roughness, suv).r * single_roughness_scale;
			surface_ao = texture(single_ao, suv).r;
		} else {
			single_col = single_tint.rgb * mix(0.86, 1.06, macro_a);
			roughness = 0.86;
			surface_ao = 0.9;
		}
		albedo = single_col * mix(0.90, 1.08, macro_b);
		normal_map = mix(vec3(0.5, 0.5, 1.0), normal_map, 0.75);
	} else {
		vec2 mud_uv = world_pos.xz * detail_scale * 1.11 + vec2(0.13, 0.31);
		vec2 dirt_uv = world_pos.xz * detail_scale * 0.84 + vec2(0.47, 0.19);
		vec2 forest_uv = world_pos.xz * detail_scale * 0.93 + vec2(0.21, 0.57);
		vec3 grass_alb = vec3(1.0);
		vec3 mud_alb = vec3(1.0);
		vec3 dirt_alb = vec3(1.0);
		vec3 forest_alb = vec3(1.0);
		vec3 grass_n = vec3(0.5, 0.5, 1.0);
		vec3 mud_n = vec3(0.5, 0.5, 1.0);
		vec3 dirt_n = vec3(0.5, 0.5, 1.0);
		vec3 forest_n = vec3(0.5, 0.5, 1.0);
		float grass_r = 0.86;
		float mud_r = 0.68;
		float dirt_r = 0.90;
		float forest_r = 0.88;
		float grass_a = 0.94;
		float mud_a = 0.92;
		float dirt_a = 0.95;
		float forest_a = 0.94;
		if (has_textures > 0.5) {
			grass_alb = texture(grass_albedo, uv).rgb;
			mud_alb = texture(mud_albedo, mud_uv).rgb;
			dirt_alb = texture(dirt_albedo, dirt_uv).rgb;
			if (has_forest > 0.5) {
				forest_alb = texture(forest_albedo, forest_uv).rgb;
			}
		}
		if (has_normals > 0.5) {
			grass_n = texture(grass_normal, uv).rgb;
			mud_n = texture(mud_normal, mud_uv).rgb;
			dirt_n = texture(dirt_normal, dirt_uv).rgb;
			if (has_forest > 0.5) {
				forest_n = texture(forest_normal, forest_uv).rgb;
			}
		}
		if (has_roughness > 0.5) {
			grass_r = texture(grass_roughness, uv).r;
			mud_r = texture(mud_roughness, mud_uv).r;
			dirt_r = texture(dirt_roughness, dirt_uv).r;
			if (has_forest > 0.5) {
				forest_r = texture(forest_roughness, forest_uv).r;
			}
		}
		if (has_ao > 0.5) {
			grass_a = texture(grass_ao, uv).r;
			mud_a = texture(mud_ao, mud_uv).r;
			dirt_a = texture(dirt_ao, dirt_uv).r;
			if (has_forest > 0.5) {
				forest_a = texture(forest_ao, forest_uv).r;
			}
		}
		vec3 grass_col = grass_alb * grass_tint.rgb * mix(1.0 - macro_contrast, 1.0 + macro_contrast, macro_a);
		vec3 mud_col = mud_alb * mud_tint.rgb * mix(0.86, 1.12, macro_c);
		vec3 dirt_col = dirt_alb * dirt_tint.rgb * mix(0.88, 1.10, macro_b);
		vec3 forest_col = forest_alb * forest_tint.rgb * mix(0.86, 1.10, macro_c);
		vec3 rock_col = mix(dirt_col, vec3(dot(dirt_col, vec3(0.33))), 0.55) * rock_tint.rgb;
		vec3 rock_n = mix(dirt_n, mud_n, 0.45);
		float rock_r = min(0.96, 0.90 + slope * 0.05);
		float rock_a = mix(dirt_a, mud_a, 0.45);
		if (has_rock > 0.5) {
			vec3 tri_w = pow(abs(world_normal), vec3(4.0));
			tri_w /= max(tri_w.x + tri_w.y + tri_w.z, 0.0001);
			vec2 rock_uv_x = world_pos.zy * detail_scale * 0.72;
			vec2 rock_uv_y = world_pos.xz * detail_scale * 0.72;
			vec2 rock_uv_z = world_pos.xy * detail_scale * 0.72;
			vec3 rock_alb = texture(rock_albedo, rock_uv_x).rgb * tri_w.x
				+ texture(rock_albedo, rock_uv_y).rgb * tri_w.y
				+ texture(rock_albedo, rock_uv_z).rgb * tri_w.z;
			rock_col = rock_alb * rock_tint.rgb * mix(0.86, 1.06, macro_c);
			vec3 rn_x = texture(rock_normal, rock_uv_x).rgb;
			vec3 rn_y = texture(rock_normal, rock_uv_y).rgb;
			vec3 rn_z = texture(rock_normal, rock_uv_z).rgb;
			rock_n = normalize(vec3((rn_x.xy * tri_w.x + rn_z.xy * tri_w.z + rn_y.xy * tri_w.y) * 2.0 - 1.0, 1.0)) * 0.5 + 0.5;
			rock_r = texture(rock_roughness, rock_uv_y).r * tri_w.y
				+ texture(rock_roughness, rock_uv_x).r * tri_w.x
				+ texture(rock_roughness, rock_uv_z).r * tri_w.z;
			rock_a = texture(rock_ao, rock_uv_y).r * tri_w.y
				+ texture(rock_ao, rock_uv_x).r * tri_w.x
				+ texture(rock_ao, rock_uv_z).r * tri_w.z;
		}
		float forest_noise = fbm2(macro_uv * 1.37 + vec2(7.3, 2.1)) * 0.55 + macro_c * 0.45;
		float forest_weight = smoothstep(0.46, 0.80, forest_noise) * forest_amount;
		forest_weight *= (1.0 - outer_grass * 0.82) * (1.0 - smoothstep(0.18, 0.42, slope));
		albedo = mix(grass_col, forest_col, forest_weight);
		normal_map = mix(grass_n, forest_n, forest_weight);
		roughness = mix(grass_r, forest_r, forest_weight);
		surface_ao = mix(grass_a, forest_a, forest_weight);
		float mud_weight = smoothstep(0.46, 0.86, macro_b + slope * 0.55);
		mud_weight = clamp(mud_weight + smoothstep(0.50, 0.92, macro_c) * mud_amount * 0.45, 0.0, 1.0);
		mud_weight *= mix(0.55, 1.0, mud_amount);
		mud_weight *= mix(1.0, 0.55, outer_grass);
		mud_weight *= (1.0 - forest_weight * 0.55);
		albedo = mix(albedo, mud_col, mud_weight);
		normal_map = mix(normal_map, mud_n, mud_weight);
		roughness = mix(roughness, mud_r, mud_weight);
		surface_ao = mix(surface_ao, mud_a, mud_weight);
		float dirt_weight = clamp(smoothstep(0.52, 0.94, macro_a) * 0.34 + slope * 0.70, 0.0, 1.0);
		dirt_weight *= mix(1.0, 0.5, outer_grass * 0.5);
		dirt_weight *= (1.0 - forest_weight * 0.45);
		albedo = mix(albedo, dirt_col, dirt_weight);
		normal_map = mix(normal_map, dirt_n, dirt_weight);
		roughness = mix(roughness, dirt_r, dirt_weight);
		surface_ao = mix(surface_ao, dirt_a, dirt_weight);
		float rock_weight = smoothstep(0.17, 0.44, slope);
		rock_weight = clamp(rock_weight + smoothstep(0.64, 0.90, macro_b) * slope * 1.2, 0.0, 1.0);
		rock_weight *= mix(0.70, 1.0, has_rock);
		albedo = mix(albedo, rock_col, rock_weight);
		normal_map = mix(normal_map, rock_n, rock_weight);
		roughness = mix(roughness, rock_r, rock_weight);
		surface_ao = mix(surface_ao, rock_a, rock_weight);
	}

	float wet = clamp(wetness, 0.0, 1.0);
	albedo *= mix(1.10, 0.72, wet * 0.70);
	roughness = mix(roughness, roughness * 0.40, wet * 0.74);
	roughness = clamp(roughness, 0.22, 0.98);

	float flat_mask = smoothstep(0.16, 0.015, slope);
	float puddle_noise = fbm2(warped_macro_uv * 0.52 + vec2(3.7, 1.9));
	float puddle_mask = smoothstep(0.54, 0.80, puddle_noise) * puddle_amount * flat_mask;
	puddle_mask *= mix(0.55, 1.0, wet);
	vec3 puddle_tint = albedo * 0.38 + vec3(0.025, 0.035, 0.042);
	albedo = mix(albedo, puddle_tint, puddle_mask);
	roughness = mix(roughness, 0.075, puddle_mask);

	float view_dist = length(VERTEX);
	float dist_f = (1.0 - exp(-view_dist * distance_fade)) * distance_tint_strength;
	albedo = mix(albedo, distance_tint.rgb, dist_f);
	float micro_ao = mix(0.84, 1.0, macro_a) * mix(0.42, 1.0, clamp(surface_ao, 0.0, 1.0));

	float feather = clamp(v_alpha, 0.0, 1.0);
	float edge_noise = fbm2(world_pos.xz * edge_noise_scale + vec2(2.3, 8.1));
	float edge_gain = 0.72 + edge_noise * 0.56;
	float edge_fade = smoothstep(0.0, 0.92, feather * edge_gain);
	ALPHA = clamp(edge_fade * patch_opacity, 0.0, 1.0);

	ALBEDO = clamp(albedo, vec3(0.012), vec3(0.92));
	ROUGHNESS = roughness;
	METALLIC = mix(0.0, 0.12, puddle_mask);
	SPECULAR = mix(0.38, 0.78, puddle_mask) + wet * 0.10;
	AO = clamp(mix(micro_ao, 0.70, puddle_mask), 0.22, 1.0);
	NORMAL_MAP = normal_map;
	NORMAL_MAP_DEPTH = mix(normal_strength, normal_strength * 0.25, puddle_mask);
}
