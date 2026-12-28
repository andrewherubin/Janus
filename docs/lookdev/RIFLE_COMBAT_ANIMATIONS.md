# WW1 Third-Person Rifle Combat Animations (Project-Authored Clips)

**Status:** look-dev / P0 rifle combat clip set, reproducible authoring pipeline and isolated Rifle Animation Lab are implemented and locally verified (2026-12-28). This is **not** a Gate 2/3 sign-off, **not** wired into the mission scene/actors/AI yet, and does not replace the existing 25-clip shared UAL library. No WW2 files, active UI, weapons, characters or audio were modified.
**Branch:** `ww1/animation-authoring` (worktree `.worktrees/anim-authoring`, based on `main` `f2132fe`; local only, not pushed/merged).

See also: [Animation library](ANIMATION_LIBRARY.md), [Characters lab](CHARACTERS_LAB.md), [Weapons lab](WEAPONS_LAB.md), [Feel Lab audio/animation drill](FEEL_AUDIO_ANIMATION.md), [Animation & feel spike](../spikes/ANIMATION_FEEL.md), [WW1 quality standards](../design/WW1_QUALITY_STANDARDS.md) and [`ww1_standards.json`](../design/ww1_standards.json).

## Outcome

- The free CC0 UAL library still has no two-handed rifle clips, so the previous `lookdev/anim_drill/` prototype combined weaponless clips with per-frame `SoldierPoser` arm IK/finger overlays (~300 us/actor/frame; 24 actors ~7.4 ms/frame). The old prototype still needs its GDScript IK overlay; runtime actors are not touched here.
- **New project-owned library:** `game/assets/ww1/animations/ww1_rifle_combat_library.res` — Godot 4.8 retained binary `AnimationLibrary`, **1,257,786 bytes (1.20 MiB)**, **20 clips** (10 P0/P1 clip groups, SMLE and Gewehr 98 variants), **46,872 keys**, **56 tracks/clip** (53 `rotation_3d` bone tracks + 1 pelvis `position_3d` + 2 `WeaponAttach` tracks; limit 100), 30 fps, no scale tracks. Animation pack usage (existing 25-clip library + combat library) is **2.527 MiB of the 15 MiB slice budget**.
- **No per-frame IK or pose copying is needed** for the baked clips: the arms, hands, fingers, torso, legs/pelvis and weapon attachment are keyed in the `Animation` resources. The lab actor only drives an `AnimationTree` (BlendSpace1D aim slow/walk/jog + crouch blend + one OneShot action slot) and applies the manifest's moving-part schedules/events.
- **Clips hold the real weapon:** authored on the committed 53-bone MPFB2 `game_engine` rigs using `grip_poses.json` v3 `weapon_fit` wrist transforms/hand rotations + solved finger poses, eye-line/cheek-weld weapon placement, and the actual SMLE / Gewehr 98 `bolt_handle`, `magazine_well`, `Bolt`, `Trigger`, `Magazine` pivots. SMLE clips are solved on the British rig; G98 clips on the German rig.
- **Events and part motion are synchronized to `WW1ActionTimeline`:** manifests carry sampled bolt/trigger/magazine/stripper-clip schedules (`WW1ActionTimeline` snapshots at 30 fps) plus canonical event names/times (`bolt_unlock`, `bolt_back`, `casing_eject`, `mag_drop`, `clip_insert`, `round_push` x5, `reload_ready`, ...). Matching Godot Animation markers are stored in the library.
- **Wired lab/probe:** `lookdev/rifle_anim_lab/` renders British/German LOD0/LOD1 actors with attached SMLE/G98, AnimationTree blends/actions, part props (SMLE fresh magazine, G98 stripper clip), muzzle flash event, trench-range kit context, 1920x1080 + 1600x900 stills and 2560x1440 contact sheets outside the repo.

## Clip inventory

All clips are 30 fps, in-place, rotation-dominant (56 tracks: 53 bone rotations + pelvis position + `WeaponAttach` position/rotation). Loop clips duplicate the first key at the last sample; one-shots return to the neutral aim pose (except `rifle_death_fall`, which ends collapsed).

