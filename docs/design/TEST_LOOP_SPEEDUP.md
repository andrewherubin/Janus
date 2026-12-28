# Test Loop Speedup Spike & Implementation

**Status:** Implemented and measured (2026-12-28; worktree `ww1/test-loop-speedup`
based on `dc996d9`). This is a dev-tooling/CI/test-infrastructure change; game
runtime behaviour is unchanged.

## Conclusion

The slow loop was mostly duplicate full runs plus a few very heavy test files:

- CI ran the full Python pytest suite twice (`unit-integration` and `coverage`);
  local Required Workflow also ran `test` and then `coverage`; `playtest_check.py`
  checks did the same.
- Almost all Python suite time was in `game/tests/unit/tools` (284 s of 307 s in
  the `--durations` baseline), dominated by one file
  (`test_build_textures.py` 142 s) and a handful of generator tests.
- The serial GDScript suite took ~4.6 min, dominated by 8 mission/world-building
  files (each rebuilding whole mission worlds repeatedly).

Implemented (stdlib-only; **no new dependency**):

1. **Parallel Python tests/coverage** by default: `tools/dev.py test`,
   `coverage`, `godot-test` accept `--parallel N|auto` (Python cap 8, Godot cap
   4). Python uses a dynamic per-file work queue, not static shards, so the
   heavy files start immediately and module-level generator caches stay warm
   inside each file process. Coverage uses `coverage run --parallel-mode
   --data-file <temp>` per traced task + `coverage combine` + `coverage report`;
   tools-only tests that statically never import `game/src` run plain pytest in
   the same parallel pool (same tests, no tracing overhead because they
   contribute no `game/src` lines), keeping the exact **97.38%** branch report.
2. **Parallel GDScript tests**: `tests/run_tests.gd` / framework gained
   `--file`, `--shard-index/--shard-count`, `--timings-json`, `--allow-empty`
   and a `runner_args.gd` parser; `dev.py godot-test` runs a dynamic per-file
   worker pool, aggregates `SUMMARY` counts/exit codes, prints failures with a
   `FAIL` excerpt, reports combined pass/fail/file counts, and isolates each
   task's `user://` via child-process `APPDATA`/`XDG_DATA_HOME`/`HOME`
   (Godot 4.8 has no `--user-data-dir` flag; `net-smoke` was fixed to use env
   isolation too instead of the ignored flag).
3. **Scoped changed-path testing**: `tools/test_impact.py` maps changed tracked
   + untracked paths (against `--base`, default merge-base with `origin/main`/
   `main`) to focused Python/GDScript tests, harness, net smoke, and static
   verify; unknown/shared paths fall back to full suites with explicit
   `unknown_paths`. New commands: `python tools/dev.py quick`,
   `python tools/dev.py impact [--json]`, `test --changed`, `godot-test --changed`.
   `--fail-fast`/`--quiet` added to `test`; `--filter`/`--timings`/`--verbose`
   exposed on `godot-test`.
4. **CI dedupe**: removed the redundant `unit-integration` job; `coverage`
   (renamed "Python tests + coverage gate (95% branch)") runs the full suite
   once under coverage. `ci-required` aggregation updated; required check name
   stays `ci-required`.
5. **Duplicate local QA dedupe**: `playtest_check.py checks` now runs coverage
   (full pytest once) instead of both `test` and `coverage`; with
   `--skip-coverage` it runs plain `test`. `game/tests/test_runner.py` delegates
   to `dev.py test` (parallel default, 1800 s timeout).
6. **Safe heavy-test optimisations (assertions unchanged/scenarios kept)**:
   `test_build_textures.py` sliced/summed channel stats and memoised PNG bytes
   across `build_all` checks; `test_build_audio_assets.py` memoised WAV decode/
   stats; `test_build_3d_assets.py` made build-all/CLI tests reuse its existing
   model/render caches; `test_ww1_pocket.py` `JANUS_POCKET_REBUILD=1` env gate
   stays intact. No tests were removed or skipped.

## Baseline (before changes, main `dc996d9`)

Local machine: Windows 11, Python 3.13.9, installed `pytest 9.2.0` /
`coverage 7.18.0`, Godot 4.8 console, 12 logical CPU cores. Other agents were
running Godot/pytest worktrees concurrently on the same host, so absolute
times are noisy; all comparisons below are relative and note contention.

