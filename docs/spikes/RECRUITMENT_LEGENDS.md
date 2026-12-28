# Recruitment Tiers, Legend Retirement & Hall of Fame Spike

**Status:** Design spike / recommendation only. Nothing under `game/src/`,
`game/data/`, `game/tests/`, `site/` or `project.godot` is changed; the shipped
playtest still runs levels/classes/rarity/XP and save schema v3. The executable
artifact is the deterministic prototype
`tools/spikes/recruitment_legends_prototype.py` (self-check passes; see
section 8).
**Branch:** `spike/recruitment-legends` (based on `main` `8e4c01b`), not pushed,
not merged.
**Date:** 2026-12-28
**Owns:** recruitment quality/flaw tiers and currency affordability (draft
intake, paid notices, free floor, costs, sinks, anti-exploit); Legend
eligibility/deeds, retirement (veteran vs Legend), Hall of Fame vs Roll of
Honour and home-base/Command Post presence. Bridges the economy/retention and
multi-era company identity. This is a fresh playtest design with **no save
migration** and **no real-money monetization**.
**Inputs / supersedes for this scope:**
- `0474256:docs/spikes/MERCENARY_HUNTER_MODEL.md` (personal ready-made
  mercenaries, signature kit recipe, 2-trait draft, extraction-gated ledger;
  its recruitment, economy and retirement sections are extended/replaced here).
- `d7858c2:docs/spikes/COOP_WITHOUT_CLASSES.md` (Section Work, soft kit roles,
  host-authoritative credits/citations; deed hooks consume its per-person work
  events).
- `0481e6c:docs/spikes/MERCENARY_SYSTEM_CRITIQUE.md` (no levels/XP/classes/
  rarity/skill trees/shared stash; keep).
- Sibling era-kit spike owns the exact kit-family/pattern taxonomy; this spike
  treats kit patterns as era-pack data and only adds tier-driven starting mods
  and draft rules.
**Related:** `docs/context/INVARIANTS.md`, `docs/design/CORE_ROSTER.md`,
`CORE_CONTRACTS.md`, `SAVE_SYSTEM.md`, `MULTI_ERA_ARCHITECTURE.md`,
`MULTI_ERA_DROP_IN_GUIDE.md`, `WW1_VERTICAL_SLICE.md`.

---

## 0. TL;DR recommendation

The user's instincts are right: keep a **free floor that never blocks play**,
let currency buy **better, more reliable mercenaries**, and let valuable
mercenaries **earn a retirement/Hall of Fame moment**. The danger is in how
those are implemented: strict "free = trash / paid = good" tiers create
pay-to-win and feel bad when broke; multi-positive gacha cards inflate traits
until nobody reads them; "retire for money" can become the best money engine
and remove your coolest mercs from play; cosmetic-only Halls leave the Hall
empty because nobody retires; and a wandering-NPC Hall is a large art/scope
hook if it is treated as a separate feature.

**Recommended cohesive model (four parts):**

1. **Four bounded quality tiers, not rarity/gacha.** `Volunteer` (free intake),
   `Contractor` (£40 notice), `Specialist` (£80), `Renowned` (£140), plus the
   free `Founder` start. Trait count is capped at **3 total traits** and
   generation enforces non-overlapping modifier axes + a 0.75–1.25 combined
   modifier clamp. Paid tiers buy **consistency and agency** (fewer/cleaner
   flaws, extra positive, mild-only flaws, guaranteed 1 starting bonded mod),
   not a different power class. A `Specialist` is 2 positives + 1 flaw;
   `Renowned` is 2 positives + 1 **mild-only** flaw + 1 guaranteed starting
   mod. Free `Volunteer` is 1 positive + 1–2 flaws (any).
2. **Free floor is always deployable; hiring currency is optional.**
   Fresh company = 1 free Founder + 3 free `Volunteer` intake candidates. Each
   settled contract refreshes the free intake; there is **no free refresh
   button** and no paid reroll slot machine. If the roster is empty, 3 free
   `Volunteers` are always generated immediately at £0 (even at £0 funds).
   Paid **notices** are limited to **one per contract cycle**; posting a notice
   pays the tier fee once and generates **2 candidates** of that tier to choose
   from. Quitting/reloading cannot reroll anything (persisted in the save).
3. **Deeds define Legends; retirement is a real choice, not the optimal money
   printer.** A mercenary earns **Legend-Elect** status through service
   (`3` extractions with objectives complete + `3` distinct deeds including
   `1` notable/risky deed; no XP/levels). Deeds are host-computed from mission
   objectives and Section Work events (took the strongpoint, bombed the dugout,
   hard extraction, wire under fire, held the line, flawless hold, brought
   home, optional objective, saved ally, etc.). Once Legend-Elect, the player
   chooses at Command Post:
   - **Keep serving**: stays deployable with a visible Legend-Elect badge; can
     earn more deeds; death sends them to the **Roll of Honour** (marked
     "Fell before retirement"), never the Hall.
   - **Retire as Legend**: one-time bounded pension (`£40 + £15 × extractions +
     £10 × hard extractions + £5 × distinct deeds`, capped **£150**), a
     **Hall of Fame** record/plaque/keepsake (cosmetic; no combat or stacking
     economy bonus) and a place in the Command Post Hall. A regular
     **Veteran retirement** is available to any living merc at any time
     (`min(£40, £10 × (extractions − 1) + £10 × hard extractions)`, £0 with no
     extractions) and goes to the Veterans roll, not the Hall.
4. **Hall of Fame is part of the Section/home Command Post, not a separate
   screen or AI system.** Retired Legends appear in a small showroom/diorama
   alcove inside the existing Command Post Section view (reusing existing
   committed character preview models in era-appropriate retired uniform with
   their personal look/keepsake; idle pose first, ambient wandering later),
   paired with an accessible structured plaque list. The Roll of Honour wall
   lists the fallen. Currency sinks beside notices/treatment/gratuities are
   cosmetic legacy fixtures and a Company Benevolent Fund (prestige-only).

**What changes from the earlier Hunter-model proposal:**
- Replace the single optional £25 "specialist notice" redraw with **tiered
  notices** (£40/£80/£140, 2 candidates, once per cycle, any open slot).
- Make the free pool explicitly **Volunteer tier with 1–2 flaws** and add the
  **emergency free refill** guarantee.
- Keep retirement to Veterans but add **Legend-Eligibility criteria**, a
  **two-path retirement decision**, bounded **Veteran/Legend pensions**, and
  **Hall of Fame vs Roll of Honour** persistence.
- Add **deed/citation tracking** for Legend status (no XP, no levels).
- Add **cosmetic legacy sinks/Benevolent Fund** so funds do not pile up with
  nothing to spend on after the roster is full.

Estimated incremental effort over the base personal-merc/ledger slice:
**~7–12 engineer-days** (rules/data/save deltas 2–3; UI hiring/legend/Hall
2.5–4; Hall/home-base showroom 1–2; co-op deed propagation + tests 1–2;
tuning/QA 0.5–1) on top of the earlier ~14–22 day person/kit/economy baseline
(combined ~21–34 engineer-days). `$0` external cost, no real-money purchases,
no new runtime deps. Decisions needed are in section 7.

---

## 1. Critique: user feedback + earlier model

### 1.1 Baseline from the earlier Hunter-model spike (`0474256`)

| Area | Earlier recommendation | Gap this spike addresses |
|---|---|---|
| Draft | 1 founder + free 3-candidate draft each settled contract; each candidate 1 positive + 1 positive-or-flaw (55/45); free sign; no free refresh; optional £25 notice once/cycle | No quality tiers; no way to spend currency for a better hire; paid agency is a flat redraw; free pool has no flaw-count identity |
| Traits | 8 positives, 5 flaws; 2 traits total; no numeric growth; field mods earned | No guard against overlapping modifiers or tiered trait budgets; flaws are mostly raw penalties |
| Economy | Start £120; fees £120/£180; optional +£30; gratuity £15 (clamp 0); treatment £15; notice £25; no gear shop | Only two small sinks (treatment/notice); after roster full, cash has no purpose; no pension; no legacy sink |
| Retirement | Voluntary retirement to `veterans` list (kit leaves with them), no reward, no criteria | No incentive to retire, no Legend status, no Hall of Fame; "hang around" and "retire for money" feedback unaddressed |
| Deeds/recognition | Cosmetic medals derived from counters (Baptism of Fire, Hard Contract Bar, etc.) | No deed checklist, no Legend threshold, no "when can they retire as Legend" UI state |
| Draft state | `draft` pool, `draft_cycle`, `notice_used` | Needs intake/notice split, tier fields, deed records, Hall/memorial snapshots, legacy fields |

### 1.2 Critique of the user's recruitment feedback

User feedback: *"I don't want to be blocked from playing because you are out
of money, but I also want to be able to spend the in-game currency to get
better mercs. So, free merc with random negative trait or two could be good up
to some higher rarity with maybe only one negative trait and multiple positive
traits - I like this kind of idea."*

**What is right:**
- A guaranteed free pool + optional paid quality solves the "blocked from
  playing" risk without removing currency meaning.
- Linking quality to **more positives / fewer flaws** is legible: a player can
  see exactly why a Specialist costs more than a Volunteer.
- "Up to some higher rarity with only one negative trait and multiple positive
  traits" gives a clear aspirational ladder (our `Specialist`/`Renowned`).

**Dangers to design out:**

