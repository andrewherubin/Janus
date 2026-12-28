# WW1 Consolidation Status - `ww1/main-integration`

**Last updated:** 2026-12-28
**Branch status:** Local integration branch created from `origin/main` (`6a1ec96`);
not pushed and not merged to `main`. Gate 1 is **not** signed off.

## Included Streams

All streams below are merged with `--no-ff` merge commits carrying sign-off
trailers. The look-dev bay content included is the integrated-bay snapshot at
`d877017` (inherited through the stream ancestry); the later intermediate
`lookdev/integrated-bay` commit `1b330d5` is intentionally **not** merged.

| Stream | Source tip | Integration merge commit | Contents |
|--------|-----------|--------------------------|----------|
| `ww1/core-gdscript-parity` | `deceb02` | `f515f23` | Gate 1 look-dev bay/assets/lab snapshot (`d877017`), `ww1/feel-lab` Rifle Feel Lab foundation, pure-Python WW1 actions/movement/sector rules and content validation/data (`game/data/ww1/`), GDScript parity mirrors, shared golden fixtures and fixture builder |
| `audio/runtime-integration` | `bb53e86` | `293a368` | CC0 WW1 audio foundation (213 assets / 65 manifest events, canonical manifest under `game/assets/ww1/audio/`), audio tools/validators/probe, standalone `WW1AudioRuntime`/`WW1AudioRules` module and tests/docs (not wired into gameplay) |
| `ww1/animation-library` | `eefa226` | `f53ff91` | CC0 UAL1/2 retarget pipeline, retained 25-clip 53-bone `AnimationLibrary` resource, manifest/provenance/license, isolated anim probe and tests/docs (not runtime-integrated) |
| `ww1/perf-gate` | `028c9c2` | `69cd579` | `tools/perf_probe.py`, committed GTX 1070 Ti 1920x1080 High integrated-bay baseline, F3 `perf_overlay.gd` (integrated bay hook only), structural perf budget validator wired into `tools/dev.py verify`, standards JSON keys, tests and Gate docs |

Shared docs (`CURRENT_STATE.md`, `CHANGE_MAP.md`, `ARCHITECTURE.md`,
`AGENTS.md`, `COMMANDS.md`, `STATE_OWNERSHIP.md`, `WW1_QUALITY_STANDARDS.md`)
were merged preserving every stream's sections/counts/requirements.

## Verification (2026-12-28, consolidated branch)

- Headless Godot 4.8 import (`--import --quit`, `GODOT_BIN` override): PASS.
- `python tools/dev.py verify`: PASS, including repository guardrails,
  content validation (`eras=3, weapons=5, enemies=5, maps=1, missions=4`),
  WW1 content validation (`sector=juniper_pocket, nodes=18, wires=4, roles=4,
  weapons=10, missions=2`), environment assets, next-era standards
  (`era=ww1, spikes=7, gates=6`) and WW1 performance budgets
  (`terrain_tris=129318, terrain_render_tris=142882, shader_fetches=8,
  kit_modules=42, weapon_lods=9, character_lods=8, baseline_stations=8`).
- `python tools/dev.py test`: **1125 passed** in 294.42 s.
- `python tools/dev.py coverage`: PASS, **97.46%** branch coverage (WW1
  action/movement/sector Python modules 100%).
- `python tools/dev.py godot-test`: PASS, **504 passed / 0 failed / 62 files**.
- `python game/tests/harness/test_multiplayer.py`: 5/5 PASS.
- `python tools/dev.py net-smoke --auto`: PASS (lobby); `--auto --mode mission`:
  PASS (WW2 network path unchanged).
- `python tools/ww1_audio/validate_audio_manifest.py`: PASS (65 events, 205
  one-shots, 8 beds, 819.4 s, 25.38 MB, sources=98, CC0-1.0: 213).
- `python tools/ww1_art/validate_assets.py`: PASS (SMLE/Gewehr 98/Mills, 30.99 MB
  total packages).
- `python tools/ww1_art/validate_ww1_characters.py`: PASS (British/German
  LOD0-2 + FP arms, manifests, grip poses, 30 finger bones).
- `python tools/ww1_art/validate_trench_kit.py`: PASS (42 modules, 24,143 LOD0
  tris total, max 3 material slots, 9.2K textures, provenance).
- `python tools/ww1_art/verify_terrain.py`: PASS (deterministic rebuild
  byte-identical; 129,318 terrain tris; 8 shader fetches).
- `python tools/ww1_perf/validate_perf_budgets.py`: PASS.
- `python tools/build_ww1_parity_fixtures.py --check`: OK for
  `ww1_actions_cases.json`, `ww1_movement_cases.json`, `ww1_sector_cases.json`.
- `python tools/perf_probe.py --compare lookdev/perf_baselines/integrated_bay_1920x1080.json`:
  **PASS** on GTX 1070 Ti at 1920x1080 High (8 stations; avg 5.094-8.621 ms vs
  baseline 4.931-8.805 ms, all within avg +10% / p95 +15% / draws+prims +10%
  tolerances; measured vs baseline e.g. `inside_trench_bay` 5.971 vs 5.737 ms,
  `overview_bay` 8.621 vs 8.805 ms; draws/primitives identical). The baseline
  file was not overwritten.

## Pending / Not Claimed

- Final hand/arm pass and `final_v2` renders on `lookdev/integrated-bay`
  (`1b330d5` and later) are still in progress and **not merged**; merge after
  they are finalized. Gate 1 blind review/sign-off, the Look-Dev Lab gate
  decision, and Gates 2-5 remain pending.
- WW1 runtime/mission/UI/era pivot has not started: no WW1 playable scene,
  mission integration, save-v3 migration, or era switch. Feel Lab, audio
  runtime, animation library and perf overlay exist as additive/look-dev
  modules only; audio and animation are not wired into runtime actors/gameplay.
- Manual QA remains pending where applicable: audio listening/spatial QA
  (`qa_status: pending-listening`), Feel Lab hand/audio/third-person polish,
  full reference-GPU gameplay perf soak, and Gate 1 blind art review.
- The shipped WW2 prototype remains the playable build and is unchanged by
  these WW1 additions; it does not meet the new WW1 standards.