| Command | Wall time | Result |
|---|---:|---|
| `python tools/dev.py verify` | 11.10 s | PASS |
| `python tools/dev.py test` | 313.06 s | 1336 passed, 1 skipped |
| `python tools/dev.py coverage` | 575.83 s | PASS, 97.38% branch |
| `python game/tests/harness/test_multiplayer.py` | 0.18 s | PASS |
| `python tools/dev.py godot-test` (serial, 530 tests/69 files) | 275.91 s | PASS |
| `python tools/dev.py net-smoke --auto` | 3.90 s | PASS |
| `python tools/dev.py net-smoke --auto --mode mission` | 12.16 s | PASS |
| first `godot --headless --path . --import --quit` | 142.45 s | not part of test loop |

Baseline Python duration profile (`pytest -q --durations=50 --junitxml`):
total 307.1 s test time; `unit/tools` = 284 s (162 tests), `integration/content`
= ~11 s (210+83+... tests), everything else < 5 s total. Top files:
`test_build_textures.py` 142.2 s (17 tests; `test_texture_registry_and_names`
77.7 s, `test_build_all_writes_files_and_check_roundtrips` 27.2 s,
`test_cli_list_out_and_check` 13.3 s), `test_build_3d_assets.py` 83.7 s,
`test_build_audio_assets.py` 19.3 s, `test_ww1_pocket.py` 12.6 s,
`test_ww1_audio_manifest.py` 9.9 s, `test_updater_scripts.py` 7.0 s.
Top 50 individual tests were almost all generator/asset/validator tests.

Baseline GDScript per-file heat map (serial timing run, 70 files including the
4 new runner tests, 264.6 s): `environment_assets_test.gd` 37.2 s,
`map_elevation_test.gd` 31.4 s, `map_site_layout_test.gd` 25.3 s,
`mission_world_realism_test.gd` 22.8 s, `map_liveliness_test.gd` 22.0 s,
`map_grounding_geometry_density_test.gd` 21.6 s,
`mission_assault_defense_test.gd` 21.5 s, `mission_performance_test.gd`
14.1 s, then a steep cliff (next files 6.7 s down). Duplicate work identified:
repeated mission-world rebuilds per test in those files; no per-file schema
isolation (serial shared `user://`); runner had no file/timing/shard options;
CI/local/QA ran full pytest and Godot suites redundantly; GDScript had no
targeted/filtered parallel path; `net-smoke` passed an unsupported
`--user-data-dir` flag (verified via probe: Godot still used real `%APPDATA%`).

## Options evaluated / rejected

- **`pytest-xdist` (dev-only dependency)**: downloaded `pytest==8.3.4` +
  `pytest-xdist==3.6.1` (+ `execnet 2.1.2`) into a temp target (not added to
  `tools/requirements.txt`/licensing docs because rejected). Full suite
  `pytest -n 8 --dist loadfile` took **120.21 s** (passed), statistically
  similar to the stdlib dynamic file runner (119.5-128.1 s). Coverage with
  xdist without pytest-cov/sitecustomize recorded **0.00%** (`coverage run ...
  -m pytest ... -n 2` workers are subprocesses not traced by the parent),
  confirming it would require extra pytest-cov/sitecustomize subprocess setup
  and dependency surface. Rejected: no speed advantage over the stdlib
  file-task runner, and built-in coverage merging is cleaner.
- **Static file sharding into N buckets (`plan_shards`)**: first GDScript
  4-bucket attempt was badly imbalanced (one shard 140 s vs another 22 s)
  because world-building tests are much heavier than file size/test count
  suggests. Replaced with a dynamic per-file work queue (heaviest estimated
  first); Python also uses dynamic per-file tasks rather than balanced buckets.
- **Weakening/skipping tests/coverage**: rejected by constraint. No tests
  deleted/skipped, `.coveragerc` `fail_under` stays 95, exact baseline branch
  total 97.38% retained.
- **Shared `user://` with `--user-data-dir`**: rejected; flag is not supported
  by Godot 4.8 and silently ignored. Per-process env redirection verified with
  a probe (`APPDATA`/`XDG_DATA_HOME`/`HOME`).
- **Excluding tools tests from `coverage` command**: rejected; all tests still
  run. Only tracing is skipped for statically proven source-independent
  tools-only tests (and failures still fail the command); coverage report is
  unchanged at 97.38%.
- **Caching/resetting mission-world nodes across GDScript tests**: not done in
  this slice (higher risk of mutating shared scene state); parallel
  file workers give the safe win and repeated world builds remain the main
  GDScript cost.

## After measurements (same host, heavier concurrent-agent load ~82% CPU)

