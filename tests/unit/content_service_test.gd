extends "res://tests/framework/test_case.gd"

## Content service tests (Godot runtime JSON loading, active WW1 catalogs plus
## temporary legacy WW2 lookup compatibility for the legacy LAN scene).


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


func test_get_weapon_by_id_and_legacy_fallback() -> void:
	var svc := ContentService.new()
	assert_eq(str(svc.get_weapon("smle_no1_mk3").get("name", "")), "SMLE No.1 MkIII")
	assert_eq(str(svc.get_weapon("gewehr_98").get("name", "")), "Gewehr 98")
	assert_eq(str(svc.get_weapon("webley_mk6").get("id", "")), "webley_mk6")
	assert_eq(str(svc.get_weapon("shotgun_12ga").get("id", "")), "shotgun_12ga")
	assert_eq(str(svc.get_weapon("pistol_1911").get("id", "")), "pistol_1911")
	assert_eq(str(svc.get_weapon("rifle_m24").get("id", "")), "rifle_m24")
	assert_true(svc.get_weapon("missing").is_empty())


func test_load_enemies_returns_british_and_german_archetypes() -> void:
	var svc := ContentService.new()
	var enemies := svc.load_enemies()
	assert_true(typeof(enemies) == TYPE_DICTIONARY)
	assert_eq(enemies.size(), 12)
	assert_true(enemies.has("british_rifleman"))
	assert_true(enemies.has("german_signaller"))
	assert_true(enemies.has("british_sergeant"))
	assert_true(enemies.has("german_mg_gunner"))
	assert_false(enemies.has("german_soldier"))
	for side in ["british_commonwealth", "german_empire"]:
		var side_roles: Dictionary = {}
		for enemy_id in enemies.keys():
			var entry: Dictionary = enemies[enemy_id]
			if str(entry.get("side", "")) == side:
				side_roles[str(entry.get("role", ""))] = true
		assert_eq(side_roles, {"rifleman": true, "bomber": true, "sniper": true, "signaller": true, "sergeant": true, "mg_gunner": true})


func test_get_default_enemy_ids_returns_sorted_active_ids() -> void:
	var svc := ContentService.new()
	var ids := svc.get_default_enemy_ids()
	assert_true(ids.size() == 12)
	assert_true(ids.has("german_rifleman"))
	assert_true(ids.has("british_rifleman"))
	assert_true(ids.has("german_sergeant"))
	assert_true(ids.has("british_mg_gunner"))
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
	assert_false(svc.get_map("wwii_shared_front").is_empty())


func test_mission_ids_layout_and_company_catalogs_are_available() -> void:
	var svc := ContentService.new()
	var mission_ids := svc.get_mission_ids_for_era("ww1")
	assert_eq(mission_ids, ["ww1_over_the_top", "ww1_stand_to"] as Array[String])
	var layout := svc.resolve_mission_layout("ww1_over_the_top", "ww1_over_the_top", "ww1", "british_commonwealth")
	assert_eq(str(layout.get("site_id", "")), "juniper_pocket")
	assert_eq(str(layout.get("weather", "")), "misty_dawn")
	assert_greater_equal((layout.get("objective_positions", []) as Array).size(), 4)
	assert_false((layout.get("player_spawns", []) as Array).is_empty())
	assert_eq(str(MissionLayout.fallback_legacy({}, "ww1", "legacy").get("site_id", "")), "legacy_field")
	assert_false(svc.load_sector().is_empty())
	assert_false(svc.load_identity().is_empty())
	assert_eq((svc.load_kit_manifest().get("supported_patterns", []) as Array).size(), 8)
	assert_eq((svc.load_kit_patterns().get("capabilities", []) as Array).size(), 14)
	assert_eq((svc.load_company_traits().get("traits", {}) as Dictionary).size(), 16)
	assert_eq((svc.load_deeds().get("deeds", {}) as Dictionary).size(), 13)
	assert_true((svc.load_company_rules().get("recruitment", {}) as Dictionary).size() > 0)
	assert_false(svc.load_sector_missions().is_empty())
