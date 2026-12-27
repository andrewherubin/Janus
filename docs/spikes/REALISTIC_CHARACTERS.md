# Realistic WW1 Soldier Characters - Spike Findings and Recommendation

**Status:** Spike / research only. No runtime code, tests, catalogs, or production
assets were changed. This branch only adds this document and the spike-only
prototype script `tools/spikes/mpfb_ww1_soldier_prototype.py`.
**Date:** 2026-12-27
**Branch:** `spike/realistic-characters` (based on `main` @ `9d120a9`)
**Companion source:** `tools/spikes/mpfb_ww1_soldier_prototype.py`

## Executive Summary

The current character pipeline is not salvageable for realistic WW1 soldiers.
The seven committed GLBs are one-off AI-assisted full-body meshes with a
single material, 24 bones, no fingers, no face bones, and only `walk`/`run`
clips. Their silhouette is modern/civilian, not WW1; they cannot swap uniform
layers, cannot wrap fingers around a rifle, and they are too dense and
single-material-locked to scale to 10-40 soldiers with clean budgets. Tinting a
modern camo torso khaki will never produce a Brodie helmet, webbing pouches,
puttees, or a horizon-blue greatcoat.

The recommended replacement is a **$0 local CC0 pipeline**: Blender 4.2 LTS +
MPFB2 (MakeHuman parametric humans, CC0 output, 53-bone game rig with full
fingers) + CC0 Poly Haven/ambientCG PBR surfaces + **custom-authored WW1
garment/gear/helmet/weapon kits** + CC0 Quaternius animations retargeted to the
standard humanoid skeleton in Godot 4.8. The expensive part is not software - it
is the art production of credible cloth, webbing, boots and helmets. No
ready-made CC0 WW1 uniform kit exists; this must be treated as real modeling and
texturing work, not an asset download.

Prototype evidence on this machine (GTX 1070 Ti, Godot 4.8 Forward+):
- MPFB2 + Blender 4.2 installed and run headlessly from temp folders; a
  realistic male base with 53 bones (30 finger bones), 35,658 triangles and
  2K skin exported to GLB and rendered in Godot.
- A quick WW1 British *blockout* (body-shell tunic/breeches/puttees/boots,
  revolved Brodie helmet, belt/pouches/straps, CC0 Poly Haven 1K maps) exported
  with 56,960 triangles and 53 bones, and rendered in Godot. It proves the
  base/rig/material/export path works, but also proves that offset/shell
  garments look like a painted bodysuit and are **not shippable**. Proper
  garment modeling, sculpted folds, UV/atlas bakes and PBR texturing are
  mandatory.
- A CC0 static WW1 soldier GLB from Mint.gg (19,208 triangles, 1 material,
  unrigged) was evaluated: good far silhouette, smeared face/hands, no rig -
  suitable only as a far-LOD/reference, not a hero character.
- Per-character measured budgets: current GLBs are 278,969-300,000 triangles,
  1 material/surface, 3 embedded 2048x2048 JPEG maps, 24 bones; the naive kit
  prototype produced 23 meshes / 10 materials / 78 draw calls per character
  (3,013 draw calls for 40 copies) versus 8 draw calls per current character
  (133 for 40 copies). Merging by material and atlasing is non-negotiable.

Recommendation: **scrap the current seven GLBs as the production character
roster** (keep them only as a disabled fallback until the first WW1 slice lands),
do not build WW1 on the 24-bone rig, and replace the pipeline with MPFB2 base
humans + authored modular WW1 kits + standard humanoid rig + LOD chain.

---

## 1. Root-Cause Diagnosis of the Current Characters

### 1.1 Measured current state

Inspected locally: `game/assets/characters/*/*.glb`, `game/src/ui/character_asset_library.gd`,
`game/src/ui/character_actor.gd`, `game/src/ui/character_material_library.gd`,
`game/src/ui/viewmodel_rig.gd`, `game/shaders/first_person_arms.gdshader`,
`docs/design/CHARACTER_ASSETS.md`, and the legacy generated OBJs in
`game/assets/models/`. All seven GLBs were parsed and rendered in a temporary
Godot 4.8 Forward+ project (probe files outside the repo).

| Fact | Measured value |
|---|---|
| Asset count | 7 GLBs (`female_pilot`, `mechanic`, `jungle_explorer`, `female_mechanic`, `fisherman`, `female_soldier`, `modern_soldier`) |
| Source / license | Grab3D, CC0, `origin: ai_assisted_meshy_base_cleaned_in_blender` |
| Geometry per asset | ~278,969-300,000 triangles, 1 mesh, 1 primitive/surface, 1 material |
| Skeleton | 24 bones (`Hips`..`RightHand`); **zero finger bones**, zero face/jaw/eye bones, no twist bones, no root/weapon sockets |
| Animations | Only `walk` and `run` (1.0 s / 0.625 s), 72 channels (24 bones x T/R/S); no idle/aim/shoot/reload/crouch/death |
| Textures | 3 embedded JPEGs per GLB (basecolor, normal, metallic-roughness) |
| Actual texture size | **2048x2048 on all 7 assets** (parsed JPEG headers); `CHARACTER_ASSETS.md` lists 4K for five of them - documentation overstates reality |
| Imported VRAM (temp probe) | ~10.4-12.5 MiB compressed `.ctex` per character (`modern_soldier` 12.5 MiB, `mechanic` 10.4 MiB); ~80-90 MiB for all 7 |
| Skin weights | 4 influences (`JOINTS_0`/`WEIGHTS_0`), single denormalized all-in-one atlas UV |
| LODs | None |

### 1.2 Why they look bad and cannot become WW1 soldiers

1. **Wrong pipeline: one-off AI output instead of a controllable base + layers.**
   Each GLB fuses skin, clothes, boots and gear into one closed mesh with one
   UV atlas and one material. You cannot swap a tunic, remove a backpack, fit a
   Brodie helmet, recolor wool separately from leather, or reuse poses/outfits
   across characters. Extracted basecolor atlases show fragmented AI-baked UV
   islands, smeared faces and disconnected clothing fragments. The geometry is
   dense (300k triangles) *and* anatomically soft: the `mechanic` reads as a
   stylized caricature (exaggerated moustache, baggy cartoon forearms, apron),
   the modern soldier is modern digital camo with plate carrier and knee pads.
