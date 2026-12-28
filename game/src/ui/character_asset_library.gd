class_name CharacterAssetLibrary
extends RefCounted

## Local catalogue for authored, rigged, PBR-textured character GLBs.
## Every asset is committed under res://game/assets/characters/ and loaded
## only through local res:// paths; no runtime downloads or vendor services.
## All six rigs share one 24-bone Mixamo-style humanoid skeleton with walk
## and run clips so time-traveling mercenary outfits can swap across eras.

const ASSET_ROOT: String = "res://game/assets/characters/"
const RIG_FAMILY: String = "grab3d_humanoid_24"
const BONE_COUNT: int = 24
const SKELETON_BONES: Array[String] = [
	"Hips", "LeftUpLeg", "LeftLeg", "LeftFoot", "LeftToeBase",
	"RightUpLeg", "RightLeg", "RightFoot", "RightToeBase",
	"Spine02", "Spine01", "Spine", "LeftShoulder", "LeftArm", "LeftForeArm",
	"LeftHand", "neck", "Head", "head_end", "headfront",
	"RightShoulder", "RightArm", "RightForeArm", "RightHand",
]
const ANIMATION_NAMES: Array[String] = ["walk", "run"]
const WEAPON_HAND_BONE: String = "RightHand"
const HAND_GRIP_OFFSET: Vector3 = Vector3(0.0, 0.028, 0.015)
const DEFAULT_HEIGHT_M: float = 1.8
const LICENSE_ID: String = "CC0-1.0"
const SOURCE_SITE: String = "https://grab3d.com"
const BUDGET_BYTES: int = 180 * 1024 * 1024

