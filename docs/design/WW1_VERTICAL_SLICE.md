# WW1 Vertical Slice & Build Order

**Status:** Adopted slice definition (2026-12-27); **in progress (2026-12-28)**.
Gate 0 decisions recorded; Gate 1 look-dev assets/labs, pure rules/parity,
stand-alone audio runtime/animation library, perf tooling, active WW1 catalogs,
side-selectable contracts, identity and save v3 hard reset, the active WW1 UI
re-theme (operations-table/trench map, side badges/markers, WW1 soldier/weapon
previews), the compiled 256 m Juniper Trench pocket world look-dev lab
(`docs/lookdev/POCKET_WORLD.md`) and the WW1 trench mission runtime
(`docs/lookdev/TRENCH_MISSION.md`) are implemented and tested. The normal local
solo contract flow now plays the WW1 trench mission through the generic
data-driven `mission_flow` host (era profile + mission runtime data, normalized
result -> GameState progression/permadeath/journal/save, Results handoff); the
legacy WW2 mission scene/world remains only for the existing ENet LAN co-op
path and legacy tests/probes. External Gate 1 blind/manual review and full
Gate 1 sign-off, WW1 co-op mission replication, manual interactive/listening
QA and Gates 2-5 remain pending. Governed by
[`docs/design/ww1_standards.json`](ww1_standards.json),
[`WW1_QUALITY_STANDARDS.md`](WW1_QUALITY_STANDARDS.md) and
[`NEXT_ERA_CARRYOVER.md`](NEXT_ERA_CARRYOVER.md).
**Playtest-stage redesign update (2026-12-28, design only):** the signed
[`MERCENARY_AND_SECTION_WORK.md`](MERCENARY_AND_SECTION_WORK.md) contract and
[`PLAYTEST_ROADMAP.md`](PLAYTEST_ROADMAP.md) sequence replace the inherited
four-class/XP/rarity/equip slice language with personal mercenaries (3-trait
capability-domain traits, max 2 bonded mods, pattern/kit-tier/manifest-resolved
kit), 8 WW1 universal patterns + crew tasks/generic fallbacks/field stores,
tiered recruitment/economy/ledger, deeds/Legend/Hall/Veterans/Roll of Honour,
Section Work co-op (revive capability, team relief, 1–7 scaling) and clean v4
`janus-company-v1` save. Until roadmap phases land the implemented code still
runs the old rules; Gates 1–5 remain unsigned and manual QA/co-op replication
pending.

## Slice Identity

- **Era:** WW1 Western Front, September 1916, Somme/Ancre sector; British/
  Commonwealth vs German Empire. British/Commonwealth is the anchor art/UX
  identity, **but the map is reusable from either side: the player accepts
  contracts from either the British or German side** and plays that side's
  uniforms, weapons, spawns and objectives on the same sector/pocket. Side is
  data (`player_side`), not hard-coded player-vs-enemy geometry; attack/defense
  directions, trench lines and spawn anchors parameterize for both sides.
- **Sector:** `ancre_trois_tilleuls` — 1024 x 1024 m depth-axis sector (depth Z
  bands below), scalable later to 2000 x 1200 m. Art-directed overcast
  dawn/mist/mud-rain palette; period-authentic trench names.
- **First playable pocket:** `juniper_trench` (**Juniper Trench**) — a
  256 m frontage playable pocket inside the sector around the Allied front
  line, the No Man's Land crater/wire belt and the German front line (about a
  quarter of the full sector frontage). The compiled/pocket implementation
  uses a 256 x 320 m depth envelope (z in [-160, 160], sector-aligned node
  coordinates) so both rear support areas and the farm/mill landmarks fit
  inside the playable boundary; see `docs/lookdev/POCKET_WORLD.md`.
- **Framing:** keep **Janus Company** as a contracted specialist company
  attached to divisional staff, so roster/orders/XP/permadeath carry over.
- **Movement/feel:** heavy simulation movement — slower stamina-limited
  movement with a 180 stamina sprint budget (9/s drain, 18/s recovery, 1.0 s
  exhaustion cooldown), double-time sprint disabled while aiming/crouched,
  slower weapon handling/ADS, contextual vault/ladder/climb/mantle and a
  grounded ~0.98 m jump that clears low steps/debris but not 2.3 m trench
  walls; 0.55 m step-up/step-down plus kit collider support/blocking (2026-12-28
  playtest revision supersedes the earlier no-jump decision). Solo-viable by
  any role with slower generic fallbacks.
