# Known Issues and Limitations (Current Early Playtest Build)

**Build:** `0.1.0-playtest.16` (see `VERSION`; the Boot screen shows the
version and short git SHA when available)
**Last updated:** 2026-12-27
**Source of truth for implemented status:** `docs/context/CURRENT_STATE.md`.

This build is an **early playtest slice**, not a complete V1 release. It is
playable solo and over local ENet LAN, but the following gaps are known.

## Next-Era (WW1) Pivot Status

- **WW1 pivot is in progress; solo trench mission is playable, co-op/Gates
  pending.** Gate 0 decisions are recorded (British/Commonwealth anchor with
  shared map reusable from either side, in-house grounded-realistic pipeline,
  heavy-simulation movement, solo-viable, 2-mission Juniper Trench slice,
  delete WW2 content as replaced, hard-reset profiles, gas deferred, `$0`
  local tools). Implemented and tested: look-dev labs/assets, pure rules/
  parity, audio runtime, animation library, perf tooling, active WW1 catalogs/
  contracts/identity, save schema v3 hard reset, the WW1 UI re-theme
  (operations-table/trench map, side badges/markers, WW1 soldier/weapon
  previews), the compiled 256 m Juniper Trench pocket world
  (`docs/lookdev/POCKET_WORLD.md`) and the WW1 trench mission runtime
  (`docs/lookdev/TRENCH_MISSION.md`). The normal local **solo** flow now plays
  the WW1 trench mission end to end (Orders/contract -> Loading -> generic
  data-driven `mission_flow` host -> configured runtime -> normalized
  objectives/XP/rewards/permadeath/journal/save -> Results) for both missions
  and both sides; direct `trench_mission.tscn` CLI probes still work.
  **Still pending/gaps:** WW1 ENet co-op mission replication (LAN currently
  routes to the temporary legacy WWII mission scene/world and
  `legacy_ww2_*` catalogs, retained for that path and legacy tests; they are
  not the default solo mission and still do not meet the new WW1 visual/audio/
  performance bar), WW1 mission data has no victory bonus field
  (`bonus_xp_percent` 0; configured bonus fields are supported on victory with
  all waves repelled), manual interactive/listening/2-PC LAN QA, external
  Gate 1 blind/manual review, full Gate 1-5 sign-off, and remaining multi-era
  migration per `docs/design/MULTI_ERA_ARCHITECTURE.md` (flow/loading/result/
  side/copy/theme seams are wired to the shared `era_profiles.json` registry/
  `EraRegistry`/`EraThemeTokens`/`EraContext` and proven by the synthetic
  `test_1918_front` fixture; active top-level catalogs, full UI palette/
  backdrop/Orders-map/StoryCopy/onboarding tokenization, identity/audio
  provider, era selector, save v4 company/per-era buckets and extra-era packs
  remain pending).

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
- **Command Post UI / loading transition:** the atmosphere-first command shell
  (Boot; Deploy/Section/Recruit/Orders/Kit/LAN tabs; Lobby; Loading; Results;
  Settings; Profile; Field Manual/onboarding) is re-themed to the WW1
  Somme/Ancre operations-table look: custom-drawn Ancre/Juniper trench-sector
  Orders map with opposing lines, No Man's Land, landmarks and side-coloured
  British/German pins/badges/legend; side chips in contract/loading/results/
  lobby panels; committed WW1 British/German soldier previews (LOD0 full/LOD1
  compact, static `UPDATE_ONCE`, unarmed relaxed showroom; Kit holds the side
  rifle with fitted arms/fingers); Brodie/Stahlhelm/trench glyphs; procedural
  trench-map backdrop/emblem; no WWII/Normandy/Cotentin copy in active UI
  scripts. Visible text-density budgets, side/map/preview and flow tests pass,
  and Forward+ probes were captured at 1600x900/1920x1080 outside the repo.
  Loading now resolves its plan/handoff scene from era profile + mission
  runtime data (WW1 solo flow -> generic `mission_flow` host -> trench runtime;
  active LAN session -> data-mapped legacy `mission.tscn`); the legacy mission
  scene is no longer the default solo mission. Manual 1080p visual/focus/
  contrast/high-contrast/reduced-motion QA, reference-hardware hidden-tab/
  loading performance checks, slow-disk timeout checks, manual pause/Esc
  mouse release/recapture QA in the normal flow and a real 2-PC LAN start
  through loading remain pending.
- **Mercenary customization/economy:** the Mercenaries/Armory tabs support
  class weapon EQUIP/CLEAR and era uniform (color swatches) / helmet/class-kit
  (glyph presets) appearance customization only; there is no inventory, skill
  tree, specialization selection or economy (the UI shows a small early-build
  look-presets note and SIGNING FEE NONE).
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
- **Equipment/economy:** no inventory, requisition/currency, loot rewards, or
  equipment mission effects. Specializations currently grant documented
  stacking +5%/+10% mission-XP bonuses with unlock visibility only; there is
  no specialization selection UI or active ability yet. Armory equips/clears
  the class-default weapon only and mission ignores meaningful equipment
  choices; appearance presets persist locally.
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
  and rollback are implemented and locally tested. Still pending: a real
  published GitHub release asset, a clean-PC installer smoke, a full
  self-update + auto-relaunch smoke against an installed copy, and
  uninstaller/repair flows. If no versioned release asset is published, the
  installer/updater falls back to the unverified `main` archive with a warning.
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
- **Save/profile management:** single local profile policy only; atomic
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

Open a GitHub issue with build `VERSION`/SHA, solo or LAN context, steps,
expected vs actual, screenshots/video if possible, and local diagnostics
(`python tools/playtest_check.py save --json` or a `--backup-out` folder).
See `docs/PLAYTEST.md` for the full manual QA checklist.
