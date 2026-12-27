class_name StoryCopy
extends RefCounted

## Central narrative, onboarding, help and debrief copy for the Janus client.
## The company voice is consistent throughout: an interdimensional mercenary
## company of elite operators pulled from their own eras, currently contracted
## into occupied WWII Normandy. Keep entries concise and screen-ready.

const COMPANY_NAME := "Janus Company"
const COMPANY_KICKER := "INTERDIMENSIONAL MERCENARY COMPANY"

const BOOT_EYEBROW := "JANUS COMPANY // INTERDIMENSIONAL MERCENARY OUTFIT"
const BOOT_SUBTITLE := "Elite operators pulled from their eras. Historical extraction contracts. Permadeath."
const BOOT_DESCRIPTION := "The Janus Company hires elite operators out of their own eras and drops them into wars that are not theirs. Every current contract runs through occupied Normandy: seize the position, extract alive, or hold it against the counterattack. Your roster persists between contracts - and if a mercenary falls, they are gone."
const BOOT_TAGS := ["WWII NORMANDY", "OUT OF TIME", "PERMADEATH", "LOCAL SAVES"]

const HUB_EYEBROW := "Janus Company // Command Post"
const HUB_SUBTITLE := "Command post for the Janus Company. Operators are pulled from their own eras for this front - permadeath is permanent."
const HUB_FIELD_NOTES := "Flow: Deploy lock-in -> Contracts -> Armory -> mission. Roster cap 3; the active mercenary carries their name, look, and class weapon into missions. Wounds do not heal in the field, and fallen mercenaries are gone for good."

const ARMORY_EYEBROW := "Janus Company // Armory & Contracts"
const ARMORY_SUBTITLE := "Fit your active mercenary, choose a company contract, and deploy to the Normandy front."
const LOBBY_EYEBROW := "Janus Company // Co-op LAN Session"
const LOBBY_SUBTITLE := "Host or join a squad session, lock in, and deploy together. Every player must use the same game version."

const RESULTS_KICKER := "AFTER-ACTION REPORT // JANUS COMPANY"
const PROFILE_SUBTITLE := "Local profile, saves, backups, journal and diagnostics. Everything stays on this PC - no cloud, accounts, or telemetry."
const DIAGNOSTICS_LOCAL_NOTE := "Local-only diagnostic bundle. Nothing is uploaded; the file stays on this PC."

const BRIEFING_COMPANY_NOTE := "Janus Company contract: operators pulled from other eras, dropped into this front. Seize the position, bring your people home, and keep the outfit's name clean."
const BRIEFING_TIP := "Field tip: clear the local garrison to seize the position. Hold E at the captured position to defend it for bonus pay, or extract immediately. Wounds do not heal - extract alive."

const CONTROLS_REFERENCE: Array = [
	{"keys": "W A S D", "action": "Move"},
	{"keys": "MOUSE", "action": "Look"},
	{"keys": "SPACE", "action": "Jump"},
	{"keys": "SHIFT", "action": "Sprint forward"},
	{"keys": "CTRL / C", "action": "Crouch (hold)"},
	{"keys": "LMB", "action": "Shoot"},
	{"keys": "RMB", "action": "Aim down sights (no permanent reticle)"},
	{"keys": "R", "action": "Reload"},
	{"keys": "E (HOLD)", "action": "Interact / Secure / Defend / Extract / Revive"},
	{"keys": "ESC", "action": "Pause / Field manual"},
	{"keys": "H", "action": "Hide or show HUD"},
]

