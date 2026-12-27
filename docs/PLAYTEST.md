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
- New-player onboarding: on a fresh local profile, Boot opens the skippable Field Manual / first-run briefing (company/era framing, move/look/jump/sprint/crouch, shoot + ADS with no permanent reticle dot, reload, hold-E interact/optional defense, downed/revive/no regen, permadeath/roster cap, extraction, pause/help). Verify Back/Next/Skip, Don't show again, arrow/Esc keys, one-click skip, no auto-blocker on every launch after closing, and replay from Boot `Field Manual / Training`, Hub `Field Manual`, and the mission pause `Field Manual / Controls` button; mission pause Esc closes the manual before unpausing.
- Contextual hints: in a mission check the transient feed hints (first controls reminder, low health/no regen, low/empty ammo while not reloading, downed bleed-out/revive, nearby revive, optional defense offer, extraction ready) stay readable/deduped and never appear during briefing or pause.
- Profile / saves & diagnostics: open `Profile / Saves & Diagnostics` from Boot or Hub; confirm absolute local save/journal/backup paths and load/save status messaging; test Save Now, New Profile (archives old save as backup; keeps local settings), Delete Save & Start Fresh (removes save/journal/backups), Restore Latest Backup (including after corrupting the save file), Re-arm First-Run Tutorial, read-only diagnostics, Export Diagnostics (local `user://diagnostics-*.json` path shown; nothing uploaded), and recent journal entries. No cloud/telemetry.
- Narrative consistency: Boot/Hub/Armory/Lobby/Mission briefing/Results/Profile copy reads as the Janus Company (interdimensional mercenary outfit pulling elite operators from their eras, currently contracted into WWII Normandy) with grounded controls/tips.
- Boot -> Hub -> Armory -> Deploy/Mission -> Results -> Hub.
- Results clarity: after completed/partial/failed/all-dead/aborted runs confirm cause + consequence, objective completion/remaining list, surviving roster count, lost mercenary names, and next-step guidance are clear.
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
  terrain/outer-bounds collisions while walking up and down elevation (no falling through
  terrain or sliding through the +-512 m boundary), and distance-driven stride motion with
  subtle fore-aft/lateral weight, accel/decel lean, small strafe roll/shift and turn
  tilt that never delays aim; verify it stops bobbing against walls, in the air, while
  paused/briefing and when dead/downed, and that ADS nearly removes the motion without
  fighting weapon recoil/pitch/FOV.
- Jump (Space): single grounded launch from the floor (and a short ~0.10 s coyote/buffer
  window after leaving a ledge or just before landing), ~0.5 s airtime, no double jump,
  and holding Space does not auto-repeat/bunny-hop. While crouched, jump stands and
  launches only when headroom clears the standing capsule; under a low ceiling it stays
  crouched. Landing restores ground acceleration/crouch/jump without bouncing on slopes
  or terrain relief/embankments; jumping from briefing, pause, or downed/dead does
  nothing (Space that dismisses the briefing does not also jump).
- Crouch (hold Ctrl or C): smooth camera/collision drop, ~56% move speed, `CROUCH` stance
  label appears, standing under a low ceiling stays crouched until headroom clears,
  pause/briefing and death/respawn transitions restore stance cleanly; `SPRINT` appears
  while sprinting; crouch transition also adds a small damped weight settle; briefing
  controls text lists Space jump, Shift sprint and Ctrl/C crouch.
- Mission objectives in sequence: capture, eliminate, extract; hold E to interact.
- Shared 1 km battlefield: four mission sectors (village, hill strongpoint, rail
  depot, woodland farmstead/bridge) on the deterministic elevation heightfield;
  check each contract inserts/plays at a different sector with its own
  elevation/weather/atmosphere, roads/fields/pond/creek/bridge conform to slopes,
  spawns/objectives/extraction/enemies/props sit on terrain, and remote sectors
  stay visible as grounded landmarks until approached and streamed in.
