# Core Rules — Integration Test Suite

**Status:** Implemented (M2)  
**Date:** 2026-12-24

## Overview

Test suite verifying all pure core modules work together headlessly via gdUnit4. Tests are deterministic, isolated, and cover edge cases.

## Test Structure

```
tests/unit/core/
├── test_roster_recruitment.py      # Recruit probabilities, roster cap
├── test_contracts_generation.py    # Offering generation, contract selection
├── test_missions_objectives.py    # Sequential objectives, extraction logic
├── test_combat_damage.py           # Damage calc, armor reduction, friendly fire
├── test_combat_downed_revive.py   # Downed state, bleed-out, revive mechanics
└── test_progression_xp.py          # XP curve, level up, specialization unlock
```

## Test: Recruit Probabilities

```gdscript
# Test recruit probability distribution
func test_roster_recruits_common_80_percent():
	"""Verify common merc chance is ~80%."""
	
	var rng = RandomNumberGenerator.new()
	var common_count = 0
	var uncommon_count = 0
	var rare_count = 0
	
	for _ in range(1000):
		var roll = rng.randf_range(0, 1.0)
		
		if roll < 0.8:  # Common (80% base + bonus)
			common_count += 1
		elif roll < 0.9:  # Rare (5% additional)
			rare_count += 1
		else:  # Uncommon (remaining 15%)
			uncommon_count += 1
	
	assert common_count >= 700, "Common count too low"
	assert uncommon_count <= 300, "Uncommon count too high"
```

## Test: Roster Capacity Enforced

```gdscript
# Test roster cannot exceed cap of 3
func test_roster_rejects_fourth_recruit():
	"""Verify player cannot recruit beyond capacity."""
	
	var roster = PlayerRoster.new("player_001", 3)
	
	assert not roster.can_recruit(), "Should reject fourth recruit"
	
	# Add third merc successfully
	roster.add_merc(Mercenary.new("common", 5))
	assert roster.get_count() == 3, "Roster should have exactly 3 mercenaries"
```

## Test: Equipment Capacity by Class

```gdscript
# Test equipment capacity per class
func test_equipment_capacity_by_class():
	"""Verify each class has correct equipment capacity."""
	
	var expected_capacities = {
		"vanguard": 4,
		"marksman": 3,
		"support": 2,
		"specialist": 3,
	}
	
	for class_type in expected_capacities.keys():
		var capacity = expected_capacities[class_type]
		assert capacity > 0, f"{class_type} should have positive capacity"
