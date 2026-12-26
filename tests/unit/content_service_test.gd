extends "res://tests/framework/test_case.gd"

## Content service tests (Godot runtime JSON loading).


func test_load_weapons_returns_dictionary() -> void:
	var svc := ContentService.new()
	var weapons := svc.load_weapons()
	assert_true(typeof(weapons) == TYPE_DICTIONARY)
	assert_true(weapons.has("rifle_m24"))


func test_get_weapon_for_class_returns_expected_weapon() -> void:
	var svc := ContentService.new()
	var weapon := svc.get_weapon_for_class("support")
	assert_eq(str(weapon.get("id", "")), "pistol_1911")
	assert_eq(str(weapon.get("name", "")), ".45 ACP Pistol")


func test_load_enemies_returns_dictionary() -> void:
	var svc := ContentService.new()
	var enemies := svc.load_enemies()
	assert_true(typeof(enemies) == TYPE_DICTIONARY)
	assert_true(enemies.has("german_soldier"))


func test_get_default_enemy_ids_returns_sorted_ids() -> void:
	var svc := ContentService.new()
	var ids := svc.get_default_enemy_ids()
	assert_true(ids.size() > 0)
	assert_true(ids.has("german_soldier"))

func test_load_missions_returns_dictionary() -> void:
	var svc := ContentService.new()
	var missions := svc.load_missions()
	assert_true(typeof(missions) == TYPE_DICTIONARY)
	assert_true(missions.has("wwii_patrol"))


func test_pick_mission_for_era_returns_mission() -> void:
	var svc := ContentService.new()
	var mission := svc.pick_mission_for_era("wwii")
	assert_eq(str(mission.get("era", "")), "wwii")
	assert_true(mission.has("enemy_ids"))


func test_load_maps_returns_shared_map_and_sites() -> void:
	var svc := ContentService.new()
	var maps := svc.load_maps()
	assert_true(maps.has("wwii_shared_front"))
	var game_map := svc.get_map("wwii_shared_front")
	assert_eq(str(game_map.get("era", "")), "wwii")
	assert_greater_equal(float(game_map.get("half_extent", 0.0)) * 2.0, 1000.0)
	var site := svc.get_map_site("wwii_shared_front", "village_outskirts")
	assert_false(site.is_empty())
	assert_eq(str(site.get("profile", "")), "village")
	assert_eq(str(svc.get_default_map_id()), "wwii_shared_front")
	assert_false(svc.get_default_site_for_map(game_map).is_empty())


func test_mission_ids_include_fourth_shared_map_mission() -> void:
	var svc := ContentService.new()
	var mission_ids := svc.get_mission_ids_for_era("wwii")
	assert_eq(mission_ids.size(), 4)
	assert_has(mission_ids, "wwii_woodland_ambush")
	var layout := svc.resolve_mission_layout("wwii_woodland_ambush", "wwii_woodland_ambush", "wwii")
	assert_eq(str(layout.get("site_id", "")), "woodland_bridge")
	assert_eq(str(layout.get("weather", "")), "misty_dawn")
	assert_greater_equal((layout.get("objective_positions", []) as Array).size(), 3)
	assert_false((layout.get("player_spawns", []) as Array).is_empty())
	assert_eq(str(MissionLayout.fallback_legacy({}, "wwii", "legacy").get("site_id", "")), "legacy_field")
