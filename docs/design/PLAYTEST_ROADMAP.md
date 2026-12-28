# Playtest Roadmap - Mercenary & Section Work Redesign

**Status:** Canonical current roadmap, signed off 2026-12-28. **Implementation
progress (2026-12-28; Phase 2 merged on main `8582e6e`; post-playtest v4 UI
feedback pass implemented/tested on branch `ww1/ui-mercenary-models`, pending
review/merge):**
- **Phase 0** playtest control fixes (mouse look, jump/step-up/kit colliders,
  stamina, ladder traversal/reload presentation, trench guidance), test-loop
  speedup and phase merges are on main.
- **Phase 1A** pure company/mercenary/recruitment/deeds rules, catalogs,
  validators, GDScript parity mirrors/shared fixtures and v4 save
  validation/hard-reset/recovery are implemented and tested; **now consumed by
  Phase 2 active state/save/UI**.
- **Phase 1B** pure kit-pattern/era-manifest/Section Work rules, catalogs,
  validators, GDScript parity mirrors and golden fixtures are implemented and
  tested; kit resolution/coverage display is consumed by Phase 2 UI, while
  trench runtime host consumption (resolved items/capabilities, capability
  revive, team relief/abandon-down, crew tasks/field stores, 1-7 scaling,
  hard-modifier/field-mod effects) is Phase 3 pending.
- **Phase 2** is merged on main `8582e6e` and the v4 UI feedback pass is
  implemented/tested on branch `ww1/ui-mercenary-models` (pending merge):
  active v4 `janus-company-v1` save/state (hard reset below v4, no v3
  migration), simplified visual-first 3-tab visible `DEPLOY` / `MERCENARIES` /
  `LAN` shell with compact header, large high-resolution real 3D soldier/rifle
  showrooms (`MercenaryShowroom3D` committed LOD0 GLBs, static on-change
  SubViewports with MSAA 4x/FXAA/debanding/anisotropic filtering/overcast
  lights/contact shadow), compact 3D bust entries + hover/focus summaries +
  click/keyboard-expanded dossiers, and progressive disclosure: DEPLOY
  transparent orders/ink-on-parchment operations map/concise Muster + vertical
  roster selector/kit drawer + side toggle/single Deploy; MERCENARIES Roster
  Muster Roll + expanded dossier/stamp/treatment/gated retirement hold modal +
  ledger modal, Hiring free/paid mode toggle with persisted once/cycle tiered
  notices GBP 40/80/140, Hall single-view tabs Hall of Fame/Roll of
  Honour/Veterans/Legacy fixtures/Fund; LAN signal board + idle/connected
  showroom/compact lineup/collapsed Section Coverage; person-first showroom
  Results debrief sheet; Boot/Loading/Settings/Profile/Onboarding v4 copy;
  legacy progression/roster/class/XP/rarity/armory/equip/refresh/lock-in
  cleanup. The full-bleed atmospheric WW1 Somme treatment keeps backdrops built
  from the actual committed mission world (era-profile `map.backdrop` metadata
  drives `WorldBackdropCapture` to load `WW1PocketWorld` terrain/trench kit/
  overcast sky once in a hidden SubViewport, render per-screen camera/lighting
  views into cached runtime plates, then free the world; `CommandBackdrop` +
  `backdrop_grade.gdshader` cover-fit/grade real mission pixels with light
  fog/haze/rain/vignette, frozen under reduced motion/headless, neutral
  era-token fallback; no separate backdrop scene/art) with a real-game startup
  fix (deferred capture-node attach + deferred `_ready` coroutine start +
  cleanup/warnings so ready-time screen child setup no longer falls back on
  `Parent node is busy`/null-tree errors). Aged parchment/map/ruled/board/
  plaque field sheets, serif typography, ink buttons/stamps, responsive
  layouts; active screens never instantiate old flat `MercenaryModelPreview`/
  `MercenaryPortrait` widgets (legacy preview components remain unused). Copy
  uses visible MERCENARIES/company terms while co-op Section Work/Coverage
  remain. Headless + Forward+ 1920x1080/1600x900/1280x720 v4 probes/screenshots/
  contact sheets captured outside the repo under `lookdev-shots/p2_ui/v4`
  (16 shots incl. Loading + 2 sheets); manual visual/touch/focus/accessibility/
  interactive sign-off pending.
