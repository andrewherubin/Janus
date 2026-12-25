# Janus First Playtest (Windows)

## Install (single EXE)

1. Run `site/Janus-Setup.exe` (Janus Playtest Setup).
2. Choose install location (default: `%LOCALAPPDATA%\Janus\game`).
3. The installer downloads game files and Godot 4.8 (if needed).
4. Launch using the **Janus Playtest** desktop shortcut (or `Play Janus.cmd` in install folder).

## What to test

- Boot -> Hub -> Armory -> Deploy/Mission -> Results -> Hub.
- Recruit/roster/save persistence (close and relaunch).
- Mission objectives: secure, upload, eliminate, extract.
- Fail/abort cases.
- Optional co-op (LAN, 2 players): Host/Join in Lobby, lock in, start mission.

## Known limitations (playtest skeleton)

- Early 3D mission skeleton (basic movement/shooting/enemy contact damage).
- Limited content (2 WWII missions).
- Co-op is ENet LAN skeleton (no matchmaking/reconnect/full replication).
- No SFX/music/polish/tutorial.

## Bug reports

Please include:
- What you did
- What happened / expected
- Screenshot/video if possible
- `user://` logs/save location (`%APPDATA%\Godot\app_userdata\Janus`)
