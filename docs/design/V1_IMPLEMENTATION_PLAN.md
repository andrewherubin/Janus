# V1 Implementation Plan (Detailed)

**Status:** Historical planning document (kept for design context; current V1 gap audit and prioritized backlog live in `docs/V1_AUDIT.md` and `docs/V1_BACKLOG.md`)
**Last updated:** 2026-12-24
**Owner:** Repo contributors (follow `AGENTS.md`)

## 1. Purpose

This document defines the remaining work to reach a playable **Janus V1**. It is grounded in the current repository state and existing docs. It is intentionally detailed and execution-oriented.

This is **not** a claim that V1 is implemented. Items below are done only when code exists, tests pass, and context docs are updated in the same PR.

## 2. Source of Truth / Scope Inputs

- In-repo truth for implemented vs planned: `docs/context/CURRENT_STATE.md` (must be kept accurate).
- Project rules/constraints: `docs/context/INVARIANTS.md`, `AGENTS.md`, `docs/ARCHITECTURE.md`.
- Existing design docs: `docs/design/*.md`.
- `PLAN.md` references external inputs (`game_overview.md`, `v1_requirements.md`) that are **not checked into this repo**. If those differ from this plan, record the decision in a design doc/ADR and update this plan.

## 3. Current Baseline (What Exists Now)

### 3.1 Implemented and tested (Python core/tooling)
- Deterministic pure-Python rules in `game/src/core/`: roster/recruitment/caps, combat/damage/armor/downed/bleed-out/revive, contracts/deployment, missions/objectives/extraction/end states, progression/XP/specializations.
- Content loading + inline validation in `game/src/content/loaders.py` for `game/data/{eras,weapons,enemies}.json`.
- Local platform services in `game/src/platform_services/`: atomic save/backups/recovery/journal and JSONL logging.
- In-process host-authoritative session state machine in `game/src/net/transport.py` (no sockets/real ENet).
- Python app screen-flow state machine in `game/src/app/main.py`.
- Tests/tooling/CI baseline: pytest unit+integration, deterministic multiplayer harness (5 scenarios), guardrails, content validator, coverage gate (>=95% branch over `game/src`).

### 3.2 Implemented Godot bootstrap slice (present, but not a full V1)
- Godot project config: `project.godot` (main scene `res://game/src/ui/boot.tscn`, autoload `GameState`).
- Menu/screen scenes + scripts: `game/src/ui/{boot,hub,armory,mission,results}.tscn|.gd`.
- Runtime state autoload: `game/src/app/game_state.gd`.
- GDScript rules/data classes (parallel to Python core concepts): `game/src/rules/{roster_rules,combat_rules,contract_rules,mission_rules,progression_rules,mercenary_data,contract_data,objective_data,weapon_data}.gd`.
- GDScript test framework/tests (root `tests/`): `tests/framework/*`, `tests/run_tests.gd`, `tests/unit/*_test.gd`.
- The current "mission" is a menu/button-driven objective resolution loop (not FPS gameplay).

### 3.3 Known doc drift to fix (must be corrected as work lands)
- `docs/context/CURRENT_STATE.md`, `README.md`, and parts of architecture/design docs still state "no Godot project/scenes/UI" even though a bootstrap exists. Any PR that touches these areas must update docs to match reality.

## 4. V1 Goal (Definition of Target)

V1 is a **playable local-first vertical slice** of Janus that can be launched in Godot and played end-to-end with no fake systems, no paid services, and no cloud dependencies.

### V1 minimum player-facing outcome
- Player can launch the game, start a run/profile locally, manage a small roster, select/accept a contract, equip/load out, deploy into a mission, complete/fail objectives, extract/abort/die, see results, and return to hub with local save persistence.
- Permadeath, no regen, friendly fire disabled, host-authoritative rules, local-only saves, and $0 recurring cost are preserved.
- Co-op is either (A) included with real host/join networking for the slice, or (B) explicitly deferred by a documented ADR if V1 is single-player/local-only first. (Current repo invariants include host-authoritative multiplayer rules; do not silently drop them.)

### V1 non-negotiables
- No stubs/placeholders in production code.
- No telemetry, accounts, paid APIs, or cloud saves.
- Deterministic rules remain testable.
- CI/verification remains green (`ci-required`).

## 5. Workstreams (Detailed)

Each workstream lists deliverables, implementation tasks, acceptance criteria, and required tests/docs. Work can be split into multiple PRs, but each PR must be a complete, verifiable slice.

### WS-A. Doc/State Sync and V1 Scope Lock

**Why:** Current docs are partly stale relative to the Godot bootstrap already on main.

