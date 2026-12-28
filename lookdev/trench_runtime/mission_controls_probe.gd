extends SceneTree

## Deterministic runtime probe for playtest control fixes: mouse look sign
## (hardware pixels + virtual input), stamina budget/HUD scale, grounded jump
## apex/edge/hold/aim/crouch/trench-wall gating, terrain/kit step-up over low
## props and blocking by large props. Writes a JSON report.
## Usage:
##   godot --headless --path . --script res://lookdev/trench_runtime/mission_controls_probe.gd -- --out=<json>

const SCENE_PATH := "res://game/src/ui/trench_mission.tscn"
const FRAME_DT := 1.0 / 60.0

var _out_path: String = ""
var _report: Dictionary = {"schema": "janus-ww1-controls-probe-v1", "ok": true, "errors": [], "cases": {}}


func _initialize() -> void:
	for raw in OS.get_cmdline_user_args():
		var s: String = String(raw)
		if s.begins_with("--out="):
			_out_path = s.substr(6)
	_run.call_deferred()


func _fail(msg: String) -> void:
	_report["ok"] = false
	(_report["errors"] as Array).append(msg)
	print("CONTROLS_PROBE_ERROR %s" % msg)


func _settle(player: Node, frames: int = 4) -> void:
	for _i in range(frames):
		player.call("step", FRAME_DT, {})


func _run() -> void:
	var packed: PackedScene = load(SCENE_PATH) as PackedScene
	var m: Node = packed.instantiate() as Node
	m.override_mission_id = "ww1_over_the_top"
	m.override_side = "british_commonwealth"
	m.force_probe_mode = true
	m.force_no_briefing = true
	m.auto_advance = false
	get_root().add_child(m)
	if not bool(m.get("ready_done")):
		var sig: Signal = m.mission_ready
		await sig
	if bool(m.get("load_failed")):
		_fail("mission load failed: %s" % str(m.get("load_error")))
		_finish()
		return
	await m.preload_all_enemy_templates()
	var player: Node = m.get("player") as Node
	var field: WW1TerrainField = m.get("field") as WW1TerrainField
	player.debug_invulnerable = true
	_case_look(player)
	_case_crouch_hold(player, field)
	_case_stamina(m, player, field)
	_case_jump(player, field)
	_case_step_and_block(player, field)
	_finish()


func _case_look(player: Node) -> void:
	var rec: Dictionary = {}
	player.call("teleport_to", Vector3(-18.06, 3.1, 89.3), 0.0)
	player.call("set_aim_yaw_pitch", 0.0, 0.0)
	player.set("_look_pixels", Vector2(160.0, 0.0))
	var hw: Dictionary = player.call("_hardware_input") as Dictionary
	var hw_look: Vector2 = hw["look"] as Vector2
	rec["hardware_look_x"] = snappedf(hw_look.x, 0.0001)
	player.call("step", FRAME_DT, {"look": hw_look})
	rec["hardware_right_yaw_deg"] = snappedf(rad_to_deg(float(player.yaw)), 0.01)
	var aim_r: Vector3 = player.call("aim_direction") as Vector3
	rec["hardware_right_aim_x"] = snappedf(aim_r.x, 0.0001)
	rec["hardware_right_ok"] = float(hw_look.x) > 0.0 and float(player.yaw) < 0.0 and aim_r.x > 0.0

	player.call("set_aim_yaw_pitch", 0.0, 0.0)
	player.set("_look_pixels", Vector2(0.0, 160.0))
	var hw_y: Dictionary = player.call("_hardware_input") as Dictionary
	var hw_look_y: Vector2 = hw_y["look"] as Vector2
	rec["hardware_look_y"] = snappedf(hw_look_y.y, 0.0001)
	player.call("step", FRAME_DT, {"look": hw_look_y})
	var aim_d: Vector3 = player.call("aim_direction") as Vector3
	rec["hardware_down_pitch_deg"] = snappedf(rad_to_deg(float(player.pitch)), 0.01)
	rec["hardware_down_aim_y"] = snappedf(aim_d.y, 0.0001)
	rec["hardware_down_ok"] = float(hw_look_y.y) < 0.0 and float(player.pitch) < 0.0 and aim_d.y < 0.0

	player.call("set_aim_yaw_pitch", 0.0, 0.0)
	player.call("step", FRAME_DT, {"look": Vector2(0.25, 0.0)})
	var aim_v: Vector3 = player.call("aim_direction") as Vector3
	rec["virtual_right_yaw_deg"] = snappedf(rad_to_deg(float(player.yaw)), 0.01)
	rec["virtual_right_ok"] = float(player.yaw) < 0.0 and aim_v.x > 0.0
	rec["ok"] = bool(rec["hardware_right_ok"]) and bool(rec["hardware_down_ok"]) and bool(rec["virtual_right_ok"])
	if not bool(rec["ok"]):
		_fail("look sign case failed: %s" % JSON.stringify(rec))
	(_report["cases"] as Dictionary)["look_inversion"] = rec


