extends "res://tests/framework/test_case.gd"

## Lightweight checks for the third-person animation drill prototype files,
## shared library clips, weapon_fit grip data and weapon/character assets.

func test_anim_drill_files_and_required_assets_exist() -> void:
	for path in [
		"res://lookdev/anim_drill/anim_drill.tscn",
		"res://lookdev/anim_drill/anim_drill.gd",
		"res://lookdev/anim_drill/anim_drill_actor.gd",
		"res://game/assets/eras/ww1/animations/ww1_animation_library.res",
		"res://game/assets/eras/ww1/animations/manifest.json",
		"res://game/assets/eras/ww1/characters/grip_poses.json",
		"res://game/assets/eras/ww1/characters/british/british_rifleman_lod0.glb",
		"res://game/assets/eras/ww1/characters/german/german_rifleman_lod0.glb",
		"res://game/assets/eras/ww1/weapons/smle_no1_mk3/smle_no1_mk3_lod0.glb",
		"res://game/assets/eras/ww1/weapons/gewehr_98/gewehr_98_lod0.glb",
	]:
		assert_true(FileAccess.file_exists(path), "missing anim drill file %s" % path)
	var lib: AnimationLibrary = load("res://game/assets/eras/ww1/animations/ww1_animation_library.res") as AnimationLibrary
	assert_is_not_null(lib)
	if lib != null:
		for clip in ["idle_unarmed", "walk_fwd", "jog_fwd", "crouch_idle", "crouch_walk_fwd"]:
			assert_true(lib.has_animation(StringName(clip)), "animation library missing %s" % clip)
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://game/assets/eras/ww1/characters/grip_poses.json"))
	assert_true(parsed is Dictionary)
	if parsed is Dictionary:
		var doc: Dictionary = parsed as Dictionary
		var wf: Dictionary = doc.get("weapon_fit", {}) as Dictionary
		for wid in ["smle_no1_mk3", "gewehr_98"]:
			assert_has(wf, wid)
			if wf.has(wid):
				var wd: Dictionary = wf[wid] as Dictionary
				for side in ["right", "left"]:
					assert_has(wd, side)
					if wd.has(side):
						var e: Dictionary = wd[side] as Dictionary
						assert_true((e.get("wrist_pos_m", []) as Array).size() == 3, "%s %s wrist" % [wid, side])
						assert_true((e.get("hand_rot_quat_xyzw", []) as Array).size() == 4, "%s %s quat" % [wid, side])
						assert_true(str(e.get("pose", "")) != "")
	var actor_src: String = FileAccess.get_file_as_string("res://lookdev/anim_drill/anim_drill_actor.gd")
	assert_true(actor_src.contains("AnimationNodeBlendSpace1D"))
	assert_true(actor_src.contains("apply_weapon_fit_arm"))
	assert_true(actor_src.contains("crouch_idle"))
