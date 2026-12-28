# Janus Project Structure

**Status:** Current (pure-Python core + runnable Godot 4.8 client; multi-era architecture foundations seeded; WW1 trench mission runtime wired into normal solo flow via data-driven flow/loading/result seams)
**Last updated:** 2026-12-28

## Directory Layout

```
AGENTS.md                       Canonical agent rules and merge gate
README.md, CONTRIBUTING.md      Setup and contribution policy
project.godot                   Godot 4.8 project root (main scene: Boot)
pytest.ini                      pytest config (pythonpath=game/src)
.coveragerc                     coverage.py config (branch coverage, fail_under=95)
tools/
  dev.py                        Dev CLI: verify, test, coverage, godot-test, net-smoke, multi
  check_architecture.py         Guardrails: layers, stubs, docs-as-code, config/context files
  validate_content.py           Validate game/data JSON via production loaders
  validate_standards.py         Validate next-era WW1 standards manifest, docs and spike references
  perf_probe.py                 Reproducible GPU-gated Forward+ station probe + baseline compare
  perf/stations/                Fixed station-list JSON files (integrated bay; future trench mission)
  ww1_perf/validate_perf_budgets.py Deterministic WW1 structural performance budget validator
  spikes/                       One-off WW1 spike prototype scripts (not production runtime)
  build_3d_assets.py            Deterministic OBJ+MTL generator for 32 3D models
  requirements.txt              Python dev/test dependencies (pytest, coverage)
  installer/Installer.cs        Single-file Windows setup bootstrapper source
game/
  README.md                     Game directory overview
  assets/
    models/                     Generated OBJ + MTL models (weapons, view weapons, soldiers, props)
    logo.svg, janus.ico         UI logo and Windows icon
  data/
    era_profiles.json           Multi-era profile registry (WW1 profile: theme/copy/factions/map/runtime/audio/preload/save metadata)
    eras.json                   Eras, factions, environments, weapons
    weapons.json                Weapon stats
    enemies.json                Enemy archetypes
    maps.json                   Shared 2 km historically inspired map, 4 large POIs, elevation heightfield, roads/fields/water/POIs
    missions.json               Active mission records bound to map/site/weather/enemies/objectives (runtime kind/scene resolved via era profile mapping)
  src/
    core/                       Pure deterministic rules, stdlib only
      roster.py                 Roster, recruitment rarity, class capacity, identity integration
      identity.py               Deterministic names, callsigns, origins, appearance tables/generation
      combat.py                 Damage, armor, downed/bleed-out, revive
      ballistics.py             Recoil, spread, hit zones, location damage, falloff
      contracts.py              Offering generation, deployment lifecycle
      missions.py               Sequential objectives, extraction, end state
      progression.py            XP curve, level-up, specializations
    content/
      loaders.py                Load + validate JSON content
      era_profiles.py           Multi-era profile schema validation, registry, contract/loading-plan resolvers
      ww1_validation.py         Strict WW1 sector/roles/missions/identity validation
    platform_services/          Local platform I/O (never shadow stdlib "platform")
      save.py                   Atomic save, backups, errors, journal
      logging.py                Structured JSONL logging helper
    net/
      transport.py              Pure-Python host-authoritative session model
      session_net.gd            Godot/ENet LAN session wrapper (host/join/lock-in/mission RPCs)
    app/
      main.py                   Pure-Python screen flow state machine (Deploy/HUB -> Contracts -> Armory -> Loading -> Mission -> Results -> HUB)
      audio_manager.gd          Legacy WW2 audio autoload (Master/Music/SFX/Ambient/UI, small pools, loops, settings) - untouched
      ww1_audio_runtime.gd      Standalone WW1 audio runtime module (manifest bus graph/pools/LOD/occlusion/beds/ducking; not autoload-wired yet)
      game_state.gd             Godot runtime state/autoload (roster, recruit candidates, appearance customization, shell tab requests)
      content_service.gd        Godot content loader service (maps/missions/enemies)
      save_service.gd           Godot local save service
      net_smoke_driver.gd       Automated headless ENet smoke driver
    rules/                      GDScript rules/data classes for the Godot runtime
      audio_rules.gd            Legacy WW2 audio settings/catalog/mapping rules
      ww1_audio_rules.gd        Pure WW1 audio runtime rules (taper, tiers, cooldown, payload, logical layers)
      mission_layout.gd         Pure map/site/mission layout resolver + legacy fallback
      mission_rules.gd          Objective sequence/extraction rules
      battlefield_rules.gd      Deterministic seeded two-sided sector battle simulation
      terrain_height.gd         Deterministic analytic terrain elevation sampler (Python parity)
      story_copy.gd             Central company-voice briefing/onboarding/outcome copy catalog
      onboarding_rules.gd       Pure persisted onboarding state (seen/don't-show-again/replay)
      contextual_help.gd        Pure rate-limited in-mission hint selection
      strategic_map_rules.gd    Static WW1 Ancre/Juniper trench map pin positions/labels for Orders map (multi-era map renderer deferred)
      era_profile.gd            Era profile schema validation/accessors/mission runtime kind+scene resolution
      era_registry.gd           Multi-era registry: theme/copy/factions/content/audio/save/preload/mission/contract/loading-plan resolution + neutral fallback
      era_context.gd            Cached EraRegistry accessor for flow/loading/contract/result helpers + test registry override
      mission_runtime_registry.gd Data-driven runtime/flow scene resolution through EraRegistry profile runtime maps (flow scene + legacy multiplayer fallback)
      mission_flow_rules.gd     Era-agnostic contract/mission/era options, deterministic seed, normalized janus-mission-result-v1 mapping + apply-to-GameState progression/permadeath/journal
      loading_rules.gd          Pure loading plan/runtime scene routing/progress/stage/failure helpers (EraRegistry preload manifest + mission data driven)
    ui/                         Godot scenes/scripts: Boot, tabbed Command shell (hub.tscn: Deploy/Mercenaries/Recruit/Contracts/Armory/Multiplayer tabs), platform bays, tactical contracts map, Loading, Lobby (reusable LobbyPanel), Mission, Results, Settings, Profile, onboarding/field-manual overlay, shared UITheme + procedural operations-table backdrop/command glyphs + 3D mercenary model preview
      command_backdrop.gd       Procedural operations-table backdrop (map/grid/lamp/grain/watermarks/vignette; low-rate flicker disabled in reduced motion)
      command_glyph.gd          Procedural line/silhouette glyph set for tabs/classes/kits/objectives/status/onboarding icons
      era_theme_tokens.gd       Data-driven era palette/font/glyph/label tokens + neutral fallbacks + Theme application helper
      battlefield_runtime.gd    LOD ambient battle actors, FX/feed hooks, host snapshot RPC
      profile.gd                Local-only profile/save/backup/journal/diagnostics screen
      onboarding_overlay.gd     Skippable onboarding + replayable field manual overlay
      platform_bay.gd           Numbered platform bay (static unarmed 3D preview or open/remote placeholder)
      tactical_map.gd           Custom-drawn WW1 Ancre/Juniper trench blueprint map control (multi-era map renderer deferred)
      loading.gd / loading.tscn Full-screen loading transition (era-profile resource plan, progress/timeout/failure/retry, solo mission-flow or multiplayer runtime handoff)
      mission_flow.gd/.tscn     Generic mission flow host: configures/instantiates data-selected runtime, generic options interface, pause/resume/abort guard, normalized result -> GameState -> results handoff
      lobby_panel.gd            Reusable LAN lobby panel embedded in shell Multiplayer tab and lobby.tscn wrapper
      perf_overlay.gd           Reusable hidden-by-default F3 debug performance overlay (headless-safe, throttled; lab-wired only)
      trench_mission.tscn/.gd   Lean solo WW1 Juniper Trench mission runtime (assault + defense, both sides; wired into normal solo flow via mission_flow; minimal flow_mode/override_seed/configure_runtime hooks)
      trench_player.gd          First-person heavy-sim player controller reusing Feel Lab rig/audio + movement/timeline rules
      trench_enemy_actor.gd     LOD enemy presenter (cached GLB templates, AnimationTree locomotion, near-only weapon IK overlay)
      trench_fx.gd              Pooled tracer/muzzle/billboard-smoke/impact/explosion FX
      trench_mission_hud.gd     Khaki/brass mission HUD, briefing/debrief overlays, damage vignette
      trench_compass.gd         Compass strip + objective bearing/range marker
      ww1_trench_mission_rules.gd (rules/) Pure side mirroring, ammo/reserve, player vitals/no-FF/bleed, rosters, hit math, snapshot validation
      mission.gd / mission.tscn Legacy WW2 mission scene/world retained for ENet LAN co-op path, net-smoke and its tests/probes until WW1 co-op replication; not the default solo mission
  lookdev/
    integrated_bay/             Gate 1 integrated look-dev bay scene/scripts + station bench hook
    perf_baselines/             Committed same-machine reference performance baselines
  tests/
    unit/core/                  Module-level tests
    parity/                     Shared Python/GDScript golden fixtures (rewards, combat ballistics, terrain heights)
    unit/platform_services/     Logging service unit tests
    unit/tools/                 Tooling/guardrail/asset-generator tests
    unit/content/               Environment asset + multi-era profile registry tests
    fixtures/multi_era/         Synthetic second-era profile fixture (test data only; never production content)
    integration/core/           Cross-module + filesystem tests
    integration/content/        Loader validation / failure-mode tests
    integration/platform_services/ Save persistence/backup/recovery tests
    harness/test_multiplayer.py Deterministic scenario CLI
    test_runner.py              Convenience runner for unit+integration
tests/
  run_tests.gd                  Headless GDScript test entrypoint
  framework/                    Minimal GDScript test framework
  fixtures/                     Test-only fixtures (synthetic second-era catalog for flow seam tests)
  unit/                         GDScript unit tests (rules, services, mission models/assets, mission flow seams)
docs/
  ARCHITECTURE.md               This file
  PLAYTEST.md                   Player-facing test checklist
  context/                      Required agent context files
    AGENTS.md                   Environment/tooling details
    CURRENT_STATE.md            Implemented vs planned (source of truth)
    CHANGE_MAP.md               Feature -> source -> test map
    STATE_OWNERSHIP.md          State ownership + layer mapping
    INVARIANTS.md               Unbreakable game rules
    COMMANDS.md                 Exact local/CI commands
    NET_SMOKE.md                ENet 2-instance manual/automated checklist
  design/                       Design specs and ADRs (some are design-only)
    NEXT_ERA_CARRYOVER.md       WW1 pivot ledger: carry forward / retire / migration / open decisions (multi-era amendment)
    MULTI_ERA_ARCHITECTURE.md   Canonical multi-era contract: company/era/contract/runtime/save/UI/migration (WW1 first, not only era)
    MULTI_ERA_DROP_IN_GUIDE.md  Drop-in checklist/template + synthetic-era test fixture usage
    WW1_QUALITY_STANDARDS.md    Binding WW1 approach, quality, LOD and performance standards
    WW1_PERF_GATE.md            Reproducible probe, committed baseline, F3 overlay and structural budget guardrails
    WW1_VERTICAL_SLICE.md       WW1 slice definition, gates 0-5, Look-Dev/Feel Labs and build order
    ww1_standards.json          Canonical numeric budgets/gates validated by tools/validate_standards.py
  spikes/                       Seven committed WW1 feasibility spike reports + index (evidence only)
tools/audio_spike_analysis.py   Spike-only WAV acoustic analyzer (not production audio generation)
site/                           GitHub Pages landing/download page + installer artifact
.github/
  workflows/ci.yml              static, unit-integration, coverage, multiplayer, godot-tests, net-smoke, ci-required
  workflows/pages.yml           GitHub Pages deploy
  PULL_REQUEST_TEMPLATE.md      Merge checklist
```