const ONBOARDING_STEPS: Array = [
	{
		"id": "company",
		"kicker": "STEP 1 // THE OUTFIT",
		"title": "WELCOME TO THE JANUS COMPANY",
		"body": "We are an interdimensional mercenary company: elite operators pulled out of our own eras and hired into someone else's war. Right now every contract runs through occupied Normandy, 1944. Take the contract, seize the position, and bring your people home.",
		"keys": ["JANUS COMPANY", "WWII NORMANDY"],
	},
	{
		"id": "move_look",
		"kicker": "STEP 2 // MOVEMENT",
		"title": "MOVE, LOOK & TAKE COVER",
		"body": "WASD moves and the mouse looks. Space jumps, Shift sprints forward, and holding Ctrl or C crouches you behind low cover. Crouching steadies your aim and makes you a harder target.",
		"keys": ["W A S D", "MOUSE", "SPACE", "SHIFT", "CTRL / C"],
	},
	{
		"id": "shoot_ads",
		"kicker": "STEP 3 // WEAPONS",
		"title": "SHOOT WITH REAL SIGHTS",
		"body": "LMB fires. Hold RMB to raise your iron sights or scope - there is no permanent reticle dot on screen, so trust the weapon. Rounds travel and drop over distance; crouch or aim to tighten your spread.",
		"keys": ["LMB", "RMB", "NO RETICLE DOT"],
	},
	{
		"id": "reload",
		"kicker": "STEP 4 // AMMO",
		"title": "RELIEVE THE MAGAZINE",
		"body": "Press R to reload. A reloading weapon cannot fire, so reload behind cover. Watch the magazine count in the lower-right corner of the HUD.",
		"keys": ["R"],
	},
	{
		"id": "interact",
		"kicker": "STEP 5 // OBJECTIVES",
		"title": "HOLD E TO ACT",
		"body": "Clear the local garrison, then hold E at the objective position to secure it. Once seized, you can extract immediately - or hold E at the captured position to defend it and repel counterattack waves for bonus XP.",
		"keys": ["E (HOLD)"],
	},
	{
		"id": "revive",
		"kicker": "STEP 6 // CASUALTIES",
		"title": "DOWNED & REVIVE",
		"body": "Wounds do not heal on their own. In co-op, a downed mercenary can only be revived by a living Support-class teammate pressing E nearby before the bleed-out timer ends; the reviver pays 25 health and the revive restores up to 50. Reaching zero HP in solo ends the deployment.",
		"keys": ["E (HOLD)", "NO REGENERATION"],
	},
	{
		"id": "permadeath",
		"kicker": "STEP 7 // CONSEQUENCES",
		"title": "PERMADEATH IS PERMANENT",
		"body": "Mercenaries who die are gone for good, along with their earned XP, gear and specialization. Survivors keep what they earned. You can recruit replacements on the Recruit tab of the Command Post up to a roster of three.",
		"keys": ["ROSTER MAX 3", "NO RELOAD"],
	},
	{
		"id": "extract",
		"kicker": "STEP 8 // EXFIL",
		"title": "EXTRACT ALIVE",
		"body": "When the mission is complete, reach the extraction beacon and hold E. Extracting alive banks rewards for every survivor. Aborting from the pause menu grants nothing.",
		"keys": ["E (HOLD)", "EXTRACT ALIVE"],
	},
	{
		"id": "help",
		"kicker": "STEP 9 // FIELD MANUAL",
		"title": "PAUSE & REPLAY HELP",
		"body": "Press Esc for pause, abort, controls and the field manual. Press H in a mission to hide or show the HUD. You can replay this briefing from the Boot menu, the Command Post, or the pause menu at any time.",
		"keys": ["ESC", "H", "REPLAY ANYTIME"],
	},
]

const OUTCOME_CAUSES: Dictionary = {
	"completed": "All objectives were completed and the squad reached extraction.",
	"partial": "Objectives were completed, but not every mercenary made it out.",
	"aborted_pause": "The mission was aborted from the pause menu before extraction.",
	"aborted": "The mission was aborted before extraction.",
	"active_merc_killed": "The active mercenary was killed before extraction.",
	"squad_wiped": "The squad was wiped out before extraction.",
	"failed": "The squad failed to reach extraction.",
	"all_dead": "All mercenaries were lost in the field.",
}


static func onboarding_step(step_index: int) -> Dictionary:
	if step_index < 0 or step_index >= ONBOARDING_STEPS.size():
		return {}
	return ONBOARDING_STEPS[step_index]


static func onboarding_step_ids() -> Array[String]:
	var out: Array[String] = []
	for step in ONBOARDING_STEPS:
		out.append(str((step as Dictionary).get("id", "")))
	return out


static func briefing_company_note() -> String:
	return BRIEFING_COMPANY_NOTE


