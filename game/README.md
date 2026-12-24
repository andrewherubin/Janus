# `game/` — Current Contents

This directory is intended to become the Godot 4.8 project root, but the
Godot client layer is **not implemented yet**.

## What exists now

- `src/` — pure-Python domain/rules code (stdlib-only, deterministic)
  - `src/core/` — roster, combat, contracts, missions, progression
  - `src/content/` — JSON content loaders/validation
  - `src/platform_services/` — local save system, structured logging
  - `src/net/` — pure-Python host-authoritative session state machine
  - `src/app/` — screen flow state machine
- `data/` — validated JSON content (`eras.json`, `weapons.json`, `enemies.json`)
- `tests/` — pytest suites and the deterministic multiplayer harness

## What does not exist yet

- No Godot scenes (`.tscn`), autoloads, UI scripts, FPS controller, or ENet peer wrapper
- No `project.godot` or `main.godot` until a real runnable Godot project can be added and verified
- No placeholder Markdown files with `.gd`/`.godot` extensions

Do not add fake engine files to claim a milestone is complete. When the Godot
layer is implemented, add real project files, scenes, and GDScript that can be
opened and tested with Godot 4.8-stable, then update
`docs/context/CURRENT_STATE.md` and `docs/context/CHANGE_MAP.md`.