2. **Wrong era and wrong silhouette.** The only enabled era is `wwii`, with
   civilian 1940s archetypes plus a modern tactical soldier reused for enemies.
   There is no WW1 content in the catalog, era table, or roster data. WW1
   recognition is almost entirely silhouette and gear: Brodie/Stahlhelm/Adrian
   helmet, tunic skirt/greatcoat, webbing belt and pouches, puttees vs tall
   boots, pack/roll, rifle. None of that can be painted onto a modern mesh.
3. **Rig is far below realistic FPS minimum.** 24 bones with no fingers means
   weapon grips are faked by IK-ing the wrist to a point and rotating the hand
   bone (`CharacterActor._orient_hand_bone`); the static open-mitten hand never
   closes around a Lee-Enfield, Lebel, Gewehr 98 or trigger. No jaw/eye bones,
   no twist/helper bones, no root motion. Only two locomotion clips exist and
   the builder manually resamples tracks and writes bone poses in GDScript every
   frame for every actor (`_apply_blended_pose`), which scales poorly with 10-40
   soldiers. There is no aim/shoot/reload/death/hit/climb state support in the
   rig or clips.
4. **Single material destroys material identity.** Skin, wool, leather, canvas
   and steel share one albedo/roughness/normal atlas. `CharacterAssetLibrary.apply_material`
   then duplicates that material per instance and multiplies the entire body
   `albedo_color` by a tint - so skin gets tinted with the uniform, and the
   uniform can only ever be a recolored modern soldier. The recipes in
   `CharacterMaterialLibrary` mostly serve the legacy procedural OBJs, not the
   GLB surface. Weather response is a global roughness offset, not per-material
   cloth/leather/steel response.
5. **Face, hair and eyes are not hero-capable.** In the Forward+ probe, the
   close-up mouth/teeth and eye region smear into the basecolor texture, eyes
   are painted on, hair is fused into the atlas, and there is no separate
   cornea/iris, lash/brow card, skin normal or roughness. At showroom distance
   they read as mannequins with a photo-textured face; at portrait distance they
   do not meet a realistic bar.
6. **Budget and LODs are inverted for an FPS.** 300k triangles and no LOD chain
   is fine for a single hero on a turntable, not for 10-40 actors plus shadows.
   Skinning 24 bones is cheap, but 300k triangles has no distance fallback;
   everything is drawn at full density even at 100 m. The seven-asset payload is
   96.3 MiB in git and ~80-90 MiB VRAM compressed, with no shared skeleton
   animation library beyond walk/run.
7. **Docs overstate the assets.** `CHARACTER_ASSETS.md` and `UNIFIED_ART_STYLE.md`
   claim 4K PBR maps for several assets and "grounded semi-realistic" quality;
   the measured maps are 2048x2048 JPEGs and the visual result does not meet
   the realism bar the design docs claim. The legacy generated OBJ soldiers
   (`soldier_ally/enemy/officer.obj`, `view_*`) are procedural static meshes
   (no skeleton, no weights) and cannot bridge this gap.

**Verdict:** these assets should not be extended or reskinned for WW1. Keep them
behind a fallback flag only until the first replacement slice is ready, then
delete them from the roster.

---

## 2. Recommended Character Pipeline

### 2.1 Toolchain (all local, $0, verified on this Windows machine)

| Tool | Version tested | License / cost | Role |
|---|---|---|---|
| Blender | 4.2.9 LTS portable (`blender-4.2.9-windows-x64.zip`, 387 MB) | GPL, $0 | Modeling, sculpt, UV, bake, export, MPFB host |
| MPFB2 extension | 2.0.18 (43.8 MB) | GPLv3 add-on, CC0 output and assets | Parametric realistic base humans, rigs, assets, export staging |
| `makehuman_system_assets` | 267 MB zip (`_cc0.zip`, 280,737,770 bytes) | CC0 | Skins, eyes, brows/lashes, teeth, base clothes |
| Poly Haven textures | 1K JPG sets tested | CC0 | Wool, canvas/webbing, leather, painted metal; environment library already uses Poly Haven CC0 |
| ambientCG textures | CC0 library (not downloaded in this spike) | CC0 | Additional fabric/leather/metal/skin PBR |
| Godot | 4.8 stable (existing) | MIT | Import, animation/retarget/IK, rendering, profiling |
| Quaternius Universal Animation Library 1/2 | Standard free packs | CC0 | Base humanoid locomotion/combat clips; optional paid Pro/Source if needed |

All tools and temporary renders live outside the repo. Prototype script:
`tools/spikes/mpfb_ww1_soldier_prototype.py` (spike-only, not wired into
`tools/dev.py` or the game).

### 2.2 Base humans

- **Primary:** MPFB2 `HumanService.create_human()` with macro targets
  (gender/age/muscle/weight/height/proportions/race) plus individual face/body
  targets, then `TargetService.bake_targets()` before fitting assets (important:
  adding assets before baking shape-key macros leaves them fitted to the
  un-morphed neutral mesh - observed and fixed in the prototype).
- Strength: genuinely realistic human proportions, continuous parametric
  variation, proper hands with real fingers, low-cost game topology (~15.8k
  triangles after mask for the clothed body; ~26.7k unclothed base), full
  finger rig available immediately, CC0 output, scriptable end-to-end.
- Honest limits (confirmed in prototype renders): MPFB is *hand-made
  parametric*, not photoscanned. The stock 2K skin diffuse has no normal or
  roughness map in the GAMEENGINE material, reads flat/plastic under direct
  light, eyes look dead, and stock `short0x` hair is a dated 2000s cap with a
  visible hard hairline. MPFB's own site states this explicitly. Therefore the
  base is the correct **anatomy/rig foundation**, not a finished realistic face.
- **Face/head finishing (required):** add PBR skin (albedo + normal + roughness
  + AO/cavity, optionally pore/wrinkle detail baked from a displacement or
  sculpted detail layer), separate glossy eye/cornea material, brow/lash alpha
  cards, stubble/hair cards or helmet-hidden hair. For helmeted rank-and-file
  soldiers the Brodie/Stahlhelm/Adrian shadow and chinstrap hide most hair, so
  effort goes to jaw/mouth/eye/nose/normal detail. For hero mercenaries in the
  showroom, budget a higher-res head texture set (2K) and dedicated eye shader.
- **Body variants:** 3-4 baked male body shapes per faction (lean young, stocky,
  older/officer) from MPFB targets. Weight/height should be baked into the
  mesh + skeleton scale; do not attempt runtime morph sliders for soldiers.
