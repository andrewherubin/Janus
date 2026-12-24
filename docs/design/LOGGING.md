# Logging Service — Janus

**Status:** Implemented (M1)  
**Date:** 2026-12-24

## Overview

The `Log` service is a thin autoload that provides structured JSON logging with levels, categories, file rotation, and optional engine bridge. It has **no Godot dependencies** in its core logic—only platform I/O via `OS`.

## API Design

### Levels

```
TRACE  # Packet/detail per-event (sampled in release)
DEBUG  # Development detail
INFO   # Lifecycle/state transitions (default)
WARN   # Recoverable anomaly, rejected input
ERROR  # Operation failed
FATAL  # Unrecoverable startup/save failure
```

### Categories (constants)

```gdscript
enum LogCat:
    CORE_ROSTER = "core.roster"
    CONTRACTS = "core.contracts"
    MISSIONS = "missions"
    COMBAT = "combat"
    SAVE = "save"
    CONTENT = "content"
    NET = "net"
    PARTY = "party"
    UI = "ui"
    AUDIO = "audio"
    PERF = "perf"
    MAIN = "main"
    ENGINE = "engine"  # Captured via engine.Logger bridge
```

### Context Fields

Every log entry includes:
- **Timestamp:** UTC ISO-8601 + monotonic ms
- **Level:** One of the levels above
- **Category:** `LogCat` constant
- **Event name:** Domain + past-tense fact (e.g., `profile.saved`)
- **Fields:** Key-value pairs (string, int, bool)
- **Global context:** Build version, git SHA, session ID, role (`host`/`client`/`solo`), peer ID, deployment ID/contract ID when applicable

### Usage Pattern

```gdscript
# Basic usage
Log.info(LogCat.SAVE, "profile.saved", {
    "revision": 42,
    "bytes": 8192,
})

# Scoped context
Log.scope("deployment", deployment_id)
Log.info(LogCat.MISSIONS, "objective.completed", {
    "id": "obj_03",
    "faction": "Germans",
})

# Error helpers (logged once per error state)
Log.failed_save("corrupted_profile")
Log.connection_error("peer_timeout")
```

### Engine Logger Bridge

The `Log` autoload registers a `Logger` via `OS.add_logger()` to capture engine errors/warnings into the same JSONL stream with category `ENGINE`. The bridge is **thread-safe**: it enqueues into a mutex-protected buffer and drains on the main thread. Never call `push_error()` directly from callbacks.

## Sinks & Files

### File Format

Logs are written as **JSON Lines** (one JSON object per line) to:
```
user://logs/session-<UTC timestamp>-<pid>.jsonl
```

Example entry:
```jsonline
{"timestamp":"2026-12-24T10:32:15.789Z","level":"INFO","category":"save","event":"profile.saved","fields":{"revision":42},"context":{"build":"v0.1.0","session":"sess_a1b2"}}
```

### Rotation/Retention

- **Cap:** 5 MB per file, rotate when exceeded
- **Keep:** Most recent N files (default 10) or total budget (50 MB), delete oldest at startup
- **Flush triggers:** WARN+ level, key state transitions (`profile.saved`, `deployment.committed`), periodic timer

### Console & Debug Overlay

- **Console sink:** Human-readable format for editor/CLI use
- **Ring buffer:** Last ~1000 entries for debug overlay (F3 toggle)
- **Release mode:** Only WARN+ levels, sampled repetitive logs

## Runtime Controls

### Project Settings + CLI Flags

```bash
--log-level=WARN      # Default in release; INFO in debug
--log-cats=net,save   # Comma-separated categories to log
--log-json            # Force JSON output (default: auto)
--log-file=/tmp/logs.jsonl
--fixed-fps=60        # Fixed FPS for benchmarks
```

### Debug Overlay (F3 toggle)

When enabled (disabled in release unless flag):
- FPS, frame ms, host tick ms
- Active NPCs, peer count, bandwidth
- Session ID, deployment ID

## Tests & Guardrails

Tests assert:
- Domain events via `MemorySink` (`Log.info()` returns structured data to caller)
- No forbidden data in logs (no full save payloads by default)
- Rotation/rotation threshold respected (file size cap)
- JSON format valid, redaction configured keys (`profile_data`)
- Engine bridge thread-safety (no recursion)

---

*Generated from project plan at `C:\Users\Andrew\.opencode\plan\game-project-plan.md`*
