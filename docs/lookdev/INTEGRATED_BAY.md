# Gate 1 Integrated Bay — Terrain + Trench Kit + Characters + Weapons

**Status:** Gate 1 look-dev integration on branch `lookdev/integrated-bay`
(2026-12-27), **not signed off**. This lab shows the polish versions of the
four WW1 look-dev streams together in one Godot 4.8 Forward+ scene so cohesion
and hand/weapon contact can be judged. It is a look-dev lab, not a mission
scene, not a performance gate for the full game, and not a replacement for
blind review or Gate 2/3. No WW2 content, tests, runtime UI or
`project.godot` were modified.

**Branch:** `lookdev/integrated-bay` (worktree `.worktrees/lookdev-integration`,
based on `main` @ `6a1ec96`). Not pushed or merged to `main`.

## 1. Branch merges and conflict resolution

| Merged branch | Commit | Integration |
|---|---|---|
| `lookdev/terrain-polish` | `8fa66e4` | merged via `6e100e3`; polished terrain shader source, 512² noise LUT, regenerated compiled patch, strip/apron seam fixes |
| `lookdev/kit-polish` | `87d27bd` | fast-forward from `784a870`; 42-module kit incl. `debris_scatter_a/b`, polished sandbags/wire/revetments/ruins/trees/dugout |
| `lookdev/characters-polish` | `4dccddd` | merged via `6bf0a6c`; grip presets (`grip_poses.json`), polished faces/gear/1K gear maps, updated GLBs + FP arms |

Original stream merges (`lookdev/terrain-lab` `eedb2d5`, `lookdev/trench-kit`
`5564327`, `lookdev/characters` `0eb99db`, `lookdev/weapons` `a7b3f94` plus
the `fetch_cc0_textures.py` split into `fetch_character_textures.py` and the
terrain manifest `.import` cleanup) are unchanged from the first integrated
commit `784a870`.

Polish merge resolution:

- `docs/context/CHANGE_MAP.md` and `docs/context/CURRENT_STATE.md` conflicted
  in text (both polish branches edited the same Gate 1 bullets). Resolved by
  keeping all three streams' polish notes: terrain 512 LUT/projection fixes,
  42-module kit + debris scatter, character grip presets/faces/gear.
  `docs/lookdev/INTEGRATED_BAY.md` carried an auto-merged stale "not merged"
  terrain section; this document was rewritten for the merged, final state.
- `lookdev/integrated_bay/integrated_bay_lab.gd` kept the terrain branch's
  512² `noise.bin` LUT load alongside the kit/character/weapon code.
- All asset manifests/PROVENANCE came from their polish branch unchanged; the
  full validator set passed right after each merge.
- Audio branch was intentionally not merged.

Integration commits after the merges:

- `2e75e64` — restage polished bay, character skinning artifact fix, oriented
  hand-grip IK.
- `857f69e` — hand-reach diagnostics, diagnostic contact sheet, station
  staging refinements.

## 2. What is combined in the scene

Scene: `lookdev/integrated_bay/integrated_bay.tscn` +
`lookdev/integrated_bay/integrated_bay_lab.gd`, with
`lookdev/integrated_bay/soldier_poser.gd` (world-space FK + two-bone
arm/leg IK poser with oriented hand grips) and
`lookdev/integrated_bay/render_sheets.gd` (contact-sheet canvas).
Everything is loaded at runtime from the committed assets (no `.import`/`.uid`
committed): terrain binary maps and atlases via `Image` → BPTC
`ImageTexture`; kit GLBs via `GLTFDocument` with shared `ORMMaterial3D`
materials bound by surface material name from `trench_kit/manifest.json`;
character GLBs via `GLTFDocument`; weapon GLBs via `GLTFDocument`; British FP
arms + SMLE as a camera-local view rig.

