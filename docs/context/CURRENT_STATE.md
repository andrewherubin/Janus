# Current State - Janus

**Last updated:** 2026-12-24
**Status:** Implemented pure-Python rules core and test/tooling baseline.
Godot client/UI/ENet layer is not implemented.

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
| Content loaders + validation for eras/weapons/enemies | `game/src/content/loaders.py`, `game/data/*.json` | `game/tests/integration/core/test_combat_vertical_slice.py`, `game/tests/integration/content/test_loaders_validation.py`, `tools/validate_content.py` |
| Local save system: atomic write, backups, schema/corruption errors, journal read/write, backup recovery | `game/src/platform_services/save.py` | `game/tests/integration/platform_services/test_save_service.py`, `game/tests/integration/core/test_paper_loop.py`, `test_ui_integration.py` |
| Structured logging helper (JSONL file output, thresholds, level shortcuts) | `game/src/platform_services/logging.py` | `game/tests/unit/platform_services/test_logging.py` |
| Deterministic multiplayer scenario harness (in-process state machine; no sockets/Godot) | `game/tests/harness/test_multiplayer.py` | 5 passing scenarios |
| Repo guardrails, content validator, dev CLI | `tools/check_architecture.py`, `tools/validate_content.py`, `tools/dev.py` | `game/tests/unit/tools/test_repo_guardrails.py` |
| Coverage gate: branch coverage over `game/src` >= 95% enforced locally and in CI | `.coveragerc`, `tools/dev.py coverage`, `.github/workflows/ci.yml` (`coverage` job) | Current baseline ~99.6% branch coverage |
| Static host page for the public site (GitHub Pages) | `site/index.html`, `.github/workflows/pages.yml` | Manual/visual check of the published page |
| Windows setup bootstrapper (.exe) that downloads latest source and runs install | `tools/installer/Installer.cs`, `site/Janus-Setup.exe`, `install.ps1` | Manual smoke (compile/run); install script used by bootstrapper |

## Not Implemented (Planned)

- Godot project file, scenes, autoloads, GDScript UI screens (`game/src/ui/`)
- FPS controller, enemy AI nodes, rendering/collision, world (`game/world/`)
- Real ENet transport/sockets, multi-process client harness, reconnect state sync
- Runtime flags parser, debug overlay, settings UI
- JSON Schema files under `game/schemas/` (loaders currently validate inline)
- Godot-side test framework integration (gdUnit4 is deferred)
- GDScript/Godot coverage tooling (deferred until real Godot code exists)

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
