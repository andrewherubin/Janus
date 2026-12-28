extends "res://tests/framework/test_case.gd"

## Onboarding, contextual help, narrative voice and failure/results clarity tests.

const SaveServiceScript = preload("res://game/src/app/save_service.gd")
const MissionScript = preload("res://game/src/ui/mission.gd")
const UI_SAVE_PATH := "user://test_onboarding_save.json"
const UI_JOURNAL_PATH := "user://test_onboarding_journal.json"

var _saved_roster: Array[MercenaryData] = []
var _saved_selected := ""
var _saved_profile: Dictionary = {}
var _saved_save_service = null
var _saved_last_result := ""
var _saved_last_result_cause := ""
var _saved_active_contract: ContractData = null
var _saved_player_xp := 0
var _saved_player_level := 1
var _saved_reward_summary: Dictionary = {}
var _saved_reward_claimed := false
var _saved_objectives: Array[ObjectiveData] = []
var _saved_mission_started := false
var _saved_last_save_ok := true
var _saved_last_save_message := ""
var _exported_paths: Array[String] = []


func before_each() -> void:
	_saved_roster = GameState.roster.duplicate()
	_saved_selected = GameState.selected_merc_uuid
	_saved_profile = GameState.profile.duplicate(true)
	_saved_save_service = GameState.save_service
	_saved_last_result = GameState.last_result
	_saved_last_result_cause = GameState.last_result_cause
	_saved_active_contract = GameState.active_contract
	_saved_player_xp = GameState.player_xp
	_saved_player_level = GameState.player_level
	_saved_reward_summary = GameState.last_reward_summary.duplicate(true)
	_saved_reward_claimed = GameState.mission_reward_claimed
	_saved_objectives = GameState.objectives.duplicate()
	_saved_mission_started = GameState.mission_started
	_saved_last_save_ok = GameState.last_save_ok
	_saved_last_save_message = GameState.last_save_message
	_exported_paths.clear()
	_cleanup_files()
	GameState.save_service = SaveServiceScript.new(UI_SAVE_PATH, UI_JOURNAL_PATH)
	GameState.profile = GameState.save_service.default_profile()
	GameState.player_xp = 0
	GameState.player_level = 1
	GameState.last_result = ""
	GameState.last_result_cause = ""
	GameState.last_reward_summary = {}
	GameState.mission_reward_claimed = false
	GameState.active_contract = null
	GameState.objectives.clear()
	GameState.mission_started = false
	GameState.last_save_ok = true
	GameState.last_save_message = ""
	GameState.roster.clear()
	var merc := RosterRules.recruit_merc(811, 2, "vanguard")
	GameState.roster.append(merc)
	GameState.selected_merc_uuid = merc.merc_uuid


func after_each() -> void:
	for path in _exported_paths:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	GameState.roster.clear()
	for merc in _saved_roster:
		GameState.roster.append(merc)
	GameState.selected_merc_uuid = _saved_selected
	GameState.profile = _saved_profile
	GameState.save_service = _saved_save_service
	GameState.last_result = _saved_last_result
	GameState.last_result_cause = _saved_last_result_cause
	GameState.active_contract = _saved_active_contract
	GameState.player_xp = _saved_player_xp
	GameState.player_level = _saved_player_level
	GameState.last_reward_summary = _saved_reward_summary
	GameState.mission_reward_claimed = _saved_reward_claimed
	GameState.objectives.clear()
	for obj in _saved_objectives:
		GameState.objectives.append(obj)
	GameState.mission_started = _saved_mission_started
	GameState.last_save_ok = _saved_last_save_ok
	GameState.last_save_message = _saved_last_save_message
	_cleanup_files()


func _cleanup_files() -> void:
	for path in [UI_SAVE_PATH, UI_JOURNAL_PATH]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		if FileAccess.file_exists(path + ".tmp"):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + ".tmp"))
	var dir := DirAccess.open("user://")
	if dir == null:
		return
	var names: Array[String] = []
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if not dir.current_is_dir() and name.begins_with("test_onboarding_save.json.bak."):
			names.append("user://" + name)
		name = dir.get_next()
	dir.list_dir_end()
	for backup_path in names:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(backup_path))


