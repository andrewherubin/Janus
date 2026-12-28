# AGENTS.md - Rules for Coding Agents

This is the canonical contract for any human or AI agent changing this repo.
Read it fully before editing. If instructions conflict, the stricter rule wins.

## Read First

1. `README.md` - project scope and current entry points
2. `docs/context/CURRENT_STATE.md` - what is actually implemented vs planned
3. `docs/context/INVARIANTS.md` - unbreakable game rules
4. `docs/ARCHITECTURE.md` - module boundaries and dependency direction
5. `docs/context/COMMANDS.md` - exact local and CI commands
6. `docs/context/STATE_OWNERSHIP.md` and `docs/context/CHANGE_MAP.md`
7. `docs/design/MERCENARY_AND_SECTION_WORK.md` and
   `docs/design/PLAYTEST_ROADMAP.md` - **signed-off canonical Mercenary &
   Section Work redesign (no levels/XP/classes/rarity/shared stash/gear shop;
   personal kit patterns resolved by era manifests; Section Work co-op; v4
   company save) and the current playtest roadmap** which supersedes
   `docs/V1_AUDIT.md` / `docs/V1_BACKLOG.md` planning for this phase (V1 docs
   remain historical gap/audit references)
8. `docs/design/NEXT_ERA_CARRYOVER.md`, `docs/design/WW1_QUALITY_STANDARDS.md`,
   `docs/design/WW1_VERTICAL_SLICE.md`, `docs/design/ww1_standards.json`,
   `docs/design/MULTI_ERA_ARCHITECTURE.md`,
   `docs/design/MULTI_ERA_DROP_IN_GUIDE.md`, and `docs/spikes/` - adopted WW1
   next-era standards, multi-era architecture contract, carryover ledger,
   build order and spike evidence

## Next-Era (WW1 First, Multi-Era Always) Standards (Binding)

The project is pivoting its first era from WW2 to **WW1 Western Front (1916
Somme/Ancre sector)**. Janus is a contracted specialist company that takes
contracts in different places and times; WW1 is the **first era, not the only
era**. Future eras must be data/asset packs sharing the company, UI shell,
flow, saves/economy, contracts, mission-runtime registry and theme system
(`docs/design/MULTI_ERA_ARCHITECTURE.md`). Shared components must not hardcode
era ids, copy, side labels/colors, mission scenes, asset paths or save schema
assumptions; new eras add a profile in `game/data/era_profiles.json` + era pack
data/assets/tests and run the drop-in checklist. Synthetic test eras live only
in test fixtures, never production data. The current shipped WW2 build remains
the working playtest prototype until WW1 replacements pass the gates; do not
describe WW1 as implemented before code/assets/tests exist. All new-era work
must obey:

- **Carryover:** invariants, deterministic rules/parity, host authority, local
  saves, `$0` recurring cost, named-person/roster/permadeath/contract patterns,
  release/update tooling and asset governance carry forward. For the current
  playtest phase the signed Mercenary & Section Work design supersedes the
  inherited levels/XP/specialization/class/rarity/shared-stash/gear-shop layer
  (see `docs/design/MERCENARY_AND_SECTION_WORK.md` + `PLAYTEST_ROADMAP.md`);
  WW2 maps, POIs, mission chains,
  camps, procedural hero art, 24-bone character GLBs, procedural gun OBJs and
  generated synthetic audio are retired for the new era (archive, do not
  polish).
- **Quality/LOD limits:** numeric limits live only in
  `docs/design/ww1_standards.json` (validated by `tools/validate_standards.py`
  in `python tools/dev.py verify`). Key bar: reference GTX 1070 Ti at 1080p
  60 fps High, <=13.5 ms typical GPU; compiled 0.5 m terrain with opaque baked
  splat maps (<=8 samples, no fragment fbm/transparent ground overlays);
  authored PBR characters with 50-65 bones/30 finger bones, LOD chain
  (LOD0 25-35k tris, hard cap 40k, <=4 material slots); hero glTF weapons
  (LOD0 25-38k tris, hard cap 45k, named moving parts/sockets, <=2 material
  slots) with dedicated rigged FP arms (8-12k tris); AnimationTree/IK with
  pure-rules timing and event-driven FX/audio; 48 kHz layered CC0/PD audio
  (<=60 MB, Master <=-1 dBTP, directional/occluded/reverb zones); CC0/PD
  provenance manifests for every committed external asset (CC-BY requires
  written approval; no BBC RemArc/Sonniss/unverified packs; no paid cloud/paid
  services/new runtime deps).
