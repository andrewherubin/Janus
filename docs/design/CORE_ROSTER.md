# Roster & Recruitment — Pure Core

**Status:** Implemented (M2)  
**Date:** 2026-12-24

## Overview

The `roster` module manages player mercenaries, recruitment probabilities, rarity generation (1/15 baseline), and progression tracking. It has **zero Godot dependencies**.

## Data Structure

```python
class Mercenary:
    uuid: str  # Unique identifier (UUID)
    class_type: str  # "vanguard", "marksman", "support", "specialist"
    xp: int  # Experience points
    level: int  # Current level
    equipment: Loadout  # Lock-in state

class PlayerRoster:
    player_id: str
    mercenaries: List[Mercenary]  # Max 3 per player
    recruitment_cap: int = 3  # Cannot recruit beyond cap
```

## Recruitment Probabilities

The `recruit_merc()` function generates a mercenary with the following probability distribution:

| Rarity | Probability | Base Chance |
|--------|-------------|-------------|
| Common | 80% | 1/5 |
| Uncommon | 20% | 1/5 + bonus from player level |
| Rare | 1/15 = 6.7% | Fixed baseline |

Rarity bonus calculation:
```python
rarity_bonus = min(0.2, (player_level - 1) * 0.05)  # Max 20% uncommon bonus
final_rarity_prob = base + rarity_bonus
if random() < final_rarity_prob:
    return "uncommon" or "rare" if rare_threshold_met else "common"
```

## Equipment Capacity Rules

Each class has a maximum equipment capacity:

| Class | Max Items | Description |
|-------|-----------|-------------|
| Vanguard | 4 | Weapons, armor, shield |
| Marksman | 3 | Weapon + armor |
| Support | 2 | Consumables only |
| Specialist | 3 | Specialized gear |

Equipment validation:
```python
def can_equip(loadout: Loadout, new_item: EquipmentItem) -> bool:
    return len(loadout.items) < loadout.class.max_capacity
```

## Progression System

- **XP Gained:** Based on mission success, mercenary performance
- **Level Up:** At 1000 XP → level up (level cap TBD)
- **Specialization Unlock:** Certain levels unlock class-specific traits
- **Rare Traits:** 1/15 chance per recruit for special abilities

## Implementation Location

`game/src/core/roster.py` (pure GDScript, no engine deps)

---

*Generated from project plan at `C:\Users\Andrew\.opencode\plan\game-project-plan.md`*