func test_story_copy_catalog_covers_onboarding_and_company_identity() -> void:
	assert_greater_equal(StoryCopy.ONBOARDING_STEPS.size(), 8)
	var ids := StoryCopy.onboarding_step_ids()
	for required_id in ["company", "move_look", "shoot_ads", "reload", "interact", "revive", "permadeath", "extract", "help"]:
		assert_has(ids, required_id, "onboarding must include %s" % required_id)
	var all_text := ""
	for step in StoryCopy.ONBOARDING_STEPS:
		var step_dict: Dictionary = step
		assert_false(str(step_dict.get("title", "")).is_empty())
		assert_false(str(step_dict.get("body", "")).is_empty())
		assert_false((step_dict.get("keys", []) as Array).is_empty())
		all_text += " " + str(step_dict.get("title", "")) + " " + str(step_dict.get("body", ""))
	var lower := all_text.to_lower()
	for needle in [
		"wasd", "mouse", "rmb", "reticle", "press r", "hold e", "space", "crouch",
		"sprint", "revive", "permadeath", "extract", "counterattack", "defend",
		"ancre", "specialist", "contracted",
	]:
		assert_true(lower.contains(needle), "onboarding copy should teach '%s'" % needle)
	assert_has(StoryCopy.ONBOARDING_STEPS[0]["keys"], "JANUS COMPANY")
	assert_true(StoryCopy.BOOT_EYEBROW.contains("JANUS COMPANY"))
	assert_true(StoryCopy.BOOT_DESCRIPTION.contains("eras"))
	assert_true(StoryCopy.BOOT_DESCRIPTION.contains("Ancre"))
	assert_true(StoryCopy.HUB_EYEBROW.contains("Janus Company"))
	assert_true(StoryCopy.HUB_SUBTITLE.contains("Ancre"))
	assert_true(StoryCopy.HUB_SUBTITLE.contains("specialists"))
	assert_true(StoryCopy.ARMORY_EYEBROW.contains("Janus Company"))
	assert_true(StoryCopy.LOBBY_EYEBROW.contains("Janus Company"))
	assert_true(StoryCopy.RESULTS_KICKER.contains("JANUS COMPANY"))
	assert_true(StoryCopy.briefing_company_note().contains("Janus Company"))
	assert_true(StoryCopy.briefing_company_note().contains("specialists"))
	assert_true(StoryCopy.briefing_tip().contains("garrison"))
	assert_true(StoryCopy.briefing_tip().contains("extract"))
	assert_eq(StoryCopy.outcome_title("completed"), "MISSION COMPLETE")
	assert_eq(StoryCopy.outcome_title("partial"), "PARTIAL EXTRACTION")
	assert_eq(StoryCopy.outcome_title("aborted"), "MISSION ABORTED")
	assert_eq(StoryCopy.outcome_title("failed"), "MISSION FAILED")
	assert_eq(StoryCopy.outcome_title("all_dead"), "KIA - MISSION FAILED")
	assert_eq(IdentityRules.origin_era_label("ww1"), "World War I")
	assert_eq(IdentityRules.ORIGIN_ERAS.size(), 1)
	assert_eq(IdentityRules.ORIGIN_ERAS[0], "ww1")


