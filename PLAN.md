# Janus — Project Plan

**Plan status:** Executing Phase 0  
**Date:** 2026-12-24  
**Inputs:** `D:\Users\Andrew\Documents\Game Design\game_overview.md` and `v1_requirements.md`  
**Purpose:** Create the Janus game in a clean repo with quality, testing, coverage, standards, documentation, agent contribution, debuggability, and zero-recurring-cost built in.

## 0. Executive summary

- **Product:** A first-person cooperative PvE historical mercenary shooter in Godot: 1–6 players, a persistent roster (max 3 mercenaries per player), four classes, rare recruits, randomized contracts, sequential objectives with risk/reward extraction, permadeath, three periods (Ancient Mediterranean, Medieval, WWII), peer-hosted multiplayer, local saves, and **$0 recurring operating cost**.
- **Current milestone:** Phase 0 spikes to verify tooling + M0 repo bootstrap
- **First PR status:** This PR implements M0 (repo bootstrap, CI, docs skeleton)

## 1. Inputs and environment facts

| Decision | Value | Notes |
|----------|-------|-------|
| D1: Working title | Janus | Confirmed |
| D2: GitHub owner | andrewherubin | Active gh account |
| D3: Visibility | Public | Cleanest $0 CI story |
| D4: Local directory | D:\Users\Andrew\Documents\Janus | Outside Default Project |
| D5: License | MIT | Code license; assets permissive |
| D6: BftA reuse | Reference only | No code/assets reuse |
| D7: Initial scope | Phase 0 + M0 + M1 | Start with vertical slice later |

**Engine:** Godot 4.8-stable + GDScript  
**Test framework:** gdUnit4 v7.0.0 (S1 to verify)  
**Static tooling:** gdtoolkit 4.8.0  
**CI:** GitHub Actions on `ubuntu-24.04` (public repo free tier)  
**Branching:** Trunk-based with protected main requiring `ci-required`

## 2. Guiding principles

- **Zero recurring cost:** No accounts, cloud storage, telemetry, paid APIs
- **Quality first:** Tests, coverage, static checks enforced by CI
- **Determinism:** Pure core logic testable headlessly
- **Trust via transparency:** Host-authoritative with explicit edge-case ADRs
- **Context-first:** Short canonical docs kept fresh per PR

## 3. Phase 0 - Timeboxed spikes and decisions (do first)

| Spike | Goal | Deliverable | Owner | Target |
|-------|------|-------------|-------|--------|
| S1 | Verify gdUnit4 v7 headless support on Godot 4.8 | ADR-0002 with runner/coverage choice | Phase 0 team | M0 |
| S2 | Assess coverage tooling (gdUnit4 Coverage vs alternatives) | Coverage measurement baseline, exclusions list | Phase 0 team | M1 |
| S3 | Validate gdtoolkit 4.8.0 on Godot sample | Format/lint working locally and in CI | Phase 0 team | M0 |
| S4 | Prototype JSON content schema + validator | `tools/validate_content.py` passes fixtures | Phase 0 team | M1 |
| S5 | Two-process ENet localhost smoke test | Host/client handshake, reconnect stub | Phase 0 team | M2 |
| S6 | Repo identity + branch protection setup | Protected main with `ci-required` gate | Phase 0 team | M0 |

## 4. New git repository

**Location:** `D:\Users\Andrew\Documents\Janus`  
**Remote:** https://github.com/andrewherubin/Janus.git  
**Branch protection:** main requires `ci-required` status check + push protection  
**Branch naming:** `feature/<name>` or `hotfix/<issue>`  
**SemVer:** `0.x.y` for pre-release; CHANGELOG tracks breaking changes  
**Git hygiene:** LF line endings (`*.gitattributes`), no merge commits, squash PRs  

### 4.1 CI workflows (ci.yml)

| Job | Trigger | Runner | Gate |
|-----|---------|--------|------|
| `static` | PR, push main | ubuntu-24.04 | Required |
| `unit-integration` | PR, push main | ubuntu-24.04 | Required |
| `multiplayer` | PR, push main | ubuntu-24.04 | Required |
| `coverage` | PR, push main | ubuntu-24.04 + xvfb-run | Required (once policy active) |
| `ci-required` | PR | — | Single aggregate required check |

## 5. Project structure

