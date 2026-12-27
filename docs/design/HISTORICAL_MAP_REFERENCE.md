# Historical Map Reference - Cotentin Crossroads (2 km)

> **Next-era note:** This document describes the current WW2 playtest build.
> Binding WW1 next-era approach/quality/LOD standards live in
> [`WW1_QUALITY_STANDARDS.md`](WW1_QUALITY_STANDARDS.md) and
> [`NEXT_ERA_CARRYOVER.md`](NEXT_ERA_CARRYOVER.md).


**Status:** Design reference for the shared `wwii_shared_front` map (implemented in
`game/data/maps.json`, `game/data/missions.json`, and the mission world builder).
**Last updated:** 2026-12-27

## Scope and honesty statement

The shared battlefield is a **fictionally compressed, historically inspired**
Normandy 1944 sandbox: roughly a 2 km x 2 km playable box (`half_extent = 1024 m`,
`ground_size = 2052 m`) plus a lower-detail 1536 m half-extent outer vista. Each
mission sector is modelled on the _type_ of place and action associated with a real
Cotentin location or battle, but buildings, distances, roads, elevation, water and
layout are authored procedurally/deterministically for gameplay and are **not**
claimed to be surveyed 1:1 replicas. Real place names are used only as clearly
labelled design inspiration; terrain is a compressed Normandy bocage/crossroads
battlefield, not an exact geographic copy.

## Sites and missions

| Site ID (stable) | In-game name | Real-world inspiration | What was fictionalized / compressed |
|---|---|---|---|
| `village_outskirts` | Sainte-Mère-Église Town Square | Fighting around **Sainte-Mère-Église** (church square, June 1944) and the urban fighting in **Carentan** | The church, cobbled square, fountain, townhouse blocks, side lanes, courtyards, orchards, ruins and farm lane are a fictional compressed town placed on a gentle plateau; no street, building or church is a replica of the real town plan. |
| `hill_strongpoint` | Pointe du Hoc Battery Ridge | **Pointe du Hoc** coastal battery (casemates, craters, trenches, wire) and **Hill 314 / Mortain** defensive ridge fighting | An inland elevated ridge (no real cliffs or coastline) carries a stylized concrete casemate complex, command post, observation post, trench lines, gun pits, tank traps, wire belts and shell-crater fields; casemate count and layout are invented. |
| `supply_depot` | Vire Rail Marshalling Yard | **Vire**, **Argentan** and **Saint-Lô** rail yards / Normandy logistics dumps | Four parallel/siding tracks, a long platform and canopy, rail station, engine shed, brick warehouses, water tower, signal posts, locomotive and wagon hulks, artillery park and supply stacks are a compressed fictional marshalling yard; rail gauges/rolling stock are procedural approximations. |
| `woodland_bridge` | La Fière Causeway & Farmstead | **La Fière causeway** across the flooded Merderet marshes, with **Pegasus Bridge** / Normandy bridge-assault and bocage ambush themes | The flooded pond, winding creek, marsh, stone farmhouse and barns, orchard rows, stone causeway walls, stone bridge and woodland/bocage belts are compressed into one lowland sector; bridge/pond geometry and farm buildings are fictional. |

The central **Cotentin Crossroads Hamlet** and six small outlying farms/hamlets
(`hamlet_west`, `hamlet_north`, `hamlet_east`, `hamlet_south`,
`hamlet_center_west`, `hamlet_center_east`) are fictional bocage junctions and
farmsteads that fill the ground between sectors.

## Missions bound to the sectors

| Mission ID (stable) | In-game name | Site | Weather / time |
|---|---|---|---|
| `wwii_patrol` | Sainte-Mère-Église Sweep | `village_outskirts` | `overcast_dawn` / dawn |
| `wwii_strongpoint` | Pointe du Hoc Battery Raid | `hill_strongpoint` | `mud_rain` / day |
| `wwii_supply_raid` | Vire Rail Yard Raid | `supply_depot` | `dusk_ember` / dusk |
| `wwii_woodland_ambush` | La Fière Causeway Ambush | `woodland_bridge` | `misty_dawn` / dawn |

