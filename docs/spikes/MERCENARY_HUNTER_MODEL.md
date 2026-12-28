# Mercenary Hunter Model (Personal Mercenaries) Spike

**Status:** Design spike / recommendation only. Nothing in `game/src/`,
`game/data/`, `game/tests/` or `site/` is changed; the shipped code still runs
levels/classes/rarity/XP and the v3 save schema. The executable artifact is the
deterministic prototype
`tools/spikes/mercenary_hunter_model_prototype.py` (self-check passes; see
section 7).
**Branch:** `spike/mercenary-hunter-model` (based on `main` `dc996d9`), not
pushed, not merged.
**Date:** 2026-12-28
**Owns:** individual mercenary identity/ownership, personal gear/loadout,
acquisition/economy, recruitment, progression/attachment, death/legacy and
era/tech constraints. The parallel spike owns the full co-op role/class
replacement; this report only states how personal identity/kit feeds co-op.
**Supersedes for this scope:** `0481e6c:docs/spikes/MERCENARY_SYSTEM_CRITIQUE.md`
(the earlier critique's shared company locker + per-mission kit assembly is
explicitly replaced by personal ready-made mercenary bundles here; its no
levels/XP/classes/rarity and no-regen/permadeath direction is kept).
**Related:** `docs/context/INVARIANTS.md`, `docs/design/CORE_ROSTER.md`,
`CORE_PROGRESSION.md`, `CORE_CONTRACTS.md`, `NEXT_ERA_CARRYOVER.md`,
`MULTI_ERA_ARCHITECTURE.md`, `WW1_VERTICAL_SLICE.md`, `UNIFIED_ART_STYLE.md`,
`docs/spikes/WW1_CORE_GAMEPLAY.md`.

---

## 0. TL;DR recommendation

**Recruit people, not kits.** Each mercenary is a ready-made, self-contained
package: name, period nickname, origin/background, stable look, 1 positive
trait + 1 positive-or-flaw trait, a complete era-legal signature kit, and a
veteran record written by contracts (scars, medals, wear, bonded field
modifications). The player never builds, buys or shuffles weapons between
missions.

Keep: named people, roster cap 3, permadeath, no regeneration, deployment -> get
them out alive, host-authoritative co-op, deterministic seeded rules, local
saves, `$0` recurring cost, multi-era company.

Scrap: levels/XP, specializations, player XP/level, rarity, fixed classes,
class equipment capacities, the shared stash/locker/armory, per-mission kit
assembly, weapon/gear shopping, unlimited free recruit rerolls and hidden
contract reward multipliers.

Recommended model in one paragraph: fresh company = 1 founder mercenary + a
3-candidate draft. Candidates are complete people; signing is free; no refresh
until the next settled contract (optional paid specialist notice £25 once per
cycle). Each merc owns a **signature kit recipe** (primary family, sidearm
family, two gear families, up to 2 bonded mods, wear). The recipe stores **no
concrete weapon/item ids**; the contract's era+side kit manifest renders it as
period equipment (SMLE/Gewehr 98 on WW1 British/German orders; arbalest/longbow
in a future sword era). This is the structural end of "bring a gun to a sword
fight": there is no shared storage and no concrete item can cross an era
boundary. Trait effects and max-2 bonded field mods (earned from hard/optional
extractions) are the only mechanical changes on a living merc; everything else
(scars, medals, nicknames, wear, memorial) is identity/history. Death removes
the person and their personal kit/mods, pays a £15 gratuity (clamped at 0),
adds them to the Roll of Honour, and opens a roster slot for the next draft.
Retirement moves a living veteran to the Veterans roll (kit leaves with them;
no stash to return). Ledger tracks fees (£120 standard / £180 hard / +£30
optional on objective-complete + extraction), treatment (£15), gratuity and the
optional specialist notice; there is no equipment shop.

Scope estimate: **~14-22 engineer-days** total (pure rules/data/save 4-6;
runtime + 3-tab UI 5-8; mission/co-op hooks 3-5; tuning/QA 1-2), `$0` external
cost and no art dependency for the rules/UI slice. Clean fresh save schema v4;
no v3->v4 migration per playtest-stage instruction.

Requires explicit user decisions in section 6.

---

## 1. Diagnosis: why shared stash/kit assembly feels like generic loot/admin

### 1.1 What is actually in the tree today

| Piece | Current facts |
|---|---|
| Merc record | `game/src/core/roster.py` `Mercenary`: `class_type`, `rarity`, `level`, `xp`, `max_health`, `health`, `bleed_timer`, `state`, `equipment` list + 10 identity fields. `game/src/rules/mercenary_data.gd` mirrors it. |
| Classes/capacities | `CLASS_CAPACITY` = vanguard 4, marksman 3, support 2, specialist 3; `ROLE_TO_CLASS` maps WW1 roles onto old class ids; duplicated in `roster.py`, `progression.py`, `roles_ww1.json`, `ww1_validation.py`, `content_service.gd`. |
| Rarity/recruit | `RecruitProbability` rare 1/15, common 80%, uncommon remainder; level bonus dead at runtime (always recruited at level 1). `GameState.roll/refresh_recruit_candidates` (`game/src/app/game_state.gd` ~393-443) gives 3 random candidates with unlimited free `refresh_recruit_candidates` and free sign; candidates are in-memory only. |
| Levels/XP/specs | `core/progression.py` + `rules/progression_rules.gd` + 713-line parity fixture: XP curve `max(100, int(100*1.5^(level-1)))`; 120 merc XP / 60 player XP; specializations at L5/L10 only give +5%/+10% mission XP; player level raises contract reward multiplier +10%/level capped +50%. |
| Kit/armory | `Mercenary.equip` caps 4/3/2/3 and rejects duplicates; `hub.gd` `_equip_selected`/`_unequip_selected` only equips `get_weapon_for_class(class_type)`; `mission.gd` derives weapon from `class_type` (`_build_player_visual`, viewmodel setup), not `merc.equipment`; kit items in `roles_ww1.json` are mostly unused at runtime. |
| Roster/credit bugs | `GameState.start_mission` (`game_state.gd` 190-214) resets `health=merc.max_health` for every living roster merc; `complete_objective` / `can_extract` / `extract_all` credit or extract every living merc even though `mission.gd` only plays/damages the active merc (`mission.gd` ~11543-11552). Bench mercs passively earn XP and can never die. |
| Contracts | `core/contracts.py` + `rules/contract_rules.gd`: 2-3 options, hidden risk/reward, free refresh, `reward_multiplier_for_level`, hard = hidden +25% XP with no mission difference. |
| Identity | `core/identity.py`, `rules/identity_rules.gd`, `game/data/ww1/identity_ww1.json` triplicate 35 first names, 30 last names, 37 modern action-hero callsigns (`Nitro`, `Reaper`, `Viper`...), 16 origins, 6 skin tones, 6 palettes, 4 helmets, 9 gear labels, 4 class model variants; origin nationality hardcodes uniform side (German origins -> feldgrau/stahlhelm) even though contract side can be either side. |
| Roles data | `game/data/ww1/roles_ww1.json` has role blocks with `capacity`, `class_type`, `kit_by_side`, `primary_by_side`, `revive` (signaller only), `wire_cut_multiplier` (0.55/1.8), `solo_action_multiplier` (all 1.0) plus `weapon_actions` for 10 weapons. `kit`/`kit_by_side`/`wire_cut_multiplier` are not used by mission gameplay. |
| Weapons catalog | `game/data/weapons.json` has 10 WW1 weapons: SMLE, Gewehr 98, Webley Mk VI, Luger P08, Lewis Gun, MG08/15, Mills No.5, Stielhandgranate M1917, Pattern 1907 bayonet, trench club. No scoped variants yet. `ww1_validation.EQUIPMENT_IDS` already names `wire_cutters`, `demolition_satchel`, `smoke_bomb`, `field_telephone`, `first_aid_satchel`, `binoculars`, `flare_pistol`, `ammo_satchel`, `scrim`. |
| Save | `platform_services/save.py` schema v3 (`profile.era_pref="ww1"`, `roster`, `player_xp`, `player_level`); `save_service.gd` mirrors. Hard-resets v2. `MULTI_ERA_ARCHITECTURE.md` §2.2 plans v4 company shape with `player_xp`, `player_level`, `specializations`, `storage` - those fields need replacing by this model. |
| UI | `game/src/ui/hub.gd` has 6 tabs `["deploy","mercenaries","recruit","contracts","armory","multiplayer"]`; 3-step lock-in chain; LV/XP header; rarity/spec/class chips; recruit weapon stat meters; Results shows XP/level/spec transitions. |

### 1.2 Why shared storage + kit assembly feels like generic loot/admin

1. **It moves the emotional object from the person to the inventory.** Between
   contracts the player is a quartermaster moving items between a pool and
   loadout slots. Mercs become interchangeable mannequins that hold stat
   sticks; if one dies the first thought is "I need to re-equip the next one",
   not "I lost Eamon". That is the opposite of the requested Hunt-like
   attachment to a specific hunter.
2. **It creates a mandatory pre-mission chore.** The optimal loop is always
   "open Armory -> fill slots -> lock in -> deploy". With 10-15 minute missions
   and solo play, that admin overhead is pure friction, and it repeats every
   mission even when nothing changed. Shopping ("buy them all the time") adds a
   second chore and turns company funds into a gear treadmill.
3. **A shared pool dissolves ownership and era context.** An item in a common
   locker is only separated from another era/place by a string tag and UI
   filtering. Every extra consumer of the pool (draft, armory, mission start,
   co-op registration, results, save load) must re-check the tag; a missed check
   lets a gun enter a sword-era contract, and "unique/limited" stock encourages
   hoarding and stash exploits. There is no single structural owner enforcing
   the constraint.
4. **Kit assembly forces class-like quotas.** Once kits live in a shared pool
   and missions need specific capabilities (revive, wire, demolition, signal),
   the easy solution is to assign fixed classes/capacities to guarantee squad
   coverage. Classes then lock identity ("I am a Support"), contradict personal
   gear and multi-era kit vocabularies, and still do not create attachment.
