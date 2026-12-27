# ADR-0006: Shared 1 km open-world battlefield with multiple mission sectors

**Status:** Approved (amends ADR-0003 section 2 map/layout scope; V1 mission count remains 4)
**Date:** 2026-12-26
**Owner:** Repo contributors (V1 content / map slice)
**Related backlog:** V1-004, V1-018, V1-022, V1-025, V1-029, V1-060, V1-065

## Context

ADR-0003 locked V1 at four WWII missions across three data-defined map/layout
variants. The first playable implementation used a single shared 120 m flat
battlefield with one hardcoded village/strongpoint/extraction composition, so
every contract played at the same coordinates. The direct user request is for
the map to feel more open world: one large shared map that can stage multiple
different missions at different places on the same battlefield, with each
sector/approach/atmosphere/enemy layout feeling distinct.

The user initially explored PUBG-scale footprints (4-8 km) and then explicitly
settled the slice target at **about 1 km x 1 km**: big enough that missions
happen hundreds of metres apart on one contiguous shared map, dense enough to
dress with the current deterministic procedural asset set, and fast enough for
headless CI and developer tests without a streaming engine.

## Decision

### 1. One shared 1 km x 1 km map

- `game/data/maps.json` defines the single shared WWII map
  `wwii_shared_front` ("Normandy Crossroads"):
  - **Playable footprint:** `1024 m x 1024 m` (`half_extent = 512 m`,
    `ground_size = 1028 m`), full-map collision/perimeter boundary at the
    +-512 m square (no old +-60 m arena wall). The playable interior is no
    longer flat: it is a deterministic **authored + procedural elevation
    heightfield** (`elevation` object in `maps.json`, 8 m mesh cells cached
    across missions) with rolling relief, a 20 m central ridge/hill under the
    strongpoint, a slight village rise, an elevated flat rail-depot yard with
    surrounding embankment banks, a woodland/farmstead terrace, a broad
    lowland valley around the pond/creek with carved pond basin and creek
    channel, locally graded road corridors, and smooth flat pads for every
    site/staging/objective/extraction/spawn anchor. Playable surface heights
    span roughly **-3.7 m to +29.4 m**; sector center heights are village
    +9.57 m, strongpoint +22.24 m, depot +11.52 m, woodland +5.48 m (pond
    basin floor -1.99 m, water level -0.58 m). Authored control points:
    8 hills, 2 depressions (creek meadow / east lowland), 5 explicit pads
    (crossroads, village farm, strongpoint lane, depot rail yard, woodland
    bridge), water-carve parameters and per-anchor derived pads (58 pads
    total). `max_grade_degrees = 34` is validated against hills, banks,
    anchors, road routes and sampled terrain; local slope sampling peaks
    around ~31-33 deg on short shoulder transitions, safely inside the 46 deg
    movement floor limit. Legacy maps without an `elevation` object remain
    valid and resolve as flat fallback terrain.
  - **Lower-detail outer visual heightfield:** `outer_terrain_extent = 768 m`
    (`1536 m x 1536 m`, `outer_terrain_step = 16 m` heightfield mesh with
    deterministic ridges, a trimesh collision body, horizon landmark
    silhouettes, horizon smoke columns, ridge forest, haze banks and searchlight
    beams) beyond the playable boundary. It now samples the playable height at
    the +-512 m boundary and blends continuously into outer ridges (with a
    small skirt under the playable mesh to avoid z-fighting), so there is no
    cliff seam at the map edge.
  - **Shared features:** 24 dirt road segments linking four sectors to the
    central crossroads and around the map, 16 field patches, 14 mud patches,
    20 craters, 16 puddles, a pond/creek water feature, and crossroad route
    signage listing all four sectors and distances. Roads, field/mud patches,
    craters, puddles, pond banks, creek ribbons, rails, shoulder banks and
    scatter conform to the sampled heightfield; gameplay positions, props,
    markers, lamps, flags, fires, smoke, spawns and corpses sit on it.
- Dimensions and all layout/elevation positions are data-driven in
  `maps.json`; the Godot runtime resolves them through `ContentService` +
  `MissionLayout` + `TerrainHeight` and keeps a legacy 120 m fallback for
  missing content (`MissionLayout.fallback_legacy` plus standalone legacy
  mission records with no map/site fields). `TerrainHeight` in
  `game/src/rules/terrain_height.gd` mirrors the Python validator's
  `TerrainHeight` in `game/src/content/loaders.py`; the shared parity fixture
  `game/tests/parity/terrain_height_cases.json` guards deterministic heights
  across both implementations.

### 2. Four data-defined mission sectors on the shared map

`maps.json` defines four sites across the map, each with its own staging,
insertion points, objective anchors, extraction, enemy/reinforcement spawn
points, dressing profile and landmark name:

| Site ID | Name | Approx. center (m) | Radius | Profile |
|---|---|---|---|---|
| `village_outskirts` | Sainte-Colombe Village | (-330, 291) | 202 m | village / chapel square & orchard farm |
| `hill_strongpoint` | Hill 214 Strongpoint | (-73, -347) | 202 m | bunker, trenches, wire, watchtower |
| `supply_depot` | Vire Rail Siding Depot | (347, -314) | 190 m | warehouses, rail siding, artillery park |
| `woodland_bridge` | Marais Farmstead & Woodland Bridge | (319, 314) | 196 m | farmstead, woodland belt, creek bridge |

Missions bind to exactly one map + site and carry their own weather,
setting, objective descriptions, enemy composition and time-of-day in
`game/data/missions.json`:

| Mission ID | Name | Site | Weather |
|---|---|---|---|
| `wwii_patrol` | Patrol Sweep | village_outskirts | overcast_dawn |
| `wwii_strongpoint` | Strongpoint Raid | hill_strongpoint | mud_rain |
| `wwii_supply_raid` | Supply Raid | supply_depot | dusk_ember |
| `wwii_woodland_ambush` | Woodland Bridge Ambush | woodland_bridge | misty_dawn |

No two missions may bind the same `(map_id, site_id)`, and content validation
also rejects duplicate `(map, weather, objective_template, enemy_ids)`
compositions. Each mission's insertion, objective positions, extraction,
enemy composition/spawns, reinforcement spawns, weather and routing differ.
The four sectors are separated by roughly 420-910 m; missions still insert
into their own local staging area and play out locally on foot. This slice
keeps the existing `capture`/`eliminate`/`extract` objective kinds but varies
target locations, descriptions, enemy counts/compositions, and site dressing;
additional objective kinds from ADR-0003 remain deferred and are not claimed
as implemented.

### 3. Runtime world/site resolution and lightweight streaming

- `ContentService` loads `maps.json` and resolves map/site/mission layout.
- `mission.gd` builds the shared terrain/roads/fields/water/horizon view once
  per mission scene, builds the **active mission sector** with full site
  dressing (staging cluster, profile buildings/cover, objective approach
  clusters, extraction dressing, local fire/smoke/lamps), `_build_objectives`,
  `_build_extraction`, `_build_enemies`, `_build_players` and `_build_site_*`
  all ground themselves on `TerrainHeight.height_at(x, z)`. The playable
  terrain is a single deterministic 8 m heightfield `ArrayMesh`
  (`PlayableTerrain`, 128 x 128 cells / 32,768 triangles) with a cached
  `ConcavePolygonShape3D` trimesh body (`PlayableTerrainBody`) covering the
  full +-512 m square, plus 32 terrain-following boundary wall segments.
  Terrain-compatible ground overlays (roads/fields/mud/craters/puddles/pond/
  creek/rails) are built as conforming sub-meshes with grid-derived normals;
  pond water uses the carved basin level and the creek ribbon follows the
  carved channel. Player/enemy spawns drop from terrain+lift through gravity
  and CharacterBody3D slope/foot-snap settings; enemy/reinforcement contact and
  ranged paths use the same collision height.
- The other three sectors are built as **sparse low-detail landmarks**
  (`RemoteSite_<id>` nodes with a few non-blocking signature models plus a
  labelled staging flag) plus the shared road/field/creek/horizon
  composition. When the player comes within `SITE_STREAM_RADIUS = 420 m` of a
  remote sector centre, `_update_world_streaming()` upgrades that sector to
  full deterministic dressing (once, host-safe static world; no network
  protocol changes). This keeps startup/node cost bounded while remote sites
  remain visible, labelled, explorable landmarks.
- Enemies/reinforcements exist only in the active sector. Other sectors stay
  non-hostile scenery/backdrop, so enemies never rush from distant sectors
  and the mission's objective state is driven by the active site.
- Terrain uses one deterministic heightfield mesh for the outer 1.5 km vista
  (cached by dimensions across mission instances) instead of chunk streaming;
  full kilometre/PUBG-scale streaming, LOD chunks, vehicles, enterable
  buildings/cities, and additional missions/eras remain future scope.

### 4. Schema, validation, and tests

- `maps.json` schema: map `id`, `era`, `name`, `description`, `half_extent`,
  `ground_size`, `outer_terrain_extent`, `outer_terrain_step`, optional
  `elevation` (`cell_size`, `base_height`, `max_grade_degrees`, `rolling`,
  `hills`, `depressions`, `water_carve`, `pads`, `pad_radii`,
  `pad_falloff_factor`), `crossroads`, `roads`, `fields`, `mud_patches`,
  `craters`, `puddles`, `water` (pond/creek), and `sites` keyed by site id.
  Each site requires `id`, `name`, `landmark`, `description`, `setting`,
  `profile` (`village`/`strongpoint`/`depot`/`farmstead`), `center`, `radius`,
  `staging_center`, `staging_label`, `insertion`, `objectives`, `extraction`,
  `enemy_spawns`, `reinforcement_spawns`.