**Terrain (polished):** compiled 128 m patch (`terrain_patch_128m.*`): 0.5 m
16-bit heightfield, 512² hero/extra splat maps, 512² noise LUT, 129,318-tri
render mesh, corridor strip, shadow proxy, apron, water mesh. The opaque
8-layer `terrain_ww1.gdshader` now picks a single planar chart per fragment
with a hard ≈50° wall switch (no per-pixel UV blending), uses CC0 clay
`excavated_soil_wall` for trench walls, a 512² detail normal/breakup/wet LUT
(same 8-fetch budget), eroded crater rims with sparse pool/stubble detail,
haze-blended apron horizon and tapered strip normals. Overcast HDRI sky,
same sun/fill/fog/volumetric fog/glow, ACES exposure 0.88 / contrast 1.15 /
saturation 0.90 grade and 2048 px 2-split 90 m sun shadows. Lab enables
MSAA 2x + FXAA for wire/character edge quality.

**Trench kit (42 modules, 100 grounded instances):** every placement uses the
committed polished kit GLBs plus the shared 9-material CC0 palette (JPGs
compressed to BPTC in-lab; `steel` albedo tinted to `(0.60, 0.63, 0.66)` so
wire reads as dark iron). Instances are grounded with a runtime sampler that
ray-query-interpolates the corridor strip triangles and falls back to the
heightfield; length-wise pieces use a fitted tangent basis.

- **Bay 2 hero bay (x −4.5…0.6, floor z ≈ 0.9…2.0):** two duckboards, rear
  `revet_corrugated_4m` tilted −17°, front `revet_timber_4m` tilted +17°,
  `firestep_boards_3m` fire step apron, raised firing platform built from
  **three staggered courses of `sandbag_cluster_parapet_a/b`** (2× per course,
  spaced 0.325 m, no inter-course gap) + `duckboard_2p4_a` deck, parapet
  cluster stacks flanking the firing gap, `sandbag_parados_3m`,
  `trench_ladder_2p4m`, `crate_grenade_b` with `crate_ammo_a` stacked on it
  (tops updated to the polished crate heights), **5 Mills No.5** (3 on the
  ammo crate, 1 on the platform deck, 1 on the fire-step deck beside the
  crossed rifles), and the SMLE + Gewehr 98 crossed full-length on the
  fire-step deck.
- **Bay 1 (x −14.3…−9.2):** polished `dugout_entrance_a` (timber portal,
  corrugated hood/flaps and roof, moved forward to z = +0.06 in front of the
  chalk wall), duckboard, front corrugated revetment, `sandbag_parapet_4m`,
  `sandbag_parados_3m`, ladder, barrel, debris scatter on the wet floor.
- **Traverse 1→2, Bay 3:** as before plus polished kit; Bay 3 keeps two
  duckboards, broken corrugated rear revetment, timber front revetment,
  fire-step boards, parapet/parados, ladder, barrel and ammo crate.
- **No Man's Land:** polished 4 m wire belts, pickets, cleared firing lane,
  crater-rim debris on three dry shell holes, shattered/leaning trunks,
  stumps, fallen log, branch tangle, captured-outpost sandbags, broken belt on
  the saddle, plus **11 `debris_scatter_a/b` instances** grounded around
  crater rims, NML, ruin feet, and the Bay 1 wet floor.
- **Ruined farm strongpoint (moved z −3 m, now z ≈ 27–31, ≈24–28 m from
  Bay 2):** two `sandbag_parapet_4m` sections, two `ruin_wall_brick_a`,
  `ruin_wall_corner_b`, `ruin_wall_low_c`, two `ruin_rubble_pile_a`,
  `pillbox_embrasure_a`, shattered trunk/branches, and a broken/straight/
  broken wire row in front. The whole complex was pulled 3 m toward the bay
  so the ruin and German A read larger in `over_the_top`.

**Characters (5 LOD0 GLBs, posed):** 3 British + 2 German copies of the
polished `*_rifleman_lod0.glb` (faces, Brodie scrim/Stahlhelm, boots/webbing,
1K gear atlas, grip poses applied). Poses are generated at load with
`Skeleton3D` local rotations from world-axis deltas plus analytic two-bone IK
for arms/legs; feet are IK-planted on ground/duckboard/platform:

