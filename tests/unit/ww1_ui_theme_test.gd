extends "res://tests/framework/test_case.gd"

## WW1 UI re-theme checks: committed soldier/weapon asset binding, side-aware
## contracts and trench map markers, unarmed/armed showroom previews, hard
## reset v3 notice and active-screen copy isolation from WW2 references.

const SaveServiceScript = preload("res://game/src/app/save_service.gd")
const UI_SAVE_PATH := "user://test_ww1_ui_theme_save.json"
const UI_JOURNAL_PATH := "user://test_ww1_ui_theme_journal.json"
const ACTIVE_UI_SCRIPTS: Array[String] = [
	"res://game/src/rules/story_copy.gd",
	"res://game/src/rules/strategic_map_rules.gd",
	"res://game/src/rules/contract_rules.gd",
	"res://game/src/rules/loading_rules.gd",
	"res://game/src/ui/boot.gd",
	"res://game/src/ui/hub.gd",
	"res://game/src/ui/loading.gd",
	"res://game/src/ui/results.gd",
	"res://game/src/ui/settings.gd",
	"res://game/src/ui/profile.gd",
	"res://game/src/ui/lobby.gd",
	"res://game/src/ui/lobby_panel.gd",
	"res://game/src/ui/onboarding_overlay.gd",
	"res://game/src/ui/command_backdrop.gd",
	"res://game/src/ui/command_glyph.gd",
	"res://game/src/ui/command_emblem.gd",
	"res://game/src/ui/tactical_map.gd",
	"res://game/src/ui/platform_bay.gd",
	"res://game/src/ui/mercenary_model_preview.gd",
	"res://game/src/ui/mercenary_portrait.gd",
	"res://game/src/ui/ui_theme.gd",
	"res://game/src/ui/ww1_character_library.gd",
]
const BANNED_COPY: Array[String] = [
	"ww2",
	"wwii",
	"normandy",
	"cotentin",
	"1944",
	"sainte",
	"pointe du hoc",
	"vire rail",
	"english channel",
	"utah",
]

var _saved_roster: Array[MercenaryData] = []
var _saved_selected := ""
var _saved_profile: Dictionary = {}
var _saved_save_service = null
var _saved_active_contract: ContractData = null


func before_each() -> void:
	_saved_roster = GameState.roster.duplicate()
	_saved_selected = GameState.selected_merc_uuid
	_saved_profile = GameState.profile.duplicate(true)
	_saved_save_service = GameState.save_service
	_saved_active_contract = GameState.active_contract
	for path in [UI_SAVE_PATH, UI_JOURNAL_PATH]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	GameState.save_service = SaveServiceScript.new(UI_SAVE_PATH, UI_JOURNAL_PATH)
	GameState.profile = GameState.save_service.default_profile()
	GameState.roster.clear()
	GameState.recruit_candidates.clear()
	GameState.active_contract = null
	GameState.shell_tab_request = ""
	var first := MercenaryData.new("merc-00000000000004b9")
	first.name = "Duncan MacLeod"
	first.nickname = "Highlander"
	first.origin = MercenaryData.Origin.new("ww1", "scottish_highlander", "Scottish Highlander", "Highland infantryman")
	first.look = MercenaryData.Look.new("fair", "seasoned", "lean", "clean")
	first.recruit_tier = "volunteer"
	first.traits = ["steady_nerves", "keen_eye"]
	first.kit = MercenaryData.KitRecipe.new("line", "issue", [], 0)
	# IdentityRules.ensure_identity() removed - identity fields set directly
	var second := MercenaryData.new("merc-00000000000004ba")
	second.name = "Hans Weber"
	second.nickname = "Forester"
	second.origin = MercenaryData.Origin.new("ww1", "bavarian_forester", "Bavarian Forester", "Black Forest hunter")
	second.look = MercenaryData.Look.new("tan", "seasoned", "lean", "clean")
	second.recruit_tier = "volunteer"
	second.traits = ["steady_nerves", "iron_gut"]
	second.kit = MercenaryData.KitRecipe.new("marksman", "issue", [], 0)
	# IdentityRules.ensure_identity() removed - identity fields set directly
	GameState.roster.append(first)
	GameState.roster.append(second)
	GameState.selected_merc_uuid = first.uuid


