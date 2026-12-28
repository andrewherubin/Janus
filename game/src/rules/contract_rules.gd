class_name ContractRules
extends RefCounted

## Transparent contract offering/deployment rules (GDScript runtime port).
## Every option exposes era/time/place, side, risk, fee, optional bonus and
## intel upfront. Options are deterministic from a seed; there are no hidden
## flags, player-level multipliers or infinite free rerolls.

const HARD_CONTRACT_CHANCE: float = 0.40
const MIN_OFFERING_OPTIONS: int = 2
const MAX_OFFERING_OPTIONS: int = 3
const DEFAULT_STANDARD_FEE: int = 120
const DEFAULT_HARD_FEE: int = 180
const DEFAULT_OPTIONAL_BONUS: int = 30
const RULES_PATH := "res://game/data/company_rules.json"

const DEFAULT_HARD_MODIFIERS: Array[String] = [
	"no_preliminary_barrage", "stronger_garrison", "tighter_relief", "extra_patrol_wire",
]


static func _rules_catalog(catalog: Dictionary = {}) -> Dictionary:
	if not catalog.is_empty():
		return catalog
	return RecruitmentRules.rules_catalog()


static func _ledger_rules(catalog: Dictionary = {}) -> Dictionary:
	var rules := _rules_catalog(catalog)
	var ledger: Variant = rules.get("ledger", {})
	return ledger as Dictionary if typeof(ledger) == TYPE_DICTIONARY else {}


static func standard_fee(catalog: Dictionary = {}) -> int:
	return int(_ledger_rules(catalog).get("standard_fee", DEFAULT_STANDARD_FEE))


static func hard_fee(catalog: Dictionary = {}) -> int:
	return int(_ledger_rules(catalog).get("hard_fee", DEFAULT_HARD_FEE))


static func optional_bonus_value(catalog: Dictionary = {}) -> int:
	return int(_ledger_rules(catalog).get("optional_bonus", DEFAULT_OPTIONAL_BONUS))


static func risk_for(is_hard: bool) -> String:
	return "hard" if is_hard else "standard"


static func risk_label(contract: ContractData) -> String:
	if contract == null:
		return "STANDARD"
	return "HARD" if contract.is_hard else "STANDARD"


static func risk_color_kind(contract: ContractData) -> String:
	if contract != null and contract.is_hard:
		return "danger"
	return "success"


static func fee_for(is_hard: bool, catalog: Dictionary = {}) -> int:
	return hard_fee(catalog) if is_hard else standard_fee(catalog)


static func fee_text(contract: ContractData) -> String:
	if contract == null:
		return "£0"
	return "£%d" % int(contract.base_fee)


static func optional_text(contract: ContractData) -> String:
	if contract == null:
		return ""
	return "+£%d · %s" % [int(contract.optional_bonus), str(contract.optional_label)]


static func side_label(contract: ContractData) -> String:
	if contract == null or contract.player_side == "":
		return "UNKNOWN"
	return side_label_for(contract.player_side, contract.era)


static func side_label_for(side: String, era: String = "") -> String:
	if side == "":
		return "UNKNOWN"
	var resolved_era := era if era.strip_edges() != "" else EraContext.default_era_id()
	if EraContext.has_era(resolved_era):
		return EraContext.side_label(resolved_era, side).to_upper()
	return side.replace("_", " ").to_upper()


static func side_short_label(contract: ContractData) -> String:
	if contract == null:
		return "UNKNOWN"
	return side_short_label_for(contract.player_side, contract.era)


static func side_short_label_for(side: String, era: String = "") -> String:
	if side == "":
		return "UNKNOWN"
	var resolved_era := era if era.strip_edges() != "" else EraContext.default_era_id()
	if EraContext.has_era(resolved_era):
		return EraContext.side_short_label(resolved_era, side).to_upper()
	return side.replace("_", " ").to_upper()


static func side_faction(side: String, era: String = "") -> String:
	var resolved_era := era if era.strip_edges() != "" else EraContext.default_era_id()
	if EraContext.has_era(resolved_era):
		return EraContext.side_faction(resolved_era, side)
	return side


static func side_color(side: String, era: String = "") -> Color:
	return ContractRules.side_color_for(side, era)


static func side_color_for(side: String, era: String = "") -> Color:
	var resolved_era := era if era.strip_edges() != "" else EraContext.default_era_id()
	if EraContext.has_era(resolved_era):
		return EraContext.side_color(resolved_era, side)
	return Color(0.55, 0.50, 0.38, 1.0)