**Tasks**
- Update `docs/context/CURRENT_STATE.md` to accurately list the Godot bootstrap slice (project.godot, UI scenes/scripts, GameState autoload, GDScript rules/tests) as implemented/partial, and keep not-implemented items accurate (FPS, real ENet, AI/world, etc.).
- Update `README.md` status/layout to match actual repo contents.
- Update `docs/ARCHITECTURE.md` to document the GDScript runtime/rules layer (`game/src/rules/`, `game/src/ui/`, root `tests/` Godot test framework) and its boundary/duplication relationship with Python core.
- Update `docs/context/CHANGE_MAP.md` for any newly tracked implemented areas.
- Add an ADR (in `docs/design/ADRs/`) for the **rules-source-of-truth strategy**:
  - Option 1: Python core remains canonical; GDScript is a port kept in parity with parity tests.
  - Option 2: GDScript becomes canonical for runtime and Python is retired/repurposed.
  - Option 3: Shared data-driven rule specs with dual implementations.
  - The ADR must specify parity mechanism, test strategy, and drift prevention.

**Acceptance criteria**
- No doc claims "no Godot project/scenes/UI exist" if they exist.
- All implemented claims have evidence paths.
- V1 scope decision (single-player first vs co-op included) is explicitly documented.

**Tests/verification**
- `python tools/dev.py verify`
- `python tools/dev.py test`

### WS-B. Godot Runtime Foundation (Playable App Shell)

**Deliverables**
- Reliable boot -> hub -> armory -> mission -> results loop in Godot using real state.

**Tasks**
- Harden `GameState` as the runtime composition root (or introduce a clear equivalent): profile load/save, roster state, contract selection, mission result, error handling.
- Replace placeholder/default-only flows with real data-driven flow (new profile creation, load existing profile, continue run).
- Define screen responsibilities and navigation contracts (use existing `AppFlow` semantics as reference; do not duplicate conflicting state machines without reason).
- Add scene-transition/error logging via a consistent Godot logging approach (and decide how it relates to Python `platform_services.logging`).
- Add a minimal settings/bootstrap config path (window/input defaults already exist; add runtime flags later).

**Acceptance criteria**
- Fresh start and existing-save start both work.
- No dead-end scene transitions.
- UI state survives screen changes within a session.

**Tests**
- GDScript tests for scene loading/flow (extend `tests/unit/bootstrap_smoke_test.gd`).
- Python-side state/rule tests remain green.

### WS-C. Profile/Save Integration (Godot <-> Local Persistence)

**Deliverables**
- Real local persistence for the Godot playable loop.

**Tasks**
- Decide integration approach:
  - A: Godot-native save implementation that matches Python save schema/semantics.
  - B: Python bridge/wrapper used by tooling only (not runtime) plus Godot-native runtime save.
  - C: Shared JSON schema/contract with parity tests (recommended for dual-runtime period).
- Implement profile persistence for: roster (including merc identity/stats/state), progression, active/last contract state as needed, settings (minimal), and last result/journal metadata.
- Implement atomic write + backup/recovery behavior equivalent to `game/src/platform_services/save.py` semantics (or explicitly document/ADR any intentional difference).
- Define save location for Godot runtime (local-only; compatible with `$0 recurring cost` and no cloud). Document path and override mechanism.
- Handle corrupted/missing/old-schema saves with safe user-facing recovery.

**Acceptance criteria**
- Profile persists across game restarts.
- Corrupt save does not crash silently; recovery or clear error path exists.
- No cloud/network calls.

**Tests**
- GDScript tests for save/load/recovery (new).
- Python save tests remain green; add parity fixtures if dual implementation exists.

### WS-D. Roster, Recruitment, and Armory (Playable Management Loop)

**Deliverables**
- Real roster management and loadout/equipment flow in UI.

**Tasks**
- Hub: show roster, merc status (alive/dead/downed/extracted as applicable), class, level, XP, equipment summary.
- Recruitment flow: enforce roster cap (3), class rules/capacity constraints, deterministic/seeded option where needed for tests.
- Armory screen: select merc, view allowed equipment, equip/unequip, validate class capacity/eligibility.
- Persist roster/loadout changes.
- Handle permadeath: dead merc removed from active roster per invariant; player can recruit replacement if slot available.
- Add clear UX for empty roster / all-dead recovery path (new profile/recruit flow) consistent with game rules.

**Acceptance criteria**
- Cannot exceed roster cap.
- Cannot equip invalid/capacity-violating loadout.
- Dead mercs do not silently return.

**Tests**
- GDScript UI/rules tests for roster cap, recruitment, equip validation, death/removal.
- Python core tests continue to cover rule invariants.

### WS-E. Contract/Deployment Loop (Playable Pre-Mission)

**Deliverables**
- Data-driven contract board and deployment gating.

