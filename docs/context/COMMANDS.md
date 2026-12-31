# Commands - Janus Development Environment

**Status:** Active
**Last updated:** 2026-12-28

All commands run from the repository root.

## Prerequisites

- Python 3.13+
- `pip install -r tools/requirements.txt` (installs `pytest` and `coverage`;
  the parallel shard/impact helpers are stdlib-only, no xdist/cloud services)
- Godot 4.8-stable for `godot-test` and `net-smoke` (set `GODOT_BIN` or pass
  `--godot` if it is not on `PATH`). Python tests do not need Godot.

## Verify (Static Gates)

```bash
python tools/dev.py verify
```

Runs, failing on the first nonzero exit (all checks reported):
1. `compileall` over `game/src`, `game/tests`, `tools`
2. `python tools/check_architecture.py`
   - layer import rules, stdlib-shadowing package names
   - no placeholder production functions/classes
   - no Markdown artifacts in `.py`/`.gd`
   - required context files exist
   - valid content JSON roots
3. `python tools/validate_content.py` (production content loaders)
4. `python tools/validate_standards.py` (next-era WW1 standards manifest, docs, spike links)
5. `python tools/ww1_perf/validate_perf_budgets.py` (WW1 structural
   performance budgets: terrain/shader/overlays, kit/character/weapon LODs,
   integrated-bay instancing, station list and committed baseline)

Individual checks:

```bash
python tools/check_architecture.py
python tools/validate_content.py
python tools/validate_standards.py
python tools/ww1_perf/validate_perf_budgets.py
python tools/build_3d_assets.py --check
```

3D models, textures and diagnostic audio are generated deterministically
(stdlib only). Run the relevant generators after asset/tool changes and before
Godot tests:

```bash
python tools/build_3d_assets.py --list
python tools/build_3d_assets.py --out game/assets/models
python tools/build_3d_assets.py --check
python tools/build_textures.py --list
python tools/build_textures.py --out game/assets/textures
python tools/build_textures.py --check
python tools/build_audio_assets.py --list
python tools/build_audio_assets.py --out game/assets/audio
python tools/build_audio_assets.py --check
```

Generated audio is 62 mono 16-bit PCM WAV files at 22,050 Hz under
`game/assets/audio/` (~4.01 MB total, 15 MB budget, ~19 s to render). It covers
per-weapon/enemy gunshots, reload/bolt/empty/ADS handling, dirt/metal/wood/thud
impacts, bullet whiz variants, footsteps/jump/landing (incl. duckboard), UI
hover/click/confirm/back/error, radio beep, briefing/extraction/hold/wave cues,
six ambient beds (wind/rain/mud/fire/distant artillery/remote gunfire), four
distant battle one-shots and three music tension loops + two stings, plus WW1
one-shots (incoming shell whistle, grenade pin/fuse, bolt variants, MG burst).
All sounds are synthesized (not recorded sound); see `docs/design/AUDIO.md` for
the inventory, runtime architecture and manual listening QA checklist, and
`docs/lookdev/AUDIO_SOURCING_VERDICT.md` for the open-source sourcing verdict. Godot's
`--import` step imports the WAVs; generated `*.import`/`*.uid` files are ignored.

Generated 3D assets stay deterministic OBJ + MTL with planar projected UVs.
Existing model names, material names, scale, ground origins and orientation
conventions (weapons muzzle toward -Z / stock toward +Z, humanoids facing +Z)
are preserved.

Generated texture map convention (all PNG, deterministic, stdlib-only):

| Stem | Contents |
|------|----------|
| `<name>.png` | sRGB albedo (existing mission names preserved) |
| `<name>_n.png` | tangent-space normal map derived from the height field |
| `<name>_r.png` | grayscale roughness map (`R=G=B`) |
| `<name>_ao.png` | grayscale ambient-occlusion/cavity map (additive; 12 materials incl. `ground_dirt`) |
| `<name>_m.png` | grayscale metallic map (additive; `metal`, `roof`) |
| `sky_overcast.png` | 1024x512 (2:1) equirectangular muted overcast sky panorama |
| `smoke_puff.png` | 128x128 RGBA soft smoke particle sprite |

Base materials: `ground_grass`, `ground_mud`, `ground_dirt`, `plaster`,
`brick`, `concrete`, `wood`, `roof`, `metal`, `rock`, `foliage`, `fabric`,
`water` (512px for ground sets and plaster/brick/concrete/wood/roof/metal/rock,
256px for foliage/fabric/water). The set is 55 PNGs (~10.6 MB, 15 MB budget) and
regenerates in ~55 s. Companion `_r`/`_ao`/`_m` maps are bound on
StandardMaterial3D world/textured/extraction materials and sampled by the
terrain/water shaders (R channel); existing albedo/normal filenames remain valid.