- **Gates before scale:** record Gate 0 decisions in `WW1_VERTICAL_SLICE.md`,
  then pass Gate 1 Look-Dev Lab and Gate 2/3 hero benchmarks + Rifle Feel Lab
  before UI rewrite, broad content or 2 km map work. Never claim a milestone is
  done without code/tests and the relevant gate sign-off.

## Truthful Implementation Status

- **Implemented and tested:** pure-Python rules/core, content loaders, local
  save/logging services, app screen state machine, deterministic in-process
  multiplayer session rules, pytest suites, the deterministic harness, and the
  branch-coverage gate (>= 95% over `game/src`); plus the runnable Godot 4.8
  project, menu loop, playable 3D mission loop on a shared 2 km historically inspired
  battlefield with four large POIs, imported/generated 3D models and CC0 PBR assets, real ENet LAN
  session flow, GDScript test suite, ENet smoke, hidden-window updater/relaunch,
  versioned release build/verify + checksum/manifest-verified
  installer/updater flow with backup/rollback, local QA/save diagnostics helper
  (`tools/playtest_check.py`), first-run Field Manual/contextual help + Profile
  / Saves & Diagnostics, combat fire modes/reserve reloads + progressive enemy
  discovery, fireteam coordination, local role/cover/suppression AI and stable
  rigged weapon grip/arm IK, and a locally generated audio pass (buses/pools/ambient/music/
  cues + persisted volume/FOV/invert-Y/fullscreen/VSync/high-contrast/reduced-
  motion/subtitles/keybinding settings), and truthful playtest/release docs.
- **Not implemented (yet):** full ENet gameplay replication/reconnect,
  NavMesh/pathfinding squad route planning, authored enemy combat animation clips,
  matchmaking, equipment/inventory economy,
  Phase 3 WW1 runtime Section Work/kit integration, Phase 4 WW1 protocol v4
  co-op replication/reconnect, full player-side incoming armor/downed threshold
  parity, resolution/quality/UI-scale/subtitle-style/full-axis settings depth,
  recorded foley/voice-over audio and manual listening QA, separate 3D training
  range, runtime flags, debug overlay, JSON Schema files, and GDScript/Godot
  coverage tooling. See `docs/KNOWN_ISSUES.md` and `docs/V1_BACKLOG.md` for
  current status.
