# Contributing to Janus

**Status:** Active
**Last updated:** 2026-12-24

## Before You Start

Read, in order:

1. `AGENTS.md` (canonical rules for humans and agents)
2. `docs/context/CURRENT_STATE.md` (what is truly implemented)
3. `docs/context/INVARIANTS.md`
4. `docs/ARCHITECTURE.md`
5. `docs/context/COMMANDS.md`

## Local Setup

```bash
python -m venv .venv
.venv\Scripts\activate              # Windows
# source .venv/bin/activate         # Linux/macOS
pip install -r tools/requirements.txt
python tools/dev.py verify
python tools/dev.py test
python tools/dev.py coverage
python game/tests/harness/test_multiplayer.py
# Faster iteration: verify + impacted tests for your working diff:
python tools/dev.py quick --changed
python tools/dev.py impact --changed
```

Godot 4.8 is only needed once real Godot project files/scenes exist; current CI
and tests are Python-only.

## Making a Change

1. Create a branch (`feature/<name>` or `hotfix/<issue>`).
2. Implement a complete, functional slice. Do not commit stub functions,
   placeholder classes, or Markdown content in `.py`/`.gd`/`.json` files.
3. Add unit/integration tests for new behaviour and regression tests for fixes.
   Seed all randomness; never use sleeps or real network/Godot in tests. Keep
   branch coverage of `game/src` at or above the 95% gate in `.coveragerc`.
4. Update the context docs affected by your change:
   - `docs/context/CURRENT_STATE.md` (always when status changes)
   - `docs/context/CHANGE_MAP.md` (new feature/module/test mapping)
   - `docs/context/STATE_OWNERSHIP.md` and `docs/ARCHITECTURE.md` if boundaries change
   - `docs/design/...` or an ADR if rules/decisions change
5. Commit with sign-off (`git commit --signoff`), push your branch, and open a
   PR. `main` requires a PR and the `ci-required` check.

## Definition of Done

A PR is mergeable only when all are true:

- [ ] Behaviour matches a design doc or explicit decision.
- [ ] Implementation is complete and follows layer boundaries
      (`core` -> stdlib/`core` only; no third-party runtime deps).
- [ ] Tests added/updated and all pass locally.
- [ ] `python tools/dev.py verify` passes.
- [ ] `python tools/dev.py coverage` passes the full Python suite once (branch
      coverage >= 95% on `game/src`); scoped `quick`/`test --changed` used while
      iterating (see `docs/design/TEST_LOOP_SPEEDUP.md`).
- [ ] Multiplayer harness passes if `net/` or session rules changed.
- [ ] Context docs are updated and truthful.
- [ ] No secrets, telemetry, cloud storage, or recurring-cost services.
- [ ] GitHub required check `ci-required` is green.

## Code Standards

- Python 3.13+, `from __future__ import annotations`, typed public APIs.
- Prefer small pure functions/dataclasses; keep engine-independent core deterministic.
- Library/core code must not `print`; use `platform_services.logging.Log`.
- Do not create packages that shadow Python stdlib modules.
- Keep JSON valid and loadable through `game/src/content/loaders.py`.

## Review / Merge Policy

- Required check: `ci-required` (aggregates static, full Python tests +
  coverage >= 95% branch, multiplayer, Godot tests, net smoke, windows scripts).
- No direct pushes to `main`; no bypassing failing checks.
- Do not lower `.coveragerc` `fail_under` to make a PR pass; add tests instead.
- Partial work stays unmerged or behind a clearly documented non-implemented status.
- Never mark a milestone complete in docs without working code and passing tests.

## Reporting Issues

Open a GitHub issue with reproduction steps, expected vs actual behaviour, and
the exact local command output. For security/privacy concerns, avoid pasting
secrets or personal save data.
