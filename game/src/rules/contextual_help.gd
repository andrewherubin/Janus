class_name ContextualHelp
extends RefCounted

## Pure contextual in-mission hint rules. Hints are concise, deduplicated and
## rate-limited so the event feed stays readable; one-shot tips fire once per
## deployment. Severity maps to HUD palette colors in the mission script.

const LOW_HEALTH_FRACTION := 0.30
const LOW_AMMO_FRACTION := 0.25

const HINTS: Dictionary = {
	"downed": {"severity": "danger", "once": false, "cooldown": 8.0},
	"revive_target": {"severity": "info", "once": false, "cooldown": 5.0},
	"low_health": {"severity": "danger", "once": false, "cooldown": 15.0},
	"empty_ammo": {"severity": "warn", "once": false, "cooldown": 6.0},
	"low_ammo": {"severity": "warn", "once": false, "cooldown": 12.0},
	"first_steps": {"severity": "info", "once": true, "cooldown": 9999.0},
	"defense_offer": {"severity": "success", "once": true, "cooldown": 9999.0},
	"extraction_ready": {"severity": "success", "once": true, "cooldown": 9999.0},
}


static func _make_hint(id: String, text_value: String) -> Dictionary:
	var spec: Dictionary = HINTS.get(id, {})
	return {
		"id": id,
		"text": text_value,
		"severity": str(spec.get("severity", "info")),
		"once": bool(spec.get("once", false)),
		"cooldown": float(spec.get("cooldown", 0.0)),
	}


static func _available(id: String, seen: Dictionary, now: float) -> bool:
	if not seen.has(id):
		return true
	var spec: Dictionary = HINTS.get(id, {})
	if bool(spec.get("once", false)):
		return false
	var entry: Variant = seen[id]
	if typeof(entry) != TYPE_DICTIONARY:
		return true
	var last_time := float((entry as Dictionary).get("last_time", -9999.0))
	return (now - last_time) >= float(spec.get("cooldown", 0.0))


static func _accept(id: String, text_value: String, seen: Dictionary, now: float) -> Dictionary:
	if not _available(id, seen, now):
		return {}
	return _make_hint(id, text_value)


static func hint_for_state(context: Dictionary, seen: Dictionary, now: float = 0.0) -> Dictionary:
	if bool(context.get("briefing_active", false)) or bool(context.get("pause_active", false)):
		return {}
	var local_state := str(context.get("local_state", "alive"))
	if local_state == "dead":
		return {}
	if local_state == "downed":
		var bleed := maxf(0.0, float(context.get("bleedout", 0.0)))
		var downed_text := "DOWNED - wait for a teammate with first aid (aid 2+) to revive you with E."
		if bleed > 0.0:
			downed_text = "DOWNED - bleed-out in %ds. A teammate with first aid (aid 2+) must revive you with E." % int(ceil(bleed))
		return _accept("downed", downed_text, seen, now)

	var revive_target := int(context.get("revive_target", -1))
	if revive_target >= 0:
		var revive_name := str(context.get("revive_name", "")).strip_edges()
		var revive_text := "Teammate down - press F nearby to revive."
		if revive_name != "":
			revive_text = "Revive %s - hold F nearby (needs aid 2+)." % revive_name
		var active_revive := _accept("revive_target", revive_text, seen, now)
		if not active_revive.is_empty():
			return active_revive

	var hp := int(context.get("hp", 0))
	var max_hp := maxi(1, int(context.get("max_hp", 100)))
	if hp > 0 and float(hp) / float(max_hp) <= LOW_HEALTH_FRACTION:
		var health_hint := _accept(
			"low_health",
			"Low health - wounds do not heal. Break contact and use cover.",
			seen,
			now
		)
		if not health_hint.is_empty():
			return health_hint

	var ammo := int(context.get("ammo", 0))
	var magazine := maxi(0, int(context.get("magazine", 0)))
	var reload_remaining := float(context.get("reload_remaining", 0.0))
	if reload_remaining <= 0.0 and magazine > 0:
		if ammo <= 0:
			return _accept("empty_ammo", "Magazine empty - press R to reload.", seen, now)
		if float(ammo) / float(magazine) <= LOW_AMMO_FRACTION:
			var ammo_hint := _accept("low_ammo", "Low ammo - press R to reload.", seen, now)
			if not ammo_hint.is_empty():
				return ammo_hint

	var first_steps := _accept(
		"first_steps",
		"WASD move | RMB aim (no reticle dot) | LMB fire | R reload | Q/E lean | Hold F interact | Esc pause",
		seen,
		now
	)
	if not first_steps.is_empty():
		return first_steps

	var defense_phase := str(context.get("defense_phase", "none"))
	if defense_phase == "available" and bool(context.get("near_assault", false)):
		var bonus := maxi(0, int(context.get("defense_bonus_percent", 0)))
		var defense_hint := _accept(
			"defense_offer",
			"Position seized - hold F here to defend, or extract now.",
			seen,
			now
		)
		if not defense_hint.is_empty():
			return defense_hint

	if bool(context.get("can_extract", false)) and not bool(context.get("near_extraction", false)):
		var extract_hint := _accept(
			"extraction_ready",
			"Extraction ready - reach the beacon and hold F to leave.",
			seen,
			now
		)
		if not extract_hint.is_empty():
			return extract_hint
	return {}


static func record_hint(seen: Dictionary, hint: Dictionary, now: float) -> void:
	var id := str(hint.get("id", ""))
	if id == "":
		return
	var count := 1
	if seen.has(id) and typeof(seen[id]) == TYPE_DICTIONARY:
		count = int((seen[id] as Dictionary).get("count", 0)) + 1
	seen[id] = {"last_time": now, "count": count}
