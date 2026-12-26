# Janus V1 Backlog

**Status:** Active V1 delivery backlog
**Created:** 2026-12-26
**Baseline audit:** `docs/V1_AUDIT.md` (main at `11a4ef8`, VERSION `0.1.0-playtest.9`)
**Owner:** Repo contributors / coding agents following `AGENTS.md`

This backlog covers the work required to take Janus from the current early
technical vertical slice to a **proper V1**: an atmospheric, immersive,
chaotic historical co-op shooter with a safe insertion into a large-feeling
battlefield, a real combat/content/progression loop, 3D recruits and cohesive
UX, robust local-only saves/updater/installer, and trustworthy multiplayer.

Items are grouped by epic and written as independently shippable, PR-gated
slices. Do not mark an item complete unless code exists, tests pass, context
docs are updated, and `ci-required` is green. Sizes are rough (`S` <= 1 day,
`M` = 1-3 days, `L` = 3-7 days, `XL` = multi-slice epic).

> In-flight work at audit time (branches `fix/updater-background-flow`,
> `feat/realistic-scenes`, `feat/recruit-3d-ux-revamp`) may partially satisfy
> items below. Review them against the acceptance criteria; do not count them as
> done until merged and verified.

## 1. V1 Exit Criteria (Definition of Done for the Game)

V1 is ready to call proper only when all of these are true:

- [ ] V1 scope is locked in an ADR (era/map/mission count, co-op requirement,
      progression/economy model, target hardware/performance, rubric for
      "realism/atmosphere" achieved).
- [ ] A new player can complete the full loop without developer knowledge:
      Boot -> Hub/recruit 3D merc -> Armory/contract/loadout -> Deploy ->
      safe insertion -> travel across a living battlefield -> complete varied
      objectives with real combat -> pressured extraction -> Results/debrief ->
      rewards/progression -> next run.
- [ ] Mission insertion always places the player in a visibly safe, friendly
      staging area; enemies cannot reach or damage the staging area before the
      player leaves/activates the mission; the battlefield feels much larger
      than the playable lane via vista, backdrop battle, sound, and landmarks.
- [ ] Audio exists for weapons, movement, impacts, enemies, UI, ambience, music,
      insertion/extraction, and command/radio cues; settings control volumes.
- [ ] Combat/AI are no longer prototypes: navigation/perception/roles/cover,
      meaningful weapon differences, class/equipment effects, staged encounter
      density, and full rule enforcement (armor, downed/bleed-out, Support-only
      paid revive, permadeath, no regen, no friendly fire).
- [ ] Multiple distinct, data-driven missions/objectives/encounters exist within
      the locked V1 scope; contract IDs map to actual mission records.
- [ ] Progression/rewards/equipment are real and persistent; player level,
      merc XP/levels, contract multipliers, and specialization/equipment choices
      have observable effects.
- [ ] Recruits/mercenaries have real 3D character models in Hub/Armory/recruit
      reveal; the entire UI is cohesive, readable, responsive at 16:9, and has
      onboarding, settings/rebinding/audio/video/accessibility controls.
- [ ] Multiplayer invariants are enforced in the real ENet path:
      same-version from `VERSION`, late-join rejection after start, disconnect/
      host-loss rules, host-side validation, remote appearance/state sync, and
      a documented real 2-PC LAN validation sign-off.
- [ ] Updater/installer are polished: no visible console during normal
      update/relaunch, robust error/status/rollback, versioned release artifacts
      with checksums, shortcuts/icons correct, local-only saves unaffected.
- [ ] Quality gates: `python tools/dev.py verify`, `test`, `coverage` (>=95%
      branch), harness, GDScript tests, ENet lobby+mission smokes, asset/model
      checks, PowerShell/VBScript/installer checks, and `ci-required` all green.
- [ ] Truthful docs: no stale "not implemented" claims, no wrong era/content
      claims, release/playtest/known-issues docs match the shipped build.

## 2. Delivery Waves (Suggested Order)

| Wave | Focus | Backlog IDs |
|---|---|---|
| 0 | Scope lock, ADR decisions, truth/docs cleanup, content/mission schema | V1-001..V1-006 |
| 1 | Safe insertion/phase flow, audio foundation, mission data binding | V1-010..V1-018, V1-030, V1-031, V1-061 |
| 2 | Realism/living battlefield pass, VFX/weather/performance budget | V1-020..V1-029, V1-032..V1-035 |
| 3 | Combat/AI/encounters, rule enforcement/validation, weapon fidelity | V1-040..V1-056 |
| 4 | Content/missions, progression/economy/equipment, onboarding | V1-060..V1-069 |
| 5 | 3D recruits, unified UX, HUD/settings/accessibility | V1-070..V1-079 |
| 6 | Co-op hardening, reconnect, real LAN validation | V1-080..V1-087 |
| 7 | Hidden updater, release packaging/rollback, QA/soak, release gate | V1-090..V1-099 |

## 3. Backlog by Epic

### Epic V1-0 — Scope, ADRs, docs, and content foundation

