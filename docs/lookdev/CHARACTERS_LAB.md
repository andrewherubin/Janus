# WW1 Character Look-Dev Lab (Gate 1) - British 1916 Rifleman & German 1916 Infantryman

**Status:** Gate 1 look-dev candidates authored, measured, seam/artifact-cleaned,
cohesion-passed and **polish-passed (iterations 3-6)** on branch
`lookdev/characters-polish` (2026-12-27/28; iteration 6: thumb-up
handshake-frame right-hand grip solve with orientation/contact validation,
rebuilt natural-volume FP sleeves with dedicated 2K sleeve atlas, rolled
closed cuffs/strap/brass button, thicker TP sleeves, eye-line aiming stance
with cheek weld/head roll and arm IK poles, aiming/FP/ADS diagnostics and
non-blank/framing gates; iteration 5: anatomical hand sculpt + conformed
nails/cuticle/under-nail dirt, 2K LOD0 skin atlas, snug rolled cuffs + sleeve
folds/dirt, diagnostic framing gate; iteration 4: physical weapon-fit grip
solves for the SMLE / Gewehr 98, detailed LOD0 hands and two-arm first-person
SMLE rig; iteration 3: grip presets, stronger faces, gear/helmet/boot detail,
mud on upper body/helmets, 1K gear maps).
Final iteration 6 (`40eaf3e`) was merged via `lookdev/integrated-bay`
`bc52ad6` into local `ww1/main-integration` (`b6680a8`). Final_v2
integrated-bay renders (1920x1080 + 1600x900), hand/arm/FP diagnostics and
contact sheets were reviewed by the agent acting on the user's delegated
review, and the look-dev visual direction was accepted for progression
(thumb-up/palm-inward trigger hand with index on the trigger pad,
shoulder/cheek-aligned eye-line aiming stance, natural two-arm FP
sleeves/hands, skinning stretch artifacts suppressed); external blind
3-reviewer/manual QA feedback and full Gate 1 sign-off remain pending.

**Gate 1 is NOT fully signed off and Gate 2 has NOT passed** - these are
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
| Mesh | Single skinned mesh, 3 material slots (Uniform: 2048 albedo/normal + 512 ORM; Gear: 1024 albedo/normal + 512 ORM; Skin: 2048 albedo/normal + 512 ORM, RGBA PNG with nail/cuticle/under-nail-dirt zones; LOD1 uses 1K skin downscales), max 4 weights/vertex | Same budgets/materials (Uniform: 2048/2048/512; Gear: 1024/1024/512; Skin: 2048/2048/512) |
| Hands | LOD0 hand/forearm region 4,600 tris (head 6,200) with deterministic anatomical sculpt (knuckle/joint bulges, tapered phalanges, joint creases, dorsal MCP ridges, thenar/hypothenar pads, palm hollow), 10 surface-conformed nail plates + cuticle strips + under-nail dirt crescents, grime/tan/soot + crease/micro-dirt/knuckle colour and 2K skin albedo/normal; arms lengthened via MPFB upper/lower-arm length targets (0.50); right-hand thumb-up handshake-frame weapon-fit solves for each weapon (`grip_poses.json` v3, orientation-gated) | Same hand sculpt/nail/skin treatment; German hand fitted to Gewehr 98 |
| LODs | LOD0 target 25-35k (measured 34,648), LOD1 10-15k, LOD2 4-6k single-material; dedicated `fp_arms.glb` 8-12k / 2 materials (dedicated smooth FP sleeve loft with adult sleeve volume, folds, rolled closed cuff/keeper strap/brass button + dedicated 2K FP sleeve atlas; dedicated 2K FP hand atlas: albedo/normal 2048 + ORM 512; both arms posed at runtime from `weapon_fit`) | Same chain (LOD0 34,112) |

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
#     the scratch project, applies grip_poses.json and renders closeups; the
#     probe runs check_shots.py automatically and writes diag_check.json):
python lookdev/characters_probe/run_probe.py `
  --assets game/assets/ww1/characters `
  --godot "C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe" `
  --shots C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\characters\polish\grips `
  --grips-only
# Standalone non-blank/foreground re-check of the diagnostic PNGs (stdlib only,
# parallel decode of all *grip*.png at 1920x1080 and 1600x900):
python lookdev/characters_probe/check_shots.py `
  --shots C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\characters\polish\final_shots_v6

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
  --shots C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\characters\polish\final_shots_v6

# 6. Integrated bay re-render (all eight stations, 1920x1080 + 1600x900)
& "C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe" `
  --headless --path . --import --quit
