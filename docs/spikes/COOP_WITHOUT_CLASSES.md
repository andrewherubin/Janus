# Co-op Without Classes: Section Work, Soft Roles & Solo Parity

**Status:** Design spike / recommendation only. Nothing in this document is
implemented in `game/src/` or `game/data/`; the shipped playtest still runs
the four mapped classes (`vanguard/marksman/support/specialist` ->
`rifleman/sniper/signaller/bomber`), Support-only revive, fixed enemy counts
and single-player extraction. The only executable artifact is the
deterministic prototype `tools/spikes/coop_section_prototype.py`
(self-check passes; see section 5). Not promoted to `CURRENT_STATE.md`.
**Branch:** `spike/coop-without-classes` (based on `main` `dc996d9`), not
pushed, not merged.
**Date:** 2026-12-28
**Sibling spike:** individual ownership/economy/attachment is owned by
`docs/spikes/MERCENARY_SYSTEM_CRITIQUE.md` at commit `0481e6c` (not committed
on this branch). That spike proposes the person model (no levels/XP/classes/
rarity; named person + 2 traits + 4-slot kit + company locker/ledger +
`WOUNDED` + one draft cycle; kit-derived role labels; revive via first-aid
satchel or Stretcher-Bearer trait). This spike takes that person/kit model as
an input and owns the **team gameplay systems**: how 1-7 players in a
contract feel like a section instead of solo players sharing a lobby.
**Related:** `docs/context/INVARIANTS.md`, `docs/design/CORE_ROSTER.md`,
`CORE_PROGRESSION.md`, `CORE_CONTRACTS.md`, `CORE_MISSIONS.md`,
`CORE_NET.md`, `NEXT_ERA_CARRYOVER.md`, `MULTI_ERA_ARCHITECTURE.md`,
`WW1_VERTICAL_SLICE.md`, `LIVING_BATTLEFIELD.md`,
`docs/spikes/WW1_CORE_GAMEPLAY.md`.

---

## 0. TL;DR recommendation

User feedback that drives this spike: the game must feel complete solo, but
with multiple players it must not feel like solos sharing a lobby; classes
were the attempted fix but feel wrong; the user likes extraction, losing the
mercenary, and Hunt: Showdown-style specific invested hunters, and dislikes
levels/skill trees/classes and tedious kit-building/shared stashes that cause
tech mismatch. This is a playtest redesign, so there is no migration burden.

**Headline model: "Section Work" - no classes, soft kit roles, crew tasks
with generic fallbacks, and cooperation from simultaneous pressure + shared
windows rather than missing-key locks.**

1. **People are not classes.** Adopt the sibling spike's person: name, 2
   traits, 4-slot kit (primary / sidearm / tools / satchel) drawn from the
   contract era/side, wounded/record/permadeath. **Roles are derived labels**
   from what the person carries this contract (`Rifleman`, `Observer`,
   `Sniper`, `Lewis Gunner`, `Bomber/Sapper`, `Signaller`,
   `Stretcher-bearer`; a person can show two labels and change every
   contract). No class locks, no party role caps. Each player's locker lives
   in their own local company; there is no cross-player shared stash/tech
   pool.
2. **Missions are authored as Section Work, not single key-locks.** Each
   useful action is a **crew task** (cut wire, bomb dugout, call/report,
   spot, stop patrol, recon lanes, hold lane, revive) with a **fast
   specialist binding** (kit verb/trait), a **generic slower/riskier
   fallback**, and a **shared payoff**. Nothing required is specialist-only;
   every required task is validated to be completable with the baseline kit.
   Field stores (contract-only, not persisted) provide generic tools at the
   point of need (cutters/charge/crank telephone) so a missing kit package
   never dead-ends a mission.
3. **Cooperation comes from layout and time, not permission.** Two or more
   simultaneous demands (overwatch while crossing, wire cut while covered,
   two/three/four defended lanes, patrol+hold, lunge to the strongpoint
   telephone) and shared windows (barrage clock, counterattack warning,
   bleed-out, relief) make a section qualitatively stronger without making
   solo impossible. Solo gets bracket-1 counts/lanes/frontage and the same
   generic verbs; it is slower and tighter, not a different game.
4. **Shared stakes and no passengers.** The section leaves together or
   explicitly chooses to leave someone: relief requires all living players
   at the point (solo is the same hold); abandoning a downed mate is an
   explicit shared decision that costs their life. Downed/revive uses the
   satchel-or-trait capability (no class), a 4 s channel and 25 HP cost, 30 s
   bleed-out, no self-revive. Participation credits (`Section Work`) are
   host-tracked, visible in pings/feed and the debrief; scaling uses the
   lobby player count, not active players, so an idle leech increases
   pressure without earning credits or citations.
5. **Scaling 1-7 is counts/lanes/sites/frontage, never enemy HP/accuracy.**
   Per-player-count bracket data: solo has 1 active lane, narrower frontage
   and prepared-position bonus; 2-3 add lanes; 4 gets three lanes; 5-7 add
   a fourth lane and extra parallel work sites. Enemy lethality/telegraphs
   stay identical; target mission length stays ~10-15 min for every count.
6. **Soft roles are legible, not restrictive.** Pre-contract Section Board
   shows each person's derived labels, kit glyphs and a **Section Coverage**
   strip (who is fast at each verb vs the generic fallback, and non-blocking
   warnings such as "no qualified reviver"). In-mission uses one ping wheel,
   host focus markers, teammate kit glyphs and sparse radio/feed lines, not
   text walls. Debrief shows team outcome + per-person work credits and
   citations; no XP/levels.
7. **Multi-era by data.** Shared rules know only generic work primitives
   (hold-interact, channel, overwatch/suppress lane, revive, call support,
   carry). Era packs declare their own kit items/verbs, role labels, ping
   copy, crew tasks, lanes, field stores and scaling; shared HUD/results
   read labels/glyphs/copy from the era pack. No WW1 words or ids in shared
   systems.

Prototype evidence (deterministic, abstract 1 s simulation): solo baseline
completes The Push in 11:43 and Stand-to in 11:03 with no deaths; rushing
solo in The Push dies at 2:35; solo skipping the Stand-to patrol dies at
7:15; 4 mixed completes Push in 10:05 with zero breaches; 7 mixed completes
Push in 10:13 and Stand-to in 11:50; all-rifle teams still complete both
missions via generic fallbacks + the strongpoint telephone; a 4-rifle team
with no call-fire and one Stretcher-Bearer trait is revived 3 times by that
one person (12:30, no deaths); a leech in a 4-player lobby earns zero
credits and slows the team.

Recommended adoption is **one cohesive model** (option C in section 4),
~16-24 engineer-days beyond the sibling person/kit redesign, mostly runtime
+ tests; decisions needed from the user are in section 6.8.

---

## 1. Diagnosis: why current co-op reads as parallel solos

### 1.1 What the current build actually does (`main` `dc996d9`)

| Area | Current fact | Co-op consequence |
|---|---|---|
| Roles | `game/data/ww1/roles_ww1.json` defines four roles with capacities: `rifleman` 4, `bomber` 3, `sniper` 3, `signaller` 2, mapped to inherited class slots `vanguard/specialist/marksman/support` via `role_classes`. `class_sides_primary` pins each class's primary; signaller's is a Webley/Luger sidearm. | A permanent label on the merc picks the gun and one trick. Capacity is per-roster (max 3 mercs), has no meaning in a lobby, and is not enforced across a party. |
| Revive | `core/combat.py` `check_revive_capability` / `combat_rules.gd` `can_revive_class` returns `class_type == "support"`. Host validation in `mission.gd` (`_host_validate_revive_request`) rejects `not_support`. Downed at <25% HP, 30 s bleed-out, 2.5 m range, instant revive, reviver pays 25 HP, target +50. No self-revive. | One of four classes owns the entire rescue verb. Non-signallers cannot help a downed mate at all. Signaller is funneled into a sidearm and a "medic" identity it may not want. |
| Kits | `roles_ww1.json` has `kit`, `kit_by_side`, `wire_cut_multiplier` (bomber 0.55 vs 1.8), `solo_action_multiplier` (all 1.0). `mission.gd` and `game_state.gd` never read those kit fields or `merc.equipment` for gameplay; the primary comes from class via `ContentService.role_primary_weapon_id`. Hub equipment is a flat class-capped list and `mission.gd` derives the weapon from `class_type`. | The interesting kit data (cutters, satchel, telephone, satchel first-aid, binoculars, flare pistol, smoke) is decorative. There is no real loadout choice, so there is nothing for a player to bring *for the team*. |
| Lobby / party registration | `net/transport.py` / `session_net.gd`: 1 host + 6 clients (7 max); all connected players must lock in before start; new joins after mission start rejected. `mission.gd` `_send_merc_registration` sends only `class_type` and `max_health`; host validates only that the class exists. | No party composition rules exist in co-op. A 7-player party can be seven snipers or seven signallers; class capacity never binds. Host has no idea what kit anyone carries. |
| Objectives | Shared sequential chain in `game/data/missions.json` (`ww1_over_the_top`: clear bay1, bomb dugout, clear traverse, clear bay2, capture strongpoint, optional retrieve, extract; `ww1_stand_to`: three holds, optional recon, extract). Host `_host_complete_objective` validates one shared chain; `GameState.complete_objective` loops the whole roster and credits every living merc. | Objectives are one shared checklist one player can tick. There is no "who does what" on the objective; extra players mostly add DPS to the same spot. |
| Extraction | `mission.gd` `_host_request_extract` receives any player's extract request; if `GameState.can_extract()` is true (any living roster merc has all required objectives credited, which roster-wide completion makes true for all), host calls `extract_all`, ends `SessionNet.end_mission()` and broadcasts the result to everyone. | Any one player at the pad ends the contract for the whole party, including leaving slower or downed teammates behind with no decision or acknowledgement. Individual extraction stakes collapse into "first to touch the pad". |
| Enemy/wave scaling | Fixed mission data: Push counterattack waves 4 / 6 / 4; Stand-to 6 / 8 / 12; node defenders fixed in `sector_ancre_juniper.json` (3 / 1 / 2 / 3 / 6 on strongpoint), three lane roles (`comm_trench_east`, `comm_trench_west`, `sap_head`). `core/ww1_sector.py` / `ww1_sector_rules.gd` implement the phase clock, barrage line, wire gaps, dugout, hold nodes and waves, with **no player-count parameter**. | One player faces the same 15-26 enemies and three lanes as seven players. A 7-player party trivializes the mission; solo is either brutal or impossible depending on tuning. |
| Revive/peer sync | Snapshots carry player HP/state/bleed-out/revive target; HUD teammate rows (`mission_hud.gd` `teammate_text`) show `Name HP`, `Name DOWNED Ns`, `Name KIA` only. | Teammates are health bars with names, not capabilities. No ping wheel, no kit glyph, no role marker, no Section Work feed, no contribution record. |
| Results | `results.gd` shows outcome, squad manifest, per-merc XP/level and specialization unlocks, player XP; no team/contribution or "who brought what" section. Guests only receive `last_result`; their local company does not settle their own merc (sibling critique 1.1/1.6). | The debrief talks about XP bars, not what the section did together. |
| Invariants | Permadeath, no regen, host authority, friendly fire off, local saves, `$0`. Invariant 2 currently says "Downed mercs must be revived (Support only) or bleed out naturally"; armory lock-in / class capacity in State Ownership. | "Support only" is the one invariant line a classless model must explicitly rewrite (section 6.8 decision 1). |

`LIVING_BATTLEFIELD.md` also documents an autonomous 60-combatant ambient
battle that is deliberately non-authoritative and cannot be targeted; it adds
atmosphere but no section gameplay. `WW1_VERTICAL_SLICE.md` already lists
"every role has a unique mandatory-or-strongly-advantageous action" and
"solo-viable by any role via slower generic paths" as acceptance ideas, but
no system enforces generic fallbacks, roles have no runtime verbs, and the
vertical slice's "4 classes + 1 kit" remains class-locked.

