extends SceneTree

## Phase 2/3 UI evidence probe for the simplified visual-first company shell:
## Boot / Deploy / Mercenaries Roster / Hiring (free + notice modes) / Hall
## (Hall of Fame, Roll, Veterans, Legacy) / Retirement modal / Results / LAN /
## Loading / synthetic-era panel. It also runs a real ready()-timing backdrop
## regression (add_backdrop during child setup), asserts the high-resolution 3D
## showroom contract and old flat card absence, and captures Forward+ screenshots
## + contact sheets + a JSON report at the requested window size.
## Usage:
##   godot --path . --script res://lookdev/ui_probe/company_ui_probe.gd -- --out=<dir> --width=1920 --height=1080

const SaveServiceScript = preload("res://game/src/app/save_service.gd")
const BOOT_SCENE := "res://game/src/ui/boot.tscn"
const HUB_SCENE := "res://game/src/ui/hub.tscn"
const RESULTS_SCENE := "res://game/src/ui/results.tscn"
const SYNTH_FIXTURE := "res://game/tests/fixtures/multi_era/synthetic_era_profiles.json"
const SAVE_PATH := "user://p2_ui_probe_save.json"
const JOURNAL_PATH := "user://p2_ui_probe_journal.json"

var _args: Dictionary = {}
var _width: int = 1920
var _height: int = 1080
var _out_dir: String = ""
var _sheets_dir: String = ""
var _headless: bool = false
var _report: Dictionary = {"schema": "janus-p2-ui-probe-v4", "ok": true, "errors": [], "shots": [], "sheets": [], "checks": {}}
var _sheet_shots: Array = []
var _gs: Node = null
var _audio: Node = null
var _net: Node = null


class ReadyBackdropHost extends Control:
	func _ready() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		UITheme.add_backdrop(self, "boot")


func _initialize() -> void:
	_args = _parse_args()
	_width = int(str(_args.get("width", "1920")))
	_height = int(str(_args.get("height", "1080")))
	_out_dir = str(_args.get("out", "C:/Users/Andrew/AppData/Local/Temp/opencode/lookdev-shots/p2_ui/v4/forwardplus/%dx%d" % [_width, _height]))
	_sheets_dir = _out_dir.path_join("..").path_join("sheets_%dx%d" % [_width, _height]).simplify_path()
	_run.call_deferred()


func _parse_args() -> Dictionary:
	var out: Dictionary = {}
	for raw in OS.get_cmdline_user_args():
		var s: String = String(raw)
		if not s.begins_with("--"):
			continue
		var t: String = s.substr(2)
		var idx: int = t.find("=")
		if idx >= 0:
			out[t.substr(0, idx)] = t.substr(idx + 1)
		else:
			out[t] = "1"
	return out


func _err(msg: String) -> void:
	_report["ok"] = false
	(_report["errors"] as Array).append(msg)
	print("P2_UI_PROBE_ERROR %s" % msg)


func _check(key: String, ok: bool, detail: String = "") -> void:
	(_report["checks"] as Dictionary)[key] = ok
	if not ok:
		_err("%s failed %s" % [key, detail])


func _configure_window() -> void:
	_headless = DisplayServer.get_name() == "headless"
	if _headless:
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	var window: Window = get_root()
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	window.content_scale_factor = 1.0
	window.size = Vector2i(_width, _height)
	DisplayServer.window_set_size(Vector2i(_width, _height))
	var screen: Vector2i = DisplayServer.screen_get_size()
	if screen.x > _width + 60 and screen.y > _height + 80:
		DisplayServer.window_set_position(Vector2i(20, 40))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0


func _cleanup_files() -> void:
	for path in [SAVE_PATH, JOURNAL_PATH, SAVE_PATH + ".tmp", JOURNAL_PATH + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var dir := DirAccess.open("user://")
	if dir == null:
		return
	var names: Array[String] = []
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if not dir.current_is_dir() and entry.begins_with("p2_ui_probe_save.json.bak."):
			names.append("user://" + entry)
		entry = dir.get_next()
	dir.list_dir_end()
	for backup in names:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(backup))


