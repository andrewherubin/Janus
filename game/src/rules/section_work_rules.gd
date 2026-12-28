class_name SectionWorkRules
extends RefCounted

## Pure deterministic Section Work rules mirroring Python
## game/src/core/section_work.py: soft roles/advisory coverage, 1-7 scaling,
## crew-task timing, overwatch pin/lane coverage/breach helpers, capability
## revive, team relief + explicit 3 s abandon-down, capped credits/citations
## and contract-only field-store use. No era ids or labels are hardcoded.

const BLEEDOUT_SECONDS := 30.0
const REVIVE_CHANNEL_STANDARD_S := 4.0
const REVIVE_CHANNEL_TRAIT_S := 3.0
const REVIVE_AID_THRESHOLD := 2
const REVIVE_HP_COST := 25
const REVIVE_HEAL := 50
const NO_SELF_REVIVE := true
const ABANDON_DOWN_HOLD_S := 3.0
const RELIEF_REQUIRES_ALL_LIVING := true
const PIN_THRESHOLD := 4.0
const SPOTTER_BONUS := 1.0
const SPOTTER_RECON_THRESHOLD := 3.0

const CREW_TASK_IDS: Array[String] = [
	"hold_lane", "assault_point", "pick_target", "breach_obstacle", "scout_route",
	"call_support", "treat_casualty", "break_formation", "resupply",
]
const CREDIT_UNIT_CAPS := {
	"hold_lane": 4, "assault_point": 4, "pick_target": 3, "breach_obstacle": 3,
	"scout_route": 3, "call_support": 2, "treat_casualty": 3, "break_formation": 3,
	"resupply": 2,
}
const LANE_POWER_WEIGHTS := {
	"overwatch": 1.0, "assault": 0.5, "shield": 0.5, "formation": 0.5, "melee": 0.25,
}
const CITATION_IDS: Array[String] = [
	"no_one_left_behind", "wire_and_wire", "held_the_line", "registered_call", "brought_them_in",
]
const SCALING_BRACKET_FIELDS: Array[String] = [
	"wave_mult", "active_lanes", "lane_power_mult", "defender_mult", "frontage",
	"extra_parallel_sites",
]
const SCALING_TABLE_KEYS: Array[String] = ["1", "2", "3", "4", "5", "6", "7"]
const GENERIC_SOURCES: Array[String] = ["baseline", "field_store", "prop", "aid_post"]
const DEED_IDS: Array[String] = [
	"took_strongpoint", "bombed_dugout", "held_the_line", "repelled_the_wave",
	"stopped_the_patrol", "recovered_orders", "reported_lanes", "hard_extraction",
	"wire_under_fire", "brought_home", "flawless_hold", "saved_ally",
	"no_one_left_behind",
]
const SCALING_BRACKETS := {
	"1": {"wave_mult": 0.40, "active_lanes": 1, "lane_power_mult": 1.70, "defender_mult": 0.70, "frontage": 1, "extra_parallel_sites": 0},
	"2": {"wave_mult": 0.55, "active_lanes": 2, "lane_power_mult": 1.20, "defender_mult": 0.85, "frontage": 2, "extra_parallel_sites": 0},
	"3": {"wave_mult": 0.65, "active_lanes": 2, "lane_power_mult": 1.00, "defender_mult": 0.95, "frontage": 2, "extra_parallel_sites": 0},
	"4": {"wave_mult": 1.00, "active_lanes": 3, "lane_power_mult": 1.00, "defender_mult": 1.00, "frontage": 2, "extra_parallel_sites": 0},
	"5": {"wave_mult": 1.15, "active_lanes": 3, "lane_power_mult": 1.00, "defender_mult": 1.10, "frontage": 2, "extra_parallel_sites": 1},
	"6": {"wave_mult": 1.30, "active_lanes": 4, "lane_power_mult": 1.00, "defender_mult": 1.15, "frontage": 2, "extra_parallel_sites": 1},
	"7": {"wave_mult": 1.45, "active_lanes": 4, "lane_power_mult": 1.00, "defender_mult": 1.20, "frontage": 2, "extra_parallel_sites": 2},
}