| Danger | What goes wrong | Correction in this design |
|---|---|---|
| **Strict "free = trash, paid = good"** | If free Volunteers have 2 heavy flaws and paid tiers have 2 strong positives + 1 mild flaw + a mod, a broke player feels punished and never signs free mercs; if the roster is empty and funds are 0 it reads as a soft-lock even if technically playable | Free floor is always deployable and *complete* (era-legal kit + 1 positive); flaw effects are small (≤15% one axis) and don't disable baseline mission actions; paid edge is mostly reliability/agency, not raw combat ceiling; emergency refill of 3 free Volunteers whenever roster is empty |
| **Pay-to-win feel / snowball** | Currency buys raw power; richer players run harder contracts and buy stronger mercs forever; co-op peers with paid mercs look strictly better | Bounded trait budget (max 3 traits; no overlapping modifier axes; combined clamp 0.75–1.25); Renowned's edge over Specialist is `mild-only flaw + guaranteed 1 bonded mod` (~1 mod, not a new power tier); notice is 1/cycle and costs 1/3–1.17 of a contract fee; no real money, no premium currency, no weapon/kit rarity tiers |
| **Trait-count / text inflation** | Volunteer 2 flaws + 1 positive, Specialist 3 positives + 1 flaw, Renowned 4 positives + 1 flaw… cards become a wall of chips; multipliers compound; balance/parity explodes | Hard cap **3 traits total** for every tier; UI shows positives then flaws with one-line plain effects; traits must map to live mission hooks; cut unhooked traits from slice catalog; no more than 2 positives ever |
| **Boring negative stat penalties** | Flaws that only read "-10% aim" make a free merc feel like a damaged good; players just avoid them; flaws don't create stories | Flaws are small and mostly conditional/behavioral in copy (hearing, long-range spread, sprint, reload vs stationary spread quirk, shock delay, suppression recovery, aim settle); one flaw (`By the Book`: slower reload, better stationary spread) is a genuine trade-off quirk; future era packs can add more quirky flaws; top tier only draws **mild** flaws |
| **Slot machine / unlimited rerolls** | Free refresh or cheap redraw turns candidate choice into RNG grinding; quitting/reloading rerolls; paying to skip bad RNG with no visible guarantee feels like gacha | Free intake only refreshes on a settled contract; paid notice is limited to once per cycle, generates **2 candidates** of the chosen tier so you pick a person rather than a single box, traits are 100% visible before signing, and all candidates persist in the save |
| **Quality vs roster cap/bench** | Roster cap 3 with 1 deployed means most paid hires sit on bench; if free mercs are adequate, why ever pay? If paid mercs are needed, roster full blocks spending | Cap stays 3 (1 deployed + 2 bench); paid notices are only postable with an open slot; retirement/death opens slots; paid tiers sell **quality of the next person you need** (replacement or upgrade), not an infinite bench; currency can also go to treatment/legacy; if playtest shows funds pile up, legacy sinks absorb it (no gear shop) |
| **Quality vs kit quality** | Making higher tiers come with limited/stronger kit items turns recruitment into a gear shop and overlaps the sibling era-kit spike; cross-era kit legality gets messy | **Tier never changes kit legality or weapon stats.** Every tier gets a complete era-legal signature pattern from the era pack (sibling spike owns the taxonomy). Tier may add a **bonded field mod** (existing capped 2-slot personal mod system, max 1 at hire) and pattern variety is drawn distinct within an intake/notice pair; no tier-exclusive weapon/kit families |
| **Free floor exploit / grinding** | If free Volunteers are instantly available forever, a player could churn them for retirement cash or treat mercs as disposable | Fresh merc with <1 extraction retires for £0; pensions are service-gated and capped; churn loop verified in prototype to leave ledger unchanged; free intake is finite per cycle (3) except when roster becomes empty/broke (then refill) |
| **Bankruptcy / can't deploy** | Treatment, gratuity or notice costs could drive funds negative or leave no way to recruit/deploy | Ledger clamps at 0; treatment costs `min(£15, funds)` (never blocks; wounded can always deploy at 70 HP); gratuity `min(£15, funds)`; deployment never costs money; emergency free intake refill; notice requires funds and refuses without deducting; no debt mechanic |

### 1.3 Critique of the user's Legend/retirement/Hall feedback

User feedback: *"I also want to have some sort of incentive to keep playing
with valuable mercs. I like the idea of retiring them for money perhaps, but
they also like hand around in like the hall of fame. Maybe they wander around
your homescreen or something not sure. We would need some system to identify
when they can be retired as legends."*

**What is right:**
- A visible legend/retirement goal gives valuable mercs a long-term arc beyond
  "don't die".
- A physical Hall/home-base presence fits the company fantasy and gives the
  Command Post life.
- Explicit retirement criteria are necessary; otherwise players either never
  learn the rule or accidentally lose a favourite.

**Risks and corrections:**

| Risk | What goes wrong | Correction |
|---|---|---|
| **Selling Legends becomes the optimal money engine** | If Legend pension is large and eligibility is easy (or counts any contract), the best play is to churn free Volunteers until eligible, retire for cash, repeat → infinite/dominant money loop; richer players snowball | Pensions are **service-gated** (need ≥3 live extractions + 3 distinct deeds incl. notable for Legend; ≥1 extraction for any veteran pension) and **bounded** (Veteran ≤£40, Legend ≤£150); a Legend's pension is far below the fees from keeping them for another contract (standard £120 / hard £180); prototype asserts total pensions ≤ fees earned and free churn yields £0; Legend retirement pays **less cash than continuing to earn** |
| **Retiring removes the coolest mercs from play** | Every Legend immediately cashes out and disappears; the player's best person is gone; the company's active roster is all strangers; "incentive to keep playing with valuable mercs" collapses | Make **keep serving** a first-class choice: eligibility is a permanent badge/state, not an auto-retire; a Legend-Elect can keep deploying and earning deeds (and can retire later at any Command Post visit); retirement confirmation shows both options; no retirement timer/forced exit; death risk is the counterweight, not a nudge |
| **Cosmetic-only Hall gives no incentive** | If retiring gives only a text plaque and no money, players keep the Legend forever (death is the only exit); Hall stays empty and the feature looks dead | Two-path retirement: **ordinary Veteran retirement** pays a small pension; **Legend retirement** pays a larger bounded lump sum + guaranteed Hall entry/keepsake/plaque; Hall is visible in the home Command Post, not buried in a menu; if playtests still show no retirements, tune the pension/prestige rather than adding stacking combat bonuses |
| **Large pension/legacy perks over-reward retiring** | If Legend retirement grants a permanent company-wide damage/cash bonus per Legend, the optimal play is to farm short-lived Legends and stack bonuses | **No stacking combat/economy perk** for Hall entries. Hall is prestige/cosmetics/home-base presence + bounded one-time cash. Optional future: purely cosmetic fixtures/plaques; never a fee multiplier or stat buff |
| **Death vs retirement tension** | If retirement is safer *and* pays well, nobody keeps a veteran in play; if death gives nothing, losing a Legend-Elect feels purely bad and players may retire too early out of fear | Risk/reward is explicit: keep serving earns more fees and deeds but death sends them to the **Roll of Honour** ("Fell before retirement", not Hall); retiring locks in the Hall/keepsake/pension but ends their service. Both outcomes are recorded visibly (Hall vs Roll of Honour) so the choice is meaningful and story-rich |
| **Retirement with no criterion / accidental retirement** | Player clicks Retire on a beloved merc by mistake or doesn't know why they can/can't retire as Legend | Dossier shows a **Legend eligibility checklist** (extractions x/3, distinct deeds x/3, notable deed ✓/—), tier badge (`VETERAN`/`REMARKABLE`/`LEGEND-ELECT`), and disabled/enabled retire actions with reasons; retirement opens a confirmation modal with pension, Hall/veterans consequence, irreversibility + hold-to-confirm; retire is only in Command Post dossier (never on deploy/results quick actions); blocked while deployed |
| **Wandering NPCs on home screen = scope/asset creep** | Full home-screen AI wandering, unique faces, per-era showroom scenes could become a multi-week art/animation spike before the feature proves fun | Slice 1: **Hall alcove inside the existing Command Post Section view** with up to 3 retired Legends displayed using existing committed character preview models (era-appropriate uniform/helmet from profile + personal look) in an idle/showroom pose, plus a structured plaque list; bespoke wander/idle animations, trophy meshes and home-scene diorama upgrades are later art polish |
| **Hall across eras** | Separate per-era halls fragment identity, or a WW1 legend disappears when the active era changes | `hall_of_fame` is company-global and stores `retired_era_id`/`retired_side`; the Hall shows every retired Legend with their era/side uniform; new eras add candidates/deeds without wiping the Hall |
| **Deeds become a second XP grind** | Repeating trivial objectives 50 times would farm Legend | Eligibility counts **distinct** deeds (set) and requires at least 1 **notable** deed (hard extraction, optional objective, wire under fire, flawless hold, brought home, saved ally, no one left behind); repeated deeds are recorded for history but do not increase eligibility; deeds need real mission hooks, no kill-count/XP/damage grind |

### 1.4 Design principles (the contract for implementation)

1. **Free floor, paid ceiling of consistency** — never block play; never sell a
   different power class.
2. **3 traits max, small effects, no overlapping axes** — every trait is a
   one-line decision, not a stat spreadsheet.
3. **Deeds are the resume; no XP/levels** — Legend status is a concrete,
   visible checklist of actual mission deeds.
4. **Retirement is a choice with two recorded endings** — Hall of Fame
   (living Legend) vs Roll of Honour (fallen), both persistent.
5. **Money has sinks and no infinite loops** — bounded pensions, clamped
   ledger, optional cosmetic legacy + Benevolent Fund; no gear shop.
6. **Hall is part of Command Post, data-driven and era-global** — reuse
   existing previews; text + list cards are the accessible source of truth.
7. **Host authority for mission facts; local ownership for company state** —
   each player's company settles its own roster/ledger/hall; deeds come from
   host-authoritative mission/Section Work events.

---

## 2. Recruitment quality system

### 2.1 Tier table (recommended defaults)

| Tier | How obtained | Cost | Candidates generated | Positives | Flaws | Flaw restriction | Starting bonded mod | Kit pattern |
|---|---|---:|---:|---:|---:|---|---|---|
| **Founder** | Fresh company, free, once | £0 | 1 (auto) | 1 | 1 | any | 0 | fixed line-rifle pattern |
| **Volunteer** | Free intake, refreshed each settled contract; emergency refill if roster empty | £0 | 3 per cycle | 1 | **1 (65%) or 2 (35%)** | any | 0 | 3 distinct patterns across intake |
| **Contractor** | Paid notice | **£40** | 2 per notice | 1 | 1 | any | 10% chance of 1 | distinct patterns across the 2 |
| **Specialist** | Paid notice | **£80** | 2 per notice | 2 | 1 | any | 35% chance of 1 | distinct patterns across the 2 |
| **Renowned** | Paid notice | **£140** | 2 per notice | 2 | 1 | **mild flaws only** | **guaranteed 1** | distinct patterns across the 2 |

- **Signing is free after the notice/intake.** The notice fee buys the
  candidates, not the signature; no double charge. Signing requires an open
  roster slot.
- **Hard cap: 3 traits total** on every mercenary. No tier ever has more than
  2 positives; Renowned's "higher" feel comes from a mild-only flaw and a
  guaranteed bonded mod, not from a fourth trait.
- **Flaw count roll**: Volunteer picks uniformly between 1 and 2 flaws; all
  other tiers always exactly 1 flaw.
- **Bonded mod roll**: if the template rolls/guarantees a mod, one id is
  chosen deterministically from the shared field-mod catalog; max 1 at hire
  (the normal in-play cap of 2 still applies, earned from hard/optional
  extractions). A Renowned's guaranteed mod is part of that same cap.
