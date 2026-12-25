# Change Map - Implemented Coverage

**Last updated:** 2026-12-24

Use this map to find where a feature lives and which tests must be updated when
changing it. Status must match `docs/context/CURRENT_STATE.md`.

## Core Rules (Implemented, Python)

| Feature | Source | Primary tests |
|---------|--------|---------------|
| Roster cap (3), class capacities (4/3/2/3), recruit rarity (1/15 rare, 80% common, level bonus) | `game/src/core/roster.py` | `game/tests/unit/core/test_roster_recruitment.py` |
| Damage ranges, armor reduction (25%/point, min 1), friendly-fire invariant, downed <25%, bleed-out, support revive | `game/src/core/combat.py` | `game/tests/unit/core/test_combat_damage.py` |
| Contract offering (2-3 options, hidden fields), reward multiplier (+10%/level, cap 1.5x), deployment lifecycle | `game/src/core/contracts.py` | `game/tests/unit/core/test_contracts_missions.py` |
| Mission objectives in sequence, extraction requires all objectives, end states, unresolved = aborted | `game/src/core/missions.py` | `game/tests/unit/core/test_contracts_missions.py` |
| XP curve (100 * 1.5^(level-1)), total XP, multi-level ups, specialization thresholds | `game/src/core/progression.py` | `game/tests/unit/core/test_progression_xp.py` |
| Session handshake versions, lock-in gating, 1 host + 6 clients max, late-join reject, host-loss end, disconnect freeze | `game/src/net/transport.py` | `game/tests/unit/core/test_net_session.py` |
| Screen state machine Hub/Armory/Mission/Results | `game/src/app/main.py` | `game/tests/integration/core/test_ui_integration.py` |

## Content and Platform (Implemented, Python)

| Feature | Source/data | Primary tests |
|---------|-------------|---------------|
| Eras (3), weapons (5), enemies (5), missions (2) loading + validation, strict validation errors, missing/corrupt file errors | `game/data/*.json`, `game/src/content/loaders.py` | `game/tests/integration/core/test_combat_vertical_slice.py`, `game/tests/integration/content/test_loaders_validation.py`, `tools/validate_content.py` |
| Save schema v2, atomic save, changed-save backup, corruption/schema errors, journal helpers, backup recovery | `game/src/platform_services/save.py` | `game/tests/integration/platform_services/test_save_service.py`, `game/tests/integration/core/test_paper_loop.py`, `game/tests/integration/core/test_ui_integration.py` |
| JSONL logging helper (levels, threshold filtering, JSONL output) | `game/src/platform_services/logging.py` | `game/tests/unit/platform_services/test_logging.py` |

## Harness and Tooling (Implemented)

| Feature | Source | Primary tests |
|---------|--------|---------------|
| Deterministic multiplayer scenarios (`test_01`..`test_05`) | `game/tests/harness/test_multiplayer.py` | harness CLI and pytest collection; CI multiplayer job runs all 5 |
| Repository guardrails (no Markdown-as-code, no stubs, layer imports, required context/config files, valid JSON) | `tools/check_architecture.py` | `game/tests/unit/tools/test_repo_guardrails.py` |
| Content validation CLI | `tools/validate_content.py` | guardrail tests + verification |
| Coverage gate (branch coverage over `game/src`, `fail_under=95`) | `.coveragerc`, `tools/dev.py coverage` | `coverage` CI job, guardrail config test |
| Dev CLI (`verify`, `test [paths]`, `coverage`, `godot-test`, `multi`/`test-multiplayer`) | `tools/dev.py` | manual/CI invocation |
| Windows setup bootstrapper (.exe) that downloads repo and runs install | `tools/installer/Installer.cs`, `site/Janus-Setup.exe`, `install.ps1` | Manual smoke (compile/run); install script used by bootstrapper |
| Static host page deployment (GitHub Pages; `site/` + `pages.yml` workflow) | `site/index.html`, `.github/workflows/pages.yml` | Manual/visual check of the published page |

## Godot Bootstrap Slice (Implemented / Partial)

| Feature | Source | Primary tests |
|---------|--------|---------------|
| Godot project/bootstrap scenes and menu loop (Hub/Armory/Mission/Results) + 3D mission skeleton (WASD/mouse-look, shoot/raycast, ammo/reload, content-driven enemies/armor, objective interaction, extraction) | `project.godot`, `game/src/ui/*.tscn`, `game/src/ui/*.gd`, `game/src/app/game_state.gd`, `game/src/app/content_service.gd` | `tests/unit/bootstrap_smoke_test.gd` (GDScript; requires Godot runtime) |
| GDScript rules/data classes (parallel port) | `game/src/rules/*.gd` | `tests/unit/*_rules_test.gd`, `tests/unit/bootstrap_smoke_test.gd` |
| Godot local save/load (user:// profile, schema v2-compatible) | `game/src/app/save_service.gd`, `game/src/app/game_state.gd`, `game/src/rules/mercenary_data.gd` | `tests/unit/save_service_test.gd` (GDScript; requires Godot runtime) |
| Godot armory loadout selection + content weapon lookup (local JSON) | `game/src/ui/armory.gd`, `game/src/app/content_service.gd` | `tests/unit/content_service_test.gd` (GDScript; requires Godot runtime) |
| Godot mission content wiring (missions.json -> era mission pick + enemy spawn IDs) | `game/src/app/content_service.gd`, `game/src/ui/mission.gd`, `game/data/missions.json` | `tests/unit/content_service_test.gd` (GDScript; requires Godot runtime), Python content loader tests |
| Godot ENet lobby/session skeleton (host/join/lock-in/start signaling, mission handoff with contract metadata, basic position sync, host-authoritative objective/extract/enemy-damage/fail-result/abort + player HP/damage/downed-dead/revive RPCs, enemy/objective/player-state snapshot sync, mission-end lobby reset) | `game/src/net/session_net.gd`, `game/src/ui/lobby.tscn`, `game/src/ui/lobby.gd`, `game/src/ui/mission.gd`, `project.godot`, `game/src/app/net_smoke_driver.gd`, `tools/dev.py` | Automated headless connect/start smoke (`net-smoke --auto`) in CI + manual smoke checklist; full gameplay replication still partial |
| Godot contract reveal/deploy gating + local journal entries (menu loop) | `game/src/ui/armory.gd`, `game/src/app/game_state.gd`, `game/src/app/save_service.gd` | Existing Python save/contract tests; GDScript journal/runtime tests not yet added |
| Godot permadeath roster pruning + mission failure resolution/results messaging | `game/src/app/game_state.gd`, `game/src/ui/mission.gd`, `game/src/ui/results.gd`, `game/src/ui/hub.gd`, `game/src/ui/armory.gd` | Existing Python combat/roster/save tests; GDScript runtime tests pending CI wiring |

## Planned / Not Implemented

- FPS controller, enemy AI nodes, rendering/collision, playable 3D mission world
- Full real ENet gameplay replication/state sync and multi-process harness (lobby skeleton exists)
- Runtime flags, debug overlay, JSON Schema files
- GDScript/Godot coverage tooling and CI Godot test execution

When any planned item is implemented, update this table and
`docs/context/CURRENT_STATE.md` in the same PR.