5. **Cross-era tech bleed is inevitable with universal items.** A shared locker
   is naturally cross-era; the user explicitly does not want a WW1 rifle
   possible in a sword fight. Validation alone is whack-a-mole; the model must
   make the bad state unrepresentable.

### 1.3 Why Hunt: Showdown hunters feel investable (and what not to copy)

**Take:**
- **Complete pre-built packages.** A hunter arrives as a face, name, look,
  origin/backstory, quirks/traits and visible gear. You choose *who*, not a
  spreadsheet; you can understand a candidate in one glance.
- **Specific, permanent loss.** Dead hunters are gone with their gear and
  story; surviving hunters accumulate history and visual wear/scars. The
  loss is a person and their kit, not a generic stat line.
- **Readable personality in a couple of lines.** A couple of traits and a
  signature weapon tell you why this hunter is interesting and what they are
  good/bad at without a build tree.
- **Draft scarcity / commitment.** Limited candidates and no free infinite
  reroll make picking a person a decision rather than a slot machine.
- **Memorial/story framing.** The roster feels like a collection of stories;
  death produces a remembered event, not just an inventory decrement.

**Do not copy:**
- **Buy-menu weapon economy / grind / ammo micromanagement / inventory
  management.** The user explicitly dislikes build/buy-every-mission; Hunt's
  loadout store and consumable refills are the friction we are removing.
- **Hunter levels/trait unlocks/skill trees** (XP grind). Progression here is
  record/scars/wear plus at most a capped field modification; no hidden curve.
- **Paid legendary hunters, skins, real-money currency, premium currency or
  gacha.** Janus is `$0` recurring cost, local-only, CC0/PD assets; no
  monetization layer.
- **Its specific weapon/ammo balance or lethality model.** Janus has its own
  multi-era co-op combat, trench pocket and mission rules.
- **Slots/loadout editing every raid.** A Janus merc's signature kit is fixed
  to the person and rendered by the contract's era/side; optional field mods
  are earned, not assembled from a store.

### 1.4 Design tension in one sentence

The current system treats mercs as interchangeable class/rarity/level
containers for a shared item pool, so the player manages loot and builds kits;
the requested fantasy treats mercs as named individuals whose kit, history and
loss are inseparable from who they are - and whose era-appropriate kit is
issued by the contract's world, not carried across it.

---

## 2. Recommended cohesive model for playtest

Name: **Personal Mercenary (Hunter) Model**. In UI copy use `mercenary` /
`contractor` / `section` (no new vocabulary required unless desired).

### 2.1 Mercenary person record

A mercenary is a self-contained person, not a class or build:

| Field | Meaning |
|---|---|
| `uuid` | stable `merc-<16 hex>`, unique within company memorial/roster/veterans/draft |
| `name`, `nickname` | period name + grounded nickname (no modern callsigns); nickname from era identity pack |
| `origin` | snapshot `{era_id, origin_id, label, background}`; civilian past, not current side/nationality lock |
| `look` | stable personal appearance fields from era identity pack: `skin_tone`, `age`, `build`, `facial_hair` (+ optional `accessory`/`face_seed`); side/era uniform and helmet are derived at render |
| `traits` | exactly 2 immutable trait ids: first positive, second 55% positive / 45% flaw |
| `kit` | **signature kit recipe** (section 2.2): `pattern_id`, `primary_family`, `sidearm_family`, `gear_families[2]`, `mods` (0-2 bonded field mod ids), `wear` (missions carried, cosmetic notches) |
| `wounded` | bool; deploy max HP 70 vs 100; persists between contracts |
| `record` | counters (`contracts`, `hard_contracts`, `extracted`, `downed`, `optional_objectives`), `scars` list (mission/contract/era/side), `medals` (derived/persisted cosmetic citations), `last_contract_id`, `last_mission_id` |
| (no fields) | `class_type`, `rarity`, `level`, `xp`, `specializations`, `equipment` list, `max_health` growth |

- **No numeric growth, no levels/XP, no classes/roles stored on the person.**
  Roles emerge from the signature kit + traits and are owned by the parallel
  co-op role/class spike (this spike does not lock a role taxonomy).
- **Permanent state:** `scars` and `mods` are append-only; only `wounded`,
  `record` counters, `kit.wear`, and `kit.mods` (0-2) change during play.
- **Look is personal, uniform is issued.** A German-born merc serving a
  British contract wears 1916 khaki/Brodie; his face/build/scars persist. This
  fixes the current origin-nationality uniform coupling.
- **Background is one dry line**, visible on the dossier/draft card (tooltip or
  secondary line), not a paragraph wall.

### 2.2 Gear ownership: signature kit recipe + era manifests

**There is no shared stash, locker, armory, equipment list, shop or transfer.**
A merc's kit is part of the merc and cannot be moved to another merc or another
era.

The merc stores only a **recipe of abstract kit families**:

```json
"kit": {
  "pattern_id": "stretcher_bearer",
  "primary_family": "long_arm",
  "sidearm_family": "sidearm",
  "gear_families": ["medical_kit", "smoke"],
  "mods": ["field_dressing", "sighting"],
  "wear": 2
}
```

The **era kit pack** (per era profile, per side) binds each shared family to a
concrete item id in that era's catalog:

```
resolve_kit(merc.kit, contract.era_id, contract.side, era_kit_catalog)
  -> concrete item ids + labels for the mission, all with item.era_id == contract.era_id
```

- **13 shared kit families** form the cross-era interface: `long_arm`,
  `heavy_weapon`, `sidearm`, `melee_weapon`, `grenades`, `wire_tool`,
  `demolition_kit`, `signal_kit`, `medical_kit`, `optic`, `concealment`,
  `ammo_pouch`, `smoke`. Every era pack binds every family per side (or
  declares an explicit family fallback to another bound family); validators
  reject missing/unknown/cross-era items. Future eras add a kit catalog + item
  bindings, not new merc fields.
- **Six era-legal loadout patterns** define what a candidate comes with (WW1
  below); candidates roll distinct patterns in a draft. The player never edits
  the kit. A candidate's card shows the concrete items rendered for the current
  contract side/era (or active era default).
- **Side-pattern substitution:** on a British contract the merc's `long_arm` is
  an SMLE; on a German contract it is a Gewehr 98; in a future sword era the
  same `long_arm` is an arbalest/longbow. The personal identity of the kit is
  the pattern + bonded mods + wear + nickname, not a particular steel object.
  This keeps any merc deployable on any side/era while staying side/era
  coherent, and makes cross-era tech bleed impossible. (Alternative fixed
  concrete-per-era snapshots are evaluated in section 4.)
- **Upgrades/acquisition are bonded to the merc, not purchased or assembled.**
  A merc may hold at most 2 **bonded field modifications** (section 2.3),
  earned from hard or optional-objective extractions (or present on some
  drafted candidates); they alter the merc's kit effects in every era/rendering.
  No attachment screen, no inventory; if offered, pick one of two at Results.
- **Condition/familiarity:** `kit.wear` counts contracts carried; it drives
  cosmetic wear/notches and dossier flavor only, not stats. "Familiar weapon"
  is expressed by the fixed signature pattern + bonded mods, not a hidden
  proficiency bar.
- **Contract kit rules (optional hook, not needed for WW1 slice):** a contract
  may declare era-pack-defined `kit_rule` (e.g., trench raid disallows
  `heavy_weapon`); validation rejects or the era renders a default pattern.
  Default accepts all era-legal patterns. This covers any future "no heavy
  weapons on this job" nuance without a stash or loadout editor.

**How "bring a gun to a sword fight" is prevented structurally:**

1. Save/person state never stores a deployable concrete item id - only kit
   families and mod ids.
2. Deploy resolves families strictly through the contract era+side manifest;
   the mission runtime receives only resolved concrete items whose
   `item.era_id == contract.era_id`.
3. Host validation on co-op registration re-resolves each client's kit snapshot
   against the contract era catalog and rejects unknown families/sides/items or
   mod ids.
4. No shared stash exists, so there is no path to move a concrete item from one
   merc/era to another; there is no `equip_item(item_id)` API.
5. Era kit validators require all shared families bound per side and reject
   cross-era item bindings at content load (`python tools/dev.py verify`).
6. Draft patterns are generated from the active era pack only; a merc from
   another era still resolves through the contract's manifest (period
   equivalent), never carrying the original object.

### 2.3 Traits and bonded field modifications (progression/attachment)

No XP, levels, skill trees, or class unlocks. What actually changes gameplay
is small, visible and capped:

**Traits (2 at hire, immutable; table lives in shared `company_traits.json`):**

| Id | Label | Kind | Effect text | Modifiers |
|---|---|---|---|---|
| `steady_hands` | Steady Hands | positive | Bolt cycle and aim settle 0.9x | `bolt_time 0.9`, `aim_time 0.9` |
| `keen_eye` | Keen Eye | positive | Sight spread -15%, spotting range +20% | `spread 0.85`, `spot_range 1.2` |
| `wire_wise` | Wire Wise | positive | Wire/obstacle work 0.75x even without cutters | `wire_time 0.75` |
| `stretcher_bearer` | Stretcher-Bearer | positive | May revive without medical kit; revive 0.75x | `revive_time 0.75` + revive unlock |
| `keeps_cool` | Keeps Cool | positive | Suppression buildup 0.75x | `suppression 0.75` |
| `quick_step` | Quick Step | positive | Sprint speed +8%, stamina cost -10% | `sprint_speed 1.08`, `stamina_cost 0.9` |
| `trench_sense` | Trench Sense | positive | Barrage/ambush warnings 20% earlier | `warning_time 0.8` |
| `scrounger` | Scrounger | positive | Reserve ammo +10% | `reserve_ammo 1.1` |
| `hard_of_hearing` | Hard of Hearing | flaw | Hearing/callout range 0.85x | `hearing 0.85` |
| `game_leg` | Game Leg | flaw | Sprint speed 0.9x | `sprint_speed 0.9` |
| `short_sighted` | Short-Sighted | flaw | Long-range spread +15% | `spread_long 1.15` |
| `green` | Green | flaw | First shock reaction 0.15 s slower | `shock_delay 1.15` |
| `shaky_nerves` | Shaky Nerves | flaw | Suppression recovery 1.15x slower | `suppression_recovery 1.15` |

