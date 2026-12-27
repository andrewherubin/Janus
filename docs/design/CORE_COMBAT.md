# Combat Rules and Vertical Slice

**Status:** Implemented for deterministic rules, recoil/spread, projectile exterior ballistics, swept projectile simulation, body-zone hitboxes, fire-mode/reserve/partial-reload fidelity, host-authoritative Support-only paid revive parity and enemy roles/perception/cover/suppression; manual feel/visual QA, remaining player-side incoming armor/downed parity and deeper pathfinding/economy tuning remain pending
**Date:** 2026-12-27

## Implemented (`game/src/core/combat.py`, `game/src/core/ballistics.py`)

- `Weapon` dataclass with validated damage bounds (`1 <= min <= max`)
- `calculate_base_damage(weapon, rng)` / alias `calculate_damage`: deterministic
  integer damage in `[damage_min, damage_max]` with an injected `random.Random`
- `apply_armor_reduction(base_damage, armor_value)`: 25% reduction per armor
  point, result never below 1
- `check_friendly_fire(attacker, target)` -> always `False` (core invariant)
- Downed state: health strictly below 25% of max health
- Bleed-out timer countdown and death when it reaches zero
- Support-only revive: reviver pays 25 health, target healed up to 50 (capped at
  max health); non-support / non-downed / too-low-health reviver rejected
- `kill_merc`, `extract_merc`, permadeath state helpers

### Deterministic weapon ballistics (`game/src/core/ballistics.py`, `game/src/rules/combat_ballistics.gd`)

- Per-weapon recoil parameters from validated `game/data/weapons.json`
  (`recoil`, `recoil_vertical`, `recoil_horizontal`, `recoil_horizontal_bias`,
  `recoil_recovery`, `recoil_growth`) with normalized defaults for missing
  optional fields.
- `recoil_impulse(...)`: vertical climb plus pattern-driven horizontal drift
  (`RECOIL_PATTERN`) with an optional per-weapon horizontal bias, sustained-fire
  growth capped at `RECOIL_GROWTH_CAP`, ADS reduction scales
  (`ADS_RECOIL_VERTICAL_SCALE` 0.72, `ADS_RECOIL_HORIZONTAL_SCALE` 0.80),
  deterministic for a fixed roll.
- `recover_recoil(...)`: exponential ease-back of stored pitch/yaw toward zero
  (snaps tiny residuals to zero), so recoil kicks the camera/weapon visually and
  recovers instead of permanently drifting aim.
- `spread_degrees(...)`: hip/ADS base spread interpolation, movement penalty,
  crouch reduction (0.80), firing bloom with ADS reduction.
- `apply_spread_direction(...)` / `apply_spread(...)`: uniform cone spread for
  pellets/single bullets; mission uses the seeded runtime RNG.
- `distance_falloff(...)`: linear damage multiplier from 1.0 at
  `falloff_start` to `falloff_min` at weapon `range`, clamped beyond range.
- `calculate_hit_damage(...)`: zone multiplier, range falloff, then armor
  reduction (`apply_armor_reduction`). Headshots use half the target armor
  value (helmet mitigation) so rifle headshots reliably kill standard infantry
  while armored sergeants can survive low rolls.
- `pellet_damage(...)`: splits a rolled shell damage value across shotgun
  pellets (minimum 1 per pellet).

### Per-weapon projectile data and exterior ballistics

Weapons declare validated projectile fields: `bullet_speed` (m/s),
`bullet_gravity` (m/s^2, 9.81 real gravity), `bullet_drag` (linear drag 1/s),
`projectile_lifetime` (seconds) and `projectile_range` (metres). Each weapon
also has a distinct recoil/ADS/spread profile via the handling fields above.