static func side_color_for_contract(contract: ContractData) -> Color:
	return side_color_for(
		contract.player_side if contract != null else "",
		contract.era if contract != null else ""
	)


static func era_time_label(contract: ContractData) -> String:
	if contract == null:
		return ""
	return str(contract.era_time).replace("_", " ").to_upper()


static func place_label(contract: ContractData) -> String:
	if contract == null:
		return ""
	var era := contract.era
	if EraContext.has_era(era):
		var profile_copy := EraContext.profile_for(era).copy_tokens()
		var sector := str(profile_copy.get("sector_label", "")).strip_edges()
		if sector != "":
			return sector
		var place := str(profile_copy.get("place_label", "")).strip_edges()
		if place != "":
			return place
	return str(contract.location).replace("_", " ").to_upper()


static func _unique_mission_ids(mission_ids: Array) -> Array[String]:
	var pool: Array[String] = []
	for raw in mission_ids:
		var mission_id := str(raw)
		if mission_id != "" and not pool.has(mission_id):
			pool.append(mission_id)
	return pool


static func _unique_sides(player_sides: Array, era: String = "") -> Array[String]:
	var allowed := EraContext.player_sides(era if era != "" else EraContext.default_era_id())
	var pool: Array[String] = []
	if player_sides.is_empty():
		for side in allowed:
			pool.append(side)
		return pool
	for raw in player_sides:
		var side := str(raw)
		if allowed.has(side) and not pool.has(side):
			pool.append(side)
	return pool


static func _sector_mission_def(mission_id: String, era: String) -> Dictionary:
	var sector_missions_path := EraContext.content_path(era, "sector_missions", "")
	if sector_missions_path == "":
		return {}
	if not FileAccess.file_exists(sector_missions_path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(sector_missions_path))
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	var missions_raw: Variant = (parsed as Dictionary).get("missions", {})
	if typeof(missions_raw) != TYPE_DICTIONARY:
		return {}
	var entry: Variant = (missions_raw as Dictionary).get(mission_id, {})
	return entry as Dictionary if typeof(entry) == TYPE_DICTIONARY else {}