## Layer Dependency Rules

Enforced by `tools/check_architecture.py` during `dev.py verify`:

| Layer | May import | Responsibility |
|-------|------------|----------------|
| `core` | stdlib, `core` | Pure deterministic game rules |
| `content` | stdlib only | Load/validate JSON content |
| `platform_services` | stdlib only | Local filesystem/logging I/O |
| `net` | stdlib, `core` | Host-authoritative session model + Godot ENet wrapper |
| `app` | stdlib + internal layers | Orchestration/state composition |

Additional enforced rules:
- No third-party imports in `game/src/` production code.
- Package names under `game/src/` must not shadow Python stdlib modules.
- No placeholder production functions/classes (`pass`/`...`/`NotImplementedError`).
- No Markdown artifacts in `.py`/`.gd` source.
- All `game/data/*.json` must parse as non-empty objects and validate via loaders.
- Required context files and config files (`.coveragerc`, `tools/requirements.txt`)
  must exist.
- Branch coverage over `game/src` must be >= 95%, enforced by `.coveragerc`
  (`fail_under = 95`) via `python tools/dev.py coverage` and the CI `coverage`
  job. Do not lower the threshold; add tests instead.

## Implemented vs Planned Runtime

- **Implemented:** Python core/content/platform/net/app modules tested via pytest,
  the deterministic in-process multiplayer harness, and branch coverage >= 95%.
  Runnable Godot 4.8 project with themed menu screens (shared `UITheme`,
  3D mercenary platform bays/previews using rigged era characters and
  modular fallbacks, tabbed command shell with Deploy/Mercenaries/Recruit/
  Contracts/Armory/Multiplayer tabs, custom tactical contracts map, loading
  transition, debrief Results, reusable Lobby panel, Settings, local
  Profile/Saves & Diagnostics), a
  skippable first-run onboarding/field-manual overlay with in-mission contextual
  hints, a shared 2 km x 2 km historically inspired battlefield with four large POIs and
  data-defined mission sectors and 4 bound missions, deterministic playable
  terrain elevation (8 m heightfield mesh + trimesh collision, graded routes/
  pads, conforming ground/water overlays, grounded gameplay/site positions),
  local saves, imported OBJ/MTL 3D models with primitive fallbacks, seamless
  1.5 km outer vista terrain, real ENet LAN session flow/smoke, GDScript suite,
  and 2-step auto-relaunch updater. The WW1 stream adds a reproducible
  GPU-gated perf probe, committed integrated-bay baseline, deterministic
  structural budget validator in `dev.py verify`, and a reusable hidden-by-default
  F3 debug performance overlay wired into the look-dev lab (not the shipped
  WW2 mission/UI).
