<p align="center">
  <img src="site/logo.svg" alt="Janus logo" width="180" />
</p>

# Janus

[![CI](https://github.com/andrewherubin/Janus/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/andrewherubin/Janus/actions/workflows/ci.yml)

Co-op historical mercenary shooter (Godot 4.8) with a pure-Python deterministic rules core.

Janus is an early-playtest co-op PvE extraction shooter: persistent rosters (up
to 3 mercenaries per player), randomized contracts, permadeath, and historical
eras. LAN co-op supports **1 host + up to 6 clients (up to 7 players)**. The
project is built around **local-only saves**, **host-authoritative
multiplayer**, and **zero recurring operating cost**.

**Current build:** `0.1.0-playtest.16` — an early playtest slice, not
feature-complete V1. See [`docs/KNOWN_ISSUES.md`](docs/KNOWN_ISSUES.md),
[`docs/PLAYTEST.md`](docs/PLAYTEST.md),
[`docs/RELEASE_NOTES.md`](docs/RELEASE_NOTES.md), and
[`docs/RELEASE_CHECKLIST.md`](docs/RELEASE_CHECKLIST.md).

## Status

| Area | Status |
|---|---|
| Pure-Python rules core (`core`, `content`, `platform_services`, `net`, `app`) | Implemented and tested |
| Godot 4.8 client (Boot, tabbed command shell: Deploy/Mercenaries/Recruit/Contracts/Armory/Multiplayer, Lobby, Loading, Mission, Results, Settings, Profile; 3D mission gameplay, local saves, real ENet LAN session flow) | Playable early playtest; audio/onboarding/settings depth/advanced AI/equipment economy incomplete |
| Content | 4 WWII missions across 4 large historically inspired POIs on one shared 2 km map (authored allied forward camps, distinct 7-entry local objective chains with varied objective kinds and optional side objectives), 5 weapons, 5 enemy/ally archetypes, 4 classes; ancient/medieval data is deferred/non-playable |
| Imported/generated 3D models and PBR environment assets | Implemented (54 generated models + committed CC0 environment/character assets); primitive fallback remains if assets are missing |
| Deterministic multiplayer session rules + harness (in-process) | Implemented and tested |
| GDScript unit suite + real headless ENet smoke | Automated in CI |
| Branch coverage gate (`game/src`, branch) | Enforced at >= 95% |
| Versioned release packaging + hidden updater/rollback + local QA diagnostics | Implemented/tested locally; published release asset, clean-PC installer/update smoke, 2-PC LAN, and reference-GPU QA pending |

See [`docs/context/CURRENT_STATE.md`](docs/context/CURRENT_STATE.md) for the
source-of-truth status, [`docs/V1_AUDIT.md`](docs/V1_AUDIT.md) for the gap
audit/truth-pass refresh, and [`docs/V1_BACKLOG.md`](docs/V1_BACKLOG.md) for
the prioritized V1 backlog with per-item status.

## Next-Era WW1 Pivot Standards

The next era is a planned pivot to **WW1 Western Front trench warfare**
(British/Commonwealth vs German Empire, 1916 Somme/Ancre sector). Seven
feasibility spikes are committed under [`docs/spikes/`](docs/spikes/README.md);
the binding carryover ledger, quality/LOD/performance standards, slice build
order and machine-readable budgets are:

- [`docs/design/NEXT_ERA_CARRYOVER.md`](docs/design/NEXT_ERA_CARRYOVER.md)
- [`docs/design/WW1_QUALITY_STANDARDS.md`](docs/design/WW1_QUALITY_STANDARDS.md)
- [`docs/design/WW1_VERTICAL_SLICE.md`](docs/design/WW1_VERTICAL_SLICE.md)
- [`docs/design/ww1_standards.json`](docs/design/ww1_standards.json)

**WW1 implementation has not started**; the current build above remains the
WW2 playtest prototype and does not meet the new visual/audio bar. Gate 0
decisions and the Look-Dev Lab come first. Run
`python tools/validate_standards.py` (also part of `dev.py verify`) to check
the encoded standards.

## Install (Windows, early playtest)

For a non-dev install, use the single-file installer:

- Download/run `site/Janus-Setup.exe` (or rebuild it from `tools/installer/Installer.cs` when installer source changes; see `docs/RELEASE_CHECKLIST.md`)
- It looks up the current `VERSION`, prefers the checksum-verified versioned release package (`Janus-<version>.zip` + manifest + `SHA256SUMS.txt`) when published, falls back to the main archive with a clear warning if no release artifact exists yet, verifies package/manifest checksums where available, backs up overwritten files, rolls back on apply failure, and downloads Godot 4.8 if needed
- Launch from the created **Janus** desktop shortcut (or `Play Janus.cmd` in the install folder); both hand off to `launch.vbs`/`launch.ps1 -Detach` so no console or PowerShell window stays attached to the game
- The installer, desktop shortcut, game window, and site share the Janus emblem; updates refresh the shortcut icon via a content-hashed copy so Windows does not restore a cached old icon
- Use **Check for Updates** on the boot screen first; **Update & Restart** becomes
  available only when an update is found, and the game relaunches automatically
  after updating. Updates use verified versioned release artifacts when available (or `git pull --ff-only` for clean git installs), never run `git reset --hard`, preserve local saves, and roll back failed file applies. Local git changes cancel updates unless you explicitly pass `-Force`.

Current early-build notes:
- Controls: WASD move, Space jump, Shift sprint (forward), hold Ctrl or C to crouch, mouse look,
  LMB shoot, RMB aim down sights/scope, R reload, hold E interact, H toggle HUD, Esc pause/menu. Jump is a single
  grounded launch (no double jump or hold-to-repeat; coyote/buffer ~0.10 s) and
  requires headroom when standing from crouch. Crouching lowers the
  camera/collision profile and slows movement; headroom blocks standing under low
  ceilings. Traversal uses actual-distance stride motion with subtle bounded
  accel/strafe/turn/crouch weight and ADS-attenuated sway (no random camera shake).
- Playable content is the WWII mission set (4 contracts/missions across 4 large historically inspired POIs on one shared 2 km x 2 km battlefield, each with an authored allied forward camp/safe staging radius, a distinct 7-entry local objective chain with varied interactions and an optional side objective, weather presets and optional final-position defense bonus); ancient/medieval data exists but has no playable missions yet.
- Co-op is real ENet LAN play (host/join/lock-in/start in Lobby; 1 host + up to 6 clients). Matchmaking,
  reconnect, and full-gameplay replication are not implemented yet; automated
  headless ENet smoke passes, while a manual 2-PC LAN check is still pending.
- Character/weapon animation, UI polish (the atmospheric operations-table
  Command Post/platforms/contracts map/loading/results/settings/profile are
  implemented, GDScript-tested with visible text-density budgets, and probed
  at 1280x720/1600x900; manual 1080p visual/focus/contrast/accessibility QA is
  still pending), and environment polish are still in progress.
  A locally generated synthetic audio pass (52 WAVs: per-weapon/enemy fire,
  reloads, impacts, whiz-by, footsteps/jump/land, UI/cues, ambient beds and
  muted music layers), pooled 2D/3D audio manager, radio subtitles toggle and
  persisted settings (Master/Music/SFX/Ambient/UI volumes + mute, sensitivity,
  invert-Y, FOV, fullscreen, VSync, high-contrast UI, reduced motion, rebindable
  primary keys) are implemented and tested; manual listening QA, recorded
  foley/VO, resolution/quality presets, UI scale and subtitle styling remain
  open (see `docs/design/AUDIO.md`). Per-weapon recoil/spread, real projectile
  ballistics (speed/gravity drag/travel-time hits, no hitscan), body-zone
  hitboxes, data-driven fire modes (`single`/`burst`/`auto`, B cycles), reserve
  ammo pools/partial reloads and burst cadence are implemented and tested;
  manual feel/visual tuning is still pending. Enemy AI uses bounded local
  aggro/leash, telegraphed deterministic fire, role profiles
  (infantry/leader/gunner), perception states, local cover peek/advance/regroup
  and suppression, but still has no NavMesh/pathfinding, squad pathing,
  destructible cover or enemy projectile ballistics. Runtime co-op revive
  enforces Support-only class, canonical 25-health cost/heal cap and
  host-authoritative validation; full player-side incoming armor/downed
  threshold parity remains incomplete.
  Equipment/inventory/economy is not implemented.
- The Boot Play button opens the atmospheric **Command Post** (operations-table
  backdrop, procedural brass glyphs, compact header/tabs/visual flow stepper;
  one title per panel and short cues/detail drawers instead of helper
  paragraphs): **DEPLOY** (large active mercenary platform, class-colored
  roster cards, 6 compact LAN squad bays; lock in mercenary) -> **MERCENARIES**
  (3 platform bays, selected operative drawer with XP/HP meters and visual
  uniform swatches + headgear/class-kit glyph presets; early-build look-presets
  note) -> **RECRUIT** (3 candidate platforms, visual weapon stat bars,
  selected candidate file, sign 1, roster cap 3, free refresh, no signing fee)
  -> **CONTRACTS** (dominant custom-drawn Cotentin tactical map with 4
  historical WWII pins, labels only on selected/hovered pins, compact pin tabs,
  selected mission brief with risk/reward chips, objectives, enemy forces and
  active merc lock, refresh) -> **ARMORY** (platform, EQUIP/CLEAR class weapon,
  visual appearance options, compact readiness rows, locked contract panel) ->
  **LOCK IN & DEPLOY** -> loading screen (centered emblem/mission/progress;
  headless fast path; failure retry/return to command) -> mission. The
  **MULTIPLAYER** tab/lobby stays minimal until connected (host/join fields and
  LAN hero; once connected reveals squad slots, active merc, contract and
  lock/start through loading); the standalone `lobby.tscn` screen remains
  reachable from Boot/Results.
- First-run onboarding is a glyph-led, skippable Field Manual overlay
  (replayable from Boot, Command Post and the mission pause menu) plus
  in-mission contextual hints. Profile / Saves & Diagnostics (Boot/Command
  Post) manages the single local profile with compact record lines, backup
  restore, recent journal and local-only diagnostics export; Results leads with
  the outcome banner and squad manifest cards plus concise cause/consequence,
  objectives, losses, rewards and player progression.
- Narrative voice consistently frames Janus as an interdimensional mercenary
  company pulling elite operators from their eras, currently contracted into
  occupied WWII Normandy; era pools currently expose WWII only.
- Saves/logs are local (`user://` / `%APPDATA%\Godot\app_userdata\Janus`);
  backups are kept beside `save.json`; no accounts, cloud, or telemetry.
  `python tools/playtest_check.py save --save-dir <path> [--backup-out <dir>] [--recover]`
  inspects/backs up/recovers local saves.
- Local QA/release helper: `python tools/playtest_check.py checklist` prints
  the manual QA checklist and local paths; `checks` runs verify/test/coverage/
  harness/release verify plus Godot tests/ENet smokes when Godot 4.8 is found;
  `release --out-dir dist` builds+verifies deterministic versioned release
  artifacts.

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
python tools/playtest_check.py release --out-dir dist   # build + verify release package

# With Godot 4.8 available:
python tools/dev.py godot-test
python tools/dev.py net-smoke --auto
python tools/dev.py net-smoke --auto --mode mission
# Or run local automated QA gates plus save/release checks:
python tools/playtest_check.py checks
python tools/playtest_check.py checklist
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
game/src/ui/                Godot scenes/scripts: Boot, tabbed command shell (hub.tscn: Deploy/Mercenaries/Recruit/Contracts/Armory/Multiplayer), platform bays, tactical contracts map, loading transition, Lobby, Mission, Results, Settings, Profile
game/assets/models/         Generated OBJ + MTL 3D models (54 models)
game/assets/environment/    Committed CC0 PBR environment textures/models + manifest
game/assets/characters/     Committed CC0 rigged character GLBs + licenses/manifests
game/assets/textures/       Generated PBR texture maps
game/data/                  Validated JSON content (eras, weapons, enemies, maps, missions)
game/tests/                 Python unit/integration/parity tests + deterministic harness
tests/                      GDScript test runner, framework, and unit suite
tools/                      Dev CLI, content validator, guardrails, asset generators, release builder, QA helper, installer source
update.ps1 / launch*.vbs/.ps1 / installer  Windows updater, windowless launcher, installer source
docs/                       Architecture, design specs, ADRs, playtest/known-issues/release docs, agent context
site/                       GitHub Pages download/landing page + installer EXE
.github/workflows/          CI (Python + GDScript + ENet smoke + Windows script/release checks) and Pages deploy
```

See [`docs/PLAYTEST.md`](docs/PLAYTEST.md) for player/developer playtest
instructions, local save/diagnostic paths, automated commands, and manual QA
checklists (mouse/focus, 2-PC LAN, installer/update, reference GPU perf,
listening QA, accessibility).

See [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) for boundaries and dependency rules.
Generated 3D models are produced deterministically by `tools/build_3d_assets.py`
(and textures by `tools/build_textures.py`); generated `.import` files and new
`.uid` sidecars are ignored and should not be committed. `site/Janus-Setup.exe`
is rebuilt from `tools/installer/Installer.cs` when installer source changes
(see `docs/RELEASE_CHECKLIST.md`).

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
