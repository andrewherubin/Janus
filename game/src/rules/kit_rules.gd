class_name KitRules
extends RefCounted

## Pure deterministic kit pattern, capability and era-manifest rules.
## Mirrors Python game/src/core/kit_patterns.py exactly: shared catalog
## validation, manifest/recipe validation, capability clamp math 75-125,
## kit resolution, soft labels and the advisory coverage board. All era data
## is passed in as plain dictionaries loaded from JSON; no era ids, item ids
## or labels are hardcoded here.

const PATTERNS_SCHEMA := "janus-kit-patterns-v1"
const ERA_KIT_SCHEMA := "janus-era-kit-v1"

const CAPABILITIES: Array[String] = [
	"assault", "overwatch", "precision", "breach", "recon", "signal", "aid",
	"melee", "reach", "shield", "formation", "armor", "stealth", "supply",
]
const CAPABILITY_COUNT := 14
const MOD_FAMILY_IDS: Array[String] = ["sight", "grip", "load", "care", "field", "signal"]
const MOD_FAMILY_COUNT := 6
const PATTERN_IDS: Array[String] = [
	"line", "marksman", "heavy", "skirmisher", "sapper", "signaller", "medic",
	"shield_anchor", "reach", "duelist",
]
const PATTERN_COUNT := 10
const CREW_TASK_IDS: Array[String] = [
	"hold_lane", "assault_point", "pick_target", "breach_obstacle", "scout_route",
	"call_support", "treat_casualty", "break_formation", "resupply",
]
const CREW_TASK_TEMPLATE_COUNT := 9
const TIERS: Array[String] = ["issue", "veteran", "signature"]
const GENERIC_SOURCES: Array[String] = ["baseline", "field_store", "prop", "aid_post"]
const BLACK_POWDER_POLICIES: Array[String] = ["none", "siege_only", "issue"]

const MIN_KIT_ITEMS := 3
const MAX_KIT_ITEMS := 7
const MAX_MODS := 2
const MAX_TRAITS := 3
const RATING_MIN := 0
const RATING_MAX := 6
const MODIFIER_SCALE := 100
const MODIFIER_FACTOR_MIN := 75
const MODIFIER_FACTOR_MAX := 125
const BALANCE_MAX_TOTAL_GAIN := 0.20
const BALANCE_MAX_DOMAIN_GAIN := 1
const ITEM_KINDS: Array[String] = ["weapon", "gear", "upgrade", "protection"]
const SLOT_ROLES: Array[String] = ["main", "offhand", "protection", "utility", "upgrade"]
const RECIPES_FIELDS: Array[String] = ["pattern_id", "tier", "mods", "wear"]

const DEFAULT_MOD_FAMILY_MODIFIERS := {
	"sight": {"precision": 115},
	"grip": {"melee": 112, "overwatch": 106},
	"load": {"supply": 115, "armor": 108},
	"care": {"aid": 115},
	"field": {"breach": 115, "stealth": 108},
	"signal": {"signal": 115},
}

const SHARED_TRAITS := {
	"steady_nerves": {"kind": "positive", "modifiers": {"precision": 110, "overwatch": 110}, "grants": {}},
	"keen_eye": {"kind": "positive", "modifiers": {"precision": 108, "recon": 115}, "grants": {}},
	"strong_back": {"kind": "positive", "modifiers": {"armor": 112, "supply": 108}, "grants": {}},
	"quick_hands": {"kind": "positive", "modifiers": {"melee": 110, "supply": 108}, "grants": {}},
	"iron_gut": {"kind": "positive", "modifiers": {"overwatch": 110, "formation": 110, "shield": 108}, "grants": {}},
	"field_wise": {"kind": "positive", "modifiers": {"breach": 112, "stealth": 108, "recon": 105}, "grants": {}},
	"gentle_hands": {"kind": "positive", "modifiers": {"aid": 118}, "grants": {}},
	"stretcher_bearer": {"kind": "positive", "modifiers": {"aid": 110}, "grants": {"aid": 2}},
	"swift_step": {"kind": "positive", "modifiers": {"stealth": 110, "assault": 105}, "grants": {}},
	"short_sighted": {"kind": "flaw", "modifiers": {"precision": 88, "recon": 90}, "grants": {}},
	"hard_of_hearing": {"kind": "flaw", "modifiers": {"signal": 90, "recon": 85}, "grants": {}},
	"game_leg": {"kind": "flaw", "modifiers": {"stealth": 88, "assault": 92}, "grants": {}},
	"by_the_book": {"kind": "flaw", "modifiers": {"overwatch": 106, "assault": 90}, "grants": {}},
	"green": {"kind": "flaw", "modifiers": {"formation": 88, "overwatch": 90}, "grants": {}},
	"shaky_hands": {"kind": "flaw", "modifiers": {"precision": 88, "melee": 90}, "grants": {}},
	"loud_footed": {"kind": "flaw", "modifiers": {"stealth": 80, "recon": 90}, "grants": {}},
}


static func _is_number(value: Variant) -> bool:
	if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
		return true
	return false


static func _is_int(value: Variant) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	if typeof(value) == TYPE_FLOAT:
		var number := float(value)
		return is_finite(number) and number == floorf(number)
	return false


static func _fail_dict(message: String) -> Dictionary:
	return {"error": message}


static func _unique_strings(value: Variant, label: String, non_empty: bool = true, allowed: Array = []) -> Variant:
	if typeof(value) != TYPE_ARRAY:
		return _fail_dict("%s must be a list" % label)
	var items: Array = value as Array
	if non_empty and items.is_empty():
		return _fail_dict("%s must be a non-empty list" % label)
	var out: Array[String] = []
	for raw in items:
		if typeof(raw) != TYPE_STRING or str(raw).strip_edges().is_empty():
			return _fail_dict("%s entries must be non-empty strings" % label)
		var item := str(raw)
		if out.has(item):
			return _fail_dict("%s contains duplicate %s" % [label, item])
		if not allowed.is_empty() and not allowed.has(item):
			return _fail_dict("%s has unknown entry %s" % [label, item])
		out.append(item)
	return out


static func _exact_keys(mapping: Dictionary, allowed: Array, label: String) -> String:
	for raw_key in mapping.keys():
		if not allowed.has(str(raw_key)):
			return "%s has unknown field(s): %s" % [label, str(raw_key)]
	for key in allowed:
		if not mapping.has(str(key)):
			return "%s missing field(s): %s" % [label, str(key)]
	return ""


