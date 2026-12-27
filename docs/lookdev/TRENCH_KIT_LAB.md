# WW1 Trench Kit - Gate 1 Look-Dev Lab

**Status:** Gate 1 look-dev assets (2026-12-27), branch `lookdev/trench-kit`
based on `main` `6a1ec96` (Gate 0 decisions + standards). This is a
**look-dev kit stream**, not a Gate 1 pass claim: characters, hero weapons,
terrain material stack, final lighting calibration and blind review belong to
the other Gate 1 streams. No WW2 runtime/content was modified.

**Asset root:** `game/assets/ww1/trench_kit/`
**Generator:** `tools/ww1_art/build_trench_kit.py` + `tools/ww1_art/kit_textures.py`
**Validator:** `tools/ww1_art/validate_trench_kit.py` (std-lib only)
**Authoritative inventory:** `game/assets/ww1/trench_kit/manifest.json`
**Provenance:** `game/assets/ww1/trench_kit/PROVENANCE.md`
**Look-dev probe (not shipped):** `lookdev/trench_kit_lab/` (Godot 4.8 Forward+)

Measured totals (from GLB read-back, verified by the validator):

| Metric | Value |
|---|---:|
| Modules (LOD0) | 40 |
| LOD0 triangles (sum) | 17,361 |
| LOD1 GLBs / triangles | 19 / 5,450 |
| Largest LOD0 module | 1,212 tris (`ruin_wall_corner_b`, limit 5,000) |
| Material slots per module | 1-3 (max 3; shared 9-material palette) |
| Collider hints per module | 0-3 (max allowed 4) |
| GLB files on disk | 59 (40 LOD0 + 19 LOD1), 2.77 MB total |
| Textures | 27 JPGs, 1K (1024x1024), 12.04 MB total (9 albedo + 9 normal + 9 ORM) |
| Budget violations | 0 (all standards limits pass; validator exits 0) |
| Transparency / alpha cards | 0 (wire is pure geometry; no alpha overdraw) |

## 1. Asset Inventory

Dimensions are Godot-axis bounding boxes: **width X x height Y x depth Z (m)**.
Tri counts are read back from the exported GLB. Budget column is `tris / limit`.
`LOD1` is the triangle count of `glb/<id>_lod1.glb` (`-` = no LOD1 emitted).
`Col` is the number of collider primitives in the manifest hint.

