extends "res://tests/framework/test_case.gd"

## WW1 UI contract checks: committed soldier/weapon asset binding, side-aware
## contracts and trench map markers, high-quality 3D showroom centerpieces
## (no old flat model cards), v4 hard-reset notice and active-screen copy
## isolation from WW2 references.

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
	"res://game/src/ui/world_backdrop_capture.gd",
	"res://game/src/ui/mercenary_showroom.gd",
	"res://game/src/ui/paper_style.gd",
	"res://game/src/ui/ink_stamp.gd",
	"res://game/src/ui/command_glyph.gd",
	"res://game/src/ui/command_emblem.gd",
	"res://game/src/ui/tactical_map.gd",
	"res://game/src/ui/platform_bay.gd",
	"res://game/src/ui/mercenary_model_preview.gd",
	"res://game/src/ui/mercenary_portrait.gd",
	"res://game/src/ui/ui_theme.gd",
	"res://game/src/ui/ww1_character_library.gd",
	"res://game/src/ui/company_ui.gd",
	"res://game/src/ui/hold_button.gd",
	"res://game/src/ui/ledger_paper.gd",
]
const BANNED_COPY: Array[String] = [
	"ww2", "wwii", "normandy", "cotentin", "1944", "sainte", "pointe du hoc", "vire rail",
	"english channel", "utah",
]

var _saved_selected := ""
var _saved_profile: Dictionary = {}
var _saved_save_service = null
var _saved_active_contract: ContractData = null


func before_each() -> void:
	_saved_selected = GameState.selected_merc_uuid
	_saved_profile = GameState.profile.duplicate(true)
	_saved_save_service = GameState.save_service
	_saved_active_contract = GameState.active_contract
	for path in [UI_SAVE_PATH, UI_JOURNAL_PATH]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	GameState.save_service = SaveServiceScript.new(UI_SAVE_PATH, UI_JOURNAL_PATH)
	GameState.new_profile(false)
	GameState.active_contract = null
	GameState.shell_tab_request = ""


func after_each() -> void:
	GameState.selected_merc_uuid = _saved_selected
	GameState.save_service = _saved_save_service
	GameState.profile = _saved_profile
	GameState.active_contract = _saved_active_contract
	if GameState.has_method("_hydrate_from_profile"):
		GameState.call("_hydrate_from_profile")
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
		assert_true(FileAccess.file_exists(WW1CharacterLibrary.weapon_path(WW1CharacterLibrary.weapon_id_for_faction(faction), 0)))
		assert_true(FileAccess.file_exists(WW1CharacterLibrary.manifest_path(faction)))
	assert_eq(WW1CharacterLibrary.faction_for_side("british_commonwealth"), "british")
	assert_eq(WW1CharacterLibrary.faction_for_side("german_empire"), "german")
	assert_eq(WW1CharacterLibrary.faction_for_side("anything"), "british")
	assert_eq(WW1CharacterLibrary.side_for_faction("german"), "german_empire")
	assert_eq(WW1CharacterLibrary.weapon_id_for_faction("british"), "smle_no1_mk3")
	assert_eq(WW1CharacterLibrary.weapon_id_for_faction("german"), "gewehr_98")
	assert_eq(WW1CharacterLibrary.faction_color("british"), UITheme.COLOR_KHAKI)
	assert_eq(WW1CharacterLibrary.faction_color("german"), UITheme.COLOR_FELDGRAU)
	var brit := MercenaryData.new("merc-0123456789abcdef")
	brit.origin = MercenaryData.Origin.new("ww1", "welsh_collier", "Welsh Collier", "Cut coal in the Valleys.")
	brit.kit = MercenaryData.KitRecipe.new("line", "issue", [], 0)
	var ger := MercenaryData.new("merc-fedcba9876543210")
	ger.origin = MercenaryData.Origin.new("ww1", "ruhr_miner", "Ruhr Miner", "Dug seams in the Ruhr.")
	ger.kit = MercenaryData.KitRecipe.new("line", "issue", [], 0)
	assert_eq(WW1CharacterLibrary.faction_for_merc(brit), "british", "origin era defaults to the era side, not origin nationality")
	assert_eq(WW1CharacterLibrary.faction_for_merc(ger), "british")
	assert_eq(WW1CharacterLibrary.faction_for_merc(ger, "german_empire"), "german", "contract side overrides origin")
	assert_eq(WW1CharacterLibrary.faction_for_merc(null, ""), "british")
	assert_eq(IdentityRules.helmet_variant_for_side("british_commonwealth", "issue"), "brodie")
	assert_eq(IdentityRules.helmet_variant_for_side("british_commonwealth", "veteran"), "brodie_netted")
	assert_eq(IdentityRules.helmet_variant_for_side("german_empire", "issue"), "stahlhelm")
	assert_eq(IdentityRules.helmet_variant_for_side("german_empire", "signature"), "stahlhelm_netted")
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
	for pattern_id in MercenaryData.V4_PATTERNS:
		for side in ["british_commonwealth", "german_empire"]:
			for tier in MercenaryData.V4_KIT_TIERS:
				var merc := MercenaryData.new("merc-%s-%s-%s" % [pattern_id, side, tier])
				merc.kit = MercenaryData.KitRecipe.new(str(pattern_id), str(tier), [], 0)
				var helmet := IdentityRules.helmet_variant_for_side(str(side), str(tier))
				if side == "british_commonwealth":
					assert_true(["brodie", "brodie_netted"].has(helmet), "British contracts draw Brodie headgear")
				else:
					assert_true(["stahlhelm", "stahlhelm_netted"].has(helmet), "German contracts draw Stahlhelm headgear")


