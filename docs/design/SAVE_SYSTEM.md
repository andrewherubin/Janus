# Save System - Local Persistence

**Status:** Implemented for local Python save service
(`game/src/platform_services/save.py`) and Godot client
(`game/src/app/save_service.gd`, `user://save.json` + `journal.json` +
`save.json.bak.*` with automatic backup recovery). Schema **v3** is the WW1
hard-reset profile schema. No accounts/cloud/telemetry. Local
inspection/backup/recovery CLI: `python tools/playtest_check.py save`; see
`docs/PLAYTEST.md`/`docs/KNOWN_ISSUES.md`.

## Implemented

Save directory is `JANUS_SAVE_DIR` or `~/.janus` (override via optional
`save_dir` argument; tests use `tmp_path`).

Files:
- `save.json` - v3 profile/settings/journal payload
- `journal.json` - optional deployment journal list (local only)
- `save.bak.<timestamp>` (Godot `save.json.bak.<timestamp>`) - rotated backup
  when a v3 save changes

Schema v3:
- top-level `version = 3`, `profile.version = 3`,
  `profile.era_pref = "ww1"`, nested `profile` with `id`, `roster` list,
  `player_xp` >= 0, `player_level` >= 1, plus `deployment_journal` and
  `settings` objects.
- `default_profile()` creates a fresh v3 WW1 profile (roster empty, player XP 0,
  level 1, default settings). GameState then creates the starter mercenary on a
  fresh profile.
- `validate_profile(data)` enforces the v3 shape/version/era/field types;
  legacy v2 or malformed shapes are rejected for saving/backup recovery.

Hard reset on WW1 activation (Gate 0 decision):
- `get_profile()` / Godot `load_profile()` detect an existing valid-shaped
  legacy v2 save (`version` or `profile.version` < 3) and perform a **hard
  reset**: remove the v2 `save.json`, temp files, all legacy backups and the
  deployment journal, write a fresh v3 default profile, and return it. No WW2
  roster/XP/identity/settings are carried over; settings reset to v3 defaults.
  Godot reports load status source `hard_reset_v2`.
- Saving a v3 profile over a v2 save clears old v2 backups instead of keeping
  them. Backup recovery only accepts valid v3 backups; v2/invalid backups are
  skipped.
- Corrupt JSON still raises `CorruptedSaveError` in Python and triggers
  backup/default fallback in Godot; invalid v3 shape raises/falls back.

Functions (Python):
- `default_profile()`
- `validate_profile(data)`
- `get_profile(save_dir=None)` - default if no file, hard reset on v2,
  `CorruptedSaveError` on invalid JSON, `SchemaMismatchError` on invalid v3
- `save_profile(profile, save_dir=None)` - validates v3, writes `save.tmp`,
  copies existing differing v3 save to timestamped backup, atomically replaces
  `save.json`
- `get_deployment_journal` / `save_deployment_journal` - local journal list
- `recover_from_backup(save_dir=None)` - newest valid v3 backup or `None`
- `checksum(data)` - SHA-256 of canonical sorted JSON

GameState keeps optional runtime fields (`last_reward_summary`,
`mission_reward_claimed`, `onboarding`, etc.) alongside the v3 profile and
`ProgressionRules.normalize_player_progress` sanitizes corrupt stored fields.
Diagnostics export and journals remain local-only; no uploads/telemetry.

## Tests

`game/tests/integration/platform_services/test_save_service.py`,
`test_mercenary_persistence.py`,
`game/tests/integration/core/test_ui_integration.py`,
`game/tests/integration/core/test_paper_loop.py`,
`game/tests/unit/tools/test_playtest_check.py`;
GDScript `tests/unit/save_service_test.gd`, `game_state_test.gd`,
`profile_diagnostics_test.gd`, `loading_screen_test.gd`.

## Planned (Not Implemented)

- Version migrations beyond v2->v3 hard reset (future schemas)
- Wired startup recovery and journal crash-recovery workflow beyond current
  load/backup fallback
- Godot `SaveStore` autoload bridge
- JSON Schema files (validation is currently inline in Python/GDScript)