- [ ] **V1-001 (P0, S) Lock V1 scope and success rubric** — Depends: audit; Done when: ADR records V1 content scope (recommended: WWII only, 3-5 distinct missions across 2-3 map/layout variants, explicit weapon/enemy counts, 1-6 LAN co-op, no matchmaking/other eras unless scoped), performance target, realism bar, and explicit non-goals. Verify: review + `AGENTS.md` context update.
  - **Decision note (2026-12-26):** scope locked in [ADR-0003](design/ADRs/ADR-0003.md): WWII only; 4 distinct missions across 3 data-defined map/layout variants; existing 5 WWII weapons, 5 combatant archetypes, 4 classes; solo + LAN co-op host with up to 6 clients (up to 7 players total, matching existing `MAX_CLIENTS=6`); local-only progression/equipment economy; 60 fps at 1080p reference target and grounded realism/audio rubric; explicit non-goals incl. extra eras/matchmaking/cloud/paid services and deferred mid-mission reconnect. Checkbox closes on merge after required context-doc review/CI (`CURRENT_STATE`/`CHANGE_MAP` synced by concurrent docs work).
- [ ] **V1-002 (P0, S) Fix documentation and stale-code-comment drift** — Depends: none; Done when: `CURRENT_STATE.md` no longer claims Cold War/Modern eras; stale "skeleton"/"not implemented" comments and design docs are corrected or clearly historical; every implemented claim has evidence. Verify: `verify`, review.
- [ ] **V1-003 (P0, S) Rules-source-of-truth + parity ADR** — Depends: none; Done when: ADR chooses Python-canonical vs GDScript-canonical/shared specs, defines parity tests and drift prevention; existing parity covered. Verify: tests + review.
  - **Decision note (2026-12-26):** decided in [ADR-0004](design/ADRs/ADR-0004.md): Python core remains canonical for rule semantics and tooling/tests; `game/data/*.json` is shared content source; GDScript `game/src/rules/*.gd` is the self-contained shipped runtime port; golden parity fixtures under `game/tests/parity/` (deterministic, no cross-PRNG stream checks) must be checked by both Python and GDScript suites, with rule changes updating Python + GDScript + fixtures in one PR. Follow-up tooling (`tools/build_parity_fixtures.py` + GDScript fixture test) tracked as residual; checkbox closes with that parity fixture slice/CI green.
- [ ] **V1-004 (P0, M) Mission/contract/map/encounter data schema** — Depends: V1-001; Done when: mission records can select map layout, objective list, spawn/patrol/encounter tables, extraction, environment/weather, and contract binding; loaders validate cross-references (mission IDs exist, enemy/weapon IDs exist); GDScript runtime consumes the same schema. Verify: Python loader/content tests + GDScript ContentService tests + guardrails.
- [x] **V1-005 (P0, S) Contract-to-mission binding** — Depends: V1-004; Done when: generated contracts carry valid mission IDs; `GameState.new_contracts` and Armory/Results/Mission use the contract's mission record, not `pick_mission_for_era` first item; hidden difficulty/reward rules preserved. Verify: Python + GDScript tests + net-smoke mission.
  - **Implementation note (2026-12-26):** offerings bind distinct mission records from `game/data/missions.json` (carried as `mission_id`, semantic contract IDs preserve binding over existing ENet contract payloads); Armory/Results/Mission resolve the bound record with legacy fallback; Python/GDScript tests added. Mission encounter/map schema remains V1-004 follow-up.
- [ ] **V1-006 (P1, M) Content cross-validation and orphan cleanup** — Depends: V1-004; Done when: loader fails on missing IDs, unknown classes/eras, invalid spawns/objectives; unused era/invalid data either scoped in or explicitly marked deferred. Verify: loader/validator/guardrail tests.

### Epic V1-1 — Safe insertion, travel, and mission phase flow

- [ ] **V1-010 (P0, M) Insertion/warp sequence into a safe staging area** — Depends: V1-004; Done when: deploying fades/transitions the player into a friendly-held insertion point with a short skippable arrival beat (visual/audio/radio text) before control; co-op clients see consistent insertion; no instant scene snap. Verify: GDScript flow tests + manual playtest checklist note + net-smoke mission.
- [ ] **V1-011 (P0, M) Safe zone enforcement and spawn protection** — Depends: V1-010; Done when: during staging, enemies do not path into or target the safe area; player cannot take damage from pre-spawned enemies until leaving/activating deployment; an explicit boundary/trigger and friendly barrier/guard/HUD cue communicates safety; leaving or starting the assault activates the battlefield cleanly. Verify: deterministic GDScript tests (enemy target gating), manual playtest.
- [ ] **V1-012 (P0, M) Mission phase state machine** — Depends: V1-004, V1-010; Done when: explicit phases (briefing, insertion/staging, travel/assault, objective phases, extraction, debrief) drive HUD, input gates, enemy activation, objective logic, and co-op host state; sync via RPC/snapshot; no implicit phase inference from UI booleans. Verify: unit tests for transitions + mission net smoke.
- [ ] **V1-013 (P1, M) Diegetic travel/navigation guidance** — Depends: V1-012; Done when: objectives can be found via readable landmarks, compass/map/radio callouts/sightlines/signage/subtle world markers instead of bright floating neon shapes; distance and direction update accurately; co-op allies share markers. Verify: GDScript tests + manual visual QA.
- [ ] **V1-014 (P1, M) Extraction/exfil sequence** — Depends: V1-012; Done when: extraction is a diegetic, pressured moment (e.g. hold to call exfil/board transport, timed window or final push, fade/debrief) instead of instant scene cut; applies results/journal safely; co-op syncs. Verify: mission smoke + GDScript tests + manual QA.
- [ ] **V1-015 (P1, S) Failure/abort/transition polish** — Depends: V1-012; Done when: fail/abort/death transitions explain cause and consequences, release cursor/audio cleanly, and never leave stuck input/camera state. Verify: input/mission flow tests + manual QA.
- [ ] **V1-016 (P1, M) Co-op insertion/staging coordination** — Depends: V1-012, V1-081; Done when: all clients spawn safely, ready/lock-in/staging transitions are host-authoritative, late joiners cannot disrupt insertion, and hosts can see connected player readiness. Verify: automated 2-client mission smoke + manual LAN checklist.
- [ ] **V1-017 (P1, S) Mission timer/pacing events (optional-by-scope)** — Depends: V1-012; Done when: if in V1 scope, mission clock/escalation/ambient event schedule is data-driven and host-synced; otherwise ADR explicitly excludes it. Verify: tests if implemented.
- [ ] **V1-018 (P1, M) Reusable mission/world builder split** — Depends: V1-004; Done when: world/layout/encounter construction moves out of the `mission.gd` monolith into data-driven builders/services with tests; `mission.gd` focuses on orchestration/input/HUD/net. Verify: GDScript tests + mission smoke.