const CATALOG: Dictionary = {
	"female_soldier": {
		"display_name": "Female Field Soldier",
		"source_slug": "female-soldier",
		"path": "female_soldier/female_soldier.glb",
		"license_path": "female_soldier/LICENSE.txt",
		"manifest_path": "female_soldier/manifest.json",
		"source_page": "https://grab3d.com/models/characters/female-soldier/",
		"download_url": "https://grab3d.com/dl/female-soldier-rigged/female-soldier-rigged.glb",
		"license": "CC0-1.0",
		"author": "Grab3D",
		"origin": "ai_assisted_meshy_base_cleaned_in_blender",
		"height_m": 1.70,
		"triangles": 300000,
		"textures_px": 2048,
		"texture_maps": ["base_color", "normal", "metallic_roughness"],
		"bytes": 15095236,
		"sha256": "8cda1f60e5aa056cd2fc35ba38c0707f1fed8b2982349d7c2c951c2e0d8e325f",
		"gender": "female",
		"era_tags": ["modern", "era_agnostic", "wwii_repaint_ready"],
		"outfit_tags": ["tactical_infantry", "mercenary"],
	},
	"modern_soldier": {
		"display_name": "Modern Field Infantry",
		"source_slug": "soldier",
		"path": "modern_soldier/modern_soldier.glb",
		"license_path": "modern_soldier/LICENSE.txt",
		"manifest_path": "modern_soldier/manifest.json",
		"source_page": "https://grab3d.com/models/characters/soldier/",
		"download_url": "https://grab3d.com/dl/soldier-rigged/soldier-rigged.glb",
		"license": "CC0-1.0",
		"author": "Grab3D",
		"origin": "ai_assisted_meshy_base_cleaned_in_blender",
		"height_m": 1.80,
		"triangles": 278969,
		"textures_px": 2048,
		"texture_maps": ["base_color", "normal", "metallic_roughness"],
		"bytes": 13566236,
		"sha256": "b1f32017868a6f951c21c45b84646696431e6b4c813d563af37944123f673a59",
		"gender": "male",
		"era_tags": ["modern", "era_agnostic", "wwii_repaint_ready"],
		"outfit_tags": ["tactical_infantry", "mercenary"],
	},
	"female_pilot": {
		"display_name": "1940s Female Pilot",
		"source_slug": "female-pilot",
		"path": "female_pilot/female_pilot.glb",
		"license_path": "female_pilot/LICENSE.txt",
		"manifest_path": "female_pilot/manifest.json",
		"source_page": "https://grab3d.com/models/characters/female-pilot/",
		"download_url": "https://grab3d.com/dl/female-pilot-rigged/female-pilot-rigged.glb",
		"license": "CC0-1.0",
		"author": "Grab3D",
		"origin": "ai_assisted_meshy_base_cleaned_in_blender",
		"height_m": 1.72,
		"triangles": 300000,
		"textures_px": 4096,
		"texture_maps": ["base_color", "normal", "metallic_roughness"],
		"bytes": 14547796,
		"sha256": "43ae16b900c09edb0c6464f1157a5b9d4c6c3709c0e6634c18d4a1f0c4dc1c09",
		"gender": "female",
		"era_tags": ["wwii", "1940s", "period", "time_traveler_pool"],
		"outfit_tags": ["aviator_jacket", "flight_gear", "1940s"],
	},
	"mechanic": {
		"display_name": "Veteran Mechanic",
		"source_slug": "mechanic",
		"path": "mechanic/mechanic.glb",
		"license_path": "mechanic/LICENSE.txt",
		"manifest_path": "mechanic/manifest.json",
		"source_page": "https://grab3d.com/models/characters/mechanic/",
		"download_url": "https://grab3d.com/dl/mechanic-rigged/mechanic-rigged.glb",
		"license": "CC0-1.0",
		"author": "Grab3D",
		"origin": "ai_assisted_meshy_base_cleaned_in_blender",
		"height_m": 1.80,
		"triangles": 300000,
		"textures_px": 4096,
		"texture_maps": ["base_color", "normal", "metallic_roughness"],
		"bytes": 14341128,
		"sha256": "05142fc3469def0cf51d719b6f66b144e3737aa939f22f4f84f9a1a2f4992978",
		"gender": "male",
		"era_tags": ["wwii", "1940s", "period", "time_traveler_pool"],
		"outfit_tags": ["work_apron", "mechanic", "1940s"],
	},
	"jungle_explorer": {
		"display_name": "Jungle Explorer",
		"source_slug": "jungle-explorer",
		"path": "jungle_explorer/jungle_explorer.glb",
		"license_path": "jungle_explorer/LICENSE.txt",
		"manifest_path": "jungle_explorer/manifest.json",
		"source_page": "https://grab3d.com/models/characters/jungle-explorer/",
		"download_url": "https://grab3d.com/dl/jungle-explorer-rigged/jungle-explorer-rigged.glb",
		"license": "CC0-1.0",
		"author": "Grab3D",
		"origin": "ai_assisted_meshy_base_cleaned_in_blender",
		"height_m": 1.70,
		"triangles": 300000,
		"textures_px": 4096,
		"texture_maps": ["base_color", "normal", "metallic_roughness"],
		"bytes": 14314540,
		"sha256": "b3c869c2f9c1f7c9b043e015455262b6dffa834ffbc29ed30e44ffe7bc0fa332",
		"gender": "female",
		"era_tags": ["wwii", "1940s", "period", "time_traveler_pool"],
		"outfit_tags": ["field_explorer", "expedition", "1940s"],
	},
	"female_mechanic": {
		"display_name": "Workshop Mechanic",
		"source_slug": "female-mechanic",
		"path": "female_mechanic/female_mechanic.glb",
		"license_path": "female_mechanic/LICENSE.txt",
		"manifest_path": "female_mechanic/manifest.json",
		"source_page": "https://grab3d.com/models/characters/female-mechanic/",
		"download_url": "https://grab3d.com/dl/female-mechanic-rigged/female-mechanic-rigged.glb",
		"license": "CC0-1.0",
		"author": "Grab3D",
		"origin": "ai_assisted_meshy_base_cleaned_in_blender",
		"height_m": 1.70,
		"triangles": 300000,
		"textures_px": 4096,
		"texture_maps": ["base_color", "normal", "metallic_roughness"],
		"bytes": 14612292,
		"sha256": "253671b5eee8ea4b0b55f689d829f028996a99597c3a7cee5bf286f695300e71",
		"gender": "female",
		"era_tags": ["wwii", "1940s", "period", "time_traveler_pool"],
		"outfit_tags": ["work_coverall", "mechanic", "1940s"],
	},
	"fisherman": {
		"display_name": "Coastal Fisherman",
		"source_slug": "fisherman",
		"path": "fisherman/fisherman.glb",
		"license_path": "fisherman/LICENSE.txt",
		"manifest_path": "fisherman/manifest.json",
		"source_page": "https://grab3d.com/models/characters/fisherman/",
		"download_url": "https://grab3d.com/dl/fisherman-rigged/fisherman-rigged.glb",
		"license": "CC0-1.0",
		"author": "Grab3D",
		"origin": "ai_assisted_meshy_base_cleaned_in_blender",
		"height_m": 1.76,
		"triangles": 300000,
		"textures_px": 4096,
		"texture_maps": ["base_color", "normal", "metallic_roughness"],
		"bytes": 14512292,
		"sha256": "3986f102ad6828cd1b54c24cfda640dbab4b55d577f2c13eb4967bf8830b387a",
		"gender": "male",
		"era_tags": ["wwii", "1940s", "period", "time_traveler_pool"],
		"outfit_tags": ["knit_sweater", "fisherman", "1940s"],
	},
}