- **First-slice exclusions:** gas alarms/masks/gas warfare, vehicles, campaign
  meta, second pocket, French/US factions, full raid/rescue/OP/strongpoint
  mission set.
- **Roles (current implemented legacy of slice; superseded by signed
  redesign for implementation phases):** `rifleman` (SMLE / Mills / bayonet;
  Lewis Gun as kit), `bomber` (grenades/demolition/wire cutting), `sniper`
  (scoped SMLE/observation), `signaller` (field telephone/whistle/revive/
  report support). Mission completable solo by any role with slower generic
  fallbacks. **Signed redesign:** no classes/caps; 8 WW1 kit patterns
  (line, marksman, heavy, skirmisher, sapper, signaller, medic, duelist) with
  soft labels, capability-domain traits/mods, crew tasks with generic
  fallbacks + field stores, capability revive, team relief/abandon-downed,
  and 1–7 count/lane/frontage scaling — see
  `MERCENARY_AND_SECTION_WORK.md` §2/§5 and `PLAYTEST_ROADMAP.md`.
- **Weapons/core roster:** SMLE No.1 MkIII, Gewehr 98, Webley Mk VI, Luger P08,
  Lewis Gun, MG08/15 (enemy world/emplacement), Mills No.5, Stielhandgranate
  M1917, Pattern 1907 bayonet, trench club. Second wave: French/US (Berthier/
  Lebel, Springfield M1903, Chauchat, M1911, Ruby, Vickers, F1).
- **Client/network:** host-authoritative 1 host + 6 clients (7 players max);
  compact `sector_state` snapshots; protocol bump v3; late-join rejected while
  mission active.
- **Missions in first slice (2 on same pocket, side-parameterized; both sides
  contractable):**
  - `ww1_over_the_top` ("The Push" / Over the Top): assault under a creeping
    barrage from the contracted side's support/front line; breach wire lanes,
    cross No Man's Land, clear the opposing front trench/traverse, take
    strongpoint/ruin/pillbox objective, repel counterattack, relief handover.
  - `ww1_stand_to` ("Hold the Line" / Stand-to): defend the contracted side's
    front trench/aid post through escalating waves from No Man's Land/opposing
    line; relief handover at the end.
  - The same `juniper_trench` pocket and `ancre_trois_tilleuls` sector must
    accept orders from both British and German sides (side drives kit/weapon
    set, spawn/objective anchors and enemy faction); the first slice must smoke
    both contract sides.
  - Deferred to second slice: gas/masks, night Trench Raid (stealth/prisoner/
    intel), communication-trench strongpoint raid, rescue/relief,
    OP/wire-cutting.

## Sector Layout (`ancre_trois_tilleuls`, 1024 m depth axis)

| Z band (m) | Zone | Content |
|---|---|---|
| 0-170 | Allied rear/services | Dirt track/light railway spur, supply dump, field kitchen, aid post tent/Nissen hut, gun pits behind earth berms, billets/ruined farm, communication trench heads, casualty clearing post |
| 170-300 | Allied support/reserve | Zigzag support line with fire steps/duckboards, dugouts every 40-60 m, MG/mortar posts, reserve dugouts 3-5 m deep, wire, latrines, bomb stores |
| 300-430 | Allied front line | Fire bays + traverses every 5-7 m, sandbag parapets, revetment, duckboards/sumps, fire-step boards, listening posts/saps, strongpoints at sector boundaries, wire belts 8-25 m ahead with gaps/lanes |
| 430-700 | No Man's Land (~270 m) | 250-500 craters (dense near lines, flooded basin), sunken road/drainage ditch, shattered orchard/wood, ruined farm "Ferme des Trois Tilleuls" on low spur with cellar, abandoned sap/listening post, tangled wire/debris, tasteful equipment/helmet silhouettes |
| 700-830 | German front line | Deeper timber/corrugated/concrete revetment, traverses/fire bays, MG bunker/pillbox strongpoint, 3-4 m stair-entry dugouts, thick wire + knife rests, minenwerfer pits, concrete observation post |
| 830-1024 | German support/rear | Support/communication trenches, ruined brick mill/chateau edge with enterable cellars (120-200 m2), battery positions, aid post, tram tip, counterattack staging |

