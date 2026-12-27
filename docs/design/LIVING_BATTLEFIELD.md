# Living Two-Sided Battlefield & Sector Assault Missions

**Status:** Implemented in the Godot 4.8 runtime (`game/src/rules/battlefield_rules.gd`,
`game/src/ui/battlefield_runtime.gd`, `game/src/ui/mission.gd` integration hooks) and
mission data (`game/data/missions.json`); covered by GDScript and Python tests, the
headless ENet lobby/mission smokes, and a temporary Forward+ render probe. Manual
reference-hardware performance profiling and manual co-op visual QA are still pending.

## Goals

- The shared 2 km historically inspired map (five scaled hotspots, 20 squads, 60 combatants) is an ongoing Allied-vs-German battle independent of the player:
  every mission sector and the central crossroads has opposing squads fighting,
  taking casualties, calling local replacements and contesting control even while the
  player is far away or in another sector.
- Mission enemies are a bounded, sector-local force rather than map-wide pursuers.
- Each mission is one focused local assault followed by a branching extraction choice:
  seize the position and leave immediately for the base reward, or stay and defend the
  captured position against escalating counterattack waves for an honest bonus.

## Persistent Battle Rules (`game/src/rules/battlefield_rules.gd`)

Pure deterministic GDScript rules (`BattlefieldRules`, static functions over a state
dictionary; no engine nodes, no wall-clock time, no randomness outside the seeded
32-bit LCG stored in state).

### Layout and forces

- Hotspots: the four data-defined map sites (`village_outskirts`, `hill_strongpoint`,
  `supply_depot`, `woodland_bridge`) plus `crossroads` from `maps.json`.
- Each site hotspot has 2 Allied squads and 2 German squads (3 members each = 12
  combatants per sector). `crossroads` also has 2 squads per faction (12 members).
  Total: 5 hotspots, 20 squads, 60 combatants.
- Sector combat radius is `clamp(site.radius * 0.38, 34, 72)` m (`crossroads` = 64 m).
  Spawn/post ring points avoid site key anchors (9 m clearance), stay inside the map
  bounds, and are deterministic for a seed.
- Sector control starts as: mission site contested; the other sites alternate Allied /
  German held (sorted by site id); crossroads contested.
- Squads hold/patrol their post, assault toward the sector's inner objective ring when
  their faction does not control the sector or their role is assault, and regroup with
  local replacements 32 s after being wiped (population stays bounded at 60).
- Vision range 46 m, fire range 34 m, preferred range 19 m, capture time 8 s,
  squad morale drops on casualties and assault squads can withdraw when broken.
- Fixed simulation substeps (`0.25 s`, max 4 per call). A shot event includes
  `faction`, `from`, `to`, `hit`, `damage`, `killed`, `hotspot_id`; kill, reinforce and
  sector control-flip events are also emitted for runtime FX/feed.

### Determinism and snapshots

- `build_initial_state(layout, seed)` is deterministic for the same layout + seed.
- `step(state, delta)` returns events and mutates bounded state (60 members,
  20 squads, 5 hotspots).
- `snapshot(state)` / `apply_snapshot(state, snapshot)` are a full deterministic
  round trip (tests assert identical state and identical continued simulation).
- `net_snapshot(state)` / `apply_net_snapshot(state, net_snapshot)` send only mutable
  hotspot and member fields for compact multiplayer replication.

## Runtime Presentation and LOD (`game/src/ui/battlefield_runtime.gd`)

- `BattlefieldRuntime` is a `Node3D` child named `Battlefield` under the mission scene.
  Host/solo steps the rules; clients do not step and instead apply host snapshots.
