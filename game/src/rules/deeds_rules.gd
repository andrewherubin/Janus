class_name DeedsRules
extends RefCounted

## Pure deeds, Legend eligibility, pensions, checklist and keepsake rules
## mirroring Python game/src/core/deeds.py.

const LEGEND_MIN_EXTRACTIONS: int = 3
const LEGEND_MIN_DISTINCT_DEEDS: int = 3
const LEGEND_MIN_NOTABLE_DEEDS: int = 1
const REMARKABLE_MIN_EXTRACTIONS: int = 2
const REMARKABLE_MIN_DISTINCT_DEEDS: int = 2
const VETERAN_MIN_EXTRACTIONS: int = 1
const VETERAN_PENSION_CAP: int = 40
const VETERAN_PER_EXTRA_AFTER_FIRST: int = 10
const VETERAN_PER_HARD_EXTRACTION: int = 10
const LEGEND_PENSION_BASE: int = 40
const LEGEND_PENSION_PER_EXTRACTION: int = 15
const LEGEND_PENSION_PER_HARD: int = 10
const LEGEND_PENSION_PER_DEED: int = 5
const LEGEND_PENSION_CAP: int = 150
const KEEPSAKES: Array[String] = [
	"engraved_pocket_watch", "silk_section_scarf", "regimental_cufflinks", "brass_trench_lighter",
]
const LEGEND_TIER_NONE := "NONE"
const LEGEND_TIER_VETERAN := "VETERAN"
const LEGEND_TIER_REMARKABLE := "REMARKABLE"
const LEGEND_TIER_ELECT := "LEGEND-ELECT"
const DEEDS_PATH := "res://game/data/deeds.json"

const DEFAULT_EVENT_BINDINGS: Dictionary = {
	"strongpoint_captured": "took_strongpoint",
	"dugout_bombed": "bombed_dugout",
	"line_held": "held_the_line",
	"repelled_the_wave": "repelled_the_wave",
	"stopped_the_patrol": "stopped_the_patrol",
	"orders_recovered": "recovered_orders",
	"lanes_reported": "reported_lanes",
	"wire_under_fire": "wire_under_fire",
	"brought_home": "brought_home",
	"flawless_hold": "flawless_hold",
	"ally_revived": "saved_ally",
	"saved_ally": "saved_ally",
	"section_extracted_together": "no_one_left_behind",
	"no_one_left_behind": "no_one_left_behind",
	"hard_extraction": "hard_extraction",
}

static var _deeds_cache: Dictionary = {}


static func _truthy(value: Variant) -> bool:
	if value == null:
		return false
	if typeof(value) == TYPE_BOOL:
		return value
	return bool(value)


static func load_deeds_catalog(catalog: Dictionary = {}) -> Dictionary:
	if not catalog.is_empty():
		if catalog.has("deeds") and typeof(catalog["deeds"]) == TYPE_DICTIONARY:
			return catalog["deeds"] as Dictionary
		return catalog
	if _deeds_cache.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DEEDS_PATH))
		if typeof(parsed) == TYPE_DICTIONARY:
			_deeds_cache = ((parsed as Dictionary).get("deeds", {}) as Dictionary).duplicate(true)
	return _deeds_cache


static func distinct_deed_ids(merc: Dictionary) -> Array[String]:
	var seen: Array[String] = []
	var deeds_raw: Variant = merc.get("deeds", [])
	if typeof(deeds_raw) == TYPE_ARRAY:
		for entry in (deeds_raw as Array):
			if typeof(entry) == TYPE_DICTIONARY:
				var deed_id := str((entry as Dictionary).get("deed_id", ""))
				if not deed_id.is_empty() and not seen.has(deed_id):
					seen.append(deed_id)
	return seen


static func _extract_events(value: Variant) -> Array[String]:
	var events: Array[String] = []
	if typeof(value) == TYPE_STRING:
		events.append(str(value))
	elif typeof(value) == TYPE_ARRAY:
		for item in (value as Array):
			if typeof(item) == TYPE_STRING:
				events.append(str(item))
	elif typeof(value) == TYPE_DICTIONARY:
		for key in (value as Dictionary).keys():
			if _truthy((value as Dictionary)[key]):
				events.append(str(key))
	return events