### 1.2 Why the classes feel wrong and pigeonholey

- **A class is a permanent identity decision made before the person has done
  anything.** It bundles weapon, revive right, model variant and future
  specialization names, then sticks. A player who wants to be the reliable
  rifleman who happens to carry the first-aid satchel this one time cannot
  without picking Signaller, losing their rifle, and becoming "the medic".
- **The role fantasy is narrow and partly false.** Signaller owns revive,
  report, telephone and a weak primary; Bomber owns wire/demolition data that
  is not wired; Sniper's scope is cosmetic data; Rifleman is the default.
  Two roles ("sniper", "signaller") have no substantive mission verb today
  beyond primary choice and Support-only revive. The class table is a
  mapping shim over WW2 internal ids (`vanguard/marksman/support/
  specialist`), mirrored in `roster.py`, `progression.py`, `roles_ww1.json`,
  `content_service.gd`, loaders and tests.
- **Class capacities and Specialists-as-classes fight the fantasy.** With
  one deployed merc per player and up to 7 players, per-player roster caps
  never produce a balanced party; they only create bookkeeping. Players
  can't bring a second body of a class they like.
- **Class-locking contradicts multi-era.** `MULTI_ERA_ARCHITECTURE.md`
  requires new eras as data/asset packs. A fixed four-class table with
  WW2-origin ids cannot express a future era's kit vocabulary or team verbs
  without another era-specific class map per pack. Classes are the exact
  abstraction that ages badly across eras.
- **What the user dislikes is the pidgeonhole, not archetypes.** Soft,
  legible, changeable jobs (sniper, Lewis gunner, signaller, stretcher-
  bearer) are good fantasy. Making them permanent classes with exclusive
  permissions is what feels bad.

### 1.3 Why simply deleting classes makes everyone identical solos

Removing the class field and letting everyone pick any primary does not fix
co-op by itself. The current missions have:

- **one shared sequential checklist** that any single body can complete,
- **no parallel work sites or simultaneous threats** that need different
  tools at the same time (counterattack is three fixed lanes that a single
  player can cover by standing in the strongpoint in the abstract model;
  there is no lane assignment or coverage rule),
- **no reason to bring a tool rather than the best gun**, because kits do
  nothing,
- **no visible or rewarded contribution** other than kills/XP, and
- **no shared extraction decision.** One player ends it for all.

So "no classes" alone produces seven copies of the same optimal solo loadout
running the same chain, which is literally "solos in the same lobby". The
root cause is **absence of interdependence**, not absence of classes.

### 1.4 What makes co-op actually meaningful (design target)

| Property | What it means | Current build | Required by model |
|---|---|---|---|
| **Interdependence** | My action makes your job possible/safer/faster, and vice versa | None: every objective can be soloed in sequence | Crew tasks with covering actions, parallel lanes/sites, shared windows |
| **Distinct contribution visible** | I can see and be credited for a useful thing I uniquely did | Kills/XP only; no work credits | Kit verbs + Section Work credits + feed/pings + debrief |
| **Shared stakes** | We succeed or suffer together, and leaving someone is a real choice | One player can end mission for all; no abandon decision | Team relief/withdraw, revive cost/bleed-out, shared optional/citation |
| **Communication** | Cheap, contextual ways to say "look", "move", "need help", "on me" | None (no pings; voice external) | Ping wheel + contextual task ping + host focus marker |
| **Coordination moments** | Short, legible beats where timing/roles matter | Kill room, hold E | Barrage clock, overwatch+cut, phone-window, multi-lane wave, revive channel |
| **Role flexibility** | I can change what I do next contract / mid-mission | Locked class forever; kits dead | Kit-derived roles per contract + field stores + generic fallbacks |
| **No passenger/leech** | Idling does not help; extra bodies come with extra pressure and get no credit | 7 players trivialize fixed enemies; no distinction | Scale by lobby count; credits/citations require contributions; lanes need coverage |
| **Solo parity** | Alone is complete and fun, not co-op with empty seats | Solo faces full team-tuned waves/objectives | Bracket-1 scaling, generic fallbacks + field stores, same mission record, no mandatory party size |

---

## 2. Recommended cooperative design framework

### 2.1 Pillars and why they fit Janus

1. **A mercenary is a person with kit, not a class.** People are owned,
   named, scarred and lost (sibling spike). A contract is a short job where
   they carry what the job needs.
2. **Kit is a verb, not a stat stick.** Carrying cutters makes wire cutting
   2.5 s instead of 9 s; carrying a satchel makes a charge 3 s instead of
   8 s; carrying a photophone makes a report 2 s instead of 8 s. None of
   these change damage/health curves; they change what you can do for the
   section.
3. **Jobs come from the mission, not from a class.** Crew tasks and lanes
   are data on the mission/sector: who is fast here, what the generic
   fallback is, what everyone gets when it lands.
4. **Interdependence is spatial and temporal.** Overwatch+sprint, cover+
   plant, spotter+firer, two lanes at once, one phone call while another
   holds the parapet. One pair of hands can always do it sequentially; two
   or more can do it in parallel and/or safely.
5. **Shared outcome, individual people.** Personal pay/loss stays with the
   person's company (sibling model). Team credits/citations and the relief/
   withdraw decision make the section the unit of play.
6. **Scale the problem, not the enemy.** More players face more lanes/sites/
   bodies in the same time window, not bullet-sponge enemies.
7. **Data over hardcode, era packs over branches.** Shared rules speak in
   generic work primitives; WW1 supplies names, verbs, labels, copy, FX.

### 2.2 Roles without classes (soft specialization)

Adopt the sibling person/kit model (commit `0481e6c`):

- Person fields: `uuid`, name, period nickname, origin/background snapshot,
  exactly 2 traits (1 positive + 1 positive-or-flaw), `wounded`, `record`,
  `scars`; no class, level, XP, rarity, specialization tree, class capacity.
- Four kit slots: `primary`, `sidearm`, `tools`, `satchel`. Standard issue
  (SMLE/Gewehr 98, Webley/Luger, bayonet/club, basic bombs) is free and
  implicit; limited items come from the player's own **company locker** and
  are lost if the carrier dies: scoped rifle, LMG, wire cutters, demolition
  satchel, field telephone, binoculars, flare pistol, first-aid satchel,
  smoke bombs. Items are era-tagged and side-filtered for the active
  contract (no tech mismatch, no shared stash across players; each peer
  brings their own company's kit, and the host validates item ids against
  the contract era/side catalog).
- **Traits are universal modifiers/capabilities**, not classes:
  `Steady Hands` (bolt/aim), `Keen Eye` (spread/spot range), `Wire Wise`
  (wire cutting 0.75x even without cutters), `Stretcher-Bearer` (may revive
  without a satchel, 0.75x revive time), `Keeps Cool` (suppression 0.75x),
  `Quick Step`, `Scrounger` (reserve ammo / salvage), flaws `Hard of
  Hearing`, `Game Leg`, `Short-Sighted`, `Green`. We add no stat growth.

**Derived role labels (examples for WW1; multiple labels allowed, chosen
from kit by a small priority table in era data):**

| Soft role label | How you get it this contract | Verbs/value you bring | Fast-specialist kit | Generic fallback available to anyone | Notes / synergy |
|---|---|---|---|---|---|
| **Rifleman** | Default: SMLE/Gewehr 98 + basic bombs + bayonet | Assault/clear trench nodes, hold any lane, base overwatch, carry/escort | — (baseline) | All rifles can fight, cover, cut slowly, plant field charge | Two riflemen overwatching together equal one specialist (0.35+0.35 pin); all-rifle team is valid |
| **Scout / Observer** | Binoculars + flare pistol | Spot MG/assembly lanes, illuminate night/flares, extend overwatch | Spot adds +0.35 to any firer's overwatch; recon lanes 8 s; flare | Naked-eye mark/recon 20 s | Pairs with any firer or signaller: rifle+observer = full MG pin; enables registered barrage for signaller |
| **Sniper** | Scoped SMLE / scoped Gewehr 98 (limited) | Long overwatch on MG08/strongpoint, pick sentries/NCOs | Overwatch 0.70 (full MG pin alone); stop patrol 15 s | Rifle overwatch 0.35 (halves? no pin alone); patrol 25 s | Weak in 5-30 m trench clear (slow bolt, small mag); kit risk if carrier dies |
| **Lewis Gunner** | Lewis Mk I / MG08-15 (limited) | Anchor a lane, suppress MG nest/traverse, cover crossers | Overwatch 0.72 (full pin alone); lane power 5.0 vs rifle 3.0 | Rifle suppression weaker; field LMG not in stores | Slow moving, long pan reload; best in prepared defense/covering fire, not a run-and-gun upgrade |
| **Bomber / Sapper** | Wire cutters + demolition satchel + bombs/smoke (limited) | Cut wire, bomb dugout/trench block, smoke cover, close grenade fights | Wire 2.5 s (vs 9 s generic), dugout plant 3 s (vs 8 s), smoke | Knife/improvised cut 9 s (exposed); field charge 8 s in mission store | Opens route/breach faster; defensive lane power 3.4 from bombs; kit lost on death |
| **Signaller** | Field telephone (+ wire reel) | Report relief/strongpoint, call/register barrage/fire support from anywhere, coordinate | Report 2 s (vs 8 s), registered call, recon 16 s | Strongpoint crank telephone 12 s for generic call/report (must be at the prop) | Best with observer recon: registered SOS neutralises two lanes instead of one; phone is a team multiplier, not a healer |
| **Stretcher-bearer** | First-aid satchel or `Stretcher-Bearer` trait | Revive downed mates, treat/faster bleed-out (later: carry/escort rescue) | Revive capability, 0.75x revive time with trait | None for revive (no self-revive); any merc can be issued the satchel | Can pair with any primary; 4 s revive channel, 25 HP cost; covering fire while reviving is a classic co-op beat |
| **Rifleman / Stretcher-bearer** (example combo) | SMLE + first-aid satchel (or trait) | Baseline assault + can bring a mate back | Both | — | Shows labels are additive, not exclusive |

Role labels are UI/identity helpers, not locks: no capacity per role, no
party composition check, duplicates allowed. A merc could show
`Rifleman / Stretcher-bearer`, `Bomber / Signaller` (if the rare kit stock
allows two tools; normally tools/satchel slots limit this), etc.

**How players choose contribution before/during a contract without classes:**

- Before contract: each player brings one merc + one 4-slot kit from their
  own company locker for the contract era/side. The Deploy board shows the
  **Section Coverage** strip derived from the lobby's submitted kit
  snapshots (not from names): for each key verb, the fastest carrier(s) and
  the generic fallback time (see section 3.1). The host sees all players'
  kit, condition (`FIT` / `WOUNDED 70 HP`) and soft labels; players adjust
  their own kit, then lock in. No role slots, no "you must bring a healer".
- During contract: field stores and mission props are the mid-mission
  adjustment. A player without cutters can pick up the assembly wire
  cutters or use the objective's field charge; someone without a telephone
  can crank the strongpoint phone (12 s) while a signaller calls from the
  line in 2 s. If a teammate falls, whoever carries the aid satchel/trait
  becomes the most important person on the field for 4 seconds.

**Avoiding "everyone brings the best gun/kit":**

1. **No strictly best item.** SMLE is the best all-round trench weapon;
   scoped rifle trades close-in rate for long overwatch; LMG trades mobility
   and reload for sustained suppression; pistol-only signaller trades
   firepower for the phone; tools/satchel slots compete with each other.
2. **Slot exclusivity** (one primary, one tools, one satchel) + **limited
   per-company stock** (typically 1 scoped rifle, 1 LMG, 1 telephone, 1
   demolition satchel, 1 aid satchel, 2 wire cutters per company) makes the
   loadout a set of trade-offs, and losing the carrier destroys that limited
   item (sibling ledger).