| Module id | Category | Tris / budget | Dimensions X x Y x Z | Materials (slots) | LOD1 | Col |
|---|---|---|---:|---|---:|---:|
| `revet_timber_4m` | revetment | 256 / 400 | 3.96 x 1.81 x 0.34 | timber (1) | - | 1 |
| `revet_timber_6m_sag` | revetment | 316 / 400 | 5.96 x 1.80 x 0.51 | timber (1) | - | 1 |
| `revet_corrugated_4m` | revetment | 326 / 400 | 4.05 x 1.88 x 0.30 | timber, corrugated_iron (2) | - | 1 |
| `revet_corrugated_broken_4m` | revetment | 344 / 400 | 4.00 x 1.83 x 0.84 | timber, corrugated_iron (2) | 172 | 1 |
| `revet_hurdle_4m` | revetment | 354 / 400 | 4.00 x 1.80 x 0.46 | timber, bark (2) | 176 | 1 |
| `sandbag_single_a` | sandbags | 60 / 180 | 0.62 x 0.20 x 0.36 | burlap (1) | - | 1 |
| `sandbag_cluster_parapet_a` | sandbags | 180 / 180 | 1.15 x 0.37 x 0.36 | burlap (1) | - | 1 |
| `sandbag_cluster_parapet_b` | sandbags | 180 / 180 | 1.16 x 0.40 x 0.42 | burlap (1) | - | 1 |
| `sandbag_cluster_low_a` | sandbags | 120 / 180 | 1.18 x 0.19 x 0.38 | burlap (1) | - | 1 |
| `sandbag_parapet_4m` | sandbags | 1,140 / 1,500 | 4.25 x 0.57 x 0.67 | burlap (1) | 569 | 1 |
| `sandbag_parados_3m` | sandbags | 660 / 1,500 | 3.07 x 0.55 x 0.65 | burlap (1) | 329 | 1 |
| `sandbag_pile_a` | sandbags | 600 / 1,500 | 2.14 x 0.56 x 1.12 | burlap (1) | 300 | 1 |
| `duckboard_2p4_a` | duckboards | 116 / 140 | 2.36 x 0.11 x 0.91 | timber (1) | - | 1 |
| `duckboard_2p4_b_broken` | duckboards | 116 / 140 | 2.36 x 0.13 x 0.91 | timber (1) | - | 1 |
| `duckboard_2p4_c_sunk` | duckboards | 116 / 140 | 2.37 x 0.20 x 0.92 | timber (1) | - | 1 |
| `duckboard_stack_a` | duckboards | 380 / 1,500 | 2.48 x 0.49 x 1.03 | timber (1) | 190 | 1 |
| `firestep_boards_3m` | trench_fixtures | 200 / 1,500 | 3.00 x 0.45 x 0.60 | timber (1) | - | 1 |
| `trench_ladder_2p4m` | trench_fixtures | 248 / 1,500 | 0.52 x 2.47 x 0.09 | timber (1) | - | 1 |
| `dugout_entrance_a` | trench_fixtures | 528 / 1,500 | 2.59 x 2.37 x 2.19 | burlap, timber, corrugated_iron (3) | 263 | 3 |
| `wire_picket_screw` | wire | 98 / 1,500 | 0.12 x 1.33 x 0.13 | steel (1) | - | 1 |
| `wire_belt_straight_4m` | wire | 812 / 1,500 | 3.75 x 1.33 x 0.68 | steel (1) | - | 1 |
| `wire_belt_concertina_4m` | wire | 1,208 / 1,500 | 3.79 x 1.33 x 0.84 | steel (1) | - | 1 |
| `wire_belt_broken_4m` | wire | 790 / 1,500 | 3.78 x 1.34 x 0.88 | steel (1) | - | 1 |
| `crater_rim_debris_a` | crater_debris | 716 / 1,500 | 3.41 x 0.63 x 3.42 | timber, mud, steel (3) | 358 | 0 |
| `crater_rim_debris_b` | crater_debris | 350 / 1,500 | 3.37 x 0.48 x 3.15 | burlap, steel, corrugated_iron (3) | 175 | 0 |
| `crater_rim_rubble_a` | crater_debris | 502 / 1,500 | 3.75 x 0.32 x 3.85 | brick, plaster, timber (3) | 250 | 0 |
| `tree_stump_a` | trees | 229 / 5,000 | 1.58 x 1.01 x 1.53 | bark, timber (2) | - | 1 |
| `tree_trunk_shattered_a` | trees | 444 / 5,000 | 1.72 x 3.70 x 1.65 | bark, timber (2) | 219 | 2 |
| `tree_trunk_leaning_b` | trees | 316 / 5,000 | 1.61 x 2.90 x 1.57 | bark, timber (2) | - | 1 |
| `tree_log_fallen_a` | trees | 292 / 5,000 | 4.84 x 1.03 x 0.81 | bark, timber (2) | - | 1 |
| `tree_branches_a` | trees | 426 / 1,500 | 2.88 x 0.50 x 2.98 | bark (1) | 212 | 0 |
| `ruin_wall_brick_a` | ruins | 1,176 / 5,000 | 3.03 x 2.29 x 0.79 | brick, plaster (2) | 588 | 1 |
| `ruin_wall_corner_b` | ruins | 1,212 / 5,000 | 2.37 x 2.37 x 1.82 | brick, plaster (2) | 606 | 2 |
| `ruin_wall_low_c` | ruins | 444 / 5,000 | 2.41 x 1.24 x 0.81 | brick, plaster (2) | 222 | 1 |
| `ruin_rubble_pile_a` | ruins | 532 / 1,500 | 2.76 x 0.64 x 1.63 | brick, plaster, timber (3) | 264 | 1 |
| `crate_ammo_a` | supplies | 362 / 1,500 | 0.81 x 0.34 x 0.38 | timber, burlap, steel (3) | 181 | 1 |
| `crate_grenade_b` | supplies | 412 / 1,500 | 0.99 x 0.36 x 0.46 | timber, burlap, steel (3) | 204 | 1 |
| `barrel_a` | supplies | 278 / 1,500 | 0.66 x 0.93 x 0.66 | timber, steel (2) | - | 1 |
| `petrol_can_a` | supplies | 172 / 1,500 | 0.32 x 0.47 x 0.18 | steel (1) | - | 1 |
| `pillbox_embrasure_a` | fortification | 350 / 1,500 | 2.84 x 2.09 x 1.49 | concrete, steel (2) | 172 | 1 |

