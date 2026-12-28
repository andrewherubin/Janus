class_name CompanyRules
extends RefCounted

## Company, ledger, settlement, treatment, retirement, Hall and legacy rules
## mirroring Python game/src/core/company.py.

const DEFAULT_ACTIVE_ERA := "ww1"
const DEFAULT_SIDE := "british_commonwealth"
const MAX_MODS: int = 2
const MOD_FAMILIES_SORTED: Array[String] = ["care", "field", "grip", "load", "sight", "signal"]


static func _truthy(value: Variant) -> bool:
	if value == null:
		return false
	if typeof(value) == TYPE_BOOL:
		return value
	return bool(value)


static func _rules(rules_catalog: Dictionary = {}) -> Dictionary:
	return RecruitmentRules.rules_catalog(rules_catalog)


static func _deeds_catalog(deeds_catalog: Dictionary = {}) -> Dictionary:
	return RecruitmentRules.deeds_catalog(deeds_catalog)


static func _traits_catalog(traits_catalog: Dictionary = {}) -> Dictionary:
	return RecruitmentRules.traits_catalog(traits_catalog)


static func _company_id(seed_value: int, era_id: String) -> String:
	return "company-%s" % RecruitmentRules.u64_hex(
		RecruitmentRules.seed_for(["company", era_id, seed_value])
	)


static func _ledger_apply(company: Dictionary, kind: String, amount: int, fields: Dictionary = {}) -> Dictionary:
	var ledger: Dictionary = company.get("ledger", {}) as Dictionary
	var before := int(ledger.get("funds", 0))
	var proposed := before + amount
	var after := maxi(0, proposed)
	var actual_delta := after - before
	ledger["funds"] = after
	var entry: Dictionary = {
		"kind": kind,
		"amount": actual_delta,
		"ledger_before": before,
		"ledger_after": after,
	}
	for key in fields.keys():
		entry[key] = fields[key]
	var entries: Array = ledger.get("entries", []) as Array
	entries.append(entry)
	ledger["entries"] = entries
	company["ledger"] = ledger
	return entry


static func append_ledger_entry(company: Dictionary, entry: Dictionary) -> Dictionary:
	var stored: Dictionary = entry.duplicate(true)
	var funds := int((company.get("ledger", {}) as Dictionary).get("funds", 0))
	if not stored.has("ledger_before"):
		stored["ledger_before"] = funds
	if not stored.has("ledger_after"):
		stored["ledger_after"] = funds
	var ledger: Dictionary = company.get("ledger", {}) as Dictionary
	var entries: Array = ledger.get("entries", []) as Array
	entries.append(stored)
	ledger["entries"] = entries
	company["ledger"] = ledger
	return stored


