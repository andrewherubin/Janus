# Spike: WW1 Western Front Terrain, Trench Maps, Materials and Map Pipeline

**Status:** Investigation / feasibility spike (branch `spike/ww1-terrain`, not merged)
**Date:** 2026-12-27
**Scope:** Terrain, materials, trench systems, map authoring pipeline and terrain performance budget for a WW1 Western Front pivot at 1-2 km scale, targeting 1080p ~60 fps on the local reference GPU (GTX 1070 Ti, 8 GB; repo-wide minimum spec in ADR-0003 remains a GTX 1050 2 GB-class target and must also be considered).
**Related:** `game/data/maps.json`, `game/src/ui/mission.gd`, `game/src/rules/terrain_height.gd`, `game/shaders/terrain_ground.gdshader`, `game/shaders/ground_patch.gdshader`, `game/shaders/water_surface.gdshader`, `game/src/ui/world_asset_library.gd`, `docs/design/GRAPHICS_TARGET.md`, `docs/design/ENVIRONMENT_ASSETS.md`, `docs/KNOWN_ISSUES.md`, `docs/design/ADRs/ADR-0005-forward-plus-renderer.md`, `docs/design/ADRs/ADR-0006-shared-open-world-map.md`.
**Evidence basis:** Full read of the current map/terrain/shader/world-builder code; local environment inspection (Godot 4.8 stable console at `C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe`, Python 3.13.9, no Blender installed, GTX 1070 Ti); web research on Terrain3D, CC0 libraries and WW1 trench anatomy; and an uncommitted Godot 4.8 Forward+ probe project run outside the repo at `%TEMP%\opencode\ww1_probe` on the local GTX 1070 Ti at 1920x1080 (screenshots/results also outside the repo; nothing in this spike adds runtime dependencies or commits downloaded assets).

---

## 1. Blunt verdict

The current map looks bad for structural reasons, not because the palette or fog values need another pass. The existing world is a **WWII Normandy-themed blockout** built from:

- a **16 m-cell analytic heightfield** (32,768 triangles for 4.19 km², i.e. one triangle per ~128 m²),
- **flat overlay meshes** for fields, roads, craters, puddles and mud patches floating 1.4-6.9 cm above it,
- **box-and-prism buildings** with procedural low-poly OBJ props,
- **four 1K tiling PBR ground sets** mapped only in world XZ with procedural per-pixel fbm as "macro variation",
- and heavy atmosphere/post-processing hiding the missing geometry and lighting contact.

It is also the wrong war. For a WW1 Western Front game the map has no trench system, no no-man's-land, no wire belts, no duckboards/revetments/sandbags, no shell-pocked moon landscape, no dugouts and no ruined village texture. The recommendation is to **scrap the map representation, overlays, buildings and generated hero props, keep the deterministic content/validation/asset-manifest discipline and Forward+ environment plumbing, and rebuild around a compiled WW1 heightfield + trench-spline compiler + modular trench/ruin/vegetation kits + a proper 8-layer PBR material stack**.

The probe showed that this direction is technically feasible on the local GPU: at 1920x1080 a 0.2 m-resolution 128 m x 96 m churned-earth/trench/crater sample with 2K CC0 PBR materials, triplanar chalk walls, 2,134 MultiMesh props and 4-split soft shadows rendered in **7.8-9.1 ms (110-128 fps)** with SSAO (Medium) and light volumetric fog, 43 draw calls and ~310 MB VRAM. That is with a deliberately over-dense 614k-triangle patch; a clipmap LOD terrain covering 1-2 km will draw a fraction of that at any one time.

---

## 2. Root-cause diagnosis of the current map

Concrete evidence from the current tree (latest `main`, `9d120a9`):

### 2.1 Geometry and scale

| Item | Current implementation | Consequence |
|---|---|---|
| Playable mesh | `mission.gd:_build_playable_terrain`; `half_extent 1024 m`, `cell_size 16 m`, 128x128 quads = **32,768 tris** for 2048x2048 m (4.19 km²) | One triangle per 128 m²; a 2 km map has no ground micro-relief, no shell-hole bowls, no trench cuts, no fire steps, no banks/ruts |
| Height model | `terrain_height.gd`: analytic sum of 20 smooth hills, 6 depressions, 83 circular pads, 67 road segments, pond/creek carve, rolling sines; cached on a 16 m grid | Landform is a smooth sine/plateau field with flat circular pads; no erosion, terracing, river terrace or natural drainage; reads as a golf course with pads |
| Outer terrain | 3072 m square at 32 m step (`OUTER_TERRAIN_STEP` default 24, map JSON 32), plus **six squashed `SphereMesh` "Ridge" hills** and horizon landmark OBJs | Pancake horizon; low-poly spheres read as manufactured hills, not landscape |
| Boundary | `_build_boundary_wall`: 4 sides x 8 segments of 1 m-thick **2.7 m high box wall** with a box coping around the whole ±1024 m playable box | Literal 2.7 m wall around the map; kills immersion and confirms "arena" not "place" |
| Overlays | Fields (47), mud patches (23), craters (52 manual + 28 random), puddles (35), roads (67 segments), site pads are **separate conforming meshes** 0.014-0.069 m above terrain (`_conform_rect_mesh`, `_conform_ellipse_mesh`, `_add_crater`, `_ground_patch_material`) | Craters are flat concentric ellipse decals, not depressions; roads/fields are floating polygons with feathered alpha; z-swimming, visible straight polygon edges, no parallax/shadow grounding; up close they look like decals on a board |
| Grounding / collision | Analytic height sampled at 16 m grid, trimesh from the same 32k tris; 83 pads flatten gameplay anchors | Gameplay has to flatten every objective/spawn/road/field area to avoid a 16 m facet intersecting props; flatness is baked in by design |

### 2.2 Materials and shading

- **Four ground texture sets**, all **1K (1024²) JPGs** from Poly Haven (`grass_ground`, `brown_mud_02`, `dirt_floor`, `rock_face`) plus a `forest_floor` set; `terrain_ground.gdshader` samples albedo/normal/roughness/AO at `detail_scale = 0.25` (one 1K tile every 4 m), blends by slope + procedural fbm, and only uses triplanar for the rock layer on steep slopes. There is **no height-map/parallax/cavity blending, no detail normal maps, no texture arrays, no distance LOD**, and no anisotropy beyond project default (8x).
- **Tiling is obvious**: 1K repeated every ~4 m at eye height gives ~4 mm/texel (okay in isolation) but the same 4 photos repeat across 2 km with only a blobby fbm brightness break. In the probe, even with 2K textures + mipmaps, repetition was still visible until macro noise and multi-scale UV offsets were added.
- **Steep-surface mapping is wrong**: all ground layers use world XZ UVs; on steep slopes/crater rims this stretches the normal map into vertical streaks. The probe's first pass reproduced this exactly (trench walls looked like smeared rain-streaks); only adding triplanar projection for the chalk/clay wall layer fixed it.
- **Procedural fbm cost**: `terrain_ground.gdshader` calls `fbm2` (4 octaves of value noise x 8 hash ops) 3x for macro warp plus 1-2x more for puddles/forest — roughly 20+ noise evaluations per pixel. This burns fragment ALU for a blobby noise pattern; the probe replaced it with a 256² tiling RGBA noise texture (2 samples) and got a better look cheaper.
- **Puddles and water** are painted via shader masks (`smoothstep` on macro fbm + `puddle_amount`) on the terrain surface and `water_surface.gdshader` fakes sky reflection (`sky_reflection_tint * (0.022 + fresnel*0.20 + ...)`), no depth fade/refraction/planar reflection; the docs already admit "flat water shading up close". Probe confirms: a heightfield-alpha puddle mask gives hard polygon edges; separate water surfaces with depth fade and overcast sky reflection are needed.
- **Fallback/generated textures** in `game/assets/textures/` are 512² PNGs generated by `tools/build_textures.py`; 54 generated OBJ models use these or triplanar projections of the same CC0 sets.

### 2.3 Buildings, props, characters (authored vs generated)

- **Every building is box construction**: `_build_enterable_building` makes walls by splitting `BoxMesh` pieces around door/window openings (`_add_building_box`, `_add_building_wall`), `PrismMesh` gable roofs, `CylinderMesh` 4-sided spires, box foundations/ramps/trim, triplanar materials. No bevels, no roof overhangs/eaves/gutters/chimneys, no wall thickness variation, no UV-continuous masonry, no modular ruins, no facade detail beyond flat boxes. 41 such buildings across 4 POIs.
- **Props are procedural primitive OBJ meshes** from `tools/build_3d_assets.py` (~50 models: soldiers, guns, barn/chapel/hut/wrecked truck/trench/etc.; 100-18,000 faces), plus 18 CC0 Poly Haven glTF plant/rock/crate assets whose **MultiMesh scatter uses handcrafted proxies capped at <=220 tris** (`_prepared_scatter_proxy`). The docs themselves say "clusters are simplified procedural low-poly silhouettes, not scanned hero assets" and "bunker/rail forms are simplified".
- **Scatter is PRNG-filtered uniform noise**, not composition: 8.5-8.9k MultiMesh instances capped by constants (`MAX_RURAL_BOCAGE 150`, `MAX_CROPL...`, etc.), a **2,050 crop cap**, 150 hedgerows, 70 trees, etc. Density is spread thin and evenly over 4 km², with no edge/corridor/zone logic beyond avoid checks; the probe's 2,134 instances in 12,288 m² were 4-8x denser than the shipped map's density in the same area.
- **Characters** are generated/rigged from CC0 base GLBs and procedural attachments/primitive styling (`_build_character_visual`, `_build_rigged_character_visual`, `_add_helmet_style_attachments`, etc.); the user has separately judged those as not good enough. This spike does not own characters, but the same art-direction issue applies: procedural primitives plus flat PBR palettes will not reach the "looks real" bar.

