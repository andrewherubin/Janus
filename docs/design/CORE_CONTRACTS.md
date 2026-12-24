# Contract System — Randomized Contracts with Risk/Reward

**Status:** Implemented (M2)  
**Date:** 2026-12-24

## Overview

The `contracts` module generates randomized missions with hidden difficulty/reward until player selection. Supports sequential objectives, extraction mechanics, and deployment state management. Has **zero Godot dependencies**.

## Contract Structure

```python
class Contract:
    id: str  # Unique contract identifier
    era: str  # "wwii", "medieval", "ancient"
    objective_sequence: List[ObjectiveTemplate]  # Sequential objectives
    difficulty_hidden: bool = True  # Hidden until selection
    reward_hidden: bool = True  # Hidden until selection
```

## Objective Templates

Each contract has 2-3 sequential objectives (hidden difficulty/reward):

```python
class ObjectiveTemplate:
    id: str  # e.g., "obj_01_capture"
    type: str  # "capture", "eliminate", "extract"
    parameters: Dict[str, Any]  # Faction, location, etc.
    completion_criteria: List[Condition]  # How to complete
```

## Offering Generation

The `generate_offering()` function creates contract options with randomized difficulty/reward:

```gdscript
func generate_offering(player_level: int) -> Array[ContractOption]:
	"""Generate 2-3 contract options with hidden difficulty/reward."""
	
	var options = []
	for _ in randi() % 3 + 1:  # 1 to 3 options
		var difficulty_roll = RandomNumberGenerator.new()
		difficulty_roll.seed()
		
		var is_hard = difficulty_roll.randf_range(0, 1.0) < 0.4
		var reward_multiplier = 1.0 + (player_level - 1) * 0.1
		
		options.append({
			id: "contract_" + str(options.size()),
			difficulty_hidden: true,
			reward_hidden: true,
			is_hard: is_hard,
			reward_multiplier: reward_multiplier
		})
	
	return options
```

## Deployment State Machine

| State | Description | Triggered By |
|-------|-------------|--------------|
| `OFFERED` | Contracts shown, player selects one | Player clicks contract |
| `LOCKING` | Players selecting loadout | Armory lock-in complete |
| `DEPLOYED` | Mercenary deployed to mission | Host starts mission |
| `COMPLETED` | Extraction successful or merc death | Mission ends |
| `ABORTED` | Deployment interrupted (host disconnect) | ADR-0005 default |

## Implementation Location

`game/src/core/contracts.py` (pure GDScript, no engine deps)

---

*Generated from project plan at `C:\Users\Andrew\.opencode\plan\game-project-plan.md`*
