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
| Godot 4.8 client (WW1-themed Boot, 3-tab DEPLOY/SECTION/LAN company shell with v4 company state/save, dossier/draft/tiered hiring/Hall/retirement modal, person-first Results, Lobby, Loading, Mission; WW1 trench 3D mission solo from normal local flow, local saves, real ENet LAN session flow) | Phase 2 Mercenary & Section Work company UI/state/save v4 + visual overhaul implemented/tested on branch `ww1/phase2-company-ui` (pending merge); playable WW1 trench mission solo; ENet LAN still uses the legacy mission scene pending Phase 4 WW1 co-op replication; audio/onboarding/settings depth/Phase 3 runtime integration incomplete |
| Content | Active WW1 Somme/Ancre 1916 data: shared `ancre_trois_tilleuls` map + `juniper_pocket` site, 10 weapons, 8 British/German enemy archetypes, 4 legacy role kits, 2 side-selectable missions/orders (`ww1_over_the_top`, `ww1_stand_to`), company traits/deeds/rules, kit patterns/WW1 manifest and v4 identity; transparent orders/fees/optional/risk/intel; active save schema 4 `janus-company-v1` (hard reset below v4, no migration); normal local solo flow plays the WW1 trench mission via data-driven era profile/mission runtime seams (`era_profiles.json`, `mission_flow.tscn/.gd`); legacy WWII mission scene/world (`legacy_ww2_*`, 4 POIs) remains only for ENet LAN co-op/legacy tests until WW1 co-op replication lands |
| Imported/generated 3D models and PBR environment assets | Implemented (WW1 authored/CC0 British/German soldiers, weapons, trench kit/terrain, compiled 256 m Juniper Trench pocket world and animation library under `game/assets/ww1/`; legacy 54 generated models + CC0 environment/character assets retained for the legacy mission scene); fallback remains if assets are missing |
| Compiled 256 m Juniper Trench pocket world | Implemented, validated byte-identically (`tools/ww1_art/pocket_*.py`, `WW1TerrainField`, `WW1PocketWorld`, `lookdev/pocket_world/`, `docs/lookdev/POCKET_WORLD.md`) and used by the WW1 trench mission runtime; external Gate 1 review and manual QA still pending |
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

**WW1 pivot + Mercenary & Section Work redesign implementation is in progress
(Phase 2 implemented/tested on branch `ww1/phase2-company-ui`, pending merge):**
Gate 0 decisions, Gate 1 look-dev assets/labs, pure Python/GDScript rules/
parity, the audio runtime and animation library, performance tooling, active
WW1 catalogs, side-selectable contracts, WW1 identity, the compiled 256 m
Juniper Trench pocket world (`docs/lookdev/POCKET_WORLD.md`) and the WW1 trench
mission runtime (`docs/lookdev/TRENCH_MISSION.md`) are implemented and tested;
the normal local solo contract flow plays the WW1 trench mission end to end
(Deploy -> `GameState.start_mission` -> Loading -> generic data-driven
`mission_flow` host -> configured trench runtime -> normalized v4 settlement/
permadeath/journal/save -> Results), with a synthetic second-era fixture test
proving flow/loading/result/side/copy/theme seams are data-driven.

