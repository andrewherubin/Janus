# Multi-Era Architecture

**Status:** Architecture contract adopted 2026-12-28; foundations seeded. WW1
is the first era, not the only era. This document is binding for all
multi-era work. It defines how Janus grows from "WW1 game" into a contracted
specialist company that takes contracts in different places **and times**
without rewriting the shell, flow, save, economy or mission loop per era.

Machine-readable validation lives in `docs/design/ww1_standards.json`
(`multi_era` block), `tools/validate_standards.py`,
`tools/validate_content.py` and
[`game/data/era_profiles.json`](../../game/data/era_profiles.json).
Implementation status is tracked truthfully in
[`docs/context/CURRENT_STATE.md`](../context/CURRENT_STATE.md).

**Signed redesign update (2026-12-28, Phase 1A company/recruitment/deeds/save-v4
rules + Phase 1B kit/Section Work rules implemented; UI/runtime/co-op pending):**
the playtest-stage
Mercenary & Section Work redesign
([`MERCENARY_AND_SECTION_WORK.md`](MERCENARY_AND_SECTION_WORK.md), sequenced
in [`PLAYTEST_ROADMAP.md`](PLAYTEST_ROADMAP.md)) replaces the v4 company
example below: save schema **v4 `janus-company-v1`** is a fresh playtest save
with **hard reset below v4 and no v3→v4 migration**, no levels/XP/
specializations/player XP/storage; personal mercenaries own a kit recipe
(`pattern_id`, kit tier, bonded mod families, wear) resolved by era kit
manifests (`content.catalogs.kit`) with no concrete item ids on the person;
company-global roster/ledger/journal/deeds/discovery/Hall/Veterans/Roll of
Honour/intake/notice/legacy/settings/onboarding live in `company`, era-scoped
completions/discovery/unlocks/onboarding flags live in `eras.<era_id>`, and
adding eras never wipes the company. Shared shell becomes 3 tabs
(`DEPLOY`/`SECTION`/`LAN`) with soft kit-derived labels and era-supplied
labels/tokens. **Landing status:** Phase 1A adds the shared company catalogs
(`company_traits.json`, `deeds.json`, `company_rules.json`), v4
company/mercenary/recruitment/deeds pure rules and additive `janus-company-v1`
save helpers (not wired into GameState/UI/runtime); Phase 1B adds the shared
kit-pattern catalog `game/data/kit_patterns.json` (`janus-kit-patterns-v1`),
WW1 manifest `game/data/ww1/kit_ww1.json` (`janus-era-kit-v1`, 8 patterns × 2
sides × 3 bounded tiers, 6 mod bindings, 8 crew tasks, `black_powder: "issue"`),
pure Python `core/kit_patterns.py` + `core/section_work.py` (resolution, 75–125
clamp, coverage/soft labels, revive/relief/credits/field stores, 1–7 scaling),
strict content validation, GDScript neutral fallback and loading-plan fields,
and Python/GDScript parity mirrors/golden fixtures replayed with WW1 and a
synthetic `test_1918_front` kit manifest. `roles_ww1.json` role/class blocks
and current runtime/UI/save-v3/code paths remain transitional until Phase 2/3.

**Seeded now (code + tests):**

- `game/data/era_profiles.json` - versioned era profile registry containing
  the active `ww1` profile (theme tokens, copy tokens, factions/sides, map
  metadata, runtime routing, preload manifest, audio manifest, save metadata,
  content/asset roots, `content.catalogs.kit` + `kit_patterns`).
- Python `game/src/content/era_profiles.py` - schema validator, `EraRegistry`,
  path resolver, mission/contract descriptor normalization, loading-plan
  builder (includes `kit_manifest`/`kit_patterns`).
- GDScript `game/src/rules/era_profile.gd` (`EraProfile`),
  `game/src/rules/era_registry.gd` (`EraRegistry`) and
  `game/src/ui/era_theme_tokens.gd` (`EraThemeTokens`) - runtime validation,
  theme/copy/faction/runtime resolution with neutral fallback and kit path
  accessors.
- Kit/Section Work pure rules + parity (Phase 1B): `game/data/kit_patterns.json`,
  `game/data/ww1/kit_ww1.json`, `game/src/core/kit_patterns.py`,
  `core/section_work.py`, `game/src/rules/kit_rules.gd`,
  `section_work_rules.gd`, `game/tests/parity/era_kit_cases.json`,
  `section_work_cases.json`, `tools/build_kit_parity_fixtures.py`, strict
  loaders/validators and additive mission/sector scaling/crew-task/lane/
  field-store/withdraw/deed/contract data. Not wired into UI/runtime/ENet yet.
- Synthetic second-era fixtures
  `game/tests/fixtures/multi_era/synthetic_era_profiles.json` and
  `synthetic_kit_test_1918.json` (test data only) plus Python and GDScript
  tests that resolve a non-WW1 era (`test_1918_front`, different palette/
  fonts/glyphs/copy/factions/map renderer/runtime scenes/save schema/kit
  labels/items/patterns/black-powder policy) with zero WW1 hardcodes.

**Mission-flow integration update (branch `ww1/mission-flow`, 2026-12-28):**
the shared mission flow/loading/result/side/copy/theme seams now consume the
registry/profile data: `EraContext` caches `EraRegistry` for shared flow
helpers; `LoadingRules`/`loading.gd` consume registry loading plans/preload/
copy/theme; `MissionRuntimeRegistry` resolves runtime/flow/legacy-LAN scenes
from profile runtime maps; `mission_flow.tscn/.gd` configures the runtime with
the resolved contract descriptor/mission definition/loading plan/seed/options,
owns pause/resume/abort and emits/applies the normalized
`janus-mission-result-v1` shape through `MissionFlowRules` to `GameState`
progression/permadeath/journal/save then Results; `ContractRules` side labels/
shorts/colours/factions/offering sides and `ContentService.active_era_profile`/
catalog paths derive from the registry; WW1 solo trench runtime is wired and
covered by the shared synthetic `test_1918_front` fixture. Still WW1-specific
or pending migration: shared UI scripts (palette/backdrop/Orders-map/onboarding/
StoryCopy), Python core contract defaults/identity/top-level catalogs/audio
provider/SessionNet payloads, save schema v4, era selector/cross-era UX, flat
WW1 data/assets move and legacy scene cleanup. The migration table in section
11 remains the ordered backlog; do not claim those items are done until
code/tests land.