func _case_stamina(m: Node, player: Node, field: WW1TerrainField) -> void:
	var rec: Dictionary = {}
	player.call("teleport_to", Vector3(48.5, field.ground_height(48.5, 100.5), 100.5), 0.0)
	player.movement.stamina = WW1MovementRules.MAX_STAMINA
	_settle(player, 2)
	rec["max_stamina"] = WW1MovementRules.MAX_STAMINA
	rec["hud_stamina_max"] = snappedf(float((m.get("hud") as Node).get("stamina_bar").get("max_value")), 0.01)
	var exhausted_at: float = -1.0
	var sprinting_10s: bool = true
	var stamina_10s: float = 0.0
	for i in range(1200):
		player.call("step", FRAME_DT, {"move": Vector2(0.0, 1.0), "sprint": true})
		if i == 599:
			stamina_10s = float(player.movement.stamina)
			sprinting_10s = bool(player.movement.sprinting)
		if exhausted_at < 0.0 and not bool(player.movement.sprinting):
			exhausted_at = float(i + 1) * FRAME_DT
	rec["stamina_after_10s_sprint"] = snappedf(stamina_10s, 0.01)
	rec["sprinting_after_10s"] = sprinting_10s
	rec["exhausted_at_s"] = snappedf(exhausted_at, 0.01)
	rec["cooldown_after_exhaust"] = snappedf(float(player.movement.sprint_cooldown), 0.01)
	var stamina_before_recover: float = float(player.movement.stamina)
	for _i in range(120):
		player.call("step", FRAME_DT, {})
	rec["recovered_2s"] = snappedf(float(player.movement.stamina) - stamina_before_recover, 0.01)
	m.call("_refresh_hud")
	rec["hud_stamina_after_refresh"] = snappedf(float((m.get("hud") as Node).get("stamina_bar").get("max_value")), 0.01)
	var hud: Node = m.get("hud") as Node
	var status_label: Label = hud.get("status_label") as Label
	player.movement.stamina = 173.0
	player.movement.sprint_cooldown = 0.0
	m.call("_refresh_hud")
	rec["status_high_stamina"] = status_label.text
	rec["status_high_stamina_clean"] = not status_label.text.contains("WINDED") and status_label.text.contains("STAND")
	player.movement.stamina = 30.0
	m.call("_refresh_hud")
	rec["status_low_stamina"] = status_label.text
	rec["status_low_stamina_winded"] = status_label.text.contains("WINDED") and status_label.text.contains("30")
	player.movement.stamina = 0.0
	player.movement.sprint_cooldown = 1.0
	m.call("_refresh_hud")
	rec["status_cooldown_winded"] = status_label.text.contains("WINDED")
	var ok: bool = absf(float(rec["max_stamina"]) - 180.0) < 0.01 \
		and absf(float(rec["hud_stamina_max"]) - 180.0) < 0.01 \
		and absf(float(rec["hud_stamina_after_refresh"]) - 180.0) < 0.01 \
		and bool(rec["sprinting_after_10s"]) \
		and absf(stamina_10s - 90.0) < 2.0 \
		and exhausted_at >= 19.5 and exhausted_at <= 20.2 \
		and float(rec["recovered_2s"]) > 30.0 \
		and bool(rec["status_high_stamina_clean"]) \
		and bool(rec["status_low_stamina_winded"]) \
		and bool(rec["status_cooldown_winded"])
	rec["ok"] = ok
	if not ok:
		_fail("stamina case failed: %s" % JSON.stringify(rec))
	(_report["cases"] as Dictionary)["stamina"] = rec


func _key_event(keycode: int, pressed: bool) -> InputEventKey:
	var ev: InputEventKey = InputEventKey.new()
	ev.physical_keycode = keycode
	ev.keycode = keycode
	ev.pressed = pressed
	return ev


