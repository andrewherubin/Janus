# State Ownership - Janus

**Last updated:** 2026-12-28

## Signed Mercenary & Section Work Ownership (Phase 2 merged main `8582e6e`; v4 UI Feedback Pass Implemented 2026-12-28 on branch `ww1/ui-mercenary-models`, pending merge; Phase 3 Runtime / Phase 4 Co-op / Phase 5 Cleanup Pending)

Phase 1A pure company/mercenary/recruitment/deeds + v4 save rules/catalogs/parity and
Phase 1B kit-pattern/era-manifest/Section Work rules/catalogs/parity are implemented
and tested. **Phase 2 now consumes them in active GameState/SaveService/UI:**
- Active v4 company truth is `GameState.profile["company"]`; `GameState.roster` is a
  synced read view. Saves are schema 4 `janus-company-v1` (hard reset below v4 clears
  saves/backups/journal, no v3 migration; local files only). Legacy `core/roster.py`,
  `core/progression.py`, `progression_rules.gd`, `roster_rules.gd` and old
  XP/class/rarity/armory/equip/refresh/lock-in paths are deleted/removed.
- Active UI is the simplified visual-first 3-tab `DEPLOY` / `MERCENARIES` / `LAN`
  shell over the visual-first full-bleed atmospheric WW1 Somme treatment: compact
  brand/ledger/utilities header (no stepper/breadcrumb), high-resolution real 3D
  soldier/weapon showroom centerpieces (`MercenaryShowroom3D`: committed LOD0 British/
  German GLBs + side-correct SMLE/G98, MSAA 4x + FXAA + debanding, transparent on-change
  SubViewports, overcast lights/contact shadow), compact visual entries with hover/focus
  summaries and click/keyboard-expanded dossiers, and progressive disclosure: DEPLOY
  Operations Board/ink map/order rows + concise Muster + vertical roster selector + kit
  drawer (collapsed default, side toggle) + single Deploy; MERCENARIES Roster `Muster
  Roll` compact entries + expanded dossier/stamp/treat/gated retirement hold modal +
  on-demand `LedgerModal`; Hiring clear free-draft/notice-board mode toggle with compact
  candidate rows and selected-candidate showroom/detail; Hall single-view tabs (Hall of
  Fame compact legend slots + showroom + plaque detail, Roll of Honour, Veterans, Legacy
  fund/fixtures); LAN keeps the legacy mission path/protocol v3 with a signal board +
  idle/connected showroom Squad Muster, compact vertical lineup and collapsed advisory
  `Section Coverage`; Results is a compact-masthead person-first showroom debrief sheet;
  Boot has a center showroom beside the dark Command Post menu; Loading/Onboarding are
  atmospheric sheets. Visible copy uses MERCENARIES + company terms (Muster Roll /
  Mercenary Ledger, Company Memorial, Mercenary Administration, Contracted Specialist
  Company, Silk Company Scarf); co-op Section Work/Section Coverage kept; internal
  `section` ids stable.