3. **Risks are real**: a scoped rifle or LMG carried into a trench fight can
   be lost permanently; a wounded merc deploys at 70 HP. Bringing the shiny
   kit is a decision, not a free default.
4. **Mission pressures pull in different directions**: Push wants fast wire/
   dugout + overwatch + lanes; Stand-to wants lane anchors, early patrol
   interception, recon, and a second-wave phone call; a night raid wants
   stealth/observation and a two-man carry. No single kit tops every beat.
5. **Duplicates are allowed and sometimes right** (two Lewis guns on two
   lanes in Stand-to), so the board never scolds duplication; it just shows
   the trade-off (e.g., "2 Lewis / no qualified reviver — generic revive
   unavailable; aid satchel in locker unused").
6. **Generic fallbacks + field stores prevent pay-to/kit-to-win**: a team of
   four riflemen can still complete both missions (prototype: 10:22 Push,
   11:50 Stand-to) by using the strongpoint telephone for generic call-fire
   and taking the 2-8 s slower paths.

**Avoiding missing-role failure:**

- Loader validation: every required crew task must define `generic_seconds
  > 0` and a generic binding accessible to the baseline rifleman kit (or a
  mission field store/prop). No objective, lane, patrol, recon, call or
  relief requires a specific kit id; only revive requires the aid-satchel/
  Stretcher trait capability, and that is never required to finish a mission
  (it rescues downed teammates; solo cannot self-revive anyway).
- Each mission places at least 1-2 **field stores** (contract-only pickups,
  not persisted to the company): Push assembly store has wire cutters and a
  spare demolition charge; Push strongpoint has a crank field telephone;
  Stand-to store has first-aid satchel + wire cutters; both have signal
  flares/flare pistol rounds at the fire bay. Field-store items are generic
  fallbacks, slower/less convenient than personal kit (fixed plant, heavy,
  must be at prop), so personal kit remains valuable.
- Section Coverage warnings are advisory only, never "cannot deploy":
  e.g., "No qualified reviver — downed casualties cannot be recovered";
  "No fast wire — generic 9 s"; "No field telephone — generic crank 12 s at
  strongpoint". Missing a role increases risk/time, never blocks.

### 2.3 Interdependence mechanics and WW1 verbs

**WW1 kit verb table (all times are proposed first-pass values; final tuning
in playtest; prototype uses these):**

| Verb / work | Fast binding (specialist) | Generic fallback (anyone) | Cooperative synergy / moment | Where used |
|---|---|---|---|---|
| **`cut_wire`** | Wire cutters 2.5 s (bomber); `Wire Wise` trait 6.75 s w/o cutters | Knife/bayonet 9 s, stationary and exposed; or shell-cut gap opens later on the barrage clock (backstop) | One cuts while another overwatches/suppresses, or watches the traverse; cut opens the breach for everyone; smoke covers the cut | Push (south intact wire; north shell-cut opens ~5 s later if nobody cuts); Stand-to (own wire cut by enemy patrol if not stopped) |
| **`overwatch` / `suppress`** | Scoped rifle 0.70 pin; Lewis 0.72 pin; observer adds +0.35 spotter bonus to any firer | Any rifle 0.35 per person; two rifles = 0.70 pin | Single specialist or any pair (2 rifles, rifle+observer) pins an MG while others cross/cut/plant. Pin stops crossing slowdown and exposure risk. Lewis anchors a lane in defense (power 5 vs rifle 3) | Push NML crossing MG08; Push strongpoint MG; Stand-to fire-step lanes |
| **`spot` / `observe`** | Binoculars / scoped rifle: recon assembly lanes 8-12 s; marks MG/strongpoint | Naked-eye mark/recon 20 s | Spotter + any firer = full pin with only one rifle firing; spotted MG/strongpoint can be called in by signaller; flare pistol/parachute flare reveals night/flare silhouettes for all | Push crossing; Push consolidate; Stand-to lull recon; night raid/OP |
| **`bomb_dugout` / `demolish`** | Demolition satchel 3 s plant + 3 s fuse; bomber carries 1-2 | Mission field charge 8 s plant + 3 s fuse; any merc can carry/plant it | One plants while another covers the stair/traverse (uncovered plant adds exposure risk); smoke bomb masks entry; charge can also breach a trench block later | Push Juniper Dugout; defensive counterattack block; future strongpoint raid |
| **`report` / `call_fire`** | Field telephone: report relief/consolidate 2 s from any strongpoint/OP; call registered SOS barrage (1 lane, or 2 lanes if observer did recon) | Strongpoint crank telephone: report/call in 12 s (must stand at the prop); or runner/whistle 8 s report; generic call neutralises 1 lane | Signaller + observer recon = two-lane registered barrage; caller needs someone covering them at the phone; team decides which wave to hold the call for (largest wave) | Push consolidate report & counterattack warning; Stand-to lull recon + SOS defensive barrage |
| **`stop_patrol`** | Sniper 15 s, bomber 18 s, observer 21 s, signaller 22.5 s | Any rifle/other 25 s at sap head | Sending one/two out to the sap head while others hold the bay; stopping the wiring party keeps own wire intact and avoids an extra lane + 25% more attackers in Stand-to | Stand-to assault phase |
| **`illuminate`** | Flare pistol (observer/sniper) from the line | Parachute/stand flare from store; fixed trench flares | Illuminates MG/patrol/NML for the whole section, cancels flare penalty for crossing, reveals night sentries | Push night/NML; night raid; Stand-to probe |
| **`hold_lane` / defend** | Lewis anchored (power 5), bomber 3.4 close, rifle 3.0, others lower | Any player in prepared bay/sector counts; bay/chokepoint frontage limits how many can usefully pile in | Each active lane needs enough assigned power; splitting defenders across lanes/communication trenches; covering a mate who is reviving or on the phone | Push & Stand-to counterattack waves |
| **`revive`** | First-aid satchel OR `Stretcher-Bearer` trait; 4 s channel (trait 0.75x = 3 s); reviver pays 25 HP, target +50; no self-revive | None (no revive without capability); solo downed bleeds out | Reviver channel is interruptible; another player should cover the 4 s; downed player sees bleed timer and can call out; revive makes the next lane/lane coverage possible | All missions |
| **`carry` / escort (slice 2)** | Two bearers with stretcher move faster/safer; Stretcher trait better | Fireman-carry by one slows and disables their weapon; any player can drag/carry | Escort wounded/low-HP NPC or downed teammate to aid post; one carries, one covers | Bring Them In / rescue missions; optional intel extraction |
| **`resupply`** | Scrounger trait / ammo satchel shares bombs/reserve ammo | Ammo/bomb boxes at dugouts/strongpoint; each player picks up own | Sharing bombs/reserve with a mate who is holding a lane or out of charge; no shared stash beyond the contract | All missions |
| **`smoke` / cover** | Smoke bomb (bomber/satchel) | Mission smoke store | Blocks MG/enemy LOS across a lane/cut/revive; does not damage teammates (friendly fire off) | Push crossing/wire/dugout entry; revive cover |

**Minute-to-minute loops (co-op beats):**

- **The Push (assault) - "The Push" / Over the Top, ~10-12 min:**
  - `0:00-1:05 prep`: assembly bay, pick up field stores, check Section
    Coverage, signaller/observer confirm barrage schedule.
  - `1:05 zero hour + crossing`: whistle; creeping barrage starts. MG08 at
    Strongpoint covers NML. **A pair holds overwatch** (or one specialist)
    while 1-2 others sprint the crater chain, cut the wire (2.5 s with
    cutters vs 9 s knife) and drop into the opposing trench; the overwatch
    crew bounds forward once crossers are in or the barrage lifts. With
    3 players, one overwatch + two crossers works; with 2 players, they
    cannot simultaneously pin and cross, so they cross on the barrage
    schedule like a pair of solos but clear the trench faster; with 1
    player, wait for the barrage to shift off the front (faster than
    exposing) or rush and get pinned/bleeding out (prototype: solo rush
    dies at 2:35).
  - `~2:20-6:30 trench fight`: bay1 clear (frontage 2: two clear while a
    third watches the traverse or spots); dugout: bomber plants 3 s/cover
    man on the stair (solo plants 8 s with field charge and takes an
    uncovered risk); traverse; bay2; strongpoint (clear + 14 s capture;
    LMG suppression helps); report: signaller 2 s on the telephone, or
    anyone 8 s/12 s crank; all living players must eventually reach the
    strongpoint.
  - `~7:00-10:45 counterattack`: consolidation + 24 s telephone warning
    ("counterattack forming up, two/three/four approaches"). Waves come
    from the comm trenches and sap; each active lane needs coverage. Save
    the one call-fire for the largest wave (scaled wave 2 for 1-3 players /
    logged in bracket data): signaller+observer registered call can wipe
    two lanes, generic crank wipes one. Revive channel/covering fire makes
    or breaks the third wave; if a lane is uncovered, the strongpoint is
    breached (risk tokens, longer wave).
  - `relief`: all living players at the strongpoint; hold to report to
    relief officer (20-35 s scene window in prototype). Any still-downed
    teammate forces an explicit "withdraw without them" decision; solo is
    the same hold.

- **Stand-to (defense) - "Hold the Line":**
  - `0:00-1:15 prep`: stand-to on fire step, check kit/coverage.
  - `1:15-4:25 assault/probe`: a 4-man enemy patrol works toward the north
    sap to cut own wire. Best patrol interceptor goes out to the sap head
    (sniper 15 s/bomber 18 s/rifle 25 s) while others hold the fire bay;
    if the patrol finishes, own wire is cut (defense wave sizes +25%, +1
    lane). Solo must make this trip and return; skipping it is a run-ending
    mistake (prototype: solo skipping patrol dies at 7:15).
  - `4:25-6:00 lull`: resupply; optional recon of opposing assembly lanes
    (observer 8 s / signaller 16 s / generic 20 s). Recon marks the lanes:
    a signaller's registered SOS barrage then hits two lanes of the largest
    wave instead of one.
  - `6:00-12:00 counterattack`: 15 s warning, then three waves (scaled
    6/8/12 base sizes; lanes 1-4 by player count). Players split across
    bay/traverse/strongpoint lanes; one phone call held for the biggest
    wave; stretcher-bearer revives under covering fire; uncovered lanes
    cause breaches/risk and length.
  - `relief`: 60-70 s hold at the strongpoint, then handover; all living
    at the point.

- **Night Trench Raid (post-slice third mission, same primitives):**
  - Own sap head at night -> crater path/sap through NML avoiding flares ->
    silently clear sentries/listening post (two-man takedown: one observer/
    sniper overwatch + one bayonet/bomber; any lone player can do it slower
    with risk) -> bomb dugout/search maps (bomber 3 s, generic 8 s) ->
    optional prisoner/maps retrieval (two-man carry / stretcher faster,
    single drag slower) -> withdraw to sap head before alert patrol/wire
    cut-off. Observer flare/illumination and signaller telephone report
    reuse the same data fields; no new class concepts.

**Cohesion / relief / nearby bonus?** Do **not** add a passive "nearby
ally gives +X% damage/health" cohesion aura. It is invisible, pushes
players into clumping in narrow trenches (fighting the lane-splitting
design), creates balance weirdness for solos and 7-stacks, and is not
legible. "Cohesion" is expressed instead as (a) concrete work credits,
(b) shared windows/cover, (c) revive/withdraw stakes, (d) debrief
citations. A temporary audible/visual "section in contact, covering fire"
callout is cosmetic only.

### 2.4 Solo viability

The same mission record, objectives, waves, props and field stores serve
1-7 players. Solo is **bracket 1** of the scaling table (section 2.6):
fewer attackers per wave, 1 active lane, narrower assault frontage (only
one body can work a trench node at once), 0.70x trench defender work
(smaller garrisons), and a prepared-position lane power bonus (1.70x).
The enemy doesn't get weaker per bullet; there are fewer of them, in fewer
places, at a pace one person can manage.

- **Every critical verb has a generic path**: cut wire 9 s knife (or wait
  for the shell-cut backstop gap at ~5:25 in the prototype clock); dugout field
  charge 8 s; report/call strongpoint telephone 12 s; recon naked eye 20 s;
  stop patrol 25 s; call fire generic 12 s; suppress/pin MG with two
  paired actions is not needed solo because solo simply waits for the
  barrage to suppress the MG (generic timing) rather than rushing; lanes
  solo are capped at 1 and prepared power 5.1 >= largest solo wave 5.
- **Field stores and environmental tools** (no AI required): assembly
  wire cutters, demolition field charge at the objective, strongpoint
  crank telephone, signal flares. Solo can carry/use them all, just one
  pair of hands means sequentially. Pickups are contract-scoped, never
  persisted, and only era/side-valid items.
- **Scaling enemies/timers/waves** (prototype brackets; exact numbers are
  data, not formulas in code): Push solo waves 2/3/2 (vs 4/6/4 base);
  Stand-to solo 3/4/5 (vs 6/8/12 base); one lane; 1-worker frontage.
  Solo does not get extra time limit; it gets a mission sized to finish in
  ~11 min (prototype 11:43/11:03, limits 15:00/14:00).
- **Solo must be genuinely fun, not "co-op with empty seats"**: solo
  decisions are real (route/wire cut vs shell gap, field charge exposure,
  stop-patrol vs hold bay, recon vs skip, when to use the one telephone
  call, whether to rush the MG). The prototype shows three distinct solo
  outcomes (patient 11:43, rush dies 2:35; Stand-to patient 11:03, skip
  patrol dies 7:15). No mission objective requires another human.
- **No AI section mates in the slice.** They would need NavMesh/follow/
  cover combat behavior not budgeted in the Gates 1-5 slice, would blur
  who owns a permadeath loss, and risk becoming the optimal solo crutch.
  If ever added later, cap to 1-2 low-agency NPCs (runner/escort/bearer),
  never a full second squad. Environmental tools + generous generic
  fallbacks are the solo's "second pair of hands" (section 4).
- **Revive solo policy**: no self-revive. A solo downed merc bleeds out
  (30 s) and is lost by permadeath; solo tuning avoids requiring revive
  (lower pressure, 1 lane, fewer enemies). This matches current rules and
  keeps the extraction stakes; the sibling kit's first-aid satchel is
  still worth carrying in solo only for its zero-role team value later?
  In solo, the aid satchel has no use (no teammates); that's acceptable
  kit dead-weight for solo players who plan to co-op, and the locker
  decision makes sense ("bring phone for solo, satchel if playing with
  mates"). Or a solo player may prefer Wire Wise trait; no class required.

### 2.5 Anti-solo-lobby / anti-leech systems

**Shared outcomes and stakes:**

- **Team relief / withdrawal (replaces single-player extraction end):**
  the relief/handover point is complete only when all living, connected
  players are inside the relief zone (or the dead are dead and remaining
  living players hold 3 s together). If a teammate is downed and will not
  be revived in time, the team may hold **Abandon & withdraw** at the
  relief point for 3 s: the downed merc is left behind = dead (permadeath,
  kit lost, Roll of Honour); the section still completes for survivors.
  Solo hold at the relief point is identical and unchanged in feel.
  This one change alone fixes the "any host/client can yank everyone out"
  bug and turns extraction into the shared Hunt-like decision the user
  likes.
- **Personal payout + shared section record (interface with sibling
  spike):** each extracted merc's company banks its own contract fee (and
  optional bonus if optional work done and merc extracted); dead/lost merc
  pays £0 fee + gratuity/kit loss per sibling ledger. No XP. In addition:
  - **Section Work credits** are tracked per player (see below); they feed
    a per-contract **Section Citation** on the company's journal/record
    (e.g., *No One Left Behind*: all living mercs extracted; *Wire and
    Wire*: cut wire and bombed the dugout; *Held the Line*: no lane
    breaches; *Registered*: recon + called fire; *Brought Them In*: revived
    a downed mate). Citations are records, not stats; they may be shown on
    the person/company card and future draft flavor, never as combat
    bonuses.
  - **Shared optional bonus**: optional objective (recover strongpoint
    orders / report assembly lanes) is a section objective; if completed
    and a merc extracts, that merc's company gets the optional bonus
    (sibling ledger), regardless of who physically did it — this rewards
    coordination, not credit theft.
- **Shared danger**: no one is safe in the rear; every player must cross/
  hold a lane/enter the trench; officers/signallers don't have a "medic
  bunker". Downed/dead consequences apply individually (permadeath).
- **Personal contribution / Section Work:**
  - The host records per-player counts of concrete verbs: `assault` (trench
    node clear/capture contribution), `wire_cut`, `dugout`,
    `stop_patrol`, `recon`, `overwatch` (pinned MG/lane), `held_lane`
    (per wave lane covered), `called_fire`, `report`, `revive`,
    `resupply`. Credits count once per distinct task per player (not per
    tick/point grind) or small capped units; **no kill score, no damage
    meter, no XP**.
  - Visible in-mission in the radio/event feed only when notable
    ("P2 cut the wire — south gap open", "P3 called fire — lane cleared"),
    not a live scoreboard; full breakdown in the Results debrief.
  - The debrief shows for each person: outcome status (Extracted/Wounded/
    Killed/Left Behind), kit returned/lost, ledger lines (sibling model),
    and a one-line `Section Work: wire cut · dugout · held 2 lanes` plus
    any citations. No comparison ranking.
- **Comms/pings/callouts (low-friction, no voice dependency):**
  - **Ping wheel** on hold ping key (mouse or gamepad): `Enemy`, `Look`,
    `Move`, `On me`, `Need help`, `Cover me`; contextual slot replaces
    default when crosshair is on/beside a crew task or prop: `Cut wire`,
    `Charge dugout`, `Call fire`, `Revive P2`, `Phone`; contextual slot
    shows the actual verb label from era data. Ping emits a world marker +
    audio cue + radio feed line for the team (host-relayed, rate-limited
    ~0.5 s cooldown per player).
  - **Host/Section focus** (host-only, 3 states): `Attack` / `Defend` /
    `Regroup` placed like a ping; shows as a persistent marked objective
    on everyone's HUD, not a new objective; clears when reached or host
    re-pings. Gives pickup groups a shared intent without voice.
  - **Contextual prompts** show the local verb and time ("Cut wire —
    2.5s"; "Plant charge — 8s field charge") and a subtle kit glyph on
    nearby teammate nameplates (scissors, satchel, phone, binoculars,
    scope, LMG, aid bag), so players can see who can do what without
    reading a table.
  - **Automatic radio/whistle callouts** (subtitles + cues): "MG pinned",
    "Wire cut — gap open", "Counterattack from the east/west/sap",
    "Downed!" (with edge marker), "Relief party in sight". Sparse,
    event-driven, era-copy driven; no chatter spam.
- **No passenger/leech design:**
  - Scaling bracket is fixed from the **lobby player count at start**, not
    currently active/participating players: an idle extra body makes the
    contract harder, never easier.
  - Credits/citations require actual work contributions (including simply
    holding a lane or suppressing; idling gives zero); the leech still
    faces the same lanes/enemy pressure as everyone in the scaling bracket
    (leech risks getting downed too, and in the prototype a 4-lobby with
    one leech is slower than 4 active, with the leech at zero credits).
  - There is no per-kill loot or shared stash to tax; personal fee still
    requires the leech's own merc to extract with the contract complete,
    but they earn no optional/citation share beyond the shared optional if
    the team completes it. If a group wants to drop a leech, host can
    abort; no vote-kick UI in slice.
- **Friendly fire stays disabled** (invariant 4): your suppression,
  grenades, smoke and demolition cannot hurt teammates, so revive/cover
  channels have no griefing-by-blast vector. No friendly-fire toggle.
- **Host authority stays absolute:** clients send intent requests (start/
  cancel work, field store pickup, ping, call fire, revive target,
  withdraw confirm); host validates distance/state/capability/phase and
  broadcasts results, credits, downed/bleed/revive, lane state, relief
  gate. No client-reported credits/outcomes accepted.

### 2.6 Player-count scaling 1-7

**Rules:**

1. **Bracket table keyed by exact player count 1-7** (data per mission or
   mission-kind defaults + overrides). No enemy HP, accuracy, damage or
   telegraph changes; no bullet sponges; the same 1-2 shot lethality and
   same telegraph fairness at every count.
2. **Only four levers scale:** enemy counts per wave/garrison
   (`wave_mult`, defender work seconds), **active lane count** (1/2/2/3/3/
   4/4), **frontage** (max useful workers on a single trench node; 1 for
   solo, 2 otherwise), and **extra parallel work sites** for 5-7 (second
   dugout chamber / far strongpoint MG pit / extra wire lane that opens a
   simultaneous task while the section is split). Lane geometry is data
   from the sector's lanes (`comm_trench_east/west`, `sap_head`, plus a
   second sap/crater lane for 6-7).
3. **Prepared-position bonus for small sections** (`lane_power_mult` 1.70
   for 1, 1.20 for 2, 1.0 else) abstracts "one narrow frontage, fewer
   approaches, everyone in prepared bays"; it is a data knob, not hidden.
4. **Mission length stays ~10-15 min at all counts** (acceptance criterion).
   More players finish in a similar or slightly shorter time with fewer
   breaches/risk and more parallel work completed, not a 6-minute speedrun
   or a 20-minute slog.
5. **No new enemy archetypes needed:** use existing rifleman/bomber/sniper/
   signaller/NCO/MG profiles and existing wave/leash/AI systems; scaling
   changes counts/positions/lane assignments only.

**Proposed bracket table (prototype values; tune in playtest):**

| Players | `wave_mult` (applied to base wave sizes) | Active lanes | Lane power mult | Defender work mult | Assault frontage | Extra parallel sites | Notes |
|---|---|---|---|---|---|---|---|
| 1 | 0.40 | 1 | 1.70 | 0.70 | 1 | 0 | Prepared single frontage; 1 worker per node; solo waits out MG or risks rush |
| 2 | 0.55 | 2 | 1.20 | 0.85 | 2 | 0 | Two lanes/approaches; can split cut+cover or overwatch+rifle only as pair? (overwatch requires leaving 1 crosser; 2 rifles pair pins only with no crosser, so they usually wait like solo and gain from 2-worker trench/parallel tasks) |
| 3 | 0.65 | 2 | 1.00 | 0.95 | 2 | 0 | First count where overwatch + crosser + cutter is comfortably simultaneous |
| 4 | 1.00 | 3 | 1.00 | 1.00 | 2 | 0 | Baseline authored mission (4/6/4 Push; 6/8/12 Stand-to; 3 lanes) |
| 5 | 1.15 | 3 | 1.00 | 1.10 | 2 | 1 | Add one extra site/lane duty (e.g., second dugout charge or flank watch) |
| 6 | 1.30 | 4 | 1.00 | 1.15 | 2 | 1 | 4th lane (second sap) |
| 7 | 1.45 | 4 | 1.00 | 1.20 | 2 | 2 | 4th lane + 2 extra sites; two fireteams of 3-4 under a host focus marker |

Why these shapes: wave counts per player stay roughly flat/slightly
declining (solo Stand-to effective power 5.1 vs wave 5; 4-player base wave
12 across 3 lanes balanced around 4 defenders; 7-player 17 across 4 lanes
with extra site) while parallel work and lane power grow; the prototype's
self-checks confirm 1-7 all complete and that 4+ lobbies with leech/slower
play do not become easier. The exact figures belong in one data table per
mission (not code formulas) so playtests can tune solo/duo/7-player without
touching shared rules; validation enforces keys 1-7 and monotonic sanity
(wave sizes non-decreasing, lanes non-decreasing, solo generic-viable).

**Joining/leaving mid-contract policy:**

- **Host start**: lobby must have all connected players locked in
  (existing invariant); host chooses the contract, sees Section Coverage and
  locks in last; zero hour starts mission. Solo hosts start with one player.
- **New join after start: rejected** (`late_join_rejected` stays). New
  players cannot drop in mid-contract because scaling/frontage/objective
  state/lane assignment were fixed at start and adding a body mid-wave
  breaks fairness and narrative ("where did this Tommy come from?").
  Playtest assumption: a party gathers in LAN lobby before zero hour.
  (If drop-in is later demanded, add a "relief runner" joining only during
  the relief handover phase as a cosmetic/next-contract hook, not a combat
  mid-join.)
- **Reconnect of an already-started peer**: allowed for the same slot/peer
  during the reservation window; merc is frozen in place while offline
  (existing rule), host keeps its state/credits; on reconnect the client
  receives full snapshot and regains control. Do not spawn a replacement
  merc or allow a different peer to take the slot.
- **Disconnect during mission**: host freezes the disconnected player's
  merc (invariant edge case 3). The mission continues for remaining
  players. If relief completes while a peer is offline, their frozen merc
  is treated as **brought in with the section** (extracted, fees settled
  locally next time they open their game from the host-provided outcome
  payload/local journal) — no permadeath for a router blip, and no new
  "missing" state. Rationale: permadeath should come from gameplay, and
  host settlement already needs per-peer result payloads (sibling critique
  decision 10). If the user wants harsher stakes, alternative is "left
  behind" (not paid, no death); see decision 6.
- **Host disconnect/crash**: existing rule (session ends; deployment
  aborts unresolved, no rewards) stands for playtest; no host migration.
- **Player leaves voluntarily mid-mission**: treat as disconnect (frozen
  merc brought in at relief); host may abort instead. No drop-in
  replacement.

### 2.7 Multi-era generalization

No shared component should know the words "wire", "dugout", "barrage",
"trench", "signaller", "WW1" or any class. The general model is **work
primitives + era-pack data**:

| Layer | Shared (era-agnostic) | Era pack (e.g., WW1) |
|---|---|---|
| Kit catalog | Slot names (`primary`, `sidearm`, `tools`, `satchel`), standard/limited/lost-on-death, verbs list, trait references | Item ids/names/icons/models/audio/weapon stats/side availability; each item lists generic `verbs` tags it accelerates/enables and team values (`lane_power`, `overwatch`, `spotter`, `call_fire`, `revive`) |
| Section catalog | Generic semantic keys: `interact`, `channel`, `suppress_lane`, `revive`, `call_support`, `recon`, `reposition`, `carry`; coverage groups; work-credit keys; ping types (`enemy`, `look`, `move`, `on_me`, `need_help`, `cover_me`, contextual work tag) | Labels/copy/glyphs/SFX/VFX for each verb & credit ("Wire cut", "Bomb dugout", "Signaller", "Called fire"); role-label derivation rules from kit flags; ping callout strings |
| Mission data | Phase/clock/wave/objective primitives (already in `ww1_sector` pattern), generic `crew_tasks`, `lanes`, `field_stores`, `scaling` (1-7), `relief/withdraw` rule, `registered_fire` flag | Concrete tasks bound to node ids/wire/dugout/props, concrete lane roles/weights, base wave counts/repel times, store contents (valid era/side items), overrides per bracket |
| Runtime | Host-authoritative work progress, lane coverage/breach, downed/revive channel, store pickup, call fire, credits, relief/withdraw, pings/focus; snapshot shapes and RPC validation | Runtime hooks for anim/FX/audio/interaction prompts per verb tag (e.g., `cut_wire` uses wire-cut interaction, `call_support` uses telephone prop + barrage schedule) |
| UI shell | Generic Section Board layout, coverage strip logic, ping wheel, HUD marker/feed formatting, results debrief cards/citations | Tokens/copy/icons/labels; theme colors/fonts/glyphs via `EraThemeTokens`; era profile `content.catalogs` add `kit`, `section` |

A future era simply declares its own items with the same generic verbs/team
values (e.g., 1918 urban: `cut_wire` becomes "cut telephone line"; 1942
factory: "sabotage generator" uses `demolish`/`channel`; a sci-fi era could
use "hack terminal" `channel` + "drone spotter" `recon`) and its own mission
`crew_tasks`/lanes/stores/scaling. The shared rules never mention a WW1
class or verb; a synthetic second-era fixture (already the pattern in
`game/tests/fixtures/multi_era/synthetic_era_profiles.json`) must pass the
same pure rules tests with renamed verbs/labels. `core/section.py` +
`rules/section_rules.gd` have no `era == "ww1"` branches.

---

## 3. Concrete player-facing UX

Shared UI shell = existing Command Post flow and `EraThemeTokens`; every
string/glyph below comes from era copy/icon tokens; shared code only lays
out generic rows and reads data.

### 3.1 Command Post: Deploy / Section Board (before contract)

Add a **Section Board** panel to the Deploy/Orders flow (visible in all
lobbies; in solo it shows the one merc + solo hints):

```
SECTION BOARD                             2 / 7 LOCKED        [LOCK IN]
P1  Eamon Rourke "Paddy"   WOUNDED 70 HP    Rifleman / Stretcher-bearer
    SMLE · Webley · — · First-aid satchel      [glyphs: rifle, aid bag]
P2  Ada Ashby              FIT 100 HP        Bomber / Sapper
    SMLE · Webley · Wire cutters · Demolition satchel + smoke
    ...
SECTION COVERAGE (fast / fallback)
  Wire cut: P2 2.5s  (anyone 9s knife)      Dugout: P2 3s  (anyone 8s field charge)
  Report: P1 2s telephone  (strongpoint crank 12s)   Revive: P1 satchel  (none generic)
  Overwatch: — (two rifles pair = pin)       Call fire: P1 phone (registered: 2 lanes)
  ⚠ No observer: recon lanes generic 20s; registered call unavailable
  Field stores: assembly wire cutters + spare charge; strongpoint crank telephone
                                                        [DEPLOY / START]
```

- No class column, no role slots, no composition enforcement; only kit,
  person condition, derived soft-role label(s), and computed coverage.
- Warnings are one-line and non-blocking (missing reviver, missing fast
  verb, no registered call). The board is the "who brings what" summary;
  it removes tedious kit-building because each player only edits their own
  4 slots and the board computes the rest.
- Solo: board collapses to one card, shows "Solo contract: reduced
  garrison/lanes, generic fallbacks available" (no empty-slot shame, no
  "waiting for healer").
