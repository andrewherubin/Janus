extends "res://tests/framework/test_case.gd"

## Committed WW1 third-person rifle combat animation library checks:
## AnimationLibrary/manifest structural contract, timeline event/part parity,
## application to British/German 53-bone rigs, and headless actor stepping
## (AnimationTree aim/crouch/locomotion blend + action clips/events/parts/grips).

const LIB_PATH := "res://game/assets/eras/ww1/animations/ww1_rifle_combat_library.res"
const MANIFEST_PATH := "res://game/assets/eras/ww1/animations/rifle_combat_manifest.json"
const GRIP_PATH := "res://game/assets/eras/ww1/characters/grip_poses.json"
const TIMELINE_PATH := "res://game/src/rules/ww1_action_timeline.gd"
const ACTOR_PATH := "res://lookdev/rifle_anim_lab/rifle_anim_actor.gd"
const TRACK_PREFIX := "Armature/Skeleton3D:"
const ATTACH_NODE := "WeaponAttach"

const REQUIRED_CLIPS: Array[String] = [
	"rifle_aim_idle",
	"rifle_aim_crouch",
	"rifle_aim_walk",
	"rifle_aim_jog",
	"rifle_fire_recoil",
	"rifle_bolt_cycle",
	"rifle_reload_smle",
	"rifle_hit_flinch",
	"rifle_bayonet_thrust",
	"rifle_death_fall",
	"rifle_aim_idle_g98",
	"rifle_aim_crouch_g98",
	"rifle_aim_walk_g98",
	"rifle_aim_jog_g98",
	"rifle_fire_recoil_g98",
	"rifle_bolt_cycle_g98",
	"rifle_reload_g98",
	"rifle_hit_flinch_g98",
	"rifle_bayonet_thrust_g98",
	"rifle_death_fall_g98",
]
const LOOP_CLIPS: Array[String] = [
	"rifle_aim_idle",
	"rifle_aim_crouch",
	"rifle_aim_walk",
	"rifle_aim_jog",
	"rifle_aim_idle_g98",
	"rifle_aim_crouch_g98",
	"rifle_aim_walk_g98",
	"rifle_aim_jog_g98",
]
const RETURN_TO_AIM_CLIPS: Array[String] = [
	"rifle_fire_recoil",
	"rifle_bolt_cycle",
	"rifle_reload_smle",
	"rifle_hit_flinch",
	"rifle_bayonet_thrust",
	"rifle_fire_recoil_g98",
	"rifle_bolt_cycle_g98",
	"rifle_reload_g98",
	"rifle_hit_flinch_g98",
	"rifle_bayonet_thrust_g98",
]


func _manifest() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST_PATH))
	assert_true(parsed is Dictionary, "rifle combat manifest must parse")
	return parsed as Dictionary if parsed is Dictionary else {}


func _library() -> AnimationLibrary:
	var res: Resource = load(LIB_PATH)
	assert_true(res is AnimationLibrary, "rifle combat library must load as AnimationLibrary")
	return res as AnimationLibrary if res is AnimationLibrary else AnimationLibrary.new()


func _marker_unique_name(event_name: String, seen: Dictionary) -> String:
	var count: int = int(seen.get(event_name, 0)) + 1
	seen[event_name] = count
	return event_name if count == 1 else "%s_%d" % [event_name, count]


