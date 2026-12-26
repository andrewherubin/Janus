# Current State - Janus

**Last updated:** 2026-12-26
**Status:** Playable early build. Pure-Python deterministic rules/tooling, a runnable
Godot 4.8 client (menu loop + 3D mission loop + real ENet LAN co-op session flow),
generated/imported 3D models, generated mercenary identities/appearance variants,
3D mercenary model previews in the menu/recruit screens, a shared UI theme across all
screens, local saves, the 2-step hidden-window auto-relaunch updater, and automated
Python/GDScript/ENet-smoke checks are implemented and covered by tests. Manual 2-PC
LAN validation, full gameplay replication, and content polish remain partial.

This file is the single source of truth for what is implemented. Do not claim
anything beyond this list without adding code and passing tests.

## Implemented and Tested

### Python deterministic core and tooling

| Area | Location | Evidence / notes |
|------|----------|------------------|
| Roster, recruitment probabilities (1/15 rare baseline), class capacities, roster cap 3 | `game/src/core/roster.py` | `game/tests/unit/core/test_roster_recruitment.py` |
| Deterministic mercenary identity/appearance generation: historical names, callsigns, origin/background, skin tone, uniform palette, helmet/gear/class model variants; seeded from uuid, per-roster duplicate avoidance, legacy entries migrated | `game/src/core/identity.py`, `game/src/core/roster.py` | `game/tests/unit/core/test_identity.py`, `game/tests/unit/core/test_roster_identity.py`, `game/tests/integration/platform_services/test_mercenary_persistence.py` |
| Combat rules: damage range, 25% armor reduction per point (min 1), friendly-fire disabled, downed <25%, bleed-out, support-only revive | `game/src/core/combat.py` | `game/tests/unit/core/test_combat_damage.py` |
| Contracts: 2-3 hidden options bound to distinct era mission records (`mission_id`, semantic/fallback IDs), reward multiplier scaling/cap, deployment state machine | `game/src/core/contracts.py` | `game/tests/unit/core/test_contracts_missions.py`, `game/tests/integration/core/test_combat_vertical_slice.py` |
| Missions: sequential objectives, extraction gating, end-state classification | `game/src/core/missions.py` | `game/tests/unit/core/test_contracts_missions.py` |
| Progression: 1.5x XP curve, level-ups, specialization unlock thresholds | `game/src/core/progression.py` | `game/tests/unit/core/test_progression_xp.py` |
| Host-authoritative session state model: handshake versions, lock-in gating, 1 host + 6 clients max, late-join rejection, host-loss ending, disconnect freeze | `game/src/net/transport.py` | `game/tests/unit/core/test_net_session.py`, deterministic harness |
| App screen flow model: Hub -> Armory -> Mission -> Results -> Hub | `game/src/app/main.py` | `game/tests/integration/core/test_ui_integration.py` |
| Content loaders + validation for eras (3), weapons (5), enemies (5), missions (3) | `game/src/content/loaders.py`, `game/data/*.json` | `game/tests/integration/content/test_loaders_validation.py`, `tools/validate_content.py` |
| Local save system: schema v2, atomic write, backups, corruption errors, journal helpers, recovery, mercenary identity and active-merc persistence | `game/src/platform_services/save.py`, `game/src/core/roster.py` | `game/tests/integration/platform_services/test_save_service.py`, `test_mercenary_persistence.py`, integration tests |
| Structured JSONL logging helper | `game/src/platform_services/logging.py` | `game/tests/unit/platform_services/test_logging.py` |
| Deterministic multiplayer scenario harness (in-process state machine; no sockets/Godot) | `game/tests/harness/test_multiplayer.py` | 5 passing scenarios, pytest + CI `multiplayer` job |
| Repo guardrails, content validator, dev CLI | `tools/check_architecture.py`, `tools/validate_content.py`, `tools/dev.py` | `game/tests/unit/tools/test_repo_guardrails.py` |
| Coverage gate: branch coverage over `game/src` >= 95% | `.coveragerc`, `tools/dev.py coverage` | CI `coverage` job; current measured baseline ~99.2% |
| Deterministic 3D asset generator: 54 models (5 world weapons, 5 view weapons, 9 modular soldier parts, 3 full soldiers, 32 props/landmarks incl. village house/chapel/barn/well/haystack/cart/ruins/bunker/trench/artillery/wrecked truck/telegraph pole/tank trap/barbed wire/hedgerow/bush/rubble/stone wall/grass tuft) as OBJ + MTL with projected UVs and a muted palette | `tools/build_3d_assets.py`, `game/assets/models/` | `game/tests/unit/tools/test_build_3d_assets.py` (9 tests, including material palette, UV output, new-model scale, committed-asset drift check) |
| Deterministic procedural texture generator: 28 PNGs (tileable albedo detail + tangent-space normal maps for ground grass/mud/dirt, plaster, brick, concrete, wood, roof, metal, rock, foliage, fabric, water; 2:1 overcast sky panorama; soft smoke particle sprite) | `tools/build_textures.py`, `game/assets/textures/` | `game/tests/unit/tools/test_build_textures.py` (7 tests: PNG validity, normal maps, grounded variation, sky/smoke properties, determinism, drift check, CLI); imported by `godot --import` |
| Versioned release packaging and verification: deterministic `Janus-<version>.zip` + `Janus-<version>.json` manifest (schema v1, source state, file manifest, package hash) + `SHA256SUMS.txt`; offline stdlib-only build/verify CLI (`--repo-root`, `--out-dir`, `--verify`), tracked-file selection via `git ls-files` with deterministic filesystem fallback and generated-artifact exclusions | `tools/build_release.py` | `game/tests/unit/tools/test_build_release.py` (10 tests: reproducibility, include/exclude + fallback, git source state, manifest/checksums, tamper/missing-file/metadata detection, CLI build/verify, validation errors) |