- Active screens use real 3D showrooms but **no old flat model cards**: legacy
  `MercenaryModelPreview`/`MercenaryPortrait`/`PlatformBay` components and their component
  tests remain in-tree but active screens never instantiate them (tests/probe assert
  absence). Backdrops reuse the actual mission world: era-profile `map.backdrop`
  metadata drives `WorldBackdropCapture` to load the real pocket world once in a hidden
  SubViewport, render per-mode camera/environment views into cached runtime plates, then
  free the world; `CommandBackdrop` cover-fits the plate with a light post-grade/fog/
  haze/rain/vignette shader over real mission pixels (frozen under reduced motion/headless;
  neutral era-token fallback for eras without metadata). **Real-game startup fix:**
  capture-node attachment is deferred via `WorldBackdropCapture.attach_capture_node` and
  `_ready()` defers `_run` so screens' ready-time child setup never hits `Parent node is
  busy`/null-tree capture failures; exits/failures clear the `_capturing` latch, record
  `_failed` and warn non-headless; waiting backdrops adopt cached plates. No separate
  backdrop scene/art; procedural paper/board field sheets remain UI materials; shared UI
  is token-driven via era profiles/company display helpers (synthetic `test_1918_front`
  panel remains WW1-hardcode-free and uses the neutral fallback).
- **Still pending:** Phase 3 trench runtime consumption (resolved kit items/capabilities,
  capability-gated 4 s/3 s revive 25 HP/+50/30 s bleed/no self-revive, team relief/
  abandon-down, crew tasks/field stores, 1-7 lane/frontage/site scaling, hard modifier/
  field-mod effects, Section Work credits/citations/deeds event feed); Phase 4 ENet
  session protocol v4 co-op replication/settlement/reconnect/net-smoke (separate from save
  v4); Phase 5 tuning/manual QA/next-era design/legacy cleanup/tokenization. Gates 1-5
  remain unsigned; legacy `mission.tscn`/`legacy_ww2_*`/protocol v3 remain only for the
  current LAN path/net-smoke until Phase 4.

| State / Seam | Owner | Rules (implemented/active unless marked pending) |
|---|---|---|
| Company save v4 `janus-company-v1` | Local player (host validates roster rules in co-op) | Schema 4 fresh playtest save, **hard reset below v4 with no v3->v4 migration**; company-global roster/ledger/journal/deeds/discovery/Hall/Veterans/Roll of Honour/intake/notice/legacy/settings/onboarding vs era-scoped `eras.<era_id>`; atomic v4 writes/backups/recovery; local files only |
| Mercenary person + personal kit recipe | Local player; host re-resolves/validates snapshot in co-op (protocol v4 pending) | Name/nickname/origin snapshot/look/recruit_tier/traits (max 3)/kit recipe (`pattern_id`, tier `issue|veteran|signature`, mods max 2, wear)/wounded/deeds/scars/record; no levels/XP/class/rarity/equipment list; recipe stores no concrete item ids/slots; kit resolves only through contract era/side manifest; max 2 bonded mods; clamp 0.75-1.25; no shared stash/shop/locker |
| Roster/deploy/settlement | Host mission facts; local company settles its own deployed merc | Roster cap 3 (1 deployed + 2 bench per player); only deployed merc credited/downed/killed/settled; wounded 70 vs fit 100 HP, no deploy full-heal; extraction-gated fees/optional, clamped gratuity/treatment, no debt; 13 shared deeds/Legend-Elect criteria; retired/Hall/Veterans/Roll records company-global multi-era; Hall has no stacking perks |
| Recruitment draft/notices | Local player (deterministic seeded, persisted in v4 company) | Founder + 3 Volunteer free intake/cycle; one paid notice/cycle (2 candidates, guaranteed pattern, costs GBP 40/80/140) only with open slot+funds; no refresh/reroll/hidden rarity; emergency free refill when roster empty at GBP 0; starting mods 0/0/10/35/100%; kit tier odds free 60/32/8 vs notice 20/50/30; signing free |
| Section Work co-op | Host (authoritative); each local company settles its own merc | No classes/caps/locks; soft labels/coverage advisory; 8-9 era crew tasks with specialist fast + generic slower fallback + contract-only field stores; capability revive (aid >=2) 4 s/3 s channel, 25 HP cost, +50 heal, 30 s bleed, no self-revive; team relief all living + explicit 3 s abandon-downed (permadeath); credits/citations/notable feed only; exact 1-7 scaling counts/lanes/frontage/sites only never HP/aim; no AI mates/matchmaking. **Pure rules + Phase 1B data/parity implemented; runtime host wiring is Phase 3** |
| Session protocol v4 (separate from save v4) | Host | Protocol v3 current active LAN path uses legacy mission scene. Phase 4 pending: bump v3->v4; validated per-peer merc snapshot (recipe/traits/mods/wounded), host-derived capabilities/modifiers/revive; authoritative `section_state`/events/RPC validation; per-peer outcome+deeds+credits payload; each local company settles own merc; reconnect reserved slot, late join rejected, disconnect frozen brought in at relief |
| UI DEPLOY/MERCENARIES/LAN + screens | Local presentation (era-profile/manifest data) | 3-tab shell active with visible MERCENARIES; DEPLOY orders/muster/kit drawer/side toggle/single Deploy; MERCENARIES Roster dossier/treat/retirement modal (deployed/legend gated) + Hiring free/notice mode swap + Hall single-view tabs/Veterans/Roll/Legacy/fund/ledger modal; LAN idle/connected showroom + compact lineup + collapsed Section Coverage; Boot/Results/Lobby/Profile/Settings/Onboarding v4 copy/theme + 3D showrooms; no XP/level/class/rarity/armory/equip/refresh/lock-in and no old flat model cards/portraits; era labels/copy/tokens via profile/`EraThemeTokens`/manifests; accessibility/text-density budgets |
| Atmospheric UI rendering + 3D showrooms | Local presentation | Active screens: runtime-captured real mission-world plates (era-profile `map.backdrop` views of `WW1PocketWorld` terrain/kit/sky; one-time capture, cached, world freed; deferred capture-node attach/cleanup/warnings) + light grade/fog/haze/rain/vignette shader (motion frozen in headless/reduced-motion) + neutral era-token fallback + paper/board 9-slice sheets. High-res static `MercenaryShowroom3D` transparent on-change SubViewports use committed LOD0 WW1 soldier/rifle GLBs + `WW1SoldierPoser` poses in Boot/Deploy/Roster/Hiring/Hall/Results/LAN + compact bust entries; legacy flat `MercenaryModelPreview`/`MercenaryPortrait`/`PlatformBay` components remain headless-safe but unused by active screens |

### Phase implementation state

| Phase | State | Notes |
|---|---|---|
| Phase 0 | Merged on main | Playtest controls (mouse look, grounded jump/step-up/stamina/ladder-reload) + guidance clarity + test-loop speedup |
| Phase 1A | Implemented & tested; wired into Phase 2 | Company/mercenary/recruitment/deeds catalogs/rules/parity + v4 save validation/recovery |
| Phase 1B | Implemented & tested; state/UI consumption wired in Phase 2 | Kit patterns/ww1 manifest/Section Work rules/catalogs/parity + mission/sector fields; runtime/ENet consumption pending Phase 3/4 |
| Phase 2 | Merged on main `8582e6e`; v4 UI feedback pass implemented/tested on branch `ww1/ui-mercenary-models`, pending review/merge | v4 state/save/hard reset; simplified visual-first 3-tab atmospheric UI with visible MERCENARIES, high-resolution real LOD0 3D showroom centerpieces + compact bust entries, progressive disclosure (kit drawer/ledger modal/hiring mode toggle/Hall tabs/collapsed coverage), real-game world-plate deferred attach fix, Results debrief/LAN showroom layouts; v4 headless + Forward+ probes at 1920x1080/1600x900/1280x720; Python/GDScript cleanup and tests; manual visual/touch/focus/accessibility sign-off pending |
| Phase 3 | Pending | Trench runtime integration of resolved kit/capability revive/relief/crew tasks/scaling/field-mod effects/Section Work settlement feed |
| Phase 4 | Pending | WW1 ENet protocol v4 co-op replication/authoritative Section Work state/per-peer settlement/reconnect/smokes; replaces legacy LAN mission path |
| Phase 5 | Pending | Tuning, manual/QA/accessibility/listening/2-PC LAN/perf, next-era design, legacy cleanup and full multi-era tokenization; Gates 1-5 unsigned |

## Ownership Rules (Current Active Path)

| State | Owner | Rules |
|-------|-------|-------|
| Player profile / company roster | Local player (host validates rules in co-op) | Active save v4 `janus-company-v1`; max 3 mercenaries per player; canonical company dict with synced roster view; roster cap/recruitment/settlement/treatment/retirement/Hall/ledger deterministic rules; local-only files with atomic backups/recovery |
| Contract offering | Host / deterministic local seed | 2-3 transparent seeded options showing risk/fee/optional bonus/intel/era/side/time and bound mission; no hidden flags/reward multiplier/player level scaling; WW1 sides British/German bound to shared Ancre/Juniper mission records; single Deploy starts mission; only deployed mercenary deploys/settles |
| Kit preview / deploy | Local presentation (read-only) | Resolved from era/side manifest for selected merc; side toggle preview only; no equip/unequip/shop/lock-in chain; validation/manifest rules owned by kit rules/catalogs |
| Mission objectives / extraction | Host | Active WW1 order templates + side-aware objectives; solo flow completes required objectives on runtime victory then calls idempotent settlement/extract; failure marks deployed active merc dead and calls fail settlement (permadeath/no fee); legacy mission scene retains its own host checks for LAN path |
| Combat outcomes / downs / death | Host | 25% armor reduction/point, downed below 25% health, 25 HP revive cost/+50 heal/30 s bleed/no self-revive/no regen (permadeath preserved). Phase 2 pure `combat.py`/GDScript capability-revive helpers exist; legacy LAN runtime still uses its Support-only hook until Phase 3/4/5 integration |
| Ambient battle state (legacy mission scene only) | Host | `BattlefieldRules` deterministic seeded state + compact snapshots; ambient actors never count for objectives/damage players (friendly fire disabled) |
| Final key capture / optional defense (legacy mission) | Host | Legacy mission scene retains local final-garrison/defend flow; outcomes settle through active v4 GameState. WW1 trench runtime uses its own relief/phase rules; Phase 3 runtime Section Work integration pending |
| Session membership (current LAN path) | Host | Host + up to 6 clients; late joins rejected after mission start; protocol v3; carries WW1 mission/player-side contract payload into legacy mission path; WW1 protocol v4 is Phase 4 |
| Save file / profile / local settings / onboarding flags | Local player | Local filesystem only; v4 `janus-company-v1` atomic writes + backups/recovery; **hard reset below v4 clears saves/backups/journal (no migration)**; single local profile per PC; no cloud/telemetry |
| Shell/UI ephemeral state | Local player (ephemeral UI/session state) | Selected tab/section pane, selected order, muster UUID, kit preview side, dossier side, hiring tier/pattern selection, feedback strings, LAN session state, onboarding overlay; persistent company data lives only in v4 profile/company |
| Era profile / mission runtime registry / loading plan | Local data + local player | `game/data/era_profiles.json` (`EraRegistry`/`EraProfile`/`EraThemeTokens`/`EraContext`) selects runtime/flow scenes, side defaults/labels/colours, content/loading paths, copy/theme tokens and save metadata (schema 4). Loading consumes profile preload manifest/`janus-loading-plan-v1`, preloads local res:// assets/content, deterministic headless fast path, routes solo to generic `mission_flow` host/trench runtime and LAN sessions to legacy fallback scene pending Phase 4; no hardcoded era/mission/side ids in shared flow |
| Mission flow host / result mapping | Local player (solo) | `mission_flow.gd` configures/instantiates data-selected runtime, owns pause/resume/abort guard, maps normalized runtime results via `MissionFlowRules.apply_result` into v4 `GameState` settlement/objectives/permadeath/journal/save/Results plan `last_mission_plan`; no era/mission/side hardcodes |
| Diagnostics report / export | Local player | Generated from local v4 profile/save/journal/status only; written to `user://diagnostics-*.json`; no uploads; Profile UI shows schema 4/hard-reset note/company/Hall/ledger/journal |

