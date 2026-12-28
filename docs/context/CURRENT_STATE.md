# Current State - Janus

**Last updated:** 2026-12-28
**Status:** Playable early build. Pure-Python deterministic rules/tooling, a runnable
Godot 4.8 client (tabbed command shell + 3D mission loop + real ENet LAN co-op session flow),
generated/imported 3D models, generated mercenary identities/appearance variants,
3D operative platform bays and previews across the command shell, local saves, the
2-step hidden-window auto-relaunch updater, and automated Python/GDScript/ENet-smoke
checks are implemented and covered by tests. Active `game/data/` catalogs, contracts,
identity and saves are **WW1 Somme/Ancre September 1916** (British/German sides, 10
weapons, 4 roles, shared Ancre/Juniper map, two side-selectable orders, save schema v3
hard reset) and the Boot/Command Post/Orders/Kit/Loading/Results/Settings/Profile/
Lobby/Onboarding surfaces are re-themed to the WW1 operations-table/trench-map look with
committed WW1 soldier/weapon previews. **The normal local contract flow now plays the
WW1 Juniper Trench mission solo** through Loading -> generic mission flow host ->
`trench_mission.tscn` -> Results, with objectives/XP/rewards/permadeath/journal/save
persistence wired into `GameState` for both missions and both sides. The **temporary
legacy WWII mission scene/world** (`mission.tscn`, shared 2 km battlefield/POIs,
`legacy_ww2_*` catalogs/assets) is no longer the default local mission: it remains
intact for the existing ENet LAN co-op path until WW1 co-op replication lands, for its
tests/probes, and for later cleanup. Mission runtime/loading/side/result/copy/theme
seams are now data-driven through `game/data/era_profiles.json`
(`EraRegistry`/`EraProfile`/`EraThemeTokens`/`EraContext`) so future eras can plug in
without flow code changes (see the Mission Flow Wiring & Multi-Era Seams section);
remaining shared UI/theme/save/identity/extra-era tokenization migrates in the
multi-era architecture stream. Manual 2-PC LAN validation, full gameplay replication,
manual GPU visual/performance review, manual movement feel QA, ADS sight-picture QA,
legacy 2 km map/POI QA, WW1 co-op replication and manual WW1 UI/trench gameplay
1080p/1280x720 visual/accessibility/listening QA remain partial/pending.
**Mercenary & Section Work redesign (2026-12-28): Phase 1A pure rules/data/save-v4 helpers and Phase 1B pure kit-pattern/era-manifest/Section Work rules, catalogs, validators and Python/GDScript parity are implemented and tested; neither is wired into GameState/UI/runtime yet.** See the Phase 1A/1B and roadmap sections below and `docs/design/MERCENARY_AND_SECTION_WORK.md` / `docs/design/PLAYTEST_ROADMAP.md`. The current shipped game path still runs levels/XP/class/rarity/equip/active save v3 until Phase 2/3 migration; Phase 0 playtest fixes (mouse look, jump, stamina, step-up, ladder traversal) and test-loop speedup are merged on main.

## Mercenary & Section Work Redesign + Playtest Roadmap (Phase 1A + Phase 1B Pure Rules/Data Implemented 2026-12-28; UI/GameState/Runtime Wiring Pending)

### Phase 1B - Kit Patterns, Era Kit Manifests, Capabilities & Section Work (Pure Rules/Data Implemented & Tested 2026-12-28; Not Wired Into Runtime/UI/ENet)

### Phase 1A - Company, Mercenary, Recruitment, Deeds/Legends/Hall & Save v4 (Pure Rules/Data Implemented & Tested 2026-12-28; Not Wired Into GameState/UI/Runtime)

- **Catalogs added/updated (strict validators wired into `python tools/dev.py verify`):**
  `game/data/company_traits.json` (`janus-company-traits-v1`: canonical 9 positives /
  7 flaws = 4 mild + 3 rough, capability-domain int-percent modifiers/grants, no
  action-keyed traits), `game/data/deeds.json` (`janus-deeds-v1`: 13 shared deeds with
  notable/solo/co-op tags), `game/data/company_rules.json`
  (`janus-company-rules-v1`: Founder..Renowned tier costs/pools/flaw odds/mod chances/
  kit-tier odds 60-32-8 vs 20-50-30, ledger constants, trait/mod caps + 75-125 clamp,
  deed/Legend thresholds, Veteran/Legend pension formulas/caps, legacy fixtures
  GBP 40/60/80, GBP 25 Benevolent Fund increments + patron tiers 25/50/100/250, keepsakes,
  hard-modifier/copy keys; no real-money/time fields), and `game/data/ww1/identity_ww1.json`
  (`janus-identity-v1`: period nicknames replacing modern callsigns, origins/backgrounds,
  look pools `skin_tones`/`ages`/`builds`/`facial_hair`, per-side `visual_identity`
  uniform/headgear/palette/insignia/tier trim). Validators/loaders in
  `content/loaders.py` + `content/ww1_validation.py`; `era_profiles.json` adds the three
  1A shared catalog paths/preload entries (leaves `content.catalogs.kit` for Phase 1B;
  save metadata remains v3 until Phase 2).
- **Pure Python rules (stdlib + core only, deterministic SplitMix64 + FNV-1a):**
  `game/src/core/mercenary.py` (strict v4 Person/Origin/Look/KitRecipe/DeedEntry/Scar/
  Record, rejects legacy fields and concrete item/slot ids, 100/70 wounded health,
  display_name, catalog look/origin hooks), `core/deeds.py` (13 deed definitions,
  event/mission-binding derivation, Legend tiers/eligibility/pensions/checklist,
  deterministic keepsake), `core/recruitment.py` (portable SplitMix64/FNV `seed_for`,
  TierDef, tier-budget/disjoint-domain candidate generation, kit-tier/mod rolls,
  persisted intake/notice generation, free signing, roster cap, once-per-cycle notice,
  advance_cycle, emergency free floor at zero funds), `core/company.py` (Company/Ledger/
  Intake/Notice/Hall/Veterans/Memorial/Legacy states, found_company Founder + 3 Volunteers
  + GBP 120, find_merc, settlement matrix with fees/hard+optional/deeds/wounds/scars/wear/
  death gratuity clamped/memorial/kit loss/field-mod offers, treatment, Veteran/Legend
  retirement with deployed block/Hall vs Veterans/keepsake/pensions, donations/patron
  tiers/legacy fixtures, ledger append helpers, v4 profile conversion). New modules do
  not import legacy progression/roster level/XP/class/rarity logic.
- **Additive compatibility helpers:** `core/identity.py` period-nickname callsign pool
  + catalog-driven name/nickname/origin/look/fallback helpers (`side_visual_identity`);
  legacy `generate_identity`/`fill_identity_fields`/roster/UI identity path preserved
  for unmigrated screens. `core/contracts.py` adds transparent `contract_terms`/fee/
  risk/optional/intel/hard-modifier helpers and option fields without removing legacy
  hidden/level fields yet. `core/combat.py` adds capability-revive constants/helpers
  (4.0 s / 3.0 s Stretcher-Bearer channel, 25 HP cost, +50 heal, 30 s bleed, no
  self-revive, effective aid >= 2) while keeping legacy Support-only check. Legacy
  `core/roster.py`/`core/progression.py` and GDScript legacy UI fields remain until
  Phase 2/3 (deferred deletions listed below).
- **Clean v4 save helpers (additive; active save still v3):**
  `platform_services/save.py` adds `janus-company-v1` schema v4 constants,
  `validate_company_profile`/`CompanySchemaError`, `fresh_company_profile`/
  `default_company_profile` (Founder + 3 free Volunteers + GBP 120, company-global +
  `eras.<era_id>` buckets), `load_company_profile`/`save_company_profile` atomic writes
  + backup rotation, `hard_reset_below_v4` (clears saves/backups/journal, no v3->v4
  migration), `recover_company_from_backup` (v4-only), `is_below_company_v4`,
  `company_patron_tier`, and `company_profile_summary`; strict validation rejects
  legacy fields, unknown item ids/slots, invalid traits/kits/snapshots/era buckets.
  Existing `default_profile`/`validate_profile`/`get_profile`/`save_profile`/
  `recover_from_backup` v3 path is unchanged; Phase 2 switches GameState/SaveService
  to v4.
- **GDScript parity mirrors + shared fixtures:** `game/src/rules/mercenary_data.gd`
  (inner v4 Origin/Look/KitRecipe/Record/DeedEntry/Scar/Person classes + strict
  `v4_validation_error`/`validate_v4`/`from_v4_dict` while retaining legacy
  `MercenaryData` fields for unmigrated UI), `company_rules.gd`,
  `recruitment_rules.gd`, `deeds_rules.gd` (identical SplitMix64/FNV/portable outputs);
  `game/src/rules/identity_rules.gd` callsign list switched to period nicknames.
  Shared golden fixtures `game/tests/parity/company_v4_cases.json` +
  `recruitment_legends_cases.json` generated by `tools/build_company_parity_fixtures.py`
  (`--check` gated) and replayed by Python and GDScript tests.
- **Tests added:** `game/tests/unit/core/test_mercenary_v4.py`,
  `test_company_recruitment_v4.py`, `test_company_v4_edges.py`,
  `test_company_v4_parity.py`, `game/tests/integration/content/
  test_company_catalogs_validation.py`, `game/tests/integration/platform_services/
  test_save_v4_company.py`, `test_save_v4_edges.py`, plus GDScript
  `tests/unit/company_parity_test.gd` and `tests/unit/company_v4_rules_test.gd`
  (catalog negatives, settlement/retirement/legacy flows, save v4 validation/
  hard-reset/backup/recovery, deterministic parity).
- **Transitional compatibility / deferred deletions (Phase 2/3):** active
  GameState/SaveService/UI still consume legacy `MercenaryData` fields/callsigns,
  levels/XP/class/rarity/equipment, hidden contract flags/player-level multiplier,
  Support-only revive and save v3; `identity_ww1.json` keeps `legacy_transitional_fields`
  (`callsigns`, uniform palettes/helmets, `class_gear_variants`, `class_model_variants`,
  `class_role_titles`, `class_accents`, gear labels) because unmigrated UI/validators/tests
  still read them, while new canonical look/visual_identity/nickname fields are the new
  source. Deferred destructive deletions: legacy identity class tables/origin-uniform
  coupling, `core/roster.py` rarity/capacity/class/equipment, `core/progression.py` XP/
  spec/player level, `roles_ww1.json` role/class/kit blocks (Phase 1B), hidden contract
  fields/`reward_multiplier_for_level`, Support-only `can_revive_class` checks,
  `MercenaryData` legacy fields, v3 save path/`era_pref` metadata, and legacy UI tests.
  Not yet wired: GameState/UI/runtime consumption, Phase 1B kit/Section Work
  (pure rules/catalogs/parity implemented in its stream), ENet protocol v4,
  manual QA/Gates.

- **Phase 1B implemented (branch `ww1/p1-kit-section-work`, not wired into
  runtime/UI/ENet yet):**
  - Shared catalog `game/data/kit_patterns.json` (`janus-kit-patterns-v1`):
    14 capabilities, 6 mod families, 10 universal patterns, 9 crew-task
    templates, signed bounds/constants (3 tiers, 0.20 total / +1 domain cap,
    75–125 clamp, 3–7 items) with no era ids/items/copy.
  - WW1 manifest `game/data/ww1/kit_ww1.json` (`janus-era-kit-v1`): 8 WW1
    patterns × British/German sides × Issue/Veteran/Signature tiers (36 items
    incl. real weapon ids, 16 upgrade items, field-store signal flares), 6
    mod bindings, 8 era crew tasks with fast specialist/generic slower
    fallbacks, visual identity, `black_powder: "issue"`, signature within
    +20% total / +1 per domain and no new verbs.
  - Pure Python `game/src/core/kit_patterns.py` (patterns/trait-catalog/
    manifest/recipe validation, resolution with era/side/cross-era checks,
    capability clamp math 75–125, grants/clamps, active trait domains, soft
    labels, advisory coverage board, tier power delta, black-powder policy,
    fallbacks) and `game/src/core/section_work.py` (soft roles/advisory
    coverage, 1–7 scaling table, fast-vs-generic work time, pin/lane/breach
    helpers, `aid>=2` revive 4 s/3 s channel + 25 HP cost/+50 heal/30 s bleed/
    no self-revive, team relief + explicit 3 s abandon-down, capped credits/
    citations, contract-only field-store validation/use, withdraw config).
  - Additive mission/sector data: `missions_ww1.json` gains exact 1–7
    `player_scaling`, 8 `crew_tasks`, 4 `lanes` weights/anchors, 2
    `field_stores` per mission, `support_calls`, `withdraw` (team relief +
    3 s abandon-down), deed event bindings, transparent `base_fee`/`hard_fee`/
    `optional_bonus`/`optional_label`/`risk`/`intel`/`hard_modifiers` (no
    hidden flags/player-level multiplier); `sector_ancre_juniper.json` gains
    side-symmetric `lanes` + `work_anchors`; existing mission/sector fields
    and `roles_ww1.json` role/class blocks remain intact for unmigrated UI/
    GameState/tests (transitional).
  - Strict content validation: `loaders.py` (`validate_kit_patterns`,
    `load_kit_patterns`), `ww1_validation.py` (`validate_ww1_kit`,
    `load_ww1_kit`, extended sector/mission validation + field-store/kit cross
    checks), `tools/validate_content.py` wired in `dev.py verify`.
  - `era_profiles.json` + Python/GDScript profile/registry: `content.catalogs.kit`
    (ww1 kit manifest) and `kit_patterns` catalog path + preload entries and
    loading-plan `kit_manifest`/`kit_patterns`; synthetic
    `test_1918_front` fixture now points at
    `game/tests/fixtures/multi_era/synthetic_kit_test_1918.json` (different
    labels/items/patterns subset/siege-only black powder) proving shared rules
    resolve/copy from manifests with zero WW1 hardcodes.
  - GDScript parity mirrors `game/src/rules/kit_rules.gd`,
    `section_work_rules.gd`; shared golden fixtures
    `game/tests/parity/era_kit_cases.json`,
    `section_work_cases.json` generated/checked by reproducible
    `tools/build_kit_parity_fixtures.py` and replayed in pytest + GDScript.
  - **Deferred/transitional (not done here):** `roles_ww1.json` role/class/kit
    blocks and existing mission `roles` catalog stay until Phase 2/3 consumers
    migrate; runtime/UI/trench mission/GameState/SaveService/ENet are untouched
    (no revive/crew-task/scaling wiring live yet, Support-only revive and
    levels/XP/class/rarity/save v3 still current runtime behavior); Phase 1A
    company/save v4 catalogs (`company_traits.json`, `deeds.json`,
    `company_rules.json`) are merged in the shared tree (kit manifest validation
    uses canonical shared trait/mod domain specs and accepts a trait catalog if
    supplied).

- **Signed-off canonical design:** `docs/design/MERCENARY_AND_SECTION_WORK.md`
  (user-approved direction + critical review resolving contradictions across
  five follow-up spikes) defines the playtest-stage redesign: personal
  Hunt-style mercenaries (named person record, 3-trait max capability-domain
  traits, max 2 bonded mod families, pattern + kit tier + mods/wear recipe with
  no concrete item ids), 10 universal kit patterns / 14 capability domains / 6
  mod families / 3 bounded kit tiers (Issue/Veteran/Signature ≤ +20% total and
  ≤ +1/domain vs Issue, no new verbs/exclusives), era kit manifests per
  side/item/labels/visuals/8–9 crew tasks with black-powder policy and zero
  cross-era/wrong-side resolution; tiered recruitment (Founder/Volunteer free,
  Contractor £40, Specialist £80, Renowned £140, one paid notice/cycle for 2
  candidates + guaranteed pattern, free Volunteer intake/emergency floor);
  ledger economy (start £120, fees £120/£180, optional +£30, treatment/gratuity
  £15 clamped, no debt/gear shop); 13 shared deeds + Veteran/Remarkable/
  Legend-Elect thresholds, bounded Veteran/Legend pensions, Hall of Fame vs
  Roll of Honour, cosmetic legacy sinks; Section Work co-op without classes
  (soft labels, advisory coverage, crew tasks with generic fallbacks +
  contract-only field stores, 4 s/3 s capability revive channel 25 HP cost/50
  heal/30 s bleed/no self-revive, team relief + 3 s abandon-downed, credits/
  citations/notable feed only, exact 1–7 count/lane/frontage/site scaling never
  HP/aim, host protocol v4 needs); 3-tab `DEPLOY`/`SECTION`/`LAN` shell with
  dossier/draft/kit preview/retirement modal/Hall/results; clean save schema
  v4 `janus-company-v1` with hard reset and **no v3→v4 migration**. Explicit
  rejections: levels/XP/skill trees/class locks/capacities/rarity labels/
  shared stash/offline gear buying/per-mission kit assembly/constant build
  loop/paid real-money/Hall stacking perks.
- **Current roadmap:** `docs/design/PLAYTEST_ROADMAP.md` (supersedes older
  V1 WW2 planning/backlog prioritization for this phase; V1 docs remain
  historical references): Phase 0 finish/merge in-flight playtest fixes;
  Phase 1A/1B parallel pure rules/data/save v4 + kit/Section Work + GDScript
  parity; Phase 2 3-tab UI/dossier/draft/Hall/results + probes; Phase 3 trench
  runtime integration; Phase 4 ENet protocol v4 co-op replication/settlement/
  smokes/reconnect; Phase 5 tuning/QA/next-era design/legacy cleanup. Design
  is signed off; **Phase 1A and Phase 1B pure rules/data slices are
  implemented (1B kit/Section Work rules/catalogs/validators/parity; 1A
  company/recruitment/deeds/save-v4 helpers); UI, runtime integration, co-op
  protocol v4 and active save-v4 wiring remain pending** and Gates 1–5 remain
  unsigned.
- **Phase 1B implemented (branch `ww1/p1-kit-section-work`, not wired into
  runtime/UI/ENet yet):**
  - Shared catalog `game/data/kit_patterns.json` (`janus-kit-patterns-v1`):
    14 capabilities, 6 mod families, 10 universal patterns, 9 crew-task
    templates, signed bounds/constants (3 tiers, 0.20 total / +1 domain cap,
    75–125 clamp, 3–7 items) with no era ids/items/copy.
  - WW1 manifest `game/data/ww1/kit_ww1.json` (`janus-era-kit-v1`): 8 WW1
    patterns × British/German sides × Issue/Veteran/Signature tiers (36 items
    incl. real weapon ids, 16 upgrade items, field-store signal flares), 6
    mod bindings, 8 era crew tasks with fast specialist/generic slower
    fallbacks, visual identity, `black_powder: "issue"`, signature within
    +20% total / +1 per domain and no new verbs.
  - Pure Python `game/src/core/kit_patterns.py` (patterns/trait-catalog/
    manifest/recipe validation, resolution with era/side/cross-era checks,
    capability clamp math 75–125, grants/clamps, active trait domains, soft
    labels, advisory coverage board, tier power delta, black-powder policy,
    fallbacks) and `game/src/core/section_work.py` (soft roles/advisory
    coverage, 1–7 scaling table, fast-vs-generic work time, pin/lane/breach
    helpers, `aid>=2` revive 4 s/3 s channel + 25 HP cost/+50 heal/30 s bleed/
    no self-revive, team relief + explicit 3 s abandon-down, capped credits/
    citations, contract-only field-store validation/use, withdraw config).
  - Additive mission/sector data: `missions_ww1.json` gains exact 1–7
    `player_scaling`, 8 `crew_tasks`, 4 `lanes` weights/anchors, 2
    `field_stores` per mission, `support_calls`, `withdraw` (team relief +
    3 s abandon-down), deed event bindings, transparent `base_fee`/`hard_fee`/
    `optional_bonus`/`optional_label`/`risk`/`intel`/`hard_modifiers` (no
    hidden flags/player-level multiplier); `sector_ancre_juniper.json` gains
    side-symmetric `lanes` + `work_anchors`; existing mission/sector fields
    and `roles_ww1.json` role/class blocks remain intact for unmigrated UI/
    GameState/tests (transitional).
  - Strict content validation: `loaders.py` (`validate_kit_patterns`,
    `load_kit_patterns`), `ww1_validation.py` (`validate_ww1_kit`,
    `load_ww1_kit`, extended sector/mission validation + field-store/kit cross
    checks), `tools/validate_content.py` wired in `dev.py verify`.
  - `era_profiles.json` + Python/GDScript profile/registry: `content.catalogs.kit`
    (ww1 kit manifest) and `kit_patterns` catalog path + preload entries and
    loading-plan `kit_manifest`/`kit_patterns`; synthetic
    `test_1918_front` fixture now points at
    `game/tests/fixtures/multi_era/synthetic_kit_test_1918.json` (different
    labels/items/patterns subset/siege-only black powder) proving shared rules
    resolve/copy from manifests with zero WW1 hardcodes.
  - GDScript parity mirrors `game/src/rules/kit_rules.gd`,
    `section_work_rules.gd`; shared golden fixtures
    `game/tests/parity/era_kit_cases.json`,
    `section_work_cases.json` generated/checked by reproducible
    `tools/build_kit_parity_fixtures.py` and replayed in pytest + GDScript.
  - **Deferred/transitional (not done here):** `roles_ww1.json` role/class/kit
    blocks and existing mission `roles` catalog stay until Phase 2/3 consumers
    migrate; runtime/UI/trench mission/GameState/SaveService/ENet are untouched
    (no revive/crew-task/scaling wiring live yet, Support-only revive and
    levels/XP/class/rarity/save v3 still current runtime behavior); Phase 1A
    company/save v4 catalogs (`company_traits.json`, `deeds.json`,
    `company_rules.json`) are not part of this branch (manifest validation
    uses canonical shared trait/mod domain specs and accepts a trait catalog if
    supplied).
- **Spikes/prototypes merged into this branch:** `docs/spikes/` now also holds
  `MERCENARY_SYSTEM_CRITIQUE.md`, `MERCENARY_HUNTER_MODEL.md`,
  `COOP_WITHOUT_CLASSES.md`, `ERA_KIT_FAMILIES.md`,
  `RECRUITMENT_LEGENDS.md` + five deterministic prototypes under
  `tools/spikes/` (all self-check PASS; spike artifacts only, never imported
  by `game/src`); `docs/spikes/README.md` indexes them. Headline design
  invariants are validated from `docs/design/ww1_standards.json`
  (`mercenary_section_work`) by `tools/validate_standards.py`.
- **Truthful guardrail updates:** `AGENTS.md`, `STATE_OWNERSHIP.md`,
  `CHANGE_MAP.md`, `MULTI_ERA_ARCHITECTURE.md`, `MULTI_ERA_DROP_IN_GUIDE.md`,
  `WW1_VERTICAL_SLICE.md`, `NEXT_ERA_CARRYOVER.md` and `INVARIANTS.md` (pending
  amendment note for Support-only revive capability) point at the signed
  design/roadmap; Phase 1A and Phase 1B pure rules/data are implemented per the
  sections above while current runtime/UI still run the inherited roster/XP/
  class/rarity/save-v3 system.
## WW1 Trench Mission Runtime Slice (Implemented on branch `ww1/trench-runtime`, 2026-12-28; Wired Into Normal Solo Flow via `ww1/mission-flow`, Co-op Replication Pending, Not Gate-Signed)

- **New isolated mission runtime:** `game/src/ui/trench_mission.tscn/.gd`
  (with `trench_player.gd`, `trench_enemy_actor.gd`, `trench_fx.gd`,
  `trench_mission_hud.gd`, `trench_compass.gd`) is a lean, solo-playable WW1
  Juniper Trench mission scene for both side-parameterized missions
  (`ww1_over_the_top` assault, `ww1_stand_to` defense) from either
  British/Commonwealth or German Empire contracts. It loads the compiled
  `WW1PocketWorld` async (measured warm ready 2.23-2.87 s; loading overlay hides
  the inherited ~0.6 s kit-palette step), mirrors sector positions 180 degrees
  for German contracts, spawns in the side's snapped dressed hero fire bay
  (`front_bay_2`, British (-18.06,3.10,89.18), German mirrored), uses snapped
  pocket anchors for objectives/defenders, `WW1TerrainField` capsule grounding/
  collision, wire-belt proxies and bidirectional ladder/vault traversal
  (normal + reverse enemy ladders). Review polish restored pocket look-dev
  sky/tonemap/fog/sun-white-balance grading, added template/viewmodel material
  toning (matte metal/arms, no chrome/gold), and phase-specific banners.
- **Player/feel:** first-person camera stack reusing Feel Lab `feel_rig.gd`
  (SMLE/G98 LOD0 + FP arms + grip IK + bolt/mag/clip manipulation + pooled
  casings) and `feel_audio.gd` -> `WW1AudioRuntime`; the oversized ADS muzzle
  blob was replaced with a compact 3-quad procedural star flash + soft gun
  smoke and suppressed legacy FeelRig flash/smoke/light, with the own muzzle
  light lowered to energy 0.20/range 1.35 so iron sights stay readable and
  steel is matte. Heavy-sim `WW1MovementRules` walk 2.4/crouch 1.4/sprint
  4.2 m/s with stamina, cooldown/exhaustion and sprint blocks while
  ADS/crouched; pure
  `WW1ActionTimeline` ADS 0.36/0.29 s FOV 74/48, fire, automatic 0.72 s bolt
  cycle, SMLE 2.45 s / G98 2.62 s reload with reserve planning (10/40, 5/30),
  bayonet and grenade timings; ballistic spread/recoil/hit zones via
  `CombatBallistics`; crouch eye 1.60->1.15 m, `ViewMotionRules` camera feel,
  no jump; 100 health, no regeneration, friendly fire off, downed + 12 s
  bleed-out (solo fails `bled_out`), `try_revive_support` co-op hook.
- **Enemies/waves:** 17 initial assault defenders from sector node defender
  counts (snapped trench anchors) + deterministic defense probes (18/68/118 s,
  3+3+4 from sap/communication lanes targeting bay I/traverse/strongpoint) +
  counterattack waves from `WW1SectorRules` (`wave_spawned`, 4/6/4 assault,
  6/8/12 defense), <=24 active cap. Enemy actors use cached character GLB
  template duplicates with LOD0 <=15 m / LOD1 <=35 m / LOD2, shared
  `AnimationTree` locomotion/crouch and `SoldierPoser` two-handed weapon IK
  overlay for the nearest up to 8 actors within 24 m; AI hold/advance/contest
  nodes, LOS + vision/hearing detection, telegraphed deterministic-accuracy
  fire/tracers/whiz/pooled FX, grenadiers, friendly fire off; polish added
  enemy weapon recoil kick, per-actor advance desync and varied defender
  crouch/home-yaw poses.
- **Playtest guidance & reload pass (2026-12-28, merged with playtest controls from main `e19ae87`):**
  mission clarity/wayfinding upgraded with a top-left objective card
  (headline `n/N`, live distance/phase line, 1-2 line action hint, numbered
  assault checklist with `✓/▸/·` or defense `✓ HELD / ! UNDER ATTACK / × LOST`
  and a distinct optional south-wire row), pure `ww1_guidance_rules.gd`
  sequencing (Fire Bay I -> Dugout -> Traverse -> Fire Bay II -> Strongpoint ->
  counterattack -> relief; defense threat/next-wave priority), mission/side
  structured briefing with numbered route + concise controls (incl. Space
  jump), earlier labelled prompts (move into ring / clear defenders first /
  hold E at dugout / waiting timers / fuse countdown / wire-belt and
  defense-pressure messages), next-step banner subtitle, 420x66 compass with
  cardinals/intercardinals/index·range/staggered edge markers/contact ticks,
  subtle 3D no-depth beacon markers (`trench_waypoint_marker.gd`) plus
  `WIRE GAP` lane marker, small on-screen chevron / edge-clamped safe-rect
  pointer (`trench_guidance_overlay.gd`), and **objective spaces**: radius/
  corridor zone membership hides the active beacon/pointer, pulses a thin 3D
  ground perimeter ring, shows an `IN OBJECTIVE AREA · <name>` (or `CROSSING
  NO MAN'S LAND`) badge and a soft brass/rust vignette edge glow. HUD status
  now shows `WINDED <n>` only when stamina is below 25 % max or exhaustion/
  cooldown is active (no WINDED at 173/180). First-person reload presentation
  reworked procedurally in `feel_rig.gd` + timeline quintic eased `reload_pose`
  on top of main's ladder rail-hand pose: G98 clockwise cant exposing the clip
  guide to the right hand, SMLE visible right-belt fresh-mag pouch, old-mag
  drop/tumble, curved fetch->insert, phase-targeted weapon motion, G98
  belt->guide clip carry and flick-out eject, half-open finger blends and
  continuous hand/contact hand-offs while keeping exact 2.45 s / 2.62 s rules
  timings and reserve-on-ready ammo counts. Tests/evidence:
  `tests/unit/ww1_guidance_test.gd` (6), new
  `tests/unit/ww1_reload_presentation_test.gd` (3), extended
  `ww1_feel_manip_runtime_test.gd` (phase/no-snap/return bounds),
  `ww1_trench_mission_test.gd` contract, smoke probe guidance/zone/mid-reload
  assertions, controls probe winded-status assertions, regenerated Feel Lab
  telemetry fixtures (124 checks/weapon after Playtest-2), new `mission_guidance_probe.gd`
  (18 shots x 3 resolutions + sheets + zone assertions) and
  `mission_reload_probe.gd` (real-mission reload frames/sheets at 1920x1080 for
  SMLE/G98).