const CHARACTER_ERA_IDS: Array[String] = ["ww1"]
const ERA_CHARACTER_POOLS: Dictionary = {
	"ww1": {
		"label": "World War I (shared base fallback until trench character runtime integration)",
		"assets": ["female_pilot", "mechanic", "jungle_explorer", "female_mechanic", "fisherman"],
	},
}
const FALLBACK_MERC_ASSET: String = "mechanic"

const ERA_OVERLAYS: Dictionary = {
	"ww1": {
		"label": "1916 Somme field overlay",
		"wash": Color(0.78, 0.75, 0.65, 1.0),
		"accent": Color(0.72, 0.58, 0.28, 1.0),
		"notes": "Khaki and feldgrau wash over the shared mercenary base until authored WW1 character runtime integration. Trench kit and period weapons attach to the shared skeleton.",
	},
	"modern": {
		"label": "Modern tactical overlay",
		"wash": Color(0.92, 0.93, 0.90, 1.0),
		"accent": Color(0.45, 0.72, 0.82, 1.0),
		"notes": "Neutral tactical wash over the same base rig with modern weapon and gear overlays.",
	},
	"future": {
		"label": "Future time-traveler base",
		"wash": Color(1.0, 1.0, 1.0, 1.0),
		"accent": Color(0.25, 0.84, 0.78, 1.0),
		"notes": "Unmodified futuristic mercenary base look; era outfits tint or layer over it instead of replacing the rig.",
	},
	"ancient": {
		"label": "Ancient period overlay",
		"wash": Color(0.86, 0.79, 0.68, 1.0),
		"accent": Color(0.72, 0.52, 0.30, 1.0),
		"notes": "Warm hide and linen wash over the same base rig for pre-modern deployments.",
	},
}

const FEMALE_FIRST_NAMES: Array[String] = [
	"Ada", "Brenna", "Dagny", "Elsa", "Freya", "Greta", "Hilde", "Ingrid",
	"Kara", "Kestrel", "Maren", "Mira", "Nadia", "Petra", "Talia", "Vera",
]

static func asset_ids() -> Array[String]:
	var ids: Array[String] = []
	for key in CATALOG.keys():
		ids.append(str(key))
	ids.sort()
	return ids


static func has_asset(asset_id: String) -> bool:
	return CATALOG.has(asset_id)


static func entry(asset_id: String) -> Dictionary:
	return CATALOG.get(asset_id, {}) as Dictionary


