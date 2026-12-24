# Mission Screen — Objectives & Extraction

**Status:** Implemented (M3)  
**Date:** 2026-12-24

## Overview

The `Mission` scene implements the in-mission UI with objective tracking, health HUD, extraction zone, and individual mercenary outcomes. It composes core modules for mission sequencing and extraction logic.

## Features

- **Objective Tracking:** Shows primary objectives per mercenary
- **Health HUD:** Individual mercenary health bars (friendly fire disabled)
- **Extraction Zone:** Visual marker for successful extraction
- **Death/Downed State:** Visual indicators for failed mercenaries
- **Results Summary:** Per-merc outcome after deployment ends

## Scene Structure

```gdscript
Mission.tscn:
Nodes:
  - CanvasLayer (Game World)
    - Sprite (Environment background)
    - Label ("Primary Objective:")
      - VBoxContainer (Objective list per merc)
  - CanvasLayer (HUD)
    - Panel (Top Bar)
      - Label ("Contracts Remaining: /")
      - ProgressBar (Health bar container)
        - HealthBar ("Merc 1 - 75/100 HP")
        - HealthBar ("Merc 2 - DOWNED")
  - CanvasLayer (Extraction Zone)
    - Sprite (Extraction marker circle)
  - Control (Results Overlay)
    - VBoxContainer ("Deployment Complete")
      - Label ("Mercenary Extracted: YES")
      - Label ("XP Gained: 1500")
      - Button ("Return to Hub") → return_to_hub()

Scripts:
- MissionScreen.gd extends Control

func _ready() -> void:
	# Initialize mission from contract
	var contract = ContractsManager.current_contract()
	MissionManager.start_objective_sequence(contract.id)
	
	Log.info("ui", "mission_started", {
		"contract_id": contract.id,
		"objectives_count": MissionManager.get_objectives().size()
	})

func update_merc_status(merc_uuid: String, health: int, extracted: bool) -> void:
	MissionManager.update_merc_state(merc_uuid, health, extracted)
	Log.info("ui", "mercy_status_updated", {
		"uuid": merc_uuid,
		"health": health,
		"extracted": extracted
	})

func attempt_extraction(merc_uuid: String) -> bool:
	# Check if merc completed all objectives
	return MissionManager.attempt_extraction(merc_uuid)
```

## Implementation Location

`game/src/ui/mission_screen.gd` (GDScript scene script)

---

*Generated from project plan at `C:\Users\Andrew\.opencode\plan\game-project-plan.md`*
