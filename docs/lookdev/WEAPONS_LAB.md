# Weapons Look-Dev Lab — Gate 1 Hero Weapon Assets

Status: Gate 1 look-dev candidate assets (2026-12-27).
Authoring tool: Blender 4.2.9 LTS (headless, scripted, Cycles CPU bake) plus a
throw-away Godot 4.8 Forward+ render probe. No paid, cloud or account-gated
assets or services were used. No runtime dependencies were added. No WW2
mission, viewmodel, weapon OBJ or test code was modified.

This document describes the weapon slice of the Gate 1 Look-Dev Lab. It is
**not** a Gate 1 or Gate 2 sign-off: blind review, in-mission lighting, FP arms
and animation integration remain open (see "What remains").

## Asset table (measured from committed files)

| Asset | Faction / role | LOD0 tris (target 25-38k, cap 45k) | LOD1 tris (target 8-12k) | World tris (target 1.5-4k) | Material slots (cap 2) | Textures LOD0 / LOD1 / world | Package size |
|---|---|---:|---:|---:|---:|---|---:|
| `smle_no1_mk3` — Lee-Enfield SMLE No.1 MkIII | British rifle | 26,752 | 9,546 | 2,520 | 1 / 1 / 1 | 2048 / 1024 / 512 px | 12.85 MB |
| `gewehr_98` — Gewehr 98 | German rifle | 29,928 | 10,178 | 2,668 | 1 / 1 / 1 | 2048 / 1024 / 512 px | 13.01 MB |
| `mills_no5` — Mills Bomb No.5 | British grenade | 8,116 (target 6-15k) | 4,198 (target 3-6k) | 1,498 (target 0.8-2k) | 1 / 1 / 1 | 1024 / 512 / 512 px | 5.13 MB |

Total committed weapon package: **31.00 MB** (standards hero weapon texture
budget 75 MB). Every LOD uses exactly **one** external-texture GLB material
(albedo sRGB + OpenGL tangent normal + packed ORM), so a full LOD0 weapon is
one draw call once bound (per-node meshes share the same material).

### Files per asset (`game/assets/ww1/weapons/<id>/`)

| File | SMLE | Gewehr 98 | Mills No.5 |
|---|---:|---:|---:|
| `<id>_lod0.glb` (tris / bytes) | 26,752 / 0.87 MB | 29,928 / 0.99 MB | 8,116 / 0.29 MB |
| `<id>_lod1.glb` | 9,546 / 0.36 MB | 10,178 / 0.41 MB | 4,198 / 0.17 MB |
| `<id>_world.glb` | 2,520 / 0.13 MB | 2,668 / 0.14 MB | 1,498 / 0.08 MB |
| `<id>_lod0_{albedo,normal,orm}.png` (2048/1024 px) | 2.70 + 2.96 + 2.70 MB | 2.67 + 2.98 + 2.68 MB | 0.70 + 1.16 + 0.96 MB |
| `<id>_lod1_{albedo,normal,orm}.png` | 1024 px (0.80 + 0.71 + 0.90 MB) | 1024 px (0.79 + 0.71 + 0.91 MB) | 512 px (0.22 + 0.33 + 0.33 MB) |
| `<id>_world_{albedo,normal,orm}.png` | 512 px (0.25 + 0.17 + 0.29 MB) | 512 px (0.25 + 0.18 + 0.29 MB) | 512 px (0.22 + 0.33 + 0.33 MB) |
| `manifest.json` | yes | yes | yes |
| `PROVENANCE.md` | yes | yes | yes |

Notes:
- The GLBs are self-contained for geometry and reference the PNGs by relative
  URI (`textures/<name>.png`); no image bytes are embedded in the GLB JSON
  chunk (GLB binaries are 80-870 KB). LOD1/world reuse the LOD0 UV atlas
  layout, so their 1K/512 maps are downsampled derivatives of the same bake.
- Textures: albedo is sRGB PNG; normal is tangent-space OpenGL (+Y up, Godot
  convention); ORM is linear RGB with R = baked AO, G = roughness, B = metal.
  Baked AO and noise-based crevice/grime masks are also multiplied into albedo
  so the assets read with contact shading even without SSAO (SSAO is off by
  default in the standards).
- Godot 4.8 imports these with `ORMMaterial3D`-equivalent glTF PBR bindings
  (base colour, normal, occlusion, metallic-roughness). The probe loads them
  through `GLTFDocument` at runtime; no `.import`/`.uid` files are committed.

### Dimensions and bounds (metres, glTF Y-up, root space)

| Asset | Length Z | Height Y | Width X | Bounds min (x, y, z) | Bounds max (x, y, z) |
|---|---:|---:|---:|---|---|
| `smle_no1_mk3` | 1.257 | 0.178 | 0.099 | (-0.0297, -0.1316, -0.9050) | (0.0693, 0.0466, 0.3523) |
| `gewehr_98` | 1.266 | 0.178 | 0.103 | (-0.0295, -0.1376, -0.9140) | (0.0734, 0.0400, 0.3523) |
| `mills_no5` | 0.080 | 0.115 | 0.073 | (-0.0364, -0.0545, -0.0418) | (0.0364, 0.0603, 0.0386) |

Reference dimensions used: SMLE No.1 MkIII overall 1.245 m, barrel 640 mm;
Gewehr 98 overall 1.250 m, barrel 740 mm; Mills No.5 body ~61 mm diameter,
~112 mm overall height including lever/ring. Bounds are slightly wider than
the firearm envelope in X because of the bolt handle/knob (right, +X) and sling
(left, -X); the `Body` mesh is centred on x = 0 (validated to < 6 mm).

