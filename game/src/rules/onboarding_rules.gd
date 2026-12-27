class_name OnboardingRules
extends RefCounted

## Pure onboarding state logic. The persisted onboarding dictionary lives in
## the local profile; these helpers normalize, migrate and transition it
## deterministically so first-run and replay behaviour stays testable.

const DEFAULT_STATE := {
	"seen": false,
	"dont_show_again": false,
	"completed": false,
	"last_step": 0,
	"replays": 0,
}


static func _as_bool(raw: Variant) -> bool:
	if typeof(raw) == TYPE_BOOL:
		return raw == true
	if typeof(raw) == TYPE_INT or typeof(raw) == TYPE_FLOAT:
		return float(raw) != 0.0
	if typeof(raw) == TYPE_STRING:
		var text := str(raw).strip_edges().to_lower()
		return text == "true" or text == "1" or text == "yes" or text == "on"
	return false


static func _as_int(raw: Variant, fallback: int = 0) -> int:
	if typeof(raw) == TYPE_INT:
		return maxi(0, int(raw))
	if typeof(raw) == TYPE_FLOAT:
		var value := float(raw)
		if is_nan(value) or is_inf(value):
			return fallback
		return maxi(0, int(value))
	if typeof(raw) == TYPE_BOOL:
		return 1 if raw == true else 0
	return fallback


static func normalized_state(raw: Variant) -> Dictionary:
	var state := DEFAULT_STATE.duplicate(true)
	if typeof(raw) != TYPE_DICTIONARY:
		return state
	var data: Dictionary = raw
	state["seen"] = _as_bool(data.get("seen", false))
	state["dont_show_again"] = _as_bool(data.get("dont_show_again", false))
	state["completed"] = _as_bool(data.get("completed", false))
	state["last_step"] = _as_int(data.get("last_step", 0), 0)
	state["replays"] = _as_int(data.get("replays", 0), 0)
	return state


static func should_auto_show(raw: Variant) -> bool:
	var state := normalized_state(raw)
	return not bool(state["seen"]) and not bool(state["dont_show_again"])


static func record_close(
	raw: Variant,
	dont_show_again: bool,
	skipped: bool,
	last_step: int,
	step_count: int = 0
) -> Dictionary:
	var state := normalized_state(raw)
	state["seen"] = true
	var at_end := step_count <= 0 or maxi(0, last_step) >= step_count - 1
	state["completed"] = (not skipped) and at_end
	if dont_show_again:
		state["dont_show_again"] = true
	state["last_step"] = maxi(0, last_step)
	return state


static func record_replay(raw: Variant) -> Dictionary:
	var state := normalized_state(raw)
	state["replays"] = int(state["replays"]) + 1
	return state


static func reset_onboarding(raw: Variant) -> Dictionary:
	var state := normalized_state(raw)
	state["seen"] = false
	state["dont_show_again"] = false
	state["completed"] = false
	state["last_step"] = 0
	return state
