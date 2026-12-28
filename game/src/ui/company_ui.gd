class_name CompanyDisplay
extends RefCounted

## Shared display helpers for the v4 company UI. All era-specific labels come
## from era profiles and catalog data (kit manifest, traits, deeds, company
## rules); shared screens keep structural labels only.

static var _json_cache: Dictionary = {}


static func _json(path: String) -> Dictionary:
	if path == "" or not FileAccess.file_exists(path):
		return {}
	if _json_cache.has(path):
		return _json_cache[path] as Dictionary
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var result: Dictionary = parsed as Dictionary if typeof(parsed) == TYPE_DICTIONARY else {}
	_json_cache[path] = result
	return result


static func clear_cache() -> void:
	_json_cache.clear()


static func _era() -> String:
	var loop := Engine.get_main_loop()
	var tree := loop as SceneTree
	if tree != null and tree.root != null:
		var state := tree.root.get_node_or_null("GameState")
		if state != null:
			var era := str(state.call("active_era_id"))
			if era != "":
				return era
	return EraContext.default_era_id()


static func _kit_manifest(era: String = "") -> Dictionary:
	var resolved := era if era.strip_edges() != "" else _era()
	var path := EraContext.content_path(resolved, "kit")
	return _json(path)


static func _kit_patterns(era: String = "") -> Dictionary:
	var resolved := era if era.strip_edges() != "" else _era()
	var path := EraContext.content_path(resolved, "kit_patterns")
	if path == "":
		path = "res://game/data/kit_patterns.json"
	return _json(path)


static func _traits_catalog() -> Dictionary:
	return RecruitmentRules.traits_catalog()


static func _deeds_catalog() -> Dictionary:
	return RecruitmentRules.deeds_catalog()


static func _rules_catalog(era: String = "") -> Dictionary:
	var resolved := era if era.strip_edges() != "" else _era()
	var path := EraContext.content_path(resolved, "company_rules")
	if path == "":
		path = "res://game/data/company_rules.json"
	var doc := _json(path)
	return doc if not doc.is_empty() else RecruitmentRules.rules_catalog()


static func trait_entry(trait_id: String) -> Dictionary:
	var catalog := _traits_catalog()
	var lookup: Variant = catalog.get("traits", catalog)
	if typeof(lookup) == TYPE_DICTIONARY and (lookup as Dictionary).has(trait_id):
		var entry: Variant = (lookup as Dictionary)[trait_id]
		if typeof(entry) == TYPE_DICTIONARY:
			return entry as Dictionary
	return {}


static func trait_label(trait_id: String) -> String:
	var entry := trait_entry(trait_id)
	var label := str(entry.get("label", "")).strip_edges()
	return label if label != "" else trait_id.replace("_", " ").capitalize()


static func trait_summary(trait_id: String) -> String:
	var entry := trait_entry(trait_id)
	return str(entry.get("summary", ""))


static func trait_is_positive(trait_id: String) -> bool:
	return str(trait_entry(trait_id).get("kind", "positive")) != "flaw"


static func trait_is_rough(trait_id: String) -> bool:
	var entry := trait_entry(trait_id)
	return str(entry.get("kind", "")) == "flaw" and not bool(entry.get("mild", true))


static func trait_kind_label(trait_id: String) -> String:
	if trait_is_positive(trait_id):
		return "POSITIVE"
	if trait_is_rough(trait_id):
		return "ROUGH FLAW"
	return "MILD FLAW"


static func ordered_traits(person: Dictionary) -> Array:
	var positives: Array = []
	var flaws: Array = []
	var traits_raw: Variant = person.get("traits", []) if typeof(person) == TYPE_DICTIONARY else []
	if typeof(traits_raw) == TYPE_ARRAY:
		for value in (traits_raw as Array):
			var trait_id := str(value)
			if trait_is_positive(trait_id):
				positives.append(trait_id)
			else:
				flaws.append(trait_id)
	var out: Array = []
	out.append_array(positives)
	out.append_array(flaws)
	return out


static func trait_line(trait_id: String) -> String:
	return "%s — %s" % [trait_label(trait_id), trait_summary(trait_id)]


