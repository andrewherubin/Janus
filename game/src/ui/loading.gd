class_name LoadingScreen
extends Control

## Deployment loading transition shown after the Armory lock-in or LAN lobby
## start. Loads mission resources asynchronously with a real progress bar and
## status, keeps a minimum display time to avoid a flash, and hands off to the
## mission scene once ready. Headless/test runs finish immediately and
## deterministically without waiting on threaded resources.

const POLL_INTERVAL := 0.05

var target_scene: String = ""
var handoff_enabled: bool = true
var last_handoff_scene: String = ""

var _content: ContentService = ContentService.new()
var _elapsed: float = 0.0
var _poll_accum: float = 0.0
var _min_display: float = LoadingRules.MIN_DISPLAY_SECONDS
var _timeout: float = LoadingRules.TIMEOUT_SECONDS
var _requested_paths: Array[String] = []
var _requested_progress: Dictionary = {}
var _content_units: int = 0
var _skipped_units: int = 0
var _total_units: int = 0
var _last_percent: int = -1
var _last_stage: String = ""
var _resources_ready: bool = false
var _failed: bool = false
var _complete: bool = false
var _handoff_pending: bool = false
var _status_text: String = "Preparing deployment..."

var _progress_bar: ProgressBar = null
var _percent_label: Label = null
var _status_label: Label = null
var _mission_label: Label = null
var _meta_label: Label = null
var _contract_chip: PanelContainer = null
var _kicker_label: Label = null
var _emblem: CommandEmblem = null
var _loading_panel: PanelContainer = null
var _failure_panel: PanelContainer = null
var _failure_label: Label = null
var _return_btn: Button = null
var _retry_btn: Button = null


func _ready() -> void:
	_build_ui()
	_begin_loading()


static func planned_resource_paths(
	contract: ContractData = null, mission_def: Dictionary = {}, multiplayer_active: bool = false
) -> Array[String]:
	var active := contract if contract != null else GameState.active_contract
	return LoadingRules.resource_plan_for_contract(active, mission_def, multiplayer_active)


func _active_mission_def() -> Dictionary:
	var contract := GameState.active_contract
	if contract == null:
		return {}
	return _content.get_mission_for_contract(
		str(contract.mission_id), str(contract.id), str(contract.era), str(contract.player_side)
	)


func _session_multiplayer_active() -> bool:
	var loop := Engine.get_main_loop()
	var tree := loop as SceneTree
	if tree == null or tree.root == null:
		return false
	var net := tree.root.get_node_or_null("SessionNet")
	if net == null:
		return false
	var players_v: Variant = net.get("players")
	if typeof(players_v) == TYPE_DICTIONARY:
		return (players_v as Dictionary).size() > 1
	return false


func _resolve_target_scene() -> String:
	if target_scene != "":
		return target_scene
	return LoadingRules.mission_scene_for(
		GameState.active_contract, _active_mission_def(), _session_multiplayer_active()
	)


func _planned_paths() -> Array[String]:
	return LoadingRules.resource_plan_for_contract(
		GameState.active_contract, _active_mission_def(), _session_multiplayer_active()
	)


func _content_paths() -> Array[String]:
	return LoadingRules.category_paths_for_contract(GameState.active_contract, "content")


func is_complete() -> bool:
	return _complete


func has_failed() -> bool:
	return _failed


func get_status_text() -> String:
	return _status_text


func get_progress_percent() -> int:
	return _last_percent


