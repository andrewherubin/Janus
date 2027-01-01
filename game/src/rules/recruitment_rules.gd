class_name RecruitmentRules
extends RefCounted

## Deterministic recruitment rules mirroring Python game/src/core/recruitment.py.
## Uses the same portable SplitMix64 stream and FNV-1a seed derivation as the
## Python reference; catalogs are loaded from committed JSON or passed in.

const RULES_PATH := "res://game/data/company_rules.json"
const TRAITS_PATH := "res://game/data/company_traits.json"
const IDENTITY_PATH := "res://game/data/eras/ww1/identity_ww1.json"
const DEEDS_PATH := "res://game/data/deeds.json"

const MAX_TRAITS: int = 3
const MAX_MODS: int = 2
const UNIVERSAL_PATTERNS: Array[String] = [
	"line", "marksman", "heavy", "skirmisher", "sapper", "signaller", "medic",
	"shield_anchor", "reach", "duelist",
]
const WW1_SUPPORTED_PATTERNS: Array[String] = [
	"line", "marksman", "heavy", "skirmisher", "sapper", "signaller", "medic", "duelist",
]
const MOD_FAMILIES_SORTED: Array[String] = ["care", "field", "grip", "load", "sight", "signal"]
const NOTICE_TIERS: Array[String] = ["contractor", "specialist", "renowned"]
const RECRUIT_TIERS: Array[String] = ["founder", "volunteer", "contractor", "specialist", "renowned"]

const FNV_OFFSET: int = -3750763034362895579
const FNV_PRIME: int = 1099511628211

static var _cache: Dictionary = {}


class SplitMix64 extends RefCounted:
	const GAMMA: int = -7046029254386353131
	const MIX_A: int = -4658895280553007687
	const MIX_B: int = -7723592293110705685
	var state: int = 0

	func _init(seed_value: int = 0) -> void:
		state = seed_value

	func next_u64() -> int:
		state = state + GAMMA
		var z: int = state
		var s1: int = (z >> 30) & 0x3FFFFFFFF
		z = (z ^ s1) * MIX_A
		var s2: int = (z >> 27) & 0x1FFFFFFFFF
		z = (z ^ s2) * MIX_B
		var s3: int = (z >> 31) & 0x1FFFFFFFF
		return z ^ s3

	static func u64_mod(value: int, stop: int) -> int:
		if stop <= 0:
			return 0
		var high: int = (value >> 32) & 0xFFFFFFFF
		var low: int = value & 0xFFFFFFFF
		var base: int = 4294967296 % stop
		return int((((high % stop) * base) % stop + (low % stop)) % stop)

	func below(n: int) -> int:
		if n <= 0:
			return 0
		return u64_mod(next_u64(), n)

	func randrange(stop: int) -> int:
		return below(stop)

	func choice(sequence: Array) -> Variant:
		if sequence.is_empty():
			return null
		return sequence[below(sequence.size())]

	func random() -> float:
		var value: int = next_u64()
		var mantissa: int = (value >> 11) & 0x1FFFFFFFFFFFFF
		return float(mantissa) / 9007199254740992.0

	func shuffle(items: Array) -> void:
		for index in range(items.size() - 1, 0, -1):
			var other := below(index + 1)
			var temp: Variant = items[index]
			items[index] = items[other]
			items[other] = temp


static func u64_hex(value: int) -> String:
	var high: int = (value >> 32) & 0xFFFFFFFF
	var low: int = value & 0xFFFFFFFF
	return "%08x%08x" % [high, low]


static func _seed_part_text(part: Variant) -> String:
	if typeof(part) == TYPE_FLOAT:
		var number := float(part)
		if is_finite(number) and number == floor(number):
			return str(int(number))
	return str(part)


static func seed_for(parts: Array) -> int:
	var value: int = FNV_OFFSET
	for part in parts:
		var text := _seed_part_text(part)
		for index in range(text.length()):
			value = value ^ text.unicode_at(index)
			value = value * FNV_PRIME
		value = value ^ 0xFF
		value = value * FNV_PRIME
	return value


static func _load_cached(path: String) -> Dictionary:
	if _cache.has(path):
		return _cache[path] as Dictionary
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var result: Dictionary = {}
	if typeof(parsed) == TYPE_DICTIONARY:
		result = parsed as Dictionary
	_cache[path] = result
	return result


