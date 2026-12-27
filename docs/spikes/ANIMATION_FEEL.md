# Spike: Animation & First/Third-Person Game Feel (WW1 Pivot)

**Status:** Spike complete (code/asset audit + headless Godot 4.8 prototype); no production code changed
**Date:** 2026-12-27
**Branch:** `spike/animation-feel` (from `main` 9d120a9)
**Scope:** How WW1 soldiers and weapons should move and feel grounded in Janus; what to scrap, what to keep, the target runtime architecture, the asset/animation pipeline, effort/cost, and measurable feel targets.
**Related docs:** `docs/design/CORE_COMBAT.md`, `docs/design/CHARACTER_ASSETS.md`, `docs/design/GRAPHICS_TARGET.md`, `docs/design/UNIFIED_ART_STYLE.md`, `docs/V1_BACKLOG.md` (V1-040/041/048)

---

## 0. TL;DR (opinionated verdict)

1. **The current approach cannot be tuned into "grounded". It has to be replaced, not polished.**
   The runtime generates body motion from **two clips** (`walk` 1.0 s, `run` 0.625 s, no idle/aim/fire/reload/crouch/death) blended by hand-written GDScript, and generates first-person weapon motion from **sine waves and two hard-coded poses** applied to a **single rigid gun mesh** whose "hands" are two rigid, fingerless wrists IK-welded to it. Every action (ADS, reload, recoil, firing) moves the gun block; nothing in the world actually operates (no bolt, no magazine/clip, no trigger, no hand leaving the grip, no foot contact events). That is the root cause of the "stiff / floating / arcadey" feedback.
2. **The prerequisite is a rig and weapon-rig upgrade, not code.** The existing characters are 24-bone, 300k-triangle, single-LOD AI-generated GLBs with **no finger bones**, no idle clip, and 25 Hz keyframes. The weapons are one-piece OBJ meshes with no moving parts or sockets. Until there is a 50-65 bone game rig with fingers + hand meshes, LODs, and weapons split into operating parts (bolt/charging handle/clip/mag/trigger/sling) with grip/muzzle/ejection sockets, no `AnimationTree` work will look or feel right.
3. **Target architecture (Godot 4.8, $0 runtime, no new deps):** authored clip set -> `AnimationTree` (state machine + blend spaces + filtered upper-body action layer + additive layer) -> `SkeletonModifier3D` stack (`TwoBoneIK3D` arm/leg IK, `AimModifier3D`/`LookAtModifier3D`, `CopyTransformModifier3D`, optional spring bones) -> thin procedural additive layer (camera/weapon springs, sway, bob, recoil, ADS, weapon collision). Keep game-authoritative timing in pure rules, drive clips/events from it.
4. **One skeleton, two render layers:** recommend full-body rig with a dedicated first-person arms mesh so first-person and third-person share clips and the player can see their own body/boots when looking down. Do not build a separate FP skeleton unless forced.
5. **Mocap gives locomotion; WW1 weapon handling must be hand-keyed.** CMU Mocap (free for all uses, no resale of data) and Quaternius Universal Animation Library (CC0, free Standard subset, paid full/source tier) cover generic locomotion/reacts. Bolt cycling, stripper clips, Enfield magazine swaps, belt feeds, bayonet, gas mask, trench traversals are WW1-specific and must be keyed (or heavily adapted) in Blender. Mixamo is usable in shipped games but is a poor pipeline dependency (account-gated, non-reproducible, raw-file redistribution banned, no AI training).
6. **Cost:** $0 mandatory software/licensing (Blender, Godot, CMU, Quaternius Standard). Optional one-time spend only for a paid animation pack tier or commissioned keying. Dominant cost is art/animation labor, not tools.
7. **Recommended first slice:** do **not** touch `mission.gd` animation until a standalone "Rifle Feel Lab" scene proves one bolt-action rifle, one enemy, one trench traversal end-to-end. Estimated 8-12 person-days for that proof; 30-50 person-days for the full P0 WW1 vertical-slice set.

---

## 1. Blunt Diagnosis of Current Animation & Game Feel

### 1.1 What the code actually does today

| Area | Current implementation | Evidence |
|---|---|---|
| Character rigs | 7 committed Grab3D GLBs, **24 bones** (`Hips`, 3 spine, neck/head + 2 helper bones, 2 arm chains of 3, 2 leg chains of 3 + toe). **No fingers, no twist bones, no face.** | `game/assets/characters/*/*.glb`, `CharacterAssetLibrary.SKELETON_BONES` |
| Character meshes | **300,000 tris / 185,531 verts** per character, 1 material, three embedded 4K/2K JPEGs, ~13.5-15.1 MB each (96.3 MiB total). | GLB inspection; `CHARACTER_ASSETS.md` |
| Clips | **Exactly two clips per GLB**: `walk` (1.0 s, 25 keys) and `run` (0.625 s, 16 keys), i.e. ~25 fps keys, `LINEAR` + a few `STEP` tracks, Hips translation is in-place with lateral drift, no true root motion. No idle, aim, fire, reload, bolt, crouch, jump, flinch or death clip. | GLB inspection; `CHARACTER_ASSETS.md` |
| Idle | "Idle" = **`walk` frame 0 held** (a mid-stride passing pose). | `CharacterActor.show_animation("idle")`, `IDLE_HOLD_TIME = 0.0` |
| Body animation runtime | `CharacterActor` pauses `AnimationPlayer` and **manually samples tracks in GDScript** every frame, then per-bone slerps walk/run/idle. Allocates new `Array`s for idle/run samples on every call. Only forward speed is considered: no strafe, backpedal, turn-in-place, crouch, jump/land, start/stop, events, foot IK or LODs. | `game/src/ui/character_actor.gd` (`_apply_blended_pose`, `advance_locomotion`, `_sample_clip`) |
| Stride speed sync | Playback is distance-driven against `WALK_NOMINAL_SPEED = 1.7`, `RUN_NOMINAL_SPEED = 3.6`, but the controller moves at **4.6 m/s run / 6.3 m/s sprint / 2.58 m/s crouch**. Run clip covers 2.25 m per cycle while the player covers 2.875 m per 0.625 s at run speed -> built-in foot slide. Below 2.8 m/s uses walk, above switches abruptly to run. | `character_actor.gd` constants, `movement_rules.gd` |
| Third-person mission actors | `_pose_rigged_character` mounts the weapon at a **body-relative position/rotation** (`low_pos`/`aim_pos` lerp), then runs custom GDScript 2-bone IK for both arms. Gun floats in front of chest, independent of a real weapon socket. Whole-root procedural pitch/roll/bob (`abs(sin)*0.03`) + gun Z-kick + red tint flash stand in for fire, aim, hit reaction. No aim offset, torso twist, crouch, reload, bolt, flinch clip or death clip. | `mission.gd` lines ~16004-16055 |
| Enemy/ally locomotion | Uses only atan2 facing lerp (`dt*6`) + forward walk/run; strafing/backpedaling moonwalks; no turn clip. Ambient battlefield actors are re-posed only every **0.05 s (20 Hz)** and freeze beyond 110 m. | `mission.gd`, `battlefield_runtime.gd` (`ACTOR_POSE_INTERVAL = 0.05`, `ACTOR_POSE_MAX_DISTANCE = 110`) |
| Death / corpse | Enemy node is hidden; a **separate rigid OBJ model** (`soldier_enemy`/`soldier_officer`) is spawned, tweened 0.22 s to roll 88 deg and sunk 0.3 m, with random yaw (uses global `randf()`, not the seeded RNG). No fall clip, no ragdoll, no body/asset continuity. | `mission.gd` `_spawn_corpse` (~line 15282) |
| Remote players | Only walk/run scaled by planar speed; downed/dead = tilt `mesh.rotation.z`. No crouch, jump, aim or action poses; local player's rigged body is hidden. | `mission.gd` `_update_player_visuals` |
| First-person arms | Arm-only skinned extraction from the character GLB (6 arm bones only), scaled **1.36x hip / 1.06x ADS**, two-bone IK solved **in GDScript every frame** onto hard-coded per-weapon grip points with fixed elbow hints. Because the rig has no finger bones, hands are rigid claws. `_reload_t` is passed to `update_pose` and **ignored** - both hands stay glued to the weapon through reloads. | `game/src/ui/viewmodel_rig.gd` (`update_pose`, grip table) |
| FP weapon model | One rigid gun-only mesh per weapon (3.9k-8.9k tris); no moving bolt/slide/charging handle/trigger, no magazine/clip part in the real path (`_weapon_mag` only exists in primitive fallback), no animation, no sockets beyond muzzle/sight anchors. | `mission.gd` `_build_weapon_view`, `viewmodel_rig.gd` |
| FP sway / bob / recoil / ADS | `aim_blend` is a linear `move_toward(..., delta*7.5)` between two hard-coded poses; FOV lerp 12/s; near plane lerp. Mouse sway is clamped accumulated mouse delta (~1.3 deg max yaw) decaying at 7/s. Bob is `sin` on view-motion phase (±~12 mm vertical). Recoil is `_weapon_recoil` exponential decay adding Z translation + 35 deg pitch plus camera `RecoilPivot` from pure recoil rules. No sprint pose, no lowered/holstered/draw pose, no jump/land weapon lag, no FOV kick, no weapon collision, no flinch/suppression/shell-shock camera or weapon response. | `mission.gd` `_update_feedback_fx` (~9500-9615) |
| Reload / bolt / audio timing | Reload is a **timer** (`reload_time` 1.0-3.0 s from `weapons.json`) with a single sine envelope for the whole gun (dip 0.11 m, 22 deg pitch, 26 deg roll, 9 deg yaw). A generic `bolt_cycle` sound plays when the timer ends for every weapon type. There is no clip/mag/bolt/round-insertion motion, no per-weapon reload timeline, no fire/bolt-cycle pose, no casing ejection tied to an ejection event. | `mission.gd` `_start_reload`, `_finish_reload`, `_update_feedback_fx`, `AudioRules` |
| Camera / movement | `CharacterBody3D` capsule + `CameraPivot` at 1.4 m (0.9 m crouched, 0.16 s blend) + `RecoilPivot` + camera. `ViewMotionRules` outputs bounded stride/strafe/accel/turn/crouch springs: vertical <= 3.5 cm, lateral <= 3 cm, roll <= 1.35 deg, pitch <= 0.9 deg, ADS 0.12x. Footsteps fire on view-phase half-cycles (not clip foot plants). Jump has buffer/coyote (0.10 s) but no jump/land body or weapon animation. | `movement_rules.gd`, `view_motion_rules.gd`, `mission.gd` `_update_camera_motion` |
| Scoped / MG ADS | Scoped rifle hides gun + arms at full ADS behind HUD overlay; MG swaps a carry-handle material to transparent. | `mission.gd` `_apply_ads_sight_clearance` |

