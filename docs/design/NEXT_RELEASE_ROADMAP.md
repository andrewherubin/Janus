# Janus Next Release Roadmap - 2026 Q1

**Status:** Living document - Updated 2026-12-31
**Target:** Playtest.20+ (V1 Release Candidate)
**Task ID:** 21338aad-ab01-400d-9db6-a644673f596c

## Executive Summary

Janus is transitioning from an early technical slice to a **substantive WW1 playtest release** with the following pillars:

1. **Complete WW1 trench combat loop** - Solo and co-op playable end-to-end
2. **Atmospheric visual identity** - Full-bleed world-plate backdrops, high-res 3D showrooms, cohesive WW1 theming
3. **Meaningful player agency** - Mercenary personhood, kit patterns, Section Work co-op, consequential permadeath
4. **Zero-friction distribution** - One-click installer, hidden auto-updater, local saves, no accounts/telemetry

---

## Current State Audit (Truthful as of 2026-12-31)

### ✅ Implemented & Merged (Main `8582e6e` + pending branches)

| Area | Status | Evidence |
|------|--------|----------|
| **Pure-Python deterministic core** | Complete | `game/src/core/` stdlib-only, pytest + 97%+ branch coverage |
| **WW1 content catalogs** | Complete | 10 weapons, 8 enemy archetypes, shared Ancre/Juniper map, 2 side-selectable orders, company traits/deeds/rules, kit patterns/WW1 manifest |
| **Save schema v4** | Complete | `janus-company-v1` schema 4, hard reset below v4 (no migration), atomic saves/backup/recovery |
| **3-tab atmospheric UI** | Phase 2 merged + v4 feedback pass pending | Visible DEPLOY/MERCENARIES/LAN, real 3D showrooms (LOD0 GLBs, MSAA 4x, static SubViewports), progressive disclosure, world-plate backdrops with deferred-attach fix |
| **WW1 trench mission runtime** | Complete (solo flow) | `trench_mission.tscn/.gd` wired through normal local flow (Deploy→Loading→mission_flow→runtime→Results→settlement), both missions/sides |
| **Compiled 256m Juniper Trench pocket** | Complete | Deterministic rebuild, 206k tris, 7 stations, Forward+ benches within budgets |
| **Multi-era architecture foundations** | Seeded | `era_profiles.json`, `EraRegistry`/`EraContext`, `MissionFlowRules`, synthetic `test_1918_front` fixture proving zero WW1 hardcodes |
| **Rifle combat animations** | Look-dev complete (not wired) | 20 clips (SMLE/G98), `AnimationLibrary`, lab validation 531 checks, 8 LOD1 actors @ 32µs/frame |
| **Overhaul pass (trench combat/AI)** | Complete | Fire-bay lip lowering, Q/E lean, garrison AI, AI fairness rewrite, NPC locomotion smoothing |

### ⚠️ Partial / Pending Integration

| Area | Gap | Phase |
|------|-----|-------|
| **Trench runtime Section Work integration** | Resolved kits, capability revive, team relief, crew tasks, 1-7 scaling, field stores | Phase 3 |
| **WW1 ENet co-op protocol v4** | Authoritative Section Work state, per-peer settlement, reconnect, net-smokes | Phase 4 |
| **Manual QA gates** | Interactive/listening/visual/accessibility/2-PC LAN/reference-GPU QA | Phase 5 |
| **Legacy cleanup** | Delete `legacy_ww2_*`, `mission.tscn`, full multi-era UI tokenization | Phase 5 |
| **External Gate review** | Gates 1-5 sign-off (Look-dev, Rifle Feel, Slice, Release) | All phases |

### ❌ Not Implemented (Backlog)

| Area | Priority | Notes |
|------|----------|-------|
| **NavMesh/enemy pathfinding** | High | AI still uses steering/cover probes, no route planning |
| **Equipment/loadout effects** | High | No gear shop, no equipment persistence beyond personal kit recipe |
| **Authored rifle animation clips in runtime** | Medium | Lab-proven but not wired to trench mission |
| **MG emplacement/separate sergeant archetype** | Medium | Intel/landmark copy exists, no implementation |
| **Full settings depth** | Medium | Resolution/quality presets pending, UI scale implemented |
| **Separate 3D training range** | Low | Explicitly deferred |
| **Non-WW1 production eras** | N/A | Design-only until funded art/runtime |

---

## High-Impact Release Candidates

### Release Theme: "The Somme - September 1916"

Position the next release as a **playable WW1 trench warfare experience** with the following differentiators:

#### 1. Atmospheric Immersion (Visual Polish)
- **Full-bleed mission-world backdrops** on every screen (Boot/Deploy/Roster/Results/LAN)
- **High-resolution 3D mercenary showrooms** - Your soldiers, not generic portraits
- **Cohesive WW1 aesthetic** - Aged paper, ink stamps, brass/sand/khaki palette, trench maps