func test_side_selectable_contracts_show_badges_colours_and_trench_map_pins() -> void:
	var content := ContentService.new()
	var patterns: Variant = content.load_kit_patterns().get("patterns", {})
	assert_true(patterns is Dictionary and (patterns as Dictionary).size() >= 10)
	var founder: Dictionary = GameState.roster_dicts()[0] as Dictionary
	var british_kit: Dictionary = GameState.resolve_merc_kit(founder, "british_commonwealth", "ww1")
	var german_kit: Dictionary = GameState.resolve_merc_kit(founder, "german_empire", "ww1")
	var british_labels: String = " ".join(british_kit.get("labels", []) as Array)
	var german_labels: String = " ".join(german_kit.get("labels", []) as Array)
	assert_true(british_labels.contains("SMLE"), "British kit resolves SMLE: %s" % british_labels)
	assert_true(german_labels.contains("Gewehr 98"), "German kit resolves Gewehr 98: %s" % german_labels)
	assert_ne(ContractRules.side_color_for("british_commonwealth"), ContractRules.side_color_for("german_empire"))
	assert_eq(ContractRules.side_short_label_for("british_commonwealth"), "BRITISH")
	assert_eq(ContractRules.side_short_label_for("german_empire"), "GERMAN")

	var hub: Control = (load("res://game/src/ui/hub.tscn") as PackedScene).instantiate() as Control
	hub.call("_ready")
	hub.call("_switch_tab", "deploy", false)
	hub.call("_refresh_deploy")
	var orders: Array = hub.get("_orders")
	assert_true(orders.size() >= 2)
	var cards := hub.find_child("OrdersCards", true, false) as VBoxContainer
	assert_eq(cards.get_child_count(), orders.size())
	var seen_sides: Dictionary = {}
	for i in range(orders.size()):
		var c: ContractData = orders[i]
		seen_sides[c.player_side] = true
		var card := cards.get_child(i) as Button
		assert_true(card.text.contains(ContractRules.side_short_label(c)))
		assert_true(card.text.contains("FEE"))
	assert_true(seen_sides.has("british_commonwealth") and seen_sides.has("german_empire"), "offerings mix both sides")
	var map := hub.find_child("OperationsMap", true, false) as TacticalMap
	assert_is_not_null(map)
	var pins := map.get_active_pins()
	assert_eq(pins.size(), orders.size())
	for i in range(pins.size()):
		var c: ContractData = orders[i]
		assert_eq(str(pins[i].get("side", "")), c.player_side)
		assert_eq(pins[i].get("side_color"), ContractRules.side_color_for(c.player_side))
	if pins.size() >= 2:
		assert_ne(Vector2(float(pins[0].get("x", 0.0)), float(pins[0].get("y", 0.0))), Vector2(float(pins[1].get("x", 0.0)), float(pins[1].get("y", 0.0))))
	var kit_side_btn := hub.find_child("KitSideToggle", true, false) as Button
	var side_before: String = kit_side_btn.text
	kit_side_btn.pressed.emit()
	assert_ne(kit_side_btn.text, side_before, "kit preview side toggle cycles the era side manifest")
	var map_labels: Array = TacticalMap.map_label_texts()
	assert_has(map_labels, "BRITISH LINE")
	assert_has(map_labels, "GERMAN LINE")
	assert_has(map_labels, "NO MAN'S LAND")
	# Map labels stay legible: no sub-10px map text.
	assert_greater_equal(TacticalMap.MAP_LABEL_FONT_SIZE, 11)
	assert_greater_equal(TacticalMap.MAP_COORD_FONT_SIZE, 10)
	assert_greater_equal(StrategicMapRules.sector_landmarks().size(), 5)
	hub.free()