Prototype inspection of one GLB imported into Godot 4.8 (headless, temp project) confirmed: 24 bones; `AnimationTree`-independent clips import as `walk` (1.0 s) / `run` (0.625 s), **39 tracks each** (down from 72 glTF channels, scale/static channels pruned), **`loop_mode = 0`** (not set to loop) and **`AnimationPlayer.root_motion_track` empty**.

### 1.2 Why it feels wrong (the "fundamentally wrong" part)

1. **Motion is synthesized, not animated.** Weight, anticipation, follow-through, asymmetry, overlap, ground contact and timing are what make animation read as physical. Today's body motion is a two-clip blend plus a sine-driven root bounce; the first-person weapon is a rigid block on springs. No amount of spring tuning fixes missing authored motion.
2. **Nothing is held or operated by hands.** The weapon moves through every action while both hands stay welded to it. Real reload/bolt/ADS/sprint feel comes from hands **leaving and re-contacting** parts (bolt knob, clip, magazine, fore-end, charging handle) and the weapon reacting to those forces.
3. **The weapon is not a machine.** No bolt, slide, magazine, clip, trigger, charging handle or sling means the single most characterful WW1 action - **working a bolt and clipping rounds** - is literally impossible to show. WW1 guns are slower, heavier and more manual than the WW2/modern guns the current content is named after (M1 Garand, M1919A4, M1918 Enfield); their feel *is* the manual cycle.
4. **Rig/animation data cannot support the required actions.** 24 bones, no fingers, no twist bones, no idle/aim/reload/death clips, 25 fps keys, 300k tris and one LOD. The character is both too heavy to instantiate in numbers and too coarse to animate hands.
5. **Everything is timer- or sine-driven, so events are detached from visuals.** Footsteps tick on the camera-bob phase, `bolt_cycle` plays when a reload timer ends, casings spawn at trigger pull, reloads finish on a stopwatch. Players read this mismatch subconsciously as "floating/arcadey".
6. **The tuning philosophy is "subtle and bounded" instead of "grounded and weighty".** Amplitudes are capped tightly and ADS scales motion to 0.12x; the weapon never lowers in sprint, never lags in jump/landing, never collides with cover. Groundedness comes from **contact, mass, timing and camera-body coupling**, not from making everything small.
7. **First-person and third-person are different worlds.** FP arms are extracted/shrunk/rescaled from a body that is hidden; third-person players use different body-relative gun code; corpses use a different OBJ mesh. There is no single animation source of truth.
8. **No state graph or layers.** Aim, fire, reload, sprint, crouch, hit, death are flags and timers inside a 719 KB `mission.gd`, not animation states with transitions, blend times and events. This is why every new weapon/action needs bespoke sine code and can't be authored.

### 1.3 Scrap vs. reuse

| Scrap / replace | Why | Replace with |
|---|---|---|
| `CharacterActor` manual track sampling + per-frame GDScript slerp + per-call array allocation | Slow, allocates, only supports 2 clips + held idle, no layers/events, scales badly to 60-bone rigs | `AnimationTree` (authored StateMachine + BlendSpace + filter/additive layers), C++ blending |
| `ViewmodelRig.update_pose` GDScript two-bone IK every frame + hard-coded grip offsets as the primary animation | Stiff, rigid hands, no fingers, no action motion, couples arms to gun block | Authored FP arm/hand/weapon clips + `TwoBoneIK3D`/`CopyTransformModifier3D` modifiers for grip correction only |
| Single-sine reload, linear ADS lerp, gun-block recoil, no sprint/draw pose | Reads as toy; cannot be synchronized to per-weapon mechanics | Per-weapon authored action clips with event tracks + spring additive recoil/sway |
| Timer-only reload/bolt + generic `bolt_cycle` at reload end | Audio/FX/visual desync | Pure rules timeline (single source of truth) + animation events mapped to audio/FX |
| Rigid OBJ corpse with tween + random yaw; navy `soldier_*` OBJ mismatching rigged actors | Visible asset/pose discontinuity | Authored death clips + active ragdoll (near) / baked corpse poses (far), same character mesh |
| Enemy/ally body-relative `Gun` node as primary mount; `_pose_rigged_character` root sine bob | Floating gun; no torso/head aim; no crouch/strafe/turn | Weapon socket on rig (`weapon_socket_r` / grip bones) + IK support hand; authored aim/turn/crouch/fire/reload clips; 2D/1D loco blend |
| Ambient 20 Hz skeleton pose updates & 300k-tri single-LOD characters | Stutter and GPU/CPU cost | Animation LOD (full <=25-30 m, simplified 15-20 Hz or clip-LOD at range, frozen/idle beyond), mesh LODs + impostor |
| Scoped ADS "hide gun and arms" hack | Breaks embodiment; acceptable only as temporary fallback | Proper scope rendering (rendering spike) or authored scope raise with ocular overlay masking |
| `mission.gd` inline animation/pose code | Untestable monolith | `CharacterAnimator`, `ViewmodelController`, `CameraFeel`, `WeaponAnimator` scenes/scripts + pure `*_timeline` rules |

| Reuse / keep | Why |
|---|---|
| `ViewMotionRules` deterministic pure rule module + tests | Good foundation for a camera additive layer: distance-driven stride, accel/strafe/crouch springs, ADS attenuation; extend (not throw away) with sprint FOV, landing weight, flinch/suppression/shell-shock and authored foot-event sampling |
| `CombatBallistics` recoil/recoil recovery rules | Authoritative, deterministic, tested; keep as aim/recoil source and feed visual springs |
| Per-weapon ADS sight anchors, FOV, near-plane values and calibrated hip poses (`_weapon_view_pose`) | Valuable calibration data; migrate into authored pose targets/resources |
| `first_person_arms.gdshader` appearance concept (merc palette/skin/glove/wetness) | Good idea; apply to new FP arms mesh |
| Muzzle flash/light/smoke/casing FX, audio pools/hooks, impact feedback | Already implemented; re-time them to animation events rather than shot/reload timers |
| Character asset catalog/manifests/license/hash tooling and tint/material pipeline | Reuse governance and materials; replace the 7 GLBs over time with new rigged/LOD assets |
| `tools/build_3d_assets.py` weapon generator (procedural vertex-colored PBR OBJ -> mesh) | Keep for gun bodies, but split operating parts into named nodes/bones and emit sockets (`muzzle`, `sight_rear/front`, `eject`, `grip_r`, `grip_l`, `bolt_handle`, `clip_well`, `sling`) |
| Input buffering (jump buffer/coyote, sprint-to-fire queue), grounded movement rules | Good feel primitives; wire them to animation states (e.g. sprint-out/raise clip duration must match sprint-to-fire delay) |

