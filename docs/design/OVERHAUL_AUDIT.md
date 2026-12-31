# Janus Overhaul Audit (WW1 Trench Slice)

**Status:** Read-only audit completed 2026-12-30; actionable fixes implemented in the
overhaul branch where listed below.
**Scope:** NPC behavior/graphics, map/level design, audio, UI visual/UX, and general
visual quality / core gameplay / missions / maps. Findings cite repo paths.

This audit was performed against branch state just after `63c9c69` (playtest-3 pass).
It is deliberately honest about what changed here vs what remains backlog.

## Headline root cause

The "hard to shoot enemies from intended positions" complaint had a concrete cause:
the hold-Q vertical "peek over the parapet" mechanic was intentionally removed (tests
assert its removal), but the fire-bay sandbag parapet was not lowered. Standing eye
height was ~4.70 m (floor ~3.10 m + 1.60 m) while the parapet lip was ~5.8 m, so from
inside a fire bay the player could not see or shoot over their own parapet. The
overhaul lowers the fire-lip heightfield at the combat fire positions (data/heightfield
change, no peek re-added) and adds a separate rebindable Q/E horizontal lean.

## 1. NPC behavior & graphics

| Severity | Finding | Status |
|---|---|---|
| High | Ambient soldiers/garrison never held their rifles (weaponless clips + `advance(..., false)` never ran the two-hand IK overlay). | Fixed: nearest <=6 visible actors <=20 m run the overlay; garrison upgrades to LOD1 <=16 m. |
| High | Committed authored `ww1_rifle_combat_library.res` (20 clips) not wired; runtime still uses per-frame procedural IK. | Deferred (documented): kept cheaper procedural path; wiring is the main future NPC task. |
| High | Ambient actors animated in 50-100 ms steps; jerky pose stutter. | Partially addressed (LOD/overlay budget); full per-frame advance defer. |
| Med | Enemy LOD flips at 15/35 m with no hysteresis and rebuilds the whole actor. | Fixed: `enemy_lod_for_distance_hysteresis`, margin 1.5 m. |
| Med | Per-actor material duplication (`_apply_side_tint`) violates shared-material rule. | Fixed: side tint baked once into shared template. |
| Med | Hit/recoil yaw kick rotates whole actor root; idle scan dead code; `randf_range` non-deterministic. | Fixed: weapon-only kick, wired idle scan, seeded per-actor visual RNG. |
| Low | `muzzle_world()` used arbitrary -0.62 m offset. | Fixed: uses GLB `muzzle` socket with fallback. |
| Med | Enemy locomotion snapped velocity/ground height. | Fixed: `stride_speed_blend` accel/decel + `settle_ground_y`. |
| Med | Signallers/bombers/snipers share one rifle silhouette; pistol signaller holds rifle. | Backlog (weapon-id visual selection + prop assets). |

## 2. Map & level design

| Severity | Finding | Status |
|---|---|---|
| High | Fire-bay parapet exceeded standing eye/muzzle height; peek removed. | Fixed: fire-lip notch lowering in `pocket_field.py`/`build_pocket.py` + regenerated pocket assets (deterministic, verify_pocket PASS). |
| High | Central NML ridge blocks sightline to opposing trench from own parapet. | Backlog (requires heightfield redesign + anchor/probe re-baseline). |
| High | AI LOS ignores kit colliders (sandbags, crates, ruin walls). | Flagged for follow-up (cross-cutting `trench_mission.gd` `_has_los`). |
| High | Assault objective order zig-zags along the trench (~156 m backtracking). | Backlog/data follow-up (reorder to single sweep). |
| Med | Dead-air pacing timers (long prep/barrage/hold/wave gaps). | Backlog/data follow-up; keep rules/probe timings in sync. |
| Med | Enemy movement ignores wire/kit collision. | Backlog. |
| Med | Exposure/cover classification ignores kit/buildings. | Backlog (reuse kit collider height sampling). |

## 3. Audio