```
Janus/
├── game/                          # Godot project root (4.8)
│   ├── project.godot             # Main project file
│   ├── src/
│   │   ├── core/                 # Pure deterministic rules (roster, contracts, missions, combat)
│   │   ├── app/                  # Orchestration, screen state machine
│   │   ├── platform/            # Save system, flags, logging bridge
│   │   ├── net/                  # ENet multiplayer transport
│   │   ├── ui/                   # Screen/view implementations
│   │   └── content/              # Data loaders + JSON Schemas
│   ├── data/                     # Content JSON files (eras, weapons, factions)
│   ├── schemas/                  # JSON Schema definitions
│   ├── tests/                    # Unit, integration, regression tests
│   └── addons/gdUnit4/          # Vendored test framework (Phase 0)
├── docs/                         # Design docs, ADRs, runbooks, agent context
│   ├── context/                  # AGENTS.md, INVARIANTS.md, CURRENT_STATE.md, etc.
│   ├── design/                   # Game mechanics, combat rules
│   └── practices/                # Coding standards, performance, logging
├── tools/                        # Python helpers, dev CLI
│   ├── dev.py                    # Local dev commands
│   ├── validate_content.py       # JSON Schema validation
│   └── check_coverage.py         # Coverage policy checks
├── .github/                      # GitHub Actions workflows
│   └── workflows/
│       ├── ci.yml                # Main CI (static, tests, coverage)
│       └── nightly.yml           # 6-player soak, display E2E
├── .gitattributes                # LF line endings
├── .gitignore                    # Python, venv, Godot excludes
├── CONTRIBUTING.md               # Contribution guidelines
├── LICENSE                        # MIT
├── PLAN.md                       # This file (plan status)
└── README.md                     # Quick start guide

```

## 6. Documentation, context files, and agent instructions

### 6.1 Root docs

- `README.md` — Quick start, project structure
- `PLAN.md` — Project plan and execution status
- `CONTRIBUTING.md` — Contribution guidelines
- `ARCHITECTURE.md` — Module map, dependency direction, layering rules
- `COST_POLICY.md` — Zero recurring cost enforcement

### 6.2 Context files (`docs/context/`)

| File | Purpose | Updated when |
|------|---------|--------------|
| `AGENTS.md` | Agent instructions, environment variables, file access rules | Every PR that uses agents |
| `INVARIANTS.md` | Unbreakable rules (permadeath, no regen, host authority) | When design changes |
| `STATE_OWNERSHIP.md` | Who owns which state (app vs core vs net) | Architecture changes |
| `CHANGE_MAP.md` | Implemented features per era/class/objective | New content shipped |
| `CURRENT_STATE.md` | Single source of truth: implemented vs planned items | Every PR touching docs |
| `COMMANDS.md` | Dev CLI, environment setup, runtime flags (`--log-level`, etc.) | When flags change |

### 6.3 ADR process

- Format: Title, Context, Decision, Status (Proposed/Approved/Rejected), Consequences, Questions
- Minimum ADRs: ADR-0001 (engine choice) through ADR-0009 (branching/release policy)
- Open questions tracked as `OQ-01`…`OQ-17` with target milestones

## 7. Coding standards and practices

### 7.1 GDScript/Static analysis

- `gdformat --check` enforces formatting
- `gdlint` for linting
- No bare `print`, use `Log.info()` instead
- Type hints encouraged on public APIs
- Architecture rules enforced by `tools/check_architecture.py`

### 7.2 Domain/engineering rules

- **Pure core:** No Godot dependencies, fully testable headlessly
- **Composition roots:** App layer composes core modules; core has no engine deps
- **Determinism:** Test-only randomness seeded; no sleeps in unit tests
- **Error handling:** Try/except for recoverable errors; crash guards for fatal failures

### 7.3 Working practices

- PRs must reference ADR/OQ/INV by number
- Tests added for new behavior or bug fixes (regression tests)
- Docs updated same PR (`CURRENT_STATE.md`, `ARCHITECTURE.md`)
- No hidden dependencies; vendored test addons documented with version/license

---

## NEXT

Phase 0 execution continues. See `docs/context/COMMANDS.md` for the first commands to run:

```bash
# Verify tooling locally
python tools\dev.py verify

# Check coverage policy (once baseline is set)
python tools\check_coverage.py

# Local dev loop (M1+)
godot --headless --path game
```