| Group (manifest `variant_groups`) | SMLE clip | G98 clip | Duration | Frames | Loop | Priority | Notes |
|---|---|---|---:|---:|---|---|---|
| `rifle_aim_idle` | `rifle_aim_idle` | `rifle_aim_idle_g98` | 2.000 s | 61 | yes | P0 | Two-handed shouldered aim, subtle breathing and 1-2 mm muzzle sway; eye/cheek weld from eye-mount stance. |
| `rifle_aim_crouch` | `rifle_aim_crouch` | `rifle_aim_crouch_g98` | 2.400 s | 73 | yes | P0 | Authored crouched shouldered aim (lowered pelvis, staggered wide feet, bent knees) with breathing; no crouch-walk variant yet. |
| `rifle_aim_walk` | `rifle_aim_walk` | `rifle_aim_walk_g98` | 1.333 s | 41 | yes | P0 | In-place lower body from committed CC0 `walk_fwd`; fixed shouldered upper-body aim/head/hands/weapon; loop seam exact. |
| `rifle_aim_jog` | `rifle_aim_jog` | `rifle_aim_jog_g98` | 0.933 s | 29 | yes | P0 | In-place lower body from committed CC0 `jog_fwd`; fixed shouldered upper-body aim; loop seam exact. |
| `rifle_fire_recoil` | `rifle_fire_recoil` | `rifle_fire_recoil_g98` | 0.400 s | 13 | no | P0 | `trigger_pull` 0.0 s, `shot_fired` 0.04 s; trigger blade rotates, weapon kicks back/up + torso/knee absorb, returns to neutral aim. Clip duration is longer than the 0.10 s rules fire state so recoil settles smoothly; event times match the timeline. |
| `rifle_bolt_cycle` | `rifle_bolt_cycle` | `rifle_bolt_cycle_g98` | 0.720 s | 23 | no | P0 | Duration matches `BOLT_CYCLE_S`; events `bolt_cycle_start` 0.0, `bolt_unlock` 0.15, `bolt_back`+`casing_eject` 0.36, `bolt_forward` 0.55, `bolt_lock` 0.72; right hand leaves stock grip, follows bolt handle lift 62 deg / travel 0.085 m, returns to trigger grip. |
| `rifle_reload` | `rifle_reload_smle` | `rifle_reload_g98` | 2.450 s / 2.620 s | 75 / 80 | no | P0 | Durations match `RELOAD_SMLE_S` / `RELOAD_G98_S`. SMLE: bolt open, right hand to magazine, drop 0.14 m, pouch fetch of fresh magazine, insert/seat, bolt close, return to grip. G98: bolt open, stripper clip guide/insert (5 round-push cycles + 5 `round_push` events), clip eject, bolt close, return to grip. Left hand supports fore-end throughout; weapon stays shouldered. |
| `rifle_hit_flinch` | `rifle_hit_flinch` | `rifle_hit_flinch_g98` | 0.400 s | 13 | no | P0 | Upper-body hit flinch (pelvis/chest/head jolt + small weapon shove) with both hands staying on the rifle, returns to aim. |
| `rifle_bayonet_thrust` | `rifle_bayonet_thrust` | `rifle_bayonet_thrust_g98` | 0.450 s | 15 | no | P1 | Timeline events `bayonet_start` 0.0, `bayonet_hit_open` 0.15, `bayonet_hit_close` 0.22, `bayonet_end` 0.45; forward pelvis/body lunge + weapon push from shouldered aim. No separate Pattern 1907 bayonet mesh is attached. |
| `rifle_death_fall` | `rifle_death_fall` | `rifle_death_fall_g98` | 2.400 s | 73 | no | P1 | Blend from aim stance into committed CC0 `death_front` collapse while the rifle is carried rigidly by the chest and rotated across the torso; events `death_start`, `knee_buckle`, `body_impact`, `death_end`; final pose held as a corpse by the lab actor. |

Variant naming: base names (no suffix) are the SMLE variants; `_g98` clips are German Gewehr 98 variants; the two reloads are explicitly `rifle_reload_smle` and `rifle_reload_g98` under group `rifle_reload`.

Authored pose solve diagnostics (`author_rifle_combat.gd`): aim/crouch/walk/jog/fire/flinch/death variants max arm wrist target error 0.000 mm; `rifle_bolt_cycle` 1.9 mm (SMLE) / 0.0 mm (G98); `rifle_reload_smle` 3.7 mm; `rifle_reload_g98` 0.0 mm; `rifle_bayonet_thrust` 1.6 mm / 0.0 mm. Eye-line eye-mount check in lab states: eye within 0.03 m lateral/height of the weapon-local sight line and >0.15 m behind the rear sight socket (nominal SMLE 0.496 m, G98 0.466 m behind the rear sight along +Z).