## WW1 Performance Gate, Baseline & F3 Overlay

See `docs/design/WW1_PERF_GATE.md` for metrics, stations, structural limits
and known limitations. Keep probe output/baselines temp outside the repo except
the committed baseline JSON.

```bash
# Structural budgets (no GPU; also runs inside dev.py verify)
python tools/ww1_perf/validate_perf_budgets.py
python -m pytest game/tests/unit/tools/test_ww1_perf_budgets.py game/tests/unit/tools/test_perf_probe.py -q

# GPU-gated probe: 8 integrated-bay stations, 1920x1080 High, vsync off
$env:GODOT_BIN = "C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe"
python tools/perf_probe.py --out "$env:TEMP\opencode\perf-run"
# Compare against committed same-machine baseline (avg +10%, p95 +15%, draws +10%, prims +10%)
python tools/perf_probe.py --out "$env:TEMP\opencode\perf-compare" `
  --compare lookdev/perf_baselines/integrated_bay_1920x1080.json
# Graceful headless/no-GPU skip (exit 0, writes skipped JSON/summary)
python tools/perf_probe.py --headless --out "$env:TEMP\opencode\perf-skip"
# Integrated-bay overlay verification (hidden by default; F3 toggles; --overlay=1 starts visible)
& $GODOT_BIN --path . res://lookdev/integrated_bay/integrated_bay.tscn -- `
  --station=overview_bay --width=1920 --height=1080 --overlay=1 --shot="$env:TEMP\opencode\overlay.png"
# Overlay GDScript tests
python tools/dev.py godot-test --godot $env:GODOT_BIN
& $GODOT_BIN --headless --path . --script res://tests/run_tests.gd -- --filter perf_overlay
```

## Release Packaging and Verification

```bash
python tools/release_version.py --next
python tools/build_release.py --version "$(python tools/release_version.py --next)"
python tools/build_release.py --repo-root . --out-dir dist --version 0.1.0-playtest.19
python tools/build_release.py --repo-root . --out-dir dist --verify --version 0.1.0-playtest.19
```

Stdlib-only and offline. No release version is stored in repository files:
CI derives the next version from `v<base>-playtest.<N>` tags with
`tools/release_version.py --next` and passes `--version`. `build_release.py`
also accepts `--version` directly, falls back to the latest release tag when
`VERSION` is absent, and injects a generated `VERSION` into the package. It
writes into `dist/` by default (gitignored):

- `Janus-<version>.zip` - deterministic Windows release archive (sorted entries,
  fixed `1980-01-01` timestamps/permissions/mode, deflate level 9, LF-safe
  manifest metadata). Includes tracked release files via `git ls-files`, with a
  sorted filesystem fallback when the source tree is not a git checkout.
  Excludes `.git`, `.godot`, `.venv`, `.worktrees`, `dist`, `__pycache__`,
  `.pytest_cache`, `htmlcov`, generated `*.import`/`*.pyc`, and the output
  directory; committed tracked `.uid` files remain included.
- `Janus-<version>.json` - manifest (schema version 1, format
  `janus-release-manifest`) with `VERSION`, source commit/dirty/unavailable
  state, deterministic archive metadata, per-file size/SHA-256 list, and
  package size/SHA-256.
- `SHA256SUMS.txt` - LF-only `<sha256>  <filename>` checksums covering both the
  package and manifest.

`--verify` recomputes checksums, checks the manifest schema and package
identity, validates deterministic ZIP metadata, confirms every archive entry
matches the manifest file list/size/hash, and checks the packaged `VERSION`
matches the release version. Any tampering or missing artifact exits non-zero.

`update.ps1` and `tools/installer/Installer.cs` resolve the latest release tag
from the GitHub Releases API (`releases/latest`) and prefer the corresponding
versioned release asset URLs
(`https://github.com/andrewherubin/Janus/releases/download/v<version>/...`),
verify the package/manifest checksums and manifest metadata, back up
overwritten files, and roll back on failure. If a release asset is not
published yet, they clearly warn and fall back to the main archive (or
`git pull --ff-only` for clean git installs); `update.ps1` never runs
`git reset --hard`. `-SkipPostSteps` exists for local update fixture tests.
Publish release artifacts separately when cutting a release (see
`docs/RELEASE_CHECKLIST.md`); `site/Janus-Setup.exe` is rebuilt from
`Installer.cs` when installer source changes.