**Relief:** gentle rolling plateau (5-12 m variation, not flat); 3-5 m spur
under farm/mill, 2-4 m sunken road notch, crater depressions 0.5-1.8 m;
micro-relief from ruts/banks. No giant decorative hills.

**Landmarks:** A ruined farm "Ferme des Trois Tilleuls" (NML centre-right,
cellar, orchard stumps, well); B flooded crater basin/old mill pond with
duckboard causeway fragments and half-submerged cart (NML centre-left); C
"Strongpoint Pillbox" concrete MG bunker at German front right; D ruined brick
mill/chateau + enterable cellar at German rear; E Allied aid post/dugout as
spawn/defense anchor; micro landmarks (graves, crucifix, abandoned sap, shell
dumps, crashed observation balloon/supply cart, shattered trees, lone pollard
willow).

**Trench network target:** two continuous front systems (~1 km each), 2-3
support runs (~600 m each), 8-12 communication trenches (60-150 m), 2-3 saps/
listening posts, 3-4 MG posts/strongpoints, 8-12 dugout entrances, total 3-4 km
trench. Geometry uses flat/compiled height pads + additive modular kit for the
first slice (do not carve 1.8 m trenches into the old 16 m grid); validate
movement/collision/cover with the 0.30 m capsule (0.60 m diameter; playtest-2
round 2), 0.35 m floor snap and 46
degree floor angle. NavMesh/cover nodes follow trench splines.

## Look-Dev & Feel Lab (the first build)

**Look-Dev Lab (Gate 1) is the go/no-go before any broad content/code work.**

Scope:
- One 30 m trench bay on a 128-256 m terrain patch using compiled 0.5 m
  heightfield + opaque baked-splat terrain material (<=8 samples, no fragment
  fbm/alpha overlays, separate puddle/water mesh), overcast CC0 HDRI + low sun,
  2048 2-split shadows, modest fog/glow, no SSAO default.
- Modular Blender/CC0 PBR pieces: duckboards, revetment, sandbags, wire/
  concertina, 2-4 craters, fire step, traverses, parapet/parados, shattered
  tree/stump, rubble; ~30 m hero stretch + backdrop.
- British and German 1916 soldier silhouettes (Brodie/Stahlhelm, khaki drab vs
  feldgrau, tunic/webbing/puttees/boots, LOD0-2/impostor) at mature art quality.
- Hero SMLE No.1 MkIII + Gewehr 98 (glTF LOD0 with moving bolt/trigger/mag,
  sockets, 2K PBR), Mills bomb, wire, crater, first-person rigged arms with
  fingers; Forward+ 1600x900 + 1920x1080 screenshots.
- **Gate 1 review:** blind reviewers identify "WW1 Western Front trench", do
  not call it placeholder/bad, helm/silhouette readable at 40 m, materials
  respond to overcast lighting, measure frame time/draws/VRAM within standards.
- **Rifle Feel Lab (Gate 3):** isolated scene with one character rig, SMLE or
  Gewehr 98, traverse wall, AnimationTree layers, two-bone IK, camera/weapon
  feel stack, event-driven audio/FX; scripted input sequences meeting
  `ANIMATION_FEEL.md` targets (ADS raise, bolt cycle, reload, footstep/slide,
  recoil/FX/audio sync, <=1 ms animation+IK CPU). Includes pure timeline rules
  and headless fixtures.
- **Grey-box trench gameplay (Gate 2 companion):** one fire bay + fire step +
  ladder/vault + crouch/cover + wire gap + 2-3 enemy riflemen + MG08 arc; prove
  5-30 m trench fight and movement feel before sector build.

## Acceptance Criteria (Slice)

- **Pacing:** solo and 2-4 player co-op median completion 10-15 min assault,
  11-14 min defense; first contact 60-110 s; >60% of time in NML/trench combat
  beats; no required objective >200 m path distance from spawn; relief end
  <=90 s after last wave/objective.
- **Role value:** every role has a unique mandatory-or-strongly-advantageous
  action (Bomber wire/dugout; Sniper MG spot/overwatch; Signaller revive/report;
  Rifleman bay assault), and solo is completable by any role via slower generic
  paths.
