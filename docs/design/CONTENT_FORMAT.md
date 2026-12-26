# Content Format

**Status:** Partially implemented - JSON content files and pure-Python loaders
exist; JSON Schema files are not yet present

## Data Files (`game/data/`)

- `eras.json` - eras keyed by id (`wwii`, `ancient`, `medieval`); each has id,
  name, year, description, factions (>=2), environments, weapons
- `weapons.json` - weapons keyed by id (`rifle_m24`, `pistol_1911`,
  `mg_browning`, `shotgun_12ga`, `rifle_30cal`); each has id, name, type,
  numeric `damage_min`/`damage_max` (`1 <= min <= max`), fire_rate, ammo_type,
  reload_time, range, accuracy, recoil, magazine_size, plus optional validated
  combat tuning fields: `recoil_vertical`, `recoil_horizontal`,
  `recoil_recovery`, `recoil_growth`, `spread_hip`, `spread_ads`,
  `spread_move`, `spread_bloom`, `spread_max`, `spread_recovery`,
  `falloff_start`, `falloff_min` (0..1), `pellet_count` (int >= 1),
  `automatic` (bool). Missing optional fields fall back to deterministic
  defaults in `core/ballistics.py` / `rules/combat_ballistics.gd`
- `enemies.json` - enemies keyed by id (`german_soldier`, `german_sergeant`,
  `german_machine_gunner`, `ally_soldier`, `ally_sergeant`); each has id,
  faction, name, type, positive health, numeric armor_value, movement stats

## Loaders (`game/src/content/loaders.py`)

- `DATA_DIR` resolves to `game/data`
- `load_json`, `load_eras`, `load_weapons`, `load_enemies`, `load_all_content`
- Errors: `ContentError`, `MissingFileError`, `ValidationFailedError`
- Validates inline (required fields, non-empty objects, >=2 factions per era,
  weapon damage bounds, positive enemy health/numeric armor)
- Convenience helpers: `load_era_config`, `load_weapon_config`,
  `load_enemy_config`, `get_weapon_by_class`

## Tests / Tools

- `game/tests/integration/core/test_combat_vertical_slice.py`
- `python tools/validate_content.py`
- `tools/check_architecture.py` also checks JSON parseability/non-empty roots

## Planned (Not Implemented)

- JSON Schema definitions under `game/schemas/` and schema-validator enforcement
- Faction/class/template data files, cross-reference validation, migration rules
- Additional era/objective content
