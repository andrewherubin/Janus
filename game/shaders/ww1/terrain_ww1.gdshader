shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// WW1 opaque terrain: 8 material layers, 8 texture fetches per fragment, no
// procedural fbm/hash noise. Baked splat weights drive 4 hero layers packed in
// a 2x2 atlas (wet mud, churned clay wall, broken earth, residual stubble) and
// 4 secondary layers in a second 2x2 atlas (scorched earth, gravel/ballast,
// brick rubble, clay subsoil). Hero layers are height-blended (top-2) using
// texture height and their normals blended in world space.
//
// Projection: every fragment picks ONE planar chart (world XZ on ground, XY or
// ZY on steep faces) with a hard switch, never a per-pixel UV blend. Blending
// two world-space charts in UV space is non-injective and folds the texture
// into contour-following chevrons on slopes; a single chart keeps the mapping
// smooth inside each region. Tileable detail normal/breakup comes from one
// extra LUT sample on the same projected coordinates.

uniform sampler2D splat_hero : filter_linear_mipmap, repeat_disable;
uniform sampler2D splat_extra : filter_linear_mipmap, repeat_disable;
uniform sampler2D noise_lut : filter_linear_mipmap, repeat_enable;
uniform sampler2D hero_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D hero_normal : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D sec_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_disable;

