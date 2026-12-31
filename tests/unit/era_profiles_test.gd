extends "res://tests/framework/test_case.gd"

## Multi-era profile registry tests: production WW1 profile plus a synthetic
## second-era fixture proving theme/copy/faction/runtime resolution carries
## zero WW1 hardcodes. Also covers validation errors and neutral fallback.

const EraRegistryScript = preload("res://game/src/rules/era_registry.gd")
const EraProfileScript = preload("res://game/src/rules/era_profile.gd")
const PRODUCTION_PATH := "res://game/data/era_profiles.json"
const SYNTHETIC_PATH := "res://game/tests/fixtures/multi_era/synthetic_era_profiles.json"
const WorldBackdropCaptureScript = preload("res://game/src/ui/world_backdrop_capture.gd")


func _synthetic_data() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SYNTHETIC_PATH))
	return (parsed as Dictionary).duplicate(true)


func _synthetic_profile() -> Dictionary:
	var data := _synthetic_data()
	return (data["profiles"]["test_1918_front"] as Dictionary).duplicate(true)


func _missions() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://game/data/missions.json"))
	return parsed as Dictionary


func test_production_registry_resolves_ww1_profile_and_routes_missions() -> void:
	var registry: EraRegistry = EraRegistryScript.from_path()
	assert_true(registry.is_valid(), "production era profiles must validate")
	assert_true(registry.validation_errors.is_empty())
	assert_eq(registry.source_error, "")
	assert_eq(registry.default_era_id, "ww1")
	assert_eq(registry.era_ids(), ["ww1"] as Array[String])
	assert_true(registry.has_era("ww1"))
	assert_false(registry.has_era("missing"))
	var profile: EraProfile = registry.profile()
	assert_is_not_null(profile)
	assert_eq(profile.era_id(), "ww1")
	assert_eq(registry.profile_or_null("ww1").era_id(), "ww1")
	assert_is_null(registry.profile_or_null("missing"))
	assert_eq(str(registry.theme_tokens().get("gold", "")), "#E6C773")
	assert_eq(registry.map_renderer(), "trench_sector")
	assert_eq(registry.default_side(), "british_commonwealth")
	assert_eq(registry.player_sides(), ["british_commonwealth", "german_empire"] as Array[String])
	assert_eq(registry.side_ids(), ["british_commonwealth", "german_empire"] as Array[String])
	assert_eq(registry.side_label("british_commonwealth"), "British Commonwealth")
	assert_eq(registry.side_short_label("german_empire"), "GERMAN")
	assert_eq(registry.side_meta("british_commonwealth").get("faction_key"), "british")
	assert_eq(registry.side_color("british_commonwealth"), Color("#AD8C4A"))
	assert_eq(registry.side_label("missing_side"), "")
	assert_eq(registry.copy_value("era_label"), "World War I")
	assert_eq(registry.copy_value("loading_title"), "Somme Deployment")
	assert_eq(registry.copy_value("missing_key", "", "fallback"), "fallback")
	assert_eq(registry.copy_for().get("date_label"), "SEPTEMBER 1916")
	assert_eq(registry.content_path("missions"), "res://game/data/missions.json")
	assert_eq(registry.content_path("roles"), "res://game/data/eras/ww1/roles_ww1.json")
	assert_eq(registry.content_path("missing"), "")
	assert_eq(registry.asset_root("characters"), "res://game/assets/eras/ww1/characters/")
	assert_eq(registry.asset_root("missing"), "")
	assert_eq(registry.audio_manifest(), "res://game/assets/eras/ww1/audio/ww1_audio_manifest.json")
	assert_eq(int(registry.save_config().get("expected_schema", 0)), 4)
	assert_eq(str(registry.save_config().get("active_era_field", "")), "active_era_id")
	assert_eq(int(registry.save_config().get("hard_reset_below_schema", 0)), 4)
	var preload_data: Dictionary = registry.preload_manifest()
	for key in ["content", "shaders", "audio", "scenes"]:
		assert_true(preload_data.has(key), "preload missing %s" % key)
	assert_true((preload_data["content"] as Array).has("res://game/data/eras.json"))

	var missions := _missions()
	for mission_id in missions.keys():
		var mission: Dictionary = missions[mission_id]
		var resolved := registry.resolve_mission(mission)
		assert_true(bool(resolved.get("ok", false)), "mission should resolve: %s" % mission_id)
		assert_eq(str(resolved.get("era_id", "")), "ww1")
		assert_eq(str(resolved.get("mission_id", "")), str(mission_id))
		assert_eq(str(resolved.get("runtime_kind", "")), "trench")
		assert_eq(str(resolved.get("mission_scene", "")), "res://game/src/ui/trench_mission.tscn")
		assert_eq(str(resolved.get("map_renderer", "")), "trench_sector")
		assert_eq(str(resolved.get("map_id", "")), "ancre_trois_tilleuls")
		assert_eq(str(resolved.get("site_id", "")), "juniper_pocket")
		assert_eq(str(resolved.get("default_side", "")), "british_commonwealth")
		assert_eq(str(resolved.get("theme_id", "")), "ww1_operations_table")
		assert_eq(str(resolved.get("audio_bed", "")), "ww1_front_ambience")
	var mission_def: Dictionary = missions["ww1_over_the_top"]
	var explicit := registry.resolve_mission(mission_def, "", "trench")
	assert_eq(str(explicit.get("runtime_kind", "")), "trench")

	var contract: ContractData = ContractData.new("ww1_over_the_top", "ww1", false, "ww1_over_the_top", "british_commonwealth")
	assert_eq(contract.fee(), 120)
	assert_eq(str(contract.risk), "standard")
	var resolved_contract := registry.resolve_contract(contract, mission_def)
	assert_true(bool(resolved_contract.get("ok", false)))
	assert_eq(str(resolved_contract.get("contract_id", "")), "ww1_over_the_top")
	assert_eq(str(resolved_contract.get("era_id", "")), "ww1")
	assert_eq(str(resolved_contract.get("mission_id", "")), "ww1_over_the_top")
	assert_eq(str(resolved_contract.get("player_side", "")), "british_commonwealth")
	assert_eq(str(resolved_contract.get("player_side_short", "")), "BRITISH")
	assert_eq(str(resolved_contract.get("faction_key", "")), "british")
	assert_eq(str(resolved_contract.get("mission_scene", "")), "res://game/src/ui/trench_mission.tscn")
	assert_eq(str(resolved_contract.get("theme_id", "")), "ww1_operations_table")
	var german_contract := ContractData.new("ww1_stand_to", "ww1", true, "ww1_stand_to", "german_empire")
	var german := registry.resolve_contract(german_contract, missions["ww1_stand_to"])
	assert_true(bool(german.get("ok", false)))
	assert_eq(str(german.get("player_side_short", "")), "GERMAN")
	assert_eq(bool(german.get("is_hard", false)), true)
	assert_eq(int(german.get("base_fee", 0)), 180)
	assert_eq(int(german.get("fee", 0)), 180)
	assert_eq(int(german.get("optional_bonus", 0)), 30)
	assert_eq(str(german.get("risk", "")), "hard")
	assert_false(german.has("reward_multiplier"), "legacy hidden reward multiplier must be gone")
	assert_false(german.has("difficulty_hidden"))
	assert_false(german.has("reward_hidden"))

	var plan := registry.build_loading_plan(mission_def, contract)
	assert_true(bool(plan.get("ok", false)))
	assert_eq(str(plan.get("schema", "")), "janus-loading-plan-v1")
	assert_eq(str(plan.get("title", "")), "Somme Deployment")
	assert_eq(str(plan.get("era_id", "")), "ww1")
	assert_eq(str(plan.get("runtime_kind", "")), "trench")
	assert_eq(str(plan.get("mission_scene", "")), "res://game/src/ui/trench_mission.tscn")
	assert_eq(str(plan.get("era_badge", "")), "SOMME 1916")
	var kinds: Dictionary = {}
	for unit in (plan.get("units", []) as Array):
		kinds[str((unit as Dictionary).get("kind", ""))] = true
		assert_true(str((unit as Dictionary).get("path", "")).begins_with("res://"))
	assert_true(kinds.has("content") and kinds.has("shaders") and kinds.has("audio") and kinds.has("scenes"))
	assert_eq(EraRegistryScript.resolve_game_path("res://game/data/missions.json", "C:/repo"), "C:/repo/game/data/missions.json")
	assert_eq(EraRegistryScript.resolve_game_path("game/data/missions.json", "C:/repo"), "")