- Streaming/LOD: only hotspots within `205 m` of the local player (max 2 sectors,
  max 24 actors) spawn lightweight rigged actors. Actors reuse the mission
  `_build_character_visual` path, so on main they render the locally committed CC0
  rigged GLB characters (`ally` tint for Allies, `enemy` tint for Germans;
  `rifle_m24` vs `rifle_30cal`) with walk/run clip posing, root lean and
  flinch/recoil; legacy modular procedural models remain the fallback if GLBs are
  unavailable. They sit on sampled terrain height. Far sectors stay rules-only (no
  actor nodes), and actor nodes are freed when a sector deactivates or when the
  player moves far away.
- World clearance: runtime visual targets/spawns pass through the host
  `find_clear_actor_spawn` helper (mission static-obstacle zones) so ambient
  actors resolve outside enterable buildings, solid props and colliders instead of
  spawning inside world geometry; targets are re-resolved periodically. Combined
  clearance coverage lives in `tests/unit/environment_assets_test.gd`
  (`test_resolved_mission_spawns_clear_of_enterable_buildings_and_solids`).
- Visible/audible feedback: muzzle flash timers, recoil, hit flinch, pooled tracer
  streaks/muzzle puffs near the camera, capped battle corpses (max 14, oldest freed),
  and rate-limited HUD event-feed messages such as "Allied squad engaging at
  Sainte-Mère-Église Town Square", "German reserves commit at ...", or "Allied forces seize ...".
  Ambient shot FX are rate-limited to 3 per tick within 135 m and skipped when the
  mission is not in the scene tree (headless rules-only tests).
- Obstacle fallback: actors follow rule positions with short physics ray probes
  (1.05 m above terrain) against static bodies; they slide on collision normals, nudge
  sideways while stuck, and fall back to the rules position after 4.5 s without
  permanent sticking. Buildings are not pathfound with a NavMesh.
- Ambient battle actors are intentionally outside `mission._enemies`: they never
  count for objectives, are not targeted by player projectiles, cannot trigger
  friendly fire, and do not damage players. They fight the opposing ambient faction
  and provide the visible wider battle; the mission garrison/defense force is the
  player-facing threat.

## Mission Flow: Allied Camp, Local Objective Chain, Optional Defense, Extraction

Each of the four missions in `game/data/missions.json` has:

- `camp`: `label`, `description`, `radius` (22 m), 6 `spawn_positions` inside
  the camp, and a derived 32 m safe radius. `MissionLayout` resolves the camp at
  the site staging center; `mission.gd` builds a substantial allied forward camp
  there (4 tents, vehicle, mortar, weapons rack, flag, sign/route board, radio,
  supply/medical stores, campfire, lamps, sandbag perimeter, profile dressing,
  6 visual allied NPCs) and keeps the central spawn clearing clear.
- `objective_template` + `objectives`: 7 entries per shipped mission — 5
  required tactical objectives (varied `clear`/`recon`/`secure`/`destroy`/
  `retrieve`/`defend`/`capture`) + 1 optional side objective + final `extract`
  (4-8 total validated). Each entry resolves to kind, label, prop, position,
  radius, hold/duration seconds, optional flag and local `enemy_positions`.
- `assault`: final key objective metadata (`label`, `position` matching the
  final objective, `radius`, `leash_radius`, and `garrison_positions`: 12 final
  defenders in current data; validator allows 8-24).
- `defense`: `label`, `waves` (`[4, 5, 6]` = 15 counterattackers over 3 waves),
  `wave_delay_seconds` (4.0), `bonus_xp_percent` (0.25 = +25%), and optional
  `wave_spawn_positions` (4 local approach lanes clear of the camp safe radius;
  site enemy/reinforcement anchors remain the fallback).

### Local objective chain

- Mission enemies are spawned per objective from `objective_enemy_positions`
  (3-4 local defenders around each tactical objective, 2 around some side/
  sabotage objectives, 12 at the final key objective; 25-26 total per mission).
  Each enemy carries `objective_index`, a local home/leash center at its
  objective and bounded 46 m (68 m final) leash; map `enemy_spawns` +
  `reinforcement_spawns` remain cleared anchors and wave/defense fallback lanes.
