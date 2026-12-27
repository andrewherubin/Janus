# Content Format

**Status:** Implemented for eras/weapons/enemies/maps/sites/missions JSON with
strict Python validation and GDScript runtime loading; JSON Schema files are
not present yet (inline validators remain the schema).

## Data Files (`game/data/`)

- `eras.json` - eras keyed by id (`wwii`, `ancient`, `medieval`); each has id,
  name, year, description, factions (>=2), environments, weapons
- `weapons.json` - weapons keyed by id (`rifle_m24`, `pistol_1911`,
  `mg_browning`, `shotgun_12ga`, `rifle_30cal`); each has id, name, type,
  numeric `damage_min`/`damage_max` (`1 <= min <= max`), fire_rate, ammo_type,
  reload_time, range, accuracy, recoil, magazine_size, plus optional validated
  combat tuning fields: `recoil_vertical`, `recoil_horizontal`,
  `recoil_horizontal_bias` (-1..1), `recoil_recovery`, `recoil_growth`,
  `spread_hip`, `spread_ads`, `spread_move`, `spread_bloom`, `spread_max`,
  `spread_recovery`, `falloff_start`, `falloff_min` (0..1), `pellet_count`
  (int >= 1), `automatic` (bool), plus projectile exterior ballistics fields:
  `bullet_speed` (> 0 m/s), `bullet_gravity` (> 0 m/s^2), `bullet_drag`
  (>= 0 1/s), `projectile_lifetime` (> 0 s) and `projectile_range` (> 0 m).
  Missing optional fields fall back to deterministic defaults in
  `core/ballistics.py` / `rules/combat_ballistics.gd`
- `enemies.json` - enemies keyed by id (`german_soldier`, `german_sergeant`,
  `german_machine_gunner`, `ally_soldier`, `ally_sergeant`); each has id,
  faction, name, type, positive health, numeric armor_value, movement stats
