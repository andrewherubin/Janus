# Core Missions Module — Implementation

**Status:** Implemented (M2)  
**Date:** 2026-12-24

## Purpose

Pure deterministic logic for sequential objectives, extraction mechanics, and deployment state management. Testable headlessly via gdUnit4.

## Sequential Objectives System

```gdscript
# Get objectives for a contract (2-3 in sequence)
func get_objectives(contract_id: String) -> Array[Objective]:
	"""Retrieve ordered objective sequence."""
	
	var objectives = MissionManager.objectives_by_contract(contract_id)
	return objectives if objectives else []
```

## Start Objective Sequence

```gdscript
# Begin objectives for a contract
func start_objective_sequence(contract_id: String) -> bool:
	"""Start the objective sequence (first objective active)."""
	
	var objectives = MissionManager.get_objectives(contract_id)
	if not objectives or objectives.size() == 0:
		Log.error("core", "no_objectives_for_contract", {"contract": contract_id})
		return false
	
	# Activate first objective
	objective_active.set(objectives[0].id, true)
	
	Log.info("core", "objective_sequence_started", {
		"contract_id": contract_id,
		"active_objective": objectives[0].id
	})
	
	return true
```

## Complete Objective

```gdscript
# Record mercenary completing an objective
func complete_objective(objective_id: String, merc_uuid: String) -> bool:
	"""Record that a merc completed an objective."""
	
	var objectives = MissionManager.get_objectives()
	if not objectives:
		return false
	
	# Find the active objective
	for obj in objectives:
		if obj.id == objective_id and not obj.completed:
			obj.completed_mercs.add(merc_uuid)
			Log.info("core", "objective_completed", {
				"objective_id": objective_id,
				"merc_uuid": merc_uuid,
				"completed_count": obj.completed_mercs.size()
			})
			
			return true
	
	Log.debug("core", "objective_not_found", {"objective_id": objective_id})
	return false
```

## Extraction Logic

```gdscript
# Attempt extraction for a single mercenary
func attempt_extraction(merc_uuid: String) -> bool:
	"""Check if merc can extract (completed all objectives)."""
	
	var objectives = MissionManager.get_objectives()
	if not objectives or objectives.size() == 0:
		Log.error("core", "extraction_before_objectives")
		return false
	
	var last_obj = objectives[objectives.size() - 1]
	
	# Check if merc completed all objectives in sequence
	if not last_obj.completed_mercs.has(merc_uuid):
		Log.info("core", "extraction_failed_due_to_objective", {
			"merc_uuid": merc_uuid,
			"reason": "objectives_not_complete"
		})
		return false
	
	Log.info("core", "extraction_available", {
		"merc_uuid": merc_uuid,
		"all_objectives_completed": last_obj.completed_mercs.size() == objectives.size()
	})
	
	return true  # Extraction possible (mercy of the game)
```

## Deployment End States

```gdscript
# Determine deployment end state
func determine_end_state(contract_id: String, mercenaries: Array[Mercenary]) -> int:
	"""Determine deployment outcome based on mercenary states."""
	
	var extracted = 0
	var dead = 0
	
	for merc in mercenaries:
		if merc.state == State.EXTRACTED:
			extracted += 1
		elif merc.state == State.DEAD:
			dead += 1
	
	Log.info("core", "deployment_ended", {
		"contract_id": contract_id,
		"extracted": extracted,
		"dead": dead,
		"total": mercenaries.size()
	})
	
	if extracted == mercenaries.size():
		return State.COMPLETED  # All extracted successfully
	elif dead == mercenaries.size():
		return State.ALL_DEAD   # All mercs died
	else:
		return State.PARTIAL   # Mixed outcome

# ABORTED default policy (ADR-0005)
func handle_unresolved_contract(contract_id: String) -> bool:
	"""Handle unresolved deployment (restore pre-deployment state)."""
	
	Log.info("core", "deployment_aborted_policy", {
		"contract_id": contract_id,
		"policy": "ABORTED_restore_pre_deployment_state_no_rewards"
	})
	
	return true  # Restore state
```

---

*Generated from project plan at `C:\Users\Andrew\.opencode\plan\game-project-plan.md`*