func after_each() -> void:
	GameState.roster.clear()
	for merc in _saved_roster:
		GameState.roster.append(merc)
	GameState.selected_merc_uuid = _saved_selected
	GameState.profile = _saved_profile
	GameState.save_service = _saved_save_service
	GameState.active_contract = _saved_active_contract
	for path in [UI_SAVE_PATH, UI_JOURNAL_PATH]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _chip(chip: PanelContainer) -> String:
	var label := chip.find_child("ChipLabel", true, false) as Label
	return label.text if label != null else ""


func test_ww1_character_catalogue_assets_sides_and_fallbacks() -> void:
	for faction in WW1CharacterLibrary.FACTIONS:
		for lod in [0, 1]:
			var path := WW1CharacterLibrary.asset_path(faction, lod)
			assert_true(FileAccess.file_exists(path), "missing WW1 character asset %s" % path)
			assert_true(WW1CharacterLibrary.asset_exists(faction, lod))
			assert_false(path.contains("assets/characters/"), "UI preview must not bind legacy WW2 GLBs")
		assert_true(WW1CharacterLibrary.weapon_exists(faction))
		assert_true(
			FileAccess.file_exists(
				WW1CharacterLibrary.weapon_path(WW1CharacterLibrary.weapon_id_for_faction(faction), 0)
			)
		)
		assert_true(FileAccess.file_exists(WW1CharacterLibrary.manifest_path(faction)))
	assert_eq(WW1CharacterLibrary.faction_for_side("british_commonwealth"), "british")
	assert_eq(WW1CharacterLibrary.faction_for_side("german_empire"), "german")
	assert_eq(WW1CharacterLibrary.faction_for_side("anything"), "british")
	assert_eq(WW1CharacterLibrary.side_for_faction("german"), "german_empire")
	assert_eq(WW1CharacterLibrary.weapon_id_for_faction("british"), "smle_no1_mk3")
	assert_eq(WW1CharacterLibrary.weapon_id_for_faction("german"), "gewehr_98")
	assert_eq(WW1CharacterLibrary.faction_color("british"), UITheme.COLOR_KHAKI)
	assert_eq(WW1CharacterLibrary.faction_color("german"), UITheme.COLOR_FELDGRAU)
	var brit := MercenaryData.new("catalog-brit")
	brit.name = "British Merc"
	brit.nickname = "Brit"
	brit.origin = MercenaryData.Origin.new("ww1", "welsh_collier", "Welsh Collier", "Coal miner from Wales")
	brit.look = MercenaryData.Look.new("fair", "seasoned", "lean", "clean")
	brit.recruit_tier = "volunteer"
	brit.traits = ["steady_nerves", "strong_back"]
	brit.kit = MercenaryData.KitRecipe.new("line", "issue", [], 0)
	var ger := MercenaryData.new("catalog-ger")
	ger.name = "German Merc"
	ger.nickname = "Ger"
	ger.origin = MercenaryData.Origin.new("ww1", "ruhr_miner", "Ruhr Miner", "Industrial miner from Ruhr")
	ger.look = MercenaryData.Look.new("tan", "seasoned", "lean", "clean")
	ger.recruit_tier = "volunteer"
	ger.traits = ["steady_nerves", "iron_gut"]
	ger.kit = MercenaryData.KitRecipe.new("marksman", "issue", [], 0)
	assert_eq(WW1CharacterLibrary.faction_for_merc(brit), "british")
	assert_eq(WW1CharacterLibrary.faction_for_merc(ger), "german")
	assert_eq(WW1CharacterLibrary.faction_for_merc(brit, "german_empire"), "german", "contract side overrides origin")
	assert_eq(WW1CharacterLibrary.faction_for_merc(null, ""), "british")
	assert_eq(WW1CharacterLibrary.side_for_faction("british"), "british_commonwealth")
	assert_eq(WW1CharacterLibrary.side_for_faction("german"), "german_empire")
	assert_eq(WW1CharacterLibrary.faction_for_origin("scottish_highlander"), "british")
	assert_eq(WW1CharacterLibrary.faction_for_origin("prussian_landowner"), "german")
	assert_eq(WW1CharacterLibrary.faction_for_origin("unknown"), "british")
	assert_eq(WW1CharacterLibrary.faction_info("british").get("helmet_glyph"), "brodie")
	assert_eq(WW1CharacterLibrary.faction_info("german").get("helmet_glyph"), "stahlhelm")
	var extracted := WW1CharacterLibrary.load_character("german", 1)
	assert_false(extracted.is_empty())
	var root := extracted.get("root") as Node3D
	var skeleton := extracted.get("skeleton") as Skeleton3D
	var mesh := extracted.get("mesh") as MeshInstance3D
	assert_is_not_null(root)
	assert_is_not_null(skeleton)
	assert_is_not_null(mesh)
	if skeleton != null:
		assert_eq(skeleton.get_bone_count(), 53)
	if mesh != null:
		assert_greater_equal(mesh.mesh.get_surface_count(), 1)
		var mat := mesh.mesh.surface_get_material(0) as StandardMaterial3D
		assert_is_not_null(mat)
		if mat != null:
			assert_is_not_null(mat.albedo_texture)
			assert_is_not_null(mat.normal_texture)
	if root != null:
		root.free()
	assert_true(WW1CharacterLibrary.load_character("missing", 0).is_empty())
	assert_true(WW1CharacterLibrary.load_weapon("missing_weapon") == null)
	for seed_value in range(40):
		var seed_val := RecruitmentRules.seed_for(["ww1-ui-theme-test", seed_value])
		var candidate := RecruitmentRules.generate_candidate(
			seed_val, "ww1", "volunteer", [], [], "", {"supported_patterns": ["line", "marksman", "heavy", "support"]}
		)
		assert_false(candidate.has("error"), "failed to generate candidate: %s" % candidate.get("error", "unknown"))
		var origin_id := str(candidate["origin"]["origin_id"])
		var faction := WW1CharacterLibrary.faction_for_origin(origin_id)
		var side := WW1CharacterLibrary.side_for_faction(faction)
		var expected_palette := IdentityRules.side_palette(side)
		var expected_helmet := IdentityRules.helmet_variant_for_side(side, "issue")
		if faction == "british":
			assert_true(
				["brodie", "brodie_netted"].has(expected_helmet), "British origins should draw Brodie headgear"
			)
			assert_true(["khaki", "sand", "field_brown"].has(expected_palette))
		else:
			assert_true(
				["stahlhelm", "stahlhelm_netted"].has(expected_helmet),
				"German origins should draw Stahlhelm headgear"
			)
			assert_true(["feldgrau", "slate", "field_brown"].has(expected_palette))


