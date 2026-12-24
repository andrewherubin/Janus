# Janus

> Co-op historical mercenary shooter — Godot 4.8 target, pure-Python deterministic rules core.

Janus is a first-person cooperative PvE historical mercenary shooter (1-6 players,
persistent roster of up to 3 mercenaries per player, four classes, randomized
contracts, extraction, permadeath, three eras) with peer-hosted multiplayer,
local saves only, and **zero recurring operating cost**.

## Current Status

The **pure-Python rules core, content loaders, local save/logging, session state
machine, deterministic test harness, and CI are implemented and tested**.

The **Godot client layer is not implemented yet**: there are no scenes, UI
scripts, FPS controller, or real ENet sockets. The repo intentionally contains no
fake `.gd`/`.godot` placeholder files. See `docs/context/CURRENT_STATE.md` for the
exact implemented-vs-planned list.

## Quick Start

Requirements: Python 3.13+ and `pip`. Godot is **not** required for the current
test suite.

```bash
python -m venv .venv
.venv\Scripts\activate          # Windows
# source .venv/bin/activate     # Linux/macOS

pip install -r tools/requirements.txt

python tools/dev.py verify      # compile + guardrails + content validation
python tools/dev.py test        # unit + integration tests
python tools/dev.py coverage    # branch coverage over game/src, fails below 95%
python game/tests/harness/test_multiplayer.py   # all 5 scenarios
```

Run a single test file:

```bash
python tools/dev.py test game/tests/unit/core/test_roster_recruitment.py
```

## Project Structure

```
.coveragerc                 Coverage configuration (branch coverage >= 95% on game/src)
game/src/core/              Pure deterministic rules (stdlib only)
game/src/content/           JSON content loaders/validation
game/src/platform_services/ Local save system and logging
game/src/net/               Host-authoritative session state machine
game/src/app/               Screen flow state machine
game/data/                  Validated JSON content (eras, weapons, enemies)
game/tests/                 Unit, integration, and harness tests
tools/                      Dev CLI, content validator, repo guardrails
docs/                       Architecture, design specs, ADRs, agent context
.github/workflows/          CI: static, unit/integration, coverage, multiplayer, required gate
```

See `docs/ARCHITECTURE.md` for module boundaries and dependency rules.

## Contributing

All changes must follow root `AGENTS.md` and `CONTRIBUTING.md`: real
implementation only (no stubs or docs-as-code), tests for behaviour changes,
branch coverage >= 95% over `game/src`, updated context docs, local verification
passing, and green required CI check `ci-required`. `main` is protected.

## License

MIT — see `LICENSE`.
