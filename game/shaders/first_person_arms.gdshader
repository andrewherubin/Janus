shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_metal_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec4 palette_tint : source_color = vec4(1.0);
uniform vec4 skin_tint : source_color = vec4(1.0);
uniform vec4 glove_tint : source_color = vec4(1.0);
uniform vec4 appearance_bias : source_color = vec4(1.0);
uniform float wetness = 0.0;
uniform float palette_strength = 0.58;
uniform float desaturation = 0.42;
uniform float skin_strength = 0.48;
uniform float glove_strength = 0.18;
uniform float normal_strength = 1.0;

void fragment() {
	vec4 base_sample = texture(albedo_tex, UV);
	vec3 base = base_sample.rgb;
	float lum = dot(base, vec3(0.2126, 0.7152, 0.0722));
	vec3 c = max(base, vec3(0.0001));
	float gb = c.g / c.b;
	float rb = c.r / c.b;
	float skin_score = smoothstep(1.02, 1.28, gb) * (1.0 - smoothstep(2.1, 3.0, gb)) * (1.0 - smoothstep(2.8, 4.0, rb)) * smoothstep(0.12, 0.30, lum);
	vec3 neutral = vec3(lum);
	vec3 cloth = mix(neutral, base, clamp(1.0 - desaturation, 0.0, 1.0));
	vec3 palette_lit = palette_tint.rgb * (0.38 + 1.15 * lum);
	cloth = mix(cloth, palette_lit, palette_strength);
	vec3 glove_lit = glove_tint.rgb * (0.35 + 1.15 * lum);
	cloth = mix(cloth, glove_lit, glove_strength);
	cloth *= mix(vec3(1.0), appearance_bias.rgb, 0.35);
	vec3 skin_lit = skin_tint.rgb * (0.55 + 0.95 * lum);
	skin_lit = mix(base, skin_lit, skin_strength);
	vec3 graded = mix(cloth, skin_lit, clamp(skin_score, 0.0, 1.0));
	float wet = clamp(wetness, 0.0, 1.0);
	vec2 rm = texture(rough_metal_tex, UV).gb;
	float roughness = clamp(rm.x - wet * 0.10, 0.06, 1.0);
	ALBEDO = graded * (1.0 - wet * 0.04);
	ROUGHNESS = roughness;
	METALLIC = 0.0;
	SPECULAR = 0.42 + wet * 0.08;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = normal_strength;
	AO = clamp(0.70 + 0.30 * rm.x, 0.0, 1.0);
	AO_LIGHT_AFFECT = 0.12;
}
