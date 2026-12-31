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

**Current build:** latest auto-published release (see
[GitHub Releases](https://github.com/andrewherubin/Janus/releases/latest)) -
an early playtest slice, not feature-complete V1. Release versions are derived
from release tags and are not stored in repository files. See
[`docs/KNOWN_ISSUES.md`](docs/KNOWN_ISSUES.md),
[`docs/PLAYTEST.md`](docs/PLAYTEST.md),
[`docs/RELEASE_NOTES.md`](docs/RELEASE_NOTES.md), and
[`docs/RELEASE_CHECKLIST.md`](docs/RELEASE_CHECKLIST.md).

## Status

| Area | Status |
|---|---|
| Pure-Python rules core (`core`, `content`, `platform_services`, `net`, `app`) | Implemented and tested |
| Godot 4.8 client (WW1-themed Boot, visible 3-tab DEPLOY/MERCENARIES/LAN company shell with v4 company state/save, high-resolution 3D mercenary showrooms, compact progressive-disclosure roster/draft/tiered hiring/Hall/retirement modal, person-first showroom Results, Lobby, Loading, Mission; WW1 trench 3D mission solo from normal local flow, local saves, real ENet LAN session flow) | Phase 2 Mercenary & Section Work company UI/state/save v4 merged on main `8582e6e`; post-playtest v4 UI feedback pass (real 3D showrooms, simplified visual-first MERCENARIES shell, real-game world-backdrop startup fix) implemented/tested on branch `ww1/ui-mercenary-models` (pending merge); playable WW1 trench mission solo; ENet LAN still uses the legacy mission scene pending Phase 4 WW1 co-op replication; audio/onboarding/settings depth/Phase 3 runtime integration incomplete |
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
(Phase 2 merged on main `8582e6e`; v4 UI feedback pass on branch
`ww1/ui-mercenary-models`, pending merge):** Gate 0 decisions, Gate 1 look-dev
assets/labs, pure Python/GDScript rules/parity, the audio runtime and animation
library, performance tooling, active WW1 catalogs, side-selectable contracts,
WW1 identity, the compiled 256 m Juniper Trench pocket world
(`docs/lookdev/POCKET_WORLD.md`) and the WW1 trench mission runtime
(`docs/lookdev/TRENCH_MISSION.md`) are implemented and tested; the normal local
solo contract flow plays the WW1 trench mission end to end (Deploy ->
`GameState.start_mission` -> Loading -> generic data-driven `mission_flow` host
-> configured trench runtime -> normalized v4 settlement/permadeath/journal/save
-> Results), with a synthetic second-era fixture test proving flow/loading/
result/side/copy/theme seams are data-driven.

**Phase 0** playtest controls/guidance and test-loop speedup are merged on
main. **Phase 1A** company/mercenary/recruitment/deeds/v4-prep rules and
**Phase 1B** kit-pattern/era-manifest/Section Work pure rules + catalogs +
Python/GDScript parity are implemented and tested. **Phase 2** is merged on main
`8582e6e`: active save v4 `janus-company-v1` (hard reset below v4 clears saves/
backups/journal, no migration), simplified visual-first 3-tab `DEPLOY` /
`MERCENARIES` / `LAN` company shell (compact header, transparent seeded orders/
ink-on-parchment tactical map/concise Muster + vertical roster selector/kit
drawer + side toggle/single Deploy; Roster Muster Roll + expanded dossier/
treatment/retirement hold modal + ledger modal; Hiring free/paid mode toggle
with persisted once/cycle tiered notices GBP 40/80/140; Hall single-view tabs
Hall of Fame/Roll of Honour/Veterans/Legacy; LAN signal board + idle/connected
showroom/compact lineup/collapsed Section Coverage), person-first showroom
Results debrief sheet, updated Boot/Loading/Profile/Settings/Onboarding/Field
Manual, and removed legacy levels/XP/specializations/classes/rarity/capacity/
armory/equip/refresh/lock-in paths. The post-playtest **v4 UI feedback pass**
(2026-12-28, branch `ww1/ui-mercenary-models`, pending merge) restores actual
committed LOD0 WW1 soldier/rifle GLBs as high-resolution static 3D showroom
centerpieces (`MercenaryShowroom3D`: transparent on-change SubViewports,
MSAA 4x/FXAA/debanding/anisotropic filtering, >=960 px hero target, overcast
lighting/contact shadow, guard/weary poses) across Boot/Deploy/Roster/Hiring/
Hall/Results/LAN plus compact 3D bust entries with hover/focus summaries and
click/keyboard-expanded dossiers; progressive disclosure moves kit details
into a drawer, ledger/journal into a modal, hiring into a free/notice mode
toggle, Hall into tabs and Section Coverage behind a toggle; visible copy uses
MERCENARIES/company terms while co-op Section Work/Section Coverage remain;
active screens never instantiate old flat `MercenaryModelPreview`/
`MercenaryPortrait` widgets. The full-bleed atmospheric WW1 Somme treatment
keeps real mission-world plates reused through era-profile `map.backdrop`
metadata (`WorldBackdropCapture` -> cached world plates -> `CommandBackdrop` +
light post-grade shader; neutral era-token fallback) and fixes the real-game
startup bug by deferring capture-node attachment and `_ready` coroutine start
with cleanup/warnings (no more ready-time `Parent node is busy`/null-tree
fallback on real installs). Evidence: headless + Forward+ 1920x1080/1600x900/
1280x720 v4 probes/contact sheets/JSON reports under temp
`lookdev-shots/p2_ui/v4` (16 shots incl. Loading + 2 sheets, real world-plate
backdrops) via `lookdev/ui_probe/company_ui_probe.gd`; see
`docs/lookdev/COMPANY_UI.md` (manual visual/touch/focus/accessibility sign-off
pending). **Pending:** Phase 3 trench runtime consumption of resolved kits/
Section Work mechanics, Phase 4 WW1 ENet protocol v4 co-op replication/
settlement/reconnect/smokes (legacy LAN mission scene remains temporary until
then), Phase 5 tuning/manual QA/next-era design/legacy cleanup/tokenization,
external Gate 1 review and Gates 2-5 sign-off. Run
`python tools/validate_standards.py` (also part of `dev.py verify`) to check
the encoded standards.
## Install (Windows, early playtest)

For a non-dev install, use the single-file installer:

- Download/run `site/Janus-Setup.exe` (or rebuild it from `tools/installer/Installer.cs` when installer source changes; see `docs/RELEASE_CHECKLIST.md`)
- It resolves the latest published release tag from the GitHub Releases API, prefers the checksum-verified versioned release package (`Janus-<version>.zip` + manifest + `SHA256SUMS.txt`), falls back to the main archive with a clear warning if no release artifact exists yet, verifies package/manifest checksums where available, backs up overwritten files, rolls back on apply failure, and downloads Godot 4.8 if needed
- Launch from the created **Janus** desktop shortcut (or `Play Janus.cmd` in the install folder); both hand off to `launch.vbs`/`launch.ps1 -Detach` so no console or PowerShell window stays attached to the game
- The installer, desktop shortcut, game window, and site share the Janus emblem; updates refresh the shortcut icon via a content-hashed copy so Windows does not restore a cached old icon
- Use **Check for Updates** on the boot screen first; **Update & Restart** becomes
  available only when an update is found, and the game relaunches automatically
  after updating. Updates use verified versioned release artifacts when available (or `git pull --ff-only` for clean git installs), never run `git reset --hard`, preserve local saves, and roll back failed file applies. Local git changes cancel updates unless you explicitly pass `-Force`.

Current early-build notes:
- Controls: WASD move, Space jump, Shift sprint (forward), hold Ctrl or C to crouch, Q/E lean left/right around cover (rebindable), mouse look,
  LMB shoot, RMB aim down sights/scope, R reload, hold F interact, V bayonet, G grenade, H toggle HUD, Esc pause/menu. Jump is a single
  grounded launch (no double jump or hold-to-repeat; coyote/buffer ~0.10 s) and
  requires headroom when standing from crouch. Crouching lowers the
  camera/collision profile and slows movement; headroom blocks standing under low
  ceilings. Traversal uses actual-distance stride motion with subtle bounded
  accel/strafe/turn/crouch weight and ADS-attenuated sway (no random camera shake).
- Active data/UI is the WW1 Somme/Ancre 1916 pivot: British/German sides, 10-weapon roster, 8 enemy archetypes, shared Ancre/Trois Tilleuls map / Juniper Trench pocket sector, two side-selectable orders, company traits/deeds/rules, kit patterns/WW1 manifest and `janus-company-v1` save schema v4 (hard resetting older profiles/backups/journal, no migration). Phase 2 active UI is the visible 3-tab DEPLOY/MERCENARIES/LAN shell with transparent orders/kit drawer/single Deploy, Roster Muster Roll + expanded dossier/treatment/gated retirement + ledger modal, free draft/paid notice mode toggle, Hall tabs/records/legacy/fund, person-first showroom Results and updated Boot/Profile/Settings/Onboarding; legacy levels/XP/specializations/classes/rarity/capacity/armory/equip/refresh/lock-in paths are removed. A compiled 256 m Juniper Trench pocket world (terrain/kit/water/animation assets, runtime sampler/loader, 7 stations) and the WW1 trench mission runtime are implemented and playable solo from the normal local flow (Deploy -> Loading -> configured runtime -> v4 settlement/Results with objectives/wounds/scars/kit/deeds/permadeath/journal/save). The mission flow/loading/result seams are data-driven by `game/data/era_profiles.json` through `EraRegistry`/`EraProfile`/`EraThemeTokens`/`EraContext`, proven by the shared synthetic `test_1918_front` second-era fixture. The legacy WWII mission scene/world (legacy 2 km map/POIs and `legacy_ww2_*` catalogs) is no longer the default solo mission; it remains only for the existing ENet LAN co-op path and legacy tests until WW1 co-op replication lands. Remaining work: Phase 3 trench runtime integration of resolved kits/Section Work mechanics, Phase 4 WW1 ENet protocol v4 co-op replication/reconnect, Phase 5 tuning/manual QA/next-era/legacy cleanup + remaining multi-era UI/save-era-selector migration (`docs/design/MULTI_ERA_ARCHITECTURE.md`), Gates 1-5 sign-off.
- Co-op is real ENet LAN play (host/join/lock-in/start in Lobby; 1 host + up to 6 clients). Matchmaking,
  reconnect, and full-gameplay replication are not implemented yet; automated
  headless ENet smoke passes, while a manual 2-PC LAN check is still pending.
- WW1 trench runtime combat/environment art, locomotion IK, and manual QA/co-op
  replication remain partial/pending (see `docs/lookdev/TRENCH_MISSION.md`); the
  WW1 trench scene uses the committed pocket world, characters, weapons,
  animation library and `WW1AudioRuntime`. The WW1 UI re-theme is
  implemented and GDScript-tested with visible text-density budgets: the
  v4 atmospheric Somme treatment reuses the actual mission pocket world
  (real terrain/trench kit/overcast sky captured once at runtime into cached
  world plates per screen from era-profile `map.backdrop` metadata, graded
  with light fog/haze/rain/vignette; deferred ready-safe capture fix;
  neutral era-token fallback for headless/synthetic eras), aged paper/board
  field sheets, ink-on-paper Ancre/Juniper trench map, side badges/colours/
  markers, and high-resolution real 3D mercenary showrooms (LOD0 GLBs, static
  on-change SubViewports) as page centerpieces with compact 3D bust entries
  and progressive disclosure; old flat model cards/2D portraits are not
  instantiated on active screens. Forward+ 1920x1080/1600x900/1280x720 probes
  were captured outside the repo (`lookdev-shots/p2_ui/v4`); manual visual/
  focus/contrast/accessibility/touch QA is still pending.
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
- The Boot Play button opens the WW1 **Command Post**, a visible 3-tab
  **DEPLOY / MERCENARIES / LAN** shell backed by v4 company state: **DEPLOY**
  has an Operations Board with custom-drawn Ancre/Juniper trench-sector map and
  compact transparent deterministic ink order rows (side/risk/time/intel/fee/
  optional), a concise **Muster** (name/meta/traits/kit/soft roles plus a
  vertical full-width roster selector) beside a large `DeployMercShowroom` 3D
  hero, a `KIT & CAPABILITIES` toggle opening a drawer with read-only concrete
  kit + side toggle (hidden by default), and one **DEPLOY** action;
  **MERCENARIES** splits into **ROSTER** (`Muster Roll` compact 3D bust/name/
  one-line role entries + expanded dossier with ink stamp, traits/kit/record/
  Legend-Elect checklist, TREAT and gated RETIRE / RETIRE AS LEGEND opening a
  hold-to-confirm modal, plus `LEDGER & JOURNAL` modal and dossier showroom),
  **HIRING** (mode toggle swapping 3 free volunteer draft rows + persisted
  once-per-cycle tiered notice board at GBP 40/80/140 with guaranteed pattern
  and visible odds; no refresh; selected-candidate showroom/detail) and
  **HALL** (single-view tabs Hall of Fame compact legend slots + showroom +
  plaque detail, Roll of Honour, Veterans, and cosmetic Legacy fixtures/
  Benevolent Fund); **LAN** shows the session signal board plus idle/connected
  showroom Squad Muster, compact Company Lineup and collapsed advisory Section
  Coverage. Legacy 6-tab/Recruit/Orders/Kit/Armory/refresh/equip/lock-in flow
  is gone. **Results** is a person-first showroom debrief sheet: compact
  masthead, Field Debrief + Deployed paper/ink stamp + large 3D hero,
  outcome/status, wounds/scars, kit returned/lost, ledger lines, deeds, Section
  Work credits/citations, Legend-Elect status, field-mod offer and onward
  prompts; no XP/level/spec. **Visual-first atmospheric overhaul:** full-bleed
  backdrops reuse the actual committed mission world (WW1PocketWorld terrain/
  trench kit/overcast sky rendered once at runtime into cached plates for each
  screen view from era-profile `map.backdrop` metadata; deferred ready-safe
  capture; static/frozen under reduced motion or headless; light post-grade/
  fog/haze/rain/vignette over real pixels; neutral era-token fallback), aged
  parchment/map/ruled/board/plaque 9-slice materials, serif display headings,
  ink buttons/stamps, responsive 1280x720 layouts and no old flat
  `MercenaryModelPreview`/`MercenaryPortrait` widgets on active screens (real
  3D showrooms instead); 1920x1080/1600x900/1280x720 Forward+ probes and
  contact sheets are captured outside the repo (`p2_ui/v4`) and inspected,
  manual visual sign-off pending.
- First-run onboarding is a glyph-led, skippable Field Manual overlay
  (replayable from Boot, Command Post and the mission pause menu) plus
  in-mission contextual hints. Profile / Saves & Diagnostics (Boot/Command
  Post) manages the single local v4 profile with compact record lines, backup
  restore, recent journal and local-only diagnostics export; Results leads with
  a person-first outcome banner/deployed card plus concise cause/consequence,
  objectives, wounds/scars, kit status, ledger, deeds, Section Work,
  Legend-Elect and onward prompts (no XP/level/spec panels).
- Narrative voice frames Janus Company as a contracted specialist company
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
game/src/ui/                Godot scenes/scripts: Boot, visible 3-tab company shell (hub.tscn: DEPLOY/MERCENARIES/LAN) + MercenaryShowroom3D, dossier/hiring/Hall, tactical map, loading, Lobby/LobbyPanel, mission_flow, WW1 trench mission/legacy LAN mission, Results, Settings, Profile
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