| Severity | Finding | Status |
|---|---|---|
| High | Saved volume/mute settings never reached the WW1 runtime (defaults overwrite buses). | Fixed: `feel_audio.setup` applies `GameState.runtime_settings()`. Pause/focus ducking still a follow-up. |
| High | Menu/Results still play synthetic 22 kHz placeholder WAVs while CC0 WW1 UI foley exists. | Backlog (route UITheme/Results to CC0 foley via a persistent WW1 audio service). |
| Med | Large parts of CC0 library unwired (surface impacts always mud; weather/detail beds unused). | Backlog (cross-cutting `trench_mission.gd` surface/audio dispatch). |
| Med | Reverb zones/occlusion built but unused; only 3 footstep surfaces play. | Backlog. |
| Med | Ambient audio globally gated; enemy actions silent except gunfire. | Backlog (enemy bolt/footstep audio). |
| - | No verifiable CC0/PD model-specific WW1 gun recordings exist. | Sourcing verdict recorded in `docs/lookdev/AUDIO_SOURCING_VERDICT.md`; synthesized 10 new foley one-shots + improved gunshot synthesis (62 files / ~4.01 MB). |

## 4. UI visual appearance & UX

| Severity | Finding | Status |
|---|---|---|
| High | Sensitivity/invert-Y/FOV/reduced-motion/high-contrast/subtitles inert in the active mission. | In progress: HUD reduced-motion + high-contrast wired; player sensitivity/invert/FOV application is the remaining integration follow-up. |
| High | No graphics quality/resolution presets; `project.godot` shipped 4096 shadow atlas + filter 3. | Fixed/partial: settings `GRAPHICS QUALITY` (Low/Med/High/Ultra) + `UI SCALE`, project default dropped to 2048 / filter 2; boot-time apply follow-up. |
| Med | 9-10 px text and 24 px utility hit targets. | Fixed: header buttons 11 px / 32 px; map label floor 11 px + higher alpha; HUD hint 14 px. |
| Med | No tab hotkeys; focus not restored after modals. | Fixed: 1/2/3 + Ctrl(+Shift)+Tab tab switching, focus restore on drawer/ledger/retire close. |
| Med | HUD no high-contrast/reduced-motion support; colour/ASCII-only cues. | Fixed: motion freeze helpers, accessibility colour routing, verbatim checklist glyphs. |
| Med | Mercenary showroom raw GLB skinning (mixed weights) + single pose. | Backlog. |
| - | Contrast tokens below WCAG AA for dim text. | Fixed: `COLOR_DIM`/`dim` token brightened, WCAG helper + tests (>=4.5:1). |

## 5. Core gameplay / visual quality / missions (general)

- **Lean mechanic**: added rebindable Q/E horizontal lean with clearance clamp
  (`game/src/rules/ww1_lean_rules.gd`, `trench_player.gd`); defaults lean-left Q,
  lean-right E, Interact moved E->F, melee V-only. AI exposure hook integration pending.
- **Content gaps** (backlog): no MG emplacement despite intel/landmark copy, no
  separate sergeant/MG archetype; only 2 playable rifles in mission.
- **Docs/probes drift** (backlog): several context docs and lookdev probes still
  describe the removed peek and older actor counts; sync with each behaviour change.

## Top backlog items (not done in this overhaul)

1. Wire the authored rifle combat animation library into enemy/ambient actors.
2. Reshape the NML ridge so assault sightlines reach the opposing trench.
3. Include kit colliders in AI LOS/cover exposure; enemy wire/kit collision.
4. Surface-aware impact audio/FX, reverb zones, enemy bolt/footstep audio.
5. Menu/Results CC0 UI foley + persistent WW1 audio service with pause/focus ducking.
6. Player-controller settings application (sensitivity, invert-Y, FOV, reduced motion).
7. Reorder assault objectives and trim dead-air pacing timers.
8. Showroom skinning repair/pose variants; MG emplacement content.
