# Janus Release Notes

## 0.1.0-playtest.16 (Early Playtest)

**Status:** Early playtest slice, not feature-complete V1.
**Date:** 2026-12-27
**See also:** `docs/KNOWN_ISSUES.md`, `docs/PLAYTEST.md`,
`docs/RELEASE_CHECKLIST.md`, `docs/context/CURRENT_STATE.md`.

**Current-tree note (2026-12-28):** active data/contracts/identity/save v3 and
the Boot/Command Post/Orders/Kit/Results/Loading/Profile/Settings/onboarding UI
are re-themed to the WW1 Somme/Ancre September 1916 pivot (British/German sides,
trench-sector map, committed WW1 soldier/weapon previews, local save v3 hard
reset). The compiled 256 m Juniper Trench pocket world backs the WW1 trench
mission runtime, and the normal local **solo** flow now plays the WW1 trench
mission end to end (Orders/contract -> Loading -> generic data-driven
`mission_flow` host -> trench runtime -> objectives/XP/rewards/permadeath/
journal/save -> Results, both missions and both sides; host pause/abort guard).
Mission runtime/loading/result/side/copy/theme seams are data-driven from era
profile + mission runtime data with a synthetic second-era fixture test; full
multi-era UI tokenization/extra eras remain deferred. The temporary legacy
WWII mission scene/world is no longer the default solo mission; it remains
for the existing ENet LAN co-op path and legacy tests/probes until WW1 co-op
replication lands (the historical feature list below describes the legacy
prototype and its playtest build). Manual interactive/listening QA, external
Gate review and Gates 1-5 sign-off remain pending.

### What this build includes

- Playable Godot 4.8 Forward+ client: Boot, Hub, Armory, Lobby, Mission,
  Results, Settings, Profile, local save/load, and a shared 2 km x 2 km
  historically inspired battlefield with four large POIs (Sainte-Mère-Église
  town square, Pointe du Hoc battery ridge, Vire rail marshalling yard, La
  Fière causeway/farmstead), deterministic 16 m elevation heightfield, weather
  presets, PBR/CC0 environment and character assets, 41 enterable buildings,
  ambient two-sided battlefield simulation, and grounded visuals.
- Four WWII contracts bound to distinct large POIs (Sainte-Mère-Église Sweep,
  Pointe du Hoc Battery Raid, Vire Rail Yard Raid, La Fière Causeway Ambush),
  weather presets and objective descriptions, each with an local objective squads + 12-defender final key
  assault garrison, `capture` -> `extract` objectives, and an optional
  host-authoritative three-wave defense for a +25% XP bonus.
- Five weapons with deterministic recoil/spread/ADS handling, real projectile
  travel with gravity/drag and swept-collision impacts (no hitscan damage),
  shotgun pellets, MG automatic fire, data-driven fire modes
  (`single`/`burst`/`auto`, `B` cycles), reserve-ammo pools/partial reloads,
  body-zone hits, range falloff, and armor rules; telegraphed deterministic
  enemy ranged fire/bursts plus local role profiles (infantry/leader/gunner),
  perception states, cover peek/advance, regroup/withdraw and suppression.
- First-run onboarding: skippable 9-step glyph-led Field Manual overlay
  (replayable from Boot/Hub/mission pause), in-mission contextual hints,
  Profile / Saves & Diagnostics screen (paths, backup restore/new/delete
  profile, local-only diagnostics JSON export, recent journal), clearer Results
  causes/survivors.
- Atmospheric command-post UI pass: richer procedural operations-table backdrop
  and brass glyph icon set, compact visual-first tabs/flow stepper/platform
  bays/Contracts map drawer/visual appearance swatches + stat meters, minimal
  until connected LAN lobby, centered loading screen, compact Results/
  Settings/Profile/Boot/onboarding layouts, and automated visible text-density
  budgets across menu/utility screens.
- Locally generated synthetic audio pass: 52 mono WAVs (weapon/enemy fire,
  reloads, impacts, whiz-by, footsteps/jump/land, UI/cues, ambient beds,
  muted music layers/stings), AudioManager buses/pools/pause-focus ducking,
  mission/menu hooks and radio subtitle lines. Persisted settings now include
  Master/Music/SFX/Ambient/UI volumes + mute, mouse sensitivity, invert-Y,
  FOV, fullscreen, VSync, high-contrast UI, reduced motion, subtitles toggle
  and click-to-capture primary-key rebinding.
- Grounded FPS movement (accel/decel, sprint, crouch with headroom, single
  jump with coyote/buffer, embodied view motion), permadeath, downed/bleed-out
  rules, and local-only saves with atomic writes/backups.
- Progression/rewards: contract multipliers, XP/levels, specialization unlock
  visibility with +5%/+10% XP bonuses, Results debrief breakdown, local
  journal entries.
- ENet LAN lobby/session flow (host + up to 6 clients): version handshake from
  `VERSION`, lock-in gating, late-join rejection, host-authoritative mission
  state and basic transform/snapshot sync.
- Windowless Windows launcher and hidden-window updater/relaunch flow
  (`launch.vbs`/`launch.ps1`/`launch-hidden.vbs`, `update.ps1`), async update
  check/status/progress, stale-status protection and timeout handling.
- Local-only QA/release tooling: deterministic versioned release builder +
  manifest/checksum verifier (`tools/build_release.py`), local QA/save/release
  helper (`tools/playtest_check.py`), and Windows script fixture tests.
- Updater/installer release safety: prefer checksum-verified versioned release
  artifacts with manifest validation; back up overwritten files and roll back
  on apply failure; never `git reset --hard`; preserve local saves and ignore
  local runtime dirs (`.venv`, `.godot`, `.git`, `tools/godot`); dirty git
  checkouts require explicit `-Force`; clearly reported main-archive fallback
  when no release asset exists.

### Known gaps in this build

- Audio is synthetic diagnostic sound, not recorded foley/voice-over; there
  are no spoken ally/enemy barks, insects/birds/radio-static beds or placed
  ambient emitters, and manual listening/spatialization/mix QA is pending.
- Settings still lack resolution/quality presets, subtitle size/background,
  UI scale, colorblind-palette support and full axis/gamepad rebinding.
- Enemy AI lacks NavMesh/pathfinding, multi-unit squad pathing, destructible
  cover and enemy projectile ballistics; full player-side incoming armor/downed
  threshold parity remains incomplete (runtime co-op revive enforces
  Support-only/cost/heal-cap host-authoritative rules);
  equipment/inventory/economy is not implemented.
- Additional objective kinds, encounter scripts, JSON Schema files, runtime
  flags, and debug overlay are not implemented; ancient/medieval data records
  are deferred and non-playable.
- Co-op has no matchmaking/reconnect and incomplete gameplay replication;
  real 2-PC LAN validation and clean-PC installer/update smoke are pending.
- Reference-hardware 1080p performance/visual QA and long-session soak/memory
  verification are pending.
- `site/Janus-Setup.exe` is rebuilt from `tools/installer/Installer.cs` when
  installer source changes; release artifacts are built locally/published
  separately (no automatic release workflow is claimed).

### Verification for this build

See the PR/commit for the latest local runs of `python tools/dev.py verify`,
`test`, `coverage`, the multiplayer harness, GDScript tests, ENet lobby +
mission smokes, release build/verify, and Windows PowerShell fixture tests.
`docs/RELEASE_CHECKLIST.md` lists the manual sign-offs that remain required.
