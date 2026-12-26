<p align="center">
  <img src="site/logo.svg" alt="Janus logo" width="180" />
</p>

# Janus

[![CI](https://github.com/andrewherubin/Janus/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/andrewherubin/Janus/actions/workflows/ci.yml)

Co-op historical mercenary shooter (Godot 4.8 target) with a pure-Python deterministic rules core.

Janus is a 1-6 player PvE extraction shooter concept: persistent rosters (up to 3 mercenaries per player), four classes, randomized contracts, permadeath, and three historical eras. The project is built around **local-only saves**, **host-authoritative multiplayer rules**, and **zero recurring operating cost**.

## Status

| Area | Status |
|---|---|
| Pure-Python rules core (`core`, `content`, `platform_services`, `net`, `app`) | Implemented and tested |
| Godot playtest client (menu flow, 3D mission skeleton, local save, ENet lobby/sync skeleton) | Implemented (playtest/skeleton) |
| Deterministic multiplayer session rules + harness (in-process) | Implemented and tested |
| CI (Python + GDScript + ENet smoke) | Passing on GitHub Actions |
| Branch coverage gate (`game/src`, branch) | Enforced at >= 95% |

See [`docs/context/CURRENT_STATE.md`](docs/context/CURRENT_STATE.md) for the source-of-truth status.

## Playtest Install (Windows)

For a non-dev playtest install, use the single-file installer:

- Download/run `site/Janus-Setup.exe` (or build it from `tools/installer/Installer.cs`)
- It installs the game files and downloads Godot 4.8 if needed
- Launch from the created **Janus Playtest** desktop shortcut (or `Play Janus.cmd` in the install folder)

Notes:
- This is an early playtest build (skeleton gameplay).
- Co-op is ENet LAN skeleton (host/join in Lobby); no matchmaking.
- Saves/logs are local (`user://` / `%APPDATA%\\Godot\\app_userdata\\Janus`).

## Quick Start

Requirements: Python 3.13+ and `pip`. Godot is **not** required for the current test suite.

```bash
python -m venv .venv
.venv\Scripts\activate          # Windows
# source .venv/bin/activate     # Linux/macOS

pip install -r tools/requirements.txt

python tools/dev.py verify      # compile + guardrails + content validation
python tools/dev.py test        # unit + integration tests
python tools/dev.py coverage    # branch coverage over game/src, fails below 95%
python game/tests/harness/test_multiplayer.py   # all 5 deterministic scenarios
```

Run a single test file:

```bash
python tools/dev.py test game/tests/unit/core/test_roster_recruitment.py
```

## Project Layout

```text
game/src/core/              Pure deterministic rules (stdlib only)
game/src/content/           JSON content loaders/validation
game/src/platform_services/ Local save system and logging
game/src/net/               Host-authoritative session state machine
game/src/app/               Screen flow state machine
game/data/                  Validated JSON content (eras, weapons, enemies)
game/tests/                 Unit, integration, and harness tests
tools/                      Dev CLI, content validator, repo guardrails
docs/                       Architecture, design specs, ADRs, agent context
.github/workflows/          CI with required coverage/multiplayer gate
```

See [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) for boundaries and dependency rules.

## Design Pillars

- **Deterministic core**: rules are pure Python, testable headlessly, and RNG is injectable/seeded.
- **Host-authoritative**: session/mission state decisions live on the host side.
- **Local-only**: save data stays on disk (`JANUS_SAVE_DIR` or `~/.janus`); no accounts/cloud/telemetry.
- **Zero recurring cost**: no paid services or required external infrastructure.
- **Truthful repo state**: planned Godot/runtime work is documented, not faked with placeholder code.

## Contributing

All changes must follow [`AGENTS.md`](AGENTS.md) and [`CONTRIBUTING.md`](CONTRIBUTING.md): real implementation only (no stubs/docs-as-code), tests for behaviour changes, branch coverage >= 95% over `game/src`, updated context docs, local verification passing, and green required CI check `ci-required`. `main` is protected.

## License

MIT - see [`LICENSE`](LICENSE).