#### 2. Meaningful Mercenaries (Personhood)
- **Named individuals** with origin stories, traits (9 positive/7 flawed), and personal kit recipes
- **Consequential permadeath** - Dead mercenaries go to Roll of Honour with scars/deeds recorded
- **Hall of Fame/Legacy** - Retired legends earn pensions, fallen are memorialized

#### 3. Tactical Co-op (Section Work)
- **No classes, only capabilities** - What you brought determines what you can do
- **Crew tasks with specialist/generic fallbacks** - Wire cutting, dugout bombing, calling artillery
- **Team relief mechanics** - Abandon a downed teammate after 3s or they die permanently

#### 4. Fair Combat (AI Rewrites)
- **Telegraphed enemy behavior** - Discovery delay, aim settle, first-shot miss penalty
- **Opposing trench garrison** - 10 enemy defenders + 4 ridge outpost riflemen who react to exposure
- **Horizontal lean (Q/E)** - Peek around corners without re-adding vertical peek

#### 5. Zero-Friction Distribution
- **One-click installer** (`site/Janus-Setup.exe`) with checksum verification
- **Hidden auto-updater** - No console windows, rollback on failure, relaunch automatically
- **Local-only saves** - No accounts, no cloud, no telemetry

---

## Implementation Plan (Parallel Streams)

### Stream A: Runtime Integration (Phase 3)
**Owner:** Runtime/gameplay agent
**Files:** `game/src/ui/trench_mission.gd`, `trench_player.gd`, `game/src/rules/ww1_trench_mission_rules.gd`, `game/src/core/section_work.py`, `kit_patterns.py`

**Deliverables:**
- [ ] Resolved kit items/capabilities applied to trench runtime (primary weapon/attachments/FX/audio)
- [ ] Capability-gated revive (4s/3s channel, 25 HP cost, +50 heal, 30s bleed, no self-revive)
- [ ] Team relief + explicit 3s abandon-downed permadeath gate
- [ ] 8 crew tasks bound to trench props (wire cut, dugout charge, report/call fire, overwatch, revive, resupply, assault clear, recon)
- [ ] 1-7 player scaling (counts/lanes/frontage/sites only, never HP/accuracy)
- [ ] Field stores (contract-only, not persisted)
- [ ] Section Work credit tracking + notable feed lines
- [ ] Deed event hooks emitted in normalized `MissionResult`

**Tests:**
- Python + GDScript parity fixtures for crew-task timing/scaling/revive/relief/credits
- Trench headless smoke/gameplay/soak probes (both missions/sides, different patterns)
- Forward+ visual probes for prompts/feed/revive/relief HUD

### Stream B: ENet Co-op Protocol v4 (Phase 4)
**Owner:** Network/co-op agent
**Files:** `game/src/net/transport.py`, `session_net.gd`, `trench_mission.gd` (host hooks)

**Deliverables:**
- [ ] Protocol bump v3→v4 (separate from save v4)
- [ ] Lobby/start payload with contract descriptor, era, mission, side, player_count, scaling bracket
- [ ] Per-peer registration snapshot (recipe/traits/mods/wounded/look/origin display)
- [ ] Host validation (reject spoof/unknown/cross-era/wrong-side/tier/over-cap)
- [ ] Snapshot additions (`section_state`: player count/bracket, phase/clock, crew-task progress, lane/breach, field-store contents, downed/bleed/revive peer/progress, relief gate/abandon, credits)
- [ ] Reliable host events (work_completed, wire gap, dugout, report, call fire, lane breach/wave, downed/revive/died/left_behind, ping, focus, field store, relief/withdraw, credit feed)
- [ ] Client request RPCs validated (range/phase/alive/capability/cooldown)
- [ ] Per-peer outcome + deeds + credits/citations + optional/relief
- [ ] Host-authoritative idempotent Result payload
- [ ] Each client's local company settles its own merc/ledger/deeds/hall/draft exactly once
- [ ] Reconnect reservation snapshot restore (cancel mid-work), late join rejected, disconnect frozen/brought in at relief

**Tests:**
- Unit/loopback snapshot round-trip + spoof rejection + reconnect/work-cancel tests
- Extended `net_smoke_driver.gd` for protocol v4 WW1 trench mission
- Headless ENet lobby + mission smokes at 1/2/4/7 players (both missions/sides)

### Stream C: Visual/Audio Polish (Phase 5-QA)
**Owner:** Visual/audio agent
**Files:** `game/src/ui/mercenary_showroom.gd`, `trench_mission.gd`, `game/src/rules/audio_rules.gd`, `game/assets/ww1/animations/`

