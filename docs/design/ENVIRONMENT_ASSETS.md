# Environment Assets - Provenance, Budget and World Dressing

> **Next-era note:** This document describes the current WW2 playtest build.
> Binding WW1 next-era approach/quality/LOD standards live in
> [`WW1_QUALITY_STANDARDS.md`](WW1_QUALITY_STANDARDS.md) and
> [`NEXT_ERA_CARRYOVER.md`](NEXT_ERA_CARRYOVER.md).


**Status:** Implemented (local CC0 assets + in-engine world/landscape pass)
**Date:** 2026-12-26
**Related:** `docs/design/UNIFIED_ART_STYLE.md`, `docs/design/GRAPHICS_TARGET.md`,
`game/assets/environment/manifests/environment_assets.json`,
`game/src/ui/world_asset_library.gd`, `game/src/content/environment_assets.py`

## Source and License

- **Source:** Poly Haven (<https://polyhaven.com>, public API
  `https://api.polyhaven.com/files/<id>`).
- **License:** every texture set and model is **CC0 1.0 Universal**
  (`CC0-1.0`). Attribution is not required; credit, source URLs, authors,
  per-file byte sizes and SHA-256 hashes are recorded in
  `game/assets/environment/manifests/environment_assets.json` and
  `game/assets/environment/LICENSE.txt`.
- **Runtime independence:** all files are committed locally under
  `game/assets/environment/`. Nothing downloads at runtime; there is no paid
  service, account, cloud storage, telemetry or new runtime dependency.

## Texture Sets (14 roles, 1K, 70 files + manifests)

Each role ships `albedo` (Diffuse JPG), `normal` (OpenGL JPG), `roughness`
(Rough JPG), `ao` (AO JPG) and `metallic` (Poly Haven ARM JPG: R=AO, G=rough,
B=metal, sampled in blue channel for StandardMaterial3D metallic texture).

| Role | Poly Haven ID | Local directory |
|------|---------------|-----------------|
| grass | `grass_ground` | `textures/grass_ground/` |
| forest_floor | `forrest_ground_03` | `textures/forrest_ground_03/` |
| mud | `brown_mud_02` | `textures/brown_mud_02/` |
| dirt | `dirt_floor` | `textures/dirt_floor/` |
| rock | `rock_face` | `textures/rock_face/` |
| gravel | `gravel_floor` | `textures/gravel_floor/` |
| cobble | `cobblestone_floor_05` | `textures/cobblestone_floor_05/` |
| plaster | `worn_cracked_plaster` | `textures/worn_cracked_plaster/` |
| brick | `brick_wall_02` | `textures/brick_wall_02/` |
| roof | `roof_slates_02` | `textures/roof_slates_02/` |
| wood | `weathered_planks` | `textures/weathered_planks/` |
| metal | `worn_corrugated_iron` | `textures/worn_corrugated_iron/` |
| concrete | `concrete_wall_005` | `textures/concrete_wall_005/` |
| fabric | `hessian_380` | `textures/hessian_380/` |

## 3D Models (18 CC0 glTF 1K assets)

Models are stored as original Poly Haven `.gltf` + `.bin` + 1K JPG textures
under `game/assets/environment/models/<id>/`. `WorldAssetLibrary.model_mesh()`
loads the glTF, selects the largest complete variant (`assembly: "largest"`)
or merges all sub-parts (`assembly: "merge"`), normalizes the mesh to a
real-world `target_height_m` with its base at y=0 and XZ centred, applies a
subtle palette tint, and caches a single multi-surface `ArrayMesh` for
`MultiMesh` instancing.

