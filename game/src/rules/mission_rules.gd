class_name MissionRules
extends RefCounted

## Sequential objective and extraction rules (GDScript runtime port).

const MIN_OBJECTIVES: int = 4
const MAX_OBJECTIVES: int = 8
const LEGACY_FALLBACK_OBJECTIVES: int = 2
const SUPPORTED_KINDS: Array[String] = [
	"capture", "secure", "clear", "destroy", "recon", "retrieve", "defend", "eliminate", "extract",
]


static func default_objectives(contract_id: String) -> Array[ObjectiveData]:
	return [
		ObjectiveData.new("%s_obj_1" % contract_id, "capture", "Seize the objective"),
		ObjectiveData.new("%s_obj_2" % contract_id, "extract", "Reach extraction"),
	]


static func complete_objective(
	objectives: Array[ObjectiveData], objective_id: String, merc_uuid: String, started: bool
) -> bool:
	if not started:
		return false
	for index in range(objectives.size()):
		var obj := objectives[index]
		if obj.id != objective_id:
			continue
		if not obj.optional:
			for previous_index in range(index):
				var previous := objectives[previous_index]
				if previous.optional:
					continue
				if not previous.is_completed_by(merc_uuid):
					return false
		obj.mark_completed(merc_uuid)
		return true
	return false


static func merc_completed_all(objectives: Array[ObjectiveData], merc_uuid: String) -> bool:
	if objectives.is_empty():
		return false
	for obj in objectives:
		if not obj.is_completed_by(merc_uuid):
			return false
	return true


static func merc_completed_required(objectives: Array[ObjectiveData], merc_uuid: String) -> bool:
	if objectives.is_empty():
		return false
	for obj in objectives:
		if obj.optional:
			continue
		if not obj.is_completed_by(merc_uuid):
			return false
	return true


static func attempt_extraction(objectives: Array[ObjectiveData], merc_uuid: String, started: bool) -> bool:
	if not started or objectives.is_empty():
		return false
	return merc_completed_required(objectives, merc_uuid)


static func determine_end_state(mercenaries: Array[MercenaryData]) -> String:
	if mercenaries.is_empty():
		return "all_dead"
	var extracted := 0
	var dead := 0
	for merc in mercenaries:
		if merc.state == "extracted":
			extracted += 1
		elif merc.state == "dead":
			dead += 1
	if extracted == mercenaries.size():
		return "completed"
	if dead == mercenaries.size():
		return "all_dead"
	return "partial"


static func handle_unresolved_contract() -> String:
	return "aborted"
