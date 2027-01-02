extends "res://tests/framework/test_case.gd"

## Loading transition rules, resource planning, headless fast path, failure
## message and return-to-command tests.

var _saved_contract: ContractData = null
var _saved_mission_started := false
var _saved_roster: Array[MercenaryData] = []
var _saved_selected := ""
var _saved_save_service = null
var _saved_profile: Dictionary = {}
var _saved_objectives: Array[ObjectiveData] = []


func before_each() -> void:
	_saved_contract = GameState.active_contract
	_saved_mission_started = GameState.mission_started
	_saved_roster = GameState.roster.duplicate()
	_saved_selected = GameState.selected_merc_uuid
	_saved_save_service = GameState.save_service
	_saved_profile = GameState.profile.duplicate(true)
	_saved_objectives = GameState.objectives.duplicate()


func after_each() -> void:
	GameState.active_contract = _saved_contract
	GameState.mission_started = _saved_mission_started
	GameState.roster.clear()
	for merc in _saved_roster:
		GameState.roster.append(merc)
	GameState.selected_merc_uuid = _saved_selected
	GameState.save_service = _saved_save_service
	GameState.profile = _saved_profile
	GameState.objectives.clear()
	for obj in _saved_objectives:
		GameState.objectives.append(obj)
	GameState.shell_tab_request = ""


func _chip_text(chip: PanelContainer) -> String:
	var label := chip.find_child("ChipLabel", true, false) as Label
	return label.text if label != null else ""


func test_loading_rules_progress_helpers_stage_labels_and_messages() -> void:
	assert_greater(LoadingRules.MIN_DISPLAY_SECONDS, 0.0)
	assert_greater(LoadingRules.TIMEOUT_SECONDS, LoadingRules.MIN_DISPLAY_SECONDS)
	assert_in_delta(LoadingRules.overall_progress(0.0, 10.0), 0.0, 0.0001)
	assert_in_delta(LoadingRules.overall_progress(5.0, 10.0), 0.5, 0.0001)
	assert_in_delta(LoadingRules.overall_progress(20.0, 10.0), 1.0, 0.0001)
	assert_in_delta(LoadingRules.overall_progress(2.0, 0.0), 1.0, 0.0001)
	assert_eq(LoadingRules.percent(0.0), 0)
	assert_eq(LoadingRules.percent(0.505), 51)
	assert_eq(LoadingRules.percent(2.0), 100)
	assert_eq(
		LoadingRules.stage_label_for_path("res://game/assets/eras/ww1/characters/british/british_rifleman_lod0.glb"),
		"Loading era character assets"
	)
	assert_eq(
		LoadingRules.stage_label_for_path("res://game/assets/audio/ui_confirm.wav"), "Loading audio beds and cues"
	)
	assert_eq(
		LoadingRules.stage_label_for_path("res://game/shaders/post_process.gdshader"), "Compiling mission shaders"
	)
	assert_eq(LoadingRules.stage_label_for_path("res://game/data/missions.json"), "Reading local content tables")
	assert_eq(LoadingRules.stage_label_for_path("res://game/src/ui/mission.tscn"), "Preparing mission scenes and world")
	assert_eq(
		LoadingRules.stage_label_for_path("res://game/src/ui/mission_flow.tscn"), "Preparing mission scenes and world"
	)
	assert_eq(
		LoadingRules.stage_label_for_path("res://game/assets/eras/ww1/pocket/pocket.meta.json"),
		"Preparing terrain, models and animation assets"
	)
	assert_eq(LoadingRules.stage_label_for_path("res://game/other.tres"), "Preparing deployment resources")
	assert_true(LoadingRules.failure_message("").contains("failed"))
	assert_true(LoadingRules.failure_message("disk error").contains("disk error"))
	assert_true(LoadingRules.timeout_message().contains("timed out"))
	assert_true(LoadingRules.ready_status().contains("ready"))