- **Alternatives evaluated:** MetaHuman (UE account/EULA, cloud-era workflow,
  not local-only/CC0, not usable in a non-UE project without Epic's ecosystem
  constraints) - reject; Mixamo characters (Adobe login, non-CC0, redistribution
  terms, limited styling) - reject as source; Sketchfab one-offs (CC-BY/CC0,
  mostly static or login-required, inconsistent rigs/skinning) - reject as
  primary; Daz/Character Creator (paid/licensed store content, redistribution
  restrictions) - reject for $0; commission or paid base-mesh packs - flagged
  fallback only.

### 2.3 Modeling, sculpt, bake workflow (per faction kit)

1. Fit MPFB body at A-pose/T-pose; keep the game skeleton.
2. **Model garments as real clothing volumes**, not body-shell offsets:
   - Tunic/capote/greatcoat: block pattern panels around torso/arms, solidify,
     sculpt major folds/drape at chest/waist/elbows/skirt; collar, placket,
     buttons, pockets, shoulder straps, cuffs, unit patches.
   - Trousers/breeches: thigh/knee volume, knee blousing, cargo pockets for
     later war patterns.
   - Puttees: spiral or wrapped band geometry over the calf with clean normal
     detail; boots: real last/toe cap/heel/sole/eyelets/laces.
   - Webbing: belt, Y/valance straps, cartridge pouches with flaps and buckles,
     bayonet frog, haversack, water bottle, pack/blanket roll, gas mask bag,
     helmet covers/nets for later war.
   - Helmets: Brodie (shallow dome + wide brim + rim/chinstrap), Stahlhelm
     M1916 (flared skirt/visor/vent lugs/chinstrap), Adrian M1915 (brim + comb
     crest + badge).
3. Retopologize or decimate to LOD topology; clean UVs; keep clothing split
   from body below/under hidden areas (delete body faces under garments).
4. Bake high-poly -> low-poly in Blender Cycles: tangent-space normal, AO,
   curvature, material/ID masks; assemble roughness/metallic/AO (ORM) maps.
5. Texture in Blender nodes + bake (or free Material Maker / open-source
   ArmorPaint; paid Substance is optional, not required). Add dirt, mud,
   sweat, seam wear, rain darkening masks; keep albedo in PBR range (no baked
   lighting).
6. Build LOD0-3, shadow proxy and optional impostor; validate in Godot Forward+
   at 1080p with the existing overcast lighting and post-process.

**Important prototype lesson:** a 1-hour scripted blockout that offsets the
body mesh and revolves a helmet produces a recognisable far silhouette but
reads as a yellow bodysuit, leather socks and a toy plastic helmet up close.
The production bar requires actual garment sculpt/modeling and bake work. Budget
that as art, not scripting.

### 2.4 WW1 uniform/webbing/helmet/gear sources

- **No CC0 WW1 MakeHuman kit exists.** Checked MakeHuman community asset packs
  (system assets, hats01-04, suits01-03, equipment01-03, gloves01, shoes01-03):
  they contain modern/generic/formal/fantasy clothes and a modern M1 helmet
  (`hats02`), not WW1 service dress, Brodie, Stahlhelm, Adrian, puttees or 1908
  webbing.
- **Primary: author the WW1 kits in Blender** over the CC0 MPFB base, using
  historical photo/pattern reference for proportions and layout. Historical
  garment/equipment designs themselves are not copyrighted; the mesh/UV/texture
  work is ours (CC0/project-owned). Keep a small library: tunic body pattern,
  sleeve/cuff, pocket/flap, button, collar, strap, buckle, pouch shell, boot
  last, three helmet shells. This amortizes across factions.
- **Reference / optional third-party pieces:**
  - Sketchfab "Great War helmets" by Volmet (Brodie, Adrian, Stahlhelm M1916,
    ~4.5k triangles, **CC BY 4.0**, login required, Sketchfab download):
    https://sketchfab.com/3d-models/great-war-helmets-bbb1f1743a144b9791ba8622485f59f1
    Useful as shape reference or a CC-BY attributed starting point if the
    repo accepts CC-BY with attribution; otherwise model from reference for a
    clean CC0 chain.
  - Sketchfab WW1 British helmet variants (FOXYSCA, Warloo, HafizulFikri) are
    CC BY (some listed without license); check each page before any use.
  - Sketchfab "WW2 Panzergrenadier 2k (CC0)" by britdawgmasterfunk (27k tris,
    2K PBR, Mixamo rig; page incorrectly lists CC-BY because of Sketchfab's
    attribution flag while author states CC0; login required) is a useful
    *topology/density reference* for a 27k-triangle period soldier, but it is
    WW2, not WW1.
  - Mint.gg "World War I Soldier" (CC0, 19,208 triangles, 1 mesh, 1 material, 3
    JPEGs, 1.67 MB, static): https://mint.gg/free-3d-models/world-war-i-soldier
    - evaluated; good basic Brodie/khaki/webbing/puttee/boot silhouette at
    distance, but smeared face/hands, fused single material, unrigged. Use only
    as a far-LOD/impostor reference or silhouette comparison, never as the
    rigged soldier.
  - Sketchfab "Military Character Kit 1.1 (CC0)" (1.4M tris, modern kitbash,
    basic textures, login required) - modern only, not WW1.
- **Rifles:** existing repo view guns are WW2/modern (`view_rifle_m24`,
  `rifle_30cal`, etc.); author or source period rifles separately (SMLE No.1
  Mk III, Lebel M1886/Berthier, Gewehr 98, M1903/M1917) as 8-15k triangle PBR
  meshes with shared materials and a muzzle/support anchor convention.

### 2.5 PBR materials and texture budget

- Separate materials by physical response, never one atlas for the whole body:
  1. **Skin/head** (1K-2K): albedo, normal, roughness/AO; optional SSS-look via
     Godot subsurface scattering (Godot 4.8 Forward+ supports SSS on
     `StandardMaterial3D`) kept subtle; eyes/brows/lashes separate small textures.
  2. **Uniform atlas** (1K-2K per faction, shared by all variants): wool /
     greatcoat / trousers / puttees / canvas webbing / helmet paint, with
     normal + roughness/AO and color masks/decals for faction/camo/rank. Share
     the same atlas across body variants via UV layout offsets or variant
     palette swaps.
  3. **Leather/gear** (1K-2K): boots, belts, ammo pouches, holsters, straps,
     bayonet frog; or fold into the uniform atlas if texel density allows.
  4. **Weapon** (1K-2K): wood, parkerized steel, brass, leather sling.
  5. **Transparency cards**: brows, lashes, hair (512 atlas, alpha scissor or
     alpha hash, never full overdraw alpha blend on crowds).
