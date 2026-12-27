# Mission System - Sequential Objectives & Extraction

**Status:** Implemented - `game/src/core/missions.py` (pure Python, stdlib only)

## Objective Sequence

`default_objectives(contract_id)` / `get_objectives(contract_id)` produce a
deterministic 2-objective sequence (assault/seize + extraction):

1. `<contract_id>_obj_1` — `capture`
2. `<contract_id>_obj_2` — `extract`

Mission records in `game/data/missions.json` supply their own
`objective_template` and `objective_descriptions` (shipped WWII missions now use
`["capture", "extract"]` with sector-local assault/seizure then extraction; the
old `eliminate` kind remains accepted for legacy data/unit tests).

`Objective` tracks `id`, `kind`, `description`, and `completed_mercs`
(set of mercenary UUIDs).

## MissionManager

- `start_objective_sequence()` must succeed before completion is accepted.
- `complete_objective(objective_id, merc_uuid)`:
  - fails if not started or objective id unknown
  - for objectives after the first, requires the same merc to have completed
    the immediately preceding objective
  - records the merc on the objective and returns `True`
- `merc_completed_all(merc_uuid)` requires that merc in every objective.
- `attempt_extraction(merc_uuid)` succeeds only if started, objectives exist,
  and the merc completed all objectives in order.
- Custom objective lists can be passed to `MissionManager`.

## End States

`determine_end_state(mercenaries)`:
- empty list -> `all_dead`
- all `state == "extracted"` -> `completed`
- all `state == "dead"` -> `all_dead`
- otherwise -> `partial`

`handle_unresolved_contract()` returns `"aborted"`.

## Tests

`game/tests/unit/core/test_contracts_missions.py`,
`game/tests/integration/core/test_paper_loop.py`, and
`game/tests/integration/core/test_combat_vertical_slice.py`.

## Living Battlefield Mission Flow (Implemented, Godot runtime)

Four data-defined missions on `wwii_shared_front` now run inside a persistent
two-sided Allied-vs-German battle (`game/src/rules/battlefield_rules.gd`,
`game/src/ui/battlefield_runtime.gd`, see `docs/design/LIVING_BATTLEFIELD.md`):

1. `<contract_id>_obj_1` — `capture` at the mission's sector-local fortified
   assault position. First clear the 18-defender local garrison (mission
   `assault.garrison_positions`, mission-tier composition cycling
   `enemy_ids`), then hold E at the position for 3 s to seize it.
2. `<contract_id>_obj_2` — `extract`. Extraction unlocks immediately after the
   position is seized. Players may extract immediately for base rewards
   (120 merc / 60 player XP per extracted survivor before contract/hard/spec
   modifiers) or stay for the optional defense.
3. Optional `defense` branch: hold E at the captured position for 1.2 s to
   accept. Three counterattack waves (4 / 5 / 6 hostiles, 4 s delay) spawn
   from local approach lanes and assault the captured position. Repelling the
   final wave sets `defense_bonus_earned`, adding `bonus_xp_percent` (0.25 =
   +25%) to mercenary and player mission XP on extraction in both Python
   (`core/progression.py`) and GDScript (`rules/progression_rules.gd`) with
   shared parity fixture cases. Leaving before the final wave is repelled
   forfeits the bonus.
4. `MissionRules.default_objectives` / Python `core.missions.default_objectives`
   fall back to the same two-objective `capture` + `extract` template.
5. Mission enemy aggro/leash, defense phase, bonus flag and battle snapshots
   are host-authoritative; `GameState.extract_all(bonus_xp_percent)` applies
   the bonus once through the existing reward idempotency guard. Results
   shows "Defense bonus: +25% mission XP earned." when applicable.

`eliminate` objective kind remains supported by legacy data/unit tests but is
no longer used by the shipped four missions.

## Planned (Not Implemented)

- Data-driven contract-specific objective templates beyond the four assault
  missions, additional mission objective kinds (plant/destroy, rescue, timed
  hold), reward application persistence beyond current local save fields, and
  manual playtest balance of garrison/wave difficulty.