func _fresh_company() -> void:
	_cleanup_files()
	_gs.set("save_service", SaveServiceScript.new(SAVE_PATH, JOURNAL_PATH))
	_gs.call("new_profile", false)
	_gs.call("ensure_starter_roster")
	_gs.set("selected_merc_uuid", "")
	_audio.call("apply_settings", AudioRules.default_settings())
	_audio.call("set_music_state", "silent", true)
	_audio.call("update_ambient", {}, true)
	EraContext.clear_registry_override_for_tests()


func _wait_frames(count: int = 3) -> void:
	for _i in range(count):
		await process_frame


func _backdrops() -> Array:
	var out: Array = []
	for node in get_root().find_children("*", "CommandBackdrop", true, false):
		out.append(node)
	return out


func _wait_for_backdrops() -> void:
	var deadline := Time.get_ticks_msec() + 70000
	while true:
		var pending := false
		for b in _backdrops():
			if not bool(b.call("is_world_ready")):
				pending = true
				break
		if not pending:
			break
		if Time.get_ticks_msec() > deadline:
			_err("backdrop plate timeout")
			break
		await process_frame
	await _wait_frames(2)


func _capture(name: String, detail: Dictionary = {}) -> void:
	await _wait_frames(3)
	await _wait_for_backdrops()
	if not _headless:
		for b in _backdrops():
			if str(b.call("get_backdrop_source")) != "world_plate":
				_err("%s backdrop not using world plate (%s)" % [name, str(b.call("get_backdrop_source"))])
		await RenderingServer.frame_post_draw
		var img: Image = get_root().get_texture().get_image()
		if img == null or img.is_empty():
			_err("%s empty viewport image" % name)
			return
		img.convert(Image.FORMAT_RGBA8)
		var out_path: String = _out_dir.path_join("%s_%dx%d.png" % [name, _width, _height])
		var err: int = img.save_png(out_path)
		if err != OK:
			_err("%s save error %d" % [name, err])
			return
		var rec: Dictionary = {"name": name, "path": out_path, "w": img.get_width(), "h": img.get_height()}
		for key in detail.keys():
			rec[key] = detail[key]
		(_report["shots"] as Array).append(rec)
		_sheet_shots.append({"name": name, "path": out_path})
		print("P2_UI_SHOT %s %dx%d" % [name, img.get_width(), img.get_height()])
	else:
		var rec_h: Dictionary = {"name": name, "path": "headless", "w": _width, "h": _height}
		for key in detail.keys():
			rec_h[key] = detail[key]
		(_report["shots"] as Array).append(rec_h)
		print("P2_UI_SHOT_HEADLESS %s" % name)


func _visible_text(root: Node) -> String:
	var acc := {"text": ""}
	_collect_text(root, acc)
	return str(acc["text"])


func _collect_text(root: Node, acc: Dictionary) -> void:
	if root is CanvasItem and not (root as CanvasItem).visible:
		return
	if root is Label:
		acc["text"] = str(acc["text"]) + " " + (root as Label).text
	elif root is Button:
		acc["text"] = str(acc["text"]) + " " + (root as Button).text
	for child in root.get_children():
		_collect_text(child, acc)


func _old_model_widget_count(root: Node) -> int:
	return root.find_children("*", "MercenaryModelPreview", true, false).size() + root.find_children("*", "MercenaryPortrait", true, false).size()


