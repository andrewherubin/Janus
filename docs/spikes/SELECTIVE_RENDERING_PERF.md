# Selective Rendering & Performance Spike - WW1 Trench Runtime

**Date:** 2026-12-28
**Branch:** `spike/selective-rendering-perf` (base `c749dcf`, main)
**Status:** Spike / investigation only. **No production gameplay/runtime code
or `project.godot` changes are committed on this branch.** Prototype probes live
under `lookdev/perf_spike/`; the optional bench runner and unit test live under
`tools/perf_spike/` and `game/tests/unit/tools/test_selective_perf_spike.py`.
Raw measured results: [`data/selective_rendering_perf_results.json`](data/selective_rendering_perf_results.json).

**Question:** The WW1 trench mission now has 17 initial defenders, wave/probe
spawns (cap 24), 12 ambient battle actors, pooled combat FX and distant
spectacle, and is about to add more ambient NPCs around spawn/rear/safe lines
and opposing trenches plus projectile-physics bullets/tracers. What is the
actual performance baseline, where is the headroom/bottleneck, and which
selective-rendering/culling/scaling techniques should implementation streams
adopt to add ~20-40 more NPCs and many bullets while staying within the
reference GTX 1070 Ti / 1080p / 60 fps High budget (<=13.5 ms typical GPU,
<=10 ms CPU typical, ~1.5M typical / 2.2M peak primitives, main-pass draws
<=200 typical / 250 hard, total draws <=800 avg / 1,100 peak)?

## 0. Method, Hardware & Caveats

- **Probe:** `lookdev/perf_spike/trench_selective_perf_probe.gd` runs the real
  `res://game/src/ui/trench_mission.tscn` (both missions, both sides) in Godot
  4.8-stable Forward+ at 1920x1080 windowed, vsync off, `Engine.max_fps=0`.
  All selective-rendering prototypes are applied and restored inside the probe;
  production scripts are untouched.
- **Runner:** `tools/perf_spike/run_selective_perf.py` launches one short-lived
  Godot process per mode (high priority on Windows), merges JSON, skips cleanly
  on headless/no-GPU machines, and is unit tested (not run in CI).
- **Modes:** `baseline` (7 fixed stations, 150 measured frames + 1.2 s monitor
  settle), `ablations` (render-only toggles on NML / spawn trench / strongpoint
  with simulation frozen), `cpu` (live `advance()` and direct subsystem /
  per-actor timings), `scaling` (extra ambient actors 12 -> 24/36/48/60 with
  production vs frustum/distance/tiered prototypes), `chunking` (kit spatial
  chunk prototype), `fx` (128 puffs + 24 tracers + 8 flashes/lights, pooling
  prototypes), `ui_backdrop` (real `WorldBackdropCapture` world-plate run),
  `occlusion` (runtime `BoxOccluder3D` test).
- **Hardware:** NVIDIA GeForce GTX 1070 Ti 8 GB (driver 582.78), Windows 11,
  Godot 4.8-stable Forward+, 1920x1080, High/per-project defaults.
- **Critical caveat - shared-machine contention:** several other Godot
  processes were active during capture. Absolute **live** frame times and CPU
  `advance` timings are inflated relative to the clean-machine baseline
  reported on main (`nml_ambient_bench`: ~13.8 ms avg / 15.2 p95 / 345 draws /
  1.82M prims). In this run the same station measured 22.06 ms live with
  6.80 ms render-only + 15.84 ms `advance()` CPU. The **render-only frozen
  numbers**, same-run **ablation deltas**, and **relative CPU breakdown** are
  the reliable primary signal; re-run on a quiet reference machine before
  setting a gating baseline. Godot's `Performance.TIME_PROCESS` /
  `TIME_PHYSICS_PROCESS` monitors also refresh about once per second and are
  noisy (reported for completeness; mission has **0 physics bodies/colliders**
  - the 742 kit collider proxies are pure rules data, not physics shapes).

## 1. Baseline: What Actually Runs

### 1.1 Fixed station baseline (1920x1080 High, 150 frames)

Live = `advance()` + render + present per frame (probe calls `advance` then
awaits `frame_post_draw`, matching the runtime simulation+render loop).
Render-only = frozen station state, no simulation advance (isolates
GPU/presentation cost).

| Station | avg ms | med ms | p95 ms | p99 ms | 1% low fps | render-only ms | advance ms | draws avg/max | prims avg/max | nodes | video MB | tex MB | buf MB |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `assault_spawn_trench` | 15.92 | 15.60 | 20.38 | 22.60 | 43.7 | 6.95 | 10.38 | 286 / 291 | 1,600,419 / 1,600,664 | 1,390 | 887.1 | 731.4 | 45.3 |
| `nml_ambient_bench` | 22.06 | 22.13 | 28.96 | 31.54 | 30.6 | 6.80 | 15.84 | 344 / 349 | 1,816,694 / 1,816,843 | 1,390 | 887.0 | 731.4 | 45.3 |
| `assault_barrage_nml` | 16.86 | 16.06 | 22.40 | 24.16 | 37.0 | 6.27 | 10.56 | 396 / 409 | 1,750,861 / 1,751,006 | 1,390 | 887.1 | 731.4 | 45.3 |
| `assault_strongpoint_combat` | 20.05 | 19.13 | 27.52 | 31.79 | 30.7 | 8.66 | 14.32 | 356 / 363 | 2,131,129 / 2,131,505 | 1,390 | 890.3 | 731.4 | 48.6 |
| `assault_ruin_overview` | 14.87 | 14.72 | 16.92 | 18.05 | 50.7 | 7.69 | 10.61 | 356 / 362 | 1,816,732 / 1,817,116 | 1,390 | 887.0 | 731.4 | 45.3 |
| `defense_wave_front` | 18.18 | 18.49 | 21.22 | 21.45 | 45.5 | 6.16 | 10.62 | 327 / 335 | 1,688,580 / 1,688,935 | 1,071 | 885.6 | 731.4 | 43.9 |
| `defense_german_front` | 20.84 | 20.77 | 23.84 | 25.18 | 39.2 | 6.75 | 13.49 | 336 / 359 | 1,723,759 / 1,794,287 | 1,071 | 886.0 | 731.4 | 44.3 |

**Takeaway:** On the GPU side every station renders in **6.2-8.7 ms**
(render-only) at native 1080p, inside the **<=13.5 ms** GPU typical budget
with ~5-7 ms headroom. The dominant cost in the contended capture was the
CPU script `advance()` (**10.4-15.8 ms**), not GPU draw submission. Even the
clean-machine historical ambient bench (~13.8 ms total) implies CPU
`advance` (~9.8 ms) is the binding constraint for adding actors.

Load/ready (contended, includes shared import/CPU load): 3.7-5.4 s warm
mission ready; GPU texture memory ~731 MB total, video ~887 MB; static memory
~208-210 MB; active nodes 1,071-1,390 (within <=2,500); HUD 37 Labels / 55
Controls / 4 Label3D markers; audio 93 pooled players, 1-14 playing, runtime
active voices 2-14. Godot's `Performance.TIME_PROCESS` monitor reported
18-27 ms and `TIME_PHYSICS_PROCESS` 2.7-5.5 ms during the contended run; those
monitors include engine loop/bookkeeping and are noisy versus the direct
`advance()` timing, and the mission has **0 physics bodies/active colliders**
(the 742 kit collider proxies are pure deterministic rules data, not physics
shapes).

### 1.2 System inventory (NML ambient station, 12 ambient actors + 17 defenders)