- **No real-money currency, no premium currency, no skins shop, no gacha
  boxes.** `$0` recurring cost and local saves stay binding.
- **Kit legality never depends on tier.** Every tier draws from the era
  pack's complete signature patterns (all era/side legal through the personal
  kit recipe resolver). Tier does not add rare weapons or alter kit families;
  the sibling era-kit spike owns the exact pattern/family list. The prototype
  uses the six WW1 patterns from the earlier spike (`line_rifleman`,
  `trench_marksman`, `trench_bomber`, `signaller`, `stretcher_bearer`,
  `machine_gunner`) as placeholder ids.

### 2.2 Trait catalog (shared; example slice values)

**Positives** (all 8 existing from the earlier spike; each must have a live
mission hook in the shipped slice, otherwise cut from the catalog):

| Id | Label | Plain effect | Modifiers |
|---|---|---|---|
| `steady_hands` | Steady Hands | Bolt cycle and aim settle 0.9x | `aim_time 0.9`, `bolt_time 0.9` |
| `keen_eye` | Keen Eye | Sight spread −15%, spotting range +20% | `spread 0.85`, `spot_range 1.2` |
| `wire_wise` | Wire Wise | Wire/obstacle work 0.75x even without cutters | `wire_time 0.75` |
| `stretcher_bearer` | Stretcher-Bearer | May revive without a medical kit; revive 0.75x | `revive_time 0.75` + revive unlock |
| `keeps_cool` | Keeps Cool | Suppression buildup 0.75x | `suppression 0.75` |
| `quick_step` | Quick Step | Sprint speed +8%, stamina cost −10% | `sprint_speed 1.08`, `stamina_cost 0.9` |
| `trench_sense` | Trench Sense | Barrage/ambush warnings 20% earlier | `warning_time 0.8` |
| `scrounger` | Scrounger | Reserve ammo +10% | `reserve_ammo 1.1` |

**Flaws** (existing 5 + 2 added for variety; values ≤15%, no health/kit
disabling; `mild` flags drive Renowned):

| Id | Label | Severity | Plain effect | Modifiers |
|---|---|---|---|---|
| `hard_of_hearing` | Hard of Hearing | mild | Hearing/callout range 0.85x | `hearing 0.85` |
| `short_sighted` | Short-Sighted | mild | Long-range spread +15% | `spread_long 1.15` |
| `game_leg` | Game Leg | mild | Sprint speed 0.9x | `sprint_speed 0.9` |
| `by_the_book` | By the Book | mild (quirk) | Reload 1.1x slower; steady-position spread 0.95x | `reload_time 1.1`, `spread_stationary 0.95` |
| `green` | Green | rough | First shock reaction 1.15x slower | `shock_delay 1.15` |
| `shaky_nerves` | Shaky Nerves | rough | Suppression recovery 1.15x slower | `suppression_recovery 1.15` |
| `heavy_handed` | Heavy-Handed | rough | Aim settle 1.15x slower | `aim_time 1.15` |

- **Flaw design rule:** flaws are small constraints or trade-off quirks, not
  "this merc is unusable"; copy always says the plain effect, never hidden.
- **Generated trait set rules** (enforced in pure rules + validator + parity):
  1. No duplicate trait ids.
  2. No two traits on the same candidate may touch the same modifier axis
     (e.g., `quick_step` + `game_leg` is rejected during generation; the
     generator picks non-overlapping axes from the pool). This keeps effects
     legible and prevents compounding.
  3. Why **mild-only** for Renowned: rough flaws (`green`, `shaky_nerves`,
     `heavy_handed`) are the ones most likely to make a fresh merc feel broken;
     removing them from the top tier is a consistency/quality-of-life edge.
  4. Field mods may overlap a trait axis (e.g., Steady Hands + Wrapped Grip);
     the resolved modifier for every numeric key is clamped to **0.75–1.25**
     in total so no stack runs away, and parity fixtures cover the clamp.
  5. Cut any trait whose modifier keys are not consumed by the active runtime
     hook; dead chips are not allowed.

Field mods (existing 6, `company_traits.json`): `sighting` (spread 0.85,
spot_range 1.15), `wrapped_grip` (aim_time 0.9), `extra_pouches`
(reserve_ammo 1.15), `wire_gloves` (wire_time 0.8), `field_dressing`
(revive_time 0.85), `light_trigger` (bolt_time 0.92).

### 2.3 Hiring board, intake, notices and free floor

**State:** `company.intake` (3 `Volunteer` candidates), `company.notice`
(optional `{tier, cycle, cost, candidates: [2]}`), `company.cycle`,
`intake_nonce`, `notice_used_cycle`, `notice_nonce`.

**Flow:**
1. **Fresh company:** Founder + 3 free Volunteers. Founder is free, complete,
   deployable immediately; the free intake exists so the first choice is
   meaningful even at £0.
2. **Free intake refresh:** on every settled contract (extracted, failed
   alive, or killed), `cycle += 1`, the notice expires, and 3 new Volunteers
   are generated deterministically for the company's active era.
   - No refresh button. Quitting/reloading does not reroll (persisted).
   - Signing a Volunteer removes them from intake; the pool does not refill
     until the next settled contract (or the emergency refill below).
3. **Paid notice (Hiring Hall):** visible only when a roster slot is open:
   - Choose tier (`Contractor £40`, `Specialist £80`, `Renowned £140`) and
     press `POST NOTICE`; requires `ledger ≥ cost` and
     `notice_used_cycle != cycle`.
   - Deducts cost immediately, generates **2 candidates** of that tier (two
     distinct patterns, deterministic from `(seed, cycle, notice_nonce, era,
     tier)`), persists them.
   - Sign either candidate free if a slot is open; the other remains visible
     until signed or until the next settlement clears it. If roster fills
     before signing both, the notice panel shows `SECTION FULL — retire or
     wait`.
   - Once per cycle (no notice spam). No reroll after seeing the two
     candidates (next chance is next cycle).
   - If roster is full, the button is disabled and nothing is charged.
4. **Emergency free floor:** whenever the roster is empty and the intake is
   empty (after a death/retirement or on a loaded save in a bad state),
   `ensure_free_floor` immediately generates 3 free Volunteers with no cost
   and logs an `emergency_volunteer_intake` zero-amount ledger entry.
   - Also if roster is empty but intake still has Volunteers, they remain
     signable for £0.
   - This guarantees solo and co-op players can always field a mercenary
     after any wipe/bankruptcy.
5. **Roster cap 3** (1 deployed per contract + 2 bench). Notices/retire
   actions respect the cap; retiring/death opens a slot. No paid roster
   expansion in slice.
6. **No signing fee** beyond the notice; no upkeep; no pay-to-deploy.

**Why 2 candidates per notice instead of 1?** A single paid reveal is a box
opening; two visible candidates of the chosen tier make the notice a **small
draft of known quality**, which reduces "bad RNG" feel and matches the user's
"spend currency to get better mercs" without adding a reroll slot machine.
The cost is per notice, not per candidate, and the limit is one notice per
cycle.

**Odds, guarantees and pity:** selection inside the allowed pools is
uniform and visible: Volunteer flaw count is 65% one / 35% two; flaw ids are
uniform among allowed flaws (mild pool = 4 of 7 for Renowned); mod chance is
10% Contractor / 35% Specialist / 100% Renowned. There is **no hidden rarity
roll** on a notice—paying £80 always buys two genuine Specialist templates
with exactly 2 positives + 1 flaw, and £140 always buys two Renowned templates
with 2 positives + 1 mild flaw + 1 bonded mod. That deterministic template is
the guarantee, so no gacha pity counter is required in slice 1. If playtests
show users still feel unlucky about trait identity (not trait counts), the
minimal pity fix is to guarantee a notice's two candidates use distinct flaw
ids (a small generator-rule change in a later pass) or to carry a small
−£10 discount on the next notice after a declined one; do not add paid
rerolls. Cost scales linearly with tier (£40 → £80 → £140) and stays fixed
within a cycle.

**Candidate card (UI):**
```text
[VOLUNTEER] Viktor Ashby "Sparrow" — Bavarian Forester [WW1]
  Stretcher-Bearer (positive: may revive without kit, revive 0.75x)
  Shaky Nerves (flaw: suppression recovery 1.15x slower)
  Kit (British issue): SMLE No.1 MkIII | Webley Mk VI | First Aid Satchel | Smoke Bombs
  [SIGN — FREE]
```
```text
[SPECIALIST] Greta Pike "Paddy" — Bavarian Forester [WW1]   £80 notice
  Stretcher-Bearer · Quick Step (positives)  |  By the Book (mild flaw)
  Bonded mod: none (35% chance at Specialist)
  Kit (British issue): ...                           [SIGN]
```
```text
[NOTICE] Choose a commission (1 per contract cycle; 2 candidates)
  CONTRACTOR  £40   1 edge · 1 flaw · 10% bonded mod
  SPECIALIST  £80   2 edges · 1 flaw · 35% bonded mod
  RENOWNED    £140  2 edges · 1 mild flaw · guaranteed bonded mod
  Ledger £175 · Section 2/3 · [CONTRACTOR] [SPECIALIST] [RENOWNED]
```

**Anti-frustration guardrails:**
- Free Volunteers always receive a **complete era-legal signature pattern**
  with a primary weapon and all gear families (same as paid tiers); the
  baseline mission is solo-viable with that standard kit (sibling co-op spike:
  generic fallbacks + field stores).
- Because flaws are bounded ≤15% on a single axis and generated traits never
  overlap, a 1-positive-2-flaw Volunteer is never mathematically locked out of
  mission completion. Worst case is a ~10–15% slower/less accurate edge on two
  axes.
- Paid tiers appear in a clear table with **all trait counts and guarantees
  visible before paying**; after paying, all trait/mod/kit details are visible
  before signing.

---

## 3. Economy bridge

### 3.1 Numbers (one tuning table, supersedes earlier spike §3.4 links)

