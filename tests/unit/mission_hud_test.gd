extends "res://tests/framework/test_case.gd"

## Compact mission HUD redesign: layout bounds, state coverage, prompts,
## transient feed, waypoint markers and visibility rules.

const MissionScript = preload("res://game/src/ui/mission.gd")
const MissionHudScript = preload("res://game/src/ui/mission_hud.gd")


func _collect_controls(node: Node, out: Array[Control]) -> void:
	if node is Control:
		out.append(node as Control)
	for child in node.get_children():
		_collect_controls(child, out)


func _collect_labels(node: Node, out: Array[Label]) -> void:
	if node is Label:
		out.append(node as Label)
	for child in node.get_children():
		_collect_labels(child, out)


func _new_hud() -> Dictionary:
	var host := Node.new()
	var hud = MissionHudScript.new()
	hud.build(host)
	return {"host": host, "hud": hud}


func _base_objectives() -> Array:
	return [
		{"kind": "capture", "description": "Capture the objective", "completed": false},
		{"kind": "eliminate", "description": "Eliminate enemy leaders", "completed": false},
		{"kind": "extract", "description": "Reach extraction", "completed": false},
	]


func _state(overrides: Dictionary = {}) -> Dictionary:
	var state: Dictionary = {
		"objectives": _base_objectives(),
		"alive_enemies": 3,
		"can_extract": false,
		"local_hp": 80,
		"local_max_hp": 100,
		"local_state": "alive",
		"local_bleedout": 0.0,
		"teammates": [],
		"weapon_name": "M1 Garand",
		"ammo": 6,
		"magazine": 8,
		"reload_remaining": 0.0,
		"prompt": MissionHudScript.format_prompt({}),
	}
	for key in overrides.keys():
		state[key] = overrides[key]
	return state


func _enemies(alive_flags: Array) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for flag in alive_flags:
		result.append({"alive": bool(flag)})
	return result


func _objectives(kinds: Array, descriptions: Array, completed_flags: Array) -> Array[ObjectiveData]:
	var result: Array[ObjectiveData] = []
	for i in range(kinds.size()):
		var obj := ObjectiveData.new("hud_obj_%d" % i, str(kinds[i]), str(descriptions[i]))
		if i < completed_flags.size() and bool(completed_flags[i]):
			obj.mark_completed("hud_test_merc")
		result.append(obj)
	return result


func _saturation(color: Color) -> float:
	var high := maxf(color.r, maxf(color.g, color.b))
	var low := minf(color.r, minf(color.g, color.b))
	if high <= 0.001:
		return 0.0
	return (high - low) / high