| Model ID | Category | Target height | Collider | Assembly | Use |
|----------|----------|---------------|----------|----------|-----|
| `fir_sapling` | tree | 5.6 m | cylinder | largest | collidable tree scatter (all sectors, dense woodland belt) |
| `fern_02` | fern | 0.55 m | none | largest | woodland understory |
| `nettle_plant` | shrub | 0.75 m | none | largest | verges/understory |
| `grass_bermuda_01` | grass_clump | 0.42 m | none | largest | field/meadow clumps |
| `moss_01` | ground_cover | 0.16 m | none | merge | woodland/field ground cover |
| `shrub_02` | shrub | 1.55 m | none | largest | hedgerow/field weeds |
| `shrub_04` | shrub | 0.65 m | none | largest | low undergrowth |
| `rock_07` | rock | 0.85 m | box | largest | scattered rocks |
| `rock_09` | rock | 0.55 m | box | largest | scattered angular rocks |
| `boulder_01` | boulder | 1.75 m | box | largest | hero boulders |
| `dead_tree_trunk_02` | deadwood | 0.75 m | box | largest | fallen logs |
| `dry_branches_medium_01` | deadwood | 0.55 m | none | largest | loose branches |
| `old_military_crate` | crate | 0.34 m | box | merge | supply/strongpoint crate pair |
| `wooden_crate_02` | crate | 0.72 m | box | merge | long wooden crate |
| `wine_barrel_01` | barrel | 1.02 m | cylinder | merge | wooden barrel |
| `Lantern_01` | lantern | 0.45 m | none | merge | small scatter lantern |
| `ammo_box` | crate | 0.30 m | box | merge | small ammo crate |
| `wooden_ladder` | prop | 2.2 m | box | largest | depot/strongpoint ladder |

## Budget and Validation

- **Committed manifest total:** 112,780,858 bytes (~107.6 MiB) across 14
  texture sets and 18 models; committed budget cap is 157,286,400 bytes
  (150 MiB, below the 200 MiB ceiling). Per-file cap 32 MiB, texture
  resolution 1K (max 1024).
- **Validator:** `game/src/content/environment_assets.py` validates the
  manifest schema, CC0/permissive license policy, source URLs/authors, local
  paths confined under `game/assets/environment/`, file existence, byte size,
  SHA-256, JPEG/PNG magic (rejects HTML error pages), glTF JSON structure,
  file-list/directory exactness, duplicate paths, palette/theme/world-role
  mappings and the byte budget. `tools/validate_content.py` and
  `python tools/dev.py verify` run it.
- **Tests:** `game/tests/unit/content/test_environment_assets.py` (manifest
  fixtures + every failure branch + committed manifest) and
  `tests/unit/environment_assets_test.gd` (imports, map completeness, model
  normalization/fallback, terrain/material wiring, building/density/physics
  clearance, manual physics-space ray checks).
- **Fallback rules:** if the manifest, a texture map, a glTF model or a
  collider shape is missing, `WorldAssetLibrary` returns null / incomplete map
  sets; mission material helpers fall back to the existing generated
  `game/assets/textures/*.png` procedural maps and procedural model meshes, and
  scatter/buildings simply omit missing models without failing mission boot.

## World Integration

### Terrain and materials
- `game/shaders/terrain_ground.gdshader` blends grass, forest floor, mud, dirt
  and triplanar rock PBR maps by macro noise/slope with wetness, puddle sheen,
  AO and distance tint; generated maps remain the fallback path. Terrain/
  ground-patch tints are lifted toward neutral so real photo albedo drives the
  look while retaining palette weather modulation.
- `mission.gd` routes world material recipes (`plaster`, `brick`, `concrete`,
  `roof`, `wood`, `metal`, `rock`, `sandbag`/`fabric`, `earth`, `charred`),
  ground patch materials (`ground_grass`, `ground_mud`, `ground_dirt`,
  `ground_gravel`, `ground_cobble`) and water to the local CC0 maps where
  available; modular building shells/furniture use triplanar world-mapped
  materials so texel density stays consistent without UV stretching.
- Overcast fog banks are lighter (0.008-0.035 density vs old 0.02-0.09),
  height fog density reduced to 0.006 and volumetric fog densities tuned to
  0.00055-0.0009 (within the tested 0.0004-0.01 envelope) so nearby terrain,
  foliage and building materials read clearly while distant haze remains.
