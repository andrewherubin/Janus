# WW1 Pivot Spikes (2026-12-27)

Seven parallel feasibility spikes evaluated the pivot from the current WW2
playtest prototype to a realistic WW1 Western Front co-op shooter. Each report
is committed with its measurements, source/licence findings, effort estimates,
what to scrap/reuse, and honest gaps. The synthesized binding standards and
build order live in:

- [`docs/design/NEXT_ERA_CARRYOVER.md`](../design/NEXT_ERA_CARRYOVER.md) — what carries
  forward, what retires, migration rules, open decisions.
- [`docs/design/WW1_QUALITY_STANDARDS.md`](../design/WW1_QUALITY_STANDARDS.md) —
  approach, quality, LOD and performance standards.
- [`docs/design/WW1_VERTICAL_SLICE.md`](../design/WW1_VERTICAL_SLICE.md) — slice
  definition, gates and build order.
- [`docs/design/ww1_standards.json`](../design/ww1_standards.json) — canonical
  numeric budgets/gates, validated by `tools/validate_standards.py`.

| Spike | Report | Artifacts | Headline finding |
|---|---|---|---|
| Core gameplay, trenches & era pivot | [WW1_CORE_GAMEPLAY.md](WW1_CORE_GAMEPLAY.md) | `tools/spikes/ww1_sector_prototype.py` | Pivot to Sept 1916 Somme/Ancre; bounded trench pocket + phase clock; scrap sightseeing chains/safe camp; lean trench runtime; art look-dev is the real gate |
| Terrain, trench maps & materials | [WW1_TERRAIN_MAP.md](WW1_TERRAIN_MAP.md) | temp Forward+ probe (not committed) | 16 m heightfield + overlay patches are structurally wrong; use compiled 0.5 m heightfield, clipmap/LOD, trench splines/kit, 8-10 PBR layers, overcast lighting; probe 7.8-12.3 ms |
| Realistic WW1 characters | [REALISTIC_CHARACTERS.md](REALISTIC_CHARACTERS.md) | `tools/spikes/mpfb_ww1_soldier_prototype.py` | Current 24-bone 300k-tri single-material GLBs are dead end; MPFB2 + Blender 4.2 + CC0 PBR + authored WW1 kit, 50-65 bone rig with fingers, LOD chain; art capacity is blocker |
| WW1 weapons | [REALISTIC_WEAPONS.md](REALISTIC_WEAPONS.md) | CC0 reference probe notes | Current procedural OBJ guns look toy-like; Blender hero pipeline (SMLE first), 2K PBR, named moving parts/sockets, LODs; CC0 hero guns scarce |
| Animation & game feel | [ANIMATION_FEEL.md](ANIMATION_FEEL.md) | headless AnimationTree/TwoBoneIK prototype notes | Current GDScript bone resampling/rigid gun blocks/timer actions cap feel; 50-65 bone rig + AnimationTree + IK/modifier stack + authored clips + pure-rules timelines; 20x cheaper blending measured |
| Realistic directional audio | [REALISTIC_AUDIO.md](REALISTIC_AUDIO.md) | `tools/audio_spike_analysis.py` | Current 52 generated 22 kHz WAVs are synthetic/arcade; layered CC0 48 kHz catalog, spatialization/occlusion/reverb/mix architecture, 60 MB budget, manual listening QA required |
| Rendering & world performance | [RENDERING_PERFORMANCE.md](RENDERING_PERFORMANCE.md) | temp 1070 Ti Forward+ probes (not committed) | Real bottlenecks are transparent ground-overlay fill rate (~33 ms at POI) and unique mesh/material draw calls; MultiMesh scatter/lights/particles are cheap; targets 1080p 60 fps with opaque baked terrain, chunks/atlases, tiers/benchmark |

## What changed in project standards

- The next era is **WW1**, not another WW2 polish pass.
- Current shipped WW2 build remains the working playtest prototype; its art,
  terrain, characters, weapons, audio and world runtime are retired for the next
  era (archived rather than erased where useful).
- Invariants, deterministic rules/tests, host-authoritative networking, local
  saves, roster/progression/contract patterns, UI shell, release/update tooling
  and asset governance carry forward.
- Numeric standards are encoded in `docs/design/ww1_standards.json` and enforced
  by `python tools/validate_standards.py` / `python tools/dev.py verify`.
- No WW1 implementation work has begun; Gate 0 (user decisions) and Gate 1
  (Look-Dev Lab) come first.
