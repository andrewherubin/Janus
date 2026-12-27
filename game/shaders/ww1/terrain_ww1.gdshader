shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// WW1 opaque terrain: 8 material layers, <=8 texture fetches per fragment,
// no procedural fbm/hash noise. Baked splat weights drive hero layers packed in
// a 2x2 atlas (mud, chalk/clay, broken earth, residual grass) and secondary
// layers packed in a second 2x2 atlas (scorched earth, gravel/ballast,
// brick/plaster rubble, ochre clay subsoil). Hero layers are height-blended
// using texture height (normal atlas B) and their normals blended in world
// space. Steep faces switch from world-XZ mapping to a slope-projected vertical
// plane (XY when |nz| >= |nx|, else ZY) for hero and secondary layers, with
// analytic chalk/clay strata bands. Full 3-tap triplanar was cut to keep the
// fragment budget at 8 texture fetches (documented in the look-dev report).

uniform sampler2D splat_hero : filter_linear_mipmap, repeat_disable;
uniform sampler2D splat_extra : filter_linear_mipmap, repeat_disable;
uniform sampler2D noise_lut : filter_linear_mipmap, repeat_enable;
uniform sampler2D hero_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D hero_normal : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D sec_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_disable;

uniform vec2 patch_origin = vec2(-64.0, -64.0);
uniform float patch_size = 128.0;
uniform float noise_scale = 0.023809524; // 1 / 42 m macro tile
uniform float atlas_inset = 0.015625; // 16 px wrap gutter on a 1024 px cell
uniform vec4 hero_tile_scales = vec4(0.385, 0.540, 0.400, 0.300); // tiles per metre
uniform float sec_tile_scale = 0.280;
uniform float height_blend_scale = 0.95;
uniform float height_blend_sharpness = 2.6;
uniform float normal_strength = 1.30;
uniform float steep_start = 0.10;
uniform float steep_end = 0.32;
uniform float wetness_bias = 0.0;
uniform float wet_darken = 0.58;
uniform float macro_value = 0.22;
uniform float macro_tint = 0.55;
uniform float macro_break = 0.22;
uniform float strata_strength = 0.56;
uniform float sec_blend_max = 0.80;
uniform vec3 tint_cool = vec3(0.93, 0.97, 1.04);
uniform vec3 tint_warm = vec3(1.07, 1.01, 0.92);
uniform vec3 strata_tint = vec3(0.64, 0.60, 0.54);
uniform vec3 shallow_wet_tint = vec3(0.80, 0.80, 0.78);

vec2 _atlas_uv(vec2 world_uv, int cell) {
	vec2 f = fract(world_uv);
	f = mix(vec2(atlas_inset), vec2(1.0 - atlas_inset), f);
	vec2 c = vec2(float(cell & 1), float(cell >> 1));
	return (c + f) * 0.5;
}

float _layer_tile(int idx) {
	if (idx == 0) {
		return hero_tile_scales.x;
	}
	if (idx == 1) {
		return hero_tile_scales.y;
	}
	if (idx == 2) {
		return hero_tile_scales.z;
	}
	return hero_tile_scales.w;
}

vec3 _apply_normal(vec3 wn, vec3 t_raw, vec3 g_raw, vec2 nxy, float strength) {
	vec3 t = t_raw - wn * dot(t_raw, wn);
	t = normalize(t + vec3(1e-5));
	vec3 g = g_raw - wn * dot(g_raw, wn);
	g = normalize(g + vec3(1e-5));
	return normalize(wn + (t * nxy.x + g * nxy.y) * strength);
}