- `overcast_sky.gdshader` remains procedural (weather-driven) but narrows the
  horizon cloud projection band to reduce stretched cloud seams.

### Dense collidable scatter (235 solid static bodies + 5 non-colliding MultiMesh layers; pre-2 km baseline)
Applied across the 1 km map and each of the four sectors at the time; superseded by the 2 km section below with
deterministic seeds, road/water/key-point avoidance and spacing:

| Model | Count | Collision |
|-------|-------|-----------|
| `fir_sapling` | 53 | CylinderShape trunk (r≈0.34 m, h≈3.25 m * scale), layer 1/mask 1 |
| `rock_07` | 54 | BoxShape (scaled mesh AABB, 0.86/0.92) |
| `rock_09` | 44 | BoxShape |
| `boulder_01` | 12 | BoxShape |
| `dead_tree_trunk_02` | 10 | BoxShape |
| `old_military_crate` | 16 | BoxShape |
| `wooden_crate_02` | 14 | BoxShape |
| `wine_barrel_01` | 18 | CylinderShape |
| `ammo_box` | 10 | BoxShape |
| `wooden_ladder` | 4 | BoxShape |
| **Total solid colliders** | **235** | all direct `EnvSolid_*` StaticBody3D children |

- Non-colliding decorative MultiMesh layers (visual only): `EnvTrees` 53,
  `EnvFerns` 95, `EnvNettles` 64-65, `EnvGrassClumps` 124, `EnvMoss` 70,
  `EnvShrubs` 64, `EnvUndergrowth` 64, `EnvBranches` 24, `EnvLanterns` 4.
- Existing procedural scatter was reduced to make budget room: GrassScatter
  720->320, RockScatter 140->70, BushScatter 120->60. Total MultiMesh
  instances 3166-3167 (cap 3300); direct world children 712-724;
  `StaticBody + child` score well under the 1600 graph budget.
- All solid scatter bodies sit on terrain height with `collision_layer=1`,
  `collision_mask=1` and one shared primitive shape (no per-instance trimesh);
  player/enemy `CharacterBody3D` and projectile/LOS default ray masks all
  interact with layer 1.
- Sector themes: village/farmstead add more trees/ferns/nettles/shrubs;
  strongpoint adds rock/boulder/deadwood density; depot adds crates, barrels,
  ammo boxes and ladders; all sectors get shared global scatter across fields.

### Enterable buildings and interiors (12 across 4 sectors, 3 per active sector; pre-2 km baseline, expanded to 41 below)
Built by `_build_sector_buildings()` from the sector's `site_profile` after
its existing site props are placed (placement checks roads, water, key zones,
terrain flatness and existing static obstacles including scatter colliders):

| Sector profile | Enterable buildings (type, collision shapes, furniture, rooms, windows) |
|----------------|--------------------------------------------------------------------------|
| village (Sainte-Colombe) | farmhouse (41, 13, 2 rooms, 6 windows), barn_shed (34, 11, 1, 5), stone_ruin (21, 6, 1, 2) |
| strongpoint (Hill 214) | bunker_room (30, 7, 1, 5 firing slits), stone_ruin (21, 6, 1, 2), timber_shed (26, 5, 1, 4) |
| depot (Vire rail siding) | warehouse (45, 13, 1, 8), gatehouse (29, 7, 1, 5), timber_shed (26, 5, 1, 4) |
| farmstead (Marais woodland) | farmhouse (41, 13, 2, 6), barn_shed (34, 11, 1, 5), woodland_shed (18, 6, 1, 1) |

- One `StaticBody3D` per building (layer 1 / mask 1) holds all wall, floor,
  ceiling/roof, ramp and interior furniture collision boxes (shared primitive
  shapes; 18-45 per building; 77-100 per active sector; 366 total when all
  four sectors are streamed).
- Doorways are 1.35-2.2 m wide and 2.2-2.8 m high (player capsule 0.8 m x 1.6 m
  with >0.25 m side margin and >0.45 m head margin). Each building has a
  graded floor slab above terrain and a walkable ramp (1.8-4.4 m long, <20°
  typical) flush with the threshold; no doors/hatches block openings (open
  doorways, no fake interaction).