| Command | After wall time | Result |
|---|---:|---|
| `python tools/dev.py verify` | **4.18 s** | PASS (static checks now run concurrently) |
| `python tools/dev.py test` (auto=8 workers) | **119.51 s / 128.06 s** (2 runs) | 1375 passed, 1 skipped each |
| `python tools/dev.py test --parallel 4` | **136.38 s** | 1375 passed, 1 skipped |
| `python tools/dev.py coverage` (auto=8, split tools-only tasks) | **127.58 s** | PASS, **97.38% branch** (same as baseline) |
| `python tools/dev.py godot-test --parallel 8` | **106.12 s / 131.23 s / 144.39 s** (3 runs) | 534 passed, 0 failed, 70 files (identical each) |
| `python tools/dev.py godot-test --parallel 4` | **176.33 s** (high external load) | 534 passed, 0 failed, 70 files |
| `python tools/dev.py net-smoke --auto` | 4.56 s | PASS (isolated env) |
| `python tools/dev.py net-smoke --auto --mode mission` | 14.57 s | PASS (isolated env) |
| `python game/tests/harness/test_multiplayer.py` | 0.18 s | PASS |

Run-to-run variance is dominated by concurrent worktree load; on a quieter
sample the 8-worker Godot suite was 106 s, and under heavier load 131-144 s
(still ~2x serial). A final concurrent-load verification on the committed
tree observed verify 9.1 s, coverage 155.9 s (97.38% branch) and
`godot-test --parallel 8` 144.4 s (534 passed/70 files). Coverage/source
coverage split: 32 traced tasks + 10 plain tools-only tasks in the final run;
combine produced 28 data files/skipped 4 empty (harmless no-data files), total
still 97.38%. Baseline vs after:
Python `test` ~2.4-2.6x, `coverage` ~3.7-4.5x, `godot-test` ~2-2.6x, `verify`
~1.2-2.7x depending on host load. A 2-worker Godot timing is not reported:
after cleaning generated `.godot`/`*.import` artifacts the worktree is a fresh
clone and needs `godot --import --quit` before GDScript tests; the 1/4/8
numbers above are from the imported verification tree. Detailed Python timing also improved safely:
`test_build_textures.py`
142.2 s -> ~96 s under high load (`build_all` tests 27.2 s -> 8.4 s,
CLI 13.3 s -> 0.7 s, committed 6.8 s -> 0.3 s; remaining ~80 s is the
one-time `render_assets()` generator work); `test_build_3d_assets.py`
83.7 s -> ~37 s; audio WAV decode/stats cached (file remains ~20 s
generator-bound).

### Scoped iteration commands

| Typical small change | Command | Wall time |
|---|---|---:|
| core Python (`game/src/core/roster.py`) | `python tools/dev.py quick game/src/core/roster.py --skip-godot` | **14.51 s** (verify 3.80 s + 420 impacted tests in 10.17 s) |
| docs (`docs/PLAYTEST.md`) | `python tools/dev.py quick docs/PLAYTEST.md --skip-godot` | **9.03 s** (verify 6.89 s + 10 docs tests 1.72 s) |
| GDScript rule (`game/src/rules/combat_rules.gd`) | `python tools/dev.py quick game/src/rules/combat_rules.gd --godot <path>` | **9.15 s** (verify 4.34 s + 21 tests/2 files 4.53 s) |
| `test --changed` on an uncommitted core edit | `python tools/dev.py test --changed --base HEAD --quiet` | **9.71 s** (18 impacted files / 420 tests, 8 workers) |
| `quick --changed` on the same core edit | `python tools/dev.py quick --changed --base HEAD --skip-godot` | **16.90 s** (verify 6.00 s + 420 tests 10.34 s) |

`impact --changed` prints the exact mapping/reasons and `--json` emits the
machine-readable plan; unknown paths fall back to full suites. `quick` runs
static verify first and prints a per-step summary; Godot is skipped with a
clear `SKIP` when unavailable or `--skip-godot`.

### CI impact (estimated from local measurements)

Old critical path: `coverage` full pytest+coverage 576 s local (and
`unit-integration` redundantly ran 313 s full pytest on another runner).
New critical path: `coverage` ~128 s, `godot-tests` ~import 142 s + 106-131 s
tests = ~250-275 s local (previously ~142+276 = ~418 s), `net-smoke` ~142+19 s,
`static` verify ~4 s + release build, `multiplayer` <1 s, `windows-scripts`
unchanged. CI total Python job minutes drop by roughly the whole duplicate
pytest suite; `ci-required` still aggregates all required jobs and keeps the
same required-check name. CI runs `godot-test` with default auto cap 4 on its
4-vCPU runner; Windows local differences mean CI wall times should be
re-measured on the first CI run (not claimed as measured here).