static func rules_catalog(catalog: Dictionary = {}) -> Dictionary:
	if not catalog.is_empty():
		return catalog
	return _load_cached(RULES_PATH)


static func traits_catalog(catalog: Dictionary = {}) -> Dictionary:
	if not catalog.is_empty():
		return catalog
	return _load_cached(TRAITS_PATH)


static func identity_catalog(catalog: Dictionary = {}) -> Dictionary:
	if not catalog.is_empty():
		return catalog
	return _load_cached(IDENTITY_PATH)


static func deeds_catalog(catalog: Dictionary = {}) -> Dictionary:
	if not catalog.is_empty():
		return catalog
	return _load_cached(DEEDS_PATH)


static func traits_map(catalog: Dictionary = {}) -> Dictionary:
	var resolved := traits_catalog(catalog)
	if resolved.has("traits") and typeof(resolved["traits"]) == TYPE_DICTIONARY:
		return resolved["traits"] as Dictionary
	return resolved


static func _opt_dict(opts: Dictionary, key: String) -> Dictionary:
	var value: Variant = opts.get(key, {})
	if typeof(value) == TYPE_DICTIONARY:
		return value as Dictionary
	return {}


static func _opt_array(opts: Dictionary, key: String) -> Array:
	var value: Variant = opts.get(key, [])
	if typeof(value) == TYPE_ARRAY:
		return value as Array
	return []


static func _sorted_keys(mapping: Dictionary) -> Array[String]:
	var keys: Array[String] = []
	for key in mapping.keys():
		keys.append(str(key))
	keys.sort()
	return keys


static func tier_defs(rules: Dictionary = {}) -> Dictionary:
	var resolved := rules_catalog(rules)
	var recruitment: Dictionary = resolved.get("recruitment", {}) if typeof(resolved.get("recruitment", {})) == TYPE_DICTIONARY else {}
	var tiers_raw: Dictionary = recruitment.get("tiers", {}) if typeof(recruitment.get("tiers", {})) == TYPE_DICTIONARY else {}
	var result: Dictionary = {}
	for tier_id in tiers_raw.keys():
		var raw: Dictionary = tiers_raw[tier_id] if typeof(tiers_raw[tier_id]) == TYPE_DICTIONARY else {}
		var odds_raw: Dictionary = raw.get("kit_tier_odds_percent", {}) if typeof(raw.get("kit_tier_odds_percent", {})) == TYPE_DICTIONARY else {}
		var fixed_value: Variant = raw.get("fixed_pattern", null)
		var fixed_pattern := ""
		if fixed_value != null and str(fixed_value) != "":
			fixed_pattern = str(fixed_value)
		result[str(tier_id)] = {
			"tier_id": str(tier_id),
			"label": str(raw.get("label", str(tier_id).capitalize())),
			"cost": int(raw.get("cost", 0)),
			"candidates": int(raw.get("candidates", 1)),
			"positives": int(raw.get("positives", 1)),
			"flaws_min": int(raw.get("flaws_min", 1)),
			"flaws_max": int(raw.get("flaws_max", 1)),
			"mild_flaws_only": bool(raw.get("mild_flaws_only", false)),
			"mod_chance_percent": int(raw.get("mod_chance_percent", 0)),
			"guaranteed_mods": int(raw.get("guaranteed_mods", 0)),
			"kit_tier_odds_percent": {
				"issue": int(odds_raw.get("issue", 0)),
				"veteran": int(odds_raw.get("veteran", 0)),
				"signature": int(odds_raw.get("signature", 0)),
			},
			"pattern_choice": bool(raw.get("pattern_choice", false)),
			"fixed_pattern": fixed_pattern,
			"description": str(raw.get("description", "")),
			"obtained": str(raw.get("obtained", "")),
		}
	return result


