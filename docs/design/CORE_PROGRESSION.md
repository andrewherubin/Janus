# Progression System - XP Curve, Rewards & Level Tracking

**Status:** Implemented - canonical Python in `game/src/core/progression.py`
(pure Python, stdlib only) with runtime parity port in
`game/src/rules/progression_rules.gd` and shared golden fixture
`game/tests/parity/rewards_progression_cases.json`.

## XP Curve

`xp_needed_for_level(level)` returns XP required to advance from `level` to
`level + 1` (minimum 100):

```
xp_needed_for_level(level) = max(100, int(100 * 1.5 ** (level - 1)))
```

Examples: level 1 -> 100, level 2 -> 150, level 3 -> 225, level 4 -> 337.

`total_xp_for_level(level)` returns cumulative XP needed to reach `level`
(`total_xp_for_level(1) == 0`).

## Add XP & Level Up

`add_xp(merc, amount)`:
- rejects negative amounts with `ValueError` (GDScript pushes an error)
- adds XP and increments `merc.level` repeatedly while
  `merc.xp >= total_xp_for_level(merc.level + 1)`
- returns `True` if at least one level was gained, else `False`

## Mission Reward Model

`calculate_mission_rewards(mercenaries, outcome, reward_multiplier=1.0,
is_hard=False, player_xp=0)` is a pure deterministic breakdown;
`apply_mission_rewards(...)` applies mercenary XP levels and returns the same
breakdown plus resulting player XP/level values for the caller to persist.
GDScript mirrors the exact formulas and output keys.

Constants:

| Constant | Value |
|----------|-------|
| `BASE_MISSION_XP` | 120 per extracted survivor |
| `BASE_PLAYER_XP` | 60 per completed deployment |
| `HARD_MISSION_BONUS` | 1.25 when contract `is_hard` |
| `PARTIAL_PLAYER_XP_SCALE` | 0.5 |

Outcome and scaling rules:

- Only `completed` and `partial` outcomes reward anything. `failed`,
  `all_dead`, `aborted`, and unknown outcomes always return `rewarded=false`
  and grant zero mercenary XP, zero player XP, and zero level-ups.
- Extract eligibility: only roster members whose state is `extracted` can gain
  XP; `dead` and alive-but-not-extracted (`active`) members gain zero.
- `eligible_survivor_count` = non-dead roster members at mission end (extracted
  + active survivors). `partial` extraction factor (`mission_factor`) =
  `extracted_count / eligible_survivor_count` (0 when no eligible survivors);
  `completed` factor = 1.0 when at least one eligible survivor exists.
- Combined multiplier = `reward_multiplier * (1.25 if is_hard else 1.0)`.
- Per-extracted-survivor base XP = `floor(120 * combined_multiplier *
  mission_factor)`, then increased by that mercenary's unlocked specialization
  XP bonus percent (computed from the mercenary's level **before** this
  reward, so a specialization unlocked by this mission applies next time):
  `floor(base * (100 + bonus_percent) / 100)`.
- Player XP = `floor(60 * combined_multiplier * player_factor)`, where
  `player_factor` is 1.0 for `completed` and `0.5 * mission_factor` for
  `partial`. Completed therefore always grants more player XP than partial,
  and partial with no extracted survivors grants zero.
- Dead mercenaries are never rewarded; permadeath still removes them and their
  progression. Reward application happens before permadeath pruning in
  `GameState`, so successful survivors receive XP and then continue with
  `state=active`; failed/aborted/all-dead runs store zero-reward breakdowns.
- Idempotency: `should_apply_mission_rewards(mission_started,
  reward_claimed)` is the shared guard used by `GameState.extract_all()`.
  Calling extract twice or reloading the results profile does not re-apply
  rewards; the breakdown is persisted in the profile's
  `last_reward_summary` (replaced at the next mission end, cleared on
  `start_mission` / `recruit_merc`).

Breakdown keys include `outcome`, `rewarded`, `reward_multiplier`, `is_hard`,
`hard_bonus`, `combined_multiplier`, `mission_factor`, `player_factor`,
`extracted_count`, `eligible_survivor_count`, `merc_base_xp`, `total_merc_xp`,
`total_player_xp`, `player_xp_gained`, `player_xp_before/after`,
`player_level_before/after`, `player_leveled_up`, `level_ups`,
`mercenaries` (per-merc `uuid`, `class_type`, `state`, `extracted`,
`xp_gained`, `xp_before/after`, `level_before/after`, `leveled_up`,
`specialization_bonus_percent`, `unlocked_specializations`,
`newly_unlocked_specializations`), and `newly_unlocked_specializations`
(flattened `{merc_uuid, specialization_id}` events).

