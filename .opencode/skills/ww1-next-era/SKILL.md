---
name: ww1-next-era
description: WW1 pivot and multi-era rules for Janus. Use when working on era content, WW1 assets/runtime, standards, gates, or adding a new era.
---

# WW1 Next-Era / Multi-Era

Use when a task touches WW1, era profiles, mission runtime seams, or new-era packs.

## Read first
- `docs/design/NEXT_ERA_CARRYOVER.md` (what carries forward vs retired)
- `docs/design/WW1_QUALITY_STANDARDS.md` + `docs/design/ww1_standards.json` (numeric limits; manifest is source of truth, validated by `tools/validate_standards.py`)
- `docs/design/WW1_VERTICAL_SLICE.md` (Gate 0 decisions / build order)
- `docs/design/MULTI_ERA_ARCHITECTURE.md` + `docs/design/MULTI_ERA_DROP_IN_GUIDE.md`
- `docs/design/MERCENARY_AND_SECTION_WORK.md` + `docs/design/PLAYTEST_ROADMAP.md` (signed-off redesign/phase plan)
- `docs/spikes/README.md` for spike evidence.

## Binding rules
- WW1 (1916 Somme/Ancre) is first era, not only era. Shared code must not hardcode era ids/copy/side labels/colors/mission scenes/asset paths/save schema assumptions.
- New era = profile in `game/data/era_profiles.json` + era pack data/assets/tests + drop-in checklist. Synthetic test eras live only in test fixtures, never production data.
- Carry forward: invariants, determinism/parity, host authority, local saves, $0 recurring cost, roster/permadeath/contract patterns, release/update tooling, asset governance.
- Signed redesign supersedes levels/XP/classes/rarity/shared stash/gear shop for the current phase; follow `MERCENARY_AND_SECTION_WORK.md`.
- Retired for new era (archive, don't polish): WW2 maps/POIs/mission chains/camps, procedural hero art, 24-bone character GLBs, procedural gun OBJs, generated synthetic audio.
- Quality limits come from `ww1_standards.json` only (GTX 1070 Ti 1080p/60fps High reference; compiled 0.5m terrain; authored PBR characters/weapons LODs; 48kHz layered CC0/PD audio; CC0/PD provenance manifests; no BBC RemArc/Sonniss/unverified packs; no paid cloud/paid services/new runtime deps).
- Gates before scale: Gate 0 recorded; pass Gate 1 Look-Dev Lab and Gate 2/3 hero benchmarks + Rifle Feel Lab before UI rewrite/broad content/2km map. Never claim done without code/tests and gate sign-off.
- Do not describe WW1 as implemented before code/assets/tests exist; keep status truthful in `docs/context/CURRENT_STATE.md`.
