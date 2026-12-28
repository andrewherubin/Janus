extends "res://tests/framework/test_case.gd"

## Local committed character GLB catalogue, licenses, rig metadata and actor adapter.

const EXPECTED_ASSETS: Array[String] = [
	"female_mechanic", "female_pilot", "female_soldier", "fisherman",
	"jungle_explorer", "mechanic", "modern_soldier",
]
const WWII_ERA_POOL: Array[String] = [
	"female_pilot", "mechanic", "jungle_explorer", "female_mechanic", "fisherman",
]


func _find_bone_name_index(skeleton: Skeleton3D, bone_name: String) -> int:
	for i in range(skeleton.get_bone_count()):
		if skeleton.get_bone_name(i) == bone_name:
			return i
	return -1


func test_catalog_manifest_licenses_local_files_and_size_budget() -> void:
	var ids := CharacterAssetLibrary.asset_ids()
	assert_eq(ids, EXPECTED_ASSETS)
	assert_false(CharacterAssetLibrary.has_asset("cyberpunk_merc"), "cyborg/sci-fi assets are not part of the roster")
	assert_false(CharacterAssetLibrary.has_asset("sci_fi_soldier"), "sci-fi armor is not part of the roster")
	assert_false(CharacterAssetLibrary.has_asset("missing_asset"))
	assert_eq(CharacterAssetLibrary.origin_eras(), ["ww1"] as Array[String])
	assert_eq(CharacterAssetLibrary.era_pool("ww1"), WWII_ERA_POOL)
	assert_eq(CharacterAssetLibrary.scene_path("missing_asset"), "")
	assert_eq(CharacterAssetLibrary.license_path("missing_asset"), "")
	assert_eq(CharacterAssetLibrary.manifest_path("missing_asset"), "")
	assert_is_null(CharacterAssetLibrary.load_scene("missing_asset"))
	assert_true(CharacterAssetLibrary.entry("missing_asset").is_empty())
	assert_eq(CharacterAssetLibrary.outfit_summary("missing_asset"), "Unknown")

	var actual_total := 0
	for asset_id in EXPECTED_ASSETS:
		var info := CharacterAssetLibrary.entry(asset_id)
		assert_false(info.is_empty(), "catalog entry missing for %s" % asset_id)
		assert_eq(str(info.get("license", "")), "CC0-1.0")
		assert_eq(str(info.get("author", "")), "Grab3D")
		assert_true(str(info.get("source_page", "")).begins_with(CharacterAssetLibrary.SOURCE_SITE))
		assert_true(str(info.get("download_url", "")).begins_with(CharacterAssetLibrary.SOURCE_SITE))
		assert_false((info.get("era_tags", []) as Array).is_empty(), "%s should declare era tags" % asset_id)
		assert_false((info.get("outfit_tags", []) as Array).is_empty(), "%s should declare outfit tags" % asset_id)

		var scene_path := CharacterAssetLibrary.scene_path(asset_id)
		var license_path := CharacterAssetLibrary.license_path(asset_id)
		var manifest_path := CharacterAssetLibrary.manifest_path(asset_id)
		assert_true(scene_path.begins_with("res://game/assets/characters/"), "scene path must stay local for %s" % asset_id)
		assert_false(scene_path.begins_with("http"), "scene path must not be remote for %s" % asset_id)
		assert_true(license_path.begins_with("res://game/assets/characters/"))
		assert_true(manifest_path.begins_with("res://game/assets/characters/"))
		assert_true(FileAccess.file_exists(scene_path), "missing GLB for %s" % asset_id)
		assert_true(FileAccess.file_exists(license_path), "missing LICENSE.txt for %s" % asset_id)
		assert_true(FileAccess.file_exists(manifest_path), "missing manifest.json for %s" % asset_id)

		var license_text := FileAccess.get_file_as_string(license_path)
		assert_true(license_text.contains("CC0 1.0 Universal"), "CC0 license text missing for %s" % asset_id)
		assert_true(license_text.contains("Grab3D"), "licensor name missing for %s" % asset_id)
		assert_true(license_text.contains("creativecommons.org/publicdomain/zero/1.0"), "license URL missing for %s" % asset_id)
		var manifest_text := FileAccess.get_file_as_string(manifest_path)
		var manifest: Variant = JSON.parse_string(manifest_text)
		assert_true(manifest is Dictionary, "manifest should be valid JSON for %s" % asset_id)
		if manifest is Dictionary:
			assert_eq(str((manifest as Dictionary).get("slug", "")), str(info.get("source_slug", "")))
			var extras: Dictionary = (manifest as Dictionary).get("extras", {}) as Dictionary
			assert_eq(str(extras.get("license", "")), "CC0-1.0")
			assert_eq(str(extras.get("source", "")), "grab3d.com")

		var bytes := FileAccess.get_file_as_bytes(scene_path)
		actual_total += bytes.size()
		assert_eq(bytes.size(), int(info.get("bytes", 0)), "committed GLB byte size drifted for %s" % asset_id)
		assert_greater(bytes.size(), 10 * 1024 * 1024, "expected high-detail GLB for %s" % asset_id)
		assert_eq(FileAccess.get_sha256(scene_path), str(info.get("sha256", "")), "committed GLB hash drifted for %s" % asset_id)
		assert_eq(bytes.decode_u32(0), 0x46546C67, "GLB magic header expected for %s" % asset_id)
		assert_eq(bytes.decode_u32(4), 2, "glTF 2.0 expected for %s" % asset_id)
		assert_eq(bytes.decode_u32(8), bytes.size(), "GLB header length should match file size for %s" % asset_id)
		assert_greater_equal(int(info.get("triangles", 0)), 200000, "high-detail triangle budget expected for %s" % asset_id)
		assert_greater_equal(int(info.get("textures_px", 0)), 2048, "PBR texture size expected for %s" % asset_id)
		assert_eq((info.get("texture_maps", []) as Array).size(), 3)
	assert_eq(actual_total, CharacterAssetLibrary.total_bytes())
	assert_less_equal(actual_total, CharacterAssetLibrary.BUDGET_BYTES, "character asset budget exceeded")
	assert_less_equal(actual_total, 100 * 1024 * 1024, "character asset footprint should stay compact")


