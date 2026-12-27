# Rendering and World Performance Spike — Dense WW1 Battlefield

**Date:** 2026-12-27
**Branch:** `spike/rendering-perf` (base `9d120a9`)
**Status:** Spike / investigation only. No production rendering changes are in
this branch; this document and its measurements define the target architecture.
**Scope:** Dense, grounded WW1 battlefield (trenches, mud, craters, debris,
barbed wire, shattered woods/villages, rain/fog/smoke/gas/explosions/shells,
many characters, hundreds of props and practical lights) at 1920x1080, ~60 fps
on the local GTX 1070 Ti (8 GB), with scalable quality tiers.

---

## 1. Blunt Diagnosis

The current rendering approach is not primarily triangle-bound. It is
**fill-rate/overdraw-bound in the ground**, **draw-call/surface-bound in the
static world**, and **synchronously built as thousands of unique scene nodes**.
Those three properties are exactly the ones a dense, muddy WW1 battlefield
would make worse. More LODs, more MultiMesh caps, or more shadow toggles on the
current structure will not fix it.

### 1.1 What the current build actually renders

Measured from a fresh probe of `mission.gd` / `wwii_patrol` at this commit
(node counts include the whole built world; render stats are at the station
and camera noted):

| Metric | Current measured |
|---|---|
| Scene nodes (world + runtime) | 6,140 |
| `MeshInstance3D` nodes | 2,641 |
| Mesh surfaces across unique meshes | 7,631 |
| Shadow-casting `MeshInstance3D` nodes | 1,120 |
| `MultiMeshInstance3D` layers / instances / mesh surfaces | 32 / 8,562 / 105 |
| MultiMesh triangles (all instances) | 3,342,672 |
| MultiMesh shadow triangles | 120,288 |
| `StaticBody3D` / `CollisionShape3D` | 1,088 / 1,826 |
| Ground patch meshes (`ground_patch.gdshader`) | **299** |
| Water meshes (`water_surface.gdshader`) | 140 |
| Terrain-shader meshes (`terrain_ground.gdshader`) | 8 |
| Lights (2 directional + 43 non-sun) / shadowed lights | 45 / 1 |
| CPU particles / total amount | 30 nodes / 545 |
| Fog volumes | 6 |
| Mission world build (`_ready`) | 5.9–10.6 s synchronous on main thread |
| Video memory / textures / buffers at 1080p | ~1,000 MB / 686 MB / 227 MB |

The current build was measured at 1920x1080 windowed, vsync off, forward+,
fixed-camera physics-off render samples, on the reference GTX 1070 Ti:

| Station / view (1080p) | Avg ms | FPS | Draw calls | Primitives |
|---|---:|---:|---:|---:|
| Staging, live default view (physics on) | 38.22 | 26.2 | 2,366 | 2,635,982 |
| Staging, fixed yaw 0, script processing off | 41.07 | 24.3 | 2,365 | 2,635,886 |
| POI center, horizontal, looking into site | 47.38 | 21.1 | 1,883 | 2,585,177 |
| POI center, 30° down (mud/crater view) | 73.30 | 13.6 | 1,901 | 2,564,454 |
| Crossroads, horizontal | 45.55 | 22.0 | 1,028 | 1,541,555 |
| Rural, horizontal | 18.97 | 52.7 | 1,609 | 2,187,437 |
| 40 m overview of POI | 65.22 | 15.3 | 1,514 | 2,316,600 |
| 120 m vista / horizon | 20.81 | 48.1 | 425 | 1,158,659 |
| Strongpoint staging (rain preset, 1440p fullscreen) | 40.72 | 24.6 | 2,287 | 2,612,567 |

Note: the current settings default `fullscreen=true`, so on this machine the
game actually runs at **2560x1440 fullscreen**, not 1080p; an earlier probe run
at the default fullscreen resolution measured 40–110 ms depending on view. A
1080p quality tier / resolution policy is not just a future nicety — it is
currently missing.

The current project documentation records lower 1080p numbers (e.g. staging
~11.5 ms). This spike's measurements consistently reproduce the older
1440p probe range (staging ~41 ms) and show the current 1080p build at
38–47 ms at primary stations. The likely reasons for the discrepancy are
different camera orientation/view coverage, concurrent workloads on this
machine, and the absence of a committed reproducible benchmark (no fixed
camera stations, no warm-up definition, no view/tier metadata). **There is no
executable performance gate today**, so "measured" numbers in docs cannot catch
regressions. This is itself a top-priority fix.

### 1.2 The actual killers (measured by ablation)

All toggles below are at the POI horizontal view at 1080p unless noted.

| Change from baseline | Baseline ms | Changed ms | Delta | Draw calls change |
|---|---:|---:|---:|---:|
| Hide the 299 ground-patch meshes | 47.18 | **14.50** | **-32.7 ms** | -25 |
| Hide ground patches on 30° down view | 74.18 | **18.95** | **-55.2 ms** | -25 |
| Hide terrain-shader meshes | 47.18 | 39.39 | -7.8 ms | -6 |
| Sun shadows off (staging, 4096, 2 splits, 130 m) | 41.18 | 37.25 | -3.9 ms | -263 |
| Shadow atlas 4096 → 2048 (staging) | 41.18 | 39.02 | -2.2 ms | 0 |
| Shadow atlas 4096 → 1024 (staging) | 41.18 | 38.49 | -2.7 ms | 0 |
| Hide all MultiMesh layers | 47.18 | 46.33 | -0.9 ms | -169 |
| Hide water meshes | 47.18 | 46.87 | -0.3 ms | -15 |
| Hide non-sun lights | 47.18 | 45.92 | -1.3 ms | 0 |
| Hide particles | 47.18 | 47.02 | -0.2 ms | -9 |
| Hide fog volumes | 47.18 | 47.20 | 0.0 ms | 0 |
| Hide post-process CanvasLayer | 47.18 | 47.08 | -0.1 ms | -1 |
| Volumetric fog off | 47.18 | 46.90 | -0.3 ms | 0 |
| Height/depth fog off | 47.18 | 46.71 | -0.5 ms | 0 |
| Glow off | 47.18 | 46.52 | -0.7 ms | 0 |
| SSAO on | 47.18 | 53.19 | **+6.0 ms** | 0 |
| SSIL on | 47.18 | 54.00 | **+6.8 ms** | 0 |
| SSR on | 47.18 | 53.65 | **+6.5 ms** | 0 |
| SDFGI on | 47.18 | 55.80 | **+8.6 ms**, +~400–500 MB | 0 |
| Render scale 0.75 (bilinear) | 47.18 | 30.86 | -16.3 ms | +93* |
| Render scale 0.50 (bilinear) | 47.18 | 17.95 | -29.2 ms | +93* |
| FSR2 at 0.67 | 47.18 | 28.99 | -18.2 ms | +115* |
| Actual 1280x720 window | 47.18 | 26.04 | -21.1 ms | +86* |

\*Draw-call differences at lower resolution are from more small/transparent
objects passing surrounding measurement noise and camera/depth bin changes;
the frame-time reduction is pixel-bound evidence, not a draw-call effect.

#### Ground overlay meshes are the fundamental mistake

