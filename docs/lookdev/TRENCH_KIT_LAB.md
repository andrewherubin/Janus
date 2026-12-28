# WW1 Trench Kit - Gate 1 Look-Dev Lab

**Status:** Gate 1 look-dev kit **polish pass** (2026-12-27), branch `lookdev/kit-polish`
based on `lookdev/integrated-bay` `784a870`. This is still a **look-dev kit
stream**, not a Gate 1 pass claim: characters, hero weapons, terrain material
stack, final lighting calibration, performance sign-off and blind review belong
to the other Gate 1 streams. No WW2 runtime/content, tests, `project.godot` or
standards budgets were modified.

**Asset root:** `game/assets/ww1/trench_kit/`
**Generator:** `tools/ww1_art/build_trench_kit.py` + `tools/ww1_art/kit_textures.py`
**Validator:** `tools/ww1_art/validate_trench_kit.py` (std-lib only)
**Authoritative inventory:** `game/assets/ww1/trench_kit/manifest.json`
**Provenance:** `game/assets/ww1/trench_kit/PROVENANCE.md`
**Look-dev probe (not shipped):** `lookdev/trench_kit_lab/` (Godot 4.8 Forward+)

Measured totals (from GLB read-back, verified by the validator):

| Metric | Value |
|---|---:|
| Modules (LOD0) | 42 |
| LOD0 triangles (sum) | 24,143 |
| LOD1 GLBs / triangles | 26 / 9,246 |
| Largest LOD0 module | 1,492 tris (`ruin_wall_brick_a`, limit 5,000) |
| Material slots per module | 1-3 (max 3; shared 9-material palette) |
| Collider hints per module | 0-3 (max allowed 4) |
| GLB files on disk | 68 (42 LOD0 + 26 LOD1), 3.12 MB total |
| Textures | 27 JPGs, 1K (1024x1024), 9.63 MB total (9 albedo + 9 normal + 9 ORM) |
| Budget violations | 0 (all standards limits pass; validator exits 0) |
| Transparency / alpha cards | 0 (wire is pure geometry; no alpha overdraw) |

**Budgets unchanged:** `docs/design/ww1_standards.json` (`terrain.trench_kit`)
still requires module 1,500 / sandbag cluster 180 / duckboard 140 / revetment
panel 400 / unique ruin piece 5,000 tris, <=4 colliders and <=3 material slots.
No budget was increased for this pass. The polish uses more of the existing
headroom (e.g. 4 m sandbag parapet 1,432/1,500; revetments 380-398/400;
duckboards 136-140/140; ruins 664-1,492/5,000) plus albedo/normal/ORM detail.

## 1. Asset Inventory

Dimensions are Godot-axis bounding boxes: **width X x height Y x depth Z (m)**.
Tri counts are read back from the exported GLB. Budget column is `tris / limit`.
`LOD1` is the triangle count of `glb/<id>_lod1.glb` (`-` = no LOD1 emitted).
`Col` is the number of collider primitives in the manifest hint.

