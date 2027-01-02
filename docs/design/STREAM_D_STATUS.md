# Stream D - Phase 5 Implementation Status

**Date:** 2026-12-31
**Owner:** 21338aad worktree
**Branch:** `ww1/stream-d-era-pack`

---

## ✅ Completed

### 1. Flat WW1 Data/Assets Move

**Data files migrated:**
- `game/data/ww1/` → `game/data/eras/ww1/`
  - `sector_ancre_juniper.json`
  - `missions_ww1.json`
  - `roles_ww1.json`
  - `kit_ww1.json`
  - `identity_ww1.json`

**Asset files migrated:**
- `game/assets/ww1/` → `game/assets/eras/ww1/`
  - `pocket/` (pocket_kit.json, pocket.fixtures.json, *.bin terrain binaries)
  - `terrain/` (terrain_patch_128m.*, sky_overcast_soil_2k.hdr)
  - `trench_kit/` (manifest.json, textures)
  - `characters/` (british/, german/, grip_poses.json)
  - `weapons/` (smle_no1_mk3/, gewehr_98/, mills_no5/)
  - `animations/` (ww1_animation_library.res, ww1_rifle_combat_library.res)
  - `audio/` (ww1_audio_manifest.json, weapons/, ambience/, ui/)

**Verification:** All files moved successfully, directory structure intact.

---

### 2. Path Reference Updates

**Python validators/loaders:**
- ✅ `game/src/content/ww1_validation.py` - DATA_DIR, KIT_PATTERNS_PATH
- ✅ `tools/ww1_perf/validate_perf_budgets.py` - terrain/kit/chars/weapons dirs
- ✅ `tools/validate_standards.py` - sector/missions paths
- ✅ `tools/build_kit_parity_fixtures.py` - REL_*_PATH constants
- ✅ `tools/test_impact.py` - asset path guards
- ✅ `tools/build_ww1_parity_fixtures.py` - sector_path
- ✅ `tools/ww1_art/pocket_layout.py` - manifest path
- ✅ `game/tests/unit/tools/test_ww1_audio_manifest.py` - manifest path

**GDScript loaders:**
- ✅ `game/src/ui/ww1_pocket_world.gd` - POCKET_DIR, TERRAIN_DIR, KIT_DIR
- ✅ `game/src/ui/ww1_character_library.gd` - ASSET_ROOT, WEAPON_ROOT, GRIP_POSES_PATH
- ✅ `game/src/ui/boot.gd` - sentinel path
- ✅ `game/src/ui/trench_mission.gd` - SECTOR_PATH, MISSIONS_PATH, ROLES_PATH, LIBRARY_PATH, GRIP_PATH, CHAR_DIR, WEAPON_DIR
- ✅ `game/src/rules/ww1_terrain_field.gd` - DEFAULT_DIR
- ✅ `game/src/rules/recruitment_rules.gd` - IDENTITY_PATH
- ✅ `game/src/rules/ww1_audio_rules.gd` - MANIFEST_PATH

**Configuration:**
- ✅ `game/data/era_profiles.json` - All ~60+ preload content/asset paths updated

---

### 3. Verification & Testing

**Static verification:**
```
python tools/dev.py verify
✅ PASS repository guardrails
✅ PASS content validation (eras=1, weapons=10, enemies=8, maps=1, missions=2)
✅ PASS multi-era profile validation (profiles=1, default=ww1)
✅ PASS shared kit patterns validation
✅ PASS ww1 content validation (sector=juniper_pocket, nodes=18, wires=4, roles=4, weapons=10, missions=2)
✅ PASS company catalog validation
✅ PASS legacy migration content validation
✅ PASS ww1 active order binding
✅ PASS environment assets validation
✅ PASS next-era standards validation
✅ PASS WW1 performance budget validation (terrain_tris=129318, shader_fetches=8, kit_modules=42, weapon_lods=9, character_lods=8)
✅ PASS All static checks passed
```

**Unit tests:**
- ✅ `game/tests/unit/content/test_era_profiles.py` - 127 passed
- ✅ `game/tests/unit/content/test_ww1_kit_validation.py` - 6 passed
- ✅ `game/tests/unit/tools/test_ww1_audio_manifest.py` - updated path assertion

---

### 4. Documentation Created

**Migration documentation:**
- ✅ `docs/design/STREAM_D_ERA_PACK_MIGRATION.md` - Complete path mapping, merge reconciliation strategy
- ✅ `docs/design/LEGACY_CLEANUP_CHECKLIST.md` - Legacy content audit, deletion criteria (Phase 4 blocker)
- ✅ `docs/design/MULTI_ERA_MIGRATION.md` - Multi-era migration strategy and templates

**Context documentation:**
- ✅ `docs/context/CURRENT_STATE.md` - Updated with Phase 5 Stream D status
- ✅ `docs/context/CHANGE_MAP.md` - Added Phase 5 section with source/test locations

---

## ⏳ In Progress / Pending

### 5. Test Path Updates (GDScript)

**Tests requiring updates:**
- ⏳ `tests/unit/ww1_trench_mission_test.gd` - SECTOR_PATH, MISSIONS_PATH, asset paths
- ⏳ `tests/unit/loading_screen_test.gd` - asset paths in loading plan assertions
- ⏳ `tests/unit/ww1_terrain_field_test.gd` - POCKET_PATH
- ⏳ `tests/unit/ww1_rifle_anim_test.gd` - LIB_PATH, MANIFEST_PATH, GRIP_PATH
- ⏳ `tests/unit/kit_section_rules_test.gd` - WW1_PATH, MISSIONS_PATH
- ⏳ `tests/unit/ww1_ui_theme_test.gd` - asset path assertions
- ⏳ `tests/unit/era_profiles_test.gd` - legacy_fallback_scene references