static func validate_patterns(data: Variant) -> Array[String]:
	var errors: Array[String] = []
	if typeof(data) != TYPE_DICTIONARY:
		errors.append("kit patterns must be an object")
		return errors
	var doc: Dictionary = data as Dictionary
	var allowed := [
		"schema", "capability_count", "mod_family_count", "pattern_count",
		"crew_task_template_count", "kit_tiers", "tier_caps", "capability_rating_range",
		"modifier_scale", "modifier_factor_clamp", "min_kit_items", "max_kit_items",
		"max_mods_per_kit", "max_traits", "black_powder_policies", "generic_sources",
		"capabilities", "mod_families", "patterns", "crew_task_templates",
	]
	var key_error := _exact_keys(doc, allowed, "kit patterns")
	if not key_error.is_empty():
		errors.append(key_error)
		return errors
	if str(doc.get("schema", "")) != PATTERNS_SCHEMA:
		errors.append("kit patterns schema must be %s" % PATTERNS_SCHEMA)
	for entry in [
		["capability_count", CAPABILITY_COUNT], ["mod_family_count", MOD_FAMILY_COUNT],
		["pattern_count", PATTERN_COUNT], ["crew_task_template_count", CREW_TASK_TEMPLATE_COUNT],
		["modifier_scale", MODIFIER_SCALE], ["min_kit_items", MIN_KIT_ITEMS],
		["max_kit_items", MAX_KIT_ITEMS], ["max_mods_per_kit", MAX_MODS], ["max_traits", MAX_TRAITS],
	]:
		if not _is_int(doc.get(entry[0])) or int(doc.get(entry[0])) != int(entry[1]):
			errors.append("kit patterns %s must be %d" % [entry[0], int(entry[1])])
	if not (doc.get("kit_tiers") is Array) or (doc.get("kit_tiers") as Array) != TIERS:
		errors.append("kit patterns kit_tiers mismatch")
	if not (doc.get("black_powder_policies") is Array) or (doc.get("black_powder_policies") as Array) != BLACK_POWDER_POLICIES:
		errors.append("kit patterns black_powder_policies mismatch")
	if not (doc.get("generic_sources") is Array) or (doc.get("generic_sources") as Array) != GENERIC_SOURCES:
		errors.append("kit patterns generic_sources mismatch")
	var rating_range: Variant = doc.get("capability_rating_range")
	if typeof(rating_range) != TYPE_ARRAY or (rating_range as Array).size() != 2 or int((rating_range as Array)[0]) != 0 or int((rating_range as Array)[1]) != 6:
		errors.append("kit patterns capability_rating_range must be [0, 6]")
	var clamp_range: Variant = doc.get("modifier_factor_clamp")
	if typeof(clamp_range) != TYPE_ARRAY or (clamp_range as Array).size() != 2 or int((clamp_range as Array)[0]) != 75 or int((clamp_range as Array)[1]) != 125:
		errors.append("kit patterns modifier_factor_clamp must be [75, 125]")
	var tier_caps: Variant = doc.get("tier_caps", {})
	if typeof(tier_caps) != TYPE_DICTIONARY:
		errors.append("kit patterns tier_caps must be an object")
	else:
		var tc: Dictionary = tier_caps as Dictionary
		if absf(float(tc.get("max_tier_total_gain", -1.0)) - BALANCE_MAX_TOTAL_GAIN) > 1e-9:
			errors.append("kit patterns tier_caps max_tier_total_gain must be 0.20")
		if not _is_int(tc.get("max_tier_domain_gain")) or int(tc.get("max_tier_domain_gain")) != BALANCE_MAX_DOMAIN_GAIN:
			errors.append("kit patterns tier_caps max_tier_domain_gain must be 1")
	var capabilities: Variant = doc.get("capabilities", null)
	if typeof(capabilities) != TYPE_ARRAY or (capabilities as Array).size() != CAPABILITY_COUNT:
		errors.append("kit patterns capabilities must define 14 entries")
	else:
		var seen_caps: Array[String] = []
		for index in range((capabilities as Array).size()):
			var raw: Variant = (capabilities as Array)[index]
			if typeof(raw) != TYPE_DICTIONARY:
				errors.append("capability[%d] must be an object" % index)
				continue
			var entry: Dictionary = raw as Dictionary
			var e := _exact_keys(entry, ["id", "label", "kind"], "capability[%d]" % index)
			if not e.is_empty():
				errors.append(e)
				continue
			for field in ["id", "label", "kind"]:
				if typeof(entry.get(field)) != TYPE_STRING or str(entry.get(field)).strip_edges().is_empty():
					errors.append("capability[%d] missing non-empty %s" % [index, field])
			var cap_id := str(entry.get("id", ""))
			if seen_caps.has(cap_id):
				errors.append("duplicate capability %s" % cap_id)
			seen_caps.append(cap_id)
		for cap_id in CAPABILITIES:
			if not seen_caps.has(cap_id):
				errors.append("kit patterns missing capability %s" % cap_id)
	var families: Variant = doc.get("mod_families", null)
	if typeof(families) != TYPE_DICTIONARY:
		errors.append("kit patterns mod_families must be an object")
	else:
		var fam_dict: Dictionary = families as Dictionary
		for family_id in MOD_FAMILY_IDS:
			if not fam_dict.has(family_id):
				errors.append("kit patterns missing mod family %s" % family_id)
				continue
			var raw_family: Variant = fam_dict[family_id]
			if typeof(raw_family) != TYPE_DICTIONARY:
				errors.append("mod family %s must be an object" % family_id)
				continue
			var family: Dictionary = raw_family as Dictionary
			var fe := _exact_keys(family, ["id", "label", "modifiers", "summary"], "mod family %s" % family_id)
			if not fe.is_empty():
				errors.append(fe)
				continue
			if str(family.get("id", "")) != family_id:
				errors.append("mod family %s id mismatch" % family_id)
			for field in ["label", "summary"]:
				if typeof(family.get(field)) != TYPE_STRING or str(family.get(field)).strip_edges().is_empty():
					errors.append("mod family %s %s invalid" % [family_id, field])
			if typeof(family.get("modifiers")) != TYPE_DICTIONARY or (family.get("modifiers") as Dictionary).is_empty():
				errors.append("mod family %s modifiers invalid" % family_id)
			else:
				for cap in (family.get("modifiers") as Dictionary).keys():
					var percent: Variant = (family.get("modifiers") as Dictionary)[cap]
					if not CAPABILITIES.has(str(cap)) or not _is_int(percent) or int(percent) <= 0:
						errors.append("mod family %s modifier invalid" % family_id)
		for raw_key in fam_dict.keys():
			if not MOD_FAMILY_IDS.has(str(raw_key)):
				errors.append("kit patterns unknown mod family %s" % str(raw_key))
	var patterns: Variant = doc.get("patterns", null)
	if typeof(patterns) != TYPE_DICTIONARY:
		errors.append("kit patterns patterns must be an object")
	else:
		var pat_dict: Dictionary = patterns as Dictionary
		for pattern_id in PATTERN_IDS:
			if not pat_dict.has(pattern_id):
				errors.append("kit patterns missing pattern %s" % pattern_id)
				continue
			var raw_pattern: Variant = pat_dict[pattern_id]
			if typeof(raw_pattern) != TYPE_DICTIONARY:
				errors.append("pattern %s must be an object" % pattern_id)
				continue
			var pattern: Dictionary = raw_pattern as Dictionary
			var pe := _exact_keys(pattern, ["id", "label", "summary", "core_caps", "core_any", "default_mods"], "pattern %s" % pattern_id)
			if not pe.is_empty():
				errors.append(pe)
				continue
			if str(pattern.get("id", "")) != pattern_id:
				errors.append("pattern %s id mismatch" % pattern_id)
			for field in ["label", "summary"]:
				if typeof(pattern.get(field)) != TYPE_STRING or str(pattern.get(field)).strip_edges().is_empty():
					errors.append("pattern %s %s invalid" % [pattern_id, field])
			if typeof(pattern.get("core_caps")) != TYPE_DICTIONARY or (pattern.get("core_caps") as Dictionary).is_empty():
				errors.append("pattern %s core_caps invalid" % pattern_id)
			else:
				for cap in (pattern.get("core_caps") as Dictionary).keys():
					var minimum: Variant = (pattern.get("core_caps") as Dictionary)[cap]
					if not CAPABILITIES.has(str(cap)) or not _is_int(minimum) or int(minimum) < 1 or int(minimum) > RATING_MAX:
						errors.append("pattern %s core_caps invalid" % pattern_id)
			if typeof(pattern.get("core_any")) != TYPE_ARRAY:
				errors.append("pattern %s core_any invalid" % pattern_id)
			else:
				for alternative in (pattern.get("core_any") as Array):
					if typeof(alternative) != TYPE_DICTIONARY or (alternative as Dictionary).is_empty():
						errors.append("pattern %s core_any entry invalid" % pattern_id)
			var affinity: Array = []
			affinity.append_array(CAPABILITIES)
			affinity.append_array(MOD_FAMILY_IDS)
			var default_mods_result: Variant = _unique_strings(pattern.get("default_mods"), "pattern %s default_mods" % pattern_id, true, affinity)
			if typeof(default_mods_result) == TYPE_DICTIONARY:
				errors.append(str((default_mods_result as Dictionary).get("error", "pattern default_mods invalid")))
		for raw_key in pat_dict.keys():
			if not PATTERN_IDS.has(str(raw_key)):
				errors.append("kit patterns unknown pattern %s" % str(raw_key))
	var templates: Variant = doc.get("crew_task_templates", null)
	if typeof(templates) != TYPE_DICTIONARY:
		errors.append("kit patterns crew_task_templates must be an object")
	else:
		var tpl_dict: Dictionary = templates as Dictionary
		for task_id in CREW_TASK_IDS:
			if not tpl_dict.has(task_id):
				errors.append("kit patterns missing crew task template %s" % task_id)
				continue
			var raw_task: Variant = tpl_dict[task_id]
			if typeof(raw_task) != TYPE_DICTIONARY:
				errors.append("crew task template %s must be an object" % task_id)
				continue
			var task: Dictionary = raw_task as Dictionary
			var te := _exact_keys(task, ["id", "purpose", "default_caps", "fallback_model"], "crew task template %s" % task_id)
			if not te.is_empty():
				errors.append(te)
				continue
			if str(task.get("id", "")) != task_id or str(task.get("fallback_model", "")) != "generic_slower":
				errors.append("crew task template %s values invalid" % task_id)
			if typeof(task.get("purpose")) != TYPE_STRING or str(task.get("purpose")).strip_edges().is_empty():
				errors.append("crew task template %s purpose invalid" % task_id)
			var caps_result: Variant = _unique_strings(task.get("default_caps"), "crew task template %s default_caps" % task_id, true, CAPABILITIES)
			if typeof(caps_result) == TYPE_DICTIONARY:
				errors.append(str((caps_result as Dictionary).get("error", "crew task template caps invalid")))
		for raw_key in tpl_dict.keys():
			if not CREW_TASK_IDS.has(str(raw_key)):
				errors.append("kit patterns unknown crew task template %s" % str(raw_key))
	return errors


static func _trait_specs(trait_catalog: Variant = null) -> Dictionary:
	var specs: Dictionary = {}
	if trait_catalog == null:
		for trait_id in SHARED_TRAITS.keys():
			var spec: Dictionary = SHARED_TRAITS[trait_id]
			specs[trait_id] = {
				"modifiers": (spec["modifiers"] as Dictionary).duplicate(true),
				"grants": (spec["grants"] as Dictionary).duplicate(true),
			}
		return specs
	var doc: Variant = trait_catalog
	if typeof(doc) == TYPE_CALLABLE:
		doc = (doc as Callable).call()
	if typeof(doc) != TYPE_DICTIONARY:
		return specs
	var root: Dictionary = doc as Dictionary
	var raw_traits: Variant = root.get("traits", root)
	if typeof(raw_traits) == TYPE_DICTIONARY:
		for trait_id in (raw_traits as Dictionary).keys():
			if str(trait_id) == "schema":
				continue
			var entry: Variant = (raw_traits as Dictionary)[trait_id]
			if typeof(entry) != TYPE_DICTIONARY:
				continue
			var entry_dict: Dictionary = entry as Dictionary
			specs[str(trait_id)] = {
				"modifiers": (entry_dict.get("capability_modifiers", entry_dict.get("modifiers", {})) as Dictionary).duplicate(true),
				"grants": (entry_dict.get("capability_grants", entry_dict.get("grants", {})) as Dictionary).duplicate(true),
			}
	elif typeof(raw_traits) == TYPE_ARRAY:
		for raw_entry in (raw_traits as Array):
			if typeof(raw_entry) != TYPE_DICTIONARY:
				continue
			var entry_dict: Dictionary = raw_entry as Dictionary
			var trait_id := str(entry_dict.get("id", ""))
			if trait_id.is_empty():
				continue
			specs[trait_id] = {
				"modifiers": (entry_dict.get("capability_modifiers", entry_dict.get("modifiers", {})) as Dictionary).duplicate(true),
				"grants": (entry_dict.get("capability_grants", entry_dict.get("grants", {})) as Dictionary).duplicate(true),
			}
	return specs


static func _mod_family_modifiers(patterns: Variant = null) -> Dictionary:
	var out: Dictionary = {}
	if patterns == null:
		for family_id in DEFAULT_MOD_FAMILY_MODIFIERS.keys():
			out[family_id] = (DEFAULT_MOD_FAMILY_MODIFIERS[family_id] as Dictionary).duplicate(true)
		return out
	if typeof(patterns) != TYPE_DICTIONARY:
		return out
	var doc: Dictionary = patterns as Dictionary
	var families: Variant = doc.get("mod_families", {})
	if typeof(families) != TYPE_DICTIONARY:
		return out
	for family_id in MOD_FAMILY_IDS:
		if not (families as Dictionary).has(family_id):
			continue
		var entry: Variant = (families as Dictionary)[family_id]
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var modifiers: Variant = (entry as Dictionary).get("modifiers", {})
		if typeof(modifiers) == TYPE_DICTIONARY:
			var converted: Dictionary = {}
			for cap in (modifiers as Dictionary).keys():
				converted[str(cap)] = int((modifiers as Dictionary)[cap])
			out[family_id] = converted
	return out