| Module id | Category | Tris / budget | Dimensions X x Y x Z | Materials (slots) | LOD1 | Col |
|---|---|---|---|---:|---|---:|---:|
| `revet_timber_4m` | revetment | 396 / 400 | 3.95 x 1.82 x 0.45 | timber, burlap (2) | 198 | 1 |
| `revet_timber_6m_sag` | revetment | 392 / 400 | 5.95 x 1.77 x 0.72 | timber, burlap (2) | 196 | 1 |
| `revet_corrugated_4m` | revetment | 380 / 400 | 4.06 x 1.89 x 0.49 | timber, corrugated_iron, burlap (3) | 190 | 1 |
| `revet_corrugated_broken_4m` | revetment | 398 / 400 | 4.00 x 1.83 x 0.96 | timber, corrugated_iron, burlap (3) | 199 | 1 |
| `revet_hurdle_4m` | revetment | 386 / 400 | 4.04 x 1.77 x 0.71 | timber, bark, burlap (3) | 184 | 1 |
| `sandbag_single_a` | sandbags | 84 / 180 | 0.71 x 0.21 x 0.36 | burlap (1) | - | 1 |
| `sandbag_cluster_parapet_a` | sandbags | 180 / 180 | 1.24 x 0.34 x 0.33 | burlap (1) | - | 1 |
| `sandbag_cluster_parapet_b` | sandbags | 180 / 180 | 1.23 x 0.33 x 0.36 | burlap (1) | - | 1 |
| `sandbag_cluster_low_a` | sandbags | 152 / 180 | 1.25 x 0.21 x 0.40 | burlap (1) | - | 1 |
| `sandbag_parapet_4m` | sandbags | 1432 / 1500 | 4.36 x 0.57 x 0.81 | burlap (1) | 715 | 1 |
| `sandbag_parados_3m` | sandbags | 860 / 1500 | 3.14 x 0.54 x 0.64 | burlap (1) | 429 | 1 |
| `sandbag_pile_a` | sandbags | 768 / 1500 | 2.12 x 0.56 x 1.14 | burlap (1) | 383 | 1 |
| `duckboard_2p4_a` | duckboards | 136 / 140 | 2.36 x 0.11 x 0.91 | timber (1) | - | 1 |
| `duckboard_2p4_b_broken` | duckboards | 136 / 140 | 2.36 x 0.13 x 0.91 | timber (1) | - | 1 |
| `duckboard_2p4_c_sunk` | duckboards | 140 / 140 | 2.37 x 0.20 x 0.92 | timber (1) | - | 1 |
| `duckboard_stack_a` | duckboards | 380 / 1500 | 2.48 x 0.49 x 1.03 | timber (1) | 190 | 1 |
| `firestep_boards_3m` | trench_fixtures | 200 / 1500 | 3.00 x 0.45 x 0.60 | timber (1) | - | 1 |
| `trench_ladder_2p4m` | trench_fixtures | 248 / 1500 | 0.52 x 2.47 x 0.09 | timber (1) | - | 1 |
| `dugout_entrance_a` | trench_fixtures | 1020 / 1500 | 2.65 x 2.47 x 2.19 | timber, burlap, corrugated_iron (3) | 509 | 3 |
| `wire_picket_screw` | wire | 161 / 1500 | 0.15 x 1.33 x 0.15 | steel (1) | - | 1 |
| `wire_belt_straight_4m` | wire | 970 / 1500 | 3.87 x 1.33 x 0.72 | steel (1) | - | 1 |
| `wire_belt_concertina_4m` | wire | 1404 / 1500 | 3.83 x 1.33 x 0.90 | steel (1) | - | 1 |
| `wire_belt_broken_4m` | wire | 892 / 1500 | 3.87 x 1.34 x 0.95 | steel (1) | - | 1 |
| `crater_rim_debris_a` | crater_debris | 1038 / 1500 | 4.01 x 0.57 x 3.86 | timber, mud, steel (3) | 518 | 0 |
| `crater_rim_debris_b` | crater_debris | 660 / 1500 | 3.62 x 0.47 x 3.29 | burlap, steel, corrugated_iron (3) | 330 | 0 |
| `crater_rim_rubble_a` | crater_debris | 912 / 1500 | 3.73 x 0.41 x 3.26 | brick, plaster, timber (3) | 456 | 0 |
| `debris_scatter_a` | crater_debris | 230 / 1500 | 1.50 x 0.21 x 1.18 | mud, timber, steel (3) | - | 0 |
| `debris_scatter_b` | crater_debris | 248 / 1500 | 1.50 x 0.20 x 1.22 | brick, plaster, timber (3) | - | 0 |
| `tree_stump_a` | trees | 362 / 5000 | 1.34 x 1.26 x 1.32 | bark, timber (2) | 181 | 1 |
| `tree_trunk_shattered_a` | trees | 774 / 5000 | 1.49 x 3.92 x 1.23 | bark, timber (2) | 378 | 2 |
| `tree_trunk_leaning_b` | trees | 574 / 5000 | 1.69 x 3.14 x 1.35 | bark, timber (2) | 281 | 1 |
| `tree_log_fallen_a` | trees | 546 / 5000 | 5.30 x 1.08 x 0.80 | bark, timber (2) | 263 | 1 |
| `tree_branches_a` | trees | 640 / 1500 | 2.44 x 0.54 x 3.53 | bark, timber (2) | 312 | 0 |
| `ruin_wall_brick_a` | ruins | 1492 / 5000 | 3.08 x 2.41 x 0.98 | brick, timber, plaster (3) | 745 | 1 |
| `ruin_wall_corner_b` | ruins | 1470 / 5000 | 2.72 x 2.41 x 1.85 | brick, timber, plaster (3) | 733 | 2 |
| `ruin_wall_low_c` | ruins | 664 / 5000 | 2.45 x 1.23 x 0.86 | brick, plaster, timber (3) | 330 | 1 |
| `ruin_rubble_pile_a` | ruins | 1260 / 1500 | 2.90 x 0.75 x 1.73 | brick, plaster, timber (3) | 630 | 1 |
| `crate_ammo_a` | supplies | 504 / 1500 | 0.81 x 0.36 x 0.39 | timber, burlap, steel (3) | 250 | 1 |
| `crate_grenade_b` | supplies | 554 / 1500 | 0.99 x 0.38 x 0.47 | timber, burlap, steel (3) | 275 | 1 |
| `barrel_a` | supplies | 398 / 1500 | 0.66 x 0.94 x 0.66 | timber, steel (2) | 199 | 1 |
| `petrol_can_a` | supplies | 172 / 1500 | 0.32 x 0.47 x 0.18 | steel (1) | - | 1 |
| `pillbox_embrasure_a` | fortification | 350 / 1500 | 2.84 x 2.09 x 1.49 | concrete, steel (2) | 172 | 1 |

