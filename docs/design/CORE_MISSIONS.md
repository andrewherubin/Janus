# Mission System - Allied Camp, Objective Chains & Extraction

**Status:** Implemented - pure-Python rules (`game/src/core/missions.py`), GDScript
runtime rules (`game/src/rules/mission_rules.gd`, `mission_layout.gd`), mission data
(`game/data/missions.json`), and Godot mission/HUD flow (`game/src/ui/mission.gd`,
`mission_hud.gd`). Covered by Python + GDScript tests and local Forward+ probes;
manual visual/balance QA remains pending.

**Last updated:** 2026-12-28

**WW1 active order layer (implemented in content/services/state; full trench
mission runtime pending):** `game/data/missions.json` now contains the two
active WW1 side-selectable orders `ww1_over_the_top` (assault:
clear/destroy/clear/clear/capture/optional retrieve/extract) and
`ww1_stand_to` (defense: defend/defend/defend/optional recon/extract), both on
shared `map_id=ancre_trois_tilleuls` / `site_id= sector_id=juniper_pocket`
(`shared_sector=true`), bound to `game/data/ww1/missions_ww1.json` and
`game/data/ww1/sector_ancre_juniper.json`. Each order lists `player_sides`,
`anchor_side`, `enemy_ids_by_player_side`, `optional_objective_indices`,
`weather`/`time_of_day` and order brief; `ContentService` resolves the opposing
enemy pool for a contract side and `GameState`/`core.missions` read
`optional_objective_indices` as optional objectives. `game/data/maps.json` is
the active 1024 m Ancre sector with the `juniper_pocket` site; game data/loader
validation and paper-loop/state/contract tests use these WW1 records. The
legacy WW2 maps/missions gameplay below remains temporarily in
`legacy_ww2_maps.json`/`legacy_ww2_missions.json` for the legacy mission scene
until the WW1 trench mission runtime replaces it.

## Core sequential objective rules (`game/src/core/missions.py`)

- `MIN_OBJECTIVES = 4`, `MAX_OBJECTIVES = 8` (`MissionRules` mirrors these
  constants in GDScript). Shipped missions use 7 entries: 5 required tactical
  objectives + 1 optional side objective + `extract`.
- `Objective` has `id`, `kind`, `description`, `completed_mercs`, and
  `optional`. Supported kinds are `capture`, `secure`, `clear`, `destroy`,
  `recon`, `retrieve`, `defend`, `eliminate` (legacy) and `extract`.
- `default_objectives(contract_id)` / `get_objectives(contract_id)` retain the
  legacy two-objective `capture` + `extract` fallback for contract-only data.
  `objectives_for_mission(contract_id, mission_def)` / `GameState._objectives_for_contract`
  build the ordered mission list from `missions.json` template, descriptions,
  and optional side-objective flags.
- `MissionManager.start_objective_sequence()` must succeed before completion
  is accepted. `complete_objective(objective_id, merc_uuid)`:
  - required objectives must be completed in order (all previous required
    objectives complete for that merc);
  - optional side objectives may be completed at any time after start and never
    block later required objectives;
  - records the merc on the objective and returns `True`.
- `merc_completed_all()` requires every objective (including optional);
  `merc_completed_required()` ignores optional objectives.
- `attempt_extraction(merc_uuid)` succeeds only if started, objectives exist,
  and the merc completed every required objective in order.
- Custom objective lists can be passed to `MissionManager`.
- `determine_end_state(mercenaries)` / `handle_unresolved_contract()` are
  unchanged (`completed`, `partial`, `all_dead`, `aborted`).

## Mission flow in Godot (`mission.gd` / `MissionLayout`)

### Allied forward camp and safe staging

- Every mission resolves a `camp` anchored at the site's `staging_center`:
  22 m authored camp radius, 6 co-op spawn points inside the camp clearing,
  32 m enemy-free safe radius, label/description, and route sign to OBJ 1.
- `_build_staging_cluster` builds a substantial readable camp from committed
  models + grounded procedural geometry: 4 canvas ridge tents (command, aid
  station with cross/label, two squad tents), parked truck/jeep, mortar pit
  with sandbag/ammo, weapons rack with rifles, flagpole + flag, sign/route
  board, radio mast/set, supply dump crates/ammo/barrels, medical stores,
  campfire with smoke/embers, warm lamps, sandbag perimeter arcs,
  profile-specific dressing (tank trap/wire, depot crates, farm cart/hay, etc.)
  and 6 allied NPCs (rigged/static visual only, outside enemies/objectives).
- Spawns face the first objective; `player_spawns` come from camp spawn
  positions (4-8 validated, 6 shipped) and support co-op spawns.
- **Safe staging behavior:** while a player is inside `camp_safe_radius`,
  mission enemies cannot gain aggro (`_enemy_intent`), cannot accumulate
  perception/noise (`_update_enemy_perception`), gunfire inside the camp does
  not alert defenders (`_alert_mission_enemies_to_gunfire`), enemy shots cannot
  damage the player in camp (`_enemy_fire_shot`/`_update_enemy_attack`), and
  enemy desired movement is clamped outside the safe radius. Validation also
  keeps objective defenders/wave lanes outside the camp safe zone.
- Camp/objective positions are added to world avoid zones so site dressing,
  buildings, scatter, crops, fences and rural props do not intrude.

### Objective chain (data-driven)

