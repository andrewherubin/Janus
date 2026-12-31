class_name StoryCopy
extends RefCounted

## Central narrative, onboarding, field-manual and debrief copy for the Janus
## client. Company voice stays concise; era-specific names/places come from the
## era profile where applicable while onboarding teaches the shared v4 systems.

const COMPANY_NAME := "Janus Company"
const COMPANY_KICKER := "CONTRACTED SPECIALIST COMPANY"

const BOOT_EYEBROW := "JANUS COMPANY // CONTRACTED SPECIALIST COMPANY"
const BOOT_SUBTITLE := "Out-of-time specialists. Somme/Ancre trenches, September 1916. Permadeath."
const BOOT_DESCRIPTION := "Janus Company hires specialists out of their eras for the Ancre sector, September 1916. Cross No Man's Land, seize the trench, or hold it. Fallen mercenaries stay gone."
const BOOT_TAGS := ["SOMME 1916", "ANCRE FRONT", "PERMADEATH", "LOCAL SAVES"]

const HUB_EYEBROW := "Janus Company // Command Post"
const HUB_SUBTITLE := "Command post for Janus Company. Three mercenaries, one contract at a time, permadeath."
const HUB_FIELD_NOTES := "Pick one mercenary to deploy. Orders show risk, fee and optional bonus upfront. Kit resolves from era manifests per side. Only the deployed mercenary earns or dies; bench stays home."
const DEPLOY_EYEBROW := "Janus Company // Deploy"
const DEPLOY_SUBTITLE := "Choose an order and one mercenary. Review the resolved kit before deploying."
const LOBBY_EYEBROW := "Janus Company // Co-op LAN Session"
const LOBBY_SUBTITLE := "Host or join a company session, lock in, and deploy together. Match versions."

const RESULTS_KICKER := "AFTER-ACTION REPORT // JANUS COMPANY"
const PROFILE_SUBTITLE := "Local company save, backups, journal and diagnostics. Stays on this PC."
const DIAGNOSTICS_LOCAL_NOTE := "Local-only diagnostic bundle. Nothing is uploaded."

const BRIEFING_COMPANY_NOTE := "Janus Company contract: out-of-time specialists attached to divisional staff on the Somme/Ancre front. Clear the trench line, bring your people home."
const BRIEFING_TIP := "Field tip: clear the garrison, bomb the dugout, seize the strongpoint, or stand-to. Wounds do not heal - reach the relief point to extract alive."

const CONTROLS_REFERENCE: Array = [
	{"keys": "W A S D", "action": "Move"},
	{"keys": "MOUSE", "action": "Look"},
	{"keys": "SPACE", "action": "Jump"},
	{"keys": "SHIFT", "action": "Sprint forward"},
	{"keys": "CTRL / C", "action": "Crouch (hold to duck, release to stand)"},
	{"keys": "LMB", "action": "Shoot"},
	{"keys": "RMB", "action": "Aim down sights (no permanent reticle)"},
	{"keys": "R", "action": "Reload"},
	{"keys": "F (HOLD)", "action": "Interact / Secure / Defend / Extract"},
	{"keys": "Q / E", "action": "Lean left / right around cover (rebindable)"},
	{"keys": "ESC", "action": "Pause / Field manual"},
	{"keys": "H", "action": "Hide or show HUD"},
]