**Tasks**
- Generate/show 2-3 contract options per offering (hidden difficulty/reward until reveal/selection per rules).
- Contract selection UI in armory/hub flow; persist selected contract.
- Deployment confirmation/lock-in flow (single-player local lock-in now; multiplayer lock-in uses session rules later).
- Show mission briefing/objective preview (as allowed by design) and risk/reward summary after reveal.
- Integrate with `ContractRules`/Python `contracts` semantics (offering, selection, lock-in, deployment start, abort, finalize rewards).

**Acceptance criteria**
- Offering always has 2-3 options.
- Hidden fields not exposed before selection/reveal rule.
- Deployment cannot start without valid selection and required lock-in state.

**Tests**
- GDScript tests for offering size/selection/deployment gating.
- Python contract tests remain green.

### WS-F. Mission Gameplay (FPS Vertical Slice)

**Deliverables**
- A real playable mission scene (not button-only objective resolution).

**Tasks (minimum V1 slice)**
- Create mission world/arena scene(s) with spawn, objective locations, extraction zone.
- Add first-person player controller (move/look/jump/crouch as scoped), weapon fire/reload, hit detection, damage application.
- Implement objective interactions/triggers in-world (replace button-only completion).
- Implement extraction trigger/condition and mission timer/abort flow as scoped.
- Integrate combat rules: damage ranges, armor reduction, friendly fire off, downed/bleed-out/revive constraints, no health regen.
- Implement mission result calculation (completed/partial/failed/aborted/all_dead as applicable) and return to results screen.
- Add minimal HUD: health/state, ammo/weapon, objective list/status, extraction prompt/state.

**Acceptance criteria**
- Player can complete a mission by playing (not by debug-only buttons).
- Mission failure/death/abort paths work.
- Core combat invariants observable in gameplay.

**Tests**
- GDScript unit/integration tests for mission state transitions and rule wiring.
- Manual smoke checklist documented (Godot run, complete mission, die, abort, extract).

### WS-G. Enemies, AI, and Encounter Content

**Deliverables**
- Basic enemy opposition for the mission slice.

**Tasks**
- Add enemy scene(s)/spawn system based on `game/data/enemies.json` (or documented extension).
- Implement minimal AI behavior: idle/patrol (optional), detect, chase/engage, attack, death.
- Wire enemy attacks into player damage/merc state rules.
- Implement encounter placement/spawn waves for the V1 mission(s).
- Add friendly-fire protections in runtime logic (must remain impossible).

**Acceptance criteria**
- Enemies can threaten/fail the mission.
- Enemy stats come from validated content (no hardcoded silent drift).
- No friendly-fire damage.

**Tests**
- GDScript tests for enemy spawn/config mapping and damage/friendly-fire invariants.
- Content validation passes.

### WS-H. Results, Rewards, Progression, and Journal

**Deliverables**
- End-of-mission consequences and persistence.

**Tasks**
- Results screen shows outcome, survivors/deaths, XP/rewards, and next actions.
- Apply XP and level-up/specialization outcomes to surviving mercs only (per rules).
- Apply contract reward multiplier/outcome rules on success/partial/failure as defined.
- Persist mission/deployment journal entry locally (schema/versioned).
- Ensure aborted/unresolved contracts grant no rewards.

**Acceptance criteria**
- Results match mission outcome.
- Dead merc progression/equipment is not retained.
- Journal/save updates are atomic and reloadable.

**Tests**
- Python + GDScript coverage for reward/XP/permadeath outcomes.
- Save/journal reload test.

### WS-I. Multiplayer V1 (Real Networking) OR Explicit Deferral ADR

**Deliverables**
- Real host/join co-op for the V1 slice, if included; otherwise a formal deferral decision.

**Tasks (if included)**
- Implement real ENet transport/session layer in Godot/runtime (separate from Python in-process model).
- Define message protocol (versioned): handshake, lobby state, lock-in, mission start, player input/state/events, disconnect/reconnect/host-loss.
- Host-authoritative simulation/validation for mission-critical state (roster lock-in, mission start, objective completion, extraction, death).
- Lobby/party UI: host, join, ready/lock-in, player list, errors.
- Implement edge cases from invariants: host disconnect ends session, non-host disconnect freeze/removal behavior, late join rejected after mission start.
- Create multi-process/network harness (or scripted automation) for real transport scenarios.

**Tasks (if deferred)**
- Write ADR documenting deferral, scope impact, and invariants impact; update CURRENT_STATE/README to avoid implying multiplayer V1 is present.

**Acceptance criteria**
- No "fake multiplayer" claim.
- Real two-process/session smoke passes for connect/lock-in/start/disconnect cases.

**Tests**
- Automated net/session tests where feasible.
- Manual LAN/localhost smoke checklist in docs.

### WS-J. Content, Schemas, and Data Expansion

**Deliverables**
- Enough validated content to support the V1 mission slice.

