extends "res://tests/framework/test_case.gd"

## Pure tests for AudioRules: settings normalization/migration, bus dB,
## dynamic music/ambient targets, sound mapping helpers and keybind rules.

func test_default_settings_cover_audio_aim_video_and_accessibility():
	var defaults := AudioRules.default_settings()
	for key in AudioRules.VOLUME_KEYS:
		assert_true(defaults.has(key), "default settings missing %s" % key)
		assert_true(float(defaults[key]) > 0.0 and float(defaults[key]) <= 100.0)
	assert_false(bool(defaults.get("muted", true)))
	assert_true(bool(defaults.get("sound_enabled", false)))
	assert_in_delta(float(defaults.get("mouse_sensitivity", 0.0)), 1.0, 0.0001)
	assert_false(bool(defaults.get("invert_y", true)))
	assert_in_delta(float(defaults.get("fov", 0.0)), AudioRules.FOV_DEFAULT, 0.0001)
	assert_true(bool(defaults.get("fullscreen", false)))
	assert_true(bool(defaults.get("vsync", false)))
	assert_false(bool(defaults.get("high_contrast", true)))
	assert_false(bool(defaults.get("reduced_motion", true)))
	assert_true(bool(defaults.get("subtitles", false)))
	assert_eq((defaults.get("keybinds", {}) as Dictionary).size(), AudioRules.KEYBIND_ACTIONS.size())


func test_normalize_settings_clamps_ranges_and_migrates_legacy_fields():
	var normalized := AudioRules.normalize_settings({
		"difficulty": "hard",
		"master_volume": 150.0,
		"music_volume": -20.0,
		"sfx_volume": "not-a-number",
		"ambient_volume": 42.0,
		"ui_volume": 0.0,
		"mouse_sensitivity": 9.0,
		"invert_y": 1,
		"fov": 500.0,
		"fullscreen": false,
		"vsync": 0,
		"high_contrast": true,
		"reduced_motion": "true",
		"subtitles": false,
	})
	assert_eq(str(normalized["difficulty"]), "hard")
	assert_in_delta(float(normalized["master_volume"]), 100.0, 0.0001)
	assert_in_delta(float(normalized["music_volume"]), 0.0, 0.0001)
	assert_in_delta(float(normalized["sfx_volume"]), 85.0, 0.0001, "non-numeric volume falls back to default")
	assert_in_delta(float(normalized["ambient_volume"]), 42.0, 0.0001)
	assert_in_delta(float(normalized["ui_volume"]), 0.0, 0.0001)
	assert_in_delta(float(normalized["mouse_sensitivity"]), AudioRules.SENS_MAX, 0.0001)
	assert_true(bool(normalized["invert_y"]))
	assert_in_delta(float(normalized["fov"]), AudioRules.FOV_MAX, 0.0001)
	assert_false(bool(normalized["fullscreen"]))
	assert_false(bool(normalized["vsync"]))
	assert_true(bool(normalized["high_contrast"]))
	assert_true(bool(normalized["reduced_motion"]))
	assert_false(bool(normalized["subtitles"]))
	assert_false(bool(normalized["muted"]))
	assert_true(bool(normalized["sound_enabled"]))

	var clamped_low := AudioRules.normalize_settings({
		"mouse_sensitivity": -3.0,
		"fov": 1.0,
		"ambient_volume": 999,
	})
	assert_in_delta(float(clamped_low["mouse_sensitivity"]), AudioRules.SENS_MIN, 0.0001)
	assert_in_delta(float(clamped_low["fov"]), AudioRules.FOV_MIN, 0.0001)
	assert_in_delta(float(clamped_low["ambient_volume"]), 100.0, 0.0001)

	# Legacy sound_enabled=false migrates to muted=true; bool coercion handles strings.
	var legacy_muted := AudioRules.normalize_settings({"sound_enabled": "false"})
	assert_true(bool(legacy_muted["muted"]))
	assert_false(bool(legacy_muted["sound_enabled"]))
	var legacy_on := AudioRules.normalize_settings({"sound_enabled": "1"})
	assert_false(bool(legacy_on["muted"]))
	assert_true(bool(legacy_on["sound_enabled"]))
	var invalid := AudioRules.normalize_settings("broken")
	assert_in_delta(float(invalid["master_volume"]), 80.0, 0.0001)
	var non_finite := AudioRules.normalize_settings({"master_volume": NAN, "fov": INF})
	assert_in_delta(float(non_finite["master_volume"]), 80.0, 0.0001)
	assert_in_delta(float(non_finite["fov"]), AudioRules.FOV_DEFAULT, 0.0001)