static func _pattern_defs(patterns: Variant = null) -> Dictionary:
	var out: Dictionary = {}
	if patterns == null or typeof(patterns) != TYPE_DICTIONARY:
		return out
	var raw: Variant = (patterns as Dictionary).get("patterns", {})
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	for key in (raw as Dictionary).keys():
		if typeof((raw as Dictionary)[key]) == TYPE_DICTIONARY:
			out[str(key)] = ((raw as Dictionary)[key] as Dictionary).duplicate(true)
	return out


static func validate_trait_catalog(catalog: Variant, capability_ids: Array = []) -> Dictionary:
	var doc: Variant = catalog
	if typeof(doc) == TYPE_CALLABLE:
		doc = (doc as Callable).call()
	if typeof(doc) != TYPE_DICTIONARY:
		return _fail_dict("trait catalog must be an object")
	var root: Dictionary = doc as Dictionary
	var raw_traits: Variant = root.get("traits", root)
	var entries: Array = []
	if typeof(raw_traits) == TYPE_DICTIONARY:
		for trait_id in (raw_traits as Dictionary).keys():
			if str(trait_id) == "schema":
				continue
			var raw_entry: Variant = (raw_traits as Dictionary)[trait_id]
			if typeof(raw_entry) != TYPE_DICTIONARY:
				return _fail_dict("trait %s must be an object" % str(trait_id))
			var merged: Dictionary = (raw_entry as Dictionary).duplicate(true)
			if not merged.has("id"):
				merged["id"] = str(trait_id)
			entries.append(merged)
	elif typeof(raw_traits) == TYPE_ARRAY:
		entries = raw_traits as Array
	else:
		return _fail_dict("trait catalog traits must be a map or list")
	var allowed_caps: Array = []
	allowed_caps.append_array(CAPABILITIES if capability_ids.is_empty() else capability_ids)
	var domains: Dictionary = {}
	var kinds: Dictionary = {}
	for raw in entries:
		if typeof(raw) != TYPE_DICTIONARY:
			return _fail_dict("trait entries must be objects")
		var entry: Dictionary = raw as Dictionary
		var trait_id := str(entry.get("id", ""))
		if trait_id.strip_edges().is_empty():
			return _fail_dict("trait missing non-empty id")
		if domains.has(trait_id):
			return _fail_dict("duplicate trait id %s" % trait_id)
		var kind := str(entry.get("kind", ""))
		if kind != "positive" and kind != "flaw":
			return _fail_dict("trait %s kind must be positive or flaw" % trait_id)
		if typeof(entry.get("label")) != TYPE_STRING or str(entry.get("label")).strip_edges().is_empty():
			return _fail_dict("trait %s missing label" % trait_id)
		var modifiers: Variant = entry.get("capability_modifiers", entry.get("modifiers", {}))
		var grants: Variant = entry.get("capability_grants", entry.get("grants", {}))
		if typeof(modifiers) != TYPE_DICTIONARY or typeof(grants) != TYPE_DICTIONARY:
			return _fail_dict("trait %s modifiers/grants must be objects" % trait_id)
		if (modifiers as Dictionary).is_empty() and (grants as Dictionary).is_empty():
			return _fail_dict("trait %s must modify or grant a capability" % trait_id)
		var domain_set: Array[String] = []
		for cap in (modifiers as Dictionary).keys():
			if not allowed_caps.has(str(cap)):
				return _fail_dict("trait %s unknown capability %s" % [trait_id, str(cap)])
			var percent: Variant = (modifiers as Dictionary)[cap]
			if not _is_int(percent) or int(percent) <= 0:
				return _fail_dict("trait %s modifier invalid" % trait_id)
			if not domain_set.has(str(cap)):
				domain_set.append(str(cap))
		for cap in (grants as Dictionary).keys():
			if not allowed_caps.has(str(cap)):
				return _fail_dict("trait %s unknown capability %s" % [trait_id, str(cap)])
			var grant: Variant = (grants as Dictionary)[cap]
			if not _is_number(grant) or float(grant) < 0.0:
				return _fail_dict("trait %s grant invalid" % trait_id)
			if not domain_set.has(str(cap)):
				domain_set.append(str(cap))
		domain_set.sort()
		domains[trait_id] = domain_set
		kinds[trait_id] = kind
	if domains.size() != SHARED_TRAITS.size():
		return _fail_dict("trait catalog must define the 16 canonical shared traits")
	for trait_id in SHARED_TRAITS.keys():
		if not domains.has(trait_id):
			return _fail_dict("trait catalog missing %s" % trait_id)
		if str(kinds[trait_id]) != str((SHARED_TRAITS[trait_id] as Dictionary).get("kind", "")):
			return _fail_dict("trait %s kind mismatch" % trait_id)
	var result: Dictionary = {}
	for trait_id in SHARED_TRAITS.keys():
		result[trait_id] = (domains[trait_id] as Array).duplicate(true)
	return result


static func validate_traits(trait_ids: Variant, trait_catalog: Variant = null) -> Variant:
	var ids_result: Variant = _unique_strings(trait_ids, "traits", false)
	if typeof(ids_result) == TYPE_DICTIONARY:
		return ids_result
	var ids: Array = ids_result as Array
	if ids.size() > MAX_TRAITS:
		return _fail_dict("traits may contain at most %d entries" % MAX_TRAITS)
	var specs := _trait_specs(trait_catalog)
	for trait_id in ids:
		if not specs.has(str(trait_id)):
			return _fail_dict("unknown trait %s" % str(trait_id))
	return ids


static func is_pattern_deployable(pattern_id: String, manifest: Dictionary) -> bool:
	var supported: Array = manifest.get("supported_patterns", []) as Array
	if supported.has(pattern_id):
		return true
	var fallbacks: Variant = manifest.get("pattern_fallbacks", {})
	if typeof(fallbacks) == TYPE_DICTIONARY and (fallbacks as Dictionary).has(pattern_id):
		var target := str((fallbacks as Dictionary)[pattern_id])
		return supported.has(target)
	return false


static func validate_recipe(recipe: Variant, patterns: Variant = null, manifest: Variant = null, trait_ids: Variant = null, era_id: String = "", side: String = "") -> Variant:
	if typeof(recipe) != TYPE_DICTIONARY:
		return _fail_dict("kit recipe must be an object")
	var mapping: Dictionary = recipe as Dictionary
	for raw_key in mapping.keys():
		if not RECIPES_FIELDS.has(str(raw_key)):
			return _fail_dict("kit recipe stores forbidden concrete/unknown fields: %s" % str(raw_key))
	for key in RECIPES_FIELDS:
		if not mapping.has(key):
			return _fail_dict("kit recipe missing field(s): %s" % key)
	var pattern_id := str(mapping.get("pattern_id", ""))
	if pattern_id.strip_edges().is_empty():
		return _fail_dict("kit recipe missing pattern_id")
	var tier := str(mapping.get("tier", ""))
	if not TIERS.has(tier):
		return _fail_dict("unknown tier %s" % tier)
	if not _is_int(mapping.get("wear")) or int(mapping.get("wear")) < 0:
		return _fail_dict("kit recipe wear must be a non-negative integer")
	var mods_result: Variant = _unique_strings(mapping.get("mods"), "kit recipe mods", false)
	if typeof(mods_result) == TYPE_DICTIONARY:
		return mods_result
	var mods: Array = mods_result as Array
	if mods.size() > MAX_MODS:
		return _fail_dict("kit recipe may carry at most %d bonded mods" % MAX_MODS)
	for mod_id in mods:
		if not MOD_FAMILY_IDS.has(str(mod_id)):
			return _fail_dict("unknown mod family %s" % str(mod_id))
	var pattern_ids: Array = []
	pattern_ids.append_array(PATTERN_IDS)
	if patterns != null:
		var defs := _pattern_defs(patterns)
		pattern_ids = []
		for key in defs.keys():
			pattern_ids.append(str(key))
	if not pattern_ids.has(pattern_id):
		return _fail_dict("unknown pattern %s" % pattern_id)
	if trait_ids != null:
		var traits_result: Variant = validate_traits(trait_ids)
		if typeof(traits_result) == TYPE_DICTIONARY:
			return traits_result
	if manifest != null:
		if typeof(manifest) != TYPE_DICTIONARY:
			return _fail_dict("era kit manifest must be an object")
		var doc: Dictionary = manifest as Dictionary
		var manifest_era := str(doc.get("era_id", ""))
		if manifest_era.strip_edges().is_empty():
			return _fail_dict("era kit manifest missing era_id")
		if not era_id.is_empty() and era_id != manifest_era:
			return _fail_dict("kit recipe era %s does not match manifest era %s" % [era_id, manifest_era])
		var sides_result: Variant = _unique_strings(doc.get("sides"), "era kit manifest sides", true)
		if typeof(sides_result) == TYPE_DICTIONARY:
			return sides_result
		if not side.is_empty() and not (sides_result as Array).has(side):
			return _fail_dict("unknown side %s for era %s" % [side, manifest_era])
		if not is_pattern_deployable(pattern_id, doc):
			return _fail_dict("pattern %s is not supported in era %s" % [pattern_id, manifest_era])
		var mod_bindings: Variant = doc.get("mod_bindings", {})
		if typeof(mod_bindings) != TYPE_DICTIONARY:
			return _fail_dict("era kit manifest mod_bindings must be an object")
		for mod_id in mods:
			if not (mod_bindings as Dictionary).has(str(mod_id)):
				return _fail_dict("mod family %s has no binding in era %s" % [str(mod_id), manifest_era])
	return {
		"pattern_id": pattern_id,
		"tier": tier,
		"mods": mods,
		"wear": int(mapping.get("wear")),
	}


static func combine_modifier_percent(factors: Array) -> Variant:
	if factors.is_empty():
		return MODIFIER_SCALE
	var product := 1
	for factor in factors:
		if not _is_int(factor) or int(factor) <= 0:
			return _fail_dict("modifier factors must be positive integers")
		product *= int(factor)
	var denominator := 1
	for index in range(factors.size() - 1):
		denominator *= MODIFIER_SCALE
	var factor_pct := int(floor(float(product) / float(denominator)))
	if factor_pct < MODIFIER_FACTOR_MIN:
		return MODIFIER_FACTOR_MIN
	if factor_pct > MODIFIER_FACTOR_MAX:
		return MODIFIER_FACTOR_MAX
	return factor_pct