func test_side_selectable_contracts_show_badges_colours_and_trench_map_pins() -> void:
	var content := ContentService.new()
	assert_eq(content.role_label_for_class("vanguard"), "Rifleman")
	assert_eq(content.role_label_for_class("specialist"), "Bomber")
	assert_eq(content.role_label_for_class("marksman"), "Sniper")
	assert_eq(content.role_label_for_class("support"), "Signaller-Bearer")
	assert_eq(content.get_weapon_for_class("vanguard", "british_commonwealth").get("id"), "smle_no1_mk3")
	assert_eq(content.get_weapon_for_class("vanguard", "german_empire").get("id"), "gewehr_98")
	assert_eq(content.get_weapon_for_class("support", "british_commonwealth").get("id"), "webley_mk6")
	assert_eq(content.get_weapon_for_class("support", "german_empire").get("id"), "luger_p08")
	var british_kit: Dictionary = content.role_kit_for_class("specialist", "british_commonwealth") as Dictionary
	var german_kit: Dictionary = content.role_kit_for_class("specialist", "german_empire") as Dictionary
	assert_true(british_kit.has("mills_no5"))
	assert_true(german_kit.has("stielhandgranate_m1917"))
	assert_ne(ContractRules.side_color_for("british_commonwealth"), ContractRules.side_color_for("german_empire"))
	assert_eq(ContractRules.side_short_label_for("british_commonwealth"), "BRITISH")
	assert_eq(ContractRules.side_short_label_for("german_empire"), "GERMAN")

	var hub: Control = (load("res://game/src/ui/hub.tscn") as PackedScene).instantiate() as Control
	hub.call("_ready")
	hub.call("_switch_tab", "contracts", false)
	var british := ContractData.new("ww1_over_the_top", "ww1", false, "ww1_over_the_top", "british_commonwealth")
	british.reveal()
	var german := ContractData.new("ww1_stand_to", "ww1", true, "ww1_stand_to", "german_empire")
	german.reveal()
	hub.set("_contracts", [british, german] as Array[ContractData])
	hub.set("_selected_contract_index", 0)
	hub.call("_select_contract", 0)
	var cards := hub.find_child("ContractCards", true, false) as HBoxContainer
	assert_eq(cards.get_child_count(), 2)
	assert_true((cards.get_child(0) as Button).text.contains("BRITISH"))
	assert_true((cards.get_child(1) as Button).text.contains("GERMAN"))
	var side_chip := hub.find_child("ContractSideChip", true, false) as PanelContainer
	assert_is_not_null(side_chip)
	assert_eq(_chip(side_chip), "BRITISH")
	assert_eq(side_chip.get_meta("chip_color"), ContractRules.side_color_for("british_commonwealth"))
	hub.call("_select_contract", 1)
	assert_eq(_chip(side_chip), "GERMAN")
	assert_eq(side_chip.get_meta("chip_color"), ContractRules.side_color_for("german_empire"))
	var map := hub.find_child("TacticalMap", true, false) as TacticalMap
	assert_is_not_null(map)
	var pins := map.get_active_pins()
	assert_eq(pins.size(), 2)
	assert_eq(str(pins[0].get("side", "")), "british_commonwealth")
	assert_eq(str(pins[1].get("side", "")), "german_empire")
	assert_eq(pins[0].get("side_color"), ContractRules.side_color_for("british_commonwealth"))
	assert_eq(pins[1].get("side_color"), ContractRules.side_color_for("german_empire"))
	assert_ne(
		Vector2(float(pins[0].get("x", 0.0)), float(pins[0].get("y", 0.0))),
		Vector2(float(pins[1].get("x", 0.0)), float(pins[1].get("y", 0.0)))
	)
	var legend_labels := 0
	var legend := hub.find_child("MapLegend", true, false) as HBoxContainer
	for child in legend.get_children():
		if child is Label and ((child as Label).text == "BRITISH" or (child as Label).text == "GERMAN"):
			legend_labels += 1
	assert_eq(legend_labels, 2, "legend should show British and German side markers")
	var map_labels := TacticalMap.map_label_texts()
	assert_has(map_labels, "BRITISH LINE")
	assert_has(map_labels, "GERMAN LINE")
	assert_has(map_labels, "NO MAN'S LAND")
	assert_greater_equal(StrategicMapRules.sector_landmarks().size(), 5)
	hub.free()


