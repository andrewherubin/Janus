# Multi-Era Migration Mapping

**Status:** Migration plan documented
**Last updated:** 2026-12-31
**Owner:** Phase 5 cleanup task

## 1. Flat WW1 Data Move

### Current Structure
```
game/data/
├── legacy_ww2_*.json          # Legacy (to delete Phase 4)
├── ww1/
│   ├── sector_ancre_juniper.json
│   ├── roles_ww1.json
│   ├── missions_ww1.json
│   ├── kit_ww1.json
│   └── identity_ww1.json
├── era_profiles.json           # Active registry
├── eras.json                   # Active WW1 catalog
├── weapons.json                # Active WW1 weapons
├── enemies.json                # Active WW1 enemies
├── maps.json                   # Active WW1 maps
├── missions.json               # Active WW1 missions
└── ...
```

### Target Structure
```
game/data/
├── eras/
│   └── ww1/
│       ├── era_profile.json    # (optional split from era_profiles.json)
│       ├── eras.json
│       ├── weapons.json
│       ├── enemies.json
│       ├── maps.json
│       ├── missions.json
│       ├── sector_ancre_juniper.json
│       ├── roles_ww1.json
│       ├── missions_ww1.json
│       ├── kit_ww1.json
│       └── identity_ww1.json
├── era_profiles.json           # Registry stays at root
├── kit_patterns.json           # Shared universal patterns
├── company_traits.json         # Shared company data
├── deeds.json
├── company_rules.json
└── ...
```

### Path Updates Required

| File | Old Path | New Path | References to Update |
|------|----------|----------|---------------------|
| Sector | `game/data/ww1/sector_ancre_juniper.json` | `game/data/eras/ww1/sector_ancre_juniper.json` | `era_profiles.json` preload, Python loaders, GDScript loaders |
| Roles | `game/data/ww1/roles_ww1.json` | `game/data/eras/ww1/roles_ww1.json` | Same |
| Missions | `game/data/ww1/missions_ww1.json` | `game/data/eras/ww1/missions_ww1.json` | Same |
| Kit | `game/data/ww1/kit_ww1.json` | `game/data/eras/ww1/kit_ww1.json` | Same |
| Identity | `game/data/ww1/identity_ww1.json` | `game/data/eras/ww1/identity_ww1.json` | Same |

---

## 2. Flat WW1 Assets Move

### Current Structure
```
game/assets/
├── ww1/
│   ├── animations/
│   ├── weapons/
│   ├── characters/
│   ├── trench_kit/
│   ├── pocket/
│   └── audio/
├── models/                     # Legacy generated (mission.tscn)
├── environment/                # Legacy CC0 (mission.tscn)
├── characters/                 # Legacy rigged (mission.tscn)
└── ...
```

### Target Structure
```
game/assets/
├── eras/
│   └── ww1/
│       ├── animations/
│       ├── weapons/
│       ├── characters/
│       ├── trench_kit/
│       ├── pocket/
│       └── audio/
├── legacy/                     # (optional) legacy mission.tscn assets until Phase 4 deletion
│   ├── models/
│   ├── environment/
│   └── characters/
└── ...
```

### Path Updates Required

All `res://game/assets/ww1/` references become `res://game/assets/eras/ww1/`:

1. **`era_profiles.json` preload manifest** - ~60+ asset paths
2. **GDScript loaders:**
   - `ww1_character_library.gd`
   - `ww1_soldier_poser.gd`
   - `ww1_pocket_world.gd`
   - `WW1AudioRuntime.gd`
3. **Python loaders:**
   - `content/era_profiles.py`
   - `content/ww1_validation.py`
4. **Tests and probes:**
   - All WW1-specific test files
   - All lookdev probes under `lookdev/trench_runtime/`

---

## 3. Legacy Content Deletion Mapping

### Files to Delete (after Phase 4)

| File | Size | Dependencies | Replacement |
|------|------|--------------|-------------|
| `game/data/legacy_ww2_eras.json` | ~2 KB | loaders.py, tests | `era_profiles.json` |
| `game/data/legacy_ww2_weapons.json` | ~8 KB | loaders.py, tests, model test | WW1 weapons |
| `game/data/legacy_ww2_enemies.json` | ~4 KB | loaders.py, tests | WW1 enemies |
| `game/data/legacy_ww2_missions.json` | ~6 KB | loaders.py, tests | `missions_ww1.json` |
| `game/data/legacy_ww2_maps.json` | ~12 KB | loaders.py, tests | `sector_ancre_juniper.json` |
| `game/src/ui/mission.tscn` | ~500 KB | net_smoke_driver, tests | `trench_mission.tscn` |
| `game/src/ui/mission.gd` | ~80 KB | Same | `trench_mission.gd` |