---

## 2. Recommended Animation Architecture

### 2.1 Engine capabilities verified in local Godot 4.8

Verified via `ClassDB` in the local `Godot_v4.8-stable_win64_console.exe` (temp project):

- **Available:** `AnimationTree`, `AnimationNodeStateMachine`, `AnimationNodeStateMachinePlayback`, `AnimationNodeBlendSpace1D`, `AnimationNodeBlendSpace2D`, `AnimationNodeBlend2`, `AnimationNodeAdd2`, `AnimationNodeAdd3`, `AnimationNodeOneShot`, `AnimationNodeTransition`, `AnimationNodeTimeScale`, `AnimationNodeSync`, `AnimationNodeAnimation`.
- **Skeleton modifiers (4.6+ system):** `SkeletonModifier3D`, `TwoBoneIK3D`, `ChainIK3D`, `FABRIK3D`, `CCDIK3D` (plus `SplineIK3D`/`JacobianIK3D`), `AimModifier3D`, `CopyTransformModifier3D`, `BoneConstraint3D`, `LookAtModifier3D`, `SpringBoneSimulator3D`, `BoneAttachment3D`. Legacy `SkeletonIK3D` still exists but should not be used for new work.
- **Setup gotchas found in the prototype:**
  - `TwoBoneIK3D` starts with **0 settings**; you must call `set_setting_count(n)` before `set_root_bone_name/set_middle_bone_name/set_end_bone_name/set_target_node/...` or the setters fail with out-of-bounds errors.
  - Use `set_use_virtual_end(i, false)` when the **wrist/hand bone origin** must reach the target (e.g. grip socket); otherwise the solver aims the end-bone tail. `set_pole_node` + `set_pole_direction` controls elbow/knee plane.
  - **Post-modifier result is not stored in bone poses.** `get_bone_global_pose()` called outside the modifier callback returns the animated pose. In the prototype, the IK result was visible inside `TwoBoneIK3D.modification_processed`; `skeleton_updated` did not emit in the headless `--script` harness. Gameplay code that needs the final hand position (e.g. muzzle origin) must read it from a `modification_processed` callback, a bone attachment queried after skeleton update in a real scene, or by computing muzzle from the rig/weapon node rather than the skeleton accessory API.
  - Existing GLBs have an `Armature` node scaled **0.01** (centimetre units). Bake scale to 1.0 / metres in the new rig export, or every IK target/raycast/offset needs conversion.
  - Imported GLB clips get `loop_mode = 0` and empty `root_motion_track`; loop flags and root-motion track (now an `AnimationMixer` property in 4.3+) must be configured explicitly.
  - Programmatic `AnimationNodeBlendSpace1D.add_blend_point` without names logs warnings in 4.8; author trees as `.tres`/`.tscn` or match the 4.8 add_blend_point signature.

### 2.2 Target runtime structure

```
Character (CharacterBody3D / Node3D)
 |- CharacterAnimator            # owns AnimationTree; inputs: velocity_local2D, grounded, crouch,
 |   |- AnimationTree            #   sprint, aim, action state, hit/flinch; outputs: events, state, phase
 |   |   |- Base StateMachine    # grounded state machine -> BlendSpaces (locomotion) + one-shots (jump/land/pivot/actions)
 |   |   |- Action Overlay Tree  # AnimationNodeBlendTree using filter_enabled/filter_paths (torso/arms/hands), driven by state or OneShot
 |   |   |- Additive Tree        # AnimationNodeAdd2/Add3: breathing, lean, recoil, flinch, suppression, shell-shock
 |   |   `- Weapon Action Branch # per-weapon clip tracks (arms/fingers) + weapon part tracks in one clip/library
 |   |- Skeleton3D
 |   |   |- TwoBoneIK3D  (arms -> weapon grip targets; influence 0..1)
 |   |   |- AimModifier3D / LookAtModifier3D (head/neck aim in 3rd person, clamped)
 |   |   |- TwoBoneIK3D  (legs -> foot targets, ground/trench step)
 |   |   |- CopyTransformModifier3D / BoneConstraint3D (socket/hand attachment, trigger finger/IK pinning)
 |   |   `- SpringBoneSimulator3D (optional; hero/near only: sling, webbing, helmet strap)
 |   |- WeaponSocket (Node3D) -> WeaponRig -> rigid parts: Body, Bolt, ChargingHandle, Magazine/Clip,
 |   |                                       Trigger, Sling, Socket_Muzzle, Socket_Eject, Socket_GripR/L,
 |   |                                       Socket_Support, Socket_SightRear/Front, Socket_Bayonet
 |   |- FPArms (MeshInstance3D on layer 2) + BodyMesh (layer 1; head hidden to FP camera)
 |   `- AnimationEventRelay       # method tracks -> typed signals (footstep_l/r, bolt_back, clip_in, ...)
 |- CapsuleShape3D, ...
`- (local player only) CameraRig
    CameraPivot (pitch, eye height, crouch) -> RecoilPivot (authoritative rules recoil) -> FeelPivot
      (stride/strafe/accel/landing springs + flinch/tremor/shell-shock) -> Camera3D (FOV spring)
```

**One skeleton, two render layers.** The recommended FP approach is not a separate skeleton: use one 50-65 bone game skeleton and two skinned meshes - a full body (LODs, shadows, seen by others and by your own camera when looking down) and a dedicated FP arms mesh (gloves, sleeves, near-camera detail, no shadows) on a render layer only the first-person camera sees. Head/upper torso can be excluded from the FP camera layer to avoid clipping; the camera lives at eye height, not parented to the animated head (so authored head bob does not fight mouse aim). Benefits: one clip set drives FP and TP, reload/bolt hold the same poses in both views, and the player can see boots/legs/torso in trenches - one of the strongest grounding cues in modern FPS games. Only fall back to a separate FP skeleton if the body rig cannot produce clean FP shoulder poses.

### 2.3 Animation layers and graph rules

- **Base StateMachine (whole body, authored):**
  - `locomotion` state with `BlendSpace2D` (or dedicated 1D forward + strafe blend spaces): walk / jog / sprint / crouch-walk / crouch-run, plus backpedal. Speed axis uses authored "clip ground speed" metadata; controller or `AnimationTree` blend position is driven by **actual planar velocity relative to facing**, not a boolean. Playback speed is corrected (`actual_speed / authored_speed`, clamped 0.75-1.35) to minimize foot slide.
  - `idle` variants: low-ready rifle, shouldered/ready, trench-idle, crouch-idle, wounded/suppression idle.
  - Transition nodes / one-shots: `start_*` (0.12-0.2 s), `stop_*` (0.15-0.25 s), `turn_l/r_90/180` (in-place pivots), `jump_start/air/land` (landing compressed by fall speed), `vault`, `ladder_up/down`, `crouch_in/out`, `prone_in/out`, `hit_flinch*`, `stagger*`, `death_*`.
  - Transitions use `AnimationNodeStateMachine` xfade 0.12-0.25 s (loco) and 0.06-0.12 s (actions). Mirror/sync walk-run foot phase with `AnimationNodeSync` or shared sync group so transition crossfades do not step on opposite feet.
- **Action/override layer (upper body):** `AnimationNodeBlendTree` with `filter_enabled = true` and `filter_paths` set to spine/chest/neck/arm/hand/finger/weapon tracks. Contains `AnimationNodeOneShot` or nested state machine for `aim_ads`, `fire`, `bolt_cycle`, `reload_*`, `melee_*`, `throw_grenade`, `bandage`, `gas_mask`, `interact`. Root/hips and legs stay on the base loco layer so the soldier can load/bolt while moving (WW1-critical).
- **Additive layer:** `AnimationNodeAdd2`/`Add3` with short authored additive clips (or pure procedural node offsets later) for recoil kick, breathing, movement lean, hit flinch, suppressed tremble. ADD rather than LERP so it composes over any state.
- **Weapon parts:** best packaged as one `Animation` resource per action that carries both skeleton tracks AND weapon part tracks (bolt rotation/translation, clip/mag path, charging handle). Because a single `AnimationPlayer` rooted above both skeleton and weapon can address both, this gives one timeline, one event list, one duration. The weapon rig must live under that player's root and be present in every character (enemies get a simplified variant of the same actions).
- **Events:** use `Animation.TYPE_METHOD` tracks calling `_on_anim_event(name)` on `AnimationEventRelay` (or `Animation` markers if preferred in 4.8). Event names are data, not code: `foot_l`, `foot_r`, `bolt_unlock`, `bolt_back`, `bolt_forward`, `bolt_lock`, `casing_eject`, `clip_out`, `clip_in`, `mag_out`, `mag_in`, `slide_release`, `belt_in`, `cover_close`, `charge_back`, `charge_release`, `melee_window_open/close`, `grenade_release`, `bandage_apply`, `mask_seat`, `reload_ready`, `action_end`. This is the only mechanism that should trigger footsteps, casing ejection, bolt/clip foley, hit windows and camera micro-impulses.
- **Authoring form:** commit `AnimationTree`/`.tres`/`.glb`/`.tscn` resources authored in Godot/Blender rather than building trees and clips purely in GDScript. Keep code for inputs/outputs and rare procedural fallbacks.