### Epic V1-2 — Epic living battlefield, realism, and environment

- [ ] **V1-020 (P0, S) Realism art-direction lock** - Depends: V1-001; Done when: documented target palette, lighting/mood references, material/detail rules, scale/proportion rules, and "no arcade neon/blockout" acceptance criteria exist for review. Verify: design doc + visual review checklist.
  - **Decision note (2026-12-26):** grounded-realism target documented in [GRAPHICS_TARGET.md](design/GRAPHICS_TARGET.md): explicit "not PUBG/AAA parity" scope, muted overcast/mud-rain/dusk-ember palette, material/wetness rules, composition/FX/animation criteria, renderer settings, automated-check coverage, budgets and a manual GPU visual/performance QA checklist. Forward+ renderer decision recorded in ADR-0005 (V1-028). Automated structural tests exist (`tests/unit/mission_graphics_test.gd`); manual reference-hardware visual/perf QA is still pending. Checkbox closes on merge after required CI.
- [ ] **V1-021 (P0, L) PBR/material and deterministic texture pass** — Depends: V1-020; Done when: ground/fields/road/mud/plaster/brick/wood/roof/concrete/metal/foliage use deterministic generated albedo/roughness/normal/detail assets or equivalent shader/material detail (triplanar/UV scaling/weathering); flat placeholder colors removed from hero surfaces; generator + asset tests + `--check` pass. Verify: Python asset tests, Godot material tests, `godot --import` + tests.
- [ ] **V1-022 (P0, L) Large-feeling terrain and world composition** — Depends: V1-020; Done when: playable slice sits inside a convincingly larger battlefield with terrain relief/mounds/ruts/puddles/hedgerows/field boundaries, layered depth, landmark silhouettes, and horizon/out-of-bounds vista; map reads much larger than its playable bounds; collision/clearance tests updated. Verify: model/world tests + mission smoke + visual QA.
  - **Implementation note (2026-12-26):** world realism pass adds a 336 m outer heightfield terrain mesh with rolling rims/ridges and trimesh collision outside the 124 m flat playable slab, horizon ridge/landmark silhouettes seated on the terrain, capped MultiMesh crop rows/hedgerow field boundaries/pond reeds/distant ridge forest, a sunken lane with banks/puddles, spoil banks, 18 seeded extra shell craters, and a pond/creek water feature with avoid zones; `tests/unit/mission_world_realism_test.gd` covers terrain bounds/relief/collision, determinism, scatter caps and spawn/objective/extraction clearance. Still open: broader map/layout variation, manual visual QA, and reference-hardware profiling; terrain heightfield remains flat inside the playable lane by design.
- [ ] **V1-023 (P0, L) High-detail WWII asset set** — Depends: V1-020; Done when: hero sets (village/farm/church/barn/ruins/bunker/trench network/bridges/artillery/tank traps/barbed wire/telegraph poles/wrecked vehicles/rubble/cover) meet the realism/detail bar with coherent scale/materials; deterministic generator + committed assets + tests; primitive fallbacks retained. Verify: generator check/tests, model asset tests, visual QA.
- [ ] **V1-024 (P0, L) Living battlefield backdrop and ambient events** — Depends: V1-012, V1-022; Done when: distant/ambient battle layers exist (distant tracers/artillery flashes, smoke columns, flares, ambient patrols/allied positions, periodic explosions/dust/aircraft/radio chatter tied to audio), deterministic/seeded where appropriate, performant, and readable as an epic battle around the playable lane. Verify: GDScript tests for event scheduling/caps + performance budget + visual/audio QA.
  - **Implementation note (2026-12-26):** living-world pass adds frontier fire glows with flickering volumetric lights, two sweeping searchlight beams, a 9-bird silhouette flock, 7 horizon haze-bank billboards, distant allied patrol silhouettes on the north ridge, two local burning-ruin/truck fires with embers, wind-blown leaves/ash particles, extra horizon smoke columns and rising smoke plumes on shell ambient events while keeping the deterministic 24-event/8-active schedule; particle budget stays within 1200 across all presets (world particles 396 dry / 704 rain). Still open: flares/aircraft, audio-tied events (V1-032), manual visual QA.