| System | Count / cost |
|---|---|
| Scene tree | 1,394 nodes (1,327 mission nodes); 569 geometry instances (316 visible-in-tree) |
| Terrain | 20 chunks (64 m, 4x5), 94,320 terrain tris; **corridor strip = one un-chunked mesh, 109,418 tris**; shadow proxy 9,700 tris; apron; water mesh |
| Trench kit | **40 `MultiMeshInstance3D` module layers**, **1,237 instances**, **581,862 tris**; custom AABB spans whole pocket (+6 m margin); 742 pure-rules kit collider proxies |
| Kit draw/prims share | Kit hidden at NML removes **174 of 336 draws (52%)** and **1.12M of 1.80M prims (62%)** |
| Characters | 17 mission enemies (LOD2 all at NML station; at strongpoint 6 LOD0 / 4 LOD1 / 7 LOD2), 12 ambient actors (6 friendly LOD1 + 6 enemy LOD2), 5-30 skeletons / 3-5 unique skinned meshes; 29-39 `AnimationTree` + `AnimationPlayer`; template meshes shared |
| Player rig | 45 nodes in viewmodel (FP arms + SMLE/G98 + FX), 1 camera, 1 listener |
| Lights | 12 total: sun (shadowed) + fill + 10 pooled Omni (8 muzzle flash lights, 2 flashlights/other); 2-3 visible |
| Shadows | 33-123 shadow casters depending on station; 1 shadowed directional light; **project defaults are still 4096 atlas / filter quality 3** (standards High is 2048 / filter 2) |
| FX pools | 24 tracers, 128 puffs, 8 flashes+Omni lights; ambient 16 tracers + 16 flashes; active puffs 1-122 at stations |
| Materials / meshes | 123-125 unique meshes, 164 surfaces; **200-206 unique materials** (128 per-slot puff materials dominate) |
| Audio | 29 `AudioStreamPlayer` + 64 `AudioStreamPlayer3D` pooled; 1-14 playing; 2-14 active runtime voices; no constant beds/detail emitters |
| UI / backdrop | HUD CanvasLayer ~55 controls; hiding HUD at NML removes **76 draw calls** (336 -> 260) but < ~0.3 ms; menu world-plate capture measured separately (section 3.11) |

### 1.3 GPU ablation heat map (frozen render-only, same run)

Base render-only: NML **6.65 ms / 336 draws / 1.803M prims**; spawn trench
**6.81 ms / 289 draws / 1.601M**; strongpoint **8.87 ms / 359 draws /
2.131M**. Deltas are `toggle - base` (negative = saving). Run-to-run drift
between start/end baselines was 0.1-0.3 ms, so treat <0.2 ms as noise.

| Toggle | NML delta | NML draws | Spawn delta | Spawn draws | Strongpoint delta | Strongpoint draws |
|---|---:|---:|---:|---:|---:|---:|
| Hide whole world | -4.79 ms | 133 | -4.76 | 95 | -6.87 | 114 |
| Sun shadows off | **-2.31 ms** | 223 | **-3.27** | 182 | **-4.81** | 188 |
| Shadow atlas 2048 / filter 2 (from project 4096/filter 3) | **-1.08 ms** | 336 | **-1.27** | 289 | **-1.98** | 359 |
| Shadow atlas 2048 / filter 2 / 70 m | -0.95 | 330 | -1.21 | 289 | -1.95 | 361 |
| Shadow atlas 1024 / filter 1 | -0.66 | 336 | -2.41 | 289 | -3.71 | 359 |
| Render scale 0.85 (bilinear) | -1.33 | 336 | -1.27 | 289 | -1.99 | 359 |
| Render scale 0.75 | **-2.04** | 336 | **-2.21** | 289 | **-2.83** | 359 |
| Render scale 0.67 | **-2.50** | 336 | **-2.74** | 289 | **-3.71** | 359 |
| Render scale 0.50 | -3.35 | 336 | -3.74 | 289 | -4.96 | 359 |
| Hide terrain root (chunks+strip+proxy+apron) | -3.00 | 320 | -2.31 | 276 | -3.91 | 349 |
| Hide terrain chunks only | **-2.79** | 326 | -0.27 | 282 | -0.00 | 355 |
| Hide corridor strip only | -0.02 | 333 | **-2.37** | 286 | **-3.52** | 356 |
| Hide shadow proxy | -0.67 | 334 | -0.40 | 287 | -0.68 | 357 |
| Hide kit entirely | **-0.92** | 162 | -0.50 | 125 | -0.73 | 200 |
| Kit shadows off | -0.31 | 239 | -0.27 | 202 | -0.09 | 267 |
| Glow off | -0.56 | 336 | -0.63 | 289 | -0.78 | 359 |
| Fog + volumetric off | -0.60 | 336 | -0.60 | 289 | -0.55 | 359 |
| Volumetric fog off only | -0.25 | 336 | -0.40 | 289 | -0.34 | 359 |
| FXAA off | -0.57 | 336 | -0.37 | 289 | -0.55 | 359 |
| MSAA 2x on (not default) | +0.32 | 336 | +0.28 | 289 | +0.28 | 359 |
| Hide mission enemies | -0.08 | 312 | -0.12 | 289 | -0.24 | 278 |
| Hide ambient battle node | +0.01 | 330 | -0.20 | 280 | -0.07 | 358 |
| Hide ambient actor nodes only | +0.01 | 330 | -0.16 | 280 | -0.10 | 358 |
| Hide combat FX node | +0.15 | 336 | -0.16 | 289 | -0.02 | 355 |
| Hide HUD | +0.11 | 260 | -0.27 | 211 | -0.04 | 281 |
| Hide player viewmodel | +0.25 | 318 | -0.11 | 265 | +0.43 | 341 |
| Hide water | -0.08 | 335 | -0.25 | 288 | -0.12 | 358 |
| Hide apron | -0.07 | 335 | -0.02 | 288 | -0.08 | 358 |

What this says:

1. **Sun shadows are the single largest GPU cost** (2.3-4.8 ms), and the
   project currently uses **4096 / filter 3** instead of the standards' High
   **2048 / filter 2 / 2 splits / 80-100 m**. Simply aligning High to the
   existing standard recovers **1.1-2.0 ms** immediately (and lowers shadow
   render-target memory). Low (1024/filter 1) recovers 2.4-3.7 ms at trench
   stations. Shadow proxy hide saves 0.4-0.68 ms, i.e. the reduced-LOD terrain
   shadow proxy is doing its job.
2. **Terrain is split between the chunked heightfield (2.79 ms NML) and the
   single un-chunked 109k-tri corridor strip (2.37 ms spawn / 3.52 ms
   strongpoint).** The 20 terrain chunks already frustum-cull in the engine
   (only **6/20** chunks in frustum at NML, **2/20** at spawn, **1/20** at
   strongpoint). The corridor strip is one mesh spanning the pocket, so the
   whole 109k tris are always submitted and visible trench sections fill/overlap
   the camera even when most of the trench network is behind/out of view.
   Splitting the strip into spatial chunks is a **high-value offline build
   item** (see 3.6).
3. **Kit is the draw-call/primitive hog** (52% of NML draws, 62% of NML
   primitives) because all 40 module MultiMeshes span the whole pocket with a
   huge custom AABB; per-module MultiMesh draws every instance of a module even
   if only one end is visible. Kit GPU fill is ~0.5-0.9 ms; the bigger win is
   culling primitives/draws and reducing the kit's 174 NML draws toward a
   merged/atlas chunk approach.
4. **Post/fog stack is ~1.5-1.9 ms combined** (glow ~0.6-0.8, fog/volumetric
   ~0.55-0.6, FXAA ~0.4-0.6). Volumetric fog alone is 0.25-0.40 ms, within its
   ~0.3 ms allowance; SSAO/SSIL/SSR/SDFGI remain off by default and should
   stay off. MSAA 2x adds 0.28-0.32 ms and is not needed with FXAA.
5. **Characters and FX are NOT the GPU bottleneck at current counts** (hide
   mission enemies 0.08-0.24 ms; hide ambient actors ~0-0.16 ms; hide combat
   FX ~0-0.15 ms). Their cost shows up in CPU animation/IK/HUD and in
   draw-call/material waste (puffs, lights), not raw triangle fill. Per-actor
   LOD tests (section 3.2) confirm 8 near LOD0 actors cost only ~0.19 ms GPU.