### Godot 4.8 client

| Area | Location | Evidence / notes |
|------|----------|------------------|
| Godot project + autoloads (`GameState`, `SessionNet`, `NetSmokeDriver`) and scenes: Boot, Hub, Armory, Lobby, Mission, Results, Settings | `project.godot`, `game/src/ui/*.tscn`, `game/src/ui/*.gd` | `tests/unit/bootstrap_smoke_test.gd`, CI `godot-tests` |
| Playable 3D mission: WASD/mouse-look FPS controller, mouse capture with pointer-ignoring HUD/briefing, pause/briefing/results/focus mouse-mode transitions, raycast shooting, ammo/reload, objective interaction (hold E), sequential objectives, enemy chase/ranged/contact damage, reinforcement wave, downed/bleed-out/revive, extraction gating, failure/abort, results, mission-end lobby reset; 120m playable battlefield with staged spawn, village capture site, strongpoint eliminate site, east extraction field, spread enemies/reinforcements and long-range enemy approach | `game/src/ui/mission.gd`, `game/src/rules/mission_input.gd`, `game/src/app/game_state.gd`, `game/src/ui/results.gd` | `tests/unit/game_state_mission_test.gd`, `tests/unit/mission_rules_test.gd`, `tests/unit/mission_input_test.gd`, `tests/unit/model_assets_test.gd`, CI ENet mission smoke; manual playtest |
| Mercenary mission presentation: selected active merc drives player weapon/HP/HUD/briefing; modular ally models tinted by skin tone/uniform palette/helmet variant with primitive helmet/gear/class attachments; first-person sleeves tinted; co-op ally visuals use roster mercs | `game/src/ui/mission.gd`, `game/src/rules/identity_rules.gd` | `tests/unit/mercenary_visuals_test.gd`, `tests/unit/model_assets_test.gd` |
| Mission world visuals using imported models and procedural textures: player/ally/enemy/officer characters with limb animation, world/view weapons, muzzle flash/light, reload/casing/hit FX, corpses, crates/barrels/sandbags, village houses/chapel/barn/well/haystack/cart/ruins/bunker/trenches/artillery/watchtower/tank traps/barbed wire/wrecked trucks/telegraph poles/hedgerows/bushes/rubble/stone walls/fences/dead trees, textured ground/fields/roads with normal detail, wet mud/puddles/craters/ruts, MultiMesh perimeter treeline plus grass/rock/bush scatter, overcast panorama sky, filmic tonemap/desaturated grade, layered fog/aerial haze, low angled soft sun shadow/fill, muted lantern lights, CPUParticles smoke/embers/dust motes, restrained objective/extraction markers and beacon | `game/src/ui/mission.gd`, `game/assets/models/*.obj` + `*.mtl`, `game/assets/textures/*.png` | `tests/unit/model_assets_test.gd` (model materials, UVs, new landmarks, map bounds/spread, world build, spawn/objective/extraction/enemy/reinforcement clearance), `tests/unit/mission_realism_test.gd` (textures, muted palettes, environment settings, material recipes, textured/prepared meshes, scatter determinism/clearance, particles, muted markers); primitive fallbacks remain if imported assets are missing |
| 3D model import pipeline: imported OBJ becomes multi-surface `ArrayMesh` with embedded `StandardMaterial3D` materials; CI runs `godot --headless --path . --import --quit`; `update.ps1` imports after updates; boot retries import on first launch if assets are not yet imported | `game/assets/models/`, `boot.gd`, `update.ps1`, `.github/workflows/ci.yml` | `tests/unit/model_assets_test.gd`; local missing-import boot probe; generated `*.import`/`*.uid` files are ignored |
| Godot local save/load (`user://` profile, schema v2-compatible JSON), starter roster, generated identity fields preserved, legacy v2 roster entries without identity migrate deterministically on load, permadeath pruning, active-merc selection persisted, contract reveal/deploy gating, local journal entries | `game/src/app/save_service.gd`, `game/src/app/game_state.gd`, `game/src/rules/mercenary_data.gd` | `tests/unit/save_service_test.gd`, `tests/unit/game_state_test.gd`, `tests/unit/game_state_mission_test.gd` |
| Godot mercenary identity/appearance runtime: deterministic seeded name/callsign/origin/appearance generation, duplicate avoidance per roster, class model variants, active-merc selection, legacy save migration | `game/src/rules/identity_rules.gd`, `game/src/rules/mercenary_data.gd`, `game/src/rules/roster_rules.gd`, `game/src/app/game_state.gd` | `tests/unit/mercenary_identity_test.gd`, `tests/unit/game_state_test.gd`, `tests/unit/save_service_test.gd` |
| Revamped Hub/Armory mercenary UX: reusable headless-safe 3D `MercenaryModelPreview` (SubViewport + camera/lights/WorldEnvironment + assembled modular ally soldier with skin/uniform/helmet material overrides, class weapon, helmet/gear/class attachments, drag/turntable, primitive fallback when assets are missing) shown in Hub showroom, Armory showroom, recruit reveal modal, 3D roster cards, Lobby/Results/Boot cards; generated portrait badge, name + callsign, class/role/rarity/level/XP/HP, origin/background, appearance summary, persisted selection, class-specific recruit action, reveal stats/role/rarity, loadout feedback, contract cards/brief/deploy checklist, and results 3D squad manifest | `game/src/ui/hub.gd`, `game/src/ui/armory.gd`, `game/src/ui/mercenary_model_preview.gd`, `game/src/ui/mercenary_portrait.gd`, `game/src/ui/results.gd`, `game/src/ui/lobby.gd` | `tests/unit/mercenary_ui_test.gd`, `tests/unit/mercenary_model_preview_test.gd`, `tests/unit/ui_screens_revamp_test.gd`, `tests/unit/mercenary_identity_test.gd` |
| Shared command-post UI theme: palette/typography/spacing constants, panel/card/button variants (primary/secondary/ghost/danger/cards/class cards with hover/focus/disabled states), chips/badges, progress bars, gradient backdrop, screen margins, headers, dividers, reusable labels/section titles; applied across Boot (visual layout only; updater logic unchanged), Hub, Armory, Lobby, Results, Settings | `game/src/ui/ui_theme.gd`, `game/src/ui/boot.gd`, `game/src/ui/hub.gd`, `game/src/ui/armory.gd`, `game/src/ui/lobby.gd`, `game/src/ui/results.gd`, `game/src/ui/settings.gd` | `tests/unit/ui_theme_test.gd`, `tests/unit/ui_screens_revamp_test.gd` |
| Godot content service + rules/data classes (parallel GDScript rules/content for runtime, including identity/appearance tables and migration, contract `mission_id` + bound/legacy mission resolution, enemy composition summaries) | `game/src/app/content_service.gd`, `game/src/rules/*.gd`, `game/data/*.json` | `tests/unit/content_service_test.gd`, `tests/unit/roster_rules_test.gd`, `tests/unit/mercenary_identity_test.gd`, `tests/unit/contract_mission_binding_test.gd` |
| Contract-to-mission runtime binding: `GameState.new_contracts` binds 2-3 distinct era mission records (seedable, fallback when era has no missions); Armory cards/detail show bound mission name/setting/enemy forces/objectives; Mission resolves the bound mission and shows its name + enemy composition in briefing/HUD; Results shows bound mission name; legacy/debug contracts without `mission_id` fall back to `pick_mission_for_era`/contract-id resolution | `game/src/app/game_state.gd`, `game/src/rules/contract_rules.gd`, `game/src/rules/contract_data.gd`, `game/src/app/content_service.gd`, `game/src/ui/armory.gd`, `game/src/ui/mission.gd`, `game/src/ui/results.gd` | `tests/unit/contract_mission_binding_test.gd`, `tests/unit/content_service_test.gd`, `tests/unit/ui_screens_revamp_test.gd`, `tests/unit/mission_rules_test.gd` |
| Godot ENet LAN lobby/session flow: host/join, `VERSION`-derived same-version + protocol handshake (clear mismatch rejection), lock-in/start signaling, 1 host + 6 clients, late-join rejection while mission is active without altering existing roster/session state, host-authoritative objective/extract/enemy-damage/fail-result/abort + player HP/damage/downed-dead/revive RPCs, basic position/yaw sync, enemy/objective/player-state snapshots, disconnect handling | `game/src/net/session_net.gd`, `game/src/ui/lobby.gd`, `game/src/ui/mission.gd`, `game/src/app/net_smoke_driver.gd`, `project.godot` | `tests/unit/session_net_test.gd` (version resolution/mismatch and join-decision helpers), CI `net-smoke` (`--auto` lobby + `--auto --mode mission`) using real headless ENet; manual 2-PC checklist in `docs/context/NET_SMOKE.md` |
| GDScript test runner + unit suite (21 files, 156 tests) | `tests/run_tests.gd`, `tests/framework/*`, `tests/unit/*_test.gd` | Run locally via `python tools/dev.py godot-test`; CI `godot-tests` job |
| Shared brand emblem (`logo.svg`) and multi-size Windows icon (`janus.ico` 16-256 px) used by the client window/menus, desktop shortcut, installer EXE, README, and GitHub Pages | `game/assets/logo.svg`, `game/assets/janus.ico`, `site/logo.svg`, `site/favicon.svg`, `site/janus.ico` | `game/tests/unit/tools/test_brand_assets.py`, `tests/unit/bootstrap_smoke_test.gd` |
| 2-step hidden-window in-game updater: Check for Updates runs `update.ps1 -CheckOnly` asynchronously (VERSION comparison plus git HEAD/remote commit check for main installs so new commits are detected even when VERSION matches, with git SHA fallback); Update & Restart enabled only when an update exists; `wscript.exe` + `launch-hidden.vbs` launches `update.ps1 -StatusFile` with run-id status JSON including 0-100 progress, terminal error/trap/timeout handling, streamed zip-download MB/percent progress, extraction/apply/import stages, atomic status writes, and hidden auto-relaunch via `Play Janus.cmd` (source/dev executable fallback); git pull/zip overlay, `--import --quit`, and desktop shortcut icon refresh complete before done | `game/src/ui/boot.gd`, `game/src/ui/updater_launcher.gd`, `launch-hidden.vbs`, `update.ps1`, `VERSION` | `tests/unit/updater_launcher_test.gd`; `game/tests/unit/tools/test_updater_scripts.py`; local hidden-launcher marker/probe (`IsWindowVisible=false`) and temp-fixture `-CheckOnly` smoke; `update.ps1` syntax parse verified; `VERSION` currently `0.1.0-playtest.11` |
| Windows single-EXE installer (Janus emblem icon) + desktop shortcut (Janus icon) + `Play Janus.cmd` launcher | `tools/installer/Installer.cs`, `site/Janus-Setup.exe`, `game/assets/janus.ico`, `site/janus.ico`, `install.ps1` | Manual smoke; `test_brand_assets.py` verifies icon wiring; installer rebuilt with embedded emblem |
| Player-facing GitHub Pages download/landing page using the shared logo/favicon | `site/index.html`, `site/*.svg`, `site/*.ico`, `site/Janus-Setup.exe`, `.github/workflows/pages.yml` | Published via Pages workflow; `test_brand_assets.py`; manual/visual check |

