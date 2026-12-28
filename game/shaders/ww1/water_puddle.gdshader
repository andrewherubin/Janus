shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_burley, specular_schlick_ggx;

// Separate shallow water / puddle mesh for trench sumps and flooded shell
// holes. Opaque ground stays fully opaque; this mesh covers sump/crater pools
// with depth-faded shorelines, muddy absorption tint and glossy overcast-sky
// sheen driven by the environment radiance (no SSR).

uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;
uniform sampler2D noise_lut : filter_linear_mipmap, repeat_enable;

uniform vec3 deep_color : source_color = vec3(0.045, 0.050, 0.038);
uniform vec3 shallow_color : source_color = vec3(0.120, 0.105, 0.075);
uniform vec3 sheen_tint : source_color = vec3(0.17, 0.19, 0.21);
uniform float water_opacity = 0.86;
uniform float shore_fade_m = 0.06;
uniform float depth_tint_m = 0.45;
uniform float ripple_scale = 0.55;
uniform float ripple_strength = 0.035;
uniform float ripple_speed = 0.035;
uniform float fresnel_boost = 0.14;

void fragment() {
	vec3 world_pos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;

	// Scene depth behind the water surface -> water thickness at this pixel
	float depth_raw = texture(depth_texture, SCREEN_UV).x;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth_raw);
	vec4 view = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	view.xyz /= view.w;
	float scene_dist = -view.z;
	float surface_dist = -VERTEX.z;
	float thickness = max(scene_dist - surface_dist, 0.0);

	// Scrolling ripple normal from the shared noise LUT
	vec2 ruv = world_pos.xz * ripple_scale;
	vec4 n1 = texture(noise_lut, ruv + vec2(TIME * ripple_speed, TIME * ripple_speed * 0.6));
	vec4 n2 = texture(noise_lut, ruv * 1.73 - vec2(TIME * ripple_speed * 0.8, TIME * ripple_speed * 0.4) + vec2(0.37, 0.61));
	vec2 ripple = (vec2(n1.r, n1.g) + vec2(n2.b, n2.a) * 0.6) - vec2(0.8, 0.8);
	vec3 wn = normalize(vec3(ripple.x * ripple_strength, 1.0, ripple.y * ripple_strength));

	float shore = smoothstep(0.0, shore_fade_m, thickness);
	float deep_mix = smoothstep(0.0, depth_tint_m, thickness);
	float dist = length(world_pos - CAMERA_POSITION_WORLD);
	float near_fade = 1.0 - smoothstep(32.0, 78.0, dist);
	float far_fade = 1.0 - near_fade;

	vec3 albedo = mix(shallow_color, deep_color, deep_mix);

	float ndv = clamp(dot(wn, normalize(VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndv, 4.0);
	albedo = mix(albedo, sheen_tint, fresnel * fresnel_boost * (0.35 + 0.65 * deep_mix) * near_fade);

	ALBEDO = albedo;
	ROUGHNESS = mix(mix(0.26, 0.17, deep_mix), 0.88, far_fade);
	SPECULAR = mix(0.62, 0.06, far_fade);
	METALLIC = 0.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	// Shallow edge is translucent (mud shows through), deeper pools read denser.
	float alpha = shore * mix(0.55, water_opacity, deep_mix);
	ALPHA = clamp(alpha, 0.0, 1.0);
}