```powershell
# Rebuild the Windows setup EXE (Windows .NET Framework csc)
C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe /nologo /target:exe `
  /r:System.IO.Compression.dll /r:System.IO.Compression.FileSystem.dll `
  /out:site\Janus-Setup.exe /win32icon:game\assets\janus.ico `
  tools\installer\Installer.cs
```

## Local QA, Diagnostics, and Release Helper

```bash
python tools/playtest_check.py checks
python tools/playtest_check.py checks --godot "<path-to-Godot-4.8>"
python tools/playtest_check.py checks --skip-coverage --skip-godot
python tools/playtest_check.py release --out-dir dist
python tools/playtest_check.py release --out-dir dist --verify
python tools/playtest_check.py save
python tools/playtest_check.py save --save-dir "%APPDATA%\Godot\app_userdata\Janus" --json
python tools/playtest_check.py save --save-dir "<folder>" --backup-out "<dir>"
python tools/playtest_check.py save --save-dir "<folder>" --recover
python tools/playtest_check.py checklist
```

Stdlib-only, offline, local-only (no telemetry). `checks` runs verify,
coverage (which runs the full Python suite once; with `--skip-coverage` it
runs plain `test` instead), multiplayer harness, release build + verify (in a
temp dir), and Godot tests + ENet lobby/mission smokes when Godot is found (or
skips them with `SKIP` unless `--require-godot`). `save` is
read-only unless `--backup-out` or `--recover` is given; `--recover` restores
the newest valid `save.json.bak.*`/`save.bak.*` backup and preserves the
corrupt save as `save.json.corrupt-<timestamp>`. Local paths: Godot
`user://` is `%APPDATA%\Godot\app_userdata\Janus` on Windows; Python core
saves default to `%USERPROFILE%\.janus` (`JANUS_SAVE_DIR` override). Manual
QA checklists and known gaps are in `docs/PLAYTEST.md` and
`docs/KNOWN_ISSUES.md`.

Windows script syntax/parse/fixture checks (also run on `windows-latest` CI):

```powershell
powershell -NoProfile -Command "$errors = $null; [void][System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path update.ps1).Path, [ref]$null, [ref]$errors); if ($errors.Count) { $errors | ForEach-Object { $_.Message }; exit 1 }"
python -m pytest game/tests/unit/tools/test_updater_scripts.py game/tests/unit/tools/test_launch_scripts.py -q
```

## Run Tests

```bash
python tools/dev.py test
python tools/dev.py test --parallel 1
python tools/dev.py test --quiet --fail-fast
python tools/dev.py test game/tests/unit/core/test_roster_recruitment.py
python tools/dev.py test --changed
python tools/dev.py test --changed --base main
python -m pytest -v
```

Default suite runs `game/tests/unit` and `game/tests/integration`. `pytest.ini`
adds `game/src` to `pythonpath` and restricts test paths to `game/tests`.
`tools/dev.py test` defaults to `--parallel auto` (CPU count capped at 8),
sharding whole test files deterministically across pytest worker processes
(so module-level generator caches stay warm per file) and printing one
summary per shard. `--parallel 1` restores serial streaming output; failed
shards print their tracebacks. `--fail-fast` adds pytest `-x` to each shard.

Scoped iteration:

```bash
python tools/dev.py quick --changed
python tools/dev.py quick --changed --base origin/main
python tools/dev.py quick game/src/core/roster.py
python tools/dev.py impact --changed
python tools/dev.py impact --changed --json
python tools/dev.py impact docs/PLAYTEST.md
```

`test --changed`/`godot-test --changed`/`impact`/`quick` use
`tools/test_impact.py`: changed tracked + untracked paths against `--base`
(default merge-base with `origin/main`, then `main`, then `HEAD`) map to
focused Python tests, GDScript test files, the multiplayer harness and (for
net/session paths) the ENet smoke. Positional paths to `impact`/`quick`
override git diff detection. Unknown/shared paths deliberately fall back to
full suites and are listed in `unknown_paths`; `--json` exposes the exact
plan. `quick` always runs static `verify` first, then impacted Python tests,
impacted Godot tests (skipped with a clear `SKIP` on `--skip-godot` or when
Godot is unavailable), harness if needed, and ENet smokes if needed. Full
gates still run before merge; see `docs/design/TEST_LOOP_SPEEDUP.md` for the
baseline/follow-up timings and limits.