## Implemented commands

```bash
python tools/dev.py verify
python tools/dev.py test [--parallel N|auto] [--quiet] [--fail-fast]
python tools/dev.py test --changed [--base <ref>]
python tools/dev.py coverage [--parallel N|auto]
python tools/dev.py godot-test [--parallel N|auto] [--filter TEXT] [--timings N] [--verbose]
python tools/dev.py godot-test --changed [--base <ref>]
python tools/dev.py impact [--changed] [--base <ref>] [--json] [paths...]
python tools/dev.py quick [paths...] [--base <ref>] [--parallel N|auto] [--skip-godot]
```

Runner direct options: `tests/run_tests.gd -- [--filter text] [--dir res://...]
[--file res://...] [--shard-index i --shard-count n] [--timings-json path]
[--allow-empty]`.

## Risks / limitations / remaining slow spots

- **Isolation exposed two order/path issues, fixed test-side**: `audio_rules_test`
  assumed an earlier `audio_manager_test` had created audio buses (now calls
  `AudioManager.ensure_buses()`); `ui_polish_test` text-budget check failed when
  isolated temp user dir paths were long (short `jg-`/`uN` temp paths now used;
  keep isolated root short if adding UI path-budget tests). No test depends on
  shared `user://` state; temp dirs are cleaned after runs.
- **Parallelism is CPU-bound at the heavy file boundary**: `test_build_textures.py`
  still renders all procedural textures once (~55-80 s depending on host load),
  so Python wall time cannot drop below that single-file cost without changing
  the generator/test. GDScript heavy mission-world files rebuild entire worlds
  per test; dynamic file workers only parallelize across files, not inside one
  file. These are the next optimisation targets if needed (consider caching
  immutable world fixtures inside a file with careful reset, or splitting
  generator work).
- **Coverage tracing overhead**: coverage still costs ~1.8x on generator-heavy
  Python tests; only source-independent tools-only tests skip tracing. Any new
  tools test that imports `game/src` is detected conservatively (AST import
  graph + markers) and stays traced; parse errors/missing paths are treated as
  touching source.
- **Godot concurrency/hardware**: 8 workers gave slightly better local wall
  than 4 on 12 logical cores, but heavier external load inflated both;
  default cap 4 for Godot (auto on CI) and 8 for Python. Each Godot process
  loads the project (~0.5-1 s startup/file); output is concise by default
  (use `--verbose`), failure excerpts include `FAIL`/error lines.
- **Quick is an iteration helper, not a merge gate**: `quick` skips unavailable
  Godot/ENet checks with clear `SKIP`; before merge run `verify`, `coverage`,
  `godot-test`, harness and net smokes as before (see `AGENTS.md`).
- **`--fail-fast` in parallel** stops each task's pytest process on first
  failure; already-running sibling tasks are not killed early.
- **No new requirements**: `tools/requirements.txt` still pins only `pytest`
  and `coverage`; sharding/impact/timing helpers are stdlib-only. xdist was
  evaluated in a temp target only and not added.
- **First Godot import / CI download** remains a fixed cost (142 s local for
  full first import; CI does it inside both Godot jobs).
- **Exact validation note**: full coverage + Godot 8-worker + harness + net
  smokes + verify were run on the final code. A follow-up amendment recorded
  the post-commit `test --changed` measurement and fixed `--quiet` so it does
  not pass a second `-q` (which suppressed pytest's summary-count line; default
  verbose, coverage and Godot paths were unaffected); targeted tooling/docs
  tests were rerun after that fix.

## Recommended agent/local workflow

1. Edit; run `python tools/dev.py quick --changed` (or explicit paths) for
   verify + impacted Python/GDScript/harness/net smoke (~10-15 s typical).
2. Narrow Python-only loop: `python tools/dev.py test --changed --quiet` or
   `godot-test --changed --parallel 4`.
3. Inspect mapping with `python tools/dev.py impact --changed --json` if
   unsure; pass `--base main` if your branch base differs from `origin/main`.
4. Before merge: `verify`, `coverage` (full suite once, >=95%), `godot-test`
   (parallel), harness, and net smokes when net/Godot changed. Never run `test`
   and `coverage` back-to-back; `coverage` already runs all tests.
5. Use `--parallel 1` to debug serial output or isolate ordering; use
   `godot-test --timings 10` to see current slow GDScript files.
