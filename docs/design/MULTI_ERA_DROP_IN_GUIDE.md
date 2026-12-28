# Multi-Era Drop-In Guide

**Status:** Quick checklist/template for adding a future era without editing
shared shell/flow/economy code. Read
[`MULTI_ERA_ARCHITECTURE.md`](MULTI_ERA_ARCHITECTURE.md) first; schema details
live there and in [`game/data/era_profiles.json`](../../game/data/era_profiles.json).
Budgets/licensing/gates live in [`docs/design/ww1_standards.json`](ww1_standards.json).
WW1 remains the first era; no fake/placeholder production era is allowed.
Synthetic eras for tests live only under `game/tests/fixtures/`.

## Checklist

1. **Era Profile:** add `<era_id>` to `game/data/era_profiles.json` (or split
   to `game/data/eras/<era_id>/era_profile.json` with registry entry). Supply
   `world`, `copy`, `theme` (30 color tokens, 6 fonts, 14 glyphs, backdrop/
   emblem/map renderer/era badge/audio bed), `factions` (sides/player sides/
   default side/colors), `content` (catalog + asset roots/manifests/
   provenance), `map`, `audio`, `runtime` (kinds -> scenes, mission kind/override
   mapping, default mission, preload manifest), `save` metadata.
2. **Era Pack Data:** add catalogs under `game/data/eras/<era_id>/`
   (`eras.json`, `weapons.json`, `enemies.json`, `maps.json`, `missions.json`,
   `identity.json`, era-specific sector/mission rules data, and per the signed
   Mercenary & Section Work design `kit_<era>.json` — universal patterns are
   resolved by the era kit manifest; see `MERCENARY_AND_SECTION_WORK.md` §2/§7
   and `PLAYTEST_ROADMAP.md`) and validate them with strict Python/GDScript
   validators in the same PR. The era also needs its kit manifest (detailed
   in step 8 below).
3. **Assets & Provenance:** put era art/audio/terrain under
   `game/assets/eras/<era_id>/...` with `manifest.json`, `PROVENANCE.md` and
   license files (CC0/PD default; CC-BY written approval; no BBC/Sonniss/
   unverified packs); update profile asset roots/manifests. Audio supplies
   `<era_id>_audio_manifest.json` (48 kHz, layered, loudness/limiter targets).
4. **Mission Runtime:** implement runtime scene(s) registered in
   `runtime.mission_runtime_scenes`; runtime receives resolved
   `ContractRuntimeConfig` and reports `janus-mission-result-v1`. Add no era
   branches to shared flow; host authority/determinism/net invariants hold.
5. **Theme/Copy/Factions Wiring:** shared screens consume
   `EraRegistry`/`EraThemeTokens` (no hardcoded era ids/copy/colors/scenes in
   shared components); map renderer key resolves a shared map-renderer
   implementation.
6. **Save/Company:** signed playtest save schema v4 `janus-company-v1`
   (hard reset below v4, no v3→v4 migration) keeps company roster (with
   personal kit recipes/deeds/scars), ledger, journal, discovery, Hall,
   Veterans, Roll of Honour, intake/notice, legacy, settings/onboarding global;
   era-specific completions/discovery/unlocks/onboarding/contract counts go in
   `eras.<era_id>`. Adding an era must not wipe the company; hard reset only
   for an approved one-time pivot.
7. **Tests:** add Python loader/schema/negative tests, a synthetic-era
   resolution test if shared code changed, GDScript tests for theme/runtime/
   contract descriptors, and a runtime/mission smoke. Use the synthetic
   fixture below.
8. **Kit Manifest (Mercenary & Section Work):** universal capabilities/mod
   families/patterns/crew-task templates live once in
   `game/data/kit_patterns.json` (`janus-kit-patterns-v1`); each era supplies
   one `kit_<era>.json` (`janus-era-kit-v1`):
   1. Add the manifest path to the era profile as `content.catalogs.kit`
      (plus shared `kit_patterns` path if not using the loader default) and
      include both in `runtime.preload.content`; loading plans also expose
      `kit_manifest` / `kit_patterns`.
   2. Ship `kit_<era>.json` with `supported_patterns` (subset of universal
      patterns + only explicit era extensions), all pattern bindings for every
      side × `issue`/`veteran`/`signature` (3–7 items per kit; issue baseline,
      one +1 upgrade per tier step), `items` with `era_id` / `sides` /
      0–6 capability ratings / optional `firearm`, all 6 `mod_bindings`, 8–9
      `crew_tasks` with valid `generic_source` and `generic_seconds >
      fast_seconds` (revive/`treat_casualty` optional, never required),
      `trait_domains`, per-side `visual_identity`, `balance_policy` (0.20
      total / +1 domain), and `black_powder` (`none` / `siege_only` / `issue`).
   3. Validate every pattern core contract, tier caps/monotonicity, 3–7
      unique era/side-legal items (zero cross-era/wrong-side), no player
      firearms when `black_powder != "issue"`, every shared trait/mod family
      hooks at least one era `trait_domains` entry, every required crew task
      has a slower generic fallback, and add a synthetic second-era kit
      manifest test in Python + GDScript (no WW1 labels/items in shared rules).
   4. Shared UI/runtime reads era labels/tokens/glyphs from the manifest
      (`EraRegistry.kit_manifest_path()` / `kit_patterns_path()`), never
      hardcodes WW1 pattern/tier/task labels; resolution/coverage/revive/
      scaling/field-store logic lives in shared `core/kit_patterns.py` +
      `core/section_work.py` with GDScript parity mirrors.
   5. A manifest alone is data-only. A real era still needs runtime scene(s),
      authored/CC0-PD assets, audio, provenance, validated theme/copy/save
      metadata and Gate sign-off before promotion out of fixtures; never
      register a synthetic/fake production era in `game/data`.