func test_spawn_character_rig_metadata_scale_and_clips() -> void:
	for asset_id in EXPECTED_ASSETS:
		var rig := CharacterAssetLibrary.spawn_character(asset_id, CharacterAssetLibrary.DEFAULT_HEIGHT_M, "walk")
		assert_false(rig.is_empty(), "spawn should succeed for %s" % asset_id)
		if rig.is_empty():
			continue
		assert_eq(str(rig.get("asset_id", "")), asset_id)
		var root := rig.get("root") as Node3D
		var skeleton := rig.get("skeleton") as Skeleton3D
		var player := rig.get("animation_player") as AnimationPlayer
		var mesh_instance := rig.get("mesh") as MeshInstance3D
		assert_is_not_null(root)
		assert_is_not_null(skeleton)
		assert_is_not_null(player)
		assert_is_not_null(mesh_instance)
		if root == null or skeleton == null or player == null or mesh_instance == null:
			continue
		assert_eq(skeleton.get_bone_count(), CharacterAssetLibrary.BONE_COUNT)
		for bone_name in CharacterAssetLibrary.SKELETON_BONES:
			assert_greater_equal(_find_bone_name_index(skeleton, bone_name), 0, "%s is missing bone %s" % [asset_id, bone_name])
		assert_eq(skeleton.get_bone_parent(0), -1, "Hips should be the root bone")
		assert_eq(skeleton.get_bone_name(0), "Hips")
		var clips: Array[String] = []
		for clip_name in player.get_animation_list():
			clips.append(str(clip_name))
		for expected_clip in CharacterAssetLibrary.ANIMATION_NAMES:
			assert_true(clips.has(expected_clip), "%s should include %s animation" % [asset_id, expected_clip])
		assert_false(player.is_playing(), "deterministic adapter holds clips paused for manual seeking")
		var walk_anim := player.get_animation("walk")
		var run_anim := player.get_animation("run")
		assert_is_not_null(walk_anim)
		assert_is_not_null(run_anim)
		if walk_anim != null:
			assert_less(walk_anim.length, 2.0)
			assert_true(walk_anim.loop_mode == Animation.LOOP_LINEAR, "walk clip should loop")
		if run_anim != null:
			assert_true(run_anim.loop_mode == Animation.LOOP_NONE or run_anim.loop_mode == Animation.LOOP_LINEAR)
			assert_less(run_anim.length, 2.0)
		var bounds := mesh_instance.get_aabb()
		assert_greater(bounds.size.y, 1.5, "%s should be an upright Y-up humanoid" % asset_id)
		assert_less(bounds.size.y, 2.0)
		assert_greater(bounds.size.y, bounds.size.x, "%s should be taller than wide" % asset_id)
		assert_in_delta(bounds.position.y, 0.0, 0.02, "%s feet should sit at local origin" % asset_id)
		assert_greater_equal(mesh_instance.mesh.get_surface_count(), 1)
		var material := mesh_instance.mesh.surface_get_material(0) as StandardMaterial3D
		assert_is_not_null(material, "%s should embed a PBR StandardMaterial3D" % asset_id)
		if material != null:
			assert_is_not_null(material.albedo_texture, "%s needs base color map" % asset_id)
			assert_is_not_null(material.normal_texture, "%s needs normal map" % asset_id)
			assert_is_not_null(material.roughness_texture, "%s needs roughness map" % asset_id)
			assert_is_not_null(material.metallic_texture, "%s needs metallic map" % asset_id)
			assert_true(material.normal_enabled)
		assert_in_delta(float(rig.get("height_m", 0.0)), CharacterAssetLibrary.DEFAULT_HEIGHT_M, 0.02, "%s should normalize to 1.8 m" % asset_id)
		assert_in_delta(float(rig.get("source_height_m", 0.0)), float(CharacterAssetLibrary.entry(asset_id).get("height_m", 0.0)), 0.03)
		root.free()

	var invalid := CharacterAssetLibrary.spawn_character("missing_asset")
	assert_true(invalid.is_empty())
	assert_is_null(CharacterAssetLibrary.load_scene("missing_asset"))