| Figure | Role / location | Pose |
|---|---|---|
| British A | raised firing platform in Bay 2, yaw to ruin (27.4°) | standing on duckboard deck, slight torso twist/lean, SMLE shouldered and aimed over the parapet firing gap |
| British B | Bay 2 duckboards in front of the platform, facing camera | crouched, SMLE held two-handed at high port |
| British C | NML forward outpost (`x −0.55, z 20.25`), aiming at German B | hunched advancing aim, SMLE shouldered |
| German A | outpost line ahead of the ruin (`x 11.8, z 25.5`), facing Bay 2 | standing/hunched aim, Gewehr 98 shouldered; now visible clear of the ruin wall at ≈26 m |
| German B | dry crater in NML (`x 3.0, z 19.35`), aiming at British C | crouched aiming pose, Gewehr 98 shouldered |

All five are posed with both hands solved to weapon-local contact frames and
finger curl presets applied from
`game/assets/ww1/characters/grip_poses.json` (`rifle_right_grip`,
`rifle_left_support`; FP `fp_rifle_grip`). Slings are hidden on held rifles.

**Weapons in context:** SMLE No.1 MkIII on British A/B/C, Gewehr 98 on German
A/B (all LOD0, 26,752 / 29,928 tris); two more LOD0 rifles crossed on the
Bay 2 fire-step deck; five Mills No.5 LOD0 grenades; `first_person_trench`
uses the camera-local British `*_fp_arms.glb` posed by the same IK solver to
the SMLE hip composition (camera `(5.85, ground+1.66, 1.48)` looking
`(9.4, eye−0.10, 1.55)`, 72°).

## 3. Hand contact, oriented IK and skinning fix

**Oriented two-bone arm IK (`soldier_poser.gd`):**
`ik_arm_oriented(side, wrist_target, finger_dir, palm_normal, pole)` solves
the arm chain and then sets the hand override basis explicitly from the
weapon-local contact frame: `y = normalized(finger_dir)`,
`z = orthogonalized(palm_normal)`, `x = y × z`. Both hands use the character
rest convention verified by probing: local +Y points wrist→knuckles, local +Z
is the palm normal, local +X is the radial/thumb side on the right hand and
the ulnar/pinky side on the left.

Weapon-local contact frames (`_hand_grip_offsets`):
right hand palm on the stock wrist `grip_contact` SMLE `(0.017, −0.037,
0.070)`, Gewehr 98 `(0.016, −0.038, 0.064)`, fingers pointing forward/up,
palm facing the stock; left hand cupped under the fore-end `fore_contact`
SMLE `(−0.004, −0.039, −0.205)`, G98 `(−0.004, −0.039, −0.215)` (FP override
`−0.235`), well ahead of the magazine and within the ≈0.47 m shoulder-to-wrist
reach (the distant manifest `left_hand_grip` socket at z ≈ −0.43/−0.455 is
not used). The wrist target subtracts `fr * palm_y + nr * palm_z` so the palm
surface, not the wrist joint, sits on the contact point. `apply_grip_pose`
then curls all 30 finger bones from the `grip_poses.json` preset.
`--verbose` logs `HAND_REACH`: all five soldiers and the FP rig report
`right_wrist_err_mm=0.00`, `left_wrist_err_mm=0.00`, and no `IK_CLAMP` is
logged.

**Runtime skinning workaround (lab only):** the polished character GLBs have
two skinning defects that show as soon as arms are raised:
1. gear-webbing/pack vertices partly weighted to arm bones stretch into fins;
   `_sanitize_character_gear_weights` remaps gear surface arm-chain
   influences to the torso/spine.
2. uniform triangles bridge torso-weighted and arm-weighted vertices at
   rest-coincident points and stretch into large sheets when the arms lift;
   the same function cuts mixed-dominance uniform faces (720 faces British,
   587 German removed) and recentres surviving weights.

A face-island cleanup trial (removing tiny disconnected islands) was tried and
reverted because it nibbled cloth silhouette; the committed version keeps all
remaining uniform islands. This is a lab workaround — the source GLB weights
should be fixed upstream in the character pipeline before gameplay use.

## 4. Stations (cameras deterministic; keys 1–8 interactive, Esc quits)

All stations share the same world/environment/asset set; only camera/FOV and
the camera-local FP rig visibility change. `--station=<name>` selects one,
`--shots=<dir>` renders all eight at the current `--width/--height`.

