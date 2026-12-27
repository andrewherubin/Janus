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
- `maps.json` - shared map `wwii_shared_front` (Normandy Crossroads):
  - `id`, `era`, `name`, `description`
  - `half_extent` (512 m playable half-extent; 1024 m x 1024 m playable map),
    `ground_size` (1028 m ground data footprint), `outer_terrain_extent`
    (768 m half-extent outer visual heightfield = 1536 m x 1536 m, boundary
    blended into the playable height), `outer_terrain_step` (16 m)
  - optional `elevation` (when absent, map resolves as flat legacy terrain;
    when present it is validated):
    - `cell_size` (4..16 m; current 8 m playable heightfield mesh/collision
      cache grid), `base_height` (-20..20), `max_grade_degrees` (20..35;
      current 34)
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
      flat pad from `pad_radii` (`center` 38, `staging` 22, `objective` 14,
      `extraction` 12, `spawn` 4.5) with `pad_falloff_factor` (1..3; default
      1.4)
    - roads grade across their corridor to the centerline terrain profile;
      terrain height = rolling base + hills - depressions -> pond/creek carve
      -> sorted road blending -> sorted pad flattening (target height sampled
      from the un-graded base at each pad center)
  - `crossroads`: `{center: [x, z], name, description}` central hub/signage
  - `roads`: list of `{id, from: [x, z], to: [x, z], width}` (unique ids,
    endpoints within map bounds, positive width); 24 segments connect all
    sectors and the central crossroads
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
    `game/tests/parity/terrain_height_cases.json`.
- `missions.json` - missions keyed by id:
  - Required (legacy-compatible): `id` (matches key), `era`, `name`,
    `objective_template` (non-empty list of non-empty kind strings),
    `enemy_ids` (non-empty list of enemy ids)
  - Optional standalone / required when maps are present: `map_id`, `site_id`,
    `weather` (`overcast_dawn`, `mud_rain`, `dusk_ember`, `misty_dawn`),
    `objective_descriptions` (if present: same length as template),
    `time_of_day`, `setting`
  - Shipped assault-mission blocks (optional but used by all four missions):
    - `assault`: object with non-empty `label` (>=4 chars), optional `position`
      `[x, z]` (must be in map bounds, inside the site radius, clear of water),
      optional `radius` (4..80), optional `leash_radius` (20..140), and
      `garrison_positions` (list of 8..24 `[x, z]` points; with maps present
      each point must be inside the site radius, in bounds, and clear of water).
    - `defense`: object with `waves` (list of 2..4 integer wave sizes 1..12),
      optional `wave_delay_seconds` (0.5..60), optional `bonus_xp_percent`
      (0..1), optional non-empty `label`, and optional
      `wave_spawn_positions` (2..16 points validated like garrison points).
  - Cross-validation: mission map/site must exist; mission era matches map era
    and known eras; all enemy ids exist; `objective_template` is independent of
    the site's 3 decorative/objective anchor list (missions use 2 gameplay
    objectives `capture`, `extract` while sites keep 3 anchors for dressing);
    `len(enemy_ids) <= len(site.enemy_spawns)`; weather is valid; no two
    missions bind the same `(map_id, site_id)`; no two missions share the same
    `(map_id, weather, objective_template, enemy_ids)` combination. A legacy
    standalone mission with none of the new fields still validates via
    `validate_missions(data)` when no maps are supplied.
  - `MissionLayout` exposes `assault_enabled`, `assault_position`,
    `assault_radius`, `garrison_positions`, `defense_waves`,
    `defense_wave_delay`, `defense_bonus_percent`, `defense_wave_spawns`
    (site enemy + reinforcement anchors), `assault_leash_radius`, and
    `gameplay_objective_positions` (`[assault_position, extraction]`);
    legacy fallback marks `assault_enabled = false`, uses site enemy spawns as
    garrison and has no defense waves.

Current WWII site/mission mapping:

| Mission | Site | Weather |
|---------|------|---------|
| `wwii_patrol` | `village_outskirts` (-330, 291) | `overcast_dawn` |
| `wwii_strongpoint` | `hill_strongpoint` (-73, -347) | `mud_rain` |
| `wwii_supply_raid` | `supply_depot` (347, -314) | `dusk_ember` |
| `wwii_woodland_ambush` | `woodland_bridge` (319, 314) | `misty_dawn` |

## Loaders (`game/src/content/loaders.py`)

- `DATA_DIR` resolves to `game/data`
- `load_json`, `load_eras`, `load_weapons`, `load_enemies`, `load_maps`,
  `load_missions`, `load_all_content` (maps included; returns dict with
  `eras`, `weapons`, `enemies`, `maps`, `missions`)
- Errors: `ContentError`, `MissingFileError`, `ValidationFailedError`
- Validates inline: required fields/types, numeric/bounds checks, era/faction/
  weapon basics, positive enemy health, strict map/site geometry + water
  exclusion + non-overlap + optional elevation fields/slopes/pads/relief range,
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
  bounds, water, overlap, binding, uniqueness, elevation schema/bounds/
  slopes/pads/water carve/flat-relief rejection/parity fixture, fallback,
  loader missing files)
- `game/tests/integration/core/test_combat_vertical_slice.py`
- `python tools/validate_content.py` (prints map/site/mission counts; currently
  `maps=1, missions=4`)
- `tests/unit/content_service_test.gd`, `tests/unit/map_site_layout_test.gd`,
  `tests/unit/map_elevation_test.gd`
- `game/tests/parity/terrain_height_cases.json` (Python/GDScript terrain height
  parity fixture)
- `tools/check_architecture.py` also checks JSON parseability/non-empty roots

## Planned (Not Implemented)

- JSON Schema definitions under `game/schemas/` and schema-validator enforcement
- Additional era/objective content and data-driven encounter-table schema
- Larger-map (multi-kilometre) chunked terrain streaming/vehicles (deferred;
  see ADR-0006)