### 2.4 Lighting, atmosphere and post

- Forward+ with 2-split soft shadows (130 m max), SSAO **disabled** in mission, SSR/SSIL/SDFGI off, glow on, height + volumetric fog on, 6 `FogVolume` ground mist ellipsoids, filmic tonemap, adjustment contrast 1.07/saturation 0.86, plus a full-screen post-process canvas shader (`vignette 0.26`, `grain 0.03`, `desaturate 0.06`).
- The atmosphere is used as a **soft-focus filter for missing structure**: without SSAO/AO/contact shadows, box buildings and overlay sprites float; the fix in `KNOWN_ISSUES.md` was to add grain/vignette/fog and desaturate, not to fix geometry/lighting.
- The local perf probes are already at the ceiling: docs record GTX 1070 Ti 1080p ~11.5 ms staging (87 fps), ~13.1 ms rural (77 fps), **~17.1 ms close-combat POI center (59 fps, p95 24.6 ms)** and **~20 ms 40 m overview (50 fps)**, with 3.34M triangles/frame, 0.35 s remote-POI stream hitch, and SSAO disabled because it measured 12-20 ms. The project cut fidelity (proxies, LODs, capped scatter, no SSAO/SSR) to stay near 60 fps, yet still looks blockout.

### 2.5 Why it is fundamentally the wrong pipeline for WW1

1. **No erosion/microrelief/trench anatomy in data**: everything is a handful of JSON parameters plus deterministic scatter code in a 16,582-line `mission.gd`. There is no authored map data layer (heightmap, splat/control maps, spline networks, prop/scatter layout maps, decal maps) and no offline import/compile step.
2. **Flat 2D features on a coarse 3D sheet**: the dark irony is that nearly all visual detail lives in meshes 2-7 cm above the terrain; every one of those is a seam/z-fighting/precision bug waiting at close range.
3. **No LOD/streaming architecture for terrain**: one 2048 m mesh at 16 m cells is both too coarse up close and too expensive to raise resolution (at 1 m it would be 8.4M tris; at 0.5 m 33M tris). You cannot fix fidelity by shrinking `cell_size` on a monolithic SurfaceTool mesh. You need clipmap/quadtree terrain LOD and streamed regions.
4. **Same materials everywhere**: 1K 4-layer splat with no strata, no height blend, no wet/dry coherent zones, no material-specific response; a WW1 battlefield needs distinct and layered geology (chalk/clay/mud/standing water/charred wood/rubble) driven by authored + geometric masks.
5. **No modular kit library**: there is no sandbag, duckboard, revetment, corrugated dugout, concertina wire, shell splinter, ruined masonry kit. Those are the actual visual vocabulary of WW1; none of it exists in `game/assets`.
6. **No art authorship**: Blender is not installed on this machine; assets are generated by Python primitives or fetched Poly Haven scatter props. A real map needs an authored modular kit and a compiled authored layout.

---

## 3. Recommended terrain, trench and rendering approach

### 3.1 Playable scale and layout model

**Recommendation: shift from "2 km square with 4 round POIs" to a WW1 depth-and-frontage battlefield.**

- **Vertical slice playable footprint:** **1024 m lateral (frontage) x 1024 m depth** = 1.05 km², with continuous trench lines spanning the full frontage.
- **Full target footprint after streaming is proven:** **2000 m lateral x 1200 m depth** plus a 1800-2500 m backdrop ring. The same region-based architecture scales by adding regions, not by rebuilding meshes.
- **Depth bands** (the axis that makes WW1 readable): rear/services (150-250 m) -> support/reserve lines (100-150 m) -> front line/parapet/No Man's Land (200-350 m) -> German front line -> German support/rear (150-250 m). Lateral sectors 300-400 m each (3 sectors in the slice, 4-6 in the full map), each with its own landmark/micro-terrain identity (flooded lowland, chalk ridge, ruined village edge, shattered wood).
- No boundary wall. Use natural/lethal boundaries (flooded marsh/canal, dense unbroken wire + abatis + barrage zone, rubble choke points, steep cutting) with invisible collision just behind them, plus fog/barrage overlay on the far side.

### 3.2 Terrain representation, resolution, LOD and streaming