static func _supported_patterns_for(
	era_id: String, kit_manifest: Variant = null, supported_patterns: Variant = null
) -> Array[String]:
	var source: Array = []
	var supplied := false
	if typeof(supported_patterns) == TYPE_ARRAY:
		source = (supported_patterns as Array).duplicate()
		supplied = true
	elif typeof(supported_patterns) == TYPE_NIL and typeof(kit_manifest) == TYPE_CALLABLE:
		var callable: Callable = kit_manifest as Callable
		var resolved: Variant = {}
		supplied = true
		if callable.get_argument_count() >= 1:
			resolved = callable.call(era_id)
		else:
			resolved = callable.call()
		if typeof(resolved) == TYPE_DICTIONARY and (resolved as Dictionary).has("supported_patterns"):
			source = ((resolved as Dictionary)["supported_patterns"] as Array).duplicate()
		elif typeof(resolved) == TYPE_ARRAY:
			source = (resolved as Array).duplicate()
	elif typeof(supported_patterns) == TYPE_NIL and typeof(kit_manifest) == TYPE_DICTIONARY:
		var manifest: Dictionary = kit_manifest as Dictionary
		if manifest.has("supported_patterns") and typeof(manifest["supported_patterns"]) == TYPE_ARRAY:
			source = (manifest["supported_patterns"] as Array).duplicate()
			supplied = true
		elif manifest.has("pattern_bindings") and typeof(manifest["pattern_bindings"]) == TYPE_DICTIONARY:
			source = (manifest["pattern_bindings"] as Dictionary).keys()
			supplied = true
	if not supplied:
		if era_id == "ww1":
			source = WW1_SUPPORTED_PATTERNS.duplicate()
		else:
			source = UNIVERSAL_PATTERNS.duplicate()
	var cleaned: Array[String] = []
	for pattern_value in source:
		var pattern_id := str(pattern_value)
		if not UNIVERSAL_PATTERNS.has(pattern_id):
			return []
		if not cleaned.has(pattern_id):
			cleaned.append(pattern_id)
	return cleaned


static func _identity_pools(identity: Dictionary) -> Dictionary:
	var look: Dictionary = identity.get("look", {}) if typeof(identity.get("look", {})) == TYPE_DICTIONARY else {}
	return {
		"skin_tone": (look.get("skin_tones", identity.get("skin_tones", [])) as Array).duplicate(),
		"age": (look.get("ages", identity.get("ages", [])) as Array).duplicate(),
		"build": (look.get("builds", identity.get("builds", [])) as Array).duplicate(),
		"facial_hair": (look.get("facial_hair", identity.get("facial_hair", [])) as Array).duplicate(),
	}


static func _identity_nicknames(identity: Dictionary) -> Array:
	var names: Variant = identity.get("nicknames", null)
	if names == null or (typeof(names) == TYPE_ARRAY and (names as Array).is_empty()):
		names = identity.get("callsigns", [])
	var result: Array = []
	if typeof(names) == TYPE_ARRAY:
		for value in (names as Array):
			result.append(str(value))
	return result


static func _unique_name(rng: SplitMix64, identity: Dictionary, used: Array) -> String:
	var first_names: Array = identity.get("first_names", []) as Array
	var last_names: Array = identity.get("last_names", []) as Array
	var candidate := ""
	for _attempt in range(64):
		candidate = "%s %s" % [str(rng.choice(first_names)), str(rng.choice(last_names))]
		if not used.has(candidate):
			return candidate
	var suffix := 2
	while used.has("%s %d" % [candidate, suffix]):
		suffix += 1
	return "%s %d" % [candidate, suffix]


static func _unique_uuid(rng: SplitMix64, used: Array) -> String:
	for _attempt in range(64):
		var candidate := "merc-%s" % u64_hex(rng.next_u64())
		if not used.has(candidate):
			return candidate
	return ""


static func _unique_nickname(rng: SplitMix64, identity: Dictionary, used: Array) -> String:
	var nicknames := _identity_nicknames(identity)
	var candidate := ""
	for _attempt in range(64):
		candidate = str(rng.choice(nicknames))
		if not used.has(candidate):
			return candidate
	var suffix := 2
	while used.has("%s-%d" % [candidate, suffix]):
		suffix += 1
	return "%s-%d" % [candidate, suffix]


static func _declared_domains(traits: Dictionary, trait_id: String) -> Array:
	var result: Array = []
	var entry: Dictionary = traits.get(trait_id, {}) if typeof(traits.get(trait_id, {})) == TYPE_DICTIONARY else {}
	for block_key in ["capability_modifiers", "capability_grants"]:
		var block: Variant = entry.get(block_key, {})
		if typeof(block) == TYPE_DICTIONARY:
			for domain in (block as Dictionary).keys():
				var domain_text := str(domain)
				if not result.has(domain_text):
					result.append(domain_text)
	return result


