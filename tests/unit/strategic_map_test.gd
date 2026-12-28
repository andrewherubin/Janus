extends "res://tests/framework/test_case.gd"

## Strategic map rules, custom TacticalMap drawing control and contract hidden
## reveal rules tests for the active WW1 Ancre/Juniper sector.

var _map: TacticalMap = null


func after_each() -> void:
	if _map != null:
		_map.free()
		_map = null


func test_strategic_map_rules_cover_both_ww1_missions() -> void:
	var content := ContentService.new()
	var mission_ids := content.get_mission_ids_for_era("ww1")
	assert_eq(mission_ids.size(), 2)
	for mission_id in mission_ids:
		assert_true(StrategicMapRules.MISSION_PINS.has(mission_id), "mission should have a map pin: %s" % mission_id)
		var pin := StrategicMapRules.pin_for_mission(mission_id, content.get_mission(mission_id))
		assert_true(float(pin.get("x", -1.0)) >= 0.0 and float(pin.get("x", 2.0)) <= 1.0)
		assert_true(float(pin.get("y", -1.0)) >= 0.0 and float(pin.get("y", 2.0)) <= 1.0)
		assert_false(str(pin.get("label", "")).is_empty())
		assert_false(str(pin.get("short", "")).is_empty())
	assert_eq(StrategicMapRules.pin_position("ww1_over_the_top"), Vector2(0.44, 0.36))
	var fallback := StrategicMapRules.pin_for_mission("unknown_mission", {"setting": "Unknown Front"})
	assert_eq(str(fallback.get("label", "")), "Unknown Front")
	assert_in_delta(float(fallback.get("x", 0.0)), 0.5, 0.001)
	var no_setting := StrategicMapRules.pin_for_mission("unknown_mission")
	assert_eq(str(no_setting.get("label", "")), "Unmapped Sector")
	assert_eq(StrategicMapRules.weather_label("overcast_dawn"), "Overcast Dawn")
	assert_eq(StrategicMapRules.weather_label("mud_rain"), "Mud & Rain")
	assert_eq(StrategicMapRules.weather_label("mist"), "Mist")
	assert_eq(StrategicMapRules.weather_label("custom_weather"), "Custom Weather")
	assert_eq(StrategicMapRules.weather_label(""), "Unknown")
	assert_eq(StrategicMapRules.time_label("dawn"), "Dawn")
	assert_eq(StrategicMapRules.time_label("dusk"), "Dusk")
	assert_eq(StrategicMapRules.time_label("noon"), "Noon")
	assert_eq(StrategicMapRules.time_label(""), "Unknown")
	assert_eq(StrategicMapRules.historical_date(), "SEPTEMBER 1916")
	assert_true(StrategicMapRules.region_label().contains("ANCRE"))
	var landmarks := StrategicMapRules.landmark_entries(content.load_missions())
	assert_eq(landmarks.size(), 2)
	assert_false(StrategicMapRules.landmark_entries({}).is_empty())


func test_contract_reveal_labels_hide_risk_reward_and_side_until_revealed() -> void:
	var contract := ContractData.new("ww1_over_the_top", "ww1", true, 1.3, "ww1_over_the_top", "german_empire")
	assert_eq(ContractRules.risk_label(contract), "???")
	assert_eq(ContractRules.reward_label(contract), "???")
	assert_eq(ContractRules.side_label(contract), "GERMAN EMPIRE")
	contract.reveal()
	assert_eq(ContractRules.risk_label(contract), "HARD")
	assert_eq(ContractRules.reward_label(contract), "x1.30")
	assert_eq(str(contract.reveal().get("player_side", "")), "german_empire")
	var standard := ContractData.new("ww1_stand_to", "ww1", false, 1.0, "ww1_stand_to", "british_commonwealth")
	assert_eq(ContractRules.risk_label(standard), "???")
	standard.reveal()
	assert_eq(ContractRules.risk_label(standard), "STANDARD")
	assert_eq(ContractRules.side_label(standard), "BRITISH COMMONWEALTH")
	assert_eq(ContractRules.risk_label(null), "???")
	assert_eq(ContractRules.reward_label(null), "???")
	assert_eq(ContractRules.side_label(null), "UNKNOWN")


