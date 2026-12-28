# Gate 1 Integrated Bay — Terrain + Trench Kit + Characters + Weapons

**Status:** Gate 1 look-dev integration **v2** on branch `lookdev/integrated-bay`
(`bc52ad6`, 2026-12-28), merged into local integration branch
`ww1/main-integration` (`b6680a8`); **Gate 1 is NOT fully signed off**. This
lab shows the polished trench kit, terrain, characters/hands/FP arms and
weapons together in one Godot 4.8 Forward+ scene. It is a look-dev lab, not a
mission scene, not a full-game performance gate and not a replacement for
external blind review or Gate 2/3. No WW2 content, tests, runtime UI or
`project.godot` were modified.

**Review status:** final_v2 renders (1920x1080 + 1600x900), 25 diagnostics and
contact sheets were reviewed by the agent acting on the user's delegated review
for progression; the final look-dev visual direction was accepted for
progression (thumb-up/palm-inward trigger hand with index on the trigger pad,
shoulder/cheek-aligned aiming stances, natural two-arm FP sleeves/hands,
skinning stretch artifacts gone, coherent sandbags/wire/terrain/revetments).
External blind 3-reviewer/manual QA review remains pending, and full Gate 1
sign-off is not claimed.

**Branch:** `lookdev/integrated-bay` (worktree `.worktrees/lookdev-integration`,
based on `main` @ `6a1ec96`). Not pushed or merged to `main`; the final
visual/hand pass is merged into local `ww1/main-integration` via merge commit
`b6680a8` (not merged to `main`).

## 1. Merges and conflict resolution

| Stage | Branch / commit | Merge commit | Notes |
|---|---|---|---|
| base integrated bay | `784a870` | — | terrain + kit + characters + weapons streams combined |
| kit polish | `lookdev/kit-polish` `87d27bd` | fast-forward | 42-module kit (adds `debris_scatter_a/b`) |
| characters polish v1 | `lookdev/characters-polish` `4dccddd` | `6bf0a6c` | grip presets, faces, gear, 1K gear maps |
| terrain polish | `lookdev/terrain-polish` `8fa66e4` | `6e100e3` | single-chart clay walls, 512² LUT, craters, horizon/seams |
| integrated v1 | `d877017` (with `2e75e64`, `857f69e`) | — | restage, oriented hand-grip IK, skinning workaround, v1 renders/docs |
| hands v2a | `lookdev/characters-polish` `892d31a` + `4f0e7cc` | `fbc1863` | `weapon_fit` v2, sculpted hands/nails/2K skin, two-arm FP rig, FP diagnostics |
| integration prep | `5fa3986`, `1b330d5` | — | expanded diagnostics, configurable FP overrides, diagnostic sheet layout |
| hands/aim v2b (iteration 6) | `lookdev/characters-polish` `40eaf3e` | `a9c4000` | thumb-up/palm-inward aiming grip, eye-mounted cheek-weld stance, rolled FP cuffs/sleeves, FP presentation helpers |
| final v2 docs/renders | `lookdev/integrated-bay` `bc52ad6` | - | restaged bay v2, final_v2 renders/diagnostics/sheets/bench documented |
| integration merge | `lookdev/integrated-bay` `bc52ad6` | `b6680a8` | merged into local `ww1/main-integration`; perf-probe bench hook, `PerfOverlay` and `--overlay` preserved alongside final v2 staging/`weapon_fit`/FP helpers |

Conflict resolution:

- `docs/context/CURRENT_STATE.md`, `docs/context/CHANGE_MAP.md` and
  `docs/lookdev/INTEGRATED_BAY.md` conflicted textually on both character
  merges (the character branch carried older stream docs). Integration kept
  all polish notes, then rewrote this report for the final merged state.
- `lookdev/integrated_bay/integrated_bay_lab.gd` conflicted on the character
  branch's `weapon_fit`, eye-mount aiming stance and FP presentation helpers.
  Resolution preserved the integration restaging (3-course sandbag platform,
  crate/fire-step heights, strongpoint shifted z −3 m, German A at
  `(11.8, 25.5)`, 11 `debris_scatter_a/b`, 5 Mills, full-length crossed
  rifles, station cameras, skinning workaround, diagnostics) and adopted the
  branch's final solver/staging:
  `apply_weapon_fit_arm` for all five soldiers and both FP arms,
  `mount: "eye"` aiming stance using `poser.attached_point("head", eye_rest)`
  with `head_roll` and updated arm poles, and FP presentation via
  `poser.fp_model_xf()`, `poser.fp_weapon_form()`, `poser.apply_fp_grips()`
  at FOV 74.