### 1.4 CPU breakdown - the real binding constraint

Measured live at NML station (`_measure_live` 150 frames + direct timing
calls; shared-machine contended, so use proportions; clean-machine `advance`
in the historical ambient bench was ~9.8 ms). Direct subsystem timings (mean,
ms/frame unless noted):

| Subsystem | avg ms | p95 ms | Notes |
|---|---:|---:|---|
| **Total `mission.advance()`** | **14.88** | 17.24 | 240-frame loop under contention; historical clean ~9.8 |
| `_update_interaction()` | **5.41** | 6.76 | Dominated by **recomputing every ladder's landing/top** for all 12 ladders every frame (`field.ground_height` + `capsule_standable` + `slope_deg` loop, `trench_mission.gd` ~1916-1935) even when the player is nowhere near a ladder |
| `_update_enemies()` | **5.52** | 6.42 | 17 enemies; ~4.5 ms is actor animation/IK (see below), rest AI/LOS/cover |
| `_refresh_hud()` | **1.46** | 1.98 | Full string/format/label refresh every frame; direct `hud.advance` only 0.004 ms |
| `ambient.advance()` | 0.86 | 1.90 | 12 actors at ~20 Hz (0.30 ms actor advances + ~0.56 ms state/RNG/loop; `_find_opponent_target` scans all actors per actor -> O(N^2)) |
| `player.step()` | 0.68 | 0.81 | Includes FeelRig/FP arms IK/weapon updates |
| `fx.advance()` | 0.12 | 0.16 | Near-zero when FX are idle/pooled |
| `_update_waypoints` / state / atmosphere / barrage / sector events | 0.02-0.04 each | - | negligible |
| Enemy actor `advance()` (no IK) | 0.068 / actor | - | 17 actors = 1.14 ms at 60 Hz |
| Enemy actor `advance(overlay=true)` | **0.420 / actor** | - | 8 overlay actors = **3.36 ms/frame** (~0.35 ms/actor extra for GDScript per-bone sampling + `SoldierPoser` FK/weapon-fit IK) |
| Ambient actor `advance()` | 0.076 / actor at 60 Hz | - | 12 actors at 60 Hz = 0.90 ms; at current 20 Hz = 0.30 ms |
| Transform updates 128 nodes vs MultiMesh | 0.064 vs 0.032 | - | per frame, 128 tracer transforms |
| Pure array projectile integration 256 bullets | 0.016 | - | per frame, `PackedVector3Array` integration only |

Also note:
- All 29-39 `AnimationTree`s call `advance()` every frame for every mission
  enemy, including off-screen/far LOD2 actors; `ambient_battle.gd` calls
  `set_state`/`advance` for all actors at ~20 Hz even when hidden.
- `set_lod()` rebuilds the whole character model synchronously
  (`_rebuild_model` duplicates template + builds AnimationTree/weapon); it has
  no hysteresis, so crossing 15 m / 35 m can rebuild repeatedly and hitch.
- Mission enemies are all kept rendered/visible (no distance hide); at
  strongpoint 6 LOD0 + 4 LOD1 + 7 LOD2; LOD2 shadows off already.
- Ambient actors: friendly hide distance 95 m, **enemy hide distance 230 m**
  despite standards `ambient_battle.actor_hide_distance_m = 95`; both sides
  cost the same per actor.

**Headroom verdict for +20-40 NPCs + bullets:** GPU has headroom if you fix
shadows and chunk the strip/kit (+0.1-0.2 ms render-only for 48 extra LOD2
actors, ~0 draw growth from automatic instancing, ~0.025 ms for 60 MultiMesh
impostors). CPU does **not** have headroom: adding 48 ambient actors linearly
raised production `advance` from 13.89 -> 17.64 ms (+3.74 ms under the same
contention) while the selective tier prototype kept it at 12.16 -> 13.42 ms
(+1.26 ms, including probe manager overhead). Projectiles must be pure
array/fixed-step rules with pooled visuals; per-bullet nodes/IK/HUD refresh/
uncached ladder math would blow the CPU budget immediately.

## 2. Profiling Method Notes / Reproduction

```powershell
$env:GODOT_BIN = 'C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe'
# Headless import once if .godot is missing:
& $env:GODOT_BIN --headless --path . --import --quit

# Full optional bench (writes combined JSON + per-mode raw JSON/logs outside repo):
python tools/perf_spike/run_selective_perf.py --high-priority --frames 150 --warmup 24 `
  --out "$env:LOCALAPPDATA\Temp\opencode\perf-spike\run.json" `
  --out-dir "$env:LOCALAPPDATA\Temp\opencode\perf-spike\raw"

# Single mode / station filter:
python tools/perf_spike/run_selective_perf.py --modes baseline --stations nml_ambient_bench
python tools/perf_spike/run_selective_perf.py --modes ablations,fx,scaling

# Direct Godot probe (one mode):
& $env:GODOT_BIN --path . --script res://lookdev/perf_spike/trench_selective_perf_probe.gd -- `
  --mode=cpu --out=C:/Users/Andrew/AppData/Local/Temp/opencode/perf-spike/probe.json