func _build_ui() -> void:
	UITheme.apply_theme(self)
	UITheme.add_backdrop(self)
	var margin := UITheme.add_screen_margin(self)

	var root := VBoxContainer.new()
	root.name = "LoadingRoot"
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override("separation", 8)
	margin.add_child(root)

	var top_row := HBoxContainer.new()
	top_row.name = "LoadingTopRow"
	top_row.add_theme_constant_override("separation", 8)
	root.add_child(top_row)
	var top_logo_frame := PanelContainer.new()
	top_logo_frame.custom_minimum_size = Vector2(30.0, 30.0)
	top_logo_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_logo_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var top_logo_style := UITheme.panel_box(Color(0.070, 0.085, 0.072, 0.96), UITheme.COLOR_BORDER, 1, 5, 2)
	top_logo_frame.add_theme_stylebox_override("panel", top_logo_style)
	top_row.add_child(top_logo_frame)
	var logo_tex := load("res://game/assets/logo.svg")
	if logo_tex is Texture2D:
		var top_logo := TextureRect.new()
		top_logo.texture = logo_tex as Texture2D
		top_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		top_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		top_logo.custom_minimum_size = Vector2(24.0, 24.0)
		top_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_logo_frame.add_child(top_logo)
	else:
		top_logo_frame.add_child(UITheme.make_emblem(24.0, UITheme.COLOR_GOLD, 0.9))
	_kicker_label = UITheme.make_label("JANUS COMPANY // DEPLOYMENT", UITheme.FONT_MICRO, UITheme.COLOR_BRASS_PALE, false)
	_kicker_label.name = "LoadingKicker"
	_kicker_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_kicker_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_row.add_child(_kicker_label)
	_contract_chip = UITheme.make_chip("NO CONTRACT", UITheme.COLOR_MUTED)
	_contract_chip.name = "LoadingContractChip"
	_contract_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_row.add_child(_contract_chip)

	var center := CenterContainer.new()
	center.name = "LoadingCenter"
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(center)

	var stack := VBoxContainer.new()
	stack.name = "LoadingStack"
	stack.custom_minimum_size = Vector2(620.0, 0.0)
	stack.add_theme_constant_override("separation", 7)
	center.add_child(stack)
	_emblem = UITheme.make_emblem(88.0, UITheme.COLOR_BRASS_PALE, 0.88)
	_emblem.name = "LoadingEmblem"
	_emblem.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	stack.add_child(_emblem)
	var kicker := UITheme.make_label("DEPLOYING", UITheme.FONT_MICRO, UITheme.COLOR_BRASS_PALE, false)
	kicker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(kicker)
	_mission_label = UITheme.make_label("Deployment", 28, UITheme.COLOR_GOLD, true)
	_mission_label.name = "LoadingMissionLabel"
	_mission_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(_mission_label)
	_meta_label = UITheme.make_label("", UITheme.FONT_SMALL, UITheme.COLOR_MUTED, true)
	_meta_label.name = "LoadingMetaLabel"
	_meta_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(_meta_label)

	_loading_panel = UITheme.make_panel("inset", 12)
	_loading_panel.name = "LoadingPanel"
	stack.add_child(_loading_panel)
	var progress_col := VBoxContainer.new()
	progress_col.add_theme_constant_override("separation", 6)
	_loading_panel.add_child(progress_col)
	var status_row := HBoxContainer.new()
	status_row.add_theme_constant_override("separation", 8)
	progress_col.add_child(status_row)
	_status_label = UITheme.make_label("Preparing deployment...", UITheme.FONT_SMALL, UITheme.COLOR_TEXT, true)
	_status_label.name = "LoadingStatusLabel"
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_row.add_child(_status_label)
	_percent_label = UITheme.make_label("0%", UITheme.FONT_SMALL, UITheme.COLOR_GOLD, false)
	_percent_label.name = "LoadingPercentLabel"
	_percent_label.custom_minimum_size = Vector2(44.0, 0.0)
	_percent_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	status_row.add_child(_percent_label)
	_progress_bar = UITheme.make_progress_bar(0.0, 100.0, UITheme.COLOR_GOLD, 14.0)
	_progress_bar.name = "LoadingProgressBar"
	_progress_bar.show_percentage = false
	progress_col.add_child(_progress_bar)

	_failure_panel = UITheme.make_panel("rail", 10)
	_failure_panel.name = "LoadingFailurePanel"
	_failure_panel.visible = false
	stack.add_child(_failure_panel)
	var failure_col := VBoxContainer.new()
	failure_col.add_theme_constant_override("separation", 7)
	_failure_panel.add_child(failure_col)
	_failure_label = UITheme.make_label("", UITheme.FONT_SMALL, UITheme.COLOR_DANGER, true)
	_failure_label.name = "LoadingFailureLabel"
	failure_col.add_child(_failure_label)
	var failure_actions := HBoxContainer.new()
	failure_actions.name = "LoadingFailureActions"
	failure_actions.add_theme_constant_override("separation", 7)
	failure_col.add_child(failure_actions)
	_retry_btn = UITheme.make_button("RETRY", "secondary", Vector2(0.0, 36.0))
	_retry_btn.name = "LoadingRetryButton"
	_retry_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_retry_btn.tooltip_text = "Retry loading"
	_retry_btn.pressed.connect(_restart_loading)
	failure_actions.add_child(_retry_btn)
	_return_btn = UITheme.make_button("RETURN TO COMMAND", "primary", Vector2(0.0, 36.0))
	_return_btn.name = "LoadingReturnButton"
	_return_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_return_btn.tooltip_text = "Return to command post"
	_return_btn.pressed.connect(_on_return_to_command)
	failure_actions.add_child(_return_btn)

	var footer := HBoxContainer.new()
	footer.name = "LoadingFooterGlyphs"
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	footer.add_theme_constant_override("separation", 12)
	root.add_child(footer)
	var shield_glyph := UITheme.make_glyph("shield", 15.0, UITheme.COLOR_DIM, 0.75)
	shield_glyph.tooltip_text = "Local save"
	footer.add_child(shield_glyph)
	var skull_glyph := UITheme.make_glyph("skull", 15.0, UITheme.COLOR_DIM, 0.75)
	skull_glyph.tooltip_text = "Permadeath"
	footer.add_child(skull_glyph)

	UITheme.play_entrance(root, 0.0, 0.15)
	_sync_mission_text()