- **Playtest-2 feel/audio pass (2026-12-28, merged on main `c7c6c4b`, integrated in `fix/playtest2-movement-ai`):**
  audio softened/muted/minimal: soft-mix bus trims (Master -2, Music -8,
  SFX -4, Ambient -12, UI -8 dB in `WW1AudioRules.BUS_MIX_TRIM_DB`), sub-bus
  trims/low-pass filters/slower-attack compressors (`SFX.Weapons` -2.5/6 kHz,
  `Explosions` -3.5/3.8 kHz, `Foley` -4.0/4.2 kHz, `Impacts` -4.5/4.8 kHz,
  `DistantBattle` -3.0/1.1 kHz, `Occluded` -12/800 Hz, UI 5.2 kHz, Ambient
  2.6 kHz, Music 4.5 kHz), reduced reverb wet (0.22/0.32/0.28) and reverb
  buses -6 dB, damped event random volume/pitch, category event gains
  (-1..-6 dB), lower category concurrency caps and per-event cooldown/debounce
  thinning; fire no longer adds a duplicate mechanical bolt layer; mission
  event calls apply -3 dB trim. Trench runtime removed all constant
  ambient/wind beds and detail emitters (empty ambient profile), added
  deterministic intermittent distant artillery (`artillery.distant.boom`,
  first 2.5-4.5 s then 8-16 s) and sporadic distant far battle texture
  (SMLE/G98/MG far shots or far grenade, first 7-12 s then 22-44 s), and
  sparse soft low-passed creeping-barrage booms at >=2.4 s (was 0.34 s).
  Shared `feel_rig.gd` ADS now calibrates against real GLB `RearSight`/
  `FrontSight` centre-plane mesh anchors, maps the sight line to camera
  forward at 0.20 m eye relief and locks the weapon to it at full ADS
  (crouch/move/bob/breath/sway/landing/visual-kick fade out; camera recoil
  keeps sights aligned); hip pose points nearly straight ahead (rotation
  `(-1, 1.5, -4)` deg, anchor `(0.146, -0.128, -0.240)`, muzzle yaw -1.5 deg /
  pitch -1.0 deg / cant -4 deg vs previous 8.5 deg inward) and sprint/ladder
  yaw reduced. Tests/evidence: `ww1_audio_runtime_test.gd` soft-mix/standards/
  cadence + updated pool/reverb tests (17 tests), Python
  `test_ww1_audio_manifest.py` soft-mix/manifest/bus policy tests, Feel Lab
  telemetry 124 checks/weapon incl. ADS screen-centre/aspect sweep/hip checks
  (fixtures regenerated), smoke probe zero beds/detail + periodic artillery
  + ADS/hip assertions, new `mission_ads_hip_probe.gd` Forward+ cases for both
  sides at 1920x1080/1600x900/1280x720, `ww1_standards.json`
  `audio.mix_profile` + `weapon_feel` validated by `tools/validate_standards.py`.
  **Manual listening QA and manual visual sign-off remain pending.**
  Verification on this branch: `python tools/dev.py verify` PASS; `python
  tools/dev.py coverage` PASS **97.46%** branch; `python tools/dev.py
  godot-test --parallel 4` **581 passed / 0 failed / 80 files** in 138.2 s;
  Python multiplayer harness **5/5 PASS**; `mission_smoke_probe` **4/4**,
  `mission_gameplay_probe` **6/6**, `mission_controls_probe` PASS,
  `mission_ladder_probe` headless PASS, `mission_flow_probe` 2/2,
  `mission_guidance_probe` 18 shots x 3 res PASS, `mission_reload_probe`
  both weapons PASS, `mission_ads_hip_probe` both sides x 3 res PASS (ADS
  error 0.0 m / 0.0% viewport, eye 0.200 m, hip yaw -1.5 deg / pitch -1.0
  deg), Feel Lab telemetry **124 checks/weapon 0 failed** (fixtures
  regenerated).
