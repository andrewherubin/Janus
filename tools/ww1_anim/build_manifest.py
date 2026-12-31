"""Generate the WW1 animation library provenance manifest and PROVENANCE.md.

Reads the retarget JSON emitted by tools/ww1_anim/retarget_ual.py and the
compiled Godot AnimationLibrary resource, then writes:
  - game/assets/eras/ww1/animations/manifest.json
  - game/assets/eras/ww1/animations/PROVENANCE.md

Pure standard-library Python; deterministic output for identical inputs.

Usage:
  python tools/ww1_anim/build_manifest.py \
      --src C:/Users/Andrew/AppData/Local/Temp/opencode/ww1_anim_work/retargeted_ual.json \
      --library game/assets/eras/ww1/animations/ww1_animation_library.res \
      --out-dir game/assets/eras/ww1/animations
"""

from __future__ import annotations

import argparse
import hashlib
import json
import sys
from pathlib import Path
from typing import Dict, List, Optional

from fetch_cc0_sources import PACKS
from retarget_ual import CLIP_SPECS

GENERATED_DATE = "2026-12-27"
SCHEMA = "janus-ww1-animation-library-v1"
LICENSE_ID = "CC0-1.0"

MISSING_CLIPS: Dict[str, List[str]] = {
    "not_in_free_ual_standard": [
        "rifle_idle_low_two_handed",
        "rifle_idle_shoulder",
        "rifle_ads",
        "rifle_fire",
        "rifle_bolt_cycle",
        "rifle_empty_click",
        "rifle_sprint_carry",
        "rifle_reload_clip_stripper",
        "rifle_reload_mag_detachable",
        "pistol_ads_from_hip",
        "mg_idle_and_ads",
        "mg_fire_loop",
        "mg_reload_feed",
        "shotgun_idle_fire_pump",
        "shotgun_reload_shell",
        "bayonet_ready_thrust_recover_parry",
        "grenade_ready_and_underhand_throw",
        "strafe_left_right",
        "backpedal",
        "turn_in_place_l90_r90_l180_r180",
        "start_stop_transitions",
        "prone_in_out_crawl_fwd",
        "crouch_to_stand_and_stand_to_crouch",
        "trench_peek_up_fire_duck",
        "vault_low_root_motion",
        "trench_climb_out_root_motion",
        "trench_drop_in",
        "ladder_up_down_enter_exit",
        "bandage_apply_revive_kneel",
        "gas_mask_equip",
        "shell_shock_suppressed_idle",
        "wounded_crawl",
        "directional_deaths_front_back_headshot_explosion",
        "ambient_sentry_sit_eat_write_wire_dig",
    ],
    "free_standard_clips_left_unmapped_examples": [
        "Sword_Attack", "Sword_Idle", "Sword_Block", "Sword_Regular_A/B/C",
        "Shield_Dash", "Shield_OneShot", "Spell_Simple_*", "Dance_Loop",
        "Driving_Loop", "Swim_*", "Sitting_*", "Idle_Talking_Loop",
        "Idle_Torch_Loop", "Idle_Lantern_Loop", "Idle_Shield_*", "Zombie_*",
        "Farm_*", "TreeChopping_Loop", "Roll", "Slide_*", "NinjaJump_*",
        "Punch_Jab", "Punch_Cross", "Fixing_Kneeling", "Sitting_Talking_Loop",
        "Walk_Formal_Loop", "A_TPose", "Yes", "Consume", "Chest_Open",
        "PickUp_Table", "Push_Loop", "LayToIdle", "Idle_FoldArms_Loop",
        "Idle_No_Loop", "Idle_Rail_Call", "Idle_Rail_Loop", "Hit_Knockback(if unused)",
    ],
}