- [ ] **V1-025 (P1, L) Weather, time-of-day, and map variants** — Depends: V1-022; Done when: at least 2-3 atmosphere presets (e.g. overcast dawn, mud/rain, dusk) and layout variants per locked V1 scope are data-selectable per mission/contract. Verify: content tests + world build tests + visual QA.
  - **Implementation note (2026-12-26):** the existing per-mission `overcast_dawn`/`mud_rain`/`dusk_ember` presets now drive a custom overcast sky shader (cloud coverage/drift/horizon break/haze/fire glow), terrain wetness/puddle sheen, water rain ripples and weather lighting, with the panorama/procedural sky fallback preserved; tests cover sky parameter differences and material wetness/rain uniforms across presets. Still open: distinct layout/map variants per contract and manual visual QA.
- [ ] **V1-026 (P1, M) Environmental/combat VFX** — Depends: V1-020; Done when: particles/decals/lighting FX cover muzzle smoke, impacts, debris, blood-free hit dust, shell/bomb smoke and dust, rain/wetness, embers/weather appropriate to preset; no arcade ring glow; particle caps/budget tested. Verify: header/scene tests + performance budget + visual QA.
  - **Implementation note (2026-12-26):** world pass adds shell smoke plumes, ground-fire embers/flash, wind-blown leaves/ash, rain ring normals on water, puddle sheen and wet ground/tint shaders; new tests assert particle totals <= 1200 for all three presets and cover shell smoke/fire glow animation. Still open: debris/aircraft/flare effects and manual visual QA.
- [ ] **V1-027 (P1, M) Performance budget, LODs, and profiling** — Depends: V1-022, V1-023; Done when: documented target (e.g. 60 fps at 1080p on agreed min spec), mesh/LOD/MultiMesh/shadow/particle budgets, measured baseline soak traces, and regressions guarded in CI or local benchmark scripts. Verify: benchmark report + mission smoke load timing.
  - **Implementation note (2026-12-26):** budgets extended for the world pass: outer terrain trimesh outside the wall, MultiMesh total capped at 1300 instances (current build 1179), particle total <= 1200 (measured world 396 dry / 704 rain), shadow max distance 130 m, volumetric fog length 128 m, camera far 480 m, 6 fog banks unchanged; `mission_world_realism_test.gd` guards caps, deterministic scatter and clearance. Measured 1080p reference-hardware profiling/LOD pass remains pending; checkbox open.
- [ ] **V1-028 (P1, S) Renderer/visual feature decision** — Depends: V1-020; Done when: ADR decides GL Compatibility vs Forward+ based on desired realism effects (SSAO/glow/volumetric fog etc.), performance, and CI headless compatibility; chosen setting works in CI and local. Verify: ADR + CI/local Godot tests + smoke.
  - **Decision note (2026-12-26):** [ADR-0005](design/ADRs/ADR-0005-forward-plus-renderer.md) selects **Forward+** (`Vulkan` desktop, mobile profile for mobile/mobile-class) with SSAO, bounded soft glow, low-density volumetric fog + fog banks, soft shadows and capped decals enabled, while SSR/SSIL/SDFGI stay off for the reference GPU budget. Headless CI/godot-tests/net-smoke are unaffected (dummy rendering driver); local GDScript suite + ENet lobby/mission smokes and a 20-frame real Forward+ scene smoke render passed. Manual reference-hardware performance/visual QA remains pending V1-027; checkbox closes on merge after required CI.
- [ ] **V1-029 (P1, L) Handcrafted objective set pieces** — Depends: V1-004, V1-023; Done when: each V1 objective site has an authored readable approach/arena/cover/lighting/landmark composition and optional enterable structure/strongpoint; gameplay/encounter tests verify clearances/routes. Verify: map/world tests + mission smoke + visual QA.
  - **Implementation note (2026-12-26):** world realism pass layers sunken lane/embankments, burning-ruin and truck-wreck fires, pond/creek and reeds near the eastern field, extra shell-pocked no-man's-land and ridge/forest silhouettes onto the existing staging/village/strongpoint/extraction compositions; spawn/objective/extraction clearance stays covered by `model_assets_test.gd` and the new world test. Still open: enterable structures, destructible cover and manual visual QA.

### Epic V1-3 — Audio, music, and sensory atmosphere

- [ ] **V1-030 (P0, M) Audio architecture and settings** — Depends: V1-001; Done when: Master/Music/SFX/Ambient/UI buses exist, pooled 2D/3D players, volume/mute settings persisted in save, no leaks, headless-safe; tests for bus/stream wiring. Verify: GDScript audio/settings tests + save tests.
- [ ] **V1-031 (P0, M) Player/weapon/impact SFX** — Depends: V1-030; Done when: distinct fire/reload/empty/ADS/movement/footstep/land/gear sounds and surface-specific impacts exist for all V1 weapons/enemies, with variation/pitch randomization and 3D attenuation. Verify: audio asset/tests + manual listening QA.
- [ ] **V1-032 (P0, L) Ambient war soundscape** — Depends: V1-030, V1-024; Done when: layered loops/one-shots for distant artillery/gunfire, wind/rain, fire/insects/birds, radio static, battle proximity, and dynamic mix respond to location/phase; synchronized with visual battle backdrop. Verify: tests + manual listening QA.
- [ ] **V1-033 (P1, M) Dynamic music direction** — Depends: V1-030; Done when: tension/staging/travel/combat/extraction/debrief cues transition smoothly with combat/phase state and mixer settings. Verify: state tests + manual listening QA.
- [ ] **V1-034 (P1, M) Radio/command barks and subtitles** — Depends: V1-030; Done when: insertion briefing, objective updates, ally/enemy callouts, low-ammo/downed/revive/extraction and command radio messages have text + timing/radio SFX and optional original VO if produced; subtitles have settings. Verify: UI/state tests + manual QA.
- [ ] **V1-035 (P1, M) Spatialization/mix QA** — Depends: V1-031, V1-032, V1-033; Done when: 3D panning/attenuation verified, no clipping, ducking/priority rules, mute/focus behavior verified under pause/background. Verify: manual audio QA checklist + tests where possible.