static func found_company(seed_value: int = 1916, era_id: String = DEFAULT_ACTIVE_ERA, opts: Dictionary = {}) -> Dictionary:
	var rules := _rules(RecruitmentRules._opt_dict(opts, "rules_catalog"))
	var defs := RecruitmentRules.tier_defs(rules)
	var ledger_rules: Dictionary = rules.get("ledger", {}) if typeof(rules.get("ledger", {})) == TYPE_DICTIONARY else {}
	var starting_funds := int(ledger_rules.get("starting_funds", 120))
	var max_roster := int(rules.get("max_roster", 3))
	var company := {
		"id": _company_id(seed_value, era_id),
		"seed": seed_value,
		"active_era_id": era_id,
		"max_roster": max_roster,
		"ledger": {"funds": starting_funds, "entries": []},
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
	var founder_tier: Dictionary = defs.get("founder", {}) as Dictionary
	if founder_tier.is_empty():
		return {"error": "rules catalog missing founder tier"}
	var fixed_pattern := str(founder_tier.get("fixed_pattern", ""))
	if fixed_pattern.is_empty():
		fixed_pattern = "line"
	var founder_rng := RecruitmentRules.SplitMix64.new(
		RecruitmentRules.seed_for([seed_value, "founder", era_id])
	)
	var found_opts := {
		"used_nicknames": [],
		"pattern_choice": fixed_pattern,
		"identity_catalog": opts.get("identity_catalog", {}),
		"traits_catalog": opts.get("traits_catalog", {}),
		"rules_catalog": rules,
		"kit_manifest": opts.get("kit_manifest", null),
		"supported_patterns": opts.get("supported_patterns", null),
	}
	var founder := RecruitmentRules.generate_candidate(
		founder_rng, era_id, "founder", [], [], fixed_pattern, found_opts
	)
	if founder.has("error"):
		return {"error": str(founder["error"])}
	(founder["kit"] as Dictionary)["tier"] = "issue"
	(company["roster"] as Array).append(founder)
	RecruitmentRules.roll_intake(company, {
		"identity_catalog": opts.get("identity_catalog", {}),
		"traits_catalog": opts.get("traits_catalog", {}),
		"rules_catalog": rules,
		"kit_manifest": opts.get("kit_manifest", null),
		"supported_patterns": opts.get("supported_patterns", null),
	})
	return company


static func find_merc(company: Dictionary, merc_uuid: String) -> Variant:
	for merc in (company.get("roster", []) as Array):
		if typeof(merc) == TYPE_DICTIONARY and str((merc as Dictionary).get("uuid", "")) == merc_uuid:
			return merc
	return null


static func _find_merc_index(company: Dictionary, merc_uuid: String) -> int:
	var roster: Array = company.get("roster", []) as Array
	for index in range(roster.size()):
		if typeof(roster[index]) == TYPE_DICTIONARY and str((roster[index] as Dictionary).get("uuid", "")) == merc_uuid:
			return index
	return -1


static func _field(source: Variant, names: Array, default_value: Variant = null) -> Variant:
	if typeof(source) == TYPE_DICTIONARY:
		for name in names:
			if (source as Dictionary).has(name) and (source as Dictionary)[name] != null:
				return (source as Dictionary)[name]
		return default_value
	if source != null and typeof(source) == TYPE_OBJECT:
		for name in names:
			var value: Variant = (source as Object).get(str(name))
			if value != null:
				return value
	return default_value


static func _outcome_facts(outcome: Variant, explicit: Dictionary) -> Dictionary:
	var facts := {
		"objectives_completed": null,
		"extracted": null,
		"downed": null,
		"optional_complete": null,
		"killed": null,
		"hard": null,
		"player_count": 1,
		"events": [],
		"field_mod_choice": null,
		"mission_bindings": null,
		"mission_kind": null,
	}
	if typeof(outcome) == TYPE_STRING:
		var status := str(outcome).strip_edges().to_lower()
		if ["killed", "dead", "left_behind"].has(status):
			facts["killed"] = true
			facts["extracted"] = false
		elif ["extracted", "completed", "victory"].has(status):
			facts["extracted"] = true
		elif ["not_extracted", "withdrawn", "aborted", "failed"].has(status):
			facts["extracted"] = false
		elif not status.is_empty():
			return {"error": "unknown settlement outcome"}
	elif typeof(outcome) == TYPE_DICTIONARY:
		var outcome_map: Dictionary = outcome as Dictionary
		var status_raw: Variant = outcome_map.get("status", null)
		if typeof(status_raw) == TYPE_STRING and not str(status_raw).strip_edges().is_empty():
			var status_facts := _outcome_facts(str(status_raw), {})
			if status_facts.has("error"):
				return status_facts
			for key in status_facts.keys():
				if status_facts[key] != null and status_facts[key] != []:
					facts[key] = status_facts[key]
		var key_pairs := [
			["objectives_completed", "objectives_completed"],
			["objectives_complete", "objectives_completed"],
			["objectives", "objectives_completed"],
			["extracted", "extracted"],
			["survived", "extracted"],
			["downed", "downed"],
			["optional_complete", "optional_complete"],
			["optional_done", "optional_complete"],
			["optional_objectives_complete", "optional_complete"],
			["killed", "killed"],
			["dead", "killed"],
			["left_behind", "killed"],
			["hard", "hard"],
			["is_hard", "hard"],
			["player_count", "player_count"],
			["field_mod_choice", "field_mod_choice"],
			["mission_bindings", "mission_bindings"],
			["mission_kind", "mission_kind"],
			["kind", "mission_kind"],
		]
		for pair in key_pairs:
			var source_key := str(pair[0])
			if outcome_map.has(source_key) and outcome_map[source_key] != null:
				facts[str(pair[1])] = outcome_map[source_key]
		for key in ["events", "deeds_events", "outcome_events"]:
			if outcome_map.has(key) and typeof(outcome_map[key]) == TYPE_ARRAY:
				for item in (outcome_map[key] as Array):
					(facts["events"] as Array).append(str(item))
	elif outcome != null:
		return {"error": "settlement outcome must be a mapping, status string or null"}
	for key in explicit.keys():
		if explicit[key] != null:
			facts[key] = explicit[key]
	if _truthy(facts["killed"]) and _truthy(facts["extracted"]):
		return {"error": "a mercenary cannot be extracted and killed"}
	if _truthy(facts["killed"]):
		facts["extracted"] = false
	if facts["extracted"] == null:
		facts["extracted"] = not _truthy(facts["killed"])
	if facts["objectives_completed"] == null:
		facts["objectives_completed"] = _truthy(facts["extracted"])
	var count := int(facts["player_count"] if facts["player_count"] != null else 1)
	if count <= 0:
		count = 1
	facts["player_count"] = count
	return facts


static func _field_mod_offer(company: Dictionary, merc: Dictionary, contract_id: String) -> Array:
	var kit: Dictionary = merc.get("kit", {}) as Dictionary
	var mods: Array = kit.get("mods", []) as Array
	if mods.size() >= MAX_MODS:
		return []
	var pool: Array = []
	for mod_id in MOD_FAMILIES_SORTED:
		if not mods.has(mod_id):
			pool.append(mod_id)
	if pool.is_empty():
		return []
	var rng := RecruitmentRules.SplitMix64.new(
		RecruitmentRules.seed_for([
			int(company.get("seed", 0)), "field_mod", int(company.get("contracts_settled", 0)),
			str(merc.get("uuid", "")), contract_id,
		])
	)
	rng.shuffle(pool)
	return pool.slice(0, mini(2, pool.size()))


static func apply_field_mod(company: Dictionary, merc_uuid: String, mod_id: String) -> bool:
	var merc_value: Variant = find_merc(company, merc_uuid)
	if merc_value == null:
		return false
	if not RecruitmentRules.MOD_FAMILIES_SORTED.has(mod_id):
		return false
	var merc: Dictionary = merc_value as Dictionary
	var kit: Dictionary = merc.get("kit", {}) as Dictionary
	var mods: Array = kit.get("mods", []) as Array
	if mods.has(mod_id) or mods.size() >= MAX_MODS:
		return false
	mods.append(mod_id)
	kit["mods"] = mods
	merc["kit"] = kit
	var funds := int((company.get("ledger", {}) as Dictionary).get("funds", 0))
	append_ledger_entry(company, {
		"kind": "field_mod",
		"amount": 0,
		"merc_uuid": merc_uuid,
		"mod_id": mod_id,
		"ledger_before": funds,
		"ledger_after": funds,
	})
	return true


static func _mark_served(
	mercenary: Dictionary, hard: bool, optional_objective: bool,
	contract_id: String, mission_id: String, era_id: String, side: String
) -> void:
	var record: Dictionary = mercenary.get("record", {}) as Dictionary
	record["contracts"] = int(record.get("contracts", 0)) + 1
	if hard:
		record["hard_contracts"] = int(record.get("hard_contracts", 0)) + 1
	if optional_objective:
		record["optional_objectives"] = int(record.get("optional_objectives", 0)) + 1
	record["last_contract_id"] = contract_id
	record["last_mission_id"] = mission_id
	record["last_era_id"] = era_id
	record["last_side"] = side
	mercenary["record"] = record


static func settle_contract(
	company: Dictionary,
	contract: Variant,
	merc_uuid: String,
	outcome: Variant = null,
	deeds_events: Array = [],
	opts: Dictionary = {}
) -> Dictionary:
	var merc_value: Variant = find_merc(company, merc_uuid)
	if merc_value == null:
		return {"error": "mercenary not in roster"}
	var merc: Dictionary = merc_value as Dictionary
	var explicit := {
		"objectives_completed": opts.get("objectives_completed", null),
		"extracted": opts.get("extracted", null),
		"downed": opts.get("downed", null),
		"optional_complete": opts.get("optional_complete", null),
		"killed": opts.get("killed", null),
		"hard": opts.get("hard", null),
		"player_count": opts.get("player_count", null),
		"field_mod_choice": opts.get("field_mod_choice", null),
		"mission_bindings": opts.get("mission_bindings", null),
		"mission_kind": opts.get("mission_kind", null),
	}
	var facts := _outcome_facts(outcome, explicit)
	if facts.has("error"):
		return facts
	var events: Array = []
	for event in deeds_events:
		events.append(str(event))
	for event in (facts.get("events", []) as Array):
		events.append(str(event))
	var deduped_events: Array = []
	for event in events:
		if not deduped_events.has(event):
			deduped_events.append(event)
	events = deduped_events
	var rules := _rules(RecruitmentRules._opt_dict(opts, "rules_catalog"))
	var deeds_catalog := _deeds_catalog(RecruitmentRules._opt_dict(opts, "deeds_catalog"))
	var traits_catalog := _traits_catalog(RecruitmentRules._opt_dict(opts, "traits_catalog"))
	var ledger_rules: Dictionary = rules.get("ledger", {}) if typeof(rules.get("ledger", {})) == TYPE_DICTIONARY else {}
	var hard_value: Variant = facts["hard"]
	var hard := _truthy(hard_value) if hard_value != null else _truthy(_field(contract, ["hard", "is_hard"], false))
	var contract_id := str(_field(contract, ["contract_id", "id"], facts.get("contract_id", "")))
	if contract_id == "null":
		contract_id = ""
	var mission_id := str(_field(contract, ["mission_id", "id"], contract_id))
	if mission_id == "null" or mission_id.is_empty():
		mission_id = contract_id
	var contract_label := str(_field(contract, ["label", "name"], mission_id))
	if contract_label == "null":
		contract_label = mission_id
	var era_id := str(_field(contract, ["era_id", "era"], "ww1"))
	var side := str(_field(contract, ["side", "player_side"], DEFAULT_SIDE))
	var kind_value: Variant = facts.get("mission_kind", null)
	if kind_value == null:
		kind_value = _field(contract, ["kind", "mission_kind"], null)
	var eligible_before := DeedsRules.is_legend_eligible(merc, rules)
	var ledger_before := int((company.get("ledger", {}) as Dictionary).get("funds", 0))
	var base_fee := 0
	var optional_bonus := 0
	var payout := 0
	if _truthy(facts["extracted"]) and _truthy(facts["objectives_completed"]):
		base_fee = int(ledger_rules.get("hard_fee", 180)) if hard else int(ledger_rules.get("standard_fee", 120))
		if _truthy(facts["optional_complete"]):
			optional_bonus = int(ledger_rules.get("optional_bonus", 30))
		payout = base_fee + optional_bonus
	var deeds_earned: Array = []
	var field_offer: Array = []
	var field_applied := ""
	var memorial_record: Variant = null
	var status := "not_extracted"
	var gratuity := 0
	var scars_added: Array = []
	var mods_lost: Array = []
	var kit_lost := false
	var result: Dictionary = {}
	if _truthy(facts["killed"]):
		status = "killed"
		var gratuity_cap := int(ledger_rules.get("death_gratuity", 15))
		gratuity = mini(gratuity_cap, maxi(0, ledger_before))
		_mark_served(merc, hard, _truthy(facts["optional_complete"]), contract_id, mission_id, era_id, side)
		var tier_at_death := DeedsRules.legend_tier(merc, rules)
		mods_lost = ((merc.get("kit", {}) as Dictionary).get("mods", []) as Array).duplicate()
		kit_lost = true
		memorial_record = merc.duplicate(true)
		var memorial_map: Dictionary = memorial_record as Dictionary
		memorial_map["killed_contract_id"] = contract_id
		memorial_map["killed_mission_id"] = mission_id
		memorial_map["killed_era_id"] = era_id
		memorial_map["killed_side"] = side
		memorial_map["killed_hard"] = hard
		memorial_map["contracts_served"] = int((merc["record"] as Dictionary).get("contracts", 0))
		memorial_map["legend_elect"] = eligible_before
		memorial_map["legend_tier_at_death"] = tier_at_death
		memorial_map["kit_lost"] = true
		memorial_map["killed_cycle"] = int(company.get("cycle", 0))
		var roster_index := _find_merc_index(company, merc_uuid)
		if roster_index >= 0:
			(company["roster"] as Array).remove_at(roster_index)
		(company["memorial"] as Array).append(memorial_record)
		_ledger_apply(company, "contract_killed", -gratuity, {
			"contract_id": contract_id,
			"mission_id": mission_id,
			"merc_uuid": merc_uuid,
			"fee": 0,
			"optional_bonus": 0,
			"payout": 0,
			"gratuity": gratuity,
			"lost_kit": true,
		})
		result = {
			"status": "killed",
			"outcome": "killed",
			"merc_uuid": merc_uuid,
			"merc_name": MercenaryData.display_name_from(merc),
			"contract_id": contract_id,
			"mission_id": mission_id,
			"fee": 0,
			"optional_bonus": 0,
			"payout": 0,
			"gratuity": gratuity,
			"ledger_before": ledger_before,
			"ledger_after": int((company["ledger"] as Dictionary).get("funds", 0)),
			"deeds_earned": [],
			"deeds": [],
			"wounded_after": false,
			"wounded": false,
			"scars_added": [],
			"kit_lost": true,
			"mods_lost": mods_lost,
			"field_mod_offer": [],
			"field_mod_applied": "",
			"legend_tier_after": tier_at_death,
			"became_legend_elect": false,
			"legend_elect_at_death": eligible_before,
			"memorial": memorial_record,
			"roster_count": (company["roster"] as Array).size(),
		}
	elif _truthy(facts["extracted"]):
		status = "extracted"
		var clean := not _truthy(facts["downed"])
		var record: Dictionary = merc.get("record", {}) as Dictionary
		record["contracts"] = int(record.get("contracts", 0)) + 1
		if hard:
			record["hard_contracts"] = int(record.get("hard_contracts", 0)) + 1
		if _truthy(facts["optional_complete"]):
			record["optional_objectives"] = int(record.get("optional_objectives", 0)) + 1
		if _truthy(facts["objectives_completed"]):
			record["extracted"] = int(record.get("extracted", 0)) + 1
			if hard:
				record["hard_extracted"] = int(record.get("hard_extracted", 0)) + 1
		record["last_contract_id"] = contract_id
		record["last_mission_id"] = mission_id
		record["last_era_id"] = era_id
		record["last_side"] = side
		merc["record"] = record
		var kit: Dictionary = merc.get("kit", {}) as Dictionary
		kit["wear"] = int(kit.get("wear", 0)) + 1
		merc["kit"] = kit
		if not clean:
			record["downed"] = int(record.get("downed", 0)) + 1
			merc["wounded"] = true
			var scar := {
				"mission_id": mission_id,
				"contract_id": contract_id,
				"label": contract_label,
				"era_id": era_id,
				"side": side,
			}
			(merc["scars"] as Array).append(scar)
			scars_added.append(contract_label)
		else:
			merc["wounded"] = false
		var bindings_value: Variant = facts.get("mission_bindings", null)
		if bindings_value == null:
			bindings_value = opts.get("mission_bindings", null)
		var bindings_dict: Dictionary = {}
		if typeof(bindings_value) == TYPE_DICTIONARY:
			bindings_dict = bindings_value as Dictionary
		deeds_earned = DeedsRules.derive_deeds(events, bindings_dict, {
			"objectives_completed": _truthy(facts["objectives_completed"]),
			"extracted": true,
			"optional_complete": _truthy(facts["optional_complete"]),
			"downed": _truthy(facts["downed"]),
			"hard": hard,
			"killed": false,
			"mission_kind": kind_value,
			"player_count": int(facts["player_count"]),
			"no_lane_breach": _truthy(_field(contract, ["no_lane_breach", "no_breach"], false)),
			"all_waves_repelled": _truthy(_field(contract, ["all_waves_repelled"], false)),
			"deed_catalog": deeds_catalog,
		})
		for deed_id in deeds_earned:
			(merc["deeds"] as Array).append({
				"deed_id": str(deed_id),
				"contract_id": contract_id,
				"mission_id": mission_id,
				"era_id": era_id,
				"side": side,
				"hard": hard,
			})
		_ledger_apply(company, "contract_extracted", payout, {
			"contract_id": contract_id,
			"mission_id": mission_id,
			"merc_uuid": merc_uuid,
			"fee": base_fee,
			"optional_bonus": optional_bonus,
			"payout": payout,
			"gratuity": 0,
			"lost_kit": false,
		})
		company["fees_earned"] = int(company.get("fees_earned", 0)) + payout
		var kit_mods: Array = (merc["kit"] as Dictionary).get("mods", []) as Array
		if _truthy(facts["objectives_completed"]) and (hard or _truthy(facts["optional_complete"])) and kit_mods.size() < MAX_MODS:
			field_offer = _field_mod_offer(company, merc, contract_id)
			var chosen: Variant = facts.get("field_mod_choice", null)
			if chosen != null and field_offer.has(str(chosen)):
				if apply_field_mod(company, merc_uuid, str(chosen)):
					field_applied = str(chosen)
		var legend_tier_after := DeedsRules.legend_tier(merc, rules)
		result = {
			"status": "extracted",
			"outcome": "extracted",
			"merc_uuid": merc_uuid,
			"merc_name": MercenaryData.display_name_from(merc),
			"contract_id": contract_id,
			"mission_id": mission_id,
			"objectives_completed": _truthy(facts["objectives_completed"]),
			"optional_complete": _truthy(facts["optional_complete"]),
			"fee": base_fee,
			"optional_bonus": optional_bonus,
			"payout": payout,
			"gratuity": 0,
			"ledger_before": ledger_before,
			"ledger_after": int((company["ledger"] as Dictionary).get("funds", 0)),
			"deeds_earned": deeds_earned,
			"deeds": deeds_earned,
			"wounded_after": _truthy(merc.get("wounded", false)),
			"wounded": _truthy(merc.get("wounded", false)),
			"scars_added": scars_added,
			"kit_lost": false,
			"mods_lost": [],
			"field_mod_offer": field_offer,
			"field_mod_applied": field_applied,
			"legend_tier_after": legend_tier_after,
			"became_legend_elect": (not eligible_before and DeedsRules.is_legend_eligible(merc, rules)),
			"legend_elect_at_death": false,
			"memorial": null,
			"roster_count": (company["roster"] as Array).size(),
		}
	else:
		status = "not_extracted"
		_ledger_apply(company, "contract_not_extracted", 0, {
			"contract_id": contract_id,
			"mission_id": mission_id,
			"merc_uuid": merc_uuid,
			"fee": 0,
			"optional_bonus": 0,
			"payout": 0,
			"gratuity": 0,
			"lost_kit": false,
		})
		result = {
			"status": "not_extracted",
			"outcome": "not_extracted",
			"merc_uuid": merc_uuid,
			"merc_name": MercenaryData.display_name_from(merc),
			"contract_id": contract_id,
			"mission_id": mission_id,
			"fee": 0,
			"optional_bonus": 0,
			"payout": 0,
			"gratuity": 0,
			"ledger_before": ledger_before,
			"ledger_after": int((company["ledger"] as Dictionary).get("funds", 0)),
			"deeds_earned": [],
			"deeds": [],
			"wounded_after": _truthy(merc.get("wounded", false)),
			"wounded": _truthy(merc.get("wounded", false)),
			"scars_added": [],
			"kit_lost": false,
			"mods_lost": [],
			"field_mod_offer": [],
			"field_mod_applied": "",
			"legend_tier_after": DeedsRules.legend_tier(merc, rules),
			"became_legend_elect": false,
			"legend_elect_at_death": false,
			"memorial": null,
			"roster_count": (company["roster"] as Array).size(),
		}
	company["contracts_settled"] = int(company.get("contracts_settled", 0)) + 1
	var cycle_opts := {
		"identity_catalog": opts.get("identity_catalog", {}),
		"traits_catalog": opts.get("traits_catalog", {}),
		"rules_catalog": rules,
		"kit_manifest": opts.get("kit_manifest", null),
		"supported_patterns": opts.get("supported_patterns", null),
	}
	RecruitmentRules.advance_cycle(company, cycle_opts)
	RecruitmentRules.ensure_free_floor(company, cycle_opts)
	result["cycle"] = int(company.get("cycle", 0))
	var intake_candidates: Array = (company.get("intake", {}) as Dictionary).get("candidates", []) as Array
	result["draft_uuid"] = str((intake_candidates[0] as Dictionary).get("uuid", "")) if intake_candidates.size() > 0 else ""
	result["roster_count"] = (company.get("roster", []) as Array).size()
	result["status"] = status
	return result


static func treat_wound(company: Dictionary, merc_uuid: String, opts: Dictionary = {}) -> bool:
	var merc_value: Variant = find_merc(company, merc_uuid)
	if merc_value == null:
		return false
	var merc: Dictionary = merc_value as Dictionary
	if not _truthy(merc.get("wounded", false)):
		return false
	var rules := _rules(RecruitmentRules._opt_dict(opts, "rules_catalog"))
	var ledger_rules: Dictionary = rules.get("ledger", {}) if typeof(rules.get("ledger", {})) == TYPE_DICTIONARY else {}
	var cost_cap := int(ledger_rules.get("wound_treatment_cost", 15))
	var funds := int((company.get("ledger", {}) as Dictionary).get("funds", 0))
	var cost := mini(cost_cap, maxi(0, funds))
	_ledger_apply(company, "wound_treatment", -cost, {"merc_uuid": merc_uuid, "cost": cost})
	merc["wounded"] = false
	return true


static func retire_merc(
	company: Dictionary, merc_uuid: String, as_legend: bool = false, opts: Dictionary = {}
) -> Dictionary:
	var merc_value: Variant = find_merc(company, merc_uuid)
	if merc_value == null:
		return {"ok": false, "reason": "not_in_roster"}
	if (
		_truthy(opts.get("deployed", false))
		or str(company.get("deployed_uuid", "")) == merc_uuid
		or str(opts.get("deployed_uuid", "")) == merc_uuid
	):
		return {"ok": false, "reason": "deployed"}
	var merc: Dictionary = merc_value as Dictionary
	var rules := _rules(RecruitmentRules._opt_dict(opts, "rules_catalog"))
	var eligible := DeedsRules.is_legend_eligible(merc, rules)
	if as_legend and not eligible:
		return {"ok": false, "reason": "not_legend_eligible"}
	var mode := "legend" if as_legend else "veteran"
	var pension := DeedsRules.legend_pension(merc, rules) if as_legend else DeedsRules.veteran_pension(merc, rules)
	var ledger_before := int((company.get("ledger", {}) as Dictionary).get("funds", 0))
	var record_map: Dictionary = merc.get("record", {}) as Dictionary
	var retired_era_id := str(record_map.get("last_era_id", "") if record_map.get("last_era_id", null) != null else opts.get("era_id", company.get("active_era_id", DEFAULT_ACTIVE_ERA)))
	if retired_era_id.is_empty() or retired_era_id == "null":
		retired_era_id = str(opts.get("era_id", company.get("active_era_id", DEFAULT_ACTIVE_ERA)))
	var retired_side := str(record_map.get("last_side", "") if record_map.get("last_side", null) != null else opts.get("side", DEFAULT_SIDE))
	if retired_side.is_empty() or retired_side == "null":
		retired_side = str(opts.get("side", DEFAULT_SIDE))
	var record: Dictionary = merc.duplicate(true)
	record["retired_era_id"] = retired_era_id
	record["retired_side"] = retired_side
	record["retired_cycle"] = int(company.get("cycle", 0))
	record["mode"] = mode
	record["pension_paid"] = pension
	record["legend_tier_at_retirement"] = DeedsRules.legend_tier(merc, rules)
	record["contracts_served"] = int(record_map.get("contracts", 0))
	var roster_index := _find_merc_index(company, merc_uuid)
	if roster_index >= 0:
		(company["roster"] as Array).remove_at(roster_index)
	var entry_kind := "veteran_pension"
	if as_legend:
		var hall: Array = company.get("hall_of_fame", []) as Array
		record["hall_id"] = "hall-%03d" % (hall.size() + 1)
		var keepsakes_raw: Variant = rules.get("keepsakes", [])
		var keepsake_pool: Array = []
		if typeof(keepsakes_raw) == TYPE_ARRAY:
			keepsake_pool = keepsakes_raw as Array
		record["keepsake"] = DeedsRules.keepsake_for(merc, int(company.get("seed", 0)), keepsake_pool)
		hall.append(record)
		company["hall_of_fame"] = hall
		entry_kind = "legend_pension"
	else:
		var veterans: Array = company.get("veterans", []) as Array
		veterans.append(record)
		company["veterans"] = veterans
	if pension > 0:
		company["pension_total_paid"] = int(company.get("pension_total_paid", 0)) + pension
	_ledger_apply(company, entry_kind, pension, {
		"merc_uuid": merc_uuid,
		"cycle": int(company.get("cycle", 0)),
		"pension": pension,
		"mode": mode,
	})
	RecruitmentRules.ensure_free_floor(company, {
		"identity_catalog": opts.get("identity_catalog", {}),
		"traits_catalog": opts.get("traits_catalog", {}),
		"rules_catalog": rules,
		"kit_manifest": opts.get("kit_manifest", null),
		"supported_patterns": opts.get("supported_patterns", null),
	})
	return {
		"ok": true,
		"mode": mode,
		"merc_uuid": merc_uuid,
		"merc_name": MercenaryData.display_name_from(merc),
		"pension": pension,
		"pension_paid": pension,
		"hall": record if as_legend else null,
		"veteran": null if as_legend else record,
		"ledger_before": ledger_before,
		"ledger_after": int((company.get("ledger", {}) as Dictionary).get("funds", 0)),
		"roster_count": (company.get("roster", []) as Array).size(),
	}


static func donate_to_fund(company: Dictionary, amount: int, opts: Dictionary = {}) -> bool:
	var rules := _rules(RecruitmentRules._opt_dict(opts, "rules_catalog"))
	var legacy: Dictionary = rules.get("legacy", {}) if typeof(rules.get("legacy", {})) == TYPE_DICTIONARY else {}
	var fund_block: Dictionary = legacy.get("benevolent_fund", {}) if typeof(legacy.get("benevolent_fund", {})) == TYPE_DICTIONARY else {}
	var increment := int(fund_block.get("increment", 25))
	var funds := int((company.get("ledger", {}) as Dictionary).get("funds", 0))
	if amount <= 0 or amount % increment != 0 or funds < amount:
		return false
	var company_legacy: Dictionary = company.get("legacy", {}) as Dictionary
	company_legacy["benevolent_fund"] = int(company_legacy.get("benevolent_fund", 0)) + amount
	company["legacy"] = company_legacy
	_ledger_apply(company, "benevolent_fund", -amount, {
		"fund_total": int(company_legacy.get("benevolent_fund", 0)),
	})
	return true


static func patron_tier(company: Dictionary, opts: Dictionary = {}) -> String:
	var rules := _rules(RecruitmentRules._opt_dict(opts, "rules_catalog"))
	var legacy: Dictionary = rules.get("legacy", {}) if typeof(rules.get("legacy", {})) == TYPE_DICTIONARY else {}
	var fund_block: Dictionary = legacy.get("benevolent_fund", {}) if typeof(legacy.get("benevolent_fund", {})) == TYPE_DICTIONARY else {}
	var tiers: Array = fund_block.get("patron_tiers", []) as Array
	var company_legacy: Dictionary = company.get("legacy", {}) as Dictionary
	var fund := int(company_legacy.get("benevolent_fund", 0))
	var ordered: Array = tiers.duplicate(true)
	ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("threshold", 0)) > int(b.get("threshold", 0)))
	for tier in ordered:
		if fund >= int((tier as Dictionary).get("threshold", 0)):
			return str((tier as Dictionary).get("label", "None"))
	return "None"


