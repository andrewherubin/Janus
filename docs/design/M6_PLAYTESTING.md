# M6 Playtesting - Design Only

**Status:** Not implemented (design target)
**Date:** 2026-12-24

M6 local playtesting is **not implemented**. The repository contains no Godot
project file, scenes, autoloads, GDScript UI, or local co-op runtime.

## What Exists Instead

- Deterministic pure-Python rules and integration tests:
  - `game/tests/integration/core/test_paper_loop.py`
  - `game/tests/integration/core/test_combat_vertical_slice.py`
  - `game/tests/integration/core/test_ui_integration.py`
- In-process multiplayer session scenario harness:
  - `game/tests/harness/test_multiplayer.py`
  - `python game/tests/harness/test_multiplayer.py`

## Planned M6 Scope (Not Present)

- Real Godot project opening in Godot 4.8-stable
- Scene hierarchy: MainMenu -> Armory -> Mission -> Results
- Autoloads for Log, SaveStore, SessionManager, LocalMultiplayer
- Local co-op input/slot handling and FPS controller
- Content validation at game startup
- Performance overlay and debug console (F5/F3)
- Godot-side end-to-end tests

When any of these are implemented, add real files and tests, verify with Godot
4.8, and update `docs/context/CURRENT_STATE.md` and `docs/context/CHANGE_MAP.md`.
Do not mark M6 complete until then.
