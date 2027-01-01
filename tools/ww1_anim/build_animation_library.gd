extends SceneTree

## Build the retained-mode Godot AnimationLibrary from the retarget JSON.
##
## Usage:
##   godot --headless --path <repo> --script res://tools/ww1_anim/build_animation_library.gd -- \
##       --src <absolute path to retargeted_ual.json> \
##       --out res://game/assets/eras/ww1/animations/ww1_animation_library.res

const TRACK_ROOT := "Armature/Skeleton3D"


func _initialize() -> void:
	var args: Dictionary = _parse_args(OS.get_cmdline_user_args())
	if not bool(args["ok"]):
		push_error(str(args["error"]))
		quit(2)
		return
	var src_path := str(args["src"])
	var out_path := str(args["out"])
	var file := FileAccess.open(src_path, FileAccess.READ)
	if file == null:
		push_error("cannot open retarget JSON: %s" % src_path)
		quit(1)
		return
	var doc: Variant = JSON.parse_string(file.get_as_text())
	if not (doc is Dictionary):
		push_error("retarget JSON did not parse to a Dictionary")
		quit(1)
		return
	var result: Dictionary = doc
	var fps := int(result.get("fps", 30))
	var clips: Dictionary = result.get("clips", {})
	var library := AnimationLibrary.new()
	var clip_names: Array = clips.keys()
	clip_names.sort()
	for clip_name in clip_names:
		var clip: Dictionary = clips[clip_name]
		var anim := _build_animation(str(clip_name), clip, fps)
		var err := library.add_animation(StringName(clip_name), anim)
		if err != OK:
			push_error("failed to add animation %s: %d" % [clip_name, err])
			quit(1)
			return
	var abs_out := ProjectSettings.globalize_path(out_path)
	DirAccess.make_dir_recursive_absolute(abs_out.get_base_dir())
	var save_err := ResourceSaver.save(library, out_path)
	if save_err != OK:
		push_error("failed to save %s: %d" % [out_path, save_err])
		quit(1)
		return
	print("ANIMLIB_WRITTEN %s clips=%d bytes=%d" % [out_path, clip_names.size(), FileAccess.get_file_as_bytes(out_path).size()])
	quit(0)


func _build_animation(clip_name: String, clip: Dictionary, fps: int) -> Animation:
	var anim := Animation.new()
	anim.resource_name = clip_name
	anim.length = float(clip.get("duration", 0.0))
	anim.loop_mode = Animation.LOOP_LINEAR if bool(clip.get("loop", false)) else Animation.LOOP_NONE
	anim.step = 1.0 / float(fps)
	var rotations: Dictionary = clip.get("rotations", {})
	var positions: Dictionary = clip.get("positions", {})
	var bone_names: Array = rotations.keys()
	bone_names.sort()
	var frames := int(clip.get("frame_count", 0))
	for bone in bone_names:
		var keys: Array = rotations[bone]
		if keys.size() != frames:
			push_error("%s: rotation track %s has %d keys, expected %d" % [clip_name, bone, keys.size(), frames])
			continue
		var track := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(track, NodePath("%s:%s" % [TRACK_ROOT, bone]))
		anim.track_set_interpolation_type(track, Animation.INTERPOLATION_LINEAR)
		for i in range(frames):
			var q: Array = keys[i]
			anim.rotation_track_insert_key(
				track,
				float(i) / float(fps),
				Quaternion(float(q[0]), float(q[1]), float(q[2]), float(q[3])).normalized()
			)
	var pos_bones: Array = positions.keys()
	pos_bones.sort()
	for bone in pos_bones:
		var pkeys: Array = positions[bone]
		if pkeys.size() != frames:
			push_error("%s: position track %s has %d keys, expected %d" % [clip_name, bone, pkeys.size(), frames])
			continue
		var track := anim.add_track(Animation.TYPE_POSITION_3D)
		anim.track_set_path(track, NodePath("%s:%s" % [TRACK_ROOT, bone]))
		anim.track_set_interpolation_type(track, Animation.INTERPOLATION_LINEAR)
		for i in range(frames):
			var p: Array = pkeys[i]
			anim.position_track_insert_key(track, float(i) / float(fps), Vector3(float(p[0]), float(p[1]), float(p[2])))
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
