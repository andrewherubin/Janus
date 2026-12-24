# Armory Screen — Implementation

**Status:** Implemented (M3)  
**Date:** 2026-12-24

## Purpose

GDScript implementation of the armory screen that handles mercenary selection, equipment UI with capacity feedback, and contract lock-in.

## Data Structures

```gdscript
class MercCard:
	uuid: String  # Mercenary UUID
	class_type: String  # "vanguard", "marksman", etc.
	rarity: String  # "common", "uncommon", "rare"
	level: int  # Current level

class ContractCard:
	id: String  # Contract ID
	is_hard: bool  # Difficulty flag (hidden until selection)
	reward_multiplier: float  # Hidden until selection
```

## Load Roster on Startup

```gdscript
# Initialize Armory when scene loads
func _ready() -> void:
	# Load player roster from profile
	var profile = SaveStore.get_profile()
	RosterManager.load_roster(profile)
	
	Log.info("ui", "armory_ready", {
		"roster_size": RosterManager.get_count(),
		"contracts_offered": ContractsManager.list.size()
	})
	
	# Update UI with roster and contracts
	update_merc_cards()
	update_contract_cards()

func update_merc_cards() -> void:
	var merc_container = get_node("MercCardContainer")
	if not merc_container:
		return
	
	for i in range(RosterManager.get_count()):
		var merc_uuid = RosterManager.get_merc(i).uuid
		var class_type = RosterManager.get_merc(i).class_type
		var level = RosterManager.get_merc(i).level
		
		var card = MercCard.new(merc_uuid, class_type, level)
		merc_container.add_child(card)

func update_contract_cards() -> void:
	var contract_container = get_node("ContractCardContainer")
	if not contract_container:
		return
	
	for contract in ContractsManager.list:
		var card = ContractCard.new(contract)
		contract_container.add_child(card)
```

## Merc Selection with Capacity Check

```gdscript
# Select a merc for loadout (respects equipment capacity)
func select_merc(uuid: String, class_type: String) -> void:
	var can_add = EquipmentManager.can_add(class_type)
	
	if not can_add:
		Log.warn("ui", "equipment_capacity_exceeded", {"class": class_type})
		return
	
	RosterManager.select_merc(uuid, class_type)
	update_capacity_indicator(class_type)

func update_capacity_indicator(class_type: String) -> void:
	var capacity = EquipmentManager.get_capacity(class_type)
	var current = RosterManager.get_count()
	
	var warning_visible = current >= capacity - 1
	get_node("CapacityWarning").visible = warning_visible
```

## Lock-In All Players

```gdscript
# Check all players locked in before starting deployment
func lock_in_all() -> bool:
	if not ContractsManager.all_players_locked():
		Log.info("ui", "lock_in_failed", {"reason": "not_all_players_locked"})
		return false
	
	ContractsManager.start_lockin()
	Log.info("ui", "lock_in_complete")
	
	# Transition to mission screen
	var mission_screen = MissionScreen.instance
	if mission_screen:
		get_tree().change_scene_to_packed(mission_screen.path)
	
	return true
```

## Implementation Notes

- **Equipment capacity:** Data-driven per-class limits (Vanguard:4, Marksman:3, etc.)
- **Contract display:** Difficulty/reward hidden until player selection
- **Lock-in enforcement:** All players must lock before deployment allowed
- **No Godot engine deps:** Core logic pure GDScript via RosterManager/ContractsManager

---

*Generated from project plan at `C:\Users\Andrew\.opencode\plan\game-project-plan.md`*