- Sources: Poly Haven CC0 (`poly_wool_herringbone`, `brown_leather`,
  `fabric_pattern_07`, `green_metal_rust` tested; `hessian_230`, `wool_boucle`,
  `rusty_painted_metal` available), ambientCG CC0; tileable procedural detail
  in Blender/Material Maker. Tint/grade albedo per faction (British khaki drab
  vs French horizon blue vs German feldgrau vs US olive drab).
- Resolutions: 2K only for hero/FP/uniform atlas; 1K for LOD1-2/crowd textures;
  512 or atlas-packed for far LOD. Godot imports glTF textures as lossless
  mode 0 by default but `detect_3d/compress_to=1` switches 3D-used textures to
  VRAM compression; verify `.import` settings and measure `.ctex` sizes. Target
  ≤10-14 MiB compressed VRAM per unique full character/variant, shared across
  variants; aim ≤80-120 MiB total for the launch roster.
- Weather: wetness darkens albedo/roughens→glosses cloth/leather/steel per
  material, driven from the existing weather preset data (keep the current
  tint/wetness API shape if useful).

### 2.6 Hair, eyes and face realism

- Short military hair is mostly covered by helmets; for uncovered faces
  (recruits/showroom/officers) use layered hair cards (scalp base + alpha cards)
  rather than the MPFB `short0x` solid cap, or keep helmets/caps on field
  characters.
- Eyes: separate eyeball mesh + cornea layer (clear glossy), iris/pupil texture,
  dark limbal ring, subtle eye white veins; eye bones (or aim constraint) for
  head-look; avoid painted eyes.
- Brows/lashes: alpha cards; stubble/dirt/freckles via albedo/normal layers.
- Skin: normal + roughness map with pore/wrinkle/stubble variation and
  non-uniform roughness (oily T-zone, dry cheeks); avoid fully smooth plastic
  highlights. MPFB "enhanced" skin materials (`ENHANCED_SSS` in Blender) are a
  starting point for baking, not directly glTF-friendly.
- Facial animation (happy/angry/speak/blink) is optional for helmeted soldiers;
  add jaw + eye bones (already in MPFB `mixamo_unity` 64-bone rig) and CC0
  face-unit targets if showroom mercs need expression. For first pass, a
  neutral realistic face with good materials is enough.

### 2.7 First-person arms and hands

- **Scrap** the current concept of slicing arm triangles from a single-material
  full-body GLB, scaling the arms 1.36x/1.06x, and IK-ing wrist-only hands with
  static baked fingers. It cannot wrap fingers around a grip/trigger and looks
  stretched at the elbows/cuffs.
- **Keep** the `ViewmodelRig` data contract (per-weapon right/left grip anchors,
  palm vectors, ADS offsets, shoulder anchor, cached arm mesh) and the
  `first_person_arms.gdshader` wetness/palette uniforms concept.
- **Build dedicated FP arms:** forearms + hands (+ sleeves/cuff/glove or bare
  hand per faction) modeled/sculpted for close-up, 12-20k triangles LOD0,
  same 53-64 bone humanoid skeleton with full fingers (so pose/hand animation
  clips are shared), 1K-2K atlas, 2-3 materials max, no full-body mesh loaded in
  FP. Add per-weapon grip poses (finger pose clips / pose library, not only
  wrist IK): SMLE hold/aim/bolt-cycle/reload, Gewehr 98, Lebel/Berthier, pistol,
  grenade throw, MG grip. Use Godot `TwoBoneIK3D` for arms plus finger pose
  clips blended by `AnimationTree`; reserve GDScript IK for the two wrist
  targets/ADS offsets.

---

## 3. Rigging, Animation, LOD and Runtime Strategy

### 3.1 Skeleton standard

Recommended skeleton: 56-64 bones, 4 weights per vertex, humanoid profile-
mapped.

- Core: root, pelvis/hips, spine_01..03, neck_01, head.
- Face (optional hero/specialist): jaw, eye.L, eye.R (+ optional eyelid bones;
  skip for helmeted rank-and-file).
- Arms: clavicle, upperarm, lowerarm, hand per side.
- **Fingers: 3 bones x 5 fingers (thumb/index/middle/ring/pinky) per hand = 30
  bones.** This is the single biggest rig upgrade over the current 24-bone rig.
- Legs: thigh, calf, foot, ball/toe per side.
- Extra: 2-4 weapon socket bones or `BoneAttachment3D` on hand_r/chest/back;
  optional twist bones only if elbow/shoulder folds collapse (otherwise skip for
  64-bone budget).
- MPFB presets: `game_engine` = 53 bones with all fingers (verified); `mixamo` =
  52 bones with fingers; `mixamo_unity` = 64 bones adding jaw + eyes + breast/
  buttock (can strip unused); `default` = 163 bones incl. face/tongue (verified)
  - too heavy for 10-40 crowd soldiers, useful only as a hero face source.
  Recommended production base: MPFB `game_engine` 53 bones + optional 3 face
  bones, or `mixamo_unity` 64 stripped of unused bones.
- Naming: pick one canonical naming scheme (MPFB game_engine or Mixamo-style)
  and map via Godot `SkeletonProfileHumanoid` + `BoneMap`; do not hardcode bone
  names in gameplay GDScript as the current 24-bone `CharacterActor` does.
  Verify retargeting in Godot 4.8 (`RetargetModifier3D`, `SkeletonProfileHumanoid`,
  `BoneMap`, `SkeletonModifier3D`, `AimModifier3D`, `LookAtModifier3D`,
  `SpringBoneSimulator3D`, `TwoBoneIK3D`, `JacobianIK3D`, `ModifierBoneTarget3D`
  all exist in the local Godot 4.8 binary - checked via `ClassDB`).
- AnimationTree: use Godot's native `AnimationMixer`/`AnimationTree` (BlendTree/
  BlendSpace for locomotion, state machine for idle/alert/aim/fire/hit/death,
  OneShot/additive for recoil and bolt cycle) instead of the current GDScript
  per-frame bone resampler. Drive IK/aim modifiers only at 20 Hz for distant
  actors; let the engine skin GPU-side.
