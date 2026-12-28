# Next-Era Carryover & WW1 Pivot Ledger

**Status:** Adopted standards (2026-12-27); amended for multi-era (2026-12-28).
WW1 is the **first era, not the only era**: active `game/data/` catalogs,
contracts, identity, UI re-theme and save schema v3 are implemented for WW1,
while the playable 3D mission loop remains the temporary legacy WWII scene/world
until the WW1 trench runtime passes the gates. This ledger governs what all
future eras inherit, what is retired, and how the project moves without losing
tested systems or pretending unfinished work is complete.

Machine-readable budgets and gates live in
[`docs/design/ww1_standards.json`](ww1_standards.json), enforced by
`python tools/validate_standards.py` and `python tools/dev.py verify`.
Detailed standards are in
[`docs/design/WW1_QUALITY_STANDARDS.md`](WW1_QUALITY_STANDARDS.md) and the slice
build order is in
[`docs/design/WW1_VERTICAL_SLICE.md`](WW1_VERTICAL_SLICE.md). The multi-era
company/era-profile/contract/mission-runtime/save/UI contract and file-by-file
migration plan live in
[`docs/design/MULTI_ERA_ARCHITECTURE.md`](MULTI_ERA_ARCHITECTURE.md) with the
drop-in checklist in
[`docs/design/MULTI_ERA_DROP_IN_GUIDE.md`](MULTI_ERA_DROP_IN_GUIDE.md).
The signed playtest-stage Mercenary & Section Work redesign lives in
[`docs/design/MERCENARY_AND_SECTION_WORK.md`](MERCENARY_AND_SECTION_WORK.md)
(sequenced in [`docs/design/PLAYTEST_ROADMAP.md`](PLAYTEST_ROADMAP.md)); it
supersedes the roster/XP/class/rarity/shared-stash carryover wording for the
current phase and is design-only until its roadmap phases land.

## Multi-Era Amendment (2026-12-28)

Janus is a contracted specialist company that takes contracts across **space
and time**; future eras (e.g. later 20th-century urban/field theatres, earlier
periods) must be additive **data/asset packs** sharing one company, Command Post
UI shell/flow/theme engine, save/economy, contracts, mission-runtime registry
and audio/asset governance. WW1 remains the first era and its content, palette,
map/mission data, rules/parity, assets/provenance and trench runtime stay
WW1-pack-owned. Shared components must not hardcode era ids, copy, side
labels/colors, mission scenes, asset roots or save-schema assumptions; new eras
add an entry to `game/data/era_profiles.json` (+ era pack data/assets/tests)
and run the drop-in checklist. Carryover below applies to every era, not only
WW1. Seeded foundations (profile registry, Python/GDScript resolvers,
`EraThemeTokens`, synthetic test-era fixture/tests) are implemented; full
shared-component migration, save v4 (global company + per-era buckets) and
era-selector UX are pending and tracked in `CURRENT_STATE.md` and the
architecture doc migration table.

## Why this pivot exists

The seven WW1 spikes found the same root cause across gameplay, map, characters,
weapons, animation, audio and rendering: the current WW2 build was assembled
from procedural/synthetic placeholders and tuned around them, so incremental
polish cannot make it feel realistic. The fixes are structural:

- **Maps:** a 16 m heightfield with floating transparent overlays, box buildings
  and uniform procedural scatter (plus the wrong era) cannot look like a
  believable Western Front trench landscape. Ground-overlay fill rate, not
  scatter triangle count, is also the biggest frame-time killer.
- **People:** the seven rigged human GLBs are single-material ~280-300k-triangle
  meshes with 24 bones, no fingers/face, only `walk`/`run`, and no LODs.
- **Weapons:** current guns are rigid procedural primitive assemblies with
  shared 256 px textures, flat metal response and no moving parts.
- **Animation/feel:** GDScript per-frame bone resampling, rigid gun blocks,
  timer-driven reload/bolt and timer-driven FX undercut any asset upgrade.
- **Audio:** 52 generated 22 kHz synthetic WAVs, pitched sine UI tones, 5-8 s
  ambient loops and loudness inversion (UI/music louder than weapons) read as
  arcade, not a battlefield.
- **Rendering:** full-screen transparent ground patches cost ~33 ms; SSAO/SSIL/
  SSR/SDFGI and per-tint unique materials are expensive while MultiMesh scatter,
  shadows (with 2048 atlas), lights and GPU particles are comparatively cheap.
- **Gameplay:** long cross-poi sightseeing chains, a safe camp and optional
  post-mission defense do not express WW1 trench warfare. A bounded trench
  pocket with a phase clock and heavy reuse fits the era and the team size.

