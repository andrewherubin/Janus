# WW1 Quality & Level-of-Detail Standards

**Status:** Adopted standards (2026-12-27) for the next era (`ww1`).
Implementation has not started; the current WW2-era build remains the shipped
prototype. Numeric limits are canonical in
[`docs/design/ww1_standards.json`](ww1_standards.json) and validated by
`tools/validate_standards.py`. Where spike estimates differed, the values below
are the reconciled project standard and supersede the individual report
suggestions.

Reference target: **Godot 4.8 Forward+, 1920x1080, 60 fps on the local GTX 1070
Ti 8 GB** (`High` preset), with `Low/Medium/Ultra` tiers defined up front.
Frame targets: average <=16.67 ms, p95 <=18.5 ms, p99 hitch <=33 ms, never
sustained below 50 fps during peak barrage/gas/combat. Warm mission ready <=4 s
(cold <=6 s); streaming commit <=8 ms on rare boundary frames.

Related docs: [Carryover ledger](NEXT_ERA_CARRYOVER.md),
[Vertical slice](WW1_VERTICAL_SLICE.md), [Rendering spike](../spikes/RENDERING_PERFORMANCE.md),
[Terrain spike](../spikes/WW1_TERRAIN_MAP.md),
[Characters spike](../spikes/REALISTIC_CHARACTERS.md),
[Weapons spike](../spikes/REALISTIC_WEAPONS.md),
[Animation spike](../spikes/ANIMATION_FEEL.md),
[Audio spike](../spikes/REALISTIC_AUDIO.md),
[Gameplay spike](../spikes/WW1_CORE_GAMEPLAY.md).

## Approach Rules (Binding)

1. **Authored, not procedural placeholders.** Hero characters, weapons,
   uniforms, trench modules, ruins and key props are Blender/MPFB2-authored
   (or licence-approved) meshes with baked PBR maps, named parts/sockets and
   hand-validated LOD chains. Procedural primitive OBJs are fallback/test-only,
   never shipped hero art.
2. **Realism over noise.** Overcast WW1 palette, opaque terrain with baked
   control maps, physical material response (mud/earth/wet wood/canvas/steel),
   restrained post-processing and readable silhouettes; do not hide missing art
   with fog/grain.
3. **Map reused from either side / heavy simulation.** The same Ancre
   sector/pocket is reused for British or German contracts; player side is
   data (`player_side`) driving uniforms/weapons/spawns/objective orientation,
   not hard-coded geometry. Movement is heavy simulation: stamina-limited
   movement/sprint, no sprint while aiming/crouched, slower ADS/handling,
   contextual vault/ladder/climb/mantle and (after the 2026-12-28 playtest
   feedback revision) a grounded jump with ~0.98 m apex that clears low sandbag/
   parapet steps and debris but never 2.3 m trench walls. Gas/masks are
   deferred from the first slice.
4. **Offline bake + streamed runtime.** Terrain, splat/control maps, trench
   strips, chunk meshes, LODs, atlases, nav/cover data and anchors are built
   offline; runtime loads chunks/resources asynchronously instead of generating
   world meshes on the main thread.
5. **Share resources.** Share mesh/material/texture/skeleton resources across
   variants; instance via MultiMesh/chunks; use instance uniforms/vertex data
   instead of per-tint or per-UV materials. Unique meshes/materials multiply
   draw calls and are treated as a performance bug.
6. **Gameplay timing is pure rules.** Weapon fire/bolt/reload, melee/grenade,
   barrage/counterattack windows and damage resolve in deterministic rules.
   Animations, audio and FX follow method/event tracks and never decide damage
   or action completion.
7. **Every claim has a reproducible gate.** Fixed 1080p performance stations,
   automated structural budgets and manual visual/audio QA signs off the stated
   bar. Headless tests cannot prove realism or directionality.

## Performance & Rendering

### Frame split (GTX 1070 Ti, 1080p High)