**Phase 0** playtest controls/guidance and test-loop speedup are merged on
main. **Phase 1A** company/mercenary/recruitment/deeds/v4-prep rules and
**Phase 1B** kit-pattern/era-manifest/Section Work pure rules + catalogs +
Python/GDScript parity are implemented and tested. **Phase 2** is implemented
and tested on branch `ww1/phase2-company-ui`: active save v4
`janus-company-v1` (hard reset below v4 clears saves/backups/journal, no
migration), 3-tab `DEPLOY`/`SECTION`/`LAN` company shell (transparent seeded
orders/ink-on-parchment tactical map/typographic Muster + roster selector/
read-only resolved kit preview/side toggle/single Deploy; ROSTER typographic
dossier/treatment/retirement hold modal with Legend-Elect/deployed gating;
HIRING free volunteer intake + persisted once/cycle tiered notices GBP
40/80/140 with guaranteed pattern; HALL dark plaque wall + accessible plaques/
Roll of Honour/Veterans/Legacy fixtures/Benevolent Fund; LAN signal board +
typographic squad roster/Section Coverage), person-first Results debrief
sheet, updated Boot/Loading/Profile/Settings/Onboarding/Field Manual, and
removed legacy levels/XP/specializations/classes/rarity/capacity/armory/equip/
refresh/lock-in paths. The Phase 2 UI was reworked from scratch as a
visual-first full-bleed atmospheric WW1 Somme treatment cohesive with mission
screens: backdrops reuse the actual mission pocket world (terrain/trench kit/
overcast sky rendered once at runtime from WW1PocketWorld through era-profile
`map.backdrop` metadata into cached world plates, graded with light fog/haze/
rain/vignette; neutral era-token fallback), aged parchment/map/ruled/board/
plaque paper sheets, serif display hierarchy, ink buttons/stamps
and responsive 1280x720 layouts with no mercenary model cards or character
previews on active screens (typographic dossiers/plaques only; legacy preview
components remain unused); era-profile copy/tokens + synthetic second-era
panel preserved. Evidence: headless + Forward+ 1920x1080/1600x900/1280x720 UI
probe screenshots/contact sheets/JSON reports under temp
`lookdev-shots/p2_ui/v3` (Boot/Deploy/Roster/Retirement/Hiring/Hall/Results/
Loading/LAN/synthetic panel) via `lookdev/ui_probe/company_ui_probe.gd`; see
`docs/lookdev/COMPANY_UI.md` (manual visual sign-off pending). **Pending:** Phase 3 trench runtime consumption
of resolved kits/Section Work mechanics, Phase 4 WW1 ENet protocol v4 co-op
replication/settlement/reconnect/smokes (legacy LAN mission scene remains
temporary until then), Phase 5 tuning/manual QA/next-era design/legacy cleanup/
tokenization, external Gate 1 review and Gates 2-5 sign-off. Run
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
- Controls: WASD move, Space jump, Shift sprint (forward), hold Ctrl or C to crouch, hold Q to peek over the parapet, mouse look,
  LMB shoot, RMB aim down sights/scope, R reload, hold E interact, H toggle HUD, Esc pause/menu. Jump is a single
  grounded launch (no double jump or hold-to-repeat; coyote/buffer ~0.10 s) and
  requires headroom when standing from crouch. Crouching lowers the
  camera/collision profile and slows movement; headroom blocks standing under low
  ceilings. Traversal uses actual-distance stride motion with subtle bounded
  accel/strafe/turn/crouch weight and ADS-attenuated sway (no random camera shake).
- Active data/UI is the WW1 Somme/Ancre 1916 pivot: British/German sides, 10-weapon roster, 8 enemy archetypes, shared Ancre/Trois Tilleuls map / Juniper Trench pocket sector, two side-selectable orders, company traits/deeds/rules, kit patterns/WW1 manifest and `janus-company-v1` save schema v4 (hard resetting older profiles/backups/journal, no migration). Phase 2 active UI is the 3-tab DEPLOY/SECTION/LAN shell with transparent orders/read-only kit preview/single Deploy, Roster dossier/treatment/gated retirement, free draft + persisted tiered hiring notices, Hall/Veterans/Roll/Legacy/fund, person-first Results and updated Boot/Profile/Settings/Onboarding; legacy levels/XP/specializations/classes/rarity/capacity/armory/equip/refresh/lock-in paths are removed. A compiled 256 m Juniper Trench pocket world (terrain/kit/water/animation assets, runtime sampler/loader, 7 stations) and the WW1 trench mission runtime are implemented and playable solo from the normal local flow (Deploy -> Loading -> configured runtime -> v4 settlement/Results with objectives/wounds/scars/kit/deeds/permadeath/journal/save). The mission flow/loading/result seams are data-driven by `game/data/era_profiles.json` through `EraRegistry`/`EraProfile`/`EraThemeTokens`/`EraContext`, proven by the shared synthetic `test_1918_front` second-era fixture. The legacy WWII mission scene/world (legacy 2 km map/POIs and `legacy_ww2_*` catalogs) is no longer the default solo mission; it remains only for the existing ENet LAN co-op path and legacy tests until WW1 co-op replication lands. Remaining work: Phase 3 trench runtime integration of resolved kits/Section Work mechanics, Phase 4 WW1 ENet protocol v4 co-op replication/reconnect, Phase 5 tuning/manual QA/next-era/legacy cleanup + remaining multi-era UI/save-era-selector migration (`docs/design/MULTI_ERA_ARCHITECTURE.md`), Gates 1-5 sign-off.
- Co-op is real ENet LAN play (host/join/lock-in/start in Lobby; 1 host + up to 6 clients). Matchmaking,
  reconnect, and full-gameplay replication are not implemented yet; automated
  headless ENet smoke passes, while a manual 2-PC LAN check is still pending.