static func scene_path(asset_id: String) -> String:
	if not CATALOG.has(asset_id):
		return ""
	return ASSET_ROOT + str((CATALOG[asset_id] as Dictionary).get("path", ""))


static func license_path(asset_id: String) -> String:
	if not CATALOG.has(asset_id):
		return ""
	return ASSET_ROOT + str((CATALOG[asset_id] as Dictionary).get("license_path", ""))


static func manifest_path(asset_id: String) -> String:
	if not CATALOG.has(asset_id):
		return ""
	return ASSET_ROOT + str((CATALOG[asset_id] as Dictionary).get("manifest_path", ""))


static func total_bytes() -> int:
	var total := 0
	for key in CATALOG.keys():
		total += int((CATALOG[key] as Dictionary).get("bytes", 0))
	return total


static func load_scene(asset_id: String) -> PackedScene:
	var path := scene_path(asset_id)
	if path == "" or not ResourceLoader.exists(path):
		return null
	var res: Resource = load(path)
	if res is PackedScene:
		return res as PackedScene
	return null


static func find_skeleton(root: Node) -> Skeleton3D:
	if root == null:
		return null
	if root is Skeleton3D:
		return root as Skeleton3D
	var found := root.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		return null
	return found[0] as Skeleton3D


static func find_animation_player(root: Node) -> AnimationPlayer:
	if root == null:
		return null
	if root is AnimationPlayer:
		return root as AnimationPlayer
	var found := root.find_children("*", "AnimationPlayer", true, false)
	if found.is_empty():
		return null
	return found[0] as AnimationPlayer


static func find_character_mesh(root: Node) -> MeshInstance3D:
	if root == null:
		return null
	if root is MeshInstance3D:
		return root as MeshInstance3D
	var found := root.find_children("*", "MeshInstance3D", true, false)
	if found.is_empty():
		return null
	return found[0] as MeshInstance3D


static func spawn_character(
	asset_id: String,
	target_height: float = DEFAULT_HEIGHT_M,
	initial_clip: String = "walk",
	hold_time: float = 0.0
) -> Dictionary:
	var scene := load_scene(asset_id)
	if scene == null:
		return {}
	var instance := scene.instantiate() as Node3D
	if instance == null:
		return {}
	var skeleton := find_skeleton(instance)
	var animation_player := find_animation_player(instance)
	var mesh_instance := find_character_mesh(instance)
	if skeleton == null or animation_player == null or mesh_instance == null:
		instance.free()
		return {}
	instance.name = "CharacterModel"
	var source_height := mesh_instance.get_aabb().size.y
	if source_height < 0.1:
		source_height = float(entry(asset_id).get("height_m", DEFAULT_HEIGHT_M))
	var applied_scale := 1.0
	if target_height > 0.1 and source_height > 0.1:
		applied_scale = target_height / source_height
		instance.scale = Vector3.ONE * applied_scale
	for anim_name in animation_player.get_animation_list():
		var anim := animation_player.get_animation(anim_name)
		if anim != null:
			anim.loop_mode = Animation.LOOP_LINEAR
	var clip := initial_clip
	if not animation_player.has_animation(clip):
		clip = str(ANIMATION_NAMES[0]) if animation_player.has_animation(str(ANIMATION_NAMES[0])) else ""
	if clip != "":
		animation_player.play(clip)
		animation_player.seek(hold_time, true)
		animation_player.pause()
	return {
		"asset_id": asset_id,
		"root": instance,
		"skeleton": skeleton,
		"animation_player": animation_player,
		"mesh": mesh_instance,
		"animations": animation_player.get_animation_list(),
		"source_height_m": source_height,
		"scale": applied_scale,
		"height_m": source_height * applied_scale,
		"clip": clip,
	}


