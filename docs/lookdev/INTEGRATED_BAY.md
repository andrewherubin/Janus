# Gate 1 Integrated Bay — Terrain + Trench Kit + Characters + Weapons

**Status:** Gate 1 look-dev integration complete on branch `lookdev/integrated-bay`
(2026-12-27); **Gate 1 is NOT signed off**. This report shows the four asset
streams together in one Godot 4.8 Forward+ scene so cohesion can be judged.
It is a look-dev lab, not a mission scene, not a performance gate for the full
game, and not a replacement for blind review or Gate 2/3. No WW2 content, tests,
runtime UI or `project.godot` were modified.

**Branch:** `lookdev/integrated-bay` (worktree `.worktrees/lookdev-integration`,
created from `main` @ `6a1ec96`). Not pushed or merged to `main`.

## 1. Branch merges and conflict resolution

| Merged branch | Commit | Notes |
|---|---|---|
| `lookdev/terrain-lab` | `eedb2d5` | fast-forward; terrain assets, shaders, `lookdev/trench_bay_lab.*`, terrain tools, `.gitattributes` |
| `lookdev/trench-kit` | `5564327` | clean merge; 40-module kit, 9-material texture palette, tools, probe |
| `lookdev/characters` | `0eb99db` | clean merge; British/German LOD0-LOD2 + FP arms, manifests, tools, probe |
| `lookdev/weapons` | `a7b3f94` | one add/add conflict in `tools/ww1_art/fetch_cc0_textures.py` |

Conflict resolution:

- `tools/ww1_art/fetch_cc0_textures.py` existed on both the character and
  weapon branches with different providers and consumers. The weapon version
  (ambientCG, pinned SHA-256, referenced by weapon manifests/PROVENANCE) stays
  at `fetch_cc0_textures.py`; the character version (Poly Haven) was preserved
  as `tools/ww1_art/fetch_character_textures.py`, and
  `docs/lookdev/CHARACTERS_LAB.md` was updated to point at the new filename.
  Both tools are syntax-checked and their `--help` runs.
- **Terrain manifest fix required by `verify_terrain.py`:** the merged
  `game/assets/ww1/terrain/manifest.json` and `PROVENANCE.md` from
  `lookdev/terrain-lab` had accidentally recorded four gitignored Godot
  `.import` sidecars as generated outputs, so the terrain verifier failed on
  any clean checkout (missing with the sidecars absent, hash mismatch with
  freshly generated sidecars). Those four `.import` entries were removed from
  the manifest/PROVENANCE and `fetch_terrain_textures.py` now skips
  `.import`/`.uid` files when building `outputs`. All terrain assets are
  unchanged; `python tools/ww1_art/verify_terrain.py` passes including its
  byte-identical rebuild.
- `game/assets/ww1/terrain/*.json/bin/png/hdr` were not otherwise edited.
  Audio branch was intentionally not merged.

## 2. What is combined in the scene

Scene: `lookdev/integrated_bay/integrated_bay.tscn` +
`lookdev/integrated_bay/integrated_bay_lab.gd`, with
`lookdev/integrated_bay/soldier_poser.gd` (world-space FK + two-bone arm/leg
IK poser) and `lookdev/integrated_bay/render_sheets.gd` (contact-sheet canvas).
Everything is loaded at runtime from the committed assets (no `.import`/`.uid`
files are committed): terrain binary maps and atlases via `Image` → BPTC
`ImageTexture` as in the terrain lab; kit GLBs via `GLTFDocument` with shared
`ORMMaterial3D` materials bound by surface material name from
`trench_kit/manifest.json`; character GLBs via `GLTFDocument` (embedded
textures); weapon GLBs via `GLTFDocument` (relative external PNGs);
British/German FP arms + SMLE as a camera-local view rig.

**Terrain / environment (unchanged from terrain stream):** compiled 128 m patch
(`terrain_patch_128m.*`: 0.5 m 16-bit heightfield, 512² hero/extra splat maps,
256² noise LUT, 129,318-tri render mesh, corridor strip, shadow proxy, apron,
3,766-tri water mesh), opaque 8-layer `terrain_ww1.gdshader`, separate
`water_puddle.gdshader`, 2K `sky_overcast_soil_2k.hdr` overcast sky, identical
sun/fill/fog/volumetric fog/glow/ACES exposure 0.88/contrast 1.15/saturation
0.90 grade and 2048 px 2-split 90 m sun shadows from `trench_bay_lab.gd`.
Lab adds MSAA 2x + FXAA on the viewport (not in terrain lab) for wire/character
edge quality; see measurements.

