# Mercenary System Critique & Redesign Spike

**Status:** Design spike / recommendation only. Nothing in this document is
implemented in `game/src/` or `game/data/`; the shipped rules still run the
current levels/classes/rarity/XP system. The only executable artifact is the
deterministic prototype `tools/spikes/mercenary_system_prototype.py`
(self-check passes; see section 8).
**Branch:** `spike/mercenary-system` (based on `main` `dc996d9`), not pushed,
not merged.
**Date:** 2026-12-28
**Related:** `docs/context/INVARIANTS.md`, `docs/design/CORE_ROSTER.md`,
`CORE_PROGRESSION.md`, `CORE_CONTRACTS.md`, `CORE_MISSIONS.md`,
`NEXT_ERA_CARRYOVER.md`, `MULTI_ERA_ARCHITECTURE.md`, `SAVE_SYSTEM.md`,
`WW1_VERTICAL_SLICE.md`, `docs/spikes/WW1_CORE_GAMEPLAY.md`.

---

## 0. TL;DR recommendation

Keep the core fantasy that already works: **named people, roster cap 3,
permadeath, no regeneration, deployment -> get them out alive (or lose them),
host-authoritative co-op, deterministic seeded rules, local saves, `$0`
recurring cost**. Also keep `ww1` missions/contracts/identity data as raw
material, but stop dressing it up as a free-to-play extraction shooter.

Scrap the inherited RPG/extraction-shooter layer completely:

- **no levels or XP** (neither merc nor player),
- **no skill trees / specialization unlocks**,
- **no fixed classes** (`vanguard/marksman/support/specialist`),
- **no rarity** (`common/uncommon/rare`, 1-in-15 rare),
- **no class equipment capacities or fake EQUIP toggle**,
- **no free infinite recruit/contract reroll slot machine**,
- **no player-level reward multiplier treadmill**.

Replace them with one small, legible system:

1. **People**: name, period nickname, origin/background, **2 traits**
   (1 positive + 1 positive-or-flaw), **wounds/scars**, and a compact service
   record. No stats, no levels.
2. **Kit-defined roles**: four kit slots (Primary, Sidearm, Tools, Satchel).
   Roles are *derived from what is carried* (`Rifleman`, `Sniper`, `Bomber`,
   `Signaller`, `Stretcher-bearer`). Revive requires a first-aid satchel (or
   the `Stretcher-Bearer` trait), not a class. Limited kit lives in a shared
   **company locker** and is lost if the carrier dies.
3. **Company ledger (GBP)**: contract fee shown upfront and paid **only when
   the merc extracts alive after completing the objectives**; hard contract
   x1.5; optional objective bonus; killed merc costs a small death gratuity
   and their limited kit. Funds buy replacement kit and (later) better draft
   stock. A `Roll of Honour` records the dead; retirement returns a veteran
   and their kit.
4. **One draft cycle**: 3 candidates, free sign, no rerolls until the next
   contract cycle; candidates are chosen for traits/background, not rarity or
   weapon stat bars.
5. **Light wounds**: extracted-after-downed leaves a merc `WOUNDED`
   (deploys at 70 max HP, clears on a clean extraction or £15 treatment) plus
   a narrative scar. No medkit regen, no hit-point grind.
6. **Company progression instead of player XP**: contract count drives a
   simple company standing tier that improves draft quality/options; the
   mercs themselves never grow a hidden power curve.
7. **3-tab shell**: `DEPLOY` (Orders + Muster + Kit in one flow), `SECTION`
   (roster, Draft, Roll of Honour, ledger), `LAN`; Settings/Profile/Manual
   stay utilities. Six tabs and the Deploy -> Contracts -> Armory lock-in
   chain disappear.

Also fix three live inconsistencies found while auditing the current code:

- `GameState.start_mission()` **full-heals every living roster merc** even
  though the UI copy says "Wounds do not heal" and "No regeneration".
- `GameState.complete_objective()` / `extract_all()` credit **every living
  roster member** on every mission even though only the selected merc is
  played (and only the active merc can die in `mission.gd`). Bench mercs
  passively earn XP and can never be lost.
- In co-op only the host's `GameState.extract_all()` settles a roster;
  clients merely receive `last_result` (`_apply_extract_result`), so the
  current net flow does not persist guest merc outcomes.

Scope estimate: **~13-21 engineer-days** (core/data/save/tests 4-6, UI shell
5-8, mission hooks/co-op 3-5, tuning/QA 1-2). It deletes more production code,
tests and UI than it adds and replaces the planned v4 save schema only once
(no v4-then-v5 churn).

Requires explicit user decisions in section 7, including three
`INVARIANTS.md` wording changes.

---

## 1. Blunt critique of the current system

### 1.1 Inventory: what exists today

| Piece | Where | Current facts / numbers |
|---|---|---|
| Mercenary record | `game/src/core/roster.py` `Mercenary`; `game/src/rules/mercenary_data.gd` | `class_type`, `rarity`, `level`, `xp`, `max_health=100`, `health`, `bleed_timer`, `state` (`active/extracted/dead`), `equipment` list, 10 identity fields (`name`, `callsign`, `origin`, `background`, `skin_tone`, `uniform_palette`, `helmet_variant`, `gear_variant`, `model_variant`, `origin_era`). |
| Roster | `PlayerRoster` (`roster.py`), `GameState.roster` | `max_size=3`. One `selected_merc_uuid` is played; yet core loops credit every non-dead roster member (see 1.6). |
| Classes / capacities | `CLASS_CAPACITY` = `vanguard 4, marksman 3, support 2, specialist 3`; `ROLE_TO_CLASS` = `rifleman->vanguard, bomber->specialist, sniper->marksman, signaller->support` | Duplicated in `roster.py`, `progression.py`, `roles_ww1.json` (`class_type`, `capacity`, `role_classes`, `class_sides_primary`), `ww1_validation.py`, `content_service.gd`, `loaders.py`. On disk roles have capacities `rifleman 4, bomber 3, sniper 3, signaller 2`. |
| Rarity | `RecruitProbability` in `roster.py` / `roster_rules.gd` | `rare = 1/15 (6.67%)`, `common = 0.80 - rarity_bonus`, `uncommon = remainder`, `rarity_bonus = min(0.20, (level-1)*0.05)`. But `GameState` always recruits at level 1, so the level bonus is **dead at runtime**. Rarity has **zero gameplay effect**; only a chip colour (`UITheme.rarity_color`). `INVARIANTS.md` pins it as an invariant. |
| Recruitment | `GameState.roll_recruit_candidates` / `refresh_recruit_candidates` / `recruit_candidate` | 3 random candidates, random class, free unlimited `REFRESH`, sign one resets pool for 3 fresh, `SIGNING FEE NONE`. Candidates exist in memory only (not persisted). `recruit_merc` API also exists with a preferred class. |
| Identity | `core/identity.py`, `rules/identity_rules.gd`, `game/data/ww1/identity_ww1.json` | Three copies of the same tables: **35 first names, 30 last names, 37 callsigns, 16 origins** (10 British/Commonwealth, 6 German), 6 skin tones, 6 uniform palettes, 4 helmets, 9 gear labels, 4 class model variants. Callsigns are modern action-hero/gacha (`Nitro`, `Reaper`, `Viper`, `Havoc`, `Maverick`, `Kodiak`, `Wraith`, ...). Backgrounds are one cosmetic sentence. Origin side is hardcoded twice (`identity.py` `GERMAN_ORIGINS`, `identity_rules.gd` `origin_side`). |
| Roles / kit data | `game/data/ww1/roles_ww1.json` (362 lines) | Four role blocks with `capacity`, `primary_by_side`, `weapons`, `kit`, `revive` (only `signaller`), `wire_cut_multiplier` (`0.55` bomber, `1.8` others), `solo_action_multiplier` (`1.0` all), `class_type`, `kit_by_side`, plus `weapon_actions` for 10 weapons. **`kit`, `kit_by_side`, `wire_cut_multiplier` and `solo_action_multiplier` are not used by mission gameplay** (only validated/tests and `ContentService.role_kit_for_class`, which only tests call). Signaller `capacity=2` but `kit_by_side` lists 3 items. |
| Equipment / Kit UI | `MercenaryData.equip`, `hub.gd` `_equip_selected` / `_unequip_selected` | `equipment` is a flat list capped 4/3/2/3 by class with duplicate rejection. The Armory `EQUIP` button only equips `get_weapon_for_class(class_type, side)`: one primary weapon id. Other kit items (Mills, smoke, demolition satchel, wire cutters, field telephone, first-aid satchel, binoculars, flare pistol, scrim) cannot be equipped in UI and **never reach mission logic**. `mission.gd` derives the player's weapon from `class_type`, not `merc.equipment`. `CLEAR` erases the whole list. |
| Progression | `core/progression.py` (307 lines), `rules/progression_rules.gd` (274 lines), `game/tests/parity/rewards_progression_cases.json` (713 lines) | XP curve `max(100, int(100 * 1.5^(level-1)))`; cumulative XP to levels 1-10: `0, 100, 250, 475, 812, 1318, 2077, 3216, 4924, 7486`. Base reward `120` merc XP per extracted survivor, `60` player XP; hard `x1.25`; `partial` scales by extracted/eligible survivors and `0.5` player scale; optional old defense bonus `+25%`. Specializations: 2 per class at levels 5/10 (specialist 3/6); effects are only **+5% / +10% mission XP** (`Shield Mastery`, `Weapon Specialist`, `Aim Reflexes`, `Shot Specialist`, `Heal Specialist`, `Supply Master`, `Misc Mastery`, `Specialist Ultimate`); no selection, no abilities, WW2-flavoured names. Player XP/level is a second copy of the same curve persisted in profile; `player_level` raises contract reward `+10%/level`, capped `+50%` at level 6. |
| Contracts | `core/contracts.py`, `rules/contract_rules.gd`, `contract_data.gd` | 2-3 options; `is_hard` 40% chance giving `+25%` XP; reward multiplier from player level; `difficulty_hidden` / `reward_hidden` flags; `mission_id` bound to the 2 WW1 missions; `player_side` mixed across British/German; free `REFRESH OFFERS`; no cost, no gear requirement. `hard` changes no mission content at all - same 2 missions, just a hidden XP multiplier. |
| Missions / extraction | `game/data/missions.json` (2 records: `ww1_over_the_top`, `ww1_stand_to`) | 7 and 5 objective entries; optional indices `[5]` / `[3]`; extraction is the final objective; no optional-objective reward hook exists in `progression.py` (only legacy `bonus_xp_percent` from the old defense phase). `time_limit_seconds` 900 / 840. |
| Combat / revive / death | `core/combat.py`, `rules/combat_rules.gd`, `mission.gd` | Downed `<25%` HP, revive heals 50 for 25 HP cost, only `class_type == "support"` can revive (`can_revive_class`), bleed timer ticks to `dead`; permadeath removes roster entry in `_apply_permadeath`; `mission.gd` applies damage only to the active merc (`merc.health -= damage`, `merc.state = "dead"` at 0). |
| Save | `platform_services/save.py`, `app/save_service.gd` | Schema v3: `profile.era_pref="ww1"`, `roster` payload includes derived `unlocked_specializations`, `player_xp`, `player_level`, `last_reward_summary`, `mission_reward_claimed`; candidates are not saved. Planned v4 in `MULTI_ERA_ARCHITECTURE.md` still embeds `player_xp`, `player_level`, `specializations` in `company`. |
| UI shell | `game/src/ui/hub.gd` (2,614 lines), `results.gd` (581), `boot.gd` (649), `lobby_panel.gd` (607), `profile.gd` (358), `story_copy.gd` | 6 tabs `DEPLOY / MERCENARIES / RECRUIT / CONTRACTS / ARMORY / MULTIPLAYER`; header `LV` chip + player XP bar; Deploy locks merc -> Contracts locks contract -> Armory equips + `LOCK IN & DEPLOY`; 3-tab detour with checklist warnings (`LOCK MERC ON DEPLOY`, `LOCK CONTRACT ON CONTRACTS`). Recruit shows 3 bays, rarity/era chips, 4 weapon stat meters (`DMG/RNG/ROF/MAG`), role/weapon/origin/look lines, `SIGNING FEE NONE`, `REFRESH`. Mercenaries shows role/rarity/level/state chips, XP + HP meters, `SPECS ... (+N%)`, `MAKE ACTIVE`. Results shows reward formula totals, XP/level transitions, `newly_unlocked_specializations`; every merc card shows `Role · LV n · Rarity`. |