- Values are deterministic multipliers/additive modifiers resolved once by pure
  rules; GDScript consumes the same ids/modifiers via parity fixture. Trait
  effects must have a real mission hook or be cut from the slice table (no dead
  chips).
- Effect band is deliberately small (0.75x-1.2x); no health/level growth; a
  flaw makes a candidate a trade-off decision, not trash.

**Bonded field modifications (max 2 per merc, no duplicates; shared
`company_traits.json` / mod catalog):**

| Id | Label | Effect | Modifiers |
|---|---|---|---|
| `sighting` | Sighting | Primary spread 0.85, spotting range +15% | `spread 0.85`, `spot_range 1.15` |
| `wrapped_grip` | Wrapped Grip | Aim settle 0.9x | `aim_time 0.9` |
| `extra_pouches` | Extra Pouches | Reserve ammo +15% | `reserve_ammo 1.15` |
| `wire_gloves` | Wire Gloves | Wire work 0.8x | `wire_time 0.8` |
| `field_dressing` | Field Dressing | Revive speed 0.85x | `revive_time 0.85` |
| `light_trigger` | Light Trigger | Bolt cycle 0.92x | `bolt_time 0.92` |

- **Acquisition:** after a settled contract where the merc extracted alive,
  objectives were completed and the contract was hard or its optional
  objective was done, Results offers 2 deterministic unowned mods for that merc
  (pick one, or allow later); candidates also have a ~25% chance to arrive with
  one mod already fitted. No shop, no currency purchase of mods.
- **Cap:** max 2 slots. Once full, no offer appears. Mods are lost on death
  with the merc's kit. Because `mods` are shared effect ids, they apply in any
  era rendering (e.g., "Wrapped Grip" works on a rifle or a crossbow).
- **Why this is not a hidden level tree:** fixed max 2, visible plain-effect
  chips, no XP/threshold curve, no per-merc stat growth, no choice paralysis
  screen; it is gear history on a person, earned by surviving dangerous work.

**What is cosmetic/identity only:** origin/background, look, nickname, wear
notches, scars (each downed-and-extracted contract), medals (derived from
record: Baptism of Fire, Hard Contract Bar, Optional Objective Citation,
Brought Home, Five Contracts Clasp), Roll of Honour, Veterans roll, journal
entries. Scars do not double-penalize (wounded state already costs 30 max HP);
they are story and portrait/dossier detail.

**Progression summary:** the only long-term mechanical growth is capped field
mods on the specific merc who earned them; everything else is record/identity.
No levels, no XP bar, no skill tree, no class unlock, no player level/reward
multiplier.

### 2.4 Recruitment / draft

- **Fresh company:** 1 founder mercenary (deterministic from company seed;
  complete kit/traits/look) + a 3-candidate draft. Roster cap **3**; **1
  deployed per player per contract**, 2 bench (fixes bench-passive credit bug).
  Founder keeps first-session friction near zero while still offering a draft
  choice.
- **Draft of 3 candidates** generated deterministically for the company's
  active era from `(seed, draft_cycle, era_id, nonce)`: unique names/uuids
  across roster/memorial/veterans/draft, 3 distinct kit patterns, 1 positive
  trait + 1 positive-or-flaw, era look fields, optional starting mod. Each
  candidate is complete and era/side legal in all eras (families).
- **Signing is free.** Signing removes the candidate from the pool and adds them
  to the roster if a slot is open; roster full disables the action. The draft
  pool persists in the save (quitting/reloading cannot reroll).
- **One cycle per settled contract:** after every contract settlement (any
  outcome), `advance_draft` creates a fresh 3-candidate pool for the active era;
  signing consumes candidates; **no unlimited free refresh**. If roster is full,
  the pool waits or can be ignored.
- **Optional paid specialist notice:** once per cycle, if a roster slot is open
  and funds >= £25, `post notice` spends £25 and redraws the remaining draft
  pool (clears/replaces candidates; increments nonce). This gives players an
  agency valve when all 3 candidates are poor without reviving free slot-machine
  rerolls, and a small meaningful ledger sink. It is optional for slice 1 if
  budget is tight.
- **Candidate card (no rarity/class/stat bars/signing fee):** portrait/showroom
  (era-derived uniform/helmet, personal look), name + period nickname, origin +
  1-line background, 2 trait chips with plain effects (tooltip/drawer), signature
  kit line/pattern rendered for current side/era, mod chip if any, `FIT`, and
  the kit's signature label (e.g., "Trench Marksman"). No refresh button.
- **No rarity, no classes, no levels, no signing cost, no hidden properties.**
  All differentiating information is visible before signing.
- **Multi-era drafting (future):** draft draws names/origins/looks from the
  active era's identity pack; roster/memorial/veterans persist globally. A merc
  recruited in WW1 can later deploy in another era with era-rendered kit; new
  eras can also offer their own era-native candidates. Roster cap and draft
  rules are era-agnostic.

### 2.5 Ownership, outcomes, economy and ledger

**What a player does before a contract:** pick an order, pick one roster merc
(or in co-op each player picks their own), press Deploy. The dossier shows the
read-only signature kit rendered for the selected contract's era/side and
`FIT` / `WOUNDED 70 max HP`. No loadout screen, no shopping, no lock-in chain.

**Ownership rules:**
- Personal kit + bonded mods belong to the merc. They cannot be transferred,
  unequipped to a pool, sold, or shared. On extraction they stay with the merc
  (and `wear += 1`); on death they are destroyed; on retirement the merc leaves
  with their kit.
- No shared inventory/reserve items at all. Company ledger is the only shared
  asset; there is no gear shop.

**Contract terms (shown before accepting; no `???`):**
- `era_id`, `mission_id`, `player_side`, `label`, standard/hard risk and short
  intel line, base fee, optional objective label + bonus.
- Standard fee **£120**; hard fee **£180** (x1.5) and must be a real mission
  modifier (stronger garrison/tighter relief/no preliminary barrage) in mission
  data, not just pay; optional bonus **£30**.
- Offering remains 2-3 distinct options, deterministic host-generated; replace
  free unlimited refresh with one board per contract cycle or small refresh
  cadence (parallel contract ownership; not central to this spike). Remove
  `reward_multiplier_for_level` and hidden flags.

**Settlement (host-authoritative outcome per deployed merc):**

| Outcome | Fee | Wound/scar | Record/kit | Death/ledger |
|---|---|---|---|---|
| Objectives complete + merc extracted alive | base fee + optional bonus if optional done | if downed during mission: `wounded=true`, append scar; if extracted clean: `wounded=false` (clears prior wound too) | contracts+1, extracted+1, hard/optional counters, wear+1; field mod offer if hard or optional | no gratuity; personal kit stays |
| Objectives complete but merc killed / never extracted | £0 (bring your people home) | dead | see death row | death gratuity -£15 (clamped 0), personal kit/mods lost, Roll of Honour |
| Extracted alive, objectives incomplete | £0 | wound per downed/clean as above | record/wear still update (survived) | no gratuity |
| Alive but not extracted (mission failed/left) | £0 | unchanged | returns to roster | no memorial, no wound change |
| Aborted/withdrawn | £0 | unchanged | returns to roster, kit stays | no change |
| Killed (with or without objectives) | £0 | dead | contracts/hard/optional served counters update | -£15 gratuity clamped 0, personal kit/mods lost, Roll of Honour, roster slot opens, draft advances |

- **Ledger** is a single non-negative integer + append-only entries
  (`contract_extracted` with fee/optional/payout, `contract_killed` gratuity,
  `contract_not_extracted`, `wound_treatment`, `specialist_notice`,
  `field_mod`). No debt; gratuity = `min(15, funds)`.
- **Spends:** wound treatment £15 (clears `wounded` instantly at Command Post;
  alternative is a clean extraction); optional specialist notice £25 once per
  cycle; no equipment purchases. Starting funds **£120**. Starting capital is
  not required for deploy or free draft; funds are score/emergency buffer.
- **No shared loot competition:** there is no loot pool; each player's local
  company settles its own merc from the host-authoritative per-merc outcome.
  Every player who extracts alive after objectives complete earns their own
  company's fee; optional bonus likewise per extracted merc (duplicated payout
  is intentional to avoid zero-sum competition and keeps local saves
  independent).