- **Combat feel:** bolt-action cycle, clip loading, grenade arc/fuse, wire cut,
  bayonet and MG suppression feel responsive in grey-box and Feel Lab; enemies
  use trench traverses/dugouts/MG lanes rather than open-field circling; barrage
  timing readable without a text wall.
- **Visual gate (Gate 4):** Forward+ 1080p probes of own fire bay, NML crossing
  under barrage, traverse fight, relief handover identify as WW1 trench and are
  not called placeholder/bad; stable >=60 fps at 1080p on GTX 1070 Ti stations;
  mission ready <=4 s warm / <=6 s cold; budgets in standards met.
- **Side reuse:** both British and German contracts can be accepted on the
  shared sector/pocket; side drives kit/weapons/uniforms/spawn/objective
  orientation and enemy faction; Trench network/landmarks are not player-side
  hard-coded.
- **Heavy simulation movement:** stamina-limited movement/sprint (no sprint
  while aiming/crouched), slower ADS/handling, contextual vault/ladder/climb/
  mantle, grounded jump (~0.98 m apex; cannot clear trench walls), 0.55 m
  step-up/step-down with kit collider support/blocking; movement/capsule/cover
  tests pass.
- **Invariants/regressions:** permadeath, no regen, friendly fire off, host
  authority, local saves, $0 verified; current v3 profile hard-resets v2; the
  signed redesign replaces this with fresh **v4 `janus-company-v1` hard reset
  below v4, no v3→v4 migration** (Phase 1); deterministic sector snapshot
  round-trip; ENet lobby + trench mission headless smoke passes for both sides;
  no new runtime dependency; gas/masks not required in this slice.
- **UX:** current Command Post -> Orders (trench map) -> Kit -> Loading ->
  Mission -> Results works without dead ends; signed redesign target is
  3-tab `DEPLOY`/`SECTION`/`LAN` shell with dossier/draft/Hall/results
  person-first debrief (Section Work credits, ledger, deeds; no XP/levels);
  text stays sparse/atmospheric per UI standards.
- **Audio (Gate 5):** layered CC0 48 kHz directional soundscape, no synthetic
  tones, loudness/master limiter targets met, manual headphone/speaker + 2-PC
  LAN listening QA signed off.

## Build Order

Ordered so the look/feel risks fail early and cheaply; parallelizable by area
once gates pass.

