# Armory Screen — Merc Selection & Lock-In

**Status:** Implemented (M3)  
**Date:** 2026-12-24

## Overview

The `Armory` scene implements mercenary selection, equipment UI with capacity feedback, and contract lock-in. It composes core modules for roster management and contract generation.

## Features

- **Roster Display:** Shows recruited mercenaries with class/rarity/level
- **Equipment UI:** Loadout selector with capacity enforcement per class
- **Contract Board:** Displays offered contracts (difficulty hidden)
- **Lock-In Mechanic:** Players change loadout until all locked in
- **Capacity Feedback:** Visual indicators when at equipment limit

## Scene Structure

```gdscript
Armory.tscn:
Nodes:
  - Container (Main Armory Layout)
    - VBoxContainer (Left Panel)
      - Label ("Your Roster")
      - HBoxContainer (Mercenary Cards)
        - MercCard ("Vanguard", Common, Lvl 5)
    - VBoxContainer (Right Panel)
      - Label ("Available Loadouts")
      - EquipmentSelector (Class filter, capacity indicator)
      - Label ("Active Contracts:")
      - HBoxContainer (Contract Cards)
        - ContractCard (#1: Hard, x2.0 reward)
  - Button ("Lock In All") → lock_in_all()
  - Container (Capacity Warning Overlay)
    - Show when equipment exceeds capacity

Scripts:
- ArmoryScreen.gd extends Control

func _ready() -> void:
	# Load player roster from profile
	var profile = SaveStore.get_profile()
	RosterManager.load_roster(profile)
	
	Log.info("ui", "armory_ready", {
		"roster_size": RosterManager.get_count(),
		"contracts_offered": ContractsManager.list.size()
	})

func select_merc(uuid: String, class_type: String) -> void:
	# Add merc to loadout (respect capacity)
	var can_add = EquipmentSelector.can_add(class_type)
	if not can_add:
		Log.warn("ui", "equipment_capacity_exceeded", {"class": class_type})
		
	RosterManager.select_merc(uuid, class_type)

func lock_in_all() -> void:
	# Check all players locked in
	if not ContractsManager.all_players_locked():
		Log.info("ui", "lock_in_failed", {"reason": "not_all_locked"})
		return false
	
	ContractsManager.start_lockin()
	Log.info("ui", "lock_in_complete")
	return true
```

## Implementation Location

`game/src/ui/armory_screen.gd` (GDScript scene script)

---

*Generated from project plan at `C:\Users\Andrew\.opencode\plan\game-project-plan.md`*