| Constant | Value | Notes / critique |
|---|---:|---|
| Starting ledger | **£120** | Keep from earlier model. With tiered notices it now equals 1 Specialist notice (£80) + 1 treatment (£15) + buffer, or 3 Contractors, or almost a Renowned. Still not needed to deploy. |
| Founder / Volunteer sign | £0 | Free floor; no signing fee |
| Contractor notice | **£40** | 2 candidates; ~⅓ standard fee; clean 1-flaw professional |
| Specialist notice | **£80** | 2 candidates; 2 positives + 1 flaw; ~⅔ standard fee |
| Renowned notice | **£140** | 2 candidates; 2 positives + mild flaw + guaranteed mod; ~1.17 standard fee |
| Standard contract fee | **£120** | Keep from earlier model; paid only on objectives-complete + extracted alive |
| Hard contract fee | **£180** (×1.5) | Keep; must be a real mission modifier, shown upfront |
| Optional objective bonus | **£30** | Keep; paid only on extracted with optional done |
| Wound treatment | **£15**, clamped to `min(15, funds)` | Keep; never blocks—wounded merc deploys at 70 HP or waits for clean extraction |
| Death gratuity | **£15**, clamped to `min(15, funds)` | Keep; no debt; ledger never negative |
| Veteran retirement pension | `0` if extractions = 0 else `min(£40, £10 × (extractions − 1) + £10 × hard_extractions)` | New; modest, service-gated, capped; ordinary retirement → Veterans roll |
| Legend retirement pension | `min(£150, £40 + £15 × extractions + £10 × hard_extractions + £5 × distinct_deeds)` | New; requires Legend-Elect; capped; Hall of Fame + keepsake |
| Hall of Fame / Legend perk | **None mechanical** (cosmetic plaque/keepsake/showroom presence only) | Avoids stacking snowball; optional future cosmetic fixtures only |
| Legacy fixtures | `oak_cabinet` £40, `regimental_silver` £60, `trench_map_table` £80 | Optional cosmetic Command Post/Hall props; one-time each; no stats |
| Company Benevolent Fund | Donations in £25 increments, any amount ≥£25; cosmetic patron tiers at £25 / £50 / £100 / £250 | Optional pure prestige sink for surplus funds; never converted back to cash/combat |
| Optional QoL sink (deferred) | e.g. Recruiting Office £100 (+1 free Volunteer candidate per cycle), Aid Post £80 (treatment £10) | Convenience only, no combat stats; not in first slice; can be added if playtest wants |
| No gear shop | — | No weapon/item/attachment/kit sales (binding user direction from earlier spikes) |

**Critique of the earlier numbers:**
- **£25 flat notice was too cheap and too narrow.** It only redrew the free
  pool, so currency couldn't buy quality, and at £25 it was an impulse reroll.
  Replacing it with **£40/£80/£140 directed notices** (one per cycle, 2
  candidates) turns the sink into a real quality/agency decision while keeping
  the same "no unlimited reroll" principle.
- **Fees unchanged (£120/£180/+£30).** They already create a clear success
  fantasy and are referenced by sibling spikes; raising them would force
  retuning co-op payouts/optional bonuses. Keep.
- **Treatment/gratuity unchanged (£15, clamped).** Cheap enough not to block,
  meaningful when broke; clamping removes debt/soft-lock. Note one exploit to
  document: a player can spend to £0 then treat for free (saves ≤£15), which
  is harmless compared with blocking play; if undesired, treatment could be
  "rest one contract" instead, but that adds a time/skip mechanic—keep clamp.
- **Starting £120** now gives a genuine first decision: hire a Specialist
  (£80), save for a Renowned (£140 after one standard contract), or bank it as
  treatment/gratuity buffer. It is not required to play.
- **Money can pile up once roster is full.** With only 3 roster slots and
  long-lived mercs, a veteran player may sit on several hundred pounds. Plans
  to spend on: notices when a slot opens, treatments, gratuities, cosmetic
  legacy fixtures, Benevolent Fund prestige. That is intentional—currency is
  an enabler/buffer/score, not a treadmill; no gear shop.

### 3.2 Anti-exploit & soft-lock analysis

| Scenario | Guardrail | Prototype check |
|---|---|---|
| **Retire → recruit free Volunteer → repeat for cash** | Pension requires extractions: 0 extractions → £0 veteran pension, Legend ineligible | 60-iteration churn loop leaves ledger unchanged, Hall 0, pensions 0 |
| **Buy paid tier, retire immediately to convert notice into cash** | Same 0-extraction rule; notice fee is a pure sink until service happens | Specialist notice £80 then immediate retire: ledger −£80, pension £0 |
| **Farm Legend pensions** | Legend needs ≥3 live extractions + 3 distinct deeds incl. ≥1 notable; pension capped £150; total pension paid tracked and verified ≤ fees earned; a Legend's pension is far below what continued service earns (≥£120/contract) and risking them risks losing everything to Roll of Honour | Campaign: fees £720 vs pension £145; stress tests assert caps |
| **Unlimited free reroll / reload reroll** | Intake/notice generated only on cycle advance / paid notice; persisted in save; no refresh endpoint | Determinism check; notice once-per-cycle; advance_cycle clears notice |
| **Notice spam** | One notice per cycle; requires open slot + funds; full roster rejects without charge; funds insufficient rejects without charge | Checked in prototype |
| **Negative ledger / debt** | Every debit clamps or requires funds; gratuity/treatment min(cost, funds); notices require `ledger ≥ cost`; retirement only adds | Checked |
| **Soft-lock: empty roster + £0** | `ensure_free_floor` generates 3 free Volunteers immediately; they are signable for £0 and deployable | Checked (also after death of last merc at £0) |
| **Wounded merc + £0** | Wounded merc deploys at 70 max HP; treatment is free/clamped if £0; clean extraction clears wound for free | Treatment clamp check |
| **Paid tier = different power class** | Trait total ≤3; overlap ban; 0.75–1.25 clamp; no kit/weapon tier differences | Tier sweep over 400 generated candidates |
| **Free merc feels unusable** | Free merc has complete kit + 1 positive; flaws ≤15% single-axis; no disabled verbs | Prototype modifiers bounded |

### 3.3 Sinks, sources and tuning

**Sources:** contract fees (standard £120, hard £180), optional bonus £30,
starting grant £120, retirement pensions (service-gated, capped).

**Sinks:** recruitment notices (£40/£80/£140), wound treatment (£15, clamped),
death gratuity (£15, clamped), cosmetic legacy fixtures (£40/£60/£80),
Benevolent Fund (any £25 increment, cosmetic tiers), optional deferred QoL
upgrades.

**Tuning approach:** all numbers live in one shared data catalog
(`company_rules.json` / `company_traits.json`) and are loaded by pure rules;
the deterministic prototype is the reference simulation for Python/GDScript
parity fixtures. Playtest tuning targets:
- At least one affordable paid tier after the first successful standard
  contract (yes: £120 → Specialist £80 leaves £40; or save one more for
  Renowned £140).
- Free floor not strictly dominated: playtest check "would you ever sign a
  Volunteer when you have £80?" If no, lower tier cost, raise Specialist cost,
  or reduce Renowned's edge to "mild-only flaw + 25% mod chance".
- No one retires Legend? Raise pension/cosmetic prominence, not stacking
  perks. Everyone retires instantly? Lower pension or make Hall eligibility
  need 4 extractions / 2 notable deeds.

### 3.4 Sample 5-contract campaign (prototype, seed 1916)

Setup: founder `Petra Wolfe "Rook"` (Welsh Collier, Founder, 1P+1F),
ledger £120, 3 free Volunteers in intake. Sequence mixes optional objectives,
hard contracts, a downed extraction + treatment, a paid Specialist notice,
a Legend retirement, a death to the Roll of Honour and an optional legacy
donation.

| Step | Contract / action | Outcome | Ledger | Hall / Roll / notes |
|---|---|---|---:|---|
| Start | Fresh company | Founder + 3 Volunteers | £120 | Section 1/3 |
| C1 | Over the Top (standard, optional) — founder, downed after extraction | 5 deeds (`Took the Strongpoint`, `Bombed the Dugout`, `Recovered the Orders`, `Cut Wire Under Fire`, `Brought Home`), wounded, scar | **£270** (+£150) | Tier → `VETERAN`; 1 extraction |
| Command Post | Treat founder's wound | Clear wounded | **£255** (−£15) | |
| Command Post | Post Specialist notice; sign `Greta Pike "Paddy"` | 2 candidates shown, 1 signed | **£175** (−£80) | Specialist: Stretcher-Bearer + Quick Step + By the Book (Quirk flaw) |
| C2 | Stand-to (hard, German side, optional; clean, no breach, all waves repelled) — specialist | 6 deeds (`Held the Line`, `Reported the Lanes`, `Repelled the Wave`, `Stopped the Patrol`, `Flawless Hold`, `Hard Extraction`) | **£385** (+£210) | Tier → `VETERAN`; 1 extraction |
| C3 | Over the Top (hard, optional, clean) — founder | +2 new deeds (`Hard Extraction` added) | **£595** (+£210) | 2 extractions, 6 distinct deeds → `REMARKABLE` |
| C4 | Stand-to (standard, optional, clean) — founder | +4 deeds (`Held the Line`, `Reported the Lanes`, `Repelled the Wave`, `Stopped the Patrol`) | **£745** (+£150) | 3 extractions, 10 distinct deeds, ≥1 notable → **`LEGEND-ELECT`** ("became legend-elect: True") |
| Command Post | **Retire founder as Legend** | Pension £40 + 15×3 + 10×1 + 5×10 = **£145** (cap £150); Hall `hall-001`, keepsake `silk_section_scarf` | **£890** (+£145) | Hall of Fame 1; roster 1/3 (specialist) |
| C5 | Stand-to (hard, British) — free Volunteer `Viktor Ashby "Sparrow"` | **KILLED**; fee £0; gratuity −£15 | **£875** (−£15) | Roll of Honour 1 (not Legend-Elect); fresh cycle intake 3 Volunteers |
| Command Post (optional) | Donate £50 to Company Benevolent Fund | Patron tier (`Patron`) | **£825** (−£50) | Pure prestige/cosmetic sink; fund £50 |

**Final state:** funds £825, fees earned £720, pensions paid £145 (≤ fees
earned), roster 1/3 (Specialist, wounded? no), Hall 1, Roll of Honour 1,
Veterans 0, intake 3 fresh Volunteers, notice cleared. Every settlement's
deterministic duplicate produces identical outcomes.

**Counterfactual illustrating the risk/reward:** if the founder had been
killed instead of extracted on C4 (while Legend-Elect), the ledger would be
£745 − £15 = £730, Hall of Fame 0, Roll of Honour 1 with `legend_elect=True`
("Fell before retirement"), and the Hall/keepsake/pension would be forfeited.
That is the explicit tension between keeping a Legend in play and locking in
the retirement.

---

## 4. Legend status, deeds, retirement & Hall of Fame

### 4.1 Deed catalog (shared events; era packs bind their mission events)

Deeds are earned on **objectives-complete + extracted alive** unless noted;
they are stored per merc as entries with `deed_id`, `contract_id`,
`mission_id`, `era_id`, `side`, `hard`. Eligibility counts **distinct deed
ids** and requires at least one `notable` deed. Solo earns every non-co-op
deed; co-op-only deeds require `player_count >= 2`.