**Wounds/no regen:**
- 100 max HP fit; 70 max HP wounded. No healing/regeneration in mission or on
  deploy; remove `start_mission` full heal. Downed-and-extracted sets wounded +
  scar; a later clean extraction clears wounded; £15 treatment clears
  immediately. In-mission bleed/revive rules stay as per combat rules (revive
  capability = medical_kit in kit OR `stretcher_bearer` trait; exact co-op
  revive design is parallel spike's call).

### 2.6 Death, legacy, retirement

- **Permadeath:** only the deployed merc can die; on death they are removed
  from roster, personal kit/mods gone, no resurrection, no paid revive, no
  heirloom/stat inheritance. Roster slot opens; next draft cycle (advanced at
  settlement) provides 3 free candidates.
- **Roll of Honour (`company.memorial`):** full snapshot `{uuid, name,
  nickname, origin, origin_era_id, look, traits, era_id, mission_id,
  contract_id, side, contracts_served, hard_contracts, scars, kit_lost,
  medals}`; displayed with portrait, epitaph line and lost kit. Journal entry
  and Results lead with the person's name/outcome; ledger lines after.
- **Veterans (`company.veterans`):** voluntary retirement of a living merc at
  Command Post; removes from roster, records name/origin/record/scars/traits/
  kit pattern/mods/medals. They keep their personal kit (it leaves with them;
  there is no stash/return). Frees a slot. Useful to protect a scarred veteran
  or make room; no stat/gear reward.
- **Scars/medals:** scars are mission-named (`Over the Top`, `Stand-to`,
  era/side); medals derived from record; `kit.wear` notches; all cosmetic on
  dossier/memorial/portrait. No mechanical scar penalty (wounded state is the
  immediate cost).
- **No legacy stash, no shared inheritance:** the company persists through
  ledger, remaining people, Roll of Honour/Veterans, journal, and future era
  unlocks. If playtest wants a small keepsake later, keep it strictly cosmetic
  in the memorial (not usable gear), not in slice 1.

### 2.7 Solo and co-op (integration boundary with the parallel role spike)

This spike does not design the full co-op role/class replacement; it supplies
the identity/ownership substrate it should build on:

- **Each player brings their own named mercenary** from their own local company
  save (roster cap 3, 1 deployed per contract per player). Solo is the same
  loop with one merc. This matches current runtime (one controlled avatar per
  player) and fixes guest settlement (currently only host roster settles;
  clients receive `last_result` only).
- **Why it encourages co-op without classes:** because every merc is a distinct
  pre-built package, the party naturally consists of different people with
  visible different signature kits/traits - not identical solos. Lobby/Deploy
  shows each player's merc card (name, origin, signature kit, traits,
  wounds/scars) so the squad can see who brings the medical kit, wire tool,
  demolition, signal kit, optic or heavy weapon. Capability complementarity is
  visible and chosen through *who you bring*, not enforced by class quotas or
  shared gear. The parallel spike can layer co-op role glue on these personal
  kits/traits (e.g., squad actions, revive/handover interactions, encounter
  designs that reward complementary verbs, squad card presentation); it must
  not reintroduce class locks/shared inventory.
- **Host authority for co-op:** at lock-in/start, host receives and validates
  each peer's deployed snapshot `{uuid, era_id, resolved kit item ids for
  contract era/side, trait ids, mod ids, wounded, look}` against the era kit and
  shared trait/mod catalogs; host derives weapon/stats/modifiers/revive itself.
  Host broadcasts authoritative per-peer outcome (`extracted`/`killed`/`downed`,
  objectives complete, optional complete, cause). Each client applies that
  outcome to its own named merc and settles its own ledger/memorial locally;
  no client outcome claim trusted. Protocol bump + round-trip/ENet smoke tests.
- **Solo viability:** every signature pattern has the primary weapon + kit for
  the mission; generic slower interactions keep the 2 missions solo-completable
  by any pattern (Gate 0 decision). Trait/kit modifiers are small; no merc is a
  hard requirement. No shared loot means no kill/steal competition.
- **Squad stakes:** each merc is personally at risk and individually named, but
  the objectives/extraction/optional are collective; losing a friend's veteran
  is a shared story visible in the lobby/memorial. No "solo in same lobby"
  feeling because players choose distinct people with distinct kit stories and
  the Results/Lobby show per-person outcomes, not anonymous avatars.

### 2.8 Era/tech constraints summary

- Merc identity + kit recipe are company-global and era-agnostic; origins/looks/
  names/nicknames come from the era identity pack at draft time.
- Concrete items, side bindings, kit patterns and item stats/allowed sides live
  in each era pack; `era_profiles.json` points to the era kit catalog.
- Contract `era_id` + `player_side` select the manifest used to resolve every
  deployed merc's kit. Concrete item ids never cross eras; mission runtime and
  host only ever see resolved era-legal items.
- No universal "temporal" weapons; no cross-era stash. Future era migration =
  add era profile + kit catalog binding all shared families (+ assets/tests);
  shared rules/UI/save need no era-specific branches.
- If a future era cannot field a family, it declares `family_fallbacks`
  (e.g., `heavy_weapon -> long_arm`) in its kit catalog; resolution follows the
  declared fallback and still yields an item from that era (never another era's
  item). Validator rejects cycles/missing bindings/cross-era items.

---

## 3. Concrete examples

### 3.1 Three sample mercenary cards (from prototype output)

Seed 1916 campaign; cards shown as the prototype prints them.

```text
Eamon Falk "Dusty" - Glasgow Dockworker [ww1]
  Hauled timber and cargo on the Clyde; tough in a brawl and calm under shellfire.
  Look: young, lean, stubble, deep skin
  Traits: Stretcher-Bearer (May revive without medical kit; revive 0.75x);
          Keeps Cool (Suppression buildup 0.75x)
  Condition: FIT 100 max HP
  Kit (ww1 / british_commonwealth): SMLE No.1 MkIII | Pattern 1907 Bayonet | Mills No.5 | Wire Cutters
  Kit (ww1 / german_empire):       Gewehr 98 | Trench Club | Stielhandgranate M1917 | Wire Cutters
  Bonded mods (2/2): Sighting, Field Dressing
  Record: 2 contracts (1 hard), 1 optional, 1 downed, wear 2
  Scars: Over the Top | Medals: Baptism of Fire, Hard Contract Bar,
         Optional Objective Citation, Brought Home
```

```text
Ingrid Pike "Smiler" - Scottish Highlander [ww1]  (card as hired; later killed on Stand-to, see 3.2)
  Raised in the glens; steady with a rifle and stubborn in the line.
  Look: weathered, broad, stubble, fair skin
  Traits: Keeps Cool (Suppression buildup 0.75x); Scrounger (Reserve ammo +10%)
  Condition: FIT 100 max HP
  Kit (ww1 / british_commonwealth): Lewis Gun | Webley Mk VI | Ammo Satchel | Wire Cutters
  Kit (ww1 / german_empire):       MG08/15 | Luger P08 | Ammo Satchel | Wire Cutters
  Bonded mods (0/2): none
  Record: 0 contracts (0 hard), 0 optional, 0 downed, wear 0
  Scars: none | Medals: none
```

```text
Ingrid Wolfe "Paddy" - Bavarian Forester [ww1]
  Tended alpine woods and hunted deer; quiet on his feet and deadly patient.
  Look: young, wiry, moustache, fair skin
  Traits: Wire Wise (Wire/obstacle work 0.75x even without cutters);
          Keen Eye (Sight spread -15%, spotting range +20%)
  Condition: FIT 100 max HP
  Kit (ww1 / british_commonwealth): SMLE No.1 MkIII | Webley Mk VI | Binoculars | Scrim Veil
  Kit (ww1 / german_empire):       Gewehr 98 | Luger P08 | Binoculars | Scrim Veil
  Bonded mods (0/2): none
  Record: 0 contracts (0 hard), 0 optional, 0 downed, wear 0
  Scars: none | Medals: none
```

Representative curve for a long-serving veteran (illustrative, not from seed
1916): origin Silesian Foundryman, traits Keeps Cool + Game Leg, Trench Bomber
kit, mods Wrapped Grip (aim 0.9x) + Light Trigger (bolt 0.92x), 4 contracts
(2 hard), 2 optional, 2 downed, scars `Over the Top` and `Stand-to`, medals
Hard Contract Bar + Optional Objective Citation + Brought Home, condition
WOUNDED 70 max HP (treat £15). If taken on the next contract and killed, all of
that - person, mods, signature kit, scar history - goes to the Roll of Honour.

**Cross-era issue of the same person (synthetic sword-era test data):**

```text
Eamon Falk "Dusty" - Glasgow Dockworker [ww1]
  Kit (sword_era / north_compact): Arbalest | Arming Sword | Firepot | Pry Hook
  Bonded mods (2/2): Sighting, Field Dressing
  Record unchanged: 2 contracts (1 hard), 1 optional, 1 downed
```

The same person, traits, mods and record; no WW1 item reaches the sword-era
contract. (Sword-era strings are spike test data only, not production content;
future era packs use their own profile + catalogs.)

### 3.2 Before/after contract and outcome cards

**Muster / order preview before deploy (selected order: Stand-to, hard,
German side):**

```text
ORDER: STAND-TO // GERMAN EMPIRE // HARD
  Juniper Trench, Somme/Ancre sector, September 1916
  Fee: £180   Optional: Report opposing assembly lanes (+£30 on extraction)
  Intel: Three counterattack waves from both saps; no preliminary barrage.
  Personal kit preview (German issue): Gewehr 98 | Luger P08 | Field Telephone | Smoke Bombs

MUSTER:
  [portrait] Eamon Falk "Dusty" - Glasgow Dockworker [ww1]
             WOUNDED 70 max HP (treat £15) | Stretcher-Bearer, Keeps Cool
             Mods: Sighting, Field Dressing
             Record: 2 contracts (1 hard), 1 optional, 1 downed, wear 2
             Kit preview: Gewehr 98 | Luger P08 | Field Telephone | Smoke Bombs
  [portrait] Ingrid Pike "Smiler" - Scottish Highlander [ww1]
             FIT 100 max HP | Keeps Cool, Scrounger | Mods: none
             Kit preview: MG08/15 | Luger P08 | Ammo Satchel | Wire Cutters
```

**After-action — extraction (first campaign contract, British Over the Top):**

```text
AFTER-ACTION: OVER THE TOP [ww1 / british_commonwealth]
  Eamon Falk "Dusty" - Glasgow Dockworker - EXTRACTED
  Condition: WOUNDED 70 max HP (treat £15 or clean extraction)
  Scar added: Over the Top
  Personal kit: returned with Eamon (SMLE | Bayonet | Mills | Wire Cutters)
  Field mod offer: Wire Gloves / Field Dressing  [choose one if wanted]
  Company ledger: £120 -> £270 (fee +£120, optional +£30, payout +£150)
  Next: 3-candidate draft ready. Section 2/3. [RETURN TO COMMAND]