func test_story_copy_avoids_forbidden_design_or_sci_fi_terms() -> void:
	var joined := " ".join([
		StoryCopy.BOOT_EYEBROW, StoryCopy.BOOT_SUBTITLE, StoryCopy.BOOT_DESCRIPTION,
		StoryCopy.HUB_SUBTITLE, StoryCopy.HUB_FIELD_NOTES, StoryCopy.briefing_company_note(),
		StoryCopy.briefing_tip(), StoryCopy.PROFILE_SUBTITLE,
		" ".join(StoryCopy.BOOT_TAGS), StoryCopy.controls_compact_line(),
	])
	for step in StoryCopy.ONBOARDING_STEPS:
		var step_dict: Dictionary = step
		joined += " " + str(step_dict.get("title", "")) + " " + str(step_dict.get("body", ""))
	for result in ["completed", "partial", "aborted", "failed", "all_dead"]:
		var explanation := StoryCopy.outcome_explanation(result)
		joined += " " + str(explanation.get("cause", "")) + " " + str(explanation.get("consequence", ""))
	var lower := joined.to_lower()
	for forbidden in [
		"cyborg", "cyberpunk", "sci-fi", "science fiction", "space marine", "lorem",
		"placeholder", "todo", "not implemented", "ww2", "wwii", "normandy", "cotentin", "1944",
	]:
		assert_false(lower.contains(forbidden), "copy should not contain '%s'" % forbidden)
	var controls := StoryCopy.controls_compact_line()
	for needle in ["WASD move", "Space jump", "Shift sprint", "Ctrl/C crouch", "Mouse look", "LMB shoot", "RMB aim", "R reload", "Hold E interact", "Esc pause/menu"]:
		assert_true(controls.contains(needle), "controls line missing %s" % needle)
	assert_eq(StoryCopy.CONTROLS_REFERENCE.size(), 11)


func test_outcome_explanations_explain_cause_and_consequence() -> void:
	var completed := StoryCopy.outcome_explanation("completed", {"cause_code": "extracted_all"})
	assert_true(str(completed.get("consequence", "")).contains("bank XP"))
	var partial := StoryCopy.outcome_explanation("partial")
	assert_true(str(partial.get("cause", "")).contains("not every mercenary"))
	assert_true(str(partial.get("consequence", "")).contains("permanently lost"))
	for result in ["aborted", "failed", "all_dead"]:
		var explanation := StoryCopy.outcome_explanation(result)
		assert_true(str(explanation.get("cause", "")).contains("extraction") or str(explanation.get("cause", "")).contains("lost"), "cause for %s" % result)
		assert_true(str(explanation.get("consequence", "")).contains("No XP or rewards"), "consequence for %s" % result)
	var aborted_pause := StoryCopy.outcome_explanation("aborted", {"cause_code": "aborted_pause"})
	assert_true(str(aborted_pause.get("cause", "")).contains("pause menu"))
	var failed_kill := StoryCopy.outcome_explanation("failed", {"cause_code": "active_merc_killed"})
	assert_true(str(failed_kill.get("cause", "")).contains("active mercenary was killed"))
	var all_dead := StoryCopy.outcome_explanation("all_dead")
	assert_true(str(all_dead.get("consequence", "")).contains("roster is empty"))
	assert_true(str(all_dead.get("consequence", "")).contains("recruit"))

	var objectives := [
		{"kind": "capture", "description": "Seize the position", "completed": true},
		{"kind": "extract", "description": "Reach extraction", "completed": false},
	]
	var progress := StoryCopy.objective_progress_text(objectives)
	assert_true(progress.contains("1/2 complete"))
	assert_true(progress.contains("Reach extraction"))
	assert_true(StoryCopy.objective_progress_text(objectives.slice(0, 1)).contains("all secured"))
	assert_true(StoryCopy.objective_progress_text([]).contains("none recorded"))
	assert_true(StoryCopy.mercenary_loss_line(["Ada Falk"], 1).contains("Ada Falk"))
	assert_true(StoryCopy.mercenary_loss_line([], 2).contains("2"))
	assert_true(StoryCopy.mercenary_loss_line([], 0, "all_dead").contains("entire roster"))
	assert_eq(StoryCopy.mercenary_loss_line([], 0), "Mercenaries lost this deployment: none.")
	assert_true(StoryCopy.results_next_step("completed", false).contains("take another order"))
	assert_true(StoryCopy.results_next_step("failed", true).contains("recruit"))


