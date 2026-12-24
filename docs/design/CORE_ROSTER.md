# Roster & Recruitment - Pure Core

**Status:** Implemented - `game/src/core/roster.py` (pure Python, stdlib only)

## Data Structures

- `Mercenary`: `uuid`, `class_type`, `rarity`, `level`, `xp`, `max_health`,
  `health`, `bleed_timer`, `state` (`active`/`extracted`/`dead`), `equipment`
  list. `equip(item_id)` enforces capacity and rejects duplicates.
- `PlayerRoster`: `player_id`, `max_size=3` (roster cap), `add_merc`,
  `can_recruit`, `get_count`, `get_merc`.
- `ClassCapacity`: capacities `vanguard=4`, `marksman=3`, `support=2`,
  `specialist=3`; unknown class defaults to 3.

## Recruitment Probabilities

`RecruitProbability` uses injectable `random.Random` for determinism:

- rare = `1/15` fixed baseline
- common = `0.80 - rarity_bonus`
- uncommon = remainder (`0.20 + rarity_bonus`, minus rare baseline adjustment)
- `rarity_bonus = min(0.20, (level - 1) * 0.05)`

`recruit_merc(rng_seed, level, class_type)`:
- Validates `class_type` against capacity classes (`ValueError` otherwise).
- Same mean seed produces same UUID (`merc-<16 hex>`) and rarity.
- Unknown class or malformed input must be rejected, not silently accepted.

## Tests

`game/tests/unit/core/test_roster_recruitment.py` covers distribution
tolerances, deterministic recruitment, thresholds, capacities, duplicates, and
roster cap.

## Planned (Not Implemented)

- Rare traits/abilities beyond rarity label
- Persistence integration of full mercenary objects (save currently stores
  profile roster IDs in integration tests)
- Godot roster UI
