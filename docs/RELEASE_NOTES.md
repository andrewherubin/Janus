# Janus Release Notes

## 0.1.0-playtest.19 (Early Playtest)

**Status:** Early playtest slice, not feature-complete V1.
**Date:** 2026-12-30

Includes the WW1 trench overhaul merged since `0.1.0-playtest.18`: smoother NPC
locomotion/LOD hysteresis/weapon-side fidelity and two-hand rifle IK overlay,
lowered fire-bay parapet sightlines with reordered assault sweep objectives and
trimmed pacing timers, rebindable Q/E horizontal lean, improved synthesized
gunfire plus new one-shot audio and applied saved volume/mute settings, HUD
reduced-motion/high-contrast wiring and WCAG contrast tokens, settings graphics
quality/UI scale, and applied player sensitivity/invert-Y/FOV/reduced-motion.
This build also corrects stale source comments and replaces the version-bump
release flow: the repository no longer tracks a `VERSION` file. On every merge
to `main`, the auto-release job derives the next playtest version from existing
release tags (`.18` is the highest tag at time of writing, so the next merge
publishes `v0.1.0-playtest.19`), injects a generated `VERSION` into the release
package, and publishes the release without committing back to `main`. If a
concurrent merge already published the derived tag, the job skips publishing
with a notice instead of overwriting it. The updater and installer now resolve
the latest release tag from the GitHub Releases API (`releases/latest`) instead
of a repository `VERSION` file. `site/Janus-Setup.exe` is rebuilt from
`tools/installer/Installer.cs`.

## 0.1.0-playtest.18 (Early Playtest)

**Status:** Early playtest slice, not feature-complete V1.
**Date:** 2026-12-30

No gameplay changes from `0.1.0-playtest.17`. This build bumps `VERSION` so the
automatic release job can create a fresh `v0.1.0-playtest.18` tag, after the
`v0.1.0-playtest.17` tag was already taken by a prior release. No functional
change to the client or runtime.

## 0.1.0-playtest.17 (Early Playtest)

**Status:** Early playtest slice, not feature-complete V1.
**Date:** 2026-12-30

No gameplay changes from `0.1.0-playtest.16`. This build bumps `VERSION` so the
automatic release job can create a fresh `v0.1.0-playtest.17` tag, hardens that
release job to retry transient GitHub API errors (e.g. an intermittent HTTP 500
while publishing) instead of failing outright, fixes the GitHub Pages
deployment workflow (upload and deploy now run in separate jobs to avoid the
artifact-listing race), and refreshes the download page copy.

## 0.1.0-playtest.16 (Early Playtest)

**Status:** Early playtest slice, not feature-complete V1.
**Date:** 2026-12-27
**See also:** `docs/KNOWN_ISSUES.md`, `docs/PLAYTEST.md`,
`docs/RELEASE_CHECKLIST.md`, `docs/context/CURRENT_STATE.md`.

**Current-tree note (2026-12-28; Phase 2 merged main `8582e6e`, v4 UI feedback pass on branch `ww1/ui-mercenary-models`, pending merge):** active
data/contracts/identity/save v4 and the Boot/Command Post/3-tab company shell are on the
WW1 Somme/Ancre September 1916 pivot (British/German sides, trench-sector map, committed
WW1 Somme atmospheric UI, local schema 4 `janus-company-v1` hard reset below v4 clearing
older saves/backups/journal with no migration). Phase 2 of the Mercenary & Section Work
redesign is merged and tested: v4 company state/save, transparent seeded orders, visible
`DEPLOY` / `MERCENARIES` / `LAN` shell (ink-on-paper operations map/order rows, concise
Muster + vertical roster selector, kit drawer/side toggle; Roster Muster Roll + expanded
dossier/treatment/retirement modal + ledger modal, free draft/paid notice mode toggle GBP
40/80/140, Hall tabs/plaque/records/legacy/fund), person-first showroom Results debrief
sheet, and removal of legacy levels/XP/specializations/classes/rarity/Armory/equip/refresh/
lock-in paths. The v4 UI feedback pass restored real high-resolution 3D mercenary showrooms
as page centerpieces (actual committed LOD0 WW1 soldier/rifle GLBs in static on-change
transparent SubViewports with MSAA 4x/FXAA/debanding, overcast lighting and contact shadow)
inside a simplified one-focus-per-screen visual-first layout with compact 3D bust entries,
hover/focus summaries, click/keyboard-expanded dossiers, and progressive disclosure; no old
flat model cards/2D portraits are instantiated on active screens. Visible copy is
MERCENARIES / company terminology (Muster Roll/Mercenary Ledger, Company Memorial,
Contracted Specialist Company, Silk Company Scarf) while co-op Section Work/Section
Coverage names remain. Real-game world-plate backdrop startup was fixed (deferred capture
node attach + `_ready` coroutine start + cleanup/warnings; previously a ready-time
`Parent node is busy` / null-tree failure left the fallback gradient on real installs),
verified by unit regression, probe ready-timing scenario and a real Boot main-scene check.
The compiled 256 m Juniper Trench pocket world backs the WW1 trench mission runtime, and
the normal local **solo** flow plays the WW1 trench mission end to end (Deploy/contract ->
Loading -> generic data-driven `mission_flow` host -> trench runtime -> v4 settlement/
permadeath/journal/save -> Results, both missions and both sides). Mission runtime/loading/
result/side/copy/theme seams are data-driven from era profile + mission runtime data with a
synthetic second-era fixture test; full multi-era UI tokenization/extra eras remain
deferred. Evidence: headless + Forward+ 1920x1080/1600x900/1280x720 probes/contact sheets
under temp `lookdev-shots/p2_ui/v4` (16 shots, 2 sheets). Phase 3 (trench runtime Section
Work/kit integration), Phase 4 (WW1 ENet protocol v4 co-op replication/settlement/
reconnect) and Phase 5 (tuning/manual QA/next-era/legacy cleanup) remain pending; Gates
1-5 are not signed off. The temporary legacy WWII mission scene/world is no longer the
default solo mission; it remains only for the existing ENet LAN co-op path and legacy
tests/probes until WW1 co-op replication lands (the historical feature list below describes
the legacy prototype and its playtest build).
Manual interactive/listening QA, external Gate review and Gates 1-5 sign-off remain pending.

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