- WW1 trench runtime combat/environment art, locomotion IK, and manual QA/co-op
  replication remain partial/pending (see `docs/lookdev/TRENCH_MISSION.md`); the
  WW1 trench scene uses the committed pocket world, characters, weapons,
  animation library and `WW1AudioRuntime`. The WW1 UI re-theme is
  implemented and GDScript-tested with visible text-density budgets: the
  Phase 2 atmospheric Somme treatment reuses the actual mission pocket world
  (real terrain/trench kit/overcast sky captured once at runtime into cached
  world plates per screen from era-profile `map.backdrop` metadata, graded
  with light fog/haze/rain/vignette; neutral era-token fallback for headless/
  synthetic eras), aged paper/board field sheets, ink-on-paper Ancre/Juniper
  trench map, side badges/colours/markers, typographic people dossiers/plaques
  and no character model cards; Forward+ 1920x1080/1600x900/1280x720 probes
  were captured outside the repo (`lookdev-shots/p2_ui/v3`);
  manual visual/focus/contrast/accessibility QA is still pending.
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
- The Boot Play button opens the WW1 **Command Post**, a 3-tab
  **DEPLOY / SECTION / LAN** shell backed by v4 company state: **DEPLOY** has
  an Operations Board with custom-drawn Ancre/Juniper trench-sector map and
  transparent deterministic ink order rows (side/risk/time/intel/fee/
  optional), a typographic **Muster** (name/meta/traits/kit/soft roles plus
  roster selector, no model card), and a read-only concrete **Kit Preview**
  with side toggle, risk note and one **DEPLOY** action; **SECTION** splits
  into **ROSTER** (typographic ledger bays, dossier with ink stamp, traits/
  kit/record/Legend-Elect checklist, TREAT and gated RETIRE / RETIRE AS LEGEND
  opening a hold-to-confirm modal, ruled ledger/journal), **HIRING** (3 free
  volunteer draft slips + persisted once-per-cycle tiered notices at GBP
  40/80/140 with guaranteed pattern and visible odds; no refresh), and
  **HALL** (dark plaque wall for up to 3 featured Legends + accessible Hall
  plaques, Roll of Honour, Veterans, cosmetic Legacy fixtures and Benevolent
  Fund); **LAN** shows the session signal board plus typographic squad roster
  and advisory Section Coverage. Legacy 6-tab/Recruit/Orders/Kit/Armory/
  refresh/equip/lock-in flow is gone. **Results** is a person-first debrief
  sheet: typed deployed record with ink stamp, outcome/status, wounds/scars,
  kit returned/lost, ledger lines, deeds, Section Work credits/citations,
  Legend-Elect status, field-mod offer and onward prompts; no XP/level/spec.
  **Visual-first atmospheric overhaul:** full-bleed backdrops reuse the actual
  committed mission world (WW1PocketWorld terrain/trench kit/overcast sky
  rendered once at runtime into cached plates for each screen view from
  era-profile `map.backdrop` metadata; static/frozen under reduced motion or
  headless; light post-grade/fog/haze/rain/vignette over real pixels; neutral
  era-token fallback), aged parchment/map/ruled/board/plaque 9-slice materials,
  serif display headings, ink buttons/stamps, responsive 1280x720 layouts and
  no mercenary model cards/portraits on active screens (typographic dossiers/
  plaques only); 1920x1080/1600x900/1280x720 Forward+ probes and contact
  sheets are captured outside the repo (`p2_ui/v3`) and inspected, manual
  visual sign-off pending.
- First-run onboarding is a glyph-led, skippable Field Manual overlay
  (replayable from Boot, Command Post and the mission pause menu) plus
  in-mission contextual hints. Profile / Saves & Diagnostics (Boot/Command
  Post) manages the single local v4 profile with compact record lines, backup
  restore, recent journal and local-only diagnostics export; Results leads with
  a person-first outcome banner/deployed card plus concise cause/consequence,
  objectives, wounds/scars, kit status, ledger, deeds, Section Work,
  Legend-Elect and onward prompts (no XP/level/spec panels).
- Narrative voice frames Janus Company as a contracted specialist section
  pulling specialists out of their eras to the Somme/Ancre trenches, September
  1916; active era pools expose `ww1` only and profiles below schema 4 are
  hard-reset into fresh v4 `janus-company-v1` local companies on load (saves,
  backups and journal cleared; no migration).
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
python tools/dev.py test game/tests/unit/core/test_company_recruitment_v4.py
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
game/src/ui/                Godot scenes/scripts: Boot, 3-tab company shell (hub.tscn: DEPLOY/SECTION/LAN), dossier/hiring/Hall, tactical map, loading, Lobby/LobbyPanel, mission_flow, WW1 trench mission/legacy LAN mission, Results, Settings, Profile
game/assets/models/         Generated OBJ + MTL 3D models (54 models, legacy mission scene)
game/assets/environment/    Committed CC0 PBR environment textures/models + manifest
game/assets/characters/     Committed CC0 rigged character GLBs (temporary legacy mission pool)
game/assets/ww1/            Committed WW1 British/German soldiers, weapons, trench kit, terrain, pocket world, audio, animation library
game/assets/textures/       Generated PBR texture maps
game/data/                  Validated JSON content (active WW1 catalogs + legacy_ww2_* temporary scene catalogs)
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
