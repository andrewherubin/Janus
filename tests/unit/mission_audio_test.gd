extends "res://tests/framework/test_case.gd"

## Mission audio hook tests: per-weapon fire/reload/empty sounds, surface
## impacts, enemy fire/whiz, radio subtitle gating, player state cues, pause
## ducking, ambient/music state mapping and ambient battle event sync.

const MissionScript = preload("res://game/src/ui/mission.gd")
const SaveServiceScript = preload("res://game/src/app/save_service.gd")
const SAVE_PATH := "user://test_mission_audio_save.json"
const JOURNAL_PATH := "user://test_mission_audio_journal.json"

var _saved_roster: Array[MercenaryData] = []
var _saved_selected := ""
var _saved_profile: Dictionary = {}
var _saved_save_service = null
var _saved_last_result := ""
var _saved_active_contract: ContractData = null
var _saved_player_xp := 0
var _saved_player_level := 1
var _saved_reward_summary: Dictionary = {}
var _saved_reward_claimed := false


func before_each() -> void:
	_saved_roster = GameState.roster.duplicate()
	_saved_selected = GameState.selected_merc_uuid
	_saved_profile = GameState.profile.duplicate(true)
	_saved_save_service = GameState.save_service
	_saved_last_result = GameState.last_result
	_saved_active_contract = GameState.active_contract
	_saved_player_xp = GameState.player_xp
	_saved_player_level = GameState.player_level
	_saved_reward_summary = GameState.last_reward_summary.duplicate(true)
	_saved_reward_claimed = GameState.mission_reward_claimed
	_cleanup_files()
	GameState.save_service = SaveServiceScript.new(SAVE_PATH, JOURNAL_PATH)
	GameState.profile = GameState.save_service.default_profile()
	GameState.player_xp = 0
	GameState.player_level = 1
	GameState.last_reward_summary = {}
	GameState.mission_reward_claimed = false
	GameState.roster.clear()
	var merc := RosterRules.recruit_merc(911, 2, "vanguard")
	merc.health = 100
	GameState.roster.append(merc)
	GameState.selected_merc_uuid = merc.merc_uuid
	GameState.last_result = ""
	GameState.active_contract = null
	GameState.objectives.clear()
	GameState.mission_started = false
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
	GameState.roster.clear()
	for merc in _saved_roster:
		GameState.roster.append(merc)
	GameState.selected_merc_uuid = _saved_selected
	GameState.profile = _saved_profile
	GameState.save_service = _saved_save_service
	GameState.last_result = _saved_last_result
	GameState.active_contract = _saved_active_contract
	GameState.player_xp = _saved_player_xp
	GameState.player_level = _saved_player_level
	GameState.last_reward_summary = _saved_reward_summary
	GameState.mission_reward_claimed = _saved_reward_claimed
	_cleanup_files()