### Per-node triangle counts (LOD0 / LOD1 / world)

| Node | SMLE | Gewehr 98 | Mills No.5 |
|---|---|---|---|
| `Body` | 16,760 / 6,362 / 1,650 | 15,152 / 5,164 / 1,355 | 6,504 / 3,364 / 1,202 |
| `Bolt` | 3,956 / 1,468 / 358 | 2,984 / 1,016 / 268 | – |
| `Safety` | – | 744 / 252 / 66 | – |
| `Trigger` | 428 / 162 / 42 | 428 / 140 / 34 | – |
| `Magazine` (internal floorplate on G98) | 980 / 276 / 107 | 592 / 200 / 52 | – |
| `RearSight` | 1,672 / 216 / 93 | 7,504 / 2,548 / 667 | – |
| `FrontSight` | 972 / 306 / 70 | 732 / 248 / 66 | – |
| `Sling` | 1,984 / 756 / 200 | 1,792 / 610 / 160 | – |
| `Lever` | – | – | 576 / 298 / 106 |
| `SafetyPin` | – | – | 1,036 / 536 / 190 |
| **Total** | **26,752 / 9,546 / 2,520** | **29,928 / 10,178 / 2,668** | **8,116 / 4,198 / 1,498** |

## Node and socket contract

Coordinate system (all GLBs): metres, glTF/Godot Y-up; **muzzle -Z, stock +Z,
right +X**; origin on the bore axis directly above the trigger (`Body` pivot
`0, 0, 0`). Each GLB has one root empty named `<Root>_<lod>` (`SMLE_No1_Mk3_lod0`,
`Gewehr_98_world`, `Mills_No5_lod1`, ...) with child mesh nodes and child empty
socket nodes. Node names are identical in LOD0, LOD1 and world; only the root
suffix differs. Mesh-node origins are animation pivots baked into the node
translation, so rotating/translating a node about its local axes works without
re-basing.

| Node | Moving | Pivot (glTF x, y, z) SMLE / G98 / Mills | Intended motion |
|---|---|---|---|
| `Body` | no | 0, 0, 0 (all) | static stock, barrel, receiver, bands, nose cap, trigger guard, buttplate, fittings |
| `Bolt` | yes | SMLE 0, 0, -0.070; G98 0, 0, -0.060 | lift bolt handle about local Z (+62° measured in probe) then translate +Z ~85 mm to open; reverse to close |
| `Safety` | yes | G98 0, 0.006, -0.044 | flag safety rotates about local Z on the bolt shroud |
| `Trigger` | yes | SMLE 0, -0.040, -0.016; G98 0, -0.043, -0.010 | rotate about local X to pull |
| `Magazine` | yes | SMLE 0, -0.036, -0.164; G98 0, -0.049, -0.060 | SMLE: drop/insert detachable 10-round box; G98: internal 5-round box + floorplate |
| `RearSight` | yes | SMLE 0, 0.016, -0.346; G98 0, 0.016, -0.358 | pivot at hinge (SMLE leaf; G98 Lange Visier tangent leaf) |
| `FrontSight` | optional | SMLE 0, 0.008, -0.882; G98 0, 0.008, -0.898 | static or windage/drift adjust |
| `Sling` | yes | SMLE -0.0255, -0.036, -0.485; G98 -0.025, -0.032, -0.605 | hide in first person or swing from front swivel |
| `Lever` | yes | Mills 0, 0.0525, -0.0165 | Mills striker lever hinged at top pin; kicks off when pin is pulled |
| `SafetyPin` | yes | Mills 0, 0.0525, -0.0165 | Mills safety pin + split-ring pull; translate out along -X |

### Sockets (empty nodes, positions in metres, glTF Y-up)

| Socket | SMLE | Gewehr 98 | Mills No.5 |
|---|---|---|---|
| `muzzle` | 0, 0, -0.905 | 0, 0, -0.910 | – (grenade contract) |
| `ejection` | 0.020, 0.007, -0.176 | 0.020, 0.008, -0.120 | – |
| `right_hand_grip` | 0, -0.026, 0.060 | 0, -0.028, 0.052 | 0, -0.008, 0.004 (body hold) |
| `left_hand_grip` | 0, -0.032, -0.430 | 0, -0.033, -0.455 | 0, 0.046, -0.024 (top/lever) |
| `sight_rear` | 0, 0.0466, -0.336 | 0, 0.0405, -0.234 | – |
| `sight_front` | 0, 0.0466, -0.881 | 0, 0.0405, -0.8956 | – |
| `sling_front` | -0.0255, -0.031, -0.485 | -0.025, -0.032, -0.605 | – |
| `sling_rear` | -0.022, -0.088, 0.265 | -0.0245, -0.047, 0.225 | – |
| `bolt_handle` | 0.0565, -0.0345, -0.163 | 0.060, -0.0098, -0.135 | – |
| `magazine_well` | 0, -0.040, -0.164 | 0, -0.050, -0.060 | – |
| `pin_pull` | – | – | -0.0245, 0.044, -0.0135 |
| `lever_pivot` | – | – | 0, 0.0525, -0.0165 |