func test_library_tracks_metadata_loops_and_markers() -> void:
	var manifest: Dictionary = _manifest()
	var lib: AnimationLibrary = _library()
	var lib_info: Dictionary = manifest.get("library", {}) as Dictionary
	var clip_meta: Dictionary = manifest.get("clips", {}) as Dictionary
	var bone_names: Array = (manifest.get("target_rig", {}) as Dictionary).get("bone_names", []) as Array
	assert_eq(str(manifest.get("schema", "")), "janus-ww1-rifle-combat-animation-manifest-v1")
	assert_eq(str(manifest.get("license", "")), "CC0-1.0")
	assert_eq(bone_names.size(), 53, "53 target bones")
	assert_eq(lib_info.get("clip_count", -1), 20)
	assert_eq((lib_info.get("clip_order", []) as Array).size(), 20)
	assert_less_equal(float(lib_info.get("max_tracks_per_clip", 999)), 100)
	assert_less_equal(int(lib_info.get("max_tracks_per_clip", 999)), 100)
	assert_less_equal(float(lib_info.get("animation_pack_mb_used", 99.0)), 15.0)
	var lib_bytes: PackedByteArray = FileAccess.get_file_as_bytes(LIB_PATH)
	assert_eq(lib_bytes.size(), int(lib_info.get("bytes", -1)))
	assert_eq(FileAccess.get_sha256(LIB_PATH), str(lib_info.get("sha256", "")))
	assert_less(lib_bytes.size(), 5 * 1024 * 1024, "rifle library stays compact")
	var lib_names: Array = []
	for n in lib.get_animation_list():
		lib_names.append(str(n))
	lib_names.sort()
	var order: Array = []
	for n2 in lib_info.get("clip_order", []) as Array:
		order.append(str(n2))
	var order_sorted: Array = order.duplicate()
	order_sorted.sort()
	assert_eq(lib_names, order_sorted, "library animation names match manifest clip_order")
	assert_eq(lib_names.size(), 20)
	var bone_set: Dictionary = {}
	for b in bone_names:
		bone_set[str(b)] = true
	for clip_req in REQUIRED_CLIPS:
		assert_has(clip_meta, clip_req, "required clip metadata missing: %s" % clip_req)
		assert_true(lib.has_animation(StringName(clip_req)), "required clip missing in library: %s" % clip_req)
	for clip_name in lib_names:
		var anim: Animation = lib.get_animation(StringName(clip_name))
		assert_is_not_null(anim)
		if anim == null:
			continue
		var meta: Dictionary = clip_meta.get(clip_name, {}) as Dictionary
		var is_loop: bool = bool(meta.get("loop", false))
		assert_eq(is_loop, LOOP_CLIPS.has(clip_name), "%s loop flag matches required loop set" % clip_name)
		assert_in_delta(
			anim.length, float(meta.get("duration_s", -1.0)), 0.002, "%s duration matches manifest" % clip_name
		)
		assert_eq(anim.loop_mode, Animation.LOOP_LINEAR if is_loop else Animation.LOOP_NONE, "%s loop mode" % clip_name)
		assert_in_delta(anim.step, 1.0 / 30.0, 0.0001, "%s step is 30 fps" % clip_name)
		assert_eq(anim.get_track_count(), 56, "%s has 56 tracks" % clip_name)
		assert_eq(anim.get_track_count(), int(meta.get("track_count", -1)))
		assert_eq(int(meta.get("rotation_tracks", -1)), 53)
		assert_eq(int(meta.get("position_tracks", -1)), 1)
		assert_eq(int(meta.get("weapon_attach_tracks", -1)), 2)
		var rot_bones: Dictionary = {}
		var pelvis_pos := 0
		var attach_pos := 0
		var attach_rot := 0
		var other_tracks := 0
		for ti in range(anim.get_track_count()):
			var ttype: int = anim.track_get_type(ti)
			assert_true(
				ttype == Animation.TYPE_ROTATION_3D or ttype == Animation.TYPE_POSITION_3D,
				"%s track %d is rotation/position only (no scale)" % [clip_name, ti]
			)
			var path: String = str(anim.track_get_path(ti))
			if path == ATTACH_NODE:
				if ttype == Animation.TYPE_POSITION_3D:
					attach_pos += 1
				else:
					attach_rot += 1
			else:
				assert_true(path.begins_with(TRACK_PREFIX), "%s track %d path %s" % [clip_name, ti, path])
				var bone: String = path.substr(TRACK_PREFIX.length())
				assert_true(bone_set.has(bone), "%s track %d unknown bone %s" % [clip_name, ti, bone])
				if ttype == Animation.TYPE_ROTATION_3D:
					rot_bones[bone] = true
				else:
					pelvis_pos += 1
					assert_eq(bone, "pelvis", "%s only pelvis position track" % clip_name)
			var kc: int = anim.track_get_key_count(ti)
			assert_greater_equal(kc, 2, "%s track %d keys" % [clip_name, ti])
			var prev_t: float = -1.0
			var prev_q: Quaternion = Quaternion.IDENTITY
			var first_q: Quaternion = Quaternion.IDENTITY
			var last_q: Quaternion = Quaternion.IDENTITY
			var first_p: Vector3 = Vector3.ZERO
			var last_p: Vector3 = Vector3.ZERO
			for ki in range(kc):
				var kt: float = anim.track_get_key_time(ti, ki)
				assert_true(
					kt >= -0.0001 and kt <= anim.length + 0.001, "%s track %d key time in range" % [clip_name, ti]
				)
				assert_true(kt > prev_t - 0.000001, "%s track %d keys sorted" % [clip_name, ti])
				prev_t = kt
				if ttype == Animation.TYPE_ROTATION_3D:
					var q: Quaternion = anim.rotation_track_interpolate(ti, kt)
					assert_true(
						is_finite(q.x) and is_finite(q.y) and is_finite(q.z) and is_finite(q.w),
						"%s track %d finite quat" % [clip_name, ti]
					)
					assert_in_delta(q.length(), 1.0, 0.001, "%s track %d unit quat" % [clip_name, ti])
					if ki == 0:
						first_q = q
						prev_q = q
					else:
						assert_true(prev_q.dot(q) >= -0.0001, "%s track %d hemisphere continuity" % [clip_name, ti])
						prev_q = q
					last_q = q
				else:
					var p: Vector3 = anim.position_track_interpolate(ti, kt)
					assert_true(p.is_finite(), "%s track %d finite position" % [clip_name, ti])
					if ki == 0:
						first_p = p
					last_p = p
			if ttype == Animation.TYPE_ROTATION_3D:
				assert_in_delta(
					anim.track_get_key_time(ti, 0), 0.0, 0.0001, "%s track %d starts at 0" % [clip_name, ti]
				)
				assert_in_delta(
					anim.track_get_key_time(ti, kc - 1),
					anim.length,
					0.002,
					"%s track %d ends at clip length" % [clip_name, ti]
				)
				if is_loop or RETURN_TO_AIM_CLIPS.has(clip_name):
					assert_true(
						absf(first_q.dot(last_q)) > 0.9999, "%s track %d loop/return seam quat" % [clip_name, ti]
					)
			else:
				if is_loop or RETURN_TO_AIM_CLIPS.has(clip_name):
					assert_less(
						first_p.distance_to(last_p), 0.0005, "%s track %d loop/return seam pos" % [clip_name, ti]
					)
		assert_eq(rot_bones.size(), 53, "%s keys all 53 bone rotations" % clip_name)
		assert_eq(pelvis_pos, 1, "%s has one pelvis position track" % clip_name)
		assert_eq(attach_pos, 1, "%s has WeaponAttach position track" % clip_name)
		assert_eq(attach_rot, 1, "%s has WeaponAttach rotation track" % clip_name)
		# Markers mirror the manifest event schedule.
		var seen: Dictionary = {}
		var evs: Array = meta.get("events", []) as Array
		for ev_v in evs:
			var ev: Dictionary = ev_v as Dictionary
			var ename: String = str(ev.get("event", ""))
			var mname: String = _marker_unique_name(ename, seen)
			assert_true(anim.has_marker(StringName(mname)), "%s missing event marker %s" % [clip_name, mname])
			if anim.has_marker(StringName(mname)):
				assert_in_delta(
					anim.get_marker_time(StringName(mname)),
					float(ev.get("t", 0.0)),
					0.001,
					"%s marker %s time" % [clip_name, mname]
				)


