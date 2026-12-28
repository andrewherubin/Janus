# Cross-Era Personal Kit Families: Universal Patterns, Capabilities & Era Manifests

**Status:** Design spike / recommendation only. Nothing in `game/src/`,
`game/data/`, `game/tests/`, `site/` or `project.godot` is changed; the shipped
game still runs the class/capacity/rarity/kit-slot prototype. The only
executable artifact is the deterministic prototype
`tools/spikes/era_kit_families_prototype.py` (self-check passes; see section
8). Not promoted to `CURRENT_STATE.md`.
**Branch:** `spike/era-kit-families` (follow-up worktree based on `main`
`8e4c01b`), not pushed, not merged.
**Date:** 2026-12-28
**Owns:** cross-era personal kit taxonomy/pattern grammar, especially
ranged-heavy vs melee-heavy eras; integration of personal kit recipe +
capability-domain traits + mod families + soft co-op roles/verbs + candidate
quality/tier + era visual identity.
**Sibling spikes (inputs, not replaced):**
`docs/spikes/MERCENARY_HUNTER_MODEL.md` (`0474256`: personal ready-made
mercenaries, signature kit recipe, traits, bonded mods, draft/ledger) and
`docs/spikes/COOP_WITHOUT_CLASSES.md` (`d7858c2`: Section Work, crew tasks,
generic fallbacks, coverage strip, 1-7 scaling, soft roles). Trait counts,
exact economy/ledger numbers and recruitment pricing are owned by the
recruitment/legends sibling spike; this report only specifies how candidate
quality maps to kit pattern/tier without making free candidates unplayable.
**Supersedes for this scope:** the 4-slot
`primary/sidearm/tools/satchel` family recipe and the "13 mandatory shared
kit families" idea from `0474256` (personal ownership, no shared stash,
era/side resolution, recipe-without-item-ids, max-2 bonded mods and
deterministic draft are kept).
**Related:** `docs/context/INVARIANTS.md`,
`docs/design/MULTI_ERA_ARCHITECTURE.md`,
`docs/design/MULTI_ERA_DROP_IN_GUIDE.md`,
`docs/design/WW1_VERTICAL_SLICE.md`,
`docs/design/WW1_QUALITY_STANDARDS.md`,
`docs/design/CORE_ROSTER.md`, `docs/design/CORE_CONTRACTS.md`,
`docs/lookdev/CHARACTERS_LAB.md`, `docs/lookdev/WEAPONS_LAB.md`.

---

## 0. TL;DR recommendation

The earlier 4-slot `primary/sidearm/tools/satchel` + 13-family recipe solves
"no gun in a sword fight" but is still a firearm loadout with medieval skins
bolted on. Replace the family list and fixed slots with a **three-layer
grammar**:

1. **Universal kit pattern (`kit_patterns.json`, shared).** A merc's
   persistent kit is a job/recipe, not equipment: `pattern_id` + `tier` +
   `mods[]` + `wear`. Ten universal patterns cover ranged, mixed and melee
   eras: **Line/Assault, Marksman/Sharpshooter, Heavy/Support, Skirmisher/
   Scout, Sapper/Bomber, Signaller/Observer, Stretcher-Bearer/Medic,
   Shield-bearer/Formation Anchor, Polearm/Reach Fighter, Duelist/Bodyguard.**
   Each pattern declares minimal cross-era capability requirements in a
   canonical **capability vocabulary** (`assault`, `overwatch`, `precision`,
   `breach`, `recon`, `signal`, `aid`, `melee`, `reach`, `shield`,
   `formation`, `armor`, `stealth`, `supply`), not item names or slots.
   Cavalry/mounts are deliberately deferred to era-local pattern extensions.