- `lookdev/integrated_bay/soldier_poser.gd` merged cleanly; it now contains
  both the integration helpers (`ik_arm_oriented`) and the character branch
  helpers (`attached_point`, `ik_arm_transform`, `apply_weapon_fit_arm`,
  `fp_model_xf`, `fp_weapon_form`, `apply_fp_grips`).
- Character assets/manifests/provenance came from `40eaf3e` unchanged; no
  generated `.import`/`.uid` or duplicate extracted textures are committed.
- Integration merge into `ww1/main-integration` (`b6680a8`): the only textual
  conflict was `docs/context/CHANGE_MAP.md`, resolved by keeping the
  perf-gate/rules/FEEL/animation rows and adopting the final v2
  integrated-bay row. `lookdev/integrated_bay/integrated_bay_lab.gd` and
  `soldier_poser.gd` auto-merged cleanly; the merged lab retains both the
  perf-gate `PerfOverlay`/`--overlay` and bench metrics hooks and the final v2
  eye-mount/`weapon_fit`/FP presentation/staging changes. Perf-probe
  `--compare` passed on final v2 assets at clean merge commit `b6680a8`
  without refreshing the earlier baseline.
- The audio branch was not part of the lookdev branch; it was merged
  separately into `ww1/main-integration`.

## 2. What is combined in the scene

Scene: `lookdev/integrated_bay/integrated_bay.tscn` +
`lookdev/integrated_bay/integrated_bay_lab.gd`, with
`lookdev/integrated_bay/soldier_poser.gd` and
`lookdev/integrated_bay/render_sheets.gd`. Everything loads at runtime from
committed assets (no `.import`/`.uid` committed): terrain binary maps/atlases
via `Image` → BPTC `ImageTexture`; kit GLBs and character GLBs via
`GLTFDocument`; weapon GLBs via `GLTFDocument`; 5 posed LOD0 soldiers; and a
camera-local British FP arms + SMLE rig.

**Terrain (polished):** compiled 128 m patch (`terrain_patch_128m.*`): 0.5 m
16-bit heightfield, 512² hero/extra splat maps, 512² noise LUT, 129,318-tri
render mesh, corridor strip, shadow proxy, apron, water mesh. Opaque 8-layer
`terrain_ww1.gdshader` uses one planar chart per fragment with a hard ≈50°
wall switch, CC0 clay `excavated_soil_wall` trench walls, 512² detail
normal/breakup/wet LUT, eroded craters/pools/stubble, haze-blended apron
horizon and tapered strip normals. Overcast HDRI sky, sun/fill/fog/volumetric
fog/glow, ACES exposure 0.88 / contrast 1.15 / saturation 0.90 grade, 2048 px
2-split 90 m sun shadows; lab adds MSAA 2x + FXAA.

**Trench kit (42 modules, 100 grounded instances):** polished sandbags, wire,
corrugated/timber revetments, fire-step boards, duckboards, ladders, crates,
barrels, trench fixtures, ruins, trees, crater debris, pillbox and dugout
entrance with shared 9-material CC0 palette (JPGs compressed to BPTC in-lab;
`steel` albedo tinted `(0.60, 0.63, 0.66)`). Instances are ray-grounded on the
corridor strip with heightfield fallback; length-wise pieces use a fitted
tangent basis. Layout:

- **Bay 2 hero bay:** duckboards, rear/front revetments, timber fire-step
  apron, raised firing platform of **three staggered full sandbag courses**
  (2× `sandbag_cluster_parapet_a/b` per course) + `duckboard_2p4_a` deck,
  flanking parapet stacks, parados, ladder, `crate_grenade_b` + `crate_ammo_a`
  (polished crate heights), **5 Mills No.5** (3 on crate, 1 on platform, 1 on
  fire-step deck) and full-length SMLE + Gewehr 98 crossed on the deck.
- **Bay 1:** polished `dugout_entrance_a` timber portal/corrugated hood/roof,
  duckboard, corrugated revetment, parapet/parados, ladder, barrel and
  `debris_scatter` on the wet floor.
