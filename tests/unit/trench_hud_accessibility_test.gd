extends "res://tests/framework/test_case.gd"

## Trench HUD accessibility contracts: reduced-motion freezes the time-based
## pulse animations (low-health vignette, critical health bar fill, zone glow and
## downed bleed-out flicker) and the guidance overlay's chevron pulse/bob so
## motion-sensitive players get a static, comfortable HUD.

const HudScript = preload("res://game/src/ui/trench_mission_hud.gd")
const GuidanceScript = preload("res://game/src/ui/trench_guidance_overlay.gd")


func before_each() -> void:
	GameState.update_settings({"reduced_motion": false, "high_contrast": false}, false)


func after_each() -> void:
	GameState.update_settings({"reduced_motion": false, "high_contrast": false}, false)


func test_motion_helpers_freeze_under_reduced_motion() -> void:
	# Reduced motion returns the static base with no oscillation.
	assert_eq(HudScript.motion_pulse(0.85, 0.15, 0.006, true), 0.85)
	assert_eq(HudScript.motion_pulse(1.0, -0.15, 0.006, true), 1.0)
	assert_eq(HudScript.motion_pulse(0.78, 0.22, 0.003, true), 0.78)
	# Normal motion stays bounded inside base +/- amp (time is non-deterministic).
	var a: float = HudScript.motion_pulse(0.85, 0.15, 0.006, false)
	assert_greater_equal(a, 0.85 - 0.15 - 0.001)
	assert_less_equal(a, 0.85 + 0.15 + 0.001)

	assert_eq(GuidanceScript.pulse_alpha(6.5, true), 0.82)
	var pa: float = GuidanceScript.pulse_alpha(0.12, false)
	assert_greater_equal(pa, 0.82 - 0.18)
	assert_less_equal(pa, 0.82 + 0.18)

	assert_eq(GuidanceScript.chevron_bob(6.5, true), 0.0)
	var bob: float = GuidanceScript.chevron_bob(0.4, false)
	assert_greater_equal(bob, -2.0)
	assert_less_equal(bob, 2.0)


func test_hud_freezes_vignette_bar_zone_and_downed_pulses_under_reduced_motion() -> void:
	GameState.update_settings({"reduced_motion": true}, false)
	var hud = HudScript.new()
	hud._build()

	# Low (but not downed) health: critical fill stays static and the low-health
	# vignette settles to a constant instead of pulsing each frame.
	hud.refresh({
		"health": 20.0, "max_health": 100.0, "downed": false, "bleed_timer": 0.0,
		"stamina": 100.0, "max_stamina": 180.0,
		"zone_label": "", "zone_inside": false, "zone_danger": false,
	})
	hud.advance(0.1)
	var expected_low: float = 0.85 * clampf(1.0 - 20.0 / 100.0 * 2.2, 0.0, 1.0)
	assert_in_delta(float(hud.vignette_mat.get_shader_parameter("low_health")), expected_low, 0.0001)
	var crit: float = clampf(1.0 - 0.2 / hud.BAR_LOW_HEALTH, 0.0, 1.0)
	assert_eq(hud.health_fill.bg_color, hud.BAR_HEALTH_NORMAL.lerp(hud.BAR_HEALTH_CRITICAL, crit))

	# Objective zone glow blends in to a steady value, not a pulse.
	hud.refresh({
		"health": 100.0, "max_health": 100.0, "downed": false, "bleed_timer": 0.0,
		"stamina": 100.0, "max_stamina": 180.0,
		"zone_label": "IN OBJECTIVE AREA", "zone_inside": true, "zone_danger": false,
	})
	hud.advance(1.0)
	assert_in_delta(float(hud.vignette_mat.get_shader_parameter("zone_alpha")), 0.78, 0.0001)

	# Downed bleed-out countdown keeps a steady alpha.
	hud.refresh({
		"health": 0.0, "max_health": 100.0, "downed": true, "bleed_timer": 4.2,
		"stamina": 100.0, "max_stamina": 180.0,
		"zone_label": "", "zone_inside": false, "zone_danger": false,
	})
	hud.advance(0.1)
	assert_true(hud.downed_label.visible)
	assert_in_delta(hud.downed_label.modulate.a, 0.72, 0.0001)
	hud.free()


func test_high_contrast_brightens_hud_text_and_borders() -> void:
	GameState.update_settings({"high_contrast": true}, false)
	var hud = HudScript.new()
	hud._build()
	hud.refresh({
		"health": 100.0, "max_health": 100.0, "downed": false, "bleed_timer": 0.0,
		"stamina": 100.0, "max_stamina": 180.0,
		"zone_label": "", "zone_inside": false, "zone_danger": false,
		"empty_ammo": true, "low_ammo": false, "ammo_text": "0 / 0",
	})
	# High contrast brightens the danger-state text beyond its base token.
	var hc_ammo: Color = hud.ammo_label.get_theme_color("font_color")
	assert_greater(hc_ammo.get_luminance(), hud.FONT_DANGER.get_luminance())
	# The objective card accent rail thickens under high contrast.
	var box := hud.objective_panel.get_theme_stylebox("panel") as StyleBoxFlat
	assert_greater_equal(box.border_width_left, 4)
	hud.free()


func test_checklist_rows_render_verbatim_without_double_glyphs() -> void:
	var hud = HudScript.new()
	hud._build()
	hud.refresh({
		"health": 100.0, "max_health": 100.0, "downed": false, "bleed_timer": 0.0,
		"stamina": 100.0, "max_stamina": 180.0,
		"zone_label": "", "zone_inside": false, "zone_danger": false,
		"checklist_rows": [
			{"text": "✓ 1  FIRE BAY I  — DONE", "tone": "done"},
			{"text": "▸ 2  TRAVERSE", "tone": "active"},
		],
	})
	assert_eq(hud.checklist_labels[0].text, "✓ 1  FIRE BAY I  — DONE")
	assert_eq(hud.checklist_labels[1].text, "▸ 2  TRAVERSE")
	hud.free()