| Deed id | Label | How earned | Notable? | Solo? |
|---|---|---|---|---|
| `took_strongpoint` | Took the Strongpoint | Assault: capture strongpoint objective + extract alive | no | yes |
| `bombed_dugout` | Bombed the Dugout | Assault: bomb dugout objective + extract alive | no | yes |
| `held_the_line` | Held the Line | Defense: complete all holds + extract alive | no | yes |
| `repelled_the_wave` | Repelled the Wave | Defense: repelled a counterattack wave event | no | yes |
| `stopped_the_patrol` | Stopped the Patrol | Defense: stopped opposing patrol event | no | yes |
| `recovered_orders` | Recovered the Orders | Assault optional objective + extract alive | **yes** | yes |
| `reported_lanes` | Reported the Lanes | Defense optional objective + extract alive | **yes** | yes |
| `hard_extraction` | Hard Extraction | Hard contract objectives complete + extract alive | **yes** | yes |
| `wire_under_fire` | Cut Wire Under Fire | Cut wire while exposed / under fire event + extract alive | **yes** | yes |
| `brought_home` | Brought Home | Extracted alive after being downed (also adds a scar) | **yes** | yes |
| `flawless_hold` | Flawless Hold | Hard defense, objectives complete, no downs, no lane breach, all waves repelled, extract alive | **yes** | yes |
| `saved_ally` | Brought Them Back | Co-op: revived a downed ally | **yes** | no |
| `no_one_left_behind` | No One Left Behind | Co-op: all living section members extracted (≥2 players) | **yes** | no |

Rules:
- Repeat deeds are recorded in history but don't inflate eligibility
  (distinct set only); a merc can specialize in one mission and still reach
  eligibility by adding hard/optional/other-mission deeds.
- A dead merc's deeds are frozen; fatal-mission deeds are not awarded (the
  person is gone; the Roll of Honour shows what they had earned).
- Future eras bind their own objective/event tags to these shared deed ids
  (or add era-local deeds in the era pack); shared rules never check mission
  ids or WW1 names.

### 4.2 Legend tiers and criteria ("when can they be retired as legends")

| State | Criteria (no XP/levels) | What it shows/unlocks |
|---|---|---|
| `NONE` | No extracted contracts | Fresh merc |
| `VETERAN` | ≥ 1 extraction with objectives complete | Badge on dossier; ordinary retirement eligible; small veteran pension |
| `REMARKABLE` | ≥ 2 extractions AND ≥ 2 distinct deeds | Badge/progress; still building toward Legend |
| `LEGEND-ELECT` | **≥ 3 extractions** AND **≥ 3 distinct deeds** AND **≥ 1 notable deed** | Gold `LEGEND-ELECT` badge on dossier/muster/results; enabled `RETIRE AS LEGEND`; notification when first reached; remains deployable until player chooses retirement |
| `LEGEND (Hall of Fame)` | Player chooses `RETIRE AS LEGEND` while Legend-Elect | Removed from active roster, Hall record `hall-NNN`, pension paid, keepsake, plaque/showroom presence |
| `VETERAN (retired)` | Player chooses ordinary retirement any time living | Veterans roll record, veteran pension; not in Hall |
| `FALLEN` | Killed while on a contract (whether or not Legend-Elect) | Roll of Honour record; `legend_elect` flag if they were eligible (or were on the fatal contract? criteria: eligible before the fatal contract; the interface marks "Fell before retirement") |

**Legibility/UI state:**
- **Dossier progress checklist** (always visible under traits/record):
  ```text
  LEGEND ELIGIBILITY — 2 / 3 extractions · 3 / 3 distinct deeds · notable deed ✓
  Next: 1 more extraction with objectives complete to become LEGEND-ELECT.
  ```
  When eligible:
  ```text
  ★ LEGEND-ELECT — eligible to retire as a Legend at any Command Post visit.
    Retire as Legend: £145 + Hall of Fame plaque + keepsake
    Keep serving: stay on the roster; risk death → Roll of Honour (not Hall)
  ```
- **Muster/Deploy screen:** small gold `LEGEND-ELECT` chip next to the person;
  no block, no forced retirement; deploy still works normally.
- **Results screen:** new deeds listed as citations (e.g.,
  `CITATION: Took the Strongpoint · Bombed the Dugout · Cut Wire Under Fire`);
  if the merc crosses into Legend-Elect, show a notification line/card
  `LEGEND-ELECT: <name> may retire as a Legend — see Section dossier`.
- **Retirement confirmation modal** (from dossier only; never a one-click
  action in deploy/results): shows both choices side by side when eligible:
  - `RETIRE AS LEGEND` — `Pension £145 · Hall of Fame · Keepsake: Silk Section Scarf · Frees roster slot · Cannot be undone`; hold-to-confirm button.
  - `RETIRE (VETERAN)` — `Pension £10 · Veterans roll (not Hall of Fame) · Frees roster slot · Cannot be undone`.
  - `KEEP SERVING` (cancel). Disabled if the merc is currently deployed.
  - Irreversible; retired merc never returns to active roster (no un-retire,
    no paid revive, no call-back in slice; see 4.4).

### 4.3 Retirement options and pensions

**Option A — Retire anytime (Veteran):**
- Any living roster merc not deployed; no eligibility requirement.
- Pension: `0` if `extractions == 0`, else
  `min(40, 10 × (extractions − 1) + 10 × hard_extractions)`.
- Record moves to `company.veterans` (with snapshot); frees roster slot;
  cannot deploy again; not in Hall of Fame.
- Why: lets players make room safely, gives a small thank-you for service,
  and establishes a clear "ordinary vs Legend" contrast.

**Option B — Retire as Legend (Hall of Fame):**
- Requires `LEGEND-ELECT` (3+ extractions, 3+ distinct deeds, 1+ notable deed)
  and not deployed.
- Pension: `min(150, 40 + 15 × extractions + 10 × hard_extractions +
  5 × distinct_deeds)`.
- Record moves to `company.hall_of_fame` with `hall_id`, full snapshot
  (look, traits, tier, pattern/mods, record, deed entries, scars),
  `retired_era_id`, `retired_side`, `pension_paid`, deterministic `keepsake`.
- Unlocks Hall plaque + Command Post showroom presence. **No mechanical
  combat/economy bonus** beyond the bounded one-time pension; no stacking
  company perk.
- Frees roster slot; can never deploy again in slice.

**Option C — Keep serving (the default if you do nothing):**
- Legend-Elect remains on roster and deployable; keeps earning fees/deeds and
  can keep pushing (e.g., more deeds for dossier/Laurels later, though
  eligibility is binary for retirement).
- Death while serving → Roll of Honour, with `legend_elect: true` if eligible;
  forfeits Legend pension/Hall/keepsake. This is the risk/reward decision.

**Why not automatic retirement / why not "Last Hurrah"?**
- *Automatic retirement on eligibility* would remove the player's coolest
  merc without consent and kill the "keep playing with valuable mercs"
  incentive. Rejected.
- *Legend "Last Hurrah" call-back (retired Hall member returns for one final
  contract, then re-retires or dies)*: explored and **deferred/rejected for
  playtest slice**. It sounds cool but (a) reopens retired mercs as a second
  deployable pool, (b) creates a weird "Hall member dies" state (move from
  Hall to Roll?), (c) adds UI/co-op snapshot/protocol and balance edge cases
  for little gain before playtesting retirement demand. If playtests want it
  later, the clean version is: a retired Legend can be "called up" once for a
  special hard contract with no pension change; death moves their plaque from
  Hall to Roll of Honour with a "Fell answering the call" marker. Not in
  slice 1.
- *Retire for money only (no Hall)* would fail the user's Hall fantasy; *Hall
  only (no money)* may leave the Hall empty. Two-path retirement covers both.

### 4.4 Hall of Fame, Roll of Honour and home-base presence

**Record separation:**
- `company.hall_of_fame`: living mercs retired as Legends. Contains full
  snapshot + `hall_id` + `keepsake` + `pension_paid` + `retired_era_id` +
  `retired_side` + `retired_cycle`. Never removed by era switch.
- `company.veterans`: living mercs retired ordinarily. Snapshot + pension;
  displayed in a compact roll (not the showcase).
- `company.memorial` (Roll of Honour): mercs killed on contract. Snapshot +
  killed contract/mission/era/side/hard + `contracts_served` + `legend_elect`
  + `legend_tier_at_death` + deeds/scars. No pension; gratuity paid.
- A dead merc never enters the Hall; a retired Legend never enters the Roll.

**Home-base / Command Post UI concept (merged into existing shell, not a
separate feature):**
- The existing Command Post becomes/has a **Section** tab with three internal
  panes (or a sub-tab strip): `ROSTER` (dossier cards, deploy selection,
  wounded/treat), `HIRING` (free intake 3 cards + notice commission + roster
  slots), and `HALL` (Hall of Fame showroom + Roll of Honour wall + Veterans
  roll + keepsake/legacy cabinet).
- **Hall showroom (3D):** a small diorama alcove/backdrop on the home/Section
  view showing up to 3 featured retired Legends standing at ease (idle
  preview pose) in **era-appropriate uniform/helmet from their
  `retired_era_id` + `retired_side`** (existing committed character preview
  models + look fields), with their signature gear attachments where
  available, on a simple plinth/backdrop with name plate and keepsake prop.
  If more than 3 Hall entries exist, a carousel/selection cycles or shows the
  list; no crowd rendering. The Roll of Honour is a dark wall/plaque panel
  listing fallen names, mission/era and "Fell before retirement" mark for
  Legend-Elect. Legacy fixtures (oak cabinet, regimental silver, map table)
  appear as static props when purchased; Benevolent Fund patron tier is shown
  as a small framed certificate/caption.
- **Accessible structured view:** every Hall/veteran/memorial record also
  renders as a text card/list (name, nickname, origin, era/side, tier,
  extractions, scars, deeds, pension, keepsake, plaque id) so no info is
  3D-only; keyboard focus order and high-contrast tokens apply. `UPDATE_ONCE`
  static showroom probes + text-density budgets stay in UI tests.
- **Era/time persistence:** the Hall is company-global. A WW1-retired Legend
  is displayed in WW1 uniform and labelled `WW1 / British Commonwealth` even
  when the active era is a future sword era; future eras can add their own
  retired legends alongside. Optional later: filter/cycle by era; no wipe on
  era change.