Contract notes:
- Rifle required part nodes (`Bolt`, `Trigger`, `Magazine`, `Sling`,
  `RearSight`, `FrontSight`) and required sockets (`muzzle`, `ejection`,
  `right_hand_grip`, `left_hand_grip`, `sight_rear`, `sight_front`) are present
  in all three LODs and checked by `tools/ww1_art/validate_assets.py`.
- `sight_rear`/`sight_front` share the same Y height (SMLE 0.0466 m, G98
  0.0405 m), so an ADS camera placed on the line `sight_rear -> sight_front`
  looks through the rear notch with the front blade tip at the aim point. In
  the probe, eye relief is 0.20 m at 48° FOV. For the revised G98 Lange Visier
  the aim line runs 6.7 mm above the V-notch vertex (0.0338 m), 1.0 mm above
  the slider shoulders (0.0395 m) and 0.5 mm above the front blade tip
  (0.0400 m); the SMLE blade tip sits 0.6 mm below the socket line (0.0460 m
  blade top vs 0.0466 m rear-sight shoulders). Both lines are verified clear
  by the probe's automated sight-line ray test.
- The G98 stripper clip is intentionally not a baked-in mesh: the internal
  magazine/floorplate is `Magazine`, and the 5-round charger clip should be a
  separate small prop spawned at the clip guide during reload (Feel Lab).
- Grenade contract (documented in `mills_no5/manifest.json`): no
  muzzle/ejection/iron sights; sockets cover hand holds, `pin_pull` and
  `lever_pivot`.

## Modelling and PBR pipeline

Reproducible scripted pipeline under `tools/ww1_art/`:

| File | Role |
|---|---|
| `fetch_cc0_textures.py` | Downloads pinned ambientCG CC0 2K JPG sources (Color/NormalGL/Roughness) into `%TEMP%/opencode/ww1_art_cache` outside the repo; verifies SHA-256. |
| `ww1_geom.py` | bmesh hard-surface helpers: beveled boxes, lathes/lofts, extruded outlines, swept tubes/ribbons, tori, slotted screws, Catmull-Rom paths; per-face source materials and sharp-edge marking. |
| `ww1_weapons.py` | Parametric part definitions for SMLE No.1 MkIII, Gewehr 98 and Mills No.5 (stock/forend lofts, barrel profiles, receivers, sights, bolt groups, magazine, sling, grenade body). |
| `ww1_bake.py` | Procedural + CC0 source materials (Object-space metred mapping, pointiness edge wear, AO crevice grime, low mud mask), Cycles bakes (albedo EMIT, tangent NORMAL, ROUGHNESS, metallic EMIT, AO), ORM packing, PNG writer, LOD texture downsampling, final single glTF PBR material, GLB export. |
| `ww1_glb.py` | Pure-stdlib GLB reader/writer; moves embedded bake textures out to relative `textures/*.png` URIs after export and rebuilds the binary chunk. |
| `build_weapons.py` | Orchestrates each asset: build LOD0 geometry → shared 0-1 atlas unwrap/pack → 2K bake → 1K/512 downsample → decimated LOD1/world → GLB export → `manifest.json` and `PROVENANCE.md`. |
| `validate_assets.py` | Pure-stdlib validation of budgets, node/socket contracts, bounds/orientation, material bindings, external texture references, PNG sizes and hashes. |
| `render_probe.py` | Creates a temporary Godot 4.8 Forward+ project outside the repo, loads GLBs through `GLTFDocument`, renders the exact per-weapon shot manifest at a requested resolution, records per-shot content statistics and the ADS sight-line/occlusion check (`probe_report.json`), validates missing/blank/parity checks (`--verify`), and composes 2560x1440 contact sheets through a Godot SubViewport (`--sheets`). |

Modelling approach: real-world dimensions in metres with beveled/rounded forms
(sharpen threshold 40°, bevel segments 2-3). SMLE features the short carbine-
like forend, steel nose cap with P1907 bayonet lug, bent-down bolt handle with
ball knob, charger bridge, magazine cut-off, brass stock marking disc, 10-round
detachable box magazine with pressed rib and floorplate, winged front sight,
tangent leaf rear sight, walnut stock + upper handguard, leather sling with
brass buckle/keepers and steel swivels. Gewehr 98 features the long rifle stock
with semi-pistol grip, exposed barrel ahead of the short handguard, Lange
Visier low curved tangent ramp sight (thin curved leaf between slim rails with
graduation ridges, low barrel-clamped base, small open V-notch slider at the
rear, knurled thumb wheels both sides, small roller on slim cheeks, hinge pin),
straight bolt handle with large ball knob, flag safety, stripper-clip guide,
internal magazine with long steel floorplate, H-style bayonet lug nose cap,
low tapered front-blade sight (3.0 mm tip, minimal protective wings), left-side
sling through a buttstock slot. Mills No.5 has
a cast-iron segmented body (5 x 8 raised panels over a domed core), brass
filler top plug and base plug, hinged steel lever with thumb plate, and safety
pin with split-ring pull.

Baking approach: source materials live only inside the Blender script and are
never exported. CC0 maps are tiled in Object space (so wood grain runs along
the stock at true scale and does not depend on the atlas layout); wear is
driven by geometric pointiness × noise (edges show bare steel / worn wood),
crevice grime by an AO shader node, and low mud by an object-Z gradient ×
noise (dark earth colour, strongest on butt toe/magazine bottom). The 2K bake
collapses walnut + beech variation, blued steel, dark aged steel, brass,
leather, cast iron and bore into one ORM material per weapon.