- `clear`/`capture`/`secure` objectives gate hold-E on their assigned local
  defenders being cleared (HUD prompt "Clear the objective area/position ...
  first (N left)"; also enforced in host `_host_complete_objective`). `destroy`
  (plant charge/sabotage visible prop), `recon` (hold-E signal report),
  `retrieve` (hold-E pickup) and `defend` (8 s stay-in-radius timed hold with
  host timer) use distinct props/markers/HUD verbs. Optional side objectives
  never block required progression or extraction.
- Once the final key objective (and its 12-defender garrison) is cleared and
  seized, extraction unlocks and the optional defense phase switches from
  `locked` to `available`. No wave spawns automatically.
- Defenders hold/patrol their local post and engage only within bounded aggro
  (32-52 m vision-based) and local leash; they do not chase across the map.
  Player gunfire alerts only enemies within 42 m for 9 s.
- **Camp safe staging:** inside the camp safe radius (32 m), enemies cannot
  gain aggro, cannot build perception from player sight/noise, gunfire does not
  alert defenders, enemy attacks cannot damage the player, and enemy movement
  is clamped outside the safe radius. Defenders/wave lanes are validated outside
  the safe zone; leaving it restores normal local aggro.
- Counterattack wave enemies (`role = "counterattack"`) spawn at the local
  approach lanes with a 76 m leash around the final captured position and
  assault inward even when the player is away; they engage the player within
  their aggro radius when close.

### Enemy fire readability and fairness

- `EnemyCombatRules` (`game/src/rules/enemy_combat_rules.gd`, deterministic static
  rules) drives enemy ranged attacks: a 0.62-0.90 s staggered aim telegraph before
  the first shot (emissive muzzle `AimGlint`, reduced strafing while aiming, gun/
  shoulder raise in the pose), deterministic accuracy roll (0.10-0.70 hit chance,
  base 0.62 reduced by distance, -0.08 moving, -0.14 sprinting, -0.14 crouched,
  clamped), distance-scaled damage (1.0-0.65), and burst cadence (soldier 1,
  sergeant 2, MG 3 shots at 0.20 s spacing, then 2.5-3.5 s burst recovery).
- Mission defenders use deterministic `EnemyAIRules` roles
  (`infantry`/`leader`/`gunner`), data-driven validated `squad_role`/`hearing_range`/
  `perception_gain` from `enemies.json`, progressive discovery (`patrol`/`suspicious`/
  `alert`/`search`/`engage`/`regroup`) from FOV/LOS/distance/stance/motion/muzzle flash
  and hearing with partial-glimpse investigation, broken-LOS search timeout and
  suppression regroup, `?`/`!` world awareness cues, balanced fireteams of 3-4 with
  shared contact awareness, leader local callouts, bounding overwatch swaps, support
  suppression and flanking pincers (hard contracts sharpen coordination without
  changing aim telegraph/accuracy/burst fairness), bounded accel/decel/turn/spacing/
  grounding/obstacle steering, and local cover probing (physics rays; headless/no-world
  fails closed, no NavMesh). Rigged enemy weapons use a stable body-relative mount with
  two-bone arm IK and distance-driven blended idle/walk/run poses instead of following
  the raw swinging hand bone. Fireteam/discovery fields replicate in snapshots.
- The enemy LOS ray targets a lowered point while the player crouches, so low cover
  blocks sight; shot misses spawn an offset tracer with deterministic near-miss
  whiz-by/suppression event-feed feedback (throttled) and no damage or hit
  feedback. Confirmed hits keep the existing restrained damage flash/direction
  indicator and player hit-invulnerability window. Contact damage remains separate.
- Enemy world labels/HP bars start hidden and only show for recently damaged
  (2.8 s hold, 0.7 s fade), aimed-at (10-degree cone/48 m) or near (5.5 m) living
  targets with LOS; scale shrinks with distance and death/snapshots hide them.
  Aggro, leashes, friendly-fire disabled, downed/revive and host authority rules
  are unchanged.

### Branch A - extract immediately

- After capture the `extract` objective is available at the site extraction pad.
  Completing it and holding E to extract ends the mission with base rewards
  (`120` mercenary XP per extracted survivor x contract/hard multipliers, `60` player
  XP; specialization bonuses still apply). No defense bonus is applied.

### Branch B - stay and defend (optional, host-authoritative)

- While `available`, being near the captured position shows "Hold to defend position
  (+25% XP bonus, optional)"; holding E for 1.2 s starts defense (offline directly,
  co-op via client request -> host validation: sender alive, near the assault position,
  capture complete). Defense cannot start before seizure.