Each field, mud patch, road, rut, puddle, crater rim/pit/pool, rail ballast,
site pad and lip is built as a separate conforming `MeshInstance3D` with
`ground_patch.gdshader`: an **alpha-blended (`blend_mix`, `depth_draw_opaque`,
no depth write), `cull_disabled`** multi-layer shader with:
- 5 `fbm2` evaluations (20 `value_noise` × 4 hash each) per fragment before
  any layer blending, plus another fbm for puddle mask in the full path;
- up to ~12–20 albedo/normal/roughness/AO texture samples;
- 299 mesh instances covering the same ground, many overlapping, each with a
  material keyed by kind + four tints + wetness + params (material cache
  explosion, defeating instancing).

A synthetic full-screen probe isolates the cost: one full-screen layer of
`ground_patch` costs ~8–9 ms on the 1070 Ti at 1080p by itself (baseline
3.21 ms → 12.13 ms with one layer; 4 layers 29.89 ms; 8 layers 54.76 ms).
The current map has 299 such meshes; even 2–3 overlapping layers on screen
exceed a 16.6 ms frame budget before terrain, shadows, buildings or gameplay.
This is why `hide_ground_patch` is a 3–4x speedup and why adding WW1 mud,
craters and puddle meshes in this style would be fatal.

#### Terrain shader is too heavy for a baseline surface

`terrain_ground.gdshader` also evaluates 5 `fbm2` functions (warp + macro
layers), extra puddle fbm/value noise, four layers × albedo/normal/rough/AO
and triplanar rock (up to ~20 texture samples plus 24+ noise evaluations per
fragment). Synthetic full-screen cost: 6.55 ms vs 3.21 ms for a simple PBR
material (+3.3 ms). In the mission at the POI, hiding terrain-shader meshes
saves ~6–8 ms. It is not as catastrophic as the transparent patches, but it
is the second-largest GPU consumer and scales with resolution.

#### Static world = unique nodes + unique materials/meshes

The mission builds 2,641 mesh instances with 7,631 surfaces and 1,883–2,366
draw calls at stations. Most generated geometry is a unique `ArrayMesh`
(patch/road/conforming overlay, building wall pieces, site dressing) and most
materials are generated per tint/UV scale (`_textured_material` keys include
tint + uv scale; `_shared_material` keys include color), so Godot's Forward+
automatic instancing cannot batch them.

Controlled probe evidence:
- **300 identical boxes** (shared `BoxMesh` + shared material): **12 draw
  calls**, 1.24 ms.
- **40 copies of `soldier_ally.obj`** sharing the same mesh resource/material
  resources: 298 draw calls, 1.33 ms (auto-instanced per surface).
- **40 duplicated soldier meshes + duplicated materials** (simulating unique
  resource identity): **1,993 draw calls**, 3.51 ms.
- 120 shared soldiers: 397 draw calls, 2.09 M primitives, 1.71 ms.
- The soldier mesh itself has **24 material surfaces** (17,612 tris). 24
  surfaces per character is wasteful; 40 characters still fit at ~1.3 ms
  GPU when resources are shared, but unique duplication or 1 character = 1
  unique material set does not.

Godot 4.8 Forward+ clearly auto-instances identical mesh+material pairs. The
current mission does not benefit because almost everything is a unique
mesh/material. The fix is not "one node per prop"; it is "a few shared
materials/meshes, merged static chunks, explicit MultiMesh scatter, and
instance uniforms/vertex colours instead of per-tint materials".

#### Node/build/collision overhead is also a real limit

`_build_world()` runs synchronously in `_ready` and creates 6,140 nodes, 1,088
static bodies and 1,826 collision shapes in 5.9–10.6 s in the probe (plus a
documented ~0.35 s first-approach remote-site stream hitch). Runtime is not
just GPU: live samples measured 8.7 ms/frame physics at staging and 16.8 ms
at the POI (at 26 fps, i.e. roughly 7–8 ms per physics tick), with 1,088
always-present colliders. A dense WW1 world with trench networks and
destructible set pieces built the same way would produce multi-second load
times, stream hitches, and CPU frame spikes even after the GPU is fixed.

#### Shadows, lights, fog, post and particles are mostly not the current problem

- **Sun shadows** are real but modest at the current views (3.9 ms at staging;
  1.7 ms at POI with ground patches hidden). 4096 atlas/soft filter quality 3
  costs ~2 ms over 2048 on this GPU; 2 splits × 130 m is a reasonable start.
  Once ground/terrain fill is fixed, shadow cost becomes a larger fraction of
  a 16 ms frame, so budget it deliberately (2048 default, 4096 Ultra only).
- **Practical lights** are cheap in Forward+ when shadowless and range-limited:
  synthetic 16/64/128 shadowless omnis cost only +0.3/+0.8/+1.6 ms over the
  empty ground. 43 existing non-sun lights cost ~1.3 ms at the POI. We can
  afford dozens of flare/lantern/muzzle flashes for WW1 if they are pooled,
  shadowless and channelled through chunk visibility; shadowed lights are the
  thing to avoid.
- **Fog, volumetric fog, glow, post-process** each cost <1 ms at the measured
  density/view. SSAO (+6 ms), SSIL (+6.8), SSR (+6.5), SDFGI (+8.6 and
  +400–500 MB) are expensive and correctly off by default; keep them as
  optional Ultra features or omit SDFGI/SSIL entirely for the reference tier.
- **Particles** are not a bottleneck at current counts: hide particles saved
  0.2 ms; synthetic GPU rain 4,000 vs 12,000 particles showed no measurable
  frame-time difference (3.39 vs 3.40 ms), CPU 2,000 rain 3.28 ms, and 12×128
  smoke emitters +0.4 ms. The current hard cap of ~1,200 CPU particles is
  premature and actively prevents a WW1 rain/smoke/gas look — but large
  transparent smoke quads and gas volumes *will* become fill-rate-bound if
  overdone; budget overdraw, not raw particle count.
- **MultiMesh scatter** triangles are also cheap at current scales: hide all
  MMI saved only 0.9 ms at the POI. Synthetic 12,000 box scatter = +0.4 ms over
  empty world (single MMI 3.61 ms vs chunked 3.55 ms). The current 3.34 M MMI
  triangles are not the reason the build runs at 20–50 fps; do not make
  `<= 9,000 instances` or `<= 4 M triangles` the primary design target.

#### "What docs claim vs what is physically real on the 1070 Ti"

- **Real limits:** 1080p fill rate with expensive multi-layer/transparent
  shaders and overdraw (single full-screen patch layer ~8–9 ms); 1080p vs
  1440p pixel scaling (~1.8x pixels); draw-call/surface explosion from unique
  meshes/materials (2,000+ draws); 4096 shadow atlas + soft PCF cost; 6–9 ms
  post effects; CPU physics/nodes/build time; synchronous world generation and
  streaming.
- **Not current limits / premature worries:** 8 GB VRAM (~1.0 GB used at
  1080p, huge headroom; texture budgets can be sane without panic), 3.3 M
  scatter triangles (~0.9 ms), hundreds of shadowless practical lights
  (~1.6 ms at 128 synthetic), GPU rain at 4–12k particles (~0 ms), current
  node visibility range count, instance cap 9,000, and turning off SSAO while
  leaving a 32 ms ground-overlay problem in place.
- The original ADR target (GTX 1050 2 GB) is a separate lower tier; this spike
  targets the requested GTX 1070 Ti 8 GB at 1080p 60 with tiers. Low tier must
  also cut texture size/volumetric fog to serve 2 GB cards.