| Weapon | Speed (m/s) | Gravity | Drag (1/s) | Lifetime (s) | Projectile range (m) | Recoil V/H/bias | Recovery/Growth |
|--------|-------------|---------|------------|--------------|----------------------|-----------------|-----------------|
| `rifle_m24` (M1 Garand) | 820 | 9.81 | 0.012 | 1.2 | 560 | 2.30 / 0.65 / +0.15 | 8.5 / 0.10 |
| `rifle_30cal` (M1918 Enfield) | 780 | 9.81 | 0.015 | 1.1 | 500 | 1.65 / 0.60 / -0.10 | 10.0 / 0.08 |
| `mg_browning` (M1919A4) | 800 | 9.81 | 0.020 | 1.0 | 460 | 0.85 / 0.70 / +0.05 | 6.5 / 0.075 |
| `shotgun_12ga` (8 pellets) | 400 | 9.81 | 0.100 | 0.55 | 120 | 3.60 / 0.95 / -0.20 | 6.0 / 0.10 |
| `pistol_1911` | 380 | 9.81 | 0.030 | 0.9 | 220 | 1.25 / 0.42 / +0.20 | 12.0 / 0.05 |

- `initial_projectile_velocity(direction, speed)`: normalizes aim and scales by
  muzzle speed.
- `advance_projectile(position, velocity, delta, gravity, drag)`: exact
  analytic step for linear drag plus constant gravity (zero-drag quadratic
  fallback), deterministic and shared with GDScript.
- `projectile_reach_time` / `projectile_drop_at_distance`: level-shot time of
  flight and vertical drop at a horizontal distance (None when drag makes the
  distance unreachable). Drop is subtle inside effective falloff range and
  clearly observable at extended range: e.g. at 100 m pistol drops ~0.34 m vs
  Garand ~0.073 m.
- `simulate_projectile(...)`: sampled trajectory until max time, max range or
  optional ground plane (bisection ground crossing); returns samples, times,
  end position/velocity, flight time, distance and `hit_ground`.
- `locate_hit_segment(start, end, ...)`: swept segment version of `locate_hit`
  used for per-tick projectile CCD so fast rounds cannot tunnel through bodies.
- Shared parity fixture covers weapon params, recoil bias, segment hits,
  projectile steps, drop/reach and trajectory simulation.

### Body-zone hitboxes (`locate_hit(...)`)

Enemy-local hit shapes (target origin at capsule center, ~0.7 m above feet):

| Part | Zone | Shape | Local center | Size |
|------|------|-------|--------------|------|
| head | head | sphere | (0, 0.72, 0) | radius 0.16 |
| torso | torso | box | (0, 0.25, 0) | half extents (0.24, 0.32, 0.15) |
| arm_l / arm_r | arm | box | (-/+0.33, 0.23, 0) | half extents (0.09, 0.26, 0.10) |
| leg_l / leg_r | leg | box | (-/+0.13, -0.42, 0) | half extents (0.11, 0.30, 0.12) |

- Ray vs sphere/AABB in target-local space (translation + yaw inverse rotation);
  nearest hit wins; `max_distance` lets mission wall/cover distance block hits;
  `alive=False` targets return no hit; dead enemies are skipped in mission.
- Zone multipliers: head **2.75x**, torso **1.0x**, arm **0.70x**, leg **0.65x**
  (unknown zones fall back to torso 1.0x for damage, rejected by host
  validation). Head armor effectiveness is **0.5x** of the target's armor value.
- Shared parity fixture: `game/tests/parity/combat_ballistics_cases.json`,
  generated/checked by `tools/build_combat_parity_fixtures.py`.

### Godot mission integration (`game/src/ui/mission.gd`)

- Weapon setup loads validated combat params into `_weapon_params`; LMB fires,
  RMB ADS reduces recoil/spread as the aim blend rises, R reloads, holding LMB
  sustains automatic fire for weapons flagged `automatic` (MG).
- Camera recoil lives on a dedicated `RecoilPivot` between camera pivot and
  camera (`_recoil_pitch`/`_recoil_yaw`), decays every frame, and the view
  weapon gets additive kick/sway; the base mouse look is untouched. Each shot
  uses the weapon's own vertical/horizontal/bias/growth/recovery and spread
  profile.
- Firing blooms `_spread_bloom` up to `spread_max` and recovers over time;
  movement and crouch state (read through a small optional helper) modify
  spread. There is **no hitscan weapon damage**: `_shoot` consumes ammo/recoil,
  draws deterministic spread rolls per pellet and dispatches projectile(s).
