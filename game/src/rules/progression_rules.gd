class_name ProgressionRules
extends RefCounted

## XP and specialization rules (GDScript runtime port).

const BASE_XP: int = 100
const XP_GROWTH: float = 1.5
const BASE_MISSION_XP: int = 120
const BASE_PLAYER_XP: int = 60
const HARD_MISSION_BONUS: float = 1.25
const PARTIAL_PLAYER_XP_SCALE: float = 0.5
const SPECIALIZATION_REQUIREMENTS: Dictionary = {
	"vanguard": {"shield_mastery": 5, "weapon_specialist": 10},
	"marksman": {"aim_reflexes": 5, "shot_specialist": 10},
	"support": {"heal_specialist": 5, "supply_master": 10},
	"specialist": {"misc_mastery": 3, "specialist_ultimate": 6},
}
const SPECIALIZATION_EFFECTS: Dictionary = {
	"shield_mastery": {"name": "Shield Mastery", "xp_bonus_percent": 5},
	"weapon_specialist": {"name": "Weapon Specialist", "xp_bonus_percent": 10},
	"aim_reflexes": {"name": "Aim Reflexes", "xp_bonus_percent": 5},
	"shot_specialist": {"name": "Shot Specialist", "xp_bonus_percent": 10},
	"heal_specialist": {"name": "Heal Specialist", "xp_bonus_percent": 5},
	"supply_master": {"name": "Supply Master", "xp_bonus_percent": 10},
	"misc_mastery": {"name": "Misc Mastery", "xp_bonus_percent": 5},
	"specialist_ultimate": {"name": "Specialist Ultimate", "xp_bonus_percent": 10},
}


static func xp_needed_for_level(level: int) -> int:
	var lvl := maxi(1, level)
	return maxi(BASE_XP, int(float(BASE_XP) * pow(XP_GROWTH, float(lvl - 1))))


static func total_xp_for_level(level: int) -> int:
	var lvl := maxi(1, level)
	var total := 0
	for i in range(1, lvl):
		total += xp_needed_for_level(i)
	return total


static func add_xp(merc: MercenaryData, amount: int) -> bool:
	if amount < 0:
		push_error("amount must be non-negative")
		return false
	merc.xp += amount
	var leveled := false
	while merc.xp >= total_xp_for_level(merc.level + 1):
		merc.level += 1
		leveled = true
	return leveled


static func get_specialization_requirements(class_type: String) -> Dictionary:
	if SPECIALIZATION_REQUIREMENTS.has(class_type):
		return (SPECIALIZATION_REQUIREMENTS[class_type] as Dictionary).duplicate()
	return (SPECIALIZATION_REQUIREMENTS["specialist"] as Dictionary).duplicate()


static func check_specialization_unlock(merc: MercenaryData, specialization_id: String) -> bool:
	var requirements := get_specialization_requirements(merc.class_type)
	if not requirements.has(specialization_id):
		return false
	return merc.level >= int(requirements[specialization_id])


static func get_specialization_effect(specialization_id: String) -> Dictionary:
	if SPECIALIZATION_EFFECTS.has(specialization_id):
		return (SPECIALIZATION_EFFECTS[specialization_id] as Dictionary).duplicate()
	return {"name": specialization_id, "xp_bonus_percent": 0}


static func get_unlocked_specializations(class_type: String, level: int) -> Array[String]:
	var unlocked: Array[String] = []
	var requirements := get_specialization_requirements(class_type)
	var lvl := maxi(1, level)
	for spec_id in requirements.keys():
		if lvl >= int(requirements[spec_id]):
			unlocked.append(str(spec_id))
	return unlocked


static func newly_unlocked_specializations(
	class_type: String, old_level: int, new_level: int
) -> Array[String]:
	var before := get_unlocked_specializations(class_type, old_level)
	var newly: Array[String] = []
	for spec_id in get_unlocked_specializations(class_type, new_level):
		if not before.has(spec_id):
			newly.append(spec_id)
	return newly