func _sync_mission_text() -> void:
	if _mission_label == null:
		return
	var contract := GameState.active_contract
	var era := EraProfile.default_era_id()
	if contract != null and str(contract.era).strip_edges() != "":
		era = str(contract.era).strip_edges()
	var accent := EraProfile.theme_color(era, "accent", UITheme.COLOR_GOLD)
	if _kicker_label != null:
		_kicker_label.text = "JANUS COMPANY // %s" % EraProfile.copy(era, "loading_kicker", "DEPLOYING")
	_mission_label.add_theme_color_override("font_color", accent)
	if contract == null:
		_mission_label.text = EraProfile.copy(era, "loading_fallback_title", "Deployment")
		if _meta_label != null:
			_meta_label.text = ""
		if _contract_chip != null:
			UITheme.set_chip_text(_contract_chip, "NO CONTRACT")
			UITheme.restyle_chip(_contract_chip, UITheme.COLOR_MUTED)
		if _emblem != null:
			_emblem.set_emblem_color(EraProfile.theme_color(era, "accent_bright", UITheme.COLOR_BRASS_PALE), 0.88)
		return
	var mission := _content.get_mission_for_contract(
		contract.mission_id, contract.id, contract.era, contract.player_side
	)
	var fallback_title := EraProfile.copy(
		era, "loading_fallback_title", str(EraProfile.profile(era).get("name", "Deployment"))
	)
	var mission_name := str(mission.get("name", fallback_title))
	_mission_label.text = mission_name
	if _meta_label != null:
		var setting := str(mission.get("setting", ""))
		if setting == "":
			setting = str(EraProfile.profile(era).get("setting", ""))
		_meta_label.text = "%s · %s" % [setting, ContractRules.side_short_label(contract)]
	if _contract_chip != null:
		UITheme.set_chip_text(_contract_chip, "%s · %s" % [str(contract.id).to_upper(), str(contract.era).to_upper()])
		UITheme.restyle_chip(_contract_chip, ContractRules.side_color_for_contract(contract))
	if _emblem != null:
		_emblem.set_emblem_color(ContractRules.side_color_for_contract(contract), 0.92)


func _begin_loading() -> void:
	_failed = false
	_complete = false
	_handoff_pending = false
	_resources_ready = false
	_elapsed = 0.0
	_poll_accum = 0.0
	_last_percent = -1
	_last_stage = ""
	_requested_progress.clear()
	_requested_paths.clear()
	if _loading_panel != null:
		_loading_panel.visible = true
	if _failure_panel != null:
		_failure_panel.visible = false
	target_scene = _resolve_target_scene()
	if target_scene == "":
		_sync_mission_text()
		_show_failure("Mission runtime scene is unavailable.")
		return
	_sync_mission_text()
	if DisplayServer.get_name() == "headless":
		_begin_headless_fast_path()
		return
	set_process(true)
	_start_content_and_requests()


func _begin_headless_fast_path() -> void:
	var content_ok := _verify_content_files()
	if not content_ok:
		_show_failure("Required local content files are missing.")
		return
	_content_units = _content_paths().size()
	_total_units = _content_units
	_set_progress(1.0, "Prepared (headless fast path)")
	_min_display = 0.0
	_resources_ready = true
	_complete = true
	set_process(false)
	_finish_ready()


func _verify_content_files() -> bool:
	var content_paths := _content_paths()
	if content_paths.is_empty():
		return false
	for path in content_paths:
		if not FileAccess.file_exists(path):
			return false
	_content.load_weapons()
	_content.load_enemies()
	_content.load_missions()
	_content.load_maps()
	return true


func _start_content_and_requests() -> void:
	_content_units = 0
	_skipped_units = 0
	_total_units = 0
	if not _verify_content_files():
		_show_failure("Required local content files are missing.")
		return
	var content_units := _content_paths().size()
	var planned := _planned_paths()
	_content_units = content_units
	_set_progress(clampf(float(_content_units) / float(_content_units + planned.size()), 0.0, 1.0), "Reading local content tables")
	for path in planned:
		_request_resource(path)
		if _failed:
			return
	_total_units = _content_units + _requested_paths.size() + _skipped_units
	if _total_units <= 0:
		_total_units = 1
	_poll_accum = 0.0