static func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT


static func _is_int(value: Variant) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	if typeof(value) == TYPE_FLOAT:
		var number := float(value)
		return is_finite(number) and number == floorf(number)
	return false


static func _fail_dict(message: String) -> Dictionary:
	return {"error": message}


static func _round_to(value: float, digits: int) -> float:
	var scale := pow(10.0, digits)
	return float(int(floor(value * scale + 0.5))) / scale


static func _caps_of(entity: Dictionary) -> Variant:
	var caps: Variant = entity.get("effective_capabilities", entity.get("capabilities", {}))
	if typeof(caps) != TYPE_DICTIONARY:
		return _fail_dict("capabilities must be an object")
	return caps


static func derive_roles(capabilities: Dictionary) -> Variant:
	var keys: Array = capabilities.keys()
	keys.sort()
	var roles: Array[String] = []
	for raw_cap in keys:
		var value: Variant = capabilities[raw_cap]
		if not _is_number(value):
			return _fail_dict("capability %s must be numeric" % str(raw_cap))
		if float(value) + 1e-9 >= 2.0:
			roles.append(str(raw_cap))
	return roles


static func section_coverage(players: Array) -> Variant:
	var entries: Array = []
	var role_counts: Dictionary = {}
	for index in range(players.size()):
		if typeof(players[index]) != TYPE_DICTIONARY:
			return _fail_dict("players[%d] must be an object" % index)
		var player: Dictionary = players[index] as Dictionary
		var player_id := str(player.get("merc_uuid", player.get("id", "P%d" % (index + 1))))
		var caps_result: Variant = _caps_of(player)
		if typeof(caps_result) == TYPE_DICTIONARY and (caps_result as Dictionary).has("error"):
			return caps_result
		var roles_result: Variant = derive_roles(caps_result as Dictionary)
		if typeof(roles_result) == TYPE_DICTIONARY:
			return roles_result
		var roles: Array = roles_result as Array
		entries.append({"id": player_id, "roles": roles.duplicate()})
		for role in roles:
			role_counts[str(role)] = int(role_counts.get(str(role), 0)) + 1
	var sorted_counts: Dictionary = {}
	var count_keys: Array = role_counts.keys()
	count_keys.sort()
	for key in count_keys:
		sorted_counts[str(key)] = int(role_counts[key])
	return {
		"advisory": true,
		"blocking": false,
		"player_count": entries.size(),
		"players": entries,
		"role_counts": sorted_counts,
	}


static func validate_player_scaling(table: Dictionary) -> String:
	var keys: Array = []
	for raw_key in table.keys():
		if typeof(raw_key) != TYPE_STRING:
			return "player_scaling must use string keys 1..7"
		keys.append(str(raw_key))
	keys.sort()
	if keys != ["1", "2", "3", "4", "5", "6", "7"]:
		return "player_scaling must define exact player count keys 1..7"
	var has_previous := false
	var previous: Dictionary = {}
	for key in SCALING_TABLE_KEYS:
		var raw_bracket: Variant = table.get(key, null)
		if typeof(raw_bracket) != TYPE_DICTIONARY:
			return "player_scaling[%s] must be an object" % key
		var bracket: Dictionary = raw_bracket as Dictionary
		if bracket.size() != SCALING_BRACKET_FIELDS.size():
			return "player_scaling[%s] has invalid fields" % key
		for field in SCALING_BRACKET_FIELDS:
			if not bracket.has(field):
				return "player_scaling[%s] missing %s" % [key, field]
		for field in ["wave_mult", "lane_power_mult", "defender_mult"]:
			if not _is_number(bracket.get(field)) or float(bracket.get(field)) <= 0.0:
				return "player_scaling[%s].%s must be positive" % [key, field]
		for field in ["active_lanes", "frontage"]:
			if not _is_int(bracket.get(field)) or int(bracket.get(field)) < 1:
				return "player_scaling[%s].%s must be an integer >= 1" % [key, field]
		if not _is_int(bracket.get("extra_parallel_sites")) or int(bracket.get("extra_parallel_sites")) < 0:
			return "player_scaling[%s].extra_parallel_sites must be an integer >= 0" % key
		if has_previous:
			for field in ["wave_mult", "defender_mult"]:
				if float(bracket[field]) + 1e-9 < float(previous[field]):
					return "player_scaling %s must be non-decreasing" % field
			for field in ["active_lanes", "frontage", "extra_parallel_sites"]:
				if int(bracket[field]) < int(previous[field]):
					return "player_scaling %s must be non-decreasing" % field
		previous = bracket.duplicate(true)
		has_previous = true
	return ""