static func derive_deeds(
	outcome_events: Variant = null,
	mission_bindings: Dictionary = {},
	opts: Dictionary = {}
) -> Array[String]:
	var facts: Dictionary = {}
	var events_raw: Variant = outcome_events
	if typeof(outcome_events) == TYPE_DICTIONARY and not (outcome_events as Dictionary).has("_events_only"):
		facts = ((outcome_events as Dictionary) as Dictionary).duplicate(true)
		if facts.has("events"):
			events_raw = facts["events"]
		elif facts.has("deeds_events"):
			events_raw = facts["deeds_events"]
		else:
			events_raw = []
	var events := _extract_events(events_raw)
	if opts.has("events") and typeof(opts["events"]) == TYPE_ARRAY:
		for item in (opts["events"] as Array):
			events.append(str(item))

	var extracted: Variant = opts.get("extracted", null)
	if extracted == null:
		extracted = facts.get("extracted", true)
	var killed: Variant = opts.get("killed", null)
	if killed == null:
		killed = _truthy(facts.get("killed", false) or facts.get("left_behind", false))
	var objectives_completed: Variant = opts.get("objectives_completed", null)
	if objectives_completed == null:
		objectives_completed = facts.get("objectives_completed", facts.get("objectives_complete", true))
	var optional_complete: Variant = opts.get("optional_complete", null)
	if optional_complete == null:
		optional_complete = facts.get(
			"optional_complete",
			facts.get("optional_done", facts.get("optional_objectives_complete", false))
		)
	var downed: Variant = opts.get("downed", null)
	if downed == null:
		downed = _truthy(facts.get("downed", false))
	var hard: Variant = opts.get("hard", null)
	if hard == null:
		hard = _truthy(facts.get("hard", facts.get("is_hard", false)))
	var mission_kind: Variant = opts.get("mission_kind", null)
	if mission_kind == null:
		mission_kind = facts.get("mission_kind", facts.get("kind", null))
	var player_count: int = int(opts.get("player_count", facts.get("player_count", 1)))
	if player_count <= 0:
		player_count = 1
	var no_lane_breach: Variant = opts.get("no_lane_breach", null)
	if no_lane_breach == null:
		no_lane_breach = _truthy(
			facts.get("no_lane_breach", facts.get("no_breach", false))
			or events.has("no_breach") or events.has("no_lane_breach")
		)
	var all_waves_repelled: Variant = opts.get("all_waves_repelled", null)
	if all_waves_repelled == null:
		all_waves_repelled = _truthy(facts.get("all_waves_repelled", false) or events.has("all_waves_repelled"))

	if _truthy(killed) or not _truthy(extracted):
		return []

	var deed_catalog_arg: Dictionary = {}
	var deed_catalog_value: Variant = opts.get("deed_catalog", {})
	if typeof(deed_catalog_value) == TYPE_DICTIONARY:
		deed_catalog_arg = deed_catalog_value as Dictionary
	var deeds_lookup := load_deeds_catalog(deed_catalog_arg)
	var bindings: Dictionary = DEFAULT_EVENT_BINDINGS.duplicate(true)
	for key in mission_bindings.keys():
		var value: Variant = mission_bindings[key]
		if typeof(value) == TYPE_STRING:
			bindings[str(key)] = [str(value)]
		elif typeof(value) == TYPE_ARRAY:
			var list: Array = []
			for item in (value as Array):
				if typeof(item) == TYPE_STRING:
					list.append(str(item))
			bindings[str(key)] = list
	for key in DEFAULT_EVENT_BINDINGS.keys():
		if not bindings.has(key):
			bindings[key] = [str(DEFAULT_EVENT_BINDINGS[key])]
		elif typeof(bindings[key]) == TYPE_STRING:
			bindings[key] = [str(bindings[key])]

	var deed_ids: Array[String] = []

	if _truthy(objectives_completed):
		var kind := str(mission_kind if mission_kind != null else "").to_lower()
		if kind == "assault":
			_add_deed(deed_ids, deeds_lookup, "took_strongpoint", player_count)
			_add_deed(deed_ids, deeds_lookup, "bombed_dugout", player_count)
			if _truthy(optional_complete) or events.has("orders_recovered") or events.has("recovered_orders"):
				_add_deed(deed_ids, deeds_lookup, "recovered_orders", player_count)
		elif kind == "defense":
			_add_deed(deed_ids, deeds_lookup, "held_the_line", player_count)
			if _truthy(optional_complete) or events.has("lanes_reported") or events.has("reported_lanes"):
				_add_deed(deed_ids, deeds_lookup, "reported_lanes", player_count)
			if events.has("repelled_the_wave") or events.has("wave_repelled"):
				_add_deed(deed_ids, deeds_lookup, "repelled_the_wave", player_count)
			if events.has("stopped_the_patrol") or events.has("patrol_stopped"):
				_add_deed(deed_ids, deeds_lookup, "stopped_the_patrol", player_count)
			if _truthy(hard) and not _truthy(downed) and _truthy(no_lane_breach) and _truthy(all_waves_repelled):
				_add_deed(deed_ids, deeds_lookup, "flawless_hold", player_count)
		if _truthy(hard):
			_add_deed(deed_ids, deeds_lookup, "hard_extraction", player_count)
		if events.has("wire_under_fire") or events.has("cut_wire_under_fire"):
			_add_deed(deed_ids, deeds_lookup, "wire_under_fire", player_count)
		if events.has("flawless_hold") and _truthy(hard) and not _truthy(downed):
			_add_deed(deed_ids, deeds_lookup, "flawless_hold", player_count)

	var sorted_events := events.duplicate()
	sorted_events.sort()
	for event_name in sorted_events:
		if not bindings.has(event_name):
			continue
		var mapped: Variant = bindings[event_name]
		var mapped_list: Array = []
		if typeof(mapped) == TYPE_STRING:
			mapped_list = [str(mapped)]
		elif typeof(mapped) == TYPE_ARRAY:
			mapped_list = mapped as Array
		for deed_value in mapped_list:
			var deed_id := str(deed_value)
			if deed_id == "brought_home":
				if _truthy(downed) or events.has("brought_home"):
					_add_deed(deed_ids, deeds_lookup, deed_id, player_count)
				continue
			if _truthy(objectives_completed) or event_name == "brought_home":
				_add_deed(deed_ids, deeds_lookup, deed_id, player_count)

	if _truthy(downed) or events.has("brought_home"):
		_add_deed(deed_ids, deeds_lookup, "brought_home", player_count)
	return deed_ids