func _case_crouch_hold(player: Node, field: WW1TerrainField) -> void:
	var rec: Dictionary = {}
	var spot := Vector3(-18.06, 0.0, 89.25)
	spot.y = field.ground_height(spot.x, spot.z)
	player.call("teleport_to", spot, 0.0)
	player.call("set_aim_yaw_pitch", 0.0, 0.0)
	# Hardware key event press/hold/release maps to hold-to-crouch.
	var was_interactive: bool = bool(player.interactive)
	player.interactive = true
	player.call("_unhandled_input", _key_event(KEY_C, true))
	var hw_down: Dictionary = player.call("_hardware_input") as Dictionary
	rec["hardware_crouch_pressed"] = bool(hw_down.get("crouch_held", false))
	player.call("_unhandled_input", _key_event(KEY_C, false))
	var hw_up: Dictionary = player.call("_hardware_input") as Dictionary
	rec["hardware_crouch_released"] = not bool(hw_up.get("crouch_held", true))
	player.interactive = was_interactive
	# Virtual hold: stay crouched across frames while held, stand on release.
	player.call("step", FRAME_DT, {"crouch_held": true})
	for _i in range(20):
		player.call("step", FRAME_DT, {"crouch_held": true})
	rec["hold_stance"] = str(player.movement.stance)
	rec["hold_eye"] = snappedf(float(player.camera_pivot.position.y), 0.001)
	rec["hold_stays_crouched"] = str(player.movement.stance) == "crouch"
	# Releasing stands up.
	for _i in range(20):
		player.call("step", FRAME_DT, {})
	rec["release_stance"] = str(player.movement.stance)
	rec["release_eye"] = snappedf(float(player.camera_pivot.position.y), 0.001)
	rec["release_stands"] = str(player.movement.stance) == "stand" and float(player.camera_pivot.position.y) > 1.55
	# Hold while sprinting/moving stays crouched and blocks sprint.
	for _i in range(20):
		player.call("step", FRAME_DT, {"crouch_held": true, "move": Vector2(0.0, 1.0), "sprint": true})
	rec["hold_sprint_blocked"] = str(player.movement.stance) == "crouch" and not bool(player.movement.sprinting)
	for _i in range(20):
		player.call("step", FRAME_DT, {})
	# Hardware Q press maps to peek hold.
	player.interactive = true
	player.call("_unhandled_input", _key_event(KEY_Q, true))
	var hw_peek: Dictionary = player.call("_hardware_input") as Dictionary
	rec["hardware_peek_pressed"] = bool(hw_peek.get("peek", false))
	player.call("_unhandled_input", _key_event(KEY_Q, false))
	var hw_peek_up: Dictionary = player.call("_hardware_input") as Dictionary
	rec["hardware_peek_released"] = not bool(hw_peek_up.get("peek", true))
	player.interactive = was_interactive
	var ok: bool = (
		bool(rec["hardware_crouch_pressed"]) and bool(rec["hardware_crouch_released"])
		and bool(rec["hold_stays_crouched"]) and float(rec["hold_eye"]) < 1.25
		and bool(rec["release_stands"]) and float(rec["release_eye"]) > 1.55
		and bool(rec["hold_sprint_blocked"])
		and bool(rec["hardware_peek_pressed"]) and bool(rec["hardware_peek_released"])
	)
	rec["ok"] = ok
	if not ok:
		_fail("crouch hold case failed: %s" % JSON.stringify(rec))
	(_report["cases"] as Dictionary)["crouch_hold"] = rec