---

## 1. Core Concepts

| Concept | Owner / Scope | Meaning |
|---|---|---|
| **Company** | Persistent across all eras | Janus Company is the player's out-of-time contracted specialist outfit. The roster of personal mercenaries (permadeath, identity/look/origin, traits max 3, kit recipe pattern/tier/mods/wear, wounds, deeds/scars/record), company ledger, draft intake/notice, Hall of Fame, Veterans, Roll of Honour, legacy/cosmetic fixtures, journal/citations, settings/onboarding and global discovery live on the company and survive era switches. Signed redesign supersedes the inherited class/XP/rarity/storage layer (design only; see `MERCENARY_AND_SECTION_WORK.md`). |
| **Era** | Content pack + profile | A time/place fictionalized theatre (first: `ww1`, 1916 Somme/Ancre). Identified by a stable `era_id`. Owns its profile, catalogs, rules extensions, assets, audio, copy and mission runtime scene(s). Eras are data/asset packs, not engine forks. |
| **World / Period / Region** | Era-scoped metadata | `world.period` (e.g. `1916-09`), `world.year`, `world.region`, `world.sector_id`, `world.pocket_id`. Used by the shell for temporal labels, filtering and the Orders board. Multiple eras may share the same region or reuse a map; an era never requires a new engine binary. |
| **Era Profile / Theme / Copy / Content Pack** | Data (`era_profiles.json` + era pack) | One profile entry describes everything shared components need to present and route an era: palette/fonts/glyphs/backdrop/emblem/map renderer/audio bed, copy tokens (era label, title, tagline, date/place, loading title, briefing/onboarding strings), factions/sides/default side, catalog + asset roots, audio manifest, runtime kind -> scene map, preload manifest, expected save schema. |
| **Contract** | Host-authoritative runtime data | A company order to deploy to an era/time/place with a side, mission, risk and reward. Normalized cross-era descriptor (schema `janus-contract-descriptor-v1`): `contract_id`, `era_id`, `mission_id`, `mission_kind`, `runtime_kind`, `mission_scene`, `map_renderer`, `map_id`, `site_id`, `player_side` + label/short/color/faction key, `is_hard`, `reward_multiplier`, hidden flags, `theme_id`, `audio_bed`. Hidden risk/reward, lock-in and roster invariants remain. |
| **Mission Runtime kind + Registry** | Profile `runtime` block + scene registry | A mission runtime is the gameplay implementation for a kind (`trench`, future `urban`, `field`, ...). The profile maps runtime kinds to scenes (`runtime.mission_runtime_scenes`), maps mission kinds (`assault`/`defense`/...) and individual mission ids to runtime kinds, and lists `default_mission_id`/`mission_ids`. The shared flow never hardcodes `mission.tscn` or `trench_mission.tscn`; it resolves through the registry. |
| **MissionRuntime contract** | Runtime scene/script implementing the interface | Typed options in, `MissionResult` out. Host remains authoritative for outcomes/snapshots; runtime reports objective/casualty/reward/stat facts through the normalized result. |
| **MissionResult** | Host -> Results screen | Normalized deployment result (section 4). Era-specific stats live in `stats.extras`; shared Results/debrief renders the schema, not era scripts. |
| **LoadingPlan** | Local presentation | Derived from profile preload manifest + mission/contract; ordered units `{path, kind, stage}` plus title/theme/badge/audio bed. Loading UI is era-agnostic. |
| **Audio profile / manifest** | Era pack | Shared `AudioManager`/bus/volume/settings/accessibility framework; each era supplies its manifest path, schema, bus profile, ambience bed, UI profile and asset root. No synthetic tones or era-specific assumptions in shared audio code. |
| **Asset roots / provenance** | Era pack | All era assets live under the profile's `content.asset_roots` and per-asset manifests/provenance; shared shell/logo/theme fallback code only. CC0/PD default, CC-BY written approval, provenance manifest required (see `ww1_standards.json`). |

---

## 2. Company vs Era-Scoped State (Save Evolution)

### 2.1 What is global vs era-scoped

| Layer | Fields | Rule |
|---|---|---|
| **Company global** (persists across eras, never wiped when adding an era) | target `janus-company-v1` `company` block: id/seed, ledger+entries, cycle/contract counters, fees/pensions paid, roster (uuid, origin snapshot, look, recruit_tier, traits, kit recipe pattern/tier/mods/wear, wounded, deeds, scars, record), intake/notice draft, Hall of Fame, Veterans, Roll of Honour (memorial), legacy fixtures/Benevolent Fund, journal (entries annotated era/contract/mission/side), discovery entries, settings/onboarding | Survives era switches and new-era installs. Permadeath/no-regen invariants apply globally; current v3 code still stores the inherited profile/roster/XP shape until Phase 1. |
| **Era-scoped** (`profile.eras[era_id]`) | mission completions/records, per-era discovery (enemies, POIs, codex entries), per-era unlocks/purchases/progression flags, per-era campaign progress, tutorial completion, faction/reputation standing (future), contract history counts | Stored per era id; adding a new era creates an empty entry without touching other eras. |
| **Transient / mission** | active contract selection, lock-in state, deployment session, mission runtime snapshot, host-authoritative sector state | Never persisted as company progress beyond journal/results; host ownership rules unchanged. |

### 2.2 Schema versions

- **v3 (current, implemented):** single-era WW1 profile with
  `profile.era_pref = "ww1"`, roster/player XP/journal/settings. The v2->v3
  **hard reset** (Gate 0) cleared WW2 progress once; it is a one-time pivot
  policy, not a pattern for future eras.