static func resolve_scaling(mission_scaling: Variant, player_count: Variant) -> Variant:
	if typeof(mission_scaling) != TYPE_DICTIONARY:
		return _fail_dict("player_scaling must be an object")
	var table: Dictionary = mission_scaling as Dictionary
	var validation := validate_player_scaling(table)
	if not validation.is_empty():
		return _fail_dict(validation)
	if not _is_int(player_count) or int(player_count) < 1 or int(player_count) > 7:
		return _fail_dict("player_count must be an integer between 1 and 7")
	var key := str(int(player_count))
	var bracket: Dictionary = table[key] as Dictionary
	var result: Dictionary = {
		"player_count": int(player_count),
		"scaling_bracket": int(player_count),
		"wave_mult": float(bracket["wave_mult"]),
		"active_lanes": int(bracket["active_lanes"]),
		"lane_power_mult": float(bracket["lane_power_mult"]),
		"defender_mult": float(bracket["defender_mult"]),
		"frontage": int(bracket["frontage"]),
		"extra_parallel_sites": int(bracket["extra_parallel_sites"]),
	}
	return result


static func resolve_work(caps: Dictionary, task: Dictionary) -> Variant:
	var task_id := str(task.get("id", ""))
	if not CREW_TASK_IDS.has(task_id):
		return _fail_dict("unknown crew task %s" % task_id)
	var caps_list: Variant = task.get("caps", null)
	if typeof(caps_list) != TYPE_ARRAY or (caps_list as Array).is_empty():
		return _fail_dict("task %s caps must be a non-empty list" % task_id)
	var threshold: Variant = task.get("threshold")
	var fast_seconds: Variant = task.get("fast_seconds")
	var generic_seconds: Variant = task.get("generic_seconds")
	var source := str(task.get("generic_source", ""))
	if not GENERIC_SOURCES.has(source):
		return _fail_dict("task %s has invalid generic_source %s" % [task_id, source])
	if not _is_number(threshold) or float(threshold) <= 0.0:
		return _fail_dict("task %s threshold must be positive" % task_id)
	if not _is_number(fast_seconds) or float(fast_seconds) <= 0.0:
		return _fail_dict("task %s fast_seconds must be positive" % task_id)
	if not _is_number(generic_seconds) or float(generic_seconds) <= float(fast_seconds):
		return _fail_dict("task %s generic_seconds must exceed fast_seconds" % task_id)
	var best := 0.0
	for raw_cap in (caps_list as Array):
		if typeof(raw_cap) != TYPE_STRING or str(raw_cap).strip_edges().is_empty():
			return _fail_dict("task %s caps entries must be non-empty strings" % task_id)
		var value: Variant = caps.get(str(raw_cap), 0)
		if not _is_number(value):
			return _fail_dict("capability %s must be numeric" % str(raw_cap))
		best = maxf(best, float(value))
	var specialist := best + 1e-9 >= float(threshold)
	var seconds := float(fast_seconds) if specialist else float(generic_seconds)
	return {
		"task_id": task_id,
		"seconds": seconds,
		"specialist": specialist,
		"generic": not specialist,
		"generic_source": source,
		"fast_seconds": float(fast_seconds),
		"generic_seconds": float(generic_seconds),
		"best_capability": best,
		"threshold": float(threshold),
	}


static func work_seconds(caps: Dictionary, task: Dictionary) -> Variant:
	var result: Variant = resolve_work(caps, task)
	if typeof(result) == TYPE_DICTIONARY and (result as Dictionary).has("error"):
		return result
	return float((result as Dictionary)["seconds"])


