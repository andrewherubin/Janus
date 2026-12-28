# Mercenary & Section Work — Canonical Design (Signed Off)

**Status:** Signed off for implementation on 2026-12-28. This is the
**canonical contract** for the playtest-stage Mercenary & Section Work
redesign; it supersedes the implemented levels/XP/classes/rarity/capacity/
shared-stash/gear-shop layer and the earlier conflicting parts of the five
design spikes. **Implementation status (2026-12-28; Phase 2 merged on main
`8582e6e`; post-playtest v4 UI feedback pass implemented/tested on branch
`ww1/ui-mercenary-models`, pending review/merge):** Phase 0 playtest control/
guidance fixes and test-loop speedup are merged on main; Phase 1A pure
company/mercenary/recruitment/deeds catalogs/rules/parity + v4 save validation
and Phase 1B pure kit-pattern/era-manifest/Section Work catalogs/rules/parity
are implemented and tested; **Phase 2 active v4 state/save + 3-tab UI is
implemented and tested**: v4 `janus-company-v1` schema 4 (hard reset below v4,
no v3 migration), simplified visual-first `DEPLOY` / `MERCENARIES` / `LAN`
shell with transparent orders/ink-on-paper map/concise Muster + vertical roster
selector/kit drawer + side toggle/single Deploy, Roster Muster Roll + expanded
dossier/stamp/treatment/gated retirement hold modal + ledger modal, Hiring
free/paid mode toggle with persisted tiered notices, Hall single-view tabs
(Hall of Fame/Roll of Honour/Veterans/Legacy fixtures/Fund), LAN signal board +
idle/connected showroom/compact lineup/collapsed Section Coverage, person-first
showroom Results debrief sheet, legacy progression/roster/class/XP/armory/
equip/refresh cleanup, and a visual-first full-bleed atmospheric WW1 Somme
overhaul whose backdrops reuse the actual committed mission world (era-profile
`map.backdrop` metadata drives runtime capture of `WW1PocketWorld` terrain/
trench-kit/overcast-sky views into cached plates with deferred ready-safe
capture/cleanup; light post-grade/fog/haze/rain shader over real mission pixels,
static under reduced motion/headless, neutral era-token fallback; no separate
backdrop scene/art; aged parchment/map/ruled/board/plaque field sheets, serif
typography, ink buttons/stamps, responsive layouts). The v4 feedback pass
restores actual committed LOD0 WW1 soldier/rifle GLBs as high-resolution static
3D showroom centerpieces (`MercenaryShowroom3D`: transparent on-change
SubViewports, MSAA 4x/FXAA/debanding/anisotropic filtering, >=960 px hero
target, overcast lighting/contact shadow, guard/weary poses) with compact 3D
bust entries, hover/focus summaries, click/keyboard-expanded dossiers and
one-focus-per-screen progressive disclosure; active screens never instantiate
old flat `MercenaryModelPreview`/`MercenaryPortrait` widgets (legacy components
unused). Copy uses visible MERCENARIES/company terms (Muster Roll/Mercenary
Ledger, Company Memorial, Mercenary Administration, Contracted Specialist
Company, Silk Company Scarf) while co-op Section Work/Section Coverage remain.
Headless + Forward+ 1920x1080/1600x900/1280x720 v4 probes/contact sheets are
captured outside the repo (`lookdev-shots/p2_ui/v4`, 16 shots incl. Loading + 2
sheets); manual visual/touch/focus/accessibility sign-off pending.
**Phase 3** trench runtime integration of resolved kits/capability revive/team
relief/crew tasks/field scaling/field-mod hooks, **Phase 4** WW1 ENet session
protocol v4 co-op replication/settlement/reconnect and **Phase 5** tuning/manual
QA/next-era/legacy cleanup remain pending; Gates 1-5 are not signed off.
Implementation is sequenced in [`PLAYTEST_ROADMAP.md`](PLAYTEST_ROADMAP.md) and
tracked truthfully in
[`docs/context/CURRENT_STATE.md`](../context/CURRENT_STATE.md).
**Related:** [`MULTI_ERA_ARCHITECTURE.md`](MULTI_ERA_ARCHITECTURE.md),
[`MULTI_ERA_DROP_IN_GUIDE.md`](MULTI_ERA_DROP_IN_GUIDE.md),
[`WW1_VERTICAL_SLICE.md`](WW1_VERTICAL_SLICE.md),
`docs/design/ww1_standards.json` (`mercenary_section_work` block),
[`docs/spikes/`](../spikes/README.md).

**Signed-off direction (from the user):** Hunt-style
personal mercenaries with **Section Work** co-op without classes; free floor
that never blocks play, currency buys better/more reliable mercenaries; deeds
and a two-path retirement with a Hall of Fame; personal kit **pattern** recipes
resolved through era manifests (no gun in a sword fight, no shared stash or
per-mission kit assembly); fresh playtest redesign with **no save migration**
(clean v4 schema + hard reset); **reject** levels/XP/skill trees/class
locks/capacities/rarity labels/shared stash/gear shop/constant build loop/
paid real-money; WW1 remains the first era under the multi-era architecture.

---

## 0. Critical Review, Contradictions Resolved & Signed-Off Decisions

The five spike reports are retained as the evidence trail in `docs/spikes/`:
`MERCENARY_SYSTEM_CRITIQUE.md` (0481e6c),
`MERCENARY_HUNTER_MODEL.md` (0474256),
`COOP_WITHOUT_CLASSES.md` (d7858c2),
`ERA_KIT_FAMILIES.md` (b6f9f8b) and `RECRUITMENT_LEGENDS.md` (91fbe23).
They were written in parallel and disagree in places. This document is the
single contract; where a spike conflicts, the resolution below wins.

| # | Contradiction / open point in spikes | Signed-off resolution |
|---|---|---|
| R1 | **Kit model:** 0481e6c/0474256 use a 4-slot recipe (`primary/sidearm/tools/satchel`) with 13 mandatory shared families; d7858c2 uses a 4-slot editable kit from a company locker; b6f9f8b replaces it with universal pattern + capability ratings + era manifest (3–7 item bundles, no fixed slots). | **Adopt b6f9f8b** (pattern + capability + era manifest, no fixed slots, no locker, no kit assembly, no editable equipment). The 4-slot/13-family models and shared locker are rejected. |
| R2 | **Trait effect model:** 0474256/91fbe23 key traits to WW1 actions (`bolt_time`, `reserve_ammo`, `spread`); b6f9f8b keys traits to 14 capability domains so they survive melee/black-powder/modern eras. | **Adopt capability-domain traits** (b6f9f8b), unified catalog below; era rules modules map domains to real mechanics. No action-keyed trait chips. |
| R3 | **Trait count:** 0481e6c/0474256 fix 2 traits; 91fbe23 caps 3 total with tier budgets (1/1/1/2/2 positives; 1–2/1/1/1/mild flaws). | **Adopt 3-trait cap and the tier table** (max 3 total; no candidate ever exceeds 2 positives). |
| R4 | **Two different "tiers":** 91fbe23 uses `tier` for recruitment quality (Founder/Volunteer/Contractor/Specialist/Renowned); b6f9f8b uses `tier` for kit quality (Issue/Veteran/Signature). | Split into two explicit fields: `recruit_tier` (recruitment quality) and `kit.tier` (`issue`/`veteran`/`signature`). They are orthogonal. The kit-tier grammar from b6f9f8b is adopted, superseding 91fbe23's "tier never changes kit" line; the fairness guard is structural (≤ +20% total capability sum, ≤ +1 per domain vs Issue, no new verbs/exclusives, same trait cap/pools). |
| R5 | **Recruitment notice:** 0474256 has one £25 redraw once/cycle; 91fbe23 has tiered notices £40/£80/£140 for 2 candidates + a free floor and free intake. | **Adopt tiered notices**: £0/£0/£40/£80/£140 costs, one paid notice per cycle, 2 candidates, guaranteed pattern choice; free intake 3 per cycle; emergency free refill when roster empty. |
| R6 | **Free candidate trait rule:** 0474256 gives free candidates 1 positive + 1 positive-or-flaw; b6f9f8b says free candidates are complete Issue-or-better with same completeness as paid; 91fbe23 gives Volunteers 1 positive + 1–2 flaws. | **Adopt 91fbe23 tier budgets**; the free floor guarantee is completeness and solo viability, not equal trait ceiling. Kit tiers are capped and any free candidate can still roll Issue/Veteran/Signature (60/32/8). |
| R7 | **WW1 pattern set:** 0474256 has 6 patterns; b6f9f8b has 8 WW1 patterns from 10 universal. | **10 universal patterns, 8 in the WW1 slice** (`line`, `marksman`, `heavy`, `skirmisher`, `sapper`, `signaller`, `medic`, `duelist`). `shield_anchor` and `reach` are supported in other eras, not WW1. |
| R8 | **Retirement:** 0474256 retires to Veterans with no pension and kit leaves with the merc; 91fbe23 adds bounded Veteran/Legend pensions, Legend-Elect criteria, Hall of Fame vs Roll of Honour. | **Adopt 91fbe23 two-path retirement**, bounded pensions, Legend-Elect checklist, Hall of Fame vs Roll of Honour, keepsakes, cosmetic legacy sinks. No inheritance/heirloom/Last Hurrah in slice. |
| R9 | **Revive:** older rules require Support class; spikes replace with medical kit/trait; d7858c2 adds 4 s channel, 25 HP cost, 50 heal, 30 s bleed, no self-revive, trait 3 s. | **Adopt capability-gated revive**: effective `aid` capability qualifies (medic kit or `stretcher_bearer` grant); 4.0 s channel, 3.0 s with Stretcher-Bearer; 25 HP cost, +50 heal, 30 s bleed, no self-revive; amend `INVARIANTS.md` line 12 when implemented. |
| R10 | **Extraction:** current any-player extraction; d7858c2 defines team relief all-living + explicit abandon-downed. | **Adopt team relief + 3 s abandon-downed hold**; solo uses the same hold; disconnects freeze and are brought in at relief. |
| R11 | **Contract risk:** current hidden `???` risk/reward and player-level reward multiplier; spikes say show risk/fee/optional bonus upfront, delete hidden flags and level multiplier, hard must be a real mission modifier. | **Adopt transparent terms**: risk (standard/hard + short intel), fee, optional bonus, era/side/time shown before accepting; remove hidden flags and player-level scaling; hard contracts must apply real mission modifiers. |
| R12 | **Save migration:** 0481e6c proposed v3→v4 identity preservation; user instruction is fresh playtest redesign with no migration burden. Also protocol bump numbered v3→v4 in d7858c2 and save v4 in 91fbe23. | **Fresh save schema v4 `janus-company-v1`, hard reset below v4, no v3→v4 migration**. ENet session protocol also bumps v3→v4, but it is a separate version axis (do not conflate save schema v4 and session protocol v4). |
| R13 | **Personal kit vs company locker:** 0481e6c/d7858c2 had per-company or shared locker; later spikes reject shared storage entirely. | **Reject locker/stash/gear shop**. Personal kit recipe is part of the person; contract-only field stores exist during a mission but are never persisted or transferable. |
| R14 | **Hall scope:** 91fbe23 mentions wandering NPCs as later polish; user asks for Hall in Section now, wandering deferred. | **Slice 1:** static 3D alcove (up to 3 featured Legends) + plaques/keepsakes + accessible text list/cards inside `SECTION → HALL`; ambient wandering home-base NPCs deferred to later art/pose pass. |
| R15 | **Pattern availability across eras:** a medieval `shield_anchor` merc has no direct WW1 binding (WW1 supports 8 patterns). | An era declares `supported_patterns`; optional era-owned `pattern_fallbacks` map unsupported universal patterns to a supported one. Without an explicit fallback the merc is **not deployable** on that contract (disabled in UI with reason), never silently swapped and never deleting the person. Recipe stays unchanged. |
| R16 | **Trait/mod overlap ban:** 91fbe23 forbids candidate traits sharing a modifier axis, allows mods to overlap traits with a total clamp; b6f9f8b defines domain modifiers. | Keep both: candidate traits must have disjoint capability-domain sets; bonded mods may overlap trait domains; **total per-domain capability modifier factor is clamped to 0.75–1.25**. |

**Non-negotiable rejections (signed off, do not reintroduce):**
no mercenary levels or XP; no player XP/level or reward multiplier; no skill
trees/specialization unlocks/veteran trait unlocks; no permanent classes or
role locks; no class capacity/party role caps; no rarity labels/gacha rolls; no
hidden contract risk/reward; no shared stash/locker/armory/trading; no
per-mission kit assembly or equip screen; no gear/weapon/item/attachment shop;
no debt; no paid revive/reroll/premium currency/real-money monetization; no
AI section mates or matchmaking in the slice; no concrete item ids stored on a
mercenary; no cross-era or wrong-side item resolution; no Hall combat/economy
stacking perks; no save migration burden for the playtest redesign.

**Core fantasy / pillars:**

1. **People, not builds.** A mercenary is a named person with a civilian
   origin, a look, two or three human traits, a personal signature kit, and a
   record written by contracts. The company is the persistent character.
2. **Extraction-gated stakes.** Bring the person home with the job done or
   earn nothing; death is permanent and takes their kit, mods and story to the
   Roll of Honour.
3. **Kit is a job, not a spreadsheet.** Pattern + bounded kit tier + bonded mod
   families resolve to concrete era/side items at deploy; no inventory admin,
   no shopping, no cross-era tech bleed.
4. **Free floor, bounded ceiling.** Free intake and emergency refill always let
   play continue; currency buys agency/reliability (guaranteed pattern, better
   tier odds, cleaner flaws), never an exclusive power class or verb.
5. **Section Work, not solos in a lobby.** Roles are soft labels derived from
   kit/capability; every required task has a slower generic fallback; multiple
   simultaneous demands, shared relief/abandon decisions, Section Work credits
   and citations make a section qualitatively stronger without blocking solo.
6. **Solo parity and fair scaling.** The same mission serves 1–7 players;
   scaling changes counts/lanes/frontage/sites only, never enemy HP/aim;
   missions stay ~10–15 minutes at every count.
7. **Era packs over branches.** Shared rules know universal capabilities,
   motifs and task templates; WW1 supplies labels/items/identity/crew tasks/
   decks; future eras add manifests, never era branches.
8. **Truth and $0.** Deterministic pure rules with Python/GDScript parity,
   host-authoritative co-op, local-only saves, no telemetry/cloud/paid
   services/new runtime dependencies, CC0/PD provenance governance.

---

## 1. Person Record & Clean v4 Save (`janus-company-v1`)

### 1.1 Mercenary person record