## Partial / Not Implemented Yet

- **Full co-op gameplay replication/reconnect:** basic position/yaw sync and host snapshots exist, but interpolation/prediction, full combat replication, mid-mission disconnect freeze/removal semantics, late-session reconnect state sync, and matchmaking are not implemented. Automated headless ENet smoke passes; a real 2-PC LAN playtest has not been completed.
- **Content breadth:** WWII has 3 playable contracts bound to 3 mission records (`wwii_patrol`, `wwii_strongpoint`, `wwii_supply_raid`) with mission-specific enemy compositions; objective templates/map layout/encounters are still shared and data-driven mission/encounter schema is pending V1-004. Ancient/Medieval eras exist in `eras.json` but have no playable mission content (contract generation falls back cleanly when an era has no missions).
- **Enemy AI:** simple chase/strafe/ranged/contact behavior only; no pathfinding, cover use, or squad tactics.
- **Installed updater end-to-end smoke:** hidden launcher/status/check mechanics are covered by automated tests and local marker/fixture runs; a full self-update + auto-relaunch against a real installed copy still requires manual playtest verification. Versioned release artifacts with manifest/checksums can now be built and verified locally (`tools/build_release.py`), but the installer (`site/Janus-Setup.exe`/`tools/installer/Installer.cs`) still fetches the `main` archive and `update.ps1` does not yet consume the release ZIP/checksum/manifest feed; that integration and install smoke remain V1-092 follow-up work.
- **Audio/music/SFX:** not included (focus is gameplay feel and visual clarity).
- **Runtime flags parser, debug overlay, JSON Schema files under `game/schemas/`:** not implemented; loaders validate inline.
- **GDScript/Godot coverage tooling:** not implemented; the 95% branch coverage gate measures Python `game/src` only. GDScript correctness is covered by the 156-test suite and ENet smoke.
- **Visual polish:** the playable mission now uses an overcast, textured 120m layered WWII battlefield (procedural albedo+normal detail maps, prepared surface overrides, panorama sky, filmic desaturated grade, dense fog/aerial haze, soft low sun/fill, practical lanterns, restrained markers, CPUParticles dust/smoke/embers, expanded village/chapel/barn/strongpoint/wreck/field dressing with MultiMesh foliage/rock scatter and 54 deterministic models); mercenary identity drives material/attachment variants on the existing modular ally models, and menu screens show them via lightweight turntable/drag 3D previews and a shared UI theme. Still partial: manual visual/perf QA on real GPUs, character/weapon animation beyond simple limb swings, enterable building interiors, destructible cover, new exported character meshes/rigs, per-client multiplayer appearance replication, and audio/SFX. GL Compatibility remains the renderer, so SSAO/SSR/volumetric-fog style effects are intentionally not relied on.

