# Combat Rules and Vertical Slice

**Status:** Partially implemented - pure-Python combat rules exist; Godot FPS controller/weapon nodes/enemy AI pending
**Date:** 2026-12-24

> Implementation note: only the pure-Python rules below are implemented. The
> Godot/rendering/input details are design targets for a future milestone and do
> not exist as code yet.

## Implemented (`game/src/core/combat.py`)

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

## Tested By

- `game/tests/unit/core/test_combat_damage.py`
- `game/tests/integration/core/test_combat_vertical_slice.py`
- `game/tests/integration/core/test_paper_loop.py`

## Planned (Not Implemented)

- Godot FPS controller, weapon nodes, projectiles, hit detection, animations
- Enemy AI nodes/state machine (patrol/chase/attack) and spawning
- Render assets, collision bodies, UI HUD and extraction zone visuals
- JSON Schema-based content validation (loaders currently validate inline)