## Multi-Era Ownership & Seams (Foundations Seeded; Mission Flow/Loading/Contract-Side/Result Seams + Phase 2 3-Tab UI State Wired; Migration Pending)

| State / Seam | Owner | Rules |
|---|---|---|
| Era profile registry / `active_era_id` | Local player content + local presentation (read-only profile data) | `game/data/era_profiles.json` (`janus-era-profiles-v1`) validated content; profile resolves theme/copy/factions/map renderer/runtime scene/audio/preload/save metadata via `EraRegistry`/`EraContext`; active `active_era_id` lives in v4 company profile; theme/copy are local presentation only, never authoritative networked state |
| Company persistent state | Local player (host validates roster/outcome rules) | Company/roster/mercenary records, ledger, Hall/Veterans/Roll, intake/notice, journal, settings/onboarding global across eras; per-era buckets under `eras.<era_id>`; v4 hard reset below 4; adding eras must not wipe company |
| Era profile/theme helper APIs | Shared rules/UI helper (local) | Python `content.era_profiles` authoritative mirror of GDScript `EraProfile`; `EraRegistry` resolves mission runtime kind/scene/contract descriptor/loading plan/save metadata; `EraThemeTokens` exposes palette/fonts/glyphs/labels/fallback tracking; `EraContext` caches registry for flow/loading/contracts/UI/results and supports test override. Synthetic `test_1918_front` fixture exists only in tests |
| Contract runtime config / normalized contract descriptor | Host (contract generation/selection) + local presentation | `EraRegistry.resolve_contract` produces `janus-contract-descriptor-v1` with transparent fee/optional/risk/intel/side/mission; `ContractRules` side labels/shorts/colours/factions derive from profile registry; host authority/local `$0` rules unchanged; full cross-era contract board/era selector UX pending Phase 5 |
| MissionRuntimeRegistry / MissionResult / LoadingPlan | Host runtime (outcome) + local presentation (loading/results) | Profile runtime scenes map kind -> scene; `MissionRuntimeRegistry` resolves runtime/flow scenes and legacy fallback for active LAN sessions pending Phase 4; `MissionFlowRules` emits `janus-mission-result-v1` + person-first settlement plan; `LoadingRules`/loading screen consume plans/preload/side/copy/theme data |
| Legacy `legacy_ww2_*` + legacy mission scene | Temporary local legacy path (to delete Phase 5) | Retained only as current LAN co-op runtime, net-smoke target and legacy tests/probes; not an era profile/pack and never default solo mission; replaced when Phase 4 WW1 co-op lands |