- Window openings are real gaps in walls (collision and visuals) with timber
  trim; firing slits on the bunker. Interiors have a warm practical OmniLight,
  a hanging lamp visual, wood/concrete/plaster triplanar materials, and
  collidable furniture: table/bench/shelf/stove/bunk/hay-bale assemblies plus
  Poly Haven crates/barrels/ammo boxes/rocks. Farmhouses have an interior
  partition wall with a passable doorway into a back room.
- Interior shelter read: rooms are lit so the player can see inside from the
  doorway and windows; roofs/ceilings block upward exit; walls block all sides
  except openings.

### Physics and traversal verification
- Layers/masks: all building and scatter static bodies use default layer 1;
  player/enemies `CharacterBody3D` (default mask 1) collide with them;
  projectile `_projectile_world_query()` and enemy LOS raycasts use default
  masks (all layers) so walls/props block bullets and sight.
- Committed synchronous tests (`environment_assets_test.gd`): collider/box
  counts, layer/mask values, doorway capsule-envelope point tests across
  width/height, solid wall/floor/ceiling point hits, analytic clear path from
  outside through the doorway to interior/back room vs blocked flank path,
  furniture collider presence, key-point/scatter clearance, density per
  sector and graph/MultiMesh budgets; plus manual `PhysicsServer3D` ray checks
  in an isolated space.
- Engine probe (temporary, not committed): a grounded `CharacterBody3D`
  capsule (r=0.4, h=1.6) spawned outside the village farmhouse walked up the
  ramp, through the doorway, and settled inside on the floor
  (`inside=true`, `on_floor=true`, local z=2.45 vs wall at 3.2); side-wall
  approaches stopped at local x=±4.81 against the wall at 4.30 (radius 0.4 +
  wall half-thickness 0.11), and a barrel collider blocked the capsule.
  Forward+ probes captured exteriors, interiors and dense dressing views.

## Known Limits / Remaining Work

- The procedural OBJ buildings/site landmarks remain as supporting set pieces
  (now using the shared PBR maps) alongside the 12 new enterable buildings;
  they are still solid-block colliders, not enterable.
- Hinged doors/hatches, looting containers, destructible walls/furniture,
  navmesh/pathfinding for enemies through doorways (enemies use direct
  steering collision) and multi-level stairs/upper floors are not implemented.
- Terrain/ground overlay patches now conform to the mesh-sampled terrain and use
  vertex-alpha shader feathering (`ground_patch.gdshader`) with soft falloff, so
  hard rectangular seams are removed; a true runtime terrain splat/alpha layer
  (fully organic per-pixel field borders) is still not implemented.
- Sky remains a procedural overcast shader (no HDRI); cloud projection seams
  are reduced near the horizon but not fully eliminated.
- Manual full-mission GPU performance profiling on the reference GTX 1070 Ti
  (all four sectors streamed, peak battle FX) and manual UI/visual QA remain
  pending; only local Forward+ smoke screenshots/probes were run.

## Combined Battlefield and Character Integration (2026-12-26)

- The environment pass is merged with the rigged-character and living-battlefield
  passes. Mission and ambient battlefield actors render rigged `CharacterActor`
  visuals through `_build_character_visual`; legacy modular characters remain the
  fallback.
- World buildings/props stay physically real for all systems: player/enemy capsules
  and projectile/LOS raycasts use static layer 1, and garrison/ambient actor spawn
  points are resolved through `mission.find_clear_actor_spawn` so they cannot
  materialize inside an enterable building or solid prop. The combined clearance
  guard is `test_resolved_mission_spawns_clear_of_enterable_buildings_and_solids`
  in `tests/unit/environment_assets_test.gd`.
- Combined verification at the time of the environment-assets slice:
  GDScript 338 tests / 38 files; Python 573 tests (current truth-pass baseline:
  GDScript 448 / 55 files; Python 639; see `docs/context/CURRENT_STATE.md`);
  branch coverage gate passes (>=95%).