func test_bus_volume_conversion_respects_mute_and_zero():
	AudioManager.ensure_buses()
	assert_greater_equal(AudioManager.bus_index("SFX"), 0)
	var settings := AudioRules.default_settings()
	settings["master_volume"] = 50.0
	settings["sfx_volume"] = 25.0
	settings["ui_volume"] = 0.0
	assert_in_delta(AudioRules.bus_volume_db(settings, "Master"), linear_to_db(0.5), 0.0001)
	assert_in_delta(AudioRules.bus_volume_db(settings, "SFX"), linear_to_db(0.25), 0.0001)
	assert_less_equal(AudioRules.bus_volume_db(settings, "UI"), -79.0)
	assert_in_delta(AudioRules.bus_percent(settings, "SFX"), 25.0, 0.0001)
	settings["muted"] = true
	assert_less_equal(AudioRules.bus_volume_db(settings, "Master"), -79.0)
	assert_less_equal(AudioRules.bus_volume_db(settings, "Music"), -79.0)
	assert_eq(AudioRules.volume_key_for_bus("Ambient"), "ambient_volume")


func test_dynamic_music_states_and_ambient_layer_gains_are_bounded():
	var states: Array = AudioRules.music_states()
	assert_true(states.has("menu") and states.has("travel") and states.has("combat") and states.has("extract") and states.has("debrief") and states.has("defense"))
	for state in states:
		var gains := AudioRules.music_layer_gains(str(state))
		for layer in AudioRules.MUSIC_LAYERS.keys():
			assert_true(gains.has(layer), "%s missing layer %s" % [state, layer])
			var value := float(gains[layer])
			assert_true(value >= 0.0 and value <= 1.0, "%s.%s out of range: %s" % [state, layer, value])
	var silent := AudioRules.music_layer_gains("silent")
	for layer in AudioRules.MUSIC_LAYERS.keys():
		assert_in_delta(float(silent[layer]), 0.0, 0.0001)
	var travel := AudioRules.music_layer_gains("travel")
	var combat := AudioRules.music_layer_gains("combat")
	var defense := AudioRules.music_layer_gains("defense")
	assert_greater(float(combat["percussion"]), float(travel["percussion"]), "combat should add percussion over travel")
	assert_greater(float(combat["tension"]), float(travel["tension"]), "combat should add tension over travel")
	assert_greater_equal(float(defense["percussion"]), float(combat["percussion"]))
	assert_in_delta(float(AudioRules.music_layer_gains("unknown_state")["drone"]), 0.0, 0.0001)

	var ambient := AudioRules.ambient_gains({"wind": 2.0, "rain": -1.0, "fire": 0.4})
	for layer in AudioRules.AMBIENT_LAYERS.keys():
		assert_true(ambient.has(layer), "ambient state missing %s" % layer)
		var value := float(ambient[layer])
		assert_true(value >= 0.0 and value <= 1.0)
	assert_in_delta(float(ambient["wind"]), 1.0, 0.0001)
	assert_in_delta(float(ambient["rain"]), 0.0, 0.0001)
	assert_in_delta(float(ambient["fire"]), 0.4, 0.0001)
	assert_in_delta(float(ambient["battle"]), 0.0, 0.0001)


