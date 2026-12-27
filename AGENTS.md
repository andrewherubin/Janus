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
7. `docs/V1_AUDIT.md` and `docs/V1_BACKLOG.md` - current V1 gap audit and prioritized backlog

## Truthful Implementation Status

- **Implemented and tested:** pure-Python rules/core, content loaders, local
  save/logging services, app screen state machine, deterministic in-process
  multiplayer session rules, pytest suites, the deterministic harness, and the
  branch-coverage gate (>= 95% over `game/src`); plus the runnable Godot 4.8
  project, menu loop, playable 3D mission loop on a shared 2 km historically inspired
  battlefield with four large POIs, imported/generated 3D models and CC0 PBR assets, real ENet LAN
  session flow, GDScript test suite, ENet smoke, hidden-window updater/relaunch,
  versioned release build/verify + checksum/manifest-verified
  installer/updater flow with backup/rollback, local QA/save diagnostics helper
  (`tools/playtest_check.py`), first-run Field Manual/contextual help + Profile
  / Saves & Diagnostics, combat fire modes/reserve reloads + progressive enemy
  discovery, fireteam coordination, local role/cover/suppression AI and stable
  rigged weapon grip/arm IK, and a locally generated audio pass (buses/pools/ambient/music/
  cues + persisted volume/FOV/invert-Y/fullscreen/VSync/high-contrast/reduced-
  motion/subtitles/keybinding settings), and truthful playtest/release docs.
- **Not implemented (yet):** full ENet gameplay replication/reconnect,
  NavMesh/pathfinding squad route planning, authored enemy combat animation clips,
  matchmaking, equipment/inventory economy,
  full player-side incoming armor/downed threshold parity,
  resolution/quality/UI-scale/subtitle-style/full-axis
  settings depth, recorded foley/voice-over audio and manual listening QA,
  separate 3D training range, runtime flags, debug overlay, JSON Schema files,
  and GDScript/Godot coverage tooling. See `docs/KNOWN_ISSUES.md` and
  `docs/V1_BACKLOG.md` for current status.
- `game/src/ui/`, `game/src/rules/`, `game/assets/models/`, and
  `project.godot` contain real implemented files. Do not replace real
  `.gd` files with stubs or documentation to simulate implementation.
- Never describe a milestone as complete in docs/PRs unless the code exists and
  the relevant tests pass.

## Repository Map

```
game/src/core/              pure deterministic rules (stdlib only)
game/src/content/           JSON content loaders/validators (stdlib only)
game/src/platform_services/ local save + logging (stdlib only)
game/src/net/               pure-Python session state machine (stdlib only) + Godot ENet session wrapper
game/src/app/               screen flow model + Godot runtime services/scenes
game/src/ui/                 Godot scenes/scripts (Boot, Hub, Armory, Lobby, Mission, Results, Settings)
game/src/rules/             GDScript rules/data classes for the Godot runtime
game/assets/models/         Generated 54-model OBJ + MTL 3D asset set
game/assets/environment/    Committed CC0 PBR environment textures/models
game/assets/characters/     Committed CC0 rigged character GLBs
game/assets/audio/          Generated diagnostic WAV SFX/music/ambience
project.godot               Godot 4.8 project root (main scene: Boot)
game/data/                  validated JSON content (eras, weapons, enemies, maps, missions)
game/tests/unit/            isolated unit tests
game/tests/integration/     cross-module tests using real files via tmp_path
game/tests/harness/         deterministic multiplayer scenario harness
tools/                      dev CLI, validators, asset generators, release builder, QA helper, installer source
site/                       GitHub Pages download page + rebuilt Janus-Setup.exe
docs/                       design, ADRs, playtest/known-issues/release docs, required context files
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
- Python tests must be deterministic: seeded `random.Random`, fake time if
  needed, no sleeps, no real network, no dependency on a Godot install.
- GDScript tests and net-smoke require a local Godot 4.8 install or the
  `GODOT_BIN` / `--godot` override; CI downloads pinned Godot 4.8.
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
- [ ] Godot GDScript tests pass when Godot code/tests change.
- [ ] Real headless ENet smoke (lobby and mission) passes when net code changes.
- [ ] `CURRENT_STATE.md` and `CHANGE_MAP.md` reflect reality.
- [ ] No secrets, telemetry, paid services, cloud storage, or new runtime deps.
- [ ] CI required check `ci-required` is green on GitHub (includes `coverage`).

If a task is partial, leave it unmerged or clearly behind a documented
"not implemented" status; never present plans as finished work.
