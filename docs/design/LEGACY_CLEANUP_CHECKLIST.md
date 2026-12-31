# Phase 5 Legacy Cleanup Checklist

**Status:** Audit complete. Deletion pending Phase 4 smokes sign-off.
**Last updated:** 2026-12-31
**Owner:** Phase 5 cleanup task

## 1. Legacy WW2 Content Audit

### Files Identified for Deletion (pending Phase 4 co-op sign-off)

| File | Current Usage | Replacement | Deletion Blocker |
|------|---------------|-------------|------------------|
| `game/data/legacy_ww2_eras.json` | Content loader, tests | `era_profiles.json` WW1 profile | Phase 4 WW1 ENet co-op smokes |
| `game/data/legacy_ww2_weapons.json` | Content loader, parity tests, model assets test | WW1 weapons in `kit_ww1.json` + era profile preload | Phase 4 smokes |
| `game/data/legacy_ww2_enemies.json` | Content loader, parity tests | WW1 enemy archetypes in `enemies.json` | Phase 4 smokes |
| `game/data/legacy_ww2_missions.json` | Content loader, validation tests | `ww1/missions_ww1.json` | Phase 4 smokes |
| `game/data/legacy_ww2_maps.json` | Validation tests, content service | WW1 sector map in `sector_ancre_juniper.json` | Phase 4 smokes |

### Verification Status

- [x] All 5 legacy files identified
- [x] WW1 co-op protocol v4 (Phase 4) is the planned replacement for legacy LAN path
- [ ] Phase 4 smokes passing (blocker for deletion)
- [ ] All tests migrated to WW1 trench runtime

### Test Dependencies

**Python tests using legacy content:**
- `game/tests/unit/core/test_combat_ballistics.py` - uses legacy weapons/enemies for ballistics testing
- `game/tests/integration/content/test_loaders_validation.py` - validates legacy loaders
- `game/tests/integration/content/test_maps_missions_validation.py` - extensive legacy map/mission validation
- `tools/build_combat_parity_fixtures.py` - builds fixtures from legacy weapons

**GDScript tests using legacy content:**
- `tests/unit/model_assets_test.gd` - validates legacy weapon models exist
- `tests/unit/content_service_test.gd` - tests legacy fallback paths
- `tests/unit/loading_screen_test.gd` - references mission.tscn in loading plans

**Migration required:**
- Combat ballistics tests should use WW1 weapons from `kit_ww1.json` or `weapons.json`
- Model assets test should validate WW1 weapon GLBs
- Loading/content service tests should reference WW1 content paths

---

## 2. Legacy Mission Scene Audit

### File: `game/src/ui/mission.tscn` / `mission.gd`

**Current Usage:**
1. **ENet LAN co-op sessions** - active use via `net_smoke_driver.gd` line 146
2. **Legacy LAN fallback** - referenced in `era_profiles.json` as `legacy_fallback_scene`
3. **Net smoke tests** - `net-smoke --auto --mode mission` driver target
4. **Bootstrap smoke test** - `tests/unit/bootstrap_smoke_test.gd` references scene

**WW1 Replacement:**
- `game/src/ui/trench_mission.tscn` - WW1 trench runtime (solo flow)
- Phase 4 will implement WW1 ENet protocol v4 co-op replication

**Migration Notes:**

| Component | Current State | Target State | Notes |
|-----------|---------------|--------------|-------|
| Normal solo flow | Uses `mission.tscn` (legacy) | Uses `trench_mission.tscn` via `mission_flow.tscn` | Already migrated on `ww1/mission-flow` branch |
| ENet LAN co-op | Uses `mission.tscn` directly | Phase 4: WW1 protocol v4 with trench runtime | Blocker: Phase 4 implementation |
| Net smoke driver | `net_smoke_driver.gd:146` -> `mission.tscn` | Update to `trench_mission.tscn` or protocol v4 | Phase 4 dependency |
| Loading plan | Legacy fallback in profile | Remove `legacy_fallback_scene` field | Phase 4 dependency |
| Tests | Reference both scenes | Reference only `trench_mission.tscn` | Can migrate now |

**Deletion Checklist:**

- [ ] Phase 4 WW1 ENet protocol v4 implemented
- [ ] WW1 co-op smokes passing with trench runtime
- [ ] `net_smoke_driver.gd` updated to use WW1 runtime
- [ ] All test references migrated to `trench_mission.tscn`
- [ ] `era_profiles.json` `legacy_fallback_scene` removed
- [ ] `content_service.gd` legacy paths removed
- [ ] `legacy_ww2_*` files deleted
- [ ] `mission.tscn` and `mission.gd` deleted
- [ ] `docs/context/CURRENT_STATE.md` updated
- [ ] `docs/context/CHANGE_MAP.md` updated

