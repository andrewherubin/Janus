# Save System - Local Persistence

**Status:** Partially implemented - pure-Python local save system exists in
`game/src/platform_services/save.py`; Godot autoload bridge pending

## Implemented

Save directory is `JANUS_SAVE_DIR` or `~/.janus` (override via optional
`save_dir` argument; tests use `tmp_path`).

Files:
- `save.json` - profile/settings/journal payload
- `journal.json` - optional deployment journal list
- `save.bak.<timestamp>` - rotated backup when a save changes

Functions:
- `default_profile()` - schema version 2 with `profile` (id, version, era_pref,
  roster), `deployment_journal`, `settings`
- `validate_profile(data)` - requires top-level `version`, `profile`,
  `deployment_journal`, `settings`; `profile` must be a dict
- `get_profile(save_dir=None)` - returns default if no file; raises
  `CorruptedSaveError` on invalid JSON or `SchemaMismatchError` on invalid shape
- `save_profile(profile, save_dir=None)` - validates, writes `save.json.tmp`,
  copies existing differing save to timestamped backup, atomically replaces
  `save.json`
- `get_deployment_journal` / `save_deployment_journal` - list read/write for
  `journal.json`
- `recover_from_backup(save_dir=None)` - returns newest valid backup profile or
  `None`
- `checksum(data)` - SHA-256 of canonical sorted JSON

## Tests

`game/tests/integration/core/test_paper_loop.py` (round trip, default profile)
and `game/tests/integration/core/test_ui_integration.py` (backup rotation,
corrupted JSON, schema mismatch).

## Planned (Not Implemented)

- Version migrations beyond v2
- Wired startup recovery and journal crash-recovery workflow
- Godot `SaveStore` autoload bridge
- JSON Schema files (validation is currently inline in Python)
