# WW1 Character Look-Dev Lab (Gate 1) - British 1916 Rifleman & German 1916 Infantryman

**Status:** Gate 1 look-dev candidates authored, measured, seam/artifact-cleaned,
cohesion-passed and **polish-passed** on branch `lookdev/characters-polish`
(2026-12-27, feedback iteration 3: grip-pose presets, stronger faces,
gear/helmet/boot detail, mud on upper body/helmets, 1K gear maps).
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
| Mesh | Single skinned mesh, 3 material slots (Uniform: 2048 albedo/normal + 512 ORM; Gear: 1024 albedo/normal + 512 ORM; Skin: 1024 albedo/normal + 512 ORM), max 4 weights/vertex | Same budgets/materials (Uniform: 2048 albedo/normal + 512 ORM; Gear: 1024/1024/512; Skin: 1024/1024/512) |
| LODs | LOD0 target 25-35k (measured 34,676), LOD1 10-15k, LOD2 4-6k single-material; dedicated `fp_arms.glb` 8-12k / 2 materials (hands slimmed ~5.5% around wrist, shared grip pose applied at runtime) | Same chain (LOD0 33,128) |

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
| british | lod0 | 34,636 / 25-35k (hard 40k) | 53/30 | 3 (<=3 target/4 hard) | 2048x2048 jpeg x2, 1024x1024 jpeg x4, 1024x1024 png, 512x512 jpeg x2 | 5.85 MiB | 16.12 MiB |
| british | lod1 | 13,176 / 10-15k | 53/30 | 3 (<=3) | 1024x1024 jpeg x5, 1024x1024 png, 512x512 jpeg x3 | 3.49 MiB | 8.42 MiB |
| british | lod2 | 5,058 / 4-6k | 53/30 | 1 (<=2) | 1024x1024 jpeg, 1024x1024 png, 512x512 jpeg | 2.25 MiB | 3.34 MiB |
| british | fp_arms | 10,999 / 8-12k | 53/30 | 2 (<=2) | 2048x2048 jpeg x2, 1024x1024 jpeg, 1024x1024 png, 512x512 jpeg x2 | 3.80 MiB | 13.40 MiB |
| german | lod0 | 33,048 / 25-35k (hard 40k) | 53/30 | 3 (<=3 target/4 hard) | 2048x2048 jpeg x2, 1024x1024 jpeg x4, 1024x1024 png, 512x512 jpeg x2 | 5.56 MiB | 15.38 MiB |
| german | lod1 | 13,192 / 10-15k | 53/30 | 3 (<=3) | 1024x1024 jpeg x5, 1024x1024 png, 512x512 jpeg x3 | 3.37 MiB | 8.01 MiB |
| german | lod2 | 5,093 / 4-6k | 53/30 | 1 (<=2) | 1024x1024 jpeg, 1024x1024 png, 512x512 jpeg | 2.16 MiB | 3.20 MiB |
| german | fp_arms | 11,000 / 8-12k | 53/30 | 2 (<=2) | 2048x2048 jpeg x2, 1024x1024 jpeg, 1024x1024 png, 512x512 jpeg x2 | 3.69 MiB | 12.63 MiB |

**Comparison with `docs/design/ww1_standards.json` (measured 2026-12-27, polish build):**

- **Triangles:** LOD0 British 34,636 / German 33,048 - inside the 25-35k target and under the 40k hard cap. LOD1 13,176 / 13,192 inside 10-15k. LOD2 5,058 / 5,093 inside 4-6k. FP arms 10,999 / 11,000 inside 8-12k (exported triangle counts from `validate_ww1_characters.py`).
- **Skeleton / weights:** 53 bones (within 50-65), 30 finger bones (`thumb/index/middle/ring/pinky_01..03_l/r`), maximum 4 influences/vertex, normalized, zero unweighted vertices on every LOD and FP arms. MPFB `game_engine` core bone names and humanoid mapping notes are in `manifest.json`; a `BoneMap` resource and jaw/eye bones are not added yet; the 30 finger bones are driven at runtime by `grip_poses.json` + `soldier_poser.gd`.
- **Materials / draw calls:** LOD0 has 1 skinned mesh, 3 material slots (target <=3, hard cap <=4); LOD1 3; LOD2 1; FP arms 2. Probe draw-call delta is +6 per LOD0/LOD1 (3 surfaces in main + shadow pass) and +2 per LOD2 (1 surface + shadow), well inside <=12 draw calls/visible LOD0; 10 LOD0 copies add +60 draws / 599,400 primitives (linear per-instance surface cost, no static batching at this distance yet).
- **Textures / size:** runtime maps are 2K max (LOD0 uniform albedo+normal 2048; gear albedo+normal **1024**; skin albedo+normal 1024; ORM 512 each). Imported `.ctex` (lossless probe import incl. mipmaps): LOD0 British 16.12 MiB / German 15.38 MiB - **~1.4-2.1 MiB above the 8-14 MiB per-variant target**, the documented trade-off for raising the gear atlas from 512/256 to 1024/512 for close-up helmet/webbing/leather sharpness. LOD1 8.42 / 8.01 MiB; LOD2 3.34 / 3.20 MiB; FP arms 13.40 / 12.63 MiB. Two-faction roster total is 54.5 MiB for the six LOD0-2 GLBs (plus 26.0 MiB FP arms = 80.5 MiB), inside the <=120 MiB roster budget; in a runtime with BC/BPTC compression the true VRAM would be lower. LOD1 reuses the LOD0 gear/skin maps and downscales only the uniform albedo/normal to 1K; LOD2 uses a combined single 1K atlas.
- **Deviations / not yet met:** no dedicated 0.8-1.5k shadow proxy, no 1.2-2.5k LOD3/impostor (deferred, listed in manifests); LOD1/LOD2 use automatic collapse decimation rather than hand-retopologised meshes; FP arms reuse LOD0 uniform+skin atlases (no dedicated FP hand atlas) and have no bolt/reload poses; LOD0 `.ctex` slightly over the 8-14 MiB per-variant metric; no animations, `BoneMap` or collision yet; skin atlas is alphaMode MASK because brows/lashes are alpha-scissor cards; remaining LOD0 hardware degenerate/non-manifold triangles are listed in the audit table below.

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

