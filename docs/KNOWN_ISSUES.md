# Known Issues and Limitations (Current Early Playtest Build)

**Build:** latest auto-published release (see
[GitHub Releases](https://github.com/andrewherubin/Janus/releases/latest); the
Boot screen shows the generated build version and short git SHA when available;
release versions are derived from git tags and are not stored in repository
files)
**Last updated:** 2026-12-30
**Source of truth for implemented status:** `docs/context/CURRENT_STATE.md`.

This build is an **early playtest slice**, not a complete V1 release. It is
playable solo and over local ENet LAN, but the following gaps are known.

## Next-Era (WW1) Pivot + Mercenary & Section Work Status

- **Phase 2 merged on main (`8582e6e`); v4 UI feedback pass implemented/tested
  on branch `ww1/ui-mercenary-models` (pending merge); Phase 3-5 and Gates pending.**
  Gate 0 decisions are recorded (British/Commonwealth anchor with shared map reusable
  from either side, in-house grounded-realistic pipeline, heavy-simulation movement,
  solo-viable 2-mission Juniper Trench slice, hard-reset profiles, `$0` local tools).
  Implemented and tested: look-dev labs/assets, pure rules/parity, audio runtime,
  animation library, perf tooling, active WW1 catalogs/contracts/identity, the compiled
  256 m Juniper Trench pocket world (`docs/lookdev/POCKET_WORLD.md`), the WW1 trench
  mission runtime (`docs/lookdev/TRENCH_MISSION.md`), and **Phase 2 active v4 company
  state/save + 3-tab UI**: schema 4 `janus-company-v1` with hard reset below v4 (clears
  saves/backups/journal; no migration), canonical company dict + synced roster view,
  deterministic transparent orders/settlement/treatment/retirement/Hall/fund/journal/
  snapshot APIs, DEPLOY (ink-on-parchment tactical map/order rows/concise Muster/
  vertical roster selector/kit drawer+side toggle/single Deploy), MERCENARIES (Roster
  Muster Roll + expanded dossier/stamp/treatment/gated retirement hold modal + ledger
  modal; Hiring free/notice mode toggle with persisted once/cycle tiered notices GBP
  40/80/140; Hall single-view tabs Hall of Fame/Roll of Honour/Veterans/Legacy),
  LAN signal board + idle/connected showroom/compact lineup/collapsed Section Coverage,
  person-first showroom Results debrief sheet, updated Boot/Loading/Profile/Settings/
  Onboarding, and legacy level/XP/class/rarity/armory/equip/refresh/lock-in removal.
  The normal local **solo** flow plays the WW1 trench mission end to end
  (Deploy/contract -> Loading -> generic data-driven `mission_flow` host ->
  configured trench runtime -> normalized v4 settlement/permadeath/journal/save ->
  Results) for both missions and both sides; direct `trench_mission.tscn` CLI probes
  still work.
- **v4 visual-first atmospheric UI + 3D showrooms + real-game backdrop fix
  (2026-12-28, supersedes the typographic-only/no-model-card pass):** Phase 2 UI is
  a simplified one-focus-per-screen full-bleed WW1 Somme treatment cohesive with mission
  screens. Backdrops reuse the actual committed mission world: `map.backdrop` metadata
  in `era_profiles.json` points `WorldBackdropCapture` at `WW1PocketWorld` (real terrain/
  strip/water/trench kit/overcast HDRI sky) and per-screen camera/lighting views; the
  world is loaded once in a hidden SubViewport, rendered into cached runtime plates, then
  freed, and `CommandBackdrop` cover-fits the plate with only a light post-grade/fog/
  haze/rain/vignette shader (`backdrop_grade.gdshader`) over real mission pixels (static/
  frozen under reduced motion or headless; neutral era-token fallback for eras without
  backdrop metadata). A real-install startup bug was fixed: capture nodes now attach via
  deferred `attach_capture_node`/start `_run` from deferred `_ready` with cleanup and
  non-headless warnings, so ready-time child setup no longer triggers `Parent node is
  busy`/null-tree capture failures and waiting screens receive the world plates.
  **High-resolution 3D mercenary showrooms** (`MercenaryShowroom3D`) are page
  centerpieces in Boot/Deploy/Roster/Hiring/Hall/Results/LAN: actual committed LOD0
  British/German soldier GLBs + side-correct SMLE/G98, guard/weary poses, transparent
  on-change SubViewports, 2x supersampling/hero target >=960 px, MSAA 4x + FXAA +
  debanding, anisotropic filtering, overcast lights and contact shadow. Compact visual
  entries use 3D busts + name + one-line role/status with hover/focus summaries and
  click/keyboard expansion; progressive disclosure hides kit details in a drawer, ledger/
  journal in a modal, hiring free/paid in a mode toggle, Hall in tabs and Section Coverage
  behind a toggle. Visible copy uses DEPLOY / MERCENARIES / LAN and company terms while
  co-op Section Work/Coverage terms stay; active screens never instantiate old flat
  `MercenaryModelPreview`/`MercenaryPortrait`/`PlatformBay` widgets (legacy components/
  tests remain in-tree unused). Headless + Forward+ 1920x1080/1600x900/1280x720 probes/
  screenshots/contact sheets (16 shots incl. Loading + 2 sheets) were captured outside the
  repo under `lookdev-shots/p2_ui/v4` (`docs/lookdev/COMPANY_UI.md`); real Boot main-scene
  run confirmed `world_plate` ready; manual visual/interactive/touch/accessibility/
  reference-GPU sign-off remains pending.
- **Still pending/gaps:** Phase 3 trench runtime consumption of resolved kit
  items/capabilities/capability revive/team relief/abandon-down/crew tasks/
  field stores/1-7 scaling/hard-modifier/field-mod hooks; Phase 4 WW1 ENet
  session protocol v4 co-op replication/authoritative Section Work state/
  per-peer settlement/reconnect/smokes (LAN currently routes to the temporary
  legacy WWII mission scene/world and `legacy_ww2_*` catalogs, retained for
  that path and legacy tests only); Phase 5 tuning/manual interactive/listening/
  accessibility/2-PC LAN/reference-GPU QA/next-era design/legacy cleanup/full
  multi-era UI tokenization; external Gate 1 blind/manual review and Gates 1-5
  sign-off. Active save is v4 only; older v3 saves are hard-reset, not migrated.

## Missing or incomplete features

- **Audio/music/SFX:** a locally generated synthetic audio pass is included
  (52 mono WAVs covering per-weapon/enemy fire, reload/bolt/empty/ADS, surface
  impacts, whiz-by, footsteps/jump/land, UI/cues, six ambient beds and muted
  music layers/stings) with Master/Music/SFX/Ambient/UI buses, pooled 2D/3D
  players, pause/focus ducking and persisted volumes/mute. The WW1 trench
  mission runtime and Feel Lab use the separate CC0 WW1 audio manifest/
  `WW1AudioRuntime` (65 events / 213 assets, 17 buses, 48 kHz, CC0 provenance);
  the legacy mission scene retains the generated synthetic pass. Neither is
  recorded voice-over/field foley, and **manual listening/spatialization/mix
  QA is still pending**.
- **Onboarding/tutorial:** a skippable 9-step first-run Field Manual overlay
  (replayable from Boot/Command Post/mission pause) and in-mission contextual
  hints are included; there is no separate guided 3D training range and manual
  onboarding visual QA is still pending.
- **Command Post UI / loading transition:** the active 3-tab DEPLOY/MERCENARIES/LAN
  company shell uses the simplified one-focus-per-screen v4 visual-first atmospheric WW1
  Somme/Ancre treatment: backdrops are runtime-captured plates from the actual
  `WW1PocketWorld` mission terrain/trench kit/overcast sky via era-profile `map.backdrop`
  views (deferred ready-safe capture, cached plates, neutral fallback, reduced-motion
  static), graded with light fog/haze/rain/vignette; high-resolution static 3D mercenary
  showrooms are centerpieces with compact 3D bust entries and progressive disclosure
  (kit drawer, ledger modal, Hiring free/notice mode toggle, Hall tabs, collapsed Section
  Coverage), over aged parchment/map/ruled/board/plaque field sheets, ink buttons/stamps
  and the custom-drawn ink-on-paper Ancre/Juniper trench-sector map. Legacy 6-tab/Recruit/
  Orders/Kit/Armory/equip/refresh flow is removed and active screens never use old flat
  model cards/2D portraits. Visible text-density budgets, showroom/backdrop/copy/flow/v4
  save/UI tests pass, with Forward+ 1920x1080/1600x900/1280x720 probes + contact sheets
  captured outside the repo (`p2_ui/v4`); manual visual/touch/focus sign-off pending.
  Loading resolves plan/handoff from era profile + mission runtime data (WW1 solo flow ->
  generic `mission_flow` host -> trench runtime; active LAN session -> data-mapped legacy
  `mission.tscn`). Manual 1080p visual/focus/contrast/high-contrast/reduced-motion QA,
  reference-hardware hidden-tab/loading performance checks, slow-disk timeout checks,
  manual pause/Esc mouse release/recapture QA and a real 2-PC LAN start through loading
  remain pending. Phase 3-5 integration/cleanup and Gates remain pending.
- **Mercenary personalization/economy:** personal mercenaries are configured by
  deterministic recruitment (free Volunteer intake + tiered paid notices),
  v4 traits/looks/origins, kit pattern/tier recipes resolved from era manifests,
  bonded field mods and company ledger economy (fees/optional/treatment/
  gratuity/pensions/cosmetic Legacy fixtures/Benevolent Fund). There is no
  levels/XP/skill tree/class system, rarity, shared stash, gear shop, armory
  equip/clear/refresh or lock-in chain. Phase 3 runtime consumption of resolved
  kit capabilities/items and Section Work mechanics remains pending; manual UI/
  progression-balance QA is pending.
- **Settings/accessibility:** Settings persists Master/Music/SFX/Ambient/UI
  volume sliders + live preview + mute-all, mouse sensitivity, invert-Y, FOV
  (65-100, ADS-scaled), fullscreen, VSync, high-contrast UI, reduced motion
  (menu fade skip + 0.35x mission motion), radio subtitles toggle and
  click-to-capture primary-key rebinding for 8 actions (Esc cancel, Reset
  Keys). Still missing: resolution/quality presets, subtitle size/background,
  UI scale, full axis/gamepad rebinding, colorblind-palette support and manual
  visual/accessibility QA.
- **Enemy AI:** local enemies use deterministic bounded aggro/leash and respect
  the allied camp safe-zone (no aggro/perception/gunfire-alert/fire inside it),
  aim-telegraph ranged attacks with accuracy/burst rules, data-driven
  infantry/leader/gunner roles, progressive discovery/suspicion/alert/engage/
  search awareness (LOS/FOV/distance/stance/motion/muzzle-flash/hearing),
  deterministic fireteams of 3-4 with shared contact callouts, bounding overwatch
  swaps, support suppression, flanking pincers, regroup/withdraw, `?`/`!`
  awareness cues, bounded accel/decel/turn-rate/grounding/spacing movement and
  counterattack waves; rigged weapons are held body-relative via two-bone arm IK
  with distance-driven blended walk/run animation. There is no NavMesh/full
  pathfinding, squad path planning, destructible cover, enemy projectile
  ballistics, or full patrol tables yet; manual playtest/balance and visual QA
  remain pending.
- **Combat rules parity:** projectiles/body zones/falloff/armor and
  host-authoritative fire/reload validation exist, and runtime co-op revive
  enforces the canonical Support-only class check, 25-health reviver cost,
  50/max-health heal cap, and sender/proximity/state validation on the host
  (`_host_validate_revive_request`/`_host_revive_player`,
  `tests/unit/mission_revive_parity_test.gd`). Full player-side incoming
  damage/armor and downed `<25%` threshold parity remain incomplete. Fire-mode
  selector/reserve-ammo pools/partial reloads are implemented; enemy projectile
  ballistics, bullet penetration and ricochet remain unimplemented.
- **Equipment/economy:** no legacy inventory/requisition/currency/loot/class-
  equipment system; the active design is personal kit patterns resolved per
  era/side plus company ledger fees/optional bonuses/treatment/gratuity/
  pensions and cosmetic Legacy fixtures/Benevolent Fund. Phase 3 runtime still
  needs to consume the full resolved kit effects/hard modifiers/field mods.
  The legacy mission scene/world (WWII 2 km map/POIs) is retained only for the
  current LAN path/net-smoke until Phase 4 WW1 co-op replaces it.
- **Objectives/content:** four WWII contracts exist across four large,
  fictionally compressed historically inspired POIs (Sainte-Mère-Église town
  square, Pointe du Hoc battery ridge, Vire rail marshalling yard, La Fière
  causeway/farmstead) on one shared 2 km x 2 km battlefield with 41 enterable
  buildings, 667 collidable props, 8,562-8,946 MultiMesh instances and 56
  authored merged low-poly landmarks (322 primitive colliders, 32,084 tris, 56
  conforming ground patches) plus purely visual ambient life (4 patrol pairs,
  12 sentries, 17 flags, 16 smoke emitters, 18 fire glows, 8 distance-gated
  lights, 2 bird flocks). Each mission inserts inside an authored 22 m allied
  forward camp (4 canvas tents, aid station, parked vehicle, mortar pit,
  weapons rack, radio mast, supply/medical stores, campfire, flag/sign route
  board, sandbag perimeter, 6 visual allied NPCs, 6 co-op spawns) with a 32 m
  enemy-free safe staging radius, and runs a distinct 7-entry local objective
  chain (5 required tactical objectives + 1 optional side objective +
  extraction) using `clear`, `recon`, `secure`, `destroy` (cache/radio/
  artillery/truck prop swap), `retrieve` (intel pickup), `defend` (8 s timed
  hold), `capture` and `extract`, per-objective local defender squads, a
  12-defender final key objective, and an optional hold-`E` three-wave defense
  at the final position with +25% XP bonus. Validation covers camp/objective
  schema, landmarks, roads/water/camp-safe/spacing clearances and legacy
  migration. **Remaining gaps:** no rescue/escort/revive objective,
  destructible physics for objective props (visual target/destroyed swap
  only), timed exfil windows, general patrol/encounter script tables, JSON
  Schema files, and manual visual/balance/2-PC LAN QA of camps/objective tours
  and new map clusters (local Forward+ probes only). Landmarks are lightweight
  merged procedural low-poly geometry; ambient sentries/patrols are static-mesh
  visual-only figures without skeletal clips. Ancient/medieval records in
  `eras.json` are data-only and explicitly deferred/non-playable; they appear
  in content validation counts but have no missions.
- **Co-op networking limits:** no matchmaking, dedicated servers, or
  mid-mission reconnect/recovery. Full gameplay replication/smoothing
  (interpolation/prediction, appearance sync, complete state restore) is
  partial: basic movement/yaw, enemy/objective/player-state snapshots, and
  host-authoritative mission/combat events exist. Disconnect and host-loss
  behavior needs broader integration tests; a real 2-PC LAN sign-off has not
  been completed. The Lobby screen does not yet explicitly explain that
  mid-mission reconnect is unavailable.
- **Updater/installer validation:** hidden-window check/apply/relaunch,
  async status/progress, versioned release build/verify (ZIP + manifest +
  SHA-256 checksums), updater/installer release-artifact preference, backup,
  and rollback are implemented and locally tested. Versioned release assets are
  now published automatically on merge to `main` when all CI checks pass (the
  `release` job in `.github/workflows/ci.yml`), so the verified update/install
  path is available for `v<version>` tags. No release version is stored in
  project files: each merge derives the next playtest suffix from the highest
  existing release tag (`tools/release_version.py`), builds the package with a
  generated `VERSION`, and never commits to `main`. The updater/installer
  resolve the latest release tag from the GitHub Releases API
  (`releases/latest`). The job retries transient GitHub API errors (such as an
  intermittent HTTP 500 while publishing) with backoff before failing. If a
  concurrent merge already published the derived tag, the job skips publishing
  with a notice rather than overwriting it. Still pending: a clean-PC installer
  smoke, a full self-update + auto-relaunch smoke against an installed copy, and
  uninstaller/repair flows. If no versioned release asset is published for a
  given version, the installer/updater falls back to the unverified `main`
  archive with a warning.
  The checked-in `site/Janus-Setup.exe` must be rebuilt whenever
  `tools/installer/Installer.cs` changes (see `docs/RELEASE_CHECKLIST.md`).
- **Performance/visual QA:** the 2026-12-27 LOD/culling pass adds lightweight
  low-poly scatter proxies for all 18 CC0 glTF scatter models and hedgerow
  boundaries (MultiMesh primitive load cut ~50x), building/prop visibility
  ranges and small-prop shadow culls, distance-gated practical/interior lights,
  per-site visibility hysteresis (630 m visible / 560 m stream; far sites hide
  nodes and disable colliders without rebuilding), terrain/overlay/sky shader
  reductions, SSAO off by default in the mission Environment (project SSAO
  quality 1; PBR/AO maps carry contact shading), 20 Hz HUD/enemy-rig updates,
  cached enemy LOS/cover probing, throttled far enemies, lightweight ambient
  soldiers with 1/frame spawns, and view/proximity-gated `BattlefieldRules`
  `step_subset` simulation (far/unseen hotspots sleep; deterministic host
  snapshots stay compatible). Local GTX 1070 Ti Forward+ probes measured
  ~52M -> ~0.9M MultiMesh primitives/frame; at 1920x1080 windowed live
  gameplay averaged ~11.5 ms staging (~87 fps), ~9.0 ms crossroads (~111 fps),
  ~13.1 ms rural (~77 fps), ~17.1 ms close-combat POI center (~59 fps, p95
  ~24.6 ms under concurrent test load) and ~20 ms at the 40 m overview
  (~50 fps); the 2560x1440 default fullscreen probe measured ~14-20 ms on
  typical stations. Map polish also adds mesh-consistent 2 km terrain grounding
  (water-carve protection), feathered conforming ground/road overlays, merged
  road meshes with junction caps, rural detail layers and 667 solid colliders /
  8,562-8,946 MultiMesh instances, plus the 2026-12-27 map-liveliness pass:
  56 deterministic authored merged low-poly story clusters (32,084 tris, 322
  primitive colliders, 56 conforming ground patches) and purely visual ambient
  life (4 two-soldier road-verge patrol pairs, 12 sentries, 17 animated flags,
  16 smoke emitters, 18 fire glows, 8 distance-gated shadowless lights, 2 bird
  flocks; all-node particles max 834 <=1,200). **Still pending/open:** manual reference-
  hardware 1080p soak/visual QA, 40 m downward overview ~50 fps at 1080p,
  ~0.35 s one-time hitch when a remote POI first streams in full dressing,
  runtime graphics-quality presets/debug overlay/frame-time CI gate, visual
  review of the low-poly scatter/prop/cluster silhouettes at gameplay
  resolution, and skeletal walk/idle animation for ambient sentries/patrols
  (simple bob/turn only) plus no livestock/aircraft.
  Remaining polish limits are feathered overlays rather than a true runtime
  terrain splat/alpha layer at extreme grazing close-ups, simplified boxy
  bunker/rail geometry, flat procedural water shading up close, and simplified
  terrain/field material variation. Menu platform previews render statically
  with `UPDATE_ONCE` on change and hidden tabs disable preview viewports;
  reference-GPU menu/loading profiling, manual visual/focus/contrast QA of the
  new tabs/contracts map/loading, slow-disk timeout and a real 2-PC LAN start
  through loading remain pending.
- **First-person viewmodel limits:** first-person arms now come from a cached
  arm/hand-only skinned extraction of the selected mercenary's rigged GLB
  (same 24-bone skeleton/skin/PBR maps, two-bone IK grip pose and palette/
  skin/glove shader) and the five `view_*` guns are detailed gun-only PBR
  meshes; the old baked procedural arm blocks were removed. Remaining limits:
  the source rigs have no finger bones, so hands are rigid posed skinned hands
  rather than articulated finger-wrapped grips; full-ADS scoped rifle hides
  the viewmodel behind the optical overlay instead of rendering through a
  modeled scope; manual reference-hardware 1280x720/1600x900 visual QA remains
  pending.
- **Save/profile management:** active save schema v4 `janus-company-v1` (hard reset below v4 clears older saves/backups/journal with no migration); single local profile policy only; atomic
  writes/automatic backup recovery and the in-game `Profile / Saves &
  Diagnostics` screen (paths, load status, backup restore, new/delete profile,
  tutorial re-arm, diagnostics export, recent journal) exist. Multiple
  profiles are not implemented; `tools/playtest_check.py save` remains
  available for offline recovery.
- **Diagnostics/runtime flags:** local file logging, save diagnostics and the
  in-game Profile / Saves & Diagnostics local JSON export exist; there is no
  in-game debug overlay, runtime flags parser, or broader corrupt-content/
  network/install error UI. The repo has no telemetry/cloud support, and none
  should be added.

## Behavioral quirks / workarounds

- **Corrupt save:** close the game, back up `%APPDATA%\Godot\app_userdata\Janus`,
  then run `python tools/playtest_check.py save --save-dir <folder> --recover`
  (restores the newest valid `save.json.bak.*`/`save.bak.*` and preserves the
  corrupt file as `save.json.corrupt-<timestamp>`). If no valid backup exists,
  rename `save.json` to start a fresh profile.
- **Update cancelled because of local git changes:** commit/stash your edits,
  or run `update.cmd -Force` to overlay the update without resetting git (the
  updater backs up overwritten files and rolls back on failure).
- **No visible console during update/play:** launch via the desktop shortcut
  or `Play Janus.cmd`; `update.cmd`/`install.cmd` are visible developer
  wrappers by design. If a stale console appears, run `update.ps1
  -RefreshShortcutOnly` to refresh the shortcut and wrapper.
- **No versioned release asset:** the installer/updater reports the fallback
  and downloads the main archive; this path has no archive checksum. Prefer a
  published release build when available.

## Reporting bugs

Open a GitHub issue with build version/SHA, solo or LAN context, steps,
expected vs actual, screenshots/video if possible, and local diagnostics
(`python tools/playtest_check.py save --json` or a `--backup-out` folder).
See `docs/PLAYTEST.md` for the full manual QA checklist.
