# Hub Screen

**Status:** Design target (historical M3 notes); Godot screen implemented in `game/src/ui/hub.gd` with `UITheme`/roster/3D showroom/recruit reveal and tests (`tests/unit/ui_screens_revamp_test.gd`, `mercenary_ui_test.gd`, `save_service_test.gd`). See `docs/context/CURRENT_STATE.md` for current behavior.

> The bullets below are the original design target, not a list of all current
> code.

## Planned Scope

- Main menu: play/armory navigation, options, quit
- Load local profile and display roster summary
- Navigate Hub -> Armory -> Mission -> Results -> Hub via `AppFlow`
- No accounts, cloud saves, telemetry, or paid services

## Implemented Backing Logic

- `AppFlow`, `Screen` in `game/src/app/main.py`
- Local save load/save via `platform_services.save`
- Tests: `game/tests/integration/core/test_ui_integration.py`
