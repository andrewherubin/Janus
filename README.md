<p align="center">
  <img src="site/logo.svg" alt="Janus logo" width="180" />
</p>

# Janus

[![CI](https://github.com/andrewherubin/Janus/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/andrewherubin/Janus/actions/workflows/ci.yml)

Co-op historical mercenary shooter (Godot 4.8) with a pure-Python deterministic rules core.

Janus is a 1-6 player PvE extraction shooter concept: persistent rosters (up to 3
mercenaries per player), randomized contracts, permadeath, and historical eras.
The project is built around **local-only saves**, **host-authoritative
multiplayer**, and **zero recurring operating cost**.

## Status

| Area | Status |
|---|---|
| Pure-Python rules core (`core`, `content`, `platform_services`, `net`, `app`) | Implemented and tested |
| Godot 4.8 client (Boot/Hub/Armory/Lobby/Mission/Results/Settings, 3D mission gameplay, local saves, real ENet LAN session flow) | Playable early build |
| Imported 3D models (weapons, view weapons, modular soldiers, props/landmarks) | Implemented; primitive fallback remains if assets are missing |
| Deterministic multiplayer session rules + harness (in-process) | Implemented and tested |
| GDScript unit suite + real headless ENet smoke | Automated in CI |
| Branch coverage gate (`game/src`, branch) | Enforced at >= 95% |

See [`docs/context/CURRENT_STATE.md`](docs/context/CURRENT_STATE.md) for the
source-of-truth status and remaining partial work. See
[`docs/V1_AUDIT.md`](docs/V1_AUDIT.md) for the current V1 gap audit and
[`docs/V1_BACKLOG.md`](docs/V1_BACKLOG.md) for the prioritized V1 backlog.

## Install (Windows)

For a non-dev install, use the single-file installer:

- Download/run `site/Janus-Setup.exe` (or build it from `tools/installer/Installer.cs`)
- It installs the game files and downloads Godot 4.8 if needed
- Launch from the created **Janus** desktop shortcut (or `Play Janus.cmd` in the install folder); both hand off to `launch.vbs`/`launch.ps1 -Detach` so no console or PowerShell window stays attached to the game
- The installer, desktop shortcut, game window, and site share the Janus emblem; updates refresh the shortcut icon via a content-hashed copy so Windows does not restore a cached old icon
- Use **Check for Updates** on the boot screen first; **Update & Restart** becomes
  available only when an update is found, and the game relaunches automatically
  after updating.

Current early-build notes:
- Controls: WASD move, Space jump, Shift sprint (forward), hold Ctrl or C to crouch, mouse look,
  LMB shoot, RMB aim, R reload, hold E interact, Esc pause/menu. Jump is a single
  grounded launch (no double jump or hold-to-repeat; coyote/buffer ~0.10 s) and
  requires headroom when standing from crouch. Crouching lowers the
  camera/collision profile and slows movement; headroom blocks standing under low
  ceilings. Traversal uses actual-distance stride motion with subtle bounded
  accel/strafe/turn/crouch weight and ADS-attenuated sway (no random camera shake).
- Playable content is the WWII mission set (3 contracts); other era data exists but
- Playable content is the WWII mission set (4 contracts across 4 mission sectors on one shared 1 km battlefield); other era data exists but has no playable missions yet.
- Co-op is real ENet LAN play (host/join/lock-in/start in Lobby). Matchmaking,
  reconnect, and full-gameplay replication are not implemented yet; automated
  headless ENet smoke passes, while a manual 2-PC LAN check is still pending.
- Character/weapon animation, UI, and environment polish are still in progress;
  a synthetic locally generated audio pass (52 WAVs: weapons, impacts,
  footsteps, UI, cues, ambient beds, muted music layers) plus persisted
  audio/video/accessibility/keybind settings are implemented and tested, while
  manual listening QA and recorded foley/VO remain pending (see
  `docs/design/AUDIO.md`). Grounded per-weapon recoil/spread, real
  projectile ballistics (bullet speed, gravity drop, travel-time hits, no
  hitscan), body-zone hitboxes (head/torso/arms/legs) and location damage are
  implemented and tested; manual feel/visual tuning is still pending.
- First-run onboarding is a skippable Field Manual overlay (also replayable
  from Boot, Hub, and the mission pause menu) plus in-mission contextual hints;
  Profile / Saves & Diagnostics (Boot/Hub) manages the single local profile,
  backup restore, journal and local-only diagnostics export.
- Saves/logs are local (`user://` / `%APPDATA%\Godot\app_userdata\Janus`); no
  accounts, cloud, or telemetry.

## Quick Start (Development)

Requirements: Python 3.13+ and `pip`. Godot 4.8-stable is optional for the Python
tests, and required for `godot-test` / `net-smoke` (set `GODOT_BIN` or pass
`--godot`).

```bash
python -m venv .venv
.venv\Scripts\activate          # Windows
# source .venv/bin/activate     # Linux/macOS

pip install -r tools/requirements.txt

python tools/dev.py verify      # compile + guardrails + content validation
python tools/dev.py test        # Python unit + integration tests
python tools/dev.py coverage    # branch coverage over game/src, fails below 95%
python game/tests/harness/test_multiplayer.py   # all 5 deterministic scenarios

# With Godot 4.8 available:
python tools/dev.py godot-test
python tools/dev.py net-smoke --auto
python tools/dev.py net-smoke --auto --mode mission
```

Run a single Python test file:

```bash
python tools/dev.py test game/tests/unit/core/test_roster_recruitment.py
```

## Project Layout

```text
project.godot               Godot 4.8 project (main scene: Boot)
game/src/core/              Pure deterministic Python rules (stdlib only)
game/src/content/           Python JSON content loaders/validation
game/src/platform_services/ Python local save system and logging
game/src/net/               Python host-authoritative session state model + Godot ENet session wrapper
game/src/app/               Python screen flow model + Godot game state/content/save services
game/src/rules/             GDScript rules/data classes for the Godot runtime
game/src/ui/                Godot scenes/scripts: Boot, Hub, Armory, Lobby, Mission, Results, Settings
game/assets/models/         Generated OBJ + MTL 3D models (32 models)
game/assets/                Logo/icon assets
game/data/                  Validated JSON content (eras, weapons, enemies, missions)
game/tests/                 Python unit/integration tests + deterministic harness
tests/                      GDScript test runner, framework, and unit suite
tools/                      Dev CLI, content validator, guardrails, 3D asset generator, installer source
docs/                       Architecture, design specs, ADRs, agent context
.github/workflows/          CI (Python + GDScript + ENet smoke) and Pages deploy
```

See [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) for boundaries and dependency rules.
3D models are generated deterministically by `tools/build_3d_assets.py`; generated
`.import` files and new `.uid` sidecars are ignored and should not be committed.

## Design Pillars

- **Deterministic core**: Python rules are pure, testable headlessly, and RNG is injectable/seeded.
- **Host-authoritative**: session/mission state decisions live on the host side.
- **Local-only**: save data stays on disk; no accounts/cloud/telemetry.
- **Zero recurring cost**: no paid services or required external infrastructure.
- **Truthful repo state**: implemented and partial work is documented; no stubs or fake engine files.

## Contributing

All changes must follow [`AGENTS.md`](AGENTS.md) and [`CONTRIBUTING.md`](CONTRIBUTING.md):
real implementation only (no stubs/docs-as-code), tests for behaviour changes,
branch coverage >= 95% over `game/src`, updated context docs, local verification
passing, and green required CI check `ci-required`. `main` is protected.

## License

MIT - see [`LICENSE`](LICENSE).
