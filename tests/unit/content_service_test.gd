extends "res://tests/framework/test_case.gd"

## Content service tests (Godot runtime JSON loading, active WW1 catalogs plus
## temporary legacy WW2 lookup compatibility).


func test_load_weapons_returns_active_ww1_weapon_roster() -> void:
	var svc := ContentService.new()
	var weapons := svc.load_weapons()
	assert_true(typeof(weapons) == TYPE_DICTIONARY)
	assert_eq(weapons.size(), 10)
	for weapon_id in [
		"smle_no1_mk3", "gewehr_98", "webley_mk6", "luger_p08", "lewis_gun",
		"mg08_15", "mills_no5", "stielhandgranate_m1917",
		"pattern_1907_bayonet", "trench_club",
	]:
		assert_true(weapons.has(weapon_id), "missing WW1 weapon %s" % weapon_id)
	assert_false(weapons.has("rifle_m24"))


func test_get_weapon_for_class_returns_expected_weapon_by_side() -> void:
	var svc := ContentService.new()
	var support := svc.get_weapon_for_class("support")
	assert_eq(str(support.get("id", "")), "webley_mk6")
	assert_eq(str(support.get("name", "")), "Webley Mk VI")
	var german_support := svc.get_weapon_for_class("support", "german_empire")
	assert_eq(str(german_support.get("id", "")), "luger_p08")
	var rifle := svc.get_weapon_for_class("vanguard")
	assert_eq(str(rifle.get("id", "")), "smle_no1_mk3")
	var german_rifle := svc.get_weapon_for_class("vanguard", "german_empire")
	assert_eq(str(german_rifle.get("id", "")), "gewehr_98")
	var legacy := svc.get_weapon_for_class("support", "british_commonwealth", "wwii")
	assert_eq(str(legacy.get("id", "")), "pistol_1911")


func test_load_enemies_returns_british_and_german_archetypes() -> void:
	var svc := ContentService.new()
	var enemies := svc.load_enemies()
	assert_true(typeof(enemies) == TYPE_DICTIONARY)
	assert_eq(enemies.size(), 8)
	assert_true(enemies.has("british_rifleman"))
	assert_true(enemies.has("german_signaller"))
	assert_false(enemies.has("german_soldier"))
	for side in ["british_commonwealth", "german_empire"]:
		var side_roles: Dictionary = {}
		for enemy_id in enemies.keys():
			var entry: Dictionary = enemies[enemy_id]
			if str(entry.get("side", "")) == side:
				side_roles[str(entry.get("role", ""))] = true
		assert_eq(side_roles, {"rifleman": true, "bomber": true, "sniper": true, "signaller": true})


func test_get_default_enemy_ids_returns_sorted_active_ids() -> void:
	var svc := ContentService.new()
	var ids := svc.get_default_enemy_ids()
	assert_true(ids.size() == 8)
	assert_true(ids.has("german_rifleman"))
	assert_true(ids.has("british_rifleman"))
	var sorted := ids.duplicate()
	sorted.sort()
	assert_eq(ids, sorted)


func test_load_missions_returns_ww1_side_selectable_orders() -> void:
	var svc := ContentService.new()
	var missions := svc.load_missions()
	assert_true(typeof(missions) == TYPE_DICTIONARY)
	assert_eq(missions.size(), 2)
	assert_true(missions.has("ww1_over_the_top"))
	assert_true(missions.has("ww1_stand_to"))
	assert_false(missions.has("wwii_patrol"))
	var german_view := svc.get_mission("ww1_over_the_top", "german_empire")
	assert_eq(str(german_view.get("player_side", "")), "german_empire")
	assert_true((german_view.get("enemy_ids", []) as Array).has("british_rifleman"))
	var british_view := svc.get_mission("ww1_over_the_top", "british_commonwealth")
	assert_true((british_view.get("enemy_ids", []) as Array).has("german_rifleman"))


func test_pick_mission_for_era_returns_active_and_legacy_missions() -> void:
	var svc := ContentService.new()
	var mission := svc.pick_mission_for_era("ww1")
	assert_eq(str(mission.get("era", "")), "ww1")
	assert_eq(str(mission.get("id", "")), "ww1_over_the_top")
	assert_true(mission.has("enemy_ids"))
	var legacy := svc.pick_mission_for_era("wwii")
	assert_eq(str(legacy.get("era", "")), "wwii")
	assert_eq(str(legacy.get("id", "")), "wwii_patrol")


func test_load_maps_returns_shared_ancre_map_and_pocket_site() -> void:
	var svc := ContentService.new()
	var maps := svc.load_maps()
	assert_true(maps.has("ancre_trois_tilleuls"))
	assert_false(maps.has("wwii_shared_front"))
	var game_map := svc.get_map("ancre_trois_tilleuls")
	assert_eq(str(game_map.get("era", "")), "ww1")
	assert_greater_equal(float(game_map.get("half_extent", 0.0)) * 2.0, 1000.0)
	var site := svc.get_map_site("ancre_trois_tilleuls", "juniper_pocket")
	assert_false(site.is_empty())
	assert_eq(str(site.get("profile", "")), "strongpoint")
	assert_eq(str(svc.get_default_map_id()), "ancre_trois_tilleuls")
	var default_site := svc.get_default_site_for_map(game_map)
	assert_eq(str(default_site.get("id", "")), "juniper_pocket")
	# Legacy map remains readable for the legacy mission scene migration path.
	assert_false(svc.get_map("wwii_shared_front").is_empty())


func test_mission_ids_cover_both_ww1_missions_and_roles_bind_to_classes() -> void:
	var svc := ContentService.new()
	var mission_ids := svc.get_mission_ids_for_era("ww1")
	assert_eq(mission_ids, ["ww1_over_the_top", "ww1_stand_to"] as Array[String])
	var layout := svc.resolve_mission_layout("ww1_over_the_top", "ww1_over_the_top", "ww1", "british_commonwealth")
	assert_eq(str(layout.get("site_id", "")), "juniper_pocket")
	assert_eq(str(layout.get("weather", "")), "misty_dawn")
	assert_greater_equal((layout.get("objective_positions", []) as Array).size(), 4)
	assert_false((layout.get("player_spawns", []) as Array).is_empty())
	assert_eq(str(MissionLayout.fallback_legacy({}, "ww1", "legacy").get("site_id", "")), "legacy_field")
	assert_eq(svc.role_for_class("vanguard"), "rifleman")
	assert_eq(svc.role_for_class("marksman"), "sniper")
	assert_eq(svc.role_for_class("support"), "signaller")
	assert_eq(svc.role_for_class("specialist"), "bomber")
	assert_false(svc.load_roles().is_empty())
	assert_false(svc.load_sector().is_empty())
	assert_false(svc.load_identity().is_empty())