func test_planned_resources_cover_mission_shaders_characters_audio_and_content() -> void:
	var contract := ContractData.new("ww1_over_the_top", "ww1", false, "ww1_over_the_top", "british_commonwealth")
	GameState.active_contract = contract
	var paths := LoadingScreen.planned_resource_paths(contract)
	assert_greater_equal(paths.size(), 10)
	assert_has(paths, LoadingRules.mission_scene_for(contract))
	assert_has(paths, LoadingRules.runtime_scene_for(contract))
	for shader_path in LoadingRules.category_paths_for_contract(contract, "shaders"):
		assert_has(paths, shader_path)
		assert_true(ResourceLoader.exists(shader_path), "shader resource should exist: %s" % shader_path)
	for audio_path in LoadingRules.category_paths_for_contract(contract, "audio"):
		assert_has(paths, audio_path)
		assert_true(FileAccess.file_exists(audio_path), "audio file should exist: %s" % audio_path)
	var has_character := false
	var has_ww1_character := false
	for path in paths:
		assert_true(FileAccess.file_exists(str(path)), "planned loading path should exist: %s" % path)
		if str(path).contains("/characters/"):
			has_character = true
			if str(path).ends_with(".glb"):
				assert_true(FileAccess.file_exists(str(path)), "character GLB should exist: %s" % path)
			if str(path).contains("/ww1/characters/"):
				has_ww1_character = true
	assert_true(has_character, "loading plan should include era character assets")
	assert_true(has_ww1_character, "loading plan should include committed WW1 British/German soldier assets")
	for required_path in [
		"res://game/assets/eras/ww1/characters/british/british_rifleman_lod0.glb",
		"res://game/assets/eras/ww1/characters/british/british_rifleman_lod1.glb",
		"res://game/assets/eras/ww1/characters/german/german_rifleman_lod0.glb",
		"res://game/assets/eras/ww1/characters/german/german_rifleman_lod1.glb",
		"res://game/assets/eras/ww1/animations/ww1_animation_library.res",
		"res://game/assets/eras/ww1/pocket/pocket.meta.json",
		"res://game/assets/eras/ww1/terrain/manifest.json",
		"res://game/assets/eras/ww1/audio/ww1_audio_manifest.json",
		"res://game/assets/eras/ww1/weapons/smle_no1_mk3/smle_no1_mk3_lod0.glb",
	]:
		assert_has(paths, required_path)
	var content_paths := LoadingRules.category_paths_for_contract(contract, "content")
	assert_true(content_paths.has("res://game/data/eras/ww1/sector_ancre_juniper.json"))
	assert_true(content_paths.has("res://game/data/eras/ww1/roles_ww1.json"))
	assert_true(content_paths.has("res://game/data/era_profiles.json"))
	for content_path in content_paths:
		assert_true(FileAccess.file_exists(content_path), "content file should exist: %s" % content_path)
	var plan := LoadingRules.loading_plan_for_contract(contract)
	assert_true(bool(plan.get("ok", false)))
	assert_eq(str(plan.get("title", "")), "Somme Deployment")
	assert_eq(str(plan.get("handoff_scene", "")), "res://game/src/ui/mission_flow.tscn")
	assert_eq(str(plan.get("runtime_scene", "")), "res://game/src/ui/trench_mission.tscn")
	assert_eq(LoadingRules.mission_scene_for(contract), "res://game/src/ui/mission_flow.tscn")
	assert_eq(LoadingRules.runtime_scene_for(contract), "res://game/src/ui/trench_mission.tscn")
	assert_eq(
		LoadingRules.mission_scene_for(contract, {}, true),
		"res://game/src/ui/mission.tscn",
		"multiplayer routing uses the data-defined co-op runtime until WW1 co-op replication lands"
	)


func test_loading_screen_headless_fast_path_progress_and_handoff() -> void:
	GameState.active_contract = ContractData.new(
		"ww1_over_the_top", "ww1", false, "ww1_over_the_top", "german_empire"
	)
	var screen: Control = (load("res://game/src/ui/loading.tscn") as PackedScene).instantiate() as Control
	screen.call("_ready")
	assert_true(screen.call("is_complete"))
	assert_false(screen.call("has_failed"))
	assert_eq(int(screen.call("get_progress_percent")), 100)
	var progress := screen.find_child("LoadingProgressBar", true, false) as ProgressBar
	assert_is_not_null(progress)
	assert_eq(progress.value, 100.0)
	assert_true((screen.find_child("LoadingStatusLabel", true, false) as Label).text.contains("ready"))
	assert_eq((screen.find_child("LoadingPercentLabel", true, false) as Label).text, "100%")
	var failure := screen.find_child("LoadingFailurePanel", true, false) as Control
	assert_false(failure.visible)
	var mission_label := screen.find_child("LoadingMissionLabel", true, false) as Label
	assert_true(mission_label.text.contains("Over the Top"))
	var meta_label := screen.find_child("LoadingMetaLabel", true, false) as Label
	assert_true(meta_label.text.contains("Ancre"))
	assert_true(meta_label.text.contains("GERMAN"))
	var contract_chip := screen.find_child("LoadingContractChip", true, false) as PanelContainer
	assert_true(_chip_text(contract_chip).contains("WW1_OVER_THE_TOP"))
	assert_eq(contract_chip.get_meta("chip_color"), ContractRules.side_color_for("german_empire"))
	assert_is_null(screen.find_child("LoadingTipLabel", true, false), "loading screen should stay concise")
	assert_eq(str(screen.get_meta("last_scene_target", "")), LoadingRules.mission_scene_for(GameState.active_contract))
	assert_eq(
		int((screen.get("_requested_paths") as Array).size()), 0, "headless fast path must not start threaded waits"
	)
	screen.free()