- **Phase 3** (trench runtime integration of Section Work + resolved kits),
  **Phase 4** (WW1 ENet session protocol v4 co-op replication/settlement/
  reconnect/smokes) and **Phase 5** (tuning/manual QA/next-era design/legacy
  cleanup/full multi-era tokenization) remain pending. Gates 1-5 are not signed
  off. Legacy `mission.tscn`/`legacy_ww2_*`/protocol v3 remain only for the
  current LAN path/net-smoke until Phase 4 replaces them.
This supersedes older V1 WW2-era planning and the old `docs/V1_BACKLOG.md` /
`docs/V1_AUDIT.md` prioritization for this phase while those documents remain
historical gap/audit references. The binding product contract is
[`MERCENARY_AND_SECTION_WORK.md`](MERCENARY_AND_SECTION_WORK.md); numeric
standards live in `docs/design/ww1_standards.json`; multi-era rules
live in [`MULTI_ERA_ARCHITECTURE.md`](MULTI_ERA_ARCHITECTURE.md) and
[`MULTI_ERA_DROP_IN_GUIDE.md`](MULTI_ERA_DROP_IN_GUIDE.md). Truth status lives
in [`docs/context/CURRENT_STATE.md`](../context/CURRENT_STATE.md).
**Baseline:** main `8e4c01b` (2026-12-28), clean worktree
`design-mercenary-roadmap` branch `ww1/mercenary-section-roadmap`; current
Phase 2 branch fast-forward merged with `origin/main` `643d80b` (Phase 0
guidance/reload pass).

---

## 1. Current Implemented Status (Truthful Baseline, 2026-12-28)