& "C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe" `
  --path . res://lookdev/integrated_bay/integrated_bay.tscn -- `
  --shots C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\characters\polish\integrated_v6\1920x1080 `
  --width 1920 --height 1080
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
| british | lod0 | 34,648 / 25-35k (hard 40k) | 53/30 | 3 (<=3 target/4 hard) | 2048x2048 jpeg x3, 2048x2048 png, 1024x1024 jpeg x2, 512x512 jpeg x3 | 9.64 MiB | 21.87 MiB |
| british | lod1 | 13,176 / 10-15k | 53/30 | 3 (<=3) | 1024x1024 jpeg x5, 1024x1024 png, 512x512 jpeg x3 | 3.62 MiB | 8.42 MiB |
| british | lod2 | 5,051 / 4-6k | 53/30 | 1 (<=2) | 1024x1024 jpeg, 1024x1024 png, 512x512 jpeg | 2.23 MiB | 3.29 MiB |
| british | fp_arms | 9,079 / 8-12k | 53/30 | 2 (<=2) | 2048x2048 jpeg x4 (fp_sleeve + fp_hand albedo/normal), 512x512 jpeg x2 | 2.83 MiB | 13.41 MiB |
| german | lod0 | 34,112 / 25-35k (hard 40k) | 53/30 | 3 (<=3 target/4 hard) | 2048x2048 jpeg x3, 2048x2048 png, 1024x1024 jpeg x2, 512x512 jpeg x3 | 9.40 MiB | 21.02 MiB |
| german | lod1 | 13,192 / 10-15k | 53/30 | 3 (<=3) | 1024x1024 jpeg x5, 1024x1024 png, 512x512 jpeg x3 | 3.47 MiB | 7.96 MiB |
| german | lod2 | 5,083 / 4-6k | 53/30 | 1 (<=2) | 1024x1024 jpeg, 1024x1024 png, 512x512 jpeg | 2.16 MiB | 3.19 MiB |
| german | fp_arms | 9,079 / 8-12k | 53/30 | 2 (<=2) | 2048x2048 jpeg x4 (fp_sleeve + fp_hand albedo/normal), 512x512 jpeg x2 | 2.78 MiB | 13.09 MiB |

**Comparison with `docs/design/ww1_standards.json` (measured 2026-12-28, iteration 6 build):**

- **Triangles:** LOD0 British 34,648 / German 34,112 - inside the 25-35k target and under the 40k hard cap. LOD1 13,176 / 13,192 inside 10-15k. LOD2 5,051 / 5,083 inside 4-6k. FP arms 9,079 / 9,079 inside 8-12k (exported triangle counts from `validate_ww1_characters.py`).
- **Skeleton / weights:** 53 bones (within 50-65), 30 finger bones (`thumb/index/middle/ring/pinky_01..03_l/r`), maximum 4 influences/vertex, normalized, zero unweighted vertices on every LOD and FP arms. MPFB `game_engine` core bone names and humanoid mapping notes are in `manifest.json`; a `BoneMap` resource and jaw/eye bones are not added yet; the 30 finger bones are driven at runtime by `grip_poses.json` + `soldier_poser.gd`.
- **Materials / draw calls:** LOD0 has 1 skinned mesh, 3 material slots (target <=3, hard cap <=4); LOD1 3; LOD2 1; FP arms 2. Probe draw-call delta is +6 per LOD0/LOD1 (3 surfaces in main + shadow pass) and +2 per LOD2 (1 surface + shadow), well inside <=12 draw calls/visible LOD0; 10 LOD0 copies add +60 draws / 599,400 primitives (linear per-instance surface cost, no static batching at this distance yet).
- **Textures / size:** runtime maps are 2K max (LOD0 uniform albedo+normal 2048; gear albedo+normal **1024**; **skin albedo+normal 2048** with nail/cuticle/under-nail-dirt zones; ORM 512 each; LOD1 embeds 1024x1024 skin downscales; FP arms now replace the shared uniform slot with a dedicated 2048 FP sleeve atlas albedo+normal + 512 ORM plus the dedicated 2048 FP hand atlas). Imported `.ctex` (lossless probe import incl. mipmaps): LOD0 British 21.87 MiB / German 21.02 MiB - ~7-8 MiB above the 8-14 MiB per-variant target (the cost of 2K LOD0 skin maps for hand/face closeups plus 1024 gear). LOD1 8.42 / 7.96 MiB; LOD2 3.29 / 3.19 MiB; FP arms 13.41 / 13.09 MiB across 6 embedded textures. Two-faction roster total is 65.7 MiB for the six LOD0-2 GLBs (plus 26.5 MiB FP arms = 92.3 MiB), inside the <=120 MiB roster budget; in a runtime with BC/BPTC compression the true VRAM would be lower. LOD1 reuses the LOD0 gear ORM and downscales uniform albedo/normal and skin albedo/normal to 1K; LOD2 uses a combined single 1K atlas.
- **Deviations / not yet met:** no dedicated 0.8-1.5k shadow proxy, no 1.2-2.5k LOD3/impostor (deferred, listed in manifests); LOD1/LOD2 use automatic collapse decimation rather than hand-retopologised meshes; FP arms have one SMLE hip pose in the integrated bay only (probe adds G98 and ADS framing diagnostics; no runtime ADS/bolt/reload) and their dedicated 2K sleeve + hand atlases keep lossless `.ctex` at 13.1-13.4 MiB; LOD0 `.ctex` is over the 8-14 MiB per-variant metric because the skin atlas is 2K; no animations, `BoneMap` or collision yet; skin atlas is alphaMode MASK because brows/lashes are alpha-scissor cards; remaining non-manifold/hardware triangle counts are listed in the audit table below.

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

**Current polish set (iteration 6):**
`C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\characters\polish\final_shots_v6\`
(full 1920x1080 + 1600x900 standard/duo/cohesion/draw-sweep probe set plus the
grip/aim/FP diagnostics, `probe_results.json`, `probe_summary.json` and
`diag_check.json`). The iteration 5 set remains in
`...\polish\final_shots_v5\`, iteration 4 in `...\polish\final_shots_v4\`
for comparison.

- **british (1920x1080 + 1600x900):** `*_british_front_close.png`, `*_british_closeup.png`, `*_british_face.png`, `*_british_detail_head_collar.png`, `*_british_detail_shoulder_chest.png`, `*_british_detail_waist_belt.png`, `*_british_detail_cuff_hand.png`, `*_british_detail_legs_boots.png`, `*_british_detail_back_upper.png`, `*_british_detail_back_hips.png`, `*_british_detail_helmet_side.png`, `*_british_side.png`, `*_british_back.png`, `*_british_gameplay_10m.png`, `*_british_mid_20m_lod1.png`, `*_british_lod1_8m_check.png`, `*_british_far_40m_lod2.png`, `*_british_far_40m_lod2_zoom.png`, `*_british_lod2_8m_check.png`, `*_british_far_40m_lod0ref.png`
- **german (1920x1080 + 1600x900):** same 20-shot set with `german` in the name.
- **duo (1920x1080 + 1600x900):** `*_duo_front_5m.png`, `*_duo_closeup.png`, `*_duo_gameplay_10m.png`, `*_duo_back_3q.png`, `*_duo_gameplay_20m.png`
- **cohesion with trench-kit props + matched mud/overcast (1920x1080 + 1600x900):** `*_cohesion_duo_front_5m.png`, `*_cohesion_duo_closeup_3m.png`, `*_cohesion_duo_gameplay_10m.png`, `*_cohesion_duo_back_3q.png`, `*_cohesion_british_3m.png`, `*_cohesion_german_3m.png`
- **grip / weapon-fit checks (1920x1080, posed soldiers using `weapon_fit`; all 62 diagnostic images gated by `check_shots.py`):**
  - `1920x1080_grip_british_smle_{right_hand_outer,right_hand_inner,trigger_close,right_hand_top,left_hand_outer,left_hand_inner,left_hand_top,left_hand_under,both_hands_3q,aim_right_side,aim_shooter_3q,aim_rear,aim_front_3q,aim_5m}.png`
  - `1920x1080_grip_german_g98_{same fourteen}.png`
  - `1920x1080_grip_{relaxed,crate_rest}_{right,left}_hand.png`
  - `1920x1080_grip_mills_hold_{right_hand,left_side}.png`
  - FP (1920x1080): `1920x1080_grip_fp_{british_smle,german_g98}_{hip,ads,rig_overview,right_close,left_close,both_3q,sleeve_right_cuff,sleeve_left_cuff,sleeve_left_fold,right_top,left_outer}.png`
  - FP (1600x900): `1600x900_grip_fp_{british_smle,german_g98}_{hip,ads,rig_overview}.png`
  - `diag_check.json` (per-image std/unique-colour/foreground/pass report; 62/62 pass, 0 errors)
- **draw sweep (1920x1080):** `1920x1080_draw_sweep_10x_british.png`
- **integrated bay re-render (iteration 6):** `C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\characters\polish\integrated_v6\1920x1080\<station>_1920x1080.png` and `...\integrated_v6\1600x900\<station>_1600x900.png` (all eight stations each; `first_person_trench` uses FOV 74, the rebuilt FP arms/sleeve atlas and SMLE fit; aiming figures use the eye-line stance; see `INTEGRATED_BAY.md`)
- **earlier sets (superseded, kept for comparison):** `...\polish\final_shots_v4\` + `...\polish\integrated_v4\` (iteration 4), `...\polish\final_shots\` + `...\polish\integrated\` (iteration 3), `...\characters\final_shots\` (iteration 2) and comparison sheets `...\characters\cohesion\cohesion_sheet_*.png`

Only `polish\final_shots_v6`, `polish\integrated_v6` (iteration 6) and the
grip/aim/FP diagnostics are presented as the current best iteration;
`final_shots_v5` / `integrated_v5` remain for comparison; `hands_iter*` /
`grip_iter*` / `iter1_*` / earlier scratch folders are discarded iteration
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

### Mesh-integrity audit (`tools/ww1_art/audit_ww1_meshes.py`)

Blender headless read-back of the committed GLBs after position welding
(iteration 6 build; degenerate faces are dissolved before export):

| Asset | Tris | Degenerate | Exact dup | Loose verts | Non-manifold edges | Boundary edges | Bad winding | UV outliers | Self-overlap same-mat | Self-overlap cross-mat |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| british lod0 | 34,648 | 0 | 0 | 0 | 50 | 904 | 0 | 0 | 12,281 | 1,697 |
| british lod1 | 13,176 | 0 | 0 | 0 | 12 | 782 | 0 | 0 | 6,369 | 884 |
| british lod2 | 5,051 | 0 | 0 | 0 | 0 | 851 | 0 | 0 | 4,625 | 0 |
| british fp_arms | 9,079 | 0 | 0 | 0 | 0 | 223 | 0 | 0 | 814 | 0 |
| german lod0 | 34,112 | 0 | 0 | 0 | 36 | 534 | 0 | 0 | 9,034 | 1,336 |
| german lod1 | 13,192 | 0 | 0 | 0 | 24 | 406 | 0 | 0 | 4,674 | 922 |
| german lod2 | 5,083 | 0 | 0 | 0 | 0 | 433 | 0 | 0 | 3,274 | 0 |
| german fp_arms | 9,079 | 0 | 0 | 0 | 0 | 223 | 0 | 0 | 842 | 0 |

Degenerate/duplicate/loose-vertex/winding/UV checks are completely clean for
the iteration 5 build: 0 degenerate triangles, 0 duplicate triangles, 0 loose
vertices, 0 bad-winding edges, 0 UV outliers and no unweighted vertices on
every LOD and FP arms. Residual non-manifold edges (50/36 on the two LOD0
meshes, 12/24 on LOD1, 4/8 on FP arms, 0 on LOD2) are dozens out of ~34k from
small overlapping hardware/ribbon-end pieces (not visible in renders);
boundary-edge counts include the glTF UV/normal seam splits. Self-overlap
pairs are diagnostic only (layered garments/gear/straps; the FP arms are down
to ~1.7-1.8k same-material pairs).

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

## Polish Iteration 5 - Hand Sculpt, Snug Rolled Cuffs, FP Cleanup and Diagnostic Gates

Follow-up review of the iteration 4 renders flagged four remaining issues:
the left support hand still read as a smooth blob floating under the narrow
fore-end, the right index/trigger finger separation was weak, fingers read
clay/sausage-like at close-up, the sleeve cuffs still showed a hollow opening
and the FP forearms were cylindrical/pale, and `grip_fp_smle_both_3q.png`
rendered only the probe ground plane. This pass addresses each item.

### A. Weapon-fit re-solve against the sculpted hands

- Hand data re-extracted from the rebuilt LOD0 GLB after the hand sculpt and
  nails were added (British right 2,141 / left 2,219 verts; German right 2,177
  / left 2,204 verts in hand/finger-weighted topology).
- Solver changes (`fit_adam.py` scratch tool): left palm-heel contact weight
  0.15 -> 0.95, hypothenar 0.90, thenar 0.15 (it geometrically cannot reach
  the narrow stock alongside heel/centre), palm-centre anchor relaxed 5.0 ->
  1.25 so the hand root can rotate into the heel-contact basin; left root
  rotation bounds widened to [-0.72, 0.62] rad and translation to
  +/-0.040 m; both thumbs get weighted contact (pads x1.30) with side/top
  priors (left thumb on the left side x <= -0.004 and y >= -0.036; right thumb
  wraps over the top-left x <= -0.005, y >= -0.031); right middle/ring/pinky
  wrap zone tightened; pinky pads boosted x1.65; trigger finger gets a slight
  MCP flexion preference (0.32 rad) + extended PIP/DIP; dense stock/trigger
  penetration slack tightened to 1.05 mm (left) / 1.25 mm (right) with 15x
  curvature; German right warm-started from the British SMLE solve (the cold
  solve left the G98 pinky ~8 mm off the grip).
- `grip_poses.json` regenerated: all 11 poses x 30 finger bones and
  `weapon_fit` wrist transforms updated; the embedded `diagnostics` updated.

| Weapon / hand | Cost | Min signed pen (mm) | Verts < -3 mm | Key contact gaps (pad surface mm) |
|---|---:|---:|---:|---|
| SMLE right (British) | 1900.1 | -2.1 | 0 / 133 | index pad on trigger; middle/ring <=1.2; pinky pads 1.6-3.7; thumb pads 1.3-2.2; palm centre 1.8, heel 12.5 |
| SMLE left (British) | 2637.1 | -3.1 | 1 / 133 | palm centre 2.95, hypothenar 3.07 embedded, heel 18.9; fingers <=1.4; thumb pads 2.1-5.1; thenar 34.2 float |
| G98 right (German) | 1386.5 | -1.8 | 0 / 133 | index pad on trigger; middle <=1.2; pinky pads 2.4-4.0; thumb pads 1.3-2.8; palm centre 1.4, heel 4.2 |
| G98 left (German) | 2034.1 | -2.2 | 0 / 132 | palm centre/hypothenar contact; heel 16.3; pinky pads 1.5-2.8; thumb pads 1.6-4.3; thenar 40.2 float |

- **Effect:** support-hand penetration dropped from -4.7/-5.0 mm (5 verts
  flagged) to -2.2/-3.1 mm (0-1 verts < -3 mm); right-hand penetration is
  -1.8/-2.1 mm with zero vertices < -3 mm. The support palm now rotates onto
  the left side of the fore-end (heel gap roughly halved to 16-19 mm, palm
  surface visibly hugging the left/bottom corner in top/under views), while
  fingers wrap the right side and the thumb wraps the left side.

### B. Hand sculpt, nails and 2K skin atlas

- **`sculpt_hands()` (deterministic, in `build_ww1_characters.py`):** applied
  to the hand region after decimation and before nails:
  - Per-phalanx radial sculpt in each finger bone's rest frame: knuckle/base
    bulge (10.5% proximal, 8.2% middle, 5.0% distal; dorsal-weighted for
    MCP/PIP joints), mid-shaft taper (~9.5%), joint crease grooves near
    phalanx bases, distal fingertip pad bulge and slight palmar tip
    flattening for thumb/index/middle/ring/pinky on both hands.
  - Hand-bone palm sculpt in hand-local coordinates: dorsal MCP knuckle ridge
    bumps (+2.6 mm dorsal around each finger_01 base), thenar eminence pad
    (+3.4 mm palmar), hypothenar pad (+2.7 mm palmar), slight central palm
    hollow (-0.8 mm), all weight-blended and edge-faded.
  - Geometry budget: LOD0 hand/forearm region raised 3,849 -> **4,600 tris**
    (head 6,600 -> 6,200); total LOD0 **34,648 / 34,112 tris** (<=35k).
- **Nails rebuilt:** plates sample the actual sculpted distal-phalanx dorsal
  surface by inverse-distance interpolation over dorsal vertices (4x4 grid
  with rounded free edge, 0.20-0.55 mm proud, 0.32 mm solidify) instead of an
  ellipsoid guess; a separate cuticle/proximal nail-fold strip
  (`skin_cuticle` zone, 2x4 single-sided grid) wraps the base corners and a
  dark free-edge/under-nail crescent (`skin_nail_dirt` zone, 2x3 grid) sits
  below the nail tip.
- **Skin atlas raised to 2048:** LOD0 skin albedo (RGBA PNG) and normal map
  are now 2048x2048 (ORM stays 512); LOD1 embeds 1024x1024 downscales
  (`lod1_*_skin_albedo.png` / `_normal.jpg`), keeping LOD1 inside the 1K
  per-map limit. The dedicated FP hand atlas (2048 albedo/normal RGBA, 512
  ORM) is re-baked from the new sculpted hand + nail + cuticle + dirt zones.
- **Skin shader:** stronger hand crease dirt (0.44), fine micro-dirt mask
  (0.28), knuckle/back-of-hand tone (0.24), tendon red (0.24), and a third
  hand micro-normal layer (weight 0.80) on top of the existing pore/wrinkle
  bump; nail zone gains streak/chip/dirt mix and subtle ridge bump; cuticle
  zone uses a dry dirty skin tone; nail-dirt zone is a dark matte brown.
- **Budget trimming:** tunic body 32x16 rings, breeches 12 rings, puttees
  9x13, boots 800 tris, Brodie net 9 meridians x 2 latitude rings, sleeves
  14 segments x 12 stations (raised from 12 for rounder silhouettes).
  `sculpt_hands` and the new nail strips are in the generator, so future
  rebuilds reproduce the same meshes.

### C. Snug rolled cuffs, sleeve folds and FP arms cleanup

- **Rolled cuff profile (`garments.build_sleeves`):** the cuff band is now a
  snug rolled cuff hugging the wrist: 6 rings from 20 mm distal overhang
  (radius wrist skin + 3.2 mm) through a rolled lip (+9.2 mm) and band
  (+11.6 mm) to the proximal edge (+13.8 mm), with seated creases and a
  keeper strap + smaller brass cuff button (radius 6.8 mm). This closes the
  large hollow cuff opening seen in iteration 4 closeups.
- **Sleeve folds + wear:** sleeve crease amplitudes increased (elbow
  bunching 0.62, forearm twist 0.44, cuff gathers 0.46) plus axial
  compression rings at the elbow bend and above the cuff, 14 segments.
  `make_cloth_zone(..., sleeve_wear=0.75)` adds arm-masked crease dirt (0.40),
  cuff-biased dirt gradient, damp patches (roughness -0.26) and an extra fold
  bump (strength 0.40, distance 1.3 mm) on the tunic zones so FP and LOD0
  sleeves share the same worn cloth.
- **FP arms rebuilt cleanly in the generator:** `_crop_obj_by_weights()` now
  keeps a face only when all vertices pass the arm-weight test (removing the
  torso/armpit shard faces that survived the old any-vertex crop); sleeves
  include upper arm + forearm + rolled cuff, get the FP-only ~8% radial slim
  pass around the arm bone axes, one Catmull-Clark subdivision and decimation
  after welding (no UV-seam tearing), then join the subdivided/decimated hand
  (4,900 tris + nails/cuticle/dirt) with smooth normals and triangulated
  caps. FP arms: **10,649 / 10,641 tris** (8-12k target), 2 material slots
  (`M_*_uniform` 2K sleeve atlas + `M_*_fp_hand` dedicated 2K hand atlas),
  53/30 rig. The duplicated/n-gon cap/tangent issue found while repairing the
  first attempt is covered by triangulating every n-gon in
  `cap_open_boundaries()` and before FP-arm export.

### D. Diagnostic cameras and programmatic non-blank/foreground gate

- **FP camera bug fixed:** the FP rig is posed around eye height in camera
  space, which sits below the probe ground plane (y=0). Closeup cameras
  looking down at the hands hit the ground plane before the rig, producing
  the mud-only `grip_fp_smle_both_3q.png`. The probe now hides the ground
  while rendering FP closeups and restores it afterwards.
- **New camera set (1920x1080):** third-person right outer/inner/trigger/top;
  left outer/inner/top/under (new `left_hand_under`); both-hands 3/4; aim 5 m;
  FP hip, right close, left close, both 3/4, trigger under, right top, left
  outer. All diagnostic shots are passed explicit world-space target points
  (hand/finger bones, trigger, bomb centre) to `_snap(name, check_points)`.
- **In-engine gate (`lookdev/characters_probe/main.gd`):** every shot records
  `diag` with 64x36 luma mean/std, unique quantized colour count, non-blank
  flag, projected target points in-frame/behind count, minimum screen margin
  and pass/fail; diagnostic shots print `PROBE_DIAG_OK` / `PROBE_DIAG_FAIL`
  and are stored in `probe_results.json`.
- **External gate (`lookdev/characters_probe/check_shots.py`, stdlib-only):**
  decodes every `1920x1080_grip_*.png`, requires 1920x1080, std >= 0.015,
  >= 48 unique colours, foreground fraction >= 2% or edge fraction >= 4%,
  and cross-checks the probe geometry diag pass/in-frame fields.
  `run_probe.py` invokes it automatically, prints `DIAG_CHECK PASS/FAIL` and
  writes `diag_check.json`; the run exits non-zero if any diagnostic image
  fails.
- **Final diagnostic outputs (outside repo):** `C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\characters\polish\final_shots_v5` (full probe
  with `--kit-dir`, including all grip diagnostics and `diag_check.json`),
  `C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\characters\polish\integrated_v5\1920x1080` (all eight integrated-bay stations at 1920x1080; the
  FP station uses the rebuilt FP arms/SMLE fit). Iteration trail remains in
  `...\polish\hands_iter1..9` (scratch) and `...\polish\final_shots_v4`
  / `integrated_v4` (iteration 4).

### E. Remaining weak spots after iteration 5

- The left support-hand heel pad still floats ~16-19 mm off the narrow
  fore-end (down from ~29-36 mm); the rigid palm plane cannot conform to the
  ~30 mm wide stock, so wrap is carried by palm centre/hypothenar, finger
  pads and thumb pads. The thenar eminence floats 34-40 mm off the stock in
  all support fits.
- Support-hand penetration is -2.2 to -3.1 mm (0-1 verts < -3 mm); right-hand
  penetration is -1.8 to -2.1 mm (0 verts < -3 mm). Some left/right finger
  joints remain near joint limits (e.g., G98/left finger spread rz at -31.5
  deg, pinky wrap curl ~1.6-1.7 rad).
- Trigger finger is straight-extended to the trigger pad (slight MCP flexion
  preference only; PIP/DIP stay extended); separation reads through the
  index/MCP gap and sculpted knuckles rather than a strongly curled finger.
- Fingernails are 4x4 conformed plates plus cuticle/edge strips, not sculpted
  nail folds; hand creases/tendons are geometric + 2K normal/albedo detail,
  not scan-level micro-geometry. The 2K LOD0 skin atlas pushes per-variant
  lossless `.ctex` to 21.87 / 21.05 MiB (14.04 /
  13.00 MiB for FP arms) - above the 8-14 MiB per-variant target, though
  the two-faction roster total (~92.8 MiB) stays under 120 MiB.
- FP sleeves now carry folds, cuff strap/button, dirt/damp and a snug rolled
  cuff, but the FP closeup still shows some low-poly cloth faceting at the
  cuff roll and the forearm remains a thick tube shape near the camera; the
  FP rig has only the single SMLE hip hold (no ADS, bolt/reload or G98 variant).
- Third-person sleeve/cuff closeups still show angular fold faceting at
  extreme magnification (14-segment / 12-station tube), and the rolled cuff
  can still expose a small dark shadow gap when the wrist bends sharply.
- Solver scratch scripts stay outside the repo; `build_grip_poses.py`
  reproduces `grip_poses.json` deterministically from embedded static solves.

## Polish Iteration 6 - Thumb-Up Trigger Grip, Adult Sleeve Volume and Aiming Stance

Follow-up review of iteration 5 flagged four linked issues: the right trigger
hand read as palm-up/underhand with a stiff protruding index finger instead of
a real thumb-up rifle grip; the FP arms oscillated between oversized
faceted balloons and thin wire-like tubes with awkward straight-arm angles;
third-person aiming/high-port arms looked spindly/wire-like with stiff
shoulder/elbow angles; and the aiming pose did not sell a shouldered rifle
hold (butt pocket, cheek weld, eye behind the sights, dropped elbows). This
pass re-solves the right-hand grip from an anatomical frame, rebuilds both FP
sleeves and TP sleeve volumes, and adds an eye-line aiming stance with
diagnostics.

### A. Reference basis and thumb-up right-hand re-solve

- **Reference basis (period practice + modern instruction):** the right-handed
  bolt-action aiming hold used for the SMLE No.1 Mk III and Gewehr 98 places
  the butt plate in the right shoulder pocket near the collarbone, the stock
  comb against the right cheek with the aiming eye aligned behind the rear
  sight, the right hand wrapped around the small of the stock with the
  thumb-side up (palm on the right/heel of the wrist stock, web high behind
  the tang, middle/ring/pinky curling under/around, index finger pad on the
  trigger), the right elbow relaxed down/out (not winged up), the left elbow
  under the fore-end, and the head near erect (sources checked: WFA
  "Loading, Aiming and Firing the SMLE Rifle" 2008; *Musketry* 1915;
  enfield-rifles.com "Position of Head on Butt Stock"; Gary Anderson / CMP
  "Striving for Great Standing Scores"; Everyday Marksman standing-position
  guide; K98k shooting/marksmanship guidance). Period manuals also describe
  squeezing the SMLE trigger gently with the right index finger rather than
  hooking it.
- **Explicit anatomical hand frame (`fit_right.py` scratch solver):** the
  iteration 5 solver started from a canonical frame and collision priors only,
  so it converged to a supinated (thumb-under) solution. The new right-hand
  base frame is built from the rig's rest geometry: `F` = wrist -> middle MCP
  (finger direction), `N` = palm PCA normal orthogonalised against `F`, `U` =
  `F x N` (radial/thumb side). `R0` maps `U -> stock +Y` (up), `F -> stock -Z`
  (forward) and `N -> stock -X` (palm facing inward-left) - the handshake
  frame. `R0` already satisfies the desired grip; the solver is bounded to
  +/-0.28 rad around it with frame-alignment penalties (`du/df/dn` weights
  700/500/500 + 3200/2400/2400 squared) so collision terms cannot roll the
  hand palm-up.
- **Contact/pose terms:** wrist anchored near the right side of the stock wrist
  (target `[0.034, -0.038, 0.108]` m SMLE / `[0.034, -0.038, 0.106]` G98; 0.22
  per mm^2); palm centre/heel/hypothenar contact (weights 1.8/0.8/0.85,
  thenar 0.45); thumb pads get top/left wrap inequalities plus soft targets
  (`thumb_03_tip -> [-0.0105, 0.0050, 0.0270]`, `thumb_02_b ->
  [-0.0010, 0.0100, 0.0440]` m); middle/ring/pinky pads wrap under/around
  with pinky pads x1.55; index pad target is the trigger face
  (`[0.0048, -0.054, -0.014]` SMLE / `[0.0040, -0.055, -0.007]` G98) with
  natural MCP/PIP/DIP flexion priors and bounded spread; dense penetration
  samples (133 vertices) against stock + trigger + full body (index vs
  guard/bolt) with 1.15 mm slack, plus SMLE magazine clearance. The solver
  transforms only landmark+penetration subsets (~25x faster than iteration 5:
  ~2 min/solve vs ~22 min). German G98 right warm-started from the SMLE
  solution.

| Weapon / hand | Cost | Min signed pen (mm) | Verts < -3 mm | Thumb-up dot | Palm-inward dot | Finger-forward dot | Frame offset | Thumb tip (weapon m) | Index pad on trigger |
|---|---:|---:|---:|---:|---:|---:|---:|---|---:|
| SMLE right (British) | 1630.1 | -1.83 | 0 / 133 | 0.957 | 0.974 | 0.983 | 16.9 deg | [-0.0112, 0.0067, 0.0058] | -0.37 mm (mesh) |
| SMLE left (British) | 2637.1 | -3.07 | 1 / 133 | - | - | - | - | - | - |
| G98 right (German) | 1743.2 | -2.64 | 0 / 133 | 0.964 | 0.985 | 0.979 | 15.3 deg | [-0.0167, -0.0090, 0.0208] | -0.73 mm (mesh) |
| G98 left (German) | 2034.1 | -2.16 | 0 / 132 | - | - | - | - | - | - |

- **`grip_poses.json` v3:** regenerated by `build_grip_poses.py`; right-hand
  `weapon_fit` entries now carry `hand_frame` (`u/f/n`) and expanded
  `diagnostics` (`thumb_up_dot`, `palm_inward_dot`, `finger_fwd_dot`,
  `wrist_rot_deg`, `index_tip_trigger_mesh_mm`, `thumb_tip_weapon_m`, cost,
  penetration); pose descriptions updated (legacy aliases kept). Left support
  fits are unchanged from iteration 5.
- **Validator gate (`validate_ww1_characters.py`):** independently rotates the
  stored `hand_frame` vectors by `hand_rot_quat_xyzw` and requires thumb-up dot
  >= 0.85, palm-inward dot >= 0.85, finger-forward dot >= 0.80; stored
  diagnostics must agree within 0.02; hand-frame offset <= 30 deg; penetration
  >= -3.0 mm and 0 vertices < -3 mm; index pad within -2.5..1.5 mm of the
  trigger mesh; thumb tip wrapped to the top/left (`x <= 0.005`, `y >=
  -0.015`, `z` in wrist-stock range). The report records the recomputed
  orientation block per weapon.
- **Visual check:** `grip_*_right_hand_outer/top/inner` and
  `trigger_close` now show the thumb visibly up/over the top-left edge, palm
  flat on the right stock face, knuckles forward and the index finger curling
  into the trigger guard with its pad on the trigger face (no palm-up flip or
  straight sideways poke).

### B. First-person arms rework - dedicated sleeves and FP sleeve atlas

- **Why iteration 5 FP arms failed:** sleeves were cropped from the LOD0
  garment mesh, subdivided, decimated to ~4.8k tris, slimmed 9.5% radially and
  joined to a 5.5%-slimmed hand; shoulders/polygons were capped by hole-fill
  and shaded with decimated diamond artifacts. The FP rig also sat 11 cm in
  front of the camera plane, putting shoulders/sleeves close to the near plane
  (the huge right-sleeve blob) while the left arm was over-reached (straight
  thin tube).
- **New FP sleeve builder (`build_ww1_characters.py`):** dedicated smooth quad
  lofts along each side's rig rest chain (shoulder -> elbow -> wrist) with an
  explicit adult male sleeved-arm profile:
  `upper arm radius 6.05 cm at the shoulder cap -> 5.8 cm mid-upper -> 5.6 cm
  elbow/forearm belly -> 5.3 cm -> 4.85 cm -> 4.4 cm -> 4.0 cm sleeve end`
  (approx 38 -> 35 -> 33 -> 28 -> 25 cm circumference; elliptical section
  1.015/0.985). 24 radial segments x 21 rings per sleeve, parallel-transport
  frame, rounded closed proximal cap (no flat shoulder cut), closed distal
  end, deterministic cloth folds (elbow bunching/axial compression creases,
  diagonal forearm twist folds, upper-arm drape, cuff gathers) and a raised
  outer seam ridge with stitch groove. Face normals are smooth and welded
  (no decimation, no subsurf, no diamond shading).
- **Closed rolled cuff, keeper strap, brass button:** each cuff is a watertight
  swept closed-profile cloth band around the wrist (outer radius 4.05 -> 4.52
  cm, rounded rolled lip to 4.2 cm, returned inner wall 3.45 cm = 21.7 cm
  opening, from 32 mm proximal to 13.5 mm distal of the wrist): snug but not
  pinched, no hollow tube cut. A conforming keeper strap patch (solidified
  1.4 mm) sits on the outer/top surface with a 6.6 mm brass button on the
  strap side facing the FP camera. Sleeve weights blend upperarm/lowerarm
  across the elbow (smoothstep +/-10% chain); cuff/strap/button follow the
  lowerarm.
- **Dedicated 2K FP sleeve atlas:** new cloth zones `Brit_FP_Sleeve` /
  `Ger_FP_Sleeve` (same `poly_wool_herringbone` CC0 source/tint as the TP
  tunics, tile 6.6, weave scale 220 / bump 0.66, dirt 0.72, variation 0.26,
  `sleeve_wear=1.0`) plus the brass button zone are smart-unwrapped and baked
  together to 2048 albedo/normal + 512 ORM
  (`british_fp_sleeve_*` / `german_fp_sleeve_*`), providing finer wool-serge
  weave, crease/cuff dirt, damp roughness and fold normal detail than the
  shared whole-body atlas. FP arms keep exactly 2 material slots:
  `M_<faction>_fp_sleeve` + `M_<faction>_fp_hand` (2K hand atlas + nails /
  cuticle / under-nail dirt; FP hand is no longer slimmed so weapon-fit
  contact geometry matches LOD0).
- **FP budgets:** FP arms tris = 9,079 / 9,079 (British/German) (3,480 sleeve/cuff/strap/button + 5,599 hand; exported vertices 6,894 / 6,896; 8-12k target,
  15k hard cap), 2 materials, 2K max maps, 53 bones / 30 finger bones,
  upperarm/lowerarm/hand/finger weights.

### C. Third-person sleeve volume, aiming stance and FP presentation

- **TP sleeve volume (`garments.build_sleeves`):** wrist ease 0.012 /
  shoulder ease 0.016 plus a bulk profile (+4.2 mm upper arm, +5.2 mm forearm
  belly, +3.0 mm wrist smoothstep) brings TP sleeves to ~38-40 cm upper-arm,
  ~30-31.5 cm forearm and ~26-28 cm wrist circumference; cuff profile
  tightened to match. TP and FP now share the same adult sleeve volume,
  folds, rolled cuff/keeper/button and wool material language. LOD0/1/2
  triangle budgets are unchanged.
- **Eye-line aiming stance (probe + integrated bay):** aiming figures now
  mount the weapon from the actual posed eye rather than a shoulder-only
  offset. Rest eye anchors: British `(-0.030, 1.558, 0.121)` m, German
  `(-0.029, 1.537, 0.112)` m (from generator eye landmarks). `mount="eye"`
  sets the weapon transform so the aiming eye maps to weapon-local
  `(0, sight_y, z_eye=0.16 m)` with `sight_y = 0.044` SMLE / `0.041` G98,
  giving zero sight-line error while the butt/cheek positions are driven by
  the body pose. Aiming body defaults: drop 0.075 m, forward lean 7 deg,
  torso twist -30 deg, pelvis yaw -10 deg, left clavicle protraction -16 deg,
  head nod +5 deg and lateral roll +13 deg (42% neck / 58% head about the
  forward axis), staggered feet (left forward +0.15 m, right back -0.13 m,
  yaws +8/-32 deg). The right-hand grip and left support hand use the updated
  `weapon_fit` + pose deltas.
- **Arm IK poles:** model-space poles `pole_r = (-0.62, -0.78, -0.55)` and
  `pole_l = (0.45, -0.95, -0.20)` drop the elbows down/out while keeping the
  shoulders seated. `PROBE_AIM` diagnostics record the resulting geometry:
  SMLE (British): eye-sight error 0.0 mm, eye local `(0, 0.044, 0.160)` m, cheek-to-comb gap 6 mm, butt offset from right shoulder `(+0.077, +0.081, +0.034)` m (11.7 cm from the shoulder joint), right elbow offset `(-0.130, -0.051, +0.242)` m, left elbow offset `(+0.017, -0.033, +0.277)` m, elbow angles R 109.5 deg / L 59.9 deg, wrist-bend R 92.0 deg / L 80.3 deg; G98 (German): eye-sight error 0.0 mm, eye local `(0, 0.041, 0.160)` m, cheek-to-comb gap 3 mm, butt offset `(+0.074, +0.075, +0.031)` m (11.0 cm from the shoulder joint), right elbow `(-0.132, -0.053, +0.242)` m, left elbow `(+0.040, -0.072, +0.269)` m, elbow angles R 109.8 deg / L 90.5 deg, wrist-bend R 90.3 deg / L 85.1 deg. These are stored under `aim_diag` in `probe_results.json`; the rigid rig has no independent wrist joint, so the wrist-bend values are the hand-vs-forearm angles hidden by the cuffs..
- **Shared FP presentation (`soldier_poser.gd`):** probe and integrated bay
  both call `fp_model_xf()` (skeleton yaw 180 deg + camera-space offset
  `(0, -1.617, -0.131)` m), `fp_weapon_form()` (weapon Euler `(2, 7, -7)` deg,
  right wrist anchored at camera `(0.115, -0.135, -0.30)` m) and
  `apply_fp_grips()` (left upperarm shoulder offset camera `(0.04, 0, -0.17)`
  m to protract the hidden left shoulder, poles camera `(0.55, -0.80, 0.15)` /
  `(-0.60, -0.80, -0.10)`). FP cameras use FOV 74; both forearms enter from
  the lower corners with elbows below/out of frame instead of one giant
  near-plane sleeve + one straight rod. The integration recipe is repeated at
  the end of this section.
- **Integration guidance (TP):** apply weapon as
  `xf = Transform3D(_weapon_basis(aim, up), eye_world - basis * Vector3(0, sight_y, 0.16))`
  where `eye_world = poser.attached_point("head", eye_rest)`; call
  `poser.apply_weapon_fit_arm(grip_doc, weapon_id, "r"/"l", xf, pole)` with
  the poles above; body pose/head roll as listed; `arm_pole` is the direction
  toward which the elbow bends (not a target point). For the FP viewmodel call
  `poser.fp_model_xf()`, `pos(weapon_id)` via `poser.fp_weapon_form()`, and
  `poser.apply_fp_grips()`; use camera FOV 74. Runtime gameplay integration
  must move these look-dev offsets into the real weapon/viewmodel transform
  contract rather than hard-coding camera-space positions.

### D. Diagnostics, renders and programmatic gates

- **New aiming diagnostics (1920x1080, SMLE & G98):**
  `grip_*_aim_right_side` (full body from shooter's right, shows shouldered
  butt/cheek/arms/feet), `aim_shooter_3q` (over the right shoulder showing
  cheek weld, stock comb, thumb-up trigger hand, left support hand),
  `aim_rear` (behind/above showing the butt plate in the shoulder pocket and
  both elbows), `aim_front_3q` (front 3/4 full stance) and the retained
  `aim_5m`; plus renewed `right_hand_outer/inner/top`, `trigger_close`,
  `left_hand_under/top/outer/inner`, `both_hands_3q`.
- **New FP diagnostics (FOV 74):** for both British SMLE and German G98 at
  1920x1080 - `grip_fp_<tag>_hip`, `_ads`, `_rig_overview` (both full arms
  from shoulders to hands), `_right_close`, `_left_close`, `_both_3q`,
  `_right_top`, `_left_outer`, `_sleeve_right_cuff`, `_sleeve_left_cuff`,
  `_sleeve_left_fold`; at 1600x900 - `_hip`, `_ads`, `_rig_overview` for both
  weapons. ADS framing places the upright weapon with the rear sight at
  `(0, 0, -0.36)` m (sight line on the camera axis; right hand behind the
  camera plane, left forearm/forearm cuff visible).
- **Programmatic checks:** in-engine `_snap` diag gates every `grip_*` shot
  (non-blank luma/colours + projected target-point framing) and
  `check_shots.py` now scans all `*_grip_*.png` at both 1920x1080 and
  1600x900 using parallel stdlib PNG decode, verifying dimensions,
  non-blank/unique-colour/foreground metrics and matching `probe_results.json`
  diag entries (unique-colour floor 20: the two flat khaki `sleeve_left_fold`
  closeups measure 33/45 colours with std 0.057/0.088 and 18/33% foreground);
  all 62 diagnostic images pass (`diag_check.json`, 0 errors). `PROBE_AIM` values are stored under `aim_diag` in
  `probe_results.json`.
- **Screenshots (outside repo):**
  - final probe set: `C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\characters\polish\final_shots_v6\`
  - integrated bay re-render: `...\polish\integrated_v6\1920x1080\` and
    `...\polish\integrated_v6\1600x900\` (all eight stations, FOV 74
    `first_person_trench`, updated aiming figures; see `INTEGRATED_BAY.md`)
  - earlier iteration sets remain in `...\polish\final_shots_v5\` /
    `integrated_v5\` for comparison.
- **Asset stats:** LOD0 34,648 / 34,112 tris (GLB 9.64 / 9.40 MiB); LOD1 13,176 / 13,192 (3.62 / 3.47 MiB); LOD2 5,051 / 5,083 (2.23 / 2.16 MiB); FP arms 9,079 / 9,079 (2.83 / 2.78 MiB), 2 materials `M_<faction>_fp_sleeve` + `M_<faction>_fp_hand`, 6 embedded images (4 x 2048 jpeg + 2 x 512 jpeg). Imported lossless `.ctex` (probe): LOD0 21.87 / 21.02 MiB, LOD1 8.42 / 7.96, LOD2 3.29 / 3.19, FP 13.41 / 13.09 MiB across 6 textures; two-faction roster total 92.3 MiB <= 120 MiB. New FP sleeve textures: `british_fp_sleeve_{albedo,normal}.jpg`/`_orm.jpg` and `german_fp_sleeve_*`.
- **Audit:** `audit_final_v6.json`: zero degenerate / duplicate / loose / bad-winding / UV-outlier triangles on every LOD and FP arms; non-manifold edges LOD0 50/36, LOD1 12/24, LOD2 0, FP 0/0; boundary edges LOD0 904/534, LOD1 782/406, LOD2 851/433, FP 223/223; self-overlap pairs (same / cross material): LOD0 12,281+1,697 / 9,034+1,336, LOD1 6,369+884 / 4,674+922, LOD2 4,625 / 3,274, FP 814/842 (0 cross-material).

### E. Remaining weak spots after iteration 6

- **Right-hand micro-contacts:** the `palm_center` landmark still floats
  3.3-4.5 mm above/off the rounded top-right shoulder of the stock wrist
  (palm heel and hypothenar do contact); the thumb reaches the top-left edge
  but the IP joint is close to its flexion limit (thumb reads as a firm
  top wrap rather than a deeply curled hook); the index MCP is nearly
  straight (PIP/DIP flex into the trigger guard) because the index proximal
  phalanx hugs the stock right face - the pad is on the trigger but the
  finger is less curved at the knuckle than a live grip. Left support hand is
  unchanged from iteration 5 (heel gap 16-19 mm, thenar 34-40 mm float,
  thenar geometrically cannot reach the narrow fore-end alongside the heel).
- **Aiming stance:** the eye-line mount gives zero sight-line error and a
  3-6 mm cheek-to-comb gap, but the butt/cheek/head contact is still
  kinematic (no collision skin deformation), and the rigid 53-bone rig has no
  wrist joint so measured wrist-bend angles between hand and forearm remain
  large at the aimed hand (cuffs hide the wrist kink); the head roll/neck
  deformation is simple rigid rotation. The right elbow is solved by a pole
  vector and remains somewhat forward/out at shoulder height rather than
  fully tucked down; body stance is one static pose per figure (no
  breathing/sway/animation).
- **FP arms:** sleeves are realistic in proportion now but the folds are
  procedural sin/cos rather than sculpted cloth simulation; the shoulder caps
  are closed and hidden behind the near plane in the hip hold; the ADS
  diagnostic is a framing check (right hand mostly behind the camera, no
  separate runtime ADS rig, no bolt/reload animation, G98 FP is probe-only,
  not in the integrated bay). The FP sleeve atlas increases FP asset payload;
  FP arms remain two materials / 2K max / within triangle target.
- **General:** no animation clips, NavMesh, runtime flags or Godot coverage
  tooling; Gate 1 blind review/sign-off and Gates 2-3 hero benchmarks remain
  open.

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
- **Hands / grip:** `grip_poses.json` v3 carries physical weapon-local solves
  for the SMLE and Gewehr 98 (`weapon_fit` wrist transform + solved finger
  deltas) applied by `soldier_poser.gd`; the right hand is solved from an
  explicit thumb-up handshake frame (thumb-up/palm-inward/finger-forward dots
  >= 0.95 for both weapons, index pad on the trigger, thumb wrapped over the
  top/left), and the left hand cups the fore-end ahead of the SMLE magazine
  with fingers wrapping the right side and palm heel/hypothenar toward the
  left side, in third-person aim/high-port poses and the two-arm first-person
  rig. LOD0 hands are 4,600 tris with deterministic anatomical sculpt (knuckle/
  joint bulges, tapered phalanges, joint creases, dorsal MCP ridges, thenar/
  hypothenar pads, palm hollow), surface-conformed nail plates + cuticle
  strips + under-nail dirt crescents, and 2K skin albedo/normal maps.
  Remaining gaps: the left rigid palm heel still floats 16-19 mm off the
  narrow fore-end and the thenar eminence 34-40 mm (support wrap is carried by
  palm centre/hypothenar, finger pads and thumb pads); right palm-centre
  landmark floats 3.3-4.5 mm off the rounded top-right stock shoulder;
  support penetration is -2.2/-3.1 mm (0-1 verts < -3 mm) and right-hand
  -1.8/-2.6 mm; the right index MCP stays nearly straight while PIP/DIP flex
  into the trigger guard, and the thumb IP is near its limit (firm top wrap,
  not a deep hook); nails are simple conformed plates rather than sculpted
  folds; poses are static rest-local finger deltas (no per-digit IK/collision
  or animation).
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
  albedo/normal + 512 ORM, **gear 1024 albedo/normal + 512 ORM**, **skin 2048
  albedo/normal + 512 ORM** (RGBA with nail/cuticle/under-nail-dirt zones),
  LOD1 downscales uniform and skin albedo/normal to 1K, and FP arms carry a
  dedicated 2K hand atlas (2048 albedo/normal + 512 ORM) plus a dedicated 2K
  FP sleeve atlas (2048 albedo/normal + 512 ORM, including the brass button).
  Measured lossless `.ctex` is 21.87 MiB (British) / 21.02 MiB (German) per
  LOD0 variant, ~7-8 MiB above the 8-14 MiB per-variant target (the price of
  2K skin for hands/face plus 1024 gear); LOD1 8.42 / 7.96 MiB, LOD2 3.29 /
  3.19 MiB, FP arms 13.41 / 13.09 MiB. Two-faction LOD0-2 roster total is
  65.7 MiB (plus 26.5 MiB FP arms = 92.3 MiB), inside the <=120 MiB roster
  budget; in a runtime with BC/BPTC compression the true VRAM would be lower.
  A shared faction atlas or VRAM-compressed import is the clean way to get
  every variant back under the per-variant target.
- **LODs:** LOD1 (~13.2k) and LOD2 (~5.1k) are automatic collapse decimates
  sharing the same UVs/atlases; 8 m `lod1_8m_check` / `lod2_8m_check` and
  20 m/40 m shots were inspected: silhouettes/colours and material slots hold
  up at gameplay distances, thin net cords/eyelets/laces/nail plates simplify
  or vanish at LOD1/LOD2 without visible tears, and LOD2 still uses only 1
  material. There is no dedicated LOD3/impostor or 0.8-1.5k shadow proxy yet
  (documented as pending in `manifest.json`).
- **FP arms:** `*_fp_arms.glb` has 2 material slots: dedicated smooth FP
  sleeves (adult sleeve volume, folds + seam ridge, closed rolled cuff, keeper
  strap + brass button, dedicated 2K sleeve atlas) and a dedicated 2K FP hand
  atlas (subdivided sculpted hand + nails/cuticle/dirt, no slim), 9,079 /
  9,079 tris total, smooth welded normals, 0 non-manifold edges. Both arms are
  posed at runtime from `weapon_fit` via the shared FP helpers in
  `soldier_poser.gd` (FOV 74; left shoulder offset/protraction, poles out of
  view). Remaining: the integrated bay has only the single SMLE hip hold (the
  probe adds G98 and an ADS framing diagnostic), folds are procedural rather
  than cloth-simulated, the sleeve is still a smooth loft in extreme
  close-up, and there are no attachment sockets/animation clips yet.
- **Animation/runtime:** these GLBs contain no animation clips, no `BoneMap`
  resource, no AnimationTree/IK setup and no collision/hitboxes; they are
  look-dev assets only. MPFB `game_engine` bone names and a humanoid mapping
  note are recorded in each `manifest.json`.

## Remaining Work (Gate 1 -> Gate 2)

1. **Gate 1 look-dev review:** the polished GLBs are mounted in the integrated
   bay (final_v2 renders/diagnostics/sheets are outside the repo under
   `Temp/opencode/lookdev-shots/integrated/final_v2/`), and the agent acting on
   the user's delegated review inspected final_v2 and accepted the visual
   direction for progression. External blind 3-reviewer/manual feedback at
   1080p (does it read as WW1 under overcast trench lighting?) and full Gate 1
   sign-off remain pending.
2. **LOD/impostor/shadow proxy:** hand/weight-painted or decimation-verified
   LOD1/LOD2 (check face/finger/net collapse), dedicated 0.8-1.5k 1-material
   shadow proxy, and 2-plane/8-view impostor or 1.2-2.5k LOD3.
3. **Atlas/VRAM tuning:** shared faction atlas or VRAM-compressed import so
   the lossless `.ctex` per-variant figures return inside 8-14 MiB. LOD0 skin
   is now 2K, LOD1 downscales it to 1K, and FP arms have dedicated 2K sleeve
   and hand atlases; the per-variant lossless-ctex figures are 21.9/21.0 MiB
   (LOD0) and 13.4/13.1 MiB (FP arms) while the two-faction roster total
   (92.3 MiB) stays under 120 MiB.
4. **Art pass for Gate 2 bar:** per-weapon grip solves, anatomical hand sculpt
   with conformed nails/cuticle, 2K skin maps, snug rolled cuffs and a two-arm
   FP rig now exist; remaining: finger IK/collision and palm-conforming/rigid
   support-hand relief, FP aim/ADS, bolt-cycle and reload poses (and a G98 FP
   arm variant), higher-resolution sculpted hand/nail-fold detail, scanned or
   displaced facial micro-detail (wrinkles/pores/asymmetry, hair-card brows),
   eye refraction/wetline, frayed cloth scrim, stamped buckles, modelled stitch
   rows/button threads, softer cloth-pleat topology for pack/bread bag/haversack
   and more sleeve resolution for closeups, and the remaining LOD0
   non-manifold hardware edges reported by the audit (degenerate/duplicate/
   loose/winding/UV are all clean).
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