### 1.3 Scrap vs reuse

**Scrap / replace:**
- All per-patch transparent ground overlay meshes and `ground_patch.gdshader`
  (295+ patch meshes; look-alike use in craters, puddles, roads, fields,
  ballast, pads).
- Per-tint/per-UV-scale generated materials and per-instance unique meshes
  for static world geometry.
- 140 separate water mesh patches for puddles/crater pools (keep a small
  number of real water bodies plus terrain shader puddles/wetness).
- Piggybacking ground variation on mesh geometry; use baked splat/control
  maps + weather uniforms.
- Synchronous runtime `_build_world()` generating unique `ArrayMesh`/
  `SurfaceTool` geometry in `_ready`.
- The giant map-spanning MultiMesh idea (one MMI per model for 2 km) as the
  only scatter strategy; keep MultiMesh, but chunk per spatial cell with LODs.
- WWII-specific intact village/farmstead/bocage content and building vascular
  complexity as the primary art target; pivot authoring to trench/no-man's-land/
  ruins/shattered woods. Reuse the shared-map layout skeleton and weather
  presets, but not the intact-town density.
- 4096 soft shadows, SSAO/SSIL/SSR/SDFGI defaults, and CPU-only particle caps
  as headline performance tools.
- Any "perf budget" test that only counts nodes or triangles without measuring
  actual frame cost or fill-rate proxies.

**Reuse / evolve:**
- Forward+ renderer, Vulkan, 4.8 toolchain; deterministic content JSON and
  world layout contracts; pure rules separation.
- View-gated simulation and `BattlefieldRules.step_subset` / proximity-hysteresis
  idea (keep; measure CPU/script budget, and reduce per-tick physics work).
- Visibility-range/hysteresis idea for remote sites (but move to per-chunk
  streaming/LOD instead of 560 m whole-site rebuild-and-swap).
- Lightweight scatter proxies (`scatter_mesh`, <=220 tris) and no-shadow far
  scatter policy (good; extend with per-cell chunking + far LOD/imposter).
- Heightfield generation / deterministic terrain sampling and trimesh
  collision concept (optimize with clipmap/heightmap collision and baked
  splat maps).
- Shader concepts (terrain/water/weather/wetness, overcast sky, cheap
  post-process) but rewrite terrain/water for a baked-data, low-sample budget;
  post-process canvas shader is cheap and reusable under HUD.
- Ambient visual-life concept (sentries/patrols/flags/smoke/fires) but
  batche/instance it, reduce node bookkeeping, pool effects; reuse idea for
  WW1 flares, distant shelling, gas drift, ruined-village smoke.
- Asset pipeline conventions: CC0/public-domain textures/models, deterministic
  generation tools, `.import`/resource caching, audio/SFX architecture.
- Existing tests for gameplay/logic; add structural budgets aligned to chunks
  and real benchmark gates.

---

## 2. Recommended Rendering Architecture (Godot 4.8 Forward+)

### 2.1 Renderer choice

Keep **Forward+ (`rendering_method=forward_plus`) on Vulkan** for the default
and reference tiers. It is the only Godot 4.8 renderer with the needed
features here: clustered Forward+ lights (cheap dozens of shadowless practical
lights), volumetric fog, GPU particles, decals, screen-space scaling with
FSR/FSR2, high-quality directional shadows, and automatic instancing of
identical Mesh+Material resources. Keep the mobile renderer profile only as an
optional Low/Compatibility fallback (`rendering_method.mobile = "mobile"`),
not the default, and keep headless tests on the dummy driver.

Godot 4.8 supports `Viewport.SCALING_3D_MODE_FSR` and
`SCALING_3D_MODE_FSR2` (verified on this build) plus 3D resolution scaling.
FSR2/bilinear scaling is a strong lever for pixel-bound frames (measured
47 → 29 ms at 0.67 on the current broken scene). Default plan: native 1080p at
High, FSR2 Quality/0.77–0.85 at Medium, FSR/bilinear 0.67 at Low; validate
ghosting/sharpness of FSR2 on wire/foliage/rain and fall back to FSR1/bilinear
if temporal artifacts are unacceptable.

### 2.2 WW1 world shape and HLOD/clipmap

Design the playable vertical slice as a **dense front-line belt plus lower
detail rings**, not uniform density across 2 km:
- Core playable belt ~800 m × 600 m (or a 1.5 km × 0.8 km corridor): opposing
  trench systems (firestep/parados/duckboards/revetments/saps/dugouts), no
  man's land with shell crater field, wire belts, shattered wood, ruined
  village/farm and a rail/headquarters objective. Dense at ground level, where
  the player actually plays.
- Mid ring 600–1500 m: HLOD chunks, lower-density trench lines, silhouettes,
  smoke/artillery, distant ruins.
- Far ring 1.5–3 km: terrain clipmap/backdrop, horizon ridge/woods, sky,
  distant barrage flashes/smoke; no individual props.

Use the existing map data/rules skeleton only where cheap; do not attempt to
dress four 400 m intact-town POIs at WW2 density for WW1. WW1 ruins and
trenches are more line/network-shaped and benefit from cell chunking.

**Terrain:**
- **Chunked clipmap / quadtree terrain**, not one uniform 16 m grid:
  - Near ring: 0–96 m around the player, 2–4 m height spacing (or 4 m with
    normal/detail maps) for trench lips, crater rims and mud banks.
  - Mid ring: 96–640 m, 8–16 m spacing.
  - Far ring: 640–3000 m, 32–64 m spacing, horizon silhouettes/backdrop.
  - Each ring is split into chunks (e.g. 64 m cells near) with 2–3 LOD levels
    and crack-free skirts/stakes. A 2 km uniform 128×128 grid is only 32k tris
    and was not the bottleneck; the win is normal/detail quality near the
    player, cheap far terrain, and chunk streaming/LOD control.
- Bake the **heightfield into a heightmap texture** (2–4 m/pixel core, lower
  far) plus a **splat/control map**:
  - Layer weights packed in RGBA textures: grass/field, mud, dirt/track,
    rock/chalk, plus a second mask for wetness/puddles/scorch/wire-flattened
    earth/trampled trench floor. Resolution ~0.5–1 m/pixel for core (1024² or
    2048² covering the belt); far can use a lower-res map or distance blend.
  - Include baked macro variation/noise in a small 256² tileable texture (or
    vertex colour per chunk); **no procedural fbm in the fragment shader**.
  - Shader samples: 2 control textures + 4–6 surface textures (e.g. 3 albedo
    + normal pack in texture arrays/atlases; approximate or pack roughness/AO
    into albedo alpha or ORM) — target <=8 texture samples total, 1 opaque
    pass, no alpha blending on ground.
  - Puddles = baked/painted roughness+depth/normal mask in the terrain shader
    (animated ripple normal for rain optional, cheap sin/rain rings only on
    water) rather than separate transparent water meshes.
  - Craters/roads/ruts/mud/tracks are painted into splat/normal/height data;
    only a small set of hero crater rims/banks gets opaque 3D geometry if
    silhouette matters.
- Collision: simplified heightfield (`HeightMapShape3D` or chunked trimesh at
  2–4 m resolution), not 32k-tri static trimesh for everything if it costs
  physics broadphase; chunk colliders loaded with chunks, disabled far away.
