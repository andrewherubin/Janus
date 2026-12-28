# WW1 Character Look-Dev Lab (Gate 1) - British 1916 Rifleman & German 1916 Infantryman

**Status:** Gate 1 look-dev candidates authored, measured, seam/artifact-cleaned,
cohesion-passed and **polish-passed (iterations 3-4)** on branch
`lookdev/characters-polish` (2026-12-27; iteration 4: physical weapon-fit grip
solves for the SMLE / Gewehr 98 with wrist transforms + solved fingers,
detailed LOD0 hands with nail plates and longer arms, dedicated 2K FP hand
atlas, upper-arm-capped FP sleeves and a two-arm first-person SMLE rig;
iteration 3: grip presets, stronger faces, gear/helmet/boot detail, mud on
upper body/helmets, 1K gear maps).
**Gate 1 is NOT signed off and Gate 2 has NOT passed** - these are
hero-prototype GLBs with a first LOD chain, dedicated FP arms and honest
visual gaps below the Battlefield 1 / Verdun bar (see
[Honest self-critique](#honest-self-critique-vs-battlefield-1--verdun-bar)).
No WW2 assets, code, tests or characters were modified.

**Date:** 2026-12-27
**Branch:** `lookdev/characters-polish` (worktree based on
`lookdev/integrated-bay` @ `784a870`, which contains all merged look-dev
streams)
**Scope:** `game/assets/ww1/characters/{british,german}/`,
`game/assets/ww1/characters/grip_poses.json`, `tools/ww1_art/`,
`lookdev/characters_probe/`, `lookdev/integrated_bay/soldier_poser.gd`,
`lookdev/integrated_bay/integrated_bay_lab.gd`,
`docs/lookdev/CHARACTERS_LAB.md`, `docs/lookdev/INTEGRATED_BAY.md`.

## Outcome

| Item | British 1916 rifleman | German 1916 infantryman |
|---|---|---|
| Uniform / headgear | Khaki drab 1902 Pattern Service Dress: fitted tunic with stand collar, 5-button placket, 2 pleated breast + 2 pleated skirt pockets with flaps/studs, shoulder straps, cuffs with buttons, richer sculpted folds/drape (belt blousing, back/shoulder-blade pull, elbow/cuff gathers, hem gathers); fitted breeches bloused over spiral-wrapped puttees with stronger wrap edges + tie tape/knot; ankle boots with single continuous foot-ankle shell, sculpted vamp creases, sole/heel + steel heel plate, leather tongue, 4 pairs of brass eyelets and crossed laces; Brodie Mk I (dented shallow bowl, wavy rolled-brim bead, liner, chinstrap with frame buckle/keeper/tab) with scrim net and torn burlap scrim scraps, worn/muddy paint | Feldgrau M1910/15 tunic: stand collar, 8-button front, 2 breast + 2 skirt pockets, shoulder straps, cuffs, stronger sculpted folds/drape; fitted breeches bloused over tall jackboots (continuous creased upper, sole/heel + steel heel plate, back seam, shaft overlapping the breeches); Stahlhelm M1916 (dented shell, stepped/flared rim, hollow side vent lugs with bolts, liner rivets, dark inner liner band, frame-buckled chinstrap, heavier paint chips/rust/mud splashes) |
| Load carriage / kit | 1908 pattern canvas webbing belt + frame buckle with prong/keeper, 5 basic pouches (2 left/right front + rear) with folded flap lip/stitch lines/thicker bodies, 6 belt keepers, shoulder straps + adjusters; canvas pack with stitched flap, side pockets, 2 leather straps/buckles/keepers and a wool greatcoat roll with strap buckles; haversack with pleats/gussets, leather closure strap and buckle; canvas-covered water bottle with two cradle ties/buckle; Pattern 1907 bayonet + scabbard, frog, handle, guard and chape | Leather belt + frame buckle with prong/keeper + 6 keepers; two thick triple-cell leather ammunition pouches with flap lip/stitch lines; leather Y-straps with padded/stitched back pad, ring and wider rear straps routed around the canister; canvas bread bag with pleats/gussets, strap buckles; felt-covered canteen with seam band/cup strap + aluminium cup/lid; gas-mask canister (`Bereitschaftsbüchse`) mounted clear of the Y-straps on the back with two canvas bands, saddle straps/buckles, belt straps, lid rim and carrying handle |
| Head / skin | MPFB2 parametric male with face targets (`head-square`, wider chin/jaw, nose hump/width, brow/cheek bones, eye bags) + `middleage_caucasian_male` CC0 skin, aged/weathered matte complexion, mottled ruddiness, nose/cheek/ear warmth, eye-socket/lid-crease/lash-line shading, lip colour/crease, moustache/beard/stubble shadow, painted nape/sideburn hair, brow scar, soot/mud flecks and grime; hair-stroke CC0 brow/lash cards re-shaded as two-tone strands; low-poly eyes with warm off-white sclera, darker iris contrast and wet iris roughness | MPFB2 parametric male with face targets (`head-oval`, prominent chin, lean cheeks, cheekbones, longer/raised nose, ear wings, lip) + `young_caucasian_male2` CC0 skin, younger leaner field-worn face, warmer eyes/cheek tone, light stubble/moustache, painted nape/sideburn hair, soot/mud flecks and grime |
| Mesh | Single skinned mesh, 3 material slots (Uniform: 2048 albedo/normal + 512 ORM; Gear: 1024 albedo/normal + 512 ORM; Skin: 1024 albedo/normal + 512 ORM, RGBA PNG with nail zone), max 4 weights/vertex | Same budgets/materials (Uniform: 2048 albedo/normal + 512 ORM; Gear: 1024/1024/512; Skin: 1024/1024/512) |
| Hands | LOD0 hand/forearm region raised from 1.7k to 3,849 tris (head reduced to 6,600) with 10 curved nail plates on the distal phalanges, grime/tan/soot + crease/tendon colour and bump detail; arms lengthened via MPFB upper/lower-arm length targets (0.50) for reach; physical per-weapon grip fit | Same hand/nail geometry and skin treatment; German hand fitted to Gewehr 98 |
| LODs | LOD0 target 25-35k (measured 34,529), LOD1 10-15k, LOD2 4-6k single-material; dedicated `fp_arms.glb` 8-12k / 2 materials (LOD0 uniform sleeves including upper arm, capped cut boundaries, dedicated 2K FP hand atlas: albedo/normal 2048 + ORM 512, hand 4.9k + nails, both arms posed at runtime from `weapon_fit`) | Same chain (LOD0 33,581) |

The geometry, UV unwrap, Cycles atlas bake and GLB export are reproducible
headlessly from `tools/ww1_art/build_ww1_characters.py`. Provenance, licence
and measured stats are committed next to each GLB in `manifest.json`,
`LICENSE.txt` and `PROVENANCE.md`.

## What Was Authored (Not Offset Bodysuits)

*(Iteration 1 baseline description; the current polish state - grip poses,
distinct face targets/weathering, Brodie scrim net, Stahlhelm/boot/webbing
detail and 1K gear maps - is documented under "Polish Iteration 3" below.)*

The earlier spike proved that offsetting the MPFB body shell and revolving a
helmet produces a recognisable but toy-like silhouette. This pass replaces
that with authored garment/gear geometry:

- **Base anatomy** is measured from the filtered MPFB body vertex group only
  (`body`), never from MakeHuman helper geometry (tight/skirt/sleeve helpers
  are masked out and deleted from the exported skin). Measurements feed
  torso, leg, arm and head landmarks.
- **Tunic body** is a lofted ring surface built from the measured torso
  cross-sections with tailored ease, waist suppression under the belt, a
  draped skirt section constructed from the measured thigh envelopes, and
  vertex-level fold/crease displacement (skirt vertical folds, belt tension,
  chest/back tension and subtle body folds), then given cloth thickness with
  Solidify.
- **Details as geometry:** stand collar, overlapping front placket and
  buttons, pleated/plain patch pockets with separate curved flaps and studs,
  shoulder straps, cuff bands and cuff buttons, tailored sleeve tubes with
  elbow/forearm creases.
- **Breeches** are fitted at the thigh, lightly bloused above the puttees or
  jackboot tops and overlapped so no bare gap shows at the knee; folds are
  concentrated behind the knee and upper thigh.
- **Puttees** are snug spiral-wrapped bands over the measured calf profile
  with overlapping wrap ridges and a top tape band, tucked under the breeches
  blouse.
- **Boots** use the measured body foot/ankle/leg shell as one continuous
  leather upper (`extract_foot_shell`, only `body`-group vertices, tucked
  below the sole line, smoothed/decimated) with separate extruded soles/heels;
  British ankle boots add 4 short lace bars across the instep, German
  jackboots extend that same continuous upper to a tall shaft that now
  overlaps well inside the breeches hem. No separate shaft/toe-cap shells that
  could notch, gap or z-fight.
- **Helmets** are custom profile surfaces: Brodie Mk I shallow bowl + wide
  brim with rolled rim and liner; Stahlhelm M1916 with eye-line-relative front
  rim, flared neck guard, visor peak, side vent lugs, rolled rim and liner.
  Both have modelled leather chinstraps following a smooth parametric jaw
  curve and a small buckle.
- **Webbing/load carriage** is built as conforming geometry on the tunic
  surface (1908 belt/straps/buckles, five beveled ammo pouches with flaps and
  studs, pack + roll, haversack, water bottle, bayonet frog; German belt,
  leather ammo pouches, Y-straps/back pad/ring, bread bag, felt canteen +
  cup, centered gas-mask canister).
- **Head:** MPFB head with CC0 skin diffuse, procedural PBR normal/roughness
  bake, low-poly eyes using the CC0 MakeHuman iris texture, alpha-scissor
  brow/lash cards (baked into the skin atlas alpha); cropped scalp/nape hair
  is now painted in object space on the skin shader (no separate offset hair
  shell to intersect ears or z-fight).

## Generator, Validation and Render Commands

All tools are free/local ($0); no new runtime dependencies were added.

```powershell
# 1. Download CC0 Poly Haven source maps to a local cache outside the repo
python tools/ww1_art/fetch_character_textures.py `
  --cache C:\Users\Andrew\AppData\Local\Temp\opencode\ww1_char_cache\polyhaven

# 2. Headless Blender 4.2 LTS + MPFB2 2.0.18 generation, Cycles bake, LODs, GLBs, manifests
& "C:\Users\Andrew\.cache\janus-tools\blender-4.2.9-windows-x64\blender.exe" `
  --background --python tools/ww1_art/build_ww1_characters.py -- `
  --faction all --out game/assets/ww1/characters `
  --cache C:\Users\Andrew\AppData\Local\Temp\opencode\ww1_char_cache\polyhaven
# Fast silhouette iteration (no bake/LODs, flat zone colours):
#   add --preview --out <scratch dir>

# 3. Structural validation (pure Python stdlib, no Blender/Godot required)
python tools/ww1_art/validate_ww1_characters.py --dir game/assets/ww1/characters

# 3b. Regenerate the finger-grip preset library (pure stdlib, writes JSON)
python tools/ww1_art/build_grip_poses.py --out game/assets/ww1/characters/grip_poses.json

# 3c. Grip-pose hand checks only (fast iteration; copies weapons + poser into
#     the scratch project, applies grip_poses.json and renders closeups):
python lookdev/characters_probe/run_probe.py `
  --assets game/assets/ww1/characters `
  --godot "C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe" `
  --shots C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\characters\polish\grips `
  --grips-only

# 4. Blender mesh-integrity audit (degenerate/duplicate tris, loose verts,
#    non-manifold/winding/UV checks, BVH overlap diagnostics; writes JSON)
& "C:\Users\Andrew\.cache\janus-tools\blender-4.2.9-windows-x64\blender.exe" `
  --background --python tools/ww1_art/audit_ww1_meshes.py -- `
  --dir game/assets/ww1/characters --json-out <temp>\mesh_audit.json

# 5. Godot 4.8 Forward+ probe in a scratch project outside the repo
#    (copies committed probe scene + GLBs to temp; renders 1920x1080 + 1600x900
#    shots, measures draw calls/primitives and imported .ctex VRAM sizes).
#    --kit-dir is optional and copies five CC0 trench-kit GLBs + their 1K maps
#    from a local lookdev-kit worktree into the scratch project only, binding
#    them with ORMMaterial3D for the cohesion shots (no kit asset is committed here).
python lookdev/characters_probe/run_probe.py `
  --assets game/assets/ww1/characters `
  --godot "C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe" `
  --kit-dir "..\lookdev-kit\game\assets\ww1\trench_kit" `
  --shots C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\characters\polish\final_shots
```

The generator reads local MPFB system assets and the Poly Haven cache; it does
not hit the network. Raw CC0 downloads and probe screenshots live outside the
repo. `lookdev/characters_probe/run_probe.py` keeps a scratch copy under
`C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\characters\probe_project`
so no `.godot`, `.import` or `.uid` files are written into the repo.

## Asset Table and Budget Comparison

Numeric limits come from `docs/design/ww1_standards.json`. Measured values
come from `validate_ww1_characters.py` (embedded GLB geometry/textures) and
the Godot import of the committed GLBs (`.ctex` sizes including mipmaps,
measured by `run_probe.py`; the probe's default project imports embedded
JPEG/PNG losslessly, so these `.ctex` bytes are a conservative upper-bound
metric rather than BC/BPTC GPU VRAM).

| Faction | Asset | Tris / target | Bones / fingers | Mat slots (target) | Embedded maps | GLB size | Imported .ctex |
|---|---|---:|---:|---:|---|---:|---:|
| british | lod0 | 34,529 / 25-35k (hard 40k) | 53/30 | 3 (<=3 target/4 hard) | 2048x2048 jpeg x2, 1024x1024 jpeg x4, 1024x1024 png, 512x512 jpeg x2 | 5.89 MiB | 16.06 MiB |
| british | lod1 | 13,181 / 10-15k | 53/30 | 3 (<=3) | 1024x1024 jpeg x5, 1024x1024 png, 512x512 jpeg x3 | 3.56 MiB | 8.46 MiB |
| british | lod2 | 5,052 / 4-6k | 53/30 | 1 (<=2) | 1024x1024 jpeg, 1024x1024 png, 512x512 jpeg | 2.22 MiB | 3.31 MiB |
| british | fp_arms | 10,658 / 8-12k | 53/30 | 2 (<=2) | 2048x2048 jpeg x4 (uniform + fp_hand albedo/normal), 512x512 jpeg x2 | 2.90 MiB | 16.24 MiB |
| german | lod0 | 33,581 / 25-35k (hard 40k) | 53/30 | 3 (<=3 target/4 hard) | 2048x2048 jpeg x2, 1024x1024 jpeg x4, 1024x1024 png, 512x512 jpeg x2 | 5.61 MiB | 15.27 MiB |
| german | lod1 | 13,192 / 10-15k | 53/30 | 3 (<=3) | 1024x1024 jpeg x5, 1024x1024 png, 512x512 jpeg x3 | 3.39 MiB | 7.99 MiB |
| german | lod2 | 5,083 / 4-6k | 53/30 | 1 (<=2) | 1024x1024 jpeg, 1024x1024 png, 512x512 jpeg | 2.16 MiB | 3.20 MiB |
| german | fp_arms | 10,692 / 8-12k | 53/30 | 2 (<=2) | 2048x2048 jpeg x4 (uniform + fp_hand albedo/normal), 512x512 jpeg x2 | 2.92 MiB | 16.62 MiB |

**Comparison with `docs/design/ww1_standards.json` (measured 2026-12-27, iteration 4 build):**

- **Triangles:** LOD0 British 34,529 / German 33,581 - inside the 25-35k target and under the 40k hard cap. LOD1 13,181 / 13,192 inside 10-15k. LOD2 5,052 / 5,083 inside 4-6k. FP arms 10,658 / 10,692 inside 8-12k (exported triangle counts from `validate_ww1_characters.py`).
- **Skeleton / weights:** 53 bones (within 50-65), 30 finger bones (`thumb/index/middle/ring/pinky_01..03_l/r`), maximum 4 influences/vertex, normalized, zero unweighted vertices on every LOD and FP arms. MPFB `game_engine` core bone names and humanoid mapping notes are in `manifest.json`; a `BoneMap` resource and jaw/eye bones are not added yet; the 30 finger bones are driven at runtime by `grip_poses.json` + `soldier_poser.gd`.
- **Materials / draw calls:** LOD0 has 1 skinned mesh, 3 material slots (target <=3, hard cap <=4); LOD1 3; LOD2 1; FP arms 2. Probe draw-call delta is +6 per LOD0/LOD1 (3 surfaces in main + shadow pass) and +2 per LOD2 (1 surface + shadow), well inside <=12 draw calls/visible LOD0; 10 LOD0 copies add +60 draws / 599,400 primitives (linear per-instance surface cost, no static batching at this distance yet).
- **Textures / size:** runtime maps are 2K max (LOD0 uniform albedo+normal 2048; gear albedo+normal **1024**; skin albedo+normal 1024; ORM 512 each; FP arms add a dedicated 2048 hand atlas albedo+normal + 512 ORM). Imported `.ctex` (lossless probe import incl. mipmaps): LOD0 British 16.06 MiB / German 15.27 MiB - **~1.3-2.1 MiB above the 8-14 MiB per-variant target**, the documented trade-off for the 1024 gear atlas and nail/crease skin detail. LOD1 8.46 / 7.99 MiB; LOD2 3.31 / 3.20 MiB; FP arms 16.24 / 16.62 MiB (up from 13.40 / 12.63 because of the dedicated 2K hand atlas). Two-faction roster total is 54.3 MiB for the six LOD0-2 GLBs (plus 32.9 MiB FP arms = 87.2 MiB), inside the <=120 MiB roster budget; in a runtime with BC/BPTC compression the true VRAM would be lower. LOD1 reuses the LOD0 gear/skin maps and downscales only the uniform albedo/normal to 1K; LOD2 uses a combined single 1K atlas.
- **Deviations / not yet met:** no dedicated 0.8-1.5k shadow proxy, no 1.2-2.5k LOD3/impostor (deferred, listed in manifests); LOD1/LOD2 use automatic collapse decimation rather than hand-retopologised meshes; FP arms have one SMLE hip pose only (no aim/ADS, bolt/reload or G98 FP variant) and their 2K hand atlas pushes lossless `.ctex` to ~16.2-16.6 MiB; LOD0 `.ctex` is slightly over the 8-14 MiB per-variant metric; no animations, `BoneMap` or collision yet; skin atlas is alphaMode MASK because brows/lashes are alpha-scissor cards; remaining LOD0 hardware non-manifold edges and the 1 duplicate fp-arms triangle are listed in the audit table below.

## Forward+ Probe: Lighting, Draw Calls and Screenshots

Probe scene (`lookdev/characters_probe/main.gd` + `mud_ground.gdshader`,
Forward+): overcast `ProceduralSkyMaterial` (cool grey top `(0.60,0.63,0.66)`,
bright warm-grey horizon `(0.86,0.86,0.82)`), one muted warm directional sun
(energy 1.52, 47 deg elevation, 2048 two-split shadows, PCF soft-shadow filter
quality 1, `light_angular_distance = 0` to avoid stochastic PCSS stipple on
faces under helmet brims), shadowless cool fill (0.42), ACES tonemap exposure
0.88 with adjustment contrast 1.15 and saturation 0.90, light glow (0.20),
light depth fog (0.0065, light `(0.62,0.64,0.64)`), SSAO/SSIL/SSR/SDFGI/
volumetric fog disabled - matched to the terrain/trench-kit look-dev setup.
The ground is a 140 m, 160x160-subdivided plane with a probe-only procedural
wet Somme-mud shader (dark soaked earth, pale chalk flecks, sparse low-
roughness puddles, flat at the character contact zone, no textures, no
external assets). The standard shots show the character in A-pose rest pose;
the separate `grip_*` checks pose a soldier with the integrated-bay world
poser (body/leg/arm IK + `grip_poses.json`) holding the SMLE / Gewehr 98 /
Mills and render hand close-ups plus 5 m aim shots. `--grips-only` runs just
those hand checks for fast iteration.

For the cohesion shots, `run_probe.py --kit-dir <lookdev-kit>/game/assets/ww1/trench_kit`
copies five kit GLBs (`sandbag_parapet_4m`, `sandbag_pile_a`, `crate_ammo_a`,
`duckboard_2p4_a`, `barrel_a`) and the nine 1K kit material sets into the
scratch project outside the repo; `main.gd` binds them with `ORMMaterial3D`
(albedo + OpenGL normal + ORM, vertex colour as albedo) and places them around
the figures. Nothing from the kit worktree is committed to this branch.

Probe baseline (sky + mud ground, no character): **1 draw call, 51,842 primitives**
(the subdivided shader ground is one draw; previous flat-plane probe was 3/6).

| Case | Draw delta vs baseline | Primitive delta vs baseline |
|---|---:|---:|
| `british_lod0_x10` | +60 | +599,400 |
| `british_rifleman_lod0` | +6 | +69,272 |
| `british_rifleman_lod1` | +6 | +26,352 |
| `british_rifleman_lod2` | +2 | +10,116 |
| `german_rifleman_lod0` | +6 | +66,096 |
| `german_rifleman_lod1` | +6 | +26,384 |
| `german_rifleman_lod2` | +2 | +10,186 |

### Screenshots (all outside the repo)

**Current polish set (iteration 4):** `C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\characters\polish\final_shots_v4\`
(full 1920x1080 + 1600x900 standard/duo/cohesion/draw-sweep probe set plus the grip
and FP diagnostics, `probe_results.json` and `probe_summary.json`);
`...\polish\hands_iter4\` holds the same final grip/FP shots from the
grips-only pass. The earlier iteration 3 set remains in
`...\polish\final_shots\` for comparison.

- **british (1920x1080 + 1600x900):** `*_british_front_close.png`, `*_british_closeup.png`, `*_british_face.png`, `*_british_detail_head_collar.png`, `*_british_detail_shoulder_chest.png`, `*_british_detail_waist_belt.png`, `*_british_detail_cuff_hand.png`, `*_british_detail_legs_boots.png`, `*_british_detail_back_upper.png`, `*_british_detail_back_hips.png`, `*_british_detail_helmet_side.png`, `*_british_side.png`, `*_british_back.png`, `*_british_gameplay_10m.png`, `*_british_mid_20m_lod1.png`, `*_british_lod1_8m_check.png`, `*_british_far_40m_lod2.png`, `*_british_far_40m_lod2_zoom.png`, `*_british_lod2_8m_check.png`, `*_british_far_40m_lod0ref.png`
- **german (1920x1080 + 1600x900):** same 20-shot set with `german` in the name.
- **duo (1920x1080 + 1600x900):** `*_duo_front_5m.png`, `*_duo_closeup.png`, `*_duo_gameplay_10m.png`, `*_duo_back_3q.png`, `*_duo_gameplay_20m.png`
- **cohesion with trench-kit props + matched mud/overcast (1920x1080 + 1600x900):** `*_cohesion_duo_front_5m.png`, `*_cohesion_duo_closeup_3m.png`, `*_cohesion_duo_gameplay_10m.png`, `*_cohesion_duo_back_3q.png`, `*_cohesion_british_3m.png`, `*_cohesion_german_3m.png`
- **grip / weapon-fit checks (1920x1080, posed soldiers using `weapon_fit`):**
  - `1920x1080_grip_british_smle_{right_hand_outer,right_hand_inner,trigger_close,right_hand_top,left_hand_outer,left_hand_inner,left_hand_top,both_hands_3q,aim_5m}.png`
  - `1920x1080_grip_german_g98_{same nine}.png`
  - `1920x1080_grip_{relaxed,crate_rest}_{right,left}_hand.png`
  - `1920x1080_grip_mills_hold_{right_hand,left_side}.png`
  - `1920x1080_grip_fp_british_smle_hip.png`, `1920x1080_grip_fp_smle_{right_close,left_close,both_3q,trigger_under}.png` (two-arm first-person rig solved from `weapon_fit.smle_no1_mk3`)
- **draw sweep (1920x1080):** `1920x1080_draw_sweep_10x_british.png`
- **integrated bay re-render (iteration 4, 1920x1080):** `C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\characters\polish\integrated_v4\1920x1080\<station>_1920x1080.png` (all eight stations; `first_person_trench` shows the two-arm FP rig; see `INTEGRATED_BAY.md`)
- **earlier sets (superseded, kept for comparison):** `...\polish\final_shots\` + `...\polish\integrated\` (iteration 3), `...\characters\final_shots\` (iteration 2) and comparison sheets `...\characters\cohesion\cohesion_sheet_*.png`

Only `polish\final_shots_v4`, `polish\integrated_v4` (iteration 4) and the
grip/FP diagnostics are presented as the current best iteration; `hands_iter1..3`
/ `grip_iter*` / `iter1_*` / earlier scratch folders are discarded iteration
artifacts.

## Provenance and Licensing

- **Output licence:** generated meshes, UVs, atlases and manifests are
  original project work released CC0-1.0 alongside the CC0 inputs.
- **MPFB2 2.0.18** (Blender extension, GPLv3 tool; CC0 output and rigs) -
  https://github.com/makehumancommunity/mpfb2
- **MakeHuman system assets (CC0):** skin diffuses
  (`middleage_caucasian_male` British, `young_caucasian_male2` German),
  low-poly eyes with `brown_eye.png`, eyebrow hair-stroke cards
  (`eyebrow001` British, `eyebrow004` German), eyelash cards (`eyelashes01`) -
  https://static.makehumancommunity.org/assets/assetpacks/makehuman_system_assets.html
- **Generated project files (CC0-1.0):** `game/assets/ww1/characters/grip_poses.json`
  is original project work generated by `tools/ww1_art/build_grip_poses.py`
  (no external inputs); face targets are numeric presets from the same CC0
  MakeHuman target database shipped with MPFB2.
- **Poly Haven CC0 PBR maps (downloaded to the local cache, baked into the
  atlases):**
  - `poly_wool_herringbone` (wool service dress / feldgrau / puttees / roll) -
    https://polyhaven.com/a/poly_wool_herringbone
  - `hessian_380` (webbing, packs, canvas straps, bread bag) -
    https://polyhaven.com/a/hessian_380
  - `brown_leather` (boots, belts, pouches, straps, scabbard) -
    https://polyhaven.com/a/brown_leather
  - `rusty_painted_metal` (painted Brodie / Stahlhelm steel) -
    https://polyhaven.com/a/rusty_painted_metal
  - `green_metal_rust` (brass, steel and aluminium fittings) -
    https://polyhaven.com/a/green_metal_rust
  - ambientCG was evaluated as a fallback source but not needed for this pass.
- Exact source URLs, authors, byte sizes and SHA-256 hashes for every cached
  source map are listed in each faction's `PROVENANCE.md` and
  `manifest.json`; generated file hashes/sizes are in `manifest.json`.
- No paid, cloud, login-gated, CC-BY, BBC RemArc, Sonniss or AI-generated
  assets are used. Blender/MPFB2/Godot are development tools only.

## Rework After Blocking "Too Puffy" Feedback

The first baked iteration was rejected as looking padded/inflated. The root
causes found and fixed before this commit:

1. **Dirty body measurements from MakeHuman helper geometry.** The initial
   `build_body_metrics` sampled all mesh vertices with bone weights, which
   included MakeHuman's hidden helper tights/skirt geometry spanning across
   both legs and the hips. Leg cross-sections reported ~0.10-0.12 m radii
   (double the real calf/thigh width) and the lower torso/skirt collapsed or
   bulged inconsistently. Metrics now include only the MPFB `body` vertex
   group; real body landmarks are calf ~0.055 m, knee ~0.057 m, thigh
   ~0.085 m, waist half-width ~0.13 m, chest ~0.16-0.18 m.
2. **Garment ease/fold inflation removed.** Tunic ease dropped from 0.022-
   0.050 m to a tailored 0.005-0.015 m (cinched at the belt, slight chest/
   shoulder room); skirt folds from 0.017 m to 0.010 m; body folds from
   0.0045 m to 0.002 m. Sleeve shoulder ease dropped from 0.030 m to
   0.014 m, with arm radii capped to measured values and crease amplitude
   reduced roughly in half.
3. **Proper tunic skirt drape.** Below the crotch (where a torso slice is no
   longer meaningful) the skirt is now interpolated from the measured hip
   section at z = 0.86 m to a hem envelope derived from the outer thigh
   measurements, giving a real 1902 tunic skirt over the thighs rather than
   a collapsed strip or a tube.
4. **Breeches, puttees and boots reshaped.** Breeches ease reduced from
   0.021-0.050 m to 0.008-0.016 m with only a modest knee blouse; they
   overlap over the top of the puttees/jackboots (no knee gap). Puttee ease
   reduced from 0.010 m + 0.008 m calf to 0.0045 m over the real calf, with
   wrap ridges 0.0036 m. British ankle boots and German jackboot shafts now
   fit the measured ankle/calf (+0.008 m leather) and overlap under the
   breeches; soles/heels/toe caps retained.
5. **Webbing and kit rescaled to the slimmer body.** Belt/strap offsets
   reduced from 0.012-0.016 m to 0.0065-0.009 m, pouch depth/width and
   spacing re-flowed to avoid overlap on the slimmer waist, pack/roll/
   haversack/bread bag/canteen reduced and brought close to the body, and
   the water bottle/roll given more realistic proportions.
6. **Head/hair/helmet fixes.** Removed the full-face hair mask by restricting
   hair to the nape/sides below the helmet rim; Brodie bowl flattened and
   widened to Mk I proportions; Stahlhelm profile rebuilt with a rounded
   dome (no Pickelhaube-like peak), eye-line-relative rim so eyes are
   visible, and a smaller crown so the head no longer pokes through.
7. **Lighting artifact fixed in the probe.** The halftone/dotted face pattern
   in earlier screenshots was Godot's stochastic PCSS noise under the helmet
   brim, not texture data; the probe now uses crisp PCF soft shadows with
   `light_angular_distance = 0`.
8. **Mirrored-box fix found during silhouette checks.** `frame_matrix()` for
   beveled boxes/pouches/packs/buckles was left-handed, so those meshes were
   exported inside-out (culled front faces made pouches look hollow and
   buckles/pack fronts render from the back). The frame basis is now
   right-handed; German ammunition pouches, bread bag, pack, buckles and
   bayonet guard render as solid closed volumes.
9. **Chinstrap jaw fit.** The chinstrap path is now derived from the actual
   front-of-face chin vertices (eyebrow-to-chin range) instead of a fixed
   offset from the head centre, so both the taller German head and the
   British head get a strap that passes under the chin rather than burying
   its middle in the jaw. Collars were lowered and closed as a clean stand
   collar for both factions.

## Seam, Intersection and Polygon-Artifact Pass (Feedback Iteration 2)

User feedback: "there are some weird things that happen where different
polygons meet sometimes especially different materials". High-res crops
(`inspect_r1`) located the actual causes; fixes now in the generator:

1. **Twisting strap/ribbon geometry.** `common.ribbon_mesh` now projects
   vertex normals perpendicular to the path tangent and propagates a stable
   side vector, eliminating flipped ribbon faces and twisted shoulder straps,
   chinstraps and webbing edges.
2. **Breeches poking through the tunic skirt / ragged hem.** `TunicSurface`
   derives the skirt hem from the hip anchor + thigh/breeches envelopes with
   fold clearance; the hidden upper breeches (`z > 0.80`) taper into the hip
   and waist inside the tunic. German jackboot shaft top raised to 0.494 m
   and both breeches hems lowered (Brit 0.456, Ger 0.436) so the bloused hem
   always overlaps the puttee/boot top - this specifically closes the bright
   knee gap that showed up in the first cohesion render.
3. **Pocket / placket / collar interpenetration.** Pockets moved outward
   (breast +/-44 deg Brit, +/-43 deg Ger; skirt +/-46/45 deg) with smaller
   offsets/thickness, flaps lifted and buttons raised; placket buttons and
   shoulder-strap buttons raised; collar radius widened so the tunic top and
   neck sit inside it; tunic top capped (`cap_end=True`). No more pocket inner
   faces z-fighting the tunic or dark slits where flaps meet cloth.
4. **Boot z-fighting, notches and eyelet shards.** Boots are now one
   continuous `extract_foot_shell` upper (body-group vertices only, tucked
   2.5 mm below the sole top, smoothed, decimated at higher target, doubles
   welded + normals recalculated); separate shaft and duplicate toe-cap
   overlay shells were removed. British ankle boots have 4 short instep lace
   bars (no eyelets). Soles/heels remain separate extruded solids.
5. **HairCap black block / blue sliver / skin pokes.** Separate hair-shell
   geometry removed; cropped scalp/nape hair is painted on the skin shader in
   object space with strand variation, roughness and bump, with an ear
   exclusion mask. No shell can intersect ears or z-fight the skin.
6. **Floating/gapped German chinstrap.** Chinstrap path is a smooth
   parametric U (cosine x/zy profile) around the jaw from one helmet side to
   the other, with the buckle placed on the path - no hooks or kinks.
7. **Y-straps, webbing and canister.** Shoulder straps use a front/back theta
   profile that routes between placket and pockets with a BVH bridge over the
   shoulder top (extra 0.016 m clearance); German Y-straps rewritten
   front -> shoulder -> back convergence into the back pad -> rear belt with
   buckles; gas canister centred on the spine (`can_x = 0.0`) with straps
   re-routed around it.
8. **Probe face stipple.** The mottled shadow on faces was Godot stochastic
   PCSS noise, not geometry; probe now uses PCF soft shadows with
   `shadow_blur = 0`, filter quality 1 and `light_angular_distance = 0`.

### Mesh-integrity audit (new `tools/ww1_art/audit_ww1_meshes.py`)

Blender headless read-back of the committed GLBs after position welding
(iteration 4 build; degenerate faces are dissolved before export):

| Asset | Tris | Degenerate | Exact dup | Loose verts | Non-manifold edges | Boundary edges | Bad winding | UV outliers | Self-overlap same-mat | Self-overlap cross-mat |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| british lod0 | 34,529 | 0 | 0 | 0 | 50 | 763 | 0 | 0 | 12,298 | 1,659 |
| british lod1 | 13,181 | 0 | 0 | 0 | 12 | 677 | 0 | 0 | 6,362 | 884 |
| british lod2 | 5,052 | 0 | 0 | 0 | 0 | 822 | 0 | 0 | 4,856 | 0 |
| british fp_arms | 10,648 | 0 | 1 | 0 | 9 | 196 | 0 | 0 | 2,539 | 0 |
| german lod0 | 33,581 | 0 | 0 | 0 | 36 | 393 | 0 | 0 | 8,971 | 1,236 |
| german lod1 | 13,192 | 0 | 0 | 0 | 24 | 310 | 0 | 0 | 4,668 | 919 |
| german lod2 | 5,083 | 0 | 0 | 0 | 0 | 397 | 0 | 0 | 3,506 | 0 |
| german fp_arms | 10,688 | 0 | 0 | 0 | 4 | 135 | 1 | 0 | 2,428 | 0 |

The audit reads the FP mesh object only (10,648/10,688 tris) while the
validator counts the exported primitive set (10,658/10,692); both are inside
the 8-12k target. Degenerate/duplicate/loose-vertex/winding/UV checks are
clean or near-zero: 0 degenerate triangles, 0 duplicate triangles on every
LOD (1 duplicate triangle on British FP arms from the capped-sleeve fill),
0 loose vertices, 0 UV outliers on every asset, 0 bad-winding edges (1 on
German FP arms), and no unweighted vertices on every LOD; residual non-manifold
edges (50/36 on the two LOD0 meshes, 12/24 on LOD1, 9/4 on FP arms, 0 on LOD2)
are dozens out of ~33k from small overlapping hardware/ribbon-end pieces (not
visible in
renders) and remain listed as a cleanup item. Boundary edges
are expected open garment hems/caps, alpha cards, single-sided Brodie net
cords and solidify rims. BVH self-overlap is reported as a diagnostic only
(intentional layered garment/gear shells): same-material and cross-material
non-adjacent intersecting triangle pairs on LOD0 come mostly from layered
cloth/webbing/straps, the scrim net/scraps and pouches sitting on the body;
no duplicate triangles were found and no cross-material overlap appears as
visible flicker in the current renders.

## Grounded-Realism Cohesion Pass vs Terrain / Trench Kit

User feedback: characters still read cleaner/more cartoonish than the
completed terrain/trench-kit streams; raise detail, palette, wet/muddy
response and lighting cohesion. Changes in this iteration:

- **Palette matched to the muted Somme earth/palette.** Khaki drab moved from
  saturated yellow-khaki (`#685b3f`) to grey-olive drab (`#5b5442`); German
  feldgrau from green (`#505b51`) to desaturated grey-green (`#484f48`);
  webbing/canvas/puttees/leathers/brass/steel/helmet paint similarly graded
  down in saturation and value. Comparison sheets show the cloth now sits in
  the same value/chroma range as the kit burlap/timber and terrain mud.
- **Weathering / wetness response in every zone shader:** stronger lower-leg
  mud gradient and splat/clod masks (puttees/breeches/boots/hems), damp
  patches darkening cloth and lowering roughness (soaked wool sheen), wet
  leather band and mud clods on boots, rust/damp streaks and stronger paint
  chipping/wear on helmets/fittings, damp puddles on ground. Character cloth
  roughness variation + stronger weave bump; leather adds vertical/flex
  crease bump over grain; helmet paint is now matte (rough 0.72, metallic
  0.36) instead of glossy plastic; boots similarly matte and darker.
- **Faces / skin:** skin tint desaturated/greyed, base roughness raised from
  waxy 0.44-0.62 to matte 0.52-0.70 with a faint T-zone sweat sheen, added
  hand/forearm/neck grime, cheek/brow soot smudges, and object-space
  stubble/beard/moustache shadow (stronger on the older British face) with
  fine stubble bump. Hair remains painted scalp/nape strands (no shell).
- **More cloth form with no extra triangles:** tunic body folds +40%,
  sleeve elbow/forearm crease amplitude +55-65%, breeches knee/thigh folds
  +30%, puttee spiral wrap ridge amplitude 0.0034 -> 0.0040 m. Existing
  period detail stays: pleated breast pockets, flaps/studs/buttons, placket,
  stand collars, shoulder straps, cuff bands/buttons, puttee top tapes,
  boot laces/sole/heel, helmet rims/liners/vent lugs/chinstraps, 1908
  webbing with five pouches/buckles/loops, pack+roll, haversack, bottle,
  bayonet frog, German Y-straps/back pad, bread bag, canteen/cup and centered
  canister.
- **Probe environment matched to terrain:** same ACES exposure 0.88,
  contrast 1.15, saturation 0.90, overcast cool sky + bright horizon, muted
  low sun 1.52 with crisp 2048 shadows, cool fill 0.42, light depth fog;
  probe-only procedural wet-mud ground shader with puddles/chalk flecks
  replaces the flat beige plane (flat at the boots, low-poly lumps only
  outside 2.6 m, rotated/quintic noise so no grid tiling).
- **Real trench-kit props for the cohesion check:** the probe optionally
  imports five CC0 kit GLBs (sandbag parapet/pile, ammo crate, duckboards,
  barrel) with their committed 1K albedo/normal/ORM maps, temporarily copied
  into the scratch project only. `cohesion_*` shots and the two comparison
  sheets place the characters in the same frame/palette/light as kit and
  terrain references.
- **Observed cohesion result:** at 3-10 m the characters now share the wet
  drab/feldgrau/mud palette, matte cloth and mud-stained lower legs with the
  trench/kit; cloth folds and leather gear read as weathered field kit rather
  than clean plastic, and the kit props (burlap sandbags, wet timber) do not
  look like a different art style in the same frame. Remaining differences:
  characters have no dirt caked as deeply/high as the kit burlap and boots
  still have smooth continuous leather; faces/skin remain smoother and more
  uniform than the photographic source textures; the hero kit textures are
  1K with strong scanned grit while character uniform/gear atlases bake
  lower texel density on gear (512) and skin (1K); the probe has no real
  terrain geometry/trench walls/volumetric fog, only matched ground/light,
  so true in-scene integration remains a Gate 1 review item.

## Polish Iteration 3 - Grip Poses, Faces, Gear Detail and Material Response

Feedback from the integrated bay review (`INTEGRATED_BAY.md`) flagged the
soldiers as the weakest realism link next to the trench/weapon assets: open
rest-pose fingers, large pale first-person hand, smooth doll-like faces,
canister/Y-strap conflict, smooth boots/helmets, soft 512/256 gear maps and a
cleaner upper torso than legs. This branch (based on
`lookdev/integrated-bay` @ `784a870`) addresses those points without changing
the 53-bone/30-finger rig, LOD triangle targets or material-slot budgets.

### A. Rifle/grip finger poses (`grip_poses.json`)

- **File:** `game/assets/ww1/characters/grip_poses.json` (CC0-1.0, generated
  deterministically by `tools/ww1_art/build_grip_poses.py`, validated by
  `validate_ww1_characters.py`).
- **Poses (6):** `rifle_right_grip` (index finger along the stock wrist onto
  the trigger, middle/ring/pinky wrapped around the small of the stock, thumb
  closing over the wrist), `rifle_left_support` (cupped left hand under the
  fore-end, fingers curling up the far side, thumb up the near side),
  `relaxed`, `crate_rest` (flat splayed palm for a crate lid/sandbag),
  `mills_hold` (two-hand Mills No.5 hold) and `fp_rifle_grip` (combined
  right + left rifle grip for the first-person arms rig).
- **Bone coverage:** every pose stores all **30 finger bones** (thumb, index,
  middle, ring and pinky x 01/02/03 x `l`/`r`), neutral `[0, 0, 0]` for the
  non-acting hand, plus an optional `wrist_deg` hand-local delta. Local +X is
  the curl axis for every finger bone on both hands (curls toward the palm).
- **Schema (v1):**

```json
{
  "schema": "janus-ww1-character-grips-v1",
  "version": 1,
  "rig": {
    "preset": "MPFB2 game_engine", "bone_count": 53, "finger_bone_count": 30,
    "finger_bone_names": ["index_01_l", "... all 30 names ..."]
  },
  "conventions": {
    "delta_space": "bone rest-local axes: pose_local_quat = rest_local_quat * delta_quat",
    "euler_order": "XYZ (Rz*Ry*Rx), matching Blender Euler('XYZ'); quat_xyzw is authoritative",
    "quat_layout": "[x, y, z, w]",
    "curl_axis": "local +X for every finger bone curls toward the palm on both hands",
    "wrist": "optional wrist_deg is a hand-local delta applied after the hand is posed by IK: hand_global_quat = hand_global_quat * euler_quat(wrist_deg)",
    "godot_apply": "soldier_poser.gd applies a pose after solve_fk()/ik_arm(): set _override_rot[i] = parent_global * (rest_local_rot[i] * delta_quat) for each listed finger bone, then call solve_fk()",
    "blender_apply": "pose_bone.rotation_mode = 'QUATERNION'; pose_bone.rotation_quaternion = Quaternion((w, x, y, z)) from quat_xyzw"
  },
  "poses": {
    "rifle_right_grip": {
      "label": "...", "description": "...", "hand": "r", "wrist_deg": [0, 0, 0],
      "bones": {
        "index_01_r": { "euler_deg": [19.0, 0.0, -4.0], "quat_xyzw": [0.164947, -0.00576, -0.034421, 0.985685] },
        "...": "all other finger bones"
      }
    },
    "rifle_left_support": { "...": "..." },
    "relaxed": { "...": "..." },
    "crate_rest": { "...": "..." },
    "mills_hold": { "...": "..." },
    "fp_rifle_grip": { "...": "..." }
  }
}
```

- **Runtime application (`lookdev/integrated_bay/soldier_poser.gd`):**
  `poser.apply_grip_pose(grip_doc, side, pose_name)` was added. Call it after
  the body/arm IK is solved (`solve_fk()` / `ik_arm(...)`) and call
  `solve_fk()` once more. `side` may be `"r"`, `"l"` or `""`; `pose_name` is a
  key in `grip_poses.json` (or pass a pose dictionary directly without
  `pose_name`). `integrated_bay_lab.gd` now loads
  `res://game/assets/ww1/characters/grip_poses.json` at startup and applies
  `rifle_right_grip` + `rifle_left_support` to every posed rifleman and
  `fp_rifle_grip` to the first-person arms rig.
- **Verified in the probe:** `lookdev/characters_probe/main.gd` now copies
  `soldier_poser.gd`, `grip_poses.json` and the SMLE / Gewehr 98 / Mills
  LOD0 GLBs into the scratch project and renders posed British/German
  soldiers aiming their rifles with the grip presets applied (right hand
  outer/inner/trigger/top closeups, left hand outer/inner closeups, both-hands
  3/4, 5 m aim), relaxed and crate-rest hands, the Mills hold and the
  first-person hip grip. Shot names: `1920x1080_grip_{british_smle,german_g98}_*`,
  `1920x1080_grip_{relaxed,crate_rest}_{right,left}_hand.png`,
  `1920x1080_grip_mills_hold_{right_hand,left_side}.png`,
  `1920x1080_grip_fp_british_smle_hip.png`.
- **Observed (iteration 3, superseded by iteration 4):** the authored presets
  were applied at runtime, but the follow-up 1080p review showed the hands
  still floated/clawed because the hand rest pose/axes were guessed. Iteration
  4 replaces these with per-weapon physical solves, detailed hands and a
  two-arm FP rig.

### B. Faces / heads

- **Distinct facial structure via MPFB targets:** British uses
  `head-square`, chin width/prominence, nose hump/width, brow/cheek bones,
  temple width, eye bags and a thinner upper lip; German uses `head-oval`,
  prominent chin/height, leaner cheeks, brow/cheek bones, longer/deeper nose,
  ear wings, forehead projection and lip volume. Face-only targets keep the
  body/garment landmark measurements valid; British age macro raised to 0.60
  and German kept younger (0.44) with `young_caucasian_male2` skin instead
  of the shared texture.
- **Skin shader:** blotchy ruddiness/freckle mottle, warm nose/cheek/ear
  tones, cool under-eye shadow and eye-bag line, dark upper lash line and lid
  crease, pink tear duct, lip colour/vermilion border/highlight/crease lines,
  a British brow scar, soot smear on one cheek, mud flecks, stronger hand
  grime/tan/soot, T-zone/damp sweat sheen, stronger pore + wrinkle + lip +
  stubble normal detail, and a lash-line/eye-socket wetness response.
- **Stubble/hair:** per-faction stubble (British 0.40 with a fuller
  moustache, German 0.34 light stubble/moustache), jaw/chin/neck beard
  shadow, sideburns, and richer painted nape/sideburn hair with strand
  streaks/clumping and stronger bump (no hair shell).
- **Eyes:** MakeHuman eye texture is graded so the sclera reads warm off-white
  instead of glowing glass, iris/pupil contrast is deepened with a dark
  limbal mix, iris roughness drops to 0.045 (wet cornea highlight) while the
  sclera sits at 0.24.
- **Brows/lashes:** cards are re-shaded from the CC0 hair-stroke textures
  with dark roots, lighter hair-tip strands and strand-bump normal detail
  instead of a flat dark decal tint.

### C. Gear, helmet, boot and cloth detail

- **German canister/Y-strap conflict fixed:** the canister is moved back to
  `cy + ry + 0.104` (clear of the back pad, cross-stitched pad and ring) and
  raised to `z = 1.090..1.302`; the lower Y-straps route outward around the
  canister with a side bow; the canister now carries a rolled lid rim,
  carrying handle, two canvas retention bands, two vertical leather saddle
  straps with buckles and belt straps. The brown wedge that poked through the
  canister base in the previous back-hip shot is gone.
- **Brodie Mk I:** shallow battle dents + rim wobble in the bowl/brim
  geometry, wavy rolled-rim bead, three-ring inner liner, chinstrap frame
  buckle/keeper/end tab, a hessian **scrim net** over bowl and brim (10
  single-sided cords + 3 bowl rings + 1 brim ring) and two torn burlap
  **scrim scraps** tied over the net.
- **Stahlhelm M1916:** dented shell, stepped/flared rim profile with rolled
  inner lip, hollow tube ventilation lugs with dark vent recess and bolt,
  liner rivets above the temples, thin dark inner liner band tucked below the
  rim (no bright piping on the rim edge), frame-buckled chinstrap.
- **Boots:** British ankle boots now have sculpted vamp creases, leather
  tongue, 4 pairs of brass eyelets (cheap 6x2 torus) and crossed laces
  (X pairs + bottom/top bars) plus steel heel plate. German jackboots have
  ankle crease folds, steel heel plate and a rear shaft seam. Heel plates
  are fitted arcs hugging the heel (replacing the previous straight fin).
- **Webbing/straps/pouches:** all pouches get folded flap lips, edge stitch
  ridges and thicker bodies; belt buckles get prongs, keeper loops and belt
  keepers (6 per belt); pack gets side pockets, stitched flap, strap keepers
  and roller buckles; haversack gets pleats, gussets, closure strap + buckle
  and two bottle cradle ties; bread bag gets pleats/gussets, flap lip, straps
  with buckles; canteen gets a felt-cover seam band and cup strap; chinstraps
  get frame buckles + keeper + stitched tab; small buckles get prongs.
- **Puttees:** sharper overlapping wrap edge step, top tape band, a diagonal
  tie tape, outer knot and a short tucked tab; breeches get stronger knee,
  seat and hem-gather folds; sleeves get stronger elbow/forearm/cuff gather
  folds; tunic gets belt blousing, back drape, shoulder-blade pull and
  chest tension folds plus a centre-back seam ridge.
- **Mud/damp on upper body:** cloth shaders add upper-body/back/sleeve mud
  splashes and clods, stronger damp patches and lower wet roughness; leather
  adds splatter/wet sheets and edge scuff; painted metal adds stronger rust
  halos, doubled chip masks, mud splats/clods and larger dent bump.
- **Atlas sizes:** gear albedo/normal raised 512 -> **1024** and gear ORM
  256 -> **512**; skin ORM 256 -> **512**. Uniform stays 2048 albedo/normal +
  512 ORM; skin stays 1024 albedo/normal. Max runtime map remains 2K.
- **FP arms:** share the improved skin atlas (darker/grimier hands) and the
  hand/finger geometry is slimmed ~5.5% around each wrist pivot in the FP
  mesh only; `fp_rifle_grip` pre-poses both hands at runtime.

## Polish Iteration 4 - Physical Weapon-Fit Grips, Hand Detail and Two-Arm FP Rig

Follow-up review of the iteration 3 grip shots at 1080p showed the authored
presets still floating/clawing: the MPFB hand rest pose is already curled, the
hand-bone local axes are twisted ~45 deg from the palm plane, the guessed
world orientation mis-mapped the knuckle row/curl axis, the trigger guard and
other shells were accepted as contact surfaces, node translations on the
weapon GLBs (Bolt/Trigger/Magazine/Sling) were ignored, and the first-person
shot showed a single oversized sleeve with a bare hand hovering near the
trigger and no visible left support hand. This pass replaces the guessed
orientation with physical solves against the committed weapon meshes and
rebuilds the hand and FP presentation.

### A. Weapon-local grip solves (`grip_poses.json` v2)

- **Files:** `game/assets/ww1/characters/grip_poses.json` (generated by
  `tools/ww1_art/build_grip_poses.py`, checked by
  `tools/ww1_art/validate_ww1_characters.py`).
- **Offline solver (scratch tooling outside the repo):** extracted the
  hand/finger-weighted vertices (right 777 / left 707 British, 777 / 707
  German) in hand-bone-local coordinates from the committed LOD0 GLB, loaded
  the SMLE / Gewehr 98 LOD0 GLBs with their node transforms, split the meshes
  into connected components and built per-component signed-distance sets.
  Hand contacts target the main wooden stock component (SMLE 5,516 tris,
  G98 6,344 tris); the right index tip targets the Trigger component;
  penetration is checked against the wooden stock + trigger (2.6 mm
  allowance) and the SMLE protruding magazine box (1 mm clearance). 31 free
  parameters (hand translation 3 + rotation vector 3 in the fitted base frame,
  4 fingers x [rx1,rx2,rx3,rz1], thumb 9) were optimised with Adam + coordinate
  polish inside anatomical joint bounds. The left support hand adds spread
  priors (index..pinky along the fore-end, fingers wrapping the right side,
  thumb on the left side, palm under the fore-end) and an up/right palm-normal
  prior; the SMLE support palm target sits ahead of the magazine
  (weapon-local z = -0.312 m, G98 z = -0.222 m).
- **Pose set (11 poses x 30 finger bones):** solved
  `rifle_right_grip_smle`, `rifle_left_support_smle`,
  `rifle_right_grip_g98`, `rifle_left_support_g98`; legacy aliases
  `rifle_right_grip` / `rifle_left_support` (SMLE solves); `relaxed`,
  `crate_rest`, `mills_hold`; combined `fp_rifle_grip` (SMLE left + right)
  and `fp_rifle_grip_g98`.
- **`weapon_fit` section (v2, per weapon and hand):** canonical pairing is
  SMLE = British hand solve, Gewehr 98 = German hand solve. Each entry stores
  the hand bone head `wrist_pos_m`, hand bone global orientation
  `hand_rot_quat_xyzw` (x, y, z, w) in **weapon-local glTF coordinates**
  (X right, Y up, Z back, metres; the same frame as the weapon GLB and the
  Godot skeleton model space), the pre-solved finger `pose` name and solver
  diagnostics:

```json
"weapon_fit": {
  "smle_no1_mk3": {
    "right": {
      "pose": "rifle_right_grip_smle",
      "wrist_pos_m": [0.03366, 0.03006, 0.09471],
      "hand_rot_quat_xyzw": [-0.918333, -0.040417, 0.358652, 0.162483],
      "diagnostics": { "cost": 1049.6, "pen_min_mm": -3.6, "pen_below_3": 1 }
    },
    "left": {
      "pose": "rifle_left_support_smle",
      "wrist_pos_m": [-0.0721, -0.02799, -0.28349],
      "hand_rot_quat_xyzw": [-0.754125, -0.539344, -0.246475, 0.282231],
      "diagnostics": { "cost": 1441.9, "pen_min_mm": -4.7, "pen_below_3": 2 }
    }
  },
  "gewehr_98": { "right": { "...": "rifle_right_grip_g98" }, "left": { "...": "rifle_left_support_g98" } }
}
```

- **Solver residuals (full weapon mesh check after polish):**

| Weapon / hand | Cost | Min signed pen (mm) | Verts < -3 mm | Notes |
|---|---:|---:|---:|---|
| SMLE right (British hand) | 1049.6 | -3.6 | 1 / 129 | palm centre 1.5 mm, index pad on trigger target, middle/ring/pinky tips 2-3 mm |
| SMLE left (British hand) | 1441.9 | -4.7 | 2 / 124 | palm centre +2.6 mm, pinky/tips 1.5-4.5 mm, thumb wraps left side (+1.8 mm base); heel/thenar pads float 27-35 mm off the narrow fore-end |
| G98 right (German hand) | 1536.5 | -3.9 | 2 / 135 | pinky/ring joints at their tight-curl limits |
| G98 left (German hand) | 1416.5 | -5.0 | 2 / 127 | palm centre +2.0 mm, fingers wrap right side, thumb on left |

- **Runtime API (`lookdev/integrated_bay/soldier_poser.gd`):**
  - `ik_arm_transform(side: String, wrist_target: Vector3, hand_global_rot: Quaternion, pole: Vector3)` - two-bone IK for the arm with an explicit authoritative hand orientation (replaces the old hand-direction hint).
  - `apply_weapon_fit_arm(grip_doc: Dictionary, weapon_id: String, side: String, xf: Transform3D, pole: Vector3) -> bool` - `xf` is the weapon transform in skeleton model space; resolves `weapon_fit[weapon_id][right|left]` (`side` `"r"`/`"l"`), sets `wrist_model = xf * wrist_pos_m` and `hand_global_rot_model = xf.basis.get_rotation_quaternion() * hand_rot_quat_xyzw`, runs the arm IK and applies the referenced pose's rest-local finger deltas. Call `poser.solve_fk()` before and after.
  - Integration recipe:
    ```gdscript
    poser.solve_fk()
    poser.apply_weapon_fit_arm(grip_doc, weapon_id, "r", xf, pole_r)
    poser.apply_weapon_fit_arm(grip_doc, weapon_id, "l", xf, pole_l)
    poser.solve_fk()
    ```
  - Godot FK verification: with an identity-ish reachable test transform, `poser.bone_pos()` for `hand_r`, `index_01..03_r`, `middle_03_r`, `thumb_03_r` matched the offline FK to <0.01 mm, so the exported quats/finger deltas map exactly.
  - `integrated_bay_lab.gd::_solve_arms_for_weapon()` now uses `weapon_fit` for both hands (legacy hand-direction fallback kept only if a weapon lacks a fit). `build_grip_poses.py` remains deterministic and stdlib-only (fitted numbers are embedded as static tables).

### B. Hands: geometry, nails, texture, arm reach

- **LOD0 hand mesh:** hand/forearm region raised from 1,700 to **3,849 tris**
  (`decimate_region(hand_obj, 3850)`; head lowered 6,900 -> 6,600 so LOD0 stays
  inside the 25-35k target). LOD0 totals British 34,529 / German 33,581 tris.
- **Nail plates:** `build_hand_nails()` adds a curved 4x4 plate with 0.42 mm
  solidify on the dorsal side of every distal phalanx (10 plates, rigid to
  `thumb/index/middle/ring/pinky_03_l/r`), sized to ~52% of the fingertip half
  width and 42-90% of its length, offset 0.26-0.56 mm above the skin. Baked as
  a separate `SkinNails` zone into the skin atlas (`make_nail_zone`: muted
  pink-brown tint `#967a68` / `#9a7f6d`, longitudinal streaks, dirty low
  streaks, roughness 0.36-0.54, subtle streak bump).
- **Skin shader (hands):** existing hand grime/tan/soot masks plus new
  knuckle/palm-crease dirt (`hand_crease`), tendon/vein colour shifts
  (`hand_tendon`) and a hand-height normal contribution (hand-only noises added
  to the skin bump chain). All confined to the hand region (`abs_px` mask), so
  faces are unchanged.
- **Arm reach:** MPFB length targets `measure-upperarm-length-incr` 0.50 and
  `measure-lowerarm-length-incr` 0.50 lengthen both arms (upper 0.245 ->
  0.280 m, lower 0.224 -> 0.256 m, ~0.535 m shoulder-to-wrist reach) so the
  support hand can reach the fore-end ahead of the magazine and the FP arms
  reach both grips without IK clamping.
- **Budget trims to pay for +2.1k hand/nail tris:** tunic body 36x19 ->
  34x18 rings, sleeves 14 -> 12 segments, breeches 16x14 -> 14x13, puttees
  12x19 -> 10x15, boots 1,070 -> 850, jackboots 1,950 -> 1,700, Brodie net
  meridian cables 10 -> 9 and latitude rings 3 -> 2. LOD0/LOD1/LOD2 triangle
  targets still met.

### C. First-person arms: dedicated atlas, upper-arm sleeves and two-arm rig

- **Dedicated FP hand atlas:** `build_fp_arms()` now extracts only the
  hand/finger faces from LOD0 (plus the nail plates), subdivides once
  (3,849 -> ~15k), decimates the hand to 4,900 tris, joins the nail plates,
  unwraps to a dedicated atlas and bakes a **hand-only 2K atlas** (`*_fp_hand_albedo.jpg`, `*_fp_hand_normal.jpg` 2048; ORM 512) using the same
  skin + nail zones. The FP arms GLB therefore has 2 materials:
  `M_*_uniform` (LOD0 2K uniform atlas, sleeves) and `M_*_fp_hand` (dedicated
  hand atlas). `manifest.json` records `fp_hand_textures` and the textured map
  sizes; the extra maps live in `*_fp_hand_{albedo,normal,orm}.jpg`.
- **Sleeves:** cropped from LOD0 with `upperarm_l/r`, `lowerarm_l/r` and hand
  weights (previously lower-arm only), so the forearm sleeve continues past
  the elbow instead of ending in an open tube near the camera; boundary loops
  are capped with `cap_open_boundaries()` (bmesh `holes_fill`). Sleeves are
  decimated to <= 4,800 tris. FP arm totals: British `10,658` tris,
  German `10,692` tris (both inside 8-12k, 2 material slots, 53/30
  bones).
- **FP rig (`integrated_bay_lab.gd::_build_fp_rig` and probe
  `_render_fp_grip`):** the SMLE is positioned in camera space by anchoring
  the fitted right wrist: `inner.rotation_degrees = (1.5, 8.0, -8.0)`,
  `inner.position = (0.100, -0.055, -0.145) - basis * wrist_pos_m(right)`
  (sling hidden). Both arms are solved from `weapon_fit.smle_no1_mk3`
  transformed into the FP arms model space (`model_xf = Basis(UP, PI)` at
  `(0, -1.60, -0.085)`; poles down-outward in camera space): right hand wraps
  the stock wrist with index pad on the trigger, left hand cups the fore-end
  ahead of the magazine, with both sleeves entering from the bottom of frame.

### D. Probe diagnostics and iteration evidence

- **Probe (`lookdev/characters_probe/main.gd` + `run_probe.py`):**
  `_pose_rifle_grip()` uses `apply_weapon_fit_arm()` for both hands (weapon id
  from `grip_poses.json`); `_weapon_data()` `support` points updated to the
  fitted fore-end locations (`SMLE z -0.312`, `G98 z -0.222`); left-hand
  closeup cameras were re-centred on the fitted fore-end grip and moved to the
  front side of the sleeve; added `1920x1080_grip_*_left_hand_top.png`; FP
  checks now render `1920x1080_grip_fp_british_smle_hip.png`,
  `1920x1080_grip_fp_smle_{right_close,left_close,both_3q,trigger_under}.png`.
- **Iteration trail (temp, outside repo):**
  `...\lookdev-shots\characters\polish\hands_iter1` (pre-fix: API key
  mismatch fell back to legacy hand-direction IK - clawed hand, exposed by
  inspecting these shots), `hands_iter2` (weapon-fit active: grip physically
  correct but oversized bright nails, sleeves cut at elbow, FP right hand
  cropped low), `hands_iter3` (re-framed closeups + raised FP anchor; verified
  final camera framing), and final set `C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\characters\polish\final_shots_v4`.
- **Final diagnostics (1920x1080, outside repo):**
  `C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\characters\polish\final_shots_v4\1920x1080_grip_*` and `C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\characters\polish\final_shots_v4\1920x1080_grip_fp_*.png`.
  `C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\characters\polish\integrated_v4\1920x1080` re-renders the eight integrated-bay stations including
  `first_person_trench_1920x1080.png` with the two-arm FP rig.
- **Observed in the final closeups:** right hand palm/back wraps the stock
  wrist with the index finger pad sitting on the trigger blade (seen from
  below/front and right side); middle/ring/pinky fingers wrap under and up the
  left side; left support hand cups the fore-end ahead of the SMLE magazine
  with four fingers wrapping up the right side and the thumb on the left; FP
  hip view shows both khaki sleeves entering from the bottom corners, the
  right hand on the stock wrist near the trigger and the left hand under the
  fore-end, with the SMLE muzzle converging toward screen centre.
- **Remaining weak spots (honest):**
  - The fore-end is narrow (~30 mm), so the left palm heel/thenar pads still
    float 27-35 mm off the wood; contact is carried by the palm centre, finger
    pads and thumb, not a flat palm wrap.
  - Minimum signed penetration reaches -4.7 to -5.0 mm at 2 vertices on the
    left-hand fits (skin pinch into the fore-end at the tightly curled finger
    base); right-hand fits stay at -3.6 to -3.9 mm (1-2 verts). Not visible at
    gameplay distance but present in extreme closeups.
  - Some solved finger joints sit at joint limits (e.g. G98 right little
    finger 88 deg proximal curl; left-hand ring/middle spread rz at -31.5 deg),
    so the G98 trigger grip reads slightly tighter/more cramped than the SMLE
    one.
  - From the left side, the support-hand thumb reads as a short tucked shape
    rather than a prominent wrap; the hand-solved thumb pad contacts the left
    side but the silhouette is weak in `left_hand_outer`.
  - Nail plates are still simple curved 4x4 plates; after halving their area,
    toning the tint darker and cutting solidify to 0.42 mm they read as
    subdued natural nails, not sculpted cuticle/fold geometry.
  - The FP sleeves still read thick at the cuff in extreme closeup
    (`grip_fp_smle_left_close`), and the FP rig has only the single SMLE hip
    hold (no aim/ADS, bolt-cycle or reload pose; no G98 FP rig).
  - Hand LOD0 geometry is 3,849 tris (2.3x iteration 3, ~3.6k of the LOD0
    budget); knuckles/tendons are still mesh silhouette + normal detail, not
    sculpted anatomy; FP hand atlas `.ctex` pushes FP arms to
    `16.24` / `16.62` MiB (lossless probe import) but the
    two-faction roster total remains inside <= 120 MiB.
  - The solver scripts (`hand_fit.py` / `fit_adam.py`) live in temp scratch,
    not the repo; `build_grip_poses.py` reproduces the JSON from the embedded
    static solves but re-solving from scratch currently needs those scratch
    tools.

## Honest Self-Critique vs Battlefield 1 / Verdun Bar

This is a credible Gate 1 look-dev candidate with readable WW1 silhouettes
and physical material separation, but it is **not yet at the reference bar**:

- **Face / head:** The polish pass removes the blank doll look: the two
  factions now have different head shapes (British square/heavier jaw, bigger
  nose/hump, brow scar, fuller moustache; German leaner oval face, prominent
  chin, longer nose), warmer regional skin tones, lip/eye-socket/lash-line
  shading, strand-shaded CC0 brow/lash cards and a wet-roughness iris. It is
  still an MPFB parametric mesh, not a scan: no hand-sculpted wrinkles,
  pores remain procedural normal/1K albedo detail, brow/lash cards are still
  alpha cards rather than hair geometry, eyes have no refraction/corneal
  bulge and sit in deep helmet shadow in the front 1 m face shot. Stubble and
  moustache read as painted shadow + bump rather than individual hairs.
- **Hands / grip:** `grip_poses.json` v2 now carries physical weapon-local
  solves for the SMLE and Gewehr 98 (`weapon_fit` wrist transform + solved
  finger deltas) applied by `soldier_poser.gd`; the right hand palmar surface
  wraps the stock wrist with the index pad on the trigger and the left hand
  cups the fore-end ahead of the SMLE magazine, in third-person aim/high-port
  poses and in the two-arm first-person rig. Remaining gaps: the left palm
  heel/thenar do not conform to the narrow fore-end (27-35 mm float), the
  tightest hand-fit vertices still sink ~4.7-5.0 mm into the stock/fore-end,
  some finger joints sit at their curl/spread limits (especially the G98
  pinky/ring), the left thumb wrap reads weak from the left side, and the
  solved poses are static rest-local finger deltas per hand (no per-digit IK,
  finger collision or animation). LOD0 hands are 3,849 tris with ten simple
  nail plates; knuckles/tendons are silhouette + normal-map detail.
- **Cloth and folds:** Stronger sculpted folds (belt blousing, back/shoulder
  pull, side tension, elbow/forearm/cuff gathers, knee/seat/hem gathers),
  a centre-back seam ridge and upper-body/back/sleeve mud splashes + damp
  patches make the torso less clean. They remain procedural ring
  displacements + normal-map weave, not hand-sculpted drape; stitch details
  are raised geometry/AO lines, not modelled thread; the tunic hem is still
  a simple thickened edge, and the skirt/trouser folds read regular at
  extreme close-up.
- **Boots/puttees:** British ankle boots now have brass eyelets, a leather
  tongue, crossed laces, vamp crease folds and a steel heel plate; German
  jackboots have ankle creases, heel plates and a rear seam; puttees have a
  sharper wrap-edge step, diagonal tie tape and outer knot. Still stylised:
  jackboot leather is smooth compared with the laced British boot, creases
  are shallow displacement waves, sole edges are simple bevels, and puttee
  wraps remain mathematically regular.
- **Helmets:** The Brodie now carries a wavy rolled rim, dents, inner liner,
  frame-buckled chinstrap, a hessian scrim net and two torn burlap scrim
  scraps; the Stahlhelm has dents, a stepped rim, hollow tube vent lugs with
  vent recesses/bolts, liner rivets, a tucked dark inner liner band and
  heavier paint chips/rust/mud. Still below hero bar: dents are low-frequency
  ring offsets, scrim scraps are clean quad patches rather than frayed
  cloth, net lines are uniform, and the German face shot sees a thick rim/
  liner silhouette that hides the eyes.
- **Y-straps / back kit:** The canister now sits clearly outside the
  Y-strap back pad/ring (no brown wedge clipping through its base) with
  retention bands, saddle straps, buckles, belt straps, lid rim and a
  carrying handle; the back pad has a cross stitch. The canister body is
  still a plain cylinder, its saddle straps are straight ribbons, and the
  lower Y-straps bow slightly off the back surface.
- **Gear:** Pouches, belts, buckles, pack side pockets, haversack/bread-bag
  pleats and canteen cover seam add close-up read and AO breaks; pack/bread
  bag/haversack bases are still rounded boxes with slab pleats, and buckles
  are simple bar frames rather than stamped hardware.
- **Materials/VRAM:** Sized for close-up sharpness: LOD0 uniform 2048
  albedo/normal + 512 ORM, **gear 1024 albedo/normal + 512 ORM**, skin 1024
  albedo/normal + 512 ORM (RGBA with nail zone), and the FP arms add a
  dedicated 2K hand atlas (2048 albedo/normal + 512 ORM). Measured lossless
  `.ctex` footprint is 16.05 MiB (British) / 15.27 MiB (German) per LOD0
  variant, i.e. ~1.3-2.0 MiB above the 8-14 MiB per-variant target on the
  probe's lossless-import metric (the metric is not VRAM compression);
  LOD1 8.44 / 7.98 MiB, LOD2 3.30 / 3.20 MiB, FP arms
  `16.24` / `16.62` MiB. Two-faction LOD0-2 roster total is
  ~54.2 MiB (plus ~33.7 MiB FP arms), inside the <=120 MiB roster budget; in a
  runtime with BC/BPTC compression the true VRAM would be lower. Skin and the
  FP hand atlas are 2K/1K rather than 2K everywhere; packing a shared faction
  atlas or VRAM-compressed import is the clean way to get all variants under
  the per-variant target and 2K LOD0 skin.
- **LODs:** LOD1 (~13.2k) and LOD2 (~5.1k) are automatic collapse decimates
  sharing the same UVs/atlases; 8 m `lod1_8m_check` / `lod2_8m_check` and
  20 m/40 m shots were inspected: silhouettes/colours and material slots hold
  up at gameplay distances, thin net cords/eyelets/laces/nail plates simplify
  or vanish at LOD1/LOD2 without visible tears, and LOD2 still uses only 1
  material. There is no dedicated LOD3/impostor or 0.8-1.5k shadow proxy yet
  (documented as pending in `manifest.json`).
- **FP arms:** `*_fp_arms.glb` now has 2 material slots: LOD0 uniform sleeves
  (upper arm + forearm, capped cut boundaries) and a dedicated 2K FP hand
  atlas (subdivided hand decimated to 4.9k + ten nail plates), `10,658`
  / `10,692` tris total. Both arms are posed at runtime from
  `weapon_fit.smle_no1_mk3` in the integrated bay / probe. It still has only a
  single SMLE hip hold (no ADS/aim, bolt-cycle or reload poses), no G98 FP rig
  variant, an open/uncapped wrist seam hidden inside the cuff, and no
  attachment sockets/animation clips yet.
- **Animation/runtime:** these GLBs contain no animation clips, no `BoneMap`
  resource, no AnimationTree/IK setup and no collision/hitboxes; they are
  look-dev assets only. MPFB `game_engine` bone names and a humanoid mapping
  note are recorded in each `manifest.json`.

## Remaining Work (Gate 1 -> Gate 2)

1. **Gate 1 look-dev review:** mount the polished GLBs in the actual 30 m
   trench bay (re-rendered integrated stations are in
   `lookdev-shots/characters/polish/integrated/`), collect blind-review
   feedback at 1080p (does it read as WW1 under overcast trench lighting?).
2. **LOD/impostor/shadow proxy:** hand/weight-painted or decimation-verified
   LOD1/LOD2 (check face/finger/net collapse), dedicated 0.8-1.5k 1-material
   shadow proxy, and 2-plane/8-view impostor or 1.2-2.5k LOD3.
3. **Atlas/VRAM tuning:** shared faction atlas or VRAM-compressed import so
   the lossless `.ctex` per-variant figures land inside 8-14 MiB and LOD0 skin
   can move to 2K. The dedicated FP hand atlas now exists (2048
   albedo/normal + 512 ORM) and the hand is decimated to 4.9k + nails; FP arms
   are still over the old 14 MiB lossless-ctex mark because of that 2K atlas.
4. **Art pass for Gate 2 bar:** per-weapon grip solves, LOD0 hand detail and
   nail plates, and a two-arm FP rig now exist; remaining: finger IK/collision
   for animation (support-hand palm conformance, joint-limit relief on the G98
   pinky/ring), FP aim/ADS, bolt-cycle and reload poses (and a G98 FP arm
   variant), sculpted cuticle/nail folds and knuckle/tendon geometry, scanned
   or displaced facial micro-detail (wrinkles/pores/asymmetry, hair-card
   brows), eye refraction/wetline, frayed cloth scrim, stamped buckles, modelled
   stitch rows/button threads, softer cloth-pleat topology for
   pack/bread bag/haversack, and fixing the remaining LOD0
   degenerate/non-manifold hardware triangles reported by the audit.
5. **True in-scene cohesion review:** mount the characters inside the actual
   terrain/trench bay + trench-kit scene (not only matched probe light/mud +
   props), render 3-15 m and 40 m gameplay angles under the terrain lighting/
   volumetric fog, compare against the terrain/kit reference sheets and
   capture blind-review notes for Gate 1 sign-off.
6. **Variants:** 3-4 MPFB body shapes/ages, skin/hair variants and
   officer/NCO/kit swaps sharing the same rig/atlas.
7. **Gate 2/3 assets:** `BoneMap` + SkeletonProfileHumanoid verification,
   additional grip/bolt/reload pose library and animation clips,
   dedicated FP arm maps, weapon socket contract update for the support hand,
   and AnimationTree/IK/animation clips per `ANIMATION_FEEL.md`.