PROVENANCE_NOTES = {
    "ual1": {
        "title": "Universal Animation Library (Standard, free tier)",
        "version": "Standard free archive published on itch.io by Quaternius; archive downloaded 2026-12-27",
        "author": "Quaternius",
        "license": "CC0-1.0",
        "license_url": "https://creativecommons.org/publicdomain/zero/1.0/",
        "page_url": "https://quaternius.com/packs/universalanimationlibrary.html",
        "download_page": "https://quaternius.itch.io/universal-animation-library",
        "archive_name": "Universal Animation Library[Standard].zip",
        "archive_sha256": "cc73fc4e495b82958207316596317a3f40b9fa38065bde1027937452da537724",
        "archive_bytes": 15904933,
        "source_glb": "Unreal-Godot/UAL1_Standard.glb",
        "source_glb_sha256": None,
        "source_glb_bytes": None,
        "included_license_file": "Universal Animation Library[Standard]/License.txt",
    },
    "ual2": {
        "title": "Universal Animation Library 2 (Standard, free tier)",
        "version": "Standard free archive published on itch.io by Quaternius; archive downloaded 2026-12-27",
        "author": "Quaternius",
        "license": "CC0-1.0",
        "license_url": "https://creativecommons.org/publicdomain/zero/1.0/",
        "page_url": "https://quaternius.com/packs/universalanimationlibrary2.html",
        "download_page": "https://quaternius.itch.io/universal-animation-library-2",
        "archive_name": "Universal Animation Library 2[Standard].zip",
        "archive_sha256": "4008ea208a604773a2b2177d965f0f5d3195498b5bf838c3f5785d68e95f2a68",
        "archive_bytes": 18735003,
        "source_glb": "Unreal-Godot/UAL2_Standard.glb",
        "source_glb_sha256": None,
        "source_glb_bytes": None,
        "included_license_file": "Universal Animation Library 2[Standard]/License.txt",
    },
}