## Specialization Unlocks & Effects

`get_specialization_requirements(class_type)` returns class thresholds:

| Class | Specializations (required level) |
|-------|----------------------------------|
| vanguard | shield_mastery 5, weapon_specialist 10 |
| marksman | aim_reflexes 5, shot_specialist 10 |
| support | heal_specialist 5, supply_master 10 |
| specialist (default) | misc_mastery 3, specialist_ultimate 6 |

`check_specialization_unlock(merc, spec_id)` is `True` only when the
specialization exists for that class and `merc.level` meets its threshold.
`get_unlocked_specializations(class_type, level)` returns unlocked IDs in
table order; `newly_unlocked_specializations(...)` returns IDs gained between
two levels. Unlock IDs are derived from class/level, written into mercenary
save payloads (`unlocked_specializations`) and reward breakdowns.

Concrete runtime effects (`SPECIALIZATION_EFFECTS`, mirrored in GDScript):
every first-tier unlock (`shield_mastery`, `aim_reflexes`, `heal_specialist`,
`misc_mastery`) grants `+5%` mission XP for that mercenary; every second-tier
unlock (`weapon_specialist`, `shot_specialist`, `supply_master`,
`specialist_ultimate`) grants `+10%` mission XP. Bonuses stack (e.g. a level
10 marksman has +15%) and are applied by the reward model; specialization
selection/active abilities are not implemented.

## Player Progression

- Profile fields live under `profile.profile` as `player_xp` (non-negative
  int, default 0) and `player_level` (derived from cumulative XP using the
  same XP curve, default 1), persisted in schema v2-compatible saves.
- `player_level_for_xp(total_xp)` returns the highest level whose cumulative
  threshold is met. `add_player_xp(total_xp, amount)` returns
  `{player_xp, player_level, gained, leveled_up}` and rejects negative
  amounts.
- `normalize_player_progress(raw_xp, raw_level)` migrates/sanitizes loads:
  legacy saves with only `player_level` get `player_xp =
  total_xp_for_level(level)`; valid XP derives level; if a legacy level is
  higher than XP implies, XP is raised to that level's threshold; invalid,
  negative, fractional, boolean, or non-numeric fields fall back safely to
  0 XP / level 1.
- `GameState` persists player fields plus top-level optional
  `last_reward_summary` and `mission_reward_claimed`; no save schema bump is
  required.

## Runtime Integration

- `GameState.extract_all()` / `fail_mission()` / `abort_mission()` store the
  reward breakdown, update player XP/level, prune dead mercs, write the reward
  summary into the local journal entry (`data.rewards`), and save.
  `fail_mission()` reports `all_dead` when no roster merc survives and
  `failed` otherwise; both are zero-reward outcomes.
- Results shows outcome, reward formula totals, per-merc old->new XP/level and
  level-up markers, newly unlocked specializations with effect text, player
  XP/level transition, and zero-reward messaging for failed/aborted/all-dead
  runs.
- Hub and Armory show player level chip, player XP progress/next-level
  progress, contract reward scaling, and per-merc unlocked/next specialization
  progress.
- Shared fixtures: `game/tests/parity/rewards_progression_cases.json` is read
  by both Python (`game/tests/unit/core/test_mission_rewards.py`) and
  GDScript (`tests/unit/progression_rules_test.gd`) parity tests.

## Tests

- Python: `game/tests/unit/core/test_mission_rewards.py`,
  `test_progression_xp.py`, integration save/paper-loop tests.
- GDScript: `tests/unit/progression_rules_test.gd`,
  `game_state_mission_test.gd`, `game_state_test.gd`, `save_service_test.gd`,
  `ui_screens_revamp_test.gd`.

## Planned (Not Implemented)

- Level cap and alternative progression curves
- Requisition/currency/inventory/loot economy rewards (V1-063)
- Specialization selection/loadout and active abilities beyond the passive
  mission-XP bonuses
- Manual visual/UX QA on reference hardware
