class_name SaveService
extends RefCounted

## Local save/load for the Godot runtime using the clean v4 company schema
## (`janus-company-v1`, version 4). Any save or backup below v4 is hard reset
## (no migration): old saves, backups and journal files are cleared and a
## fresh company profile is written. Backups are v4-only.

const SCHEMA_VERSION := 4
const SCHEMA := "janus-company-v1"
const ACTIVE_ERA := "ww1"
const DEFAULT_SAVE_FILE := "user://save.json"
const DEFAULT_JOURNAL_FILE := "user://journal.json"
const DEFAULT_SEED := 1916

var save_path: String = DEFAULT_SAVE_FILE
var journal_path: String = DEFAULT_JOURNAL_FILE
var backup_prefix: String = "user://save.bak."
var _last_backup_stamp: int = 0
var last_load_status: Dictionary = {
	"source": "not_loaded",
	"message": "",
	"backup_path": "",
}


func _init(p_save_path: String = DEFAULT_SAVE_FILE, p_journal_path: String = DEFAULT_JOURNAL_FILE) -> void:
	save_path = p_save_path
	journal_path = p_journal_path
	backup_prefix = save_path + ".bak."


func default_profile(seed_value: int = DEFAULT_SEED, era_id: String = "") -> Dictionary:
	var resolved_era := era_id.strip_edges()
	if resolved_era == "":
		resolved_era = ACTIVE_ERA
	var company := CompanyRules.found_company(seed_value, resolved_era, {
		"identity_catalog": RecruitmentRules.identity_catalog(),
		"traits_catalog": RecruitmentRules.traits_catalog(),
		"rules_catalog": RecruitmentRules.rules_catalog(),
		"kit_manifest": _kit_manifest_for(resolved_era),
		"supported_patterns": _supported_patterns_for(resolved_era),
	})
	if company.has("error"):
		company = _minimal_company(seed_value, resolved_era)
	var profile: Dictionary = CompanyRules.to_v4_profile(company, resolved_era)
	var company_map: Dictionary = profile["company"] as Dictionary
	company_map["settings"] = AudioRules.default_settings()
	company_map["onboarding"] = OnboardingRules.DEFAULT_STATE.duplicate(true)
	profile["company"] = company_map
	return profile


func fresh_profile(seed_value: int = DEFAULT_SEED, era_id: String = "") -> Dictionary:
	return default_profile(seed_value, era_id)


func _kit_manifest_for(era_id: String) -> Variant:
	var path := EraContext.content_path(era_id, "kit", "")
	if path == "":
		return null
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if typeof(parsed) == TYPE_DICTIONARY else null


func _supported_patterns_for(era_id: String) -> Variant:
	var manifest: Variant = _kit_manifest_for(era_id)
	if typeof(manifest) == TYPE_DICTIONARY and (manifest as Dictionary).has("supported_patterns"):
		return (manifest as Dictionary)["supported_patterns"]
	if era_id == "ww1":
		return RecruitmentRules.WW1_SUPPORTED_PATTERNS.duplicate()
	return null


func _minimal_company(seed_value: int, era_id: String) -> Dictionary:
	return {
		"id": "company-%016x" % (absi(seed_value) & 0x7FFFFFFF),
		"seed": seed_value,
		"active_era_id": era_id,
		"max_roster": 3,
		"ledger": {"funds": 120, "entries": []},
		"cycle": 0,
		"contracts_settled": 0,
		"fees_earned": 0,
		"pension_total_paid": 0,
		"roster": [],
		"intake": {"cycle": 0, "nonce": 0, "era_id": era_id, "candidates": []},
		"notice": {
			"cycle": 0, "used": false, "tier": null, "cost": 0,
			"pattern_choice": null, "candidates": [],
		},
		"hall_of_fame": [],
		"veterans": [],
		"memorial": [],
		"legacy": {"fixtures": [], "benevolent_fund": 0},
		"journal": {"entries": []},
		"discovery": {"entries": []},
		"settings": {},
		"onboarding": {},
	}


