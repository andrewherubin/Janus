# WW1 Pivot Spikes (2026-12-27)

Seven parallel feasibility spikes evaluated the pivot from the current WW2
playtest prototype to a realistic WW1 Western Front co-op shooter. Each report
is committed with its measurements, source/licence findings, effort estimates,
what to scrap/reuse, and honest gaps. The synthesized binding standards and
build order live in:

- [`docs/design/NEXT_ERA_CARRYOVER.md`](../design/NEXT_ERA_CARRYOVER.md) - what carries
  forward, what retires, migration rules, open decisions.
- [`docs/design/WW1_QUALITY_STANDARDS.md`](../design/WW1_QUALITY_STANDARDS.md) -
  approach, quality, LOD and performance standards.
- [`docs/design/WW1_VERTICAL_SLICE.md`](../design/WW1_VERTICAL_SLICE.md) - slice
  definition, gates and build order.
- [`docs/design/ww1_standards.json`](../design/ww1_standards.json) - canonical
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

## Mercenary & Section Work Follow-Up Design Spikes (2026-12-28)

Five follow-up design spikes were produced to replace the inherited
levels/XP/classes/rarity/shared-stash layer with a playtest-stage personal
mercenary + Section Work model. They are **design/supporting evidence**
(not production code); all prototypes are deterministic stdlib-only
self-checks under `tools/spikes/` and remain spike artifacts, never imported
by `game/src`. The five reports conflicted in places; the signed-off canonical
contract resolving every conflict is
[`docs/design/MERCENARY_AND_SECTION_WORK.md`](../design/MERCENARY_AND_SECTION_WORK.md)
and the implementation sequence is
[`docs/design/PLAYTEST_ROADMAP.md`](../design/PLAYTEST_ROADMAP.md).
Machine-readable headline values are in the `mercenary_section_work` block of
`docs/design/ww1_standards.json`.

| Follow-up spike | Report | Prototype | Role / outcome |
|---|---|---|---|
| Initial critique | [MERCENARY_SYSTEM_CRITIQUE.md](MERCENARY_SYSTEM_CRITIQUE.md) | `tools/spikes/mercenary_system_prototype.py` | Diagnosed levels/XP/spec/class/rarity/bench-credit/full-heal/co-op-settlement bugs; its shared-locker + 4-slot recipe was later superseded by personal kits/patterns; no-XP/no-class/no-rarity/no-stash direction kept |
| Personal hunter model | [MERCENARY_HUNTER_MODEL.md](MERCENARY_HUNTER_MODEL.md) | `tools/spikes/mercenary_hunter_model_prototype.py` | Personal ready-made mercenaries, signature kit recipe resolved by era/side (no concrete item ids, no shared stash/shop), traits, bonded mods, wounds/scars, draft/ledger, death/memorial/retirement; its 4-slot/13-family taxonomy superseded by ERA_KIT_FAMILIES |
| Co-op without classes | [COOP_WITHOUT_CLASSES.md](COOP_WITHOUT_CLASSES.md) | `tools/spikes/coop_section_prototype.py` | Section Work: soft roles/no caps, crew tasks with generic fallbacks + field stores, team relief + abandon-downed, revive channel, 1–7 bracket scaling (counts/lanes/frontage/sites only), credits/citations, protocol v4 needs; its 4-slot locker kit/label tables superseded by ERA_KIT_FAMILIES, while its Section Work rules remain canonical |
| Cross-era kit families | [ERA_KIT_FAMILIES.md](ERA_KIT_FAMILIES.md) | `tools/spikes/era_kit_families_prototype.py` | Canonical kit grammar: 10 universal patterns, 14 capability domains, 6 mod families, 3 bounded kit tiers (Issue/Veteran/Signature ≤ +20% sum/≤ +1 per domain, no new verbs), era manifests per side/concrete items/labels/appearance/crew tasks, no concrete ids on recipe, zero cross-era/wrong-side resolution, 8 WW1 patterns, medieval/pike-shot/modern examples + black-powder policy |
| Recruitment, Legends & Hall | [RECRUITMENT_LEGENDS.md](RECRUITMENT_LEGENDS.md) | `tools/spikes/recruitment_legends_prototype.py` | Canonical recruitment/economy/legacy layer: Founder/Volunteer/Contractor/Specialist/Renowned table (£0/0/40/80/140, 1–3 traits max, mild-only flaws top tier, mod 0/0/10/35/100%), one paid notice/cycle 2 candidates + guaranteed pattern, free floor/emergency refill, ledger fees/optional/treatment/gratuity/notices, 13 shared deeds + Legend-Elect criteria, Veteran/Legend retirement pensions, Hall of Fame vs Roll of Honour, cosmetic legacy fixtures/Benevolent Fund, anti-exploit checks; its "no kit tier" line superseded by ERA_KIT_FAMILIES bounded kit tiers |

**Spike-status note:** These reports are point-in-time recommendations under
their original branches/commits; section-only statements such as "no
production code changed" remain true for the spikes and this docs branch. The
current game on main still runs the inherited levels/classes/rarity/XP/save-v3
system until the phases in `PLAYTEST_ROADMAP.md` land. Side/copy snapshots in
the spike reports may predate the active WW1 UI/save-v3 pivot; the signed
canonical design and roadmap are authoritative for implementation.

## What changed in project standards

- The next era is **WW1**, not another WW2 polish pass.
- Current shipped WW2 build remains the working playtest prototype; its art,
  terrain, characters, weapons, audio and world runtime are retired for the next
  era (archived rather than erased where useful).
- Invariants, deterministic rules/tests, host-authoritative networking, local
  saves, release/update tooling and asset governance carry forward. The
  signed Mercenary & Section Work redesign replaces the old roster/XP/class/
  rarity/economy layer; see `MERCENARY_AND_SECTION_WORK.md`.
- Numeric standards are encoded in `docs/design/ww1_standards.json` and enforced
  by `python tools/validate_standards.py` / `python tools/dev.py verify`.
- Implementation status is tracked in `docs/context/CURRENT_STATE.md`; WW1
  active data/UI, compiled pocket world, trench mission solo runtime and the
  generic multi-era mission flow are implemented and tested, while WW1 co-op
  replication, manual QA and Gates 1-5 sign-off remain pending.