Notes:

- **Budgets** come from `docs/design/ww1_standards.json`
  (`terrain.trench_kit`): repeated module <=1,500 tris, sandbag cluster <=180,
  duckboard <=140, revetment panel <=400, unique ruin piece <=5,000, <=4
  colliders per module. Sandbag clusters sit at 180/180 tris after adding a
  4-tri stitched top seam per bag; the torn-bag cluster omits the seam on the
  torn bag to stay at 180.
- **Collider hints** are conservative box/cylinder primitives in Godot Y-up
  module-local coordinates (`size`/`radius`/`height`/`center`, optional
  `note`). They are gameplay hints, not exported physics shapes; crater debris
  and branch tangles are decorative (`colliders: []`) because rim/depression
  collision is owned by the terrain heightfield. The dugout uses flank + lintel
  boxes so the central doorway stays open.
- **LODs:** LOD0 is `glb/<id>.glb`; LOD1 (optional) is `glb/<id>_lod1.glb`
  generated by Blender Decimate collapse at ratio 0.5 for non-wire modules
  >= 340 LOD0 tris (19 of 40). Wire omits LOD1 (thin tube decimation degrades
  badly) and small modules (duckboards, sandbag clusters, picket, barrel,
  petrol can, fire-step, ladder, low stump/leaning trunk/log) omit LOD1 because
  LOD0 is already at or below far-instance budgets. No LOD2 is emitted; the
  LOD0 budgets are already below the far-chunk target and final LOD2/impostor
  policy belongs to the chunk/streaming build. `crater_rim_debris_a` and
  `crater_rim_debris_b` LOD1 share the same material count as LOD0.
- `duckboard_*` physical deck is 2.40 m x 0.90 m; the bounding box is 2.36 m
  long because the end slats sit slightly inboard of the runner ends.
- `revet_*` panels include posts, battens and braces in the bounding box, so
  depth Z exceeds the nominal wall thickness (0.30-0.51 m typical; broken and
  peeling variants reach 0.84 m; sandbag parapet with a perpendicular header
  bag reaches 0.67 m).
- **Wire method:** pure 3-sided tube geometry (helix coils 8 segments/turn,
  strands, crossed barb fins, 5-sided pickets with wire eyes). No alpha cards
  or transparent materials, so there is zero alpha-overdraw cost and no
  mipmap thin-line sparkle; the trade-off is a wire diameter of ~3 cm and
  loop density capped by the 1,500-tri budget (`wire_belt_concertina_4m` at
  1,208 tris is the densest belt). At very close range the coils read slightly
  spring-like and barbs are sparse; see gaps.

### Shared material palette (9 materials)

All modules bind to one shared palette; GLBs store material **names only** (no
embedded images) so merged chunks/MultiMeshes can share materials and textures.

| Material | Use | Source (Poly Haven, CC0-1.0) | Authors | Tile (m) | Side |
|---|---|---|---|---:|---|
| `timber` | posts, boards, duckboards, crates, ladders, lids | `weathered_brown_planks` | Dimitrios Savva, Rico Cilliers | 1.0 | single |
| `corrugated_iron` | revetment/awning sheets, scrap | `worn_corrugated_iron` | Jenelle van Heerden, Dimitrios Savva | 1.5 | double |
| `burlap` | sandbags, canvas flap, rope handles, straps | `hessian_380` | colormass, Rico Cilliers | 0.45 | single |
| `mud` | wet ground, crater clods, earth | `brown_mud_02` | Rob Tuytel | 2.0 | single |
| `brick` | ruin walls, rubble, tumbled bricks | `brick_wall_02` | Dimitrios Savva | 1.2 | single |
| `plaster` | ruin plaster skin, mortar/plaster lumps | `worn_cracked_plaster` | Amal Kumar | 1.1 | single |
| `steel` | wire, pickets, helmet, canteen, bands, tools, rebar, cans | `rusty_metal_02` | Rob Tuytel | 0.5 | single |
| `bark` | shattered trunks/logs/stumps, woven hurdle rods | `bark_brown_02` | Rob Tuytel | 0.8 | single |
| `concrete` | pillbox embrasure, rubble | `concrete_wall_005` | Dario Barresi, Dimitrios Savva | 1.5 | single |