A mercenary is self-contained and stored inside the company roster/intake/
notice/hall/veterans/memorial records. Universal (era-agnostic) fields:

| Field | Type | Rules |
|---|---|---|
| `uuid` | string `merc-<16 hex>` | Stable unique within roster, intake, notice, hall, veterans, memorial. |
| `name`, `nickname` | strings | Period name + grounded period nickname from the origin era identity pack (no modern action-hero callsigns). |
| `origin` | object | Snapshot `{era_id, origin_id, label, background}`; civilian past, not contract-side loyalty. Snapshot survives even if the origin pack is absent. |
| `look` | object | Stable personal look `{skin_tone, age, build, facial_hair}` (optional `accessory`/`face_seed`) from the origin era identity pool. Uniform/helmet are issued per contract side/era, never selected by origin. |
| `recruit_tier` | enum | `founder`, `volunteer`, `contractor`, `specialist`, `renowned` (recruitment quality; never changes after hire). |
| `traits` | list[string] | 2–3 immutable trait ids total (never more than 3; positive/flaw mix fixed at hire by tier). |
| `kit` | object | Recipe: `{pattern_id, tier, mods, wear}`. `pattern_id` is one of the 10 universal patterns; `tier` is `issue`/`veteran`/`signature`; `mods` is 0–2 distinct universal mod-family ids; `wear` is a non-negative int incremented on extracted service, cosmetic only. **No item ids, no slot names.** |
| `wounded` | bool | Fit = 100 max HP; wounded = 70 max HP at deploy. Persists between contracts. |
| `deeds` | list[object] | Earned deed entries `{deed_id, contract_id, mission_id, era_id, side, hard}`; append-only history, distinct set drives Legend eligibility. |
| `scars` | list[object] | `{mission_id, contract_id, label, era_id, side}`; narrative only (no double penalty). |
| `record` | object | Counters `{contracts, hard_contracts, extracted, hard_extracted, downed, optional_objectives, last_contract_id, last_mission_id, last_era_id, last_side}`. |

Explicitly absent: `class_type`, `role`, `rarity`, `level`, `xp`,
`specializations`, `equipment` list, `max_health` growth, `health` carried
between missions. Roles are derived at display/deploy time from resolved
kit/capability; a person can show multiple soft labels and their effective job
can differ by era/side only through the era manifest (pattern stays the same).

Deterministic look/origin/nickname generation uses the origin era identity
pack, a portable seeded stream (SplitMix64 + FNV-1a seed derivation), and
uniqueness checks across roster + intake + notice + hall + veterans + memorial.
Look fields are saved explicitly so later art/catalog changes never alter an
existing person.

### 1.2 Clean save schema v4 (`janus-company-v1`)

Playtest-stage decision: **no migration**. Schema version `4`; loading any
save/backup below v4 (v3 or older) clears saves/backups/journal and writes a
fresh v4 profile, matching the existing hard-reset policy. After v4, adding
eras never wipes or migrates the company: an era adds a lazily created
`eras.<era_id>` bucket.

```json
{
  "version": 4,
  "schema": "janus-company-v1",
  "active_era_id": "ww1",
  "company": {
    "id": "<uuid>",
    "seed": 1916,
    "ledger": {"funds": 120, "entries": []},
    "cycle": 0,
    "contracts_settled": 0,
    "fees_earned": 0,
    "pension_total_paid": 0,
    "roster": [
      {
        "uuid": "merc-...",
        "name": "Eamon Falk",
        "nickname": "Dusty",
        "origin": {"era_id": "ww1", "origin_id": "glasgow_dockworker", "label": "Glasgow Dockworker", "background": "..."},
        "look": {"skin_tone": "deep", "age": "young", "build": "lean", "facial_hair": "stubble"},
        "recruit_tier": "founder",
        "traits": ["stretcher_bearer", "keeps_cool"],
        "kit": {"pattern_id": "line", "tier": "issue", "mods": [], "wear": 0},
        "wounded": false,
        "deeds": [],
        "scars": [],
        "record": {
          "contracts": 0, "hard_contracts": 0, "extracted": 0, "hard_extracted": 0,
          "downed": 0, "optional_objectives": 0,
          "last_contract_id": null, "last_mission_id": null,
          "last_era_id": null, "last_side": null
        }
      }
    ],
    "intake": {"cycle": 0, "nonce": 0, "era_id": "ww1", "candidates": []},
    "notice": {"cycle": 0, "used": false, "tier": null, "cost": 0, "pattern_choice": null, "candidates": []},
    "hall_of_fame": [],
    "veterans": [],
    "memorial": [],
    "legacy": {"fixtures": [], "benevolent_fund": 0},
    "journal": {"entries": []},
    "discovery": {"entries": []},
    "settings": {},
    "onboarding": {}
  },
  "eras": {
    "ww1": {
      "completions": {},
      "discovery": {},
      "unlocks": {},
      "onboarding_seen": false,
      "contracts_completed": 0
    }
  }
}
```

**Global vs era-scoped rules:**

- **Company-global (never reset or scoped by era switch):** `company.id`,
  `seed`, `ledger` + entries, `cycle`/`contracts_settled`/`fees_earned`/
  `pension_total_paid`, `roster` (with per-person deeds/scars/record), `intake`
  (free draft), `notice` (paid notice), `hall_of_fame`, `veterans`, `memorial`
  (Roll of Honour), `legacy` (fixtures + Benevolent Fund), `journal`,
  `discovery` entries, `settings`, `onboarding`.
- **Era-scoped (`eras.<era_id>`):** `completions`, `discovery`, `unlocks`,
  `onboarding_seen`, `contracts_completed`. Created emptily when an era first
  becomes active; never touches company-global state.
- **Hall/veterans/memorial separation:** living retired Legends only in
  `hall_of_fame`; ordinary living retirees only in `veterans`; dead mercs only
  in `memorial`. None remain in `roster`. Snapshots persist final labels,
  origin/look, traits, kit recipe, deeds, scars, record, `retired_era_id`,
  `retired_side`, `hall_id` (Hall), `keepsake`, `pension_paid`, `retired_cycle`
  where applicable. Memorial records persist `killed_contract_id`,
  `killed_mission_id`, `killed_era_id`, `killed_side`, `killed_hard`,
  `contracts_served`, `legend_elect`, `legend_tier_at_death`, deeds/scars.
- **Draft persistence:** `intake` and `notice` candidates are full mercenary
  records (empty deeds/record except generated look/traits/kit) persisted in the
  save so quit/reload cannot reroll. `notice` stores the chosen tier, cost,
  chosen pattern and 2 candidates; it expires/clears on cycle advance.
  `notice.used`/`cycle` make once-per-cycle durable.
- **Derived, not cached:** `legend_tier`/Legend eligibility is derived from
  record + deeds (no stale flags). Hall/memorial snapshots also store derived
  labels for stable display.
- **No legacy fields:** no `rarity`, `level`, `xp`, `specializations`,
  `class_type`, `player_xp`, `player_level`, `equipment`, `locker`, `storage`,
  or shop fields.
- **Diagnostics/journal:** show dossier summaries, ledger, draft, Hall,
  veterans, Roll of Honour, Section Work credits/citations; local-only no
  cloud/telemetry.
- **`era_profiles.json` save metadata:** `expected_schema: 4`,
  `active_era_field: "active_era_id"`, `hard_reset_below_schema: 4`,
  `company_global_fields` = `[id, seed, ledger, cycle, contracts_settled,
  fees_earned, pension_total_paid, roster, intake, notice, hall_of_fame,
  veterans, memorial, legacy, journal, discovery, settings, onboarding]`,
  `era_scoped_fields` = `[completions, discovery, unlocks, onboarding_seen,
  contracts_completed]`.

### 1.3 Wounds, death, deploy scope

- **No regeneration** in mission or between missions. Remove the current
  `start_mission` full-heal/reset for roster members.
- **Wounded:** set when the deployed merc is downed during the contract and
  still extracts alive; adds a narrative scar. Deploys at 70 max HP.
- Clears on a later clean extraction (alive, objectives/contract survived
  without being downed) or instantly by treatment at Command Post (`£15`
  clamped to `min(15, funds)`); never blocks deploy.
- **Roster:** cap 3 per player = 1 deployed + 2 bench. **Only the deployed merc
  is credited, wounded, killed or settled.** Bench mercs earn nothing and
  cannot die passively (fixes the current roster-wide loop and full-heal bugs).