func test_onboarding_rules_state_transitions() -> void:
	var empty: Dictionary = OnboardingRules.normalized_state(null)
	assert_false(bool(empty["seen"]))
	assert_false(bool(empty["dont_show_again"]))
	assert_true(OnboardingRules.should_auto_show(null))
	assert_true(OnboardingRules.should_auto_show({"seen": "bad", "dont_show_again": 0}))

	var skipped := OnboardingRules.record_close({}, false, true, 2, 9)
	assert_true(bool(skipped["seen"]))
	assert_false(bool(skipped["completed"]))
	assert_false(bool(skipped["dont_show_again"]))
	assert_eq(int(skipped["last_step"]), 2)
	assert_false(OnboardingRules.should_auto_show(skipped))

	var completed := OnboardingRules.record_close({}, true, false, 8, 9)
	assert_true(bool(completed["completed"]))
	assert_true(bool(completed["dont_show_again"]))
	assert_true(bool(completed["seen"]))
	assert_false(OnboardingRules.should_auto_show(completed))

	var replayed := OnboardingRules.record_replay(completed)
	assert_eq(int(replayed["replays"]), 1)
	assert_true(bool(replayed["dont_show_again"]))
	var reset := OnboardingRules.reset_onboarding(replayed)
	assert_false(bool(reset["seen"]))
	assert_false(bool(reset["dont_show_again"]))
	assert_false(bool(reset["completed"]))
	assert_eq(int(reset["replays"]), 1)
	assert_true(OnboardingRules.should_auto_show(reset))


func test_onboarding_state_persists_in_profile_and_resets_on_new_profile() -> void:
	assert_true(GameState.should_show_onboarding())
	var state := GameState.complete_onboarding(true, false, StoryCopy.ONBOARDING_STEPS.size() - 1)
	assert_true(bool(state["seen"]))
	assert_true(bool(state["dont_show_again"]))
	assert_true(bool(state["completed"]))
	assert_false(GameState.should_show_onboarding())

	var reloaded = load("res://game/src/app/game_state.gd").new()
	reloaded.save_service = SaveServiceScript.new(UI_SAVE_PATH, UI_JOURNAL_PATH)
	reloaded.load_profile_state()
	assert_false(reloaded.should_show_onboarding(), "onboarding flag should persist across reloads")
	assert_true(bool(reloaded.onboarding_state()["completed"]))
	reloaded.free()

	var replay_state := GameState.record_onboarding_replay()
	assert_eq(int(replay_state["replays"]), 1)
	var reset_state := GameState.reset_onboarding()
	assert_false(bool(reset_state["seen"]))
	assert_false(bool(reset_state["dont_show_again"]))
	assert_true(GameState.should_show_onboarding())
	GameState.complete_onboarding(false, true, 0)
	assert_false(GameState.should_show_onboarding(), "skipping should not auto-show every launch")
	assert_true(GameState.new_profile(true))
	assert_true(GameState.should_show_onboarding(), "a fresh profile re-arms the first-run briefing")