**Trench kit (89 grounded instances):** every placement uses the committed kit
GLBs plus the shared 9-material palette (JPGs compressed to BPTC in-lab;
`steel` albedo tinted to `(0.60, 0.63, 0.66)` so wire reads as dark iron under
the warm sun rather than brass). Instances are grounded with a runtime sampler
that ray-query-interpolates the corridor strip triangles and falls back to the
heightfield; length-wise pieces use a fitted tangent basis. Contents by area:

- **Bay 2 hero bay (x −4.5…0.6, floor z ≈ 0.9…2.0):** two duckboards
  (`duckboard_2p4_a`, `duckboard_2p4_b_broken`), rear `revet_corrugated_4m`
  tilted −17°, front `revet_timber_4m` tilted +17° (180° yaw), a
  `firestep_boards_3m` step apron, an improvised raised firing platform built
  from two full sandbag-cluster courses + `sandbag_cluster_low_a` top course
  (2× per course) + duckboard deck, parapet cluster stacks flanking a firing
  gap, `sandbag_parados_3m`, `trench_ladder_2p4m`, `crate_grenade_b` with
  `crate_ammo_a` stacked on it, and 4 Mills No.5 (3 on the crates + 1 on the
  platform deck).
- **Bay 1 (x −14.3…−9.2):** `dugout_entrance_a` (moved forward to z = +0.06 so
  its timber portal/corrugated hood sits in front of the chalk wall), duckboard,
  front corrugated revetment, `sandbag_parapet_4m`, `sandbag_parados_3m`,
  ladder, barrel.
- **Traverse 1→2:** `sandbag_pile_a`, `sandbag_cluster_low_a`, single bag.
- **Bay 3 (x 5.3…12.4):** two duckboards, broken corrugated rear revetment,
  timber front revetment, `firestep_boards_3m`, `sandbag_parapet_4m`,
  `sandbag_parados_3m`, ladder, `barrel_a`, `crate_ammo_a`.
- **No Man's Land:** two 4 m wire belts across the frontage with pickets
  (concertina, straight, broken modules), an intentional cleared lane through
  both belts on the Bay 2 → ruin sight line, 10 standalone screw pickets,
  crater-rim debris/rubble on three dry shell holes (`crater_rim_debris_a`,
  `crater_rim_debris_b`, `crater_rim_rubble_a`), shattered/leaning trunks,
  stumps, fallen log, branch tangle, a captured-outpost `sandbag_pile_a` +
  `sandbag_cluster_low_a`, and a broken wire belt on the saddle behind the
  forward figures.
- **Ruined farm strongpoint at z ≈ 30–34 (≈30 m from Bay 2):** two
  `sandbag_parapet_4m` sections in front of a two-`ruin_wall_brick_a` +
  `ruin_wall_corner_b` + `ruin_wall_low_c` + two `ruin_rubble_pile_a` complex,
  `pillbox_embrasure_a` on the shoulder, shattered trunk/branches, and a
  broken/straight/broken wire row in front.

**Characters (5 LOD0 GLBs, posed):** 3 British + 2 German copies of the
committed `*_rifleman_lod0.glb` (34,428 / 32,816 tris; 3 material slots each;
embedded textures shared via cached base-scene duplication so texture memory is
not multiplied by instance count). Poses are generated at load with
`Skeleton3D` local pose rotations computed from world-axis deltas plus analytic
two-bone IK for arms and legs; feet are IK-planted on the ground/duckboard:

| Figure | Role / location | Pose |
|---|---|---|
| British A | on the raised firing platform in Bay 2, yaw toward ruin (27.4°) | standing on duckboard deck, slight torso twist/lean, both feet on deck, SMLE shouldered and aimed over the parapet firing gap |
| British B | Bay 2 duckboards in front of the platform, facing camera | crouched (pelvis dropped 0.30 m, knees bent via leg IK), SMLE held two-handed at high port across the chest |
| British C | NML forward outpost behind sandbag cover (x −0.55, z 20.25), aiming at German B | hunched/advancing aim (pelvis drop 0.24 m, lunge stance, bladed torso, SMLE shouldered) |
| German A | ruined strongpoint (x 13.3, z 31.0), facing Bay 2 | standing/hunched aim over the sandbag parapet toward Allied line, Gewehr 98 shouldered |
| German B | dry crater in NML (x 3.0, z 19.35), aiming at British C | crouched aiming pose (pelvis drop 0.28 m, Gewehr 98 shouldered) |