static func pin_strength(crew_caps: Array) -> Variant:
	var fire := 0.0
	var has_spotter := false
	for index in range(crew_caps.size()):
		if typeof(crew_caps[index]) != TYPE_DICTIONARY:
			return _fail_dict("crew_caps[%d] must be an object" % index)
		var caps: Dictionary = crew_caps[index] as Dictionary
		var overwatch: Variant = caps.get("overwatch", 0)
		var recon: Variant = caps.get("recon", 0)
		if not _is_number(overwatch) or not _is_number(recon):
			return _fail_dict("crew capabilities must be numeric")
		fire += float(overwatch)
		if float(recon) + 1e-9 >= SPOTTER_RECON_THRESHOLD:
			has_spotter = true
	if fire <= 0.0:
		return 0.0
	if has_spotter:
		fire += SPOTTER_BONUS
	return _round_to(fire, 4)


static func is_pinned(crew_caps: Array) -> Variant:
	var strength: Variant = pin_strength(crew_caps)
	if typeof(strength) == TYPE_DICTIONARY:
		return strength
	return float(strength) + 1e-9 >= PIN_THRESHOLD


static func lane_power(capabilities: Dictionary) -> Variant:
	var total := 0.0
	for field in LANE_POWER_WEIGHTS.keys():
		var value: Variant = capabilities.get(field, 0)
		if not _is_number(value):
			return _fail_dict("capability %s must be numeric" % str(field))
		total += float(LANE_POWER_WEIGHTS[field]) * float(value)
	return _round_to(total, 4)


static func lane_coverage(defenders: Array, lane_threats: Array, lane_power_mult: Variant = 1.0) -> Variant:
	if lane_threats.is_empty():
		return _fail_dict("lane_threats must be a non-empty list")
	for index in range(lane_threats.size()):
		if not _is_number(lane_threats[index]) or float(lane_threats[index]) < 0.0:
			return _fail_dict("lane_threats[%d] must be non-negative" % index)
	if not _is_number(lane_power_mult) or float(lane_power_mult) <= 0.0:
		return _fail_dict("lane_power_mult must be positive")
	var entries: Array = []
	for index in range(defenders.size()):
		if typeof(defenders[index]) != TYPE_DICTIONARY:
			return _fail_dict("defenders[%d] must be an object" % index)
		var defender: Dictionary = defenders[index] as Dictionary
		var defender_id := str(defender.get("id", defender.get("merc_uuid", "D%d" % (index + 1))))
		var caps_raw: Variant = _caps_of(defender)
		if typeof(caps_raw) == TYPE_DICTIONARY and (caps_raw as Dictionary).has("error"):
			return caps_raw
		var power_raw: Variant = lane_power(caps_raw as Dictionary)
		if typeof(power_raw) == TYPE_DICTIONARY:
			return power_raw
		entries.append([defender_id, float(power_raw)])
	entries.sort_custom(func(a: Array, b: Array) -> bool:
		if absf(float(a[1]) - float(b[1])) > 1e-9:
			return float(a[1]) > float(b[1])
		return str(a[0]) < str(b[0])
	)
	var remaining: Array = []
	var lanes: Array = []
	for threat in lane_threats:
		remaining.append(float(threat))
		lanes.append([])
	for entry in entries:
		var best_index := 0
		for idx in range(remaining.size()):
			if float(remaining[idx]) > float(remaining[best_index]):
				best_index = idx
		if float(remaining[best_index]) <= 0.0:
			best_index = 0
		(lanes[best_index] as Array).append(str(entry[0]))
		remaining[best_index] = float(remaining[best_index]) - float(entry[1]) * float(lane_power_mult)
	var deficits: Array = []
	var breached: Array = []
	var covered := true
	var total := 0.0
	for value in remaining:
		var deficit := maxf(0.0, _round_to(float(value), 6))
		deficits.append(deficit)
		var is_breached := deficit > 1e-9
		breached.append(is_breached)
		if is_breached:
			covered = false
		total += deficit
	return {
		"lanes": lanes,
		"remaining": deficits,
		"breached": breached,
		"covered": covered,
		"total_deficit": _round_to(total, 6),
	}


