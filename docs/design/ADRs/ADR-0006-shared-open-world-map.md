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
    `ground_size = 1028 m`), flat safe ground at `y = 0` inside the full-map
    perimeter wall (no old +-60 m arena wall; collision boundary is the full
    +-512 m square).
  - **Lower-detail outer visual heightfield:** `outer_terrain_extent = 768 m`
    (`1536 m x 1536 m`, `outer_terrain_step = 16 m` heightfield mesh with
    deterministic ridges, a trimesh collision body, horizon landmark
    silhouettes, horizon smoke columns, ridge forest, haze banks and searchlight
    beams) beyond the playable boundary. Terrain stays flat/below the playable
    slab inside the playable square.
  - **Shared features:** 24 dirt road segments linking four sectors to the
    central crossroads and around the map, 16 field patches, 14 mud patches,
    20 craters, 16 puddles, a pond/creek water feature, and crossroad route
    signage listing all four sectors and distances.
- Dimensions and all layout positions are data-driven in `maps.json`; the
  Godot runtime resolves them through `ContentService` + `MissionLayout` and
  keeps a legacy 120 m fallback for missing content (`MissionLayout.fallback_legacy`
  plus standalone legacy mission records with no map/site fields).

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
  `_build_extraction`, `_build_enemies` and `_build_players` all use the active
  site layout.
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
  `ground_size`, `outer_terrain_extent`, `outer_terrain_step`, `crossroads`,
  `roads`, `fields`, `mud_patches`, `craters`, `puddles`, `water` (pond/creek),
  and `sites` keyed by site id. Each site requires `id`, `name`, `landmark`,
  `description`, `setting`, `profile` (`village`/`strongpoint`/`depot`/
  `farmstead`), `center`, `radius`, `staging_center`, `staging_label`,
  `insertion`, `objectives`, `extraction`, `enemy_spawns`,
  `reinforcement_spawns`.
- `missions.json` stays backward-compatible for standalone legacy records
  (`objective_template`/`enemy_ids` still required) and adds `map_id`,
  `site_id`, `weather`, `time_of_day`, `setting`, `objective_descriptions`.
- Python loaders (`game/src/content/loaders.py`) validate maps, positions in
  bounds, site radius containment, water clearance, non-overlapping site
  sectors, mission-map/site references, era/enemy cross-references,
  weather/objective/enemy-spawn constraints, unique site binding, duplicate
  compositions, and optional legacy standalone missions. `tools/validate_content.py`
  reports `maps=1, missions=4`. No JSON Schema files are added (still deferred).
- GDScript runtime uses the same JSON via `ContentService`, `MissionLayout`
  and a pure-data `_site_prop_allowed` guard that keeps all authored key sites
  (staging/insertion/objective/extraction/enemy/reinforcement) clear of site
  props, roads and water.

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

- The playable 1 km interior is flat safe ground for reliable existing
  movement/AI (outer heightfield relief is visual/collision outside the wall);
  no terrain chunk/LOD streaming yet.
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