- Keep only true water bodies (pond/creek/flooded crater clusters) as a few
  opaque/alpha water meshes with depth fade and shared material; all other
  wetness/puddles live in the terrain shader.

### 2.3 Modular trench and prop kits: merging, instancing and LOD rules

Author a small **modular kit**, offline, with shared materials/atlases:
- Trench kit: straight/curved/notch/intersection/sap/dugout/crossing modules,
  timber revetments, corrugated iron, wire mesh, sandbag rows, duckboards,
  firesteps, ladders, periscope/loop holes, camouflage net. Each module has
  3 LODs and collision primitives.
- WW1 prop kit: barbed-wire posts and concertina coils, stakes, shell craters
  (hero LOD), broken tree trunks/stumps, splintered walls, rubble, ruined
  house shells, church/chapel ruin, farm/barn ruin, ambulance/limber/wagon,
  artillery gun/carriage, ammunition boxes, crates, gas cylinders, water pump,
  grave markers, tin helmets, stretchers, lanterns, signboards, duckboard
  piles, mud mounds, corrugated sheets, sandbag stacks, duckboards, tank/wreck
  are optional later.
- Characters: 2–3 WW1 archetypes (British/Commonwealth, German, officer),
  shared mesh/material atlas with 1–3 surfaces (merge the current 24-material
  soldier into 1–2 atlas materials + material IDs or vertex colours), LOD0
  ~8–12k tris hero, LOD1 3–4k, LOD2 ~1k, far ~100–300 tris or 2D impostor
  card. Include hands/rifle in same atlas or as shared prop.

**Batching rules:**
1. **Static contiguous geometry** (trench walls, revetments, dugout interiors,
   building ruins, long fences/sandbag walls): merge into **chunk meshes** at
   author/build time, one `ArrayMesh` per 32–64 m cell with 1–4 material
   surfaces (target 2), each chunk having 2–3 LODs. This is the primary world
   representation, not thousands of individual nodes.
   - Target per chunk: 2–8k tris LOD0, 50–200 KB, 1–4 draws; visibility range
     tied to LOD; one collision body per chunk (trimesh/convex pieces) loaded
     with the chunk.
2. **Repeated instances** (trees/dead trunks, posts, wire coils, debris,
   rocks, reeds, grass cards, sandbags if not merged, many small props):
   **MultiMeshInstance3D per 100–200 m spatial cell**, with explicit
   `custom_aabb` for the cell, `cast_shadow` off for far/small, 2–3 LOD layers
   or far imposter layer; set `visibility_range_*` with margins.
   - 1–3 surfaces per MMI mesh (merge materials/atlas); <220 tris per proxy is
     fine; target visible triangles <=1.2 M, total map instances 20–40k is safe.
   - Do not use one MMI per model spanning the whole map; cell chunking enables
     frustum/occlusion culling, shadow gating, streaming and LOD.
3. **Individual modular pieces sharing a mesh+material** (hero prop next to
   player, pop-up ammo crate, field gun, individual sandbag pieces): it is
   acceptable to use `MeshInstance3D` if the Mesh resource **and** Material
   resource are shared (Godot 4.8 auto-instances; measured 300 boxes = 12
   draws). Use shader `instance uniform`/vertex colour for per-instance tint
   or wear; never create a material per tint string or duplicate mesh/material
   per instance.
4. **Never** generate unique ArrayMesh/material resources at runtime for
   ordinary world dressing; bake them offline and share. Reserve runtime mesh
   generation for small gameplay VFX (pooled).
5. **LOD/visibility:** each chunk/MMI has distance-based LOD buckets with
   10–15% hysteresis (`visibility_range_end_margin`/begin_margin), e.g.
   LOD0 0–60 m, LOD1 45–150 m, LOD2 130–350 m, HLOD 300–1200 m, then cull;
   small props cull at 60–100 m, trees at 250–400 m or imposter, terrain far
   ring continues visually. Do not rely on per-object visibility ranges with
   thousands of nodes; per-chunk/LOD layers are cheaper.
   - Use `visibility_range_fade_mode` selectively (dithered crossfade) to
     avoid popping on tree lines/horizon, or rely on hysteresis; avoid
     additive dither fades on huge foliage walls (fill cost).
   - Godot 4.8 imported mesh auto-LOD can be used for hero props/characters
     from import settings; custom baked chunks need authored LODs or an
     offline decimation step in the asset pipeline.

**Occlusion culling / occluders:**
- Use baked `OccluderInstance3D` polygons for large solid masses: trench
  parapets/traverse walls, bunker/dugout shells, ruined house/church walls,
  large earth banks, farm walls. Keep occluders as simple quads/prisms placed
  by the same chunk tooling, not high-poly meshes.
- Expect useful culling in ruined village/bunker complexes and when looking
  along/behind trench walls; open No Man's Land has few occluders, so pair
  with chunk frustum culling and far culling. A camera inside a trench should
  still see parapet/roof occluders correctly; verify openings (loopholes,
  dugout entrances) are not occluded.
- Set explicit chunk `custom_aabb` so culling is tight; avoid one giant mesh
  or MMI AABB spanning the map (Godot culls whole geometry only).
- CPU occlusion for scripted/VFX nodes via chunk visibility; `VisibilityEnabler3D`
  only for handful of scripted hero nodes, not thousands.

### 2.4 Texture/material budget, atlases and streaming

Budgets for 1080p High (GTX 1070 Ti 8 GB):
- Total GPU memory target **<=1.5 GB** (textures <=700 MB, render targets +
  shadow atlas <=300 MB, buffers/streaming <=200 MB; total board use well
  under 3 GB leaving OS/background headroom). Current 1080p probe ~1.0 GB
  total video memory; SDFGI alone would add ~0.4–0.5 GB.
- Materials: share a **palette of ~30–50 world materials** driven by shared
  atlases/ORM/AO. Props share a 2048² (or 4096² for whole kit on High) PBR
  atlas: albedo/normal/ORM packed; hero surfaces 512–1024; distant/terrain
  extra maps 512; characters 1024/2048 atlas. Use BC1/BC3/BC5 VRAM compression
  (normal maps BC5 or RG -> reconstruct Z), mipmaps on, anisotropic 4x
  Medium/8x High/2x Low. Keep roughness/AO packed into ORM instead of separate
  textures where possible. World-size textures should not exist per prop.
- Terrain splat/control textures 1024²–2048² for core, 2 control maps max;
  noise LUT 256²; heightmap 16-bit/float texture 512²–2048² core.
- Use shader `instance uniform` for per-instance tints/randomization/damage
  state; vertex colours/AO baked into chunk meshes.
- Streaming: bake chunks as `.glb`/`.res`/PackedScene and load with
  `ResourceLoader.load_threaded_request` on worker threads, prefetch ring
  around player; keep an LRU cache of loaded chunk scenes (e.g. 256–512 MB)
  and unload far cells; integrate at most 1–2 chunks per frame, <=8 ms main
  thread, no surface generation on main thread. Never call runtime procedural
  texture generation in gameplay. Loading screen preloads the first 3×3 cells
  and mission-critical assets; mission entry target <=5–8 s on SSD (current
  5.9–10.6 s before the loading screen timeout cost). Watch `video_mem` and
  `tex_mem` monitors; avoid per-frame texture uploads outside small particle
  noise.