- **v4 (signed off 2026-12-28, not implemented):** multi-era company save
  `janus-company-v1` (full schema, person record and field rules in
  [`MERCENARY_AND_SECTION_WORK.md`](MERCENARY_AND_SECTION_WORK.md) §1):
  ```json
  {
    "version": 4,
    "schema": "janus-company-v1",
    "active_era_id": "ww1",
    "company": {
      "id": "...",
      "seed": 1916,
      "ledger": {"funds": 120, "entries": []},
      "cycle": 0,
      "contracts_settled": 0,
      "fees_earned": 0,
      "pension_total_paid": 0,
      "roster": [],
      "intake": {"cycle": 0, "nonce": 0, "era_id": "ww1", "candidates": []},
      "notice": {"cycle": 0, "used": false, "tier": null, "cost": 0, "pattern_choice": null, "candidates": []},
      "hall_of_fame": [],
      "veterans": [],
      "memorial": [],
      "legacy": {"fixtures": [], "benevolent_fund": 0},
      "journal": {"entries": []},
      "discovery": {"entries": []},
      "settings": {},
      "onboarding": {}
    },
    "eras": {
      "ww1": {
        "completions": {}, "discovery": {}, "unlocks": {},
        "onboarding_seen": false, "contracts_completed": 0
      }
    }
  }
  ```
- **v3 -> v4 policy (playtest-stage):** **hard reset below v4, no migration.**
  Loading any v3-or-older save/backup clears old saves/journal/backups and
  writes a fresh v4 profile (matching the existing v2->v3 hard-reset policy);
  v4 backups/atomic recovery remain local-only. Per the signed redesign there
  is no legacy XP/level/specialization/player-level/storage schema to carry
  forward.
- **Future era additions (v4+):** adding an era adds a profile entry, era
  pack/manifest and `eras.<era_id>` bucket lazily. Never wipe the company for
  a new era. Only an explicitly approved, documented destructive reset may
  clear progress.
- **Profile `save` metadata:** each era profile states `expected_schema`,
  `active_era_field`, `hard_reset_below_schema` (current target: `4` with
  `active_era_field="active_era_id"`), `company_global_fields` (roster,
  ledger, journal, deeds, discovery, hall_of_fame, veterans, memorial,
  intake/notice jobs, legacy, settings, onboarding) and `era_scoped_fields`
  (completions, discovery, unlocks, onboarding_seen, contracts_completed).

---

## 3. Era Profile Registry Schema (`janus-era-profiles-v1`)

File: `game/data/era_profiles.json` (validated by
`content.era_profiles.load_era_profiles` and `EraRegistry.validate_registry`).

```json
{
  "schema": "janus-era-profiles-v1",
  "default_era": "ww1",
  "profiles": {
    "<era_id>": {
      "schema": "janus-era-profile-v1",
      "era_id": "<era_id>",
      "world": {"period": "1916-09", "year": 1916, "region": "...", "sector_id": "...", "pocket_id": "..."},
      "copy": {
        "era_label": "...", "title": "...", "tagline": "...",
        "date_label": "...", "place_label": "...", "setting": "...",
        "loading_title": "...", "boot_tags": ["..."],
        "company_name": "...", "company_kicker": "...", "boot_description": "...",
        "results_kicker": "...", "briefing_company_note": "...", "briefing_tip": "..."
      },
      "theme": {
        "id": "...", "backdrop": "...", "emblem": "...", "map_renderer": "...",
        "era_badge": "...", "audio_bed": "...",
        "tokens": {"bg": "#RRGGBB", "...": "30 required color tokens"},
        "fonts": {"display": 34, "title": 26, "heading": 19, "body": 15, "small": 13, "micro": 11},
        "glyphs": {"company": "compass", "contract": "contracts", "roster": "mercenaries", "recruit": "recruit", "kit": "armory", "mission": "trench", "briefing": "manual", "victory": "check", "defeat": "skull", "casualty": "medic", "extract": "extract", "lobby": "signal", "loading": "rotate", "backdrop": "trench"}
      },
      "factions": {
        "sides": {"<side_id>": {"label": "...", "short_label": "...", "color": "#RRGGBB", "faction_key": "...", "order": 0}},
        "player_sides": ["<side_id>", "..."],
        "default_side": "<side_id>"
      },
      "content": {
        "pack_id": "...", "layout": "flat_legacy|era_pack", "data_root": "res://game/data/...",
        "catalogs": {"weapons": "res://...", "enemies": "res://...", "maps": "res://...", "missions": "res://...", "roles": "res://...", "identity": "res://...", "eras": "res://..."},
        "asset_roots": {"characters": "res://...", "weapons": "res://...", "audio": "res://...", "...": "res://..."},
        "manifests": {"...": "res://..."},
        "provenance": ["res://..."]
      },
      "map": {"renderer": "...", "map_id": "...", "sector_id": "...", "region_label": "...", "date_label": "...", "sector_label": "..."},
      "audio": {"manifest": "res://...", "schema": "...", "runtime_module": "...", "bus_profile": "...", "ambience_bed": "...", "ui_profile": "..."},
      "runtime": {
        "kind": "trench",
        "mission_runtime_scenes": {"trench": "res://game/src/ui/trench_mission.tscn"},
        "mission_kind_runtime": {"assault": "trench", "defense": "trench"},
        "mission_overrides": {"<mission_id>": "<runtime_kind>"},
        "default_mission_id": "...",
        "mission_ids": ["..."],
        "legacy_fallback_scene": "res://game/src/ui/mission.tscn",
        "preload": {"content": ["res://..."], "shaders": ["res://..."], "audio": ["res://..."], "scenes": ["res://..."]}
      },
      "save": {
        "expected_schema": 3, "active_era_field": "profile.era_pref",
        "hard_reset_below_schema": 3,
        "company_global_fields": ["..."], "era_scoped_fields": []
      }
    }
  }
}
```

Validation contract (enforced in Python and GDScript; `validate_content.py`
also checks that production profiles reference existing catalogs, asset roots
and audio manifests in `eras.json`):

- Required non-empty strings/objects/lists as shown; profile `era_id` must
  match its registry key; `default_era` must exist in `profiles`.
- Theme tokens: all 30 color tokens `#RRGGBB`; all 6 font sizes positive
  integers; all 14 glyph semantic keys non-empty.
- `map.renderer` must equal `theme.map_renderer` (single renderer key).
- `factions.player_sides` non-empty, subset of `sides`; `default_side` is a
  selectable side.