static func effective_rating(base: Variant, factor_pct: Variant) -> Variant:
	if not _is_number(base) or not _is_int(factor_pct):
		return _fail_dict("effective_rating expects numeric base and integer factor")
	var rounded_hundredths := int(floor(float(base) * float(int(factor_pct)) + 0.5))
	return float(rounded_hundredths) / 100.0


static func threshold_met(base: Variant, factor_pct: Variant, threshold: Variant) -> Variant:
	if not _is_number(base) or not _is_number(threshold) or not _is_int(factor_pct):
		return _fail_dict("threshold_met expects numeric arguments")
	return float(base) * float(int(factor_pct)) >= float(threshold) * float(MODIFIER_SCALE) - 1e-9


static func _apply_capability_factors(base_capabilities: Dictionary, trait_specs: Array, mod_modifiers: Array) -> Variant:
	var base_with_grants: Dictionary = {}
	for cap in CAPABILITIES:
		var value: Variant = base_capabilities.get(cap, 0)
		if not _is_number(value):
			return _fail_dict("base capability %s must be numeric" % cap)
		base_with_grants[cap] = int(value)
	for raw_spec in trait_specs:
		var spec: Dictionary = raw_spec as Dictionary
		var grants: Dictionary = spec.get("grants", {}) as Dictionary
		for cap in grants.keys():
			if not CAPABILITIES.has(str(cap)):
				return _fail_dict("unknown granted capability %s" % str(cap))
			base_with_grants[str(cap)] = maxi(int(base_with_grants[str(cap)]), int(grants[cap]))
	var factor_inputs: Dictionary = {}
	for cap in CAPABILITIES:
		factor_inputs[cap] = []
	for raw_spec in trait_specs:
		var spec: Dictionary = raw_spec as Dictionary
		var modifiers: Dictionary = spec.get("modifiers", {}) as Dictionary
		for cap in modifiers.keys():
			if not CAPABILITIES.has(str(cap)):
				return _fail_dict("unknown modified capability %s" % str(cap))
			(factor_inputs[str(cap)] as Array).append(int(modifiers[cap]))
	for raw_modifiers in mod_modifiers:
		var modifiers: Dictionary = raw_modifiers as Dictionary
		for cap in modifiers.keys():
			if not CAPABILITIES.has(str(cap)):
				return _fail_dict("unknown modified capability %s" % str(cap))
			(factor_inputs[str(cap)] as Array).append(int(modifiers[cap]))
	var factors: Dictionary = {}
	var effective: Dictionary = {}
	for cap in CAPABILITIES:
		var factor_result: Variant = combine_modifier_percent(factor_inputs[cap] as Array)
		if typeof(factor_result) == TYPE_DICTIONARY:
			return factor_result
		var factor_pct := int(factor_result)
		factors[cap] = factor_pct
		effective[cap] = float(int(floor(float(int(base_with_grants[cap])) * float(factor_pct) + 0.5))) / 100.0
	return {
		"base_with_grants": base_with_grants,
		"effective_capabilities": effective,
		"factor_pct": factors,
	}


static func apply_trait_modifiers(base_capabilities: Dictionary, trait_ids: Variant, mod_ids: Variant = [], patterns: Variant = null, trait_catalog: Variant = null) -> Dictionary:
	var traits_result: Variant = validate_traits(trait_ids, trait_catalog)
	if typeof(traits_result) == TYPE_DICTIONARY:
		return traits_result
	var ids: Array = traits_result as Array
	var mods_result: Variant = _unique_strings(mod_ids, "mods", false)
	if typeof(mods_result) == TYPE_DICTIONARY:
		return mods_result
	var mod_list: Array = mods_result as Array
	if mod_list.size() > MAX_MODS:
		return _fail_dict("at most %d bonded mods are allowed" % MAX_MODS)
	var family_modifiers := _mod_family_modifiers(patterns)
	var specs := _trait_specs(trait_catalog)
	var selected: Array = []
	for trait_id in ids:
		selected.append(specs[str(trait_id)])
	var mod_modifiers: Array = []
	for mod_id in mod_list:
		if not family_modifiers.has(str(mod_id)):
			return _fail_dict("unknown mod family %s" % str(mod_id))
		mod_modifiers.append(family_modifiers[str(mod_id)])
	var applied: Variant = _apply_capability_factors(base_capabilities, selected, mod_modifiers)
	if typeof(applied) == TYPE_DICTIONARY and (applied as Dictionary).has("error"):
		return applied as Dictionary
	var result: Dictionary = applied as Dictionary
	return {
		"base_with_grants": result["base_with_grants"],
		"effective_capabilities": result["effective_capabilities"],
		"factor_pct": result["factor_pct"],
	}


static func derive_active_trait_domains(trait_ids: Variant, capabilities: Dictionary, trait_domains: Variant = null, trait_catalog: Variant = null) -> Variant:
	var traits_result: Variant = validate_traits(trait_ids, trait_catalog)
	if typeof(traits_result) == TYPE_DICTIONARY:
		return traits_result
	var ids: Array = traits_result as Array
	var specs := _trait_specs(trait_catalog)
	var era_allowed: Array = []
	if trait_domains == null:
		era_allowed.append_array(CAPABILITIES)
	elif typeof(trait_domains) == TYPE_ARRAY:
		era_allowed = trait_domains as Array
	else:
		return _fail_dict("trait_domains must be a list")
	var active: Array[String] = []
	for trait_id in ids:
		var spec: Dictionary = specs[str(trait_id)]
		var domains: Array = []
		domains.append_array((spec.get("modifiers", {}) as Dictionary).keys())
		for grant_cap in (spec.get("grants", {}) as Dictionary).keys():
			if not domains.has(str(grant_cap)):
				domains.append(str(grant_cap))
		for cap in domains:
			if era_allowed.has(str(cap)) and float(capabilities.get(str(cap), 0.0)) > 0.0:
				if not active.has(str(cap)):
					active.append(str(cap))
	active.sort()
	return active


static func _core_contract_met(pattern: Dictionary, caps: Dictionary) -> bool:
	var core_caps: Dictionary = pattern.get("core_caps", {}) as Dictionary
	for cap in core_caps.keys():
		if float(caps.get(str(cap), 0.0)) + 1e-9 < float(core_caps[cap]):
			return false
	var core_any: Array = pattern.get("core_any", []) as Array
	if not core_any.is_empty():
		var any_met := false
		for raw_alt in core_any:
			if typeof(raw_alt) != TYPE_DICTIONARY:
				continue
			var alternative: Dictionary = raw_alt as Dictionary
			var all_met := true
			for cap in alternative.keys():
				if float(caps.get(str(cap), 0.0)) + 1e-9 < float(alternative[cap]):
					all_met = false
					break
			if all_met:
				any_met = true
				break
		if not any_met:
			return false
	return true


static func derive_soft_labels(effective_capabilities: Dictionary, manifest: Dictionary, patterns: Variant = null, pattern_id: String = "", resolved_pattern_id: String = "", revive_capable: bool = false) -> Array:
	var bindings: Variant = manifest.get("pattern_bindings", {})
	var labels: Array[String] = []
	var resolved_pattern := resolved_pattern_id if not resolved_pattern_id.is_empty() else pattern_id
	if not resolved_pattern.is_empty() and typeof(bindings) == TYPE_DICTIONARY and (bindings as Dictionary).has(resolved_pattern):
		var binding: Variant = (bindings as Dictionary)[resolved_pattern]
		if typeof(binding) == TYPE_DICTIONARY:
			var label := str((binding as Dictionary).get("label", ""))
			if not label.is_empty():
				labels.append(label)
	var pattern_defs := _pattern_defs(patterns)
	if not pattern_defs.is_empty():
		var supported: Array = manifest.get("supported_patterns", []) as Array
		for raw_candidate in supported:
			var candidate := str(raw_candidate)
			if candidate == resolved_pattern or not pattern_defs.has(candidate):
				continue
			var definition: Dictionary = pattern_defs[candidate] as Dictionary
			var qualified := _core_contract_met(definition, effective_capabilities)
			if candidate == "medic" and revive_capable:
				qualified = true
			if not qualified:
				continue
			if typeof(bindings) != TYPE_DICTIONARY or not (bindings as Dictionary).has(candidate):
				continue
			var raw_binding: Variant = (bindings as Dictionary)[candidate]
			if typeof(raw_binding) != TYPE_DICTIONARY:
				continue
			var candidate_label := str((raw_binding as Dictionary).get("label", ""))
			if not candidate_label.is_empty() and not labels.has(candidate_label):
				labels.append(candidate_label)
	return labels