func _cleanup_files() -> void:
	for path in [SAVE_PATH, JOURNAL_PATH, SAVE_PATH + ".tmp", JOURNAL_PATH + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func test_player_fire_reload_empty_and_impact_hooks_play_expected_sounds():
	var mission: Variant = MissionScript.new()
	var content := ContentService.new()
	var pistol: Dictionary = content.get_weapon("pistol_1911")
	var camera := Camera3D.new()
	camera.position = Vector3.ZERO
	camera.rotation = Vector3.ZERO
	mission.add_child(camera)
	mission._camera = camera
	mission._weapon_id = "pistol_1911"
	mission._weapon_name = str(pistol.get("name", ""))
	mission._weapon_params = CombatBallistics.weapon_params(pistol)
	mission._weapon_automatic = false
	mission._fire_rate = float(pistol.get("fire_rate", 0.15))
	mission._magazine_size = int(pistol.get("magazine_size", 7))
	mission._ammo_in_mag = mission._magazine_size
	mission._fire_cooldown = 0.0
	mission._reload_remaining = 0.0
	mission._sprint_fire_delay = 0.0
	mission._queued_shot = false
	mission._weapon_pose = {"kick": 0.1}
	mission._player_state_by_peer[1] = "alive"
	mission._hit_feedback = ""

	mission._shoot()
	assert_eq(AudioManager.play_counts.get("weapon_pistol_1911", 0), 1, "pistol shot should use its weapon sound")
	assert_eq(mission._ammo_in_mag, mission._magazine_size - 1)
	assert_greater(mission._projectiles.size(), 0)
	assert_true(AudioManager.play_counts.has("weapon_pistol_1911"), "pistol fire count should be recorded")
	assert_false(AudioManager.play_counts.has("weapon_rifle_m24"), "weapon-specific sound should not fall back")

	# Low-ammo radio warning fires once per magazine when shots drop to the threshold.
	mission._ammo_in_mag = 2
	mission._fire_cooldown = 0.0
	mission._low_ammo_warned = false
	mission._shoot()
	assert_eq(AudioManager.play_counts.get("radio_beep", 0), 1, "low-ammo warning should play the radio beep")
	assert_true(mission._low_ammo_warned, "low ammo warning should latch once per magazine")
	mission._fire_cooldown = 0.0
	mission._shoot()
	assert_eq(AudioManager.play_counts.get("radio_beep", 0), 1, "low-ammo warning should only play once per magazine")

	mission._reload_remaining = 0.0
	mission._start_reload()
	assert_eq(AudioManager.play_counts.get("reload_pistol", 0), 1, "reload should use the pistol reload sound")
	assert_eq(str(mission._hit_feedback), "Reloading...")

	mission._ammo_in_mag = mission._magazine_size
	mission._reload_remaining = 0.0
	mission._start_reload()
	assert_eq(AudioManager.play_counts.get("empty_click", 0), 1, "full-magazine reload attempt should click")
	assert_eq(str(mission._hit_feedback), "Magazine full.")

	mission._ammo_in_mag = 0
	mission._reload_remaining = 0.0
	mission._fire_cooldown = 0.0
	mission._shoot()
	assert_eq(AudioManager.play_counts.get("empty_click", 0), 2, "firing empty should click")
	assert_true(str(mission._hit_feedback).contains("Empty"), "firing empty should keep the empty feedback text")

	var ground_a: float = mission._terrain_height(0.0, 0.0)
	mission._spawn_impact_fx(Vector3(0.0, ground_a + 0.05, 0.0), false, Vector3.UP, "")
	assert_eq(AudioManager.play_counts.get("impact_dirt", 0), 1, "ground impact should play the dirt sound")
	var ground_b: float = mission._terrain_height(3.0, 4.0)
	mission._spawn_impact_fx(Vector3(3.0, ground_b + 3.0, 4.0), false, Vector3.UP, "")
	assert_true(int(AudioManager.play_counts.get("impact_metal", 0)) + int(AudioManager.play_counts.get("impact_wood", 0)) >= 1, "elevated hit should pick metal or wood")
	mission._spawn_impact_fx(Vector3(0.0, ground_a + 0.05, 0.0), true, Vector3.UP, "torso")
	assert_eq(AudioManager.play_counts.get("impact_thud", 0), 1, "enemy hit should play the thud sound")
	mission.free()


func test_enemy_fire_miss_whiz_and_hit_thud_hooks():
	var mission: Variant = MissionScript.new()
	var player := CharacterBody3D.new()
	mission.add_child(player)
	mission._player = player
	mission._player_state_by_peer[1] = "alive"
	mission._rng.seed = 7
	var enemy := {
		"id": "german_machine_gunner",
		"name": "German MG Operator",
		"index": 2,
		"attack_range": 15.0,
		"damage": 18,
		"alive": true,
	}
	mission._enemy_fire_shot(enemy, Vector3(0.0, 0.0, -6.0), 6.0, Vector3(0.0, 0.0, 1.0))
	assert_eq(AudioManager.play_counts.get("enemy_mg_shot", 0), 1, "MG enemy should play the enemy MG fire variant")
	assert_false(AudioManager.play_counts.has("enemy_rifle_shot"))
	assert_eq(int(AudioManager.play_counts.get("bullet_whiz_1", 0)) + int(AudioManager.play_counts.get("bullet_whiz_2", 0)) + int(AudioManager.play_counts.get("impact_thud", 0)), 1, "enemy shot resolves as either whiz or hit thud")
	assert_eq(float(enemy.get("recoil", 0.0)), 1.0)
	assert_greater(float(mission._combat_audio_timer), 0.0, "enemy fire should raise combat audio intensity")

	var rifle_mission: Variant = MissionScript.new()
	var player2 := CharacterBody3D.new()
	rifle_mission.add_child(player2)
	rifle_mission._player = player2
	rifle_mission._player_state_by_peer[1] = "alive"
	rifle_mission._rng.seed = 1
	rifle_mission._enemy_fire_shot({
		"id": "german_soldier",
		"name": "German Infantry",
		"index": 0,
		"attack_range": 8.0,
		"damage": 10,
		"alive": true,
	}, Vector3(0.0, 0.0, -6.0), 6.0, Vector3(0.0, 0.0, 1.0))
	assert_eq(AudioManager.play_counts.get("enemy_rifle_shot", 0), 1)
	mission.free()
	rifle_mission.free()


func test_radio_subtitles_setting_and_command_cues():
	var mission: Variant = MissionScript.new()
	mission._build_hud()
	assert_is_not_null(mission._hud)
	mission._player_state_by_peer[1] = "alive"
	AudioManager.reset_play_stats()
	mission._radio_message("Test command message")
	assert_eq(AudioManager.play_counts.get("radio_beep", 0), 1)
	assert_eq(mission._hud.event_entries.size(), 1, "radio subtitle should be pushed into the HUD event feed")
	assert_eq(str(mission._hud.event_entries[0].get("text", "")), "RADIO: Test command message")

	var settings: Dictionary = GameState.runtime_settings()
	settings["subtitles"] = false
	GameState.profile["settings"] = settings
	mission._radio_message("Silent subtitle")
	assert_eq(AudioManager.play_counts.get("radio_beep", 0), 2, "radio beep still plays with subtitles disabled")
	assert_eq(mission._hud.event_entries.size(), 1, "subtitle text is gated by the subtitles setting")

	settings["subtitles"] = true
	GameState.profile["settings"] = settings
	mission._briefing_active = true
	mission._dismiss_briefing()
	assert_eq(AudioManager.play_counts.get("ui_confirm", 0), 1, "dismissing briefing confirms deployment")
	assert_true(mission._hud.event_entries.size() >= 1)
	assert_true(str(mission._hud.event_entries[0].get("text", "")).contains("RADIO: Command:"))

	var local_id := 1
	AudioManager.reset_play_stats()
	mission._apply_player_state(local_id, 100, "alive", 0.0)
	assert_eq(int(AudioManager.play_counts.get("radio_beep", 0)), 0, "unchanged state should not cue")
	mission._apply_player_state(local_id, 0, "downed", 30.0)
	assert_eq(AudioManager.play_counts.get("radio_beep", 0), 1, "downed state should cue radio")
	assert_eq(AudioManager.play_counts.get("impact_thud", 0), 1)
	assert_true(str(mission._hud.event_entries[0].get("text", "")).contains("You are down"))
	mission._apply_player_state(local_id, 40, "alive", 0.0)
	assert_eq(AudioManager.play_counts.get("radio_beep", 0), 2, "revived state should cue radio")
	assert_true(str(mission._hud.event_entries[0].get("text", "")).contains("Revived"))
	mission._apply_player_state(local_id, 0, "dead", 0.0)
	assert_eq(AudioManager.play_counts.get("radio_beep", 0), 3)
	assert_true(str(mission._hud.event_entries[0].get("text", "")).contains("Operative down"))

	# Pause menu ducks non-UI buses through the manager.
	mission._open_pause_menu()
	assert_true(AudioManager.is_paused_ducked(), "pause menu should duck rotated buses")
	mission._close_pause_menu(false)
	assert_false(AudioManager.is_paused_ducked())
	mission.free()


func test_weather_defense_combat_and_leaving_drive_music_and_ambient_state():
	GameState.active_contract = ContractData.new("audio_test", "wwii", false, 1.0, "wwii_strongpoint")
	GameState.objectives = [ObjectiveData.new("obj1", "capture", "Capture"), ObjectiveData.new("obj2", "extract", "Extract")]
	GameState.mission_started = true
	var mission: Variant = MissionScript.new()
	mission._mission_def = ContentService.new().get_mission("wwii_strongpoint")
	mission._apply_runtime_settings()
	mission._combat_audio_timer = 0.0
	mission._update_mission_audio(0.0)
	assert_eq(AudioManager.get_music_state(), "travel")
	var rain_targets: Dictionary = AudioManager.get_ambient_targets()
	assert_in_delta(float(rain_targets.get("rain", 0.0)), 1.0, 0.01, "mud_rain mission should drive the rain layer")
	assert_greater(float(rain_targets.get("wind", 0.0)), 0.5)
	assert_greater(float(rain_targets.get("mud", 0.0)), 0.5)

	mission._combat_audio_timer = 5.0
	mission._update_mission_audio(0.0)
	assert_eq(AudioManager.get_music_state(), "combat")
	assert_greater(float(AudioManager.get_ambient_targets().get("battle", 0.0)), 0.5)

	mission._defense_initialized = true
	mission._defense_phase = "active"
	mission._update_mission_audio(0.0)
	assert_eq(AudioManager.get_music_state(), "defense")
	assert_in_delta(float(AudioManager.get_ambient_targets().get("battle", 0.0)), 1.0, 0.0001)

	mission._defense_phase = "repelled"
	mission._defense_completed = true
	mission._combat_audio_timer = 0.0
	mission._near_extraction = true
	mission._update_mission_audio(0.0)
	assert_eq(AudioManager.get_music_state(), "extract")

	mission._leaving = true
	mission._update_mission_audio(0.0)
	assert_eq(AudioManager.get_music_state(), "debrief")
	var target_state: Dictionary = mission._mission_def
	assert_false(target_state.is_empty())
	mission.free()


func test_ambient_battle_events_are_synced_with_distant_audio():
	var mission: Variant = MissionScript.new()
	mission._ambient_events_fired = 0
	AudioManager.reset_play_stats()
	var shell_event := {"kind": "shell", "scale": 1.0, "angle": 0.0, "dist": 520.0, "y": 1.2, "yaw": 0.0}
	mission._spawn_ambient_battle_event(shell_event)
	assert_eq(AudioManager.play_counts.get("event_artillery_1", 0), 1, "shell event should play a distant artillery cue")
	var tracer_event := {"kind": "tracer", "scale": 1.0, "angle": 0.5, "dist": 520.0, "y": 1.2, "yaw": 0.0}
	mission._spawn_ambient_battle_event(tracer_event)
	assert_eq(AudioManager.play_counts.get("event_remote_gunfire_2", 0), 1, "tracer event should play a distant gunfire cue")
	assert_eq(AudioManager.last_played_position.length(), mission._ambient_fx[mission._ambient_fx.size() - 1].get("node").position.length())
	mission.free()
