extends "res://tests/framework/test_case.gd"

## Runtime audio manager tests: bus gains/mute, focus/pause ducking, pooled
## voices without leaks, loop layers, dynamic music/ambience state and stings.
## Uses the dummy/headless audio server and avoids real playback timing.

func before_each() -> void:
	AudioManager.apply_settings(AudioRules.default_settings())
	AudioManager.set_paused(false)
	AudioManager.set_window_focused(true)
	AudioManager.set_music_state("silent", true)
	AudioManager.update_ambient({}, true)
	AudioManager.reset_play_stats()


func after_each() -> void:
	AudioManager.apply_settings(AudioRules.default_settings())
	AudioManager.set_paused(false)
	AudioManager.set_window_focused(true)
	AudioManager.set_music_state("silent", true)
	AudioManager.update_ambient({}, true)
	AudioManager.reset_play_stats()


func test_apply_settings_drives_bus_volumes_and_mute():
	AudioManager.apply_settings({
		"master_volume": 50.0,
		"music_volume": 20.0,
		"sfx_volume": 75.0,
		"ambient_volume": 10.0,
		"ui_volume": 100.0,
		"muted": false,
	})
	for pair in [["Master", "master_volume"], ["Music", "music_volume"], ["SFX", "sfx_volume"], ["Ambient", "ambient_volume"], ["UI", "ui_volume"]]:
		var bus_name := str(pair[0])
		var key := str(pair[1])
		var settings: Dictionary = AudioManager.current_settings()
		var index := AudioManager.bus_index(bus_name)
		assert_greater_equal(index, 0)
		assert_false(AudioServer.is_bus_mute(index), "%s should be audible" % bus_name)
		assert_in_delta(
			AudioServer.get_bus_volume_db(index),
			AudioRules.bus_volume_db(settings, bus_name),
			0.01,
			"%s bus volume should follow %s" % [bus_name, key]
		)

	AudioManager.apply_settings({"master_volume": 80.0, "sfx_volume": 0.0, "ui_volume": 80.0, "muted": true})
	assert_true(AudioServer.is_bus_mute(AudioManager.bus_index("Master")), "muted master bus should be muted")
	assert_true(AudioServer.is_bus_mute(AudioManager.bus_index("SFX")), "zero percent bus should be muted")
	assert_in_delta(AudioServer.get_bus_volume_db(AudioManager.bus_index("SFX")), -80.0, 0.01)
	assert_true(AudioServer.is_bus_mute(AudioManager.bus_index("UI")) if bool(AudioManager.current_settings().get("muted", false)) else false)

	AudioManager.apply_settings({"master_volume": 80.0, "ui_volume": 80.0, "muted": false})
	assert_false(AudioServer.is_bus_mute(AudioManager.bus_index("Master")))
	assert_false(AudioServer.is_bus_mute(AudioManager.bus_index("UI")))
	assert_in_delta(AudioServer.get_bus_volume_db(AudioManager.bus_index("Master")), linear_to_db(0.8), 0.01)


func test_focus_and_pause_ducking_apply_and_restore():
	AudioManager.apply_settings({
		"master_volume": 100.0,
		"music_volume": 100.0,
		"sfx_volume": 100.0,
		"ambient_volume": 100.0,
		"ui_volume": 100.0,
		"muted": false,
	})
	var sfx_index := AudioManager.bus_index("SFX")
	var ui_index := AudioManager.bus_index("UI")
	var master_index := AudioManager.bus_index("Master")
	assert_in_delta(AudioServer.get_bus_volume_db(sfx_index), 0.0, 0.01)

	AudioManager.set_window_focused(false)
	assert_true(AudioManager.is_window_focus_ducked())
	assert_in_delta(AudioServer.get_bus_volume_db(sfx_index), linear_to_db(AudioManager.FOCUS_DUCK_LINEAR), 0.01)
	assert_in_delta(AudioServer.get_bus_volume_db(ui_index), linear_to_db(AudioManager.FOCUS_UI_DUCK_LINEAR), 0.01)
	assert_in_delta(AudioServer.get_bus_volume_db(master_index), 0.0, 0.01, "master gain is not focus-ducked twice")
	AudioManager.set_window_focused(true)
	assert_false(AudioManager.is_window_focus_ducked())
	assert_in_delta(AudioServer.get_bus_volume_db(sfx_index), 0.0, 0.01)

	AudioManager.set_paused(true)
	assert_true(AudioManager.is_paused_ducked())
	assert_in_delta(AudioServer.get_bus_volume_db(sfx_index), linear_to_db(AudioManager.PAUSE_DUCK_LINEAR), 0.01)
	assert_in_delta(AudioServer.get_bus_volume_db(ui_index), 0.0, 0.01, "UI stays audible while paused")
	AudioManager.set_window_focused(false)
	var combined := linear_to_db(AudioManager.PAUSE_DUCK_LINEAR * AudioManager.FOCUS_DUCK_LINEAR)
	assert_in_delta(AudioServer.get_bus_volume_db(sfx_index), combined, 0.01)
	AudioManager.set_window_focused(true)
	AudioManager.set_paused(false)
	assert_false(AudioManager.is_paused_ducked())
	assert_in_delta(AudioServer.get_bus_volume_db(sfx_index), 0.0, 0.01)


