# Rifle Feel Lab - Gate 3 Foundation (SMLE No.1 MkIII + Gewehr 98)

**Status:** Isolated Rifle Feel Lab implemented and tested; foundation
`ww1/feel-lab` (2026-12-27) plus **audio-runtime + manipulation + third-person
drill update `086ed2c` on `ww1/feel-audio-integration`, merged onto updated
`main` `8a0a9fd` (active WW1 content/contracts/identity/save-v3 pivot #176)
via local branch `ww1/feel-audio-merge` (2026-12-28)** and the **2026-12-28
Playtest-2 ADS/hip alignment + soft audio mix pass (`fix/playtest2-feel-audio`,
based on `main` 643d80b)**. **Not Gate 3 sign-off, not pushed/PR'd yet.** It
demonstrates heavy-simulation weapon handling, weapon-part motion, grip-pose
FP arms, right-hand bolt / magazine / stripper-clip manipulation, real
`WW1AudioRuntime` event dispatch using committed CC0 clips (now with a
subtle/muted soft-mix profile, thinned/debounced rough foley, no duplicate
shot bolt layer), calibrated iron-sight ADS alignment (real RearSight/
FrontSight mesh notch/post anchors, locked sight line at full ADS),
forward-pointing hip/low-ready/sprint poses, sight alignment, camera feel,
richer event FX, deterministic telemetry (**124 checks/weapon**) and Forward+
evidence renders for the two hero bolt rifles. It does **not** replace the
animation stack with `AnimationTree`/`SkeletonModifier3D` in the Feel Lab,
does **not** touch the gameplay mission/runtime/UI, active WW1 content
catalogs, saves or `project.godot`, and does **not** port anything into a
playable mission; the active WW1 content pivot from #176 remains intact.
**Manual listening/visual QA, authored weapon clips/events and production IK
remain pending**; the free CC0 animation library has no two-handed
rifle/aim/bolt/reload clips. See [FEEL_AUDIO_ANIMATION.md](FEEL_AUDIO_ANIMATION.md)
for the 2026-12-28 integration report (audio mapping, manipulation contacts,
telemetry and the isolated `lookdev/anim_drill/` third-person prototype).

**Related docs:** `docs/spikes/ANIMATION_FEEL.md`,
`docs/design/WW1_QUALITY_STANDARDS.md`, `docs/design/ww1_standards.json`,
`docs/design/WW1_VERTICAL_SLICE.md`, `docs/lookdev/WEAPONS_LAB.md`,
`docs/lookdev/CHARACTERS_LAB.md`, `docs/lookdev/INTEGRATED_BAY.md`.

---

## 1. What is in the branch

| Path | Role |
|---|---|
| `game/src/rules/ww1_action_timeline.gd` | Pure deterministic heavy-sim action timelines/events for SMLE No.1 MkIII and Gewehr 98 (`WW1ActionTimeline`). No nodes/scene/engine state. |
| `lookdev/feel_lab/feel_lab.tscn`, `feel_lab.gd` | Isolated Forward+ scene + camera stack, overcast/test range, scripted shot preparation, headless telemetry runner and PNG capture/reporting. |
| `lookdev/feel_lab/feel_rig.gd` | First-person rig: runtime GLB/texture load, weapon part nodes, G98 clip prop, SMLE fresh-mag prop, muzzle flash/3-puff smoke/casing FX, FP arms with oriented grip IK, right-hand bolt/mag/clip manipulation over grip poses, weapon pose blending, visual recoil/sway/bob, part-rest/IK/manipulation/effect telemetry. |
| `lookdev/feel_lab/feel_audio.gd` | Bridge to production `WW1AudioRuntime`: canonical manifest/all-asset preload, camera `AudioListener3D`, timeline-event → committed CC0 event/layer dispatch, deterministic ledger, bus/limiter/preload/peak snapshot, headless-safe leak-free teardown. |
| `lookdev/anim_drill/` | Isolated third-person animation prototype: British/German riflemen driven by `ww1_animation_library.res` through `AnimationTree` (locomotion + crouch blend) with two-handed `weapon_fit` arm IK overlay and trench-kit squad range; not runtime integration. |
| `lookdev/feel_lab/telemetry/` | Committed deterministic headless telemetry fixtures: `smle_no1_mk3_sequence.json`, `gewehr_98_sequence.json`, `summary.json` (124 checks/weapon). |
| `tests/unit/ww1_action_timeline_test.gd` | 11 headless GDScript unit tests: standards parity, ADS/sprint gates, fire gating/bolt cycle/casing order, SMLE/G98 reload timelines, interrupt windows, input buffer success/expiry, sprint-out-to-fire latency, quick actions, determinism/API. |
| `tests/unit/ww1_feel_lab_fixture_test.gd` | 4 headless tests validating committed telemetry fixtures against `ww1_standards.json`/timeline constants, audio dispatch/layers/limiter/soft-mix, ADS/hip alignment and manipulation contacts/no-stuck states. |
| `tests/unit/ww1_feel_audio_integration_test.gd` | 2 headless tests for the Feel Lab audio bridge (runtime preload/bus/limiter/real streams/teardown/deterministic seeded variants). |
| `tests/unit/ww1_feel_manip_runtime_test.gd` | 1 headless runtime test driving the real lab scene for both weapons (bolt/manipulation contact, reload fresh mag/clip, IK, audio mapping, teardown). |
| `tests/unit/ww1_anim_drill_test.gd` | 1 headless prototype file/asset/grip-fit check. |
| `docs/lookdev/RIFLE_FEEL_LAB.md` | This report. |

Note: `game/src/rules/ww1_action_timeline.gd` also carries the canonical
`parity_*` builders/`ParityState` mirror of Python `ww1_actions.py` for
deterministic gameplay parity (shared fixture
`game/tests/parity/ww1_actions_cases.json`); the Feel Lab timeline constants
and visual state in this report remain separate look-dev tuning and unchanged.

No new runtime dependencies, assets, audio files, paid/cloud services, or
changes to `project.godot` were added. The lab scene runs inside the repository
Godot project: `godot --path . res://lookdev/feel_lab/feel_lab.tscn -- ...`.
No `.import`, `.uid` or `.godot` artifacts are committed.

---

## 2. Pure action timeline rules (`WW1ActionTimeline`)

Canonical timings are constants in
`game/src/rules/ww1_action_timeline.gd` inside the ranges in
`docs/design/ww1_standards.json` (the unit and fixture tests parse that JSON
and assert range parity and exact constant matching):

| Rule | Value | Standards range / limit |
|---|---:|---|
| ADS raise | 0.36 s | 0.30-0.42 s |
| ADS lower | 0.29 s | 0.24-0.34 s |
| Sprint enter | 0.22 s | <= 0.25 s |
| Sprint-out to fireable | 0.36 s raise (0.40 s to shot incl. 0.04 s trigger/shot offset) | <= 0.45 s |
| Bolt cycle | 0.72 s (`unlock` 0.15, `pull_back` 0.21, `push_forward` 0.19, `lock` 0.17) | 0.60-0.85 s |
| Bolt visual travel | lift +62 deg about local Z, translate +0.085 m along root +Z (rest contract from `WEAPONS_LAB.md`) | asset contract |
| Shot timing | fire state 0.10 s; `shot_fired` at 0.04 s after trigger pull | - |
| SMLE detachable-magazine reload | 2.45 s (8 phases: `bolt_open` 0.28, `mag_release` 0.16, `mag_drop` 0.30, `mag_fetch` 0.38, `mag_insert` 0.46, `mag_seat` 0.16, `bolt_close` 0.36, `ready` 0.35) | 2.0-2.6 s |
| Gewehr 98 stripper-clip reload | 2.62 s (7 phases: `bolt_open` 0.36, `clip_guide` 0.34, `clip_insert` 0.38, `round_push` 0.44, `clip_eject` 0.28, `bolt_close` 0.44, `ready` 0.38) | 2.4-3.0 s |
| Reload interrupt window | SMLE 0.22 s, G98 0.26 s from reload start (early `bolt_open` only) | lab policy |
| Input buffer | 0.18 s | lab policy |
| Bayonet (optional) | 0.45 s, hit window 0.15-0.22 s, lunge 0.32 m | `ANIMATION_FEEL.md` |
| Grenade (optional) | 0.95 s, release at 0.62 s | `ANIMATION_FEEL.md` |
| Heavy-sim movement metadata | walk 2.4, crouch 1.4, sprint 4.2 m/s; sprint while aiming/crouched false; handling multiplier 1.25 | `ww1_standards.json` movement |
| Camera | hip FOV 74, ADS FOV 48, 0.20 m eye relief, sprint FOV +4 deg | `WEAPONS_LAB.md` / feel targets |

### API

- `static timeline_for(weapon_id) -> Dictionary`: schema, capacity, reload type,
  FOV/eye relief, phase tables with `t0/t1`, event lists with time/fx/audio/data.
- `WW1ActionTimeline.new(weapon_id, initial_rounds = -1)`: stateful timeline.
- Direct commands returning `{accepted, reason[, buffered]}`:
  `request_ads(bool)`, `request_sprint(bool)`, `request_fire()`,
  `request_bolt_cycle()`, `request_reload()`, `request_cancel()`,
  `request_bayonet()`, `request_grenade()`, `set_crouched(bool)`.
- `step(delta, input = {}) -> Dictionary`: advances deterministically and returns
  the current state snapshot; `input` may carry `ads`, `sprint`, `fire`,
  `reload`, `bolt_cycle`, `cancel`, `bayonet`, `grenade`, `crouched` for
  integration/tests.
- `current_state() -> Dictionary`: state, timings, `aim_blend`, `sprint_blend`,
  FOV, `bolt_ready`, `rounds`, `bolt_phase/lift/travel`, `reload_phase`,
  `mag_drop_m`, `reload_pose`, `clip_visible/stage/progress/rounds_pushed`,
  `trigger_pull`, buffer/pending fire, `can_fire`, `bayonet_hit_window`, etc.
- `events()`, `drain_events()`, `clear_events()`: events carry
  `{t, event, state, weapon, fx, audio, data}`.

### State machine and cancel rules

- Ready states `hip`/`ads`; transitions `ads_raise` (0.36 s) and `ads_lower`
  (0.29 s); sprint `sprint_enter` (0.22 s) -> `sprint` -> `sprint_out` (0.36 s);
  `fire` (0.10 s); `bolt_cycle` (0.72 s); `reload`; optional `bayonet`/`grenade`.
- Fire is gated on ready state + `bolt_ready` + rounds > 0. `shot_fired`
  decrements rounds and sets `bolt_ready = false`; the next shot is accepted
  only after `bolt_lock` (or reload completion).
- Sprint is denied while aiming or crouched (`sprint_denied` event with reason).
  Pressing ADS while sprinting starts `sprint_out`, then `ads_raise`.
  Pressing fire while sprinting/sprint-out queues `sprint_out` -> fire; the
  measured press-to-shot is 0.40 s (+ frame granularity), inside the 0.45 s cap.
- ADS and fire requests during actions use a 0.18 s input buffer; expiry emits
  `buffer_expired` and never fires. Sprint-out fire is a pending queue that
  fires at `sprint_out_ready`.
- Reload can be cancelled (`request_cancel`) or interrupted by sprint only inside
  the early interrupt window; cancellation emits `reload_cancelled`, restores
  pre-reload `bolt_ready`, leaves rounds unchanged and returns to `hip`. After
  the window, cancel/sprint are denied (`reload_committed`).
- Reload from ADS lowers first (`ads_lower`), then reloads; holding ADS through
  a finished action re-raises afterwards.
- Levels: `bolt_ready == false` after a shot until a bolt cycle or reload.

### Event / FX / audio hooks

Every event has an `fx` cue list (muzzle flash/smoke/recoil kick, bolt lift/back,
casing eject, mag release/drop/insert, clip guide/insert/round push/eject,
reload pose/ready, denials, buffer expiry, bayonet/grenade) and an `audio` cue
name. As of the 2026-12-28 update the lab logs `{t, cue, event, weapon}` and
also dispatches real committed CC0 audio through `WW1AudioRuntime` via
`feel_audio.gd` (fire near+tail+mechanical layers, bolt phase foley, casing
metal impact, reload mag/clip foley, dry-fire, landing, footsteps and
equipment/foley; see [FEEL_AUDIO_ANIMATION.md](FEEL_AUDIO_ANIMATION.md) for
the exact mapping and manual-listening caveat). No synthetic audio was added.

---

## 3. Feel Lab scene and camera stack

Scene tree (all runtime-built by `lookdev/feel_lab/feel_lab.gd`):

```
RifleFeelLab (Node3D)
  WorldEnvironment (committed overcast HDRI sky, ACES, glow, depth fog)
  Sun / SkyFill / Rim (DirectionalLight3D; sun 2048 2-split 40 m shadows)
  LabRange (mud ground with procedural albedo variation + committed CC0
            trench-kit GLBs bound with ORMMaterial3D via manifest:
            2 duckboards, 2 ammo crates, low sandbag clusters, side parapets,
            far trench line; 3 bullseye target boards at 12/19/24 m)
  CameraPivot (eye height 1.60 m -> 1.15 m crouch over 0.18 s; yaw/pitch)
    RecoilPivot (CombatBallistics.recoil_impulse/recover_recoil, additive;
                 snaps to zero after recovery)
      FeelPivot (ViewMotionRules stride/strafe/accel/turn/crouch/idle +
                 landing dip & pitch)
        FPCamera (FOV from timeline: 74 hip, 48 ADS, +4 sprint; near 0.02 m)
          Viewmodel_SMLE / Viewmodel_G98 (one active)
            FeelRig weapon_root (GLB LOD0 + external PNG textures)
              Body/Bolt/Trigger/Magazine/RearSight/FrontSight (Sling hidden)
              Rocker/Pivot part animation, FX mesh root, G98 clip prop
            British/German FP arms GLB (53 bones, grip_poses.json)
            Casing pool (camera-local deterministic ballistic particles)
```

- **Weapon/arms loading:** LOD0 SMLE/G98 GLB and British/German
  `*_rifleman_fp_arms.glb` are loaded with `GLTFDocument`/`GLTFState`
  (matching the look-dev probes); weapon external albedo/normal/ORM PNGs
  resolve from the asset texture folders. Grip presets come from
  `game/assets/ww1/characters/grip_poses.json`: the rig applies
  `rifle_right_grip` to the right hand and `rifle_left_support` to the left
  hand separately (the combined `fp_rifle_grip` preset in the current JSON
  leaves all left-hand bones neutral, so applying it alone would leave the
  support hand flat).
- **Arm IK / manipulation:** the existing lab `soldier_poser.gd` analytic
  two-bone IK and oriented hand frames are reused per frame against
  weapon-local grip contact frames (same offsets as `integrated_bay_lab.gd`).
  Update: right-hand bolt/mag/clip manipulation, finger-pose blending and the
  SMLE fresh-mag prop are layered on top (see `FEEL_AUDIO_ANIMATION.md`);
  left hand stays on the fore-end and the bolt cycle keeps the weapon
  shouldered. The arms root gets a small
  ADS reach correction (origin + `(0.015, 0.02, 0.07) * aim`) so both wrists
  remain at 0.00 m error for the SMLE rear-sight eye relief; measured peak IK
  error across all scripted sequences is 0 m (SMLE) / 1e-6 m (G98).
- **Pose blend:** hip/low-ready points nearly straight ahead along the view
  axis (right grip anchor camera `(0.146, -0.128, -0.240)`, rotation
  `(-1, 1.5, -4)` deg: muzzle yaw -1.5 deg, pitch -1.0 deg, cant -4 deg; was
  8.5 deg inward yaw / -8.5 deg roll), FOV 74. ADS is constructed from the
  **calibrated real sight anchors measured from the GLB `RearSight`/
  `FrontSight` meshes** (center-plane x=0 intersection): SMLE rear notch lip
  `(0, 0.040, -0.337)` -> front post tip `(0, 0.046, -0.880)`; G98 rear
  sight/notch top `(0, 0.0373, -0.219)` -> front post tip `(0, 0.040, -0.896)`.
  The ADS basis maps the rear-notch -> front-post line exactly to camera
  forward (-Z) with the rear notch at 0.20 m eye relief and small notch/tip
  clearances (2.2 mm / 0.6 mm); full ADS locks the weapon to this sight line
  (crouch/reload offsets, bob, breath, sway, landing and visual weapon kick
  fade out at `aim_blend=1`, while camera recoil moves `RecoilPivot` with the
  camera/viewmodel together so sights stay aligned during recoil; partial ADS
  blends smoothly). Sprint pose lowers/cants the carry across the lower right
  with the muzzle closer to forward (yaw 10 deg, pitch -16 deg, roll 9 deg);
  SMLE reload cants the rifle to expose the magazine well; G98 reload
  cants/tilts the top toward the camera to expose the clip guide. Ladder pose
  tucks the rifle to the side (yaw 16 deg). Bayonet/grenade actions dip or
  thrust the weapon.
- **Part animation from snapshot:** `Bolt` rotation/translation drives from
  `bolt_lift_deg`/`bolt_travel_m`; `Trigger` rotates about local X;
  SMLE `Magazine` translates down by `mag_drop_m` (0.14 m peak); the G98
  procedural clip prop (steel strip + 5 brass cylinders) descends from above
  during `clip_guide`/`clip_insert`, rounds push down one-by-one during
  `round_push`, and the empty clip lifts away during `clip_eject`.
- **Camera/weapon feel:** `ViewMotionRules` drives `FeelPivot` from actual
  per-frame movement samples (`phase` also drives weapon bob with a phase
  offset); ADS scales bob/sway/breathing/landing/visual-kick to zero at full
  `aim_blend=1` so the calibrated iron sights stay centred without drift or
  snap (smooth blend over the 0.36 s raise / 0.29 s lower). Look-delta weapon
  sway uses damped angular springs (max 1.8 deg yaw / 1.2 deg pitch hip).
  Recoil: camera uses `CombatBallistics.recoil_impulse` (1.65 deg vertical,
  0.65 horizontal, 0.72/0.80 ADS scale, 9.0/s recovery) on `RecoilPivot`; the
  weapon adds additive visual kick springs (pitch/yaw/roll + 0.85 m/s back
  spring) on `ViewmodelRoot`; all springs snap to exact zero. Landing uses
  `MovementRules.landing_dip_impulse` / `recover_landing_dip` on `FeelPivot` and
  a scaled weapon dip spring. Aim (`CameraPivot` yaw/pitch) is never modified
  by feel/FOV/bob/recoil; only `RecoilPivot`/`FeelPivot`/`ViewmodelRoot` move.
- **FX:** on `shot_fired` an emissive untextured muzzle flash mesh + shadowless
  `OmniLight3D` and expanding/fading smoke sphere fire at the muzzle; on
  `casing_eject` a brass cylinder casing spawns from the `ejection` socket with
  deterministic ballistic motion and spin (0.9 s lifetime, 6-slot pool). All
  are hidden/reset at rest; no materials are created per-frame except initial
  setup (smoke alpha update only).

---

## 4. Running the lab

Import resources once in the worktree (required for project global classes
and the HDRI sky; generated `.import`/`.uid`/`.godot` are ignored):

```powershell
& "C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe" --headless --path . --import
```

Headless deterministic telemetry (writes/regenerates fixtures and runs 124
checks per weapon):

```powershell
& "C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe" --headless --path . `
  res://lookdev/feel_lab/feel_lab.tscn -- `
  --telemetry-out=res://lookdev/feel_lab/telemetry
# optional CPU timing report (not committed):
#   --perf-json=C:\...\feel_perf.json
```

Forward+ evidence renders (outside the repo; both resolutions, both weapons,
22 states each = 44 PNGs per resolution + per-resolution JSON reports;
`hip_walk` added in the Playtest-2 pass):

```powershell
& "C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe" --path . `
  res://lookdev/feel_lab/feel_lab.tscn -- `
  --shots=C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\feel_lab\1920x1080 `
  --width=1920 --height=1080
& "C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe" --path . `
  res://lookdev/feel_lab/feel_lab.tscn -- `
  --shots=C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\feel_lab\1600x900 `
  --width=1600 --height=900
```

Interactive mode (no args): window opens; LMB fire (click once to capture mouse),
RMB ADS, `E` toggle ADS, `F` fire, `B` bolt cycle, `R` reload, `Q`/`X` sprint
on/off, `Z` toggle crouch, `C` cancel, `V` bayonet, `G` grenade, `L` landing
impulse, `1`/`2` switch SMLE/G98, `Esc` quit. A single shot can be rendered
with `--shot=<png> --weapon=smle_no1_mk3 --state=ads --width=1600 --height=900`.

Headless tests:

```powershell
& "C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe" --headless --path . `
  --script res://tests/run_tests.gd -- --filter ww1_
# full suite: python tools/dev.py godot-test --godot <Godot 4.8 console exe>
```

---

## 5. Telemetry, tests and measured results

### Unit tests

- `tests/unit/ww1_action_timeline_test.gd`: **11/11 PASS**.
- Covers: standards JSON range/exact parity; ADS raise/lower timings, FOV 74/48,
  sprint-while-aiming/crouched denials; fire gating, trigger->shot delay,
  decrement, `needs_bolt_cycle`, bolt event ordering (`bolt_cycle_start`,
  `bolt_unlock`, `bolt_back`, `casing_eject` at same time, `bolt_forward`,
  `bolt_lock`), bolt lift/travel/return; SMLE 8-phase reload events/mag drop;
  G98 7-phase reload with 5 `round_push` events/clip visibility; reload cancel
  and committed denial; sprint interrupt; input buffer success and expiry on
  ADS/bolt/reload tails; sprint-out-to-fire 0.40 s + event order; bayonet hit
  window and grenade release; deterministic replay and coarse/fine cadence
  convergence; events defensive copy/drain.
- `tests/unit/ww1_feel_lab_fixture_test.gd`: **4/4 PASS** - validates committed
  fixtures, 0 failed checks, standards parity, event ordering, alignment,
  sightline clear, zero drift, SMLE mag drop 0.14 m, G98 clip 5 rounds pushed,
  audio integration and manipulation contacts/no-stuck states.
- `tests/unit/ww1_feel_audio_integration_test.gd` **2/2 PASS** (runtime bridge
  preload/bus/limiter/real streams/teardown/deterministic seeded variants),
  `tests/unit/ww1_feel_manip_runtime_test.gd` **1/1 PASS** (runtime bolt/reload
  manipulation for both weapons), `tests/unit/ww1_anim_drill_test.gd` **1/1
  PASS** (prototype files/assets/grip fit).
- Verification run on merged `ww1/feel-audio-merge` (2026-12-28):
  `python tools/dev.py verify` PASS; `python tools/dev.py test` **1201 passed**;
  `python tools/dev.py coverage` PASS **97.09%** branch; `python tools/dev.py
  godot-test` **512 passed / 0 failed / 65 files**; Python multiplayer harness
  PASS; headless Feel Lab telemetry 109 checks/weapon 0 failed; animation
  drill validation 37 checks/0 errors. No gameplay mission/runtime/UI,
  active WW1 content catalogs, existing tests or `project.godot` were modified
  by this look-dev stream.

### Committed telemetry fixtures

> **2026-12-28 update:** fixtures were regenerated for the audio + manipulation
> integration (**109 checks/weapon**), then again for the Playtest-2 audio soft
> mix + calibrated ADS/hip pass and now have **124 checks per weapon (0 failed,
> `passed: true`)**, including audio preload/bus/limiter/soft-mix/layer-order/
> mapping/cooldown-thinning checks, calibrated sight alignment + projected
> screen-centre checks (16:9/16:10/4:3), crouched/moving ADS lock, hip/sprint
> forward-pose checks and manipulation contact/IK/no-stuck checks; two
> consecutive runs remain byte-identical. Table below is the original
> 2026-12-27 measurement table (timings unchanged). See
> `FEEL_AUDIO_ANIMATION.md` for the audio/manipulation evidence and the
> Playtest-2 section below.

`lookdev/feel_lab/telemetry/` is generated by the headless scene at fixed
`1/60 s`; two consecutive runs produced byte-identical JSON on the Playtest-2
branch. Each weapon fixture has **124 checks, 0 failed, `passed: true`**.

| Measurement (rule / observed at 1/60 s) | SMLE | Gewehr 98 | Standard |
|---|---:|---:|---|
| ADS raise (rule / observed) | 0.36 / 0.3667 s | 0.36 / 0.3667 s | 0.30-0.42 s |
| ADS lower (observed; rule 0.29) | 0.30 s | 0.30 s | 0.24-0.34 s |
| Shot delay after trigger | 0.04 s | 0.04 s | event offset |
| Bolt cycle (rule / observed) | 0.72 / 0.7333 s | 0.72 / 0.7333 s | 0.60-0.85 s |
| Bolt phases unlock/pull/push/lock | 0.15/0.21/0.19/0.17 s | same | event order checked |
| Reload (rule / observed) | 2.45 / 2.4667 s | 2.62 / 2.6333 s | 2.0-2.6 / 2.4-3.0 s |
| Sprint enter (rule / observed) | 0.22 / 0.2333 s | 0.22 / 0.2333 s | <= 0.25 s |
| Sprint-out to fire shot (rule / observed) | 0.40 / 0.4167 s | 0.40 / 0.4167 s | <= 0.45 s |
| ADS base alignment error / live breathing error | 0.0 / 0.000108 m | 0.0 / 0.000108 m | clamped to sights |
| **Playtest-2 ADS calibrated sight alignment** | live 0.0 m / 0.0% viewport (crouched+moving 0.0 / 0.0%) | live 0.0 m / 0.0% viewport (crouched+moving 0.0 / 0.0%) | <=0.001 m, <=1% viewport, aspect sweep 16:9/16:10/4:3 |
| ADS eye relief / sight separation | 0.200 / 0.545 m | 0.200 / 0.6616 m | 0.20 m / forward |
| ADS sightline ray (0 hits, tris tested) | clear, 0 hits, 24,768 | clear, 0 hits, 28,136 | no obstruction |
| **Playtest-2 hip pose** | yaw -1.5 / pitch -1.0 / cant -4.0 deg | yaw -1.5 / pitch -1.0 / cant -4.0 deg | yaw <=3, pitch <=6, cant <=6 deg |
| **Playtest-2 sprint carry** | yaw ~10 / pitch ~-16 deg | yaw ~10 / pitch ~-16 deg | yaw <=15, lowered pitch <=-5 deg |
| Hand IK wrist errors / peak over sequences | 0.0 / 0.0 m | 0.0 / 1e-6 m | attached |
| Weapon part rest error | 0.0 | 0.0 | return to rest |
| Crouch eye height / stand restore | 1.15 / 1.60 m | 1.15 / 1.60 m | heavy-sim crouch |
| Landing dip peak (9 m/s, 2 frames) | -0.0235 m | -0.0235 m | recovers to 0 |
| Zero drift (camera pivot, recoil, FeelPivot, viewmodel, pose, FOV) | all 0 / 74 deg | all 0 / 74 deg | zero drift |

Headless CPU timing (2026-12-28 update, `--perf-json`, 300 frames, SMLE hip
idle active, single rig, timeline + ViewMotionRules + analytic arm IK +
manipulation/FX/audio dispatch path, no rendering): **avg 0.3551 ms, p50
0.310 ms, p95 0.505 ms, p99 0.556 ms, max 0.714 ms**. This is a single-rig
prototype measurement, **not** a production multi-actor/gate performance
sign-off (see gaps).

### Forward+ renders (outside repo)

The 2026-12-28 update expanded the render matrix to **21 states x 2 weapons =
42 PNGs per resolution** plus contact/closeup sheets; final evidence lives
under `C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\feel_audio\final\`
(see `FEEL_AUDIO_ANIMATION.md` for exact metrics and sheet list). The original
2026-12-27 foundation rendered 12 states x 2 weapons per resolution.

Weapons: `smle_no1_mk3`, `gewehr_98`. Final programmatic verification (both
resolutions, all 42 PNGs each): `ok=true`, `errors=[]`, exact dimensions, mean
luma 0.577-0.618, std 0.211-0.284, foreground fraction 0.792-0.965, ADS
sightline clear for both rifles (`hits=0`, 24,768 / 28,136 triangles tested),
base alignment 0.0 m, live 0.000086 m, eye relief 0.200 m. Renders were
cropped/inspected during iteration: SMLE and G98 hip/ADS sight pictures show
the front blade centered in the rear notch on the target; hip-fire shows a
visible muzzle flash; `bolt_unlock` shows the lifted bolt handle, `bolt_back`
shows the retracted bolt with the ejected brass casing; SMLE reload frames
show the magazine dropped/fresh-mag inserting and G98 frames show the 5-round
clip seated/ejecting; the right hand moves onto/tracks the bolt handle and
magazine/clip while the left stays supporting; sprint carry lowers the rifle
across the frame; crouch and landing lower the view; arms stay on the grips.
Manual visual review of the full 42-state matrix remains pending.

**Playtest-2 evidence (2026-12-28, outside repo):**
`C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\playtest2\feel_audio\`
- `ads\<1920x1080,1600x900,1280x720>\`: real-mission `mission_ads_hip_probe.gd`
  frames for British SMLE and German G98: ADS idle, ADS crouched+moving, ADS
  fire, plus `ads_hip_<res>.json` (all checks pass: ADS live alignment error
  0.0 m, screen offset 0.0% viewport, eye relief 0.200 m, calibrated anchors,
  hip yaw -1.50 deg / pitch -1.00 deg, hip walk yaw within 4 deg, sprint yaw
  within 15 deg / lowered pitch <= -5 deg);
- `hip\<1920x1080,1600x900,1280x720>\`: real-mission hip idle / hip walk /
  hip sprint frames (weapon sits on the right side pointing nearly straight
  ahead down the trench, stock near shoulder/chest, hands on grip/fore-end);
- Feel Lab quick shot matrix (`ads,hip_idle,hip_walk,sprint_lowered`, both
  weapons, 3 resolutions) under `feel_lab_<res>/` (see `audio\` JSON reports).
The full 22-state x 2-weapon Feel Lab render matrix was not re-rendered in
this pass (targeted ADS/hip/mission shots above were); manual visual review
remains pending.

---

## 6. What works vs honest gaps / blockers

### Works in this slice

- Pure-rules heavy-simulation timelines for SMLE and G98 with standards parity,
  deterministic event order, interrupt/cancel and input-buffer rules.
- Isolated Forward+ scene loading the real SMLE/G98 LOD0 GLBs + textures and
  British/German FP arms + `grip_poses.json`, with both hand presets applied
  and oriented two-bone IK keeping wrists on the weapon across hip, ADS,
  sprint, reload, crouch and landing poses.
- Actual weapon-part node animation: bolt lift/translate, trigger pull, SMLE
  magazine drop/insert, G98 approximate stripper clip, sling hidden in FP.
- ADS sight alignment via sockets (`sight_rear`/`sight_front`, 0.20 m eye
  relief, 48 deg FOV) verified numerically and by ray-through geometry check.
- Camera stack (`CameraPivot -> RecoilPivot -> FeelPivot -> Camera`) with
  reused `ViewMotionRules`, `MovementRules` landing dip, `CombatBallistics`
  recoil, additive visual weapon kick/sway/bob, sprint FOV, crouch eye height
  and zero drift after settling.
- Event-driven FX hooks: deterministic muzzle flash/light/3-puff smoke, casing
  ejection ballistic particle, structured event log; telemetry fixtures +
  tests + Forward+ evidence renders at both resolutions.
- Real `WW1AudioRuntime` bridge (`feel_audio.gd`): canonical manifest, 213/213
  committed CC0 assets preload, camera `AudioListener3D`, 17-bus graph + Master
  HardLimiter, deterministic timeline-event dispatch (fire near+tail+
  mechanical, bolt/casing/reload/dry-fire/landing/footstep/gear foley) and
  leak-free teardown. Headless routed only; manual listening QA pending.
- Procedural right-hand manipulation over the timeline snapshot (bolt handle
  lift/pull/push/lock, SMLE fresh-magazine reload, G98 stripper-clip reload)
  with left-hand fore-end support and manipulation contact/IK telemetry.
- Isolated `lookdev/anim_drill/` third-person prototype (AnimationTree
  locomotion+crouch + two-handed `weapon_fit` overlay IK, 37 checks, CPU
  measurements); look-dev only.

- **Playtest-2 audio/ADS/hip update (2026-12-28, branch
  `fix/playtest2-feel-audio` on main `643d80b`):** audio bridge maps fire to
  close+tail only (no duplicate bolt layer), lowers footstep/landing/foley
  gains and relies on runtime soft-mix bus trims/low-pass/compressors,
  cooldown/cap thinning and 124 checks/weapon incl. calibrated ADS screen-
  centre/aspect sweep + hip/sprint forward checks; see `RIFLE_FEEL_LAB.md`
  Playtest-2 section for exact values and evidence. Manual listening/visual QA
  still pending.

### 2026-12-28 Playtest-2 Pass — Audio Soft Mix + ADS/Iron-Sight Alignment + Hip Pose

Playtest feedback: sounds should be subtle/muted/soft (no constant ambient
noise, periodic distant artillery), iron sights should always line up in ADS,
and the hip gun should point more straight ahead instead of across the body.

- **Calibrated ADS:** `feel_rig.gd` now measures real sight anchors from the
  GLB meshes by intersecting `RearSight`/`FrontSight` with the weapon centre
  plane (x=0) and takes the top centre notch/post point plus small mesh
  clearances: SMLE rear `(0, 0.040, -0.337)` + 2.2 mm / front `(0, 0.046,
  -0.880)` + 0.6 mm; G98 rear `(0, 0.0373, -0.219)` + 2.2 mm / front
  `(0, 0.040, -0.896)` + 0.6 mm. `ads_xf` maps the rear-notch -> front-post
  line to camera forward (-Z) with the rear notch at 0.20 m eye relief.
  Full ADS (`aim_blend=1`) zeroes relative viewmodel bob/breath/sway/kick/
  landing and crouch/reload offsets so the sights stay locked; camera recoil
  acts on `RecoilPivot` (moving camera+viewmodel together) so ADS recoil keeps
  the sight picture aligned. Telemetry projects rear/front anchors to screen
  NDC at 16:9, 16:10 and 4:3 (`max_offset_pct_viewport = 0.0%`, tolerance 1%),
  verifies clear sightline rays (0 hits), crouched+moving ADS lock, and
  `ww1_standards.json` `weapon_feel` tolerances. `mission_ads_hip_probe.gd`
  asserts the same on the real trench mission for British SMLE and German G98
  at 1920x1080/1600x900/1280x720.
- **Hip/sprint forward pose:** `hip_xf` rotation changed from `(2, 8.5, -8.5)`
  to `(-1, 1.5, -4)` deg with anchor `(0.146, -0.128, -0.240)` (muzzle yaw
  -1.5 deg, pitch -1.0 deg, cant -4 deg; stock closer to shoulder/chest);
  sprint carry eased from yaw 30 -> 10 deg, roll 18 -> 9 deg, anchor
  `(0.145, -0.150, -0.250)`; ladder yaw 26 -> 16 deg. Hand grip/IK offsets are
  unchanged; reload/ladder/bayonet/grenade poses still resolve and return
  exactly to `hip_xf` (verified by runtime reload tests/probes).
- **Audio soft mix (Feel Lab + shared runtime):** fire no longer adds a
  duplicate mechanical bolt layer (close + tail only); runtime event
  cooldowns/caps thin repeated bolt/reload/casing/gear foley; event gains are
  trimmed per category (`weapon_fire -1.0..-3.0`, `footstep -2.0`, `gear
  -4.0`, `mechanical -3.0`, `impacts -2.5..-4.0`, `ui -3.0` dB) with damped
  random volume/pitch; top-level bus trims (`Master -2`, `Music -8`, `SFX
  -4`, `Ambient -12`, `UI -8` dB) and sub-bus trims/filters (`SFX.Weapons
  -2.5`/6 kHz LPF, `Explosions -3.5`/3.8 kHz, `Foley -4.0`/4.2 kHz, `Impacts
  -4.5`/4.8 kHz, `DistantBattle -3.0`/1.1 kHz, `Occluded -12`/800 Hz, UI
  5.2 kHz, Ambient 2.6 kHz, Music 4.5 kHz) plus slower-attack/longer-release
  compressors and lower reverb zone wet amounts (0.22/0.32/0.28) match
  `ww1_standards.json` `audio.mix_profile`. Footstep/landing gains lowered in
  `feel_audio.gd`. Telemetry asserts all bus trims/filters, fire soft gain,
  thinned bolt foley and zero active ambient beds/detail emitters.
- **Verification:** headless Feel Lab telemetry **124 checks/weapon, 0 failed**,
  fixtures regenerated byte-identically; `mission_ads_hip_probe.gd` PASS for
  both weapons at 1920x1080/1600x900/1280x720 (ADS live error 0.0 m, screen
  offset 0.0%, hip yaw -1.5 deg / pitch -1.0 deg); see `TRENCH_MISSION.md` for
  the runtime audio atmosphere/evidence. Manual visual review of the expanded
  22-state matrix and manual listening QA remain pending.

### 2026-12-28 Playtest Reload Presentation Pass

- `feel_rig.gd` + `ww1_action_timeline.gd` reload presentation was reworked
  after playtest feedback ("reload animation does not look great"): G98
  reload rolls clockwise (-33 deg) to expose the clip guide toward the right
  hand; SMLE anchors lower with a right-belt fresh-mag pouch; reload_pose uses
  a quintic eased 0.34 s lower / 0.40 s raise envelope (was 0.16/0.22 s) plus
  per-phase additive dip/roll/yaw/forward motion; SMLE old mag drops/tumbles
  while the hand releases, fresh mag is fetched at 42% of `mag_fetch`, carried
  on a curved arc to the pre-insert pose and seated; G98 clip starts at the
  belt, is carried up during `clip_guide`, pressed monotonically during
  `round_push` (removed per-round sawtooth hand snap), then flicked away in
  `clip_eject`; hand finger blends use a half-open intermediate instead of
  splaying; contact/IK hand-offs are continuous. Rules timings (SMLE 2.45 s,
  G98 2.62 s), event order, audio hooks, reserve-on-ready ammo counts and
  early-cancel/committed behavior are unchanged.
- Committed telemetry fixtures regenerated (`109 checks/weapon`, 0 failed);
  `ww1_feel_manip_runtime_test.gd` now also asserts phase order, observed
  reload duration, weapon/wrist per-frame step bounds (no snaps), contact/IK
  bounds and exact hip-pose return; new
  `tests/unit/ww1_reload_presentation_test.gd` covers timeline phases/events,
  eased pose no-snap envelope, clip/mag state, ammo and cancel consistency.
  `lookdev/feel_lab` gained a `--reload-shots=<dir>` 12-frame/weapon contact
  sheet + telemetry mode; real-mission reload evidence is produced by
  `lookdev/trench_runtime/mission_reload_probe.gd` (outside repo under
  `...\lookdev-shots\playtest_fixes\guidance\reload\`). Authored clips,
  per-digit finger contact IK and FP sleeve art remain open Gate 3 gaps below.

### Gaps / remaining work before Gate 3 can be signed off

1. **No authored animation clips / `AnimationTree` / `SkeletonModifier3D`.**
   Weapon poses are blended transforms driven procedurally from the timeline;
   arms use per-frame GDScript analytic IK via `soldier_poser.gd` (a lab
   workaround, same approach as the integrated bay). There is no authored
   `rifle_idle/shoulder/ads/fire/bolt_cycle/sprint/reload` clip set, no
   `AnimationTree` state machine/blend spaces/filter/additive layers, no
   `TwoBoneIK3D`/`AimModifier3D`, no event tracks in `.tres`/`.glb` clips, and
   no headless test of those resources. Migration to authored clips and
   `AnimationTree` remains the main Gate 3 blocker.
2. **Hands manipulate the weapon procedurally, not via authored clips.**
   Status update 2026-12-28: the right hand now releases the stock grip,
   reaches/wraps the bolt handle, follows lift/back/forward/lock, operates
   the SMLE magazine release/drop/fresh-mag insert or G98 clip guide/insert/
   round push/eject, and returns to the trigger grip; left hand remains
   supporting the fore-end. Finger poses are still weighted static presets
   (`rifle_right_grip`/`relaxed`/lab-authored closed wrap), not per-digit
   contact IK or authored hand/finger action clips; the FP arms cuff/sleeve
   art limitation remains. The `fp_rifle_grip` preset still needs upstream
   fixing/authored replacement.
3. **FP arms art limitations.** The open-cut FP sleeve ends and oversized
   forearm/sleeve silhouette remain visible in some canted poses (notably the
   G98 reload tilt and hip/ADS lower-left sleeve); the arms art still needs the
   character artist's pending hand/arm rework (dedicated FP hand atlas, closed
   sleeves, refined fingers) and possibly per-pose shoulder offsets. The
   lab applies a small ADS arms-root reach correction; this is a workaround,
   not an authored stock-to-shoulder pose.
4. **Approximate reload/bolt visuals.** SMLE magazine is the existing
   `Magazine` node translated 0.14 m while a procedural fresh-magazine prop
   is fetched/inserted and hidden/restored at seat (no authored clip or
   spent-magazine mesh); G98 stripper clip is a simple procedural strip+5
   cylinder prop placed at the receiver clip guide, rounds slide down/hide on
   push and the clip ejects empty; the right hand tracks these procedurally
   with blended static finger presets, not per-digit contact IK. Bolt/trigger
   motion uses the GLB node pivots and measured 62 deg/0.085 m contract; no
   extractor/clip details, no charging-hand dexterity.
5. **FX/audio limits.** Flash/smoke are untextured primitive meshes + an omni
   light (3-puff smoke pool), casings are simple brass cylinders; no decals,
   sprites or post flash. Audio is now really dispatched through the
   production `WW1AudioRuntime` via `feel_audio.gd` (canonical manifest, 213/213
   committed CC0 assets, fire/bolt/reload/casing/dry-fire/landing/footstep/
   gear events; no synthesized audio added), but current manifest lacks a
   dedicated clip for every phase so actions map to closest committed CC0
   events/layers. **Manual listening/spatial QA remains pending.**
6. **No Mills pickup/hold.** The optional minimal Mills No.5 hold/pickup was
   not built; only SMLE and Gewehr 98 are driven in the lab.
7. **Third-person prototype only.** Status update 2026-12-28: an isolated
   `lookdev/anim_drill/` prototype now shows British/German actors using
   `ww1_animation_library.res` via `AnimationTree` + two-handed `weapon_fit`
   IK overlay in a trench-kit squad range, with 8/24-actor CPU measurements;
   it is not wired into gameplay/runtime and has no authored rifle clips,
   events, locomotion root motion/foot IK or production-budget performance
   (see `FEEL_AUDIO_ANIMATION.md`). The free CC0 UAL animation library has no
   two-handed rifle/aim/fire/bolt/reload clips, and the GDScript overlay IK is
   measured over the <=1 ms animation+IK budget at 8/24 actors. No enemy
   AI/traversal/stamina/weapon collision/cover/reduced-motion/inspect-draw-
   holster exists.
8. **Perf scope.** The 0.368 ms single-rig headless update timing covers the
   procedural prototype, not 10-15 full-rate `AnimationTree` actors, GPU frame
   cost in mission, or the full Gate 3 `<= 1 ms` animation+IK budget across
   actors. Range backdrop is a compact overcast test range with CC0 trench-kit
   props, not a mission scene or Gate 1 blind-review environment. Headless
   tests cannot prove visual realism or audio directionality; manual 1080p
   review and listening QA remain required.
