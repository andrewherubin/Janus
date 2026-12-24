# Janus Project Structure

**Status:** Current (pure-Python core implemented; Godot client planned)
**Last updated:** 2026-12-24

## Directory Layout

```
AGENTS.md                       Canonical agent rules and merge gate
README.md, CONTRIBUTING.md      Setup and contribution policy
pytest.ini                      pytest config (pythonpath=game/src)
.coveragerc                     coverage.py config (branch coverage, fail_under=95)
tools/
  dev.py                        Dev CLI: verify, test [paths], coverage, multi
  check_architecture.py         Guardrails: layers, stubs, docs-as-code, config/context files
  validate_content.py           Validate game/data JSON via production loaders
  requirements.txt              Python dev/test dependencies (pytest, coverage)
game/
  README.md                     Current game-dir status (no Godot project yet)
  data/
    eras.json                   Eras, factions, environments, weapons
    weapons.json                Weapon stats
    enemies.json                Enemy archetypes
  src/
    core/                       Pure deterministic rules, stdlib only
      roster.py                 Roster, recruitment rarity, class capacity
      combat.py                 Damage, armor, downed/bleed-out, revive
      contracts.py              Offering generation, deployment lifecycle
      missions.py               Sequential objectives, extraction, end state
      progression.py            XP curve, level-up, specializations
    content/
      loaders.py                Load + validate JSON content
    platform_services/          Local platform I/O (never shadow stdlib "platform")
      save.py                   Atomic save, backups, errors, journal
      logging.py                Structured JSONL logging helper
    net/
      transport.py              In-process host-authoritative session model
    app/
      main.py                   Screen flow state machine
  tests/
    unit/core/                  Module-level tests
    unit/platform_services/     Logging service unit tests
    unit/tools/                 Tooling/guardrail tests
    integration/core/           Cross-module + filesystem tests
    integration/content/        Loader validation / failure-mode tests
    integration/platform_services/ Save persistence/backup/recovery tests
    harness/test_multiplayer.py Deterministic scenario CLI
    test_runner.py              Convenience runner for unit+integration
docs/
  ARCHITECTURE.md               This file
  context/                      Required agent context files
    AGENTS.md                   Environment/tooling details
    CURRENT_STATE.md            Implemented vs planned (source of truth)
    CHANGE_MAP.md               Feature -> source -> test map
    STATE_OWNERSHIP.md          State ownership + layer mapping
    INVARIANTS.md               Unbreakable game rules
    COMMANDS.md                 Exact local/CI commands
  design/                       Design specs and ADRs (some are design-only)
.github/
  workflows/ci.yml              static, unit-integration, coverage, multiplayer, ci-required
  workflows/multiplayer.yml     smoke (2 clients) + soak (6 clients)
  PULL_REQUEST_TEMPLATE.md      Merge checklist
```

## Layer Dependency Rules

Enforced by `tools/check_architecture.py` during `dev.py verify`:

| Layer | May import | Responsibility |
|-------|------------|----------------|
| `core` | stdlib, `core` | Pure deterministic game rules |
| `content` | stdlib only | Load/validate JSON content |
| `platform_services` | stdlib only | Local filesystem/logging I/O |
| `net` | stdlib, `core` | Host-authoritative session state (ENet wrapper pending) |
| `app` | stdlib + internal layers | Orchestration/state composition |

Additional enforced rules:
- No third-party imports in `game/src/` production code.
- Package names under `game/src/` must not shadow Python stdlib modules.
- No placeholder production functions/classes (`pass`/`...`/`NotImplementedError`).
- No Markdown artifacts in `.py`/`.gd` source.
- All `game/data/*.json` must parse as non-empty objects and validate via loaders.
- Required context files and config files (`.coveragerc`, `tools/requirements.txt`)
  must exist.
- Branch coverage over `game/src` must be >= 95%, enforced by `.coveragerc`
  (`fail_under = 95`) via `python tools/dev.py coverage` and the CI `coverage`
  job. Do not lower the threshold; add tests instead.

## Implemented vs Planned Runtime

- **Implemented:** Python modules listed above, tested via pytest and the
  deterministic in-process multiplayer harness, with branch coverage >= 95%
  enforced. CI runs on `ubuntu-24.04` without Godot.
- **Planned (not present):** Godot 4.8 project file/scenes, GDScript UI, FPS
  controller, enemy nodes, real ENet transport/sockets, runtime flags, debug
  overlay, JSON Schema files, Godot/GDScript coverage tooling.

## Design Principles

1. **Pure core:** rules are engine-independent and deterministic.
2. **Composition root:** `app` composes layers; `core` depends on nothing else.
3. **Determinism:** seeded RNG, no sleeps/network/Godot in tests.
4. **Truthful docs:** never represent planned or design-only work as implemented.
5. **Zero recurring cost:** local saves only; no telemetry/cloud/paid APIs.