func _assert_no_old_model_widgets(root: Node, label: String) -> void:
	assert_true(root.find_children("*", "MercenaryModelPreview", true, false).is_empty(), "%s must not use old MercenaryModelPreview cards" % label)
	assert_true(root.find_children("*", "MercenaryPortrait", true, false).is_empty(), "%s must not use old 2D portraits" % label)


func _assert_showroom(root: Node, node_name: String, label: String, expected_faction: String = "", min_height: int = 900) -> void:
	_assert_no_old_model_widgets(root, label)
	var show = root.find_child(node_name, true, false)
	assert_is_not_null(show, "%s showroom missing: %s" % [label, node_name])
	if show == null:
		return
	assert_true(show.has_method("get_viewport_node"), "%s is not a MercenaryShowroom3D" % label)
	if not show.has_method("get_viewport_node"):
		return
	assert_true(bool(show.call("is_using_ww1_rig")), "%s must use the real WW1 GLB" % label)
	assert_eq(int(show.call("get_character_lod")), 0, "%s must render LOD0" % label)
	var path := str(show.call("get_character_asset_path"))
	assert_true(path.begins_with("res://game/assets/ww1/characters/") and path.ends_with("_lod0.glb"), "%s asset path %s" % [label, path])
	if expected_faction != "":
		assert_eq(str(show.call("get_character_faction")), expected_faction, "%s side/faction" % label)
	var vp: Variant = show.call("get_viewport_node")
	if vp is SubViewport:
		assert_eq((vp as SubViewport).msaa_3d, Viewport.MSAA_4X, "%s MSAA 4x" % label)
		assert_eq((vp as SubViewport).screen_space_aa, Viewport.SCREEN_SPACE_AA_FXAA, "%s FXAA" % label)
		assert_true((vp as SubViewport).use_debanding, "%s debanding" % label)
		assert_true((vp as SubViewport).transparent_bg, "%s transparent" % label)
		assert_greater_equal(int((show.call("get_render_target_size") as Vector2i).y), min_height, "%s viewport target %s" % [label, str(show.call("get_render_target_size"))])
	var cont: Variant = show.call("get_container")
	if cont is SubViewportContainer:
		assert_true((cont as SubViewportContainer).stretch, "%s stretch" % label)
		assert_eq((cont as SubViewportContainer).texture_filter, CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC, "%s anisotropic filter" % label)
	assert_is_not_null(show.call("get_weapon_node"), "%s weapon node" % label)
	assert_true(["smle_no1_mk3", "gewehr_98"].has(str(show.call("get_weapon_id"))), "%s weapon %s" % [label, str(show.call("get_weapon_id"))])
	assert_greater_equal((show.call("get_light_nodes") as Array).size(), 4, "%s light rig" % label)


