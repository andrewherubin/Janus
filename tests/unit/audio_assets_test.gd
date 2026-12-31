extends "res://tests/framework/test_case.gd"

## Verifies generated audio assets import into Godot and cover the gameplay
## sound catalog, plus bus/autoload wiring.

const EXPECTED_SOUND_COUNT := 62
const WEAPON_IDS := ["rifle_m24", "rifle_30cal", "shotgun_12ga", "pistol_1911", "mg_browning"]
const LOOP_SOUNDS := [
	"amb_wind_loop", "amb_rain_loop", "amb_mud_loop", "amb_fire_loop",
	"amb_artillery_loop", "amb_remote_gunfire_loop",
	"music_drone_loop", "music_percussion_loop", "music_tension_loop",
]


func test_every_catalog_sound_exists_and_imports_as_mono_wav():
	assert_eq(AudioRules.ALL_SOUNDS.size(), EXPECTED_SOUND_COUNT)
	var seen: Dictionary = {}
	for sound_name in AudioRules.ALL_SOUNDS:
		assert_false(seen.has(sound_name), "duplicate catalog sound %s" % sound_name)
		seen[sound_name] = true
		var path := AudioRules.sound_path(sound_name)
		assert_true(path.begins_with("res://game/assets/audio/"), "audio assets must stay in the local asset dir")
		assert_true(ResourceLoader.exists(path), "missing generated audio asset: %s" % path)
		var resource: Variant = load(path)
		assert_true(resource is AudioStreamWAV, "%s should import as AudioStreamWAV" % sound_name)
		if resource is AudioStreamWAV:
			var wav := resource as AudioStreamWAV
			assert_eq(wav.mix_rate, 22050)
			assert_false(wav.stereo, "generated audio is mono")
			assert_greater(wav.get_length(), 0.04, "%s has no duration" % sound_name)
			assert_less(wav.get_length(), 9.0, "%s is longer than the compact asset budget allows" % sound_name)


func test_loop_sounds_are_long_beds_and_one_shots_are_short():
	var loop_seen: Dictionary = {}
	for sound_name in AudioRules.ALL_SOUNDS:
		var wav := load(AudioRules.sound_path(sound_name)) as AudioStreamWAV
		assert_is_not_null(wav)
		if LOOP_SOUNDS.has(sound_name):
			loop_seen[sound_name] = true
			assert_true(bool(AudioRules.sound_spec(sound_name).get("loop", false)), "%s should be marked loop" % sound_name)
			assert_greater_equal(wav.get_length(), 4.9, "%s loop should be long enough for seamless ambience" % sound_name)
		else:
			assert_false(bool(AudioRules.sound_spec(sound_name).get("loop", false)), "%s should be a one-shot" % sound_name)
			assert_less_equal(wav.get_length(), 3.7, "%s one-shot should stay short" % sound_name)
	assert_eq(loop_seen.size(), LOOP_SOUNDS.size())


func test_spec_catalog_covers_gameplay_categories_with_valid_buses():
	var valid_buses := {}
	for bus_name in AudioRules.BUSES:
		valid_buses[bus_name] = true
	for sound_name in AudioRules.ALL_SOUNDS:
		var spec := AudioRules.sound_spec(sound_name)
		assert_true(valid_buses.has(str(spec.get("bus", ""))), "%s uses unknown bus %s" % [sound_name, spec.get("bus", "")])
		assert_eq(str(spec.get("file", "")), AudioRules.sound_path(sound_name))
		assert_greater(float(spec.get("max_distance", 0.0)), 0.0)
		assert_greater(float(spec.get("unit_size", 0.0)), 0.0)
		assert_true(float(spec.get("volume_db", 0.0)) <= 4.0)
		var priority := float(spec.get("priority", 0.0))
		assert_greater(priority, 0.0)

	var weapon_sounds: Dictionary = {}
	for weapon_id in WEAPON_IDS:
		var fire_sound := AudioRules.weapon_sound(weapon_id)
		assert_true(AudioRules.ALL_SOUNDS.has(fire_sound), "missing weapon fire sound for %s" % weapon_id)
		weapon_sounds[fire_sound] = true
	assert_eq(weapon_sounds.size(), WEAPON_IDS.size(), "each V1 weapon should have a distinct fire sound")
	assert_true(AudioRules.ALL_SOUNDS.has("enemy_rifle_shot"))
	assert_true(AudioRules.ALL_SOUNDS.has("enemy_mg_shot"))
	assert_true(AudioRules.ALL_SOUNDS.has("weapon_mg_burst"))
	for reload_sound in ["reload_rifle", "reload_pistol", "reload_mg", "reload_shotgun", "bolt_cycle", "bolt_cycle_2", "bolt_cycle_3", "grenade_pin", "grenade_fuse", "empty_click", "ads_in"]:
		assert_true(AudioRules.ALL_SOUNDS.has(reload_sound))
	for movement_sound in ["footstep_dirt_1", "footstep_dirt_2", "footstep_dirt_3", "footstep_dirt_crouch", "footstep_dirt_sprint", "footstep_duckboard_1", "footstep_duckboard_2", "footstep_duckboard_3", "jump_gear", "land_thud"]:
		assert_true(AudioRules.ALL_SOUNDS.has(movement_sound))
	for mix_sound in ["impact_dirt", "impact_metal", "impact_wood", "impact_thud", "bullet_whiz_1", "bullet_whiz_2"]:
		assert_true(AudioRules.ALL_SOUNDS.has(mix_sound))
	for ui_sound in ["ui_hover", "ui_click", "ui_confirm", "ui_back", "ui_error", "radio_beep"]:
		assert_true(AudioRules.ALL_SOUNDS.has(ui_sound))
	for cue_sound in ["briefing_cue", "extraction_chime", "hold_progress_chime", "wave_warning"]:
		assert_true(AudioRules.ALL_SOUNDS.has(cue_sound))
	for ww1_sound in ["event_shell_whistle_1", "event_shell_whistle_2"]:
		assert_true(AudioRules.ALL_SOUNDS.has(ww1_sound))


func test_audio_manager_autoload_registers_and_creates_all_buses():
	assert_eq(str(ProjectSettings.get_setting("autoload/AudioManager")), "*res://game/src/app/audio_manager.gd")
	assert_ne(AudioManager, null)
	AudioManager.apply_settings(AudioRules.default_settings())
	for bus_name in AudioRules.BUSES:
		assert_greater_equal(AudioServer.get_bus_index(bus_name), 0, "bus should exist: %s" % bus_name)
		if bus_name != "Master":
			assert_eq(str(AudioServer.get_bus_send(AudioServer.get_bus_index(bus_name))), "Master", "%s should route to Master" % bus_name)
	var sizes: Dictionary = AudioManager.voice_pool_sizes()
	assert_eq(int(sizes.get("2d", 0)), AudioManager.POOL_2D_SIZE)
	assert_eq(int(sizes.get("3d", 0)), AudioManager.POOL_3D_SIZE)