- Kit picker (same screen) shows item verbs in plain language next to each
  slot choice: "Wire cutters — cut wire 2.5s", "Demolition satchel — charge
  3s, 1 use", "Field telephone — report 2s, call fire 2s/registered 2
  lanes", "First-aid satchel — can revive". Limited stock and `LOST IF
  KILLED` warning per sibling model; era/side filtered, so no tech mismatch.

### 3.2 Orders / contract cards

Keep the order card sparse (mission/side/weather/time/risk/fee/optional
bonus/one-line intel) and add a single **Section tasks** line only when
it clarifies a new order (e.g., "Overwatch the wire · cut/breach · bomb the
dugout · hold the keep"). No long tutorial text; the first-run Field
Manual/onboarding gets one page per mechanic ("Kit is your job", "The
section leaves together", "Ping and cover").

### 3.3 In-mission HUD (minimal, readable)

- **Teammate strip** (existing top/side rows) gains a tiny kit/soft-role
  glyph before names: `[scissors] P2  BOMBER  [hp bar]`, `[aid] P1
  STRETCHER  DOWNED 18s`, `[phone] P4  SIGNALLER  2 HP`. Text/rows remain
  the same density; glyphs are from the era glyph map.
- **Contextual world prompts**: existing prompt frame shows local verb +
  time; if local kit has a fast binding show `Cut wire — 2.5s`, otherwise
  `Cut wire (knife) — 9s`; pressing and holding shows a shared work ring
  with the worker's name tag. Field charge pickup/target shows `Plant
  charge (field charge) — 8s`.
- **Ping wheel**: hold ping key opens 6 radial generic callouts + one
  contextual task slot at top; releasing places a world marker with icon,
  distance and short label from era copy for 6-8 s (persistent `Need help`/
  `On me` until reached or re-pinged); rate-limited; audio blip per type.
- **Host focus marker**: host's `Attack`/`Defend`/`Regroup` ping shows a
  persistent outlined marker and compass chevron for all; does not replace
  objective markers.
- **Downed/bleed UI**: downed player sees bleed countdown and "wait for
  revive — bleed 24s"; teammates see edge marker + `[aid] P1 DOWNED 24s`
  and when nearby a revive prompt `Hold E — Revive P1 (4.0s)`; reviver sees
  channel ring, can cancel by moving; if no qualified reviver is alive in
  the party, the downed prompt reads `No first-aid kit in section — bleeds
  out` (honest, not a hidden failure).
- **Relief/withdraw UI**: when relief is reachable and teammates are still
  out/downed, host/any player sees `WAITING FOR SECTION (2/4 at relief)` or
  `Hold E 3s — Abandon P1 & withdraw` with a confirmation ring and radio
  line; solo sees the normal `Hold E — Report to relief` prompt.
- **Work feed**: reuse existing radio/event feed with a thin event line
  budget: only major shared beats (whistle/zero hour, wire gap open, dugout
  down, MG pinned, wave inbound + lane directions, phone call fired,
  downed/revived, relief in sight). No kill feed, no score, no work-credit
  spam; subtitles + directional audio cues (existing audio architecture).
- **Accessibility/reduced motion/high contrast** use the shared tokens;
  ping/prompt/label formatting is pure helper functions for testability.

### 3.4 Results / debrief

Shared Results screen consumes `MissionResult` + per-peer outcome payloads
and renders (all labels from era copy):

```
JUNIPER TRENCH — OVER THE TOP (BRITISH COMMONWEALTH)
RELIEF HANDOVER — SECTION BROUGHT HOME                        2 WOUNDED, 1 KILLED