- **Death:** removed from roster; personal kit recipe/mods lost (there is no
  shared stash); `£15` clamped gratuity; Roll of Honour entry with
  `legend_elect` if eligible before the fatal contract ("Fell before
  retirement"); roster slot opens and next settlement/draft/emergency refill
  makes a replacement available; no fatal-mission deeds awarded.

---

## 2. Kit Pattern, Capability & Era Manifest Grammar

### 2.1 Universal kit patterns (10)

Shared file `game/data/kit_patterns.json` (`janus-kit-patterns-v1`) stores
universal ids, capability vocabulary, pattern contracts, mod families and
crew-task templates. It contains **no era ids, no item ids and no era copy**.

| # | `pattern_id` | Universal label | Core contract (`core_caps`; `core_any` where noted) | WW1 label | Default mod affinity |
|---|---|---|---|---|---|
| 1 | `line` | Line / Assault | `assault>=2`, `melee>=2` | Line Rifleman | `supply` |
| 2 | `marksman` | Marksman / Sharpshooter | `precision>=2`, `overwatch>=2` | Trench Marksman | `sight` |
| 3 | `heavy` | Heavy / Support | `overwatch>=4` | Machine Gunner | `overwatch` |
| 4 | `skirmisher` | Skirmisher / Scout | `assault>=1`, `recon>=2`, `stealth>=1` | Scout | `stealth` |
| 5 | `sapper` | Sapper / Bomber | `assault>=1`, `breach>=3` | Trench Bomber | `field` |
| 6 | `signaller` | Signaller / Observer | `signal>=3` | Signaller | `signal` |
| 7 | `medic` | Stretcher-Bearer / Medic | `aid>=3` | Stretcher-Bearer | `care` |
| 8 | `shield_anchor` | Shield-bearer / Formation Anchor | `formation>=2`, `melee>=2`, `core_any`: `shield>=2` or `reach>=2` | — (not in WW1 slice) | `shield` |
| 9 | `reach` | Polearm / Reach Fighter | `reach>=3`, `melee>=2` | — (not in WW1 slice) | `reach` |
| 10 | `duelist` | Duelist / Bodyguard | `assault>=2`, `melee>=3` | Trench Raider | `melee` |

Mounted/cavalry is **deferred** and never a universal pattern; if a future era
needs it, it is an explicitly declared era-local extension with its own
runtime/assets/gates.

**Era support matrix (design, not production packs):**

| Pattern | WW1 | Medieval | Pike & Shot | Modern Urban |
|---|:--:|:--:|:--:|:--:|
| `line` | yes | yes | yes | yes |
| `marksman` | yes | yes | yes | yes |
| `heavy` | yes | no | no | yes |
| `skirmisher` | yes | yes | yes | yes |
| `sapper` | yes | yes | yes | yes |
| `signaller` | yes | yes | yes | yes |
| `medic` | yes | yes | yes | yes |
| `shield_anchor` | no | yes (Shield-bearer) | yes (Pike Guard) | optional extension later |
| `reach` | no | yes (Halberdier/Billman) | no (Pike Guard covers reach) | no |
| `duelist` | yes (Trench Raider) | yes (Bodyguard) | yes (Targeteer/Swordsman) | yes (CQB Assault) |

Era manifests declare `supported_patterns` (a subset of universal + explicit
era extensions) and optional `pattern_fallbacks` (unsupported → supported).
A merc whose `pattern_id` is unsupported without a declared fallback is not
deployable on that contract (UI shows why); the recipe is untouched, and
resolution never substitutes items silently.

### 2.2 Capability vocabulary (14 domains)

| Capability | Meaning | Typical sources |
|---|---|---|
| `assault` | Close/point fighting, trench/node/room clearing | rifles + grenades, swords, SMG, bayonet |
| `overwatch` | Suppress/hold a lane with fire or threat | rifle/LMG/longbow/caliver/DMR/SAW |
| `precision` | Deliberate ranged pick | marksman rifle/bow/crossbow/caliver/DMR |
| `breach` | Cut wire, pry, sap, petard, demolish | wire cutters, charges, axe/pick, petard, spade |
| `recon` | Spot, mark, track, pathfind | binoculars, trailcraft, light order, optics |
| `signal` | Relay orders, call support, coordinate | field telephone, horn/banner, colours/drum, radio |
| `aid` | Revive, treat, stabilise | first-aid satchel/surgeon kit/IFAK; Stretcher-Bearer trait |
| `melee` | Hand-to-hand shock/parry | bayonet/club, sword/spear, dagger, SMG+knife |
| `reach` | Polearm reach, break shield/pike wall | spear/pike/bill/halberd |
| `shield` | Shield/cover protection for self/lane | kite/heater/target/ballistic shield |
| `formation` | Anchor a formation/wall/hedge | shields, pikes, banners, drums, colours |
| `armor` | Body armour/load-bearing durability | mail, gambeson, breastplate, plate carrier |
| `stealth` | Concealment/quiet movement | scrim, cloak, light order, smoke, ghillie |
| `supply` | Ammunition/reserve/consumable sustain | ammo satchel, quiver, bandolier, mag pouches |

**Deterministic capability math (Python/GDScript parity contract):**

1. Item capability ratings are integers `0..6`.
2. Base domain rating = sum of ratings across the resolved kit's items,
   clamped to `0..6` per domain (pre-mod base).
3. Trait grants apply as `base = max(base, grant)` per domain (for example
   `stretcher_bearer` grants `aid = 2`), then all trait/mod multipliers apply.
4. Modifiers are integer percentages (for example `+10% = 110`, `-12% = 88`).
   For modifiers on a domain, multiply all integer percentage factors exactly
   then divide once by `100^(n-1)` with integer floor to get a canonical
   percent factor `factor_pct` (`100 = neutral`), then clamp to **75–125** (the
   signed-off 0.75–1.25 clamp).
5. Threshold comparisons use integer math: `base * factor_pct >= threshold *
   100` (inclusive). Displayed effective rating is `base * factor_pct / 100`
   rounded half-up to two decimals. Parity fixtures freeze the exact values.

### 2.3 Bonded mod families (6)

Max **2 bonded mods** per mercenary, no duplicates (`mods[]` in kit recipe).
Mods are universal families; each era manifest binds labels/visuals/details.
Earned after hard or optional-objective extraction (deterministically offered;
pick one or skip), or arrive at hire per recruitment tier (10%/35%/100%).
Lost on death; never transferred or sold.

| Family | Modifiers | WW1 label | Medieval | Pike & Shot | Modern |
|---|---|---|---|---|---|
| `sight` | `precision ×1.15` | Sighting | Waxed Bowstring | Match Cord & Rest | Optic Zero |
| `grip` | `melee ×1.12`, `overwatch ×1.06` | Wrapped Grip | Wrapped Grip | Gauntlet Grip | Textured Grip |
| `load` | `supply ×1.15`, `armor ×1.08` | Extra Pouches | Extra Straps | Powder Flask Strap | Improvised Mag Pouches |
| `care` | `aid ×1.15` | Field Dressing | Clean Linen | Surgeon's Apron | Blowout Kit |
| `field` | `breach ×1.15`, `stealth ×1.08` | Wire Gloves | Sapper's Gloves | Petard Gloves | Breacher's Gloves |
| `signal` | `signal ×1.15` | Signal Whistle | Brass Call | Spare Drum Cord | Spare Battery |

The effect always stays a capability-domain multiplier (never "bolt cycle" or
"reserve ammo"); each era's rules module maps the domain to its real mechanics.

### 2.4 Traits catalog (shared, capability domains)

Shared file `game/data/company_traits.json` (`janus-company-traits-v1`) holds
the unified 9-positive / 7-flaw catalog (4 mild, 3 rough). Trait ids are
era-agnostic; plain-text effect sentences are resolved from active domains and
the era rules module (on a dossier, show only domains active for that kit/era;
generic fallback sentence uses the domain effect).

**Positives (9; all eligible in every tier's positive pool):**

| Id | Label | Modifiers / grant | Domains |
|---|---|---|---|
| `steady_nerves` | Steady Nerves | `precision ×1.10`, `overwatch ×1.10` | precision, overwatch |
| `keen_eye` | Keen Eye | `precision ×1.08`, `recon ×1.15` | precision, recon |
| `strong_back` | Strong Back | `armor ×1.12`, `supply ×1.08` | armor, supply |
| `quick_hands` | Quick Hands | `melee ×1.10`, `supply ×1.08` | melee, supply |
| `iron_gut` | Iron Gut | `overwatch ×1.10`, `formation ×1.10`, `shield ×1.08` | overwatch, formation, shield |
| `field_wise` | Field Wise | `breach ×1.12`, `stealth ×1.08`, `recon ×1.05` | breach, stealth, recon |
| `gentle_hands` | Gentle Hands | `aid ×1.18` | aid |
| `stretcher_bearer` | Stretcher-Bearer | grants `aid = 2`, `aid ×1.10` | aid |
| `swift_step` | Swift Step | `stealth ×1.10`, `assault ×1.05` | stealth, assault |

**Flaws (7):**

| Id | Label | Severity | Modifiers | Domains |
|---|---|---|---|---|
| `short_sighted` | Short-Sighted | mild | `precision ×0.88`, `recon ×0.90` | precision, recon |
| `hard_of_hearing` | Hard of Hearing | mild | `signal ×0.90`, `recon ×0.85` | signal, recon |
| `game_leg` | Game Leg | mild | `stealth ×0.88`, `assault ×0.92` | stealth, assault |
| `by_the_book` | By the Book | mild quirk | `overwatch ×1.06`, `assault ×0.90` | overwatch, assault |
| `green` | Green | rough | `formation ×0.88`, `overwatch ×0.90` | formation, overwatch |
| `shaky_hands` | Shaky Hands | rough | `precision ×0.88`, `melee ×0.90` | precision, melee |
| `loud_footed` | Loud-Footed | rough | `stealth ×0.80`, `recon ×0.90` | stealth, recon |

**Generation rules (pure rules + validator):**

- No duplicate trait ids.
- Max 3 traits total per mercenary; positives never exceed 2.
- Two traits on the same candidate may not touch the same capability domain
  (disjoint domain sets), keeping effects legible and preventing stacking.
- Every shared trait and mod family must hook at least one capability domain
  present in each registered era's manifest (`trait_domains` validation); no
  dead chips. Cut/replace rather than show an inactive trait.
- `by_the_book` is a trade-off quirk: positive overwatch, negative assault.
- Mods may overlap trait domains; the per-domain total modifier factor clamp
  (75–125) applies after combining all trait and mod factors.

### 2.5 Kit tiers (3 bounded tiers)

Every era manifest binds every supported pattern × side × all 3 tiers.

| Tier id | WW1 | Medieval | Pike & Shot | Modern | Meaning |
|---|---|---|---|---|---|
| `issue` | Issue | Levy | Rookie | Standard | Complete baseline kit (3–7 items); no upgrade items |
| `veteran` | Veteran | Retinue | Old Hand | Seasoned | Issue + one upgrade item (+1 to one capability) |
| `signature` | Signature | Household | Private Purchase | Custom | Issue + two distinct upgrade items (+1 each) |

**Hard balance policy (validated in data):**
- All tiers are complete, era/side legal, meet the pattern's `core_caps`/
  `core_any`, have 3–7 unique items, and introduce **no new verbs, no
  exclusive patterns, no item outside the era catalog**.
- A tier is monotonic relative to Issue (no capability decrease).
- **Signature total capability sum ≤ Issue sum × 1.20** and **every single
  domain ≤ Issue domain + 1**. Veteran is bounded by the same policy.
- Tier is part of the recipe (`kit.tier`), never an item id; kit tier does not
  change recruitment trait budgets; paid notices improve tier odds only.

### 2.6 Era kit manifest (`kit_<era>.json`, schema `janus-era-kit-v1`)

One manifest per era, referenced by the era profile (`content.catalogs.kit`)
and preloaded. WW1 slice path: `game/data/ww1/kit_ww1.json` (moves with the
era pack later). Required fields:

```json
{
  "schema": "janus-era-kit-v1",
  "era_id": "ww1",
  "sides": ["british_commonwealth", "german_empire"],
  "default_side": "british_commonwealth",
  "tier_labels": {"issue": "Issue", "veteran": "Veteran", "signature": "Signature"},
  "balance_policy": {"max_tier_total_gain": 0.20, "max_tier_domain_gain": 1},
  "black_powder": "issue",
  "supported_patterns": ["line", "marksman", "heavy", "skirmisher", "sapper", "signaller", "medic", "duelist"],
  "pattern_fallbacks": {},
  "pattern_bindings": {
    "<pattern_id>": {
      "label": "<era-local label>",
      "signature": "<short flavour>",
      "kits": {
        "<side>": {
          "issue": {"items": ["<item-id>", "..."]},
          "veteran": {"items": ["..."]},
          "signature": {"items": ["..."]}
        }
      }
    }
  },
  "items": {
    "<item-id>": {
      "label": "<label>", "sides": ["<side>"], "era_id": "ww1",
      "kind": "weapon|gear|upgrade|protection",
      "capabilities": {"<domain>": 0},
      "slot_role": "main|offhand|protection|utility|upgrade",
      "weapon_id": "optional weapon catalog id",
      "asset_ref": "optional res:// asset root"
    }
  },
  "mod_bindings": {
    "<family>": {"label": "<era label>", "visual": "<visual note>", "summary": "<text>"}
  },
  "crew_tasks": [
    {
      "id": "<canonical crew task id>",
      "label": "<era label>",
      "caps": ["<domain>"],
      "threshold": 3,
      "fast_seconds": 5.0,
      "generic_seconds": 14.0,
      "generic_source": "<baseline|field_store|prop|aid_post>",
      "optional": false
    }
  ],
  "trait_domains": ["assault", "..."],
  "visual_identity": {
    "<side>": {
      "uniform": "...", "headgear": "...", "palette": "...", "insignia": "...",
      "tier_trim": {"issue": "...", "veteran": "...", "signature": "..."}
    }
  }
}
```

**Manifest validation (Python + GDScript):**
- All required fields present; `era_id` matches profile; every side binds every
  supported pattern at all 3 tiers to 3–7 unique item ids in this manifest's
  `items`; every item's `era_id` equals manifest `era_id` and side list
  contains the binding side (zero wrong-side/cross-era resolution); no
  unknown/duplicate items.
- Pattern core contracts met on base ratings; tier policy meets balance caps;
  no core regression; `mod_bindings` covers all 6 families; every supported
  pattern has a label.
- `trait_domains` covers every trait/mod family hook; `crew_tasks` count 8–9,
  all task ids known, `0 < fast_seconds < generic_seconds`, every required
  task has a valid generic source and is generic-solvable; field-store items
  are era/side valid; revive is never a required task.
- `pattern_fallbacks` targets are supported, acyclic, and never point outside
  the manifest.
- `black_powder` policy: `none` (no black powder at all), `siege_only` (no
  player firearm items; enemy/objective siege props only), `issue` (firearms
  allowed for the era). A manifest with `black_powder != "issue"` may not bind
  any firearm item to a player kit. WW1 = `issue`; medieval = `siege_only`;
  pike-and-shot = `issue` (slow matchlock/wheel-lock).

**Recipe validation:** `kit` must contain only `pattern_id`, `tier`, `mods`,
`wear` (plus no item ids/slot names). Unknown pattern/tier/mod/trait/era/side
is rejected; cross-era/wrong-side items are structurally impossible because
the person stores no item ids.

**Resolution API:** `resolve_kit(recipe, trait_ids, manifest, era_id, side)`
returns `{items[], labels[], pattern_label, tier_label, mod_labels[],
base_capabilities{}, effective_capabilities{}, active_trait_domains[],
revive_capable, soft_labels[], fallback_used, errors[]}` and asserts each
resolved item's `era_id == era_id` and side legality. Hosts re-resolve on
co-op registration; clients use the same pure rules for local preview.

### 2.7 WW1 slice manifest (8 patterns)

`game/data/ww1/kit_ww1.json` uses existing weapons/kit labels (weapons stats in
`weapons.json`; no new weapon stats needed for the slice; a scoped SMLE/G98
is a later data+asset addition, not a blocker). Issue kits below; Veteran
adds one +1 upgrade item, Signature a second distinct +1 item (balance caps
enforced). Exact 0–6 item ratings and full 4-era kit tables live in the spike
appendix `docs/spikes/ERA_KIT_FAMILIES.md` §4 and prototype; the table below
fixes labels, kits, and core verbs.

| Pattern | WW1 label | Issue kit British Commonwealth | Issue kit German Empire | Core verbs (pattern) |
|---|---|---|---|---|
| `line` | Line Rifleman | SMLE No.1 MkIII · Pattern 1907 Bayonet · Mills No.5 · Wire Cutters | Gewehr 98 · Trench Club · Stielhandgranate M1917 · Wire Cutters | overwatch 3, assault 5, breach 3, melee 2 |
| `marksman` | Trench Marksman | SMLE No.1 MkIII · Webley Mk VI · Binoculars · Scrim Veil | Gewehr 98 · Luger P08 · Binoculars · Scrim Veil | overwatch 3, precision 3+ (T2), recon 3, stealth 2 |
| `heavy` | Machine Gunner | Lewis Gun · Webley Mk VI · Ammo Satchel · Wire Cutters | MG08/15 · Luger P08 · Ammo Satchel · Wire Cutters | overwatch 4, assault 3, supply 2, breach 2 |
| `skirmisher` | Scout | SMLE No.1 MkIII · Webley Mk VI · Binoculars · Smoke Bombs | Gewehr 98 · Luger P08 · Binoculars · Smoke Bombs | recon 3, stealth 2, assault 4 |
| `sapper` | Trench Bomber | SMLE No.1 MkIII · Mills No.5 · Wire Cutters · Demolition Satchel | Gewehr 98 · Stielhandgranate M1917 · Wire Cutters · Demolition Satchel | breach 6, assault 6, overwatch 3 |
| `signaller` | Signaller | SMLE No.1 MkIII · Webley Mk VI · Field Telephone · Smoke Bombs | Gewehr 98 · Luger P08 · Field Telephone · Smoke Bombs | signal 4, assault 4, stealth 2 |
| `medic` | Stretcher-Bearer | SMLE No.1 MkIII · Webley Mk VI · First Aid Satchel · Smoke Bombs | Gewehr 98 · Luger P08 · First Aid Satchel · Smoke Bombs | aid 4, assault 4, stealth 2 |
| `duelist` | Trench Raider | Trench Club & Knife · Webley Mk VI · Mills No.5 · Smoke Bombs | Luger P08/Trench Club · Stielhandgranate M1917 · Smoke Bombs | melee 4, assault 4, stealth 2 |

Upgrade item examples (data-driven +1): Bandolier (`supply+1`), Section Map
(`recon+1`), Match-Grade Ammo (`precision+1`), Spotting Scope (`recon+1`),
Spare Parts (`supply+1`), Signal Lamps (`signal+1`), Compass (`recon+1`),
Whistle (`signal+1`), Extra Charges (`breach+1`), Tunneller's Map (`recon+1`),
Signal Flags (`signal+1`), Spare Wire (`supply+1`), Extra Dressings
(`aid+1`), Stretcher Sling (`supply+1`), Knuckle Duster (`melee+1`), Raid
Smoke (`stealth+1`). All are era/side legal kit items in `kit_ww1.json`.

**WW1 side visual identity:** British = Khaki 1902 service dress, Brodie Mk I
with scrim net, khaki/olive, divisional patch; German = Feldgrau M1910/15
tunic, Stahlhelm M1916, feldgrau/steel, regimental cockade; tier trim for
Issue/Veteran/Signature. Uniform/helmet derive from **contract side/era**, not
origin nationality; personal look fields persist.

### 2.8 Medieval, Pike-and-Shot and Modern example tables

Design examples only — **not production eras** until packs have runtime,
authored CC0/PD assets, provenance and gates. Full item lists, capability
ratings and prototype output are in `docs/spikes/ERA_KIT_FAMILIES.md` §4.

**Medieval Siege/Field (melee-heavy, 9 patterns, `black_powder: siege_only`,
`side` Crown Host / Free Cantons):**

| Pattern | Label | Issue kit (Crown Host / Free Cantons) | Core verbs |
|---|---|---|---|
| `line` | Man-at-Arms | Arming Sword/Falchion · Spear · Target Shield · Gambeson | melee 6, assault 4, reach 3, formation 2 |
| `shield_anchor` | Shield-bearer | Kite/Heater Shield · Arming Sword/Falchion · Mail Shirt · Spear | shield 4, formation 2, armor 5, melee 5, assault 3, reach 3 |
| `reach` | Halberdier / Billman | Bill/Halberd · Gambeson · Dagger | reach 4, melee 5, assault 2, armor 3 |
| `marksman` | Longbowman / Crossbowman | Longbow/Crossbow · Quiver & Bowstrings or Bolt Case · Dagger · Gambeson | precision 4, overwatch 3/2, melee 2, armor 3, supply 2 |
| `skirmisher` | Skirmisher | Javelins/Sling · Buckler · Dagger · Hooded Cloak & Trailcraft | precision 2, assault 2/1, shield 2, melee 4, stealth 3, recon 3 |
| `sapper` | Pioneer | Pioneer Axe · Mining Pick · Firepot & Pitch · Gambeson | breach 8, melee 2, assault 2, armor 3 |
| `signaller` | Horn-blower / Herald | Signal Horn · Herald's Banner · Arming Sword/Falchion · Gambeson | signal 6, formation 5, melee 3, assault 2, armor 3 |
| `medic` | Barber-Surgeon | Surgeon's Kit · Linen Bandages · Dagger · Gambeson | aid 5, melee 2, armor 3 |
| `duelist` | Duelist / Bodyguard | Longsword/Bastard Sword · Buckler · Mail Shirt · Dagger | melee 5, assault 2, shield 2, armor 4 |

**Pike & Shot (mixed black powder, 8 patterns, `black_powder: issue`,
`side` Tercio / Brigade, shared item ids with distinct side visuals):**

| Pattern | Label | Issue kit | Core verbs |
|---|---|---|---|
| `line` | Musketeer | Matchlock Musket · Musket Rest · Side Sword · Bandolier & Powder Flasks | precision 4, overwatch 3, assault 3, melee 3, supply 2 |
| `shield_anchor` | Pike Guard | Pike · Morion · Breastplate · Side Sword | reach 4, formation 3, melee 5, assault 3, armor 5 |
| `marksman` | Marksman / Caliver | Caliver · Musket Rest · Side Sword · Powder Horn | precision 4, overwatch 4, assault 3, melee 3 |
| `skirmisher` | Forlorn Hope / Light Shot | Caliver · Side Sword · Target/Buckler · Light Order | precision 3, overwatch 4, assault 3, melee 3, shield 2, stealth 3, recon 3 |
| `sapper` | Petardier | Petard · Entrenching Spade · Boarding Axe · Side Sword | breach 8, melee 4, assault 2 |
| `signaller` | Ensign / Drummer | Company Colours · Side Drum · Side Sword · Wheel-lock Pistol | signal 7, formation 5, melee 4, assault 3 |
| `medic` | Barber-Surgeon | Surgeon's Chest · Lint & Bandages · Side Sword · Wheel-lock Pistol | aid 5, melee 4, assault 3 |
| `duelist` | Targeteer / Swordsman | Broadsword · Target/Buckler · Breastplate · Wheel-lock Pistol | melee 5, assault 3, shield 2, armor 3 |

**Modern Urban (ranged-heavy, 8 patterns, `black_powder: issue`, shared item
ids with distinct side visuals):** `line` Rifleman, `marksman` Squad
Marksman, `heavy` Support Gunner (SAW), `skirmisher` Scout/Recon, `sapper`
Breacher/Engineer, `signaller` Radio Operator, `medic` Combat Medic, `duelist`
CQB Assault (SMG + ballistic shield/knife). Full issue kits/ratings in
`ERA_KIT_FAMILIES.md` §4.4.

**Black-powder policy (binding):** `none` = no powder weapons at all;
`siege_only` = no player firearms; black powder only as enemy/objective siege
prop (e.g., bombard/handgonne) with long reload and smoke/weather limits — no
"gun in a sword fight"; `issue` = era-appropriate firearms are standard
(WW1/modern/pike-shot). Validators reject a non-`issue` manifest binding any
firearm item to a player pattern.

---

## 3. Recruitment, Economy, Ledger & Co-op Ownership

### 3.1 Recruitment quality tiers (canonical)

Shared catalog `game/data/company_rules.json` (`janus-company-rules-v1`) owns
all numbers below; UI/copy uses era labels for patterns/tiers. **Signing is
always free after candidate generation** (no signing fee, no upkeep, no
pay-to-deploy).

| Tier | How obtained | Notice cost | Candidates | Positives | Flaws | Starting bonded mod chance | Kit tier odds | Pattern rule |
|---|---|---:|---:|---:|---|---:|---|---|
| `founder` | Fresh company, once | £0 | 1 auto | 1 (+1 flaw) | 1 any | 0% | guaranteed `issue` | fixed `line` |
| `volunteer` | Free intake: 3 per settled contract; emergency refill 3 if roster empty | £0 | 3 per cycle | 1 | 1 any (65%) or 2 any (35%) | 0% | 60% issue / 32% veteran / 8% signature | 3 distinct patterns across intake |
| `contractor` | Paid notice (one per cycle) | £40 | 2 | 1 | 1 any | 10% | 20% issue / 50% veteran / 30% signature | 2 distinct; one guaranteed chosen pattern |
| `specialist` | Paid notice (one per cycle) | £80 | 2 | 2 | 1 any | 35% | 20% issue / 50% veteran / 30% signature | 2 distinct; one guaranteed chosen pattern |
| `renowned` | Paid notice (one per cycle) | £140 | 2 | 2 | **1 mild only** | 100% (guaranteed 1) | 20% issue / 50% veteran / 30% signature | 2 distinct; one guaranteed chosen pattern |

Rules: hard cap **3 traits total**; no duplicate ids; disjoint capability
domains between the candidate's traits; positives pool = 9 positives above;
flaw pool = 7 flaws (Renowned draws only the 4 mild flaws); a paid notice's
chosen pattern comes from the active era's `supported_patterns` and candidate 1
uses it while candidate 2 uses a distinct supported pattern; starting mod picks
deterministically from the 6 universal mod families; no hidden rarity roll,
no pity counter, no paid reroll; **all traits/effects/kit preview/kit tier are
visible before signing**. Candidate generation is deterministic from
`(company.seed, cycle, nonce/domain, era_id, tier, pattern_choice)` using
SplitMix64 + FNV-1a domain separation; persisted in save so reload cannot
reroll.

**Hiring flow:**
1. Fresh company: 1 Founder (`line`, `issue`, 1 positive + 1 flaw any) + 3 free
   Volunteer intake candidates at `£120` starting ledger.
2. Each settled contract (any outcome): `cycle += 1`, notice expires and
   clears, 3 fresh Volunteer candidates replace intake; `intake.cycle =
   cycle`, `nonce = 0`, `notice.used = false`.
3. One paid notice per cycle: requires an open roster slot (roster `3/3`
   disables action) and `ledger >= cost`; deducts cost immediately, generates
   and persists 2 candidates, marks `notice.used`/`cycle`; no reroll after
   viewing; expires next settlement if unsigned; rejected attempts charge
   nothing.
4. Emergency free floor: whenever roster is empty and intake has no signable
   candidates, `ensure_free_floor` immediately generates 3 free Volunteers at
   £0 (even if funds are £0) and logs zero-amount
   `emergency_volunteer_intake`; this guarantees a playable mercenary after
   wipe/bankruptcy.
5. Roster cap 3 (1 deployed + 2 bench); signing requires an open slot; no paid
   roster expansion in slice. No unlimited free refresh button and no
   quit/reload reroll.

### 3.2 Ledger, contract fees & settlement

All currency is integer GBP in the company ledger; funds never go negative
and there is **no debt**. All entries are append-only `{kind, amount, ...}`.

| Constant | Value |
|---|---:|
| Starting ledger (fresh company) | **£120** |
| Standard contract fee | **£120** |
| Hard contract fee | **£180** (×1.5; must apply real mission modifiers) |
| Optional objective bonus | **£30** (only with objectives complete + extracted alive) |
| Wound treatment | **£15**, clamped to `min(15, funds)` |
| Death gratuity | **£15**, clamped to `min(15, funds)` |
| Notice costs | £40 Contractor / £80 Specialist / £140 Renowned |
| Veteran retirement pension | `0` if extractions = 0 else `min(£40, £10×(extractions−1) + £10×hard_extractions)` |
| Legend retirement pension | `min(£150, £40 + £15×extractions + £10×hard_extractions + £5×distinct_deeds)` (requires Legend-Elect) |
| Legacy cosmetic fixtures | `oak_cabinet` £40 · `regimental_silver` £60 · `trench_map_table` £80 (one-time, cosmetic only) |
| Company Benevolent Fund | donations in **£25** increments; cosmetic patron tiers at £25 / £50 / £100 / £250; never converts back to cash/combat |

**Contract terms shown before accepting:** era/time/place, mission, side,
risk (`standard` or `hard`) + short `intel` line explaining the hard
modifiers, base fee, optional objective label + bonus. Hidden
`difficulty_hidden`/`reward_hidden` flags and `???` chips are removed; hard
modifiers are real mission data (e.g., no preliminary barrage, stronger
garrison, tighter relief/time, extra patrol/wire). Offering stays 2–3 distinct
deterministic host-generated options; no player-level reward multiplier; board
refresh cadence is per contract cycle (no unlimited free refresh slot machine).

**Settlement matrix (host-authoritative mission facts, per deployed merc):**

| Outcome | Fee | Wound/scar | Record/kit | Death/ledger |
|---|---|---|---|---|
| Objectives complete + deployed merc extracted alive | `fee` + `optional_bonus` if optional done | downed during mission → `wounded=true` + scar; clean extraction clears prior wound (no new scar) | contracts/extracted/hard/optional counters; `wear += 1`; eligible for field-mod offer | no gratuity; record kept; kit/mods stay with person |
| Extracted alive, objectives incomplete | £0 | per downed/clean rule | survived/wear/record update as applicable | no gratuity; not a death |
| Alive but not extracted (withdrawn/aborted/left) | £0 | unchanged | returns to roster | no memorial, no gratuity |
| Killed (with or without objectives) | £0 | dead | contracts/hard/optional served counters; fatal-mission deeds not awarded | gratuity `min(15, funds)`; personal kit+mods lost; Roll of Honour; roster slot opens |
| Aborted/withdrawn before completion | £0 | unchanged | returns to roster | no settlement penalty |

**Wounds:** Fit = 100 max HP, Wounded = 70 max HP; no regen; treatment clears
wounded for `min(15, funds)`; clean extraction clears wounded; wounded deploy
is allowed and never blocked by funds. Downed/extracted adds scar; then a clean
extraction clears the wound state.

**Field mod offer:** after a settled contract where the deployed merc
extracted alive with objectives complete and (hard OR optional completed),
Results offers 2 deterministic unowned mod families (not already in
`kit.mods`); pick one or skip; max 2 total; no shop, no currency purchase of
mods. Starting mods come only from the tier roll above; max 1 at hire. Mods are
lost on death with the person.

**Anti-exploit guarantees (tested):** 0-extraction retirement pays £0;
notice-then-immediate-retire loses the notice fee and pays £0; pensions are
service-gated and capped; campaign test asserts total pensions paid ≤ fees
earned; ledger never negative; no 60-iteration retire→recruit free loop profit;
notice spam blocked by one-per-cycle/slot/funds; free churn yields £0.

### 3.3 Company progression / attachments (no XP)

The only long-term mechanical growth is the capped bonded field-mod system on
a specific living merc (max 2). Everything else is identity/record/currency:
scars, deeds, citations, wear notches, nicknames, keepsakes, Hall of Fame,
Roll of Honour, Veterans, ledger, legacy fixtures/Benevolent Fund. There is no
per-merc level/XP/skill tree or hidden power curve; company standing tiers
from the earlier critique are **not** in the slice (revisit only as data if
playtests demand; never as XP).

### 3.4 Co-op ownership & settlement

- Each player brings **their own mercenary** from their own local company
  save (roster cap 3, 1 deployed per contract per player). Solo is one player
  with one merc.
- At lock-in/start, each peer sends its deployed snapshot (see protocol §6.4);
  the **host re-resolves/validates** every snapshot against shared trait/mod
  catalogs and the contract era/side kit manifest, and derives all
  capabilities/modifiers/revive itself. Clients cannot spoof items/traits/
  mods/wounded/capabilities.
- Host broadcasts authoritative per-peer outcomes (objectives complete,
  optional complete, extracted/killed/left-behind, downed, Section Work
  events, deed ids, credits/citations). **Each participating local company
  settles only its own merc locally**: its own ledger fee/optional/bonus,
  wounds/deeds/memorial/hall/draft updates. No client outcome claims are
  trusted; no shared economy, no shared loot competition; every extracted merc
  after objectives complete earns their own company's fee (duplicated payout
  intentional).
- No shared stash, shared Hall or cross-player retirement; the locals are
  independent. Lobby may display cosmetic peer titles (tier/legend/deed count)
  from snapshots; titles never grant combat/economy bonuses nor enforce party
  composition.

---

## 4. Deeds, Legend Status, Retirement & Hall of Fame

### 4.1 Shared deeds catalog (13) — `game/data/deeds.json`

Earned on **objectives complete + extracted alive** unless noted. Stored as
per-merc entries `{deed_id, contract_id, mission_id, era_id, side, hard}`.
Eligibility counts **distinct deed ids**; repeats are history only. Dead
mercs' deeds freeze; fatal-mission deeds are not awarded. Solo earns all
solo-tagged deeds; co-op-only deeds require `player_count >= 2`. Era packs
bind their mission/objective/Section Work events to these shared ids (or
declare era-local deeds); shared code never hardcodes WW1 mission ids/names.

| Id | Label | How earned | Notable? | Solo | Co-op |
|---|---|---|:--:|:--:|:--:|
| `took_strongpoint` | Took the Strongpoint | Assault: capture the strongpoint objective + extract alive | no | yes | yes |
| `bombed_dugout` | Bombed the Dugout | Assault: bomb the dugout objective + extract alive | no | yes | yes |
| `held_the_line` | Held the Line | Defense: complete all holds + extract alive | no | yes | yes |
| `repelled_the_wave` | Repelled the Wave | Defense: repel a counterattack wave + extract alive | no | yes | yes |
| `stopped_the_patrol` | Stopped the Patrol | Defense: stop the opposing patrol event + extract alive | no | yes | yes |
| `recovered_orders` | Recovered the Orders | Assault optional objective + extract alive | **yes** | yes | yes |
| `reported_lanes` | Reported the Lanes | Defense optional objective + extract alive | **yes** | yes | yes |
| `hard_extraction` | Hard Extraction | Hard contract, objectives complete + extract alive | **yes** | yes | yes |
| `wire_under_fire` | Cut Wire Under Fire | Cut wire while exposed/under fire + extract alive | **yes** | yes | yes |
| `brought_home` | Brought Home | Extracted alive after being downed (also adds scar) | **yes** | yes | yes |
| `flawless_hold` | Flawless Hold | Hard defense, objectives complete, no downs, no lane breach, all waves repelled, extract alive | **yes** | yes | yes |
| `saved_ally` | Brought Them Back | Co-op: revive a downed ally | **yes** | no | yes |
| `no_one_left_behind` | No One Left Behind | Co-op (≥2 players): all living section members extracted together | **yes** | no | yes |

### 4.2 Legend tiers & eligibility checklist

| State | Criteria (no XP/levels) | Unlocks / display |
|---|---|---|
| `NONE` | No extracted contracts | Fresh mercenary |
| `VETERAN` | ≥1 extraction with objectives complete | Badge; ordinary retirement eligible; small Veteran pension |
| `REMARKABLE` | ≥2 extractions AND ≥2 distinct deeds | Badge/progress; still building toward Legend |
| `LEGEND-ELECT` | **≥3 extractions AND ≥3 distinct deeds AND ≥1 notable deed** | Gold `LEGEND-ELECT` badge on dossier/muster/results; `RETIRE AS LEGEND` enabled; notification when first reached; remains deployable |
| `LEGEND` (Hall) | Player chooses `RETIRE AS LEGEND` while Legend-Elect and not deployed | Hall of Fame record/plaque/keepsake/showroom presence + one-time pension |
| `VETERAN (retired)` | Player chooses ordinary retirement any living merc not deployed | Veterans roll + one-time Veteran pension; not in Hall |
| `FALLEN` | Killed on a contract (eligible or not) | Roll of Honour record; `legend_elect` flag if eligible before the fatal contract ("Fell before retirement"); never Hall |

Dossier checklist always shows progress, e.g. `LEGEND ELIGIBILITY — 2/3
extractions · 3/3 distinct deeds · notable deed ✓ — Next: 1 more extraction`.
`extra = record.extracted` (objectives complete + extracted alive);
`hard_extractions` = those on hard contracts; `distinct_deeds` = set of deed
ids on the merc.

### 4.3 Retirement rules & retirement modal

Retirement is only in the Command Post **Section → dossier** (never quick
action on Deploy/Results), blocked while the merc is deployed, irreversible,
confirmed by a modal with hold-to-confirm; it frees a roster slot.

- **Keep serving (default if nothing done):** Legend-Elect stays deployable
  and continues earning fees/deeds; death while serving sends them to the Roll
  of Honour and forfeits Hall/pension/keepsake.
- **Retire (Veteran):** any living non-deployed merc at any time. Pension:
  `0` if `extractions == 0`, else `min(£40, £10×(extractions−1) +
  £10×hard_extractions)`. Moves to `company.veterans` (snapshot; kit leaves
  with them; no stash/return). Not in Hall.
- **Retire as Legend:** only `LEGEND-ELECT` and not deployed. Pension:
  `min(£150, £40 + £15×extractions + £10×hard_extractions +
  £5×distinct_deeds)`. Moves to `company.hall_of_fame` with `hall_id`
  (`hall-NNN`), full snapshot, `keepsake` (deterministic from era/shared
  cosmetic keepsake list), `pension_paid`, `retired_era_id`, `retired_side`,
  `retired_cycle`; enables Hall plaque/keepsake/showroom presence. No
  stacking combat/economy perk; the bounded one-time pension is not a Hall
  perk.

Modal shows side-by-side `RETIRE AS LEGEND` / `RETIRE (VETERAN)` (when
eligible) with exact pension, Hall/veterans consequence, keepsake preview,
irreversibility, and `KEEP SERVING` cancel.

### 4.4 Hall of Fame, Roll of Honour & home-base presence

- **Company-global, multi-era:** `hall_of_fame`/`veterans`/`memorial` persist
  across era switches; Hall entries keep `retired_era_id`/`retired_side`, so a
  WW1 Legend shows in WW1 uniform/badge and label `WW1 / British Commonwealth`
  even when another era is active. New eras add their own retired legends
  alongside; no wipe.
- **Section → HALL pane (slice 1):**
  - 3D alcove/diorama inside the existing Command Post Section view showing
    **up to 3 featured retired Legends** in era/side uniform + personal look
    using existing committed preview models (static idle/showroom pose,
    `UPDATE_ONCE`, hidden-disabled), with nameplates and keepsake props; if
    more than 3, selection/cycle shows others (no crowd rendering).
  - **Accessible structured list/cards are the source of truth** for every
    Hall/veteran/memorial record (name, nickname, origin, era/side, recruit
    tier label, extractions/hard, scars, deeds, pension, keepsake, `hall-id`,
    retired side/era). No info is 3D-only; keyboard focus/high-contrast
    tokens respected.
  - **Roll of Honour** wall/plaque panel lists fallen names, mission/era,
    "Fell before retirement" mark for Legend-Elect, plus accessible list;
    separated from Hall visually and in data.
  - **Veterans** compact list; **Legacy** shows cosmetic fixtures (oak
    cabinet, regimental silver, trench map table) as static props/labels when
    purchased and Benevolent Fund patron tier certificate/caption.
- **Deferred:** wandering home-base NPCs, bespoke idle/ambient patrol
  animations, per-era Hall diorama props, unique authored faces, custom
  dialogue/VO, separate playable home scene, Legend "Last Hurrah" call-back.

---

## 5. Co-op Section Work (No Classes)

### 5.1 Soft roles & Section Coverage board

- No class field, no caps, no role locks, no composition validation; duplicates
  are allowed and sometimes right (two heavy gunners on two lanes).
- **Soft labels** are derived from the resolved pattern or effective
  capabilities/crew-task qualification using era manifest labels (WW1 examples:
  Line Rifleman, Trench Marksman, Machine Gunner, Scout, Trench Bomber,
  Signaller, Stretcher-Bearer, Trench Raider; multiple labels additive, for
  example `Rifleman / Stretcher-bearer`). Labels never block deploy.
- **Section Coverage board** (advisory only): per era crew task, fastest
  specialist carrier(s) + fast time, generic fallback time/source, and
  non-blocking warnings (e.g., "no qualified reviver — downed casualties
  cannot be recovered"; "no fast wire — generic 9 s"; "no signaller — crank
  telephone 12 s at strongpoint"). Shows each merc's pattern label, kit
  tier, and one-line capability summary; never ranks people by tier or
  scolds duplication. Solo collapses to one card with bracket-1 notes.

### 5.2 Crew tasks (8–9 per era) & generic fallbacks

Nine canonical task templates live in `kit_patterns.json`; each era manifest
declares **8–9** with era labels, qualifying caps/threshold, fast_seconds,
generic_seconds and generic_source. Every required task must have a positive
generic path strictly slower than the specialist path and accessible to a
baseline kit/field store/prop; no required task is specialist-only; optional
tasks may favour a specialist but remain generic-solvable. Revive is never a
required task to finish a mission.

| Template id | Default caps | WW1 task label | WW1 fast / generic | Medieval (9 tasks) | Pike & Shot (8 tasks) |
|---|---|---|---|---|---|
| `hold_lane` | `overwatch`, `shield`, `formation` | Hold a lane / overwatch | 6 s / 14 s (field rifle team) | Hold formation / shield wall 6/14 (brace spear & prop) | Hold pike hedge 6/14 (brace pikes & ground) |
| `assault_point` | `assault`, `melee` | Clear / assault a trench node | 8 s / 14 s (baseline rifle + bayonet) | Storm breach 8/14 (baseline weapon) | Storm the line 8/14 (baseline sword/shot) |
| `pick_target` | `precision`, `overwatch` | Pick the MG / sentry (overwatch) | 5 s / 16 s (field marksman crate: service rifle + binoculars) | Loose volley / cover crossing 6/16 (field bow stand) | Volley / overwatch 5/15 (field extra shot) |
| `breach_obstacle` | `breach` | Cut wire / bomb dugout | 5 s / 14 s (field cutters/charge; wire cut/plant sub-actions) | Sap gate / fire bridge 6/18 (field axe + pitch) | Petard the gate 6/18 (field petard/spade) |
| `scout_route` | `recon`, `stealth` | Recon / mark route (and stop patrol) | 6 s / 16 s (naked eye + crawl) | Scout wall / path 6/18 (local guide/night crawl) | Scout approach 6/18 (local guide light order) |
| `call_support` | `signal` | Call fire / report | 4 s / 14 s (strongpoint crank telephone 12 s at prop) | Sound horn / send runner 4/16 (gate horn/runner) | Signal colours / beat drum 4/15 (field drum & banner) |
| `treat_casualty` | `aid` | Revive / treat casualty | revive 4 s channel (3 s trait) / generic aid-post dressing 18 s | Bind wounds 4/18 (surgeon tent linen) | Treat wounded 5/18 (surgeon tent chest) |
| `break_formation` | `reach` | — (not in WW1) | — | Break pike/spear wall 6/16 (field bill hooks) | — (Pike Guard covers reach) |
| `resupply` | `supply` | Resupply ammunition | 6 s / 12 s (ammo crate) | Bring quivers/water 8/14 (field store) | Bring powder & shot 8/14 (powder cart) |

WW1 crew-task specifics: 8 tasks (no `break_formation`); overwrite/specialist
bindings are capability thresholds on the resolved kit; the `stop_patrol` /
`recon` / `report` mission events display their own era labels while mapping
to `scout_route`/`call_support` credits/deeds; `illuminate` and `smoke` are
era-local item/action tags rather than extra crew-task templates. `carry` /
two-person drag is deferred post-slice (rescue/night-raid missions).

**Contract-only field stores:** each mission places 1–2 field stores (not
persisted, never in company save) with era/side-valid item ids; for example
WW1 Push assembly store (wire cutters, spare demolition charge, smoke) and
strongpoint crank telephone; Stand-to store (first-aid satchel, wire cutters,
signal flares). They are slower/less convenient than personal kit (fixed
prop, must be at the prop, field charge 8 s vs satchel 3 s) so personal kit
stays valuable while no missing role hard-locks a mission. Loader validation
rejects field stores referencing unknown/cross-era/wrong-side items.

### 5.3 Revive capability (amend Support-only invariant)

- Revive is **capability-gated, no class**: any merc whose resolved effective
  `aid` capability is `>= 2` can revive. Sources: medic pattern/kit
  (`aid >= 4`) or the `stretcher_bearer` trait grant (`aid = 2` without a
  medical kit). Any merc can be a medic by pattern/trait; no Support class or
  `class_type == "support"` check.
- **Channel 4.0 s** (3.0 s with `stretcher_bearer` trait = 0.75×), reviver pays
  **25 HP**, target heals **+50 HP** (clamped to max HP), bleed-out **30 s**,
  **no self-revive**; cancel on movement or reviver downed (no hit-interrupt in
  slice); reviver must be in range and alive; host validates capability/timing;
  solo downed still bleeds out.
- **Amend `docs/context/INVARIANTS.md` line 12** from "(Support only)" to
  "Downed mercs bleed out naturally unless revived by another living merc
  carrying effective aid capability (a first-aid satchel/medic kit or the
  Stretcher-Bearer trait); no self-revive." (Design signed off here; wording
  becomes live only when implementation lands in Phase 3.)

### 5.4 Team relief, withdraw & shared stakes

- **Team relief replaces any-player extraction:** the relief/handover point
  completes only when **all living, connected players** are in the relief zone
  (dead are dead; solo is the same hold). No single player can yank the party
  out.
- If a teammate is downed and will not be revived in time, the team may hold
  **Abandon & withdraw** at the relief point for **3 s**; the downed merc is
  **left behind = dead** (permadeath, personal kit/mods lost, Roll of Honour,
  no fee) while survivors complete for their fee. No silent auto-abandon.
- Late join after zero hour rejected; reconnect of an already-started peer
  allowed within the reservation window (frozen merc; host keeps state/credits;
  full snapshot on reconnect; cancel mid-work and restore). Disconnect/voluntary
  leave mid-mission freezes the merc; if relief completes while offline the
  frozen merc is **brought in with the section** (extracted, settled from host
  outcome payload; no disconnect permadeath). Host disconnect/crash ends the
  deployment unresolved (existing rule; no host migration). No drop-in
  replacement/runner.
- Shared optional objective: if completed and a merc extracts alive, that
  merc's company gets the optional bonus (coordinated reward, not credit
  theft). Section Work credits/citations are recorded per person/team in
  journal/dossier; citations are cosmetic records, never combat/stat bonuses.