| Area | Status (this branch) | Evidence / caveat |
|---|---|---|
| Pure-Python deterministic rules/content/services/app model | Implemented and tested; pytest + branch coverage gate >= 95% over `game/src` | `game/src/{core,content,platform_services,net,app}`; Phase 2 removed deleted legacy roster/progression modules; `dev.py verify/coverage`; deterministic multiplayer harness |
| Active content/data | **WW1 Somme/Ancre Sept 1916**: 10 weapons, 8 enemy archetypes, shared `ancre_trois_tilleuls`/`juniper_pocket` sector, 2 side-selectable orders, company traits/deeds/rules, kit patterns/ww1 manifest, v4 identity; transparent contracts (fee/optional/risk/intel) | Save schema 4 `janus-company-v1`; no levels/XP/classes/rarity/capacity/shared stash/gear shop/refresh/lock-in in active path |
| Godot 4.8 client UI | **Visible 3-tab DEPLOY/MERCENARIES/LAN shell** with v4 company state/UI: simplified one-focus-per-screen visual-first layout, high-resolution real LOD0 3D showrooms (`MercenaryShowroom3D`) as Boot/Deploy/Roster/Hiring/Hall/Results/LAN centerpieces + compact 3D bust entries, hover/focus summaries, click/keyboard-expanded dossiers and progressive disclosure (kit drawer, ledger modal, hiring free/notice mode toggle, Hall tabs, collapsed Section Coverage); real-game deferred-attach world-plate backdrop fix; MERCENARIES/company copy with co-op Section Work/Coverage kept | Phase 2 merged on main `8582e6e`; v4 UI feedback pass implemented/tested on branch `ww1/ui-mercenary-models` pending merge; Forward+ 1920x1080/1600x900/1280x720 v4 probes + contact sheets captured (temp `lookdev-shots/p2_ui/v4`, 16 shots/2 sheets); manual UI visual/touch/accessibility/interactive sign-off pending |
| Atmospheric UI visuals + real 3D showrooms (no old flat cards) | Visual-first full-bleed WW1 Somme treatment built from the actual mission world: era-profile `map.backdrop` (`world_plates`) drives `WorldBackdropCapture` to load `WW1PocketWorld` terrain/strip/water/trench kit/overcast sky once in a hidden SubViewport, render per-mode camera/environment views into cached runtime plates, then free the world (deferred ready-safe capture/cleanup fix); `CommandBackdrop` cover-fits plates and `backdrop_grade.gdshader` adds only light grade/fog/haze/rain/embers/vignette/grain over real mission pixels (frozen under reduced motion/headless; neutral era-token fallback). No separate backdrop scene/art; aged parchment/map/ruled/board/plaque 9-slice field sheets, serif display typography, ink buttons/stamps, responsive 1280x720 layouts. `MercenaryShowroom3D` renders committed LOD0 soldier/rifle GLBs + poser guard/weary poses in transparent static on-change SubViewports (MSAA4x/FXAA/debanding/anisotropic/overcast lights/contact shadow, >=960 px hero target); active screens never instantiate old `MercenaryModelPreview`/`MercenaryPortrait` (legacy preview components remain unused) | `tests/unit/{company_ui_v4,ww1_ui_theme,ui_theme,era_profiles}_test.gd` (showroom/no-old-widget/deferred-backdrop/backdrop-metadata/fallback assertions), `ui_polish_test.gd`, `mercenary_model_preview_test.gd` (component only); Forward+ inspection at 3 resolutions; manual reference-GPU perf/accessibility/visual sign-off pending |
| WW1 trench mission runtime + normal solo flow | Implemented & merged on main: lean solo `trench_mission.tscn/.gd` + player/enemy/FX/HUD/compass/guidance/rules; normal solo contract flow Deploy -> `GameState.start_mission` -> Loading -> generic `mission_flow` host -> `trench_mission` -> normalized `janus-mission-result-v1` -> v4 settlement -> Results; both missions/sides; probes/soaks green | `docs/lookdev/TRENCH_MISSION.md`; Phase 3 runtime integration of resolved kits/Section Work mechanics pending; no WW1 ENet co-op replication; legacy LAN path still uses legacy mission scene |
| Compiled 256 m Juniper Trench pocket world | Implemented, deterministic rebuild, `WW1TerrainField`/`WW1PocketWorld`, 7 stations, Forward+ benches at 1080p within budgets | Look-dev/pocket evidence; external Gate 1 review + manual QA pending |
| Multi-era seams | Foundations + mission flow/loading/result/side/copy/theme/UI v4 state wired; synthetic `test_1918_front` fixture/profile + panel prove zero WW1 hardcodes | Remaining: full shared UI palette/backdrop/map/StoryCopy/identity/audio tokenization, era selector/cross-era UX, flat WW1 data/assets move, legacy cleanup, static era-id guard (Phase 5) |
| Animations / audio / performance | WW1 CC0 animation library, Feel Lab/rifle timelines, `WW1AudioRuntime` wired into trench runtime/Feel Lab, perf probe/F3 overlay/structural budgets/1080p baselines | Authored two-handed rifle clips/manual listening QA/Gate 2/3 sign-off pending |
| Save/persistence | **v4 `janus-company-v1` schema 4** active: strict validation, Founder + 3 Vol + GBP 120, company-global/era buckets, atomic saves, backup rotation/recovery, hard reset below v4 clears saves/backups/journal with no migration; Profile diagnostics v4 note/summary | Python/GDScript v4 save tests; legacy v3 migration path removed |
| LAN co-op | Real ENet lobby/join/lock-in/start flow (1 host + 6 clients, 7 max), session protocol v3; LAN tab merc card/Section Coverage/field notes; **existing LAN mission path still uses legacy mission scene** (`legacy_ww2_*` + `mission.tscn`) until Phase 4 | Headless ENet lobby + legacy mission smoke green; manual 2-PC QA pending; WW1 co-op/protocol v4 is Phase 4 |
| Legacy WW2 content | `legacy_ww2_*` catalogs + legacy `mission.tscn` retained only for LAN co-op path/legacy tests/probes | Delete in Phase 5 after WW1 co-op replaces LAN |
| Gates 1-5 / manual QA | **Not signed off**: external blind/manual Gate 1 review, Gate 2/3 hero/Rifle Feel sign-off, Phase 3-5 integration/tuning, manual interactive/listening/accessibility/2-PC LAN/reference-GPU QA | Never claim gates signed or redesign complete before Phase 3-5 code/tests/QA land |

### Phase 0 playtest fixes (merged on main)

Mouse look/capture, grounded jump/step-up/kit colliders, sprint stamina tuning,
smooth ladder traversal + reload presentation, trench objective guidance/wayfinding
and reload clarity are merged on main (including `643d80b`). Test-loop speedup
(parallel Python/GDScript runners, scoped `--changed`/`quick`/`impact`) is also
merged. Phase 0 work is no longer pending.

---

## 2. Execution Order, Dependencies & Parallelization

```
Phase 0 (finish/merge playtest fixes) ──► Phase 2 (UI) ──► Phase 3 (runtime integration) ──► Phase 4 (ENet co-op v4) ──► Phase 5 (tuning/QA/next eras)
Phase 1A (company/recruitment/deeds/Hall/save v4) ─┤
Phase 1B (kit grammar/patterns/manifests/Section Work) ─┘
        └── GDScript parity + shared fixtures ──► all phases
```

- **Phase 1A and 1B are parallelizable** (different modules/data; share only
  catalog schema names fixed in the canonical design). GDScript parity for
  each stream runs alongside its Python stream.