EVALUATED_NOT_USED = [
    {
        "source": "CMU Graphics Lab Motion Capture Database (ASF/AMC + cgspeed BVH conversion)",
        "license": "Free for all uses including commercial products; may not resell the motion data itself even converted; citation appreciated (mocap.cs.cmu.edu, NSF EIA-0196217).",
        "status": "Evaluated only, NOT committed and NOT used for this library. Site timed out during this run and the terms are not CC0/PD under docs/design/ww1_standards.json licensing.default_allowed, so it was not used for committed outputs. Would need Gate 0/standards review plus acknowledgement if adopted later.",
    },
    {
        "source": "Mixamo (Adobe)",
        "license": "Free with Adobe ID; royalty-free for games but raw redistribution banned, no AI training, login-gated.",
        "status": "Rejected as a pipeline dependency (login-gated, non-CC0/PD, non-reproducible).",
    },
    {
        "source": "Quaternius Universal Animation Library Pro / Source tiers",
        "license": "Paid one-time (optional) versions with the full 120+/130+ clip set and .blend source.",
        "status": "NOT purchased. Gate 0 spend policy requires explicit approval; free Standard packs used instead.",
    },
    {
        "source": "Kenney / OpenGameArt CC0 animation packs",
        "license": "Mostly per-pack CC0/proprietary mix; Kenney has no humanoid skeletal animation library comparable to UAL; OpenGameArt humanoid rigs/clips are scattered, often Mixamo-derived or non-retargetable.",
        "status": "Not needed; UAL1+UAL2 Standard CC0 cover the generic P0 humanoid set.",
    },
]


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def build_manifest(src_doc: dict, library_path: Path, out_dir: Path) -> dict:
    library_bytes = library_path.read_bytes()
    library_sha = hashlib.sha256(library_bytes).hexdigest()
    clips_in = src_doc["clips"]
    specs_by_name = {spec.name: spec for spec in CLIP_SPECS}
    src_sources = src_doc["sources"]

    sources_out: Dict[str, dict] = {}
    for key in ("ual1", "ual2"):
        meta = dict(PROVENANCE_NOTES[key])
        src_info = src_sources[key]
        meta["source_glb_sha256"] = src_info["sha256"]
        meta["source_glb_generator"] = src_info["generator"]
        meta["source_joint_count"] = src_info["joint_count"]
        meta["source_clip_count"] = src_info["clip_count"]
        meta["raw_committed"] = False
        meta["raw_cache_hint"] = f"<cache>/Universal Animation Library{' 2' if key == 'ual2' else ''}[Standard]/"
        meta["committed_derivatives"] = ["ww1_animation_library.res", "manifest.json", "PROVENANCE.md", "LICENSE.txt"]
        sources_out[key] = meta

    clip_entries: Dict[str, dict] = {}
    order = [spec.name for spec in CLIP_SPECS if spec.name in clips_in]
    for name in order:
        clip = clips_in[name]
        spec = specs_by_name[name]
        clip_entries[name] = {
            "source_pack": clip["source_pack"],
            "source_clip": clip["source_clip"],
            "source_license": LICENSE_ID,
            "source_file": clip["source_file"],
            "source_sha256": clip["source_sha256"],
            "source_clip_duration_s": clip["source_clip_duration"],
            "duration_s": clip["duration"],
            "fps": clip["fps"],
            "frame_count": clip["frame_count"],
            "loop": clip["loop"],
            "loop_mode": clip["loop_mode"],
            "loop_mode_label": "LOOP_LINEAR" if clip["loop"] else "LOOP_NONE",
            "track_count": clip["track_count"],
            "rotation_tracks": len(clip["rotations"]),
            "position_tracks": len(clip["positions"]),
            "finger_tracks_included": clip["finger_tracks"],
            "category": clip["category"],
            "priority": clip["priority"],
            "tags": clip["tags"],
            "description": clip["description"],
            "ground_align": spec.ground_align,
            "track_root_path": src_doc["target"]["track_root_path"],
        }

    available: Dict[str, List[dict]] = {}
    for key in ("ual1", "ual2"):
        mapped_by_source: Dict[str, List[str]] = {}
        for name in order:
            clip = clips_in[name]
            if clip["source_pack"] == key:
                mapped_by_source.setdefault(clip["source_clip"], []).append(name)
        available[key] = [
            {
                "name": item["name"],
                "duration_s": item["duration"],
                "committed_as": mapped_by_source.get(item["name"], []),
            }
            for item in src_sources[key]["clips"]
        ]

    files = [
        {
            "file": library_path.name,
            "role": "Godot 4.8 retained binary AnimationLibrary",
            "bytes": len(library_bytes),
            "sha256": library_sha,
        }
    ]
    aux_path = out_dir / "LICENSE.txt"
    if aux_path.is_file():
        files.append({
            "file": aux_path.name,
            "role": "license",
            "bytes": aux_path.stat().st_size,
            "sha256": sha256_file(aux_path),
        })

    manifest = {
        "schema": SCHEMA,
        "title": "WW1 shared humanoid animation library (retargeted from Quaternius UAL 1/2 Standard, CC0)",
        "generated_local_date": GENERATED_DATE,
        "status": "gate1_lookdev_foundation_retargeted_cc0_library_probe_tested_not_gate_signed",
        "license": LICENSE_ID,
        "provenance_file": "PROVENANCE.md",
        "license_file": "LICENSE.txt",
        "library": {
            "file": library_path.name,
            "resource_type": "AnimationLibrary",
            "format": "Godot 4.8 ResourceSaver binary .res",
            "bytes": len(library_bytes),
            "sha256": library_sha,
            "clip_count": len(clip_entries),
            "fps": src_doc["fps"],
            "track_root_path": src_doc["target"]["track_root_path"],
            "clip_order": order,
            "max_tracks_per_clip": max(entry["track_count"] for entry in clip_entries.values()),
            "tracks_per_clip_limit": 100,
            "animation_pack_mb_limit": 15,
            "animation_pack_mb_used": round(len(library_bytes) / (1024 * 1024), 3),
        },
        "target_rig": {
            "skeleton": src_doc["target"]["skeleton"],
            "bone_count": src_doc["target"]["bone_count"],
            "bone_names": src_doc["target"]["bone_order"],
            "rest_pelvis_world": src_doc["target"]["rest_pelvis_world"],
            "source_pelvis_rest_world": src_doc["target"]["source_pelvis_rest_world"],
            "height_scale": src_doc["target"]["height_scale"],
            "source_alias": src_doc["target"]["source_alias"],
            "node_path": "Armature/Skeleton3D",
            "shared_by": ["british_rifleman_lod0/lod1/lod2/fp_arms", "german_rifleman_lod0/lod1/lod2/fp_arms"],
            "note": "AnimationPlayer root_node should be the character scene root (Node3D); track paths are Armature/Skeleton3D:<bone>.",
        },
        "retarget": {
            "script": "tools/ww1_anim/retarget_ual.py",
            "library_builder": "tools/ww1_anim/build_animation_library.gd",
            "source_fetcher": "tools/ww1_anim/fetch_cc0_sources.py",
            "manifest_builder": "tools/ww1_anim/build_manifest.py",
            "method": "Bone-name mapping (root->Root, Head->head, rest identical), shortest-arc rest bone-axis alignment preserving target roll, source world rotation delta applied to target reference, target local rotations, scaled pelvis displacement in-place, per-clip ground alignment for grounded clips, uniform 30 fps resample, loop closure first=last for looping clips.",
            "fps": src_doc["fps"],
            "root_motion": "in-place (Root stays at rest; pelvis translation carries vertical bob/offset). Traversal clips carry vertical rise in the pelvis track, not root motion.",
            "finger_tracks": "UAL finger bones 01-03 (30 finger bones) retargeted with world-delta + rest-axis alignment; no finger tracks are hand-authored yet.",
            "hand_pose_note": "Grip presets (game/assets/eras/ww1/characters/grip_poses.json) are not baked into these clips; future AnimationTree additive/filter layer should override fingers for rifle grips.",
        },
        "sources": sources_out,
        "source_clip_inventory_standard_free": available,
        "clips": clip_entries,
        "clip_inventory_summary": {
            "available_count": sum(len(v) for v in available.values()),
            "committed_count": len(clip_entries),
            "have": {
                "idle": ["idle_unarmed", "idle_pistol", "crouch_idle"],
                "locomotion_in_place": ["walk_fwd", "jog_fwd", "sprint_fwd", "walk_carry_fwd", "crouch_walk_fwd"],
                "jump": ["jump_start", "jump_air", "jump_land"],
                "traversal": ["climb_up_1m (1 m ledge climb, base for vault/climb)"],
                "pistol_weapon": ["idle_pistol", "aim_pistol", "aim_pistol_up", "aim_pistol_down", "shoot_pistol", "reload_pistol"],
                "reactions": ["hit_chest", "hit_head", "hit_knockback", "death_front"],
                "melee_throw_utility": ["melee_hook", "melee_hook_recover", "overhand_throw", "interact"],
            },
            "honest_gaps": [
                "No two-handed rifle aim/hold, rifle fire, bolt cycle, stripper-clip or magazine reload in free UAL Standard; pistol clips are one-handed and are not a rifle hold.",
                "No strafe/backpedal/turn-in-place/start-stop clips in free Standard (8-direction locomotion is in paid Pro/Source, not purchased).",
                "No prone/crawl, trench-specific peek/vault/mantle/climb-out, ladder loops, MG feed, shotgun pump, bayonet thrust/parry, grenade underhand, bandage/gas-mask or directional death clips.",
                "Clips are unarmed/weaponless; no weapon parts or event tracks are baked yet.",
                "Only sampled/tested against British and German 53-bone rigs; not integrated into runtime CharacterAnimator/AnimationTree yet.",
            ],
        },
        "missing_clips_not_in_free_standard": MISSING_CLIPS,
        "evaluated_sources_not_committed": EVALUATED_NOT_USED,
        "raw_sources_policy": "Raw UAL Standard zip archives and extracted GLB/FBX files stay outside the repository in the local cache (default C:/Users/Andrew/.cache/janus-tools/cc0/animations). Only the derived retargeted AnimationLibrary, provenance/license files, pipeline scripts, tests and look-dev probe are committed. Neither pack's paid Pro/Source tier was purchased.",
        "files": files,
    }
    return manifest