## Committed assets

| File | Role | Bytes | SHA-256 |
|---|---|---:|---|
| `game/assets/ww1/animations/ww1_rifle_combat_library.res` | Godot 4.8 retained binary `AnimationLibrary` (20 clips, 56 tracks/clip, event markers) | 1,257,786 | `f43b6e930c963cc30affaaa0ae831a6df15c09e50b707e4c1b73e324a5a18e60` |
| `game/assets/ww1/animations/rifle_combat_manifest.json` | Clips, events, part tracks, weapon attach contract, part contract, provenance, honest gaps, file hashes | (~see file) | see `files` (not self-hashed) |
| `game/assets/ww1/animations/RIFLE_COMBAT_PROVENANCE.md` | Human-readable provenance/derivation mapping and clip table | 7,416 | `fc7f6e1885f2332e87329ba4043894e636951845791cecc9080a60ec298dc3d4` |
| `game/assets/ww1/animations/RIFLE_COMBAT_LICENSE.txt` | CC0-1.0 output notice and CC0 basis asset credits | 1,557 | `fee0c24540bfd3e13d555c1e1147ddd5bc7ca185a45e5a6c092173e8f4454e9f` |

The existing `ww1_animation_library.res` (25 clips), `manifest.json`, `PROVENANCE.md` and `LICENSE.txt` are untouched and remain the shared CC0 locomotion/reaction library.

### Provenance

- **Output licence:** original project work released **CC0-1.0**.
- **Basis assets (all CC0-1.0 already in this repo):** British/German 53-bone character rigs (MPFB2 `game_engine`, MakeHuman CC0 assets) and `grip_poses.json` v3 `weapon_fit` solves; project-authored SMLE No.1 MkIII and Gewehr 98 LOD0 GLBs with parts/sockets; committed `ww1_animation_library.res` lower-body source clips for `rifle_aim_walk` (`walk_fwd`), `rifle_aim_jog` (`jog_fwd`) and `rifle_death_fall` (`death_front`).
- **Timeline:** `game/src/rules/ww1_action_timeline.gd` (pure rules) drives event names/times and the per-frame bolt/trigger/magazine/clip snapshots used for part tracks.
- **Tools:** Godot 4.8 headless authoring/compile/validation; no Blender scene was needed because the existing `SoldierPoser` + `weapon_fit` solve already runs on the committed rigs. No external files were downloaded; `provenance.external_sources_downloaded` is `[]`.
- **Raw authored JSON:** the intermediate pose JSON (`rifle_combat_authored.json`, ~3.5 MB) is written to the temp work folder and is **not committed**; the committed scripts + committed basis assets reproduce it.

## Authoring pipeline

Scripts under `tools/ww1_anim/`:

| Script | Role |
|---|---|
| `author_rifle_combat.gd` | Godot headless authoring solver. Loads British/German LOD0 rigs, `grip_poses.json`, weapon sockets/part pivots and the committed base library; builds each clip pose at 30 fps by placing the torso/legs, solving arms with `weapon_fit` (and custom right-hand bolt/mag/clip frames during manipulation), computing the eye-mounted weapon transform, applying timeline snapshots for parts/events, and extracting local bone quaternions + pelvis position + `WeaponAttach` transform. Writes intermediate JSON to `--out`. |
| `build_rifle_combat_library.gd` | Godot headless compiler: writes `ww1_rifle_combat_library.res` with linear 30 fps rotation/position tracks, `WeaponAttach` position+rotation tracks, loop modes, and unique-name event markers. Applies the baked +90 deg Y mount offset on `WeaponAttach` rotation. |
| `build_rifle_combat_manifest.py` | Pure-stdlib builder: compiles `rifle_combat_manifest.json`, `RIFLE_COMBAT_PROVENANCE.md`, `RIFLE_COMBAT_LICENSE.txt` with clip metadata, event/part contract, provenance, honest gaps and file sizes/SHA-256 hashes. Deterministic for the same inputs. |

### Reproduce

Run from the repo root (worktree root in this branch); local Godot 4.8 console binary:

```powershell
$godot = "C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe"
$tmp = "C:\Users\Andrew\AppData\Local\Temp\opencode\anim_authoring"

# 1. Author pose JSON (temp, not committed)
& $godot --headless --path . --script res://tools/ww1_anim/author_rifle_combat.gd -- `
  --out "$tmp\rifle_combat_authored.json"

# 2. Compile the Godot AnimationLibrary
& $godot --headless --path . --script res://tools/ww1_anim/build_rifle_combat_library.gd -- `
  --src "$tmp\rifle_combat_authored.json" `
  --out res://game/assets/ww1/animations/ww1_rifle_combat_library.res

# 3. Rebuild manifest/provenance/license/hashes
python tools/ww1_anim/build_rifle_combat_manifest.py `
  --src "$tmp\rifle_combat_authored.json" `
  --library game/assets/ww1/animations/ww1_rifle_combat_library.res `
  --out-dir game/assets/ww1/animations
```

The author script prints `AUTHOR_CLIP <name> ... max_arm_err_mm=...` per clip; all clips are at/below ~4 mm arm wrist-target error except intentional reach clamping avoided by design (bayonet reduced to 1.6 mm). Step 2 prints `RIFLE_LIBRARY_WRITTEN ... clips=20 max_tracks=56 keys=46872 bytes=1257786`.

### How the poses are built

1. **Static stance clips** (aim idle/crouch, fire, bolt, reload, flinch, bayonet): `SoldierPoser` builds a staggered, knee-bent standing/crouched stance from the rest skeleton (`pelvis_yaw -10`, `twist -30`, `lean 7/8`, head counter-rotation/roll `13/12`, left clavicle protraction `-16`, leg IK to staggered ankles). The weapon transform is placed from the head-attached eye point: `eye_world = head_pose * eye_rest`, `weapon = (eye_world - weapon_basis * (0, sight_y, z_eye=0.16))`, using the same eye-line/cheek-weld parameters validated in the Integrated Bay; `aim` vectors pitch up slightly (`+0.018` SMLE / `+0.010` G98).
2. **Arms/fingers:** `apply_weapon_fit_arm` places left/right wrists from `weapon_fit[weapon]` `wrist_pos_m` + `hand_rot_quat_xyzw` and applies the weapon-specific finger grip presets. During bolt/reload, the right hand blends between the weapon-local stock grip, an open/relaxed preset, and a closed bolt-knob grasp; its targets follow the actual weapon-local `bolt_handle` socket transformed by the animated `Bolt` pivot (lift/travel), magazine transform/contact offset, fresh-magazine path or G98 stripper-clip prop path. Left hand remains solved to the fore-end support fit for every frame.
3. **Aim-locomotion clips:** the lower body (pelvis rotation/position + legs/feet) comes from the committed CC0 `walk_fwd` / `jog_fwd` tracks; the upper body uses the captured static shouldered-aim torso/head/clavicle globals attached to the animated pelvis, so the rifle/head/arms stay steadily shouldered while the legs stride. The blink-free weapon/arm geometry is then re-solved per frame. Loop seam equals frame 0.
4. **Fire/flinch/bayonet:** impulse-shaped overlays (smooth attack/decay pulse, zero at both ends) on pelvis offset, spine lean/twist, head nod/roll and a weapon-local kick/lunge transform; arms are re-solved to the weapon each frame, so both hands stay attached and the clip returns to the neutral aim pose for clean blend-out.
5. **Death:** blends aim-stance globals to the committed CC0 `death_front` pose over the first 0.34 s; the rifle/forearms/clavicles stay rigidly related to the animated chest (`chest_delta * aim_weapon_xf * local droop`), ending with the rifle laid across the torso. Final pose is held by pausing the lab tree.
6. **Loop/seam/quaternion handling:** 30 fps samples, unit quaternions, per-track hemisphere continuity, first=last keys for loops and for all one-shots that return to aim; events/part tracks sampled from a fresh `WW1ActionTimeline` run for each action clip (so bolt/reload/fire/bayonet timings match `game/src/rules/ww1_action_timeline.gd` exactly).

### `WeaponAttach` mount convention (important for runtime)

The raw shouldered weapon orientation is ~180 deg yaw, whose quaternion has `w ~ 0` and crosses the quaternion hemisphere boundary between clips; Godot's `AnimationTree` Blend2/OneShot blending then interpolates opposite-hemisphere quaternions and produces a ~100 deg weapon rotation error during crossfades (verified/reproduced). To avoid that, `build_rifle_combat_library.gd` right-multiplies every baked `WeaponAttach` rotation by a fixed **`M = +90 deg about weapon-local Y`** and stores `WeaponAttach.position` unchanged. This keeps `|w| >= 0.62` on every key of every clip and makes blended tracks match the baked skeleton/finger poses.

Runtime contract (also in `rifle_combat_manifest.json` `part_contract.weapon_attach`):

```gdscript
# Character root; tracks resolve with AnimationPlayer.root_node = NodePath("..")
var attach := Node3D.new()
attach.name = "WeaponAttach"
char_root.add_child(attach)
var weapon_scene: Node3D = load_weapon_glb()
attach.add_child(weapon_scene)
# local rotation -90 deg about weapon-local Y, identity translation:
weapon_scene.transform = Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3.ZERO)
# clip tracks: Armature/Skeleton3D:<bone> (53 rot + pelvis pos), WeaponAttach (pos + rot)
# Actual weapon transform = WeaponAttach.transform * weapon_scene.transform
```

`part_contract` fields: `baked_mount_rotation_deg [0,90,0]`, `baked_mount_rotation_quat_xyzw [0, 0.70710678, 0, 0.70710678]`, `child_weapon_local_rotation_deg [0,-90,0]`, `child_weapon_local_quat_xyzw [0, -0.70710678, 0, 0.70710678]`. Without the child -90 deg Y rotation the weapon appears rotated 90 deg around its own long axis; the weapon GLB itself is not modified.

### Event and moving-part contract

`rifle_combat_manifest.json` per clip stores:

- `events`: sorted `{t, event, part, fx, audio, data}` entries. `part` is one of `trigger`, `muzzle`, `bolt`, `ejection`, `magazine`, `clip`, `bayonet`, `body`. Names/times match `WW1ActionTimeline` for bolt/reload/fire/bayonet; flinch/death use `hit`, `flinch_peak`, `flinch_recover`, `death_start`, `knee_buckle`, `body_impact`, `death_end`. The library also stores matching unique-name Animation markers (same-time companion events nudged by 0.25 ms because Godot allows one marker per timestamp).
- `part_tracks`: dense 30 fps arrays length `frame_count`:
  - `bolt_lift_deg`, `bolt_travel_m` (from timeline; max 62 deg / 0.085 m; rest 0),
  - `trigger_pull` (0..1; rotates trigger -16 deg about local X),
  - `mag_drop_m` (SMLE positive drop distance 0..0.14 m; render offset `-mag_drop` along weapon Y), `magazine_visible`,
  - `fresh_magazine_visible`, `fresh_magazine_pos`, `fresh_magazine_rot_deg` (SMLE fresh magazine prop in weapon-local space; duplicate of the `Magazine` mesh),
  - `clip_visible`, `clip_pos`, `clip_rot_deg`, `clip_rounds_pushed` (G98 stripper-clip prop at weapon-local `(0, 0.040, -0.082)`, 5 rounds; hide first N rounds as pushed).
- `weapon_attach`: baked tracks metadata (see mount convention above).
- `weapon_id`, `faction`, `variant_of`, `priority`, `duration_s`, `loop`, `frame_count`, `description`, `stats`.

Part motion formulas (`part_contract`):

- `Bolt`: `Basis = rest.base * Basis(Z, deg_to_rad(lift_deg))`, `origin = rest.origin + Vector3(0,0,travel_m)`.
- `Trigger`: `Basis = rest.base * Basis(X, deg_to_rad(-16 * trigger_pull))`.
- SMLE `Magazine`: `origin = rest.origin - Vector3(0, mag_drop_m, 0)`, visible per `magazine_visible`; fresh prop mesh at `fresh_magazine_pos/rot`.
- G98 `Clip` prop: node transform from `clip_pos` / `clip_rot_deg` (Euler degrees) while `clip_visible`; rounds hidden per `clip_rounds_pushed`.
- Muzzle at socket `muzzle`; casing at socket `ejection` on `casing_eject`.

`lookdev/rifle_anim_lab/rifle_anim_actor.gd` is a reference consumer: it builds the primary BlendSpace1D (`rifle_aim_idle` at 0.0, `rifle_aim_walk` at 2.4, `rifle_aim_jog` at 4.2), blends to `rifle_aim_crouch` via `AnimationNodeBlend2`, uses one `AnimationNodeOneShot` with a swappable `AnimationNodeAnimation` shot slot for action groups (`fadein 0.06 s`, `fadeout 0.10 s`; `fadeout 0` for death, then pauses the tree to hold the corpse pose), attaches the weapon GLB under `WeaponAttach` with the -90 deg Y child mount, and applies manifest `part_tracks`/`events` incrementally while advancing manually (`callback_mode_process = MANUAL`).

## Rifle Animation Lab / Probe (`lookdev/rifle_anim_lab/`)

Files: `rifle_anim_lab.tscn`, `rifle_anim_lab.gd` (world, validation, render matrix, CPU bench), `rifle_anim_actor.gd` (AnimationTree + WeaponAttach + part/event runtime), `render_sheets.gd` (2560x1440 contact sheets).

- **World/lighting:** Forward+ overcast HDRI sky, one 2048 two-split warm sun with crisp PCF shadows, cool fill, ACES exposure 0.95 / contrast 1.10 / saturation 0.90, light depth fog; 80 m mud ground + committed trench-kit props (duckboards underfoot, ammo crate stack, barrel, sandbag parapets/cluster). Lab-only character skinning workaround carried over from the Integrated Bay (remaps gear arm-weighted vertices to torso and cuts uniform torso/arm bridge faces) removes stretched cloth sheets when arms raise; it leaves a visible cut hole on the upper back in rear views (see gaps).
- **Headless validation** (`res://lookdev/rifle_anim_lab/rifle_anim_lab.tscn --headless --report=...`): loads British/German LOD0 + LOD1 actors (LOD0 SMLE/G98 and LOD1 SMLE/G98), exercises base aim idle/walk/jog/crouch through the AnimationTree, all 6 action groups including reloads, checks grip errors/rotations, eye-line weapon-local alignment, pose deltas, part values, required events/order, action clear/part reset, death corpse hold/reset, finite bounds and blends; measures 8 LOD1 and 24 LOD2 actor CPU with 3 x 60-frame trials (median reported).
- **Render mode:** 67 shots per resolution at 1920x1080 and 1600x900: both factions' aim idle/crouch/walk/jog phases, fire recoil (muzzle flash event), 4 bolt phases, 6 reload phases (SMLE mag / G98 clip), hit flinch, bayonet thrust, 3 death phases, aim/stance/hand/bolt/reload diagnostics, LOD1 aim/bolt/reload, and an 8-actor trench range squad still.