- **Phase 2 UI** can start from mock/static data once catalog schemas are
  parked, but should consume Phase 1 APIs/catalogs and not edit `hub.gd` while
  Phase 0 UI fixes are in flight; merge Phase 0 first.
- **Phase 3 runtime integration** depends on Phase 1A/1B pure rules + Phase 2
  UI/data plumbing; it also depends on Phase 0 trench player/collision fixes
  to avoid conflicts in `trench_player.gd`/`trench_mission.gd`.
- **Phase 4 ENet co-op** depends on Phase 3 hooks; keep legacy LAN fallback
  until Phase 4 passes smokes.
- **Phase 5 tuning/QA/next eras** after the loop is playable; non-WW1
  production eras are design/pipeline only until funded art/runtime exists.
- **Gate discipline:** Gate 1 visual sign-off is still pending from earlier WW1
  work. The redesign proceeds as playtest-stage work per user direction, but
  keep visual changes within the existing operations-table/theme tokens, run
  probes, and never claim Gate 1–5 passed.

---

## 3. Phase 0 — Finish Playtest Fixes, Test Loop & Merge

**Goal:** Land the in-flight playtest feedback fixes on main cleanly so the
redesign builds on stable movement/feel and has one baseline.

| Workstream | Tasks | Owner candidate | Depends on |
|---|---|---|---|
| P0-A Movement/input | Finish mouse-look capture/sensitivity feel, jump/step-up/clipping fixes, stamina behavior/tuning; regression tests/probes | Gameplay/player stream | In-flight branches |
| P0-B Animation/feel | Ladder traversal and reload animation fixes; preserve pure-rules timing authority + event-driven FX/audio | Animation/runtime stream | In-flight branches |
| P0-C Mission clarity | Objective/feedback/HUD clarity fixes in trench runtime; keep debrief truthful | Runtime/HUD stream | In-flight branches |
| P0-D Stabilize/merge | Resolve branch conflicts, run targeted GDScript tests + trench probes/soaks, update docs truth, merge to main, record new baseline SHA in this roadmap/CURRENT_STATE | Integrator | P0-A/B/C |

**Exit criteria:** all in-flight fixes merged to main with regression tests/
probes green; `python tools/dev.py verify` and relevant `godot-test`/trench
probes pass; README/CURRENT_STATE/TRENCH_MISSION reflect real controls/status;
no redesign code mixed in except this docs commit. **Deliberate non-goals:**
no economy/roster/UI rewrite here.

---

## 4. Phase 1 — Pure Rules/Data/Save v4 (Parallel Streams A + B) + GDScript Parity

**Goal:** Implement the canonical Mercenary & Section Work rules, data
catalogs, validators and clean v4 save **before** UI/runtime rewrite. Pure
Python + GDScript only; no Godot scenes required for Phase 1 exit.

### Phase 1A — Company, Mercenary, Recruitment, Deeds/Legends/Hall, Save v4
Owner candidate: **Rules/company stream**.

- Shared catalogs: `game/data/company_traits.json` (`janus-company-traits-v1`),
  `deeds.json` (`janus-deeds-v1`), `company_rules.json`
  (`janus-company-rules-v1`); `identity_ww1.json` update (period nicknames,
  look pools, side `visual_identity`, remove class/origin-uniform coupling).
- Pure Python: `core/mercenary.py`, `core/company.py`, `core/recruitment.py`,
  `core/deeds.py`, simplified `core/identity.py`, updated `core/contracts.py`
  (fees/risk/optional/intel, no hidden/level multiplier), `core/combat.py`
  revive capability helper; delete `core/progression.py` XP/spec/player level
  functions and old `core/roster.py` rarity/class/capacity/equipment logic.
- Save: `platform_services/save.py` schema v4 `janus-company-v1` validation,
  fresh profile (Founder + 3 Volunteers + £120), hard reset below v4, v4
  backups/recovery, diagnostics fields; no v3 migration.
- Content validation: update `loaders.py`/`validate_content.py`/`ww1_validation.py`
  for new catalogs/save metadata; delete deprecated role/class/capacity checks;
  add negative fixtures.
- Deterministic splitmix64/FNV seed stream and candidate/retirement/pension
  settlement rules with parity fixture `game/tests/parity/company_v4_cases.json`
  + `recruitment_legends_cases.json`; save v4 tests (fresh/hard-reset/backup/
  corrupt/no legacy fields).

### Phase 1B — Kit Patterns, Era Manifests, Capabilities, Section Work
Owner candidate: **Kit/data stream** (parallel with 1A).