- All paths are safe `res://` paths (no `..`, no backslashes); scene paths end
  in `.tscn`; `runtime.kind`, `mission_kind_runtime` and `mission_overrides`
  values must reference runtime kinds declared in `mission_runtime_scenes`.
- `default_mission_id` must be listed in `mission_ids`; `preload` contains
  `content` (non-empty), `shaders`, `audio`, `scenes` lists.
- `save.expected_schema >= 1`; `0 <= hard_reset_below_schema <= expected_schema`.
- Unknown extra keys are allowed for forward-compatible expansion; schema
  changes bump `janus-era-profile-v1` -> `v2` and loaders must reject
  incompatible versions clearly.

### 3.1 Runtime resolvers (implemented)

Python (`game/src/content/era_profiles.py`) and GDScript
(`game/src/rules/era_profile.gd`, `game/src/rules/era_registry.gd`) expose the
same resolution semantics:

- `profile(era_id)` / `resolve(era_id, allow_fallback=false)` - default era for
  empty id; explicit error (Python) / `ok=false` (GDScript) for unknown; optional
  fallback to default with `fallback_used=true`. GDScript `from_path` missing/
  invalid file installs a neutral fallback profile and records
  `validation_errors`/`source_error`.
- `theme` / `copy` / `copy_value` / `theme_for` (`EraThemeTokens`) /
  `side(s)`/`player_sides`/`default_side`/`side_color`.
- `map_renderer`, `map_config`, `catalog_path`, `asset_root`, `audio_manifest`,
  `save_config`, `preload_manifest`.
- `resolve_mission(mission_def, era_id, runtime_kind)` -> normalized mission
  descriptor: runtime kind order is explicit override -> mission
  `runtime_kind` -> `runtime.mission_overrides[mission_id]` ->
  `runtime.mission_kind_runtime[mission_def.kind]` -> `runtime.kind`.
- `resolve_contract(contract, mission_def, era_id)` -> `janus-contract-descriptor-v1`
  (accepts dict or `ContractOption`/`ContractData` objects; empty side uses era
  default; invalid side/era mismatch raise/return `ok=false`).
- `build_loading_plan(mission_def, contract, era_id)` -> `janus-loading-plan-v1`
  with ordered `units` (`path`, `kind`, `stage`).
- `resolve_game_path(res_path, repo_root)` -> safe local filesystem path.

`EraThemeTokens.from_theme(theme, labels)` / `from_era_profile(profile)` parse
`#RRGGBB` tokens into `Color`s, provide `color`/`font_size`/`glyph`/
`label_text`/`label_tags` fallbacks, record `missing_tokens`, and implement
`apply_to_theme(theme)` for shared `Label`/`Button`/`LineEdit`/tooltip
typography/colors. Shared screens must read tokens through this helper instead
of hardcoding era palettes/glyphs.

---

## 4. Normalized MissionResult Schema (`janus-mission-result-v1`)

All mission runtimes (trench now, future urban/field/etc.) emit the same
result shape so Results/debrief, rewards and journaling stay era-agnostic:

```json
{
  "schema": "janus-mission-result-v1",
  "era_id": "ww1",
  "mission_id": "ww1_over_the_top",
  "contract_id": "ww1_over_the_top",
  "runtime_kind": "trench",
  "player_side": "british_commonwealth",
  "outcome": "completed|partial|aborted|failed|all_dead",
  "cause_code": "completed|aborted_pause|squad_wiped|...",
  "objectives": [
    {"id": "...", "kind": "clear", "label": "...", "completed": true, "optional": false}
  ],
  "casualties": {"dead": ["merc-uuid"], "extracted": ["merc-uuid"], "missing": []},
  "rewards": {
    "applied": true, "success": true, "multiplier": 1.0,
    "xp_per_survivor": 120, "total_xp": 240
  },
  "stats": {
    "duration_s": 620.0, "objectives_completed": 5, "kills": 14,
    "extras": {"era_specific_metric": 0}
  },
  "mission_meta": {"setting": "Juniper Trench, Somme/Ancre sector, September 1916", "weather": "misty_dawn"}
}
```

Rules: shared Results maps `outcome`/`cause_code` through generic
`StoryCopy.outcome_*` helpers; era/profile copy supplies labels and
`results_kicker`; casualties and rewards stay authoritative from host core
rules; `stats.extras` is optional presentation-only data.

## 5. MissionRuntime Contract & Registry

`MissionRuntimeRegistry` is data-driven from profile
`runtime.mission_runtime_scenes` (no hardcoded era check). A runtime scene
implements:

- **Configure:** receives `ContractRuntimeConfig` = resolved contract
  descriptor + mission definition + loading plan + theme/copy tokens + host
  options (`player_side`, `seed`, co-op membership). Runtime must not re-read
  era globals or assume WW1 ids.
- **Start/step:** host-authoritative sim step/snapshots; clients only apply
  host snapshots (existing invariants). World/terrain/character/weapon assets
  come from profile asset roots/manifests.
- **Report:** builds `janus-mission-result-v1` and routes to shared Results.
- **Fallback:** if a runtime scene is missing, show a clear error/return to
  Command Post; GDScript registry fallback profile routes to a safe scene.
  Until the WW1 trench runtime lands, the temporary legacy mission scene
  (`runtime.legacy_fallback_scene`) keeps the current playable loop working
  and is deleted when no longer referenced.

## 6. Loading Plan, Audio Profile & Asset Governance

- **Loading plan:** built from profile `runtime.preload` + mission/contract;
  `LoadingPlanBuilder` replaces hardcoded `LoadingRules.CONTENT_PATHS`/
  `AUDIO_PATHS`/`SHADER_PATHS`/`MISSION_SCENE` and loading title copy. Stage
  labels are generic per resource kind. Camera handoff uses resolved
  `mission_scene`.
- **Audio:** profile `audio.manifest`/`schema`/`runtime_module`/`bus_profile`/
  `ambience_bed`/`ui_profile`, asset root `audio`; shared volume/settings/
  accessibility + bus/mixer framework; era packs supply recorded CC0/PD assets
  and manifest with provenance; synthetic tones remain disallowed.