func _case_jump(player: Node, field: WW1TerrainField) -> void:
	var rec: Dictionary = {}
	var spot := Vector3(-18.06, 0.0, 89.25)
	spot.y = field.ground_height(spot.x, spot.z)
	player.call("teleport_to", spot, 0.0)
	player.call("set_aim_yaw_pitch", 0.0, 0.0)
	_settle(player, 2)
	var start_y: float = float(player.position.y)
	var start_z: float = float(player.position.z)
	var max_y: float = start_y
	var launch_count: int = 0
	var was_airborne: bool = false
	# Single jump: press once, release, track 1.2 s.
	for i in range(72):
		var inp: Dictionary = {"jump": true} if i == 0 else {}
		player.call("step", FRAME_DT, inp)
		var grounded: bool = bool(player.get("grounded"))
		if not grounded and not was_airborne:
			launch_count += 1
		was_airborne = not grounded
		max_y = maxf(max_y, float(player.position.y))
	rec["single_apex_m"] = snappedf(max_y - start_y, 0.001)
	rec["single_launches"] = launch_count
	rec["landed_grounded"] = bool(player.get("grounded"))
	rec["landed_y_err"] = snappedf(absf(float(player.position.y) - start_y), 0.01)
	# Hold prevention: hold jump for 2 s from settled state -> only one launch.
	_settle(player, 4)
	var hold_launches: int = 0
	var was_air_h: bool = false
	for _i in range(140):
		player.call("step", FRAME_DT, {"jump": true})
		var g2: bool = bool(player.get("grounded"))
		if not g2 and not was_air_h:
			hold_launches += 1
		was_air_h = not g2
	rec["hold_launches"] = hold_launches
	# Release then press again -> a fresh jump is accepted.
	player.call("step", FRAME_DT, {})
	player.call("step", FRAME_DT, {"jump": true})
	rec["second_jump_launched"] = not bool(player.get("grounded")) or float(player.get("vertical_velocity")) > 0.5
	_settle(player, 70)
	# ADS blocks jump.
	player.call("step", FRAME_DT, {"ads": true})
	player.call("step", FRAME_DT, {"ads": true, "jump": true})
	for _i in range(10):
		player.call("step", FRAME_DT, {"ads": true})
	rec["ads_blocks_jump"] = bool(player.get("grounded")) and absf(float(player.get("vertical_velocity"))) < 0.01
	player.call("step", FRAME_DT, {})
	# Crouch hold blocks jump.
	player.call("step", FRAME_DT, {"crouch_held": true})
	player.call("step", FRAME_DT, {"crouch_held": true, "jump": true})
	rec["crouch_blocks_jump"] = str(player.movement.stance) == "crouch" and bool(player.get("grounded"))
	for _i in range(4):
		player.call("step", FRAME_DT, {})
	_settle(player, 30)
	# Jump cannot clear the ~2.3 m trench wall: forward + repeated jump stays inside.
	player.call("teleport_to", spot, 0.0)
	player.call("set_aim_yaw_pitch", 0.0, 0.0)
	_settle(player, 2)
	var wall_start_y: float = float(player.position.y)
	var wall_max_y: float = wall_start_y
	var wall_min_z: float = float(player.position.z)
	for i in range(150):
		var inp2: Dictionary = {"move": Vector2(0.0, 1.0)}
		if i == 0 or i == 45 or i == 90:
			inp2["jump"] = true
		player.call("step", FRAME_DT, inp2)
		wall_max_y = maxf(wall_max_y, float(player.position.y))
		wall_min_z = minf(wall_min_z, float(player.position.z))
	rec["wall_start_y"] = snappedf(wall_start_y, 0.01)
	rec["wall_start_z"] = snappedf(start_z, 0.01)
	rec["wall_max_y"] = snappedf(wall_max_y, 0.01)
	rec["wall_min_z"] = snappedf(wall_min_z, 0.01)
	rec["wall_final_pos"] = [snappedf(player.position.x, 0.01), snappedf(player.position.y, 0.01), snappedf(player.position.z, 0.01)]
	rec["wall_ground_after"] = snappedf(field.ground_height(float(player.position.x), float(player.position.z)), 0.01)
	var ok: bool = float(rec["single_apex_m"]) >= 0.85 and float(rec["single_apex_m"]) <= 1.10 \
		and int(rec["single_launches"]) == 1 and int(rec["hold_launches"]) == 1 \
		and bool(rec["landed_grounded"]) and float(rec["landed_y_err"]) <= 0.03 \
		and bool(rec["second_jump_launched"]) and bool(rec["ads_blocks_jump"]) and bool(rec["crouch_blocks_jump"]) \
		and wall_max_y < 4.85 and wall_min_z >= 87.50 and float(rec["wall_ground_after"]) < 4.2
	rec["ok"] = ok
	if not ok:
		_fail("jump case failed: %s" % JSON.stringify(rec))
	(_report["cases"] as Dictionary)["jump"] = rec


