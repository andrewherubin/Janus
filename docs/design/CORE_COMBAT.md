# Combat Rules and Vertical Slice

**Status:** Implemented for deterministic rules, recoil/spread, body-zone hitboxes and location damage; manual feel/visual QA and deeper AI/economy tuning remain pending
**Date:** 2026-12-26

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
  (`recoil_vertical`, `recoil_horizontal`, `recoil_recovery`, `recoil_growth`)
  with normalized defaults for missing optional fields.
- `recoil_impulse(...)`: vertical climb plus pattern-driven horizontal drift
  (`RECOIL_PATTERN`), sustained-fire growth capped at `RECOIL_GROWTH_CAP`,
  ADS reduction scales (`ADS_RECOIL_VERTICAL_SCALE` 0.72,
  `ADS_RECOIL_HORIZONTAL_SCALE` 0.80), deterministic for a fixed roll.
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
  weapon gets additive kick/sway; the base mouse look is untouched.
- Firing blooms `_spread_bloom` up to `spread_max` and recovers over time;
  movement and crouch state (read through a small optional helper) modify
  spread. Bullets use the actual camera basis plus cone spread and weapon range;
  shotgun fires `pellet_count` independent pellet rays.
- World obstruction raycast excludes players and enemies, then body-zone
  intersection runs up to the wall distance; dead enemies are ignored; capsule
  colliders no longer decide hit location.
- Host-authoritative damage pipeline `_host_apply_shot_hits(shooter, hits)`:
  validates zone/enemy state/range (and for remote clients in ENet: shooter
  node, facing, wall line-of-sight, zone plausibility), rolls base damage with
  host RNG, splits shotgun pellets, applies zone/falloff/armor, aggregates
  pellets per enemy (highest-priority zone), broadcasts
  `_apply_enemy_damage_zone`, and drives HUD/event feedback:
  `Headshot on <enemy> for <dmg>!`, `Hit <enemy> (arm|leg) for <dmg>.`,
  torso `Hit <enemy> for <dmg>.`, and headshot kill `Headshot - <enemy> down!`.
- Existing `_apply_enemy_damage(index, hp, alive, damage)` and
  `_request_damage_enemy` remain compatible (torso/close-range wrappers); net
  smoke payload shape is unchanged.
- `MissionHud` center feedback: no permanent hip-fire or ADS reticle dot/crosshair.
  Only confirmed hits briefly show an `X` marker (rust body, amber `COLOR_HEADSHOT`
  headshot) for ~0.22-0.25 s; spread bloom no longer scales a center reticle.
  Iron-sight ADS uses the aligned viewmodel sights; the scoped rifle swaps to a
  circular magnified optical overlay with thin open-center duplex reticle lines
  once fully aimed.

## Tested By

- `game/tests/unit/core/test_combat_damage.py`
- `game/tests/unit/core/test_combat_ballistics.py`
- `game/tests/integration/core/test_combat_vertical_slice.py`
- `game/tests/integration/core/test_paper_loop.py`
- `tests/unit/combat_overhaul_test.gd`
- `tests/unit/combat_rules_test.gd`
- `tests/unit/mission_hud_test.gd`
- `tests/unit/ads_sight_picture_test.gd`
- `tests/unit/mission_graphics_test.gd`

## Planned / Not Implemented Yet

- Manual feel/visual QA of recoil patterns, ADS sight-picture alignment/scope
  overlay readability (no permanent HUD dot), hit-marker feedback and TTK tuning
  across all five weapons on reference hardware/input.
- Full fire-mode selector (semi/auto/burst UI), reserve-ammo economy, magazine
  partial-reload behavior, suppression/whiz-by feedback, deeper enemy
  accuracy/ballistics and cover behavior, destructible cover.
- Enemy AI nodes/state machine improvements (patrol/chase/attack, cover,
  pathfinding); current enemies still use simple chase/strafe/contact.
- JSON Schema-based content validation (loaders currently validate inline).