static func validate_black_powder_policy(manifest: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	var policy := str(manifest.get("black_powder", ""))
	if not BLACK_POWDER_POLICIES.has(policy):
		errors.append("unknown black_powder policy %s" % policy)
		return errors
	var items: Variant = manifest.get("items", {})
	if typeof(items) != TYPE_DICTIONARY:
		errors.append("era kit manifest items must be an object")
		return errors
	for item_id in (items as Dictionary).keys():
		var raw_item: Variant = (items as Dictionary)[item_id]
		if typeof(raw_item) != TYPE_DICTIONARY:
			continue
		var item: Dictionary = raw_item as Dictionary
		if item.has("firearm") and typeof(item.get("firearm")) != TYPE_BOOL:
			errors.append("item %s firearm must be a boolean" % str(item_id))
		if policy == "none" and bool(item.get("firearm", false)):
			errors.append("item %s is a firearm but black_powder is none" % str(item_id))
	if policy == "issue":
		return errors
	var bindings: Variant = manifest.get("pattern_bindings", {})
	if typeof(bindings) != TYPE_DICTIONARY:
		return errors
	for pattern_id in (bindings as Dictionary).keys():
		var raw_binding: Variant = (bindings as Dictionary)[pattern_id]
		if typeof(raw_binding) != TYPE_DICTIONARY:
			continue
		var kits: Variant = (raw_binding as Dictionary).get("kits", {})
		if typeof(kits) != TYPE_DICTIONARY:
			continue
		for side in (kits as Dictionary).keys():
			var raw_side: Variant = (kits as Dictionary)[side]
			if typeof(raw_side) != TYPE_DICTIONARY:
				continue
			for tier in (raw_side as Dictionary).keys():
				var raw_tier: Variant = (raw_side as Dictionary)[tier]
				if typeof(raw_tier) != TYPE_DICTIONARY:
					continue
				var item_ids: Variant = (raw_tier as Dictionary).get("items", [])
				if typeof(item_ids) != TYPE_ARRAY:
					continue
				for raw_item_id in (item_ids as Array):
					var item_value: Variant = (items as Dictionary).get(str(raw_item_id), null)
					if typeof(item_value) == TYPE_DICTIONARY and bool((item_value as Dictionary).get("firearm", false)):
						errors.append("pattern %s %s %s binds firearm item %s under black_powder %s" % [str(pattern_id), str(side), str(tier), str(raw_item_id), policy])
	return errors


static func tier_power_delta(issue_capabilities: Dictionary, tier_capabilities: Dictionary, max_total_gain: float = BALANCE_MAX_TOTAL_GAIN, max_domain_gain: int = BALANCE_MAX_DOMAIN_GAIN) -> Dictionary:
	var issue_total := 0
	var tier_total := 0
	var domain_deltas: Dictionary = {}
	var monotonic := true
	var within_domain := true
	for cap in CAPABILITIES:
		var issue_value := int(issue_capabilities.get(cap, 0))
		var tier_value := int(tier_capabilities.get(cap, 0))
		var delta := tier_value - issue_value
		domain_deltas[cap] = delta
		issue_total += issue_value
		tier_total += tier_value
		if delta < 0:
			monotonic = false
		if delta > max_domain_gain:
			within_domain = false
	var within_total := float(tier_total) <= float(issue_total) * (1.0 + max_total_gain) + 1e-9
	return {
		"issue_total": issue_total,
		"tier_total": tier_total,
		"total_delta": tier_total - issue_total,
		"domain_deltas": domain_deltas,
		"monotonic": monotonic,
		"within_total_cap": within_total,
		"within_domain_cap": within_domain,
		"within_bounds": monotonic and within_total and within_domain,
		"max_total_gain": max_total_gain,
		"max_domain_gain": max_domain_gain,
	}


static func validate_era_kit_manifest(manifest: Variant, patterns: Variant, trait_catalog: Variant = null) -> Array[String]:
	var errors: Array[String] = []
	if typeof(manifest) != TYPE_DICTIONARY:
		errors.append("era kit manifest must be an object")
		return errors
	var doc: Dictionary = manifest as Dictionary
	var manifest_fields := [
		"schema", "era_id", "sides", "default_side", "tier_labels", "balance_policy",
		"black_powder", "supported_patterns", "pattern_fallbacks", "pattern_bindings",
		"items", "mod_bindings", "crew_tasks", "trait_domains", "visual_identity",
	]
	var key_error := _exact_keys(doc, manifest_fields, "era kit manifest")
	if not key_error.is_empty():
		errors.append(key_error)
		return errors
	if str(doc.get("schema", "")) != ERA_KIT_SCHEMA:
		errors.append("era kit manifest schema must be %s" % ERA_KIT_SCHEMA)
	var era_id := str(doc.get("era_id", ""))
	if era_id.strip_edges().is_empty():
		errors.append("era kit manifest missing era_id")
	var sides_result: Variant = _unique_strings(doc.get("sides"), "era kit manifest sides", true)
	if typeof(sides_result) == TYPE_DICTIONARY:
		errors.append(str((sides_result as Dictionary).get("error", "sides invalid")))
		return errors
	var sides: Array = sides_result as Array
	var default_side := str(doc.get("default_side", ""))
	if not sides.has(default_side):
		errors.append("era kit manifest default_side must be listed in sides")
	var tier_labels: Variant = doc.get("tier_labels", {})
	if typeof(tier_labels) != TYPE_DICTIONARY:
		errors.append("era kit manifest tier_labels must be an object")
	else:
		var tle := _exact_keys(tier_labels as Dictionary, TIERS, "era kit manifest tier_labels")
		if not tle.is_empty():
			errors.append(tle)
		for tier in TIERS:
			if typeof((tier_labels as Dictionary).get(tier)) != TYPE_STRING or str((tier_labels as Dictionary).get(tier)).strip_edges().is_empty():
				errors.append("era kit manifest tier_labels missing %s" % tier)
	var balance: Variant = doc.get("balance_policy", {})
	if typeof(balance) != TYPE_DICTIONARY:
		errors.append("era kit manifest balance_policy must be an object")
	else:
		var be := _exact_keys(balance as Dictionary, ["max_tier_total_gain", "max_tier_domain_gain"], "era kit manifest balance_policy")
		if not be.is_empty():
			errors.append(be)
		if absf(float((balance as Dictionary).get("max_tier_total_gain", -1.0)) - BALANCE_MAX_TOTAL_GAIN) > 1e-9:
			errors.append("era kit manifest balance_policy max_tier_total_gain must be 0.20")
		if not _is_int((balance as Dictionary).get("max_tier_domain_gain")) or int((balance as Dictionary).get("max_tier_domain_gain")) != BALANCE_MAX_DOMAIN_GAIN:
			errors.append("era kit manifest balance_policy max_tier_domain_gain must be 1")
	if typeof(patterns) != TYPE_DICTIONARY:
		errors.append("kit patterns must be an object")
		return errors
	var pattern_defs := _pattern_defs(patterns)
	if pattern_defs.size() != PATTERN_COUNT:
		errors.append("kit patterns must define 10 patterns")
	var supported_result: Variant = _unique_strings(doc.get("supported_patterns"), "era kit manifest supported_patterns", true)
	if typeof(supported_result) == TYPE_DICTIONARY:
		errors.append(str((supported_result as Dictionary).get("error", "supported_patterns invalid")))
		return errors
	var supported: Array = supported_result as Array
	for pattern_id in supported:
		if not pattern_defs.has(str(pattern_id)):
			errors.append("unknown supported pattern %s" % str(pattern_id))
	var fallbacks: Variant = doc.get("pattern_fallbacks", {})
	if typeof(fallbacks) != TYPE_DICTIONARY:
		errors.append("era kit manifest pattern_fallbacks must be an object")
	else:
		for source in (fallbacks as Dictionary).keys():
			var target := str((fallbacks as Dictionary)[source])
			if not pattern_defs.has(str(source)):
				errors.append("pattern fallback source %s unknown" % str(source))
			if not supported.has(target):
				errors.append("pattern fallback target %s must be supported" % target)
			if supported.has(str(source)):
				errors.append("pattern fallback source %s is already supported" % str(source))
			if target == str(source):
				errors.append("pattern fallback for %s is cyclic" % str(source))
	var items: Variant = doc.get("items", {})
	if typeof(items) != TYPE_DICTIONARY or (items as Dictionary).is_empty():
		errors.append("era kit manifest items must be a non-empty object")
		return errors
	var items_dict: Dictionary = items as Dictionary
	for item_id in items_dict.keys():
		var raw_item: Variant = items_dict[item_id]
		if typeof(raw_item) != TYPE_DICTIONARY:
			errors.append("item %s must be an object" % str(item_id))
			continue
		var item: Dictionary = raw_item as Dictionary
		var allowed_item := ["label", "sides", "era_id", "kind", "capabilities", "slot_role", "weapon_id", "asset_ref", "firearm"]
		for raw_key in item.keys():
			if not allowed_item.has(str(raw_key)):
				errors.append("item %s has unknown field %s" % [str(item_id), str(raw_key)])
		for required in ["label", "sides", "era_id", "kind", "capabilities", "slot_role"]:
			if not item.has(required):
				errors.append("item %s missing field %s" % [str(item_id), required])
		if str(item.get("era_id", "")) != era_id:
			errors.append("item %s cross-era" % str(item_id))
		var item_sides: Variant = _unique_strings(item.get("sides"), "item %s sides" % str(item_id), true, sides)
		if typeof(item_sides) == TYPE_DICTIONARY:
			errors.append(str((item_sides as Dictionary).get("error", "item sides invalid")))
		if not ITEM_KINDS.has(str(item.get("kind", ""))):
			errors.append("item %s has invalid kind" % str(item_id))
		if not SLOT_ROLES.has(str(item.get("slot_role", ""))):
			errors.append("item %s has invalid slot_role" % str(item_id))
		var caps: Variant = item.get("capabilities", {})
		if typeof(caps) != TYPE_DICTIONARY or (caps as Dictionary).is_empty():
			errors.append("item %s capabilities invalid" % str(item_id))
		else:
			for cap in (caps as Dictionary).keys():
				var rating: Variant = (caps as Dictionary)[cap]
				if not CAPABILITIES.has(str(cap)) or not _is_int(rating) or int(rating) < RATING_MIN or int(rating) > RATING_MAX:
					errors.append("item %s capability %s invalid" % [str(item_id), str(cap)])
		if item.has("firearm") and typeof(item.get("firearm")) != TYPE_BOOL:
			errors.append("item %s firearm must be a boolean" % str(item_id))
		if item.has("asset_ref") and typeof(item.get("asset_ref")) == TYPE_STRING and not str(item["asset_ref"]).begins_with("res://"):
			errors.append("item %s asset_ref must be a res:// path" % str(item_id))
	var bindings: Variant = doc.get("pattern_bindings", {})
	if typeof(bindings) != TYPE_DICTIONARY:
		errors.append("era kit manifest pattern_bindings must be an object")
		return errors
	var bindings_dict: Dictionary = bindings as Dictionary
	for pattern_id in supported:
		if not bindings_dict.has(str(pattern_id)):
			errors.append("missing pattern binding %s" % str(pattern_id))
		for binding_id in bindings_dict.keys():
			if not supported.has(str(binding_id)):
				errors.append("extra pattern binding %s" % str(binding_id))
	for raw_pattern_id in supported:
		var pattern_id := str(raw_pattern_id)
		if not bindings_dict.has(pattern_id) or typeof(bindings_dict[pattern_id]) != TYPE_DICTIONARY:
			continue
		var binding: Dictionary = bindings_dict[pattern_id] as Dictionary
		var b_err := _exact_keys(binding, ["label", "signature", "kits"], "pattern binding %s" % pattern_id)
		if not b_err.is_empty():
			errors.append(b_err)
			continue
		for field in ["label", "signature"]:
			if typeof(binding.get(field)) != TYPE_STRING or str(binding.get(field)).strip_edges().is_empty():
				errors.append("pattern binding %s missing %s" % [pattern_id, field])
		var kits: Variant = binding.get("kits", {})
		if typeof(kits) != TYPE_DICTIONARY:
			errors.append("pattern binding %s kits must be an object" % pattern_id)
			continue
		var kits_dict: Dictionary = kits as Dictionary
		if kits_dict.size() != sides.size():
			errors.append("pattern binding %s kits must cover every side" % pattern_id)
		for raw_side in sides:
			var side := str(raw_side)
			if not kits_dict.has(side) or typeof(kits_dict[side]) != TYPE_DICTIONARY:
				errors.append("pattern binding %s missing side %s" % [pattern_id, side])
				continue
			var side_kits: Dictionary = kits_dict[side] as Dictionary
			if side_kits.size() != TIERS.size():
				errors.append("pattern %s %s must bind all 3 tiers" % [pattern_id, side])
			var tier_caps: Dictionary = {}
			var issue_items: Array = []
			var veteran_items: Array = []
			var signature_items: Array = []
			for tier in TIERS:
				if not side_kits.has(tier) or typeof(side_kits[tier]) != TYPE_DICTIONARY:
					errors.append("pattern %s %s missing tier %s" % [pattern_id, side, tier])
					continue
				var tier_doc: Dictionary = side_kits[tier] as Dictionary
				var te := _exact_keys(tier_doc, ["items"], "pattern %s %s %s" % [pattern_id, side, tier])
				if not te.is_empty():
					errors.append(te)
					continue
				var ids_result: Variant = _unique_strings(tier_doc.get("items"), "pattern %s %s %s items" % [pattern_id, side, tier], true)
				if typeof(ids_result) == TYPE_DICTIONARY:
					errors.append(str((ids_result as Dictionary).get("error", "items invalid")))
					continue
				var item_ids: Array = ids_result as Array
				if item_ids.size() < MIN_KIT_ITEMS or item_ids.size() > MAX_KIT_ITEMS:
					errors.append("pattern %s %s %s must bind 3-7 items" % [pattern_id, side, tier])
				var totals: Dictionary = {}
				for raw_item_id in item_ids:
					var item_id := str(raw_item_id)
					if not items_dict.has(item_id) or typeof(items_dict[item_id]) != TYPE_DICTIONARY:
						errors.append("pattern %s %s %s unknown item %s" % [pattern_id, side, tier, item_id])
						continue
					var item: Dictionary = items_dict[item_id] as Dictionary
					if str(item.get("era_id", "")) != era_id:
						errors.append("pattern %s %s %s cross-era item %s" % [pattern_id, side, tier, item_id])
					var item_sides: Array = item.get("sides", []) as Array
					if not item_sides.has(side):
						errors.append("pattern %s %s %s wrong-side item %s" % [pattern_id, side, tier, item_id])
					var caps: Dictionary = item.get("capabilities", {}) as Dictionary
					for cap in caps.keys():
						totals[str(cap)] = int(totals.get(str(cap), 0)) + int(caps[cap])
				var clamped: Dictionary = {}
				for cap in CAPABILITIES:
					clamped[cap] = mini(RATING_MAX, maxi(RATING_MIN, int(totals.get(cap, 0))))
				if pattern_defs.has(pattern_id):
					if not _core_contract_met(pattern_defs[pattern_id] as Dictionary, clamped):
						errors.append("pattern %s %s %s fails pattern core contract" % [pattern_id, side, tier])
				tier_caps[tier] = clamped
				if tier == "issue":
					issue_items = item_ids.duplicate()
				elif tier == "veteran":
					veteran_items = item_ids.duplicate()
				elif tier == "signature":
					signature_items = item_ids.duplicate()
			if tier_caps.size() != TIERS.size():
				continue
			var issue_caps: Dictionary = tier_caps["issue"] as Dictionary
			for tier in ["veteran", "signature"]:
				var delta := tier_power_delta(issue_caps, tier_caps[tier] as Dictionary)
				if not bool(delta.get("within_total_cap", false)):
					errors.append("pattern %s %s %s exceeds tier total gain cap" % [pattern_id, side, tier])
				if not bool(delta.get("within_domain_cap", false)):
					errors.append("pattern %s %s %s exceeds per-domain cap" % [pattern_id, side, tier])
			var issue_set: Dictionary = {}
			var veteran_set: Dictionary = {}
			var signature_set: Dictionary = {}
			for item_id in issue_items:
				issue_set[str(item_id)] = true
			for item_id in veteran_items:
				veteran_set[str(item_id)] = true
			for item_id in signature_items:
				signature_set[str(item_id)] = true
			for item_id in issue_set.keys():
				var issue_item_value: Variant = items_dict.get(str(item_id), null)
				if typeof(issue_item_value) == TYPE_DICTIONARY and str((issue_item_value as Dictionary).get("kind", "")) == "upgrade":
					errors.append("pattern %s %s issue tier must not include upgrades" % [pattern_id, side])
			var strict_chain := issue_set.size() < veteran_set.size() and veteran_set.size() < signature_set.size()
			if strict_chain:
				for item_id in issue_set.keys():
					if not veteran_set.has(item_id):
						strict_chain = false
				for item_id in veteran_set.keys():
					if not signature_set.has(item_id):
						strict_chain = false
			if not strict_chain:
				errors.append("pattern %s %s tiers must add upgrades monotonically" % [pattern_id, side])
			if veteran_set.size() - issue_set.size() != 1 or signature_set.size() - veteran_set.size() != 1:
				errors.append("pattern %s %s must add one upgrade per tier step" % [pattern_id, side])
			var extra_ids: Array = []
			for item_id in veteran_set.keys():
				if not issue_set.has(item_id):
					extra_ids.append(item_id)
			for item_id in signature_set.keys():
				if not veteran_set.has(item_id):
					extra_ids.append(item_id)
			for raw_extra_id in extra_ids:
				var extra_id := str(raw_extra_id)
				if not items_dict.has(extra_id) or typeof(items_dict[extra_id]) != TYPE_DICTIONARY:
					continue
				var upgrade: Dictionary = items_dict[extra_id] as Dictionary
				if str(upgrade.get("kind", "")) != "upgrade":
					errors.append("pattern %s %s tier addition %s must be an upgrade item" % [pattern_id, side, extra_id])
				var upgrade_caps: Dictionary = upgrade.get("capabilities", {}) as Dictionary
				if upgrade_caps.size() != 1:
					errors.append("pattern %s %s upgrade %s must add +1 to one capability" % [pattern_id, side, extra_id])
				else:
					for cap in upgrade_caps.keys():
						if int(upgrade_caps[cap]) != 1:
							errors.append("pattern %s %s upgrade %s must add +1 to one capability" % [pattern_id, side, extra_id])
	var mod_bindings: Variant = doc.get("mod_bindings", {})
	if typeof(mod_bindings) != TYPE_DICTIONARY or (mod_bindings as Dictionary).size() != MOD_FAMILY_IDS.size():
		errors.append("era kit manifest mod_bindings must cover all 6 mod families")
	else:
		for family_id in MOD_FAMILY_IDS:
			if not (mod_bindings as Dictionary).has(family_id):
				errors.append("era kit manifest missing mod binding %s" % family_id)
				continue
			var raw_binding: Variant = (mod_bindings as Dictionary)[family_id]
			if typeof(raw_binding) != TYPE_DICTIONARY:
				errors.append("mod binding %s must be an object" % family_id)
				continue
			var me := _exact_keys(raw_binding as Dictionary, ["label", "visual", "summary"], "mod binding %s" % family_id)
			if not me.is_empty():
				errors.append(me)
				continue
			for field in ["label", "visual", "summary"]:
				if typeof((raw_binding as Dictionary).get(field)) != TYPE_STRING or str((raw_binding as Dictionary).get(field)).strip_edges().is_empty():
					errors.append("mod binding %s missing %s" % [family_id, field])
	var domains_result: Variant = _unique_strings(doc.get("trait_domains"), "era kit manifest trait_domains", true, CAPABILITIES)
	if typeof(domains_result) == TYPE_DICTIONARY:
		errors.append(str((domains_result as Dictionary).get("error", "trait_domains invalid")))
		return errors
	var domain_set: Array = domains_result as Array
	for pattern_id in supported:
		if not pattern_defs.has(str(pattern_id)):
			continue
		var def_core: Dictionary = (pattern_defs[str(pattern_id)] as Dictionary).get("core_caps", {}) as Dictionary
		for cap in def_core.keys():
			if not domain_set.has(str(cap)):
				errors.append("pattern %s core capability %s missing from trait_domains" % [str(pattern_id), str(cap)])
	if typeof(items) == TYPE_DICTIONARY:
		for item_id in (items as Dictionary).keys():
			var raw_item: Variant = (items as Dictionary)[item_id]
			if typeof(raw_item) != TYPE_DICTIONARY:
				continue
			var item_caps: Dictionary = (raw_item as Dictionary).get("capabilities", {}) as Dictionary
			for cap in item_caps.keys():
				if int(item_caps[cap]) > 0 and not domain_set.has(str(cap)):
					errors.append("item %s capability %s missing from trait_domains" % [str(item_id), str(cap)])
	var family_modifiers := _mod_family_modifiers(patterns)
	for family_id in MOD_FAMILY_IDS:
		if family_modifiers.has(family_id):
			var mod_hooked := false
			for cap in (family_modifiers[family_id] as Dictionary).keys():
				if domain_set.has(str(cap)):
					mod_hooked = true
			if not mod_hooked:
				errors.append("mod family %s has no hook in era trait_domains" % family_id)
	var trait_specs := _trait_specs(trait_catalog)
	for trait_id in trait_specs.keys():
		var spec: Dictionary = trait_specs[trait_id] as Dictionary
		var trait_domains: Array = []
		trait_domains.append_array((spec.get("modifiers", {}) as Dictionary).keys())
		for grant_cap in (spec.get("grants", {}) as Dictionary).keys():
			trait_domains.append(str(grant_cap))
		var hooked := false
		for cap in trait_domains:
			if domain_set.has(str(cap)):
				hooked = true
		if not hooked:
			errors.append("trait %s has no hook in era trait_domains" % str(trait_id))
	var tasks: Variant = doc.get("crew_tasks", [])
	if typeof(tasks) != TYPE_ARRAY or (tasks as Array).size() < 8 or (tasks as Array).size() > 9:
		errors.append("era kit manifest crew_tasks must declare 8-9 tasks")
	else:
		var seen_tasks: Array[String] = []
		for index in range((tasks as Array).size()):
			var raw_task: Variant = (tasks as Array)[index]
			if typeof(raw_task) != TYPE_DICTIONARY:
				errors.append("crew_tasks[%d] must be an object" % index)
				continue
			var task: Dictionary = raw_task as Dictionary
			var te := _exact_keys(task, ["id", "label", "caps", "threshold", "fast_seconds", "generic_seconds", "generic_source", "optional"], "crew_tasks[%d]" % index)
			if not te.is_empty():
				errors.append(te)
				continue
			var task_id := str(task.get("id", ""))
			if not CREW_TASK_IDS.has(task_id):
				errors.append("unknown crew task id %s" % task_id)
			if seen_tasks.has(task_id):
				errors.append("duplicate crew task id %s" % task_id)
			seen_tasks.append(task_id)
			if typeof(task.get("label")) != TYPE_STRING or str(task.get("label")).strip_edges().is_empty():
				errors.append("crew task %s missing label" % task_id)
			var caps_result: Variant = _unique_strings(task.get("caps"), "crew task %s caps" % task_id, true, CAPABILITIES)
			if typeof(caps_result) == TYPE_DICTIONARY:
				errors.append(str((caps_result as Dictionary).get("error", "caps invalid")))
			else:
				var hooked := false
				for cap in caps_result as Array:
					if domain_set.has(str(cap)):
						hooked = true
				if not hooked:
					errors.append("crew task %s has no capability hook in trait_domains" % task_id)
			var threshold: Variant = task.get("threshold")
			if not _is_number(threshold) or float(threshold) <= 0.0 or float(threshold) > float(RATING_MAX):
				errors.append("crew task %s threshold invalid" % task_id)
			var fast: Variant = task.get("fast_seconds")
			var generic: Variant = task.get("generic_seconds")
			if not _is_number(fast) or float(fast) <= 0.0:
				errors.append("crew task %s fast_seconds invalid" % task_id)
			elif not _is_number(generic) or float(generic) <= float(fast):
				errors.append("crew task %s generic_seconds must exceed fast_seconds" % task_id)
			if not GENERIC_SOURCES.has(str(task.get("generic_source", ""))):
				errors.append("crew task %s generic_source invalid" % task_id)
			if typeof(task.get("optional")) != TYPE_BOOL:
				errors.append("crew task %s optional must be boolean" % task_id)
			elif task_id == "treat_casualty" and not bool(task.get("optional")):
				errors.append("crew task treat_casualty must be optional")
			elif not bool(task.get("optional")) and str(task.get("generic_source", "")) == "aid_post":
				errors.append("required crew task %s cannot rely only on aid_post" % task_id)
	var visual: Variant = doc.get("visual_identity", {})
	if typeof(visual) != TYPE_DICTIONARY or (visual as Dictionary).size() != sides.size():
		errors.append("era kit manifest visual_identity must cover every side")
	else:
		for raw_side in sides:
			var side := str(raw_side)
			if not (visual as Dictionary).has(side) or typeof((visual as Dictionary)[side]) != TYPE_DICTIONARY:
				errors.append("visual identity %s missing" % side)
				continue
			var side_visual: Dictionary = (visual as Dictionary)[side] as Dictionary
			var ve := _exact_keys(side_visual, ["uniform", "headgear", "palette", "insignia", "tier_trim"], "visual identity %s" % side)
			if not ve.is_empty():
				errors.append(ve)
				continue
			for field in ["uniform", "headgear", "palette", "insignia"]:
				if typeof(side_visual.get(field)) != TYPE_STRING or str(side_visual.get(field)).strip_edges().is_empty():
					errors.append("visual identity %s missing %s" % [side, field])
			if typeof(side_visual.get("tier_trim")) != TYPE_DICTIONARY:
				errors.append("visual identity %s tier_trim invalid" % side)
				continue
			var trim: Dictionary = side_visual.get("tier_trim") as Dictionary
			var trim_keys_ok := trim.size() == TIERS.size()
			if trim_keys_ok:
				for tier in TIERS:
					if not trim.has(tier):
						trim_keys_ok = false
			if not trim_keys_ok:
				errors.append("visual identity %s tier_trim must cover all tiers" % side)
			for tier in TIERS:
				if typeof(trim.get(tier)) != TYPE_STRING or str(trim.get(tier)).strip_edges().is_empty():
					errors.append("visual identity %s tier_trim missing %s" % [side, tier])
	errors.append_array(validate_black_powder_policy(doc))
	return errors


static func resolve_kit(recipe: Variant, trait_ids: Variant, manifest: Variant, era_id: String, side: String, patterns: Variant = null, trait_catalog: Variant = null, merc_uuid: String = "merc-preview") -> Dictionary:
	if typeof(manifest) != TYPE_DICTIONARY:
		return _fail_dict("era kit manifest must be an object")
	var doc: Dictionary = manifest as Dictionary
	var manifest_era := str(doc.get("era_id", ""))
	if manifest_era.strip_edges().is_empty():
		return _fail_dict("era kit manifest missing era_id")
	if era_id != manifest_era:
		return _fail_dict("resolve era %s does not match manifest era %s" % [era_id, manifest_era])
	var validated: Variant = validate_recipe(recipe, patterns, doc, trait_ids, era_id, side)
	if typeof(validated) == TYPE_DICTIONARY and (validated as Dictionary).has("error"):
		return validated as Dictionary
	var recipe_doc: Dictionary = validated as Dictionary
	var pattern_id := str(recipe_doc["pattern_id"])
	var tier := str(recipe_doc["tier"])
	var mods: Array = recipe_doc["mods"] as Array
	var resolved_pattern := pattern_id
	var fallback_used := false
	var supported: Array = doc.get("supported_patterns", []) as Array
	if not supported.has(pattern_id):
		var fallbacks: Variant = doc.get("pattern_fallbacks", {})
		if typeof(fallbacks) != TYPE_DICTIONARY or not (fallbacks as Dictionary).has(pattern_id):
			return _fail_dict("pattern %s is not deployable in era %s" % [pattern_id, manifest_era])
		resolved_pattern = str((fallbacks as Dictionary)[pattern_id])
		if not supported.has(resolved_pattern):
			return _fail_dict("pattern fallback %s is not supported in era %s" % [resolved_pattern, manifest_era])
		fallback_used = true
	var bindings: Variant = doc.get("pattern_bindings", {})
	if typeof(bindings) != TYPE_DICTIONARY or not (bindings as Dictionary).has(resolved_pattern):
		return _fail_dict("missing pattern binding %s" % resolved_pattern)
	var binding_raw: Variant = (bindings as Dictionary)[resolved_pattern]
	if typeof(binding_raw) != TYPE_DICTIONARY:
		return _fail_dict("pattern binding %s must be an object" % resolved_pattern)
	var binding: Dictionary = binding_raw as Dictionary
	var kits: Variant = binding.get("kits", {})
	if typeof(kits) != TYPE_DICTIONARY:
		return _fail_dict("pattern binding %s kits missing" % resolved_pattern)
	if not (kits as Dictionary).has(side):
		return _fail_dict("unknown side %s for era %s" % [side, manifest_era])
	var side_kits_raw: Variant = (kits as Dictionary)[side]
	if typeof(side_kits_raw) != TYPE_DICTIONARY:
		return _fail_dict("pattern binding %s side %s invalid" % [resolved_pattern, side])
	var side_kits: Dictionary = side_kits_raw as Dictionary
	if not side_kits.has(tier):
		return _fail_dict("tier %s is not bound for pattern %s side %s" % [tier, resolved_pattern, side])
	var tier_binding_raw: Variant = side_kits[tier]
	if typeof(tier_binding_raw) != TYPE_DICTIONARY:
		return _fail_dict("tier binding invalid")
	var ids_result: Variant = _unique_strings((tier_binding_raw as Dictionary).get("items"), "tier binding items", true)
	if typeof(ids_result) == TYPE_DICTIONARY:
		return _fail_dict(str((ids_result as Dictionary).get("error", "tier items invalid")))
	var item_ids: Array = ids_result as Array
	var items_map_raw: Variant = doc.get("items", {})
	if typeof(items_map_raw) != TYPE_DICTIONARY:
		return _fail_dict("era kit manifest items missing")
	var items_map: Dictionary = items_map_raw as Dictionary
	var item_labels: Array[String] = []
	var sums: Dictionary = {}
	for cap in CAPABILITIES:
		sums[cap] = 0
	for raw_item_id in item_ids:
		var item_id := str(raw_item_id)
		if not items_map.has(item_id) or typeof(items_map[item_id]) != TYPE_DICTIONARY:
			return _fail_dict("kit references unknown item %s" % item_id)
		var item: Dictionary = items_map[item_id] as Dictionary
		var item_era := str(item.get("era_id", ""))
		if item_era != era_id:
			return _fail_dict("cross-era item %s (%s) in era %s" % [item_id, item_era, era_id])
		var item_sides: Array = item.get("sides", []) as Array
		if not item_sides.has(side):
			return _fail_dict("wrong-side item %s for side %s" % [item_id, side])
		if typeof(item.get("label")) != TYPE_STRING or str(item.get("label")).strip_edges().is_empty():
			return _fail_dict("item %s missing label" % item_id)
		item_labels.append(str(item.get("label")))
		var caps: Variant = item.get("capabilities", {})
		if typeof(caps) != TYPE_DICTIONARY or (caps as Dictionary).is_empty():
			return _fail_dict("item %s capabilities invalid" % item_id)
		for cap in (caps as Dictionary).keys():
			var rating: Variant = (caps as Dictionary)[cap]
			if not CAPABILITIES.has(str(cap)):
				return _fail_dict("item %s unknown capability %s" % [item_id, str(cap)])
			if not _is_int(rating) or int(rating) < RATING_MIN or int(rating) > RATING_MAX:
				return _fail_dict("item %s capability %s rating must be an integer 0..6" % [item_id, str(cap)])
			sums[str(cap)] = int(sums[str(cap)]) + int(rating)
	var base_capabilities: Dictionary = {}
	for cap in CAPABILITIES:
		base_capabilities[cap] = mini(RATING_MAX, maxi(RATING_MIN, int(sums[cap])))
	var trait_specs := _trait_specs(trait_catalog)
	var traits_result: Variant = validate_traits(trait_ids, trait_catalog)
	if typeof(traits_result) == TYPE_DICTIONARY:
		return traits_result as Dictionary
	var trait_list: Array = traits_result as Array
	var selected_traits: Array = []
	for trait_id in trait_list:
		selected_traits.append(trait_specs[str(trait_id)])
	var family_modifiers := _mod_family_modifiers(patterns)
	var mod_bindings: Variant = doc.get("mod_bindings", {})
	if typeof(mod_bindings) != TYPE_DICTIONARY:
		return _fail_dict("era kit manifest mod_bindings must be an object")
	var mod_labels: Array[String] = []
	var mod_modifiers: Array = []
	for raw_mod_id in mods:
		var mod_id := str(raw_mod_id)
		if not family_modifiers.has(mod_id):
			return _fail_dict("unknown mod family %s" % mod_id)
		if not (mod_bindings as Dictionary).has(mod_id):
			return _fail_dict("mod family %s has no binding in era %s" % [mod_id, manifest_era])
		var mod_binding_raw: Variant = (mod_bindings as Dictionary)[mod_id]
		if typeof(mod_binding_raw) != TYPE_DICTIONARY or typeof((mod_binding_raw as Dictionary).get("label")) != TYPE_STRING:
			return _fail_dict("mod binding %s missing label" % mod_id)
		mod_labels.append(str((mod_binding_raw as Dictionary).get("label")))
		mod_modifiers.append(family_modifiers[mod_id])
	var applied: Variant = _apply_capability_factors(base_capabilities, selected_traits, mod_modifiers)
	if typeof(applied) == TYPE_DICTIONARY and (applied as Dictionary).has("error"):
		return applied as Dictionary
	var applied_dict: Dictionary = applied as Dictionary
	var base_with_grants: Dictionary = applied_dict["base_with_grants"] as Dictionary
	var effective: Dictionary = applied_dict["effective_capabilities"] as Dictionary
	var factors: Dictionary = applied_dict["factor_pct"] as Dictionary
	var active_result: Variant = derive_active_trait_domains(trait_list, base_with_grants, doc.get("trait_domains", null), trait_catalog)
	if typeof(active_result) == TYPE_DICTIONARY:
		return active_result as Dictionary
	var active_domains: Array = active_result as Array
	var revive_capable := float(int(base_with_grants["aid"])) * float(int(factors["aid"])) >= 2.0 * float(MODIFIER_SCALE) - 1e-9
	var soft_labels := derive_soft_labels(effective, doc, patterns, pattern_id, resolved_pattern, revive_capable)
	if typeof(binding.get("label")) != TYPE_STRING or str(binding.get("label")).strip_edges().is_empty():
		return _fail_dict("pattern binding %s missing label" % resolved_pattern)
	var pattern_label := str(binding.get("label"))
	var visual_raw: Variant = doc.get("visual_identity", {})
	if typeof(visual_raw) != TYPE_DICTIONARY or not (visual_raw as Dictionary).has(side):
		return _fail_dict("visual identity %s missing" % side)
	var side_visual_raw: Variant = (visual_raw as Dictionary)[side]
	if typeof(side_visual_raw) != TYPE_DICTIONARY:
		return _fail_dict("visual identity %s must be an object" % side)
	var side_visual: Dictionary = side_visual_raw as Dictionary
	if typeof(side_visual.get("tier_trim")) != TYPE_DICTIONARY:
		return _fail_dict("visual identity %s tier_trim missing" % side)
	var trim: Dictionary = side_visual.get("tier_trim") as Dictionary
	for field in ["uniform", "headgear", "palette", "insignia"]:
		if typeof(side_visual.get(field)) != TYPE_STRING or str(side_visual.get(field)).strip_edges().is_empty():
			return _fail_dict("visual identity %s missing %s" % [side, field])
	var visual := {
		"uniform": str(side_visual.get("uniform")),
		"headgear": str(side_visual.get("headgear")),
		"palette": str(side_visual.get("palette")),
		"insignia": str(side_visual.get("insignia")),
		"tier_trim": str(trim.get(tier, "")),
		"pattern_label": pattern_label,
		"signature": str(binding.get("signature", "")),
	}
	var tier_labels: Variant = doc.get("tier_labels", {})
	if typeof(tier_labels) != TYPE_DICTIONARY or typeof((tier_labels as Dictionary).get(tier)) != TYPE_STRING:
		return _fail_dict("tier_labels missing %s" % tier)
	var has_stretcher := false
	for trait_id in trait_list:
		if str(trait_id) == "stretcher_bearer":
			has_stretcher = true
	return {
		"merc_uuid": merc_uuid,
		"era_id": era_id,
		"side": side,
		"pattern_id": pattern_id,
		"resolved_pattern_id": resolved_pattern,
		"pattern_label": pattern_label,
		"tier": tier,
		"tier_label": str((tier_labels as Dictionary)[tier]),
		"mods": mods.duplicate(),
		"mod_labels": mod_labels,
		"items": item_ids.duplicate(),
		"labels": item_labels,
		"base_capabilities": base_capabilities,
		"base_with_grants": base_with_grants,
		"modifier_factors": factors,
		"effective_capabilities": effective,
		"trait_ids": trait_list.duplicate(),
		"active_trait_domains": active_domains.duplicate(),
		"revive_capable": revive_capable,
		"revive_channel_seconds": 3.0 if has_stretcher else 4.0,
		"has_stretcher_bearer": has_stretcher,
		"soft_labels": soft_labels,
		"fallback_used": fallback_used,
		"visual": visual,
		"errors": [],
	}


static func resolve_candidate_preview(recipe: Variant, trait_ids: Variant, manifest: Dictionary, era_id: String, side: String = "", patterns: Variant = null, trait_catalog: Variant = null, merc_uuid: String = "merc-preview") -> Dictionary:
	var chosen_side := side if not side.is_empty() else str(manifest.get("default_side", ""))
	return resolve_kit(recipe, trait_ids, manifest, era_id, chosen_side, patterns, trait_catalog, merc_uuid)


static func _seconds_text(value: float) -> String:
	var rounded := float(int(floor(value * 100.0 + 0.5))) / 100.0
	if absf(rounded - roundf(rounded)) < 1e-9:
		return str(int(roundf(rounded)))
	var text := "%.2f" % rounded
	while text.ends_with("0"):
		text = text.substr(0, text.length() - 1)
	if text.ends_with("."):
		text = text.substr(0, text.length() - 1)
	return text


static func _task_specialist_seconds(effective_caps: Dictionary, task: Dictionary) -> Array:
	var caps: Array = task.get("caps", []) as Array
	var best := 0.0
	for cap in caps:
		best = maxf(best, float(effective_caps.get(str(cap), 0.0)))
	var threshold := float(task.get("threshold", 0.0))
	if best + 1e-9 >= threshold:
		return [true, float(task.get("fast_seconds", 0.0))]
	return [false, float(task.get("generic_seconds", 0.0))]


static func coverage_board(players: Array, manifest: Dictionary, patterns: Variant = null) -> Dictionary:
	var tasks: Array = manifest.get("crew_tasks", []) as Array
	var rows: Array = []
	var warnings: Array[String] = []
	var any_reviver := false
	for raw_player in players:
		if typeof(raw_player) == TYPE_DICTIONARY and bool((raw_player as Dictionary).get("revive_capable", false)):
			any_reviver = true
	for raw_task in tasks:
		if typeof(raw_task) != TYPE_DICTIONARY:
			continue
		var task: Dictionary = raw_task as Dictionary
		var task_id := str(task.get("id", ""))
		var label := str(task.get("label", task_id))
		var carriers: Array = []
		var fastest := float(task.get("generic_seconds", 0.0))
		for raw_player in players:
			if typeof(raw_player) != TYPE_DICTIONARY:
				continue
			var player: Dictionary = raw_player as Dictionary
			var effective_raw: Variant = player.get("effective_capabilities", player.get("capabilities", {}))
			if typeof(effective_raw) != TYPE_DICTIONARY:
				continue
			var effective: Dictionary = effective_raw as Dictionary
			var outcome := _task_specialist_seconds(effective, task)
			if bool(outcome[0]):
				carriers.append({
					"merc_uuid": str(player.get("merc_uuid", "")),
					"pattern_label": str(player.get("pattern_label", "")),
					"seconds": float(outcome[1]),
				})
				fastest = minf(fastest, float(outcome[1]))
		carriers.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			if absf(float(a["seconds"]) - float(b["seconds"])) > 1e-9:
				return float(a["seconds"]) < float(b["seconds"])
			return str(a["merc_uuid"]) < str(b["merc_uuid"])
		)
		var generic_seconds := float(task.get("generic_seconds", 0.0))
		var generic_source := str(task.get("generic_source", ""))
		var generic_fallback := carriers.is_empty()
		if generic_fallback:
			if task_id == "treat_casualty":
				warnings.append("no qualified reviver: downed casualties cannot be recovered")
			else:
				warnings.append("no fast %s: generic %ss via %s" % [label.to_lower(), _seconds_text(generic_seconds), generic_source])
		rows.append({
			"task_id": task_id,
			"label": label,
			"optional": bool(task.get("optional", false)),
			"carriers": carriers,
			"fastest_seconds": float(int(floor(fastest * 100.0 + 0.5))) / 100.0,
			"generic_seconds": float(int(floor(generic_seconds * 100.0 + 0.5))) / 100.0,
			"generic_source": generic_source,
			"generic_fallback": generic_fallback,
		})
	var has_treat := false
	for raw_task in tasks:
		if typeof(raw_task) == TYPE_DICTIONARY and str((raw_task as Dictionary).get("id", "")) == "treat_casualty":
			has_treat = true
	if has_treat and not any_reviver and not warnings.has("no qualified reviver: downed casualties cannot be recovered"):
		warnings.append("no qualified reviver: downed casualties cannot be recovered")
	return {
		"era_id": str(manifest.get("era_id", "")),
		"rows": rows,
		"warnings": warnings,
	}