func test_pooled_playback_records_events_without_leaking_nodes():
	var child_count_before := AudioManager.get_child_count()
	var pool_before: Dictionary = AudioManager.voice_pool_sizes()
	var first_button := AudioManager.play("ui_click")
	assert_is_not_null(first_button, "known sound should return a pooled player")
	assert_eq(AudioManager.play_counts.get("ui_click", 0), 1)
	assert_eq(AudioManager.last_played_sound, "ui_click")
	assert_eq(first_button.stream, load(AudioRules.sound_path("ui_click")))
	assert_eq(first_button.bus, "UI")
	assert_is_null(AudioManager.play("definitely_not_a_sound"))
	assert_eq(AudioManager.last_played_sound, "ui_click", "unknown sound must not change stats")

	var three_d := AudioManager.play_3d("enemy_rifle_shot", Vector3(12.0, 3.0, -8.0))
	assert_is_not_null(three_d)
	assert_eq(AudioManager.last_played_position, Vector3(12.0, 3.0, -8.0))
	assert_eq(three_d.bus, "SFX")
	assert_in_delta(three_d.unit_size, float(AudioRules.sound_spec("enemy_rifle_shot").get("unit_size", 0.0)), 0.001)
	assert_in_delta(three_d.max_distance, float(AudioRules.sound_spec("enemy_rifle_shot").get("max_distance", 0.0)), 0.001)
	assert_true(three_d.pitch_scale >= 0.9 and three_d.pitch_scale <= 1.1, "pitch jitter should stay bounded")

	for i in range(40):
		AudioManager.play("footstep_dirt_1")
		AudioManager.play_3d("impact_dirt", Vector3(float(i), 0.0, 0.0))
	assert_eq(AudioManager.play_counts.get("footstep_dirt_1", 0), 40)
	assert_eq(AudioManager.play_counts.get("impact_dirt", 0), 40)
	assert_eq(AudioManager.get_child_count(), child_count_before, "one-shot playback must reuse pooled voices")
	assert_eq(AudioManager.voice_pool_sizes(), pool_before)
	assert_eq(AudioManager.active_voice_count(), 0, "headless/out-of-tree dummy voices do not report playback")

	var jitter_values: Dictionary = {}
	for i in range(8):
		var player := AudioManager.play("weapon_rifle_m24")
		if player != null:
			jitter_values[snappedf(player.pitch_scale, 0.001)] = true
	assert_greater(jitter_values.size(), 1, "variation should jitter repeated weapon shots")

	AudioManager.set_music_state("combat", true)
	for layer in AudioRules.MUSIC_LAYERS.keys():
		var loop_player := AudioManager.get_node_or_null("Loop_" + str(AudioRules.MUSIC_LAYERS[layer])) as AudioStreamPlayer
		assert_is_not_null(loop_player, "music layer loop player should exist: %s" % layer)
		if loop_player != null:
			assert_eq(loop_player.bus, "Music")
	var after_music := AudioManager.get_child_count()
	AudioManager.set_music_state("travel", true)
	AudioManager.set_music_state("combat", true)
	assert_eq(AudioManager.get_child_count(), after_music, "loop players are reused, not recreated")


