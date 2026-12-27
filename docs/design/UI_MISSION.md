# Mission Screen

**Status:** Design target (historical M3 notes); Godot mission implemented in `game/src/ui/mission.gd` + `mission_hud.gd` with `MissionRules`/`MissionLayout`/`BattlefieldRuntime` and tests (`tests/unit/mission_*.gd`, `map_*.gd`, ENet mission smoke). Known gaps (safe insertion/phase state machine, extraction sequence, objective variety, advanced AI, audio) are tracked in `docs/V1_BACKLOG.md` and `docs/KNOWN_ISSUES.md`.

> The bullets below are the original design target, not a list of all current
> code.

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