- **Asset roots/provenance:** current WW1 assets remain under
  `game/assets/ww1/...` and are declared in the profile; future eras use
  `game/assets/eras/<era_id>/...`. Every committed external asset needs a
  provenance/manifest entry satisfying `ww1_standards.json` licensing.

## 7. Data / Directory Convention & Migration Mapping

Current layout (working tree, all validated):

```
game/data/era_profiles.json          # shared registry (WW1 profile embedded)
game/data/{eras,weapons,enemies,maps,missions}.json   # active WW1 catalogs (flat legacy)
game/data/ww1/{roles_ww1,identity_ww1,missions_ww1,sector_ancre_juniper}.json
game/data/legacy_ww2_*.json          # temporary legacy mission scene only; delete with it
game/assets/ww1/...                  # WW1 era assets
```

Target drop-in layout (new eras; existing WW1 pack moves in a later mechanical
step once shared loaders resolve paths through the profile):

```
game/data/era_profiles.json          # registry; may embed profiles or point to profile files
game/data/eras/<era_id>/
  era_profile.json                   # optional split profile file (same v1 schema)
  eras.json / weapons.json / enemies.json / maps.json / missions.json
  roles.json / identity.json / sector_<sector>.json / missions_<sector>.json
game/assets/eras/<era_id>/
  characters/ weapons/ terrain/ audio/ ...
```

Mapping of current files:

| Current path | Target era-pack path | Notes |
|---|---|---|
| `game/data/era_profiles.json` (`profiles.ww1`) | `game/data/era_profiles.json` (registry) + optional `game/data/eras/ww1/era_profile.json` | Registry stays shared; `layout: "eras_pack"` when split; current profile is `flat_legacy`. |
| `game/data/eras.json` | `game/data/eras/ww1/eras.json` | Shared loader validates via profile catalog path. |
| `game/data/weapons.json` | `game/data/eras/ww1/weapons.json` | Era pack owns stats/roster. |
| `game/data/enemies.json` | `game/data/eras/ww1/enemies.json` | Era pack owns archetypes/sides. |
| `game/data/maps.json` | `game/data/eras/ww1/maps.json` | Era pack owns shared sector/pocket. |
| `game/data/missions.json` | `game/data/eras/ww1/missions.json` | Era pack owns orders + side pools. |
| `game/data/ww1/roles_ww1.json` | `game/data/eras/ww1/roles.json` | Role/class/kit mapping is era data. |
| `game/data/ww1/identity_ww1.json` | `game/data/eras/ww1/identity.json` | Origins/palettes/helmets/models are era data. |
| `game/data/ww1/missions_ww1.json` | `game/data/eras/ww1/missions_rules.json` | Pure rules definitions. |
| `game/data/ww1/sector_ancre_juniper.json` | `game/data/eras/ww1/sector_ancre_juniper.json` | Era sector rules data (incl. lanes/work anchors). |
| `game/data/kit_patterns.json` | `game/data/kit_patterns.json` | Shared universal kit patterns/capabilities/mod families/crew-task templates (`janus-kit-patterns-v1`). |
| `game/data/ww1/kit_ww1.json` | `game/data/eras/ww1/kit_ww1.json` | Era kit manifest (`janus-era-kit-v1`; 8 WW1 patterns × sides × 3 bounded tiers, items, mod bindings, crew tasks, visual identity). |
| `game/data/legacy_ww2_*.json` | none (delete with legacy mission scene) | Not an era profile/pack; git history preserves legacy. |
| `game/assets/ww1/*` | `game/assets/eras/ww1/*` (later mechanical move) | Profile asset roots switch in same PR. |

Versioned validation contract: `python tools/dev.py verify` runs
`tools/validate_content.py` (profile schema + production profile file
references) and `tools/validate_standards.py` (docs/manifest/profile registry
consistency). New era PRs must add schema/negative tests and a synthetic-era
resolution test so shared code stays era-agnostic.

## 8. Shared UI Design System

One Command Post shell/flow (signed redesign target: `Boot -> Command Post
3 tabs [DEPLOY (Orders + Muster + read-only kit preview), SECTION (Roster/
Dossier + Hiring/Draft + Hall/Veterans/Roll of Honour + ledger), LAN] + utilities
Settings/Profile/Field Manual -> DEPLOY -> Loading -> Mission runtime ->
Results -> Command Post`), one `EraThemeTokens` engine, per-era tokens
(plus era kit-manifest labels/glyphs for patterns, kit tiers, crew tasks and
credits; current 6 internal tabs remain until Phase 2 lands):

- **Shared interaction/accessibility/text density:** focus order, keyboard
  navigation, reduced motion, high contrast, text-density budgets, sparse copy
  hierarchy, static previews (`UPDATE_ONCE`), onboarding/help structure,
  settings/profile/diagnostics. Tokens only change palette/typography/
  backdrop/emblem/glyph/labels/audio bed, never interaction behavior.
- **Per-era tokens:** 30 palette colors, 6 type sizes, 14 semantic glyphs,
  backdrop key, emblem key, map renderer key, era badge, audio bed, copy
  tokens (`era_label`, `title`, `tagline`, `date_label`, `place_label`,
  `setting`, `loading_title`, `boot_tags`, briefing/results strings). WW1's
  current khaki/feldgrau/operations-table/compass/trench-map tokens live in
  its profile; future eras (e.g. urban 1940s, cold-war, ancient/medieval)
  provide their own profile + tokens.
- **Temporal contracts UX:** Orders/Contracts present a single company board
  with an era/time selector/filter (hidden/compact with one era; era
  badges/date/place/side chips/risk/reward when multiple). Contract pins show
  era/time/place context; host lock-in/gating unchanged. Company roster is
  cross-era: mercenaries keep identity/traits/pattern/kit tier/mod families/
  deeds/scars/wear; concrete kit items resolve only through the contract
  era/side kit manifest (pattern fallback rules per
  `MERCENARY_AND_SECTION_WORK.md`). Legacy levels/XP/class/role/armory views
  are replaced by the signed personal-kit design; no shared stash exists.
