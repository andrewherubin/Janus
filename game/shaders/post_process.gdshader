shader_type canvas_item;

// Subtle grounded-WWII screen finish: lifted contrast, muted colour, soft
// vignette and low-amplitude film grain. Values are driven from mission.gd so
// weather presets can tune the finish without touching the shader.

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float vignette_strength : hint_range(0.0, 0.6) = 0.26;
uniform float grain_strength : hint_range(0.0, 0.08) = 0.03;
uniform float desaturate : hint_range(0.0, 1.0) = 0.06;
uniform float contrast : hint_range(0.85, 1.25) = 1.04;

float grain_hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec4 source = texture(screen_texture, uv);
	vec3 col = source.rgb;
	float luma = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(col, vec3(luma), desaturate);
	col = (col - vec3(0.5)) * contrast + vec3(0.5);
	// Slight cool shadows / warm highlights split keeps the muted palette from
	// reading flat without turning into a stylised filter.
	col += vec3(-0.010, 0.0, 0.012) * (1.0 - smoothstep(0.05, 0.45, luma));
	col += vec3(0.012, 0.006, -0.008) * smoothstep(0.55, 0.95, luma);
	vec2 centred = (uv - vec2(0.5)) * vec2(1.0, 0.86);
	float vig = smoothstep(0.34, 0.78, length(centred));
	col *= 1.0 - vig * vignette_strength;
	float grain = grain_hash(uv * vec2(1920.0, 1080.0) + floor(TIME * 24.0));
	col += (grain - 0.5) * grain_strength;
	COLOR = vec4(clamp(col, vec3(0.0), vec3(1.0)), source.a);
}