Bake outputs are deliberately small: 2K albedo ≈ 2.7 MB, normal ≈ 3.0 MB,
ORM ≈ 2.7 MB per rifle; total package 31.0 MB for three weapons including all
LODs (≤ 75 MB standards budget).

Quality issues found and fixed during iteration (recorded for traceability):
1. First bake assigned every face to slot 0 because `materials.clear()` resets
   polygon material indices — fixed by swapping material slots in place.
2. First metallic bake used a Diffuse pass, which is black/undefined for
   metals — albedo and metallic now bake through Emission nodes.
3. Multi-object `pack_islands` in background Blender did not pack islands
   jointly (all nodes overlapped in UV space) — replaced with an explicit
   concatenated UV proxy mesh, unwrap/pack once, then copy loop UVs back.
4. Atlas margin was too small for the bake dilation, smearing brass/screw
   islands onto steel — pack margin raised to 0.0075 with bake margin scaled
   from 8 px at 2K (2 px at 512).
5. Bump distances were initially far too small (flat normal maps) — distances
   raised roughly 2-3× so tangent normals carry grain/pores/leather/scratches.
6. Initial bake had khaki-coloured "mud" covering the sling and butt, brass
   looked like gold and dark steel like silver — palette retuned to dark earth,
   muted/tarnished brass and darker blued/oxide steel.
7. First diamond/sight alignment placed the front blade tip at the V-notch
   vertex (metal grazing, unreadable ADS) — front blade top and rear sight
   reference were levelled (SMLE 0.0466 m, G98 0.050 m) and the G98
   Lange-Visier slider was narrowed so the notch reads in ADS.
8. Mills segments first read as isolated studs on a smooth ball — changed to a
   5 x 8 panel grid with thinner gaps/protrusion and darker cast iron.
9. LOD1/world export initially produced `.001` node names from duplicate
   objects sharing the scene — stashed non-export children during export so
   node names match LOD0 exactly; decimated meshes are deduplicated/validated.
10. Probe initially did not reset the gun root between shots and left hip
    transforms on ADS/reload — initial transforms are now recorded and restored
    per shot.
11. Revision 2 preview audit: the shot manifest was implicit and only 9 shots
    per weapon existed while the report text claimed 10; some hip/ADS frames
    were sparse/clipped and Mills used rifle-only `hip`/`ads` names. The probe
    now has an explicit 9-shot manifest per weapon (27 per resolution, 54 PNGs),
    per-shot pixel statistics + hash report, strict missing/blank/size checks,
    lighter mid-grey studio backdrop, re-framed hip/ADS with the sling hidden,
    and Mills item shots (`inspect_close`, `inspect_held`, `lever_detail`,
    `pin_pulled`). Stale files in the target resolution folder are deleted
    before each render; `--verify` checks exact file sets and 1600x900 /
    1920x1080 parity.
12. Revision 2 art pass: SMLE rear-sight ears shortened/thinned, leaf narrowed
    (4.0 mm thick, 11.6 mm wide) and front blade widened to 3.0 mm with thinner
    wings; G98 Lange Visier leaf, rails, slider, thumb wheels and roller
    narrowed so the notch reads more cleanly from the shooter's eye. LOD0 tri
    counts are unchanged; SMLE LOD1/world decimation re-converged to 9,546 /
    2,520 tris and all manifests/hashes were regenerated.
13. Revision 3 (blocking G98 ADS fix): the revision 2 Lange Visier still had a
    29.5 mm tall slider wall and rails that enclosed the rear view, and the
    curved leaf sat directly behind the V opening, so ADS read as a tall block
    hiding the front sight. The G98 rear sight was redesigned as a low curved
    tangent ramp: rear leaf top lowered from 0.056/0.050 m to 0.0338 m, small
    13.6 x 10.7 x 20 mm slider with a 5.6 mm-wide open V-notch cut into its top
    (no enclosing ring/ears/wall), slim 1.6 mm rails with graduation ridges,
    low barrel-clamped base, knurled thumb wheels, rear roller and hinge pin.
    The front sight was lowered from 0.050 m to a 0.0400 m tapered blade with
    minimal wings (top 0.0338 m). Sockets moved to `sight_rear (0, 0.0405,
    -0.234)` and `sight_front (0, 0.0405, -0.8956)` (0.0405 m sight line above
    the bore). G98 LOD0 is now 29,928 tris (RearSight 7,504, FrontSight 732),
    LOD1 10,178, world 2,668. The SMLE front blade top was lowered 0.6 mm
    (0.0466 -> 0.0460 m) so the ray test clears it; SMLE sockets are unchanged.
    ADS camera moved to 0.20 m eye relief at 48° FOV, and the probe now runs an
    automated sight-line/occlusion check (see below).

## Provenance and licensing

- **Generated in-house** (original work, repository licence): all geometry, UV
  atlases, baked textures, node/socket layout, manifests and probe scripts.
- **External CC0 sources (ambientCG, CC0-1.0, no attribution required):**