func test_synthetic_second_era_resolves_without_ww1_hardcodes() -> void:
	var registry: EraRegistry = EraRegistryScript.from_path(SYNTHETIC_PATH)
	assert_true(registry.is_valid(), "synthetic era profile must validate: %s" % str(registry.validation_errors))
	assert_eq(registry.default_era_id, "test_1918_front")
	assert_eq(registry.era_ids(), ["test_1918_front"] as Array[String])
	var profile := registry.profile("test_1918_front")
	assert_is_not_null(profile)
	assert_eq(int(profile.world().get("year", 0)), 1918)
	assert_eq(str(profile.world().get("region", "")), "Synthetic Test Front")
	assert_eq(registry.copy_value("era_label"), "Test Era 1918")
	assert_eq(registry.copy_value("title"), "TEST COMMAND POST")
	assert_eq(registry.copy_value("date_label"), "NOVEMBER 1918")
	assert_eq(registry.copy_value("place_label"), "TEST SECTOR // SYNTHETIC")
	assert_eq(registry.copy_value("setting"), "Synthetic test sector, November 1918")
	assert_eq(registry.copy_value("loading_title"), "Test Deployment")
	assert_eq(registry.theme_tokens().get("bg"), "#101820")
	assert_eq(str(registry.theme_for().theme_id), "test_era_cartographic")
	assert_eq(str(registry.theme_for().backdrop), "cartographic_table")
	assert_eq(str(registry.theme_for().emblem), "survey_compass")
	assert_eq(str(registry.theme_for().era_badge), "TEST 1918")
	assert_eq(str(registry.theme_for().audio_bed), "test_front_ambience")
	assert_eq(registry.map_renderer("test_1918_front"), "cartographic_grid")
	assert_eq(registry.default_side(), "north_compact")
	assert_eq(registry.player_sides(), ["north_compact", "south_league"] as Array[String])
	assert_eq(registry.side_ids(), ["north_compact", "south_league"] as Array[String])
	assert_eq(registry.side_label("north_compact"), "North Compact")
	assert_eq(registry.side_short_label("south_league"), "SOUTH")
	assert_eq(registry.side_meta("south_league").get("color"), "#D08848")
	assert_eq(registry.side_color("south_league"), Color("#D08848"))
	assert_eq(registry.content_path("eras"), "res://game/data/eras/test_1918_front/eras.json")
	assert_eq(registry.content_path("roles"), "res://game/data/eras/test_1918_front/roles.json")
	assert_eq(registry.asset_root("characters"), "res://game/assets/eras/test_1918_front/characters/")
	assert_eq(registry.audio_manifest(), "res://game/assets/eras/test_1918_front/audio/manifest.json")
	assert_eq(int(registry.save_config().get("expected_schema", 0)), 4)
	assert_eq(registry.save_config().get("era_scoped_fields"), ["completions", "discovery", "unlocks", "onboarding_seen", "contracts_completed"])
	var preload_data: Dictionary = registry.preload_manifest()
	assert_eq((preload_data["content"] as Array)[0], "res://game/data/eras/test_1918_front/era_profile.json")

	var default_mission := registry.resolve_mission({"id": "test_assault_mission"})
	assert_true(bool(default_mission.get("ok", false)))
	assert_eq(str(default_mission.get("runtime_kind", "")), "urban_field")
	assert_eq(str(default_mission.get("mission_scene", "")), "res://game/tests/fixtures/multi_era/test_urban_runtime.tscn")
	assert_eq(str(default_mission.get("map_id", "")), "test_sector_map")
	assert_eq(str(default_mission.get("site_id", "")), "test_pocket")
	assert_eq(str(default_mission.get("map_renderer", "")), "cartographic_grid")
	assert_eq(str(default_mission.get("default_side", "")), "north_compact")
	assert_eq(str(default_mission.get("theme_id", "")), "test_era_cartographic")
	assert_eq(str(default_mission.get("audio_bed", "")), "test_front_ambience")
	var assault := registry.resolve_mission({"id": "test_assault_mission", "era": "test_1918_front", "kind": "assault"})
	assert_eq(str(assault.get("runtime_kind", "")), "urban_field")
	var defense := registry.resolve_mission({"id": "test_defense_mission", "kind": "defense"})
	assert_eq(str(defense.get("runtime_kind", "")), "trench")
	assert_eq(str(defense.get("mission_scene", "")), "res://game/tests/fixtures/multi_era/test_trench_runtime.tscn")
	var override := registry.resolve_mission({"id": "test_assault_override_mission", "kind": "assault"})
	assert_eq(str(override.get("runtime_kind", "")), "trench")
	var by_id_only := registry.resolve_mission({"id": "test_assault_override_mission"}, "test_1918_front")
	assert_eq(str(by_id_only.get("runtime_kind", "")), "trench")
	var explicit := registry.resolve_mission({"id": "test_assault_mission", "kind": "assault"}, "", "trench")
	assert_eq(str(explicit.get("mission_scene", "")), "res://game/tests/fixtures/multi_era/test_trench_runtime.tscn")
	var def_override := registry.resolve_mission({"id": "test_assault_mission", "kind": "defense", "runtime_kind": "urban_field"})
	assert_eq(str(def_override.get("runtime_kind", "")), "urban_field")
	assert_false(bool(registry.resolve_mission({"id": "test_assault_mission", "runtime_kind": "unknown"}).get("ok", true)))
	assert_false(bool(registry.resolve_mission({"id": "test_assault_mission"}, "", "unknown").get("ok", true)))
	assert_false(bool(registry.resolve_mission({"id": "test_assault_mission", "era": "wrong_era"}).get("ok", true)))
	assert_false(bool(registry.resolve_mission({"id": "test_assault_mission", "era": "wrong_era"}, "test_1918_front").get("ok", true)))
	assert_false(bool(registry.resolve_mission({"id": "test_assault_mission", "era": "test_1918_front"}, "other_era").get("ok", true)))

	var contract := {
		"id": "test_assault_mission",
		"era": "test_1918_front",
		"mission_id": "test_assault_mission",
		"player_side": "",
		"is_hard": false,
	}
	var resolved := registry.resolve_contract(contract, {"id": "test_assault_mission", "era": "test_1918_front", "kind": "assault"})
	assert_true(bool(resolved.get("ok", false)), "synthetic contract should resolve: %s" % str(resolved))
	assert_eq(str(resolved.get("era_id", "")), "test_1918_front")
	assert_eq(str(resolved.get("player_side", "")), "north_compact")
	assert_eq(str(resolved.get("player_side_label", "")), "North Compact")
	assert_eq(str(resolved.get("player_side_short", "")), "NORTH")
	assert_eq(str(resolved.get("player_side_color", "")), "#4A8AD0")
	assert_eq(str(resolved.get("faction_key", "")), "north")
	assert_eq(int(resolved.get("fee", 0)), 120)
	assert_false(resolved.has("reward_multiplier"))
	assert_eq(str(resolved.get("runtime_kind", "")), "urban_field")
	assert_eq(str(resolved.get("theme_id", "")), "test_era_cartographic")
	assert_eq(str(resolved.get("audio_bed", "")), "test_front_ambience")
	assert_true(str(resolved.get("mission_scene", "")).ends_with("test_urban_runtime.tscn"))
	var south_contract := ContractData.new("test_defense_mission", "test_1918_front", false, "test_defense_mission", "south_league")
	var south := registry.resolve_contract(south_contract, {"id": "test_defense_mission", "kind": "defense"})
	assert_true(bool(south.get("ok", false)))
	assert_eq(str(south.get("player_side_short", "")), "SOUTH")
	assert_eq(str(south.get("runtime_kind", "")), "trench")
	assert_true(str(south.get("mission_scene", "")).ends_with("test_trench_runtime.tscn"))
	var no_mission_id := registry.resolve_contract({"era": "test_1918_front", "player_side": "north_compact"}, {"id": "test_defense_mission", "kind": "defense"})
	assert_eq(str(no_mission_id.get("mission_id", "")), "test_defense_mission")
	var by_era_arg := registry.resolve_contract({"id": "c1", "mission_id": "test_assault_mission"}, {}, "test_1918_front")
	assert_eq(str(by_era_arg.get("era_id", "")), "test_1918_front")
	var mission_era_only := registry.resolve_contract({"id": "c2", "mission_id": "test_assault_mission"}, {"id": "test_assault_mission", "era": "test_1918_front"})
	assert_eq(str(mission_era_only.get("era_id", "")), "test_1918_front")
	var null_contract := registry.resolve_contract(null, {"id": "test_defense_mission", "kind": "defense"})
	assert_true(bool(null_contract.get("ok", false)))
	assert_eq(str(null_contract.get("contract_id", "")), "")
	assert_eq(str(null_contract.get("player_side", "")), "north_compact")
	assert_false(bool(registry.resolve_contract({"era": "test_1918_front", "player_side": "british_commonwealth"}).get("ok", true)))
	assert_false(bool(registry.resolve_contract({"era": "test_1918_front"}, {"id": "test_assault_mission", "era": "other"}).get("ok", true)))
	assert_false(bool(registry.resolve_contract({"era": "missing_era"}, {}).get("ok", true)))

	var plan := registry.build_loading_plan({"id": "test_assault_mission", "kind": "assault"})
	assert_true(bool(plan.get("ok", false)))
	assert_eq(str(plan.get("title", "")), "Test Deployment")
	assert_eq(str(plan.get("era_id", "")), "test_1918_front")
	assert_eq(str(plan.get("runtime_kind", "")), "urban_field")
	assert_true(str(plan.get("mission_scene", "")).ends_with("test_urban_runtime.tscn"))
	assert_eq(str(plan.get("era_badge", "")), "TEST 1918")
	assert_eq(str(plan.get("audio_bed", "")), "test_front_ambience")
	var plan_by_contract := registry.build_loading_plan({}, contract)
	assert_eq(str(plan_by_contract.get("era_id", "")), "test_1918_front")
	var plan_by_era := registry.build_loading_plan({"id": "test_defense_mission", "kind": "defense"}, null, "test_1918_front")
	assert_eq(str(plan_by_era.get("runtime_kind", "")), "trench")
	assert_false(bool(registry.build_loading_plan({"id": "test_assault_mission"}, null, "missing_era").get("ok", true)))
	assert_false(bool(registry.build_loading_plan({}, null, "missing_era").get("ok", true)))
	var stages: Array[String] = []
	for unit in (plan.get("units", []) as Array):
		stages.append(str((unit as Dictionary).get("stage", "")))
	assert_true(stages.has("Reading local content tables"))
	assert_eq(EraRegistryScript.resolve_game_path("res://game/tests/fixtures/multi_era/synthetic_era_profiles.json", ""), "game/tests/fixtures/multi_era/synthetic_era_profiles.json")


