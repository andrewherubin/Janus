# AGENTS.md - Rules for Coding Agents

This is the canonical contract for any human or AI agent changing this repo.
Read it fully before editing. If instructions conflict, the stricter rule wins.

## Read First

1. `README.md` - project scope and current entry points
2. `docs/context/CURRENT_STATE.md` - what is actually implemented vs planned
3. `docs/context/INVARIANTS.md` - unbreakable game rules
4. `docs/ARCHITECTURE.md` - module boundaries and dependency direction
5. `docs/context/COMMANDS.md` - exact local and CI commands
6. `docs/context/STATE_OWNERSHIP.md` and `docs/context/CHANGE_MAP.md`

## Truthful Implementation Status

- **Implemented and tested:** pure-Python rules/core, content loaders, local
  save/logging services, app screen state machine, deterministic in-process
  multiplayer session rules, pytest suites, the deterministic harness, and the
  branch-coverage gate (>= 95% over `game/src`).
- **Not implemented:** Godot scenes/project file, GDScript UI, FPS controller,
  combat rendering, actual ENet/socket transport, autoloads, runtime flags,
  debug overlay, JSON Schema files, Godot/GDScript coverage tooling.
- `game/src/ui/`, `game/world/`, `game/project.godot`, and `game/main.godot` are
  intentionally absent. Do not add documentation or stubs with `.gd`/`.godot`
  extensions to simulate implementation.
- Never describe a milestone as complete in docs/PRs unless the code exists and
  the relevant tests pass.

## Repository Map

```
game/src/core/              pure deterministic rules (stdlib only)
game/src/content/           JSON content loaders/validators (stdlib only)
game/src/platform_services/ local save + logging (stdlib only)
game/src/net/               pure-Python session state machine (stdlib only)
game/src/app/               screen flow state machine
game/data/                  validated JSON content
game/tests/unit/            isolated unit tests
game/tests/integration/     cross-module tests using real files via tmp_path
game/tests/harness/         deterministic multiplayer scenario harness
tools/                      dev CLI, content validator, architecture guardrails
docs/                       design, ADRs, and required context files
```

## Non-Negotiable Conventions

### Behaviour and architecture
- Follow `docs/context/INVARIANTS.md`: permadeath, no regeneration,
  host-authoritative state, friendly fire disabled, local saves only, $0
  recurring cost.
- `core` may import only stdlib + `core`. `content`, `platform_services` may
  import only stdlib. `net` may import stdlib + `core`. `app` may compose
  internal layers. Do not add third-party runtime dependencies.
- Do not create packages that shadow Python stdlib modules (e.g. `platform`).
- All core rules must stay deterministic and engine-independent. Inject/seed RNG.
- No placeholder production functions/classes (`pass`, `...`,
  `NotImplementedError`). Implement the behaviour or keep the change on an
  unmerged branch.
- No Markdown prose in `.py`, `.gd`, `.json`, or other code/data files. Design
  documents belong in `.md` files under `docs/`.

### Style
- Python 3.13+, `from __future__ import annotations`, type hints on public APIs.
- Prefer dataclasses and small pure functions.
- Core/library code logs through `platform_services.logging.Log`, not `print`.
  CLI entry points (`tools/dev.py`, harness) may use `print` for output.
- JSON files are UTF-8, LF line endings, valid JSON.
- Keep edits scoped; do not rewrite unrelated files or docs.

### Tests
- Every behaviour change needs unit/integration tests; every bug fix needs a
  regression test.
- Tests must be deterministic: seeded `random.Random`, fake time if needed, no
  sleeps, no real network, no dependency on a Godot install.
- Use `tmp_path` for save tests; never write into the repo during tests.
- Content changes must still pass `python tools/dev.py verify`.
- Coverage gate: `python tools/dev.py coverage` measures branch coverage over
  `game/src` using `.coveragerc` and fails below **95%**. New behaviour needs
  tests that keep the gate green; never lower `fail_under` to make a PR pass.

## Required Workflow

1. `git status` and read current context; do not build on uncommitted changes
   you did not inspect.
2. Implement the smallest complete, functional slice.
3. Add/update tests, including enough coverage for new branches.
4. Update context docs affected by the change, at minimum
   `docs/context/CURRENT_STATE.md` and `docs/context/CHANGE_MAP.md` when
   features/structure change.
5. If the change affects user-facing install/play/update flow, visuals shown on the web/download page, or public project status, update GitHub Pages / site artifacts in the same PR when relevant (`site/index.html`, `site/Janus-Setup.exe`, icons/assets, README links). Keep the Pages/download experience truthful.
6. Run locally and require exit code 0:
   ```bash
   python tools/dev.py verify
   python tools/dev.py test
   python tools/dev.py coverage
   python game/tests/harness/test_multiplayer.py
   ```
7. Commit with sign-off (`git commit --signoff`), open/use a PR, and wait for
   required check `ci-required` to pass. Do not bypass branch protection.

## Definition of Done (Do Not Merge Unless All Are True)

- [ ] Behaviour matches a design doc or explicit decision; no undocumented scope.
- [ ] Code is implemented, not stubbed or doc-only, and follows layer rules.
- [ ] Tests cover new behaviour and regression cases; all tests pass.
- [ ] `python tools/dev.py verify` passes (compile, guardrails, content).
- [ ] `python tools/dev.py test` passes.
- [ ] `python tools/dev.py coverage` passes (branch coverage >= 95% on `game/src`).
- [ ] Multiplayer harness scenarios pass when net/session logic is touched.
- [ ] `CURRENT_STATE.md` and `CHANGE_MAP.md` reflect reality.
- [ ] No secrets, telemetry, paid services, cloud storage, or new runtime deps.
- [ ] CI required check `ci-required` is green on GitHub (includes `coverage`).

If a task is partial, leave it unmerged or clearly behind a documented
"not implemented" status; never present plans as finished work.