### Epic V1-4 — Combat, AI, encounters, and rule enforcement

- [ ] **V1-040 (P0, M) Expanded FPS controller feel** — Depends: V1-001; Done when: agreed V1 movement set (e.g. sprint, crouch, jump/vault as scoped, ADS/zoom, weapon sway/bob, footsteps/landing) works reliably with mouse capture/pause/focus; input bindings data-driven. Verify: input tests + manual playtest.
- [ ] **V1-041 (P0, M) Weapon fidelity and real loadout behavior** — Depends: V1-004; Done when: accuracy/spread, recoil patterns, fire modes, shotgun pellets, magazine/reserve ammo, reload behavior, range falloff, hit zones/feedback use weapon data; equipped/selected weapon actually applies in mission. Verify: GDScript weapon tests + mission smoke + manual QA.
- [ ] **V1-042 (P0, M) Player damage/armor/downed/revive parity** — Depends: V1-003; Done when: runtime applies 25%/armor-point reduction, no regen, downed <25% for all modes as scoped, bleed-out, Support-only revive with `REVIVE_HEALTH_COST`, friendly fire impossible, permadeath/results consequences accurate; solo and co-op paths tested. Verify: Python + GDScript combat/mission tests + mission smoke.
- [ ] **V1-043 (P0, L) Enemy navigation and perception** — Depends: V1-018; Done when: NavigationRegion/NavMesh or equivalent supports patrols/chase/cover points; vision_range, attack_range, movement_speed, LOS/FOV, hearing/alert states come from data; enemies do not magnetically home across the map; stuck/fallback behavior tested. Verify: deterministic AI tests + mission soak + manual QA.
- [ ] **V1-044 (P0, L) Enemy roles, cover, and squads** — Depends: V1-043; Done when: each enemy archetype has distinct behavior/loadout/role (patrol/infantry, sergeant/squad leader, MG ambush/suppression, etc.), uses cover/peek/suppress/flank/regroup, and communicates; no silent unused data fields. Verify: AI behavior tests + encounter tests + manual QA.
- [ ] **V1-045 (P0, L) Encounter director and escalation** — Depends: V1-004, V1-043, V1-044; Done when: data-driven spawn/patrol/wave tables create staged resistance around objectives, reinforcements trigger on phase/events, safe insertion is respected, density is tuned to feel chaotic but performant; deterministic seeded tests cover spawn counts/locations/clearances. Verify: encounter unit tests + mission smoke + performance QA.
- [ ] **V1-046 (P1, M) Objective variety and interactivity** — Depends: V1-004; Done when: beyond capture/eliminate/extract, V1 missions can use data-driven objectives (e.g. plant/destroy, defend/hold, retrieve/intel, rescue/revive, timed exfil) with world props/interactions; objective state sync/validation. Verify: mission rule tests + net smoke + manual QA.
- [ ] **V1-047 (P1, L) Friendly/ambient battlefield actors** — Depends: V1-024, V1-043; Done when: allied/FOB NPCs/patrols/ambient combatants visibly populate the staging area and battlefield without breaking friendly-fire/permadeath; they sell scale/chaos and respect performance caps. Verify: tests for friendly-fire disabled + world build/performance.
- [ ] **V1-048 (P1, M) Combat presentation and feedback** — Depends: V1-031, V1-041, V1-044; Done when: hit reactions, enemy death/fall animations, muzzle/tracer/impact effects, weapon animations/ADS, suppression/whiz-by feedback, damage vignette/directional indicators are grounded and readable. Verify: manual QA + structural tests.
- [ ] **V1-049 (P1, M) Difficulty/balance and TTK pass** — Depends: V1-041..V1-045; Done when: standard/hard contracts have defined enemy counts, damage/TTK, ammo/medkit/revive economy, and are tuned through playtest for tension without unfairness. Verify: balance data tests + playtest notes.

### Epic V1-5 — Content, missions, progression, and economy

- [ ] **V1-060 (P0, L) V1 mission set production** — Depends: V1-004, V1-022, V1-045; Done when: locked V1 scope (e.g. 3-5 distinct missions over 2-3 map/layout variants) exists with unique objectives, enemy composition, staging/extraction flow, atmosphere, and contract binding; all playable end-to-end. Verify: content tests, mission smokes, manual playtests.
- [x] **V1-061 (P0, S) Contract offering/reveal correctness and UX** — Depends: V1-005; Done when: 2-3 distinct contracts per offering, hidden difficulty/reward respected until reveal, contracts name real missions/settings, selected contract persists correctly through deploy/results. Verify: contract tests + UI tests.
  - **Implementation note (2026-12-26):** offerings are 2-3 distinct mission-bound contracts, hidden risk/reward flags are preserved until reveal, Armory cards/detail show bound mission name/setting/enemy forces/objectives, and the selected contract flows through deploy/results.