```

**After-action — death (Stand-to, hard, British; Ingrid Pike):**

```text
AFTER-ACTION: STAND-TO [ww1 / british_commonwealth] // HARD
  Ingrid Pike "Smiler" - Scottish Highlander - KILLED
  Lost personal kit: Lewis Gun, Webley Mk VI, Ammo Satchel, Wire Cutters
  Company ledger: £435 -> £420 (fee +£0, gratuity -£15)
  ROLL OF HONOUR: Ingrid Pike "Smiler" - Scottish Highlander [ww1]
                  killed at Stand-to, 1 contract served, 0 scars
  Next: 3-candidate draft ready. Section 2/3. [DRAFT REPLACEMENT] [RETURN]
```

**Campaign ledger trace from prototype (seed 1916):**

| Event | Amount | Balance |
|---|---:|---:|
| Start | +£120 | £120 |
| Over the Top (standard, optional done, downed) | +£150 (120+30) | £270 |
| Treat wound | -£15 | £255 |
| Stand-to (hard, German side, clean extraction) | +£180 | £435 |
| Field mod (earned, no cost) | £0 | £435 |
| Stand-to (hard; Ingrid Pike killed) | -£15 gratuity | £420 |
| Specialist notice (optional draft redraw, once/cycle) | -£25 | £395 |

Roster 2/3, memorial 1, veterans 0, draft 3; next free sign available.

### 3.3 Era-legal WW1 loadout patterns

Shared family bindings by side (all items already exist in
`game/data/weapons.json` or `ww1_validation.EQUIPMENT_IDS`; no new weapon stats
required for slice 1):

| Pattern (label) | British Commonwealth issue | German Empire issue |
|---|---|---|
| Line Rifleman | SMLE No.1 MkIII · Pattern 1907 Bayonet · Mills No.5 · Wire Cutters | Gewehr 98 · Trench Club · Stielhandgranate M1917 · Wire Cutters |
| Trench Marksman | SMLE · Webley Mk VI · Binoculars · Scrim Veil | Gewehr 98 · Luger P08 · Binoculars · Scrim Veil |
| Trench Bomber | SMLE · Pattern 1907 Bayonet · Wire Cutters · Demolition Satchel | Gewehr 98 · Trench Club · Wire Cutters · Demolition Satchel |
| Signaller | SMLE · Webley Mk VI · Field Telephone · Smoke Bombs | Gewehr 98 · Luger P08 · Field Telephone · Smoke Bombs |
| Stretcher-Bearer | SMLE · Webley Mk VI · First Aid Satchel · Smoke Bombs | Gewehr 98 · Luger P08 · First Aid Satchel · Smoke Bombs |
| Machine Gunner | Lewis Gun · Webley Mk VI · Ammo Satchel · Wire Cutters | MG08/15 · Luger P08 · Ammo Satchel · Wire Cutters |

Family -> concrete mapping used above: `long_arm` -> SMLE/G98,
`heavy_weapon` -> Lewis/MG08/15, `sidearm` -> Webley/Luger, `melee_weapon` ->
bayonet/trench club, `grenades` -> Mills/Stielhandgranate, `wire_tool` ->
wire cutters, `demolition_kit` -> demolition satchel, `signal_kit` -> field
telephone, `medical_kit` -> first aid satchel, `optic` -> binoculars,
`concealment` -> scrim, `ammo_pouch` -> ammo satchel, `smoke` -> smoke bombs.

Notes:
- No scoped rifle item exists in `weapons.json` yet. Slice 1 uses the
  Trench Marksman pattern (service rifle + binoculars + scrim) with optional
  `Sighting` bonded mod for scope-like handling; adding scoped SMLE/G98
  variants later is an era-pack data/asset addition, not a save change.
- Some kit verbs (demolition, signal, concealment, smoke) need mission
  hooks with the trench runtime; slice-1 rules/data can land first; traits/mods
  without a live hook should be cut from the first shipped slice rather than
  shown as dead chips. Primary weapon, medical/revive, wire, optic are the
  minimum useful hooks.
- Candidate kits are complete at hire; no empty slots, no "buy the rest".

**Future era extension (synthetic sword era in prototype):** a new era profile
+ kit catalog binds all 13 shared families per side, e.g. `long_arm` ->
`arbalest` / `longbow`, `heavy_weapon` -> `heavy_arbalest` / `warbow`,
`sidearm` -> `rondel_dagger` / `hand_axe`, `melee_weapon` -> `arming_sword` /
`falchion`, `grenades` -> `firepot` / `throwing_axes`, `wire_tool` -> `pry_hook`
/ `grapple_hook`, `demolition_kit` -> `ram_kit` / `sapper_pick`, `signal_kit` ->
`signal_horn` / `semaphore_flags`, `medical_kit` -> `bandage_roll` /
`herb_pouch`, `optic` -> `spyglass` / `far_eye`, `concealment` -> `hooded_cloak`
/ `mud_camo`, `ammo_pouch` -> `quiver` / `bolt_case`, `smoke` -> `smoke_pot` /
`dust_pouch`. The prototype resolves the WW1-born Eamon to
`Arbalest | Arming Sword | Firepot | Pry Hook` on a `north_compact` contract and
asserts no WW1 item id appears.

### 3.4 Economy numbers (one tuning table; no gear shop)

| Constant | Value |
|---|---:|
| Roster cap / deployed per player | 3 / 1 |
| Fresh company | 1 founder + 3-candidate draft; starting ledger £120 |
| Draft | 3 distinct-pattern candidates, free sign, no free refresh; new pool per settled contract |
| Specialist notice | £25, once per draft cycle, only when a roster slot is open |
| Standard fee / hard fee | £120 / £180 (x1.5, real hard mission modifiers) |
| Optional objective bonus | £30 (paid only on objective-complete extraction) |
| Death gratuity | £15 (clamped at ledger 0) |
| Wound treatment | £15 (or clean extraction clears) |
| Fit / wounded max HP | 100 / 70 |
| Starting bonded mod chance | 25% for 1 mod on a draft candidate (deterministic) |
| Field mod offer | 1 of 2 deterministic unowned mods after hard or optional extraction; max 2 total |
| Extraction fee rule | objectives complete + merc extracted alive; otherwise £0 |
| No purchases | no weapon/gear/attachment shop, no ammo/kit stock, no paid revive/reroll currency |

Grind avoidance check: one standard contract with optional pays £150 = 6 wound
treatments or 6 specialist notices; a hard contract pays £180 = 12 treatments;
no item cost scales with power; no resource stockpile required to deploy;
funds only matter as score/emergency buffer. If playtest finds funds pile up
with nothing to spend on after the first few contracts, add company standing /
era contacts / cosmetic memorial book rather than a gear shop.

---

## 4. Alternatives and tradeoffs

| Decision | Recommended | Alternatives evaluated | Why recommended / why rejected |
|---|---|---|---|
| Gear ownership | **Personal package only** (no stash, no shop, no transfers) | Shared locker/kit assembly (previous critique); hybrid personal signature + shared consumables; per-mission loadout presets | Personal bundle kills admin chore, maximizes attachment, makes cross-era bleed unrepresentable; shared locker defeated by user feedback and validation complexity; hybrid reintroduces inventory/stash decisions and stock hoarding; presets reintroduce loadout assembly. |
| Kit model | **Fixed signature loadout recipe per merc** (6 era patterns) | Editable loadout at hire; per-mission swap/attachment menu; open class-kit lists | Fixed pattern = readable people and zero pre-mission chore; editable/swap menus are the annoyance user called out. Draft choice + traits + field mods supply variety. |
| Cross-era gear | **Family recipe rendered by contract era+side manifest** | Universal "temporal" items usable in any era; per-era concrete snapshots (merc owns SMLE + crossbow separately); merc bound to home era | Universal items directly allow guns in sword fights (rejected). Per-era snapshots also prevent bleed but add lazy-generation/save state and "why do I own a crossbow?" questions; recipe is simpler and keeps the same person/signature across eras. Home-era lock fragments co-op company fantasy. Both non-universal options are safe; recipe recommended. |
| Side handling | **Side-pattern substitution** (same family maps to British/German gear; uniform derived from contract side) | Merc permanently tied to origin side; personal concrete kit stays regardless of contract side | Origin-side lock contradicts multi-era out-of-time company and half the contracts; concrete kit staying across sides breaks side-coherent uniforms/weapons and shared map side data. |
| Progression | **Traits (fixed) + max-2 bonded field mods + record/scars/medals** | Keep levels/XP/specializations (rejected); veteran trait unlocks at 3/6 contracts (hidden curve, rejected); pure cosmetic only (viable locked alternative if user wants zero mechanical growth; saves ~1d); full attachment system (too much UI) | Capped visible mods reward protecting a veteran without XP grind or level tree; traits give immediate personality; scars/medals are story. Pure cosmetic is a safe fallback toggle. |
| Wounds | **Light `wounded` bit 70 HP, clears on clean extraction or £15 treatment** | Pure permadeath only (saves ~1d, weakened bench decisions); full injury system (slows gameplay, over-scoped) | Cheap bench-rotation reason and consequence between contracts; keeps no-regen spirit; no double penalty from scars. |
| Death/legacy | **Permadeath; lift kit/mods to memorial; gratuity; no heirloom; optional retirement to Veterans** | No retirement (harder with 3 cap); inheritance/heirloom traits/gear (contradicts personal ownership/attachment; rejected); paid revive (contradicts permadeath/$0; rejected) | Retirement protects a scarred veteran or frees a slot without resurrection; no stash/gear return avoids hoarding loop. |
| Draft/economy | **1 founder + 3-candidate draft per settled contract, free sign, optional £25 notice once/cycle** | Unlimited free refresh (slot machine, rejected); paid recruit fees/gacha rarity (rejected); empty roster start (more friction); 3 free starters (skips draft choice) | Free sign avoids pay-to-play people; no free refresh makes traits/kits a decision; notice is a bounded agency valve and ledger sink. |
| Starting roster | **1 founder + draft pool of 3** | Empty roster + draft (one extra forced click); 3 starters (no initial draft choice) | Immediate play + one meaningful first choice; founder can be kept or sidelined; roster edge cases avoided. |
| Co-op settlement | **Per-player local company settles own merc from host-authoritative per-outcome map; each earns own fee when extracted** | Host roster shared by all (kills guest ownership); one shared fee pool/loot competition (zero-sum conflict) | Matches local-save invariant and personal ownership; no competition; host still authoritative on mission facts. |
| Money/ledger | **Score/stake with treatment + optional notice; no shop** | Currency shop for gear/mods (recreates disliked buy loop); no money at all (loses gratuity/treatment/notice choices) | Keeps economy light and story-driven. |
| Monetization | **None; `$0` recurring cost, local-only, CC0/PD assets, no paid skins/currency/gacha** | Hunt-style premium skins/legendary hunters/real-money currency (rejected) | Binding `$0` invariant; also avoids gacha feel the user dislikes. |
| Solo vs co-op | **Same personal bundle loop; each player brings own merc; distinct people make squad visibly varied; parallel spike layers co-op roles on personal kits** | Shared stash/class quotas (old direction, rejected); solo-only (ignores co-op feedback); forced class composition (reintroduces classes) | Keeps solo fully viable and makes co-op about distinct people + complementary kit/traits, not loot sharing or class lock. |

**Risks and mitigations:**

- **Perceived loss of loadout agency:** some players enjoy tweaking kits.
  Mitigate with 6 distinct patterns, 8 positive/5 flaw traits, capped field mod
  choices, free draft choice; if playtest demands more, add optional field-mod
  selection or era-pack patterns (not a shared inventory).
- **Side substitution confusion:** "my SMLE becomes a Gewehr 98 on a German
  order" needs explicit UI copy ("Signature kit renders per order side/era")
  and dossier showing both side issues; alternative fixed-side is available via
  decision 1.
- **UI test churn:** current UI tests assert 6 tabs, XP/spec/rarity/class
  labels; rewrite them with the 3-tab shell/dossier/draft; keep text-density,
  focus, accessibility, reduced-motion tests.
- **Co-op protocol/validation:** per-peer snapshot + per-peer outcome is a
  protocol bump; host re-resolves kit from families/traits/mod ids; add
  deterministic round-trip and ENet lobe/mission smoke tests; no client claim
  trusted.
- **Trait/mod balance across eras:** keep modifier band small and frozen; all
  effects pure parity fixtures Python/GDScript; cut dead traits from slice.
- **Visual identity vs asset reality:** current WW1 characters are static
  showroom previews with limited variants; use deterministic look fields
  (skin/age/build/facial hair), side-derived uniform/helmet, kit attachments
  and scar/wear overlays; authored face/outfit variation is content work later,
  not a prerequisite for rules. Do not claim unique 3D faces in slice 1.
- **Death harshness:** 3 roster/1 deployed + free draft + founder + 2 bench +
  domestic specialist notice + capped mods soften loss; monitor playtest.
- **Money with no shop can pile up:** intentional for playtest score/buffer;
  revisit standing/contacts later; do not add gear shop reactively.
- **Scope creep:** freeze slice to 6 patterns, 8 positive + 5 flaw traits, 6
  mods, 3-item draft, 2 missions; no inventory/loadout editor/legacy migration.

---

## 5. Data and architecture impact (clean playtest save, no migration)

### 5.1 New clean save schema (v4, fresh playtest profiles)

Per instruction, **no v3->v4 migration**. Bump save schema to **v4**; older
saves (v3 and below) are treated as legacy and hard-reset to a fresh v4 profile
(clear save/journal/backups as the existing v2->v3 policy does). After v4,
adding eras never wipes the company; this is a one-time pre-playtest boundary.

Proposed `janus-company-v1` shape (update `MULTI_ERA_ARCHITECTURE.md` §2.2 -
remove `player_xp`, `player_level`, `specializations`, `storage`/`locker`):

```json
{
  "version": 4,
  "schema": "janus-company-v1",
  "active_era_id": "ww1",
  "company": {
    "id": "<uuid>",
    "seed": 1916,
    "ledger": {"funds": 120, "entries": []},
    "roster": [
      {
        "uuid": "merc-...",
        "name": "Eamon Falk",
        "nickname": "Dusty",
        "origin": {
          "era_id": "ww1",
          "origin_id": "glasgow_dockworker",
          "label": "Glasgow Dockworker",
          "background": "Hauled timber and cargo on the Clyde; tough in a brawl and calm under shellfire."
        },
        "look": {"skin_tone": "deep", "age": "young", "build": "lean", "facial_hair": "stubble"},
        "traits": ["stretcher_bearer", "keeps_cool"],
        "kit": {
          "pattern_id": "stretcher_bearer",
          "primary_family": "long_arm",
          "sidearm_family": "sidearm",
          "gear_families": ["medical_kit", "smoke"],
          "mods": ["sighting", "field_dressing"],
          "wear": 2
        },
        "wounded": false,
        "record": {
          "contracts": 2,
          "hard_contracts": 1,
          "extracted": 2,
          "downed": 1,
          "optional_objectives": 1,
          "scars": [
            {"mission_id": "ww1_over_the_top", "contract_id": "ww1_over_the_top", "label": "Over the Top", "era_id": "ww1", "side": "british_commonwealth"}
          ],
          "medals": ["baptism_of_fire", "hard_contract_bar", "optional_objective_citation", "brought_home"],
          "last_contract_id": "ww1_stand_to",
          "last_mission_id": "ww1_stand_to"
        }
      }
    ],
    "memorial": [],
    "veterans": [],
    "draft": {
      "cycle": 2,
      "nonce": 0,
      "era_id": "ww1",
      "notice_used": false,
      "candidates": []
    },
    "standing": {"contracts_settled": 2},
    "journal": {"entries": []},
    "discovery": {"entries": []}
  },
  "eras": {
    "ww1": {
      "completions": {},
      "discovery": {},
      "unlocks": {},
      "onboarding_seen": false,
      "contracts_completed": 0
    }
  },
  "settings": {},
  "onboarding": {}
}
```

Notes:
- Only living mercs are in `roster`; `memorial` and `veterans` are separate
  records (no `state=dead` entries in roster). No `equipment` list, no concrete
  weapon/item ids, no `class_type/rarity/level/xp/specializations/player_xp/
  player_level`, no `storage`/`locker`.
- Draft candidates persist as full merc records (same shape, `record` empty)
  plus draft metadata; quitting/reloading cannot reroll. On settlement,
  `cycle += 1`, `nonce = 0`, `notice_used = false`, candidates replaced.
- `result`/journal entries may include a display snapshot of resolved concrete
  kit item ids (for Results/ledger display), but those ids are outputs of the
  contract era manifest, not owned deployable state.
- Leaders/diagnostics export shows dossier summaries, ledger, draft/memorial/
  veterans; no player level/XP.

### 5.2 Data catalogs and `era_profiles.json` hooks

| File | Purpose |
|---|---|
| `game/data/kit_families.json` (new, shared) | `schema: janus-kit-families-v1`; the 13 shared family ids, slots (`primary`/`sidearm`/`gear`), labels, verbs; validator requires era packs to bind all. |
| `game/data/company_traits.json` (new, shared) | `schema: janus-company-traits-v1`; trait catalog (positive/flaw, label, effect text, deterministic modifiers) + bonded field mod catalog (max slots, mods, modifiers). Versioned and parity-tested. |
| `game/data/ww1/kit_ww1.json` (new, WW1 era pack) | `schema: janus-era-kit-v1`, `era_id: ww1`; sides -> family -> concrete item id; `items` metadata `{label, slot, era_id}`; `patterns` (6 loadout patterns); optional `family_fallbacks`; optionally `kit_rules` labels. |
| `game/data/ww1/identity_ww1.json` (extend) | Era identity pack: first/last names, period nicknames (replace modern callsigns), origins/backgrounds, look pools (`skin_tones`, `ages`, `builds`, `facial_hair`), side appearance (palette/helmet/model variants per side) - no origin->side uniform coupling, no class gear/model variants. Single source (delete hardcoded duplicates in `core/identity.py`/`rules/identity_rules.gd` or make them catalog-driven generic helpers). |
| `game/data/era_profiles.json` | Add `content.catalogs.kit` -> `res://game/data/ww1/kit_ww1.json`; `content.catalogs.traits` -> shared path or loader default; add kit/traits files to `runtime.preload.content`; update `save.expected_schema: 4`, `hard_reset_below_schema: 4`, `company_global_fields: ["id","seed","ledger","roster","memorial","veterans","draft","standing","journal","discovery"]`, `era_scoped_fields`; add copy tokens if new onboarding/résumé copy needed. |
| `game/data/ww1/roles_ww1.json` | Keep `weapon_actions` (timing authority). Remove/retire role blocks/`class_type`/`capacity`/`role_classes`/`class_sides_primary` once kit catalog + parallel role spike replace derived role labels; if parallel role spike owns role mechanics, keep its data separate from personal kit. Update `ww1_validation.py` to validate kit catalog/patterns/families instead of class capacities/role classes. |
| `game/data/weapons.json` | Keep existing 10 weapons stats unchanged; optional later add scoped variants/attachments as era pack data; weapons remain era/side-tagged. |