static func briefing_tip() -> String:
	return BRIEFING_TIP


static func outcome_title(result: String) -> String:
	match result:
		"completed":
			return "MISSION COMPLETE"
		"partial":
			return "PARTIAL EXTRACTION"
		"aborted":
			return "MISSION ABORTED"
		"failed":
			return "MISSION FAILED"
		"all_dead":
			return "KIA - MISSION FAILED"
		_:
			return result.to_upper()


static func outcome_accent_kind(result: String) -> String:
	match result:
		"completed":
			return "success"
		"partial", "aborted":
			return "warning"
		"failed", "all_dead":
			return "danger"
		_:
			return "muted"


static func outcome_cause(result: String, cause_code: String = "") -> String:
	var code := cause_code.strip_edges()
	if code != "" and OUTCOME_CAUSES.has(code):
		return str(OUTCOME_CAUSES[code])
	if OUTCOME_CAUSES.has(result):
		return str(OUTCOME_CAUSES[result])
	return "The deployment ended."


static func outcome_consequence(result: String) -> String:
	match result:
		"completed":
			return "Extracted survivors bank XP and keep their progress."
		"partial":
			return "Only extracted survivors earn XP. Fallen mercenaries are permanently lost."
		"aborted":
			return "No XP or rewards were granted. Surviving mercenaries return to the roster."
		"failed":
			return "No XP or rewards were granted. Any fallen mercenaries are permanently lost."
		"all_dead":
			return "No XP or rewards were granted. The roster is empty - recruit a replacement before deploying."
		_:
			return "No rewards were granted."


static func outcome_explanation(result: String, context: Dictionary = {}) -> Dictionary:
	var cause_code := str(context.get("cause_code", ""))
	if cause_code == "" and str(context.get("cause", "")) != "":
		cause_code = str(context.get("cause", ""))
	return {
		"title": outcome_title(result),
		"cause": outcome_cause(result, cause_code),
		"consequence": outcome_consequence(result),
		"accent": outcome_accent_kind(result),
	}


static func objective_progress_text(entries: Array) -> String:
	if entries.is_empty():
		return "Objectives: none recorded for this deployment."
	var total := 0
	var done := 0
	var remaining: Array[String] = []
	for raw in entries:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = raw
		total += 1
		if bool(entry.get("completed", false)):
			done += 1
			continue
		var description := str(entry.get("description", "")).strip_edges()
		if description == "":
			description = str(entry.get("kind", "objective")).strip_edges()
		if description == "":
			description = "unnamed objective"
		if bool(entry.get("optional", false)):
			description = "optional: %s" % description
		remaining.append(description)
	if total == 0:
		return "Objectives: none recorded for this deployment."
	var text_value := "Objectives: %d/%d complete" % [done, total]
	if remaining.is_empty():
		return text_value + " - all secured."
	return text_value + " - remaining: " + ", ".join(remaining) + "."


static func mercenary_loss_line(lost_names: Array, deaths: int, result: String = "") -> String:
	if deaths <= 0:
		if result == "all_dead":
			return "Mercenaries lost this deployment: entire roster."
		return "Mercenaries lost this deployment: none."
	var clean_names: Array[String] = []
	for raw in lost_names:
		var clean := str(raw).strip_edges()
		if clean != "":
			clean_names.append(clean)
	if not clean_names.is_empty():
		return "Mercenaries lost this deployment: %s." % ", ".join(clean_names)
	return "Mercenaries lost this deployment: %d." % deaths


static func results_next_step(result: String, roster_empty: bool) -> String:
	if roster_empty:
		return "NEXT STEP: Return to the Command Post and recruit a replacement mercenary on the Recruit tab."
	if result == "completed" or result == "partial":
		return "NEXT STEP: Return to the Command Post to review survivors, lock in on Deploy and deploy another contract."
	return "NEXT STEP: Return to the Command Post, check roster and gear, then redeploy when ready."


static func controls_compact_line() -> String:
	return "Controls: WASD move | Space jump | Shift sprint | Ctrl/C crouch (hold) | Mouse look | LMB shoot | RMB aim | B fire mode | R reload | Hold E interact | Esc pause/menu"
