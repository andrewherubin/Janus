# Save System - Local Persistence

**Status:** Implemented for local Python save service (`game/src/platform_services/save.py`) and Godot client (`game/src/app/save_service.gd`, `user://save.json` + `journal.json` + `save.json.bak.*` with automatic backup recovery). No accounts/cloud/telemetry; profile-management UI remains a known gap (V1-068). Local inspection/backup/recovery CLI: `python tools/playtest_check.py save`; see `docs/PLAYTEST.md`/`docs/KNOWN_ISSUES.md`.

## Implemented

Save directory is `JANUS_SAVE_DIR` or `~/.janus` (override via optional
`save_dir` argument; tests use `tmp_path`).

Files:
- `save.json` - profile/settings/journal payload
- `journal.json` - optional deployment journal list
- `save.bak.<timestamp>` - rotated backup when a save changes

Functions:
- `default_profile()` - schema version 2 with `profile` (id, version, era_pref,
  roster, player_xp=0, player_level=1), `deployment_journal`, `settings`;
  legacy saves without player fields still validate. Runtime profile JSON may
  also carry optional top-level `last_reward_summary` and
  `mission_reward_claimed` (Godot `GameState`); `normalize_player_progress`
  migrates legacy `player_level`-only saves and sanitizes corrupt player fields
  without a schema bump.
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
