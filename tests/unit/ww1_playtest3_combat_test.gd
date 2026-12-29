extends "res://tests/framework/test_case.gd"

## Headless deterministic contract/fairness tests for the playtest-3 trench
## combat pass: hold-to-crouch + peek stance copy/rules, enemy discovery/aim/
## first-shot/suppression fairness math, and the opposing trench garrison +
## shared incoming-shot boundary contracts.

const Rules = preload("res://game/src/rules/ww1_trench_mission_rules.gd")
const Guidance = preload("res://game/src/rules/ww1_guidance_rules.gd")
const StoryCopy = preload("res://game/src/rules/story_copy.gd")
const STANDARDS_PATH := "res://docs/design/ww1_standards.json"
const PLAYER_SCRIPT := "res://game/src/ui/trench_player.gd"
const MISSION_SCRIPT := "res://game/src/ui/trench_mission.gd"
const AMBIENT_SCRIPT := "res://game/src/ui/ambient_battle.gd"

const RIFLE := {
	"ai_role": "infantry", "perception_gain": 1.0, "preferred_range": 14.0,
	"vision_range": 42.0, "damage": 16, "health": 64, "movement_speed": 3.0,
}
const SNIPER := {
	"ai_role": "gunner", "perception_gain": 1.2, "preferred_range": 32.0,
	"vision_range": 56.0, "damage": 21, "health": 60, "movement_speed": 2.6,
}


func _json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert_true(parsed is Dictionary, "expected JSON object at %s" % path)
	return parsed as Dictionary if parsed is Dictionary else {}


func test_hold_crouch_peek_controls_and_copy() -> void:
	var controls: String = Guidance.briefing_controls_text()
	for token in ["C/Ctrl crouch (hold)", "Q peek (hold)", "LMB", "RMB", "R reload", "E interact", "Esc"]:
		assert_true(controls.contains(token), "briefing controls missing %s" % token)
	assert_true(controls.to_lower().contains("release"), "briefing explains releasing peek/crouch")
	var has_crouch_ref := false
	var has_peek_ref := false
	for row_v in StoryCopy.CONTROLS_REFERENCE:
		var row: Dictionary = row_v as Dictionary
		var keys: String = str(row.get("keys", ""))
		var action: String = str(row.get("action", "")).to_lower()
		if keys.contains("CTRL") and action.contains("crouch") and action.contains("hold"):
			has_crouch_ref = true
		if keys.contains("Q") and action.contains("peek"):
			has_peek_ref = true
	assert_true(has_crouch_ref, "Field Manual controls reference documents hold crouch")
	assert_true(has_peek_ref, "Field Manual controls reference documents hold Q peek")
	var objectives_body := ""
	for step_v in StoryCopy.ONBOARDING_STEPS:
		var step: Dictionary = step_v as Dictionary
		if str(step.get("id", "")) == "objectives":
			objectives_body = str(step.get("body", "")).to_lower()
	assert_true(objectives_body.contains("hold ctrl/c to crouch"))
	assert_true(objectives_body.contains("hold q to peek"))
	var player_src: String = FileAccess.get_file_as_string(PLAYER_SCRIPT)
	for token in [
		"PEEK_EYE_HEIGHT := 3.10", "PEEK_FORWARD_LEAN_M", "PEEK_LATERAL_LEAN_M",
		"PEEK_TRANSITION_S",
		"_crouch_key_down", "_peek_key_down", "crouch_held", "is_peeking",
		"_peek_clearance_available", "_stand_clearance_available",
	]:
		assert_true(player_src.contains(token), "trench_player missing %s" % token)
	assert_true(player_src.contains("key_event.pressed"), "crouch/peek input tracks key release")
	assert_true(player_src.contains("KEY_C") and player_src.contains("KEY_CTRL") and player_src.contains("KEY_Q"))
	var mission_src: String = FileAccess.get_file_as_string(MISSION_SCRIPT)
	assert_true(mission_src.contains("if bool(hd.get(\"peeking\", false))"), "HUD status reports PEEK")
	assert_false(mission_src.contains("\"crouch_toggle\"], false") or mission_src.contains("for key in [\"fire\", \"reload\", \"grenade\", \"melee\", \"crouch_toggle\", \"jump\"]"), "crouch is no longer cleared as a one-frame edge")