- `maps.json` - shared map `wwii_shared_front` (Normandy 1944: Cotentin Crossroads):
  - `id`, `era`, `name`, `description`
  - `half_extent` (1024 m playable half-extent; 2048 m x 2048 m playable map),
    `ground_size` (2052 m ground data footprint), `outer_terrain_extent`
    (1536 m half-extent outer visual heightfield = 3072 m x 3072 m, boundary
    blended into the playable height), `outer_terrain_step` (32 m)
  - optional `elevation` (when absent, map resolves as flat legacy terrain;
    when present it is validated):
    - `cell_size` (4..16 m; current 16 m playable heightfield mesh/collision
      cache grid -> 128 x 128 quads / 32,768 triangles), `base_height` (-20..20;
      current 2.6), `max_grade_degrees` (20..35; current 34)
    - `rolling`: `{amplitude (0..8), scale_x, scale_z, diagonal_scale
      (0.001..0.03), phase_x, phase_z, phase_diag (-6.2832..6.2832)}`
    - `hills`: non-empty list of `{id (unique), center: [x, z], radius
      (1..400), falloff (1..400), height (0..35)}`; analytic smoothstep slope
      `atan(1.5 * height / falloff)` must stay within `max_grade_degrees`
    - `depressions` (optional list): `{id (unique), center: [x, z], radii:
      [rx, rz] (<=400), depth (0..12), falloff (1..400)}` with same slope
      bound
    - `water_carve` (optional): `{pond_depth (0..6), pond_bank (1..30),
      creek_depth (0..5), creek_core_width (0.5..8), creek_falloff (1..30)}`
      carving the pond basin to a flat floor and the creek polyline into a
      channel; bank slopes must stay within `max_grade_degrees`
    - `pads` (optional list of explicit graded pads): `{id (unique), center:
      [x, z], radius (1..120), falloff (1..120)}`; site centers and every
      staging/objective/extraction/enemy/reinforcement anchor also derive a
      flat pad from `pad_radii` (`center` 52, `staging` 26, `objective` 16,
      `extraction` 15, `spawn` 5.5 in the shipped map) with
      `pad_falloff_factor` (1..3; shipped 1.5)
    - roads grade across their corridor to the centerline terrain profile;
      terrain height = rolling base + hills - depressions -> pond/creek carve
      -> sorted road blending -> sorted pad flattening (target height sampled
      from the un-graded base at each pad center) -> pond/creek carve protection
      (protects the carved basin/bank and creek channel from overlapping site pads)
    - `TerrainHeight` (Python `content.loaders.TerrainHeight` and GDScript
      `game/src/rules/terrain_height.gd`) evaluates the analytic field on the
      16 m grid and exposes `height_at` as exact triangulated-grid interpolation
      matching the rendered/collision heightfield, with an analytic fallback
      outside the playable bounds; parity fixture
      `game/tests/parity/terrain_height_cases.json` is mesh-sampled (33 cases).
  - `crossroads`: `{center: [x, z], name, description}` central hub/signage
  - `hamlets` (optional list): `{id (unique), name, center: [x, z], yaw}`
    deterministic rural farm/hamlet anchors validated in bounds (6 shipped)
  - `roads`: list of `{id, from: [x, z], to: [x, z], width}` (unique ids,
    endpoints within map bounds, positive width); 67 segments connect all
    sectors, the central crossroads and the hamlets
  - `fields`: list of `{center: [x, z], size: [w, d], yaw, kind}` where kind
    is one of `field_olive`, `field_dry`, `field_green`
  - `mud_patches` / `puddles`: lists of `{center: [x, z], size: [rx, rz], yaw}`
    (size fields are ellipse radii)
  - `craters`: list of `{center: [x, z], radius}`
  - `water`: `{pond: {center: [x, z], radii: [rx, rz]}, creek: [[x, z], ...]}`
    (creek needs at least 2 points; all points within bounds)
  - `sites`: object keyed by site id; each site requires `id` (matches key),
    `name`, `landmark`, `description`, `setting`, `profile`
    (`village`/`strongpoint`/`depot`/`farmstead`), `center`, `radius`,
    `staging_center`, `staging_label`, `insertion` (list of `[x, z]`),
    `objectives` (list of `[x, z]`), `extraction`, `enemy_spawns`,
    `reinforcement_spawns`. All anchor points must be inside map bounds
    (margin 6 m), inside the site radius from `center`, and clear of pond/creek
    water; site circles (center/radius) may not overlap each other. With
    elevation present, every anchor must be covered by a graded flat pad and
    sampled anchor/road/grid slopes and heights must stay finite/in bounds.
    `TerrainHeight` is mirrored in Python (`content.loaders.TerrainHeight`) and
    GDScript (`game/src/rules/terrain_height.gd`) with parity fixture
    `game/tests/parity/terrain_height_cases.json`; runtime heights match the
    rendered 16 m triangle heightfield and tests cover mesh equality and water
    carve protection.