## Profile Template (schema `janus-era-profile-v1`)

```json
{
  "schema": "janus-era-profiles-v1",
  "default_era": "ww1",
  "profiles": {
    "<era_id>": {
      "schema": "janus-era-profile-v1",
      "era_id": "<era_id>",
      "world": {"period": "YYYY-MM", "year": 1944, "region": "...", "sector_id": "...", "pocket_id": "..."},
      "copy": {
        "era_label": "...", "title": "...", "tagline": "...",
        "date_label": "...", "place_label": "...", "setting": "...",
        "loading_title": "...", "boot_tags": ["..."],
        "company_name": "Janus Company", "briefing_tip": "..."
      },
      "theme": {
        "id": "<era_theme_id>", "backdrop": "...", "emblem": "...",
        "map_renderer": "...", "era_badge": "...", "audio_bed": "...",
        "tokens": {"bg": "#RRGGBB", "...": "all 30 required tokens"},
        "fonts": {"display": 32, "title": 25, "heading": 18, "body": 14, "small": 12, "micro": 10},
        "glyphs": {"company": "...", "contract": "...", "roster": "...", "recruit": "...", "kit": "...", "mission": "...", "briefing": "...", "victory": "...", "defeat": "...", "casualty": "...", "extract": "...", "lobby": "...", "loading": "...", "backdrop": "..."}
      },
      "factions": {
        "sides": {"<side_id>": {"label": "...", "short_label": "...", "color": "#RRGGBB", "faction_key": "...", "order": 0}},
        "player_sides": ["<side_id>"],
        "default_side": "<side_id>"
      },
      "content": {
        "pack_id": "<era_id>_core", "layout": "era_pack",
        "data_root": "res://game/data/eras/<era_id>/",
        "catalogs": {
          "eras": "res://game/data/eras/<era_id>/eras.json",
          "weapons": "res://game/data/eras/<era_id>/weapons.json",
          "enemies": "res://game/data/eras/<era_id>/enemies.json",
          "maps": "res://game/data/eras/<era_id>/maps.json",
          "missions": "res://game/data/eras/<era_id>/missions.json",
          "roles": "res://game/data/eras/<era_id>/roles.json",
          "identity": "res://game/data/eras/<era_id>/identity.json",
          "kit": "res://game/data/eras/<era_id>/kit_<era_id>.json",
          "kit_patterns": "res://game/data/kit_patterns.json"
        },
        "asset_roots": {
          "characters": "res://game/assets/eras/<era_id>/characters/",
          "weapons": "res://game/assets/eras/<era_id>/weapons/",
          "audio": "res://game/assets/eras/<era_id>/audio/"
        },
        "manifests": {"audio": "res://game/assets/eras/<era_id>/audio/manifest.json"},
        "provenance": ["res://game/assets/eras/<era_id>/PROVENANCE.md"]
      },
      "map": {
        "renderer": "<same as theme.map_renderer>", "map_id": "...",
        "sector_id": "...", "region_label": "...", "date_label": "...", "sector_label": "..."
      },
      "audio": {
        "manifest": "res://game/assets/eras/<era_id>/audio/<era_id>_audio_manifest.json",
        "schema": "janus-<era_id>-audio-manifest-v1", "runtime_module": "...",
        "bus_profile": "...", "ambience_bed": "...", "ui_profile": "..."
      },
      "runtime": {
        "kind": "<default_runtime_kind>",
        "mission_runtime_scenes": {"<runtime_kind>": "res://game/src/ui/<era_runtime>.tscn"},
        "mission_kind_runtime": {"assault": "<runtime_kind>"},
        "mission_overrides": {},
        "default_mission_id": "<mission_id>",
        "mission_ids": ["<mission_id>"],
        "preload": {
          "content": ["res://game/data/eras/<era_id>/era_profile.json"],
          "shaders": [], "audio": [],
          "scenes": ["res://game/data/eras/<era_id>/<runtime_scene>.tscn"]
        }
      },
      "save": {
        "expected_schema": 4, "active_era_field": "active_era_id",
        "hard_reset_below_schema": 0,
        "company_global_fields": ["roster", "ledger", "journal", "deeds", "hall_of_fame", "veterans", "memorial", "settings"],
        "era_scoped_fields": ["completions", "discovery", "unlocks"]
      }
    }
  }
}
```

## Synthetic Era Fixture

`game/tests/fixtures/multi_era/synthetic_era_profiles.json` defines
`test_1918_front` (theme `test_era_cartographic`, map renderer
`cartographic_grid`, sides `north_compact`/`south_league`, runtime kinds
`urban_field`/`trench`, copy "Test Era 1918", save schema 4) and
`game/tests/fixtures/multi_era/synthetic_kit_test_1918.json` supplies its
synthetic kit manifest (distinct labels/items/5-pattern subset/pattern
fallback/siege-only black powder + unbound siege prop). Both are test data
only and are resolved by `game/tests/unit/content/test_era_profiles.py`,
`tests/unit/era_profiles_test.gd`, `tests/unit/era_theme_tokens_test.gd` and
the kit/Section Work parity tests (`kit_section_parity_test.gd`,
`kit_section_rules_test.gd`, `test_kit_patterns.py`,
`test_kit_section_parity_fixtures.py`) to prove shared helpers have no WW1
hardcodes. Copy them as a starting point for new negative/resolution tests;
never register synthetic eras in production `game/data/era_profiles.json`.

## Validation Commands

```bash
python tools/dev.py verify
python tools/dev.py test
python tools/dev.py coverage
python tools/dev.py godot-test --godot "C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe"
```