### 2.4 Root motion vs in-place

- **Use in-place clips + code-driven capsule movement as the default.** The game already has deterministic, host-authoritative `CharacterBody3D` movement (`movement_rules.gd`) and network snapshots; in-place clips keep prediction/replication simple and testable. Author every locomotion clip at a known ground speed and store `clip_distance_m`/`authored_speed` metadata in the animation manifest; drive playback rate from actual speed (along facing) and foot-plant events from clip time.
- **Use authored root motion only for scripted/contextual traversals** (vault, trench climb-out, ladder, ledge mantle) where the body trajectory must match geometry. Play the clip on a temporary `Traversal` state (controller locked), extract motion with `AnimationMixer` root-motion track or a pure trajectory curve in rules, and replicate start animation + start transform + start time; deterministic start/end positions matter more than blend smoothness here. Give each traversal a gameplay capsule path (warp) so it cannot desync on slopes.
- **Never use root-motion-driven yaw for combat movement.** Keep aim/strafe authority on the capsule; turn-in-place clips are visual and only trigger when stationary.

### 2.5 First-person arm and weapon rig pipeline

- **Body skeleton (~54-62 bones):** root/hips, spine1-3 + chest, neck, head, clavicle L/R, upper arm/forearm/hand L/R, forearm twist or roll bones, **5 fingers x 3 phalanges x 2 hands (30)**, upper leg/lower leg/foot/toe L/R, plus optional helper bones (sling root, gaze/aim, backpack). Naming compatible with `SkeletonProfileHumanoid`/Mixamo conventions for retargeting.
- **FP arms mesh:** gloved hands + forearms + sleeve cuffs only (~8-15k tris), 2K texture shared with body atlas or a small FP atlas (glove leather, wool sleeve, stitch/cuff detail), skinned 4 influences to the same arm/finger bones. Exclude upper arms/head/body from FP camera render layer as needed.
- **Hand poses:** author a small library of grip shapes (rifle grip, bolt knob pinch, clip pinch, magazine grasp, charging handle, trigger discipline, relaxed, bandage, grenade pin, ladder rung) as finger bone poses/clips; blend them in the action layer or drive via `BoneConstraint3D`/pose library. This is what makes hands read as hands.
- **Weapon rig (per weapon):** one Node3D hierarchy (or single skinned mesh with bones) exposing named nodes: `Body`, `Bolt` (pivot at receiver axis, translate+rotate), `ChargingHandle`, `Magazine`/`Clip`, `Trigger`, `Hammer`, optional `Sling` (2-3 bones), and Marker3D sockets: `Muzzle`, `Eject`, `SightRear`, `SightFront`, `GripR`, `GripL`, `SupportFore`, `SupportClip`, `SupportBolt`, `BayonetLug`, `SlingAttach`. Generated by `tools/build_3d_assets.py` (split primitives into child nodes instead of baking one OBJ) with a per-weapon socket manifest. Gun-only high-detail view model <=9k tris; world LOD <=3-4k.
- **Grip and IK strategy:** weapon defines the hand targets; authored base clips place hands near them; `TwoBoneIK3D` arms (influence 1.0 hip, 0.6-0.8 ADS or per-pose) correct the wrist to `GripR`/`Support*` sockets, with elbows driven by pole targets. During reload/bolt, arm IK influence keys to 0 (or target switches to clip/bolt socket via `CopyTransformModifier3D`) and authored hand animation takes over. Do not rely on IK to produce the action itself.
- **Weapon-side procedural layer (`ViewmodelController`):** sit above the authored animation on a `ViewmodelRoot`/`WeaponSpring` node, applying:
  - Look sway: critically damped angular spring following look delta (hip up to ~1.8 deg yaw / 1.2 deg pitch, phase-lagged, settle 0.12-0.18 s; ADS scale 0.10-0.15x).
  - Bob: driven from clip foot-contact phase or distance phase, deterministic amplitude by stance/speed (hip vertical ~8-15 mm, slightly asynchronous to camera; ADS near-zero; sprint larger, roll component).
  - Recoil: impulse spring (position -Z 15-35 mm, pitch 2-5 deg, slight roll/yaw jitter seeded) plus camera recoil from `CombatBallistics`; recovery 0.25-0.4 s, not a lerp-to-zero at fixed 9/s.
  - Breathing: figure-8 pose drift with hold-breath option at ADS (0.5-1 deg hip, ~0.05-0.1 deg ADS), reduced while moving/sprinting.
  - State poses: authored or additive offsets for `low_ready`, `sprint_carry` (weapon across chest / muzzle down), `jump/air` (weapon lags down), `land` (weight dip), `crouch`, `cover_raise`, `draw/holster`.
  - Weapon collision: 2 rays from camera (center + slightly right/forward) or short sphere cast toward walls/sandbags/trench lip; pushes weapon back/up/rotates, never lets barrel clip through cover; fades out during ADS/actions. Run in `_process` at 60 Hz with max 2 rays.
- **FP camera stack:** keep the authoritative look/aim (`camera_pivot` yaw/pitch + `recoil_pivot` rules recoil) separate from feel offsets. Add a `FeelPivot`/camera-offset spring layer (existing `ViewMotionRules` extended, or new `CameraFeelRules` pure module) that adds position/roll/pitch/FOV impressions without ever rotating the aim vector used for projectiles. Every effect must be deterministic and headless-testable.

### 2.6 Camera / body feel rules

- **ADS transition:** authored hip->ADS blend is a timed curve (e.g. 0.22 s raise, 0.18 s lower) with FOV and near-plane eased in sync; sight alignment at 100% must match the existing `ads_pose_from_sights` test. Sprint->ads cancels sprint and passes through `raise` (see timing targets).
- **Sprint:** forward-only, FOV +3-5 deg over 0.25 s, weapon lowered/canted (authored sprint carry, not just bob), camera stride amplitude increased ~15-25%, breathing heavier. Sprint-to-fire delay must equal the visible raise/cycle time (current hidden 0.18 s queue replaced by clip-driven `sprint_out -> fire_ready -> shot`).
- **Crouch/trench:** smooth eye-height curve 0.16-0.2 s (already), crouched locomotion clips, weapon held tighter/higher, trench-specific cover peek/fire clips; camera dips with footstep weight and stays lower during sprint-crouch.
- **Jump/landing:** existing jump buffer/coyote stays; play `jump_start`, `air` (legs trail), `land` (knee bend + camera dip + weapon inertia). Landing dip scales with impact speed; no animation-driven aim change.
- **Flinch / suppression / shell-shock:** hit flinch = additive upper-body clip + brief camera shake and weapon jolt (directional by damage source); suppression = additive weapon/camera tremor scaled by `suppressed_timer`, no aim corruption; shell-shock = 2-4 s camera wobble/pitch drift + FOV pulse + audio low-pass, deterministic falloff; all disabled by accessibility reduced-motion except a tiny scale.
- **Melee/bayonet:** 3-beat set (thrust, recover, parry/block), lunge root motion ~0.25-0.45 m, hit window from events, hit-stop 40-60 ms (visual time scale only), whiff recovery punish window.
- **Death:** authored directional death clips (front hit, back hit, headshot snap, explosion throw) blended to active ragdoll (`PhysicalBoneSimulator3D`/`PhysicalBone3D`) for characters within ~25 m, 1.5 s settle then freeze; far deaths use baked final pose/corpse pool. Same character mesh/tint/LOD - no separate OBJ corpse.
- **Grenade, bandage, gas mask, reloads, traversals:** covered in the animation list below; each has authored events and gameplay timing parity.

---

## 3. Asset and Animation Production Pipeline

### 3.1 Tooling and licenses (current state + needs)