### 2.5 Decals vs projected/detail materials; destructibles/debris

- Persistent ground storytelling (mud, tracks, craters, scorch, shell
  pattern, trampled paths) belongs in the **terrain splat/normal/height** bake,
  not separate meshes or hundreds of decals.
- Use **Decal nodes** only for local, transient or hero marks (scorch from a
  shell burst, blood-free impact marks, track decal under a vehicle if static,
  signs, breaches) in a shared decal atlas; cap to ~32–64 visible, distance-
  cull/fade, avoid overdraw across full ground. Pool decal nodes; keep the
  existing 24 impact decals, extend to ~32 with shared material.
- Craters: hero crater meshes only near gameplay cover points (10–30 in core
  area) as opaque low-poly rims/pits merged into terrain/chunks; background
  craters painted into splat/height and normal maps. Crater pools = splat
  roughness/puddle mask, not separate water meshes.
- **Destruction strategy:** authored state swaps on hero set pieces, not
  real-time mesh cutting/CSG:
  - Each destructible (ruined wall section, ammunition shelter, farm gate,
    artillery gun, wagon, bridge plank, bunker door) has intact/damaged/
    destroyed chunk prefabs sharing the same collider layout and a chunk
    record; swap mesh/chunk + collider shape (disable/enable) on event.
  - Pool and stream states; no per-bullet mesh rebuilding, no per-object
    RigidBody explosions except pooled cosmetic debris particles/casings.
  - Persistent shell craters: apply a decal/splat-mask update at runtime only
    in a ring buffer (write a small decal or shader splat layer near the
    player) or swap to a prebuilt crater prefab from a small pool (e.g. 32
    active); avoid regenerating terrain meshes at runtime.
  - Wire/barbed wire: merged ribbon/cylinder geometry in near chunks (dark
    thin geometry reads better than alpha cards), far wire as line/imposter
    decals in terrain or cheap billboards; no physics on most strands, use
    simplified blocking collider boxes at trench/belt boundaries.
  - Keep gameplay-authoritative destruction deterministic in rules/state and
    let visuals swap prefabs/chunks; do not put world destruction logic in
    physics callbacks.

### 2.6 Lighting strategy

- **Sun + sky:** one DirectionalLight3D (overcast/mud WW1 dawn/dusk, low muted
  sun through cloud), 2 cascades, `directional_shadow_max_distance` 80–100 m
  on High/Medium (50–70 m Low), atlas 2048² High/Medium, 4096² Ultra only,
  soft shadow filter quality 2 (High), 1–2 (Low/Medium); disable cast shadows
  on far chunks, scatter, transparent/foliage cards and small props. Our
  4096→2048 probe saved ~2.2 ms at staging and ~1 ms on the small synthetic
  scene; shadow pass costs ~3.9 ms with current 1,120 casters, so budget
  <=200 shadow-casting chunk draws and <=250k shadow triangles.
  Sky: keep procedural sky shader/refl; sky radiance size 128/256 incremental;
  ambient from sky with low energy for overcast.
- **GI / AO:** do **not** rely on SSAO/SSIL/SDFGI. Use baked AO in chunk vertex
  colours + material AO/ORM + terrain splat darkening for contact shading.
  Optional LightmapGI only for a handful of hero bunker/farm interiors if
  needed (small lightmaps, one atlas, static), otherwise use baked vertex/AO
  and a few local lights; SDFGI/SSIL/SSR remain off (Ultra-only experiment,
  costs measured above). Reflection probes optional 1–2 low-res for bunker
  interiors/puddles; wet ground sheen faked with fresnel/sky reflection in
  terrain/water shader (current water approach, cheap) instead of SSR.
- **Practical lights:** shadowless, distance/range-limited OmniLight3D/
  SpotLight3D for flak/flare/lantern/fire/lantern pools; 40–80 active in view
  is cheap in Forward+ (synthetic 64 = +0.8 ms, 128 = +1.6 ms). Pool all
  transient lights (muzzle flashes, explosions, flares) with fixed count
  (e.g. 32–48 active); no shadowed local lights on reference tier; 0–1
  shadowed hero light Ultra only. Gate by chunk/visibility; emissive material
  + glow for far fires.
- **Fog/atmosphere:** cheap exponential depth fog + height fog always (density
  from weather presets, far 1500–3000 m); volumetric fog kept subtle and
  short (length ~300–600 m high/medium, 64³ volume default; 48³ low or off
  low tier), 6–12 `FogVolume` banks max (trench mist/smoke), avoiding dense
  overlapping volumes with lights. Gas clouds: prefer large soft GPU smoke/gas
  particles with depth fade plus 1–4 subtle FogVolumes for the hero cloud, not
  a full-map volumetric layer; measure fill cost. Glow low-strength softlight
  for lamps/embers/flashes; tonemap filmic; environment adjustments for muted
  WW1 palette. Post-process canvas shader (vignette/grain/desaturation/split)
  stays under HUD and is cheap (~0.1 ms in mission probe); film grain/dither
  to hide banding in fog.
- **Rain/wetness:** terrain/water/material wetness uniforms (darken, lower
  roughness, specular lift), puddle masks in terrain, rain ring normal in water
  shader; global weather blend on a timer, no per-frame material churn.

### 2.7 Particles, weather, smoke, gas, explosions, shells

Use **GPUParticles3D** for ambient/weather/large effects, pooled and shared:
- Rain: one camera-following GPU particle box around player (e.g. 20×12×20 m,
  4,000–8,000 streak quads for High, 2,000–4,000 Medium/Low), shared
  QuadMesh+unshaded alpha material; splash ring sprites pooled (~200–500)
  sampled on terrain/puddle shader rather than particle collision; wind tilt
  from weather preset. Measured GPU 4k–12k rain is effectively free (~0 ms
  over baseline on 1070 Ti); CPU particle cap 1,200 is unnecessary and should
  move to GPU.
- Smoke: 16–32 GPU emitters × 64–256 soft billboard particles (chimneys,
  burning ruins, field fires, distant shell columns); shared atlas/material;
  pre-processed loops; `visibility_aabb` tight; chunk/enable gating.
- Gas: 8–16 drifting GPU particle clouds (large low-opacity soft puffs with
  depth fade) per gas event, plus 1–4 subtle FogVolumes; green-yellow desat
  cloud palette; avoid blending huge quads full-screen across whole horizon
  (cap overdraw by size/opacity/distance).
- Artillery/shells: pooled explosion node (flash billboard + one shadowless
  OmniLight + 1–2 GPU burst particle emitters + shockwave decal optional) with
  hard cap 8–16 active; shell/whistle trails pooled; distant schedule
  deterministic as today but batched via pooled GPU bursts/1-2 light pools;
  ambient smoke plumes persistent. Avoid allocating nodes/materials per event
  (currently `_spawn_ambient_battle_event` creates mesh/material/light per
  event; pool instead).
- Muzzle/impacts: pooled small quads/particles; existing 24 decals/tracers
  concept reusable with shared cached materials and GPU particles. Pool
  casing/transient meshes (currently new mesh/node per shot) to avoid GC and
  material duplication.
- Rendering budget: total active GPU particle count ~8–16k rain + 2–4k smoke/
  gas + bursts; draw calls <=4–8 for particle systems (one per shared
  material/type); transparent fill target <=2–3 full-screen equivalents.
  Avoid particle collision (`collision_mode`) except tiny local cases; fake
  ground collision with height clamp in shader/short lifetime.