func test_onboarding_overlay_navigation_skip_and_dont_show() -> void:
	var overlay := OnboardingOverlay.new()
	var events: Array = []
	overlay.closed.connect(func(dont: bool, skipped: bool) -> void: events.append([dont, skipped]))
	overlay.open(false)
	assert_true(overlay.visible)
	var dont_hint := overlay.find_child("OnboardingDontShowHint", true, false) as Label
	assert_is_not_null(dont_hint)
	assert_eq(dont_hint.size_flags_horizontal, Control.SIZE_EXPAND_FILL, "dont-show hint must take remaining row width instead of collapsing to one character per line")
	assert_greater_equal(dont_hint.custom_minimum_size.x, 100.0)
	var panel := overlay.find_child("OnboardingPanel", true, false) as Control
	assert_is_not_null(panel)
	var min_size := panel.get_combined_minimum_size()
	assert_greater(min_size.x, 0.0, "onboarding panel min width should be measurable")
	assert_less_equal(min_size.y, 680.0, "onboarding panel must fit within 720p with actions visible, got %.1f" % min_size.y)
	assert_eq(overlay.step_count(), StoryCopy.ONBOARDING_STEPS.size())
	assert_eq(overlay.current_step_id(), "company")
	assert_eq((overlay.find_child("OnboardingTitle", true, false) as Label).text, str(StoryCopy.ONBOARDING_STEPS[0]["title"]))
	assert_true((overlay.find_child("OnboardingBody", true, false) as Label).text.contains("Ancre"))
	var keys_box := overlay.find_child("OnboardingKeys", true, false) as HBoxContainer
	assert_greater(keys_box.get_child_count(), 0)
	assert_false((overlay.find_child("OnboardingBackButton", true, false) as Button).visible)
	var skip_btn := overlay.find_child("OnboardingSkipButton", true, false) as Button
	assert_true(skip_btn.visible)
	assert_is_not_null(overlay.find_child("OnboardingDontShowCheck", true, false) as CheckBox)

	overlay.next_step()
	assert_eq(overlay.current_step_id(), "move_look")
	assert_true((overlay.find_child("OnboardingBackButton", true, false) as Button).visible)
	overlay.previous_step()
	assert_eq(overlay.current_step_id(), "company")
	for _i in range(overlay.step_count() - 1):
		overlay.next_step()
	assert_eq(overlay.current_step_id(), "help")
	assert_eq((overlay.find_child("OnboardingNextButton", true, false) as Button).text, "Deploy")
	(overlay.find_child("OnboardingDontShowCheck", true, false) as CheckBox).button_pressed = true
	overlay.next_step()
	assert_false(overlay.visible)
	assert_eq(events.size(), 1)
	assert_eq(events[0][0], true)
	assert_eq(events[0][1], false)

	events.clear()
	overlay.open(false)
	overlay.skip()
	assert_false(overlay.visible)
	assert_eq(events[0][0], false)
	assert_eq(events[0][1], true)

	events.clear()
	overlay.open(true)
	assert_false((overlay.find_child("OnboardingSkipButton", true, false) as Button).visible)
	assert_false((overlay.find_child("OnboardingDontShowRow", true, false) as Control).visible)
	overlay.dismiss()
	assert_false(overlay.visible)
	assert_eq(events[0][0], false)
	assert_eq(events[0][1], false)
	overlay.free()


func test_boot_field_manual_overlay_and_profile_entry_headless_safe() -> void:
	var boot: Control = (load("res://game/src/ui/boot.tscn") as PackedScene).instantiate() as Control
	boot.call("_build_ui")
	assert_is_not_null(boot.find_child("FieldManualButton", true, false))
	assert_is_not_null(boot.find_child("ProfileButton", true, false))
	var overlay := boot.find_child("OnboardingOverlay", true, false)
	assert_is_not_null(overlay)
	boot.call("_maybe_show_first_run_onboarding")
	assert_false((overlay as Control).visible, "first-run auto-show must stay headless-safe")
	boot.call("_open_onboarding", true)
	assert_true((overlay as Control).visible)
	overlay.call("skip")
	assert_false((overlay as Control).visible)
	assert_eq(int(GameState.onboarding_state()["replays"]), 1)
	boot.call("_open_onboarding", true)
	overlay.call("dismiss")
	assert_eq(int(GameState.onboarding_state()["replays"]), 2)
	boot.free()


func test_hub_exposes_field_manual_and_profile_entries() -> void:
	var hub: Control = (load("res://game/src/ui/hub.tscn") as PackedScene).instantiate() as Control
	hub.call("_ready")
	var help_btn := hub.find_child("HelpButton", true, false) as Button
	var profile_btn := hub.find_child("ProfileButton", true, false) as Button
	assert_is_not_null(help_btn)
	assert_is_not_null(profile_btn)
	help_btn.pressed.emit()
	var overlay := hub.find_child("HubHelpOverlay", true, false)
	assert_is_not_null(overlay)
	assert_true((overlay as Control).visible)
	(overlay as Variant).call("dismiss")
	assert_false((overlay as Control).visible)
	hub.free()