| Tool / source | Local status | License / terms | Cost | Verdict |
|---|---|---|---|---|
| Godot 4.8 | Installed: `C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe` | MIT | $0 | Runtime target; `AnimationTree` + `SkeletonModifier3D` verified |
| Blender 4.x | **Not installed** | GPL (tools only; not linked into game) | $0 | **Required offline** for rig edit, BVH import, retarget/bake, hand-keying, export; ~350 MB install, no runtime dep |
| ffmpeg | Not installed | LGPL/GPL build | $0 | Optional only for reference/contact-sheet videos; not needed in runtime pipeline |
| CMU Graphics Lab Motion Capture Database (ASF/AMC + cgspeed BVH conversion) | Not in repo | "Free for all uses"; may include in commercially sold products; **may not resell the data directly even in converted form**; copies/modifications/redistribution allowed; citation appreciated (`mocap.cs.cmu.edu`, NSF EIA-0196217) | $0 | **Primary mocap source** for generic locomotion/jumps/falls/crouch/crawl; no finger capture, noisy toes, needs cleanup/retarget; record trial IDs + acknowledgment |
| Quaternius Universal Animation Library (UAL1 / UAL2) | Not in repo | **CC0**; free Standard pack (43-45 clips) at no charge; full 120+/130+ clips and `.blend` source are paid tiers; includes 8-dir locomotion, crouch, crawl, death, jump, climb ledge, pistol aim/shoot/reload, hit, interact | $0 for Standard; paid one-time for full/source (check site; optional) | **Use Standard (CC0) + optionally buy full/source once**; good retarget base and Godot-tested exports, but not WW1-specific |
| Mixamo (Adobe) | Not in repo | Free with Adobe ID; royalty-free for personal/commercial projects incl. games; **no redistribution/resale of raw files or asset packs**; **no use to train/test AI**; interactive account download | $0 | Acceptable for shipped game content, **bad pipeline dependency** (not reproducible/automatable, account gate, raw file redistribution ban). Avoid relying on it; if used, record product/asset IDs and keep raw FBX out of repo |
| Rokoko / paid asset stores / mocap suits | Not used | Varies | Paid | Not needed; flag as optional one-time only |
| `tools/build_3d_assets.py`, `build_textures.py`, `build_audio_assets.py` | In repo | Project code | $0 | Extend for split weapon parts, sockets and hand meshes; keep deterministic offline generation |

**One-time cost flags (separate from $0 path):** paid Quaternius full/source tier; paid stock animation packs; commissioned animator/keying; optional motion-capture suit or video-mocap subscription. None are required to start; the spike recommends $0 for the proof slice.

### 3.2 Pipeline

1. **Rig upgrade (blocker):**
   - Replace `grab3d_humanoid_24` with a WW1-appropriate game skeleton (50-65 bones: fingers, toe/ball, forearm rolls, optional helper bones) and consistent naming usable with `SkeletonProfileHumanoid`; 1 unit = 1 m, applied transforms, feet at origin, forward convention documented and asserted by tests; export scale 1.0.
   - New body meshes/uniforms for WW1 (Allied/central greatcoats/tunics, webbing, Brodie/Stahlhelm/pickelhaube caps, boots, puttees) with LOD0/1/2 and 1-2 materials at 2K.
   - FP arms mesh skinned to the same rig (gloved hands with visible fingers) + hand pose library.
   - Blend-shape/face not needed for P0; helmet/gear variants via mesh swaps or material tints on the shared rig.
2. **Weapon rigs:** generator emits parent `Node3D` with child nodes `Body`, `Bolt`, `ChargingHandle`, `Magazine`/`Clip`, `Trigger`, `Sling`, sockets; manifest JSON per weapon (`class`, `parts`, `sockets`, clip lengths, authored action durations). One rifle family can share animations across models (Gewehr 98 / Springfield M1903 / SMLE No.1).
3. **Mocap sourcing and retargeting (Blender batch):**
   - Select clips from CMU/UAL by trial/name into a `docs`/source manifest with URL, license, trial ID, source fps, T-pose frame, loop flags.
   - Retarget in Blender via script: map source -> game skeleton rest pose; transfer world-space rotation deltas per bone; scale/transfer hips translation by height ratio; bake 30 fps; solve foot contacts (lock planted feet with IK before bake); trim/loop-close; produce in-place plus optional root-motion variant for traversals.
   - Hands/fingers: CMU has no fingers -> layer authored grip/finger poses. UAL/Mixamo source has fingers if used.
   - Cleanup: foot slide, hip sway exaggeration, weapon carry offsets (retargeted unarmed walk will hold no rifle; re-pose upper body with rifle hold/additive arm layer or key weapon carry).
4. **Custom keying (Blender + in-engine blockout):**
   - Block timing with simple FK poses in Blender or a Godot test scene, then polish arcs/overlap/weight. Author weapon part motion in the same action/clip names as arm action.
   - Every action clip gets a fixed duration tied to gameplay data, plus named event frames. Keep clips short and loop-safe; export one GLB or AnimationLibrary per character class with all clips (Godot will prune static tracks; set loop flags in `.import`/post-import or an editor script).
   - Recoil/sway/bob stay additive/procedural, not hand-keyed per shot.
5. **Tooling/validation in repo:**
   - `tools/build_animation_manifest.py` (or extend existing validators): validates clip presence, names, loop flags, event names against an allowlist, durations vs weapon data, track/bone counts, file sizes, license manifest, and LOD budgets. All deterministic, stdlib for the manifest check.
   - Godot headless test scene ("Rifle Feel Lab") loads each character/weapon rig, builds the AnimationTree, steps fixed 1/60 s frames, records telemetry and asserts events/state transitions/IK error/foot contact. Use committed telemetry fixtures where useful.
   - Optional: a `tools/build_3d_assets.py`-style deterministic placeholder skeleton/weapon test so CI stays independent of Blender assets.
6. **Fallback policy:** primitive/procedural fallback remains only for missing assets/headless safety; it is never the main presentation path and must be tested.

### 3.3 WW1-specific animation list (vertical slice priority)

Classes, not specific brand names, so the WW1 roster can share clips. **P0** = required for the vertical slice; **P1** = strongly desired once P0 is green; **P2** = later/ambient.