Each rifle is placed analytically in character space (muzzle/stock/bore
frames and socket data from the weapon manifests) and both hands are solved to
the trigger grip and a fore-end support point; the weapons are not left
floating and no figure is in the rest A-pose.

**Polish branch addition (`lookdev/characters-polish`, not merged):**
`soldier_poser.gd` exposes `apply_weapon_fit_arm(grip_doc, weapon_id, side, xf, pole)`
built on `ik_arm_transform(side, wrist_target, hand_global_rot, pole)`,
`apply_grip_pose(grip_doc, side, pose_name)` and `attached_point(bone, rest_point)`
(used for eye/cheek diagnostics). `grip_poses.json` v3 carries `weapon_fit`
entries for the SMLE No.1 Mk III and Gewehr 98 (hand bone origin `wrist_pos_m`
+ orientation `hand_rot_quat_xyzw` in weapon-local glTF space, pre-solved
finger pose name, and for the right hand a `hand_frame` u/f/n + orientation/
contact diagnostics enforcing the thumb-up handshake grip; see
`docs/lookdev/CHARACTERS_LAB.md`). The lab loads
`res://game/assets/ww1/characters/grip_poses.json` before building the
characters; aiming figures mount the weapon on the posed eye line
(`mount="eye"`, eye rest anchors from the generator; cheek weld via head roll
13 deg, body drop 0.075 m, twist -30 deg, pelvis yaw -10 deg, left clavicle
protraction -16 deg) and `_solve_arms_for_weapon()` places both hands from the
weapon-local fits with model-space poles `(-0.62,-0.78,-0.55)` right /
`(0.45,-0.95,-0.20)` left instead of the earlier hand-direction hints. The
first-person arms rig (`_build_fp_rig`) uses the shared FP helpers in
`soldier_poser.gd` (`fp_model_xf`, `fp_weapon_form`, `apply_fp_grips`): FOV 74,
arms skeleton yaw 180 deg at `(0.0, -1.617, -0.131)` m, weapon Euler
`(2 deg, 7 deg, -7 deg)` with right wrist anchored at camera
`(0.115, -0.135, -0.30)` m, left upperarm shoulder offset `(0.04, 0, -0.17)`
m and camera-space poles `(0.55, -0.80, 0.15)` / `(-0.60, -0.80, -0.10)` so
both forearms enter from the lower corners with elbows out of frame. The
character GLBs in this branch carry detailed sculpted LOD0 hands + nail
plates, longer arms, dedicated 2K FP sleeve + hand atlases, natural-volume FP
sleeves with closed rolled cuffs/keeper strap/brass button, matching thicker
TP sleeves, polished faces, Brodie scrim net, Stahlhelm/boot/webbing detail,
fixed German canister clearance and 1K gear atlas.

**Weapons in context:** SMLE No.1 MkIII on British A/B/C, Gewehr 98 on German
A/B (all LOD0, 26,752 / 29,928 tris); two more LOD0 rifles (SMLE + Gewehr 98)
crossed on the supply crates in Bay 2 for the `weapons_gear` still life; four
Mills No.5 LOD0 grenades (stand/lying on the crates, one on the platform);
`first_person_trench` uses a camera-local British `*_fp_arms.glb` (two arm
material slots: dedicated 2K FP sleeve atlas + dedicated 2K FP hand atlas, see
`CHARACTERS_LAB.md`) posed by the shared FP helpers to the SMLE hip
composition described above (sling hidden).

## 3. Stations (cameras are deterministic; keys 1–8 interactive, Esc quits)

All stations use the same world/environment/asset set; only camera/FOV and the
camera-local FP rig visibility change. `--station=<name>` selects one,
`--shots=<dir>` renders all eight at the current `--width/--height`.