- `missions.json` stays backward-compatible for standalone legacy records
  (`objective_template`/`enemy_ids` still required) and adds `map_id`,
  `site_id`, `weather`, `time_of_day`, `setting`, `objective_descriptions`.
- Python loaders (`game/src/content/loaders.py`) validate maps, positions in
  bounds, site radius containment, water clearance, non-overlapping site
  sectors, mission-map/site references, era/enemy cross-references,
  weather/objective/enemy-spawn constraints, unique site binding, duplicate
  compositions, optional legacy standalone missions, and elevation data when
  present (finite/in-range numeric parameters, hill/depression/pad bounds and
  ids, analytic slope grades, site-anchor flat pad coverage and grades, road
  corridor grades, sampled grid heights/slopes, and non-flat relief range).
  `tools/validate_content.py` reports `maps=1, missions=4`. No JSON Schema
  files are added (still deferred).
- GDScript runtime uses the same JSON via `ContentService`, `MissionLayout`
  (resolved elevation metadata), `TerrainHeight` (deterministic height sampler
  mirrored with Python) and a pure-data `_site_prop_allowed` guard that keeps
  all authored key sites (staging/insertion/objective/extraction/enemy/
  reinforcement) clear of site props, roads and water.

### 5. Scope and non-goals confirmed

- This supersedes the "3 data-defined map/layout variants" wording in
  ADR-0003 section 2: V1 now has **4 distinct missions on 1 shared ~1 km map
  with 4 data-defined mission sectors/POIs** (the sectors act as the layout
  variants). All other ADR-0003 decisions (WWII only, 5 weapons, 5 enemy/ally
  archetypes, 4 classes, LAN co-op 1 host + 6 clients, local saves, $0, 60 fps
  target, realism bar) remain unchanged.
- Explicitly deferred: PUBG/8 km-scale maps, chunked terrain streaming,
  vehicles, enterable city/building interiors, full destruction, additional
  objective kinds, additional eras/campaigns, audio/music.
- The 1 km map is fully under the deterministic caps and is not a substitute
  for manual visual/performance QA on reference hardware (still pending).

## Consequences

### Pros

- One cohesive shared battlefield with four visibly different mission places;
  contracts no longer replay the same 120 m coordinates.
- All gameplay positions, sites, routes, water and mission bindings are shared
  JSON validated in Python and consumed in GDScript with legacy fallback.
- Bounded startup/test cost: one active dense sector, sparse remote landmarks,
  cached outer terrain mesh, deterministic MultiMesh scatter within caps.
- Clear path to larger maps later: dimensions, sites and features are data
  fields, not hardcoded constants.

### Cons / limits

- The playable 1 km interior now carries real authored/procedural elevation
  (hills/ridge/valley/basin, graded roads and site pads) with a single cached
  8 m heightfield mesh/trimesh, conforming ground overlays and grounded
  gameplay/site logic; no terrain chunk/LOD streaming or runtime terrain
  editing yet.
- Elevation and grades are validated analytically/at sample points, but
  generated mesh/collision visuals still need manual GPU visual QA and
  reference-hardware profiling; out-of-bounds ridges remain visual/rim
  silhouette geometry rather than playable terrain.
- Only the active sector is fully dressed at startup; remote sectors are
  sparse landmarks until approached.
- Full visual/performance QA on reference hardware and real 2-PC LAN playtest
  are still manual follow-ups; AI remains simple direct steering with no
  pathfinding/cover.
- Objective template kinds remain the existing three; richer objective kinds
  and encounter scripts are still backlog items.

---
*See also: ADR-0003 (V1 scope, amended here), ADR-0004 (rules/data parity),
`docs/design/CONTENT_FORMAT.md`, `docs/design/GRAPHICS_TARGET.md`,
`docs/context/CURRENT_STATE.md`, `docs/V1_BACKLOG.md`.*

---

## Amendment (2026-12-26) - CC0 Environment Layer, Colliders and Enterable Buildings

The shared 1 km map now layers locally committed CC0 PBR terrain/prop
materials, deterministic collidable scatter (235 layer-1 solid StaticBody
props across sectors/roads/terrain) and 12 enterable modular buildings (3 per
sector, placed after existing site dressing with road/water/key-zone/obstacle
avoidance, built when a sector is active/streamed, one primitive-collider
StaticBody3D each with open walkable doorways, ramps, windows, lighting and
collidable interiors). `TerrainHeight` gameplay elevation, 58 pads, roads,
sites, streaming radius and mission bindings are unchanged. Remaining
constraints: procedural landmark buildings stay solid/non-enterable, remote
sector buildings appear on streaming like dense site dressing, and manual
reference-GPU perf/visual QA is still pending. See
`docs/design/ENVIRONMENT_ASSETS.md` and `docs/design/UNIFIED_ART_STYLE.md`.