- Shared `game/data/kit_patterns.json` (`janus-kit-patterns-v1`: 14
  capabilities, 6 mod families, 10 patterns, 9 crew-task templates);
  `game/data/ww1/kit_ww1.json` (`janus-era-kit-v1`: 8 WW1 patterns × sides ×
  3 tiers, items/ratings, mod bindings, 8 crew tasks, visual identity,
  `black_powder: "issue"`); `era_profiles.json` `content.catalogs.kit` +
  shared catalog paths + preload; remove `roles_ww1.json` role/class/kit
  blocks (keep weapon action timings).
- Pure Python: `core/kit_patterns.py` (validation, recipe/cross-era/
  wrong-side/black-powder/tier-cap checks, resolution, clamp math, coverage,
  soft labels, tier power delta) and `core/section_work.py` (roles, coverage,
  scaling 1–7, work seconds, pin/lane coverage, revive capability/channel,
  credits/citations, relief/abandon gate, field stores).
- Mission/sector data extensions: `player_scaling` 1–7, `crew_tasks`, `lanes`,
  `field_stores`, `support_calls`, `withdraw`, deed event bindings,
  hard-modifier/optional bonus metadata; loader validation + negative tests.
- Synthetic second-era synthetic kit manifest fixture/test (no WW1 labels/items
  in shared rules); parity fixture `era_kit_cases.json` +
  `section_work_cases.json`.

### Cross-stream Phase 1 deliverables / exit criteria

- Both streams: GDScript parity mirrors (`mercenary_data.gd`, `company_rules.gd`,
  `kit_rules.gd`, `recruitment_rules.gd`, `deeds_rules.gd`,
  `section_work_rules.gd`) and shared golden fixtures replayed in Python +
  GDScript; `era_registry.gd`/`era_profiles.py` catalog accessors; strict
  validators incl. synthetic era tests; branch coverage ≥95% `game/src`.
- **Exit criteria:** `python tools/dev.py verify`, `test`, `coverage`, and
  targeted GDScript tests green; pure rules implement every D1–D10 rule,
  clamp, cost, formula, scaling table, deed, validator negative; save v4
  fresh/hard-reset passes; unknown/cross-era/wrong-side/tier-cap rejections
  proven; no XP/level/class/rarity/shared-stash code path remains in active
  pure rules; docs/CURRENT_STATE truth updated. No UI/runtime/ENet edits yet
  except test bindings; no `game/src/ui` rewrite here.

---

## 5. Phase 2 — 3-Tab UI, Dossier/Draft/Notice/Kit Preview, Retirement/Hall/Results & Probes

**Goal:** Replace the 6-tab command shell UI with the signed 3-tab
`DEPLOY` / `SECTION` / `LAN` experience fed by Phase 1 data/rules.

Owner candidate: **UI stream** (coordinate with Phase 0; depends on Phase 1).

| Workstream | Scope |
|---|---|
| P2-A Shell & Deploy | 3-tab shell + header `LEDGER £n · SECTION x/3`; DEPLOY one board = order cards (risk/fee/optional/intel, era/time/side, no `???`/placeholder) + Muster roster cards + read-only resolved kit preview (pattern/kit tier/mod/capability chips/soft labels/side toggle); single Deploy action removing 3-step lock-in/Armory/equip/refresh; boot/profile/diagnostics copy |
| P2-B Mercenaries roster/dossier/hiring | MERCENARIES panes ROSTER (Muster Roll compact busts + expanded dossier, trait plain effects, flaw clarity, wounds/TREAT £15, Legend checklist/badges, kit loss risk, retire actions + hold-to-confirm retirement modal blocked deployed/eligibility reasons, ledger modal) and HIRING (free/paid mode toggle: free Volunteer rows, tier notice table £40/£80/£140 with trait/flaw/mod/kit-odds/pattern choice, post notice once/cycle, persisted candidates, no refresh, roster-full/funds reasons), selected-candidate showroom/detail |
| P2-C Hall/legacy | SECTION→HALL: 3D alcove static `UPDATE_ONCE` (up to 3 featured Legends using existing preview models in era/side uniform + look + keepsake), accessible structured cards/lists for Hall/Veterans/Roll of Honour/Legacy; Roll of Honour wall/list with "Fell before retirement"; Legacy cosmetic fixtures + Benevolent Fund certificate; era/token-driven labels/glyphs; text-density/accessibility |
| P2-D Results/onboarding/lobby | Person-first Results/debrief (outcomes, wounds/scars, kit returned/lost, ledger lines, deeds/citations, Section Work credits, Legend-Elect notification, return/draft/treat prompts; no XP/level/spec); onboarding/Field Manual copy; LAN lobby cards + peer titles + Section Coverage strip; Settings/Profile v4 save metadata/hard-reset copy |
| P2-E tests/probes | Rewrite/delete legacy UI tests (6 tabs/XP/rarity/class/spec/Armory/equip/refresh/lock-in); headless UI tests for shell/showrooms/progressive disclosure/dossier checklist/draft-notice rules/mode toggles/retirement modal/Hall tabs/Results/LAN coverage/text-density/accessibility/focus; Forward+ 1920x1080/1600x900/1280x720 v4 probes under temp `lookdev-shots/p2_ui/v4` (Boot/Deploy/Drawer/Hiring free+notice/Roster/Retirement/Hall/Roll/Legacy/Results/Loading/LAN/Coverage/synthetic) with synthetic-era render test and ready()-timing backdrop regression |