**Tasks**
- Expand `game/data/` beyond minimal samples as needed (weapons/enemies/contracts/objectives/maps/encounters metadata).
- Add cross-reference validation (IDs referenced by other content exist).
- Add JSON Schema files under `game/schemas/` only if wired into validation/tooling (do not add unused schema files as "done").
- Add content versioning/migration notes and compatibility checks.
- Ensure GDScript runtime and Python loaders agree on content shape.

**Acceptance criteria**
- `python tools/validate_content.py` passes.
- Runtime fails with actionable errors on invalid content.
- No orphan/missing ID references.

**Tests**
- Content loader/validator tests (Python).
- GDScript content parsing tests (if runtime parses JSON directly).

### WS-K. Tooling, CI, Packaging, and QA

**Deliverables**
- Reproducible local/CI checks for both Python core and Godot runtime.

**Tasks**
- Add documented Godot test command(s) to `docs/context/COMMANDS.md` once verified locally.
- Extend CI only when Godot commands are stable and reproducible on CI runner (no flaky downloads).
- Add GDScript format/lint checks (`gdformat`, `gdlint`) to verified commands/CI when the codebase is ready.
- Add smoke test script for "launch game, start mission, exit cleanly" (headless where possible).
- Package/release checklist for V1 (Windows first, based on existing install/update scripts/site assets).
- Add manual QA checklist covering all invariant edge cases.

**Acceptance criteria**
- One-command local verification path documented.
- CI required check remains meaningful and green.
- Release/install instructions match actual artifacts.

**Tests/verification (required per PR)**
- `python tools/dev.py verify`
- `python tools/dev.py test`
- `python tools/dev.py coverage`
- `python game/tests/harness/test_multiplayer.py`
- Godot tests/commands added by the PR (when applicable)

## 6. Suggested Milestones / PR Sequence

This is a recommended order; adjust only with documented rationale.

1. **PR-A1: Doc/state sync + rules-source-of-truth ADR**
   - Fix CURRENT_STATE/README/ARCHITECTURE/CHANGE_MAP drift; add ADR.
2. **PR-B1: Save/profile integration for Godot loop**
   - Local save/load/recovery wired into GameState/UI.
3. **PR-C1: Roster/armory/contract loop completion (menu-playable)**
   - Real recruit/equip/select/deploy flow with persistence.
4. **PR-D1: Mission scene foundation (FPS controller + graybox arena)**
   - Movement/camera/shooting/hit detection in one map.
5. **PR-D2: Objectives/extraction/results wired to gameplay**
   - In-world objectives + extraction + real mission outcomes.
6. **PR-E1: Enemies/combat vertical slice**
   - Basic enemy AI + damage/downed/death + permadeath consequences.
7. **PR-F1: Content/schema hardening**
   - Data expansion + cross-validation + schemas (if wired).
8. **PR-G1: Godot test/CI hardening**
   - Stable Godot test/lint commands in CI.
9. **PR-H1: Real ENet multiplayer slice** (or deferral ADR)
   - Host/join/lock-in/start/disconnect with real transport.
10. **PR-I1: V1 polish/packaging/QA**
    - Install/run docs, smoke checks, release checklist.

## 7. Per-PR Definition of Done (Must Hold)

- Behaviour matches a design doc or explicit decision; no undocumented scope.
- Code is implemented (no stubs/placeholders/fake files).
- Tests added/updated for new behaviour and regressions.
- `python tools/dev.py verify` passes.
- `python tools/dev.py test` passes.
- `python tools/dev.py coverage` passes (>=95% branch over `game/src`).
- `python game/tests/harness/test_multiplayer.py` passes when net/session logic is touched (and still run before merge for safety).
- Context docs updated when reality changes (`CURRENT_STATE.md`, `CHANGE_MAP.md`, and others as needed).
- CI required check `ci-required` is green.

## 8. Major Risks / Decisions to Resolve Early

- **Dual rules implementations (Python + GDScript):** high drift risk. Resolve with ADR + parity tests.
- **CURRENT_STATE/README drift:** currently stale relative to bootstrap Godot files; fix early to avoid false planning.
- **Network scope:** real ENet multiplayer is materially larger than menu-loop work; decide if V1 requires it or defer by ADR.
- **Godot CI stability:** do not add Godot CI jobs until commands are deterministic and verified locally.
- **Content ownership/format:** keep JSON content local, validated, and versioned; no hidden runtime-only data.

## 9. Immediate Next Actions (Recommended)

1. Land WS-A doc sync + rules-source-of-truth ADR.
2. Implement WS-C save/profile integration for the existing Godot menu loop.
3. Replace mission button-only resolution with WS-F in-world objective/extraction gameplay slice.
4. Add WS-G minimal enemy encounter.
5. Decide/implement WS-I multiplayer scope with real transport tests.