SECTION WORK
  Eamon Rourke  EXTRACTED · WOUNDED   wire cut · dugout · held 3 lanes
                  Kit returned (wire cutters, aid satchel)   Ledger +£150
  Ada Ashby     EXTRACTED · FIT       held 2 lanes · called fire (2 lanes)
                  Kit returned (wire cutters)                Ledger +£150
  Viktor Falk   KILLED AT JUNIPER     held 2 lanes · revived 1
                  KIT LOST: demolition satchel · £15 gratuity · Roll of Honour
  (if someone was downed at relief and abandoned:)
  NAME          LEFT BEHIND AT JUNIPER   no fee · KIT LOST · Roll of Honour
CITATIONS:  NO ONE LEFT BEHIND · WIRE AND WIRE · HELD THE LINE
OBJECTIVES: dugout bombed · strongpoint held · optional orders recovered
NEXT: Return to Command Post. Draft replacement / treat wounded.
```

- Personal cards keep sibling ledger/wound/kit outcome lines; no XP bars,
  levels, specialization rows, or player-level chips.
- `Section Work` line lists credits per person in plain words; citations
  are team-level and recorded in company journal/service record.
- `MissionResult` schema extension: keep `janus-mission-result-v1`
  fields, add `team` block (`player_count`, `scaling_bracket`,
  `citations`, `lane_breaches`, `relief_outcome`) and `players` per-peer
  block (`peer_id`, `merc_uuid`, `outcome`, `work_credits`, `revived_by`,
  `left_behind`); era-specific verb names live under `stats.extras` or
  localized from credit keys via era `section` catalog. Shared Results
  renders generic keys via era labels; synthetic-era test covers it.

---

## 4. Alternatives and tradeoffs evaluated

Assumptions: playtest redesign has no migration burden; 1-7 players use
LAN/direct host lobbies (no matchmaking/services/accounts per $0 + local
save invariants); each peer brings one merc from their own local company;
co-op is 1 host authoritative session with existing ENet transport; sibling
person/kit/ledger model is the baseline for "who owns what". If the user
rejects parts of the sibling model (e.g., wants to keep a shared company
locker instead of per-company lockers), the team framework still works as
long as kit verbs/traits/satchel-or-trait revive exist.

| Option | What it keeps/changes | Cost/risk | Verdict |
|---|---|---|---|
| **A. Rigid classes (current mapped 4)** | Class-locked weapon + revive; capacity table; familiar names | Low code churn; high design cost: pigeonholes, dead kit data, multi-era mapping debt, user dislikes it | **Reject** |
| **B. No roles at all (pure loadout, no labels/coverage)** | Everyone picks any gear; no derived labels or coverage board | Simplest UI; players cannot see who brings what in lobby/HUD; pickup groups duplicate/miss tools; roles still exist implicitly but illegible | **Reject alone**; keep only as implementation underneath C (labels computed, never locks) |
| **C. Soft kit roles + crew tasks + generic fallbacks + field stores + scaling + team relief (recommended)** | Derived labels, 4-slot kits/traits, work table, coverage board, pings, credits, bracket scaling | ~16-24 eng-days beyond sibling; tuning risk; needs runtime work; preserves flexibility/solo/multi-era | **Recommend** |
| **D. Forced co-op key-locks (only bomber cuts wire, only signaller revives, etc.)** | Strong role identity; every class has an exclusive key | Breaks solo parity (Gate 0 decision 6), breaks 5-7 odd compositions, punishes pickup groups; "missing role" failure | **Reject** (keep only revive as capability via any merc's satchel/trait) |
| **E. Co-op only (missions require 2+; solo gets AI squad or is disabled)** | Strongest interdependence | Violates "game must feel complete solo"; user asked solo good + encourage co-op; AI squad huge runtime/permadeath cost | **Reject** |
| **F. Optional AI section mates for solo** | Fills empty seats; lets solo experience revive/cover | Needs follower/cover AI not in slice; who owns death?; risks AI being better/worse; visual/perf load; can make solo feel like fake co-op | **Defer / reject for slice**; environmental field stores + solo scaling instead; revisit post-slice if playtests show solo lacks variety |
| **G. Shared party stash/company across players** | One pool of kit | Creates tech mismatch, ownership disputes, leech/loot drama, and contradicts local-save ownership; user explicitly dislikes shared-stash tech mismatch | **Reject**; each player's company/locker local; mission field stores are contract-only |
| **H. Revive rules:** (1) current Support-class-only; (2) any-player automatic proximity revive/no channel; (3) satchel-or-trait + 4 s channel + 25 HP cost + 30 s bleed + no self-revive; (4) solo self-revive consumable | H1 exclusive; H2 trivially forgiving; H3 team capability/channel; H4 would break extraction tension | H3 is low cost, matches sibling model, creates a 4 s cover beat, solo unchanged (no self-revive). H2 removes stakes; H1 contradicts no-classes; H4 weakens permadeath | **Recommend H3** (decision 1) |
| **I. Passive cohesion aura (nearby ally buff)** | Simple "teamwork" bonus | Invisible stat, promotes clumping in narrow trenches, fights lane splitting, awkward solo/7-stack scaling; not legible | **Reject**; use concrete credits/cover/relief instead |
| **J. Extraction rules:** (1) current any-player extract ends all; (2) each player walks to pad independently and extracts separately; (3) team relief requires all living at point + explicit abandon-downed decision | Shared stakes + Hunt-like decision | (2) splits team and lets host/early player abandon by accident; (3) one explicit button plus radio line | **Recommend team relief** (decision 2); solo hold unchanged |
| **K. Scaling:** (1) enemy HP/accuracy/damage scale; (2) fixed content all counts; (3) counts/lanes/sites/frontage bracket data | Preserves fair telegraphs/lethality; meaningful team roles; predictable tuning | (1) breaks lethality/fairness feel; (2) trivializes 7 or brutalizes solo; (3) needs per-mission data tuning but simple | **Recommend K3** (decision 5) |
| **L. Late join/drop-in:** (1) reject new joins (current invariant); (2) allow drop-in mid-contract; (3) reject new joins + reserved-slot reconnect; | Mid-contract join complicates scaling/objective state/narrative; reconnect fairness | (2) needs dynamic bracket/objective reconciliation and spawn narrative; (3) small reconnect hook using existing frozen-merc state | **Recommend L3** (decision 6) |
| **M. Matchmaking/lobby:** public queues/accounts vs LAN/direct host | Local saves + $0 + no accounts/telemetry invariant | Matchmaking conflicts with invariants; LAN/host direct is the existing path | **Reject matchmaking in slice**; host lobby + optional later shareable LAN/join code without paid services |
| **N. Random/Hunt-like "invested hunter" loss layer** | Squad wipes/gear loss stakes | Already carried by permadeath + kit loss + left-behind decision; no need for extra class/level carrot | **Adopt through sibling permadeath/ledger + team abandon stakes** |
| **O. Count brackets vs exact 1-7 data** | 5 buckets vs 7 entries | 4 brackets (1, 2-3, 4, 5-7) simpler but 2 vs 3 and 5 vs 7 feel different in lanes; exact 7 rows is one small JSON table per mission | **Recommend exact 1-7 entries** with shared defaults + mission overrides |

**One cohesive recommendation:** Option C + H3 revive + J3 team relief/
withdraw + K3 count/lane/site scaling + L3 no late join/reserved reconnect
+ exact 1-7 scaling + per-player local company (G rejected) + no passive
auras (I rejected) + no AI (F deferred) + no matchmaking (M rejected).

---

## 5. Prototype and evidence

**Artifact:** `tools/spikes/coop_section_prototype.py` (stdlib only, not
imported by `game/src`; deterministic 1 s tick; no sleeps/network).
Run: `python tools/spikes/coop_section_prototype.py` -> prints scenarios,
coverage, and `self-check: PASS` (verified on Windows, Python 3.13).

**What the model simulates (abstract, not gameplay-accurate):**

- Kit soft capabilities: fast/generic durations for `cut_wire` (9 s generic
  / 2.5 s cutters), `bomb_dugout` (8 s field charge / 3 s satchel),
  `report` (8 s runner / 2 s telephone), `stop_patrol` (25 s generic / 15-
  22.5 s specialists), `recon` (20 s generic / 8-16 s observer/signaller),
  `revive` (4 s channel, 30 s bleed, first-aid satchel or Stretcher trait,
  no self-revive); overwatch pin threshold 0.70 (rifle 0.35, observer
  spotter +0.35 with a firer, sniper 0.70, Lewis 0.72); lane defense power
  (rifle 3, bomber 3.4, Lewis 5, others 2.5-2.6, small-section prepared
  bonus) with lane weights and deficit->breach pressure/risk; generic
  strongpoint call-fire (one lane, 12 s fallback) vs signaller phone
  (two lanes if observer recon registered); field fallbacks baked into
  generic times.
- Mission beats: **The Push** (assembly, NML crossing with MG active until
  barrage shifts, wire cut or shell gap, bay1/dugout/traverse/bay2/
  strongpoint/report, counterattack waves + relief) and **Stand-to**
  (stand-to, patrol patrol-stop at sap head, lull recon, counterattack
  waves + relief), with bracket scaling from the table in section 2.6.
- Risk/downed: exposure tokens during pinned crossing/wire/dugout/lane
  breaches accumulate to deterministic downed events; downed agents are
  revived by the first capable free living teammate (4 s busy) or bleed out
  after 30 s; downed at relief is left behind.
- **Not modeled:** real movement/collision/geometry, actual ballistics/
  accuracy/weapons, enemy AI tactics beyond abstract pressure, real
  network latency, human error/voice coordination, art/feel/audio. Times
  are illustrative pacing for this spike, not final data; the prototype is
  a tuning hypothesis checker, not a replacement for playtests.

**Results (copy of output):**

| Mission | Scenario | n | Time | Outcome | Downed / Revived | Breach | Dead / Left behind | Notes |
|---|---|---|---|---|---|---|---|---|
| Push | solo rifleman | 1 | 11:43 | completed | 0 / 0 | 0.0 | — | generic wire/charge/report/call fire, 5 assault credits, 2 lanes |
| Push | solo rifleman rush | 1 | 02:35 | failed | 1 / 0 | 0.0 | P1 | runs into unpinned MG, downed and bleeds out |
| Push | duo rifle+bomber | 2 | 11:17 | completed | 0 / 0 | 0.0 | — | 2-worker trench, cutters save wire time |
| Push | trio rifle+bomber+signaller | 3 | 10:44 | completed | 0 / 0 | 0.0 | — | rifle+bomber pair overwatch pins MG, signaller crosses/cuts/bombs/reports |
| Push | 4 mixed | 4 | 10:05 | completed | 0 / 0 | 0.0 | — | Lewis overwatch frees 3 crossers; fastest baseline |
| Push | 4 riflemen | 4 | 10:22 | completed | 0 / 0 | 0.0 | — | pair overwatch; generic wire/charge/call fire; no role lock failure |
| Push | 4 mixed + leech | 4 | 10:11 | completed | 0 / 0 | 0.0 | — | leech credits `{}`; team slower than 4 active |
| Push | 7 mixed | 7 | 10:13 | completed | 0 / 0 | 0.0 | — | 4-lane/large scaling; all 7 get lane/assault credits |
| Stand-to | solo rifleman | 1 | 11:03 | completed | 0 / 0 | 0.0 | — | stops patrol, recons, holds sole lane |
| Stand-to | solo skips patrol | 1 | 07:15 | failed | 1 / 0 | 165.6 | P1 | wire cut => extra lane + 25% attackers; downed/bleeds out |
| Stand-to | duo rifle+bomber | 2 | 11:50 | completed | 0 / 0 | 0.0 | — | 2 lanes, patrol + recon split |
| Stand-to | trio rifle+bomber+signaller | 3 | 11:03 | completed | 0 / 0 | 0.0 | — | registered signaller call clears wave-3 lanes |
| Stand-to | 4 mixed + aid | 4 | 11:50 | completed | 0 / 0 | 0.0 | — | rifle/bomber/lewis/stretcher |
| Stand-to | 4 riflemen | 4 | 11:50 | completed | 0 / 0 | 0.0 | — | generic call fire saves wave 3 |
| Stand-to | 4 riflemen no call + aid | 4 | 12:30 | completed | 3 / 3 | 187.2 | — | one Stretcher trait revives all 3 downs; proves channel value |
| Stand-to | 4 mixed + leech | 4 | 11:50 | completed | 0 / 0 | 0.0 | — | leech zero credits; 3 active carry 4-player scaling |
| Stand-to | 6 mixed | 6 | 11:50 | completed | 0 / 0 | 0.0 | — | 4 lanes |
| Stand-to | 7 mixed | 7 | 11:50 | completed | 0 / 0 | 0.0 | — | 4 lanes + extra site; all 7 contribute |

**Coverage output (sample):**

- Solo rifleman: wire 9.0 s, dugout 8.0 s, report 8.0 s, patrol 25.0 s,
  recon 20.0 s, overwatch 0.35, revive none, call fire generic only.
- 4 mixed (rifle/bomber/lewis/signaller): wire 2.5 s, dugout 3.0 s,
  report 2.0 s, patrol 18.0 s, recon 16.0 s, overwatch 0.72 (Lewis) + three
  rifles 0.35, revive none (⚠ no satchel/trait in that lobby), call fire
  fast (signaller).
- 7 mixed (+observer/sniper/stretcher): recon 8.0 s (observer), patrol
  15.0 s (sniper), revive P7 (satchel), call fire P4 (signaller),
  observer+sniper pair overwatch >= 0.70.

**Findings:**

1. **No hard role locks needed:** all-rifle teams complete both missions
   using generic fallbacks + the strongpoint crank telephone; kits change
   speed/risk and which moments are comfortable, not whether the mission
   is possible.
2. **Specialization is still strongly felt:** Push 4 mixed 10:05 vs solo
   11:43; mixed4 has 0 breaches and distinct credits per person; signaller
   report 2 s vs solo 8 s; cutters 2.5 s vs 9 s; registered call clears two
   lanes for the trio.
3. **Solo is complete but tight:** patient solo finishes both within the
   15:00/14:00 limits and no deaths; two clear failure modes exist (rush
   MG at 2:35; ignore patrol at 7:15), giving solo a real decision space
   rather than a shared-lobby cakewalk.
4. **Revive matters and fits the no-class model:** one Stretcher trait
   turns a 4-rifle no-call defense from a 3-down wipe-risk into a 12:30
   completion with 3 revives; without aid capability those 3 downs are
   deaths.
5. **Scaling is non-trivial, not HP bloat:** 1 -> 7 changes lanes 1 -> 4,
   wave counts 0.40x -> 1.45x, frontage 1 -> 2, extra sites; team time
   stays ~10-12 min; extra bodies never trivialize the problem.
6. **Leech has no upside:** `4 mixed + leech` is slower than `4 mixed`
   on Push and the leech earns zero credits; scaling is by lobby count.

---

## 6. Architecture, data, playtest impact, effort and decisions

### 6.1 Clean playtest data/rules fields (no migration)

All data is fresh playtest content; no save migration is proposed here
(sibling spike handles save schema if adopted). Proposed additions /
reshapes are era-pack local:

1. **Kit/person data** (owned by sibling redesign; this spike adds team
   fields to kit items):
   - kit item: `id`, `slot`, `sides`, `standard`/`limited`, `verbs:
     {cut_wire: 0.28, bomb_dugout: 0.375, ...}`, `overwatch: 0.70`,
     `spotter: true`, `lane_power: 3.0`, `can_call_fire`, `can_revive`,
     `model/anim/audio`.
   - traits add team capabilities/modifiers (e.g., `stretcher_bearer`:
     revive without satchel, revive_time 0.75; `wire_wise`: wire_time 0.75).
   - No `class_type`, `capacity`, `ROLE_TO_CLASS`, specialization tables.
2. **`game/data/ww1/section_ww1.json`** (new era-pack catalog):
   - `verbs`: generic keys -> `{label, icon, credit_key, coverage_group}`
     (e.g., `cut_wire` -> "Cut wire", "wire_cut", "breach").
   - `role_labels`: priority rules deriving labels from kit flags
     (`primary.weapon_class`, `tools`, `satchel`, `can_revive`).
   - `pings`: callout ids -> labels; contextual verb prompt templates.
   - `credits`: keys -> labels/one-line formats for results; `citations`
     rules (`no_one_left_behind`, `wire_and_wire`, `held_the_line`,
     `registered`, `brought_them_in`).
   - `field_stores` catalog validation and `withdraw` copy.
3. **`game/data/ww1/missions_ww1.json`** (additive schema, validated):
   ```json
   "player_scaling": {
     "1": {"wave_mult": 0.40, "active_lanes": 1, "lane_power_mult": 1.70, "defender_mult": 0.70, "frontage": 1, "extra_sites": 0},
     "2": {"wave_mult": 0.55, "active_lanes": 2, "lane_power_mult": 1.20, "defender_mult": 0.85, "frontage": 2, "extra_sites": 0},
     "...": "3..7 explicit entries; validation requires all 1..7"
   },
   "crew_tasks": [
     {"id": "cut_wire", "verb": "cut_wire", "target": "wire_south", "required": false,
      "specialist_tag": "cut_wire", "specialist_seconds": 2.5, "generic_seconds": 9.0,
      "exposed": true, "payoff": "open_gap"},
     {"id": "bomb_dugout", "verb": "bomb_dugout", "target": "front_dugout",
      "specialist_tag": "bomb_dugout", "specialist_seconds": 3.0,
      "generic_seconds": 8.0, "generic_source": "field_store", "fuse_seconds": 3.0,
      "cover_bonus": "uncovered_risk"},
     {"id": "report_strongpoint", "verb": "report", "target": "front_strongpoint",
      "specialist_tag": "report", "specialist_seconds": 2.0, "generic_seconds": 8.0,
      "generic_prop": "crank_telephone", "generic_prop_seconds": 12.0}
   ],
   "lanes": [{"id": "comm_trench_east", "role": "comm_trench_east", "weight": 0.4}, "..."],
   "field_stores": [{"id": "assembly_store", "role": "rear_staging", "items": ["wire_cutters", "demolition_charge", "smoke_bomb"]}],
   "support_calls": {"registered_requires": "recon", "lanes_default": 1, "lanes_registered_signaller": 2, "generic_seconds": 12},
   "withdraw": {"mode": "team_relief", "abandon_downed": true}
   ```
   `ww1_stand_to` adds `patrol` task (`stop_patrol` 25 s generic / 15 s
   sniper etc.), `recon` task, `wire_cut_consequence` (+25% wave size +1
   lane), `lanes` + second sap lane for 6-7; `ww1_over_the_top` adds MG
   `overwatch` window/pin threshold, `wire` deficit, `barrage` backstop
   gap, `extra_sites` for 5-7 (e.g., second dugout chamber / far MG pit).
4. **`game/data/ww1/sector_ancre_juniper.json`**: add lane definitions with
   weights/anchors (existing `spawn_lanes` roles reused), `work_anchors`
   (telephone props, observation points, wire cut points, field-store
   crates, dugout cover positions), per-side symmetry validation.
5. **No changes** to player economy/person schema in this spike; no
   production files touched.

### 6.2 Shared rules, parity, validation

- New pure module `game/src/core/section.py` + GDScript mirror
  `game/src/rules/section_rules.gd` (stdlib/engine-free, deterministic,
  parity fixtures `game/tests/parity/section_coop_cases.json`):
  - `derive_roles(kit_flags) -> labels`;
  - `section_coverage(players_kit_flags) -> per-verb carriers/fallback/
    warnings`;
  - `resolve_scaling(mission_scaling, player_count) -> bracket`;
  - `work_seconds(agent_caps, task) -> seconds` (specialist/generic/trait);
  - `pin_strength(crew_caps) -> float` / `is_pinned`;
  - `assign_lanes(defenders_caps, lanes, weights, power_mult) -> coverage/
    deficits` (or leave real-time assignment to runtime; pure coverage math
    and breach rate are testable);
  - `revive_capability(kit_flags, traits) -> bool` replacing
    `CombatRules.can_revive_class` / `core.combat.check_revive_capability`
    (keep 25 HP/50 heal/30 s bleed; add 4 s channel timing);
  - `credits_aggregate(events) -> per-player credits/citations` and
    `can_abandon/relief_gate`.
- Validation in `game/src/content/loaders.py` and
  `ww1_validation.py` (and GDScript loaders):
  - every required crew task has `generic_seconds > 0` and either baseline
    kit access or a validated field store/prop (no role-locked required
    work); optional tasks may be specialist-favored but still generic-
    solvable; field stores only contain era/side valid item ids; scaling
    has all counts 1-7 with sane monotonic ranges; lanes referenced exist
    in sector; waves/lanes keys valid; `withdraw.mode == "team_relief"`
    supported.
  - negative fixtures: missing generic fallback, unknown item/verb, missing
    scaling key, kit item with unsupported slot, task with invalid target,
    scaling non-monotonic lanes.
- `INVARIANTS.md` proposal (only if user approves decision 1): line 12
  becomes "No regeneration - Mercenaries do not regenerate health. Downed
  mercs bleed out unless revived by another living merc carrying a
  first-aid satchel or the Stretcher-Bearer trait (no self-revive)." Other
  invariants stay unchanged (permadeath, host authority, friendly fire
  disabled, local saves, `$0`). State Ownership/Armory lock-in wording
  updates from class capacity to kit-slot/era validation (sibling change).
- No placeholder functions/classes; prototype lives only under
  `tools/spikes/`.

### 6.3 Host-authoritative network/snapshot requirements

- **Protocol bump** (current v3 -> v4 for this change set): start payload
  carries `mission_id`, `player_side`, `player_count`/bracket; lobby
  registration payload changes from `(class_type, max_hp)` to a validated
  per-peer merc snapshot `{merc_uuid, kit_item_ids, trait_ids, wounded,
  max_health}` checked against the active era/side content catalogs; host
  derives all capabilities itself (client cannot claim `can_revive`,
  `overwatch`, etc.).
- **Authoritative `section_state`** in mission snapshots (2-4 Hz compact):
  - `player_count`, `scaling_bracket`, mission phase/clock (existing sector
    state), crew-task states (target id, progress 0..1, worker peers),
    lane states/breach pressure, field-store contents/taken flags, active
    call-fire/registered flag, downed/bleed timestamps, reviving peer/
    target/progress, relief gate (`living_at_relief` bitmask or count),
    abandon/withdraw status, per-peer `credits` compact last-known (or only
    host-memory until Results to reduce snapshot size; Result payload
    carries final credits).
  - Reliable host broadcasts for one-shot events: `work_completed`
    (target, verb, credit peer), `wire_gap_open`, `dugout_planted`,
    `report_done`, `call_fire_lane`, `lane_breach_tick/wave_summary`,
    `downed`/`revive_started`/`revive_completed`/`died`/`left_behind`,
    `ping` (peer, type, pos, target), `focus_marker` (host only),
    `field_store_taken`, `relief_state`, `withdraw_confirm`.
  - Client request RPCs (validated by host: alive/not downed, range to
    target, capability/kit, phase, field-store state, cooldown):
    `request_begin_work`, `request_cancel_work`, `request_field_store`,
    `request_call_fire`, `request_revive`, `request_ping`,
    `request_withdraw_confirm`, `request_extract/relief`. Existing revive
    validation moves from `can_revive_class` -> host capability check plus
    4 s channel start/finish state (cancel on move/down/hit? design: cancel
    on downed or moving beyond range; damage hit-interrupt optional).
- **Reconnect**: host keeps frozen peer state; on reconnect send full
  snapshot (credits, downed/bleed, work ring if any, lane states) and
  resume; if the peer was mid-work, cancel and restore. Late new joins
  rejected by `GameSession` unchanged.
- **Results settlement**: host sends per-peer outcome payload (extracted/
  killed/left behind, credits, citations, optional completion, relief
  outcome) so each client's local company settles its own merc (sibling
  decision 10); host still authoritatively settles its own. Idempotent
  `mission_reward_claimed` guard applies per local company.
- **Determinism/sync tests**: snapshot round-trip, spoofed capability
  rejection, client work request out-of-range/downed rejection, revive
  channel timing, lane breach computation, ping rate limit, ENet headless
  smokes at 1/2/4/7 players for both missions and both sides (extend
  `net_smoke_driver.gd`), reconnect mid-work, late join reject.

### 6.4 HUD/networking event list and tests

- UI pure helpers to test (Python/GDScript): coverage strip formatting
  (warnings/no roles), soft-role label derivation, teammate row text/glyph
  selection, prompt verb/time formatting (specialist vs generic), ping
  wheel options/contextual slot selection, relief gate/abandon prompt,
  mission result team block/citation formatting, debrief player card text,
  text-density budgets (existing UI tests pattern).
- Events consumed by HUD/audio: `zero_hour`, `barrage_line/lift`,
  `mg_pinned/unpinned`, `wire_gap_open`, `dugout_charge_planted/destroyed`,
  `report_done`, `counterattack_warning`, `wave_spawned(size, lanes)`,
  `lane_breach`, `call_fire_fired(caller, lanes)`, `patrol_stopped/
  wire_cut_by_patrol`, `recon_done`, `downed/bleed_tick/revived/died/
  left_behind`, `relief_ready/relief_complete/withdraw_confirm`, `ping`,
  `focus_marker`, `field_store_taken`, `credit_gained` (feed only for
  notable ones).
- No new runtime dependencies; audio cues fit existing CC0 audio runtime
  manifest (whistle, telephone crank, wire snip, charge, flare, revive
  channel, ping blips, relief); any new recorded assets require provenance
  per standards.

### 6.5 Implementation slices, effort and risks

| Slice | Scope | Rough effort | Dependencies / risk |
|---|---|---|---|
| A. Pure rules + data + validation + parity fixtures | `core/section.py`, `section_rules.gd`, `section_ww1.json`, mission/sector schema extensions, loader validation, Python/GDScript parity, negative tests | 2-3 d | Low; no runtime dependency; can land behind rules only (Gate 0/1 discipline: pure rules allowed pre-runtime) |
| B. Command Post UI: Section Board/coverage/soft labels/kit verb copy + Results team debrief | Deploy board, Kit labels, Results cards/citations, copy tokens, UI tests | 3-4 d | Depends on sibling person/kit UI redesign and Gate 1 for final visual UI; keep minimal board if companion UI is in progress |
| C. Trench mission runtime: crew tasks, field stores, revive channel, lanes/breach, call fire, patrol/recon, team relief/withdraw, credits | `trench_mission` (in-flight) hooks; sector state extension; work animations/FX/audio hooks; solo bracket behavior | 6-9 d | Highest risk; depends on trench runtime landing; coordinate with sector rules owner; deterministic host state |
| D. Pings/focus/HUD markers + net sync + reconnect + Results payload | Ping wheel, teammate glyph rows, focus markers, snapshot/RPC/protocol bump, per-peer results, ENet smoke 1-7 | 3-5 d | Medium-high; protocol/ENet test matrix; UI text-density tests |
| E. Playtest tuning 1-7 + accessibility/manual QA | Bracket tables, timings, text/clutter passes, 1/2/4/7 sessions both missions/sides | 2-3 d | Depends on A-D; manual playtest |
| **Total** | | **~16-24 engineer-days** | Beyond sibling person/kit/ledger redesign; $0 new recurring cost; no paid assets required (new CC0/PD cues only if needed) |

**Risks & mitigations:**

- *Trench runtime schedule*: runtime is in-flight/pending Gates; keep
  slice A/B data/pure rules decoupled and feature-flag mission data until
  runtime exists; do not claim implementation before tests.
- *Soft roles re-create class feel by UI emphasis*: labels must stay
  secondary (tiny glyph/label), kits change every contract, no role slots/
  caps/warnings blocking deploy; playtest check "did anyone feel forced
  into a role?".
- *Kit scarcity vs "everyone brings best gun"*: limited per-company stock
  makes some items rare in a lobby; monitor if lobbies lack coverage often
  and adjust field stores/standard issue rather than adding party locks.
- *Balance/week*: bracket values and wave/lane/power math need real
  playtests; prototype is abstraction, not proof. Keep all numbers in era
  mission data + one test fixture so tuning is data-only.
- *Revive/withdraw griefing or accidental loss*: revive channel interrupt
  rules, explicit 3 s abandon hold + radio line, host validation; no
  silenced auto-abandon.
- *Ping/HUD clutter*: strict cooldown, max active pings, event-feed budget,
  subtitles optional; test text density/contrast.
- *Network complexity/cheating*: host derives everything, validates
  requests; snapshot primarily authoritative state; relay ping/focus via
  host.
- *Leech/free-rider*: scaling by lobby count and zero leech credits; if
  playtests show AFK grief, later add host "report idle/remove" (out of
  slice).
- *Solo fun*: run solo playtests both missions to verify 10-15 min,
  decisions matter, no chore; revisit AI companions only if needed post-
  slice.

### 6.6 Tests plan (when implemented)

- Python: `tests/unit/core/test_section_rules.py`, coverage/label/revive/
  scaling/work-time/pin/lane/credits; `tests/integration/content/
  test_section_validation.py` (positive/negative mission/sector/section
  data); parity fixture read by GDScript; prototype self-check stays a
  spike artifact only.
- GDScript: `tests/unit/section_rules_test.gd` parity, HUD formatting tests
  (`mission_hud_test.gd` additions), `results_debrief_test.gd`, kit/coverage
  board UI test, revive channel host validation test, ENet smoke extended.
- Manual playtest matrix: 1, 2, 3, 4, 5-7 players on Push and Stand-to,
  both sides; all-rifle lobby; no-reviver lobby; stretcher-trait revive;
  abandon-downed decision; leech; reconnect; late join rejected; text/
  accessibility read-through.
- Full local gates when implementing: `python tools/dev.py verify`,
  `test`, `coverage` (>=95% over `game/src`), multiplayer harness,
  `godot-test`, `net-smoke` lobby/mission. (Not run for this spike; only
  the standalone prototype was executed.)

### 6.7 Docs/config impact when adopted

- `docs/context/INVARIANTS.md`: line 12 wording (Support-only -> satchel or
  Stretcher trait revive; no self-revive) if decision 1 approved; line 45
  armory "Class-defined" capacity becomes kit-slot/era validation (sibling
  change).
- `docs/design/CORE_ROSTER.md` (no class/capacity; derived labels),
  `CORE_PROGRESSION.md` (superseded by sibling settlement/standing),
  `CORE_MISSIONS.md` (crew tasks/lanes/scaling/field stores/team relief/
  credits), `CORE_CONTRACTS.md` (optional bonus/section scaling/hard
  modifiers), `CORE_NET.md` (protocol v4, section_state, per-peer result,
  reconnect/reservation), `CORE_COMBAT` equivalents (revive channel/
  capability), `WW1_VERTICAL_SLICE.md` roles/acceptance language,
  `MULTI_ERA_ARCHITECTURE.md` era `content.catalogs` add `kit` +
  `section`, default game style guide for shared UI copy tokens,
  `CURRENT_STATE.md`, `CHANGE_MAP.md`, `STATE_OWNERSHIP.md`, story copy/
  onboarding/field manual text, `docs/spikes/README.md` index if desired.
- No migration work needed (playtest fresh data per user); if sibling save
  v4 is adopted, this spike's state (credits/citations) fits in local
  journal entries / result summary, not persistent combat state.

### 6.8 Decisions needed from the user (with recommended defaults)

| # | Decision | Recommended default | Impact if changed |
|---|---|---|---|
| 1 | **Revive rule**: replace Support-only with first-aid satchel OR Stretcher-Bearer trait, 4 s channel, 25 HP cost/50 heal, 30 s bleed, no self-revive; amend INVARIANTS line 12 | **Adopt as above** | Keep Support-only means keeping a class and failing this spike's premise; automatic proximity revive removes the cover beat/stakes; a solo self-revive consumable weakens permadeath |
| 2 | **Team relief/withdraw**: all living players at relief point + explicit abandon-downed decision (= death); replaces any-player-ends-mission extraction | **Adopt** | Keeping current any-player extract keeps "solos in a lobby" + accidental abandonment; per-player separate extraction splits the team |
| 3 | **Soft roles/kit labels + Section Coverage board**: derived labels, no caps, duplicates allowed, advisory warnings only | **Adopt** | No labels/coverage makes pickup coordination harder; adding role caps/slots reintroduces class-like friction |
| 4 | **Generic fallbacks + field stores**: every required crew task has a generic path; 1-2 contract-only field stores per mission; no required specialist lock | **Adopt with loader validation** | Specialist-only keys fail solo parity and 1-7 odd comps; no field stores risks dead ends when a kit is lost/unavailable |
| 5 | **1-7 scaling brackets**: exact entries per count; scale counts/lanes/frontage/extra sites only; no enemy HP/aim/damage scaling; solo prepared-position bonus | **Adopt bracket table as starting data** | Fewer brackets (e.g., 1/2-3/4/5-7) simplifies tuning slightly but flattens 2 vs 3 and 5 vs 7; HP scaling is rejected |
| 6 | **Join/leave policy**: no new late joins after zero hour; allow reconnect of started peer; offline merc at relief is brought in/extracted (no permadeath for disconnect); frozen merc + host continues; host disconnect ends | **Adopt** | Alternative offline-at-relief = "left behind" (not paid, no death) is harsher; harsh permadeath on disconnect is hostile for playtests |
| 7 | **Shared optional bonus/citations**: optional objective pays each extracted merc's company; Section Work credits recorded; citations team-level journal records only; no XP | **Adopt**, coordinating with sibling ledger/payout policy | If optional bonus is only for the player who did the optional action, teams may split/steal; if citations give combat bonuses they become a hidden progression grind (rejected) |
| 8 | **Optional shared "Section Work" visibility**: live feed only for notable events, no live scoreboard; full breakdown in Results | **Adopt** | A live per-player scoreboard invites arcade/toxicity and text clutter |
| 9 | **AI companions / matchmaking**: no AI section mates or matchmaking in slice; solo gets bracket 1 + generic fallbacks/field stores | **Adopt** | AI mates add runtime/NavMesh/ownership complexity; matchmaking violates local-only/$0/no-accounts assumptions |
| 10 | **Hard contracts as real modifiers** (no preliminary barrage/tighter time/extra patrol/more wire), shown risk/fee upfront; replaces hidden XP multiplier from sibling critique | **Adopt** (with sibling decision 6) | Keeping hidden `???` risk on 10-15 min permadeath runs is hostile; hard must change mission behavior not just multiplier |
| 11 | **Revive timing/channel specifics**: 4 s channel (3 s with Stretcher trait), cancel on movement/downed; damage interrupt optional | **Adopt 4 s channel + trait 3 s, cancel on move/downed**, no hit-interrupt in slice | Instant revive keeps it trivial; long channels frustrate in open lanes; hit-interrupt adds frustration at first pass |
| 12 | **Implementation order**: pure rules/data/validation first, then Deploy/Results UI, then trench runtime hooks, then HUD/net/pings, then 1-7 tuning | **Adopt**, respecting `WW1_VERTICAL_SLICE.md` gates (no broad UI rewrite before Gate 1 sign-off; pure rules can land first) | Bundling all into runtime increases risk and conflict with in-flight trench runtime/UI streams |

---

## 7. Honesty and verification

- **This is a design spike.** No production file under `game/src/`,
  `game/data/` or `game/tests/` was changed; the report does not claim any
  co-op system is implemented. The active game still runs classes,
  Support-only revive, fixed enemy counts and single-player extraction.
- **Prototype added:** `tools/spikes/coop_section_prototype.py` (stdlib
  only, not imported by `game/src`, deterministic with fixed 1 s ticks).
  Verified command: `python tools/spikes/coop_section_prototype.py` ->
  prints 19 scenarios + coverage for solo/4-mixed/7-mixed -> `self-check:
  PASS` on Windows, Python 3.13.
- **Self-check coverage:** deterministic repeat runs for Push and Stand-to;
  generic fallbacks exist for all required verbs with baseline rifleman
  values; overwatch synergy (rifle alone < pin, rifle+observer >= pin,
  sniper/Lewis alone pin); satchel/trait revive capability and no-self-
  revive bleed-out; wire-wise trait timing; solo baseline completes Push
  <=900 s and Stand-to <=840 s with no deaths; 4 mixed beats solo time and
  credits wire/dugout/overwatch/report; all-rifle teams complete both
  missions; 1-7 scaling non-trivial (>10 min at 4/7); rushing solo produces
  downed/failed; leech has zero credits and slows Push; skipping patrol
  endangers solo defense; 4-rifle no-call + aid scenario revives 3 downs.
- **What was not run:** full pytest/GDScript suites, `dev.py verify`,
  coverage, Godot/ENet smokes (no production code/data touched, per spike
  instruction); no human playtest, real geometry/movement/ballistics/AI,
  latency or feel validation. Those come when this becomes an
  implementation PR with the normal gates and playtest matrix.
- **Sibling reference:** `docs/spikes/MERCENARY_SYSTEM_CRITIQUE.md` at commit `0481e6c` is
  referenced from commit `0481e6c`; it is intentionally not committed on
  this branch. This spike depends on its person/kit/trait/ledger direction
  but does not re-specify personal economy.