- `missions.json` - missions keyed by id:
  - Required (legacy-compatible): `id` (matches key), `era`, `name`,
    `objective_template` (non-empty list of supported objective kind strings:
    `capture`, `secure`, `clear`, `destroy`, `recon`, `retrieve`, `defend`,
    `eliminate`, `extract`), `enemy_ids` (non-empty list of enemy ids)
  - Optional standalone / required when maps are present: `map_id`, `site_id`,
    `weather` (`overcast_dawn`, `mud_rain`, `dusk_ember`, `misty_dawn`),
    `objective_descriptions` (if present: same length as template and matching
    the `objectives` descriptions), `time_of_day`, `setting`
  - Shipped allied-camp + local objective-chain blocks (optional; all four
    missions use them; legacy missions with only `assault`/`defense` still
    validate and resolve through synthesized legacy objectives):
    - `camp`: `label` (>=4 chars), `description` (>=8 chars), `radius` (8..40 m),
      optional `safe_radius` (12..70 m and at least radius + 4), optional
      `spawn_positions` (4..8 `[x, z]` points inside the camp radius, map
      bounds/site radius, clear of roads >=1.2 m and water >=4 m, spaced >=1.5 m).
      The camp is anchored at the site's `staging_center`; when
      `spawn_positions` is absent `player_spawns` falls back to the site's
      legacy `insertion` anchors. The resolved enemy-free safe radius defaults
      to `radius + 10` m.
    - `objectives`: ordered list of 4..8 objective entries matching
      `objective_template` length. Each entry has `kind` (matching template),
      `description` (matching `objective_descriptions` when present), `label`,
      `radius` (4..30), optional `prop` id (`checkpoint`, `observation`,
      `signal`, `farmhouse`, `station`, `intel`, `radio`, `artillery`, `cache`,
      `truck`, `flag`, `bunker`, `strongpoint`), `hold_seconds` (0..15),
      `duration_seconds` (1..60; required for `defend`/`hold`), optional
      `optional: true` side-objective flag, non-extract `position` `[x, z]`,
      and optional `enemy_positions` (0..6 `[x, z]` local defenders <=32 m from
      the objective, >=2 m apart; `clear` needs >=2). The final entry must be the
      single `extract` objective (no explicit position; uses site `extraction`).
      Only the final objective before extraction may omit `enemy_positions` and
      inherit `assault.garrison_positions`; it must match `assault.position`.
      With maps present: non-extract positions must be in bounds/site radius,
      clear of water >=8 m, secondary objectives clear of roads >=4 m, secondary
      objective spacing `r_i+r_j+8` (and from the final objective/extraction/
      camp safe zone/site dressing anchors), and enemy points clear of water
      >=6 m and outside the camp safe radius + 4 m. Total objective garrison
      enemies are capped at 40.
    - `assault`: final key capture/defense anchor object with non-empty `label`
      (>=4 chars), optional `position` `[x, z]` matching the final objective,
      `radius` (4..80), `leash_radius` (20..140), and `garrison_positions`
      (8..24 `[x, z]` points validated in bounds/site radius/water).
    - `defense`: object with `waves` (2..4 integer wave sizes 1..12),
      optional `wave_delay_seconds` (0.5..60), optional `bonus_xp_percent`
      (0..1), optional non-empty `label`, and optional `wave_spawn_positions`
      (2..16 local approach points, validated like garrison points and outside
      the camp safe radius + 4 m). When omitted, site enemy/reinforcement
      anchors are used as wave lanes.
  - Cross-validation: mission map/site must exist; mission era matches map era
    and known eras; all enemy ids exist; `objective_template` kinds are
    supported and independent of the site's 3 decorative anchors;
    `len(enemy_ids) <= len(site.enemy_spawns)`; weather is valid; no two
    missions bind the same `(map_id, site_id)`; no two missions share the same
    `(map_id, weather, enemy_ids)` composition. A legacy standalone mission
    with none of the new fields still validates via `validate_missions(data)`
    when no maps are supplied.
  - `MissionLayout` exposes `camp_enabled`, `camp_center`, `camp_radius`,
    `camp_safe_radius`, `camp_label`, `camp_description`, `camp` spawn-based
    `player_spawns`, `mission_objectives` (per-objective kind/label/prop/
    position/radius/hold/duration/optional/enemy_positions), `objective_enemy_positions`,
    `gameplay_objective_positions` (one per objective, extraction at site
    anchor), `garrison_positions` (all objective defenders flattened),
    `final_objective_index`, `assault_enabled`, `assault_position`,
    `assault_radius`, `defense_waves`, `defense_wave_delay`,
    `defense_bonus_percent`, `defense_wave_spawns`, and
    `assault_leash_radius`. Legacy fallback synthesizes a two-objective
    `capture` + `extract` chain (`assault_enabled = false`, no defense waves)
    and a default camp around the legacy staging center.

Current WWII site/mission mapping (historically inspired, fictionally
compressed; see `docs/design/HISTORICAL_MAP_REFERENCE.md`):

| Mission | Mission name | Site (radius) | Weather | Objective chain (one optional marked `?`) |
|---------|------|---------|---------|---------|
| `wwii_patrol` | Sainte-Mère-Église Sweep | `village_outskirts` (-560, 520), 390 m | `overcast_dawn` | `clear` checkpoint, `recon` orchard OP, `secure` farmhouse, `? retrieve` aid-post intel, `destroy` radio post, `capture` church square, `extract` |
| `wwii_strongpoint` | Pointe du Hoc Battery Raid | `hill_strongpoint` (-560, -540), 400 m | `mud_rain` | `clear` ridge track, `destroy` artillery gun pit, `recon` signal post, `? retrieve` battery orders, `defend` observation post (8 s), `capture` casemates, `extract` |
| `wwii_supply_raid` | Vire Rail Yard Raid | `supply_depot` (550, -530), 395 m | `dusk_ember` | `clear` yard gate, `destroy` supply cache, `? retrieve` rail manifests, `secure` station platform, `destroy` signal hut, `capture` rail yard, `extract` |
| `wwii_woodland_ambush` | La Fière Causeway Ambush | `woodland_bridge` (560, 540), 395 m | `misty_dawn` | `clear` orchard checkpoint, `secure` stone farmhouse, `recon` causeway OP, `retrieve` dispatch case, `? destroy` supply truck, `capture` bridgehead, `extract` |

