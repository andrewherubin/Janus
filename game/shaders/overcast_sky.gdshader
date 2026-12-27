shader_type sky;

// Layered overcast WWII battlefield sky. Produces a heavy drifting cloud deck
// with a low horizon light break, soft sun glow through haze and a distant
// muted fire glow near the horizon. Cloud noise is sampled on the view
// direction sphere (instead of a stretched planar projection) so the deck
// keeps soft, rounded overcast structure near the horizon without streak
// banding or azimuth seams.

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

float hash31(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

float value_noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	float n000 = hash31(i);
	float n100 = hash31(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash31(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash31(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash31(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash31(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash31(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash31(i + vec3(1.0, 1.0, 1.0));
	float nx00 = mix(n000, n100, u.x);
	float nx10 = mix(n010, n110, u.x);
	float nx01 = mix(n001, n101, u.x);
	float nx11 = mix(n011, n111, u.x);
	return mix(mix(nx00, nx10, u.y), mix(nx01, nx11, u.y), u.z);
}

float fbm(vec3 p) {
	float value = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 3; i++) {
		value += amp * value_noise3(p);
		p = p * 2.02 + vec3(11.7, 5.3, 7.9);
		amp *= 0.5;
	}
	return value;
}

float fbm_lite(vec3 p) {
	return 0.65 * value_noise3(p) + 0.35 * value_noise3(p * 2.02 + vec3(11.7, 5.3, 7.9));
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
	vec3 haze_glow = sun_col * (pow(sun_dot, 4.0) * 0.10 + pow(sun_dot, 28.0) * sun_glow * 0.26);
	col += haze_glow;

	// Low horizon light break: a pale band under the cloud deck biased toward
	// the sun azimuth so the land silhouette reads against the sky.
	vec2 flat_dir = normalize(dir.xz + vec2(0.0001, 0.0));
	vec2 flat_sun = normalize(sun_dir.xz + vec2(0.0001, 0.0));
	float az_sun = max(dot(flat_dir, flat_sun), 0.0);
	float low_band = smoothstep(0.32, 0.03, up) * smoothstep(-0.02, 0.03, dir.y);
	float break_band = low_band * horizon_break * (0.30 + 0.58 * pow(az_sun, 2.2));
	col = mix(col, mix(col, horizon_break_color.rgb, 0.62), break_band);

	// Layered cloud deck sampled on the direction sphere: no planar radial
	// stretching and no azimuth seam. A warped base layer plus a slower/ finer
	// pair keeps soft torn overcast structure all the way down to the haze.
	if (dir.y > -0.02) {
		vec3 drift = vec3(TIME * cloud_speed, TIME * cloud_speed * 0.22, TIME * cloud_speed * 0.42);
		vec3 warp_uv = dir * (cloud_scale * 0.55) + vec3(4.7, 9.1, 2.3) + drift * 0.4;
		vec3 warp = vec3(
			fbm_lite(warp_uv),
			fbm_lite(warp_uv + vec3(13.4, 2.8, 7.1) - drift * 0.25),
			0.5
		) - 0.5;
		vec3 shaped = dir * cloud_scale + warp * 0.42;
		float layer_a = fbm(shaped + drift);
		float layer_b = fbm(shaped * 1.65 + drift * 1.25 + vec3(3.1, 8.4, 1.7));
		float layer_c = fbm(shaped * 0.62 + vec3(-drift.x * 0.5, drift.y * 0.35, drift.z * 0.45) + vec3(17.3, 2.2, 9.9));
		float density = layer_a * 0.52 + layer_b * 0.30 + layer_c * 0.18;

		float edge = 1.0 - cloud_coverage;
		float cloud_mask = smoothstep(edge - 0.18, edge + 0.30, density);
		// Fade the deck into horizon haze instead of compressing it into a band.
		cloud_mask *= smoothstep(0.02, 0.34, dir.y);

		// Muted slate cloud bellies with pale soft edges catching filtered sun.
		float belly = smoothstep(0.26, 0.72, density);
		vec3 cloud_col = mix(cloud_light_color.rgb, cloud_dark_color.rgb, 0.14 + belly * 0.70);
		float rim = smoothstep(edge + 0.02, edge + 0.22, density) * (1.0 - smoothstep(edge + 0.22, edge + 0.50, density));
		cloud_col = mix(cloud_col, horizon_break_color.rgb, rim * (0.10 + 0.20 * az_sun) * horizon_break);
		cloud_col += sun_col * pow(sun_dot, 3.0) * 0.10 * (1.0 - belly * 0.55);

		// Low cloud underside picks up the horizon break near the horizon.
		float low_haze = smoothstep(0.26, 0.0, up) * haze_amount;
		cloud_col = mix(cloud_col, horizon_tint, low_haze * 0.46);

		col = mix(col, cloud_col, cloud_mask * (0.86 + low_haze * 0.10));
	}

	// Distant battle/fire glow smeared along the horizon.
	float az = atan(dir.x, dir.z);
	float fire_az = radians(fire_azimuth_deg);
	float az_delta = atan(sin(az - fire_az), cos(az - fire_az));
	float fire_cone = pow(max(cos(az_delta), 0.0), 20.0);
	float fire_low = smoothstep(0.17, -0.01, dir.y) * smoothstep(-0.15, 0.0, dir.y + 0.15);
	float flicker = 0.85 + 0.15 * sin(TIME * 1.9 + az * 11.0) * sin(TIME * 0.7 + az * 4.0);
	col += fire_glow_color.rgb * fire_cone * fire_low * fire_glow_strength * flicker * 0.82;

	// Ground hemisphere below the horizon.
	float below = smoothstep(0.02, -0.16, dir.y);
	vec3 ground_col = mix(ground_horizon_color.rgb, ground_bottom_color.rgb, smoothstep(0.0, -0.65, dir.y));
	col = mix(col, ground_col, below);

	// Keep the overcast deck below clipping so filmic tonemap + soft glow do
	// not blow the horizon out to white in the warm dusk preset.
	col = min(max(col, vec3(0.0)), vec3(0.74));
	COLOR = col * exposure;
}