- Active defense spawns waves sequentially (`4`, `5`, `6` hostiles) from the local
  approach lanes. When a wave is wiped the next wave spawns after `wave_delay_seconds`
  (4 s). HUD shows the current wave/remaining hostiles and objective detail
  "DEFENDING WAVE 1/3 - 4 HOSTILES".
- Wiping the final wave sets phase `repelled`, marks `_defense_bonus_earned`, shows
  "POSITION HELD | +25% XP BONUS", and from then on extraction applies the +25%
  defense bonus to mercenary and player mission XP through the shared progression
  rules (`bonus_xp_percent` parameter, Python/GDScript parity fixture cases).
- Early extraction during `available` or active defense is allowed once the extract
  objective is completed, but forfeits the bonus (`_earned_defense_bonus()` returns
  0, UI warns "forfeits defense bonus"); rewards are base only.
- Permadeath, downed/bleed-out/revive and failure rules are unchanged during defense.

## Multiplayer Authority

- Host/solo runs the authoritative battle rules (`_authority` true when offline or
  host). Clients build the same deterministic initial layout but never step the rules;
  they apply host snapshots.
- Host `BattlefieldRuntime` broadcasts compact `net_snapshot` data at 4 Hz via
  `@rpc("authority", "reliable") _net_battlefield_snapshot`, skipped while leaving the
  scene. `mission._snapshot_payload()` includes `battlefield` (compact snapshot) and
  `defense` (phase, wave index, wave enemy indices, wave delay, bonus/completed flags);
  `_send_snapshot_to`/`_broadcast_snapshot`/`_apply_snapshot` carry both fields with
  defaults for compatibility.
- Enemy snapshot entries include `id`, `pos`, `role`, `home`, `leash_center` so a
  client can reconstruct newly spawned counterattack enemies. Defense RPC
  `_net_defense_state` reliably replicates start/wave/repel state and spawn specs.
- Bonus application remains idempotent through `GameState.extract_all(bonus_percent)`
  and `should_apply_mission_rewards` (repeated extraction never double-grants).

## Tuning Summary

| Item | Value |
|------|-------|
| Map hotspots | 4 sector sites + crossroads |
| Ambient groups | 20 squads / 60 combatants (12 per hotspot) |
| Ambient LOD | 205 m activation, max 2 sectors / 24 actors |
| Camp / safe staging | 22 m authored camp, 6 spawns, 32 m enemy-free safe radius |
| Mission enemies | 25-26 local defenders per mission (objective squads + 12 final key garrison); `assault.garrison_positions` 8-24 validated |
| Objective chain | 7 entries: 5 required tactical + 1 optional side + `extract` (4-8 validated) |
| Garrison aggro / leash | 32-52 m aggro; 46 m objective leash (68 m final assault leash) |
| Enemy aim telegraph / accuracy | 0.62-0.90 s aim delay; hit chance 0.10-0.70 (distance/move/sprint/crouch modifiers); damage scale 1.0-0.65 |
| Enemy burst cadence | 1 / 2 / 3 shots (infantry/sergeant/MG), 0.20 s spacing, 2.5-3.5 s recovery |
| Enemy label visibility | Damaged (2.8 s hold), aimed (10 deg/48 m) or near (5.5 m) with LOS; hidden otherwise/dead |
| Gunfire alert | 42 m radius, 9 s alert |
| Counterattack waves | 3 waves of 4 / 5 / 6 (15 total), 4 s wave delay |
| Counterattack leash | 76 m around captured position |
| Defense accept hold | 1.2 s at captured position |
| Defense bonus | +25% mission and player XP (data `bonus_xp_percent = 0.25`) |
| Base reward | 120 merc XP / 60 player XP per extracted survivor (unchanged) |
| Battle sim tick | 0.25 s fixed substep, seeded deterministic LCG |