| # | Station | Camera (world metres) / FOV | Intent |
|---:|---|---|---|
| 1 | `inside_trench_bay` | pos `(-4.35, floor+1.70, 1.10)`, target `(0.55, floor+1.36, 1.65)`, 76° | eye-level down Bay 2: corrugated revetment, timber duckboards, raised sandbag/duckboard fire-step with British A aiming, British B crouched at high port, crates + Mills on the step, ladder and firing gap above |
| 2 | `over_the_top` | pos `(-2.95, platform_top+1.72, 1.55)`, target `(13.4, 2.35, 31.0)`, 39° | over British A's shoulder: cleared wire lane, wet/cratered NML, British C and German B skirmishing, ruined farm strongpoint with German A visible at ~30 m |
| 3 | `nml_combat` | pos `(-3.2, ground+1.12, 15.9)`, target `(9.7, 2.55, 24.3)`, 54° | medium-low NML shot: British C advancing/aiming at right, German B crouched by crater debris/tree at left, broken wire mid-ground, ruin strongpoint beyond |
| 4 | `duo_closeup` | pos `(0.95, ground+1.25, 23.9)`, target `(1.20, ground+1.10, 20.0)`, 45° | British C (left) and German B (right) in the same frame 3.5 m apart: held SMLE/G98, uniform/webbing/helmet read, crater debris and distant wire/sandbag stacks |
| 5 | `weapons_gear` | pos `(-3.48, crate_base+0.84, 0.88)`, target `(-3.52, crate_base+0.56, 2.25)`, 60° | close still life: stacked grenade/ammo crates, three Mills No.5 on top, SMLE and Gewehr 98 crossed diagonally across the crate fronts, revetment chalk wall and sandbag platform beside |
| 6 | `first_person_trench` | FP camera `(5.85, ground(5.9,1.5)+1.66, 1.48)`, target `(9.4, eye−0.10, 1.55)`, 74° | first-person view in Bay 3 with the British FP arms + SMLE viewmodel, duckboards, corrugated/timber revetments, ladder, barrel/crate and sandbagged rim |
| 7 | `bay1_dugout` | pos `(-7.85, bay1_floor+2.20, 1.05)`, target `(-10.7, bay1_floor+1.22, 0.85)`, 64° | Bay 1: timber-framed dugout entrance with corrugated hood, wet sump-glossed floor, duckboards, corrugated revetment, barrel, sandbags above |
| 8 | `overview_bay` | pos `(3.8, ground(3.8,−8.8)+6.4, −8.8)`, target `(-0.4, 1.0, 8.5)`, 50° | 12–20 m establishing view over the 30 m trench line: Bay 3 (left), Bay 2 fire-step/British A (centre), Bay 1 dugout (right), wire belts, wet craters, NML skirmish and ruin strongpoint |

## 4. Renders, contact sheets and reports (all outside the repo)