static func _combinations(items: Array, count: int) -> Array:
	var results: Array = []
	if count <= 0:
		results.append([])
		return results
	_combine_walk(items, count, 0, [], results)
	return results


static func _combine_walk(
	items: Array, count: int, start: int, current: Array, results: Array
) -> void:
	if current.size() == count:
		results.append(current.duplicate())
		return
	for index in range(start, items.size()):
		current.append(items[index])
		_combine_walk(items, count, index + 1, current, results)
		current.pop_back()


static func pick_traits(
	rng: SplitMix64,
	tier: Dictionary,
	rules: Dictionary = {},
	traits_catalog_dict: Dictionary = {}
) -> Array:
	var resolved_rules := rules_catalog(rules)
	var traits := traits_map(traits_catalog_dict)
	var positive_pool: Array = []
	var flaw_pool: Array = []
	for trait_id in _sorted_keys(traits):
		var entry: Dictionary = traits[trait_id] if typeof(traits[trait_id]) == TYPE_DICTIONARY else {}
		if str(entry.get("kind", "")) == "positive":
			positive_pool.append(trait_id)
	for trait_id in _sorted_keys(traits):
		var entry: Dictionary = traits[trait_id] if typeof(traits[trait_id]) == TYPE_DICTIONARY else {}
		if str(entry.get("kind", "")) == "flaw":
			if bool(tier.get("mild_flaws_only", false)) and not bool(entry.get("mild", false)):
				continue
			flaw_pool.append(trait_id)
	rng.shuffle(positive_pool)
	var flaw_count := int(tier.get("flaws_min", 1))
	if int(tier.get("flaws_max", 1)) > int(tier.get("flaws_min", 1)):
		var roll := rng.below(100)
		var recruitment: Dictionary = resolved_rules.get("recruitment", {}) if typeof(resolved_rules.get("recruitment", {})) == TYPE_DICTIONARY else {}
		var two_flaw_percent := int(recruitment.get("volunteer_two_flaw_percent", 35))
		if roll < two_flaw_percent:
			flaw_count = int(tier.get("flaws_min", 1)) + 1
		else:
			flaw_count = int(tier.get("flaws_min", 1))
		flaw_count = clampi(flaw_count, int(tier.get("flaws_min", 1)), int(tier.get("flaws_max", 1)))
	rng.shuffle(flaw_pool)
	var positives_count := int(tier.get("positives", 1))
	var pos_combos := _combinations(positive_pool, positives_count)
	var flaw_combos := _combinations(flaw_pool, flaw_count)
	for pos_combo_value in pos_combos:
		var pos_combo: Array = pos_combo_value as Array
		var used: Array = []
		var ok := true
		for trait_id in pos_combo:
			var domains := _declared_domains(traits, str(trait_id))
			for domain in domains:
				if used.has(domain):
					ok = false
					break
				used.append(domain)
			if not ok:
				break
		if not ok:
			continue
		for flaw_combo_value in flaw_combos:
			var flaw_combo: Array = flaw_combo_value as Array
			var duplicate := false
			for trait_id in flaw_combo:
				if pos_combo.has(trait_id):
					duplicate = true
					break
			if duplicate:
				continue
			var flaw_domains: Array = []
			var flaw_ok := true
			for trait_id in flaw_combo:
				for domain in _declared_domains(traits, str(trait_id)):
					if used.has(domain) or flaw_domains.has(domain):
						flaw_ok = false
						break
					flaw_domains.append(domain)
				if not flaw_ok:
					break
			if flaw_ok:
				var combined: Array = []
				for trait_id in pos_combo:
					combined.append(str(trait_id))
				for trait_id in flaw_combo:
					combined.append(str(trait_id))
				return combined
	return []


static func _roll_kit_tier(rng: SplitMix64, tier: Dictionary) -> String:
	var roll := rng.below(100)
	var odds: Dictionary = tier.get("kit_tier_odds_percent", {}) as Dictionary
	var issue := int(odds.get("issue", 0))
	var veteran := int(odds.get("veteran", 0))
	if roll < issue:
		return "issue"
	if roll < issue + veteran:
		return "veteran"
	return "signature"