### 5.5 Section Work credits, feed & debrief

- **Credits** are host-tracked per player for concrete useful work: canonical
  crew-task ids (`hold_lane` per wave lane covered, `assault_point` node
  cleared/captured, `pick_target`/overwatch pin, `breach_obstacle` wire
  cut/dugout/etc., `scout_route` recon/patrol stop, `call_support` report/call
  fire/registered call, `treat_casualty`/`revive`, `break_formation`,
  `resupply`), counted once per distinct task instance with small capped units —
  **no kill score, no damage meter, no XP/levels**. Host-computed only; no
  client credit claims.
- **In-mission:** only notable events appear in the radio/event feed (e.g.,
  "P2 cut the wire — south gap open", "P3 called fire — lane cleared", "P1
  downed — 30 s"); **no live leaderboard/scoreboard**; optional sparse
  contextual pings/focus, not a text wall.
- **Debrief/Results:** per-person outcome/status/wounds/kit returned-lost +
  ledger lines + one-line Section Work credits in era labels + any citations;
  team-level citations recorded in journal (`no_one_left_behind`,
  `wire_and_wire`, `held_the_line`, `registered_call`, `brought_them_in`;
  labels/copy from era data). No ranking/comparison between players.

### 5.6 Ping/communication & HUD markers (scope)

- Ping wheel (hold ping key): 6 generic callouts `Enemy`, `Look`, `Move`, `On
  me`, `Need help`, `Cover me`; contextual top slot replaces with local task
  verb (`Cut wire`, `Charge dugout`, `Call fire`, `Revive P2`, `Phone`) using
  era label. Host-relayed, rate-limited ~0.5 s per player, world marker +
  audio blip + short feed line, persistent for Need help/On me until reached.
- Host/Section focus marker (host only): `Attack` / `Defend` / `Regroup`,
  persistent outline/compass marker, does not replace objectives.
- Teammate strip gains tiny kit/soft-role glyphs (era glyph map) before name +
  HP/downed timer; downed players see bleed countdown and prompt; relief UI
  shows `WAITING FOR SECTION (n/m at relief)` / `Hold E 3 s — Abandon P1 &
  withdraw`; solo sees normal hold prompt. No passive cohesion auras.

### 5.7 Player-count scaling 1–7 (exact bracket table)

Scale by **lobby player count at start** (not active contributors — anti-leech:
an idle body raises pressure, earns zero credits, slows the team). Only four
levers scale: enemy counts (`wave_mult`, `defender_mult`), active lanes,
frontage, extra parallel sites. **Never scale enemy HP, accuracy, damage, or
telegraph timing**; no bullet sponges. Mission length target stays ~10–15 min
at every count. Values live in mission/era data (`player_scaling` keys 1..7);
validator requires all seven, monotonic sanity (waves/lanes non-decreasing),
and solo generic-viability.

| Players | `wave_mult` | Active lanes | `lane_power_mult` | `defender_mult` | Frontage | Extra parallel sites | Notes |
|---:|---:|---:|---:|---:|---:|---:|---|
| 1 | 0.40 | 1 | 1.70 | 0.70 | 1 | 0 | Solo prepared single frontage; 1 worker/node; waits out MG or risks rush |
| 2 | 0.55 | 2 | 1.20 | 0.85 | 2 | 0 | Two lanes/approaches; split cut+cover or patrol+hold |
| 3 | 0.65 | 2 | 1.00 | 0.95 | 2 | 0 | Overwatch + crosser + cutter simultaneously comfortable |
| 4 | 1.00 | 3 | 1.00 | 1.00 | 2 | 0 | Baseline authored mission (Push waves 4/6/4; Stand-to 6/8/12; 3 lanes) |
| 5 | 1.15 | 3 | 1.00 | 1.10 | 2 | 1 | +1 extra site/lane duty (second dugout chamber/flank watch) |
| 6 | 1.30 | 4 | 1.00 | 1.15 | 2 | 1 | 4th lane (second sap) |
| 7 | 1.45 | 4 | 1.00 | 1.20 | 2 | 2 | 4th lane + 2 extra sites; two fireteams under host focus |

Generic fallbacks keep solo viable: e.g., cut wire 9 s knife or shell-cut
backstop; dugout field charge 8 s; report/call strongpoint crank 12 s; recon
naked eye 20 s; stop patrol 25 s; solo waits out MG on barrage timing rather
than requiring paired overwatch. No AI section mates in slice; no matchmaking
or accounts (LAN/direct host stays; existing LAN session routes through the
legacy mission scene until WW1 co-op replication + protocol v4 lands).

### 5.8 Host-authoritative session protocol v4 needs

(Separate version axis from save schema v4.) Bump ENet session protocol
**v3 → v4**. Requirements for Phase 4 implementation:

- **Lobby/contract-start payload:** `era_id`, `mission_id`, `player_side`,
  `contract_id`, risk/fee/optional metadata, `player_count`/scaling bracket.
- **Registration snapshot per peer (host validates against catalogs):**
  `{merc_uuid, era_id, recipe:{pattern_id, tier, mods[]}, traits[],
  wounded, look, origin snapshot/display fields}`; host rejects unknown/cross-
  era/wrong-side/unsupported pattern (unless declared fallback)/unpaired
  trait/mod, max-3-trait/2-mod violations, or forbidden concrete item claims.
  Host re-resolves kit and derives all capabilities/modifiers/revive itself;
  client capability claims are ignored.
- **Authoritative `section_state` in snapshots (compact, host → clients):**
  `player_count`, `scaling_bracket`, phase/clock (existing sector state),
  crew-task states (id/target, progress 0..1, worker peer), lane states/breach
  pressure, field-store contents/taken flags, active call-fire/registered flag,
  downed/bleed timestamps, reviving peer/target/progress, relief gate/living
  count, abandon/withdraw status; host-memory credits may stay host-only until
  Result payload (snapshot carries compact last-known if needed).
- **Reliable host events:** `work_completed` (target, task, credit peer),
  `wire_gap_open`, `dugout_planted`, `report_done`, `call_fire_lane`,
  `lane_breach/wave_summary`, `downed`, `revive_started/completed`, `died`,
  `left_behind`, `ping`, `focus_marker`, `field_store_taken`, `relief_state`,
  `withdraw_confirm`, `credit` (notable feed only).
- **Client request RPCs (host validates alive, not downed, range, capability/
  kit, phase, field-store state, cooldown):** `request_begin_work`,
  `request_cancel_work`, `request_field_store`, `request_call_fire`,
  `request_revive`, `request_ping`, `request_focus` (host only),
  `request_withdraw_confirm`, `request_relief`/`request_abandon_down`.
  Revive validation moves from `can_revive_class` to host effective-`aid`
  check plus 4 s/3 s channel timing (cancel on move/downed).
- **Per-peer Result/outcome payload:** `{peer_id, merc_uuid, outcome
  extracted|killed|left_behind, objectives_complete, optional_complete,
  downed, deeds[], work_credits, citations, relief_outcome, hard}` emitted
  once/idempotent per local company; each client applies to own merc/ledger/
  deeds/hall/draft locally. Reconnect/reservation handled as §5.4. Late join
  after start rejected. Existing host-disconnect end rule stays. Test with
  round-trip/negative spoof tests and headless ENet smokes at 1/2/4/7 players
  for both missions and both sides.

---

## 6. UX / UI Contract

### 6.1 Three-tab shell (replaces current 6 tabs)

Top-level tabs: **`DEPLOY`**, **`SECTION`**, **`LAN`**, plus utilities
Settings / Profile / Field Manual. Header chip: `LEDGER £n · SECTION x/3`
(no LV/XP bar, no rarity/class chips). All copy/tokens/glyphs/labels come from
`EraRegistry`/`EraThemeTokens`/era kit manifest; shared screens never hardcode
WW1 words/ids.

**`DEPLOY` (one board, replaces old Deploy + Orders + Kit tabs and the 3-step
lock-in chain):**
- Left: operations map + 2–3 order cards (mission, side, era/date/place,
  risk Standard/Hard + one-line `intel`, fee `£120/£180`, optional `+£30`,
  weather/time) — click selects and shows order brief; no `???` chips.
- Right top **Muster:** 3 roster cards (portrait, name/nickname, origin,
  recruit tier label, `LEGEND-ELECT` badge if eligible, traits with plain
  effects, `FIT`/`WOUNDED 70 HP`, record count, soft labels derived from
  selected order's era/side) — pick who deploys; no retire button here.
- Right bottom **read-only Kit preview:** resolved era/side concrete item list
  for the selected merc + order, pattern label + kit tier pips, capability/
  verb chips in era language, bonded mods, derived soft roles; note "Signature
  kit renders per order side/era"; `LIMITED`/`LOST IF KILLED` risk note as
  applicable. **No equip/unequip/clear buttons, no Armory, no shop.**
- Big `DEPLOY`: enabled when order + merc selected; locks merc + resolved kit
  snapshot and starts mission via `GameState.start_mission` -> Loading; deploy
  never blocked by funds; single reminder on loss. No checklist panel.

**`SECTION` (replaces old Section/Mercenaries + Recruit tabs; inner panes or
sub-tabs `ROSTER` / `HIRING` / `HALL`):**
- `ROSTER`: 3 roster bays + dossier drawer: full details (name/nickname,
  origin/background, look, recruit tier + kit tier, traits positives then
  flaws with plain effect text, bonded mods max 2, `FIT`/`WOUNDED` + `TREAT
  £15`, record, scars, deeds, Legend eligibility checklist + tier badge,
  read-only kit preview for selected order side/era with side toggle, soft
  labels, actions `RETIRE`/`RETIRE AS LEGEND` disabled with reason if not
  eligible/deployed, opens confirmation modal). Company summary: `LEDGER £n ·
  SECTION x/3 · contracts`; ledger entries/history; journal/citations.
- `HIRING` (Draft/Hiring board): free intake 3 Volunteer cards (`SIGN —
  FREE`), notice panel with tier table (costs £40/£80/£140, candidate counts,
  positive/flaw rules, starting-mod chance, kit-tier odds, guaranteed pattern
  picker from era supported patterns), `POST NOTICE` once per cycle (disabled
  with reason on full roster/insufficient funds/used), generates 2 persisted
  candidates with all details visible; no refresh button; emergency refill
  indicator when roster empty. Free candidate cards show portrait, name +
  period nickname, origin + one-line background, recruit tier, traits with
  plain effects, pattern label + kit tier pips, read-only concrete kit preview
  for active default side/era (side toggle), starting mod chip if any, `FIT`.
- `HALL`: Hall of Fame 3D alcove (up to 3 featured retired Legends, era/side
  uniform + look + keepsake, static `UPDATE_ONCE`) + accessible structured
  plaque/list cards; Roll of Honour wall/list (fallen, "Fell before
  retirement"); Veterans roll; Legacy fixtures + Benevolent Fund certificate;
  all text-first accessible; no 3D-only info.

**`LAN`:** existing lobby panel; mercenary card becomes portrait + name +
pattern/soft labels + condition + cosmetic peer titles; host sees Section
Coverage strip across lobby snapshots; no shared ledger/economy display.

**Other screens:** Boot operative summary = name + origin + traits/condition,
no LV. Results/debrief = per-person cards (outcome, status, wound/scar, kit
returned/lost, ledger lines, Section Work credits/citations, deeds earned,
Legend-Elect notification), team outcome/citations, optional box, next step
`RETURN TO COMMAND` (`DRAFT REPLACEMENT`/`TREAT` prompts); no XP/level/spec
panels. Profile/diagnostics show dossier summaries/ledger/draft/Hall/Roll;
remove player XP/level. Onboarding/Field Manual reworded to shift changes
("People have traits", "Kit makes the job", "Extraction pays", "Wounded
carries over", "Dead stay dead, kit is lost", "Section Work"), keeping ~8–9
concise steps.

**Retirement modal:** side-by-side `RETIRE AS LEGEND` / `RETIRE (VETERAN)`
with exact pension, Hall vs Veterans consequence, keepsake preview,
irreversibility; hold-to-confirm; `KEEP SERVING` cancel; blocked deployed.
Legend action only visible/enabled for Legend-Elect; modal also highlights
death risk ("keep serving → Roll of Honour, not Hall").

### 6.2 Current 6-tab screens/tests mapping & removals

Current internal tabs in `game/src/ui/hub.gd` (post-redesign active shell): visible `deploy` (DEPLOY), `section` (MERCENARIES), `lan` (LAN); internal ids kept stable for flow/routing. The table below records the original pre-Phase-2 6-tab removal mapping; visible labels now use MERCENARIES and company terms while co-op Section Work/Coverage stay.
`mercenaries` (SECTION), `recruit` (RECRUIT), `contracts` (ORDERS), `armory`
(KIT), `multiplayer` (LAN), plus 3-step `deploy -> contracts -> armory` lock-in
flow.

| Current tab/feature | New home |
|---|---|
| `deploy` (merc selection, lock-in) | `DEPLOY` -> Muster + order select + single Deploy |
| `contracts` (ORDERS board/map) | `DEPLOY` -> Orders board/cards (no `???`) |
| `armory` (KIT equip/unequip/clear, stat rows) | Removed; read-only kit preview inside `DEPLOY` kit drawer and `MERCENARIES` dossier (era/side tokens + manifest) |
| `mercenaries` (old Roster/detail) | `MERCENARIES` -> `ROSTER` (Muster Roll compact busts + expanded dossier, treat, retire, Legend checklist, ledger modal) |
| `recruit` (3 bays, refresh, stat meters, rarity/class) | `MERCENARIES` -> `HIRING` (free draft / paid notice mode toggle; no refresh, no stat bars) |
| `multiplayer` (LAN lobby) | `LAN` (same lobby flow; updated cards/coverage, protocol v4 later) |
| (new) Hall/Veterans/Roll/ledger | `MERCENARIES` -> `HALL` (single-view tabs Hall of Fame/Roll of Honour/Veterans/Legacy) + ledger/journal modal |
| HUD player/class/role chips, XP/level header, `MercenaryData` class/rarity | Removed/replaced by dossier, pattern labels, kit tier, condition; `role` derived soft labels only. |

Existing tests/data to rewrite or delete (full list in §8.4): progression/
XP/spec/rarity/capacity/class/Armory/equip/refresh assertions, 6-tab and
3-step lock-in tests, `rewards_progression_cases.json`; keep text-density,
keyboard/focus, reduced-motion, high-contrast, static preview and layout tests
adapted to the new screens.

### 6.3 Era/time UX, theming & accessibility/text budgets

- **Era/time UX:** order cards/map header show resolved era badge/date/place
  (`EraRegistry` metadata); era selector/filter compact/hidden with one era,
  explicit when multiple eras exist; side chips/badges from era profile; side
  toggle previews kit/uniform per selected order side; `active_era_id` in save
  v4 selects active theme/candidate era; changing era never wipes company/Hall.
- **Theme tokens:** palette/fonts/glyphs/backdrop/emblem/audio bed from
  `EraThemeTokens`/profile; pattern/tier/crew-task/credit/citation labels and
  glyphs from era kit/section manifest; shared UI uses generic structural
  labels ("Company", "Section", "Draft", "Hall", "Legend", "Ledger") and
  token lookups; synthetic `test_1918_front` fixture + synthetic kit manifest
  must render without WW1 hardcodes.
- **Accessibility/text density:** maintain existing budgets (visible text
  caps/sparse atmospheric copy; no text walls); keyboard focus order and
  focus-visible; high-contrast and reduced-motion tokens; no 3D-only info
  (structured lists every Hall/veteran/memorial record); optional subtitles
  for radio/feed lines; static previews `UPDATE_ONCE` and disabled on hidden
  tabs; no per-frame idle UI processing; role/rare chips removed to reduce
  clutter; dossier shows positives then flaws with plain effect sentences, long
  deed history collapsible behind "View dossier".

---

## 7. Data, Architecture & Clean Playtest Slice Contracts

### 7.1 Data files & schemas

| File | Schema | Contents / rules |
|---|---|---|
| `game/data/kit_patterns.json` (new, shared) | `janus-kit-patterns-v1` | 14 capabilities (label/kind), 6 mod families (modifiers/summary), 10 universal patterns (label/summary/core_caps/core_any/default_mods), 9 canonical crew-task templates (purpose/default caps). No era ids/items/copy. |
| `game/data/company_traits.json` (new, shared) | `janus-company-traits-v1` | 9 positive + 7 flaw traits (`kind`, `mild` for flaws, label, plain-text summary, `capability_modifiers` int percents, `capability_grants`), max 3 traits / 2 mods constants or in company_rules; no action-keyed keys. |
| `game/data/deeds.json` (new, shared) | `janus-deeds-v1` | 13 shared deed entries (`id`, `label`, `description`, `notable`, `solo`, `coop_only`); era packs bind objective/Section Work events to ids or declare era-local deeds. |
| `game/data/company_rules.json` (new, shared) | `janus-company-rules-v1` | Tier definitions/odds/mod chances, trait roll pools/rules, ledger constants (start £120, fees, optional, treatment, gratuity), notice costs, kit tier weights, trait caps/clamp, deed eligibility thresholds, pension formulas/caps, legacy fixtures, Benevolent Fund tiers/patron thresholds, keepsake list, hard modifier/settlement copy keys; no real-money/real-time fields. |
| `game/data/ww1/kit_ww1.json` (new, WW1 pack) | `janus-era-kit-v1` | 8 WW1 patterns × sides × 3 tiers bindings to era/side-legal items, 0–6 capability ratings, upgrade items, 6 mod bindings/labels, 8 WW1 crew tasks, tier/visual identity labels, `black_powder: "issue"`. Current flat layout path under `game/data/ww1/`; profile references it. |
| `game/data/ww1/identity_ww1.json` (updated) | `janus-identity-v1` | Single WW1 identity source: names, **period nicknames** (replace modern callsigns), origins/backgrounds, look pools (`skin_tones`, `ages`, `builds`, `facial_hair`), side `visual_identity` (uniform/headgear/palette/insignia/tier trim). Remove `class_gear_variants`, `class_model_variants`, `class_role_titles`, `class_accents`, origin→uniform coupling; generic identity helpers read catalog. |
| `game/data/ww1/roles_ww1.json` (retired/replaced) | — | Remove role blocks/`class_type`/`capacity`/`primary_by_side`/`role_classes`/`class_sides_primary`/`kit`/`kit_by_side`; keep `weapon_actions` timing authority in era weapon/action data (may live beside weapons or in kit/era rules data). |
| `game/data/weapons.json` | existing | Keep all 10 WW1 weapon stats/actions unchanged; role arrays/role coupling removed; `kit_ww1.json` items reference weapon ids (no duplicate stats); scoped variants optional later. |
| `game/data/missions.json` / `game/data/ww1/missions_ww1.json` / `sector_ancre_juniper.json` (additive) | existing + sections | Add contract `base_fee`/`optional_bonus`/`optional_label`/`risk`/`intel`/`hard_modifiers` (no hidden flags/level multiplier); era mission rules add `player_scaling` keys 1–7, `crew_tasks` (8 WW1 tasks with fast/generic/generic_source), `lanes` + weights/anchors, `field_stores`, `support_calls`, `withdraw` (team relief + abandon-downed 3 s), deed event bindings; sector adds lanes/work anchors/field-store/prop anchors + side symmetry validation. |
| `game/data/era_profiles.json` | existing `janus-era-profiles-v1` | Add `content.catalogs.kit` (and shared `kit_patterns`/`company_traits`/`deeds`/`company_rules` paths or loader defaults) + preload content entries; save metadata v4 (`expected_schema: 4`, `active_era_field: "active_era_id"`, `hard_reset_below_schema: 4`, company_global_fields/era_scoped_fields as §1.2); copy tokens for new Section/Hall/Legend/draft strings if era-specific. Synthetic fixture gets synthetic kit manifest too (test data only). |

### 7.2 Pure Python modules & GDScript mirrors

All Python rules are stdlib-only, deterministic, engine-independent, seeded via
injected portable RNG/seed derivation (SplitMix64 + FNV-1a), catalogs passed as
plain dicts from `content`. Mirror each in GDScript with shared golden parity
fixtures; never rely on `random.Random` vs Godot `RandomNumberGenerator`
equality.

| Module | Responsibilities / key APIs |
|---|---|
| `game/src/core/mercenary.py` (replaces person parts of `roster.py`) | `Mercenary`/`Person`, `Origin`, `Look`, `KitRecipe`, `DeedEntry`, `Scar`, `Record`, strict v4 `to_dict/from_dict` (reject legacy fields/unknown item ids/slots), `wounded_max_health` (100/70), `display_name`, record update helpers. |
| `game/src/core/company.py` | `Company` (`seed`, `ledger`, `cycle`, `contracts_settled`, `fees_earned`, `pension_total_paid`, `roster`, `intake`, `notice`, `hall_of_fame`, `veterans`, `memorial`, `legacy`, `journal`, `discovery`, `settings`, `onboarding`, `max_roster=3`), `found_company`, `find_merc`, `settle_contract(company, contract, merc_uuid, outcome, deeds_events, catalog)` (fee/optional/wound/scar/wear/mod offer/ledger/memorial), `treat_wound` (clamped), `retire_merc`, `donate_to_fund`, `buy_legacy_fixture`, `patron_tier`, `advance_cycle`, `ensure_free_floor`, ledger append helpers. `core/settlement` may remain a split of this module; no XP/level/spec functions. |
| `game/src/core/kit_patterns.py` (new; spike called `kit.py`) | `validate_patterns`, `validate_trait_catalog`, `validate_era_kit_manifest`, `validate_recipe`, `resolve_kit(recipe, trait_ids, manifest, era_id, side)`, `resolve_candidate_preview`, `apply_trait_modifiers` (clamp 75–125), `derive_active_trait_domains`, `derive_soft_labels`, `coverage_board`, `tier_power_delta`. |
| `game/src/core/recruitment.py` (new) | `SplitMix64`, FNV-1a seed derivation helpers (`seed_for`), `TierDef`, `generate_candidate(company, tier, era_id, pattern_choice, manifest, identity, catalogs, index)`, `roll_intake(company, ...)`, `post_notice(company, tier, pattern_choice, ...)` (cost/once/cycle/slot checks), `hire_candidate(company, source, index)`, `advance_cycle`, `ensure_free_floor`, trait generation (no duplicate/overlap domains, tier pools). |
| `game/src/core/deeds.py` (new) | `DeedDef`, `derive_deeds(outcome_events, mission_bindings, solo/coop count)`, `legend_tier(merc)`, `is_legend_eligible(merc)`, `veteran_pension(merc)`, `legend_pension(merc)`, `legend_checklist(merc)`, deterministic `keepsake_for(merc)`; 13 deeds. |
| `game/src/core/section_work.py` (new; spike called `section.py`) | `derive_roles(capabilities)`, `section_coverage(players)`, `resolve_scaling(mission_scaling, player_count)`, `work_seconds(caps, task)`, `pin_strength(crew_caps)`, `lane_coverage/breach`, `revive_capability(resolved)`, `revive_channel_s(resolved)` (4.0/3.0), `credits_aggregate(events)`, `citations_for(...)`, `relief_gate`/`can_abandon_down`, field-store validation helpers. |
| `game/src/core/identity.py` (simplified) | Generic catalog-driven name/nickname/origin/look selection + deterministic fallback from uuid; remove hardcoded WW1 tables/callsigns/origin→uniform logic. |
| `game/src/core/combat.py` | Replace `Support only` revive check with resolved-kit/effective-aid capability helper; keep 25 HP cost / +50 heal / 30 s bleed / no self-revive; add 4 s/3 s channel timing constants/state helpers. |
| `game/src/core/contracts.py` | Remove player_level/reward_multiplier_for_level/hidden flags; add base_fee/optional_bonus/optional_label/risk/hard_modifiers/intel; 2–3 distinct seeded options; side/era/mission binding unchanged; no free infinite reroll. |
| `game/src/core/progression.py` | Delete XP/levels/specializations/player progression; rewards move to `company.settle_contract`. |
| GDScript mirrors | `game/src/rules/mercenary_data.gd` (new person/kit recipe fields, remove legacy fields), `company_rules.gd` (company/ledger/settlement/retirement/hall parity), `kit_rules.gd`, `recruitment_rules.gd`, `deeds_rules.gd`, `section_work_rules.gd` (or consolidated helpers), `game/src/app/game_state.gd` (company state, deployed merc snapshot, no full-heal/roster-wide credit, draft/notice/ledger, settlement/retirement, diagnostics), `game/src/app/save_service.gd`, `game/src/content` loaders + `ww1_validation.py` + `validate_content.py` (catalog validation & clamps), `game/src/rules/era_registry.gd`/`era_profiles.py` (kit/traits/deeds/rules catalog accessors, loading plan includes kit manifest), `game/src/rules/contract_data.gd`/`contract_rules.gd` (fees/risk/optional), `game/src/rules/combat_rules.gd` (capability revive), `game/src/net/session_net.gd` + `net/transport.py` (protocol v4). Shared parity fixtures under `game/tests/parity/` (e.g., `company_v4_cases.json`, `recruitment_legends_cases.json`, `era_kit_cases.json`, `section_work_cases.json`) replayed by Python and GDScript. |
| Save | `game/src/platform_services/save.py`, `game/src/app/save_service.gd`: schema v4 `janus-company-v1` validate/serialize; hard reset below v4 (clear saves/backups/journal to fresh v4); v4 backups/atomic writes/recovery; diagnostics updated; no v3 migration code. |
| UI | `game/src/ui/hub.gd` (simplified 3-tab visible DEPLOY/MERCENARIES/LAN shell with `MercenaryShowroom3D` 3D showrooms + progressive disclosure), `mercenary_showroom.gd` (active high-res showroom), `results.gd` (person-first showroom/Section Work/ledger/deeds), `boot.gd`, `lobby_panel.gd`, `profile.gd`, `settings.gd`, `story_copy.gd`, `contextual_help.gd`, `onboarding_overlay.gd`, `world_backdrop_capture.gd` (deferred ready-safe capture), `ww1_character_library.gd`, `era_theme_tokens.gd`; legacy `mercenary_model_preview.gd`/`mercenary_portrait.gd`/`platform_bay.gd` remain in-tree unused by active screens; read era labels/tokens/catalogs; remove Armory/equip/XP/rarity/class/spec/stat-meter widgets. |

**Layering:** `core` imports only stdlib + `core`; `content`/`platform_services`
stdlib only; `net` stdlib + `core`; `app` composes. Deterministic tests use
seeded inputs/fake time; no sleeps/network; `tmp_path` for save tests.

### 7.3 Existing code/data/tests to delete, replace or simplify

- **Delete/replace:** `core/roster.py` rarity/capacity/class/equipment parts
  (`RecruitProbability`, `CLASS_CAPACITY`, `ROLE_TO_CLASS`, `ClassCapacity`);
  `core/progression.py` and `rules/progression_rules.gd` XP/spec/player level
  + `game/tests/parity/rewards_progression_cases.json`; `roles_ww1.json` role/
  class/kit blocks/capacity/class maps (keep weapon action timings); save v3
  shape/fields/`era_pref`; `MercenaryData` class/rarity/level/xp/spec/equipment
  fields; `GameState` player XP/level/recruit candidates/equip/full-heal/
  roster-wide credit; hidden contract flags/player-level multiplier;
  `combat_rules.can_revive_class`/`check_revive_capability` Support-only check;
  `mission.gd` class-derived weapon lookup (legacy scene cleanup when
  replaced); UI tabs `recruit`, `contracts`, `armory` + equip/unequip/clear +
  refresh + weapon stat meters + rarity/class/LV/XP/spec panels; copy
  `OPERATIVE`, `LV`, `XP`, `RARITY`, `SPECS`, `CLASS`, `SIGNING FEE NONE`,
  `MAKE ACTIVE`, `LOCK MERC ON DEPLOY`, `LOCK CONTRACT ON CONTRACTS`, modern
  callsigns (`Nitro`/`Reaper`/...).
- **Simplify:** `identity.py`/`identity_rules.gd` → single catalog-driven
  generator + era identity pack; `contracts.py`/`contract_rules.gd` →
  fee/optional/risk/intel; `results.gd` → person-first + ledger + Section Work
  + deeds; `hub.gd` → 3-tab shell + read-only preview; diagnostics →
  company/dossier/ledger/Hall summaries; `save_service` → v4 company schema
  hard reset.
- **Tests:** delete/rewrite `test_roster_recruitment.py` rarity/capacity parts,
  `test_progression_xp.py`, `test_mission_rewards.py`, `test_roster_identity.py`,
  `test_contracts_missions.py` hidden/level parts, `test_paper_loop.py`,
  `test_mercenary_persistence.py`, `test_save_service.py` v3 expectations;
  GDScript `progression_rules_test.gd`, `roster_rules_test.gd`,
  `mercenary_identity_test.gd`, `mercenary_ui_test.gd`,
  `ui_screens_revamp_test.gd`, `ui_polish_test.gd`, `game_state_test.gd`,
  `game_state_mission_test.gd`, `content_service_test.gd`,
  `ww1_ui_theme_test.gd`, `save_service_test.gd`,
  `mission_revive_parity_test.gd` class/rarity/LV/spec/6-tab/lock-in/Armory/
  Refresh assertions; update `loading_screen_test.gd`, `onboarding_help_test.gd`,
  `profile_diagnostics_test.gd`, `mercenary_visuals_test.gd`,
  `mercenary_model_preview_test.gd`. Add new Python/GDScript rules/parity/
  validator/save-v4/UI/section-work/co-op tests + synthetic second-era kit
  manifest test; keep `dev.py verify/test/coverage/godot-test` green and branch
  coverage ≥95% `game/src`.
- **Docs to update when implementation lands:** `INVARIANTS.md` lines 10, 12,
  27, 43 (permadeath w/o XP/equipment loss wording, revive capability, contract
  reveal, equipment cap → kit-slot/era validation), `STATE_OWNERSHIP.md`,
  `CURRENT_STATE.md`, `CHANGE_MAP.md`, `AGENTS.md` carryover wording,
  `CORE_ROSTER.md`/`CORE_PROGRESSION.md` (superseded by this doc),
  `CORE_CONTRACTS.md`, `CORE_MISSIONS.md`, `CORE_NET.md`, `SAVE_SYSTEM.md`,
  `MULTI_ERA_ARCHITECTURE.md`, `MULTI_ERA_DROP_IN_GUIDE.md`,
  `WW1_VERTICAL_SLICE.md`, `NEXT_ERA_CARRYOVER.md`, `UI_HUB.md`,
  `UI_ARMORY.md`, `story_copy.gd`/onboarding copy.

### 7.4 Interaction with trench runtime, mission flow & multi-era

- **Trench runtime / mission flow:** `mission_flow` passes the resolved
  contract descriptor + mission/loading plan + `player_count`/scaling bracket;
  `GameState`/predeploy builds a resolved deploy snapshot per deployed merc
  (`resolve_kit` over recipe+traits+contract era/side -> concrete items,
  capabilities, modifiers, revive, soft labels). `trench_mission` derives the
  primary weapon/attachments/viewmodel from the resolved primary item id (not
  `class_type`), applies trait/mod capability modifiers through era rules
  hooks, enforces 4 s/3 s revive channel + 25 HP/50 heal/30 s bleed/no
  self-revive, team relief/abandon-down, crew tasks/field stores, 1–7 scaling,
  hard contract modifiers, and emits Section Work events/credits/deeds in the
  normalized `MissionResult` (extend `janus-mission-result-v1` additively with
  `team` block and `players` per-peer block; keep outcome/casualties/rewards/
  stats schema compatible). `MissionFlowRules.apply_result` settles the
  deployed merc through the pure company settlement rules and hands
  person-first Results data to the shared Results screen. Current solo flow
  continues to work through the same `mission_flow`; no era/mission ids
  hardcoded.
- **Legacy LAN:** current ENet LAN still routes to the legacy mission scene
  until WW1 co-op replication + protocol v4 land (Phase 4); do not describe
  WW1 co-op as implemented before then. Legacy `legacy_ww2_*`/`mission.tscn`
  cleanup follows Phase 5 after WW1 co-op replaces them.
- **Multi-era drop-in checklist updates:** add a **Kit Manifest** step to
  `MULTI_ERA_DROP_IN_GUIDE.md`: (1) add profile `content.catalogs.kit` +
  preload; (2) ship `kit_<era>.json` with `supported_patterns` (subset +
  explicit era extensions), all bindings per side × 3 tiers, items with
  `era_id`/sides/capability ratings, all 6 mod bindings, 8–9 crew tasks with
  valid generic fallbacks/sources, visual identity per side, balance policy,
  `black_powder`; (3) validate core contracts, tier caps, cross-era/wrong-side
  rejection, no player firearms when policy forbids, every trait/mod family
  hooks ≥1 domain in `trait_domains`, every required task generic-solvable,
  synthetic second-era kit test in Python+GDScript; (4) shared UI uses era
  labels/tokens only; (5) real era needs runtime scenes/assets/provenance/gates
  — a manifest alone is data-only and is never registered as a fake production
  era. Update `MULTI_ERA_ARCHITECTURE.md` §2.2/§8 to the signed v4 company
  schema, no migration, personal recipe resolution, and 3-tab shell/soft labels.

---

## 8. Signed-Off Decisions, Deferred Items, Risks & Acceptance Criteria

### 8.1 Signed-off decisions table (canonical defaults; tunables in data)

| # | Decision | Signed-off value |
|---|---|---|
| D1 | Reject legacy progression/classes/rarity/stash/shop | All rejected; no XP/levels/skill trees/class locks/capacities/rarity labels/shared stash/gear shop/paid money/debt. |
| D2 | Person + roster | Named person record §1.1; roster cap **3** (1 deployed + 2 bench) per player; only deployed credited/dies; permadeath + Roll of Honour + personal kit/mods loss. |
| D3 | Save | Fresh **v4 `janus-company-v1`**, hard reset below v4, **no v3→v4 migration**; company-global vs `eras.<id>` buckets; future eras never wipe company; local saves/backups/atomic. |
| D4 | Wounds | Fit 100 / Wounded 70 max HP; downed+extracted sets wounded + scar; clean extraction clears; `£15` clamped treatment; no full-heal on deploy. |
| D5 | Traits | Capability-domain catalog 9 positives / 7 flaws (4 mild, 3 rough); max **3 traits** total; tier budgets Founder 1P+1F, Volunteer 1P+1–2F (65/35), Contractor 1P+1F, Specialist 2P+1F, Renowned 2P+1 mild F; disjoint candidate trait domains; combined per-domain modifier factor clamp **0.75–1.25**; no dead traits. |
| D6 | Kit grammar | 10 universal patterns, **8 WW1** (`line`, `marksman`, `heavy`, `skirmisher`, `sapper`, `signaller`, `medic`, `duelist`; no mounted); 14 capabilities; 6 mod families; 3 kit tiers Issue/Veteran/Signature; Signature ≤ **+20% total capability sum** and ≤ **+1/domain** vs Issue; no new verbs/exclusives; 3–7 items; recipe stores no concrete item ids/slots; zero cross-era/wrong-side resolution; explicit era fallbacks only; black-powder policy (`medieval: siege_only`, `pike-shot/ww1/modern: issue`). |
| D7 | Recruitment | Founder/Volunteer free, Contractor £40, Specialist £80, Renowned £140; free intake 3 Volunteers/cycle; paid notice **once/cycle, 2 candidates** + guaranteed pattern choice; no rerolls/hidden rarity; all traits/kit visible; free floor emergency refill 3 at £0 when roster empty; starting mod chance 0/0/10/35/100%; kit tier odds free **60/32/8** vs notice **20/50/30**; Founder `line`/`issue`; signing free; roster cap blocks signing. |
| D8 | Economy | Ledger start **£120**; standard fee **£120**, hard **£180** (real modifiers), optional **+£30** paid on objectives complete + extracted; gratuity **£15** clamped; treatment **£15** clamped; no debt; legacy fixtures **£40/£60/£80** cosmetic; Benevolent Fund **£25** increments (patron tiers 25/50/100/250); no gear/weapon shop; no paid revive/reroll. Hard contracts and fees shown upfront; remove hidden flags/level multiplier. |
| D9 | Deeds/Legend/Hall | 13 shared deeds with notable/solo/co-op tags; tiers VETERAN/REMARKABLE/LEGEND-ELECT (**≥3 extractions + ≥3 distinct deeds incl. ≥1 notable**); keep serving vs retire Veteran anytime (pension `0` if 0 extractions else `min(£40, 10×(extr−1)+10×hard_extr)`) vs retire as Legend only Legend-Elect (`min(£150, 40+15×extr+10×hard_extr+5×distinct_deeds)`), blocked deployed, confirm modal; death → Roll of Honour not Hall; Hall company-global multi-era with `retired_era_id`/`retired_side`, Section→HALL 3D alcove (≤3 featured using existing previews) + accessible list, no Hall stacking perks; wandering NPCs deferred. |
| D10 | Section Work | No classes/caps/locks; soft labels from pattern/capability; advisory coverage board; 9 canonical crew tasks (8–9 per era) with specialist fast binding + slower generic fallback + contract-only era/side field stores; revive effective `aid>=2` (satchel/medic kit or Stretcher-Bearer), **4 s channel / 3 s trait**, 25 HP cost, +50 heal, 30 s bleed, no self-revive; amend Support-only invariant; team relief all living + **3 s abandon-downed** (permadeath); credits/debrief + notable feed only (no live scoreboard/XP); citations cosmetic; no AI mates/matchmaking; late join rejected, reconnect reserved, disconnect frozen/brought in at relief; 1–7 exact scaling counts/lanes/frontage/sites only, never HP/aim; fixed by lobby count. |
| D11 | UX | 3-tab shell `DEPLOY` / `SECTION` / `LAN` + utilities; Deploy merges orders+muster+read-only kit; Section panes roster/dossier/Hiring(Draft)/Hall/Veterans/Roll/ledger; no lock-in chain/Armory/equip/refresh/stat bars; retirement modal; Results person-first + Section Work + ledger; era tokens/labels from profile/manifest; accessibility/text budgets retained. |
| D12 | Networking | Host-authoritative **session protocol v4** (separate from save v4): validated per-peer merc snapshots, authoritative `section_state`/events/RPC validation, per-peer outcome+deeds+credits payload, each local company settles own merc, reconnect/reservation, late join rejected; headless ENet smokes 1/2/4/7 both missions/sides. |
| D13 | Ownership/parallelism | Pure rules/data/save v4 (Stream A company/recruitment/deeds + Stream B kit/Section Work) can land before UI/runtime; UI, runtime integration, ENet protocol, tuning follow in roadmap phases; keep phase 0 playtest fixes isolated. |

### 8.2 Deferred / later items (not slice blockers)

- Non-WW1 **production** era packs (medieval/pike-shot/modern art, characters,
  weapons, audio, runtime rules modules, provenance, gates) — design examples
  only; synthetic fixture kits only in tests. No fake placeholder eras.
- Wandering home-base NPCs, bespoke idle/patrol animations, per-era Hall
  diorama props, 3D keepsake meshes, unique authored faces/dialogue/VO,
  separate playable home scene.
- Legend "Last Hurrah" call-back; heirlooms/inheritance; paid revive; extra
  traits/mods/deeds beyond slice catalogs (13 deeds/9 pos/7 flaw/6 mod
  families frozen for slice; extra deeds era-local or later data).
- Scoped SMLE/G98 asset/variants; optional QoL currency sinks (Recruiting
  Office/Aid Post) if playtests want; company standing tiers; mixed-era drafts;
  carry/escort two-person task; night raid mission; AI section mates; party
  matchmaking/vote-kick.
- Final balance tuning (tier costs, trait/mod percentages, crew-task timings,
  bracket table, deed thresholds, pensions) — all data-driven after playtests.
- Legacy WW2 cleanup (`legacy_ww2_*`, legacy `mission.tscn`), full shared UI
  tokenization/static era-id guard, flat WW1 data/assets move to `eras/ww1` —
  per roadmap Phase 5 after WW1 co-op replaces legacy LAN.

### 8.3 Risks / anti-patterns to guard

- **Classes by UI backdoor:** soft labels/coverage warnings must stay
  advisory (no cap/locks/deploy blocking/role columns or tier ranking).
- **Pay-to-win feel:** enforce tier caps, trait cap/overlap/clamp, free floor
  completeness/emergency refill; never add exclusive powers or gear shop;
  playtest "would I sign a Volunteer with £80?".
- **Dead chips / spreadsheets:** every trait/mod/crew-task must have a live
  runtime hook in each supported era (`trait_domains` validator); cut rather
  than ship dead chips; keep card copy one line per trait.
- **Kit-tier confusion:** keep `recruit_tier` vs `kit.tier` visually distinct
  and explain kit tier bounds; never store item ids on the person.
- **Save v4 reset surprise:** clearly state hard reset v4 (no migration) in
  Profile/onboarding/release notes; backups v4-only; validate fresh shape
  strictly.
- **Protocol/runtime schedule risk:** keep Phase 1/2 independent of runtime;
  guard legacy LAN until WW1 co-op protocol v4 is ready; avoid double session
  protocol bumps by folding all v4 needs into one bump.
- **Branch collision risk:** Phase 0 fixes touch trench player/UI; keep
  redesign branches scoped by module (`company/` rules, kit data, UI shell,
  runtime hooks) and merge in roadmap order; don't edit `hub.gd`/
  `trench_mission.gd` from parallel streams simultaneously.
- **Text density/clutter:** dossier checklist/deeds/Hall lists can bloat; use
  drawer/collapse, strict copy budgets, existing UI test patterns and Forward+
  probes.
- **Economy hoarding/exploits:** bounded/capped pensions + cosmetic sinks;
  never add gear shop reactively; test anti-exploit loops and ledger clamps.
- **Art scope for Hall/eras:** Hall slice reuses existing previews; non-WW1
  eras are weeks–months of art/audio each and must pass gates.
- **Don't hardcode era ids/words/WW1 labels** in shared rules/UI; test with
  synthetic era fixture + synthetic kit manifest.

### 8.4 Validation / acceptance criteria (implementation gates)

- **Pure rules/data/save:** branch coverage ≥95% over `game/src`; Python +
  GDScript parity fixtures for SplitMix64/FNV seed derivation, candidate
  generation tiers/flaw/mild/mod/pattern/kit odds, trait domain disjointness
  and 0.75–1.25 clamp, kit resolution all eras/8 sides, recipe/unknown/cross-
  era/wrong-side/tier-cap/black-powder rejections, fallback pattern rules,
  settlement matrix/ledger clamps/wounds/scars/deeds/legend/pensions/
  retirement/Hall separation, 13-deed derivation solo/co-op, Section Work
  coverage/work seconds/revive/relief/scaling 1–7/credits/citations, save v4
  fresh shape + v3 hard reset + v4 backup recovery + corrupt rejection; loader
  negatives (missing binding, no generic fallback, unknown task/item/side,
  missing scaling key, non-monotonic lanes, dead trait/mod domain, tier cap
  breach, firearm in `siege_only`) and synthetic second-era kit/catalog test.
- **Determinism:** same seeds/catalogs produce identical candidates/outcomes;
  no sleeps/real network; freed of legacy RNG assumptions; parity fixtures
  frozen/generated by canonical tool.
- **Migration/anti-exploit:** no migration code path attempts to convert v3;
  v3 saves/backups reset to fresh v4; 0-extraction retire pays £0; notice-
  then-retire loses fee; 60× free churn yields £0; total pensions ≤ fees
  earned; ledger never negative; emergency refill at empty roster + £0.
- **Mission/runtime acceptance:** solo completes both WW1 missions/sides with
  any pattern via generic fallbacks + field stores within ~10–15 min (no
  hard-lock; 1 lane/worker solo; patrolling/ignoring threats fails sensibly);
  resolved kit drives weapon/visuals; trait/mod hooks live; 4 s/3 s revive
  channel + 25 HP/50 heal/30 s bleed/no self-revive; team relief + 3 s abandon-
  down; crew tasks/field stores/lanes/breach/credits/deeds/citations work;
  hard contract modifiers real and shown; scaled waves/lanes 1–7 match bracket
  and never touch HP/aim; mission results settle deployed merc only.
- **Co-op acceptance:** protocol v4 loopback/round-trip/spoof rejection,
  snapshot apply equals host replay, host-validated snapshots/capabilities,
  per-peer outcome local settlement idempotency, reconnect reserved slot,
  late join rejected, disconnect frozen/brought in; ENet headless lobby+mission
  smokes for 1/2/4/7 players on both missions/sides; manual 2-PC QA.
- **UI acceptance:** 3-tab shell flow with no dead ends; dossier/draft/
  notice/tier transparency/flaw clarity/Legend checklist/retirement modal/
  Results/Section Work/ledger/Hall accessible text-first + static 3D alcove;
  no Armory/XP/rarity/class/stat bars/refresh/lock-in checklist; text-density,
  keyboard focus, high-contrast/reduced-motion, static `UPDATE_ONCE`/hidden
  disable, Forward+ probes at 1600x900 + 1920x1080; synthetic era render test;
  no hardcoded WW1 ids/copy in shared UI.
- **Repo gates when implementing:** `python tools/dev.py verify` (content/
  standards/guardrails), `test`, `coverage` (≥95% branch), multiplayer
  harness, `godot-test`, ENet lobby+mission smokes, prototype self-checks stay
  green, docs truth updated.

### 8.5 Effort / implementation slices (coarse estimates, parallelizable)

Slices map to roadmap phases (see `PLAYTEST_ROADMAP.md`). Combined rough
estimate beyond this design/sign-off: **~28–42 engineer-days** (pure rules/
data/save 7–11; UI 5–8; trench runtime integration 7–11; ENet co-op protocol
4–6; tuning/manual QA/next-era docs 2–4; history-doc cleanup ~1–2), `$0`
external cost, no new runtime dependencies, no art dependency for rules/UI.
Non-WW1 production eras and Hall wandering/idle art are separate future
art/runtime efforts, not included.