- Root motion: author locomotion in-place with explicit speed; use root motion
  selectively for vaults/climbs/deaths or keep in-place and translate capsule in
  gameplay code. Separate `Root` bone enables engine retargeting.
- Facial/eye: optional jaw/eye bones; eye aim via `LookAtModifier3D` or bone
  track. Blink as material/eye blend or eyelid bones for showroom heroes.

### 3.2 LOD chain and instancing budgets

Proposed per-soldier budget (GTX 1070 Ti, 1080p, ~60 fps; target add ≤2-3 ms
for 10-20 nearby soldiers, ≤5 ms for 40 including shadows):

| LOD | Distance (guideline) | Triangles | Materials | Shadow |
|---|---|---:|---:|---|
| LOD0 | 0-15 m / showroom / FP arms (separate) | 25-35k soldier; 12-20k FP arms | ≤4 (ideally 1 skinned mesh, 3-4 surfaces) | cast, full |
| LOD1 | 15-35 m | 10-15k | ≤3 | cast, full/proxy |
| LOD2 | 35-70 m | 4-6k | ≤2 | cast proxy only or off |
| LOD3 / impostor | >70 m | 1.2-2.5k or 2-plane/8-view impostor | 1 | off (or blob/decal) |
| Shadow proxy | 15-40 m | 0.8-1.5k | 1 | proxy replaces LOD1/2 in shadow pass |

- Bake LODs in Blender (retopo/decimate from LOD0, preserve silhouette and
  UV seams), export per-LOD nodes/meshes or separate GLBs; drive switching with
  `GeometryInstance3D.visibility_range_begin/end` and hysteresis; Godot's
  automatic import LODs are not a substitute for a hand-validated skinned chain.
- Merge all opaque kit pieces into one skinned mesh per LOD with material
  surfaces (3-4). Never ship 23 mesh objects/10 materials per soldier: measured
  78 draw calls for one prototype copy, 757 for 10, 3,013 for 40, versus 8/37/133
  for the current single-material soldier (temporary Godot 4.8 probe). Even with
  4 materials and shadow pass, keep total ≤8-12 draw calls per visible LOD0
  soldier.
- Instancing: share mesh/skeleton/texture resources across variants; use
  Godot skinning with per-instance material overrides only at low count. For
  distant crowds use static merged/impostor MultiMesh or baked vertex animation
  (VAT) with one shared material; multi-mesh MultiMesh cannot skin a skeleton.
  Limit visible animated soldiers to those within combat/AI range; distant
  sentries/patrols can use the impostor/static pose path already used by
  liveliness actors.
- VRAM/textures: share one uniform atlas per faction across all body variants;
  total unique character textures target 80-120 MiB compressed for the full
  launch roster (British/French/German/US + officers/FP arms), loaded per
  mission/faction rather than all at boot if possible. Current 7 assets already
  occupy ~80-90 MiB for only two usable modern/civilian silhouettes.
- Animation update throttling: native AnimationTree on all visible actor
  skeletons; 20 Hz or lower logic/IK updates for >20 m actors; no per-frame
  GDScript sampling of every bone for every soldier.
- Reference target: GTX 1070 Ti local mission baseline is ~9-17 ms per the
  existing graphics docs (no SSAO, volumetric fog on). The proposed character
  budgets are small relative to that, but must be validated with real GPU
  timing and frame captures; this spike measured draw calls/triangles and
  CPU-submission deltas only (temporary unthrottled probe: current 300k-tri
  soldier 1.39 ms at 1 -> 3.24 ms at 40, 209k -> 4.88M rendered primitives;
  prototype kit 0.91 -> 4.34 ms, 78 -> 3,013 draw calls). Those deltas are not
  GPU frame times, but the draw-call scaling is decisive.

---

## 4. Evaluated Source Options, Licenses and Recommendations

| Option | License / cost | Verified findings | Verdict |
|---|---|---|---|
| **MPFB2 (MakeHuman plugin for Blender)** https://extensions.blender.org/add-ons/mpfb/ , https://github.com/makehumancommunity/mpfb2 | GPLv3 tool; CC0 output/assets; $0 | 2.0.18, 43.8 MB, Blender 4.2+; installed headless in temp; generated male with 53-bone finger rig; 35,658 tris base export; scriptable | **Primary base human generator** |
| **makehuman_system_assets** https://static.makehumancommunity.org/assets/assetpacks/makehuman_system_assets.html | CC0; $0 | 267 MB zip; skins/eyes/brows/lashes/teeth/hair/base clothes; no WW1 clothes | **Primary base parts** |
| **Blender 4.2.9 LTS** https://download.blender.org/release/Blender4.2/ | GPL; $0 | 387 MB portable zip; ran headless; glTF export, Cycles bake, sculpting | **Primary DCC** |
| **Poly Haven PBR** https://polyhaven.com/textures | CC0; $0 | API verified; 1K wool/leather/canvas/rust-painted-metal maps; existing repo environment assets already use Poly Haven CC0 | **Primary surface source** |
| **ambientCG** https://ambientcg.com | CC0; $0 | Large CC0 PBR library; not needed for prototype | **Primary fallback surfaces** |
| **Quaternius Universal Animation Library 1 & 2** https://quaternius.com/packs/universalanimationlibrary.html , https://quaternius.itch.io/universal-animation-library | CC0; Standard free, Pro $9.99, Source $14.99 (one-time, optional) | 120+/130+ humanoid clips, Godot-ready, CC0, in-place + root-motion variants; Standard free subset; verify which rifle/aim/shoot clips are in Standard before committing | **Primary animation source** (free Standard first; optional one-time paid only if full source needed) |
| **Current Grab3D AI GLBs** (already in repo) https://grab3d.com | CC0; $0 | 278,969-300,000 tris, 24 bones, no fingers, 2K JPEGs, walk/run only, single material, modern/civilian | **Scrap from roster**; temporary fallback only |
| **Mint.gg WW1 Soldier** https://mint.gg/free-3d-models/world-war-i-soldier | CC0; $0 | 19,208 tris, 1 mesh/material, 3 JPEGs, 1.67 MB static; good far silhouette, smeared face/hands, unrigged; $5 animated library uses 17-bone rig (no fingers) | **Fallback far-LOD/reference only** |
| **Sketchfab Great War helmets** (Volmet) https://sketchfab.com/3d-models/great-war-helmets-bbb1f1743a144b9791ba8622485f59f1 | CC BY 4.0 (attribution); Sketchfab login; $0 | Brodie/Adrian/Stahlhelm M1916, 4.5k tris | Optional reference / CC-BY helmet source if policy allows attribution |
| **Sketchfab WW2 Panzergrenadier 2k** https://sketchfab.com/3d-models/ww2-panzergrenadier-2k-cc0-6a104431bcb8400080b79446ec019696 | Author says CC0; page flags CC BY; login | 27k tris, 2K PBR, Mixamo rig; WW2 not WW1 | Reference only; licensing metadata conflict |
| **Sketchfab Military Character Kit 1.1 / CC0 soldiers collection** | CC0/CC-BY mix, login | Modern kitbash 1.4M tris, basic textures; collection is mostly modern and license-varied | Reject for WW1 pipeline |
| **Mixamo** https://www.mixamo.com | Adobe account, online, royalty-free usage terms (not CC0); $0 | Large mocap library; account/service/license dependency; raw redistribution restrictions | Optional reference only; prefer CC0 Quaternius |
| **MetaHuman** https://metahuman.unrealengine.com | Epic account/EULA; $0 to use in UE ecosystem | Cloud/UE-centric; not local-only/CC0; export/use restrictions outside UE | Reject |
| **Daz / Reallusion Character Creator / Fab paid packs** | Paid/licensed, account | High quality but not $0/CC0; redistribution terms need legal review | Paid fallback only, flagged separately |
| **MakeHuman community packs** (hats02 CC0 M1, suits01 CC0 formal, etc.) | CC0 / CC-BY | No WW1 service dress/webbing/helmets found | Not a WW1 kit source |
| **Paid one-time options** | e.g. Quaternius Pro $9.99 / Source $14.99; commissioned WW1 kit (quote; license buyout/CC0 required) | No subscription needed | Flag only if in-house modeling capacity is insufficient |

