# Mission Screen

**Status:** Design only - NOT implemented (Godot UI pending, M3)

> No Godot scenes or GDScript UI exist. The notes below are a design target,
> not current code. Mission rules are implemented in `game/src/core/missions.py`.

## Planned Scope

- FPS gameplay scene, objective tracker, squad health/status HUD
- Extraction zone/trigger and results overlay
- Compose `MissionManager` objectives/extraction and combat rules
- Show per-merc outcomes (extracted/dead/downed) and rewards

## Implemented Backing Logic

- `MissionManager`, `determine_end_state` in `game/src/core/missions.py`
- Combat rules in `game/src/core/combat.py`
- Tests: `game/tests/unit/core/test_contracts_missions.py`,
  `game/tests/integration/core/test_combat_vertical_slice.py`