func test_fairness_discovery_awareness_and_accuracy_ramp() -> void:
	var d_close: float = Rules.enemy_discovery_delay(RIFLE, 12.0, false, false, false)
	var d_far: float = Rules.enemy_discovery_delay(RIFLE, 70.0, false, false, false)
	assert_true(d_close >= Rules.ENEMY_DISCOVERY_MIN_S - 1e-6 and d_close <= Rules.ENEMY_DISCOVERY_MAX_S + 1e-6)
	assert_true(d_far >= Rules.ENEMY_DISCOVERY_MIN_S - 1e-6 and d_far <= Rules.ENEMY_DISCOVERY_MAX_S + 1e-6)
	assert_greater(d_far, d_close, "farther targets take longer to discover")
	var d_noisy: float = Rules.enemy_discovery_delay(RIFLE, 70.0, false, false, true)
	assert_less(d_noisy, d_far, "gunfire noise speeds discovery")
	var d_crouch: float = Rules.enemy_discovery_delay(RIFLE, 24.0, true, false, false)
	var d_stand: float = Rules.enemy_discovery_delay(RIFLE, 24.0, false, false, false)
	assert_greater(d_crouch, d_stand, "crouched target is slower to spot")
	var delay20: float = Rules.enemy_discovery_delay(RIFLE, 20.0, false, true, false)
	assert_eq(Rules.enemy_hit_chance(RIFLE, 20.0, false, false, false, 1.5, true, 0.2), 0.0, "no shot before discovery")
	assert_false(Rules.enemy_discovered(0.2, delay20))
	assert_true(Rules.enemy_discovered(delay20, delay20))
	# First shot is heavily penalised; lingering/aim ramp increases accuracy.
	var full_early: float = Rules.enemy_hit_chance(RIFLE, 20.0, false, false, false, 0.2, true)
	var full_late: float = Rules.enemy_hit_chance(RIFLE, 20.0, false, false, false, 1.5, true)
	assert_greater(full_late, full_early, "aim settle ramps accuracy")
	var first: float = Rules.enemy_hit_chance(RIFLE, 20.0, false, false, false, 1.5, true, delay20 + 2.5, true)
	var follow: float = Rules.enemy_hit_chance(RIFLE, 20.0, false, false, false, 1.5, true, delay20 + 2.5, false)
	assert_less(first, follow, "first shot is less accurate than follow-up")
	assert_less(first, follow * Rules.ENEMY_FIRST_SHOT_MISS_MULT + 0.001)
	assert_less(first, 0.25, "first volley should mostly miss at typical range")
	var suppressed: float = Rules.enemy_hit_chance(RIFLE, 20.0, false, false, false, 1.5, true, delay20 + 2.5, false, 1.0)
	assert_less(suppressed, follow, "suppression reduces hit chance")
	var fresh: float = Rules.enemy_hit_chance(RIFLE, 20.0, false, false, false, 1.5, true, delay20, false)
	var linger: float = Rules.enemy_hit_chance(RIFLE, 20.0, false, false, false, 1.5, true, delay20 + 2.5, false)
	assert_greater(linger, fresh, "lingering exposed increases danger smoothly")
	var moving: float = Rules.enemy_hit_chance(RIFLE, 20.0, false, true, false, 1.5, true, delay20 + 2.5, false)
	var sprinting: float = Rules.enemy_hit_chance(RIFLE, 20.0, false, true, true, 1.5, true, delay20 + 2.5, false)
	var crouched: float = Rules.enemy_hit_chance(RIFLE, 20.0, true, false, false, 1.5, true, delay20 + 2.5, false)
	assert_less(moving, follow, "moving target is harder to hit")
	assert_less(sprinting, moving, "sprinting target is harder to hit")
	assert_less(crouched, follow, "crouched target is harder to hit")
	assert_less_equal(follow, Rules.ENEMY_HIT_CAP_EXPOSED)
	var sniper_c: float = Rules.enemy_hit_chance(SNIPER, 30.0, false, false, false, 1.5)
	var rifle_c: float = Rules.enemy_hit_chance(RIFLE, 30.0, false, false, false, 1.5)
	assert_greater(sniper_c, rifle_c, "sniper role retains long-range edge")
	assert_greater(Rules.enemy_awareness_rate(true, false, true, true, true), 1.0)
	assert_less(Rules.enemy_awareness_rate(false, true, false, false, false), 1.0)
	assert_greater(Rules.enemy_aim_settle_time(SNIPER, 30.0), Rules.enemy_aim_settle_time(RIFLE, 12.0))


