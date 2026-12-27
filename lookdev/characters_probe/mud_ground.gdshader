shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;

uniform vec3 mud_dark : source_color = vec3(0.118, 0.100, 0.082);
uniform vec3 mud_mid : source_color = vec3(0.238, 0.205, 0.170);
uniform vec3 mud_light : source_color = vec3(0.350, 0.310, 0.250);
uniform vec3 chalk_col : source_color = vec3(0.470, 0.440, 0.380);

const mat2 ROT = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80));
varying vec3 world_pos;

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float s = 0.0;
	float a = 0.5;
	for (int i = 0; i < 6; i++) {
		s += a * vnoise(p);
		p = ROT * p * 2.03 + vec2(17.1, 9.2);
		a *= 0.5;
	}
	return s;
}

float ground_macro(vec2 p) {
	return (fbm(p * 0.22 + vec2(3.0, 7.0)) - 0.5) + (fbm(p * 1.1 + vec2(11.0, 2.0)) - 0.5) * 0.35;
}

void vertex() {
	float d = length(VERTEX.xz);
	float amp = mix(0.0, 0.14, smoothstep(2.6, 14.0, d));
	VERTEX.y += ground_macro(VERTEX.xz) * amp;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz;
	vec2 q = ROT * p;
	float macro = fbm(q * 0.22 + vec2(4.3, 1.7));
	float patches = fbm(q * 0.75 + vec2(11.3, 4.7));
	float fine = fbm(q * 3.6 + vec2(2.0, 9.0));
	float grit = vnoise(q * 38.0) * 0.55 + vnoise(q * 90.0) * 0.45;
	float wet = fbm(q * 0.18 + vec2(9.0, 2.0));
	float puddle = smoothstep(0.56, 0.68, wet * 0.72 + (1.0 - macro) * 0.28);
	vec3 col = mix(mud_dark, mud_mid, smoothstep(0.28, 0.74, patches * 0.6 + macro * 0.4));
	col = mix(col, mud_light, smoothstep(0.52, 0.86, fine) * 0.38);
	col = mix(col, chalk_col, smoothstep(0.74, 0.88, fine * 0.55 + grit * 0.45) * 0.20);
	col = mix(col, mud_dark * 0.70, smoothstep(0.68, 0.84, grit) * 0.35);
	col *= mix(0.86, 1.06, fbm(q * vec2(3.0, 0.4) + vec2(5.0, 1.0)));
	col = mix(col, mud_dark * 0.45, puddle * 0.88);
	ALBEDO = col;
	ROUGHNESS = mix(mix(0.92, 0.78, fine), 0.42, puddle);
	SPECULAR = mix(0.35, 0.55, puddle);
	METALLIC = 0.0;
	float eps = 0.08;
	float hc = ground_macro(p);
	float hx = ground_macro(p + vec2(eps, 0.0));
	float hz = ground_macro(p + vec2(0.0, eps));
	float slope = (1.0 - puddle) * 0.16;
	vec3 nw = normalize(vec3((hc - hx) / eps * slope, 1.0, (hc - hz) / eps * slope));
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
}