- **Multi-era foundations (seeded 2026-12-28):** `game/data/era_profiles.json`
  + Python `content/era_profiles.py` + GDScript `rules/era_profile.gd`/
  `era_registry.gd` + `ui/era_theme_tokens.gd` validate/resolve era profile
  theme, copy, factions, content paths, audio manifest, preload manifest,
  mission runtime scenes, contract descriptors and loading plans; a synthetic
  test-only era fixture proves the resolvers work without WW1 hardcodes. Shared
  UI/data/flow scripts are not yet wired to these helpers; save schema v4
  (company global + per-era buckets) and era-selector UX are pending. See
  `docs/design/MULTI_ERA_ARCHITECTURE.md`.
- **Planned (not present):** full ENet gameplay replication/reconnect and
  matchmaking, advanced enemy AI/pathfinding, runtime flags, main-game debug
  overlay wiring, JSON Schema files, Godot/GDScript coverage tooling, additional
  objective kinds/encounter scripts, larger multi-kilometre chunked/streamed
  maps and vehicles (ADR-0006 deferred), multi-era shared-component migration
  (UI tokens, StoryCopy/ContentService/ContractRules/identity/audio, map
  renderer registry, MissionResult/MissionRuntimeRegistry wiring, save v4,
  WW1 era-pack directory move). Synthetic generated audio, pooled
  playback, ambient/music layers, mission/UI hooks and persisted
  audio/video/accessibility/keybind settings exist; manual listening QA,
  recorded foley/VO and full audio mixing polish remain pending.

## Background Runtime Rules

- Python tests stay deterministic and do not require Godot, network, or sleeps.
- GDScript tests and ENet smoke run headless with Godot 4.8 (`GODOT_BIN` or
  `--godot` locally; CI installs Godot 4.8).
- Godot must import model resources before loading them. CI runs
  `godot --headless --path . --import --quit` before Godot jobs; `update.ps1`
  imports after updates; `boot.gd` retries import at startup if models are not
  imported. Generated `.import` files and new `.uid` sidecars are ignored and
  should not be committed.

## Design Principles

1. **Pure core:** rules are engine-independent and deterministic.
2. **Composition root:** `app` composes layers; `core` depends on nothing else.
3. **Host-authoritative multiplayer:** session state transitions live on host.
4. **Determinism:** seeded RNG, no sleeps/network/Godot in Python tests.
5. **Truthful docs:** never represent planned or design-only work as implemented.
6. **Zero recurring cost:** local saves only; no telemetry/cloud/paid APIs.