- **Next-era WW1 pivot + Mercenary & Section Work redesign (Phase 0 merged;
  Phase 1A/1B pure rules/data merged; Phase 2 active v4 state/save/3-tab
  atmospheric UI merged on main `8582e6e`; post-playtest v4 UI feedback pass
  implemented/tested on branch `ww1/ui-mercenary-models`, pending review/merge;
  Phase 3 runtime, Phase 4 WW1 co-op and Phase 5 cleanup pending; Gates 1-5
  unsigned):** seven feasibility spikes, Gate 0 decisions and binding
  quality/LOD/carryover standards are committed under `docs/spikes/` and
  `docs/design/`; the **signed-off Mercenary & Section Work redesign**
  (`docs/design/MERCENARY_AND_SECTION_WORK.md`, headline values in
  `docs/design/ww1_standards.json` `mercenary_section_work`) and **current
  playtest roadmap** (`docs/design/PLAYTEST_ROADMAP.md`) replace levels/XP/
  classes/rarity/capacities/shared stash/gear shop with personal mercenaries
  (max 3 traits, max 2 bonded mods, kit pattern/tier recipe resolved by era
  manifests, v4 `janus-company-v1` save with hard reset below v4 and no
  migration, tiered recruitment, deeds/Legend/Hall/Roll of Honour), Section
  Work co-op rules (soft labels, crew tasks/generic fallbacks/field stores,
  team relief/abandon-downed, capability revive, 1-7 count/lane/frontage/site
  scaling, host-authoritative protocol v4) and a 3-tab shell with visible
  labels `DEPLOY` / `MERCENARIES` / `LAN` (internal id `section` stable).
  Phase 0 control/guidance/reload fixes and test-loop speedup are merged on
  main (`643d80b`). Phase 1A company/mercenary/recruitment/deeds/v4-save and
  Phase 1B kit-pattern/era-manifest/Section Work pure Python + GDScript parity
  rules/catalogs/validators are implemented and tested and feed active Phase 2
  state/UI; legacy `core/roster.py`/`core/progression.py`,
  `progression_rules.gd`/`roster_rules.gd`, hidden contract flags/level
  multiplier, `MercenaryData` legacy fields and old Armory/equip/refresh/
  lock-in UI paths are deleted/removed. Phase 2 active path: v4
  `GameState`/`SaveService` with canonical company dict + synced roster view,
  deterministic seeded transparent orders/settlement/treatment/retirement/Hall/
  fund/journal/snapshot APIs; simplified visual-first 3-tab hub with compact
  header/ledger/era summary, `MercenaryShowroom3D` high-resolution real LOD0
  WW1 soldier/rifle showrooms as page centerpieces (transparent static
  on-change SubViewports, MSAA 4x/FXAA/debanding/anisotropic, overcast lights +
  contact shadow, full/bust framing), compact 3D bust entries + hover/focus
  summary + click/keyboard-expanded dossier, and progressive disclosure: DEPLOY
  Operations Board/ink order rows + concise Muster + vertical roster selector +
  kit drawer/side toggle + single Deploy; MERCENARIES Roster Muster Roll +
  expanded dossier/stamp/treatment/gated retirement hold modal + ledger modal,
  Hiring free/notice mode toggle with persisted once/cycle GBP 40/80/140
  notices, Hall single-view tabs Hall of Fame/Roll of Honour/Veterans/Legacy;
  LAN signal board + idle/connected showroom/compact lineup/collapsed advisory
  Section Coverage; Boot showroom + compact Command Post menu; person-first
  showroom Results debrief sheet. Copy uses MERCENARIES/company terms (Muster
  Roll/Mercenary Ledger, Company Memorial, Mercenary Administration, Contracted
  Specialist Company, visible Silk Company Scarf); co-op Section Work/Coverage
  kept; active screens never instantiate old flat `MercenaryModelPreview`/
  `MercenaryPortrait` widgets (legacy components/tests remain unused). A
  visual-first full-bleed atmospheric WW1 Somme treatment reuses the real
  mission pocket-world terrain/kit/sky through era-profile `map.backdrop`
  metadata (`WorldBackdropCapture` -> cached world plates -> `CommandBackdrop` +
  light `backdrop_grade.gdshader` post-grade; neutral era-token fallback for
  eras without metadata/headless; procedural aged parchment/map/ruled/board/
  plaque field sheets, serif display typography, ink buttons/stamps, responsive
  1280x720 layouts; era-profile copy/tokens preserved including synthetic
  `test_1918_front` panel). **Real-game backdrop startup fix:** capture nodes
  attach deferred (`WorldBackdropCapture.attach_capture_node`) and start `_run`
  from deferred `_ready`, clearing latches/recording failures/warning
  non-headless, so ready-time screen child setup no longer fails with `Parent
  node is busy`/null-tree capture and real installs get world plates instead of
  the fallback gradient; covered by unit regression, probe ready-timing scenario
  and real Boot main-scene check. Evidence: headless + Forward+ 1920x1080/
  1600x900/1280x720 v4 probe screenshots/contact sheets/JSON reports under temp
  `lookdev-shots/p2_ui/v4` (16 shots incl. Loading + 2 sheets, real world-plate
  backdrops) via `lookdev/ui_probe/company_ui_probe.gd`;
  `docs/lookdev/COMPANY_UI.md`; Python/GDScript test suites, coverage gate,
  ENet smokes; manual visual/touch/focus/accessibility sign-off remains
  pending. The WW1 Juniper Trench pocket world/runtime/video/audio/guidance
  features built on main remain; the normal local solo flow still plays
  `trench_mission.tscn` through Loading -> generic mission flow host -> v4
  settlement -> Results. **Pending:** Phase 3 trench runtime consumption of
  resolved kits/capability revive/team relief/crew tasks/scaling/hard-modifier/
  field-mod effects; Phase 4 ENet session protocol v4 WW1 co-op replication/
  authoritative Section Work state/per-peer settlement/reconnect/smokes (legacy
  `mission.tscn`, `legacy_ww2_*`, protocol v3 remain only for the current LAN
  path/net-smoke until replaced); Phase 5 tuning/manual interactive+listening+
  accessibility+2-PC LAN+reference-GPU QA/next-era design/legacy cleanup/full
  multi-era tokenization; external Gate 1 review/sign-off and Gates 2-5 remain
  pending.
