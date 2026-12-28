# Gate 1 WW1 Terrain / Trench-Bay Look-Dev Lab

**Status:** Terrain stream foundation implemented and measured (2026-12-27, branch
`lookdev/terrain-lab`). **Terrain polish pass** on branch
`lookdev/terrain-polish` (based on `lookdev/integrated-bay` @ `784a870`,
2026-12-27) then fixed the foreground chevron streak defect, rock-cliff/streaky
steep walls, close-up mud detail/wetness, flat far horizon, and terrain/strip/
apron seams; see §5b. This is **not** a passed Gate 1: it delivers the compiled
terrain/trench-bay data pipeline, the opaque 8-layer terrain shader, overcast
lighting/fog, a deterministic Forward+ look-dev scene with fixed camera stations
and reference-GPU measurements. Characters, weapons, trench kit (sandbags,
duckboards, revetment, wire), silhouettes and blind review remain with the other
Gate 1 streams. No WW2 runtime/UI/mission code was modified.

## 1. What was built

### 1.1 Look-dev scene (`lookdev/`)

- `lookdev/trench_bay_lab.tscn` + `lookdev/trench_bay_lab.gd` run inside the real
  project (`project.godot`, Godot 4.8 Forward+). Everything is built from the
  committed binary data at startup (no runtime procedural world generation).
- Fixed stations (deterministic camera position/FOV/targets, see script):
  - `over_top` — elevated rear three-quarter view over the zigzag fire-bay line
    and No Man's Land crater field.
  - `trench_level` — eye height (1.62 m above the floor) inside bay 2 looking
    down the fire bay towards the traverse; fire step on the right.
  - `approach` — ground-level approach along the communication trench towards
    the main line (rear/support side).
  - `no_mans_land` — standing on the parapet side looking across the crater
    field and a flooded shell crater.
- Modes after `--`: `--shot=<png>` (one deterministic frame, `quit(0)`),
  `--bench=<json>` (24 warm-up + 150 measured frames, vsync off, `quit(0)`),
  `--width/--height`, `--station`, `--ablate=shadows,volfog,glow,fog,water,strip,terrain`
  for cost attribution, `--cam=x,y,z,tx,ty,tz --fov=` debug override. With no
  arguments it opens interactively: keys `1`-`4` switch stations, `Esc` quits.
- Rendering setup: Forward+, 2048 px sun shadow atlas, 2 splits, 90 m max
  distance, soft-shadow filter quality 2 (overrides the project 4096 default
  through `RenderingServer` without editing `project.godot`), SSAO/SSR/SSIL/
  SDFGI off, glow restrained, depth/height fog + subtle volumetric fog (64³,
  temporal reprojection), ACES tonemap, exposure 0.88, contrast 1.15,
  saturation 0.90. Muted low sun (energy 1.58, angular width 5.5°) + shadowless
  cool sky fill (0.14). Sky/ambient/reflections come from the CC0 Poly Haven
  `overcast_soil_puresky` 2K HDRI (existing `overcast_sky.gdshader` fallback if
  the HDR was not imported). No canvas post-process overlay is used.
- Runtime texture handling: atlas PNGs and raw binary maps are loaded at runtime
  (`Image` → mipmaps → BPTC/BC7 compression → `ImageTexture`), so the lab does
  not depend on committed `.import` sidecars (they are gitignored). The `.hdr`
  sky needs one Godot import pass per checkout (see commands).

### 1.2 Compiled terrain data (`game/assets/ww1/terrain/`)

Pure-Python stdlib generator `tools/ww1_art/build_terrain.py` (seed 1916)
compiles a 128 × 128 m patch:

| File | Contents |
|---|---|
| `terrain_patch_128m.height16.bin` | 257 × 257 little-endian uint16 heightfield, 0.5 m cells (132 KB; 16-bit range -4..+6 m; actual -0.70..+3.59 m). Polish pass adds irregular eroded crater rims/gullies and clod/ledge noise on trench walls; range unchanged. |
| `terrain_patch_128m.meta.json` | bounds, trench design + grid-sampled metrics, crater/water bodies, triangle counts, splat statistics |
| `terrain_patch_128m.splat_hero.bin` | 512² RGBA8 (0.25 m/px): mud, clay/chalk wall, broken earth, wetness (residual stubble = remainder) |
| `terrain_patch_128m.splat_extra.bin` | 512² RGBA8: scorched, gravel/ballast, brick/plaster rubble, ochre clay subsoil |
| `terrain_patch_128m.noise.bin` | 512² RGBA8 (1.0 MB) tileable **detail LUT**: RG detail normal XY, B micro breakup, A wet/roughness mask (sampled at 0.46 tiles/m ≈ 2.17 m; no fragment fbm) |
| `terrain_patch_128m.mesh.bin` | heightfield render mesh, 129,318 tris (hole cut under the corridor strip) with normals + baked vertex AO |
| `terrain_patch_128m.strip.bin` | 0.25 m corridor strip mesh along both trenches (9,348 tris), non-uniform blend into the terrain mesh boundary; boundary normals blend to the terrain heightfield normals and the lift tapers to 1.5 mm (no lip/halo) |
| `terrain_patch_128m.shadow.bin` | 1 m reduced-LOD terrain shadow proxy (32,260 tris; corridor excluded, strip casts there) |
| `terrain_patch_128m.apron.bin` | coarse 8 m distant apron ring out to ±192 m (4,216 tris); keeps an 8 m cell ring tucked 0.45 m under the terrain patch boundary so the coarse edge can never open a sky sliver, then blends to rolling far terrain |
| `terrain_patch_128m.water.bin` | separate shallow water mesh for 3 trench sumps + 17 flooded craters/shell pools (3,952 tris, ~123.5 m²) |
| `terrain_patch_128m.fixtures.json` | quantized height + bilinear parity fixtures (regenerated for the new heightfield) |

