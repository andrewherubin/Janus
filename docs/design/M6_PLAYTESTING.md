# M6 Playtesting - Historical Design Notes

**Status:** Historical design target (superseded for current playtesting instructions by `docs/PLAYTEST.md`, `docs/context/CURRENT_STATE.md`, and `docs/V1_BACKLOG.md`)
**Date:** 2026-12-24

The original M6 design below predates the runnable Godot client. Current
status: the Godot 4.8 project, Boot/Hub/Armory/Lobby/Mission/Results/Settings
scenes, autoloads, local saves, 3D mission loop, and real ENet LAN session
flow are implemented as documented in `docs/context/CURRENT_STATE.md`; manual
playtest steps and checklists live in `docs/PLAYTEST.md`. Deterministic Python
rules/tests/harness remain in place.

## What Existed at the Time (Historical)

- Deterministic pure-Python rules and integration tests:
  - `game/tests/integration/core/test_paper_loop.py`
  - `game/tests/integration/core/test_combat_vertical_slice.py`
  - `game/tests/integration/core/test_ui_integration.py`
- In-process multiplayer session scenario harness:
  - `game/tests/harness/test_multiplayer.py`
  - `python game/tests/harness/test_multiplayer.py`

## Original Planned M6 Scope (Now Implemented/Partial Elsewhere)

The original bullets (Godot project opening, scene hierarchy, autoloads,
co-op/input/FPS controller, content validation) are now implemented or
partially implemented as tracked in `docs/context/CURRENT_STATE.md` and
`docs/V1_BACKLOG.md`; this document is retained for historical context.
- Performance overlay and debug console (F5/F3)
- Godot-side end-to-end tests

When any of these are implemented, add real files and tests, verify with Godot
4.8, and update `docs/context/CURRENT_STATE.md` and `docs/context/CHANGE_MAP.md`.
Do not mark M6 complete until then.
