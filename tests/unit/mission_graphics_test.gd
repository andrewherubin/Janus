extends "res://tests/framework/test_case.gd"

## Grounded-realism upgrade checks: Forward+ project settings, environment
## post-processing, weather presets/particles, material wetness, weapon ADS and
## rig animation, impact decals/transients and capped ambient battle events.

const MissionScript = preload("res://game/src/ui/mission.gd")
const TEXTURE_DIR := "res://game/assets/textures/"


func _new_mission() -> Variant:
	return MissionScript.new()


func _find_env(mission: Node) -> WorldEnvironment:
	for child in mission.get_children():
		if child is WorldEnvironment:
			return child as WorldEnvironment
	return null


func _color_luma(color: Color) -> float:
	return color.r + color.g + color.b


func _find_material(mesh: Mesh, mat_name: String) -> StandardMaterial3D:
	for i in range(mesh.get_surface_count()):
		var mat = mesh.surface_get_material(i)
		if mat is StandardMaterial3D and str((mat as StandardMaterial3D).resource_name) == mat_name:
			return mat as StandardMaterial3D
	return null


func test_project_uses_forward_plus_and_realism_quality_settings():
	assert_eq(str(ProjectSettings.get_setting("rendering/renderer/rendering_method")), "forward_plus")
	assert_ne(str(ProjectSettings.get_setting("rendering/renderer/rendering_method.mobile")), "gl_compatibility")
	var features: PackedStringArray = ProjectSettings.get_setting("application/config/features")
	assert_true(features.has("Forward Plus"), "project feature tag should advertise Forward Plus")
	assert_greater_equal(int(ProjectSettings.get_setting("rendering/anti_aliasing/quality/screen_space_aa")), 1)
	assert_greater_equal(int(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/size")), 2048)
	assert_greater_equal(int(ProjectSettings.get_setting("rendering/environment/ssao/quality")), 1)
	var shader_path := "res://game/shaders/post_process.gdshader"
	assert_true(ResourceLoader.exists(shader_path), "post-process shader resource should exist")
	var shader_res = load(shader_path)
	assert_true(shader_res is Shader, "post-process shader should import as Shader")
	if shader_res is Shader:
		assert_true((shader_res as Shader).code.contains("hint_screen_texture"))
		assert_true((shader_res as Shader).code.contains("vignette_strength"))


func test_environment_enables_forward_post_processing_within_budget():
	var mission: Variant = _new_mission()
	var palette: Dictionary = mission._environment_palette("wwii")
	mission._build_environment(palette)
	var env_node := _find_env(mission)
	assert_is_not_null(env_node)
	if env_node != null:
		var env: Environment = env_node.environment
		assert_false(env.ssao_enabled, "SSAO stays off on the reference GPU frame budget (PBR/terrain AO carries contact shading)")
		assert_greater(env.ssao_intensity, 0.5)
		assert_less_equal(env.ssao_intensity, 4.0)
		assert_true(env.glow_enabled, "restrained glow should lift lamps/embers/muzzle flashes")
		assert_less_equal(env.glow_intensity, 0.8)
		assert_less_equal(env.glow_bloom, 0.15)
		assert_true(env.volumetric_fog_enabled, "volumetric fog should carry low sun haze")
		assert_greater_equal(env.volumetric_fog_density, 0.0004)
		assert_less_equal(env.volumetric_fog_density, 0.01)
		assert_greater_equal(env.volumetric_fog_length, 500.0)
		assert_greater(env.fog_height_density, 0.0, "height fog should hug the ground")
		assert_false(env.ssr_enabled, "SSR stays off on the reference GPU budget")
		assert_false(env.ssil_enabled, "SSIL stays off on the reference GPU budget")
		assert_false(env.sdfgi_enabled, "SDFGI stays off on the reference GPU budget")
		assert_true(env.sky != null)
		if env.sky != null:
			assert_greater_equal(env.sky.radiance_size, Sky.RADIANCE_SIZE_128)
	for child in mission.get_children():
		if child is DirectionalLight3D:
			if str(child.name) == "Sun":
				var sun := child as DirectionalLight3D
				assert_greater_equal(sun.shadow_blur, 1.5)
				assert_less_equal(sun.directional_shadow_max_distance, 130.0)
				assert_greater(sun.light_volumetric_fog_energy, 0.5)
	mission.free()


func test_weather_presets_are_deterministic_muted_and_modulate_palette():
	var mission: Variant = _new_mission()
	var defs: Dictionary = mission._weather_preset_defs()
	assert_greater_equal(defs.size(), 3, "at least three atmosphere presets should exist")
	for preset_id in defs.keys():
		var preset: Dictionary = defs[preset_id]
		for key in ["wetness", "rain_amount", "fog_density_scale", "fog_color", "sun_tint", "sun_energy_scale", "ambient_scale", "volumetric_density", "mist_density", "wind", "vignette", "grain", "desaturate", "contrast"]:
			assert_true(preset.has(key), "weather preset %s missing %s" % [str(preset_id), key])
		assert_true(float(preset["wetness"]) >= 0.0 and float(preset["wetness"]) <= 1.0)
		assert_true(float(preset["vignette"]) >= 0.1 and float(preset["vignette"]) <= 0.4)
		assert_true(float(preset["grain"]) <= 0.06)
		assert_true(float(preset["volumetric_density"]) <= 0.03)
		var fog_color: Color = preset["fog_color"]
		assert_less_equal((maxf(fog_color.r, maxf(fog_color.g, fog_color.b)) - minf(fog_color.r, minf(fog_color.g, fog_color.b))) / maxf(0.001, maxf(fog_color.r, maxf(fog_color.g, fog_color.b))), 0.5)

	assert_eq(str(mission._weather_preset_for_mission("wwii_patrol")["id"]), "overcast_dawn")
	assert_eq(str(mission._weather_preset_for_mission("wwii_strongpoint")["id"]), "mud_rain")
	assert_eq(str(mission._weather_preset_for_mission("wwii_supply_raid")["id"]), "dusk_ember")
	assert_eq(str(mission._weather_preset_for_mission("wwii_woodland_ambush")["id"]), "misty_dawn")
	assert_eq(str(mission._weather_preset_for_mission("unknown_mission", "cold_war")["id"]), "mud_rain")
	assert_eq(str(mission._weather_preset_for_mission("unknown_mission", "modern")["id"]), "dusk_ember")
	assert_eq(str(mission._weather_preset_for_mission("unknown_mission", "unknown_era")["id"]), "overcast_dawn")

	var base: Dictionary = mission._environment_palette("wwii")
	for preset_id in defs.keys():
		var preset: Dictionary = (defs[preset_id] as Dictionary).duplicate(true)
		preset["id"] = str(preset_id)
		var adjusted: Dictionary = mission._apply_weather_to_palette(base, preset)
		assert_eq(str(adjusted.get("weather_id", "")), str(preset_id))
		assert_greater_equal(float(adjusted["fog_density"]), float(base["fog_density"]) - 0.0001)
		assert_greater_equal(float(adjusted["fog_aerial"]), 0.45)
		assert_less_equal(float(adjusted["saturation"]), 0.9)
		assert_less_equal(float(adjusted["ambient_energy"]), 0.85)
		assert_less_equal(float(adjusted["sun_energy"]), 1.3)
		for key in ["sky_top", "sky_horizon", "sun_color", "fog_color", "ground_color", "outer_ground", "wall_color", "field_olive", "field_dry", "field_green", "dirt", "mud", "soil_dark", "puddle"]:
			var c: Color = adjusted[key]
			var high := maxf(c.r, maxf(c.g, c.b))
			var low := minf(c.r, minf(c.g, c.b))
			assert_less_equal((high - low) / maxf(0.001, high), 0.5, "%s palette %s too saturated" % [str(preset_id), key])
	mission.free()


func test_world_weather_particles_fog_banks_and_vista_composition():
	var mission: Variant = _new_mission()
	mission._mission_def = {"id": "wwii_strongpoint", "era": "wwii", "name": "Strongpoint Raid", "enemy_ids": []}
	mission._build_world()
	assert_eq(str(mission._active_weather.get("id", "")), "mud_rain")
	assert_is_not_null(mission._weather_rain, "mud_rain preset should create rain particles")
	var particle_total := 0
	var weather_rain_found := false
	for child in mission.get_children():
		if child is CPUParticles3D:
			var cp := child as CPUParticles3D
			particle_total += cp.amount
			if str(cp.name) == "WeatherRain":
				weather_rain_found = true
				assert_greater(cp.amount, 0)
				assert_is_not_null(cp.mesh)
	assert_true(weather_rain_found, "rain node should be attached to the world")
	assert_greater(particle_total, 100)
	assert_less_equal(particle_total, 1200, "ambient + weather particles should stay within budget")
	assert_greater(mission._fog_banks.size(), 0, "fog banks should exist")
	assert_less_equal(mission._fog_banks.size(), MissionScript.MAX_FOG_BANKS)
	var fog_child_count := 0
	for fog_volume in mission._fog_banks:
		assert_true(is_instance_valid(fog_volume))
		fog_child_count += 1
		var fog_mat = (fog_volume as FogVolume).material
		assert_true(fog_mat is FogMaterial)
		if fog_mat is FogMaterial:
			assert_less_equal((fog_mat as FogMaterial).density, 0.1, "fog bank density should stay subtle")
	assert_eq(fog_child_count, mission._fog_banks.size())
	assert_is_not_null(mission.get_node_or_null("PostProcessLayer"))
	assert_is_not_null(mission.get_node_or_null("PostProcessLayer/PostProcess"))
	assert_is_not_null(mission.get_node_or_null("TerrainRelief"))
	assert_is_not_null(mission.get_node_or_null("FieldPuddles"))
	assert_is_not_null(mission.get_node_or_null("HorizonHills"))
	var landmarks := mission.get_node_or_null("HorizonLandmarks") as Node3D
	assert_is_not_null(landmarks)
	if landmarks != null:
		assert_greater(landmarks.get_child_count(), 3, "horizon should carry layered landmarks beyond the wall")
	mission.free()

	var clear_mission: Variant = _new_mission()
	var overcast: Dictionary = (clear_mission._weather_preset_defs()["overcast_dawn"] as Dictionary).duplicate(true)
	overcast["id"] = "overcast_dawn"
	clear_mission._active_weather = overcast
	clear_mission._build_atmosphere_particles(clear_mission._environment_palette("wwii"))
	assert_is_null(clear_mission._weather_rain, "dry preset should not spawn rain")
	assert_is_not_null(clear_mission._weather_mist, "ground mist should exist in dry presets")
	clear_mission.free()


func test_post_process_layer_and_hud_layer_order():
	var mission: Variant = _new_mission()
	var palette: Dictionary = mission._environment_palette("wwii")
	mission._build_post_process(palette)
	assert_is_not_null(mission._post_layer)
	assert_is_not_null(mission._post_rect)
	assert_is_not_null(mission._post_material)
	if mission._post_material != null:
		assert_is_not_null(mission._post_material.shader)
		var vignette := float(mission._post_material.get_shader_parameter("vignette_strength"))
		var grain := float(mission._post_material.get_shader_parameter("grain_strength"))
		var desaturate := float(mission._post_material.get_shader_parameter("desaturate"))
		assert_true(vignette >= 0.1 and vignette <= 0.4, "vignette should be subtle")
		assert_true(grain >= 0.0 and grain <= 0.06, "grain should be subtle")
		assert_true(desaturate >= 0.0 and desaturate <= 0.2)
	if mission._post_rect != null:
		assert_eq(mission._post_rect.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	mission._build_hud()
	var hud_layer := mission.get_node_or_null("HudLayer") as CanvasLayer
	assert_is_not_null(hud_layer)
	if hud_layer != null and mission._post_layer != null:
		assert_less(mission._post_layer.layer, hud_layer.layer, "post-process should sit below HUD")
	mission.free()


func test_weapon_view_ads_reload_sway_and_muzzle_smoke():
	var mission: Variant = _new_mission()
	var camera := Camera3D.new()
	mission.add_child(camera)
	mission._camera = camera
	mission._weapon_id = "rifle_m24"
	mission._build_weapon_view()
	assert_is_not_null(mission._weapon_holder)
	assert_is_not_null(mission._weapon_mesh)
	assert_true(mission._weapon_pose.has("ads_pos"))
	assert_true(mission._weapon_pose.has("ads_fov"))
	assert_is_not_null(mission._muzzle_smoke, "first-person muzzle smoke should be created")
	if mission._muzzle_smoke != null:
		assert_true(mission._muzzle_smoke is CPUParticles3D)
		assert_false(mission._muzzle_smoke.emitting)
	var base_pos: Vector3 = mission._weapon_holder.position
	var ads_pos: Vector3 = mission._weapon_pose["ads_pos"]
	var textured_surface := false
	for i in range(mission._weapon_mesh.mesh.get_surface_count()):
		var mat = mission._weapon_mesh.mesh.surface_get_material(i)
		if mat is StandardMaterial3D and ((mat as StandardMaterial3D).albedo_texture != null or (mat as StandardMaterial3D).normal_enabled):
			textured_surface = true
	assert_true(textured_surface, "view weapon should use textured world materials")

	var aim_press := InputEventMouseButton.new()
	aim_press.button_index = MOUSE_BUTTON_RIGHT
	aim_press.pressed = true
	mission._input(aim_press)
	assert_true(mission._aiming, "right mouse should enter ADS")
	for i in range(14):
		mission._update_feedback_fx(0.05)
	assert_greater(mission._aim_blend, 0.9, "ADS blend should converge while held")
	assert_less(camera.fov, 60.0, "ADS should narrow FOV")
	assert_less(mission._weapon_holder.position.distance_to(ads_pos), mission._weapon_holder.position.distance_to(base_pos), "weapon should move toward ADS pose")
	var aim_release := InputEventMouseButton.new()
	aim_release.button_index = MOUSE_BUTTON_RIGHT
	aim_release.pressed = false
	mission._input(aim_release)
	assert_false(mission._aiming)

	mission._aiming = true
	mission._reload_time = 1.5
	mission._reload_remaining = 0.75
	mission._ammo_in_mag = 2
	for i in range(12):
		mission._update_feedback_fx(0.05)
	assert_less(mission._aim_blend, 0.15, "reload should drop ADS")
	assert_greater(mission._weapon_holder.rotation_degrees.z, 5.0, "reload should roll the weapon")
	assert_less(mission._weapon_holder.position.y, base_pos.y + 0.05)
	mission.free()


func test_character_rig_walk_flinch_recoil_and_corpse():
	var mission: Variant = _new_mission()
	var rig: Dictionary = mission._build_character_visual(mission, "enemy", "german_soldier", true)
	assert_true(bool(rig.get("use_models", false)), "enemy rig should use authored models")
	assert_true(bool(rig.get("rigged", false)), "enemy rig should use the shared skinned skeleton")
	var root := rig.get("root") as Node3D
	var torso := rig.get("mesh") as Node3D
	var legs: Array = rig.get("legs", [])
	var arms: Array = rig.get("arms", [])
	var gun := rig.get("gun") as Node3D
	assert_is_not_null(root)
	assert_is_not_null(torso)
	assert_is_not_null(gun)
	assert_true(legs.is_empty(), "rigged enemies animate through the skeleton instead of limb meshes")
	assert_true(arms.is_empty())
	var actor := root.get_meta("character_actor") as CharacterActor
	assert_is_not_null(actor)
	if actor == null:
		mission.free()
		return
	assert_true(actor.is_valid_actor())
	assert_eq(actor.asset_id, "modern_soldier")
	assert_eq(actor.skeleton.get_bone_count(), CharacterAssetLibrary.BONE_COUNT)
	assert_eq(actor.current_clip, "walk")
	var gun_base: Vector3 = gun.position
	var torso_mesh := torso as MeshInstance3D
	if torso_mesh != null and torso_mesh.mesh != null:
		var authored_mat := torso_mesh.get_surface_override_material(0) as StandardMaterial3D
		assert_is_not_null(authored_mat, "enemy body should use the tinted authored PBR material")
		if authored_mat != null:
			assert_is_not_null(authored_mat.albedo_texture, "authored enemy texture should be bound")
			assert_true(authored_mat.normal_enabled)
			assert_is_not_null(authored_mat.roughness_texture)
			assert_is_not_null(authored_mat.metallic_texture)
	assert_eq(gun.rotation_degrees.y, 180.0)
	var hand_anchor := CharacterAssetLibrary.hand_anchor_in_space(actor.skeleton, root)
	assert_less(gun.position.distance_to(hand_anchor), 0.08, "rigged enemy weapon should be held at the right hand")
	var leg_index := -1
	for i in range(actor.skeleton.get_bone_count()):
		if actor.skeleton.get_bone_name(i) == "LeftUpLeg":
			leg_index = i
			break
	assert_greater_equal(leg_index, 0)
	var idle_leg_rotation := actor.skeleton.get_bone_pose_rotation(leg_index)

	mission._pose_character_rig(root, torso, legs, arms, gun, gun_base, 0.0, root.position.y, 0.45, 2.2, 0.0, 0.0)
	assert_eq(actor.current_clip, "walk", "walking speed should play the walk clip")
	assert_greater(actor.get_current_time(), 0.0, "walk clip should advance")
	assert_true(idle_leg_rotation != actor.skeleton.get_bone_pose_rotation(leg_index), "walk clip should pose leg bones")
	assert_greater(root.position.y, 0.0)
	assert_greater(root.rotation.x, 0.0, "walking should lean slightly forward")

	mission._pose_character_rig(root, torso, legs, arms, gun, gun_base, 0.0, root.position.y, 0.45, 3.6, 0.0, 0.0)
	assert_eq(actor.current_clip, "run", "sustained sprint speed should switch to the run clip")
	mission._pose_character_rig(root, torso, legs, arms, gun, gun_base, 0.0, 0.0, 10.0, 0.0, 0.0, 0.0)
	assert_eq(actor.current_clip, "walk", "idle holds the neutral walk frame when no idle clip exists")
	assert_in_delta(actor.get_current_time(), 0.0, 0.001)
	assert_in_delta(root.rotation.x, 0.0, 0.001)
	assert_less_equal(absf(root.position.y), 0.02, "idle should only breathe subtly")

	mission._pose_character_rig(root, torso, legs, arms, gun, gun_base, 0.0, 0.0, 10.0, 0.0, 0.18, 0.0)
	assert_less(root.rotation.x, -0.1, "hit flinch should rock the torso back")
	mission._pose_character_rig(root, torso, legs, arms, gun, gun_base, 0.0, 0.0, 10.0, 0.0, 0.0, 1.0)
	assert_greater(absf(gun.position.z - gun_base.z), 0.05, "firing recoil should kick the rifle back")

	var corpse = mission._spawn_corpse(Vector3(5.0, 0.0, 5.0), false)
	assert_is_not_null(corpse)
	if corpse != null:
		assert_true(str(corpse.name).begins_with("Corpse"))
		assert_greater(absf((corpse as Node3D).rotation_degrees.z), 60.0)
	assert_is_not_null(mission.get_node_or_null("Corpse"))
	assert_is_not_null(mission.get_node_or_null("DroppedRifle"))
	mission.free()


func test_ambient_battle_plan_is_deterministic_and_capped():
	var mission: Variant = _new_mission()
	mission._mission_def = {"id": "wwii_patrol", "era": "wwii"}
	var other: Variant = _new_mission()
	other._mission_def = {"id": "wwii_patrol", "era": "wwii"}
	var plan: Array = mission._build_ambient_battle_plan()
	var plan_other: Array = other._build_ambient_battle_plan()
	assert_eq(plan.size(), MissionScript.AMBIENT_BATTLE_EVENT_COUNT)
	assert_eq(plan.size(), plan_other.size())
	var last_t := 0.0
	for i in range(plan.size()):
		var event: Dictionary = plan[i]
		var twin: Dictionary = plan_other[i]
		for key in ["t", "angle", "dist", "y", "kind", "scale", "yaw"]:
			assert_true(event.has(key), "ambient event missing %s" % key)
		assert_eq(str(event.get("kind", "")), str(twin.get("kind", "")))
		assert_in_delta(float(event.get("t", 0.0)), float(twin.get("t", 0.0)), 0.0001, "ambient schedule should be deterministic")
		assert_in_delta(float(event.get("dist", 0.0)), float(twin.get("dist", 0.0)), 0.0001)
		var t := float(event.get("t", 0.0))
		assert_greater(t, last_t, "ambient events should be ordered in time")
		last_t = t
		assert_greater(float(event.get("dist", 0.0)), MissionScript.MAP_HALF_EXTENT, "ambient battle should sit beyond the wall")
		assert_true(str(event.get("kind", "")) in ["shell", "tracer", "flash"])

	var spawned := 0
	var sample := {"t": 0.0, "angle": 0.5, "dist": 84.0, "y": 1.2, "kind": "shell", "scale": 1.0, "yaw": 0.0}
	for i in range(MissionScript.AMBIENT_FX_CAP + 6):
		sample["kind"] = ["shell", "tracer", "flash"][i % 3]
		if mission._spawn_ambient_battle_event(sample) != null:
			spawned += 1
	assert_eq(spawned, MissionScript.AMBIENT_FX_CAP, "active ambient battle FX must be capped")
	assert_eq(mission._ambient_fx.size(), MissionScript.AMBIENT_FX_CAP)
	assert_is_null(mission._spawn_ambient_battle_event(sample), "over-cap events should be skipped, not spawned")
	mission._update_ambient_battle(100.0)
	assert_less_equal(mission._ambient_fx.size(), MissionScript.AMBIENT_FX_CAP)
	assert_greater(mission._ambient_events_fired, MissionScript.AMBIENT_FX_CAP)
	mission._update_ambient_battle(12.0)
	assert_less_equal(mission._ambient_fx.size(), MissionScript.AMBIENT_FX_CAP)
	mission.free()
	other.free()


func test_impact_fx_decals_and_transients_are_capped():
	var mission: Variant = _new_mission()
	var world_hits := 30
	for i in range(world_hits):
		var pos := Vector3(float(i % 6), 0.0, float(i / 6))
		mission._spawn_impact_fx(pos, false, Vector3.UP)
	assert_eq(mission._impact_decals.size(), MissionScript.MAX_IMPACT_DECALS, "impact decals must be capped")
	assert_less_equal(mission._transient_fx.size(), MissionScript.MAX_TRANSIENT_FX, "transient FX must be capped")
	var decal_children := 0
	var dust_children := 0
	for child in mission.get_children():
		if child is Decal:
			decal_children += 1
		elif child is MeshInstance3D and str(child.name) == "ImpactDust":
			dust_children += 1
	assert_less_equal(decal_children, MissionScript.MAX_IMPACT_DECALS)
	assert_greater(dust_children, 0, "impacts should spawn dust puffs")
	mission._spawn_impact_fx(Vector3(1.0, 1.0, 1.0), true, Vector3.RIGHT)
	assert_less_equal(mission._impact_decals.size(), MissionScript.MAX_IMPACT_DECALS, "enemy hits should not add extra decals")
	mission._update_feedback_fx(1.0)
	assert_eq(mission._transient_fx.size(), 0, "short-lived impact FX should expire")
	mission.free()


func test_material_recipes_cover_character_materials_and_wetness():
	var mission: Variant = _new_mission()
	for mat_name in ["uniform_ally", "uniform_ally_dark", "uniform_enemy", "uniform_enemy_dark", "uniform_officer", "sleeve_ally", "sleeve_enemy", "helmet_ally", "helmet_enemy", "helmet_rim", "skin", "skin_dark", "leather_dark", "glove_enemy"]:
		var recipe: Dictionary = mission._material_recipe(mat_name)
		assert_false(recipe.is_empty(), "material %s should have a recipe" % mat_name)
		var tex_key := str(recipe.get("tex", ""))
		if tex_key != "":
			assert_true(ResourceLoader.exists(TEXTURE_DIR + tex_key + ".png"), "recipe texture missing for %s" % mat_name)
		if mat_name == "skin":
			assert_eq(tex_key, "char_skin", "skin should bind the dedicated character skin detail set")
			assert_less(float(recipe.get("rough", 1.0)), 0.85)
	var raw_mesh: Mesh = mission._model_mesh("enemy_torso")
	assert_is_not_null(raw_mesh)
	if raw_mesh != null:
		var raw_uniform := _find_material(raw_mesh, "uniform_enemy")
		assert_is_not_null(raw_uniform)
		if raw_uniform != null:
			var world_mat: StandardMaterial3D = mission._world_material(raw_uniform)
			assert_is_not_null(world_mat.albedo_texture)
			assert_true(world_mat.normal_enabled)
			assert_less_equal(world_mat.roughness, 0.92)

	var dry_weather: Dictionary = (mission._weather_preset_defs()["overcast_dawn"] as Dictionary).duplicate(true)
	dry_weather["wetness"] = 0.0
	dry_weather["id"] = "dry_test"
	mission._active_weather = dry_weather
	var dry_mat: StandardMaterial3D = mission._textured_material("ground_grass", Color(0.4, 0.4, 0.3, 1.0), Vector2(2.0, 2.0), 0.95)
	var wet_weather: Dictionary = dry_weather.duplicate(true)
	wet_weather["wetness"] = 0.9
	wet_weather["id"] = "wet_test"
	mission._active_weather = wet_weather
	var wet_mat: StandardMaterial3D = mission._textured_material("ground_grass", Color(0.4, 0.4, 0.3, 1.0), Vector2(2.0, 2.0), 0.95)
	assert_less(wet_mat.roughness, dry_mat.roughness, "wet ground should be glossier")
	assert_less(_color_luma(wet_mat.albedo_color), _color_luma(dry_mat.albedo_color), "wet ground should darken")
	assert_greater(wet_mat.metallic_specular, dry_mat.metallic_specular)
	mission.free()