- Downed/bleed-out/revive, fail/abort cases, permadeath and results flow.
- Enter a mission and check grounded gunplay: no HUD aiming dot/crosshair is drawn at
  hip or while aiming; hold RMB to raise each weapon's real metallic iron sights (or
  the marksman scope's magnified circular overlay) centered on screen, hold LMB with
  the machine gun for sustained fire (heavier climb/spread), tap pistols/rifles/shotgun,
  hold RMB ADS for tighter spread/lower recoil, move/crouch (if supported) to compare
  spread bloom; let recoil recover to the original aim. No viewmodel clipping through
  the sight picture; MG carry handle should disappear only during ADS and return.
- Projectile ballistics: verify no weapon deals damage on the trigger frame; bullets travel visibly as streaks and hits/impact FX/event-feed/kill text appear when the round arrives. Check pistol/shotgun rounds drop noticeably more than rifle/MG rounds at long range (aim high for 150 m+ pistol shots; shotgun 8 pellets spread and drop), MG streams sequential rounds, and walls/cover/ground stop projectiles. Each weapon should feel distinct in climb/bias/recovery and spread, and ADS reduces recoil/spread without changing the base mouse look.
- Aim for enemy head, torso, arms and legs: verify headshots kill standard infantry reliably with long guns, limb hits deal less damage, armored sergeants can survive a low-roll headshot, walls/cover stop delayed projectiles, corpses/dead enemies ignore hits, only confirmed impacts flash the brief centered `X` hit marker (rust body / amber headshot), and hit-feed text reflects the zone.
- Imported 3D visuals: player/ally/enemy models, view/world weapons, props,
  objective/extraction landmarks, muzzle flash, reload/casings, hit FX.
- Optional co-op (LAN, 2 PCs): Host/Join in Lobby, lock in, start mission,
  objective/extract/fail sync, disconnect handling, and both players firing
  (verify remote shots show moving tracers/impacts, damage/hit feedback matches
  host, and rate/ammo/dead shooters cannot keep firing).

## Known limitations (early build)

- Playable content is the WWII mission set (4 contracts/sectors on one shared
  1 km battlefield); other eras have data but no playable missions yet.
- Co-op is real ENet LAN (no matchmaking/reconnect/full gameplay replication).
  Automated headless ENet smoke passes; manual 2-PC LAN validation is pending.
- Enemy AI is basic (chase/strafe/ranged/contact); no pathfinding/cover/squad tactics.
- Character/weapon animation and environment polish are ongoing; per-weapon recoil/spread/bias, projectile speed/gravity/drop/drag/travel-time impacts (no hitscan damage), ADS sight-picture/scope-overlay readability, brief hit-marker visibility and TTK are implemented in data and automated tests, but physical-mouse feel, projectile readability, scope overlay and per-weapon TTK still need manual playtest tuning on reference hardware. Enemy return fire remains a simplified line-of-sight attack rather than projectile ballistics.
- No audio/music/SFX. Onboarding is a skippable first-run Field Manual overlay plus replayable help and in-mission contextual hints (no separate 3D training range); manual onboarding/visual QA is still pending.
- Living battlefield/mission redesign: 5 hotspots (4 sectors + crossroads), 20
  squads / 60 rules combatants (12 rigged actors max 24 active within 205 m);
  each mission uses a data-driven 14-defender local assault garrison, 2
  objectives (`capture` after clearing local garrison -> `extract`), and an
  optional hold-E defense of 3 waves (4/5/6) for +25% mission/player XP.
  Ambient battle actors are visual/simulated background forces (not player
  targets, do not damage the player); manual performance/LAN QA for the new
  LOD/defense flows is still pending.
- Updater hidden launch/status/timeout logic is covered by automated tests and
  local marker/fixture probes; a full self-update + auto-relaunch against a real
  installed copy still requires manual verification.

## Bug reports

Please include:
- What you did
- What happened / expected
- Screenshot/video if possible
- `user://` logs/save location (`%APPDATA%\Godot\app_userdata\Janus`)