static func _roll_mods(rng: SplitMix64, tier: Dictionary, rules: Dictionary) -> Array:
	var trait_rules: Dictionary = rules.get("trait_rules", {}) if typeof(rules.get("trait_rules", {})) == TYPE_DICTIONARY else {}
	var max_mods := int(trait_rules.get("max_mods", MAX_MODS))
	var mods: Array = []
	var families: Array = MOD_FAMILIES_SORTED.duplicate()
	if int(tier.get("guaranteed_mods", 0)) > 0:
		if mini(max_mods, 1) > 0:
			mods.append(str(rng.choice(families)))
		return mods
	var roll := rng.below(100)
	if roll < int(tier.get("mod_chance_percent", 0)):
		mods.append(str(rng.choice(families)))
	return mods


static func generate_candidate(
	rng_value: Variant,
	era_id: String = "ww1",
	tier_id: String = "volunteer",
	used_names: Array = [],
	used_uuids: Array = [],
	pattern_id: String = "",
	opts: Dictionary = {}
) -> Dictionary:
	var rng: SplitMix64
	if rng_value is SplitMix64:
		rng = rng_value as SplitMix64
	elif typeof(rng_value) == TYPE_INT or typeof(rng_value) == TYPE_FLOAT:
		rng = SplitMix64.new(int(rng_value))
	else:
		return {"error": "rng must be SplitMix64 or integer seed"}
	var identity := identity_catalog(_opt_dict(opts, "identity_catalog"))
	var rules := rules_catalog(_opt_dict(opts, "rules_catalog"))
	var traits_cat := traits_catalog(_opt_dict(opts, "traits_catalog"))
	var defs := tier_defs(rules)
	if not defs.has(tier_id):
		return {"error": "unknown recruitment tier %s" % tier_id}
	var tier: Dictionary = defs[tier_id] as Dictionary
	var pattern_choice := str(opts.get("pattern_choice", ""))
	var requested_pattern := pattern_id
	if not pattern_choice.is_empty():
		if not pattern_id.is_empty() and pattern_choice != pattern_id:
			return {"error": "pattern_choice and pattern_id disagree"}
		requested_pattern = pattern_choice
	var origins: Dictionary = identity.get("origins", {}) if typeof(identity.get("origins", {})) == TYPE_DICTIONARY else {}
	if origins.is_empty():
		return {"error": "identity catalog requires origins"}
	var look_pools := _identity_pools(identity)
	for pool_key in ["skin_tone", "age", "build", "facial_hair"]:
		if (look_pools[pool_key] as Array).is_empty():
			return {"error": "identity catalog look pool %s must be non-empty" % pool_key}
	var supported_arg: Variant = null
	if opts.has("supported_patterns"):
		supported_arg = opts.get("supported_patterns")
	var patterns := _supported_patterns_for(
		era_id, opts.get("kit_manifest", null), supported_arg
	)
	if patterns.is_empty():
		return {"error": "no supported patterns"}
	if requested_pattern.is_empty():
		if not str(tier.get("fixed_pattern", "")).is_empty():
			requested_pattern = str(tier["fixed_pattern"])
		else:
			requested_pattern = str(rng.choice(patterns))
	if not patterns.has(requested_pattern):
		return {"error": "pattern %s is not supported in era %s" % [requested_pattern, era_id]}
	if not str(tier.get("fixed_pattern", "")).is_empty() and requested_pattern != str(tier["fixed_pattern"]):
		return {"error": "tier %s requires fixed pattern %s" % [tier_id, str(tier["fixed_pattern"])]}
	var used_name_set: Array = used_names.duplicate()
	var used_uuid_set: Array = used_uuids.duplicate()
	var used_nickname_set: Array = []
	for nickname in _opt_array(opts, "used_nicknames"):
		used_nickname_set.append(str(nickname))
	var origin_ids := _sorted_keys(origins)
	var merc_name := _unique_name(rng, identity, used_name_set)
	var merc_uuid := _unique_uuid(rng, used_uuid_set)
	var origin_id := str(rng.choice(origin_ids))
	var origin_entry: Dictionary = origins[origin_id] as Dictionary
	var kit_tier := _roll_kit_tier(rng, tier)
	var trait_ids := pick_traits(rng, tier, rules, traits_cat)
	var mods := _roll_mods(rng, tier, rules)
	var look := {
		"skin_tone": str(rng.choice(look_pools["skin_tone"] as Array)),
		"age": str(rng.choice(look_pools["age"] as Array)),
		"build": str(rng.choice(look_pools["build"] as Array)),
		"facial_hair": str(rng.choice(look_pools["facial_hair"] as Array)),
	}
	var nickname := _unique_nickname(rng, identity, used_nickname_set)
	var candidate := {
		"uuid": merc_uuid,
		"name": merc_name,
		"nickname": nickname,
		"origin": {
			"era_id": era_id,
			"origin_id": origin_id,
			"label": str(origin_entry.get("label", "")),
			"background": str(origin_entry.get("background", "")),
		},
		"look": look,
		"recruit_tier": tier_id,
		"traits": trait_ids,
		"kit": {"pattern_id": requested_pattern, "tier": kit_tier, "mods": mods, "wear": 0},
		"wounded": false,
		"deeds": [],
		"scars": [],
		"record": {
			"contracts": 0, "hard_contracts": 0, "extracted": 0, "hard_extracted": 0,
			"downed": 0, "optional_objectives": 0, "last_contract_id": null,
			"last_mission_id": null, "last_era_id": null, "last_side": null,
		},
	}
	var error := MercenaryData.v4_validation_error(candidate, traits_cat, identity)
	if not error.is_empty():
		return {"error": error}
	return candidate


