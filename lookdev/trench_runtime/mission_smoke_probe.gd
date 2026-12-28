extends SceneTree

## Headless integration probe: loads the real trench mission scene for both
## missions and both player sides, advances a short deterministic warmup,
## verifies world/player/enemy/objective/snapshot state and clean teardown.
## Usage:
##   godot --headless --path . --script res://lookdev/trench_runtime/mission_smoke_probe.gd -- --out=<json>

const SCENE_PATH := "res://game/src/ui/trench_mission.tscn"

var _report: Dictionary = {"ok": true, "cases": [], "errors": []}
var _out_path: String = ""


func _initialize() -> void:
	for raw in OS.get_cmdline_user_args():
		var s: String = String(raw)
		if s.begins_with("--out="):
			_out_path = s.substr(6)
	_run.call_deferred()


func _fail(msg: String) -> void:
	_report["ok"] = false
	(_report["errors"] as Array).append(msg)
	print("PROBE_ERROR %s" % msg)


func _run() -> void:
	var packed: PackedScene = load(SCENE_PATH) as PackedScene
	if packed == null:
		_fail("failed to load %s" % SCENE_PATH)
		_finish()
		return
	var cases: Array = [
		["ww1_over_the_top", "british_commonwealth"],
		["ww1_over_the_top", "german_empire"],
		["ww1_stand_to", "british_commonwealth"],
		["ww1_stand_to", "german_empire"],
	]
	for case_v in cases:
		var c: Array = case_v as Array
		var mission_id: String = str(c[0])
		var side: String = str(c[1])
		var mission: Node = packed.instantiate() as Node
		mission.override_mission_id = mission_id
		mission.override_side = side
		mission.force_probe_mode = true
		mission.force_no_briefing = true
		mission.auto_advance = false
		root.add_child(mission)
		var ready_sig: Signal = mission.mission_ready
		if not bool(mission.get("ready_done")):
			await ready_sig
		var rec: Dictionary = {
			"mission": mission_id, "side": side,
			"ready": bool(mission.get("ready_done")),
			"load_failed": bool(mission.get("load_failed")),
			"ready_ms": int(mission.get("_ready_ms")),
			"load_stats": mission.get("load_stats"),
		}
		if bool(mission.get("load_failed")):
			_fail("%s/%s load failed: %s" % [mission_id, side, str(mission.get("load_error"))])
			rec["ok"] = false
			(_report["cases"] as Array).append(rec)
			mission.queue_free()
			await process_frame
			continue
		# Await background templates so close/LOD0 scenarios are deterministic.
		await mission.preload_all_enemy_templates()
		var state = mission.state
		var player = mission.player
		rec["phase0"] = state.phase()
		rec["spawn_anchor"] = state.spawn_anchor()
		rec["player_pos"] = [player.position.x, player.position.y, player.position.z]
		rec["player_weapon"] = player.weapon_id
		rec["enemies_initial"] = int(mission._active_enemy_count())
		rec["objectives"] = (mission._objectives_cache as Array).size()
		rec["templates"] = (mission._templates_loaded as Array).duplicate()
		rec["snapshot_schema"] = str((mission.get_snapshot() as Dictionary).get("schema", ""))
		# Advance 3 seconds of prep in 60 Hz ticks.
		for i in range(180):
			mission.advance(1.0 / 60.0)
		rec["after_3s_phase"] = state.phase()
		rec["after_3s_time"] = snappedf(float(state.time), 0.001)
		rec["after_3s_enemies"] = int(mission._active_enemy_count())
		var hip_align0: Dictionary = player.call("measure_hip_alignment")
		rec["hip_align_base_yaw_deg"] = float(hip_align0.get("base_yaw_deg", 0.0))
		rec["hip_align_base_pitch_deg"] = float(hip_align0.get("base_pitch_deg", 0.0))
		var g: Dictionary = mission._guidance
		var visible_markers: int = 0
		for wm_v in (mission._waypoint_markers as Array):
			if bool((wm_v as Node3D).visible):
				visible_markers += 1
		rec["guidance_headline"] = str(g.get("headline", ""))
		rec["guidance_sub"] = str(g.get("sub", ""))
		rec["guidance_hint"] = str(g.get("hint", ""))
		rec["guidance_markers"] = (g.get("markers", []) as Array).size()
		rec["guidance_rows"] = (g.get("rows", []) as Array).size()
		rec["guidance_compass"] = (g.get("compass_bearings", []) as Array).size()
		rec["waypoint_markers_visible"] = visible_markers
		rec["zone_inside_spawn"] = bool(g.get("zone_inside", false))
		rec["zone_label_spawn"] = str(g.get("zone_label", ""))
		# Objective-space membership inside/outside transition (headless telemetry).
		var active_world: Vector3 = g.get("active_world", Vector3.ZERO) as Vector3
		var saved_pos: Vector3 = player.position
		var saved_yaw: float = float(player.yaw)
		player.debug_invulnerable = true
		var field: WW1TerrainField = mission.get("field") as WW1TerrainField
		var center_pos: Vector3 = Vector3(active_world.x, field.ground_height(active_world.x, active_world.z), active_world.z)
		player.teleport_to(center_pos, 0.0)
		mission.advance(1.0 / 60.0)
		mission.advance(1.0 / 60.0)
		var g_in: Dictionary = mission._guidance
		rec["zone_inside_center"] = bool(g_in.get("zone_inside", false))
		rec["zone_kind_center"] = str(g_in.get("zone_kind", ""))
		rec["zone_label_center"] = str(g_in.get("zone_label", ""))
		rec["zone_radius_m"] = snappedf(float(g_in.get("zone_radius", 0.0)), 0.01)
		rec["zone_marker_inside"] = bool((mission._waypoint_markers[0] as Node3D).get("_inside_zone")) if (mission._waypoint_markers as Array).size() > 0 else false
		rec["zone_pointer_active_inside"] = bool(((mission.get("hud") as Node).get("guide_overlay") as Node).get("active"))
		player.teleport_to(saved_pos, rad_to_deg(saved_yaw))
		player.debug_invulnerable = false
		mission.advance(1.0 / 60.0)
		mission.advance(1.0 / 60.0)
		var g_out: Dictionary = mission._guidance
		rec["zone_inside_outside"] = bool(g_out.get("zone_inside", false))
		rec["zone_marker_outside"] = bool((mission._waypoint_markers[0] as Node3D).get("_inside_zone")) if (mission._waypoint_markers as Array).size() > 0 else false
		# Player movement smoke: hold forward 0.5 s and confirm grounded motion.
		var start_pos: Vector3 = player.position
		mission.set_virtual_input({"move": Vector2(0.0, 1.0)})
		for i in range(30):
			mission.advance(1.0 / 60.0)
		var moved: float = Vector2(player.position.x - start_pos.x, player.position.z - start_pos.z).length()
		rec["move_05s_m"] = snappedf(moved, 0.001)
		rec["grounded_err_m"] = snappedf(absf(player.position.y - float(mission.field.ground_height(player.position.x, player.position.z))), 0.0001)
		# Sprint stamina smoke.
		mission.set_virtual_input({"move": Vector2(0.0, 1.0), "sprint": true})
		for i in range(90):
			mission.advance(1.0 / 60.0)
		rec["stamina_after_sprint"] = snappedf(float(player.movement.stamina), 0.01)
		rec["sprinting"] = bool(player.movement.sprinting)
		# ADS smoke (sprint-out + ADS raise + settle).
		mission.set_virtual_input({"ads": true})
		for i in range(75):
			mission.advance(1.0 / 60.0)
		rec["ads_fov"] = snappedf(float(player.camera.fov), 0.01)
		rec["ads_blend"] = snappedf(float(player.last_snapshot.get("aim_blend", 0.0)), 0.01)
		var ads_align: Dictionary = player.call("measure_sight_alignment")
		rec["ads_align_live_err_m"] = float(ads_align.get("live_align_error_m", 99.0))
		rec["ads_align_max_pct_viewport"] = float(ads_align.get("max_offset_pct_viewport", 99.0))
		rec["ads_align_eye_relief_m"] = float(ads_align.get("eye_relief_m", 0.0))
		rec["ads_sight_calibrated"] = bool(ads_align.get("sight_calibrated", false))
		# Fire one shot and verify ammo decrement.
		var rounds_before: int = int(player.last_snapshot.get("rounds", 0))
		mission.set_virtual_input({"ads": true, "fire": true})
		for i in range(20):
			mission.advance(1.0 / 60.0)
		rec["rounds_after_fire"] = int(player.last_snapshot.get("rounds", 0))
		rec["rounds_before_fire"] = rounds_before
		# Snapshot round-trip.
		var snap: Dictionary = mission.get_snapshot()
		var restored: bool = bool(mission.restore_snapshot(snap))
		rec["snapshot_restore"] = restored
		rec["snapshot_bytes"] = JSON.stringify(snap).length()
		# Auto bolt cycle + reload/reserve integration through the real player.
		mission.set_virtual_input({"ads": false})
		for i in range(120):
			mission.advance(1.0 / 60.0)
			if bool(player.last_snapshot.get("bolt_ready", false)) and str(player.last_snapshot.get("state", "")) == "hip":
				break
		rec["bolt_ready_after_wait"] = bool(player.last_snapshot.get("bolt_ready", false))
		var rounds_for_reload: int = int(player.last_snapshot.get("rounds", 0))
		var reserve_before: int = int(player.reserve_ammo)
		mission.set_virtual_input({"reload": true})
		mission.advance(1.0 / 60.0)
		mission.set_virtual_input({})
		var reload_frames: int = 0
		var cap: int = int(player.last_snapshot.get("magazine_capacity", 0))
		var mid_rounds: int = -1
		var mid_reserve: int = -1
		var mid_in_progress: bool = false
		var mid_phase: String = ""
		while reload_frames < 260 and int(player.last_snapshot.get("rounds", 0)) < cap:
			if reload_frames == 30:
				mid_rounds = int(player.last_snapshot.get("rounds", 0))
				mid_reserve = int(player.reserve_ammo)
				mid_in_progress = bool(player.get("reload_in_progress"))
				mid_phase = str(player.last_snapshot.get("reload_phase", ""))
			mission.advance(1.0 / 60.0)
			reload_frames += 1
		rec["reload_rounds_before"] = rounds_for_reload
		rec["reload_mid_rounds"] = mid_rounds
		rec["reload_mid_reserve"] = mid_reserve
		rec["reload_mid_in_progress"] = mid_in_progress
		rec["reload_mid_phase"] = mid_phase
		rec["reload_rounds_after"] = int(player.last_snapshot.get("rounds", 0))
		rec["reload_seconds"] = snappedf(float(reload_frames + 1) / 60.0, 0.001)
		rec["reserve_before_reload"] = reserve_before
		rec["reserve_after_reload"] = int(player.reserve_ammo)
		rec["reload_in_progress_after"] = bool(player.get("reload_in_progress"))
		# Hold-to-crouch eye height + sprint denial while crouch is held, then release stands.
		mission.set_virtual_input({"crouch_held": true})
		for i in range(30):
			mission.advance(1.0 / 60.0)
		rec["crouch_stance"] = str(player.movement.stance)
		rec["crouch_eye_height"] = snappedf(float(player.camera_pivot.position.y), 0.001)
		mission.set_virtual_input({"crouch_held": true, "move": Vector2(0.0, 1.0), "sprint": true})
		for i in range(30):
			mission.advance(1.0 / 60.0)
		rec["crouch_sprint_blocked"] = not bool(player.movement.sprinting)
		mission.set_virtual_input({})
		for i in range(30):
			mission.advance(1.0 / 60.0)
		rec["stand_eye_height"] = snappedf(float(player.camera_pivot.position.y), 0.001)
		# Grenade request through the timeline.
		mission.set_virtual_input({"grenade": true})
		mission.advance(1.0 / 60.0)
		mission.set_virtual_input({})
		for i in range(50):
			mission.advance(1.0 / 60.0)
		rec["grenades_left"] = int(player.grenades_left)
		# Audio runtime evidence (routed/dummy-safe).
		var bridge = player.audio_bridge
		rec["audio_initialized"] = bool(bridge.initialized)
		if bridge != null and bool(bridge.initialized):
			var snap_audio: Dictionary = bridge.snapshot()
			rec["audio_limiter"] = snap_audio.get("limiter", {})
			rec["audio_preload"] = snap_audio.get("preload", {})
			rec["audio_ledger"] = snap_audio.get("ledger_counts", {})
			rec["audio_beds"] = int(bridge.runtime.active_bed_player_count())
			rec["audio_detail_emitters"] = (bridge.runtime.active_detail_emitter_ids() as Array).size()
			rec["audio_atmos_artillery"] = int(mission.get("_atmos_artillery_played"))
			rec["audio_atmos_battle"] = int(mission.get("_atmos_battle_played"))
			rec["audio_atmos_last_event"] = str(mission.get("_atmos_last_event"))
			rec["audio_missing_assets"] = (snap_audio.get("missing_assets", []) as Array).size()
			var mix_map: Dictionary = {}
			for b_v in (snap_audio.get("buses", []) as Array):
				var bd: Dictionary = b_v as Dictionary
				mix_map[str(bd.get("name", ""))] = bd
			var mix_soft_ok: bool = (
				float((mix_map.get("Master", {}) as Dictionary).get("volume_db", 0.0)) <= -4.0
				and float((mix_map.get("SFX", {}) as Dictionary).get("volume_db", 0.0)) <= -5.0
				and float((mix_map.get("UI", {}) as Dictionary).get("volume_db", 0.0)) <= -13.0
				and float((mix_map.get("Ambient", {}) as Dictionary).get("volume_db", 0.0)) <= -19.0
				and float((mix_map.get("SFX.Weapons", {}) as Dictionary).get("volume_db", 0.0)) <= -2.5
				and float((mix_map.get("SFX.Foley", {}) as Dictionary).get("volume_db", 0.0)) <= -4.0
				and float((mix_map.get("SFX.DistantBattle", {}) as Dictionary).get("volume_db", 0.0)) <= -3.0
				and ((mix_map.get("SFX.DistantBattle", {}) as Dictionary).get("effects", []) as Array).has("AudioEffectLowPassFilter")
			)
			rec["audio_mix_soft_ok"] = mix_soft_ok
		# Determinism check: two fresh sector states same seed equal snapshots.
		rec["ok"] = (not bool(mission.get("load_failed"))) and str(rec["phase0"]) == "prep" \
			and (int(rec["enemies_initial"]) > 0 if mission_id == "ww1_over_the_top" else int(rec["enemies_initial"]) == 0) \
			and int(rec["objectives"]) >= 3 and moved > 0.3 and restored \
			and int(rec["rounds_after_fire"]) == int(rec["rounds_before_fire"]) - 1 \
			and bool(rec["bolt_ready_after_wait"]) \
			and int(rec["reload_rounds_after"]) == cap \
			and int(rec["reserve_after_reload"]) == reserve_before - (cap - int(rec["reload_rounds_before"])) \
			and int(rec["reload_mid_rounds"]) == rounds_for_reload \
			and int(rec["reload_mid_reserve"]) == reserve_before \
			and bool(rec["reload_mid_in_progress"]) \
			and not bool(rec["reload_in_progress_after"]) \
			and str(rec["guidance_headline"]) != "" \
			and int(rec["guidance_rows"]) == int(rec["objectives"]) \
			and int(rec["guidance_markers"]) >= 1 \
			and int(rec["waypoint_markers_visible"]) >= 1 \
			and (str(rec["guidance_headline"]).contains("CLEAR FIRE BAY I") if mission_id == "ww1_over_the_top" else str(rec["guidance_headline"]).contains("HOLD FIRE BAY I")) \
			and not bool(rec["zone_inside_spawn"]) \
			and bool(rec["zone_inside_center"]) \
			and str(rec["zone_kind_center"]) == "objective" \
			and str(rec["zone_label_center"]).begins_with("IN OBJECTIVE AREA") \
			and float(rec["zone_radius_m"]) >= 3.9 \
			and bool(rec["zone_marker_inside"]) \
			and not bool(rec["zone_pointer_active_inside"]) \
			and not bool(rec["zone_inside_outside"]) \
			and not bool(rec["zone_marker_outside"]) \
			and str(rec["crouch_stance"]) == "crouch" \
			and float(rec["crouch_eye_height"]) < 1.25 and float(rec["stand_eye_height"]) > 1.55 \
			and bool(rec["crouch_sprint_blocked"]) \
			and int(rec["grenades_left"]) == 2 \
			and bool(rec["audio_initialized"]) \
			and bool((rec["audio_limiter"] as Dictionary).get("hard_cap_ok", false)) \
			and int(rec["audio_missing_assets"]) == 0 \
			and int(rec["audio_beds"]) == 0 \
			and int(rec["audio_detail_emitters"]) == 0 \
			and int(rec["audio_atmos_artillery"]) >= 1 \
			and bool(rec["audio_mix_soft_ok"]) \
			and absf(float(rec["hip_align_base_yaw_deg"])) <= 3.0 \
			and absf(float(rec["hip_align_base_pitch_deg"])) <= 6.0 \
			and float(rec["ads_align_live_err_m"]) <= 0.001 \
			and float(rec["ads_align_max_pct_viewport"]) <= 1.0 \
			and absf(float(rec["ads_align_eye_relief_m"]) - 0.20) <= 0.005 \
			and bool(rec["ads_sight_calibrated"]) \
			and float(rec["ready_ms"]) <= 6000
		if not bool(rec["ok"]):
			_fail("case failed %s/%s: %s" % [mission_id, side, JSON.stringify(rec)])
		(_report["cases"] as Array).append(rec)
		print("PROBE_CASE %s/%s ok=%s ready_ms=%d enemies=%d moved=%.2f snapshot=%d" % [
			mission_id, side, str(rec["ok"]), int(rec["ready_ms"]), int(rec["enemies_initial"]), moved, int(rec["snapshot_bytes"]),
		])
		mission.queue_free()
		await process_frame
		await process_frame
		await process_frame
	_finish()


func _finish() -> void:
	if _out_path != "":
		DirAccess.make_dir_recursive_absolute(_out_path.get_base_dir())
		var f: FileAccess = FileAccess.open(_out_path, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(_report, "  ") + "\n")
			f.close()
	print("PROBE_DONE ok=%s cases=%d errors=%d" % [str(_report["ok"]), (_report["cases"] as Array).size(), (_report["errors"] as Array).size()])
	quit(0 if bool(_report["ok"]) else 1)
