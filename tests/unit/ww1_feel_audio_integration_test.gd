extends "res://tests/framework/test_case.gd"

## Headless integration tests for the Feel Lab audio bridge: canonical
## WW1AudioRuntime setup on a camera listener, real CC0 stream resolution,
## logical fire layers (near + tail + mechanical), bolt/reload/dry/landing/
## footstep event mapping, deterministic seeds and clean node teardown.

const FeelAudioScript = preload("res://lookdev/feel_lab/feel_audio.gd")

var audio: RefCounted = null
var host: Node3D = null
var camera: Camera3D = null


func _make_bridge() -> void:
	host = Node3D.new()
	host.name = "FeelAudioTestHost"
	camera = Camera3D.new()
	camera.name = "TestCamera"
	host.add_child(camera)
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	tree.root.add_child(host)
	audio = FeelAudioScript.new()
	assert_true(bool(audio.setup(host, camera)), "Feel audio bridge should initialize")
	audio.begin_sequence()


func _teardown_bridge() -> void:
	if audio != null:
		audio.quiesce()
		audio.shutdown()
		audio = null
	if host != null and is_instance_valid(host):
		host.free()
	host = null
	camera = null


func test_bridge_dispatches_real_manifest_audio_and_cleans_up() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var before_count: int = tree.root.get_child_count()
	_make_bridge()
	assert_eq(tree.root.get_child_count(), before_count + 1)
	var snap: Dictionary = audio.snapshot()
	assert_true(bool(snap.get("initialized", false)))
	assert_eq((snap.get("manifest_errors", []) as Array).size(), 0)
	assert_eq((snap.get("bus_errors", []) as Array).size(), 0)
	assert_eq((snap.get("missing_assets", []) as Array).size(), 0)
	var pre: Dictionary = snap.get("preload", {}) as Dictionary
	assert_eq(int(pre.get("loaded", 0)), 213)
	assert_eq(int(pre.get("total", 0)), 213)
	assert_eq((pre.get("failures", []) as Array).size(), 0)
	var limiter: Dictionary = snap.get("limiter", {}) as Dictionary
	assert_true(bool(limiter.get("present", false)))
	assert_true(bool(limiter.get("hard_cap_ok", false)))
	assert_in_delta(float(limiter.get("ceiling_db", 0.0)), -1.0, 0.001)
	assert_true(bool(snap.get("listener_attached", false)))
	var weapon_index: int = 0
	for weapon_id in ["smle_no1_mk3", "gewehr_98"]:
		var prefix: String = "smle" if weapon_id == "smle_no1_mk3" else "gew98"
		var base_t: float = float(weapon_index) * 10.0
		weapon_index += 1
		var shot: Dictionary = audio.dispatch_timeline_event(
			{"event": "shot_fired", "audio": "rifle_shot", "t": base_t + 0.04, "weapon": weapon_id},
			weapon_id, Vector3(0.2, -0.1, -0.4), base_t + 0.10
		)
		assert_true(bool(shot.get("played", false)), "shot_fired should play")
		var sm: Array = shot.get("mappings", []) as Array
		assert_eq(sm.size(), 1)
		var fm: Dictionary = sm[0] as Dictionary
		assert_eq(str(fm.get("event_id", "")), "weapon.%s.fire" % prefix)
		assert_false(bool(fm.get("mechanical", false)), "fire no longer layers a duplicate bolt cycle")
		var layers: Array = fm.get("layers", []) as Array
		assert_eq(layers.size(), 2)
		assert_eq(str((layers[0] as Dictionary).get("event_id", "")), "weapon.%s.fire.close" % prefix)
		assert_eq(str((layers[1] as Dictionary).get("event_id", "")), "weapon.%s.fire.tail" % prefix)
		for l in layers:
			var ld: Dictionary = l as Dictionary
			assert_true(bool(ld.get("played", false)))
			assert_true(FileAccess.file_exists("res://" + str(ld.get("variant", ""))), "real committed variant exists")
			assert_less_equal(float(ld.get("volume_db", 0.0)), 0.0, "soft mix fire layer should not be boosted")
		var dry: Dictionary = audio.dispatch_timeline_event(
			{"event": "dry_click", "audio": "dry_click", "t": base_t + 0.5, "weapon": weapon_id},
			weapon_id, Vector3(-0.1, 0.0, -0.3), base_t + 0.55
		)
		var dm: Dictionary = (dry.get("mappings", []) as Array)[0] as Dictionary
		assert_eq(str(dm.get("event_id", "")), "weapon.%s.dry_fire" % prefix)
		assert_true(bool(dm.get("played", false)))
		var bolt_t: float = base_t + 0.80
		var bolt_foley_played: int = 0
		for bname in ["bolt_cycle_start", "bolt_unlock", "bolt_back", "casing_eject", "bolt_forward", "bolt_lock"]:
			bolt_t += 0.20
			var br: Dictionary = audio.dispatch_timeline_event(
				{"event": bname, "audio": "bolt", "t": bolt_t, "weapon": weapon_id},
				weapon_id, Vector3(0.2, -0.1, -0.4), bolt_t
			)
			var bm: Dictionary = (br.get("mappings", []) as Array)[0] as Dictionary
			if bname == "casing_eject":
				assert_eq(str(bm.get("event_id", "")), "impact.metal")
				assert_true(bool(bm.get("played", false)), "casing_eject should dispatch")
			else:
				assert_eq(str(bm.get("event_id", "")), "weapon.%s.bolt.cycle" % prefix)
				if bool(br.get("played", false)):
					bolt_foley_played += 1
				else:
					assert_true(str(bm.get("reason", "")) in ["cooldown", "concurrency_cap"], "bolt foley thinned by soft-mix caps: %s" % str(br))
		assert_greater_equal(bolt_foley_played, 1, "bolt cycle should still give audible foley")
		var land: Dictionary = audio.dispatch_landing(9.0, weapon_id, Vector3(0.0, -1.2, 0.0), base_t + 2.5)
		assert_true(bool(land.get("played", false)))
		assert_eq((land.get("mappings", []) as Array).size(), 2)
		var step_mud: Dictionary = audio.dispatch_footstep("mud", Vector3(0.0, -1.2, 0.0), weapon_id, base_t + 3.0, 2.4)
		var step_duck: Dictionary = audio.dispatch_footstep("duckboard", Vector3(0.0, -1.2, 0.0), weapon_id, base_t + 3.5, 2.4)
		assert_true(bool(step_mud.get("played", false)))
		assert_true(bool(step_duck.get("played", false)))
		assert_eq(str(step_mud.get("surface", "")), "mud")
		assert_eq(str(step_duck.get("surface", "")), "duckboard")
	# Weighted/supporting reload phases resolve to real manifest events.
	var smle_insert: Dictionary = audio.dispatch_timeline_event(
		{"event": "mag_insert", "audio": "mag_insert", "t": 1.58, "weapon": "smle_no1_mk3"},
		"smle_no1_mk3", Vector3.ZERO, 2.0
	)
	assert_eq(str(((smle_insert.get("mappings", []) as Array)[0] as Dictionary).get("event_id", "")), "weapon.smle.clip.insert")
	var g98_clip: Dictionary = audio.dispatch_timeline_event(
		{"event": "clip_insert", "audio": "clip_insert", "t": 1.08, "weapon": "gewehr_98"},
		"gewehr_98", Vector3.ZERO, 2.0
	)
	assert_eq(str(((g98_clip.get("mappings", []) as Array)[0] as Dictionary).get("event_id", "")), "weapon.gew98.clip.insert")
	var g98_push: Dictionary = audio.dispatch_timeline_event(
		{"event": "round_push", "audio": "round_push", "t": 1.16, "weapon": "gewehr_98"},
		"gewehr_98", Vector3.ZERO, 2.1
	)
	assert_eq(str(((g98_push.get("mappings", []) as Array)[0] as Dictionary).get("event_id", "")), "weapon.mg.handling.feed")
	var stats: Dictionary = audio.snapshot().get("stats", {}) as Dictionary
	assert_eq(int(stats.get("dropped_missing", 0)), 0)
	assert_eq(int(stats.get("dropped_unknown", 0)), 0)
	assert_greater(int(stats.get("played_2d", 0)) + int(stats.get("played_3d", 0)), 20)
	var counts: Dictionary = audio.ledger_counts()
	assert_greater_equal(int(counts.get("footstep_records", 0)), 4)
	assert_greater_equal(int(counts.get("landing_records", 0)), 2)
	_teardown_bridge()
	assert_eq(tree.root.get_child_count(), before_count, "bridge teardown must remove host and audio nodes")