static func lane_is_breached(deficit: Variant) -> Variant:
	if not _is_number(deficit):
		return _fail_dict("deficit must be numeric")
	return float(deficit) > 1e-9


static func breach_pressure(deficit: Variant, dt: Variant) -> Variant:
	if not _is_number(deficit) or not _is_number(dt) or float(dt) < 0.0:
		return _fail_dict("breach_pressure expects numeric deficit and non-negative dt")
	return maxf(0.0, float(deficit)) * float(dt)


static func breach_accumulate(current_breach: Variant, deficit: Variant, dt: Variant) -> Variant:
	if not _is_number(current_breach) or float(current_breach) < 0.0:
		return _fail_dict("current_breach must be non-negative")
	var pressure: Variant = breach_pressure(deficit, dt)
	if typeof(pressure) == TYPE_DICTIONARY:
		return pressure
	return _round_to(float(current_breach) + float(pressure), 6)


static func revive_capability(resolved: Dictionary) -> Variant:
	var caps_raw: Variant = _caps_of(resolved)
	if typeof(caps_raw) == TYPE_DICTIONARY and (caps_raw as Dictionary).has("error"):
		return caps_raw
	var aid: Variant = (caps_raw as Dictionary).get("aid", 0)
	if not _is_number(aid):
		return _fail_dict("aid capability must be numeric")
	return float(aid) + 1e-9 >= float(REVIVE_AID_THRESHOLD)


static func revive_channel_s(resolved: Dictionary) -> Variant:
	var trait_ids: Variant = resolved.get("trait_ids", [])
	if typeof(trait_ids) == TYPE_ARRAY and (trait_ids as Array).has("stretcher_bearer"):
		return REVIVE_CHANNEL_TRAIT_S
	if bool(resolved.get("has_stretcher_bearer", false)):
		return REVIVE_CHANNEL_TRAIT_S
	return REVIVE_CHANNEL_STANDARD_S


static func revive_profile(resolved: Dictionary) -> Dictionary:
	var capability: Variant = revive_capability(resolved)
	if typeof(capability) == TYPE_DICTIONARY:
		return capability
	var channel: Variant = revive_channel_s(resolved)
	if typeof(channel) == TYPE_DICTIONARY:
		return channel
	return {
		"can_revive": bool(capability),
		"channel_seconds": float(channel),
		"hp_cost": REVIVE_HP_COST,
		"heal": REVIVE_HEAL,
		"bleedout_seconds": BLEEDOUT_SECONDS,
		"self_revive": false,
		"requires_other": true,
	}


static func revive_validation(reviver: Dictionary, target: Dictionary, in_range: bool = true) -> Dictionary:
	var resolved_raw: Variant = reviver.get("resolved", reviver.get("kit", {}))
	if typeof(resolved_raw) != TYPE_DICTIONARY:
		return _fail_dict("reviver resolved must be an object")
	var resolved: Dictionary = resolved_raw as Dictionary
	var channel: Variant = revive_channel_s(resolved)
	if typeof(channel) == TYPE_DICTIONARY:
		return channel
	var reason := ""
	var reviver_id: Variant = reviver.get("id", reviver.get("merc_uuid"))
	var target_id: Variant = target.get("id", target.get("merc_uuid"))
	if reviver_id != null and target_id != null and str(reviver_id) == str(target_id):
		reason = "self_revive_forbidden"
	elif not bool(reviver.get("alive", true)):
		reason = "reviver_dead"
	elif bool(reviver.get("downed", false)):
		reason = "reviver_down"
	elif not bool(target.get("alive", true)):
		reason = "target_dead"
	elif not bool(target.get("downed", false)):
		reason = "target_not_downed"
	else:
		var capability: Variant = revive_capability(resolved)
		if typeof(capability) == TYPE_DICTIONARY:
			return capability
		if not bool(capability):
			reason = "no_aid_capability"
		elif not in_range:
			reason = "out_of_range"
	return {
		"ok": reason.is_empty(),
		"reason": reason,
		"channel_seconds": float(channel),
		"hp_cost": REVIVE_HP_COST,
		"heal": REVIVE_HEAL,
		"bleedout_seconds": BLEEDOUT_SECONDS,
		"self_revive": false,
	}