static func specialization_xp_bonus_percent(class_type: String, level: int) -> int:
	var total := 0
	for spec_id in get_unlocked_specializations(class_type, level):
		if SPECIALIZATION_EFFECTS.has(spec_id):
			var effect: Dictionary = SPECIALIZATION_EFFECTS[spec_id]
			total += int(effect.get("xp_bonus_percent", 0))
	return total


static func player_level_for_xp(total_xp: int) -> int:
	var xp := maxi(0, total_xp)
	var level := 1
	while xp >= total_xp_for_level(level + 1):
		level += 1
	return level


static func add_player_xp(total_xp: int, amount: int) -> Dictionary:
	if amount < 0:
		push_error("amount must be non-negative")
		var safe_level := player_level_for_xp(maxi(0, total_xp))
		return {
			"player_xp": maxi(0, total_xp),
			"player_level": safe_level,
			"gained": 0,
			"leveled_up": false,
		}
	var before := maxi(0, total_xp)
	var after := before + amount
	var before_level := player_level_for_xp(before)
	var after_level := player_level_for_xp(after)
	return {
		"player_xp": after,
		"player_level": after_level,
		"gained": amount,
		"leveled_up": after_level > before_level,
	}


static func _coerce_at_least(raw: Variant, minimum: int) -> int:
	var value: int = minimum - 1
	var raw_type := typeof(raw)
	if raw_type == TYPE_INT:
		value = int(raw)
	elif raw_type == TYPE_FLOAT:
		var f: float = float(raw)
		if is_nan(f) or is_inf(f) or floor(f) != f:
			return minimum - 1
		value = int(f)
	else:
		return minimum - 1
	if value < minimum:
		return minimum - 1
	return value


static func normalize_player_progress(raw_xp: Variant, raw_level: Variant) -> Dictionary:
	var xp := _coerce_at_least(raw_xp, 0)
	var level := _coerce_at_least(raw_level, 1)
	if xp < 0:
		if level >= 1:
			xp = total_xp_for_level(level)
		else:
			xp = 0
			level = 1
	var derived := player_level_for_xp(xp)
	if level >= 1 and level > derived:
		xp = maxi(xp, total_xp_for_level(level))
		derived = player_level_for_xp(xp)
	return {"player_xp": xp, "player_level": derived}


static func should_apply_mission_rewards(mission_started: bool, reward_claimed: bool) -> bool:
	return mission_started and not reward_claimed


