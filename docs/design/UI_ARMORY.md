# Armory Screen

**Status:** Design only - NOT implemented (Godot UI pending, M3)

> No Godot scenes or GDScript UI exist. The notes below are a design target,
> not current code. Core roster/contract logic backing it is implemented in
> `game/src/core/roster.py` and `game/src/core/contracts.py`.

## Planned Scope

- Display player roster (max 3 mercenaries) with class, rarity, level
- Equipment selection respecting class capacities (4/3/2/3) with feedback
- Contract board showing 2-3 options with hidden difficulty/reward until choice
- Lock-in control; host enforces all-player lock-in before mission start
- Compose `PlayerRoster`, `ClassCapacity`, `generate_offering`, and
  `DeploymentManager` from the pure-Python core

## Implemented Backing Logic

- `Mercenary.equip`, `ClassCapacity`, `PlayerRoster` in `core/roster.py`
- `generate_offering`, `DeploymentManager` in `core/contracts.py`
- Tests: `game/tests/unit/core/test_roster_recruitment.py`,
  `game/tests/unit/core/test_contracts_missions.py`