func test_tactical_map_pins_hover_keyboard_and_click_selection() -> void:
	var content := ContentService.new()
	var active: Array[Dictionary] = []
	for mission_id in ["ww1_over_the_top", "ww1_stand_to"]:
		var entry := StrategicMapRules.pin_for_mission(mission_id, content.get_mission(mission_id))
		entry["contract_index"] = active.size()
		entry["mission_id"] = mission_id
		entry["selected"] = active.is_empty()
		active.append(entry)
	var inactive: Array[Dictionary] = [StrategicMapRules.pin_for_mission("ww1_stand_to", content.get_mission("ww1_stand_to"))]
	_map = TacticalMap.new()
	_map.name = "TestMap"
	_map.size = Vector2(600.0, 360.0)
	_map.call("_ready")
	_map.set_pins(active, inactive)
	assert_eq(_map.get_active_pin_count(), 2)
	var positions := _map.get_pin_positions()
	assert_eq(positions.size(), 2)
	var selected_events: Array = []
	var hover_events: Array = []
	_map.pin_selected.connect(func(index: int, mission_id: String) -> void:
		selected_events.append([index, mission_id])
	)
	_map.pin_hovered.connect(func(index: int, mission_id: String) -> void:
		hover_events.append([index, mission_id])
	)
	var first_pos := positions[0]["position"] as Vector2
	assert_true(_map.call("_find_active_pin_at", first_pos) == 0)
	assert_true(_map.call("_find_active_pin_at", Vector2(1.0, 1.0)) == -1)
	var motion := InputEventMouseMotion.new()
	motion.position = first_pos
	_map.call("_gui_input", motion)
	assert_eq(hover_events.size(), 1)
	assert_eq(int(hover_events[0][0]), 0)
	assert_eq(str(hover_events[0][1]), "ww1_over_the_top")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = first_pos
	_map.call("_gui_input", click)
	assert_eq(selected_events.size(), 1)
	assert_eq(str(selected_events[0][1]), "ww1_over_the_top")
	var second_pos := positions[1]["position"] as Vector2
	var click2 := InputEventMouseButton.new()
	click2.button_index = MOUSE_BUTTON_LEFT
	click2.pressed = true
	click2.position = second_pos
	_map.call("_gui_input", click2)
	assert_eq(selected_events.size(), 2)
	assert_eq(int(selected_events[1][0]), 1)
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_RIGHT
	_map.call("_gui_input", key)
	assert_eq(selected_events.size(), 3)
	var key_left := InputEventKey.new()
	key_left.pressed = true
	key_left.keycode = KEY_LEFT
	_map.call("_gui_input", key_left)
	assert_eq(selected_events.size(), 4)
	var blank_click := InputEventMouseButton.new()
	blank_click.button_index = MOUSE_BUTTON_LEFT
	blank_click.pressed = true
	blank_click.position = Vector2(2.0, 2.0)
	_map.call("_gui_input", blank_click)
	assert_eq(selected_events.size(), 4, "clicking empty map space should not select a contract")
	_map.call("_on_mouse_exited")
	assert_eq(_map.get_hovered_contract_index(), -1)
	# Keep one explicit drawing probe assertion for the custom-drawn control.
	assert_true(_map.has_method("_draw"))
	_map.set_pins([], [])
	assert_eq(_map.get_active_pin_count(), 0)
	var no_pins := InputEventMouseButton.new()
	no_pins.button_index = MOUSE_BUTTON_LEFT
	no_pins.pressed = true
	no_pins.position = first_pos
	_map.call("_gui_input", no_pins)
	assert_eq(selected_events.size(), 4)