`game/src/content` loaders/validators:
- `load_kit_catalog(path, shared_families, weapons)` validates every side binds
  every required family (or explicit fallback chain resolving to a bound
  family), every item exists in era weapons/equipment catalog and has
  `era_id == era pack era`, slot matches family slot, pattern families valid,
  no cross-era item references.
- `load_company_catalogs` loads shared traits/mods (and optional era extensions
  if future packs want era-local traits; base ids must exist in shared file).
- `validate_content.py`/`ww1_validation.py` run these plus profile path
  checks; synthetic-era fixture gets a kit catalog/test so shared rules are
  tested with a non-WW1 era (no hardcoded `"ww1"` in shared rules).

### 5.3 Pure rules/APIs, parity, host authority, assets

**Pure Python core (stdlib only, deterministic, no engine):**
- `game/src/core/mercenary.py` (replace person parts of `roster.py`):
  `Mercenary`, `KitRecipe`, `Origin`, `Scar`, `Record`, `to_dict/from_dict`,
  `display_name`, `wounded_max_health`, era/side `resolve_kit(recipe, era_kit,
  side) -> ResolvedKit`, `resolve_modifiers(merc, catalogs)`,
  `can_revive(merc, resolved)`, `has_gear_family`, modifier application helpers.
  No `class_type/rarity/level/xp/equipment` fields; `from_dict` validates fresh
  v4 shape (no v3 migration).
