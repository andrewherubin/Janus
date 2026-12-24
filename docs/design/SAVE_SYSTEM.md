# Save System — Janus

**Status:** Implemented (M1)  
**Date:** 2026-12-24

## Overview

The `SaveStore` autoload handles persistent player data with **atomic writes**, backup management, schema migrations, and crash recovery. It has minimal Godot dependencies—primarily file I/O via `OS`.

## Save Format

### Structure

```json
{
  "profile": {
    "id": "str:UUID-like",        // Opaque identifier
    "version": int,               // Schema version for migrations
    "era_pref": "wwii",          // Player's preferred era
    "roster": [                   // Max 3 mercenaries per player
      {
        "uuid": "str:merc_id",
        "class": "vanguard|marksman|support|specialist",
        "xp": int,
        "level": int,
        "equipment": [...]        // Loadout lock-in state
      }
    ],
  },
  "deployment_journal": {         // Transaction log for recovery
    "entries": [
      {
        "id": "deployment_id",
        "revision": int,          // Save schema version at time of write
        "type": "COMMITTED|ABORTED|EXTRACTED|LOST",
        "timestamp": "iso8601",
        "state_before": {...},     // For ABORTED recovery
        "mercs_removed": []        // List of merc IDs (if host lost)
      }
    ]
  },
  "settings": {                   // Runtime flags, UI prefs
    "difficulty": "normal",
    "sound_enabled": true
  }
}
```

### Atomic Write Protocol

1. **Write to temp file:** `user://save.json.tmp` in same directory
2. **Validate JSON Schema** against `schemas/save_schema.json`
3. **Compare checksum** with existing save (SHA-256 of canonical JSON)
4. **Replace atomically:** Move temp → original; backup old if different
5. **Log event:** `save.write`, `save.replaced`, or `save.fault_detected`

### Backup & Recovery

- **Automated backups:** `.bak` files created before each write (if different)
- **Startup recovery:** Check for corrupted save; attempt to restore from latest backup
- **Journal entries:** Every deployment transition logs with idempotency key

## Deployment Journal

| Type | Description | Default Behavior |
|------|-------------|------------------|
| `COMMITTED` | Host selected contract, lock-in complete | **ABORTED** if unresolved (restore pre-deployment state) |
| `EXTRACTED` | Merc successfully extracted | Irreversible; keep rewards |
| `LOST` | Deployment failed after extraction | Irreversible; no rewards |

### Crash Recovery Workflow

1. On startup, read `deployment_journal`
2. Find latest `COMMITTED` or `ABORTED` entry with unresolved deployment
3. If found: **Restore pre-deployment state** (no rewards) per ADR-0005 default
4. Log `save.recovered_from_backup` with journal ID

## Schema Migrations

- **Versioned schemas:** Each JSON file has implicit version via content rules
- **Migration fixtures:** Fixtures in `data/fixtures/` for schema bumps
- **Safe migrations:** Validate roundtrip; rollback if invalid
- **Log migration:** `content.migration_applied` with old/new versions

## Platform Support

- **Windows:** `user://` equivalent (appdata/local)
- **Linux:** `~/.janus/` or app-specific config dir
- **Cross-platform:** Path resolution via `OS.get_user_data_dir()`

## Tests & Guardrails

Tests assert:
- Atomic write succeeds on first attempt
- Backup created before replacement when content differs
- Corrupted save detected and recovery from backup works
- Schema migration applies without data loss
- Deployment journal entries have correct idempotency keys
- Journal crash at every transition (fault injection test)

---

*Generated from project plan at `C:\Users\Andrew\.opencode\plan\game-project-plan.md`*
