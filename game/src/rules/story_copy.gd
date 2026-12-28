class_name StoryCopy
extends RefCounted

## Central narrative, onboarding, help and debrief copy for the Janus client.
## The company voice is consistent throughout: an interdimensional mercenary
## company of elite operators pulled from their own eras, currently contracted
## into the WW1 Somme/Ancre sector, September 1916. Keep entries concise.

const COMPANY_NAME := "Janus Company"
const COMPANY_KICKER := "INTERDIMENSIONAL MERCENARY COMPANY"

const BOOT_EYEBROW := "JANUS COMPANY // INTERDIMENSIONAL MERCENARY OUTFIT"
const BOOT_SUBTITLE := "Operators pulled from their eras. Trench contracts on the Somme/Ancre front. Permadeath."
const BOOT_DESCRIPTION := "The Janus Company hires specialists out of their own eras and drops them into wars that are not theirs. Current contracts run through the Ancre sector, September 1916: cross No Man's Land, seize the trench, or hold it against the counterattack. Your roster persists between contracts - and if a mercenary falls, they are gone."
const BOOT_TAGS := ["WW1 SOMME 1916", "OUT OF TIME", "PERMADEATH", "LOCAL SAVES"]

const HUB_EYEBROW := "Janus Company // Command Post"
const HUB_SUBTITLE := "Command post for the Janus Company. Operators are pulled from their own eras for the Ancre front - permadeath is permanent."
const HUB_FIELD_NOTES := "Flow: Deploy lock-in -> Contracts -> Armory -> mission. Roster cap 3; the active mercenary carries their name, look, and class weapon into missions. Wounds do not heal in the field, and fallen mercenaries are gone for good."

const ARMORY_EYEBROW := "Janus Company // Armory & Contracts"
const ARMORY_SUBTITLE := "Fit your active mercenary, choose a company contract, and deploy to the Somme sector."
const LOBBY_EYEBROW := "Janus Company // Co-op LAN Session"
const LOBBY_SUBTITLE := "Host or join a squad session, lock in, and deploy together. Every player must use the same game version."

const RESULTS_KICKER := "AFTER-ACTION REPORT // JANUS COMPANY"
const PROFILE_SUBTITLE := "Local profile, saves, backups, journal and diagnostics. Everything stays on this PC - no cloud, accounts, or telemetry."
const DIAGNOSTICS_LOCAL_NOTE := "Local-only diagnostic bundle. Nothing is uploaded; the file stays on this PC."

const BRIEFING_COMPANY_NOTE := "Janus Company contract: operators pulled from their own eras, attached to divisional staff on the Somme/Ancre front. Clear the trench line, bring your people home, and keep the outfit's name clean."
const BRIEFING_TIP := "Field tip: clear the local garrison to seize the trench, bomb the dugout, hold the strongpoint, or stand-to against the counterattack. Wounds do not heal - reach the relief point to extract alive."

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
		"kicker": "THE OUTFIT",
		"glyph": "compass",
		"title": "JANUS COMPANY",
		"body": "An interdimensional mercenary outfit. Operators pulled from their own eras into the Ancre sector, September 1916.",
		"keys": ["JANUS COMPANY", "WW1 SOMME 1916"],
	},
	{
		"id": "move_look",
		"kicker": "MOVEMENT",
		"glyph": "move",
		"title": "MOVE & TAKE COVER",
		"body": "WASD moves, mouse looks. Space jumps, Shift sprints, hold Ctrl or C to crouch behind cover.",
		"keys": ["W A S D", "MOUSE", "SPACE", "SHIFT", "CTRL / C"],
	},
	{
		"id": "shoot_ads",
		"kicker": "WEAPONS",
		"glyph": "target",
		"title": "SHOOT WITH REAL SIGHTS",
		"body": "LMB fires; hold RMB to aim. No permanent reticle dot — trust the sights.",
		"keys": ["LMB", "RMB", "NO RETICLE DOT"],
	},
	{
		"id": "reload",
		"kicker": "AMMO",
		"glyph": "ammo",
		"title": "RELOAD",
		"body": "Press R to reload behind cover.",
		"keys": ["R"],
	},
	{
		"id": "interact",
		"kicker": "OBJECTIVES",
		"glyph": "flag",
		"title": "HOLD E TO ACT",
		"body": "Clear the garrison, hold E to secure and extract — or hold E to defend against the counterattack for bonus XP.",
		"keys": ["E (HOLD)"],
	},
	{
		"id": "revive",
		"kicker": "CASUALTIES",
		"glyph": "medic",
		"title": "DOWNED & REVIVE",
		"body": "No regeneration. In co-op a living Support teammate holds E to revive before bleed-out; solo, zero HP ends the deployment.",
		"keys": ["E (HOLD)", "NO REGEN"],
	},
	{
		"id": "permadeath",
		"kicker": "CONSEQUENCES",
		"glyph": "skull",
		"title": "PERMADEATH",
		"body": "Fallen mercenaries are gone with their XP and gear. Recruit replacements in the Command Post, up to a roster of three.",
		"keys": ["PERMADEATH", "ROSTER MAX 3"],
	},
	{
		"id": "extract",
		"kicker": "EXFIL",
		"glyph": "extract",
		"title": "EXTRACT ALIVE",
		"body": "Reach the extraction beacon and hold E to bank rewards for every survivor.",
		"keys": ["E (HOLD)", "EXTRACT"],
	},
	{
		"id": "help",
		"kicker": "FIELD MANUAL",
		"glyph": "manual",
		"title": "PAUSE & FIELD MANUAL",
		"body": "Esc opens pause and the Field Manual. H hides the HUD. Replay this briefing anytime.",
		"keys": ["ESC", "H"],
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