func test_character_actor_adapter_animation_and_material_behaviour() -> void:
	var actor := CharacterActor.new()
	assert_false(actor.is_valid_actor())
	assert_false(actor.setup("missing_asset"))
	assert_true(actor.get_clip_names().is_empty())
	actor.show_animation("walk", 0.2)
	actor.pose_locomotion(0.3, 1.5)
	assert_eq(actor.get_current_time(), 0.0)
	assert_true(actor.setup("modern_soldier", CharacterAssetLibrary.DEFAULT_HEIGHT_M, "walk"))
	assert_true(actor.is_valid_actor())
	assert_eq(actor.asset_id, "modern_soldier")
	assert_true(actor.get_clip_names().has("walk"))
	assert_true(actor.has_clip("run"))
	assert_false(actor.has_clip("idle"))
	assert_eq(actor.current_clip, "walk")
	var applied := actor.set_tint(Color(0.9, 0.92, 0.84, 1.0), 0.8)
	assert_eq(applied, 1)
	var tinted := actor.mesh_instance.get_surface_override_material(0) as StandardMaterial3D
	assert_is_not_null(tinted)
	if tinted != null:
		assert_eq(tinted.albedo_color, Color(0.9, 0.92, 0.84, 1.0))
		assert_less(tinted.roughness, 1.0, "wetness should gloss the authored PBR material")
		assert_is_not_null(tinted.albedo_texture)
		assert_is_not_null(tinted.normal_texture)
		assert_is_not_null(tinted.roughness_texture)
		assert_is_not_null(tinted.metallic_texture)
	actor.advance_showcase(0.25, "walk")
	assert_greater(actor.get_current_time(), 0.2, "showcase should advance walk playback")
	assert_eq(actor.current_clip, "walk")
	actor.advance_showcase(0.25, "run")
	assert_eq(actor.current_clip, "run")
	actor.advance_showcase(0.25, "idle")
	assert_eq(actor.current_clip, "walk", "idle holds the neutral walk frame when no idle clip exists")
	assert_in_delta(actor.get_current_time(), 0.0, 0.001)
	actor.pose_locomotion(0.5, 0.0)
	assert_eq(actor.current_clip, "walk")
	actor.pose_locomotion(0.5, 1.5)
	assert_eq(actor.current_clip, "walk")
	assert_greater(actor.get_current_time(), 0.0)
	actor.pose_locomotion(0.25, 3.4)
	assert_eq(actor.current_clip, "run")
	actor.clear()
	assert_false(actor.is_valid_actor())
	assert_is_null(actor.mesh_instance)
	assert_eq(actor.asset_id, "")
	actor.free()

	assert_eq(CharacterAssetLibrary.apply_material(null, Color.WHITE, 0.0), 0)
	var bare := MeshInstance3D.new()
	assert_eq(CharacterAssetLibrary.apply_material(bare, Color.WHITE, 0.0), 0)
	bare.free()