**Exit criteria:** no active UI references to levels/XP/rarity/class/class
capacity/Armory/equip/refresh/6-tab/lock-in chain; 3-tab flow works headless
and in Forward+ probes; all new UI copy/tokens come from era profile/manifest
(synthetic era test proves no WW1 hardcodes); retirement/draft/Hall/Roll of
Legion/Ledger display rules match canonical design; `dev.py verify/test/
coverage/godot-test` green; docs updated. Manual visual/accessibility review
checklist recorded; Gate 1 still not claimed signed. **Deliberately not here:**
mission runtime hooks/co-op (Phases 3–4).

---

## 6. Phase 3 — Trench Mission Runtime Integration

**Goal:** Make the WW1 trench runtime and `mission_flow` consume the new
deployed merc/kit/Section Work systems end-to-end solo (both missions/sides).

Owner candidate: **Runtime/gameplay stream** (depends on Phase 1 + Phase 2
data plumbing and Phase 0 movement fixes).

| Workstream | Scope |
|---|---|
| P3-A Deployed merc/kit | `mission_flow`/`GameState` passes resolved deploy snapshot (pattern/kit tier/items/mods/traits/wounded/capabilities/soft labels) via `configure_runtime`/options; `trench_mission` uses resolved primary weapon + attachments/viewmodel/FX/audio, wounded 70 HP, no deploy full-heal, deployed-merc-only settlement/reward/death; trait/mod capability hooks implemented for live domains (weapon handling/spread/overwatch/suppression/spotting/wire/revive/stealth/etc. per era rules mapping) — cut any unhooked chip |
| P3-B Revive/relief/stakes | Replace Support-only with effective-`aid>=2` capability revive: 4.0 s channel / 3.0 s trait, 25 HP cost, +50 heal, 30 s bleed, no self-revive, cancel on move/downed; team relief all living + 3 s abandon-downed hold = left behind permadeath; amend INVARIANTS wording live in this phase; hard contract modifiers/risk shown and applied |
| P3-C Crew tasks & field stores | WW1 8 crew tasks bound to trench props/nodes (wire cut, dugout charge, report/call fire/crank telephone, overwatch/pin/suppress MG, recon/patrol, revive/treat, resupply, assault node clear); specialist fast vs generic slower fallbacks; 1–2 contract-only field stores (era/side-valid, not persisted); contextual prompts/timers/rings; no specialist-only required task; solo generic-complete |
| P3-D Scaling & Section Work | Apply exact 1–7 bracket table (`player_counts` from lobby/solo) to wave counts/defenders/lanes/frontage/extra sites only (never enemy HP/accuracy/telegraphs); lane coverage/breach pressure; Section Work credit event tracking (host/pure rules), notable feed lines only, citations; deed event hooks (takedown strongpoint/dugout/patrol/wire under fire/brought home/flawless hold/etc.) emitted in normalized `MissionResult` extended `team`/`players` blocks + deeds; shared optional bonus; mission flow settlement produces person-first Results payload |
| P3-E tests/probes | Python/GDScript determinism/parity tests for crew-task timing/scaling/revive/relief/credits/deeds; trench headless smoke/gameplay/soak probes both missions/sides solo with different patterns/all-`line`; new probes for revive 4/3 s, abandon-downed, crew task fast/generic, field store use, bracket 1 counts/lane, hard modifiers, deed capture, persona settlement/reward/death, ledger/results payload; Forward+ visual probes for prompts/feed/revive/relief HUD |

**Exit criteria:** normal local solo flow both missions/sides uses new rules
with truthful debrief/deeds/ledger; solo completes within ~10–15 min by any
pattern using generic fallbacks/field stores; no class/XP/Support-only paths;
trench probes/tests green; `dev.py verify/test/coverage/godot-test` green;
INVARIANTS updated to match live behavior; docs truth updated. **Deliberately
not here:** ENet WW1 co-op replication/protocol v4 (Phase 4); legacy LAN still
falls back to legacy mission scene.