static func _hard_modifier_labels(detailed: Dictionary, catalog: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var raw: Variant = detailed.get("hard_modifiers", [])
	if typeof(raw) == TYPE_ARRAY:
		for item in (raw as Array):
			if typeof(item) == TYPE_DICTIONARY:
				var label := str((item as Dictionary).get("label", (item as Dictionary).get("id", "")))
				if label.strip_edges() != "":
					out.append(label)
			elif typeof(item) == TYPE_STRING and str(item).strip_edges() != "":
				out.append(str(item).replace("_", " ").capitalize())
	if not out.is_empty():
		return out
	var rules := _rules_catalog(catalog)
	var configured: Variant = rules.get("hard_modifiers", [])
	if typeof(configured) == TYPE_ARRAY:
		for item in (configured as Array):
			out.append(str(item).replace("_", " ").capitalize())
	return out


static func contract_terms(
	contract: ContractData,
	mission_def: Dictionary = {},
	detailed_mission: Dictionary = {},
	rules_catalog: Dictionary = {}
) -> Dictionary:
	var is_hard := contract != null and contract.is_hard
	var era_id := str(contract.era) if contract != null else EraContext.default_era_id()
	if era_id.strip_edges() == "":
		era_id = EraContext.default_era_id()
	var mission_id := str(contract.mission_id) if contract != null else ""
	if mission_id == "":
		mission_id = str(mission_def.get("id", ""))
	var merged := detailed_mission.duplicate(true)
	for key in mission_def.keys():
		if not merged.has(key):
			merged[key] = mission_def[key]
	var base_fee_value := hard_fee(rules_catalog) if is_hard else standard_fee(rules_catalog)
	var optional_bonus := optional_bonus_value(rules_catalog)
	var optional_label := str(merged.get("optional_label", "")).strip_edges()
	if optional_label == "":
		optional_label = "optional objective"
	var intel := str(merged.get("hard_intel" if is_hard else "intel", "")).strip_edges()
	if intel == "":
		intel = str(merged.get("intel", "")).strip_edges()
	if intel == "":
		var labels: Array[String] = []
		if is_hard:
			labels = _hard_modifier_labels(merged, rules_catalog)
		if is_hard and not labels.is_empty():
			intel = "Hard: " + ", ".join(labels).to_lower() + "."
		elif is_hard:
			intel = "Hard contract: stronger opposition and tighter relief."
		else:
			intel = "Standard contract: prepared fire plan and normal garrison."
	var modifiers: Array[String] = []
	if is_hard:
		modifiers = _hard_modifier_labels(merged, rules_catalog)
	var location := str(merged.get("site_id", merged.get("location", merged.get("map_id", "")))).strip_edges()
	var label_text := str(merged.get("name", merged.get("label", mission_id))).strip_edges()
	if label_text == "":
		label_text = str(contract.label) if contract != null else mission_id
	return {
		"contract_id": str(contract.id) if contract != null else mission_id,
		"mission_id": mission_id,
		"label": label_text,
		"era_id": era_id,
		"player_side": str(contract.player_side) if contract != null else EraContext.default_side(era_id),
		"risk": risk_for(is_hard),
		"is_hard": is_hard,
		"fee": base_fee_value,
		"base_fee": base_fee_value,
		"optional_bonus": optional_bonus,
		"optional_label": optional_label,
		"intel": intel,
		"hard_modifiers": modifiers,
		"era_time": str(merged.get("time_of_day", merged.get("era_time", ""))),
		"location": location,
	}


static func enrich_contract(contract: ContractData, mission_def: Dictionary = {}) -> ContractData:
	if contract == null:
		return null
	var detailed := _sector_mission_def(contract.mission_id, contract.era)
	var terms := contract_terms(contract, mission_def, detailed)
	contract.base_fee = int(terms["base_fee"])
	contract.optional_bonus = int(terms["optional_bonus"])
	contract.optional_label = str(terms["optional_label"])
	contract.intel = str(terms["intel"])
	contract.risk = str(terms["risk"])
	contract.hard_modifiers.clear()
	for item in (terms["hard_modifiers"] as Array):
		contract.hard_modifiers.append(str(item))
	contract.era_time = str(terms["era_time"])
	contract.location = str(terms["location"])
	contract.label = str(terms["label"])
	return contract


static func generate_offering(
	seed_value: int = 1916, era: String = "", count: int = -1, mission_ids: Array = [],
	player_sides: Array = [], mission_defs: Dictionary = {}, rules_catalog: Dictionary = {}
) -> Array[ContractData]:
	var resolved_era := era.strip_edges()
	if resolved_era == "":
		resolved_era = EraContext.default_era_id()
	var rng := RecruitmentRules.SplitMix64.new(seed_value)
	var n := count
	if n < 0:
		n = MIN_OFFERING_OPTIONS + rng.below(MAX_OFFERING_OPTIONS - MIN_OFFERING_OPTIONS + 1)
	n = clampi(n, MIN_OFFERING_OPTIONS, MAX_OFFERING_OPTIONS)
	var pool := _unique_mission_ids(mission_ids)
	if pool.size() >= MIN_OFFERING_OPTIONS:
		n = mini(n, pool.size())
	for i in range(pool.size() - 1, 0, -1):
		var swap_index := rng.below(i + 1)
		var swap_id := pool[i]
		pool[i] = pool[swap_index]
		pool[swap_index] = swap_id
	var default_side := EraContext.default_side(resolved_era)
	var side_pool: Array[String] = _unique_sides(player_sides, resolved_era)
	if side_pool.is_empty():
		side_pool = [default_side]
	if side_pool.size() > 1:
		for i in range(side_pool.size() - 1, 0, -1):
			var side_swap := rng.below(i + 1)
			var side_value := side_pool[i]
			side_pool[i] = side_pool[side_swap]
			side_pool[side_swap] = side_value
	var options: Array[ContractData] = []
	var used_ids: Dictionary = {}
	for i in range(n):
		var is_hard := float(rng.below(100)) / 100.0 < HARD_CONTRACT_CHANCE
		var mission_id := ""
		if not pool.is_empty():
			mission_id = pool[i % pool.size()]
		var option_id := "contract_%d" % i
		if mission_id != "":
			if used_ids.has(mission_id):
				option_id = "%s_%d" % [mission_id, i + 1]
			else:
				option_id = mission_id
		used_ids[option_id] = true
		var side := side_pool[i % side_pool.size()] if side_pool.size() > 0 else default_side
		var mission_def: Dictionary = {}
		if mission_defs.has(mission_id) and typeof(mission_defs[mission_id]) == TYPE_DICTIONARY:
			mission_def = mission_defs[mission_id] as Dictionary
		var contract := ContractData.new(option_id, resolved_era, is_hard, mission_id, side)
		enrich_contract(contract, mission_def)
		options.append(contract)
	return options
