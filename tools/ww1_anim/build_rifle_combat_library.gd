extends SceneTree

## Compile the authored rifle-combat pose JSON into a Godot 4.8
## AnimationLibrary (`ww1_rifle_combat_library.res`).
##
## Each clip keys 53 bone rotations (`Armature/Skeleton3D:<bone>`), the pelvis
## position, plus a `WeaponAttach` node position + rotation track in character
## root space (57 tracks/clip, 30 fps, no scale tracks). Timeline events are
## stored as Animation markers (unique marker names; canonical event schedule
## lives in rifle_combat_manifest.json).
##
## Usage:
##   godot --headless --path . --script res://tools/ww1_anim/build_rifle_combat_library.gd -- \
##       --src <authored json> --out res://game/assets/eras/ww1/animations/ww1_rifle_combat_library.res

const TRACK_ROOT := "Armature/Skeleton3D"
const ATTACH_NODE := "WeaponAttach"


func _initialize() -> void:
	var args: Dictionary = _parse_args(OS.get_cmdline_user_args())
	if not bool(args.get("ok", false)):
		push_error(str(args.get("error", "")))
		quit(2)
		return
	var src_path := str(args["src"])
	var out_path := str(args["out"])
	var f := FileAccess.open(src_path, FileAccess.READ)
	if f == null:
		push_error("cannot open %s" % src_path)
		quit(1)
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if not (parsed is Dictionary):
		push_error("authored JSON did not parse")
		quit(1)
		return
	var doc: Dictionary = parsed as Dictionary
	var fps: int = int(doc.get("fps", 30))
	var clips: Dictionary = doc.get("clips", {}) as Dictionary
	var order: Array = doc.get("clip_order", []) as Array
	var library := AnimationLibrary.new()
	var total_keys := 0
	var max_tracks := 0
	for cname_v in order:
		var cname := str(cname_v)
		if not clips.has(cname):
			push_error("clip missing: %s" % cname)
			quit(1)
			return
		var clip: Dictionary = clips[cname] as Dictionary
		var anim := _build_animation(cname, clip, fps)
		var err := library.add_animation(StringName(cname), anim)
		if err != OK:
			push_error("failed to add animation %s: %d" % [cname, err])
			quit(1)
			return
		max_tracks = maxi(max_tracks, anim.get_track_count())
		for ti in range(anim.get_track_count()):
			total_keys += anim.track_get_key_count(ti)
	var abs_out := ProjectSettings.globalize_path(out_path)
	DirAccess.make_dir_recursive_absolute(abs_out.get_base_dir())
	var save_err := ResourceSaver.save(library, out_path)
	if save_err != OK:
		push_error("failed to save %s: %d" % [out_path, save_err])
		quit(1)
		return
	var bytes := FileAccess.get_file_as_bytes(out_path).size()
	print("RIFLE_LIBRARY_WRITTEN %s clips=%d max_tracks=%d keys=%d bytes=%d" % [out_path, order.size(), max_tracks, total_keys, bytes])
	quit(0)