func test_registry_validation_fallback_and_synthetic_mutations() -> void:
	var missing: EraRegistry = EraRegistryScript.from_path("res://game/tests/fixtures/multi_era/missing_profiles.json")
	assert_false(missing.is_valid())
	assert_false(missing.source_error.is_empty())
	assert_true(missing.fallback_active)
	assert_eq(missing.default_era_id, "default")
	assert_eq(missing.era_ids(), ["default"] as Array[String])
	var fallback_profile := missing.profile()
	assert_is_not_null(fallback_profile)
	assert_eq(fallback_profile.era_id(), "default")
	assert_true(EraProfileScript.validate(fallback_profile.data, "default").is_empty())
	assert_eq(EraRegistryScript.validate_registry([]).size() > 0, true)
	assert_true(EraProfileScript.validate(fallback_profile.data).size() == 0)

	var data := _synthetic_data()
	assert_true(EraRegistryScript.validate_registry(data).is_empty())
	var bad_schema := _synthetic_data()
	bad_schema["schema"] = "wrong"
	assert_false(EraRegistryScript.from_dict(bad_schema).is_valid())
	var bad_default := _synthetic_data()
	bad_default["default_era"] = "missing"
	assert_true(EraRegistryScript.validate_registry(bad_default).size() > 0)
	var bad_profiles := _synthetic_data()
	bad_profiles["profiles"] = []
	assert_true(EraRegistryScript.validate_registry(bad_profiles).size() > 0)
	var empty_profiles := _synthetic_data()
	empty_profiles["profiles"] = {}
	assert_true(EraRegistryScript.validate_registry(empty_profiles).size() > 0)
	var empty_key := _synthetic_data()
	empty_key["profiles"] = {"": _synthetic_profile()}
	assert_true(EraRegistryScript.validate_registry(empty_key).size() > 0)
	var bad_profile := _synthetic_data()
	(bad_profile["profiles"]["test_1918_front"] as Dictionary)["theme"] = []
	var invalid_registry: EraRegistry = EraRegistryScript.from_dict(bad_profile)
	assert_false(invalid_registry.is_valid())
	assert_true(invalid_registry.fallback_active)
	assert_true(invalid_registry.validation_errors.size() > 0)
	var fallback_only: EraRegistry = EraRegistryScript.fallback()
	assert_false(fallback_only.is_valid())
	assert_eq(fallback_only.default_era_id, "default")
	assert_true(EraProfileScript.validate(fallback_only.profile().data, "default").is_empty())

	var registry: EraRegistry = EraRegistryScript.from_path(PRODUCTION_PATH)
	var empty_resolve := registry.resolve("")
	assert_true(bool(empty_resolve.get("ok", false)))
	assert_eq(str(empty_resolve.get("era_id", "")), "ww1")
	assert_eq(bool(empty_resolve.get("fallback_used", true)), false)
	var known_resolve := registry.resolve("ww1")
	assert_eq(bool(known_resolve.get("fallback_used", true)), false)
	var unknown_resolve := registry.resolve("missing_era")
	assert_false(bool(unknown_resolve.get("ok", true)))
	assert_eq(str(unknown_resolve.get("era_id", "x")), "")
	var fallback_resolve := registry.resolve("missing_era", true)
	assert_true(bool(fallback_resolve.get("ok", false)))
	assert_eq(bool(fallback_resolve.get("fallback_used", false)), true)
	assert_eq(str(fallback_resolve.get("era_id", "")), "ww1")
	var unknown_contract := registry.resolve_contract({"era": "missing_era"})
	assert_false(bool(unknown_contract.get("ok", true)))

	# Validation rejects malformed field types and missing required blocks.
	assert_true(not EraProfileScript.validate([]).is_empty())
	assert_true(not EraProfileScript.validate(_synthetic_profile(), "other_era").is_empty())
	assert_true(EraProfileScript.is_int_value(1918))
	assert_true(EraProfileScript.is_int_value(1918.0))
	assert_false(EraProfileScript.is_int_value(1918.5))
	assert_false(EraProfileScript.is_int_value(true))
	assert_false(EraProfileScript.is_int_value("1918"))
	assert_true(EraProfileScript.is_hex_color("#A1B2C3"))
	assert_false(EraProfileScript.is_hex_color("A1B2C3"))
	assert_false(EraProfileScript.is_hex_color("#A1B2C"))
	assert_false(EraProfileScript.is_hex_color("#GGGGGG"))
	assert_true(EraProfileScript.is_res_path("res://game/a.tscn", ".tscn"))
	assert_false(EraProfileScript.is_res_path(123))
	assert_false(EraProfileScript.is_res_path("game/a.tscn"))
	assert_false(EraProfileScript.is_res_path("res://"))
	assert_false(EraProfileScript.is_res_path("res:///leading.tscn"))
	assert_false(EraProfileScript.is_res_path("res://a\\b.tscn"))
	assert_false(EraProfileScript.is_res_path("res://../escape.tscn"))
	assert_false(EraProfileScript.is_res_path("res://game/a.json", ".tscn"))

	var mutations: Array[Dictionary] = []
	var missing_copy := _synthetic_profile()
	missing_copy.erase("copy")
	mutations.append(missing_copy)
	var missing_world := _synthetic_profile()
	missing_world["world"] = {}
	mutations.append(missing_world)
	var bad_token := _synthetic_profile()
	bad_token["theme"]["tokens"]["bg"] = "#XYZ"
	mutations.append(bad_token)
	var missing_glyph := _synthetic_profile()
	missing_glyph["theme"]["glyphs"].erase("company")
	mutations.append(missing_glyph)
	var bad_font := _synthetic_profile()
	bad_font["theme"]["fonts"]["display"] = 0.5
	mutations.append(bad_font)
	var bad_sides := _synthetic_profile()
	bad_sides["factions"]["sides"] = []
	mutations.append(bad_sides)
	var empty_sides := _synthetic_profile()
	empty_sides["factions"]["sides"] = {}
	mutations.append(empty_sides)
	var bad_side_id := _synthetic_profile()
	bad_side_id["factions"]["sides"][""] = {"label": "X", "short_label": "X", "color": "#112233"}
	mutations.append(bad_side_id)
	var bad_side_val := _synthetic_profile()
	bad_side_val["factions"]["sides"]["north_compact"] = []
	mutations.append(bad_side_val)
	var bad_side_color := _synthetic_profile()
	bad_side_color["factions"]["sides"]["north_compact"]["color"] = "blue"
	mutations.append(bad_side_color)
	var bad_side_order := _synthetic_profile()
	bad_side_order["factions"]["sides"]["north_compact"]["order"] = true
	mutations.append(bad_side_order)
	var unknown_side := _synthetic_profile()
	unknown_side["factions"]["player_sides"] = ["unknown_side"]
	mutations.append(unknown_side)
	var bad_default_side := _synthetic_profile()
	bad_default_side["factions"]["sides"]["neutral_side"] = {"label": "Neutral", "short_label": "NEUTRAL", "color": "#888888"}
	bad_default_side["factions"]["default_side"] = "neutral_side"
	mutations.append(bad_default_side)
	var missing_catalog := _synthetic_profile()
	missing_catalog["content"]["catalogs"].erase("roles")
	mutations.append(missing_catalog)
	var bad_data_root := _synthetic_profile()
	bad_data_root["content"]["data_root"] = "game/data/"
	mutations.append(bad_data_root)
	var bad_manifest := _synthetic_profile()
	bad_manifest["content"]["manifests"] = []
	mutations.append(bad_manifest)
	var bad_provenance := _synthetic_profile()
	bad_provenance["content"]["provenance"] = "res://game/a.md"
	mutations.append(bad_provenance)
	var bad_map_renderer := _synthetic_profile()
	bad_map_renderer["map"]["renderer"] = "other"
	mutations.append(bad_map_renderer)
	var bad_audio_manifest := _synthetic_profile()
	bad_audio_manifest["audio"]["manifest"] = "res://../audio.json"
	mutations.append(bad_audio_manifest)
	var bad_scenes := _synthetic_profile()
	bad_scenes["runtime"]["mission_runtime_scenes"] = {}
	mutations.append(bad_scenes)
	var bad_runtime_kind := _synthetic_profile()
	bad_runtime_kind["runtime"]["kind"] = "missing_kind"
	mutations.append(bad_runtime_kind)
	var bad_scene_key := _synthetic_profile()
	bad_scene_key["runtime"]["mission_runtime_scenes"][""] = "res://game/a.tscn"
	mutations.append(bad_scene_key)
	var bad_scene_suffix := _synthetic_profile()
	bad_scene_suffix["runtime"]["mission_runtime_scenes"]["urban_field"] = "res://game/a.txt"
	mutations.append(bad_scene_suffix)
	var bad_missions := _synthetic_profile()
	bad_missions["runtime"]["mission_ids"] = []
	mutations.append(bad_missions)
	var bad_default_mission := _synthetic_profile()
	bad_default_mission["runtime"]["default_mission_id"] = "missing_mission"
	mutations.append(bad_default_mission)
	var bad_kind_map := _synthetic_profile()
	bad_kind_map["runtime"]["mission_kind_runtime"] = []
	mutations.append(bad_kind_map)
	var bad_kind_map_value := _synthetic_profile()
	bad_kind_map_value["runtime"]["mission_kind_runtime"] = {"assault": "missing_kind"}
	mutations.append(bad_kind_map_value)
	var bad_override_key := _synthetic_profile()
	bad_override_key["runtime"]["mission_overrides"] = {"": "trench"}
	mutations.append(bad_override_key)
	var bad_override_value := _synthetic_profile()
	bad_override_value["runtime"]["mission_overrides"] = {"m": "missing_kind"}
	mutations.append(bad_override_value)
	var bad_legacy_scene := _synthetic_profile()
	bad_legacy_scene["runtime"]["legacy_fallback_scene"] = "res://game/a.txt"
	mutations.append(bad_legacy_scene)
	var missing_preload := _synthetic_profile()
	missing_preload["runtime"]["preload"].erase("shaders")
	mutations.append(missing_preload)
	var bad_preload = _synthetic_profile()
	bad_preload["runtime"]["preload"]["shaders"] = "res://game/a.gdshader"
	mutations.append(bad_preload)
	var empty_preload_content := _synthetic_profile()
	empty_preload_content["runtime"]["preload"]["content"] = []
	mutations.append(empty_preload_content)
	var bad_save = _synthetic_profile()
	bad_save["save"]["expected_schema"] = 0
	mutations.append(bad_save)
	var bad_save_reset := _synthetic_profile()
	bad_save_reset["save"]["hard_reset_below_schema"] = 5
	mutations.append(bad_save_reset)
	var bad_save_global := _synthetic_profile()
	bad_save_global["save"]["company_global_fields"] = []
	mutations.append(bad_save_global)
	for index in range(mutations.size()):
		assert_false(EraProfileScript.validate(mutations[index], "test_1918_front").is_empty(), "mutation %d should fail validation" % index)

	var minimal := _synthetic_profile()
	(minimal["factions"]["sides"]["south_league"] as Dictionary).erase("order")
	(minimal["factions"]["sides"]["south_league"] as Dictionary).erase("faction_key")
	minimal["content"].erase("manifests")
	minimal["runtime"].erase("mission_kind_runtime")
	minimal["runtime"].erase("mission_overrides")
	minimal["content"]["provenance"] = ["res://game/assets/eras/test_1918_front/PROVENANCE.md"]
	minimal["runtime"]["legacy_fallback_scene"] = "res://game/src/ui/mission.tscn"
	assert_true(EraProfileScript.validate(minimal, "test_1918_front").is_empty())


