extends "res://tests/framework/test_case.gd"

## Settings-screen graphics quality preset and UI-scale tokens: deterministic
## renderer parameter mapping, UI-scale factors and persisted form tokens.

const SettingsScript = preload("res://game/src/ui/settings.gd")
const SaveServiceScript = preload("res://game/src/app/save_service.gd")
const SAVE_PATH := "user://test_settings_quality_save.json"
const JOURNAL_PATH := "user://test_settings_quality_journal.json"


func before_each() -> void:
	for path in [SAVE_PATH, JOURNAL_PATH, SAVE_PATH + ".tmp", JOURNAL_PATH + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	GameState.save_service = SaveServiceScript.new(SAVE_PATH, JOURNAL_PATH)
	GameState.new_profile(false)


func after_each() -> void:
	for path in [SAVE_PATH, JOURNAL_PATH, SAVE_PATH + ".tmp", JOURNAL_PATH + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _make_settings() -> Control:
	var settings: Control = (load("res://game/src/ui/settings.tscn") as PackedScene).instantiate() as Control
	settings.call("_ready")
	return settings


func test_quality_parameters_map_to_renderer_tiers() -> void:
	var high := SettingsScript.quality_parameters("high")
	assert_eq(int(high.get("shadow_size", 0)), 2048)
	assert_eq(int(high.get("shadow_splits", 0)), 2)
	assert_eq(int(high.get("soft_shadow_filter", 0)), 2)
	assert_false(bool(high.get("ssao", true)))
	assert_in_delta(float(high.get("render_scale", 0.0)), 1.0, 0.0001)
	var low := SettingsScript.quality_parameters("low")
	assert_eq(int(low.get("shadow_size", 0)), 1024)
	assert_eq(int(low.get("soft_shadow_filter", 0)), 1)
	assert_less(float(low.get("render_scale", 0.0)), 1.0)
	var ultra := SettingsScript.quality_parameters("ultra")
	assert_eq(int(ultra.get("shadow_size", 0)), 4096)
	assert_eq(int(ultra.get("soft_shadow_filter", 0)), 3)
	assert_true(bool(ultra.get("ssao", false)))
	# Unknown/missing presets fall back to the High bar (2048/2/filter 2).
	var fallback := SettingsScript.quality_parameters("garbage")
	assert_eq(int(fallback.get("shadow_size", 0)), 2048)
	assert_eq(int(fallback.get("soft_shadow_filter", 0)), 2)


func test_ui_scale_factor_presets() -> void:
	assert_in_delta(SettingsScript.ui_scale_factor("100%"), 1.0, 0.0001)
	assert_in_delta(SettingsScript.ui_scale_factor("90%"), 0.9, 0.0001)
	assert_in_delta(SettingsScript.ui_scale_factor("110%"), 1.1, 0.0001)
	assert_in_delta(SettingsScript.ui_scale_factor("125%"), 1.25, 0.0001)
	assert_in_delta(SettingsScript.ui_scale_factor("junk"), 1.0, 0.0001)


func test_settings_form_saves_quality_and_scale_tokens() -> void:
	var settings := _make_settings()
	var quality := settings.find_child("QualityPreset", true, false) as OptionButton
	var scale := settings.find_child("UiScalePreset", true, false) as OptionButton
	assert_is_not_null(quality)
	assert_is_not_null(scale)
	assert_eq(str(quality.get_item_text(quality.selected)), "High")
	quality.select(3)  # Ultra
	settings.call("_on_quality_preset_selected", 3)
	scale.select(3)  # 125%
	settings.call("_on_ui_scale_selected", 3)
	settings.call("_save")
	var loaded: Dictionary = GameState.save_service.load_profile()
	var saved: Dictionary = (loaded.get("company", {}) as Dictionary).get("settings", {})
	assert_eq(str(saved.get("quality_preset", "")), "ultra")
	assert_eq(str(saved.get("ui_scale", "")), "125%")
	settings.free()