| # | Station | Camera (world metres) / FOV | Intent |
|---:|---|---|---|
| 1 | `inside_trench_bay` | pos `(-4.42, bay2_floor+1.84, 1.10)`, target `(0.55, bay2_floor+1.30, 1.65)`, 78° | wider/higher eye-level down Bay 2: corrugated revetment, duckboards, 3-course sandbag/duckboard fire-step with British A aiming, British B at high port, crates + Mills, crossed rifles, ladder and firing gap |
| 2 | `over_the_top` | pos `(-3.05, platform_top+1.72, 1.42)`, target `(13.3, 2.45, 27.9)`, 35.5° | over British A's shoulder: cleared wire lane, wet/cratered NML, British C vs German B, pulled-in ruin strongpoint and German A at ≈26 m (now ≈80–100 px tall at 1080p) |
| 3 | `nml_combat` | pos `(-3.10, ground+1.12, 15.7)`, target `(9.8, 2.65, 23.6)`, 53° | clean foreground NML shot: British C advancing/aiming right, German B crouched by crater/tree centre, broken wire left, ruin strongpoint beyond |
| 4 | `duo_closeup` | pos `(1.05, ground+1.40, 23.6)`, target `(1.22, ground+0.98, 20.0)`, 45° | British C (left) and German B (right) 3.5 m apart, both full-body from boots to helmets with rifles shouldered, gripping; wire and crater debris behind |
| 5 | `weapons_gear` | pos `(-3.42, crate_base+0.90, 0.84)`, target `(-3.53, crate_base+0.50, 2.20)`, 62° | full-length SMLE and Gewehr 98 crossed on the fire-step deck (butts not cropped), five Mills No.5, sandbag wall, revetment/chalk wall and wet floor context |
| 6 | `first_person_trench` | FP camera `(5.85, bay3_eye, 1.48)`, target `(9.4, bay3_eye−0.10, 1.55)`, 72° | first-person view in Bay 3: British FP arms + SMLE, right trigger hand curled around the stock wrist, left sleeve/support hand leading under the fore-end, duckboards, corrugated/timber revetments, ladder, barrel/crate |
| 7 | `bay1_dugout` | pos `(-8.62, ground+2.04, 1.42)`, target `(-10.70, ground+1.02, 0.88)`, 64° | Bay 1: polished timber-lined dugout portal with roof/corrugated flaps, wet sump-glossed floor and puddles, duckboards, barrel, corrugated revetment, sandbags |
| 8 | `overview_bay` | pos `(3.8, ground+6.4, −8.8)`, target `(-0.4, 1.0, 8.5)`, 50° | establishing view over the 30 m trench line: bays 1–3, British A on the fire-step platform, wire belts, wet craters, NML skirmish and pulled-in ruin strongpoint |

## 5. Final outputs (all outside the repo)

