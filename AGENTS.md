# AGENTS.md - Janus Agent Contract

Canonical contract for any human or AI agent changing this repo. Read fully before editing. If instructions conflict, the stricter rule wins.

## Purpose
- Janus is a co-op historical mercenary shooter (early playtest, not feature-complete V1): Godot 4.8 client + pure-Python deterministic rules core.
- Pillars: local-only saves, host-authoritative multiplayer, $0 recurring cost, permadeath/progression-loss rules (see invariants).

## Stack
- Python 3.13+ (stdlib-only for `game/src` runtime layers), pytest + coverage.
- Godot 4.8 / GDScript for client, scenes, and runtime rules parity.
- JSON content in `game/data/`; docs/design/context in `docs/`.
- No third-party runtime deps; no paid services/cloud/telemetry/accounts.

## Key Paths
- `game/src/core/` deterministic rules (stdlib only).
- `game/src/content/` JSON loaders/validators; `game/src/platform_services/` local save/logging.
- `game/src/net/` pure-Python session model + Godot ENet wrapper; `game/src/app/` app flow/runtime services.
- `game/src/ui/`, `game/src/rules/`, `project.godot` Godot client/runtime.
- `game/data/` validated content; `game/assets/` models/textures/audio/ww1 assets.
- `game/tests/unit|integration|harness/` Python tests; `tests/` GDScript tests.
- `tools/dev.py` dev CLI; `tools/` validators/generators/release/QA helpers.
- `docs/context/` truth (CURRENT_STATE, INVARIANTS, COMMANDS, STATE_OWNERSHIP, CHANGE_MAP).
- `site/` GitHub Pages download page/artifacts.

## Read First (source of truth)
1. `README.md`
2. `docs/context/CURRENT_STATE.md` (implemented vs planned; do not guess status)
3. `docs/context/INVARIANTS.md`
4. `docs/ARCHITECTURE.md`
5. `docs/context/COMMANDS.md`
6. `docs/context/STATE_OWNERSHIP.md` and `docs/context/CHANGE_MAP.md`
7. `docs/design/MERCENARY_AND_SECTION_WORK.md` and `docs/design/PLAYTEST_ROADMAP.md` (signed-off redesign/roadmap)
8. For WW1/multi-era work load skill `ww1-next-era` and read `docs/design/NEXT_ERA_CARRYOVER.md`, `docs/design/WW1_QUALITY_STANDARDS.md`, `docs/design/WW1_VERTICAL_SLICE.md`, `docs/design/ww1_standards.json`, `docs/design/MULTI_ERA_ARCHITECTURE.md`, `docs/design/MULTI_ERA_DROP_IN_GUIDE.md`, `docs/spikes/`.

## Commands (repo root)
```bash
python tools/dev.py verify      # compileall + arch guardrails + content + standards + WW1 perf budgets
python tools/dev.py quick --changed
python tools/dev.py test --changed
python tools/dev.py coverage    # full Python suite + branch coverage gate (>=95% over game/src)
python game/tests/harness/test_multiplayer.py
python tools/dev.py godot-test  # when Godot code/tests change (needs Godot 4.8 / GODOT_BIN)
python tools/dev.py net-smoke --auto --mode lobby
python tools/dev.py net-smoke --auto --mode mission
```
Use scoped checks during iteration; before merge run `verify` + `coverage` (+ harness; + Godot/net smoke when relevant). Details: `docs/context/COMMANDS.md`, `docs/design/TEST_LOOP_SPEEDUP.md`.

## Rules (non-negotiable)
- Follow invariants (`docs/context/INVARIANTS.md`): permadeath/progression loss, no regeneration, host-authoritative state, friendly fire disabled, local saves only, $0 recurring cost.
- Layer boundaries: `core` stdlib+core only; `content`/`platform_services` stdlib only; `net` stdlib+core; `app` may compose internal layers. No stdlib-shadowing package names. No new runtime deps.
- Deterministic engine-independent core rules; inject/seed RNG. No real network/sleeps/time dependence in Python tests.
- No placeholder production code (`pass`/`...`/`NotImplementedError` stubs). No Markdown prose in `.py`/`.gd`/`.json` code/data files.
- Style: Python 3.13+, `from __future__ import annotations`, type hints on public APIs, dataclasses/small pure functions preferred. Core logs via `platform_services.logging.Log` (CLI/tools may print). JSON UTF-8/LF.
- Tests: every behaviour change needs unit/integration tests; every bug fix needs a regression test. Use `tmp_path` for saves. Keep branch coverage >=95% (`.coveragerc`); do not lower `fail_under`.
- Keep edits scoped. Do not rewrite unrelated files/docs. Do not present plans as finished work.
- Update context docs when behaviour/structure changes (at minimum `docs/context/CURRENT_STATE.md` and `CHANGE_MAP.md` when applicable). Keep GitHub Pages/site artifacts truthful when user-facing install/play/update/public status changes.
- Git: inspect `git status` first; do not disturb unrelated changes; stage only your files; never commit/push main by default; never force-push/rewrite history; commit with sign-off. Wait for required CI `ci-required`.

## Definition of Done
- [ ] Behaviour matches design/explicit decision; no undocumented scope.
- [ ] Code implemented (not stub/doc-only), layer rules respected.
- [ ] Tests cover change/regressions; verify/coverage pass (>=95% branch on `game/src`).
- [ ] Harness/Godot/net smokes pass when relevant.
- [ ] Context docs reflect reality; no secrets/telemetry/paid services/new runtime deps.
- [ ] CI `ci-required` green.