**Legacy assets** (optional deletion with mission.tscn):
- `game/assets/models/` - 54 generated OBJ/MTL files
- `game/assets/environment/` - CC0 environment textures
- `game/assets/characters/` - Legacy rigged GLBs

---

## 4. Code Path Updates

### Python (`game/src/`)

| Module | Current | Target |
|--------|---------|--------|
| `content/loaders.py` | `load_legacy_ww2_content()` | Deprecate, remove after Phase 4 |
| `content/era_profiles.py` | WW1 paths hardcoded | Era-registry driven |
| `app/content_service.gd` | LEGACY_*_PATH constants | Era-profile driven |

### GDScript (`game/src/ui/`, `game/src/rules/`)

| Module | Current | Target |
|--------|---------|--------|
| `ww1_character_library.gd` | `res://game/assets/ww1/...` | `res://game/assets/eras/ww1/...` |
| `ww1_pocket_world.gd` | `res://game/assets/ww1/pocket/...` | `res://game/assets/eras/ww1/pocket/...` |
| `era_registry.gd` | Some WW1 hardcoded | Fully registry-driven |
| `content_service.gd` | Legacy paths | Era-profile driven |

### Tests

| Test File | Migration |
|-----------|-----------|
| `game/tests/unit/core/test_combat_ballistics.py` | Use WW1 weapons from kit |
| `tests/unit/model_assets_test.gd` | Validate WW1 GLBs |
| `tests/unit/loading_screen_test.gd` | Remove legacy references |
| `tests/unit/content_service_test.gd` | Update to WW1 paths |
| All `lookdev/trench_runtime/*.gd` | Update asset paths |

---

## 5. era_profiles.json Updates

### Current preload content paths (excerpt):
```json
"preload": {
  "content": [
    "res://game/data/ww1/roles_ww1.json",
    "res://game/data/ww1/missions_ww1.json",
    "res://game/data/ww1/sector_ancre_juniper.json",
    "res://game/data/ww1/identity_ww1.json",
    "res://game/data/ww1/kit_ww1.json",
    ...
  ],
  "assets": [
    "res://game/assets/ww1/characters/british/british_rifleman_lod0.glb",
    ...
  ]
}
```

### After migration:
```json
"preload": {
  "content": [
    "res://game/data/eras/ww1/roles_ww1.json",
    "res://game/data/eras/ww1/missions_ww1.json",
    "res://game/data/eras/ww1/sector_ancre_juniper.json",
    "res://game/data/eras/ww1/identity_ww1.json",
    "res://game/data/eras/ww1/kit_ww1.json",
    ...
  ],
  "assets": [
    "res://game/assets/eras/ww1/characters/british/british_rifleman_lod0.glb",
    ...
  ]
}
```

---

## 6. Validation & Verification

### Commands to run after migration:

```bash
# Full verification
python tools/dev.py verify

# Content validation specifically
python tools/validate_content.py

# All Python tests
python tools/dev.py coverage

# GDScript tests
python tools/dev.py godot-test --parallel 4

# Net smokes (after Phase 4)
python tools/dev.py net-smoke --auto
python tools/dev.py net-smoke --auto --mode mission
```

### Expected outcomes:
- All path references resolve correctly
- No legacy content loader calls
- Branch coverage >= 95% maintained
- Net smokes pass with WW1 runtime

---

## 7. Rollback Plan

If migration breaks tests:

1. Check out pre-migration commit
2. Verify what broke
3. Search for missed path references:
   ```bash
   grep -r "game/assets/ww1/" --include="*.gd" --include="*.py"
   grep -r "game/data/ww1/" --include="*.gd" --include="*.py"
   ```
4. Update missed references
5. Re-run verification

---

## 8. Post-Migration Checklist

- [ ] All WW1 data moved to `game/data/eras/ww1/`
- [ ] All WW1 assets moved to `game/assets/eras/ww1/`
- [ ] `era_profiles.json` preload paths updated
- [ ] All Python loaders updated
- [ ] All GDScript loaders updated
- [ ] All tests updated
- [ ] All probes updated
- [ ] `python tools/dev.py verify` passes
- [ ] `python tools/dev.py coverage` passes >= 95%
- [ ] `python tools/dev.py godot-test` passes
- [ ] Legacy files deletion checklist ready (waiting Phase 4)

---

**Next:** Begin data/assets move, starting with creating directories and updating `era_profiles.json`.
