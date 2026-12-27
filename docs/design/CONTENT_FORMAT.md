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
    `ground_size` (1028 m flat safe slab), `outer_terrain_extent` (768 m
    half-extent outer visual heightfield = 1536 m x 1536 m),
    `outer_terrain_step` (16 m)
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
    water; site circles (center/radius) may not overlap each other.
- `missions.json` - missions keyed by id:
  - Required (legacy-compatible): `id` (matches key), `era`, `name`,
    `objective_template` (non-empty list of non-empty kind strings),
    `enemy_ids` (non-empty list of enemy ids)
  - Optional standalone / required when maps are present: `map_id`, `site_id`,
    `weather` (`overcast_dawn`, `mud_rain`, `dusk_ember`, `misty_dawn`),
    `objective_descriptions` (if present: same length as template),
    `time_of_day`, `setting`
  - Cross-validation: mission map/site must exist; mission era matches map era
    and known eras; all enemy ids exist; objective count equals site
    `objectives` length; `len(enemy_ids) <= len(site.enemy_spawns)`; weather
    is valid; no two missions bind the same `(map_id, site_id)`; no two
    missions share the same `(map_id, weather, objective_template, enemy_ids)`
    combination. A legacy standalone mission with none of the new fields still
    validates via `validate_missions(data)` when no maps are supplied.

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
  exclusion + non-overlap, strict mission/map/site/enemy/era cross-references,
  unique sector binding/composition, and legacy standalone missions.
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
  bounds, water, overlap, binding, uniqueness, fallback, loader missing files)
- `game/tests/integration/core/test_combat_vertical_slice.py`
- `python tools/validate_content.py` (prints map/site/mission counts; currently
  `maps=1, missions=4`)
- `tests/unit/content_service_test.gd`, `tests/unit/map_site_layout_test.gd`
- `tools/check_architecture.py` also checks JSON parseability/non-empty roots

## Planned (Not Implemented)

- JSON Schema definitions under `game/schemas/` and schema-validator enforcement
- Additional era/objective content and data-driven encounter-table schema
- Larger-map (multi-kilometre) chunked terrain streaming/vehicles (deferred;
  see ADR-0006)