**Current polish set:** `C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\characters\polish\final_shots\`
(126 PNGs: the standard 1920x1080 and 1600x900 sets, plus 23 grip-pose
checks at 1920x1080, `probe_results.json` and `probe_summary.json`).

- **british (1920x1080 + 1600x900):** `*_british_front_close.png`, `*_british_closeup.png`, `*_british_face.png`, `*_british_detail_head_collar.png`, `*_british_detail_shoulder_chest.png`, `*_british_detail_waist_belt.png`, `*_british_detail_cuff_hand.png`, `*_british_detail_legs_boots.png`, `*_british_detail_back_upper.png`, `*_british_detail_back_hips.png`, `*_british_detail_helmet_side.png`, `*_british_side.png`, `*_british_back.png`, `*_british_gameplay_10m.png`, `*_british_mid_20m_lod1.png`, `*_british_lod1_8m_check.png`, `*_british_far_40m_lod2.png`, `*_british_far_40m_lod2_zoom.png`, `*_british_lod2_8m_check.png`, `*_british_far_40m_lod0ref.png`
- **german (1920x1080 + 1600x900):** same 20-shot set with `german` in the name.
- **duo (1920x1080 + 1600x900):** `*_duo_front_5m.png`, `*_duo_closeup.png`, `*_duo_gameplay_10m.png`, `*_duo_back_3q.png`, `*_duo_gameplay_20m.png`
- **cohesion with trench-kit props + matched mud/overcast (1920x1080 + 1600x900):** `*_cohesion_duo_front_5m.png`, `*_cohesion_duo_closeup_3m.png`, `*_cohesion_duo_gameplay_10m.png`, `*_cohesion_duo_back_3q.png`, `*_cohesion_british_3m.png`, `*_cohesion_german_3m.png`
- **grip-pose checks (1920x1080, posed soldiers aiming/posing with `grip_poses.json`):**
  - `1920x1080_grip_british_smle_{right_hand_outer,right_hand_inner,trigger_close,right_hand_top,left_hand_outer,left_hand_inner,both_hands_3q,aim_5m}.png`
  - `1920x1080_grip_german_g98_{same eight}.png`
  - `1920x1080_grip_{relaxed,crate_rest}_{right,left}_hand.png`
  - `1920x1080_grip_mills_hold_{right_hand,left_side}.png`
  - `1920x1080_grip_fp_british_smle_hip.png` (first-person arms + SMLE with `fp_rifle_grip`)
- **draw sweep (1920x1080):** `1920x1080_draw_sweep_10x_british.png`
- **integrated bay re-render with polished characters + grip poses (1920x1080, optional probe):** `C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\characters\polish\integrated\1920x1080\<station>_1920x1080.png` (all eight stations; see `INTEGRATED_BAY.md`)
- **earlier iteration 2 set (superseded, kept for comparison):** `C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\characters\final_shots\` and comparison sheets `...\characters\cohesion\cohesion_sheet_*.png`

Only `polish\final_shots`, `polish\integrated` and the grip checks are
presented as the current best iteration; `grip_iter*` / `iter1_*` / earlier
scratch folders are discarded iteration artifacts.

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
(polish iteration 3 build; degenerate faces are dissolved before export):

| Asset | Tris | Degenerate | Exact dup | Loose verts | Non-manifold edges | Boundary edges | Bad winding | UV outliers | Self-overlap same-mat | Self-overlap cross-mat |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| british lod0 | 34,636 | 0 | 0 | 0 | 50 | 808 | 0 | 0 | 13,003 | 1,668 |
| british lod1 | 13,176 | 0 | 0 | 0 | 0 | 732 | 0 | 0 | 6,514 | 777 |
| british lod2 | 5,058 | 0 | 0 | 0 | 0 | 830 | 0 | 0 | 5,054 | 0 |
| british fp_arms | 10,999 | 0 | 0 | 0 | 0 | 299 | 0 | 0 | 611 | 0 |
| german lod0 | 33,048 | 0 | 0 | 0 | 36 | 386 | 0 | 0 | 9,799 | 1,273 |
| german lod1 | 13,192 | 0 | 0 | 0 | 24 | 304 | 0 | 0 | 4,908 | 902 |
| german lod2 | 5,093 | 0 | 0 | 0 | 0 | 365 | 0 | 0 | 3,693 | 0 |
| german fp_arms | 11,000 | 0 | 0 | 0 | 0 | 262 | 0 | 0 | 633 | 0 |

Degenerate/duplicate/loose-vertex/winding/UV checks are clean or near-zero:
`validate_ww1_characters.py` and the audit report 0 degenerate triangles, 0
duplicate triangles, 0 loose vertices, 0 bad-winding edges, 0 UV outliers and
no unweighted vertices on every LOD; the residual non-manifold edges
(50/36 on the two LOD0 meshes, 24 on German LOD1, 0 elsewhere) are dozens
out of ~33k from small overlapping hardware/ribbon-end pieces (not visible in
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
- **Observed:** fingers now wrap the stock wrist/fore-end and the trigger
  finger lies along the stock/trigger area; no rifle is held by an open
  palm anymore. Remaining gap: finger geometry is still ~1.7k tris in LOD0
  with simple knuckle silhouettes, and the authored pose is a static grip
  preset (no per-weapon micro-adjust beyond the shared wrist offsets).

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
- **Hands / grip:** Finger-grip presets (`grip_poses.json`) now wrap the SMLE
  and Gewehr 98 stock/fore-end and put the trigger finger along the stock
  wrist/trigger area; relaxed, crate-rest, Mills hold and first-person grip
  presets exist and are applied by `soldier_poser.gd`. Remaining gaps:
  LOD0 hand geometry is ~1.7k tris with simple knuckle/fingertip silhouettes;
  one shared right/left grip preset covers both rifles instead of per-weapon
  digit solves; the FP hand still shares the 1K skin atlas (no dedicated FP
  hand map) and the FP forearm/sleeve still reads large in the hip
  composition even though the hand mesh is slimmed ~5.5%.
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
  albedo/normal + 512 ORM. Measured lossless `.ctex` footprint rises to
  16.13 MiB (British) / 15.38 MiB (German) per LOD0 variant, i.e. ~1.4-2.1
  MiB above the 8-14 MiB per-variant target on the probe's lossless-import
  metric (the metric is not VRAM compression; two-faction roster total is
  still inside the <=120 MiB budget). Skin remains 1K rather than 2K;
  packing a shared faction atlas or VRAM-compressed import is the clean way
  to get both under 14 MiB and 2K faces.
- **LODs:** LOD1 (~13.2k) and LOD2 (~5.2k) are automatic collapse decimates
  sharing the same UVs/atlases; 8 m `lod1_8m_check` / `lod2_8m_check` and
  20 m/40 m shots were inspected: silhouettes/colours and material slots hold
  up at gameplay distances, thin net cords/eyelets/laces simplify or vanish
  at LOD1/LOD2 without visible tears, and LOD2 still uses only 1 material.
  There is no dedicated LOD3/impostor or 0.8-1.5k shadow proxy yet
  (documented as pending in `manifest.json`).
- **FP arms:** `*_fp_arms.glb` is derived from the LOD0 uniform + skin
  material slots (2 mats, fingers visible, one subdivision pass to 11k tris),
  now with hands slimmed ~5.5% and pre-posed via `fp_rifle_grip`. It still
  has no dedicated FP texture set, no per-weapon bolt/reload poses and no
  attachment sockets yet.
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
   the 1K gear atlas fits the 8-14 MiB lossless-ctex target and skin can move
   to 2K; dedicated FP hand atlas.
4. **Art pass for Gate 2 bar:** per-weapon finger grip solves (SMLE vs G98
   fore-end width/trigger position, bolt-hand poses), higher-resolution hand
   mesh with nails/knuckles/tendons, scanned or displaced facial micro-detail
   (wrinkles/pores/asymmetry, hair-card brows), eye refraction/wetline, frayed
   cloth scrim, stamped buckles, modelled stitch rows/button threads, softer
   cloth-pleat topology for pack/bread bag/haversack, and fixing the remaining
   LOD0 degenerate/non-manifold hardware triangles reported by the audit.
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