---

## 7. Phase 4 — ENet Co-op Protocol v4, Validation, Settlement, Smokes & Reconnect

**Goal:** Replace legacy LAN mission path for WW1 with host-authoritative
Section Work co-op over ENet using session protocol v4 (separate from save
v4).

Owner candidate: **Network/co-op stream** (depends on Phase 3).

| Workstream | Scope |
|---|---|
| P4-A Protocol v4 & lobby | Bump session protocol v3→v4 in pure-Python `net/transport.py` + GDScript `net/session_net.gd`; lobby/start payload carries contract descriptor/era/mission/side/player_count/scaling bracket; per-peer registration snapshot recipe/traits/mods/wounded/look/origin display; host validates against shared/era catalogs and re-resolves kit/capabilities; reject spoof/unknown/cross-era/wrong-side/tier/over-cap; no client-claimed outcomes |
| P4-B Authoritative section state | Snapshot additions (`section_state`: player count/bracket, phase/clock, crew-task progress/worker, lane/breach, field-store contents, call-fire, downed/bleed/revive peer/progress, relief gate/abandon, credits compact); reliable host events (work_completed, wire gap, dugout, report, call fire, lane breach/wave summary, downed/revive/died/left_behind, ping, focus, field store, relief/withdraw, credit feed); client request RPCs validated (range/phase/alive/capability/cooldown); ping/focus relay/rules |
| P4-C Per-peer outcomes & settlement | Host computes per-peer outcome + deeds + credits/citations + optional/relief; reliable idempotent Result payload; each client's local company settles its own merc/ledger/deeds/hall/draft exactly once; reconnect reservation snapshot restore (cancel mid-work), late join rejected, disconnect frozen/brought in at relief, host disconnect ends; keep solo flow unchanged |
| P4-D HUD/UI co-op | Teammate glyph/soft-role rows, downed/bleed/revive prompt/channel ring, relief/abandon prompt, ping wheel/context task slot, host focus marker, Section Coverage board from lobby snapshots, co-op debrief per-person cards; text-density/accessibility tests |
| P4-E smokes/tests | Unit/loopback snapshot round-trip + spoof rejection + reconnect/work-cancel tests; extend `net_smoke_driver.gd` for protocol v4 WW1 trench mission; headless ENet lobby + mission smokes at 1/2/4/7 players both missions/sides; manual 2-PC LAN QA checklist; ensure legacy LAN fallback only until smokes replace it |

**Exit criteria:** host-authoritative WW1 Section Work co-op playable on LAN
with protocol v4 validation/settlement/reconnect; all smokes/tests green at
required counts; no client-trusted outcomes/capabilities; each player's local
save settles own company only; manual 2-PC QA recorded (not claimed complete
until performed). Only now may WW1 replace legacy LAN path; legacy cleanup
moves to Phase 5.

---

## 8. Phase 5 — Tuning, QA, Playtest & Next Eras

**Goal:** Tune data, validate feel/accessibility/audio, harden docs/release
truth and prepare future eras without bypassing gates.

Owner candidate: **QA/tuning + integrator + future-era/art streams**.

| Workstream | Scope |
|---|---|
| P5-A balance/tuning | Playtest-driven data-only tuning: tier costs £40/£80/£140, free notice fairness ("would you sign a Volunteer with £80?"), trait/mod percentages + clamp, kit tier bounds/odds 60/32/8 vs 20/50/30, fee/optional/treatment/gratuity, pension caps/eligibility thresholds, deed threshold (3 extractions/3 deeds/1 notable), crew-task seconds, 1–7 bracket table, hard modifiers, field-store contents; record findings/decisions; no gear shop/XP creep |
| P5-B playtest/QA | Manual interactive 1/4/7-player playtests both missions/sides, solo/duo/all-`line`/no-reviver/stretcher/abandon-downed/leech/reconnect/late-join checks; Forward+ 1080p/1600x900/1280x720 visual/readability/accessibility (keyboard/focus/high contrast/reduced motion/subtitles) review; manual listening QA; performance/perf-budget checks; save v4 reset/backup/diagnostics flow; install/update/release truth checks |
| P5-C legacy cleanup & tokenization | Delete `legacy_ww2_*`/`mission.tscn` once WW1 co-op replaces LAN and legacy tests are retired; finish shared UI palette/backdrop/map/StoryCopy/identity/audio tokenization + static guard against hardcoded era ids; move flat WW1 data/assets to `eras/ww1`; update `MULTI_ERA_ARCHITECTURE.md`/drop-in guide with kit-manifest/company-v4 checklist |
| P5-D next eras (design/pipeline only) | Non-WW1 era profiling (medieval/pike-shot/modern) as **design/synthetic fixtures only** until real packs: new era profile, kit manifest (supported patterns subset, black_powder policy, 8–9 crew tasks, era rules module), identity/look/visual identity, runtime scenes, CC0/PD authored assets + audio + provenance, gates; do not register fake production eras or tinted placeholder assets. Hall/era bucketing already supports multi-era; add era selector UX when second real era starts |
| P5-E docs/release | Update CURRENT_STATE/CHANGE_MAP/STATE_OWNERSHIP/design docs/`README.md`/site release notes truthfully; version bump when appropriate; CI `ci-required`; final sign-off pass |