static func apply_material(
	mesh_instance: MeshInstance3D,
	tint: Color = Color(1.0, 1.0, 1.0, 1.0),
	wetness: float = 0.0
) -> int:
	if mesh_instance == null or mesh_instance.mesh == null:
		return 0
	var mesh: Mesh = mesh_instance.mesh
	var applied := 0
	var wet := clampf(wetness, 0.0, 1.0)
	for surface_index in range(mesh.get_surface_count()):
		var source := mesh.surface_get_material(surface_index)
		if not (source is StandardMaterial3D):
			continue
		var src := source as StandardMaterial3D
		var mat := mesh_instance.get_surface_override_material(surface_index) as StandardMaterial3D
		if mat == null or str(mat.resource_name) != "authored_character":
			mat = src.duplicate() as StandardMaterial3D
			if mat == null:
				continue
			mat.resource_name = "authored_character"
			mesh_instance.set_surface_override_material(surface_index, mat)
		mat.albedo_color = Color(tint.r, tint.g, tint.b, 1.0)
		mat.roughness = clampf(src.roughness - wet * 0.13, 0.06, 1.0)
		mat.metallic = src.metallic
		mat.metallic_specular = 0.42 + wet * 0.10
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		applied += 1
	return applied


static func is_female_identity(merc: MercenaryData) -> bool:
	if merc == null:
		return false
	var first_name := merc.name.strip_edges().split(" ", false, 1)
	if first_name.size() > 0:
		return FEMALE_FIRST_NAMES.has(first_name[0])
	return false


static func origin_eras() -> Array[String]:
	return CHARACTER_ERA_IDS.duplicate()


static func era_pool(era_id: String) -> Array[String]:
	var result: Array[String] = []
	var entry_data: Variant = ERA_CHARACTER_POOLS.get(era_id, {})
	if typeof(entry_data) != TYPE_DICTIONARY:
		return result
	for raw_id in (entry_data as Dictionary).get("assets", []):
		var asset_id := str(raw_id)
		if CATALOG.has(asset_id):
			result.append(asset_id)
	return result


static func mercenary_era_for(merc: MercenaryData) -> String:
	if merc != null and merc.origin != null and CHARACTER_ERA_IDS.has(merc.origin.era_id):
		return merc.origin.era_id
	return CHARACTER_ERA_IDS[0] if not CHARACTER_ERA_IDS.is_empty() else "wwii"


static func mercenary_asset_for(merc: MercenaryData) -> String:
	if merc == null:
		return FALLBACK_MERC_ASSET
	var pool := era_pool(mercenary_era_for(merc))
	if pool.is_empty():
		return FALLBACK_MERC_ASSET
	var want_female := is_female_identity(merc)
	var candidates: Array[String] = []
	for asset_id in pool:
		var gender := str(entry(asset_id).get("gender", "unisex"))
		if (want_female and gender == "female") or (not want_female and gender == "male"):
			candidates.append(asset_id)
	if candidates.is_empty():
		candidates = pool
	var selection_seed := IdentityRules.seed_from_uuid("%s:%s" % [merc.merc_uuid, str(merc.kit.pattern_id) if merc.kit != null else "line"])
	return candidates[selection_seed % candidates.size()]


static func enemy_asset_for(_style: String, enemy_id: String) -> String:
	if enemy_id.to_lower().contains("female"):
		return "female_soldier"
	return "modern_soldier"


static func identity_tint(merc: MercenaryData) -> Color:
	if merc == null:
		return Color(1.0, 1.0, 1.0, 1.0)
	var palette_wash: Color = IdentityRules.uniform_color(IdentityRules.side_palette(EraContext.default_side())).lightened(0.55)
	var skin := IdentityRules.skin_color(merc.look.skin_tone if merc.look != null else "tan")
	var wash := palette_wash.lerp(skin, 0.16)
	return Color(1.0, 1.0, 1.0, 1.0).lerp(wash, 0.18)


static func first_person_palette_tint(merc: MercenaryData) -> Color:
	if merc == null:
		return Color(0.70, 0.68, 0.56, 1.0)
	return IdentityRules.uniform_color(IdentityRules.side_palette(EraContext.default_side())).lightened(0.24)


static func first_person_skin_tint(merc: MercenaryData) -> Color:
	if merc == null:
		return Color(0.76, 0.63, 0.53, 1.0)
	return IdentityRules.skin_color(merc.look.skin_tone if merc.look != null else "tan")