Texture maps per material (1K JPG, 1024x1024): `<mat>_albedo.jpg` (sRGB,
colour-graded: desaturation, contrast/gain, tileable procedural grime/damp
mottling), `<mat>_normal.jpg` (OpenGL +Y tangent-space, copied unmodified from
the CC0 source), `<mat>_orm.jpg` (R=AO, G=Roughness with wet/damp patch
adjustment, B=Metallic). Exact grading constants, source URLs, authors, raw
source SHA-256 and output SHA-256 are recorded in `manifest.json` and
`PROVENANCE.md`. Raw source downloads stay outside the repo in the local cache
(`C:\Users\Andrew\AppData\Local\Temp\opencode\ww1_kit_src`).

## 2. Conventions

- **Units:** metres, 1 glTF/Godot unit = 1 m.
- **Blender authoring axes:** `+X` right/length, `+Y` back (away from the
  viewer), `+Z` up. Module fronts face **-Y** in Blender.
- **Exported axes (glTF / Godot):** Y-up. `+X` right/length, `+Y` up, `+Z`
  front (Blender -Y). A module's decorated front faces **+Z** in Godot.
- **Origin:** bottom centre of the footprint at ground level (`y=0` Godot,
  `z=0` Blender), with these deliberate exceptions: `tree_log_fallen_a` and
  `tree_branches_a` are ground-based along their footprint; `crater_rim_*`
  rings are centred on the crater origin with their inner radius (~1.3-1.6 m)
  kept clear for the terrain-owned depression; `revet_*` panels span
  `x = -L/2..+L/2` at `z=0` with front `+Z`.
- **Bay placement used by the probe:** front/parapet-side revetments are
  rotated 180 deg so their decorated face looks into the trench; rear/parados
  revetments face +Z; fire-step modules sit rotated 180 deg against the
  parapet wall; wire belts run along X with the coil axis on X.
- **UVs:** `UV1` is in material tile units (1.0 = one repeat); divide physical
  size by the material `tile_m` above. Timber boards use a plank-band UV
  scheme: `U` runs along the board length and `V` stays inside one source
  plank band (random band per board) so a single board carries continuous
  grain without fake plank seams. Corrugated sheets map geometry wave cycles
  1:1 to the source texture's 12 ridges per UV unit. Ruin wall teeth share one
  wall UV offset so brick courses line up across stepped blocks; loose bricks
  map to a single cell of the 8x15 brick grid. Per-board / per-part UV offsets
  break visible repetition.
- **Vertex colours (`COLOR_0`):** linear float RGB stored per corner and
  multiplied into albedo (enable `vertex_color_use_as_albedo`; the Godot probe
  does). They bake: procedural AO/gradient and per-part tint variation, damp
  darkening in the lower zone, and mud staining toward each module's base
  (`mud_z`/`mud_depth` per module, plus a stronger mud multiplier for
  sandbags and duckboards). Combined with the ORM roughness/metal channels and
  normal map, these replace per-module texture sets.
- **Texture binding:** bind `materials[name].outputs.*` from `manifest.json`
  by material name. `corrugated_iron` is double-sided (`double_sided: true`);
  all other materials are single-sided. Recommended runtime import is VRAM
  compressed with mipmaps (the lab probe loads loose JPGs at runtime for
  convenience and does not claim final VRAM compression).
- **LOD naming:** `glb/<id>.glb` = LOD0; `glb/<id>_lod1.glb` = LOD1.

## 3. Provenance and Licensing

- **Geometry, UVs, vertex colours, collider hints, manifest:** original
  in-repo work generated procedurally by `tools/ww1_art/build_trench_kit.py`
  (Blender 4.2.9 LTS as an offline authoring/export tool; GPL tool only, not
  a runtime dependency). No third-party 3D models, scans or stock art.