uniform vec2 patch_origin = vec2(-64.0, -64.0);
uniform float patch_size = 128.0;
uniform float patch_half = 64.0;
// Rectangular pocket bounds (defaults match the 128 m look-dev patch; the
// Juniper pocket sets 256 x 320 m bounds through patch_min/patch_extent).
uniform vec2 patch_min = vec2(-64.0, -64.0);
uniform vec2 patch_extent = vec2(128.0, 128.0);
uniform vec2 patch_half_extent = vec2(64.0, 64.0);
uniform float detail_scale = 0.46; // tiles per metre for the detail normal/breakup LUT
uniform float atlas_inset = 0.015625; // 16 px wrap gutter on a 1024 px cell
uniform vec4 hero_tile_scales = vec4(0.480, 0.540, 0.440, 0.340); // tiles per metre
uniform float sec_tile_scale = 0.300;
uniform float height_blend_scale = 0.95;
uniform float height_blend_sharpness = 2.6;
uniform float normal_strength = 1.08;
uniform float detail_normal_strength = 0.52;
uniform float detail_albedo_strength = 0.20;
uniform float steep_start = 0.10;
uniform float steep_end = 0.34;
uniform float wetness_bias = 0.0;
uniform float specular_scale = 1.0;
uniform float wet_darken = 0.60;
uniform float macro_value = 0.15;
uniform float macro_tint = 0.40;
uniform float strata_strength = 0.42;
uniform float sec_blend_max = 0.72;
uniform vec3 tint_cool = vec3(0.93, 0.97, 1.04);
uniform vec3 tint_warm = vec3(1.07, 1.01, 0.92);
uniform vec3 strata_tint = vec3(0.60, 0.56, 0.50);
uniform vec3 shallow_wet_tint = vec3(0.80, 0.80, 0.78);
uniform vec3 haze_color = vec3(0.40, 0.41, 0.41);
uniform float haze_start = 68.0;
uniform float haze_end = 180.0;
uniform float apron_haze = 0.78;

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
	vec2 raw_patch_uv = (world_pos.xz - patch_min) / patch_extent;
	vec2 patch_uv = clamp(raw_patch_uv, vec2(0.0), vec2(1.0));
	float beyond = max(max(-raw_patch_uv.x, raw_patch_uv.x - 1.0), max(-raw_patch_uv.y, raw_patch_uv.y - 1.0));
	float far_mix = smoothstep(0.0, 0.02, beyond);

	// Single planar chart per fragment: world XZ on ground, vertical wall plane
	// on steep faces. Hard selection avoids folding the texture through UV blends.
	float slope = 1.0 - wn.y;
	float steep = step(steep_end, slope);
	float use_xy = step(wn.x * wn.x, wn.z * wn.z);
	vec2 wall_uv = mix(vec2(world_pos.z, world_pos.y), vec2(world_pos.x, world_pos.y), use_xy);
	vec2 base_uv = mix(world_pos.xz, wall_uv, steep);
	vec2 duv_dx = mix(dFdx(world_pos.xz), dFdx(wall_uv), steep);
	vec2 duv_dy = mix(dFdy(world_pos.xz), dFdy(wall_uv), steep);

	// 1..3: baked control maps + tileable detail normal/breakup LUT
	vec4 sh = texture(splat_hero, patch_uv);
	vec4 se = texture(splat_extra, patch_uv);
	vec4 det = textureGrad(noise_lut, base_uv * detail_scale, duv_dx * detail_scale, duv_dy * detail_scale);

	// Low-frequency analytic colour drift (no fragment fbm; kept subtle)
	float macro_a = sin(world_pos.x * 0.113 + 0.6) * cos(world_pos.z * 0.087 - 0.3);
	float macro_b = sin((world_pos.x + world_pos.z) * 0.071 + 1.7) * sin((world_pos.x - world_pos.z) * 0.053 + 0.2);
	float macro = macro_a * 0.6 + macro_b * 0.4;

	// Hero weights: wet mud, churned clay wall, broken earth, residual stubble
	vec4 hw = vec4(sh.r, sh.g, sh.b, max(0.0, 1.0 - sh.r - sh.g - sh.b));
	hw.z *= 0.92 + 0.16 * macro_a;
	hw.w *= 0.82 + 0.30 * max(macro_b, 0.0) + 0.12 * (det.b - 0.5);
	// Distant apron beyond the compiled 128 m patch: generic fogged fields
	vec4 far_w = vec4(0.16 + 0.08 * macro_a, 0.12 + 0.05 * macro_b, 0.44 + 0.14 * det.b, 0.36 + 0.08 * macro_a);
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

	float tile_a = _layer_tile(idx1);
	float tile_b = _layer_tile(idx2);
	vec2 wuv_a = base_uv * tile_a;
	vec2 wuv_b = base_uv * tile_b;
	vec2 uv_a = _atlas_uv(wuv_a, idx1);
	vec2 uv_b = _atlas_uv(wuv_b, idx2);
	// Explicit gradients from the unwrapped tiled UV avoid mip-seam spikes at fract() wraps.
	vec2 grad_a_x = duv_dx * tile_a * 0.5;
	vec2 grad_a_y = duv_dy * tile_a * 0.5;
	vec2 grad_b_x = duv_dx * tile_b * 0.5;
	vec2 grad_b_y = duv_dy * tile_b * 0.5;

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
	float sec_mix = smoothstep(0.03, 0.58, sec_sum) * sec_blend_max * (1.0 - 0.50 * steep);
	vec2 sec_world_uv = base_uv * sec_tile_scale;
	vec2 sec_uv = _atlas_uv(sec_world_uv, sec_idx);
	vec4 alb_s = textureGrad(sec_albedo, sec_uv, duv_dx * sec_tile_scale * 0.5, duv_dy * sec_tile_scale * 0.5);
	albedo = mix(albedo, alb_s.rgb, sec_mix);
	rough = mix(rough, alb_s.a, sec_mix);

	// Tangent frame matching the active planar chart (t = +u, g = -v as used by the packed OpenGL normals)
	vec3 t_wall = mix(vec3(0.0, 0.0, 1.0), vec3(1.0, 0.0, 0.0), use_xy);
	vec3 t_dir = normalize(mix(vec3(1.0, 0.0, 0.0), t_wall, steep));
	vec3 g_dir = normalize(mix(vec3(0.0, 0.0, -1.0), vec3(0.0, -1.0, 0.0), steep));
	float dist = length(world_pos - CAMERA_POSITION_WORLD);
	float nstrength = normal_strength * mix(1.0, 0.30, smoothstep(22.0, 62.0, dist)) * mix(1.0, 0.50, steep);
	vec3 n_world_a = _apply_normal(wn, t_dir, g_dir, nxy_a, nstrength);
	vec3 n_world_b = _apply_normal(wn, t_dir, g_dir, nxy_b, nstrength);
	vec3 n_world = normalize(mix(n_world_a, n_world_b, tb));
	n_world = normalize(mix(n_world, wn, sec_mix * 0.22));

	// Close-up detail normal + micro albedo breakup from the single LUT sample
	float detail_fade = mix(1.0, 0.16, smoothstep(14.0, 48.0, dist));
	vec2 det_nxy = det.rg * 2.0 - 1.0;
	n_world = _apply_normal(n_world, t_dir, g_dir, det_nxy, detail_normal_strength * detail_fade * mix(1.0, 0.62, steep));
	float micro_b = det.b * 0.62 + det.a * 0.38;
	float micro_amt = detail_albedo_strength * detail_fade;
	albedo *= 1.0 - micro_amt + micro_amt * 2.0 * micro_b;

	// Macro value / cool-warm drift (analytic, low amplitude)
	albedo *= 1.0 + macro * macro_value;
	vec3 macro_tint_col = mix(tint_cool, tint_warm, clamp(0.5 + 0.5 * macro_b, 0.0, 1.0));
	albedo *= mix(vec3(1.0), macro_tint_col, macro_tint);

	// Damp clay strata bands on steep walls, broken up by the detail LUT
	float wall_clay = steep * clamp(hw.y + hw.x * 0.35, 0.0, 1.0);
	float band_mix = sin(world_pos.y * 4.6 + det.b * 4.4 + world_pos.x * 0.27 + world_pos.z * 0.19) * 0.60
		+ sin(world_pos.y * 10.9 + det.a * 5.5 + world_pos.z * 0.31 - world_pos.x * 0.23) * 0.28
		+ (det.b - 0.5) * 0.85;
	float band = smoothstep(0.18, 0.82, band_mix + 0.12);
	float strata = band * wall_clay;
	albedo = mix(albedo, albedo * strata_tint, strata * strata_strength);
	float dry_band = smoothstep(0.52, 0.88, -band_mix + 0.12) * wall_clay;
	albedo *= 1.0 + dry_band * 0.09;
	float stain_mix = sin(world_pos.x * 2.3 + world_pos.z * 1.9 + 1.4 * sin(world_pos.y * 0.7 + det.b * 2.4)) * 0.5 + 0.35 + (det.a - 0.5) * 0.5;
	float wall_stain = smoothstep(0.25, 0.80, stain_mix) * wall_clay;
	albedo *= 1.0 - wall_stain * 0.13;

	// Wetness: damp earth darkens and loses roughness; pooled/sump areas go glossy
	float wet = clamp(sh.a + wetness_bias + (det.a - 0.5) * 0.16 + (det.b - 0.5) * 0.08, 0.0, 1.0);
	float damp = smoothstep(0.12, 0.62, wet);
	float puddle = smoothstep(0.77, 0.95, wet) * (1.0 - 0.65 * steep);
	float mud_bias = clamp(hw.x + 0.35 * sh.b, 0.0, 1.0);
	albedo *= mix(1.0, wet_darken, damp * (0.55 + 0.45 * mud_bias));
	albedo = mix(albedo, albedo * shallow_wet_tint, damp * 0.30);
	rough = mix(rough, rough * 0.62 + 0.10, damp * 0.66);
	rough = mix(rough, 0.18, puddle * 0.72);
	rough = clamp(rough + (det.a - 0.5) * 0.14 * (1.0 - puddle), 0.10, 1.0);
	rough = mix(rough, max(rough, 0.36), steep);

	// Distance / apron haze blends far terrain toward the overcast horizon tone
	vec2 patch_center = patch_min + patch_extent * 0.5;
	vec2 beyond_xy = abs(world_pos.xz - patch_center) - patch_half_extent;
	float beyond_m = max(max(beyond_xy.x, beyond_xy.y), 0.0);
	float far_haze = smoothstep(6.0, 115.0, beyond_m) * apron_haze;
	float dist_haze = smoothstep(haze_start, haze_end, dist) * 0.52;
	float haze_amt = clamp(far_haze + dist_haze, 0.0, 0.90);
	albedo = mix(albedo, haze_color, haze_amt);
	rough = mix(rough, 0.82, haze_amt);
	n_world = normalize(mix(n_world, wn, haze_amt * 0.65));

	ALBEDO = albedo;
	ROUGHNESS = rough;
	SPECULAR = 0.36 * specular_scale;
	METALLIC = 0.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);
	float ao = clamp(hero_ao * COLOR.r, 0.0, 1.0);
	ao = mix(ao, 1.0, clamp(haze_amt + far_mix * 0.35, 0.0, 1.0));
	AO = ao;
	AO_LIGHT_AFFECT = 0.45;
}