- **Projectile simulation:** host/solo authoritative projectiles spawn at the
  camera origin with `bullet_speed` along spread-adjusted aim, then each physics
  tick advance with exact gravity+drag (`_update_projectiles`). Per step a
  swept segment (`_advance_authoritative_projectile`) runs a world raycast
  (excluding players/enemies, blocked by cover/terrain/ground fallback) and
  `locate_hit_segment` against every alive enemy's current world position/yaw
  hitboxes; nearest hit wins and a closer wall blocks the zone hit. Projectiles
  ignore dead enemies, never hit shooters/players, despawn at
  `projectile_lifetime`/`projectile_range` or impact, and are capped at
  `MAX_ACTIVE_PROJECTILES` (96) with pooled unshaded streak visuals instead of
  collision nodes. Shotgun pellets each have their own trajectory; MG auto-fire
  spawns sequential projectiles; ammo/reload are unchanged. Enemy return fire
  remains a simplified line-of-sight attack (not part of player weapon
  ballistics yet).
- Impact resolves damage at projectile hit time: host rolls base damage at
  spawn (split for shotgun pellets), applies zone multiplier, distance falloff
  (based on flown distance) and armor via `calculate_hit_damage`, then calls
  `_apply_enemy_damage_with_zone` so event-feed/hit-marker/kill feedback only
  appears on actual impact. `_spawn_impact_fx` runs at the real hit point with
  zone/headshot accent and wall dust/decal.
### Fire modes, reserve pools and partial reloads (2026-12-27)

- Weapons declare validated `fire_modes` (`single`/`burst`/`auto`; arrays are
  unique valid modes, and `automatic` must match whether `auto` is present),
  optional `burst_rounds` (1-10, default 3) and `reserve_ammo` (default
  `magazine_size * 3`). Current data: M1 Garand, .45 pistol and shotgun are
  `["single"]`; M1919A4 MG is `["auto"]`; M1918 Enfield is `["single","burst"]`
  with 3-round bursts.
- Mission `B` cycles available modes (single still reports SEMI), cancels any
  ongoing burst, and updates the HUD fire-mode (`SEMI`/`BURST`/`AUTO`) plus
  reserve readout (`RESERVE n` / `NO RESERVE`). Burst fire fires one round on
  trigger press and follows up on weapon `fire_rate` cadence; single/hold
  suppression and MG held auto-fire are unchanged.
- `CombatBallistics.reload_result(ammo, magazine, reserve)` (Python + GDScript)
  moves `min(magazine - ammo, reserve)` into the magazine: reloads consume the
  reserve pool, allow partial fills when reserve is low, block full-mag or
  empty-reserve reloads, and expose `NO AMMO`/`NO RESERVE` HUD states.
- Host fire-request validation rejects modes outside the weapon's `fire_modes`
  (`bad_fire_mode`), keeps rate/dead/ammo/spread/sequence checks, tracks per-peer
  reserve and reload lockout, and performs partial reserve reloads; snapshots
  replicate per-peer magazine and reserve ammo back to clients. Recoil, spread,
  projectile exterior ballistics, zone multipliers, falloff, armor and shotgun
  pellet/ballistic behavior are unchanged.

### Enemy roles, perception, cover and suppression (2026-12-27)

- `EnemyAIRules` (`game/src/rules/enemy_ai_rules.gd`) is pure deterministic
  GDScript: data-driven `infantry`/`leader`/`gunner` profiles read
  `enemies.json` (`ai_role`, `squad_role`, `fov_degrees`, `cover_radius`,
  `preferred_range`, `hearing_range`, `perception_gain` plus existing
  vision/attack/movement values), deterministic progressive `discovery_step`
  awareness/state machine `patrol -> suspicious -> alert -> engage -> search ->
  regroup -> patrol`, bounded fluid steering/turn/grounding/separation/avoidance
  helpers, deterministic balanced fireteam builder (`build_squads` of 3-4 with
  leaders), shared contact awareness (`shared_awareness`/`share_targets`),
  bounding overwatch/suppression/flank/regroup tactic assignments with hard
  contract scaling, deterministic local cover candidates and selection,
  suppression resistance and hit-zone reactions.
