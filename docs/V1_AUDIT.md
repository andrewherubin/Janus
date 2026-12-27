# Janus V1 Audit

**Status:** Audit complete; refreshed truth pass 2026-12-27; findings drive `docs/V1_BACKLOG.md`
**Audit date:** 2026-12-26 (historical baseline); truth-pass refresh 2026-12-27
**Baseline:** original audit `main` at commit `11a4ef8` (VERSION `0.1.0-playtest.9`); truth pass `main` at `562395f` (`VERSION 0.1.0-playtest.16`) plus merged PRs #160 (release/QA/docs), audio/settings/accessibility and the 2 km historical map expansion.
**Method:** static code/content/doc review, automated test inventory, CI/asset/tooling inspection plus local Python/GDScript/ENet-smoke/release/Windows-script fixture runs for the truth pass and merged follow-up PRs. No real-window visual QA on reference hardware, physical mouse playtest, manual listening/mix test of the synthetic audio pass, or real 2-PC LAN test has been completed; those remain pending as recorded in `docs/PLAYTEST.md` and `docs/V1_BACKLOG.md`.

> **Historical note:** the findings below describe the 2026-12-26 baseline.
> Many were partially or substantially addressed by merged work through
> `562395f`. See **Truth-Pass Refresh (2026-12-27)** immediately below for
> current per-finding status and evidence; `docs/V1_BACKLOG.md` carries
> per-item checkboxes/status. The original audit findings are kept for
> historical context and are not current claims.

## Truth-Pass Refresh (2026-12-27)