func _showroom_contract(root: Node, node_name: String, key: String, expected_faction: String = "") -> void:
	var old_widgets := _old_model_widget_count(root)
	_check("%s_no_old_cards" % key, old_widgets == 0, "found %d old model-card/portrait nodes" % old_widgets)
	var show: Variant = root.find_child(node_name, true, false)
	var ok: bool = show != null and show.has_method("get_viewport_node")
	var detail := "missing showroom %s" % node_name
	if ok:
		var path := str(show.call("get_character_asset_path"))
		var vp: Variant = show.call("get_viewport_node")
		var cont: Variant = show.call("get_container")
		var vp_ok := vp is SubViewport and (vp as SubViewport).msaa_3d == Viewport.MSAA_4X and (vp as SubViewport).screen_space_aa == Viewport.SCREEN_SPACE_AA_FXAA and (vp as SubViewport).use_debanding and (vp as SubViewport).transparent_bg
		var target: Vector2i = show.call("get_render_target_size")
		var target_ok := target.y >= 900
		if not _headless and vp is SubViewport:
			target_ok = target_ok and (vp as SubViewport).size.y >= 900
		var cont_ok := cont is SubViewportContainer and (cont as SubViewportContainer).stretch and (cont as SubViewportContainer).texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		ok = bool(show.call("is_using_ww1_rig")) and int(show.call("get_character_lod")) == 0 \
			and path.begins_with("res://game/assets/eras/ww1/characters/") and path.ends_with("_lod0.glb") \
			and vp_ok and target_ok and cont_ok \
			and show.call("get_weapon_node") != null and ["smle_no1_mk3", "gewehr_98"].has(str(show.call("get_weapon_id"))) \
			and (show.call("get_light_nodes") as Array).size() >= 4 \
			and show.call("get_world_environment") != null
		if expected_faction != "":
			ok = ok and str(show.call("get_character_faction")) == expected_faction
		detail = "path=%s target=%s faction=%s" % [path, str(target), str(show.call("get_character_faction"))]
	_check(key, ok, detail)


func _run_backdrop_ready_timing() -> void:
	_fresh_company()
	var host := ReadyBackdropHost.new()
	host.name = "ReadyTimingHost"
	get_root().add_child(host)
	await _wait_frames(2)
	await _wait_for_backdrops()
	var art: Variant = host.find_child("BackdropArt", true, false)
	var source := str(art.call("get_backdrop_source")) if art != null else "missing"
	if _headless:
		_check("backdrop_ready_timing", art != null, source)
	else:
		_check("backdrop_ready_timing", art != null and source == "world_plate", "ready()-timing backdrop source=%s" % source)
	host.free()
	await _wait_frames(2)