Convenience runner (delegates to parallel `tools/dev.py test`):

```bash
python game/tests/test_runner.py
```

## Multiplayer Harness

```bash
python game/tests/harness/test_multiplayer.py
python game/tests/harness/test_multiplayer.py \
  --scenario test_01_single_client_connect \
  --scenario test_02_lockin_enforced
python tools/dev.py multi --clients 2
python tools/dev.py test-multiplayer --clients 2 \
  --scenario test_03_mission_start_6_players
```

Scenarios (repeatable `--scenario`; aliases for older doc IDs are supported):

| Scenario ID | Rule verified |
|-------------|---------------|
| `test_01_single_client_connect` | 1 client connects; 2 players total |
| `test_02_lockin_enforced` | Mission blocked until every player locks in |
| `test_03_mission_start_6_players` | 1 host + 6 clients, overflow rejected, mission starts |
| `test_04_late_join_rejected` | Late join after mission start rejected |
| `test_05_host_loss_session_end` | Host disconnect ends session |

The harness exercises `game/src/net/transport.py` in-process. It does not open
sockets or launch Godot.

## Coverage

```bash
python tools/dev.py coverage
python tools/dev.py coverage --parallel 1
```

Runs the full `game/tests/unit` + `game/tests/integration` suite once under
`coverage.py` (pinned in `tools/requirements.txt`) with branch coverage over
`game/src`, then prints the report and fails if total branch coverage is below
the threshold in `.coveragerc` (currently **95%**). Coverage default is
`--parallel auto` (CPU count capped at 8): each pytest file runs as a dynamic
work task. Files that statically touch/import `game/src` run
`coverage run --parallel-mode --data-file <temp>/.coverage -m pytest ...`;
heavy tools-only test files that never import `game/src` run plain pytest in
the same worker pool (same tests/scenarios, no tracing overhead because they
contribute no `game/src` statements), then `coverage combine` merges traced
shard data in a temp directory and `coverage report` enforces the same
threshold. `.coverage` shard files are never left in the repo. `--parallel 1`
runs one serial single-process coverage task. `test` is not needed before
`coverage`; `coverage` already runs every unit/integration test.

Rules:
- Scope is production code under `game/src`; tests/data/tools are not measured.
- Do not lower `.coveragerc` `fail_under` to make a failing PR pass; add real
  tests for uncovered behaviour instead.
- Do not add a paid coverage service/upload step; the gate is local + CI log
  based and uses only the pinned `coverage` package.
- No test is skipped or removed to speed up the gate; `JANUS_POCKET_REBUILD=1`
  remains an opt-in slow rebuild env gate.
- GDScript/Godot coverage tooling is not implemented; the GDScript suite and
  ENet smoke cover runtime behaviour.

## CI Workflows

`.github/workflows/ci.yml` (required on PRs/pushes to `main`):

| Job | Command |
|-----|---------|
| `static` | `python tools/dev.py verify` plus release build + `--verify` into `dist/` |
| `coverage` | `python tools/dev.py coverage` (full Python tests once, parallel file shards, branch coverage >= 95%) |
| `multiplayer` | deterministic harness scenarios 01-05 (2-client + 6-client + failure/host-loss cases) |
| `godot-tests` | imports assets, then `python tools/dev.py godot-test` (Godot 4.8 headless, parallel sharded GDScript suite) |
| `net-smoke` | imports assets, then `python tools/dev.py net-smoke --auto` and `--auto --mode mission` (real ENet 2-process headless smoke, isolated user-data envs) |
| `windows-scripts` | `windows-latest`: PowerShell parse checks for `update.ps1`/`launch.ps1`/`install.ps1`, `csc.exe` compile check for `tools/installer/Installer.cs`, and script/release/QA/docs tool pytest files (includes Windows updater fixture rollback/fallback tests) |
| `ci-required` | aggregate gate; passes only if all above pass |

The old redundant `unit-integration` job was removed: the `coverage` job runs
the same full `game/tests/unit` + `game/tests/integration` suite once while
also enforcing branch coverage, so CI no longer executes pytest twice.
All jobs use `ubuntu-24.04`, Python 3.13, and `pip install -r tools/requirements.txt`.
Godot jobs download pinned Godot 4.8 stable on the runner and run
`godot --headless --path . --import --quit` before tests/smoke.

## GDScript Tests (Local, Godot 4.8)