Notes:

- **Sandbags:** 8-sided superellipse lofts (p=0.70) with 4 stations (clusters/
  bottom courses) or 5 stations (hero/parapet/parados/pile), asymmetric pinched
  tied end rings with ear peaks, a raised seam ridge, flattened weighted base,
  lumpy fill noise, twist/sag asymmetry and baked vertex-colour crease/damp/soot
  shading. Clusters stay at exactly 180 tris (two 60-tri bags + one 60-tri torn
  bag using a cheap dark mouth quad + drooping flap + spill lip; low cluster
  152). Hero bags add a ribbed stitched seam ribbon (2-tri dashes). The 4 m
  parapet run now has 20 bags (adds a deflated foot bag) at 1,432 tris.
- **Wire method:** still pure 3-sided tube geometry, 1 `steel` material, no
  alpha cards / no transparency. Screw pickets now have auger blade fins,
  2-3 vertical wire-eye loops (ring planes containing the shaft) and a
  half-buried base clod; shafts are thinner (0.018 -> 0.012 m). Coils are
  irregular concertina (non-uniform pitch, radius/sag/tilt/warp/snag variation,
  ground-flattened loops, 10 segments/turn) with thinner 0.011-0.0125 m wire,
  four-triangle 3D barbs and a straightened/coil mixture per belt type.
- **Revetments:** all five panels are <=400 tris including a slumped sandbag
  footing (2-3 material slots). Timber panels use irregular board lengths/gaps,
  lapped boards, multi-segment Bezier-warped/sagging boards, nail heads, stakes
  and wedges. Corrugated panels use dented/buckled sheets with edge warp,
  torn cells, peeled sheet + scrap flap, nail/washer rows and low waling.
  Hurdle uses six uneven stakes and eight drooping over-under three-sided rods
  with snapped ends. All include sandbag contact footings.
- **Rubble/ruins:** the plaster skin now renders its outer surface (previously
  only the chipped cell rims were visible) and each cell is clipped against the
  wall silhouette and window opening, so plaster is ragged skin on solid wall
  with no floating slabs. Walls add jagged 13-18-step broken silhouettes,
  window openings, broken timber lintels/beams, dark missing-brick cavities,
  protruding bricks placed from the actual stepped top/profile and foot rubble.
  Rubble pile now includes a low collapsed mortar/earth base mound so no brick
  or lump floats.