---

## 2 km Battlefield Expansion (2026-12-27)

- The shared map is now ~2048 m x 2048 m playable (`half_extent = 1024`,
  `ground_size = 2052`, outer visual extent 1536 m half-extent at 32 m step).
- **Dense collidable scatter:** **667 solid `EnvSolid_*` StaticBody3D colliders**
  across all four big POIs and rural map (trees, rocks/angles, boulders, deadwood,
  crates/barrels/ammo/ladders) plus full-Map scatter:
  non-colliding foliage/undergrowth MultiMesh (~2,700 instances across ferns,
  nettles, grass clumps, moss, shrubs, branches) and base crops (2,050), field
  boundary hedgerows (498), distant forest (360), perimeter treeline (520), pond
  reeds (160), ground grass/rock/bush (1,960) and depot rail sleepers (384).
  Six deterministic rural detail MultiMesh layers add bocage hedgerows (150),
  tree-line pines (70), orchard bushes (27), stone walls (50), fences (45) and
  telegraph poles (48) plus colliding checkpoint/wreck/ruin/farm clusters.
  Total MultiMesh instances **8,562-8,946 <= 9,000 cap**; active world static +
  direct-child graph score up to ~2,703 <= 3,000 budget. Signed 150 m nearby
  collidable floor (>=24 per site) and key-point/road/water clearance are tested.
- **Surface conformance and water:** terrain grounding uses mesh-sampled
  `TerrainHeight` matching the rendered/collision 16 m triangles; pond/creek carve
  protection prevents overlapping site pads from raising the basin; fields, mud
  patches, craters, puddles, site pads and the merged road network conform with
  feathered vertex-alpha `ground_patch.gdshader` overlays and junction caps; pond
  water uses a depth-faded shoreline mesh and calmer non-grid ripple shading.
- **Enterable buildings/interiors expanded:** 10-11 per active/streamed POI (41
  placed across the four sectors): church with collidable bell tower/spire and
  church interior, townhouses, stone houses, casemates, command post, large
  warehouses, station, engine shed, stone farmhouses, large barns and orchard
  cottages, plus existing farmhouse/barn/ruin/bunker/shed types. Same
  one-StaticBody3D-per-building pattern with primitive box/cylinder colliders,
  door ramps, windows, lights, dimension-aware furniture and tested clear
  doorway/back-room paths.
- **Procedural landmarks:** cobbled town square with fountain, market stalls and
  walled crossroads hamlet + six outlying hamlets, large battery complex with
  observation tower/trenches/gun pits, rail yard with parallel tracks, platform
  canopy, water tower, signals, locomotive/wagon hulks, stone causeway bridges at
  road/creek crossings with collidable decks/ramps, orchard grid rows, and bocage
  rings around each POI.
- **Terrain/scale:** deterministic `TerrainHeight` (Python/GDScript parity,
  33-case fixture) expanded to 20 hills, 6 depressions, 83 pads, 16 m mesh cells
  (32,768-triangle cached playable mesh + trimesh), 3072 m outer heightfield and
  3800 m camera far plane. Manifest asset counts/paths/hashes are unchanged
  (14 CC0 PBR texture sets / 18 CC0 glTF models, 112.8 MB <= 150 MiB budget);
  sector_theme labels/density strings updated for the historical POIs.

## Map Liveliness, Authored Story Clusters and Ambient Visual Life (2026-12-27)

- **Authored landmark data:** `game/data/maps.json` gains 56 validated
  `landmarks` entries (`id`, `kind`, `[x, z]`, `yaw`) across 16 story kinds
  (`checkpoint`, `field_kitchen`, `aid_post`, `supply_dump`, `mortar_pit`,
  `aa_post`, `artillery_pit`, `bivouac`, `farmstead`, `ruined_farm`,
  `glider_wreck`, `convoy`, `roadside_shrine`, `bocage_gate`,
  `dugout_trench`, `wreck_truck`). They are authored along the four hub-to-POI
  route legs, main N-S/E-W roads, outer connectors, all six hamlets, the
  crossroads outer ring, POI outskirts and field interiors. `loaders.py`
  validates landmark schema/ids/kinds/bounds/yaw; `MissionLayout.resolve_map`
  resolves them for runtime; `MapLivelinessRules` holds kind footprints, flag/
  sentry anchors and deterministic patrol/pose sampling.
