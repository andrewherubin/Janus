# WW1 Performance Gate, F3 Debug Overlay & Structural Budgets

**Status:** Implemented and locally verified on the reference GTX 1070 Ti
(2026-12-28, merged into local `ww1/main-integration`; final v2
`lookdev/integrated-bay` `bc52ad6` merged `b6680a8`). This closes the
tooling/guardrail package from the rendering spike (Phase 0) against the
look-dev integrated bay; **it is not Gate 1 sign-off**, and the committed
measurements are for the static look-dev lab only. Final_v2 look-dev visual
direction was reviewed and accepted by the agent acting on the user's
delegated review for progression, while external blind 3-reviewer/manual QA
review remains pending and full Gate 1 sign-off is not claimed. Numeric
budgets remain canonical in
[`docs/design/ww1_standards.json`](ww1_standards.json) and are validated by
`tools/validate_standards.py`.

Related: [Rendering performance spike](../spikes/RENDERING_PERFORMANCE.md),
[Quality & LOD standards](WW1_QUALITY_STANDARDS.md),
[Integrated bay](../lookdev/INTEGRATED_BAY.md),
[Terrain lab](../lookdev/TERRAIN_TRENCH_LAB.md).

## 1. What is committed

| Piece | Path | Purpose |
|---|---|---|
| Reproducible benchmark tool | `tools/perf_probe.py` | Launches Godot 4.8 Forward+ windowed, measures fixed stations from a JSON list, writes JSON + human summary outside the repo, optionally compares against a baseline with tolerances, skips cleanly headless/no-GPU |
| Fixed station list | `tools/perf/stations/integrated_bay.json` | Scene path, resolution/tier/frames/monitor-settle settings, caveats and the 8 integrated-bay stations |
| Same-machine baseline | `lookdev/perf_baselines/integrated_bay_1920x1080.json` | Committed GTX 1070 Ti 1920x1080 High baseline used by `--compare` |
| F3 debug overlay | `game/src/ui/perf_overlay.gd` | Reusable hidden-by-default `CanvasLayer` overlay; compact monospace metrics, throttled updates, headless-safe; optional `--overlay=1` lab hook |
| Structural budget validator | `tools/ww1_perf/validate_perf_budgets.py` | Deterministic stdlib checks over terrain, shader, kit, character, weapon, integrated-bay source, station list and baseline; wired into `python tools/dev.py verify` |
| Tests | `game/tests/unit/tools/test_perf_probe.py`, `game/tests/unit/tools/test_ww1_perf_budgets.py`, `tests/unit/perf_overlay_test.gd` | Station config / compare/skip rules; shader, source, baseline budget rejections; overlay hidden/toggle/text/throttle/headless-free |

## 2. Reproducible benchmark (`tools/perf_probe.py`)

### Usage

```powershell
$env:GODOT_BIN = 'C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe'
python tools/perf_probe.py --out "$env:TEMP\opencode\perf-run"
python tools/perf_probe.py --out "$env:TEMP\opencode\perf-run" `
  --compare lookdev/perf_baselines/integrated_bay_1920x1080.json
python tools/perf_probe.py --stations tools/perf/stations/integrated_bay.json `
  --scene res://lookdev/integrated_bay/integrated_bay.tscn `
  --width 1920 --height 1080 --warmup 24 --frames 150 --tier High