**Deliverables:**
- [ ] Wire authored rifle combat clips into trench runtime/AI (20 clips, 1.20 MiB library)
- [ ] Menu/Results CC0 UI foley routing (replace synthetic placeholders)
- [ ] Player controller settings application (sensitivity, invert-Y, FOV, reduced motion)
- [ ] Graphics quality presets boot-time apply
- [ ] Manual visual inspection at 1920x1080/1600x900/1280x720
- [ ] Manual listening QA checklist execution
- [ ] Manual interactive 1/4/7-player playtests (both missions/sides)

### Stream D: Legacy Cleanup & Documentation (Phase 5-Cleanup)
**Owner:** Cleanup/docs agent
**Files:** `game/data/legacy_ww2_*.json`, `game/src/ui/mission.gd`, `docs/context/*.md`, `site/`

**Deliverables:**
- [ ] Delete `legacy_ww2_*` catalogs once WW1 co-op replaces LAN
- [ ] Delete legacy `mission.tscn` once protocol v4 smokes pass
- [ ] Complete shared UI palette/backdrop/map/StoryCopy/identity/audio tokenization
- [ ] Move flat WW1 data/assets to `game/data/eras/ww1` + `game/assets/eras/ww1`
- [ ] Static guard against new hardcoded era ids in shared components
- [ ] Update `CURRENT_STATE.md`, `CHANGE_MAP.md`, `STATE_OWNERSHIP.md`, `README.md`, `site/index.html`
- [ ] `docs/KNOWN_ISSUES.md` + `docs/RELEASE_NOTES.md` truthful for playtest release

---

## Verification Gates

| Gate | Criteria | Owner |
|------|----------|-------|
| **Gate 0 (Decisions)** | ADR/design docs signed off | Already complete |
| **Gate 1 (Look-dev)** | Visual sign-off on pocket world, trench mission, UI backdrops/showrooms | Pending external review |
| **Gate 2 (Hero Benchmarks)** | Rifle feel/animation lab CPU/memory benchmarks | Pending (lab exists, wiring pending) |
| **Gate 3 (Rifle Feel)** | Authored clips wired, telegraphed enemy fire, player weapon manipulation | Pending Phase 3 |
| **Gate 4 (Slice Lock)** | Solo + co-op WW1 trench playable end-to-end, all automated tests green | Pending Phase 3/4 |
| **Gate 5 (Release Readiness)** | Manual QA (interactive/listening/2-PC LAN/reference-GPU), truthful docs, CI green | Pending Phase 5 |

---

## Risk Assessment

| Risk | Mitigation |
|------|------------|
| **Phase 3 runtime integration complexity** | Parallel stream with clear file ownership; Phase 1B pure rules already tested |
| **ENet protocol v4 breaking changes** | Keep legacy fallback until smokes pass; protocol version handshake |
| **Manual QA bottlenecks** | Start early with playtest_check.py checklist; record findings honestly |
| **Scope creep (non-WW1 eras)** | Enforce ADR-0003/0006; synthetic fixtures only until funded art |
| **Performance regressions** | Structural cap tests, Forward+ benches in CI/local probes |

---

## Definition of Done (Next Release)

- [ ] **Code**: All Phase 3/4/5 deliverables implemented (no stubs/docs-only)
- [ ] **Tests**: Python + GDScript parity, branch coverage >=95% over `game/src`, ENet smokes at 1/2/4/7 players
- [ ] **QA**: Manual interactive/listening/visual/accessibility/2-PC LAN checklist executed and recorded
- [ ] **Docs**: `CURRENT_STATE.md`, `CHANGE_MAP.md`, `README.md`, `site/index.html` truthful; no stale "not implemented" claims
- [ ] **CI**: `ci-required` green (static, coverage, multiplayer, godot, windows-scripts)
- [ ] **Release**: Versioned artifacts (`Janus-<version>.zip`, manifest, `SHA256SUMS.txt`), `site/Janus-Setup.exe` rebuilt, `docs/RELEASE_NOTES.md` updated

---

## PR Requirements

When opening the final release PR:
- Base: `main` (default branch)
- Head: `task/21338aad-I-want-to-target-another-release-on-this-game.-W`
- Body must include:
  - Task ID: `21338aad-ab01-400d-9db6-a644673f596c`
  - Summary of changes (streams A-D)
  - Files changed (grouped by stream)
  - Tests run (verify, coverage, godot-test, net-smoke, harness)
  - Manual QA checklist status
  - Known issues (honest gaps)

---

*This roadmap supersedes older V1 planning for the WW1 pivot while `docs/V1_BACKLOG.md` and `docs/V1_AUDIT.md` remain historical references.*
