# Gate 1 WW1 Juniper Trench 256 m Pocket World

**Status:** Compiled pocket world, runtime terrain sampler, deterministic kit
layout, async Godot loader and Forward+ look-dev lab implemented on
`ww1/pocket-world` (`0ac79cf`, base `main` `8772587`) and merged into
`ww1/pocket-merge` on `origin/main` `cc4c51b` together with `ww1/ui-theme`
(`b6b8eeb`, 2026-12-28, preserving the active WW1
content/contracts/identity/save-v3 pivot, Feel Lab audio/manipulation/drill
and WW1 UI re-theme). This is **pocket look-dev / runtime evidence only**; it
is **not** a passed Gate 1, not a mission scene and not a claim that the WW1
era pivot is complete. External blind/manual review, characters/weapons in the
pocket scene, mission/UI/era wiring and Gates 1-5 sign-off remain pending. The
pocket lives alongside the active WW1 catalogs and re-themed UI; the WW1
trench mission runtime (backed by this pocket) is now wired into the normal
local solo flow on `ww1/mission-flow`, while the legacy WW2 mission scene
remains only for the ENet LAN co-op path/legacy tests until WW1 co-op
replication lands. Pocket-merge verification (historical): `python tools/dev.py
verify` PASS, Python 1209 passed / 1 skipped, coverage 97.20%, GDScript 523
passed / 0 failed / 67 files, multiplayer harness 5/5, ENet lobby+mission
smokes PASS,
`python tools/ww1_art/verify_pocket.py` byte-identical rebuild PASS.

## 1. Scope and coordinate system

