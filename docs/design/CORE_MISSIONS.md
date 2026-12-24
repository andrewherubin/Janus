# Mission System — Sequential Objectives & Extraction

**Status:** Implemented (M2)  
**Date:** 2026-12-24

## Overview

The `missions` module manages sequential primary objectives, extraction mechanics, and individual mercenary outcomes. Has **zero Godot dependencies**.

## Objective Sequencing

Each contract has 2-3 sequential objectives that must be completed in order:

```gdscript
# Sequential objective management
func start_objective_sequence(contract_id: String) -> bool:
	"""Start the objective sequence for a contract."""
	
	var objectives = ContractManager.get_objectives(contract_id)
	if not objectives or objectives.size() == 0:
		Log.error("core", "no_objectives_for_contract", {"contract": contract_id})
		return false
	
	# Start from first objective
	return start_next_objective(objectives[0], contract_id)
```

## Objective Completion

Objectives are tracked individually per mercenary deployment:

```gdscript
func complete_objective(objective_id: String, merc_uuid: String, success: bool) -> bool:
	"""Record objective completion status for a merc."""
	
	var objectives = MissionManager.get_objectives()
	if not objectives:
		return false
	
	objectives[0].completed_mercs.add(merc_uuid)
	
	Log.info("core", "objective_completed", {
		"objective_id": objective_id,
		"merc_uuid": merc_uuid,
		"success": success
	})
	
	return true
```

## Extraction Mechanics

Extraction is individual per mercenary. Can be successful or failed (death):

```gdscript
# Individual extraction per merc
func attempt_extraction(merc_uuid: String) -> bool:
	"""Attempt extraction for a single mercenary."""
	
	var objectives = MissionManager.get_objectives()
	if objectives.size() < 1:
		Log.error("core", "extraction_before_objectives")
		return false
	
	var last_obj = objectives[objectives.size() - 1]
	
	# Check if merc completed all objectives
	if not last_obj.completed_mercs.has(merc_uuid):
		Log.info("core", "extraction_failed_due_to_objective", {
			"merc_uuid": merc_uuid,
			"reason": "objectives_not_complete"
		})
		return false
	
	Log.info("core", "extraction_attempted", {
		"merc_uuid": merc_uuid,
		"objectives_completed": last_obj.completed_mercs.size()
	})
	
	return true  # Extraction succeeds (mercy of the game)
```

## Deployment End States

| State | Trigger | Outcome |
|-------|---------|---------|
| `COMPLETED` | All mercs extracted successfully | Rewards applied, progress saved |
| `DEPLOYMENT_FAILED` | Host disconnect during deployment | ABORTED (restore pre-deployment state) |
| `ALL_DEAD` | All mercs died in mission | No rewards, permadeath confirmed |

## Implementation Location

`game/src/core/missions.py` (pure GDScript, no engine deps)

---

*Generated from project plan at `C:\Users\Andrew\.opencode\plan\game-project-plan.md`*