func test_dynamic_music_state_transitions_and_immediate_gain_settle():
	AudioManager.set_music_state("menu", true)
	assert_eq(AudioManager.get_music_state(), "menu")
	var menu_targets: Dictionary = AudioManager.get_music_targets()
	assert_in_delta(float(menu_targets.get("drone", 1.0)), 0.0, 0.0001)
	assert_in_delta(float(menu_targets.get("percussion", 1.0)), 0.0, 0.0001)
	assert_in_delta(float(menu_targets.get("tension", 1.0)), 0.0, 0.0001)
	assert_eq(AudioManager.get_music_gains(), menu_targets)

	AudioManager.set_music_state("combat", false)
	assert_eq(AudioManager.get_music_state(), "combat")
	var combat_targets: Dictionary = AudioManager.get_music_targets()
	assert_greater(float(combat_targets.get("percussion", 0.0)), float(menu_targets.get("percussion", 0.0)))
	assert_greater(float(combat_targets.get("tension", 0.0)), float(menu_targets.get("tension", 0.0)))
	# Non-immediate transitions keep current gains until _process ticks toward the target.
	assert_in_delta(float(AudioManager.get_music_gains().get("percussion", 1.0)), float(menu_targets.get("percussion", 0.0)), 0.0001)
	AudioManager._process(0.1)
	var eased := float(AudioManager.get_music_gains().get("percussion", 0.0))
	assert_greater(eased, 0.0)
	assert_less(eased, float(combat_targets.get("percussion", 1.0)))
	for i in range(40):
		AudioManager._process(0.25)
	for layer in AudioRules.MUSIC_LAYERS.keys():
		assert_in_delta(float(AudioManager.get_music_gains()[layer]), float(combat_targets[layer]), 0.001, "music fade should settle on state target")

	AudioManager.set_music_state("not_a_real_state", true)
	assert_eq(AudioManager.get_music_state(), "silent")
	for layer in AudioRules.MUSIC_LAYERS.keys():
		assert_in_delta(float(AudioManager.get_music_targets()[layer]), 0.0, 0.0001)
	AudioManager._process(0.01)
	var silent_player_found := false
	for child in AudioManager.get_children():
		if child is AudioStreamPlayer and str(child.name).begins_with("Loop_music_"):
			silent_player_found = true
	assert_true(silent_player_found)


func test_ambient_bed_layers_follow_weather_state_and_stop_cleanly():
	AudioManager.update_ambient({"wind": 0.8, "rain": 0.6, "mud": 0.4, "fire": 0.3, "artillery": 0.7, "battle": 0.9}, true)
	var targets: Dictionary = AudioManager.get_ambient_targets()
	assert_in_delta(float(targets["wind"]), 0.8, 0.0001)
	assert_in_delta(float(targets["rain"]), 0.6, 0.0001)
	assert_in_delta(float(targets["mud"]), 0.4, 0.0001)
	assert_in_delta(float(targets["fire"]), 0.3, 0.0001)
	assert_in_delta(float(targets["artillery"]), 0.7, 0.0001)
	assert_in_delta(float(targets["battle"]), 0.9, 0.0001)
	assert_eq(AudioManager.get_ambient_gains(), targets)
	for known in ["amb_wind_loop", "amb_rain_loop", "amb_mud_loop", "amb_fire_loop", "amb_artillery_loop", "amb_remote_gunfire_loop"]:
		var player := AudioManager.get_node_or_null("Loop_" + known) as AudioStreamPlayer
		assert_is_not_null(player, "ambient loop player should exist: %s" % known)
		if player != null:
			assert_eq(player.bus, "Ambient")
			assert_true(player.stream is AudioStreamWAV)
			if player.stream is AudioStreamWAV:
				assert_eq((player.stream as AudioStreamWAV).loop_mode, AudioStreamWAV.LOOP_FORWARD)
	AudioManager.update_ambient({"rain": 1.0}, false)
	assert_in_delta(float(AudioManager.get_ambient_targets()["wind"]), 0.0, 0.0001)
	AudioManager._process(4.0)
	assert_in_delta(float(AudioManager.get_ambient_gains()["rain"]), 1.0, 0.001)
	AudioManager.update_ambient({}, true)
	for layer in AudioRules.AMBIENT_LAYERS.keys():
		assert_in_delta(float(AudioManager.get_ambient_gains()[layer]), 0.0, 0.0001)


func test_menu_and_result_transitions_play_correct_stings():
	AudioManager.enter_menu()
	assert_eq(AudioManager.get_music_state(), "menu")
	for layer in AudioRules.MUSIC_LAYERS.keys():
		assert_in_delta(float(AudioManager.get_music_targets()[layer]), 0.0, 0.0001, "menus are silent (no drone hum)")
	assert_eq(AudioManager.play_counts.get("music_extract_sting", 0), 0)
	for layer in AudioRules.AMBIENT_LAYERS.keys():
		assert_in_delta(float(AudioManager.get_ambient_targets()[layer]), 0.0, 0.0001)
	AudioManager.enter_result("completed")
	assert_eq(AudioManager.get_music_state(), "debrief")
	assert_eq(AudioManager.play_counts.get("music_extract_sting", 0), 1)
	assert_eq(AudioManager.get_music_targets().size(), AudioRules.MUSIC_LAYERS.size())
	AudioManager.enter_result("failed")
	assert_eq(AudioManager.play_counts.get("music_debrief_sting", 0), 1)
	assert_eq(AudioManager.play_counts.get("music_extract_sting", 0), 1)
	AudioManager.stop_ambient()
	for layer in AudioRules.AMBIENT_LAYERS.keys():
		assert_in_delta(float(AudioManager.get_ambient_targets()[layer]), 0.0, 0.0001)
	assert_true(AudioManager.is_sound_loaded("music_drone_loop"))
	assert_false(AudioManager.is_sound_loaded("not_a_sound"))