- [ ] **V1-062 (P0, M) Rewards, XP, player level, and specialization loop** — Depends: V1-005; Done when: mission outcomes grant correct XP/rewards scaled by contract multiplier/difficulty to surviving mercs and player progression, aborted/failed runs grant none, level-ups/specializations are visible and meaningful, results explain changes. Verify: Python+GDScript progression/reward/save tests + results UI tests.
  - **Implementation note (2026-12-26, branch `feat/v1-rewards-progression`):** canonical Python + GDScript reward breakdown implemented: 120 base XP per extracted survivor scaled by contract `reward_multiplier`, x1.25 hard bonus, partial extracted/eligible-survivor factor, and stacking +5%/+10% specialization mission-XP bonuses; 60 base player XP (0.5 partial factor) with persisted `player_xp`/derived `player_level` and legacy-v2 migration/corrupt fallback; failed/all_dead/aborted grant zero and store zero summaries; level-ups, unlocks, and reward breakdown in profile/journal/Results/Hub/Armory; `extract_all` idempotent across repeat calls/reloads via `should_apply_mission_rewards` + persisted summary/claimed flag; shared parity fixture `game/tests/parity/rewards_progression_cases.json`. Mark `[x]` only after `ci-required` passes. Requisition/currency/inventory/economy rewards and specialization selection/active abilities remain deferred to V1-063/follow-up; manual visual/UX QA not yet performed.
- [ ] **V1-063 (P0, M) Equipment/inventory/economy** — Depends: V1-041; Done when: real local inventory/requisition/reward economy exists; class capacity/eligibility rules enforced; equipment/weapon choices affect mission stats; armory UI lets players choose/equip/compare real items and saves them. Verify: Python core + GDScript tests + save/load + manual UX QA.
- [ ] **V1-064 (P1, M) Roster/permadeath/survivor consequences UX** — Depends: V1-062; Done when: deaths, extracted survivors, lost XP/equipment, empty-roster recovery/recruit replacement, and journal/history are clear and persistent. Verify: game_state/save/UI tests.
- [ ] **V1-065 (P0, M) V1 content breadth alignment** — Depends: V1-001; Done when: weapons/enemies/maps/missions match locked V1 scope; each era/weapon/enemy in data is either used/validated or explicitly marked deferred; no dangling content. Verify: content validator + audit.
- [ ] **V1-066 (P1, S) Persistent journal/campaign summary** — Depends: V1-062; Done when: player can view past deployments/results/rewards locally and data schema/versioning is tested. Verify: save/journal tests.
- [ ] **V1-067 (P1, M) First-run tutorial/training deployment** - Depends: V1-012, V1-072; Done when: new player is taught movement/look/shoot/reload/interact/revive/extract/permadeath via skippable guided first mission or training range; settings/controls accessible. Verify: UI/state tests + manual onboarding playtest.
- [ ] **V1-068 (P1, S) Save/profile management UI** - Depends: V1-062; Done when: new profile/delete/reset, multiple profiles or explicit single-profile policy, save recovery/backup messaging, and local-only location clarity exist. Verify: save/game_state/UI tests.
- [ ] **V1-069 (P1, S) Narrative/worldbuilding voice** — Depends: V1-060; Done when: mission names, briefings, contract flavor, radio/command text, and mercenary origins/barks establish the WWII mercenary company tone consistently in UI and gameplay. Verify: content/UI text review.

### Epic V1-6 — 3D recruits, mercenary experience, and unified UX

- [ ] **V1-070 (P0, M) Real 3D mercenary/recruit model preview** — Depends: existing identity/models; Done when: Hub, Armory, and recruit reveal show a real-time 3D full-body mercenary built from modular models with identity colors/gear/class variants, turntable/orbit interaction, lighting, and fallback; not just a 2D badge. Verify: headless build/material tests + manual visual QA.
- [ ] **V1-071 (P0, M) Recruit/roster flow revamp** — Depends: V1-070; Done when: class/role choice, 3D preview, recruit confirm, rarity/identity reveal, roster cards, active selection, roster cap, and empty/full states are polished and intuitive. Verify: UI/state tests + manual QA.
- [ ] **V1-072 (P0, M) Shared UI design system/theme** — Depends: none; Done when: common theme/styles/components (typography, spacing, panels, buttons, chips, focus/hover/disabled, colors) applied consistently across Boot, Hub, Armory, Lobby, Mission HUD, Results, Settings; readable at 1280x720 and wider. Verify: theme/UI tests + visual QA.
- [ ] **V1-073 (P0, L) Screen-by-screen UX revamp** — Depends: V1-072; Done when: Boot, Hub, Armory, Lobby, Mission, Results, Settings each have clear hierarchy, navigation/back/cancel behavior, confirmations, loading/transition states, error/empty states, and no dead ends; menu keyboard/gamepad focus as scoped. Verify: UI tests + manual QA.
- [ ] **V1-074 (P1, M) Mission HUD/briefing/pause revamp** — Depends: V1-012, V1-072; Done when: HUD conveys health, downed/bleedout, ammo/reload, team state, objectives, extraction, and damage direction with a grounded visual language; briefing/staging/pause are cohesive and accessible. Verify: UI tests + manual QA.
  - **Partial slice (2026-12-26):** gameplay HUD redesigned from the giant top-left stats panel into compact edge-anchored clusters (`game/src/ui/mission_hud.gd` + `game/src/ui/mission.gd`): active objective tracker, top-center waypoint line/bearing with distance+direction, bottom-left vitals/low-health/downed/KIA plus co-op-only teammate rows, bottom-right weapon/ammo state, tiny reticle, contextual `E` prompt + slim hold/reload progress bar, 3-line deduped transient event feed, fading banner, restrained damage flash/low-health vignette/directional hit text, active-objective + extraction-only muted markers, hidden during briefing/pause and `H` hide/show toggle. Covered by `tests/unit/mission_hud_test.gd` (11 tests) plus pointer-filter/layer-order tests. Remaining before checking off: manual visual QA at 1280x720 and 1920x1080 on real scenes (not yet performed), and briefing/staging/pause cohesion/accessibility polish alongside V1-072/V1-073/V1-075.