## Next-Era (WW1) Ownership & Standards (Phase 2 UI/State/Save v4 Implemented; Phase 3-5 & Gates Pending)

| Area | Owner (target WW1 design) | Rules / standards |
|---|---|---|
| Era pivot standards/carryover | Project docs + validator | `docs/design/ww1_standards.json` canonical; `tools/validate_standards.py` in `verify`; active WW1 catalogs/state/services/save v4/3-tab UI/preview visuals/pocket world/solo trench mission implemented and tested on branch; Phase 3 runtime integration, WW1 ENet co-op, manual QA and Gate sign-off remain pending |
| Save/profile hard reset (below v4 -> fresh v4) | Local player (host validates roster rules) | **Implemented:** schema 4 `janus-company-v1`; below-v4 profiles/backups/journal cleared, fresh Founder + 3 Volunteers + GBP 120 + default settings; no migration; v4 backup/recovery works; diagnostics/profile note updated |
| Active WW1 catalogs/contracts/identity | Content loaders/validators + host rules | Active WW1 eras/weapons/enemies/maps/missions + company traits/deeds/rules, kit patterns/ww1 manifest, identity_ww1 validated strictly; side-selectable transparent orders; v4 catalog-driven identity with period nicknames/look pools/side visual identity; legacy role/class blocks only for legacy mission scene/pending Phase 3/5 |
| Sector/mission pure rules + parity (implemented) | Host (pure rules) | `core/ww1_sector.py`/`ww1_actions.py`/`ww1_movement.py` reference + GDScript mirrors/golden fixtures; trench runtime/flow wired solo; protocol v4 co-op pending Phase 4 |
| Trench movement/interaction | Host rules + local presentation | Fire-step/duckboard/kit step-up/support/block, grounded jump (~0.98 m apex not trench walls), ladder/vault smooth path/camera + procedural FP rail-hand/weapon-lowered pose, wire/dugout/grenade/bayonet/bolt/reload timings owned by pure rules; mouse-look X fixed right-turns-right with non-inverted Y |
| Quality gates | User + reviewers | Gate 0 decisions recorded in `WW1_VERTICAL_SLICE.md`; Gates 1-5 (Look-Dev, hero benchmarks, Rifle Feel Lab, slice lock, release readiness) must be signed off honestly; Phase 2 visual/UI work does not imply Gate 1 sign-off |