static func _company_records(company: Dictionary, include_intake: bool = true) -> Array:
	var records: Array = []
	for key in ["roster", "hall_of_fame", "veterans", "memorial"]:
		var list: Variant = company.get(key, [])
		if typeof(list) == TYPE_ARRAY:
			for item in (list as Array):
				records.append(item)
	var container_keys: Array = ["intake", "notice"] if include_intake else ["notice"]
	for container_key in container_keys:
		var container: Variant = company.get(container_key, {})
		if typeof(container) == TYPE_DICTIONARY:
			var candidates: Variant = (container as Dictionary).get("candidates", [])
			if typeof(candidates) == TYPE_ARRAY:
				for item in (candidates as Array):
					records.append(item)
	return records


static func company_used_names(company: Dictionary, include_intake: bool = true) -> Array:
	var names: Array = []
	for record in _company_records(company, include_intake):
		if typeof(record) == TYPE_DICTIONARY:
			var value := str((record as Dictionary).get("name", ""))
			if not value.is_empty():
				names.append(value)
	return names


static func company_used_uuids(company: Dictionary, include_intake: bool = true) -> Array:
	var uuids: Array = []
	for record in _company_records(company, include_intake):
		if typeof(record) == TYPE_DICTIONARY:
			var value := str((record as Dictionary).get("uuid", ""))
			if not value.is_empty():
				uuids.append(value)
	return uuids


static func company_used_nicknames(company: Dictionary, include_intake: bool = true) -> Array:
	var nicknames: Array = []
	for record in _company_records(company, include_intake):
		if typeof(record) == TYPE_DICTIONARY:
			var record_map: Dictionary = record as Dictionary
			var value := str(record_map.get("nickname", record_map.get("callsign", "")))
			if not value.is_empty():
				nicknames.append(value)
	return nicknames