func _walk(player: Node, field: WW1TerrainField, x: float, z: float, yaw_deg: float, seconds: float, jump_frames: Array = []) -> Dictionary:
	var start := Vector3(x, field.ground_height(x, z), z)
	player.call("teleport_to", start, yaw_deg)
	player.call("set_aim_yaw_pitch", yaw_deg, 0.0)
	_settle(player, 3)
	var frames: int = int(round(seconds / FRAME_DT))
	var max_y: float = float(player.position.y)
	var start_pos: Vector3 = player.position
	var max_air: float = 0.0
	for i in range(frames):
		var inp: Dictionary = {"move": Vector2(0.0, 1.0)}
		if jump_frames.has(i):
			inp["jump"] = true
		player.call("step", FRAME_DT, inp)
		max_y = maxf(max_y, float(player.position.y))
		if not bool(player.get("grounded")):
			max_air = maxf(max_air, float(player.position.y) - max_y + 0.001)
	return {
		"start": start_pos,
		"end": player.position,
		"max_y": max_y,
		"grounded": bool(player.get("grounded")),
		"moved": Vector2(player.position.x - start_pos.x, player.position.z - start_pos.z).length(),
	}


func _case_step_and_block(player: Node, field: WW1TerrainField) -> void:
	var rec: Dictionary = {}
	# Terrain + firestep boards step-up from the trench floor (no jump).
	var fire: Dictionary = _walk(player, field, -18.06, 88.95, 0.0, 1.2)
	var fire_start: Vector3 = fire["start"] as Vector3
	var fire_end: Vector3 = fire["end"] as Vector3
	rec["firestep_start_y"] = snappedf(fire_start.y, 0.01)
	rec["firestep_end"] = [snappedf(fire_end.x, 0.01), snappedf(fire_end.y, 0.01), snappedf(fire_end.z, 0.01)]
	rec["firestep_gain_y"] = snappedf(float(fire["max_y"]) - fire_start.y, 0.01)
	rec["firestep_moved"] = snappedf(float(fire["moved"]), 0.01)
	rec["firestep_ok"] = bool(fire["grounded"]) and float(fire["moved"]) > 0.35 and float(fire["max_y"]) - fire_start.y > 0.15 and fire_end.z < fire_start.z - 0.25

	# Low crate at (43.1, 97.25): walk onto/over it with step-up, no jump.
	var ground_crate: float = field.ground_height(43.1, 97.25)
	var crate_walk: Dictionary = _walk(player, field, 43.1, 98.55, 0.0, 1.3)
	var crate_end: Vector3 = crate_walk["end"] as Vector3
	rec["crate_ground_y"] = snappedf(ground_crate, 0.01)
	rec["crate_max_y_gain"] = snappedf(float(crate_walk["max_y"]) - ground_crate, 0.01)
	rec["crate_end"] = [snappedf(crate_end.x, 0.01), snappedf(crate_end.y, 0.01), snappedf(crate_end.z, 0.01)]
	rec["crate_crossed"] = crate_end.z < 97.25
	rec["crate_ok"] = bool(crate_walk["grounded"]) and float(crate_walk["max_y"]) - ground_crate > 0.15 and crate_end.z < 97.45 and float(crate_walk["moved"]) > 1.1

	# Barrel at (48.5, 97.25): large prop blocks the capsule (no clipping through).
	var barrel_walk: Dictionary = _walk(player, field, 48.5, 98.65, 0.0, 1.5)
	var barrel_end: Vector3 = barrel_walk["end"] as Vector3
	var dist_barrel: float = Vector2(barrel_end.x - 48.5, barrel_end.z - 97.25).length()
	rec["barrel_end"] = [snappedf(barrel_end.x, 0.01), snappedf(barrel_end.y, 0.01), snappedf(barrel_end.z, 0.01)]
	rec["barrel_center_dist"] = snappedf(dist_barrel, 0.01)
	rec["barrel_ok"] = bool(barrel_walk["grounded"]) and dist_barrel > 0.55 and barrel_end.z > 97.25 + 0.55

	rec["ok"] = bool(rec["firestep_ok"]) and bool(rec["crate_ok"]) and bool(rec["barrel_ok"])
	if not bool(rec["ok"]):
		_fail("step-up/block case failed: %s" % JSON.stringify(rec))
	(_report["cases"] as Dictionary)["step_up_and_block"] = rec


func _finish() -> void:
	if _out_path != "":
		DirAccess.make_dir_recursive_absolute(_out_path.get_base_dir())
		var f: FileAccess = FileAccess.open(_out_path, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(_report, "  ") + "\n")
			f.close()
	print("CONTROLS_PROBE_DONE ok=%s errors=%d" % [str(_report["ok"]), (_report["errors"] as Array).size()])
	quit(0 if bool(_report["ok"]) else 1)
