# Current State - Janus

**Last updated:** 2026-12-24
**Status:** Implemented pure-Python rules core and test/tooling baseline.
Godot bootstrap menu loop (project/scenes/UI/rules/save) exists; FPS gameplay and real ENet networking are not implemented.

This file is the single source of truth for what is implemented. Do not claim
anything beyond this list without adding code and passing tests.

## Implemented and Tested

| Area | Location | Evidence / notes |
|------|----------|------------------|
| Roster, recruitment probabilities (1/15 rare baseline), class capacities, roster cap 3 | `game/src/core/roster.py` | `game/tests/unit/core/test_roster_recruitment.py` |
| Combat rules: damage range, 25% armor reduction per point (min 1), friendly-fire disabled, downed <25%, bleed-out, support-only revive | `game/src/core/combat.py` | `game/tests/unit/core/test_combat_damage.py` |
| Contracts: 2-3 hidden options, reward multiplier scaling/cap, deployment state machine | `game/src/core/contracts.py` | `game/tests/unit/core/test_contracts_missions.py` |
| Missions: sequential objectives, extraction gating, end-state classification | `game/src/core/missions.py` | `game/tests/unit/core/test_contracts_missions.py` |
| Progression: 1.5x XP curve, level-ups, specialization unlock thresholds | `game/src/core/progression.py` | `game/tests/unit/core/test_progression_xp.py` |
| Host-authoritative session rules: protocol/app/content handshake, lock-in gating, max 1 host + 6 clients, late-join rejection, host-loss ending, client-disconnect freeze | `game/src/net/transport.py` | `game/tests/unit/core/test_net_session.py`, harness scenarios |
| App screen flow: Hub -> Armory -> Mission -> Results -> Hub | `game/src/app/main.py` | `game/tests/integration/core/test_ui_integration.py` |
| Content loaders + validation for eras/weapons/enemies/missions | `game/src/content/loaders.py`, `game/data/*.json` | `game/tests/integration/core/test_combat_vertical_slice.py`, `game/tests/integration/content/test_loaders_validation.py`, `tools/validate_content.py` |
| Local save system: atomic write, backups, schema/corruption errors, journal read/write, backup recovery | `game/src/platform_services/save.py` | `game/tests/integration/platform_services/test_save_service.py`, `game/tests/integration/core/test_paper_loop.py`, `test_ui_integration.py` |
| Structured logging helper (JSONL file output, thresholds, level shortcuts) | `game/src/platform_services/logging.py` | `game/tests/unit/platform_services/test_logging.py` |
| Deterministic multiplayer scenario harness (in-process state machine; no sockets/Godot) | `game/tests/harness/test_multiplayer.py` | 5 passing scenarios |
| Repo guardrails, content validator, dev CLI | `tools/check_architecture.py`, `tools/validate_content.py`, `tools/dev.py` | `game/tests/unit/tools/test_repo_guardrails.py` |
| Coverage gate: branch coverage over `game/src` >= 95% enforced locally and in CI | `.coveragerc`, `tools/dev.py coverage`, `.github/workflows/ci.yml` (`coverage` job) | Current baseline ~99.6% branch coverage |
| Static host page for the public site (GitHub Pages) | `site/index.html`, `.github/workflows/pages.yml` | Manual/visual check of the published page |
| Windows setup bootstrapper (.exe) that downloads latest source and runs install | `tools/installer/Installer.cs`, `site/Janus-Setup.exe`, `install.ps1` | Manual smoke (compile/run); install script used by bootstrapper |
| Godot bootstrap project + menu-loop UI (Hub/Armory/Mission/Results) and 3D mission skeleton (WASD/mouse-look, shoot/raycast, ammo/reload, content-driven enemies/armor, objective interaction, extraction) | `project.godot`, `game/src/ui/*.tscn`, `game/src/ui/*.gd`, `game/src/app/game_state.gd`, `game/src/app/content_service.gd` | `tests/unit/bootstrap_smoke_test.gd` (GDScript test exists; not run in Python CI) |
| GDScript rules/data classes (parallel port of core concepts for Godot runtime) | `game/src/rules/*.gd` | `tests/unit/*_rules_test.gd` (GDScript tests exist; not run in Python CI) |
| Godot local save/load for menu-loop profile/roster (schema v2-compatible JSON, user://) | `game/src/app/save_service.gd`, `game/src/app/game_state.gd` | `tests/unit/save_service_test.gd` (GDScript test exists; not run in Python CI) |
| Godot armory loadout selection + content weapon lookup (local JSON) | `game/src/ui/armory.gd`, `game/src/app/content_service.gd` | `tests/unit/content_service_test.gd` (GDScript test exists; not run in Python CI) |
| Godot mission content wiring (missions.json -> era mission pick + enemy spawn IDs) | `game/src/app/content_service.gd`, `game/src/ui/mission.gd`, `game/data/missions.json` | `tests/unit/content_service_test.gd` (GDScript test exists; not run in Python CI) |
| Godot ENet lobby/session skeleton (host/join/lock-in/start signaling, mission handoff with contract metadata, basic player position sync, host-authoritative objective/extract/enemy-damage/fail-result/abort + player HP/damage/downed-dead/revive RPCs, enemy/objective/player-state snapshot sync, mission-end lobby reset) | `game/src/net/session_net.gd`, `game/src/ui/lobby.tscn`, `game/src/ui/lobby.gd`, `game/src/ui/mission.gd`, `project.godot`, `game/src/app/net_smoke_driver.gd`, `tools/dev.py` | Automated headless connect/start + mission-flow smoke (`net-smoke --auto`, `--mode mission`) in CI + manual smoke checklist; full gameplay replication still partial |
| Godot contract reveal/deploy gating + local journal entries (menu loop) | `game/src/ui/armory.gd`, `game/src/app/game_state.gd`, `game/src/app/save_service.gd` | Manual smoke / GDScript tests pending CI wiring (no Python CI coverage) |
| Godot permadeath roster pruning + mission failure resolution/results messaging | `game/src/app/game_state.gd`, `game/src/ui/mission.gd`, `game/src/ui/results.gd`, `game/src/ui/hub.gd`, `game/src/ui/armory.gd` | Manual smoke / GDScript tests pending CI wiring (no Python CI coverage) |

## Not Implemented (Planned)

- FPS controller, enemy AI nodes, rendering/collision, playable 3D mission world (`game/world/` not present)
- Full real ENet gameplay replication/state sync, multi-process client harness, reconnect state sync (lobby + basic mission handoff/position sync skeleton exists)
- Runtime flags parser, debug overlay, settings UI
- JSON Schema files under `game/schemas/` (loaders currently validate inline)
- Godot-side CI test execution / gdUnit4 integration (GDScript tests exist but are not wired into CI)
- GDScript/Godot coverage tooling (deferred until Godot CI is stable)

## Verification Baseline

All commands below currently pass locally and in CI:

```bash
python tools/dev.py verify
python tools/dev.py test
python tools/dev.py coverage
python game/tests/harness/test_multiplayer.py
```

GitHub Actions workflow `CI` (static, unit-integration, coverage,
multiplayer deterministic harness scenarios 01-05, and required aggregate
`ci-required`) uses only Python, pytest, and coverage.py.

## Known Constraints

- Core logic is Python for deterministic headless testing; Godot/GDScript
  implementation is a future layer and must not be faked with Markdown files.
- Save data lives under `JANUS_SAVE_DIR` or `~/.janus`; no cloud/telemetry.
- Zero recurring operating cost remains a hard requirement.