- **Asset/scope needs:**
  - **Slice 1 (cheap):** reuse existing committed soldier preview
    models/materials + personal look fields + era/side uniform/helmet
    mapping; static/idle showroom pose; 2D/3D name plaque text; keepsake
    icon/label; Roll of Honour list; legacy props as simple existing/queued
    kit pieces or text labels. No new rigged animations required to ship the
    rules/UI.
  - **Later art polish:** bespoke idle/at-ease and ambient patrol/wander
    poses on a small Command Post diorama, per-era Hall alcove props, 3D
    keepsake meshes, framed citation/medal art. These are content/art tasks
    and must obey the same CC0/PD provenance and performance budgets; do not
    block the rules/economy slice on them.
  - **Anti-requirement:** no unique authored face per mercenary, no
    per-legend custom dialogue/VO, no separate playable home scene in slice.

**Copy examples:**
```text
HALL OF FAME
  hall-001  Petra Wolfe "Rook" — Welsh Collier [WW1 / British Commonwealth]
            3 extractions (1 hard) · 10 deeds · Founder
            Pension £145 · Keepsake: Silk Section Scarf
            "Took the Strongpoint · Bombed the Dugout · Recovered the Orders ·
             Cut Wire Under Fire · Brought Home · Hard Extraction ·
             Held the Line · Reported the Lanes · Repelled the Wave · Stopped the Patrol"
            [View dossier]  [Showcase]

ROLL OF HONOUR
  Viktor Ashby "Sparrow" — Bavarian Forester [WW1 / British Commonwealth]
            KILLED — Stand-to (Hard) · 1 contract served · 0 deeds
            [View dossier]
```
- Retirement reminder on Results:
  `LEGEND-ELECT — Petra Wolfe can retire as a Legend from the Section
  dossier: £145 pension, Hall of Fame plaque, keepsake. Keep serving to chase
  more deeds, but death sends them to the Roll of Honour.`

---

## 5. Co-op and multi-era integration

### 5.1 Co-op (Section Work base)

- **Each player's company is settled locally.** Roster, ledger, intake,
  notice, deeds, Hall/veterans/memorial and legacy investments are local
  company state; there is no shared muster, shared economy, shared stash or
  cross-player retirement/Hall. Retired Legends are never deployable by other
  players.
- **Host authority for mission facts, not company choices.** At contract
  start each peer sends its own merc snapshot for validation:
  `{uuid, tier, traits, mods, pattern/family recipe, wounded}`; host validates
  ids against shared traits/mod catalog and the contract era/side kit catalog
  (same as the earlier spike), derives modifiers itself, and does not trust
  client-claimed combat stats or deeds.
- **Deeds are host-computed per peer.** The host's authoritative per-peer
  outcome payload extends the earlier `{extracted|killed, objectives_complete,
  optional_complete, downed}` with `deeds: [deed_id, ...]` derived from host
  Section Work/objective events (e.g., who cut wire under fire, who revived a
  downed ally, who stopped a patrol, all living extracted). Each local company
  calls its own `settle_contract(... deeds=payload.deeds)` to update its own
  ledger/deeds/legend eligibility. No client-reported deed list is trusted.
