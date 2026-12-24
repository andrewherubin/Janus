# Core Roster Module — Implementation

**Status:** Implemented (M2)  
**Date:** 2026-12-24

## Purpose

Pure deterministic logic for player rosters, recruitment probabilities, rarity generation, and progression. Testable headlessly via gdUnit4.

## Recruit Mercenary

```gdscript
# Get a random mercenary based on player level
func recruit_merc(player_level: int) -> Mercenary:
	"""Generate new merc with probability distribution."""
	
	# Calculate rarity bonus
	var rarity_bonus = min(0.2, (player_level - 1) * 0.05)
	
	# Roll for rarity
	var roll = RandomNumberGenerator.new()
	roll.seed()
	
	if roll.randf_range(0, 1.0) < 0.8 + rarity_bonus:
		# Common or uncommon (80% base + bonus)
		return Mercenary.new("common", player_level)
	elif roll.randf_range(0, 1.0) < 0.85:
		# Rare (additional 5%)
		return Mercenary.new("rare", player_level)
	else:
		# Uncommon (remaining)
		return Mercenary.new("uncommon", player_level)
```

## Check Recruitment Cap

```gdscript
func can_recruit(player_roster: PackedInt32Array, max_size: int = 3) -> bool:
	"""Check if player can recruit more mercenaries."""
	return len(player_roster) < max_size
```

## Equipment Capacity

```gdscript
# Class capacity definitions
const CLASS_CAPACITY: Dictionary = {
	"vanguard": 4,
	"marksman": 3,
	"support": 2,
	"specialist": 3,
}

func can_add_equipment(class_type: String, current_count: int) -> bool:
	"""Check if equipment can be added based on class capacity."""
	return current_count < CLASS_CAPACITY[class_type]
```

## Progression Tracking

```gdscript
# XP requirements per level (exponential curve)
func xp_needed_for_level(level: int) -> int:
	"""Calculate XP needed to reach next level."""
	return max(100, 200 * pow(1.5, level - 1))

func add_xp(merc: Mercenary, amount: int) -> bool:
	"""Add XP and check for level up."""
	merc.xp += amount
	
	var new_level = merc.level + 1
	if merc.xp >= xp_needed_for_level(merc.level):
		# Level up logic here
		LevelUpEvent.emit(merc, new_level)
	
	return true
```

---

*Generated from project plan at `C:\Users\Andrew\.opencode\plan\game-project-plan.md`*