- Mission integration probes real world LOS/FOV and physics-raycast cover
  candidates around the enemy's local position inside the existing aggro/leash
  envelope (no NavMesh; headless/no-world cover probes fail closed to
  strafing/hold). Mission defenders face the rig's +Z forward, have `?`/`!` world
  awareness cues, share squad contacts/callouts, and replicate `squad_id`/role/
  tactic/awareness/last-seen/stimulus fields in host snapshots. Gunners hold/
  suppress, leaders/riflemen bound between overwatch and flank elements, leaders
  alert nearby allies; suppressed or alert/regroup enemies cancel aim/fire. Hit
  reactions add zone-based flinch/stagger/suppression timers, conditional labels
  include role/state tags, and death keeps procedural corpse fall with
  role-appropriate dropped weapon feedback (MG gunner drops MG, officers drop
  rifles). Rigged weapons are mounted body-relative and gripped by two-bone arm
  IK with deterministic distance-driven blended walk/run poses; tint flashes reuse
  material overrides in place.
- Missed enemy shots compute deterministic near-miss offsets (`EnemyCombatRules.miss_target`) and
  emit throttled HUD whiz-by/suppression event-feed feedback without damage or
  hit feedback; fairness rules (aim telegraph, accuracy penalties, bursts,
  distance scaling, crouch LOS reduction) remain intact.
- Snapshot replication carries enemy `ai_role`/`ai_state`/`cover_pos`/
  `suppressed_timer` alongside player ammo/reserve.

- **Host-authoritative multiplayer firing:** clients send
  `_request_fire_rpc(weapon_id, origin, forward, spread, rolls, shot_seq,
  shot_id, fire_mode)` (and `_request_reload_rpc` on reload) and render a local visual-only
  projectile immediately. Host validation (`_host_validate_fire_request`) checks
  sender, shooter alive state, peer weapon match, finite normalized direction,
  spread bounds, per-pellet roll count/range, monotonic shot sequence + unique
  shot id, shooter proximity/origin, facing alignment, rate/cooldown, reload
  lockout and host-tracked magazine ammo. Host spawns the authoritative
  projectile(s) with host-rolled damage and broadcasts
  `_net_projectile_spawn`/`_net_projectile_end` for moving streak visuals and
  impact FX plus existing `_apply_enemy_damage_zone` damage/kill broadcasts.
  Clients never submit zone/damage/hit results; legacy client hitscan RPCs
  (`_request_shot_hits_rpc`, `_request_damage_enemy_rpc`) were removed.
  `_host_apply_shot_hits` remains as an internal deterministic damage helper
  covered by tests, and net-smoke mission completion still works via the
  authoritative enemy-damage RPC path.

- `MissionHud` center feedback: no permanent hip-fire or ADS reticle dot/crosshair.
  Only confirmed hits briefly show an `X` marker (rust body, amber `COLOR_HEADSHOT`
  headshot) for ~0.22-0.25 s; spread bloom no longer scales a center reticle.
  Iron-sight ADS uses the aligned viewmodel sights; the scoped rifle swaps to a
  circular magnified optical overlay with thin open-center duplex reticle lines
  once fully aimed.

### Runtime co-op revive parity (2026-12-27)

- `CombatRules` adds pure helpers `can_revive_class`, `is_downed_health` and
  `revive_health_result`, and `perform_revive` now uses them so Support-only,
  `REVIVE_HEALTH_COST` (25), `REVIVE_MAX_HEAL` (50), target-max-health cap and
  downed `<25%` remain single-sourced with `game/src/core/combat.py`.
- `mission.gd` registers each client's active mercenary class/max health with
  the host (`_request_register_merc_rpc`/`_host_register_peer_merc`, validating
  known class/positive health, idempotent and immutable after first
  registration). `_request_revive_rpc` derives the reviver from the
  authenticated remote sender; `_host_validate_revive_request` rejects
  non-host/invalid/self/unknown/disconnected/freed peers, non-Support classes,
  dead/downed revivers, dead/non-downed targets, targets at or above the
  canonical downed threshold, revivers at or below 25 health, and pairs beyond
  the 2.5 m revive range. `_host_revive_player` applies the canonical 25-health
  reviver cost and `min(50, target.max_health - target.health)` heal, broadcasts
  both reviver and target states, and preserves revive chime/radio feedback;
  repeat revives reject because the target transitions to alive. Local revive
  prompts require a living Support mercenary above cost; solo/offline flow stays
  unchanged (no peer revive, zero HP ends the deployment). Field Manual and
  contextual downed copy name Support-only revival.