- `game/src/core/company.py`: `Company` (`seed`, `ledger` + entries, `roster`,
  `memorial`, `veterans`, `draft`, `contracts_settled`, `max_roster`),
  `found_company`, `roll_draft`, `advance_draft`, `hire_candidate`,
  `specialist_notice`, `treat_wound`, `retire_person`, `apply_field_mod`,
  `deploy_snapshot(company, merc_uuid, contract, catalog)`,
  `settle_contract(company, contract, merc_uuid, outcome, catalog) -> result`,
  `find_merc`, ledger append helpers. `hire_candidate` free, roster cap 3.
- `game/src/core/draft.py` (optional split): deterministic candidate generator
  from shared catalogs + era identity pack + patterns; pure seeded RNG.
  For Python/GDScript exact parity, use a portable deterministic stream (e.g.
  splitmix64/xorshift or SHA-256-derived indices) implemented identically, or
  canonical Python-generated parity fixture cases. Do not rely on
  `random.Random` vs Godot `RandomNumberGenerator` producing identical output.
- `game/src/core/settlement.py` (optional split): fee/optional/gratuity/outcome
  matrix, wound/scar/medal/wear updates, field mod offers; no XP/levels/specs/
  player XP.
- `game/src/core/identity.py`: thin generic helpers reading era identity pack
  dict (name uniqueness, uuid, look selection, deterministic look fallback from
  uuid); remove hardcoded WW1 tables/callsigns/origin->uniform logic.
- `game/src/core/contracts.py`: drop `player_level`/`reward_multiplier_for_level`
  and hidden flags or keep reveal-only if contract spike keeps; add
  `base_fee`, `optional_bonus`, `optional_label`, `intel`, era/side/mission
  binding; keep 2-3 options + deterministic seeds; `DeploymentManager` can
  simplify (no 3-step lock-in needed; pick order + merc -> deploy).
- Delete/replace `game/src/core/progression.py` (XP curve, mission XP,
  specializations, player progression) with `settlement.py` + small record
  helpers; replace `RecruitProbability`/rarity/capacity code in `roster.py`.

**GDScript mirrors (runtime):**
- `game/src/rules/mercenary_data.gd` -> new person fields (`KitRecipe` etc.;
  remove `class_type/rarity/level/xp/equipment`, `unlocked_specializations`).
- `game/src/rules/company_rules.gd` / `settlement_rules.gd` /
  `draft_rules.gd` (or consolidated `company_rules.gd`): parity ports with
  shared parity fixture `game/tests/parity/mercenary_hunter_cases.json`
  (draft determinism, kit resolution, cross-era rejection, side mapping, trait/
  mod modifier resolution, revive, settlement matrix, field mods, wounded,
  memorial/retirement, ledger clamp).
- `game/src/content/kit_catalog.gd` or `content_service.gd` loader: load kit/
  traits catalogs via `EraRegistry` catalog paths; no hardcoded era ids.
- `game/src/app/game_state.gd`: replace player_xp/player_level/recruit
  candidates/roster hydration with company state (ledger, roster, memorial,
  veterans, draft, cycle); `start_mission` stores deployed merc uuid + resolved
  snapshot (no full heal, no bench reset); `complete_objective`/extraction only
  affect deployed merc; `_apply_permadeath` only deployed merc; `settle` calls
  pure rules and updates ledger/memorial/draft; `new_contracts` seeded per
  cycle/host, no player-level multiplier; `customize_merc_appearance` only if
  cosmetic override kept (likely drop for slice; look derived).
- `game/src/app/save_service.gd` + `game/src/platform_services/save.py`:
  schema v4 `janus-company-v1` validate/serialize; hard-reset below v4; backup/
  recovery stays atomic/local; update diagnostics (`build_diagnostics_report`)
  to new fields; no v3 migration code.
- `game/src/rules/era_registry.gd` / `era_profile.gd`: add `kit_catalog_path`
  getter/validation and `resolve_merc_kit` helper if shared; synthetic-era
  tests cover a second kit catalog.

**Mission/runtime/co-op hooks (coordinate with trench runtime + parallel
role spike):**
- `game/src/ui/mission.gd` (legacy until trench runtime replaces) and future
  `trench_mission.gd`: derive primary weapon from `ResolvedKit` primary item
  id (not `get_weapon_for_class` / `class_type`); revive capability from
  resolved medical kit or `stretcher_bearer`; apply resolved trait/mod
  modifiers; visual attachments (satchel/binoculars/scrim/bayonet) from
  resolved kit families + side-derived uniform/helmet + personal look; remove
  class model variants/accents.
- `game/src/net/session_net.gd`: protocol bump (next version); start/register
  payload carries per-peer merc snapshot `{uuid, era_id, resolved_kit item ids,
  trait_ids, mod_ids, wounded, look, origin snapshot?}`; host validates against
  contract era catalog/shared traits and broadcasts per-peer authoritative
  outcome map; each client's local company settles own merc; update
  `net_smoke_driver.gd`/tests for both sides and multiple eras.
- `game/src/ui/hub.gd`/`results.gd`/`boot.gd`/`lobby_panel.gd`/`profile.gd`/
  `story_copy.gd`/`contextual_help.gd`/`onboarding_overlay.gd`/
  `mercenary_model_preview.gd`/`ww1_character_library.gd`/
  `character_asset_library.gd`/`mercenary_portrait.gd`: 3-tab Command Post
  (`DEPLOY`, `SECTION`, `LAN` + Settings/Profile/Manual utilities), dossier/
  showroom/draft/Roll of Honour/Veterans/ledger UI, read-only side/era kit
  preview, no Armory/Recruit/Contracts tabs, no XP/level/rarity/class/spec/
  weapon-stat-meter copy or widgets; Results person-first + ledger lines +
  field mod offer/death/memorial. Preserve text-density, keyboard/focus,
  high-contrast, reduced-motion, static showroom `UPDATE_ONCE` probes.
- Multi-era: UI reads EraRegistry/EraThemeTokens for copy/tokens/kit catalog;
  no hardcoded WW1 strings in shared components; dossier shows origin era and
  current issue era/side.

**Determinism / host authority / local saves / `$0`:**
- All rules pure seeded functions; draft determinism from stored `seed`,
  `cycle`, `nonce`, era id via portable algorithm/parity fixture; field mod
  offers deterministic from company/merc/contract ids; no real time/network/
  sleeps in tests; catalogs passed as plain dicts.
- Host remains authoritative for contract offering, mission outcomes,
  objectives/optional, per-peer outcome map; hosts validate each client's merc
  snapshot against era kit/trait/mod catalogs so a client cannot spoof a
  cross-era item, trait or mod; local saves remain local; no cloud/telemetry/
  paid services/new runtime deps; all assets CC0/PD local with provenance.

### 5.4 What to scrap / simplify

**Scrap (remove or replace in implementation slices):**
- `Mercenary`: `class_type`, `rarity`, `level`, `xp`, `equipment`,
  `unlocked_specializations`, `max_health` growth, `state` persisted dead
  entries; class capacities/maps.
- `core/roster.py`: `RecruitProbability`, rarity constants, `CLASS_CAPACITY`,
  `ROLE_TO_CLASS`, `ClassCapacity`, `equip/can_equip`; `core/progression.py`
  XP/specializations/player progression; GDScript `roster_rules.gd` rarity/
  capacities, `progression_rules.gd` XP/specs/player level.
- `game/data/ww1/roles_ww1.json` role blocks/class mappings (keep
  `weapon_actions`; parallel role spike owns replacement role data).
- `compile`/tests asserting rarity/class/XP/spec/player level/6 tabs/3-step
  lock-in/Armory equip/Refresh; `RecruitProbability` fixtures; old parity
  fixture `rewards_progression_cases.json` replaced by
  `mercenary_hunter_cases.json`.
- `save.py`/`save_service.gd` v3 schema, player_xp/player_level fields, v2->v3
  reset wording/tests; legacy `legacy_ww2_*` files already scoped by other
  slices (not our focus; leave to legacy mission cleanup).
- UI: tabs `recruit`, `contracts`, `armory`; recruit weapon stat meters,
  rarity/level/spec/class chips, LV/XP header, XP/loot reward panels, equip/
  unequip/clear buttons, lock-in checklist, Refresh button.

**Simplify:**
- `identity.py`/`identity_rules.gd`: one catalog-driven generator, no 3x
  tables, no modern callsigns, no origin-side hardcoding.
- `contracts.py`/`contract_rules.gd`: fee/optional/risk/intel fields; no
  player-level multiplier/hidden flags.
- `results.gd`: person card + ledger lines + field mod/death/memorial card;
  no XP/level/spec transitions.
- `hub.gd`: 3 tabs, read-only kit line in dossier/deploy preview, no armory.
- `build_diagnostics_report`: ledger/roster/draft/memorial/veterans summaries.

**Test rewrite/new coverage:**
- Delete/rewrite: `game/tests/unit/core/test_roster_recruitment.py` (rarity/
  capacity parts), `test_progression_xp.py`, `test_mission_rewards.py`,
  `test_identity.py`, `test_roster_identity.py`, parts of
  `test_contracts_missions.py`, `test_paper_loop.py`,
  `test_mercenary_persistence.py`, `test_save_service.py`; GDScript
  `progression_rules_test.gd`, `roster_rules_test.gd`,
  `mercenary_identity_test.gd`, `mercenary_ui_test.gd`,
  `ui_screens_revamp_test.gd`, `ui_polish_test.gd`, `game_state_test.gd`,
  `game_state_mission_test.gd`, `content_service_test.gd`,
  `ww1_ui_theme_test.gd`, `save_service_test.gd`, `mission_revive_parity_test.gd`
  and class/rarity/LV/spec assertions in other UI/model tests (line counts
  shrink substantially).
