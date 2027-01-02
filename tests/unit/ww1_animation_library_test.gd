extends "res://tests/framework/test_case.gd"

## Committed WW1 shared animation library checks (no GLB import required):
## library loads as an AnimationLibrary, required P0 clips exist, metadata
## matches the manifest, tracks target the 53-bone skeleton paths without
## scale tracks, keys are valid and loop clips are seam-clean.

const LIB_PATH := "res://game/assets/eras/ww1/animations/ww1_animation_library.res"
const MANIFEST_PATH := "res://game/assets/eras/ww1/animations/manifest.json"
const TRACK_PREFIX := "Armature/Skeleton3D:"
const REQUIRED_CLIPS: Array[String] = [
	"idle_unarmed", "walk_fwd", "jog_fwd", "sprint_fwd", "crouch_idle", "crouch_walk_fwd",
	"aim_pistol", "shoot_pistol", "reload_pistol", "death_front", "hit_chest", "hit_head",
	"climb_up_1m", "overhand_throw", "jump_start", "jump_air", "jump_land", "melee_hook",
]
const LOOP_CLIPS: Array[String] = [
	"idle_unarmed", "walk_fwd", "jog_fwd", "sprint_fwd", "walk_carry_fwd", "crouch_idle",
	"crouch_walk_fwd", "jump_air", "idle_pistol",
]


func _load_manifest() -> Dictionary:
	var file := FileAccess.open(MANIFEST_PATH, FileAccess.READ)
	assert_is_not_null(file, "manifest.json must exist")
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	assert_true(parsed is Dictionary, "manifest.json must parse to a dictionary")
	return parsed as Dictionary if parsed is Dictionary else {}


func _load_library() -> AnimationLibrary:
	var res: Resource = load(LIB_PATH)
	assert_true(res is AnimationLibrary, "library must load as AnimationLibrary")
	return res as AnimationLibrary if res is AnimationLibrary else AnimationLibrary.new()


func test_library_loads_with_required_clips_and_metadata() -> void:
	var manifest: Dictionary = _load_manifest()
	var lib: AnimationLibrary = _load_library()
	var lib_info: Dictionary = manifest.get("library", {})
	var clip_meta: Dictionary = manifest.get("clips", {})
	assert_eq(str(manifest.get("license", "")), "CC0-1.0")
	assert_true(lib != null, "library loaded")
	var names: Array = []
	for n in lib.get_animation_list():
		names.append(str(n))
	names.sort()
	assert_eq(names.size(), int(lib_info.get("clip_count", -1)), "clip count must match manifest")
	assert_greater_equal(names.size(), 18, "expected a solid P0 shared clip set")
	for required in REQUIRED_CLIPS:
		assert_true(names.has(required), "required clip missing: %s" % required)
		assert_has(clip_meta, required, "manifest missing clip metadata: %s" % required)
	for clip_name in names:
		var anim: Animation = lib.get_animation(StringName(clip_name))
		assert_is_not_null(anim, "Animation resource missing: %s" % clip_name)
		if anim == null:
			continue
		var meta: Dictionary = clip_meta.get(clip_name, {})
		assert_greater(anim.length, 0.1, "%s must have positive duration" % clip_name)
		assert_in_delta(anim.length, float(meta.get("duration_s", -1.0)), 0.005, "%s duration matches manifest" % clip_name)
		var expected_loop: int = Animation.LOOP_LINEAR if bool(meta.get("loop", false)) else Animation.LOOP_NONE
		assert_eq(anim.loop_mode, expected_loop, "%s loop mode matches manifest" % clip_name)
		assert_in_delta(anim.step, 1.0 / 30.0, 0.0001, "%s step is 30 fps" % clip_name)
		assert_less_equal(anim.get_track_count(), 100, "%s track count within 100-track budget" % clip_name)
		assert_eq(anim.get_track_count(), int(meta.get("track_count", -1)), "%s track count matches manifest" % clip_name)
		if LOOP_CLIPS.has(clip_name):
			assert_eq(anim.loop_mode, Animation.LOOP_LINEAR, "%s should loop linearly" % clip_name)
	var required_loops := 0
	for clip_name in LOOP_CLIPS:
		if clip_meta.has(clip_name) and bool(clip_meta[clip_name].get("loop", false)):
			required_loops += 1
	assert_eq(required_loops, LOOP_CLIPS.size(), "all loop clips must be marked loop=true")