## Verification Baseline

All commands below currently pass locally and in CI where applicable:

```bash
python tools/dev.py verify
python tools/dev.py test
python tools/dev.py coverage
python game/tests/harness/test_multiplayer.py
python tools/dev.py godot-test
python tools/dev.py net-smoke --auto
python tools/dev.py net-smoke --auto --mode mission
```

Python commands need only Python 3.13+ and `tools/requirements.txt`. Godot 4.8
is required for `godot-test`/`net-smoke` (set `GODOT_BIN` or pass `--godot`).
GitHub Actions runs `static`, `unit-integration`, `coverage`, `multiplayer`,
`godot-tests` (imports assets first), and `net-smoke` (imports assets first,
runs lobby + mission smoke); aggregate required check `ci-required` requires all
to pass.

## Known Constraints

- The pure-Python core stays deterministic and engine-independent; Godot runtime
  rules/content are a parallel GDScript implementation, not a replacement for the
  Python source of truth.
- Save data lives under `JANUS_SAVE_DIR`/`~/.janus` for Python services and under
  Godot `user://` (`%APPDATA%\Godot\app_userdata\Janus`) for the client; no cloud,
  accounts, telemetry, or paid services.
- Zero recurring operating cost remains a hard requirement.
- Godot resource import is required before loading models. Generated `.import`
  files and new `.uid` sidecars are ignored and should not be committed; run the
  import step before launching/testing against new assets (CI, `update.ps1`, and
  `boot.gd` also perform it).