- **Co-op-only deeds:** `saved_ally` and `no_one_left_behind` require
  `player_count >= 2` and are never awarded in solo; every other deed is
  solo-earnable. Host computes `no_one_left_behind` only if all living peers
  extracted together under the team-relief rule (sibling spike's team relief).
- **Tags/titles in shared lobby:** lobby/deploy cards may show each peer's
  merc name, tier label, Legend status/title (`VETERAN` / `REMARKABLE` /
  `LEGEND-ELECT` / Hall veteran indicator), deed count, and scars (cosmetic
  identity from the local snapshot). Titles are informational, never enforce
  party composition or grant combat bonuses. No shared ledger display of
  other players' funds.
- **Income fairness:** each extracted merc's company earns its own fee and
  optional bonus (duplicated payout by design, from earlier spike); retired
  Legends earn no passive income and cannot be sent by teammates.
- **Reconnect/abort:** outcome payload used for settlement is host
  authoritative and idempotent per local company; local `deeds` update is
  deterministic from the payload.

### 5.2 Multi-era and side integration

- **Company-global, era-aware:** `hall_of_fame`, `veterans`, `memorial`,
  `roster`, `ledger`, `intake`, `notice`, `legacy` are company-global fields
  in save v4. `active_era_id` selects which era identity/pattern catalog
  generates fresh intake/notice candidates and which era profile renders the
  active Command Post theme.
- **Era profiles/catalogs:** era packs supply identity names/origins/looks and
  kit patterns for candidate generation; shared rules supply tier budgets,
  traits/mods, deeds, criteria, pensions. Era pack mission/sector data binds
  its objectives/Section Work events to shared deed tags
  (`strongpoint_captured`, `dugout_bombed`, `optional_objective`,
  `wave_repelled`, `patrol_stopped`, `wire_under_fire`, `ally_revived`,
  `all_extracted`, `flanked_flawless`) or declares era-local deeds. Shared
  code never branches on `"ww1"` or mission ids.
- **Side effects on deeds:** deeds record the contract `side` and `era_id`
  for dossier/history; eligibility is side-agnostic (a merc can serve British
  and German contracts and both count). A merc's origin nationality does not
  lock contract side (earlier spike rule).
- **Cross-era Legend eligibility:** service record is global; a WW1
  Founder/Volunteer can deploy on a future-era contract via the personal kit
  recipe (era-rendered pattern), earn era-tagged deeds, and retire as a Legend
  in that era (Hall records `retired_era_id`/`retired_side`). Prototype
  synthetic `sword_era` test verifies: Hall persists unchanged across era
  switch; new intake candidates come from the new era's identity/pattern
  pools; a WW1-born survivor earns sword-era deeds and can retire into Hall
  with `retired_era_id="sword_era"` while the old WW1 Hall entry remains.
- **Adding an era:** add era profile + identity/kit/pattern catalogs + deed
  event bindings; no shared recruitment/legend/Hall code changes; no wipe of
  company or Hall. Synthetic era fixtures stay in tests only.

---

## 6. Schema, data, UI and architecture impact

### 6.1 Fresh save schema v4 (`janus-company-v1`, no migration)

Per playtest instruction, **no v3→v4 migration**: bump to v4, `hard_reset_below_schema: 4`
(documented one-time pre-playtest reset; backups/atomic local writes unchanged).
Company shape additions (replacing earlier spike's `draft`/`veterans`
details; keep `save` metadata fields updated in `era_profiles.json`):

```json
{
  "version": 4,
  "schema": "janus-company-v1",
  "active_era_id": "ww1",
  "company": {
    "id": "<uuid>",
    "seed": 1916,
    "ledger": {"funds": 120, "entries": []},
    "cycle": 2,
    "contracts_settled": 2,
    "fees_earned": 150,
    "pension_total_paid": 0,
    "roster": [
      {
        "uuid": "merc-...",
        "name": "Greta Pike",
        "nickname": "Paddy",
        "origin": {"era_id": "ww1", "origin_id": "bavarian_forester", "label": "Bavarian Forester", "background": "..."},
        "look": {"skin_tone": "fair", "age": "weathered", "build": "wiry", "facial_hair": "stubble"},
        "tier": "specialist",
        "traits": ["stretcher_bearer", "quick_step", "by_the_book"],
        "kit": {"pattern_id": "line_rifleman", "primary_family": "long_arm", "sidearm_family": "sidearm", "gear_families": ["grenades", "wire_tool"], "mods": ["wrapped_grip"], "wear": 1},
        "wounded": false,
        "deeds": [
          {"deed_id": "held_the_line", "contract_id": "ww1_stand_to", "mission_id": "ww1_stand_to", "era_id": "ww1", "side": "german_empire", "hard": true}
        ],
        "scars": [],
        "record": {"contracts": 1, "hard_contracts": 1, "extracted": 1, "hard_extracted": 1, "downed": 0, "optional_objectives": 1, "last_contract_id": "ww1_stand_to", "last_mission_id": "ww1_stand_to", "last_era_id": "ww1", "last_side": "german_empire"}
      }
    ],
    "intake": {
      "cycle": 2,
      "nonce": 0,
      "era_id": "ww1",
      "candidates": ["<candidate merc record: tier=volunteer, no deeds>"]
    },
    "notice": {
      "cycle": 2,
      "used": true,
      "tier": "specialist",
      "cost": 80,
      "candidates": []
    },
    "hall_of_fame": [
      {
        "uuid": "merc-...", "name": "Petra Wolfe", "nickname": "Rook",
        "origin": {"era_id": "ww1", "origin_id": "welsh_collier", "label": "Welsh Collier", "background": "..."},
        "look": {}, "tier": "founder", "traits": [], "kit": {},
        "record": {"contracts": 4, "extracted": 3, "hard_extracted": 1, "scars": []},
        "deeds": [], "distinct_deeds": ["took_strongpoint", "..."],
        "hall_id": "hall-001", "keepsake": "silk_section_scarf",
        "pension_paid": 145, "retired_era_id": "ww1", "retired_side": "british_commonwealth",
        "retired_cycle": 4
      }
    ],
    "veterans": [],
    "memorial": [
      {"uuid": "merc-...", "tier": "volunteer", "killed_contract_id": "ww1_stand_to_hard_b",
       "killed_era_id": "ww1", "killed_side": "british_commonwealth",
       "contracts_served": 1, "legend_elect": false, "deeds": []}
    ],
    "legacy": {
      "fixtures": [],
      "benevolent_fund": 0
    },
    "journal": {"entries": []},
    "discovery": {"entries": []}
  },
  "eras": {"ww1": {"completions": {}, "discovery": {}, "unlocks": {}, "onboarding_seen": false, "contracts_completed": 0}},
  "settings": {},
  "onboarding": {}
}
```

Notes:
- Retired Legends live only in `hall_of_fame`; dead mercs only in `memorial`;
  ordinary retirees only in `veterans`. None remain in `roster`.
- `legend_tier` / `is_legend_eligible` are **derived** from record/deeds (no
  cached stale flag); hall/memorial snapshots persist final derived labels
  for display if catalogs change later.
- `intake`/`notice` candidates are full merc records persisted in the save so
  quit/reload cannot reroll; notice `candidates: []` clears on cycle advance;
  also store `notice_used_cycle` (represented as `notice.cycle` + `used`) so
  once-per-cycle is durable.
- No `rarity`, `level`, `xp`, `specializations`, `class_type`,
  `player_xp`, `player_level`, `equipment` list, `storage`/`locker`/shop
  fields. Era profiles `save.company_global_fields` add `hall_of_fame`,
  `legacy`, `intake`, `notice`; `veterans`/`memorial` already company-global.

### 6.2 Data catalogs and validation

| File | Purpose |
|---|---|
| `game/data/company_traits.json` (shared, new or extension of sibling) | `schema: janus-company-traits-v1`: positives/flaws (`kind`, `mild`, `effect`, `modifiers`, optional `unlock`) and field mods. |
| `game/data/company_rules.json` (shared, new) | `schema: janus-company-rules-v1`: tier defs (id, label, cost, candidates, positives, flaws_min/max, mild_only, mod_chance, guaranteed_mod, description), legend thresholds, pension formula coefficients/caps, veteran pension cap, deed catalog (`label`, `notable`, `coop_only`), keepsake ids, legacy fixtures, Benevolent Fund tiers, starting ledger/fees/treatment/gratuity constants (or keep fee numbers in contract catalog and reference). |
| `game/data/era_profiles.json` | `content.catalogs` adds optional `company_rules`/`company_traits` (shared loader default), preload entries; `save.expected_schema: 4`, `hard_reset_below_schema: 4`, updated `company_global_fields`. |
| Era identity/kit packs (`ww1/identity_ww1.json`, sibling-era kit catalogs) | Candidate names/nicknames/origins/looks and legal pattern ids per era; optional deed event binding hints. No tier-specific item ids or rarity. |

Validators (Python + GDScript loaders, `python tools/dev.py verify`):
- every tier has `0 ≤ positives ≤ 2`, total trait cap ≤3, `1 ≤ flaws_min ≤
  flaws_max ≤ 2`, `mild_only` subset exists, `cost ≥ 0`, `candidates ≥ 1`;
- every trait has `kind` positive/flaw, modifiers within allowed bands, no
  positive/flaw id overlap; `mild` flag on flaws only;
- every deed id referenced by era bindings exists; pension caps/coefficients
  non-negative; `legend_min_extractions/distinct/notable ≥ 1`; no real-money
  or real-time fields;
- negative fixtures: overlapping-axis trait roll rejected/regenerated, unknown
  tier/trait/deed, unknown era/pattern, notice tier not in noticeable list.

### 6.3 Pure rules, parity and host authority

**New/changed pure Python core (stdlib only, deterministic; mirrored in
GDScript):**
- `game/src/core/recruitment.py` (or split inside `company.py`):
  `TierDef`, `TraitDef`/`ModDef`, `DeedDef`, `SplitMix64` (portable 64-bit
  stream + FNV-1a seed derivation), `seed_for`, `generate_candidate(...,
  tier_id, pattern_id)`, `roll_intake(company, catalogs)`,
  `post_notice(company, tier_id, catalogs)`, `hire_candidate(company, source,
  index)`, `advance_cycle(company, catalogs)`, `ensure_free_floor(company,
  catalogs)`.
- `game/src/core/legacy.py` (or `company.py`): `derive_deeds(...)`,
  `is_legend_eligible(merc)`, `legend_tier(merc)`, `veteran_pension(merc)`,
  `legend_pension(merc)`, `retire_merc(company, uuid, as_legend)` (with
  deployed guard + confirmation is UI-level), `record_memorial(...)`,
  `donate_to_fund`, `buy_legacy_fixture`, `patron_tier`.
- `game/src/core/company.py` (from earlier spike): `settle_contract` accepts
  authoritative `deeds/events`, updates deeds/record/ledger/wounded, calls
  `advance_cycle` + `ensure_free_floor`; `treat_wound` clamped; ledger never
  negative; `deployed_uuid` guard; `max_roster=3`.
- `game/src/core/company_traits` / modifiers: generated-trait axis exclusion +
  modifier resolution clamp 0.75–1.25; same override as earlier spike.
- GDScript mirrors: `game/src/rules/company_rules.gd`,
  `company_traits.gd`, `company_state.gd`/`recruitment_rules.gd` consuming the
  same JSON catalogs; shared parity fixture
  `game/tests/parity/recruitment_legends_cases.json` covering:
  synthetic SplitMix64/seed sequence, tier sweeps (trait counts/flaw
  counts/mild-only/guaranteed mod/no overlap/clamp), deterministic intake and
  notice candidates (same seed/cycle/nonce/era → identical uuid/name/traits/
  mods/pattern), notice cost/once-per-cycle/cap/expiry, emergency floor when
  roster empty & funds 0, ledger settlement matrix/clamps, deed derivation
  (solo vs co-op, notable, flawless hold, killed/extracted), legend tier
  boundaries, pension formulas/caps, retirement mode/Hall vs Veterans,
  memorial `legend_elect` on death, multi-era Hall persistence + sword-era
  intake, anti-exploit invariants (0-extraction retire pays 0; paid notice
  immediate retire loses cost; total pensions ≤ fees earned in scripted
  campaign).
- **UI pure helpers** for tests: eligibility checklist formatting/progress,
  retirement modal strings/amounts, Hall plaque text, ledger line formatting,
  notice tier card text; text-density checks.

**Host authority / local saves:** host computes mission outcome and per-peer
deed events, broadcasts authoritative per-peer settlement payload; each local
company settles own ledger/hall/memorial/intake locally; host validates peer
merc snapshot ids (tier/traits/mods/pattern) against shared/era catalogs and
derives modifiers; no client-claimed deeds/pensions trusted; local-only saves,
`$0`, no cloud/accounts.

### 6.4 UI screens, notifications and accessibility

| Screen | Additions/changes |
|---|---|
| Command Post / **Section** | Three panes: `ROSTER` (roster bays + dossier detail + `TREAT £15` + retire actions), `HIRING` (free intake cards + `POST NOTICE` tier table + notice candidate cards + roster count), `HALL` (Hall of Fame showroom/plaque list + Roll of Honour wall/list + Veterans roll + legacy fixtures/Benevolent Fund certificate). Header shows `LEDGER £n · SECTION x/3` (no LV/XP). |
| Dossier | Tier badge + traits with plain effects + bonded mods + wounds + record + **Legend eligibility checklist** + tier state badge + retire buttons (disabled with reason if deployed or not eligible for Legend). |
| Hiring board | Free intake 3 cards (`SIGN — FREE`), notice panel (tier cards with cost/trait counts/mod chance/guarantees; post → 2 candidate cards; no refresh button; roster full disables and explains). |
| Deploy / Muster | Cards show tier label + `LEGEND-ELECT` gold chip + wounded state; no retire button here; deploy never blocked by funds. |
| Results / Debrief | Person-first outcome + deeds earned as citations + `LEGEND-ELECT` notification when newly eligible + ledger lines (fee/optional/gratuity/treatment) + fallen→Roll of Honour; `RETURN TO COMMAND`; `DRAFT REPLACEMENT` prompt when a slot opened. |
| Retirement modal | Side-by-side `RETIRE AS LEGEND` / `RETIRE (VETERAN)` with exact pension, Hall/veterans consequence, keepsake preview, irreversibility; hold-to-confirm (prevent accidental click); cancel. |
| Hall/home base showroom | Static 3D alcove (up to 3 featured Legends, era/side uniform from `retired_era_id`, idle preview pose) + nameplates + keepsake props + legacy fixtures + Roll of Honour plaque wall; structured list/card fallback; text-density/contrast/focus tests; `UPDATE_ONCE` static preview; no auto-playing audio/VO dependency. |

Copy should stay sparse/atmospheric like the existing WW1 operations-table
UI; all new strings live in UI/story copy helpers or era copy tokens where
era-specific; shared screens use generic terms ("Company", "Section",
"Ledger", "Hall", "Legend") and read theme tokens via `EraThemeTokens`.

### 6.5 What to remove / rewrite

**Remove/replace:**
- `RecruitProbability`/rarity (`core/roster.py`, `roster_rules.gd`),
  class/role capacity, levels/XP/specializations/player level, equipment
  capacity/list, hidden contract flags, `reward_multiplier_for_level` (per
  earlier spikes).
- Unlimited free recruit candidate refresh / free contract refresh UI/API and
  their tests; old `draft` naming (rename to `intake`/`notice`); old Recruit
  tab bay UI and weapon stat meters; old save v3 `profile.era_pref`/
  `player_xp`/`player_level` writer and hard-reset wording (now v4).
- Current tests asserting rarity/class/XP/level/6 tabs/3-step lock-in/Armory/
  Refresh/free draft (`test_roster_recruitment.py` rarity/capacity parts,
  `test_progression_xp.py`, `test_mission_rewards.py`,
  `test_roster_identity.py`, `roster_rules_test.gd`,
  `progression_rules_test.gd`, `mercenary_ui_test.gd`,
  `ui_screens_revamp_test.gd`, `ui_polish_test.gd`, `game_state_test.gd`,
  `save_service_test.gd` v3 expectations, `rewards_progression_cases.json`)
  — rewrite alongside slices keeping text-density/accessibility coverage.

### 6.6 Implementation slices, effort and risks (incremental over base person/kit/ledger slice)

| Slice | Scope | Rough effort | Dependencies / risk |
|---|---|---:|---|
| L0 | User sign-off on section 7 decisions (tier numbers, deed thresholds, pensions, Hall scope) | 0.5 d | This spike |
| L1 | Pure rules/data/save delta: `company_traits.json`/`company_rules.json`, tiered generation (SplitMix64 parity), intake/notice/free floor, deeds/legend/pension/retirement/Hall/veterans/memorial records, legacy sinks, v4 save fields + tests + parity fixture + validators | 2–3 d | Low; pure rules can land before Gate 1 UI rewrite; coordinate shared trait/mod catalog with era-kit/role spikes |
| L2 | Command Post Section UI: Hiring pane (intake/notice tier cards/no refresh), Dossier Legend checklist/badges, retirement confirmation modal, Results deeds/citations/legend notification, Muster badge, copy/a11y/text-density tests | 2–3 d | Needs base person/kit UI redesign; **full visual rewrite after Gate 1 sign-off** per `WW1_VERTICAL_SLICE.md` |
| L3 | Hall pane + home-base showroom: Hall of Fame/legacy/veterans/Roll of Honour lists, 3D alcove using existing preview models + keepsake/fixture props, legacy fixtures + Benevolent Fund UI | 1–2 d | Asset reuse; bespoke wander/idle/trophy art deferred |
| L4 | Co-op deed propagation + peer titles: host-computed deed events in mission outcome payload, snapshot validation of tier/traits/mods/pattern, per-peer settlement, lobby badge display, protocol/ENet smoke updates | 1–2 d | With trench runtime/co-op replication; protocol bump coordination |
| L5 | Tuning/playtest/QA: tier cost/power feel, deed threshold tuning, scroll/budget checks, update context/design docs | 0.5–1 d | After L1–L4; manual playtest required |
| **Total incremental** | | **~7–12 engineer-days** | `$0` external cost; no art gate for rules (existing previews for Hall slice 1) |

**Risks & mitigations:**
- *Perceived pay-to-win / free mercs feel bad*: bounded budgets + mild-only/
  mod edge, free complete kit, playtest question "would you sign a Volunteer
  with £80 in hand?"; tune costs/edge, never add gear shop.
- *Trait balance / dead chips*: freeze slice catalog to traits with live
  mission hooks; modifier clamp + no overlapping axes + parity fixtures;
  cut unhooked traits.
- *Deed hooks missing in trench runtime*: implement only deeds whose events
  exist in runtime (objectives/extraction/optional/hard/downed + wire-under-
  fire/revive/patrol/breach events from co-op Section Work); mark future/
  co-op-only deeds as unavailable until hooks land rather than awarding
  vacuous deeds; validate event→deed mapping in mission data.
- *Hall showroom scope/art*: slice 1 reuses existing previews at static/idle
  pose + structured list fallback; bespoke wandering rig/poses/trophies are
  later art backlog; no new runtime deps; performance/text-density probes.
- *Legend retirement/anti-exploit tuning*: formulas hard-capped and
  service-gated; prototype asserts no free churn, pensions ≤ fees; tune via
  data catalog not code.
- *Money hoarding/cash pile-up*: optional cosmetic legacy fixtures + fund;
  monitor playtest; never add gear shop reactively.
- *Save/schema churn with sibling spikes*: v4 fresh save no migration; align
  shared fields (`roster`/`ledger`/`hall_of_fame`/`deeds`) with
  `MULTI_ERA_ARCHITECTURE.md`; coordinate one company schema change.
- *UI text density*: dossier adds checklist/deeds; Hall adds lists; keep
  badges/tooltips for long deed lists, collapse full deed history behind
  "View dossier"; existing text-density budgets extended.

---

## 7. Alternatives/tradeoffs and decisions needed

| # | Decision | Recommended default | Alternatives / impact if changed |
|---|---|---|---|
| 1 | **Tier structure** | 4 tiers + founder: Volunteer free, Contractor £40, Specialist £80, Renowned £140; bounded 3-trait cap, no gear/kit tier power | Fixed free draft only (simpler, but currency has no recruitment use, fails user ask); 6-tier/gacha rarities (rejected: slot machine, trait inflation); 3 tiers only (drop Contractor; loses cheap clean entry) |
| 2 | **Trait budgets** | Founder 1P+1F; Volunteer 1P+1–2F; Contractor 1P+1F; Specialist 2P+1F; Renowned 2P+1 mild F + guaranteed mod; max 3 traits; no overlapping axes; 0.75–1.25 clamp | Renowned 3P+1F (4 traits; more pay-to-win, text-heavy); keeping 2 traits everywhere (simpler, less ladder feel); allow 2 mods at hire (too much power) |
| 3 | **Hiring flow** | Free intake 3 Volunteers per settled contract + one paid notice per cycle (2 candidates, choose tier, pay upfront, persists, expires next settlement, no refresh); emergency refill 3 free Volunteers if roster empty | Per-candidate signing fee (double charge/complex); unlimited paid notices (whale/slot machine); single notice candidate (box-opening feel, rejected); free refresh (slot machine, rejected) |
| 4 | **Free floor guarantee** | Free floor always deployable; emergency refill on empty roster at £0; treatment/gratuity clamp; no debt; no pay-to-deploy | Paid-only emergency merc (blocks play, rejected); landing fee on notice (feels bad); treatment blocking (soft-lock) |
| 5 | **Tier costs** | £40 / £80 / £140 notice fees; start £120; fees £120/£180/+£30 unchanged | Raise fees (retunes co-op/sibling spikes); cheaper notices (£20/40/70) -> less decision weight; costs can be tuned in one catalog after playtest |
| 6 | **Deed catalog & Legend criteria** | 13 shared deeds (above); Legend-Elect = ≥3 extractions + ≥3 distinct deeds incl. ≥1 notable; Veteran ≥1 extraction; Remarkable ≥2 extractions + ≥2 deeds; distinct only | Lower threshold (2 extractions + 2 deeds: too quick, everyone retires); higher (4+ extractions/4 deeds incl. 2 notable: Hall rarer); use contract count instead of extractions (punishes failed survivals; rejected) |
| 7 | **Retirement options** | Any living non-deployed merc: retire Veteran (small capped pension → Veterans) or if Legend-Elect retire Legend (larger capped pension + Hall/keepsake); keep serving allowed indefinitely; death → Roll of Honour with `legend_elect` mark | Auto-retire on eligibility (rejected: removes player agency); no ordinary retirement (forces Legend-or-nothing); Legend "Last Hurrah" call-back (deferred; adds state/balance) |
| 8 | **Pensions & Hall perk** | Veteran `min(40, 10*(extractions-1)+10*hard_extractions)`; Legend `min(150, 40+15*extractions+10*hard_extractions+5*deeds)`; Hall grants cosmetic plaque/keepsake/showroom only (no stacking perk) | Larger Legend pension or stacking company bonus (snowball; rejected); cosmetic-only with £0 pension (may leave Hall empty; tune later if needed); non-stacking small notice discount as Hall perk (optional alternative if playtest demands incentive; not default) |
| 9 | **Hall/home base scope** | Command Post **Section → HALL** pane with 3D showroom alcove reusing existing character previews in era/side uniform + idle pose + text plaque list; Roll of Honour wall; legacy fixtures as static props; further art polish later | Separate Hall scene (more scope; rejected for slice); full wandering NPC AI on home screen (later art polish after rules/UI); text-only Hall (cheap fallback) |
| 10 | **Legacy sinks** | Cosmetic fixtures (£40/£60/£80) + Benevolent Fund (£25 increments, cosmetic patron tiers); optional deferred QoL upgrades (Recruiting Office/Aid Post) not in slice 1 | No sinks (cash piles up; rejected); gear shop (explicitly rejected); QoL upgrades in slice 1 (+~0.5–1 d) |
| 11 | **Co-op deed/settlement policy** | Host computes per-peer outcome + deeds from Section Work events; each local company settles own ledger/deeds/hall; co-op-only deeds `saved_ally`/`no_one_left_behind`; peer titles cosmetic; no shared economy/Hall | Host settles all companies (breaks local ownership/save); shared fee pool (zero-sum conflict; rejected); silent legends in lobby (less identity; not default) |
| 12 | **Save schema** | Fresh v4 company shape, hard reset below v4, no migration; `hall_of_fame`/`legacy`/`intake`/`notice` global; deeds era-tagged; derived eligibility | Migrate v3 (per playtest instruction no migration burden); per-era Hall (fragments identity; rejected) |
| 13 | **Further spikes needed?** | **No new blocker spike for the playtest slice.** Residual later spikes if demanded: (a) Hall/home diorama art & idle/wander animation spec (art pipeline), (b) post-playtest economy tuning simulation, (c) Legend "Last Hurrah" call-back if playtests request it | Adding a separate Hall art spike now delays rules/UI; prototype + this doc cover logic/economy/legibility |

---

## 8. Honesty and verification

- **This is a design spike.** No production file under `game/src/`,
  `game/data/`, `game/tests/`, `site/` or `project.godot` is changed. The
  shipped playtest still runs levels/classes/rarity/XP and save v3; nothing
  here is claimed as implemented.
- **Prototype added:** `tools/spikes/recruitment_legends_prototype.py`
  (stdlib only, standalone, not imported by `game/src`). It models:
  - portable deterministic `SplitMix64` + FNV-1a seed derivation (documented
    as the reference stream for future Python/GDScript parity),
  - tier definitions and candidate generation with trait budgets/flaw counts/
    mild-only/guaranteed bonded mods/non-overlapping axes/clamped modifiers,
  - founder + 3-Volunteer intake, deterministic refresh per cycle, paid
    notices with exact costs, one-per-cycle/slot/funds rules, 2 candidates,
    persistence/expiry, no refresh,
  - emergency free floor (empty roster + £0 still yields 3 free Volunteers),
  - ledger/extraction-gated fees/hard/optional/treatment/death gratuity clamp,
  - deed derivation (solo vs co-op, notable, flawless hold, killed), Legend
    tiers/eligibility, Veteran/Legend pensions/caps,
  - retirement paths (Veteran vs Legend vs keep serving/death → Roll of
    Honour with `legend_elect`), Hall of Fame vs Veterans vs memorial
    separation, keepsakes, legacy sinks/Benevolent Fund,
  - multi-era persistence (WW1 Hall survives active-era switch to synthetic
    `sword_era`; sword-era intake from sword-era identity/patterns; cross-era
    deeds/retirement),
  - anti-exploit checks (60-iteration free retire-recruit churn yields £0;
    paid notice then immediate retire loses fee; total pensions ≤ fees earned
    in campaign; notice spam limited; clamped ledger; caps).
- **Commands run (verified locally, Windows, Python 3.13):**
  - `python -m py_compile tools/spikes/recruitment_legends_prototype.py` ->
    exit 0.
  - `python tools/spikes/recruitment_legends_prototype.py` -> prints campaign
    trace, final dossier, Hall of Fame, Roll of Honour, ledger ->
    `self-check: PASS`.
- **Sample campaign output verified (seed 1916):** ledger `£120 → £270 →
  £255 (treat) → £175 (Specialist notice) → £385 → £595 → £745 → £890
  (Legend pension £145) → £875 (gratuity −£15) → £825 (Benevolent Fund
  −£50)`; Hall `hall-001 Petra Wolfe "Rook"` with 10 deeds/£145/keepsake
  `silk_section_scarf`; Roll of Honour `Viktor Ashby "Sparrow"` (Volunteer,
  killed on hard Stand-to, not Legend-Elect); surviving Specialist `Greta Pike
  "Paddy"`; final funds £825, fees earned £720, pensions paid £145, roster
  1/3, intake 3 fresh Volunteers, patron tier `Patron` (fund £50).
- **What was not run:** full pytest/GDScript suites, `dev.py verify/test/
  coverage`, Godot tests/ENet smokes, or human playtest (no production code/
  data touched, per spike instruction). When this becomes an implementation
  PR the normal gates apply: `python tools/dev.py verify/test/coverage`,
  multiplayer harness, GDScript tests, ENet smokes, context docs
  (`CURRENT_STATE.md`, `CHANGE_MAP.md`), standards/checklist updates; the
  prototype is not a substitute. Tuning (tier costs, trait values, deed
  thresholds, pensions) needs real playtest data.