- **Bay 3 / traverse:** polished Bay 3 duckboards, broken corrugated rear and
  timber front revetments, fire-step, parapet/parados, ladder, barrel, ammo
  crate; traverse sandbags.
- **No Man's Land:** polished wire belts/pickets with cleared firing lane,
  crater-rim debris on three dry shell holes, shattered/leaning trunks,
  stumps, fallen log, branch tangle, captured-outpost bags, broken belt on the
  saddle and **11 grounded `debris_scatter_a/b` instances** across crater
  rims, NML, ruin feet and the Bay 1 floor.
- **Ruined farm strongpoint (shifted z −3 m):** two `sandbag_parapet_4m`,
  `ruin_wall_brick_a` ×2, `ruin_wall_corner_b`, `ruin_wall_low_c`,
  `ruin_rubble_pile_a` ×2, `pillbox_embrasure_a`, shattered trunk/branches
  and broken/straight/broken wire row, at ≈24–28 m from Bay 2.

**Characters (5 posed LOD0):** 3 British + 2 German copies of the polished
`*_rifleman_lod0.glb` (British 34,648 tris / German 34,112 tris; 3 material
slots; 53 bones / 30 finger bones; 2K skin albedo/normal maps, 1K gear atlas,
sculpted hands/finger phalanges/knuckles/nails); embedded textures are cached
by base-scene duplication.

| Figure | Location | Pose (final v2) |
|---|---|---|
| British A | platform in Bay 2, facing ruin | eye-mounted SMLE (`mount: "eye"`, eye rest `(-0.030, 1.558, 0.121)`, sight_y 0.044, z_eye 0.16), drop 0.075, lean 7°, twist −30°, head_roll 13°, protract_l −16°, staggered ankles |
| British B | Bay 2 duckboards, facing camera | crouched high-port SMLE held two-handed across chest (anchor mount, aim `(0.30, 0.64, 0.71)`) |
| British C | NML outpost (`-0.55, 20.25`) aiming at German B | eye-mounted SMLE (eye rest as British A), drop 0.24, lean 13°, twist −27°, head_roll 12°, protract_l −14°, lunge stance |
| German A | outpost line ahead of ruin (`11.8, 25.5`) facing Bay 2 | eye-mounted Gewehr 98 (eye rest `(-0.029, 1.537, 0.112)`, sight_y 0.041, z_eye 0.16), drop 0.09, lean 8°, twist −30°, head_roll 12° |
| German B | NML crater (`3.0, 19.35`) aiming at British C | eye-mounted Gewehr 98, drop 0.28, lean 13°, twist −27°, head_roll 12°, protract_l −14° |

**Hands, aiming stance and FP presentation (final v2):**

- `grip_poses.json` is **version 3** with `weapon_fit` for both SMLE No.1
  MkIII and Gewehr 98 (right + left hands). Each entry stores weapon-local
  glTF `wrist_pos_m`, `hand_rot_quat_xyzw`, finger pose name and validation
  diagnostics. Right-hand fit metrics: SMLE `thumb_up_dot 0.957`,
  `palm_inward_dot 0.974`, `index_tip_trigger_mesh_mm −0.37`,
  `pen_min_mm −1.83`; G98 `thumb_up_dot 0.964`, `palm_inward_dot 0.985`,
  `index_tip_trigger_mesh_mm −0.73`, `pen_min_mm −2.64`. Left support hand:
  SMLE `pen_min_mm −3.07` (one vertex just past 3 mm), G98 `pen_min_mm
  −2.16`.
- `apply_weapon_fit_arm(grip_doc, weapon_id, side, xf, pole)` sets the hand
  bone global rotation directly from `q_xf * q_local` (no mirroring) and
  applies the referenced finger deltas. Verbose `HAND_REACH` reports
  `right_wrist_err_mm=0.00 left_wrist_err_mm=0.00` for all five soldiers and
  FP; no `IK_CLAMP` is logged.