func _run() -> void:
	_gs = get_root().get_node_or_null("GameState")
	_audio = get_root().get_node_or_null("AudioManager")
	_net = get_root().get_node_or_null("SessionNet")
	if _gs == null or _audio == null or _net == null:
		_err("required autoload missing")
		_finish()
		return
	_configure_window()
	_cleanup_files()
	DirAccess.make_dir_recursive_absolute(_out_dir)
	if not _headless:
		DirAccess.make_dir_recursive_absolute(_sheets_dir)

	# Regression: backdrop created during a screen's _ready() child-setup timing.
	await _run_backdrop_ready_timing()

	# Boot
	_fresh_company()
	var boot: Control = (load(BOOT_SCENE) as PackedScene).instantiate() as Control
	get_root().add_child(boot)
	await _wait_frames(3)
	var boot_text := _visible_text(boot)
	_check("boot_no_xp", not boot_text.to_upper().contains(" XP"), boot_text.left(220))
	_check("boot_identity", boot_text.contains("JANUS") and boot_text.contains("PLAY"), boot_text.left(160))
	_check("boot_tab_labels", not boot_text.contains("SECTION") and boot_text.contains("MERCENARIES"), boot_text.left(300))
	_showroom_contract(boot, "BootMercShowroom", "boot_showroom", "british")
	await _wait_for_backdrops()
	if not _headless:
		var boot_backdrop: Variant = boot.find_child("BackdropArt", true, false)
		_check("boot_world_plate", boot_backdrop != null and str(boot_backdrop.call("get_backdrop_source")) == "world_plate", "Boot backdrop should use captured mission world plate")
	var boot_overlay: Variant = boot.find_child("OnboardingOverlay", true, false)
	if boot_overlay != null and bool(boot_overlay.get("visible")):
		await _capture("boot_onboarding")
		boot_overlay.call("skip")
		await _wait_frames(2)
	await _capture("boot")
	boot.free()

	# Deploy (default) + kit drawer expanded
	_fresh_company()
	var hub: Control = (load(HUB_SCENE) as PackedScene).instantiate() as Control
	get_root().add_child(hub)
	await _wait_frames(3)
	var deploy_text := _visible_text(hub)
	_check("deploy_three_tabs", hub.find_child("Tab_deploy", true, false) != null and hub.find_child("Tab_section", true, false) != null and hub.find_child("Tab_lan", true, false) != null)
	_check("deploy_tab_mercenaries", (hub.find_child("Tab_section", true, false) as Button).text == "MERCENARIES")
	_check("deploy_ledger_copy", deploy_text.contains("MERCENARIES 1/3"), deploy_text.left(220))
	_check("deploy_no_section_copy", not deploy_text.contains("SECTION"), deploy_text.left(260))
	_check("deploy_no_legacy_words", not deploy_text.to_lower().contains("armory") and not deploy_text.to_lower().contains("refresh") and not deploy_text.to_upper().contains(" XP"), deploy_text.left(300))
	_check("deploy_orders_kit", hub.find_child("OrdersCards", true, false) != null and hub.find_child("KitPreviewPanel", true, false) != null and hub.find_child("OperationsMap", true, false) != null)
	_check("deploy_kit_collapsed", hub.find_child("KitDrawerLayer", true, false) != null and not (hub.find_child("KitDrawerLayer", true, false) as Control).visible)
	_showroom_contract(hub, "DeployMercShowroom", "deploy_showroom")
	await _capture("deploy")
	if hub.find_child("KitDetailsToggle", true, false) != null:
		(hub.find_child("KitDetailsToggle", true, false) as Button).pressed.emit()
		await _wait_frames(2)
		_check("deploy_kit_expands", (hub.find_child("KitDrawerLayer", true, false) as Control).visible)
		await _capture("deploy_kit_expanded")
		if hub.find_child("CloseKitDrawer", true, false) != null:
			(hub.find_child("CloseKitDrawer", true, false) as Button).pressed.emit()
		await _wait_frames(2)

	# Mercenaries -> Hiring free mode (compact visual candidates + expanded showroom)
	hub.call("_switch_tab", "section", false)
	hub.call("_switch_section_pane", "hiring", true)
	await _wait_frames(3)
	var hiring_text := _visible_text(hub)
	_check("hiring_free_default", str(hub.get("_hiring_mode")) == "free" and (hub.find_child("HiringFreePanel", true, false) as Control).visible and not (hub.find_child("NoticeModePanel", true, false) as Control).visible)
	_check("hiring_cards", hub.find_child("IntakeCard_0", true, false) != null and hub.find_child("IntakeCard_1", true, false) != null)
	_check("hiring_no_refresh", not hiring_text.to_lower().contains("refresh"), hiring_text.left(260))
	var hire_card1: Variant = hub.find_child("IntakeCard_1", true, false)
	if hire_card1 != null:
		(hire_card1 as Button).focus_entered.emit()
		var quick: Variant = hub.find_child("HiringQuickInfo", true, false)
		_check("hiring_hover_summary", quick != null and str((quick as Label).text).strip_edges() != "", str((quick as Label).text) if quick != null else "")
	_showroom_contract(hub, "HiringCandidateShowroom", "hiring_showroom")
	await _capture("mercenaries_hiring")

	# Hiring notice mode (toggle swaps the board, no side-by-side competing panels)
	(hub.find_child("HiringModeNoticeButton", true, false) as Button).pressed.emit()
	await _wait_frames(2)
	var notice_text := _visible_text(hub)
	_check("hiring_notice_mode", str(hub.get("_hiring_mode")) == "notice" and (hub.find_child("NoticeModePanel", true, false) as Control).visible and not (hub.find_child("HiringFreePanel", true, false) as Control).visible)
	_check("hiring_tiers", hub.find_child("NoticeTier_renowned", true, false) != null and notice_text.contains("£40") and notice_text.contains("£80") and notice_text.contains("£140"))
	(hub.find_child("PostNoticeButton", true, false) as Button).pressed.emit()
	await _wait_frames(3)
	_check("hiring_notice_candidates", hub.find_child("NoticeCard_0", true, false) != null and hub.find_child("SignNoticeButton_0", true, false) != null)
	var notice_card0: Variant = hub.find_child("NoticeCard_0", true, false)
	if notice_card0 != null:
		(notice_card0 as Button).pressed.emit()
		await _wait_frames(2)
	await _capture("mercenaries_hiring_notice")

	# Hire two volunteers so the roster shows a compact multi-entry Muster Roll.
	_gs.call("hire_candidate", "intake", 0)
	_gs.call("hire_candidate", "intake", 0)
	hub.call("_switch_section_pane", "roster", true)
	await _wait_frames(3)
	var roster_text := _visible_text(hub)
	_check("roster_compact_entries", (hub.find_child("RosterBaysRow", true, false) as VBoxContainer).get_child_count() >= 3)
	_check("roster_dossier", hub.find_child("DossierName", true, false) != null and hub.find_child("DossierTraits", true, false) != null and hub.find_child("DossierLegend", true, false) != null)
	_check("roster_no_legacy", not roster_text.to_lower().contains("rarity") and not roster_text.to_lower().contains("class") and not roster_text.to_upper().contains(" XP"), roster_text.left(300))
	_check("roster_ledger_collapsed", hub.find_child("LedgerModal", true, false) != null and not (hub.find_child("LedgerModal", true, false) as Control).visible)
	_showroom_contract(hub, "DossierShowroom", "roster_showroom")
	var roster_bays: Variant = hub.find_child("RosterBaysRow", true, false)
	if roster_bays != null and (roster_bays as Control).get_child_count() >= 2:
		var second_entry: Variant = (roster_bays as Control).get_child(1)
		if second_entry is Button:
			(second_entry as Button).focus_entered.emit()
			var quick_r: Variant = hub.find_child("RosterQuickInfo", true, false)
			_check("roster_hover_summary", quick_r != null and str((quick_r as Label).text).strip_edges() != "", str((quick_r as Label).text) if quick_r != null else "")
			var before_name := (hub.find_child("DossierName", true, false) as Label).text
			(second_entry as Button).pressed.emit()
			await _wait_frames(2)
			var after_name := (hub.find_child("DossierName", true, false) as Label).text
			_check("roster_click_expands", after_name != before_name and after_name.length() > 2, "%s -> %s" % [before_name, after_name])
	await _capture("mercenaries_roster")

	# Retirement modal
	var retire_btn: Variant = hub.find_child("RetireButton", true, false)
	_check("retire_button", retire_btn != null and not (retire_btn as Button).disabled)
	if retire_btn != null:
		(retire_btn as Button).pressed.emit()
	await _wait_frames(3)
	var modal: Variant = hub.find_child("RetirementModal", true, false)
	_check("retire_modal", modal != null and (modal as Control).visible)
	if modal != null:
		var modal_text := _visible_text(modal as Node)
		_check("retire_modal_content", modal_text.contains("HOLD: RETIRE") and modal_text.contains("KEEP SERVING") and modal_text.contains("LEGEND") and modal_text.contains("£"), modal_text.left(260))
	await _capture("retirement_modal")
	var keep: Variant = hub.find_child("KeepServingButton", true, false)
	if keep != null:
		(keep as Button).pressed.emit()
	await _wait_frames(2)
	hub.free()

	# Hall: Hall of Fame, Roll of Honour, Legacy (fresh company with legend + fallen + veteran)
	_fresh_company()
	var company_map: Dictionary = _gs.call("company") as Dictionary
	var roster_raw: Array = company_map["roster"] as Array
	var founder: Dictionary = roster_raw[0] as Dictionary
	var founder_uuid := str(founder.get("uuid", ""))
	_gs.set("selected_merc_uuid", founder_uuid)
	var record: Dictionary = founder["record"] as Dictionary
	record["extracted"] = 3
	record["hard_extracted"] = 1
	founder["record"] = record
	founder["deeds"] = [
		{"deed_id": "took_strongpoint", "contract_id": "c1", "mission_id": "ww1_over_the_top", "era_id": "ww1", "side": "british_commonwealth", "hard": false},
		{"deed_id": "bombed_dugout", "contract_id": "c1", "mission_id": "ww1_over_the_top", "era_id": "ww1", "side": "british_commonwealth", "hard": false},
		{"deed_id": "hard_extraction", "contract_id": "c1", "mission_id": "ww1_over_the_top", "era_id": "ww1", "side": "british_commonwealth", "hard": true},
	]
	roster_raw[0] = founder
	company_map["roster"] = roster_raw
	_gs.call("_sync_roster_view")
	var retired: Dictionary = _gs.call("retire_merc", founder_uuid, true) as Dictionary
	_check("hall_retire_legend", bool(retired.get("ok", false)), str(retired))
	var hired: Variant = _gs.call("hire_candidate", "intake", 0)
	_check("hall_hire_fallback", hired is Dictionary)
	var hired_uuid := str((hired as Dictionary).get("uuid", "")) if hired is Dictionary else ""
	var hired2: Variant = _gs.call("hire_candidate", "intake", 0)
	if hired2 is Dictionary:
		var vet_ret: Dictionary = _gs.call("retire_merc", str((hired2 as Dictionary).get("uuid", "")), false) as Dictionary
		_check("hall_retire_veteran", bool(vet_ret.get("ok", false)), str(vet_ret))
	var contract := ContractData.new("ww1_over_the_top", "ww1", false, "ww1_over_the_top", "british_commonwealth")
	_gs.call("start_mission", contract, hired_uuid)
	_gs.call("fail_mission", "active_merc_killed")
	((_gs.call("company") as Dictionary)["ledger"] as Dictionary)["funds"] = 300
	_gs.call("buy_legacy_fixture", "oak_cabinet")
	_gs.call("donate_to_fund", 25)
	hub = (load(HUB_SCENE) as PackedScene).instantiate() as Control
	get_root().add_child(hub)
	await _wait_frames(3)
	hub.call("_switch_tab", "section", false)
	hub.call("_switch_section_pane", "hall", true)
	await _wait_frames(4)
	var hall_text := _visible_text(hub)
	_check("hall_default_tab", str(hub.get("_hall_mode")) == "hall" and (hub.find_child("HallView_hall", true, false) as Control).visible and not (hub.find_child("HallView_roll", true, false) as Control).visible)
	_check("hall_lists", hub.find_child("HallAlcove", true, false) != null and hub.find_child("HallLegendText_0", true, false) != null and hub.find_child("HallAlcoveSlot_0", true, false) != null)
	_check("hall_detail_copy", hall_text.to_upper().contains("LEGEND") and (hall_text.contains("hall-001") or hall_text.to_upper().contains("HALL-001")), hall_text.left(300))
	_showroom_contract(hub, "HallMercShowroom", "hall_showroom")
	await _capture("mercenaries_hall")
	(hub.find_child("HallTab_roll", true, false) as Button).pressed.emit()
	await _wait_frames(3)
	_check("hall_roll_tab", (hub.find_child("HallView_roll", true, false) as Control).visible and hub.find_child("RollEntry_0", true, false) != null)
	_check("hall_roll_compact", _visible_text(hub).to_lower().contains("kit lost"), _visible_text(hub).left(220))
	await _capture("mercenaries_roll")
	(hub.find_child("HallTab_veterans", true, false) as Button).pressed.emit()
	await _wait_frames(2)
	_check("hall_veterans_tab", (hub.find_child("HallView_veterans", true, false) as Control).visible and hub.find_child("VeteranEntry_0", true, false) != null)
	(hub.find_child("HallTab_legacy", true, false) as Button).pressed.emit()
	await _wait_frames(2)
	var legacy_text := _visible_text(hub)
	_check("hall_legacy_tab", (hub.find_child("HallView_legacy", true, false) as Control).visible and (legacy_text.contains("Oak Cabinet") or legacy_text.contains("oak") or legacy_text.contains("Cabinet")))
	_check("hall_fund_tier", legacy_text.contains("WELL-WISHER") or legacy_text.contains("Benevolent") or legacy_text.contains("benevolent"), legacy_text.left(260))
	await _capture("mercenaries_legacy")
	hub.free()

	# Results person-first debrief with 3D hero
	_fresh_company()
	var results_uuid := str(((_gs.call("roster_dicts") as Array)[0] as Dictionary).get("uuid", ""))
	_gs.call("start_mission", contract, results_uuid)
	for obj in (_gs.get("objectives") as Array):
		if not (obj as ObjectiveData).optional:
			_gs.call("complete_objective", (obj as ObjectiveData).id)
	_gs.call("extract_all", 0.0, "relief_handover", {"optional_complete": true, "downed": true})
	var results: Control = (load(RESULTS_SCENE) as PackedScene).instantiate() as Control
	get_root().add_child(results)
	await _wait_frames(3)
	var results_text := _visible_text(results)
	_check("results_person_first", results_text.contains("LEDGER") and results_text.contains("SECTION WORK") and results_text.contains("WOUNDED") and (results_text.contains("KIT RETURNED") or results_text.contains("KIT LOST")))
	_check("results_no_legacy", not results_text.to_upper().contains(" XP") and not results_text.to_upper().contains("SPECIALIZATION") and not results_text.to_upper().contains("RARITY"))
	_check("results_prompts", results.find_child("ReturnToHubButton", true, false) != null and results.find_child("DraftPromptButton", true, false) != null and results.find_child("HallPromptButton", true, false) != null)
	_showroom_contract(results, "ResultsMercShowroom", "results_showroom", "british")
	await _capture("results")
	results.free()

	# Loading transition over atmospheric backdrop
	_fresh_company()
	var loading_contract := ContractData.new("ww1_over_the_top", "ww1", false, "ww1_over_the_top", "british_commonwealth")
	_gs.set("active_contract", loading_contract)
	var loading_screen: Control = (load("res://game/src/ui/loading.tscn") as PackedScene).instantiate() as Control
	loading_screen.set("handoff_enabled", false)
	get_root().add_child(loading_screen)
	await _wait_frames(2)
	loading_screen.set_process(false)
	if loading_screen.has_method("_set_progress"):
		loading_screen.call("_set_progress", 0.64, "Loading terrain, models and animation assets")
	await _capture("loading")
	loading_screen.free()
	_gs.set("active_contract", null)

	# LAN lobby connected: visual squad muster + lineup + collapsible coverage
	_fresh_company()
	_gs.call("hire_candidate", "intake", 0)
	_gs.call("hire_candidate", "intake", 0)
	hub = (load(HUB_SCENE) as PackedScene).instantiate() as Control
	get_root().add_child(hub)
	await _wait_frames(3)
	hub.call("_switch_tab", "lan", false)
	var lobby: Variant = hub.find_child("LobbyPanel", true, false)
	_check("lan_panel", lobby != null)
	if lobby != null:
		var hosted: bool = bool(_net.call("host_session", "Probe Host"))
		_check("lan_host", hosted)
		lobby.call("refresh_all")
		await _wait_frames(4)
		var lan_text := _visible_text(lobby)
		_check("lan_merc_card", lobby.find_child("ActiveMercSummary", true, false) != null and lobby.find_child("LobbyMercStatusChip", true, false) != null)
		_check("lan_lineup", lobby.find_child("LobbyLineup", true, false) != null and (lobby.find_child("LobbyLineup", true, false) as Control).get_child_count() >= 2)
		_check("lan_coverage_collapsed", lobby.find_child("SectionCoveragePanel", true, false) != null and not (lobby.find_child("SectionCoveragePanel", true, false) as Control).visible)
		_showroom_contract(lobby, "LobbyMercShowroom", "lan_showroom")
		_check("lan_no_shared_economy", not lan_text.to_lower().contains("shared"), lan_text.left(260))
		await _capture("lan_lobby")
		(lobby.find_child("CoverageToggleButton", true, false) as Button).pressed.emit()
		await _wait_frames(2)
		var coverage_text := _visible_text(lobby)
		_check("lan_coverage_expands", (lobby.find_child("SectionCoveragePanel", true, false) as Control).visible and coverage_text.to_lower().contains("section coverage"), coverage_text.left(260))
		await _capture("lan_coverage_expanded")
		_net.call("disconnect_session")
	hub.free()

	# Synthetic-era shared panel (no WW1 hardcodes)
	var registry := EraRegistry.from_path(SYNTH_FIXTURE)
	_check("synthetic_registry_valid", registry.is_valid())
	EraContext.set_registry_override_for_tests(registry)
	var era := "test_1918_front"
	var tokens := EraThemeTokens.from_era_profile(registry.profile(era))
	var panel := PanelContainer.new()
	panel.name = "SyntheticPanel"
	panel.custom_minimum_size = Vector2(640.0, 320.0)
	panel.position = Vector2(180.0, 160.0)
	panel.add_theme_stylebox_override("panel", UITheme.panel_box(tokens.color("panel"), tokens.color("border"), 2, 6, 14))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	panel.add_child(col)
	var title := UITheme.make_label(EraContext.copy(era, "title", "COMMAND POST"), tokens.font_size("title", 24), tokens.color("gold"))
	col.add_child(title)
	var summary := UITheme.make_label(CompanyDisplay.era_summary_line(era), UITheme.FONT_SMALL, tokens.color("text"), true)
	col.add_child(summary)
	var side_chip := UITheme.make_chip(CompanyDisplay.side_label(era, "south_league"), tokens.color("info"))
	col.add_child(side_chip)
	var pattern := UITheme.make_label("%s // %s" % [CompanyDisplay.pattern_label("line", era), CompanyDisplay.tier_label("signature", era)], UITheme.FONT_BODY, tokens.color("brass_pale"))
	col.add_child(pattern)
	var body_label := UITheme.make_label(EraContext.copy(era, "tagline", ""), UITheme.FONT_SMALL, tokens.color("muted"), true)
	col.add_child(body_label)
	get_root().add_child(panel)
	await _wait_frames(3)
	var synth_text := _visible_text(panel)
	var leaked := false
	for banned in ["WW1", "Somme", "Ancre", "British", "German", "1916"]:
		if synth_text.contains(banned):
			leaked = true
	_check("synthetic_no_ww1_copy", not leaked, synth_text)
	_check("synthetic_profile_copy", synth_text.contains("TEST COMMAND POST") and synth_text.contains("NOVEMBER 1918"), synth_text)
	await _capture("synthetic_era_panel")
	panel.free()
	EraContext.clear_registry_override_for_tests()

	# Contact sheets
	if not _headless and not _sheet_shots.is_empty():
		_make_sheet("p2_ui_flow", _sheet_shots, 3, 640, 360)
		var key_shots: Array = []
		for item_v in _sheet_shots:
			var item: Dictionary = item_v as Dictionary
			if str(item["name"]) in ["deploy", "mercenaries_roster", "mercenaries_hiring", "mercenaries_hall", "results", "lan_lobby"]:
				key_shots.append(item)
		_make_sheet("p2_ui_key", key_shots, 3, 800, 450)

	_cleanup_files()
	_sheet_shots.clear()
	_finish()


