# Gate 1 WW1 Terrain / Trench-Bay Look-Dev Lab

**Status:** Terrain stream foundation implemented and measured (2026-12-27, branch
`lookdev/terrain-lab`). This is **not** a passed Gate 1: it delivers the compiled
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
| `terrain_patch_128m.height16.bin` | 257 × 257 little-endian uint16 heightfield, 0.5 m cells (132 KB; 16-bit range -4..+6 m; actual -0.70..+3.59 m) |
| `terrain_patch_128m.meta.json` | bounds, trench design + grid-sampled metrics, crater/water bodies, triangle counts, splat statistics |
| `terrain_patch_128m.splat_hero.bin` | 512² RGBA8 (0.25 m/px): mud, chalk/clay, broken earth, wetness (residual grass = remainder) |
| `terrain_patch_128m.splat_extra.bin` | 512² RGBA8: scorched, gravel/ballast, brick/plaster rubble, ochre clay subsoil |
| `terrain_patch_128m.noise.bin` | 256² RGBA8 tileable noise LUT (42 m macro tile, 4 independent frequencies; no fragment fbm) |
| `terrain_patch_128m.mesh.bin` | heightfield render mesh, 129,318 tris (hole cut under the corridor strip) with normals + baked vertex AO |
| `terrain_patch_128m.strip.bin` | 0.25 m corridor strip mesh along both trenches (9,348 tris), non-uniform blend into the terrain mesh boundary |
| `terrain_patch_128m.shadow.bin` | 1 m reduced-LOD terrain shadow proxy (32,260 tris; corridor excluded, strip casts there) |
| `terrain_patch_128m.apron.bin` | coarse 8 m distant apron ring out to ±192 m so the patch has no square horizon (4,096 tris) |
| `terrain_patch_128m.water.bin` | separate shallow water mesh for 3 trench sumps + 14 flooded craters (3,766 tris, ~117.7 m²) |
| `terrain_patch_128m.fixtures.json` | quantized height + bilinear parity fixtures |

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
(parapet crest 0.33 m as sampled on the coarse grid; the 0.25 m strip carries
the crisp visual profile). Craters: 20 authored larger craters (up to 4.2 m
radius) + 86 deterministic small shell holes, denser in No Man's Land; a
flooded crater basin sits centrally in NML; 3 sump pools and 14 crater pools
carry water levels. Splat stats (mean weights): mud 0.231, chalk 0.065,
broken earth 0.554, residual grass 0.150, wetness 0.341; secondary occupancy
is sparse (scorched 0.030, gravel 0.009, rubble 0.002, subsoil 0.031).

### 1.3 Terrain material (`game/shaders/ww1/terrain_ww1.gdshader`)

- Opaque single material: `blend_mix, depth_draw_opaque` (no alpha/discard);
  terrain, strip and apron share one `ShaderMaterial`; water is a separate mesh
  and material (`game/shaders/ww1/water_puddle.gdshader`).
- **8 material layers**: 4 hero (wet mud Poly Haven `brown_mud_03`, chalk/clay
  limestone ambientCG `Rock023`, broken earth ambientCG `Ground048`, residual
  grass Poly Haven `grass_path_2`) + 4 secondary 1K (scorched `burned_ground_01`,
  gravel/ballast `stony_dirt_path`, rubble `rubble`, clay subsoil
  `excavated_soil_wall`).
- **Exactly 8 texture fetches per fragment** (`texture()`/`textureGrad()` sites
  counted by `verify_terrain.py`): 2 control maps + 1 noise LUT + 2 hero albedo
  + 2 hero normal/height/AO + 1 secondary albedo. No procedural fbm/hash noise
  anywhere in the shader.
- Hero layers are packed in two 2048² 2×2 atlases (albedo RGB sRGB + roughness
  alpha; normal RG OpenGL XY + height B + AO A) with 16 px wrapped gutters.
  Top-2 hero layers are selected per pixel, **height-blended** from texture
  height (`B`) with a sharpness-controlled transition; their normals are blended
  in world space. Secondary layers use a 2048² 2×2 1K atlas (albedo with baked
  AO + roughness alpha), top-1 dominant layer blended by total secondary weight.
- **Steep faces** (`1 - normal.y` smoothstep 0.10→0.32) switch hero and
  secondary UVs from world-XZ to a slope-projected vertical plane (XY when
  |nz| ≥ |nx|, else ZY), with analytic chalk/clay strata bands driven by world
  height and noise LUT values. This is a documented simplification vs full
  3-tap triplanar (see §7).
- **Macro variation** comes from one sample of the committed RGBA noise LUT at
  42 m tiling (value tint, cool/warm tint, micro breakup, wet variance).
- **Wetness**: splat alpha darkens damp ground and reduces roughness; sumps and
  flooded crater rims become glossy (0.17 roughness floor) while the separate
  water mesh renders the pooled water with depth-faded shorelines. `textureGrad`
  uses unwrapped tiled-UV gradients to avoid mip seams at `fract()` wraps.

### 1.4 Assets, provenance and size