static func first_person_glove_tint(merc: MercenaryData) -> Color:
	if merc == null:
		return Color(0.45, 0.38, 0.28, 1.0)
	var base := Color(0.45, 0.38, 0.28, 1.0)
	match IdentityRules.pattern_gear_marker(str(merc.kit.pattern_id) if merc.kit != null else "line"):
		"ammo_bandolier":
			base = Color(0.42, 0.30, 0.20, 1.0)
		"armor_plate":
			base = Color(0.38, 0.40, 0.42, 1.0)
		"binoculars":
			base = Color(0.30, 0.26, 0.22, 1.0)
		"camo_veil":
			base = Color(0.34, 0.40, 0.27, 1.0)
		"medic_satchel":
			base = Color(0.62, 0.58, 0.46, 1.0)
		"radio_pack":
			base = Color(0.28, 0.30, 0.25, 1.0)
		"tool_pack":
			base = Color(0.40, 0.30, 0.20, 1.0)
		"demo_charges":
			base = Color(0.42, 0.25, 0.18, 1.0)
		_:
			base = Color(0.45, 0.38, 0.28, 1.0)
	var palette := IdentityRules.uniform_color(IdentityRules.side_palette(EraContext.default_side()))
	base = base.lerp(palette.darkened(0.12), 0.22)
	match str(merc.kit.pattern_id) if merc.kit != null else "line":
		"medic", "signaller":
			base = base.lightened(0.04)
		"sapper", "duelist":
			base = base.darkened(0.05)
		_:
			pass
	return base


static func first_person_arm_tint(merc: MercenaryData) -> Color:
	if merc == null:
		return Color(1.0, 1.0, 1.0, 1.0)
	var palette_wash: Color = IdentityRules.uniform_color(IdentityRules.side_palette(EraContext.default_side())).lightened(0.52)
	var tint := Color(1.0, 1.0, 1.0, 1.0).lerp(palette_wash, 0.30)
	var skin := IdentityRules.skin_color(merc.look.skin_tone if merc.look != null else "tan")
	tint = tint.lerp(skin, 0.08)
	match IdentityRules.pattern_gear_marker(str(merc.kit.pattern_id) if merc.kit != null else "line"):
		"armor_plate", "radio_pack":
			tint = tint.darkened(0.06)
		"camo_veil":
			tint = tint.lerp(Color(0.84, 0.88, 0.74, 1.0), 0.06)
		"medic_satchel":
			tint = tint.lerp(Color(0.95, 0.93, 0.88, 1.0), 0.04)
		_:
			pass
	match IdentityRules.helmet_variant_for_side(EraContext.default_side(), str(merc.kit.tier) if merc.kit != null else "issue"):
		"netted", "brodie_netted", "stahlhelm_netted":
			tint = tint.darkened(0.03)
		"field_cap":
			tint = tint.lightened(0.02)
		_:
			pass
	return Color(clampf(tint.r, 0.0, 1.0), clampf(tint.g, 0.0, 1.0), clampf(tint.b, 0.0, 1.0), 1.0)


static func enemy_tint(style: String, enemy_id: String) -> Color:
	var id_lower := enemy_id.to_lower()
	if id_lower.begins_with("ally"):
		if style == "officer":
			return Color(0.90, 0.90, 0.80, 1.0)
		return Color(0.86, 0.89, 0.78, 1.0)
	if "machine_gunner" in id_lower:
		return Color(0.80, 0.82, 0.72, 1.0)
	if style == "officer":
		return Color(0.78, 0.80, 0.78, 1.0)
	return Color(0.84, 0.86, 0.76, 1.0)