- **Map renderer strategy:** shared `MapRenderer` interface keyed by
  `theme.map_renderer` / `map.renderer`: common pin/selection/legend/landmark
  contract + focusable pin tabs + selected-order brief. WW1 uses a stylized
  `trench_sector` renderer; future eras can add `cartographic_grid`,
  `urban_blocks`, `field_topographic`, etc., driven by map data rather than
  hardcoded WW1 lines/landmarks (`StrategicMapRules` becomes WW1-pack data).
- **Results/debrief/loading/onboarding:** shared screens consume
  `MissionResult`, `LoadingPlan`, profile copy and generic onboarding steps;
  era-specific onboarding steps/copy come from the profile/pack. Briefing
  tips/controls remain shared where universal; era-specific extras are
  additive tokens.

## 9. Runtime Seams & State Ownership

| Seam | Responsibility | Layer / Runtime | Implemented now? |
|---|---|---|---|
| `EraRegistry` | Load/validate profiles; resolve active/default era; theme/copy/sides/map/content/audio/preload; mission/contract/loading resolution | Python `content.era_profiles`; GDScript `rules.era_registry` | Yes (additive; shared screens not yet wired) |
| `EraProfile` | Typed profile accessors + schema validation + runtime kind/scene resolution | GDScript `rules.era_profile`; Python profile dict/validator | Yes |
| `EraThemeTokens` | Token wrapper/fallbacks + `Theme` application | GDScript `ui.era_theme_tokens` | Yes (helper only; UITheme not yet rewritten) |
| `MissionRuntimeRegistry` | runtime kind -> scene resolution + contract/result handoff | Profile data + Python/GDScript resolver + `rules/mission_runtime_registry.gd` | Yes for flow/loading scene routing (runtime + profile `flow_scene` + legacy LAN fallback); WW1 solo trench runtime wired, co-op replication/other era runtimes pending |
| `ContractRuntimeConfig` / contract descriptor | Normalize contract + mission + side + runtime/theme into runtime config | Python/GDScript registry `resolve_contract`/`resolve_mission`; flow options via `MissionFlowRules.runtime_options_for_contract` | Descriptor resolution and flow runtime options wired (contract descriptor/mission def/loading plan/side/seed/theme/copy); `ContractRules` side labels/shorts/colours/factions derive from registry; full cross-era contract board/SessionNet payload migration pending |
| `MissionResult` | Normalized deployment result schema | Host runtime -> shared Results/rewards/journal | `MissionFlowRules` normalizes runtime results and emits `janus-mission-result-v1` (objectives/casualties/rewards/stats/meta) then applies to `GameState` progression/permadeath/journal/save and Results handoff; runtime-specific native result is adapted in `MissionFlowRules`; further runtime consumers/UI token migration pending |
| `LoadingPlanBuilder` | Build ordered preload units/title/scene from profile+mission+contract | Python/GDScript registry `build_loading_plan`; `rules/loading_rules.gd`/`loading.gd` consume it | Yes: registry loading plan + profile preload manifest drive `LoadingRules`/`LoadingScreen` progress/stages/plan/handoff (solo `mission_flow` vs profile legacy fallback for active LAN) |
| `ContentPathResolver` | Map profile catalogs/asset roots/res paths to safe local paths | Python `resolve_game_path`; GDScript `EraRegistry.resolve_game_path`/getters | Yes helpers; `ContentService` still uses flat constants |
| Kit manifest / Section Work rules | Era/side recipe resolution, capability clamp, coverage/soft labels, 1–7 scaling, crew tasks/generic fallbacks, revive/relief/credits/field stores | `core/kit_patterns.py`, `core/section_work.py`; GDScript `rules/kit_rules.gd`, `section_work_rules.gd`; `era_profiles.json` `content.catalogs.kit` | Pure rules/catalogs/validators/parity implemented (Phase 1B); runtime/UI/ENet wiring pending Phases 2–4; `roles_ww1.json` blocks transitional |
| Company save v4 | Global `janus-company-v1` company + per-era buckets; hard reset below v4, **no v3→v4 migration** | `platform_services/save.py`, `app/save_service.gd`, `era_profiles.json` `company_traits`/`deeds`/`company_rules` catalogs | Pure rules/helpers/v4 save validation+fresh/reset/backup implemented (Phase 1A); active GameState/UI save remains v3 until Phase 2 wiring |

**Ownership rules:** era profiles are read-only local content selected by the
local player's `active_era_id`/contract era; contract generation/acceptance
and deployment outcomes are host-authoritative as today; mission runtime
outcomes only report through normalized `MissionResult`; theme/copy tokens
are local presentation only (never networked state); mission runtime registry
resolution must be deterministic from profile + contract/mission data.

## 10. Do / Don't Rules for Future PRs

**Do:**

- Add new eras as data/asset packs: a profile entry in `era_profiles.json`,
  catalogs/identity/missions/sector data, a `kit_<era>.json` manifest
  (`content.catalogs.kit` + preload, shared `kit_patterns.json`), validated
  per-side × 3-tier bindings/items/mod bindings/crew tasks/visual identity/
  `black_powder` policy, manifest/provenance assets, audio manifest, runtime
  scene(s) and tests; no core/shared UI edits needed for content-only eras.
- Route shared components through `EraRegistry`/`EraProfile`/`EraThemeTokens`
  /resolved descriptors instead of reading `era_id` strings or fixed paths.
- Test any shared/era-agnostic component with the synthetic era fixture
  (`test_1918_front`) in addition to WW1.
- Keep the company global and add era buckets additively. The playtest-stage
  v4 `janus-company-v1` save hard-resets older saves with **no migration**
  (fresh playtest boundary); after v4, never wipe the company when adding eras.
- Keep shared interaction/accessibility/text-density behavior identical across
  eras; vary only tokens/copy/data/assets.
- Version schema changes (`janus-era-profile-v1`, `janus-contract-descriptor-v1`,
  `janus-mission-result-v1`, save version) and validate in `dev.py verify`.

**Don't:**

- Hardcode era ids (`"ww1"`), era copy (`"Somme"`, `"1916"`, `"Ancre"`), side
  ids/colors/labels, mission scenes (`mission.tscn`/`trench_mission.tscn`),
  asset roots, loading paths, map lines/landmarks or save schema assumptions
  inside shared shell/flow/contract/content/audio components.