- **Textures:** nine Poly Haven 1K JPG source sets, all **CC0-1.0**
  (https://polyhaven.com/license): `weathered_brown_planks`,
  `worn_corrugated_iron`, `hessian_380`, `brown_mud_02`, `brick_wall_02`,
  `worn_cracked_plaster`, `rusty_metal_02`, `bark_brown_02`,
  `concrete_wall_005`. Authors and source URLs are listed in the table above
  and per-file in `PROVENANCE.md` / `manifest.json`; source downloads are
  cached outside the repo and referenced with URL + SHA-256. Graded outputs
  remain CC0-1.0. No attribution is required; authors are credited anyway.
- **Disallowed sources:** none used (no BBC RemArc, Sonniss, unverified
  Internet Archive, CC-BY, paid or cloud assets; no new runtime dependencies).
- **Generated date / versions:** manifest `generated` date, Blender 4.2.9 LTS,
  Godot 4.8 stable. Rebuilds are deterministic (per-module PRNG seeded with
  `crc32(module_id)`; texture grading seeded per material; raw texture cache
  pinned by SHA-256 in the manifest).

## 4. Look-Dev Probe and Screenshots

Temporary Godot 4.8 Forward+ project: `lookdev/trench_kit_lab/`
(`project.godot`, `render_kit.gd`). It loads manifest, textures and GLBs at
runtime via `GLTFDocument`/`Image.load_from_file` (so no `.import`/`.uid`/
`.godot` files are created inside the committed asset folder), builds an
overcast sky + soft low sun + shadowless fill + depth/height fog + subtle
volumetric fog + ACES tonemap (SSAO/SSR/SDFGI off per standards), renders
with a 2048 2-split 48 m sun shadow, and quits after saving PNGs. The
30 m bay uses a **probe-only** 0.5 m heightfield ground mesh (trench trough
with a 1.55 m deep floor, three shallow crater bowls, fire-step shelf via
kit modules) — this terrain cut is generated in GDScript for the probe and is
not a committed asset; the terrain stream owns the real heightfield/water.
The contact sheets use a flat wet-mud plane.

All screenshots are outside the repo under
`C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\kit\shots\`
(20 PNGs; each view was captured at 1600x900 and 1920x1080):

- **Contact sheets**
  - `sheet_revetments_1600x900.png`, `sheet_revetments_1920x1080.png`
  - `sheet_sandbags_1600x900.png`, `sheet_sandbags_1920x1080.png`
  - `sheet_duckboards_fixtures_1600x900.png`, `sheet_duckboards_fixtures_1920x1080.png`
  - `sheet_wire_supplies_1600x900.png`, `sheet_wire_supplies_1920x1080.png`
  - `sheet_crater_debris_1600x900.png`, `sheet_crater_debris_1920x1080.png`
  - `sheet_trees_1600x900.png`, `sheet_trees_1920x1080.png`
  - `sheet_ruins_1600x900.png`, `sheet_ruins_1920x1080.png`
- **30 m assembled bay**
  - `bay_30m_inside_trench_1600x900.png`, `bay_30m_inside_trench_1920x1080.png`
    (eye-level down the trench: revetments, duckboards, fire-step, sandbags,
    wire pickets, dugout end-stop)
  - `bay_30m_nml_low_1600x900.png`, `bay_30m_nml_low_1920x1080.png`
    (No Man's Land low view: wire coils/strands, crater debris, helmet,
    shattered orchard, parapet)
  - `bay_30m_nml_threequarter_1600x900.png`, `bay_30m_nml_threequarter_1920x1080.png`
    (elevated No Man's Land 3/4 showing the 30 m line, two wire belts,
    craters, trees, ruins at both ends)

Probe run log (outside repo):
`C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\kit\probe_run.log`
(exit 0, `PROBE_DONE`, no script errors, no leaked RID warnings); build log:
`...\lookdev-shots\kit\build.log`. The probe is a visual look-dev render
only: it does not measure GPU frame time, draw calls or VRAM and is not a
performance gate.

## 5. Visual Self-Critique (honest)

Observed on the 1920x1080 captures after iterating (palette/grading, sandbag
shape/seams, wire density/barbs, crater/debris placement, tree crowns, contact
sheet framing):

**Works / reads as intended**

- The assembled 30 m bay reads immediately as a WW1 Western Front trench:
  corrugated-iron and timber revetment walls, duckboard walkway, fire-step,
  sandbag parapet/parados, barbed-wire belts, shell-crater lips, shattered
  orchard trunks, ruined brick farm walls and a dugout end-stop all read at
  1080p inside the trench and from No Man's Land.
- Timber revetment panels (256-316 tris) read as genuine weathered board
  walls: horizontal lapped boards, posts breaking the top line, waling
  batten, stakes, sagging/missing top boards on the 6 m variant.
- Corrugated-iron panels read well: geometry corrugation catches shading,
  lapped sheets, leaning brace, torn corner and peeled sheet variant.
- Duckboards (116 tris) read as wet slatted timber walkways with visible gaps
  and broken/sunk variants; the stack, ladder, fire-step, crates, barrel and
  period petrol can read cleanly as period props.
- Ruin walls (444-1,212 tris) are the strongest unique pieces: course-aligned
  brick teeth, loose protruding bricks, stepped broken silhouette and ragged
  plaster skin with exposed brick read as ruined Somme farm masonry; the
  L-shaped corner with broken window opening works at bay scale.
- Shattered orchard trees read as snapped, splintered trunks/logs with pale
  exposed timber on the break and root flares; the fallen log and stumps
  ground the crater field.
- Wire is readable without alpha cards; barbs on strands and denser coils
  (9 turns straight, 7.5/6.5 double coil) read as wire belts from gameplay
  distance, with a clear broken-belt gap.
- Vertex-colour mud/damp gradients plus ORM wetness blend pieces into the
  mud plane; the pieces do not look like flat-coloured primitives.

**Weaknesses / what does not yet fully convince**

- **Sandbags are still the weakest repeated module.** At bay distance the
  stacks read as slightly soft rounded loaves/pillows rather than crisp
  stitched hessian bags. Per-bag hard limits (180 tris per 3-bag cluster)
  forced a 6-sided x 5-station loft; the added top seam, twisted ends, header
  bags, mud/vertex variation and weave normal map help a lot, but creases,
  stitched flap ends, torn mouths and bag-to-bag compression are still
  under-articulated. In the 1920 sheet the small cluster pieces also look
  visually quiet/samey because of limited value separation.
- **Wire coils read slightly spring-like at very close range.** Coil pitch is
  ~0.4 m at the tri cap (8 segments/turn); barbs are 2-tri fins and sparse.
  It works at 3-25 m and in the bay, but inside ~2 m a hero barbed-wire
  close-up would need a denser/near-only representation or an autorouter.
- **Shattered tree crowns are stylised.** Splinter spikes are low-poly cones
  and read a bit like spikes/antlers up close; bark colour is good, branch
  stubs are simple tubes without bark collar geometry. Fine for NML dressing,
  not hero close-ups.
- **Crater rim debris and rubble are sparse when isolated.** On the bay bowls
  they ground the craters, but a debris ring alone on a flat sheet is quiet;
  mud clods/sandbag scraps are simple shapes. The probe's crater bowls are
  shallow 0.5 m-grid dimples (probe-only), so the bay under-sells real
  terrain depressions.
- **Pillbox embrasure is plain.** The silhouette, splay and rebar read, but
  the concrete surface is uniform apart from texture and coarse vertex
  colour; it lacks formwork damage, deeper spalls and weathering bands. It is
  optional scope, acceptable as a placeholder for a stronger Gate 4 piece.
- **Interior trench light is flat/dark in the middle distance** because the
  probe has no SSAO/GI (per standards) and relies on vertex colour + ambient;
  walls read well in the foreground but the floor centre is dark. This will
  improve with the terrain material/water strips and vertex AO baking in the
  chunk pipeline.
- **Probe ground/sky are a lab environment:** flat infinite-plane horizon
  with simple fog and a procedural overcast sky (no HDRI, no real terrain
  splat/strata, no puddles/water, no dense scatter). Horizon blending is
  acceptable but not final art; crater debris placement and camera framing
  are hand-tuned for the lab only.
- **LOD1 has not been art-reviewed in-engine.** LOD1s are Blender decimate
  outputs and the validator only checks tri counts/material subset/attributes.
  They are not used in the probe captures.
- **No collision shapes exported:** manifest collider hints are boxes/
  cylinders for the gameplay/chunk builder, not tested physics shapes.

## 6. Gaps Against Gate 1 (what is still needed)

This stream delivers the modular trench kit only. Gate 1 still requires (other
streams): British/German 1916 character silhouettes, SMLE/Gewehr 98 + Mills
grenade hero assets and rigged FP arms, compiled terrain material stack
(opaque baked splat, water strips, HDRI overcast lighting), Rifle Feel Lab
(Gate 2/3), chunk merging/MultiMesh instancing with <=4 surfaces per chunk
and LOD/visibility ranges, compressed texture import (BC7/BC5) and VRAM
measurement, reproducible perf probe station sweep at 1080p High, blind
reviewer sign-off, and integration of this kit into a real mission scene
(replacing the probe-only terrain cut and hand placement).

### Concrete improvements before Gate 1 sign-off

1. **Sandbags:** author a 3-6 variant bag set with a slightly higher
   per-bag budget for hero wall runs (crease loops along the stitched end
   flaps, tied-ear corners, torn mouth with exposed fill, compressed bottom
   face) and rebuild clusters to preserve the <=180-tri variant budget; add
   stronger value separation (sun-bleached top faces vs dark wet crevices)
   and a second hessian scale/variant. Re-evaluate the parapet silhouette in
   the actual trench bay under final lighting.
2. **Wire:** near-field hero belt or denser coil variant (barbed-wire
   auto-router / close-range-only mesh) and slightly thicker/tighter coil
   geometry; keep pure geometry to avoid alpha overdraw.
3. **Trees:** add 2-3 more split-trunk variants, irregular bark collars at
   branch stubs, more splinter shards and a broken limb stub variant; check
   silhouettes at 40 m in the final NML.
4. **Debris/rubble:** add 1-2 denser rim variants (mixed brick, plaster,
   earth, timber, wire scraps), mud-caked half-buried bags, and crater-lip
   scorched/dark vertex treatment; evaluate with real crater geometry.
5. **Pillbox:** add spalled concrete faces, formwork board marks, moss/damp
   streaks and a second concrete material or baked weathering pass; add a
   timber MG emplacement variant for the German line.
6. **Lighting/terrain integration:** validate the kit on the terrain stream's
   compiled 0.5 m heightfield with wet-mud/water strips, real HDRI overcast
   sky and 2048 2-split shadows; re-tune vertex-colour mud/damp levels once
   SSAO-free contact shadowing is final.
7. **Pipeline/QA:** import-time VRAM compression check, structural tests for
   budget regressions (run `validate_trench_kit.py` in CI), in-engine LOD1
   review, chunk/MultiMesh surface-count proof (<=4 surfaces per merged
   chunk), and draw-call/perf measurement in the perf probe.

## 7. Regeneration

From the repo root (PowerShell; adjust tool paths if needed):

```powershell
# 1) Full rebuild: fetch/grade CC0 textures (cached outside repo) + build all 40 modules + manifest + PROVENANCE.md
& "C:\Users\Andrew\.cache\janus-tools\blender-4.2.9-windows-x64\blender.exe" --background --factory-startup `
  --python tools\ww1_art\build_trench_kit.py -- --refresh-textures

# Geometry-only rebuild from already graded textures (faster, deterministic)
& "C:\Users\Andrew\.cache\janus-tools\blender-4.2.9-windows-x64\blender.exe" --background --factory-startup `
  --python tools\ww1_art\build_trench_kit.py -- --skip-textures

# 2) Validate manifest, GLBs, bounds, budgets, texture hashes and provenance (stdlib Python, CI-safe)
python tools\ww1_art\validate_trench_kit.py

# 3) Render look-dev screenshots outside the repo (1600x900 + 1920x1080)
& "C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe" --path lookdev\trench_kit_lab -s "res://render_kit.gd" -- `
  --asset-root="D:/Users/Andrew/Documents/Janus/.worktrees/lookdev-kit/game/assets/ww1/trench_kit" `
  --shots-dir="C:/Users/Andrew/AppData/Local/Temp/opencode/lookdev-shots/kit/shots"
```

Useful options after `--` on the Blender script: `--only module_a,module_b
--no-manifest` (partial geometry iteration without rewriting the manifest),
`--only-textures` (texture grading only), `--out <dir>`. On the Godot probe:
`--scenes=sheet_sandbags,bay_30m_inside_trench` (comma list of sheet scene keys
or bay shot names to limit captures). Raw CC0 texture cache:
`C:\Users\Andrew\AppData\Local\Temp\opencode\ww1_kit_src` (network is only
needed if the cache is empty; source hashes are pinned in `manifest.json`).
No new runtime dependencies, paid services or cloud storage were introduced.