Current baseline: merged `main` after era characters (#157), combat/AI (#158),
onboarding/help/Profile diagnostics (#159), release/updater/QA truth docs (#160)
and the audio/settings/accessibility pass (VERSION `0.1.0-playtest.16`). The
game is a **playable early playtest slice**, not V1-complete. Remaining manual
validation is tracked in `docs/PLAYTEST.md` and `docs/RELEASE_CHECKLIST.md`;
user-facing gaps are in `docs/KNOWN_ISSUES.md`.

| Original finding | Current status (2026-12-27) | Evidence / remaining gap |
|---|---|---|
| AUD-01 safe insertion/staging/phase flow | **Partial** | Data-defined insertion/staging/objective/extraction anchors, staging clusters/signs, briefing overlay, bounded enemy aggro; no explicit mission phase state machine, safe-zone damage/trigger gating, or fade/warp/exfil sequence (V1-010..015 open). |
| AUD-02 living battlefield feel | **Partial** | Shared 2 km historically inspired elevation battlefield with 4 large POIs/weather presets, 41 enterable buildings, 667 colliders, 8,567-8,951 MultiMesh instances, feathered conforming overlays, merged road/junction meshes, rural density layers, CC0 PBR environment assets, deterministic ambient two-sided squads/firefights/tracers/smoke/searchlights/patrols + host snapshots, 4 historically inspired mission contracts, and synthetic weather-driven ambient beds + synchronized distant battle one-shots; missing flares/aircraft, recorded foley/VO, placed emitters, polish of overlays-vs-runtime-splat at extreme close-ups, boxy bunker-rail forms, flat water shading and manual GPU/audio QA (V1-022..029 partial; V1-030 done; V1-031..035 partial/manual). |
| AUD-03 no audio/music/SFX | **Substantially addressed; manual listening QA pending** | 52 locally generated synthetic WAV assets, `AudioRules` + `AudioManager` buses/pools/loop fades/ducking, mission/menu/ambient/music/cue hooks, `RADIO: ...` subtitle lines with toggle, and persisted Master/Music/SFX/Ambient/UI volumes + mute implemented/tested (V1-030 done). Remaining: synthetic waveforms are not recorded foley, no VO/spoken barks, no insects/birds/radio-static beds or placed emitters, and manual listening/spatialization/mix QA pending (V1-031..035 partial). |
| AUD-04 combat/AI prototypes | **Partial** | Real projectile ballistics (speed/gravity/drag/travel-time swept hits), recoil/spread/ADS, shotgun pellets, body-zone damage, range falloff, data-driven fire modes (`single`/`burst`/`auto`) + reserve pools/partial reloads, telegraphed deterministic-accuracy enemy bursts, bounded local aggro/leash, counterattack waves, deterministic role profiles (infantry/leader/gunner), perception states, local cover peek/advance/regroup/withdraw + suppression, host-authoritative Support-only paid co-op revive, and movement/crouch/jump/view-motion; **missing** NavMesh/pathfinding, multi-unit squad pathing, destructible cover, enemy projectile ballistics/bullet penetration, full player-side incoming armor/downed threshold parity, equipment effects, manual feel/balance QA (V1-040..049). |
| AUD-05 invariants not enforced in runtime | **Partial** | VERSION handshake + late-join rejection fixed/tested; host-authoritative fire/reload/projectile damage/objective/defense/revive RPCs implemented (revive validates sender/Support class/alive reviver/downed target/proximity/cost and applies canonical `REVIVE_HEALTH_COST`/heal cap via `tests/unit/mission_revive_parity_test.gd`); friendly fire/permadeath/no-regen core tests pass. **Gap:** host validation for remaining RPCs/negative tests incomplete (V1-082); disconnect/host-loss behavior lacks dedicated integration tests (V1-081/088 open); player-side incoming armor/downed threshold parity remains (V1-042 open). |
| AUD-06 no progression/economy loop | **Partial** | Contract-scaled XP rewards, player XP/levels, specialization XP-bonus unlocks, Results breakdown, persisted/claimed reward summaries and parity fixtures implemented/tested. **Gap:** equipment/inventory/requisition/loot economy and equipment mission effects/specialization selection remain unimplemented (V1-063 open). |
| AUD-07 shallow disconnected content | **Partial** | 4 WWII missions across 4 large historically inspired POIs on one shared 2 km map (41 enterable buildings), allied forward camps + safe staging, distinct 7-entry varied local objective chains (`clear`/`recon`/`secure`/`destroy`/`retrieve`/`defend`/`capture` + optional side + `extract`), local per-objective defender squads + 12-defender final key garrison, contract->mission binding, final defense data blocks; **remaining** rescue/escort objectives, generalized encounter scripts/patrol tables, JSON schemas, manual visual/balance QA; ancient/medieval remain deferred data only (V1-004/046/060/065). |
| AUD-08 arcade/prototype visuals | **Partial** | Forward+ renderer (ADR-0005), generated weathered PBR textures + character PBR sets, committed CC0 environment models/assets, terrain elevation/seam, weather/sky/fog/particles/decals, procedural+rigged character animation/hand-held weapons, enterable buildings; manual reference-GPU visual/performance QA still pending (V1-020/021/028 done; V1-022..029 partial/QA). |
| AUD-09 thin UX/onboarding/settings/accessibility | **Partial** | Rigged CC0 era-pool 3D characters/static unarmed portraits in menu/recruit screens, atmospheric operations-table UI declutter pass (procedural glyphs, richer backdrop, visual swatches/meters/pips, map-forward contracts, selected-item drawers, minimal-until-connected lobby, centered loading, compact Results/Settings/Profile/Boot, glyph-led onboarding, visible text-density budgets), compact HUD, skippable Field Manual/contextual hints, Profile / Saves & Diagnostics, and persisted volumes/mute, sensitivity, invert-Y, FOV, fullscreen, VSync, high-contrast UI, reduced motion (0.35x mission motion), radio subtitles and primary-key rebinding; **missing** separate 3D training range, resolution/quality presets, subtitle size/background, UI scale, colorblind palette, full axis/gamepad rebinding and manual 1080p visual/accessibility QA (V1-067/072..079/099 open/partial). |
| AUD-10 partial/unvalidated multiplayer | **Partial** | Real ENet lobby/join/version-check/lock-in/start, late-join rejection, host-authoritative mission/combat/objective RPCs and snapshots, automated lobby+mission smokes; **missing** full replication/interpolation/prediction, appearance sync, reconnect (deferred by ADR-0003 but lobby copy not clear), multi-client mission soak, manual 2-PC LAN sign-off (V1-081..088). |
| AUD-11 updater gaps | **Substantially addressed; manual smoke pending** | Hidden-window async check/apply/relaunch, progress/status/stale-timeout handling, versioned release ZIP+manifest+`SHA256SUMS.txt`, updater/installer checksum+manifest verification, backup/rollback of overwritten files, dirty-git guard/`-Force`, no `git reset --hard`, documented main-archive fallback with warning, local saves untouched. Pending: real published release asset, clean-PC install and installed-copy self-update/relaunch/rollback smoke, uninstall/repair (V1-090 done; V1-091..094 partial). |
| AUD-12 distribution/save/recovery polish | **Partial** | Deterministic release builder/verifier + installer/updater release consumption + rebuilt `site/Janus-Setup.exe`; truth-first site/download docs; local `tools/playtest_check.py save/release/checks/checklist`, save backup/recovery; in-game Profile / Saves & Diagnostics (paths, load status, backup restore, new/delete profile, tutorial re-arm, local diagnostics JSON export, recent journal) and single-profile policy. **Missing:** published release assets, clean-PC install/uninstall/repair smoke, installed-copy self-update smoke, measured min-spec/perf baseline (V1-091..093/095 partial; V1-068 docs done). |
| AUD-13 mission.gd monolith | **Partial** | Data/terrain/layout/runtime helper modules exist (`ContentService`, `MissionLayout`, `TerrainHeight`, `BattlefieldRuntime`, asset libraries), but `game/src/ui/mission.gd` is still ~11.1k lines and owns world/site/combat/net/HUD glue (V1-018 open). |
| AUD-14 QA/CI/test gaps | **Partial** | Strong Python pytest (637 tests, 96.68% branch coverage gate) + deterministic harness + GDScript suite (445 tests/54 files incl. UI text-density/visual helpers, audio/settings/combat/fireteam-AI/revive-parity/onboarding/map-grounding) + real headless ENet lobby/mission smokes + structural asset/world/perf-budget tests + release build/verify + Windows `windows-scripts` CI job (PowerShell parse, installer compile, tool tests incl. Windows updater fixture rollback/fallback) + local QA helper. **Missing:** GDScript lint/format/coverage tooling, gameplay input replay, long-session soak/memory checks, measured frame-time/GPU baseline, manual 2-PC LAN/GPU/audio/visual QA (V1-027/086/096/097/099 open/partial). |
| AUD-15 doc drift | **Mostly fixed in docs; residual code comments** | README/V1_AUDIT/V1_BACKLOG/CURRENT_STATE/CHANGE_MAP/COMMANDS/NET_SMOKE/PLAYTEST/KNOWN_ISSUES/RELEASE_* and site refreshed truthfully; `CURRENT_STATE` no longer claims Cold War/Modern. Residual stale comments in `mission.gd` ("skeleton") and `session_net.gd` ("not implemented") plus stale design-doc status headers remain for code/doc owners (V1-002 stays open until fixed). |

**Current baseline snapshot (2026-12-27):** Python rules/loaders/save/net/app
core + parity fixtures/coverage gate; Godot 4.8 client with Boot/Hub/Armory/
Lobby/Mission/Results/Settings (+ Profile/Saves & Diagnostics, Field Manual),
4 WWII missions on shared 2 km historically inspired elevation map/POIs with
weather/environment assets/41 enterable buildings/ambient battle, real projectile combat + fire modes/reserve reloads
+ progressive discovery/fireteam/suppression AI + body-relative rigged weapon grip, local saves/backups, contracts/rewards/
XP/unlock loop, ENet lobby+mission smokes; synthetic generated audio pass +
pooled 2D/3D audio manager + persisted audio/video/accessibility/keybind
settings; versioned release build/verify + verified updater/installer release
flow with rollback/fallback; local QA/save diagnostics tool + truth docs/site.
Not yet complete: recorded foley/VO and manual listening QA, separate 3D
training range, remaining settings depth (resolution/quality/UI scale/subtitle
style/full axis/gamepad), NavMesh/squad path planning/destructible cover/enemy
projectile ballistics, equipment economy, additional objective kinds, full
co-op replication/reconnect, real 2-PC LAN sign-off, clean-PC installer/update
smoke, reference-GPU performance/visual QA, long-running soak/input replay.

## 1. Executive Summary

Janus is a solid **early technical vertical slice**, not yet a proper V1 game. The
engineering base is healthy: deterministic Python rules, a runnable Godot 4.8
client, local saves, real ENet lobby/start flow, a 120m mission map, 39
deterministic 3D models, an installer/updater/Pages pipeline, and a meaningful CI
gate (229 Python tests, 99.15% branch coverage, 95 GDScript tests, ENet smoke).

The player experience falls substantially short of the intended V1 bar:

- **It does not yet feel like an epic historical battle.** A mission has only
  **3 initial enemies + 3 reinforcements**, no ambient battle, no allies/ambient
  combatants, no audio at all, no particles/shader VFX, and mostly flat-colored
  low-detail assets. The 120m map is a good start, but it currently feels sparse
  and arcade-like rather than immersive and chaotic.
- **There is no safe insertion/travel experience.** The player is placed directly
  into first-person at a fixed spawn point behind a text briefing overlay. There
  is no insertion/warp sequence, no friendly safe zone enforcement, and enemy AI
  simply homes toward the player anywhere on the map. The intended loop —
  arrive safely, orient, then travel across a living battlefield to objectives —
  is not implemented as a mission phase flow.
- **The core loop is shallow.** All contracts generate `contract_0..n`, all
  resolve to the same first mission for the era, all use the same hardcoded
  three-objective template and fixed layout, and only WWII is playable. Rewards,
  player level, equipment choices, and specializations are mostly cosmetic or
  disconnected from mission play.
- **Several rules/invariants are not actually enforced in the runtime.** Any
  class can revive in co-op (Support-only rule is bypassed), revive has no health
  cost, late join is accepted after mission start in the ENet session wrapper,
  the network version handshake uses a stale constant, and host-side RPC
  validation is minimal.
- **No audio/music, skeletal/animation system, particle system, or shader
  material** exists in `game/src`. This is a first-order immersion gap.
- **UX, onboarding, settings, and accessibility (original baseline; see
  Truth-Pass Refresh at the top).** At original audit the UI was plain
  default-Godot controls with limited state guidance; later passes added the
  atmospheric operations-table command shell (procedural glyphs/swatches/
  meters, map-forward contracts, concise detail drawers, visible text-density
  budgets), glyph-led onboarding, key rebinding, audio settings, Profile /
  Saves & Diagnostics and loading transition. Remaining gaps are tracked in
  V1-067/V1-072..079/099 (manual visual/accessibility QA, separate training
  range, resolution/quality/UI-scale/subtitle-depth/gamepad options).

The single biggest product risk is not code quality — it is **experience
density**. The game needs fewer empty spaces, more authored/curated moments, and
a believable war around the player.

## 2. Target V1 Experience (North Star)

The following is the acceptance bar the backlog is built around:

> The player is dropped into an epic historical battle that feels atmospheric,
> immersive, and chaotic. Even if the mission occupies only a small part of the
> battlefield, the world should feel much larger than the playable area. The
> player is inserted/warped into a safe starting place, then travels through the
> living battlefield to reach objectives, fights through escalating resistance,
> and extracts under pressure.

### V1 player journey

1. **Boot / identity** — polished boot and menus; clear update/install state; no
   visible console/terminal windows during normal play.
2. **Company / recruit** — Hub shows a real 3D mercenary, generated identity, and
   roster state; recruiting reveals a 3D character model and role clearly.
3. **Prepare / deploy** — Armory explains the active mercenary, loadout,
   contract risk/reward (with hidden info revealed per rules), and mission
   briefing; deployment sets clear expectations.
4. **Insertion / safe start** — a short, skippable insertion/warp sequences drops
   the player into a **safe, friendly-held staging area** with no enemy pressure;
   they can orient, hear/see the battle in the distance, and receive objective
   guidance.
5. **Travel through a living battlefield** — the player traverses a large,
   readable, immersive space. Even outside the combat lane, distant battle
   effects, allied positions, artillery, smoke, aircraft, radio traffic, terrain,
   and landmarks make the battlefield feel huge and alive.
6. **Objectives / combat** — data-driven objective spaces (village, strongpoint,
   etc.) have readable approaches, cover, enemies, and staged escalation. Combat
   has real weapon/AI behavior, explicit rules (armor, downed/bleed-out,
   Support-only revive, permadeath, no regen, no friendly fire), and atmosphere.
7. **Extraction / debrief** — extraction is a diegetic, pressured moment, not an
   instant scene cut. Results clearly show outcome, casualties, XP/rewards,
   progression, and next actions.
8. **Return / replay** — rewards, level-ups, unlocks, equipment, contracts, and
   roster/permadeath consequences create a reason to run another contract, alone
   or with 1–6 co-op players.

### Non-negotiables preserved

- Permadeath with progression loss.
- No health regeneration; downed mercs require Support-only revive with cost or
  bleed out.
- Host-authoritative multiplayer; clients cannot override state.
- Friendly fire permanently disabled.
- Local-only saves; no accounts, cloud, telemetry, or paid services.
- $0 recurring cost.
- No placeholder/stub production code; implemented claims are tested.

## 3. Baseline Snapshot at Original Audit (2026-12-26; historical)

| Area | Current state | Evidence | Verdict |
|---|---|---|---|
| Python deterministic core | Roster/recruitment, identity, combat, contracts, missions, progression, save, logging, in-process session model | 229 pytest tests, 99.15% branch coverage | **Strong** |
| Godot client apps | Boot, Hub, Armory, Lobby, Mission, Results, Settings; local save; identity/visuals | GDScript 95 tests, 15 files; ENet smoke | **Playable slice** |
| Mission world | 120m flat battlefield, staged/village/strongpoint/extraction layout, 39 OBJ/MTL models, sky/fog/tonemap/lights/MultiMesh treeline | `game/src/ui/mission.gd`, `game/assets/models/` | **Early / prototype** |
| Mission combat | FPS move/look/shoot/reload, hold-E interact, 3 enemies + 3 reinforcements, direct chase/ranged attack/contact damage | `mission.gd` constants/functions | **Very thin** |
| Audio / animation / VFX | 0 audio players, 0 AnimationPlayer/AnimationTree/Skeleton3D, 0 NavigationAgent/Region, 0 particle systems, 0 ShaderMaterial | `git grep` over `game/src` | **Missing** |
| Content | 3 WWII mission records, 5 weapons, 3 enemy archetypes used (5 total), 3 eras in data (only WWII playable) | `game/data/*.json` | **Thin / disconnected** |
| Meta/progression | Flat 120 XP on extraction; player level loaded but never advanced; rewards computed but not applied; equipment has no mission effect | `game_state.gd`, `mission.gd`, `armory.gd` | **Minimal** |
| UI/UX | Functional plain controls; generated 2D portrait badge; no tutorial/settings depth | `game/src/ui/*.gd` | **Needs revamp** |
| Multiplayer | Real ENet host/join/lock/start + partial mission RPC/snapshot/sync | `session_net.gd`, `mission.gd`, net smoke | **Partial / unverified on LAN** |
| Updater/installer/Pages | 2-step updater, status file, auto-relaunch, hidden-window work in flight; single-exe bootstrapper | `boot.gd`, `update.ps1`, `Installer.cs` | **Working but rough** |
| Engineering/CI | Python lint/compile/guardrails, coverage, multiplayer harness, Godot tests, ENet smoke, Pages deploy, PR gates | `.github/workflows/ci.yml` | **Strong** |

## 4. Findings (original audit; see Truth-Pass Refresh above for current status)

Severity: **P0** = V1 blocker; **P1** = major V1 requirement; **P2** = quality/risk.

### AUD-01 — No safe insertion, staging, or mission-phase flow (P0)

- `mission.gd::_ready()` builds the world/player/HUD and immediately starts at
  `PLAYER_SPAWN_POSITIONS` (`z=48`) under a text-only briefing overlay dismissed
  by click/Enter/Space. There is no arrival, warp, fade, transport, or insertion
  staging sequence.
- `_physics_process()` pauses simulation only while the briefing overlay is up;
  after dismissal, every enemy runs `_update_enemies()` and homes toward the
  player regardless of distance/zone. There is no explicit safe-zone rule,
  staging boundary, enemy activation gate, or protection against early chase.
- There is no staged mission state machine (briefing → staging → travel →
  objective phases → extraction → debrief). Objective progression is implicit in
  `GameState.complete_objective()` / `mission.gd` checks.
- The intended requirement — "warped into a starting place that is safe from
  enemies, then travel around the battlefield to objectives" — is not satisfied
  beyond a far-away spawn coordinate.

### AUD-02 — The battlefield does not feel epic, chaotic, or alive (P0)

- Each mission spawns only **3 initial enemies** (`ENEMY_SPAWN_POSITIONS`) plus
  **3 reinforcements** (`REINFORCEMENT_SPAWN_POSITIONS`), regardless of contract.
  A 120m map with 6 enemies is sparse; long stretches of travel are empty.
- No ambient battle exists: no distant fighting, allied NPCs, artillery/air
  support, flares, tracers, vehicles, ambient patrols, or event director.
- No audio at all (see AUD-03), no particles/dust/smoke/rain/explosions (only
  manually animated sphere puffs and mesh flash), and no dynamic weather.
- Most of the map is one fixed hardcoded layout shared by every mission/contract.
  Visual storytelling is limited; distant perimeter treeline and flat ground
  boundary make the world feel like an arena rather than a larger war.

### AUD-03 — No audio/music/SFX (P0)

- `git grep` finds **zero** `AudioStreamPlayer`, `AudioServer`, `AudioStream` or
  sound-effect references in `game/src`.
- `save_service.gd` has a `sound_enabled` default setting, but there is no audio
  subsystem and Settings has no volume/mute controls.
- Weapon fire, reloads, impacts, footsteps, enemy barks, ambient battle, UI
  feedback, music, insertion, extraction, and results are all silent. This alone
  prevents an immersive/chaotic V1 experience.

### AUD-04 — Combat and enemy AI are minimax prototypes (P0)

- Enemy AI (`_update_enemies`) is direct steering toward the player with simple
  strafing and a distance/LOS fire check; no NavMesh/NavigationAgent, patrol
  routes, cover, suppression, flanking, squad roles, hearing, or alert states.
- `enemies.json` fields such as `vision_range`, `attack_range`, `movement_speed`
  and `spawn_rate` are effectively unused (`mission.gd` uses only health, armor,
  damage, name, and fixed AI movement constants).
- Weapon fields `accuracy`, `recoil`, `pellet_count` (shotgun), and magazine
  behavior are not fully modeled; shooting is a single raycast with a flat
  fire-rate check and simple camera kick.
- No jump, crouch, sprint, aim-down-sights, lean, stamina, or cover mechanics;
  `project.godot` has only move/interact input actions.
- Enemy archetypes (infantry, sergeant, MG gunner, allied archetypes) do not
  differ meaningfully in runtime behavior.
- Solo death immediately calls `_request_fail()`; downed/bleed-out/revive exists
  only in the net path, and co-op revive is not Support-only.

### AUD-05 — Rules/invariants are not consistently enforced in runtime (P0)

Specific gaps found:

- **Support-only revive:** `_near_downed_peer()` and `_host_revive_player()` do
  not check the reviver's class or apply the `REVIVE_HEALTH_COST` from
  `combat_rules.gd`/`combat.py`. Any player can revive a downed teammate for free.
- **Full combat rules not wired:** player incoming damage is health subtraction;
  player-side armor reduction/defense rules are not meaningfully applied, and
  runtime/UI do not expose all rule state consistently.
- **Late join allowed:** `session_net.gd::_hello()` accepts a new peer while
  `mission_active` and sends `_start_mission_rpc`, contradicting
  `INVARIANTS.md` ("Late join after deployment start — Rejected").
- **Version handshake stale:** `session_net.gd` hardcodes
  `GAME_VERSION := "0.1.0-playtest"`; it does not read `VERSION`. Different
  patch versions (e.g. `.8` vs `.9`) would still pass the same-version handshake.
- **Host validation thin:** `_request_damage_enemy_rpc()` and
  `_request_complete_objective()` accept client requests without validating
  player proximity/state/LOS or objective eligibility beyond a few checks; the
  host's `_host_complete_objective()` also lacks proximity checks.
- **Death/timeout edge cases:** co-op disconnect during mission does not apply
  the frozen-merc/remove rules cleanly in `session_net.gd`; mission
  `_on_peer_disconnected`/host-loss behavior needs verification against the
  invariant model.

### AUD-06 — No real progression, reward, or equipment loop (P0)

- `GameState.extract_all()` grants a flat **120 XP** to extracted mercs and never
  applies contract reward multipliers or any currency/loot/reward.
- `player_level` is loaded/saved but never incremented; `new_contracts()` always
  requests `"wwii"` with `player_level`, so reward scaling is effectively stuck.
- Specializations are defined in rules (`progression_rules.gd`/`progression.py`)
  but are not surfaced or usable in the UI/build loop.
- Armory "Equip" equips the same fixed class weapon already implied by
  `ContentService.WEAPON_BY_CLASS`; `mission.gd::_setup_weapon()` ignores
  `merc.equipment` and picks the class default. Loadout choice currently has no
  gameplay effect. There is no inventory, loot, or equipment differentiation.
- There is no meta-reason to replay beyond permadeath/roster management.

### AUD-07 — Contract/mission content is shallow and disconnected (P0)

- `ContractRules.generate_offering()` produces IDs `contract_0..N` with only
  era/hard/multiplier fields; `mission.gd::_setup_mission_def()` calls
  `ContentService.pick_mission_for_era(era)`, which always returns the first
  sorted mission for that era. Contract IDs are never mapped to mission records.
- All three mission records (`wwii_patrol`, `wwii_strongpoint`,
  `wwii_supply_raid`) have the same `objective_template` (`capture`, `eliminate`,
  `extract`) and `MissionRules.default_objectives()` hardcodes those same three
  objectives; mission record `name`/`enemy_ids` are barely reflected in play.
- All contracts share the same hardcoded map layout, enemy positions, objective
  positions, and extraction point.
- Only WWII has playable missions. `ancient` and `medieval` exist in `eras.json`
  with weapons, but there are no missions/enemies/player content for them.
  (`CURRENT_STATE.md` currently says "Cold War/Modern" eras exist — wrong data;
  that is doc drift, see AUD-15.)
- There is no mission/encounter/map data schema separate from hardcoded
  `mission.gd` constants; content creation requires code edits.

### AUD-08 — Visual direction is still prototype/arcade (P1)

- Models are deterministic low-poly OBJ/MTL with flat colors; there are no
  textures/normal/roughness maps and no `ShaderMaterial` (grep count 0).
- Environment uses standard materials with flat palette colors, simple geometry
  blocks, and bright floating objective markers/rings/labels. The look reads as
  a game blockout rather than a grounded WWII battlefield.
- No skeletal animation, IK, weapon sway/ADS poses, facial/gear animation,
  procedural death/ragdoll, or animated foliage/flag cloth beyond simple object
  oscillation; character/weapon animation relies on rotating mesh parts.
- No particles (dust, smoke, rain, sparks, explosions, debris, muzzle smoke),
  screen-space effects, decals, or structural weather variation.
- Renderer is `GL Compatibility`; heavier effects (optional SSAO/volumetric fog,
  etc.) are not evaluated or budgeted. The in-flight realism branch is intended
  to address part of this, but the full backlog must still enforce a concrete
  realism bar and verify it.

### AUD-09 — UX, onboarding, settings, and accessibility are thin (P1)

- UI screens use plain default Godot controls and per-file style code; no shared
  design system/components. (In-flight UX branch targets this.)
- Mercenary UI shows a generated 2D badge, not a real 3D recruit/mercenary model;
  recruit flow lacks a dramatic, clear identity/model reveal.
- No tutorial, training range, contextual control hints beyond a static line,
  or first-mission onboarding.
- Settings only expose mouse sensitivity and fullscreen. Missing: volume/mute,
  key/button rebinding, invert-Y/per-axis sensitivity, FOV, resolution/vsync,
  graphics quality, subtitles/UI scale, accessibility/contrast options.
- No profile/new-game/delete/reset UI, no accessible recovery UI for corrupt
  saves, no loading/transition overlays, and navigation is scene-switch based
  with no consistent back/cancel/confirmation pattern.
- Mission HUD is text-heavy with floating neon markers and minimal state/team
  presentation; fails the "grounded/immersive" bar.

### AUD-10 — Multiplayer is partial and not validated on real LAN (P1)

- `session_net.gd` and `mission.gd` implement lobby/start, basic transform sync,
  snapshot RPCs, and some host-authoritative mission events, but:
  - no client-side interpolation/prediction/reconciliation;
  - enemy/player/objective replication is coarse and partially event-driven;
  - no reconnect flow, no full disconnect/host-loss handling per invariants;
  - remote mercenary appearance is derived from the local roster, not synced;
  - no real 2-PC LAN playtest has been signed off; automated smoke is localhost
    two-process host/client only;
  - protocol/version handshake issues (AUD-05) and validation gaps remain.
- Lobby UX is bare-bones; no copyable IP/port display, diagnostics, ping, or
  detailed connection state.

### AUD-11 — Updater flow has quality/completeness gaps (P1)

- In current main, `boot.gd` launches updater and relaunch processes through
  visible `powershell.exe`/`cmd.exe` calls (`OS.create_process`), leaving a
  visible console window open during update/relaunch. The in-flight
  `fix/updater-background-flow` branch targets hidden launch; regardless, the
  updater needs stronger end-to-end QA:
  - no automated test for actual in-game update -> files applied -> relaunch;
  - error/status handling and stale status files need validation;
  - git fallback does a hard reset (`git reset --hard origin/main`) after zip
    fallback, which can discard local user changes; zip overlay is not atomic
    and has no rollback of a partially applied update;
  - installer/updater always target `main` archive/HEAD rather than versioned
    release artifacts with checksums/rollback; no offline/recovery UX.
- Updater Check for Updates currently blocks UI during remote version fetch
  (`_remote_version` uses synchronous `OS.execute`), which can freeze on slow
  networks; no timeout/cancel/progress.

### AUD-12 — Distribution, save, and recovery polish (P2)

- `site/Janus-Setup.exe` installs from the GitHub `main` zip; there is no
  versioned release/checksum/manifest pipeline. No uninstaller/rollback.
- Save system is single-profile (`user://save.json` + journal). No profile
  management (new game, delete, multiple slots), no save-version migration
  roadmap beyond current v2 fields, no user-visible backup recovery.
- Local diagnostics are console/log output; no in-game diagnostic/status screen.
- No explicit minimum-spec/performance target or profiling artifacts.

### AUD-13 — `mission.gd` is a 3,500+ line monolith and layout is hardcoded (P1)

- `game/src/ui/mission.gd` is ~3,523 lines and owns world generation, hardcoded
  map layout, props, enemies, AI, combat, networking, HUD, FX, and mission flow.
- Layout constants (`PLAYER_SPAWN_POSITIONS`, `OBJECTIVE_POSITIONS`,
  `ENEMY_SPAWN_POSITIONS`, `REINFORCEMENT_SPAWN_POSITIONS`, etc.) and the
  block-by-block world construction make new missions/maps expensive and risky.
- No mission/map/encounter data schema or editor/tooling; changing a layout
  requires code changes and asset regeneration.
- Test coverage of GDScript runtime is unit-level + headless smoke; no
  automated mission playthrough on a visual/windowed client.

### AUD-14 — QA/CI/test gaps (P2)

- No gameplay/performance/visual-regression tests; no audio tests; no automated
  input replay for real mission traversal; only a short headless ENet mission
  smoke.
- No GDScript formatting/linting or GDScript coverage gate (only Python `game/src`
  coverage >=95% is enforced).
- No Windows CI job for installer/updater/PowerShell/VBScript behavior or
  shortcut icon refresh.
- Manual validation gaps remain: real 2-PC LAN, physical mouse/focus playtest,
  real GPU visual/performance QA, long-session soak, low-end hardware.
- `docs/design/*.md` still contain stale "Not implemented"/"Design only" status
  sections and `docs/design/V1_IMPLEMENTATION_PLAN.md` is stale relative to the
  current playable client; code comments call `mission.gd` a "skeleton" and
  `session_net.gd` says gameplay replication is not implemented despite partial
  RPCs.

### AUD-15 — Documentation drift / truth gaps (P2)

- `docs/context/CURRENT_STATE.md` claims Cold War/Modern eras exist; actual
  `game/data/eras.json` contains `wwii`, `ancient`, and `medieval`.
- `GAME_VERSION` in `session_net.gd` is fixed and not derived from `VERSION`.
- Design docs/sections marked "Not implemented" no longer match the runnable
  Godot client; `PLAN.md` references external documents not in the repo.
- Backlog/roadmap and experience pillars are not captured in one maintained
  place (this audit + `docs/V1_BACKLOG.md` are intended to become that place).

## 5. What Is Working Well (Keep / Build On)

- Deterministic pure-Python rules core with strong tests and coverage, plus
  GDScript rule/runtime tests; good seed/RNG discipline.
- Local-only save system with backups, atomic-ish writes, journal entries, and
  identity migration; no telemetry/cloud/paid dependencies.
- Real Godot 4.8 project with playable menu loop, mission scene, 120m map layout,
  imported/assembled 3D models, mercenary identity/appearance data, local
  recruitment/permadeath flow, and basic ENet LAN lobby/start flow.
- Strong engineering workflow: static verify, content validator, pytest +
  coverage gate, multiplayer harness, GDScript suite, headless ENet smoke,
  install/update tooling, GitHub Pages and PR CI gate.
- Good foundation to scale: deterministic OBJ/MTL generator, headless Godot
  tests, guardrails, and clear invariant docs.

## 6. Gap Summary vs. V1 Target (at original audit; see Truth-Pass Refresh for current)

| V1 pillar | Current reality | Required for V1 |
|---|---|---|
| Epic, chaotic battlefield | 6 total enemies, silent map, flat materials/no VFX, one fixed layout | Living battle backdrop, ambient allies/enemies/events, dense authored combat spaces, audio/visual chaos, multiple layouts/moods |
| Safe insertion + travel | Instant spawn + text overlay; enemies home across map | Insertion/warp into safe friendly staging area, protected zone, staged phases, readable travel/objectives, exfiltration sequence |
| Grounded realism | Blockout/low-poly flat-colored assets, arcade markers | Material/texture/lighting/weather realism, detailed sets, coherent palette, diegetic UI/markers, animation/VFX |
| Deep combat/AI | Raycast gun, 3 direct-chase enemy types, no nav/cover/roles | Real AI navigation/perception/roles/cover/squads, full weapon stats, class/equipment consequences, host-validated combat rules |
| Content/replay | 3 contracts -> same mission/layout/template; one era | Multiple distinct missions/maps/objectives, contract-mission binding, meaningful progression/equipment/rewards, clear V1 content scope |
| Rules integrity | Several invariant violations/partial enforcement | Enforce Support-only paid revive, no regen/FF, host validation, late-join rejection, real version handshake; tests/parity |
| Mercenary/recruit UX | 2D portrait badges, plain screens | 3D models in Hub/Armory/recruit reveal, cohesive UI system, onboarding, settings/accessibility, profile/save UI |
| Co-op | LAN connect/start/basic sync; no real 2-PC proof | Reliable host-authoritative replication, reconnect/disconnect rules, validated 2-PC LAN + automated multi-client tests |
| Platform | Visible updater console, main-branch zip installs | Hidden updater/relaunch, robust error/rollback, versioned release artifacts/checksums, polished installer/shortcut, QA |

## 7. Recommended Priority Order

1. **Lock V1 scope + fix docs/truth drift + ADR for rules parity / multiplayer scope.**
2. **Safe insertion/staging/travel mission-phase flow** and **audio foundation**.
3. **Living battlefield/realism overhaul** (textures/materials/lighting/structures/ambient battle/VFX).
4. **Combat/AI/encounter foundation** (NavMesh/perception/roles, weapon fidelity, rules parity/validation).
5. **Content/progression/equipment loop** and distinct missions.
6. **3D recruits + unified UX/onboarding/settings**.
7. **Multiplayer hardening + real 2-PC LAN validation.**
8. **Hidden updater/release packaging/QA/performance** and final V1 release gate.

Detailed tickets, acceptance criteria, dependencies, and delivery waves are in
`docs/V1_BACKLOG.md`. This audit replaces the stale assumptions in
`docs/design/V1_IMPLEMENTATION_PLAN.md` as the current gap analysis; that older
document remains historical planning context.