### Latest local results (2026-12-28, outside repo)

Root: `C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\anim_authoring\final\`

- Validation report: `final\lab_validation.json` — **531 checks, 0 errors**, `RIFLE_LAB_DONE ok=true`; final verification summary `final\final_verification.json`.
- Stills (all PNGs match exact requested dimensions; bytes non-blank visual QA on key stills and all 7 sheets):
  - `final\1920x1080\` — **67 PNGs** (737,346-1,877,533 bytes).
  - `final\1600x900\` — **67 PNGs** (552,171-1,362,560 bytes).
  - Shot naming: `{british,german}_rifle_<group>[_pN].png`, `{faction}_aim_idle_full.png`, `{faction}_diag_{aim_side,aim_front,aim_rear,right_hand,left_hand,bolt_hand,reload_hand}.png`, `{faction}_lod1_{aim_idle,bolt_cycle,reload}.png`, `squad_range.png`.
- Contact sheets (2560x1440, outside repo) in `final\sheets\`:
  - `sheet_british_aim_loco.png` (9), `sheet_british_bolt_reload.png` (9), `sheet_british_reactions_hands.png` (9),
  - `sheet_german_aim_loco.png` (9), `sheet_german_bolt_reload.png` (9), `sheet_german_reactions_hands.png` (9),
  - `sheet_diagnostics_squad_lod1.png` (9: bolt/clip/reload hand closeups, 8-actor range, LOD1 rigs).
- Contact-sheet command: windowed Godot `--path . -s res://lookdev/rifle_anim_lab/render_sheets.gd -- --shots=<dir> --out=<dir>` (SubViewport readback unavailable headless).

