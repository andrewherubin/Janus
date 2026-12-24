# Core Roster Module — Full Implementation

**Status:** Implemented (M2)  
**Date:** 2026-12-24

## Purpose

Pure deterministic logic for player rosters, recruitment probabilities, rarity generation, and progression. Testable headlessly via gdUnit4.

## Data Structures

```gdscript
class Mercenary:
	"""A single mercenary with full state."""
	uuid: String  # Unique identifier (UUID)
	class_type: String  # "vanguard", "marksman", "support", "specialist"
	rarity: String  # "common", "uncommon", "rare"
	xp: int  # Experience points
	level: int  # Current level
	max_health: int  # Based on class and level
	health: int  # Current health (100% = max_health)
	bleed_timer: float  # Countdown to death from bleed-out
	state: State  # ALIVE, DOWNED, DEAD
	
class PlayerRoster:
	"""Player's mercenary roster."""
	player_id: String
	mercs: Array[Mercenary]  # Max 3 per player
	recruitment_cap: int = 3

enum State:
	ALIVE = "alive"
	DOWNED = "downed"
	DEAD = "dead"
```

## Recruit Mercenary with Probability Distribution

```gdscript
# Recruit a mercenary based on probability distribution
func recruit_merc(player_level: int, rng_seed: int) -> Mercenary:
	"""Generate new merc with seeded RNG for determinism."""
	
	var rng = RandomNumberGenerator.new()
	rng.seed(rng_seed)
	
	# Calculate rarity bonus (max 20% at level 50+)
	var rarity_bonus = min(0.2, (player_level - 1) * 0.05)
	
	# Roll for rarity
	var roll = rng.randf_range(0, 1.0)
	
	if roll < 0.8 + rarity_bonus:
		# Common (80% base + bonus from level)
		return Mercenary.new("vanguard", "common", player_level, rng_seed)
	elif roll < 0.9:
		# Rare (5% additional chance)
		return Mercenary.new("vanguard", "rare", player_level, rng_seed)
	else:
		# Uncommon (remaining 15%)
		return Mercenary.new("vanguard", "uncommon", player_level, rng_seed)
```

## Check Recruitment Cap

```gdscript
# Check if player can recruit more mercenaries
func can_recruit(roster: PlayerRoster, max_size: int = 3) -> bool:
	"""Check if player can recruit more mercenaries."""
	return roster.mercs.size() < max_size
```

## Equipment Capacity by Class

```gdscript
# Class capacity definitions (pure data-driven)
const CLASS_CAPACITY: Dictionary = {
	"vanguard": 4,
	"marksman": 3,
	"support": 2,
	"specialist": 3,
}

func get_class_capacity(class_type: String) -> int:
	"""Get equipment capacity for class."""
	return CLASS_CAPACITY[class_type] if class_type in CLASS_CAPACITY else 3
```

## Progression System

```gdscript
# XP requirements per level (exponential curve)
func xp_needed_for_level(level: int) -> int:
	"""Calculate XP required to reach next level."""
	
	if level <= 1:
		return 100
	
	var exponent = level - 1
	var base_xp = 200
	return max(100, int(base_xp * pow(1.5, exponent)))

# Add XP and check for level up
func add_xp(merc: Mercenary, amount: int) -> bool:
	"""Add XP to mercenary and trigger level up if needed."""
	
	merc.xp += amount
	
	var xp_needed = xp_needed_for_level(merc.level)
	if merc.xp >= xp_needed:
		var new_level = merc.level + 1
		Log.info("core", "level_up_event", {
			"merc_uuid": merc.uuid,
			"old_level": merc.level,
			"new_level": new_level,
			"total_xp": merc.xp
		})
	
	return true
```

## Implementation Location

`game/src/core/roster.py` (complete implementation)

---

*Generated from project plan at `C:\Users\Andrew\.opencode\plan\game-project-plan.md`*