func test_mercenary_and_enemy_variant_mapping_tints_and_era_overlays() -> void:
	var male := MercenaryData.new("variant-male-line")
	male.name = "Nolan Frost"
	male.origin.era_id = "ww1"
	male.kit.pattern_id = "line"
	var first := CharacterAssetLibrary.mercenary_asset_for(male)
	assert_eq(first, CharacterAssetLibrary.mercenary_asset_for(male), "variant selection should be deterministic")
	assert_true(first in ["mechanic", "fisherman"], "male mercenaries draw from the WW1 fallback pool")
	assert_false(CharacterAssetLibrary.is_female_identity(male))
	assert_eq(CharacterAssetLibrary.mercenary_era_for(male), "ww1")

	var male_specialist := MercenaryData.new("variant-male-spec")
	male_specialist.name = "Bastian Kane"
	male_specialist.origin.era_id = "ww1"
	male_specialist.kit.pattern_id = "marksman"
	assert_true(CharacterAssetLibrary.mercenary_asset_for(male_specialist) in ["mechanic", "fisherman"])

	var female := MercenaryData.new("variant-female-support")
	female.name = "Ada Ashby"
	female.origin.era_id = "ww1"
	female.kit.pattern_id = "signaller"
	assert_true(CharacterAssetLibrary.is_female_identity(female))
	var female_asset := CharacterAssetLibrary.mercenary_asset_for(female)
	assert_true(female_asset in ["female_pilot", "jungle_explorer", "female_mechanic"])
	assert_eq(CharacterAssetLibrary.mercenary_asset_for(null), "mechanic")
	assert_false(CharacterAssetLibrary.is_female_identity(null))
	assert_eq(CharacterAssetLibrary.mercenary_era_for(null), "ww1")

	var seen: Dictionary = {}
	var names := ["Ada Ashby", "Nolan Frost", "Greta Kane", "Bastian Voss", "Nadia Falk", "Elias Ward", "Vera Pike", "Hugo Grimm"]
	for i in range(16):
		var merc := MercenaryData.new("merc-%04d" % i)
		merc.name = str(names[i % names.size()])
		merc.origin.era_id = "ww1"
		merc.origin.origin_id = str(IdentityRules.ORIGIN_IDS[i % IdentityRules.ORIGIN_IDS.size()])
		merc.kit.pattern_id = str(MercenaryData.V4_PATTERNS[i % MercenaryData.V4_PATTERNS.size()])
		assert_eq(CharacterAssetLibrary.mercenary_era_for(merc), "ww1", "only the WW1 era pool is enabled currently")
		var asset_id := CharacterAssetLibrary.mercenary_asset_for(merc)
		assert_true(CharacterAssetLibrary.has_asset(asset_id))
		assert_true(WWII_ERA_POOL.has(asset_id), "mercenary portraits should draw from the era pool")
		assert_true(CharacterAssetLibrary.entry(asset_id).get("era_tags", []).has("period"))
		seen[asset_id] = true
	assert_greater_equal(seen.size(), 4, "roster variety should span multiple period character models")

	male.look.skin_tone = "fair"
	var tint_fair := CharacterAssetLibrary.identity_tint(male)
	male.look.skin_tone = "deep"
	var tint_deep := CharacterAssetLibrary.identity_tint(male)
	assert_ne(tint_fair, tint_deep, "skin tone should shift the authored material wash")
	assert_ne(tint_deep, Color(1.0, 1.0, 1.0, 1.0))
	assert_eq(CharacterAssetLibrary.identity_tint(null), Color(1.0, 1.0, 1.0, 1.0))

	assert_eq(CharacterAssetLibrary.enemy_asset_for("enemy", "german_soldier"), "modern_soldier")
	assert_eq(CharacterAssetLibrary.enemy_asset_for("officer", "german_sergeant"), "modern_soldier")
	assert_eq(CharacterAssetLibrary.enemy_asset_for("enemy", "female_guard"), "female_soldier")
	var german_tint := CharacterAssetLibrary.enemy_tint("enemy", "german_soldier")
	var ally_tint := CharacterAssetLibrary.enemy_tint("enemy", "ally_soldier")
	var officer_tint := CharacterAssetLibrary.enemy_tint("officer", "german_sergeant")
	var gunner_tint := CharacterAssetLibrary.enemy_tint("enemy", "german_machine_gunner")
	assert_ne(german_tint, ally_tint)
	assert_ne(german_tint, officer_tint)
	assert_ne(german_tint, gunner_tint)

	var ww1 := CharacterAssetLibrary.era_overlay("WW1")
	assert_eq(CharacterAssetLibrary.era_overlay_id("ww1_1916"), "ww1")
	assert_eq(CharacterAssetLibrary.era_overlay_id("modern"), "modern")
	assert_eq(CharacterAssetLibrary.era_overlay_id("future_2077"), "future")
	assert_eq(CharacterAssetLibrary.era_overlay_id("medieval"), "ancient")
	assert_eq(CharacterAssetLibrary.era_overlay_id(""), "modern")
	assert_true(str(ww1.get("label", "")).contains("1916"))
	assert_true(str(ww1.get("notes", "")).contains("mercenary base"))
	var future := CharacterAssetLibrary.era_overlay("future")
	assert_ne(ww1.get("accent"), future.get("accent"))
	var ww1_tint := CharacterAssetLibrary.era_tint("ww1")
	var future_tint := CharacterAssetLibrary.era_tint("future", Color(0.9, 0.9, 0.9, 1.0))
	assert_ne(ww1_tint, future_tint)
	assert_true(CharacterAssetLibrary.outfit_summary("female_pilot").contains("aviator_jacket"))
	assert_true(CharacterAssetLibrary.outfit_summary("mechanic").contains("work_apron"))