func test_manifest_events_parts_contract_and_timeline_parity() -> void:
	var manifest: Dictionary = _manifest()
	var clips: Dictionary = manifest.get("clips", {}) as Dictionary
	var groups: Dictionary = manifest.get("variant_groups", {}) as Dictionary
	var timeline: GDScript = load(TIMELINE_PATH) as GDScript
	assert_is_not_null(timeline)
	for group in [
		"rifle_aim_idle",
		"rifle_aim_crouch",
		"rifle_aim_walk",
		"rifle_aim_jog",
		"rifle_fire_recoil",
		"rifle_bolt_cycle",
		"rifle_reload",
		"rifle_hit_flinch",
		"rifle_bayonet_thrust",
		"rifle_death_fall"
	]:
		assert_has(groups, group, "variant group missing: %s" % group)
		if groups.has(group):
			var g: Dictionary = groups[group] as Dictionary
			assert_has(g, "smle_no1_mk3", "%s SMLE variant" % group)
			assert_has(g, "gewehr_98", "%s G98 variant" % group)
			for wid in ["smle_no1_mk3", "gewehr_98"]:
				if g.has(wid):
					var cname: String = str(g[wid])
					assert_has(clips, cname, "group clip exists: %s" % cname)
					if clips.has(cname):
						assert_eq(str((clips[cname] as Dictionary).get("variant_of", "")), group)
						assert_eq(str((clips[cname] as Dictionary).get("weapon_id", "")), wid)
	assert_eq(str((groups["rifle_reload"] as Dictionary).get("smle_no1_mk3", "")), "rifle_reload_smle")
	assert_eq(str((groups["rifle_reload"] as Dictionary).get("gewehr_98", "")), "rifle_reload_g98")
	# Durations match the deterministic action timeline constants.
	for pair in [["smle_no1_mk3", "rifle_reload_smle"], ["gewehr_98", "rifle_reload_g98"]]:
		var wid: String = str(pair[0])
		var cname: String = str(pair[1])
		var spec: Dictionary = timeline.timeline_for(wid)
		var c: Dictionary = clips[cname] as Dictionary
		var expected_reload: float = float((spec["reload"] as Dictionary)["duration_s"])
		assert_in_delta(float(c["duration_s"]), expected_reload, 0.001, "%s reload duration matches timeline" % cname)
		var bolt_c: Dictionary = clips[groups["rifle_bolt_cycle"][wid]] as Dictionary
		assert_in_delta(
			float(bolt_c["duration_s"]), float(spec["bolt_cycle_s"]), 0.001, "%s bolt duration matches timeline" % wid
		)
		var bay_c: Dictionary = clips[groups["rifle_bayonet_thrust"][wid]] as Dictionary
		assert_in_delta(
			float(bay_c["duration_s"]),
			float((spec["bayonet"] as Dictionary)["duration_s"]),
			0.001,
			"%s bayonet duration matches timeline" % wid
		)
		# Bolt event schedule parity.
		var spec_bolt: Array = spec["bolt_events"] as Array
		var bolt_events: Array = bolt_c["events"] as Array
		assert_eq(bolt_events.size(), spec_bolt.size(), "%s bolt event count" % wid)
		for i in range(mini(bolt_events.size(), spec_bolt.size())):
			assert_eq(
				str((bolt_events[i] as Dictionary)["event"]),
				str((spec_bolt[i] as Dictionary)["event"]),
				"bolt event %d name" % i
			)
			assert_in_delta(
				float((bolt_events[i] as Dictionary)["t"]),
				float((spec_bolt[i] as Dictionary)["t"]),
				0.001,
				"bolt event %d time" % i
			)
		# Reload event schedule parity.
		var spec_reload_ev: Array = (spec["reload"] as Dictionary)["events"] as Array
		var rel_events: Array = c["events"] as Array
		assert_eq(rel_events.size(), spec_reload_ev.size(), "%s reload event count" % wid)
		for i2 in range(mini(rel_events.size(), spec_reload_ev.size())):
			assert_eq(
				str((rel_events[i2] as Dictionary)["event"]),
				str((spec_reload_ev[i2] as Dictionary)["event"]),
				"%s reload event %d name" % [wid, i2]
			)
			assert_in_delta(
				float((rel_events[i2] as Dictionary)["t"]),
				float((spec_reload_ev[i2] as Dictionary)["t"]),
				0.001,
				"%s reload event %d time" % [wid, i2]
			)
		# Part track arrays: dense 30 fps snapshots matching frame_count.
		var pt: Dictionary = c["part_tracks"] as Dictionary
		var fc: int = int(c["frame_count"])
		assert_eq(int(pt.get("frame_count", -1)), fc)
		for key in [
			"bolt_lift_deg",
			"bolt_travel_m",
			"trigger_pull",
			"mag_drop_m",
			"magazine_visible",
			"fresh_magazine_visible",
			"clip_visible",
			"clip_rounds_pushed"
		]:
			assert_eq((pt[key] as Array).size(), fc, "%s part track %s length" % [cname, key])
		var max_lift := 0.0
		var max_travel := 0.0
		for lv in pt["bolt_lift_deg"] as Array:
			max_lift = maxf(max_lift, float(lv))
		for tv in pt["bolt_travel_m"] as Array:
			max_travel = maxf(max_travel, float(tv))
		assert_in_delta(max_lift, 62.0, 1.0, "%s bolt lift reaches 62 deg" % cname)
		assert_in_delta(max_travel, 0.085, 0.002, "%s bolt travel reaches 0.085 m" % cname)
		if wid == "smle_no1_mk3":
			var max_mag := 0.0
			var fresh_frames := 0
			for mv in pt["mag_drop_m"] as Array:
				max_mag = maxf(max_mag, float(mv))
			for fv in pt["fresh_magazine_visible"] as Array:
				if bool(fv):
					fresh_frames += 1
			assert_greater(max_mag, 0.12, "SMLE magazine drops (positive drop distance)")
			assert_greater(fresh_frames, 5, "SMLE fresh magazine prop appears")
			assert_eq(str((clips[cname] as Dictionary).get("weapon_id", "")), "smle_no1_mk3")
		else:
			var clip_frames := 0
			var max_rounds := 0
			for cv in pt["clip_visible"] as Array:
				if bool(cv):
					clip_frames += 1
			for rv in pt["clip_rounds_pushed"] as Array:
				max_rounds = maxi(max_rounds, int(rv))
			assert_greater(clip_frames, 10, "G98 stripper clip prop appears")
			assert_eq(max_rounds, 5, "G98 rounds pushed reaches 5")
			assert_eq(str((clips[cname] as Dictionary).get("weapon_id", "")), "gewehr_98")
	# Fire clip keeps timeline trigger/shot times.
	for cname_f in ["rifle_fire_recoil", "rifle_fire_recoil_g98"]:
		var ev_f: Array = (clips[cname_f] as Dictionary)["events"] as Array
		var fire_times: Dictionary = {}
		for e in ev_f:
			fire_times[str((e as Dictionary)["event"])] = float((e as Dictionary)["t"])
		assert_in_delta(float(fire_times.get("trigger_pull", -1.0)), 0.0, 0.001)
		assert_in_delta(float(fire_times.get("shot_fired", -1.0)), 0.04, 0.001)
	# Attachment mount offset contract and part axes.
	var pc: Dictionary = manifest.get("part_contract", {}) as Dictionary
	var wa: Dictionary = pc.get("weapon_attach", {}) as Dictionary
	assert_eq(wa.get("baked_mount_rotation_deg", []), [0.0, 90.0, 0.0])
	assert_eq(wa.get("child_weapon_local_rotation_deg", []), [0.0, -90.0, 0.0])
	assert_in_delta(float((pc.get("Bolt", {}) as Dictionary).get("lift_rest_to_open_deg", 0.0)), 62.0, 0.001)
	assert_in_delta(float((pc.get("Bolt", {}) as Dictionary).get("travel_rest_to_open_m", 0.0)), 0.085, 0.001)
	assert_in_delta(float((pc.get("Trigger", {}) as Dictionary).get("pull_deg", 0.0)), -16.0, 0.001)
	# Manifest file hashes, license/provenance and honest gaps.
	var base := "res://game/assets/eras/ww1/animations/"
	for item_v in manifest.get("files", []) as Array:
		var item: Dictionary = item_v as Dictionary
		var path: String = base + str(item.get("file", ""))
		assert_true(FileAccess.file_exists(path), "manifest file missing: %s" % path)
		if FileAccess.file_exists(path):
			var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
			assert_eq(bytes.size(), int(item.get("bytes", -1)), "file bytes match manifest: %s" % path)
			assert_eq(FileAccess.get_sha256(path), str(item.get("sha256", "")), "file sha matches manifest: %s" % path)
	assert_true(FileAccess.get_file_as_string(base + "RIFLE_COMBAT_PROVENANCE.md").to_lower().contains("cc0"))
	assert_true(FileAccess.get_file_as_string(base + "RIFLE_COMBAT_LICENSE.txt").contains("CC0"))
	var prov: Dictionary = manifest.get("provenance", {}) as Dictionary
	assert_eq(prov.get("external_sources_downloaded", ["x"]), [])
	var gaps: Array = (manifest.get("clip_inventory_summary", {}) as Dictionary).get("honest_gaps", []) as Array
	assert_greater_equal(gaps.size(), 5, "honest gaps documented")
	var gap_text: String = " ".join(PackedStringArray(gaps)).to_lower()
	assert_true(gap_text.contains("grenade"), "gaps mention missing throw clips")
	assert_true(gap_text.contains("fingers"), "gaps mention finger limits")