---

## 3. Multi-Era Tokenization Status

### Shared Components Requiring Token-Driven Implementation

| Component | Current State | Target | Ticket |
|-----------|---------------|--------|--------|
| `ui_theme.gd` palette | Partial tokens | Full era-profile token-driven | Phase 5 |
| `command_backdrop.gd` | WW1 hardcoded | Token-driven from era profile | Phase 5 |
| `tactical_map.gd` | WW1 hardcoded | Registry-driven renderer | Phase 5 |
| `story_copy.gd` | WW1 hardcoded | Token-driven copy | Phase 5 |
| Identity catalogs | WW1 hardcoded | Era-profile token-driven | Phase 5 |
| Audio provider | WW1 manifest | Era-profile audio manifest | Phase 5 |
| Static guard | None | Guard against hardcoded era IDs | Phase 5 |

**Status:** All tokenization items are Phase 5 deferred work. Not blocking legacy deletion.

---

## 4. Flat WW1 Data/Assets Move

### Current Paths

```
game/data/ww1/
  ├── sector_ancre_juniper.json
  ├── roles_ww1.json
  ├── missions_ww1.json
  ├── kit_ww1.json
  └── identity_ww1.json

game/assets/ww1/
  ├── animations/
  ├── weapons/
  ├── characters/
  ├── trench_kit/
  ├── pocket/
  └── audio/
```

### Target Paths (Multi-Era Structure)

```
game/data/eras/ww1/
  └── (same files)

game/assets/eras/ww1/
  └── (same files)
```

### Migration Steps

1. Create `game/data/eras/ww1/` directory
2. Move all `game/data/ww1/*` files
3. Create `game/assets/eras/ww1/` directory
4. Move all `game/assets/ww1/*` files
5. Update all path references in:
   - `era_profiles.json` preload manifest
   - Python content loaders
   - GDScript asset loaders
   - Tests and probes
6. Verify `python tools/dev.py verify` passes
7. Verify `tools/validate_content.py` passes

**Status:** Not started. Blocking: None (can do independently of Phase 4).

---

## 5. Documentation Updates Required

| Document | Current Status | Updates Needed |
|----------|----------------|----------------|
| `CURRENT_STATE.md` | Updated 2026-12-30 | Phase 3/4/5 completion status |
| `CHANGE_MAP.md` | Updated 2026-12-30 | Phase 3/4/5 rows |
| `STATE_OWNERSHIP.md` | Updated 2026-12-28 | Runtime/protocol v4 ownership |
| `README.md` | Updated with WW1 info | Install/active content clarity |
| `site/index.html` | Has WW1 content | Download page WW1 release details |
| `KNOWN_ISSUES.md` | Updated 2026-12-30 | Honest gaps list |
| `RELEASE_NOTES.md` | Has playtest notes | Playtest release notes |

---

## 6. Evidence & Verification

### Required Tests

- [ ] `game/tests/unit/tools/test_release_docs.py` updated for new docs
- [ ] `tools/validate_content.py` updated for new era paths
- [ ] `python tools/dev.py verify` passes after all changes
- [ ] `CHANGE_MAP.md` has all change locations documented

### Path Migration Mapping

Documented in: `docs/design/MULTI_ERA_MIGRATION.md` (to be created)

### Truthful Status

Tracked in: `docs/context/CURRENT_STATE.md`

---

## 7. Constraints & Warnings

### DO NOT DELETE UNTIL

1. Phase 4 ENet protocol v4 smokes pass
2. All net-smoke tests use WW1 trench runtime
3. All test references migrated
4. Documentation updated

### BACKWARD COMPATIBILITY

- Legacy saves (v3 and below) are hard-reset, not migrated
- Legacy content loaders should emit warnings when used
- Migration notes should be preserved in docs

---

## 8. Implementation Order

1. **First** (independent): Flat WW1 data/assets move
2. **First** (independent): Documentation updates
3. **Second** (independent): Multi-era tokenization
4. **Blocker**: Wait for Phase 4 co-op protocol v4
5. **After Phase 4**: Migrate net-smoke driver
6. **After Phase 4**: Delete legacy files
7. **Final**: Update status docs to reflect deletion

---

**Next Action:** Begin with independent items (documentation, flat move) while Phase 4 is in progress.
