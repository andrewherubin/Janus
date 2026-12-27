# Armory Screen

**Status:** Design target (historical M3 notes); Godot screen implemented in `game/src/ui/armory.gd` with `UITheme`/`MercenaryModelPreview` and tests (`tests/unit/ui_screens_revamp_test.gd`, `mercenary_ui_test.gd`, `contract_mission_binding_test.gd`). Equipment/inventory selection described below is still a planned gap (V1-063); see `docs/context/CURRENT_STATE.md`.

> The bullets below are the original design target. Current implemented
> behavior is documented in `docs/context/CURRENT_STATE.md`; do not treat
> planned equipment selection as implemented.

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