- Aiming soldiers use `mount: "eye"`: `_pose_rifle` computes
  `eye_world = poser.attached_point("head", eye_rest)` and places the weapon
  so the eye sits `z_eye = 0.16` behind the sight line at `sight_y`
  (0.044 SMLE / 0.041 G98). Arms use default poles right
  `(-0.62, -0.78, -0.55)` (elbow down/back) and left `(0.45, -0.95, -0.20)`
  (support elbow under the fore-end). This produces shoulder-pocket butt,
  cheek on comb, right thumb up on the stock wrist, palm inward, fingers
  wrapped, index pad on the trigger, left hand cupped under the fore-end.
- FP rig: British `*_fp_arms.glb` (9,079 tris, 2 materials: sleeve atlas +
  dedicated 2K FP hand atlas), `FP_MODEL_XF_POS (0, -1.617, -0.131)`,
  weapon presentation Euler `(2°, 7°, -7°)`, right wrist at camera
  `(0.115, -0.135, -0.30)`, left shoulder offset `(0.04, 0, -0.17)`, poles
  `(0.55, -0.80, 0.15)` / `(-0.60, -0.80, -0.10)`, FOV 74, sling hidden.
  Both forearms/sleeves with rolled cuffs enter from the lower corners and
  both hands grip the SMLE (right hand stock wrist/index on trigger, left
  hand under the fore-end ahead of the magazine).
- **Skinning workaround (lab only):** `_sanitize_character_gear_weights`
  still remaps gear arm-chain weights to the torso and cuts uniform
  torso/arm bridge faces (720 British, 587 German faces) to prevent
  stretched sheets when arms are raised. Upstream GLB weights should still
  be fixed in the character generator; this is not a source fix.

## 3. Stations (deterministic cameras; keys 1–8 interactive, Esc quits)

| # | Station | Camera (world metres) / FOV | Intent |
|---:|---|---|---|
| 1 | `inside_trench_bay` | pos `(-4.42, bay2_floor+1.84, 1.10)`, target `(0.55, bay2_floor+1.30, 1.65)`, 78° | wider/higher Bay 2: revetment, duckboards, 3-course sandbag platform with British A aiming, British B high port, crates/Mills/crossed rifles, ladder |
| 2 | `over_the_top` | pos `(-3.05, platform_top+1.72, 1.42)`, target `(13.3, 2.45, 27.9)`, 35.5° | over British A's shoulder: wire lane, wet NML, British C vs German B, ruin + German A at ≈24–26 m |
| 3 | `nml_combat` | pos `(-3.10, ground+1.12, 15.7)`, target `(9.8, 2.65, 23.6)`, 53° | clean foreground NML: German B centre aiming, British C lunging/aiming right, crater debris/tree, ruin beyond |
| 4 | `duo_closeup` | pos `(1.05, ground+1.40, 23.6)`, target `(1.22, ground+0.98, 20.0)`, 45° | British C (left) and German B (right) full-body 3.5 m apart, shouldered/cheek-welded aiming, both hands wrapped |
| 5 | `weapons_gear` | pos `(-3.42, crate_base+0.90, 0.84)`, target `(-3.53, crate_base+0.50, 2.20)`, 62° | full-length crossed SMLE/G98 on fire-step deck, five Mills, sandbags/revet/wet floor |
| 6 | `first_person_trench` | FP camera `(5.85, bay3_eye, 1.48)`, target `(9.4, bay3_eye−0.10, 1.55)`, 74° | Bay 3 first-person view: new FP arms with cuffs/sleeve maps, both hands gripping SMLE, trench/ladder/barrel/duckboards |
| 7 | `bay1_dugout` | pos `(-8.62, ground+2.04, 1.42)`, target `(-10.70, ground+1.02, 0.88)`, 64° | Bay 1: timber dugout portal/roof/flaps, wet sump puddles, duckboards, barrel, revetment |
| 8 | `overview_bay` | pos `(3.8, ground+6.4, -8.8)`, target `(-0.4, 1.0, 8.5)`, 50° | 30 m trench line, wire, wet craters, NML skirmish, ruin strongpoint |

## 4. Final v2 outputs (all outside the repo)