## Implementation Mapping

| Rule area | Implemented in | Notes |
|-----------|----------------|-------|
| Company/mercenary/recruitment/deeds + v4 save rules | `game/src/core/{mercenary,company,recruitment,deeds}.py`, `game/src/platform_services/save.py`, `game/data/{company_traits,deeds,company_rules}.json`, `game/src/rules/{mercenary_data,company_rules,recruitment_rules,deeds_rules}.gd`, `game/src/app/{game_state,save_service}.gd` | Pure deterministic v4 rules/catalogs/validators/parity + active v4 state/save/UI; legacy roster/progression modules deleted; schema 4 hard reset below v4, backups/recovery, local-only |
| Kit patterns + Section Work pure rules | `game/src/core/{kit_patterns,section_work}.py`, `game/data/{kit_patterns,ww1/kit_ww1}.json`, `game/src/rules/{kit_rules,section_work_rules}.gd`, additive `missions_ww1`/`sector_ancre_juniper` fields | Implemented/tested + Phase 2 UI kit resolution/display/coverage; runtime host mechanics (revive/relief/crew tasks/scaling) pending Phase 3 |
| Combat/ballistics | `game/src/core/{combat,ballistics}.py`, `game/src/rules/{combat_rules,combat_ballistics}.gd` | Pure deterministic rules/parity; capability revive helpers active in rules; legacy LAN runtime/Support-only hook pending Phase 3/4/5 integration |
| Contract offering/deployment | `game/src/core/contracts.py`, `game/src/rules/{contract_data,contract_rules}.gd`, `game/src/app/game_state.gd`, `game/src/ui/hub.gd` | Transparent deterministic 2-3 orders with terms/intel/side/mission binding; Deploy flow uses single action; no hidden flags/level multiplier/lock-in chain |
| Mission sequencing | `game/src/core/missions.py`, `game/data/{missions.json,ww1/missions_ww1.json}`, `game/src/rules/mission_flow_rules.gd` | Pure Python + GDScript; active WW1 order templates/side enemy pools/optional objectives; mission flow maps normalized outcomes to v4 settlement |
| Session membership/lock-in/host loss | `game/src/net/transport.py`, `game/src/net/session_net.gd`, `game/src/ui/{lobby,lobby_panel}.gd` | Pure host-authoritative protocol v3 model for legacy LAN path + ENet wrapper; lobby/mercs/coverage UI v4; protocol v4 WW1 co-op pending Phase 4 |
| Local save/logging | `game/src/platform_services/`, `game/src/app/save_service.gd`, `game/src/ui/profile.gd` | Local fs only; Godot `user://`; v4 `janus-company-v1` hard reset below v4 clears save/backups/journal; v4 backup recovery; diagnostics/journal local-only |
| Screen flow / UI | `game/src/app/main.py`, `game/src/ui/*.gd`/`*.tscn` | Pure model 3-tab DEPLOY/MERCENARIES/LAN + LOADING/MISSION/RESULTS (internal section ids stable); Godot Boot, 3-tab hub with 3D showrooms + progressive disclosure, LobbyPanel, Loading, generic mission flow/trench runtime + legacy LAN mission, person-first showroom Results, Settings, Profile, onboarding/help overlay, ledger paper/retirement hold button |
| Company UI state / atmosphere / showrooms / map | `game/src/app/game_state.gd`, `game/src/ui/{hub,mercenary_showroom,company_ui,hold_button,paper_style,ink_stamp,world_backdrop_capture,command_backdrop,tactical_map}.gd`, `game/shaders/ui/backdrop_grade.gdshader`, `game/data/era_profiles.json` map backdrop metadata, `game/src/rules/{strategic_map_rules,identity_rules}.gd` | v4 canonical company dict + synced roster view; deterministic persisted intake/notice, selection/dossier tab/kit preview side ephemeral; 4 historical map pins rendered ink-on-parchment from existing `TacticalMap`/`StrategicMapRules` data; runtime real-world plates per UI mode from era-profile metadata (deferred ready-safe capture) + paper sheets; active screens show high-res real LOD0 3D showrooms and never instantiate old flat model cards |
| Multi-era profiles/registry/theme/save metadata | `game/data/era_profiles.json`, `game/src/content/era_profiles.py`, `game/src/rules/{era_profile,era_registry,era_context}.gd`, `game/src/ui/{era_theme_tokens,company_ui}.gd` | Data-driven WW1 default + synthetic `test_1918_front` fixture; v4 save metadata schema 4; shared screen copy/labels/tokens via profile/CompanyDisplay; remaining full tokenization/era selector/flat-data move pending Phase 5 |
| Shared UI visuals/accessibility | `game/src/ui/{ui_theme,command_backdrop,world_backdrop_capture,paper_style,ink_stamp,command_emblem,command_glyph,tactical_map,ledger_paper,onboarding_overlay}.gd`, `game/shaders/ui/backdrop_grade.gdshader` | No runtime deps; serif display typography/palette/ink buttons/stamps, aged parchment/map/ruled/board/plaque sheets, runtime mission-world plate backdrop (era metadata -> cached views, neutral fallback, reduced-motion static), post-grade fog/haze/rain/vignette over real pixels, high-contrast/focus/reduced-motion helpers; legacy preview components unused; visible text-density budgets and synthetic-era panel/theme tests |
| Loading transition + solo mission flow | `game/src/rules/{loading_rules,mission_flow_rules}.gd`, `game/src/ui/{loading,mission_flow,trench_mission,trench_player,trench_enemy_actor,trench_mission_hud,trench_compass,trench_guidance_overlay,trench_waypoint_marker}.gd`, `game/src/ui/ww1_pocket_world.gd`, `game/src/rules/ww1_*.gd` | Era-profile/mission-driven resource plan/runtime routing/progress/stage/failure; threaded preload/min display/timeout Forward+ + deterministic headless fast path; loadout/Loading -> mission_flow host -> trench runtime -> normalized result -> v4 settlement -> Results; Phase 3 runtime Section Work hooks pending |
| Onboarding/help + pure rules | `game/src/rules/{story_copy,onboarding_rules,contextual_help}.gd`, `game/src/ui/{onboarding_overlay,boot,hub,mission}.gd` | 9-step Field Manual reworded for v4 company/people/kit/permadeath/Section Work, persisted state, reduced-motion/contextual hints |
| Local profile diagnostics | `game/src/app/save_service.gd`, `game/src/app/game_state.gd`, `game/src/ui/profile.gd`, `tools/playtest_check.py` | v4 schema/validation/backup/archive/delete/restore/status/journal/diagnostics; local-only JSON export; schema 4 hard-reset note truthful |

## Boundary Rules

- `core` is the source of truth for rules and depends only on itself/stdlib.
- `content` loads/validates data and depends only on stdlib.
- `platform_services` handles local I/O and logging; no core business rules.
- `net` models host authority and may depend on `core`, not on `app`/platform.
- `app` composes layers; `core` must never import `app`, `net`, or platform code.

If ownership or boundaries change, update this file and
`docs/ARCHITECTURE.md` in the same PR.