**Lookdev probes requiring updates:**
- ⏳ `lookdev/trench_runtime/*.gd` - All probe SCENE_PATH constants
- ⏳ `tools/ww1_anim/*.py` and `tools/ww1_anim/*.gd` - Animation tool paths
- ⏳ `tools/ww1_art/*.py` - Art tool paths (pocket, terrain, characters, weapons)

---

### 6. Multi-Era Tokenization (Shared UI Components)

**Components to make era-token-driven:**
- ⏳ `game/src/ui/ui_theme.gd` - Palette from era profiles (currently partial)
- ⏳ `game/src/ui/command_backdrop.gd` - Backdrop renderer from era profile
- ⏳ `game/src/ui/tactical_map.gd` - Map renderer registry-driven
- ⏳ `game/src/ui/story_copy.gd` - Copy strings from era profile
- ⏳ `game/src/content/content_service.gd` - Audio provider from era profile
- ⏳ Identity catalogs from era profile
- ⏳ Static guard against hardcoded era IDs in shared components

**Status:** All components currently WW1-specific; need refactoring for multi-era support.

---

### 7. Legacy Content Deletion (Blocked by Phase 4)

**Files identified for deletion:**
- ⏳ `game/data/legacy_ww2_eras.json`
- ⏳ `game/data/legacy_ww2_weapons.json`
- ⏳ `game/data/legacy_ww2_enemies.json`
- ⏳ `game/data/legacy_ww2_missions.json`
- ⏳ `game/data/legacy_ww2_maps.json`
- ⏳ `game/src/ui/mission.tscn`
- ⏳ `game/src/ui/mission.gd`

**Deletion criteria (NOT YET MET):**
- ❌ Phase 4 WW1 ENet protocol v4 implemented
- ❌ Phase 4 smokes passing with trench runtime
- ❌ `net_smoke_driver.gd` migrated to WW1 runtime
- ❌ All test references to legacy content removed
- ❌ `era_profiles.json` `legacy_fallback_scene` removed
- ❌ `content_service.gd` legacy paths removed

**Blocker:** Phase 4 co-op protocol implementation and smokes.

---

### 8. Additional Documentation Updates

**Documents needing updates:**
- ⏳ `README.md` - Install instructions, active content description
- ⏳ `site/index.html` - Download page with WW1 release details
- ⏳ `docs/KNOWN_ISSUES.md` - Honest gaps (NavMesh, equipment effects, etc.)
- ⏳ `docs/RELEASE_NOTES.md` - Playtest release notes
- ⏳ `docs/context/STATE_OWNERSHIP.md` - Runtime/protocol v4 ownership
- ⏳ `docs/design/PLAYTEST_ROADMAP.md` - Phase 5 completion tracking

---

### 9. Test Coverage Verification

**Pending verification:**
- ⏳ `python tools/dev.py coverage` - Full Python suite (requires test path updates)
- ⏳ `python tools/dev.py godot-test --parallel 4` - GDScript tests (requires probe updates)
- ⏳ `python tools/dev.py net-smoke` - ENet smokes (Phase 4 blocker)

---

## 📋 Merge Coordination

**Parallel work reconciliation:**
- 6ae9a590 session editing mission/sector/roles/pocket content applies changes to **new `eras/ww1/` paths**
- My path reference updates are in **validator/loader code only**
- Merge strategy documented in `STREAM_D_ERA_PACK_MIGRATION.md`

**No conflicts expected with:**
- Phase 3 runtime integration (combat_rules.gd, mission_flow.gd, game_state.gd)
- Phase 4 network protocol (transport.py, session_net.gd)
- Content edits to mission/sector/roles/pocket files (different file locations)

---

## 🎯 Next Steps

1. **Update GDScript tests and probes** to reference new `eras/ww1/` paths
2. **Implement multi-era tokenization** in shared UI components
3. **Add static guard** against hardcoded era IDs in shared components
4. **Update remaining documentation** (README, site, KNOWN_ISSUES, RELEASE_NOTES)
5. **Wait for Phase 4** to complete, then:
   - Delete legacy `legacy_ww2_*` files
   - Delete `mission.tscn`/`mission.gd`
   - Remove `legacy_fallback_scene` from era_profiles.json
6. **Run full verification suite** (`verify`, `coverage`, `godot-test`)
7. **Update CURRENT_STATE.md** to mark Phase 5 complete

---

## 📊 Progress Summary

| Category | Status |
|----------|--------|
| Data/Assets Move | ✅ Complete |
| Path Reference Updates (Python) | ✅ Complete |
| Path Reference Updates (GDScript runtime) | ✅ Complete |
| Configuration (era_profiles.json) | ✅ Complete |
| Static Verification | ✅ All PASS |
| Unit Tests (Python) | ✅ Partial (need updates) |
| Unit Tests (GDScript) | ⏳ Pending updates |
| Multi-Era Tokenization | ⏳ Not started |
| Legacy Deletion | ❌ Blocked (Phase 4) |
| Documentation | ⏳ Partial (context done, site/README pending) |

**Overall:** ~50% complete (core migration done, test updates and tokenization pending)