| Priority | Clip / set | Where used | Target length / notes |
|---|---|---|---|
| P0 | Locomotion core: `idle_low_ready`, `idle_shoulder`, `walk_fwd`, `jog_fwd`, `sprint_fwd`, `backpedal`, `strafe_l`, `strafe_r`, `start`, `stop`, `turn_l90`, `turn_r90`, `turn_l180`, `turn_r180` | All soldiers | Walk 1.4-1.7 m/s, jog 4.0-4.6, sprint 6.0-6.3; 30 fps; loop-clean; clip speed metadata + foot events |
| P0 | Crouch/trench locomotion: `crouch_idle`, `crouch_walk_fwd`, `crouch_sprint` (crouch-run), `prone_in/out`, `crawl_fwd`, `crouch_to_stand`, `stand_to_crouch` | Player + enemies | Lower silhouette, rifle tight; crouch speed 2.58 m/s |
| P0 | Jump/land: `jump_start`, `air_loop`, `land_soft`, `land_hard` | All | Land clip scaled by fall speed; foot events |
| P0 | Trench traversal: `vault_low` (sandbag/parapet), `trench_climb_out`, `trench_drop_in`, `ladder_up_loop`, `ladder_down_loop`, `ladder_enter/exit_top` | Player | Root-motion clips, 0.7-1.3 s except loops; gameplay capsule warp; heavy boot/hand contacts |
| P0 | Bolt-action rifle FP + TP: `rifle_idle_low`, `rifle_idle_shoulder`, `rifle_ads`, `rifle_fire`, `rifle_bolt_cycle`, `rifle_empty_click`, `rifle_sprint_carry`, `rifle_lower`, `rifle_raise` | Player FP + allies/enemies (crouch/aim variants) | Bolt cycle 0.55-0.75 s: unlock, pull back, push forward, lock down; support hand holds fore-end while right hand works bolt; casing eject at `bolt_back`; fire gated until `bolt_lock` |
| P0 | Stripper-clip reload: `rifle_reload_clip` (open bolt, clip guides, push 5 rounds or en-bloc, clip out, close bolt) | Bolt rifles (Gewehr 98 / M1903 class) | 2.4-3.0 s; events: `clip_out`, `clip_in`, `round_push` xN, `clip_eject`, `bolt_close`, `reload_ready`; weapon parts move (bolt/clip) |
| P0 | Enfield-style magazine reload: `rifle_reload_mag` (open bolt, mag out, mag in, close bolt) | SMLE / detachable-mag rifles | 2.0-2.6 s; mag part moves; can keep rounds in mag variant P1 |
| P0 | Machine-gun feed: `mg_idle`, `mg_ads/prone`, `mg_fire_loop`, `mg_reload_feed` (cover open, belt in, cover close, charge handle pull/release) | Gunner player/enemies | Feed 4.0-5.0 s; charging handle + cover parts; belt/box socket; events `cover_open`, `belt_in`, `cover_close`, `charge_back`, `charge_release` |
| P0 | Pistol: `pistol_idle`, `pistol_ads`, `pistol_fire`, `pistol_reload` (mag out/in, slide release) | Player/enemies | Reload 1.3-1.8 s; slide cycles with fire |
| P0 | Pump shotgun: `shotgun_idle`, `shotgun_ads`, `shotgun_fire`, `shotgun_pump` (cycle), `shotgun_reload_shell` (one shell) | Player | Pump/cycle 0.45-0.6 s after each shot; shell load ~0.55 s per round; shell-by-shell interruptible |
| P0 | Bayonet/melee: `bayonet_ready`, `bayonet_thrust`, `bayonet_recover`, `bayonet_parry` | Player/enemies | Thrust ~0.45 s, hit window 0.15-0.22 s, lunge 0.25-0.45 m |
| P0 | Grenade: `grenade_ready`, `grenade_throw_overhand`, `grenade_throw_underhand` | Player/enemies | 0.8-1.1 s; support hand leaves weapon, pin/throw events, gameplay spawn at `grenade_release`; return to previous weapon state |
| P0 | Damage/death: `hit_flinch_l/r/front` (additive), `stagger`, `death_front`, `death_back`, `death_headshot`, `death_explosion` | All | 0.25-0.35 s flinch; deaths 0.8-1.4 s into ragdoll |
| P0 | Trench fire / cover: `trench_peek_up`, `trench_fire`, `trench_duck`, `cover_lean_l/r_aim` | Player + enemies | Shoulder/aim over parapet, duck under fire, rifle stays above sandbag line |
| P0 | FP support: `bandage_apply` (weapon slung/low, hands work), `revive_kneel` | Player (Support) | 2.0-3.0 s, events `bandage_start/apply/end`; weapon visibly lowered/off-hands |
| P1 | Gas mask: `gas_mask_equip` (hands pull mask from pouch, strap, seal) + `mask_idle_gasp` | Player/allies | 1.8-2.5 s; HUD/mask overlay synced to `mask_seat` event; view/arms visible in FP |
| P1 | Weapon swap/draw/holster | Player | `draw` 0.5-0.7 s, `holster` 0.4-0.6 s |
| P1 | Enemy/ally variants: `aim_rifle` idle, `crouch_aim`, `reload_*`, `flinch_*`, `bayonet_charge`, `grenade_throw`, `officer_whistle/point`, `wounded_crawl`, `medic_kneel` | AI actors | Share base clips; upper-body variants + event hooks for AI fire |
| P1 | Extra reactions: `shell_shock_idle`, `suppressed_weapon_tremble` (additive), `artillery_brace`, `prone_roll` | Player/enemies | 1-3 s, additive/subtle |
| P2 | Ambient life: `sentry_idle_a/b` (rifle, smoking, hands on parapet, bayonet check), `sit_idle`, `eat`, `write_letter`, `wire_cut`, `dig_loop`, `flag_wave` | Ambient actors/corpses | Replaces frozen sentries and 20 Hz pose stepping |
| P2 | Extra deaths, bayonet parry, terrain-specific slides, ladder side-step, vehicle/passenger | Later | |

For the **first vertical slice** cut to: P0 locomotion + crouch/crawl + one bolt rifle (fire, bolt, stripper reload) + one MG feed + pistol + bayonet + grenade + trench traversal set + flinch/stagger/death set + basic bandage. That is roughly **45-60 clips**, many of which can be retargeted/shortened from CC0 libraries.

---

## 4. Effort, Cost, Performance Budgets, Prerequisites

### 4.1 Effort and time (estimates, one experienced gameplay engineer + one 3D/animation generalist)

| Workstream | Scope | Effort |
|---|---|---|
| Rig + art prep (blocker) | New 50-65 bone rig, WW1 bodies + LOD0/1/2, FP arms mesh, weights, hand pose library, split weapon rigs + sockets (per weapon class) | 6-12 artist-days (depending on asset reuse/new sculpts) |
| Runtime architecture | `CharacterAnimator`, event relay, AnimationTree resources, IK modifier stack, `ViewmodelController`, `CameraFeel`, animation LOD manager, mission actor integration, removal of legacy sampler/IK/corpse paths | 10-16 engineer-days |
| Animation content P0 | Retarget/cleanup CC0 locomotion (3-5 d); hand-key FP + WW1 weapon actions/reloads/traversals/melee/death (15-25 d); enemy variants (3-5 d) | 20-35 animator-days |
| Telemetry/tests + tuning | Feel lab, structural tests, telemetry fixtures, manual playtest loops, audio event sync | 4-7 days |
| **Rifle Feel Lab proof slice** | One rig + one bolt rifle + one enemy + trench vault + camera/weapon feel + tests | **8-12 person-days** |
| **Full P0 WW1 vertical slice** | Above + MG/pistol/shotgun/grenade/bayonet/bandage/traversals + LODs + mission integration | **35-55 person-days (~7-11 person-weeks)** |

Ordering recommendation: (1) rig + weapon split + one rifle animation set in an isolated Godot scene; (2) prove feel targets + events + IK/AnimationTree in the Lab; (3) only then migrate `mission.gd` actors/viewmodel; (4) produce remaining weapon classes.

### 4.2 Cost / licensing

- **Mandatory:** $0. Godot (MIT), Blender (free/GPL), CMU Mocap (free with no-resale condition), Quaternius Standard (CC0), project tools.
- **Optional one-time:** Quaternius UAL full/source tier (paid, price on Quaternius site), stock animation packs, or commissioning keyed animations. No subscriptions, cloud services, telemetry, new runtime dependencies or telemetry calls.
- Flag Mixamo's restrictions (no raw redistribution, no AI training, Adobe ID gate) and keep CMU licensing acknowledgment in `docs`/credits if CMU data is shipped.

### 4.3 Performance budgets

| Item | Current | Target budget |
|---|---|---|
| Character triangles | 300k | LOD0 **<= 35-40k** (hard cap 50k), LOD1 10-15k (15-30 m), LOD2 3-5k (40-70 m), impostor/cull >80-110 m |
| Character materials/textures | 1 material, 1-3 x 4K JPEG | 1-2 materials, 2K max; FP arms optional separate 2K atlas |
| Visible mission actors | 25-26 enemies + 24 ambient at 300k tris -> 7.2M+ tris worst case | LOD-capped; proactively animate full tree for **<= 8-12 characters within ~30 m**, simplified/15 Hz or clip-LOD to ~70 m, frozen/idle beyond |
| Bones | 24 | **50-65** (30 finger bones + body); <= 4 weights/vertex |
| Clips/tracks | 2 clips, 72 channels -> 39 imported tracks | 60-100 tracks/clip max; rotation-dominant; prune scale; 30 fps; total animation pack <= 10-15 MB for slice |
| Animation CPU | manual GDScript sampling lower bound ~650 µs/frame for 24 actors (1 clip) + allocations; scales linearly with bones/fingers | `AnimationTree` C++ mixing; measured prototype ~31 µs/frame for 24 blend-space actors; budget **<= 0.5-1.0 ms/frame total** incl. IK for 10-15 active actors |
| IK/modifier budget | custom GDScript IK per actor/frame | `TwoBoneIK3D` arms x2 within 30 m; legs x2 with **<= 2 foot raycasts at 20 Hz** only within 25 m; 3-5 modifiers per active skeleton; no per-frame node/material/mesh creation |
| FP viewmodel | arms extraction (20k+ tris cached) + gun 3.9-8.9k tris, no shadow | FP arms 8-15k tris + weapon <= 9k tris, shadows off, <= 25k tris total, 2 collision rays max |
| Effects/event load | timer FX | events bounded: <= 2 footstep events/step, 1 casing/shot, no allocations in event callbacks; pooled audio/FX |
| Frame target | 60 fps @ 1080p (pending manual QA) | Keep 16.6 ms frame; animation+IK <= 1 ms CPU; avoid per-frame GDScript per-bone loops |

### 4.4 What must exist before animation work starts