func test_bridge_seeded_dispatch_is_deterministic() -> void:
	_make_bridge()
	var a: Array = []
	for i in range(3):
		var r: Dictionary = audio.dispatch_timeline_event(
			{"event": "shot_fired", "audio": "rifle_shot", "t": 0.04 + float(i) * 0.5, "weapon": "smle_no1_mk3"},
			"smle_no1_mk3", Vector3(0.1, -0.1, -0.4), 0.1 + float(i) * 0.5
		)
		a.append(r)
	var variants_a: Array = []
	for rec in a:
		var m: Dictionary = (rec["mappings"] as Array)[0] as Dictionary
		for l in (m["layers"] as Array):
			variants_a.append(str((l as Dictionary).get("variant", "")))
	_teardown_bridge()
	_make_bridge()
	var variants_b: Array = []
	for i in range(3):
		var r2: Dictionary = audio.dispatch_timeline_event(
			{"event": "shot_fired", "audio": "rifle_shot", "t": 0.04 + float(i) * 0.5, "weapon": "smle_no1_mk3"},
			"smle_no1_mk3", Vector3(0.1, -0.1, -0.4), 0.1 + float(i) * 0.5
		)
		var m2: Dictionary = (r2["mappings"] as Array)[0] as Dictionary
		for l in (m2["layers"] as Array):
			variants_b.append(str((l as Dictionary).get("variant", "")))
	assert_eq(variants_a, variants_b, "same seed/timeline order picks identical variants")
	_teardown_bridge()