2. **Era kit manifest (`game/data/eras/<era_id>/kit_<era>.json`).** Each era
   declares the subset of universal patterns it supports, era/side-local
   display labels (e.g. `marksman` = "Trench Marksman" in WW1, "Longbowman /
   Crossbowman" in medieval, "Marksman / Caliver" in pike-and-shot, "Squad
   Marksman" in modern urban), concrete item bundles per pattern × side ×
   tier, item capability ratings, mod-family labels/visuals, crew tasks with
   mandatory generic fallbacks, visual identity fields, and balance caps.
   **No era is forced to bind a family it does not have**; a WW1 `marksman`
   becomes an archer/crossbowman in a medieval contract without ever storing
   or moving a concrete gun/crossbow item on the merc.
3. **Traits + mods in capability domains.** Traits are immutable capability
   multipliers or grants (e.g. **Steady Nerves** = +10% `precision`/
   `overwatch`, **Strong Back** = +12% `armor`/+8% `supply`, **Field Wise** =
   +12% `breach`/+8% `stealth`, **Stretcher-Bearer** grants `aid` 2 without a
   kit). Bonded mods are universal **mod families** (`sight`, `grip`, `load`,
   `care`, `field`, `signal`) resolved by each era to an era-local bonded
   item/label/visual (WW1 "Sighting" vs medieval "Waxed Bowstring" vs modern
   "Optic Zero"). Max 2 mods; lost with the merc. No trait/mod effect keys on
   "bolt cycle" or "reserve ammo"; the era rules module maps a capability
   domain to real hooks and validators reject dead domains.

**Quality/tiers without a shop or pay-to-win:** three bounded kit tiers
(`issue`, `veteran`, `signature`; era-local names like Levy/Retinue/Household
or Standard/Seasoned/Custom). Every tier is a complete, era-legal kit. Tier
gains are capped in data validation at **<= +20% total capability sum and
<= +1 on any single capability vs Issue**, add **no exclusive verbs**, and
never replace the generic fallback. Free draft candidates always arrive with
a complete Issue-or-better kit and 1 positive + 1 positive-or-flaw trait;
paid specialist notice (sibling owns exact price/economy) buys **pattern
choice + better tier odds**, not exclusive capabilities, extra roster slots
or gear. No shop, no shared stash, no per-mission kit assembly.

**Balance rule in one line:** era rules own how ratings turn into
seconds/suppression/soak; the kit layer only decides *which era-legal job and
capabilities a person brings*, and every required crew task always has a
slower generic/field-store path so solo and all-Line sections remain viable.

**Effort:** ~8-15 engineer-days for the shared grammar + WW1 manifest + UI
coverage/dossier rewrite + host/parity hooks beyond the sibling personal-merc
and co-op spikes; `$0` recurring; no art dependency for rules/UI; non-WW1
eras are future packs requiring their own runtime rules and authored
CC0/PD assets (weeks-months each, not part of the WW1 slice).

---

## 1. Blunt critique of the current proposed kit model (and the feedback)

### 1.1 What the earlier proposals actually say

| Source | Kit model | Strengths | Where it breaks |
|---|---|---|---|
| `0474256` Hunter model | Merc owns a fixed signature recipe: `pattern_id` + `primary_family` + `sidearm_family` + `gear_families[2]` + `mods[0-2]` + `wear`; 13 shared families (`long_arm`, `heavy_weapon`, `sidearm`, `melee_weapon`, `grenades`, `wire_tool`, `demolition_kit`, `signal_kit`, `medical_kit`, `optic`, `concealment`, `ammo_pouch`, `smoke`); 6 WW1 patterns; every era must bind all 13 families (with optional fallback). | Personal ownership, no stash/shop/assembly, no concrete ids on merc, deterministic draft, traits + max-2 bonded mods, lost on death. | Firearm-centric slots/families; mandatory 13-family binding produces filler/absurd mappings in melee eras; traits/mods keyed to shooting (`bolt_time`, `reserve_ammo`, `spread`, `aim_time`); 6 patterns; no quality/tier dimension; fixed sidearm slot. |
| `d7858c2` Co-op without classes | 4 editable/current-contract kit slots `primary/sidearm/tools/satchel` drawn from the player's own company locker; limited items lost on death; 7 soft kit labels; crew tasks with generic fallbacks and Section Coverage board. | Soft roles derived from kit, no class locks, coverage strip, generic fallbacks/field stores, solo parity, 1-7 scaling by counts. | Still 4 firearm-named slots and a shared company locker; labels and verbs are WW1-only in tables; no melee-era verb mapping; limited stock creates bookkeeping and "everyone wants the LMG" tension; traits hook WW1 actions directly. |
| `0481e6c` Mercenary critique | 2 traits, 4 kit slots, shared company locker, hidden risk/reward, company standing tiers. | Diagnosed class/rarity/XP bloat and bench credit/full-heal bugs. | Shared locker explicitly rejected by user feedback and later Hunter spike; kit assembly was tedious. Its standing/draft-quality idea is useful if bounded to candidate quality/kit tier. |

The user feedback we are designing to: they like the **Hunt-style personal
mercenary + Section Work** direction; they now ask for the actual **types of
personal kits across eras**, recognising that some eras are ranged-heavy and
some melee-heavy; they want proposals and their own feedback critiqued, and
one cohesive design. Hard constraints: no levels/XP/skill trees/classes, no
shared stash or constant gear purchasing, no "bring a gun to a sword fight"
(era/side-appropriate only), solo + co-op both meaningful, playtest-stage
fresh design (no migration burden).

### 1.2 What breaks in the 4-slot family-recipe model

1. **`primary/sidearm/tools/satchel` is a firearm loadout template.**
   A medieval shield is not a sidearm; body armour is not "gear"; a pike is a
   two-handed primary that changes formation behaviour; a crossbow needs a
   quiver/bolt case and a rest; a cavalry mount has no slot at all. Forcing
   every kit into 1 primary + 1 sidearm + 2 gear also forbids two-handed
   polearm users from having a shield/offhand or extra utility, and pushes
   shield+spear+mail+bandage into arbitrary slots.
2. **`sidearm` as a universal slot is wrong across eras.** In WW1 it is a
   pistol (signaller/sniper); in medieval it is a dagger or hand axe (not a
   role-defining weapon); in pike-and-shot it is a side sword or wheel-lock
   pistol; in modern urban it is a backup pistol. Treating it as mandatory
   creates filler and makes "marksman" or "medic" kits look like pistols with
   accessories. Kits should be role-labelled item bundles with a main arm and
   optional offhand/protection/utility, not four named slots.
3. **The 13 mandatory shared families force fake equivalences.** The
   prototype mapped `long_arm -> arbalest`, `heavy_weapon -> heavy arbalest`,
   `grenades -> firepot`, `smoke -> dust pouch`, `ammo_pouch -> quiver`,
   `concealment -> hooded cloak`. Some are acceptable glue, but requiring an
   era to bind `smoke`, `grenades`, `heavy_weapon` and `long_arm` makes every
   era pretend to be combined-arms. In a pure shield-wall era "heavy weapon"
   or "grenade" is not a thing; in a modern era "concealment/scrim" is a
   ghillie net, not a cloak. Mandatory family coverage also hides design
   gaps: binding a nonsense item to keep the validator green is worse than
   saying "this era does not field a Heavy pattern".
4. **Ammo vs durability asymmetry is invisible.** Ranged kits (WW1/modern/
   pike-shot) trade ammo/reload/suppression; melee kits (medieval) trade
   stamina/parry/weapon wear/armour mobility. The 4-slot recipe has nowhere
   to express reach, shield cover, armour burden or weapon condition. The
   family list contains `ammo_pouch` and `grenades` but no shield, armour,
   reach or mount.
5. **Co-op verbs differ by era, but the model derives labels from WW1
   items.** WW1 crew tasks are overwatch/suppress, wire/dugout/demolition,
   report/call-fire, revive, recon, patrol. Medieval equivalents are shield
   wall/formation hold, break pike/spear wall with reach, sap gate/fire
   bridge, volley/cover crossing, sound horn/send runner, bind wounds, scout
   wall/path. A fixed `rifleman/sniper/bomber/signaller` derivation table
   cannot produce "Shield-bearer" or "Pike Guard" or "Radio Operator"; a
   WW1 `bomber` label in a siege era misleads. Verb/capability mapping must be
   era data.
6. **Traits and mods are tied to shooting.** `Steady Hands` ("bolt cycle and
   aim settle 0.9x"), `Light Trigger` ("bolt cycle 0.92x"), `Scrounger`
   ("reserve ammo +10%"), `Short-Sighted` ("long-range spread +15%"),
   `Sighting`, `Wrapped Grip`, `Extra Pouches` mean little on a sword, pike
   or shield. Hacking them onto a crossbow/spear as "same effect, new noun"
   works for a prototype line but not for a design: the player sees
   firearm verbs in a melee era, and a hidden mapping has to be repeated in
   every era pack. Traits/mods need domain-level definitions (`precision`,
   `melee`, `armor/load`, `aid`, `fieldcraft`) and era-specific hooks.
7. **Quality tiers have no place in the recipe.** The recipe has no
   `tier`/grade, so candidate quality can only vary by random trait pool or
   an extra mod. The user wants a free floor and spend currency for better
   mercs; with no tier dimension, paid candidates either get exclusive
   modifiers/traits (power creep) or nothing (feels pointless).
8. **Fixed 6 patterns are too few for melee-heavy and mixed eras.** WW1's 6
   (Rifleman, Marksman, Bomber, Signaller, Stretcher-Bearer, Machine Gunner)
   have no Scout/Observer pattern or Trench Raider; medieval needs
   Shield-bearer/Formation Anchor, Duelist/Bodyguard, Polearm/Halberdier and
   Skirmisher with bow/crossbow/sling; pike-and-shot needs Pike Guard,
   Musketeer, Forlorn Hope, Ensign/Drummer, Petardier, Targeteer.
9. **Pattern labels are era-bound.** "Machine Gunner", "Trench Bomber",
   "Stretcher-Bearer" are fine WW1 labels but cannot be the universal
   display label; a universal pattern must carry a neutral key and each era
   supplies display names (plus side-specific labels if desired).
10. **Readability collapses when a kit is a soup of families.** A card
    showing "long_arm / sidearm / gear / gear" is a spreadsheet; a card
    showing "Trench Marksman [Veteran] · SMLE · Webley · Binoculars · Scrim
    · Match-Grade Ammo" with three capability chips is legible in one glance.
    Items should be concrete era items in the resolved preview, not abstract
    family words.

### 1.3 What to keep from the earlier proposals (non-negotiable)

- **Personal ownership:** the merc owns their signature kit; no shared stash,
  no armory transfer, no gear shop, no per-mission kit assembly.
- **No concrete item ids on the person/save:** store only universal pattern +
  tier + mod families + wear. This makes cross-era tech bleed
  unrepresentable, not just validated.
- **Era + side resolution at deploy:** each contract's era/side manifest
  turns the recipe into concrete items; host re-resolves and validates each
  peer's snapshot.
- **Fixed immutable traits at hire + capped bonded mods (max 2) earned from
  hard/optional extractions, lost with the person on death.**
- **Deterministic seeded candidate generation, one draft cycle per settled
  contract, no unlimited free rerolls.**
- **Signals from `d7858c2`:** Section Work crew tasks with generic fallbacks
  and field stores, soft labels without class locks/caps, coverage board,
  solo parity via bracket-1 scaling.
- **No levels, XP, skill trees, classes, rarity labels or player-level
  reward multipliers.**

### 1.4 Critique of the user's feedback / direction (blunt)

| Feedback / assumption | Verdict | Pushback / refinement |
|---|---|---|
| "Hunt-style personal mercenary + Section Work" is the right core. | **Agree.** | Keep the person-first bundle and soft section jobs. Do not import Hunt's shop/ammo micro-management/legendary gacha; the user already rejects those, and `$0`/local-only forbids them anyway. |
| "Some eras ranged-heavy, others melee-heavy." | **Agree, but don't build parallel systems.** | One capability vocabulary and one crew-task schema; era rules modules implement how `shield`/`reach`/`precision`/`overwatch` translate to mechanics. The kit layer must stay thin and data-driven, or every new era becomes an engine fork. |
| "Kit types should vary by era." | **Agree, but patterns are jobs, not era menus.** | Do not let medieval have a completely disjoint pattern list; a merc's `pattern_id` must stay meaningful when the same person deploys into another era. A pike-and-shot `shield_anchor` mapping to "Pike Guard" and a medieval `shield_anchor` mapping to "Shield-bearer" is the right kind of variation. Mounted/cavalry is the one exception: mounts need a runtime/asset system, so keep it as an era-local extension and do not fake it as a universal pattern. |
| "Free floor and spend currency for better mercs." | **Agree with a hard fairness boundary.** | Paid must buy **choice and readiness** (guaranteed pattern, better tier odds, maybe extra draft control) — not exclusive patterns/verbs, not extra trait slots, not gear, not mods directly. Every free candidate must be complete and every tier bounded (<=20% sum, <=+1/cap, no new verbs). If the sibling economy can only fund one sink, the paid notice is optional; the free floor must stand alone. |
| "No bring a gun to a sword fight." | **Agree; the earlier family mapping was safe but awkward.** | Don't keep "long_arm" as a universal family that must resolve to an arbalest. Use pattern + era manifest; a medieval pattern simply never references a firearm, and medieval manifests can declare `black_powder: "siege_only"` (enemy/objective prop) rather than a player item. |
| "No classes." | **Agree.** | Soft labels/patterns must not become classes through the back door: no role caps, no deploy blocking, no "you must bring a medic" locks, and the coverage board must be advisory and not visibly rank people by tier. A pattern is "what this person's kit is good at," not a permanent class. |
| "Could we have a unique signature pattern/kit per merc?" | **Careful.** | Random unique bespoke kits per merc destroy readability and make coverage comparison impossible. Keep 10 shared patterns, era-local labels, 3 bounded tiers and a visible 4-6 item concrete kit; uniqueness comes from person/traits/mods/era labels/visuals, not special snowflake stats. |
| "Melee era weapons/stats should be modeled line-by-line now." | **Not needed for this spike's slice.** | The prototype models capability ratings, not combat formulas. Era rules modules own reach/shield/armour/stamina/durability formulas. Do not hard-code melee damage tables into shared kit rules. |

---

## 2. Recommended universal kit grammar / pattern system

### 2.1 The data model: pattern + capability + era manifest (not fixed slots)

```json
// universal recipe on merc (save/person; no item ids, no slot names)
"kit": {"pattern_id": "marksman", "tier": "veteran", "mods": ["sight", "field"], "wear": 2}
```

Resolution:

```
resolve_kit(recipe, trait_ids, era_manifest, era_id, side)
  -> concrete era/side item ids + labels + visual fields + base capability ratings
  -> apply trait capability modifiers/grants (universal domains)
  -> apply mod-family capability modifiers (universal families, era-local labels)
  -> effective capability ratings + era-local pattern/tier labels
  -> derive soft role label(s), crew-task coverage, active trait domains
```

- **No fixed slots.** Each era binding explicitly lists the concrete items for
  that pattern/side/tier; the first item is the main arm by convention, the
  rest are offhand/support/protection/utility in display order. A polearm kit
  can be 3 items, a modern CQB kit 5, a signature kit 5-7 including its bonded
  upgrade items. Validator allows 3-7 items and rejects duplicates.
- **A pattern is a capability contract, not a recipe of items.** It declares
  `core_caps` (must be met by every binding in every supported era/side/tier)
  and optional `core_any` (at least one alternative must be met, e.g.
  `shield >= 2` OR `reach >= 2` for Formation Anchor, because a Pike Guard
  anchors formation through reach instead of a shield). This keeps medieval
  Shield-bearer, pike-shot Pike Guard and modern ballistic-shield CQB all
  expressible without fake item mappings.
- **Era manifests own labels, items, verbs, visuals and balance caps.**
  Shared code never sees `"ww1"`, `"british_commonwealth"`, "Somme" or
  "machine gun" outside era data; the synthetic test-era fixture in
  `MULTI_ERA_ARCHITECTURE.md` gets a synthetic kit manifest too.

### 2.2 Universal pattern catalog (10 patterns)

| # | Pattern id | Universal label | Core capability contract | Typical area (era-local labels) | Default mod affinity |
|---|---|---|---|---|---|
| 1 | `line` | Line / Assault | `assault>=2`, `melee>=2` | WW1 Line Rifleman; medieval Man-at-Arms; pike-shot Musketeer; modern Rifleman | `supply`, `melee`, `overwatch` |
| 2 | `marksman` | Marksman / Sharpshooter | `precision>=2`, `overwatch>=2` | WW1 Trench Marksman (service rifle + binoculars; scoped variant is an asset dependency); medieval Longbowman / Crossbowman; pike-shot Marksman / Caliver; modern Squad Marksman | `sight`, `recon` |
| 3 | `heavy` | Heavy / Support | `overwatch>=4` | WW1 Machine Gunner; modern Support Gunner; absent in medieval/pike-shot (no fake heavy family) | `overwatch`, `supply`, `armor` |
| 4 | `skirmisher` | Skirmisher / Scout | `assault>=1`, `recon>=2`, `stealth>=1` | WW1 Scout; medieval Javelineer / Slinger; pike-shot Forlorn Hope / Light Shot; modern Scout / Recon | `stealth`, `recon`, `field` |
| 5 | `sapper` | Sapper / Bomber | `assault>=1`, `breach>=3` | WW1 Trench Bomber; medieval Pioneer; pike-shot Petardier; modern Breacher / Engineer | `field`, `breach`, `load` |
| 6 | `signaller` | Signaller / Observer | `signal>=3` (and `formation`/`overwatch` where era supports) | WW1 Signaller; medieval Horn-blower / Herald; pike-shot Ensign / Drummer; modern Radio Operator | `signal`, `load` |
| 7 | `medic` | Stretcher-Bearer / Medic | `aid>=3` | WW1 Stretcher-Bearer; medieval Barber-Surgeon; pike-shot Barber-Surgeon; modern Combat Medic | `care`, `load` |
| 8 | `shield_anchor` | Shield-bearer / Formation Anchor | `formation>=2`, `melee>=2`, and (`shield>=2` or `reach>=2`) | medieval Shield-bearer; pike-shot Pike Guard; optional modern ballistic-shield assault; absent in WW1 | `shield`/`reach`, `armor`, `formation` |
| 9 | `reach` | Polearm / Reach Fighter | `reach>=3`, `melee>=2` | medieval Halberdier / Billman; absent in pike-shot because Pike Guard covers reach+formation; absent in firearms-only eras | `reach`, `melee`, `formation` |
| 10 | `duelist` | Duelist / Bodyguard | `assault>=2`, `melee>=3` | WW1 Trench Raider; medieval Duelist / Bodyguard; pike-shot Targeteer / Swordsman; modern CQB Assault | `melee`, `grip`, `shield` |

**Why these ten:** they cover the six WW1 jobs plus Scout and Trench Raider,
and they carry across medieval (all except `heavy`), pike-and-shot (all
except `heavy`/`reach`, with `shield_anchor` as Pike Guard) and modern (all
except `shield_anchor`/`reach`, though modern could add ballistic-shield
assault later as an era extension or map `duelist`). An era does not need to
support all ten; supports are declared in `supported_patterns`, and any
pattern outside the list is an era-local extension (e.g.
`medieval_field.mounted` or `pike_shot.cuirassier`) that must be declared and
validated separately, never silently mixed into the universal set.

**Availability matrix in the four prototype eras:**

| Pattern | WW1 | Medieval | Pike & Shot | Modern Urban |
|---|:--:|:--:|:--:|:--:|
| line | yes | yes | yes | yes |
| marksman | yes | yes | yes | yes |
| heavy | yes | no | no | yes |
| skirmisher | yes | yes | yes | yes |
| sapper | yes | yes | yes | yes |
| signaller | yes | yes | yes | yes |
| medic | yes | yes | yes | yes |
| shield_anchor | no | yes (Shield-bearer) | yes (Pike Guard) | no (optional extension) |
| reach | no | yes (Halberdier/Billman) | no (Pike Guard covers it) | no |
| duelist | yes (Trench Raider) | yes (Bodyguard) | yes (Targeteer) | yes (CQB Assault) |

### 2.3 Capability vocabulary, verbs, soft roles and co-op coverage

**Canonical capability tags (14, universal ids; era supplies display labels):**

| Capability | Meaning | Typical sources |
|---|---|---|
| `assault` | close/point fighting, room/trench/node clearing | rifles+grenades, swords, SMG, bayonet |
| `overwatch` | suppress/hold a lane with fire or threat | rifle/LMG/longbow/caliver/carbine/SAW |
| `precision` | deliberate ranged pick | marksman rifle/bow/crossbow/caliver/DMR |
| `breach` | cut wire, pry, sap, petard, demolish | wire cutters, charges, axe/pick, petard, spade |
| `recon` | spot, mark, track, pathfind | binoculars, cloak/trailcraft, light order, optics, drone |
| `signal` | relay orders, call fire/support, coordinate | field telephone, horn/banner, colours/drum, radio |
| `aid` | revive, treat, stabilise | first-aid satchel, surgeon kit, IFAK; Stretcher-Bearer trait |
| `melee` | hand-to-hand shock/parry | bayonet/club, sword/spear, dagger, SMG+knife |
| `reach` | polearm reach, break shield/pike wall | spear/pike/bill/halberd |
| `shield` | shield/cover protection for self/lane | kite/heater/target shield, ballistic shield |
| `formation` | anchor a formation/wall/hedge | shields, pikes, banners, drums, colours |
| `armor` | body armour/load-bearing durability | mail, gambeson, breastplate, plate carrier |
| `stealth` | concealment/quiet movement | scrim, cloak, light order, smoke, ghillie |
| `supply` | ammunition/reserve/consumable sustain | ammo satchel, quiver, bandolier, mag pouches |

**How co-op verbs/roles derive from capabilities (no classes):**

1. Era `crew_tasks` bind a task id and era-local label to a set of qualifying
   capabilities + threshold, `fast_seconds`, `generic_seconds`, and
   `generic_source` (field store / prop / baseline).
2. A merc qualifies as a **fast specialist** for a task if any of their
   effective capabilities in the task's set meets the threshold; soft label(s)
   are derived from the patterns/tasks they qualify for (era-local labels
   from the manifest). Labels are additive and may be multiple; no capacity,
   no role cap, no lock.
3. Every required task has a generic path with strictly larger seconds than
   the specialist path; validators reject tasks without one. The Section
   Coverage board lists each task's fastest specialist carrier(s), the fast
   seconds, the generic fallback seconds/source, and advisory warnings (e.g.
   "no specialist for scout_route — generic 16 s via field store"). Duplicate
   patterns are never blocked.
4. Canonical crew-task ids used across eras (era manifests may omit some or
   rename labels; they must keep the id semantics):
   `hold_lane` / `hold_formation` (capabilities `overwatch`/`shield`/
   `formation`), `assault_point` (`assault`/`melee`), `pick_target` or
   `cover_volley` (`precision`/`overwatch`), `breach_obstacle` (`breach`),
   `scout_route` (`recon`/`stealth`), `call_support` (`signal`),
   `treat_casualty` (`aid`), `break_formation` (`reach`), `resupply`
   (`supply`).
5. Mission data keeps required tasks generic-solvable and optional tasks
   may be specialist-favoured; field stores/props provide the generic source.
   Solo uses the same generic fallbacks (bracket-1 scaling from `d7858c2`).
6. Trait-granted capability matters: `Stretcher-Bearer` grants `aid >= 2`
   (threshold for fast revive is 4, so a trait-only reviver can act but is
   slower than a medic/kit carrier; era rules tune the grant). The prototype
   verifies every era allows a Line kit with that trait to gain `aid`.

### 2.4 Traits in capability domains (era-neutral)

Traits live in shared `company_traits.json` (sibling owns exact count/odds).
Each trait has `capability_modifiers` (multiplicative) and/or `capability_grants`:

| Trait id | Kind | Example plain text | Domains |
|---|---|---|---|
| `steady_nerves` | positive | Aimed fire and overwatch settle 10% faster | `precision +10%`, `overwatch +10%` |
| `keen_eye` | positive | Precision +8%, spotting 15% better | `precision +8%`, `recon +15%` |
| `strong_back` | positive | Armor/load 12% and supply 8% better | `armor +12%`, `supply +8%` |
| `quick_hands` | positive | Melee 10%, supply 8% better | `melee +10%`, `supply +8%` |
| `iron_gut` | positive | Holds overwatch/formation 10%, shield 8% | `overwatch +10%`, `formation +10%`, `shield +8%` |
| `field_wise` | positive | Breach 12%, stealth 8%, recon 5% better | `breach +12%`, `stealth +8%`, `recon +5%` |
| `gentle_hands` | positive | Treat/revive 18% faster | `aid +18%` |
| `stretcher_bearer` | positive | May treat/revive without an aid kit; aid 10% better | grants `aid 2.0`, `aid +10%` |
| `swift_step` | positive | Stealth 10%, assault 5% better | `stealth +10%`, `assault +5%` |
| `short_sighted` | flaw | Precision 12%, recon 10% worse | `precision -12%`, `recon -10%` |
| `game_leg` | flaw | Stealth 12%, assault 8% worse | `stealth -12%`, `assault -8%` |
| `green` | flaw | Formation 12%, overwatch 10% worse | `formation -12%`, `overwatch -10%` |
| `shaky_hands` | flaw | Precision 12%, melee 10% worse | `precision -12%`, `melee -10%` |
| `loud_footed` | flaw | Stealth 20%, recon 10% worse | `stealth -20%`, `recon -10%` |
| `hard_of_hearing` | flaw | Signal 10%, recon 15% worse | `signal -10%`, `recon -15%` |

**Era-hook rule:** each era manifest declares `trait_domains` (the capability
domains its supported patterns actually field). Validators require every
shared trait and mod family to hook at least one domain present in each era,
so no dead "reserve ammo" chip appears in a melee-only era. On a dossier, show
only the trait domains active on that kit (e.g. a stealth-less Line kit does
not advertise the stealth half of Field Wise) plus the era-local plain
sentence resolved by the era rules module. Effects are deliberately small
(0.88-1.18x on a 0-6 rating) so a trait never gates a verb.

### 2.5 Bonded mods as universal families (era-bound labels/visuals)

Max 2 per merc, no duplicates, earned from hard/optional extraction or
present on some candidates, lost on death (sibling owns exact earn/starting
odds). Universal families in `kit_patterns.json`; each era binds labels,
visuals and (optionally) era-specific numeric scale, within the same domain
keys:

| Mod family | Universal effect | WW1 label | Medieval label | Pike & Shot label | Modern label |
|---|---|---|---|---|---|
| `sight` | `precision +15%` | Sighting | Waxed Bowstring | Match Cord & Rest | Optic Zero |
| `grip` | `melee +12%`, `overwatch +6%` | Wrapped Grip | Wrapped Grip | Gauntlet Grip | Textured Grip |
| `load` | `supply +15%`, `armor +8%` | Extra Pouches | Extra Straps | Powder Flask Strap | Improvised Mag Pouches |
| `care` | `aid +15%` | Field Dressing | Clean Linen | Surgeon's Apron | Blowout Kit |
| `field` | `breach +15%`, `stealth +8%` | Wire Gloves | Sapper's Gloves | Petard Gloves | Breacher's Gloves |
| `signal` | `signal +15%` | Signal Whistle | Brass Call | Spare Drum Cord | Spare Battery |

A merc's `mods: ["sight", "field"]` renders on a medieval contract as "Waxed
Bowstring, Sapper's Gloves"; the same recipe renders on WW1 as "Sighting,
Wire Gloves". The effect never becomes "bolt cycle"; the era rules module
translates `precision +15%` to bow draw steadiness, rifle sway/zeroing,
matchlock rest steadiness, or optic settling.

### 2.6 What an era manifest declares (and validator rules)

- `era_id`, `sides`, `default_side`, `quality_tier_labels` (Issue/Veteran/
  Signature or Levy/Retinue/Household, etc.), `balance_policy`.
- `supported_patterns` (subset of universal + explicit `era_extensions`),
  `pattern_bindings` per pattern per side per tier: concrete `items[]` (3-7
  unique ids), era-local label, signature flavor line, optional visual tag.
- `items`: id, label, era_id, allowed sides, capability ratings (0-5 each,
  ratings sum across items then clamped at 6 for pre-mod base), kind,
  optional weapon_id/asset_ref, slot_role hint (`main`, `offhand`,
  `protection`, `utility`, `upgrade` — display only, not a universal slot).
- `mod_bindings` for every universal mod family (label, visual, summary;
  optional numeric scale within cap).
- `crew_tasks` with caps/threshold/fast_seconds/generic_seconds/
  generic_source; every task has a generic fallback, and every required task
  is generic-solvable.
- `visual_identity[side]`: uniform, headgear, palette, insignia, tier trim
  (and later optional armor/primary model asset keys) — no class/gear variants
  keyed by class, no origin-to-uniform coupling.
- `trait_domains` (derived/validated from supported patterns).
- For pre-gunpowder eras: `black_powder` policy (`"none"` / `"siege_only"` /
  `"issue"`), used by validators to keep firearms out of player kits in
  medieval and to allow enemy/objective siege props.

**Validator rejects:** missing binding for a supported pattern × side × tier;
unknown/unsupported pattern; item from another era or wrong side; duplicate
items; unknown capability; pattern core unmet (including `core_any`); tier
regression; signature tier total capability sum > Issue × 1.20 or any single
cap > Issue + 1; missing mod binding; mod or trait with no hooked capability
domain in the era; crew task without a positive generic fallback/source;
recipe storing concrete item ids/slots/unknown mod/trait; unknown era/side;
`black_powder != issue` with a firearm item in a binding; and any era id /
item id leak into shared fixtures (test with a synthetic second era).

### 2.7 Machine-readable shapes (proposed schemas)

`game/data/kit_patterns.json` (`janus-kit-patterns-v1`, shared):

```json
{
  "schema": "janus-kit-patterns-v1",
  "capabilities": {
    "assault": {"label": "Assault", "kind": "combat"},
    "overwatch": {"label": "Overwatch / suppress", "kind": "ranged"},
    "...": "14 canonical ids"
  },
  "mod_families": {
    "sight": {"label": "Sight", "modifiers": {"precision": 1.15}, "summary": "Precision 15% better."},
    "...": "grip, load, care, field, signal"
  },
  "patterns": {
    "marksman": {
      "label": "Marksman / Sharpshooter",
      "summary": "Deliberate ranged fire and target picking.",
      "core_caps": {"precision": 2, "overwatch": 2},
      "core_any": [],
      "default_mods": ["sight"]
    },
    "...": "10 universal patterns; no era ids/labels/items"
  },
  "crew_task_templates": {
    "hold_lane": {"purpose": "hold a lane/formation", "default_caps": ["overwatch", "shield", "formation"]},
    "...": "canonical task ids and default semantics"
  }
}
```

`game/data/eras/<era_id>/kit_<era>.json` (`janus-era-kit-v1`, era pack):

```json
{
  "schema": "janus-era-kit-v1",
  "era_id": "ww1",
  "sides": ["british_commonwealth", "german_empire"],
  "default_side": "british_commonwealth",
  "quality_tier_labels": {"issue": "Issue", "veteran": "Veteran", "signature": "Signature"},
  "balance_policy": {"max_tier_power_gain": 0.20, "max_single_cap_gain": 1.0},
  "black_powder": "issue",
  "supported_patterns": ["line", "marksman", "heavy", "skirmisher", "sapper", "signaller", "medic", "duelist"],
  "pattern_bindings": {
    "marksman": {
      "label": "Trench Marksman",
      "signature": "Long-range overwatch",
      "kits": {
        "british_commonwealth": {
          "issue": {"items": ["smle_no1_mk3", "webley_mk6", "binoculars", "scrim"]},
          "veteran": {"items": ["smle_no1_mk3", "webley_mk6", "binoculars", "scrim", "ww1_t2_marksman"]},
          "signature": {"items": ["smle_no1_mk3", "webley_mk6", "binoculars", "scrim", "ww1_t2_marksman", "ww1_t3_marksman"]}
        },
        "german_empire": {"...": "Gewehr 98 / Luger P08 / Binoculars / Scrim / ..."}
      }
    },
    "...": "other supported patterns"
  },
  "items": {
    "smle_no1_mk3": {"label": "SMLE No.1 MkIII", "sides": ["british_commonwealth"], "kind": "weapon", "weapon_id": "smle_no1_mk3", "capabilities": {"assault": 3, "overwatch": 3, "precision": 2}, "asset_ref": "res://game/assets/ww1/weapons/smle_no1_mk3/"},
    "ww1_t2_marksman": {"label": "Match-Grade Ammo", "sides": ["british_commonwealth", "german_empire"], "kind": "upgrade", "capabilities": {"precision": 1}},
    "...": "all items referenced by bindings"
  },
  "mod_bindings": {"sight": {"label": "Sighting", "visual": "Rifle sight hood/zero"}, "...": "all 6 families"},
  "crew_tasks": [
    {"id": "hold_lane", "label": "Hold a lane (overwatch/suppress)", "caps": ["overwatch", "shield", "formation"], "threshold": 3, "fast_seconds": 6.0, "generic_seconds": 14.0, "generic_source": "field_store_rifle_team"},
    "...": "8 tasks in WW1"
  ],
  "visual_identity": {
    "british_commonwealth": {"uniform": "Khaki 1902 service dress", "headgear": "Brodie Mk I with scrim net", "palette": "khaki / olive", "insignia": "Divisional patch", "tier_trim": {"issue": "worsted", "veteran": "brass buttons", "signature": "scrim/net finish"}},
    "german_empire": {"uniform": "Feldgrau M1910/15 tunic", "headgear": "Stahlhelm M1916", "palette": "feldgrau / steel", "insignia": "Regimental cockade", "tier_trim": {"issue": "worsted", "veteran": "brass buttons", "signature": "camo paint"}}
  }
}
```

The merc/company save stores only the recipe (`pattern_id`, `tier`, `mods`,
`wear`) plus universal trait ids; no item ids, no slot names, no era id
dependence. `era_profiles.json` adds `content.catalogs.kit` (and preloads it),
and `company_traits.json` / `kit_patterns.json` are shared content.

---

## 3. Ranged-heavy vs melee-heavy balancing rules

### 3.1 Axis comparison

| Pressure | Ranged-heavy era (WW1, modern urban) | Mixed black-powder (pike & shot) | Melee-heavy era (medieval) |
|---|---|---|---|
| Main resource | ammunition/reload/suppression; reserve ammo; reload windows | powder & shot/reload; pike formation stamina; matchlock smoke/slow fire | stamina/balance; weapon condition/edge; shield/armour burden |
| Dominant verbs | overwatch/suppress, precision, wire/dugout/demolition, report/call-fire | volley/overwatch + hold pike hedge + petard + colours/drum + sword press | hold shield wall, break formation with reach, breach gate, volley, scout, horn signal, bind wounds |
| Counterplay | cover, suppression, flanking, smoke | pike hedge stops cavalry/shock; shot breaks pikes; target/buckler stops blades | shield/armour reduce frontal ranged/melee damage; reach breaks shield wall; flanking avoids shields |
| Common kit failure mode | no ammo/overwatch on a lane | musket caught reloading by swordsmen; pike caught in the open by shot | heavy armour exhausted/too slow; archer caught in melee; no reach vs pike wall |
| Solo kit requirement | rifle/primary + assault + generic breach/scout/report fallbacks | musket/sword or pike/sword self-defence + field-store specialist actions | every pattern carries a real sidearm/melee baseline + generic actions via props/field stores |
| Era rules hook | firing/reload/suppression/cover | simultaneous pike+shot formation, reload state, morale/cohesion | reach/shield/armor/stamina/weapon-wear bands, formation cohesion |

### 3.2 Concrete melee-era rules (ratings -> mechanics; era module owns formulas)

The kit layer only outputs 0-6 capability ratings after traits/mods; the
medieval era rules module consumes them (all deterministic, pure rules, no
hard rock-paper immunities):

- **Shield + formation:** frontal ranged hits are resolved against a shield
  cover band (e.g. `shield` 0/2/4 -> cover 0/25%/45%), and a formation anchor
  grants adjacent allies a smaller cover bonus while holding. Shields do not
  make a unit immune; flank/rear and `reach` bypass the bonus.
- **Reach vs shield/formation:** `reach >= 3` grants first-strike/penalty
  reduction against one-handed shield walls and stops a closing enemy one
  beat earlier; `reach` does not replace `melee`/`assault`, it changes the
  exchange. A shield wall without reach is strong frontally but slow to
  break a pike hedge; a pike hedge without melee/assault is poor once
  penetrated into a trench/room.
- **Armor vs load:** `armor` mitigates a bounded share of incoming damage
  (e.g. 6-18%) but adds to stamina cost/noise when sprinting or climbing;
  light-order skirmishers trade protection for `stealth`/recon and speed.
  This is the melee-era analogue of ranged ammo/reload tradeoffs.
- **Stamina/weapon condition:** swings/cuts/blocks drain stamina; `melee`
  improves exchange recovery; weapon condition/wear is a between-contract or
  field-care sink (whetstone/oil mod `grip` or `field`), not a per-swing
  durability spiral. Ranged weapons have ammo/reload; melee weapons have
  stamina/condition. No era needs the other's resource to be bolted on.
- **Ranged in melee eras:** bows/crossbows/slings are valid support
  (`precision`, `overwatch` 2-3, low `assault`), reload slowly, need line of
  sight/space and are weak in a press; shields/formation reduce their effect.
  No player kit in `medieval_field` contains firearms. Early black powder is
  a rare **siege/enemy** element only (`black_powder: "siege_only"`): a
  bombard or handgonne appears as an objective/threat prop with long reload
  and smoke/weather limits, never as a standard kit item or as an enemy
  hitscan upgrade. Pike & Shot (`black_powder: "issue"`) is the transition
  where matchlock/wheel-lock coexist with pike/sword/target; fire is slow,
  smoke-limited and punished if caught reloading.

### 3.3 "Gun to sword fight" blocked structurally + pattern carry

1. Save/person recipe stores no item ids (`pattern_id`, `tier`, `mods`,
   `wear` only); validator rejects extra fields (`items`, `item_id`, slot
   names, concrete weapon ids).
2. Deploy/host resolution uses the contract era+side manifest only; returned
   items are asserted `item.era_id == contract.era_id` and side-legal.
   Medieval bindings reference zero firearm items; `black_powder` validator
   enforces the policy.
3. No shared stash/locker/trade/shop exists, so there is no path to move a
   concrete SMLE or crossbow between mercs or eras. Host receives the
   resolved snapshot from each peer, re-resolves from the recipe and rejects
   unknown/cross-era/wrong-side/modified items.
4. **What carries across eras:** the person (name, origin, look, traits,
   scars, record), the universal pattern id, tier, mod families, wear.
   Example: a `marksman` / `veteran` / `[sight, field]` merc resolves to
   WW1 `SMLE | Webley | Binoculars | Scrim | Match-Grade Ammo`; medieval
   `Longbow/Crossbow | Quiver/Bolt Case | Dagger | Gambeson | Bodkin Heads`;
   pike-shot `Caliver | Rest | Side Sword | Powder Horn | Match Cord`;
   modern `DMR | Pistol | Optics | Smoke | Match Ammo`. Same traits (Steady
   Nerves, Keen Eye) apply to `precision`/`overwatch`/`recon` in every era.

---

## 4. Concrete era catalogs & examples

All four eras below are **spike design data** in the prototype, not
production content. Only `ww1` is the active production era today; the other
three are historical/plausibility archetypes for the grammar and are not
committed as game data until their runtime/assets/provenance exist. Caps in
tables are (assault/overwatch/precision/breach/recon/signal/aid/melee/reach/
shield/formation/armor/stealth/supply) ratings as modeled in the prototype;
non-core zeros are omitted for readability.

### 4.1 WW1 Trench — ranged-heavy (1916, British Commonwealth / German Empire)

**Era rules:** bolt-action rifles, pistols, LMG, grenades, wire/demolition,
field telephone, first-aid satchel, smoke; suppression/cover/reload matter;
melee is bayonet/club last resort; no shields or formation items. Same
existing `weapons.json` stats (no new weapon stats needed). Current
`roles_ww1.json` role blocks are replaced by this manifest; `weapon_actions`
timing stays era-pack data.

**8 patterns (Issue kit; British / German):**

| Pattern (label) | Issue kit (British; German uses counterpart weapon) | Veteran / Signature adds | Core verbs |
|---|---|---|---|
| `line` "Line Rifleman" | SMLE · Pattern 1907 Bayonet · Mills No.5 · Wire Cutters (G: Gewehr 98 · Trench Club · Stielhandgranate · Wire Cutters) | Bandolier (`supply+1`) / Section Map (`recon+1`) | overwatch 3, assault 5, breach 3, melee 2 |
| `marksman` "Trench Marksman" | SMLE · Webley Mk VI · Binoculars · Scrim Veil (G: Gewehr 98 · Luger P08 · same) | Match-Grade Ammo (`precision+1`) / Spotting Scope (`recon+1`) | overwatch 3, precision 3 (T2), recon 3, stealth 2 |
| `heavy` "Machine Gunner" | Lewis Gun · Webley · Ammo Satchel · Wire Cutters (G: MG08/15 · Luger · same) | Spare Parts (`supply+1`) / Signal Lamps (`signal+1`) | overwatch 4, assault 3, supply 2, breach 2 |
| `skirmisher` "Scout" | SMLE · Webley · Binoculars · Smoke Bombs | Compass (`recon+1`) / Whistle (`signal+1`) | recon 3, stealth 2, assault 4 |
| `sapper` "Trench Bomber" | SMLE · Mills No.5 · Wire Cutters · Demolition Satchel (G: Gewehr · Stiel · same) | Extra Charges (`breach+1`) / Tunneller's Map (`recon+1`) | breach 6, assault 6, overwatch 3 |
| `signaller` "Signaller" | SMLE · Webley · Field Telephone · Smoke Bombs | Signal Flags (`signal+1`) / Spare Wire (`supply+1`) | signal 4, assault 4, stealth 2 |
| `medic` "Stretcher-Bearer" | SMLE · Webley · First Aid Satchel · Smoke Bombs | Extra Dressings (`aid+1`) / Stretcher Sling (`supply+1`) | aid 4, assault 4, stealth 2 |
| `duelist` "Trench Raider" | Trench Club & Knife · Webley · Mills No.5 · Smoke Bombs (G: Luger/Stiel) | Knuckle Duster (`melee+1`) / Raid Smoke (`stealth+1`) | melee 4, assault 4, stealth 2 |

**Co-op verbs/fallbacks (8 crew tasks, fast / generic):** hold lane
overwatch (6 s / 14 s field rifle team), pick MG/sentry (5 s / 16 s
field scoped rifle), clear trench node (8 s / 14 s baseline rifle+bayonet),
cut wire/bomb dugout (5 s / 14 s field cutters/charge), recon/mark route
(6 s / 16 s naked eye + crawl), call fire/report (4 s / 14 s strongpoint
crank telephone), revive/treat (4 s / 18 s aid post dressing; no
self-revive), resupply (6 s / 12 s ammo crate).

**Illustrative merc cards (from prototype model; `Ingrid Rourke "Nobby"` is
the seed-1916 founder):**

```text
Ingrid Rourke "Nobby" — Sapper / Trench Bomber [Issue, WW1]
  Traits: Field Wise (breach 12%, stealth 8%, recon 5% better)
          Iron Gut (overwatch 10%, formation/shield in melee eras)
  Kit (British): SMLE No.1 MkIII | Mills No.5 | Wire Cutters | Demolition Satchel
  Kit (German):  Gewehr 98 | Stielhandgranate M1917 | Wire Cutters | Demolition Satchel
  Mods: Signal Whistle (starting roll) | Wear 0, 0 contracts (record fields illustrative)
  Visual: Khaki 1902 service dress; Brodie Mk I with scrim net; Divisional patch
```

```text
Illustrative developed medic (Veteran, WW1 / Stretcher-Bearer)
  Traits: Strong Back (armor/load 12%, supply 8%) · Hard of Hearing (-signal/-recon)
  Kit (British): SMLE | Webley Mk VI | First Aid Satchel | Smoke Bombs | Extra Dressings
  Mods: Field Dressing (care family) | Visual: khaki service dress, Brodie, aid satchel
```

(Draft output is deterministic per `(company_seed, cycle, nonce, era_id)`;
see prototype and section 8.)

**Visual/identity:** side uniform/headgear/palette/insignia from manifest
(craft already committed for British/German showroom: see
`docs/lookdev/CHARACTERS_LAB.md`); kit visual fields are primary item label,
support item labels, satchel/tools attachments, tier trim (Issued/Veteran/
Signature). Personal look fields (skin, age, build, facial hair) come from
the person and are side-independent; origin never selects the uniform.
**Enemy/variety needs:** riflemen, bombers, MG teams, snipers, officers
(already in `enemies.json`), dugout/strongpoint garrisons, wire/MG nests;
enemy variety stresses overwatch/precision, breach, and aid.
**Assets/CC0:** current WW1 slice has SMLE/G98/Mills/Brodie/Stahlhelm
authored; other items (Lewis, MG08, Webley, Luger, bayonet, club, satchel
props) reuse the same Blender/MPFB2 pipeline and provenance rules; scoped
SMLE/G98 variant is a nice later data/asset add rather than a slice blocker.

### 4.2 Medieval Siege / Field — melee-heavy (1346, Crown Host / Free Cantons)

**Era rules:** shield wall/pike-hedge formation, reach, armour burden,
stamina/weapon care, bows/crossbows/javelins/slings as support; no player
firearms (`black_powder: "siege_only"` — enemy bombard/handgonne objective
threat only); close objectives are gates, breaches, courtyards, bridges and
river crossings; `shield`/`reach`/`formation` ratings feed the medieval era
rules module (cover/formation/first-strike/stamina bands, section 3.2).

**9 patterns (Issue kit; Crown Host / Free Cantons):**

| Pattern (label) | Issue kit (Crown / Free Cantons) | Veteran / Signature adds | Core verbs |
|---|---|---|---|
| `line` "Man-at-Arms" | Arming Sword · Spear · Target Shield · Gambeson (FC: Falchion · Spear · Target Shield · Gambeson) | Oiled Edge (`melee+1`) / Veteran's Pennant (`formation+1`) | melee 6, assault 4, reach 3, formation 2 |
| `shield_anchor` "Shield-bearer" | Kite Shield · Arming Sword · Mail Shirt · Spear (FC: Heater Shield · Falchion · Mail · Spear) | Shield Straps (`shield+1`) / Tower Pavise Brace (`formation+1`) | shield 4, formation 2, armor 5, melee 5, assault 3, reach 3 |
| `reach` "Halberdier / Billman" | Bill · Gambeson · Dagger (FC: Halberd · Gambeson · Dagger) | Honed Bill (`reach+1`) / Hooked Polearm (`melee+1`) | reach 4, melee 5, assault 2, armor 3 |
| `marksman` "Longbowman / Crossbowman" | Longbow · Quiver & Bowstrings · Dagger · Gambeson (FC: Crossbow · Bolt Case & Cranequin · Dagger · Gambeson) | Bodkin Heads (`precision+1`) / Yew Stave (`supply+1`) | precision 4, overwatch 3/2, melee 2, armor 3, supply 2 |
| `skirmisher` "Skirmisher" | Javelins · Buckler · Dagger · Hooded Cloak & Trailcraft (FC: Sling & Stones · Buckler · Dagger · Cloak) | Scout Map (`recon+1`) / Barbed Javelins (`precision+1`) | precision 2, assault 2/1, shield 2, melee 4, stealth 3, recon 3 |
| `sapper` "Pioneer" | Pioneer Axe · Mining Pick · Firepot & Pitch · Gambeson | Spare Pick (`breach+1`) / Pitch Bucket (`assault+1`) | breach 8, melee 2, assault 2, armor 3 |
| `signaller` "Horn-blower / Herald" | Signal Horn · Herald's Banner · Arming Sword/Falchion · Gambeson | Brass Horn (`signal+1`) / Herald's Tabard (`formation+1`) | signal 6, formation 5, melee 3, assault 2, armor 3 |
| `medic` "Barber-Surgeon" | Surgeon's Kit · Linen Bandages · Dagger · Gambeson | Extra Linen (`aid+1`) / Herb Pouch (`supply+1`) | aid 5, melee 2, armor 3 |
| `duelist` "Duelist / Bodyguard" | Longsword · Buckler · Mail Shirt · Dagger (FC: Bastard Sword · Buckler · Mail · Dagger) | Whetstone (`melee+1`) / Parrying Dagger (`shield+1`) | melee 5, assault 2, shield 2, armor 4 |

**Co-op verbs/fallbacks (9 tasks):** hold formation/shield wall (6 s / 14 s
brace spear & prop), storm breach (8 s / 14 s baseline weapon), break
pike/spear wall (6 s / 16 s field bill hooks), loose volley/cover crossing
(6 s / 16 s field bow stand), sap gate/fire bridge (6 s / 18 s field
axe+pitch), scout wall/path (6 s / 18 s local guide/night crawl), sound
horn/send runner (4 s / 16 s gate horn/runner), bind wounds (4 s / 18 s
surgeon tent linen), bring quivers/water (8 s / 14 s field store).

**Example merc cards:**

```text
Isolde Hawke "Rook" — Horn-blower / Herald [Household, Medieval, seed-1916 cycle 1]
  Traits: Gentle Hands (aid 18%) · Iron Gut (overwatch/formation/shield)
  Kit (Crown Host): Signal Horn | Herald's Banner | Arming Sword | Gambeson | Brass Horn | Herald's Tabard
  Kit (Free Cantons): Signal Horn | Herald's Banner | Falchion | Gambeson | Brass Horn | Herald's Tabard
  Mods (illustrative): Brass Call (signal+15%) | Sapper's Gloves (breach+15%, stealth+8%)
  Visual: Gambeson under livery coat, mail; kettle helm/bascinet; madder/undyed wool; house badge
```

```text
Illustrative Shield-bearer (Retinue, Medieval)
  Traits: Strong Back (armor+12%, supply+8%) · Loud-Footed (stealth-20%, recon-10%)
  Kit (Crown Host): Kite Shield | Arming Sword | Mail Shirt | Spear | Shield Straps
  Role label: Shield-bearer · fast hold_formation & assault_point; weak scout
```

**Visual/identity:** per-side uniform text and palette (livery coat/mail vs
brigandine/sallet, madder vs town blue), tier trim (Levy/Retinue/Household),
weapon/shield/armour silhouette fields (shield shape, helm, primary polearm
or bow). **Enemy/variety needs:** shield infantry, pike/spear blocks,
crossbow/longbow detachments, sappers with firepots, gate garrisons,
mounted sally (if era extension added later), enemy siege engine as
objective. **Assets/art dependency (big):** no realistic CC0 medieval
soldier/weapon sets are in the repo today; requires the same authored
MPFB2/Blender pipeline + CC0 PBR sources (leather, wool, mail/plate, wood) and
provenance manifests; epic art cost (weeks per kit/faction), not part of
WW1 slice. Never ship tinted WW1/placeholder meshes as production era art.

### 4.3 Pike & Shot — mixed black-powder (1622, Tercio / Brigade)

**Era rules:** matchlock/wheel-lock firearms with long reload, smoke and
close-range vulnerability; pike hedges anchor formation/anti-cavalry; side
sword/target/pistol for the press; petard/spade/axe for siege gates; drum and
colours for command; partial armour (morion/breastplate); heavier than
medieval at range, far weaker in melee than a pike block or targeteer.
`black_powder: "issue"`, but fire is slow and punished when caught reloading.

**8 patterns (Issue kit; both sides share item ids with different visual
identity; Tercio crimson sash / Brigade orange sash):**

| Pattern (label) | Issue kit (Tercio / Brigade) | Veteran / Signature adds | Core verbs |
|---|---|---|---|
| `line` "Musketeer" | Matchlock Musket · Musket Rest · Side Sword · Bandolier & Powder Flasks | Powder Flask (`supply+1`) / Drill Manual (`overwatch+1`) | precision 4, overwatch 3, assault 3, melee 3, supply 2 |
| `shield_anchor` "Pike Guard" | Pike · Morion · Breastplate · Side Sword | Pike Straps (`formation+1`) / Forged Pike Head (`reach+1`) | reach 4, formation 3, melee 5, assault 3, armor 5 |
| `marksman` "Marksman / Caliver" | Caliver · Musket Rest · Side Sword · Powder Horn | Match Cord (`precision+1`) / Rest Hook (`overwatch+1`) | precision 4, overwatch 4, assault 3, melee 3 |
| `skirmisher` "Forlorn Hope / Light Shot" | Caliver · Side Sword · Target/Buckler · Light Order (no armour) | Forlorn Gear (`stealth+1`) / Fine Light-Shot Powder (`precision+1`) | precision 3, overwatch 4, assault 3, melee 3, shield 2, stealth 3, recon 3 |
| `sapper` "Petardier" | Petard · Entrenching Spade · Boarding Axe · Side Sword | Spare Fuse (`breach+1`) / Spare Tools (`supply+1`) | breach 8, melee 4, assault 2 |
| `signaller` "Ensign / Drummer" | Company Colours · Side Drum · Side Sword · Wheel-lock Pistol | Spare Drum (`signal+1`) / Ensign's Gloves (`formation+1`) | signal 7, formation 5, melee 4, assault 3 |
| `medic` "Barber-Surgeon" | Surgeon's Chest · Lint & Bandages · Side Sword · Wheel-lock Pistol | Extra Linen (`aid+1`) / Laudanum (`supply+1`) | aid 5, melee 4, assault 3 |
| `duelist` "Targeteer / Swordsman" | Broadsword · Target/Buckler · Breastplate · Wheel-lock Pistol | Whetstone (`melee+1`) / Parrying Dagger (`shield+1`) | melee 5, assault 3, shield 2, armor 3 |

**Co-op verbs/fallbacks (8):** hold pike hedge (6 s / 14 s brace pikes &
ground), storm the line (8 s / 14 s baseline sword/shot), volley/overwatch
(5 s / 15 s field extra shot), petard the gate (6 s / 18 s field petard/
spade), scout approach (6 s / 18 s local guide light order), signal
colours/beat drum (4 s / 15 s field drum & banner), treat wounded (5 s / 18 s
surgeon tent chest), bring powder & shot (8 s / 14 s powder cart).

**Example merc card:**

```text
Bastian Mercer "Sour" — Pike Guard [Private Purchase, Pike & Shot, seed-1916 cycle 2]
  Traits: Quick Hands (melee 10%, supply 8%) · Iron Gut (overwatch/formation/shield)
  Kit (Tercio): Pike | Morion | Breastplate | Side Sword | Pike Straps | Forged Pike Head
  Kit (Brigade): same items, Brigade ribbon/orange sash visual
  Mods (illustrative): Gauntlet Grip (melee+12%, overwatch+6%) | Surgeon's Apron (aid+15%)
  Role label: Pike Guard · hold_formation / break_formation specialist; slow in the press
```

**Visual/identity:** tercio "Doublet and breeches, buff coat; Morion; drab/
crimson sash; Tercio sash"; brigade "Lined coat and leather jerkin;
Morion/pot helmet; drab/orange sash; Brigade ribbon"; tier trim Rookie/Old
Hand/Private Purchase. **Enemy/variety needs:** pike blocks, musketeer
volleys, forlorn hope, petard teams, cavalry sally (era extension if added),
enemy colours/drummer, smoke/misfire events. **Assets/CC0:** full authored
character/weapon set needed (matchlock/caliver/pike/morion/breastplate/
colours/drum/petard), CC0 PBR materials for wool/leather/steel/wood, same
provenance rules; not part of WW1 slice.

### 4.4 Modern Urban — ranged-heavy contrast (2014, Civic Guard / Dock Militia)

**Era rules:** carbines/DMR/SAW/SMG/shotgun/pistol, plate carriers,
ballistic shield, optics, radios, IFAK, breaching charges, smoke/flashbangs,
recon drone; short engagement ranges, rooms/streets, radio/call-support and
casevac; melee is knife/pistol/buttstock last resort; heavy armour/shield
slows movement; no mounted/cavalry pattern. Included as a second firearms
archetype to prove the grammar is not a WW1 one-off and to exercise modern
co-op verbs (radio/medic/breacher/optics).

**8 patterns (Issue kit; both sides same item ids, different visual
identity grey/navy vs navy/olive):**

| Pattern (label) | Issue kit | Veteran / Signature adds | Core verbs |
|---|---|---|---|
| `line` "Rifleman" | Service Carbine · Service Pistol · Plate Carrier & Plates · Combat Knife · Smoke Grenades | Magazine Pouches (`supply+1`) / Rifle Sling & Light (`overwatch+1`) | assault 5, overwatch 3, precision 2, melee 3, armor 3, stealth 4 |
| `marksman` "Squad Marksman" | DMR · Service Pistol · Optics & Rangefinder · Smoke Grenades | Match Ammo (`precision+1`) / Spotter Scope (`recon+1`) | precision 6, assault 3, melee 2, recon 4, stealth 3 |
| `heavy` "Support Gunner" | Squad Automatic Weapon · Pistol · Plate Carrier · Ammo Pouches | Spare Barrel (`supply+1`) / Bipod Brace (`overwatch+1`) | overwatch 5, assault 3, armor 3, supply 2 |
| `skirmisher` "Scout / Recon" | Service Carbine · Pistol · Optics & Rangefinder · Smoke Grenades | Scout Pack (`recon+1`) / Ghillie Net (`stealth+1`) | assault 5, overwatch 3, precision 3, recon 4, stealth 3 |
| `sapper` "Breacher / Engineer" | Breaching Shotgun · Breaching Charge · Pry Bar & Cutters · Flashbangs | Extra Charge (`breach+1`) / Tool Roll (`supply+1`) | breach 8, assault 4, melee 3, stealth 1 |
| `signaller` "Radio Operator" | Service Carbine · Pistol · Squad Radio · Optics & Rangefinder | Spare Battery (`signal+1`) / Relay Antenna (`recon+1`) | signal 4, assault 5, recon 3 |
| `medic` "Combat Medic" | Service Carbine · Pistol · IFAK & Trauma Kit · Smoke Grenades | Extra IFAK (`aid+1`) / Triage Tags (`supply+1`) | aid 4, assault 5, stealth 3 |
| `duelist` "CQB Assault" | Compact SMG · Pistol · Ballistic Shield · Plate Carrier · Combat Knife | Breacher Gloves (`melee+1`) / Ballistic Visor (`armor+1`) | assault 5, melee 4, shield 4, formation 2, armor 4 |

**Co-op verbs/fallbacks (8):** cover lane/intersection (6 s / 14 s field
rifle team), overwatch/pick target (5 s / 15 s field marksman rifle), clear
a room (8 s / 14 s baseline carbine+pistol), breach door/wall (6 s / 17 s
field breaching kit), recon the block (6 s / 16 s local guide/corner peek),
radio support (4 s / 15 s handheld radio), treat casualty (4 s / 16 s
ambulance aid pack), resupply ammo (8 s / 13 s field ammo case).

**Example merc card:**

```text
Cassian Draven "Moss" — Squad Marksman [Standard, Modern Urban, seed-1916 cycle 3]
  Traits: Keen Eye (precision+8%, recon+15%) · Hard of Hearing (-signal/-recon)
  Kit (Civic Guard): DMR | Service Pistol | Optics & Rangefinder | Smoke Grenades
  Kit (Dock Militia): same items; dock workwear/ballistic bump helmet/navy/olive visual
  Mods (illustrative Veteran roll): Optic Zero (precision+15%) | Breacher's Gloves (breach+15%, stealth+8%)
  Visual: urban grey fatigues, plate carrier, helmet with visor, Civic Guard patch
```

**Visual/identity:** per-side uniform text, palette (grey/navy vs navy/
olive), insignia; tier trim Standard/Seasoned/Custom; weapon/armour/shield/
radio/medical visual fields. **Enemy/variety needs:** gunmen in cover,
breachers, snipers, drone/radio-equipped leaders, hostage/casevac
objectives, armoured door/wall obstacles. **Assets/CC0:** modern weapons/
gear/plates/vehicles/urban kit need authored assets; CC0 provenance and
`$0` rules apply; no paid asset packs without approval; far future, not
WW1 slice.

### 4.5 Same recipe across four eras (prototype output summary)

`marksman` / `veteran` / mods `[sight, field]` / traits `[steady_nerves,
keen_eye]` resolves (from the self-check) to:

| Era / side | Concrete kit | Era-local mod labels |
|---|---|---|
| ww1 / british_commonwealth | SMLE No.1 MkIII · Webley Mk VI · Binoculars · Scrim Veil · Match-Grade Ammo | Sighting, Wire Gloves |
| ww1 / german_empire | Gewehr 98 · Luger P08 · Binoculars · Scrim Veil · Match-Grade Ammo | Sighting, Wire Gloves |
| medieval_field / crown_host | Longbow · Quiver & Bowstrings · Dagger · Gambeson · Bodkin Heads | Waxed Bowstring, Sapper's Gloves |
| medieval_field / free_cantons | Crossbow · Bolt Case & Cranequin · Dagger · Gambeson · Bodkin Heads | Waxed Bowstring, Sapper's Gloves |
| pike_shot / tercio & brigade | Caliver · Musket Rest · Side Sword · Powder Horn · Match Cord | Match Cord & Rest, Petard Gloves |
| modern_urban / civic_guard & dock_militia | Designated Marksman Rifle · Service Pistol · Optics & Rangefinder · Smoke Grenades · Match Ammo | Optic Zero, Breacher's Gloves |

Zero item ids are shared across eras; every resolved kit is side-legal and
core-valid.

---

## 5. Recruitment quality/rarity + kit tier interplay

Sibling owns exact trait counts, draft price/notice cost, ledger numbers and
rarity/quality math. This section fixes only the **kit side** contract so
free candidates stay playable and spending money never buys an exclusive
verb or a power tier that trivializes free mercs.

**Candidate quality model (proposal):**

| Aspect | Free draft | Paid specialist notice (spend currency, sibling sets price; prototype uses 25 once/cycle) |
|---|---|---|
| Count per cycle | 3 candidates from active era | Redraw/boosted draft or 3 candidates; sibling decides exact UX; prototype models a 2-candidate paid redraw after free draft |
| Patterns | 3 distinct era-supported patterns, random | One candidate **guaranteed to player-chosen pattern** (from era-supported list); remaining distinct |
| Kit tier weights | Issue 60% / Veteran 32% / Signature 8% | Issue 20% / Veteran 50% / Signature 30% (prototype defaults; tune via sibling) |
| Traits | 1 positive + 1 positive-or-flaw (55% positive second; sibling owns) | Same trait count and pools; no exclusive traits |
| Starting mods | 25% chance 1 mod family (sibling owns) | Same cap/rules; not directly purchasable |
| Floor guarantee | Every candidate has complete era/side-legal kit, core capabilities met, generic-fallback-complete | Same; paid never unlocks new verbs, patterns beyond supported list, extra mod slots or higher trait count |
| Roster/deploy | Fully deployable at Issue | No extra roster slots; no deploy advantage beyond kit/tier |

**Kit tiers (bounded):**

| Tier id | Era labels (WW1 / Medieval / Pike & Shot / Modern) | Meaning | Rules |
|---|---|---|---|
| `issue` | Issue / Levy / Rookie / Standard | Complete baseline kit | Core capabilities met; no upgrade items |
| `veteran` | Veteran / Retinue / Old Hand / Seasoned | +1 small bonded upgrade item (one capability +1) | Total capability sum >= Issue; no new verbs |
| `signature` | Signature / Household / Private Purchase / Custom | Veteran upgrade + a second distinct +1 capability upgrade (or signature item) | Validator: total sum <= Issue × 1.20 and any single capability <= Issue + 1 vs Issue; no core regression; item count 3-7 |

**Why this is fair:** paid notice raises the odds of Veteran/Signature and
lets the player choose a pattern for the team's coverage need; it does not
raise the ceiling (Signature is already possible from free draft at 8%, and
every tier remains within the 20%/+1 bound). Free and paid candidates share
the same pattern pool, trait cap and max-2 mods. No shop exists for gear,
mods, tiers or traits; the only currency spends are sibling-defined
(notice, treatment, gratuity, etc.).

**Power not creeping across eras:** capability ratings are era-local
normalized 0-6 scores, not shared absolute DPS/HP; each era manifest binds
its own items and enforces its own tier caps. A Signature merc in medieval is
not comparable in absolute power to a Signature merc in WW1 (different
runtime rules/era balance), and neither can bring items across eras. The
persistent advantages are person/traits/mod families/record, all bounded and
era-hook-validated.

**Dossier / recruit / co-op coverage display:**

- **Recruit/Draft card:** portrait + name/nickname + origin line; 2 trait
  chips with plain resolved text (show only active domains for active era);
  pattern label + tier pip (Issue/Veteran/Signature or era-local label);
  concrete kit preview for the active/default era+side (rendered note:
  "Signature kit renders per contract side"); starting mod chip if any;
  coverage summary (e.g. "fast: breach_obstacle" + generic fallbacks). No
  rarity color, no stat bars, no class, no signing fee.
- **Dossier/Section:** read-only kit preview for currently selected order's
  era+side; side toggle preview (British/German or Crown/Free Cantons);
  pattern label + tier label; capability chips/verb list resolved through
  era labels; wear/notches/scars; no equip/unequip buttons, no Armory tab.
- **Deploy/Section coverage board:** rows per era crew task with fastest
  carrier name(s) + fast time, generic fallback time/source, and advisory
  warning if no specialist (never blocking). No role slots/caps, no tier
  ranking, no "must bring healer". A separate compact "who brings what"
  grid lists each merc's pattern label + tier + 1-line capability summary.
- **Results/debrief:** outcome/person first, then ledger; Section Work
  credits keyed by crew task from co-op spike; no XP/levels.

---

## 6. Data schema / architecture / UI impact

### 6.1 New/changed files

| Path | Purpose | Notes |
|---|---|---|
| `game/data/kit_patterns.json` (new, shared) | Universal capabilities, patterns, mod families, crew-task templates | `janus-kit-patterns-v1`; no era ids/copy/items |
| `game/data/company_traits.json` (new or extended, shared) | Universal traits as capability modifiers/grants + labels/kind | Sibling owns count/odds; `janus-company-traits-v1` |
| `game/data/eras/<era_id>/kit_<era>.json` (new; WW1 first as `game/data/ww1/kit_ww1.json` in flat layout or era-pack path) | Era kit manifest: supported patterns, labels, per-side/tier bindings, items+capability ratings, mod bindings, crew tasks, visual identity, tier labels, balance policy | `janus-era-kit-v1`; delete role/class/kit arrays from `roles_ww1.json` once migrated |
| `game/data/era_profiles.json` | Add `content.catalogs.kit` + `content.catalogs.kit_patterns`; add files to `runtime.preload.content`; update `save.expected_schema` with sibling v4 if adopted | No era ids in shared consumers; synthetic fixture gets a synthetic kit catalog |
| `game/data/ww1/roles_ww1.json` | Remove `roles` blocks/capacity/class_type/kit/kit_by_side/primary_by_side/role_classes/class_sides_primary; keep `weapon_actions` until moved to weapons/era rules data | Role labels now come from `kit_ww1.json` pattern labels; no duplicate tables |
| `game/data/weapons.json` | Keep weapon stats/actions; add `kit_item` mapping/capabilities in `kit_ww1.json` referencing existing weapon ids (no duplicate weapon stats) | Scoped SMLE/G98 variant optional later data+asset |
| `game/data/ww1/identity_ww1.json` | Replace `class_gear_variants`, `class_model_variants`, `class_role_titles`, `class_accents` with side `visual_identity`/look pools; remove origin→uniform coupling | Shared identity uses person look + manifest side visual |
| `game/src/core/kit.py` (new pure Python) + `game/src/rules/kit_rules.gd` (new GDScript) | Load/validate manifests and recipes; resolve kit; derive labels/coverage; apply traits/mods; tier power checks | Stdlib only; deterministic; catalogs passed as dicts |
| `game/src/core/roster.py`, `company.py`/new, GDScript `mercenary_data.gd`, `game_state.gd` | Merc kit recipe fields; no class/rarity/level/equipment; draft uses manifest patterns/tiers | Per sibling personal-merc spike; coordinate edits |
| `game/src/content/loaders.py`, `ww1_validation.py`, `validate_content.py`, GDScript content service | Validate kit patterns/era manifest/cross-era/side/black_powder/tier caps/crew fallbacks/trait-mod domains; synthetic era fixture tests | `python tools/dev.py verify` gate |
| `game/src/rules/era_registry.gd` / `era_profiles.py` | Kit/pattern catalog accessors via profile paths; loading plan includes kit manifest | Synthetic era tests prove no WW1 hardcodes |
| `game/src/net/session_net.gd` + protocol | Registration carries per-peer recipe/trait ids or resolved snapshot; host re-resolves/validates against era+side manifest; protocol bump | With sibling personal-merc/co-op spikes; round-trip + ENet smokes |
| `game/src/ui/hub.gd`/`lobby_panel.gd`/dossier/recruit components + `mercenary_model_preview.gd`/character library | Dossier/kit preview, draft cards, coverage board, tier labels, no Armory/equip | Full UI re-theme after Gate 1; read tokens/labels via era registry |
| Tests/fixtures (new) | Python `test_kit_patterns.py`, `test_era_kit_manifest.py`, synthetic-era kit test; GDScript `kit_rules_test.gd`, parity fixture `game/tests/parity/era_kit_cases.json`; UI coverage/dossier tests | 95% branch coverage over `game/src`; no production placeholder data |
| `tools/spikes/era_kit_families_prototype.py` | Spike prototype only (this branch) | Not imported by `game/src` |

### 6.2 Python/GDScript rules parity and validation

- Both languages implement the same pure functions on plain dict/JSON
  catalogs: `validate_patterns`, `validate_era_kit_manifest`,
  `validate_recipe`, `resolve_kit`, `resolve_candidate_preview`,
  `derive_active_trait_domains`, `coverage_board`, `tier_power_delta`.
- Deterministic parity fixture cases: resolve `marksman/veteran/[sight,field]`
  in all 4 eras × sides; side substitution; core_any pass/fail; tier cap
  pass/fail; cross-era/wrong-side item reject; recipe with concrete id
  reject; black_powder policy reject; trait grant `stretcher_bearer`; active
  domain masking; mod labels per era; coverage board specialist vs generic;
  tier budget boundaries (exact 20% and +1).
- Host authority: contract era/side + manifest are host-authoritative;
  host validates every peer snapshot (recipe/traits/mods -> resolved items)
  and computes capabilities; client preview is local UX only. No new runtime
  dependencies, no paid services, local saves only, `$0` recurring.
- Coverage gate >=95% over `game/src`; new `kit.py` branches need unit,
  negative and synthetic-era tests.

### 6.3 Content / era profile / drop-in checklist updates

Add to `MULTI_ERA_DROP_IN_GUIDE.md` checklist (new "Kit Manifest" step):

1. Era profile adds `content.catalogs.kit` (and shared
   `kit_patterns`/`company_traits` paths if not loader defaults) and lists
   them in `runtime.preload.content`.
2. Era kit manifest declares `supported_patterns` (subset of universal + any
   explicit era extensions), `pattern_bindings` for every supported pattern ×
   player side × all 3 tiers (or declared era tier variant mapping), items
   with `era_id`/sides/capability ratings, all 6 mod-family bindings, crew
   tasks with generic fallbacks/sources, visual identity per side, tier
   labels, balance policy, `black_powder` policy.
3. Verify pattern core contracts, tier power caps, cross-era/wrong-side
   rejection, no firearm items in pre-gunpowder eras, every trait/mod family
   hooked in `trait_domains`, every required task generic-solvable, and
   synthetic second-era kit resolution test in Python + GDScript.
4. Shared UI uses era-local pattern/tier/task labels and tokens; never
   hardcodes WW1 pattern labels/items/era ids; Item visuals come from profile
   asset roots/manifests with provenance.
5. New era's runtime/art/audio assets and CC0/PD provenance are still
   required for actual gameplay; a kit manifest alone is data only and must
   not be registered as a fake production era before its runtime/assets pass
   gates.

### 6.4 UI impact (shared shell)

- **Dossier/Section (read-only):** era-local pattern label + tier label +
  concrete kit preview for selected order era/side (side toggle), capability/
  verb chips in era language ("Overwatch", "Breach", "Shield wall"), active
  trait/mod sentence, look/uniform fields, wear/scars/record. No equip,
  unequip, armory, shop, or loadout editor.
- **Draft/Recruit:** candidate card as above; paid notice action (sibling
  pricing/label) clearly states it improves tier odds and lets you pick a
  pattern, not gear/verbs; free floor always visible.
- **Deploy/Section coverage board:** per-task rows from `coverage_board` with
  fastest carriers + fast/generic times + advisory warning; no locks/caps;
  responsive text density; keyboard/focus order; data-driven verb labels/
  glyphs from era profile/kit manifest.
- **Results:** shows per-person kit loss/return (pattern label + era-local
  item names), Section Work credits from co-op spike; no XP/LV.
- **Era theme:** new manifest label keys (pattern labels, tier labels, task
  labels) supplied by era data; shared UI never branches on era id; synthetic
  era fixture renders with non-WW1 labels/items.

### 6.5 Delete / simplify from current `roles_ww1.json` / weapons / roles code

| Current thing | Action |
|---|---|
| `roles_ww1.json` `roles` blocks (`label`, `capacity`, `primary_by_side`, `weapons`, `kit`, `kit_by_side`, `revive`, `wire_cut_multiplier`, `solo_action_multiplier`, `class_type`) | Delete/replace with `kit_ww1.json` pattern bindings, capability ratings, crew tasks. Keep `weapon_actions` timing as era weapons/rules data. |
| `roles_ww1.json` `role_classes`, `class_sides_primary` | Delete; patterns/labels come from universal patterns + era manifest. |
| `weapons.json` `roles` arrays / role references | Remove role coupling; capabilities live in kit item metadata referencing weapon ids. Keep weapon stats/actions untouched. |
| `identity_ww1.json` `class_gear_variants`, `class_model_variants`, `class_role_titles`, `class_accents` | Replace with `visual_identity` per side + person look fields; visual attachments come from resolved kit item list; no class model variants. |
| `core/roster.py`/`progression.py`, GDScript `roster_rules.gd`/`mercenary_data.gd`/`content_service.gd` role/class/rarity/capacity maps | Remove per sibling personal-merc spike: merc stores kit recipe + tier + mods/traits; content service loads kit manifests via era registry; no `ROLE_TO_CLASS`, `CLASS_CAPACITY`, `get_weapon_for_class`, `kit_by_side` runtime lookups. |
| `ww1_validation.py` role/capacity/kit checks | Replace with kit manifest validation and negative tests; update `ww1_standards.json`/docs if they list four roles as classes (they become derived pattern labels, 8 WW1 patterns or a documented slice subset). |
| UI `armory` equip/unequip code, class chips/accents, role/class references in `hub.gd`, `mercenary_model_preview.gd`, `ww1_character_library.gd`, tests | Delete/replace with dossier kit preview + coverage board; rewrite class/role assertions; keep text density/accessibility/focus tests. |
| Previous Hunter prototype `kit_families.json` 13-family design | Do not implement; replaced by `kit_patterns.json` + era kit manifests. |

### 6.6 Implementation slices, effort and risks

| Slice | Scope | Estimate | Dependencies / risk |
|---|---|---:|---|
| 0. Decisions | Confirm section 7 defaults with user/siblings (pattern list, tiers, black powder, free/paid boundary, mounted deferral) | 0.5 d | Blocks schema freeze |
| 1. Grammar + rules + validation + parity | `kit_patterns.json`, `company_traits.json` mod/trait domains, `core/kit.py`, GDScript `kit_rules.gd`, loaders/validators, synthetic era kit fixture, parity fixture, unit/negative tests (95% coverage) | 2-4 d | Low; pure rules/data only, no runtime/asset dependency; coordinate with sibling trait catalog/save fields |
| 2. WW1 kit manifest + delete role/class mappings | `kit_ww1.json` (8 patterns, items referencing existing weapons/kit props, 8 crew tasks, visual identity), remove `roles_ww1.json` role blocks/class maps, update `identity_ww1.json`, `era_profiles.json` catalog/preload, `ww1_validation.py`, content tests | 1-2 d | Medium; touches tests/content; no new art needed for slice 1 (scoped rifle is optional future item) |
| 3. UI dossier/draft/coverage board | Read-only kit preview, draft cards with pattern/tier/traits, coverage strip using era labels/glyphs, remove Armory/equip/class chips, rewrite UI tests | 3-5 d | After Gate 1 Look-Dev sign-off; coordinate in-flight mission-flow/UI streams; text-density/accessibility risk |
| 4. Runtime + co-op/network hooks | Resolved kit snapshot drives primary weapon/verb hooks in trench runtime; host recipe re-resolution/validation; protocol bump; per-peer snapshot tests + ENet smoke; results kit loss/return display | 2-4 d | Medium-high; coordinate sibling personal-merc + co-op spikes and trench runtime; protocol churn |
| 5. Future era packs (medieval/pike/modern) | Era rules modules + manifests + runtime scenes + authored assets/audio/provenance + tuning; each is a multi-week art/content project | not in WW1 slice | High art/audio/runtime cost; do not start before WW1 slice/gates; synthetic test era only until real pack exists |
| **Total core kit layer** | Slices 0-4 | **~8-15 engineer-days** beyond sibling personal-merc/co-op work | `$0` recurring; no art dependency for rules/UI; CC0/PD governance holds |

**Risks & mitigations:**

- *Over-abstraction / capability soup:* freeze 10 patterns, 14 caps, 6 mod
  families, 8-9 tasks per era; ship only WW1 patterns in the first slice;
  validate core contracts and keep era rules modules thin; review text
  labels with players ("does Shield-bearer read instantly?").
- *Dead trait/mod effects across eras:* `trait_domains` validation + active
  domain UI masking; cut any trait/mod family that fails in an era or narrow
  its domains; no hidden global hook tables.
- *Tier/pay-to-win perception:* bounded tier deltas (+20% sum/+1 cap/no new
  verbs), free draft always complete and 8% signature odds, paid notice
  guarantees choice/odds not exclusive kit; sibling owns prices; add a
  fairness test asserting free candidates never lack core verbs/tasks and
  paid never exceeds caps.
- *Melee/ranged balance feel:* ratings are inputs to era rules; prototype
  verifies coverage/fallback structure, not fun/balance. Playtest medieval
  melee formulas separately when an era pack is real; keep values in data;
  avoid hard immunities.
- *UI becomes class role queue:* coverage board advisory only, no caps/locks
  or tier ranking; show generic fallback always; hide warning count from
  deploy gating.
- *Art/assets for non-WW1 eras:* massive cost (characters, weapons, armour,
  siege props, urban kit, audio). Explicitly unfunded/unscheduled here; keep
  `$0` CC0/PD provenance and Gates; do not fake eras with tinted placeholders.
- *Save/protocol churn:* fresh playtest save (no migration); recipe shape
  versioned in schema; host validates resolved snapshot; coordinate protocol
  bump with sibling spikes to avoid double bumps.
- *Coverage/test churn:* many existing tests assert roles/classes/armory;
  rewrite alongside slices 2-3; keep branch coverage >=95% by adding kit
  negative tests.

---

## 7. Alternatives / tradeoffs evaluated + decisions needed

### 7.1 Alternatives

| Decision area | Recommended | Alternatives evaluated | Why recommended / rejected |
|---|---|---|---|
| Kit model | **Universal pattern + capability ratings + era manifest binding** | (a) keep 4-slot/13-family recipe (rejected: firearm-centric filler, no shield/armor/reach/tier); (b) editable open loadout from own locker (reintroduces admin chore/comparison); (c) per-era concrete kit snapshots owned by merc (safe but lazy-state/confusing "why do I own a bow?"); (d) universal temporal items (violates gun-to-sword rule) | Pattern+manifest is simplest state with structural tech isolation and era-local concrete kits; prototype proves 4-era resolution with zero cross-era ids. |
| Slots | **No fixed slots; era binding lists 3-7 items with main arm first; slot_role hints display-only** | 4 fixed slots (too rigid; needs sidearm/gear even when silly); pattern-specific slots (complexity; per-era schema branches) | Readability comes from item order/labels and pattern label, not fixed slot names. |
| Pattern count | **10 universal patterns, era-supported subset + explicit era extensions** | 6 (WW1-only, misses scout/raider/shield/duelist/reach); 14+ (more coverage but pattern soup and balance matrix); mounted as universal (needs mount runtime/assets; defer) | 10 covers WW1 + medieval/pike/modern roles; availability subset lets medieval omit Heavy, pike-shot omit Reach/Heavy, etc.; mounted/cavalry stays era-local extension until runtime exists. |
| Capability vocabulary | **14 canonical capabilities + era-local labels; crew tasks bind capability sets/thresholds** | Per-era free-form verb tables (divergence, no cross-era validation); one verb = one capability (too many); hard role permissions (classes) | 14 is small enough for coverage/trait domains; generic fallback always present; soft labels derived. |
| Traits | **Immutable capability-domain modifiers + grants; era-hook validation** | WW1-specific trait effects (dead in melee era); trait = class perk (exclusive powers); no traits (loses personality) | Domain traits translate cleanly; grant (Stretcher-Bearer aid) preserves iconic capability; values small. |
| Mods | **6 universal mod families, era-local labels/visuals, max 2, earned & lost** | Fixed concrete mods e.g. "Light Trigger" (dead on sword); per-era random mods (state explosion); gear attachments purchased (shop) | Families keep one recipe across eras; cap/state matches Hunter spike. |
| Kit tiers | **3 bounded tiers Issue/Veteran/Signature (era-local labels), <=+20% sum, <=+1 per cap, no new verbs** | No tiers (paid candidates feel pointless); unbounded rarity tiers/gacha (pay-to-win/power creep); 5 tiers (complexity) | Bounded tiers give recruit quality meaning while protecting fairness and cross-era neutrality. |
| Free vs paid | **Free draft complete (Issue+), paid notice guarantees pattern + better tier odds, same caps; no gear shop** | Paid exclusive patterns/traits/verbs (rejected pay-to-win); unlimited free rerolls (slot machine); paid kits/mods directly (shop) | Satisfies user's free floor + spend desire without breaking fairness; exact price/trait counts sibling-owned. |
| Melee-era firearms | **No player firearms in medieval (`black_powder: "siege_only"` enemy/objective only); matchlock/wheel-lock issue in pike-shot** | Rare handgonne player kit (breaks "gun to sword" promise and silhouette/era balance); no black powder even as enemy (loses siege flavor) | Structural purity in medieval; pike-shot is the transition era; blackpowder policy validated. |
| Armor/shield mechanics | **Capability ratings feeding era rules cover/soak/stamina bands; no hard immunity/rock-paper** | Hard immunity (shield blocks all arrows; guns always beat swords) — flat, exploitable, breaks co-op fallback; realistic locational armor (over-scoped) | Bands are tunable in pure rules, keep all patterns viable and solo fallbacks meaningful. |
| Solo melee fallback | **Same crew tasks with generic field-store/prop seconds + bracket-1 scaling; no self-revive** | Specialist-only locks (breaks solo); self-revive consumable (weakens permadeath) | Consistent with `d7858c2`; prototype asserts every era pattern solo-fallback complete. |
| Save/schema | **Universal recipe on merc; fresh playtest v4 no migration; host resolves** | Store concrete item ids (cross-era leak risk); store per-era snapshots (extra state); migration from v3 (unnecessary playtest burden) | Structural safety + simplicity; fresh start per instruction. |
| First slice scope | **Ship WW1 manifest + grammar; keep medieval/pike/modern as spike/design data only until real packs** | Build all four eras now (art/runtime months; gates not passed); build generic engine only without WW1 manifest (no proof) | Deliver WW1 slice value with tested grammar; synthetic era fixture proves drop-in seams; future eras get proper gates/assets. |

### 7.2 Decisions needed from the user (with recommended defaults)

| # | Decision | Recommended default | Impact if changed |
|---|---|---|---|
| 1 | Replace 4-slot/13-family recipe with **pattern + capability + era manifest** model? | **Yes.** Personal ownership/no stash/no concrete ids kept. | Keeping family slots keeps firearm-centric filler and needs separate melee slots anyway; editable loadout/shop rejected. |
| 2 | Universal pattern list & count | **Adopt the 10 patterns** (line, marksman, heavy, skirmisher, sapper, signaller, medic, shield_anchor, reach, duelist); mounted/cavalry deferred to era extensions; each era supports a declared subset. | Fewer patterns reduces role breadth/melee coverage; more adds matrix/soup; adding mounted now requires mount runtime/assets. |
| 3 | Capability vocabulary & crew-task model | **14 capabilities; per-era 8-9 crew tasks with mandatory generic fallbacks; soft labels only, no locks/caps.** | Per-era bespoke verb tables increase divergence; hard locks break solo/all-pattern teams. |
| 4 | Traits model | **Shared traits as capability-domain modifiers/grants; every trait must hook >=1 domain per era; show active domains only; trait count/odds sibling-owned.** | WW1-specific trait effects become dead in melee eras; more domains adds balance surface. |
| 5 | Mods model | **6 universal mod families bound per era (labels/visuals/effects); max 2; earned/lost; no shop.** | Concrete mods break melee; per-era random mods complicate save/UI. |
| 6 | Kit tiers and paid/free boundary | **3 bounded tiers (Issue/Veteran/Signature, era-local labels), <=+20% sum/<=+1 per cap/no new verbs; free draft complete; paid notice buys guaranteed pattern + better tier odds at sibling-set price; no gear/mod purchases.** | No tiers weakens paid value; unbounded tiers/traits create pay-to-win; direct gear purchase recreates disliked shop loop. |
| 7 | Melee-era firearms policy | **Medieval player kits have none; black powder appears only as enemy/objective siege prop (`siege_only`); pike-shot has slow issue matchlock/wheel-lock.** | Rare player handgonne option breaks the "no gun to sword fight" promise; omitting pike-shot guns loses transition era. |
| 8 | Armor/shield/melee rules ownership | **Era rules modules consume capability ratings with bounded cover/soak/stamina bands; no hard immunity; kit layer stores ratings only.** | Hard rock-paper immunities flatten co-op fallback and solo viability; putting formulas in shared kit layer forks eras. |
| 9 | WW1 slice pattern scope | **Ship 8 WW1 patterns (line, marksman, heavy, skirmisher, sapper, signaller, medic, duelist), 8 crew tasks; defer scoped SMLE/G98 asset and all non-WW1 era production packs.** | Including all 10/4 eras inflates slice/runtime/art massively; shipping fewer than 8 loses coverage/role breadth. |
| 10 | Do non-WW1 eras now? | **No production packs now**; keep prototype/design data and synthetic test-fixture kits; start a real era only with runtime+assets+provenance+gates. | Building medieval/pike/modern now is weeks-months of art/runtime per era and bypasses gates. |
| 11 | Save/model changes | **Fresh v4 company save; merc stores recipe/tier/mods/wear + traits; host validates resolved snapshot; protocol bump coordinated with sibling spikes.** | Storing concrete ids risks cross-era leaks; per-era snapshots add state; migrations add playtest burden. |
| 12 | Paid candidate fairness guardrail | **Hard validator: paid never exceeds free max trait count/mods/tier set; free candidate core/solo completeness test; no exclusives.** | Relaxing this risks pay-to-win and free-feels-bad; sibling economy must live with bounded tiers. |

---

## 8. Prototype, self-check evidence and honesty

**Prototype:** `tools/spikes/era_kit_families_prototype.py` (stdlib only, not
imported by `game/src`; deterministic splitmix64/FNV-based generation so
Python/GDScript parity is straightforward). It models universal capabilities/
patterns/traits/mod families, four era manifests (WW1, medieval, pike-shot,
modern), concrete item catalogs with side/era ownership, tier bindings with
validator caps, resolution with trait/mod application, coverage boards, free/
paid drafts and a deterministic campaign sample.

**Commands run locally (Windows, Python 3.13):**

```powershell
python -m py_compile tools/spikes/era_kit_families_prototype.py   # exit 0
python tools/spikes/era_kit_families_prototype.py                # self-check: PASS
```

**Self-check result (quoted from run):**

- Manifest validation: `ww1` 8 patterns / 35 items / 8 crew tasks;
  `medieval_field` 9 / 46 / 9; `pike_shot` 8 / 36 / 8; `modern_urban` 8 / 34 / 8.
- Same recipe (`marksman`, `veteran`, mods `[sight, field]`, traits
  `[steady_nerves, keen_eye]`) resolved across 4 eras × 2 sides = 8
  resolutions, zero cross-era/wrong-side items, 6 distinct concrete item sets
  (WW1 and medieval sides substitute items; pike-shot/modern sides share
  item ids with distinct side visual identity).
- Rejections verified: recipe concrete `items`, recipe `item_id`, unknown
  pattern, too many mods (>2), unknown mod, unknown trait, wrong era/side,
  pattern unavailable in era, wrong-side item binding, cross-era item
  binding, tier power cap breach, missing generic fallback, dead trait/mod
  domain.
- Trait grant verified: `stretcher_bearer` grants `aid >= 2.0` for a Line kit
  in all 4 eras.
- Every supported pattern in every era/side is solo-fallback complete: all
  crew tasks have positive generic seconds/source and every specialist path
  is faster than generic.
- Coverage boards (mixed 6-pattern section vs solo Line issue) improve at
  least 3 tasks per era; sample mixed results:
  - WW1: pick_target 16.0 s generic -> 5.0 s specialist; scout_route 16 -> 6;
    call_support 14 -> 4; treat_casualty 18 -> 4; resupply 12 -> 6.
  - Medieval: hold_formation 14 -> 6; cover_volley 16 -> 6; breach_obstacle
    18 -> 6; call_support 16 -> 4; treat_casualty 18 -> 4; resupply 14 -> 8;
    scout_route remains generic in the sampled mixed section without a
    Skirmisher (advisory warning, not a lock).
  - Pike-shot: hold_formation 14 -> 6; assault_point 14 -> 8; breach 18 -> 6;
    call_support 15 -> 4; treat 18 -> 5; cover_volley 5 both (solo Musketeer
    already qualifies).
  - Modern: pick_target 15 -> 5; breach 17 -> 6; call_support 15 -> 4;
    treat 16 -> 4; resupply 13 -> 8; solo already specialists on hold/assault/
    scout.
- Free draft determinism and paid notice: same inputs -> identical cards;
  3 distinct patterns in free drafts; paid notice guarantees the chosen
  pattern (`signaller` in the sample); same trait count/mods/tier set;
  identical candidate output across repeat runs.
- Campaign sample (seed 1916): 4 cycles across WW1 -> medieval -> pike-shot
  -> modern; deterministic; funds 120 -> 95 after one paid specialist notice
  (-25); founder `sapper/issue` resolves across all 4 eras/8 sides to:
  WW1 `SMLE | Mills | Wire Cutters | Demolition Satchel` (German
  counterpart), medieval `Pioneer Axe | Mining Pick | Firepot & Pitch |
  Gambeson`, pike-shot `Petard | Entrenching Spade | Boarding Axe | Side
  Sword`, modern `Breaching Shotgun | Breaching Charge | Pry Bar & Cutters |
  Flashbangs`. No item id leaks across eras.
- Output ends `self-check: PASS`.

**Honesty:**

- This is a design spike. No production `game/src`, `game/data`,
  `game/tests`, `site/` or `project.godot` files were changed. Nothing here is
  implemented; the current build still runs classes/rarity/XP/kit-slot
  prototype and current WW1 `roles_ww1.json`.
- The four era kits are spike/design examples; only WW1 corresponds to an
  existing active pack. Medieval/pike/modern are not production eras, have no
  runtime scenes/art/audio/provenance committed, and must not be described as
  implemented.
- Prototype models capability ratings, coverage timing and validation, not
  actual combat feel, animation, netcode, UI rendering or asset cost; balance
  numbers are placeholders for data-driven tuning.
- **Not run:** full pytest/GDScript suites, `dev.py verify/test/coverage`,
  Godot tests, ENet smokes, coverage gate (per spike instruction; no
  production code touched). When adopted, the normal gates, parity fixtures,
  synthetic-era tests, docs updates (`CURRENT_STATE.md`, `CHANGE_MAP.md`,
  design docs, drop-in guide) and context/invariant checks apply; the
  prototype is not a substitute.