- Large quads/soft smoke are the fill-rate risk; control texture opacity,
  lifetime, size and count, use depth fade, test gas/artillery peak moments.

### 2.8 Draw-call, material and surface budgets

Per frame at 1080p High, main + shadow:
- Draw calls: **<=800 average, <=1,100 peak** (Medium <=600/900, Low <=400/
  600). Current 1,883–2,366 → target ~2.5–3x reduction. Opacity/transparent
  and shadow passes included.
- Surfaces / material switches: shared palette <=50 world materials; <=2–4
  triangles surfaces per static chunk, 1–3 per MMI layer, 1–3 per character
  LOD; avoid one material per tint/UV.
- Primitives: <=1.5 M/frame typical, <=2.2 M peak (main+shadow); scatter
  visible triangles <=1.2 M; shadow triangles <=250k; current probe 2.6 M at
  stations, mostly hidden-cost but budget after fix.
- Visible nodes / `RenderingServer` instances: <=2,000–2,500 rendered
  geometry objects; <=120–180 active world chunks/MMIs; scene tree total
  <=2,500 nodes (current 6,140) outside HUD/menus.
- Transparency: ground must be opaque; transparent objects limited to water
  bodies, smoke/gas/rain particles, glass, decals; sorted alpha overdraw
  budget as above.

### 2.9 Render scaling, upscaling and settings tiers

Nothing in the current build exposes runtime resolution/quality presets
(only audio/mouse/FOV/fullscreen/vsync etc). Add a data-driven quality preset
layer and UI (`Graphics` settings section).

| Setting | Low (incl. 1050-class / 2 GB) | Medium | High (1070 Ti 1080p default target) | Ultra (optional) |
|---|---|---|---|---|
| 3D render scale / upscale | 0.67 FSR/bilinear, FXAA | 0.77–0.85 FSR2 Quality, FXAA | 1.0 native, FXAA (TAA optional) | 1.0 + TAA |
| Sun shadow | 1024–2048, 1–2 splits, 50–70 m, filter 1 | 2048, 2 splits, 70–90 m, filter 2 | 2048, 2 splits, 80–100 m, filter 2 | 4096, 2–4 splits, 100–130 m, filter 3 |
| Chunk/LOD distance | 0.7x, imposters early | 0.85x | 1.0x | 1.25x |
| Scatter density | 0.5 | 0.75 | 1.0 | 1.0–1.25 |
| Rain/smoke/gas particles | 0.4–0.5 | 0.7 | 1.0 | 1.2 |
| Volumetric fog | off (depth+height fog only) | 48³ low density/shorter length | 64³ subtle, 6–10 volumes | 64–96³, 6–12 volumes |
| Water/puddle detail | baked/rough only | terrain masks + water | terrain masks + water | + reflection probes |
| SSR / SSAO / SSIL / SDFGI | off / off / off / off | off (baked AO) | off (baked AO; optional low SSAO no) | experimental only; not required |
| Texture/aniso | 512/2x, smaller atlases | 1024/4x | 1024/8x | 2048/16x where authored |
| Streaming radius / cache | small | medium | 512 MB cache | larger |

Default on first launch should detect output resolution/GPU, pick High only
when internal resolution is ~1080p and GPU budget known; otherwise scale
render resolution or default to Medium. Always store tier + render scale +
upscale mode in profile settings. FSR2 0.67 measured 29 ms on the current
broken scene (47 ms native); bilinear 0.75 30.9 ms/0.50 17.95 ms — scaling is
a last-resort lever for pixel-bound frames, not a substitute for the ground
fix (after fixing overlays, native 1080p High should be reachable on 1070 Ti
with headroom).

---

## 3. Quantified Per-Frame Budgets and Profiling

### 3.1 Target budgets (GTX 1070 Ti, 1920x1080, 60 fps)

Frame target 16.6 ms; target **avg <=16.6 ms (60 fps)**, **p95 <=18.5 ms**,
never sustained below 50 fps during peak battle/artillery/gas moments, p99
hitches <=33 ms after load. Budget split:
- **GPU:** <=12.5–13.5 ms typical at 1080p High (leave ~3 ms headroom for
  peaks/overdraw); main opaque world ~4–6 ms, shadows ~2–3 ms, terrain/sky/
  water ~3–4 ms, transparent particles/smoke/water ~1–2 ms, post/glow/UI
  ~0.5–1 ms.
- **CPU main thread:** <=4–5 ms gameplay/scripts + <=4–5 ms physics tick
  (currently measured ~7–8 ms/tick live at POI — must be cut; parallelize/chunk
  AI/collision and disable far work); draw submission <=3 ms; streaming
  integration <=8 ms only on rare chunk boundary frames; total CPU <=10 ms
  typical.
- **Draw calls:** <=800 avg / <=1,100 peak High (Medium <=600/900, Low
  <=400/600); shadow casters <=200 draws and <=250k triangles; chunk surface
  <=4 per chunk; materials in view <=50 unique.
- **Primitives:** <=1.5 M typical / <=2.2 M peak (main+shadow); scatter
  visible <=1.2 M; characters 40–80 on screen at 1–3 surfaces and LODs.
- **Lights:** <=64 shadowless in view (hard cap 96–128), 0 shadowed locals
  reference (1 optional Ultra); glow/emissive for distant; <=6–12 FogVolumes;
  1–2 reflection probes only if any.
- **Particles:** GPU rain 4–8k active; smoke 16–32 emitters × 64–256; gas
  8–16 emitters × 64–192; explosions 8–16 pooled; decals <=32–64 visible;
  total particle draw calls <=8.
- **VRAM:** <=1.5 GB process video memory at 1080p High (tex <=700 MB,
  buffers <=200 MB, render targets/shadow atlas <=300 MB); chunk streaming
  cache <=512 MB; global uploads <=16 MB/frame.
- **Streaming/load:** mission entry <=5–8 s; chunk load/commit <=8 ms main
  thread; streaming hitches <=33 ms rare, <=16 ms typical; no runtime
  synchronous world build.
- **Scene complexity:** active chunk/MMI objects <=120–180; rendered geometry
  objects <=2,000–2,500; scene tree active <=2,500; colliders chunked <=400–600
  active shapes near player (far disabled, not in physics broadphase).

### 3.2 Bottleneck indicators and profiling workflow

Commit a reproducible local benchmark (`tools/perf_probe.gd` + Python wrapper,
not CI-dependent on GPU) that:
1. launches Godot 4.8 Forward+ windowed 1920x1080, vsync off, fixed GPU/CPU
   warm-up frames;
2. loads each mission/map and teleports to fixed named stations/cameras stored
   in a JSON station list (trench firestep, no-man's-land wire, crater field,
   ruined village, farm/bunker interior, 40 m overview, 120 m vista, gas/
   artillery peak trigger); captures both physics-off fixed view and warmed
   live gameplay samples (e.g. 30 warm-up + 180 measured frames, report
   avg/median/p95/1% low, monitors for draw calls/primitives/objects/video/
   tex/buf mem, physics/process ms, active chunk/node counts);
3. writes JSON + human summary, can compare to a stored same-machine baseline
   with a tolerance (e.g. avg +10%, p95 +15%, draw calls +10%); thresholds
   skip cleanly on headless/no-GPU machines;
