# Mission System - Sequential Objectives & Extraction

**Status:** Implemented - `game/src/core/missions.py` (pure Python, stdlib only)

## Objective Sequence

`default_objectives(contract_id)` / `get_objectives(contract_id)` produce a
deterministic 3-objective sequence:

1. `<contract_id>_obj_1` — capture
2. `<contract_id>_obj_2` — eliminate
3. `<contract_id>_obj_3` — extract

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

## Planned (Not Implemented)

- Data-driven contract-specific objective templates
- Reward application persistence, host/party orchestration
- Godot mission HUD/objective world triggers