1. **Game skeleton & rig convention signed off** (bone list/names, 1 unit = 1 m, transforms applied, scale 1.0, rest pose, forward axis, root at feet; finger bones present). *Current 24-bone GLBs are a hard blocker for fingers, twist and readable FP hands.*
2. **Character LOD0/1/2 meshes + FP arms mesh skinned to that rig**, with WW1-appropriate silhouettes/uniforms and a glove/hand budget.
3. **Weapon rigs with moving parts and sockets** generated from `build_3d_assets.py` (or authored), plus a per-weapon manifest JSON: weapon class, part nodes, socket names/transforms, magazine size, reload type, nominal action durations, event list, LODs.
4. **Gameplay timing contract:** final movement speeds/stances, ADS FOV/pose table, per-weapon fire cadence, bolt-cycle rule, reload durations and interrupt/partial rules, traversal capsules, melee/grenade timings. Animation clips are authored to these durations (or clip time-scale = gameplay duration / nominal) so events and rules never disagree.
5. **Clip naming/event/manifest standard** + provenance/license manifest for every external source (CMU trial IDs, UAL pack version, authors, hashes).
6. **Camera/viewmodel separation plan:** commit to the `CameraPivot -> RecoilPivot -> FeelPivot -> Camera` stack and `ViewmodelRoot` spring node so authored and procedural layers have a defined home (no more pose code inside `_update_feedback_fx`).
7. **Test harness stub ("Rifle Feel Lab")** that can load a rig/weapon/AnimationTree headlessly and step fixed frames; this is where all feel numbers become executable assertions before mission integration.

---

## 5. Measurable Feel Targets, Test Plan, Prototype Evidence, Risks

### 5.1 Feel targets (initial budgets, tune only with telemetry + manual QA)

| Metric | Target | Notes / verification |
|---|---|---|
| ADS raise / lower | 0.20-0.26 s raise (0.22 nominal), 0.16-0.22 s lower; settle <= 0.28 s | Sight alignment x error at full ADS <= 0.001 m (existing test) |
| Sprint enter / exit | Enter <= 0.15 s; FOV +3-5 deg over ~0.25 s; sprint-out-to-fireable <= 0.18-0.20 s and equals visible raise + fire-ready event | No hidden queued shot longer than visible raise; input buffered |
| Bolt-action cycle | 0.55-0.75 s total; phases ~0.10-0.14 unlock, 0.14-0.20 pull back, 0.14-0.18 push forward, 0.09-0.12 lock; next shot at `bolt_lock` | Casing event at `bolt_back` within +/-1 frame; bolt-part travel <= 8-12 cm and visible in hip/ADS |
| Reloads | Bolt stripper clip 2.4-3.0 s; detachable rifle mag 2.0-2.6 s; MG feed 4.0-5.0 s; pistol 1.3-1.8 s; shotgun 0.45-0.65 s per shell | Clip duration must equal gameplay `reload_time` (or time-scaled); event order and timestamps in manifest; no ready-before-animation |
| Footsteps | Foot plant events within +/-33 ms of contact; step cadence tracks ground speed (cycle length = 2 steps) | Foot slide <= 3-5 cm per planted contact at controlled speeds; contact height error vs terrain <= 2 cm; silent airborne; stride phase driven by distance |
| Locomotion transitions | Walk/jog/sprint crossfade 0.12-0.20 s; start/stop <= 0.25 s; no opposite-foot pops (max per-frame limb delta during blend below authored single-frame max + 20%) | Headless state-machine step test + frame-delta telemetry |
| Root/aim separation | Aim vector unaffected by feel springs/FOV/bob/foot IK; recoil additive only via `CombatBallistics` | Deterministic projectile direction test: identical seed => identical aim with/without feel layer |
| Camera view motion | Hip: vertical <= 3.5-4 cm, lateral <= 3 cm, roll <= 2 deg, pitch <= 1.2 deg; ADS <= 0.15x; landing dip 4-8 cm; recovery <= 0.25 s | Existing `view_motion_test.gd` bounds extended; reduced-motion scale 0.35x or lower |
| Weapon sway/bob | Hip look-sway lag <= 1.8 deg yaw / 1.2 deg pitch with 0.12-0.20 s settle; ADS <= 0.15x; negative/lagging response to look direction | Deterministic spring step response; amplitude/bounds tests |
| Recoil feel | Visual kick reaches peak in <= 60-80 ms; recovers 0.25-0.40 s; camera pitch/yaw from rules unchanged; weapon Z travel 15-35 mm | Time-series telemetry matches `CombatBallistics` kick; no permanent drift |
| Crouch/stand | Eye/capsule transition 0.16-0.20 s, feet planted, no camera snap | Existing movement tests + keyframe dip check |
| Input buffering | Jump buffer 0.10 s, coyote 0.10 s (existing); fire buffer <= 0.15 s across sprint-out/bolt-ready; reload cancel rules explicit | Deterministic input-sequence tests |
| Flinch/suppression/shell-shock | Flinch 0.15-0.30 s; suppression tremor <= 0.3 deg; shell-shock 2-4 s decay | Pure rules test + reduced-motion switch |
| Death/ragdoll | Clip->ragdoll blend <= 0.15 s; settle <= 2.5 s; corpse cap enforced; deterministic seed | Headless physical/hybrid test with fixed step; far corpse pose parity |
| Performance | Full AnimationTree + IK + events: <= 1.0 ms CPU/frame for 10-15 characters; <= 25k tris FP assembly; LOD switch parity | Benchmark scene + `mission_performance_test` style budget assertions |
| Event sync | Every audio/FX event tied to an animation method track or pure rules timeline; 0 timer-only action completions | Structural test scans clips for required event names; gameplay timing unit tests |

### 5.2 Automated test plan

1. **Pure rules tests (extend existing GDScript/Python suites, deterministic, no Godot needed for Python):**
   - Keep and extend `view_motion_test.gd`: add sprint FOV, landing, flinch/tremor bounds, reduced-motion; keep current boundedness and determinism tests green.
   - New `weapon_action_timeline_test.gd`: per-weapon timelines (fire, bolt, reload, melee, grenade) return exact durations/events; durations match `weapons.json`; event order; interrupt/cancel rules; partial shell loading; host-authoritative completion (no animation-driven damage timing).
   - New `animation_manifest_test.gd`: clip names, loop mode, event allowlist, duration parity, bone/track counts, LOD budgets, provenance files.
   - Extend `view_motion`/movement tests for footstep cadence and sprint-to-fire/buffer transitions.
2. **Headless Godot integration ("Rifle Feel Lab"):**
   - Load each character + weapon rig; build the production `AnimationTree`; assert all clips/states resolve.
   - Step fixed 1/60 s for scripted input sequences and record telemetry JSON fixtures: state timeline, clip names/times, event timestamps, foot-plant world positions and terrain heights, foot slide per contact, camera position/FOV/roll, weapon pose, max per-frame bone rotation delta during transitions, IK wrist-to-grip error, modifier counts, node/material identity (no per-frame rebuilds).
   - Assert targets above as tolerances (e.g. foot slide <= 0.05 m, event cadence error <= 1/60 s, ADS settle, no state stuck, events fire exactly once).
   - Structural checks: all active clips have valid track paths; weapon part nodes (`Bolt`, `Magazine`, `EjectionSocket`, etc.) exist and are addressed by clips; `TwoBoneIK3D` modifier wiring valid; LOD switches swap mesh/AnimationPlayer policy without state reset.
3. **Deterministic simulation / telemetry fixture tests:**
   - Commit a small set of gold telemetry fixtures (e.g. 10 s run->crouch->ADS->fire->bolt->reload->sprint sequence) with input script; compare against tolerance (seeded, exact time-step) so future regressions in timing/pos/elevation are caught without a GPU.
4. **Manual QA protocol (required before claiming feel):**
   - Reference hardware at 1080p/60 fps; playtest script: 10-minute trench/POI assault with bolt rifle, switch to MG/pistol, vault/climb, melee, grenade, bandage; record 60 fps capture; checklist per target (Pass/Fail + note): weapon weight, bolt readability, reload readability at hip, hand contact with weapon, no clipping through cover, foot slide at 4.6 m/s run and sprint, transition snappiness, ADS sight picture, camera comfort, audio sync at foot/bolt/clip, enemy aim/fire readability, death believability. Compare against current build in blind A/B if possible.

### 5.3 Prototype evidence (this spike, headless Godot 4.8, temp files outside repo)

A temporary Godot project at `C:\Users\Andrew\AppData\Local\Temp\opencode\anim_probe` (not committed) imported a copy of `mechanic.glb` and exercised `AnimationTree`, `TwoBoneIK3D`, and CPU cost. Environment: `Godot v4.8.stable.official.6b1d9928d`, `--headless`, Windows.

**Observed results:**

- **GLB import:** cold import ~14 s; skeleton 24 bones; animations `["run","walk"]`; run length 0.625 s, walk length 1.0 s, **39 tracks each**; `loop_mode = 0`; `AnimationPlayer.root_motion_track` empty; mesh 1 surface, **300,000 tris / 185,531 verts**, height 1.8 m, armature node scale 0.01.
- **AnimationTree works and drives the skeleton:** a `BlendSpace1D` (`walk` at 0.0, `run` at 1.0) driven over frames produced ~8.6 deg RightUpLeg rotation difference between blend endpoints and moved global bone positions, confirming real blending output.
- **CPU comparison (24 actors, headless, manual `advance(1/60)` per frame in-process; no rendering; absolute numbers indicative):**
  - Manual GDScript single-clip sampling (`rotation_track_interpolate`/`position_track_interpolate` + `set_bone_pose_*` for 24 bones): **~648 µs/frame** (this is a lower bound vs. current `CharacterActor`, which samples up to 3 clips and allocates arrays every frame).
  - 24 `AnimationPlayer.advance` calls: **~1,080 µs/frame**.
  - 24 `AnimationTree` blend-space `advance` calls: **~31 µs/frame** (~20x cheaper than manual sampling; scale to 60-bone rigs should still be far below GDScript loops).