def render_provenance(manifest: dict) -> str:
    lines: List[str] = []
    lines.append("# Provenance - WW1 shared humanoid animation library")
    lines.append("")
    lines.append(
        "Derived by `tools/ww1_anim/retarget_ual.py`, compiled by "
        "`tools/ww1_anim/build_animation_library.gd` and documented by "
        "`tools/ww1_anim/build_manifest.py`. Source clips are retargeted from the free "
        "**Standard** tiers of Quaternius Universal Animation Library 1 and 2."
    )
    lines.append("")
    lines.append("## Source packs (all CC0-1.0, free, no login/payment)")
    lines.append("")
    lines.append("| Pack | Author | License | Download page | Archive SHA-256 | Archive bytes | Source GLB SHA-256 | Clips |")
    lines.append("|---|---|---|---|---|---:|---|---:|")
    for key, src in manifest["sources"].items():
        lines.append(
            f"| {key} - {src['title']} | {src['author']} | [{src['license']}]({src['license_url']}) "
            f"| {src['download_page']} | `{src['archive_sha256']}` | {src['archive_bytes']} "
            f"| `{src['source_glb_sha256']}` | {src['source_clip_count']} |"
        )
    lines.append("")
    lines.append("- Pack pages: https://quaternius.com/packs/universalanimationlibrary.html and https://quaternius.com/packs/universalanimationlibrary2.html")
    lines.append("- Version: Standard free archives downloaded from the author's itch.io pages on 2026-12-27; each archive contains its own `License.txt` stating CC0 1.0 Universal (Public Domain Dedication) and `README.txt` describing root-motion vs in-place GLBs. The non-RM (`*_Standard.glb`) Unreal-Godot GLBs are used.")
    lines.append("- Raw archives and extracted source GLBs/FBX files live only in the local cache (`C:/Users/Andrew/.cache/janus-tools/cc0/animations`) and are **not committed**.")
    lines.append("- Paid/rejected options: Quaternius Pro/Source tiers are paid and were **not purchased**; Mixamo rejected (Adobe login, non-CC0/PD, raw redistribution restricted); CMU mocap evaluated only (not CC0/PD; site timed out during verification; not used); no paid/cloud/CC-BY/AI-generated sources.")
    lines.append("")
    lines.append("## Committed outputs")
    lines.append("")
    lines.append("| File | Role | Bytes | SHA-256 |")
    lines.append("|---|---|---:|---|")
    for item in manifest["files"]:
        lines.append(f"| `{item['file']}` | {item['role']} | {item['bytes']} | `{item['sha256']}` |")
    lines.append("")
    lines.append("`manifest.json` records the full clip inventory, clip metadata and hashes (including this file's SHA-256); it is not self-hashed. `PROVENANCE.md` is this file.")
    lines.append("")
    lines.append("## Clip mapping (source -> committed)")
    lines.append("")
    lines.append("| Committed clip | Pack | Source clip | License | Duration (s) | Loop | Tracks | Priority | Source sha256 (head) |")
    lines.append("|---|---|---|---|---:|---|---:|---|---|")
    for name in manifest["library"]["clip_order"]:
        clip = manifest["clips"][name]
        lines.append(
            f"| `{name}` | {clip['source_pack']} | `{clip['source_clip']}` | {clip['source_license']} "
            f"| {clip['duration_s']:.3f} | {'loop' if clip['loop'] else 'one-shot'} | {clip['track_count']} "
            f"| {clip['priority']} | `{clip['source_sha256'][:16]}` |"
        )
    lines.append("")
    lines.append("## Retarget conventions")
    lines.append("")
    lines.append(f"- Target skeleton: {manifest['target_rig']['skeleton']}; {manifest['target_rig']['bone_count']} bones including 30 finger bones; both British and German rigs share identical bone names and node path `{manifest['target_rig']['node_path']}`.")
    lines.append(f"- Track root path: `{manifest['library']['track_root_path']}:<bone>`; attach an `AnimationPlayer` at the character scene root with `root_node = NodePath(\"..\")` and add this `AnimationLibrary` as default library.")
    lines.append(f"- Height scale applied to source pelvis displacement: `{manifest['target_rig']['height_scale']}` (target/source rest pelvis height).")
    lines.append("- Source bone mapping: identical names except `root -> Root` and `Head -> head`; source leaf bones (`*_04_leaf_*`, `ball_leaf_*`) are ignored.")
    lines.append("- Retarget: per-bone shortest-arc alignment of target rest bone axis to source rest bone axis preserves target bone roll; each sample applies the source world rotation delta to that reference, then converts to target local rotations. Pelvis translation follows scaled source displacement relative to rest; locomotion is in-place; grounded clips are vertically ground-aligned so the lowest foot/ball joint matches target rest contact height.")
    lines.append("- Sampling: 30 fps uniform; loop clips duplicate first key at the last frame; 25 clips x 54 tracks (53 `rotation_3d` + 1 `position_3d` on pelvis) = max 54 tracks/clip <= 100 standard limit.")
    lines.append("- Fingers: source UAL finger tracks (30 bones) are retargeted; grip presets are not baked in.")
    lines.append("")
    lines.append("## Raw vs committed")
    lines.append("")
    lines.append(
        f"- **Committed:** `ww1_animation_library.res` ({manifest['library']['bytes']} bytes derived Godot resource), "
        "`manifest.json`, `PROVENANCE.md`, `LICENSE.txt`."
    )
    lines.append("- **Not committed:** raw UAL Standard zip archives, extracted source GLBs/FBX/PNG, temp retarget JSON and probe screenshots (probe shots live under `C:/Users/Andrew/AppData/Local/Temp/opencode/lookdev-shots/anim_library/`).")
    lines.append("")
    lines.append("## Evaluation of other free sources")
    lines.append("")
    for item in manifest["evaluated_sources_not_committed"]:
        lines.append(f"- **{item['source']}**: {item['status']} License/terms: {item['license']}")
    lines.append("")
    lines.append("## Honest licensing / content gaps")
    lines.append("")
    for gap in manifest["clip_inventory_summary"]["honest_gaps"]:
        lines.append(f"- {gap}")
    lines.append("")
    return "\n".join(lines)


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--src", required=True, help="Retarget JSON emitted by retarget_ual.py")
    parser.add_argument("--library", required=True, help="Compiled AnimationLibrary .res path")
    parser.add_argument("--out-dir", default="game/assets/eras/ww1/animations")
    args = parser.parse_args(argv)
    src_doc = json.loads(Path(args.src).read_text(encoding="utf-8"))
    library_path = Path(args.library)
    out_dir = Path(args.out_dir)
    if not library_path.is_file():
        print(f"ERROR library not found: {library_path}", file=sys.stderr)
        return 1
    out_dir.mkdir(parents=True, exist_ok=True)
    manifest = build_manifest(src_doc, library_path, out_dir)
    provenance_text = render_provenance(manifest)
    provenance_bytes = provenance_text.encode("utf-8")
    (out_dir / "PROVENANCE.md").write_bytes(provenance_bytes)
    manifest["files"].append({
        "file": "PROVENANCE.md",
        "role": "provenance",
        "bytes": len(provenance_bytes),
        "sha256": hashlib.sha256(provenance_bytes).hexdigest(),
    })
    (out_dir / "manifest.json").write_text(
        json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n"
    )
    print(
        f"WROTE {out_dir / 'manifest.json'} clips={len(manifest['clips'])} "
        f"library={library_path.stat().st_size} bytes"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