4. logs view/tier/resolution, so doc claims cannot silently drift.

Also add:
- In-engine debug overlay (F3) showing GPU/frame ms, CPU main/physics/script,
  draw calls, primitives, objects, video/tex/buf MB, active chunks/streaming
  time, tier/render scale; toggle only, never on in normal HUD.
- Structural unit tests for invariants that correlate with cost: no
  `ground_patch`-style transparent ground meshes, terrain shader sample/noise
  limits, chunk max surfaces/tris/LOD count, material count cap, shared
  material/mesh reuse, no runtime world mesh generation, node/collider caps
  for loaded chunks, station draw-call estimate <=budget.
- Quick diagnostic decision tree:
  - Lowering 3D render scale 0.5 halves frame time → pixel/fill-bound
    (terrain/transparent overdraw/post); inspect layers/overdraw.
  - Frame time flat when lowering resolution but draw calls/immediate CPU high
    → CPU submit/draw-call bound (unique meshes/materials/node count).
  - Sun shadows off large change → shadow cascade/atlas/caster count.
  - Physics ms high → gameplay/physics tick work, not rendering.
  - Spikes only on cell boundaries/approach → streaming/build/hitch.
  - Transparent layer hide changes huge → decals/particles/ground alpha.
- Use Godot's remote profiler / RenderDoc optional on Windows for per-pass
  GPU timing; Godot monitors + frame-time delta are sufficient for daily
  gates.

---

## 4. Evidence and Expected WW1 Costs

### 4.1 Measurement setup and caveats

- Machine: NVIDIA GeForce GTX 1070 Ti 8 GB, driver 582.78, AMD Ryzen 5 2600X
  6c/12t, 2560x1440 display, Windows, Godot 4.8-stable (official), Vulkan
  1.4.312 Forward+.
- Probes were run from temporary scripts outside the repo at 1920x1080 windowed
  with vsync disabled and `Engine.max_fps=0`, after forcing windowed mode after
  mission ready (mission `_ready` applies persisted `fullscreen=true`).
- The machine had other agents' headless Godot CPU jobs and short-lived
  rendering probes running concurrently; relative deltas within the same probe
  are reliable, absolute ms can drift ±10–20%. No background loops were left
  running by this spike; probes exit via `quit(0)`; temp files remain outside
  the repo.
- Forward+ frame time with vsync off is the end-to-end present throughput, not
  an isolated GPU timestamp; 3D render scale tests and layer hides confirm
  pixel-bound vs draw-bound causes. No manual 1080p visual soak was performed
  (per spike scope); no production test suites were run.

### 4.2 Synthetic probe results (isolated building blocks)

All at 1080p windowed; baseline empty world with ground plane, sky/env,
volumetric fog + glow, sun 2-split 130 m 4096 shadow:
3.66 ms with shadow, 2.85 ms without.

| Experiment | Avg ms | Draw calls | Primitives | Notes |
|---|---:|---:|---:|---|
| Simple PBR ground (3 textures) | 3.21 | 1 | 578 | baseline ground |
| Terrain shader full (multi-layer + fbm) | 6.55 | 1 | 578 | +3.34 ms |
| Ground-patch shader, 1 full-screen layer | 12.13 | 2 | 580 | +8.9 ms |
| Ground-patch shader, 4 layers | 29.89 | 2 | 586 | +26.7 ms |
| Ground-patch shader, 8 layers | 54.76 | 2 | 594 | +51.6 ms |
| Trench 1,200 boxes, unique nodes shared mesh/mat | 3.24 | 19 | 21,458 | auto-instanced |
| Trench 1,200 boxes, merged per chunks | 3.22 | 24 | 29,570 | |
| Trench 1,200 boxes, MultiMesh per chunks | 3.37 | 24 | 29,570 | |
| Trench merged, sun shadow off | 2.22 | 11 | 13,346 | |
| Trench merged, 4096 2 splits 130 m | 3.36 | 24 | 29,570 | |
| Trench merged, 2048 2 splits 130 m | 2.57 | 24 | 29,570 | |
| Trench merged, 1024 2 splits 130 m | 2.43 | 24 | 29,570 | |
| Trench merged, 4096 4 splits 100 m | 3.07 | 33 | 40,994 | |
| Scatter 12,000 boxes, one MMI | 3.61 | 2 | 144,578 | all instances |
| Scatter 12,000 boxes, chunked MMI | 3.55 | 55 | 120,974 | only 16% culled in open view |
| 40 soldier meshes, shared mesh/material | 1.33 | 298 | 677,458 | 24 surfaces each |
| 40 soldier meshes, duplicated resources | 3.51 | 1,993 | 677,458 | auto-instancing defeated |
| 120 soldiers, shared mesh/material | 1.71 | 397 | 2,085,482 | |
| 40 character proxy MultiMesh | 3.30 | 4 | 4,898 | near baseline |
| 300 boxes shared mesh/material | 1.24 | 12 | 7,430 | auto-instanced |
| 16 / 64 / 128 shadowless omni lights | 3.51 / 4.01 / 4.81 | 1 | 578 | +0.3 / +0.8 / +1.6 ms |
| GPU rain 4,000 / 12,000 quads | 3.39 / 3.40 | 2 | 8,578 / 24,578 | negligible |
| CPU rain 2,000 quads | 3.28 | 2 | 4,578 | |
| Smoke 12×128 GPU quads | 3.64 | 13 | 3,650 | +~0.4 ms |
| Combined WW1-style slice (trench chunks + chunked scatter + 8 hero soldiers + 32 proxy chars + 16 lights + 4k rain + 8 smoke emitters), simple ground | 4.19 | 90 | 163,470 | ~0.5 ms above empty-ish |
| Same combined slice, complex terrain shader | 7.06 | 90 | 163,470 | +2.9 ms |
| Same combined slice + 8 overlapping ground patch layers | 48.45 | 91 | 163,486 | +41.4 ms — root cause reproduced |

The synthetic character unique test used duplicated mesh/material resources to
simulate the no-auto-instancing case; in the actual mission, unique geometry
plus per-tint materials create the same failure at scale.

### 4.3 Expected WW1 density costs (based on probes + architecture)

For a dense core slice with terrain splat (opaque, optimized ~2–4 ms), chunked
trench network (300–500 modules merged into 60–120 chunks, 0.3–0.6 M visible
tris), 12,000–20,000 chunked MultiMesh props/wire/debris (0.5–1.2 M visible
tris, 1–3 surfaces per layer), 40–80 characters with LODs (hero 8–16 close +
proxy pools, shared atlases), 64 shadowless lights, 8k GPU rain + splashes,
24 smoke emitters + gas bursts, 2048–4096 shadow cascade, depth/height fog +
subtle volumetric fog, glow + cheap post:
- Expected GPU: ~8–12 ms at 1080p High (terrain 2–4, world chunks+props 2–4,
  shadows 2–3, transparency/particles 1–2, post/glow 0.5–1, margin 2–3).
- Expected CPU main: 3–5 ms; physics target <=4–5 ms/tick after gating/chunking
  (current live probe physics ~8.7 ms/frame staging and ~16.8 ms/frame at POI
  at 26 fps); draw calls 500–900; GPU memory ~0.8–1.4 GB.