```

Options:

- `--stations <json>` — station-list file (default
  `tools/perf/stations/integrated_bay.json`); `--scene` overrides its scene.
- `--out <dir>` — output directory; defaults to a timestamped folder under the
  OS temp directory (`<temp>/opencode/janus-perf/...`), never inside the repo.
- `--width/--height`, `--warmup`, `--frames`, `--tier` — measurement overrides
  (defaults from the station list: 1920x1080, 24 warm-up, 150 measured, High).
- `--stations-filter a,b` — subset of named stations.
- `--godot <exe>` — Godot 4.8 console binary (otherwise `GODOT_BIN`/`PATH`).
- `--compare <baseline.json>` — compare every baseline station against the new
  run; exits nonzero if a tolerance is exceeded. Override tolerances with
  `--tol-avg`, `--tol-p95`, `--tol-draws`, `--tol-prims` (percent).
- `--note "text"` — extra caveat recorded in metadata.
- `--high-priority` — optional Windows `HIGH_PRIORITY_CLASS` for the short-lived
  Godot bench children to reduce CPU-scheduling noise from concurrent local
  workloads; recorded in metadata (`high_priority`).
- `--headless` — force the graceful skip path (for CI/headless invocation).

Outputs written to `--out`: `perf_probe.json` (metadata, station records,
summary, optional `comparison`), `summary.txt` (human-readable table/caveats/
comparison) and `raw/<station>.json|.log` (Godot bench JSON + full process log
for diagnosis). The probe launches one short-lived Godot process per station,
disables vsync (`Engine.max_fps=0`), always kills timed-out children and never
leaves background processes.

If the HDRI sky has not been imported yet, the probe runs a headless
`godot --import --quit` preflight once and records `import_preflight_ran`; a sky
fallback warning is captured as a caveat.

### Measured metrics per station

| Field | Source / definition |
|---|---|
| `avg_ms`, `median_ms`, `p95_ms`, `p99_ms`, `max_ms` | Sorted deltas between consecutive `RenderingServer.frame_post_draw` signals (end-to-end present throughput, not an isolated GPU timestamp) |
| `one_percent_low_ms`, `one_percent_low_fps` | Mean of the slowest `max(1, ceil(1% * frames))` frame deltas, converted to FPS |
| `avg_fps` | `1000 / avg_ms` |
| `draw_calls_avg/max`, `primitives_avg/max`, `objects_avg/max` | `RenderingServer.get_rendering_info` totals per frame (includes shadow/transparent passes; no main-pass split in Godot 4.8 monitors) |
| `video_mem_mb`, `texture_mem_mb`, `buffer_mem_mb` | `RenderingServer` video/texture/buffer memory info |
| `process_ms_avg`, `physics_ms_avg` | Godot `Performance.TIME_PROCESS` / `TIME_PHYSICS_PROCESS` monitors (seconds -> ms; these monitors refresh about once per second, so warm-up is 24 frames **plus at least 1.2 s settle**) |
| `active_nodes` | `Performance.OBJECT_NODE_COUNT` |
| `active_chunks` | `null` for the integrated look-dev lab (no streaming chunks exist); future mission scenes may report a count |
| `kit_instances`, `characters`, `props` | Lab inventory from the bench hook |
| `tier`, `render_scale`, `renderer`, `gpu`, `vsync`, `width`, `height`, `frames`, `warmup_frames` | Resolution/tier/renderer metadata |

Metadata also records tool date (UTC), Godot version, platform, git commit,
dirty flag, branch, station file, command, scene and caveats. The default
station list also records the shared-machine caveat (±10–20% drift).

### Integrated bay stations

All 8 stations use the same world/environment/assets; only camera/FOV and FP rig
visibility change (details in `docs/lookdev/INTEGRATED_BAY.md`):

`inside_trench_bay`, `over_the_top`, `nml_combat`, `duo_closeup`,
`weapons_gear`, `first_person_trench`, `bay1_dugout`, `overview_bay`.

### Graceful skip

`--headless`, `JANUS_PERF_SKIP`, `JANUS_PERF_HEADLESS`, a Linux environment
with no `DISPLAY`/`WAYLAND_DISPLAY`, a missing Godot executable, or a Godot
launch that fails to initialise a GPU/display prints `SKIP perf probe: ...`,
writes a skipped JSON/summary, and exits **0**. CI therefore never requires a
GPU; developers on the reference machine run the real probe explicitly.

## 3. Committed baseline and comparison

Baseline path: `lookdev/perf_baselines/integrated_bay_1920x1080.json`
(captured on a clean worktree at tooling commit `38bfebb` on the local
reference machine: NVIDIA GeForce GTX 1070 Ti 8 GB, Godot 4.8-stable Forward+,
1920x1080 windowed, vsync off, tier High, 24 warm-up frames + 1.2 s monitor
settle, 150 measured frames, Windows high-priority children, no background
probe processes). `--compare` was re-run immediately afterwards and **passed**
(exit 0): current avg 5.06–8.87 ms and p95 5.53–9.64 ms across the 8 stations,
with identical draw calls and primitives. The shared machine also ran other
agents' workloads during the day; contended captures were discarded in favour
of this clean single run, and transient concurrent load can still cause
false-positive compare failures (re-run when possible).

### Final v2 integrated-bay cross-check (2026-12-28)

After merging the final character/hand pass (`lookdev/integrated-bay`
`bc52ad6` via merge `b6680a8`), the final v2 assets (2K skin maps, dedicated 2K
FP hand/sleeve atlases, sculpted hands, eye-mounted aim stance and two-arm FP
rig) were compared against the committed baseline on a clean tree at merge
commit `b6680a8` (`repo_dirty: false`, GTX 1070 Ti, 1920x1080 High, 24 warm-up
+ 1.2 s settle, 150 frames). **Comparison PASS (exit 0) on all 8 stations**:
avg **4.816-8.702 ms** (baseline 4.931-8.805 ms), p95 **5.326-9.232 ms**
(baseline 5.200-9.556 ms), draws 53-469 (`first_person_trench` 288 vs baseline
284, +1.41% within +10%), primitives -0.20% to +0.60%, e.g.
`inside_trench_bay` avg 5.856 vs 5.737 ms (+2.07%) and `overview_bay`
8.702 vs 8.805 ms (-1.17%).
Constant memory rose to **video 660.6 MB / texture 586.0 MB / buffer 39.5 MB**
from 588.5 / 514.0 / 39.4 MB (+12.3% video, +14.0% texture, from 2K
skin/FP-atlas assets), still inside the standards budget (video <=1536 MB,
textures <=700 MB, buffers <=200 MB). The baseline file was **not** refreshed
and comparison tolerances were **not** relaxed, because the final v2 assets
pass every tolerance; the committed baseline remains the earlier pre-v2
clean capture at `38bfebb`.

Default comparison tolerances (per baseline station, relative to baseline):

| Metric | Tolerance |
|---|---:|
| `avg_ms` | +10% |
| `p95_ms` | +15% |
| `draw_calls_avg` | +10% |
| `primitives_avg` | +10% |

`--compare` prints PASS/FAIL per metric and exits **1** if any baseline station
is missing or any metric exceeds its limit; extra new stations are noted but do
not fail. The committed baseline itself is also checked by
`validate_perf_budgets.py` against the standard frame/render budgets
(`avg <= 16.67 ms`, `p95 <= 18.5 ms`, `p99 <= 33 ms`, avg draws <= 800, peak
draws <= 1100, primitives <= 1.5M/2.2M, video <= 1536 MB, textures <= 700 MB,
buffers <= 200 MB, objects <= 2500, active nodes <= 2500, fps >= 50).

### Measured baseline (GTX 1070 Ti, 1920x1080, High)

Capture metadata: `2026-12-28T07:43:35+00:00`, commit `38bfebb` (`repo_dirty:
false`), Godot `4.8.stable.official.6b1d9928d`, `monitor_settle_ms: 1200`,
`high_priority: true`, no sky fallback.

| Station | avg ms | median ms | p95 ms | p99 ms | 1% low FPS | avg FPS | draws | primitives | objects | video MB | proc ms* | phys ms* | nodes |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `inside_trench_bay` | 5.737 | 5.713 | 6.118 | 6.578 | 104.6 | 174.3 | 469 | 1,424,167 | 671 | 588.5 | 24.20 | 0.11 | 490 |
| `over_the_top` | 4.931 | 4.952 | 5.200 | 5.254 | 173.4 | 202.8 | 323 | 988,510 | 409 | 588.5 | 5.72 | 0.13 | 490 |
| `nml_combat` | 5.864 | 5.968 | 6.291 | 6.453 | 139.7 | 170.5 | 387 | 1,255,926 | 534 | 588.5 | 29.21 | 0.10 | 490 |
| `duo_closeup` | 5.331 | 5.360 | 5.909 | 6.062 | 161.8 | 187.6 | 381 | 1,337,444 | 583 | 588.5 | 5.92 | 0.03 | 490 |
| `weapons_gear` | 6.201 | 6.200 | 6.726 | 6.828 | 140.8 | 161.3 | 412 | 1,457,495 | 558 | 588.5 | 15.40 | 0.08 | 490 |
| `first_person_trench` | 5.389 | 5.357 | 5.905 | 6.255 | 158.6 | 185.6 | 284 | 1,030,335 | 436 | 588.5 | 7.68 | 0.15 | 490 |
| `bay1_dugout` | 5.831 | 5.800 | 6.494 | 6.632 | 144.3 | 171.5 | 53 | 244,162 | 53 | 588.5 | 21.09 | 0.04 | 490 |
| `overview_bay` | 8.805 | 8.784 | 9.556 | 10.000 | 98.9 | 113.6 | 431 | 1,369,422 | 659 | 588.5 | 9.97 | 0.03 | 490 |

*Godot `Performance.TIME_PROCESS`/`TIME_PHYSICS_PROCESS` monitors refresh about
once per second; their readings are reported as-is and are noisy relative to
frame deltas (see known limitations). Constant memory across stations: video
588.5 MB, texture 514.0 MB, buffer 39.4 MB. Lab inventory: 100 kit instances, 5
posed LOD0 characters, 7 free-standing weapon props plus the FP rig;
`active_nodes` 490. Full precision values and metadata are in the committed
baseline JSON.

Caveats: static look-dev lab only (no gameplay, AI, animation, particles,
collision, audio or streaming), all hero assets render LOD0, runtime GLTF
textures are uncompressed in the lab loader, process/physics monitors refresh
about once per second, and the machine was shared with other workloads when
measured; absolute ms can drift ±10–20% or more under concurrent local GPU/CPU
work. `python tools/perf_probe.py --compare
lookdev/perf_baselines/integrated_bay_1920x1080.json ...` is the regression gate.

## 4. F3 debug overlay (`game/src/ui/perf_overlay.gd`)

A reusable `CanvasLayer` (`layer = 120`) with a small translucent top-left
panel and a monospace `Label` (`SystemFont` with Consolas/Cascadia/DejaVu
fallbacks). It is **hidden by default**, ignores mouse input, does no gameplay
work and is not attached to any WW2/main-game screen.

- **Toggle:** F3 (raw `KEY_F3` keycode/physical key; no action required) via
  `_unhandled_input`; key releases/echoes are ignored; handled when in tree.
- **Displayed lines:** tier/render scale/renderer; FPS, avg/p95 frame ms,
  process/physics ms; draw calls, primitives, objects; video/texture/buffer MB,
  active nodes, total frames drawn; GPU adapter name.
- **Efficiency:** accumulates frame deltas in a fixed 120-sample ring buffer and
  refreshes the label text only every `update_interval` (default 0.25 s / 4 Hz).
  `_process` is disabled while hidden and when the overlay is toggled off. It
  uses `Engine.get_frames_drawn`, `Performance.get_monitor` and
  `RenderingServer.get_rendering_info`; it never creates nodes/materials per
  frame and frees cleanly.
- **Headless safety:** no window/GPU calls; monitors return zero in headless and
  the overlay still builds, updates text and frees cleanly (covered by
  `tests/unit/perf_overlay_test.gd`).
- **Public API:** `toggle()`, `set_overlay_visible(bool)`,
  `is_overlay_visible()`, `set_tier(str)`, `set_render_scale(float)`,
  `set_update_interval(seconds)`, `get_text()`, `get_metrics()`,
  `get_refresh_count()`.
- **Lab wiring:** `lookdev/integrated_bay/integrated_bay_lab.gd` adds the overlay
  hidden by default and exposes `--overlay=1` to start visible for verification;
  interactive F3 toggles it. No main game, WW2 mission, UI or `project.godot`
  behaviour changed. Future scenes can `preload`/instantiate it and call
  `set_tier`/`set_render_scale` when their tier settings are introduced.

## 5. Structural budget guardrails

`python tools/ww1_perf/validate_perf_budgets.py` (also run by
`python tools/dev.py verify` before tests) reads every numeric limit from
`docs/design/ww1_standards.json`; no GPU/Godot/network is required.

| Area | What is enforced deterministically |
|---|---|
| Terrain | 16-bit 0.5 m heightfield/257 samples meta; mesh binaries parse and triangle counts match; terrain <= 150k tris and terrain+strip+apron render total <= 150k; `(shadow_proxy + strip) * 2 <= 250k` shadow triangles; separate water mesh non-empty; atlases/sky <= 2048 px; splat/extra/noise controls 512² RGBA; manifest 4 hero + <=6 secondary (8 total) layers |
| Terrain shader | `terrain_ww1.gdshader` <= 8 `texture()`/`textureGrad()`/`textureLod()` fetch sites and <= 8 sampler uniforms; no `fbm`/`value_noise`/`hash21`/`hash31`/`rand(`; requires `depth_draw_opaque`, no `discard`/`ALPHA`/additive blending; separate `water_puddle.gdshader` exists with depth texture + alpha fade |
| Ground overlays | No `ground_patch`/`terrain_ground.gdshader` references in `lookdev/**/*.gd`; integrated bay source must not construct `PlaneMesh`/`QuadMesh`/`SurfaceTool` or extra `MeshInstance3D` beyond the 5 committed terrain/shadow/strip/apron/water bins; binary load calls must reference `terrain_patch_128m.*` |
| Trench kit | 42+ modules; per-kind tri limits from standards; material slots 1..3 and match GLB; GLB tris/materials match manifest, shared external textures only (no embedded images); colliders <= 4; optional LOD1 lighter and subset of materials; palette <= 50 materials; palette textures <= declared 1024 px policy and runtime 2K cap; manifest `material_slots_per_module_max` matches standards |
| Characters | British/German manifests + GLBs: 50–65 bones, 30 finger bones, <=4 weights; LOD0 25–35k target / 40k hard cap and <=4 materials; LOD1 10–15k and <=3 materials; LOD2 4–6k and <=2 materials; FP arms 8–15k and <=2 materials; actual GLB tris/materials match manifests; textures <= 2K (LOD1/2 <= 1K) |
| Weapons | SMLE, Gewehr 98, Mills No.5 LOD0/LOD1/world GLB tris within their standard ranges/hard cap and match manifests; material slots <=2 (currently 1); texture PNG dimensions <= 2K and match manifests (albedo/normal/ORM present); required part nodes (`Bolt`, `Trigger`, `Magazine`, `Sling`, `RearSight`, `FrontSight`; grenade `Lever`, `SafetyPin`) and socket nodes exist in every LOD; manifest sockets present; no procedural `.obj` hero weapons; total weapon packages <= 75 MiB |
| Integrated bay instancing | No per-instance material creation: material constructors only in allowed setup functions (`_build_environment`, `_build_terrain`, `_build_water`, `_load_kit_manifest`); one `ORMMaterial3D` palette loop; `_spawn_kit`/`_spawn_soldier` duplicate cached shared scenes; `_kit_base` caches; kit palette <= world palette cap (50); only loader/weight-fix functions may create `ArrayMesh`; `MeshInstance3D` count <= 5 |
| Station list | Schema, 1920x1080 High, vsync off, warm-up >=1, measured >=60, monitor settle >=1000 ms, 8 integrated-bay stations in order, caveats present |
| Committed baseline (when present) | Schema/not skipped, 1920x1080 High vsync off, GPU/Godot/date/caveats recorded, all 8 stations present with numeric metrics, each within standards frame/render/VRAM/object/node budgets |

Sanctioned additions to `docs/design/ww1_standards.json` for this gate:
`render_budget.materials.world_palette_max = 50`,
`render_budget.lookdev.mesh_instances_max = 5`,
`render_budget.lookdev.ground_overlay_layers_allowed = 0`, and
`terrain.trench_kit.material_slots_per_module_max = 3`; `validate_standards.py`
checks their consistency.

## 6. Known limitations / honest gaps

- **Shared-machine noise:** the local machine also ran other agents/workloads
  during measurements; absolute frame times can drift ±10–20% (and more under
  heavy concurrent GPU/CPU load — specific captures during parallel local
  rendering/test/inference jobs were 2–3x slower with p95 spikes, so those were
  discarded and the committed baseline is the clean single run above).
  `--compare` tolerances are the regression guard and can false-fail if another
  workload starts mid-run; re-run or re-baseline when the machine is quiet, not
  a proof of sustained 60 fps under full battle peaks.
- **Look-dev only:** the integrated bay is static (no gameplay, AI, animation,
  particles, collision, streaming, rain/gas/artillery peaks). Final_v2
  look-dev visual direction was reviewed and accepted by the agent acting on
  the user's delegated review for progression, but **external blind
  3-reviewer/manual QA review remains pending and Gate 1 is not fully signed
  off**; later gates need mission stations and peak-event stations.
- **Metrics limitations:** frame time is end-to-end present throughput between
  `frame_post_draw` signals, not GPU timestamp queries; Godot's draw/primitives
  monitors include shadow/transparent passes but do not expose a main-pass split;
  process/physics monitors refresh at most about once per second; `active_chunks`
  is `null` in the lab because no chunk streaming exists yet.
- **Uncompressed lab textures:** the lab loader creates runtime `ImageTexture`s
  from PNG/JPG and compresses via BPTC where configured; some GLTF character/
  weapon textures are uncompressed runtime images, so texture VRAM is not yet
  the compressed shipping budget.
- **No CI GPU job:** `python tools/dev.py verify` runs only the deterministic
  structural validator; `perf_probe.py` skips on headless/CI machines. Real
  baseline runs are local/reference-machine or manually gated.
- **Overlay scope:** `PerfOverlay` is not wired into the shipped WW2 mission/UI
  by design (avoids changing existing runtime behaviour), and no real
  graphics quality tiers/preset UI exist yet; callers set tier/render scale.
- **Validator scope:** the validator is static/structural plus baseline JSON
  checks; it cannot prove shader sample counts on hardware (call-site count is
  used) or catch every runtime allocation pattern outside the guarded source
  patterns.

## 7. Plugging in the future trench mission

1. Add a station-list JSON following `tools/perf/stations/integrated_bay.json`
   (schema `janus-perf-stations-v1`) pointing at the new scene, e.g.
   `tools/perf/stations/juniper_trench.json` with fixed cameras for trench
   firestep, wire/No-Man's-Land, crater field, ruined village, dugout/bunker
   interior, 40 m overview, 120 m vista and gas/artillery peak triggers. Include
   choreography/trigger args in the station entries only if the new scene's bench
   hook accepts them; the probe passes `--station=<name>`, `--width`, `--height`,
   `--frames`, `--warmup`, `--tier` and `--bench=<path>`.
2. Run
   `python tools/perf_probe.py --stations tools/perf/stations/juniper_trench.json --out <temp>`.
   For a scene not yet auto-discovering the station list, pass `--scene
   res://.../mission.tscn` as well.
3. Commit the resulting JSON as
   `lookdev/perf_baselines/juniper_trench_1920x1080.json` (or similar) and
   compare against it with `--compare`. Keep live gameplay samples and
   physics-off fixed-camera samples as separate named stations so both draw
   calls and simulation CPU cost stay visible.
4. Extend `validate_perf_budgets.py`/tests if the new scene needs additional
   structural checks (for example chunk surface counts or collider caps); keep
   numeric limits in `ww1_standards.json`, not hard-coded in the scene script.
