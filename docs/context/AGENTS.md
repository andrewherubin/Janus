# Agents - Environment and Tooling

**Status:** Active
**Last updated:** 2026-12-28

The canonical agent rules live in the repository root `AGENTS.md`. Read that
first. This file documents environment details and tool access only.

## Environment

| Tool | Purpose | Notes |
|------|---------|-------|
| Python 3.13+ | Tests, core code, tools | Required. No third-party runtime deps. |
| `pytest` | Unit/integration tests | Installed via `tools/requirements.txt` |
| `coverage` | Branch coverage gate | `coverage==7.18.0` pinned; threshold in `.coveragerc` |
| `git`, `gh` | Version control and PR checks | CI uses GitHub Actions |
| Godot 4.8-stable | Godot client, GDScript tests, ENet smoke | Required for `godot-test`/`net-smoke` (set `GODOT_BIN` or pass `--godot`); not needed for Python tests |

Local Godot binary discovery honors `GODOT_BIN`, `--godot`, repo/local install
paths (e.g. `tools/godot/4.8/...`), then `godot`/`godot4` on `PATH`. On first
launch against new assets, import with
`godot --headless --path . --import --quit` (CI, `update.ps1`, and `boot.gd`
also perform this when needed).

## File System Rules

Read-only unless the task explicitly requires a change:
- `game/data/` - content JSON (change only with loader/validator tests)
- `docs/context/INVARIANTS.md` - change only when an invariant truly changes
- `.github/workflows/` - change only alongside verified local commands
- `PLAN.md` - historical plan; do not rewrite as current state

Read-write for approved changes:
- `game/src/`, `game/assets/`, `game/tests/`, `tests/`, `tools/`, `project.godot`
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

Required config files:
- `.coveragerc` (branch coverage over `game/src`, `fail_under = 95`)
- `tools/requirements.txt` (pins `pytest` and `coverage`)

## Non-Negotiable Engineering Rules

- Pure Python core: deterministic, stdlib only, no Godot/engine imports.
- No Markdown disguised as source/data files; no stub functions/classes.
- No stdlib-shadowing package names (e.g. `platform` was renamed
  `platform_services`).
- Python tests must not require Godot, network access, sleeps, or fixed
  absolute paths.
- GDScript tests/net-smoke must stay headless and use isolated `--user-data-dir`
  paths; never write into the repo during tests.
- Generated Godot `.import`/`.uid` files must not be committed.
- Coverage gate: `python tools/dev.py coverage` must pass (>= 95% branch
  coverage over `game/src`). Do not lower `fail_under`; add tests for uncovered
  behaviour.
- Use `python tools/dev.py verify` and scoped `quick --changed` /
  `test --changed` / `godot-test --changed` during iteration; before merge run
  `python tools/dev.py coverage` (full Python suite once under the branch gate),
  the multiplayer harness, and (for Godot/net changes) parallel
  `python tools/dev.py godot-test` + `net-smoke`. See
  `docs/design/TEST_LOOP_SPEEDUP.md` and `docs/context/COMMANDS.md`.
- Python/GDScript test commands default to parallel shards (`--parallel auto`;
  `--parallel 1` for serial). Godot child processes use isolated temporary
  user-data roots (`APPDATA`/`XDG_DATA_HOME`/`HOME` per shard); no test may
  depend on shared `user://` state.
- Local QA/diagnostics: `python tools/playtest_check.py checks` runs the
  automated gates (Godot gates skipped unless Godot is found/`--godot`);
  `tools/playtest_check.py save` inspects/backs up/recovers local saves;
  `tools/playtest_check.py release --out-dir dist` builds/verifies release
  artifacts. Manual QA checklists/gaps: `docs/PLAYTEST.md`,
  `docs/KNOWN_ISSUES.md`, `docs/RELEASE_CHECKLIST.md`.
- Keep `__init__.py` package markers only under `game/src/` and `game/tests/`.

## CI and Branch Protection

- `main` requires the aggregate status check `ci-required` from `ci.yml` and a
  pull request before merge.
- CI runs on `ubuntu-24.04` with Python 3.13; Python jobs install only
  `tools/requirements.txt` (`pytest`, `coverage`). Godot jobs download pinned
  Godot 4.8 stable on the runner and run `--import --quit` first.
- `ci-required` aggregates `static`, `coverage` (full Python tests + >= 95%
  branch), `multiplayer`, `godot` (parallel sharded GDScript suite + lobby and
  mission automated ENet smokes), and `windows-scripts`; coverage and all other
  jobs must pass before merge. CI runs the full Python pytest suite only once
  (in the `coverage` job), not in a duplicate unit job.
- `static` also builds and verifies a versioned release package in `dist/`.
- `windows-scripts` runs on `windows-latest`: parses `update.ps1`/`launch.ps1`/
  `install.ps1` with the PowerShell parser, compiles `tools/installer/Installer.cs`
  with `csc.exe`, and runs script/release/QA/docs tool tests (including Windows
  updater fixture apply/tamper/rollback/fallback tests).
- `godot` runs the parallel-sharded GDScript suite via
  `python tools/dev.py godot-test`, then the ENet smokes via
  `python tools/dev.py net-smoke --auto` and `--auto --mode mission` with
  isolated host/client user-data envs; a single Godot download/import is shared
  by all three (consolidated from the former `godot-tests` + `net-smoke` jobs).
- The `release` job runs on every merge to `main` after all checks pass (and on
  `workflow_dispatch`): `tools/release_version.py --next` derives the next
  playtest version from existing `v<base>-playtest.<N>` tags (no version is
  stored in repository files and nothing is committed back to `main`),
  `tools/build_release.py --version` injects the generated `VERSION` into the
  release package, and the job publishes versioned artifacts to a fresh
  `v<version>` tag. It never overwrites a prior release: if a concurrent merge
  already published the tag it skips publishing with a notice.
- Local `tools/requirements.txt` pins `pytest` and `coverage` only; the
  sharded test runner and impact mapping are stdlib-only (no xdist/network
  dependency). `tools/test_impact.py` and `tools/test_shards.py` are covered by
  `game/tests/unit/tools/test_test_impact.py` and `test_dev_tooling.py`.
- Do not add a paid coverage service, cloud dependency, or runtime dependency.

## Definition of Done

See the checklist in root `AGENTS.md`. A PR is not mergeable while any item is
unchecked or while `ci-required` is failing.
