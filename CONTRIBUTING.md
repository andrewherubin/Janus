# Contributing to Janus

**Status:** Phase 0 (M0 bootstrap)  
**Last updated:** 2026-12-24

## Quick Start

Before contributing, ensure your local environment works:

```bash
# 1. Prerequisites (see docs/context/COMMANDS.md)
python --version      # Python 3.13+
godot --version       # Godot 4.8-stable

# 2. Install dependencies
python -m venv .venv
.venv\Scripts\activate
pip install -r tools\requirements.txt

# 3. Verify tooling
python tools\dev.py verify
```

## Project Structure

See `docs/ARCHITECTURE.md` for the full structure. Briefly:

- `game/src/core/*` — Pure deterministic rules (no Godot deps)
- `game/src/app/*` — Orchestration, screen state machine
- `game/src/platform/*` — Save system, logging, runtime flags
- `game/src/net/*` — ENet multiplayer transport
- `game/src/ui/*` — Screen/view implementations
- `game/data/` — Content JSON files (eras, weapons, factions)
- `game/tests/` — Unit, integration, regression tests
- `docs/` — Design docs, ADRs, runbooks

## Making a Contribution

### 1. Fork and branch

```bash
git clone https://github.com/andrewherubin/Janus.git
cd Janus
git checkout -b feature/<your-feature-name>
```

### 2. Document your change

Every PR must reference the relevant decision document:

- Feature design → `docs/design/...md` + proposed ADR number
- Bug fix → GitHub issue number (github.com/andrewherubin/Janus/issues/#)
- Architecture change → `ARCHITECTURE.md` section or ADR
- Open question resolution → Update `OQ-XX` in requirements docs

### 3. Write tests

New behavior requires unit/integration tests:

```bash
# Run all tests locally
python tools\dev.py test

# Run specific test file
python tools\dev.py test game/tests/unit/core/test_roster.py
```

### 4. Update documentation

Every commit updates `docs/context/CURRENT_STATE.md`:

```markdown
## Implemented status changes

- [x] Feature X — implemented (M1 milestone)
- [ ] Bug fix Y — fixed and tested
```

### 5. Submit PR

PR description must include:

- Issue reference or feature proposal link
- Relevant ADR/OQ/INV by number
- Tests added for new behavior or bug fixes
- Local verification: `python tools\dev.py verify` passes

## Code Standards

### GDScript formatting

```bash
gdformat --check game/src/**/*.py
```

### Architecture rules

- **Pure core:** No Godot dependencies in `src/core/*`
- **Composition root:** App layer composes core modules
- **Determinism:** Tests use seeded RNG, no sleeps

### Error handling

```python
# Recoverable errors: try/except
try:
    result = risky_operation()
except MyError as e:
    Log.error("Recoverable failure", {"reason": str(e)})
    return None  # Continue with degraded behavior

# Fatal failures: crash guard
if critical_condition():
    raise RuntimeError("Unrecoverable state")
```

## Definition of Done (per PR)

- [ ] Behavior matches design or documented decision
- [ ] Tests added for new behavior or regression test for bug fix
- [ ] `python tools\dev.py verify` passes locally
- [ ] CI required checks green (`ci-required`)
- [ ] Static checks pass (format, lint, no `print`, schema validation)
- [ ] Relevant context file updated (`CURRENT_STATE.md`, etc.)

## Code of Conduct

Be respectful, write clear code and tests, and respect the $0 recurring cost constraint.

---

*Generated from project plan at `C:\Users\Andrew\.opencode\plan\game-project-plan.md`*