- This fits 60 fps on 1080p with modest headroom; peak artillery/gas moments
  need tier scaling/particle caps, and 1440p or low-end 1050 requires
  FSR/render scale + fewer textures/volumetric fog. If native 1080p peaks
  exceed budget, FSR2 at 0.85–0.77 is the first quality-preserving lever
  (measured 47→29 ms at 0.67 on the broken scene; expect ~20–30% gain on
  optimized GPU-bound frames).

### 4.4 Expected asset/pipeline costs and licensing

- All new art must be **CC0/public domain or generated in-repo** (e.g. Poly
  Haven CC0 PBR textures, ambientCG CC0, Kenney/Quaternius CC0 kits; verify
  each license and record it; no paid packs, cloud services, telemetry, or new
  runtime deps). Deterministic Python/Godot offline generators remain the
  fallback for trench modules, wire, craters, ruins, WW1 character variants
  and LODs.
- Generated/CC0 1K PBR textures are acceptable for props if atlased/compressed;
  thin/alpha foliage and wire should be authored as opaque cutout geometry or
  merged meshes where possible, not huge alpha card fields.

---

## 5. Concrete Vertical-Slice Performance Plan

Ordered by impact per effort; each phase must end with the benchmark script
green against stored thresholds and a screenshot comparison at fixed stations.

| # | Work | Effort | Risk / likely issues |
|---|---|---|---|
| 0 | **Benchmark + baseline + debug overlay:** commit `tools/perf_probe` station sweep (1080p/1440p, fixed cameras, live + render-only), JSON baseline compare, F3 overlay; add structural tests (forbid transparent ground patch meshes, node/draw/material/chunk caps, terrain shader sample/noise limits, no runtime world mesh generation). Frozen baseline before code changes. | 0.5–1 d | Low; need deterministic station coords/weather; avoid CI GPU dependency (skip if no GPU) |
| 1 | **Kill ground patches + rewrite terrain (biggest win):** bake terrain splat/control map + height/normal/ORM/noise LUT; single opaque terrain shader (<=8 samples, no fragment fbm); delete 299 ground-patch meshes and 140 puddle/crater water meshes; keep only real water bodies + terrain wetness/puddles; optional pooled Decals for 32 scorch marks; tune shader with screenshots (mud, wet sheen, craters, No Man's Land). | 2–4 d | Medium: shader visual parity, splat bake resolution/bleeding, puddle look without SSR; collision unchanged |
| 2 | **Material/instancing consolidation + static chunking:** shared material palette/atlases, remove per-tint/UV material explosion, share Mesh+Material resources/instance uniforms; bake trench/ruins/building dressing into 32–64 m chunk meshes with 1–4 surfaces and 2–3 LODs; chunk MultiMesh scatter per 100–200 m cell with custom AABB, visibility ranges/hysteresis, shadow gating; character mesh atlas reduce 24→1–3 surfaces + LODs/imposters; optional OccluderInstance3D bake for bunkers/ruins/trench parapets; target <2,500 nodes, <900 draws. | 2–4 d | Medium-high: authoring/merge tooling, UV/atlas/material consistency, LOD seam/pop QA, collision per chunk |
| 3 | **Offline build + threaded streaming:** move procedural world/mesh generation to offline Python/Godot bake into chunk resources/glbs + manifest; runtime loads chunks async (ResourceLoader threaded) with prefetch/LRU; remove synchronous `_build_world`/SurfaceTool on main thread; chunk colliders loaded/disabled with chunks; target load <=5–8 s, hitch <=16–33 ms, physics <=4–5 ms/tick. | 2–4 d | Medium-high: build pipeline/test determinism/caching, thread-safety of resource finalize, test fixtures, content validators |
| 4 | **Lighting/atmosphere/post + particles:** 2048 2-split 80–100 m sun default (4096 Ultra), 2–3 material surfaces, shadow caster gates; shadowless pooled practical lights/flares; subtle depth/height/volumetric fog; glow + cheap post; GPU rain/splash/smoke/gas/artillery pools with shared materials/caps; wetness weather uniforms; tune overcast/mud-rain/dusk/gas presets; verify all post/fog costs at peak. | 2–3 d | Medium: transparent overdraw from gas/smoke, volumetric fog tuning, particle pooling/visibility, weather art direction |
| 5 | **Destructible hero set pieces + crater/debris states:** authored intact/damaged/destroyed prefab swaps for 6–12 key covers, pooled crater/scorch decals, pooled casings/shell FX, no runtime mesh rebuilds; deterministic state sync. | 1–2 d | Medium: gameplay cover/collision regressions, state sync/tests, visual seams |
| 6 | **Quality tiers, FSR/upscale, settings UI:** data-driven Low/Medium/High/Ultra presets (render scale/FSR2, shadows, LOD/scatter density, particle density, fog, streaming cache, texture/aniso), resolution-aware default, Graphics settings screen, F3 overlay; validate 1080p High 60 fps and 1440p/default fallback to Medium/FSR; local perf gate thresholds. | 2–3 d | Medium: preset consistency, FSR2 visual ghosting on rain/wire/foliage, settings persistence/tests |
| 7 | **WW1 vertical-slice content pass + soak:** pivot map/props/characters/weather to trench belt + No Man's Land + ruined village/farm (replacing intact WWII town/farm dressing), update content JSON/tests/docs, run station sweep + 5-minute live soak with peak artillery/gas; profile and tune until budgets met, then update CURRENT_STATE/GRAPHICS_TARGET/V1_BACKLOG with measured evidence. | 4–7 d | High: art/content scope and license tracking, determinism/test updates, manual 1080p visual/feel QA |

### Honest gaps / open questions

- No production code changed in this spike; measured evidence is from temporary
  probes outside the repo and concurrent-agent machine conditions, not a
  committed benchmark baseline. Absolute ms can shift; commit the benchmark
  before asserting future numbers.
- No occlusion-culling bake was implemented or measured in Godot 4.8 here;
  expected gain in open No Man's Land is small, potentially larger in ruined
  village/bunker/trench traverses. Validate after chunking/occluder authoring.
- No LightmapGI experiment was run; assumed unnecessary outdoors, but bunker/
  dugout interiors may need one small baked interior or clever AO/emissive.
- FSR2 visual quality (ghosting on custom shader TIME animation, rain, wire,
  thin geometry) not visually QA'd; test FSR1/bilinear fallback.
- Particle tests used simple quads/textures without full soft-particle/depth
  fade, gas FogVolume overlap, or explosion bursts; large transparent gas/smoke
  overdraw is the main remaining risk once the ground is fixed.
- Character mesh 24-surface count is from the current OBJ; actual WW1 character
  rigs/skins/LODs and animation costs (skinning CPU/GPU) are not yet built or
  measured; budget 1–3 material surfaces and shared meshes up front.
- Physics at POI measured ~16.8 ms per rendered frame at 26 fps (~7–8 ms/tick);
  this spike is rendering-focused and did not profile per-function physics
  costs. Fixing rendering will expose CPU limits; include physics/AI
  throttling in phase 3.
- VRAM numbers include the Godot process monitor's interpretation of
  render-target/texture usage; with 8 GB there is large headroom, but Low-tier
  2 GB support still needs texture-size/volumetric-fog cuts and measurement.
- The original ADR-0003 target (GTX 1050 2 GB) is stricter than this spike's
  1070 Ti target; tiers must be tested on the minimum spec later.