static func era_overlay_id(era: String) -> String:
	var key := era.to_lower()
	if key == "":
		return "modern"
	if "ww1" in key or "wwi" in key or "world_war_i" in key or "1916" in key or "somme" in key:
		return "ww1"
	if "wwii" in key or "ww2" in key or "world_war" in key or "194" in key:
		return "modern"
	if "future" in key or "sci" in key or "cyber" in key:
		return "future"
	if "ancient" in key or "medieval" in key or "roman" in key or "viking" in key:
		return "ancient"
	if "modern" in key or "cold" in key:
		return "modern"
	return "modern"


static func era_overlay(era: String) -> Dictionary:
	return ERA_OVERLAYS.get(era_overlay_id(era), ERA_OVERLAYS["modern"]) as Dictionary


static func era_tint(era: String, base_tint: Color = Color(1.0, 1.0, 1.0, 1.0)) -> Color:
	var wash := era_overlay(era).get("wash", Color(1.0, 1.0, 1.0, 1.0)) as Color
	return Color(base_tint.r * wash.r, base_tint.g * wash.g, base_tint.b * wash.b, 1.0)


static func outfit_summary(asset_id: String) -> String:
	var info := entry(asset_id)
	if info.is_empty():
		return "Unknown"
	var parts: Array[String] = []
	for tag in info.get("outfit_tags", []):
		parts.append(str(tag))
	return "%s (%s)" % [str(info.get("display_name", asset_id)), ", ".join(parts)]


static func transform_in_space(node: Node3D, ancestor: Node3D) -> Transform3D:
	if node == null or ancestor == null:
		return Transform3D.IDENTITY
	var to_ancestor := Transform3D.IDENTITY
	var current: Node = node
	while current != null and current != ancestor:
		if current is Node3D:
			to_ancestor = (current as Node3D).transform * to_ancestor
		current = current.get_parent()
	if current != ancestor:
		return Transform3D.IDENTITY
	return to_ancestor


static func bone_local_pose(skeleton: Skeleton3D, bone_index: int) -> Transform3D:
	if skeleton == null or bone_index < 0 or bone_index >= skeleton.get_bone_count():
		return Transform3D.IDENTITY
	var basis := Basis(skeleton.get_bone_pose_rotation(bone_index)).scaled(
		skeleton.get_bone_pose_scale(bone_index)
	)
	return Transform3D(basis, skeleton.get_bone_pose_position(bone_index))


static func bone_pose_global(skeleton: Skeleton3D, bone_index: int) -> Transform3D:
	if skeleton == null or bone_index < 0 or bone_index >= skeleton.get_bone_count():
		return Transform3D.IDENTITY
	var chain: Array[int] = []
	var walk := bone_index
	while walk >= 0:
		chain.append(walk)
		walk = skeleton.get_bone_parent(walk)
	chain.reverse()
	var result := Transform3D.IDENTITY
	for idx in chain:
		result = result * bone_local_pose(skeleton, idx)
	return result


static func bone_transform_in_space(skeleton: Skeleton3D, ancestor: Node3D, bone_name: String) -> Transform3D:
	if skeleton == null or ancestor == null:
		return Transform3D.IDENTITY
	var bone_index := skeleton.find_bone(bone_name)
	if bone_index < 0:
		return Transform3D.IDENTITY
	var to_ancestor := transform_in_space(skeleton, ancestor)
	var current: Node = skeleton
	while current != null and current != ancestor:
		current = current.get_parent()
	if current != ancestor:
		return Transform3D.IDENTITY
	return to_ancestor * bone_pose_global(skeleton, bone_index)


static func hand_anchor_in_space(skeleton: Skeleton3D, ancestor: Node3D, bone_name: String = WEAPON_HAND_BONE) -> Vector3:
	if skeleton == null or ancestor == null:
		return Vector3.ZERO
	var bone_index := skeleton.find_bone(bone_name)
	if bone_index < 0:
		return Vector3.ZERO
	var to_ancestor := transform_in_space(skeleton, ancestor)
	var current: Node = skeleton
	while current != null and current != ancestor:
		current = current.get_parent()
	if current != ancestor:
		return Vector3.ZERO
	return (to_ancestor * bone_pose_global(skeleton, bone_index)).origin
