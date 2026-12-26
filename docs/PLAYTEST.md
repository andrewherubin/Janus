# Janus Install (Windows)

## Install (single EXE)

1. Run `site/Janus-Setup.exe` (Janus Setup).
2. Choose install location (default: `%LOCALAPPDATA%\Janus\game`).
3. The installer downloads game files and Godot 4.8 (if needed).
4. Launch using the **Janus** desktop shortcut (or `Play Janus.cmd` in the install folder). The shortcut hands off to a hidden detached launcher, so no console/PowerShell window remains attached to the game; closing any unrelated terminal must not close Janus.
5. On the boot screen, use **Check for Updates** first; **Update & Restart** is
   enabled only when an update is found, and the game relaunches automatically
   after updating.

## What to test

- Branding: boot screen and Hub show the new Janus emblem; the Windows taskbar/window icon, desktop shortcut, and installer EXE show the matching gold double-face icon. Updates copy the icon to a content-hashed path and notify the shell so Windows cache cannot revert the desktop shortcut to an older emblem.
- Boot -> Hub -> Armory -> Deploy/Mission -> Results -> Hub.
- Boot updater: Check for Updates reports update status (no PowerShell/console
  window visible while checking); Update & Restart stays disabled until an
  update is found; during update, the boot progress bar advances through
  fetching/downloading/extracting/applying/importing with stage text (and MB
  progress during zip download); after updating the game relaunches
  automatically with no console window left open. Also verify from an install
  path with spaces and non-ASCII characters if possible.
- Recruit/roster/save persistence (close and relaunch).
- Movement feel: WASD ground acceleration/deceleration and crisp stops (no ice/slide drift),
  Shift sprint while moving forward, reduced speed while strafing/backpedaling, stable
  flat-ground/outer-bounds collisions, and subtle speed-scaled camera bob/landing dip that
  does not fight ADS/recoil or mouse pitch/FOV.
- Crouch (hold Ctrl or C): smooth camera/collision drop, ~56% move speed, `CROUCH` stance
  label appears, standing under a low ceiling stays crouched until headroom clears,
  pause/briefing and death/respawn transitions restore stance cleanly; `SPRINT` appears while
  sprinting; briefing controls text lists both bindings.
- Mission objectives in sequence: capture, eliminate, extract; hold E to interact.
- Downed/bleed-out/revive, fail/abort cases, permadeath and results flow.
- Imported 3D visuals: player/ally/enemy models, view/world weapons, props,
  objective/extraction landmarks, muzzle flash, reload/casings, hit FX.
- Optional co-op (LAN, 2 PCs): Host/Join in Lobby, lock in, start mission,
  objective/extract/fail sync, disconnect handling.

## Known limitations (early build)

- Playable content is the WWII mission set (3 contracts); other eras have data
  but no playable missions yet.
- Co-op is real ENet LAN (no matchmaking/reconnect/full gameplay replication).
  Automated headless ENet smoke passes; manual 2-PC LAN validation is pending.
- Enemy AI is basic (chase/strafe/ranged/contact); no pathfinding/cover/squad tactics.
- Character/weapon animation and environment polish are ongoing.
- No audio/music/SFX or tutorial.
- Updater hidden launch/status/timeout logic is covered by automated tests and
  local marker/fixture probes; a full self-update + auto-relaunch against a real
  installed copy still requires manual verification.

## Bug reports

Please include:
- What you did
- What happened / expected
- Screenshot/video if possible
- `user://` logs/save location (`%APPDATA%\Godot\app_userdata\Janus`)