### 1.2 What each piece actually contributes

| Piece | Decision value today | Cost / friction | Verdict |
|---|---|---|---|
| Named identity + origin + background | Real flavour and attachment; best part of the current system | Triple-maintained tables (Python/GDScript/JSON), modern callsigns, cosmetic-only, origin-side uniform coupling conflicts with contract-side uniforms | **Keep & deepen**: single era-packed data source, period nicknames, traits and record |
| Permadeath + no regen + extraction | The core fantasy and the only stakes | Contradicted by full-heal on deploy and bench-passive credit; no wound/kit consequence beyond losing the avatar | **Keep & fix**: real deployed-merc scope, kit loss, wounds, Roll of Honour |
| 4 classes + capacities | Locks weapon/revive role; makes recruit choice legible at a glance | Mapping sprawl across 6 files; class-locked kit and revive contradict loadout/gear fantasy and multi-era kit catalogs; `kit_by_side` / `wire_cut_multiplier` are dead data; no actual equipment choice | **Scrap**: kit slots + derived roles + traits |
| Rarity (1/15 rare etc.) | Virtually none: no effect, only chip colour and UI tests | Invariant pinned to an RNG roller with unused level scaling; gacha smell ("rare recruit") in a grounded WW1 game | **Scrap**: visible traits instead |
| Levels + XP curve | Number goes up; makes specialization thresholds reachable after 5-10 missions (L5 = 812 XP ~ 7 standard missions; L10 = 7,486 XP ~ 62 standard missions) | 3x-faster hidden grind curve, mostly meaningless because mercs die ("progression loss" invariant refers to XP that takes dozens of runs), and a dead-end: specializations only give back +5/+10% XP | **Scrap** |
| Specializations / skill tree | +5%/+10% XP only; no ability/choice | 8 WW2-named bonus labels, parity fixture and UI progress everywhere; reinforces grind | **Scrap** |
| Player XP/level | Abstract meta multiplier +10%/level x1.5 reward cap | Separate progression divorced from people; scale rewards instead of making contracts interesting; UI header chip + bars + profile fields | **Scrap**: company ledger/standing |
| Recruit 3-candidate flow | Choosing a person is good | Free unlimited refresh = slot machine; only meaningful attribute is class; rarity/weapon stat bars are noise; sign one -> instant new 3 | **Simplify**: 1 draft cycle of 3, trait/background choice |
| Kit capacity + EQUIP | Illusion of loadout choice: one class primary | 4/3/2/3 caps, duplicate check, pips, checklist "KIT 1/4", dead `equipment` in mission | **Replace**: real 4-slot kit, shared locker, weapon actually drives mission |
| Hidden contract risk/reward | None: card shows `???`; clicking each card calls `reveal()` and permanently shows risk/reward before lock-in | Extra flags, chips, tooltip text; still ends in binary HARD = hidden +25% XP with unchanged mission | **Simplify**: show risk, fee and optional bonus clearly; make hard a real mission modifier |
| Optional objective | Recorded in debrief; currently **no reward effect** | Extra objective flags only | **Keep**: tie to bonus fee + record |
| Appearance customisation | Cosmetic; nice for attachment | Era-specific fields in universal record; 3 option rows duplicated in Mercenaries and Kit; drags WW1 palette/helmet onto future eras | **Simplify**: era-derived look from person+side, optional per-era cosmetic override |
| Co-op registration | Host validates class + max HP | Only host roster settles outcomes; guest merc never persists | **Fix during migration**: host validates kit/traits snapshot, broadcasts per-peer outcome; each local save settles its own merc |

### 1.3 Where the current system clashes with the core fantasy

1. **It is a second-hand extraction-shooter progression stack.** Rarity,
   levels, +XP% specializations, player-level reward scaling, free reroll
   drafts and class-locked operators are recognisable extraction-shooter
   conventions. None of them express "a contracted out-of-time section on the
   Somme". They add menus and numbers between the player and the decision the
   user actually cares about: *who do I send, what do I risk, and did they
   come back?*
2. **XP is a treadmill with no payoff, and permadeath makes it worse.** A
   level-10 merc needs ~62 standard missions; surviving that is unlikely, and
   the reward is just x1.15 XP rate. Meanwhile an extracted level-1 merc
   contributes exactly like a level-10 one in the next fight because stats
   never change. Levels do not even change combat; only the XP multiplier
   changes.
3. **Specializations are fake.** Eight names, two thresholds per class, no
   choices, no abilities, just +5%/+10% mission XP - a hidden bonus that
   multiplies its own grind. The doc itself marks selection/abilities "Planned
   (Not Implemented)".
4. **Classes lock identity and contradict multi-era.** A merc is permanently
   `vanguard`/`support` with a fixed capacity and fixed class model variant.
   Future eras will have different kit vocabularies (weapons, tools, medical,
   comms); a fixed 4-class table + class capacity cannot be shared across
   eras without an era-specific class mapping per pack. Worse, `roles_ww1.json`
   already shows the strain: WW1 "roles" are just a display mapping over old
   internal ids.
5. **Kit is decorative.** `equipment` never reaches the mission; `mission.gd`
   asks `get_weapon_for_class(merc.class_type)`. All the interesting WW1 kit
   already present in `roles_ww1.json` (wire cutters, demolition satchel,
   field telephone, first-aid satchel, smoke, binoculars) is unused gameplay
   data. The `wire_cut_multiplier` that would make the Bomber special is
   validated but never read.