func test_loading_screen_failure_state_retry_and_return_to_command() -> void:
	GameState.active_contract = ContractData.new(
		"ww1_stand_to", "ww1", true, "ww1_stand_to", "british_commonwealth"
	)
	var screen: Control = (load("res://game/src/ui/loading.tscn") as PackedScene).instantiate() as Control
	screen.set("handoff_enabled", false)
	screen.call("_build_ui")
	screen.call("_show_failure", "disk read error")
	assert_true(screen.call("has_failed"))
	assert_false(screen.call("is_complete"))
	var failure := screen.find_child("LoadingFailurePanel", true, false) as Control
	assert_true(failure.visible)
	var failure_label := screen.find_child("LoadingFailureLabel", true, false) as Label
	assert_true(failure_label.text.contains("disk read error"))
	var retry := screen.find_child("LoadingRetryButton", true, false) as Button
	var back := screen.find_child("LoadingReturnButton", true, false) as Button
	assert_is_not_null(retry)
	assert_is_not_null(back)
	assert_false(retry.disabled)
	assert_false(back.disabled)
	screen.call("_show_failure", LoadingRules.timeout_message())
	assert_true((screen.find_child("LoadingFailureLabel", true, false) as Label).text.contains("timed out"))
	back.pressed.emit()
	assert_eq(str(screen.get_meta("last_scene_target", "")), LoadingRules.COMMAND_SCENE)
	screen.remove_meta("last_scene_target")
	screen.call("_restart_loading")
	assert_false(screen.call("has_failed"))
	assert_true(screen.call("is_complete"), "headless retry should complete immediately")
	assert_eq(int(screen.call("get_progress_percent")), 100)
	assert_false(failure.visible)
	assert_false(screen.has_meta("last_scene_target"), "handoff disabled should not change scene")
	screen.free()

	var timeout_screen: Control = (load("res://game/src/ui/loading.tscn") as PackedScene).instantiate() as Control
	timeout_screen.set("handoff_enabled", false)
	timeout_screen.call("_build_ui")
	timeout_screen.set("_elapsed", LoadingRules.TIMEOUT_SECONDS + 0.5)
	timeout_screen.call("_process", 0.1)
	assert_true(timeout_screen.call("has_failed"), "elapsed loading time beyond timeout should fail cleanly")
	assert_true((timeout_screen.find_child("LoadingFailureLabel", true, false) as Label).text.contains("timed out"))
	assert_true((timeout_screen.find_child("LoadingFailurePanel", true, false) as Control).visible)
	timeout_screen.free()


func test_lobby_and_multiplayer_tab_route_started_session_through_loading() -> void:
	var service = load("res://game/src/app/save_service.gd").new(
		"user://test_loading_save.json", "user://test_loading_journal.json"
	)
	GameState.save_service = service
	GameState.profile = service.default_profile()
	GameState.roster.clear()
	var merc := MercenaryData.new("merc-0000000000001337")
	merc.name = "Test Mercenary"
	merc.nickname = "Tester"
	merc.origin = MercenaryData.Origin.new("ww1", "scottish_highlander", "Scottish Highlander", "Highland infantryman")
	merc.look = MercenaryData.Look.new("fair", "seasoned", "lean", "clean")
	merc.recruit_tier = "volunteer"
	merc.traits = ["steady_nerves", "keen_eye"]
	merc.kit = MercenaryData.KitRecipe.new("signaller", "issue", [], 0)
	GameState.roster.append(merc)
	GameState.selected_merc_uuid = merc.uuid
	GameState.active_contract = ContractData.new(
		"ww1_over_the_top", "ww1", false, "ww1_over_the_top", "british_commonwealth"
	)
	GameState.mission_started = false
	GameState.objectives.clear()

	var lobby: Control = (load("res://game/src/ui/lobby.tscn") as PackedScene).instantiate() as Control
	lobby.call("_ready")
	lobby.call("_on_mission_started", "ww1_over_the_top")
	assert_true(GameState.mission_started, "lobby start should mark mission started")
	assert_eq(str(lobby.get_meta("last_scene_target", "")), "res://game/src/ui/loading.tscn")
	lobby.free()

	GameState.active_contract = ContractData.new(
		"ww1_over_the_top", "ww1", false, "ww1_over_the_top", "british_commonwealth"
	)
	GameState.mission_started = false
	GameState.objectives.clear()
	var shell: Control = (load("res://game/src/ui/hub.tscn") as PackedScene).instantiate() as Control
	shell.call("_ready")
	shell.call("_switch_tab", "lan", false)
	var panel: LobbyPanel = shell.get("_lobby_panel") as LobbyPanel
	assert_is_not_null(panel)
	assert_is_not_null(shell.find_child("HostButton", true, false))
	assert_is_not_null(shell.find_child("StartButton", true, false))
	assert_is_not_null(shell.find_child("LobbyIdleHero", true, false))
	panel.call("_on_mission_started", "ww1_over_the_top")
	assert_true(GameState.mission_started)
	assert_eq(str(shell.get_meta("last_scene_target", "")), "res://game/src/ui/loading.tscn")
	shell.free()
	for path in [
		"user://test_loading_save.json",
		"user://test_loading_journal.json",
		"user://test_loading_save.json.tmp",
		"user://test_loading_journal.json.tmp"
	]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