**Exit criteria:** playtest feel/tuning accepted with recorded evidence;
manual QA/accessibility/listening/2-PC LAN/release checks recorded honestly;
cleanup/tokenization guard green; no false claims; optional second-era design
ready for a future implementation decision (not started without explicit
funding/art plan). Gates 1–5 status explicitly recorded per
`ww1_standards.json`; do not conflate redesign acceptance with gate sign-off.

---

## 9. Ownership Candidates & Parallel Streams (Summary)

| Stream | Primary ownership | Phases | Parallelizable with |
|---|---|---|---|
| Gameplay/player fixes | Trench player/camera/stamina/collision | 0 | 0 animation; later Phase 3 |
| Animation/runtime fixes | Ladder/reload clips + hooks | 0 | 0 movement |
| Rules/company | `core/mercenary.py`, `company.py`, `recruitment.py`, `deeds.py`, save v4, catalogs traits/deeds/company_rules, identity update, GDScript company/deeds/save parity | 1A, 5 | 1B, Phase 0 |
| Kit/Section Work rules | `core/kit_patterns.py`, `section_work.py`, `kit_patterns.json`, `kit_ww1.json`, mission/sector scaling/crew-task/field-store schema, validators, GDScript kit/section parity | 1B, 5 | 1A, Phase 0 |
| UI shell/UX | visible 3-tab hub/DEPLOY/MERCENARIES/Hall/results/lobby copy, high-res showrooms/progressive disclosure/probes/tests | 2, 5 | Phase 0 shift fixed; after Phase 1 schema |
| Runtime/gameplay integration | `trench_mission`/`mission_flow` resolved kit/revive/relief/crew tasks/deeds/scaling | 3, 5 | Phase 1/2 prep; after Phase 0 + Phase 1/2 APIs |
| Network/co-op | protocol v4, snapshots/RPCs, per-peer settlement, reconnect, ENet smokes | 4, 5 | after Phase 3 |
| QA/tuning/docs/art | playtests, manual QA, truth docs, release, future era art/design | 5 | late phases |

Git/merge discipline: branch per phase/stream from the updated main; avoid
parallel edits to `hub.gd`, `trench_mission.gd`, `trench_player.gd`,
`game_state.gd`, `save_service.gd`, `session_net.gd`; keep Python core and
GDScript mirrors in the same PR (parity fixtures); keep docs/current state
truthful in each PR; sign off commits; no push/merge from design branch.

---

## 10. Explicitly Deferred (Do Not Scope-Creep Into Early Phases)

- Non-WW1 **production** eras/assets/runtime/audio (medieval/pike-shot/modern
  remain design examples + synthetic test fixture until real art/audio/runtime
  plan and gates); mounted/cavalry pattern; scoped SMLE/G98 asset.
- Wandering home-base Hall NPCs, bespoke idle/ambient animations, per-era
  Hall diorama props, 3D keepsake meshes, unique face/dialogue/VO art, separate
  playable home scene; Legend "Last Hurrah" call-back; heirlooms.
- Extra traits/mods/deeds/patterns beyond signed catalogs; company standing
  tiers; mixed-era drafts; optional QoL currency sinks; carry/escort task;
  night raid; AI section mates; matchmaking/public queues/vote-kick; also
  V1-era extras (training range, runtime flags, full settings depth, etc.).
- Final balance numbers (tuning is playtest data-only); legacy WW2 cleanup
  until WW1 co-op replaces LAN; full multi-era UI tokenization until Phase 5;
  save schema migration (none for v4).
- Paid services/cloud/telemetry/real-money monetization/new runtime deps;
  any asset without CC0/PD provenance (CC-BY needs written approval).