6. **Rarity/recruit loop is a slot machine.** Free infinite `REFRESH`, no
   cost, candidates only differ by random class and a cosmetic rarity label;
   `RecruitProbability`'s level bonus is dead because `GameState` always
   recruits at level 1. "Rare" adds zero mechanics, only colour.
7. **The board lies about risk.** `HARD` is a coin-flip flag worth +25% XP
   with no mechanical difference to the mission; `???` hides it until you
   click the card, and because selecting reveals and keeps the value, every
   offer can be inspected before locking in. It is neither truly hidden nor
   informative.
8. **Roster cap 3 is not a squad or a bench.** Only one merc is played, only
   one can die, yet `start_mission` resets and `complete_objective` /
   `extract_all` credit every living roster member. Two "bench" mercs get
   free extraction and XP. The only real cost of bringing/keeping them is
   none.
9. **"Wounds do not heal" is false in code.** `GameState.start_mission`
   restores `health = max_health` for every living roster merc before every
   deployment; `StoryCopy.HUB_FIELD_NOTES`, onboarding and `BRIEFING_TIP` say
   wounds do not heal. There is no between-contract injury state.
10. **Co-op persistence gap.** Only host roster is settled on extraction;
    guest mercs are reduced to `(class_type, max_health)` and their local
    `GameState` receives only `last_result`. If the redesign changes what a
    merc is (kit/traits), this seam has to be rebuilt anyway.
11. **UI burden is out of proportion.** 6 tabs, 3-step lock-in chain with
    checklist warnings, 3,000+ lines in `hub.gd` + `mercenary_ui_test.gd` +
    `ui_screens_revamp_test.gd` + `ui_polish_test.gd` guarding XP/spec/rarity
    copy. For a 10-15 minute mission loop, three tabs of pre-deploy ceremony
    is pure friction.
12. **Maintenance drag.** Triple identity tables, duplicated role/class maps,
    `progression.py` + GDScript mirror + 713-line parity fixture. `class_type`
    alone appears in 47 files; `speciali` in 74 files (incl. docs); `rarity`
    in 30 files. Every multi-era change pays this tax for zero fantasy value.

---

## 2. Design pillars / fantasy

### 2.1 What a Janus mercenary *is*

A named person with a life before the company, not a build:

- **A past**: a period origin (Dublin stoker, Silesian foundryman, Kent hop
  picker, Bavarian forester) and one dry line of background. Origin is
  civilian history, not loyalty - the uniform and kit are issued by the
  contract side and era.
- **A couple of human edges and flaws**: 2 traits that say what they are good
  at and where they are weak (Steady Hands / Keeps Cool / Wire Wise /
  Stretcher-Bearer / ... ; Hard of Hearing / Game Leg / Short-Sighted /
  Green). Traits are visible on the card, apply small deterministic modifiers
  to mission verbs, and are never grown or trained.
- **What they carry**: a 4-slot kit drawn from the contract era/side catalog
  and the company locker. Carrying a scoped rifle makes them the sniper this
  contract; carrying a first-aid satchel or having the Stretcher-Bearer trait
  makes them the one who can revive; carrying wire cutters/demolition makes
  them the bomber. Roles are temporary jobs, not permanent classes.
- **A story written by deployments**: service record (contracts survived,
  hard contracts, downed count, scars with mission names), a `WOUNDED` state
  after being brought out downed, or a Roll of Honour entry if they did not
  come out.
- **A permanent end**: dead means removed along with their equipped limited
  kit; no XP/level loss text is needed because the loss is the person and the
  gear. Retirement is an honourable exit for a scarred veteran.

The company is the persistent character: ledger, locker, standing, Roll of
Honour, and the names currently on the section roll (max 3). The company
persists across eras; a merc hired in 1916 can be sent on a future-era
contract, wearing that era's uniform and carrying that era's kit, with the
same name, origin, traits, wounds and record.

### 2.2 Why extraction and permadeath matter

- **Extraction is the moment of decision**, not a formality: push one more
  optional objective for bonus pay/record, go back for a downed mate, or get
  the section out now. The payout is gated on extraction: objective
  completion without a living merc to hand over earns **£0**.
- **Permadeath creates the story**: the veteran with three hard contracts and
  a limp from Juniper can be lost on a routine stand-to. Gear assigned to
  them is lost; the replacement is a stranger from the next draft.
- **No regen / no resurrection** stays absolute in-mission and between
  contracts (wounded state, no free full heal).

### 2.3 What the player should feel

- **Before a contract (Command Post, 30-90 s)**: "I have three people; one
  has a game leg, one has the steadier hands and the only scoped rifle, one
  is wounded. This hard order pays 180 but I might lose the scoped rifle. Who
  do I send, and what do I give them?" Clear numbers (fee, optional bonus,
  risk, 70 max HP warning), no XP projections.
- **During the contract**: "That's the downed man - if I can get him up and
  reach relief, the Stretcher-Bearer's satchel makes him revivable, and the
  optional strongpoint orders are worth £30 more." Extraction = relief
  handover; downed mercs can be revived only by a qualified mate before bleed
  out; everyone else is real dead.
- **After a contract (Results, 20-40 s)**: "Eamon came home - scar from
  Juniper, wounded, fee + optional bonus banked. Viktor was killed at
  Juniper; his demolition satchel is gone, the company paid his gratuity,
  and his name is on the Roll of Honour. I need to draft a replacement before
  the next order." Emotional stakes first, ledger second, no XP bars.

---

## 3. Recommended system (concrete proposal)

### 3.1 Mercenary person

No `level`, `xp`, `rarity`, `class_type`, `specializations`,
`max_health` stat growth. Proposed record:

```json
{
  "uuid": "merc-3f9a2c14b8e17d02",
  "name": "Eamon Rourke",
  "nickname": "Paddy",
  "origin": {
    "era_id": "ww1",
    "origin_id": "dublin_stoker",
    "label": "Dublin Stoker",
    "background": "Stoked boilers on merchant ships; fearless in tight spaces and foul weather."
  },
  "traits": ["steady_hands", "stretcher_bearer"],
  "kit": {"primary": "smle_no1_mk3", "sidearm": "webley_mk6", "tools": "wire_cutters", "satchel": "first_aid_satchel"},
  "wounded": false,
  "record": {"contracts": 3, "hard_contracts": 2, "downed": 1, "scars": ["Over the Top (ww1_over_the_top): downed"]},
  "appearance_overrides": {}
}
```

- `origin` is a small snapshot so multi-era saves remain readable even if an
  era pack is not loaded; the identity catalog owns the source records.
- `traits`: exactly **2** at hire. One always from the positive pool; the
  second is randomly positive or flaw (`~50/50`, or company-standing-biased).
  Traits are immutable; scars are record only (no stat growth). This is the
  explicit guard against a hidden skill tree.
- **No numeric growth** on the person. The only state changes are `wounded`,
  scratches, service record, kit assignment, retirement/death.

**Trait catalog** (shared universal verbs, short clear effects; values are
deterministic multipliers, tuned in one data file):

| Id | Label | Kind | Effect (plain text) | Modifier |
|---|---|---|---|---|
| `steady_hands` | Steady Hands | positive | Bolt cycle and aim settle 0.9x | `aim_time 0.9`, `bolt_time 0.9` |
| `keen_eye` | Keen Eye | positive | Sight spread -15%, spotting range +20% | `spread 0.85`, `spot_range 1.2` |
| `wire_wise` | Wire Wise | positive | Wire/obstacles cut in 0.75x time even without cutters | `wire_time 0.75` |
| `stretcher_bearer` | Stretcher-Bearer | positive | May revive without a satchel; revive 25% faster | `revive_unlock`, `revive_time 0.75` |
| `keeps_cool` | Keeps Cool | positive | Suppression buildup 0.75x | `suppression 0.75` |
| `quick_step` | Quick Step | positive | Sprint speed +8%, stamina cost -10% | `sprint_speed 1.08`, `stamina_cost 0.9` |
| `scrounger` | Scrounger | positive | Extracted salvage chance +1 tier / +10% reserve ammo | `reserve_ammo 1.10` |
| `hard_of_hearing` | Hard of Hearing | flaw | Hearing/callout range 0.85x | `hearing 0.85` |
| `game_leg` | Game Leg | flaw | Sprint speed 0.9x | `sprint_speed 0.9` |
| `short_sighted` | Short-Sighted | flaw | Long-range spread +15% | `spread 1.15` (long range) |
| `green` | Green | flaw | First barrage/whistle reaction 0.15 s slower | `first_shock 1.15` |

Rules: trait effects are read by pure rules (Python core + GDScript parity
fixture); mission runtime consumes the resolved modifiers; traits never
change health or grant levels. If a trait has no mission hook in the first
slice, cut it from the slice table rather than shipping a dead chip.

### 3.2 Kit, locker, and kit-derived roles