func _request_resource(path: String) -> void:
	if path.ends_with(".glb") or path.ends_with(".bin") or path.ends_with(".json") or path.ends_with(".png"):
		# Runtime-loaded model/raw-data manifests load on demand (e.g. through
		# GLTFDocument/binary readers), so the loading transition must not
		# depend on gitignored .import state.
		_skipped_units += 1
		return
	if not ResourceLoader.exists(path):
		if path == target_scene:
			_show_failure("Mission runtime scene is unavailable: %s" % path)
			return
		_skipped_units += 1
		return
	var status := ResourceLoader.load_threaded_get_status(path)
	if status == ResourceLoader.THREAD_LOAD_LOADED:
		_skipped_units += 1
		return
	if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		_requested_paths.append(path)
		_requested_progress[path] = 0.0
		return
	var err := ResourceLoader.load_threaded_request(path)
	if err != OK:
		_show_failure("Could not start loading %s" % path.get_file())
		return
	_requested_paths.append(path)
	_requested_progress[path] = 0.0


func _process(delta: float) -> void:
	if _failed or _complete:
		return
	_elapsed += delta
	if _elapsed > _timeout:
		_show_failure(LoadingRules.timeout_message())
		return
	_poll_accum += delta
	if _poll_accum < POLL_INTERVAL:
		return
	_poll_accum = 0.0
	_poll_resources()


func _poll_resources() -> void:
	if _failed:
		return
	var loaded_units := float(_content_units + _skipped_units)
	var done_requests := 0
	var active_stage := ""
	for path in _requested_paths:
		var progress_array: Array = []
		var status := ResourceLoader.load_threaded_get_status(path, progress_array)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			var frac := 0.0
			if not progress_array.is_empty():
				frac = clampf(float(progress_array[0]), 0.0, 1.0)
			_requested_progress[path] = frac
			loaded_units += frac
			if active_stage == "":
				active_stage = LoadingRules.stage_label_for_path(path)
		elif status == ResourceLoader.THREAD_LOAD_LOADED:
			_requested_progress[path] = 1.0
			loaded_units += 1.0
			done_requests += 1
		elif status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_show_failure("Failed to load %s" % path.get_file())
			return
		else:
			_active_fail_if_invalid(path, status)
			if _failed:
				return
	var progress01 := LoadingRules.overall_progress(loaded_units, float(maxi(1, _total_units)))
	var stage := active_stage if active_stage != "" else "Finalizing deployment resources"
	if done_requests >= _requested_paths.size() and not _requested_paths.is_empty():
		_consume_loaded_resources()
		_resources_ready = true
		progress01 = 1.0
		stage = "Mission resources compiled"
	_set_progress(progress01, stage)
	if _resources_ready and _elapsed >= _min_display:
		_complete = true
		set_process(false)
		_finish_ready()


func _active_fail_if_invalid(path: String, status: int) -> void:
	if status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		_show_failure("Failed to load %s" % path.get_file())


func _consume_loaded_resources() -> void:
	for path in _requested_paths:
		if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_LOADED:
			var res: Resource = ResourceLoader.load_threaded_get(path)
			if res == null:
				_show_failure("Failed to finalize %s" % path.get_file())
				return


func _set_progress(progress01: float, stage_text: String) -> void:
	_last_percent = LoadingRules.percent(progress01)
	if _progress_bar != null:
		_progress_bar.max_value = 100.0
		_progress_bar.value = float(_last_percent)
	if _percent_label != null:
		_percent_label.text = "%d%%" % _last_percent
	if stage_text != "" and stage_text != _last_stage:
		_last_stage = stage_text
		_status_text = stage_text
		if _status_label != null:
			_status_label.text = stage_text


func _show_failure(message: String) -> void:
	if _complete:
		return
	_failed = true
	_resources_ready = false
	_complete = false
	set_process(false)
	var text_value := message.strip_edges()
	if text_value == "":
		text_value = LoadingRules.failure_message("")
	_status_text = text_value
	if _status_label != null:
		_status_label.text = "Deployment preparation failed."
	if _failure_label != null:
		_failure_label.text = text_value
	if _failure_panel != null:
		_failure_panel.visible = true
	if _retry_btn != null:
		_retry_btn.disabled = false
	if _return_btn != null:
		_return_btn.disabled = false


func _restart_loading() -> void:
	if _failure_panel != null:
		_failure_panel.visible = false
	_begin_loading()


func _finish_ready() -> void:
	_set_progress(1.0, LoadingRules.ready_status())
	_status_text = LoadingRules.ready_status()
	if _status_label != null:
		_status_label.text = _status_text
	if handoff_enabled:
		if is_inside_tree():
			call_deferred("_perform_handoff")
		else:
			_perform_handoff()


func _perform_handoff() -> void:
	if _handoff_pending:
		return
	_handoff_pending = true
	last_handoff_scene = target_scene
	UITheme.change_scene(self, target_scene)


func _on_return_to_command() -> void:
	_failed = false
	_complete = false
	set_process(false)
	UITheme.change_scene(self, LoadingRules.COMMAND_SCENE)