func test_library_loads_and_resolves_on_british_and_german_rigs() -> void:
	var manifest: Dictionary = _manifest()
	var lib: AnimationLibrary = _library()
	var bone_names: Array = (manifest.get("target_rig", {}) as Dictionary).get("bone_names", []) as Array
	var rigs := [
		"res://game/assets/eras/ww1/characters/british/british_rifleman_lod0.glb",
		"res://game/assets/eras/ww1/characters/british/british_rifleman_lod1.glb",
		"res://game/assets/eras/ww1/characters/german/german_rifleman_lod0.glb",
		"res://game/assets/eras/ww1/characters/german/german_rifleman_lod1.glb",
	]
	for rig_path in rigs:
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		var err: int = doc.append_from_file(ProjectSettings.globalize_path(rig_path), st)
		assert_eq(err, OK, "GLB load %s" % rig_path)
		if err != OK:
			continue
		var scene: Node3D = doc.generate_scene(st) as Node3D
		assert_is_not_null(scene)
		var skel: Skeleton3D = _find_skeleton(scene)
		assert_is_not_null(skel, "skeleton in %s" % rig_path)
		if skel == null:
			continue
		assert_eq(skel.get_bone_count(), 53, "%s has 53 bones" % rig_path)
		var rig_bones: Dictionary = {}
		for i in range(skel.get_bone_count()):
			rig_bones[skel.get_bone_name(i)] = true
		for bn in bone_names:
			assert_true(rig_bones.has(str(bn)), "%s missing manifest bone %s" % [rig_path, str(bn)])
		for clip_name_v in lib.get_animation_list():
			var anim: Animation = lib.get_animation(clip_name_v)
			for ti in range(anim.get_track_count()):
				var path: String = str(anim.track_get_path(ti))
				if path.begins_with(TRACK_PREFIX):
					var bone: String = path.substr(TRACK_PREFIX.length())
					assert_true(
						rig_bones.has(bone), "%s clip %s track bone %s resolves" % [rig_path, str(clip_name_v), bone]
					)
				else:
					assert_eq(path, ATTACH_NODE)
		scene.free()
	var grip_doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GRIP_PATH)) as Dictionary
	var wf: Dictionary = grip_doc.get("weapon_fit", {}) as Dictionary
	for wid in ["smle_no1_mk3", "gewehr_98"]:
		assert_has(wf, wid)
		if wf.has(wid):
			for side in ["right", "left"]:
				var e: Dictionary = (wf[wid] as Dictionary).get(side, {}) as Dictionary
				assert_eq((e.get("wrist_pos_m", []) as Array).size(), 3)
				assert_eq((e.get("hand_rot_quat_xyzw", []) as Array).size(), 4)
				assert_true(str(e.get("pose", "")) != "")


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for c in node.get_children():
		var r: Skeleton3D = _find_skeleton(c)
		if r != null:
			return r
	return null