func test_contextual_hints_priorities_cooldowns_and_once_semantics() -> void:
	assert_eq(ContextualHelp.hint_for_state({"briefing_active": true}, {}), {})
	assert_eq(ContextualHelp.hint_for_state({"pause_active": true}, {}), {})
	assert_eq(ContextualHelp.hint_for_state({"local_state": "dead"}, {}), {})

	var base := {
		"local_state": "alive", "hp": 100, "max_hp": 100, "ammo": 8, "magazine": 8,
		"reload_remaining": 0.0, "revive_target": -1, "near_assault": false,
		"defense_phase": "none", "can_extract": false, "near_extraction": false,
	}
	var first := ContextualHelp.hint_for_state(base, {}, 0.0)
	assert_eq(str(first.get("id", "")), "first_steps")
	assert_eq(str(first.get("severity", "")), "info")
	assert_true(bool(first.get("once", false)))
	assert_true(str(first.get("text", "")).contains("WASD"))
	var seen: Dictionary = {}
	ContextualHelp.record_hint(seen, first, 0.0)
	assert_eq(int((seen["first_steps"] as Dictionary).get("count", 0)), 1)
	assert_eq(ContextualHelp.hint_for_state(base, seen, 1.0), {}, "one-shot first steps hint must not repeat")

	var downed_context := base.duplicate(true)
	downed_context["local_state"] = "downed"
	downed_context["bleedout"] = 12.4
	var downed_hint := ContextualHelp.hint_for_state(downed_context, seen, 5.0)
	assert_eq(str(downed_hint.get("id", "")), "downed")
	assert_eq(str(downed_hint.get("severity", "")), "danger")
	assert_true(str(downed_hint.get("text", "")).contains("bleed-out in 13s"))
	assert_true(str(downed_hint.get("text", "")).contains("revive"))

	var revive_context := base.duplicate(true)
	revive_context["revive_target"] = 2
	revive_context["revive_name"] = "Ada"
	var revive_hint := ContextualHelp.hint_for_state(revive_context, seen, 5.0)
	assert_eq(str(revive_hint.get("id", "")), "revive_target")
	assert_true(str(revive_hint.get("text", "")).contains("Ada"))
	ContextualHelp.record_hint(seen, revive_hint, 5.0)
	assert_eq(ContextualHelp.hint_for_state(revive_context, seen, 8.0), {}, "revive hint should respect cooldown")
	assert_eq(str(ContextualHelp.hint_for_state(revive_context, seen, 11.0).get("id", "")), "revive_target")

	var low_health := base.duplicate(true)
	low_health["hp"] = 25
	low_health["ammo"] = 0
	var health_hint := ContextualHelp.hint_for_state(low_health, seen, 20.0)
	assert_eq(str(health_hint.get("id", "")), "low_health", "low health outranks ammo hint")
	assert_eq(str(health_hint.get("severity", "")), "danger")
	assert_true(str(health_hint.get("text", "")).contains("do not heal"))
	ContextualHelp.record_hint(seen, health_hint, 20.0)
	var low_health_still := ContextualHelp.hint_for_state(low_health, seen, 21.0)
	assert_eq(str(low_health_still.get("id", "")), "empty_ammo")

	var ammo := base.duplicate(true)
	ammo["ammo"] = 2
	var low_ammo := ContextualHelp.hint_for_state(ammo, {}, 0.0)
	assert_eq(str(low_ammo.get("id", "")), "low_ammo")
	assert_true(str(low_ammo.get("text", "")).contains("press R"))
	var reloading := ammo.duplicate(true)
	reloading["reload_remaining"] = 0.5
	assert_eq(str(ContextualHelp.hint_for_state(reloading, {}, 0.0).get("id", "")), "first_steps")

	var defense := base.duplicate(true)
	defense["defense_phase"] = "available"
	defense["near_assault"] = true
	defense["defense_bonus_percent"] = 25
	var defense_hint := ContextualHelp.hint_for_state(defense, seen, 30.0)
	assert_eq(str(defense_hint.get("id", "")), "defense_offer")
	assert_true(str(defense_hint.get("text", "")).contains("+25%"))

	var extract := base.duplicate(true)
	extract["can_extract"] = true
	var extract_hint := ContextualHelp.hint_for_state(extract, seen, 30.0)
	assert_eq(str(extract_hint.get("id", "")), "extraction_ready")
	assert_true(str(extract_hint.get("text", "")).contains("hold E"))
	extract["near_extraction"] = true
	seen["extraction_ready"] = {"last_time": 0.0, "count": 1}
	assert_eq(ContextualHelp.hint_for_state(extract, seen, 31.0), {})


