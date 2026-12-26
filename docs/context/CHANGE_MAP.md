# Change Map - Implemented Coverage

**Last updated:** 2026-12-26

Use this map to find where a feature lives and which tests must be updated when
changing it. Status must match `docs/context/CURRENT_STATE.md`.

## Python Core Rules (Implemented)

| Feature | Source | Primary tests |
|---------|--------|---------------|
| Roster cap (3), class capacities (4/3/2/3), recruit rarity (1/15 rare, 80% common, level bonus) | `game/src/core/roster.py` | `game/tests/unit/core/test_roster_recruitment.py` |
| Deterministic mercenary identity/appearance generation (names, callsigns, origin/background, skin tone, uniform palette, helmet/gear/class variants, uuid seed, duplicate avoidance) + identity persistence | `game/src/core/identity.py`, `game/src/core/roster.py` | `game/tests/unit/core/test_identity.py`, `test_roster_identity.py`, `game/tests/integration/platform_services/test_mercenary_persistence.py` |
| Damage ranges, armor reduction (25%/point, min 1), friendly-fire invariant, downed <25%, bleed-out, support revive | `game/src/core/combat.py` | `game/tests/unit/core/test_combat_damage.py` |
| Contract offering (2-3 options, hidden fields), reward multiplier (+10%/level, cap 1.5x), deployment lifecycle | `game/src/core/contracts.py` | `game/tests/unit/core/test_contracts_missions.py` |
| Mission objectives in sequence, extraction requires all objectives, end states, unresolved = aborted | `game/src/core/missions.py` | `game/tests/unit/core/test_contracts_missions.py` |
| XP curve (100 * 1.5^(level-1)), total XP, multi-level ups, specialization thresholds | `game/src/core/progression.py` | `game/tests/unit/core/test_progression_xp.py` |
| Session handshake versions, lock-in gating, 1 host + 6 clients max, late-join reject, host-loss end, disconnect freeze | `game/src/net/transport.py` | `game/tests/unit/core/test_net_session.py` |
| Screen state machine Hub/Armory/Mission/Results | `game/src/app/main.py` | `game/tests/integration/core/test_ui_integration.py` |

## Content and Platform (Implemented, Python)

| Feature | Source/data | Primary tests |
|---------|-------------|---------------|
| Eras (3), weapons (5), enemies (5), missions (3) loading + validation, strict validation errors, missing/corrupt file errors | `game/data/*.json`, `game/src/content/loaders.py` | `game/tests/integration/content/test_loaders_validation.py`, `game/tests/integration/core/test_combat_vertical_slice.py`, `tools/validate_content.py` |
| Save schema v2, atomic save, changed-save backup, corruption/schema errors, journal helpers, backup recovery, mercenary identity + active-merc persistence | `game/src/platform_services/save.py`, `game/src/core/roster.py` | `game/tests/integration/platform_services/test_save_service.py`, `test_mercenary_persistence.py`, `game/tests/integration/core/test_paper_loop.py`, `game/tests/integration/core/test_ui_integration.py` |
| JSONL logging helper (levels, threshold filtering, output) | `game/src/platform_services/logging.py` | `game/tests/unit/platform_services/test_logging.py` |

## Harness, Assets, and Tooling (Implemented)

| Feature | Source | Primary tests |
|---------|--------|---------------|
| Deterministic multiplayer scenarios (`test_01`..`test_05`) | `game/tests/harness/test_multiplayer.py` | harness CLI + pytest; CI `multiplayer` job |
| Repository guardrails (no Markdown-as-code, no stubs, layer imports, required context/config files, valid JSON) | `tools/check_architecture.py` | `game/tests/unit/tools/test_repo_guardrails.py` |
| Content validation CLI | `tools/validate_content.py` | guardrail tests + `verify` |
| Coverage gate (branch coverage over `game/src`, `fail_under=95`) | `.coveragerc`, `tools/dev.py coverage` | CI `coverage` job, guardrail config test; current baseline ~99.2% |
| Dev CLI (`verify`, `test [paths]`, `coverage`, `godot-test`, `net-smoke`, `multi`/`test-multiplayer`) | `tools/dev.py` | local/CI invocation |
| Deterministic 3D model generator: 54 models as OBJ + MTL with projected UVs (incl. village_house, chapel, barn, well, haystack, cart, ruin_wall, bunker, trench, artillery, wrecked_truck, telegraph_pole, tank_trap, barbed_wire, hedgerow, bush, rubble_pile, stone_wall, grass_tuft, rock_cluster, fence, dead_tree), muted material registry, `--out/--check/--list` | `tools/build_3d_assets.py`, `game/assets/models/` | `game/tests/unit/tools/test_build_3d_assets.py` (9 tests: registry, materials, muted palette, UV/directives, new-model scale, roundtrip/drift check, CLI, committed asset sync) |
| Deterministic procedural texture generator: 28 PNGs (respectively tileable albedo + normal detail maps for ground grass/mud/dirt, plaster, brick, concrete, wood, roof, metal, rock, foliage, fabric, water; 2:1 overcast sky panorama; smoke puff sprite), `--out/--check/--list` | `tools/build_textures.py`, `game/assets/textures/` | `game/tests/unit/tools/test_build_textures.py` (7 tests: registry, PNG decode/channels, normal-map encoding, grounded variation, sky/smoke, determinism/drift, committed sync, CLI) |
| Shared brand emblem (`logo.svg`) + 7-size Windows ICO (`janus.ico`) + shortcut icon wiring/refresh (installer, `install.ps1`, `update.ps1`) | `game/assets/logo.svg`, `game/assets/janus.ico`, `site/logo.svg`, `site/favicon.svg`, `site/janus.ico`, `tools/installer/Installer.cs` | `game/tests/unit/tools/test_brand_assets.py` (SVG safety/shared copies, ICO sizes/PNG validity, Pages/project wiring, installer/updater shortcut icon); `tests/unit/bootstrap_smoke_test.gd` |
| Windows setup bootstrapper (.exe) with Janus icon that downloads repo + Godot 4.8 and creates desktop shortcut/launcher | `tools/installer/Installer.cs`, `site/Janus-Setup.exe`, `install.ps1` | manual smoke (compile/run), extracted EXE icon check |
| Player-facing GitHub Pages landing/download page using the shared logo/favicon | `site/index.html`, `site/logo.svg`, `site/favicon.svg`, `site/janus.ico`, `.github/workflows/pages.yml` | manual/visual check of published page; `test_brand_assets.py` |

