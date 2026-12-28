# WW1 Consolidation Status - `ww1/main-integration`

**Last updated:** 2026-12-28

> **Pocket World + WW1 UI-theme merge note (2026-12-28, current main line):**
> This document below records the earlier local `ww1/main-integration`
> consolidation snapshot (base `origin/main` `6a1ec96`); its verification
> counts predate the active WW1 content/contracts/identity/save-v3 pivot (#176,
> `8a0a9fd`), the Feel Lab audio/manipulation/drill update (#177, `cc4c51b`),
> the pocket world and the UI re-theme, so they are historical, not current
> main results. On `ww1/pocket-merge` (based on `origin/main` `cc4c51b`) both
> the completed `ww1/pocket-world` (`0ac79cf`) and `ww1/ui-theme` (`b6b8eeb`)
> are merged with all main features preserved. Current merged verification:
> headless Godot 4.8 import PASS; `python tools/dev.py verify` PASS (`eras=1,
> weapons=10, enemies=8, maps=1, missions=2`; WW1 `sector=juniper_pocket,
> nodes=18, wires=4, roles=4, weapons=10, missions=2, origins=16`; standards
> `era=ww1, spikes=7, gates=6`; perf budgets `terrain_tris=129318,
> terrain_render_tris=142882, shader_fetches=8, kit_modules=42, weapon_lods=9,
> character_lods=8, baseline_stations=8`); `python tools/dev.py test` **1209
> passed / 1 skipped** (env-gated full pocket rebuild); coverage gate PASS
> **97.20%** branch; `python tools/dev.py godot-test` **523 passed / 0 failed /
> 67 files**; multiplayer harness 5/5 PASS; ENet headless lobby + mission
> smokes PASS (`ww1_over_the_top` / `ww1_stand_to`); `tools/ww1_art/verify_pocket.py`
> PASS including byte-identical rebuild; `tools/ww1_art/verify_terrain.py` PASS
> byte-identical; audio manifest / weapon assets / WW1 characters / trench kit
> validators PASS; `build_ww1_parity_fixtures.py --check` OK; release-docs
> truth tests PASS. **Update on `ww1/mission-flow` (2026-12-28):** the WW1
> trench mission runtime (backed by the 256 m Juniper pocket with characters/
> weapons/audio/rules) is now wired into the normal local solo flow via the
> data-driven `mission_flow` host/`EraProfile`/`MissionRuntimeRegistry`/
> `MissionFlowRules` seams; legacy mission scene remains only for ENet LAN
> co-op/legacy tests. **Pending / not signed off:** WW1 co-op mission
> replication, gate sign-off, external blind/manual Gate 1 review, manual
> interactive/listening QA, full multi-era UI tokenization/save/extra-era
> content remain pending; Gates 1-5 are not signed off.
>
> **Branch status (historical, `ww1/main-integration`):** Local integration
> branch created from `origin/main` (`6a1ec96`); not pushed and not merged to
> `main`. **Gate 1 is not fully signed off**: the final_v2 look-dev visual
> direction was reviewed and accepted by the agent acting on the user's
> delegated review for progression, while external blind 3-reviewer/manual QA
> review remains pending.

## Included Streams

All streams below are merged with `--no-ff` merge commits carrying sign-off
trailers.

| Stream | Source tip | Integration merge commit | Contents |
|--------|-----------|--------------------------|----------|
| `ww1/core-gdscript-parity` | `deceb02` | `f515f23` | Gate 1 look-dev bay/assets/lab snapshot (`d877017`, superseded by the final integrated-bay merge below), `ww1/feel-lab` Rifle Feel Lab foundation, pure-Python WW1 actions/movement/sector rules and content validation/data (`game/data/ww1/`), GDScript parity mirrors, shared golden fixtures and fixture builder |
| `audio/runtime-integration` | `bb53e86` | `293a368` | CC0 WW1 audio foundation (213 assets / 65 manifest events, canonical manifest under `game/assets/ww1/audio/`), audio tools/validators/probe, standalone `WW1AudioRuntime`/`WW1AudioRules` module and tests/docs (not wired into gameplay) |
| `ww1/animation-library` | `eefa226` | `f53ff91` | CC0 UAL1/2 retarget pipeline, retained 25-clip 53-bone `AnimationLibrary` resource, manifest/provenance/license, isolated anim probe and tests/docs (not runtime-integrated) |
| `ww1/perf-gate` | `028c9c2` | `69cd579` | `tools/perf_probe.py`, committed GTX 1070 Ti 1920x1080 High integrated-bay baseline, F3 `perf_overlay.gd` (integrated bay hook only), structural perf budget validator wired into `tools/dev.py verify`, standards JSON keys, tests and Gate docs |
| `lookdev/integrated-bay` (final visual/hand pass) | `bc52ad6` | `b6680a8` | Final character polish `40eaf3e` (thumb-up/palm-inward trigger-hand `weapon_fit` v3, eye-mounted shoulder/cheek-aligned aiming stance, two-arm FP sleeves/hands, 2K skin/hand/sleeve atlases, sculpted hands), restaged integrated bay v2, final_v2 renders/diagnostics/sheets/bench docs. Merge preserved both the perf-probe bench/overlay hooks and final v2 staging/grips; `integrated_bay_lab.gd`/`soldier_poser.gd` auto-merged cleanly. |

Shared docs (`CURRENT_STATE.md`, `CHANGE_MAP.md`, `ARCHITECTURE.md`,
`AGENTS.md`, `COMMANDS.md`, `STATE_OWNERSHIP.md`, `WW1_QUALITY_STANDARDS.md`,
`INTEGRATED_BAY.md`, `CHARACTERS_LAB.md`, `WW1_PERF_GATE.md`) were merged or
updated preserving every stream's sections/counts/requirements.

## Verification (2026-12-28, historical `ww1/main-integration` snapshot)

- Headless Godot 4.8 import (`--import --quit`, `GODOT_BIN` override): PASS.
- `python tools/dev.py verify`: PASS, including repository guardrails,
  content validation (`eras=3, weapons=5, enemies=5, maps=1, missions=4`),
  WW1 content validation (`sector=juniper_pocket, nodes=18, wires=4, roles=4,
  weapons=10, missions=2`), environment assets, next-era standards
  (`era=ww1, spikes=7, gates=6`) and WW1 performance budgets
  (`terrain_tris=129318, terrain_render_tris=142882, shader_fetches=8,
  kit_modules=42, weapon_lods=9, character_lods=8, baseline_stations=8`).
- `python tools/dev.py test`: **1125 passed** in 268.08 s.
- `python tools/dev.py coverage`: PASS, **97.46%** branch coverage (WW1
  action/movement/sector Python modules 100%).
- `python tools/dev.py godot-test`: PASS, **504 passed / 0 failed / 62 files**.
- `python game/tests/harness/test_multiplayer.py`: 5/5 PASS.
- `python tools/dev.py net-smoke --auto`: PASS (lobby); `--auto --mode mission`:
  PASS (WW2 network path unchanged).
- `python tools/ww1_audio/validate_audio_manifest.py`: PASS (65 events, 205
  one-shots, 8 beds, 819.4 s, 25.38 MB, sources=98, CC0-1.0: 213).
- `python tools/ww1_art/validate_assets.py`: PASS (SMLE/Gewehr 98/Mills,
  30.99 MB total packages).
- `python tools/ww1_art/validate_ww1_characters.py`: PASS (final v3
  `weapon_fit`/aim diagnostics; British/German LOD0-2 + FP arms, 2K
  skin/FP hand/sleeve maps, manifests, 30 finger bones).
- `python tools/ww1_art/validate_trench_kit.py`: PASS after cleaning
  import-generated stray `.import` files (42 modules, 24,143 LOD0 tris total,
  max 3 material slots, 9.2K textures, provenance).
- `python tools/ww1_art/verify_terrain.py`: PASS (deterministic rebuild
  byte-identical; 129,318 terrain tris; 8 shader fetches).
- `python tools/ww1_perf/validate_perf_budgets.py`: PASS (final v2 assets
  satisfy structural character/kit/terrain/weapon/baseline budgets).
- `python tools/build_ww1_parity_fixtures.py --check`: OK for
  `ww1_actions_cases.json`, `ww1_movement_cases.json`, `ww1_sector_cases.json`.
- `python tools/perf_probe.py --compare lookdev/perf_baselines/integrated_bay_1920x1080.json`:
  **PASS** on clean tree at merge commit `b6680a8` on GTX 1070 Ti at 1920x1080
  High (8 stations; avg 4.816-8.702 ms vs baseline 4.931-8.805 ms; p95
  5.326-9.232 ms vs 5.200-9.556 ms; draws 53-469 with
  `first_person_trench` 288 vs 284; primitives -0.20% to +0.60%; video 660.6 MB /
  texture 586.0 MB / buffer 39.5 MB vs pre-v2 baseline 588.5 / 514.0 / 39.4 MB
  from 2K skin/FP atlases; all metrics within avg +10% / p95 +15% /
  draws+prims +10% tolerances). The committed baseline remains the earlier
  clean integrated-bay capture; it was **not** overwritten and tolerances were
  not relaxed.

## Pending / Not Claimed (historical snapshot; see pocket merge note above for current main status)

- Final `lookdev/integrated-bay` `bc52ad6` is merged, and the final_v2 renders,
  diagnostics and sheets were reviewed by the agent acting on the user's
  delegated review for progression (trigger hand thumb-up/palm-inward with
  trigger pad, shoulder/cheek-aligned aiming stances, natural two-arm FP
  sleeves/hands, skinning stretch fix, coherent sandbags/wire/terrain/
  revetments). **External blind 3-reviewer/manual QA review, upstream skinning
  fixes, authored animation/AnimationTree timing, hero detail/VRAM tuning and
  full gameplay-scene integration remain pending; Gate 1 is not fully signed
  off and Gates 2-5 are still ahead.**
- **At that snapshot** the WW1 runtime/mission/UI/era pivot had not started:
  no WW1 playable scene, mission integration, save-v3 migration, or era switch.
  Feel Lab, audio runtime, animation library and perf overlay existed as
  additive/look-dev modules only; audio and animation were not wired into
  runtime actors/gameplay. (Active content/save v3, the WW1 UI re-theme and the
  pocket look-dev world are now on main/merged; the trench mission runtime
  wiring remains pending.)
- Manual QA remains pending where applicable: audio listening/spatial QA
  (`qa_status: pending-listening`), Feel Lab hand/audio/third-person polish,
  full reference-GPU gameplay perf soak, and external Gate 1 blind art review.
- The shipped WW2 prototype remains the playable build and is unchanged by
  these WW1 additions; it does not meet the new WW1 standards.