func test_mission_contextual_hint_tick_and_pause_help_overlay() -> void:
	var mission = MissionScript.new()
	mission._ammo_in_mag = 8
	mission._magazine_size = 8
	mission._reload_remaining = 0.0
	mission._briefing_active = false
	mission._pause_active = false
	mission._leaving = false
	mission._hint_check_timer = 0.0
	mission._tick_contextual_hints(0.0)
	assert_true(str(mission._hit_feedback).contains("WASD move"))
	assert_true(mission._seen_hints.has("first_steps"))
	mission._hit_feedback = ""
	mission._hint_check_timer = 0.0
	mission._tick_contextual_hints(0.0)
	assert_eq(str(mission._hit_feedback), "", "first steps hint fires once per deployment")
	mission._ammo_in_mag = 0
	mission._hint_check_timer = 0.0
	mission._tick_contextual_hints(0.0)
	assert_true(str(mission._hit_feedback).contains("Magazine empty"))
	mission._hit_feedback = ""
	mission._briefing_active = true
	mission._hint_check_timer = 0.0
	mission._tick_contextual_hints(0.0)
	assert_eq(str(mission._hit_feedback), "", "briefing suppresses contextual hints")
	mission._briefing_active = false
	mission._pause_active = true
	mission._hint_check_timer = 0.0
	mission._tick_contextual_hints(0.0)
	assert_eq(str(mission._hit_feedback), "", "pause suppresses contextual hints")
	mission._pause_active = false

	mission._open_pause_menu()
	assert_is_not_null(mission.find_child("PauseControlsHint", true, false))
	assert_is_not_null(mission.find_child("PauseHelpButton", true, false))
	var abort_note := mission.find_child("PauseAbortNote", true, false) as Label
	assert_is_not_null(abort_note)
	assert_true(abort_note.text.contains("no XP or rewards"))
	assert_true(abort_note.text.contains("fallen mercenaries stay lost"))
	mission._open_pause_help()
	assert_is_not_null(mission._pause_help)
	assert_true(mission._pause_help.visible)
	var cancel := InputEventAction.new()
	cancel.action = "ui_cancel"
	cancel.pressed = true
	mission._input(cancel)
	assert_true(mission._pause_active, "Esc closes the pause help overlay before unpausing")
	assert_false(mission._pause_help.visible)
	mission._input(cancel)
	assert_false(mission._pause_active, "second Esc closes pause")
	mission.free()