Root: `C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\integrated\final\`

- **1920×1080 PNGs:** `final\1920x1080\<station>_1920x1080.png` (all 8) +
  `shots_1920x1080.json`.
- **1600×900 PNGs:** `final\1600x900\<station>_1600x900.png` (all 8).
- **Hand-contact diagnostics:** `final\diagnostics\diag_*.png` (14 close-ups
  at 1920×1080: `british_aim`/`german_aim`/`british_port` × right hand
  side/top, support hand left, both hands top/3q; plus `fp_hands_center` and
  `fp_support_hand`) + `diagnostics_1920x1080.json`. Superseded iteration
  images in `integrated\_diag*` are temp only.
- **Contact sheets:** `final\sheets\`
  - `sheet_key_6_stations_2560x1440.png`
  - `sheet_key_6_stations_1920x1080.png`
  - `sheet_all_8_stations_2560x1440.png`
  - `sheet_hand_diagnostics_2560x1440.png`
- **Bench JSONs:** `final\bench\<station>_1920x1080.json` (24 warm-up + 150
  measured frames, vsync off, one station per process).

All 16 station renders and 14 diagnostics were checked programmatically for
exact dimensions and non-blank content (station mean luma 0.194–0.577, std
0.094–0.283; diagnostics mean luma 0.166–0.324; all files ≈1.4–3.2 MB). The
four sheets were reopened and verified at 2560×1440 / 1920×1080 with
`err=0`. No `.import`, `.uid`, `.godot`, screenshot or probe artefact is
committed; temp iteration folders remain under `integrated\_iter*`,
`_diag*`, `probe_tmp` (outside repo).

## 6. Measured performance (GTX 1070 Ti, Godot 4.8 Forward+, 1920×1080)

Method: frame delta between `RenderingServer.frame_post_draw` signals
(end-to-end present throughput, not GPU timestamp queries), 150 frames after
24 warm-up frames, vsync disabled, MSAA 2x + FXAA enabled. Shared machine;
treat absolute ms as ±10–20% drift.

| Station (1920×1080) | avg ms | median | p95 | p99 | max | avg fps | draw calls | primitives | objects |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `inside_trench_bay` | 6.162 | 6.098 | 7.019 | 7.594 | 7.671 | 162.3 | 469 | 1,424,167 | 671 |
| `over_the_top` | 5.137 | 5.091 | 6.056 | 6.112 | 6.166 | 194.7 | 323 | 988,510 | 409 |
| `nml_combat` | 5.554 | 5.482 | 6.394 | 6.774 | 7.127 | 180.0 | 387 | 1,255,926 | 534 |
| `duo_closeup` | 4.958 | 4.784 | 5.795 | 6.061 | 6.083 | 201.7 | 381 | 1,337,444 | 583 |
| `weapons_gear` | 6.433 | 6.360 | 7.319 | 7.529 | 8.086 | 155.5 | 412 | 1,457,495 | 558 |
| `first_person_trench` | 5.346 | 5.264 | 6.230 | 6.359 | 6.409 | 187.1 | 284 | 1,030,335 | 436 |
| `bay1_dugout` | 5.992 | 5.903 | 6.884 | 7.023 | 7.254 | 166.9 | 53 | 244,162 | 53 |
| `overview_bay` | 8.840 | 8.669 | 9.745 | 9.971 | 10.123 | 113.1 | 431 | 1,369,422 | 659 |

Constant across stations: **video memory 588.5 MB, texture memory 514.0 MB,
buffer memory 39.4 MB** (baseline 570.8 / 497.2 / 38.5 MB; the increase is the
polished 1K character gear maps, regenerated terrain atlases/LUT and the
42-module kit). Scene inventory from the bench JSON: **100 kit instances,
5 characters, 7 free-standing weapon props** (2 crossed rifles + 5 Mills; the
five held rifles are children of their soldiers) plus the FP rig.

Comparison with binding standards (`docs/design/ww1_standards.json`):

| Budget | Standard | Measured | Verdict |
|---|---|---|---|
| GPU typical total | ≤13.5 ms | 4.96–8.84 ms avg (worst `overview_bay`) | within budget in this lab |
| Frame avg / p95 / p99 | ≤16.67 / ≤18.5 / ≤33 ms | 4.96–8.84 / 5.80–9.75 / 6.06–9.97 ms | within budget |
| Draw calls main / total | ≤200 / ≤800 avg, ≤1,100 peak | 53–469 reported total | total within budget; **main-pass split not measured** |
| Primitives avg / peak | ≤1.5M / ≤2.2M | 0.24–1.46M | within budget (all LOD0) |
| Video memory | ≤1.5 GB | 588.5 MB | within budget; runtime GLTF images are not VRAM-compressed |
| Scene objects | ≤2,500 | 53–671 | within budget |
| Shadow triangles | ≤250k | terrain proxy 32,260 + strip 9,348 + kit/characters/weapons all cast; split unmeasured | likely within budget |

Caveats: static single scene, no gameplay/particles/animation/audio/collision/
streaming; all hero assets render LOD0; no LOD/visibility policy yet.

## 7. Visual review (inspected at 1920×1080 and 1600×900)

**Improvements over the `784a870` baseline**

- **Terrain:** no foreground chevron/smear streaks in `nml_combat` /
  `overview_bay`; trench walls read as damp churned earth/clay rather than
  pale rock slabs; wet shell pools/craters and hazy horizon seams are much
  better; `duo_closeup` no longer has the bright white strip at bottom-left.
- **Kit:** sandbags have burlap texture/stitching, wire is denser and
  darker iron, revetments look weathered timber/corrugated steel, ruins read
  as brick with broken silhouette; dugout entrance has a timber portal,
  corrugated roof/flaps; `debris_scatter_a/b` adds grounded clutter in NML,
  ruin feet and Bay 1 floor. Platform is three clean full sandbag courses with
  no gaps; crates/Mills/deck sit flush.
- **Characters:** distinct faces, Brodie scrim net, gear/webbing/boot detail,
  fixed German canister clearance, 1K gear maps; fingers now curl into grips
  via `grip_poses.json`; oriented IK keeps the right palm on the stock wrist
  with fingers wrapped around and the left palm cupped under the fore-end
  (see diagnostics). The uniform slab/fin artifacts from raising arms are
  gone after the skinning workaround.
- **Composition/restage:** `over_the_top` now has the ruin ≈100 px and German
  A clearly visible ≈80–100 px at 1080p in front of the ruin wall; pulled z
  −3 m helps `nml_combat`/`overview_bay` too. `nml_combat` has clean
  foreground and both combattants readable. `duo_closeup` shows both full
  bodies 3.5 m apart with no cut feet and less empty sky. `weapons_gear`
  shows full-length SMLE/G98 with butts intact, five Mills, sandbag/revet/wet
  floor context. `inside_trench_bay` is wider/higher with the whole platform
  in frame. `first_person_trench` shows the right grip hand and left support
  sleeve/fore-end with natural scale and no giant pale hand. `bay1_dugout`
  shows the new timber-lined portal/roof/flaps, wet sump puddles and
  duckboards. `overview_bay` reads as a coherent trench line/NML/ruin with
  clean horizon.

**Honest remaining weak points / gaps**

1. **Hands are still stylised at diagnostic close range.** The low-poly
   hand/finger geometry (~1.7k tris) reads wrapped and contacting, but knuckle
   silhouettes are blocky, the right index finger is not clearly separated
   onto the trigger, and the left fingers are partly buried in the fore-end.
   No palm/finger interpenetration was seen in the inspected diagnostics. The
   FP left hand is still mostly hidden behind the fore-end/sleeve from the
   firing angle; only the sleeve and part of the hand read.
2. **Skinning workaround is not a source fix.** The bridge-face cut hides
   stretched uniform sheets by deleting mixed-weight faces at runtime in this
   lab; the character generator should produce clean torso/sleeve separation
   and gear weights upstream. Remaining silhouette seams at raised shoulders
   can show on close inspection.
3. **Static staged figures, no animation.** No idle/aim/recoil/crouch clips,
   cloth, facial or breathing motion; hands/poses are a single solved pose
   per figure. Gate 2 needs AnimationTree/IK with pure-rules timing.
4. **Sandbags/revetments/ruins remain game-stylised close up.** Sandbags are
   still somewhat smooth rounded loaves without crisp hessian stitching/dirt
   variation at 2 m; revetment panels are rigid/leaned and their ends bury or
   stand off the curved wall; ruin walls are flat slabs with simple brick
   texture.
5. **`bay1_dugout` interior is still dark.** The timber portal/roof/flaps
   read now, but the doorway behind them is a dark terrain-backed void, not a
   modelled lit interior; wet sump puddles/duckboards carry the shot.
6. **`weapons_gear` is still a staged display** (two rifles crossed on the
   fire-step deck); the two rifles intersect each other and only lean against
   the crates by composition, not physically. It reads as an armoury vignette
   rather than a natural moment.
7. **Wire, crater debris and water:** wire coils remain spring-like up close;
   crater-rim modules are rigid rings that can float/sink on slopes; water is
   a simple wet sheen/pool shader rather than modelled mud/water; the cleared
   firing lane is an art-directed compromise for the ruin sightline.
8. **`over_the_top` German A is still smallish (~80–100 px)** and partly
   overlapped by the ruin/wire; the ruin strongpoint is compact on its terrace.
   More ruin/trench-line mass would read stronger at 1080p.
9. **Performance/VRAM are lab numbers, not final:** all LOD0; 514 MB
   uncompressed runtime texture memory; 53–469 total reported draws with no
   main/shadow split measured; 100 individual kit nodes with no chunk merging;
   no collision, traversal or streaming.
10. **No gameplay/audio/controller integration:** this lab is visual only and
    does not satisfy Gate 1 blind review, Gate 2/3 benchmarks or the Rifle Feel
    Lab.

**What still blocks Gate 1 sign-off:** blind 1080p review and art-direction
sign-off; upstream character skinning cleanup (no runtime face-cutting
workaround); authored hand/grip/trigger detail and FP support-hand visibility;
basic animation/AnimationTree timing; sandbag/ruin/revetment hero detail pass;
dugout interior modelling/lighting; imported/VRAM-compressed asset path +
LOD/chunk/visibility policy with main-shadow draw instrumentation; and full
gameplay-scene integration. Gate 1 cannot be signed off from a look-dev lab
alone.

## 8. Commands (regenerate / verify)

Run from the repo root (worktree
`D:\Users\Andrew\Documents\Janus\.worktrees\lookdev-integration`);
`$GODOT = C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe`.

```powershell
# 0) One-time HDRI import for the sky (generates gitignored .import/.godot;
#    remove generated character texture duplicates and .import/.uid after).
& $GODOT --headless --path . --import --quit