static func roll_intake(company: Dictionary, opts: Dictionary = {}) -> Array:
	var rules := rules_catalog(_opt_dict(opts, "rules_catalog"))
	var era_id := str(company.get("active_era_id", "ww1"))
	var intake: Dictionary = company.get("intake", {}) as Dictionary
	var cycle := int(company.get("cycle", 0))
	var nonce := int(intake.get("nonce", 0))
	var recruitment: Dictionary = rules.get("recruitment", {}) if typeof(rules.get("recruitment", {})) == TYPE_DICTIONARY else {}
	var intake_count := int(opts.get("count", recruitment.get("intake_count", 3)))
	var supported_arg: Variant = null
	if opts.has("supported_patterns"):
		supported_arg = opts.get("supported_patterns")
	var patterns := _supported_patterns_for(era_id, opts.get("kit_manifest", null), supported_arg)
	if patterns.size() < intake_count:
		return []
	var rng := SplitMix64.new(seed_for([int(company.get("seed", 0)), "intake", cycle, nonce, era_id]))
	var patterns_order: Array = []
	for pattern in patterns:
		patterns_order.append(pattern)
	rng.shuffle(patterns_order)
	var used_names := company_used_names(company, false)
	var used_uuids := company_used_uuids(company, false)
	var used_nicknames := company_used_nicknames(company, false)
	var defs := tier_defs(rules)
	if not defs.has("volunteer"):
		return []
	var candidates: Array = []
	for index in range(intake_count):
		var candidate := generate_candidate(
			rng,
			era_id,
			"volunteer",
			used_names,
			used_uuids,
			str(patterns_order[index % patterns_order.size()]),
			{
				"used_nicknames": used_nicknames,
				"identity_catalog": opts.get("identity_catalog", {}),
				"traits_catalog": opts.get("traits_catalog", {}),
				"rules_catalog": rules,
				"kit_manifest": opts.get("kit_manifest", null),
				"supported_patterns": supported_arg,
			}
		)
		if candidate.has("error"):
			return []
		used_names.append(str(candidate["name"]))
		used_uuids.append(str(candidate["uuid"]))
		used_nicknames.append(str(candidate["nickname"]))
		candidates.append(candidate)
	intake["candidates"] = candidates
	intake["cycle"] = cycle
	intake["era_id"] = era_id
	company["intake"] = intake
	return candidates


static func post_notice(
	company: Dictionary, tier_id: String, pattern_choice: String = "", opts: Dictionary = {}
) -> bool:
	var rules := rules_catalog(_opt_dict(opts, "rules_catalog"))
	var recruitment: Dictionary = rules.get("recruitment", {}) if typeof(rules.get("recruitment", {})) == TYPE_DICTIONARY else {}
	var notice_tiers: Array = recruitment.get("notice_tiers", NOTICE_TIERS) as Array
	if not notice_tiers.has(tier_id):
		return false
	var defs := tier_defs(rules)
	if not defs.has(tier_id):
		return false
	var tier: Dictionary = defs[tier_id] as Dictionary
	var notice: Dictionary = company.get("notice", {}) as Dictionary
	if bool(notice.get("used", false)):
		return false
	if int(notice.get("cycle", -1)) == int(company.get("cycle", 0)) and notice.get("tier", null) != null and str(notice.get("tier", "")) != "":
		return false
	var max_roster := int(rules.get("max_roster", 3))
	var roster: Array = company.get("roster", []) as Array
	if roster.size() >= max_roster:
		return false
	var notice_candidates: Array = notice.get("candidates", []) as Array
	if notice_candidates.size() > 0:
		return false
	var ledger: Dictionary = company.get("ledger", {}) as Dictionary
	var funds_before := int(ledger.get("funds", 0))
	var cost := int(tier.get("cost", 0))
	if funds_before < cost:
		return false
	var era_id := str(company.get("active_era_id", "ww1"))
	var supported_arg: Variant = null
	if opts.has("supported_patterns"):
		supported_arg = opts.get("supported_patterns")
	var patterns := _supported_patterns_for(era_id, opts.get("kit_manifest", null), supported_arg)
	var chosen_pattern := ""
	if pattern_choice.is_empty():
		if patterns.is_empty():
			return false
		chosen_pattern = patterns[0]
	else:
		chosen_pattern = pattern_choice
		if not patterns.has(chosen_pattern):
			return false
	var cycle := int(company.get("cycle", 0))
	var rng := SplitMix64.new(
		seed_for([int(company.get("seed", 0)), "notice", cycle, era_id, tier_id, chosen_pattern])
	)
	var candidates_count := int(tier.get("candidates", recruitment.get("notice_candidates", 2)))
	if patterns.size() < candidates_count:
		return false
	var other_patterns: Array = []
	for pattern in patterns:
		if pattern != chosen_pattern:
			other_patterns.append(pattern)
	rng.shuffle(other_patterns)
	var pattern_sequence: Array = [chosen_pattern]
	for index in range(candidates_count - 1):
		pattern_sequence.append(other_patterns[index % other_patterns.size()])
	var used_names := company_used_names(company)
	var used_uuids := company_used_uuids(company)
	var used_nicknames := company_used_nicknames(company)
	var candidates: Array = []
	for index in range(candidates_count):
		var candidate := generate_candidate(
			rng,
			era_id,
			tier_id,
			used_names,
			used_uuids,
			str(pattern_sequence[index]),
			{
				"used_nicknames": used_nicknames,
				"identity_catalog": opts.get("identity_catalog", {}),
				"traits_catalog": opts.get("traits_catalog", {}),
				"rules_catalog": rules,
				"kit_manifest": opts.get("kit_manifest", null),
				"supported_patterns": supported_arg,
			}
		)
		if candidate.has("error"):
			return false
		used_names.append(str(candidate["name"]))
		used_uuids.append(str(candidate["uuid"]))
		used_nicknames.append(str(candidate["nickname"]))
		candidates.append(candidate)
	ledger["funds"] = funds_before - cost
	var entries: Array = ledger.get("entries", []) as Array
	entries.append({
		"kind": "recruitment_notice",
		"tier": tier_id,
		"amount": -cost,
		"cycle": cycle,
		"ledger_before": funds_before,
		"ledger_after": funds_before - cost,
	})
	ledger["entries"] = entries
	company["ledger"] = ledger
	notice["used"] = true
	notice["cycle"] = cycle
	notice["tier"] = tier_id
	notice["cost"] = cost
	notice["pattern_choice"] = chosen_pattern
	notice["candidates"] = candidates
	company["notice"] = notice
	return true


