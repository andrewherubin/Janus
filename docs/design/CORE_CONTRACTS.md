# Contract System - Offering & Deployment Lifecycle

**Status:** Implemented - `game/src/core/contracts.py` (pure Python, stdlib only)

## Contract Options

`ContractOption`: `id`, `era` (default `"wwii"`), `is_hard`,
`reward_multiplier`, `difficulty_hidden=True`, `reward_hidden=True`.
`reveal()` clears hidden flags and returns public fields.

`generate_offering(player_level=1, rng=None, era="wwii", count=None)`:
- always produces 2-3 distinct options (`count` is clamped to 2..3)
- deterministic when given a seeded `random.Random`
- hard flag uses 40% probability per option
- reward multiplier: `1.0 + min(0.50, (player_level - 1) * 0.10)`
  (i.e. +10% per level above 1, capped at 1.5x)

## Deployment State Machine (`DeploymentManager`)

States: `OFFERED`, `LOCKING`, `DEPLOYED`, `COMPLETED`, `ABORTED`.

| Operation | Rule |
|-----------|------|
| `select_contract(option, roster)` | Requires non-empty roster; enters `LOCKING`; stores selected option |
| `lock_in(contract_id, roster)` | Requires matching selected id and non-empty roster |
| `set_all_players_locked(bool)` | Host sets party-wide lock-in status |
| `start_deployment(contract_id, roster)` | Requires matching id, non-empty roster, `LOCKING`, and all players locked; enters `DEPLOYED` |
| `finalize_rewards(success)` | Requires `DEPLOYED`; success -> `COMPLETED` with multiplier; failure -> `ABORTED` with `multiplier=0.0` |
| `abort_unresolved()` | Marks deployment `ABORTED` (no rewards) |

## Tests

`game/tests/unit/core/test_contracts_missions.py`,
`game/tests/integration/core/test_paper_loop.py`.

## Planned (Not Implemented)

- Objective templates embedded per contract; era/faction-specific generation
- Reward details beyond multiplier, journal persistence integration
- Godot armory/contract board UI