func test_hud_layout_is_compact_edge_pinned_and_pointer_ignoring() -> void:
	var pair := _new_hud()
	var host := pair["host"] as Node
	var hud = pair["hud"]
	var layer := host.get_node_or_null("HudLayer") as CanvasLayer
	assert_is_not_null(layer)
	if layer != null:
		assert_eq(str(layer.name), "HudLayer")
		assert_eq(layer.layer, MissionHudScript.LAYER)
		assert_greater_equal(layer.layer, 2, "HUD layer must sit above post-process layer")
	var root := host.get_node_or_null("HudLayer/HudRoot") as Control
	assert_is_not_null(root)

	var controls: Array[Control] = []
	_collect_controls(host, controls)
	assert_greater(controls.size(), 20)
	assert_less_equal(controls.size(), 48, "HUD should stay a small reusable set of controls")
	for control in controls:
		assert_eq(
			control.mouse_filter,
			Control.MOUSE_FILTER_IGNORE,
			"HUD control must stay pointer-transparent: %s" % control.get_class()
		)

	var labels: Array[Label] = []
	_collect_labels(host, labels)
	assert_greater(labels.size(), 8)
	for label in labels:
		assert_less_equal(
			label.get_theme_font_size("font_size"),
			22,
			"HUD text should stay compact: %s" % label.name
		)
		assert_false(label.text.contains("WASD"), "controls help line must not be persistent")
		assert_false(label.text.contains("Enemy composition"), "mission debug block must not be in HUD")
		assert_false(label.text.contains("\n"), "HUD labels must not be multi-line stats walls")

	assert_greater_equal(hud.banner_label.get_theme_font_size("font_size"), 15)
	assert_less_equal(hud.banner_label.get_theme_font_size("font_size"), 18)
	assert_less_equal(hud.crosshair_label.get_theme_font_size("font_size"), 14)
	assert_false(hud.crosshair_label.visible, "hip-fire should not show a HUD aiming dot")
	assert_eq(hud.crosshair_label.text, "")
	assert_is_not_null(hud.scope_overlay)
	if hud.scope_overlay != null:
		assert_false(hud.scope_overlay.visible, "scope overlay should start hidden")
		assert_eq(hud.scope_overlay.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_less_equal(hud.waypoint_label.get_theme_font_size("font_size"), 14)
	assert_less_equal(hud.objective_label.custom_minimum_size.x, 280.0)
	assert_greater_equal(hud.objective_box.offset_left, 16.0)
	assert_less_equal(hud.objective_box.offset_left, 24.0)
	assert_eq(hud.objective_box.anchor_left, 0.0)
	assert_eq(hud.objective_box.anchor_top, 0.0)
	assert_eq(hud.objective_box.anchor_right, 0.0)
	assert_eq(hud.objective_box.anchor_bottom, 0.0)

	var vitals := hud.root.get_node_or_null("VitalsCluster") as Control
	assert_is_not_null(vitals, "bottom-left vitals cluster should exist")
	if vitals != null:
		assert_eq(vitals.anchor_left, 0.0)
		assert_eq(vitals.anchor_top, 1.0)
		assert_in_delta(vitals.offset_left, float(MissionHudScript.MARGIN), 0.001)
		assert_greater_equal(-vitals.offset_bottom, 16.0)
		assert_less_equal(-vitals.offset_bottom, 24.0)
	var weapon := hud.root.get_node_or_null("WeaponCluster") as Control
	assert_is_not_null(weapon, "bottom-right weapon cluster should exist")
	if weapon != null:
		assert_eq(weapon.anchor_left, 1.0)
		assert_eq(weapon.anchor_top, 1.0)
		assert_greater_equal(-weapon.offset_right, 16.0)
		assert_less_equal(-weapon.offset_right, 24.0)
	var events: Control = hud.event_box as Control
	assert_eq(events.anchor_left, 1.0)
	assert_eq(events.anchor_top, 0.0)
	assert_greater_equal(-events.offset_right, 16.0)
	assert_less_equal(-events.offset_right, 24.0)
	assert_eq(hud.waypoint_label.anchor_left, 0.5)
	assert_eq(hud.waypoint_label.anchor_top, 0.0)
	assert_eq(hud.banner_label.anchor_left, 0.5)
	assert_eq(hud.banner_label.anchor_top, 0.0)
	assert_eq(hud.crosshair_label.anchor_left, 0.5)
	assert_eq(hud.crosshair_label.anchor_top, 0.5)
	assert_false(hud.prompt_root.visible)
	assert_eq(hud.prompt_root.anchor_left, 0.5)

	# No giant opaque backdrop panel; only the tiny prompt keycap may be a panel.
	var panels: Array[PanelContainer] = []
	for control in controls:
		if control is PanelContainer:
			panels.append(control as PanelContainer)
	assert_less_equal(panels.size(), 1, "HUD should not use solid backdrop panels")
	for panel in panels:
		var style := panel.get_theme_stylebox("panel") as StyleBoxFlat
		assert_is_not_null(style)
		if style != null:
			assert_less_equal(style.bg_color.a, 0.6, "any HUD backing must stay translucent")
	assert_eq(hud.damage_flash_rect.color.a, 0.0)
	assert_eq(hud.low_health_vignette.modulate.a, 0.0)

	assert_greater_equal(MissionHudScript.PROGRESS_BAR_SIZE.x, 140.0)
	assert_less_equal(MissionHudScript.PROGRESS_BAR_SIZE.x, 180.0)
	assert_greater_equal(MissionHudScript.PROGRESS_BAR_SIZE.y, 4.0)
	assert_less_equal(MissionHudScript.PROGRESS_BAR_SIZE.y, 6.0)
	assert_less_equal(hud.health_bar.custom_minimum_size.y, 6.0)
	assert_eq(hud.interact_progress.custom_minimum_size, MissionHudScript.PROGRESS_BAR_SIZE)
	assert_in_delta(MissionHudScript.MARKER_LABEL_OFFSET.x, MissionHudScript.MARKER_WIDTH * 0.5, 0.001)

	assert_eq(MissionHudScript.hud_scale_for_height(1080.0), 1.0)
	assert_greater_equal(MissionHudScript.hud_scale_for_height(720.0), MissionHudScript.MIN_HUD_SCALE)
	assert_less_equal(MissionHudScript.hud_scale_for_height(2160.0), MissionHudScript.MAX_HUD_SCALE)

	for color in [
		MissionHudScript.COLOR_BONE,
		MissionHudScript.COLOR_MUTED,
		MissionHudScript.COLOR_AMBER,
		MissionHudScript.COLOR_OLIVE,
		MissionHudScript.COLOR_RUST,
	]:
		assert_less_equal(_saturation(color), 0.55, "HUD palette should stay muted and WWII grounded")
		assert_less(color.a, 1.0, "HUD text layers should stay slightly translucent")
	host.free()


func test_objective_tracker_states_and_refresh() -> void:
	var status := MissionHudScript.objective_status([], 0, false)
	assert_false(bool(status["visible"]), "empty objective list should hide tracker")

	var base := _base_objectives()
	status = MissionHudScript.objective_status(base, 4, false)
	assert_true(bool(status["visible"]))
	assert_eq(str(status["heading"]), "OBJ 1/3")
	assert_eq(str(status["text"]), "Capture the objective")
	assert_eq(str(status["detail"]), "")
	assert_eq(status["accent"], MissionHudScript.COLOR_AMBER)

	var second := [
		{"kind": "capture", "description": "Capture the objective", "completed": true},
		{"kind": "eliminate", "description": "Eliminate enemy leaders", "completed": false},
		{"kind": "extract", "description": "Reach extraction", "completed": false},
	]
	status = MissionHudScript.objective_status(second, 4, false)
	assert_eq(str(status["heading"]), "OBJ 2/3")
	assert_eq(str(status["text"]), "Eliminate enemy leaders")
	assert_eq(str(status["detail"]), "4 HOSTILES LEFT")
	assert_eq(status["accent"], MissionHudScript.COLOR_AMBER)

	status = MissionHudScript.objective_status(second, 1, false)
	assert_eq(str(status["detail"]), "1 HOSTILE LEFT")
	status = MissionHudScript.objective_status(second, 0, false)
	assert_eq(str(status["detail"]), "0 HOSTILES LEFT")

	var capture_second := [
		{"kind": "capture", "description": "Capture the objective", "completed": true},
		{"kind": "capture", "description": "Hold the bridge", "completed": false},
	]
	status = MissionHudScript.objective_status(capture_second, 0, false)
	assert_eq(str(status["heading"]), "OBJ 2/2")
	assert_eq(str(status["text"]), "Hold the bridge")
	assert_eq(str(status["detail"]), "1 COMPLETE")

	var all_complete := [
		{"kind": "capture", "description": "Capture the objective", "completed": true},
		{"kind": "eliminate", "description": "Eliminate enemy leaders", "completed": true},
		{"kind": "extract", "description": "Reach extraction", "completed": true},
	]
	status = MissionHudScript.objective_status(all_complete, 0, false)
	assert_eq(str(status["heading"]), "OBJECTIVES COMPLETE")
	assert_eq(str(status["text"]), "All objectives complete")
	assert_eq(str(status["detail"]), "3/3")
	assert_eq(status["accent"], MissionHudScript.COLOR_OLIVE)
	status = MissionHudScript.objective_status(all_complete, 0, true)
	assert_eq(str(status["heading"]), "EXTRACT")
	assert_true(str(status["text"]).contains("Extraction ready"))
	assert_eq(str(status["detail"]), "3/3")
	assert_eq(status["accent"], MissionHudScript.COLOR_OLIVE)

	var extract_active := [
		{"kind": "capture", "description": "Capture the objective", "completed": true},
		{"kind": "eliminate", "description": "Eliminate enemy leaders", "completed": true},
		{"kind": "extract", "description": "Reach extraction", "completed": false},
	]
	status = MissionHudScript.objective_status(extract_active, 0, false)
	assert_eq(str(status["heading"]), "EXTRACT")
	assert_eq(str(status["text"]), "Reach extraction")
	assert_eq(str(status["detail"]), "")
	assert_eq(status["accent"], MissionHudScript.COLOR_AMBER)

	var empty_eliminate := [
		{"kind": "eliminate", "description": "", "completed": false},
	]
	status = MissionHudScript.objective_status(empty_eliminate, 2, false)
	assert_eq(str(status["text"]), "Eliminate hostiles")
	assert_eq(str(status["detail"]), "2 HOSTILES LEFT")

	var pair := _new_hud()
	var hud = pair["hud"]
	hud.refresh(_state({"objectives": second, "alive_enemies": 4}))
	assert_true(hud.objective_box.visible)
	assert_eq(hud.objective_heading.text, "OBJ 2/3")
	assert_eq(hud.objective_label.text, "Eliminate enemy leaders")
	assert_eq(hud.objective_detail.text, "4 HOSTILES LEFT")
	assert_true(hud.objective_detail.visible)
	assert_eq(hud.objective_heading.get_theme_color("font_color"), MissionHudScript.COLOR_AMBER)

	hud.refresh(_state({"objectives": []}))
	assert_false(hud.objective_box.visible)
	(pair["host"] as Node).free()


func test_vitals_health_bar_warnings_down_and_dead() -> void:
	assert_in_delta(MissionHudScript.health_ratio(75, 100), 0.75, 0.0001)
	assert_eq(MissionHudScript.health_ratio(150, 100), 1.0)
	assert_eq(MissionHudScript.health_ratio(-5, 100), 0.0)
	assert_eq(MissionHudScript.health_ratio(5, 0), 1.0)
	assert_eq(MissionHudScript.health_color(0.8, "alive"), MissionHudScript.COLOR_HEALTH_OK)
	assert_eq(MissionHudScript.health_color(0.4, "alive"), MissionHudScript.COLOR_HEALTH_WARN)
	assert_eq(MissionHudScript.health_color(0.2, "alive"), MissionHudScript.COLOR_HEALTH_LOW)
	assert_eq(MissionHudScript.health_color(0.8, "downed"), MissionHudScript.COLOR_RUST)
	assert_eq(MissionHudScript.health_color(0.8, "dead"), MissionHudScript.COLOR_DIM)

	assert_eq(MissionHudScript.vitals_status_text("alive", 80), "")
	assert_eq(MissionHudScript.vitals_status_text("alive", 30), "LOW HEALTH")
	assert_eq(MissionHudScript.vitals_status_text("alive", 25), "LOW HEALTH")
	assert_eq(MissionHudScript.vitals_status_text("downed", 0, 14.0), "DOWNED")
	assert_eq(MissionHudScript.vitals_status_text("dead", 0), "KIA")

	var pair := _new_hud()
	var hud = pair["hud"]
	hud.refresh(_state({"local_hp": 75, "local_max_hp": 100, "local_state": "alive"}))
	assert_eq(hud.hp_value_label.text, "75")
	assert_eq(hud.hp_max_label.text, "/ 100")
	assert_in_delta(hud.health_bar.value, 75.0, 0.01)
	assert_false(hud.vitals_status_label.visible)
	assert_eq(hud.hp_value_label.get_theme_color("font_color"), MissionHudScript.COLOR_BONE)

	hud.refresh(_state({"local_hp": 20, "local_max_hp": 100, "local_state": "alive"}))
	assert_eq(hud.hp_value_label.text, "20")
	assert_in_delta(hud.health_bar.value, 20.0, 0.01)
	assert_true(hud.vitals_status_label.visible)
	assert_eq(hud.vitals_status_label.text, "LOW HEALTH")
	assert_eq(hud.vitals_status_label.get_theme_color("font_color"), MissionHudScript.COLOR_AMBER)
	assert_eq(hud.hp_value_label.get_theme_color("font_color"), MissionHudScript.COLOR_AMBER)
	var low_fill := hud.health_bar.get_theme_stylebox("fill") as StyleBoxFlat
	assert_is_not_null(low_fill)
	if low_fill != null:
		assert_eq(low_fill.bg_color, MissionHudScript.COLOR_HEALTH_LOW)

	hud.refresh(_state({"local_hp": 0, "local_state": "downed", "local_bleedout": 12.0}))
	assert_eq(hud.hp_value_label.text, "0")
	assert_in_delta(hud.health_bar.value, 0.0, 0.01)
	assert_eq(hud.vitals_status_label.text, "DOWNED")
	assert_true(hud.vitals_status_label.visible)
	assert_eq(hud.vitals_status_label.get_theme_color("font_color"), MissionHudScript.COLOR_RUST)
	assert_eq(hud.hp_value_label.get_theme_color("font_color"), MissionHudScript.COLOR_RUST)
	var down_fill := hud.health_bar.get_theme_stylebox("fill") as StyleBoxFlat
	assert_is_not_null(down_fill)
	if down_fill != null:
		assert_eq(down_fill.bg_color, MissionHudScript.COLOR_RUST)

	hud.refresh(_state({"local_hp": 0, "local_state": "dead"}))
	assert_eq(hud.vitals_status_label.text, "KIA")
	assert_true(hud.vitals_status_label.visible)
	assert_eq(hud.vitals_status_label.get_theme_color("font_color"), MissionHudScript.COLOR_RUST)

	hud.refresh(_state({"local_hp": 5, "local_max_hp": 200}))
	assert_eq(hud.hp_max_label.text, "/ 200")
	assert_in_delta(hud.health_bar.value, 2.5, 0.01)
	assert_true(hud.vitals_status_label.visible)

	assert_eq(MissionHudScript.low_health_vignette_alpha(80, "alive", 0.0), 0.0)
	assert_eq(MissionHudScript.low_health_vignette_alpha(20, "downed", 0.0), 0.0)
	assert_eq(MissionHudScript.low_health_vignette_alpha(0, "alive", 0.0), 0.0)
	var pulse_a := MissionHudScript.low_health_vignette_alpha(20, "alive", 0.0)
	var pulse_b := MissionHudScript.low_health_vignette_alpha(20, "alive", 0.6)
	assert_greater(pulse_a, 0.0)
	assert_less_equal(pulse_a, MissionHudScript.LOW_HEALTH_VIGNETTE_ALPHA)
	assert_ne(pulse_a, pulse_b, "low-health vignette should pulse")
	hud.set_low_health_vignette(5.0)
	assert_in_delta(hud.low_health_vignette.modulate.a, MissionHudScript.LOW_HEALTH_VIGNETTE_ALPHA, 0.0001)
	hud.set_low_health_vignette(0.0)
	assert_eq(hud.low_health_vignette.modulate.a, 0.0)
	(pair["host"] as Node).free()


func test_teammate_rows_only_show_for_coop_peers() -> void:
	assert_eq(
		MissionHudScript.teammate_text({"name": "Alice", "hp": 62, "state": "alive"}),
		"Alice  62 HP"
	)
	assert_eq(
		MissionHudScript.teammate_text({"name": "Bob", "hp": 0, "state": "downed", "bleedout": 14.2}),
		"Bob  DOWNED 14s"
	)
	assert_eq(
		MissionHudScript.teammate_text({"name": "Cara", "hp": 0, "state": "dead"}),
		"Cara  KIA"
	)
	assert_eq(
		MissionHudScript.teammate_color({"name": "Alice", "hp": 62, "state": "alive"}),
		MissionHudScript.COLOR_MUTED
	)
	assert_eq(
		MissionHudScript.teammate_color({"name": "Low", "hp": 20, "state": "alive"}),
		MissionHudScript.COLOR_AMBER
	)
	assert_eq(
		MissionHudScript.teammate_color({"name": "Bob", "hp": 0, "state": "downed"}),
		MissionHudScript.COLOR_RUST
	)
	assert_eq(
		MissionHudScript.teammate_color({"name": "Cara", "hp": 0, "state": "dead"}),
		MissionHudScript.COLOR_RUST
	)

	var pair := _new_hud()
	var hud = pair["hud"]
	hud.refresh(_state({"teammates": []}))
	assert_false(hud.teammate_container.visible)
	for row in hud.teammate_rows:
		assert_false(row.visible)

	var teammates: Array = [
		{"peer_id": 2, "name": "Alice", "hp": 62, "state": "alive", "bleedout": 0.0},
		{"peer_id": 3, "name": "Bob", "hp": 0, "state": "downed", "bleedout": 14.2},
		{"peer_id": 4, "name": "Cara", "hp": 0, "state": "dead", "bleedout": 0.0},
	]
	hud.refresh(_state({"teammates": teammates}))
	assert_true(hud.teammate_container.visible)
	assert_greater_equal(hud.teammate_rows.size(), 3)
	assert_true(hud.teammate_rows[0].visible)
	assert_eq(hud.teammate_rows[0].text, "Alice  62 HP")
	assert_eq(hud.teammate_rows[0].get_theme_color("font_color"), MissionHudScript.COLOR_MUTED)
	assert_true(hud.teammate_rows[1].visible)
	assert_eq(hud.teammate_rows[1].text, "Bob  DOWNED 14s")
	assert_eq(hud.teammate_rows[1].get_theme_color("font_color"), MissionHudScript.COLOR_RUST)
	assert_true(hud.teammate_rows[2].visible)
	assert_eq(hud.teammate_rows[2].text, "Cara  KIA")
	for i in range(3, hud.teammate_rows.size()):
		assert_false(hud.teammate_rows[i].visible)
	(pair["host"] as Node).free()


func test_weapon_ammo_states_and_reload_progress() -> void:
	var state := MissionHudScript.ammo_state(6, 8, 0.0)
	assert_eq(str(state["text"]), "")
	assert_eq(str(MissionHudScript.ammo_state(2, 8, 0.0)["text"]), "LOW AMMO")
	assert_eq(MissionHudScript.ammo_state(2, 8, 0.0)["color"], MissionHudScript.COLOR_AMBER)
	assert_eq(str(MissionHudScript.ammo_state(0, 8, 0.0)["text"]), "EMPTY · R")
	assert_eq(MissionHudScript.ammo_state(0, 8, 0.0)["color"], MissionHudScript.COLOR_RUST)
	assert_eq(str(MissionHudScript.ammo_state(4, 8, 0.7)["text"]), "RELOADING")
	assert_eq(MissionHudScript.ammo_state(4, 8, 0.7)["color"], MissionHudScript.COLOR_AMBER)
	assert_eq(str(MissionHudScript.ammo_state(8, 20, 0.0)["text"]), "")

	var pair := _new_hud()
	var hud = pair["hud"]
	hud.refresh(_state({"weapon_name": "M1 Garand", "ammo": 6, "magazine": 8, "reload_remaining": 0.0}))
	assert_eq(hud.weapon_name_label.text, "M1 Garand")
	assert_eq(hud.ammo_label.text, "6 / 8")
	assert_false(hud.ammo_state_label.visible)
	assert_eq(hud.ammo_label.get_theme_color("font_color"), MissionHudScript.COLOR_BONE)

	hud.refresh(_state({"ammo": 2, "magazine": 8, "reload_remaining": 0.0}))
	assert_eq(hud.ammo_label.text, "2 / 8")
	assert_true(hud.ammo_state_label.visible)
	assert_eq(hud.ammo_state_label.text, "LOW AMMO")
	assert_eq(hud.ammo_state_label.get_theme_color("font_color"), MissionHudScript.COLOR_AMBER)
	assert_eq(hud.ammo_label.get_theme_color("font_color"), MissionHudScript.COLOR_AMBER)

	hud.refresh(_state({"ammo": 0, "magazine": 8, "reload_remaining": 0.0}))
	assert_eq(hud.ammo_label.text, "0 / 8")
	assert_eq(hud.ammo_state_label.text, "EMPTY · R")
	assert_eq(hud.ammo_state_label.get_theme_color("font_color"), MissionHudScript.COLOR_RUST)

	hud.refresh(_state({"ammo": 4, "magazine": 8, "reload_remaining": 0.8}))
	assert_eq(hud.ammo_state_label.text, "RELOADING")
	(pair["host"] as Node).free()

	var mission = MissionScript.new()
	mission._build_hud()
	mission._reload_time = 2.0
	mission._reload_remaining = 0.5
	mission._update_waypoint()
	assert_true(mission._interact_progress.visible)
	assert_in_delta(mission._interact_progress.value, 75.0, 0.01)
	assert_true(mission._hud.prompt_root.visible, "reload progress should show prompt/progress root")
	mission._reload_remaining = 0.0
	mission._objective_progress_index = 0
	mission._objective_progress_target = 4.0
	mission._objective_progress = 1.0
	Input.action_press("interact")
	mission._update_waypoint()
	assert_true(mission._interact_progress.visible)
	assert_in_delta(mission._interact_progress.value, 25.0, 0.01)
	Input.action_release("interact")
	mission._update_waypoint()
	assert_false(mission._interact_progress.visible)
	assert_false(mission._hud.prompt_root.visible, "prompt/progress root should hide again")
	mission.free()


func test_contextual_prompt_states_key_glyph_and_progress() -> void:
	var empty := MissionHudScript.format_prompt({})
	assert_false(bool(empty["visible"]))
	assert_eq(str(empty["text"]), "")
	assert_eq(str(empty["key"]), "")

	var downed := MissionHudScript.format_prompt({"local_state": "downed", "bleedout": 24.4})
	assert_true(bool(downed["visible"]))
	assert_true(str(downed["text"]).contains("DOWNED"))
	assert_true(str(downed["text"]).contains("24s"))
	assert_eq(str(downed["key"]), "")
	assert_eq(downed["color"], MissionHudScript.COLOR_RUST)

	var dead := MissionHudScript.format_prompt({"local_state": "dead"})
	assert_true(str(dead["text"]).contains("KIA"))
	assert_eq(str(dead["key"]), "")

	var revive := MissionHudScript.format_prompt({"revive_target": 2, "revive_name": "Alice"})
	assert_eq(str(revive["text"]), "Revive Alice (p2)")
	assert_eq(str(revive["key"]), "E")
	assert_true(bool(revive["visible"]))
	var revive_default := MissionHudScript.format_prompt({"revive_target": 3})
	assert_true(str(revive_default["text"]).contains("teammate"))

	var completed := MissionHudScript.format_prompt({
		"near_objective": true,
		"objective_completed": true,
		"objective_description": "Capture the objective",
	})
	assert_true(bool(completed["visible"]))
	assert_true(str(completed["text"]).contains("already completed"))
	assert_eq(str(completed["key"]), "")

	var blocked := MissionHudScript.format_prompt({
		"near_objective": true,
		"objective_kind": "eliminate",
		"objective_description": "Eliminate enemy leaders",
		"eliminate_remaining": 4,
		"objective_completed": false,
	})
	assert_true(str(blocked["text"]).contains("Eliminate all enemies first (4 left)"))
	assert_eq(str(blocked["key"]), "")

	var confirm := MissionHudScript.format_prompt({
		"near_objective": true,
		"objective_kind": "eliminate",
		"objective_description": "Eliminate enemy leaders",
		"eliminate_remaining": 0,
		"objective_completed": false,
	})
	assert_eq(str(confirm["text"]), "Confirm objective: Eliminate enemy leaders")
	assert_eq(str(confirm["key"]), "E")

	var secure := MissionHudScript.format_prompt({
		"near_objective": true,
		"objective_kind": "capture",
		"objective_description": "Capture the objective",
		"objective_completed": false,
	})
	assert_eq(str(secure["text"]), "Hold to seize: Capture the objective")
	assert_eq(str(secure["key"]), "E")

	var holding := MissionHudScript.format_prompt({
		"near_objective": true,
		"objective_kind": "capture",
		"objective_description": "Capture the objective",
		"objective_completed": false,
		"holding_objective": true,
		"hold_percent": 42,
	})
	assert_eq(str(holding["text"]), "Securing: Capture the objective (42%)")
	assert_eq(str(holding["key"]), "E")

	var locked := MissionHudScript.format_prompt({
		"near_extraction": true,
		"can_extract": false,
	})
	assert_true(str(locked["text"]).contains("Extraction locked"))
	assert_eq(str(locked["key"]), "")
	assert_eq(locked["color"], MissionHudScript.COLOR_AMBER)

	var extract_ready := MissionHudScript.format_prompt({
		"near_extraction": true,
		"can_extract": true,
	})
	assert_eq(str(extract_ready["text"]), "Hold to extract")
	assert_eq(str(extract_ready["key"]), "E")

	var extracting := MissionHudScript.format_prompt({
		"near_extraction": true,
		"can_extract": true,
		"extraction_holding": true,
		"extraction_percent": 50,
	})
	assert_true(str(extracting["text"]).contains("Extracting"))
	assert_true(str(extracting["text"]).contains("50%"))
	assert_eq(str(extracting["key"]), "E")

	var far_ready := MissionHudScript.format_prompt({"can_extract": true})
	assert_true(str(far_ready["text"]).contains("reach the extraction beacon"))
	assert_eq(str(far_ready["key"]), "")
	assert_eq(far_ready["color"], MissionHudScript.COLOR_OLIVE)

	var pair := _new_hud()
	var hud = pair["hud"]
	hud.apply_prompt(revive)
	assert_true(hud.prompt_root.visible)
	assert_true(hud.prompt_row.visible)
	assert_true(hud.prompt_key_panel.visible)
	assert_eq(hud.prompt_key_label.text, "E")
	assert_eq(hud.prompt_label.text, "Revive Alice (p2)")

	hud.apply_prompt(locked)
	assert_true(hud.prompt_root.visible)
	assert_true(hud.prompt_row.visible)
	assert_false(hud.prompt_key_panel.visible, "informational prompts should not show a key glyph")
	assert_eq(hud.prompt_label.text, "Extraction locked - complete all objectives")
	assert_eq(hud.prompt_label.get_theme_color("font_color"), MissionHudScript.COLOR_AMBER)

	hud.apply_prompt(empty)
	assert_false(hud.prompt_root.visible)
	assert_false(hud.prompt_row.visible)
	hud.interact_progress.visible = true
	hud.sync_prompt_visibility()
	assert_true(hud.prompt_root.visible, "progress should keep the prompt band visible")
	assert_false(hud.prompt_row.visible)
	hud.interact_progress.visible = false
	hud.sync_prompt_visibility()
	assert_false(hud.prompt_root.visible)
	(pair["host"] as Node).free()


func test_reticle_damage_feedback_and_banner_fade() -> void:
	var hip := MissionHudScript.reticle_state(0.0, 0.0, 0.0, false)
	assert_false(bool(hip["visible"]), "no hip-fire aiming dot")
	assert_eq(str(hip["text"]), "")
	var aimed := MissionHudScript.reticle_state(0.8, 0.0, 0.0, false)
	assert_false(bool(aimed["visible"]), "no generic HUD dot while aiming down sights")
	assert_eq(str(aimed["text"]), "")
	var reload := MissionHudScript.reticle_state(0.0, 0.0, 0.6, false)
	assert_false(bool(reload["visible"]), "reload is shown in the weapon HUD, not as a center dot")
	assert_eq(str(reload["text"]), "")
	var hit := MissionHudScript.reticle_state(0.0, 0.2, 0.0, false)
	assert_true(bool(hit["visible"]))
	assert_eq(str(hit["text"]), "X")
	assert_eq(hit["color"], MissionHudScript.COLOR_RUST)
	var dead := MissionHudScript.reticle_state(0.0, 0.2, 0.0, true)
	assert_false(bool(dead["visible"]))
	assert_eq(str(dead["text"]), "")

	assert_eq(MissionHudScript.damage_direction_text(0.9, 0.0), "HIT - FRONT")
	assert_eq(MissionHudScript.damage_direction_text(-0.9, 0.1), "HIT - BEHIND")
	assert_eq(MissionHudScript.damage_direction_text(0.0, 0.5), "HIT - RIGHT")
	assert_eq(MissionHudScript.damage_direction_text(0.0, -0.5), "HIT - LEFT")
	assert_eq(MissionHudScript.banner_alpha(MissionHudScript.BANNER_LIFETIME), 1.0)
	assert_in_delta(MissionHudScript.banner_alpha(0.4), 0.5, 0.001)
	assert_eq(MissionHudScript.banner_alpha(0.0), 0.0)

	var pair := _new_hud()
	var hud = pair["hud"]
	hud.set_damage_flash(1.0)
	assert_greater(hud.damage_flash_rect.color.a, 0.0)
	assert_less_equal(hud.damage_flash_rect.color.a, 0.2, "damage flash must stay restrained")
	hud.set_damage_flash(0.0)
	assert_eq(hud.damage_flash_rect.color.a, 0.0)
	(pair["host"] as Node).free()

	var mission = MissionScript.new()
	mission._build_hud()
	assert_false(mission._crosshair_label.visible)
	mission._hit_marker_timer = 0.2
	mission._update_feedback_fx(0.01)
	assert_eq(mission._crosshair_label.text, "X")
	assert_true(mission._crosshair_label.visible)
	mission._hit_marker_timer = 0.0
	mission._aiming = true
	mission._aim_blend = 1.0
	mission._update_feedback_fx(0.0)
	assert_false(mission._crosshair_label.visible, "ADS uses the real weapon sight picture, not a HUD dot")
	assert_eq(mission._crosshair_label.text, "")
	mission._reload_time = 2.0
	mission._reload_remaining = 0.5
	mission._update_feedback_fx(0.0)
	assert_false(mission._crosshair_label.visible, "reload must not draw a center dot")
	assert_eq(mission._crosshair_label.text, "")
	mission._reload_remaining = 0.0
	mission._player_state_by_peer[1] = "dead"
	mission._update_feedback_fx(0.0)
	assert_false(mission._crosshair_label.visible, "reticle should hide while downed/dead")

	mission._damage_flash = 1.0
	mission._update_feedback_fx(0.0)
	assert_greater(mission._damage_flash_rect.color.a, 0.0)
	assert_in_delta(mission._damage_flash_rect.color.a, MissionHudScript.DAMAGE_FLASH_ALPHA, 0.001)
	mission._show_banner("OBJECTIVE COMPLETE", MissionHudScript.COLOR_OLIVE)
	assert_eq(mission._banner_label.text, "OBJECTIVE COMPLETE")
	assert_eq(mission._banner_label.get_theme_color("font_color"), MissionHudScript.COLOR_OLIVE)
	assert_eq(mission._banner_label.modulate.a, 1.0)
	assert_in_delta(mission._banner_timer, MissionHudScript.BANNER_LIFETIME, 0.0001)
	mission._update_feedback_fx(2.2)
	assert_eq(mission._banner_label.text, "OBJECTIVE COMPLETE")
	assert_less(mission._banner_label.modulate.a, 1.0, "banner should fade out")
	mission._update_feedback_fx(0.5)
	assert_eq(mission._banner_label.text, "", "banner should clear when its timer expires")
	mission.free()


func test_transient_event_feed_dedupes_caps_fades_and_expires() -> void:
	var pair := _new_hud()
	var hud = pair["hud"]
	assert_false(hud.event_box.visible)
	hud.push_event("")
	hud.push_event("   ")
	assert_eq(hud.active_event_texts().size(), 0)

	hud.push_event("Hit German Infantry for 42.", MissionHudScript.COLOR_AMBER)
	assert_true(hud.event_box.visible)
	assert_eq(hud.active_event_texts(), ["Hit German Infantry for 42."])
	assert_true(hud.event_labels[0].visible)
	assert_eq(hud.event_labels[0].text, "Hit German Infantry for 42.")
	assert_eq(hud.event_labels[0].get_theme_color("font_color"), MissionHudScript.COLOR_AMBER)
	assert_eq(hud.event_labels[0].modulate.a, 1.0)

	hud.push_event("German Sergeant down.", MissionHudScript.COLOR_OLIVE)
	hud.push_event("Reloaded.", MissionHudScript.COLOR_MUTED)
	assert_eq(hud.active_event_texts().size(), MissionHudScript.MAX_EVENTS)
	assert_eq(hud.active_event_texts(), ["Reloaded.", "German Sergeant down.", "Hit German Infantry for 42."])
	assert_eq(hud.event_labels[0].text, "Reloaded.")
	assert_eq(hud.event_labels[2].text, "Hit German Infantry for 42.")

	hud.push_event("Miss.", MissionHudScript.COLOR_DIM)
	assert_eq(hud.active_event_texts().size(), MissionHudScript.MAX_EVENTS)
	assert_eq(hud.active_event_texts(), ["Miss.", "Reloaded.", "German Sergeant down."])
	assert_false(hud.active_event_texts().has("Hit German Infantry for 42."), "oldest event should be dropped")

	hud.tick_events(1.0)
	hud.push_event("Reloaded.", MissionHudScript.COLOR_MUTED)
	assert_eq(hud.active_event_texts().size(), MissionHudScript.MAX_EVENTS)
	assert_eq(hud.active_event_texts(), ["Miss.", "Reloaded.", "German Sergeant down."])
	var reloaded_count := 0
	for text_value in hud.active_event_texts():
		if text_value == "Reloaded.":
			reloaded_count += 1
	assert_eq(reloaded_count, 1, "duplicate text should refresh the existing entry")
	var refreshed_time := 0.0
	for entry in hud.event_entries:
		if str(entry.get("text", "")) == "Reloaded.":
			refreshed_time = float(entry.get("time_left", 0.0))
	assert_in_delta(refreshed_time, MissionHudScript.EVENT_LIFETIME, 0.0001)
	(pair["host"] as Node).free()

	var fade_pair := _new_hud()
	var fade_hud = fade_pair["hud"]
	fade_hud.push_event("Fade me")
	assert_eq(fade_hud.event_labels[0].modulate.a, 1.0)
	fade_hud.tick_events(2.5)
	assert_true(fade_hud.event_labels[0].visible)
	assert_less(fade_hud.event_labels[0].modulate.a, 1.0, "expiring events should fade")
	assert_greater(fade_hud.event_labels[0].modulate.a, 0.0)
	fade_hud.tick_events(0.6)
	assert_eq(fade_hud.active_event_texts().size(), 0)
	assert_false(fade_hud.event_box.visible)
	for label in fade_hud.event_labels:
		assert_false(label.visible)
	fade_hud.tick_events(0.1)
	(fade_pair["host"] as Node).free()

	var mission = MissionScript.new()
	mission._build_hud()
	mission._notify_feedback("Reloaded.")
	assert_eq(mission._hit_feedback, "Reloaded.")
	assert_eq(mission._hud.active_event_texts(), ["Reloaded."])
	mission._notify_feedback("Reloaded.")
	assert_eq(mission._hud.active_event_texts().size(), 1)
	mission._update_feedback_fx(3.1)
	assert_eq(mission._hud.active_event_texts().size(), 0)
	mission._weapon_name = "M1 Garand"
	mission._ammo_in_mag = 8
	mission._magazine_size = 8
	mission._reload_remaining = 0.0
	mission._start_reload()
	assert_eq(mission._hit_feedback, "Magazine full.")
	assert_true(mission._hud.active_event_texts().has("Magazine full."))
	mission._ammo_in_mag = 1
	mission._start_reload()
	assert_greater(mission._reload_remaining, 0.0)
	assert_eq(mission._hit_feedback, "Reloading...")
	assert_true(mission._hud.active_event_texts().has("Reloading..."))
	mission.free()


func test_waypoint_plan_markers_filtering_and_labels() -> void:
	var base := _base_objectives()
	var plan := MissionHudScript.marker_plan(base, 0, false)
	assert_true(bool((plan["obj_0"] as Dictionary)["show"]))
	assert_false(bool((plan["obj_1"] as Dictionary)["show"]))
	assert_false(bool((plan["obj_2"] as Dictionary)["show"]))
	assert_eq(str((plan["obj_0"] as Dictionary)["text"]), "OBJ 1")
	assert_false(bool((plan["extract"] as Dictionary)["show"]), "extraction marker must stay hidden until the extract stage")
	assert_eq(str((plan["extract"] as Dictionary)["text"]), "EXTRACT")
	assert_eq((plan["extract"] as Dictionary)["color"], MissionHudScript.COLOR_AMBER)
	for key in plan.keys():
		assert_false(str((plan[key] as Dictionary)["text"]).contains("NEXT OBJ"))
		assert_false(str((plan[key] as Dictionary)["text"]).contains("✓"))

	var second := [
		{"kind": "capture", "description": "Capture the objective", "completed": true},
		{"kind": "eliminate", "description": "Eliminate enemy leaders", "completed": false},
		{"kind": "extract", "description": "Reach extraction", "completed": false},
	]
	plan = MissionHudScript.marker_plan(second, 1, false)
	assert_false(bool((plan["obj_0"] as Dictionary)["show"]))
	assert_true(bool((plan["obj_1"] as Dictionary)["show"]))
	assert_false(bool((plan["obj_2"] as Dictionary)["show"]))
	assert_false(bool((plan["extract"] as Dictionary)["show"]), "locked extraction stays hidden while another objective is active")
	plan = MissionHudScript.marker_plan(second, 1, true)
	assert_false(bool((plan["obj_0"] as Dictionary)["show"]))
	assert_true(bool((plan["obj_1"] as Dictionary)["show"]))
	assert_false(bool((plan["obj_2"] as Dictionary)["show"]))
	assert_true(bool((plan["extract"] as Dictionary)["show"]))
	assert_eq((plan["extract"] as Dictionary)["color"], MissionHudScript.COLOR_OLIVE)
	assert_eq(str((plan["obj_1"] as Dictionary)["text"]), "OBJ 2")

	var extract_active := [
		{"kind": "capture", "description": "Capture the objective", "completed": true},
		{"kind": "eliminate", "description": "Eliminate enemy leaders", "completed": true},
		{"kind": "extract", "description": "Reach extraction", "completed": false},
	]
	plan = MissionHudScript.marker_plan(extract_active, 2, false)
	assert_false(bool((plan["obj_2"] as Dictionary)["show"]), "active extract objective must not duplicate the extraction marker")
	assert_true(bool((plan["extract"] as Dictionary)["show"]))
	assert_eq((plan["extract"] as Dictionary)["color"], MissionHudScript.COLOR_AMBER)
	plan = MissionHudScript.marker_plan(extract_active, 2, true)
	assert_false(bool((plan["obj_2"] as Dictionary)["show"]))
	assert_eq((plan["extract"] as Dictionary)["color"], MissionHudScript.COLOR_OLIVE)

	# Completed objectives must not show even if stale as next objective.
	plan = MissionHudScript.marker_plan(second, 0, false)
	assert_false(bool((plan["obj_0"] as Dictionary)["show"]))
	assert_false(bool((plan["extract"] as Dictionary)["show"]))

	assert_eq(MissionHudScript.format_waypoint("OBJ 2", 42.4, "ahead"), "OBJ 2 · 42m ahead")
	assert_eq(MissionHudScript.format_waypoint("EXTRACT LOCKED", 10.0, ""), "EXTRACT LOCKED · 10m")
	assert_eq(MissionHudScript.format_waypoint("EXTRACT", -4.0, "left"), "EXTRACT · 0m left")

	var old_objectives: Array[ObjectiveData] = GameState.objectives
	var old_roster: Array[MercenaryData] = GameState.roster
	var old_started := GameState.mission_started
	var old_selected := GameState.selected_merc_uuid
	var hud_objectives: Array[ObjectiveData] = _objectives(
		["capture", "eliminate", "extract"],
		["Capture the objective", "Eliminate enemy leaders", "Reach extraction"],
		[true, false, false]
	)
	var empty_roster: Array[MercenaryData] = []
	GameState.objectives = hud_objectives
	GameState.roster = empty_roster
	GameState.selected_merc_uuid = ""
	GameState.mission_started = true

	var mission = MissionScript.new()
	mission._build_hud()
	var positions := [Vector3(10.0, 0.0, 0.0), Vector3(-10.0, 0.0, 0.0), Vector3(20.0, 0.0, 0.0)]
	for i in range(3):
		var marker := Node3D.new()
		marker.position = positions[i]
		mission.add_child(marker)
		mission._objective_markers.append(marker)
	var extraction := Area3D.new()
	extraction.position = Vector3(40.0, 0.0, 0.0)
	mission.add_child(extraction)
	mission._extraction_area = extraction
	var player := CharacterBody3D.new()
	player.position = Vector3.ZERO
	mission.add_child(player)
	mission._player = player

	mission._update_waypoint()
	assert_true(mission._waypoint_labels.has("obj_0"))
	assert_true(mission._waypoint_labels.has("obj_1"))
	assert_true(mission._waypoint_labels.has("obj_2"))
	assert_true(mission._waypoint_labels.has("extract"))
	var label0 := mission._waypoint_labels["obj_0"] as Label
	var label1 := mission._waypoint_labels["obj_1"] as Label
	var label2 := mission._waypoint_labels["obj_2"] as Label
	var extract_label := mission._waypoint_labels["extract"] as Label
	assert_false(label0.visible, "completed objective marker should be hidden")
	assert_true(label1.visible, "active objective marker should be visible")
	assert_false(label2.visible, "inactive objective marker should be hidden")
	assert_false(extract_label.visible, "extraction marker should stay hidden before the extract stage")
	var visible_markers := 0
	for key in mission._waypoint_labels.keys():
		var marker_label := mission._waypoint_labels[key] as Label
		if marker_label.visible:
			visible_markers += 1
	assert_eq(visible_markers, 1, "only the active objective marker may be visible before extraction")
	assert_eq(label1.text, "OBJ 2")
	assert_eq(extract_label.text, "EXTRACT")
	assert_eq(label1.get_theme_font_size("font_size"), MissionHudScript.MARKER_FONT_SIZE)
	assert_less_equal(label1.get_theme_font_size("font_size"), 14)
	assert_eq(label1.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_true(mission._hud_waypoint.text.contains("OBJ 2"))
	assert_true(mission._hud_waypoint.text.contains("10m"))
	assert_false(mission._hud_waypoint.text.to_lower().contains("next obj"))

	hud_objectives[1].mark_completed("hud_test_merc")
	mission._update_waypoint()
	assert_false(label1.visible)
	assert_false(label2.visible, "extract objective marker must not duplicate the extraction marker")
	assert_true(extract_label.visible, "extraction marker should appear once extraction is the active stage")
	assert_true(mission._hud_waypoint.text.contains("EXTRACT"))
	assert_true(mission._hud_waypoint.text.contains("40m"), "waypoint distance should use the real extraction pad position")
	visible_markers = 0
	for key in mission._waypoint_labels.keys():
		var marker_label := mission._waypoint_labels[key] as Label
		if marker_label.visible:
			visible_markers += 1
	assert_eq(visible_markers, 1, "only the extraction marker should be visible during extraction")

	hud_objectives[2].mark_completed("hud_test_merc")
	mission._update_waypoint()
	assert_false(extract_label.visible, "all objectives complete with no extract-ready roster hides the marker")

	var marker_merc := MercenaryData.new("hud_marker_merc")
	var marker_roster: Array[MercenaryData] = [marker_merc]
	GameState.roster = marker_roster
	GameState.selected_merc_uuid = marker_merc.merc_uuid
	for obj in hud_objectives:
		obj.completed_mercs.clear()
		obj.mark_completed(marker_merc.merc_uuid)
	assert_true(GameState.can_extract())
	mission._update_waypoint()
	assert_true(extract_label.visible)
	assert_eq(extract_label.get_theme_color("font_color"), MissionHudScript.COLOR_OLIVE)
	assert_true(mission._hud_waypoint.text.contains("EXTRACT"))
	assert_true(mission._hud_waypoint.text.contains("40m"))

	mission.free()
	GameState.objectives = old_objectives
	GameState.roster = old_roster
	GameState.selected_merc_uuid = old_selected
	GameState.mission_started = old_started


func test_mission_hud_visibility_briefing_pause_and_h_key_toggle() -> void:
	var mission = MissionScript.new()
	mission._build_hud()
	var layer := mission.get_node_or_null("HudLayer") as CanvasLayer
	assert_is_not_null(layer)
	if layer != null:
		assert_eq(layer.layer, MissionHudScript.LAYER)
		assert_is_not_null(layer.get_node_or_null("HudRoot"))
	assert_false(mission._hud.is_hidden())
	var controls: Array[Control] = []
	_collect_controls(mission, controls)
	assert_greater(controls.size(), 20)
	for control in controls:
		assert_eq(control.mouse_filter, Control.MOUSE_FILTER_IGNORE)

	mission._briefing_active = true
	mission._sync_hud_visibility()
	assert_true(mission._hud.is_hidden(), "HUD should hide during briefing")
	mission._briefing_active = false
	mission._sync_hud_visibility()
	assert_false(mission._hud.is_hidden())

	mission._pause_active = true
	mission._sync_hud_visibility()
	assert_true(mission._hud.is_hidden(), "HUD should hide during pause")
	mission._pause_active = false
	mission._sync_hud_visibility()
	assert_false(mission._hud.is_hidden())

	var before_capture := mission._gameplay_mouse_active()
	var toggle := InputEventKey.new()
	toggle.keycode = KEY_H
	toggle.pressed = true
	mission._input(toggle)
	assert_true(mission._hud_hidden_by_player)
	assert_true(mission._hud.is_hidden(), "H toggles full HUD for inspection")
	assert_eq(mission._gameplay_mouse_active(), before_capture, "H must not change mouse capture")
	mission._input(toggle)
	assert_false(mission._hud_hidden_by_player)
	assert_false(mission._hud.is_hidden())

	mission._hud_hidden_by_player = true
	mission._sync_hud_visibility()
	mission._briefing_active = true
	mission._sync_hud_visibility()
	mission._briefing_active = false
	mission._sync_hud_visibility()
	assert_true(mission._hud.is_hidden(), "briefing must not override the player's H toggle off")
	mission._hud_hidden_by_player = false
	mission._sync_hud_visibility()
	assert_false(mission._hud.is_hidden())
	mission.free()


func test_mission_refresh_hud_covers_objective_vitals_weapon_and_prompts() -> void:
	var old_objectives: Array[ObjectiveData] = GameState.objectives
	var old_roster: Array[MercenaryData] = GameState.roster
	var old_started := GameState.mission_started
	var old_selected := GameState.selected_merc_uuid
	var old_contract := GameState.active_contract
	var old_hp := GameState.mission_hp
	var old_max_hp := GameState.mission_max_hp
	var old_dead := GameState.mission_dead

	var merc := MercenaryData.new("hud_merc_1")
	var roster: Array[MercenaryData] = [merc]
	var hud_objectives: Array[ObjectiveData] = _objectives(
		["capture", "eliminate", "extract"],
		["Capture the objective", "Eliminate enemy leaders", "Reach extraction"],
		[false, false, false]
	)
	GameState.roster = roster
	GameState.objectives = hud_objectives
	GameState.selected_merc_uuid = merc.merc_uuid
	GameState.mission_started = true
	GameState.mission_hp = 72
	GameState.mission_max_hp = 100
	GameState.mission_dead = false
	GameState.active_contract = ContractData.new("hud_contract", "wwii", false)

	var mission = MissionScript.new()
	mission._weapon_name = "M1 Garand"
	mission._ammo_in_mag = 2
	mission._magazine_size = 8
	mission._reload_time = 1.5
	mission._reload_remaining = 0.0
	mission._build_hud()
	mission._refresh_hud()

	assert_eq(mission._hud.objective_heading.text, "OBJ 1/3")
	assert_eq(mission._hud.objective_label.text, "Capture the objective")
	assert_eq(mission._hud_status.text, "Capture the objective")
	assert_true(mission._hud.objective_box.visible)
	assert_eq(mission._hud.hp_value_label.text, "72")
	assert_eq(mission._hud.hp_max_label.text, "/ 100")
	assert_in_delta(mission._hud.health_bar.value, 72.0, 0.01)
	assert_false(mission._hud.vitals_status_label.visible)
	assert_eq(mission._hud.teammate_container.visible, false, "solo play must not show teammate rows")
	assert_eq(mission._hud.weapon_name_label.text, "M1 Garand")
	assert_eq(mission._hud.ammo_label.text, "2 / 8")
	assert_eq(mission._hud.ammo_state_label.text, "LOW AMMO")
	assert_true(mission._hud.ammo_state_label.visible)
	assert_false(mission._hud.prompt_root.visible)
	assert_eq(mission._hud_prompt.text, "")

	mission._near_extraction = true
	mission._refresh_hud()
	assert_true(mission._hud.prompt_root.visible)
	assert_true(mission._hud.prompt_row.visible)
	assert_false(mission._hud.prompt_key_panel.visible)
	assert_eq(mission._hud_prompt.text, "Extraction locked - complete all objectives")

	mission._near_extraction = false
	for obj in hud_objectives:
		obj.mark_completed(merc.merc_uuid)
	assert_true(GameState.can_extract())
	mission._refresh_hud()
	assert_eq(mission._hud.objective_heading.text, "EXTRACT")
	assert_eq(mission._hud.objective_label.text, "Extraction ready - reach the beacon")
	assert_eq(mission._hud.objective_detail.text, "3/3")
	assert_eq(mission._hud_prompt.text, "All objectives complete - reach the extraction beacon")
	assert_false(mission._hud.prompt_key_panel.visible)
	assert_eq(mission._hud_prompt.get_theme_color("font_color"), MissionHudScript.COLOR_OLIVE)

	# Eliminate prompt and remaining count.
	var eliminate_objectives: Array[ObjectiveData] = _objectives(
		["capture", "eliminate", "extract"],
		["Capture the objective", "Eliminate enemy leaders", "Reach extraction"],
		[true, false, false]
	)
	GameState.objectives = eliminate_objectives
	mission._near_objective_index = 1
	mission._objective_progress_index = -1
	mission._objective_progress_target = 0.0
	mission._enemies = _enemies([true, false])
	mission._refresh_hud()
	assert_eq(mission._hud.objective_heading.text, "OBJ 2/3")
	assert_eq(mission._hud.objective_detail.text, "1 HOSTILE LEFT")
	assert_true(mission._hud.objective_detail.visible)
	assert_eq(mission._hud_prompt.text, "Eliminate all enemies first (1 left)")
	assert_true(mission._hud.prompt_root.visible)
	assert_false(mission._hud.prompt_key_panel.visible)
	mission._enemies = _enemies([false])
	mission._refresh_hud()
	assert_eq(mission._hud_prompt.text, "Confirm objective: Eliminate enemy leaders")
	assert_true(mission._hud.prompt_key_panel.visible)
	assert_eq(mission._hud.prompt_key_label.text, "E")

	# Hold-E progress prompt.
	GameState.objectives = hud_objectives
	hud_objectives[0].completed_mercs.clear()
	hud_objectives[1].completed_mercs.clear()
	hud_objectives[2].completed_mercs.clear()
	mission._near_objective_index = 0
	mission._objective_progress_index = 0
	mission._objective_progress_target = 3.0
	mission._objective_progress = 1.5
	mission._refresh_hud()
	assert_eq(mission._hud_prompt.text, "Securing: Capture the objective (50%)")
	assert_true(mission._hud.prompt_key_panel.visible)

	# Co-op downed/teammate state and KIA state.
	mission._near_objective_index = -1
	mission._objective_progress_index = -1
	mission._player_hp_by_peer = {1: 0, 2: 55}
	mission._player_state_by_peer = {1: "downed", 2: "alive"}
	mission._player_bleedout_by_peer = {1: 17.0, 2: 0.0}
	mission._refresh_hud()
	assert_eq(mission._hud.hp_value_label.text, "0")
	assert_eq(mission._hud.hp_max_label.text, "/ 100")
	assert_eq(mission._hud.vitals_status_label.text, "DOWNED")
	assert_true(mission._hud.vitals_status_label.visible)
	assert_eq(mission._hud_prompt.text, "DOWNED - wait for revive (17s)")
	assert_false(mission._hud.prompt_key_panel.visible)
	assert_true(mission._hud.teammate_container.visible)
	assert_true(mission._hud.teammate_rows[0].visible)
	assert_true(mission._hud.teammate_rows[0].text.contains("55 HP"))
	assert_false(mission._hud.teammate_rows[0].text.contains("DOWNED"))

	mission._player_state_by_peer = {1: "dead", 2: "alive"}
	mission._player_bleedout_by_peer = {1: 0.0, 2: 0.0}
	mission._refresh_hud()
	assert_eq(mission._hud.vitals_status_label.text, "KIA")
	assert_eq(mission._hud_prompt.text, "KIA - waiting for mission end...")
	assert_false(mission._hud.prompt_key_panel.visible)

	mission.free()
	GameState.objectives = old_objectives
	GameState.roster = old_roster
	GameState.selected_merc_uuid = old_selected
	GameState.mission_started = old_started
	GameState.mission_hp = old_hp
	GameState.mission_max_hp = old_max_hp
	GameState.mission_dead = old_dead
	GameState.active_contract = old_contract


func test_marker_clamp_avoids_corner_hud_clusters_at_supported_resolutions() -> void:
	for viewport in [Vector2(1280.0, 720.0), Vector2(1920.0, 1080.0)]:
		var top_left := MissionHudScript.clamp_marker_position(Vector2(-500.0, -500.0), viewport)
		assert_greater_equal(top_left.x, MissionHudScript.MARKER_WIDTH * 0.5)
		assert_greater_equal(top_left.y, MissionHudScript.MARKER_SAFE_TOP + 12.0, "marker must clear the top HUD band")
		assert_less_equal(top_left.x, viewport.x - MissionHudScript.MARKER_WIDTH * 0.5)
		assert_less_equal(top_left.y, viewport.y - MissionHudScript.MARKER_SAFE_BOTTOM - 12.0, "marker must clear the bottom HUD band")
		var bottom_right := MissionHudScript.clamp_marker_position(viewport + Vector2(500.0, 500.0), viewport)
		assert_less_equal(bottom_right.x, viewport.x - MissionHudScript.MARKER_WIDTH * 0.5 - MissionHudScript.MARKER_EDGE_PAD + 0.001)
		assert_less_equal(bottom_right.y, viewport.y - MissionHudScript.MARKER_SAFE_BOTTOM - 12.0 + 0.001)
		# The reserved bottom band keeps markers above the vitals/weapon clusters
		# (which live within ~130 px of the bottom edge, including LOW HEALTH).
		assert_less(bottom_right.y, viewport.y - 130.0, "markers must not overlap bottom-left vitals or bottom-right weapon readout")
		var behind := MissionHudScript.clamp_marker_position(Vector2(viewport.x * 0.5, viewport.y + 10.0), viewport)
		assert_less(behind.y, viewport.y - 130.0, "behind-camera markers sit above the bottom HUD clusters")
		var centered := Vector2(viewport.x * 0.5, viewport.y * 0.5)
		assert_eq(MissionHudScript.clamp_marker_position(centered, viewport), centered, "on-screen markers are not moved")
		assert_eq(MissionHudScript.clamp_marker_position(centered, Vector2.ZERO), centered)


func test_varied_objective_kinds_optional_tracker_prompts_and_side_marker() -> void:
	var objectives: Array = [
		{"kind": "clear", "description": "Clear checkpoint", "completed": false, "gate_remaining": 3},
		{"kind": "retrieve", "description": "Optional intel", "completed": false, "optional": true},
		{"kind": "destroy", "description": "Sabotage cache", "completed": false},
		{"kind": "defend", "description": "Hold observation post", "completed": false},
		{"kind": "recon", "description": "Signal report", "completed": false},
		{"kind": "capture", "description": "Seize square", "completed": false},
		{"kind": "extract", "description": "Extract", "completed": false},
	]
	var status := MissionHudScript.objective_status(objectives, 0, false)
	assert_eq(str(status["heading"]), "OBJ 1/7")
	assert_eq(str(status["detail"]), "3 HOSTILES LEFT")
	assert_eq(status["accent"], MissionHudScript.COLOR_AMBER)
	objectives[0]["completed"] = true
	status = MissionHudScript.objective_status(objectives, 0, false)
	assert_eq(str(status["heading"]), "OBJ 3/7", "optional side objective should not become the active required objective")
	assert_true(str(status["detail"]).contains("1 COMPLETE"))
	assert_true(str(status["text"]).contains("Sabotage cache"))
	var plan := MissionHudScript.marker_plan(objectives, 2, false)
	assert_true(bool((plan["obj_2"] as Dictionary)["show"]))
	assert_eq(str((plan["obj_2"] as Dictionary)["text"]), "OBJ 3")
	assert_false(bool((plan["obj_0"] as Dictionary)["show"]))
	assert_true(bool((plan["obj_1"] as Dictionary)["show"]), "optional side objective should show a side marker")
	assert_eq(str((plan["obj_1"] as Dictionary)["text"]), "SIDE")
	var clear_prompt := MissionHudScript.format_prompt({
		"near_objective": true, "objective_kind": "clear", "objective_description": "Clear checkpoint",
		"objective_gate_remaining": 3,
	})
	assert_eq(str(clear_prompt["text"]), "Clear the objective area first (3 left)")
	var secure_prompt := MissionHudScript.format_prompt({
		"near_objective": true, "objective_kind": "secure", "objective_description": "Secure farmhouse",
		"objective_gate_remaining": 2,
	})
	assert_eq(str(secure_prompt["text"]), "Clear the area defenders first (2 left)")
	var destroy_prompt := MissionHudScript.format_prompt({
		"near_objective": true, "objective_kind": "destroy", "objective_description": "Sabotage cache",
	})
	assert_eq(str(destroy_prompt["text"]), "Hold to plant charge on: Sabotage cache")
	var destroy_holding := MissionHudScript.format_prompt({
		"near_objective": true, "objective_kind": "destroy", "objective_description": "Sabotage cache",
		"holding_objective": true, "hold_percent": 35,
	})
	assert_eq(str(destroy_holding["text"]), "Planting charge: Sabotage cache (35%)")
	var recon_prompt := MissionHudScript.format_prompt({
		"near_objective": true, "objective_kind": "recon", "objective_description": "Signal report",
	})
	assert_eq(str(recon_prompt["text"]), "Hold to signal from: Signal report")
	var retrieve_prompt := MissionHudScript.format_prompt({
		"near_objective": true, "objective_kind": "retrieve", "objective_description": "Recover intel",
	})
	assert_eq(str(retrieve_prompt["text"]), "Hold to recover: Recover intel")
	var defend_prompt := MissionHudScript.format_prompt({
		"near_objective": true, "objective_kind": "defend", "objective_description": "Hold observation post",
		"defend_progress": 0.0, "defend_duration": 8.0,
	})
	assert_eq(str(defend_prompt["text"]), "Hold the position for 8s")
	var defend_holding := MissionHudScript.format_prompt({
		"near_objective": true, "objective_kind": "defend", "objective_description": "Hold observation post",
		"defend_progress": 3.0, "defend_duration": 8.0,
	})
	assert_eq(str(defend_holding["text"]), "Holding position: 3s / 8s")
	# Optional objective still incomplete when all required objectives are done.
	var entries: Array = [
		{"kind": "clear", "description": "Clear", "completed": true},
		{"kind": "retrieve", "description": "Optional intel", "completed": false, "optional": true},
		{"kind": "extract", "description": "Extract", "completed": true},
	]
	status = MissionHudScript.objective_status(entries, 0, true)
	assert_eq(str(status["heading"]), "EXTRACT")
	assert_true(str(status["detail"]).contains("2/2"))
	assert_true(str(status["detail"]).contains("1 SIDE"))


func test_extraction_marker_uses_pad_world_position() -> void:
	var mission = MissionScript.new()
	var marker := Node3D.new()
	marker.name = "ExtractionMarker"
	marker.position = Vector3(12.0, 2.0, -8.0)
	mission.add_child(marker)
	mission._extraction_marker = marker
	assert_eq(mission._extraction_world_position(), Vector3(12.0, 2.0, -8.0))
	mission._extraction_marker = null
	var fallback := Area3D.new()
	fallback.position = Vector3(-4.0, 0.0, 6.0)
	mission.add_child(fallback)
	mission._extraction_area = fallback
	assert_eq(mission._extraction_world_position(), Vector3(-4.0, 0.0, 6.0))
	mission.free()