func test_boot_hub_lobby_results_previews_bind_ww1_assets_and_armory_holds_rifle() -> void:
	var boot: Control = (load("res://game/src/ui/boot.tscn") as PackedScene).instantiate() as Control
	boot.call("_build_ui")
	var boot_preview := boot.find_child("BootModelPreview", true, false) as MercenaryModelPreview
	assert_is_not_null(boot_preview)
	assert_true(boot_preview.is_using_ww1_rig())
	assert_true(boot_preview.get_character_asset_path().begins_with("res://game/assets/eras/ww1/characters/"))
	assert_false(boot_preview.is_armed())
	boot.free()

	var hub: Control = (load("res://game/src/ui/hub.tscn") as PackedScene).instantiate() as Control
	hub.call("_ready")
	var deploy_bay := hub.find_child("DeployActiveBay", true, false) as PlatformBay
	assert_true(deploy_bay.get_model().is_using_ww1_rig())
	assert_false(deploy_bay.get_model().is_armed())
	hub.call("_switch_tab", "deploy", false)
	(hub.find_child("DeployLockButton", true, false) as Button).pressed.emit()
	var contracts: Array = hub.get("_contracts")
	assert_greater_equal(contracts.size(), 2)
	# Force a German contract so the armory preview and weapon follow the side.
	var german := ContractData.new("ww1_over_the_top", "ww1", false, "ww1_over_the_top", "german_empire")
	german.reveal()
	hub.set("_contracts", [german] as Array[ContractData])
	hub.set("_selected_contract_index", 0)
	hub.call("_select_contract", 0)
	hub.call("_on_lock_contract_pressed")
	assert_eq(hub.get("_active_tab"), "armory")
	var armory_bay := hub.find_child("ArmoryBay", true, false) as PlatformBay
	assert_is_not_null(armory_bay)
	var armory_model := armory_bay.get_model()
	assert_is_not_null(armory_model)
	assert_true(armory_model.is_using_ww1_rig())
	assert_eq(armory_model.get_character_faction(), "german")
	assert_eq(armory_model.get_character_asset_id(), "german_rifleman_lod0")
	assert_true(armory_model.is_armed())
	assert_is_not_null(armory_model.get_weapon_node())
	assert_eq(armory_model.get_weapon_node().name, "Gun")
	# Hidden tabs must stop rendering their previews.
	hub.call("_switch_tab", "deploy", false)
	assert_eq(armory_model.get_viewport_node().render_target_update_mode, SubViewport.UPDATE_DISABLED)
	hub.free()

	GameState.active_contract = ContractData.new(
		"ww1_stand_to", "ww1", false, "ww1_stand_to", "british_commonwealth"
	)
	GameState.active_contract.reveal()
	GameState.last_result = "completed"
	GameState.objectives.clear()
	var results: Control = (load("res://game/src/ui/results.tscn") as PackedScene).instantiate() as Control
	results.call("_ready")
	var manifest_preview := results.find_child("ManifestModel", true, false) as MercenaryModelPreview
	assert_is_not_null(manifest_preview)
	assert_true(manifest_preview.is_using_ww1_rig())
	assert_eq(manifest_preview.get_character_faction(), "british")
	results.free()

	var lobby: Control = (load("res://game/src/ui/lobby.tscn") as PackedScene).instantiate() as Control
	lobby.call("_ready")
	var lobby_preview := lobby.find_child("LobbyMercPreview", true, false) as MercenaryModelPreview
	assert_is_not_null(lobby_preview)
	assert_true(lobby_preview.is_using_ww1_rig())
	assert_eq(lobby_preview.get_character_faction(), "british")
	lobby.free()


