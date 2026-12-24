# Hub Screen

**Status:** Design only - NOT implemented (Godot UI pending, M3)

> No Godot scenes or GDScript UI exist. The notes below are a design target,
> not current code. Screen flow logic implemented in `game/src/app/main.py`.

## Planned Scope

- Main menu: play/armory navigation, options, quit
- Load local profile and display roster summary
- Navigate Hub -> Armory -> Mission -> Results -> Hub via `AppFlow`
- No accounts, cloud saves, telemetry, or paid services

## Implemented Backing Logic

- `AppFlow`, `Screen` in `game/src/app/main.py`
- Local save load/save via `platform_services.save`
- Tests: `game/tests/integration/core/test_ui_integration.py`
