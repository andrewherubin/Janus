class_name ObjectiveData
extends RefCounted

## Mission objective state.

var id: String
var kind: String = "capture"
var description: String = ""
var completed_mercs: Array[String] = []
var optional: bool = false


func _init(p_id: String = "", p_kind: String = "capture", p_description: String = "", p_optional: bool = false) -> void:
	id = p_id
	kind = p_kind
	description = p_description
	optional = p_optional


func is_completed() -> bool:
	return not completed_mercs.is_empty()


func mark_completed(merc_uuid: String) -> void:
	if not completed_mercs.has(merc_uuid):
		completed_mercs.append(merc_uuid)


func is_completed_by(merc_uuid: String) -> bool:
	return completed_mercs.has(merc_uuid)
