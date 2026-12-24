# Agents - Environment and Tooling

**Status:** Active
**Last updated:** 2026-12-24

The canonical agent rules live in the repository root `AGENTS.md`. Read that
first. This file documents environment details and tool access only.

## Environment

| Tool | Purpose | Notes |
|------|---------|-------|
| Python 3.13+ | Tests, core code, tools | Required. No third-party runtime deps. |
| `pytest` | Unit/integration tests | Installed via `tools/requirements.txt` |
| `git`, `gh` | Version control and PR checks | CI uses GitHub Actions |
| Godot 4.8-stable | Planned game client only | **Not required** for current tests; no Godot files exist yet |

## File System Rules

Read-only unless the task explicitly requires a change:
- `game/data/` - content JSON (change only with loader/validator tests)
- `docs/context/INVARIANTS.md` - change only when an invariant truly changes
- `.github/workflows/` - change only alongside verified local commands
- `PLAN.md` - historical plan; do not rewrite as current state

Read-write for approved changes:
- `game/src/`, `game/tests/`, `tools/`
- `docs/context/` - context files must be kept accurate
- `docs/design/` - design specs and ADRs

## Required Context Files

`tools/check_architecture.py` fails verification if any of these are missing:
- `AGENTS.md`
- `docs/ARCHITECTURE.md`
- `docs/context/AGENTS.md`
- `docs/context/CHANGE_MAP.md`
- `docs/context/COMMANDS.md`
- `docs/context/CURRENT_STATE.md`
- `docs/context/INVARIANTS.md`
- `docs/context/STATE_OWNERSHIP.md`
- `README.md`, `CONTRIBUTING.md`

## Non-Negotiable Engineering Rules

- Pure Python core: deterministic, stdlib only, no Godot/engine imports.
- No Markdown disguised as source/data files; no stub functions/classes.
- No stdlib-shadowing package names (e.g. `platform` was renamed
  `platform_services`).
- Tests must not require Godot, network access, sleeps, or fixed absolute paths.
- Use `python tools/dev.py verify`, `python tools/dev.py test`, and the
  multiplayer harness before committing.

## CI and Branch Protection

- `main` requires the aggregate status check `ci-required` from `ci.yml` and a
  pull request before merge.
- CI runs on `ubuntu-24.04` with Python 3.13 and installs only
  `tools/requirements.txt` (`pytest`).
- Do not reintroduce `gdUnit4`, `gdlint`, `gnunet`, or Godot downloads into CI
  until real Godot code/tests exist and the commands are verified locally.

## Definition of Done

See the checklist in root `AGENTS.md`. A PR is not mergeable while any item is
unchecked or while `ci-required` is failing.