```bash
python tools/dev.py godot-test
python tools/dev.py godot-test --parallel 4 --timings 10
python tools/dev.py godot-test --parallel 1 --verbose
python tools/dev.py godot-test --filter perf_overlay
python tools/dev.py godot-test --changed
python tools/dev.py godot-test --godot "C:\path\to\Godot_v4.8-stable_win64_console.exe"
```

Before the first run after adding/changing `.obj`/`.mtl`/scripts, let Godot
import resources (CI does this; `boot.gd` also retries on launch):

```bash
godot --headless --path . --import --quit
```

Uses Godot headless to run `res://tests/run_tests.gd` (the repo's GDScript test
runner). `dev.py godot-test` discovers `*_test.gd` files and schedules one
dynamic file task per test file across up to `--parallel auto` (capped at 4)
headless Godot processes, passing `--file <res://...>` and a timing JSON path;
it aggregates `SUMMARY passed/failed/total/files` counts plus exit codes; a
missing/failed file task fails the command with an excerpt. Each task gets an
isolated temporary `user://` root via child-process
`APPDATA`/`XDG_DATA_HOME`/`HOME` (Godot 4.8 does not support `--user-data-dir`,
which is intentionally not passed); temp dirs are cleaned up after the run.
`--parallel 1` runs one single Godot process over all selected files (timings
still written); `--verbose` streams passing output; `--timings N` prints the
slowest files/tests from runner timing JSON.
`--filter` pre-filters files to matching `file::test` names and passes the
filter to the runner. Direct runner form remains available:

```bash
godot --headless --path . --script res://tests/run_tests.gd -- --shard-index 0 --shard-count 2
```

Set `GODOT_BIN` or pass `--godot` if Godot is not on `PATH`.
Generated `.import` and `.uid` files are ignored, not committed.

## Mission Flow Checks (Data-Driven Runtime/Loading/Result Wiring)

```bash
# Focused flow seam tests (WW1 era profile + synthetic second-era fixture)
python tools/dev.py godot-test
$env:GODOT_BIN --headless --path . --script res://tests/run_tests.gd -- --filter mission_flow_test
$env:GODOT_BIN --headless --path . --script res://tests/run_tests.gd -- --filter loading_screen_test

# Headless end-to-end probe: contract -> mission_flow host -> real trench runtime
# -> _finish_mission result -> GameState progression/permadeath/journal -> Results
& $env:GODOT_BIN --headless --path . --script res://lookdev/trench_runtime/mission_flow_probe.gd

# Existing direct isolated trench runtime probes (CLI args remain supported)
& $env:GODOT_BIN --headless --path . --script res://lookdev/trench_runtime/mission_smoke_probe.gd -- --out=<temp>\smoke.json
& $env:GODOT_BIN --headless --path . --script res://lookdev/trench_runtime/mission_gameplay_probe.gd -- --out=<temp>\gameplay.json
& $env:GODOT_BIN --headless --path . --script res://lookdev/trench_runtime/mission_soak_probe.gd -- --out=<temp>\soak.json --seconds=60
```

Normal solo flow resolves its runtime from `game/data/era_profiles.json`
(`EraRegistry` runtime kind/scene map + `flow_scene`) and mission data; active
multi-player sessions use the profile's `legacy_fallback_scene` (`mission.tscn`)
until WW1 co-op replication lands. Run `python
tools/ww1_art/verify_pocket.py` / `verify_terrain.py` and
`tools/ww1_audio/validate_audio_manifest.py` for the WW1 asset validators used
by the profile loading plan.

## ENet 2-Instance Smoke (Manual/Automated, Godot 4.8)

```bash
python tools/dev.py net-smoke
python tools/dev.py net-smoke --launch
python tools/dev.py net-smoke --auto
python tools/dev.py net-smoke --auto --mode mission
```

Prints (or launches) two local Godot instances with separate isolated child
`user://` env roots (`APPDATA`/`XDG_DATA_HOME`/`HOME`) for a manual host/client
ENet smoke test.
`--auto` runs a headless automated host/client connect+lock+start smoke (real
ENet) and fails on missing `NET_SMOKE PASS`.
`--auto --mode mission` also loads the legacy co-op mission scene directly
(the `net_smoke_driver` path; WW1 co-op mission replication is still
pending), completes objectives, extracts, and expects a mission result.
See `docs/context/NET_SMOKE.md` for the checklist.

Status:
- Both automated ENet smoke modes run in CI (`net-smoke` job), alongside the
  GDScript test suite (`godot-tests` job).
- Real 2-PC LAN validation is still manual and pending; see
  `docs/context/NET_SMOKE.md` for current limits.