func test_active_ui_scripts_avoid_ww2_normandy_copy_and_keep_concise_copy() -> void:
	for script_path in ACTIVE_UI_SCRIPTS:
		var text := FileAccess.get_file_as_string(script_path).to_lower()
		assert_false(text.is_empty(), "missing active UI script %s" % script_path)
		for banned in BANNED_COPY:
			assert_false(text.contains(banned), "%s should not contain '%s'" % [script_path, banned])
	var copy := StoryCopy.BOOT_SUBTITLE + " " + StoryCopy.BOOT_DESCRIPTION + " " + StoryCopy.HUB_SUBTITLE
	assert_true(copy.contains("1916") or copy.contains("Ancre"))
	assert_less(StoryCopy.BOOT_DESCRIPTION.length(), 240, "boot copy should stay concise")
	assert_less(StoryCopy.BRIEFING_COMPANY_NOTE.length(), 190, "briefing note should stay concise")
	assert_less(StoryCopy.BRIEFING_TIP.length(), 180, "briefing tip should stay concise")
	assert_has(StoryCopy.BOOT_TAGS, "SOMME 1916")
	assert_false(StoryCopy.BOOT_TAGS.has("WW1 SOMME 1916"))

	# Hard-reset warning stays truthful in the local profile surface.
	var v2 := {
		"version": 2,
		"profile": {"id": "legacy", "version": 2, "era_pref": "wwii", "roster": [], "player_xp": 40, "player_level": 1},
		"deployment_journal": {"entries": []},
		"settings": {},
	}
	var legacy := FileAccess.open(UI_SAVE_PATH, FileAccess.WRITE)
	assert_is_not_null(legacy)
	legacy.store_string(JSON.stringify(v2))
	legacy.close()
	var reset: Dictionary = GameState.save_service.load_profile()
	assert_eq(int(reset.get("version", 0)), 3)
	GameState.profile = reset
	var screen: Control = (load("res://game/src/ui/profile.tscn") as PackedScene).instantiate() as Control
	screen.call("_ready")
	var note := screen.find_child("ProfileLocalNote", true, false) as Label
	assert_is_not_null(note)
	assert_true(note.text.contains("SAVE V3"))
	var status := screen.find_child("SaveStatusLabel", true, false) as Label
	assert_true(status.text.contains("WW1") and status.text.contains("v3"))
	screen.free()