void fragment() {
	vec3 world_pos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec2 raw_patch_uv = (world_pos.xz - patch_origin) / patch_size;
	vec2 patch_uv = clamp(raw_patch_uv, vec2(0.0), vec2(1.0));
	float beyond = max(max(-raw_patch_uv.x, raw_patch_uv.x - 1.0), max(-raw_patch_uv.y, raw_patch_uv.y - 1.0));
	float far_mix = smoothstep(0.0, 0.02, beyond);

	// 1..3: control maps + tileable noise LUT
	vec4 sh = texture(splat_hero, patch_uv);
	vec4 se = texture(splat_extra, patch_uv);
	vec4 nz = texture(noise_lut, world_pos.xz * noise_scale);

	float steep = smoothstep(steep_start, steep_end, 1.0 - wn.y);

	// Hero weights: mud, chalk/clay, broken earth, residual grass (remainder)
	vec4 hw = vec4(sh.r, sh.g, sh.b, max(0.0, 1.0 - sh.r - sh.g - sh.b));
	hw.z *= 0.80 + 0.42 * nz.g;
	hw.w *= 0.78 + 0.50 * nz.r;
	// Distant apron beyond the compiled 128 m patch: generic fogged fields
	vec4 far_w = vec4(0.10 + 0.10 * nz.b, 0.05, 0.40 + 0.22 * nz.g, 0.42 + 0.12 * nz.r);
	hw = mix(hw, far_w, far_mix);
	se *= (1.0 - far_mix);
	float hsum = hw.x + hw.y + hw.z + hw.w;
	hw /= max(hsum, 1e-4);

	// Top-2 hero layers
	int idx1 = 0;
	float w1 = hw.x;
	if (hw.y > w1) {
		idx1 = 1;
		w1 = hw.y;
	}
	if (hw.z > w1) {
		idx1 = 2;
		w1 = hw.z;
	}
	if (hw.w > w1) {
		idx1 = 3;
		w1 = hw.w;
	}
	vec4 hw_rest = hw;
	hw_rest[idx1] = -1.0;
	int idx2 = 0;
	float w2 = hw_rest.x;
	if (hw_rest.y > w2) {
		idx2 = 1;
		w2 = hw_rest.y;
	}
	if (hw_rest.z > w2) {
		idx2 = 2;
		w2 = hw_rest.z;
	}
	if (hw_rest.w > w2) {
		idx2 = 3;
		w2 = hw_rest.w;
	}

	// Steep faces: switch from world-XZ mapping to the vertical projection plane best
	// aligned with the face normal (XY when |nz| >= |nx|, else ZY). Combined with the
	// smooth splat weights this keeps cliff/wall texel density even without stretching.
	float use_xy = step(wn.x * wn.x, wn.z * wn.z);
	vec2 wall_uv = mix(vec2(world_pos.z, world_pos.y), vec2(world_pos.x, world_pos.y), use_xy);
	float tile_a = _layer_tile(idx1);
	float tile_b = _layer_tile(idx2);
	vec2 wuv_a = mix(world_pos.xz, wall_uv, steep) * tile_a;
	vec2 wuv_b = mix(world_pos.xz, wall_uv, steep) * tile_b;
	vec2 uv_a = _atlas_uv(wuv_a, idx1);
	vec2 uv_b = _atlas_uv(wuv_b, idx2);
	// Explicit gradients from the unwrapped tiled UV avoid mip-seam spikes at fract() wraps.
	vec2 grad_a_x = dFdx(wuv_a) * 0.5;
	vec2 grad_a_y = dFdy(wuv_a) * 0.5;
	vec2 grad_b_x = dFdx(wuv_b) * 0.5;
	vec2 grad_b_y = dFdy(wuv_b) * 0.5;

	// 4..7: hero albedo/roughness + normal/height/AO for the two candidate layers
	vec4 alb_a = textureGrad(hero_albedo, uv_a, grad_a_x, grad_a_y);
	vec4 alb_b = textureGrad(hero_albedo, uv_b, grad_b_x, grad_b_y);
	vec4 nrm_a = textureGrad(hero_normal, uv_a, grad_a_x, grad_a_y);
	vec4 nrm_b = textureGrad(hero_normal, uv_b, grad_b_x, grad_b_y);

	float wsum = max(w1 + w2, 1e-4);
	float w1n = w1 / wsum;
	float w2n = w2 / wsum;
	float hdiff = (nrm_a.b - nrm_b.b);
	float blend_d = (w1n - w2n) + hdiff * height_blend_scale;
	// tb is the blend weight of sample B (height-blended transition)
	float tb = clamp(0.5 - blend_d * height_blend_sharpness, 0.0, 1.0);

	vec3 albedo = mix(alb_a.rgb, alb_b.rgb, tb);
	float rough = mix(alb_a.a, alb_b.a, tb);
	vec2 nxy_a = nrm_a.rg * 2.0 - 1.0;
	vec2 nxy_b = nrm_b.rg * 2.0 - 1.0;
	float hero_ao = mix(nrm_a.a, nrm_b.a, tb);

	// 8: dominant secondary layer (1K albedo with baked AO + roughness in alpha)
	int sec_idx = 0;
	float sec_w = se.x;
	if (se.y > sec_w) {
		sec_idx = 1;
		sec_w = se.y;
	}
	if (se.z > sec_w) {
		sec_idx = 2;
		sec_w = se.z;
	}
	if (se.w > sec_w) {
		sec_idx = 3;
		sec_w = se.w;
	}
	float sec_sum = se.x + se.y + se.z + se.w;
	float sec_mix = smoothstep(0.03, 0.58, sec_sum) * sec_blend_max * (1.0 - 0.35 * steep);
	// Secondary layers (no extra normal map) follow the same steep-face projection.
	vec2 sec_world_uv = mix(world_pos.xz, wall_uv, steep) * sec_tile_scale;
	vec2 sec_uv = _atlas_uv(sec_world_uv, sec_idx);
	vec4 alb_s = textureGrad(sec_albedo, sec_uv, dFdx(sec_world_uv) * 0.5, dFdy(sec_world_uv) * 0.5);
	albedo = mix(albedo, alb_s.rgb, sec_mix);
	rough = mix(rough, alb_s.a, sec_mix);

	// World-space normal: XZ planar frame on ground, vertical plane frame on steep faces.
	vec3 t_wall = mix(vec3(0.0, 0.0, 1.0), vec3(1.0, 0.0, 0.0), use_xy);
	vec3 t_dir = normalize(mix(vec3(1.0, 0.0, 0.0), t_wall, steep));
	vec3 g_dir = normalize(mix(vec3(0.0, 0.0, -1.0), vec3(0.0, -1.0, 0.0), steep));
	float dist = length(world_pos - CAMERA_POSITION_WORLD);
	float nstrength = normal_strength * mix(1.0, 0.35, smoothstep(22.0, 62.0, dist));
	vec3 n_world_a = _apply_normal(wn, t_dir, g_dir, nxy_a, nstrength);
	vec3 n_world_b = _apply_normal(wn, t_dir, g_dir, nxy_b, nstrength);
	vec3 n_world = normalize(mix(n_world_a, n_world_b, tb));
	n_world = normalize(mix(n_world, wn, sec_mix * 0.40));

	// Macro variation from the noise texture (no fragment fbm)
	float macro_l = nz.r * 2.0 - 1.0;
	float macro_m = nz.g * 2.0 - 1.0;
	albedo *= 1.0 + macro_l * macro_value + macro_m * macro_value * 0.45;
	vec3 macro_tint_col = mix(tint_cool, tint_warm, nz.r);
	albedo *= mix(vec3(1.0), macro_tint_col, macro_tint);
	albedo *= 1.0 + (nz.b - 0.5) * 0.10;

	// Chalk/clay strata bands on steep walls (analytic, no noise loop)
	float chalk_w = hw.y * smoothstep(0.22, 0.72, steep);
	float band_a = sin(world_pos.y * 4.8 + nz.g * 5.0 + world_pos.x * 0.27 + world_pos.z * 0.19);
	float band_b = sin(world_pos.y * 10.7 + nz.r * 6.0 + world_pos.z * 0.31 - world_pos.x * 0.23);
	float band = smoothstep(0.05, 0.85, band_a * 0.65 + band_b * 0.35 + 0.22);
	float strata = band * chalk_w;
	albedo = mix(albedo, albedo * strata_tint, strata * strata_strength);

	// Wetness: damp ground darkens and loses roughness; only sumps/puddles go glossy
	float wet = clamp(sh.a + wetness_bias + (nz.b - 0.5) * 0.16, 0.0, 1.0);
	float damp = smoothstep(0.12, 0.62, wet);
	float puddle = smoothstep(0.80, 0.97, wet);
	float mud_bias = clamp(hw.x + 0.35 * sh.b, 0.0, 1.0);
	albedo *= mix(1.0, wet_darken, damp * (0.55 + 0.45 * mud_bias));
	albedo = mix(albedo, albedo * shallow_wet_tint, damp * 0.30);
	rough = mix(rough, rough * 0.66 + 0.10, damp * 0.65);
	rough = mix(rough, 0.17, puddle * 0.72);
	rough = clamp(rough + (nz.a - 0.5) * 0.10, 0.12, 1.0);

	ALBEDO = albedo;
	ROUGHNESS = rough;
	SPECULAR = 0.42;
	METALLIC = 0.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);
	float ao = clamp(hero_ao * COLOR.r, 0.0, 1.0);
	AO = ao;
	AO_LIGHT_AFFECT = 0.45;
}