func load_profile() -> Dictionary:
	if not FileAccess.file_exists(save_path):
		_set_load_status(
			"fresh",
			"No local save found - starting a fresh company profile on this PC.",
			""
		)
		return default_profile()
	var file := FileAccess.open(save_path, FileAccess.READ)
	if file == null:
		return _recover_or_default("Janus: could not open save file")
	var text := file.get_as_text()
	file.close()
	var parsed: Variant = _parse_json(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return _recover_or_default("Janus: save file invalid JSON/object")
	var data: Dictionary = parsed
	if _is_below_v4(data):
		return _hard_reset_below_v4()
	if not validate_profile(data):
		return _recover_or_default("Janus: save file failed validation")
	_set_load_status("loaded", "Loaded local company save.", "")
	return data


func save_profile(profile: Dictionary) -> bool:
	if not validate_profile(profile):
		return false
	var json_text := JSON.stringify(profile, "  ", true)
	var tmp_path := save_path + ".tmp"
	var legacy_existing := false
	if FileAccess.file_exists(save_path):
		var old_file := FileAccess.open(save_path, FileAccess.READ)
		var old_text := old_file.get_as_text() if old_file != null else ""
		if old_file != null:
			old_file.close()
		var old_parsed: Variant = _parse_json(old_text)
		if typeof(old_parsed) == TYPE_DICTIONARY and (
			_is_below_v4(old_parsed) or str((old_parsed as Dictionary).get("schema", "")) != SCHEMA
		):
			legacy_existing = true
			_clear_legacy_state()
		elif old_text != json_text:
			_write_backup(old_text)
	var tmp_file := FileAccess.open(tmp_path, FileAccess.WRITE)
	if tmp_file == null:
		return false
	tmp_file.store_string(json_text)
	tmp_file.close()
	var abs_tmp := ProjectSettings.globalize_path(tmp_path)
	var abs_save := ProjectSettings.globalize_path(save_path)
	var err := DirAccess.rename_absolute(abs_tmp, abs_save)
	if err != OK:
		var direct := FileAccess.open(save_path, FileAccess.WRITE)
		if direct == null:
			return false
		direct.store_string(json_text)
		direct.close()
		if FileAccess.file_exists(tmp_path):
			DirAccess.remove_absolute(abs_tmp)
	if legacy_existing:
		_clear_legacy_journal()
	return true


func validate_profile(data: Variant) -> bool:
	return CompanyRules.validate_company_profile(data).is_empty()


func validation_error(data: Variant) -> String:
	return CompanyRules.validate_company_profile(data)


func recover_from_backup() -> Dictionary:
	var found := find_valid_backup()
	if found.is_empty():
		return {}
	var profile: Variant = found.get("profile", {})
	if typeof(profile) != TYPE_DICTIONARY:
		return {}
	return profile


func find_valid_backup() -> Dictionary:
	return _find_valid_backup()


func list_backups() -> Array[String]:
	var out: Array[String] = []
	var dir_path := save_path.get_base_dir()
	if dir_path.is_empty():
		dir_path = "user://"
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return out
	var prefix := save_path.get_file() + ".bak."
	var names: Array[String] = []
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if not dir.current_is_dir() and entry.begins_with(prefix):
			names.append(entry)
		entry = dir.get_next()
	dir.list_dir_end()
	names.sort()
	names.reverse()
	for name in names:
		out.append(_join_dir_file(dir_path, name))
	return out


func latest_backup_path() -> String:
	var backups := list_backups()
	if backups.is_empty():
		return ""
	return backups[0]


func archive_current_save() -> String:
	if not FileAccess.file_exists(save_path):
		return ""
	var file := FileAccess.open(save_path, FileAccess.READ)
	if file == null:
		return ""
	var text := file.get_as_text()
	file.close()
	return _write_backup(text)


func delete_all() -> int:
	var removed := 0
	var paths: Array[String] = [save_path, save_path + ".tmp", journal_path, journal_path + ".tmp"]
	paths.append_array(list_backups())
	for path in paths:
		if FileAccess.file_exists(path):
			if DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK:
				removed += 1
	return removed


func save_status() -> Dictionary:
	var backups := list_backups()
	var latest := ""
	if not backups.is_empty():
		latest = backups[0]
	return {
		"save_path": save_path,
		"save_absolute": ProjectSettings.globalize_path(save_path),
		"save_exists": FileAccess.file_exists(save_path),
		"journal_path": journal_path,
		"journal_absolute": ProjectSettings.globalize_path(journal_path),
		"journal_exists": FileAccess.file_exists(journal_path),
		"backup_prefix": backup_prefix,
		"backup_count": backups.size(),
		"latest_backup": latest,
		"latest_backup_absolute": ProjectSettings.globalize_path(latest) if latest != "" else "",
		"last_load": last_load_status.duplicate(true),
		"schema": SCHEMA,
		"schema_version": SCHEMA_VERSION,
	}


func load_journal_entries() -> Array:
	if not FileAccess.file_exists(journal_path):
		return []
	var file := FileAccess.open(journal_path, FileAccess.READ)
	if file == null:
		return []
	var parsed: Variant = _parse_json(file.get_as_text())
	file.close()
	if typeof(parsed) == TYPE_ARRAY:
		return parsed
	return []


func save_journal_entries(entries: Array) -> bool:
	var tmp_path := journal_path + ".tmp"
	var tmp_file := FileAccess.open(tmp_path, FileAccess.WRITE)
	if tmp_file == null:
		return false
	tmp_file.store_string(JSON.stringify(entries, "  ", true))
	tmp_file.close()
	var err := DirAccess.rename_absolute(
		ProjectSettings.globalize_path(tmp_path),
		ProjectSettings.globalize_path(journal_path),
	)
	if err != OK:
		var direct := FileAccess.open(journal_path, FileAccess.WRITE)
		if direct == null:
			return false
		direct.store_string(JSON.stringify(entries, "  ", true))
		direct.close()
	return true


static func monotonic_backup_stamp(now_usec: int, last_usec: int) -> int:
	return maxi(now_usec, last_usec + 1)


func _write_backup(old_text: String) -> String:
	var now_usec := int(Time.get_unix_time_from_system() * 1000000.0)
	_last_backup_stamp = monotonic_backup_stamp(now_usec, _last_backup_stamp)
	var stamp := "%016d" % _last_backup_stamp
	var backup_path := backup_prefix + stamp
	var suffix := 1
	while FileAccess.file_exists(backup_path):
		backup_path = "%s%s_%03d" % [backup_prefix, stamp, suffix]
		suffix += 1
	var backup_file := FileAccess.open(backup_path, FileAccess.WRITE)
	if backup_file == null:
		return ""
	backup_file.store_string(old_text)
	backup_file.close()
	return backup_path


func _find_valid_backup() -> Dictionary:
	for path in list_backups():
		if not FileAccess.file_exists(path):
			continue
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null:
			continue
		var parsed: Variant = _parse_json(file.get_as_text())
		file.close()
		if validate_profile(parsed):
			return {"profile": parsed, "path": path}
	return {}


func _is_below_v4(data: Dictionary) -> bool:
	var versions: Array[int] = []
	var raw_version: Variant = data.get("version", null)
	if typeof(raw_version) == TYPE_INT or typeof(raw_version) == TYPE_FLOAT:
		versions.append(int(raw_version))
	var raw_profile: Variant = data.get("profile", null)
	if typeof(raw_profile) == TYPE_DICTIONARY:
		var profile_version: Variant = (raw_profile as Dictionary).get("version", null)
		if typeof(profile_version) == TYPE_INT or typeof(profile_version) == TYPE_FLOAT:
			versions.append(int(profile_version))
	if versions.is_empty():
		return false
	var minimum := versions[0]
	for version in versions:
		minimum = mini(minimum, version)
	return minimum < SCHEMA_VERSION


func _clear_legacy_state() -> void:
	for path in [save_path, save_path + ".tmp", journal_path, journal_path + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	for backup_path in list_backups():
		if FileAccess.file_exists(backup_path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(backup_path))


func _clear_legacy_journal() -> void:
	for path in [journal_path, journal_path + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _hard_reset_below_v4() -> Dictionary:
	_clear_legacy_state()
	var fresh := default_profile()
	save_profile(fresh)
	_set_load_status(
		"hard_reset_v4",
		"Existing save below schema v4 hard-reset. Fresh company profile started on this PC.",
		""
	)
	return fresh


func _recover_or_default(reason: String) -> Dictionary:
	var found := _find_valid_backup()
	if not found.is_empty():
		var recovered: Variant = found.get("profile", {})
		_set_load_status(
			"backup_recovered",
			reason + ". Recovered the latest valid local v4 backup.",
			str(found.get("path", ""))
		)
		if typeof(recovered) == TYPE_DICTIONARY:
			return recovered as Dictionary
		return default_profile()
	_set_load_status(
		"default",
		reason + ". No valid v4 backup found - starting a fresh company profile on this PC.",
		""
	)
	return default_profile()


func _set_load_status(source: String, message: String, backup_path: String) -> void:
	last_load_status = {
		"source": source,
		"message": message,
		"backup_path": backup_path,
	}


func _join_dir_file(dir_path: String, file_name: String) -> String:
	if dir_path.ends_with("/"):
		return dir_path + file_name
	return dir_path + "/" + file_name


func _parse_json(text: String) -> Variant:
	var json := JSON.new()
	var err := json.parse(text)
	if err != OK:
		return null
	return json.data