- **Trees:** rebuilt as bark shell + vertical split furrow + charred vertex
  darkening near the break + jagged hollow-break rim + dark inner wall + pale
  timber splinter shards + collared broken branch stubs + lobe-flared roots and
  surface roots. Tri counts 362-774 (budget 5,000) replace the earlier
  stylised cone crowns.
- **Dugout entrance:** 1,020 tris: dark timber-lined interior (boarded side and
  back walls, floor, ceiling joists, shelf, dark backing), two canvas flaps
  (one drawn aside, one short right-jamb curtain), four sandbags weighting the
  front awning slope/ridge, frame, braces, threshold and flanking bags.
- **New scatter modules:** `debris_scatter_a` (230 tris, clods/timber/tins/scrap;
  materials mud/timber/steel) and `debris_scatter_b` (248 tris, bricks/plaster/
  timber) are small ~1.5 m half-buried scatter pieces for breaking repetition at
  trench feet, crater lips and ruin edges. They are in the manifest and kit
  probe sheets; the existing integrated-bay scene does not place them yet.
- **LODs:** LOD1 is Blender Decimate collapse at ratio 0.5 for non-wire modules
  >=340 LOD0 tris that still decimate validly (26 of 42). Wire omits LOD1 (thin
  tube decimation degrades badly); small modules omit LOD1 because LOD0 is
  already at or below far-instance budgets. Blender logs `mesh ..._lod1 is not
  valid` warnings on several complex multi-island modules (trees, ruins, dugout)
  though the exported LOD1s parse and pass validator tri/material/attribute
  checks; LOD1 has still not been art-reviewed in-engine.
- **Collider hints** remain conservative box/cylinder primitives in Godot Y-up
  module-local coordinates. `crater_rim_*`, `debris_scatter_*` and
  `tree_branches_a` are decorative (`colliders: []`). Collider boxes for
  sandbags, revetments, wire and trees were updated to the new footprints;
  colliders were not exhaustively re-verified in gameplay (there is no collision
  parity work on this look-dev branch).

### Shared material palette (9 materials)

All modules bind to one shared palette; GLBs store material **names only** (no
embedded images) so merged chunks/MultiMeshes can share materials and textures.
Each material has `albedo` (sRGB), `normal` (OpenGL +Y) and `orm`
(R=AO, G=Roughness, B=Metallic) 1K JPGs. Source assets are 9 Poly Haven CC0-1.0
sets (unchanged from the original kit); deterministic in-house procedural
detail passes are applied after the colour grade and recorded per material in
`manifest.json` (`detail_pass`, `grading`) and `PROVENANCE.md`.

| Material | Use | Source (Poly Haven, CC0-1.0) | Tile (m) | Side | Detail pass |
|---|---|---|---|---:|---|---|
| `timber` | posts, boards, duckboards, crates, ladders, lids | `weathered_brown_planks` | 1.0 | single | grain/damp streak albedo + grain normal detail |
| `corrugated_iron` | revetment/awning sheets, scrap | `worn_corrugated_iron` | 1.5 | double | rust streak/blotch albedo+ORM + ripple normal |
| `burlap` | sandbags, canvas flaps, rope handles, straps | `hessian_380` | 0.45 | single | 96-thread jute plain weave + slub/fibre/crease + sparse sewn repair stitch rows in albedo/normal/ORM |
| `mud` | wet ground, crater clods, earth | `brown_mud_02` | 2.0 | single | none (grade only) |
| `brick` | ruin walls, rubble, tumbled bricks | `brick_wall_02` | 1.2 | single | soot/salt streaks + mortar-edge shading albedo/ORM |
| `plaster` | ruin plaster skin, mortar/plaster lumps | `worn_cracked_plaster` | 1.1 | single | damp/silt streaks albedo/ORM + fine normal detail |
| `steel` | wire, pickets, helmet, canteen, bands, tools, rebar, cans | `rusty_metal_02` | 0.5 | single | muted rust streak albedo/ORM + fine normal; grey-brown grade, low metallic |
| `bark` | shattered trunks/logs/stumps, woven hurdle rods | `bark_brown_02` | 0.8 | single | ridge contrast albedo + AO |
| `concrete` | pillbox embrasure, rubble | `concrete_wall_005` | 1.5 | single | damp streak albedo/ORM |

