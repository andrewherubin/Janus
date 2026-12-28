# WW1 Animation Library & Retarget Pipeline (Look-Dev Foundation)

**Status:** CC0 retargeted animation library + reproducible retarget pipeline +
isolated Godot 4.8 probe are implemented and passing local checks
(2026-12-27). This is a Gate 1 look-dev **foundation only**; it is **not** a
Gate 1/2/3 sign-off and is **not integrated into the WW2 runtime**. The WW1
rigs still have no authored two-handed WW1 weapon sets, events, IK modifiers,
AnimationTree resources or gameplay animator.
**Branch:** `ww1/animation-library` (from `lookdev/integrated-bay` `d877017`)
**Scope:** `game/assets/ww1/animations/`, `tools/ww1_anim/`,
`lookdev/anim_probe/`, `tests/unit/ww1_animation_library_test.gd`,
`game/tests/unit/tools/test_ww1_anim_library.py`, this document and context
doc status entries. No character GLBs, weapons, WW2 code, UI or gameplay were
modified.

## Outcome

- **Source:** free **Standard** tiers of Quaternius *Universal Animation
  Library* (UAL1) and *Universal Animation Library 2* (UAL2), both **CC0-1.0**
  and downloaded without login/payment from the author's itch.io pages to the
  local cache; raw archives/GLBs are **not committed**. No paid Pro/Source
  tiers were purchased.
- **Committed library:** `game/assets/ww1/animations/ww1_animation_library.res`
  - Godot 4.8 retained binary `AnimationLibrary`, **1,392,083 bytes
  (1.33 MiB)**, **25 clips**, **51,570 keys**, max **54 tracks/clip**
  (53 `rotation_3d` + 1 `position_3d` on `pelvis`; limit 100), 30 fps,
  1.33 MiB of the 15 MB animation-pack budget. No character GLB was edited.
- **Shared across British/German rigs:** every track targets
  `Armature/Skeleton3D:<bone>` using the 53 MPFB `game_engine` bone names
  (30 finger bones). All 25 clips resolve and play on British LOD0/LOD1 and
  German LOD0/LOD1 with no missing bones, no scale tracks, no non-finite
  poses, no exploded bounds and clean loop seams.