- **Merged low-poly dressing (`map_liveliness_builder.gd`):** every cluster is
  built as local merged geometry per surface paint using cached triplanar PBR
  materials (wood, fabric/canvas/sandbag, metal, stone/rock, brick, plaster,
  earth/charred) with tint strength 0.26 so painted canvas/olive/khaki materials
  stay muted; no new external assets or MultiMesh instances are added. Each
  cluster emits one `ArrayMesh` (5-12 surfaces, 216-1,058 triangles; 496
  surfaces / 32,084 triangles across 56 clusters), primitive box/cylinder
  colliders (3-11 per cluster; 322 total) and a small terrain-conforming
  feathered dirt ground patch (`ClusterGround_*`) under a single
  `MapLiveliness` root (`StaticBody3D` clusters nested beneath it, so graph
  score grows by one direct child). Placement is deterministic/identical across
  missions, grounded on sampled `height_at`, and clears roads, pond/creek,
  slopes >18 deg, gameplay/static obstacle zones and other clusters; landmark
  footprint zones are also excluded from field crops/boundaries, ground scatter,
  environment scatter, rural density layers and actor spawn zones.
- **Ambient visual life:** 4 two-soldier patrol pairs (8 soldiers) walk
  deterministic ping-pong routes on village/hill/depot/farm country road verges
  (pure `patrol_sample`; active within 245 m, hidden and frozen far away); 12
  sentries with bounded sway stand at checkpoints/trenches/mortar/AA/artillery
  posts (190 m gate); 17 animated flags/banners hang from checkpoint/kitchen/
  aid-post/bivouac/supply-dump poles (cap 18); 16 lightweight smoke emitters
  (<=16 particles each; kitchens/bivouacs/ruined farms/wrecks/glider; all-node
  particle total max 834 <=1,200); 18 flickering fire glow billboards; 8
  shadowless distance-gated practical OmniLights (cap 8); 2 added 5-bird flocks
  (10 birds; 19 total with the existing flock). Figures are purely visual: no
  physics bodies, no `_enemies`/`BattlefieldRules` membership and no network
  state/snapshots; they reuse the existing authored soldier mesh with
  distance/visibility culling and simple bob/turn animation.
- **Budgets after liveliness pass:** MultiMesh 8,562-8,946 <=9,000; MultiMesh
  triangles ~3.34M <=4M; shadow MultiMesh triangles 120,288 <=250k; graph max
  ~2,703 <=3,000; 667 EnvSolid colliders (650-720); direct children 1,590-1,651
  (<2,000); lights 32-35 total; all-node particles max 834 <=1,200.
- **Tests/probes:** `tests/unit/map_liveliness_test.gd` (5 tests),
  `game/tests/integration/content/test_maps_missions_validation.py` landmark
  validation/coverage tests, existing map grounding/performance/site/realism
  tests updated expectations stayed green. Local Forward+ 1600x900 before/after
  probes covered all 4 POIs (overview/approach/interior), crossroads, hamlets,
  rural routes/gaps, fields, pond/creek/bridge and all 56 landmark closeups
  (temporary, not committed).
- **Known limits:** cluster geometry (trucks, glider, tents, artillery, guns,
  rubble, buildings) is lightweight low-poly procedural work rather than
  scanned/hero assets; sentries/patrols carry the full multi-surface ~15k-tri
  soldier mesh (culled by distance/range) and have no skeletal walk/idle clips;
  ambient figures are non-interactive/visual-only; no livestock/aircraft/moving
  glider; manual reference-GPU 1080p visual/performance soak QA remains pending.