Root: `C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\integrated\`

**1920×1080 PNGs** (`...\1920x1080\`): all eight stations named
`<station>_1920x1080.png` (`inside_trench_bay`, `over_the_top`, `nml_combat`,
`duo_closeup`, `weapons_gear`, `first_person_trench`, `bay1_dugout`,
`overview_bay`), plus `shots_1920x1080.json` (path, dimensions, mean/std luma,
draw calls, primitives, save error).

**1600×900 PNGs** (`...\1600x900\`): the same eight stations named
`<station>_1600x900.png`, plus `shots_1600x900.json`.

**Polish-branch re-renders (2026-12-27, outside repo):**
- iteration 3 (grip presets, faces, gear maps): `C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\characters\polish\integrated\1920x1080\<station>_1920x1080.png` (all eight stations).
- iteration 4 (weapon-fit grips + detailed hands + two-arm FP rig): `C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\characters\polish\integrated_v4\1920x1080\<station>_1920x1080.png` (all eight stations).
- iteration 5 (hand sculpt + 2K skin, re-solved fits, snug rolled cuffs/sleeve wear, welded smooth FP arms): `C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\characters\polish\integrated_v5\1920x1080\<station>_1920x1080.png`.
- iteration 6 (thumb-up right-hand solve, natural-volume FP sleeves with dedicated 2K sleeve atlas + closed rolled cuffs/strap/brass button, thicker TP sleeves, eye-line aiming stance): `C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\characters\polish\integrated_v6\1920x1080\<station>_1920x1080.png` and `...\integrated_v6\1600x900\<station>_1600x900.png` (all eight stations at both sizes; current best set - `first_person_trench` uses FOV 74, the rebuilt FP arms/sleeve atlas and SMLE fit; aiming figures use the eye-line mount + head roll). The `integrated` report numbers and bench above describe the original `lookdev/integrated-bay` assets (the v6 `first_person_trench` station reports 262 draw calls / 1,021,175 primitives at 1920x1080).

All 16 PNGs were reopened after rendering; every image is non-blank
(luma mean 0.23–0.62, std 0.08–0.29), exact requested dimensions, 1.2–3.3 MB.
No white/untextured material surfaces were seen in visual inspection.

**Contact sheets** (`...\sheets\`, labelled, not committed):
- `sheet_key_6_stations_2560x1440.png` — 2×3 grid of the six key stations
  (`inside_trench_bay`, `over_the_top`, `nml_combat`, `duo_closeup`,
  `weapons_gear`, `first_person_trench`) + footer notes.
- `sheet_key_6_stations_1920x1080.png` — same 2×3 key grid at 1920×1080.
- `sheet_all_8_stations_2560x1440.png` — 3×3 grid of all eight stations plus a
  scene-inventory cell.

**Bench JSONs** (`...\bench\<station>_1920x1080.json`): 24 warm-up + 150
measured frames per station, vsync off, `Engine.max_fps = 0`, single station
per process, clean quit.

Debug/iteration images and debug cameras remain only under `...\_iter\` and
`...\probe_tmp\` (temp, not committed). No `.import`, `.uid`, `.godot` or
screenshot artefact is committed.

## 5. Measured performance (GTX 1070 Ti, Godot 4.8 Forward+, 1920×1080)

Method identical to the terrain lab: frame delta between
`RenderingServer.frame_post_draw` signals (end-to-end present throughput, not
GPU timestamp queries), 150 frames after 24 warm-up frames, vsync disabled.
MSAA 2x + FXAA are enabled in this lab (the terrain lab alone was 5.08–6.57 ms
avg at 1080p). Shared machine; treat absolute ms as ±10–20% drift.

| Station (1920×1080) | avg ms | median | p95 | p99 | max | avg fps | draw calls | primitives | objects |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `inside_trench_bay` | 6.265 | 6.216 | 7.051 | 7.230 | 7.439 | 159.6 | 390 | 1,393,393 | 551 |
| `over_the_top` | 5.237 | 5.194 | 5.681 | 5.813 | 9.874 | 191.0 | 280 | 987,451 | 335 |
| `nml_combat` | 5.662 | 5.594 | 6.446 | 6.780 | 8.784 | 176.6 | 332 | 1,233,270 | 448 |
| `duo_closeup` | 4.460 | 4.460 | 4.923 | 5.031 | 5.138 | 224.2 | 339 | 1,335,118 | 512 |
| `weapons_gear` | 6.490 | 6.414 | 7.313 | 7.762 | 8.207 | 154.1 | 321 | 1,373,633 | 446 |
| `first_person_trench` | 5.551 | 5.518 | 6.057 | 6.157 | 6.369 | 180.2 | 256 | 1,021,850 | 370 |
| `bay1_dugout` | 5.962 | 5.885 | 6.572 | 6.726 | 6.848 | 167.7 | 44 | 243,256 | 44 |
| `overview_bay` | 8.640 | 8.552 | 9.503 | 9.677 | 10.054 | 115.7 | 379 | 1,357,526 | 559 |

Constant across stations: **video memory 570.8 MB, texture memory 497.2 MB,
buffer memory 38.5 MB**. Scene inventory: **89 kit instances, 5 characters,
7 free-standing weapon props** (2 crossed rifles + 4 Mills + 1 extra Mills; the
five held rifles are children of their soldiers) plus the FP rig.

Comparison with binding standards (`docs/design/ww1_standards.json`):

| Budget | Standard | Measured | Verdict |
|---|---|---|---|
| GPU typical total | ≤13.5 ms | 4.46–8.64 ms avg (worst `overview_bay`) | within budget in this lab |
| Frame avg / p95 / p99 | ≤16.67 / ≤18.5 / ≤33 ms | 4.46–8.64 / 4.92–9.50 / 5.03–9.68 ms | within budget |
| Draw calls main / total | ≤200 / ≤800 avg, ≤1,100 peak | 44–390 reported total | total within budget; **main-pass split not measured** (reported metric includes shadow/aux passes) |
| Primitives avg / peak | ≤1.5M / ≤2.2M | 0.24–1.39M | within budget (all LOD0; no LOD culling used) |
| Video memory | ≤1.5 GB | 570.8 MB | within budget, but ~2.5× terrain-only lab (231 MB) because runtime GLTF character/weapon textures are not VRAM-compressed |
| Scene objects | ≤2,500 | 44–559 | within budget |
| Shadow triangles | ≤250k | terrain proxy 32,260 + strip 9,348 + kit/characters/weapons all cast; not separately counted | likely within budget, unmeasured split |

Caveats: numbers are whole-lab frame times for one static scene on a shared
machine; no gameplay, particles, decals, animation, audio, collision, or
streaming. `msaa_3d = MSAA_2X` + FXAA adds cost over the terrain lab baseline.
No LOD1/LOD2 were swapped for the far German figure/weapon or far kit; all
hero assets render LOD0. That is fine on this reference GPU but not a final
LOD/streaming policy.

## 6. Visual review (inspected at 1920×1080 and 1600×900)

**What reads cohesive**

- The overcast HDRI light, warm low sun, cool fill, depth/height/volumetric
  fog, ACES exposure 0.88 and grade unify all four streams; kit timber/
  corrugated/brick, character khaki/feldgrau/webbing, weapon walnut/blued
  steel and terrain chalk/mud sit in one muted earth palette. The lab edits
  only the steel albedo tint; no per-stream relighting was needed.
- `duo_closeup` and the two `nml_combat` figures read as a plausible WW1
  firefight tableau: SMLE/Gewehr 98 bores aimed at each other, shouldered
  butt/cheek positions, bent knees/boots planted on terrain, correct side
  slings (hidden in FP), webbing/packs/helmets readable, no rest-pose A-pose
  and no floating weapons.
- `over_the_top` is the best combined shot: British A's back/helmet/rifle
  in the left foreground, a cleared wire lane, wet/cratered NML, B/C
  skirmishing mid-ground, and the ruin strongpoint + German A visible at
  ~30 m centre. The foreground-to-horizon layers make the scene feel like a
  place rather than isolated assets on a plane.
- `first_person_trench` works: the committed British FP arms + SMLE hip
  composition (FOV 74) sits inside Bay 3 with revetments, duckboards, ladder
  and sandbagged rim. Both arms are posed from the SMLE `weapon_fit` solve via
  the shared `soldier_poser.gd` FP helpers (`fp_model_xf`/`fp_weapon_form`/
  `apply_fp_grips`, left shoulder offset forward, poles below frame): the
  right hand reads thumb-up on the stock wrist with the index finger pad on
  the trigger and the left hand cups the fore-end ahead of the magazine; both
  sleeves (dedicated smooth FP lofts with adult male volume, folds, seam
  ridge, closed rolled cuffs + keeper strap + brass button, dedicated 2K
  sleeve atlas with wool-serge weave/dirt/damp) enter from the lower corners
  without dominating the frame, and the FP hand uses its dedicated 2K atlas
  with the hand sculpt/nails. Aiming figures (British A/C, German A/B) use
  the eye-line mount with cheek weld/head roll and new arm poles; British B's
  high-port retains the shoulder-anchor mount with the thicker sleeves.
- `inside_trench_bay` connects revetted walls, duckboards, raised firing
  platform with British A, crouched British B, ladder, sandbag stacks and
  crates/Mills in one readable interior.
- `bay1_dugout` proves the dugout/timber/corrugated/wet-floor kit pieces
  integrate with the terrain sump and corridor strip; `overview_bay` shows the
  whole 30 m line + NML + ruin in one frame.

**Weakest points / honest gaps**

1. **Sandbags are the weakest repeated module in close-up.** In
   `inside_trench_bay`, `weapons_gear` and `nml_combat` the stacked bags read
   as smooth rounded loaves/pillows, not crisp stitched hessian. On the
   improvised firing platform they look like a pile of sacks; stacking three
   courses to clear the 2.3 m-deep bay parapet exaggerates this. The sandbag
   parapet/parados runs in Bay 1/3 are more convincing at distance.
2. **Characters/hands are improved but still stylised, not photoreal.**
   Faces are low-poly heads with painted eyes/hair; iteration 6 re-solves the
   right-hand trigger grips from an explicit thumb-up handshake frame (SMLE:
   thumb-up dot 0.957 / palm-inward 0.974 / finger-forward 0.983; G98:
   0.964 / 0.985 / 0.979; index pad on trigger -0.37/-0.73 mm; thumb tip
   wrapped over top-left) and adds anatomical hand sculpt (knuckles, tapered
   phalanges, creases, palm pads), conformed nails + cuticle/under-nail dirt,
   2K skin maps, dedicated smooth FP sleeves with adult volume/rolled cuffs/
   2K sleeve atlas, and eye-line aiming stance (cheek-to-comb gap 3-6 mm,
   zero sight-line error, dropped elbow poles). Remaining: the left palm heel
   still floats ~16-19 mm off the narrow fore-end and the right palm-centre
   landmark 3.3-4.5 mm off the rounded stock shoulder; support vertices sink
   up to -2.2/-3.1 mm and right-hand -1.8/-2.6 mm; the right index MCP is
   nearly straight while PIP/DIP flex onto the trigger, the rigid 53-bone rig
   has no wrist joint (large measured wrist-bend angles hidden by cuffs), and
   the right elbow remains somewhat forward (z +0.24 m, 5 cm below shoulder).
   British B's high-port SMLE crosses the frame prominently; British C/German
   B stand/duel in fairly open ground in `over_the_top`. All poses are static
   one-off IK poses — no animation clips, cloth, facial or breathing motion.
3. **Manifest support-hand socket not used directly.** The weapon manifest
   `left_hand_grip` (`z = −0.43` SMLE / `−0.455` G98) is still beyond the
   lengthened 0.55 m shoulder-to-wrist reach of this rig while the butt is
   shouldered; the physical support-hand solve sits at `z ≈ −0.312` (SMLE,
   ahead of the protruding magazine) and `−0.222` (G98) with `weapon_fit`
   wrist transforms, not at the manifest socket. This needs an updated socket
   contract (or a dedicated support-hand socket) in Gate 2.
4. **Terrain/material streaks.** The terrain stream's steep-face/planar
   projection leaves visible smeared wood-grain-like streaks on slopes and
   foreground mud (most obvious bottom-right of `nml_combat`/`overview_bay`
   and on the Bay 1 floor). This is inherited, not introduced here, but it is
   conspicuous in wide shots.
5. **Revetments are approximations.** 4 m panels are vertical-rigid and leaned
   ±17° to follow the chalk wall; their ends bury into or stand slightly off
   the curved wall. The interior floor still reads as raw rock between the
   narrow revetment strips in Bay 1.
6. **Dugout entrance** in Bay 1 was moved forward so its timber portal and
   corrugated hood sit in front of the uncarved chalk wall; the doorway is a
   dark terrain-backed void rather than a modelled interior, and the portal
   protrudes ~0.5 m into the trench.
7. **Wire** reads as dark barbed obstacle lines at 3–20 m, but up close coils
   are spring-like and sparse; the cleared firing lane is an art-directed
   compromise so the ruin/German A are visible.
8. **Crater rim debris rings** are rigid concentric modules placed at median
   rim height; on sloped real craters small parts float/sink rather than
   conforming.
9. **`weapons_gear` is a staged display**, not a natural in-world moment:
   crossed SMLE/G98 on crates + three Mills. It has sandbags, wet timber and
   chalk wall context but no visible water in that framing (water/wet craters
   appear in other stations). Rifle butts are slightly cropped at the bottom.
10. **German A and ruin at 30 m are small.** He is visible as a figure against
    the brick wall in `over_the_top`/`overview_bay` but only ~50 px tall at
    1080p; the ruin strongpoint is cramped on the terrace between two flooded
    craters. More ruined-wall mass / a German trench line at 35–50 m would
    read stronger.
11. **FP hands:** left hand is mostly hidden behind the fore-end from the
    viewmodel angle; right hand is large/pale with straight fingers. Finger
    curl/grip poses and dedicated FP texture tuning remain open.
12. **Performance/VRAM not final:** all LOD0, no LOD/impostor policy; 497 MB
    texture memory from uncompressed runtime GLTF images (terrain lab was
    ~166 MB). Main-pass vs shadow-pass draw-call split not measured. No
    streaming/chunk merging (kit is 89 individual nodes, 44–390 total draws).
13. **No collision/parity work:** all placement is visual; terrain/kit
    colliders and traversal are untouched.

**What still blocks Gate 1 sign-off**

- Blind review at 1080p and art-direction sign-off; the weakest visual reads
  (sandbags, faces/hands, floor streaks, dugout void) are still below the
  "grounded realistic" bar.
- Authored hand/grip finger poses and a fix for the support-hand socket
  mismatch; at least basic idle/aim/crouch animation clips with AnimationTree
  timing rather than static solved poses.
- Sandbag/wire hero-mesh improvement pass (the other streams explicitly list
  this too) and crater-rim piece conformity.
- Terrain material cleanup for steep-face/foreground streaks and real
  collision/parity for the hero bay.
- Imported/VRAM-compressed asset path (or compressed runtime textures) plus
  merged/MultiMesh kit chunks and real LOD/visibility policy; main vs shadow
  draw-call split instrumentation.
- Full gameplay-scene integration (controller/HUD/audio/FX) and Gate 2/3 hero
  and Rifle Feel Lab benchmarks; Gate 1 cannot be signed off from a look-dev
  lab alone.

## 7. Commands (regenerate / verify)

Run from the repo root (worktree `D:\Users\Andrew\Documents\Janus\.worktrees\lookdev-integration`);
`$GODOT = C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe`.

```powershell
# 0) One-time HDRI import for the sky (generates gitignored .import/.godot).
#    The lab falls back to the procedural overcast sky if the HDR is not imported.
& $GODOT --headless --path . --import --quit