- Add era-specific branches (`if era == "ww1"`) to shared code; express
  differences as profile data/runtime kind/scriptable hooks.
- Put era content in `game/data/` top-level forever: new eras use
  `game/data/eras/<era_id>/`; WW1's flat layout migrates in one mechanical PR.
- Resurrect WW2 content/assets as production or make `legacy_ww2_*` a profile.
- Add a placeholder/fake production era; synthetic fixtures live only in
  `game/tests/fixtures/`.
- Bypass host authority, local-only saves, `$0` recurring cost, `$0`/CC0 asset
  governance or the 95% Python branch coverage gate.

## 11. Migration Plan from Current WW1-Active Code

Priority order: **P0** foundations (done in this change), **P1** safe wiring
behind existing outputs, **P2** UI shell token adoption, **P3** contracts/
content/identity/loading/services, **P4** save v4 + temporal company UX,
**P5** audio/assets layout + legacy cleanup. Keep WW1 outputs identical and
tests green at each step; coordinate with the in-flight mission-flow stream
(`loading.gd`/`loading_rules.gd`/`trench_mission*`/`results.gd`/`game_state.gd`/
`hub.gd`/`story_copy.gd`).

| File / spot | Current hardcoded WW1 assumption | Target generalized replacement | Priority |
|---|---|---|---|
| `docs/design/MULTI_ERA_ARCHITECTURE.md`, `MULTI_ERA_DROP_IN_GUIDE.md` | None (new) | Canonical contract + drop-in checklist | P0 done |
| `game/data/era_profiles.json` | New | WW1 profile + registry; future eras add entries | P0 done |
| `game/src/content/era_profiles.py` | New | Validator/registry/resolvers + tests | P0 done |
| `game/src/rules/era_profile.gd`, `era_registry.gd` | New | GDScript validators/accessors/resolvers + synthetic tests | P0 done |
| `game/src/ui/era_theme_tokens.gd` | New | Generic theme token/fallback/Theme helper + tests | P0 done |
| `game/src/rules/story_copy.gd` | All const copy strings are WW1 (Somme/Ancre/1916, jingo labels, briefing/onboarding) | Profile `copy` tokens via `EraRegistry/EraThemeTokens`; keep `StoryCopy` outcome/control helpers generic; WW1 strings live in profile/pack. Shared outcome/controls stay shared. In-flight mission-flow file: coordinate merge. | P1/P2 |
| `game/src/ui/hub.gd` | Tab labels/hardcoded "Somme/Ancre sector, September 1916", British/German legend/chip literals, side colors, role/kit wording | Tab labels/glyphs from tokens; contract meta from resolved profile copy/map config; side labels/colors from `EraRegistry`; add era/time selector/filter; roster/kit cross-era adapter | P2/P3 |
| `game/src/rules/contract_rules.gd`, `contract_data.gd`, `game/src/core/contracts.py`, `game/data/contracts` generation | `ACTIVE_ERA="ww1"`, `PLAYER_SIDES`/default side, side label/color/hardcoded WW1 branches | `ContractRuntimeConfig` from profile (era id, player_sides, labels/colors, runtime); pass registry/config; core keeps generic side parameter; hidden risk/reward/lock-in unchanged | P1/P3 |
| `game/src/rules/strategic_map_rules.gd` | Entire file is WW1 Ancre/Juniper data (lines/landmarks/pins/labels/date/region) | Move WW1 data into era pack map data; shared map renderer interface + pin model; future eras ship own renderer/data | P2/P3 |
| `game/src/ui/tactical_map.gd` | Hardcoded "BRITISH LINE"/"GERMAN LINE"/"NO MAN'S LAND", British/German side color branches, WW1 trench drawing | Generic `MapRenderer` keyed by `map_renderer`; draw data from profile/era map pack; shared pin/selection interface | P2/P3 |
| `game/src/rules/loading_rules.gd`, `game/src/ui/loading.gd` | `MISSION_SCENE`, `SHADER_PATHS`/`AUDIO_PATHS`/`CONTENT_PATHS` hardcoded WW1 paths, "Somme Deployment" fallback, `ww1` asset pool checks | Consume `build_loading_plan`/profile preload manifest + `runtime.mission_scene`; loading title from profile copy; generic resource stages/pool discovery | P1/P3 (in-flight file) |
| `game/src/ui/boot.gd` | `ww1` sentinel asset path, StoryCopy constants, hardcoded era visual refs | Profile copy tokens + profile asset root existence check; era-neutral shell visuals fallback | P2 |
| `game/src/ui/results.gd` | Default `era := "ww1"`, era chip raw contract era string, StoryCopy outcome calls | Read contract descriptor/MissionResult era/mission meta; render profile label/theme badge; generic result schema | P1/P2 (in-flight file) |
| `game/src/ui/settings.gd`, `profile.gd` | "WW1"/v3 specific copy, fixed save schema notice, hardcoded `v3`/era references | Generic save schema/active-era copy from profile/save service; hard-reset message only when `hard_reset_below_schema` applies; era switching entry | P2/P4 |
| `game/src/ui/onboarding_overlay.gd` + `story_copy.gd` onboarding | WW1 onboarding step copy/icons | Shared onboarding skeleton + profile/pack copy tokens/steps; era-specific steps additive | P2 |
| `game/src/app/content_service.gd` | `ACTIVE_ERA="ww1"`, `PLAYER_SIDES`, hardcoded catalog/roles/sector/identity paths, legacy_ww2 fallbacks, WW1 default weapon/role tables | Delegate to `EraRegistry`/`ContentPathResolver`/profile catalogs + active era; remove `legacy_ww2_*` lookups when legacy scene deleted | P1/P3 |
| `game/src/app/game_state.gd` | Default era/contract `"ww1"`, profile `era_pref="ww1"` writers, save v3 assumptions | Read active era from save/registry; default contract era from active era; v4 company/era buckets | P3/P4 (in-flight file) |
| `game/src/app/save_service.gd`, `game/src/platform_services/save.py` | Schema v3, `ACTIVE_ERA="ww1"`, v2 hard-reset wording, `era_pref` only | Schema v4 `janus-company-v1` (`company` global + `eras{}`), hard reset below v4 with no v3→v4 migration, era metadata from profile | P4/Phase 1 |
| `game/src/rules/identity_rules.gd`, `game/src/core/identity.py`, `game/data/ww1/identity_ww1.json` | `ORIGIN_ERAS=["ww1"]`, WW1 origins/palettes/helmets/gear/model variants embedded in shared rules; `IdentityRules` has hardcoded WW1 side/palette branches; WW1 character library/preview paths | Split shared name/callsign/skin/deterministic generator from era identity catalogs loaded by profile (`identity` catalog); era packs declare origins/palettes/helmets/gear/models/side mapping; `WW1CharacterLibrary` becomes era preview catalogue driven by profile asset roots/manifests | P3/P5 |
| `game/src/ui/character_asset_library.gd`, `ww1_character_library.gd`, `mercenary_model_preview.gd` | Hardcoded `"ww1"` era/pools, `res://game/assets/ww1/...` roots | Profile asset roots/manifests + era character catalogue keyed by era/faction; shared preview adapter | P5 |
| `game/src/ui/mission.gd`, `game/src/rules/mission_layout.gd`, `mission.tscn` | Legacy 2 km WW2 scene/world; `mission.gd` hardcodes WW2 POIs/weapons/era strings, `Ancre Sector, September 1916` label at runtime line | New lean WW1 `trench_mission.tscn` runtime registered via profile `runtime.mission_runtime_scenes`; shared helpers extracted; delete `mission.gd`/`mission.tscn` and `legacy_ww2_*` once trench runtime replaces them | P5 (in-flight mission-flow/runtime) |
| `game/src/net/session_net.gd`, `net_smoke_driver.gd` | Default contract era `ww1`/side `british_commonwealth`, `ww1_*` mission id heuristics | Carry `janus-contract-descriptor-v1` / era_id/mission_id/side/runtime_kind in payloads; protocol bump on change; smoke drives multiple eras via profile | P3 |
| `game/src/app/audio_manager.gd`, `ww1_audio_runtime.gd`, `game/src/rules/audio_rules.gd`, `ww1_audio_rules.gd` | Shared `AudioManager` WW2 audio catalog/settings; `WW1AudioRuntime` standalone; manifest path hardcoded in `ww1_audio_rules.gd` | Shared bus/volume/settings/pool framework; era profile audio block/manifest path + runtime module; WW1 runtime becomes era audio provider; recorded foley pending | P5 |
| `game/src/rules/ww1_*`, `game/src/core/ww1_*`, `game/data/ww1/*` rules/parity | WW1-specific rules/parity | Stay **WW1-pack-owned** (era rules modules/data + tests); shared core keeps generic contracts/combat/progression/roster; future eras add their own rules modules | stays WW1-owned |
| `game/data/*.json` active catalogs + `legacy_ww2_*` | Flat top-level WW1 catalogs; temporary legacy WW2 files | Mechanical move to `game/data/eras/ww1/` + profile catalog paths; delete `legacy_ww2_*` with legacy scene | P5 |
| `game/data/era_profiles.json` theme tokens | Palette currently duplicated in `UITheme` constants and profile tokens | `UITheme.build_theme()`/panel helpers source palette/fonts from active `EraThemeTokens`; keep constants as WW1 fallback until migrated | P2 |
| `game/src/ui/ui_theme.gd`, `command_backdrop.gd`, `command_emblem.gd`, `command_glyph.gd`, `platform_bay.gd`, `mercenary_portrait.gd` | Hardcoded khaki/feldgrau/olive palette, WW1 backdrop map lines, WW1 emblem/glyph defaults, Brodie/Stahlhelm mappings | Read tokens/backdrop/emblem/glyphs from `EraThemeTokens`/profile; shared glyph set with per-era semantic mapping; backdrop/emblem selectable by key | P2 |
| `tools/validate_content.py`, `validate_standards.py`, `check_architecture.py`, `docs/design/ww1_standards.json` | WW1-only validation/docs checks | Enforce profile schema, docs/manifest consistency, synthetic-era resolution gate, and (later) static rule against new hardcoded era ids in shared components | P0 done (foundations) |
| Shared UI/Docs tests (`ww1_ui_theme_test.gd`, `ui_polish_test.gd`, `ui_screens_revamp_test.gd`, `test_release_docs.py`, etc.) | Assert exact WW1 copy/colors/paths | Keep WW1 tests as pack expectations; add synthetic-era tests (`era_profiles_test.gd`, `era_theme_tokens_test.gd`, `test_era_profiles.py`) and shared-component token tests | P1/P2 |