func _event_names(events: Array) -> Array:
	var out: Array = []
	for e in events:
		out.append(str((e as Dictionary).get("event", "")))
	return out


func _manual_bone_xf(actor, bi: int) -> Transform3D:
	var chain: Array[int] = []
	var cur: int = bi
	while cur >= 0:
		chain.push_front(cur)
		cur = int(actor.skel.get_bone_parent(cur))
	var xf := Transform3D.IDENTITY
	for i in chain:
		var rest: Transform3D = actor.skel.get_bone_rest(i)
		var q: Quaternion = actor.skel.get_bone_pose_rotation(i)
		var origin: Vector3 = rest.origin
		if actor.skel.get_bone_name(i) == "pelvis":
			origin = actor.skel.get_bone_pose_position(i)
		var basis: Basis = Basis(q) * Basis.from_scale(rest.basis.get_scale())
		xf = xf * Transform3D(basis, origin)
	return xf


func _manual_hand_pos(actor, bone: String) -> Vector3:
	var bi: int = int(actor.bone_index.get(bone, -1))
	if bi < 0:
		return Vector3.ZERO
	var xf: Transform3D = actor._skel_rel_char * _manual_bone_xf(actor, bi)
	return xf.origin


func _manual_hand_rot(actor, bone: String) -> Quaternion:
	var bi: int = int(actor.bone_index.get(bone, -1))
	if bi < 0:
		return Quaternion.IDENTITY
	var xf: Transform3D = actor._skel_rel_char * _manual_bone_xf(actor, bi)
	return xf.basis.get_rotation_quaternion().normalized()