- [ ] **V1-075 (P1, M) Settings/rebinding/accessibility** — Depends: V1-030; Done when: rebindable keys, axis/invert sensitivity, FOV, fullscreen/resolution/vsync/graphics quality, volume/mute, subtitle size/background, UI scale/high-contrast options persist and apply. Verify: settings/save tests + manual QA.
- [ ] **V1-076 (P1, M) Onboarding/contextual help** — Depends: V1-067; Done when: contextual prompts/tooltips and skip/replay help explain controls, revive, extraction, and roster/permadeath without breaking immersion. Verify: UI tests + manual QA.
- [ ] **V1-077 (P2, S) Localization-ready UI text** — Depends: V1-072; Done when: user-facing lyrics/text centralized for future localization and no layout overflow in current English UI. Verify: review.
- [ ] **V1-078 (P1, S) Results/debrief UX** — Depends: V1-062; Done when: results clearly show contract/mission, completed/failed objectives, survivors/deaths, XP/rewards/level-ups, next actions, and co-op team outcomes. Verify: UI/results tests + manual QA.
- [ ] **V1-079 (P2, S) Front-end loading/transition polish** — Depends: V1-072; Done when: scene/mission transitions use consistent overlays/loading states and never show frozen/unstyled screens. Verify: manual QA.

### Epic V1-7 — Multiplayer hardening and co-op validation

- [ ] **V1-080 (P0, S) Real version handshake from `VERSION`** — Depends: V1-002; Done when: ENet/hello uses actual build `VERSION` (or embedded generated version) and rejects mismatched patch versions; tests cover mismatch. Verify: session_net tests + net smoke.
- [ ] **V1-081 (P0, M) Enforce late-join and disconnect invariants** — Depends: V1-080; Done when: late join after start is rejected (matching `INVARIANTS.md`), disconnect during mission freezes/removes merc or ends session per ADR, host loss ends/aborts correctly, reconnect behavior documented and implemented or explicitly deferred by ADR. Verify: ENet integration tests + net smoke.
- [ ] **V1-082 (P0, M) Host-authoritative validation of all RPCs** — Depends: V1-081; Done when: enemy damage, objective completion, extraction, revive, and player state requests validate sender identity, proximity/state, target existence, sequence, and allow only legal host transitions; negative tests cover spoof/replay/out-of-range. Verify: GDScript authority tests + net smoke.
- [ ] **V1-083 (P1, L) Full gameplay replication, smoothing, and appearance sync** — Depends: V1-082; Done when: player transforms/enemies/objectives/player HP/downed/revive/phase/reinforcements/extraction states replicate reliably with interpolation/prediction; remote mercenary identity/visuals sync; reconnect snapshot restores state. Verify: automated 2-client mission checks + manual LAN.
- [ ] **V1-084 (P1, L) Reconnect/session recovery (or explicit ADR deferral)** — Depends: V1-083; Done when: ADR decides V1 reconnect scope; if implemented, mid-mission reconnect restores host-held state per rules; if deferred, lobby/menus clearly state it and invariants docs are updated. Verify: ADR + tests (if implemented).
- [ ] **V1-085 (P1, M) Co-op mission flow with queued join restrictions** — Depends: V1-012, V1-081; Done when: host controls insertion/start, ready/lock state is clear, safe staging works for all, extraction/fail/abort apply to all clients consistently, no split-brain results. Verify: net smoke + manual 2-PC.
- [ ] **V1-086 (P0, M) Real 2-PC LAN validation + automated multi-client soak** — Depends: V1-081..V1-085; Done when: documented checklist is executed on two physical PCs (host/join/lock/start/insertion/travel/objective/revive/downed/extract/fail/disconnect/game version mismatch), automated 6-client/soak test exists, results recorded. Verify: `docs/context/NET_SMOKE.md` sign-off + CI tests.
- [ ] **V1-087 (P1, S) Lobby/party diagnostics UX** — Depends: V1-072; Done when: lobby shows host IP/port clearly (copyable), ready/lock states, ping/connection quality, version, errors, and clean cancel/back flow. Verify: UI tests + manual LAN QA.
- [ ] **V1-088 (P1, S) Network performance/security hygiene** — Depends: V1-083; Done when: rate limits/sanity checks for RPC frequency, no trust of client-provided damage/objective/state values, clean disconnect cleanup, no unpaused/frozen input. Verify: tests + code review.

### Epic V1-8 — Updater, installer, release, platform, and QA