| Step | Work | Gate / exit | Rough effort |
|---|---|---|---|
| 0 | **Gate 0 decisions recorded (2026-12-27)** — see decisions table below | Gate 0 complete | done |
| 1 | Install Blender 4.2 LTS + MPFB2 2.0.18 locally (approved); 1-day Terrain3D v1.1.0 eval vs in-house clipmap; terrain compiler (`TerrainField` 0.5 m + splat/water/trench spline data + parity fixtures) | Terrain path chosen; compile 1 km2 with no hitches | 3-5 days |
| 2 | **Look-Dev Lab:** 30 m trench bay + terrain material stack + British/German cohort + SMLE/G98 + Mills/wire/crater + lighting; render/critique/iterate | **Gate 1 (go/no-go)** | 3-5 days code + art authoring; character/weapon authoring ~10-20 days |
| 3 | **Rifle Feel Lab + grey-box trench:** rig/FP arms, weapon split parts/sockets, timeline rules, AnimationTree/IK, camera feel, event-driven audio/FX, heavy-simulation movement/stamina/grey-box trench/cover test | **Gate 2/3** | 8-12 days |
| 4 | Render/streaming foundation: kill legacy transparent ground patches/terrain shader; opaque baked-splat chunked terrain; shared materials/atlases; chunk MultiMesh/merged kits; async streaming; 2048 shadows; quality tiers; `perf_probe` + F3 overlay + structural tests | Station sweep within 1080p High budgets | 12-20 days |
| 5 | Character/weapon production for slice: British+German kits (LOD0-3/shadow/impostor, code-one skeleton + fingers), FP arms; SMLE, G98, Webley, Luger, Lewis, MG08/15, Mills, Stielhandgranate, bayonet, club; provenance manifests | **Gate 2** hero benchmarks locked | Art ~8-15 weeks total (two artists faster) |
| 6 | Trench kit + Juniper pocket build: ~30-35 modular pieces, craters, wire gaps, dugouts, ruins/landmarks, terrain paint, lighting/weather presets, collision/cover/nav data; 256 m playable pocket on 1024 m sector | Playable pocket meets art/perf review | 5-10 days + art |
| 7 | WW1 rules/content pivot (**active catalog/contract/identity/save-v3, UI re-theme, pocket world and trench mission solo flow done 2026-12-28; legacy `legacy_ww2_*` catalogs/scene retained only for ENet LAN co-op/legacy tests**): `ww1` eras/weapons/enemies/roles/identity/origins/orders + era profile/runtime registry, fresh v3 save schema with hard-reset local profiles, side-selectable contracts/orders, trench-sector map/UI previews, Python/GDScript parity + tests, generic data-driven mission flow host and normalized result/progression/permadeath/journal/save wiring | All existing tests green; delete legacy catalogs/assets with legacy scene; multi-era UI tokenization/save/extra eras deferred to multi-era stream | 5-8 days |
| 8 | Trench sector/mission runtime: pure sector phase/barrage/wire/wave/relief rules (Python+GDScript parity), lean `trench_mission.gd` reusing combat/player/enemy/net helpers, 2 missions parameterized by side, host-authoritative snapshots + protocol v3, ENet smoke for both sides | Both missions playable solo + co-op from British or German contract; smoke green | 8-12 days |
| 9 | UI/orders/copy/audio content: **WW1 trench map/orders/kit/copy/loading/onboarding/results/preview UI re-theme done 2026-12-28** (minimal atmospheric operations-table UI; Forward+ 1600x900/1920x1080 probes reviewed; manual accessibility QA pending); CC0 audio catalog/bus graph/runtime module exists standalone - layered weapons/ambience/UI foley still to wire into gameplay with source/licence manifest | UI flow + budgets pass; P0 audio integrated | UI 3-4 days; audio 3-5 weeks |
| 10 | Slice lock, performance soak, manual QA, docs/site/release: 5-minute live barrage/combat soak at fixed stations (gas deferred), full regression suites/smokes, audio listening + 2-PC LAN + clean install/update + visual/accessibility QA; update CURRENT_STATE/CHANGE_MAP/KNOWN_ISSUES | **Gate 4/5** | 4-8 days |

### Effort & cost summary

- **Engineering:** ~40-65 engineer-days for the 2-mission slice (gameplay/rules/
  runtime ~26-40 days + rendering foundation ~12-20 + tooling/QA/soak), excluding
  art/audio content; a 1-mission cut is ~18-26 days plus art.
- **Art (dominant cost):** terrain/trench kit ~10-14 weeks one artist + part-
  time engineer; characters British+German ~2-5 weeks (full four factions 6-10
  weeks); weapons 10-asset core ~50-75 person-days (~5-15 weeks per artist
  count); animation P0 ~45-60 clips (35-55 person-days after the 8-12 day Feel
  Lab); audio ~3-5 weeks. Without human 3D/animation/audio capacity, commission
  or approve a licence-compatible asset purchase; code-only cannot reach the
  visual bar.
- **Mandatory cost:** $0 software (Godot 4.8, Blender, MPFB2/MakeHuman CC0
  assets, Poly Haven/ambientCG, CMU/Quaternius CC0, 7-Zip/Python). Optional
  one-time spends only with explicit approval: Quaternius Pro/Source ~$10-15,
  weapon pack ~$25-80, commissioned art/audio.

## Gate 0 Decisions (Recorded 2026-12-27)

These decisions are binding and mirrored in `gate0_decisions` in
`docs/design/ww1_standards.json`. No TBD decisions remain before the Look-Dev
Lab.

