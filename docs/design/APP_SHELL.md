# App Shell / Screen Flow

**Status:** Partially implemented - pure-Python screen state machine exists in
`game/src/app/main.py`; Godot screens/scenes pending

## Implemented

`Screen` enum: `HUB`, `ARMORY`, `MISSION`, `RESULTS`.

Allowed transitions (enforced by `AppFlow`):
- `HUB -> ARMORY`
- `ARMORY -> MISSION`
- `MISSION -> RESULTS`
- `RESULTS -> HUB`

Methods: `can_transition`, `transition`, `go_to_armory`, `start_mission`,
`finish_mission`, `return_to_hub`. `AppFlow` tracks `current` screen and
`history`; invalid transitions return `False` without changing state.

## Tests

`game/tests/integration/core/test_ui_integration.py` covers full cycle,
invalid transitions, and transition queries.

## Planned (Not Implemented)

- Godot scenes/controllers for Hub, Armory, Mission, Results
- Wiring save/profile, roster, contract, and mission operations into screens
- Event bus, HUD, input handling, autoloads