- [ ] **V1-090 (P0, M) Hidden-window updater and relaunch** — Depends: none; Done when: in-game update and post-update relaunch show no visible PowerShell/CMD console session, robust quoting for spaces/non-ASCII paths, failure status reaches UI, stale status cleared, auto-relaunch works; harmless-marker hidden-launch test documented. Verify: PowerShell/VBScript parse + Windows smoke + GDScript helper tests.
- [ ] **V1-091 (P1, M) Updater reliability, backup/rollback, and non-destructive fallback** — Depends: V1-090; Done when: update only replaces game files, preserves saves/settings/user local data, does not `git reset --hard` user work without explicit consent, downloads/validates completed update, rolls back/restores previous version on failure, reports progress, handles offline/slow network/timeouts without freezing UI. Verify: updater integration tests with temp fixture + manual update smoke.
- [ ] **V1-092 (P0, M) Versioned release packaging and manifests** — Depends: V1-001; Done when: versioned Windows release artifacts (zip/installer) are built reproducibly with checksum/manifest, installer uses release artifact instead of `main.zip`, release notes/version are truthful, optional auto-update feed uses manifest. Verify: packaging script + checksum verification + install smoke.
  - **Partial slice (2026-12-26):** `tools/build_release.py` now builds deterministic `Janus-<version>.zip` + `Janus-<version>.json` manifest + `SHA256SUMS.txt` locally (stdlib-only, tracked-file selection with filesystem fallback, generated-artifact exclusions) and verifies them with `--verify` (tamper/missing-file/metadata checks); tests in `game/tests/unit/tools/test_build_release.py`, docs in `docs/context/COMMANDS.md`. Remaining for this item: installer consumes the versioned release artifact instead of `main.zip`, updater uses checksums/manifest (optional feed), release notes/version surfacing, and install/update smoke; item stays open until those are implemented and verified.
- [ ] **V1-093 (P1, S) Installer/shortcut/launcher polish** — Depends: V1-092; Done when: installer/shortcut icon/desktop launch/install directory/uninstall/repair/first-run import behavior tested; no console window on normal launch/update; `Play Janus.cmd`/launcher behavior documented. Verify: Windows installer smoke + shortcut/icon check.
  - **Partial slice note (2026-12-26):** windowless detached launcher implemented (`launch.vbs` -> hidden PowerShell `launch.ps1 -Detach` -> standalone Godot process), desktop shortcuts and updater/installer wrappers updated, and boot performs a one-time legacy-shortcut refresh; stub/dummy-root launch checks added. Full installer/uninstall/repair/first-run smoke on a clean Windows install remains pending; checkbox stays open.
- [ ] **V1-094 (P1, S) Updater/check-for-updates UX and async** — Depends: V1-090; Done when: checking versions is non-blocking/time-limited with clear states (checking/up-to-date/available/error), progress for applying update, cancel/retry where safe, version display uses actual `VERSION`+git SHA. Verify: boot/updater tests + manual QA.
- [ ] **V1-095 (P1, S) Local diagnostics/error recovery UI** - Depends: V1-002, V1-091; Done when: local-only logs/diagnostic bundle path, save recovery messaging, and clear user-facing errors for corrupt saves/content/network/install issues; no telemetry/cloud. Verify: save/service/UI tests.
- [ ] **V1-096 (P1, M) Performance/soak/regression QA suite** — Depends: V1-027; Done when: automated mission load/smoke, long-session mission soak, memory/handle leak checks, frame-time budget checks, startup/import timing, and gameplay input replay exist and are documented. Verify: scripts/tests run in CI/local.
- [ ] **V1-097 (P1, M) CI hardening** — Depends: V1-096; Done when: Windows CI verifies updater/installer launcher scripts; GDScript lint/format (if adopted) and coverage checks added; visual/structural smoke tests include UI/mission/audio; `ci-required` remains meaningful and reliable. Verify: CI logs + local commands in docs.
- [ ] **V1-098 (P1, S) Release/QA documentation** — Depends: all; Done when: player-facing README/PLAYTEST/site/known-issues/release checklist match shipped behavior, including manual QA checklists (mouse/focus, 2-PC LAN, installer/update, audio, accessibility). Verify: docs review + final exit-criteria audit.
- [ ] **V1-099 (P2, S) Accessibility/compatibility pass** — Depends: V1-073, V1-075; Done when: keyboard/focus navigation, readable contrast, subtitle options, UI scaling/aspect handling, colorblind-conscious markers, and reduced-motion option are implemented or explicitly scoped out. Verify: checklist + UI tests.

## 4. Explicit Non-Goals / Deferred Until After V1 (Unless Scope ADR Changes)

- Additional playable eras beyond the locked V1 era (e.g. ancient/medieval) and full historical campaign breadth.
- Online matchmaking, dedicated servers, accounts, cloud saves, telemetry, anti-cheat services, paid services.
- Open-world seamless traversal, drivable vehicles, PvP, procedural live-service seasons.
- Full destructible environment physics and every building enterable (select set pieces only unless scoped).

## 5. Tracking Rules

- Every PR should reference the backlog ID(s) it advances and update this checklist only
  when the acceptance criteria and verification are genuinely met.
- Keep `docs/context/CURRENT_STATE.md` and `docs/context/CHANGE_MAP.md` in sync with
  merged behavior; the audit/backlog describe the target, not implemented status.
- Split oversized tickets into smaller PR-sized slices with explicit residuals; never
  mark partially implemented work complete.
- Re-run the V1 exit criteria checklist at each milestone review and record remaining
  risks/open items in release notes.