| # | Decision | Chosen (2026-12-27) |
|---|---|---|
| 1 | Faction/setting, side reuse & battle name | British/Commonwealth anchor, fictionalized Ancre sector Sept 1916; **shared map/pocket reusable from either side — contracts accepted from British or German side**; both sides need player kit/side-parameterized missions |
| 2 | Janus framing | Contracted specialist company attached to divisional staff |
| 3 | Visual bar & art pipeline | Grounded realistic PBR (Battlefield 1/Verdun-class in-engine fidelity); in-house Blender 4.2 LTS + MPFB2 + CC0 pipeline first, `$0`; no paid packs unless Gate 1 fails and a later purchase is approved |
| 4 | Existing save policy | **Hard reset local profiles** on WW1 activation: fresh v3 profile; no WW2 XP/roster/identity carried over |
| 5 | Movement verbs | **Heavy simulation movement:** stamina-limited walk/sprint (sprint disabled while aiming/crouched), slower weapon handling/ADS, contextual vault/ladder/climb/mantle, grounded jump enabled by 2026-12-28 playtest revision (~0.98 m apex, low obstacles only; supersedes no-jump) |
| 6 | Solo viability | Fully solo-viable by any role with slower generic fallbacks; co-op 1-7 first class |
| 7 | First slice & mission structure | 2-mission `Juniper Trench` slice (`ww1_over_the_top` assault + `ww1_stand_to` defense) on same 256 m pocket, both sides contractable; campaign later |
| 8 | WW2 content disposition | **Delete WW2 content** from working tree as WW1 replaces it (no in-repo archive/data/archive/wwii); git history/tags/releases preserve legacy build |
| 9 | Gas & content rating | **Defer gas alarms/masks/warfare**; first slice is combat-only (barrage, wire, trenches, rifles/MGs/grenades/bayonet) with restrained casualty treatment |
| 10 | Scope & spend | 2-mission slice; in-house `$0` first; any paid one-time spend requires separate explicit approval |
| 11 | Art direction palette/post | Grounded realistic overcast Somme dawn/mist/mud-rain, restrained post; validate against reference at Gate 1 |
| 12 | Trench traversal/capsule | 0.30 m capsule (0.60 m diameter; playtest-2 round 2) / 0.35 m floor snap / 0.55 m step-up / 46 degree floor max + asymmetric wall-only ring, ledge step-off/fall (safe 1.8 m, 14 dmg/m, cap 60, min health 1), angular terrain wall glide, smooth bidirectional ladder/vault/climb assists + grounded ~0.98 m jump; expanded hold/objective zones (fire bays 12 m / traverse 10 m / strongpoint 15 m); heavy-simulation stamina tuned to 180 max / 9 per s drain / 18 per s recovery / 1.0 s cooldown from 2026-12-28 playtest feedback |

Playtest revision (2026-12-28): user feedback reversed the Gate 0 "no
decorative jump" decision for playtest traversal — a grounded jump is enabled
(apex ~0.98 m; clears low sandbag/parapet steps and debris but not 2.3 m trench
walls), step-up is raised to 0.55 m with kit collider support/blocking, sprint
stamina is raised to 180 (20 s full sprint vs the earlier 6.25 s), mouse-look X
is fixed, and ladder traversal uses smooth mount/climb/dismount motion with a
procedural hand-on-rung/weapon-lowered pose. See `gate0_decisions` in
`docs/design/ww1_standards.json`.

## Top Risks & Mitigations

1. **Art capacity is the real blocker** (not engine or code). Mitigate with
   Gate 1 look-dev lab before content/code churn, modular kits, shared atlases,
   and early decision on artist/commission/purchase.
2. **CC0 WW1 kit scarcity:** no complete realistic rigged British/German WW1
   uniform kit exists in CC0; MPFB2 bases + custom garments/gear/helmets are
   required. Budget art time honestly; avoid tinted modern/civilian GLBs.
3. **Trench geometry/navigation:** 1.1-1.3 m floor, fire steps <=0.34 m,
   traverses, ladders/vaults, cover/nav along splines; prototype grey-box
   early and validate with capsule/floor rules.
4. **Performance:** old transparent ground overlays and unique materials must
   be removed, not tuned; enforce `perf_probe` baseline before/after every
   rendering PR and structural tests; avoid SSAO/SSIL/SDFGI default.
5. **Audio licensing/directionality:** CC0-specific gun scarcity; layer
   recorded bases + original foley; avoid BBC/Sonniss; no built-in HRTF (use
   occlusion/reverb/tails/crack-boom); manual listening still required.
6. **Animation/layout scope creep:** build Feel Lab first; keep gameplay timing
   in pure rules; avoid growing `mission.gd`; extract shared helpers before
   deleting legacy WW2 path.
7. **Manual QA gaps:** headless tests cannot prove visual realism, directional
   audio or game feel; schedule manual 1080p, headphone/speaker, 2-PC LAN and
   reference-GPU review at each gate.