func test_world_backdrop_metadata_reuses_map_world_and_neutral_fallback() -> void:
	var registry: EraRegistry = EraRegistryScript.from_path(PRODUCTION_PATH)
	var cfg: Dictionary = registry.profile("ww1").map_config()
	var backdrop_raw: Variant = cfg.get("backdrop", {})
	assert_true(backdrop_raw is Dictionary, "ww1 map backdrop metadata missing")
	var bd: Dictionary = backdrop_raw as Dictionary
	assert_eq(str(bd.get("kind", "")), "world_plates")
	var world_path := str(bd.get("world_script", ""))
	assert_true(world_path.begins_with("res://") and FileAccess.file_exists(world_path), "world backdrop script missing: %s" % world_path)
	var views: Dictionary = bd.get("views", {})
	for mode in ["boot", "deploy", "section", "hall", "results_success", "results_fail", "lan", "loading", "utility"]:
		assert_true(views.has(mode), "missing backdrop view %s" % mode)
		var v: Dictionary = views[mode] as Dictionary
		assert_eq((v.get("position", []) as Array).size(), 3, "%s position" % mode)
		assert_eq((v.get("look_at", []) as Array).size(), 3, "%s look_at" % mode)
		assert_greater(float(v.get("fov", 0.0)), 20.0, "%s fov" % mode)
	for script_path in ["res://game/src/ui/command_backdrop.gd", "res://game/src/ui/world_backdrop_capture.gd"]:
		var src := FileAccess.get_file_as_string(script_path).to_lower()
		for forbidden in ["ww1", "juniper", "ancre", "assets/ww1", "sky_overcast"]:
			assert_false(src.contains(forbidden), "%s must stay era-generic (found %s)" % [script_path, forbidden])
	var synthetic: EraRegistry = EraRegistryScript.from_path(SYNTHETIC_PATH)
	assert_false(synthetic.profile().map_config().has("backdrop"), "synthetic era should use neutral fallback")
	EraContext.set_registry_override_for_tests(synthetic)
	var holder := Control.new()
	UITheme.add_backdrop(holder, "boot")
	var art := holder.get_node("BackdropArt")
	art.call("_ready")
	assert_eq(str(art.call("get_backdrop_source")), "fallback")
	assert_true(bool(art.call("is_world_ready")))
	assert_false(bool(art.call("has_world_plate")))
	holder.free()
	EraContext.clear_registry_override_for_tests()
	WorldBackdropCaptureScript.clear_cache_for_tests()
	var plate: Texture2D = WorldBackdropCaptureScript.request_plate(null, "ww1", bd, "boot")
	assert_is_null(plate)
	assert_true(WorldBackdropCaptureScript.is_failed("ww1") or DisplayServer.get_name() != "headless")
	WorldBackdropCaptureScript.clear_cache_for_tests()