Trench grammar (`SEGMENTS`, 14 segments, 47.7 m centreline): a crenellated
front line of 5.1 m fire bays, 2.9 m dog-leg traverses and 1.1 m rear steps
(traverse interval ≈6.9 m, 27.5 m frontage) joined by a 3-segment communication
trench from the rear. Cross-section (design): bay depth 2.30 m, floor 1.28 m,
fire step 0.33 m high × 0.48 m wide; parapet 0.50 m above ground × 1.25 m;
parados 0.28 m × 1.0 m; communication trench 2.15 m deep × 1.04 m floor with
0.22 m berms. Edges are wobbled by low-frequency noise; walls and spoil carry
clod noise; floor stays clean apart from 3 sump pools (0.20 m deep, water
0.13 m). The 0.5 m grid-sampled cross-section was checked at bay 2:
depth 2.30 m, flat floor span 1.25 m, fire-step tread rise 0.331 m
(parapet crest 0.365 m as sampled on the coarse grid; the 0.25 m strip carries
the crisp visual profile). Craters: 20 authored larger craters (up to 4.2 m
radius) + 86 deterministic small shell holes, denser in No Man's Land, with
irregular 11-harmonic radial shapes and erosion notches/gullies on rims and
aprons; a flooded crater basin sits centrally in NML; 3 sump pools and 17
crater/shell pools carry water levels. Splat stats after the polish pass (mean
weights): mud 0.259, clay 0.052, broken earth 0.539, residual stubble 0.149,
wetness 0.360; secondary occupancy is sparse (scorched 0.029, gravel 0.012,
rubble 0.002, subsoil 0.022).

### 1.3 Terrain material (`game/shaders/ww1/terrain_ww1.gdshader`)

- Opaque single material: `blend_mix, depth_draw_opaque` (no alpha/discard);
  terrain, strip and apron share one `ShaderMaterial`; water is a separate mesh
  and material (`game/shaders/ww1/water_puddle.gdshader`).
- **8 material layers**: 4 hero (wet mud Poly Haven `brown_mud_03`, churned clay
  wall Poly Haven `excavated_soil_wall` 2K — replaced pale limestone `Rock023`
  in the polish pass — broken earth ambientCG `Ground048`, residual dry
  grass/stubble Poly Haven `grass_path_2`) + 4 secondary 1K (scorched
  `burned_ground_01`, gravel/ballast `stony_dirt_path`, rubble `rubble`, clay
  subsoil `excavated_soil_wall`).
- **Exactly 8 texture fetches per fragment** (`texture()`/`textureGrad()` sites
  counted by `verify_terrain.py`): 2 control maps + 1 detail LUT + 2 hero albedo
  + 2 hero normal/height/AO + 1 secondary albedo. No procedural fbm/hash noise
  anywhere in the shader.
- Hero layers are packed in two 2048² 2×2 atlases (albedo RGB sRGB + roughness
  alpha; normal RG OpenGL XY + height B + AO A) with 16 px wrapped gutters.
  Top-2 hero layers are selected per pixel, **height-blended** from texture
  height (`B`) with a sharpness-controlled transition; their normals are blended
  in world space. Secondary layers use a 2048² 2×2 1K atlas (albedo with baked
  AO + roughness alpha), top-1 dominant layer blended by total secondary weight.
- **Projection (polish fix):** every fragment picks **one** planar chart with a
  hard switch (`steep = step(steep_end, 1 - normal.y)`, threshold ≈50° slope;
  world-XZ on ground, vertical XY when `|nz| >= |nx|` else ZY on steep walls).
  UVs are never blended between charts per pixel — that non-injective blend was
  the cause of the contour/chevron/wood-grain streak defect. `textureGrad`
  gradients are built from the selected chart's unwrapped UVs so mip selection
  stays smooth through `fract()` wraps and no texture is vertically stretched on
  trench walls.
- **Detail LUT (polish):** the single `noise_lut` fetch is a 512² tileable map
  (RG detail normal, B micro albedo/crack breakup, A wet/rough mask) sampled on
  the same projected coordinates at 0.46 tiles/m. It adds close-up clod normal
  and micro breakup without extra fetches/textures, attenuated on steep walls
  and with distance. Low-frequency colour drift uses subtle analytic sin/cos
  terms (no fbm); strata bands on walls are analytic + detail-broken, with a
  light dry band and dark damp stain overlay.
- **Wetness:** splat alpha darkens damp ground and reduces roughness; crater
  bowls/shell holes and water-adjacent rims get sheen/puddle gloss; trench walls
  keep varied dampness with a roughness floor (0.36) and no mirror puddles. The
  separate water mesh renders pooled water with depth-faded shorelines and
  fades its specular/reflection beyond 32–78 m so distant pools no longer show
  as bright dashes at the horizon.