- Remaining V1-042 gap: player-side incoming damage armor reduction and runtime
  downed `<25%` threshold parity for damage; runtime revive is covered by
  `tests/unit/mission_revive_parity_test.gd` (8 tests).

## Tested By

- `game/tests/unit/core/test_combat_damage.py`
- `game/tests/unit/core/test_combat_ballistics.py`
- `game/tests/integration/core/test_combat_vertical_slice.py`
- `game/tests/integration/core/test_paper_loop.py`
- `tests/unit/combat_overhaul_test.gd`
- `tests/unit/projectile_ballistics_test.gd`
- `tests/unit/weapon_ai_backlog_test.gd`
- `tests/unit/enemy_squad_ai_test.gd`
- `tests/unit/combat_rules_test.gd`
- `tests/unit/mission_revive_parity_test.gd`
- `tests/unit/mission_hud_test.gd`
- `tests/unit/ads_sight_picture_test.gd`
- `tests/unit/mission_graphics_test.gd`

## Living Battlefield and Bounded Enemy Aggro (Implemented, Godot runtime)

- `game/src/rules/battlefield_rules.gd` runs a deterministic seeded two-sided
  Allied/German battle across all four map sectors plus the crossroads
  (20 squads, 60 combatants) independent of the player. Squads fight with
  deterministic hits/casualties, regroup after 32 s with local replacements,
  and flip sector control after 8 s of uncontested presence.
- `game/src/ui/battlefield_runtime.gd` streams rigged ambient actors only for
  sectors within 205 m (max 2 sectors / 24 actors), with corpse/transient caps,
  simple static-body steering fallback and event-feed notices; distant sectors
  stay rules-only. Host simulates and replicates compact snapshots/clients
  apply; ambient actors are not mission targets and cannot hurt or be hurt by
  the player (friendly fire stays disabled).
- Mission defenders (`mission._enemies`) use bounded local aggro/leash:
  32-52 m aggro radius, 46 m objective leash (68 m final assault leash), local
  post hold/patrol when not engaged, 9 s alert from player gunfire within 42 m
  only (suppressed for gunfire originating inside the allied camp safe radius),
  and return/reset when the player leaves the leash. Enemies cannot aggro,
  perceive or fire on players inside the 32 m allied camp safe radius and their
  desired movement is clamped outside it. Counterattack wave units advance
  toward the final captured key position within a 76 m leash.
- Mission force remains the sole player-projectile target set; the local
  per-objective defender squads + 12-defender final key garrison (25-26 enemies
  total per mission) plus optional 4/5/6 defense waves are scoped to the mission
  sector and objective completion never depends on map-wide ambient groups.
- Mission garrison defenders also use deterministic `EnemyAIRules` roles
  (infantry/leader/gunner), local perception states (patrol/alert/search/engage/
  regroup), FOV/LOS checks, bounded cover probing/peek/regroup/withdraw and
  suppression against the same aggro/leash envelope; see `docs/design/CORE_COMBAT.md`.
  No NavMesh pathfinding is used; headless/no-world cover probes fail closed.

## Planned / Not Implemented Yet

- Manual feel/visual QA of recoil patterns/bias, projectile streak/drop readability, ADS sight-picture alignment/scope-overlay readability (no permanent HUD dot), brief hit-marker visibility, headshot feedback timing and TTK across all five weapons on reference hardware/input.
- Manual QA of new fire-mode switching/burst/reserve/partial-reload HUD and enemy cover peeking/suppression/whiz-by feedback; enemy projectile ballistics (enemy return fire is still a simplified line-of-sight attack), bullet penetration/ricochet/wind, destructible cover, and reserve-ammo economy/carry limits beyond per-weapon pools.
- NavMesh/route pathfinding and full squad path planning beyond deterministic local cover candidates and fireteam bounding/flank steering; manual playtest balance/soak QA.
- Player-side incoming damage armor reduction and runtime downed `<25%` threshold parity (V1-042 remaining gaps; runtime co-op revive parity is implemented).
- JSON Schema-based content validation (loaders currently validate inline).
