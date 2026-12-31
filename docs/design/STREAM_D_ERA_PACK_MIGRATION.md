# Stream D Era-Pack Migration

**Status:** In progress (Phase 5 cleanup)
**Last updated:** 2026-12-31
**Owner:** 21338aad worktree

## Path Migration Summary

### Data Files
```
game/data/ww1/           → game/data/eras/ww1/
├── sector_ancre_juniper.json
├── missions_ww1.json
├── roles_ww1.json
├── kit_ww1.json
└── identity_ww1.json
```

### Asset Files
```
game/assets/ww1/         → game/assets/eras/ww1/
├── pocket/
│   ├── pocket_kit.json
│   ├── pocket.fixtures.json
│   └── *.bin (terrain binaries)
├── terrain/
│   └── terrain_patch_128m.*
├── trench_kit/
├── characters/
├── weapons/
└── audio/
```

## Code Updates Completed

### Python Validators/Loaders
| File | Change |
|------|--------|
| `game/src/content/ww1_validation.py` | DATA_DIR → `eras/ww1`, KIT_PATTERNS_PATH fixed |
| `tools/ww1_perf/validate_perf_budgets.py` | terrain/kit/chars/weapons paths → `eras/ww1` |
| `tools/validate_standards.py` | sector/missions paths → `eras/ww1` |
| `tools/build_kit_parity_fixtures.py` | REL_*_PATH constants updated |
| `tools/test_impact.py` | Asset path guards updated |
| `tools/build_ww1_parity_fixtures.py` | sector_path references updated |
| `tools/ww1_art/pocket_layout.py` | manifest path updated |

### GDScript Loaders
| File | Change |
|------|--------|
| `game/src/ui/ww1_pocket_world.gd` | POCKET_DIR, TERRAIN_DIR, KIT_DIR |
| `game/src/ui/ww1_character_library.gd` | ASSET_ROOT, WEAPON_ROOT, GRIP_POSES_PATH |
| `game/src/ui/boot.gd` | sentinel path |
| `game/src/ui/trench_mission.gd` | SECTOR_PATH, MISSIONS_PATH, ROLES_PATH, etc. |
| `game/src/rules/ww1_terrain_field.gd` | DEFAULT_DIR |
| `game/src/rules/recruitment_rules.gd` | IDENTITY_PATH |
| `game/src/rules/ww1_audio_rules.gd` | MANIFEST_PATH |

### Configuration
| File | Change |
|------|--------|
| `game/data/era_profiles.json` | All preload content/assets paths updated (~60+ paths) |

## Parallel Work Coordination

### 21338aad (Stream D Owner)
- ✅ Era-pack path migration (code references)
- ✅ Validator/loader updates
- ⏳ Documentation updates
- ⏳ Multi-era tokenization
- ⏳ Legacy cleanup (pending Phase 4)
- ⏳ Site/download page updates

### 6ae9a590 (Feature Edits)
Content edits to be applied to **new paths**:
- ✏️ `game/data/eras/ww1/missions_ww1.json` - objective order, pacing
- ✏️ `game/data/eras/ww1/sector_ancre_juniper.json` - NML ridge sightlines
- ✏️ `game/data/eras/ww1/roles_ww1.json` - MG emplacement, sergeant archetype
- ✏️ `game/assets/eras/ww1/pocket/pocket.fixtures.json` - enemy variety
- ✏️ `game/assets/eras/ww1/pocket/` - regenerated terrain binaries
- ✏️ `game/assets/eras/ww1/terrain/` - heightfield reshape

## Merge Reconciliation

When merging branches:

1. **Content files** (missions, sector, roles, pocket data):
   - Apply 6ae9a590 edits to the **new `eras/ww1/` paths**
   - Ignore old `ww1/` paths (deleted in Stream D)

2. **Validator/loader code**:
   - Accept 21338aad path updates (already validated)
   - No content logic changes

3. **Testing**:
   - Run `python tools/dev.py verify` after merge
   - All path references should resolve to `eras/ww1/`

## Verification Status

| Check | Status |
|-------|--------|
| `python tools/dev.py verify` | ✅ PASS |
| Content validation | ✅ PASS |
| WW1 content validation | ✅ PASS |
| Next-era standards | ✅ PASS |
| WW1 performance budgets | ✅ PASS |
| Python tests | ⏳ Pending |
| GDScript tests | ⏳ Pending |

## Next Steps

1. Complete documentation updates (CURRENT_STATE, CHANGE_MAP, README, site)
2. Implement multi-era tokenization (ui_theme, command_backdrop, tactical_map, story_copy)
3. Add static guard against hardcoded era IDs in shared components
4. Prepare legacy deletion checklist (pending Phase 4 smokes)
5. Update test references to new paths
6. Final verification pass
