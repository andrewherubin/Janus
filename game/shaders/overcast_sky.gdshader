shader_type sky;

// Layered overcast WWII battlefield sky. Produces a heavy drifting cloud deck
// with a low horizon light break, soft sun glow through haze and a distant
// muted fire glow near the horizon. Palette uniforms are driven by the mission
// weather/era presets so overcast_dawn, mud_rain and dusk_ember stay coherent.

uniform vec4 sky_top_color : source_color = vec4(0.27, 0.33, 0.39, 1.0);
uniform vec4 sky_horizon_color : source_color = vec4(0.64, 0.61, 0.54, 1.0);
uniform vec4 ground_bottom_color : source_color = vec4(0.20, 0.20, 0.18, 1.0);
uniform vec4 ground_horizon_color : source_color = vec4(0.50, 0.48, 0.42, 1.0);
uniform vec4 cloud_dark_color : source_color = vec4(0.16, 0.18, 0.20, 1.0);
uniform vec4 cloud_light_color : source_color = vec4(0.66, 0.67, 0.66, 1.0);
uniform vec4 horizon_break_color : source_color = vec4(0.86, 0.74, 0.58, 1.0);
uniform vec4 fire_glow_color : source_color = vec4(0.86, 0.36, 0.16, 1.0);
uniform float cloud_coverage : hint_range(0.3, 1.0) = 0.78;
uniform float cloud_speed = 0.011;
uniform float cloud_scale = 2.3;
uniform float horizon_break : hint_range(0.0, 1.0) = 0.45;
uniform float sun_glow = 0.55;
uniform float fire_azimuth_deg = 198.0;
uniform float fire_glow_strength = 0.28;
uniform float haze_amount : hint_range(0.0, 1.0) = 0.5;
uniform float exposure = 1.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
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

float fbm(vec2 p) {
	float value = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 5; i++) {
		value += amp * value_noise(p);
		p = p * 2.03 + vec2(11.7, 5.3);
		amp *= 0.5;
	}
	return value;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float up = clamp(dir.y, 0.0, 1.0);

	vec3 horizon_tint = sky_horizon_color.rgb;
	vec3 top_tint = sky_top_color.rgb;
	vec3 col = mix(horizon_tint, top_tint, pow(up, 0.52));

	// Sun direction is supplied by engine light 0; fall back to a muted fixed
	// direction if no directional light is present.
	vec3 sun_dir = normalize(vec3(-0.36, 0.42, -0.72));
	vec3 sun_col = vec3(0.96, 0.88, 0.76);
	if (LIGHT0_ENABLED) {
		sun_dir = normalize(LIGHT0_DIRECTION);
		sun_col = LIGHT0_COLOR;
	}
	float sun_dot = max(dot(dir, sun_dir), 0.0);

	// A low diffuse glow through the overcast haze plus a tight, soft sun smudge.
	vec3 haze_glow = sun_col * (pow(sun_dot, 5.0) * 0.16 + pow(sun_dot, 36.0) * sun_glow * 0.36);
	col += haze_glow;

	// Low horizon light break: a pale band under the cloud deck biased toward
	// the sun azimuth so the land silhouette reads against the sky.
	vec2 flat_dir = normalize(dir.xz + vec2(0.0001, 0.0));
	vec2 flat_sun = normalize(sun_dir.xz + vec2(0.0001, 0.0));
	float az_sun = max(dot(flat_dir, flat_sun), 0.0);
	float low_band = smoothstep(0.30, 0.02, up) * smoothstep(-0.02, 0.02, dir.y);
	float break_band = low_band * horizon_break * (0.35 + 0.65 * pow(az_sun, 2.5));
	col = mix(col, mix(col, horizon_break_color.rgb, 0.75), break_band);

	// Layered cloud deck with a slower upper layer for parallax.
	if (dir.y > -0.02) {
		float lift = max(dir.y + 0.24, 0.10);
		vec2 cloud_uv = dir.xz * (cloud_scale / lift);
		vec2 drift = vec2(TIME * cloud_speed, TIME * cloud_speed * 0.42);
		float layer_a = fbm(cloud_uv + drift);
		float layer_b = fbm(cloud_uv * 1.65 + drift * 1.35 + vec2(3.1, 8.4));
		float layer_c = fbm(cloud_uv * 0.62 + vec2(-drift.x * 0.5, drift.y * 0.35) + vec2(17.3, 2.2));
		float density = layer_a * 0.56 + layer_b * 0.28 + layer_c * 0.16;

		float edge = 1.0 - cloud_coverage;
		float cloud_mask = smoothstep(edge - 0.05, edge + 0.26, density);
		// Fade the projected cloud deck into horizon haze above the hard
		// perspective stretch band so the overcast reads as layered cloud.
		cloud_mask *= smoothstep(0.01, 0.34, dir.y);

		// Darker cloud bellies with pale torn edges catching the filtered sun.
		float belly = smoothstep(0.20, 0.78, density);
		vec3 cloud_col = mix(cloud_light_color.rgb, cloud_dark_color.rgb, 0.25 + belly * 0.75);
		float rim = smoothstep(edge + 0.02, edge + 0.2, density) * (1.0 - smoothstep(edge + 0.2, edge + 0.47, density));
		cloud_col = mix(cloud_col, horizon_break_color.rgb, rim * (0.18 + 0.28 * az_sun) * horizon_break);
		cloud_col += sun_col * pow(sun_dot, 3.0) * 0.16 * (1.0 - belly * 0.55);

		// Low cloud underside picks up the horizon break near the horizon.
		float low_haze = smoothstep(0.24, 0.0, up) * haze_amount;
		cloud_col = mix(cloud_col, horizon_tint, low_haze * 0.45);

		col = mix(col, cloud_col, cloud_mask * (0.84 + low_haze * 0.12));
	}

	// Distant battle/fire glow smeared along the horizon.
	float az = atan(dir.x, dir.z);
	float fire_az = radians(fire_azimuth_deg);
	float az_delta = atan(sin(az - fire_az), cos(az - fire_az));
	float fire_cone = pow(max(cos(az_delta), 0.0), 20.0);
	float fire_low = smoothstep(0.17, -0.01, dir.y) * smoothstep(-0.15, 0.0, dir.y + 0.15);
	float flicker = 0.85 + 0.15 * sin(TIME * 1.9 + az * 11.0) * sin(TIME * 0.7 + az * 4.0);
	col += fire_glow_color.rgb * fire_cone * fire_low * fire_glow_strength * flicker;

	// Ground hemisphere below the horizon.
	float below = smoothstep(0.02, -0.16, dir.y);
	vec3 ground_col = mix(ground_horizon_color.rgb, ground_bottom_color.rgb, smoothstep(0.0, -0.65, dir.y));
	col = mix(col, ground_col, below);

	// Keep the overcast deck below clipping so filmic tonemap + soft glow do
	// not blow the horizon out to white in the warm dusk preset.
	col = min(max(col, vec3(0.0)), vec3(0.78));
	COLOR = col * exposure;
}