func _make_sheet(base_name: String, items: Array, cols: int, tile_w: int, tile_h: int) -> void:
	DirAccess.make_dir_recursive_absolute(_sheets_dir)
	var rows: int = int(ceil(float(items.size()) / float(cols)))
	var sheet: Image = Image.create(cols * tile_w, rows * tile_h, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.02, 0.022, 0.02, 1.0))
	for i in range(items.size()):
		var item: Dictionary = items[i] as Dictionary
		var img: Image = Image.new()
		if img.load(str(item["path"])) != OK:
			continue
		img.convert(Image.FORMAT_RGBA8)
		img.resize(tile_w, tile_h, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(img, Rect2i(0, 0, tile_w, tile_h), Vector2i((i % cols) * tile_w, (i / cols) * tile_h))
	var out_path: String = _sheets_dir.path_join("%s_%dx%d.png" % [base_name, _width, _height])
	var err: int = sheet.save_png(out_path)
	var rec: Dictionary = {"name": base_name, "path": out_path, "tiles": items.size(), "cols": cols, "rows": rows, "save_err": err}
	(_report["sheets"] as Array).append(rec)
	print("P2_UI_SHEET %s tiles=%d err=%d" % [out_path, items.size(), err])


func _finish() -> void:
	var report_path: String = _out_dir.path_join("p2_ui_probe_report.json")
	if not _headless:
		var f := FileAccess.open(report_path, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(_report, "  "))
			f.close()
	print("P2_UI_PROBE_DONE ok=%s shots=%d sheets=%d errors=%d" % [
		str(_report["ok"]), (_report["shots"] as Array).size(), (_report["sheets"] as Array).size(), (_report["errors"] as Array).size(),
	])
	quit(0 if _report["ok"] else 1)