func test_tracks_target_53_bone_rig_with_no_scale_tracks() -> void:
	var manifest: Dictionary = _load_manifest()
	var lib: AnimationLibrary = _load_library()
	var bone_names: Array = manifest.get("target_rig", {}).get("bone_names", [])
	assert_eq(bone_names.size(), 53, "manifest should list 53 target bones")
	var finger_bones: int = 0
	for b in bone_names:
		var s: String = str(b)
		if s.begins_with("thumb_") or s.begins_with("index_") or s.begins_with("middle_") or s.begins_with("ring_") or s.begins_with("pinky_"):
			finger_bones += 1
	assert_eq(finger_bones, 30, "manifest should list 30 finger bones")
	var bone_set: Dictionary = {}
	for b in bone_names:
		bone_set[str(b)] = true
	for name_v in lib.get_animation_list():
		var clip_name: String = str(name_v)
		var anim: Animation = lib.get_animation(name_v)
		var rotation_tracks := 0
		var position_tracks := 0
		for ti in range(anim.get_track_count()):
			var ttype: int = anim.track_get_type(ti)
			assert_true(ttype == Animation.TYPE_ROTATION_3D or ttype == Animation.TYPE_POSITION_3D, "%s track %d must be rotation/position only (no scale)" % [clip_name, ti])
			if ttype == Animation.TYPE_ROTATION_3D:
				rotation_tracks += 1
			elif ttype == Animation.TYPE_POSITION_3D:
				position_tracks += 1
			var path_text: String = str(anim.track_get_path(ti))
			assert_true(path_text.begins_with(TRACK_PREFIX), "%s track %d path prefix" % [clip_name, ti])
			var bone: String = path_text.substr(TRACK_PREFIX.length())
			assert_true(bone_set.has(bone), "%s track %d targets known bone %s" % [clip_name, ti, bone])
			if ttype == Animation.TYPE_POSITION_3D:
				assert_eq(bone, "pelvis", "%s position track should be pelvis translation" % clip_name)
			assert_greater_equal(anim.track_get_key_count(ti), 2, "%s track %d has keyframes" % [clip_name, ti])
		assert_eq(rotation_tracks, 53, "%s should key all 53 bone rotations" % clip_name)
		assert_eq(position_tracks, 1, "%s should key pelvis position" % clip_name)


const HOLD_POSE_CLIPS: Array[String] = ["aim_pistol", "aim_pistol_up", "aim_pistol_down"]


func test_keyframes_are_valid_and_loops_are_seam_clean() -> void:
	var lib: AnimationLibrary = _load_library()
	var idle_anim: Animation = lib.get_animation(&"idle_unarmed")
	for name_v in lib.get_animation_list():
		var clip_name: String = str(name_v)
		var anim: Animation = lib.get_animation(name_v)
		var varying_tracks := 0
		var pose_diff_tracks := 0
		for ti in range(anim.get_track_count()):
			var ttype: int = anim.track_get_type(ti)
			var count: int = anim.track_get_key_count(ti)
			var prev_time := -1.0
			var first_q := Quaternion.IDENTITY
			var last_q := Quaternion.IDENTITY
			var first_p := Vector3.ZERO
			var last_p := Vector3.ZERO
			var track_varies := false
			for ki in range(count):
				var t: float = anim.track_get_key_time(ti, ki)
				assert_true(t >= -0.0001 and t <= anim.length + 0.001, "%s track %d key %d time in range" % [clip_name, ti, ki])
				assert_true(t > prev_time or is_equal_approx(t, prev_time), "%s track %d key times sorted" % [clip_name, ti])
				prev_time = t
				if ttype == Animation.TYPE_ROTATION_3D:
					var q: Quaternion = anim.rotation_track_interpolate(ti, t)
					assert_true(is_finite(q.x) and is_finite(q.y) and is_finite(q.z) and is_finite(q.w), "%s track %d finite quat" % [clip_name, ti])
					assert_in_delta(q.length(), 1.0, 0.001, "%s track %d unit quat" % [clip_name, ti])
					if ki == 0:
						first_q = q
						if idle_anim != null and ti < idle_anim.get_track_count() and str(idle_anim.track_get_path(ti)) == str(anim.track_get_path(ti)):
							var iq: Quaternion = idle_anim.rotation_track_interpolate(ti, 0.0)
							if iq.angle_to(q) > 0.02:
								pose_diff_tracks += 1
					else:
						if first_q.angle_to(q) > 0.01:
							track_varies = true
					last_q = q
				else:
					var p: Vector3 = anim.position_track_interpolate(ti, t)
					assert_true(p.is_finite(), "%s track %d finite position" % [clip_name, ti])
					if ki == 0:
						first_p = p
					else:
						if first_p.distance_to(p) > 0.001:
							track_varies = true
					last_p = p
			if track_varies:
				varying_tracks += 1
			if ttype == Animation.TYPE_ROTATION_3D:
				var start_t: float = anim.track_get_key_time(ti, 0)
				var end_t: float = anim.track_get_key_time(ti, count - 1)
				assert_in_delta(start_t, 0.0, 0.0001, "%s track %d starts at 0" % [clip_name, ti])
				assert_in_delta(end_t, anim.length, 0.001, "%s track %d ends at clip length" % [clip_name, ti])
				if anim.loop_mode != Animation.LOOP_NONE:
					assert_true(absf(first_q.dot(last_q)) > 0.9999, "%s track %d loop seam quat" % [clip_name, ti])
			else:
				if anim.loop_mode != Animation.LOOP_NONE:
					assert_less(first_p.distance_to(last_p), 0.0005, "%s track %d loop seam position" % [clip_name, ti])
		if HOLD_POSE_CLIPS.has(clip_name):
			assert_greater_equal(pose_diff_tracks, 5, "%s hold pose must differ from idle_unarmed" % clip_name)
		else:
			assert_greater_equal(varying_tracks, 3, "%s should not be a static placeholder clip" % clip_name)