- Raw Poly Haven / ambientCG downloads are cached outside the repo (not
  committed). `tools/ww1_art/terrain_sources.json` pins each asset, source page,
  resolution and art-direction pack grading (per-layer tint / desaturation);
  `tools/ww1_art/fetch_terrain_textures.py` downloads, writes SHA-256 records
  and runs the Godot atlas packer (`tools/ww1_art/pack_terrain_atlases.gd`);
  `game/assets/ww1/terrain/manifest.json` + `PROVENANCE.md` list every source
  URL, author, licence (all **CC0-1.0**), fetched file hash and output hash.
- Atlas PNGs are 10.4–11.6 MB each (~33 MB), sky HDR 4.6 MB, compiled terrain
  binaries ~6.4 MB → **43.2 MB** total terrain directory (self-imposed cap
  80 MB in the verifier). Runtime memory: 3 BPTC atlases ≈ 17 MB + splat/noise
  ≈ 3.5 MB + sky; total process video memory measured **231.3 MB** (includes
  render targets, shadow atlas, fog/glow buffers) — far under the 1.5 GB budget.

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

| Station (1920×1080) | avg ms | median | p95 | p99 | max | avg fps | draws avg/max | primitives avg | objects |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `over_top` | **6.57** | 6.53 | **7.22** | 7.80 | 10.32 | 152.1 | 8 / 8 | 229,744 | 8 |
| `trench_level` | **5.08** | 5.10 | **5.79** | 6.24 | 6.67 | 197.0 | 8 / 8 | 229,744 | 8 |
| `approach` | **5.22** | 5.23 | **6.09** | 6.28 | 6.34 | 191.4 | 8 / 8 | 229,744 | 8 |
| `no_mans_land` | **5.30** | 5.29 | **5.86** | 6.02 | 6.11 | 188.8 | 7 / 7 | 220,396 | 7 |

Memory (constant across stations): video 231.3 MB, texture 165.9 MB, buffer
30.4 MB.

`over_top` ablations (same 150-frame probe):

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
| Terrain + terrain shadows GPU | ≤7.5 ms | whole lab 5.08–6.57 ms avg / 5.79–7.22 ms p95 (includes sky, fog, glow, water); ablation deltas at `over_top`: terrain+proxy+apron −2.75 ms, sun shadows −0.73 ms (sum ≈3.5 ms) | within budget (lab-only, no props/chars/FX) |
| GPU typical total | ≤13.5 ms | 5.08–6.57 ms avg | within budget |
| Frame avg / p95 / p99 | ≤16.67 / ≤18.5 / ≤33 ms | 5.08–6.57 / 5.79–7.22 / 6.02–7.80 ms | within budget |
| Draw calls main / total | ≤200 / ≤800 avg, ≤1,100 peak | 8 total (7 at NML) | within budget |
| Primitives avg/peak | ≤1.5M / ≤2.2M | 220k–230k | within budget |
| Shadow triangles | ≤250k | 83,216 est. (proxy 32,260 + strip 9,348 × 2 splits) | within budget |
| Terrain triangles | 80–150k typical, ≤300k hard | 129,318 (mesh) / 142,762 incl. strip + apron | within typical |
| Terrain shader samples | ≤8 | 8 fetches, 6 sampler uniforms | pass (hardware counters not available; verified by call-site count + probe ms) |
| Fragment fbm | banned | none (only analytic sin strata, noise-texture LUT) | pass |
| Transparent ground overlays | 0 | 0; terrain opaque single material; water separate mesh | pass |
| Material layers | 8–10 (4 hero 2K + 4–6 secondary 1K) | 8 layers; sources 2K/1K; atlases 2048 with 1024 cells (see gaps) | partial (atlas cells 1K) |
| Runtime textures | ≤2K | 2048 atlases, 512 splats, 256 noise, 2K sky | pass |
| Terrain texture VRAM | ≤160 MB | ~17 MB BPTC atlases + ~3.5 MB control/LUT; process texture mem 165.9 MB incl. render targets/sky/engine | within budget |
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

## 6. Self-critique (honest gaps / ugliest parts)

1. **No trench kit yet.** Walls are raw stratified rock/clay with strata bands;
   there are no duckboards, revetment boards/corrugated iron, sandbag parapets,
   wire, fire-step boards, dugouts, debris or flooded sump boards. The
   `trench_level` view therefore reads more like a natural chalk/rock cutting
   than an occupied WW1 trench until the kit stream lands. The terrain exposes
   flat pads, `d` profiles and water bodies but no kit-attachment metadata yet.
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
4. **Steep-wall mapping is slope-projected, not full 3-tap triplanar.** Each
   layer samples one vertical plane (XY or ZY chosen by normal) instead of
   blending both planes; a 45° wall gets a mild stretch and there is no XZ/Cap
   blend. The header comment and this report call this out; the 8-fetch budget
   was prioritised.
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
   not visible at the four shipping station screenshots at 1600×900/1080p but
   should be rechecked after kit/decal integration and with TAA/ultra presets.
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