func _build_animation(clip_name: String, clip: Dictionary, fps: int) -> Animation:
	var anim := Animation.new()
	anim.resource_name = clip_name
	var dur := float(clip.get("duration_s", 0.0))
	anim.length = dur
	anim.loop_mode = Animation.LOOP_LINEAR if bool(clip.get("loop", false)) else Animation.LOOP_NONE
	anim.step = 1.0 / float(fps)
	var times: Array = clip.get("sample_times", []) as Array
	var rotations: Dictionary = clip.get("rotations", {}) as Dictionary
	var bone_names: Array = rotations.keys()
	bone_names.sort()
	for bone_v in bone_names:
		var bone := str(bone_v)
		var keys: Array = rotations[bone_v] as Array
		if keys.size() != times.size():
			push_error("%s: rotation %s keys %d != times %d" % [clip_name, bone, keys.size(), times.size()])
			continue
		var track := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(track, NodePath("%s:%s" % [TRACK_ROOT, bone]))
		anim.track_set_interpolation_type(track, Animation.INTERPOLATION_LINEAR)
		for i in range(keys.size()):
			var q: Array = keys[i] as Array
			anim.rotation_track_insert_key(
				track,
				float(times[i]),
				Quaternion(float(q[0]), float(q[1]), float(q[2]), float(q[3])).normalized()
			)
	var positions: Dictionary = clip.get("positions", {}) as Dictionary
	for bone_v in positions.keys():
		var bone2 := str(bone_v)
		var pkeys: Array = positions[bone_v] as Array
		if pkeys.size() != times.size():
			push_error("%s: position %s keys %d != times %d" % [clip_name, bone2, pkeys.size(), times.size()])
			continue
		var ptrack := anim.add_track(Animation.TYPE_POSITION_3D)
		anim.track_set_path(ptrack, NodePath("%s:%s" % [TRACK_ROOT, bone2]))
		anim.track_set_interpolation_type(ptrack, Animation.INTERPOLATION_LINEAR)
		for i in range(pkeys.size()):
			var p: Array = pkeys[i] as Array
			anim.position_track_insert_key(ptrack, float(times[i]), Vector3(float(p[0]), float(p[1]), float(p[2])))
	var attach: Dictionary = clip.get("weapon_attach", {}) as Dictionary
	if not attach.is_empty():
		var apos: Array = attach.get("positions", []) as Array
		var aquat: Array = attach.get("quaternions", []) as Array
		if apos.size() == times.size():
			var wtrack := anim.add_track(Animation.TYPE_POSITION_3D)
			anim.track_set_path(wtrack, NodePath(ATTACH_NODE))
			anim.track_set_interpolation_type(wtrack, Animation.INTERPOLATION_LINEAR)
			for i in range(apos.size()):
				var p2: Array = apos[i] as Array
				anim.position_track_insert_key(wtrack, float(times[i]), Vector3(float(p2[0]), float(p2[1]), float(p2[2])))
		if aquat.size() == times.size():
			var rtrack := anim.add_track(Animation.TYPE_ROTATION_3D)
			anim.track_set_path(rtrack, NodePath(ATTACH_NODE))
			anim.track_set_interpolation_type(rtrack, Animation.INTERPOLATION_LINEAR)
			# Right-multiply by a fixed +90 deg weapon-local Y mount offset so the
			# tracked quaternion stays away from the w=0 hemisphere boundary (the
			# raw shouldered yaw-180 quaternion sits at w~0 and flips hemisphere
			# between clips, corrupting AnimationTree blending). Runtime parents the
			# weapon model under WeaponAttach with local rotation -90 deg Y.
			var mount_q := Quaternion(Vector3(0.0, 1.0, 0.0), PI * 0.5).normalized()
			for i in range(aquat.size()):
				var q2: Array = aquat[i] as Array
				var qa := Quaternion(float(q2[0]), float(q2[1]), float(q2[2]), float(q2[3])).normalized()
				var qm: Quaternion = (qa * mount_q).normalized()
				anim.rotation_track_insert_key(rtrack, float(times[i]), qm)
	# Store timeline events as markers with unique names (event duplicates get a numeric suffix).
	var events: Array = clip.get("events", []) as Array
	var used: Dictionary = {}
	var used_times: Dictionary = {}
	for ev_v in events:
		var ev: Dictionary = ev_v as Dictionary
		var ename := str(ev.get("event", ""))
		if ename == "":
			continue
		var count: int = int(used.get(ename, 0)) + 1
		used[ename] = count
		var mname := ename if count == 1 else "%s_%d" % [ename, count]
		var mt := clampf(float(ev.get("t", 0.0)), 0.0, dur)
		# Godot Animation markers are keyed by time (one marker per timestamp):
		# nudge same-time companion events by 0.25 ms so both stay inspectable.
		var nudges := 0
		while used_times.has(snappedf(mt, 0.00001)) and nudges < 20:
			nudges += 1
			mt = clampf(mt + 0.00025, 0.0, dur)
		used_times[snappedf(mt, 0.00001)] = true
		anim.add_marker(StringName(mname), mt)
	return anim


func _parse_args(args: PackedStringArray) -> Dictionary:
	var src := ""
	var out := ""
	var i := 0
	while i < args.size():
		var arg: String = args[i]
		if arg == "--src" and i + 1 < args.size():
			src = args[i + 1]
			i += 1
		elif arg == "--out" and i + 1 < args.size():
			out = args[i + 1]
			i += 1
		else:
			return {"ok": false, "error": "unknown argument: %s" % arg}
		i += 1
	if src.is_empty() or out.is_empty():
		return {"ok": false, "error": "--src and --out are required"}
	return {"ok": true, "src": src, "out": out}