- `game/src/ui/`, `game/src/rules/`, `game/assets/models/`, and
  `project.godot` contain real implemented files. Do not replace real
  `.gd` files with stubs or documentation to simulate implementation.
- Never describe a milestone as complete in docs/PRs unless the code exists and
  the relevant tests pass.

## Repository Map

```
game/src/core/              pure deterministic rules (stdlib only)
game/src/content/           JSON content loaders/validators (stdlib only)
game/src/platform_services/ local save + logging (stdlib only)
game/src/net/               pure-Python session state machine (stdlib only) + Godot ENet session wrapper
game/src/app/               screen flow model + Godot runtime services/scenes
game/src/ui/                 Godot scenes/scripts (Boot, 3-tab Hub, Lobby/LobbyPanel, Loading, mission_flow, WW1 trench mission/legacy LAN mission, Results, Settings, Profile)
game/src/rules/             GDScript rules/data classes for the Godot runtime
game/assets/models/         Generated 54-model OBJ + MTL 3D asset set
game/assets/environment/    Committed CC0 PBR environment textures/models
game/assets/characters/     Committed CC0 rigged character GLBs
game/assets/audio/          Generated diagnostic WAV SFX/music/ambience
project.godot               Godot 4.8 project root (main scene: Boot)
game/data/                  validated JSON content (eras, weapons, enemies, maps, missions)
game/tests/unit/            isolated unit tests
game/tests/integration/     cross-module tests using real files via tmp_path
game/tests/harness/         deterministic multiplayer scenario harness
tools/                      dev CLI, validators, asset generators, release builder, QA helper, installer source
site/                       GitHub Pages download page + rebuilt Janus-Setup.exe
docs/                       design, ADRs, playtest/known-issues/release docs, required context files
```

## Non-Negotiable Conventions

### Behaviour and architecture
- Follow `docs/context/INVARIANTS.md`: permadeath, no regeneration,
  host-authoritative state, friendly fire disabled, local saves only, $0
  recurring cost.
- `core` may import only stdlib + `core`. `content`, `platform_services` may
  import only stdlib. `net` may import stdlib + `core`. `app` may compose
  internal layers. Do not add third-party runtime dependencies.
- Do not create packages that shadow Python stdlib modules (e.g. `platform`).
- All core rules must stay deterministic and engine-independent. Inject/seed RNG.
- No placeholder production functions/classes (`pass`, `...`,
  `NotImplementedError`). Implement the behaviour or keep the change on an
  unmerged branch.
- No Markdown prose in `.py`, `.gd`, `.json`, or other code/data files. Design
  documents belong in `.md` files under `docs/`.

### Style
- Python 3.13+, `from __future__ import annotations`, type hints on public APIs.
- Prefer dataclasses and small pure functions.
- Core/library code logs through `platform_services.logging.Log`, not `print`.
  CLI entry points (`tools/dev.py`, harness) may use `print` for output.