- **Playtest-2 round-2 movement/zones/enemy-top/ambient pass (2026-12-28, branch `fix/playtest2-movement-ai` on main merged with `c7c6c4b`):**
  player capsule reduced to **0.30 m radius / 0.60 m diameter** (Python/GDScript
  movement rules, `WW1TerrainField`, standards/fixtures/tests; `pocket.meta.json`
  standard key + art validator/generator updated). Collision uses an asymmetric
  wall-only capsule ring (`capsule_clear_of_rise`) + ledge step-off/fall,
  progressive angular wall glide around terrain doglegs/corners (tall kit props
  stay solid blockers; barrel still blocks at 0.76 m), downhill airborne/ground
  wall sliding, narrow trench floors/fire bays/traverses now walk at full speed
  with zero acceptance stall in probe segments (5 straight walk segments across
  bay2/bay1/traverse/west line: 0.0 s max stall, full 2.4 m/s forward distance).
  Ladder descent fixed end-to-end (camera faces into trench/down at ladder,
  trench-side body offset, landing resolved to firestep/floor support, no stuck,
  movement ~1.5 m/s after dismount; descent telemetry smooth `max_step 0.10 m`,
  complete ~180 frames); upper-level/parapet walking is smooth (6 m in 2.5 s
  with zero stall) and players can walk/jump off the parapet into the trench
  without a ladder (walk-off ~2.1 m fall / 4.1 damage, jump-off ~3.3-3.4 m /
  21-23 damage). Fall damage rules: safe 1.8 m, 14 damage/m, cap 60, minimum
  health 1.0 (falls injure, never directly down/kill); Python/GDScript parity
  `fall_damage` + `fall_peak_y` snapshot field. Expanded sector zones (sector
  JSON + `mission_zones` standards validated): fire bays 12 m (guidance 12.8),
  traverse 10 m (10.8), strongpoint 15 m (15.8), dugout pos 8, front line 7,
  support 6, rear 5, listening 7; defense hold/breach/contest and assault
  clear/capture/guidance use them. Enemy AI: cover classification via 4-sample
  2.6 m terrain rise (cached), defenders spawn in cover (min cover 0.47) and hold
  posts (home drift 0); wave/probe waypoint routes use own support/front trench
  anchors + crater lanes + hold point, spawns nudged into cover, and exposed
  open-top runners capped at **4** (gameplay probe verifies assault/defense
  max_exposed_runners <= 4); exposed runners crouch-move slower, pause to
  fire, and take +25% player-shot damage. Exposed player on top/open gets
  widened skyline LOS spotting (<=62 m), staggered reaction volley, faster
  exposed firing (cooldown x0.78/settle x0.90/range +16 m), exposed hit-chance
  +12% (cap 0.92) with 30% aimed / 70% suppression (35% hit chance) mix: probe
  at ~8-14 m from six strongpoint defenders takes first damage ~1.0 s and is
  downed ~6 s; trench cover stays safe (`_is_exposed_pos` false in trench).
  Cosmetic ambient battle layer `game/src/ui/ambient_battle.gd`: 12 seeded
  ambient soldiers (6 friendly + 6 enemy, LOD1/LOD2 shadows off, 20 Hz visual
  advance throttle) in trench/top positions with engage/duck/move/down-respawn
  states, shouldered bursts/muzzle flashes/tracers/recoil kick, near-miss duck
  reactions, 16-28 s down events + 8-14 s respawn; ambient shots never damage
  player or mission enemies, never count as mission enemies/kills/waves/probes,
  never affect objectives. Distant spectacle pools 16 ambient tracers + 16
  flashes (own pools) plus `trench_fx` distant shell bursts/smoke columns/flares
  (2.5-5.2 s shells, 14-24 s flares) and reuses audio ids
  `artillery.distant.boom` + near `weapon.smle.fire`/`weapon.gew98.fire` at low
  gain without re-adding beds/detail emitters (#188 intermittent atmosphere
  preserved). Headless ambient probe: 12 actors, per-side 6/6, 32 s split
  shots friend 84/enemy 106/distant 89, shells 9, flares 2, down events 1,
  determinism exact, near-enemy 7 s player health 100 (no damage, enemy+17
  fire events), assault 8 s objectives 0 and all 17 defenders undamaged;
  headless defense-prep update 5.2 ms (nodes 901 vs 642 base); Forward+
  1920x1080 NML bench: avg **13.8 ms**, p95 15.2, p99 15.7, draws max 345,
  prims max 1.82M (baseline 13.3 ms). New tests:
  `tests/unit/ww1_playtest2_movement_test.gd` (4), updated movement
  unit/parity/standards/validation tests, `mission_controls_probe` (wall bound
  updated; barrel block intact), `mission_gameplay_probe` (exposed cap /
  defender drift telemetry), new `mission_movement_probe.gd` + 
  `mission_ambient_probe.gd` (headless + Forward+ shots/bench), guidance probe
  staging moved outside expanded strongpoint ring. Evidence:
  `...\lookdev-shots\playtest2\movement\` (`movement_probe.json`,
  `movement_visual.json`, `shots\`, `ladder\`, `ladder_up.json`,
  `controls.json`, `gameplay.json`, `smoke.json`, `flow.json`, `soak.json`,
  `guidance\`, `ambient\`). Final verification (merged with `origin/main`
  `c7c6c4b`): `python tools/dev.py verify` PASS; `python tools/dev.py
  coverage` PASS **97.46%** branch; `python tools/dev.py godot-test --parallel
  4` **585 passed / 0 failed / 81 files** in 160.0 s; multiplayer harness
  **5/5 PASS**; probes PASS: controls, ladder headless (max_step 0.047 m,
  completed_frame 180), smoke 4/4, gameplay 6/6 (assault/defense
  max_exposed_runners 4, defender drift 0, defense loss 216.6 s), flow 2/2,
  movement (headless + Forward+ 1920x1080 shots; 0.0 s trench walk stalls,
  ladder down_completed_frame 180/post walk 1.52 m no stall, walk-off fall
  2.09 m/4.1 dmg, jump-off 3.3-3.4 m/21-23 dmg, exposed first damage 1.03 s /
  downed in 6 s), ambient (headless + Forward+ shots/bench), soak 60 s x2
  (assault update avg 16.4 ms/p95 19.6, max 17 enemies/1703 nodes/127 FX/0
  ground error; defense avg 8.1/p95 12.8, max 6/1989/20/0), guidance 18 shots
  x 1920x1080 + sheets, ads/hip both sides PASS. **Manual
  interactive/listening QA, external review and Gates 1-5 remain pending.**
- **Mission loop/FX/HUD/audio:** prep -> creeping barrage impacts/audio/smoke
  and shell-cut wire -> objective actions (clear bays/traverse, bomb dugout,
  capture strongpoint) or defense hold/breach -> consolidate -> counterattack
  waves -> relief victory; timeouts/phase timeout/line breach/player bleed-out
  losses; pooled tracer/flash/soft-billboard smoke/explosion FX (24 tracers,
  128 billboard smoke puffs with runtime-generated cloud texture, 8 flashes)
  and short enemy tracer segments; khaki/brass HUD with larger 14-44 px fonts
  (5-line objective tracker, compass/range, phase clock/wave readout, health/
  stamina, ammo/reserve/grenade/state, prompt, hit marker, vignette) hidden
  while briefing/result overlays show concise copy, mission-specific phase
  banners, and a debrief card with subtitle + actual simulation stats
  (time/objectives/kills/accuracy/wounds/waves). `WW1AudioRuntime` wired for
  timeline weapon/footstep/reload events, enemy fire/impacts/artillery/
  grenade explosions/whiz; Playtest-2 replaced the earlier 4 ambient beds/4
  detail emitters with an empty ambient profile and soft-mix intermittent
  distant artillery + sporadic distant battle texture (CC0 manifest only;
  manual listening pending).
- **Host-authority/snapshot hooks:** `get_snapshot()/get_mission_state()`,
  `restore_snapshot()/apply_snapshot()` (schema
  `janus-ww1-trench-mission-snapshot-v1`: sector snapshot + player vitals/
  transform/timeline/reserve/RNG + enemy specs + mission stats) and
  `validate_remote_action(peer_id, action)`; deterministic 3 s replay equality
  verified; no ENet transport/replication.
- **Evidence/tests:** `tests/unit/ww1_trench_mission_test.gd` 9 tests
  (rules/ammo/vitals/no-FF/bleed/revive, enemy math/rosters, assault/defense
  sector loops both sides, movement/stamina/traversal, weapon ADS/fire/bolt/
  reload/reserve/events, mission snapshot, file/scene contract). Headless
  probes under `lookdev/trench_runtime/`: smoke 4/4 mission/side PASS (ready
  2.23-2.53 s, reload/crouch/grenade/audio/snapshot/clean teardown), gameplay
  6/6 PASS (assault British full victory, defense British victory, defense
  German breach loss at 212.6 s, FF + bleed-out death, snapshot replay equal,
  German hero-spawn mapping (18.06,-89.18)->objective (27.94,89.18); includes
  ladder up/down, wire collision/cut, real shot kill), soak 60 s x2 PASS (max
  17/6 active, FX 41/15, nodes 1,142/973, 0 ground/bounds/cap/NaN issues,
  update avg 10.0/9.8 ms). Review polish pass `52116ef` (muzzle flash/ADS,
  lighting/material cohesion, dressed hero spawn, phase/result/debrief copy,
  HUD fonts 14-44 px, staged probes/material teardown) adds Forward+ 16 shots
  per resolution at 1920x1080/1600x900/1280x720 plus `all` 4x4 and `combat`
  3x4 contact sheets per resolution under
  `...\lookdev-shots\trench_runtime\final\` (inspected); 6-station 1080p
  bench `final\bench\bench_1080.json`: avg 6.72-11.81 ms, p95 8.15-15.10,
  p99 8.48-16.50, max 18.20, 1% low 57.5-106.9 fps, draws 230-348, prims
  1.49-2.12M, video mem 754-758 MB, nodes 961/642. Details/controls/gaps:
  `docs/lookdev/TRENCH_MISSION.md`.
- **Wiring (added on `ww1/mission-flow`):** now launched by the normal local
  Orders/contract lock -> `GameState.start_mission(contract)` -> Loading ->
  generic mission flow host -> configured runtime -> Results flow for both
  missions/sides with no CLI args, while direct `trench_mission.tscn` CLI
  probe launch remains supported (see next section). Runtime result mapping
  marks required order objectives complete on victory, calls idempotent
  `GameState.extract_all(bonus, reason)` / saves/progression, or marks the
  deployed active merc dead and calls `GameState.fail_mission(reason)` on
  killed/bled_out/line_breached/timeout/phase_timeout with truthful
  `last_result`/`last_result_cause` and no rewards. Current WW1 mission data
  defines no victory bonus field, so `bonus_xp_percent` is 0; future
  data-defined `defense_bonus_percent`/`victory_bonus_xp_percent` applies on
  victory only when all spawned waves were repelled. A flow-host pause guard
  (`Esc` pause/resume with mouse release/recapture, Abort Mission with
  no-reward semantics) replaces the isolated scene's result quit/escape path;
  `trench_mission.gd` adds only minimal `flow_mode`/`override_seed`/
  `configure_runtime(options)` hooks (internal gameplay untouched); the
  visual/HUD/debrief polish pass `52116ef` is merged on top while
  preserving those hooks (flow mode still suppresses own result panel).
- **Pending/honest gaps:** no ENet co-op replication for the WW1 trench
  runtime, only snapshot/action/revive hooks (LAN sessions still route to the
  data-mapped legacy `mission.tscn` co-op runtime); existing 8 enemy archetypes
  only (no MG emplacement / separate sergeant), shared CC0 weaponless clips +
  GDScript IK overlay (no authored rifle clips), no kit colliders
  (terrain/capsule + wire + traversal anchors), no fire-step raised walk surface
  (ladder/vault required), enemy movement ignores wire collision, no
  data-defined WW1 victory bonus, no manual interactive 1280x720 playtest QA,
  external blind/manual review, listening QA or Gate sign-off.

## Mission Flow Wiring & Multi-Era Seams (Implemented 2026-12-28 on `ww1/mission-flow`, aligned with seeded Multi-Era Architecture)

- **Profile-data seam (`game/data/era_profiles.json`):** the shared multi-era
  registry seeded by main (#179) is the single source for the WW1 profile:
  sides/default side/labels/colours/factions, theme tokens, copy tokens,
  content catalogs/asset roots/manifests, audio manifest, runtime kind ->
  runtime scene mapping (`trench` -> `trench_mission.tscn`), `flow_scene`
  (`mission_flow.tscn`), legacy LAN fallback scene and preload manifest
  (content/shader/audio/scene paths including WW1 pocket, terrain, characters,
  weapons, animations and manifests; flow pause/loading-kicker copy tokens).
  `EraProfile`/`EraRegistry` validate/load it; `EraThemeTokens` parses theme
  tokens with neutral fallbacks; `EraContext` caches registry access for
  flow/loading/contract/result helpers and supports a test-only registry
  override. `game/data/eras.json` remains active WW1 catalog data only (no
  duplicated profile block), `missions.json` needs no runtime fields (profile
  maps mission kind -> runtime kind + scene), and no `mission_runtimes.json`
  duplicate exists.
- **Generic flow host/adapter (`mission_flow.tscn/.gd`):** era-agnostic host
  resolves the active contract/mission runtime through
  `EraRegistry.resolve_contract`/`resolve_mission` (via
  `MissionRuntimeRegistry`), instantiates the configured runtime scene, and
  passes generic options (`contract_id`, `era`/`era_id`, `mission_id`,
  `player_side`, deterministic contract/era/mission/side-derived `seed`,
  `runtime_kind`, `runtime_scene`, `flow_scene`, `flow_mode`, `briefing`,
  resolved contract descriptor, mission definition, loading plan, theme/copy/
  side metadata) through the documented `configure_runtime(options)` interface
  (or matching exposed properties). It connects signals by name
  (`mission_ready`, `mission_ended`), owns pause/resume/abort guard UI driven
  by profile copy/theme tokens, applies normalized results through
  `MissionFlowRules.apply_result` to `GameState` (required objective
  completion -> idempotent `extract_all(bonus, cause)`;
  killed/bled_out/line_breached/timeout/phase_timeout -> deployed active merc
  marked dead -> `fail_mission(cause)` permadeath/no rewards; truthful
  `last_result`/`last_result_cause`; contract metadata in journal/extract/
  failed entries; save), and transitions to `results.tscn`.
  `GameState.fail_mission(cause)` preserves explicit causes even when the
  outcome is `all_dead`; `new_contracts`/objective/profile era fallbacks read
  era data; no era/mission/side ids or scenes are hardcoded in
  `mission_flow.gd`, `LoadingRules`, `MissionFlowRules`, `EraContext`,
  `EraProfile`, `EraRegistry` or `MissionRuntimeRegistry`.
- **Normalized `MissionResult`:** `MissionFlowRules` normalizes runtime results
  and emits `janus-mission-result-v1` fields (era/mission/contract/runtime/
  side, `outcome` = final GameState result, `cause_code`/reason, per-objective
  entries, casualties dead/extracted/missing, rewards applied/success/
  multiplier/xp stats, normalized stats with extras, mission meta setting/
  weather). Current trench runtime victory/reason is mapped to `completed`;
  failures map to `failed`/`all_dead`; bonus is data-defined
  (`defense_bonus_percent`/`victory_bonus_xp_percent`) on victory only when
  all spawned waves were repelled (WW1 mission data defines none, so 0).
- **Loading + side/copy/theme touches:** `LoadingRules` consumes the profile
  registry (`LoadingRules.loading_plan_for_contract`,
  `resource_plan_for_contract`, `mission_scene_for`, `runtime_scene_for`,
  category paths) and targets `mission_flow.tscn` for normal solo WW1 play;
  active multi-player ENet sessions select the profile's
  `legacy_fallback_scene` (`mission.tscn`) so existing LAN smoke/tests keep
  working and LAN is not falsely claimed as WW1 co-op. The WW1 profile
  preload lists pocket/terrain/characters/weapons/animations/audio/shader/
  manifest paths; threaded requests skip runtime-loaded `.glb/.bin/.json/.png`
  entries. `LoadingScreen` reads profile copy/theme accent/side colours;
  `ContractRules` side labels/shorts/colours/factions and offering sides use
  `EraContext`/`EraRegistry` (WW1 output unchanged); Results side fallback uses
  era profile defaults; `trench_mission.gd` adds only minimal `flow_mode`/
  `override_seed`/`configure_runtime(options)` hooks (runtime gameplay/HUD/
  polish untouched; flow mode keeps briefing, skips window reconfigure,
  suppresses own result panel/quit path and still emits `mission_ended`).
- **Co-op/LAN behavior:** solo/local contract flow uses the data-mapped WW1
  trench runtime; existing net-smoke driver still drives the legacy mission
  scene directly (WW1 co-op replication pending).
- **Tests/probes:** `tests/unit/mission_flow_test.gd` (5 tests) covers
  `EraRegistry`/`EraContext`-driven WW1 runtime/loading plan/config,
  deterministic seeds, normalized `janus-mission-result-v1` victory/failure/
  death confirmation/bonus/side/mission mapping with objective/save/journal/
  permadeath persistence, generic host configuration/pause UI, and the shared
  synthetic second-era fixture
  `game/tests/fixtures/multi_era/synthetic_era_profiles.json`
  (`test_1918_front`) proving routing/loading plan/result mapping/theme/copy/
  side selection work for a different era with no code changes;
  `tests/unit/loading_screen_test.gd` updated for data-driven plan/routing;
  `lookdev/trench_runtime/mission_flow_probe.gd` headless end-to-end probe
  passed both real-runtime cases (German assault victory -> completed/Results
  scene; British defense line-breach failure -> all_dead/permadeath/Results
  scene; contract-derived seeds, flow mode suppresses mission result panel/
  probe/quit).
- **Generalized now vs deferred to multi-era architecture stream:**
  generalized are mission runtime/loading flow routing, loading plan/preload
  consumption, contract/era/mission/side/seed config, normalized result/
  objectives/casualties/rewards/stats mapping, progression/permadeath/journal
  application, pause/loading copy/theme lookup for touched flow pieces, and
  era-aware side labels/shorts/colours/factions via `EraRegistry`. Still
  deferred per `docs/design/MULTI_ERA_ARCHITECTURE.md` migration table:
  shared UI palette/backdrop/Orders map/StoryCopy/onboarding tokenization,
  identity/roster preview catalogs and content loader top-level catalogs,
  Python core contract defaults/`SessionNet` descriptors/audio provider,
  save v4 company/per-era buckets + v3->v4 migration, era selector/cross-era
  UX, flat WW1 data/assets directory move, legacy scene cleanup and static
  era-hardcode guard.

This file is the single source of truth for what is implemented. Do not claim
anything beyond this list without adding code and passing tests.

## WW1 Third-Person Rifle Combat Animations (Implemented 2026-12-28; Look-Dev/P0 Clips, Not Wired Into Mission Runtime)

- **Committed project-owned clips:** `game/assets/ww1/animations/ww1_rifle_combat_library.res` — Godot 4.8 retained `AnimationLibrary`, 1,257,786 bytes (1.20 MiB; pack 2.527/15 MiB with the existing 25-clip library), 20 clips (10 groups, SMLE + `_g98` variants) × 56 tracks (53 bone rotations + pelvis position + `WeaponAttach` position/rotation), 46,872 keys, 30 fps, events as markers; existing `ww1_animation_library.res`/`manifest.json`/`PROVENANCE.md`/`LICENSE.txt` untouched. Clips: `rifle_aim_idle`, `rifle_aim_crouch`, `rifle_aim_walk`, `rifle_aim_jog`, `rifle_fire_recoil`, `rifle_bolt_cycle` (0.72 s), `rifle_reload_smle` (2.45 s), `rifle_reload_g98` (2.62 s), `rifle_hit_flinch`, `rifle_bayonet_thrust` (P1), `rifle_death_fall` (P1) plus G98 variants. Arms/fingers/weapon attach are baked from `grip_poses.json` v3 `weapon_fit` on the British/German 53-bone rigs; right-hand bolt/magazine/clip manipulation follows real sockets/part pivots; lower body for aim walk/jog and collapse base for death come from committed CC0 UAL clips; events and parts come from `WW1ActionTimeline` snapshots. `rifle_combat_manifest.json` + `RIFLE_COMBAT_PROVENANCE.md` + `RIFLE_COMBAT_LICENSE.txt` (CC0-1.0, no external downloads) record clip/event/part/attach contract (including the +90°/-90° Y `WeaponAttach` mount offset that keeps quaternion blending away from the `w=0` hemisphere boundary).
- **Pipeline:** `tools/ww1_anim/author_rifle_combat.gd` (Godot headless pose solver -> temp JSON), `build_rifle_combat_library.gd` (AnimationLibrary compiler), `build_rifle_combat_manifest.py` (stdlib deterministic manifest/provenance/hash builder). No Blender scene needed; no runtime deps added.
- **Lab/probe:** `lookdev/rifle_anim_lab/` (`rifle_anim_lab.tscn`, `rifle_anim_lab.gd`, `rifle_anim_actor.gd`, `render_sheets.gd`) drives a real `AnimationTree` (BlendSpace1D aim idle/walk/jog + crouch Blend2 + one swap-animation OneShot action slot) on British/German LOD0/LOD1 rigs with attached SMLE/G98 GLBs, manifest part props/events, trench-range kit world and Forward+ renders. Headless validation: 531 checks, 0 errors; CPU median 8 LOD1 actors 317.1 µs/frame (39.6 µs/actor), 24 LOD2 actors 743.3 µs/frame (31.0 µs/actor), ~7.5-10× lower than the old `anim_drill` GDScript IK overlay with no per-frame IK for these clips. 67 stills each at 1920x1080/1600x900 + 7 contact sheets (2560x1440) under `C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\anim_authoring\final\` (outside repo). Docs: `docs/lookdev/RIFLE_COMBAT_ANIMATIONS.md`.
- **Tests:** new `tests/unit/ww1_rifle_anim_test.gd` (4) and `game/tests/unit/tools/test_ww1_rifle_anim.py` (4). Honest gaps: not wired into mission scene/AI/UI and old `anim_drill` overlay untouched; no grenade/underhand/sprint-carry/low-ready/crouch-walk/prone/trench-peek/raise-lower/directional-death clips; fingers use baked grip/relaxed/closed presets (no per-digit contact IK); cross-faction playback is structurally shared but exact fit authored per faction/weapon pair; lab-only skinning workaround leaves rear-view back cut; parts are manifest-driven (props primitive). Gate 2/3 sign-off pending.

## Multi-Era Architecture Contract & Foundations (Adopted/Seeded 2026-12-28; Shared-Component Migration Pending)

## Multi-Era Architecture Contract & Foundations (Adopted/Seeded 2026-12-28; Mission Flow/Loading/Result/Contract-Side Seams Wired; Remaining Migration Pending)

- **User direction:** Janus is a contracted specialist company taking contracts
  across places and times; **WW1 is the first era, not the only era**. New eras
  must be data/asset packs sharing the company, UI shell, flow, save/economy,
  contracts, mission-runtime registry and theme system.
- **Canonical docs:** `docs/design/MULTI_ERA_ARCHITECTURE.md` (core concepts:
  Company, Era Profile/Theme/Copy/Content Pack, Contract descriptor, Mission
  Runtime kind/registry, MissionResult schema, LoadingPlan, audio profile/
  asset provenance, save v3->v4 evolution, shared UI/map-renderer strategy,
  do/don't rules, file-by-file migration plan and WW1-owned list) and
  `docs/design/MULTI_ERA_DROP_IN_GUIDE.md` (drop-in checklist, profile
  template, synthetic fixture usage). `docs/design/ww1_standards.json` carries
  a `multi_era` block validated by `tools/validate_standards.py`; both docs
  are required by `tools/check_architecture.py` and linked from `AGENTS.md`.
- **Profile registry + WW1 profile (implemented):** `game/data/era_profiles.json`
  (`janus-era-profiles-v1`, default `ww1`) contains the active `ww1` profile:
  world/period/region, copy tokens (incl. flow pause/loading-kicker tokens),
  theme id/backdrop/emblem/glyph set/`trench_sector` map renderer/era badge/
  audio bed, 30 palette color tokens, 6 font sizes, 14 semantic glyphs,
  British/German side labels/colors/factions/default side, content catalog
  paths + asset roots/manifests/provenance, map metadata, audio manifest/
  schema/runtime module/bus profile, runtime kind `trench` -> `res://game/src/
  ui/trench_mission.tscn` with assault/defense mapping + mission id list +
  `flow_scene` (`mission_flow.tscn`) + expanded preload manifest (WW1 content,
  shaders, audio, pocket/terrain/characters/weapons/animations/manifests),
  save metadata (expected schema 3, hard-reset-below 3, global fields) and
  legacy fallback mission scene. Validated by `tools/validate_content.py`
  (schema + catalog/asset-root/audio manifest existence + era match against
  `eras.json`).
- **Python profile/registry helpers (implemented, stdlib only):**
  `game/src/content/era_profiles.py` - `validate_era_profile(s)`/
  `load_era_profiles`, `EraRegistry` (profile/theme/copy/factions/sides/map/
  catalog path/asset root/audio/save/preload getters, `resolve` with explicit
  unknown-era errors or fallback, `resolve_mission` runtime-kind resolution:
  explicit -> mission `runtime_kind` -> mission override -> mission kind map ->
  default kind, `resolve_contract` -> `janus-contract-descriptor-v1`,
  `build_loading_plan` -> `janus-loading-plan-v1`), `resolve_game_path`.
- **GDScript profile/registry/theme helpers (implemented):**
  `game/src/rules/era_profile.gd` (`EraProfile`: schema validation with error
  list, typed accessors, mission runtime kind/scene resolution),
  `game/src/rules/era_registry.gd` (`EraRegistry`: `from_path`/`from_dict`/
  `fallback`, validation errors, unknown-era/fallback resolution, mission/
  contract/loading-plan descriptors, `resolve_game_path`; missing/invalid file
  installs a neutral fallback profile), `game/src/rules/era_context.gd`
  (`EraContext`: cached registry accessor used by flow/loading/contract/result
  helpers + test-only registry override), `game/src/ui/era_theme_tokens.gd`
  (`EraThemeTokens`: parse palette/fonts/glyphs/labels from profile, per-token
  fallbacks with `missing_tokens`, `color`/`font_size`/`glyph`/`label_text`/
  `label_tags`, `apply_to_theme`/`build_theme`).
- **Wired by `ww1/mission-flow` now:** `LoadingRules` consumes profile preload
  manifest + `EraRegistry.build_loading_plan`/mission runtime resolution;
  `MissionRuntimeRegistry` resolves runtime/flow/legacy-LAN scenes from profile
  data; generic `mission_flow.tscn/.gd` passes the resolved contract
  descriptor, mission definition, loading plan, seed and host options via
  `configure_runtime(options)`; `MissionFlowRules` normalizes runtime results
  to `janus-mission-result-v1` and applies objectives/rewards/permadeath/
  journal/save to `GameState`; `ContractRules` side labels/shorts/colours/
  factions/offering sides and `ContentService.active_era_profile()`/roles/
  sector/identity catalog paths use `EraContext`/`EraRegistry`; loading screen,
  pause overlay and Results side fallback read profile copy/theme/side data.
  The shared synthetic `test_1918_front` fixture proves these seams with a
  different era.
- **Not yet migrated (documented in the architecture doc table):** shared UI
  (`hub.gd`/`tactical_map.gd`/`ui_theme.gd`/`boot.gd`/settings/profile/
  onboarding/backdrop/emblem/glyphs/StoryCopy/StrategicMapRules), Python core
  contract offering defaults/identity/`ContentService` active top-level
  catalogs/`SessionNet` payloads/audio provider, era/time selector + cross-era
  company roster/kit UX, map renderer registry, save schema v4 (`active_era_id`
  + global company vs `eras.<id>` buckets, non-destructive v3->v4 migration),
  WW1 flat data/assets move to `game/data/eras/ww1` + `game/assets/eras/ww1`,
  deletion of `legacy_ww2_*`/legacy mission scene, and a static guard against
  new hardcoded era ids in shared components.
- **Verification (2026-12-28, branch `ww1/multi-era-architecture` base merged
  into `ww1/mission-flow`):** profile/registry/theme tests and synthetic
  `test_1918_front` fixture pass; mission-flow wiring/loading/result tests and
  headless flow probe pass (full verification counts in the mission-flow
  sections/top verification notes).

## WW1 UI Re-Theme, Trench Sector Map & Preview Assets (Implemented 2026-12-28; Trench Mission Runtime Wired Into Normal Flow)

- **Story/copy & vocabulary:** `StoryCopy` and active screen labels/settings/profile/
  onboarding/loading/results/menu copy are WW1 Somme/Ancre 1916, Janus contracted
  specialist section, British/German sides and short atmospheric cues (no WWII/
  Normandy/Cotentin/1944 references in active UI scripts); onboarding/Field Manual
  keeps concise steps and all existing flows; profile surfaces the local save v3
  hard-reset notice/"SAVE V3" note and new-profile confirm text names the fresh v3
  WW1 profile.
- **Trench-sector Orders map:** `StrategicMapRules` now carries the
  `ancre_trois_tilleuls`/`juniper_pocket` trench map data (British/German front and
  support lines, No Man's Land band, communication trenches, wire belts, sunken road,
  crater marks, sector landmarks Ferme des Trois Tilleuls, Flooded Crater Basin,
  Strongpoint Pillbox, Ruined Mill/Château, Aid Post Dugout, Shattered Orchard, Lone
  Pollard Willow, side-aware pin positions). `TacticalMap` replaces the Cotentin
  coastline with a custom-drawn blueprint trench map (opposing lines, NML hatching/
  craters, landmarks/icons, sparse labels, British circular/German diamond side
  markers, side-coloured pins, legend). Contracts show a side chip/badge and card side
  text (`BRITISH`/`GERMAN`) with distinct side colours; hidden risk/reward/lock-in
  invariants remain.
- **Hub/side flows:** tabs/flow labels are `DEPLOY / SECTION / RECRUIT / ORDERS / KIT /
  LAN`; role chips/details read roles from `roles_ww1.json` via
  `ContentService.role_label_for_class` (Rifleman/Bomber/Sniper/Signaller-Bearer),
  class weapons/kits resolve per side from role data (SMLE/Gewehr 98, Webley/Luger),
  and the German contract armory/loading/results/lobby previews/weapon follow the
  contract side. Roster/mercenary/recruit generations keep origin-coherent
  Brodie/Brodie-netted + khaki/sand/field-brown for British/Commonwealth origins and
  Stahlhelm/Stahlhelm-netted + feldgrau/slate/field-brown for German origins (Python
  + GDScript parity).
- **WW1 preview assets:** new `WW1CharacterLibrary` runtime-loads the committed
  `game/assets/ww1/characters/{british,german}/*_rifleman_lod0/lod1.glb` (embedded PBR
  textures, 53-bone rig, cached GLTFDocument scenes, no `.import` dependency) and
  `game/assets/ww1/weapons/{smle_no1_mk3,gewehr_98}/*_lod0.glb` + `grip_poses.json`;
  new production `WW1SoldierPoser` adapts the look-dev pose/fit helper.
  `MercenaryModelPreview` uses WW1 soldiers in Boot/Deploy/Section/Recruit/Lobby/
  Results/Kit (full previews LOD0, compact cards LOD1), holds a relaxed static
  unarmed showroom pose, supports explicit contract-side override, and Kit opts into
  holding the side rifle (SMLE/G98) with fitted arm/finger poses. Primitive/modular
  fallback remains when assets are disabled/missing; previews stay static `UPDATE_ONCE`,
  disabled on hidden tabs, and don't run per-frame idle processing.
- **Backdrop/emblem/glyphs:** `CommandBackdrop` is now a faint Ancre sector trench-map
  operations table (front/support lines, NML, craters/sunken road/landmarks, lamp
  pools, paper grain, compass/emblem/vignette); `CommandEmblem` is a brass
  operations-compass motif; `CommandGlyph` adds Brodie/Brodie-netted/Stahlhelm/
  Stahlhelm-netted, trench, crater, pillbox, ruin, aid-post, barbed-wire and dugout
  glyphs; `UITheme.make_glyph`/helmet/gear mappings updated. `MercenaryPortrait`
  draws WW1 Brodie/Stahlhelm and WW1 gear markers.
- **Visual verification:** Forward+ probes captured outside the repo at 1600x900 and
  1920x1080 for Boot, all six Command tabs (including British and German Orders/Kit),
  Loading, Results (British/German), Settings, Profile, Lobby/LAN and Onboarding under
  `C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\ui_ww1\` with contact
  sheets; inspection found coherent muted khaki–feldgrau–mud/overcast operations-table
  and readable text within budgets.
- **Tests:** new `tests/unit/ww1_ui_theme_test.gd` (catalogue/paths/fallback, side
  badges/colours/markers, trench map labels/landmarks, preview binding/LOD/armed
  rifle, active-script copy isolation, identity coherence, hard-reset v3 notice);
  updated `strategic_map_test.gd`, `mercenary_model_preview_test.gd`,
  `character_materials_test.gd`, `ui_polish_test.gd`, `ui_screens_revamp_test.gd`,
  `loading_screen_test.gd`, `onboarding_help_test.gd`, `profile_diagnostics_test.gd`,
  `mercenary_visuals_test.gd`, `save_service_test.gd`, Python `test_ui_integration.py`,
  `test_identity.py`, `test_release_docs.py`; `python tools/dev.py verify/test/coverage`
  and Godot suite pass (counts in the verification note below). The WW1 trench
  mission runtime and normal solo flow wiring are now implemented (see above);
  WW1 co-op replication, manual interactive/listening/2-PC LAN QA, external
  Gate 1 review and Gates 1-5 sign-off remain pending. Legacy mission scene and
  `legacy_ww2_*` files are intentionally retained for the ENet LAN co-op path
  and legacy tests until later cleanup.

## WW1 Active Content, Contracts, Identity & Save v3 Pivot (Implemented 2026-12-28; Trench Mission Runtime Wired Into Solo Flow)

- **Active WW1 catalogs/data:** top-level `game/data/{eras,weapons,enemies,maps,missions}.json`
  are now active WW1 data (single `ww1` era; British Commonwealth vs German
  Empire; Somme/Ancre September 1916; overcast dawn/mud-rain/mist weather and
  dawn/day/dusk/night time presets; 10-weapon roster `smle_no1_mk3`,
  `gewehr_98`, `webley_mk6`, `luger_p08`, `lewis_gun`, `mg08_15`, `mills_no5`,
  `stielhandgranate_m1917`, `pattern_1907_bayonet`, `trench_club` with
  action-consistent reloads/reserves/fire modes/ballistics and per-side/role
  tags; 8 enemy archetypes = 4 role kits for each side; active shared
  `ancre_trois_tilleuls` map + `juniper_pocket` site; two side-selectable WW1
  order records `ww1_over_the_top` (assault) and `ww1_stand_to` (defense) with
  per-side enemy pools and optional objective indices). `game/data/ww1/` adds
  strict-validated `roles_ww1.json` (4 roles mapped to existing class slots
  `rifleman->vanguard`, `bomber->specialist`, `sniper->marksman`,
  `signaller->support`, per-side kits/primaries, signaller-only revive),
  `identity_ww1.json` (WW1 origins/callsigns/khaki/feldgrau palettes/Brodie/
  Stahlhelm/role gear/model variants), `missions_ww1.json` and
  `sector_ancre_juniper.json`. Strict loaders/validators extended
  (`validate_ww1_active_orders`, identity validation, role/class/kit
  validation, shared-sector order binding, throwable/melee ammo rules); WW2
  catalogs moved to temporary `game/data/legacy_ww2_*.json` because the legacy
  `mission.gd` scene (retained for the existing ENet LAN co-op path and its
  tests/probes until WW1 co-op replication lands) still references them through
  `ContentService` fallbacks (validated by `load_legacy_ww2_content()`; delete
  with the legacy scene).
- **Side-selectable contracts:** Python `ContractOption`/`generate_offering`
  and GDScript `ContractData`/`ContractRules`/`GameState.new_contracts` carry
  `player_side` (British/German), default era `ww1`, deterministic side mix for
  multi-option offerings, both-side single-mission offerings, revealed side
  info, and side-aware enemy/opponent pools; `GameState` journals `player_side`,
  `SessionNet` protocol is bumped to v3 and carries `mission_id`/`player_side`
  in contract/start payload; hub/lobby contract panels show side, armory class
  weapons are side-aware, map pins/date/region and story copy are Somme/Ancre
  September 1916, and hidden risk/reward/lock-in/roster/permadeath invariants
  are preserved.
- **WW1 identity:** Python/GDScript identity tables updated to `ORIGIN_ERAS=["ww1"]`
  with 16 British/Commonwealth + German origins, period palettes (`khaki`,
  `feldgrau`, etc.), Brodie/Stahlhelm (netted) helmets, role gear variants and
  `rifleman_1916`/`sniper_1916`/`signaller_1916`/`bomber_1916` model variants;
  legacy invalid fields deterministically refill; `identity_ww1.json` mirrors
  runtime tables. Runtime character GLBs from the legacy shared pool remain a
  temporary fallback until the WW1 character runtime stream lands.
- **Save schema v3 + hard reset:** Python `platform_services/save.py` and
  GDScript `app/save_service.gd` use `SCHEMA_VERSION=3`, fresh
  `era_pref="ww1"` profiles and strict v3 validation; loading a valid v2 save
  clears the v2 save, all v2 backups and deployment journal, writes/returns a
  fresh v3 default profile (settings reset to defaults; documented in
  `SAVE_SYSTEM.md`), and v2 backups are skipped by recovery. V3 backup rotation/
  recovery, local journals/diagnostics and atomic writes remain intact. GameState
  fallback profiles/sync use v3/ww1.
- **Active-era services/state:** `ContentService` reads active WW1 catalogs
  (legacy id fallback for the legacy mission scene) and era-profile content
  paths, `GameState` defaults to era-profile contracts/era/journal sides,
  `net_smoke_driver` drives `ww1_over_the_top`/`ww1_stand_to` mission data,
  `LoadingRules` builds its plan/routing from era profile + mission runtime
  data, `mission_flow.tscn/.gd` hosts the configured runtime, and `mission.gd`
  compiles/runs as the legacy LAN/test scene with compatibility edits (side/
  era-aware weapon lookup, WW1 gear/helmet attachments). Multi-era UI
  tokenization/catalogs/save remain deferred to the parallel multi-era stream.
- **Verification (2026-12-28, current `ww1/mission-flow` branch: main
  `dc996d9` multi-era foundations + `ww1/trench-runtime` polish `52116ef` +
  mission-flow wiring merged):** headless Godot 4.8 import (`--import --quit`)
  PASS; `python tools/dev.py verify` PASS (repository guardrails; content
  validation `eras=1, weapons=10, enemies=8, maps=1, missions=2`; multi-era
  profile validation `profiles=1, default=ww1`; WW1 content
  `sector=juniper_pocket, nodes=18, wires=4, roles=4, weapons=10, missions=2,
  origins=16`; legacy migration `maps=1, missions=4`; active order binding
  `missions=2, map=ancre_trois_tilleuls`; environment assets; next-era
  standards `era=ww1, spikes=7, gates=6`; WW1 performance budgets
  `terrain_tris=129318, terrain_render_tris=142882, shader_fetches=8,
  kit_modules=42, weapon_lods=9, character_lods=8, baseline_stations=8`);
  `python tools/dev.py test` **1336 passed / 1 skipped** (env-gated full
  pocket rebuild) in 331.87 s; branch coverage gate PASS at **97.38%**
  (`content/era_profiles.py` 100.00%); `python tools/dev.py godot-test`
  **544 passed / 0 failed / 71 files** (includes `mission_flow_test.gd` 5,
  `era_profiles_test.gd` 3, `era_theme_tokens_test.gd` 4,
  `ww1_trench_mission_test.gd` 9; pre-existing exit-time Dummy RID warnings in
  full suite); deterministic multiplayer harness 5/5 PASS; ENet headless
  lobby + mission smokes PASS (`ww1_over_the_top` / `ww1_stand_to`, legacy
  mission scene path); `lookdev/trench_runtime/mission_flow_probe.gd` PASS
  2/2 real-runtime flow cases (`ok=true cases=2 errors=0`); direct trench
  polish probes (`mission_smoke_probe`/`gameplay`/`soak`) and visual/perf
  evidence recorded in `docs/lookdev/TRENCH_MISSION.md`; pocket/terrain
  verify byte-identical PASS; audio manifest (65 events / 213 CC0 assets),
  weapons, WW1 characters, trench kit (42 modules), parity fixtures
  `--check`, next-era standards and perf-budget validators PASS; extracted
  GLB texture side-files/`.import` files cleaned from the worktree. Manual
  interactive/listening/2-PC LAN QA, WW1 co-op replication, external review
  and Gate 1-5 sign-off remain pending.

## Next-Era (WW1) Juniper Trench 256 m Pocket World (Implemented and merged 2026-12-28; Look-Dev/Pocket Evidence Only, Gates Not Signed Off)

- **Compiled pocket:** a deterministic pure-Python compiler
  (`tools/ww1_art/pocket_field.py`, `pocket_layout.py`, `build_pocket.py`,
  `verify_pocket.py`) builds a 256 m frontage x 320 m depth playable pocket
  inside `ancre_trois_tilleuls` (pocket local coordinates match
  `sector_ancre_juniper.json` node positions; British line at z=+90 facing -Z,
  German line at z=-90 facing +Z; exact 180-degree symmetry
  `(x, y, z) -> (-x, y, -z)`). Committed output under
  `game/assets/ww1/pocket/`: 513x641 16-bit 0.5 m heightfield, 512x640 hero/extra
  baked splat maps, 20-chunk 1.28 m terrain mesh (94,320 tris), 109,418-tri
  corridor strip (strip rows + 14 fine 0.25 m junction patches + 2,606-tri
  front-facing gap fill + 2,824-tri steep wall backfaces over terrain hole
  cells), 9,700-tri shadow
  proxy, 3,016-tri outer apron, 7,838-tri water mesh (basin, 20 flooded craters,
  14 sumps; ~504 m2), 391-sample runtime parity fixtures and metadata. Render
  terrain total 206,754 tris (<=300k cap; body terrain 94,320 <=150k typical);
  shadow estimate 238,236 tris (<=250k).
- **Reused terrain stack:** shared 128 m terrain assets/HDRI under
  `game/assets/ww1/terrain/` and the opaque 8-fetch
  `game/shaders/ww1/terrain_ww1.gdshader`, extended backward-compatibly with
  rectangular `patch_min` / `patch_extent` / `patch_half_extent` bounds and an
  optional `specular_scale` wet-glare control (defaults preserve prior look-dev
  behaviour).
- **Trench network and landmarks:** 18 mirrored polylines (1,215.6 m
  centreline): front lines with fire bays/traverses/strongpoints, support
  lines, communication trenches, listening saps and dugout spurs; measured bay
  depth median 2.19 m (2.14-2.39), floor width median 1.18 m (min 1.12), fire
  step max 0.30 m (<=0.34), traverse spacing median 6.57 m, comm depth 2.13 m /
  floor 1.20 m; sunken road, farm and mill cellars, flooded basin at
  (-70, -10), 164 craters (27 lane, 112 scatter, 55 flooded), exact symmetric
  8.4 m wire gaps at (58, 60) / (-58, -60), and anchored landmarks (ruined
  farm, mill, pillbox strongpoint, basin, orchard, graveyard, lone tree, sunken
  road, aid post, listening post).
- **Runtime sampler/collision helper:** `game/src/rules/ww1_terrain_field.gd`
  (`WW1TerrainField`): bilinear 0.5 m heightfield, exact chunk triangulation
  height, exact max strip triangle height, ground preference and source,
  normals/slope/floor info, 0.4 m capsule / 0.35 m floor snap / 46 degree
  standability, per-chunk heightmap builder and mirror helpers. Committed
  fixtures match Python within 5e-6 m height/terrain/strip/ground and 0.0005
  degree slope.
- **Deterministic kit layout:** `pocket_layout.py` writes
  `game/assets/ww1/pocket/pocket_kit.json`: 1,237 instances (489 British + 489
  German + 259 neutral) using 40 of the 42 existing trench-kit module types,
  581,862 LOD0 tris, 269,758 selected shadow tris, exact 180-degree
  British/German position/basis twins, 44 anchors plus 18 traversal anchors
  (12 ladder, 6 vault) validated against `core.ww1_movement`; grounding worst
  float 0.335 m / bury -1.12 m; 2,410 walk-corridor samples with zero capsule
  or clearance violations; wire-gap crossing lane, sunken road and cellar
  entry/floor walkability checks pass. Includes trench dressing, sandbags,
  wire belts, duckboards, revetments, fire-step boards, ladders, ruins,
  orchard, graveyard, lone tree, pillbox emplacement, aid post, basin wreckage
  and crater debris.
- **Runnable Godot loader and lab:** `game/src/ui/ww1_pocket_world.gd`
  (`WW1PocketWorld`, reusable `Node3D`) asynchronously builds the overcast
  lighting/sky/fog/ACES environment, terrain chunks, strip, shadow proxy,
  apron, water and per-module MultiMesh kit (shared 9-material ORM palette;
  uncompressed runtime texture path default) across frames with staged timing
  stats. Lab scene `lookdev/pocket_world/pocket_world_lab.tscn`/`.gd` provides
  `--shot` / `--shots` / `--bench` modes and 7 fixed stations
  (`allied_front_inside`, `allied_firestep_nml`, `nml_crossing`,
  `german_strongpoint`, `flooded_basin`, `aid_post_support`, `overview`);
  local GTX 1070 Ti Forward+ warm load ~1.72-1.85 s in final benches
  (1.76-2.13 s across runs; <=4 s target), max step ~0.45-0.49 s; final
  1920x1080 + 1600x900 renders and 150-frame benches are
  temp artifacts outside the repo and are summarized in
  `docs/lookdev/POCKET_WORLD.md`.
- **Tests/validation:** `game/tests/unit/tools/test_ww1_pocket.py` and
  `tests/unit/ww1_terrain_field_test.gd` cover static spec/budget validation,
  network/crater symmetry, field/fixture parity, capsule floors, chunk
  heightmap, deterministic kit rebuild to exact committed bytes, side
  symmetry, walk coverage, world/lab resource contract and env-gated full
  byte-identical rebuild; `python tools/ww1_art/verify_pocket.py` (including
  deterministic byte-identical rebuild) passes. The pocket world now backs the
  WW1 trench mission runtime wired into the normal solo flow (terrain/world/
  character/weapon/audio runtime integration via `trench_mission`), but this
  remains look-dev/vertical-slice evidence rather than a passed Gate 1:
  external blind/manual review, interactive playtest QA and Gates 1-5 sign-off
  remain pending.

## Next-Era (WW1) Pivot Standards & Spike Phase (Adopted 2026-12-27; Implementation Not Started)

- **Standards adopted:** seven parallel feasibility spikes (`docs/spikes/`,
  indexed in `docs/spikes/README.md`) drove a standards reset for the next era:
  WW1 Western Front 1916 Somme/Ancre sector, British/Commonwealth vs German
  Empire, trench warfare. Active content catalogs, contracts, identity, story
  copy and save v3 have since pivoted to WW1 (#176, section above); the active
  UI re-theme, compiled pocket world, WW1 trench mission runtime and normal
  solo flow wiring are now implemented (sections above), while the legacy WW2
  mission scene/world remains only as the ENet LAN co-op / test path. A
  standalone WW1 audio foundation (213 CC0 assets, manifest, validator) and
  runtime module (`WW1AudioRuntime`) exist and are wired into the trench
  mission runtime/Feel Lab (manual listening QA pending); see the WW1 audio
  section below.
- **Consolidation on integration branch (2026-12-28, not merged to `main`,
  Gate 1 not fully signed off):** the core/parity (with `ww1/feel-lab` and
  initial integrated-bay snapshot `d877017`), audio runtime, animation library,
  perf-gate and final `lookdev/integrated-bay` (`bc52ad6`, merged `b6680a8`;
  final character polish `40eaf3e`, restaged bay v2, `final_v2` renders/
  diagnostics/sheets/bench) streams are merged and verified on local branch
  `ww1/main-integration`; see `docs/context/WW1_CONSOLIDATION_STATUS.md` for
  merge SHAs, verification results and pending work. Final_v2 visual direction
  was reviewed and accepted by the agent acting on the user's delegated review
  for progression, while external blind 3-reviewer/manual QA review, full
  Gate 1 sign-off and Gates 2-5 remain pending, as do the WW1
  runtime/mission/UI/era pivot.
- **Canonical docs:** `docs/design/NEXT_ERA_CARRYOVER.md` (what carries
  forward: invariants, deterministic Python/GDScript rules/parity, host
  authority, local saves, roster/XP/contracts, UI shell, tests/release tooling;
  what retires/deletes: WW2 POIs/chains/camps, procedural hero art, 24-bone
  character GLBs, procedural gun OBJs, generated synthetic audio, 16 m terrain
  overlays; hard-reset v3 fresh-profile policy; Gate 0 decisions recorded
  2026-12-27: British/Commonwealth anchor with shared map reusable from either
  side (contracts accepted from British or German side), in-house Blender-first
  grounded-realistic pipeline, heavy simulation movement/stamina, solo-viable,
  2-mission Juniper Trench slice, delete WW2 content, gas deferred),
  `docs/design/WW1_QUALITY_STANDARDS.md` (approach rules plus performance,
  terrain/trench, character, weapon, animation, audio and licensing/LOD
  standards), `docs/design/WW1_VERTICAL_SLICE.md` (`Ancre / Trois Tilleuls`
  1024 m sector + `Juniper Trench` 256 m pocket, two missions, four roles,
  Look-Dev/Feel Labs, build order, gates 0-5) and
  `docs/design/ww1_standards.json` (canonical numeric budgets).
- **Executable guard:** `tools/validate_standards.py` validates the manifest,
  frame/render/terrain/character/weapon/animation/audio/licensing consistency,
  required spike reports, required docs and `AGENTS.md` links;
  `python tools/dev.py verify` runs it and `docs/design/ww1_standards.json` is
  required by `tools/check_architecture.py`. Tests:
  `game/tests/unit/tools/test_next_era_standards.py`.
- **Evidence:** spike reports carry local measurements (terrain probe
  7.8-12.3 ms; current build 1080p staging ~38-47 ms due mainly to 299
  transparent ground overlays; MPFB2 base 35.7k tris/53 bones vs 300k-triangle
  24-bone GLBs; MPFB WW1 blockout 57k tris/23 materials; AnimationTree ~20x
  cheaper than GDScript bone sampling; 52 generated 22 kHz WAVs analysed as
  synthetic).
- **Gate 1 look-dev streams (merged to local integration branch, not merged to main; delegated visual direction accepted for progression, full Gate 1 sign-off pending):**
  `docs/lookdev/TERRAIN_TRENCH_LAB.md` (compiled 128 m terrain + overcast
  look-dev lab, plus terrain polish pass: single-chart projection/clay wall
  source/512 detail normal LUT/eroded craters/haze horizon/seam fixes),
  `TRENCH_KIT_LAB.md` (42-module trench kit + polish pass, debris scatter
  modules), `CHARACTERS_LAB.md` (British/German LOD0-2 + 9,079-tri two-arm FP
  arms; `grip_poses.json` v3 `weapon_fit` for SMLE/G98 right+left hands with
  thumb-up/palm-inward/index-on-trigger metrics and solved finger poses,
  applied by `soldier_poser.gd` (`apply_weapon_fit_arm`, `attached_point`,
  `fp_model_xf`/`fp_weapon_form`/`apply_fp_grips`); sculpted hands/nails, 2K
  skin maps, FP hand+sleeve atlases, distinct faces, helmet net/scrim,
  gear/boot detail, fixed German canister layout, 1K gear maps),
  `WEAPONS_LAB.md` (SMLE, Gewehr 98, Mills No.5) and `INTEGRATED_BAY.md`
  (all four streams + polish branches merged in `lookdev/integrated_bay/`:
  terrain `8fa66e4`, kit `87d27bd`, characters `40eaf3e` incl `4f0e7cc`;
  final integration merge `a9c4000`, merged into `ww1/main-integration` as
  `bc52ad6`/`b6680a8`; restaged 100-instance bay with 3-course sandbag
  platform, strongpoint pulled to ~24 m, 11 `debris_scatter_a/b`, 5 Mills,
  full-length crossed SMLE/G98; eye-mounted shoulder/cheek-weld aiming stance
  with head_roll + `weapon_fit` v3 thumb-up/palm-inward/trigger-pad grips for
  all five soldiers and two-arm FP arms/sleeves with 2K hand/sleeve atlases;
  lab-only gear-weight / uniform bridge-face skinning workaround; 8 stations,
  25 hand/arm/FP diagnostics, contact sheets and 150-frame 1080p bench outside
  the repo: 4.67-8.64 ms avg, video 660.6 MB / texture 586.0 MB, all LOD0;
  perf_probe `--compare` PASS on the merged v2 assets at clean commit
  `b6680a8`). **Review status:** final_v2 renders/diagnostics/sheets were
  reviewed by the agent acting on the user's delegated review and the visual
  direction was accepted for progression (thumb-up/palm-inward trigger hand,
  shoulder/cheek-aligned aim, natural two-arm FP sleeves/hands, skinning
  stretch fix, coherent sandbags/wire/terrain/revetments); external blind
  3-reviewer/manual QA review, upstream skinning fixes, authored animation/
  AnimationTree timing, VRAM-compressed assets and full gameplay-scene
  integration remain pending, so **Gate 1 is not fully signed off**. Gate 1
  final sign-off, the Look-Dev Lab gate decision and Gates 2-5 implementation
  remain pending. The active WW1 content/data/contracts/identity/save-v3 pivot
  (#176) is implemented and preserved on merged `main`, but the WW1 trench
  mission scene/world runtime, atmospheric UI re-theme and gameplay audio
  integration were pending at that gate snapshot; they are now implemented in
  later sections (WW1 trench mission runtime wired into normal solo flow via
  `mission_flow`, active UI re-theme, `WW1AudioRuntime` wired into the trench
  runtime/Feel Lab; manual QA/Gate sign-off still pending).
- **Gate 3 Rifle Feel Lab foundation + audio/manipulation/drill update (foundation merged via
  `ww1/core-gdscript-parity`; audio/manipulation/drill update merged onto main
  `8a0a9fd` via `ww1/feel-audio-merge` from `ww1/feel-audio-integration`
  `086ed2c`; not Gate 3 sign-off):** `docs/lookdev/RIFLE_FEEL_LAB.md` and
  `docs/lookdev/FEEL_AUDIO_ANIMATION.md` -
  `game/src/rules/ww1_action_timeline.gd` pure deterministic heavy-sim
  timelines/events for SMLE No.1 MkIII and Gewehr 98 (ADS raise/lower 0.36/0.29 s,
  sprint gates, sprint-out-to-fire 0.40 s, 0.72 s bolt cycle, SMLE 2.45 s
  detachable-magazine reload, G98 2.62 s stripper-clip reload, interrupt
  windows, 0.18 s input buffer, bayonet/grenade timings, FX/audio cue names),
  plus `lookdev/feel_lab/` isolated Forward+ scene/rig with runtime GLB+texture
  load, grip-pose FP arms IK, weapon part animation (bolt/trigger/mag/clip),
  calibrated mesh-anchor ADS sight alignment/lock and sightline check,
  forward-pointing hip/sprint pose, camera feel stack
  (`CameraPivot -> RecoilPivot -> FeelPivot -> Camera`, `ViewMotionRules`,
  `CombatBallistics`, landing/crouch), pooled flash/3-puff smoke/casing FX,
  and (2026-12-28 update) real `WW1AudioRuntime` playback through
  `lookdev/feel_lab/feel_audio.gd` (canonical manifest, 213/213 CC0 assets
  preloaded, camera listener, bus graph/Master limiter + soft-mix trims/LPF/
  compressors verified, fire close+tail layers, bolt/casing/mag/clip/dry-fire/
  landing/footstep/gear foley events dispatched deterministically with
  cooldown thinning; manual listening QA still pending), procedural right-hand
  bolt handle grip/lift/back/forward/lock and
  SMLE mag fresh-prop / G98 stripper-clip manipulation with left-hand fore-end
  support, deterministic telemetry fixtures (`lookdev/feel_lab/telemetry/`,
  **124 checks per weapon**, 0 failed, byte-identical reruns) and outside-repo
  1600x900/1920x1080 renders for **22 states x 2 weapons (44 PNGs/res)** plus
  contact/closeup sheets. Also an isolated third-person prototype
  `lookdev/anim_drill/` (British/German LOD actors on
  `ww1_animation_library.res` via `AnimationTree` locomotion+crouch blend and
  `SoldierPoser` two-handed `weapon_fit` overlay IK in a trench-kit squad
  range; 37 headless checks, 17 renders/res, measured 8-actor ~2.33-2.56 ms /
  24-actor ~7.35-7.45 ms per frame -- over the <=1 ms animation+IK budget).
  Tests: `tests/unit/ww1_action_timeline_test.gd` (11),
  `tests/unit/ww1_feel_lab_fixture_test.gd` (4),
  `tests/unit/ww1_feel_audio_integration_test.gd` (2),
  `tests/unit/ww1_feel_manip_runtime_test.gd` (1),
  `tests/unit/ww1_anim_drill_test.gd` (1). The active WW1 content pivot
  (`game/data` active WW1 catalogs, side-selectable contracts, story copy, UI,
  `GameState`, save v3) is unchanged by this look-dev work; the lab uses WW1
  weapon ids/assets and its rig/audio bridge is reused by the trench runtime
  player (Gate 3 sign-off still pending). Remaining Gate 3
  blockers: authored clips/`AnimationTree`/`SkeletonModifier3D` migration for
  the FP Feel Lab, per-digit hand IK/FP arms art rework, authored two-handed
  rifle/aim/bolt/reload clips and events for third-person actors (free UAL
  Standard has none), production IK performance budget, manual
  listening/visual QA and Gate 3 sign-off.
- **WW1 animation library foundation (implemented, look-dev only, branch
  `ww1/animation-library`, not Gate 1/2/3 sign-off):** free CC0 Quaternius
  Universal Animation Library 1 + 2 Standard packs (43 + 43 source clips,
  pinned archive/GLB SHA-256, raw downloads in local cache only, paid
  Pro/Source not purchased) retargeted by pure-Python
  `tools/ww1_anim/retarget_ual.py` + `build_animation_library.gd` to the
  shared 53-bone British/German rig (30 finger bones, height scale 0.955086,
  30 fps, in-place, per-clip ground alignment, finger tracks included) into
  committed `game/assets/ww1/animations/ww1_animation_library.res` (25 clips,
  1.33 MiB, 54 tracks/clip max, CC0, `manifest.json` + `PROVENANCE.md` +
  `LICENSE.txt`). Clips cover idle/walk/jog/sprint/carry-walk/crouch
  idle+walk/jump start+air+land/1 m ledge climb/climb base/pistol idle+aim
  (up/neutral/down)+shoot+reload/hit chest+head+knockback/death/melee
  hook+recover/overhand throw/interact. **No two-handed rifle aim/bolt/reload,
  strafe/backpedal, prone/crawl, trench/ladder traversal, MG/shotgun/bayonet,
  bandage/gas-mask or directional deaths exist in free UAL Standard** (hand-key
  later; documented in `docs/lookdev/ANIMATION_LIBRARY.md`). Isolated
  `lookdev/anim_probe/` validated all 25 clips on British/German LOD0/LOD1
  (bones 53/30, paths resolve, poses apply, loop seams clean, no scale/bounds
  errors), AnimationTree BlendSpace1D smoke (54.14 deg pose delta), 24-actor
  manual CPU advance 0.69 ms/frame player / 0.74 ms/frame tree (up to
  ~1.02/1.12 ms under concurrent machine load), and 35
  Forward+ snapshots per resolution (1920x1080 + 1600x900) + 4 contact sheets
  under temp `lookdev-shots/anim_library/final_shots`. Tests:
  `tests/unit/ww1_animation_library_test.gd`,
  `game/tests/unit/tools/test_ww1_anim_library.py`. Not integrated into runtime
  actors, no weapon tracks/events/IK/AnimationTree assets yet.
- **Known gap:** current shipped WW2 prototype does not meet the new WW1
  standards and is not claimed as realistic; do not extend its procedural art
  pipeline or `mission.gd` world builders for the new era.

## WW1 Pure Rules & Content Foundation (Implemented, Pure Python + GDScript Parity, 2026-12-27)

- **Status:** additive, deterministic, stdlib-only WW1 rules/content/test
  foundation is implemented and tested, with pure deterministic GDScript
  parity mirrors and shared golden fixtures (see next section); the shipped
  WW2 prototype/runtime, UI, assets, saves, networking, and existing
  `game/data/*.json` loaders are unchanged. No WW1 Godot gameplay scene, UI,
  terrain/character/weapon runtime integration, audio or save-v3 migration is
  implemented yet, and Gate 1+ remain pending.
- **Weapon action timelines (`game/src/core/ww1_actions.py`):** pure data-driven
  action specs/state machine for AA/ADS raise/lower, sprint enter/exit
  (`sprint-out-to-fire <= 0.45 s`), bolt cycle phases (`bolt_unlock`, `bolt_back`,
  `eject`, `bolt_forward`, `bolt_lock`, `ready`), reload timelines (`clip`,
  `detachable_mag`, `pistol`, `shotgun_shell`, `mg_feed`), fire/cooldown/
  magazine gating, interrupt/cancel rules, melee/bayonet, grenade throw/fuse,
  per-weapon overrides for all 10 roster weapons (`actions_for`), and
  JSON-able snapshot/restore. Durations/ranges are checked against
  `docs/design/ww1_standards.json` in tests.
- **Heavy-simulation movement (`game/src/core/ww1_movement.py`):** walk 2.4,
  crouch 1.4, stamina-limited sprint 4.2 m/s; sprint blocked while aiming,
  crouched, exhausted/cooling down or traversing; stamina drain/recovery and
  exhaustion cooldown; ADS/aiming and crouch speed/recovery multipliers;
  1.25x weapon handling multiplier; contextual vault/mantle/climb/ladder
  traversal validation with 0.4 m capsule, 0.35 m floor snap, 46 degree max
  floor angle, stamina costs and deterministic step/snapshot API.
- **Trench sector rules (`game/src/core/ww1_sector.py`):** shared Ancre/Juniper
  pocket parameterized by `player_side` (`british_commonwealth` /
  `german_empire`, 180-degree player-frame orientation) with phase clock
  (prep/barrage/assault/consolidate/counterattack/relief), piecewise creeping
  barrage schedule with optional holds, shell-cut/intact wire gaps and timed
  wire cutting, trench node clearing/strongpoint capture, dugout charge/plant/
  fuse detonation, seeded counterattack wave lanes/timing, relief handover,
  timeout/breach/wiped outcomes, compact snapshot/restore and deterministic
  `DeterministicRng`.
- **Additive content validation/data (`game/src/content/ww1_validation.py`,
  `game/data/ww1/`):** strict validators for `sector_ancre_juniper.json`
  (18 symmetric trench nodes, links/reachability, 4 wire belts, dugouts,
  spawn lanes, crater lanes, landmarks, side symmetry/bounds), `roles_ww1.json`
  (4 roles, 10-weapon roster, per-weapon action overrides), and
  `missions_ww1.json` (`ww1_over_the_top` assault and `ww1_stand_to` defense,
  both side-selectable, phase/wave/barrage/objective/spawn-distance checks).
  `tools/validate_content.py` runs the additive WW1 validation alongside
  existing content validation.
- **Tests:** `game/tests/unit/core/test_ww1_actions.py`,
  `test_ww1_movement.py`, `test_ww1_sector.py`, and
  `game/tests/integration/content/test_ww1_validation.py` cover timelines,
  interrupts, movement/stamina/traversal edge cases, full both-side mission
  timelines, snapshots and schema rejection cases.

## WW1 GDScript Pure Rules Parity & Shared Fixtures (Implemented, 2026-12-27)

- **Actions parity:** `game/src/rules/ww1_action_timeline.gd` keeps the
  Feel Lab presentation timeline intact and adds `WW1ActionTimeline`'s
  canonical parity layer (`parity_actions_for`, `parity_action_specs`,
  `parity_build_*`, `parity_state_for`, `parity_state_from_snapshot`, inner
  `ParityState`) mirroring Python `ww1_actions.py` for SMLE No.1 MkIII,
  Gewehr 98 and all 10 roster profiles (ADS/sprint/bolt/reload/fire gating,
  event order/timings, interrupts, grenade throw/fuse, snapshot round-trip);
  Python profile timings still match `docs/design/ww1_standards.json`.
- **Movement parity:** new `game/src/rules/ww1_movement_rules.gd`
  (`WW1MovementRules` + inner `MovementState`) mirrors `ww1_movement.py`:
  walk/crouch/sprint/ADS speeds, stamina drain/recovery/exhaustion cooldown,
  sprint gates, aim/crouch recovery multipliers, 1.25x handling, traversal
  rule/validation/plan/classification for vault/mantle/climb/ladder with
  0.4 m capsule/0.35 m floor snap/46 deg angle, disabled jump, step and
  snapshot/restore.
- **Sector parity:** new `game/src/rules/ww1_sector_rules.gd`
  (`WW1SectorRules` + inner `DeterministicRng`/`SectorState`) mirrors
  `ww1_sector.py`: side-parameterized British/German player frame, sector/
  mission parsing, phase clock, creeping barrage schedule/holds, wire
  gaps/cutting, node/strongpoint capture, dugout charge/fuse, SplitMix64
  seeded counterattack waves in the same RNG order, relief/victory/loss and
  compact snapshot round-trip.
- **Shared golden parity fixtures:** `game/tests/parity/ww1_actions_cases.json`,
  `ww1_movement_cases.json`, `ww1_sector_cases.json` generated from the
  Python reference by `tools/build_ww1_parity_fixtures.py` (`--check`
  drift guard), covering profile/spec parity, multi-step seeded scenarios,
  full side-symmetric `ww1_over_the_top` (assault) and `ww1_stand_to`
  (defense) mission timelines for both player sides, snapshot round-trips,
  and interrupt/empty/cooldown/exhaustion/structural-failure edge cases.
  Python tests replay the same fixtures against the Python reference
  (`game/tests/unit/core/test_ww1_parity_fixtures.py`); GDScript test
  `tests/unit/ww1_python_parity_test.gd` reads the same JSON fixtures and
  verifies the GDScript mirrors match reference values/events/states.
- **Scope limits:** parity covers pure rules only (no WW1 Godot scene/UI/
  animation/audio/runtime wiring or save-v3 migration); the Feel Lab visual
  timeline constants remain its separate look-dev tuning and are preserved
  for Feel Lab tests. Gate 1+ remain pending.
- **Verification (2026-12-28, merged `ww1/feel-audio-merge`):**
  `python tools/dev.py verify` PASS (active WW1 content validation, WW1 sector/
  roles/missions/identity, legacy migration, active order binding, standards);
  `python tools/dev.py test` 1201 passed; `python tools/dev.py coverage` PASS
  97.09% branch (WW1 action/movement/sector reference modules 100%);
  `python tools/dev.py godot-test` 512 passed / 0 failed / 65 files (includes
  new Feel Lab audio/manipulation/drill tests plus active WW1 content pivot
  tests); Python multiplayer harness PASS; headless Feel Lab telemetry probe
  124 checks/weapon 0 failed (fixtures regenerated byte-identically) and
  animation drill probe 37 checks/0 errors; manual listening/visual QA and
  Gate 1-3 sign-off pending.

## WW1 Audio Foundation & Standalone Runtime Module (Implemented, Not Wired Into Gameplay, 2026-12-27)

- **Foundation assets/manifest:** 65 manifest events / 213 CC0 assets (205
  48 kHz 16-bit mono WAV one-shots + 8 stereo 48 kHz OGG beds, 25.38 MB, 819.4 s)
  under `game/assets/ww1/audio/` with full per-asset provenance; canonical
  manifest `game/assets/ww1/audio/ww1_audio_manifest.json`
  (`janus-ww1-audio-manifest-v1`, 17-bus graph + `zones` + `class_targets`;
  `tools/ww1_audio/audio_manifest.json` removed), cc0-verified
  `tools/ww1_audio/sources.json` lock, dev-only build/analyze tools and stdlib
  `tools/ww1_audio/validate_audio_manifest.py` (schema/bus/zone/event/asset/
  provenance/loudness/true-peak/synthetic-tone/unmanifested-file checks).
  All assets remain `qa_status: pending-listening`; manual listening QA, source
  HQ re-download and gas/mask + music stems are pending/deferred. See
  `docs/lookdev/AUDIO_FOUNDATION.md`.
- **Standalone runtime modules (additive; WW2 `AudioManager`/assets/tests
  untouched):** `game/src/rules/ww1_audio_rules.gd` (`WW1AudioRules`) and
  `game/src/app/ww1_audio_runtime.gd` (`WW1AudioRuntime`) implement manifest
  loading (`load()` + headless-safe direct WAV/OGG fallback), idempotent
  manifest-driven 17-bus graph/effects (Master HardLimiter -1 dBTP ceiling,
  compressors, LPF `Occluded`, 3 wet reverb sends), 24 2D + 64 3D pooled voices
  + 5 pre-created bed players, priority stealing/round-robin, per-event/
  category/global caps (<=80 streams), near/mid/far/bed distance tiers and far
  emitter stop, logical layered event aliases (`weapon.smle.fire` near =
  close+tail, optional mechanical) with seeded weighted/random variants +
  pitch/volume jitter + cooldowns, surface footsteps (`mud/duckboard/gravel/
  rubble/water`), trajectory closest-approach whiz/crack + delayed
  speed-of-sound boom (343 m/s), 40/s occlusion raycast budget + `Occluded`
  routing, manifest Area3D reverb zone helpers (trench/dugout/ruins/open),
  ambient bed profile crossfades (<=5), detail emitter manager (<=8),
  `AudioListener3D` attach/smoothing, perceptual `-60*((100-p)/100)^2` volume
  taper + category volume/mute + pause/focus/combat ducking + music dB/state
  transitions, deterministic cosmetic co-op payload helpers (event id/origin/
  time/seed only), and limiter/peak-meter QA hooks. Documented in
  `docs/design/WW1_AUDIO_RUNTIME.md`.
- **Tests:** `tests/unit/ww1_audio_runtime_test.gd` (17 headless Dummy-driver
  tests incl. Playtest-2 soft-mix manifest/standards/filter/cooldown/cadence
  assertions: manifest/all 213 assets, bus/effects/limiter idempotency, pools/
  priorities/caps, tiers/far stop/listener smoothing, logical layers/seeded
  variants/cooldown, footsteps/fallback, whiz/crack delayed boom, occlusion
  budget/LPF, beds/detail caps/crossfade, reverb zones, mixing/ducking/music,
  coop payload, limiter stress/peaks, missing-manifest safety, node leak/
  idempotent init) and `game/tests/unit/tools/test_ww1_audio_manifest.py`
  (11 pytest tests incl. canonical path/zones/event schema/soft-mix policy/
  validator CLI).
  Not wired into `project.godot`/legacy `AudioManager`/menu/settings UI; it is
  wired into the WW1 trench mission runtime and Feel Lab via their audio
  bridges (later sections), with no ENet audio replication; manual listening/
  spatial QA pending.


## WW1 Performance Gate, F3 Debug Overlay & Structural Budgets (Implemented, 2026-12-28; Gate 1 Not Signed Off)

- **Reproducible benchmark tool:** `tools/perf_probe.py` launches Godot 4.8
  Forward+ windowed (default 1920x1080, vsync off, `Engine.max_fps=0`) from a
  fixed station list JSON (`tools/perf/stations/integrated_bay.json`, 8
  integrated-bay stations; extensible via `--stations`/`--scene`/`--width`/
  `--height`/`--warmup`/`--frames`/`--tier`), runs one short-lived Godot process
  per station, and writes combined `perf_probe.json`, human `summary.txt` and
  raw per-station Godot JSON/logs to a temp/out directory outside the repo. It
  records avg/median/p95/p99/max frame ms, 1% low FPS, avg FPS, draw calls and
  primitives (avg/max), rendered objects (avg/max), video/texture/buffer MB,
  Godot process/physics ms monitors, active nodes, lab inventory and
  tier/render-scale/renderer/GPU/resolution metadata plus git commit/date and
  caveats; warm-up is 24 frames plus >=1.2 s monitor settle (150 measured
  frames). `--compare <baseline>` enforces avg +10%, p95 +15%, draw-call +10%,
  primitives +10% tolerances (configurable) and exits nonzero on regression;
  headless/no-GPU/missing-Godot runs print `SKIP` and exit 0 with skipped
  JSON/summary. The integrated lab bench hook was extended with the extra
  metrics and optional `--overlay=1`; timed-out children are killed and no
  background processes are left.
- **Committed baseline:** `lookdev/perf_baselines/integrated_bay_1920x1080.json`
  (clean worktree at tooling commit `38bfebb`, 2026-12-28T07:43:35Z,
  `repo_dirty:false`, GTX 1070 Ti 8 GB, Godot 4.8-stable Forward+, 1920x1080
  High, vsync off, 24 warm-up + 1.2 s settle, 150 frames, `high_priority:true`):
  station avg **4.931–8.805 ms** (worst `overview_bay`), median 4.952–8.784,
  p95 **5.200–9.556 ms**, p99 5.254–10.000 ms, 1% low 98.9–173.4 fps, avg fps
  113.6–202.8; draws 53–469 avg/max, primitives 244,162–1,457,495, objects
  53–671, video 588.5 MB / texture 514.0 MB / buffer 39.4 MB, active nodes 490.
  Re-run `--compare` passed exit 0 immediately after capture (current avg
  5.06–8.87 ms, p95 5.53–9.64 ms, identical draws/primitives). Contended
  shared-machine captures (other agents' rendering/tests/inference) were
  discarded; structural baseline checks enforce the standard
  frame/render/VRAM/object/node budgets on the stored station records.
  Final v2 merged assets (2K skin/FP hand/sleeve atlases, sculpted hands) were
  cross-checked against that baseline on a clean tree at merge commit
  `b6680a8`: `--compare` PASS at 1920x1080 High (avg 4.816-8.702 ms, p95
  5.326-9.232 ms, draws 53-469 with `first_person_trench` 288 vs 284,
  primitives -0.20% to +0.60%, video 660.6 MB / texture 586.0 MB / buffer 39.5 MB
  from pre-v2 588.5 / 514.0 / 39.4 MB; all within avg +10% / p95 +15% /
  draws+prims +10% tolerances). The baseline was not overwritten and
  tolerances were not relaxed.
- **F3 debug overlay:** reusable `game/src/ui/perf_overlay.gd` (`CanvasLayer`,
  hidden by default, F3 raw-key toggle, monospace compact panel, 4 Hz throttled
  label updates over a 120-sample ring, process disabled while hidden,
  headless-safe, frees cleanly) shows FPS, avg/p95 frame ms, process/physics ms,
  draw calls, primitives, objects, video/texture/buffer MB, active nodes,
  frames drawn, tier, render scale, renderer and GPU. Wired into
  `lookdev/integrated_bay/integrated_bay_lab.gd` hidden by default with
  `--overlay=1` to start visible; no main game, WW2 mission/UI or
  `project.godot` behaviour changed. Tests: `tests/unit/perf_overlay_test.gd`
  (3 headless tests: hidden/F3 toggle, text/metrics/throttled updates, headless
  safe/free cleanly).
- **Structural budget guardrails:** `tools/ww1_perf/validate_perf_budgets.py`
  (stdlib, no GPU) reads numeric limits from `docs/design/ww1_standards.json`
  and deterministically validates 16-bit/0.5 m terrain binaries/counts
  (129,318 terrain tris; 142,882 terrain+strip+apron <= 150k; 83,216 shadow est
  <= 250k; 2K atlases/sky; 8 material layers), terrain shader
  fetches/samplers <= 8 with no fbm/hash and opaque ground, no transparent
  ground overlays (`ground_patch`/`PlaneMesh`/`QuadMesh` bans, max 5 mesh
  instances in the lab), 42 trench-kit modules with tri/material/collider/LOD
  limits and shared palette <= 50 materials, British/German character GLBs
  (bones/finger/weights/LOD tris/material slots/texture caps/FP arms),
  SMLE/Gewehr 98/Mills weapon LOD tris/material slots/texture dims/parts/
  sockets and <= 75 MiB packages, shared-material/no-per-instance-material
  integrated-bay instancing, station-list schema, and committed baseline
  budget compliance. Added standards keys:
  `render_budget.materials.world_palette_max=50`,
  `render_budget.lookdev.{mesh_instances_max=5,ground_overlay_layers_allowed=0}`,
  `terrain.trench_kit.material_slots_per_module_max=3` (validated by
  `tools/validate_standards.py`); wired into `python tools/dev.py verify` as
  check 5. Tests: `game/tests/unit/tools/test_ww1_perf_budgets.py` (validator
  pass + shader/source/baseline/CLI rejection cases) and
  `game/tests/unit/tools/test_perf_probe.py` (station list, compare tolerances,
  summary/skip/headless/GD path).
- **Docs:** new `docs/design/WW1_PERF_GATE.md` (usage, stations, baseline
  comparison, F3 overlay, structural tests/limits, known limitations, future
  trench-mission plug-in); updated `docs/ARCHITECTURE.md`,
  `docs/context/COMMANDS.md`, `CHANGE_MAP.md`, `docs/design/WW1_QUALITY_STANDARDS.md`.
  Still pending/limitations: shared-machine ±10–20% noise, static look-dev-only
  baseline (all LOD0, no gameplay/particles/collision/streaming), no main/shadow
  draw-call split, uncompressed runtime GLTF textures, no CI GPU job, overlay
  not attached to main game; delegated final-v2 look-dev visual direction was
  accepted for progression, but external Gate 1 blind/manual review and
  gates 2-5 are not passed (Gate 1 not fully signed off).

## First-Person Rigged Viewmodel & Detailed PBR Weapon Overhaul (Implemented, 2026-12-27)

- **Rigged character-derived first-person arms:** new `game/src/ui/viewmodel_rig.gd`
  (`ViewmodelRig`) replaces baked procedural OBJ arms with an arm/hand-only
  skinned `ArrayMesh` extracted at runtime from the active mercenary's era GLB
  and cached per asset (`LeftArm/LeftForeArm/LeftHand` +
  `RightArm/RightForeArm/RightHand` bone weights; same 24-bone skeleton, skin
  bindings, and PBR base-color/normal/metallic-roughness maps as the full
  character). The arm rig is placed with shoulders below/behind the camera and
  poses both wrists with two-bone IK plus per-weapon grip/palm/finger
  orientation, grip targets and ADS hand-clearance offsets for all five
  weapons (rifle/stock/forend, pistol two-hand grip, shotgun pump, MG spade
  grips, scoped rifle); no full-body character is rendered. Arm meshes/materials
  are cached per asset, per-frame updates only pose bones (cached bone chains,
  no geometry/material rebuilds or new nodes), and `CharacterActor` reused the
  optimized non-allocating pose path.
- **Merc-driven sleeve/skin/glove appearance:** `game/shaders/first_person_arms.gdshader`
  samples the character GLB maps and grades sleeves/hands using the active
  mercenary's uniform palette, skin tone, gear/glove variant, helmet variant
  and class (`CharacterAssetLibrary.first_person_palette_tint/skin_tint/glove_tint/arm_tint`),
  plus weather wetness. PBR fallback arm meshes/materials remain only when
  view/character assets are absent.
- **Detailed PBR gun modeling:** deterministic `tools/build_3d_assets.py`
  weapon builders were rebuilt with superellipse/squircle lofted and swept
  curved stocks, forends, rounded receivers, barrels/jackets, bolts, trigger
  guards, rings, beveled plates, slings, checkering, scopes/turrets, spade
  grips and ammo boxes (new `ObjBuilder.squircle_sweep`). `view_*` assets are
  now gun-only high-detail first-person meshes (world guns also upgraded);
  `CharacterMaterialLibrary` gained calibrated wood/steel/brass/leather/charred
  PBR tints and a textured `charred` recipe so gun metals render as readable
  parkerized/machined steel and walnut wood instead of flat dark blocks. Total
  generator output: 298,678 tris / 22.32 MB (caps 340k / 24 MB), largest OBJ
  ~583 KB (<1.5 MB cap); `view_*` tris 3,896-8,920.
- **Gameplay/ADS preserved:** sight anchors stay aligned to actual iron/scope
  geometry (rifle_m24 rear aperture=(0,0.125,0.052)/front=(0,0.125,-0.832),
  pistol same 0.083/0.0825 anchors with 0.235 ADS near plane, shotgun
  (0,0.077,0.095)/(0,0.095,-0.845), MG (0,0.132,0.070)/(0,0.119,-0.955) with
  `wood_dark` carry-handle ADS hide and 0.24 ADS near clearance, scoped
  rifle_30cal (0,0.146,0.222)/(0,0.146,-0.300)); muzzle/flash/smoke/casing,
  recoil, reload dip/roll/yaw, sway/bob, FOV/scope overlay, audio hooks and
  fallbacks are unchanged. Shotgun/MG ADS use raised near planes and hand
  offsets to keep sights clear; scoped full ADS hides the gun and arms behind
  the optical overlay.
- **Evidence:** new `tests/unit/viewmodel_quality_test.gd` (6 tests: GLB-skinned
  arm extraction/PBR sourcing/cache, appearance palette/skin/glove/helmet/gear
  material params, detailed textured PBR gun meshes/anchor bounds, ADS
  anchors/clearance/arm scaling/scoped hiding, stable bounded grip IK across
  pose changes without rebuilds, asset-absent fallback/headless safety);
  updated `model_assets_test.gd`, `character_materials_test.gd`,
  `mercenary_visuals_test.gd`, `mercenary_model_preview_test.gd`,
  `test_build_3d_assets.py`. Merged branch (`main` with #169/#170/#171) passes
  GDScript `463 passed / 56 files` and `tools/dev.py verify`; Python suite /
  coverage / harness / ENet smokes are re-verified in CI (`649 passed`,
  `95.28%` branch coverage on the combined tree). Local Forward+ probes
  rendered all 5 weapons in hip/idle, ADS, lowered, reload and firing states at
  1600x900 and 1280x720 and all 5 WWII mercenary arm assets. Remaining limits: source character rigs
  have no finger bones (hand pose is a rigid skinned hand at the grip rather
  than articulated finger wrapping), scoped full ADS hides the viewmodel
  instead of rendering through the model scope, and manual reference-hardware
  QA remains pending.

## Map Liveliness, Authored Rural Story Clusters & Ambient Visual Life (Implemented, 2026-12-27)

- **Authored landmarks:** `maps.json` `landmarks` carries 56 deterministic,
  schema-validated story anchors across 16 kinds (`checkpoint`, `field_kitchen`,
  `aid_post`, `supply_dump`, `mortar_pit`, `aa_post`, `artillery_pit`,
  `bivouac`, `farmstead`, `ruined_farm`, `glider_wreck`, `convoy`,
  `roadside_shrine`, `bocage_gate`, `dugout_trench`, `wreck_truck`) covering all
  four primary hub-to-POI legs, the main N/S and E/W roads, outer connectors,
  all six hamlets, the crossroads outer ring, POI outskirts and field interiors.
  `game/src/rules/map_liveliness_rules.gd` is the pure rules helper (kind
  footprints, deterministic patrol routes/sampling, sentry/flag pose sampling,
  ambient caps) and `game/src/rules/mission_layout.gd` resolves the landmarks
  into the runtime layout.
- **Merged lightweight clusters:** `game/src/ui/map_liveliness_builder.gd` and
  `mission.gd` `_build_map_liveliness()` build each landmark as one
  `StaticBody3D` nested under a single `MapLiveliness` root with one merged
  `ArrayMesh` (5-12 cached PBR surfaces, 216-1,058 triangles; 496 surfaces and
  32,084 triangles total), 3-11 primitive box/cylinder colliders (322 total),
  and one terrain-conforming feathered dirt ground patch (`ClusterGround_*`).
  Placement is deterministic and identical across missions, grounded on sampled
  `height_at`, clears roads (footprint + 1.35 m), pond/creek, slopes >18 deg,
  base/key anchor zones, existing static obstacles and other clusters; landmark
  footprints are excluded from crop/field-boundary/ground-scatter/environment-
  scatter/rural-density layers and appended to actor spawn clearance zones.
- **Ambient visual life:** 4 deterministic two-soldier patrol pairs (8 soldiers)
  walk road-verge ping-pong routes on the village/hill/depot/farm country roads
  (pure `patrol_sample`; visible and animated within 245 m, hidden and frozen
  when far); 12 sentry figures with bounded sway at checkpoints/trenches/mortar/
  AA/artillery posts (190 m gate); 17 animated flags/banners on checkpoints/
  kitchens/aid posts/bivouacs/supply dumps (cap 18); 16 lightweight smoke
  emitters (cap 16; kitchens, bivouacs, ruined farms, wrecks, glider; <=16
  particles each; total all-node particles max 834 <=1,200); 18 flickering fire
  glow billboards (cap 18); 8 shadowless distance-gated practical OmniLights
  (cap 8); 2 added 5-bird flocks (10 birds; 19 total with the existing flock).
  All purely presentational: nested under `MapLiveliness`, sentries/patrols add
  no physics bodies, nothing enters `_enemies`/`BattlefieldRules`, and no
  network state or simulation is required.
- **Budgets (measured across all four missions):** total MultiMesh
  8,562-8,946 <=9,000 (footprint avoidance trimmed 5 instances); MultiMesh
  triangles ~3.34M <=4M; shadow MultiMesh triangles 120,288 <=250k; world graph
  max ~2,703 <=3,000 (root adds one direct child); 667 EnvSolid colliders
  (650-720); direct children 1,590-1,651 (<2,000); lights 32-35 total (existing
  24-27 + up to 8 distance-gated); all-node particles max 834 <=1,200. Cluster
  visibility range 420 m, figure range 245 m, sentry range 190 m.
- **Evidence:** new `tests/unit/map_liveliness_test.gd` (5 tests: authored data/
  coverage/rules, every builder's bounds/colliders, all-4-mission grounding/
  clearance/determinism/budgets, ambient view-gating/animation/pure-visual
  checks) plus Python landmark validation/real-map tests in
  `game/tests/integration/content/test_maps_missions_validation.py`; local
  Forward+ 1600x900 before/after probes of all 4 POIs (overview/approach/
  interior), crossroads, hamlets, rural routes/gaps, fields, pond/creek/bridge
  and all 56 cluster closeups (temporary, not committed). Verification:
  `python tools/dev.py verify` PASS; Python 649 passed; branch coverage gate
  PASS (95.28%); GDScript 455 passed / 55 files before the viewmodel merge
  (combined 463 passed / 56 files); multiplayer harness 5/5; ENet lobby +
  mission smokes PASS.
- **Remaining gaps:** clusters (trucks/gliders/tents/artillery/guns/rubble) are
  lightweight merged procedural low-poly geometry, not scanned hero assets;
  ambient sentries/patrols reuse the full multi-surface soldier mesh (~15k
  triangles) with distance/visibility culling and simple bob/turn animation
  only (no skeletal walk/idle clips) and remain non-interactive/visual-only
  (no combat or network ownership); no livestock, aircraft or moving glider
  wrecks; manual reference-GPU 1080p visual/performance soak QA remains pending
  (V1-027).

## Atmospheric Command-Post UI Declutter Pass (Implemented, Manual QA Pending, 2026-12-27; Re-themed to WW1 2026-12-28)

- **WW1 re-theme note (2026-12-28):** the screens/backdrop/map/previews described
  below are now re-themed to WW1 Ancre/Juniper operations-table/trench-map copy
  and committed WW1 soldier/weapon assets; the Cotentin/WW2 labels and legacy
  GLB previews listed in this historical entry no longer describe the active UI.
- **Shell/Boot/utility declutter:** Boot, the tabbed Command Post
  (Deploy/Mercenaries/Recruit/Contracts/Armory/Multiplayer), Loading, Results,
  Settings, Profile, Lobby and the onboarding overlay were rebuilt around an
  atmospheric operations-table composition with far less text: compact command
  header (logo plate, one title, small level/XP cluster + roster chip, ghost
  utilities), icon+label tabs with brass underline, slim visual flow stepper
  (check/arrow/dot glyph states + one short action cue), large platform/map
  visual areas, selected-item detail drawers, visual bars/pips/swatches, and
  critical status/error lines only. Removed helper paragraphs, tip strips,
  duplicated headings/stat lines, repeated step guides, long tooltips and
  decorative microcopy from the main screens. Boot now pairs brand + glyph
  badges with a large active-operative showroom, compact icon menu and a quiet
  bottom-left updater; Loading centers emblem/mission/progress and drops tip/
  footer paragraphs; Results leads with the outcome banner + squad manifest
  cards, compact cause/consequence/objectives/roster lines, objective/XP bars
  and reward/player/unlock rows; Settings groups audio/aim/display/accessibility/
  keybind controls with short labels/status; Profile uses compact key/value
  record lines and action buttons; Multiplayer/Lobby stays minimal until
  connected (host/join fields + LAN hero), then reveals squad slots, active
  operative preview, contract line and lock/start/disconnect actions.
- **Visual system:** new procedural `CommandGlyph` line/silhouette glyph set
  (`game/src/ui/command_glyph.gd`, no external assets) provides tab, class,
  kit/headgear, objective, status, reward, map/radio, rotate and onboarding-step
  icons via `UITheme.make_glyph` / `add_button_glyph`. `CommandBackdrop` now
  layers a faint Cotentin map (land/fields/contours/river/roads/towns/landing
  arrows), drafting grid, warm lamp pools, paper grain/scratches, compass and
  emblem watermarks and deeper vignette; its low-rate lamp/dust flicker skips in
  headless/reduced-motion. `UITheme` adds visual uniform swatch buttons,
  glyph option buttons, meter rows (XP/HP/weapon stats), gear pips and visual
  flow chips. `TacticalMap` adds layered sea/land/interior/road/river/town/
  landing-arrow/compass/scale/frame rendering with sparse map labels and pin
  labels only on selected/hovered pins. Platform bays drop helper sentences and
  repeated drag text (small rotate glyph hint), compact open LAN bays show a
  glyph-only placeholder, armory roster pills use short names, contracts brief
  adds a faint emblem seal, and `MercenaryModelPreview` uses a rotate glyph
  instead of repeated "DRAG TO ROTATE" copy.
- **Text-density/performance guards:** `tests/unit/ui_polish_test.gd` adds
  visible text budgets (characters/words/max line) for Boot, all six command
  tabs, armory-ready, Loading, Settings, Profile, Lobby, Results and onboarding,
  plus glyph/swatch/meter/pip helper tests. UI flow/state/audio/README probes
  were rewritten for the new node/text assumptions while preserving flows
  (Deploy lock -> Contracts -> Armory -> Loading -> mission, Recruit 3-pick-1/
  refresh/cap, Mercenaries inspect/customize/make active, Armory equip/customize/
  readiness/lock, Lobby host/join/lock/start/loading, Settings/Profile/Field
  Manual/Boot/Results). SubViewport previews remain `UPDATE_ONCE` on change and
  disabled on hidden tabs/no idle process; backdrop flicker is low-rate 2D
  redraw only when non-headless and reduced motion is off.
- **Evidence:** GDScript suite includes two new `ui_polish_test` cases plus
  rewritten `ui_screens_revamp_test.gd`, `ui_polish_test.gd`,
  `mercenary_ui_test.gd`, `ui_audio_hooks_test.gd`, `onboarding_help_test.gd`,
  `loading_screen_test.gd`, `profile_diagnostics_test.gd`, `ui_theme_test.gd`;
  local Forward+ 1600x900 and 1280x720 probes captured for Boot, all six command
  tabs, Loading, Results, Settings, Profile, Lobby and onboarding (temporary
  probes/screenshots kept outside the repo and removed before commit). Local
  verification (2026-12-27, merged with #169): Godot `--import` PASS;
  `python tools/dev.py verify` PASS; Python `644 passed`; branch coverage
  `95.25%` PASS; multiplayer harness 5/5 PASS; ENet lobby + mission smokes PASS;
  GDScript `452 passed / 54 files` PASS.
  **Remaining gaps:** manual 1920x1080/1080p visual contrast/focus/reduced-
  motion/high-contrast/accessibility QA, reference-hardware menu/loading perf
  and 2-PC LAN start through loading remain pending; the UI remains English-only
  inline copy (V1-077), and the onboarding body copy is intentionally concise
  rather than a full visual training range (V1-067).

## Allied Forward Camps, Local Objective Chains & Varied Objective Mechanics (Implemented, Manual Visual/Balance QA Pending, 2026-12-27)

- **Allied camp insertion per mission:** `missions.json` now defines a per-mission
  `camp` (label, description, 22 m radius, 6 co-op spawn positions inside the
  camp) anchored at each site staging center; `MissionLayout` resolves
  `camp_center/camp_radius/camp_safe_radius` (32 m) and spawn-based
  `player_spawns`. `mission.gd` `_build_staging_cluster` was replaced with a
  substantial grounded authored encampment built from committed models and
  procedural geometry: 4 canvas ridge tents (command, aid station with
  cross/label, 2 squad tents), parked truck/jeep, mortar pit with sandbag/ammo,
  weapons rack with rifles, flagpole/flag, camp sign/route board with route line
  to OBJ 1, radio mast/set, supply dump crates/ammo/barrels, medical stores,
  campfire with smoke/embers, warm lamps, 6-9 sandbag perimeter segments,
  profile-specific dressing (tank trap/wire, depot crates/ammo, farm cart/hay,
  village cart/fence), and 6 allied NPCs (rigged/static visual presence outside
  enemies/objectives). Spawns face the first objective and sit in a clear
  central courtyard; camp/objective/squad positions are added to site dressing,
  building, scatter, crop and rural avoid zones.
- **Safe staging behavior:** inside `camp_safe_radius` mission enemies cannot
  gain aggro (`_enemy_intent`), cannot accumulate perception from player
  sight/noise (`_update_enemy_perception`), gunfire originating in camp does not
  alert defenders (`_alert_mission_enemies_to_gunfire`), enemy shots/attacks
  cannot damage the player in camp (`_enemy_fire_shot`/`_update_enemy_attack`),
  and enemy desired movement is clamped outside the safe zone. Validation keeps
  objective enemy squads and defense wave lanes outside the camp safe radius.
- **Distinct local 7-entry objective chains (4 missions):** each mission has 5
  required tactical objectives + 1 optional side objective + `extract`
  (`MissionRules.MIN_OBJECTIVES = 4`, `MAX_OBJECTIVES = 8`; legacy 2-objective
  fallback retained). Shipped chains: `wwii_patrol` clear road checkpoint ->
  recon orchard OP -> secure farmhouse -> optional retrieve aid-post intel ->
  destroy radio post -> capture church square -> extract; `wwii_strongpoint`
  clear ridge track -> destroy forward artillery -> recon signal post -> optional
  retrieve battery orders -> defend observation post (8 s) -> capture casemates
  -> extract; `wwii_supply_raid` clear yard gate -> destroy supply cache ->
  optional retrieve rail manifests -> secure station platform -> destroy signal
  hut -> capture rail yard -> extract; `wwii_woodland_ambush` clear orchard
  checkpoint -> secure stone farmhouse -> recon causeway OP -> retrieve dispatch
  case -> optional destroy supply truck -> capture bridgehead -> extract.
- **Data-driven objective kinds and interactions:** Python/GDScript loaders
  validate `objectives` entries (supported `capture`/`secure`/`clear`/`destroy`/
  `recon`/`retrieve`/`defend`/`eliminate`/`extract`, prop ids, radius 4-30,
  hold/duration seconds, optional flag, positions, per-objective local
  `enemy_positions`, final extract/anchor consistency) plus camp schema,
  road/water/camp-safe/spacing clearances and local enemy bounds. Runtime:
  `clear`/`capture`/`secure` gate hold-E on assigned local defenders; `destroy`
  plants a charge on a visible cache/radio/artillery/truck prop and swaps it for
  a destroyed prop; `recon` holds E at a signal/observation prop; `retrieve`
  holds E to pick up/hide an intel prop; `defend`/`hold` is an 8 s
  stay-in-radius timed hold with host-authoritative progress; `eliminate` and
  `extract` remain supported; optional side objectives show a `SIDE` marker,
  can complete out of order and never block required progression, defense
  unlock or extraction. Markers carry kind-specific grounded prop sets, labels
  and HUD verbs/prompts; Results/debrief includes optional entries; optional
  defense still unlocks after the final key objective (12-defender garrison;
  25-26 local mission enemies total with local 3-4-defender objective squads,
  46 m objective leash / 68 m final assault leash) and awards +25% XP at the
  final key position.
- **Host authority / co-op snapshots:** per-kind objective gate checks and
  defend-timer completion are enforced in `_host_complete_objective`; objective
  completions sync via `_request_complete_objective`/`_apply_objective_completed`;
  snapshots carry enemy `objective_index`, objective completion states, defense
  state, battlefield snapshot and `objective_timers` (`_apply_snapshot` defaults
  keep compatibility); clients reconstruct objective squads and show defend
  progress/prompts. Camp safe staging is deterministic on host/client.
- **Legacy migration/fallback:** legacy maps/missions with only `assault` +
  `defense` (`capture` + `extract`) still validate and resolve
  (`MissionLayout.from_defs` synthesizes `mission_objectives`/
  `objective_enemy_positions` and default camp); `MissionLayout.fallback_legacy`
  keeps the flat 120 m field with a default camp/safe radius and synthesized
  2-objective chain; `MissionRules.default_objectives` and Python
  `default_objectives` retain the 2-objective contract fallback.
- **Validation:** `game/src/content/loaders.py` validates camp/objective schema,
  supported kinds/props, position bounds/site radius/water clearance/road
  clearance (secondary objectives), objective spacing/camp-safe/extraction/site
  dressing clearance, local enemy placement (within 32 m, outside camp safe
  radius, water clear), wave lanes camp-safe, unique site binding and
  `(map_id, weather, enemy_ids)` composition. `tools/validate_content.py` passes
  (`maps=1, missions=4`).
- **Evidence:** Python `test_maps_missions_validation.py` (real mission camp/
  objective chain/variety/props/camp-safe/road/water assertions + 30+ schema
  rejection cases), `test_loaders_validation.py`, `test_contracts_missions.py`
  (optional/required sequencing, `objectives_for_mission`, MIN/MAX), `test_combat_vertical_slice.py`;
  GDScript `mission_assault_defense_test.gd` (12 tests: camp/objective chain,
  every objective kind/gate/prop swap/optional side objective, defend timer,
  camp safe-zone anti-aggro/perception/gunfire/damage, snapshot timers/objective
  indices, defense/bonus/results, HUD), updated `mission_rules_test.gd`,
  `mission_hud_test.gd` (varied kind prompts/verbs/optional SIDE marker/tracker),
  `map_site_layout_test.gd` (camp structure/grounded/spawn/objective/defender
  clearance), `map_elevation_test.gd`, `mission_realism_test.gd`,
  `mission_world_realism_test.gd`, `environment_assets_test.gd`,
  `mission_performance_test.gd`, `enemy_squad_ai_test.gd`,
  `game_state_mission_test.gd`, `onboarding_help_test.gd`, `mission_audio_test.gd`.
  Local verification: `python tools/dev.py verify` PASS; Python suite 644
  passed (`python tools/dev.py test`); `python tools/dev.py coverage` PASS at
  95.25% branch (>=95%); `godot-test` 450 passed / 54 files; multiplayer
  harness 5/5; ENet lobby + mission headless smokes PASS. Local Forward+ 1600x900 probes rendered camp overview, wider
  route overview, first-objective landmark view and first-person start for all
  four missions (temporary files outside repo; sign text scaled down after
  close-up probe review, tent doorways added).
- **Remaining gaps:** manual visual/balance/2-PC LAN QA of the new camps and
  objective chains (local Forward+ 1600x900 probes of camp overview/first-person
  start/route/first objective were rendered and inspected, not committed); no
  rescue/escort/revive objectives, timed-exfil window variation, destructible
  physics/explosions on objective props (visual target/destroyed swap only),
  ally NPC interaction/walk cycles/voice, per-objective NavMesh routes/encounter
  scripts, or JSON Schema files. See `docs/KNOWN_ISSUES.md` and
  `docs/V1_BACKLOG.md` (V1-004/V1-046 stay open).

## Performance, Visibility Culling, LOD and View-Gated Battlefield Simulation (Implemented, Manual Reference QA Pending, 2026-12-27)

- **Profiled baseline (local GTX 1070 Ti, Forward+ fullscreen 2560x1440
  default):** ~8,276 environment MultiMesh instances across high-poly CC0
  glTF scatter (~52M primitives/frame at staging, 154M at overview), 30 lights,
  ~1,373 collision shapes, mission ready ~10.8 s cold / ~3.7 s warm,
  ~85-107 ms frames (9-12 fps), `BattlefieldRules.step` all 5 hotspots every
  runtime update (~0.3 ms avg, ~4.1 ms on 0.25 s ticks), physics scripts
  ~8 ms/tick, SSAO and terrain/overlay shading dominating GPU frame time.
- **Lightweight scatter proxies/LOD:** `WorldAssetLibrary.scatter_mesh()`
  builds deterministic low-poly proxy meshes (<=220 tris/model) for all 18
  CC0 scatter models (tree, fern, shrub, nettle, grass, moss, rock, boulder,
  deadwood, branches, crate, barrel, ammo box, ladder, lantern), keeping
  PBR palette material maps; `proxy_mesh_for_base()` makes a low-poly hedgerow
  proxy for `FieldBoundaries`; full `model_mesh()`/interior detail is
  unchanged. MultiMesh shadow casting disabled for far/soft scatter
  (`PerimeterTreeline`, `CropRows`, `FieldBoundaries`, `DistantForest`,
  `PondReeds`, `GrassScatter`, `RockScatter`, `BushScatter`); caps remain
  <=9000 instances. Environment scatter primitive load drops ~50x (~52M ->
  ~0.9M primitives/frame at staging; ~2.2M in the densest town-square view).
- **Selective rendering/visibility:** building/structure meshes get
  `visibility_range_end = 420 m`; props 230 m (large props 420 m) with small
  prop shadows disabled; practical/interior/fire lights are distance-gated
  (hidden beyond `max(55 m, range * 4.2)`, flicker skipped while hidden)
  and steady interior lights no longer flicker. Site nodes are tracked per
  site: the active and streamed 560 m POIs are hidden beyond 630 m with
  hysteresis (nodes hidden, collision shapes disabled, restored on return
  without rebuilding); streaming checks stay throttled (0.5 s) and existing
  560 m streaming behavior is preserved.
- **Shader/quality budgets:** mission Environment keeps SSAO **off** by
  default (measured ~12-20 ms on the local GTX 1070 Ti; material AO maps and
  terrain AO carry contact shading); `project.godot` SSAO quality lowered to
  1. `terrain_ground.gdshader` now uses single-layer `overlay_mode` for ground
  patches (no stacked full blends), conditional rock/forest/puddle sampling,
  2-octave macro noise and cheaper overlay maps; `overcast_sky.gdshader` uses
  3 cloud layers + 2-octave warp fbm instead of 6 four-octave fbm calls.
- **Script/ambient hot paths:** HUD refresh throttled to 20 Hz; solo
  `_sync_network_transform` no-ops; enemy perception/label LOS raycasts
  cached (0.12 s), cover probing budgeted (1 assignment/frame, 4 candidates,
  staggered timers), rig poses 20 Hz and skipped >84 m, far unengaged enemies
  (>72 m) throttled to ~5 Hz with accumulated delta; ambient battlefield
  actors use a combined lightweight soldier+rifle model (2 mesh nodes),
  spawn budget 1 actor/frame, far actors update at ~15 Hz, rig poses 20 Hz
  and skipped beyond 110 m. Battlefield simulation now steps only the
  view/proximity-gated hotspot subset (`BattlefieldRules.active_hotspot_ids_for_view`
  + `step_subset`, with 205 m proximity / 340 m frustum / 45 m release
  hysteresis and deterministic net snapshot compatibility); nearby or
  frustum-visible sectors fight, far/unseen sectors sleep until approached.
- **Local measured results (GTX 1070 Ti, Forward+):** 1920x1080 windowed
  physics-off stations ~8.5-13.0 ms (staging ~97 fps, POI center ~110 fps,
  crossroads ~118 fps, rural ~77 fps, 40 m overview ~51 fps); live gameplay
  (warm 120 frames, 90-frame samples) staging ~11.5 ms avg / ~87 fps (p95
  ~17 ms), crossroads ~9.0 ms / ~111 fps, rural ~13.1 ms / ~77 fps,
  close-combat POI center ~17.1 ms avg / ~59 fps (p50 ~16.5 ms, p95 ~24.6
  ms max ~46.6 ms under concurrent local test load), 40 m overview ~20 ms /
  ~50 fps. 2560x1440 default fullscreen probe measured ~14-20 ms typical
  stations (staging/center ~60 fps, rural ~50 fps, overview ~34 ms). Mission
  ready ~7.6-8.2 s cold / ~3.2 s warm headless; streamed remote site build
  still ~0.35 s one-time hitch.
- **Evidence:** new `tests/unit/mission_performance_test.gd` (7 tests:
  scatter proxies/caching, MMI triangle/shadow budget, building/prop ranges,
  site visibility hysteresis + collider disable/restore without rebuild,
  light gating/steady interiors, terrain overlay/sky shader budgets + SSAO
  off, enemy far throttle, ambient actor spawn budget/visual), updated
  `tests/unit/battlefield_test.gd` (visibility-gated simulation/actors with
  hysteresis + deterministic `step_subset`/snapshot compatibility), updated
  `tests/unit/mission_graphics_test.gd` (SSAO off) and shader/terrain tests;
  full GDScript suite **448 passed / 55 files**; Python suite 639 passed;
  branch coverage 96.70%; ENet lobby/mission smokes pass.
- **Remaining gaps:** manual reference-GPU visual/perf soak QA still pending
  (V1-027); runtime graphics-quality presets/debug overlay and frame-time CI
  benchmark gate still not implemented; streamed POI full build is still a
  ~0.35 s one-time hitch on first approach; 40 m downward overview ~20 ms
  (50 fps) at 1080p; dense close-combat p95 spikes under concurrent load;
  proxy foliage/building silhouettes need manual visual review at gameplay
  resolution.
## Tabbed Command Shell, Platform Bays, Contracts Map & Loading Transition (Implemented, 2026-12-27)

- **Tabbed command shell (`game/src/ui/hub.gd`/`hub.tscn`, root `CommandShell`,
  kept at `hub.tscn` so Boot/Results/Settings/Profile/mission return paths land
  on it):** compact command header (player level/roster chips + Settings,
  Profile/Manual/Main Menu utilities), six top tabs
  **DEPLOY · MERCENARIES · RECRUIT · CONTRACTS · ARMORY · MULTIPLAYER**, a
  three-step **1 DEPLOY -> 2 CONTRACTS -> 3 ARMORY** flow indicator with
  DONE/NOW states, next-step guidance, lazy page construction (only the active
  tab builds previews/nodes), hidden-tab preview render disabling, and keyboard
  focus handling. Old standalone `armory.gd`/`armory.tscn` was removed; its
  loadout/contract/deploy UI lives in the Armory tab. Utility screens
  (Settings/Profile/Field Manual/Main Menu), onboarding, Results and the
  standalone lobby wrapper keep working.
- **Platform bays (`game/src/ui/platform_bay.gd`):** numbered bay card reusing
  the headless-safe `MercenaryModelPreview`/`CharacterAssetLibrary` static,
  unarmed 1940s human rigs with selected brass outline, status chip,
  name/class/level/era/status nameplate and drag-to-rotate. Previews now use
  `SubViewport.UPDATE_ONCE` on change only (`set_render_active(false)` disables
  hidden tabs; default `_process` is off unless explicit auto-rotate/walk
  showcase is requested); no auto-spin or continuous re-render. Deploy shows
  the active mercenary platform + 6 compact LAN squad bays (live `SessionNet`
  player names/lock state when hosted/joined, otherwise **OPEN SLOT** bays that
  route to Multiplayer); Mercenaries shows all roster mercs (up to 3) in bays
  with empty open roster slots routing to Recruit; Recruit shows 3 candidate
  bays; Armory shows the selected mercenary bay.
- **Deploy & lock flow:** text roster tiles select the active mercenary (no
  extra SubViewports), empty roster shows a Recruit route, `LOCK IN
  MERCENARY` is disabled with no mercenary and on lock clears any stale
  contract lock and advances to Contracts. Contracts lock requires a locked
  mercenary; Armory deploy requires locked mercenary + locked contract, with
  clear disabled states/checklist/hints and no dead ends (tabs stay reachable
  and the checklist explains what is missing). Lock state is per shell session
  (`_locked_merc_uuid`/`_locked_contract_id`); changing active mercenary
  outside Armory clears locks.
- **Mercenaries detail & appearance customization:** Operative File shows
  name/callsign, class/role, rarity, level/XP/HP/status, origin era/origin and
  background, appearance summary, class weapon/equipped gear and
  specialization progress, plus an explicit early-build depth note (no skill
  trees/economy/ability selection). Supported customization edits uniform
  palette (6), headgear (3), and class kit/gear variant (2 per class) through
  `GameState.customize_merc_appearance(merc_uuid, field, value)` validating
  fields/values against `IdentityRules`, persisting through existing
  `MercenaryData` identity fields/save schema and reload-tested; characters stay
  unarmed on platforms. Mercenaries page supports selecting/inspecting any
  roster merc, editing appearance, and `MAKE ACTIVE`.
- **Recruit 3-candidate flow:** `GameState.roll_recruit_candidates(seed)` /
  `ensure_recruit_candidates(seed)` / `refresh_recruit_candidates(seed)` /
  `recruit_candidate(index)` (deterministic seeded candidate pool, unique names
  avoiding roster and pool peers). Recruit page shows 3 candidates on platform
  bays side-by-side; clicking selects one; candidate file shows class/role/
  rarity/era/background/appearance/class weapon stats and truthful "signing fee:
  none (early build - no requisition economy)"; `SIGN RECRUIT` signs only the
  selected candidate (becomes active), clears/re-rolls the pool cleanly, enforces
  roster cap 3 with disabled `ROSTER FULL (3 / 3)` guidance; free refresh
  re-rolls all 3. `GameState.recruit_merc` API and existing tests/callers remain
  intact (it clears stale candidate pool).
- **Contracts page & tactical map (`game/src/ui/tactical_map.gd`,
  `game/src/rules/strategic_map_rules.gd`, `ContractRules.risk_label/
  reward_label`):** contract selection moved out of Armory onto Contracts. A
  custom-drawn `TacticalMap` control (no external assets) renders a stylized
  Cotentin/Normandy land/sea coastline, grid, roads, Douve river/marsh, compass
  rose, scale bar and labels; `StrategicMapRules.MISSION_PINS` binds historical
  locations to missions: Sainte-Mère-Église town square (`wwii_patrol`), Pointe
  du Hoc battery ridge (`wwii_strongpoint`), Vire rail marshalling yard
  (`wwii_supply_raid`), La Fière causeway/farmstead (`wwii_woodland_ambush`).
  Offered contracts appear as numbered clickable/hoverable pins (map arrows
  select with keyboard; contract cards provide focusable Tab navigation);
  unoffered historical POIs stay dim. Clicking/selecting reveals risk/reward
  and binds `GameState.active_contract`; hidden fields remain `???` until
  reveal (rules tested). Brief panel shows mission name, location, `JUNE 1944`,
  weather/time labels, contract id, risk/reward, objectives, enemy composition
  and active merc lock state. Refresh rolls a new 2-3 contract offering;
  `LOCK IN CONTRACT` requires a locked merc and continues to Armory.
- **Armory tab:** selected mercenary platform, text roster switch (relocks
  active merc), class weapon display, `EQUIP CLASS WEAPON` / `UNEQUIP ALL` with
  capacity feedback, supported era appearance controls, loadout/stat summary,
  locked contract summary and readiness checklist + readiness chip; `LOCK IN &
  DEPLOY` validates roster/active/locked merc/locked contract, calls
  `GameState.start_mission(contract)` and routes to the loading transition.
  Empty roster/direct entry show clear disabled guidance and no dead ends.
- **Loading transition (`game/src/ui/loading.gd`/`loading.tscn`,
  `game/src/rules/loading_rules.gd`):** real full-screen Forward+ loading
  screen with mission/contract brief, progress bar/percent, rotating stage
  status, minimum display (0.9 s) to avoid flash, and 30 s timeout. The loading
  plan and handoff scene now come from `EraRegistry`/`era_profiles.json`
  (`LoadingRules.mission_scene_for`/`runtime_scene_for`/
  `resource_plan_for_contract`): solo local flow loads the profile
  `flow_scene` (`mission_flow.tscn`, which instantiates the configured
  `trench_mission` runtime), while an active multiplayer ENet session uses the
  profile `legacy_fallback_scene` (`mission.tscn`) until WW1 co-op replication
  exists. WW1 profile preload paths cover pocket/terrain/
  characters/weapons/animations/audio/shader/manifest resources and content
  JSON; threaded requests skip runtime-loaded raw/GLB files. Headless/test runs
  use a deterministic immediate fast path (no threaded waits); failure/timeout
  shows failure panel with `Retry Loading` and `Return to Command` (to
  `hub.tscn`). Armory deploy and LAN lobby/shell Multiplayer mission start both
  route through loading. `GameState.start_mission` and `SessionNet` host/client
  start flow preserved (net smoke unchanged).
- **Multiplayer tab & lobby reuse (`game/src/ui/lobby_panel.gd`):** extracted
  the existing LAN lobby UI/logic into reusable `LobbyPanel`; shell
  Multiplayer tab embeds it (`show_back_buttons=false`, session stays open while
  switching tabs), standalone `lobby.tscn` wraps it with the old header/back
  buttons and tests. Host/join, version handshake/chip, copyable address,
  4-step guide, live slots, active merc preview, lock-in/start and disconnect
  behavior preserved; lobby connected state now keys off `SessionNet.peer`
  (avoids treating Godot's offline multiplayer peer as connected).
- **Other shared updates:** `UITheme.change_scene(owner, path)` records
  `last_scene_target` and scene-changes only inside the tree (headless-test
  friendly); Results Return/Deploy Again route to the command shell Deploy tab,
  Boot Play/Your Command route, Settings/Profile back buttons say Back to
  Command, `StoryCopy` copy references Command Post/Recruit tabs; optional
  `UITheme.style_option_button` compact option styling; `GameState.shell_tab_request`
  consumed once by the shell and reset with new/delete profile; Python
  `AppFlow` updated to Deploy(HUB) -> Contracts -> Armory -> Loading -> Mission
  -> Results -> HUB (with Loading -> HUB failure return).
- **Evidence:** GDScript `ui_screens_revamp_test.gd` (shell tabs/platform/recruit
  3-pick-1/contracts map pins/armory deploy/loading target/routes), `ui_polish_test.gd`
  (chrome/tabs/flow/empty states, armory checklist, all 6 pages fit within
  1280x720 safe content incl. chrome), `mercenary_ui_test.gd` (platform/identity/
  customization), `ui_audio_hooks_test.gd` (shell tabs/armory buttons),
  `game_state_test.gd` (candidate pool determinism/pick/cap, appearance
  persistence/validation, shell tab request), `mercenary_model_preview_test.gd`
  (UPDATE_ONCE/disable/no idle process), `strategic_map_test.gd` (map rules/pins/
  hover/click/keyboard/contract reveal labels), `loading_screen_test.gd` (rules/
  resource plan/headless fast path/failure/retry/return/lobby+multiplayer
  loading handoff), `ui_theme_test.gd`; Python `test_ui_integration.py` updated
  flow tests. Local verification (2026-12-27): `verify` PASS; Python `639 passed`;
  coverage `96.70%` branch PASS; multiplayer harness 5/5 PASS; Godot 4.8
  GDScript `448 passed / 55 files`; ENet lobby+mission smokes PASS; real
  headless loading->Mission tree handoff PASS. Local Forward+ 1600x900 and
  1280x720 probes of all tabs/loading captured (temporary, not committed;
  real threaded loading completed in ~1.2-1.8 s with progress/status visible).
  Manual visual/focus QA at 1280x720/1920x1080, high-contrast/reduced-motion
  per-tab QA, reference-hardware menu perf and 2-PC LAN start through loading
  remain pending.

## Enemy Discovery, Fireteam Coordination & Fluid Weapon Handling (Implemented, 2026-12-27)

- **Weapon grip and character motion fixes:** rigged enemy/allied/ambient character
  weapons are now mounted body-relative (low-ready to shouldered aim blend, recoil
  kick, flinch dip) and gripped by both hands via a deterministic two-bone arm IK
  (`CharacterActor.apply_weapon_hold`/`CharacterAssetLibrary.bone_transform_in_space`),
  instead of following the raw animated hand bone (which swung the gun ~0.5 m per
  walk cycle). `CharacterActor` samples walk/run clips deterministically and blends
  idle/walk/run poses by actual distance travelled with smoothed weights; no
  per-frame AnimationPlayer resets. Material tint/hit flashes reuse surface
  override materials in place with a timed flash state instead of recreating
  materials/timers per hit; enemy animation/phase seeds are deterministic. Local
  Forward+ 1600x900-class rig probes (front + side, idle/walk/aim/recoil/flinch/MG)
  and headless numeric tests verify stable bounded weapon motion and hand-grip
  tolerances; playable mission visuals reuse the same path.
- **Fluid enemy movement (`EnemyAIRules`):** bounded horizontal acceleration/
  deceleration (`steer_horizontal`), bounded turn rate (`turn_yaw`), deterministic
  local spacing/separation, physics-ray obstacle steering/slide with stuck-timer
  side-step reorientation (no teleport), smooth terrain floor settling
  (`settle_ground_y`), stride-speed smoothing, and distance-driven pose sampling
  replace instant velocity/facing snaps. Enemies still honour the bounded local
  aggro/leash envelope; no NavMesh.
- **Progressive discovery/perception:** fixed mission enemy facing to the rig's +Z
  forward (previously perception used `-basis.z` while movement/weapons faced +Z,
  causing point-blank-only detection). Data-driven `enemies.json` fields
  `hearing_range`, `perception_gain`, and `squad_role` are validated by the Python
  loader (ranges 5-120 m, 0.25-3.0, leader/assault/support). Deterministic
  `discovery_step`/`awareness_signal`/`hearing_radius` drive progressive
  `patrol -> suspicious -> alert -> engage -> search -> patrol/regroup` awareness:
  distance/FOV/LOS/stance (crouch slower), movement/sprint, muzzle flash/firing,
  player gunfire/steps hearing, hard-contract scaling (1.18x gain, 0.82x bounded
  reaction), partial glimpses investigating the last-known/stimulus position,
  broken LOS -> search with timeout -> patrol, suppression -> regroup/withdraw,
  and hit-reaction awareness. HUD readability: `?` (suspicious/search) and `!`
  (alert/engage/regroup) world cue labels above aware enemies with LOS/range
  gating (hidden in briefing/pause/dead), plus conditional enemy label state tags.
- **Fireteams/small-unit coordination:** defenders are grouped by deterministic
  `build_squads` balanced spatial clustering into fireteams of 3-4 with a chosen
  leader; waves/reinforcements get their own squads. Squad members share contact
  awareness/stimulus radially (`share_targets`/`shared_awareness`), leaders also
  call out nearby non-squad allies, and engaged squads use deterministic bounding
  overwatch/swap phases, gunner/support suppression, rifleman flank-left/right
  pincers (wider angles and leader flanking on hard contracts), overwatch hold,
  and regroup/withdraw when wounded or suppressed. Throttled local event-feed
  callouts describe squad actions. Fireteam fields (`squad_id`, `squad_leader`,
  `squad_role`, `squad_tactic`) plus `awareness`, `ai_state_time`, `last_seen_pos`,
  `stimulus_pos`, `leash_radius`, `aggro_radius` replicate in host snapshots and
  clients rebuild squads/cues consistently; aim telegraph/accuracy/burst fairness
  (`EnemyCombatRules`), friendly-fire-disabled, no-regen, permadeath, bounded
  aggro/leash and audio/HUD hooks are unchanged.
- Evidence: new `tests/unit/enemy_squad_ai_test.gd` (6 tests: discovery signal/
  progression/loss/hearing, fireteam formation/comms/tactics/flank/fracture,
  bounded movement/turn/grounding/separation/avoidance, mission garrison squads/
  long-range discovery/share/callouts/snapshot client parity/hard scaling, rigged
  grip stability/IK/recoil/flinch/material reuse); updated
  `tests/unit/weapon_ai_backlog_test.gd` and Python
  `game/tests/integration/content/test_loaders_validation.py`; full GDScript
  suite 448 passed / 55 files; Python suite 639 passed; coverage gate 96.70%
  branch PASS; multiplayer harness 5/5; ENet lobby+mission headless smokes PASS;
  local Forward+ rig probe rendered (idle/walk/aim/recoil/flinch/MG front+side).
  Remaining gaps: no NavMesh route planning/squad path pathfinding, destructible
  cover, enemy projectile ballistics or authored aim/death clips; manual
  playtest balance/feel, callout/cue visual QA, and reference-GPU visual QA
  remain pending; WWII enemy uniform meshes still use tinted base soldier rigs.

## 2 km Historical Battlefield, Expanded POIs and Full-Map Detail (Implemented, 2026-12-27)

- **2 km map:** `wwii_shared_front` ("Normandy 1944: Cotentin Crossroads") uses
  `half_extent=1024`, `ground_size=2052`, `outer_terrain_extent=1536`,
  `outer_terrain_step=32`; 16 m playable heightfield grid (128x128 quads,
  32,768 triangles; cached mesh + trimesh; 32 boundary-wall segments; outer terrain
  mesh skips the playable interior so its coarser cells cannot poke through), 20
  hills, 6 depressions, 83 pads, heights -5.25..+29.43 m (sector centres
  12.01 / 25.39 / 11.39 / 5.19 m; pond basin -5.25 m), 34 deg max grade (grid peak
  ~31.3 deg), 67 roads, 47 fields, 23 mud patches, 52 craters, 35 puddles, 6 hamlets,
  18-point creek + marsh pond, Python/GDScript `TerrainHeight` parity fixture
  (33 mesh-sampled cases) with grid-accelerated deterministic road/pad lookup;
  runtime `height_at` returns exact triangulated-grid interpolation matching the
  rendered/collision mesh, and pond/creek carve protection keeps site pads from
  raising the water basin; camera far 3800 m, volumetric fog length 1600 m,
  cached conform meshes.
- **Map surface polish (2026-12-27):** new `ground_patch.gdshader` (same terrain
  layer recipes plus vertex-alpha edge feathering, world-space detail maps and
  single-surface gravel/cobble mode) drives feathered, terrain-conforming field,
  mud, crater, puddle, site-pad and road overlays with soft superellipse/radial
  falloff (large mud ellipses auto-subdivide instead of 20-gons; render priorities
  keep water over submerged ground overlays). Roads are merged into 3 meshes
  (`RoadNetwork/RoadSurfaces`, `RoadRuts`, `RoadPuddles`) with resampled terrain
  conformance, trimmed/merged polylines, feathered shoulders and junction caps at
  the central star junction. Pond water uses a subdivided depth-alpha shoreline
  mesh, protected basin contours, a calmer non-grid water shader and lighter
  murk/sky tone; terrain shader noise is rotated/domain-warped to remove blocky
  macro patches; church walls use weathered plaster instead of brick/rock tone.
- **Rural density (2026-12-27):** 6 deterministic grounded MultiMesh layers fill
  rural stretches and field/road gaps — `RuralBocage` (150 hedgerows on field side
  edges), `RuralTreeLines` (70 pines), `RuralOrchards` (~31 orchard bushes),
  `RuralStoneWalls` (50), `RuralFences` (45), `RuralTelegraphPoles` (48) — plus
  deterministic colliding checkpoint/farm-cart/ruin/convoy clusters and expanded
  env scatter (`EnvSolid_*` 576 -> 667; ground/foliage scatter raised within
  budget). All new detail clears spawns/objectives/extraction/roads/water/existing
  structures and stays grounded on the mesh-sampled surface. Crop rows are capped
  at 2,050; total MultiMesh instances 8,562-8,946 (including 384 depot rail
  sleepers; cap 9,000); world graph score max ~2,703 (cap 3,000); road meshing
  removed ~66 per-segment nodes.
- **Historical POIs (fictionally compressed; see
  `docs/design/HISTORICAL_MAP_REFERENCE.md`):** Sainte-Mère-Église Town Square
  (plaster-walled church + steeple + cobbled square/fountain + 11 enterable buildings +
  model blocks/ruins/orchards), Pointe du Hoc Battery Ridge (10 enterable
  casemates/command post/bunkers + observation tower/gun pits/trench/wire/tank
  traps/craters), Vire Rail Marshalling Yard (4 tracks with multi-mesh sleepers
  and conforming rails, platform canopy, water tower, signals, locomotive/wagon
  hulks, 10 enterable station/warehouses/engine shed/gatehouse/sheds, artillery
  park), La Fière Causeway & Farmstead (marsh pond + creek, collidable stone road
  bridges/ramps, causeway walls, 10 enterable stone farmhouses/barns/cottages/
  sheds/ruins, orchard rows, dense bocage belts); central crossroads market
  hamlet (stalls, fountain, walled houses, fuel dump/aid post, signpost) + 6
  outlying farms.
- **Buildings/interiors:** 11 new building specs/types (church with collidable
  bell tower/spire, townhouse, stone house, casemate, command post,
  warehouse_large, engine_shed, station, stone_farmhouse, barn_large,
  orchard_cottage) with dimension-aware generic interiors and collidable
  furniture; 10-11 buildings per active/streamed POI (41 across map).
- **Scatter/budgets:** 667 solid `EnvSolid_*` colliders (up from 576; 576 in the
  pre-polish 2 km pass), 8,562-8,946 MultiMesh instances (cap 9,000), ~2,703 max
  world graph score (<=3000 budget), crops 2,050, field boundaries 498, distant
  forest 360, treeline 520, reeds 160, ground grass/rock/bush 1,960, rural detail
  layers 394, env glTF scatter ~2,700, depot rail sleepers 384.
- **Gameplay integration:** battlefield hotspots scale to larger sectors
  (52-110 m site radius clamp, 96 m crossroads; 5 hotspots/20 squads/60
  combatants); current mission flow (see the allied-camp/objective-chain section
  above) uses per-objective local defender squads + a 12-defender final key
  position (25-26 local enemies total), a 7-entry varied objective chain and
  the optional 3-wave +25% XP defense at the final key position; mission
  names/settings/descriptions updated (Sainte-Mère-Église Sweep, Pointe du Hoc
  Battery Raid, Vire Rail Yard Raid, La Fière Causeway Ambush); streaming
  radius 560 m.
- **Honest gaps:** manual reference-GPU performance profiling and full manual
  gameplay/visual QA remain pending; field/mud/crater/puddle/road overlays are
  feathered conforming meshes rather than a runtime terrain splat/alpha layer
  (still readable as overlays at extreme grazing close-ups), bunker/rail geometry
  remains simple boxy procedural work, terrain/water shading is procedural and
  stylized at distance, and marsh water tone is now muted olive/grey rather than
  black but still reads flat up close.
- **Evidence for polish pass:** `tests/unit/map_grounding_geometry_density_test.gd`
  (5 tests: mesh-sampled `TerrainHeight` parity, merged conforming roads/hub caps,
  feathered overlays, pond basin/shoreline alpha, rural layer grounding/clearance/
  determinism/budgets incl. rail sleepers); updated
  `mission_world_realism_test.gd` (ground patch shader feature/weather tests,
  water bank material), Python
  `test_maps_missions_validation.py::test_terrain_height_matches_sampled_mesh_grid_and_protects_water`;
  local Forward+ 1600x900 probes for all four POIs (overview/approach/landmark/
  interior), central crossroads, fields/mud patches, pond/creek/bridge, building
  exterior/interior and rural gaps.

## Release/Updater Truth, Rollback, and Local QA (Implemented, Manual Sign-Off Pending)

- **Updater release flow (`update.ps1`):** resolves the remote `VERSION` and
  prefers the versioned release asset
  (`releases/download/v<version>/Janus-<version>.zip` + manifest +
  `SHA256SUMS.txt`), verifies package/manifest SHA-256, manifest schema/version/
  package metadata, and every manifest file hash before applying. Overwritten
  files are backed up to a temp transaction directory and restored on any
  apply/verification failure (`Update failed; previous files were restored`).
  Clean git installs fall back to `git pull --ff-only`; if a release asset is
  unavailable (or git pull fails), a documented main-archive fallback applies
  with the same backup/rollback and no checksum warning. The update path never
  runs `git reset --hard`; dirty git installs cancel unless `-Force` is passed,
  and even then only overlay files without resetting git. Preserves `.git`,
  `.venv`, `.godot`, and `tools/godot`; local saves live outside the install
  folder (`%APPDATA%\Godot\app_userdata\Janus`) and are untouched. Status JSON
  reports progress/errors/rollback and the final `source` (`release:<version>`,
  `git`, or `main_archive_fallback`). `-SkipPostSteps` exists for fixture tests.
- **Installer (`tools/installer/Installer.cs`, rebuilt to
  `site/Janus-Setup.exe`):** looks up remote `VERSION`, downloads/verifies the
  same versioned release package + manifest + checksums, backs up/rolls back
  overwritten game files on apply failure, preserves local runtime dirs, and
  falls back to the main archive with a clear warning when no release artifact
  is published. Manual clean-PC/uninstall/repair smoke remains pending.
- **Local QA/diagnostics (`tools/playtest_check.py`):** stdlib-only, offline,
  no telemetry. `checks` runs verify/test/coverage/harness/release
  build+verify and (when Godot 4.8 is found or `--godot`/`GODOT_BIN` is given)
  Godot tests + ENet lobby/mission smokes, summarizing PASS/FAIL/SKIP;
  `release` builds/verifies release artifacts; `save` inspects local
  save/journal/backups (read-only, `--json`), exports a local backup copy
  (`--backup-out`), and restores the newest valid backup over a corrupt
  `save.json` while preserving `save.json.corrupt-<timestamp>` (`--recover`);
  `checklist` prints manual QA items and local paths.
- **Truth docs & site:** `docs/PLAYTEST.md` (install/update, controls, automated
  commands, local save/log/diagnostic paths, manual checklists for
  mouse/focus, combat, installer/update, saves, 2-PC LAN, reference-GPU
  perf/visuals, accessibility, audio listening), `docs/KNOWN_ISSUES.md`,
  `docs/RELEASE_CHECKLIST.md`, `docs/RELEASE_NOTES.md`, updated
  README/V1_AUDIT/V1_BACKLOG with per-item truth status, and
  `site/index.html` displays the current `VERSION` with an early-playtest
  notice, known gaps, controls, save path, and download/update caveats.
- Evidence: `game/tests/unit/tools/test_updater_scripts.py` (script contracts +
  PowerShell syntax parse + Windows local-fixture tests for verified release
  apply, tamper rejection, rollback, and main-archive fallback),
  `game/tests/unit/tools/test_playtest_check.py` (save inspection/recovery/
  backup, path defaults, injected gate runs, release CLI, checklist),
  `game/tests/unit/tools/test_build_release.py`,
  `game/tests/unit/tools/test_release_docs.py` (site/README/docs version/truth
  links), `game/tests/unit/tools/test_launch_scripts.py`; CI `windows-scripts`
  job runs PowerShell/installer compile/tool tests on `windows-latest`, and
  `static` builds+verifies a release package. **Local truth-pass run
  (2026-12-27):** `verify` PASS; Python `639 passed`; coverage `96.70%` branch
  PASS; multiplayer harness 5/5 PASS; Godot 4.8 `--import` + GDScript
  `448 passed / 55 files`; ENet lobby + mission smokes PASS; release
  build+verify PASS; PowerShell parser checks, `csc.exe` installer
  rebuild (`site/Janus-Setup.exe`), Windows updater fixture tests
  (apply/tamper/rollback/fallback), and hidden-launch marker smoke PASS.
  Remaining manual gaps: published GitHub release assets, clean-PC installer,
  full self-update + auto-relaunch on an installed copy, 2-PC LAN,
  reference-GPU perf/visual QA, onboarding visual QA, and synthetic-audio listening QA (manual pass now unblocked).

## Audio, Settings & Accessibility (Implemented, Manual Listening QA Pending)

- **Generated diagnostic audio:** `tools/build_audio_assets.py` deterministically
  synthesizes 52 mono 16-bit PCM WAVs at 22,050 Hz in `game/assets/audio/`
  (~3.86 MB, 15 MB budget, stdlib only, `--list/--out/--check`): 5 per-weapon
  player gunshots + 2 enemy fire variants, 4 reload variants + bolt/empty/ADS
  handling, dirt/metal/wood/gear-thud impacts, 2 bullet whiz variants, 3 walk +
  crouch/sprint footsteps, jump gear/landing thud, UI hover/click/confirm/back/
  error, radio beep/briefing cue/extraction/hold/wave cues, 6 seamless ambient
  loops (wind/rain/mud/fire/distant artillery/remote gunfire), 4 distant battle
  one-shots, 3 muted music layers + extract/debrief stings. Assets are synthetic
  diagnostics, not recorded sound. See `docs/design/AUDIO.md`.
- **Runtime audio architecture:** `AudioRules` (pure settings/catalog/mapping/
  keybind rules) + `AudioManager` autoload (`project.godot`, after `GameState`):
  creates Master/Music/SFX/Ambient/UI buses with Master routing, pools 12 2D +
  20 pooled `AudioStreamPlayer3D` voices with inverse-distance attenuation,
  unit size/max distance, pitch/gain jitter and per-sound priority specs; loop
  layers with smoothed gain crossfades; emphasis/focus pause ducking; headless
  safe (streams still load and stats record outside the scene tree without
  node playback errors); test hooks for bus/gain/voice/play-count assertions.
- **Mission wiring (small isolated hooks in `mission.gd`):** player weapon fire
  per weapon id, reload/bolt/empty/ADS, low-ammo radio warning; enemy MG/rifle
  fire 3D, near-miss whiz/hit thud; impact surface selection (dirt/metal/wood/
  thud) on impact FX; stride-driven footsteps (walk/crouch/sprint), jump gear,
  landing thud; briefing cue, objective-complete/extraction/defense-wave/held
  cues, assault-proximity/downed/revived/dead/radio messages as HUD subtitle
  lines gated by the subtitles setting; dynamic music states
  briefing/travel/combat/defense/extract/debrief with fade; weather-driven
  ambient mix (rain/wetness wind+mud, fire, distant artillery/remote gunfire)
  and ambient-battle event one-shots; pause/focus ducking; reduced-motion scales
  mission camera view motion to 0.35x. Gameplay rules/damage/ammo unchanged.
- **Settings & accessibility screen/state:** `game/src/ui/settings.gd`
  expanded and compact enough for 1280x720; persisted through
  `GameState.update_settings`/`SaveService` (`AudioRules.default_settings`
  defaults; legacy `sound_enabled` migrates to `muted`): Master/Music/SFX/
  Ambient/UI volume sliders 0-100 with live preview, mute-all, mouse
  sensitivity 0.05-2.00, invert Y, FOV slider 65-100 (applied in mission,
  ADS scaled), fullscreen, VSync, high-contrast UI, reduced motion, radio
  subtitles toggle, and rebindable primary keys for 8 InputMap actions
  (move forward/back/left/right, interact, crouch, sprint, jump) with click-
  to-capture, Esc cancel, Reset Keys, and apply-on-save; control reference rows
  reflect current keybinds. `UITheme` wires hover/press sounds for all
  theme-styled buttons across Boot/Hub/Armory/Lobby/Settings/Results, applies
  high-contrast text/panel boosts, skips entrance fades under reduced motion;
  Results enters debrief music and plays the extract/debrief sting.
- Evidence: Python `test_build_audio_assets.py` (8 tests: registry, WAV
  headers/levels/DC, loop length+seams, weapon transients, UI/step/ambient
  balance, determinism/check roundtrip, committed sync + 3.86 MB/15 MB budget,
  CLI); GDScript `audio_assets_test.gd` (4, WAV import/mono/lengths/specs/buses/
  autoload), `audio_rules_test.gd` (6, normalization/clamping/migration/bus dB/
  music+ambient targets/mappings/keybinds), `audio_manager_test.gd` (6, bus
  gains/mute, focus/pause ducking, pooled playback/no node leaks, music fade,
  ambient layers, stings), `mission_audio_test.gd` (5, fire/reload/empty/
  impacts, enemy fire/whiz/thud, radio subtitles/pause ducking, weather/defense/
  extract/debrief state, ambient battle sync), `settings_accessibility_test.gd`
  (5, controls/persistence/live preview/apply, rebinding, GameState normalize/
  save, high contrast/reduced motion/FOV/invert-Y), `ui_audio_hooks_test.gd`
  (5, all menu screens hover/press wiring + Results stings).
- Gaps: synthetic waveforms are not final recorded SFX/foley; no original VO or
  ally/enemy spoken barks; no insects/birds or radio-static loop; manual
  listening/spatialization/mix QA pending (checklist in `docs/design/AUDIO.md`);
  no resolution/quality presets, subtitle size/background, UI scale or full
  axis/gamepad rebinding; 2-PC LAN audio continuity not manually checked.

## New-Player Onboarding, Contextual Help, Profile/Diagnostics & Narrative Voice (Implemented)

- **Skippable first-run onboarding / field manual:** `game/src/rules/story_copy.gd`
  (central narrative/onboarding/debrief copy), `game/src/rules/onboarding_rules.gd`
  (pure persisted onboarding state: `seen`, `dont_show_again`, `completed`,
  `last_step`, `replays`), and `game/src/ui/onboarding_overlay.gd` (9-step
  card overlay covering company/era framing, WASD/mouse/jump/sprint/crouch,
  LMB shoot + RMB ADS with no permanent reticle dot, R reload, hold-E
  interact/optional defense, downed/revive/no regen, permadeath/roster cap,
  extraction, pause/help; Back/Next/Skip, Don't show again checkbox, keyboard
  arrows/Esc, mouse-focusable buttons). Boot auto-opens the briefing once when
  the profile has not seen/skipped it (existing saves without the flag count as
  not seen; never auto-opened in headless); Boot and Hub expose `Field Manual`
  replay buttons; the mission pause menu has `Field Manual / Controls` opening
  the same manual as an overlay above pause; onboarding flags persist in the
  local profile and reset on a new profile. Headless/tests never show an
  automatic blocker; skipping/don't-show-again stops auto-opening, manual
  replay is always available.
- **Contextual in-mission hints + transition clarity:** `game/src/rules/contextual_help.gd`
  pure one-shot/rate-limited hints (first-steps control reminder, low health/no
  regen, low/empty ammo while not reloading, downed bleed-out/revive, nearby
  downed teammate, optional defense offer, extraction-ready) routed through the
  existing compact event feed (0.25 s check, suppressed during briefing/pause/
  leave, deduped in memory); pause overlay now lists controls and abort
  consequence (`no XP or rewards; survivors return; fallen stay lost`), pause
  Esc closes an opened manual before unpausing, and `_mark_leaving` clears
  queued shot/trigger/aim/sprint-fire/jump timers + releases mouse capture.
  `GameState.last_result_cause` records truthful cause codes (aborted_pause,
  active_merc_killed, squad_wiped, all_dead, extracted/partial) in the profile
  and journal; Results shows cause, consequence, objective completion/remaining,
  survivor count and lost mercenary names (from `lost_mercenaries`) plus existing
  reward/XP/unlock/manifest panels.
- **Profile / save / backup / diagnostics UX (local-only, single-profile policy):**
  `SaveService` adds load-status messaging (loaded/fresh/backup_recovered/
  default), custom-path backup listing/sorting, valid-backup lookup, archive,
  delete-all and save-status summary; `GameState` adds `new_profile` (archives
  previous save as backup; fresh roster/progress/journal; keeps local settings),
  `delete_profile` (removes save/journal/backups then starts fresh), `restore_latest_backup`,
  `journal_summary`, `build_diagnostics_report` and `export_diagnostics`
  (`user://diagnostics-*.json`, local-only, no telemetry/cloud). New
  `game/src/ui/profile.gd`/`profile.tscn` screen (reachable from Boot and Hub)
  shows profile/save/journal absolute paths, backup count/latest backup, load/save
  status, read-only diagnostics JSON, recent journal, confirm-gated New Profile /
  Delete Save / Restore Latest Backup / Re-arm First-Run Tutorial, Save Now, and
  Export Diagnostics; `settings.gd` untouched.
- **Narrative/worldbuilding voice:** Boot/Hub/Armory/Lobby/Mission briefing/
  Results/Profile/onboarding copy now consistently frame the player as the
  **Janus Company** - an interdimensional mercenary company of elite operators
  pulled from their own eras, currently contracted into occupied WWII Normandy
  (1944) - with grounded control/tip/outcome language; existing WWII-only era
  pool (`IdentityRules.ORIGIN_ERAS`) unchanged; copy avoids sci-fi/cyborg or
  developer-jargon terms and stays concise.
- Evidence: `tests/unit/onboarding_help_test.gd` (11 tests: copy catalog/voice
  invariants, onboarding state transitions + profile persistence, overlay
  navigation/skip/don't-show/replay, Boot/Hub entry wiring, contextual hint
  priorities/cooldowns/one-shot + mission tick/pause manual/Esc routing, failure
  cause/abort consequence/leaving input reset, Results cause/objectives/losses);
  `tests/unit/profile_diagnostics_test.gd` (5 tests: custom-path backup/recovery/
  status/delete/load-status, GameState new/delete/restore/settings/archive,
  diagnostics report/export/journal summary, profile screen UI actions/layout
  fit); full GDScript suite 448 passed / 55 files; Python suite 639 passed;
  coverage gate passes (96.70%). Remaining gaps: manual visual/UX playtest of
  the new overlays/screens at 1280x720/1920x1080, no separate 3D training range
  (onboarding is briefing/field-manual cards + contextual hints), profile UI is
  single-profile by design, diagnostics bundle is local JSON only.

## Runtime Co-op Revive Parity (Implemented 2026-12-27)

- **Canonical revive math:** `CombatRules` adds pure helpers
  `can_revive_class`, `is_downed_health`, and `revive_health_result` shared by
  `perform_revive` and the mission runtime; Support-only, canonical
  `REVIVE_HEALTH_COST` (25), `REVIVE_MAX_HEAL` (50), target-max-health cap, and
  downed `<25%` checks stay in `game/src/core/combat.py` /
  `game/src/rules/combat_rules.gd` with no duplicated constants.
- **Host-authoritative co-op revive:** mission clients register their active
  mercenary class and max health with the host (`_request_register_merc_rpc` /
  `_host_register_peer_merc`, validated class/health, idempotent and immutable
  after first registration); `_request_revive_rpc` derives the reviver from the
  authenticated remote sender. `_host_validate_revive_request` rejects
  non-host/non-server peers, invalid/self/unknown/disconnected/freed peers,
  non-Support revivers, dead or downed revivers, dead/non-downed targets,
  targets at or above the canonical downed threshold, revivers at or below the
  25-health cost, and pairs farther than 2.5 m. `_host_revive_player` applies
  the canonical 25-health reviver cost and `min(50, target.max_health -
  target.health)` heal, broadcasts reviver and target state via
  `_apply_player_state`, and preserves revive chime/radio feedback. Repeat
  revives reject because the target transitions to alive; self-revive and
  friendly-fire remain impossible. Local `_near_downed_peer()`/prompt only
  offers revive for a living local Support mercenary above cost (clients get
  no non-Support revive prompt); solo/offline flow remains unchanged (no peer
  revive, zero HP still ends the deployment). Field Manual and contextual
  downed copy now name Support-only revival.
- Evidence: `tests/unit/mission_revive_parity_test.gd` (8 tests: helper
  cost/cap/downed parity, Support revive accepted with cost/cap and repeat
  rejection, class/max-health registration validation/immutability, non-Support
  and unregistered reviver rejection, self/dead/downed/weak/target-state
  rejection, range/freed-target rejection, disconnected peer cleanup, solo
  unchanged + local prompt Support/cost gating); `tests/unit/combat_rules_test.gd`,
  `tests/unit/onboarding_help_test.gd`; full GDScript suite 448 passed / 54
  files; Python suite 639 passed; branch coverage 96.70% PASS; harness 5/5;
  ENet lobby+mission smokes pass.
- Remaining gaps: player-side incoming damage armor reduction and runtime
  downed `<25%` threshold parity for damage are still missing (V1-042 stays
  open); manual 2-PC LAN revive QA remains pending.

## Combat Weapon Fidelity & Enemy AI Roles (Implemented 2026-12-27)

- **Data-driven weapon fire modes and ammo pools:** `weapons.json` now declares
  `fire_modes` (single/burst/auto; M1 Garand, pistol and shotgun single-only, MG
  Browning auto-only, M1918 Enfield single/burst) plus `reserve_ammo` and burst
  rounds; `B` cycles available modes with HUD `SEMI`/`BURST`/`AUTO` indicator.
  Reloads draw from reserve pools with partial-magazine fills, block full-mag/empty
  reserve reloads, reset bursts, and show `NO AMMO`/`NO RESERVE` states. Host
  validation rejects invalid fire modes and rate/ammo spoofing, tracks per-peer
  reserve, enforces reload lockout/partial reloads, and snapshots ammo/reserve back
  to clients. Recoil/spread/drop/zone/armor/shotgun pellet ballistics are unchanged.
- **Enemy roles, perception, cover and suppression:** data-driven roles
  (`infantry`/`leader`/`gunner`, vision/FOV/cover radius/preferred range) in
  `enemies.json`; deterministic `EnemyAIRules` perception states
  (`patrol/alert/search/engage/regroup`), FOV/LOS gating, leader local comms,
  cover candidate/selection helper, role movement behaviors (gunner suppression
  hold, leader advance/flank, infantry cover peek/advance, regroup/withdraw under
  suppression or low health) and bounded local cover probing using physics
  raycasts against existing world colliders (no NavMesh; headless/no-world probes
  fail closed to strafing/hold). Suppressed enemies cancel aim/fire; hits stagger,
  worsen suppression and update conditional labels with role/state tags; death
  keeps the procedural corpse fall/dropped-weapon feedback (gunner drops MG,
  officers drop rifles). Missed enemy shots spawn deterministic near-miss offsets
  and throttled HUD whiz-by/suppression event-feed feedback without damage.
  Aggro/leash, friendly-fire-disabled and fairness aim/accuracy/burst rules are
  preserved; snapshots carry AI role/state/cover/suppression plus ammo/reserve.
- Evidence: `tests/unit/weapon_ai_backlog_test.gd` (6 tests), updated
  `mission_hud_test`/`mission_input_test` assertions, Python ballistic/content
  validation tests + regenerated parity fixture, GDScript suite 448 passed / 54
  files, Python suite 639 passed, coverage gate >=95% (96.70%), harness 5/5,
  ENet lobby+mission smokes pass. Gaps: manual feel/cover/balance QA, enemy
  projectile ballistics, bullet penetration/ricochet, NavMesh pathfinding.

## Era Character Pools & Static Unarmed Portraits (Implemented)

- **Era-pool roster:** removed cyborg/sci-fi/mannequin assets (`cyberpunk_merc`,
  `sci_fi_soldier`, `man_base`, `woman_base`) and added five locally committed
  CC0 human 1940s-era characters (`female_pilot`, `mechanic`,
  `jungle_explorer`, `female_mechanic`, `fisherman`, 4K PBR, 300k tris,
  shared 24-bone rig); `modern_soldier`/`female_soldier` remain human combat
  rigs for enemies/allies. Total character payload ~96.3 MiB under budget.
- **Random-era-ready identity:** `MercenaryData.origin_era` (persisted and
  deterministically migrated), `IdentityRules.ORIGIN_ERAS` (`["wwii"]` now),
  `IdentityRules.origin_era_label`, and `CharacterAssetLibrary` era pools
  (`CHARACTER_ERA_IDS`, `ERA_CHARACTER_POOLS`, `era_pool`, `mercenary_era_for`,
  gender-matched deterministic `mercenary_asset_for`). Only WWII is enabled
  now; adding future eras makes recruited portraits randomly draw from era
  pools like elite heroes pulled from their own eras. Recruit reveal, Hub and
  Armory display the era.
- **Static unarmed showroom portraits:** Boot/Hub/Armory/Lobby/recruit/Results
  `MercenaryModelPreview` defaults to a still idle frame with no weapon and no
  auto-spin (drag rotate remains); preview rebuild clears old surface
  overrides before freeing shared-asset rigs. Mission actors still animate and
  hold hand-mounted guns.
- Evidence: GDScript 448 passed / 55 files; Python identity/roster/save + full
  suite passes; local Forward+ probes of seven source characters and static
  unarmed showroom portraits. Remaining gaps: WWII enemy uniforms, aimed
  animation clips, full era outfit set swaps.

## Core Gameplay, HUD and Scene Quality Pass (Implemented)

- **Readable, fair enemy fire:** `game/src/rules/enemy_combat_rules.gd` (deterministic
  enemy attack rules) + `mission.gd` integrate a 0.62-0.90 s aim telegraph
  (`AimGlint` muzzle bead, reduced strafing while aiming, gun/shoulder raise
  through the rig pose), deterministic accuracy rolls (0.10-0.70 hit chance scaled
  by distance, target movement, sprint and crouch; crouched target height lowers
  the LOS ray so low cover matters), distance-damaged hits (1.0-0.65 scale), and
  burst cadence (soldier 1, sergeant 2, MG 3 shots at 0.20 s spacing, then
  2.5-3.5 s recovery). Misses fire an offset tracer with no damage/feedback;
  confirmed hits keep existing damage flash/directional cue and invulnerability
  window. Aggro/leash, friendly-fire disabled, host-authoritative HP/downed/
  revive and co-op RPCs are unchanged; contact damage still applies separately.
- **Enemy label declutter:** enemy 3D name/HP labels and health bars start hidden
  and appear only for recently damaged, aimed-at (within a 10-degree cone and
  48 m), or very near living targets with LOS, fading/shrinking with distance and
  hiding on death/clients' dead snapshots (garrison exteriors stay clean).
- **Character weapons and era portraits:** mission rigged actors (allies, enemies, officers, ambient battlefield actors) mount their class weapon at the animated `RightHand` bone position via `CharacterAssetLibrary.hand_anchor_in_space` with body-relative low-ready/aim/recoil/flinch orientation; enemies visibly hold their guns. Showroom/character portraits (`MercenaryModelPreview` in Boot, Hub, Armory, Lobby, recruit reveal, Results cards) now stand still (static idle, no auto-spin by default) and render **no weapon** (rigged, legacy and fallback paths).
- **Weapon handling edge cases:** sprint-to-fire delay (0.18 s) with a queued
  shot, firing holds the weapon out of sprint, semi-auto remains press-per-shot
  while MG sustains held fire, reloading cancels the pending shot and shows
  progress, ADS/crouch/movement spread and recoil recovery unchanged; brighter/
  thicker tracers for projectile readability.
- **HUD markers and overlays:** extraction marker is hidden until extraction is
  the active/completed stage and no longer duplicates the extract objective
  marker; extraction marker/waypoint now use the real pad world position (was
  reading a zero local offset); markers clamp to a safe band clear of the
  top/bottom corner clusters and off-screen label edges at 1280x720-1920x1080;
  briefing and pause overlays use centered `CenterContainer` + shared `UITheme`
  panels/buttons (previously anchored off-center and clipped); client bleed-out
  timers count down visually without taking host transition authority.
- **Scene polish verified in local Forward+ probes:** fixed the weather fog
  density clamp bug (was forcing every preset to `0.006`; now `0.0003-0.002`, so
  outdoor scenes read clearly with restrained haze), replaced planar-stretched
  sky clouds with direction-sphere 3D fbm (no radial streak banding/seams),
  blended field overlay tints/parameters into the surrounding terrain and
  reduced site-pad contrast (no hard rectangle bands), lifted terrain wet/AO
  readability, finer farmhouse plaster tiling, and hid 3D objective/extraction
  labels until near the interaction (HUD markers/waypoint still guide).
  Local 1600x900 and 1920x1080 probes captured all four POIs, interiors,
  combat, briefing, pause and extraction-marker clamping; reference-hardware
  manual visual/perf QA remains pending.
- Evidence: `tests/unit/enemy_combat_test.gd` (6 tests: rules bounds/determinism,
  telegraph/accuracy/burst/cancel, conditional labels, sprint-to-fire/semi-vs-
  auto/reload cancel, client bleed-out display), updated `mission_hud_test.gd`
  (14 tests incl. new marker plan, marker safe clamp, extraction pad position),
  full GDScript suite 448 passed / 55 files; Python suite 639 passed; coverage
  gate 96.70% (>=95%).

## Living Two-Sided Battlefield & Assault/Defense Missions (Implemented)

- **Living two-sided battle:** `game/src/rules/battlefield_rules.gd` (pure deterministic seeded rules) + `game/src/ui/battlefield_runtime.gd` (LOD actor/FX runtime) simulate ongoing Allied vs German squads across the four large POIs and central crossroads (5 hotspots, 20 squads, 60 combatants) with firefights, casualties, 32 s local replacements, sector capture progress/control flips and a 205 m streaming radius (max 2 sectors / 24 rigged actors), visible tracers/corpses/feed notices and host-authoritative compact snapshot replication. Distant sectors stay rules-only and keep fighting when the player is elsewhere.
- **Bounded mission enemy aggro:** mission defenders hold/patrol their local post, engage only within 32-52 m aggro + 58 m assault-position leash, are alerted by player gunfire only within 42 m, and counterattack wave units advance on the captured position within a 76 m leash; no map-wide beeline chase.
- **Mission structure (all 4 missions, updated 2026-12-27):** see the allied-camp/objective-chain section at the top of this file for the current data-driven camp + 7-entry varied objective chain + per-objective defender squads + 12-defender final key position + optional 3-wave defense (+25% XP) flow; the older 2-objective capture->extract/18-defender summary in this historical block is superseded.
- Evidence: `tests/unit/battlefield_test.gd` (8), `tests/unit/mission_assault_defense_test.gd` (12, updated to the camp/varied-objective-chain flow), updated `map_site_layout_test.gd`, `map_elevation_test.gd`, `mission_realism_test.gd`, `mission_rules_test.gd`, `mission_hud_test.gd`, `mission_input_test.gd`, `progression_rules_test.gd`, Python mission/progression/content tests, current full-suite/coverage counts in the allied-camp section above, headless lobby+mission ENet smokes pass, temporary Forward+ probes rendered camp/route/objective shots. Design: `docs/design/LIVING_BATTLEFIELD.md` and `docs/design/CORE_MISSIONS.md`. Remaining gaps: manual reference-hardware perf/manual LAN visual QA, ambient actor player-targeting intentionally excluded (friendly fire invariant), synthetic audio is implemented; NavMesh remains open.

## Implemented and Tested

### Python deterministic core and tooling

| Area | Location | Evidence / notes |
|------|----------|------------------|
| Roster, recruitment probabilities (1/15 rare baseline), class capacities, roster cap 3 | `game/src/core/roster.py` | `game/tests/unit/core/test_roster_recruitment.py` |
| Deterministic mercenary identity/appearance generation: historical names, callsigns, origin/background, skin tone, uniform palette, helmet/gear/class model variants; seeded from uuid, per-roster duplicate avoidance, legacy entries migrated | `game/src/core/identity.py`, `game/src/core/roster.py` | `game/tests/unit/core/test_identity.py`, `game/tests/unit/core/test_roster_identity.py`, `game/tests/integration/platform_services/test_mercenary_persistence.py` |
| Combat rules: damage range, 25% armor reduction per point (min 1), friendly-fire disabled, downed <25%, bleed-out, support-only revive | `game/src/core/combat.py` | `game/tests/unit/core/test_combat_damage.py` |
| Deterministic combat ballistics: per-weapon recoil impulse/growth/ADS scaling/recovery/horizontal bias, spread (hip/ADS/move/crouch/bloom), cone spread, body-zone hitboxes (head/torso/arms/legs with local ray-sphere/AABB + swept segment hits), location damage multipliers (head 2.75x with half armor effectiveness, torso 1.0x, arm 0.70x, leg 0.65x), distance falloff, shotgun pellet split, wall/obstruction max-distance and dead-target ignore; per-weapon validated projectile exterior ballistics (`bullet_speed`, `bullet_gravity` 9.81, `bullet_drag`, `projectile_lifetime`, `projectile_range`) with exact analytic gravity/drag advance, reach time/drop at distance, sampled trajectory simulation (range/time/ground limits) and deterministic seeded spread; GDScript mirror + shared golden parity fixture | `game/src/core/ballistics.py`, `game/src/rules/combat_ballistics.gd`, `game/tests/parity/combat_ballistics_cases.json`, `tools/build_combat_parity_fixtures.py` | `game/tests/unit/core/test_combat_ballistics.py`, `tests/unit/combat_overhaul_test.gd` |
| Contracts: 2-3 hidden options bound to distinct era mission records (`mission_id`, semantic/fallback IDs), reward multiplier scaling/cap, deployment state machine | `game/src/core/contracts.py` | `game/tests/unit/core/test_contracts_missions.py`, `game/tests/integration/core/test_combat_vertical_slice.py` |
| Missions: sequential objectives, extraction gating, end-state classification | `game/src/core/missions.py` | `game/tests/unit/core/test_contracts_missions.py` |
| Progression, mission rewards, player XP/levels, specialization unlocks/effects: deterministic breakdown for completed/partial/failed/all_dead/aborted (120 base XP per extracted survivor x contract multiplier x 1.25 hard bonus x 1+optional defense bonus percent x partial extracted/eligible-survivor factor + stacking +5%/+10% specialization mission-XP bonuses; 60 base player XP with 0.5 partial factor, optionally scaled by the same defense bonus; zero on failed/all_dead/aborted), persisted `player_xp`/derived `player_level` with legacy-level migration and corrupt-field fallback, derived/persisted `unlocked_specializations`, `should_apply_mission_rewards` idempotency guard + persisted last reward summary, shared Python/GDScript parity fixture | `game/src/core/progression.py`, `game/src/rules/progression_rules.gd`, `game/tests/parity/rewards_progression_cases.json` | `game/tests/unit/core/test_mission_rewards.py`, `game/tests/unit/core/test_progression_xp.py`, `game/tests/integration/core/test_paper_loop.py`, `tests/unit/progression_rules_test.gd` |
| Host-authoritative session state model: handshake versions, lock-in gating, 1 host + 6 clients max, late-join rejection, host-loss ending, disconnect freeze | `game/src/net/transport.py` | `game/tests/unit/core/test_net_session.py`, deterministic harness |
| App screen flow model: Deploy (HUB) -> Contracts -> Armory -> Loading -> Mission -> Results -> HUB (Loading failure -> HUB) | `game/src/app/main.py` | `game/tests/integration/core/test_ui_integration.py` |
| Content loaders + validation: **active WW1** catalogs (era `ww1`, 10 weapons, 8 British/German enemies, shared `ancre_trois_tilleuls` map + `juniper_pocket` site, 2 side-selectable orders; strict WW1 schema/cross-reference + active order binding) plus temporary legacy migration validation for `legacy_ww2_{eras,weapons,enemies,maps,missions}.json` (legacy maps/missions retained only for the legacy mission scene/tests) | `game/src/content/loaders.py`, `game/src/content/ww1_validation.py`, `game/data/*.json`, `game/data/legacy_ww2_*.json`, `tools/validate_content.py` | `game/tests/integration/content/test_loaders_validation.py`, `test_ww1_validation.py`, `test_maps_missions_validation.py`, `tools/validate_content.py` |
| Local save system: schema v3 (`era_pref=ww1`) with hard reset of v2 profiles/backups/journal on WW1 activation, atomic write, v3 backup rotation/recovery, corruption/schema errors, journal helpers, mercenary identity and active-merc persistence, default `player_xp=0`/`player_level=1`, optional reward summary/claimed fields | `game/src/platform_services/save.py`, `game/src/core/roster.py` | `game/tests/integration/platform_services/test_save_service.py`, `test_mercenary_persistence.py`, integration tests |
| Structured JSONL logging helper | `game/src/platform_services/logging.py` | `game/tests/unit/platform_services/test_logging.py` |
| Deterministic multiplayer scenario harness (in-process state machine; no sockets/Godot) | `game/tests/harness/test_multiplayer.py` | 5 passing scenarios, pytest + CI `multiplayer` job |
| Repo guardrails, content validator, dev CLI | `tools/check_architecture.py`, `tools/validate_content.py`, `tools/dev.py` | `game/tests/unit/tools/test_repo_guardrails.py` |
| Coverage gate: branch coverage over `game/src` >= 95% | `.coveragerc`, `tools/dev.py coverage` | CI `coverage` job; current measured baseline 96.70% |
| Deterministic 3D asset generator: 54 models (5 world weapons, 5 view weapons, 9 modular soldier parts, 3 full soldiers, 32 props/landmarks incl. village house/chapel/barn/well/haystack/cart/ruins/bunker/trench/artillery/wrecked truck/telegraph pole/tank trap/barbed wire/hedgerow/bush/rubble/stone wall/grass tuft) as OBJ + MTL with projected UVs and a muted palette; detailed geometry pass (~288.5k triangles, ~20.9 MB committed output) with beveled boxes, lathe/ring/loft/sweep/faceted-rock primitives, layered tiled roofs with eave/ridge detail, half-timber framing, brick/plaster damage and stone foundations, detailed weapons (sights, bolts, slings, pump/forend detail, scope), spoked wheels/under-carriage/artillery shield detail, and faceted rocks/foliage clusters; character realism escalation rebuilds all 9 modular soldier parts, 3 full soldiers and 5 view arms/weapons (~158.1k character tris / ~11.8 MB) with natural torso/limb proportions, sculpted cranium/jaw/cheekbones/brow/sockets/eyelids/eyes(iris/pupil)/nose/lips/ears/neck and style-varied faces, articulated gloved fingers/knuckles/thumbs with layered gauntlets/guards gripping weapons, folded sleeves/patch/cuff/watch detail, tunic collar/lapels/placket/buttons/pockets/pleats/belt/frame-buckle/pouches/Y-straps, Brodie/Stahlhelm/peaked officer cap headgear with rims/rivets/nets/scrim/chinstraps/piping/cord/badge, packs/bedroll/canteen/mess tin/entrenching tool/bayonet/grenades/gas mask bag/bandolier/map case/binoculars/holster, allied puttees vs enemy tall jackboots and welted boots with soles/heels/tread/laces/eyelets; full soldiers compose a same-silhouette LOD path (~15.0k-15.7k tris each); preserves model names/registry order, scale, ground origins, weapon/soldier orientation/attachment origins and material names | `tools/build_3d_assets.py`, `game/assets/models/` | `game/tests/unit/tools/test_build_3d_assets.py` (17 tests: registry, materials, muted palette, UV/directives, model bounds, triangle/byte detail budgets (<=340k tris / <=24 MB, <=1.5 MB/OBJ), orientation/origin conventions, enriched material identities, character anatomy/uniform/headgear/boot/glove/face/hand detail + silhouette regressions, full-figure/material identity guards against blockouts, finite/normalized geometry + loft/sweep/lathe/ring/rock primitive helpers, determinism, drift check) |
| Deterministic procedural texture generator: 85 PNGs = 20 grounded weathered tileable material sets (ground grass/mud/dirt; plaster, brick, concrete, wood, roof, metal, rock; foliage, fabric, water; plus 7 character PBR sets (30 PNGs): char_skin/char_wool/char_leather/char_helmet_paint 512px and char_canvas/char_weapon_wood/char_weapon_steel 256px, each with albedo+normal+roughness+AO and metallic for helmet paint/weapon steel) with sRGB albedo `<name>.png`, tangent-space normal `<name>_n.png`, grayscale roughness `<name>_r.png`, plus additive ambient-occlusion `<name>_ao.png` for 12 materials (including ground_dirt) and metallic `<name>_m.png` for roof/metal; high-resolution detail (512px ground sets + plaster/brick/concrete/wood/roof/metal/rock, 256px foliage/fabric/water; 1024x512 2:1 muted overcast sky panorama; 128x128 RGBA soft smoke sprite); all noise fields tile seamlessly using pixel-centre sampling; total committed output ~10.6 MB (~55 s generator time) | `tools/build_textures.py`, `game/assets/textures/` | `game/tests/unit/tools/test_build_textures.py` (15 tests: PNG validity, resolutions, normal maps, grounded variation, muted-palette/anti-cartoon/no-clipping guards, companion roughness/AO/metallic consistency, seamless tiling, weathering/cloud/smoke detail, multi-scale normal strength, sky/smoke softness, determinism, drift check, 15 MB budget, CLI); imported by `godot --import` |
| Versioned release packaging and verification: deterministic `Janus-<version>.zip` + `Janus-<version>.json` manifest (schema v1, source state, file manifest, package hash) + `SHA256SUMS.txt`; offline stdlib-only build/verify CLI (`--repo-root`, `--out-dir`, `--verify`), tracked-file selection via `git ls-files` with deterministic filesystem fallback and generated-artifact exclusions | `tools/build_release.py` | `game/tests/unit/tools/test_build_release.py` (10 tests: reproducibility, include/exclude + fallback, git source state, manifest/checksums, tamper/missing-file/metadata detection, CLI build/verify, validation errors) |

### Godot 4.8 client

| Area | Location | Evidence / notes |
|------|----------|------------------|
| Godot project + autoloads (`GameState`, `AudioManager`, `SessionNet`, `NetSmokeDriver`) and scenes: Boot, Command shell (`hub.tscn`: Deploy/Mercenaries/Recruit/Contracts/Armory/Multiplayer tabs), Lobby, Loading, Mission, Results, Settings, Profile | `project.godot`, `game/src/ui/*.tscn`, `game/src/ui/*.gd` | `tests/unit/bootstrap_smoke_test.gd`, `tests/unit/ui_screens_revamp_test.gd`, `tests/unit/onboarding_help_test.gd`, `tests/unit/profile_diagnostics_test.gd`, `tests/unit/loading_screen_test.gd`, CI `godot-tests` |
| New-player onboarding/contextual help + profile/save/diagnostics UX | `game/src/rules/story_copy.gd`, `game/src/rules/onboarding_rules.gd`, `game/src/rules/contextual_help.gd`, `game/src/ui/onboarding_overlay.gd`, `game/src/ui/profile.gd`/`.tscn`, `game/src/app/save_service.gd`, `game/src/app/game_state.gd`, Boot/Command shell/Results/Mission hooks | `tests/unit/onboarding_help_test.gd` (11), `tests/unit/profile_diagnostics_test.gd` (4), `tests/unit/mission_input_test.gd`; manual UX/visual QA pending |
| Atmospheric command-post UI declutter + procedural visuals | `game/src/ui/ui_theme.gd`, `game/src/ui/command_backdrop.gd`, `game/src/ui/command_glyph.gd`, `game/src/ui/{boot,hub,platform_bay,mercenary_model_preview,tactical_map,loading,lobby_panel,lobby,results,settings,profile,onboarding_overlay}.gd`, `game/src/rules/story_copy.gd` | Procedural-only operations-table visuals/glyph set, visual swatches/meters/pips, minimal text drawers, static previews/low-rate backdrop flicker skipped reduced-motion/headless; `tests/unit/ui_polish_test.gd` (text-density budgets + glyph/swatch/meter helpers + fit), `ui_screens_revamp_test.gd`, `mercenary_ui_test.gd`, `ui_audio_hooks_test.gd`, `onboarding_help_test.gd`, `loading_screen_test.gd`, `profile_diagnostics_test.gd`, `strategic_map_test.gd`; Forward+ 1600x900/1280x720 probes; manual 1080p QA pending |
| Playable 3D mission: WASD/mouse-look FPS controller, mouse capture with pointer-ignoring HUD/briefing, pause/briefing/results/focus mouse-mode transitions, host-authoritative **projectile weapon simulation** (no hitscan damage: per-weapon speed/gravity/drag trajectories, per-tick swept world raycast + body-zone segment collision including moving enemies, shotguns fire 8 independent pellet projectiles, held-LMB automatic MG spawns sequential rounds, pooled streak visuals moving along flight path, impact FX/decals/dust at actual hit point, capped active projectiles, lifetime/range despawn, ground/world blocking with dead-enemy ignore; solo/host rolls damage and applies zone/falloff/armor only on impact; clients send validated fire/reload requests with rate/ammo/facing/origin/spread/roll/sequence checks and see host-broadcast projectile spawn/end/impact/damage events), per-weapon deterministic recoil climb/recovery/ADS reduction/horizontal bias, movement/crouch/firing spread bloom, weapon range/falloff, body-zone hitboxes (head/torso/arms/legs), brief transient confirmed-hit X marker only (no permanent HUD reticle dot; headshot amber accent), and hit-marker/event-feed zone feedback, ammo/reload, objective interaction (hold E), sequential objectives, enemy chase/ranged/contact damage, reinforcement wave, downed/bleed-out/revive, extraction gating, failure/abort, results, mission-end lobby reset; shared **2 km x 2 km historically inspired playable battlefield** (2048 m, +-1024 m bounds) with deterministic **playable elevation** (16 m heightfield mesh + 32,768-tri cached trimesh collision, 20 hills/6 depressions/83 pads, rolling relief, Pointe du Hoc battery ridge, Sainte-Mère-Église town terrace, flat Vire rail yard, La Fière causeway/marsh pond/creek basin, graded roads/pads; heights -5.25..+29.43 m; slope limit 34 deg; terrain-conforming roads/fields/craters/puddles/tracks/bridges/water; grounded spawns/props/objectives/extraction/enemies/markers) and **4 large data-defined mission POIs** (Sainte-Mère-Église town square, Pointe du Hoc battery ridge, Vire rail marshalling yard, La Fière causeway/farmstead; 390-400 m radii, 41 enterable buildings) linked by roads/central crossroads hamlet/6 farms/fields/creek, 4 weather presets (`overcast_dawn`/`mud_rain`/`dusk_ember`/`misty_dawn`), per-site insertion/staging/objective/extraction/enemy/reinforcement positions, active POI fully dressed, remote POIs sparse grounded landmarks (`RemoteSite_*`) upgraded to full deterministic dressing within 560 m (`_update_world_streaming`), spread enemies/reinforcements and long-range enemy approach | `game/src/ui/mission.gd`, `game/src/rules/terrain_height.gd`, `game/src/rules/mission_layout.gd`, `game/src/rules/mission_input.gd`, `game/src/rules/combat_ballistics.gd`, `game/data/maps.json`, `game/data/missions.json`, `game/data/weapons.json`, `game/src/app/content_service.gd`, `game/src/app/game_state.gd`, `game/src/ui/results.gd` | `tests/unit/map_site_layout_test.gd`, `tests/unit/map_elevation_test.gd`, `tests/unit/content_service_test.gd`, `tests/unit/game_state_mission_test.gd`, `tests/unit/mission_rules_test.gd`, `tests/unit/mission_input_test.gd`, `tests/unit/combat_overhaul_test.gd`, `tests/unit/projectile_ballistics_test.gd`, `tests/unit/ads_sight_picture_test.gd`, `tests/unit/model_assets_test.gd`, CI ENet mission smoke; manual playtest/visual QA pending |
| Grounded FPS movement, jump and embodied view motion: pure deterministic `MovementRules` (4.6 m/s run, 6.3 m/s forward-only Shift sprint, 56% crouch speed, 24/30 m/s^2 ground accel/decel with crisp low-drift stops, 90% strafe / 78% backpedal scaling, 5.5 m/s^2 air control + reduced air drag, 22 m/s^2 player gravity, 0.35 m floor snap + 46 deg slope limit, single grounded Space jump 5.5 m/s => ~0.69 m apex / ~0.50 s airtime with 0.10 s buffer/coyote, pressed-edge lockout preventing hold/bunny-hop, floor snap disabled while jumping/airborne and restored on landing) and pure deterministic `ViewMotionRules` (distance-driven stride cycle: 2.55 m walk / 3.25 m sprint / 0.78x crouch stride length, phase advances only from actual grounded horizontal distance moved, fast exponential decay to tiny idle breathing on stop; amp bounded vertical <= 0.035 m, lateral <= 0.03 m, fore-aft <= 0.015 m, roll <= 1.35 deg, pitch <= 0.9 deg; spring-damped 0.75 deg accel/decel lean, 0.85 deg strafe roll + 0.014 m shift, 0.35 deg turn roll with zero yaw/pitch lag, -0.010 m/0.25 deg crouch settle, 0.12x ADS attenuation; deterministic substepped spring/damp helpers), hold-to-crouch (Ctrl or C) with 0.16s/0.14s smooth blend of capsule height (1.6 -> 1.05 m, feet fixed) and eye height (1.4 -> 0.9 m), ceiling headroom probe blocking stand-up until clear and blocking crouched jump without headroom (clean stand+jump when clear), pause/briefing/dead/leaving jump suppression + Space-briefing-dismiss lockout, stance handling, landing dip kept separate from motion/FOV/aim pitch, first-person weapon bob fed from stride phase/amplitude, and briefing controls text documenting Space jump / Shift sprint / Ctrl/C crouch | `game/src/rules/movement_rules.gd`, `game/src/rules/view_motion_rules.gd`, `game/src/ui/mission.gd`, `project.godot` (`crouch`/`sprint`/`jump` input actions) | `tests/unit/movement_controller_test.gd` (15 tests: speeds/scaling/accel/decel/stop drift/air control/gravity/crouch blend/geometry/ceiling probe/legacy bob bounds/landing dip/mission stance/camera safety/HUD stance), `tests/unit/player_jump_test.gd` (8 tests: jump tuning/apex/airtime, edge/hold, buffer/coyote/no double jump, eligibility, floor snap, mission jump state/suppression, briefing lockout, crouch headroom jump), `tests/unit/view_motion_test.gd` (15 tests: spring/damp, distance-driven phase/freeze, run/sprint/crouch stride, bounds, stop decay/idle, pause/dead neutral, ADS attenuation, accel lean, strafe roll/shift, turn roll inertia, crouch weight, airborne/landing, idle breathing, determinism, mission camera/weapon hook), `tests/unit/mission_input_test.gd` (10 tests incl. jump binding + briefing controls), CI ENet mission smoke; scripted headless scene probe; manual feel QA still pending |
| Mercenary mission presentation: selected active merc drives player weapon/HP/HUD/briefing; character/weapon models use `CharacterMaterialLibrary` PBR sets (char_skin/wool/leather/canvas/helmet_paint/weapon_wood/weapon_steel with albedo/normal/roughness/AO/metallic) and identity tints for skin tone/uniform palette/helmet variant with exact color overrides plus primitive attachments/fallbacks; world props stay on world material recipes; first-person sleeves tinted; co-op ally visuals use roster mercs | `game/src/ui/mission.gd`, `game/src/ui/character_material_library.gd`, `game/src/rules/identity_rules.gd` | `tests/unit/character_materials_test.gd`, `tests/unit/mercenary_visuals_test.gd`, `tests/unit/model_assets_test.gd` |
| Mission world visuals using imported models and procedural textures: player/ally/enemy/officer characters with limb animation, world/view weapons, muzzle flash/light/smoke, reload/ADS/casing/hit FX, corpses with dropped rifles, crates/barrels/sandbags, village houses/chapel/barn/well/haystack/cart/ruins/bunker/trenches/artillery/watchtower/tank traps/barbed wire/wrecked trucks/telegraph poles/hedgerows/bushes/rubble/stone walls/fences/dead trees, weathered muted-albedo procedural textures (55 PNGs / 10.65 MB; 13 tileable material sets at 512px ground/hero and 256px foliage/fabric/water, 1024x512 sky, 128 smoke) with roughness/AO/metallic companions, terrain berm relief/field puddles/wet mud/craters/ruts, MultiMesh perimeter treeline plus grass/rock/bush scatter, custom world realism layer (`overcast_sky`/`terrain_ground`/`water_surface` shaders, 1536 m outer heightfield with trimesh collision + ridges/landmarks/forest, sunken lane/banks, shell-pocked craters, pond/creek+reeds, crop rows/hedgerow boundaries, sky shader cloud deck/horizon break/fire glow, ground/wind leaves, horizon fire glows, searchlights, bird flock, haze banks, distant patrol silhouettes), filmic tonemap/desaturated grade, layered fog/aerial haze/height fog, low angled soft sun shadow/fill, flickering practical lanterns, CPUParticles smoke/embers/dust/ground mist/rain, restrained objective/extraction markers and beacon; Forward+ Environment (SSAO, bounded soft glow, low-density volumetric fog, soft shadow atlas) + capped FogVolume mist banks + post-process vignette/grain shader; deterministic weather presets (`overcast_dawn`/`mud_rain`/`dusk_ember`/`misty_dawn`) selectable per mission with wetness-darkened/glossier PBR recipes for all model/uniform/equipment materials; `_r` roughness, `_ao` occlusion (12 materials) and `_m` metallic (roof/metal) maps bound into StandardMaterial3D world/textured/extraction materials and sampled by terrain/water shaders; muted sky/fog/ground palette with warp-layered overcast sky shader and restrained water reflection/roughness; seeded capped distant ambient battle flashes/tracers/shell smoke; horizon hills/landmark silhouettes + horizon smoke columns; sight-aligned ADS/zoom (per-weapon iron-sight pose/eye relief/FOV, MG carry-handle ADS clearance, 1911 hammer near-plane clip, magnified 24 deg scoped optical overlay with open-center reticle lines; no permanent HUD dot), sway/bob/recoil/reload weapon handling; rig aim/walk/idle/flinch/recoil/death poses; impact dust/sparks/capped scorch decals and transient FX budgets | `game/src/ui/mission.gd`, `game/shaders/post_process.gdshader`, `game/shaders/overcast_sky.gdshader`, `game/shaders/terrain_ground.gdshader`, `game/shaders/water_surface.gdshader`, `project.godot`, `game/assets/models/*.obj` + `*.mtl`, `game/assets/textures/*.png`, `docs/design/GRAPHICS_TARGET.md`, `docs/design/ADRs/ADR-0005-forward-plus-renderer.md` | `tests/unit/model_assets_test.gd` (model materials, UVs, new landmarks, map bounds/spread, world build, spawn/objective/extraction/enemy/reinforcement clearance), `tests/unit/mission_realism_test.gd` (textures, muted palettes, environment settings, material recipes, textured/prepared meshes, scatter determinism/clearance, particles, muted markers), `tests/unit/mission_graphics_test.gd` (Forward+ settings/quality, Environment post-processing/bounds, weather presets/palette muting, rain/fog banks/vista/particle budget, post-process layer order, weapon ADS/sway/reload/muzzle smoke, rig walk/idle/flinch/recoil/corpse, deterministic capped ambient battle, decal/transient caps, material coverage/wetness), `tests/unit/ads_sight_picture_test.gd` (per-weapon sight alignment/ADS convergence/FOV/near plane, no-dot HUD/transient hit marker, scope overlay/clearances), `tests/unit/mission_world_realism_test.gd` (world shader features, sky material/weather parameters/environment, outer terrain relief/bounds/collision/determinism, terrain/water material wetness/texture binding, water feature shader/geometry/reeds/avoid zones, crop/boundary/forest caps + determinism, living-world ambience + particle budget per preset, shell smoke/fire glow animation, clearance/flat playable slab); primitive fallbacks remain if imported assets are missing |
| Era-pool authored rigged CC0 character assets: 7 locally committed human GLBs under `game/assets/characters/` — WWII/1940s merc pool `female_pilot`, `mechanic`, `jungle_explorer`, `female_mechanic`, `fisherman`; human combat rigs `modern_soldier`, `female_soldier`; per-asset `LICENSE.txt`/`manifest.json`/SHA-256, shared 24-bone rig, 4K/2K PBR, `walk`/`run` clips, 100,989,520 bytes (~96.3 MiB); removed cyborg/sci-fi/base mannequins (`cyberpunk_merc`, `sci_fi_soldier`, `man_base`, `woman_base`). `IdentityRules.ORIGIN_ERAS` / `MercenaryData.origin_era` (persisted/migrated) / `CharacterAssetLibrary.CHARACTER_ERA_IDS` now expose the active `ww1` era (temporarily reusing the shared legacy GLB pool/overlay); `ERA_CHARACTER_POOLS` + deterministic gendered `mercenary_asset_for` assign a random pool portrait per recruit when more eras are added; Hub/Armory/recruit reveal show era label. `MercenaryModelPreview` static unarmed portraits and material cleanup; mission actors drive rigged GLBs through `CharacterActor` with right-hand weapon anchoring, root bob/flinch/recoil and fallbacks | `game/assets/characters/`, `game/src/ui/character_asset_library.gd`, `game/src/ui/character_actor.gd`, `game/src/ui/mercenary_model_preview.gd`, `game/src/ui/mission.gd`, `game/src/rules/identity_rules.gd`, `game/src/rules/mercenary_data.gd`, `game/src/rules/roster_rules.gd`, `game/src/core/identity.py`, `game/src/core/roster.py`, `docs/design/CHARACTER_ASSETS.md`, `docs/design/UNIFIED_ART_STYLE.md` | `tests/unit/character_asset_library_test.gd` (6), `tests/unit/mercenary_model_preview_test.gd` (7), `tests/unit/mercenary_identity_test.gd`, `tests/unit/save_service_test.gd`, `tests/unit/character_materials_test.gd`, `tests/unit/mercenary_visuals_test.gd`, `tests/unit/mission_graphics_test.gd`, `game/tests/unit/core/test_identity.py`, `game/tests/unit/core/test_roster_identity.py` |
| Character material library: shared PBR-leaning character recipe table (`char_skin`/`char_wool`/`char_leather`/`char_canvas`/`char_helmet_paint`/`char_weapon_wood`/`char_weapon_steel`) binding albedo/normal/roughness/AO/metallic maps, UV scale, weather wetness darkening/gloss, palette tint overrides, model classification (character/weapon vs world), and flat source-color fallback when textures are missing | `game/src/ui/character_material_library.gd`, `game/src/ui/mercenary_model_preview.gd`, `game/src/ui/mission.gd` | `tests/unit/character_materials_test.gd`, `tests/unit/mercenary_model_preview_test.gd` |
| Compact grounded-realism mission HUD: pointer-ignoring CanvasLayer (layer 2, above post-process) with edge-anchored low-opacity clusters — top-left active objective tracker (`OBJ n/total`, eliminate remaining count, completed summary / extraction-ready state), top-center waypoint line with distance+direction, bottom-left HP number + slim health bar with low-health/downed/KIA status + tiny hidden-by-default `CROUCH`/`SPRINT` stance label and co-op-only teammate rows, bottom-right weapon name + `mag / size` ammo with low/empty/reloading state — plus no permanent center reticle (hip/ADS/reload hidden; only a brief transient rust/amber `X` hit marker on confirmed hits, hidden while downed/dead; no spread-bloom reticle scaling) and scoped-rifle full-ADS circular optical overlay with thin open-center duplex reticle lines, center-lower contextual prompt with `E` keycap glyph and 160x5 progress bar (hold/reload only), 3-line upper-right transient event feed (dedupe/fade/expiry), 15-18px fading banner, restrained damage flash + low-health radial vignette + directional hit indicator, filtered 12px markers for the active objective and extraction only when the extract stage is active/ready (no duplicate text, safe-area clamped clear of top/bottom HUD clusters at 1280x720-1920x1080), hidden during briefing/pause, and `H` full-HUD visibility toggle for inspection | `game/src/ui/mission_hud.gd`, `game/src/ui/mission.gd` | `tests/unit/mission_hud_test.gd` (14 tests incl. marker safe clamp and extraction pad world position), `tests/unit/enemy_combat_test.gd` (enemy label state helpers), `tests/unit/ads_sight_picture_test.gd` (ADS sight alignment/no-dot/scope overlay/hit-marker states), `tests/unit/movement_controller_test.gd` (stance label helper/visibility/mouse filter/compact control budget) |
| 3D model import pipeline: imported OBJ becomes multi-surface `ArrayMesh` with embedded `StandardMaterial3D` materials; CI runs `godot --headless --path . --import --quit`; `update.ps1` imports after updates; boot retries import on first launch if assets are not yet imported | `game/assets/models/`, `boot.gd`, `update.ps1`, `.github/workflows/ci.yml` | `tests/unit/model_assets_test.gd`; local missing-import boot probe; generated `*.import`/`*.uid` files are ignored |
| Godot local save/load (`user://` profile, schema v3 `era_pref=ww1`), fresh WW1 hard reset of v2 saves/backups/journal, v3 backup rotation/recovery only, starter roster, generated identity fields preserved, permadeath pruning, active-merc selection persisted, contract reveal/deploy gating, local journal entries with reward summaries + `player_side`, persisted player `player_xp`/derived `player_level` + corrupt-field fallback, persisted `last_reward_summary`/`mission_reward_claimed`, per-merc persisted `unlocked_specializations` | `game/src/app/save_service.gd`, `game/src/app/game_state.gd`, `game/src/rules/mercenary_data.gd` | `tests/unit/save_service_test.gd`, `tests/unit/game_state_test.gd`, `tests/unit/game_state_mission_test.gd` |
| Godot mercenary identity/appearance runtime: deterministic seeded name/callsign/origin/appearance generation, duplicate avoidance per roster, class model variants, active-merc selection, legacy save migration | `game/src/rules/identity_rules.gd`, `game/src/rules/mercenary_data.gd`, `game/src/rules/roster_rules.gd`, `game/src/app/game_state.gd` | `tests/unit/mercenary_identity_test.gd`, `tests/unit/game_state_test.gd`, `tests/unit/save_service_test.gd` |
| WW1 UI re-theme (2026-12-28): story/copy, side badges/colours/markers, Ancre/Juniper trench map, WW1 Brodie/Stahlhelm + rifle showroom previews, operations-table backdrop/emblem/glyphs, side-coherent identity generation, v3 hard-reset notice | `game/src/rules/story_copy.gd`, `strategic_map_rules.gd`, `contract_rules.gd`, `identity_rules.gd`, `loading_rules.gd`, `game/src/core/identity.py`, `game/src/ui/ww1_character_library.gd`, `ww1_soldier_poser.gd`, `mercenary_model_preview.gd`, `mercenary_portrait.gd`, `platform_bay.gd`, `tactical_map.gd`, `command_backdrop.gd`, `command_emblem.gd`, `command_glyph.gd`, `ui_theme.gd`, `boot.gd`, `hub.gd`, `loading.gd`, `results.gd`, `lobby_panel.gd`, `profile.gd`, `settings.gd` | `tests/unit/ww1_ui_theme_test.gd`, `strategic_map_test.gd`, `mercenary_model_preview_test.gd`, `character_materials_test.gd`, `mercenary_visuals_test.gd`, `ui_polish_test.gd`, `ui_screens_revamp_test.gd`, `loading_screen_test.gd`, `onboarding_help_test.gd`, `profile_diagnostics_test.gd`, `save_service_test.gd`, `game/tests/integration/core/test_ui_integration.py`, `game/tests/unit/core/test_identity.py` |
| Tabbed Command shell mercenary/platform UX (historical 2026-12-27 entry; UI re-themed to WW1 2026-12-28): reusable headless-safe static/unarmed 3D `MercenaryModelPreview` (SubViewport `UPDATE_ONCE` on change + hidden-tab disable, showroom backdrop/floor/pedestal + layered key/fill/face-fill/warm+cool rim lights + subtle glow/SSAO/filmic tonemap + tighter framing + rigged era-pool CC0 humans with PBR `CharacterMaterialLibrary` tints, modular/primitive fallback, drag rotate, no weapon) placed in numbered `PlatformBay` cards across Deploy (active merc + 6 LAN/open squad bays), Mercenaries (roster lineup/details/uniform-helmet-class-kit customization/make active), Recruit (3 candidates, pick 1, roster cap 3, free refresh/no fee, deterministic candidate pool), Contracts (custom-drawn Cotentin map with 4 historical pins/landmarks + hover/click/keyboard/hidden-reveal contract cards), Armory (class weapon equip/clear, appearance options, loadout summary, locked contract, readiness checklist) and Lobby/Boot/Results compact cards; Results 3D squad manifest; shell header player level/roster chips + XP/contract progress; no standalone armory scene (removed) | `game/src/ui/hub.gd`/`hub.tscn`, `game/src/ui/platform_bay.gd`, `game/src/ui/tactical_map.gd`, `game/src/ui/mercenary_model_preview.gd`, `game/src/ui/mercenary_portrait.gd`, `game/src/ui/results.gd`, `game/src/ui/lobby_panel.gd`, `game/src/rules/strategic_map_rules.gd` | `tests/unit/mercenary_ui_test.gd`, `tests/unit/mercenary_model_preview_test.gd`, `tests/unit/ui_screens_revamp_test.gd`, `tests/unit/strategic_map_test.gd`, `tests/unit/mercenary_identity_test.gd` |
| Shared command-post UI theme + visual flair: grounded bone/olive/brass/rust palette, typography/spacing rhythm, layered backdrop (deep gradient + procedural `CommandBackdrop` grid, deterministic paper grain, registration ticks, compass watermark, vignette + top brass rails), procedural `CommandEmblem` insignia, shadowed panel kinds (panel/alt/inset/hero/status/card/banner/brass/rail/modal with accent top rails), primary/secondary/ghost/danger/card/class button variants + compact `style_option_button`, hover/pressed/disabled and expanded focus rings, chips/keycaps/status dots/stat tiles/section-header rails, progress bars, framed headers with logo plate + rule, headless-safe entrance fade (`play_entrance`), initial-focus helper (`request_focus`) and `change_scene` helper (last_scene_target meta + in-tree-only change); applied across Boot, tabbed Command shell, platform bays, tactical map, Loading, Lobby panel, Results, Settings and mission overlays | `game/src/ui/ui_theme.gd`, `game/src/ui/command_backdrop.gd`, `game/src/ui/command_emblem.gd`, `game/src/ui/boot.gd`, `game/src/ui/hub.gd`, `game/src/ui/platform_bay.gd`, `game/src/ui/tactical_map.gd`, `game/src/ui/loading.gd`, `game/src/ui/lobby_panel.gd`, `game/src/ui/lobby.gd`, `game/src/ui/results.gd`, `game/src/ui/settings.gd`, `game/src/ui/mercenary_portrait.gd` | `tests/unit/ui_theme_test.gd`, `tests/unit/ui_screens_revamp_test.gd`, `tests/unit/ui_polish_test.gd` |
| Screen-by-screen UX revamp (V1-073 partial): Boot identity showcase with tag chips + grouped updater card and prominent Play/Command action; tabbed Command shell header/utilities (Settings/Profile/Manual/Menu) + 6 tabs + Deploy->Contracts->Armory flow strip/next-step guidance, Deploy roster tiles/active platform/6 LAN squad bays, Mercenaries lineup/detail/customization/make active, Recruit 3-candidate pick-1/full guidance/refresh, Contracts custom map + contract cards/brief, Armory roster/kit/appearance/checklist/contract summary/gated deploy, Loading progress/failure/retry/return, Multiplayer embedded lobby; standalone Lobby connection/status chips, 4-step guide, copyable host address, scrollable squad slots/player lock chips, active-merc status chip; Results outcome banner/emblem + contract/mission/era/risk chips, grouped rewards/progression/unlock panels + XP bar, styled manifest cards, primary action swaps to Return to Command when roster is empty; Settings grouped Aim/Display panels, keycap control rows, saved/unsaved status panel; keyboard focus starts on primary action; all six shell pages + chrome fit 1280x720 safe content in stress layouts (full roster, contracts) | `game/src/ui/boot.gd`, `game/src/ui/hub.gd`, `game/src/ui/platform_bay.gd`, `game/src/ui/tactical_map.gd`, `game/src/ui/loading.gd`, `game/src/ui/lobby_panel.gd`, `game/src/ui/lobby.gd`, `game/src/ui/results.gd`, `game/src/ui/settings.gd` | `tests/unit/ui_polish_test.gd`, `tests/unit/ui_screens_revamp_test.gd`, `tests/unit/mercenary_ui_test.gd`, `tests/unit/strategic_map_test.gd`, `tests/unit/loading_screen_test.gd`; manual visual QA at 1280x720/1920x1080 pending |
| Godot content service + rules/data classes (parallel GDScript rules/content for runtime, including identity/appearance tables and migration, contract `mission_id` + bound/legacy mission resolution, enemy composition summaries, deterministic `TerrainHeight` elevation sampler + Python parity fixture) | `game/src/app/content_service.gd`, `game/src/rules/*.gd` (incl. `terrain_height.gd`), `game/data/*.json`, `game/tests/parity/terrain_height_cases.json` | `tests/unit/content_service_test.gd`, `tests/unit/roster_rules_test.gd`, `tests/unit/mercenary_identity_test.gd`, `tests/unit/contract_mission_binding_test.gd`, `tests/unit/map_elevation_test.gd` |
| Contract-to-mission runtime binding: `GameState.new_contracts` binds 2-3 distinct era mission records (seedable, fallback when era has no missions); Contracts map pins/brief + Armory summary show bound mission name/setting/enemy forces/objectives; Mission resolves the bound mission and shows its name + enemy composition in the briefing (the compact gameplay HUD only shows the active objective tracker; `_mission_header_lines()` remains as the tested data helper); Results shows bound mission name; legacy/debug contracts without `mission_id` fall back to `pick_mission_for_era`/contract-id resolution | `game/src/app/game_state.gd`, `game/src/rules/contract_rules.gd`, `game/src/rules/contract_data.gd`, `game/src/rules/strategic_map_rules.gd`, `game/src/app/content_service.gd`, `game/src/ui/hub.gd`, `game/src/ui/tactical_map.gd`, `game/src/ui/mission.gd`, `game/src/ui/results.gd` | `tests/unit/contract_mission_binding_test.gd`, `tests/unit/strategic_map_test.gd`, `tests/unit/content_service_test.gd`, `tests/unit/ui_screens_revamp_test.gd`, `tests/unit/mission_rules_test.gd` |
| Godot ENet LAN lobby/session flow: host/join, `VERSION`-derived same-version + protocol handshake (clear mismatch rejection), lock-in/start signaling, 1 host + 6 clients, late-join rejection while mission is active without altering existing roster/session state, host-authoritative objective/extract/enemy-damage/fail-result/abort + player HP/damage/downed-dead/revive RPCs, basic position/yaw sync, enemy/objective/player-state snapshots, disconnect handling; reusable `LobbyPanel` in standalone `lobby.tscn` + shell Multiplayer tab, start routed through loading, `SessionNet.peer`-based connected state | `game/src/net/session_net.gd`, `game/src/ui/lobby_panel.gd`, `game/src/ui/lobby.gd`, `game/src/ui/hub.gd`, `game/src/ui/loading.gd`, `game/src/ui/mission.gd`, `game/src/app/net_smoke_driver.gd`, `project.godot` | `tests/unit/session_net_test.gd` (version resolution/mismatch and join-decision helpers), `tests/unit/loading_screen_test.gd`, `tests/unit/ui_screens_revamp_test.gd`, CI `net-smoke` (`--auto` lobby + `--auto --mode mission`) using real headless ENet; manual 2-PC checklist in `docs/context/NET_SMOKE.md` |
| GDScript test runner + unit suite (54 files, 445 tests) | `tests/run_tests.gd`, `tests/framework/*`, `tests/unit/*_test.gd` | Run locally via `python tools/dev.py godot-test`; CI `godot-tests` job |
| Shared brand emblem (`logo.svg`) and multi-size Windows icon (`janus.ico` 16-256 px) used by the client window/menus, desktop shortcut, installer EXE, README, and GitHub Pages | `game/assets/logo.svg`, `game/assets/janus.ico`, `site/logo.svg`, `site/favicon.svg`, `site/janus.ico` | `game/tests/unit/tools/test_brand_assets.py`, `tests/unit/bootstrap_smoke_test.gd` |
| 2-step hidden-window in-game updater: Check for Updates runs `update.ps1 -CheckOnly` asynchronously (VERSION comparison plus git HEAD/remote commit check for main installs so new commits are detected even when VERSION matches, with git SHA fallback); Update & Restart enabled only when an update exists; `wscript.exe` + `launch-hidden.vbs` launches `update.ps1 -StatusFile` with run-id status JSON including 0-100 progress, terminal error/trap/timeout handling, streamed zip-download MB/percent progress, extraction/apply/import stages, atomic status writes, and hidden auto-relaunch via `Play Janus.cmd` (source/dev executable fallback); git pull/zip overlay, `--import --quit`, and desktop shortcut refresh complete before done; the shortcut points at `wscript.exe //B //Nologo launch.vbs` (hidden PowerShell calls `launch.ps1 -Detach`, which starts Godot in its own process and exits), `Play Janus.cmd` is rewritten as a windowless wrapper, and shortcut icons are copied to a content-hashed `%LOCALAPPDATA%\Janus\icons\janus-<sha256>.ico` path with a `SHChangeNotify` refresh so Windows icon cache does not revert to an old emblem | `game/src/ui/boot.gd`, `game/src/ui/updater_launcher.gd`, `launch-hidden.vbs`, `update.ps1`, `VERSION` | `tests/unit/updater_launcher_test.gd`; `game/tests/unit/tools/test_updater_scripts.py`; local hidden-launcher marker/probe (`IsWindowVisible=false`) and temp-fixture `-CheckOnly` smoke; `update.ps1` syntax parse verified; `VERSION` currently `0.1.0-playtest.16` |
| Windowless detached Windows launcher: desktop shortcuts target `wscript.exe //B //Nologo launch.vbs`; ASCII `launch.vbs` starts hidden PowerShell `launch.ps1 -Detach` with quoted args; `-Detach` starts Godot via `Start-Process -WindowStyle Normal` and exits immediately (no console/PowerShell stays attached; GUI error dialog on failure); `launch.cmd`/`Play-Janus.cmd`/installer-generated `Play Janus.cmd` delegate to `launch.vbs`; `update.ps1 -RefreshShortcutOnly` refreshes legacy shortcuts/wrappers, and boot performs a one-time version-marker migration for old installs | `launch.vbs`, `launch.ps1`, `launch.cmd`, `Play-Janus.cmd`, `update.ps1`, `game/src/ui/boot.gd`, `game/src/ui/updater_launcher.gd`, `install.ps1`, `tools/installer/Installer.cs` | `game/tests/unit/tools/test_launch_scripts.py`, `tests/unit/updater_launcher_test.gd`, PowerShell parse checks, local dummy-root WSH hidden handoff smoke |
| Windows single-EXE installer (Janus emblem icon) + desktop shortcut (windowless `wscript.exe launch.vbs` launcher + Janus icon) + `Play Janus.cmd` wrapper | `tools/installer/Installer.cs`, `site/Janus-Setup.exe`, `game/assets/janus.ico`, `site/janus.ico`, `install.ps1`, `launch.vbs`, `launch.ps1` | Manual smoke; `test_brand_assets.py`/`test_launch_scripts.py` verify icon and shortcut/launcher wiring; installer rebuilt with embedded emblem |
| Player-facing GitHub Pages download/landing page using the shared logo/favicon | `site/index.html`, `site/*.svg`, `site/*.ico`, `site/Janus-Setup.exe`, `.github/workflows/pages.yml` | Published via Pages workflow; `test_brand_assets.py`; manual/visual check |

## Partial / Not Implemented Yet

- **Full co-op gameplay replication/reconnect:** basic position/yaw sync and host snapshots exist, but interpolation/prediction, full combat replication, mid-mission disconnect freeze/removal semantics, late-session reconnect state sync, and matchmaking are not implemented. Automated headless ENet smoke passes; a real 2-PC LAN playtest has not been completed.
- **Content breadth:** active `game/data/missions.json` has two WW1 side-selectable order records (`ww1_over_the_top`, `ww1_stand_to`) on the shared `ancre_trois_tilleuls`/`juniper_pocket` sector; the legacy mission scene still consumes the temporary `legacy_ww2_maps.json`/`legacy_ww2_missions.json` records (`wwii_patrol`, `wwii_strongpoint`, `wwii_supply_raid`, `wwii_woodland_ambush`) with the old 2 km layout until the WW1 trench mission runtime replaces it. Remaining breadth gaps: WW1 trench mission scene/world runtime, side-symmetric 3D pocket, rescue/escort/revive/timed-exfil variety, encounter/prefab scripting, JSON Schema files, manual QA.
- **Enemy AI:** bounded local role profiles (infantry/leader/gunner), progressive
  discovery/perception states (patrol/suspicious/alert/search/engage/regroup) with
  data-driven hearing/perception/squad roles, deterministic fireteams of 3-4 with
  shared contact callouts, bounding overwatch/suppression/flank/regroup tactics,
  bounded fluid steering/turning/grounding/separation and local cover probing are
  implemented and tested; no NavMesh pathfinding/squad path planning, destructible
  cover, authored aim/death clips or enemy projectile ballistics yet.
- **Combat feel/balance manual QA:** deterministic recoil/spread/bias, projectile speed/gravity/drop/drag travel-time simulation, swept zone hits, host fire-request validation, data-driven fire modes/reserve pools/partial reloads, ADS sight-picture/scope-overlay/hit-marker readability, enemy aim telegraph/accuracy/burst fairness, role/perception/cover/suppression + whiz-by feedback, sprint-to-fire and conditional enemy labels exist and are tested, but physical-mouse feel, cover-peek/suppression QA, projectile/tracer readability, headshot feedback timing and per-weapon TTK/co-op fireplay across missions still need manual playtest tuning (V1-041/V1-048/V1-049); bullet penetration/ricochet and enemy projectile ballistics remain pending.
- **Installed updater/installer end-to-end smoke:** hidden launcher/status/check mechanics, release packaging, checksum/manifest verification, non-destructive backup/rollback, updater/installer release-preference, and Windows PowerShell fixture tests pass; a full self-update + auto-relaunch against a real installed copy and a clean-PC `site/Janus-Setup.exe` install/uninstall/repair smoke still require manual verification. `tools/build_release.py` builds/verifies versioned release artifacts locally and `update.ps1`/`Installer.cs` prefer verified release assets with a clearly reported main-archive fallback when no release is published; actual published release assets remain a release-process step (see `docs/RELEASE_CHECKLIST.md`).
- **Economy/equipment/specialization depth:** V1-063 inventory/requisition/currency/loot rewards and equipment mission effects are not implemented; specialization unlocks currently grant documented stacking +5%/+10% mission-XP bonuses with unlock/progress visibility only (no specialization selection UI or active abilities). Manual visual/UX QA of the reward/progression debrief and Command Post Deploy/Mercenaries/Armory progress labels is still pending.
- **Audio/music/SFX:** synthetic generated audio, pooled 2D/3D playback, ambient/music layers, mission/menu hooks, persisted volume/mute/FOV/invert-Y/fullscreen/VSync/high-contrast/reduced-motion/subtitles/primary-key rebinding settings are implemented and tested (see Audio, Settings & Accessibility section); manual listening/spatialization/mix QA, recorded foley assets, source VO/barks, insects/birds/radio-static layers and resolution/quality/UI-scale/subtitle-style/full-axis rebinding controls remain pending. Onboarding is a skippable Field Manual card overlay + replayable help/contextual hints, not a separate guided 3D training range; manual onboarding/visual QA remains pending.
- **Runtime flags parser, debug overlay, JSON Schema files under `game/schemas/`:** not implemented; loaders validate inline. Diagnostics are covered by the new in-game Profile / Saves & Diagnostics screen and local `tools/playtest_check.py` (local JSON only, no telemetry); broader corrupt-content/network/install error UI remains pending.
- **Runtime player-side incoming damage/armor/downed threshold parity:**
  runtime co-op revive now enforces Support-only class, `REVIVE_HEALTH_COST`/
  heal cap, sender/proximity/state validation and peer class/max-HP
  registration (see Runtime Co-op Revive Parity); player-side incoming armor
  reduction and downed `<25%` threshold parity for damage remain incomplete
  (V1-042 stays open; documented in `docs/KNOWN_ISSUES.md`).
- **Stale code comments/docs drift:** docs reflect current behavior, but a few stale comments remain in `game/src/ui/mission.gd` and `game/src/net/session_net.gd`; fix alongside the next mission/net patch.
- **GDScript/Godot coverage tooling:** not implemented; the 95% branch coverage gate measures Python `game/src` only. GDScript correctness is covered by the 455-test suite (55 files) and ENet smoke.
- **Visual polish:** the playable mission runs on Forward+ with four overcast/weather presets on a shared 2 km historically inspired map (four large POIs, 16 m mesh-consistent elevation/83 pads, 41 enterable buildings/interiors, 667 colliders, 8,562-8,946 MultiMesh instances, feathered conforming overlays, merged road/junction meshes, rural detail layers), PBR terrain/water/sky shaders, dense collidable props/scatter, hand-held rigged character weapons and clean HUD/markers; still pending: manual GPU visual/perf QA on reference hardware (60 fps @ 1080p target), manual HUD QA at 1280x720/1920x1080, manual 2 km map/POI/elevation QA and polish of overlays-vs-runtime-splat at extreme grazing close-ups, simplified bunker/rail geometry, flat procedural water shading up close, runtime graphics-quality toggles, flares/aircraft/audio-synced ambient events, SSR/SSIL/SDFGI intentionally off, authored aim/shoot/death animation clips, full bone-oriented weapon sockets, dedicated WWII enemy uniform meshes, destructible cover, per-client multiplayer appearance replication; synthetic generated audio/SFX is implemented (see Audio section) but manual listening QA remains pending.

## Verification Baseline

All commands below currently pass locally and in CI where applicable:

```bash
python tools/dev.py verify
python tools/dev.py test
python tools/dev.py coverage
python game/tests/harness/test_multiplayer.py
python tools/dev.py godot-test
python tools/dev.py net-smoke --auto
python tools/dev.py net-smoke --auto --mode mission
```

Python commands need only Python 3.13+ and `tools/requirements.txt`. Godot 4.8
is required for `godot-test`/`net-smoke` (set `GODOT_BIN` or pass `--godot`).
GitHub Actions runs `static`, `unit-integration`, `coverage`, `multiplayer`,
`godot-tests` (imports assets first), and `net-smoke` (imports assets first,
runs lobby + mission smoke); aggregate required check `ci-required` requires all
to pass.

## Known Constraints

- The pure-Python core stays deterministic and engine-independent; Godot runtime
  rules/content are a parallel GDScript implementation, not a replacement for the
  Python source of truth.
- Save data lives under `JANUS_SAVE_DIR`/`~/.janus` for Python services and under
  Godot `user://` (`%APPDATA%\Godot\app_userdata\Janus`) for the client; no cloud,
  accounts, telemetry, or paid services.
- Zero recurring operating cost remains a hard requirement.
- Godot resource import is required before loading models. Generated `.import`
  files and new `.uid` sidecars are ignored and should not be committed; run the
  import step before launching/testing against new assets (CI, `update.ps1`, and
  `boot.gd` also perform it).
- The desktop renderer is Forward+ (Vulkan-capable GPU required; ADR-0005). Headless
  CI uses Godot's dummy rendering driver so GDScript tests/ENet smoke do not need a
  GPU; manual visual/performance QA on reference hardware is still pending.

## Environment Asset and Enterable World Pass (2026-12-26)

- **Local CC0 environment assets:** 14 Poly Haven 1K PBR texture sets
  (albedo/normal/roughness/AO/ARM metallic) and 18 glTF 1K models committed
  under `game/assets/environment/` (~107.6 MiB, 150 MiB budget) with
  provenance manifest `manifests/environment_assets.json` and `LICENSE.txt`.
  Loader `game/src/ui/world_asset_library.gd` normalizes/tints/caches models
  and resolves PBR maps with null/fallback behavior; validator
  `game/src/content/environment_assets.py` + `tools/validate_content.py`
  enforce license, local paths, hashes, magic/glTF structure and budget.
  Evidence: `game/tests/unit/content/test_environment_assets.py` (29 tests),
  `tests/unit/environment_assets_test.gd`.
- **Unified realistic terrain/props:** `terrain_ground.gdshader` blends real
  grass/forest floor/mud/dirt PBR maps + triplanar slope rock; world material
  recipes, ground patches and triplanar building/furniture materials bind the
  CC0 PBR sets with procedural textures as fallback. Overcast fog banks/height
  fog/volumetric haze were reduced for readability; sky horizon cloud band
  narrowed. Design rules in `docs/design/UNIFIED_ART_STYLE.md` (incl.
  character direction) and provenance/limits in
  `docs/design/ENVIRONMENT_ASSETS.md`.
- **Dense collidable world dressing:** 235 solid `EnvSolid_*` StaticBody3D
  colliders (layer 1) for 53 collidable firs, rocks/boulder (110), deadwood
  (10), crates/boxes (40), barrels (18), ladders (4), placed deterministically
  across all four sectors/roads/terrain with key-point/road/water avoidance
  and spacing; non-colliding MultiMesh ferns/nettles/grass/moss/shrubs/
  branches/lanterns (569 instances) add realistic undergrowth. Existing
  procedural scatter reduced; total MultiMesh 3166-3167 <= 3300 cap; world
  children ~712-724 and graph budget < 1600.
- **Enterable buildings/interiors:** 3 per sector (12 total): village
  farmhouse (2-room)/barn shed/stone ruin; strongpoint bunker/firing-slit
  room/stone ruin/timber shed; depot warehouse/gatehouse/timber shed;
  farmstead farmhouse (2-room)/barn shed/woodland shed. Each building is one
  StaticBody3D with 18-45 primitive collision shapes (walls/floor/ceiling/
  roof/ramp/furniture; 77-100 per active sector), open walkable doorways
  (1.35-2.2 m wide x 2.2-2.8 m high), real window openings, graded floor +
  walkable ramp, interior practical light and 5-13 collidable furniture/props
  (tables/benches/shelves/stove+bunk/hay/crates/barrels/ammo/rocks).
  Evidence: `tests/unit/environment_assets_test.gd` (doorway capsule envelope,
  wall/floor/ceiling hit points, outside->interior and back-room path
  clearance vs blocked flank paths, key-point clearance, density, budgets)
  plus temporary headless physics probe: real CharacterBody3D capsule walked
  up ramp through farmhouse doorway onto interior floor (inside=true,
  on_floor=true), side-wall walk stopped at wall face, barrel prop blocked
  capsule; temporary Forward+ probes reviewed exteriors/interiors/dressing.
- **Known limits:** original procedural OBJ site landmarks remain solid
  non-enterable set pieces; no hinged/lootable doors, destructibles,
  multi-level stairs or enemy pathfinding through doorways; ground patch
  quads show some edges; procedural sky remains; manual reference-GPU
  performance/visual QA pending.