Grading constants (desaturation, contrast, gain, grime/damp, roughness,
metal, AO), detail-pass names, raw source URLs/SHA-256 and output SHA-256 live
in `manifest.json` and `PROVENANCE.md`. Raw CC0 downloads remain outside the
repo in `C:\Users\Andrew\AppData\Local\Temp\opencode\ww1_kit_src`;
`sources_meta.json` in that cache now lets `fetch_sources()` reuse verified
cached metadata offline (the build no longer fails when the Poly Haven API is
unreachable). Mud, brick, bark and concrete normals are copied unmodified;
burlap, corrugated, steel, timber and plaster normals are CC0 source normals
plus the deterministic detail pass.

## 2. Conventions

- **Units:** metres, 1 glTF/Godot unit = 1 m.
- **Blender authoring axes:** `+X` right/length, `+Y` back (away from the
  viewer), `+Z` up. Module fronts face **-Y** in Blender.
- **Exported axes (glTF / Godot):** Y-up. `+X` right/length, `+Y` up, `+Z`
  front (Blender -Y). A module's decorated front faces **+Z** in Godot.
- **Origin:** bottom centre of the footprint at ground level, with the same
  deliberate exceptions as before (`tree_log_fallen_a`/`tree_branches_a`
  ground-based; `crater_rim_*` centred on the crater origin with inner space
  kept mostly clear for the terrain depression; `revet_*` span `x = -L/2..+L/2`
  at `z=0`).
- **UVs:** `UV1` in material tile units. Timber boards use the plank-band UV
  scheme; corrugated sheets map geometry wave cycles to the 12 ridges/UV tile;
  ruin brickwork shares wall offsets across stepped teeth and loose bricks map
  to one 8x15 brick cell. Per-part UV offsets break repetition.
- **Vertex colours (`COLOR_0`):** linear RGB stored per corner and multiplied
  into albedo. They bake procedural AO/gradient, per-part tint variation,
  damp/mud staining, sandbag crease/seam/soot shading, tree charring around
  breaks and dark missing-brick/plaster cavities. `color_mul` in `loft()` now
  supports per-vertex multipliers; `wavy_sheet()` supports dents, buckle, edge
  warp, twist and lean; `plank()` supports multi-segment Bezier bends
  (`bend_steps`).
- **Texture binding:** bind `materials[name].outputs.*` from `manifest.json` by
  material name. `corrugated_iron` is double-sided; all others are single-sided.
- **LOD naming:** `glb/<id>.glb` = LOD0; `glb/<id>_lod1.glb` = LOD1.

## 3. Provenance and Licensing

- **Geometry, UVs, vertex colours, collider hints, manifest:** original
  in-repo work generated procedurally by `tools/ww1_art/build_trench_kit.py`
  (Blender 4.2.9 LTS offline authoring/export only; not a runtime dependency).
  No third-party 3D models, scans or stock art.