static func _add_deed(
	deed_ids: Array[String], deeds_lookup: Dictionary, deed_id: String, player_count: int
) -> void:
	if not deeds_lookup.has(deed_id):
		return
	var defn: Variant = deeds_lookup[deed_id]
	if typeof(defn) != TYPE_DICTIONARY:
		return
	if _truthy((defn as Dictionary).get("coop_only", false)) and player_count < 2:
		return
	if not _truthy((defn as Dictionary).get("solo", true)) and player_count < 1:
		return
	if not deed_ids.has(deed_id):
		deed_ids.append(deed_id)


static func legend_tier(merc: Dictionary, rules: Dictionary = {}) -> String:
	var thresholds: Dictionary = rules.get("deeds", {}) if typeof(rules.get("deeds", {})) == TYPE_DICTIONARY else {}
	var min_extractions := int(thresholds.get("legend_min_extractions", LEGEND_MIN_EXTRACTIONS))
	var min_deeds := int(thresholds.get("legend_min_distinct_deeds", LEGEND_MIN_DISTINCT_DEEDS))
	var min_notable := int(thresholds.get("legend_min_notable_deeds", LEGEND_MIN_NOTABLE_DEEDS))
	var remarkable_extractions := int(thresholds.get("remarkable_min_extractions", REMARKABLE_MIN_EXTRACTIONS))
	var remarkable_deeds := int(thresholds.get("remarkable_min_distinct_deeds", REMARKABLE_MIN_DISTINCT_DEEDS))
	var record: Dictionary = merc.get("record", {}) if typeof(merc.get("record", {})) == TYPE_DICTIONARY else {}
	var extracted := int(record.get("extracted", 0))
	var deed_ids := distinct_deed_ids(merc)
	var deeds_lookup := load_deeds_catalog()
	var notable := 0
	for deed_id in deed_ids:
		if deeds_lookup.has(deed_id) and _truthy((deeds_lookup[deed_id] as Dictionary).get("notable", false)):
			notable += 1
	if extracted >= min_extractions and deed_ids.size() >= min_deeds and notable >= min_notable:
		return LEGEND_TIER_ELECT
	if extracted >= remarkable_extractions and deed_ids.size() >= remarkable_deeds:
		return LEGEND_TIER_REMARKABLE
	if extracted >= int(thresholds.get("veteran_min_extractions", VETERAN_MIN_EXTRACTIONS)):
		return LEGEND_TIER_VETERAN
	return LEGEND_TIER_NONE


static func is_legend_eligible(merc: Dictionary, rules: Dictionary = {}) -> bool:
	return legend_tier(merc, rules) == LEGEND_TIER_ELECT


static func veteran_pension(merc: Dictionary, rules: Dictionary = {}) -> int:
	var record: Dictionary = merc.get("record", {}) if typeof(merc.get("record", {})) == TYPE_DICTIONARY else {}
	var extracted := int(record.get("extracted", 0))
	if extracted < 1:
		return 0
	var pensions: Dictionary = rules.get("pensions", {}) if typeof(rules.get("pensions", {})) == TYPE_DICTIONARY else {}
	var block: Dictionary = pensions.get("veteran", {}) if typeof(pensions.get("veteran", {})) == TYPE_DICTIONARY else {}
	var cap := int(block.get("cap", VETERAN_PENSION_CAP))
	var per_extra := int(block.get("per_extra_after_first", VETERAN_PER_EXTRA_AFTER_FIRST))
	var per_hard := int(block.get("per_hard_extraction", VETERAN_PER_HARD_EXTRACTION))
	var uncapped := per_extra * (extracted - 1) + per_hard * int(record.get("hard_extracted", 0))
	return maxi(0, mini(cap, uncapped))


