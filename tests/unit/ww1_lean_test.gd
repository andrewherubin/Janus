extends "res://tests/framework/test_case.gd"

## Headless deterministic tests for the WW1 horizontal Q/E lean mechanic:
## the pure WW1LeanRules helper math (blend/roll/offset/clearance clamp), the
## rebindable lean keybind defaults, and the trench_player source contract that
## lean is present while the removed vertical peek is not.

const LeanRules = preload("res://game/src/rules/ww1_lean_rules.gd")
const PLAYER_SCRIPT := "res://game/src/ui/trench_player.gd"
const MISSION_SCRIPT := "res://game/src/ui/trench_mission.gd"


func test_lean_target_blend_roll_offset_and_threshold() -> void:
	assert_eq(LeanRules.lean_target(true, false), -1.0)
	assert_eq(LeanRules.lean_target(false, true), 1.0)
	assert_eq(LeanRules.lean_target(false, false), 0.0)
	assert_eq(LeanRules.lean_target(true, true), 0.0)
	# Blending approaches the target monotonically without overshooting.
	var cur := 0.0
	var prev := -1.0
	for i in range(120):
		var next := LeanRules.blend(cur, 1.0, 1.0 / 60.0)
		assert_greater(next, cur, "lean blend should be monotonic toward the target")
		assert_less_equal(next, 1.0 + 1e-6)
		cur = next
	assert_greater(cur, 0.98, "lean should nearly settle after ~2 s")
	assert_greater(LeanRules.blend(1.0, 0.0, 1.0), -0.01, "release blend starts high and falls")
	# Roll/offset are linear in lean and bounded.
	assert_in_delta(LeanRules.roll_deg(1.0), 4.0, 1e-6)
	assert_in_delta(LeanRules.roll_deg(-1.0), -4.0, 1e-6)
	assert_in_delta(LeanRules.offset_m(1.0), 0.33, 1e-6)
	assert_in_delta(LeanRules.offset_m(-1.0), -0.33, 1e-6)
	assert_in_delta(LeanRules.offset_m(3.0), 0.33, 1e-6, "offset clamps to full lean")
	assert_true(LeanRules.is_leaning(0.05))
	assert_true(LeanRules.is_leaning(-0.05))
	assert_false(LeanRules.is_leaning(0.04))
	assert_false(LeanRules.is_leaning(0.0))


func test_lean_clearance_clamp_sweeps_inward_from_cover() -> void:
	var open := func(p: Vector3) -> bool: return true
	assert_eq(LeanRules.clamp_lean(1.0, Vector3.ZERO, Vector3(1.0, 0.0, 0.0), open), 1.0)
	assert_eq(LeanRules.clamp_lean(-0.5, Vector3.ZERO, Vector3(1.0, 0.0, 0.0), open), -0.5)
	assert_eq(LeanRules.clamp_lean(0.0, Vector3.ZERO, Vector3(1.0, 0.0, 0.0), open), 0.0)
	# Cover begins at 0.2 m along +X: full 0.33 m lean is blocked, the sweep
	# backs off to the first fully-clear probe (0.5 of the nominal offset).
	var cover_at_02 := func(p: Vector3) -> bool: return p.x < 0.2
	assert_in_delta(LeanRules.clamp_lean(1.0, Vector3.ZERO, Vector3(1.0, 0.0, 0.0), cover_at_02), 0.5, 1e-6)
	# A fully blocked direction clamps to a neutral (no lean).
	var blocked := func(p: Vector3) -> bool: return false
	assert_eq(LeanRules.clamp_lean(1.0, Vector3.ZERO, Vector3(1.0, 0.0, 0.0), blocked), 0.0)
	# Negative lean sweeps the -X side symmetrically.
	var cover_at_neg := func(p: Vector3) -> bool: return p.x > -0.2
	assert_in_delta(LeanRules.clamp_lean(-1.0, Vector3.ZERO, Vector3(1.0, 0.0, 0.0), cover_at_neg), -0.5, 1e-6)
	# A directionless right vector leaves the request unchanged.
	assert_eq(LeanRules.clamp_lean(1.0, Vector3.ZERO, Vector3.ZERO, open), 1.0)


func test_lean_keybind_defaults_and_input_actions() -> void:
	var defaults := AudioRules.default_keybinds()
	assert_eq(int((defaults["lean_left"] as Array)[0]), KEY_Q)
	assert_eq(int((defaults["lean_right"] as Array)[0]), KEY_E)
	assert_eq(int((defaults["interact"] as Array)[0]), KEY_F)
	assert_true(AudioRules.KEYBIND_ACTIONS.has("lean_left"))
	assert_true(AudioRules.KEYBIND_ACTIONS.has("lean_right"))
	assert_eq(defaults.size(), AudioRules.KEYBIND_ACTIONS.size())
	assert_eq(str(AudioRules.KEYBIND_LABELS.get("lean_left", "")), "Lean Left")
	assert_eq(str(AudioRules.KEYBIND_LABELS.get("lean_right", "")), "Lean Right")
	# Both actions must exist in the project InputMap so apply_keybinds can
	# erase/rebind them.
	assert_true(InputMap.has_action("lean_left"))
	assert_true(InputMap.has_action("lean_right"))
	# Normalization round-trips the lean binds.
	var normalized := AudioRules.normalize_keybinds({"lean_left": [KEY_I], "lean_right": [KEY_U]})
	assert_eq(int((normalized["lean_left"] as Array)[0]), KEY_I)
	assert_eq(int((normalized["lean_right"] as Array)[0]), KEY_U)


func test_trench_player_lean_source_contract_and_peek_absence() -> void:
	var player_src := FileAccess.get_file_as_string(PLAYER_SCRIPT)
	for token in [
		"lean_left", "lean_right", "lean_amount", "is_leaning", "WW1LeanRules",
		"lean_world_offset", "_clamp_lean_to_clearance", "segment_blocked_t",
	]:
		assert_true(player_src.contains(token), "trench_player missing %s" % token)
	# The removed vertical peek stays removed; lean replaces its exposure role.
	assert_false(player_src.contains("is_peeking"), "peek mechanic should stay removed")
	assert_false(player_src.contains("_peek_key_down"), "peek mechanic should stay removed")
	# Melee is V only now (F is reserved for Interact).
	assert_false(player_src.contains("KEY_V or key == KEY_F"), "melee should be V-only")
	var mission_src := FileAccess.get_file_as_string(MISSION_SCRIPT)
	assert_false(mission_src.contains("peeking"), "mission should not reference the removed peek")