static func calculate_mission_rewards(
	mercenaries: Array[MercenaryData],
	outcome: String,
	reward_multiplier: float = 1.0,
	is_hard: bool = false,
	player_xp: int = 0,
	bonus_xp_percent: float = 0.0
) -> Dictionary:
	var xp_before := maxi(0, player_xp)
	var level_before := player_level_for_xp(xp_before)
	var multiplier := maxf(0.0, reward_multiplier)
	var hard_bonus := HARD_MISSION_BONUS if is_hard else 1.0
	var bonus_percent := maxf(0.0, bonus_xp_percent)
	var defense_bonus_multiplier := 1.0 + bonus_percent
	var combined := multiplier * hard_bonus

	var extracted_count := 0
	var eligible_count := 0
	for merc in mercenaries:
		if merc.state == "extracted":
			extracted_count += 1
		if merc.state != "dead":
			eligible_count += 1

	var rewarded := outcome == "completed" or outcome == "partial"
	var mission_factor := 0.0
	if outcome == "completed":
		if eligible_count > 0:
			mission_factor = 1.0
	elif outcome == "partial":
		if eligible_count > 0:
			mission_factor = minf(1.0, float(extracted_count) / float(eligible_count))

	var player_factor := 0.0
	if outcome == "completed":
		if eligible_count > 0:
			player_factor = 1.0
	elif outcome == "partial":
		player_factor = PARTIAL_PLAYER_XP_SCALE * mission_factor

	var merc_base_xp := 0
	if mission_factor > 0.0:
		merc_base_xp = int(floor(float(BASE_MISSION_XP) * combined * mission_factor * defense_bonus_multiplier))
	var player_gain := 0
	if player_factor > 0.0:
		player_gain = int(floor(float(BASE_PLAYER_XP) * combined * player_factor * defense_bonus_multiplier))

	var entries: Array = []
	var total_merc_xp := 0
	var level_ups := 0
	var unlock_events: Array = []
	for merc in mercenaries:
		var merc_xp_before := merc.xp
		var merc_level_before := merc.level
		var extracted := merc.state == "extracted"
		var bonus_percent_spec := specialization_xp_bonus_percent(merc.class_type, merc_level_before)
		var gained := 0
		if rewarded and extracted and merc_base_xp > 0:
			gained = int(floor(float(merc_base_xp * (100 + bonus_percent_spec)) / 100.0))
		var merc_xp_after := merc_xp_before + gained
		var merc_level_after := merc_level_before
		while merc_xp_after >= total_xp_for_level(merc_level_after + 1):
			merc_level_after += 1
		var newly := newly_unlocked_specializations(
			merc.class_type, merc_level_before, merc_level_after
		)
		for spec_id in newly:
			unlock_events.append({
				"merc_uuid": merc.merc_uuid,
				"specialization_id": spec_id,
			})
		if merc_level_after > merc_level_before:
			level_ups += 1
		total_merc_xp += gained
		entries.append({
			"uuid": merc.merc_uuid,
			"class_type": merc.class_type,
			"state": merc.state,
			"extracted": extracted,
			"xp_gained": gained,
			"xp_before": merc_xp_before,
			"xp_after": merc_xp_after,
			"level_before": merc_level_before,
			"level_after": merc_level_after,
			"leveled_up": merc_level_after > merc_level_before,
			"specialization_bonus_percent": bonus_percent_spec,
			"unlocked_specializations": get_unlocked_specializations(
				merc.class_type, merc_level_after
			),
			"newly_unlocked_specializations": newly,
		})

	var player_result := add_player_xp(xp_before, player_gain)
	var player_after := int(player_result.get("player_xp", xp_before))
	var player_level_after := int(player_result.get("player_level", level_before))
	return {
		"outcome": outcome,
		"rewarded": rewarded,
		"reward_multiplier": multiplier,
		"is_hard": is_hard,
		"hard_bonus": hard_bonus,
		"combined_multiplier": combined,
		"bonus_xp_percent": bonus_percent,
		"bonus_multiplier": defense_bonus_multiplier,
		"defense_bonus_applied": bonus_percent > 0.0,
		"mission_factor": mission_factor,
		"player_factor": player_factor,
		"extracted_count": extracted_count,
		"eligible_survivor_count": eligible_count,
		"merc_base_xp": merc_base_xp,
		"total_merc_xp": total_merc_xp,
		"total_player_xp": player_gain,
		"player_xp_gained": player_gain,
		"player_xp_before": xp_before,
		"player_xp_after": player_after,
		"player_level_before": level_before,
		"player_level_after": player_level_after,
		"player_leveled_up": player_level_after > level_before,
		"level_ups": level_ups,
		"mercenaries": entries,
		"newly_unlocked_specializations": unlock_events,
	}


static func apply_mission_rewards(
	mercenaries: Array[MercenaryData],
	outcome: String,
	reward_multiplier: float = 1.0,
	is_hard: bool = false,
	player_xp: int = 0,
	bonus_xp_percent: float = 0.0
) -> Dictionary:
	var breakdown := calculate_mission_rewards(
		mercenaries, outcome, reward_multiplier, is_hard, player_xp, bonus_xp_percent
	)
	var entries: Array = breakdown.get("mercenaries", [])
	for index in range(mercenaries.size()):
		if index >= entries.size():
			break
		var entry: Dictionary = entries[index]
		var gained := int(entry.get("xp_gained", 0))
		if gained > 0:
			add_xp(mercenaries[index], gained)
	return breakdown
