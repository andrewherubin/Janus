# WW1 Character Look-Dev Lab (Gate 1) - British 1916 Rifleman & German 1916 Infantryman

**Status:** Gate 1 look-dev candidates authored, measured, seam/artifact-cleaned
and cohesion-passed against the terrain/trench-kit stream palette and mood
(2026-12-27, feedback iteration 2). **Gate 1 is NOT signed off and Gate 2 has
NOT passed** - these are hero-prototype GLBs with a first LOD chain, dedicated
FP arms and honest visual gaps below the Battlefield 1 / Verdun bar (see
[Honest self-critique](#honest-self-critique-vs-battlefield-1--verdun-bar)).
No WW2 assets, code, tests or characters were modified.

**Date:** 2026-12-27
**Branch:** `lookdev/characters` (worktree based on `main` @ `6a1ec96`)
**Scope:** `game/assets/ww1/characters/{british,german}/`, `tools/ww1_art/`,
`lookdev/characters_probe/`, this document.

## Outcome

| Item | British 1916 rifleman | German 1916 infantryman |
|---|---|---|
| Uniform / headgear | Khaki drab 1902 Pattern Service Dress: fitted tunic with stand collar, 5-button placket, 2 pleated breast + 2 pleated skirt pockets with flaps/studs, shoulder straps, cuffs with buttons, folds/drape; fitted breeches bloused over spiral-wrapped wool puttees (overlap extended in this pass); ankle/ammo boots built from a continuous foot-ankle-upper shell with sole/heel and 4 lace bars; Brodie Mk I (shallow dome bowl, wide drooping brim, rolled rim, liner, parametric leather chinstrap + buckle), worn/muddy paint | Feldgrau M1910/15 tunic: stand collar, 8-button front, 2 breast + 2 skirt pockets, shoulder straps, cuffs, folds; fitted breeches bloused over tall jackboots (continuous upper, sole/heel, shaft raised to overlap the breeches hem - closes the knee gap found at close-up); Stahlhelm M1916 (flared skirt/neck guard, front visor, side ventilation lugs, rolled rim, liner, parametric leather chinstrap); worn/muddy feldgrau steel |
| Load carriage / kit | 1908 pattern canvas webbing belt + frame buckle, 5 basic pouches (2 left/right front + rear), shoulder straps + adjusters; canvas pack with flap + 2 leather straps/buckles and a wool greatcoat/blanket roll; haversack; canvas-covered water bottle with stopper/cradle; Pattern 1907 bayonet + scabbard, frog, handle, guard and chape | Leather belt + frame buckle; two triple-cell leather ammunition pouches; leather Y-straps with back pad and iron ring; canvas bread bag with flap/straps; felt-covered canteen + aluminium cup/lid; gas-mask canister (`Bereitschaftsbüchese`) with straps on the back |
| Head / skin | MPFB2 parametric male (`game_engine` 53-bone rig, 30 finger bones), CC0 MakeHuman system skin (middle-age Caucasian male) graded to a matte weathered field complexion, low-poly eyes with CC0 brown iris, alpha-scissor brows/lashes, procedural painted scalp/nape hair, stubble/beard shadow, sweat sheen and grime smudges | MPFB2 parametric male (`game_engine` 53-bone rig, 30 finger bones), CC0 MakeHuman system skin (young Caucasian male), low-poly eyes, brows/lashes, painted scalp/nape hair, lighter stubble, grime and sweat sheen |
| Mesh | Single skinned mesh, 3 material slots (Uniform: 2K albedo/normal + 512 ORM; Gear: 512 albedo/normal + 256 ORM; Skin: 1K albedo/normal + 256 ORM), max 4 weights/vertex | Same budgets/materials |
| LODs | LOD0 target 25-35k, LOD1 10-15k, LOD2 4-6k single-material; dedicated `fp_arms.glb` 8-12k / 2 materials | Same chain |

The geometry, UV unwrap, Cycles atlas bake and GLB export are reproducible
headlessly from `tools/ww1_art/build_ww1_characters.py`. Provenance, licence
and measured stats are committed next to each GLB in `manifest.json`,
`LICENSE.txt` and `PROVENANCE.md`.

## What Was Authored (Not Offset Bodysuits)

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
  --shots C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\characters\final_shots
```

The generator reads local MPFB system assets and the Poly Haven cache; it does
not hit the network. Raw CC0 downloads and probe screenshots live outside the
repo. `lookdev/characters_probe/run_probe.py` keeps a scratch copy under
`C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\characters\probe_project`
so no `.godot`, `.import` or `.uid` files are written into the repo.

## Asset Table and Budget Comparison

Numeric limits come from `docs/design/ww1_standards.json`. Measured values
come from `validate_ww1_characters.py` (embedded GLB geometry/textures) and
the Godot import of the committed GLBs (`.ctex` compressed VRAM sizes,
including mipmaps).

| Faction | Asset | Tris / target | Bones / fingers | Mat slots (target) | Embedded maps | GLB size | Imported .ctex VRAM |
|---|---|---:|---:|---:|---|---:|---:|
| british | lod0 | 34,428 / 25-35k (hard 40k) | 53/30 | 3 (<=3 target/4 hard) | 2048x2048 jpeg x2, 1024x1024 jpeg, 1024x1024 png, 512x512 jpeg x3, 256x256 jpeg x2 | 5.33 MiB | 13.32 MiB |
| british | lod1 | 13,200 / 10-15k | 53/30 | 3 (<=3) | 1024x1024 jpeg x3, 1024x1024 png, 512x512 jpeg x3, 256x256 jpeg x2 | 3.05 MiB | 5.56 MiB |
| british | lod2 | 5,200 / 4-6k | 53/30 | 1 (<=2) | 1024x1024 jpeg, 1024x1024 png, 512x512 jpeg | 2.20 MiB | 3.28 MiB |
| british | fp_arms | 11,000 / 8-12k | 53/30 | 2 (<=2) | 2048x2048 jpeg x2, 1024x1024 jpeg, 1024x1024 png, 512x512 jpeg, 256x256 jpeg | 3.69 MiB | 12.63 MiB |
| german | lod0 | 32,816 / 25-35k (hard 40k) | 53/30 | 3 (<=3 target/4 hard) | 2048x2048 jpeg x2, 1024x1024 jpeg, 1024x1024 png, 512x512 jpeg x3, 256x256 jpeg x2 | 5.10 MiB | 12.54 MiB |
| german | lod1 | 13,199 / 10-15k | 53/30 | 3 (<=3) | 1024x1024 jpeg x3, 1024x1024 png, 512x512 jpeg x3, 256x256 jpeg x2 | 2.94 MiB | 5.13 MiB |
| german | lod2 | 5,199 / 4-6k | 53/30 | 1 (<=2) | 1024x1024 jpeg, 1024x1024 png, 512x512 jpeg | 2.10 MiB | 3.12 MiB |
| german | fp_arms | 11,000 / 8-12k | 53/30 | 2 (<=2) | 2048x2048 jpeg x2, 1024x1024 jpeg, 1024x1024 png, 512x512 jpeg, 256x256 jpeg | 3.62 MiB | 11.83 MiB |

**Comparison with `docs/design/ww1_standards.json` (measured 2026-12-27):**

- **Triangles:** LOD0 British 34,428 / German 32,816 - inside the 25-35k target and under the 40k hard cap. LOD1 13,200 / 13,199 inside 10-15k. LOD2 5,200 / 5,199 inside 4-6k. FP arms 11,000 inside 8-12k (exported triangle counts from `validate_ww1_characters.py`).
- **Skeleton / weights:** 53 bones (within 50-65), 30 finger bones (`thumb/index/middle/ring/pinky_01..03_l/r`), maximum 4 influences/vertex, normalized, zero unweighted vertices on every LOD and FP arms. MPFB `game_engine` core bone names and humanoid mapping notes are in `manifest.json`; a `BoneMap` resource and jaw/eye bones are not added yet.
- **Materials / draw calls:** LOD0 has 1 skinned mesh, 3 material slots (target <=3, hard cap <=4); LOD1 3; LOD2 1; FP arms 2. Probe draw-call delta is +6 per LOD0/LOD1 (3 surfaces in main + shadow pass) and +2 per LOD2 (1 surface + shadow), well inside <=12 draw calls/visible LOD0. 10 LOD0 copies add +60 draws / ~595k primitives, i.e. linear per-instance surface cost (no static batching/impostors at this distance yet).
- **Textures / VRAM:** runtime maps are 2K max (LOD0 uniform albedo+normal 2048; skin 1024; gear 512; ORM 512/256). Imported Godot `.ctex` (VRAM compressed, including mipmaps): LOD0 British 13.32 MiB, German 12.54 MiB - both inside the 8-14 MiB/variant target; LOD1 5.56 / 5.13 MiB; LOD2 3.28 / 3.12 MiB; FP arms 12.63 / 11.83 MiB. Two-faction set of all four GLBs totals ~66 MiB compressed, inside the <=120 MiB roster budget for this look-dev pair; at runtime LOD1/2 should reference the shared faction atlases (the standalone GLBs embed copies so each file imports independently).
- **Deviations / not yet met:** no dedicated 0.8-1.5k shadow proxy, no 1.2-2.5k LOD3/impostor (deferred, listed in manifests); LOD1/LOD2 use automatic collapse decimation rather than hand-retopologised meshes; FP arms reuse LOD0 uniform+skin atlases rather than a dedicated 2K FP atlas; no animations, sockets, grip poses or `BoneMap` yet; British LOD0 skin PNG alpha keeps the skin material at alphaMode MASK.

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
external assets). Character is in A-pose rest pose (no animation clips in
these look-dev GLBs).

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
| `british_lod0_x10` | +60 | +589,240 |
| `british_rifleman_lod0` | +6 | +68,856 |
| `british_rifleman_lod1` | +6 | +26,400 |
| `british_rifleman_lod2` | +2 | +10,318 |
| `german_rifleman_lod0` | +6 | +65,632 |
| `german_rifleman_lod1` | +6 | +26,398 |
| `german_rifleman_lod2` | +2 | +10,374 |

### Screenshots (all outside the repo)

Directory: `C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\characters\final_shots\`
(103 PNGs total: the same set at 1920x1080 and 1600x900, plus probe JSON).

- **british (1920x1080 + 1600x900):** `*_british_front_close.png`, `*_british_closeup.png`, `*_british_face.png`, `*_british_detail_head_collar.png`, `*_british_detail_shoulder_chest.png`, `*_british_detail_waist_belt.png`, `*_british_detail_cuff_hand.png`, `*_british_detail_legs_boots.png`, `*_british_detail_back_upper.png`, `*_british_detail_back_hips.png`, `*_british_detail_helmet_side.png`, `*_british_side.png`, `*_british_back.png`, `*_british_gameplay_10m.png`, `*_british_mid_20m_lod1.png`, `*_british_lod1_8m_check.png`, `*_british_far_40m_lod2.png`, `*_british_far_40m_lod2_zoom.png`, `*_british_lod2_8m_check.png`, `*_british_far_40m_lod0ref.png`
- **german (1920x1080 + 1600x900):** same 20-shot set with `german` in the name.
- **duo (1920x1080 + 1600x900):** `*_duo_front_5m.png`, `*_duo_closeup.png`, `*_duo_gameplay_10m.png`, `*_duo_back_3q.png`, `*_duo_gameplay_20m.png`
- **cohesion with trench-kit props + matched mud/overcast (1920x1080 + 1600x900):** `*_cohesion_duo_front_5m.png`, `*_cohesion_duo_closeup_3m.png`, `*_cohesion_duo_gameplay_10m.png`, `*_cohesion_duo_back_3q.png`, `*_cohesion_british_3m.png`, `*_cohesion_german_3m.png`
- **draw sweep (1920x1080):** `1920x1080_draw_sweep_10x_british.png`
- **side-by-side comparison sheets (terrain + kit + characters, outside repo):** `C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\characters\cohesion\cohesion_sheet_terrain_kit_characters_1920x1080.png` and `...\cohesion_sheet_approaches_back_1920x1080.png`

Only this `final_shots` set is presented as the current best iteration;
earlier scratch folders (`probe_shots*`, `preview_shots*`, `ground_test`,
`inspect_*`) are discarded iteration artifacts.

## Provenance and Licensing

- **Output licence:** generated meshes, UVs, atlases and manifests are
  original project work released CC0-1.0 alongside the CC0 inputs.
- **MPFB2 2.0.18** (Blender extension, GPLv3 tool; CC0 output and rigs) -
  https://github.com/makehumancommunity/mpfb2
- **MakeHuman system assets (CC0):** skin diffuses
  (`middleage_caucasian_male`, `young_caucasian_male`), low-poly eyes with
  `brown_eye.png`, eyebrow cards, eyelash cards -
  https://static.makehumancommunity.org/assets/assetpacks/makehuman_system_assets.html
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

Blender headless read-back of the committed GLBs after position welding:

| Asset | Tris | Degenerate | Exact dup | Loose verts | Non-manifold edges | Boundary edges | Bad winding | UV outliers |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| british lod0 | 34,428 | 18 | 0 | 0 | 34 | 326 | 0 | 0 |
| british lod1 | 13,200 | 8 | 0 | 0 | 0 | 218 | 0 | 0 |
| british lod2 | 5,159* | 8 | 0 | 0 | 0 | 253 | 0 | 0 |
| british fp_arms | 11,000 | 0 | 0 | 0 | 0 | 200 | 0 | 0 |
| german lod0 | 32,816 | 45 | 0 | 0 | 18 | 372 | 0 | 0 |
| german lod1 | 13,199 | 32 | 0 | 0 | 0 | 273 | 0 | 0 |
| german lod2 | 5,187* | 32 | 0 | 0 | 0 | 209 | 0 | 0 |
| german fp_arms | 11,000 | 0 | 0 | 0 | 0 | 200 | 0 | 0 |

(*Audit counts Blender loop triangles after import; validator/report triangle
counts come from exported indices.) Boundary edges are expected open garment
hems/caps, alpha cards and solidify rims; the remaining LOD0 degenerate/
non-manifold edges are single-digit/dozens out of ~33k from geometry
intersections left in small hardware pieces (not visible in renders), and are
recorded as a cleanup item rather than hidden. BVH self-overlap is reported as
a diagnostic only (intentional layered garment/gear shells): ~10.5k same-
material and ~1.2-1.5k cross-material non-adjacent intersecting triangle pairs
on LOD0, driven mostly by layered cloth/webbing/straps intentionally sitting
on the body; no duplicate triangles were found and no cross-material overlap
appears as visible flicker in the current renders.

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

## Honest Self-Critique vs Battlefield 1 / Verdun Bar

This is a credible Gate 1 look-dev candidate with readable WW1 silhouettes
and physical material separation, but it is **not yet at the reference bar**:

- **Face / head:** MPFB2 is parametric, not scanned. This pass adds matte
  weathered skin, grime smudges, painted hair and object-space stubble/beard
  shadow, so the face reads less waxy/toy-like at 1-3 m; however brows/lashes
  are still card strips, eyes can look slightly glassy/staring, the face is
  generic/smooth and lacks scanned wrinkles, asymmetry, lip/nose skin detail,
  true eye moisture/refraction and hair-card breakup. The 1K skin atlas
  limits close-up pore/freckle crispness, and the British face is usually
  in helmet shadow so stubble reads subtly.
- **Hands:** full 53-bone rig with 30 finger bones and intact fingers, but
  geometry is decimated to ~1.9k tris in LOD0 (subdivided to 11k for FP arms)
  and is in an open rest pose; there are no authored grip/finger poses yet.
- **Cloth and folds:** garments read as real weathered uniforms rather than
  bodies with paint, the silhouette is fitted, and folds were strengthened
  this pass, but they remain procedural ring displacements + normal-map weave
  rather than hand-sculpted drape; the front tunic panels and upper sleeves
  still read smoother than high-end cloth sculpts, hems are simple open
  edges with thickness, and seams/stitching are geometry ridges/AO rather
  than modelled thread/stitch rows. Mud staining concentrates on lower legs
  and boots; upper-torso/cloth mud is lighter than the kit burlap.
- **Boots/puttees detail:** the boot is now one clean continuous leather upper
  (no gaps/notches) with sole/heel and four lace bars, and the leather is
  matte/muddier; the German breeches/jackboot knee overlap is closed. Close
  inspection still shows a smooth rubbery/leather boot shell with only
  four simple lace bars (no eyelets, tongues, individual laces or ankle
  creasing geometry), simple sole edges, and puttee ridges that are still
  fairly regular. Gear atlas is stored at 512 px albedo/normal (256 ORM), so
  buckles/leather grain soften at very close range.
- **Helmets:** shapes are distinct and period-correct in silhouette; paint
  is matte with procedural wear/streaks/mud, but both still read as smooth
  pressed shells up close - no dents, rolled-edge imperfections, rivet-level
  hardware, scrim netting/cover, and the Brodie liner detail is simple.
  Chinstraps are now clean smooth ribbons with a single buckle; the German
  strap still sits slightly wide around the cheek at extreme close-up.
- **Y-straps / back kit:** the German Y-straps were rebuilt and the canister
  centered; at distance the harness/pad/canister read cleanly, but in the
  close back-hip shot the canister still visually crowds the Y-strap back
  junction/pad (a small brown wedge/triangle peeks at the canister base) and
  the canister straps are simple bands. British straps route cleanly around
  the placket/pockets now.
- **Gear:** webbing/pouches/pack/canister/bayonet are modelled and read
  correctly at 10 m, but some pieces (bread bag, haversack, water bottle,
  canister straps, Y-strap back routing around the canister) remain slightly
  boxy/simple compared with scanned or hand-modelled hero props.
- **Materials/VRAM:** three material slots per LOD0 with separate atlases;
  skin atlas is 1K (256 ORM) and gear 512 (256 ORM) to keep imported VRAM
  inside the 8-14 MiB target (meanwhile the LOD0 uniform normal/albedo are 2K).
  This is a compromise: packing a shared 2K atlas or streaming mips could
  raise face/leather texel density without growing VRAM.
- **LODs:** LOD1 (13.2k) and LOD2 (5.2k) are automatic collapse decimates
  sharing the same UVs/atlases; 8 m `lod1_8m_check` / `lod2_8m_check` and
  20 m/40 m shots were inspected: silhouettes/colours and material slots hold
  up at gameplay distances, faces/fingers/pocket edges simplify but no new
  visible gaps/tears were found (LOD2 still uses only 1 material). There is
  no dedicated LOD3/impostor or 0.8-1.5k shadow proxy yet (documented as
  pending in `manifest.json`).
- **FP arms:** `*_fp_arms.glb` is derived from the LOD0 uniform + skin
  material slots (2 mats, fingers visible) and uses one subdivision pass to
  reach the 8-12k budget (11k tris). It has no dedicated FP texture set, no
  authored per-weapon grip/bolt/reload poses, and no attachment sockets yet.
- **Animation/runtime:** these GLBs contain no animations, no `BoneMap`
  resource, no AnimationTree/IK setup and no collision/hitboxes; they are
  look-dev assets only. MPFB `game_engine` bone names and a humanoid mapping
  note are recorded in each `manifest.json`.

## Remaining Work (Gate 1 -> Gate 2)

1. **Gate 1 look-dev review:** mount both GLBs in the actual 30 m trench bay
   with the terrain/kit/weapon look-dev scene, re-render at 1080p/1600x900
   and collect blind-review feedback (does it read as WW1 under overcast
   trench lighting?).
2. **LOD/impostor/shadow proxy:** hand/weight-painted or decimation-verified
   LOD1/LOD2 (check face/finger collapse), dedicated 0.8-1.5k 1-material
   shadow proxy, and 2-plane/8-view impostor or 1.2-2.5k LOD3.
3. **Atlas/VRAM tuning:** evaluate a shared 2K faction atlas with 3 material
   slots sharing the same texture set, or dedicated 2K face texture, to keep
   imported VRAM <= 14 MiB while raising face/leather close-up density.
4. **Art pass for Gate 2 bar:** stronger sculpted fold topology (elbow/
   underarm wrap folds, hip/skirt tension, knee compression), stitched seam
   / rib / button-thread geometry and normal detail, better hands (rest/grip
   poses, nails/knuckles), hair cards or layered painted hair breakup, eye
   wetness/refraction, more worn/muddy paint and dent/rivet/scrim detail on
   helmets, boot eyelets/tongue/creasing and deeper caked mud, cleaner
   Y-strap/canister back junction, sculpted cloth folds for bread bag/
   haversack/canteen, and fixing the remaining LOD0 degenerate/non-manifold
   hardware triangles reported by the audit.
5. **True in-scene cohesion review:** mount the characters inside the actual
   terrain/trench bay + trench-kit scene (not only matched probe light/mud +
   props), render 3-15 m and 40 m gameplay angles under the terrain lighting/
   volumetric fog, compare against the terrain/kit reference sheets and
   capture blind-review notes for Gate 1 sign-off.
5. **Variants:** 3-4 MPFB body shapes/ages, skin/hair variants and
   officer/NCO/kit swaps sharing the same rig/atlas.
6. **Gate 2/3 assets:** `BoneMap` + SkeletonProfileHumanoid verification,
   finger grip pose library, dedicated FP arm maps, weapon sockets, and
   AnimationTree/IK/animation clips per `ANIMATION_FEEL.md`.
