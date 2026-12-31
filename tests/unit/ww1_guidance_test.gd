extends "res://tests/framework/test_case.gd"

## Headless deterministic tests for the pure WW1 mission guidance rules:
## assault/defense objective sequencing, briefing copy, distance formatting
## and screen-space objective pointer layout.

const Guidance = preload("res://game/src/rules/ww1_guidance_rules.gd")


func test_assault_objective_order_and_completion() -> void:
	assert_eq(Guidance.assault_active_index([false, false, false, false, false]), 0)
	assert_eq(Guidance.assault_active_index([true, false, false, false, false]), 1)
	assert_eq(Guidance.assault_active_index([true, true, false, true, false]), 2)
	assert_eq(Guidance.assault_active_index([true, true, true, true, false]), 4)
	assert_eq(Guidance.assault_active_index([true, true, true, true, true]), -1)
	assert_eq(Guidance.assault_active_index([]), -1)
	# Non-sequential completion still advances to the first incomplete step.
	assert_eq(Guidance.assault_active_index([false, true, true, true, true]), 0)


func test_defense_objective_priority_threat_and_loss() -> void:
	assert_eq(Guidance.defense_active_index([false, false, false], [false, false, false]), 0)
	assert_eq(Guidance.defense_active_index([false, true, false], [false, false, false]), 1)
	assert_eq(Guidance.defense_active_index([false, true, true], [false, false, false]), 1)
	assert_eq(Guidance.defense_active_index([false, false, false], [true, false, false]), 1)
	assert_eq(Guidance.defense_active_index([true, false, false], [true, false, false]), 1, "lost points are never guidance targets")
	assert_eq(Guidance.defense_active_index([false, false, false], [true, true, false]), 2)
	assert_eq(Guidance.defense_active_index([false, false, false], [true, true, true]), -1)
	assert_eq(Guidance.defense_active_index([], []), -1)


func test_route_steps_and_briefing_copy_are_mission_specific() -> void:
	var assault: Array = Guidance.route_steps("assault")
	assert_eq(assault.size(), 6)
	assert_true(str(assault[0]).contains("rear staging"))
	assert_true(str(assault[1]).contains("Fire Bay II"))
	assert_true(str(assault[2]).contains("Traverse"))
	assert_true(str(assault[3]).contains("Fire Bay I") and str(assault[3]).contains("Dugout"))
	assert_true(str(assault[4]).contains("Strongpoint"))
	assert_true(str(assault[5]).contains("counterattack") and str(assault[5]).contains("extraction"))
	assert_eq(str(assault[0]).substr(0, 2), "1 ", "route steps are numbered in order")
	assert_eq(str(assault[5]).substr(0, 2), "6 ")
	assault[0] = "mutated"
	assert_eq(str((Guidance.route_steps("assault") as Array)[0]), str(Guidance.ASSAULT_STEPS[0]), "route steps are defensively copied")
	var defense: Array = Guidance.route_steps("defense")
	assert_eq(defense.size(), 4)
	assert_true(str(defense[0]).contains("rear staging"))
	assert_true(str(defense[1]).contains("Fire Bay I") and str(defense[1]).contains("Strongpoint"))
	assert_true(str(defense[2]).contains("probes") and str(defense[2]).contains("counterattack"))
	assert_true(str(defense[3]).contains("relief") and str(defense[3]).contains("extraction"))
	var assault_summary: String = Guidance.briefing_summary("assault")
	assert_true(assault_summary.contains("brass beacon"))
	assert_true(assault_summary.contains("HOLD F"))
	assert_true(assault_summary.contains("extraction"))
	assert_true(assault_summary.contains("Fire Bay") == false, "summary stays concise; route text carries the sequence")
	var defense_summary: String = Guidance.briefing_summary("defense")
	assert_true(defense_summary.contains("Hold Fire Bay I"))
	assert_true(defense_summary.contains("relief"))
	assert_true(defense_summary.contains("extraction"))
	assert_true(defense_summary.contains("red") or defense_summary.contains("threatened"))
	assert_eq(Guidance.briefing_route_text("assault"), "\n".join(Guidance.route_steps("assault")))
	assert_eq(Guidance.briefing_route_text("defense"), "\n".join(Guidance.route_steps("defense")))
	var controls: String = Guidance.briefing_controls_text()
	for token in ["WASD", "Shift", "LMB", "RMB", "R reload", "F interact", "Q/E lean", "Esc"]:
		assert_true(controls.contains(token), "controls text should mention %s" % token)


func test_distance_formatter() -> void:
	assert_eq(Guidance.format_distance(0.0), "0 m")
	assert_eq(Guidance.format_distance(23.4), "23 m")
	assert_eq(Guidance.format_distance(23.6), "24 m")
	assert_eq(Guidance.format_distance(-5.0), "0 m")


