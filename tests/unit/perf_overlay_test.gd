extends "res://tests/framework/test_case.gd"

## Reusable F3 debug performance overlay tests: hidden default, F3 toggle,
## throttled updates, text/metrics, headless-safe and clean free.

const PerfOverlayScript = preload("res://game/src/ui/perf_overlay.gd")


func _key_event(keycode: Key, pressed: bool = true, echo: bool = false) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = pressed
	event.echo = echo
	return event


func _make_overlay() -> CanvasLayer:
	var overlay: CanvasLayer = PerfOverlayScript.new()
	overlay.call("_ready")
	return overlay


func test_overlay_is_hidden_by_default_and_f3_toggles_it() -> void:
	var overlay := _make_overlay()
	assert_false(overlay.visible, "overlay must be hidden by default")
	assert_false(bool(overlay.call("is_overlay_visible")))
	assert_false(overlay.is_processing(), "hidden overlay must not process")
	var label := overlay.find_child("PerfLabel", true, false) as Label
	assert_is_not_null(label)
	assert_is_not_null(overlay.find_child("PerfPanel", true, false) as PanelContainer)

	overlay.call("_unhandled_input", _key_event(KEY_F3))
	assert_true(overlay.visible, "F3 should show the overlay")
	assert_true(overlay.is_processing())
	assert_true(overlay.call("is_overlay_visible"))

	overlay.call("_unhandled_input", _key_event(KEY_F3, true, true))
	assert_true(overlay.visible, "key echo must not retoggle")

	overlay.call("_unhandled_input", _key_event(KEY_F2))
	assert_true(overlay.visible, "other keys must not toggle")

	overlay.call("_unhandled_input", _key_event(KEY_F3, false))
	assert_true(overlay.visible, "key release must not toggle")

	overlay.call("_unhandled_input", _key_event(KEY_F3))
	assert_false(overlay.visible, "second F3 press should hide the overlay")
	assert_false(overlay.is_processing())
	overlay.free()
	assert_false(is_instance_valid(overlay), "overlay should free cleanly")


func test_overlay_shows_compact_monospace_metrics_and_throttles_updates() -> void:
	var overlay := _make_overlay()
	overlay.call("set_tier", "High")
	overlay.call("set_render_scale", 0.75)
	overlay.call("set_update_interval", 0.25)
	overlay.call("set_overlay_visible", true)
	var label := overlay.find_child("PerfLabel", true, false) as Label
	assert_is_not_null(label)
	assert_true(label.has_theme_font_override("font"), "overlay should use a monospace font")
	var font := label.get_theme_font("font")
	assert_true(font is SystemFont, "overlay font should be a SystemFont")
	if font is SystemFont:
		assert_true((font as SystemFont).font_names.size() > 0)
		assert_true("monospace" in (font as SystemFont).font_names)
	assert_eq(label.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	var panel := overlay.find_child("PerfPanel", true, false) as PanelContainer
	assert_eq(panel.mouse_filter, Control.MOUSE_FILTER_IGNORE)

	var text: String = str(overlay.call("get_text"))
	assert_eq(text, label.text)
	for token in [
		"FPS", "avg", "p95", "proc", "phys", "draw", "prims", "objs",
		"video", "tex", "buf", "nodes", "tier", "scale", "renderer",
	]:
		assert_true(text.contains(token), "overlay text missing %s" % token)
	assert_true(text.contains("High"))
	assert_true(text.contains("0.75"))
	assert_true(text.contains(" F3 "), "overlay should identify its F3 toggle")

	var metrics: Dictionary = overlay.call("get_metrics")
	for key in [
		"fps", "avg_ms", "p95_ms", "process_ms", "physics_ms", "draw_calls",
		"primitives", "objects", "video_mem_mb", "texture_mem_mb",
		"buffer_mem_mb", "active_nodes", "frames_drawn", "tier", "render_scale",
		"renderer",
	]:
		assert_has(metrics, key)
	assert_eq(str(metrics["tier"]), "High")
	assert_in_delta(float(metrics["render_scale"]), 0.75, 0.001)
	assert_greater_equal(float(metrics["fps"]), 0.0)
	assert_greater_equal(float(metrics["avg_ms"]), 0.0)
	assert_greater_equal(int(metrics["active_nodes"]), 0)

	var refreshes_before: int = int(overlay.call("get_refresh_count"))
	overlay.call("_process", 0.05)
	assert_eq(int(overlay.call("get_refresh_count")), refreshes_before, "updates must be throttled")
	overlay.call("_process", 0.10)
	assert_eq(int(overlay.call("get_refresh_count")), refreshes_before)
	overlay.call("_process", 0.10)
	assert_eq(int(overlay.call("get_refresh_count")), refreshes_before + 1, "label should refresh near 4 Hz")
	var refreshed: Dictionary = overlay.call("get_metrics")
	assert_greater_equal(int(refreshed["frames_drawn"]), 0)
	assert_true(str(refreshed["renderer"]) != "" or DisplayServer.get_name() == "headless")
	overlay.call("set_overlay_visible", false)
	var hidden_refresh_count: int = int(overlay.call("get_refresh_count"))
	overlay.call("_process", 1.0)
	assert_eq(int(overlay.call("get_refresh_count")), hidden_refresh_count, "hidden overlay must not process")
	overlay.free()
	assert_false(is_instance_valid(overlay), "overlay should free cleanly")


func test_overlay_is_headless_safe_without_viewport_or_gpu() -> void:
	if DisplayServer.get_name() == "headless":
		assert_eq(DisplayServer.get_name(), "headless")
	var overlay: CanvasLayer = PerfOverlayScript.new()
	overlay.call("set_overlay_visible", true)
	var text: String = str(overlay.call("get_text"))
	assert_false(text.is_empty())
	assert_true(text.contains("renderer"))
	assert_true(text.contains("tier"))
	overlay.free()
	assert_false(is_instance_valid(overlay))