| Area | Budget |
|---|---:|
| GPU typical total | <=13.5 ms (>=3 ms headroom inside 16.67 ms) |
| Terrain + terrain shadows | <=7.5 ms |
| World props/kit/ruins/vegetation | <=3.5 ms |
| Characters/weapons/FX/UI/post | <=2.5 ms |
| CPU typical total (gameplay/scripts + physics + submission) | <=10.0 ms |
| Physics tick | <=4.5 ms (down from ~7-8 ms live) |
| Streaming commit (rare boundary frame) | <=8.0 ms |

### Render budgets (1080p High; Medium/Low scale down)

| Item | Standard |
|---|---|
| Draw calls | main pass <=200 typical / <=250 hard; total incl. shadows/transparents <=800 avg / <=1,100 peak (Medium 600/900, Low 400/600) |
| Primitives | <=1.5M typical / <=2.2M peak main+shadow; visible scatter <=1.2M; shadow <=250k |
| VRAM | process video <=1.5 GB: textures <=700 MB, buffers <=200 MB, render targets+shadow <=300 MB, streaming cache <=512 MB |
| Texture budgets | terrain <=160 MB, sky <=32 MB, character roster <=120 MB compressed, hero weapons <=75 MB, runtime textures <=2K |
| Scene tree / objects | rendered geometry <=2,500, active chunks/MMI layers <=180, active nodes <=2,500, active colliders <=600 |
| Lighting | 1 sun + 1 shadowless fill; <=64 shadowless local lights in view (hard cap 128); 0 shadowed local default (1 optional Ultra) |
| Sun shadows | High: 2048 atlas, 2 splits, 80-100 m, filter quality 2; Ultra: 4096, 2-4 splits, 100-130 m, filter 3; Low: 1024-2048, 1-2 splits, 50-70 m |
| Post | SSAO off by default (baked AO; quality 1 optional only if perf gate passes); SSIL/SSR/SDFGI off default (Ultra experiment only); subtle volumetric fog allowed (~0.3 ms when tuned) |
| Particles/decals | GPU particles <=800 typical / 1,500 cap; GPU rain <=8,000 active; decals <=64 visible; transparency limited to water/smoke/gas/glass/decals |
| Tiers | Low: 0.67 render scale/FSR bilinear + FXAA, 1024-2048 1-2 split shadows, 0.5 scatter, fog off; Medium: 0.77-0.85 FSR2 + FXAA, 2048 2 splits, 0.75 scatter; High: native 1080p FXAA, 2048 2 splits, 1.0 scatter; Ultra: native+TAA, 4096 4 splits, 1.0-1.25 scatter. Store tier/render scale/upscale in profile settings |

**Banned on the reference path:** full-screen alpha-blended ground overlays and
fragment-fbm terrain noise; unique per-tint materials; runtime world mesh
generation; synchronous world rebuilds; default 4096 shadows; default SSAO/
SSIL/SSR/SDFGI; >2,500-scene-node worlds.

**Required profiling:** commit a reproducible `perf_probe` station sweep
(1080p/1440p, fixed trench/NML/ruin/overview stations, warmed avg/p95/1% low,
draw calls/primitives/objects/VRAM/physics ms, same-machine baseline tolerance)
and an F3 debug overlay before claiming numeric performance. Headless/no-GPU
machines skip cleanly; CI never requires a GPU. Tooling, stations, committed
baseline, overlay API and structural budget tests are documented in
[`WW1_PERF_GATE.md`](WW1_PERF_GATE.md).

## Terrain & Map