| Source | Role | URL | 2K JPG zip SHA-256 |
|---|---|---|---|
| ambientCG Wood067 | walnut grain base | https://ambientcg.com/view?id=Wood067 | `cace817abff41053c8a5781609baca1dcaec769148bccf47f4e2cb56613d7c96` |
| ambientCG Wood049 | lighter worn-wood variation | https://ambientcg.com/view?id=Wood049 | `a9dd578788a1e05434d126f5cb66b15520f98f5108ac535790145905fc176c54` |
| ambientCG Metal032 | fine blued steel micro-surface | https://ambientcg.com/view?id=Metal032 | `4b8884843c490963d5734be036c35639d064e7a817eb61145322f69c6c19895a` |
| ambientCG Metal046B | oxidised/aged steel base | https://ambientcg.com/view?id=Metal046B | `b10bffa3d74ce925ee12b9425b077609a1775e1aeebdc2dab2a750c55b882521` |
| ambientCG Metal055A | bare steel wear / scratches | https://ambientcg.com/view?id=Metal055A | `f3d4d3e7b5fbe47ee311f760b22d81fbd677a824f04c2c93a9d9aaa57fc4614f` |
| ambientCG Metal048A | brass fittings | https://ambientcg.com/view?id=Metal048A | `9de59c0c606592aa8ae13f35bf298cd9ff24efa08f72852e499208139cead1ec` |
| ambientCG Leather030 | leather sling | https://ambientcg.com/view?id=Leather030 | `4060fd715c5afac0ddebf4675f9e2fd02fd53592d00731fbe214f6367eeeafd6` |

- Raw 2K zips/JPGs stay in the external cache and are not committed; only the
  baked/downsampled PNG derivatives are committed. Per-file sizes and SHA-256
  hashes are recorded in each asset's `manifest.json` and `PROVENANCE.md`.
- No CC-BY, paid, account-gated, AI-generated or unclear-licence inputs.
  Tools: Blender 4.2.9 LTS (GPL, offline authoring only) and Godot 4.8
  (Forward+ probe only); neither is a runtime dependency of the game.
- Historical reference for proportions was public-domain/period knowledge of
  the SMLE No.1 MkIII, Gewehr 98 and Mills No.5; no third-party mesh, texture
  or drawing was imported.

## Godot 4.8 Forward+ render probes, shot manifest and contact sheets

Probe setup (`tools/ww1_art/render_probe.py`): temporary project under
`C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\weapons\probe`
(outside repo), Forward+ Vulkan on GTX 1070 Ti, MSAA 2x + FXAA, 4096
directional shadow. Lighting: overcast ProceduralSky (cool top, light horizon)
for ambient + sky reflections, **mid-grey studio backdrop** `Color(0.36, 0.38,
0.40)` (lighter than revision 1 so dark steel silhouettes and sight pictures
separate clearly), key DirectionalLight (-46°, 38°, energy 1.25, warm-neutral,
shadows), fill DirectionalLight (-18°, -125°, 0.45, cool), rim DirectionalLight
(-28°, -150°, 0.65), Filmic tonemap exposure 1.05. GLBs are loaded at runtime
via `GLTFDocument` (no editor import). Each shot resets transforms/visibility,
applies a pose/camera, waits 6 frames, captures the viewport, and records
per-shot statistics (mean luminance, luminance standard deviation, foreground
fraction vs. corner backdrop colour, PNG bytes and SHA-256).

### Exact shot manifest — 9 shots per weapon, 27 per resolution, 54 PNGs total

Rifles (`smle_no1_mk3`, `gewehr_98`) share one composition-check shot set:

| # | Shot | Framing |
|---|---|---|
| 1 | `side_right` | full right profile (LOD0), orthographic-feel 22° FOV, weapon spans ~90% of frame width |
| 2 | `side_left` | full left profile (LOD0), sling/bolt-stop side |
| 3 | `three_quarter` | full product three-quarter product view, 30° FOV |
| 4 | `closeup_action` | receiver / bolt / magazine / rear sight close-up, 28° FOV |
| 5 | `hip` | first-person composition check: FOV 74°, `right_hand_grip` placed at camera + (0.152, -0.132, -0.242), pitch +2°, yaw +8.5°, roll -8.5°, `Sling` hidden; weapon fills lower-right with receiver, bolt, magazine, trigger guard and stock visible and muzzle near screen centre |
| 6 | `ads` | iron-sight alignment check: FOV 48°, camera 0.20 m behind the rear sight on the `sight_rear` -> `sight_front` line (above the notch vertex), `Sling` hidden; open V-notch with front blade post centred and receiver/barrel/stock architecture visible below; validated by the automated sight-line/occlusion check |
| 7 | `reload_bolt_open` | Bolt rotated +62° about Z and translated +0.085 m along +Z (lifted and retracted); right-rear three-quarter close-up |
| 8 | `side_lod1` | LOD1 GLB + 1024/512 px maps, same right-profile camera |
| 9 | `side_world` | world GLB + 512 px maps, same right-profile camera |

Mills No.5 is a thrown grenade/equipment item, so it has **no** shoulder `hip`,
`ads` or `reload_bolt_open` shots. Its 9 shots are item-inspect views:

| # | Shot | Framing |
|---|---|---|
| 1 | `side_right` | full right profile (LOD0), lever/ring side, 22° FOV, fills ~75% of frame height |
| 2 | `side_left` | full left profile (LOD0), ring/lever opposite side |
| 3 | `three_quarter` | full product three-quarter hero view, 26° FOV |
| 4 | `inspect_close` | primed close-up filling the frame: top brass plug, lever hinge, safety ring, upper segmented body |
| 5 | `inspect_held` | held / priming angle (top-right three-quarter) showing complete item with lever and ring readable |
| 6 | `lever_detail` | tight detail of lever hinge, striker lever, split ring, top plug and casting marks |
| 7 | `pin_pulled` | `SafetyPin` translated -0.032 m along X and rotated 15° about Z (pulled/primed state), camera framed on top assembly |
| 8 | `side_lod1` | LOD1 GLB + 512 px maps, same right-profile camera |
| 9 | `side_world` | world GLB + 512 px maps, same right-profile camera |