static func apply_revive_effect(reviver_hp: Variant, target_hp: Variant, target_max_hp: Variant) -> Variant:
	if not _is_number(reviver_hp) or not _is_number(target_hp) or not _is_number(target_max_hp):
		return _fail_dict("revive HP values must be numeric")
	return {
		"reviver_hp": maxf(0.0, float(reviver_hp) - float(REVIVE_HP_COST)),
		"target_hp": minf(float(target_max_hp), maxf(0.0, float(target_hp) + float(REVIVE_HEAL))),
		"target_downed": false,
		"target_bleed_remaining": 0.0,
	}


static func bleedout_remaining(downed_at: Variant, now: Variant) -> Variant:
	if not _is_number(downed_at) or not _is_number(now):
		return _fail_dict("bleedout times must be numeric")
	var elapsed := maxf(0.0, float(now) - float(downed_at))
	return maxf(0.0, _round_to(BLEEDOUT_SECONDS - elapsed, 6))


static func bleedout_expired(downed_at: Variant, now: Variant) -> Variant:
	var remaining: Variant = bleedout_remaining(downed_at, now)
	if typeof(remaining) == TYPE_DICTIONARY:
		return remaining
	return float(remaining) <= 1e-9


static func _player_id(player: Dictionary, index: int) -> String:
	return str(player.get("id", player.get("merc_uuid", "P%d" % (index + 1))))


static func relief_gate(players: Array) -> Variant:
	var living_ids: Array[String] = []
	var connected_living: Array = []
	for index in range(players.size()):
		if typeof(players[index]) != TYPE_DICTIONARY:
			return _fail_dict("players[%d] must be an object" % index)
		var player: Dictionary = players[index] as Dictionary
		var player_id := _player_id(player, index)
		if not bool(player.get("alive", true)):
			continue
		if bool(player.get("left_behind", false)):
			continue
		living_ids.append(player_id)
		if bool(player.get("connected", true)):
			connected_living.append([player_id, bool(player.get("in_zone", false))])
	var waiting: Array[String] = []
	for entry in connected_living:
		if not bool(entry[1]):
			waiting.append(str(entry[0]))
	waiting.sort()
	var can_relieve := not connected_living.is_empty() and waiting.is_empty()
	return {
		"can_relieve": can_relieve,
		"waiting_ids": waiting,
		"living_count": living_ids.size(),
		"connected_living_count": connected_living.size(),
		"all_living_in_zone": can_relieve,
	}


static func can_abandon_down(players: Array, hold_active: bool, hold_elapsed_seconds: Variant) -> Variant:
	if not _is_number(hold_elapsed_seconds) or float(hold_elapsed_seconds) < 0.0:
		return _fail_dict("hold_elapsed_seconds must be non-negative")
	var downed_ids: Array[String] = []
	var survivor_ids: Array[String] = []
	var survivors_out_of_zone: Array[String] = []
	for index in range(players.size()):
		if typeof(players[index]) != TYPE_DICTIONARY:
			return _fail_dict("players[%d] must be an object" % index)
		var player: Dictionary = players[index] as Dictionary
		var player_id := _player_id(player, index)
		if not bool(player.get("alive", true)) or bool(player.get("left_behind", false)):
			continue
		if not bool(player.get("connected", true)):
			continue
		if bool(player.get("downed", false)):
			downed_ids.append(player_id)
		else:
			survivor_ids.append(player_id)
			if not bool(player.get("in_zone", false)):
				survivors_out_of_zone.append(player_id)
	downed_ids.sort()
	var blockers: Array[String] = []
	if downed_ids.is_empty():
		blockers.append("no_downed_casualty")
	if survivor_ids.is_empty():
		blockers.append("no_living_survivor")
	elif not survivors_out_of_zone.is_empty():
		blockers.append("survivors_not_at_relief")
	if not hold_active:
		blockers.append("hold_not_active")
	var elapsed := float(hold_elapsed_seconds)
	var remaining := maxf(0.0, _round_to(ABANDON_DOWN_HOLD_S - elapsed, 6))
	var ready := blockers.is_empty() and elapsed + 1e-9 >= ABANDON_DOWN_HOLD_S
	return {
		"can_abandon": ready,
		"ready": ready,
		"hold_seconds": ABANDON_DOWN_HOLD_S,
		"held_seconds": _round_to(elapsed, 6),
		"remaining_seconds": remaining,
		"downed_ids": downed_ids,
		"left_behind_ids": downed_ids.duplicate() if ready else [],
		"blockers": blockers,
	}