**Stays WW1-pack-owned:** WW1 profile entry and copy; WW1 palette/theme
tokens; `trench_sector` map data/renderer specifics; WW1 roles/identity
catalogs (origins, palettes, Brodie/Stahlhelm, model variants); WW1 weapons/
enemies/maps/missions/sector rules data and pure rules/parity; WW1 trench
runtime scene + sector rules; WW1 character/weapon/terrain/audio assets &
provenance; WW1-specific onboarding/briefing tips; WW1 tests asserting pack
expectations.

## 12. Deferred / Open Work

- Wire `EraRegistry`/`EraThemeTokens` into `UITheme`, `StoryCopy`,
  `ContentService`, `ContractRules`, `GameState`, loading/results/hub/
  map/settings/profile (mission-flow file conflicts to merge later).
- Implement era/time selector + cross-era contract board UX and cross-era
  company roster/kit adaptation.
- Implement save schema v4 `janus-company-v1` company/per-era buckets + hard
  reset below v4 (no v3→v4 migration per signed redesign) + tests/backup
  compatibility; follow `PLAYTEST_ROADMAP.md` phases.
- Extend the implemented `MissionResult` serializer/`MissionRuntimeRegistry`/
  `mission_flow` wiring to WW1 co-op replication and shared Results/UI token
  consumption; add a second production era pack only after this contract is
  wired and tested.
- Move WW1 flat `game/data`/`game/assets` layout to `eras/ww1` and delete
  `legacy_ww2_*`/legacy mission scene when the trench runtime replaces it.
- Add static guard test forbidding new hardcoded era ids/scenes/copy in shared
  components (after migration removes the sanctioned legacy exceptions).