func test_world_backdrop_capture_defers_attachment_and_cleans_up_failures() -> void:
	var source := FileAccess.get_file_as_string("res://game/src/ui/world_backdrop_capture.gd")
	assert_true(source.contains("attach_capture_node(tree, node)"), "request_plate should use the deferred attach helper")
	assert_true(source.contains('tree.root.call_deferred("add_child", node)'), "capture node must attach deferred so ready()-time child setup never fails")
	assert_false(source.contains("tree.root.add_child(node)"), "capture node must not attach synchronously during screen child setup")
	assert_true(source.contains("_run.call_deferred()"), "capture coroutine must start from deferred _ready, not inside add_child()")
	WorldBackdropCaptureScript.clear_cache_for_tests()
	var node: Node = WorldBackdropCaptureScript.new()
	node.set("_era_key", "ww1")
	node.set("_cfg", {})
	WorldBackdropCaptureScript._capturing["ww1"] = true
	node.call("_run")
	assert_false(WorldBackdropCaptureScript.is_capturing("ww1"), "failed run must clear the capturing latch")
	assert_true(WorldBackdropCaptureScript.is_failed("ww1"), "failed run must record a diagnostic failure")
	assert_eq(str(WorldBackdropCaptureScript._failed.get("ww1", "")), "not_in_tree")
	node.free()
	WorldBackdropCaptureScript.clear_cache_for_tests()
	var node2: Node = WorldBackdropCaptureScript.new()
	node2.set("_era_key", "ww1")
	WorldBackdropCaptureScript._capturing["ww1"] = true
	node2.call("_exit_tree")
	assert_false(WorldBackdropCaptureScript.is_capturing("ww1"), "aborted capture must clear the capturing latch")
	assert_eq(str(WorldBackdropCaptureScript._failed.get("ww1", "")), "capture_aborted")
	node2.free()
	WorldBackdropCaptureScript.clear_cache_for_tests()