func test_hand_anchor_in_space_tracks_right_hand_bone() -> void:
	var actor := CharacterActor.new()
	assert_true(actor.setup("modern_soldier", CharacterAssetLibrary.DEFAULT_HEIGHT_M, "walk"))
	actor.pose_locomotion(0.0, 0.0)
	var anchor := CharacterAssetLibrary.hand_anchor_in_space(actor.skeleton, actor)
	assert_less(anchor.x, -0.1, "right hand should sit on the model's right side")
	assert_greater(anchor.y, 0.5)
	assert_less(anchor.y, 1.2)
	actor.pose_locomotion(0.35, 1.8)
	var moved := CharacterAssetLibrary.hand_anchor_in_space(actor.skeleton, actor)
	assert_greater(anchor.distance_to(moved), 0.02, "hand anchor should follow the walk pose")
	assert_eq(CharacterAssetLibrary.hand_anchor_in_space(null, actor), Vector3.ZERO)
	assert_eq(CharacterAssetLibrary.hand_anchor_in_space(actor.skeleton, null), Vector3.ZERO)
	assert_eq(CharacterAssetLibrary.hand_anchor_in_space(actor.skeleton, actor, "MissingBone"), Vector3.ZERO)
	var unrelated := Node3D.new()
	assert_eq(CharacterAssetLibrary.hand_anchor_in_space(actor.skeleton, unrelated), Vector3.ZERO)
	unrelated.free()
	actor.free()