### What to scrap vs reuse from the current codebase

**Scrap / replace**
- The 7 Grab3D GLBs as the production roster for mercenaries/enemies/allies.
  Keep behind a disabled fallback flag until the first WW1 player/enemy slice
  exists, then remove.
- `RIG_FAMILY = grab3d_humanoid_24` / 24-bone skeleton / `SAMPLE_BONES` list /
  `walk`+`run`-only clip contract as the long-term character standard.
- GDScript per-frame full-skeleton resampling in `CharacterActor` as the crowd
  animation path.
- Single-material albedo tinting as the outfit/appearance system.
- `ViewmodelRig` arm extraction from a full-body single-material GLB and
  scale-hack arms.
- "4K PBR" claims and "grounded semi-realistic" status in character docs that
  do not match measured files/renders.

**Reuse**
- `CharacterAssetLibrary` catalog/manifest/provenance/size-budget pattern and
  local-only res:// loading.
- `CharacterActor` adapter concepts: normalization to target height, showroom
  pose hold, wetness/tint API surface, two-bone IK math as fallback.
- `CharacterMaterialLibrary` PBR recipe/manifest and `environment_assets.py`
  validation pattern for committed CC0 textures/manifests.
- `MercenaryModelPreview` showroom lighting/static-preview layout.
- `ViewmodelRig` per-weapon grip/ADS anchor data and cached-rig approach, plus
  `first_person_arms.gdshader` tint/wetness uniform contract (rebuilt around
  dedicated FP arms with finger rig).
- Mission actor attach points, hitboxes, enemy/ally presentation logic and
  network/identity wiring - swap the visual/rig layer underneath.

---

## 5. Prototype Evidence, Visual Findings and Measured Budgets

### 5.1 What was run (all temp files outside the repo; no repo assets committed)

- Downloaded Blender 4.2.9 LTS portable (387 MB), MPFB 2.0.18 extension zip
  (45,956,992 bytes), `makehuman_system_assets_cc0.zip` (280,737,770 bytes) and
  12 Poly Haven 1K JPG maps into `%TEMP%`; installed MPFB with a temp
  `BLENDER_USER_RESOURCES`; ran Blender 4.2 headless and Godot 4.8 Forward+ on
  the GTX 1070 Ti with temporary `res://` probe projects outside the repo.
- Prototype A - MPFB base male (`game_engine` rig, middle-age Caucasian male
  skin GAMEENGINE, eyes/brows/lashes/hair; exported `mpfb_base.glb` 9.87 MB).
- Prototype B - MPFB civilian (`male_casualsuit03`, `shoes04`, `short02`, plus
  teeth/tongue; `mpfb_civilian.glb` 26.40 MB) to inspect stock clothing/hair.
- Prototype C - scripted WW1 British blockout on the MPFB base + Poly Haven CC0
  maps (tunic/breeches/puttees/boots body-shell offsets, revolved Brodie,
  belt/4 pouches/straps, puttee bands) exported as
  `mpfb_ww1_soldier_prototype.py` -> `mpfb_ww1_kit.glb` (23,474,044 bytes,
  23 meshes, 10 materials, 18 embedded images, 53 bones, no animations).
- Prototype D - Mint.gg CC0 WW1 Soldier static GLB (1,667,856 bytes) rendered
  in the same probe and compared side by side.
- Temporary Godot 4.8 probe project captured 1280x720 Forward+ screenshots
  (front, 3/4, close-up, side, back) for the current `modern_soldier`,
  `mechanic`, MPFB base/civilian, kit blockout and Mint soldier, plus a
  draw-call/triangle count probe at 1920x1080. Probe projects and screenshots
  were deleted/left outside the repo.

### 5.2 Visual findings

- **MPFB base body/face:** realistic human proportions and correct hands with
  five individually articulated fingers; face is clearly human but generic,
  soft and clean; skin is smooth/plastic with no visible pores because the
  stock GAMEENGINE export only carries a diffuse map; eyes read dead without
  cornea/iris roughness. Stock `short04`/`short02` hair looks like a solid cap
  with a hard hairline; stock clothes look 2004-era (striped shirt, shiny jeans,
  simple shoes) and are unusable as WW1 uniforms without replacement. This
  validates MPFB as the anatomy/rig foundation and disproves using stock
  skin/hair/clothes as final realism.