func test_garrison_and_shared_shot_boundary_contract() -> void:
	var standards: Dictionary = _json(STANDARDS_PATH)
	var ambient: Dictionary = standards["ambient_battle"] as Dictionary
	assert_eq(int(ambient["friendly_actors"]), 18)
	assert_eq(int(ambient["enemy_trench_garrison_actors"]), 8)
	assert_eq(int(ambient["enemy_ridge_outpost_actors"]), 5)
	assert_eq(int(ambient["enemy_actors"]), 13)
	assert_eq(int(ambient["friendly_actors"]) + int(ambient["enemy_actors"]), 31)
	assert_true(bool(ambient["enemy_garrison_damage_to_player"]))
	assert_true(bool(ambient["enemy_garrison_killable"]))
	assert_true(bool(ambient["enemy_garrison_uses_shared_shot_boundary"]))
	assert_false(bool(ambient["friendly_ambient_damage_to_player"]))
	assert_false(bool(ambient["counts_as_mission_enemy"]))
	assert_false(bool(ambient["affects_objectives"]))
	assert_false(bool(ambient["affects_wave_or_probe_counts"]))
	var amb_src: String = FileAccess.get_file_as_string(AMBIENT_SCRIPT)
	for token in [
		"ENEMY_TRENCH_ACTORS := 8", "ENEMY_RIDGE_ACTORS := 5", "ENEMY_ACTORS := ENEMY_TRENCH_ACTORS + ENEMY_RIDGE_ACTORS",
		"get_hittable_garrison", "apply_garrison_hit", "suppress_near",
		"_pick_ridge_picket_positions", "resolve_incoming_shot", "_update_garrison_threat",
		"garrison_shots_at_player", "garrison_kills", "garrison_suppressed_events",
	]:
		assert_true(amb_src.contains(token), "ambient_battle missing %s" % token)
	assert_false(amb_src.contains("take_damage"), "ambient_battle must not call take_damage directly")
	var mission_src: String = FileAccess.get_file_as_string(MISSION_SCRIPT)
	for token in [
		"func resolve_incoming_shot", "source_name == \"garrison\"", "Rules.GARRISON_PLAYER_HIT_CAP",
		"get_combat_target_state", "get_hittable_garrison", "apply_garrison_hit",
		"suppress_near", "mission_enemy_shots", "mission_enemy_hits", "mission_enemy_near_misses",
		"enemy_awareness_rate", "enemy_discovery_delay", "enemy_aim_settle_time",
		"first_shot", "suppressed_t", "lost_los_t",
	]:
		assert_true(mission_src.contains(token), "trench_mission missing %s" % token)
	assert_false(mission_src.contains("ENEMY_EXPOSED_SUPPRESSION_CHANCE_MULT"), "legacy instant skyline suppression hack removed")
	var fairness: Dictionary = standards["combat_fairness"] as Dictionary
	assert_eq(fairness["enemy_discovery_delay_s"], [0.6, 1.5])
	assert_eq(str(fairness["garrison_single_shot_boundary"]), "resolve_incoming_shot")
