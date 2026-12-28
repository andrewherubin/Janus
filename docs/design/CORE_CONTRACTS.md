# Contract System - Offering & Deployment Lifecycle

**Status:** Implemented - `game/src/core/contracts.py` (pure Python, stdlib
only) and `game/src/rules/contract_data.gd` / `contract_rules.gd` (GDScript
runtime). Active era is **WW1** (`era="ww1"`); both British Commonwealth and
German Empire sides are contractable on the shared Ancre/Juniper pocket.

## Contract Options

`ContractOption`: `id`, `era` (default `"ww1"`), `is_hard`,
`reward_multiplier`, `difficulty_hidden=True`, `reward_hidden=True`,
`mission_id=None`, `player_side="british_commonwealth"`.
`reveal()` clears hidden flags and returns public fields (including
`mission_id` and `player_side`).

`generate_offering(player_level=1, rng=None, era="ww1", count=None,
mission_ids=None, player_sides=None)`:
- always produces 2-3 distinct options (`count` is clamped to 2..3)
- when `mission_ids` are supplied, each option carries a `mission_id` from the
  unique pool and binds distinct missions (clamped to the pool size when at
  least 2 missions exist); with no missions the option id falls back to
  `contract_N` and `mission_id` stays `None`
- for `era="ww1"`, `player_side` is drawn from the valid side pool (defaults
  to both British Commonwealth and German Empire) and deterministic seeded
  offerings with 2+ options mix both sides; a single-mission pool can offer
  that mission from both sides (option id suffixed `_2`)
- semantic option ids equal the bound `mission_id` (suffixed if a short pool
  forces reuse) so contract ids remain mission-resolvable
- deterministic when given a seeded `random.Random` (or Godot RNG)
- hard flag uses 40% probability per option
- reward multiplier: `1.0 + min(0.50, (player_level - 1) * 0.10)`
  (i.e. +10% per level above 1, capped at 1.5x)

`game/data/missions.json` is the active WW1 order/mission source of truth
(`ww1_over_the_top`, `ww1_stand_to`) bound to `map_id=ancre_trois_tilleuls`,
`site_id/sector_id=juniper_pocket`, `player_sides`, `anchor_side`,
`enemy_ids_by_player_side`, and `optional_objective_indices`. The Godot
`ContentService` resolves the order view for a contract's `player_side` so
enemy composition matches the opposing faction; `GameState.new_contracts()`
defaults to era `ww1` and passes both sides. `GameState.start_mission()` reveals
the contract and journals `player_side`; `SessionNet` protocol v3 carries
`mission_id` and `player_side` in the contract/start payload.

## Deployment State Machine (`DeploymentManager`)

States: `OFFERED`, `LOCKING`, `DEPLOYED`, `COMPLETED`, `ABORTED`.

| Operation | Rule |
|-----------|------|
| `select_contract(option, roster)` | Requires valid side (or blank), non-empty roster; enters `LOCKING`; stores selected option |
| `lock_in(contract_id, roster)` | Requires matching selected id and non-empty roster |
| `set_all_players_locked(bool)` | Host sets party-wide lock-in status |
| `start_deployment(contract_id, roster)` | Requires matching id, non-empty roster, `LOCKING`, and all players locked; enters `DEPLOYED` |
| `finalize_rewards(success)` | Requires `DEPLOYED`; success -> `COMPLETED` with multiplier; failure -> `ABORTED` with `multiplier=0.0` |
| `abort_unresolved()` | Marks deployment `ABORTED` (no rewards) |

Hidden risk/reward, lock-in gating, roster cap and permadeath rules remain
unchanged.

## Tests

`game/tests/unit/core/test_contracts_missions.py`,
`game/tests/integration/core/test_paper_loop.py`,
`game/tests/integration/core/test_combat_vertical_slice.py`;
GDScript `tests/unit/contract_mission_binding_test.gd`,
`strategic_map_test.gd`, `game_state_mission_test.gd`,
`ui_screens_revamp_test.gd`.

## Multi-Era Contract Descriptor & Runtime Config (Foundations Seeded 2026-12-28)

- Canonical design: `docs/design/MULTI_ERA_ARCHITECTURE.md` (contracts are
  era/time/place/side/mission orders normalized as
  `janus-contract-descriptor-v1`; future eras are added as data/asset packs).
- `game/src/content/era_profiles.py` `EraRegistry.resolve_contract` and
  GDScript `game/src/rules/era_registry.gd` `EraRegistry.resolve_contract`
  normalize a contract (dict or `ContractOption`/`ContractData`) + mission
  record + profile into: `contract_id`, `era_id`, `mission_id`,
  `mission_kind`, `runtime_kind`, `mission_scene`, `map_renderer`, `map_id`,
  `site_id`, `player_side` + `player_side_label`/`short`/`color`,
  `faction_key`, `is_hard`, `reward_multiplier`, `difficulty_hidden`,
  `reward_hidden`, `theme_id`, `audio_bed`. Empty side resolves to the era's
  `default_side`; unknown eras/sides/mismatched mission eras fail
  (`EraProfileError` in Python, `ok=false` in GDScript). `resolve_mission`
  resolves runtime kinds via explicit -> mission `runtime_kind` -> mission
  override -> mission kind map -> default; `build_loading_plan` emits ordered
  preload units/title/scene (`janus-loading-plan-v1`).
- Profile `factions` is the source for player sides, labels/colors and default
  side (WW1: `british_commonwealth`/`german_empire`, default
  `british_commonwealth`; synthetic test era: `north_compact`/`south_league`).
- Status: resolver + descriptor logic implemented and tested (`test_era_profiles.py`,
  `tests/unit/era_profiles_test.gd`); **not yet wired** into
  `core/contracts.py`, `ContractData`/`ContractRules`, `GameState`,
  `SessionNet` payloads or the cross-era Orders/era-selector UI. Current WW1
  defaults (`ACTIVE_ERA = "ww1"`, fixed side table) remain until that migration
  lands; see architecture doc migration table.

## Planned (Not Implemented)

- Wire normalized contract descriptors / `ContractRuntimeConfig` into core +
  GDScript contract generation, `GameState`, session payloads, Orders UI and
  cross-era contract board/era-time selector
- Per-contract reward detail tables beyond multiplier; contract-board final
  WW1 visual re-theme
- Objective templates embedded directly per contract (currently shared
  mission/order records with optional indices)