### CPU / performance (headless, manual `AnimationTree.advance`, no rendering/skinning)

Median of 3 x 60-frame trials, mixed aim walk/jog/crouch + active bolt/reload one-shots, event/part sampling included:

| Case | Total/frame | Per actor/frame | Trials |
|---|---:|---:|---|
| 8 actors LOD1 | 317.1 us | 39.6 us | 313.9 / 317.1 / 393.0 us |
| 24 actors LOD2 | 743.3 us | 31.0 us | 675.5 / 743.3 / 786.5 us |

- Compared with the old `lookdev/anim_drill/` GDScript IK overlay (8 actors 2.33-2.56 ms; 24 actors 7.35-7.45 ms; ~306 us/actor/frame), the baked AnimationTree path is **~7.5-10x cheaper** and has **no per-frame SoldierPoser/IK or pose copying**. Both measured cases stay under the 1.0 ms `animation_cpu_ms_max` budget on this run; machine load causes ±20-30% variation between runs (not a GPU frame-time measurement).
- Remaining runtime cost is C++ AnimationTree blending (BlendSpace1D + Blend2 + one OneShot), our small GDScript event/part timer, and (in the lab only) per-shot mesh sanitize at load. Faster further by replacing the lab's single OneShot animation swap with a baked state machine or running events via engine method/marker tracks; not needed for this slice.
- No per-frame IK remains for these clips. Grip finger poses are baked from `grip_poses.json`; there is no runtime grip modifier. The only overlay left is lab-side static character skinning sanitization at load (not per frame), and the not-yet-migrated old `anim_drill` prototype remains separate.