# 1) Render all 8 stations at 1920x1080 and 1600x900 (output outside repo)
& $GODOT --path . res://lookdev/integrated_bay/integrated_bay.tscn -- `
  --shots=C:/Users/Andrew/AppData/Local/Temp/opencode/lookdev-shots/integrated/1920x1080 --width=1920 --height=1080
& $GODOT --path . res://lookdev/integrated_bay/integrated_bay.tscn -- `
  --shots=C:/Users/Andrew/AppData/Local/Temp/opencode/lookdev-shots/integrated/1600x900 --width=1600 --height=900

# Single station / interactive / debug camera
& $GODOT --path . res://lookdev/integrated_bay/integrated_bay.tscn -- --station=duo_closeup --width=1920 --height=1080 --shot=<out.png>
& $GODOT --path . res://lookdev/integrated_bay/integrated_bay.tscn
& $GODOT --path . res://lookdev/integrated_bay/integrated_bay.tscn -- --station=over_the_top --cam=-2.95,3.4,1.55,13.4,2.35,31.0 --fov=39 --shot=<out.png>

# 2) Bounded 150-frame bench per station (vsync off, quits)
& $GODOT --path . res://lookdev/integrated_bay/integrated_bay.tscn -- `
  --station=over_the_top --width=1920 --height=1080 --frames=150 --warmup=24 `
  --bench=C:/Users/Andrew/AppData/Local/Temp/opencode/lookdev-shots/integrated/bench/over_the_top_1920x1080.json
# Debug toggles: --chars=0 --kit=0 --fp=0 --verbose

# 3) Contact sheets (needs a real window; do NOT pass --headless, SubViewport image is null headless)
& $GODOT --path . -s res://lookdev/integrated_bay/render_sheets.gd -- `
  --shots=C:/Users/Andrew/AppData/Local/Temp/opencode/lookdev-shots/integrated/1920x1080 `
  --out=C:/Users/Andrew/AppData/Local/Temp/opencode/lookdev-shots/integrated/sheets --res=1920x1080

# 4) Validators. The import step above creates gitignored .import/.uid sidecars under
#    game/assets/ww1; validate_trench_kit.py rejects stray files in its dir, so clean
#    those generated sidecars before running validators (never commit them).
Get-ChildItem game/assets/ww1 -Recurse -Include *.import,*.uid -File | Remove-Item -Force
python tools/dev.py verify
python tools/ww1_art/verify_terrain.py
python tools/ww1_art/validate_trench_kit.py
python tools/ww1_art/validate_ww1_characters.py
python tools/ww1_art/validate_assets.py
```

The scene also uses no new runtime dependency, paid/cloud service, or network
access; the only authoring tools remain Python stdlib and Godot 4.8 (with
the stream Blender tools unchanged).