- New Python tests: `test_mercenary_hunter_rules.py` (person fields absent,
  deterministic draft/candidates, distinct patterns, unique names, draft
  persistence/no refresh, founder+draft, roster cap, free sign, paid notice
  once/cycle, kit resolution both sides/eras, cross-era rejection, validator
  missing binding/cross-era/fallback, trait/mod resolution/parity, revive,
  settlement matrix, fee/optional/gratuity clamp, wounded/treat/clean clear,
  scars/medals/wear, field mod offer/choice/cap, death memorial/lost kit,
  retirement, ledger entries, deploy snapshot host validation),
  `test_company_save_v4.py` (fresh v4 shape, v3 hard reset, corruption/backup
  recovery, no legacy fields), `test_mercenary_parity.py` (shared fixture),
  synthetic-era kit test; GDScript mirrors `mercenary_rules_test.gd`,
  `company_rules_test.gd`, `save_service_test.gd` v4, UI dossier/draft/3-tab
  smoke, coop per-peer snapshot/outcome round-trip + ENet smokes.

### 5.5 Implementation slices, effort and gates

| Slice | Scope | Estimate | Gate/dependency |
|---|---|---:|---|
| 0 | User sign-off on section 6 decisions (scratch list, economy numbers, side rendering, field mods, save reset) | 0.5 d | This spike |
| 1 | Pure rules/data/save: shared `kit_families.json` + `company_traits.json`, WW1 `kit_ww1.json` + identity extensions, `mercenary.py`/`company.py`/settlement/draft/identity rewrite, GDScript parity, v4 save + hard reset, tests/fixtures, docs for rules | 4-6 d | No UI/art dependency; pure Python/GDScript can land before Gate 1 |
| 2 | Runtime + UI: `GameState` company state/deployed-merc fixes, 3-tab `hub.gd` (Deploy muster/read-only kit preview, Section dossier/draft/Roll of Honour/Veterans/ledger, LAN), Results/Boot/Profile/Manual/onboarding copy, showroom/portrait look+kit attachments, headless UI tests rewritten | 5-8 d | Coordinate with in-flight mission-flow/UI stream; **full UI rewrite after Gate 1 Look-Dev sign-off** per `WW1_VERTICAL_SLICE.md` |
| 3 | Mission/co-op hooks: weapon/revive/modifiers from resolved kit snapshot, personal look/side uniform/kit attachments in trench runtime, per-peer registration validation + per-peer outcome, protocol bump, ENet smokes/tests | 3-5 d | With trench runtime / after Gate 1; coordinate with parallel role spike + mission-flow stream |
| 4 | Playtest tuning/QA: fee/mod/trait tuning, text-density/accessibility/manual QA, update `CURRENT_STATE.md`/`CHANGE_MAP.md`/design docs | 1-2 d | With slices 2/3 |
| Total | | **14-22 engineer-days** | `$0` external cost; no art dependency for rules; authored visual variation later |

Vertical-slice readiness: slice 1 + Deploy/Section/Results UI + minimum mission
hooks (primary weapon from resolved kit, revive from medical kit/trait, trait
modifiers; cut unhooked traits/mods) are enough for the 2-mission WW1 slice.
Roll of Honour/Veterans/field mod offers/notice can be present in rules/UI
from slice 1 since they are cheap; authored face/outfit variation, extra
patterns/scoped variants and multiple eras are later content.

---

## 6. Open decisions for user (with recommended defaults)

| # | Decision | Recommended default | If changed |
|---|---|---|---|
| 1 | Adopt personal ready-made mercenary bundles and remove shared stash/armory/shop entirely? | **Yes** - no shared storage, no gear purchases, no per-mission kit assembly; one signature kit per person | Keeping any shared stash/hybrid reopens admin/cross-era exploit; if you want consumables later, keep them era-locked and optional |
| 2 | Cross-era/side kit rendering | **Family recipe resolved by contract era+side** (SMLE/G98, arbalest/axe in sword era; same person/pattern/mods) | Fixed side lock fragments contracts; per-era snapshots also safe but more state/confusion; universal temporal items violate "no gun to sword fight" |
| 3 | Scrap levels/XP/specializations/player level/rarity/classes? | **Yes - scrap all**; no per-merc numeric growth; parallel spike owns co-op role/class replacement on top of personal kits/traits | Keeping levels/XP/specs retains the grind/UI drag; keeping rarity contradicts visible traits only |
| 4 | Progression mechanics | **Traits fixed at hire + max-2 bonded field mods earned from hard/optional extractions (or starting mod)**; scars/medals/wear cosmetic | Pure cosmetic (no mods) is a safe simpler fallback (~1 d less); veteran trait unlocks are rejected as hidden curve |
| 5 | Wounds | **Keep light `wounded` 70 max HP; clears on clean extraction or £15 treatment**; no full heal on deploy | Pure permadeath saves ~1 d but weakens bench rotation; full injury system too much |
| 6 | Draft/starting roster | **1 founder + 3-candidate free draft per settled contract; no free refresh; optional £25 specialist notice once/cycle; roster cap 3, 1 deployed** | Empty roster/start with 3 starters are minor variants; paid/free unlimited rerolls rejected |
| 7 | Economy numbers | **Start £120; fee £120 / hard £180; optional +£30; gratuity £15 clamp 0; treatment £15; notice £25; no gear shop** | Tune numbers after playtest; keep no gear shop |
| 8 | Death/legacy/retirement | **Permadeath removes merc + personal kit/mods; £15 gratuity; Roll of Honour; optional retirement to Veterans keeps kit with them; no inheritance/heirloom** | Heirloom/paid revive rejected (contradicts permadeath/personal ownership) |
| 9 | Co-op settlement | **Each player brings own merc + local company; host validates snapshot and broadcasts per-peer outcome; each local company earns own fee if its merc extracted after objectives; no shared loot** | Shared host roster simpler but kills guest ownership/local progress; confirm duplicated fee payout is acceptable |
| 10 | UI shell | **3 tabs (`DEPLOY`: orders + muster + read-only kit preview; `SECTION`: dossier/draft/Roll of Honour/Veterans/ledger; `LAN`) + Settings/Profile/Manual utilities** | Keeping 6 tabs preserves lock-in friction and test surface; parallel role spike may refine in-tab co-op widgets |
| 11 | Save schema | **Fresh v4 (`janus-company-v1`), hard-reset older saves, no migration; future eras add buckets without wiping** | Per playtest instruction no migration burden; keep backups |
| 12 | Visual identity scope | **Deterministic look fields + side/era uniform/helmet + kit attachments + scar/wear text/overlay in slice 1; authored face/outfit variety later** | Full unique character art is content work; don't block rules/UI on it |

---

## 7. Honesty and verification

- **This is a design spike.** No production file under `game/src/`,
  `game/data/`, `game/tests/`, `site/` or `project.godot` was changed. The
  report does not claim the model is implemented; the current game still runs
  the levels/classes/rarity/XP system and save v3.
- **Prototype added:** `tools/spikes/mercenary_hunter_model_prototype.py`
  (stdlib only, not imported by `game/src`). It models shared kit families,
  traits/mods, era kit catalogs for WW1 and a synthetic `sword_era` test pack,
  personal kit recipes (no concrete ids on the merc), side/era resolution,
  deterministic founder + 3-candidate draft, free sign/no refresh, paid
  specialist notice, roster cap, wounds/treatment, settlement matrix, ledger/
  gratuity clamp, scars/medals/wear, field mod offers/choice/cap, death
  memorial/lost kit, retirement, deploy snapshot validation and a scripted
  campaign.
- **Commands run (verified locally, Windows, Python 3.13):**
  - `python -m py_compile tools/spikes/mercenary_hunter_model_prototype.py` ->
    exit 0.
  - `python tools/spikes/mercenary_hunter_model_prototype.py` ->
    `self-check: PASS` and printed sample cards/outcomes/ledger/memorial
    quoted in section 3.
- **Self-check coverage:** every era catalog binds all 13 families without
  cross-era items; draft determinism and distinct patterns/unique names from
  same seed; forbidden person fields absent (`level`, `xp`, `rarity`,
  `class_type`, `specializations`, `equipment`, `class_capacity`); every
  candidate resolves to 4 era-legal items on both sides/eras; free sign,
  roster cap, no free refresh, advance changes pool, paid notice cost/once-per-
  cycle/roster-full rejection; side-specific resolution and unknown era/side
  rejection; WW1-born merc resolves to sword-era items with zero WW1 item ids;
  recipe has only families/mods/wear (no concrete item id); deploy snapshot
  validates and exposes modifiers/revive; trait/modifier combination (e.g.
  0.9 * 0.9 = 0.81 aim), revive via medical kit or Stretcher-Bearer, trait
  cross-multiplication; settlement: fee/optional split, hard x1.5, no fee
  without objective-complete + extraction, failed survivor returned, wounds set
  and cleared/treatment, scar/medal/wear, field mod offer 2 options, rejected
  non-offer choice, cap 2/no offer when full; death: personal kit + mods lost,
  gratuity clamp at 0, memorial, roster removal; retirement moves to Veterans
  with no ledger/gear return; campaign ledger 120 -> 270 -> 255 -> 435 -> 420
  -> 395, roster 2/3, memorial 1, draft 3.
- **Not run:** full pytest/GDScript suites, coverage, Godot tests, ENet smokes
  (per spike instruction; no production code touched). When this becomes an
  implementation PR, the normal `python tools/dev.py verify/test/coverage`,
  multiplayer harness, Godot tests, ENet smokes, context docs
  (`CURRENT_STATE.md`, `CHANGE_MAP.md`) and standards/checklist updates apply;
  this prototype is not a substitute.