static func buy_legacy_fixture(company: Dictionary, fixture_id: String, opts: Dictionary = {}) -> bool:
	var rules := _rules(RecruitmentRules._opt_dict(opts, "rules_catalog"))
	var legacy_rules: Dictionary = rules.get("legacy", {}) if typeof(rules.get("legacy", {})) == TYPE_DICTIONARY else {}
	var fixtures: Dictionary = legacy_rules.get("fixtures", {}) if typeof(legacy_rules.get("fixtures", {})) == TYPE_DICTIONARY else {}
	if not fixtures.has(fixture_id):
		return false
	var company_legacy: Dictionary = company.get("legacy", {}) as Dictionary
	var owned: Array = company_legacy.get("fixtures", []) as Array
	if owned.has(fixture_id):
		return false
	var entry: Dictionary = fixtures[fixture_id] as Dictionary
	var cost := int(entry.get("cost", 0))
	var funds := int((company.get("ledger", {}) as Dictionary).get("funds", 0))
	if funds < cost:
		return false
	owned.append(fixture_id)
	company_legacy["fixtures"] = owned
	company["legacy"] = company_legacy
	_ledger_apply(company, "legacy_fixture", -cost, {
		"fixture_id": fixture_id,
		"label": str(entry.get("label", fixture_id)),
	})
	return true


static func advance_cycle(company: Dictionary, opts: Dictionary = {}) -> Array:
	return RecruitmentRules.advance_cycle(company, opts)


static func ensure_free_floor(company: Dictionary, opts: Dictionary = {}) -> bool:
	return RecruitmentRules.ensure_free_floor(company, opts)


static func discover_era_bucket() -> Dictionary:
	return {
		"completions": {},
		"discovery": {},
		"unlocks": {},
		"onboarding_seen": false,
		"contracts_completed": 0,
	}


static func snapshot(company: Dictionary) -> Dictionary:
	var out: Dictionary = company.duplicate(true)
	out.erase("max_roster")
	return out


static func to_v4_profile(company: Dictionary, active_era_id: String = "") -> Dictionary:
	var era_id := active_era_id
	if era_id.is_empty():
		era_id = str(company.get("active_era_id", DEFAULT_ACTIVE_ERA))
	var company_out: Dictionary = company.duplicate(true)
	company_out.erase("active_era_id")
	company_out.erase("max_roster")
	var eras := {era_id: discover_era_bucket()}
	return {
		"version": 4,
		"schema": "janus-company-v1",
		"active_era_id": era_id,
		"company": company_out,
		"eras": eras,
	}