## Visual review (1920x1080 stills + 1080p/720p contact sheets inspected)

- **Aim stance (SMLE and G98):** eye-aligned shouldered rifle, stock butt at the shoulder pocket, cheek at the comb/head roll, right hand thumb-up wrapped on the stock wrist with index on the trigger guard/trigger area, left hand cupped under the fore-end; both rifles read correctly with the correct muzzle/sight/receiver placement and no exploded limbs. Aim walk/jog keep the rifle shouldered and steady over the CC0 gait lower body; loop seams and sprint/jog knee lifts read naturally.
- **Fire recoil:** short kick back/up, trigger blade rotates at 0.035 s, muzzle flash event appears at the muzzle (small warm cone primitive), both hands stay attached, body settles back to aim.
- **Bolt cycle:** right hand leaves the wrist, reaches over the receiver to follow the bolt handle lift/retract/forward/lock; bolt part visibly raises 62 deg and retracts 0.085 m; hand returns to stock as bolt locks; left support stays fixed. Hand closeups show the fingers curled around the receiver/handle area at 0.36 s.
- **SMLE reload:** right hand drops to the magazine (old magazine visible dropping), returns with a dark box magazine from the belt pouch, seats it, moves back to bolt to close, returns to the trigger grip. Closeup shows the fresh magazine held in the right hand.
- **G98 reload:** right hand moves from bolt to the receiver top, guides/inserts the grey stripper-clip prop, pushes through 5 round cycles, releases the clip while moving back to the bolt, closes and returns. Closeup at 1.02 s shows the clip strip/rounds near the receiver and the right hand on it.
- **Hit flinch / bayonet / death:** flinch reads as a small torso/head jolt with the rifle staying shouldered; bayonet thrust is a modest forward lunge (subtle in stills, no bayonet mesh); death collapses from aim onto the back with the rifle rotated across the chest/torso rather than pointing at the sky (final pose held).
- **LOD1 and 8-actor range:** LOD1 aim/bolt/reload read cleanly; 8-actor range shows British/German troops in mixed walk/jog/crouch/bolt/reload poses around the trench-kit props.

## Honest gaps / limitations