Four slots replace class capacities:

| Slot | Standard issue (free, unlimited by side) | Limited locker stock (lost if carrier dies) |
|---|---|---|
| `primary` | `smle_no1_mk3` (British), `gewehr_98` (German) | scoped SMLE / scoped G98, `lewis_gun` / `mg08_15` |
| `sidearm` | `webley_mk6` (British), `luger_p08` (German), bayonet/club by side | (keep standard; optional pistol variants later) |
| `tools` | none (empty) | `wire_cutters`, `demolition_satchel`, `field_telephone`, `binoculars`, flare pistol |
| `satchel` | none (empty) | `first_aid_satchel`, `smoke_bomb` |

- Items are era/side data (`era_id`, allowed `sides`, `slot`, `verbs`, cost,
  stock class). The mission reads `merc.kit.primary` for the actual weapon;
  `tools`/`satchel` unlock verbs: `wire_cutters` wire cutting 0.55x (else
  generic 1.8x; `wire_wise` 0.75x), `demolition_satchel` dugout/block
  demolition, `field_telephone` report/handover speed, `binoculars`/scoped
  spotting, `smoke_bomb`, `first_aid_satchel` revive 1.0x (or
  `stretcher_bearer` revive 0.75x without satchel). `solo_action_multiplier`
  stays 1.0 for all: any slot can complete the mission with slower generic
  interactions (solo-viable invariant).
- **Roles are derived labels**, not stored classes: e.g. primary scoped ->
  `Sniper`; LMG -> `Machine Gunner`; `demolition_satchel`/`wire` ->
  `Bomber`; `field_telephone` -> `Signaller`; `first_aid_satchel` or
  `stretcher_bearer` -> `Stretcher-bearer`; default `Rifleman`. A person can
  show two labels (`Rifleman / Stretcher-bearer`) and change every contract.
- **Revive invariant**: keep the spirit of "Support only" by defining
  revive as **first-aid satchel or Stretcher-Bearer trait only**. Because
  any merc can be issued the satchel, no one is class-locked; in co-op the
  host checks the registered kit/trait flag. This requires updating
  `INVARIANTS.md` line 12 wording (decision 5).
- **Locker and assignment**: `company.locker` holds limited items with
  counts (prototype start: 1 aid satchel, 2 wire cutters, 1 demolition
  satchel, 1 field telephone, 1 binoculars, 1 smoke, 1 scoped rifle per
  side, 1 LMG per side). Assigning a limited item moves it locker -> merc;
  extracted mercs return their kit to the locker at settlement (so the Kit
  screen is a per-contract loadout, not permanent ownership); a killed merc's
  limited items are destroyed; standard items are implicit and replaced free.
- **Kit creation decisions**: which merc gets the only scoped rifle / aid
  satchel / demolition satchel this contract; whether to risk expensive kit
  on a green merc or a wounded veteran; whether to spend ledger funds to
  replace a lost item before the next order.

With no shop yet, the locker alone already creates scarcity choices. Add a
small quartermaster list (slice 2 or slice 1 if budget allows): scoped rifle
£45, LMG £90, first-aid satchel £25, demolition satchel £30, wire cutters
£15, binocs £15, smoke £10. Standard issue stays free.

### 3.3 Draft / recruitment

- **One draft cycle**: 3 candidates generated deterministically from
  `(company.seed, draft_cycle)` with unique names/uuids across active roster,
  memorial and veterans. Signing a candidate is free and removes them from
  the draft; the draft re-rolls only after the next contract settlement (or
  `advance_draft`). No unlimited `REFRESH`. If roster is full (3/3), the
  Draft action is disabled with "Section full - retire or wait".
- **Candidate card**: portrait (era/side uniform derived, not origin-locked),
  name + period nickname, origin + background line, 2 trait chips with plain
  text, `FIT`, and the standard-issue primary for the current side. No
  rarity, no class, no weapon stat bars, no signing fee line (it is free
  until an economy decision says otherwise).
- **Draft quality via company standing** (optional slice 2): `Unestablished`
  0-2 contracts -> 3 candidates, `Known` 3-7 -> 3 candidates with 1.3x
  positive second-trait odds, `Trusted` 8-14 -> 4 candidates, `Renowned`
  15+ -> 4 candidates and no flaws on the first candidate. Keep the numbers
  in one data table; standing is visible as a company chip not an XP bar.
- No `rarity`, no `RecruitProbability`, no level argument, no free reroll.

### 3.4 Contracts, risk, and settlement

- Contract terms are plain data shown **before** accepting: mission + side,
  risk tier, fee, optional objective bonus, and (new) a short `intel` line
  saying what makes a Hard contract hard. Recommended: delete
  `difficulty_hidden`/`reward_hidden` (or keep reveal-on-select only); a
  permadeath game should not make a player gamble 10-15 minutes on a `???`
  chip. Requires updating `INVARIANTS.md` line 27 (decision 6).
- **Fees**: standard fee **£120**, hard fee **x1.5 = £180**. Hard must be a
  real mission modifier in mission/contract data (e.g., `hard_modifiers`:
  no preliminary barrage / stronger garrison / rain / tighter time), not
  just an XP multiplier. Optional objective bonus **£30** (paid only if the
  merc also gets out). No player-level scaling, no specialization bonus, no
  defense-bonus column.