- **Far horizon (polish):** beyond the 128 m patch the shader mixes to generic
  far fields and then blends albedo/normal/AO toward a neutral overcast haze
  tone with apron distance and view distance (68–180 m), softening the horizon
  silhouette without extra passes.
- **Seams (polish):** the corridor strip boundary blends its normals to the
  terrain heightfield normals and tapers its lift to 1.5 mm (no 6 mm lip
  highlight); the apron keeps an 8 m ring tucked 0.45 m under the terrain patch
  so coarse-vs-fine boundary mismatches can never expose sky slivers.

### 1.4 Assets, provenance and size

- Raw Poly Haven / ambientCG downloads are cached outside the repo (not
  committed). `tools/ww1_art/terrain_sources.json` pins each asset, source page,
  resolution and art-direction pack grading (per-layer tint / desaturation);
  `tools/ww1_art/fetch_terrain_textures.py` downloads, writes SHA-256 records
  and runs the Godot atlas packer (`tools/ww1_art/pack_terrain_atlases.gd`);
  `game/assets/ww1/terrain/manifest.json` + `PROVENANCE.md` list every source
  URL, author, licence (all **CC0-1.0**), fetched file hash and output hash.
  The polish pass replaced hero layer 1 `Rock023` (ambientCG limestone) with
  Poly Haven `excavated_soil_wall` 2K (Amal Kumar, CC0-1.0, albedo/normal/ARM/
  height) and re-fetched/repacked all atlases with `fetch_terrain_textures.py`.
- Atlas PNGs are 10.1–11.6 MB each (~32 MB), sky HDR 4.6 MB, compiled terrain
  binaries ~6.6 MB → **43.6 MB** total terrain directory (self-imposed cap
  80 MB in the verifier). Runtime memory: 3 BPTC atlases ≈ 17 MB + splats ≈
  4 MB + 512² detail LUT ≈ 1 MB + sky; terrain-lab process video memory is
  **232.3 MB** (texture 166.9 MB) and integrated-bay video memory is 571.8 MB
  (texture 498.2 MB), far under the 1.5 GB budget.

## 2. Commands (regenerate, open, render, benchmark, verify)

Godot 4.8 console: `C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe`
(use your own path or `$GODOT_BIN`). Run from the worktree root.

```bash
# 1) Fetch CC0 sources into a temp cache, pack atlases, write manifest/PROVENANCE
python tools/ww1_art/fetch_terrain_textures.py \
  --cache C:/Users/Andrew/AppData/Local/Temp/opencode/ww1_tex_src \
  --godot C:/Users/Andrew/Documents/Godot_v4.8-stable_win64_console.exe
#    (offline re-pack/manifest from an existing cache)
python tools/ww1_art/fetch_terrain_textures.py --offline \
  --cache C:/Users/Andrew/AppData/Local/Temp/opencode/ww1_tex_src \
  --godot C:/Users/Andrew/Documents/Godot_v4.8-stable_win64_console.exe

# 2) Compile terrain height/splat/water/meshes (deterministic, ~45-60 s, stdlib)
python tools/ww1_art/build_terrain.py
#    optional debug previews outside repo:
python tools/ww1_art/build_terrain.py --preview-dir <temp>/ww1_terrain_preview

# 3) Verify parity fixtures, trench metrics, shader budgets, provenance, determinism
python tools/ww1_art/verify_terrain.py            # includes byte-identical rebuild
python tools/ww1_art/verify_terrain.py --skip-rebuild

# 4) Import the HDRI once per checkout (no .import files are committed)
"$GODOT" --headless --path . --import --quit

# 5) Interactive lab (keys 1-4 stations, Esc quits)
"$GODOT" --path . res://lookdev/trench_bay_lab.tscn

# 6) Deterministic screenshots (outside repo)
"$GODOT" --path . res://lookdev/trench_bay_lab.tscn -- \
  --station=over_top --width=1600 --height=900 \
  --shot=C:/Users/Andrew/AppData/Local/Temp/opencode/lookdev-shots/terrain/final_over_top_1600x900.png
"$GODOT" --path . res://lookdev/trench_bay_lab.tscn -- \
  --station=over_top --width=1920 --height=1080 \
  --shot=C:/Users/Andrew/AppData/Local/Temp/opencode/lookdev-shots/terrain/final_over_top_1920x1080.png

# 7) Bounded performance probe (150 frames, vsync off, quits cleanly) + ablation
"$GODOT" --path . res://lookdev/trench_bay_lab.tscn -- \
  --station=over_top --width=1920 --height=1080 --frames=150 --warmup=24 \
  --bench=C:/Users/Andrew/AppData/Local/Temp/opencode/lookdev-shots/terrain/bench/over_top_1080p.json
#    add --ablate=shadows (or volfog, glow,fog, water, strip, terrain)
```

`python tools/dev.py verify` was also run after adding these files (static
checks pass).

## 3. Screenshots (kept outside the repo)

