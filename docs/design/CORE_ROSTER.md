# Roster & Recruitment - Pure Core

**Status:** Implemented - `game/src/core/roster.py` / `game/src/core/identity.py`
(pure Python, stdlib only), mirrored by `game/src/rules/roster_rules.gd` /
`identity_rules.gd`. Active profile era is **WW1 (Somme/Ancre, September 1916)**.

## Data Structures

- `Mercenary`: `uuid`, `class_type` (`vanguard`/`marksman`/`support`/`specialist`),
  `rarity`, `level`, `xp`, `max_health`, `health`, `bleed_timer`, `state`
  (`active`/`extracted`/`dead`), `equipment` list. `equip(item_id)` enforces
  capacity and rejects duplicates.
- `PlayerRoster`: `player_id`, `max_size=3` (roster cap), `add_merc`,
  `can_recruit`, `get_count`, `get_merc`.
- `ClassCapacity`: capacities `vanguard=4`, `marksman=3`, `support=2`,
  `specialist=3`; unknown class defaults to 3.
- **WW1 role mapping:** `ROLE_TO_CLASS` / `CLASS_TO_ROLE` map the four
  `roles_ww1.json` roles onto the existing capacity/economy slots without a
  schema rename:
  - `rifleman` -> `vanguard` (capacity 4; British SMLE, German Gewehr 98)
  - `bomber` -> `specialist` (capacity 3; grenades/demolition/wire kits)
  - `sniper` -> `marksman` (capacity 3; SMLE/G98 scoped role; side kits)
  - `signaller` -> `support` (capacity 2; **only signaller/support may revive**)
- WW1 identity (`identity.py`, `game/data/ww1/identity_ww1.json`, GDScript
  `identity_rules.gd`): `ORIGIN_ERAS = ("ww1",)` / label `World War I`,
  British/Commonwealth + German origins (16), period callsigns, uniform
  palettes `khaki` (British drab), `feldgrau` (German field grey), `olive`,
  `slate`, `sand`, `field_brown`; helmets `brodie`, `stahlhelm`,
  `brodie_netted`, `stahlhelm_netted`; role gear variants
  `ammo_bandolier`/`wire_cutters`/`entrenching_tool`,
  `binoculars`/`scrim`, `field_telephone`/`first_aid_satchel` (plus
  `demolition_satchel`/`smoke_bomb` for bomber); model variants
  `rifleman_1916`, `sniper_1916`, `signaller_1916`, `bomber_1916`.
  Legacy invalid/missing identity fields deterministically fill from UUID seed.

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

`game/tests/unit/core/test_roster_recruitment.py`,
`test_roster_identity.py`, `test_identity.py` cover distribution tolerances,
deterministic recruitment, role/class capacities, WW1 identity tables/data
parity, origin/palette/helmet/gear/model pools, legacy field repair and roster
cap. GDScript mirrors: `tests/unit/roster_rules_test.gd`,
`mercenary_identity_test.gd`, `mercenary_ui_test.gd`.

## Planned (Not Implemented)

- Rare traits/abilities beyond rarity label
- Full authored WW1 runtime character/uniform integration (shared base GLB pool
  remains a temporary look-dev/runtime fallback until the character stream
  lands)
- Godot roster/recruit UI full visual re-theme (minimal WW1 copy/identity is
  wired; visual re-theme is a later stream)