### Render output, reports and programmatic checks

Screenshots are written outside the repository (not committed):

- `C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\weapons\renders\1920x1080\<weapon>\<shot>.png`
- `C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\weapons\renders\1600x900\<weapon>\<shot>.png`

for `<weapon>` in `smle_no1_mk3`, `gewehr_98`, `mills_no5` and `<shot>` in the
9-shot lists above (**27 PNGs per resolution, 54 PNGs total**). Each render run
deletes the target resolution folder first so no stale or misnamed shots can
survive.

Each resolution folder also contains `probe_report.json` recording: expected
vs. rendered shot names per weapon, PNG width/height (must equal the target
resolution), byte size (>= 20,000), SHA-256, mean luminance, luminance standard
deviation (>= 0.03) and foreground fraction vs. the corner backdrop (>= 0.02).
Any missing shot, wrong resolution, extra/misnamed file, tiny file, near-uniform
frame or missing foreground fails the run. `python
tools/ww1_art/render_probe.py --verify` re-checks both reports and every PNG on
disk, proves 1600x900 and 1920x1080 shot sets are identical, and verifies the
contact sheets.

### Automated ADS sight-line / occlusion check

For every rifle `ads` shot the probe collects all triangles of the visible LOD0
mesh nodes in world space (hidden `Sling` excluded) and runs a Möller–Trumbore
segment/triangle test along the aiming ray from the ADS camera eye through the
rear sight socket and front sight socket to a target 0.45 m beyond the front
sight. The result is printed as `SIGHTLINE|...`, stored in `probe_report.json`
under `sightline`, and enforced by both the render run and `--verify`:

- `clear = true` and `hits = 0` (no geometry blocks the ray through the rear
  V-notch to and past the front blade);
- both socket projections within 2 px of the screen centre (`align_px`, proving
  the front blade is centred in the notch on the aim line — measured 0.0 px);
- camera eye at least 0.10 m behind the rear sight (`behind_m`);
- minimum line-of-sight clearance to nearby geometry >= 0.25 mm
  (`clearance_mm`, the margin above the blade tip / notch shoulders);
- reported front-blade width in screen pixels (`blade_px`) so the blade is a
  visible post, not a sub-pixel sliver.

| Resolution | Weapon | Clear | Hits | Clearance | Eye behind rear sight | Align error | Blade width | Tris tested |
|---|---|---|---:|---:|---:|---:|---:|---:|
| 1600x900 | `smle_no1_mk3` | true | 0 | 1.253 mm | 0.20 m | 0.0 px | 4.08 px | 509 |
| 1600x900 | `gewehr_98` | true | 0 | 1.208 mm | 0.20 m | 0.0 px | 3.53 px | 3,840 |
| 1920x1080 | `smle_no1_mk3` | true | 0 | 1.253 mm | 0.20 m | 0.0 px | 4.90 px | 509 |
| 1920x1080 | `gewehr_98` | true | 0 | 1.208 mm | 0.20 m | 0.0 px | 4.23 px | 3,840 |

Geometry context: the G98 aim ray (height 0.0405 m) passes 6.7 mm above the
V-notch vertex (0.0338 m), 1.0 mm above the slider shoulders (0.0395 m) and
0.5 mm above the front blade tip (0.0400 m); the SMLE ray (0.0466 m) passes
0.6 mm above its front blade tip (0.0460 m) and through its open rear V-notch.
`--verify` re-checks these stored sightline results in both resolution reports.
(Residual risk: this is a geometric centimetre-scale studio check against the
LOD0 render meshes; it does not simulate eye-box head movement, hand/arm
geometry or mission lighting.)

Measured probe statistics (1920x1080; std / foreground fraction):
SMLE `side_right` 0.079/0.10, `hip` 0.047/0.06, `ads` 0.046/0.08,
`closeup_action` 0.126/0.22; G98 `side_right` 0.075/0.09, `hip` 0.046/0.05,
`ads` 0.060/0.10, `closeup_action` 0.113/0.20; Mills `side_right` 0.107/0.16,
`inspect_close` 0.141/0.34, `lever_detail` 0.134/0.34, `pin_pulled` 0.123/0.23.
`--verify` output: `VERIFY 1600x900: 27 pngs`, `VERIFY 1920x1080: 27 pngs`,
`VERIFY parity: ... (9 shots x 3 weapons each = 27 per resolution, 54 PNGs)`,
`VERIFY sheets: 5 contact sheets at 2560x1440`, `VERIFY PASS`.

### Contact sheets (2560x1440, 3x3 grid, outside repo)