static func relief_outcome(players: Array, hold_active: bool = false, hold_elapsed_seconds: Variant = 0.0) -> Variant:
	var gate: Variant = relief_gate(players)
	if typeof(gate) == TYPE_DICTIONARY and (gate as Dictionary).has("error"):
		return gate
	var gate_dict: Dictionary = gate as Dictionary
	if bool(gate_dict["can_relieve"]):
		return {
			"status": "relief",
			"outcome": "extracted",
			"left_behind_ids": [],
			"waiting_ids": [],
		}
	var abandon: Variant = can_abandon_down(players, hold_active, hold_elapsed_seconds)
	if typeof(abandon) == TYPE_DICTIONARY and (abandon as Dictionary).has("error"):
		return abandon
	var abandon_dict: Dictionary = abandon as Dictionary
	if bool(abandon_dict["can_abandon"]):
		var survivors: Array[String] = []
		for index in range(players.size()):
			var player: Dictionary = players[index] as Dictionary
			if not bool(player.get("alive", true)) or bool(player.get("left_behind", false)):
				continue
			if bool(player.get("downed", false)):
				continue
			survivors.append(_player_id(player, index))
		survivors.sort()
		return {
			"status": "abandon_withdraw",
			"outcome": "withdrawn",
			"left_behind_ids": (abandon_dict["left_behind_ids"] as Array).duplicate(),
			"survivor_ids": survivors,
			"waiting_ids": (gate_dict["waiting_ids"] as Array).duplicate(),
		}
	return {
		"status": "waiting",
		"outcome": "",
		"left_behind_ids": [],
		"waiting_ids": (gate_dict["waiting_ids"] as Array).duplicate(),
		"blockers": (abandon_dict["blockers"] as Array).duplicate(),
	}


static func credits_aggregate(events: Array, peers: Array = []) -> Variant:
	var totals: Dictionary = {}
	for raw_peer in peers:
		totals[str(raw_peer)] = {}
	var seen: Dictionary = {}
	for index in range(events.size()):
		if typeof(events[index]) != TYPE_DICTIONARY:
			return _fail_dict("credit event[%d] must be an object" % index)
		var event: Dictionary = events[index] as Dictionary
		for field in ["peer_id", "task_id", "instance_id"]:
			if typeof(event.get(field)) != TYPE_STRING or str(event.get(field)).strip_edges().is_empty():
				return _fail_dict("credit event[%d] missing non-empty %s" % [index, field])
		var peer_id := str(event["peer_id"])
		var task_id := str(event["task_id"])
		var instance_id := str(event["instance_id"])
		if not CREW_TASK_IDS.has(task_id):
			return _fail_dict("credit event[%d] unknown crew task %s" % [index, task_id])
		var units: Variant = event.get("units", 1)
		if not _is_int(units) or int(units) < 0:
			return _fail_dict("credit event[%d] units must be a non-negative integer" % index)
		if not totals.has(peer_id):
			totals[peer_id] = {}
		var key := "%s|%s|%s" % [peer_id, task_id, instance_id]
		if seen.has(key) or int(units) == 0:
			continue
		seen[key] = true
		var player_bucket: Dictionary = totals[peer_id] as Dictionary
		var current := int(player_bucket.get(task_id, 0))
		var cap := int(CREDIT_UNIT_CAPS[task_id])
		player_bucket[task_id] = mini(cap, current + int(units))
	var keys: Array = totals.keys()
	keys.sort()
	var result: Dictionary = {}
	for key in keys:
		result[str(key)] = (totals[key] as Dictionary).duplicate(true)
	return result