func test_manifest_provenance_files_and_budgets() -> void:
	var manifest: Dictionary = _load_manifest()
	var base := "res://game/assets/eras/ww1/animations/"
	var lib_info: Dictionary = manifest.get("library", {})
	assert_less(float(lib_info.get("animation_pack_mb_used", 99.0)), float(lib_info.get("animation_pack_mb_limit", 15.0)), "animation pack stays within 15 MB budget")
	assert_less_equal(int(lib_info.get("max_tracks_per_clip", 999)), 100, "track budget <= 100")
	for fname in ["ww1_animation_library.res", "manifest.json", "PROVENANCE.md", "LICENSE.txt"]:
		assert_true(FileAccess.file_exists(base + fname), "missing committed animation asset file %s" % fname)
	var files: Array = manifest.get("files", [])
	assert_greater_equal(files.size(), 3, "manifest files list should record committed files")
	for item_v in files:
		var item: Dictionary = item_v
		var rel: String = str(item.get("file", ""))
		var abs_path: String = base + rel
		assert_true(FileAccess.file_exists(abs_path), "manifest file missing: %s" % rel)
		if FileAccess.file_exists(abs_path):
			var bytes := FileAccess.get_file_as_bytes(abs_path)
			assert_eq(bytes.size(), int(item.get("bytes", -1)), "manifest bytes mismatch for %s" % rel)
			assert_eq(FileAccess.get_sha256(abs_path), str(item.get("sha256", "")), "manifest hash mismatch for %s" % rel)
	assert_eq(str(manifest.get("license", "")), "CC0-1.0")
	var sources: Dictionary = manifest.get("sources", {})
	assert_has(sources, "ual1")
	assert_has(sources, "ual2")
	for key in ["ual1", "ual2"]:
		var src: Dictionary = sources[key]
		assert_eq(str(src.get("license", "")), "CC0-1.0", "%s must be CC0" % key)
		assert_eq(str(src.get("author", "")), "Quaternius")
		assert_eq(bool(src.get("raw_committed", true)), false, "%s raw archive must not be committed" % key)
		assert_true(str(src.get("archive_sha256", "")).length() == 64, "%s archive hash recorded" % key)
		assert_true(str(src.get("download_page", "")).begins_with("https://quaternius.itch.io/"), "%s download page recorded" % key)
	var gaps: Array = manifest.get("clip_inventory_summary", {}).get("honest_gaps", [])
	assert_greater_equal(gaps.size(), 3, "honest gaps must be documented")
	var joined_parts: Array[String] = []
	for gap_v in gaps:
		joined_parts.append(str(gap_v).to_lower())
	var joined: String = " ".join(PackedStringArray(joined_parts))
	assert_true(joined.contains("rifle"), "gaps must state that two-handed rifle clips are missing")
	assert_true(joined.contains("strafe") or joined.contains("prone"), "gaps must state missing locomotion/traversal clips")
