# Commands — Janus Development Environment

**Status:** Phase 0 (tooling verification in progress)  
**Last updated:** 2026-12-24

## Prerequisites

### 1. Python 3.13+ with venv

```bash
python --version  # Must be 3.13.x or later

# Create and activate virtual environment
python -m venv .venv
.venv\Scripts\activate  # Windows
# or: source .venv/bin/activate  # Linux/Mac
```

### 2. Godot 4.8-stable (headless capable)

Located at `C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe`  
**Not on PATH** — use full path or add to PATH manually.

Verify:
```bash
"C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe" --version
# Should output "4.8-stable" (not 4.7.x)
```

### 3. Git and GitHub CLI

```bash
git --version
gh --version
```

## Local Development Commands

### Verify local tooling and static checks

```bash
python tools\dev.py verify
```

Runs:
- `gdformat --check` (GDScript formatting)
- `gdlint` (linting)
- Architecture import check (`tools/check_architecture.py`)
- Content schema validation (`tools/validate_content.py`)
- No `print` enforcement
- Docs link/status checks

### Run unit and integration tests

```bash
python tools\dev.py test
```

Equivalent to CI: `unit-integration` job in `.github/workflows/ci.yml`

### Run multiplayer scenarios (2 clients)

```bash
python tools\dev.py test-multiplayer --clients 2
```

### Run coverage assessment (requires display, Phase 0 only)

```bash
python tools\dev.py coverage
```

**Note:** Coverage runs need display (no `--headless`). Use `xvfb` on Linux CI.

### Start Godot in headless mode

```bash
"C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe" --headless --path game
```

Run a test scenario:
```bash
"C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe" --headless --path game --scenario stub_mission
```

### Run Godot in editor mode

```bash
"C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe" --path game
```

## Runtime Flags (Phase 0+)

| Flag | Default | Description |
|------|---------|-------------|
| `--log-level` | `WARN` in release, `INFO` in debug | Log level: `TRACE`, `DEBUG`, `INFO`, `WARN`, `ERROR`, `FATAL` |
| `--log-cats` | all | Comma-separated categories to log (e.g., `net,save`) |
| `--log-json` | false | Write logs as JSON Lines to file |
| `--log-file` | `user://logs/session-<timestamp>-<pid>.jsonl` | Log file path |
| `--fixed-fps` | auto | Fixed target FPS for benchmarks (e.g., `60`) |

## Debug Overlay

Toggle with F3 (disabled in release unless enabled by flag):
- FPS, frame time, host tick
- Active NPCs, peer count
- Bandwidth, memory usage
- Session ID, deployment ID

## CI vs Local Parity

All CI jobs have local equivalents:

| CI Job | Local Command |
|--------|---------------|
| `static` | `python tools\dev.py verify` |
| `unit-integration` | `python tools\dev.py test` |
| `multiplayer` | `python tools\dev.py test-multiplayer --clients 2` |
| `coverage` | `python tools\dev.py coverage` (requires display) |

**Never run untrusted PRs on CI.** Only merge to main with your approval.

## Troubleshooting

### "gdformat not found"
- gdtoolkit needs Python venv: `.venv\Scripts\activate` then `gdformat --check`

### Godot binary not found
- Use full path: `"C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe"`
- Or add to PATH and verify with `godot --version`

### CI failing locally but passing
- Ensure `.venv` is activated
- Verify `GODOT_BIN` environment variable (see `.env.example`)
- Check `.gitattributes` LF line endings match

---

*Generated from project plan at `C:\Users\Andrew\.opencode\plan\game-project-plan.md`*