func test_sound_mapping_helpers_cover_weapons_movement_impacts_ui_and_stings():
	var weapon_sounds: Dictionary = {}
	for weapon_id in ["rifle_m24", "rifle_30cal", "shotgun_12ga", "pistol_1911", "mg_browning"]:
		var sound_name := AudioRules.weapon_sound(weapon_id)
		assert_true(AudioRules.ALL_SOUNDS.has(sound_name), "unknown weapon sound %s" % sound_name)
		weapon_sounds[sound_name] = true
	assert_eq(weapon_sounds.size(), 5)
	assert_eq(AudioRules.weapon_sound(""), "weapon_rifle_m24")
	assert_eq(AudioRules.weapon_sound("nonexistent"), "weapon_rifle_m24")
	assert_eq(AudioRules.reload_sound("rifle_m24"), "reload_rifle")
	assert_eq(AudioRules.reload_sound("rifle_30cal"), "reload_rifle")
	assert_eq(AudioRules.reload_sound("pistol_1911"), "reload_pistol")
	assert_eq(AudioRules.reload_sound("mg_browning"), "reload_mg")
	assert_eq(AudioRules.reload_sound("shotgun_12ga"), "reload_shotgun")
	assert_eq(AudioRules.enemy_fire_sound("german_machine_gunner"), "enemy_mg_shot")
	assert_eq(AudioRules.enemy_fire_sound("german_soldier"), "enemy_rifle_shot")
	assert_eq(AudioRules.footstep_sound(false, false, 0), "footstep_dirt_1")
	assert_eq(AudioRules.footstep_sound(false, false, 1), "footstep_dirt_2")
	assert_eq(AudioRules.footstep_sound(false, false, 5), "footstep_dirt_3")
	assert_eq(AudioRules.footstep_sound(true, false, 0), "footstep_dirt_crouch")
	assert_eq(AudioRules.footstep_sound(false, true, 0), "footstep_dirt_sprint")
	assert_eq(AudioRules.whiz_sound(0), "bullet_whiz_1")
	assert_eq(AudioRules.whiz_sound(1), "bullet_whiz_2")
	assert_eq(AudioRules.impact_sound(true, false, 0), "impact_thud")
	assert_eq(AudioRules.impact_sound(false, true, 0), "impact_dirt")
	assert_eq(AudioRules.impact_sound(false, false, 0), "impact_wood")
	assert_eq(AudioRules.impact_sound(false, false, 1), "impact_metal")
	assert_eq(AudioRules.ui_sound_for_button("primary", "Save"), "ui_confirm")
	assert_eq(AudioRules.ui_sound_for_button("danger", "Abort"), "ui_error")
	assert_eq(AudioRules.ui_sound_for_button("secondary", "Back to Hub"), "ui_back")
	assert_eq(AudioRules.ui_sound_for_button("ghost", "Main Menu"), "ui_back")
	assert_eq(AudioRules.ui_sound_for_button("secondary", "Deploy"), "ui_click")
	assert_eq(AudioRules.music_sting_for_result("completed"), "music_extract_sting")
	assert_eq(AudioRules.music_sting_for_result("failed"), "music_debrief_sting")


func test_keybind_defaults_apply_to_input_map_and_validate_overrides():
	var defaults := AudioRules.default_keybinds()
	assert_eq(defaults.size(), AudioRules.KEYBIND_ACTIONS.size())
	assert_eq(AudioRules.keybind_summary(defaults, "move_forward"), "W")
	var crouch_codes: Array = defaults["crouch"]
	assert_true(crouch_codes.has(KEY_CTRL) and crouch_codes.has(KEY_C))
	assert_eq(AudioRules.normalize_keybinds({"move_forward": [KEY_I], "crouch": [KEY_V, KEY_V, KEY_X, KEY_Y]}), {
		"move_forward": [KEY_I],
		"move_back": [KEY_S],
		"move_left": [KEY_A],
		"move_right": [KEY_D],
		"interact": [KEY_F],
		"crouch": [KEY_V, KEY_X],
		"sprint": [KEY_SHIFT],
		"jump": [KEY_SPACE],
		"lean_left": [KEY_Q],
		"lean_right": [KEY_E],
	})
	var invalid := AudioRules.normalize_keybinds({"move_forward": [0, -4], "jump": "oops", "bogus": [KEY_Q]})
	assert_eq(int((invalid["move_forward"] as Array)[0]), KEY_W, "invalid keycodes fall back to default")
	assert_eq(int((invalid["jump"] as Array)[0]), KEY_SPACE)
	assert_false(invalid.has("bogus"))
	assert_eq(AudioRules.normalize_keybinds(null).size(), AudioRules.KEYBIND_ACTIONS.size())
	var single_int := AudioRules.normalize_keybinds({"interact": KEY_F})
	assert_eq(int((single_int["interact"] as Array)[0]), KEY_F)

	var rebound := defaults.duplicate(true)
	rebound["move_forward"] = [KEY_I]
	rebound["crouch"] = [KEY_X]
	var applied := AudioRules.apply_keybinds(rebound, true)
	assert_eq(int((applied["move_forward"] as Array)[0]), KEY_I)
	var forward_keys: Array = []
	for event in InputMap.action_get_events("move_forward"):
		if event is InputEventKey:
			forward_keys.append((event as InputEventKey).physical_keycode)
	assert_eq(forward_keys, [KEY_I], "rebind should replace the InputMap key")
	var crouch_keys: Array = []
	for event in InputMap.action_get_events("crouch"):
		if event is InputEventKey:
			crouch_keys.append((event as InputEventKey).physical_keycode)
	assert_eq(crouch_keys, [KEY_X])
	assert_true(AudioRules.keybind_label(KEY_I).length() > 0)

	# Always restore project defaults for later tests.
	AudioRules.apply_keybinds(AudioRules.default_keybinds(), true)
	var restored: Array = []
	for event in InputMap.action_get_events("move_forward"):
		if event is InputEventKey:
			restored.append((event as InputEventKey).physical_keycode)
	assert_eq(restored, [KEY_W])