- Playable envelope: **256 m frontage x 320 m depth** inside the
  `ancre_trois_tilleuls` sector, `x` in `[-128, 128]`, `z` in `[-160, 160]`.
  Pocket local coordinates equal `sector_ancre_juniper.json` node positions
  (the sector's 1024 m depth band is centred on the same NML origin). The
  doc's nominal 256 m pocket is realised as a 256 m frontage envelope with
  32 m more depth per side so rear support lines, farm/mill ruins and the aid
  post sit inside the playable boundary.
- Sides: British/Commonwealth front line at `z = +90` facing `-Z` (player
  facing yaw 0 deg); German Empire front line at `z = -90` facing `+Z`
  (player facing yaw 180 deg).
- Symmetry: 180-degree rotation about `+Y` at the pocket origin:
  `(x, y, z) -> (-x, y, -z)`, yaw offset 180 deg. German geometry,
  wire belts, dugouts, strongpoints, aid posts and kit layers are exact
  mirrored copies (same section and module counts per side); only flood/crater
  scatter in No Man's Land is intentionally asymmetric and re-grounded.
- British landmarks (mirrored for German): ruined farm `(90, 1.5)`, farm cellar
  `(90, 1.5)` yaw 12 deg; ruined mill `(-104, -151)`, mill cellar
  `(-104, -151)` yaw -8 deg; flooded crater basin `(-70, -10)`; orchard
  `(80, -45)`; graveyard `(118, 20)`; lone shattered tree `(40, 96)`;
  pillbox strongpoint `(-60, -96)` / `(60, 96)`; aid post `(90, 150)`; sunken
  road on the `x ~ 0` axis; listening post in the sap head.

## 2. Compiled assets and files

Committed compiled data lives in `game/assets/ww1/pocket/`. The compiler is
pure Python stdlib (`tools/ww1_art/`): `pocket_field.py` (relief, network,
craters, heightfield, meshes, water, splats, `Field` sampler, fixtures),
`pocket_layout.py` (kit layout/anchors), `build_pocket.py` (CLI),
`verify_pocket.py` (validator). Seed `1916`.

| File | Contents |
|---|---|
| `pocket.height16.bin` | 513 x 641 little-endian uint16 heightfield, 0.5 m cells (range 1.951..9.652 m). Symmetric rolling plateau/spurs with No Man's Land slight lowering, sunken road notch, cellars, basin and sumps. |
| `pocket.splat_hero.bin` / `pocket.splat_extra.bin` | 512 x 640 RGBA8 baked control maps: mud, clay/chalk wall, broken earth, wetness; scorched earth, gravel/ballast, brick rubble, clay subsoil. |
| `pocket.terrain.bin` | `JPT1` 4 x 5 chunked (`64 m` chunks, 1.28 m cells) render mesh, 94,320 tris, normals + baked vertex AO; cells intersecting corridor cuts are removed. |
| `pocket.strip.bin` | `JTM1` corridor strip mesh, 109,418 tris: parametric rows along all 18 polylines (0.25 m lateral core + outer margin steps), angular fan rows at bends, 14 fine 0.25 m junction patches (9,076 base tris + 2,824 reversed steep wall backfaces so trench walls are visible from inside and above), and 2,606-tri analytic up-facing gap fill beneath the strip where terrain hole cells could otherwise expose sky. |
| `pocket.shadow.bin` | `JTM1` 4.0 m shadow-only terrain proxy, 9,700 tris (corridor excluded; strip casts). |
| `pocket.apron.bin` | `JTM1` coarse outer apron ring (16 m steps), 3,016 tris, blending the pocket edge into the distant horizon. |
| `pocket.water.bin` | `JTW1` separate water mesh, 7,838 tris / 504.4 m2: basin (247.5 m2), 20 largest flooded craters, 14 trench sumps. |
| `pocket.fixtures.json` | `janus-ww1-pocket-fixtures-v1`: 391 Python-sampled parity samples (lattice + anchors + extra points) for bilinear height, terrain triangle, strip triangle, ground preference and slope. |
| `pocket.meta.json` | Bounds, sides/symmetry, heightfield/render/strip/shadow/apron/water stats, trench design-vs-measured metrics, crater/road/cellar/sump/water bodies, landmarks, anchors, traversal anchors, budgets, kit summary. Timing-free so a clean rebuild is byte-identical. |
| `pocket_kit.json` | `janus-ww1-pocket-kit-v1`: 1,237 deterministic kit instances with transforms/basis, section counts, module counts, anchors, traversal anchors, wire gaps, crossing lanes, walk ranges. |

Budget evidence: terrain render total = 94,320 (terrain) + 109,418 (strip) +
3,016 (apron) = **206,754 tris** (<= 300,000 hard cap; body terrain <= 150,000
typical); shadow estimate `(9,700 + 109,418) * 2 = 238,236` tris
(<= 250,000); kit instances 1,237 (<= 8,000). The shared opaque 8-fetch terrain
shader is unchanged in fetch count (no fbm/discard/alpha) and remains within
the `<= 8` texture sample and `<= 13.5 ms` GPU budget envelope; see
`docs/design/ww1_standards.json`.

### 2.1 Deterministic rebuild

`build_pocket.py` is single-threaded deterministic stdlib Python. Committed
`pocket.meta.json` contains no timings (`timings`/build seconds are printed
only, in memory). `python tools/ww1_art/verify_pocket.py` (without
`--skip-rebuild`) rebuilds into a temporary directory from scratch and
compares every file byte-for-byte; the committed tree passes (about 70 s on the
local workstation). `build_pocket.py --hf-cache <path>` exists only as a
developer shortcut and is never used for the committed build.

## 3. Terrain and trench model

- **Relief:** base rolling plateau with symmetric spurs at `(+-90, 0)` and
  `(+-100, +-150)`, low-amplitude symmetric micro-relief, slightly lower No
  Man's Land, sunken road notch (1.8 m deep, 3.4 m floor, banks), farm/mill
  cellars (1.85 m deep, ramp lengths 3.6/3.8 m), flooded basin (water level
  4.257 m at basin center), trench sumps (0.45 m radius, 0.14 m depth) and
  164 craters (5 authored hero craters, 27 crater-lane craters across two
  lanes, 112 deterministic scatter/rear craters, 55 flooded). The two
  symmetric wire-gap craters at `(58, 60)` / `(-58, -60)` are authored exact
  mirrors with a clear crossing lane through the wire belts.
- **Trench network:** 18 polylines, 1,215.6 m centreline (609 m British +
  mirrored German): front lines (243.75 m each) with zig-zag fire bays,
  traverses, strongpoint bastions; support lines (183.57 m each); communication
  trenches (center rear/front, east, west); listening saps and sap heads; front
  dugout spur. Profiles: bay depth ~2.3 m, floor ~1.24 m, fire step 0.27 m
  design (max measured 0.30 m), parapet 0.5 m x 1.25 m, parados 0.28 m x
  1.0 m, comm depth ~2.15 m with 1.2 m floor, sap/strongpoint profiles.
- **Strip meshing:** per-polyline rows follow the corridor cut profile; quad
  ownership resolves overlap between corridors at junctions/connectors. A
  second pass emits 0.25 m junction patches around all 14 T-junctions and a
  final pass detects uncovered/back-facing cells in terrain hole cells and
  fills them with an analytic up-facing fallback sheet 15 mm below the hero
  strip. This closed all overview sky slivers at junctions/ramps while keeping
  the hero strip dominant up close.
- **Baked splat maps:** built from the same corridor/crater/road/water/depot
  model (mud 0.284, clay 0.083, earth 0.436, grass 0.197; wet 0.374) and
  consumed by the shared `terrain_ww1.gdshader` with the pocket's rectangular
  patch bounds (`patch_min (-128,-160)`, `patch_extent (256,320)`).
- **Shader extension:** `game/shaders/ww1/terrain_ww1.gdshader` adds
  `patch_min` / `patch_extent` / `patch_half_extent` vec2 uniforms (used by the
  existing 8-fetch UV/haze/weight code) and an optional `specular_scale`
  uniform defaulting to `1.0`; all original uniforms/defaults remain, so the
  128 m look-dev scenes are unaffected. The pocket sets `haze_start/end`
  140/430 m, `wetness_bias -0.05`, `specular_scale 0.42` to keep overcast
  earth readable and tame wet-clay glare at overview distance.

### 3.1 Trench metrics (measured)

From `pocket.meta.json` / `verify_pocket.py`:

| Metric | Measured | Target |
|---|---|---|
| Fire bays measured | 24 (12 per side) | — |
| Bay depth median (range) | 2.19 m (2.144..2.385) | 2.1-2.5 m |
| Bay floor width median (min) | 1.18 m (1.12) | 1.1-1.3 m |
| Fire-step height median / max | 0.291 m / 0.30 m | <= 0.34 m |
| Traverse spacing median (min..max) | 6.571 m (6.571..19.714) | 5-7 m typical |
| Communication trench depth / floor | 2.125 m / 1.20 m | 2.0-2.4 m / 1.0-1.35 m |
| Total centreline | 1,215.6 m | — |

Traverse spacing max 19.7 m occurs at the strongpoint/comm junctions where
long straight sections replace regular traverses; the median intervals are
6.571 m.

## 4. Runtime sampler and collision helper

`game/src/rules/ww1_terrain_field.gd` (`class_name WW1TerrainField`) mirrors
`pocket_field.Field` without engine physics dependency and is async-load safe:

- `load_from_dir()` / `configure(height_bytes, strip_bytes)` parse the 16-bit
  heightfield (513 x 641) and `JTM1` strip mesh into exact triangle buckets.
- `height_at()`: bilinear 0.5 m heightfield.
- `terrain_mesh_height()`: exact height on the 1.28 m chunked terrain
  triangulation (same diagonal split as the render mesh).
- `strip_height()`: exact maximum-height strip triangle at `(x, z)` (returns
  `NAN` off-strip).
- `ground_height()` / `ground_source()`: strip when present, else terrain mesh.
- `normal_at()` / `slope_deg()` / `floor_info()`: finite-difference normal,
  walkability at 46 deg, height/source.
- `capsule_standable()`: 0.4 m capsule ring, 0.35 m floor snap, 46 deg max
  floor angle.
- `build_chunk_heightmap(ix, iz)`: deterministic 65 x 65 float grid per 64 m
  chunk for optional `HeightMapShape3D` collision.
- Static mirror helpers: `mirror_point()`, `mirror_yaw_deg()`,
  `view_yaw_deg_for_side()`.

Parity: `pocket.fixtures.json` (391 samples) matches the GDScript runtime in
`tests/unit/ww1_terrain_field_test.gd` within 3e-3 m height/terrain, 4e-3 m
strip/ground and 0.08 deg slope (registry worst Python-vs-fixture deltas:
5e-6 m height/terrain/strip/ground, 0.0005 deg slope). Capsule/traversal
validation (`verify_pocket.py`): 44 anchors and 18 traversal anchors (12
ladders, 6 vaults) planned through `core.ww1_movement`; 2,410 walk-corridor
samples with zero slope/capsule failures; wire-gap crossing lane, sunken road
centerline, cellar ramps/floors all pass; kit clearance checks show zero
violations.

## 5. Deterministic kit placement and landmarks

`pocket_layout.py` places the existing 42-module trench kit (no new kit art)
deterministically on the compiled `Field`, using grounding/gating rules:

- **Total:** 1,237 instances, 581,862 LOD0 tris (modules from the committed
  kit manifest); 269,758 selected shadow tris; 40 of 42 module types used.
- **Side split:** 489 British + 489 German + 259 neutral. Every British
  instance has an exact 180-degree German twin: position `(-x, y, -z)`, basis
  columns negated per the `(x, z)` mirror, y re-grounded within 0.6 m on the
  neutral terrain (worst replay difference is small, < 0.6 m).
- **Sections (instances):** aid_post 36, communication 88, dugouts 8,
  flooded_basin 13, front_line 302, graveyard 14, lone_tree 8, nml_craters 90,
  orchard 30, pillbox 20, ruined_farm 31, ruined_mill 37, saps 50,
  strongpoint 32, sunken_road 16, support_line 230, wire_belts 232.
- **Trench dressing:** duckboards (regular/broken/sunk/stack), fire-step
  boards, timber/corrugated/broken/hurdle revetments, sandbag parapet/parados
  clusters, ladders, dugout portals, wire belts/pickets (with the exact 8.4 m
  cleared wire gaps at `(+-58, +-60)`), crates/barrels/petrol cans, craters rim
  debris and shatter trunks/stumps/logs.
- **Landmarks:** ruined farm and mill compounds with brick walls/corners/low
  walls/rubble, pillbox emplacement assembled from three embrasure modules with
  sandbags/wire/revet debris, basin causeway/wreckage + duckboards/debris,
  orchard stumps, graveyard markers/rubble, lone shattered tree, sunken road
  debris, aid post tent/duckboards/sandbags/supplies, listening sap head.
- **Grounding/gating:** flat/fit/gated placements keep bottom corners within
  the validated grounding envelope (worst float 0.335 m, worst bury -1.12 m);
  clearance checks keep all kit clear of the walk corridor at capsule radius
  0.4 m; wire debris and scattered crater dressing respect crossing lanes and
  the sunken road.
- **Anchors:** 44 named anchors (`trench_node`, `spawn_lane`, `dugout`,
  `landmark`, `cellar`, `wire_gap`) plus 18 traversal anchors (12 ladders, 6
  vaults) validated against `core.ww1_movement` constraints (0.4 m capsule,
  0.35 m snap, 46 deg floor, ladder height/clearance/gap).

## 6. Runtime loader and look-dev lab

- **`WW1PocketWorld`** (`game/src/ui/ww1_pocket_world.gd`, reusable `Node3D`):
  exposes `build_async(options)`, `progress(stage, fraction)`, `world_ready`,
  `ground_height(x, z)` and `load_stats`. Stages are yielded across frames
  (`process_frame`) and timed (`timings_ms`, max commit step, stage list):
  metadata/kit/manifest parse, `WW1TerrainField` load, shared terrain textures
  (hero/sec albedo/normal, noise LUT, splat maps), kit ORM palette (9 shared
  materials), terrain chunks + strip + shadow proxy + apron, water, kit
  MultiMeshes. Runtime texture loading defaults to uncompressed images
  (`compress_textures=false`); BPTC compression remains available via
  `--compress=1` but takes ~15 s for the kit palette on the reference machine,
  so it is not the default. VRAM use stays well inside budget (see perf).
- **Lighting/environment:** overcast 2K HDRI sky (`sky_overcast_soil_2k.hdr`),
  ACES tonemap exposure 0.88, contrast 1.15, saturation 0.90, restrained glow,
  depth/height fog + volumetric fog tuned for the 256x320 m pocket, low sun
  (energy 1.38, angular distance 5.5 deg, 2-split 90 m shadows), cool sky fill
  0.14, no SSAO/SSR/SSIL/SDFGI. Lighting is intentionally matched to the Gate 1
  look-dev bay palette while reducing haze washout at pocket scale.
- **Lab scene:** `lookdev/pocket_world/pocket_world_lab.tscn` +
  `pocket_world_lab.gd` run inside the real project (`project.godot`, Godot
  4.8 Forward+).
  - Modes after `--`: `--shot=<png>` (one station, quit 0), `--shots=<dir>`
    (all 7 stations at `--width/--height` + `shots_<W>x<H>.json`), `--bench=<json>`
    (24 warmup frames + 1.2 s monitor settle + 150 measured frames, vsync off,
    JSON metrics), `--station=<name>`, `--stations=a,b`, `--width/--height`,
    `--kit=0`, `--compress=1`, `--overlay=1`, `--cam=x,y,z,tx,ty,tz --fov=`.
  - 7 fixed stations: `allied_front_inside` (inside British front bay looking
    along duckboards/revetments/ladder), `allied_firestep_nml` (on the fire
    step over the parapet toward the wire gap/NML), `nml_crossing` (behind the
    wire-gap crater looking across NML toward German lines), `german_strongpoint`
    (NML approach framing German pillbox/bastion), `flooded_basin` (basin shore
    looking across water/sunken causeway), `aid_post_support` (rear aid post
    tent/supplies/duckboards), `overview` (elevated rear three-quarter view of
    the full 256x320 m trench network and landmarks).
  - Station positions/FOV are computed from runtime ground height (no
    hard-coded absolute heights); `--cam` override exists for debugging.

## 7. Validation, tests, renders and performance

### 7.1 Commands

```bash
python tools/ww1_art/build_pocket.py --out game/assets/ww1/pocket
python tools/ww1_art/verify_pocket.py              # static + full rebuild check
python tools/ww1_art/verify_pocket.py --skip-rebuild
python -m pytest game/tests/unit/tools/test_ww1_pocket.py
python tools/dev.py verify
python tools/dev.py test
python tools/dev.py coverage
GODOT_BIN="C:\\Users\\Andrew\\Documents\\Godot_v4.8-stable_win64_console.exe" python tools/dev.py godot-test
python game/tests/harness/test_multiplayer.py
# renders/bench (Godot 4.8 Forward+, reference GTX 1070 Ti):
Godot_v4.8-stable_win64_console.exe --path . res://lookdev/pocket_world/pocket_world_lab.tscn -- \
  --shots=<temp_dir> --width=1920 --height=1080
Godot_v4.8-stable_win64_console.exe --path . res://lookdev/pocket_world/pocket_world_lab.tscn -- \
  --station=<name> --frames=150 --warmup=24 --bench=<temp_json>
```

### 7.2 Verification results

`python tools/ww1_art/verify_pocket.py` PASS (including deterministic rebuild):
terrain 94,320 tris (20 chunks), strip 109,418, apron 3,016 -> render total
206,754 (<=300k); shadow estimate 238,236 (<=250k); water 7,838 tris; shader 8
fetches; measured trench metrics as above; fixtures worst delta 5e-6 m /
0.0005 deg; anchors 44, traversal 12 ladders + 6 vaults; kit 1,237 instances,
581,862 tris (shadow subset 269,758), 40 module types, 489/489/259 sides;
grounding worst float 0.335 m / bury -1.12 m; walk samples 2,410 with 0
clearance violations; crossing lane ok, road ok, cellars ok; deterministic
rebuild byte-identical.

Automated tests added:

- `game/tests/unit/tools/test_ww1_pocket.py`: static validator/budget gates,
  256x320 bounds + side symmetry + mirrored polylines + wire-gap mirrored
  craters + sunken road/cellars + mirror helpers, fixture parity for all 391
  samples, deterministic kit rebuild to exact committed JSON bytes, kit side
  symmetry (489/489 basis/position twins), strip coverage along walk ranges,
  anchors finite; env-gated (`JANUS_POCKET_REBUILD=1`) full byte-identical
  rebuild test (skipped in the normal fast suite).
- `tests/unit/ww1_terrain_field_test.gd`: fixture parity for height / terrain
  mesh / strip / ground / slope + ground source, normals/floor info/mirror
  helpers, capsule standability on trench floor anchors + 65 x 65 chunk
  heightmap + invalid-buffer errors, committed kit symmetry/grounding metadata,
  world/lab resource contract. Run in `python tools/dev.py godot-test`.

### 7.3 Renders (temp artifacts outside repo)

- **1920x1080** (`final_1080/*.png` + `shots_1920x1080.json`, temp) and
  **1600x900** (`final_900/*.png` + `shots_1600x900.json`, temp) were rendered
  with Forward+ on the GTX 1070 Ti and inspected.

| Station | 1080p mean luma / std | 1080p draw calls / primitives | 1600x900 mean / std |
|---|---|---|---|
| `allied_front_inside` | 0.344 / 0.330 | 177 / 1,473,528 | 0.344 / 0.330 |
| `allied_firestep_nml` | 0.491 / 0.322 | 183 / 1,498,634 | 0.490 / 0.323 |
| `nml_crossing` | 0.494 / 0.316 | 189 / 1,522,922 | 0.493 / 0.316 |
| `german_strongpoint` | 0.364 / 0.278 | 171 / 1,367,940 | 0.363 / 0.278 |
| `flooded_basin` | 0.428 / 0.308 | 190 / 1,513,394 | 0.427 / 0.308 |
| `aid_post_support` | 0.501 / 0.329 | 58 / 747,992 | 0.500 / 0.329 |
| `overview` | 0.504 / 0.246 | 147 / 1,237,846 | 0.504 / 0.246 |

All 7 stations at both resolutions are non-blank (`err=0`, mean luma 0.34-0.50,
std 0.25-0.33) and were visually checked after the final gap-fill rebuild:
trench interior, fire-step/NML wire line, crater/wire-gap crossing, German
pillbox bastion, flooded basin, aid post and full-pocket overview all read as
coherent WW1 overcast trench/pocket scenes with no sky holes.

### 7.4 Performance (150 frames, 1920x1080, GTX 1070 Ti, Forward+ High)

Bench JSON files live under
`final_bench/<station>.json` (temp, outside repo). Each run: 24 warmup frames,
1.2 s monitor settle, 150 measured frames, vsync off, 16:9 1920x1080 High
Forward+ on NVIDIA GeForce GTX 1070 Ti. Video memory 486.2 MB (texture
418.9 MB + buffer 32.2 MB) and 113 active nodes on every station.

| Station | avg ms | median | p95 | p99 | 1% low fps | avg fps | draws | primitives |
|---|---|---|---|---|---|---|---|---|
| `allied_front_inside` | 5.91 | 5.91 | 6.42 | 6.47 | 153.0 | 169.3 | 177 | 1,473,528 |
| `allied_firestep_nml` | 6.78 | 6.82 | 7.34 | 7.47 | 131.9 | 147.5 | 183 | 1,498,634 |
| `nml_crossing` | 6.94 | 7.08 | 7.63 | 7.72 | 128.4 | 144.0 | 189 | 1,522,922 |
| `german_strongpoint` | 7.58 | 7.57 | 8.18 | 8.31 | 120.2 | 132.0 | 171 | 1,367,940 |
| `flooded_basin` | 7.31 | 7.31 | 7.88 | 7.97 | 123.8 | 136.8 | 190 | 1,513,394 |
| `aid_post_support` | 5.48 | 5.48 | 5.96 | 6.16 | 160.9 | 182.6 | 58 | 747,992 |
| `overview` | 6.51 | 6.51 | 6.87 | 6.97 | 142.8 | 153.7 | 147 | 1,237,846 |

All stations average 5.48-7.58 ms (well inside the 13.5 ms typical GPU frame
budget), 132-183 fps average, with draw calls 58-190 and primitives 0.75-1.52M;
these are look-dev/pocket scene measurements, not a full-game performance gate
and not a substitute for `perf_probe` station baselines once characters,
weapons, FX and gameplay systems are integrated.

Warm load timing on the same machine: `total_ms` 1.72-1.85 s in the final
benches (1.76-2.13 s across runs; target <= 4 s), `max_step_ms` ~0.45-0.49 s;
stage timings show kit palette texture/material setup (~0.45-0.64 s) and
terrain field parse/strip bucket build (~0.25-0.31 s) as the largest single
steps. `--compress=1` lifts load to ~17.6 s (kit palette
BPTC ~14.7 s) and is not the default; VRAM remains under the standards budget
without runtime compression for the pocket's texture set.

## 8. Iteration log (look-dev evidence)

1. **Initial compiled pocket + stations (iter1):** valid trench interior view;
   fire-step, NML crossing, German strongpoint and overview cameras were
   blocked by trench walls/haze or too far/washed out; terrain wet-clay glare
   dominated the basin overview at 720p.
2. **Corridor strip coverage fix:** removed rounded strip end caps that could
   bulge into neighbouring cuts; filled junction patches more conservatively
   (cells touching any cut corner); shortened/enlarged crater-lane and NML
   crater cluster distribution; removed floating debris via gated placement +
   vertical-delta limits.
3. **Environment/station pass (iter2-4):** reduced fog/volumetric density,
   adjusted sun energy/azimuth/energy, haze distance 140-430 m, darkened water
   tints, moved fire-step/NML/strongpoint stations to computed ground heights
   and added `specular_scale 0.42` + `wetness_bias -0.05` to eliminate the
   basin side-glare wash. Final 720p/1080p stations read the trench kit,
   basin, aid post, strongpoint and full pocket layout clearly.
4. **Overview sky-hole fix (final):** final 1080p overview inspection revealed
   bright sky patches along trench junctions caused by warped/back-facing strip
   quads over terrain hole cells. Added the analytic front-facing gap-fill pass
   (+2,606 tris, 0 uncovered samples in a 0.25 m scan of all terrain hole cells)
   and rebuilt; overview re-renders confirmed the top-down holes were gone. A
   follow-up inside-trench 1080p inspection then caught small sky triangles
   visible under the bank at a junction patch: steep junction-patch wall faces
   were single-wound and culled from inside the trench. Added reversed-winding
   duplicates for steep junction wall triangles (+2,824 tris, 0.70 normal-Y
   threshold) and re-rendered; interior/overview/close-up checks are clean.
5. **Load time:** switched runtime texture loading default from BPTC
   compression to uncompressed (warm load 17.6 s -> ~1.9 s); compression stays
   opt-in via `--compress=1`.

## 9. Known gaps / not claimed

- Not a Gate 1 pass: external blind 3-reviewer/manual QA review is pending;
  the agent's delegated visual inspection only confirms coherent non-blank
  stations and the targeted defects above were fixed.
- `WW1PocketWorld` itself remains a reusable look-dev/runtime world loader: the
  playable solo WW1 trench mission (`trench_mission.tscn/.gd`, wired into the
  normal local flow via `mission_flow`) composes it with player movement/combat,
  characters/weapons/FP arms, WW1 audio, mission rules/HUD and progression;
  multi-era switching and ENet co-op mission replication are not wired into
  `WW1PocketWorld` (LAN still routes to the legacy mission scene). The
  server/core sector rules and content data exist separately (see
  `docs/context/CURRENT_STATE.md`).
- Optional `HeightMapShape3D` collision builders exist in `WW1TerrainField`,
  but the lab scene does not add physics bodies/player controllers.
- Kit layout uses 40 of 42 kit module types; two module types are not placed
  by the current deterministic layout (required quality-gate subset passes).
- Sumps and flooded craters use the shared water shader; sumps are small
  puddles at communication-trench low spots and rely on the splat/wetness
  maps rather than separate transparent overlays.
- No `.import`/`.uid` or extracted character textures are committed; all
  runtime assets are loaded directly from committed binary/GLB/PNG/JSON data
  (the shared `.hdr` sky needs the normal Godot import pass per checkout).