func test_failure_cause_and_abort_consequence_are_truthful() -> void:
	var mission = MissionScript.new()
	GameState.roster[0].state = "active"
	assert_eq(mission._failure_cause(), "active_merc_killed")
	GameState.roster[0].state = "dead"
	assert_eq(mission._failure_cause(), "all_dead")
	mission._queued_shot = true
	mission._trigger_held = true
	mission._aiming = true
	mission._sprint_fire_delay = 0.4
	mission._mark_leaving()
	assert_false(mission._queued_shot)
	assert_false(mission._trigger_held)
	assert_false(mission._aiming)
	assert_in_delta(mission._sprint_fire_delay, 0.0, 0.0001)
	assert_false(mission._gameplay_mouse_active(), "leaving releases mouse capture")
	mission.free()

	GameState.start_mission(ContractData.new("contract_c", "wwii", false, 1.0))
	GameState.abort_mission("aborted_pause")
	assert_eq(GameState.last_result, "aborted")
	assert_eq(GameState.last_result_cause, "aborted_pause")
	var journal: Array = GameState.save_service.load_journal_entries()
	var last_entry: Dictionary = journal[journal.size() - 1]
	assert_eq(str((last_entry.get("data", {}) as Dictionary).get("cause", "")), "aborted_pause")
	var explanation := StoryCopy.outcome_explanation(GameState.last_result, {"cause_code": GameState.last_result_cause})
	assert_true(str(explanation.get("cause", "")).contains("pause menu"))
	assert_true(str(explanation.get("consequence", "")).contains("No XP or rewards"))


func test_results_debrief_reports_cause_objectives_and_losses() -> void:
	GameState.roster.clear()
	var fallen := MercenaryData.new("fallen-1", "support", "common", 2)
	fallen.name = "Ada Falk"
	fallen.callsign = "Ghost"
	fallen.state = "dead"
	var survivor := MercenaryData.new("survivor-1", "vanguard", "common", 1)
	survivor.name = "Willem Pike"
	survivor.callsign = "Rook"
	survivor.state = "active"
	GameState.roster.append(fallen)
	GameState.roster.append(survivor)
	GameState.selected_merc_uuid = survivor.merc_uuid
	GameState.active_contract = ContractData.new("contract_debrief", "wwii", true, 1.2)
	GameState.objectives.clear()
	var capture := ObjectiveData.new("obj_capture", "capture", "Seize the position")
	capture.mark_completed(survivor.merc_uuid)
	var extract := ObjectiveData.new("obj_extract", "extract", "Reach extraction")
	GameState.objectives.append(capture)
	GameState.objectives.append(extract)
	GameState.last_result = "failed"
	GameState.last_result_cause = "active_merc_killed"
	GameState.last_reward_summary = {
		"outcome": "failed",
		"rewarded": false,
		"mercenaries": [
			{"uuid": "fallen-1", "state": "dead", "xp_gained": 0},
			{"uuid": "survivor-1", "state": "active", "xp_gained": 0},
		],
		"lost_mercenaries": ["Ada Falk \"Ghost\""],
	}
	var results: Control = (load("res://game/src/ui/results.tscn") as PackedScene).instantiate() as Control
	results.call("_ready")
	var summary := results.find_child("ResultSummary", true, false) as Label
	assert_true(summary.text.contains("CAUSE"))
	assert_true(summary.text.contains("active mercenary was killed"))
	assert_true(summary.text.contains("No XP or rewards"))
	assert_true(summary.text.contains("OBJECTIVES"))
	assert_true(summary.text.contains("1/2 complete"))
	assert_true(summary.text.contains("Reach extraction"))
	assert_true(summary.text.contains("ROSTER  2/3"))
	assert_true(summary.text.contains("Ada Falk"))
	assert_true((results.find_child("NextStepLabel", true, false) as Label).text.contains("NEXT"))
	results.free()

	GameState.last_result = "aborted"
	GameState.last_result_cause = "aborted_pause"
	GameState.last_reward_summary = {}
	var aborted: Control = (load("res://game/src/ui/results.tscn") as PackedScene).instantiate() as Control
	aborted.call("_ready")
	var aborted_summary := aborted.find_child("ResultSummary", true, false) as Label
	assert_true(aborted_summary.text.contains("CAUSE"))
	assert_true(aborted_summary.text.contains("aborted from the pause menu"))
	assert_true(aborted_summary.text.contains("Surviving mercenaries return to the roster"))
	aborted.free()