static func hire_candidate(company: Dictionary, source: String, index: int) -> Variant:
	var max_roster := 3
	var roster: Array = company.get("roster", []) as Array
	if roster.size() >= max_roster:
		return null
	if index < 0:
		return null
	if source != "intake" and source != "notice":
		return null
	var container: Dictionary = company.get(source, {}) as Dictionary
	var candidates: Array = container.get("candidates", []) as Array
	if index >= candidates.size():
		return null
	var merc: Variant = candidates[index]
	candidates.remove_at(index)
	container["candidates"] = candidates
	company[source] = container
	roster.append(merc)
	company["roster"] = roster
	return merc


static func advance_cycle(company: Dictionary, opts: Dictionary = {}) -> Array:
	company["cycle"] = int(company.get("cycle", 0)) + 1
	var cycle := int(company["cycle"])
	var notice: Dictionary = company.get("notice", {}) as Dictionary
	notice["cycle"] = cycle
	notice["used"] = false
	notice["tier"] = null
	notice["cost"] = 0
	notice["pattern_choice"] = null
	notice["candidates"] = []
	company["notice"] = notice
	var intake: Dictionary = company.get("intake", {}) as Dictionary
	intake["nonce"] = 0
	intake["cycle"] = cycle
	intake["era_id"] = str(company.get("active_era_id", "ww1"))
	company["intake"] = intake
	return roll_intake(company, opts)


static func ensure_free_floor(company: Dictionary, opts: Dictionary = {}) -> bool:
	var roster: Array = company.get("roster", []) as Array
	if roster.size() > 0:
		return false
	var intake: Dictionary = company.get("intake", {}) as Dictionary
	var candidates: Array = intake.get("candidates", []) as Array
	if candidates.size() > 0:
		return false
	var rules := rules_catalog(_opt_dict(opts, "rules_catalog"))
	var recruitment: Dictionary = rules.get("recruitment", {}) if typeof(rules.get("recruitment", {})) == TYPE_DICTIONARY else {}
	var refill_count := int(opts.get("count", recruitment.get("emergency_refill_count", 3)))
	intake["nonce"] = int(intake.get("nonce", 0)) + 1
	intake["era_id"] = str(company.get("active_era_id", "ww1"))
	company["intake"] = intake
	var roll_opts := opts.duplicate(true)
	roll_opts["count"] = refill_count
	var rolled := roll_intake(company, roll_opts)
	if rolled.is_empty():
		return false
	var ledger: Dictionary = company.get("ledger", {}) as Dictionary
	var funds := int(ledger.get("funds", 0))
	var entries: Array = ledger.get("entries", []) as Array
	var uuids: Array = []
	for merc in rolled:
		uuids.append(str((merc as Dictionary).get("uuid", "")))
	entries.append({
		"kind": "emergency_volunteer_intake",
		"amount": 0,
		"cycle": int(company.get("cycle", 0)),
		"ledger_before": funds,
		"ledger_after": funds,
		"candidates": uuids,
	})
	ledger["entries"] = entries
	company["ledger"] = ledger
	return true