- **Current GLBs:** `modern_soldier` is a passable mid-detail AI modern soldier
  at 3/4 distance but modern-camo/plate-carrier/knee-pads; `mechanic` is a
  stylized caricature with an apron; faces collapse into smeared textures at
  close-up; hands are static open mitts. All are one-material lock-ins.
- **WW1 blockout kit:** at ~3 m the Brodie + khaki tunic + pouch belt + puttee
  bands silhouette is immediately readable as WW1 British, and the 53-bone rig
  is intact. Up close it fails badly: offset shells read as a tight bodysuit
  with no collar/placket/pockets/folds, boots look like leather socks, helmet
  is faceted glossy bright green, pouches are hard boxes, straps are round
  tubes, colour is too saturated yellow and skin is flat. This is expected from
  scripted offsets and confirms that sculpted garment modeling/baking (2.3) is
  the bulk of the work.
- **Mint WW1 static:** best uniform silhouette of the non-rigged options at
  distance, but close-up face/eyes are melted/blurred, hands are fused, it is
  unrigged and single-material; useful only as far-LOD/reference.

### 5.3 Measured budgets

| Asset / prototype | Tris | Meshes / surfaces | Materials / images | Bones | VRAM compressed (`.ctex`) | GLB size |
|---|---:|---:|---:|---:|---:|---:|
| Current `modern_soldier` | 278,969 | 1 / 1 | 1 / 3 x 2048^2 | 24 (no fingers) | 12.5 MiB | 13.57 MB |
| Current `mechanic` | 300,000 | 1 / 1 | 1 / 3 x 2048^2 | 24 | 10.4 MiB | 14.34 MB |
| Current `female_pilot` (checked) | 300,000 | 1 / 1 | 1 / 3 x 2048^2 | 24 | ~11-12 MiB | 14.55 MB |
| MPFB base prototype | 35,658 | 6 / 6 | 6 / 6 maps (skin 2K, eye 1K, teeth 2K, hair 2K) | 53 (30 fingers) | n/a | 9.87 MB |
| MPFB civilian prototype | 35,580 | 9 / 9 | 9 / ~10 maps (incl. 4K cloth normal) | 53 | n/a | 26.40 MB |
| WW1 blockout kit prototype | 56,960 | 23 / 23 | 10 / 18 maps (1K) | 53 | 26.1 MiB | 23.47 MB |
| Mint.gg WW1 static | 19,208 | 1 / 1 | 1 / 3 JPEG | 0 | n/a | 1.67 MB |
| **Proposed LOD0 target** | 25-35k | 1 / 3-4 | 3-4 (1-2K atlas) | 53-64 | 8-14 MiB / variant (atlas shared) | ~8-16 MB |
| **Proposed LOD1** | 10-15k | 1 / 2-3 | 2-3 | 53-64 | shares atlas | - |
| **Proposed LOD2** | 4-6k | 1 / 1-2 | 1-2 | 53-64 (or fewer) | shared/1K | - |
| **Proposed LOD3/impostor** | 1.2-2.5k / 2-plane | 1 / 1 | 1 | static/VAT | 1-4 MiB shared atlas | - |
| **Proposed FP arms** | 12-20k | 1 / 2-3 | 2-3 (1K-2K) | 53-64 | 4-8 MiB | ~4-8 MB |

- Temporary draw-call probe (1920x1080, Forward+, shadows on, unthrottled):
  current soldier 8 draw calls (1 copy) -> 37 (10) -> 73 (20) -> 133 (40);
  blockout kit 78 (1) -> 757 (10) -> 1,553 (20) -> 3,013 (40). Primitives
  counted 209k -> 4.88M (current, 40) and 78k -> 2.89M (kit, 40). CPU frame
  deltas under no vsync: current 1.39 / 1.67 / 2.09 / 3.24 ms, kit 0.91 / 1.66
  / 2.49 / 4.34 ms for 1/10/20/40; these are not GPU frame times (the probe had
  no world rendering), but they show the per-mesh/material CPU/draw-call risk.
  With a 4-material merged kit, draw calls should approach the current
  single-material count (~4-8 per soldier) rather than 78.
- Expected per-character GPU cost at target budget: 25-35k triangles is
  negligible on a 1070 Ti; cost is dominated by draw calls, skinning/shadow
  passes and texture bandwidth, so the controlling levers are ≤4 materials,
  shared atlases, LOD2/impostor beyond 35-70 m, and shadow casting only on
  near LOD0/1 or a small proxy. Validate with real frame captures before
  claiming a number.

### 5.4 Vertical-slice roster (1916-1918)

Start with **British/Commonwealth + German** for the first playable WW1 slice,
then French and US. Build variants modularly from one base + shared atlases.

| Faction | Uniform / legwear | Webbing / pack | Headgear | Rifle / special |
|---|---|---|---|---|
| **British / Commonwealth** | Khaki drab 1902 Pattern Service Dress tunic (stand collar, 4 pleated pockets, shoulder straps, rifle patches), khaki breeches, khaki wool puttees, ankle/ammunition boots; 1917/18 greatcoat variant | 1908 Pattern web belt, basic pouches, cross straps, bayonet frog, water bottle, haversack/small pack, PH/box respirator bag; officer Sam Browne | Brodie Mk I (1916+, painted khaki-green, later net/cover), soft cap for rear/early, officer peaked cap | SMLE No.1 Mk III (+ Pattern 1907 bayonet), Lewis gun gunner variant |
| **French** | Horizon-blue M1915 greatcoat (`capote`) over breeches, puttees/leathers, boots; later simplified 1918 pattern | Leather/web belt, 3-cell cartridge pouches, Y-straps, bread bag, canteen, mess tin, gas-mask bag | Adrian M1915 helmet (brim + comb crest + front badge), kepi for rear/officer | Lebel M1886 / Berthier 07/15 or 1916, Chauchat gunner |
| **German** | Feldgrau M1907/10 or simplified M1915 tunic, breeches, jackboots (or M1914 schnürschuhe + puttees late war); officer private-purchase tunic | M1909/1915 leather belt + 3 ammo pouches per side, Y-straps, bread bag, canteen, gas-mask canister, Zeltbahn/tornister | Stahlhelm M1916 (or early Pickelhaube with cover 1914-15), officer peaked cap | Gewehr 98, MG08/15 gunner variant |
| **United States (optional)** | Olive-drab M1917 tunic and breeches, khaki wool puttees, Pershing/field boots | M1917 web belt, ammo pouches, suspenders, haversack, canteen, M1917 gas mask | M1917 Brodie-style helmet (or campaign hat early) | M1903 Springfield / M1917 Enfield |