Generated by `python tools/ww1_art/render_probe.py --sheets` from the 1920x1080
renders through a Godot `SubViewport` canvas (720x405 cells downsampled with
Lanczos, labelled tiles, dark neutral sheet background `#121417`, muted khaki
accent, title + subtitle per sheet). Saved under
`C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\weapons\sheets\`:

| Sheet file | Content |
|---|---|
| `sheet_smle_no1_mk3.png` | all 9 SMLE shots in manifest order with labels, stats subtitle (26,752 tris LOD0, 1 material, 2048 px, British Commonwealth) |
| `sheet_gewehr_98.png` | all 9 Gewehr 98 shots with labels and stats subtitle (29,928 tris LOD0, German Empire; ADS cell shows the revised open V-notch sight picture) |
| `sheet_mills_no5.png` | all 9 Mills No.5 item-inspect shots (`side_*`, `three_quarter`, `inspect_close`, `inspect_held`, `lever_detail`, `pin_pulled`, `side_lod1`, `side_world`) |
| `overview_all_weapons.png` | 3 weapons (columns) x 3 rows: `side_right`, `three_quarter`, action shot (`reload_bolt_open` for rifles, `pin_pulled` for Mills) |
| `lod_compare.png` | 3 weapons (columns): LOD1 row, world row, and measured budget-check info cards (tris, material slots, texture px, package MB, node/socket lists) |

`sheets/sheets_report.json` records each sheet's 2560x1440 size, byte count,
SHA-256 and cell count (all 5 sheets ~0.45-0.95 MB, 9 cells each; `sheet_gewehr_98.png` 0.65 MB).

### Inspection findings (viewed at 1920x1080 and 1600x900)

- **SMLE No.1 MkIII**: silhouette reads immediately as an SMLE — short forend
  ending in a nose cap with bayonet lug, projected 10-round box magazine,
  charger bridge, bent bolt handle with ball knob, brass stock disc, upper
  handguard and exposed muzzle. At 2K the walnut grain runs along the stock,
  blued steel shows edge wear and mottled oxidation, and brass/leather/steel
  separate clearly under the overcast key/fill/rim. LOD1 is visually near
  identical at normal inspect distance; world LOD still reads as an SMLE but
  the magazine collapses toward a wedge and the trigger guard thins (visible
  in `side_world.png` and `lod_compare.png`).
- **Gewehr 98**: long-rifle profile, low curved Lange Visier tangent ramp
  (thin curved leaf, slim graduated rails, barrel-clamped base, compact open
  V-notch slider, knurled thumb wheels, roller, hinge pin), straight bolt
  handle, flag safety, internal-magazine floorplate, H-style bayonet lug and
  left-side sling all read correctly. The revision 3 sight removes the tall
  enclosed block of earlier revisions: from the side/three-quarter/closeup it
  reads as a long low ramp with a small slider at the rear, and from another
  angle the V-notch is cut into the top of the slider with open space through
  it. The reload pose (bolt raised/retracted) is mechanically legible in
  `reload_bolt_open.png`. The upper handguard is intentionally short with
  exposed barrel ahead, matching the long-rifle look.
- **Mills No.5**: 5 x 8 segmented cast-iron body, brass plugs, hinged lever
  and split-ring pin read as a Mills bomb; `inspect_close`, `inspect_held`,
  `lever_detail` and `pin_pulled` show the item as a complete, framed object
  (no empty grey fields); world LOD keeps the silhouette.
- **Hip / ADS**: hip frames the rifle in the lower-right with receiver, bolt,
  magazine, trigger guard, stock and muzzle readable (sling hidden as planned
  for first person). Rifle ADS (FOV 48, 0.20 m eye relief) now shows an open
  sight picture: on the G98 the compact rear slider sits at upper-centre with
  its V-notch cut into the top edge, the 3.0 mm front blade post is visibly
  centred in the notch (4.2 px wide at 1920x1080) with sky above the shoulders
  and receiver ring/bolt/stock/barrel filling the lower frame; on the SMLE the
  slimmed leaf/ears frame its front blade post (4.9 px wide at 1920x1080).
  Both pass the automated sight-line/occlusion check above.
- **LODs**: LOD1 and world GLBs load through the same path and reference their
  own downsampled PNGs; no missing textures or node names.

## Honest visual critique and gaps vs the realistic bar

The assets are a clear step above the retired procedural OBJ guns and are
usable as Gate 1 look-dev hero candidates, but they are **not yet at the
"hand-authored AAA hero asset" bar**. Specific gaps:

1. **Sculpted/baked detail is shallow.** Geometry is scripted hard-surface
   (lofts, beveled solids, swept tubes). There is no high-poly sculpt pass:
   stock cartouches/maker marks, butt-trap engraving, checkering/knurling,
   receiver machining marks, stamped serials and sight graduations are absent
   or only suggested by tiny geometry. The tangent-space normal maps carry
   only fine procedural/CC0 micro-bump (wood pores, leather grain, scratches),
   and the signal is subtle at 1080p.
2. **Receiver and stock forms are simplified.** The SMLE receiver reads as a
   stack of beveled blocks + ring + charger bridge rather than a forged action
   body with the characteristic machined lightening/bolt raceway; the G98
   action is mostly clean lathed cylinders + a U-channel. Stock forms are
   smooth lofted walnut with good silhouettes but lack hand-cut wrist/comb
   nuance, sling-slot lining detail and wood-to-metal fit seams (visible
   intersections are hidden by overlap rather than inletting).
3. **Lange Visier and SMLE rear sight are simplified.** After revision 3 the
   G98 sight reads as a low curved tangent ramp with an open V-notch slider
   and passes the ADS sight-line check, but it is still a stylised model: range
   markings are simple raised ridges (no numerals or fine graduations), the
   slider/leaf do not have separate animation pivots/nodes beyond `RearSight`,
   and the sight leaf is a fixed modelled elevation rather than a multi-leaf
   folding assembly. The SMLE rear sight remains a plain V-notch leaf/ear
   assembly without the finer MkIII tangent-leaf/windage detail close to the
   eye; its ADS is clear and readable but less distinctive than the real sight.
4. **Brass is still slightly bright** on the Mills top plug in direct key
   light (reads more polished than tarnished field brass on the grenade);
   the rifle stock disc is acceptably muted.
5. **Mills segmentation is clean/regular.** Real castings have slightly
   irregular panel depths, rounded groove roots and casting parting lines; the
   scripted panels read a little like uniformly bevelled tiles in extreme
   close-up (`mills_no5/inspect_close.png`, `lever_detail.png`).
6. **Sling is a single sagging strap with simplified hardware.** It has a
   brass buckle frame, keepers and stitched-over overlay, but no stitch
   perforations, roller buckle or realistic soft-body drape; it sits beside
   the stock rather than fully conforming. It should be hidden or re-posed in
   first person to avoid hand intersection.
7. **Wear is procedural, not art-directed per surface.** Edge wear, grime and
   mud are driven by pointiness/AO/noise. They look believable at side/3-quarter
   distance, but there is no authored story of specific handling wear (e.g.
   bolt-handle polish, muzzle carbon, magazine-well scuffing).
8. **World LOD decimation artifacts.** The SMLE world LOD magazine and trigger
   guard deform slightly under uniform collapse decimation; for dropped-gun
   viewing at >10 m this is acceptable, but a hand-built world LOD or
   per-node ratio floors would improve it if world guns get close camera time.
9. **No animation/arms/in-mission validation yet.** The probe is a neutral
   studio with no arms, no mission overcast/rain/mud lighting, no reflection
   probe tuning inside the trench scene, and no blind-reviewer Gate 1 test.
   Frame time/draw-call/VRAM numbers in mission are not measured here; only
   asset-level budgets (tris, slots, pixels, bytes) are validated.

## What remains for Gate 1 / Gate 2 (and later)

- **Integration**: loader/registry changes for WW1 GLBs, `ORMMaterial3D`
  binding, per-weapon reflection source (sky/ReflectionProbe) under mission
  overcast lighting, LOD `visibility_range` setup (LOD0 → LOD1 → world) and
  first-person `Sling` hiding or re-pose. None of this is in this branch.
- **Gate 2 hero benchmark (SMLE)**: 1080p in-mission review at hip, ADS,
  reload, inspect and dropped/world; needs dedicated rigged FP arms (8-12k
  tris), hand poses/IK aligned to `right_hand_grip`/`left_hand_grip`/
  `bolt_handle`, bolt-cycle and magazine reload timelines (pure-rules timing),
  and a proper dark blued/overcast lighting calibration.
- **Art polish before scaling**: high-poly/bake pass for stamped markings,
  checkering, knurling, sight graduations, cast-in grenade detail; authored
  wear layers (bolt-handle polish, muzzle carbon, grip wear); hand-built world
  LODs or per-node decimation clamps; finer Lange Visier range markings and
  separate slider/leaf animation or flip-up states if the Feel Lab needs them;
  finer SMLE rear-sight detail; leather sling drape/strips.
- **Roster**: remaining slice weapons (Webley Mk VI, Luger P08, Lewis Gun,
  MG08/15, Stielhandgranate M1917, Pattern 1907 bayonet, trench club) reuse
  this pipeline/contract.
- **Performance validation**: `perf_probe` station sweep in-mission on the
  GTX 1070 Ti at 1920x1080 High; weapon-only draw counts here are 7-8 mesh
  nodes sharing 1 material per LOD0 rifle (Mills: 3 nodes).

## Regeneration and validation commands

```bash
# 1. Fetch pinned CC0 sources (cached outside repo, default %TEMP%/opencode/ww1_art_cache)
python tools/ww1_art/fetch_cc0_textures.py

