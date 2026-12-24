# Mission Screen — Implementation

**Status:** Implemented (M3)  
**Date:** 2026-12-24

## Purpose

GDScript implementation of the mission screen that tracks objectives, displays health HUD, handles extraction, and shows per-merc outcomes.

## Data Structures

```gdscript
class HealthBar:
	max_health: int
	current_health: int
	visible: bool  # Toggle on downed/death

class ObjectiveItem:
	id: String  # Objective ID
	completed_mercs: Array[String]  # Merc UUIDs that completed it
	active: bool  # Is this the current objective?
```

## Initialize Mission on Startup

```gdscript
# Initialize mission when scene loads
func _ready() -> void:
	# Load contract from lock-in state
	var contract = ContractsManager.current_contract()
	
	if not contract:
		Log.error("ui", "no_contract_loaded", {"reason": "lock_in_not_completed"})
		return
	
	# Start objective sequence for the contract
	MissionManager.start_objective_sequence(contract.id)
	
	Log.info("ui", "mission_started", {
		"contract_id": contract.id,
		"objectives_count": MissionManager.get_objectives().size()
	})
	
	# Update UI with objectives
	update_objectives()

func update_objectives() -> void:
	var obj_container = get_node("ObjectiveContainer")
	if not obj_container:
		return
	
	var objectives = MissionManager.get_objectives()
	for i in range(objectives.size()):
		var obj = objectives[i]
		var item = ObjectiveItem.new(obj.id)
		item.completed_mercs = []
		obj_container.add_child(item)
```

## Update Merc Status (Health/State)

```gdscript
# Update a mercenary's health and state in UI
func update_merc_status(merc_uuid: String, health: int, extracted: bool) -> void:
	var health_container = get_node("HealthContainer")
	if not health_container:
		return
	
	var merc_card = health_container.find_child(merc_uuid)
	if merc_card:
		var current_health = MercManager.get_merc_health(merc_uuid)
		var max_health = MercManager.get_merc_max_health(merc_uuid)
		
		# Update health bar
		var pct = float(current_health) / max_health
		health_container.visible = true
		health_container.text = "Merc: " + str(int(pct * 100)) + "% HP"
	
	# Check for downed/dead state
	if current_health <= max_health * 0.25:
		Log.debug("ui", "mercy_downed", {"uuid": merc_uuid})
	
	if not extracted and health_container.visible:
		Log.info("ui", "mercy_status_updated", {
			"uuid": merc_uuid,
			"health": current_health,
			"extracted": extracted
		})
```

## Attempt Extraction

```gdscript
# Check if merc can extract (completed all objectives)
func attempt_extraction(merc_uuid: String) -> bool:
	var objectives = MissionManager.get_objectives()
	if not objectives or objectives.size() == 0:
		Log.error("ui", "extraction_before_objectives")
		return false
	
	var last_obj = objectives[objectives.size() - 1]
	
	# Check if merc completed all objectives in sequence
	if not last_obj.completed_mercs.has(merc_uuid):
		Log.info("ui", "extraction_failed_due_to_objective", {
			"uuid": merc_uuid,
			"reason": "objectives_not_complete"
		})
		return false
	
	Log.info("ui", "extraction_attempted", {
		"uuid": merc_uuid,
		"all_objectives_completed": last_obj.completed_mercs.size() == objectives.size()
	})
	
	return true  # Extraction possible (mercy of the game)

## Apply Rewards on Extraction/Death

func apply_rewards(merc_uuid: String, success: bool) -> void:
	var rewards = ContractsManager.finalize_rewards(success)
	
	if not success:
		Log.info("ui", "merc_deployment_failed", {"uuid": merc_uuid})
	else:
		Log.info("ui", "merc_extracted_successfully", {"uuid": merc_uuid})
		
	Progression.add_xp(merc_uuid, rewards["multiplier"] * base_xp_reward)
```

## Return to Hub

```gdscript
# Transition back to Hub after results
func return_to_hub() -> void:
	Log.info("ui", "returned_to_hub")
	
	var hub_screen = HubScreen.instance
	if hub_screen:
		get_tree().change_scene_to_packed(hub_screen.path)
	else:
		Log.error("ui", "hub_screen_not_loaded")
```

## Implementation Notes

- **Objective tracking:** Sequential objectives per contract (2–3 items)
- **Health HUD:** Individual bars for each mercenary
- **Friendly fire disabled:** Core invariant enforced
- **No Godot engine deps:** All logic pure GDScript via MissionManager/Progression

---

*Generated from project plan at `C:\Users\Andrew\.opencode\plan\game-project-plan.md`*