`missions.json` `objectives` entries resolve through `MissionLayout` into
`mission_objectives` (kind, label, prop, position, radius, hold_seconds,
duration_seconds, optional, local `enemy_positions`) and
`objective_enemy_positions`. Runtime behavior:

- `clear`: assigned local enemy squad must be cleared, then hold E to confirm.
- `capture`: seize position/hold E; gated by assigned defenders until cleared.
- `secure`: secure building/position/hold E; gated by assigned defenders.
- `destroy`: hold E to plant/sabotage a visible target prop (cache, radio,
  artillery, truck); completion swaps target prop for destroyed prop.
- `recon`: hold E at signal/observation prop to file a report.
- `retrieve`: hold E to recover intel prop; completion hides the pickup.
- `defend`/`hold`: stay inside the objective radius for `duration_seconds`
  (shipped: 8 s observation post) while local defenders pressure the position;
  host-authoritative timer mirrored in snapshots (clients show progress/prompt).
- `eliminate`: legacy all-enemies-dead objective remains supported.
- `extract`: final objective at site extraction anchor; unlocks/extracts via
  hold E (2 s) only after all required objectives are complete.
- Optional side objectives (e.g. intel recovery, supply truck sabotage) show a
  `SIDE` marker and never block required progression, optional defense unlock,
  or extraction. HUD prompt verbs/labels differ by kind; markers carry
  grounded prop sets per kind/prop; completion updates results/debrief entries.
- Each mission has 3-4 local defenders per tactical objective and a 12-defender
  final key-objective garrison (25-26 local enemies total; 12 in
  `assault.garrison_positions`), with all enemy positions validated/clear of
  water/camp and added to world avoid zones.
- Sequence order is deterministic and validated; secondary objectives stay
  inside the site, clear of roads/water/buildings/site dressing/other
  objectives/camp/extraction; extraction remains reachable after the chain.

### Branch A - extract immediately

After the final key objective is completed, extraction unlocks (extract
objective still requires hold-E at the site extraction pad). Base rewards:
`120` mercenary XP per extracted survivor x contract/hard multipliers and `60`
player XP; specialization bonuses still apply. No defense bonus is applied.

### Branch B - stay and defend (optional, host-authoritative)

- After the final key objective is completed, the optional defense phase becomes
  `available` (even if the optional side objective is still open); holding E
  at the final captured key position (`assault.position`) for 1.2 s starts
  defense (host-validated in co-op).
- Three counterattack waves (`4`, `5`, `6` hostiles; 4 s wave delay) spawn from
  data-driven local `wave_spawn_positions` (validated clear of the camp safe
  radius) and assault the final key position. HUD shows wave/remaining.
- Repelling the final wave sets `defense_bonus_earned`, applying
  `bonus_xp_percent` (0.25 = +25%) to mercenary and player mission XP on
  extraction in Python (`core/progression.py`) and GDScript
  (`rules/progression_rules.gd`) with shared parity fixture cases. Early
  extraction during available/active defense forfeits the bonus (base only).

### Host authority and snapshots

- Objective completion is host-authoritative (`_host_complete_objective`
  validates per-kind enemy gates and defend timer progress); clients complete
  via `_request_complete_objective` and receive `_apply_objective_completed`.
- Snapshots carry objective completion states, enemy `objective_index` and
  squad/AI fields, defense phase/waves, battlefield net snapshot, and
  `defend` timers (`objective_timers`) so client HUD/progress and enemy gates
  stay consistent. `_apply_snapshot` defaults new fields for compatibility.
- Extraction result/rewards remain host-authoritative and idempotent.

### Legacy / migration fallback

- Legacy missions with only `assault` + `defense` (2-objective `capture` +
  `extract`) still validate and resolve via `MissionLayout.from_defs`, which
  synthesizes legacy `mission_objectives` / `objective_enemy_positions` and a
  default camp from the staging center.
- `MissionLayout.fallback_legacy` (no map/site content) retains the flat 120 m
  legacy field with a default camp/safe radius and synthesized 2-objective
  chain; `MissionRules.default_objectives` remains the 2-objective fallback.

## Tests

- `game/tests/unit/core/test_contracts_missions.py`,
  `game/tests/integration/core/test_paper_loop.py`,
  `game/tests/integration/core/test_combat_vertical_slice.py` (Python rules,
  optional/required sequencing, extraction).
- `game/tests/integration/content/test_maps_missions_validation.py`,
  `test_loaders_validation.py` (camp/objective schema, kinds/props, clearances,
  local squads, legacy compatibility).
- `tests/unit/mission_assault_defense_test.gd` (all objective kinds, gates,
  props/swaps, optional side objective, defend timer, camp safe zone, defense/
  bonus, snapshots/timers, HUD/results).
- `tests/unit/mission_rules_test.gd`, `map_site_layout_test.gd`,
  `map_elevation_test.gd`, `mission_hud_test.gd`, `mission_realism_test.gd`,
  `mission_world_realism_test.gd`, `environment_assets_test.gd`,
  `mission_performance_test.gd`, `enemy_squad_ai_test.gd`.
- Headless ENet lobby + mission smokes; local Forward+ camp/route probes
  (temporary, not committed).

## Planned (Not Implemented)

- Additional objective mechanics such as rescue/escort/revive objectives,
  timed exfil windows, destructible/explosive objective props beyond visual
  swap, and per-objective encounter scripts/NavMesh patrol routes.
- JSON Schema files and manual balance/visual/LAN QA of the new objective chains
  and camps.
