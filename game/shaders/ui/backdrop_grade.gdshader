shader_type canvas_item;

// Post-grade/composite layer over the runtime-captured real mission-world
// plate. Adds only atmospheric post effects (muted grade, drifting fog/haze,
// sparse rain/embers, warm glow, vignette, grain) so the mission map itself
// remains the source of all landscape/lighting imagery. When no plate is
// available (headless or an era with no backdrop metadata) a neutral
// era-token gradient fallback is used.

uniform sampler2D plate_texture : source_color, filter_linear_mipmap, repeat_disable;
uniform float has_plate = 0.0;
uniform float motion = 0.0;
uniform float time = 0.0;
uniform vec2 resolution = vec2(1600.0, 900.0);
uniform float plate_aspect = 1.7777778;

uniform vec4 fallback_top : source_color = vec4(0.12, 0.14, 0.13, 1.0);
uniform vec4 fallback_horizon : source_color = vec4(0.42, 0.44, 0.40, 1.0);
uniform vec4 fallback_bottom : source_color = vec4(0.05, 0.05, 0.04, 1.0);

uniform vec4 glow : source_color = vec4(0.930, 0.780, 0.520, 1.0);
uniform vec4 lamp : source_color = vec4(1.000, 0.690, 0.360, 1.0);
uniform float glow_strength = 0.42;
uniform float lamp_strength = 0.42;
uniform float darkness = 0.10;
uniform float fog = 0.55;
uniform float rain = 0.25;
uniform float smoke = 0.45;
uniform float embers = 0.0;
uniform float paper_warm = 0.0;
uniform float saturation = 0.90;
uniform float grade_warmth = 0.32;
uniform float vignette = 0.58;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float value = 0.0;
	float amp = 0.5;
	mat2 rot = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80));
	for (int i = 0; i < 4; i++) {
		value += amp * value_noise(p);
		p = rot * p * 2.03 + vec2(11.7, 3.1);
		amp *= 0.5;
	}
	return value;
}

void fragment() {
	vec2 res = max(resolution, vec2(1.0));
	vec2 uv = UV;
	float aspect = res.x / res.y;
	float mt = motion > 0.5 ? time : 0.0;

	// Era-token neutral fallback (headless / eras without world-backdrop data).
	float hy = 0.56;
	float sv = clamp(uv.y / hy, 0.0, 1.0);
	vec3 fallback = mix(fallback_top.rgb, fallback_horizon.rgb, smoothstep(0.0, 1.0, pow(sv, 0.72)));
	fallback = mix(fallback, fallback_bottom.rgb, smoothstep(hy - 0.04, 1.0, uv.y));

	vec3 col = fallback;
	if (has_plate > 0.5) {
		// Cover-fit the real world plate with a very slow cinematic drift.
		vec2 cover = vec2(1.0);
		if (aspect > plate_aspect) {
			cover = vec2(1.0, plate_aspect / aspect);
		} else {
			cover = vec2(aspect / plate_aspect, 1.0);
		}
		vec2 drift = vec2(0.0);
		if (motion > 0.5) {
			drift = vec2(sin(mt * 0.037), cos(mt * 0.029)) * 0.0028;
		}
		vec2 p = (uv - 0.5) * cover / 1.008 + 0.5 + drift;
		col = texture(plate_texture, clamp(p, vec2(0.001), vec2(0.999))).rgb;

		// Muted overcast field grade over real mission pixels.
		float lum = dot(col, vec3(0.299, 0.587, 0.114));
		col = mix(vec3(lum), col, saturation);
		col = mix(col, col * vec3(0.88, 0.93, 0.86), grade_warmth);
	}

	// Drifting haze/smoke over the real world plate (no invented shapes).
	vec2 fp = vec2(uv.x * aspect, uv.y);
	float haze_a = fbm(vec2(fp.x * 0.55 + mt * 0.009, fp.y * 1.55 - mt * 0.004));
	float haze_b = fbm(vec2(fp.x * 1.35 - mt * 0.012, fp.y * 3.10 + mt * 0.006));
	float haze = mix(haze_a, haze_b, 0.42);
	float horizon_band = exp(-pow((uv.y - 0.57) / 0.20, 2.0));
	vec3 fog_tint = mix(fallback_horizon.rgb, vec3(0.74, 0.76, 0.72), 0.38);
	float fog_amt = fog * (0.06 + haze * 0.20 + horizon_band * 0.16);
	col = mix(col, fog_tint, clamp(fog_amt, 0.0, 0.55));

	// Soft overcast glow lobe + restrained warm lantern pools near lower edges.
	float glow_lobe = exp(-pow((uv.x - 0.34) * 1.9, 2.0)) * exp(-pow((uv.y - 0.50) / 0.30, 2.0));
	col += glow.rgb * glow_lobe * glow_strength * 0.09;
	float lamp_l = exp(-pow((uv.x - 0.14) * 3.2, 2.0)) * exp(-pow((uv.y - 0.76) / 0.16, 2.0));
	float lamp_r = exp(-pow((uv.x - 0.86) * 3.2, 2.0)) * exp(-pow((uv.y - 0.70) / 0.15, 2.0));
	col += lamp.rgb * (lamp_l + lamp_r * 0.8) * lamp_strength * 0.075;

	// Sparse rain streaks and embers over the plate; time freezes with motion off.
	float rain_phase = mt * 0.42;
	vec2 rcell = vec2(floor(uv.x * 96.0), floor((uv.y + rain_phase) * 26.0));
	float rnd = hash21(rcell);
	float streak = smoothstep(0.972, 1.0, rnd) * smoothstep(0.55, 0.72, fract((uv.x + rnd) * 96.0));
	col = mix(col, vec3(0.80, 0.84, 0.84), streak * rain * 0.16);
	if (embers > 0.001) {
		vec2 epos = vec2(uv.x * 130.0 + sin(mt * 0.22 + uv.y * 8.0) * 0.6, (uv.y + mt * 0.035) * 82.0);
		float em = hash21(floor(epos));
		float ember = step(0.995, em) * smoothstep(0.18, 0.62, uv.y);
		ember *= 0.55 + 0.45 * sin(mt * 2.1 + em * 31.0);
		col += lamp.rgb * ember * embers * 0.52;
	}

	// Warm paper cast for menu screens, darkness, vignette and fine grain.
	col *= mix(vec3(1.0), vec3(1.06, 0.99, 0.86), paper_warm);
	col *= 1.0 - darkness * 0.56;
	vec2 d = (uv - 0.5) * vec2(1.04, 0.94);
	float vig = smoothstep(0.92, 0.30, length(d));
	col *= mix(1.0 - vignette * 0.46, 1.0, vig);
	float grain = hash21(floor(uv * res * 0.62) + floor(mt * 3.0) * 0.17);
	col += (grain - 0.5) * 0.032;

	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
