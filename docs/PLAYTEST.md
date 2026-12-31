# Janus Playtest Guide (Windows Early Build)

**Current build:** latest auto-published release (see
[GitHub Releases](https://github.com/andrewherubin/Janus/releases/latest);
release versions are derived from git tags at publish time and are not stored
in repository files - release packages include a generated `VERSION` file)
**Status:** Early playtest slice; not feature-complete V1. See
[`KNOWN_ISSUES.md`](KNOWN_ISSUES.md) for the canonical gap list and
[`context/CURRENT_STATE.md`](context/CURRENT_STATE.md) for the source-of-truth
implemented status.

Janus is a local-only, co-op mercenary extraction shooter built with Godot 4.8
(Forward+). Active catalogs, contracts, identity, save schema v3 and the menu/
Command Post UI are currently the **WW1 Somme/Ancre September 1916** pivot
(British/German sides, shared Ancre/Juniper sector map, trench map/orders, WW1
soldier/weapon previews). The normal local **solo** flow plays the WW1 Juniper
Trench mission end to end (Orders/contract -> Loading -> generic mission flow
host -> trench runtime -> progression/permadeath/journal/save -> Results, both
missions and both sides); `Esc` opens the host pause/abort overlay. The
compiled 256 m Juniper Trench pocket world backs that runtime. ENet LAN
co-op currently routes to the legacy WWII mission scene/world (retained for
that path and legacy tests) until WW1 co-op replication lands. Mission runtime/
loading/result/side/copy/theme seams are data-driven by the shared multi-era
profile registry (`era_profiles.json`, `EraRegistry`/`EraThemeTokens`); remaining
shared UI/content/save-v4/extra-era tokenization is deferred per
`docs/design/MULTI_ERA_ARCHITECTURE.md`.
Older v2 local profiles are hard-reset into a fresh v3 profile on first load.
Saves, logs, and diagnostics stay on your PC; there are no accounts, cloud
storage, or telemetry.

## Install and Update (Windows)

### Install with the setup EXE

1. Run `site/Janus-Setup.exe` (Janus Setup, rebuilt from
   `tools/installer/Installer.cs`).
2. Choose an install location (default: `%LOCALAPPDATA%\Janus\game`). Paths
   with spaces or non-ASCII characters are supported; include that scenario
   in manual QA when possible.
3. The installer:
   - resolves the latest published release tag from the GitHub Releases API
     (`releases/latest`);
   - prefers the checksum-verified versioned release package
     (`Janus-<version>.zip` + `Janus-<version>.json` + `SHA256SUMS.txt`) when
     that release has been published;
   - falls back to the documented `main` archive (with a clear warning and
     **no package checksum**) if no versioned release artifact exists yet;
   - downloads Godot 4.8 if it is not already present;
   - backs up existing game files before overwriting and restores them if an
     apply fails;
   - creates the **Janus** desktop shortcut (windowless
     `wscript.exe launch.vbs` handoff) and `Play Janus.cmd` wrapper.
4. Launch from the desktop shortcut or `Play Janus.cmd`. No console/PowerShell
   window should remain attached to the game; closing an unrelated terminal
   must not close Janus.
5. The installer creates the desktop shortcut and refreshes its icon through
   a content-hashed copy under `%LOCALAPPDATA%\Janus\icons` so Windows does not
   keep an old cached emblem.

### Update from the boot screen

1. On the Boot screen, click **Check for Updates** first.
   - The check runs asynchronously via hidden PowerShell (`update.ps1
     -CheckOnly`), looks up the latest release tag from the GitHub Releases
     API, compares the installed generated `VERSION` (plus git commits for git
     installs), and reports checking / up-to-date / update-available / error
     states.
   - **Update & Restart** stays disabled until an update is available.
   - The version line shows the installed version (or `dev` in a source
     checkout without a generated `VERSION`) and the short git SHA when
     available.
2. Click **Update & Restart** when enabled.
   - Progress shows download MB/percent, extracting, verifying, applying, and
     importing stages.
   - If a versioned release asset is available, the updater downloads the ZIP
     plus manifest and `SHA256SUMS.txt`, verifies the package and every
     manifest file hash, backs up overwritten files, and restores the previous
     files if applying or verifying fails. Failed updates report the error to
     the boot screen.
   - If no versioned release asset is available, git installs use
     `git pull --ff-only` (no `git reset --hard`); zip installs or failed
     pulls use the documented main-archive fallback with backup/rollback (and
     stamp the resolved release version into the installed `VERSION` when
     available). The fallback has **no archive checksum** and is clearly
     reported.
   - Local changes in a git checkout cancel the update unless you explicitly
     run `update.cmd -Force`; even then the updater never runs `git reset
     --hard` and backs up overwritten files.
   - After a successful update, the game relaunches automatically with no
     visible console. If relaunch fails, the boot screen asks you to restart
     manually.
3. Local-only saves live outside the install folder (`%APPDATA%\Godot\app_userdata\Janus`)
   and are never touched by the installer or updater.

### Manual development install (optional)

```powershell
.\install.cmd
```

Creates `.venv`, installs `tools/requirements.txt` (`pytest`, `coverage`),
runs static verification, and creates the windowless desktop shortcut.
`update.cmd` runs `update.ps1` in a visible console for manual/dev updates.

## Controls (defaults; primary keys rebindable in Settings)

| Input | Action |
|---|---|
| `W A S D` | Move (ground accel/decel, crouch and sprint modifiers) |
| Mouse | Look / aim |
| `Space` | Single grounded jump (coyote/buffer ~0.10 s; no double jump or hold-repeat; crouched jump needs headroom) |
| `Shift` | Sprint forward (~6.3 m/s) |
| Hold `Ctrl` or `C` | Crouch (~56% speed, lower camera/collision profile; standing requires headroom) |
| `LMB` | Shoot (single/press-per-shot, MG held automatic, Enfield 3-round burst) |
| `B` | Cycle available fire mode (`SEMI`/`BURST`/`AUTO`) |
| `RMB` | Aim down sights / scope (tighter spread/lower recoil) |
| `R` | Reload from reserve (partial magazine fills allowed; blocked when full/empty reserve) |
| Hold `E` | Interact / capture / revive / extract |
| `H` | Toggle HUD visibility (in mission) |
| `Esc` | Pause / menu (in mission) |

Settings persist in the local profile: Master/Music/SFX/Ambient/UI volume
sliders (0-100) with live preview and mute-all, mouse sensitivity (0.05-2.00),
invert-Y, FOV (65-100, ADS-scaled), fullscreen, VSync, high-contrast UI,
reduced motion (menu fade skip + 0.35x mission camera/weapon motion), radio
subtitles toggle, and click-to-capture primary-key rebinding for move
forward/back/left/right, interact, crouch, sprint and jump (Esc cancels,
Reset Keys restores defaults). Remaining gaps: resolution/quality presets,
subtitle size/background, UI scale, full axis/gamepad rebinding and manual
visual QA.

## First-run flow

On a fresh local profile Boot opens the skippable **Field Manual** (9
glyph-led cards: company/era framing, move/look/jump/sprint/crouch, shoot/ADS
with no reticle dot, reload/fire-mode, interact/optional defense,
downed/revive/no regen, permadeath/roster cap, extraction, pause/help). It can
be replayed from Boot, the Command Post and the mission pause menu and disabled
with Don't show again. In mission, one-shot/cooldown contextual hints appear in
the event feed when relevant. Boot/Command Post **Profile** shows compact
record lines with local save/journal/backup paths, load status, backup
recovery, NEW PROFILE/DELETE SAVE, tutorial replay and read-only diagnostics
export.

Boot -> atmospheric **Command Post** (operations-table backdrop, glyph tabs,
visual flow stepper, concise cues/detail drawers) **DEPLOY** (large active
platform bay, roster cards, compact LAN bays; lock in) -> **CONTRACTS**
(dominant tactical Cotentin map; select a numbered pin/pin tab, review selected
brief, lock in) -> **ARMORY** (platform, EQUIP/CLEAR class weapon, visual
appearance swatches/glyph presets, compact readiness rows, locked contract) ->
**LOCK IN & DEPLOY** -> centered loading transition (emblem/mission/progress)
-> mission briefing -> spawn in the allied forward camp -> varied local
objective chain (clear/recon/secure/destroy/retrieve/defend/capture + optional
side objective) -> final key capture unlocks extraction; optional hold-`E`
counterattack defense at the captured position grants +25% mission/player XP ->
Results (outcome banner, squad manifest, concise cause/rewards/progression) ->
Command Post/next contract. The other tabs cover **MERCENARIES** (roster
platform bays, selected operative drawer, uniform swatches + headgear/class-kit
glyph presets, make active), **RECRUIT** (3 candidates, sign 1, roster cap 3,
free refresh), **MULTIPLAYER** (LAN host/join, squad slots, lock/start through
loading). Each mission takes place around a local site on one shared 2 km x
2 km battlefield with four large historically inspired POIs
(Sainte-Mère-Église town square, Pointe du Hoc battery ridge, Vire
rail marshalling yard, La Fière causeway/farmstead). Permadeath is
permanent; saves are local-only.

## Automated local QA

Run these from the repository root. They need only local tools; no network,
cloud, or telemetry is used.

```bash
python tools/dev.py verify
python tools/dev.py coverage
python game/tests/harness/test_multiplayer.py
python tools/playtest_check.py release --out-dir dist
python tools/playtest_check.py release --out-dir dist --verify
```

`coverage` runs the full Python test suite once under the >=95% branch gate
(parallel file shards by default). Faster local iteration uses
`python tools/dev.py quick --changed` or
`python tools/dev.py test --changed` / `godot-test --changed`; see
`docs/context/COMMANDS.md` and `docs/design/TEST_LOOP_SPEEDUP.md` for the
changed-path mapping and full fallback rules.

With Godot 4.8 available (`GODOT_BIN` or `--godot <path>`):

```bash
python tools/dev.py godot-test
python tools/dev.py net-smoke --auto
python tools/dev.py net-smoke --auto --mode mission
```

Or run the combined local helper (it skips Godot gates with a clear `SKIP`
when Godot is not found unless `--require-godot` is passed):

```bash
python tools/playtest_check.py checks
python tools/playtest_check.py checks --godot "C:\path\to\Godot_v4.8-stable_win64_console.exe"
python tools/playtest_check.py checks --skip-coverage --skip-godot
python tools/playtest_check.py checklist
```

What the automated gates cover: Python compile/architecture/content
guardrails, pytest unit/integration suites, Python `game/src` branch coverage
(>=95%), deterministic 5-scenario multiplayer harness, release
build/verify manifest+checksums, GDScript suite, and headless ENet lobby +
mission smokes. They do **not** replace the manual checks below (GPU visuals,
physical mouse feel, listening QA, 2-PC LAN, and clean-PC install/update
smoke).

## Local saves, backups, and diagnostics

Paths (local only):

- Godot client saves/logs: `%APPDATA%\Godot\app_userdata\Janus`
  (`user://`; e.g. `save.json`, `journal.json`, `save.json.bak.*` backups,
  `update-check.json` / `update-status.json` updater status files,
  `launcher-refresh.txt`).
- Python core save default: `%USERPROFILE%\.janus` (`JANUS_SAVE_DIR` override;
  `save.json`, `journal.json`, `save.bak.*`).
- Release artifacts: `dist/` (gitignored) produced by
  `tools/build_release.py`.

Diagnostics and recovery (inspect is read-only; recovery preserves the
corrupt file):

```bash
# Inspect the default Godot save folder (or pass --save-dir <path>)
python tools/playtest_check.py save
python tools/playtest_check.py save --save-dir "%APPDATA%\Godot\app_userdata\Janus" --json

# Export a local copy for a bug report / before manual edits
python tools/playtest_check.py save --save-dir "%APPDATA%\Godot\app_userdata\Janus" --backup-out "%TEMP%\janus-save-backup"

# If save.json is corrupt and a valid backup exists, restore it and keep
# the corrupt file as save.json.corrupt-<timestamp>
python tools/playtest_check.py save --save-dir "%APPDATA%\Godot\app_userdata\Janus" --recover
```

The Godot client also attempts automatic recovery from its newest valid backup
on load failure and reports recovery/default fallback in its local log. If
both save and backups are invalid, remove or rename `save.json` to start a
fresh profile (back up the folder first). Never edit saves while the game is
running.

## Manual QA checklists

These items cannot be fully automated and need a human pass. Record the build
version (generated `VERSION` in release packages; `dev` in source checkouts)
and short git SHA with any failure.

### 0. First-run onboarding and profile UX

- Fresh profile: Boot opens the skippable Field Manual; test Back/Next/Skip,
  Don't show again, arrow/Esc keys and replay from Boot/Command Post/pause.
- Contextual hints appear once/cooldown (first controls, low health/no regen,
  low/empty ammo, downed/nearby revive, defense offer, extraction ready) and are
  suppressed during briefing/pause.
- Profile: verify absolute paths, status messages, NEW PROFILE (archives
  backup/keeps settings), DELETE SAVE, RESTORE, REPLAY TUTORIAL, SAVE,
  diagnostics export (local JSON only, nothing uploaded) and recent journal
  entries.
- Results: cause/consequence, completed/remaining objectives, survivor count,
  lost mercenaries and next action are clear for completed/failed/aborted runs.

### 1. Boot / menu / mouse and focus

- [ ] Boot Play/Command -> Command Post tabs (Deploy -> Contracts -> Armory ->
      Loading -> Mission -> Results -> Deploy) and utility paths (Settings,
      Profile, Field Manual, Main Menu, standalone Lobby) work with mouse and
      keyboard; no dead ends; initial focus lands on the primary action.
- [ ] Deploy -> lock in mercenary -> Contracts -> lock in contract -> Armory ->
      LOCK IN & DEPLOY shows the loading screen (progress/status, no blank or
      frozen jump) and then enters the mission briefing; Results Return/Deploy
      Again lands on the Command Post Deploy tab.
- [ ] Command shell at 1280x720: all six tabs plus header/tab bar/flow strip
      fit without clipping; hidden tabs do not keep rendering 3D previews.
- [ ] 1b. Command Post tabs, platforms, contracts map and loading:
      - [ ] Deploy: roster cards select active merc; large active platform shows
        a static unarmed realistic 1940s human with brass selected outline and
        compact name/role/level overlay (rotate glyph hint instead of repeated
        text); 6 compact LAN squad bays show glyph-only open placeholders and
        route to Multiplayer; with a LAN session live player names/status fill
        bays; empty roster routes to Recruit; LOCK IN MERCENARY disabled with
        no mercenary.
      - [ ] Mercenaries: all roster mercs on platform bays (up to 3) + open
        roster slot routes to Recruit; clicking a bay updates the selected
        operative drawer (name, class/rarity/level/state chips, XP/HP meters,
        origin/look/weapon/kit/specs/permadeath lines, tooltips for background/
        next unlock) and MAKE ACTIVE; color swatches for uniform, glyph options
        for headgear/class kit update the platform (still unarmed/human) and
        persist after relaunch; tiny early-build look-presets note is visible
        and truthful (no skill trees/economy/abilities).
      - [ ] Recruit: 3 candidate platforms side-by-side; clicking picks one and
        updates candidate drawer (name/chips, 4 visual weapon stat meters,
        role/weapon/origin/look, SIGNING FEE NONE); SIGN RECRUIT signs only that
        candidate, makes it active, re-rolls candidates, and disables with
        ROSTER FULL · 3/3 at cap; REFRESH re-rolls all 3 for free.
      - [ ] Contracts: dominant custom-drawn Cotentin map shows layered
        sea/land/fields/contours/roads/river/towns/compass/scale and historical
        POIs; offered pins are numbered, hoverable, clickable (and arrow-key
        selectable when map is focused) with labels only on selected/hovered
        pins; compact pin tabs are Tab-focusable; selected brief shows title,
        location/date/weather, risk/reward/era chips, objective icons, enemy
        list, active merc lock and faint emblem seal; unselected contract tabs
        keep risk/reward as ???; refresh rolls new offering; LOCK IN CONTRACT
        requires locked mercenary and continues to Armory.
      - [ ] Armory: selected mercenary platform (unarmed human, rotate glyph
        hint), concise operative pills, EQUIP/CLEAR feedback + gear pips,
        visual appearance options + look summary, compact readiness rows
        (MERCENARY/CONTRACT/KIT) and chip, locked contract panel, gated
        LOCK IN & DEPLOY; empty roster/direct armory entry explains what is
        missing without dead ends.
      - [ ] Loading: centered emblem/mission/progress screen shows progress %,
        bar, stage status and contract chip; no tip/footer paragraphs;
        failure/timeout shows message with RETRY and RETURN TO COMMAND
        (hub.tscn); headless tests take the fast path; LAN host/client start
        also routes through loading.
      - [ ] Multiplayer tab/standalone lobby: offline shows only status strip
        (Ready/OFFLINE/0/7/version), Callsign/Host IP fields, HOST/JOIN, and LAN
        co-op hero; hosting/joining reveals host address (host), squad slots,
        active merc preview, contract line, LOCK IN/START MISSION/DISCONNECT;
        Session stays open while switching tabs; standalone lobby works from
        Boot/Results.
      - [ ] Onboarding/Boot/utility visual QA: glyph-led onboarding card fits
        720p, Boot has no pitch/tip paragraphs, Results/Profile/Settings use
        compact icon-led groups; visible text budgets stay low (guarded by
        `ui_polish_test.gd`).
      - [ ] Visual QA: all tabs/loading/utility screens at 1280x720, 1600x900
        and 1920x1080, high-contrast/reduced-motion settings, focus rings/
        readability. (Local Forward+ 1600x900/1280x720 probes were captured
        during development but full manual 1080p/2-PC LAN QA is still pending.)
- [ ] Window title/icon, desktop shortcut, and taskbar icon show the Janus
      emblem; no console/PowerShell window appears during normal launch.
- [ ] In mission, mouse is captured; `Esc` releases it for pause/menu; closing
      and returning restores capture without stuck input/camera.
- [ ] Briefing dismisses with click/Enter/Space; that Space press does not
      also trigger a jump.
- [ ] `H` hides/shows HUD; HUD remains readable at 1280x720, 1600x900, and
      1920x1080 without clipping into markers.
- [ ] Settings: volume sliders/mute with live preview, mouse sensitivity,
      invert-Y, FOV, fullscreen, VSync, high-contrast UI, reduced motion,
      radio subtitles toggle, key rebinding (click-to-capture, Esc cancel,
      Reset Keys) and save/unsaved status persist across relaunch. Record
      any missing resolution/quality/UI-scale/subtitle-style/gamepad option
      as a known gap, not a regression.

### 2. Movement, combat, and mission loop

- [ ] WASD ground acceleration/deceleration feels crisp (no ice-slide drift);
      Shift sprint only while moving forward; crouch/stand transitions are
      smooth with no ceiling clipping; Space single jump obeys coyote/buffer,
      no bunny-hop, crouched jump under a low ceiling stays crouched.
- [ ] Collision on the elevation heightfield and `±512 m` boundary is stable
      while walking up/down slopes and embankments; no falling through terrain
      or crossing the boundary.
- [ ] No permanent hip/ADS reticle dot; RMB raises each weapon's iron sights
      (or marksman scope overlay) aligned with the center; no viewmodel
      clipping; MG carry handle hides only during ADS and returns.
- [ ] Projectile trails/impacts appear at travel time (not the trigger frame);
      pistol/shotgun drop more than rifle/MG at range; walls/cover/ground stop
      shots; shotgun fires 8 pellets; MG fires sequential rounds while held;
      reload cancels pending shots; sprint-to-fire delay behaves.
- [ ] Head/torso/arm/leg hits produce distinct damage/feedback; headshots kill
      standard infantry reliably; armored sergeants can survive low-roll
      headshots; only confirmed impacts flash the brief hit marker; event feed
      reflects zone kills. (Enemy return fire is telegraphed deterministic
      accuracy/bursts, not projectile simulation — known limitation.)
- [ ] Each of the 4 contracts picks its own large POI/weather and starts inside
      its authored allied forward camp (tents, aid station, vehicle, mortar,
      weapons rack, radio, sign/route board, sandbag line, campfire, allied NPCs,
      spawn clearing). Enemies do not aggro, hear/see the player, alert from
      camp gunfire or damage the player while inside the 32 m camp safe radius;
      leaving it restores normal aggro. Spawn facing/waypoint/sign lead toward
      OBJ 1.
- [ ] Each mission has a distinct 7-entry local objective chain (5 required +
      1 optional side + extract): `clear` gated checkpoint, `recon` signal post,
      `secure` farmhouse/platform, `destroy` radio/cache/artillery/truck prop
      swap, `retrieve` intel pickup, `defend` 8 s timed hold and final `capture`
      + `extract`; optional side objective never blocks required progression or
      extraction; HUD OBJ count/prompts/SIDE marker/results summary match.
- [ ] Optional counterattack defense (3 waves at the final key position) is
      host-authoritative, unlocks after the final objective completes even with
      the optional side objective open, grants +25% mission/player XP when fully
      repelled; early extraction forfeits it.
- [ ] Downed/bleed-out/revive, fail/abort, permadeath pruning, Results reward
      breakdown/XP level-ups/unlocks, and Command Post (Deploy/Mercenaries/
      Recruit/Contracts/Armory) persistence across relaunch behave truthfully
      (including era appearance edits and roster/selection). (Runtime co-op revive enforces Support-only/
      25-health cost/heal cap; player-side incoming armor/downed threshold
      parity and equipment economy are incomplete — known gaps.)
- [ ] All four POIs/weather presets render as distinct places; roads,
      fields, water, bridges, buildings/interiors, camp structures, objective
      props/markers, spawns, extraction, and enemy squads sit on/clear of the
      terrain and do not overlap roads/water/buildings; remote POIs stream in on
      approach. Check reference-hardware visuals separately (below).

### 3. Installer and updater (clean Windows PC if possible)

- [ ] `site/Janus-Setup.exe` installs on a clean machine/VM, installs Godot
      4.8 if needed, creates the desktop shortcut, and launches with no
      console. Note whether it used a verified versioned release artifact or
      the main-archive fallback.
- [ ] Repeat in an install path with spaces and non-ASCII characters.
- [ ] `Check for Updates` shows checking/up-to-date/available/error states
      without freezing; `Update & Restart` stays disabled until update exists.
- [ ] Apply an update (published release asset when available; otherwise
      documented fallback): progress reaches 100%, files update, assets import,
      game auto-relaunches with no console, and an open save/roster survives.
- [ ] Failure/rollback: simulate offline/slow network and a blocked/corrupt
      artifact if practical; update reports an error, leaves previous files
      usable, and never runs `git reset --hard`.
- [ ] Refresh shortcut/icon after updating the emblem; no stale icon.

### 4. Saves / diagnostics / recovery

- [ ] Recruit/save/relaunch preserves roster, active merc, XP/level,
      specializations, journal, settings, and contracts; saves are only under
      `%APPDATA%\Godot\app_userdata\Janus`.
- [ ] Corrupt `save.json` intentionally (after backing up) and launch: the
      game recovers from the newest valid backup or falls back with a clear
      log message; `python tools/playtest_check.py save --recover` works on a
      copy and preserves `save.json.corrupt-*`.
- [ ] Run `python tools/playtest_check.py save --json` and
      `--backup-out`; verify the report matches the actual files and contains
      no network/telemetry behavior.

### 5. 2-PC LAN co-op (manual sign-off required)

- [ ] Two physical PCs on the same LAN run the same build version/`VERSION`
      (release packages include generated `VERSION`): host session,
      join by host IP/port 7000, both lock in, host starts.
- [ ] Host sees copyable address; both see player list/ready/version chips;
      wrong-version client and a post-start late join are rejected with clear
      errors without breaking the existing session.
- [ ] Both load the same contract/POI; movement/yaw, enemy damage/death,
      objectives, extraction, fail/abort, and Results stay consistent with no
      split-brain.
- [ ] Client cannot deal damage/complete objectives/extract/revive when
      dead/out-of-range/lying about state; host validation rejects bad input.
- [ ] Disconnect a client mid-mission and close the host: surviving side
      returns safely/aborts without hang; no duplicate rewards. Mid-mission
      reconnect is documented as unsupported (not a failure if clearly
      rejected).
- [ ] Record PCs/OS/network/result in the `docs/context/NET_SMOKE.md` sign-off
      section (currently pending).

### 6. Reference GPU performance and visuals

Reference target from ADR-0003: 4-core ~3.0 GHz CPU, 8 GB RAM,
GTX 1050 2 GB / Intel Iris Xe class or better, 1920x1080, 60 fps average with
no sustained drops below 30 fps during peak ambient battle/FX. This has not
been measured yet.

- [ ] Record hardware/driver/build, renderer Forward+ (Vulkan), and resolution.
- [ ] Measure FPS/frame-time entering each of the four POIs, during heavy
      ambient battle/counterattack waves, rain/weather presets, and inside
      enterable buildings; note dips and load/startup time (target <30 s on
      SSD excluding first import).
- [ ] Visual review: grounded muted palette, terrain/elevation seams, roads/
      fields/water conforming to terrain, building interiors/doorways,
      character/weapon hand placement, weather/sky/fog, markers/HUD readability
      at 1080p. No flat blockout/neon placeholders on hero surfaces.
- [ ] Note any GPU crash/driver issue or memory growth during a 15-30 minute
      soak session. (Automated long-session soak/memory checks are not yet
      implemented.)

### 7. Accessibility and compatibility

- [ ] Keyboard focus order and visible focus rings work on all menus;
      controls work without mouse where supported.
- [ ] HUD/text contrast is readable at 1280x720 and 1920x1080, including
      low-health vignette, hit markers, and event feed.
- [ ] Windowed/fullscreen toggle behaves on the target monitor (including
      alt-tab/focus loss); 16:9 aspect is supported.
- [ ] High-contrast UI, reduced motion, radio subtitles toggle and primary-key
      rebinding are implemented; verify them in menus/mission. UI scale,
      subtitle size/background, colorblind-palette support and full gamepad
      navigation are **not implemented**; record any additional readability
      issue with a screenshot.

### 8. Listening QA (audio; manual sign-off pending)

This build includes a locally generated synthetic audio pass (52 mono WAVs:
weapon/enemy fire, reloads/bolt/empty/ADS, surface impacts, whiz-by,
footsteps/jump/land, UI/cues, ambient beds, muted music layers/stings) wired
through Master/Music/SFX/Ambient/UI buses and pooled 2D/3D players. It is not
recorded foley or voice-over, and manual listening QA has **not** been signed
off yet. Run a listening pass for weapon fire/reload/empty, footsteps/movement/
landing, surface impacts, enemy fire/aim cues, ambient war soundscape, music
transitions, `RADIO: ...` subtitle lines with the subtitles toggle on/off,
UI sounds, spatial panning/attenuation, clipping, pause/focus ducking, and
volume/mute persistence; check the log for audio/import warnings. Record
"synthetic audio pass reviewed" or specific gaps in playtest results (see also
`docs/design/AUDIO.md`).

## Bug reports

Please include:

- Build version (shown on Boot screen; generated `VERSION` in installed
  releases, `dev` in source checkouts) and short git SHA.
- What you did (solo or LAN; mission/POI; controls/settings).
- What happened vs expected; screenshots/video if possible.
- Save/local diagnostics path and contents when relevant:
  `%APPDATA%\Godot\app_userdata\Janus` (or output of
  `python tools/playtest_check.py save --json` / `--backup-out <dir>`).
- Whether the issue reproduces after relaunch and whether it happened in LAN
  co-op (include host/client roles and connection state).

Do not attach personal/account data — the game does not collect accounts,
cloud saves, or telemetry.