const ONBOARDING_STEPS: Array = [
	{
		"id": "company",
		"kicker": "THE COMPANY",
		"glyph": "trench",
		"title": "JANUS COMPANY",
		"body": "A contracted specialist company pulled out of time to the Ancre trenches, September 1916. Your company and its people persist on this PC.",
		"keys": ["JANUS COMPANY", "SOMME 1916"],
	},
	{
		"id": "people_traits",
		"kicker": "PEOPLE",
		"glyph": "mercenaries",
		"title": "PEOPLE HAVE TRAITS",
		"body": "Each mercenary has two or three human traits with plain effects, a civilian origin, and a look that stays with them. No levels or classes.",
		"keys": ["TRAITS", "ORIGIN"],
	},
	{
		"id": "kit_job",
		"kicker": "KIT",
		"glyph": "armory",
		"title": "KIT MAKES THE JOB",
		"body": "A personal pattern and kit tier resolve from the era manifest for the contract side. No shared stash, no equip screens.",
		"keys": ["PATTERN", "KIT TIER"],
	},
	{
		"id": "deploy_extract",
		"kicker": "DEPLOY",
		"glyph": "target",
		"title": "EXTRACTION PAYS",
		"body": "Choose an order and one mercenary to deploy. Fee, risk and optional bonus are shown upfront; Extraction pays only when the objectives are complete.",
		"keys": ["DEPLOY", "FEE", "EXTRACT"],
	},
	{
		"id": "wounded",
		"kicker": "WOUNDS",
		"glyph": "medic",
		"title": "WOUNDED CARRIES OVER",
		"body": "No regeneration. Downed and extracted leaves a mercenary WOUNDED at 70 HP; treat at the Command Post for £15 or clear it with a clean extraction.",
		"keys": ["WOUNDED", "NO REGEN", "TREAT £15"],
	},
	{
		"id": "permadeath",
		"kicker": "CONSEQUENCES",
		"glyph": "skull",
		"title": "DEAD STAY DEAD",
		"body": "Permadeath: a killed mercenary is gone from the roster, their kit and bonded mods are lost, and their name joins the Roll of Honour. Recruit a replacement via the free draft.",
		"keys": ["PERMADEATH", "ROLL OF HONOUR"],
	},
	{
		"id": "section_work",
		"kicker": "SECTION WORK",
		"glyph": "signal",
		"title": "SECTION WORK",
		"body": "Soft roles come from each kit's capabilities; every crew task has a slower generic fallback. Any mercenary with effective aid can revive a downed ally.",
		"keys": ["SOFT ROLES", "AID >= 2"],
	},
	{
		"id": "objectives",
		"kicker": "MISSION",
		"glyph": "flag",
		"title": "HOLD F TO ACT",
		"body": "WASD move, mouse look, LMB fire, RMB aim, R reload, Space jump, Shift sprint, hold Ctrl/C to crouch, Q/E to lean around cover. Clear, hold or defend the trench, then reach relief and hold F to extract.",
		"keys": ["W A S D", "LMB", "RMB", "R", "F (HOLD)"],
	},
	{
		"id": "help",
		"kicker": "FIELD MANUAL",
		"glyph": "manual",
		"title": "PAUSE & FIELD MANUAL",
		"body": "Esc opens pause and the Field Manual. H hides the HUD. Replay this briefing anytime from the Command Post.",
		"keys": ["ESC", "H"],
	},
]

const OUTCOME_CAUSES: Dictionary = {
	"completed": "All required objectives were completed and the deployed mercenary reached relief.",
	"partial": "The deployed mercenary came home, but the required objectives were incomplete.",
	"aborted_pause": "The mission was aborted from the pause menu before extraction.",
	"aborted": "The mission was aborted before extraction.",
	"active_merc_killed": "The deployed mercenary was killed before extraction.",
	"squad_wiped": "The company was wiped out before extraction.",
	"failed": "The deployed mercenary failed to reach extraction.",
	"all_dead": "The deployed mercenary was lost in the field.",
	"relief_handover": "All objectives were secured and the position was handed over to the relief.",
	"phase_plan_complete": "The mission objective was secured and the relief handover began.",
	"line_breached": "The defensive line was breached before the relief arrived.",
	"player_killed": "The deployed mercenary was killed in action.",
	"bled_out": "The deployed mercenary bled out before support could arrive.",
	"phase_timeout": "The phase clock expired before the objective was secured.",
	"timeout": "The mission clock expired before the relief arrived.",
	"mission_complete": "The mission was completed successfully.",
	"mission_failed": "The mission ended in failure.",
	"extracted_all": "The deployed mercenary reached relief with the objectives complete.",
	"not_extracted": "The deployed mercenary returned without completing the objectives.",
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
	return EraContext.copy(EraContext.default_era_id(), "briefing_company_note", BRIEFING_COMPANY_NOTE)


static func briefing_tip() -> String:
	return EraContext.copy(EraContext.default_era_id(), "briefing_tip", BRIEFING_TIP)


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
			return "The deployed mercenary extracted with the fee; the bench stayed home."
		"partial":
			return "The deployed mercenary returned without completing the objectives; no fee was paid."
		"aborted":
			return "No fee or rewards were granted. The deployed mercenary returns to the roster."
		"failed":
			return "No fee was granted. A fallen mercenary and their kit are lost permanently."
		"all_dead":
			return "No fee was granted. The deployed mercenary is lost - draft a replacement before deploying."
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
			return "Mercenary lost this deployment: deployed mercenary."
		return "Mercenary lost this deployment: none."
	var clean_names: Array[String] = []
	for raw in lost_names:
		var clean := str(raw).strip_edges()
		if clean != "":
			clean_names.append(clean)
	if not clean_names.is_empty():
		return "Mercenary lost this deployment: %s." % ", ".join(clean_names)
	return "Mercenary lost this deployment: %d." % deaths


static func results_next_step(result: String, roster_empty: bool) -> String:
	if roster_empty:
		return "NEXT STEP: Draft a replacement in MERCENARIES → HIRING."
	if result == "completed" or result == "partial":
		return "NEXT STEP: Return to the Command Post to treat wounds, review the dossier or take another order."
	return "NEXT STEP: Return to the Command Post, check the roster and draft a replacement if needed."


static func controls_compact_line() -> String:
	return "Controls: WASD move | Space jump | Shift sprint | Ctrl/C crouch (hold) | Mouse look | LMB shoot | RMB aim | B fire mode | R reload | Q/E lean | Hold F interact | Esc pause/menu"