func test_zone_membership_and_nml_corridor() -> void:
	assert_false(Guidance.in_zone(0.0, 0.0, 10.0, 0.0, 5.0))
	assert_true(Guidance.in_zone(10.0, 0.0, 10.0, 0.0, 5.0))
	assert_true(Guidance.in_zone(13.0, 4.0, 10.0, 0.0, 5.0))
	assert_true(Guidance.in_zone(15.0, 0.0, 10.0, 0.0, 5.0), "zone boundary is inclusive")
	assert_false(Guidance.in_zone(15.01, 0.0, 10.0, 0.0, 5.0))
	assert_false(Guidance.in_zone(0.0, 0.0, 0.0, 0.0, -1.0))
	# No Man's Land corridor between own (+z) and enemy (-z) front lines.
	assert_false(Guidance.in_corridor(0.0, 90.0, 0.0, 90.0, 0.0, -90.0, 6.0))
	assert_false(Guidance.in_corridor(0.0, 86.0, 0.0, 90.0, 0.0, -90.0, 6.0))
	assert_true(Guidance.in_corridor(0.0, 80.0, 0.0, 90.0, 0.0, -90.0, 6.0))
	assert_true(Guidance.in_corridor(0.0, 0.0, 0.0, 90.0, 0.0, -90.0, 6.0))
	assert_false(Guidance.in_corridor(0.0, -86.0, 0.0, 90.0, 0.0, -90.0, 6.0))
	assert_false(Guidance.in_corridor(0.0, 90.0, 5.0, 90.0, 5.0, 90.0, 6.0), "degenerate corridor is false")
	assert_true(Guidance.in_corridor(0.0, 0.0, 0.0, 90.0, 0.0, -90.0, 8.0, 22.0))
	assert_false(Guidance.in_corridor(0.0, -75.0, 0.0, 90.0, 0.0, -90.0, 8.0, 22.0), "near enemy trench is not open NML")


func test_pointer_layout_on_screen_and_edges() -> void:
	var view: Vector2 = Vector2(1920.0, 1080.0)
	var safe: Rect2 = Rect2(436.0, 224.0, 1414.0, 666.0)
	var center: Vector2 = Vector2(960.0, 540.0)
	var on_front: Dictionary = Guidance.pointer_layout(view, safe, Vector3(0.0, 0.0, -10.0), true, center)
	assert_eq(str(on_front["mode"]), "onscreen")
	assert_eq(on_front["pos"] as Vector2, center)
	assert_in_delta((on_front["dir"] as Vector2).x, 1.0, 1e-6, "zero lateral/vertical direction falls back to right")
	var on_dir: Dictionary = Guidance.pointer_layout(view, safe, Vector3(5.0, -1.0, -5.0), true, Vector2(1200.0, 600.0))
	assert_eq(str(on_dir["mode"]), "onscreen")
	assert_in_delta((on_dir["dir"] as Vector2).x, 5.0 / sqrt(26.0), 1e-6)
	assert_in_delta((on_dir["dir"] as Vector2).y, 1.0 / sqrt(26.0), 1e-6)
	var left_edge: Dictionary = Guidance.pointer_layout(view, safe, Vector3(-10.0, 0.0, -10.0), true, Vector2(50.0, 540.0))
	assert_eq(str(left_edge["mode"]), "edge")
	var lpos: Vector2 = left_edge["pos"] as Vector2
	assert_in_delta(lpos.x, safe.position.x, 0.01)
	assert_in_delta(lpos.y, safe.get_center().y, 0.01)
	assert_in_delta((left_edge["dir"] as Vector2).x, -1.0, 1e-6)
	var right_edge: Dictionary = Guidance.pointer_layout(view, safe, Vector3(10.0, 0.0, -10.0), true, Vector2(1910.0, 540.0))
	assert_in_delta((right_edge["pos"] as Vector2).x, safe.position.x + safe.size.x, 0.01)
	assert_in_delta((right_edge["dir"] as Vector2).x, 1.0, 1e-6)
	var top_edge: Dictionary = Guidance.pointer_layout(view, safe, Vector3(0.0, 5.0, -5.0), true, Vector2(960.0, 20.0))
	assert_in_delta((top_edge["pos"] as Vector2).y, safe.position.y, 0.01)
	assert_in_delta((top_edge["dir"] as Vector2).y, -1.0, 1e-6)
	var behind: Dictionary = Guidance.pointer_layout(view, safe, Vector3(0.0, 0.0, 10.0), false, Vector2(960.0, 540.0))
	assert_eq(str(behind["mode"]), "edge")
	assert_in_delta((behind["dir"] as Vector2).x, 1.0, 1e-6)
	assert_in_delta((behind["pos"] as Vector2).x, safe.position.x + safe.size.x, 0.01)
	var behind_left: Dictionary = Guidance.pointer_layout(view, safe, Vector3(-3.0, 0.0, 10.0), false, Vector2(900.0, 540.0))
	assert_in_delta((behind_left["dir"] as Vector2).x, -1.0, 1e-6)
	assert_in_delta((behind_left["pos"] as Vector2).x, safe.position.x, 0.01)
	for res_v in [Vector2(1920.0, 1080.0), Vector2(1600.0, 900.0), Vector2(1280.0, 720.0)]:
		var vs: Vector2 = res_v as Vector2
		var sr: Rect2 = Rect2(436.0, 224.0, maxf(240.0, vs.x - 436.0 - 70.0), maxf(180.0, vs.y - 224.0 - 190.0))
		for local_v in [Vector3(-9.0, -3.0, -2.0), Vector3(9.0, 3.0, 2.0), Vector3(0.0, 0.0, 5.0)]:
			var loc: Vector3 = local_v as Vector3
			var lay: Dictionary = Guidance.pointer_layout(vs, sr, loc, loc.z < 0.0, vs * 0.5)
			var p: Vector2 = lay["pos"] as Vector2
			assert_true(p.x >= sr.position.x - 0.01 and p.x <= sr.position.x + sr.size.x + 0.01, "pointer x stays in safe rect at %s" % str(vs))
			assert_true(p.y >= sr.position.y - 0.01 and p.y <= sr.position.y + sr.size.y + 0.01, "pointer y stays in safe rect at %s" % str(vs))
