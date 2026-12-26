# `game/` - Current Contents

This directory holds the Godot 4.8 game client sources/assets plus the
pure-Python rules core, content loaders, platform services, and tests. The
Godot project root is the repository root (`../project.godot`).

## Godot client

- `src/ui/` - scenes/scripts for Boot, Hub, Armory, Lobby, Mission, Results, Settings
- `src/app/` - runtime services (`game_state.gd`, `content_service.gd`, `save_service.gd`, `net_smoke_driver.gd`)
- `src/rules/` - GDScript data/rules classes for runtime use
- `src/net/session_net.gd` - real ENet LAN host/join/lock-in/mission session wrapper
- `assets/models/` - 32 generated OBJ + MTL 3D models (weapons, view weapons, soldiers, props)
- `assets/logo.svg`, `assets/janus.ico` - UI logo and Windows icon
- `data/` - validated JSON content (`eras.json`, `weapons.json`, `enemies.json`, `maps.json`, `missions.json`)

The main scene is `res://game/src/ui/boot.tscn`. Godot imports resources with
`godot --headless --path . --import --quit`; generated `.import`/`.uid` files
are intentionally ignored and recreated locally/CI.

## Python core and tests

- `src/core/` - pure deterministic rules (roster, combat, contracts, missions, progression)
- `src/content/` - JSON content loaders/validation
- `src/platform_services/` - local save system and JSONL logging
- `src/net/transport.py` - pure-Python host-authoritative session state model
- `src/app/main.py` - pure-Python screen flow state machine
- `tests/` - pytest suites plus the deterministic multiplayer harness

Do not add stub scenes/scripts or placeholder Markdown files with code/data
extensions. Update `docs/context/CURRENT_STATE.md` and
`docs/context/CHANGE_MAP.md` when implementation status or structure changes.