## Tests

- `tests/unit/battlefield_test.gd`: two-faction sector spawns, seeded determinism,
  autonomous casualties, multi-sector evolution, reinforcement/control flip, full and
  compact snapshot round trips, LOD activation/deactivation/cleanup, client no-step,
  corpse/actor caps.
- `tests/unit/mission_assault_defense_test.gd`: all objective kinds/gates/props
  (clear/recon/secure/destroy/retrieve/defend/capture/extract), optional side
  objective, camp/safe-zone anti-aggro/perception/gunfire/damage, final key
  capture gate, immediate-extract base rewards, defense start gating, escalating
  waves/repel/bonus applied once, early-exit no bonus, bounded aggro/leash/
  gunfire alert/counterattack advance, host snapshot/timers round trip into a
  client mission, HUD defense prompts/briefing, results bonus label.
- `tests/unit/enemy_combat_test.gd` (6 tests): deterministic enemy accuracy/
  damage/burst/aim-delay rules and bounds, mission telegraph/cancel/accuracy/
  burst/contact state machine, conditional enemy world labels/visibility/death,
  aim-cone pure helper, sprint-to-fire/semi-vs-auto/reload-cancel weapon control,
  client bleed-out display countdown.
- `tests/unit/map_site_layout_test.gd`, `map_elevation_test.gd`,
  `mission_realism_test.gd`, `mission_hud_test.gd`, `mission_rules_test.gd` updated
  for the camp + 7-entry varied objective chain + local squads / 12-defender final key garrison; HUD tests cover
  extraction-marker staging/visibility, no duplicate extract marker, safe-area
  marker clamping and real extraction pad world position.
- Python `game/tests/integration/content/test_maps_missions_validation.py` covers the
  new `assault`/`defense` schema validation; `game/tests/unit/core/test_mission_rewards.py`
  and `tests/unit/progression_rules_test.gd` cover the shared bonus parity cases.
- Headless ENet smokes (lobby and mission) pass with the new net fields.

## Known Gaps / Future Work

- Enemy ranged fire is deterministic accuracy/burst with an aim-delay telegraph and
  offset tracer misses rather than simulated enemy projectiles; enemies now have
  progressive discovery, fireteam coordination, bounded fluid movement, `?`/`!`
  cues and body-relative IK weapon grips, but no dedicated aim/shoot/death
  animation clips, no NavMesh/squad pathfinding, destructible cover or enemy
  projectile ballistics; manual balance/visual QA remains pending.
- Ambient battle actors use rigged GLBs with walk/run clips only (idle holds walk
  frame 0; no aim/death clips), rule-driven positions and simple obstacle steering;
  no NavMesh pathfinding. A later synthetic audio pass adds ambient beds and
  distant battle one-shots synced to these events; manual listening/spatialization
  QA remains pending.
- Ambient battle actors intentionally fight the opposing ambient faction only;
  they do not attack players or damage the mission counterattack waves (the
  mission garrison/waves remain the player-facing force). Ambient combatants also
  cannot be targeted by player projectiles to preserve friendly fire disabled.
- Manual 2-PC LAN defense/choice sync QA and reference-hardware performance profiling
  of the LOD actor budget remain pending.