# 2. Build all weapons (Blender 4.2.9 LTS, headless; ~8 minutes CPU bake)
"C:\Users\Andrew\.cache\janus-tools\blender-4.2.9-windows-x64\blender.exe" --background \
    --python tools/ww1_art/build_weapons.py -- --out game/assets/ww1/weapons --only smle_no1_mk3 gewehr_98 mills_no5

# 3. Validate budgets, node/socket contract, textures, bounds, hashes (stdlib Python)
python tools/ww1_art/validate_assets.py

# 4. Render Godot 4.8 Forward+ probes outside the repo (27 PNGs per resolution)
python tools/ww1_art/render_probe.py --res 1920x1080
python tools/ww1_art/render_probe.py --res 1600x900

# 5. Compose contact sheets and verify reports/parity/content programmatically
python tools/ww1_art/render_probe.py --sheets
python tools/ww1_art/render_probe.py --verify
```

`validate_assets.py` reports `PASS weapon asset validation` with: SMLE
LOD0/LOD1/world 26,752 / 9,546 / 2,520 tris, G98 29,928 / 10,178 / 2,668,
Mills 8,116 / 4,198 / 1,498; 1 material slot per LOD; textures 2048/1024/512
px for rifles and 1024/512/512 px for Mills; total package 31.00 MB.
`render_probe.py --verify` reports `VERIFY PASS` (27 PNGs at 1600x900, 27 PNGs
at 1920x1080, identical shot sets = 54 screenshots, 5 contact sheets at
2560x1440, ADS sight-line clear for both rifles at both resolutions: SMLE
hits=0 clearance 1.253 mm blade 4.08/4.90 px; G98 hits=0 clearance 1.208 mm
blade 3.53/4.23 px). `python tools/dev.py verify` also passes after adding
these scripts/assets.