func test_boot_hub_lobby_results_showrooms_and_3tab_shell() -> void:
	var boot: Control = (load("res://game/src/ui/boot.tscn") as PackedScene).instantiate() as Control
	boot.call("_build_ui")
	assert_is_not_null(boot.find_child("BootTitle", true, false), "BootTitle")
	assert_true((boot.find_child("BootTitle", true, false) as Label).text.contains("JANUS"))
	assert_is_not_null(boot.find_child("BootMenuPanel", true, false), "BootMenuPanel")
	_assert_showroom(boot, "BootMercShowroom", "Boot", "british", 900)
	boot.free()

	var hub: Control = (load("res://game/src/ui/hub.tscn") as PackedScene).instantiate() as Control
	hub.call("_ready")
	assert_eq(str(hub.get("_active_tab")), "deploy")
	assert_eq((hub.find_child("Tab_section", true, false) as Button).text, "MERCENARIES")
	for removed in ["Tab_armory", "ArmoryBay", "DeployActiveBay"]:
		assert_is_null(hub.find_child(removed, true, false))
	assert_is_not_null(hub.find_child("MusterHeroName", true, false), "MusterHeroName")
	_assert_showroom(hub, "DeployMercShowroom", "Deploy", "", 900)
	hub.call("_switch_tab", "section", false)
	_assert_showroom(hub, "DossierShowroom", "Mercenaries roster", "", 900)
	hub.call("_switch_section_pane", "hiring", false)
	hub.call("_refresh_hiring")
	_assert_showroom(hub, "HiringCandidateShowroom", "Hiring", "", 900)
	hub.call("_switch_section_pane", "hall", false)
	hub.call("_refresh_hall")
	_assert_no_old_model_widgets(hub, "Hall")
	hub.call("_switch_tab", "lan", false)
	_assert_showroom(hub, "LobbyMercShowroom", "LAN", "", 900)
	hub.free()

	GameState.active_contract = ContractData.new("ww1_stand_to", "ww1", false, "ww1_stand_to", "british_commonwealth")
	GameState.start_mission(GameState.active_contract)
	GameState.complete_objective(GameState.objectives[0].id)
	GameState.extract_all(0.0, "extracted_all")
	var results: Control = (load("res://game/src/ui/results.tscn") as PackedScene).instantiate() as Control
	results.call("_ready")
	assert_is_not_null(results.find_child("DeployedName", true, false), "DeployedName")
	assert_true((results.find_child("DeployedName", true, false) as Label).text.length() > 0)
	assert_is_not_null(results.find_child("DeployedStamp", true, false), "DeployedStamp")
	assert_is_not_null(results.find_child("LedgerBreakdown", true, false), "LedgerBreakdown")
	_assert_showroom(results, "ResultsMercShowroom", "Results", "british", 900)
	results.free()

	GameState.active_contract = null
	var lobby: Control = (load("res://game/src/ui/lobby.tscn") as PackedScene).instantiate() as Control
	lobby.call("_ready")
	assert_is_not_null(lobby.find_child("LobbyPanel", true, false), "LobbyPanel")
	assert_is_not_null(lobby.find_child("LobbyMercShowroom", true, false), "LobbyMercShowroom")
	_assert_no_old_model_widgets(lobby, "Lobby")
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
	assert_eq(int(reset.get("version", 0)), 4)
	assert_eq(str(reset.get("schema", "")), "janus-company-v1")
	GameState.profile = reset
	GameState.call("_hydrate_from_profile")
	var screen: Control = (load("res://game/src/ui/profile.tscn") as PackedScene).instantiate() as Control
	screen.call("_ready")
	var note := screen.find_child("ProfileLocalNote", true, false) as Label
	assert_is_not_null(note)
	assert_true(note.text.contains("SAVE V4"))
	var summary := screen.find_child("ProfileSummaryLabel", true, false) as Label
	assert_true(summary.text.contains("SCHEMA  v4 janus-company-v1"))
	assert_true(summary.text.contains("HALL"))
	screen.free()