- **Layout/scale:** 1024x1024 m depth-axis slice scalable to 2000x1200 m
  (rear -> support -> front -> ~270 m No Man's Land -> German front -> rear).
  First vertical slice uses the `Ancre / Trois Tilleuls` sector and a 256 m
  playable pocket.
- **Side-agnostic reuse:** the sector/pocket is reused for British or German
  player contracts; trench systems/landmarks/anchors are parameterized by
  `player_side` and opposing side, not hard-coded to one player faction.
- **Heightfield:** compiled 16-bit 0.5 m source of truth (8.4 MB/km2); replace
  analytic `TerrainHeight` with `TerrainField` + parity fixtures; 64 m chunk
  clipmap/LOD rings (evaluate MIT Terrain3D v1.1.0 for one day, fall back to
  in-house clipmap); per-region height collision; async streaming.
- **Tris:** terrain 80-150k typical, hard cap 300k; clipmap LODs; terrain casts
  shadows through a reduced-LOD proxy/near cascades only.
- **Trench geometry:** authored angular zigzag spline network with cross-section
  profiles (2.1-2.5 m deep, 1.1-1.3 m floor, <=0.34 m fire step, parapet/
  parados, sumps, traverses every 5-7 m), carved into heightfield for collision
  plus 4-6 m corridor strip meshes at 0.2-0.25 m cross-section and a modular
  kit (duckboards, revetment, sandbags, wire/concertina, dugout, debris).
  Validate with the 0.30 m capsule (playtest-2 round 2; 0.60 m diameter),
  0.35 m floor snap and 46 degree floor angle.
- **Materials:** 8-10 layers total: 4 hero 2K (wet mud, chalk/clay, broken
  earth, residual grass), 4-6 secondary 1K; shader samples <=8 textures;
  height blending, triplanar steep-wall layer, noise-texture macro variation
  (no fragment fbm), detail normals; near-field POM/displacement optional;
  separate depth-faded water mesh required; runtime textures <=2K.
- **Kit/props:** repeated modules <=1,500 tris (sandbag cluster <=180,
  duckboard <=140, revetment panel <=400), unique ruin pieces <=5,000 tris,
  colliders 1-4 primitives/module, merged 32-64 m static chunks with <=4
  surfaces and 2-3 LODs, chunked MultiMesh scatter with custom AABBs/visibility
  hysteresis. Visible MultiMesh/prop instances <=8,000 (3,000-6,000 target),
  >=80% small props shadowless/visibility-ranged.
- **Density targets per 1 km2 slice:** 2.5-4.0 km trench network; 250-500
  craters in No Man's Land; 15-30 ruin shell structures with 3-5 enterable
  cellars/dugouts/aid posts; 15k-30k sandbags, 1,000-2,000 duckboard modules,
  2,500-3,500 wire pickets; 2,000-5,000 rear grass/weed cards only.
- **Lighting/post:** overcast CC0 HDRI, muted low sun, 1 sun + fill, pooled
  shadowless practicals/flares, depth/height fog + subtle volumetric fog,
  glow/restrained post; no SSR/SSIL/SDFGI default.

## Characters

Start with **British/Commonwealth + German (1916-1918)**; French/US later.
Reuse one body/rig/atlas per faction with modular gear swaps; all variants share
mesh/skeleton/textures.

| Item | Standard |
|---|---|
| Skeleton | 50-65 bones, humanoid profile/BoneMap (no hardcoded gameplay bone names), 30 finger bones (3 x 5 fingers x 2 hands), optional jaw/eyes for hero, toe/ball + root; <=4 weights/vertex |
| LOD0 soldier | 25-35k tris target, hard cap 40k; 1 skinned mesh, <=3 material slots target (hard cap 4); <=12 draw calls/visible LOD0; 0-15 m / showroom |
| LOD1 | 10-15k tris, <=3 materials, 15-35 m |
| LOD2 | 4-6k tris, <=2 materials, 35-70 m, shadow proxy only/off |
| LOD3/impostor | 1.2-2.5k tris or 2-plane/8-view impostor, 1 material, >70 m, shadows off |
| Shadow proxy | 0.8-1.5k tris, 1 material, replaces LOD1/2 in shadow pass 15-40 m |
| Textures/VRAM | 2K max LOD0, 1K LOD1/2, 512 far; 8-14 MiB compressed/variant; <=120 MiB compressed for full launch roster; shared faction atlas |
| First-person arms | Dedicated skinned FP arms mesh with fingers, 8-12k tris target (hard cap 15k), <=2 material slots, 2K maps, 2-3 surfaces; no full-body render in first person |
| Animation update | <=8-12 full-rate AnimationTrees within 30 m; simplified/15 Hz or clip-LOD out to ~70 m; frozen/idle beyond; <=24 active AI actors |
| Source workflow | Blender 4.2 LTS + MPFB2 2.0.18 + CC0 MakeHuman assets + CC0 Poly Haven/ambientCG maps; custom-authoured WW1 garments/gear/helmets (offset shells alone fail); bake high-poly -> retopo -> UV -> PBR -> LODs; no single-material 300k-triangle GLBs; no modern/civilian GLB recolours |

Visual acceptance: credible anatomy/hands, readable helm/webbing/collar/boots
silhouette at 40 m, cloth/leather/steel material separation, no stretched/blobby
garments, no missing finger grip. Hero faces need PBR skin/eyes/hair finish;
rank-and-file can share a small variant pool.

## Weapons

Hero weapons are Blender-authored assets in glTF/GLB with named moving parts and
sockets; runtime maps <=2K (albedo + OpenGL normal + ORM; 1-2 material slots).

| Item | Hero FP LOD0 | LOD1 / third-person | World / dropped |
|---|---|---|---|
| Rifle / SMG / LMG | 25-38k tris target (hard cap 45k) | 8-12k tris | 1.5-4k tris |
| Pistol / grenade / melee | 6-15k tris | 3-6k tris | 0.8-2k tris |
| Textures | 2K max | 1K | 512-1K |
| Material slots | 1 target / 2 hard max | 1 | 1 |
| Moving nodes | bolt/action, trigger, magazine/clip, sling/socket, sight/scope | simplified/static | static |

- First-person assembly (arms + weapon) target <=50k tris, hard cap 60k; arms
  8-12k + weapon target <=38k. No 4K runtime textures; offline maps may be 4K.
- Required sockets: muzzle, ejection, right/left hand grips, rear/front sights.
- Core roster: SMLE No.1 MkIII, Gewehr 98, Webley Mk VI, Luger P08, Lewis Gun,
  MG08/15, Mills No.5, Stielhandgranate M1917, Pattern 1907 bayonet, trench
  club; second wave French/US (Berthier/Lebel, Springfield M1903, Chauchat,
  M1911, Ruby, Vickers, F1).
- Gate 2 benchmark: SMLE hero asset passes 1080p in-mission visual review (hip,
  ADS, reload, inspect, world dropped) before roster expansion. No procedural
  OBJ hero guns.

## Animation & Feel

- 30 fps clips (60-100 tracks max, rotation-dominant, prune scale), animation
  pack <=15 MB for slice; in-place locomotion for network-safe movement, root
  motion only for traversals/vaults/climbs; `AnimationTree` state machine +
  filtered upper-body action layer + additive layer; `SkeletonModifier3D` IK
  stack (`TwoBoneIK3D` etc.) then a thin procedural camera/weapon spring layer.
- Gameplay durations are pure rules; clips time-scaled to them. Method tracks
  emit audio/FX events; **no timer-only action completion**.
- **Heavy simulation movement baseline:** walk ~2.4 m/s, crouch ~1.4 m/s,
  double-time sprint ~4.2 m/s with a comfortable 180 stamina budget (drain 9/s
  = 20 s full sprint, recovery 18/s, exhaustion cooldown 1.0 s, minimum start
  5); sprint disabled while aiming/crouched; grounded Space jump (velocity
  5.7 m/s, gravity 16.5 m/s^2, ~0.98 m apex, 0.10 s coyote/buffer; blocked
  while aiming/crouched/traversing; cannot clear ~2.3 m trench walls) plus
  contextual vault/ladder/climb/mantle; 0.55 m step-up/step-down with kit
  collider support/blocking on the 0.30 m capsule (0.60 m diameter) / 46 degree
  slope rules; no sprint-while-ADS; movement/weapon handling deliberately
  weightier than the legacy arcade prototype (tune speeds/stamina in Feel Lab
  with telemetry + manual QA; the 2026-12-28 playtest revision reverses the
  earlier no-jump Gate 0 decision). Playtest-2 round 2 adds an asymmetric
  wall-only capsule ring, walkable upper level/parapet, ledge step-off/fall and
  terrain angular wall glide; falling uses the pure fall-damage curve
  (safe 1.8 m, 14 damage/m, cap 60, minimum 1 health; falls cannot directly
  down/kill). Manual slope/step/fall feel QA remains pending.
- **Ambient battle layer (playtest-2 round 2):** `game/src/ui/ambient_battle.gd`
  runs a deterministic seeded cosmetic 12-actor friendly/enemy background battle
  (6+6, LOD1/LOD2 shadows off, 20 Hz visual advance throttle) plus pooled
  distant tracer/flash/shell-smoke/flare spectacle reusing existing
  `artillery.distant.boom` and near weapon fire event ids (no constant ambient
  beds/detail emitters; no new runtime deps). Ambient fire is cosmetic: it never
  damages the player or mission enemies and never counts as mission
  enemies/waves/probes/objectives. Budgets live in
  `docs/design/ww1_standards.json` `ambient_battle` and are validated (12 actors,
  16-tracer/16-flash pools, Forward+ 1080p bench avg <=16.67 ms / primitives
  <=2.2M). Manual listening/visual QA remains pending.
- Timing targets (heavy-simulation tuning supersedes earlier arcade values):
  ADS raise 0.30-0.42 s / lower 0.24-0.34 s; sprint enter <=0.25 s,
  out-to-fire <=0.45 s; bolt cycle 0.60-0.85 s (unlock/back/forward/lock phases
  with casing at bolt-back); reload bolt clip 2.4-3.0 s, detachable mag
  2.0-2.6 s, MG feed 4.0-5.0 s, pistol 1.3-1.8 s, shotgun 0.45-0.65 s per shell;
  footsteps within +/-33 ms, foot slide <=5 cm, contact height error <=2 cm.
- Camera/weapon feel: existing `ViewMotionRules` bounds + sprint/landing/
  flinch/reduced-motion; aim direction never altered by feel springs/FOV/bob;
  recoil additive from `CombatBallistics`; death clip -> ragdoll blend <=0.15 s,
  settle <=2.5 s, corpse cap enforced, far deaths deterministic.
- Performance: <=1.0 ms/frame CPU animation+IK for 10-15 active actors; IK
  <=2 foot raycasts per actor at 20 Hz within 25 m; no per-frame GDScript
  per-bone sampling; no per-event node/material/mesh creation.
- Required prerequisites: final skeleton/rig, character LOD meshes, FP arms,
  weapon part rigs/sockets/manifests, movement/ADS/reload timing tables,
  `Rifle Feel Lab` headless telemetry harness. Core P0 clips for slice:
  locomotion/crouch/crawl, bolt fire/cycle, clip/mag reload, Webley reload,
  Lewis/MG feed, grenade throw, bayonet, bandage, gas mask, trench vault/
  ladder/climb, flinch/death, enemy variants. Free mocap (CMU, Quaternius UAL
  Standard CC0) for locomotion; hand-keyed first-person/weapon manipulations.

## Audio

- **No synthetic placeholder tones/loops in production.** 48 kHz, 16-bit PCM
  WAV mono one-shots for 3D sources; 48 kHz stereo OGG Vorbis 60-120 s seamless
  beds/tails/music; no peak-normalising every clip to full scale.
- **Storage:** raise audio budget from 15 MB to **60 MB** (`game/assets/audio`),
  P0 slice 25-35 MB (~300 one-shots + 8 beds), full 50-60 MB.
- **Mix/loudness:** weapon close -14 LUFS (range -16..-12), far/tail -20 LUFS,
  explosions near/far -12/-18, mechanical/foley -20 (range -24..-18), footsteps
  -24 walk/-21 sprint/-28 crouch, impacts/whiz -22/-18, UI foley -28..-24,
  ambience beds -28..-24, music -23..-20, Master <=-1 dBTP; gameplay integrated
  about -16 LUFS. Perceptual percent-to-dB slider taper; Master HardLimiter
  (-1 dBTP); gentle bus compressors/EQ/reverb sends/ducking.
- **Spatial architecture:** 24 2D + 64 3D pool slots, <=5 stereo beds + <=8 3D
  detail emitters active, <=80 concurrent streams, occlusion raycasts <=40/s,
  tight per-class max distance (stop far emitters), listener smoothing,
  Area3D reverb zones (trench/dugout/open), occlusion bus/filter, layered
  distance crossfades, supersonic whiz/crack at trajectory + delayed boom at
  speed of sound, surface footsteps, layer LOD/priorities, deterministic co-op
  audio payloads (events only; no audio replication).
- **Playtest-2 soft-mix override (2026-12-28):** asset loudness class targets
  remain unchanged, but runtime mix defaults are deliberately subtle/muted:
  `docs/design/ww1_standards.json` `audio.mix_profile` defines top-level/
  sub-bus trims (-2..-12 dB), low-pass filters, slower-attack/longer-release
  compressors, damped random volume/pitch, lower concurrency caps/cooldown
  debounce thinning, mission event trim (-3 dB), reduced reverb wet and
  intake/foley/UI gains, with **no constant ambient/wind beds or detail
  emitters in the trench runtime**; atmosphere is intermittent deterministic
  distant artillery (8-16 s intervals after 2.5-4.5 s first delay) plus
  sporadic distant battle texture (22-44 s intervals after 7-12 s) and sparse
  low-passed barrage booms (>=2.4 s). Manual listening QA is still required.
- **Sound identity:** recorded CC0 layered weapon fire/mechanics, surface
  footsteps, impacts/ricochets, multi-layer non-periodic ambience (wind/rain/
  drip/rats/wood creak, distant artillery/MG with in-range emitters), restrained
  diegetic UI foley, little/no music in gameplay, duckboard/dugout/field-
  telephone details. Gas alarm/mask filter sounds are deferred with gas from the
  first slice. Manual headphone/speaker/2-PC LAN listening QA is mandatory
  before claiming audio complete.

## Licensing & Provenance

- **Allowed by default:** CC0-1.0 and Public Domain. **Requires written
  approval + attribution:** CC-BY 4.0. **Disallowed in repo:** BBC RemArc,
  Sonniss/GDC redistribution, unverified Internet Archive uploads, unknown/ripped
  assets. Paid one-time assets (e.g. Quaternius Pro/Source ~$10-15, weapon pack
  ~$25-80, commissioned art) require explicit user approval; no recurring/paid
  services, cloud, telemetry or new runtime dependencies.
- Every committed external asset requires a provenance record: source URL,
  author, license, version/hash, attribution text and QA status. Keep raw
  masters/paid/source downloads outside the repo unless the license explicitly
  allows redistribution.
- Tools (Blender/MPFB2 GPL, Terrain3D MIT, Godot) are development tools only and
  do not add runtime dependencies. MPFB2/MakeHuman outputs and Poly Haven/
  ambientCG maps are CC0; Mixamo is not a reproducible/redistributable pipeline
  dependency (Adobe login/raw-file restrictions); CMU mocap may be used in-game
  but not redistributed as data.

## Quality Gates Summary

| Gate | Name | Exit criteria |
|---|---|---|
| 0 | Direction & roster | Faction/setting, Janus framing, art bar/production capacity, roster/cut list, save/movement policy decided |
| 1 | Look-dev lab | Trench bay + British/German silhouettes + SMLE/G98/Mills/wire/crater at 1080p; blind reviewers read WW1 trench, not placeholder/bad; within budgets |
| 2 | Hero benchmarks | SMLE passes 1080p art review; British/German character LOD chain + FP arms pass; no roster scaling before |
| 3 | Rifle Feel Lab | One rig + bolt rifle + AnimationTree/IK/camera feel + events meets `ANIMATION_FEEL.md` tolerances and telemetry tests |
| 4 | Slice content lock | Juniper Trench pocket + 2 missions + 4 roles + terrain/kit/weapons/characters/audio pass perf soak and art review |
| 5 | Release readiness | Manual listening QA, 2-PC LAN, clean install/update, visual/accessibility QA, reference-GPU soak signed off |

**Do not start UI rewrite, 5-mission content, 2 km production or WW2 data
migration before Gates 1-2 pass.** If the look-dev lab still looks bad, stop
and fix art direction/pipeline; do not proceed to code/content churn.