The pivot is a **standards-first reset**: adopt the quality bar and build order
now; replace art/content/runtime only behind the gates in
`WW1_VERTICAL_SLICE.md`. Do not delete working WW2 systems before their WW1
replacements pass those gates.

## Carry Forward

### Non-negotiable invariants

Keep unchanged in every era:

- Permadeath (dead mercenaries stay dead), no health regeneration.
- Friendly fire disabled.
- Host-authoritative co-op sessions (host resolves outcomes/snapshots; clients
  do not own authoritative state).
- Deterministic, seeded, engine-independent rules; Python core/GDScript parity
  fixtures where rules are mirrored.
- Local-only saves and diagnostics; no telemetry, cloud storage, paid services
  or new runtime dependencies.
- `$0` recurring operating cost.
- Pure layer boundaries (`core` -> stdlib only; `content`/`platform_services` ->
  stdlib only; `net` -> stdlib + `core`; `app` composes internal layers).
- No placeholder production functions/classes and no Markdown-as-code.

### Engineering and delivery systems

| Area | What carries forward | Adaptation for WW1 |
|---|---|---|
| Python rules core | `game/src/core/*` pure deterministic rules, dataclasses, seeded RNG, scoring/XP/reward math | Add `ww1` catalogs/rules (roles, weapons, trench-sector phases, side-parameterized contracts); delete WW2 catalogs as replaced (git history preserves them) |
| Content pipeline | JSON UTF-8 LF data + strict `game/src/content/loaders.py` validation; CONTENT_FORMAT discipline | New `ww1` era/weapon/enemy/sector schemas; keep loader rejection tests; **delete retired WW2 content from the working tree** as replacements land (no in-repo archive; git history/releases preserve it) |
| Networking | Host-authoritative session model, RPC snapshot pattern, ENet wrapper, 1 host + 6 clients (7 players), late-join reject, protocol/version checks | New compact `sector_state` snapshots (phase clock, barrage line, wire gaps, dugout, waves, relief); bump protocol version; reuse authority rules |
| Persistence | Atomic local save with backups/recovery, profile/settings/roster schema, diagnostics export, local journal | Fresh WW1 save schema v3; **hard reset** existing v2 local profiles on WW1 activation (no WW2 progress carried; Gate 0 decision) |
| Roster/progression/contracts | Roster cap 3, class capacities, 1-in-15 rare recruit, XP curve, mission reward math, specialization pattern, hidden 2-3 contract offering, contract lock-in | Reframe Janus as contracted specialist section; WW1 roles/kits; era-appropriate orders/trench map; hidden-offer and permadeath rules. **Signed redesign (2026-12-28, design only):** replaces classes/XP/rarity/hidden offers/lock-in with personal mercenaries, 3-trait/2-mod caps, pattern/manifest kit recipes, tiered recruitment, transparent fees/hard modifiers, deeds/Legend/Hall and v4 `janus-company-v1` save — see `MERCENARY_AND_SECTION_WORK.md` |
| Combat simulation | Deterministic ballistic/recoil/spread/hit-zone/armor/falloff rules, projectile travel time/swept collision, host validation, fire modes/reserve reloads | Retune weapon stats/timings for bolt-action/LMG/grenade/bayonet; keep pure rules as timing authority; extend melee/grenade/wire/dugout timelines |
| Enemy/ally AI concepts | Progressive discovery perception, fireteams of 3-4, shared contacts/callouts/overwatch/suppression/flanking/regroup, local leashes, bounded movement/turn/grounding | Rework navigation/cover for trench splines/traverses/dugouts and MG lanes; no open-field beelines; visual-only ambient actors stay non-authoritative |
| UI shell/foundation | Screen/state flow, tabbed Command shell framework, UITheme/glyph/backdrop patterns, static SubViewport previews, text-density budgets, focus/keyboard/reduced-motion/high-contrast hooks, audio hooks, onboarding/profile/settings/results/loading machinery | Re-theme to WW1 operations/trench map; update copy/map pins/orders; do not claim final art until Gate 1/4 |
| Audio framework | `AudioManager` autoload/API, bus/volume settings, pause/focus ducking, pooling hooks, headless-safe test pattern | Replace synthetic audio content; add compressors/EQ/reverb sends/limiter, priority/LOD, occlusion/zone reverb, surface footsteps, layered events |
| Rendering/engine | Godot 4.8 Forward+ target, deterministic asset builders/tests patterns, visibility ranges/hysteresis, view-gated simulation concept, LOD/impostor and chunk ideas, local release/update flow | New opaque baked-splat terrain, chunk streaming, shared materials/atlases, quality tiers, reproducible perf gate (`perf_probe`) |
| Testing/CI | Python pytest/coverage >=95% branch over `game/src`, GDScript suite, deterministic harness, ENet lobby+mission smoke, repo guardrails, release/update tooling, local QA helper | Extend tests for WW1 rules/loaders/camps->sectors; add structural standards/budget tests; keep old guardrails green during migration |
| Asset governance | Manifest/licence folders (`LICENSE.txt`, asset metadata), local asset generators for deterministic fallbacks, environment-size budget check | Adopt per-asset provenance manifest + licence allowlist in `ww1_standards.json`; commit only CC0/PD (or approved CC-BY/paid) chain |
| Documentation discipline | Truthful `CURRENT_STATE.md`/`CHANGE_MAP.md`, spike/ADR trail, manual QA checklists, explicit "not implemented" labels | Carry this spike set into `docs/spikes/`; standards are binding, implementations appear in `CURRENT_STATE.md` only when code/tests exist |

