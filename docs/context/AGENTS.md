# Agents — Janus Environment

**Status:** Phase 0 (tooling verification in progress)  
**Last updated:** 2026-12-24

## Overview

This document describes the environment, tools, and file access rules for coding agents working on Janus. It is a living document—agents must update it when capabilities change.

## File System Access

### Read-only (all agents)

- `game/data/` — Content JSON files
- `game/schemas/` — JSON Schema definitions  
- `docs/` — All design docs, ADRs, runbooks
- `.github/workflows/ci.yml` — CI configuration
- `tools/requirements.txt` — Dependency pins
- Plan files: `PLAN.md`, this file

### Read-write (agents with PR approval)

- `game/src/` — Core logic implementation
- `docs/context/` — Context files updated per PR
- `docs/design/` — Design docs and ADRs
- `.github/workflows/ci.yml` (with review)
- Test files under `game/tests/`

### External tools required

| Tool | Purpose | Location |
|------|---------|----------|
| `gdformat` | GDScript formatting check | `.venv\Scripts\gdformat.exe` |
| `gdlint` | Linting | `.venv\Scripts\gdlint.exe` |
| `gdUnit4` | Unit/integration test runner | `game/addons/gdUnit4\tools\run.py` |
| `python` | Dev CLI, validation tools | `.venv\Scripts\python.exe` |

## Environment Variables

### Required (set by tooling or agent startup script)

- `GODOT_BIN` — Path to Godot 4.8-stable console executable  
  Example: `C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe`
- `VENV_BIN` — Python venv activation path  
  Example: `.venv\Scripts\Activate.ps1`

### Optional (agent-specific)

- `DEBUG_MODE` — Enable verbose logging during development runs
- `TEST_SEED` — Seeded randomness for reproducible tests

## Agent Instructions

### 1. Context files per PR

Every PR must update the relevant context file(s):

| Context File | When to Update |
|--------------|----------------|
| `AGENTS.md` | Agent capabilities, tool access changes |
| `INVARIANTS.md` | Unbreakable rules change |
| `STATE_OWNERSHIP.md` | Module boundary or state ownership change |
| `CHANGE_MAP.md` | New content/feature implemented |
| `CURRENT_STATE.md` | Implemented vs planned status changes |
| `COMMANDS.md` | Runtime flags, dev commands change |

### 2. ADR/OQ referencing

PR description **must** reference the relevant decision document:

- Feature design → Reference `docs/design/...md` + proposed ADR number
- Bug fix → Reference issue number (github.com/andrewherubin/Janus/issues/#)
- Architecture change → Reference `ARCHITECTURE.md` section or ADR
- Open question resolution → Update `OQ-XX` in requirements docs

### 3. Testing requirements

- New behavior: Add unit/integration tests
- Bug fix: Add regression test reproducing the issue
- Tests must be deterministic (seeded RNG, no sleeps)
- Coverage threshold: No PR may lower coverage on changed core lines

### 4. Documentation per commit

Every commit updates `CURRENT_STATE.md`:

```markdown
## Implemented status changes

- [ ] Feature X — implemented (M1 milestone)
- [x] Bug fix Y — fixed and tested
```

## Tool Usage

### gdUnit4 testing

Run unit tests:
```bash
python tools\dev.py test
# Equivalent to: python -m gdUnit4 --path game/src
```

Run coverage (Phase 0 only, requires display):
```bash
python tools\dev.py coverage
# Equivalent to: gdcov --branch ... godot --headless ...
```

### Content validation

Validate JSON files against schemas:
```bash
python tools/validate_content.py game/data/*.json
```

### Architecture check

Verify module imports match dependency rules:
```bash
python tools/check_architecture.py
```

## Security and Privacy

- **Never commit secrets** — `tools/.env.example` shows required vars, never actual values
- **Logs are local only** — No telemetry, no upload
- **Test doubles preferred** — Use mock SaveRepository, loopback Transport in tests
- **No direct `print()`** — Use `Log.info()/error()` instead

## Definition of Done (per PR)

- [ ] Behavior matches design or documented decision
- [ ] Tests added for new behavior or regression test for bug fix
- [ ] `python tools\dev.py verify` passes locally
- [ ] CI required checks green (`ci-required`)
- [ ] Static checks pass (format, lint, no `print`, schema validation)
- [ ] Relevant context file updated (`CURRENT_STATE.md`, etc.)
- [ ] PR references ADR/OQ/INV by number

---

*Generated from project plan at `C:\Users\Andrew\.opencode\plan\game-project-plan.md`*