- **Textures:** the same nine Poly Haven 1K JPG source sets, all **CC0-1.0**
  (https://polyhaven.com/license): `weathered_brown_planks`,
  `worn_corrugated_iron`, `hessian_380`, `brown_mud_02`, `brick_wall_02`,
  `worn_cracked_plaster`, `rusty_metal_02`, `bark_brown_02`,
  `concrete_wall_005`. No new external assets, CC-BY, paid/cloud assets or
  runtime dependencies were added. Authors/URLs/raw source SHA-256 and graded
  output SHA-256 are recorded per file in `PROVENANCE.md` / `manifest.json`.
  Graded and detail-enhanced outputs remain CC0-1.0 derivatives of the sources.
- **Disallowed sources:** none used (no BBC RemArc, Sonniss, unverified
  Internet Archive, CC-BY, paid or cloud assets; no new runtime dependencies).
- **Determinism:** per-module PRNG seeded with `crc32(module_id)`; texture
  grading/detail seeded per material (`1000 + 131 * material_index`). Rebuilds
  reproduce identical GLBs/textures given the pinned source cache.

## 4. Look-Dev Probe, Screenshots and Integrated Re-render

Temporary Godot 4.8 Forward+ probe: `lookdev/trench_kit_lab/project.godot`,
`render_kit.gd`. It loads manifest, textures and GLBs at runtime via
`GLTFDocument`/`Image.load_from_file` (no `.import`/`.uid`/`.godot` files are
committed), builds the overcast sky/soft sun/ACES/fog setup as before, renders
with 2048 2-split 48 m sun shadows and quits after saving PNGs. The probe is a
visual look-dev render only: it does not measure GPU frame time, draw calls or
VRAM and is not a performance gate.

All kit screenshots are outside the repo under
`C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\kit\polish\shots\`
(48 PNGs: each view captured at 1600x900 and 1920x1080):

- **Contact sheets (7):** `sheet_revetments_*`, `sheet_sandbags_*`,
  `sheet_duckboards_fixtures_*`, `sheet_wire_supplies_*`,
  `sheet_crater_debris_*` (now includes `debris_scatter_a/b`), `sheet_trees_*`,
  `sheet_ruins_*`.
- **30 m assembled bay (3):** `bay_30m_inside_trench_*`,
  `bay_30m_nml_low_*`, `bay_30m_nml_threequarter_*`.
- **Hero close-ups (14, new in this pass):**
  `closeup_sandbags_*`, `closeup_sandbag_clusters_*`,
  `closeup_wire_concertina_*`, `closeup_wire_picket_*`,
  `closeup_revetments_*`, `closeup_revet_broken_hurdle_*`, `closeup_dugout_*`,
  `closeup_ruin_walls_*`, `closeup_ruin_rubble_*`, `closeup_trees_*`,
  `closeup_tree_log_*`, `closeup_crater_debris_a_*`,
  `closeup_crater_debris_b_*`, `closeup_duckboard_supplies_*`.

Probe log: `...\lookdev-shots\kit\polish\probe_run.log`; build log:
`...\lookdev-shots\kit\polish\build_polish.log` (validator `PASS`, probe exit 0,
`PROBE_DONE`, no script errors).

**Integrated-bay re-render of the polished kit (all 8 stations, 1920x1080):**
`C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\integrated\polish_kit\1920x1080\`
(`inside_trench_bay`, `over_the_top`, `nml_combat`, `duo_closeup`,
`weapons_gear`, `first_person_trench`, `bay1_dugout`, `overview_bay` PNGs +
`render.log`). This is the existing `lookdev/integrated_bay` scene loading the
polished kit with its original 89 placements (so the two new scatter modules
are not placed there yet). The lab's local HDRI import was generated for the
render and all generated `.import`/`.uid`/`.godot` files were removed from the
worktree afterwards. Reported whole-lab draw calls 47-416 and primitives
247k-1.43M (previous kit report 44-390 / 243k-1.39M): slightly higher draw
calls from the extra material slots on revetted/supplied pieces, still well
inside the standards budgets for this static look-dev scene; no performance
sign-off is claimed.

## 5. Visual Self-Critique (honest)

**What this polish pass improved (inspected in the kit close-ups and integrated
bay stations)**

- **Sandbags** now read as heavy filled burlap sacks at 0.5-3 m and at 10 m:
  pinched tied ends/ears, slumped asymmetric bag shapes, flattened weighted
  bases, dark seam creases, ribbed stitched seam ribbons, woven jute albedo and
  normal relief, repair-stitch rows, torn mouth/flap/spill on torn variants, and
  stronger sun-bleached-top/wet-bottom value separation. In the integrated
  `inside_trench_bay` and `weapons_gear` stations they no longer read as smooth
  pillows/loaves.
- **Wire** is no longer a black/orange regular spring: it has grey-brown rusted
  steel values (fixing the near-black look under the bay's steel tint and
  removing the earlier bright copper cast), thinner strands, vertical wire-eye
  loops and auger-fin screw pickets with base mud, irregular sagging/snagged
  concertina with bunched pitch and flattened loops, visible 3D barbs, and
  clearly different straight/broken belts. It remains 1 material, pure geometry,
  0 alpha cards and within 1,500 tris.
- **Revetments:** timber panels now have irregular board lengths/gaps, lapped
  boards, a lapped repair board, sagging/warped multi-segment boards, waling
  battens, nail heads and slumped sandbag footings; corrugated sheets are
  dented, buckled and torn with rust streaks and nail rows; the hurdle weave
  droops and breaks. Close-up and `inside_trench_bay`/`first_person_trench`
  show more irregularity and contact with the ground.
- **Ruins** are much stronger: ragged plaster skin over exposed brick holes,
  jagged stepped silhouettes, window openings with timber lintels, dark missing-
  brick cavities, protruding/crooked bricks on top and faces, and a raised
  grounded rubble mound. They read as broken farm masonry rather than flat
  repeated brick panels.
- **Trees** now read as charred, split, hollow-broken orchard trunks with pale
  timber splinter shards, bark collars on broken stubs and root flares that hug
  the ground; no more regular cone-spike crowns. **Dugout** now shows a dark
  timber-lined interior behind canvas flaps with sandbags weighting the
  corrugated roof, so the doorway reads as an opening rather than a void.
- **Crater debris** pieces are half-buried below the origin plane and grouped
  in irregular clusters with a richer mix of mud/chalk clods, splintered
  timber, bricks/plaster chunks, helmets, tins, canteen, mess tin, corrugated
  scraps and wire curls; new scatter modules add cheap grounded dressing.
- **Small props:** duckboards have nail heads and mud clods; crates have metal
  corner protectors, stencilled markings and nails; barrels have chime hoops,
  cross battens, bung, hoop rivets and extra woodwork.

**Remaining weaknesses / honest gaps**

- **Sandbags:** silhouette is still low-poly (8-sided, 4-5 stations) and the
  tied end caps are flat; under extreme close-up bag-to-bag compression is
  approximated by overlap rather than simulated squashing. The procedural jute
  weave can read a little regular/coarse when enlarged very close (96-thread
  pattern); it is best at 1-3 m. Only the larger runs use seam ribbons; clusters
  rely on shape + vertex colour for the stitched seam.
- **Wire:** at 10 segments/turn concertina silhouettes are still visibly faceted
  inside ~1.5 m, and the total tri ceiling prevents a dense near-only hero
  barbed-wire representation/auto-router. In the integrated bay's cool/dark
  steel tint the thin strands read dark grey at distance (no longer pure black,
  but low contrast against wet mud). Barbs are simple crossed spurs, not
  individually twisted knots.
- **Revetments:** boards are still straight-edged slabs with simple tapered
  ends (no splintered grain ends or cupping); sandbag footings add a 2nd/3rd
  material slot and draw calls. The corrugated dent/warp is coarse (few grid
  columns), so dents read at 1-3 m rather than as fine crumple. Timber/hurdle
  panels' geometry is capped at 400 tris, so detail is mostly in the textures.
- **Ruins:** plaster cells are still blocky/chipped boxes up close (visible
  cell grid at 1-2 m); there is no modeled brick-by-brick relief except loose
  protruding bricks; brick/plaster patches can still read a little mottled.
  The dark cavities are quads, not modelled recesses. Walk-through window
  openings are visual only relative to the collider boxes.
- **Trees:** branch stubs still read slightly antler-like at very close range;
  splinter shards are flat tapered planks, not individually modeled fibres;
  bark texture tiling is visible on large trunks; charring is vertex-colour
  darkening rather than unique charred materials.
- **Crater debris / terrain conformity:** modules are still rigid; half-buried
  bases help on typical rim slopes, but on steep/uneven crater rims some pieces
  can still float or sink because placement is not terrain-conforming and
  scatter is not clipped against terrain. Their footprints are still roughly
  ring-shaped around the terrain depression. `debris_scatter_a/b` are not yet
  placed in the integrated bay (integration agent can add them to break
  repetition further).
- **Dugout:** interior is intentionally very dark and only a few boards/joists
  are visible from outside; it does not model a full room. Roof sandbags sit on
  the front slope/ridge but are not tied/strapped.
- **LOD1/performance:** LOD1s remain Blender decimate outputs; this pass did not
  art-review them in-engine, and Blender emitted "mesh ..._lod1 is not valid"
  warnings on complex ruin/tree/dugout decimations (validator still passes).
  The probe is not a perf gate; integrated-bay static-scene draw calls rose
  modestly with 3-slot panels/props. All assets remain runtime-JPG/uncompressed
  in the probe lab (no VRAM compression claim here).
- **Context/lighting:** kit probe uses a flat wet-mud plane and simple
  overcast sky, not the final terrain splat/water/HDRI; integrated screenshots
  are the better cohesion check. Pillbox embrasure was left unchanged in this
  pass (it was not in the polish brief).

## 6. Gaps Against Gate 1 (what is still needed)

This stream delivers the polished modular trench kit only. Gate 1 still
requires (other streams / follow-up): British/German character art/hand pose
and animation clips, SMLE/Gewehr 98/Mills hero weapon + rigged FP arms review,
terrain steep-face/streak material cleanup and wet-mud/water integration, final
lighting calibration, Rifle Feel Lab (Gate 2/3), chunk merging/MultiMesh
instancing with <=4 surfaces per chunk, compressed texture import (BC7/BC5) and
VRAM measurement, in-engine LOD1 review, a bounded 1080p High perf probe sign-off
and blind reviewer sign-off. For the kit follow-up: hero near-field wire/auto-
router, terrain-conforming crater debris/scatter placement, a deeper brick/
plaster ruin pass, and placing `debris_scatter_a/b` in the integrated bay.

## 7. Regeneration

From the repo root (PowerShell; adjust tool paths if needed):

```powershell
# 1) Full rebuild: fetch/grade CC0 textures (cached outside repo, offline-capable via
#    sources_meta.json) + build all 42 modules + manifest + PROVENANCE.md
& "C:\Users\Andrew\.cache\janus-tools\blender-4.2.9-windows-x64\blender.exe" --background --factory-startup `
  --python tools\ww1_art\build_trench_kit.py -- --refresh-textures

# Geometry-only rebuild from already graded textures (faster, deterministic)
& "C:\Users\Andrew\.cache\janus-tools\blender-4.2.9-windows-x64\blender.exe" --background --factory-startup `
  --python tools\ww1_art\build_trench_kit.py -- --skip-textures

# 2) Validate manifest, GLBs, bounds, budgets, texture hashes and provenance (stdlib Python, CI-safe)
python tools\ww1_art\validate_trench_kit.py
python tools\dev.py verify

# 3) Render kit look-dev screenshots outside the repo (contact sheets, bay, close-ups)
& "C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe" --path lookdev\trench_kit_lab -s "res://render_kit.gd" -- `
  --asset-root="D:/Users/Andrew/Documents/Janus/.worktrees/polish-kit/game/assets/ww1/trench_kit" `
  --shots-dir="C:/Users/Andrew/AppData/Local/Temp/opencode/lookdev-shots/kit/polish/shots"

# 4) Optional integrated-bay re-render with the polished kit (clean .import/.uid sidecars after)
& "C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe" --headless --path . --import --quit
& "C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe" --path . res://lookdev/integrated_bay/integrated_bay.tscn -- `
  "--shots=C:/Users/Andrew/AppData/Local/Temp/opencode/lookdev-shots/integrated/polish_kit/1920x1080" --width=1920 --height=1080
Get-ChildItem game/assets/ww1 -Recurse -Include *.import,*.uid -File | Remove-Item -Force
```

Useful options after `--` on the Blender script: `--only module_a,module_b
--no-manifest` (partial geometry iteration without rewriting the manifest),
`--only-textures` (texture grading/detail only), `--out <dir>`. On the Godot
probe: `--scenes=sheet_sandbags,bay_30m_inside_trench,closeups` (or specific
`closeup_*` keys) limits captures. Raw CC0 texture cache:
`C:\Users\Andrew\AppData\Local\Temp\opencode\ww1_kit_src` (network is only
needed if the cache is empty; source hashes are pinned in `manifest.json`).
No new runtime dependencies, paid services or cloud storage were introduced.
