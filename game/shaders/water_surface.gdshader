shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Shallow battlefield water (pond/creek/puddles/crater pools). Uses scrolling
// normal ripples, fresnel-weighted sky reflection, weather wetness and optional
// rain rings. Falls back to flat muted water colours if textures are missing.

uniform sampler2D water_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D water_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D water_roughness : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 shallow_color : source_color = vec4(0.24, 0.26, 0.25, 1.0);
uniform vec4 deep_color : source_color = vec4(0.075, 0.095, 0.105, 1.0);
uniform vec4 sky_reflection_tint : source_color = vec4(0.55, 0.60, 0.63, 1.0);
uniform vec4 mud_tint : source_color = vec4(0.22, 0.19, 0.15, 1.0);
uniform float detail_scale = 0.35;
uniform float opacity : hint_range(0.3, 1.0) = 0.82;
uniform float ripple_strength : hint_range(0.0, 1.0) = 0.45;
uniform float ripple_speed = 0.18;
uniform float normal_strength = 0.75;
uniform float wetness : hint_range(0.0, 1.0) = 0.5;
uniform float rain_ripples : hint_range(0.0, 1.0) = 0.0;
uniform float flow_x = 0.045;
uniform float flow_z = 0.02;
uniform float murk : hint_range(0.0, 1.0) = 0.45;
uniform float has_textures = 0.0;
uniform float has_normals = 0.0;
uniform float has_roughness = 0.0;

varying float v_alpha;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.7);
	return fract(p.x * p.y);
}

void vertex() {
	v_alpha = COLOR.a;
	vec3 world_v = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float wave = sin(world_v.x * 1.45 + TIME * ripple_speed * 7.0)
		+ sin(world_v.z * 1.83 - TIME * ripple_speed * 5.6)
		+ 0.5 * sin((world_v.x + world_v.z) * 2.7 + TIME * ripple_speed * 9.0);
	VERTEX.y += wave * 0.006 * ripple_strength;
}

void fragment() {
	vec3 world_pos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);

	vec2 base_uv = world_pos.xz * detail_scale;
	vec2 uv1 = base_uv + vec2(TIME * flow_x, TIME * flow_z);
	vec2 uv2 = base_uv * 1.73 - vec2(TIME * flow_x * 0.7, TIME * flow_z * 0.85) + vec2(0.37, 0.61);

	vec3 tinted_shallow = shallow_color.rgb;
	vec3 tinted_deep = deep_color.rgb;
	vec3 normal_map = vec3(0.5, 0.5, 1.0);
	float tex_rough = 0.20;
	if (has_textures > 0.5) {
		vec3 alb = texture(water_albedo, uv1 * 0.6).rgb;
		tinted_shallow *= mix(vec3(1.0), alb * 1.05, 0.50);
		tinted_deep *= mix(vec3(1.0), alb * 0.92, 0.36);
	}
	if (has_normals > 0.5) {
		vec3 n1 = texture(water_normal, uv1).rgb;
		vec3 n2 = texture(water_normal, uv2).rgb;
		normal_map = normalize(vec3((n1.xy + n2.xy) - 1.0, n1.z * n2.z));
	}
	if (has_roughness > 0.5) {
		tex_rough = clamp(texture(water_roughness, uv1 * 0.6 + vec2(0.11, 0.27)).r * 1.35, 0.06, 0.42);
	}

	// Faint procedural ripple so water still moves without textures. Keep the
	// colour modulation broad and low-contrast so it does not read as a grid.
	float wave_a = sin(world_pos.x * 0.42 + world_pos.z * 0.23 + TIME * ripple_speed * 1.6);
	float wave_b = sin(world_pos.z * 0.36 - world_pos.x * 0.19 - TIME * ripple_speed * 1.1 + 1.7);
	float noise_a = wave_a * 0.55 + wave_b * 0.45;
	float noise_b = wave_b;
	normal_map = normalize(normal_map + vec3(wave_a * 0.035 * ripple_strength, wave_b * 0.035 * ripple_strength, 0.0));

	// Rain rings disturb the surface and lift specular sparkles.
	if (rain_ripples > 0.01) {
		vec2 cell = floor(world_pos.xz * 2.4);
		vec2 local = fract(world_pos.xz * 2.4) - 0.5;
		float phase = fract(TIME * 1.3 + hash21(cell) * 6.0);
		float ring = sin((length(local) - phase * 0.5) * 34.0) * (1.0 - phase) * smoothstep(0.5, 0.15, length(local));
		normal_map.x += ring * 0.10 * rain_ripples;
		normal_map.y += ring * 0.08 * rain_ripples;
		normal_map = normalize(normal_map);
	}

	float depth_mix = clamp(0.40 + noise_a * 0.07 + murk * 0.32, 0.0, 1.0);
	vec3 water_col = mix(tinted_shallow, tinted_deep, depth_mix);
	water_col = mix(water_col, mud_tint.rgb, murk * 0.35 * (1.0 - fresnel));

	// Fake sky reflection: a restrained fresnel-weighted cool tint that reads as
	// wet sky sheen without turning the surface into a pale mirror.
	vec3 reflection = sky_reflection_tint.rgb * (0.022 + fresnel * 0.20 + fresnel * fresnel * 0.14);
	water_col += reflection;

	vec3 n_view = normalize(NORMAL);
	float facing = clamp(dot(n_view, normalize(VIEW)), 0.0, 1.0);
	float edge_fade = smoothstep(0.0, 0.16, facing);

	ALBEDO = clamp(water_col, vec3(0.01), vec3(0.62));
	float water_rough = mix(tex_rough, tex_rough * 0.55 + 0.03, fresnel);
	water_rough = mix(water_rough, 0.36, murk * 0.20);
	ROUGHNESS = clamp(water_rough - wetness * 0.015 + murk * 0.05 + (1.0 - facing) * 0.08, 0.045, 0.58);
	METALLIC = 0.0;
	SPECULAR = 0.45;
	AO = 0.85;
	NORMAL_MAP = normal_map;
	NORMAL_MAP_DEPTH = normal_strength;
	ALPHA = clamp((opacity + fresnel * 0.10 + (1.0 - edge_fade) * 0.10) * clamp(v_alpha, 0.0, 1.0), 0.0, 0.96);
}
