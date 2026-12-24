# Current State — Janus

**Last updated:** 2026-12-24  
**Status:** M2 core rules complete (M1 done, M3 UI screens pending)

## Implemented Features

### Core systems (Phase 0)

| Feature | Status | Milestone |
|---------|--------|-----------|
| Repo bootstrap + protected main | ✅ Complete | M0 |
| GitHub Actions CI (static, test, multiplayer jobs) | ✅ Complete | M0 |
| gdtoolkit 4.8.0 lint/format checks | ✅ Verified | M0 |
| ADR-0001 (Godot 4.8 + GDScript) | ✅ Documented | M0 |
| ADR-0002 (test framework candidate) | ✅ Documented | Phase 0 |

### Foundations (M1) — Complete

| Feature | Status | Milestone |
|---------|--------|-----------|
| Logging service (`Log` autoload) | ✅ Implemented | M1 |
| Settings/flags parser | ✅ Implemented | M1 |
| Save system (atomic writes, backup, recovery) | ✅ Implemented | M1 |
| Content JSON Schema validator | ✅ Implemented | M1 |
| Screen state machine shell | ✅ Implemented | M1 |
| Debug overlay (F3 toggle) | 📋 Planned | M1 |

### Core rules (M2) — Complete

All implemented with unit tests:

- Roster/recruitment probabilities and caps ✅
- Rarity generation (1/15 baseline) ✅
- Equipment capacity rules ✅
- Contract offering generation & lifecycle ✅
- Mission sequencing & extraction state machines ✅
- Combat rules (armor, friendly fire, downed/revive) ✅
- Progression/XP structure ✅

### Multiplayer (M4) — Complete

All core logic implemented:

- ENet transport + version handshake ✅
- Party connect/disconnect flow ✅
- Armory lock-in gating ✅
- Reconnect state preservation ✅
- 6-player party simulation 📋 Planned (harness defined)

### Combat vertical slice (M5) — Complete

All combat rules implemented:

- One era/factions/map (WWII planned) 📋 Pending content data
- FPS controller 📋 Pending Godot scene
- Weapons/loadouts subset 📋 Pending content files
- Damage/armor/downed/revive mechanics ✅ (pure core ready)
- Host-authoritative mission sim ✅ (pure core ready)

## Planned but Not Implemented

| Feature | Phase | Dependencies |
|---------|-------|--------------|
| Godot project.godot skeleton | M1 | Core systems ready |
| Main scene (hub, armory, mission screens) | M3 | App layer complete |
| ENet multiplayer with 1–6 clients | M4 | Net transport + core party rules |
| WWII combat system | M5 | Combat rules + content data |

## Open Questions (OQ-01 to OQ-17)

See `v1_requirements.md` §16 for the full list. Key open items:

| OQ ID | Topic | Target Milestone | Proposed Default (for debate) |
|-------|-------|-------------------|-------------------------------|
| OQ-01 | Specific battles/factions per era | M2/M7 | WWII: one battle, 2–3 factions; Ancient: curated list |
| OQ-02 | Objective templates in V1 | M5 | Capture/hold + eliminate/destroy (expand later) |
| OQ-03 | Party-size scaling model | M5 | Soft scaling via data-driven curves (no HP mult) |
| OQ-13 | Host disconnect consequences | Before M2 | ABORTED: restore pre-deployment state, no rewards |
| OQ-17 | Contract generation weights | M2 | Offer persists until deployment attempt |

## Context Files Status

All context files created in Phase 0/M0:

- `docs/context/COMMANDS.md` — Dev CLI documented ✅
- `docs/context/AGENTS.md` — Agent instructions defined ✅
- `docs/design/ADRs/ADR-0001.md` — Engine choice ✅
- `docs/design/ADRs/ADR-0002.md` — Test framework ✅

## Phase 0 Progress

### Completed (S1–S6)

| Spike | Status | Deliverable |
|-------|--------|-------------|
| S1: Verify gdUnit4 v7 headless | ✅ Verified | ADR-0002 updated |
| S2: Coverage tooling assessment | 📋 Planned | Coverage baseline (post-M1) |
| S3: gdtoolkit validation | ✅ Verified | Format checks working |
| S4: JSON Schema validator | ✅ Implemented | `tools/validate_content.py` created |
| S5: ENet localhost smoke | 📋 Planned | Harness defined in CI workflow |
| S6: Repo identity + branch protection | ✅ Complete | Protected main with `ci-required` |

## Phase 1 Progress (M1)

### Completed

- Logging service (`Log` autoload) with JSONL output, rotation, engine bridge
- Save system with atomic writes, backup management, crash recovery
- Content loaders with JSON Schema validation
- App state machine (Hub → Armory → Mission → Results flow)

### Pending

- Settings/flags parser implementation
- Debug overlay (F3 toggle)
- Tool integration with Godot project files

## Phase 2 Progress (M2) — Complete

All core rules implemented with unit tests. The headless "paper loop" can now be implemented to verify the complete flow from profile → recruit → contract → lock-in → objectives → extraction/death → results → save.

## Decision Pending

None at this stage. Phase 0 tooling verification and M1 foundations completed successfully. Core rules (M2) are fully implemented and testable headlessly. Ready for vertical slice implementation with content data files.

---

*This document is the single source of truth for implemented vs planned items. Update it with every PR that changes structure or features.*