Directory: `C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\terrain\`

- `final_over_top_1600x900.png`, `final_over_top_1920x1080.png`
- `final_trench_level_1600x900.png`, `final_trench_level_1920x1080.png`
- `final_approach_1600x900.png`, `final_approach_1920x1080.png`
- `final_no_mans_land_1600x900.png`, `final_no_mans_land_1920x1080.png`
- **Polish pass (final):** `polished_<station>_{1600x900,1920x1080}.png` for
  all four stations (`over_top`, `trench_level`, `approach`, `no_mans_land`).
- **Polish-pass integrated bay renders (all 8 stations):**
  `C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\integrated\polish_terrain\1920x1080\`
  and `...\1600x900\` (`<station>_{1920x1080,1600x900}.png` plus
  `shots_{1920x1080,1600x900}.json`), with 150-frame bench JSONs in
  `...\polish_terrain\bench\` (`<station>_1920x1080.json`,
  `lab_<station>_1080p.json`).
- **Before renders** (baseline, unchanged): integrated
  `...\integrated\1920x1080\` and terrain lab `...\terrain\final_*`.
- Bench JSONs: `bench/<station>_1080p.json`, `bench/over_top_no_<ablation>.json`
- Iteration history `v1_*` … `v26_*` and debug/ablation renders remain in the
  same temp directory only; nothing under the repo.

## 4. Measurements vs standards

Reference machine: NVIDIA GTX 1070 Ti 8 GB, Windows, Godot 4.8 stable Forward+,
Vulkan 1.4.312, 1920×1080 windowed, vsync off, `Engine.max_fps = 0`, 24 warm-up
frames + 150 measured frames per station. Frame delta is measured between
`RenderingServer.frame_post_draw` signals, i.e. end-to-end present throughput
(no isolated GPU timestamp), same method as the rendering spike. Other agents'
CPU workloads may share the machine; treat absolute ms as ±10–20% drift.

**Baseline (terrain-lab branch) 1920×1080 bench:**

| Station (1920×1080) | avg ms | median | p95 | p99 | max | avg fps | draws avg/max | primitives avg | objects |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `over_top` | **6.57** | 6.53 | **7.22** | 7.80 | 10.32 | 152.1 | 8 / 8 | 229,744 | 8 |
| `trench_level` | **5.08** | 5.10 | **5.79** | 6.24 | 6.67 | 197.0 | 8 / 8 | 229,744 | 8 |
| `approach` | **5.22** | 5.23 | **6.09** | 6.28 | 6.34 | 191.4 | 8 / 8 | 229,744 | 8 |
| `no_mans_land` | **5.30** | 5.29 | **5.86** | 6.02 | 6.11 | 188.8 | 7 / 7 | 220,396 | 7 |

Baseline memory (constant across stations): video 231.3 MB, texture 165.9 MB,
buffer 30.4 MB.

**Polish-pass final 1920×1080 bench** (`...\polish_terrain\bench\lab_*.json`):

| Station (1920×1080) | avg ms | median | p95 | p99 | max | avg fps | draws avg/max | primitives avg | objects |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `over_top` | **6.99** | 6.91 | **7.98** | 8.13 | 11.67 | 143.0 | 8 / 8 | 230,050 | 8 |
| `trench_level` | **5.23** | 5.04 | **6.09** | 6.20 | 15.30 | 191.1 | 8 / 8 | 230,050 | 8 |
| `approach` | **5.13** | 4.93 | **5.96** | 6.29 | 10.56 | 194.8 | 8 / 8 | 230,050 | 8 |
| `no_mans_land` | **5.79** | 5.59 | **6.62** | 6.78 | 15.25 | 172.7 | 7 / 7 | 220,702 | 7 |

Polish-pass memory (constant across stations): video 232.3 MB (+1.0 MB for the
512² detail LUT), texture 166.9 MB, buffer 30.4 MB. The shared-machine noise
spikes in `max` (10–15 ms) are isolated frames, not p95/p99; averages stay in
the same 5.1–7.0 ms band as baseline.

Baseline `over_top` ablations (same 150-frame probe, kept for cost attribution):

| Ablation | avg ms | Δ avg | draws | primitives | note |
|---|---:|---:|---:|---:|---|
| full | 6.57 | — | 8 | 229,744 | terrain + proxy + strip + apron + water + shadows + fog + glow |
| `shadows` | 5.84 | −0.73 | 4 | 146,528 | sun shadow pass removed |
| `volfog` | 6.19 | −0.38 | 8 | 229,744 | volumetric fog off |
| `water` | 6.48 | −0.09 | 7 | 225,978 | separate water mesh hidden |
| `strip` | 5.98 | −0.59 | 5 | 201,700 | corridor strip + its shadow casting hidden |
| `terrain` | 3.82 | −2.75 | 4 | 31,810 | terrain + shadow proxy + apron hidden (strip/water/sky remain) |
| `glow,fog` | 5.68 | −0.89 | 8 | 229,744 | glow + depth/height/volumetric fog off |

Standards comparison (Gate 1 terrain stream):

| Budget | Standard | Measured / derived | Verdict |
|---|---|---|---|
| Terrain + terrain shadows GPU | ≤7.5 ms | whole lab 5.13–6.99 ms avg / 5.96–7.98 ms p95 (includes sky, fog, glow, water); baseline ablation deltas at `over_top`: terrain+proxy+apron −2.75 ms, sun shadows −0.73 ms (sum ≈3.5 ms) | within budget (lab-only, no props/chars/FX) |
| GPU typical total | ≤13.5 ms | 5.13–6.99 ms avg (terrain lab); integrated bay 4.30–8.61 ms avg (see §5b) | within budget |
| Frame avg / p95 / p99 | ≤16.67 / ≤18.5 / ≤33 ms | lab 5.13–6.99 / 5.96–7.98 / 6.20–8.13 ms; integrated 4.30–8.61 / 5.00–9.60 / 5.38–9.70 ms | within budget |
| Draw calls main / total | ≤200 / ≤800 avg, ≤1,100 peak | 8 total (7 at NML) lab; 44–390 integrated total | within budget (integrated main-pass split unmeasured) |
| Primitives avg/peak | ≤1.5M / ≤2.2M | lab 221k–230k; integrated 0.24M–1.39M | within budget |
| Shadow triangles | ≤250k | 83,216 est. (proxy 32,260 + strip 9,348 × 2 splits) | within budget |
| Terrain triangles | 80–150k typical, ≤300k hard | 129,318 (mesh) / 142,882 incl. strip + apron | within typical |
| Terrain shader samples | ≤8 | 8 fetches, 6 sampler uniforms | pass (hardware counters not available; verified by call-site count + probe ms) |
| Fragment fbm | banned | none (only analytic sin/cos macro + strata, tileable detail LUT) | pass |
| Transparent ground overlays | 0 | 0; terrain opaque single material; water separate mesh | pass |
| Material layers | 8–10 (4 hero 2K + 4–6 secondary 1K) | 8 layers; sources 2K/1K; atlases 2048 with 1024 cells (see gaps) | partial (atlas cells 1K) |
| Runtime textures | ≤2K | 2048 atlases, 512 splats, 512 detail LUT, 2K sky | pass |
| Terrain texture VRAM | ≤160 MB | ~17 MB BPTC atlases + ~4 MB control/LUT; process texture mem 166.9 MB lab / 498.2 MB integrated (incl. kit/character/weapon textures, render targets/sky/engine) | within budget |
| Shadows | 2048 atlas, 2 splits, 80–100 m, filter 2 | 2048, 2 splits, 90 m, quality 2 | pass |
| SSAO / SSR / SSIL / SDFGI | off default | all off | pass |
| Lighting | 1 sun + 1 fill, overcast HDRI, fog + subtle volfog, glow | 1 shadowed sun (1.58, 5.5° soft) + 1 shadowless fill (0.14), HDRI sky/ambient/reflection, depth+height fog, volumetric fog (0.0052), glow 0.20, no post canvas | pass |
| Scene nodes / objects | ≤2500 / ≤2500 | 8–9 rendered objects | pass |

## 5. Visual findings from the render/iterate loop (v1 → v26)

- v1–v2: inverted triangle winding hid the terrain from above; fixed to Godot
  clockwise front faces. Added the coarse distant apron to remove the square
  horizon and soft overcast palette.
- v3–v8: a mix-weight sign error sent the second sample's planar ZY projection
  onto walls, producing horizontal streaks (and the secondary layer was mapped
  planar across cliffs). Fixed blend polarity, height-blended top-2 layers,
  steep-face projection for hero + secondary, and swapped the chalk/clay source
  from a smooth pale clay (`Ground054`) to stratified limestone (`Rock023`)
  which reads far more like an excavated chalk/clay trench wall. Art-direction
  packing tints were added so residual grass and broken earth sit in a muted
  Somme palette rather than lush green or red soil.
- v9–v16: sawtooth triangles along trench rims had several causes and were fixed
  in sequence: (a) shaded wall/rim normal aliasing → strip normals now come from
  central differences of the strip height grid; (b) heightfield chords poking
  through strip edges → terrain hole under the corridor + exact
  terrain-triangle height blend at the strip boundary; (c) hard chalk boost on
  `steep` → material selection left to the baked splat with smooth projection.
- v17–v26: replaced a visible strip skirt/"fence" and tiny sky slivers at the
  communication-trench ramp head with an exact triangulation-matched blend into
  the terrain mesh and capsule corridor distance; removed mip-seam dashes by
  sampling atlases with explicit `textureGrad` gradients from unwrapped UVs;
  added a 1 m shadow proxy (terrain mesh no longer casts; strip does), keeping
  shadow triangles at ~83k.
- Final read: the four stations read as a grounded overcast Western Front
  terrain study — zigzag chalk/earth trench cut with parapet/parados, churned
  dark-brown No Man's Land with shell holes and grey flooded craters, muted
  overcast HDRI sky and soft low sun. The `trench_level` station reads as a
  chalk/limestone cutting with a dark wet floor and a subtle fire step; walls
  are still bare rock rather than revetted earth/sandbag/timber trench.

## 5b. Terrain polish pass (branch `lookdev/terrain-polish`, 2026-12-27)

Branch `lookdev/terrain-polish` (base `lookdev/integrated-bay` @ `784a870`)
targeted the defects called out by the integrated-bay review and re-ran the
terrain lab + integrated bay. No kit/character/weapon assets or integrated
scene composition changed; the only lookdev script edit is the terrain
detail-LUT load width 256→512 in `lookdev/integrated_bay/integrated_bay_lab.gd`
and `lookdev/trench_bay_lab.gd` (the regenerated LUT is 512²; minimal terrain
loading fix).

### Root cause of the foreground chevron/zigzag streaks

The baseline shader computed a smooth `steep = smoothstep(0.10, 0.32, 1 - n.y)`
and then blended **UV coordinates** from two unrelated charts per fragment:
`wuv = mix(world_pos.xz, wall_uv, steep)` while `wall_uv` hard-switched between
XY and ZY by `step(n.x², n.z²)`. Blending planar world charts in UV space is
non-injective: on any curved slope the two charts disagree, and because the
interpolated vertex normal varies per triangle, `steep` and the XY/ZY selector
fold the texture along contours and triangle diagonals — the wood-grain /
concentric chevrons in NML foreground and crater walls (and the smeared/banded
steep walls). A diagnostic with `steep = 0` removed every chevron (leaving only
vertical stretch), confirming projection blending rather than the heightfield
or splat maps as the cause. The "pale rock cliff" read was separate: hero slot 1
was ambientCG `Rock023` limestone, steep faces were weighted heavily to it
(`slope*0.54` chalk) and the analytic strata bands reinforced the rock-slab
look.

### Changes

1. **Projection:** one planar chart per fragment, hard switch at
   `steep_end = 0.34` (≈50° slope; XY when `|nz| >= |nx|`, else ZY), world-XZ
   on ground. No per-pixel UV blend anywhere; `textureGrad` gradients are taken
   from the selected chart's unwrapped UV so mip selection stays clean.
   Steep-wall normal/detail strength is attenuated and secondary smoothing is
   reduced so 2K hero detail survives on walls. Crater walls stay on XZ
   (slopes <≈45°) and therefore no longer fold or switch.
2. **Trench walls / steep faces:** hero layer 1 changed from `Rock023` to Poly
   Haven `excavated_soil_wall` 2K CC0 (albedo/normal/ARM/height; author Amal
   Kumar) packed with a darker damp-clay grade; `terrain_sources.json`,
   atlases, `manifest.json` and `PROVENANCE.md` regenerated via
   `fetch_terrain_textures.py`. Splat wall weights now favour wet mud + clay +
   broken earth at the foot and dry clay higher up, slope-chalk weighting was
   cut (~0.54→0.10) and crater chalk reduced; strata bands are broken up by the
   detail LUT with an added light dry band and dark damp vertical stain;
   wall roughness has a 0.36 floor and no mirror puddles. Geometry keeps modest
   clod noise and slightly stronger plan-view edge wobble (no vertical
   overhang/stair noise).
3. **Mud / craters / wetness:** `noise.bin` is now a 512² tileable detail LUT
   (RG detail normal XY, B micro albedo/crack breakup, A wet/roughness mask)
   sampled through the same single fetch at 0.46 tiles/m (~2.17 m tile) and
   faded with distance — close-up clod normal + breakup without additional
   fetches/textures. Hero tile scales were raised for finer mud/earth/stubble
   repeat; low-frequency color drift uses subtle analytic sin/cos terms.
   Wetness is varied per splat pixel (damp vs wet walls, wet bowls/near-water
   rims; 17 crater/shell pools plus 3 sumps), with puddle gloss on ground and
   wet-clay sheen on walls; the water shader fades reflection/roughness far
   away so distant pools no longer read as white horizon dashes. Crater height
   fields gain an 11-harmonic rim shape, angular rim-erosion amplitude and
   radial gullies; sparse rim gravel scatter and flattened dead-grass/stubble
   patches were added to splats.
4. **Far apron / horizon:** apron-to-patch transition uses the existing generic
   far-field weights plus a shader distance/apron haze blend toward a neutral
   overcast horizon tone (`haze_color`, 68–180 m and apron beyond 6 m), with
   normals/AO flattened with distance; no extra pass or fetch.
5. **Seams:** corridor strip boundary normals blend to the terrain heightfield
   normals and the strip lift tapers from ~30 mm inside to 1.5 mm at the rim
   (removed the 6 mm lip highlight that produced a pale edge on the overview
   foreground); the apron keeps an 8 m cell ring tucked 0.45 m under the
   terrain patch boundary, which seals the coarse/fine boundary pinholes
   (white sky slivers/dashes). The heightfield changed, so
   `terrain_patch_128m.fixtures.json` and meta were regenerated; the
   integrated bay samples ground/strip at runtime and props stay grounded.

### Before / after renders and validation

- **Before:** `...\lookdev-shots\integrated\1920x1080\{nml_combat,overview_bay,inside_trench_bay,over_the_top,duo_closeup}_1920x1080.png`
  and `...\lookdev-shots\terrain\final_*.png`.
- **After (integrated, all 8 stations at both resolutions):**
  `...\lookdev-shots\integrated\polish_terrain\1920x1080\` and
  `...\polish_terrain\1600x900\` (`<station>_{1920x1080,1600x900}.png` +
  `shots_*.json`); terrain-lab after renders:
  `...\lookdev-shots\terrain\polished_<station>_{1600x900,1920x1080}.png`.
  Inspected at 1080p and 900p: NML foreground and crater walls have no
  chevrons/banding; trench walls read as wet churned clay/earth with stones,
  strata breakup and damp stains rather than pale limestone slabs; foreground
  mud/stubble has close-up detail and wet patches; horizon fades smoothly into
  overcast haze; strip lip and apron boundary sky slivers are gone.
- `python tools/ww1_art/verify_terrain.py`: PASS, including byte-identical
  deterministic rebuild; 8 fetches / 6 samplers; 129,318 terrain tris; 9,348
  strip; 4,216 apron; 32,260 shadow proxy; 3,952 water; shadow est 83,216;
  terrain dir 43.6 MB.
- `python tools/dev.py verify`: PASS; `validate_trench_kit.py`,
  `validate_ww1_characters.py`, `validate_assets.py`: PASS.

**Polish integrated-bay bench (GTX 1070 Ti, 1920×1080, 24 warmup + 150
frames, MSAA 2x + FXAA, `...\polish_terrain\bench\<station>_1920x1080.json`):**

| Station | avg ms | median | p95 | p99 | max | avg fps | draws | primitives | objects |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `inside_trench_bay` | 6.01 | 5.97 | 6.83 | 7.02 | 7.59 | 166.5 | 390 | 1,393,699 | 551 |
| `over_the_top` | 5.23 | 5.10 | 6.09 | 6.63 | 9.11 | 191.4 | 278 | 986,437 | 333 |
| `nml_combat` | 5.28 | 5.23 | 6.09 | 6.28 | 6.33 | 189.4 | 332 | 1,233,576 | 448 |
| `duo_closeup` | 4.30 | 4.21 | 5.00 | 5.38 | 5.72 | 232.6 | 338 | 1,335,424 | 512 |
| `weapons_gear` | 6.09 | 6.04 | 6.92 | 7.05 | 7.13 | 164.1 | 321 | 1,373,939 | 446 |
| `first_person_trench` | 5.51 | 5.39 | 6.34 | 6.65 | 7.10 | 181.6 | 256 | 1,022,156 | 370 |
| `bay1_dugout` | 5.78 | 5.74 | 6.66 | 6.78 | 6.88 | 173.0 | 44 | 243,562 | 44 |
| `overview_bay` | 8.61 | 8.61 | 9.60 | 9.70 | 9.84 | 116.2 | 379 | 1,357,832 | 559 |

Constant memory: video 571.8 MB, texture 498.2 MB (+1.0 MB for the 512 LUT),
buffer 38.5 MB. Baseline was 4.46–8.64 ms avg; polish is 4.30–8.61 ms (within
noise). Terrain-lab polish numbers are in §4.

### Remaining gaps after polish

- Projection is still a single-chart hard switch, not 3-tap triplanar (fetch
  budget 8): a thin projection seam can appear along the ~50° shoulder line and
  where `|nx|≈|nz|` at diagonal wall corners; the trench kit hides much of it.
- The photogrammetry clay-wall normal is busy at extreme close range
  (`weapons_gear` right wall ~0.5 m); it reads as wet churned clay, not rock,
  but a bespoke lower-frequency wall normal would be cleaner in Gate 2.
- Wall geometry is still a 0.25 m strip grid heightfield: no true overhangs,
  roots or modelled rubble ledges (kit revetments/debris cover the hero bays).
- Secondary layers still have no normal map and top-1 selection; no POM or
  additional mud-detail atlas within the 8-fetch cap.
- Apron is still a coarse 8 m rolling ring; horizon softening relies on the
  shader haze + engine fog (no new volumetric/atmospheric pass).
- No runtime collision/parity work: fixtures/heightfield metadata are updated,
  but capsule/traversal tests against the new heightfield remain future work.

## 6. Self-critique (honest gaps / ugliest parts)

1. **No trench kit yet in this terrain lab scene.** (The integrated bay has
   the 89-instance kit stream; this lab is terrain-only.) Walls are raw
   clod/clay earth with strata breakup, damp stains and embedded-stone detail,
   not revetted earth/sandbag/timber trench surfaces; there are no duckboards,
   revetment boards/corrugated iron, sandbag parapets, fire-step boards or
   modelled debris here. The terrain exposes flat pads, `d` profiles and water
   bodies but no kit-attachment metadata yet.
2. **Hero atlas cells are 1024², not 2048².** To respect
   `runtime_texture_max_px = 2048` and the 8-fetch cap, each of the 4 hero
   sources (downloaded at 2K) was resized to a 992 px core in a 1024 px cell of
   a 2048² 2×2 atlas. `ww1_standards.json` says “4 hero 2K”; if interpreted as
   2K *per layer at runtime* this needs texture arrays or a larger atlas budget
   (and likely >8 fetches or non-2×2 atlas math).
3. **Secondary layers have no normal map and top-1 selection.** The single
   secondary fetch blends albedo+roughness (AO baked) for the dominant secondary
   cell by total secondary weight; overlapping secondary masks (e.g. scorch and
   clay subsoil) can show hard argmax edges, and gravel/rubble rely on albedo
   contrast rather than detail normals. Height blending is top-2 hero only.
4. **Steep-wall mapping is a single hard-switched slope chart, not full
   3-tap triplanar.** Polish replaced the non-injective UV blend with one
   planar chart per fragment (XZ ground, XY/ZY wall at a ≈50° hard switch), so
   walls are no longer stretched or chevron-folded; a thin projection seam can
   remain on the shoulder line and at `|nx|≈|nz|` diagonal corners, and there
   is no XZ/Cap blend. The 8-fetch budget was prioritised (documented in §5b).
5. **Corridor strip is a 0.25 m world grid, not a parametric profile strip.**
   Sharp fire-step/rim creases are rounded by S-curve walls so 0.25 m sampling
   stays clean; the 0.5 m heightfield alone smears the 0.33 m step over ~0.5 m
   (its tread rise measures 0.331 m but the riser becomes a ramp). Collision,
   0.4 m capsule, 0.35 m snap and 46° floor-angle validation are not wired yet;
   the lab is visual-only (no colliders), and the collision proxy plan still
   needs a heightfield + strip collider test.
6. **Palette is earth-dominated and sparse in vegetation.** Residual grass was
   deliberately cut to 15% sparse patches; there are almost no green fields and
   the rear apron is generic fogged earth/grass fallback weights, not
   art-directed rear billets/fields. Splat transitions were hand-authored
   procedurally; there is no authored painting layer or road/field network yet.
7. **Faint contour/mip rings in extreme top-down debug views.** With
   `textureGrad` the earlier hard seam lines are gone; at 16 m top-down debug
   zoom a few faint thin lighter rings remain near layer transitions. They are
   not visible at the four shipping station screenshots at 1600×900/1080p; the
   polish pass' single-chart projection removes the former chevron/streak
   defect, and faint rings should be rechecked after kit integration and with
   TAA/ultra presets.
8. **Textures/atlas storage is PNG (33 MB committed).** Runtime compresses to
   BPTC, but the repo stores uncompressed PNG atlases; lossless WebP would cut
   disk size further. Git LFS is not used. Total terrain folder is 43.2 MB.
9. **Sky import step.** The lab needs `godot --import` once for the `.hdr` sky
   (sidecars are gitignored). Without it the lab falls back to the pre-existing
   procedural overcast sky shader, which is licence-safe but lower fidelity.
10. **Perf probe scope.** Numbers are whole-lab frame times on a shared machine
    without props, characters, terrain collision or streaming; they show the
    terrain material/pipeline has ample headroom on the GTX 1070 Ti, not that
    full Gate 1 passes. No Godot GPU timer breakdown is available here, only
    ablation deltas from present throughput.

## 7. Terrain3D v1.1.0 vs in-house clipmap (paper evaluation, not integrated)

Not downloaded or tested in this branch (kept out of the repo to avoid a
GDExtension binary dependency). Summary of the trade-off for the Gate 1→slice
decision:

| Criterion | Terrain3D v1.1.0 (MIT) | In-house chunked clipmap (current direction) |
|---|---|---|
| GPU clipmap / LOD rings | mature, 7–10 LODs, GPU-driven | must build 64 m chunk rings + skirt/LOD stitching, ~1–2 weeks |
| Material control | texture arrays, displacement, wetness, colormap; default shader is heavier and must be rewritten to hit ≤8 samples/no fbm/2K cap | full control: current 8-fetch atlas shader already runs 5–7 ms/frame |
| Region streaming | not in 1.1 (all regions resident; 40–80 regions ≈ 100–250 MB VRAM at 2 km², tuneable) | chunk streaming/LRU fully under our control; required by standards |
| Collision | built-in heightmap collision helpers, island/region APIs | per-chunk `HeightMapShape3D` + strip collider, modest code |
| Packaging/deps | ~46 MB platform binaries (Win/Linux) shipped with game; GDExtension load under headless CI/dummy renderer must be validated; export presets | zero runtime dependencies, pure Python compiler + GDScript; headless CI trivially safe |
| Authoring | editor painting/brushes/splines; good iteration for artists | needs authored data/PNG pipeline or small editor tools (splat maps are already generated/edited procedurally) |
| Provenance/licence | MIT addon (allowed, but adds third-party source/binaries + version pin) | repo-authored code only |
| Risk | integration + shader rewrite + VRAM/streaming gaps in 1.1 | LOD seams/culling/clipmap engineering time |

**Recommendation:** stay in-house for Gate 1/slice: the shader/bake pipeline is
already meeting the 8-fetch and frame budgets, streaming is a hard requirement
not present in Terrain3D 1.1, and zero-binary CI/release keeps the `$0`
tooling. Re-evaluate Terrain3D only if the in-house clipmap LOD work exceeds
~2 engineer-weeks or an artist-facing terrain paint/spline editor becomes the
blocking need; in that case prototype it behind a feature flag with a custom
lightweight shader and measure headless CI + export builds first.

## 8. Remaining work for Gate 1 integration

- Trench kit stream: sandbag parapets, timber/corrugated revetment, duckboards
  over sumps, fire-step boards, ladders/dugout entrance, wire/concertina,
  shattered stump(s), debris/rubble modules placed on the terrain profiles and
  baked into the 30 m hero bay.
- Collision/parity: `TerrainField` bilinear sampling + strip collider, 0.4 m
  capsule traversal test, 46° slope/0.35 m snap checks; extend parity fixtures
  to the runtime sampler.
- Sector scale: generalize the compiler from this 128 m lab patch to the
  1024 m / 0.5 m sector (chunked height/splat/control tiles, 64 m clipmap LOD
  rings, async streaming) using `TerrainField`; keep the 8-fetch atlas material
  and 1 m shadow proxy policy.
- Art pass: more secondary layering (gravel track, rear field patches), authored
  splat painting, puddle/mud transitions, wet-rim darkening at shorelines,
  optional near-field detail (POM) evaluation, and resolve the 2K-per-layer
  atlas question if required.
- Gate 1 review shots: combine this terrain with characters (British/German
  silhouettes), SMLE/G98/Mills/wire/crater props, run blind 1080p review and
  update `docs/design/ww1_standards.json` / context docs only when Gate 1 is
  signed off. This report does **not** claim Gate 1 passed.