## Godot 4.8 Client (Implemented / Partial)

| Feature | Source | Primary tests |
|---------|--------|---------------|
| Project/autoloads and menu loop (Boot -> Hub -> Armory -> Lobby -> Mission -> Results/Settings incl. pause, briefing, loadout/contract gating, permadeath/results messaging) | `project.godot`, `game/src/ui/*.tscn`, `game/src/ui/*.gd`, `game/src/app/game_state.gd`, `game/src/app/content_service.gd` | `tests/unit/bootstrap_smoke_test.gd`, `game_state_test.gd`, `game_state_mission_test.gd`, `content_service_test.gd` |
| Revamped Hub/Armory mercenary UX + 3D previews: headless-safe 3D mercenary model preview (SubViewport, lights/WorldEnvironment, assembled modular ally model with identity material overrides, class weapon, helmet/gear/class attachments, drag/turntable, primitive fallback) in Hub/Armory showrooms, recruit reveal modal, roster cards, Lobby/Results/Boot cards; class-specific recruit action, persisted selection, loadout feedback, contract cards/brief/deploy checklist, Results squad manifest | `game/src/ui/hub.gd`, `game/src/ui/armory.gd`, `game/src/ui/mercenary_model_preview.gd`, `game/src/ui/mercenary_portrait.gd`, `game/src/ui/results.gd`, `game/src/ui/lobby.gd`, `game/src/ui/boot.gd` | `tests/unit/mercenary_ui_test.gd`, `tests/unit/mercenary_model_preview_test.gd`, `tests/unit/ui_screens_revamp_test.gd`, `tests/unit/mercenary_identity_test.gd` |
| Shared UI theme/component helper applied to Boot (layout only), Hub, Armory, Lobby, Results, Settings (palette, typography, spacing, panels, card/button variants with hover/focus/disabled states, chips, progress bars, backdrop, headers) | `game/src/ui/ui_theme.gd` + screen scripts | `tests/unit/ui_theme_test.gd`, `tests/unit/ui_screens_revamp_test.gd` |
| Godot local save/load (`user://` profile, schema v2-compatible JSON, legacy v2 roster entries without identity migrate deterministically on load, valid identity fields preserved, active-merc selection persisted, journal) | `game/src/app/save_service.gd`, `game/src/app/game_state.gd`, `game/src/rules/mercenary_data.gd` | `tests/unit/save_service_test.gd`, `tests/unit/game_state_test.gd` |
| GDScript rules/data classes (runtime parallel port incl. deterministic identity/appearance generation and legacy-field defaults) | `game/src/rules/*.gd` | `tests/unit/*_rules_test.gd`, `tests/unit/mercenary_identity_test.gd` |
| 3D mission gameplay: FPS movement/look, mouse capture/focus/pause/briefing transitions, pointer-ignoring HUD, raycast shooting, ammo/reload, objective hold-E, enemies/animation/damage, reinforcements, downed/revive/bleed-out, extraction, fail/abort, 120m extended-layout battlefield with spread objectives/spawns and long-range enemy approach | `game/src/ui/mission.gd`, `game/src/rules/mission_input.gd`, `game/src/rules/mission_rules.gd`, `game/src/rules/combat_rules.gd` | `tests/unit/mission_input_test.gd`, `tests/unit/mission_rules_test.gd`, `game_state_mission_test.gd`, `tests/unit/model_assets_test.gd` (layout/spawn clearance), CI ENet mission smoke; manual playtest |
| Mercenary mission presentation: selected active merc drives player weapon/HP/HUD/briefing; modular ally models get material overrides for skin tone/uniform palette/helmet plus primitive helmet/gear/class attachments; first-person sleeves tinted; co-op ally visuals use roster mercs | `game/src/ui/mission.gd`, `game/src/rules/identity_rules.gd` | `tests/unit/mercenary_visuals_test.gd`, `tests/unit/model_assets_test.gd` |
| Realism-focused imported 3D assets in mission: character parts/soldiers (player/ally/enemy/officer), world/view weapons, muzzle flash/light, reload/casing/hit FX, corpses, crates/barrels/sandbags/hut/radio/watchtower/flag/smoke/beacon/objective landmarks, village houses/chapel/barn/well/haystack/cart/ruins/bunker/trenches/artillery/tank traps/barbed wire/wrecked trucks/telegraph poles/hedgerows/bushes/rubble/stone walls/rock clusters/fences/dead trees, textured ground/fields/roads/mud/puddles/craters with albedo+normal maps, overcast panorama sky, filmic desaturated grade, layered fog/aerial haze, soft low sun/fill, muted lanterns and markers, CPUParticles smoke/embers/dust, MultiMesh treeline plus grass/rock/bush scatter; primitive fallbacks if models missing | `game/src/ui/mission.gd`, `game/assets/models/*.obj` + `*.mtl`, `game/assets/textures/*.png` | `tests/unit/model_assets_test.gd` (OBJ/MTL sources, imported multi-surface meshes/materials, expected materials, new landmark materials/UVs, weapon/content coverage, mission lookup/mapping, view/fallback, character/prop fallback, map bounds/spread, world build/spawn clearance), `tests/unit/mission_realism_test.gd` (textures import, muted palettes, panorama/fog/filmic environment, material recipes, prepared meshes, textured ground, scatter determinism/road clearance, particles/landmarks, muted objective/extraction markers) |
| Model import flow: CI `--import` before Godot jobs; `update.ps1` imports after updates; boot-time `--import` retry if imported resources are absent | `.github/workflows/ci.yml`, `update.ps1`, `game/src/ui/boot.gd` | local missing-import boot probe; CI Godot jobs; GDScript model asset tests |
| Real ENet LAN lobby/session flow (host/join, handshake versions, lock-in/start, 1 host + 6 clients, late-join reject, objective/extract/enemy-damage/fail/abort + player HP/damaged/downed/dead/revive RPCs, basic transform sync, snapshots, disconnect handling, lobby reset) | `game/src/net/session_net.gd`, `game/src/ui/lobby.gd`, `game/src/ui/mission.gd`, `game/src/app/net_smoke_driver.gd`, `project.godot` | `tests/unit/session_net_test.gd`, CI `net-smoke` (`--auto` lobby + `--auto --mode mission`); manual checklist `docs/context/NET_SMOKE.md` |
| 2-step hidden-window updater (async `-CheckOnly` VERSION check plus git HEAD/remote commit check for main installs so new commits are detected even when VERSION matches; Update & Restart only when an update exists; `wscript.exe` + `launch-hidden.vbs` hidden launch; run-id status JSON with terminal errors/timeouts; git pull/zip overlay + `--import --quit` + shortcut refresh before done; hidden `Play Janus.cmd`/exe auto-relaunch) | `game/src/ui/boot.gd`, `game/src/ui/updater_launcher.gd`, `launch-hidden.vbs`, `update.ps1`, `VERSION` | `tests/unit/updater_launcher_test.gd`, `game/tests/unit/tools/test_updater_scripts.py`; local hidden-launcher/fixture checks; `update.ps1` syntax parse |
| GDScript test runner + suite (20 files, 132 tests) | `tests/run_tests.gd`, `tests/framework/*`, `tests/unit/*_test.gd` | CI `godot-tests` job |

## Partial / Not Implemented

- Full real ENet gameplay replication/state sync beyond current RPC/snapshot set, reconnect state sync, matchmaking; manual real 2-PC LAN validation still pending.
- Playable content for Ancient/Medieval eras (data exists only); advanced enemy AI/pathfinding/cover (current chase is direct steering); audio/music; runtime flags, debug overlay, JSON Schema files; GDScript/Godot coverage tooling.
- Visual/identity follow-ups: menu 3D previews use static modular poses with turntable/drag rotation (no skeletal/idle/weapon animations or posed renders yet); manual visual/perf QA on real GPUs (GL Compatibility renderer); character/weapon animation beyond simple limb swings; enterable building interiors; destructible/explosive cover; richer prop animation; new exported character meshes/rigs; per-client mercenary appearance replication over ENet; and audio/SFX.

When any planned item is implemented, update this table and
`docs/context/CURRENT_STATE.md` in the same PR.