- **Settlement rule** (per deployed merc's company):
  - objectives complete AND merc extracts alive: `fee + optional_bonus` if
    optional done else `fee`;
  - objectives complete but merc killed (or never extracts): **£0 fee**; the
    contract was only half the bargain - bring your people home;
  - aborted/withdrawn: £0 fee, kit returned to locker, no wound change;
  - **killed**: also `-£15` death gratuity (clamped at ledger 0, no debt),
    limited kit lost, Roll of Honour entry.
- **Ledger** is a single non-negative integer plus append-only entries
  (`contract_fee`, `optional_bonus`, `death_gratuity`, `wound_treatment`,
  `gear_purchase`, `starter_grant`). Starting grant **£120** on a fresh
  company (covers roughly one scoped rifle + satchel or a buffer).
- **Contract offering generation**: keep 2-3 distinct options, seeded RNG,
  mission-id and side binding deterministic, `is_hard` probability 0.40
  (optional rename `risk_tier`), **remove** `reward_multiplier_for_level`
  and `player_level` argument. Offering refresh should not be unlimited free
  once economy exists: either one offering per settlement (`refresh_orders`
  after a contract) or a small fee; for the first slice one offering per
  contract cycle (deterministic seed from `company.seed + contracts_settled`)
  is enough and removes slot-machine behaviour.
- **Extraction record**: optional objective shown in mission and results;
  payout and record tie directly to `objectives_completed` and `extracted`.

### 3.5 Wounds, death, recovery, retirement, legacy

- **No in-mission regen** (unchanged), **no full heal between missions**
  (remove `GameState.start_mission` health reset). The only health model is:
  `FIT` = 100 max HP at deploy; `WOUNDED` = 70 max HP at deploy.
- **Wounded**: set when a merc is downed during the contract and still
  extracts. Clears when they next extract without being downed, or by
  spending **£15** on treatment at the Command Post (Aid Post action).
  Sending a wounded merc is a real choice (70 HP now vs bench + treating).
  Bleed-out/death still overrides everything.
- **Scars**: narrative record only (`"Over the Top: downed"`, `"Stand-to:
  last out"` etc.), shown on the person card and memorial; no stats.
- **Death**: permanent removal; `mission.gd`/settlement marks only the
  deployed merc dead (fixing the roster-wide loop); equipped limited kit
  destroyed; `-£15` gratuity; Roll of Honour entry `{name, origin,
  era_id, mission_id, contract_id, side, contracts_served, scars, kit_lost}`;
  Results leads with the person's outcome; roster hole prompts Draft.
- **Retirement** (Section action, no cost): removes a living merc from the
  active roster, returns their kit to the locker, records them under
  `Veterans` (name, origin, record, scars). Frees a roster slot without
  killing them; they are no longer playable. Use case: a wounded veteran you
  want to keep safe / make room for a recruit.
- **No resurrection, no paid revive, no heir/inherited stat mechanics**;
  legacy is the Roll of Honour, the ledger line, and the gear that survives.

### 3.6 Company progression (justifying any progression)

There is **no per-merc progression curve** and no player XP multiplier. The
only progression is the company itself:

| Layer | Mechanic | Why it is not a hidden level grind |
|---|---|---|
| Ledger | Contract fees, optional bonuses, gratuities, treatment, gear purchases | Flat currency, fully visible, each line tied to one contract/action; no exponential curve |
| Locker/armory | Limited items owned/lost; optional quartermaster list | Gear choices create per-contract decisions and risk; losing a merc costs real stock |
| Standing (optional) | Tier from completed contracts: Unestablished 0-2, Known 3-7, Trusted 8-14, Renowned 15+; improves draft trait odds/candidate count, later unlocks era/time contacts | Tied to count of completed contracts (journal-derived), small flat thresholds, no per-mission XP math, never inflates combat stats |
| Memorial/veterans/record | Names, scars, Roll of Honour, journal | Story/identity only |

This intentionally avoids "just renaming XP": there is no number per merc
that grows with hits/missions, no threshold on a merc that unlocks damage or
abilities, and no reward formula that scales with a meta level. Gear changes
power and is at risk; people change only by wounds/scars/death/retirement.
If players later want deeper long-term goals, add company contracts/contacts
or era access, not a merc level.

### 3.7 Tuning snapshot (all in one data file, deterministic)

| Constant | Value |
|---|---|
| Roster cap | 3 (1 deployed per player per contract) |
| Draft size / cycle | 3 candidates / one cycle per settlement; free sign |
| Traits per candidate | 2 (1 positive + 1 positive-or-flaw) |
| Standard / hard fee | £120 / £180 (`x1.5`) |
| Optional objective bonus | £30 (extracted only) |
| Death gratuity | £15 (clamp 0) |
| Wound treatment | £15 |
| Fit / wounded max HP | 100 / 70 |
| Starting ledger | £120 |
| Kit slots | primary, sidearm, tools, satchel |
| Revive | requires `first_aid_satchel` or `stretcher_bearer`; 25 HP cost / 50 heal (existing combat rules) |
| Trait modifier band | 0.75x - 1.25x deterministic multipliers |
| Hard contract chance | 40% (keep 2-3 offering, distinct missions/sides) |

---

## 4. Cohesion with multi-era + UI

### 4.1 How mercs persist across eras and places

- **Universal person fields** (company global, never era-suffixed): `uuid`,
  `name`, `nickname`, `origin` snapshot `{era_id, origin_id, label,
  background}`, `traits` (universal ids), `wounded`, `record`, `scars`,
  `appearance_overrides` keyed by `era_id` (optional cosmetic).
- **Era-scoped presentation/kit**: appearance (uniform palette, helmet, model
  variant, gear model) is derived by `(uuid, era_id, contract.side)` deterministically
  from the era profile's theme/catalog; it is **not** a permanent identity
  field and is not tied to origin nationality. Uniforms and weapons are
  issued by the contract side (`british_commonwealth` or `german_empire` in
  WW1); a German-born stoker serving a British contract wears 1916 khaki.
  This fixes the current origin-side palette coupling (`identity_rules.gd`
  `origin_side`, used in Boot/Lobby/Recruit previews).
- **Era kit catalogs**: each era pack owns its items (`era_id`, side, slot,
  verbs, standard/limited, cost, model/anim hooks). Switching a contract era
  filters the Kit screen to that pack's items; items with another `era_id`
  are returned to the locker/unassigned with a clear note ("1916 kit does not
  fit this era's order"). Traits map to era verbs because verbs are
  universal (`aim`, `spread`, `reload/bolt`, `suppression`, `wire`,
  `revive`, `spot`, `hearing`, `sprint/stamina`, `shout`).
- **Company ledger/locker** are global; locker items carry `era_id`, so the
  Kit screen shows only items valid for the active contract; era-scoped
  buckets (`eras.<era_id>`) keep completions/discovery/onboarding/contacts.
- **Temporal roster**: all 3 roster people and the Roll of Honour/veterans
  persist across every era; hiring for WW1 draws from the WW1 identity pool
  (names, period nicknames, origins, appearance options); later eras add
  their own pools and drafts can offer people from the active era or (later)
  a mixed company draft tagged with origin era. Both runtimes must obtain
  origin/name pools from the era identity catalog, never hardcoded tables.
- **Save schema v4 (`janus-company-v1` shape, proposed)**: implement the
  planned multi-era v4 now with the redesigned company fields, not the
  old `player_xp/player_level/specializations`:

```json
{
  "version": 4,
  "active_era_id": "ww1",
  "company": {
    "id": "...",
    "seed": 1916,
    "ledger": {"funds": 120, "entries": []},
    "locker": {"ww1": {"first_aid_satchel": 1, "wire_cutters": 2}},
    "roster": [],
    "memorial": [],
    "veterans": [],
    "standing": {"contracts_completed": 0},
    "journal": {"entries": []},
    "discovery": {"entries": []}
  },
  "eras": {"ww1": {"completions": {}, "discovery": {}, "unlocks": {}, "onboarding_seen": false}},
  "draft": {"cycle": 0, "candidates": []},
  "settings": {},
  "onboarding": {}
}
```

  The draft pool may be persisted (or regenerated deterministically from
  `company.seed + draft_cycle`; persisting candidates avoids surprises if the
  player quits mid-draft but is optional).
- **Profile integration**: `EraRegistry` already provides catalog paths,
  profiles and `resolve_contract`; extend profile `content.catalogs` with
  `kit` and `traits` (shared traits can live at a company-level path) and
  `identity`. Era profile `save` block lists `company_global_fields` updated
  (`ledger`, `locker`, `roster`, `memorial`, `veterans`, `journal`, ...).

### 4.2 UI simplification

**Tabs: 6 -> 3 + utilities.** Replace `DEPLOY / MERCENARIES / RECRUIT /
CONTRACTS / ARMORY / MULTIPLAYER` with:

1. **DEPLOY** - one board:
   - left: Operations map + 2-3 order cards (mission, side, risk chip,
     `£120 + £30 optional`, weather/place) - click selects and shows the
     order brief (no separate lock-in step; "Accept" is the deploy button);
   - right top: **Muster** - the 3 roster cards (portrait, name, origin,
     trait chips, `FIT` / `WOUNDED 70 HP`, record count) - pick who deploys;
   - right bottom: **Kit** - four slot rows (Primary, Sidearm, Tools,
     Satchel) populated from the contract's era/side catalog + locker; item
     tooltip states plain effect (`wire cut 0.55x`, `revive`, `24-rd pan`);
     derived role line (`Rifleman / Stretcher-bearer`); big `DEPLOY` button
     enabled when order + merc selected, with one line reminder
     `KIT LOST IF KILLED` when limited items are equipped.
   - On deploy: lock merc + kit snapshot, `GameState.start_mission(contract)`
     -> loading. No checklist panel, no `LOCK MERC ON DEPLOY` -> `LOCK
     CONTRACT ON CONTRACTS` -> Armory detour.
2. **SECTION** - roster (3 bays) + detail drawer: name, origin/background,
   2 trait chips with plain text, condition (`FIT` / `WOUNDED` + treatment
   button `TREAT £15`), kit summary, service record/scars, actions `RETIRE`
   and `DRAFT` (when slot open: 3 candidate bays with trait/background
   cards, `SIGN`; no REFRESH). Below: company header summary `LEDGER £n ·
   STANDING <tier> · <n> contracts`, View `ROLL OF HONOUR` (memorial +
   veterans). Era-driven appearance swatches are optional and secondary;
   look is derived from contract side/era, not origin.
3. **LAN** - existing lobby panel (mercenary card becomes portrait + name +
   action summary, no LV/role class).
   - Utilities unchanged: Settings, Profile, Field Manual; header chip
     becomes `LEDGER £n` + roster counter `SECTION 2/3` (drop LV/XP).

**Boot** operative summary: name + origin + traits/condition, no LV.
**Results** (see sample in 7.4): no XP/level/progression panels, no
specialization unlocks; one card per deployed person with status
`EXTRACTED` / `KILLED`, condition, scars, kit returned/lost; ledger block
with fee, optional bonus, gratuity, balance before -> after; Roll of Honour
line on death; next step `RETURN TO COMMAND` (and `DRAFT REPLACEMENT` when
roster empty/slot open). **Onboarding/Field Manual**: replace class/role,
recruit rarity, specialization and XP lines with `People have two traits`,
`Kit makes the job`, `Extraction pays`, `Wounded carries over`, `Dead stay
dead and their kit is lost`; recommended 8-9 steps stay, just reworded.
**Profile/diagnostics**: roster lines show origin/traits/condition/record;
remove player XP/level; diagnostics keeps local-only note.

**Text / copy changes**: remove `OPERATIVE`, `LV`, `XP`, `RARITY`, `SPECS`,
`CLASS`, `SIGNING FEE NONE`, `EARLY BUILD · LOOK PRESETS`, `MAKE ACTIVE`,
`ROSTER FULL`, `LOCK MERC ON DEPLOY`, `LOCK CONTRACT ON CONTRACTS`,
`CALLSIGNS` like `Nitro`/`Reaper`. Use `Section`, `Draft`, `Orders`, `Kit`,
`Roll of Honour`, `Wounded`, `Fit`, `Killed`, `Extracted`, `Relief`.

**Extraction stakes clarity**: order card shows fee + optional bonus;
muster card shows `WOUNDED · 70 MAX HP` in warning colour; Kit shows
`LIMITED · LOST IF KILLED` on borrowed special items; mission HUD relief
objective stays; Results leads with `BROUGHT HOME` / `KILLED` per person and
the exact ledger lines. No `???` chips.

---

## 5. Data / architecture impact

### 5.1 Schema & file mapping

| Current | Target | Notes |
|---|---|---|
| `core/roster.py` `Mercenary`, `PlayerRoster`, `RecruitProbability`, `CLASS_CAPACITY`, `ROLE_TO_CLASS`, `recruit_merc` | `core/company.py`: `Person`/`Mercenary`, `Roster`, `TraitDef`, `KitItem`, `roll_draft`, `hire_candidate`, `equip_item`/`return_kit`, `retire`, `settle` helpers (or split into `core/kit.py`, `core/ledger.py`) | Delete rarity, class capacities, level/xp fields. Keep deterministic RNG injection and uuid-seeded identity fallback. |
| `core/progression.py` (307 lines), `rules/progression_rules.gd` (274), `rewards_progression_cases.json` (713) | `core/settlement.py` + `rules/settlement_rules.gd` + `game/tests/parity/settlement_kit_cases.json` | Only contract fee/optional/gratuity/ledger, wound state, rank/trait lookups, kit validation, derived roles/revive; zero XP/level/specialization/player XP. ~80-120 lines core each. |
| `core/contracts.py`, `rules/contract_rules.gd`, `contract_data.gd` | Same files simplified | Remove `reward_multiplier_for_level`, player_level arg, hidden flags (or reveal-only), specialization/XP; add `fee`, `optional_bonus`, `risk_tier`/`hard`, `hard_modifiers` binding; offering seed deterministic per contract cycle. Keep 2-3 distinct options, side/mission binding, [DeploymentManager] lock-in or simplify to select+deploy. |
| `core/identity.py`, `rules/identity_rules.gd`, `data/ww1/identity_ww1.json` | Generic seeded generator in `core/identity.py` + GDScript loader; era pack `identity` catalog is the **single** source of names/nicknames/origins/sides/appearance options | Remove 3x duplicated tables and hardcoded `ORIGIN_IDS`/`GERMAN_ORIGINS`/`ORIGIN_ERAS`; add period nickname pool; origin no longer drives uniform palette; 1916 data stays in WW1 pack. |
| `data/ww1/roles_ww1.json` (362 lines) | Split: `weapon_actions` stays with era weapon/action rules (or `weapons.json`); role blocks replaced by `kit_items` catalog (slot/side/limited/verbs/role_label/cost) and `game/data/company_traits.json` shared trait table | Drop `class_type`, `class_capacity`, `role_classes`, `class_sides_primary`, unused role kit arrays or fold into item catalog. Update `ww1_validation.py` (remove `REQUIRED_ROLES` capacity/class/revive checks; validate kit items, slots, sides, trait ids). Keep `ww1_standards.json` roles listed as derived role labels if validator requires; update standards test accordingly. |
| `data/missions.json` / `missions_ww1.json` | Same 2 missions + optional objective index, add `hard_modifiers`/risk data and optional bonus metadata | Mission objective schema/`MissionManager` unchanged; optional objectives gain settlement effect. |
| `platform_services/save.py`, `app/save_service.gd` | Schema **v4** company shape (4.1) + deterministic v3 -> v4 migration | Migration from v3: preserve `uuid`, `name`, `origin` (string/era/label/background), `origin_era`, `background`; map old `class_type` to one starting trait (`vanguard->steady_hands`, `marksman->keen_eye`, `support->stretcher_bearer`, `specialist->wire_wise`) and keep one deterministic second trait from uuid; drop `level`, `xp`, `rarity`, `unlocked_specializations`, `player_xp`, `player_level`; put equipped standard-weapon ids back as implicit/free; seed `ledger` £120 and `locker` initial stock; preserve journal/settings/onboarding. Because WW1 is unreleased, this can be a one-time pre-release migration (documented); backups stay readable. |
| `app/game_state.gd` | Roster -> company state; `deployed_merc_uuid` + `deployed_kit`; draft cycle; ledger/locker; `_apply_permadeath` only deployed merc; remove full heal; settlement; `start_mission` doesn't reset HP; diagnostics fields | Fixes roster-wide credit bug and co-op settlement seam. |
| `ui/hub.gd` (2,614 lines), `ui/results.gd`, `ui/boot.gd`, `ui/lobby_panel.gd`, `ui/profile.gd`, `story_copy.gd`, `contextual_help.gd`, `onboarding_overlay.gd`, `ui_theme.gd` (`rarity_color`), `platform_bay.gd`, `mercenary_model_preview.gd`, `character_asset_library.gd`, `ww1_character_library.gd` | 3-tab shell, person cards, kit/locker screen, draft, Roll of Honour, ledger/standing, new results; appearance derived by era/side from catalog | Drop player level/XP, rarity chips, specialization UI, class glyphs/accents, weapon stat meters. `mission.gd`: weapon from `kit.primary`, revive from kit/trait, `_request_register_merc_rpc` sends `{merc_uuid, kit_ids, trait_ids, wounded}` validated against era content; `_apply_extract_result` carries per-peer outcomes; protocol bump. |
| `core/combat.py`, `rules/combat_rules.gd` | `check_revive_capability(person, kit)` -> kit item has `revive` or trait `stretcher_bearer` | Keep 25 cost/50 heal/bleed rules; no class check. |

### 5.2 Determinism, seeds, parity, host authority

- All generation/rolling pure and seeded: draft from
  `(company.seed, draft_cycle)`; contract options from explicit seed/counter;
  trait rolls from the same injected `random.Random` (GDScript
  `RandomNumberGenerator`) and frozen parity fixture cases; kit validation and
  settlement pure dict/catalog functions. Python core cannot import
  Godot/engine; catalogs are passed in as plain dicts from `content`.
- **Parity fixtures**: replace `rewards_progression_cases.json` (currently
  11 mission cases + 11 player progress + 3 add-player cases) with a smaller
  `settlement_kit_cases.json` covering: completed/extracted standard/hard
  with/without optional, killed with gratuity/locker loss/memorial,
  aborted/withdrawn zero, wounded set/clear/treat, draft determinism,
  kit slot/side/limited validation, role derivation and revive capability,
  trait modifier resolution, v3->v4 migration round-trip. Targets ~20-30
  cases, read by Python (`test_settlement.py`, `test_kit.py`,
  `test_company_draft.py`) and GDScript (`settlement_rules_test.gd`,
  `kit_rules_test.gd`, `company_rules_test.gd`).
- **Host authority**: host generates/resolves contract offering and mission
  outcome; at mission start host validates each peer's registered merc
  snapshot (`uuid`, kit item ids exist for contract era/side/slot, limited
  stock usage within session rules, trait ids exist, wounded bit) and
  derives revive/weapon/movement modifiers itself; host broadcasts
  authoritative per-peer outcome (`extracted`/`killed`, objectives,
  optional). Each client applies the authoritative outcome to its own named
  merc and settles its own local ledger (each participating company earns
  its own fee if its merc extracted; confirm this co-op payout policy in
  decision 10). No client-side outcome claims are trusted; local saves remain
  local; protocol bump (v3 -> v4) with deterministic round-trip tests.
- **Delete / simplify inventory**:
  - Delete: `core/progression.py` XP/specialization/player functions and
    `rules/progression_rules.gd` equivalents; `RecruitProbability` /
    `rarity_bonus` / `rare_chance`; `CLASS_CAPACITY`, `ROLE_TO_CLASS`,
    `ClassCapacity`; `SPECIALIZATION_REQUIREMENTS`, `SPECIALIZATION_EFFECTS`;
    player level/XP normalization; `reward_multiplier_for_level`; hidden
    contract flags; `rarity_color`; class accent glyph choice; 3x hardcoded
    identity tables; weapon stat meters on Recruit; `MercXpMeter`,
    `PlayerLevelChip`, `PlayerXpBar`, `ProgressionPanel`, spec labels.
  - Simplify: `roles_ww1.json` -> kit item catalog + weapon actions;
    `mercenary_data.gd` -> person fields; `GameState` recruit/contract/result
    methods; `results.gd`; `hub.gd` tabs/pages; `save_service.gd`.
  - Tests to delete/rewrite: `game/tests/unit/core/test_progression_xp.py`
    (60), `test_mission_rewards.py` (321), rarity/capacity parts of
    `test_roster_recruitment.py` (130), identity field tests
    (`test_identity.py` 232, `test_roster_identity.py` 140), parts of
    `test_contracts_missions.py` (327), `test_paper_loop.py` (163),
    `test_mercenary_persistence.py` (99); GDScript
    `tests/unit/progression_rules_test.gd` (214), `roster_rules_test.gd`
    (45), `mercenary_identity_test.gd` (209), `mercenary_ui_test.gd` (125),
    `ui_screens_revamp_test.gd` (772), `ui_polish_test.gd` (592),
    `game_state_test.gd` (352), `game_state_mission_test.gd` (239),
    `content_service_test.gd` (107), `ww1_ui_theme_test.gd` (294),
    `mission_revive_parity_test.gd` and any `class_type`/`rarity`/`LV`/
    `specialization` assertions in `save_service_test.gd`,
    `mercenary_visuals_test.gd`, `character_asset_library_test.gd`,
    `mercenary_model_preview_test.gd`, `loading_screen_test.gd`,
    `ui_audio_hooks_test.gd`, `onboarding_help_test.gd`,
    `profile_diagnostics_test.gd`. (These are today's line counts, not exact
    deletions; UI tests will shrink substantially because tabs/labels/bars
    being asserted disappear.) New tests: company/settlement/kit/trait
    deterministic rules (Python + GDScript parity), draft, locker/loss,
    wounded/treat/retire, v4 save + v3 migration, co-op per-peer result
    round-trip, 3-tab UI smoke/text budgets.
  - Docs to update (when approved): `docs/context/INVARIANTS.md` (lines 10,
    12, 27, 43), `STATE_OWNERSHIP.md`, `CURRENT_STATE.md`, `CHANGE_MAP.md`,
    `AGENTS.md` carryover wording ("roster/XP/contract patterns"),
    `docs/design/CORE_ROSTER.md`, `CORE_PROGRESSION.md` (replaced by a
    short `CORE_MERCENARIES.md` or rewritten), `CORE_CONTRACTS.md`,
    `SAVE_SYSTEM.md`, `MULTI_ERA_ARCHITECTURE.md` (§2 company/v4 schema,
    §3 example), `WW1_VERTICAL_SLICE.md` (roles framing, results/UX
    acceptance line "XP"), `NEXT_ERA_CARRYOVER.md`, `ww1_standards.json`
    roles/carryover if needed, `story_copy.gd`/onboarding copy.

### 5.3 Implementation slices

| Slice | Scope | Estimate | Gate / dependency |
|---|---|---|---|
| 0 | User decision sign-off on section 7 (incl. invariant edits, wound bit, economy) | 0.5 d | This spike |
| 1 | Pure rules + data + save: company person/traits/kit catalog/derived roles/locker/ledger/settlement/wounded/draft; Python core + GDScript rules parity; v4 save + v3 migration; tests & fixtures; docs for rules | 4-6 d | No UI/art dependency; can run now on branch before Gate 1 (pure Python/GDScript rules only, per build-order discipline) |
| 2 | Runtime + UI shell: `GameState` deployed-merc fix, draft cycle, ledger/locker, 3-tab `hub.gd` (Deploy orders+muster+kit, Section+draft+Roll of Honour, LAN), Boot/Results/Profile/Manual/onboarding copy, diagnostics; headless UI tests rewritten | 5-8 d | Coordinate with in-flight mission-flow/UI stream; **full UI rewrite after Gate 1 Look-Dev sign-off** per `WW1_VERTICAL_SLICE.md` gates-before-scale rule |
| 3 | Mission runtime hooks: weapon from kit, kit/trait verbs + revive check, trait modifiers, per-peer merc snapshot + protocol bump + host validation + per-peer settlement; ENet/lobby tests | 3-5 d | After Gate 1 / with trench runtime; coordinate with `trench_mission` stream |
| 4 | Balance/playtest: fee/kit/standing tuning, manual UI text-density and accessibility passes, update context docs | 1-2 d | With slice 2/3 |
| Total | | **13-21 engineer-days** | $0 external cost, no art/asset dependency |

**Vertical-slice readiness**: the first WW1 slice only needs slice 1 + the
Deploy/Section/Results UI + kit/revive/trait hooks in the trench runtime.
Traits with no mission hook can be excluded from the slice catalog (ship 6
positive + 3 flaws instead of 12). Quartermaster purchases, standing draft
bonuses, mixed-era drafts, deeper scars/medals and mixed company draft are
slice 2+ and do not block the 2-mission slice. The pure rules and save
migration can land before the trench runtime exists without touching the
legacy mission scene's presentation until the gates pass.

---

## 6. Alternatives & tradeoffs evaluated

| Option | What it keeps / changes | Rough cost | Verdict |
|---|---|---|---|
| **A. Recommended: People + kit roles + ledger + wounds** | No levels/classes/rarity/XP; traits, kit slots, locker/ledger, draft cycle, wounded bit, memorial/retire | 13-21 d total (core 4-6) | **Recommended** - matches user's tolerance, core fantasy, multi-era; removes most inherited baggage and test/UI drag |
| B. Lightweight veteran progression (no levels, but "veteran traits" unlocked at 3/6 contracts) | Adds a growth carrot tied to survival | +3-5 d + balance/testing; resurrects a hidden curve & multi-era balance questions | **Rejected default** - scars/record + company standing + gear give long-term meaning without a secret skill tree; can be added later as company-earned medals if playtests demand growth |
| C. Pure gear progression (no traits at all; traits only flavour text) | Simplest people model | Saves ~1-2 d vs A | **Rejected** - interchangeable people with no personality hooks; traits are cheap, era-agnostic, and create the "who do I send" decision |
| D. Pure permadeath with no wound state | Simplest extraction stakes; zero wound UI | Saves ~0.5-1 d | **Rejected for default** (kept as a toggle) - with 3 roster slots and free draft, a bench needs a reason to rotate; 1-bit wound (70 HP) + £15 treat gives bench decisions cheaply. If user wants max simplicity, drop `wounded` and keep permadeath only |
| E. Bigger roster/bench (6 roster, deploy 3) | More attachment/insurance/buffers | +3-5 d UI/rules/balance; solo still only controls 1 avatar unless AI squad added (large runtime risk) | **Rejected for slice** - co-op already gives up to 7 players; solo has no AI squad runtime; cap 3 (1 active + 2 bench) is right for now |
| F. Keep four classes as kit templates (loadout presets) | Familiar role labels; less UI churn | +2 d and still class-locks kit/revive unless editable | **Rejected** - kit-derived roles give the same labels without the lock, and multi-era packs won't share a 4-class vocabulary |
| G. Campaign/meta story progression per era | Long-term narrative goals | Weeks; conflicts with multi-era shared shell/save and slice scope | **Rejected for slice** - company ledger/standing/journal/Roll of Honour is the meta layer; era campaigns can layer on later |
| H. Keep levels/XP but rename/hide them | Loses nothing immediately | 0 d now, but user explicitly open to scrapping; compounds multi-era/balance debt | **Rejected** - a hidden level curve is still a level curve |
| I. Keep `hidden` contract risk but make it truly blind (irreversible) | Tension/gambling | Small | **Rejected** - gambling 10-15 min + permadeath on `???` is hostile; show risk/fee upfront and express uncertainty via `intel` text later if desired |

**Risks & mitigations**

- **UI test churn**: `ui_screens_revamp_test.gd`/`ui_polish_test.gd` assert
  XP/spec/rarity labels and 6 tabs; rewrite tests alongside slices, keep
  text-density budgets and accessibility/focus helpers.
- **Save migration**: v3 profiles exist in local dev; implement v4 once,
  deterministic conversion (class -> starting trait), keep backups, test
  valid/invalid/legacy shapes; since WW1 is unreleased, a documented
  pre-release reset remains acceptable fallback (`hard_reset_below_schema`
  could be bumped if user prefers a clean slate).
- **Co-op protocol**: per-peer merc snapshot + outcome is a protocol bump;
  test loopback round-trip and headless ENet smokes; host validates ids
  against era catalogs so clients can't spoof kit/traits.
- **Scope creep in traits/economy**: freeze slice to 6 positive + 3 flaw
  traits and 3-5 limited item types; no shop in slice 1 if budget tight
  (locker stock + fees alone work).
- **Loss of "power fantasy" growth**: monitor playtest; standing/draft
  quality + rare kit + records provide progression without XP.
- **Gate discipline**: do not rewrite UI before Gate 1 Look-Dev sign-off;
  pure rules/data/save can land separately.

---

## 7. Open questions / decisions for user (with recommended defaults)

| # | Decision | Recommended default | Impact if changed |
|---|---|---|---|
| 1 | Scrap merc levels/XP, specialization unlocks, player XP/level, rarity and fixed classes entirely? | **Yes - scrap all five.** No per-merc numeric growth; company ledger/standing/record only | If "keep some XP", option B adds veteran traits; larger code/test retention |
| 2 | Roster model: 3 named mercs, **1 deployed per player per contract**, 2 bench (only deployed merc credited/dies); or deploy all 3 in solo? | **1 deployed + bench 2** (matches 1 avatar per player runtime; fixes bench-passive-credit bug) | Deploying 3 in solo needs AI squad runtime or 3-player control; not slice-ready |
| 3 | Wounds: keep a light `WOUNDED` state (100 -> 70 max HP, clears on clean extraction or £15 treatment) or pure permadeath only? | **Include light wound bit** (bench rotation reason; low implementation cost) | Pure permadeath saves ~1 d and removes treatment UI; bench decisions weaker |
| 4 | Economy/gear in first slice: company ledger + locker stock + optional small quartermaster vs fees/ledger only? | **Ledger + locker + fixed starter stock + small quartermaster list** (5-7 items); if scope tight, defer quartermaster purchases to slice 2, keep ledger/locker/kit loss | Dropping funds entirely leaves kit risk as the only material stake |
| 5 | Revive rule: first-aid satchel **or** `Stretcher-Bearer` trait (any merc can be issued the satchel), replacing "Support only"? Also update `INVARIANTS.md` line 12 | **Yes**; keep 25 HP cost / 50 heal / bleed-out, no self-revive, solo death ends run | Keeping "Support class only" contradicts scrapping classes; keeping `signaller` as a fixed class is option F |
| 6 | Contract risk/reward visibility: show risk, fee and optional bonus upfront (delete hidden flags; update `INVARIANTS.md` line 27)? | **Yes - show upfront**; hard must be a real mission/hard modifier, not just pay | Keep hidden-until-selection as harmless legacy if user wants the invariant text untouched, but still make HARD real |
| 7 | Save migration: preserve v3 merc identities/rosters by mapping old class -> starting trait and dropping level/XP/rarity/specializations, seed ledger £120; or hard reset? | **Preserve identities with deterministic trait mapping**, implement new schema as v4 once | Clean hard reset is simpler and defensible pre-release, but loses named people |
| 8 | Draft cadence: 3 candidates, free sign, **one draft cycle per contract/advance** (no unlimited free refresh) vs keep unlimited refresh? | **One draft cycle** (deterministic seed); unlimited refresh removed | If unlimited refresh kept, class/rarity removal still solves the slot-machine problem partially, but free rerolls still trivialize traits |
| 9 | Death/legacy rules: `-£15` gratuity (clamp 0), limited kit lost, Roll of Honour entry; retirement allowed anytime (returns kit, moves to Veterans); no inherited stats/gear? | **As stated** | Could add "personal effect kept" or heirloom trait; not recommended for slice |
| 10 | Co-op company settlement: each player brings their own roster merc (host validates kit/traits snapshot, broadcasts per-peer outcome); each local company banks its own fee if its merc extracts? | **Yes - per-player local company settlement against host-authoritative mission result**; protocol bump | Alternative: co-op shares host company roster only (simpler, but kills guest ownership/local progress) |
| 11 | Company standing tiers (Unestablished/Known/Trusted/Renowned improving draft odds/count) in slice 1 or later? | **Later (slice 2)**; slice 1 just tracks `contracts_completed` in journal/ledger | Adding early is small (~0.5 d) if playtests want visible company progression |
| 12 | UI shell: collapse to 3 tabs (`DEPLOY` = orders+muster+kit, `SECTION` = roster/draft/Roll of Honour, `LAN`) + utilities? | **Yes**; merge draft into Section, drop separate Recruit/Contracts/Armory tabs | Keeping 6 tabs costs more UI tests/lock-in friction and contradicts simplification |

### 7.1 Sample mercenary cards (concrete)

```text
Eamon Rourke "Paddy" - Dublin Stoker [WW1]
  Stoked boilers on merchant ships; fearless in tight spaces and foul weather.
  Traits: Steady Hands (bolt/aim 0.9x) · Stretcher-Bearer (revive w/o satchel, 0.75x)
  Condition: FIT · 100 max HP
  Kit: SMLE No.1 MkIII | Webley Mk VI | Wire Cutters | First Aid Satchel
  Role (kit): Rifleman / Stretcher-bearer
  Record: 3 contracts (2 hard) · 1 downed · Scar: Over the Top: downed

Ada Ashby - Kent Hop Picker [WW1]
  Worked the Kentish harvests before the colours called; patient and used to long days.
  Traits: Keen Eye (spread 0.85, spot 1.2) · Hard of Hearing (hearing 0.85)
  Condition: FIT · 100 max HP
  Kit: (none assigned) · Role: Rifleman
  Record: 0 contracts

Viktor Falk "Fritz" - Silesian Foundryman [WW1]
  Cast steel in a Silesian works; knows machinery and does not flinch at noise.
  Traits: Keeps Cool (suppression 0.75) · Game Leg (sprint 0.9)
  Condition: WOUNDED · 70 max HP (TREAT £15)
  Kit: Scoped Gewehr 98 [limited] | Luger P08 | Wire Cutters | Smoke Bombs
  Role (kit): Sniper / Bomber
  Record: 4 contracts (2 hard) · 2 downed · Scar: Stand-to: downed
```

### 7.2 Sample contract cards

```text
OVER THE TOP                                  BRITISH COMMONWEALTH
Juniper Trench · dawn mist · 900 s limit
Risk: STANDARD             Fee: £120
Optional: Recover strongpoint orders (+£30 on extraction)
Intel: creeping barrage opens on zero hour; two wire gaps (one shell-cut,
       one intact). Relief handover at the strongpoint.
[Accept order ->]

STAND-TO                                      BRITISH COMMONWEALTH
Juniper Trench · overcast dawn · 840 s limit
Risk: HARD (stronger garrison, tighter relief)   Fee: £180
Optional: Report opposing assembly lanes (+£30 on extraction)
Intel: three counterattack waves from both saps; no preliminary barrage.
[Accept order ->]
```

### 7.3 Sample draft / section flow

```text
DRAFT - 3 CANDIDATES (one draft per contract; sign one free)
1) Ada Ashby - Kent Hop Picker      Keen Eye · Hard of Hearing      [SIGN]
2) Nolan Larkin - Welsh Collier     Wire Wise · Green               [SIGN]
3) Maren Falk - Bavarian Forester   Keeps Cool · Short-Sighted      [SIGN]
```

### 7.4 Sample Results / After-Action report

```text
AFTER-ACTION REPORT // JUNIPER TRENCH - SEPTEMBER 1916 // BRITISH COMMONWEALTH

RELIEF HANDOVER - SECTION BROUGHT HOME                     (warning: 1 wounded)

[portrait] Eamon Rourke "Paddy" - Dublin Stoker, WW1
           EXTRACTED · WOUNDED (70 max HP) · Scar: Over the Top: downed
           Steady Hands · Stretcher-Bearer
           3rd contract (2 hard) · Kit returned to locker

COMPANY LEDGER
  Contract fee (Over the Top, standard)        +£120
  Optional: recover strongpoint orders          +£30
  Ledger: £270 -> £420

NEXT: Return to Command Post. Treat Paddy's wound (£15) or rest him for
the next order. Section 2/3.
[RETURN TO COMMAND]
```

Death variant:

```text
KILLED BEFORE RELIEF - VIKTOR FALK ("FRITZ"), SILESIAN FOUNDRYMAN

COMPANY LEDGER
  Contract fee (Stand-to, hard)                 £0   (no survivor extracted)
  Death gratuity                               -£15
  Limited kit lost: Demolition Satchel
  Ledger: £420 -> £405

ROLL OF HONOUR
  Viktor Falk "Fritz" - Silesian Foundryman, WW1
  Killed at ww1_stand_to (british_commonwealth), 4 contracts served
  Scars: Stand-to: downed

Section 2/3. [DRAFT REPLACEMENT]  [RETURN TO COMMAND]
```

---

## 8. Honesty & verification

- **This is a design spike.** No production file under `game/src/`,
  `game/data/` or `game/tests/` was changed; the report does not claim the
  redesign is implemented. The current game still runs levels/classes/
  rarity/XP.
- **Prototype added:** `tools/spikes/mercenary_system_prototype.py`
  (stdlib only, not imported by `game/src`). It implements the proposed
  person/traits/kit-slots/locker/ledger/draft cycle/wounded/retire/memorial/
  era-appearance model and runs a deterministic scripted campaign.
- **Command run:** `python tools/spikes/mercenary_system_prototype.py`
  -> `self-check: PASS` (verified on Windows, Python 3.13).
- **Self-check coverage:** deterministic draft/person from same seed; no
  `level`/`xp`/`rarity`/`class_type`/`specializations` fields on `Person`;
  kit side/slot/limited/era validation + locker exhaustion; derived roles
  and revive from satchel/trait; trait multipliers; settlement fee gating
  (standard £120 + optional £30; hard £180), no-fee on non-extraction,
  withdrawn/aborted zero, death gratuity + limited-kit loss + memorial +
  roster removal, wounded set/clear/treatment, retirement returns kit,
  roster cap 3, draft advance changes pool, deterministic era appearance
  changes per era while person persists. Scripted campaign output: Eamon
  Rourke £150 then £180 (wound cleared), Viktor Falk killed -> £0 fee,
  £15 gratuity, Demolition Satchel lost, Roll of Honour entry, ledger 120 ->
  £435 across three contracts.
- **Not run:** full pytest/GDScript suites (no production code touched, per
  spike instruction). When this becomes an implementation PR, the normal
  `dev.py verify/test/coverage`, Godot tests, ENet smokes and docs updates
  apply; the prototype is not a substitute for those.