- **Inventory honest summary:** idle/breathing, walk, jog, sprint,
  carry-walk, crouch idle/walk, jump start/air/land, one-metre ledge climb
  (vault/climb base), pistol idle/aim (up/neutral/down)/shoot/reload, chest
  and head hit flinches, knockback, death collapse, melee hook/recover,
  overhand throw and interact. **No two-handed rifle aim/hold, rifle fire,
  bolt cycle, stripper/magazine reload, strafe/backpedal, prone/crawl,
  trench-specific traversal/ladder, MG feed, shotgun pump, bayonet set,
  grenade underhand, bandage/gas-mask or directional deaths exist in free
  UAL Standard** — those remain hand-key/procedural work for later (see
  [Missing clips](#missing-clips--honest-gaps)).

## Sources and Licenses

| Pack | Author | License | Download page | Archive | Bytes | SHA-256 | Clips |
|---|---|---|---|---|---:|---|---:|
| UAL1 - Universal Animation Library (Standard, free tier) | Quaternius | CC0-1.0 | https://quaternius.itch.io/universal-animation-library (pack page https://quaternius.com/packs/universalanimationlibrary.html) | `Universal Animation Library[Standard].zip` | 15,904,933 | `cc73fc4e495b82958207316596317a3f40b9fa38065bde1027937452da537724` | 43 |
| UAL2 - Universal Animation Library 2 (Standard, free tier) | Quaternius | CC0-1.0 | https://quaternius.itch.io/universal-animation-library-2 (pack page https://quaternius.com/packs/universalanimationlibrary2.html) | `Universal Animation Library 2[Standard].zip` | 18,735,003 | `4008ea208a604773a2b2177d965f0f5d3195498b5bf838c3f5785d68e95f2a68` | 43 |

- Both archives include `License.txt` (CC0 1.0 Universal, Public Domain
  Dedication, "Models by @Quaternius") and `README.txt` describing the
  `*_Standard_RM.glb` root-motion and `*_Standard.glb` non-root-motion files.
  The Unreal-Godot non-RM GLBs (`UAL1_Standard.glb` sha256
  `69591853d817488edaa8fd9bf8fc1d821eaeaf789f8627b3cd23b41c4ed67997`,
  `UAL2_Standard.glb` sha256
  `8cee20ab1bc55130092447e810e26df22dd2803eccc54f52137a7d54d7ab88a8`,
  65 joints / 43 clips each) are the retarget inputs.
- Raw downloads and extracted source files remain in the external cache
  (`C:/Users/Andrew/.cache/janus-tools/cc0/animations`) and are **not
  committed**. `tools/ww1_anim/fetch_cc0_sources.py` reproduces the download
  and verifies the pinned SHA-256 hashes.
- Provenance/license files committed next to the library:
  `PROVENANCE.md`, `manifest.json` (per-clip source/license/hash/URL metadata,
  source clip inventory for all 86 free clips, missing-clip list, evaluated
  sources, file hashes) and `LICENSE.txt`.

### Evaluated / rejected / not purchased

- **Quaternius Pro ($9.99) / Source ($14.99) tiers:** paid one-time options
  with the full 120+/130+ clip sets (8-direction strafes, etc.); **not
  purchased** (Gate 0 spend policy requires explicit approval). Flagged as the
  cheapest optional route to strafe/backpedal and more combat clips.
- **CMU Graphics Lab Motion Capture Database** (free for all uses, may not be
  resold as data; citation appreciated): evaluated only, not used. The CMU
  site (`mocap.cs.cmu.edu`) timed out during this run, and the terms are not
  CC0/PD under `docs/design/ww1_standards.json` `licensing.default_allowed`;
  adopting it later would need explicit review and acknowledgement. No CMU
  clips or data are committed.
- **Mixamo (Adobe):** rejected (Adobe account/login gate, non-CC0/PD, raw
  redistribution restricted, not reproducible).
- **Kenney / OpenGameArt CC0 packs:** not needed; Kenney has no comparable
  humanoid skeletal library and OpenGameArt packs are fragmented/unverified.

## Committed Assets

| File | Role | Bytes | SHA-256 |
|---|---|---:|---|
| `game/assets/ww1/animations/ww1_animation_library.res` | Godot 4.8 `AnimationLibrary` (25 `Animation` resources) | 1,392,083 | `fc3ddeed61788edb87274e649637126ab517a654e32477ebe8238745bdf070e7` |
| `game/assets/ww1/animations/manifest.json` | Provenance, clip inventory/metadata, missing clips, file hashes | 44,378 | see `files` in manifest (not self-hashed) |
| `game/assets/ww1/animations/PROVENANCE.md` | Human-readable provenance mapping | 9,221 | `9e65fb71f023446fab5ee6abdd0da733fc637d5c6bbb498b5dfb429ab1f96ac3` |
| `game/assets/ww1/animations/LICENSE.txt` | CC0-1.0 output notice and source archive hashes | 1,987 | `7ebd5be957163b93cea943c5dfa84c4cea15319ac2838828f47e2b42370f02e7` |

### Clip mapping (25 committed clips; all CC0-1.0)

| Committed clip | Pack | Source clip | Duration | Loop | Priority | Notes |
|---|---|---|---:|---|---|---|
| `idle_unarmed` | UAL1 | `Idle_Loop` | 2.500 s | yes | P0 | Relaxed standing idle with breathing/sway |
| `walk_fwd` | UAL1 | `Walk_Loop` | 1.333 s | yes | P0 | In-place forward walk |
| `jog_fwd` | UAL1 | `Jog_Fwd_Loop` | 0.933 s | yes | P0 | In-place forward jog |
| `sprint_fwd` | UAL1 | `Sprint_Loop` | 0.667 s | yes | P0 | In-place forward sprint |
| `walk_carry_fwd` | UAL2 | `Walk_Carry_Loop` | 2.000 s | yes | P1 | Forward walk with both hands carrying in front |
| `crouch_idle` | UAL1 | `Crouch_Idle_Loop` | 2.933 s | yes | P0 | Deep crouch idle (hands low, not rifle-ready) |
| `crouch_walk_fwd` | UAL1 | `Crouch_Fwd_Loop` | 2.000 s | yes | P0 | In-place crouched forward walk |
| `jump_start` | UAL1 | `Jump_Start` | 1.333 s | no | P0 | Take-off anticipation/launch |
| `jump_air` | UAL1 | `Jump_Loop` | 2.500 s | yes | P0 | Airborne loop |
| `jump_land` | UAL1 | `Jump_Land` | 1.267 s | no | P0 | Landing/recovery |
| `climb_up_1m` | UAL2 | `ClimbUp_1m` | 0.667 s | no | P0 | 1 m ledge climb (vault/climb base; returns to start pose, no root-motion track) |
| `idle_pistol` | UAL1 | `Pistol_Idle_Loop` | 1.667 s | yes | P0 | One-handed pistol ready idle |
| `aim_pistol` | UAL1 | `Pistol_Aim_Neutral` | 0.167 s | no | P0 | Static one-handed pistol aim pose (neutral) |
| `aim_pistol_up` | UAL1 | `Pistol_Aim_Up` | 0.167 s | no | P1 | Angle-up aim variant |
| `aim_pistol_down` | UAL1 | `Pistol_Aim_Down` | 0.167 s | no | P1 | Angle-down aim variant |
| `shoot_pistol` | UAL1 | `Pistol_Shoot` | 0.633 s | no | P0 | Pistol fire/recoil/recovery |
| `reload_pistol` | UAL1 | `Pistol_Reload` | 1.667 s | no | P0 | Pistol reload (one-handed/support hand motion) |
| `hit_chest` | UAL1 | `Hit_Chest` | 0.333 s | no | P0 | Chest flinch |
| `hit_head` | UAL1 | `Hit_Head` | 0.433 s | no | P0 | Head flinch |
| `hit_knockback` | UAL2 | `Hit_Knockback` | 0.833 s | no | P1 | Strong knockback/stagger (can leave feet) |
| `death_front` | UAL1 | `Death01` | 2.400 s | no | P0 | Collapse to ground (single generic death; not directional) |
| `melee_hook` | UAL2 | `Melee_Hook` | 0.467 s | no | P1 | Fast melee strike (bayonet/ club base) |
| `melee_hook_recover` | UAL2 | `Melee_Hook_Rec` | 0.600 s | no | P1 | Melee recovery |
| `overhand_throw` | UAL2 | `OverhandThrow` | 1.333 s | no | P0 | Overhand throw (grenade base) |
| `interact` | UAL1 | `Interact` | 2.000 s | no | P1 | Reach/interact |

Every clip keys all 53 bone rotations + pelvis translation. Loop clips end
on the exact first key; one-shots do not loop. All clips are **in-place**
(`Root` stays at rest); grounded clips were vertically ground-aligned so the
lowest foot/ball joint matches the target rest contact height, while
jump/climb/death/knockback keep their source vertical motion.

## Retarget Pipeline

Scripts live under `tools/ww1_anim/`:

| File | Role |
|---|---|
| `fetch_cc0_sources.py` | Downloads pinned UAL1/UAL2 Standard CC0 archives from itch.io into the local cache, verifies SHA-256, extracts. |
| `retarget_ual.py` | Pure-stdlib glTF reader + retarget math + clip specs. Samples each chosen source clip at 30 fps, retargets rotations/pelvis translation to the 53-bone rig, writes a compact retarget JSON. |
| `build_animation_library.gd` | Godot 4.8 headless script that compiles the retarget JSON into `ww1_animation_library.res` (`AnimationLibrary` with `Animation` resources, linear rotation/position tracks, loop modes). |
| `build_manifest.py` | Generates `manifest.json` and `PROVENANCE.md` with source/clip/license/hash metadata, source inventory and honest gaps. |

### Method

1. **Skeleton match:** UAL's 65-joint rig uses the same MPFB-style bone names
   as our 53-bone `game_engine` rig except `root -> Root` and `Head -> head`;
   its extra finger/ball leaf bones are ignored. All 53 target bones including
   30 finger bones map 1:1.
2. **Rest-pose alignment:** source rest is T-pose, target rest is A-pose with
   different limb rolls. For each bone a shortest-arc rotation aligns the
   target rest bone axis (+Y) to the source rest axis, preserving target bone
   roll (avoids twisting thighs/feet/fingers). At each sample the source
   world-space rotation delta from rest is applied to that target reference,
   then converted to target local rotations through the hierarchy.
3. **Fingers:** UAL finger tracks (`01..03` on thumb/index/middle/ring/pinky
   per hand) are retargeted with the same rule. The library does **not** bake
   `grip_poses.json`; future AnimationTree filtering/additive layers should
   override fingers for rifle grips.
4. **Pelvis/root:** source pelvis displacement from rest is scaled by
   `0.955086` (target/source rest pelvis height `0.875975 / 0.9170...`) and
   offset from target rest pelvis world; `Root` stays at rest (in-place).
   Grounded clips get a constant vertical pelvis shift (computed per clip, see
   `retarget_ual.py --report`) so the lowest foot/ball joint matches target
   rest contact height; airborne/traversal/death/stunned clips are not clamped.
5. **Sampling & loops:** uniform 30 fps resample; quaternion hemisphere
   continuity per track; loop clips force the final key to the first key.
6. **Runtime usage:** add the library to an `AnimationPlayer` at the character
   scene root with `root_node = NodePath("..")`:
   ```gdscript
   var player := AnimationPlayer.new()
   character.add_child(player)
   player.root_node = NodePath("..")
   player.add_animation_library("", load("res://game/assets/ww1/animations/ww1_animation_library.res"))
   player.play("walk_fwd")
   ```
   Track paths are `Armature/Skeleton3D:<bone>`, matching both British and
   German GLB node trees without editing the character GLBs.

### Reproduce

```powershell
# 1. Fetch pinned free CC0 Standard archives into the local cache outside the repo
python tools/ww1_anim/fetch_cc0_sources.py --cache C:\Users\Andrew\.cache\janus-tools\cc0\animations

# 2. Retarget selected clips to the 53-bone rig (pure Python stdlib)
python tools/ww1_anim/retarget_ual.py `
  --char-glb game/assets/ww1/characters/british/british_rifleman_lod0.glb `
  --cache C:\Users\Andrew\.cache\janus-tools\cc0\animations `
  --out C:\Users\Andrew\AppData\Local\Temp\opencode\ww1_anim_work\retargeted_ual.json --report

# 3. Compile the Godot AnimationLibrary resource
& "C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe" --headless --path . `
  --script res://tools/ww1_anim/build_animation_library.gd -- `
  --src C:\Users\Andrew\AppData\Local\Temp\opencode\ww1_anim_work\retargeted_ual.json `
  --out res://game/assets/ww1/animations/ww1_animation_library.res

# 4. Regenerate manifest.json + PROVENANCE.md
python tools/ww1_anim/build_manifest.py `
  --src C:\Users\Andrew\AppData\Local\Temp\opencode\ww1_anim_work\retargeted_ual.json `
  --library game/assets/ww1/animations/ww1_animation_library.res `
  --out-dir game/assets/ww1/animations

# 5. Run the isolated Godot probe (validation + AnimationTree + CPU + 1920x1080/1600x900 shots + contact sheets)
python lookdev/anim_probe/run_probe.py `
  --godot "C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe" `
  --shots C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\anim_library\final_shots
```

Step 3 prints unrelated autoload parse errors if the repository has not been
imported yet, then still writes the library; run `godot --headless --path .
--import` first for quiet output. Probe scripts and renders live under
`lookdev/anim_probe/` / the external shot directory; no `.godot`, `.import` or
`.uid` files are committed.

## Godot 4.8 Validation & Probe

`lookdev/anim_probe/` creates a scratch Godot project outside the repo,
imports British/German LOD0/LOD1/LOD2 GLBs and the committed library, then:

- loads `ww1_animation_library.res` and checks all required P0 clips, clip
  metadata vs `manifest.json`, duration/step, loop modes, key ordering, unit
  quaternions, finite positions, loop seam equality, 53 rotation + 1 position
  track, no scale tracks, track paths `Armature/Skeleton3D:<known bone>`.
- resolves every track on each of four rigs (`british_lod0`, `british_lod1`,
  `german_lod0`, `german_lod1`): 53 bones / 30 finger bones, node path
  `Armature/Skeleton3D` matches `Skeleton3D`, all 25 clips animate >=5 bones
  (measured 52 bones animated per clip; `Root` stays at rest), bone pose
  bases stay orthonormal/determinant +1, no non-finite poses, bounds stay
  within the expected character box, loop clips return to the first pose
  (<=0.2 deg seam).
- builds an `AnimationTree` with an `AnimationNodeBlendSpace1D` root
  (`idle_unarmed @ 0.0`, `walk_fwd @ 1.6`, `jog_fwd @ 4.0`,
  `sprint_fwd @ 6.0`), drives `parameters/blend_position`, and verifies the
  pose changes (latest full run: 54.14 deg max delta on `thigh_l`; 54-64 deg
  across runs) — proving the committed library works with future AnimationTree
  locomotion graphs.
- measures manual CPU advance cost for **24 LOD2 actors**: latest full run
  AnimationPlayer direct **693 us/frame total (~28.9 us/actor/frame)**;
  AnimationTree BlendSpace1D **741 us/frame total (~30.9 us/actor/frame)**.
  Concurrent machine load pushed repeat measurements up to ~1,023 us/frame
  (player) and ~1,123 us/frame (tree), so 24 actors sit around/just below the
  1.0 ms `animation_cpu_ms_max` budget on this machine (24 is above the 12-15
  full-rate actor target; roughly 0.35-0.5 ms expected at 12 actors). These are
  rough wall-clock measurements on a busy dev machine, not GPU frame times.

### Probe results (latest full run)

- `IMPORT ok`; `PROBE_LIBRARY clips=25 max_tracks=54 keys=51570 bytes=1392083`;
  all four rig validations `ok=true`; 0 probe errors; 4 contact sheets at
  2560x1440; `probe_summary.json` / `probe_results.json` written.
- Screenshots (outside repo, 35 shots per resolution = 70 PNGs):
  - `C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\anim_library\final_shots\1920x1080\`
  - `C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\anim_library\final_shots\1600x900\`
  - `probe_results.json` / `probe_summary.json` in the same root.
  - Shots cover British LOD0: `idle_unarmed` 0%/50%, `walk_fwd` 25%/50%,
    `jog_fwd` 25%/50%, `sprint_fwd` 25%, `walk_carry_fwd` 50%,
    `crouch_idle` 50%, `crouch_walk_fwd` 50%, `jump_start` 55%,
    `jump_air` 50%, `jump_land` 35%, `climb_up_1m` 50%, `idle_pistol` 50%,
    `aim_pistol`, `shoot_pistol` 20%, `reload_pistol` 50%, `hit_chest` 35%,
    `hit_head` 35%, `hit_knockback` 35%, `death_front` 55%/100%,
    `melee_hook` 35%, `overhand_throw` 22%, `interact` 50%; German LOD0:
    idle/walk/jog/crouch idle/aim/death; British LOD1 walk/aim; German LOD1
    walk.
- Contact sheets (2560x1440, 3x3, outside repo) under
  `C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\anim_library\final_shots\sheets\`:
  - `sheet_british_locomotion.png` (idle/walk/jog/sprint/crouch rows)
  - `sheet_british_actions.png` (carry/jump/climb/pistol aim/shoot/reload)
  - `sheet_british_reactions_german.png` (hits, death, melee, throw, interact + German idle)
  - `sheet_german_lod1.png` (German LOD0 subset + British/German LOD1)

### Visual findings (inspected at 1920x1080 and on contact sheets)

- Proportions, limbs, boots, hands and fingers stay intact on both British and
  German rigs at LOD0/LOD1; no scale flips, twisted limbs, exploded meshes or
  NaN poses were observed. Walk/jog/sprint pairs read as grounded gait cycles;
  idle breathing is subtle; crouch idle/walk read as a deep hunched crouch.
- `climb_up_1m` reads as a crouched ledge climb/vault (starts and ends at the
  same in-place pose; no root-motion trajectory). `death_front` collapses onto
  the back; `hit_chest`/`hit_head` are short upper-body flinches;
  `hit_knockback` throws the body off its feet; `overhand_throw` wind-up is
  visible around 22% and bends far forward on follow-through.
- **All poses are weapon-less and event-less** (no rifle/pistol in hand, no
  rifle stock grip, no bolt/clip geometry motion, no method tracks). The
  pistol set is one-handed and shows an empty hand; it is only a generic
  one-hand aim/recoil/reload base, not a WW1 two-handed rifle or Luger/Webley
  reload. `crouch_idle`/`crouch_walk_fwd` are low sneaking crouches, not a
  rifle-ready trench crouch. These are honest content gaps, not rig bugs.

## Tests

- `tests/unit/ww1_animation_library_test.gd` (headless GDScript suite): loads
  the committed `AnimationLibrary` and `manifest.json`, checks required P0
  clips, clip count/loop/duration/step/track metadata, 53 rotation + 1 pelvis
  position tracks per clip on `Armature/Skeleton3D:<bone>`, no scale tracks,
  finite/unit keys, sorted in-range key times, loop seam equality, non-static
  clips (and hold-pose clips differ from idle), manifest file hashes/sizes,
  15 MB pack and 100-track budgets, CC0 source-only metadata and honest gaps.
- `game/tests/unit/tools/test_ww1_anim_library.py`: validates committed file
  hashes/sizes, CC0 license/provenance, pinned archive hashes, 86 source-clip
  inventory, 25-clip mapping, missing-clip/evaluated-source honesty, quaternion
  / shortest-arc / slerp math and deterministic manifest generation.
- Run:
  ```powershell
  python tools/dev.py verify
  python tools/dev.py test
  python tools/dev.py coverage
  python game/tests/harness/test_multiplayer.py
  $env:GODOT_BIN="C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe"
  python tools/dev.py godot-test
  ```

## Missing Clips / Honest Gaps

Free UAL Standard (43 + 43 clips) has **no**:

- Two-handed **rifle** idle/aim/ADS/fire/bolt-cycle/empty-click/sprint-carry,
  stripper-clip or detachable-magazine reload, or any WW1 weapon handling.
- **Strafe left/right, backpedal, turn-in-place, start/stop** transitions
  (8-direction locomotion is in the paid Pro/Source tier, not purchased).
- **Prone in/out, crawl**, trench peek/fire/duck, trench-specific
  vault/climb-out/drop-in (only the 1 m ledge `ClimbUp_1m`), ladder loops,
  crouch-to-stand/stand-to-crouch.
- MG idle/fire/feed, shotgun idle/pump/reload, bayonet ready/thrust/parry,
  grenade underhand throw, hand revolver reload, bandage/revive, gas mask,
  shell-shock/suppressed idle, wounded crawl, directional death variants, or
  ambient sentry/eat/letter/wire/dig actions.
- Weapon part tracks, footstep/bolt/clip/muzzle event tracks, root-motion
  curves for traversal geometry, IK/foot-lock baking, grip-pose override or
  variant/mirroring metadata. UAL1/2 Standard clips not mapped here include
  sword/shield/spell/dance/driving/swim/sitting/zombie/farming/chopping/
  rolling/sliding/ninja-jump/punch/push/pickup/fixing-kneeling variants.

Next steps (not done here):

1. Author/hand-key the WW1 two-handed bolt-rifle set (low-ready/shoulder/
   ADS, fire, bolt cycle, stripper-clip and Enfield mag reloads) with weapon
   part tracks and events in Blender/Godot; layer `grip_poses.json` finger
   presets over these base clips via AnimationTree filters/additive layers.
2. Add strafe/backpedal/start/stop/prone/crawl/traversal clips (optionally
   after explicit approval for Quaternius Pro/Source; CMU needs licence
   review) and foot-contact events.
3. Build the shared `CharacterAnimator` + AnimationTree resources and
   `SkeletonModifier3D` IK stack, then integrate into the WW1 Rifle Feel Lab
   (Gate 3) before touching runtime actors. Validate in the integrated bay
   context and measure in-mission CPU/GPU cost.

## Definition-of-Done Status for This Slice

- [x] CC0 sources downloaded to local cache, licenses/hashes verified, raw
  files not committed.
- [x] Provenance manifest + license + clip inventory + honest gaps under
  `game/assets/ww1/animations/`.
- [x] Reproducible retarget + Godot library build + manifest scripts under
  `tools/ww1_anim/`.
- [x] Committed shared 25-clip AnimationLibrary (1.33 MiB) loads on British and
  German LOD0/LOD1 rigs without editing character GLBs.
- [x] Isolated probe (`lookdev/anim_probe/`) validates library/rigs,
  AnimationTree blend, CPU cost, and renders 1920x1080 + 1600x900 shots +
  contact sheets outside the repo.
- [x] GDScript + Python tests added; `verify`, `test`, `coverage`,
  `godot-test`, harness run locally.
- [ ] WW1 two-handed rifle/weapon clips, events, grip overlay, root-motion
  traversals, AnimationTree assets, runtime integration and Gate 1/2/3
  sign-off — **not done**.