- **Not wired into mission runtime, AI, UI or the `anim_drill` prototype** (separate stream). Runtime integration needs an AnimationTree resource/gameplay animator, gameplay-state transitions (aim raise/lower, sprint carry, prone/crawl, trench peek/duck), and LOD/update-rate policy. The old `lookdev/anim_drill/` still uses the GDScript overlay; it was left unchanged.
- **Cross-faction fit:** SMLE clips are solved on the British rest rig and G98 clips on the German rest rig (rest offsets differ by ~1-2 cm); the other faction's rig can play them structurally (53 shared bone names) but exact hand/eye fit is authored for the matching faction/weapon pair. LOD0/LOD1 share the same rig and pass with 0.0 wrist error in the lab.
- **No separate aim/lower raise transition, low-ready/carry, sprint-carry, grenade throw (underhand/overhand), running reload, crouch-walk, prone/crawl, trench peek/duck, ladder/vault or directional deaths/ragdoll.** `rifle_aim_crouch` has no crouch-locomotion partner; movement uses aim_walk/aim_jog. `rifle_bayonet_thrust` has no bayonet mesh. `rifle_death_fall` is the single generic `death_front` collapse.
- **Weapon parts are manifest-driven**, not keyed inside the AnimationLibrary; consumers must apply `part_tracks` and sync FX/audio from `events` (the lab actor is the reference). G98 clip prop and SMLE fresh magazine are simple runtime prop primitives/duplicates, not authored hero props; the dropped SMLE magazine hides/reappears per schedule; no casing model is spawned in the lab (event/metadata present).
- **Hand/finger limits:** fingers use the committed `weapon_fit` grip/relaxed/closed presets blended by weights, not per-digit contact IK; during bolt/reload the hand frame is a fixed weapon-local orientation (not wrapped precisely around each part), and the trigger finger stays in the grip curl while only the trigger blade rotates. Closeups show plausible contact but minor clipping/gaps of a few millimetres are possible. G98/SMLE bolt knob is largely occluded by the hand at some closeup angles.
- **Lab-only skinning workaround:** the character GLBs still have mixed torso/arm uniform weights/gear arm weights. The lab remaps/cuts at load; stretched cloth sheets are suppressed, but rear views show a cut hole on the upper back (visible in `*_diag_aim_rear.png`). Upstream GLB weight repair remains pending.
- **Muzzle flash/casings/clip props** are simple untextured primitives. No cloth/hair/sling secondary motion; `Sling` is hidden in the lab. No manual/blind visual QA sign-off; CPU numbers are headless wall-clock on a busy dev machine, no GPU frame-time measurement. Clips are stylised project-authored keyframe/solver output, not hand-polished AAA animation.

## Tests / verification

- `tests/unit/ww1_rifle_anim_test.gd` (4 tests): library/manifest structure (20 clips, 56 tracks, loop modes, durations, quaternion continuity, loop/return seams, event markers), timeline parity (bolt/reload/fire/bayonet event names/times/durations vs `WW1ActionTimeline`, part track maxima, mount/part contract, file hashes, honest gaps), resolution on British/German LOD0/LOD1 rigs (bone paths, 53 bones, weapon_fit data), and runtime actor state/action checks (direct track pose/grip checks + actor event/part timer across all action groups, death freeze/reset).
- `game/tests/unit/tools/test_ww1_rifle_anim.py` (4 tests): committed file hashes/budget, inventory/variants/events/part tracks, attach/part contract/provenance/honest gaps/tool checks, deterministic manifest builder.
- Lab headless validation (`rifle_anim_lab.tscn -- --report=...`): 531 checks / 0 errors (includes real AnimationTree BlendSpace1D + crouch blend + OneShot stepping, LOD0/LOD1 actors, eye-line checks, part/event stepping, death hold, CPU bench).
- Full repo gates (recorded in commit message): `python tools/dev.py verify`, `test`, `coverage`, `godot-test`, multiplayer harness.

## Commands (lab)

```powershell
$godot = "C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe"
$final = "C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\anim_authoring\final"

# Headless validation + CPU bench
& $godot --headless --path . res://lookdev/rifle_anim_lab/rifle_anim_lab.tscn -- --report="$final\lab_validation.json"

# Forward+ 1920x1080 and 1600x900 stills (windowed)
& $godot --path . res://lookdev/rifle_anim_lab/rifle_anim_lab.tscn -- --shots="$final\1920x1080" --width=1920 --height=1080
& $godot --path . res://lookdev/rifle_anim_lab/rifle_anim_lab.tscn -- --shots="$final\1600x900" --width=1600 --height=900

# Contact sheets (windowed; SubViewport readback unavailable headless)
& $godot --path . --resolution 1280x720 --windowed --script res://lookdev/rifle_anim_lab/render_sheets.gd -- `
  --shots="$final\1920x1080" --out="$final\sheets"

# Targeted test run
& $godot --headless --path . --script res://tests/run_tests.gd -- --filter ww1_rifle_anim
python -m pytest game/tests/unit/tools/test_ww1_rifle_anim.py -q
```
