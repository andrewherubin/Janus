# Provenance - WW1 shared humanoid animation library

Derived by `tools/ww1_anim/retarget_ual.py`, compiled by `tools/ww1_anim/build_animation_library.gd` and documented by `tools/ww1_anim/build_manifest.py`. Source clips are retargeted from the free **Standard** tiers of Quaternius Universal Animation Library 1 and 2.

## Source packs (all CC0-1.0, free, no login/payment)

| Pack | Author | License | Download page | Archive SHA-256 | Archive bytes | Source GLB SHA-256 | Clips |
|---|---|---|---|---|---:|---|---:|
| ual1 - Universal Animation Library (Standard, free tier) | Quaternius | [CC0-1.0](https://creativecommons.org/publicdomain/zero/1.0/) | https://quaternius.itch.io/universal-animation-library | `cc73fc4e495b82958207316596317a3f40b9fa38065bde1027937452da537724` | 15904933 | `69591853d817488edaa8fd9bf8fc1d821eaeaf789f8627b3cd23b41c4ed67997` | 43 |
| ual2 - Universal Animation Library 2 (Standard, free tier) | Quaternius | [CC0-1.0](https://creativecommons.org/publicdomain/zero/1.0/) | https://quaternius.itch.io/universal-animation-library-2 | `4008ea208a604773a2b2177d965f0f5d3195498b5bf838c3f5785d68e95f2a68` | 18735003 | `8cee20ab1bc55130092447e810e26df22dd2803eccc54f52137a7d54d7ab88a8` | 43 |

- Pack pages: https://quaternius.com/packs/universalanimationlibrary.html and https://quaternius.com/packs/universalanimationlibrary2.html
- Version: Standard free archives downloaded from the author's itch.io pages on 2026-12-27; each archive contains its own `License.txt` stating CC0 1.0 Universal (Public Domain Dedication) and `README.txt` describing root-motion vs in-place GLBs. The non-RM (`*_Standard.glb`) Unreal-Godot GLBs are used.
- Raw archives and extracted source GLBs/FBX files live only in the local cache (`C:/Users/Andrew/.cache/janus-tools/cc0/animations`) and are **not committed**.
- Paid/rejected options: Quaternius Pro/Source tiers are paid and were **not purchased**; Mixamo rejected (Adobe login, non-CC0/PD, raw redistribution restricted); CMU mocap evaluated only (not CC0/PD; site timed out during verification; not used); no paid/cloud/CC-BY/AI-generated sources.

## Committed outputs

| File | Role | Bytes | SHA-256 |
|---|---|---:|---|
| `ww1_animation_library.res` | Godot 4.8 retained binary AnimationLibrary | 1392083 | `fc3ddeed61788edb87274e649637126ab517a654e32477ebe8238745bdf070e7` |
| `LICENSE.txt` | license | 1987 | `7ebd5be957163b93cea943c5dfa84c4cea15319ac2838828f47e2b42370f02e7` |

`manifest.json` records the full clip inventory, clip metadata and hashes (including this file's SHA-256); it is not self-hashed. `PROVENANCE.md` is this file.

## Clip mapping (source -> committed)

| Committed clip | Pack | Source clip | License | Duration (s) | Loop | Tracks | Priority | Source sha256 (head) |
|---|---|---|---|---:|---|---:|---|---|
| `idle_unarmed` | ual1 | `Idle_Loop` | CC0-1.0 | 2.500 | loop | 54 | P0 | `69591853d817488e` |
| `walk_fwd` | ual1 | `Walk_Loop` | CC0-1.0 | 1.333 | loop | 54 | P0 | `69591853d817488e` |
| `jog_fwd` | ual1 | `Jog_Fwd_Loop` | CC0-1.0 | 0.933 | loop | 54 | P0 | `69591853d817488e` |
| `sprint_fwd` | ual1 | `Sprint_Loop` | CC0-1.0 | 0.667 | loop | 54 | P0 | `69591853d817488e` |
| `walk_carry_fwd` | ual2 | `Walk_Carry_Loop` | CC0-1.0 | 2.000 | loop | 54 | P1 | `8cee20ab1bc55130` |
| `crouch_idle` | ual1 | `Crouch_Idle_Loop` | CC0-1.0 | 2.933 | loop | 54 | P0 | `69591853d817488e` |
| `crouch_walk_fwd` | ual1 | `Crouch_Fwd_Loop` | CC0-1.0 | 2.000 | loop | 54 | P0 | `69591853d817488e` |
| `jump_start` | ual1 | `Jump_Start` | CC0-1.0 | 1.333 | one-shot | 54 | P0 | `69591853d817488e` |
| `jump_air` | ual1 | `Jump_Loop` | CC0-1.0 | 2.500 | loop | 54 | P0 | `69591853d817488e` |
| `jump_land` | ual1 | `Jump_Land` | CC0-1.0 | 1.267 | one-shot | 54 | P0 | `69591853d817488e` |
| `climb_up_1m` | ual2 | `ClimbUp_1m` | CC0-1.0 | 0.667 | one-shot | 54 | P0 | `8cee20ab1bc55130` |
| `idle_pistol` | ual1 | `Pistol_Idle_Loop` | CC0-1.0 | 1.667 | loop | 54 | P0 | `69591853d817488e` |
| `aim_pistol` | ual1 | `Pistol_Aim_Neutral` | CC0-1.0 | 0.167 | one-shot | 54 | P0 | `69591853d817488e` |
| `aim_pistol_up` | ual1 | `Pistol_Aim_Up` | CC0-1.0 | 0.167 | one-shot | 54 | P1 | `69591853d817488e` |
| `aim_pistol_down` | ual1 | `Pistol_Aim_Down` | CC0-1.0 | 0.167 | one-shot | 54 | P1 | `69591853d817488e` |
| `shoot_pistol` | ual1 | `Pistol_Shoot` | CC0-1.0 | 0.633 | one-shot | 54 | P0 | `69591853d817488e` |
| `reload_pistol` | ual1 | `Pistol_Reload` | CC0-1.0 | 1.667 | one-shot | 54 | P0 | `69591853d817488e` |
| `hit_chest` | ual1 | `Hit_Chest` | CC0-1.0 | 0.333 | one-shot | 54 | P0 | `69591853d817488e` |
| `hit_head` | ual1 | `Hit_Head` | CC0-1.0 | 0.433 | one-shot | 54 | P0 | `69591853d817488e` |
| `hit_knockback` | ual2 | `Hit_Knockback` | CC0-1.0 | 0.833 | one-shot | 54 | P1 | `8cee20ab1bc55130` |
| `death_front` | ual1 | `Death01` | CC0-1.0 | 2.400 | one-shot | 54 | P0 | `69591853d817488e` |
| `melee_hook` | ual2 | `Melee_Hook` | CC0-1.0 | 0.467 | one-shot | 54 | P1 | `8cee20ab1bc55130` |
| `melee_hook_recover` | ual2 | `Melee_Hook_Rec` | CC0-1.0 | 0.600 | one-shot | 54 | P1 | `8cee20ab1bc55130` |
| `overhand_throw` | ual2 | `OverhandThrow` | CC0-1.0 | 1.333 | one-shot | 54 | P0 | `8cee20ab1bc55130` |
| `interact` | ual1 | `Interact` | CC0-1.0 | 2.000 | one-shot | 54 | P1 | `69591853d817488e` |

## Retarget conventions

- Target skeleton: MPFB2 game_engine (53 bones, 30 finger bones); 53 bones including 30 finger bones; both British and German rigs share identical bone names and node path `Armature/Skeleton3D`.
- Track root path: `Armature/Skeleton3D:<bone>`; attach an `AnimationPlayer` at the character scene root with `root_node = NodePath("..")` and add this `AnimationLibrary` as default library.
- Height scale applied to source pelvis displacement: `0.955086` (target/source rest pelvis height).
- Source bone mapping: identical names except `root -> Root` and `Head -> head`; source leaf bones (`*_04_leaf_*`, `ball_leaf_*`) are ignored.
- Retarget: per-bone shortest-arc alignment of target rest bone axis to source rest bone axis preserves target bone roll; each sample applies the source world rotation delta to that reference, then converts to target local rotations. Pelvis translation follows scaled source displacement relative to rest; locomotion is in-place; grounded clips are vertically ground-aligned so the lowest foot/ball joint matches target rest contact height.
- Sampling: 30 fps uniform; loop clips duplicate first key at the last frame; 25 clips x 54 tracks (53 `rotation_3d` + 1 `position_3d` on pelvis) = max 54 tracks/clip <= 100 standard limit.
- Fingers: source UAL finger tracks (30 bones) are retargeted; grip presets are not baked in.

## Raw vs committed

- **Committed:** `ww1_animation_library.res` (1392083 bytes derived Godot resource), `manifest.json`, `PROVENANCE.md`, `LICENSE.txt`.
- **Not committed:** raw UAL Standard zip archives, extracted source GLBs/FBX/PNG, temp retarget JSON and probe screenshots (probe shots live under `C:/Users/Andrew/AppData/Local/Temp/opencode/lookdev-shots/anim_library/`).

## Evaluation of other free sources

- **CMU Graphics Lab Motion Capture Database (ASF/AMC + cgspeed BVH conversion)**: Evaluated only, NOT committed and NOT used for this library. Site timed out during this run and the terms are not CC0/PD under docs/design/ww1_standards.json licensing.default_allowed, so it was not used for committed outputs. Would need Gate 0/standards review plus acknowledgement if adopted later. License/terms: Free for all uses including commercial products; may not resell the motion data itself even converted; citation appreciated (mocap.cs.cmu.edu, NSF EIA-0196217).
- **Mixamo (Adobe)**: Rejected as a pipeline dependency (login-gated, non-CC0/PD, non-reproducible). License/terms: Free with Adobe ID; royalty-free for games but raw redistribution banned, no AI training, login-gated.
- **Quaternius Universal Animation Library Pro / Source tiers**: NOT purchased. Gate 0 spend policy requires explicit approval; free Standard packs used instead. License/terms: Paid one-time (optional) versions with the full 120+/130+ clip set and .blend source.
- **Kenney / OpenGameArt CC0 animation packs**: Not needed; UAL1+UAL2 Standard CC0 cover the generic P0 humanoid set. License/terms: Mostly per-pack CC0/proprietary mix; Kenney has no humanoid skeletal animation library comparable to UAL; OpenGameArt humanoid rigs/clips are scattered, often Mixamo-derived or non-retargetable.

## Honest licensing / content gaps

- No two-handed rifle aim/hold, rifle fire, bolt cycle, stripper-clip or magazine reload in free UAL Standard; pistol clips are one-handed and are not a rifle hold.
- No strafe/backpedal/turn-in-place/start-stop clips in free Standard (8-direction locomotion is in paid Pro/Source, not purchased).
- No prone/crawl, trench-specific peek/vault/mantle/climb-out, ladder loops, MG feed, shotgun pump, bayonet thrust/parry, grenade underhand, bandage/gas-mask or directional death clips.
- Clips are unarmed/weaponless; no weapon parts or event tracks are baked yet.
- Only sampled/tested against British and German 53-bone rigs; not integrated into runtime CharacterAnimator/AnimationTree yet.