- **TwoBoneIK3D works:** configured 2 settings, target marker for `RightArm -> RightForeArm -> RightHand` (model space in metres; skeleton global scale 0.01). With `set_use_virtual_end(0, false)` and a pole target, forearm origin moved from `(-0.338, 1.180, -0.044)` to `(-0.289, 1.169, 0.038)` and wrist from `(-0.489, 0.982, 0.026)` to `(-0.371, 0.934, 0.110)` toward target `(-0.389, 0.882, 0.126)` (residual because the test target exceeded arm reach). Without `set_setting_count(2)` all setters errored; without `use_virtual_end=false` the wrist target did not track the wrist origin. Post-modifier bone pose was only observable inside `modification_processed` in this headless harness.
- **Class availability verified via `ClassDB`:** full list in section 2.1 (all required AnimationTree node types, IK modifiers, aim/copy-transform/spring modifiers exist in 4.8).
- **Prototype limitations:** no rendered screenshots/video (headless), no retarget test (Blender absent locally), no GPU profiling, no new clips authored; CPU numbers come from manual `advance` loops and should be re-measured in the real scene.

### 5.4 Risks and gaps

1. **Biggest risk: rig/art prerequisite is larger than the runtime work.** Upgrading from 24 bones/no fingers/300k tris to a 60-bone rig with LODs, FP arms and weapon parts touches every character asset. If scoped as "animation only", the result will still be capped by the existing rig. *Mitigation:* make rig + one weapon + one character the first funded step; reuse existing guns only after splitting parts.
2. **Animator/time capacity.** WW1-specific weapon manipulations (bolt, stripper clip, Enfield mag, belt feed, gas mask, trench climbs) do not exist in free mocap libraries and require skilled keying. *Mitigation:* cut scope to one rifle family first; use CMU/UAL for locomotion; share clips across weapon classes; keep procedural additive layer for sway/recoil only.
3. **Licensing/provenance mistakes.** Mixamo raw files cannot be redistributed in the repo; CMU data cannot be resold as data (fine inside the game); Quaternius full library tiers are paid, Standard is CC0. *Mitigation:* committed provenance manifests + license validator gate; prefer CMU + Quaternius Standard + original keying; document acknowledgment.
4. **Reproducible pipeline vs. GUI-only work.** Blender is not installed; offline retarget/keying can become manual one-offs. *Mitigation:* pin Blender version, script import/retarget/bake/export, commit scripts and source clip IDs, validate exported GLBs/manifests in CI (asset bytes committed; raw third-party source files only if license permits).
5. **Multiplayer/authoritative timing.** Animation must never decide damage/reload timing; clip events are cosmetic. Reload durations, bolt gating, grenade release and melee windows must be pure rules shared by host/clients and tests. Clients may lag/abort animations (reload cancel, death) and need deterministic fallback. *Mitigation:* timeline rules object is the single source of truth; clips time-scaled to it; snapshot includes action/start time or state.
6. **Performance regression.** 60-bone rigs, finger animation, IK modifiers, ragdolls and full AnimationTrees at 25-50 actors can overwhelm CPU/GPU, especially while existing 300k-tri models remain. *Mitigation:* enforce LOD/tris/clip track budgets, animation LOD manager (<=8-12 full-rate actors within 30 m), IK raycast caps, no GDScript per-bone loops, profile the Feel Lab before mission integration.
7. **Godot 4.8 API/import edge cases** (observed): modifier output not visible via `get_bone_global_pose` outside callbacks; `TwoBoneIK3D` zero default settings; GLB `loop_mode=0`; empty root motion track; armature 0.01 scale on existing assets; unnamed blend-space points warnings. *Mitigation:* author assets/resources in editor, bake scale 1.0, encode loop/root-motion/event setup in import pipeline and structural tests.
8. **Audio dependency.** Current audio is synthetic placeholder WAVs with a single reload sound and generic `bolt_cycle`; even perfect animation will feel flat without per-event foley (bolt unlock/back/forward/lock, clip in/out, belt, cloth/gear, boot on mud/wood/water/stone). Coordinate with the audio spike; add terrain/footwear surface variants driven by the same footstep events.
9. **Camera/feel is subjective and easy to over-tune numerically.** Bounded numbers alone produced the current "subtle but floaty" feel. *Mitigation:* telemetry in Feel Lab + mandatory hands-on mouse QA with the explicit checklist; avoid shipping without it; expose reduced-motion and FOV options.
10. **Scope creep in `mission.gd`.** Integrating a state machine, per-weapon timing, FP controller, LODs and ragdolls into a 17k-line monolith invites fragile patches. *Mitigation:* extract new controllers/components and keep `mission.gd` as orchestrator; add fallbacks/tests before deleting legacy paths.
11. **Ragdoll/physics cost and determinism.** Physical bones on many actors are expensive and nondeterministic across peers; use active ragdoll only near the player and bake/capture final poses for far deaths; never let ragdoll affect gameplay hits/authority.
12. **Scoped rifle / special cases** still need a rendering solution (scope render or mask) rather than hiding the viewmodel; not on the P0 WW1 bolt-rifle critical path unless the scoped rifle class carries over.

### 5.5 Recommended immediate next steps (after this spike)

1. Approve the rig upgrade + split weapon-rig generator as a prerequisite epic; define bone list, FP arm mesh budget and weapon socket manifest.
2. Install Blender locally (pinned version) and build a batch CMU/UAL retarget test onto the new skeleton; verify foot-plant cleanup and finger pose layering.
3. Build the isolated **Rifle Feel Lab** Godot scene: one rig, one bolt rifle, one trench wall, one enemy; implement `CharacterAnimator` + `ViewmodelController` + `CameraFeel` + events; hit the targets in section 5.1 with telemetry tests.
4. Only after the Lab meets targets: migrate `mission.gd` actors/viewmodel, replace corpse/ambient/downed paths, then key the remaining P0 weapon/traversal sets.
5. Add `docs/design/CHARACTER_ANIMATION.md` (skeleton/weapon socket/event/clip manifest spec) and update `CURRENT_STATE.md`/`CHANGE_MAP.md` when implementation starts.

---

## Appendix A - Key files inspected

- `game/src/ui/mission.gd` (weapon view build/update, feedback FX/recoil/ADS/sway/bob/reload, camera motion, player/remote/enemy pose, corpse spawn, audio hooks)
- `game/src/ui/viewmodel_rig.gd`, `game/src/ui/character_actor.gd`, `game/src/ui/character_asset_library.gd`
- `game/src/rules/view_motion_rules.gd`, `game/src/rules/movement_rules.gd`, `game/src/rules/enemy_ai_rules.gd`, `game/src/rules/audio_rules.gd`, `game/src/rules/combat_ballistics.gd`
- `game/src/ui/battlefield_runtime.gd` (ambient actor pose interval/distance)
- `game/assets/characters/*/*.glb` + `LICENSE.txt`/`manifest.json`
- `game/data/weapons.json`, `game/data/enemies.json`
- `tests/unit/view_motion_test.gd`, `tests/unit/viewmodel_quality_test.gd`, `tests/unit/movement_controller_test.gd`, `tests/unit/mission_graphics_test.gd`
- `docs/design/CORE_COMBAT.md`, `docs/design/CHARACTER_ASSETS.md`, `docs/design/GRAPHICS_TARGET.md`, `docs/design/UNIFIED_ART_STYLE.md`, `docs/context/CURRENT_STATE.md`, `docs/V1_BACKLOG.md`, `docs/V1_AUDIT.md`
- External: Godot 4.8 `ClassDB`/`Animation`/`TwoBoneIK3D`/`AnimationTree` probes in temp project; CMU Mocap license FAQ; Quaternius UAL pages; Adobe Mixamo license FAQ/Additional Terms.

## Appendix B - Temp prototype artifacts (not committed)

`C:\Users\Andrew\AppData\Local\Temp\opencode\anim_probe\` - temp Godot project (`project.godot`, copied `mechanic.glb`, probe/bench scripts). Repo working tree contains only this document; no runtime assets, `.godot` caches, or generated files were added to the repository.