Root: `C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\integrated\final_v2\`

- **1920×1080 renders:** `final_v2\1920x1080\<station>_1920x1080.png` (8) +
  `shots_1920x1080.json`.
- **1600×900 renders:** `final_v2\1600x900\<station>_1600x900.png` (8).
- **Hand/arm/FP diagnostics:** `final_v2\diagnostics\` (25 PNGs at 1920×1080
  + `diagnostics_1920x1080.json`):
  - `diag_british_aim_*` and `diag_german_aim_*`: `right_hand_side`,
    `right_hand_shooter3q`, `right_hand_rear`, `right_hand_top`,
    `trigger_closeup`, `support_hand_left`, `both_hands_top`, `stance_side`
    (8 each);
  - `diag_british_port_*`: `right_hand_side`, `right_hand_top`,
    `support_hand_left`, `both_hands_top` (4);
  - `diag_fp_*`: `view_wide`, `both_hands`, `right_hand`, `support_hand`,
    `trigger_closeup` (5).
  The FP right-hand/trigger close-ups use a world-space main camera derived
  from the FP camera transform (probe-style) so the stock butt does not
  occlude the hand; other FP views stay on the FP camera with viewmodel
  centring.
- **Contact sheets:** `final_v2\sheets\`
  - `sheet_key_6_stations_2560x1440.png`
  - `sheet_key_6_stations_1920x1080.png`
  - `sheet_all_8_stations_2560x1440.png`
  - `sheet_hand_diagnostics_2560x1440.png` (4×3: British/German trigger hand
    side/trigger/both-hands/stance, high-port both hands, FP wide + both
    hands + info).
- **Bench JSONs:** `final_v2\bench\<station>_1920x1080.json` (24 warm-up +
  150 frames, vsync off, one process per station).

Verification: all 45 PNGs (16 station renders + 25 diagnostics + 4 sheets)
were reopened programmatically for exact requested dimensions and non-blank
content (station mean luma 0.189–0.583, diagnostics 0.135–0.477; sheets
2560×1440 / 1920×1080). Every final 1920 render and key diagnostics were
inspected visually; superseded temp images remain only in `_iter*`, `_v2iter*`
outside the repo.

## 5. Measured performance (GTX 1070 Ti, Godot 4.8 Forward+, 1920×1080)

Method: frame delta between `RenderingServer.frame_post_draw` signals,
150 frames after 24 warm-up frames, vsync disabled, MSAA 2x + FXAA.

| Station (1920×1080) | avg ms | median | p95 | p99 | max | avg fps | draw calls | primitives | objects |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `inside_trench_bay` | 6.114 | 6.061 | 6.915 | 7.098 | 7.266 | 163.6 | 469 | 1,430,229 | 671 |
| `over_the_top` | 5.028 | 5.020 | 5.420 | 5.561 | 5.620 | 198.9 | 323 | 994,434 | 409 |
| `nml_combat` | 5.579 | 5.436 | 6.251 | 9.300 | 10.123 | 179.3 | 387 | 1,263,021 | 534 |
| `duo_closeup` | 4.671 | 4.588 | 5.188 | 5.314 | 5.422 | 214.1 | 381 | 1,341,371 | 583 |
| `weapons_gear` | 6.556 | 6.484 | 7.233 | 7.552 | 12.111 | 152.5 | 412 | 1,464,728 | 558 |
| `first_person_trench` | 5.411 | 5.361 | 5.893 | 6.234 | 6.272 | 184.8 | 288 | 1,028,305 | 440 |
| `bay1_dugout` | 6.036 | 5.996 | 6.698 | 7.113 | 7.211 | 165.7 | 53 | 244,162 | 53 |
| `overview_bay` | 8.637 | 8.622 | 9.117 | 9.183 | 9.295 | 115.8 | 431 | 1,374,382 | 659 |

Constant memory: **video 660.6 MB, texture 586.0 MB, buffer 39.5 MB**
(v1: 588.5 / 514.0 / 39.4 MB; increase from 2K skin maps, FP hand/sleeve
atlases and regenerated character textures). Bench inventory: **100 kit
instances, 5 characters, 7 free-standing props** (2 rifles + 5 Mills).

Budget check (`docs/design/ww1_standards.json`):

| Budget | Standard | Measured | Verdict |
|---|---|---|---|
| GPU typical total | ≤13.5 ms | 4.67–8.64 ms avg (worst `overview_bay`) | within budget in this lab |
| Frame avg / p95 / p99 | ≤16.67 / ≤18.5 / ≤33 ms | 4.67–8.64 / 5.19–9.12 / 5.31–9.30 ms | within budget |
| Draw calls main / total | ≤200 / ≤800 avg, ≤1,100 peak | 53–469 total reported | total within budget; main-pass split unmeasured |
| Primitives avg / peak | ≤1.5M / ≤2.2M | 0.24–1.46M | within budget (all LOD0) |
| Video memory | ≤1.5 GB | 660.6 MB | within budget; runtime GLTF textures not VRAM-compressed |
| Scene objects | ≤2,500 | 53–671 | within budget |
| Shadow triangles | ≤250k | terrain proxy 32,260 + strip 9,348 + kit/characters/weapons; unmeasured split | likely within budget |

Caveats: static single scene, no gameplay/particles/animation/audio/collision/
streaming; all hero assets render LOD0.

## 6. Visual review (inspected at 1920×1080 and 1600×900)

**What improved in final v2**

- **Trigger hand and aiming stance are now correct.** Diagnostics
  `diag_british_aim_trigger_closeup`, `diag_german_aim_trigger_closeup`,
  `right_hand_side/top/rear/shooter3q` and `stance_side` show thumb up over
  the stock wrist (not upside-down), palm inward, fingers wrapped, index on
  the trigger, stock butt in the shoulder pocket, cheek on the comb and eye
  behind the aperture; right elbows dropped, left hands cupped under the
  fore-end. In `duo_closeup`, `nml_combat`, `inside_trench_bay` and
  `over_the_top` all aiming soldiers visibly hold the SMLE/G98 with both
  hands rather than open palms.
- **Hands are anatomically sculpted** with knuckles/tapered phalanges/palm
  pads, nails/cuticle/under-nail dirt and 2K skin maps; skin reads warmer and
  less blobby than v1; hand/forearm/glove contacts connect cleanly with the
  stock/fore-end and trigger guard in the combined renders.
- **FP viewmodel reads as a natural hip hold.** `first_person_trench` and
  `diag_fp_*` show the rifle lower-right with stock/receiver/bolt visible,
  right sleeve entering from the lower-right corner with rolled cuff/keeper
  button and right hand thumb-up on the wrist/trigger, left sleeve entering
  from the lower-left corner with cuff/folds and left hand on the fore-end;
  fabric texture/folds and sleeve maps replace the earlier giant smooth
  tubes. Both hands/sleeves are present; no floating hand, missing support
  hand or near-plane clipping.
- **Aim poses read as a firefight.** `nml_combat` and `duo_closeup` show
  bent knees/weight shift, shouldered rifles, cheek weld and dropped elbows,
  with cleaner foreground and full bodies from boots to helmets; the strong
  point/German A remain readable in `over_the_top` (≈24–26 m).
- **Skinning stretch sheets on backs/waist remain suppressed** by the lab
  workaround; no bridge-face slabs/fins were visible on any soldier in the
  final renders.
- Terrain/kit polish from v1 is intact: earthy trench walls, no projection
  chevrons/smears, wet pools, polished sandbags/wire/revetments/ruins/dugout,
  grounded debris scatter, clean horizon, `weapons_gear` full-length butts.

**Honest remaining weak points / gaps**

1. **Hands/arms are improved but still game-stylised close up.** Fingers are
   still relatively low-poly/blocky in extreme close-up (especially the
   support-hand fist under the fore-end); the support palm heel can gap or
   the fingers/thumb can overlap the wood by up to ~2–3 mm (one SMLE support
   vertex reaches −3.07 mm), and the right index/thumb pads can slightly
   clip the trigger guard/stock. Arm/upper-sleeve silhouettes still read
   somewhat slim/tubular on some aiming poses at 1080p; sleeve folds are
   painted/normal-mapped rather than modelled cloth. FP hands/sleeves are
   still large near the camera corners (though within a natural FPS
   viewmodel framing) and the FP left sleeve is still a fairly straight
   cylinder between cuff and elbow.
2. **Skinning workaround is not a source fix.** The lab still cuts mixed
   uniform torso/arm faces and remaps gear weights at runtime because the
   source GLBs retain those weight defects; the character generator should
   fix weights upstream.
3. **Static staged poses, no animation.** No idle/aim/recoil/crouch clips,
   cloth, facial or breathing motion; every figure is a single IK pose.
4. **Sandbags/revetments/ruins remain stylised close up.** Bags read as
   smooth loaves at 2 m; revetment panels are rigid/leaned with ends near the
   curved wall; ruins are flat textured slabs; the dugout interior in
   `bay1_dugout` is still a dark terrain-backed opening behind the portal
   (wetter sump/duckboards/portal carry the shot).
5. **`weapons_gear` is still a staged display** (crossed rifles intersect
   rather than physically leaning); wiring/crater debris rings remain rigid
   and spring-like up close; water is a simple wet/pool shader; the cleared
   firing lane is an art-directed compromise.
6. **Performance/VRAM are lab-only:** video memory rose to 660.6 MB / texture
   586.0 MB from 2K skin/FP atlases; all hero assets render LOD0 with no
   chunking/visibility policy; main-pass vs shadow draw split is unmeasured;
   no collision, traversal, gameplay, audio or controller integration.
7. **Gate 1 is NOT fully signed off.** The agent acting on the user's
   delegated review inspected final_v2 and accepted the look-dev visual
   direction for progression, but external blind 3-reviewer/manual QA review,
   upstream skinning fixes, authored animation/AnimationTree timing, hand
   detail cleanup, sandbag/dugout hero detail, VRAM-compressed/imported assets
   with LOD/chunk policy and full gameplay-scene integration remain required
   before Gate 1 sign-off; Gate 2/3 hero and Rifle Feel Lab are still ahead.

## 7. Commands (regenerate / verify)

Run from repo root (worktree
`D:\Users\Andrew\Documents\Janus\.worktrees\lookdev-integration`);
`$GODOT = C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe`.

```powershell
# 0) One-time HDRI import for the sky (creates gitignored .import/.godot and
#    can extract duplicate character textures; clean both before committing).
& $GODOT --headless --path . --import --quit

