# Logging Service

**Status:** Partially implemented - pure-Python structured logging helper exists
in `game/src/platform_services/logging.py`; Godot runtime uses local
`print`/`push_warning`/`push_error` and local updater status files rather than
this Python helper. Local diagnostics/log paths are documented in
`docs/PLAYTEST.md`; no telemetry/network logging exists.

## Implemented (`Log` class)

- Levels: `TRACE(0)`, `DEBUG(1)`, `INFO(2)`, `WARN(3)`, `ERROR(4)`, `FATAL(5)`
- `Log.configure(level="INFO", path=None)` sets threshold and optional JSONL file
- `Log.debug/info/warn/error/fatal(category, event, fields=None)` build a
  structured entry with UTC timestamp, level, category, event, fields
- Entries at/above configured level are appended as JSON lines to the configured
  file; all calls return the entry dict for testing/use
- No telemetry/network; local output only

## Tests

`game/tests/unit/platform_services/test_logging.py` covers level configuration,
unknown-level fallback, threshold filtering, JSONL file output, append behaviour,
and all level shortcuts. Tests mutate class-level logger config, so the test
module resets `Log.configure("INFO", None)` around each test.

## Planned (Not Implemented)

- Godot `Log` autoload bridge and engine log redirection
- Log categories/constants and log rotation policy at runtime
- Runtime flag parsing (`--log-level`, `--log-json`, etc.)