### Reusable code-level concepts (adapt, do not blindly duplicate)

- `ViewMotionRules` / `CombatBallistics` / movement controller spring and bounds
  logic as the thin procedural camera/weapon feel layer.
- ADS sight-anchor/pose math, scoped-overlay logic, muzzle/casing/FX/audio hook
  sites and event names (re-pointed at new weapon rigs/timelines).
- Character actor adapter, grip/hold IK concepts, asset tint/material library
  patterns, static showroom previews, loading resource plan/progress helpers.
- `BattlefieldRules`/view-gated stepping as a pattern for off-screen sector
  activity, but not as an excuse to keep 60-combatant ambient set dressing.
- Existing local QA/release/installer/update tooling. Version/update manifests
  and rollback behavior stay.

## Retire

The following are explicitly **not** carried into the WW1 era as production
content or architecture. Preserve them in history/archive where useful; do not
polish them further or treat their tests as acceptance of the new bar.

### Content/design to delete

- WW2 era/catalog records (weapons, enemies, origins, classes, story copy,
  map pins, contracts), 2 km shared Normandy map and four POIs (Sainte-Mère-
  Église, Pointe du Hoc, Vire rail yard, La Fière causeway), 4 mission chains,
  allied forward camp + safe-radius design, 7-entry sightseeing objective chains
  and post-mission optional defense at the captured position.
- Current mission names/briefings/site text and WW2 UI labels/thumbnails/backdrop
  map. New era ID is `ww1` (1916 Somme/Ancre sector).

### Art/assets to retire

- Current 7 rigged human GLBs (24-bone, no fingers/face, ~300k tris, 1 material,
  no LODs) as production characters; keep only as temporary fallback until a
  replacement exists.
- Procedural box/prism buildings/ruins, primitive OBJ hero props, 16 m analytic
  heightfield/road/field overlay meshes, 299 transparent ground-patch meshes,
  uniform PRNG scatter/proxy vegetation strategy and all WW2-era props.
- Current procedural `view_*`/world weapon OBJs as hero art; generated static
  arm boxes and the 24-bone arm extraction approach as production viewmodel.
- Generated 52-WAV synthetic audio catalog and `tools/build_audio_assets.py` as
  production audio.
- Current 24-bone single-sine/timer animation approach and rigid corpse proxy.

### Runtime approaches to retire

- Synchronous runtime world mesh generation (`_build_world`/large SurfaceTool
  builds in `mission.gd`) and the 17k-line `mission.gd` monolith as the place
  to add a new era. Build a lean WW1 trench mission runtime and extract shared
  helpers; `mission.gd` remains the working legacy WW2 path until replaced.
- Full-screen alpha-blended ground overlays, fragment-fbm terrain variation,
  per-tint unique materials, 4096 shadow default/SSAO-on-by-default, 300k-tri
  single-LOD characters, GDScript per-bone animation loops, timer-only action
  completions and pitch-shifted single-clip weapon audio.
- The current docs' 2 km/60-combatant ambient battlefield as mission content;
  the new slice targets a bounded trench pocket/sector with dense authored
  detail and view-gated off-screen state only.

## Migration Rules

1. **Standard first:** every new-era PR must satisfy `ww1_standards.json`,
   `WW1_QUALITY_STANDARDS.md` and `WW1_VERTICAL_SLICE.md` gates relevant to its
   scope. Update `CURRENT_STATE.md`/`CHANGE_MAP.md` truthfully; do not mark
   WW1 implemented before code/tests exist.
2. **Delete WW2 content from the tree:** as WW1 replacements land, remove
   retired WW2 data/assets/runtime (`game/data`, WW2 maps/missions/catalog ids,
   character GLBs, procedural gun OBJs, synthetic audio) from the working tree.
   Do not create a `game/data/archive/wwii/` directory; git history, tags and
   release artifacts preserve the legacy build. Do not leave half-deleted
   broken tests/content; delete and replace in coherent PRs.