- **Data representation: authored/compiled 16-bit heightfield** as the single source of truth, not analytic JSON formulas. Store playable height at **0.5 m/px** for the slice (2048x2048 samples = 4.19M x 2 bytes = **8.4 MB** on disk; 2000x1200 m at 0.5 m = 9.6 MB). This is tiny; it makes trench cuts, shell-hole bowls/rims, bank erosion, road cuttings and spoil mounds actual geometry. Outside the playable area store 2 m / 4 m heightfield rings.
- **Runtime height queries and collision** read the same compiled heightfield (`TerrainField.sample_height` bilinear on the region raster; replace `TerrainHeight`'s analytic model but keep its deterministic API `height_at`, `slope_degrees_at`, ground point helpers, and the parity fixture approach). Collision: per-region `HeightMapShape3D` (1 m collision samples near play, optionally 0.5 m in trench/traversal corridors) or trimesh per 128 m collision tile at physics LOD; never bake one 4 km² trimesh. `MovementRules.MAX_FLOOR_ANGLE_DEG = 46` and `FLOOR_SNAP_LENGTH = 0.35` matter: trench floors and crater rims must be validated against the 0.4 m radius capsule.
- **Runtime rendering: clipmap / quadtree LOD, not one mesh.** Two viable options:
  1. **Evaluate Terrain3D v1.1.0** (MIT, `TokisanGames/Terrain3D`, stable release 2026-10-30, explicitly supports **Godot 4.5-4.8+**). It gives a GPU clipmap with 7-10 LODs, 256 m regions (configurable 64-2048), up to 32 textures via texture arrays, texture displacement/tessellation (new in 1.1), AO texture support, holes, texture painting/wetness/colormap, and instancer. Pros: far less engineering than writing a clipmap; MIT licence is compatible; actively maintained; closely matches the look/tools we need. Risks: it is a C++ GDExtension with prebuilt binaries (adds a ~46 MB addon, needs a Windows/Linux binary shipped, offline build reproducibility); we have **not** tested it in this repo or under the dummy/headless renderer used by CI tests (`--headless` + dummy renderer may still load GDExtension classes or may fail; must be validated); region streaming is not in 1.1 (planned for 1.2), so at 2 km x 1.2 km all regions are resident (estimate: 256² region maps per region, 40-80 regions; roughly 100-250 MB VRAM unless region size/map formats are tuned); anti-tiling shader features must be kept off/lightweight on the reference GPU; and its default material shader is heavy unless customised (they ship a lightweight shader example).
  2. **In-house chunked heightfield + clipmap** (fallback, or preferred if CI/dependency simplicity wins): 64 m/128 m chunks with 4-6 prebuilt index LODs, vertices sampled from the compiled heightmap in a compute/vertex shader or uploaded as R16/R32F textures; screen-space error / distance LOD selection; 1-3 draw calls per LOD ring. This is a bounded 1-2 week task for a 2D heightfield (no CDLOD quadtree complexity needed at 2 km scale) and keeps zero binary dependencies.
  **Opinionated recommendation:** give Terrain3D a one-day spike in a branch (load, import heightmap, paint/splat, 1080p perf, headless CI behaviour, export build), and start the in-house clipmap in parallel only if Terrain3D shows CI or shader-control problems. Do not build on the existing monolithic mesh regardless.
- **LOD rings (target for 900 m fogged far clip):**

| Ring (distance from camera) | Grid spacing | Height source | Approx. tris in ring (full circle) | Notes |
|---|---|---|---|---|
| 0-40 m | 0.5 m | 0.5 m heightmap + trench strip meshes | ~40k | Normal-mapped + detail/parallax; trench kit LOD0 |
| 40-100 m | 1.0 m | 0.5 m sampled, 1 m mesh | ~53k | Full material stack |
| 100-250 m | 2.0 m | 1-2 m mesh | ~82k | Reduced layers/detail normal off beyond ~20 m |
| 250-500 m | 4.0 m | 4 m mesh | ~74k | 3-4 layers, no triplanar except cliffs |
| 500-900 m | 8-16 m | 8 m mesh | ~15-57k | 2 layers + baked macro color, fog does the rest |

  Worst-case visible geometry is ~300k terrain triangles (main pass); with frustum culling roughly 25-40% is visible, so **~80-150k terrain tris main pass** is realistic. That is a ~5-10x reduction from the probe's single 614k-triangle 12k m² patch.
- **Streaming:** 128 m or 256 m regions; keep 3x3 regions around the player (plus a low-LOD ring); stream height/control/color data and prop/scatter batches asynchronously with a 1-frame budget per region (background thread read + upload on main thread); preload the next 1-2 regions ahead of movement; target no hitch > 2 frames and no synchronous 0.35 s POI rebuilds. Music/ambient/simulation unaffected.

### 3.3 Trench geometry and carving strategy

**Do not rely on heightfield alone for trench walls, and do not place separate trench meshes on top of flat ground.** Use a three-part hybrid:

1. **Trench spline authoring layer** (source of truth): authored/drawn centreline polylines with per-vertex/segment attributes: `type` (front / support / communication / sap / approach), `depth` (front 2.1-2.5 m; support 1.8-2.2 m; communication 1.6-2.1 m), `floor_width` (front 1.1-1.3 m to clear the 0.8 m player capsule; communication 0.9-1.1 m; saps 0.8-0.9 m), `fire_step_side`/`height` (0.32-0.4 m high, 0.45-0.55 m wide, on the enemy side; keep at <=0.35 m where possible so the existing CharacterBody3D + `FLOOR_SNAP_LENGTH 0.35` handles it, or explicitly add step-assist/ramp boards), `parapet` (spoil/sandbag crest 0.35-0.6 m above ground, 1.4-2.0 m wide), `parados` (0.3-0.45 m above ground, 1.0-1.5 m wide), `sump` (0.25 m wide x 0.2 m deep channel at one side of the floor with local low points every 8-15 m for puddles), `traverse_interval` (5-7 m zigzag dog-legs with 1.2-2.0 m thick traverses; fire bays 4-6 m long flat firing sections), `revetting` (boards / corrugated iron / expanded metal / woven hurdles / bare chalk), `duckboards` (present/broken/absent), `water_level`, `dugout` anchors (entrance orientation, steps down 2.4-5 m, frame + corrugated roof + sandbags), `junction` markers (communication trench T-junctions, saps, listening posts, MG posts, aid posts).
2. **Heightfield carve**: stamp the full cross-section profile into the 0.5 m heightmap along sampled splines (0.25 m step along length) with analytic profiles and spoil-volume conservation; add local noise and collapsed sections. This gives correct collision, sightlines and shell-hole/ground interaction for free. At 0.5 m sample spacing a 1.1 m floor is only 2-3 samples wide, so reserve heightfield-only detail for gameplay/collision, and:
3. **Trench corridor detail strip meshes + modular kit** (the visual surface): for each trench segment generate a **ribbon mesh 4-6 m wide** (2 m along, ~0.2-0.25 m cross-section resolution across floor/fire step/wall/parapet/parados), conforming to the heightfield at its outer edges and replacing the terrain visually inside the corridor. Give it a dedicated material slot/UV layout (crib/splat along the wall: chalk/clay bands, wet base, mud floor) and merge per 64 m cell (1-3 material surfaces). On top snap the **modular kit**:
   - duckboard sections (2.4 m x 0.9 m, 2 runners + 11-13 slats; 4-5 variants: intact, sunk, broken, mud-buried, missing) along the walking channel;
   - revetment panels (2.0 m x 1.8 m: vertical posts at 1.0 m, horizontal boards or woven hurdles; corrugated iron sheets pinned to frames with sandbags at the base; 6-10 variants including gaps, sagging and broken sections);
   - sandbag courses along parapet/parados crest (2-3 courses, alternating bond, 0.55-0.6 m x 0.30 m x 0.18 m, 2-3 scale/shape variants, collapsed gaps every 8-15 m, darker wet bags near the ground; custom pillow/rounded-box mesh **not** spheres — the probe's superellipsoid placeholder already read better than spheres, but needs proper pinched ends, stitching, folds and a 2K hessian texture);
   - fire-step tread boards, sump grating, ladders/steps at dugouts, periscope/loophole plates, steel loophole shields, corrugated dugout entrances with black interior + steps, hanging gas-curtain blankets, trench signs, ration boxes, telephone cable runs, spent shells, crates;
   - **traverses must read**: flat-sided earth/sandbag blocks with revetment at 5-7 m intervals and a fire bay between, not an organic wavy snake (the probe's sinusoidal meander looked like a river canyon, confirming that authored zigzag/right-angle bays matter).
4. **Kit-layout generator** samples splines at metre intervals with deterministic seeded variation plus authored overrides, places modules into 64 m cells, outputs per-cell static merged meshes (or MultiMesh transforms for repeated modules) and simple collision proxies (boxes for revetment/sandbag caps, ramps/steps for fire steps and duckboards). Colliders for sandbag walls/parapets can be low boxes/capsules; trench floor and walls collide via the heightfield/strip mesh.

**Reference anatomy (era authenticity):** British/French/German front trenches were narrow and deep: typically ~2.5 m (8 ft) deep, ~1-1.2 m wide at the floor, with a fire step, parapet, parados, traverses/fire bays, duckboards over a sump/drainage channel, revetment in soil that would not stand, dugouts 2.4-5 m deep (often 2.5-5 m), wire belts 8-30 m in front and No Man's Land typically 100-300 m (sometimes 50 m or up to 500 m depending on sector). Sources: [Wikipedia Trench warfare](https://en.wikipedia.org/wiki/Trench_warfare), [The National WWI Museum and Memorial - Trench Warfare](https://www.theworldwar.org/learn/about-wwi/trench-warfare), [History on the Net](https://www.historyonthenet.com/ww1-trenches-what-is-a-trench), [HistoryCrunch](https://historycrunch.com/main-parts-of-the-world-war-i-trenches/), [Beaches of Normandy — Inside the WWI Trenches](https://www.beachesofnormandy.com/articles/Inside_the_WWI_Trenches_Warfare_Survival_and_the_Soldiers_Experience/?id=59d0070042). Also note the French/Belgian water-table problem in Flanders: parapets were built up above ground with sandbags because trenches flooded within a metre of the surface (reason to make flooded sectors, sumps, pumps and corduroy tracks part of the map design).

### 3.4 Material, splat, strata and PBR stack

- **Layer budget: 8-10 ground materials, two-tier resolution.**
  - Hero 2K sets (4): **wet churned mud** (Flanders clay, dark, high specular variation, footprint ruts), **chalk/limestone** (pale grey-cream, dust/powder + blocky fracture; Somme/Champagne walls and crater ejecta), **broken earth/ejecta** (grey-brown clods, mixed with chalk/mud), **residual grass/weeds** (mottled olive/khaki, patchy/yellowed, not lush).
  - Secondary 1K sets (4-6): clay/ochre subsoil, scorched/blackened earth, shattered-wood ground (chips/splinters), cobble/road (rear village/causeway), gravel/ballast, brick/rubble.
  - CC0 sources: Poly Haven (`brown_mud_02`, `grass_ground`, `dirt_floor`, `rock_face`, `weathered_planks`, `hessian_380`, `worn_corrugated_iron`, `brick_wall_02`, `roof_slates_02`, `concrete_wall_005`, `cobblestone_floor_05`, `gravel_floor`, etc.) and ambientCG (large CC0 library of ground/rock/chalk/clay/brick/fabric materials; 1K-8K JPG/PNG, no account). Add a curated set of 2K or 4K downloads and record source URL/author/licence/SHA-256 in a manifest as the current `WorldAssetLibrary` already does.
- **Control/splat maps:** authored/compiled per-region RGBA8 maps at 1 m/px (4 layers per map; use two maps or a layer-ID + weights scheme for 8 layers). Drive masks from **authored painting + geometry** (slope, curvature, height-to-water, distance-to-trench-profile, crater ejecta annuli, road/field splines, shell-hole density, vegetation mask), not pure procedural noise. Add a **0.5 m detail control map** only along trench corridors/craters if needed, or bake the strip meshes' UV-aligned material masks (preferred for trench walls).
- **Height-blending + triplanar:**
  - Blend layers by **texture height** (store height in normal alpha or a packed channel) or at least height-derived cavity; hard-ish transitions + height bias for crisp geological edges; carve strata bands into the trench-wall strip mesh material using world Y + band noise + per-segment chalk/clay mix (as tested in the probe).
  - **Triplanar projection for steep faces** (chalk/clay/rock/rubble), properly blended world-space normals; avoid world-XZ mapping on walls (probe showed vertical streaking). Keep triplanar to the steep layers only (3x sample cost for 1 layer) instead of all layers.
  - **Macro variation with tiling noise textures, not per-pixel fbm**: 256² or 512² tileable RGBA noise (R low-freq, G mid, B micro) sampled 2-3 times at 0.02-0.3 m^-1 scales; break tiling with per-layer UV offsets/rotations and channel-dependent tint/saturation. Optionally bake a 256²/region macro color/AO map for 250 m+ distances and fade detail out.
  - **Detail normal / two-scale normals**: sample a 1K detail normal at 0.5-0.7 m tiling in the near ring only; fade with distance to prevent shimmer (probe: mipmaps essential; without mipmaps textures aliased and tiled worse).
  - **Texture displacement / parallax**: use Terrain3D displacement/tessellation or shader parallax occlusion mapping in the 0-40 m ring (amplitude 2-6 cm, sharpness tuned); disable beyond ~15-25 m for performance. Even 3-5 cm of clod/root/rut relief at eye height sells ground realism more than another albedo layer.
- **Wetness and weather:** one global wetness uniform (0..1) from weather preset; mud roughness decreases and darkens (probe used base roughness ~0.85 & wet exponent 0.5-0.6), puddles/wet rims get low roughness; rain adds ripple animations, splash particles and extra specular; dry/dawn preset raises mud roughness and lightens dust. Keep it coherent per layer/zone (e.g., trench floors always wetter than parados; crater bottoms saturated).
- **Texture import rules:** VRAM compressed (BC7/DXT5 for colour/ARM, BC5/RGTC for normal maps), mipmaps enabled, anisotropic 4-8x for ground, 2K max for terrain (4K only if a hero set is used at <2 m and VRAM allows). Probe measured **235 MB texture / 310 MB VRAM** for 15 2K PBR maps + 2K HDRI sky + splat/noise with BC7/BC5 + mips vs **429 MB texture / 488 MB VRAM** uncompressed/no-mip in the first probe pass, plus visible tiling/shimmer without mipmaps. With 4 hero 2K + 5 secondary 1K terrain sets, terrain textures should land around **~70-100 MB VRAM**; keep total scene texture budget <= 1.0-1.2 GB for the 2 GB minimum spec and <= 2.5 GB on the 8 GB reference GPU.

### 3.5 Craters, shell holes, puddles, water and decals

- **Craters/shell holes are real geometry in the heightmap** (bowl + raised rim + ejecta apron), authored into crater density masks: large mines 8-18 m, medium shells 2.5-6 m, small 1-2.5 m, overlapping in churned zones; 250-500 craters in a 300 m x 100-150 m No Man's Land band (clustered along fire lanes, tracks and wire; sparser in rear fields). Add a second scatter layer of 100-300 "surface shell scabs" as decal/normal-mapped shallow bowls for near-field density without 0.5 m height sampling.
- **Water as separate surfaces, not a splat mask** (probe lesson: alpha-mask puddles on a 0.2 m raster gave hard white polygons). Render:
  - a low-cost planar-ish water quad/mesh for each crater basin/sump/pond with **depth-fade transparency** (sample depth texture or compute depth from heightfield at water plane), dark muddy bottom tint, fresnel + sky reflection (overcast HDRI/radiance, low roughness 0.03-0.08), scrolling/detail normal ripples, rain rings, and optional gentle vertex swell; fade alpha to 0 at the shoreline and darken/wet the surrounding terrain via a wet rim mask;
  - painted **puddle decals** (planar reflection not needed) in ruts and shell holes for small water, capped and distance-culled;
  - trench sumps as water lines at spline-authored local minima (water level per trench segment), with duckboards above them; shell holes filling to varying levels.
- **Decals:** Godot `Decal` atlas (2K) for shell scorch, mud splashes, craters (small, surface), foot/vehicle tracks, debris stains; **<= 96 active**, distance-culled, pooled; never use decals for large-scale terrain shape.

### 3.6 Kits, buildings, fortifications and vegetation

- **Trench/wire/fortification kit (all original Blender-authored meshes + CC0 PBR textures, 2K/4K atlases):**
  - Duckboards (5 variants: intact, sunk, broken, half-buried, missing; ~60-140 tris module).
  - Revetment panels (boards, expanded metal, corrugated iron, woven hurdles; 2.0 m modules, 6-10 variants; 150-400 tris).
  - Sandbag courses/walls/parapets (modular 1.0 m bag clusters + single 0.6 m bags; 4-6 variants; 80-180 tris per bag cluster; 2K hessian with wet mud blending).
  - Wire belts: screw pickets/knife rests (30-80 tris) + concertina coils as alpha-tested planes/ribbon strips (2-3 crossed strips per 3.6 m bay, 6-12 tris each) + straight/zigzag strand cards; 3-5 belts, some gaps/broken lanes (important gameplay readability).
  - Dugout entrance, corrugated roof, timber frame, ladder/steps, pump, periscope, loophole shield, MG emplacement (wood/concrete/sandbag), mortar pit, latrine, aid-post sign, telephone wire, ration tins/crates, dud shells, graves.
  - Debris field: broken plank, cart wheel, crates, shell casings, equipment scraps, funnel-shaped shell holes with scorched rims.
  - Ruined masonry kit: brick/stone/plaster wall pieces (2-4 m lengths, broken stepped tops, window/door openings with lintels/sills/quoins, exposed lath/roof trusses, collapsed roof tiles/brick rubble) in 8-12 modules + corner/end caps; 500-3000 tris each; snap 0.25 m grid; atlas 2K/4K PBR; combine into 15-30 ruin structures per village sector, with 3-5 enterable cellars/dugouts (not 41 full box houses). Add a concrete pillbox/bunker module for strongpoints (thicker walls, embrasure, weathering, rebar) since WW1 German concrete strongpoints existed (e.g. pillboxes 1917-18), plus timber revetments.
- **Vegetation kit:** shattered woods: broken trunks (snapped at 1-4 m with splintered tops, 4-6 variants, 300-1200 tris), fallen logs, splintered stumps, tangled branches, a few surviving pollarded trees with sparse alpha foliage cards (6-10 variants, 3 LODs + billboard), brambles/weeds/grass clumps as alpha-test cards (2-4 per clump, 2 LODs + billboard) only in rear/damp areas. 150-300 stumps + 10-20 shattered standing trunks per 100x100 m wood; no lush hedgerows/olive fields.
- **Prop/kit instancing:** 64 m streamed cells; repeated modules (sandbags, wire coils, duckboards, weeds) via **MultiMesh per module type per cell**; unique ruin/dugout groups merged per cell; LOD/visibility ranges for each; small props cast no shadows beyond 20-25 m; disable shadow casting on grass cards/water.
- **Density strategy:** authored density masks per zone (trench corridor, parapet, crater belt, wire belt, NML, wood, ruin, rear camp) + deterministic seeded variation; composition rules (e.g., no duckboards where crater destroyed trench; sandbag gaps over springs/sumps; wire heavier on key approaches; debris denser near ruins/dugouts) rather than uniform PRNG scatter. Authored hero landmarks override generator seeds.

### 3.7 Lighting, atmosphere, fog and post stack

- Keep **Forward+ (Vulkan)** on Windows desktop; keep the weather-preset structure (`weather` per map/mission: overcast dawn, drizzle/mud, misty dawn, dusk/ember). Target palette: **grey-green/ochre/brown, chalk cream, wet dark earth, rust-iron and hessian**, with low saturation (probe settled around saturation 0.70, slight contrast 1.06-1.08, ACES tonemap, exposure ~0.9-1.0). Drop the heavy "WWII film filter" reliance: post should be a subtle split-tone/vignette only, not a substitute for contact shadows.
- **Sky/ambient:** 2K CC0 HDRI overcast skies from Poly Haven (`overcast_soil_puresky` or `kloofendal_overcast_puresky`) for ambient/reflection/background; rotate sky so the brightest region agrees with the soft sun. Keep ProceduralSkyMaterial fallback for missing assets.
- **Sun/shadows:** one DirectionalLight3D, low-energy cool/warm grey sun (probe: energy ~0.7, angular distance ~8-9 deg for soft overcast penumbra), 4-split PSSM 4096 atlas, max shadow distance **80-100 m** (trench gameplay is close), terrain shadow proxy only at reduced LOD (or terrain cast_shadow off + decal/capsule contact ambient occlusion baked into kit meshes; probe measured terrain shadow casting at ~2.6-5.3 ms depending on cascade/setup, so a low-LOD shadow proxy is important), soft shadow filter quality 2-3, bias tuned. A weak shadowless opposite fill light (energy 0.1-0.15) is fine.
- **AO/SSAO:** enable **SSAO Medium (project `environment/ssao/quality=1`), radius ~1.5, intensity 2.4, power 2.0, detail 0.5, horizon 0.06, light affect 0.2**. Probe: SSAO Medium cost **+1.0 ms** at 1080p (7.81 -> 8.81 ms); an earlier probe with quality=2 measured ~11 ms at 1080p, so do not ship High SSAO on the reference GPU. Bake AO/cavity into kit meshes (vertex AO or texture AO) so SSAO is a complement, not the only contact shading.
- **Fog/volumetric:** depth fog (density ~0.006-0.008, grey-green colour, height fog 3-5 m, aerial perspective 0.4-0.5, sky affect 0.5-0.6) + light volumetric fog (density ~0.004-0.006, 64³ volume, temporal reprojection ON; probe cost +0.3 ms at 1080p); 2-4 authored `FogVolume` ellipsoids in low hollows/craters/trench networks for shell-smoke/haze (not 6 giant blobs). No SSR/SSIL/SDFGI. Glow enabled only for lamps/flares/muzzle flashes with low intensity (probe used intensity 0.3, threshold 1.2, soft-light blend). Optional: 1-2 reflection probes or a simple planar reflection only for hero flooded craters if needed (sky radiance + roughness already looked plausible in probe).
- **Post-process:** subtle vignette (0.15-0.2), low grain (0.012-0.02), contrast/saturation via Environment adjustments; no heavy desaturation filter. Keep the Godot post canvas shader but retune; keep it below the HUD layer.

---

## 4. Authoring and production pipeline

### 4.1 Source data and tools

- **Tooling:** Godot 4.8 (installed), Python 3.13 (installed; no numpy/Pillow in the system Python — **Blender 4.x LTS** is not installed on this machine but is free/open source (GPL, tool only, not shipped) and bundles numpy; alternatively add a **dev-only** pinned numpy + Pillow venv under `tools/requirements-dev.txt` for the offline map compiler while keeping the runtime zero-dependency). Recommend installing Blender 4.x LTS on the dev machine for kit/ruins/character authoring and using its glTF exporter; no paid DCC/cloud/telemetry.
- **2D authoring layers (all stored in-repo as versioned PNG16/PNG/GeoJSON/JSON):**
  - `height_base` (16-bit PNG, 0.5 m playable)
  - `trench_splines.geojson`: centerlines with trench type/profile attributes, dugout/junction/MG-post anchors
  - `crater_mask` / crater list or density map + big crater anchors
  - `splat_layers` (painted material weights 1 m/px) + `detail_mask`
  - `roads`/`paths`/`water` splines/heightfields, `water_levels`
  - `ruin_layout` footprints + module selection seeds, `landmark` points
  - `wire_belts`, `vegetation_mask`, `debris_fields`
  - `sector/zones` metadata: mission anchors, spawn/objective/extraction/mission area pads, no-build/gameplay-clearance zones, weather/palette overrides.
  - Tools for drawing: GIMP/Krita/Inkscape/QGIS (free) or a tiny custom Godot/Python map editor; simplest is PNG layers + JSON exported from QGIS/Inkscape or hand-edited JSON for splines.
- **Real-world base data (optional, free):** open DEMs (NASA SRTM 30 m public domain; Copernicus GLO-30 free with attribution) for macro landform character of a chosen Western Front sector (Somme plateau rolling chalk; Ypres salient flat wet lowland; Chemin des Dames ridge). Do not use modern satellite/OSM geometry as a 1914-18 replica: villages/fields/roads changed completely. Treat real places as *inspiration* (as current docs do) or use a clearly fictional sector. Primary-map reference for trench shapes/density: McMaster University WWI trench maps (1:10,000/1:20,000), National Library of Scotland British WW1 trench maps, Library of Congress WWI maps, National Archives WO maps — reference only; verify rights before copying any map raster into shipped content.
- **Map compiler (`tools/build_ww1_map.py` or Godot `--headless --script` tool):** deterministic offline pipeline:
  1. Load base heightfield + splines + masks + seeds.
  2. Stamp trenches (analytic cross-section along splines at 0.25 m steps into 0.5 m heightfield) with spoil mounds, sump/water levels, fire-step/parapet/parados, collapsed segments, junction handling; stamp craters (bowl + rim + ejecta), tracks/ruts, dugout pits, bank/cutting erosion, water basins.
  3. Smooth/erode optional micro-pass (height noise at 2-5 m and 0.5-1 m scales in churned/wood zones; do not globally roughen trench floors/fire steps/roads/pads).
  4. Compute splat/control maps + wet zones + water masks + AO/curvature from final height; compute slopes/clearances; validate gameplay (floor slope, step clearance for 0.4 m capsule, trench floor min width, pad flatness, spawn/objective walkability, water depth, no prop overlapping trench path).
  5. Generate kit layout from splines/masks: duckboards, revetment, sandbags, wire, pickets, debris, stumps, ruins, dugouts; add per-cell scatter from density masks with avoidance rules; output per-128m/64m cell JSON/binary + per-region height/control/color textures.
  6. Emit deterministic **TerrainField** test fixtures (sample points across each region) so Python validator and GDScript runtime share the exact same compiled heights (replaces analytic parity with compiled-raster parity).
  7. Emit asset/licence manifest entries (source URL/author/licence/SHA-256) and a build report (counts, slope histograms, water coverage, estimated triangle/instance budgets).
- **Compiler performance:** the pure-Python probe generated 308k height samples + 307k splat pixels + 2,134 prop transforms in **43 s** without numpy (5 s heights, 6.6 s mesh binaries, 31 s Python splat loop). With numpy/vectorisation the same for 2048x2048 / 1 km² should be a few seconds; keep the compiler fast enough for iteration (seconds to <1 min) and cache per-layer outputs.

### 4.2 Kit and asset authoring

- **Blender kit pipeline** (modular, metre-scale, 0.25 m snap where applicable):
  - Source `.blend` files in `art_src/` (not shipped), exported glTF/GLB per module with LODs and collision proxy naming; `tools/` importer script validates triangle counts, bounds, material slots, UVs, texture references, licence manifest.
  - Texture strategy: 2K/4K shared atlases per kit (wood/metal 4K or 2K, hessian 2K tiling, masonry atlas 4K, rubble/ground 2K, wire/foliage alpha 1K-2K). Use CC0 Poly Haven/ambientCG maps as source; bake AO/curvature/height variation into textures/vertex colour; no paid texture services.
  - LODs: 0 (<=25 m), 1 (25-70 m), 2 (70-150 m / billboard), shadow proxy; visibility ranges per cell; disable shadow on far LODs/small props.
  - Authoring order: (1) 1 hero 100 m trench slice kit (duckboard, revetment, sandbags, wire, debris, crater water) -> visual gate; (2) ruins kit + dugout; (3) shattered wood/vegetation; (4) character/weapon replacement (separate workstream, highest remaining art risk).
- **Licences and provenance:** ship only CC0/CC0-compatible or original project-authored assets; record each asset in `game/assets/**/manifests/*.json` with source URL, author, licence, SHA-256 (extends existing `WorldAssetLibrary` / `environment_assets.json` approach). Poly Haven CC0-1.0 and ambientCG CC0-1.0 are safe; Terrain3D MIT (if adopted); Blender GPL is tooling only. Do not ship IWM/Imperial War Museum photos or trench maps without checking terms (many IWM images are IWM Non-Commercial licence, not CC0); use publicdomainreview/Library of Congress/public-domain sources for mood reference only, or keep mood boards out of shipped files.

### 4.3 What to scrap vs reuse

| Current asset/system | Decision | Notes |
|---|---|---|
| `maps.json` elevation/hills/depressions/pads/roads/fields/craters/hamlets/landmarks (WWII Cotentin) | **Scrap content**, reuse JSON-validation/content-loader pattern | Replace with WW1 sector layout + compiled heightmap/control maps/spline data; keep schema validation and tests |
| `TerrainHeight` analytic model | **Scrap analytic formulas, keep API + parity-test concept** | Replace with compiled heightfield sampler `TerrainField` (bilinear on 0.5 m raster); keep `height_at`/`slope`/pad/water queries and parity fixtures against the Python compiler |
| 16 m monolithic terrain mesh + 32 m outer terrain + sphere ridge hills | **Scrap** | Replace with clipmap/chunked LOD + horizon backdrop ring; never build monolithic 2 km mesh |
| `ground_patch.gdshader` feathered overlay meshes (fields/roads/craters/puddles) | **Scrap** | Kill overlay meshes entirely; paint splat/control maps, bake fields/roads into splat + height, make craters heightfield geometry, water separate meshes |
| `terrain_ground.gdshader` | **Scrap body, reuse design ideas** (layer blending, wetness/puddle uniforms, weather wiring) | Rewrite: 8-layer control maps, height blend, triplanar walls, noise-texture macro, detail normals, POM/displacement, distance LOD; keep weather parameter plumbing |
| `water_surface.gdshader` | **Partially reuse** | Keep ripple/rain-ring/reflection ideas; rewrite for depth-fade shorelines + overcast sky/planar reflection and separate sump/crater water |
| `overcast_sky.gdshader` / weather presets / `post_process.gdshader` | **Reuse with retune** | Keep presets/sky fallback; use CC0 HDRI overcast skies; reduce post reliance |
| `world_asset_library.gd` + environment manifest + `environment/LICENSE.txt` | **Reuse and extend** | Proven CC0 download/manifest/hash/loader pattern; upgrade to 2K/4K hero sets, layered materials and kit manifests |
| 14 CC0 Poly Haven texture sets (1K) and 18 CC0 glTF models | **Reuse selectively** | Keep as secondary sets and scatter bases; upgrade hero ground/wood/fabric/masonry to 2K/4K; many models are plants/rocks/crates still useful for rear areas/rubble |
| 54 generated OBJ/MTL models (procedural soldiers, buildings, props) + `tools/build_3d_assets.py` | **Scrap as hero assets** | Keep generator as placeholder/fallback only if needed for CI tests; do not ship box/primitive buildings as final art; characters need separate replacement |
| Box/prism building builder, `_building_specs`, 41 enterable buildings | **Scrap** | Replace with modular ruin/digout/cellar kit; 3-5 enterable hero spaces, more exterior ruin shells |
| 56 merged low-poly "liveliness" clusters, rural density layers, PRNG scatter caps | **Scrap placement logic, reuse ideas** | Replace with authored density masks + zone/corridor composition + per-cell MultiMesh/merged batches; keep deterministic seeds and ambient battle/liveliness hooks |
| `battlefield_runtime.gd` / ambient battle / audio hooks | **Reuse** | Independent of terrain; tune distant barrage/smoke/flare layers to WW1 |
| `mission.gd` world-building half (~10k lines of procedural builders) | **Scrap/retire** | Extract reusable gameplay/network/UI logic; move world building to compiler-generated data + lightweight runtime chunk streamer |
| Deterministic tests, content validators, coverage gate, ENet smokes, hidden-window updater, QA helper | **Reuse** | Extend tests to compiled-height parity, trench clearance, budget caps and probe scripts (outside CI or headless-safe) |

### 4.4 Workflow and time cost estimate (one artist + part-time engineer)

| Stage | Work | Estimate |
|---|---|---|
| 0. Spike/decision | Terrain3D vs in-house clipmap one-day test; Blender install; project wiring plan | 2-4 days |
| 1. Compiler + runtime terrain | numpy map compiler (height/craters/trench carve/splat/water/validation), runtime `TerrainField` + clipmap/chunk renderer + streaming + collision, parity tests | 2-3 weeks |
| 2. WW1 material stack | 8-10 CC0 sets (2K/4K), control maps, height blend + triplanar + macro noise + wetness + water surfaces; weather retune | 1.5-2 weeks |
| 3. Trench kit + spline layout | Blender modular kit: duckboards, revetment, sandbags, wire, dugout, props, debris; 100 m hero slice; spline→kit layout integration | 3-4 weeks |
| 4. Ruin/village + wood kit | ruin modules, 3-5 enterable cellars/dugouts, shattered trees/stumps, weeds cards | 2-3 weeks |
| 5. Slice dressing + missions | 1 km² slice layout, 3 sectors, mission spaces/objective pads/cover, landmark set pieces, lighting/fog pass | 2-3 weeks |
| 6. Perf/QA | 1080p profiling, LOD/stream budgets, visual review vs reference, long soak | 1 week |
| **Total** | Playable high-quality vertical slice | **~10-14 weeks** for one artist + engineer; first playable trench slice in ~3-4 weeks |

This is deliberately front-loaded on reusable tooling and kits so a second 1-2 km map costs ~2-3 weeks (new layout + compiler run + dressing), not another full rebuild.

---

## 5. Quantified budgets

### 5.1 Reference hardware and measured probe baseline

Local probe machine: **NVIDIA GTX 1070 Ti 8 GB**, driver 32.0.15.8278, Godot 4.8 stable Vulkan Forward+, Windows, 2560x1440 desktop, probe window 1920x1080. Frame time measured over 150 frames with vsync disabled after warm-up. Probe scene: 128 m x 96 m inner patch at 0.2 m grid (308,321 verts / 614,400 tris), outer 512 m ring (16,641 verts / 31,232 tris), 2,134 MultiMesh prop instances (505 sandbags ~196 tris each, 448 duckboard slats, 308 revetment boards, 104 wire pickets, 606 wire spans, etc.), 15 2K CC0 PBR textures + 2K CC0 overcast HDRI, custom splat+triplanar terrain shader, 4-split 4096 soft shadows (150 m), depth+height fog, ACES tonemap, FXAA/FXAA1, SSAO Medium/High tested. **Not** representative of final scale/characters/FX; it validates the material/lighting stack and per-pixel/geometry costs.

| Probe measurement (1920x1080 unless noted) | avg ms | p95 ms | fps (avg) | Draw calls | Primitives | Texture / video MB |
|---|---|---|---|---|---|---|
| `over_top` gameplay view, base (no SSAO/volfog), 4-split 150 m shadows | **7.81** | 8.35 | 128 | 43 | 2,794,256 | 234.9 / 310.1 |
| `trench_along` in-trench view, base | **5.76** | 6.71 | 174 | 86 | 3,622,968 | 234.9 / 310.1 |
| `over_top` + SSAO Medium (quality 1) | **8.81** | 9.34 | 113 | 43 | 2,794,256 | 234.9 / 310.1 |
| `over_top` + SSAO Medium + volumetric fog | **9.12** | 9.61 | 110 | 43 | 2,794,256 | 246.1 / 321.2 |
| `overview` 15 m elevation, + SSAO + volfog | **12.32** | 12.81 | 81 | 91 | 3,530,264 | 246.1 / 321.2 |
| `over_top` base, 2-split 90 m shadows | 10.52 | 11.01 | 95 | 38 | 2,189,316 | 234.9 / 310.1 |
| `over_top` base, 2-split 90 m, terrain cast shadow OFF | **5.18** | 5.70 | 193 | 36 | 960,516 | 234.9 / 310.1 |
| 1280x720, base 4-split 150 m | 4.40 | 4.79 | 227 | 43 | 2,794,256 | 173.8 / 236.7 |
| 1280x720, + SSAO Medium | 4.95 | 5.44 | 202 | 43 | 2,794,256 | 182.5 / 245.4 |

Notes:
- **SSAO Medium (quality 1) costs ~+1.0 ms at 1080p**; an earlier pass with SSAO quality 2 measured ~+11.4 ms (31.95 vs 20.51 ms with an earlier heavier shader), so the quality tier is the dominant factor — keep quality 1 and never assume SSAO High is free.
- **Volumetric fog costs ~+0.3 ms at 1080p** at density 0.006/64³.
- **Terrain shadow casting is expensive**: 4-split 150 m total primitive count is 2.79M; removing terrain cast shadow (with 2-split 90 m) drops to 0.96M primitives and 5.18 ms. (The 2-split measurement being slower than 4-split at full terrain shadows looks like cascade/fill peculiarity on this GPU; do not rely on 2-split being cheaper without re-testing with a low-LOD shadow proxy.)
- **Texture memory**: first probe pass (uncompressed, no mipmaps) measured 429.2 MB textures / 488.4 MB video and showed visible shimmering/tiling aliasing; switching to VRAM-compressed BC7/BC5 + mipmaps reduced this to 234.9 MB textures / 310.1 MB video with visibly better stability. 15 2K maps is more than the final terrain needs (final plan: 4 hero 2K + 5 secondary 1K => ~70-100 MB terrain textures).
- **Draw calls are low (36-91)** because geometry is merged/MultiMesh; this is not a draw-call-bound problem. The bottleneck at 1080p is **fragment shading (12-14 texture samples/pixel + triplanar + normal work) and shadow-pass geometry**, not draw calls.
- **Probe setup time** after import cache was **~0.30-0.34 s** to read the 308k-vertex binary mesh, build tangents, load 15 textures, create 2,134 MultiMesh instances and start rendering. Offline generation of the probe data was 43 s in pure Python (no numpy); with numpy this should be seconds — use an offline compiler, never runtime generation.
- **Probe visual critique (honest):**
  - Big improvement over current map: overcast HDRI sky + soft light + fog + dark wet mud + 2K PBR + triplanar wall strata + real trench carve + craters with water + wire belts + duckboards + sandbags reads immediately as a WW1 battlefield; overview shot looks like a coherent trench system rather than a decal board.
  - Remaining probe defects that the production plan must fix: (1) sandbags are smooth superellipsoid loaves, too light/uniform, need authored pillow meshes, colour variation and partial burial; (2) trench walls are still too smooth/canyon-like with only 0.2 m geometry — the recommended 0.25 m cross-section strip mesh + revetment/boards/corrugated kit fixes this; (3) the sinusoidal trench centreline reads as a river/canyon, not zigzag fire bays/traverses; use authored angular splines; (4) puddles painted via splat alpha show hard stair-stepped white polygons — use separate water meshes with depth fade + wet shoreline; (5) foreground tiling still faintly visible — use 4K hero maps, macro colour map, stronger noise breakup/detail normals; (6) distant horizon in the probe is a flat edge with fog — production needs low-LOD backdrop ring + distant shattered tree line/village silhouettes; (7) the revetment boards look sparse/dark and some placement on sloping walls is off — the kit must be authored to snap to the strip mesh profile; (8) sky/lighting in the probe is overcast but flat/dim in places — add practical lights (dugout lanterns, flares), wet specular highlights, rim contrast; tune per weather preset; (9) one benchmark run showed anomalous frame spikes (100+ ms) on a busy machine; rerun was clean — treat probe timings as short local samples, not a soak.

### 5.2 Target budgets (1080p, 60 fps = 16.6 ms)

**Frame time split (GTX 1070 Ti; scale down for GTX 1050 2 GB via quality presets):**

| Category | Target (ms) | Notes |
|---|---|---|
| Terrain + materials + shadows | <= 8.0 | Probe terrain+props+4-split shadows+SSAO medium+fog = ~9.1 ms for an over-dense 614k-tri patch; clipmap LOD + 4K only near should keep this <= 8 ms |
| World props/kit/ruins/vegetation (main + shadow) | <= 4.0 | MultiMesh/merged cells, LODs, shadow-limited |
| Characters/weapons/FX/UI | <= 3.0 | 7 players max; <= 24 AI/ambient actors; pooled particles/decals |
| CPU/sim/net/physics headroom | <= 2.5 | Existing sim budget; keep world streaming off main thread |
| Total | **<= 16.6** | p95 target <= 18 ms; no sustained drops below 30 fps; 720p/low preset target 60 fps on GTX 1050-class |

**Render budgets (per frame, at 1080p):**

| Budget | Target | Cap / notes |
|---|---|---|
| Terrain triangles, main pass | 80-150k typical | <= 300k worst case (clipmap rings, frustum-culled) |
| Total triangles across all passes (incl. shadows) | 0.8-1.2M | <= 1.5M; shadow pass uses LOD proxies |
| Draw calls total | 100-150 typical | <= 200 (terrain 1-8, world cells ~20-50, kit MultiMeshes ~30-60, characters ~10-20, transparent ~15-25, shadow ~15-30) |
| Visible MultiMesh/prop instances | 3,000-6,000 | <= 8,000; >= 80% small props shadowless/visibility-ranged |
| Texture VRAM total | 0.8-1.2 GB | <= 1.8 GB (fits 2 GB min spec tightly; reference 8 GB has headroom); terrain <= 120-160 MB; sky <= 32 MB |
| Total scene VRAM (textures+buffers) | 1.0-1.5 GB | Probe: 310-321 MB for terrain/props/sky only |
| Shadow map | 1x 4096 atlas, 4 splits, 80-100 m | soft shadows quality 2-3; terrain casts via reduced LOD proxy or near cascade only; <= 300 shadow-casting objects; shadow pass <= 2 ms target |
| Lights | 1 sun + 1 shadowless fill + <= 8 local omni/spot within 35 m | <= 2 shadowed local lights; distance-gated, flicker/emissive cards preferred for distant fires |
| SSAO | Medium (quality 1), radius 1.5, intensity 2.4, power 2.0 | ~+1 ms at 1080p |
| Volumetric fog / fog volumes | volumetric on low density (64³), 2-4 FogVolumes | ~+0.3 ms; no SSR/SSIL/SDFGI |
| Particles | <= 800 typical, cap 1,500 | smoke columns <= 6, ground fog cards <= 24, rain <= 1,200 |
| Decals | <= 96 active | atlas 2K, pooled, distance-culled |
| Dynamic lights / flares | <= 4 active flares/searchlights | pooled |

**Terrain data and streaming memory:**

| Item | Size |
|---|---|
| Playable 1 km x 1 km heightmap, 0.5 m, 16-bit | 2048² x 2 B = **8.4 MB** on disk/RAM (full 2 km x 1.2 km = **9.6 MB**) |
| Splat/control maps, 1 m/px, 2x RGBA8 | 1024² x 4 x 2 = 8.4 MB per km² (full 2 km x 1.2 km = 19.2 MB); streamed per region |
| Water mask / macro colour map | 1-4 MB per km² |
| Region control/height/colour runtime (Terrain3D-style 256 m regions, 40-64 regions) | ~60-120 MB VRAM at 1-2 km; custom clipmap ~20-40 MB VRAM (height/control textures only for near rings) |
| Collision height shapes | ~1-4 MB CPU/region; stream 3x3 regions |
| Streamed prop/kit transforms & meshes | per 64 m cell: 100-500 instances, 10-40 KB transforms + shared mesh data; stream cells 2-3 rings ahead |
| Streaming hitch target | <= 2 frames, async; preload ring ahead; no synchronous POI rebuilds |

**Density and asset counts for a 1 km x 1 km slice:**

| Feature | Target count |
|---|---|
| Trench network total length | 2.5-4.0 km (two front lines ~1 km each + supports + ~8-12 communication trenches ~80-150 m + saps/listening posts) |
| Trench kit modules | ~10 modules per metre of trench (revetted sections, posts, duckboards, sandbags both sides, debris); 25k-40k kit instances total, mostly MultiMesh, 1-2k visible |
| Sandbags | 350-600 per 100 m of front trench (2-3 courses each side, with gaps); ~15k-30k bags in slice, ~1.5-3k visible |
| Duckboards | ~0.6-0.9 km of trench floor gets duckboards per km²; 2.4 m modules => 250-400 modules per km of trench, ~1,000-2,000 modules total |
| Wire | 3-5 belts x 2 sides along 1 km frontage = 6-10 km of belt; pickets every 2.8-3.2 m (~2,500-3,500 pickets), wire strands/coils as alpha cards/ribbons |
| Craters | 250-500 in 300 m x 100-150 m No Man's Land belt + 80-150 rear/support; 20-40 large mine craters |
| Ruins/buildings | 15-30 ruin shell structures per village/edge sector, 3-5 enterable cellars/dugouts/aid posts, 1-2 concrete strongpoints/pillboxes |
| Shattered wood | 150-300 stumps + 10-20 standing shattered trunks per 100 m x 100 m wood, plus fallen logs/branches and sparse foliage cards |
| Vegetation (rear areas only) | 2,000-5,000 grass/weed cards + 100-200 survivors, not 100k grass blades |
| Characters/AI | 7 co-op players max; <= 24 active AI/ambient actors within 60-80 m; LOD0 <= 12k tris, LOD1 <= 4k, LOD2 billboard/merged beyond 70 m; shadows only near |
| Hero kit mesh budget | LOD0 <= 1,500 tris for repeated modules (sandbag cluster <= 180, duckboard <= 140, revetment panel <= 400), <= 3,000-5,000 tris for unique ruin pieces, collision proxies 1-4 primitives per module |

---

## 6. Evidence, research and references

### 6.1 Local probe details (uncommitted, outside repo)

Location: `C:\Users\Andrew\AppData\Local\Temp\opencode\ww1_probe\` (`generator.py`, `terrain.gdshader`, `main.gd`, `data/`, `tex/`, `out/results.json`, `out/shot_*.png`). Not committed per instruction; no repo assets or runtime deps added.

- **Geometry**: analytic 128x96 m heightfield at a **0.2 m** grid (641x481 verts = 308,321, 614,400 tris) with a sinuous main fire trench (2.25 m deep, 0.42 m half-floor / 0.84 m floor width, 0.5 m fire step on enemy side, 0.55 m parapet, 0.42 m parados), a zigzag communication trench (2.0 m deep, 0.42 m half-floor), 30 analytic craters (R 0.9-5.4 m, depth 0.4-1.55 m, rim+ejecta, water level), 2,134 MultiMesh props generated in pure Python: 448 duckboard slats, 84 runners, 48 revetment posts, 308 revetment boards, 505 sandbags, 104 wire pickets, 606 wire span segments, 8 stumps, 23 debris planks. Outer 512 m ring at 4 m grid (16,641 verts / 31,232 tris). Splat 640x480 RGBA8 (0.2 m/px) channels grass/mud/chalk/water; 256² tileable RGBA noise texture; 15 2K CC0 Poly Haven PBR maps (brown_mud_02, grass_ground, dirt_floor, rock_face, weathered_planks, hessian_380) + 2K CC0 Poly Haven HDRI `overcast_soil_puresky` (downloaded during spike; not committed).
- **Shader**: 4-layer splat PBR (albedo/ARM/normal), triplanar chalk/clay layer with world-space normal blending, height-free weight blending, noise-texture macro/micro variation, wet mud roughness/albedo response, low-roughness puddle blend (proved to have hard mask edges), ACES tonemap, overcast environment settings.
- **Iteration evidence**:
  - Pass 1 (sunny partly-cloudy HDRI, XZ-only normal maps, procedural fbm, uncompressed/no-mip 1K/2K textures): vertical streak normal stretching on walls, floating/dark boards, sky too blue, texture tiling shimmer, 20.51 ms base 1080p (`over_top`), 429 MB textures / 488 MB VRAM. Diagnosed: missing mipmaps/VRAM compression, XZ normal mapping on steep faces, sky mood wrong, too-heavy per-pixel fbm, bright sun.
  - Pass 2 (overcast HDRI, BC7/BC5 + mipmaps, triplanar walls + world-space normals, noise texture, darker wet palette): 7.81 ms base, 8.81 ms +SSAO Medium, 9.12 ms +volfog at 1080p; 5.76 ms in-trench; 234.9 MB textures / 310.1 MB VRAM; visual read improved to convincing WW1 overcast trench/crater/wire scene. Remaining visual defects listed in 5.1 are the de-risking backlog.
- **External CC0 assets used/validated**: Poly Haven API (`https://api.polyhaven.com/files/<id>`) works for direct CC0 2K JPG/HDR downloads; licenses CC0-1.0 (`https://polyhaven.com/license`). AmbientCG (`https://ambientcg.com`) CC0 assets available (not downloaded in this spike). Terrain3D v1.1.0 release metadata checked from GitHub API (supports Godot 4.5-4.8+, MIT, ~45.7 MB zip, released 2026-10-30/updated 2026-11-02).

### 6.2 Reference links

- WW1 trench anatomy/terms:
  - https://en.wikipedia.org/wiki/Trench_warfare (depth 2.5 m, fire step, parapet, parados, traverses, dugouts 2.5-5 m)
  - https://www.theworldwar.org/learn/about-wwi/trench-warfare (National WWI Museum and Memorial; trench life, duckboards, sandbags, no-man's-land context)
  - https://www.historyonthenet.com/ww1-trenches-what-is-a-trench (sumps/drainage)
  - https://historycrunch.com/main-parts-of-the-world-war-i-trenches/ (duckboard, fire step, parapet, fire bay, dugout, ladder)
  - https://www.beachesofnormandy.com/articles/Inside_the_WWI_Trenches_Warfare_Survival_and_the_Soldiers_Experience/?id=59d0070042 (fire trench 1-2 m wide, 2.5 m deep, fire step, parapet/parados, Flanders high water table/build-up parapets, periscopes, loopholes)
- Primary trench maps / reference collections (reference, not shipped):
  - McMaster University WWI Trench Maps & Aerial Photographs: https://library.mcmaster.ca/wwi-trench-maps-aerial-photographs
  - National Library of Scotland British WW1 Trench Maps 1915-1918: https://maps.nls.uk/ww1/trenches/
  - Library of Congress WWI maps (France): https://www.loc.gov/item/92680721/
  - UK National Archives military maps guide: https://www.nationalarchives.gov.uk/help-with-your-research/research-guides/military-maps-first-world-war/
- Public-domain/reference photography:
  - Public Domain Review, Landscapes of the Western Front 1914-1918: https://publicdomainreview.org/collection/landscapes-of-the-western-front-1914-1918 (public-domain photos, mood/terrain reference)
  - IWM Collections: https://www.iwm.org.uk/collections (check IWM licence before any reuse; many items are non-commercial)
- Asset/tech sources:
  - Poly Haven (CC0): https://polyhaven.com/ and API https://api.polyhaven.com/
  - ambientCG (CC0): https://ambientcg.com/
  - Terrain3D (MIT): https://github.com/TokisanGames/Terrain3D ; releases https://github.com/TokisanGames/Terrain3D/releases ; docs https://terrain3d.readthedocs.io/ ; performance tips (compress textures, mipmaps, texture count/VRAM, clipmap mesh LOD, `cast_shadows` off, lightweight shader, v1.2 region streaming planned) https://terrain3d.readthedocs.io/en/stable/docs/performance.html
  - Godot Engine (MIT): https://godotengine.org/license/ ; Blender (GPL, tool only): https://www.blender.org/

---

## 7. Recommended vertical-slice map plan

**Working title:** *Sector "Trois Tilleuls" — Western Front, autumn 1917* (fictional sector, historically grounded; do not claim a real battle replica).

**Footprint:** 1024 m x 1024 m playable (X lateral 0..1024, Z depth 0..1024), 3 lateral sectors/sectors sharing continuous Allied and German lines; outer backdrop ring to 1.8 km. Later expand to 2000 m x 1200 m by adding sectors.

### 7.1 Layout (depth axis Z)

| Z band (m) | Zone | Content |
|---|---|---|
| 0-170 | Allied rear/services | Dirt track/light railway spur, supply dump, field kitchen, aid post tent/Nissen hut, artillery gun pits behind earth berms, billets/ruined farm on far left, communication trench heads, casualty clearing post, motor pool wreck |
| 170-300 | Allied support/reserve line | Support trench line (zigzag, fire steps, duckboards, dugouts at 40-60 m intervals with corrugated roofs), machine-gun posts, mortar pits, reserve dugouts 3-5 m deep, wire on approaches, latrines, bomb stores |
| 300-430 | Allied front line | Fire bays + traverses every 5-7 m, sandbag parapets 2-3 courses, revetment (boards/corrugated/hurdles), duckboards over sump, fire-step boards, direct fire lanes; listening posts/saps into NML; strongpoints at lateral sector boundaries; wire belts 8-25 m ahead with gaps/lanes; start/insertion areas |
| 430-700 | No Man's Land (~270 m) | Churned crater belts (dense near front lines, 250-500 craters total, clusters of medium/large shell holes with water), flooded shell-hole pond/sump, sunken road/cart track and broken drainage ditch/canal, shattered orchard/wood skeleton, ruined farm/estaminet "Trois Tilleuls" on a low spur with cellar/dugout and brick/pale chalk rubble, abandoned sap and listening post, tangled wire/no-man's-land debris, bones/helmets/equipment scraps (tasteful silhouettes) |
| 700-830 | German front line | Deeper/stronger revetment (timber + corrugated + concrete sections), traverses/fire bays, MG bunker/pillbox at sector centre, dugouts with 3-4 m stair entries, thick wire belts + knife rests, minenwerfer pits, concrete observation post on reverse slope |
| 830-1024 | German support/rear | Support trench and communication lines zig-zagging back, ruined brick village edge/château or mill on right sector with cellar network (enterable), battery positions, aid post, small rail/tram tip, counterattack staging area/cover for extraction or defense objective |

**Relief character:** gentle rolling plateau (5-12 m variation across the map, not flat; 3-5 m ridge/spur under the farm and right-side ruined mill, 2-4 m sunken road/canal notch, crater depressions 0.5-1.8 m), no giant hills, no 30° decorative slopes; micro-relief from ruts, shell holes, banks, spoil mounds.

**Trench network (target):** two continuous front systems (~1 km each), 2-3 support trench runs (~600 m each), 8-12 communication trenches (60-150 m, zigzag/switchback for enfilade protection), 2-3 saps/listening posts (15-30 m into NML), 3-4 MG posts/strongpoints, 8-12 dugout entrances (2-5 m deep), latrines/aid posts, total 3-4 km of trench. Author cross-section profiles per segment; validate with 0.4 m capsule and `MAX_FLOOR_ANGLE_DEG=46` / `FLOOR_SNAP_LENGTH=0.35` rules; fire steps <= 0.34 m or add step-assist/stair modules.

**Landmarks / mission spaces:**
- **Landmark A — "Ferme des Trois Tilleuls" (centre-right of NML):** ruined brick/stone farmhouse + barn walls (2 wall-height ~2-4 m, collapsed roof timbers, cellar with steps and water), broken orchard stump grid, well, cart, low chalk rubble mound; primary objective/strongpoint and visual orientation point seen from both lines.
- **Landmark B — flooded crater basin / old mill pond (centre-left of NML):** large mine craters linked to a shelled drainage ditch/stream, duckboard causeway fragments, half-submerged cart/bridge wreck, reeds in rear water only; route choice/cover hazard and mood piece.
- **Landmark C — "Strongpoint Pillbox" (German front, right sector):** concrete MG bunker with embrasure/slab roof built into trench junction, timber revetment approach, wire belts and depth; attack objective.
- **Landmark D — ruined brick mill/château + cellar (German rear, right/left):** 2-3 story facade remnant, walled garden, cellar/dugout (enterable, 120-200 m² total interior), aid post/command post.
- **Landmark E — Allied aid post / dugout (rear of front line):** timber revetment stairs, corrugated roof, canvas, lantern light, supply crates; spawn/defense anchor and quiet contrast space.
- Micro landmarks: graves, crucifixes, abandoned listening post, spent shell dumps, crashed observation balloon/supply cart wreck (grounded, not over-the-top), shattered tree clusters, a lone surviving pollard willow at the flooded basin.

### 7.2 Mission spaces (solo/co-op co-op 1-7 players)

1. **"Trench Raid" (stealth/assault, dawn mist):** start Allied front line; cross NML via crater/ruin route avoiding flares/listening posts; raid German front dugout/strongpoint for prisoner/intel; fall back or hold to extraction. Showcases close trench interiors, duckboards, wire gaps, crater cover.
2. **"The Push" (assault, overcast dawn -> drizzle):** start Allied support line; scripted/simulated barrage lifts across NML; breach wire lanes and crater belt; take German front trench then the "Trois Tilleuls" ruin / pillbox; defend counterattack; extract. Showcases full depth axis, landmarks, density, trenches, sacrificial hero kit, weather.
3. **"Hold the Line" (defense, dusk/mud or misty dawn):** defend Allied front trench / aid post through waves from NML + German line; or a patrol/recon variant across NML to recover a downed observer/map. Showcases trench fighting, revetments, wire, illumination flares, dugout aid/revive.

### 7.3 Effort, risks and top de-risking next steps

**Effort:** ~10-14 weeks one artist + part-time engineer as in 4.4; first playable trench slice (1/4 of slice, 256 m frontage) ~3-4 weeks. Risks: art production time is the main cost; Blender is not installed yet; Terrain3D integration/CI untested; WW1-specific kit assets are not available as CC0-ready models (must author); 2 GB min-spec VRAM needs texture budget discipline; gameplay/NavMesh/cover AI must adapt to trenches (add pathfinding/corridor cover nodes along trench splines; current repo has no NavMesh); characters need a separate quality pass.

**Top de-risking next steps (in order):**
1. **Install Blender 4.x LTS** and run a 1-day Terrain3D v1.1.0 spike in a temp branch: import a 1 km 0.5 m heightmap, test 20/40/64/80 region VRAM, Forward+ 1080p frame time, headless `--headless` test/ENet behavior, Windows export with the GDExtension; decide Terrain3D vs in-house chunked clipmap. (Also prototype in-house 64 m chunk LOD with shared index patterns as fallback.)
2. **Build the offline map compiler + `TerrainField`**: numpy (dev-only) compiler for 0.5 m heightmap, trench spline carve, craters, splat/control maps, water levels, validation (capsule clearance, slopes, pads), binary/PNG outputs + parity fixtures. Measure 1 km² compile time and runtime streaming hitch.
3. **Port the probe material stack into `game/`**: new terrain shader (8-layer control, height blend, triplanar steep layers, noise texture macro, detail/POM, distance LOD) with 2K hero + 1K secondary CC0 sets + compressed/mipmapped import settings; add separate water mesh/depth-fade shader; verify probe numbers reproduce in the game project (target <= 8 ms terrain+shadows at 1080p, SSAO Medium + ~1 ms).
4. **Build the 100 m hero trench kit + 256 m x 256 m slice**: author duckboard, revetment, sandbag, wire/concentina, dugout and debris modules in Blender; wire spline→strip mesh→kit placement; screenshot/visual gate against reference; validate player movement/collision/cover and 60 fps with placeholder gameplay actors.
5. **Lock the vertical-slice layout** (section 7.1), compiler-generate the 1024 m² slice, author 3 missions on it, profile/soak; only then expand toward 2 km x 1.2 km and start character/weapon replacement (which remains a separate, large art dependency).

---

## 8. Honest gaps and open questions

- **No Blender installed on this machine**; kit/ruin/character authoring is estimated from general DCC experience, not measured here. That is the largest schedule risk.
- **Terrain3D was researched, not executed**: compatibility with Godot 4.8 is stated by its v1.1.0 release notes, but integration with this repo's headless test suite/export pipeline, actual 2 km VRAM/CPU streaming and custom shader control are unverified. The in-house clipmap path is not prototyped either.
- **Probe is one 12,288 m² patch**, not a 1-2 km streamed map; its frame times are short 150-frame local samples on an idle GTX 1070 Ti (windowed 1920x1080 on a 2560x1440 desktop), and one run showed transient 100+ ms spikes that did not reproduce. No long soak, no thermal testing, no min-spec GTX 1050/Iris Xe testing, no character/FX load in the probe.
- **Probe assets are placeholders**: sandbags are superellipsoid blobs, boards/wire are simple boxes/cylinders, no revetment/dugout/ruin kit was tested; the probe shader lacks height-blend, parallax/POM, terrain tessellation/displacement, separate water meshes with depth fade, decals and streaming. The probe validates direction and material/perf feasibility, not final visual quality.
- **No full-scale slice authored yet**: counts/budgets for a 1 km² slice are engineering estimates derived from probe density and target frame budgets, not measured final-asset numbers.
- **DEM/map data licence**: real DEMs (SRTM/Copernicus) have their own attribution/redistribution terms; if used, record them explicitly. Trench-map/photo references must not be shipped as textures without licence clearance (IWM images are not blanket CC0).
- **Gameplay dependencies**: trench interiors require NavMesh/corridor cover/squad pathing updates (repo has no NavMesh yet); the existing 0.4 m capsule and 0.35 m floor snap constrain fire-step height/width; entering/exiting trenches needs step-assist, ramps or jump-friendly geometry validated in tests.
- **Character/weapon art** is outside this spike; replacing the generated/primitive character visuals is a separate, comparably large task and the map will still not "look real" if characters remain stylised/procedural next to a high-quality terrain.
- **Multiplayer/replication, audio, UI, release flow** are unaffected by this terrain plan, but the old `mission.gd` world builder is deeply entangled with gameplay/scene code; extracting gameplay from world building should be planned as a careful refactor, not a big-bang rewrite.