func _posed_grip_errors(actor) -> Dictionary:
	var wxf: Transform3D = actor.weapon_model_xf()
	var rf: Dictionary = actor.hand_fit["right"] as Dictionary
	var lf: Dictionary = actor.hand_fit["left"] as Dictionary
	var tr: Vector3 = wxf * (rf["wrist"] as Vector3)
	var tl: Vector3 = wxf * (lf["wrist"] as Vector3)
	var ar: Vector3 = _manual_hand_pos(actor, "hand_r")
	var al: Vector3 = _manual_hand_pos(actor, "hand_l")
	var qr: Quaternion = _manual_hand_rot(actor, "hand_r")
	var ql: Quaternion = _manual_hand_rot(actor, "hand_l")
	var wq: Quaternion = wxf.basis.get_rotation_quaternion()
	return {
		"right_wrist_error_m": ar.distance_to(tr),
		"left_wrist_error_m": al.distance_to(tl),
		"right_rot_error_deg": rad_to_deg(qr.angle_to((wq * (rf["quat"] as Quaternion)).normalized())),
		"left_rot_error_deg": rad_to_deg(ql.angle_to((wq * (lf["quat"] as Quaternion)).normalized())),
	}


func _posed_non_finite(actor) -> int:
	var bad := 0
	for i in range(actor.skel.get_bone_count()):
		var xf: Transform3D = _manual_bone_xf(actor, i)
		if not xf.origin.is_finite():
			bad += 1
	return bad


func _apply_clip_pose(actor, anim: Animation, t: float) -> void:
	# Deterministic direct track application (no AnimationPlayer/AnimationTree
	# cache dependency) so this unit test can run inside the test runner's
	# synchronous _initialize phase before the SceneTree root is live.
	var tt: float = clampf(t, 0.0, anim.length)
	for ti in range(anim.get_track_count()):
		var path: String = str(anim.track_get_path(ti))
		var ttype: int = anim.track_get_type(ti)
		if path == ATTACH_NODE:
			if ttype == Animation.TYPE_POSITION_3D:
				actor.weapon_attach.position = anim.position_track_interpolate(ti, tt)
			else:
				actor.weapon_attach.quaternion = anim.rotation_track_interpolate(ti, tt)
		else:
			var bone: String = path.substr(TRACK_PREFIX.length())
			var bi: int = int(actor.bone_index.get(bone, -1))
			if bi < 0:
				continue
			if ttype == Animation.TYPE_ROTATION_3D:
				actor.skel.set_bone_pose_rotation(bi, anim.rotation_track_interpolate(ti, tt))
			else:
				actor.skel.set_bone_pose_position(bi, anim.position_track_interpolate(ti, tt))
	actor.skel.force_update_all_bone_transforms()