3. **Hard reset local profiles:** bump save schema to v3; WW1 activation starts
   a fresh local profile and clears existing v2 profile progress/backups
   (Gate 0 decision). No WW2 XP/roster/identity migration; document the reset
   in release notes/onboarding. Settings can be re-applied/defaulted by the v3
   schema initialization without carrying roster progress.
4. **Protocol compatibility:** bump network protocol to v3 with WW1 sector
   snapshot/commands; reject mismatched hosts/clients clearly as today. Keep
   host authority, late-join rejection and deterministic round-trip tests.
   Player side is data in contracts/start payload (British or German);
   the same sector/pocket is reusable from either side.
5. **No half-migrated content:** a new era addition must include data +
   loader validation + Python/GDScript parity/rules tests + UI copy/flow update
   + docs in the same slice. Placeholder/synthetic assets may exist only behind
   an explicit temporary status and must fail or be clearly labeled in dev
   checks; they are never accepted as Gate 1/2 art.
6. **Asset provenance:** every committed external asset needs a provenance
   entry (source URL/author/license/hash/version and any attribution).
   CC0/public-domain are default; CC-BY requires written approval and
   attribution; BBC RemArc, Sonniss redistribution and unverified archives are
   rejected; paid one-time packs require explicit user approval.
7. **Standards are executable:** `docs/design/ww1_standards.json` is the single
   source of numeric limits. If implementation needs a different number,
   update the JSON, validator/test and standards docs together with measured
   evidence; never edit docs to claim an unmet budget.
8. **Do not regress invariants:** run `python tools/dev.py verify`, `test`,
   `coverage`, harness, Godot tests and ENet smokes as applicable before merge;
   `ci-required` remains mandatory.

## Open Decisions & Gate 0 Decisions

All Gate 0 decisions were recorded by the user on 2026-12-27 and mirrored in
`gate0_decisions` in `docs/design/ww1_standards.json` and the decisions table in
`WW1_VERTICAL_SLICE.md`:

1. **Setting/side reuse:** British/Commonwealth anchor on the fictionalized
   Ancre sector, September 1916; **same map/pocket reusable from either side,
   contracts accepted from British or German side.**
2. **Janus framing:** contracted specialist section attached to divisional
   staff.
3. **Visual bar/art pipeline:** grounded realistic PBR; in-house Blender 4.2
   LTS + MPFB2 + CC0 first (`$0`); escalate to commission/paid packs only if
   Gate 1 fails and a later purchase is approved.
4. **Existing saves:** hard reset local profiles on WW1 activation; fresh v3
   profile; no WW2 progress carried.
5. **Movement:** heavy simulation — stamina-limited movement/sprint (no sprint
   while aiming/crouched), slower ADS/handling, contextual vault/ladder/climb/
   mantle, grounded jump enabled by the 2026-12-28 playtest revision (~0.98 m
   apex; low obstacles only, not trench walls) superseding the earlier no-jump
   decision, 0.55 m step-up/step-down with kit collider support/blocking.
6. **Solo viability:** fully solo-viable by any role with slower generic
   fallbacks.
7. **Slice/missions:** 2-mission Juniper Trench slice (`ww1_over_the_top` +
   `ww1_stand_to`), side-parameterized; campaign later.
8. **WW2 content:** delete from working tree as replaced; no in-repo archive;
   git history/releases preserve legacy.
9. **Gas/rating:** defer gas alarms/masks/warfare; first slice combat-only with
   restrained casualty treatment.
10. **Scope/spend:** 2-mission slice; in-house `$0` first; paid one-time spend
    requires explicit approval.
11. **Art direction:** grounded realistic overcast Somme dawn/mist/mud-rain,
    restrained post (validate at Gate 1).
12. **Traversal/capsule:** 0.4 m capsule/0.35 m floor snap/0.55 m step-up/46
    degree floor max plus ladder/vault/climb assists and grounded jump
    (~0.98 m apex, not trench walls); heavy-simulation tuning in Feel Lab.

Playtest revision (2026-12-28): stamina is set to 180 max / 9 per s drain /
18 per s recovery / 1.0 s exhaustion cooldown; the grounded jump, step-up and
kit collider proxies are implemented. Remaining implementation-level questions
(not blocking Look-Dev): exact weapon-handling feel and final palette will be
tuned with measured telemetry + manual QA at Gates 1-4. Recorded decisions are
binding; any change requires updating the manifest/docs/tests.

## Evidence and traceability

- Spike reports: `docs/spikes/` (index in [`docs/spikes/README.md`](../spikes/README.md)).
- Standards validator: `tools/validate_standards.py` (run via `python tools/dev.py verify`).
- Standards tests: `game/tests/unit/tools/test_next_era_standards.py`.
- Verification: `docs/design/ww1_standards.json` is validated in CI with all
  other static checks.