Shared modular variants: 3-4 body shapes/ages, 4-6 face/hair/skin-tone
variants, officer (leather belt, binoculars, map case, pistol holster, cap),
medic (satchel/armband), gunner (ammo belt/glove/weapon), engineer/sapper
(tools/demo pouches), sniper (scoped rifle/scrim). All variants reuse body +
uniform atlas + rig; only gear material/decals/meshes swap. `MercenaryData`/
`IdentityRules` era data would need a new `ww1` pool when this exits spike
stage (not done here).

### 5.5 Effort estimate and cost

- Money: **$0** required. One-time optional costs only if needed: Quaternius
  Pro $9.99 / Source $14.99 (full 120+ clips + .blend), or a commissioned/
  licensed WW1 kit (must guarantee project-compatible license/CC0, quote
  separately). No subscription/cloud/paid runtime dependencies.
- Effort (experienced 3D generalist, rough order):
  - Pipeline setup + base generator (MPFB headless, skeleton/LOD/bake scripts):
    2-4 days.
  - First faction kit (British: tunic, breeches, puttees, boots, webbing/pack,
    Brodie, LODs/UV/PBR, 2 body variants): 5-8 days (the hard part).
  - Each additional faction kit: 3-5 days (pattern reuse).
  - FP arms/hands + per-weapon grip poses: 2-4 days.
  - Animation import/retarget, AnimationTree setup, aim/fire/reload/additive
    clips: 3-5 days.
  - Godot runtime integration (new actor/kit adapter, LOD/crowd/tests/docs):
    4-7 days.
  - Total for British + German slice: roughly 3-5 weeks part-time / ~2-3 weeks
    focused; full four-faction roster 6-10 weeks. Without an artist on the team,
    budget external commissioning rather than assuming a code-only solution.

---

## 6. Honest Gaps, Risks and Next Steps

### Gaps and risks

1. **Biggest risk: garment/gear art production.** No CC0 WW1 uniform kit exists;
   offset/shell scripting is not enough (proved by prototype). If nobody on the
   team can sculpt/model cloth to a believable bar, the $0 route cannot close
   the visual gap and a paid/commissioned kit with clear licensing becomes the
   pragmatic fallback.
2. **MPFB face/skin ceiling.** MPFB is parametric hand-made, not photoscanned;
   stock skin/hair/eyes fail close-up. Requires PBR skin normal/roughness work,
   better eye/cornea/lash/brow/hair authoring and good lighting; may still lag
   commercial MetaHuman/scan quality on showroom hero faces. Helmeted soldiers
   are a much easier target than bare-faced heroes.
3. **Animation/retarget validation not completed.** Quaternius CC0 library was
   verified by page/reputation, not downloaded in this spike; the exact free
   Standard clip list (rifle aim/fire/reload/bolt) must be checked before
   relying on it. Godot 4.8 retargeting/IK classes exist (verified), but actual
   quality of retargeting MPFB finger/skeleton naming to the humanoid profile
   and grip poses needs testing. Mixamo is not CC0/offline - avoid making it a
   dependency.
4. **License hygiene.** Keep a clean CC0 chain for committed assets. CC-BY
   Sketchfab helmets would require attribution and policy approval; Sketchfab
   pages often show contradictory licenses (author says CC0, page shows CC-BY);
   Quaternius Pro/Source paid downloads must be checked for CC0/redistribution
   terms before committing anything. Never commit Mixamo/MetaHuman/Daz raw
   content.
5. **Performance evidence is partial.** This spike measured triangles,
   draw calls, texture memory and CPU-submission deltas in a temp probe, not
   real mission GPU frame times with 10-40 soldiers, shadows, fog and world
   streaming. The current game's local 1080p baseline is ~9-17 ms; the LOD,
   atlas, shadow-proxy and animation throttling plan must be profiled on the
   1070 Ti before any "60 fps" claim.
6. **Godot tooling limits.** Skinned LOD generation is manual; there is no
   turnkey crowd impostor/instancing pipeline yet; the current custom
   `CharacterActor` sampler and `ViewmodelRig` assume 24 bones and will need a
   v2 adapter (bone-agnostic, AnimationTree-driven, LOD-aware) with tests.
7. **Scope.** This spike only covers characters. The WW1 pivot also touches
   eras/roster data (`wwii` -> `ww1`), weapons, maps and UI; none of that was
   changed here. Old assets remain untouched on `main`.
8. **Docs truthfulness.** Correct `CHARACTER_ASSETS.md` 4K claims and status
   wording when the replacement lands.

### Next steps (recommended order)

1. **Decision:** approve scrapping the seven Grab3D GLBs as the production
   roster (fallback only), and approve MPFB2 + authored modular WW1 kits as the
   pipeline. Confirm whether CC-BY (attributed) reference/proxy assets are
   acceptable or CC0-only.
2. **Base pipeline:** turn the spike script into a reproducible `tools/` asset
   build step (local Blender 4.2 + MPFB2, not CI) generating 3-4 male body
   variants, 53-64 bone rig, LOD0-2 bodies, canonical bone naming and Godot
   humanoid `BoneMap`; add manifest/provenance checks like environment assets.
3. **Hero slice:** model the British 1916 soldier kit properly (sculpted tunic,
   webbing, puttees, boots, Brodie, pack) with 2-3 UV/PBR atlases and LOD0-3;
   validate Forward+ 1080p screenshots against references and replace the
   prototype bar. Measure real tris/materials/VRAM/draw calls and frame time
   with 10-40 actors.
4. **Animation and FP:** import Quaternius CC0 Standard clips, retarget in
   Godot 4.8, author rifle grip/bolt/reload/death additions; build dedicated
   FP arms + finger poses for the period rifles.
5. **Runtime integration:** data-driven kit/variant catalog, LOD/visibility and
   shadow proxy selection, merged-by-material meshes, remove GDScript
   per-bone resampling for crowds; keep showroom/portrait flow and tests;
   update `CURRENT_STATE.md`, `CHANGE_MAP.md`, `CHARACTER_ASSETS.md`.
6. **Scale:** replicate French/German/US kits via shared patterns and atlases;
   only then retire the legacy fallback assets and update the web/Pages copy.