Each mission inserts the squad inside a substantial allied forward camp (tents,
aid station, supply dump, parked vehicle, mortar/radio/weapons rack, flag/sign,
sandbag perimeter, allied NPC presence and a 32 m enemy-free safe radius) around
the site staging area. A local 7-entry objective chain (5 required tactical
objectives + 1 optional side objective + extraction; e.g. clear checkpoint,
recon signal post, secure farmhouse, destroy radio/cache/artillery/truck,
retrieve intel, timed defend) leads around the POI within the sector, then the
final 12-defender key-position capture unlocks extraction and the optional
three-wave counterattack defense at that final position (+25% XP).

## Layout and scale notes

- Playable extent `half_extent = 1024 m`; 4 distinct POIs with radii 390-400 m centred
  in the four quadrants, separated by 1.0-1.5 km; 67 dirt road segments, 47 fields,
  23 mud patches, 52 craters, 35 puddles, 6 hamlets, 18-point creek and a 176 m x 108 m
  flooded marsh pond.
- Deterministic elevation: 16 m terrain mesh cells (128 x 128 quads / 32,768
  triangles), 20 hills, 6 depressions, 83 graded pads, analytic relief roughly
  -5.25 m to +29.43 m, max grid grade ~31.3 deg under a 34 deg limit; sector centre
  heights: village 12.01 m, battery ridge 25.39 m, rail yard 11.39 m, causeway
  farmstead 5.19 m, pond basin -5.25 m (water level -1.54 m). Runtime
  `TerrainHeight.height_at` samples the same triangulated 16 m grid used by the
  rendered/collision mesh (so grounding matches the visible surface between grid
  vertices), and pond/creek carve protection keeps overlapping site pads from raising
  the water basin; the parity fixture is mesh-sampled.
- Surface conformance: fields, mud patches, craters, puddles, site pads and the merged
  road network conform to the terrain triangles with feathered vertex-alpha edges
  (`ground_patch.gdshader`); road segments are trimmed/merged into base/rut/puddle
  meshes with junction caps at the central star junction and shared endpoints, while
  pond/creek water uses depth-faded shorelines with the protected carved basin.
- Rural density: 667 `EnvSolid_*` colliders across the map (trees, rocks, boulders,
  deadwood, crates, barrels, ammo, ladders), 6 deterministic rural MultiMesh layers
  (150 bocage hedgerows, 70 tree-line pines, 27 orchard bushes, 50 stone-wall
  segments, 45 fence segments, 48 telegraph poles) plus lightweight rural
  checkpoint/wreck/ruin/farm story clusters; crops capped at 2,050; total MultiMesh
  instances 8,562-8,946 including depot rail sleepers (cap 9,000), measured graph
  score up to ~2,703 (cap 3,000).
- Authored map liveliness and ambient life: 56 deterministic `landmarks` in
  `maps.json` across 16 story kinds (checkpoints, field kitchens, aid posts,
  supply dumps, mortar/AA/artillery pits, bivouacs, farmsteads, ruined farms,
  crashed glider, convoys, roadside shrines, bocage gates, dugout trenches,
  wrecked trucks) cover the four hub-to-POI route legs, main roads, outer
  connectors, all six hamlets, the crossroads outer ring, POI outskirts and
  field interiors. Each cluster is one merged low-poly `ArrayMesh` (5-12 cached
  PBR surfaces, 216-1,058 triangles; 32,084 triangles total) with 3-11 primitive
  colliders (322 total) and a conforming feathered dirt ground patch, nested
  under a single `MapLiveliness` root (graph +1). Purely visual ambient life adds
  4 two-soldier roadside patrol pairs (view-gated 245 m), 12 sentries with
  bounded sway (190 m gate), 17 animated flags, 16 lightweight smoke emitters
  (all-node particles max 834 <=1,200), 18 fire glows, 8 distance-gated
  shadowless practical lights and 2 extra bird flocks; figures have no physics
  bodies and no network/gameplay state. Clusters are simplified procedural
  low-poly silhouettes, not scanned hero assets; manual reference-GPU visual and
  performance QA remains pending.
- No exact historical unit orders of battle, road numbers, building names (beyond
  the landmark labels) or vehicle inventories are claimed; assets are the committed
  procedural models/textures plus the local CC0 Poly Haven environment set.