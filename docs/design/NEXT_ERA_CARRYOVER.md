# Next-Era Carryover & WW1 Pivot Ledger

**Status:** Adopted standards (2026-12-27). WW1 implementation has **not started**;
the shipped playable build remains the WW2-era prototype. This ledger governs
what the next era inherits, what is retired, and how the project moves without
losing tested systems or pretending unfinished work is complete.

Machine-readable budgets and gates live in
[`docs/design/ww1_standards.json`](ww1_standards.json), enforced by
`python tools/validate_standards.py` and `python tools/dev.py verify`.
Detailed standards are in
[`docs/design/WW1_QUALITY_STANDARDS.md`](WW1_QUALITY_STANDARDS.md) and the slice
build order is in
[`docs/design/WW1_VERTICAL_SLICE.md`](WW1_VERTICAL_SLICE.md).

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
| Python rules core | `game/src/core/*` pure deterministic rules, dataclasses, seeded RNG, scoring/XP/reward math | Add `ww1` catalogs/rules (roles, weapons, trench-sector phases); archive WW2 catalogs instead of deleting history |
| Content pipeline | JSON UTF-8 LF data + strict `game/src/content/loaders.py` validation; CONTENT_FORMAT discipline | New `wwi` era/weapon/enemy/sector schemas; keep loader rejection tests; archive WW2 data under `game/data/archive/wwii/` |
| Networking | Host-authoritative session model, RPC snapshot pattern, ENet wrapper, 1 host + 6 clients (7 players), late-join reject, protocol/version checks | New compact `sector_state` snapshots (phase clock, barrage line, wire gaps, dugout, waves, relief); bump protocol version; reuse authority rules |
| Persistence | Atomic local save with backups/recovery, profile/settings/roster schema, diagnostics export, local journal | Schema migration v2 -> v3 preserving XP/roster identity; explicit WW1 identity/class/kit regeneration policy (Open Decision) |
| Roster/progression/contracts | Roster cap 3, class capacities, 1-in-15 rare recruit, XP curve, mission reward math, specialization pattern, hidden 2-3 contract offering, contract lock-in | Reframe Janus as contracted specialist section; WW1 roles/kits; era-appropriate orders/trench map; keep hidden-offer and permadeath rules |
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

### Content/design to archive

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
2. **Archive, don't erase:** move WW2 `game/data` content to
   `game/data/archive/wwii/` and keep the shipped WW2 build recoverable via git
   tag/commit and release artifact. Runtime switches to `era_id: "ww1"` only
   when the vertical-slice slice is playable end-to-end.
3. **Save compatibility:** bump save schema v2 -> v3. Preserve player XP/level,
   settings, journal/roster slots and mercenary names; map/regenerate
   class/kit/origin/callsign appearance fields via a deterministic migration
   (policy decided in Open Decision 4). Never silently wipe a local profile.
4. **Protocol compatibility:** bump network protocol to v3 with WW1 sector
   snapshot/commands; reject mismatched hosts/clients clearly as today. Keep
   host authority, late-join rejection and deterministic round-trip tests.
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

## Open Decisions

These are the questions the spikes surfaced for the user before Gate 0/1 work
proceeds. Recommended defaults are noted; record the chosen answers in
`WW1_VERTICAL_SLICE.md` before content authoring.

1. **Faction and setting:** British/Commonwealth on the Somme (recommended,
   fictionalized `Ancre sector, September 1916` with period-style trench names)
   vs French/German player perspective or a real battle name.
2. **Janus framing:** keep Janus Company as a contracted specialist section
   attached to divisional staff (recommended) vs regular battalion / drop the
   mercenary frame.
3. **Art quality bar and production capacity:** grounded realistic PBR with
   authored modular kits (recommended; requires 3D/art capacity — human artist,
   commissioning, or approved asset purchase) vs lower stylized bar or fully
   procedural/CC0-only (the spikes show CC0-only cannot reach the bar for WW1
   kit). Decide who/what authors characters, uniforms, weapons, trench kit.
4. **Existing saves on pivot:** deterministic migrate v2 WW2 rosters to v3 WW1
   (keep XP/names, regenerate identity/kit fields; recommended) vs archive old
   profile and start fresh.
5. **Movement verbs:** keep Space jump / forward Shift sprint? Recommended:
   replace jump with contextual mantle/vault/climb-ladder and a limited trench
   sprint/double-time; this changes movement tests/feel.
6. **Solo vs co-op:** should the vertical slice be fully solo-viable
   (recommended, with slower generic fallbacks if Support-only revive remains)
   or co-op-first?
7. **Mission/campaign structure:** 10-15 min missions, 2 missions on one pocket
   (assault + defense), shuffle/contracts later (recommended) vs short linear
   campaign immediately.
8. **WW2 disposition:** archive hidden in repo (recommended) vs delete
   outright; keep WW2 as a second selectable era? (recommended no for now).
9. **Gas/content rating:** include gas alarms/masks and wounded/prisoner themes
   in the first slice or defer gas to later? Desired gore/casualty rating.
10. **Scope/date and budget:** full 2-mission slice (~26-40 engineer-days for
    code/content integration plus 8-15 weeks art/audio/terrain production) vs
    1-mission proof (~18-26 engineer-days plus art look-dev); approve optional
    one-time spend (Quaternius Pro/Source ~$10-15, weapon pack ~$25-80,
    commissioning) if used.
11. **Art direction target:** overcast dawn/mud-rain/mist palette and level of
    post-processing/film grain/vignette; confirm references and realism vs
    playability tradeoffs for trench visibility.
12. **Trench traversal/cover:** confirm 0.4 m capsule/0.35 m floor snap/46°
    floor angle assumptions work with 1.1-1.3 m trench floor, fire steps
    <=0.34 m and ladder/vault assists; approve movement-rule changes.

## Evidence and traceability

- Spike reports: `docs/spikes/` (index in [`docs/spikes/README.md`](../spikes/README.md)).
- Standards validator: `tools/validate_standards.py` (run via `python tools/dev.py verify`).
- Standards tests: `game/tests/unit/tools/test_next_era_standards.py`.
- Verification: `docs/design/ww1_standards.json` is validated in CI with all
  other static checks.