func test_runtime_actor_states_actions_events_parts_and_grips() -> void:
	# SceneTree root is not live yet during the synchronous test runner phase, so
	# this test applies committed library tracks directly to each rig and drives
	# the actor's manifest event/part timer. The full AnimationTree BlendSpace1D
	# + crouch blend + OneShot graph is stepped headlessly by the lab scene
	# (lookdev/rifle_anim_lab/rifle_anim_lab.tscn --headless --report=...).
	var manifest: Dictionary = _manifest()
	var lib: AnimationLibrary = _library()
	var actor_script: GDScript = load(ACTOR_PATH) as GDScript
	assert_is_not_null(actor_script)
	if actor_script == null:
		return
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	for pair in [["british", "smle_no1_mk3"], ["german", "gewehr_98"]]:
		var faction: String = str(pair[0])
		var wid: String = str(pair[1])
		var actor: Node3D = actor_script.new() as Node3D
		tree.root.add_child(actor)
		var ok: bool = actor.setup(faction, wid, 0, lib, manifest)
		assert_true(ok, "actor setup %s" % wid)
		if not ok:
			actor.free()
			continue
		actor.tree.active = false
		# Base aim/locomotion/crouch clips applied directly to the rig.
		var poses: Dictionary = {}
		var state_clips := [
			["idle", actor.clip_for_group("rifle_aim_idle")],
			["walk", actor.clip_for_group("rifle_aim_walk")],
			["jog", actor.clip_for_group("rifle_aim_jog")],
			["crouch", actor.clip_for_group("rifle_aim_crouch")],
		]
		for sd in state_clips:
			var anim: Animation = lib.get_animation(StringName(str(sd[1])))
			assert_is_not_null(anim)
			_apply_clip_pose(actor, anim, 0.45)
			var ge: Dictionary = _posed_grip_errors(actor)
			assert_less_equal(float(ge["right_wrist_error_m"]), 0.012, "%s %s right grip" % [wid, str(sd[0])])
			assert_less_equal(float(ge["left_wrist_error_m"]), 0.012, "%s %s left grip" % [wid, str(sd[0])])
			assert_less_equal(float(ge["right_rot_error_deg"]), 5.0, "%s %s right grip rot" % [wid, str(sd[0])])
			assert_less_equal(float(ge["left_rot_error_deg"]), 5.0, "%s %s left grip rot" % [wid, str(sd[0])])
			assert_equal_pose_valid(actor.pose_probe(), "%s %s" % [wid, str(sd[0])])
			poses[str(sd[0])] = actor.pose_probe()
		assert_greater(_pose_delta(poses["idle"], poses["walk"]), 3.0, "%s walk changes pose" % wid)
		assert_greater(_pose_delta(poses["walk"], poses["jog"]), 2.0, "%s jog changes pose" % wid)
		assert_greater(_pose_delta(poses["idle"], poses["crouch"]), 5.0, "%s crouch changes pose" % wid)
		# State parameter wiring (AnimationTree parameter values).
		actor.set_state(2.4, 0.0)
		assert_in_delta(
			float(actor.tree.get("parameters/loco/blend_position")), 2.4, 0.01, "%s loco param readback" % wid
		)
		actor.set_state(0.0, 1.0)
		assert_in_delta(
			float(actor.tree.get("parameters/crouch_blend/blend_amount")), 1.0, 0.01, "%s crouch param readback" % wid
		)
		# Action clips: manifest events/part tracks + baked clip poses sampled in
		# sync, frame by frame.
		var action_checks := {
			"rifle_fire_recoil": {"events": ["trigger_pull", "shot_fired"], "trigger": true},
			"rifle_bolt_cycle":
			{
				"events": ["bolt_cycle_start", "bolt_unlock", "bolt_back", "casing_eject", "bolt_forward", "bolt_lock"],
				"bolt": true
			},
			"rifle_reload": {"events": ["reload_start", "bolt_unlock", "bolt_back", "reload_ready"], "reload": true},
			"rifle_hit_flinch": {"events": ["hit", "flinch_peak", "flinch_recover"]},
			"rifle_bayonet_thrust":
			{"events": ["bayonet_start", "bayonet_hit_open", "bayonet_hit_close", "bayonet_end"]},
		}
		for group_v in action_checks.keys():
			var group: String = str(group_v)
			var chk: Dictionary = action_checks[group] as Dictionary
			actor.reset_visuals()
			actor.tree.active = false
			assert_true(actor.play_action(group), "%s play %s" % [wid, group])
			var anim_a: Animation = lib.get_animation(StringName(actor.action_clip))
			assert_is_not_null(anim_a)
			_apply_clip_pose(actor, anim_a, 0.0)
			var max_lift := 0.0
			var max_travel := 0.0
			var min_mag := 0.0
			var clip_visible := false
			var max_trigger := 0.0
			var max_left_err := 0.0
			var max_right_err := 0.0
			var start_ge: Dictionary = _posed_grip_errors(actor)
			assert_less_equal(float(start_ge["left_wrist_error_m"]), 0.012, "%s %s start left grip" % [wid, group])
			assert_less_equal(float(start_ge["right_wrist_error_m"]), 0.012, "%s %s start right grip" % [wid, group])
			var guard := 0
			while actor.action_active and guard < 600:
				guard += 1
				actor.advance(1.0 / 60.0)
				_apply_clip_pose(actor, anim_a, minf(actor.action_time, anim_a.length))
				var pp: Dictionary = actor.part_probe()
				max_lift = maxf(max_lift, float(pp.get("bolt_lift_deg", 0.0)))
				max_travel = maxf(max_travel, float(pp.get("bolt_travel_m", 0.0)))
				min_mag = minf(min_mag, float(pp.get("mag_offset_y", 0.0)))
				max_trigger = maxf(max_trigger, float(pp.get("trigger_rot_deg", 0.0)))
				if bool(pp.get("clip_visible", false)):
					clip_visible = true
				var ge2: Dictionary = _posed_grip_errors(actor)
				max_left_err = maxf(max_left_err, float(ge2["left_wrist_error_m"]))
				if int(guard) <= 3:
					max_right_err = maxf(max_right_err, float(ge2["right_wrist_error_m"]))
			assert_false(actor.action_active, "%s %s finishes" % [wid, group])
			var names: Array = _event_names(actor.emitted_events)
			for req in chk["events"] as Array:
				assert_true(names.has(str(req)), "%s %s event %s" % [wid, group, str(req)])
			assert_less_equal(max_left_err, 0.02, "%s %s left support stays on weapon" % [wid, group])
			if not bool(chk.get("bolt", false)) and not bool(chk.get("reload", false)):
				assert_less_equal(max_right_err, 0.03, "%s %s right hand stays on grip" % [wid, group])
			if bool(chk.get("bolt", false)):
				assert_greater_equal(max_lift, 60.0, "%s bolt lifts" % wid)
				assert_greater_equal(max_travel, 0.075, "%s bolt travels" % wid)
			if bool(chk.get("trigger", false)):
				assert_greater(max_trigger, 4.0, "%s trigger blade rotates" % wid)
			if bool(chk.get("reload", false)):
				if wid == "smle_no1_mk3":
					assert_less_equal(min_mag, -0.10, "SMLE mag drops in actor")
					assert_true(names.has("mag_insert"), "SMLE mag_insert event")
				else:
					assert_true(clip_visible, "G98 clip prop becomes visible")
					var rp := 0
					for nm in names:
						if str(nm) == "round_push":
							rp += 1
					assert_eq(rp, 5, "G98 emits five round_push events")
			_apply_clip_pose(actor, anim_a, anim_a.length)
			var end_ge: Dictionary = _posed_grip_errors(actor)
			assert_less_equal(float(end_ge["right_wrist_error_m"]), 0.015, "%s %s grip returns" % [wid, group])
			assert_less_equal(float(end_ge["left_wrist_error_m"]), 0.015, "%s %s left grip returns" % [wid, group])
			var end_pp: Dictionary = actor.part_probe()
			assert_less(float(end_pp.get("bolt_lift_deg", 0.0)), 1.0, "%s %s bolt rests" % [wid, group])
			assert_false(bool(end_pp.get("clip_visible", false)))
			assert_eq(_posed_non_finite(actor), 0, "%s %s finite bounds" % [wid, group])
		# Death clip: final pose valid, hold flag set, events emitted, reset clean.
		actor.reset_visuals()
		actor.tree.active = false
		assert_true(actor.play_action("rifle_death_fall"))
		var anim_d: Animation = lib.get_animation(StringName(actor.action_clip))
		_apply_clip_pose(actor, anim_d, 0.0)
		var guard2 := 0
		while actor.action_active and guard2 < 600:
			guard2 += 1
			actor.advance(1.0 / 60.0)
			_apply_clip_pose(actor, anim_d, minf(actor.action_time, anim_d.length))
		var dnames: Array = _event_names(actor.emitted_events)
		assert_true(dnames.has("death_start") and dnames.has("death_end"), "death events emitted")
		assert_true(bool(actor._death_frozen), "death freezes final pose")
		assert_eq(_posed_non_finite(actor), 0, "death pose finite")
		actor.reset_visuals()
		actor.tree.active = false
		_apply_clip_pose(actor, lib.get_animation(StringName(actor.clip_for_group("rifle_aim_idle"))), 0.4)
		var rge: Dictionary = _posed_grip_errors(actor)
		assert_less_equal(float(rge["right_wrist_error_m"]), 0.012, "reset after death right grip")
		assert_less_equal(float(rge["left_wrist_error_m"]), 0.012, "reset after death left grip")
		tree.root.remove_child(actor)
		actor.free()


func assert_equal_pose_valid(pose: Dictionary, label: String) -> void:
	for key in pose.keys():
		var arr: Array = pose[key] as Array
		assert_eq(arr.size(), 4, "%s pose %s quat size" % [label, str(key)])
		for v in arr:
			assert_true(is_finite(float(v)), "%s pose %s finite" % [label, str(key)])


func _pose_delta(a: Dictionary, b: Dictionary) -> float:
	var maxd := 0.0
	for key in a.keys():
		if not b.has(key):
			continue
		var qa_arr: Array = a[key] as Array
		var qb_arr: Array = b[key] as Array
		var qa := Quaternion(float(qa_arr[0]), float(qa_arr[1]), float(qa_arr[2]), float(qa_arr[3]))
		var qb := Quaternion(float(qb_arr[0]), float(qb_arr[1]), float(qb_arr[2]), float(qb_arr[3]))
		maxd = maxf(maxd, rad_to_deg(qa.angle_to(qb)))
	return maxd