- JSON files are UTF-8, LF line endings, valid JSON.
- Keep edits scoped; do not rewrite unrelated files or docs.

### Tests
- Every behaviour change needs unit/integration tests; every bug fix needs a
  regression test.
- Python tests must be deterministic: seeded `random.Random`, fake time if
  needed, no sleeps, no real network, no dependency on a Godot install.
- GDScript tests and net-smoke require a local Godot 4.8 install or the
  `GODOT_BIN` / `--godot` override; CI downloads pinned Godot 4.8.
- Use `tmp_path` for save tests; never write into the repo during tests.
- Content changes must still pass `python tools/dev.py verify`.
- Coverage gate: `python tools/dev.py coverage` measures branch coverage over
  `game/src` using `.coveragerc` and fails below **95%**. New behaviour needs
  tests that keep the gate green; never lower `fail_under` to make a PR pass.

## Required Workflow

1. `git status` and read current context; do not build on uncommitted changes
   you did not inspect.
2. Implement the smallest complete, functional slice.
3. Add/update tests, including enough coverage for new branches.
4. Update context docs affected by the change, at minimum
   `docs/context/CURRENT_STATE.md` and `docs/context/CHANGE_MAP.md` when
   features/structure change.
5. If the change affects user-facing install/play/update flow, visuals shown on the web/download page, or public project status, update GitHub Pages / site artifacts in the same PR when relevant (`site/index.html`, `site/Janus-Setup.exe`, icons/assets, README links). Keep the Pages/download experience truthful.
6. During iteration, run scoped checks (see `docs/design/TEST_LOOP_SPEEDUP.md`):
   ```bash
   python tools/dev.py verify
   python tools/dev.py quick --changed
   python tools/dev.py test --changed
   python tools/dev.py godot-test --changed --parallel 4
   python tools/dev.py impact --changed
   ```
   `test`/`coverage`/`godot-test` default to parallel tasks (`--parallel auto`,
   capped 8 Python / 4 Godot workers; pass `--parallel 1` for serial output);
   `test --changed`/`godot-test --changed`/`quick` map changed paths against
   `--base` (default merge-base with `origin/main`/`main`) to focused tests;
   `docs/design/TEST_LOOP_SPEEDUP.md` documents the transparent mapping and
   full-fallback rules. `test` and `coverage` are not both needed: `coverage`
   runs the full Python suite once under the branch gate.
   Before merge, run locally and require exit code 0:
   ```bash
   python tools/dev.py verify
   python tools/dev.py coverage
   python game/tests/harness/test_multiplayer.py
   ```
   With Godot 4.8 for Godot/net changes:
   ```bash
   python tools/dev.py godot-test
   python tools/dev.py net-smoke --auto
   python tools/dev.py net-smoke --auto --mode mission
   ```
7. Commit with sign-off (`git commit --signoff`), open/use a PR, and wait for
   required check `ci-required` to pass. Do not bypass branch protection.

## Definition of Done (Do Not Merge Unless All Are True)

- [ ] Behaviour matches a design doc or explicit decision; no undocumented scope.
- [ ] Code is implemented, not stubbed or doc-only, and follows layer rules.
- [ ] Tests cover new behaviour and regression cases; all tests pass.
- [ ] `python tools/dev.py verify` passes (compile, guardrails, content).
- [ ] Scoped `python tools/dev.py test --changed` / `quick` checks were used
      during iteration; `python tools/dev.py coverage` passes the full Python
      suite once (branch coverage >= 95% on `game/src`) before merge.
- [ ] Multiplayer harness scenarios pass when net/session logic is touched.
- [ ] Godot GDScript tests pass when Godot code/tests change.
- [ ] Real headless ENet smoke (lobby and mission) passes when net code changes.
- [ ] `CURRENT_STATE.md` and `CHANGE_MAP.md` reflect reality.
- [ ] No secrets, telemetry, paid services, cloud storage, or new runtime deps.
- [ ] CI required check `ci-required` is green on GitHub (includes `coverage`).

If a task is partial, leave it unmerged or clearly behind a documented
"not implemented" status; never present plans as finished work.