```

- Occlusion mode only produces culling when
  `rendering/occlusion_culling/use_occlusion_culling=true`. It was measured by
  temporarily adding `occlusion_culling/use_occlusion_culling=true` under
  `[rendering]` in `project.godot`, running `--modes occlusion`, then reverting
  the file; the committed branch leaves `project.godot` unchanged.
- `cpu` and `scaling` probes seed deterministically, freeze/step fixed
  `FRAME_DT`, and restore any global renderer settings (shadow atlas/filter,
  render scale, visibility, materials) after each toggle. Avoid running several
  GPU modes in parallel on the same machine; shared load changes all live/CPU
  numbers.

## 3. Options Evaluated (Evidence, Accepted/Rejected)

### 3.1 Distance/frustum visibility + update tiers for NPCs/ambient enemies

**Verdict: ACCEPT for runtime implementation.** GPU savings alone are small
(0.1-0.2 ms for 48 actors, because Godot frustum-culls individual nodes
anyway and shared meshes/materials auto-instance), but CPU update/animation
tiering is essential and prevents primitive/draw budget creep.

Scaling prototype (12 -> 24/36/48/60 actors spawned around the NML player at
11-142 m, mixed friendly/enemy and LOD1/2; render-only = frozen 60-frame GPU
sample, `advance` = live script time under shared load):

| Ambients | Production render avg / draws / prims | `frustum_95` render avg / draws / prims | Production advance | Selective tiered prototype advance | Tiered visible (near/mid/hidden) |
|---|---:|---:|---:|---:|---|
| 12 | 6.91 / 342 / 1.817M | 6.94 / 336 / 1.771M | 13.89 | 12.16 | 0 / 0 / 12* |
| 24 | 6.99 / 363 / 1.863M | 7.01 / 355 / 1.817M | 14.17 | 11.62 | 4 / 0 / 20* |
| 36 | 7.03 / 364 / 1.878M | 6.99 / 362 / 1.832M | 14.40 | 12.66 | 6 / 0 / 30* |
| 48 | 6.96 / 384 / 1.915M | 7.02 / 384 / 1.863M | 16.44 | 14.18 | 9 / 0 / 39* |
| 60 | 7.07 / 399 / 1.960M | 6.94 / 390 / 1.871M | 17.64 | 13.42 | 10 / 0 / 50* |

\*The probe spawned extras around the player at mixed distances; with the NML
camera facing the enemy line most extras at >28 m or behind the camera fell
into stale/visible buckets in the frozen sample. `tiered` sets
`ambient_battle._initialized=false` so the probe drives visibility/LOD/update
itself; the 12-row tiered count is low because the probe's `near` bucket is
28 m and production visibility isn't applied. This is a **prototype
limitation**, not a recommendation to drop near actors: the real implementation
must keep the ~6-12 actors that are both in-frustum and within 28 m visible/full
rate and state logic running at reduced rate for far actors.

- Production vs `frustum_95` GPU difference is at most ~0.1-0.2 ms because the
  individual `MeshInstance3D` actors are already frustum-culled and auto-instanced
  by Godot; forcing visibility via GDScript after `advance` added small CPU
  overhead (visible in `frustum_only` live/advance being noisily higher).
- Production `advance` rose +3.74 ms for +48 actors; tier prototype rose
  +1.26 ms. The per-actor full-rate animation cost measured directly is
  0.076 ms (ambient) / 0.068 ms (mission enemy no IK) under contention; 48
  extra actors at full 60 Hz = ~3.6 ms + O(N^2) target search, which matches.
- **Implementation rules:** cap full-rate animation actors at **<=12 total**
  (standards `full_rate_animation_actors_max=12`); near tier (in frustum, <=25-30 m):
  LOD0/1, full/full-ish update (mission enemies 60 Hz logic but animation can be
  30-60 Hz near; ambient 20 Hz); mid tier (in frustum, 30-70 m): force LOD2,
  animation at 10-15 Hz, no IK overlay, shadows off; far/off-screen (>70-95 m or
  outside frustum): `visible=false`, skip presentation/AnimationTree advance
  (keep light gameplay/logic at 5-10 Hz if needed), catch up animation with a
  clamped dt on re-entry; add 10-15% distance hysteresis so visibility/LOD does
  not flicker.
- Add a tiny spatial hash/array cache for `_find_opponent_target` /
  separation instead of O(N^2) over ambient/mission actors.
- Fix ambient enemy hide distance from 230 m to uniform 95 m (or 70-95 m
  LOD2/impostor tier); align with standards `actor_hide_distance_m=95`.

### 3.2 Character LOD distances, shadows, IK/animation budgets, shared templates

**Verdict: ACCEPT LOD/IK/update tiers; keep shared templates; do not add
shadows to ambient.**

Forced LOD on 8 in-view line actors at 16-27 m (frozen render-only, same world
background; hidden baseline 6.949 ms / 340 draws / 1.771M prims):

| LOD | render avg ms | delta vs hidden | draws | primitives |
|---|---:|---:|---:|---:|
| LOD0 | 7.134 | +0.185 | 449 (+109) | 2,580,999 (+810k) |
| LOD1 | 7.031 | +0.082 | 449 (+109) | 2,114,135 (+343k) |
| LOD2 | 7.003 | +0.054 | 361 (+21) | 1,831,031 (+60k) |
| hidden | 6.949 | - | 340 | 1,771,183 |

- 8 LOD0 actors cost only ~0.19 ms GPU, but add **810k primitives** (the single
  largest primitive spike measured; LOD0 character target is 25-35k tris and 8
  LOD0 = >250k main + shadow/props). LOD2 cuts that to +60k prims and ~21 draws
  thanks to shared mesh/material auto-instancing. At 70 m+ use LOD2/impostor.
- Shadows toggles measured in mission ablations: enemy shadows off saved only
  0.06-0.20 ms (LOD2 already shadowless); keep LOD0/1 cast shadows near or use
  the 0.8-1.5k shadow proxy; disable shadows for all LOD2/ambient/far.
- CPU: enemy actor `advance` without IK 0.068 ms/actor (17 = 1.14 ms); with
  `SoldierPoser` arm IK overlay 0.420 ms/actor (**8 overlays = 3.36 ms/frame**,
  ~5x cost). Current mission enables overlay for up to 8 actors <=24 m every
  frame. **Recommended: overlay only <=20-24 m, max 4 actors, update at 20 Hz
  (or every 2nd-3rd frame, not every frame), never on LOD2/dead/off-screen**;
  expected saving ~2.5 ms CPU under the contended run (~1.5-2 ms clean). Keep
  the `AnimationTree`/`AnimationPlayer` in manual mode and advance only rated
  visible actors; avoid per-frame GDScript per-bone loops when possible
  (existing IK raycast/budget standard `ik_raycast_hz_max=20`).
- `set_lod()` currently rebuilds synchronously with no hysteresis; add
  distance hysteresis (+/-10-15%) and only rebuild when crossing; preload all
  LOD templates (already done in background). Consider swapping visibility of
  pre-instantiated LOD copies instead of rebuilding if rebuild hitches show up
  in playtest; skeleton/skinning sharing is already in place.
- Mission enemies are all visible even behind walls/far; add a 70-95 m
  presentation hide range (keep AI/logic; separate visibility from state) with
  hysteresis; a wall/trench LOS check is already computed for AI (`_has_los`),
  optionally reuse a coarse terrain cover/frustum check for presentation skips.
- `Skeleton3D`/skinning: no per-actor material/mesh duplication; all actors
  share template meshes/materials. `AnimationTree` manual `advance` is the
  right mechanism to throttle; when hidden, do not call `advance` at all.

### 3.3 MultiMesh impostors/billboards for distant actors/props

**Verdict: ACCEPT for >70-95 m silhouettes / distant ambient NPCs; rejection
of MultiMesh for near skinned actors (Godot MultiMesh cannot instance skinned
skeletons/animation).**

Frozen render-only, 60 ambient actors:

| Variant | render avg ms | draws | primitives |
|---|---:|---:|---:|
| 60 full actors visible (no culling) | 6.981 | 408 | 1,968,026 |
| 60 MultiMesh billboard impostors (1 `MultiMeshInstance3D`, shared QuadMesh/material) | 6.938 | 341 (+1) | 1,771,303 (+120) |
| 60 full actors hidden | 6.913 | 340 | 1,771,183 |

60 impostors cost ~0.025 ms / 1 draw / 120 tris (no shadows), versus ~0.068 ms
/ 68 draws / 197k prims for 60 full actors. Recommended: a 2-plane/8-view
impostor palette or simple cross-billboard `MultiMeshInstance3D` per sector
(128-256 m cells) with tight AABB, no shadows, visibility range/hysteresis;
use for >70 m distant rear/safe-line/rear-echelon NPCs and optionally far
trench kit silhouettes if far detail is needed. Near/mid NPCs still need
skinned LODs.

### 3.4 Engine occlusion culling / occluder instances

**Verdict: DEFER / LOW PRIORITY (works with engine setting but authored
occluder data + chunked tight AABBs are prerequisites for real benefit).**

- `rendering/occlusion_culling/use_occlusion_culling` is **false** in project
  defaults; with it false, runtime `OccluderInstance3D` boxes had **zero**
  effect (draws/prims unchanged). With it temporarily enabled, runtime-created
  `BoxOccluder3D` occluders worked without an editor bake:
  - NML baseline 6.35 ms / 336 draws / 1.803M prims.
  - 32 small occluder boxes behind camera: 6.41 ms / unchanged draws/prims
    (overhead negligible).
  - One 36x14 m wall box 9 m in front of NML camera: 6.22 ms / 268 draws
    (-20%) / 1.557M prims (-14%).
  - Near-parapet partial wall at z=80 m: no change (no objects fully behind).
  - Spawn trench base 7.04 ms / 259 draws; 12x4 m wall 6 m ahead: 7.06 ms /
    253 draws (-6), 1.495M prims (-0.7%); inside trench no natural big
    occluder was authored.
- Why limited: kit `MultiMeshInstance3D` custom AABBs span the whole pocket
  (occlusion culling cannot cull a huge AABB whose instances straddle the
  occluder), and open NML views have no large occluders. Real benefit requires
  offline-generated simple occluder boxes/quads aligned to trench traverses,
  parapets, dugouts and ruins **plus** spatially chunked kit/terrain with tight
  AABBs. That is build/import pipeline work (pocket builder generating
  OccluderInstance3D/BoxOccluder3D data or a baked occluder map) plus enabling
  the project setting and validating no holes/pop. Measured max benefit here
  ~0.2-0.4 ms / 14-20% draws in the synthetic wall test; far below shadow/
  strip/kit/CPU wins. Revisit after chunking, with a real occluder bake.

### 3.5 Terrain chunk frustum culling and shadow proxy

**Verdict: Keep terrain chunks + shadow proxy as-is; add offline corridor
strip chunking (3.6).**

- 20 terrain chunks (4x5, 64 m) already frustum-cull effectively: in-frustum
  chunks 6/20 NML, 2/20 spawn, 1/20 strongpoint; hiding chunks saves 2.79 ms
  at NML but ~0 in trench views (camera looks at trench walls/kit).
- Terrain chunks cast no shadows; corridor strip casts shadows; shadow proxy
  is shadows-only 9,700 tris; hiding shadow proxy saves 0.40-0.68 ms across
  stations. Keep this split; consider splitting corridor strip's shadow casting
  into nearby chunks too.
- Terrain material/shader cost is already within standards (8 samples, no
  fbm/transparent overlays from prior spike); don't add overlays/decals.

### 3.6 Trench corridor strip chunking (offline asset/build work)

**Verdict: ACCEPT - high-value offline build work (not runtime-only).**

The corridor strip is one `MeshInstance3D` with 109,418 triangles spanning
the pocket. Hiding it saves **2.37 ms at spawn trench** and **3.52 ms at
strongpoint** (NML ~0). Hiding terrain root (including strip) saves 2.3-3.9 ms.
Because one mesh cannot be partially frustum/occlusion culled, implementing
strip segmentation into ~32-64 m chunks (or per trench-section mesh groups
with tight AABBs and optional far LOD) should recover most of that fill/vertex
cost in trench-heavy views. Requires changing the offline pocket builder
(`tools/ww1_art/pocket_field.py`/build_pocket) to emit chunked strip meshes and
validating shapes/collisions stay identical (collision uses `WW1TerrainField`
strip triangle buckets, so data parity checks needed). Budget: 109k tris spread
over ~20-40 chunks; ~1-2 ms typical GPU saving in trench combat (larger at
strongpoint). Runtime-only fallback isn't possible without splitting the mesh
(static mesh has no per-triangle culling).

### 3.7 Trench kit spatial chunking / static merging

**Verdict: ACCEPT spatial kit chunking/merging, but implement as merged
per-cell geometry (<=4 surfaces/cell), not naive per-module MiniMultiMesh
splitting (which multiplies layers/draws).**

Prototype rebuilt all 40 module MMIs into per-cell MultiMeshes from the same
transforms/meshes/materials (same module surfaces/cast shadow; render-only
frozen; cell sizes 128x160 m vs 64x64 m; `shadow60` = chunk shadows off beyond
60 m from camera):

| View | Base avg / draws / prims | Kit hidden avg / draws | Chunk 128x160 avg / draws / prims / layers | Chunk 64x64 avg / draws / prims / layers | Chunk 64 shadow60 avg / draws |
|---|---:|---:|---:|---:|---:|
| NML | 6.755 / 336 / 1,802,721 | 5.634 / 162 | **5.948 (-0.81 ms, -12%) / 346 / 1,032,831 (-43%) / 146** | 5.991 / 509 / 976,013 (-46%) / 378 | 6.000 / 495 |
| Spawn trench | 7.024 / 259 / 1,509,826 | 6.668 / 116 | **6.567 (-0.46 ms, -6.5%) / 218 (-41 draws) / 709,303 (-53%) / 146** | 6.569 / 375 / 704,977 / 378 | 6.712 / 348 |
| Strongpoint | 6.746 / 259 / 1,445,278 | 6.264 / 103 | **6.477 (-0.27 ms, -4%) / 237 (-22 draws) / 730,758 (-49%) / 146** | 6.461 / 246 / 610,448 (-58%) / 378 | 6.452 / 215 |

- Primitive reduction is large (43-58%) and frame time drops 0.27-0.81 ms, but
  naive per-module-per-cell splitting adds 146 (128x160) / 378 (64x64) layers
  and nodes (+147 / +379; 64 m becomes 1,769 nodes); at NML, 64 m naive
  splitting raises draws to 509 (over main-pass/total comfort), because each
  module has 1-3 surfaces and cells multiply them.
- The correct implementation (matching existing standards) is to **bake/merge
  kit instances per 32-64 m cell into `ArrayMesh` chunks with <=4 surfaces
  (palette atlas/material grouping)** or at least group all module geometry in
  a cell by palette material; target <=20-40 kit draws total (vs 174 at NML
  now), keep tight custom AABBs, and cast shadows only for near/near-mid
  chunks (or kit shadow distance <=60-70 m; `shadow60` gave slight savings
  but shadows-off beyond 60 m mainly reduces draws). This is offline builder
  work + manifest/validation updates; a runtime rebuild at load could work as
  a stopgap but increases warm load/step time.
- Keep 40-module MultiMesh path for anything not merged? No - don't keep
  duplicated map-spanning MMIs visible; merged chunks replace them.

### 3.8 Shadows / lighting / post / render scale / quality tiers

**Verdict: ACCEPT tier presets and fix High shadow defaults; keep SSAO/SSIL/
SSR/SDFGI off; no MSAA.**

Biggest GPU wins (from 1.3): switch High from project 4096/filter3 to
2048/filter2 (existing standards) saves **1.08 ms NML / 1.27 spawn / 1.98
strongpoint**; shadow off shows shadow pass total 2.3-4.8 ms. 1024/filter1
saves 0.66/2.41/3.71 ms for Low/Medium. Full post stack savings: render scale
0.75 = 2.0-2.8 ms; glow off 0.56-0.78; fog+volumetric off 0.55-0.60;
volumetric off 0.25-0.40; FXAA off 0.37-0.57; MSAA 2x costs +0.28-0.32.

Recommended presets (numeric limits belong in `ww1_standards.json` once an
implementation stream commits them; these are spike targets):

| Preset | Render scale | Sun shadows | Post | Expected render-only |
|---|---|---|---|---|
| High (reference 1080p) | 1.0 native, FXAA | 2048, filter 2, 2 splits, 90 m | glow on, volumetric fog on (~0.3 ms), depth/height fog on, SSAO/SSIL/SSR/SDFGI off, MSAA off | ~5.0-6.8 ms after shadow fix (before chunking) |
| Medium | 0.80-0.85 FSR2/bilinear, FXAA | 2048, filter 2, 2 splits, 70 m (or 1024-2048/filter 1) | volumetric fog low/shorter or off, glow reduced | ~4-5.5 ms |
| Low | 0.67 bilinear/FSR, FXAA | 1024-2048, filter 1, 1-2 splits, 50-70 m | volumetric fog off, glow off optional, depth/height fog only | ~3-4 ms |

**Adaptive runtime budgets:** Use a stationary quality tier from profile
(store tier/render scale as standards require) plus a lightweight runtime
governor with hysteresis for peaks: first cap FX lights/puffs and actor update
rates/visibility, then reduce shadow distance/atlas or render scale only if
sustained rolling p95 exceeds budget for >=2 s, with >=2 s dwell before
changes. Do not oscillate per frame. The CPU spike items in 3.10 are larger
and more predictable than GPU adaptation; fix them structurally first.

### 3.9 FX, lights, tracers, puffs, projectiles

**Verdict: ACCEPT shared/batched FX pools + light cap + pure-array bullet
simulation; reject per-puff material and per-bullet scene nodes/Omni lights.**

Controlled active FX on frozen barrage station: 128 puffs + 24 tracers + 8
flashes/lights (render-only; 6.234 ms / 324 draws baseline with FX hidden):

| Variant | avg ms | draws | primitives | Finding |
|---|---:|---:|---:|---|
| FX hidden (baseline world) | 6.234 | 324 | 1,750,892 | - |
| 128 puffs + 24 tracers + 8 flashes/lights | **7.064** | **462** | 1,751,916 | FX adds **0.83 ms / 138 draws** |
| Hide all 8 flash lights only | 6.196 | 462 | 1,751,916 | **8 Omni muzzle lights ~= 0.87 ms** (dominant FX cost) |
| Hide flash meshes only | 6.797 | 454 | 1,751,532 | flash spheres + 8 draws ~= 0.27 ms |
| Hide flashes+lights | 6.245 | 454 | 1,751,532 | ~0.82 ms |
| Hide puffs only | 6.771 | 327 | 1,751,660 | puffs ~= 0.29 ms but **135 draws** |
| Hide tracers only | 6.846 | 460 | 1,751,532 | tracers ~= 0.22 ms, 2 draws |
| Puffs with one shared material (same 128 nodes) | 6.795 | 343 | 1,751,916 | **-119 draws**, similar time |
| Puffs as one MultiMesh (128 instances) | 6.780 | 329 | 1,751,916 | **-133 draws**, 1 draw |
| Tracers 24 / 64 / 128 individual shared MeshInstance | 6.94 / 6.94 / 6.95 | 461 | +0..+1,664 | Godot auto-instances shared mesh+material to ~1 draw |
| Tracers 128 MultiMesh | 6.938 | 461 | 1,753,580 | same GPU draws, half CPU transform cost |

- **Muzzle flash Omni lights:** 8 pooled shadowless lights plus clustered
  Forward+ light update/overdraw cost ~0.8 ms; cap active muzzle flash lights
  to **1-2 near the player/camera** (or drop the dynamic light in daylight
  overcast and keep emissive flash quad + tracer; keep pooled light for
  dark/dugout presets). `spawn_muzzle` currently enables all 8 pool entries
  with lights; a single active light near player plus emissive-only far
  flashes keeps the look while removing spikes.
- **Puffs:** current implementation creates one `StandardMaterial3D` per pool
  slot (128 unique materials) and updates `albedo_color` per frame; this
  defeats batching (135 draws for 128 tiny quads, 200+ unique materials). Use
  one shared billboard material + **MultiMeshInstance3D with `INSTANCE_CUSTOM`
  (color/alpha/scale/age) in a tiny shader**, or shared material + per-instance
  shader params, updating instance transforms/colors in one buffer. Result:
  1-2 draws for the whole smoke/dust/flash pool (saves ~120-133 draws),
  matches standards `particles`/`materials` budgets. Keep <=128 concurrent
  puffs (barrage peak currently 122 at `assault_barrage_nml` -> within pool);
  fade/distance-cull + cap explosion burst slots to avoid pool overflow.
- **Tracers/projectiles:** shared mesh/materials auto-instance, so 24-128
  pooled tracer `MeshInstance3D` nodes are ~1 draw and cheap; a
  `MultiMeshInstance3D` with fixed capacity 128 lowers CPU transform updates
  (0.032 vs 0.064 ms / 128 / frame) and avoids extra scene nodes. Keep cap
  **64 active visual tracers** (standard pool 24-64) and hide beyond ~150 m;
  `spawn_tracer`/`spawn_muzzle` are <4 us each (below probe timer resolution)
  when pooled; avoid per-shot allocations/materials/nodes.
- **Projectile physics bullets (next feature):** simulate projectiles in pure
  deterministic rules/fixed-step arrays/structs (or lightweight GDScript
  arrays in mission, no `RigidBody`/Area/Node per bullet): 256 projectiles
  integrated in **0.016 ms/frame**; do hit tests with segment/ray/heightfield
  samples or batched queries; render only active visible bullets with pooled
  tracers (or one MultiMesh capacity 64-128) and spawn pooled impact puff/flash
  from pool; deterministic seed/snapshot parity stays in rules, visuals are
  event-driven. Standards cap physics tick <=4.5 ms; don't add physics bodies
  for bullets. Decals max 64 visible (standards); pool/ring-buffer shared
  material if impacts leave marks; current mission has no decal pool yet.
- **Audio:** no per-shot AudioStreamPlayer node creation; existing 2D/3D pools
  already 24/64 slots and throttling; keep event-only replication.

### 3.10 CPU update budget (non-render but required for NPC/projectile scale)

Even though this spike is selective-rendering-focused, the measurements show
the CPU script loop is the binding constraint and must be split to
implementation streams; without these, adding NPCs cannot stay within the
<=10 ms CPU typical budget on the reference machine.

**Verdict: ACCEPT and prioritize CPU fixes alongside culling:**

1. **`_update_interaction` ladder top recomputation (~5.4 ms under contention;
   likely ~3-4 ms clean):** it loops all 12 ladder anchors every frame and for
   each runs `ground_height` plus up to 5 candidate `ground_height` +
   `capsule_standable` (which samples normals/slopes/ring heights) to find the
   top landing point, even when the player is 50+ m away. Cache each ladder's
   top landing point in `_build_anchor_tables` (anchors are static) or early-out
   by horizontal distance to base/top (<2.5 m) before any terrain math. This is
   the single largest CPU win and also makes interactions deterministic/faster.
2. **Enemy IK overlay (3.36 ms for 8):** reduce `PLAYER_OVERLAY_MAX_ACTORS`
   from 8 to ~4, radius from 24 m to ~18-20 m, update IK at 20 Hz (alternate
   frames or accumulator) instead of every frame, skip overlay for LOD2/dead/
   off-screen. Saves ~2+ ms under contention; visual impact minimal at distance.
3. **`_refresh_hud()` (~1.5 ms):** rebuilds every label/string every frame;
   throttle HUD refresh to 10-15 Hz (and immediate on important events like
   damage/phase/objective change) or cache formatted strings; `hud.advance` is
   only 0.004 ms. Saves ~1.2 ms.
4. **Ambient update scaling:** 12 actors currently ~0.86 ms/frame (state+20 Hz
   actor advance); `_find_opponent_target` scans all actors per actor (O(N^2))
   and every actor's `advance` runs at 20 Hz even when hidden/far. Use update
   tiers (3.1) + spatial/opponent cache + skip hidden/far presentation;
   prototype shows +48 actors adds only +1.26 ms with tiered presentation vs
   +3.74 ms production. For +20-40 ambient NPCs target <=0.5 ms extra CPU by
   capping full-rate near actors <=12, mid LOD2 at 10 Hz, far/off-screen logic
   at 5-10 Hz or event-driven.
5. **Mission enemy presentation:** skip `AnimationTree.advance`/weapon
   transform updates for hidden/far (>70-95 m/off-frustum) enemies; keep AI
   logic at full rate (host authority/determinism). Only visible near LODs
   need per-frame animation.
6. **Projectiles:** fixed-step pure arrays (0.016 ms/256 bullets), pooled
   visual updates via MultiMesh (0.032 ms/128 transforms) instead of per-bullet
   nodes/physics.
7. **HUD/UI draw count:** HUD adds ~76 draws (2D CanvasLayer) with near-zero
   frame cost; keep under total draw budget but don't add many more CanvasItem
   nodes per frame.

### 3.11 UI world backdrop / paper / future 3D model showrooms

**Verdict: ACCEPT existing capture-once/cached-plates architecture; enforce
prewarm, tiered capture size, and capture-once policy for any future 3D
showroom/alcove.**

Measured real `WorldBackdropCapture` run (ww1 profile, 1280x720, 9 views,
Forward+ 1080p, shared load):

- Wall time to build world + capture all 9 plates: **2.24 s** (103 frames);
  capture frames avg 21.8 ms, p95 36.5 ms, p99 116.5 ms, **max 542 ms hitch**
  (world build/texture upload/first view).
- Captured 9 plates; after capture world nodes freed (**retained nodes 0**);
  retained texture memory delta **75.7 MB**, video **114.7 MB** (includes
  cached HDRI/world resource textures still referenced after free plus
  1280x720 RGB8 plates); idle menu frame after capture **0.58 ms**, 0 draws.
- Existing menu uses 2D cover-fit + `backdrop_grade.gdshader`; paper sheets
  are cached 9-slice procedural textures; HUD/menu 2D cost is small (HUD
  hidden saves <0.3 ms).

Recommendations for the next UI pass (including planned 3D model showrooms /
Hall alcoves):
- Keep capture-once caching; trigger/complete world-plate capture during
  **Loading/boot transition** (prewarm before interactive menu) so the
  0.5-2.2 s hitch isn't felt in a menu; show neutral gradient until ready.
  Scale `capture_size` by quality tier (High 1280x720, Medium 960x540, Low
  640x360) and consider capturing only views needed per screen if capture time
  is too high on slower machines.
- After capture, release HDRI/world resources if possible (evict the sky
  texture/resource cache) to lower the ~115 MB retained video; 9 plates alone
  are ~25-35 MB uncompressed; keep ImageTexture at RGB8, don't store mipmaps
  unless needed.
- **Do NOT add live 3D showroom/alcove viewports rendering per frame in menus.**
  A live 3D viewport would add a second 3D render pass (integrated-bay lookdev
  station itself is measured 4.9-8.9 ms average render at 1080p) and would
  retain world/character VRAM while the menu is idle (mission texture memory is
  ~731 MB). Instead: hidden `SubViewport` with `UPDATE_ONCE` (512-1024 px, no
  volumetric fog/shadow or simple local lights), instantiate one shared static
  model/pose, render 1-3 times, read back `Image`/`ImageTexture`, cache the
  result, free the 3D nodes/world. One capture at a time, budget <=1 s during
  transition, reuse plates per merc/Hall slot; or use a pre-rendered/cached
  plate. Active screens currently have no model cards (per company UI doc);
  keep that unless a cached capture fits the budget.
- Keep procedural paper sheets cached per kind/margin; avoid per-frame texture
  generation or many unique shader materials.

## 4. Recommended Architecture & Budgets for Implementation Streams

Suggested targets to add to `docs/design/ww1_standards.json` in a follow-up
implementation PR (numbers below are recommendations grounded in the spike;
the spike itself does not change standards/production). All runtime logic must
preserve pure deterministic rules, host authority and snapshot parity; hiding
presentation must never skip gameplay state/AI/RNG steps.

### 4.1 Actor LOD / visibility / update budget

| Tier | Distance / condition (with 10-15% hysteresis) | Visibility | LOD / shadows | Update budget |
|---|---|---|---|---|
| Near | in frustum, <=28 m (mission enemy LOD0 <=15 m; LOD1 <=35 m) | visible | LOD0/LOD1, cast shadow (mission only) | Mission enemy AI 60 Hz; animation full rate only for <=12 actors total (`full_rate_animation_actors_max=12`); ambient 20 Hz max; IK overlay <=4 nearest within 20 m at 20 Hz |
| Mid | in frustum, 28-70 m (mission enemy LOD2 >35 m) | visible | LOD2, shadows off, no IK | animation 10-15 Hz; state logic 10 Hz; no per-bone overlay |
| Far | in frustum, 70-95 m OR off-frustum, out of 95 m | hidden or 1-draw MultiMesh impostor (>70 m silhouettes only) | impostor 1 draw / <=2.5k tris, no shadows | presentation updates skipped (or 2-5 Hz state only); catch-up dt clamped on re-entry |
| Hidden | >95 m ambient actors (uniform both sides), >100-120 m mission enemy presentation (AI still simulated) | `visible=false`; logic-only | none | logic at 5-10 Hz or event-driven; zero animation/IK/transform updates |

- Ambient count: supports **12 base + 20-40 extra NPCs** (total 32-52) within
  CPU/GPU budgets only with these tiers: e.g., 6-12 near/full-rate, 10-16 mid
  LOD2@10Hz, remainder impostor/hidden. Reuse templates/materials; no shadows
  on ambient. Fix enemy ambient hide 230 m -> 95 m and O(N^2) target scan.
- Mission enemies: cap active <=24; separate presentation visibility from AI
  simulation; add per-enemy `presentation_visible`/LOD hysteresis; pre-instantiate
  LOD or rebuild only on threshold crossing; skip `AnimationTree.advance` and
  weapon transform when hidden/far; overlay cap 4/20 m/20 Hz.
- Target full-rate `AnimationTree` actors <=12 total; visible skinned actors
  typical <=24, peak <=32 with LOD2; shadow casting characters <=8 near.
- Estimated cost for +40 ambient NPCs with tiers: render-only +~0.1-0.2 ms
  (mostly LOD2/impostors, auto-instanced), CPU ambient presentation <=+0.5
  ms/frame; GPU primitives stay within ~1.5M typical / 2.2M peak (LOD2 far
  keeps per-actor ~60k/8=7.5k prims at near-LOD0 vs ~7.5k LOD2 per 8 actors;
  keep LOD0 near count low).

### 4.2 Projectile / tracer / FX budget

- **Projectile simulation:** deterministic fixed-step (60 Hz) pure data arrays
  in rules/mission; no per-bullet `Node3D`/`RigidBody3D`/`Area3D`; 256 active
  projectiles <=0.05 ms CPU; render only active/visible; hits use segment/
  heightfield/LOS queries; snapshot includes projectile state (rules), visuals
  rebuild from snapshot.
- **Visual tracers:** cap 64 active visible (pool 24-64 combat + 16 ambient);
  shared mesh/material with automatic instancing or one `MultiMeshInstance3D`
  capacity 128; <=1-2 draw calls; distance cull >150 m; only animate active
  slots; transform update <=0.032 ms / 128 via MultiMesh.
- **Smoke/dust puffs:** <=128 active; one shared billboard material +
  `MultiMeshInstance3D` with `INSTANCE_CUSTOM` (color, alpha, scale, age) =>
  1-2 draws total instead of 128/135; explosion/artillery bursts capped to
  pool; fade/cull far; kept GPU cost ~0.3 ms; overdraw cap peak barrage.
- **Muzzle flashes/lights:** pooled flash meshes shared material <=8; active
  Omni flash lights **<=2** near player (or 0 in daylight presets / emissive
  only); expected saving ~0.6-0.8 ms in bursts; no shadowed local lights.
- **Decals/impacts:** <=64 visible pooled shared-atlas decals (or skip decals
  in first pass); impacts spawn 1-2 pooled puffs; no per-shot nodes/materials.
- **Explosions/artillery:** pool <=8 bursts; reuse smoke pool + at most 1-2
  active lights; barrage event cadence stays deterministic rules-driven.
- **Audio:** reuse 24 2D / 64 3D voice pools and existing dedupe/throttle;
  event-id only; no per-shot node/stream creation.

### 4.3 Terrain / kit / lighting / tiers budget

- **Corridor strip:** split 109k-tri single strip mesh into ~32-64 m spatial
  chunks (or ~18 trench-section chunks) with tight AABBs; offline builder work;
  expected 1-2 ms GPU saving in trench views (up to ~3.5 ms in strongpoint view).
  Validate `WW1TerrainField` strip collision parity + manifest budgets.
- **Kit:** bake/merge per 32-64 m cell with <=4 surfaces (<=9 palette materials
  grouped/atlas), tight AABBs; target kit draws <=40-80 (vs 174 at NML) and kit
  visible prims <=0.7-1.0M typical; only near/near-mid chunks cast shadows.
  Don't ship naive 40-module whole-map MMIs; if a runtime prototype is needed,
  chunk at ~128x160 m as stopgap (146 layers, -0.3..-0.8 ms, -43..-53% prims)
  but merged chunks are preferred to avoid draw/layer growth.
- **Terrain chunks/shadow proxy:** keep 20x 64 m chunks + 9.7k-tri shadow proxy
  (+0.4-0.68 ms proxy cost is worthwhile vs full terrain shadow); strip chunks
  cast shadows only near camera.
- **High preset (default 1080p):** fix `project.godot` shadow defaults to
  match existing standards (**2048 atlas, filter 2, 2 splits, 90 m**); FXAA on;
  MSAA off; volumetric fog on; glow on; depth/height fog on; native scale 1.0;
  SSAO/SSIL/SSR/SDFGI off. Expected render-only ~5-6.8 ms after shadow fix
  (headroom ~6+ ms under 13.5 GPU budget).
- **Medium:** render scale 0.80-0.85 (FSR2/bilinear) + FXAA; shadows 2048
  filter 2 2 splits 70 m; volumetric fog low/shorter or off; glow reduced;
  expected ~4-5.5 ms.
- **Low:** render scale 0.67 + FXAA; shadows 1024-2048 filter 1 1-2 splits
  50-70 m; volumetric fog off; glow off; depth/height fog only; expected
  ~3-4 ms. (Also supports lower-end GPUs; standards tier table.)
- **Adaptive governor:** store tier/render scale in profile; at runtime watch
  rolling 60-frame avg/p95; under sustained overshoot (>budget for ~2 s) first
  clamp FX lights/puff bursts/actor update cadence/distant visibility, then
  step shadow distance or render scale down with >=2 s dwell; never per-frame
  toggling; release only after sustained recovery. Provide F3 overlay in
  mission to show tier/scale/draws/prims/advance ms/nodes/GPU mem.

### 4.4 UI backdrop / showroom budget

- Keep world-plate capture-once and cache per era/view; prewarm during
  Loading/boot transition (current capture 2.2 s wall / 0.5 s max hitch; plan
  to hide after Loading screen); scale capture size per tier (1280x720 High,
  960x540 Medium, 640x360 Low); release large world resources/HDRI where
  possible; retain only ImageTexture plates; no live 3D world in menus.
- Future 3D model showroom/alcove: hidden `SubViewport` `UPDATE_ONCE` at
  512-1024 px, one shared static model, no per-frame skeleton/animation,
  capture to cached `ImageTexture`, free 3D scene immediately; capture on
  demand/transition; <=1 in flight; budget <=1 s, <=100 MB retained, zero
  steady-state 3D draws. Otherwise keep typographic cards/plates.
- Paper/board 9-slice textures cached per kind/margin; no runtime per-frame
  texture or material creation.

## 5. Suggested Wait/Split for Implementation Streams

1. **Runtime perf & actor stream:** cache ladder landing points in
   `_build_anchor_tables` (biggest CPU win); add selective actor presentation
   manager (distance/frustum/hysteresis/LOD2/impostor/hidden tiers, <=12
   full-rate animation actors, IK overlay cap 4 @ 20 Hz / 20 m); skip animation
   for off-screen/far mission enemies; throttle `_refresh_hud` to 10-15 Hz;
   ambient opponent spatial cache + uniform 95 m hide; add tests for tier
   transitions/determinism/snapshot parity; verify no gameplay/AI/RNG skipped.
2. **World build/terrain/kit stream:** offline chunk corridor strip 32-64 m;
   merge kit per cell <=4 surfaces / tight AABBs / near-only shadow casters;
   enable correct High shadow project defaults + tier presets in settings/profile
   and F3 overlay wiring; update structural budget validator/tests &
   `ww1_standards.json` once values signed off; visual QA for shadows/LOD.
3. **FX/projectile stream:** pooled MultiMesh puffs with `INSTANCE_CUSTOM`
   shared shader; MultiMesh/shared tracer pool cap 64; muzzle flash light cap
   <=2 (or emissive-only daylight); deterministic fixed-step projectile arrays
   with pooled visual mapping + snapshot support; audio event reuse; tests for
   pool overflow/caps/determinism.
4. **UI/backdrop stream (next UI pass):** prewarm plates during Loading; tiered
   capture size/resource release; capture-once cached showroom helper if 3D
   alcove is requested; measure again with real Hub flow; no live 3D per-frame.
5. **Perf gate/QA stream:** add `juniper_trench` stations/buildings to
   `tools/perf_probe.py` station sweep with the fixed baseline in this report
   (re-run on quiet reference GPU), add draw/prims/material/node/pool caps to
   `tools/ww1_perf/validate_perf_budgets.py`, and soak with +40 ambient NPCs +
   peak projectile/FX load before enabling content measurements.

Suggested ordering for the user's stated next content additions:
1. Fix ladder/HUD/IK CPU costs and actor cancel/visibility tiers first (cuts
   ~5-8 ms contended CPU; needed before adding NPCs).
2. Add ambient NPCs in tiers with impostors and uniform 95 m hide (GPU cost
   near-zero with LOD2/impostors; CPU bounded by near actor cap).
3. Add projectile bullets with pure arrays + pooled tracers/impacts, light cap.
4. Fix High shadow defaults + strip/kit chunking in parallel build stream
   (recovers 1-3+ ms GPU and keeps primitives/draws inside budget).
5. Keep UI capture-once prewarmed; capture any 3D showroom once to cache.

## 6. Risks, Limitations & Gaps

- **Measurement noise:** shared-machine capture had concurrent Godot processes;
  live/CPU numbers are inflated vs clean reference (historical ambient bench
  ~13.8 ms). Re-run `tools/perf_spike/run_selective_perf.py` on a quiet
  reference machine before freezing baseline/tolerances. Render-only numbers
  and ablation deltas are more stable but still +/-0.1-0.3 ms drift.
- **Prototype scope:** selective tiering was implemented inside the probe, not
  production; it froze ambient state machine/fresh distant FX and drove
  visibility/LOD/animation itself. It shows GPU headroom and CPU tiering
  potential, not final integration correctness. Real integration must keep
  deterministic AI/logic/RNG/snapshot parity and handle re-entry animation
  catch-up, death/respawn, waves/defend objectives.
- **Chunking not implemented:** strip chunking and merged kit chunks require
  offline builder changes, asset rebuild and collision/manifest parity tests;
  naive per-module chunking in the probe increased layers/nodes/draws at wide
  views (64 m clean split 378 layers/1,769 nodes, 509 draws at NML). Proper
  <=4-surface merged chunks/atlas are required.
- **Occlusion culling:** synthetic BoxOccluder test only; real benefit needs
  authored occluder shapes/bake + tight chunk AABBs and project setting enabled;
  not validated against actual trench meshes or openings (dugout entrances,
  loopholes); measured benefit modest (0.2-0.4 ms / 14-20% draws in wall test).
- **Shadow change visual QA:** moving from 4096/filter3 to 2048/filter2 is
  standards-compliant but must be visually checked (softness/acne); two-split
  shadow distance/quality on overcast scene may need tuning before Gate signoff.
- **LOD rebuild hitch:** `set_lod()` synchronous `_rebuild_model()` and template
  loading during gameplay can hitch; hysteresis + preload + pre-instantiation
  verification needed.
- **FX/perf tests:** current probe is local GPU-only optional; CI cannot run
  GPU. Structural validators for pool/material/node budgets should be added.
- **No real projectile system exists yet:** projectile estimates use pure
  integration + pooled transform microbenchmarks; actual physics/raycast/hit
  path must be benchmarked in Phase 3.
- **UI backdrop capture:** capture max frame 542 ms and retained 75.7 MB
  texture/114.7 MB video; prewarm/resource release not implemented; future 3D
  showroom policy is a recommendation, not code.
- **HUD draw count:** ~76 HUD draws at NML (2D), low ms cost but counts against
  total draw budget; keep in mind when adding UI widgets.
- **Standards not yet updated:** this spike does not modify `ww1_standards.json`
  or production code; commit budget numbers there in the implementation PR
  after reference-machine re-baseline and visual QA.