static func trait_lines(person: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for trait_id in ordered_traits(person):
		out.append(trait_line(str(trait_id)))
	return out


static func trait_compact_lines(person: Dictionary) -> String:
	var lines: Array[String] = []
	for trait_id in ordered_traits(person):
		var mark := "+" if trait_is_positive(str(trait_id)) else "!"
		lines.append("%s %s: %s" % [mark, trait_label(str(trait_id)), trait_summary(str(trait_id))])
	return "\n".join(lines)


static func deed_entry(deed_id: String) -> Dictionary:
	var catalog := _deeds_catalog()
	var lookup: Variant = catalog.get("deeds", catalog)
	if typeof(lookup) == TYPE_DICTIONARY and (lookup as Dictionary).has(deed_id):
		var entry: Variant = (lookup as Dictionary)[deed_id]
		if typeof(entry) == TYPE_DICTIONARY:
			return entry as Dictionary
	return {}


static func deed_label(deed_id: String) -> String:
	var entry := deed_entry(deed_id)
	var label := str(entry.get("label", "")).strip_edges()
	return label if label != "" else deed_id.replace("_", " ").capitalize()


static func deed_description(deed_id: String) -> String:
	return str(deed_entry(deed_id).get("description", ""))


static func deed_is_notable(deed_id: String) -> bool:
	return bool(deed_entry(deed_id).get("notable", false))


static func distinct_deed_ids(person: Dictionary) -> Array[String]:
	return DeedsRules.distinct_deed_ids(person)


static func mod_label(mod_id: String, era: String = "") -> String:
	var manifest := _kit_manifest(era)
	var bindings: Variant = manifest.get("mod_bindings", {})
	if typeof(bindings) == TYPE_DICTIONARY and (bindings as Dictionary).has(mod_id):
		var entry: Variant = (bindings as Dictionary)[mod_id]
		if typeof(entry) == TYPE_DICTIONARY:
			var label := str((entry as Dictionary).get("label", "")).strip_edges()
			if label != "":
				return label
	var fallback := {
		"sight": "Sighting", "grip": "Wrapped Grip", "load": "Extra Pouches",
		"care": "Field Dressing", "field": "Wire Gloves", "signal": "Signal Whistle",
	}
	return str(fallback.get(mod_id, mod_id.replace("_", " ").capitalize()))


static func pattern_label(pattern_id: String, era: String = "") -> String:
	var manifest := _kit_manifest(era)
	var bindings: Variant = manifest.get("pattern_bindings", {})
	if typeof(bindings) == TYPE_DICTIONARY:
		for pattern_key in (bindings as Dictionary).keys():
			if str(pattern_key) == pattern_id:
				var entry: Variant = (bindings as Dictionary)[pattern_key]
				if typeof(entry) == TYPE_DICTIONARY:
					var label := str((entry as Dictionary).get("label", "")).strip_edges()
					if label != "":
						return label
	if pattern_id == "":
		return "Unassigned"
	var patterns := _kit_patterns(era)
	var pattern_map: Variant = patterns.get("patterns", {})
	if typeof(pattern_map) == TYPE_DICTIONARY:
		var entry: Variant = (pattern_map as Dictionary).get(pattern_id, {})
		if typeof(entry) == TYPE_DICTIONARY:
			var label := str((entry as Dictionary).get("label", "")).strip_edges()
			if label != "":
				return label
	return pattern_id.replace("_", " ").capitalize()


static func tier_label(tier_id: String, era: String = "") -> String:
	var manifest := _kit_manifest(era)
	var labels: Variant = manifest.get("tier_labels", {})
	if typeof(labels) == TYPE_DICTIONARY and (labels as Dictionary).has(tier_id):
		return str((labels as Dictionary)[tier_id])
	return tier_id.capitalize()


static func recruit_tier_label(tier_id: String, era: String = "") -> String:
	var rules := _rules_catalog(era)
	var recruitment: Variant = rules.get("recruitment", {})
	if typeof(recruitment) == TYPE_DICTIONARY:
		var tiers: Variant = (recruitment as Dictionary).get("tiers", {})
		if typeof(tiers) == TYPE_DICTIONARY and (tiers as Dictionary).has(tier_id):
			var entry: Variant = (tiers as Dictionary)[tier_id]
			if typeof(entry) == TYPE_DICTIONARY:
				return str((entry as Dictionary).get("label", tier_id.capitalize()))
	return tier_id.capitalize()


static func recruit_tier_entry(tier_id: String, era: String = "") -> Dictionary:
	var defs := RecruitmentRules.tier_defs(_rules_catalog(era))
	if not defs.has(tier_id):
		return {}
	var entry: Variant = defs[tier_id]
	return entry as Dictionary if typeof(entry) == TYPE_DICTIONARY else {}


static func side_label(era: String, side: String) -> String:
	if EraContext.has_era(era):
		return EraContext.side_label(era, side)
	return side.replace("_", " ").capitalize()


static func side_short_label(era: String, side: String) -> String:
	if EraContext.has_era(era):
		return EraContext.side_short_label(era, side)
	return side.replace("_", " ").to_upper()


static func side_color(era: String, side: String) -> Color:
	if EraContext.has_era(era):
		return EraContext.side_color(era, side)
	return Color(0.55, 0.50, 0.38, 1.0)


static func era_summary_line(era: String) -> String:
	if not EraContext.has_era(era):
		return era
	var profile := EraContext.profile_for(era)
	var date_label := str(profile.copy_value("date_label", ""))
	var place_label := str(profile.copy_value("place_label", ""))
	var era_badge := str(EraContext.theme_for(era).era_badge).strip_edges()
	var era_short := str(profile.copy_value("era_short_label", era))
	var parts: Array[String] = []
	if era_badge != "":
		parts.append(era_badge.to_upper())
	elif era_short != "":
		parts.append(era_short.to_upper())
	if date_label != "":
		parts.append(date_label)
	if place_label != "":
		parts.append(place_label)
	return " · ".join(parts)


static func signature_label(person: Dictionary) -> String:
	var kit: Variant = person.get("kit", {})
	if typeof(kit) != TYPE_DICTIONARY:
		return ""
	var kit_map: Dictionary = kit as Dictionary
	var pattern_id := str(kit_map.get("pattern_id", ""))
	var tier := str(kit_map.get("tier", "issue"))
	var parts: Array[String] = []
	if pattern_id != "":
		parts.append(pattern_label(pattern_id))
	parts.append(tier_label(tier))
	var wear := int(kit_map.get("wear", 0))
	if wear > 0:
		parts.append("wear %d" % wear)
	return " · ".join(parts)


static func fit_text(person: Dictionary) -> String:
	if typeof(person) != TYPE_DICTIONARY:
		return "FIT · 100 HP"
	if bool(person.get("wounded", false)):
		return "WOUNDED · 70 HP"
	return "FIT · 100 HP"


static func wound_text(person: Dictionary) -> String:
	if typeof(person) != TYPE_DICTIONARY or not bool(person.get("wounded", false)):
		return "FIT"
	return "WOUNDED · 70 HP"


static func record_line(person: Dictionary) -> String:
	var record: Variant = person.get("record", {}) if typeof(person) == TYPE_DICTIONARY else {}
	var record_map: Dictionary = record as Dictionary if typeof(record) == TYPE_DICTIONARY else {}
	return "CONTRACTS %d · EXTRACTED %d · HARD %d · DEEDS %d" % [
		int(record_map.get("contracts", 0)),
		int(record_map.get("extracted", 0)),
		int(record_map.get("hard_extracted", 0)),
		distinct_deed_ids(person).size(),
	]


static func legend_badge(person: Dictionary, era: String = "") -> String:
	var tier := DeedsRules.legend_tier(person, _rules_catalog(era))
	if tier == DeedsRules.LEGEND_TIER_ELECT:
		return "LEGEND-ELECT"
	return tier


static func legend_checklist_text(person: Dictionary, era: String = "") -> String:
	var checklist := DeedsRules.legend_checklist(person, _rules_catalog(era), _deeds_catalog())
	var text_value := "LEGEND ELIGIBILITY — %d/%d extractions · %d/%d distinct deeds · %s notable %s" % [
		int(checklist.get("extractions", 0)), int(checklist.get("extractions_target", 3)),
		int(checklist.get("distinct_deeds", 0)), int(checklist.get("distinct_deeds_target", 3)),
		str(int(checklist.get("notable_deeds", 0))) + "/" + str(int(checklist.get("notable_deeds_target", 1))),
		("✓" if bool(checklist.get("notable_complete", false)) else "✗"),
	]
	if str(checklist.get("next", "")) != "":
		text_value += " — Next: %s" % str(checklist.get("next", ""))
	elif bool(checklist.get("eligible", false)):
		text_value += " — ELIGIBLE"
	return text_value


static func keepsake_label(keepsake_id: String, era: String = "") -> String:
	var rules := _rules_catalog(era)
	var labels: Variant = rules.get("keepsake_labels", {})
	if typeof(labels) == TYPE_DICTIONARY and (labels as Dictionary).has(keepsake_id):
		return str((labels as Dictionary)[keepsake_id])
	return keepsake_id.replace("_", " ").capitalize()


static func fixture_entry(fixture_id: String, era: String = "") -> Dictionary:
	var rules := _rules_catalog(era)
	var legacy: Variant = rules.get("legacy", {})
	if typeof(legacy) == TYPE_DICTIONARY:
		var fixtures: Variant = (legacy as Dictionary).get("fixtures", {})
		if typeof(fixtures) == TYPE_DICTIONARY and (fixtures as Dictionary).has(fixture_id):
			var entry: Variant = (fixtures as Dictionary)[fixture_id]
			if typeof(entry) == TYPE_DICTIONARY:
				return entry as Dictionary
	return {}


static func fixture_ids(era: String = "") -> Array[String]:
	var out: Array[String] = []
	var rules := _rules_catalog(era)
	var legacy: Variant = rules.get("legacy", {})
	if typeof(legacy) == TYPE_DICTIONARY:
		var fixtures: Variant = (legacy as Dictionary).get("fixtures", {})
		if typeof(fixtures) == TYPE_DICTIONARY:
			for key in (fixtures as Dictionary).keys():
				out.append(str(key))
	return out


static func fixture_label(fixture_id: String, era: String = "") -> String:
	var entry := fixture_entry(fixture_id, era)
	var label := str(entry.get("label", "")).strip_edges()
	return label if label != "" else fixture_id.replace("_", " ").capitalize()


static func fixture_cost(fixture_id: String, era: String = "") -> int:
	return int(fixture_entry(fixture_id, era).get("cost", 0))


static func ledger_header(funds: int, roster_count: int, max_roster: int = 3) -> String:
	return "LEDGER £%d · MERCENARIES %d/%d" % [funds, roster_count, max_roster]


static func signed_pounds(amount: int) -> String:
	if amount >= 0:
		return "+£%d" % amount
	return "-£%d" % absi(amount)


static func ledger_kind_label(kind: String) -> String:
	var labels := {
		"contract_extracted": "Contract fee",
		"contract_not_extracted": "Contract not extracted",
		"contract_killed": "Killed in action",
		"wound_treatment": "Wound treatment",
		"veteran_pension": "Veteran pension",
		"legend_pension": "Legend pension",
		"benevolent_fund": "Benevolent Fund",
		"legacy_fixture": "Legacy fixture",
		"emergency_volunteer_intake": "Emergency volunteer intake",
		"recruitment_notice": "Recruitment notice",
		"field_mod": "Field mod",
	}
	return str(labels.get(kind, kind.replace("_", " ").capitalize()))


static func ledger_entry_line(entry: Dictionary) -> String:
	var amount := int(entry.get("amount", 0))
	var kind := str(entry.get("kind", ""))
	var line := "%s  %s" % [ledger_kind_label(kind), signed_pounds(amount)]
	if entry.has("tier") and str(entry.get("tier", "")) != "":
		line += " (%s)" % recruit_tier_label(str(entry.get("tier", "")))
	if amount == 0:
		line = ledger_kind_label(kind)
	return line


static func journal_entry_line(entry: Dictionary) -> String:
	var event := str(entry.get("event", "event")).to_upper()
	var data: Variant = entry.get("data", {})
	var detail := ""
	if typeof(data) == TYPE_DICTIONARY:
		var data_map: Dictionary = data as Dictionary
		var parts: Array[String] = []
		for key in ["result", "deployed_name", "mission_id", "contract_id", "ledger_delta"]:
			if data_map.has(key) and str(data_map[key]) != "":
				parts.append(str(data_map[key]))
		detail = " · ".join(parts)
	if detail != "":
		return "%s — %s" % [event, detail]
	return event


static func soft_labels_text(labels: Array) -> String:
	var parts: Array[String] = []
	for label in labels:
		var text_value := str(label).strip_edges()
		if text_value != "" and not parts.has(text_value):
			parts.append(text_value)
	return " / ".join(parts)


static func ordered_capabilities(capabilities: Dictionary) -> Array:
	var order: Array[String] = []
	var patterns := _kit_patterns()
	var caps_raw: Variant = patterns.get("capabilities", {})
	if typeof(caps_raw) == TYPE_DICTIONARY:
		for key in (caps_raw as Dictionary).keys():
			order.append(str(key))
	if order.is_empty():
		order = ["assault", "overwatch", "precision", "breach", "recon", "signal", "aid", "melee", "reach", "shield", "formation", "armor", "stealth", "supply"]
	var sorted_out: Array = []
	for cap in order:
		if capabilities.has(cap):
			sorted_out.append(cap)
	for key in capabilities.keys():
		if not sorted_out.has(str(key)):
			sorted_out.append(str(key))
	return sorted_out


static func capability_label(cap: String) -> String:
	var patterns := _kit_patterns()
	var caps_raw: Variant = patterns.get("capabilities", {})
	if typeof(caps_raw) == TYPE_DICTIONARY and (caps_raw as Dictionary).has(cap):
		var entry: Variant = (caps_raw as Dictionary)[cap]
		if typeof(entry) == TYPE_DICTIONARY:
			var label := str((entry as Dictionary).get("label", "")).strip_edges()
			if label != "":
				return label
	return cap.replace("_", " ").capitalize()


static func capability_chips(capabilities: Dictionary, threshold: float = 1.0) -> Array[String]:
	var out: Array[String] = []
	for cap in ordered_capabilities(capabilities):
		var value := float(capabilities.get(cap, 0.0))
		if value + 1e-9 < threshold:
			continue
		var display := str(int(round(value))) if absf(value - roundf(value)) < 0.01 else "%.2f" % value
		out.append("%s %s" % [capability_label(cap).to_upper(), display])
	return out