# 1) Final v2 station renders (outside repo)
$root = 'C:/Users/Andrew/AppData/Local/Temp/opencode/lookdev-shots/integrated/final_v2'
& $GODOT --path . res://lookdev/integrated_bay/integrated_bay.tscn -- "--shots=$root/1920x1080" --width=1920 --height=1080
& $GODOT --path . res://lookdev/integrated_bay/integrated_bay.tscn -- "--shots=$root/1600x900" --width=1600 --height=900

# 2) Hand/arm/FP diagnostics (25 PNGs + JSON)
& $GODOT --path . res://lookdev/integrated_bay/integrated_bay.tscn -- "--diagnostics=$root/diagnostics" --width=1920 --height=1080 --verbose

# 3) Contact sheets (windowed; SubViewport image is null with --headless)
& $GODOT --path . -s res://lookdev/integrated_bay/render_sheets.gd -- `
  "--shots=$root/1920x1080" "--out=$root/sheets" "--res=1920x1080" "--diag=$root/diagnostics"

# Single station / interactive / debug camera / FP overrides
& $GODOT --path . res://lookdev/integrated_bay/integrated_bay.tscn -- --station=duo_closeup --width=1920 --height=1080 --shot=<out.png>
& $GODOT --path . res://lookdev/integrated_bay/integrated_bay.tscn
& $GODOT --path . res://lookdev/integrated_bay/integrated_bay.tscn -- --station=first_person_trench --fp_fov=74 --shot=<out.png>

# 4) Bounded 150-frame bench per station (vsync off, quits)
foreach ($st in 'inside_trench_bay','over_the_top','nml_combat','duo_closeup','weapons_gear','first_person_trench','bay1_dugout','overview_bay') {
  & $GODOT --path . res://lookdev/integrated_bay/integrated_bay.tscn -- `
    "--station=$st" --width=1920 --height=1080 --frames=150 --warmup=24 --bench="$root/bench/${st}_1920x1080.json"
}
# Debug toggles: --chars=0 --kit=0 --fp=0 --verbose

# 5) Clean generated import artefacts (never commit) and validate
Get-ChildItem game/assets/ww1 -Recurse -Include *.import,*.uid -File | Remove-Item -Force
git clean -fd game/assets/ww1/characters
python tools/ww1_art/verify_terrain.py
python tools/ww1_art/validate_trench_kit.py
python tools/ww1_art/validate_ww1_characters.py
python tools/ww1_art/validate_assets.py
python tools/dev.py verify
```

The scene uses no new runtime dependency, paid/cloud service or network access;
authoring tools remain Python stdlib and Godot 4.8 (stream tools unchanged).
