# WW1 Character Look-Dev Lab (Gate 1) - British 1916 Rifleman & German 1916 Infantryman

**Status:** Gate 1 look-dev candidates authored and measured. **Gate 2 has NOT
passed** - these are hero-prototype GLBs with a first LOD chain, dedicated FP
arms and honest visual gaps below the Battlefield 1 / Verdun bar (see
[Honest self-critique](#honest-self-critique-vs-battlefield-1--verdun-bar)).
No WW2 assets, code, tests or characters were modified.

**Date:** 2026-12-27
**Branch:** `lookdev/characters` (worktree based on `main` @ `6a1ec96`)
**Scope:** `game/assets/ww1/characters/{british,german}/`, `tools/ww1_art/`,
`lookdev/characters_probe/`, this document.

## Outcome

| Item | British 1916 rifleman | German 1916 infantryman |
|---|---|---|
| Uniform / headgear | Khaki drab 1902 Pattern Service Dress: fitted tunic with stand collar, 5-button placket, 2 pleated breast + 2 pleated skirt pockets, shoulder straps, cuffs, skirt drape over thighs; fitted breeches bloused over the puttees; spiral-wrapped wool puttees; ankle/ammo boots with sole, heel, toe cap, eyelets/laces; Brodie Mk I (shallow dome bowl, wide drooping brim, rolled rim, liner, leather chinstrap + buckle) | Feldgrau M1910/15 tunic: open stand-and-fall collar, 8-button front, 2 breast + 2 skirt pockets, shoulder straps, cuffs; fitted breeches bloused over the boots; tall leather jackboots with shaft, rim, sole/heel; Stahlhelm M1916 (flared skirt/neck guard, front visor, side ventilation lugs, rolled rim, liner, leather chinstrap); feldgrau painted steel |
| Load carriage / kit | 1908 pattern canvas webbing belt + frame buckle, 5 basic pouches (2 left/right front + rear), shoulder straps + adjusters; canvas pack with flap + 2 leather straps/buckles and a wool greatcoat/blanket roll; haversack; canvas-covered water bottle with stopper/cradle; Pattern 1907 bayonet + scabbard, frog, handle, guard and chape | Leather belt + frame buckle; two triple-cell leather ammunition pouches; leather Y-straps with back pad and iron ring; canvas bread bag with flap/straps; felt-covered canteen + aluminium cup/lid; gas-mask canister (`Bereitschaftsbüchese`) with straps on the back |
| Head / skin | MPFB2 parametric male (`game_engine` 53-bone rig, 30 finger bones), CC0 MakeHuman system skin (middle-age Caucasian male), low-poly eyes with CC0 brown iris texture, alpha-scissor brows/lashes, cropped nape hair | MPFB2 parametric male (`game_engine` 53-bone rig, 30 finger bones), CC0 MakeHuman system skin (young Caucasian male), low-poly eyes, brows/lashes, cropped nape hair |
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
- **Boots** use the measured foot shell reshaped into leather uppers with
  separate extruded soles/heels, toe-cap overlays, laces and eyelets; German
  jackboots add a fitted leather shaft and top rim.
- **Helmets** are custom profile surfaces: Brodie Mk I shallow bowl + wide
  brim with rolled rim and liner; Stahlhelm M1916 with eye-line-relative front
  rim, flared neck guard, visor peak, side vent lugs, rolled rim and liner.
  Both have modelled leather chinstraps following the jaw and a small buckle.
- **Webbing/load carriage** is built as conforming geometry on the tunic
  surface (belts, straps, loops, buckles, beveled pouches with flaps/cell
  seams, packs, roll, bread bag, canteen, canister, bayonet/scabbard).
- **Head:** MPFB head with CC0 skin diffuse, procedural PBR normal/roughness
  bake, low-poly eyes using the CC0 MakeHuman iris texture, alpha-scissor
  brow/lash cards (baked into the skin atlas alpha), and a cropped hair shell
  at the nape/sides under the helmet rim.

## Generator, Validation and Render Commands

All tools are free/local ($0); no new runtime dependencies were added.

```powershell
# 1. Download CC0 Poly Haven source maps to a local cache outside the repo
python tools/ww1_art/fetch_cc0_textures.py `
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

# 4. Godot 4.8 Forward+ probe in a scratch project outside the repo
#    (copies committed probe scene + GLBs to temp; renders 1920x1080 + 1600x900
#    shots, measures draw calls/primitives and imported .ctex VRAM sizes)
python lookdev/characters_probe/run_probe.py `
  --assets game/assets/ww1/characters `
  --godot "C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe" `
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
| british | lod0 | 34,830 / 25-35k (hard 40k) | 53/30 | 3 (<=3 target/4 hard) | 2048x2048 jpeg x2, 1024x1024 jpeg, 1024x1024 png, 512x512 jpeg x3, 256x256 jpeg x2 | 5.63 MiB | 13.63 MiB |
| british | lod1 | 13,169 / 10-15k | 53/30 | 3 (<=3) | 1024x1024 jpeg x3, 1024x1024 png, 512x512 jpeg x3, 256x256 jpeg x2 | 3.26 MiB | 5.67 MiB |
| british | lod2 | 5,084 / 4-6k | 53/30 | 1 (<=2) | 1024x1024 jpeg, 1024x1024 png, 512x512 jpeg | 2.20 MiB | 3.27 MiB |
| british | fp_arms | 11,000 / 8-12k | 53/30 | 2 (<=2) | 2048x2048 jpeg x2, 1024x1024 jpeg, 1024x1024 png, 512x512 jpeg, 256x256 jpeg | 3.89 MiB | 12.85 MiB |
| german | lod0 | 31,482 / 25-35k (hard 40k) | 53/30 | 3 (<=3 target/4 hard) | 2048x2048 jpeg x2, 1024x1024 jpeg, 1024x1024 png, 512x512 jpeg x3, 256x256 jpeg x2 | 5.24 MiB | 12.59 MiB |
| german | lod1 | 13,164 / 10-15k | 53/30 | 3 (<=3) | 1024x1024 jpeg x3, 1024x1024 png, 512x512 jpeg x3, 256x256 jpeg x2 | 3.08 MiB | 4.96 MiB |
| german | lod2 | 5,131 / 4-6k | 53/30 | 1 (<=2) | 1024x1024 jpeg, 1024x1024 png, 512x512 jpeg | 2.08 MiB | 3.10 MiB |
| german | fp_arms | 11,000 / 8-12k | 53/30 | 2 (<=2) | 2048x2048 jpeg x2, 1024x1024 jpeg, 1024x1024 png, 512x512 jpeg, 256x256 jpeg | 3.80 MiB | 11.83 MiB |

**Comparison with `docs/design/ww1_standards.json` (measured 2026-12-27):**

- **Triangles:** LOD0 British 34,830 / German 31,482 - inside the 25-35k target and under the 40k hard cap. LOD1 13,169 / 13,164 inside 10-15k. LOD2 5,084 / 5,131 inside 4-6k. FP arms 11,000 inside 8-12k. (Manifest records Blender's pre-export count, ~20-30 tris higher from degenerate faces dropped on export; validator reports exported indices.)
- **Skeleton / weights:** 53 bones (within 50-65), 30 finger bones (`thumb/index/middle/ring/pinky_01..03_l/r`), maximum 4 influences/vertex, normalized, zero unweighted vertices on every LOD and FP arms. MPFB `game_engine` core bone names and humanoid mapping notes are in `manifest.json`; a `BoneMap` resource and jaw/eye bones are not added yet.
- **Materials / draw calls:** LOD0 has 1 skinned mesh, 3 material slots (target <=3, hard cap <=4); LOD1 3; LOD2 1; FP arms 2. Probe draw-call delta is +6 per LOD0/LOD1 (3 surfaces in main + shadow pass) and +2 per LOD2 (1 surface + shadow), well inside <=12 draw calls/visible LOD0. 10 LOD0 copies add +60 draws / ~595k primitives, i.e. linear per-instance surface cost (no static batching/impostors at this distance yet).
- **Textures / VRAM:** runtime maps are 2K max (LOD0 uniform albedo+normal 2048; skin 1024; gear 512; ORM 512/256). Imported Godot `.ctex` (VRAM compressed, including mipmaps): LOD0 British 13.63 MiB, German 12.59 MiB - both inside the 8-14 MiB/variant target; LOD1 5.67 / 4.96 MiB; LOD2 3.27 / 3.10 MiB; FP arms 12.85 / 11.83 MiB. Two-faction set of all four GLBs totals ~68 MiB compressed, inside the <=120 MiB roster budget for this look-dev pair; at runtime LOD1/2 should reference the shared faction atlases (the standalone GLBs embed copies so each file imports independently).
- **Deviations / not yet met:** no dedicated 0.8-1.5k shadow proxy, no 1.2-2.5k LOD3/impostor (deferred, listed in manifests); LOD1/LOD2 use automatic collapse decimation rather than hand-retopologised meshes; FP arms reuse LOD0 uniform+skin atlases rather than a dedicated 2K FP atlas; no animations, sockets, grip poses or `BoneMap` yet; British LOD0 skin PNG alpha keeps the skin material at alphaMode MASK.

## Forward+ Probe: Lighting, Draw Calls and Screenshots

Probe scene (`lookdev/characters_probe/main.gd`, Forward+): overcast
`ProceduralSkyMaterial` (cool grey sky, muted ground bounce), one soft
directional sun (energy 1.45, warm neutral, 2048 two-split shadows, PCF filter
quality 3, `light_angular_distance = 0` to avoid stochastic PCSS stipple on
faces under helmet brims), one shadowless cool fill (0.34), plain dark-earth
ground plane, ACES tonemap, light glow and very light depth fog, SSAO/SSIL/
SSR/SDFGI/volumetric fog disabled. Character is in A-pose rest pose (no
animation clips in these look-dev GLBs).

Probe baseline (sky + ground + lights, no character): **3 draw calls, 6 primitives**.

| Case | Draw delta vs baseline | Primitive delta vs baseline |
|---|---:|---:|
| `british_lod0_x10` | +60 | +594,640 |
| `british_rifleman_lod0` | +6 | +69,660 |
| `british_rifleman_lod1` | +6 | +26,338 |
| `british_rifleman_lod2` | +2 | +10,168 |
| `german_rifleman_lod0` | +6 | +62,964 |
| `german_rifleman_lod1` | +6 | +26,328 |
| `german_rifleman_lod2` | +2 | +10,262 |

### Screenshots (all outside the repo)

Directory: `C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\characters\final_shots\`

- **british @ 1920x1080:** `1920x1080_british_front_close.png`, `1920x1080_british_closeup.png`, `1920x1080_british_face.png`, `1920x1080_british_side.png`, `1920x1080_british_back.png`, `1920x1080_british_gameplay_10m.png`, `1920x1080_british_mid_20m_lod1.png`, `1920x1080_british_far_40m_lod2.png`, `1920x1080_british_far_40m_lod2_zoom.png`, `1920x1080_british_far_40m_lod0ref.png`
- **british @ 1600x900:** same angle set as 1080p (10 PNGs)
- **german @ 1920x1080:** `1920x1080_german_front_close.png`, `1920x1080_german_closeup.png`, `1920x1080_german_face.png`, `1920x1080_german_side.png`, `1920x1080_german_back.png`, `1920x1080_german_gameplay_10m.png`, `1920x1080_german_mid_20m_lod1.png`, `1920x1080_german_far_40m_lod2.png`, `1920x1080_german_far_40m_lod2_zoom.png`, `1920x1080_german_far_40m_lod0ref.png`
- **german @ 1600x900:** same angle set as 1080p (10 PNGs)
- **duo @ 1920x1080:** `1920x1080_duo_front_5m.png`, `1920x1080_duo_closeup.png`, `1920x1080_duo_gameplay_10m.png`, `1920x1080_duo_back_3q.png`
- **duo @ 1600x900:** `1600x900_duo_front_5m.png`, `1600x900_duo_closeup.png`, `1600x900_duo_gameplay_10m.png`, `1600x900_duo_back_3q.png`
- **draw sweep @ 1920x1080:** `1920x1080_draw_sweep_10x_british.png`

Only this `final_shots` set is presented as the current best iteration;
earlier scratch folders (`probe_shots*`, `preview_shots*`, `probe_debug*`)
are discarded iteration artifacts.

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

## Honest Self-Critique vs Battlefield 1 / Verdun Bar

This is a credible Gate 1 look-dev candidate with readable WW1 silhouettes
and physical material separation, but it is **not yet at the reference bar**:

- **Face / head:** MPFB2 is parametric, not scanned. Skin now bakes cleanly
  with pores/roughness, eyes/brows/lashes read as human at 1-3 m, but the
  face is generic, somewhat smooth/clean and lacks the character, stubble,
  asymmetry, eye moisture/refraction and scanned wrinkle detail of BF1/Verdun.
  The 1K skin atlas limits close-up pore/freckle crispness.
- **Hands:** full 53-bone rig with 30 finger bones and intact fingers, but
  geometry is decimated to ~1.9k tris in LOD0 (subdivided to 11k for FP arms)
  and is in an open rest pose; there are no authored grip/finger poses yet.
- **Cloth and folds:** garments read as real uniforms rather than bodies
  with paint, and the silhouette is now fitted, but the folds are still
  procedural ring displacements and normal-map weave rather than hand-sculpted
  drape; large areas of tunic front/sleeve remain smoother than high-end
  cloth sculpts, and seams/stitching are mostly material/geometry ridges
  rather than modelled thread detail.
- **Boots/puttees detail:** silhouette, sole, heel, toe cap, laces and spiral
  puttee wraps exist, but close inspection shows simple beveled straps/boxes
  and low geometric lace detail. The leather gear atlas is baked at 1024 and
  stored at 512 px albedo/normal (256 ORM) to hit the VRAM budget, so buckles/
  leather grain soften at very close range.
- **Helmets:** shapes are distinct and period-correct in silhouette; paint
  wear/mud is baked procedurally, but they lack dents, rolled-edge
  imperfections, rivet-level hardware, and the Brodie fabric/leather liner
  detail is simple. Chinstraps are ribbon strips with a single buckle; the
  British strap sits cleanly under the chin, while the German strap's side
  section still reads slightly loose/wide around the cheek at extreme
  close-up and should be tightened in the next art pass.
- **Y-straps / back kit:** the German Y-strap front runs and back pad/ring
  read at distance, but the gas-mask canister covers much of the rear strap
  junction, making the rear routing look sparse from behind.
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
  sharing the same UVs/atlases; they hold silhouettes and UVs reasonably but
  can distort fingers, face and pocket edges at distance. There is no
  dedicated LOD3/impostor or 0.8-1.5k shadow proxy yet (documented as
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
   underarm wrap folds, hip/skirt tension, knee compression), stitched seams
   and buttons, better hands (rest/grip hand poses), stubble/weathering and
   eye wetness on faces, more worn/muddy paint and dent detail on helmets,
   cleaner Y-strap back routing, hand-modelled bread bag/canteen/haversack.
5. **Variants:** 3-4 MPFB body shapes/ages, skin/hair variants and
   officer/NCO/kit swaps sharing the same rig/atlas.
6. **Gate 2/3 assets:** `BoneMap` + SkeletonProfileHumanoid verification,
   finger grip pose library, dedicated FP arm maps, weapon sockets, and
   AnimationTree/IK/animation clips per `ANIMATION_FEEL.md`.