# 1) Final station renders (outside repo)
$root = 'C:/Users/Andrew/AppData/Local/Temp/opencode/lookdev-shots/integrated/final'
& $GODOT --path . res://lookdev/integrated_bay/integrated_bay.tscn -- "--shots=$root/1920x1080" --width=1920 --height=1080
& $GODOT --path . res://lookdev/integrated_bay/integrated_bay.tscn -- "--shots=$root/1600x900" --width=1600 --height=900

# 2) Hand/weapon contact diagnostics (14 PNGs + JSON)
& $GODOT --path . res://lookdev/integrated_bay/integrated_bay.tscn -- "--diagnostics=$root/diagnostics" --width=1920 --height=1080 --verbose

# 3) Contact sheets (needs a real window; do NOT pass --headless, SubViewport image is null headless)
& $GODOT --path . -s res://lookdev/integrated_bay/render_sheets.gd -- `
  "--shots=$root/1920x1080" "--out=$root/sheets" "--res=1920x1080" "--diag=$root/diagnostics"

# Single station / interactive / debug camera
& $GODOT --path . res://lookdev/integrated_bay/integrated_bay.tscn -- --station=duo_closeup --width=1920 --height=1080 --shot=<out.png>
& $GODOT --path . res://lookdev/integrated_bay/integrated_bay.tscn
& $GODOT --path . res://lookdev/integrated_bay/integrated_bay.tscn -- --station=over_the_top --cam=-3.05,3.4,1.42,13.3,2.45,27.9 --fov=35.5 --shot=<out.png>

# 4) Bounded 150-frame bench per station (vsync off, quits) - loop all 8
foreach ($st in 'inside_trench_bay','over_the_top','nml_combat','duo_closeup','weapons_gear','first_person_trench','bay1_dugout','overview_bay') {
  & $GODOT --path . res://lookdev/integrated_bay/integrated_bay.tscn -- `
    "--station=$st" --width=1920 --height=1080 --frames=150 --warmup=24 --bench="$root/bench/${st}_1920x1080.json"
}
# Debug toggles: --chars=0 --kit=0 --fp=0 --verbose

# 5) Clean generated import artefacts (never commit) and validate
Get-ChildItem game/assets/ww1 -Recurse -Include *.import,*.uid -File | Remove-Item -Force
git clean -fd game/assets/ww1/characters   # untracked extracted duplicate textures from Godot import
python tools/ww1_art/verify_terrain.py
python tools/ww1_art/validate_trench_kit.py
python tools/ww1_art/validate_ww1_characters.py
python tools/ww1_art/validate_assets.py
python tools/dev.py verify
```

The scene uses no new runtime dependency, paid/cloud service or network access;
the only authoring tools remain Python stdlib and Godot 4.8 (stream authoring
tools unchanged).