static func legend_pension(merc: Dictionary, rules: Dictionary = {}) -> int:
	if not is_legend_eligible(merc, rules):
		return 0
	var record: Dictionary = merc.get("record", {}) if typeof(merc.get("record", {})) == TYPE_DICTIONARY else {}
	var pensions: Dictionary = rules.get("pensions", {}) if typeof(rules.get("pensions", {})) == TYPE_DICTIONARY else {}
	var block: Dictionary = pensions.get("legend", {}) if typeof(pensions.get("legend", {})) == TYPE_DICTIONARY else {}
	var base := int(block.get("base", LEGEND_PENSION_BASE))
	var per_extraction := int(block.get("per_extraction", LEGEND_PENSION_PER_EXTRACTION))
	var per_hard := int(block.get("per_hard_extraction", LEGEND_PENSION_PER_HARD))
	var per_deed := int(block.get("per_distinct_deed", LEGEND_PENSION_PER_DEED))
	var cap := int(block.get("cap", LEGEND_PENSION_CAP))
	var uncapped := (
		base
		+ per_extraction * int(record.get("extracted", 0))
		+ per_hard * int(record.get("hard_extracted", 0))
		+ per_deed * distinct_deed_ids(merc).size()
	)
	return maxi(0, mini(cap, uncapped))


static func legend_checklist(merc: Dictionary, rules: Dictionary = {}, deed_catalog: Dictionary = {}) -> Dictionary:
	var thresholds: Dictionary = rules.get("deeds", {}) if typeof(rules.get("deeds", {})) == TYPE_DICTIONARY else {}
	var extractions_target := int(thresholds.get("legend_min_extractions", LEGEND_MIN_EXTRACTIONS))
	var deeds_target := int(thresholds.get("legend_min_distinct_deeds", LEGEND_MIN_DISTINCT_DEEDS))
	var notable_target := int(thresholds.get("legend_min_notable_deeds", LEGEND_MIN_NOTABLE_DEEDS))
	var record: Dictionary = merc.get("record", {}) if typeof(merc.get("record", {})) == TYPE_DICTIONARY else {}
	var extracted := int(record.get("extracted", 0))
	var deed_ids := distinct_deed_ids(merc)
	var deeds_lookup := load_deeds_catalog(deed_catalog)
	var notable := 0
	for deed_id in deed_ids:
		if deeds_lookup.has(deed_id) and _truthy((deeds_lookup[deed_id] as Dictionary).get("notable", false)):
			notable += 1
	var extractions_complete := extracted >= extractions_target
	var deeds_complete := deed_ids.size() >= deeds_target
	var notable_complete := notable >= notable_target
	var complete := extractions_complete and deeds_complete and notable_complete
	var next_needed := ""
	if not extractions_complete:
		next_needed = "%d more extraction(s)" % (extractions_target - extracted)
	elif not deeds_complete:
		next_needed = "%d more distinct deed(s)" % (deeds_target - deed_ids.size())
	elif not notable_complete:
		next_needed = "%d more notable deed(s)" % (notable_target - notable)
	return {
		"extractions": extracted,
		"extractions_target": extractions_target,
		"extractions_complete": extractions_complete,
		"distinct_deeds": deed_ids.size(),
		"distinct_deeds_target": deeds_target,
		"distinct_deeds_complete": deeds_complete,
		"notable_deeds": notable,
		"notable_deeds_target": notable_target,
		"notable_complete": notable_complete,
		"hard_extractions": int(record.get("hard_extracted", 0)),
		"complete": complete,
		"eligible": complete,
		"tier": legend_tier(merc, rules),
		"next": next_needed,
	}


static func keepsake_for(merc_or_uuid: Variant, seed_value: int = 0, keepsakes: Array = []) -> String:
	var uuid_value := ""
	if typeof(merc_or_uuid) == TYPE_DICTIONARY:
		uuid_value = str((merc_or_uuid as Dictionary).get("uuid", ""))
	elif typeof(merc_or_uuid) == TYPE_STRING:
		uuid_value = str(merc_or_uuid)
	else:
		uuid_value = str(merc_or_uuid)
	var pool: Array = keepsakes.duplicate() if not keepsakes.is_empty() else KEEPSAKES.duplicate()
	var rng := RecruitmentRules.SplitMix64.new(RecruitmentRules.seed_for([seed_value, "keepsake", uuid_value]))
	return str(rng.choice(pool))