Shipped map/POI counts: 2048 m x 2048 m playable (`half_extent` 1024), 16 m
elevation cells, 20 hills / 6 depressions / 83 graded pads, 67 roads, 47 fields,
23 mud patches, 52 craters, 35 puddles, 6 hamlets, 18-point creek + marsh pond,
4 POIs with 10-11 enterable buildings each (41 placed across the map, built per
active/streamed sector). Each of the four missions now ships a 22 m-radius
allied forward camp with 6 co-op spawn points, 32 m safe radius, a 7-entry
objective chain (5 required tactical objectives + 1 optional side objective +
`extract`), per-objective local defender squads, and a 12-defender final key
objective garrison (25-26 local mission enemies total) plus optional 3-wave
counterattack defense at the final key position. Legacy maps without
`elevation`/`hamlets` still validate.

## Loaders (`game/src/content/loaders.py`)

- `DATA_DIR` resolves to `game/data`
- `load_json`, `load_eras`, `load_weapons`, `load_enemies`, `load_maps`,
  `load_missions`, `load_all_content` (maps included; returns dict with
  `eras`, `weapons`, `enemies`, `maps`, `missions`)
- Errors: `ContentError`, `MissingFileError`, `ValidationFailedError`
- Validates inline: required fields/types, numeric/bounds checks, era/faction/
  weapon basics, positive enemy health, strict map/site geometry + water
  exclusion + non-overlap + optional elevation fields/slopes/pads/relief range,
  mission camp/objective schema (supported kinds/props, local objective spacing,
  road/water/camp-safe clearance, local enemy squad placement, per-objective
  extraction/final-anchor consistency, defense wave lane camp clearance),
  strict mission/map/site/enemy/era cross-references, unique sector
  binding/composition, and legacy standalone missions.
- `load_maps()` cross-checks map eras when `eras.json` is present in the same
  data directory; `load_missions()`/`load_all_content()` cross-validate
  maps/enemies/eras when present.
- Convenience helpers: `load_era_config`, `load_weapon_config`,
  `load_enemy_config`, `get_weapon_by_class`
- GDScript runtime: `ContentService.load_maps/get_map/get_map_site/
  resolve_mission_layout` and `MissionLayout` convert the same JSON into
  `Vector3`/`Vector2` layout dictionaries; `MissionLayout.fallback_legacy()`
  preserves the old 120 m layout if map/mission content is absent.

## Tests / Tools

- `game/tests/integration/content/test_loaders_validation.py`
- `game/tests/integration/content/test_maps_missions_validation.py` (schema,
  bounds, water, overlap, binding, uniqueness, camp/objective schema and
  clearances, varied objective kinds/props/camps, road/water/camp-safe
  rejection, elevation schema/bounds/slopes/pads/water carve/flat-relief
  rejection/parity fixture, fallback, loader missing files)
- `game/tests/integration/core/test_combat_vertical_slice.py`
- `python tools/validate_content.py` (prints map/site/mission counts; currently
  `maps=1, missions=4`)
- `tests/unit/content_service_test.gd`, `tests/unit/map_site_layout_test.gd`,
  `tests/unit/map_elevation_test.gd`
- `game/tests/parity/terrain_height_cases.json` (Python/GDScript terrain height
  parity fixture; 33 mesh-sampled cases covering sector centres,
  staging/extraction/objectives, pond/creek, ridges, hamlets and map edges)
- `tools/check_architecture.py` also checks JSON parseability/non-empty roots

## Planned (Not Implemented)

- JSON Schema definitions under `game/schemas/` and schema-validator enforcement
- Additional era/objective content and data-driven encounter-table schema
- Multi-kilometre chunked terrain streaming/vehicles beyond the current 2 km
  shared map (deferred; see ADR-0006)