static func citations_for(team_events: Dictionary, credits: Variant = null) -> Array[String]:
	var citations: Array[String] = []
	var outcome := str(team_events.get("outcome", ""))
	var extracted := outcome == "extracted" or outcome == "completed" or outcome == "victory"
	var player_count := int(team_events.get("player_count", 1))
	var left_behind: Variant = team_events.get("left_behind_ids", [])
	if player_count >= 2 and extracted and bool(team_events.get("all_living_extracted", false)) and (typeof(left_behind) != TYPE_ARRAY or (left_behind as Array).is_empty()):
		citations.append("no_one_left_behind")
	var wire_cuts := int(team_events.get("wire_cuts", 0))
	if wire_cuts == 0 and typeof(credits) == TYPE_DICTIONARY:
		for peer in (credits as Dictionary).keys():
			var bucket: Variant = (credits as Dictionary)[peer]
			if typeof(bucket) == TYPE_DICTIONARY:
				wire_cuts += int((bucket as Dictionary).get("breach_obstacle", 0))
	if extracted and wire_cuts >= 2:
		citations.append("wire_and_wire")
	var waves_total := int(team_events.get("waves_total", 0))
	var waves_repelled := int(team_events.get("waves_repelled", 0))
	if extracted and waves_total >= 1 and waves_repelled >= waves_total and int(team_events.get("lane_breaches", 0)) == 0:
		citations.append("held_the_line")
	if extracted and bool(team_events.get("registered_call", false)):
		citations.append("registered_call")
	if extracted and int(team_events.get("revives", 0)) >= 1:
		citations.append("brought_them_in")
	return citations


static func field_store_use(store: Dictionary, item_id: String, player_side: String, manifest: Dictionary) -> Dictionary:
	var items_raw: Variant = manifest.get("items", {})
	if typeof(items_raw) != TYPE_DICTIONARY:
		return {"ok": false, "reason": "unknown_item", "item_id": item_id}
	var items_map: Dictionary = items_raw as Dictionary
	if not items_map.has(item_id) or typeof(items_map[item_id]) != TYPE_DICTIONARY:
		return {"ok": false, "reason": "unknown_item", "item_id": item_id}
	var item: Dictionary = items_map[item_id] as Dictionary
	var sides: Variant = manifest.get("sides", [])
	if typeof(sides) != TYPE_ARRAY or not (sides as Array).has(player_side):
		return {"ok": false, "reason": "unknown_side", "item_id": item_id}
	var item_sides: Variant = item.get("sides", [])
	if typeof(item_sides) != TYPE_ARRAY or not (item_sides as Array).has(player_side):
		return {"ok": false, "reason": "wrong_side", "item_id": item_id}
	var entries_raw: Variant = store.get("items", [])
	if typeof(entries_raw) != TYPE_ARRAY:
		return {"ok": false, "reason": "not_in_store", "item_id": item_id}
	var match_entry: Variant = null
	for raw_entry in (entries_raw as Array):
		if typeof(raw_entry) == TYPE_DICTIONARY and str((raw_entry as Dictionary).get("item_id", "")) == item_id:
			match_entry = raw_entry
			break
	if match_entry == null:
		return {"ok": false, "reason": "not_in_store", "item_id": item_id}
	var entry: Dictionary = match_entry as Dictionary
	var task_id := str(entry.get("task_id", ""))
	return {
		"ok": true,
		"reason": "",
		"item_id": item_id,
		"label": str(item.get("label", "")),
		"use_seconds": float(entry.get("use_seconds", 0.0)),
		"uses": int(entry.get("uses", 1)),
		"task_id": task_id,
		"source": "field_store",
		"capabilities": (item.get("capabilities", {}) as Dictionary).duplicate(true),
	}
