class_name MissionInput
extends RefCounted

## Pure mouse-mode transition and HUD pointer-filter helpers for the mission.

const STATE_BRIEFING := "briefing"
const STATE_GAMEPLAY := "gameplay"
const STATE_PAUSED := "paused"
const STATE_EXITING := "exiting"


static func current_state(briefing_active: bool, pause_active: bool, exiting: bool) -> String:
	if exiting:
		return STATE_EXITING
	if pause_active:
		return STATE_PAUSED
	if briefing_active:
		return STATE_BRIEFING
	return STATE_GAMEPLAY


static func desired_mouse_mode(state: String, window_focused: bool) -> int:
	if not window_focused:
		return Input.MOUSE_MODE_VISIBLE
	if state == STATE_GAMEPLAY or state == STATE_BRIEFING:
		return Input.MOUSE_MODE_CAPTURED
	return Input.MOUSE_MODE_VISIBLE


static func should_capture_mouse(state: String, window_focused: bool) -> bool:
	return desired_mouse_mode(state, window_focused) == Input.MOUSE_MODE_CAPTURED


static func apply_mouse_mode(state: String, window_focused: bool) -> int:
	var mode := desired_mouse_mode(state, window_focused)
	Input.mouse_mode = mode
	return mode


static func allow_gameplay_mouse(node: Node) -> void:
	if node is Control:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		allow_gameplay_mouse(child)
