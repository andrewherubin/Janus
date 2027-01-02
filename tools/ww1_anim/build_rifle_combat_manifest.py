"""Build the committed rifle-combat animation manifest and provenance files.

Reads the intermediate authored JSON produced by author_rifle_combat.gd and the
compiled Godot AnimationLibrary, then writes rifle_combat_manifest.json,
RIFLE_COMBAT_PROVENANCE.md and RIFLE_COMBAT_LICENSE.txt next to the library.
Pure stdlib; deterministic for the same inputs.

Usage:
  python tools/ww1_anim/build_rifle_combat_manifest.py \
    --src <authored json> \
    --library game/assets/eras/ww1/animations/ww1_rifle_combat_library.res \
    --out-dir game/assets/eras/ww1/animations
"""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
from typing import Dict, List

SCHEMA = "janus-ww1-rifle-combat-animation-manifest-v1"
GENERATED_DATE = "2026-12-28"
LICENSE = "CC0-1.0"

PART_CONTRACT = {
    "coordinate_space": "weapon-local glTF/Godot Y-up: muzzle -Z, stock +Z, right +X, up +Y; origin on bore axis above trigger",
    "weapon_attach": {
        "node_name": "WeaponAttach",
        "parent": "character root (same local space as Armature/Skeleton3D)",
        "track_types": ["position_3d", "rotation_3d"],
        "baked_mount_rotation_deg": [0.0, 90.0, 0.0],
        "baked_mount_rotation_quat_xyzw": [0.0, 0.70710678, 0.0, 0.70710678],
        "child_weapon_local_rotation_deg": [0.0, -90.0, 0.0],
        "child_weapon_local_quat_xyzw": [0.0, -0.70710678, 0.0, 0.70710678],
        "contract": "Add Node3D named WeaponAttach under the character root; parent the weapon GLB scene under it with local rotation -90 deg about weapon-local Y (quaternion [0,-0.70710678,0,0.70710678]) and zero translation. The clip's baked WeaponAttach tracks = actual_weapon_xf * mount_offset(+90 deg Y), which keeps the tracked quaternion away from the w=0 hemisphere boundary for AnimationTree blending; WeaponAttach * child_mount = actual weapon transform in character model space. The baked WeaponAttach tracks stay synchronized with the baked two-handed arm/finger pose.",
    },
    "Bolt": {
        "rest_space": "weapon local",
        "lift_axis": [0, 0, 1],
        "lift_rest_to_open_deg": 62.0,
        "travel_axis": [0, 0, 1],
        "travel_rest_to_open_m": 0.085,
        "formula": "Basis(rest) * Basis(Z, deg_to_rad(lift_deg)); origin = rest.origin + Vector3(0,0,travel_m)",
    },
    "Trigger": {
        "rest_space": "weapon local",
        "pull_axis": [1, 0, 0],
        "pull_deg": -16.0,
        "formula": "Basis(rest) * Basis(X, deg_to_rad(-16 * trigger_pull))",
    },
    "Magazine": {
        "weapons": ["smle_no1_mk3"],
        "drop_axis": [0, -1, 0],
        "drop_max_m": 0.14,
        "fresh_magazine_prop": "duplicate of the Magazine mesh rendered at fresh_magazine_pos / fresh_magazine_rot_deg (weapon local) while fresh_magazine_visible",
    },
    "Clip": {
        "weapons": ["gewehr_98"],
        "local_reference_pos_m": [0.0, 0.04, -0.082],
        "round_count": 5,
        "prop": "stripper clip prop rendered at clip_pos / clip_rot_deg (weapon local) while clip_visible; rounds_pushed hides pushed rounds",
    },
    "Muzzle": {"socket": "muzzle", "fx": "muzzle flash/smoke; spawn at weapon muzzle socket at event time"},
    "Ejection": {"socket": "ejection", "fx": "eject casing from weapon ejection socket at event time"},
}


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def _strip_clip(name: str, clip: Dict) -> Dict:
    out: Dict = {}
    skip = {"rotations", "positions", "weapon_attach", "sample_times"}
    for key in sorted(clip.keys()):
        if key in skip:
            continue
        out[key] = clip[key]
    out["track_count"] = 56
    out["rotation_tracks"] = 53
    out["position_tracks"] = 1
    out["weapon_attach_tracks"] = 2
    out["track_root_path"] = "Armature/Skeleton3D"
    out["weapon_attach"] = {
        "node_path": "WeaponAttach",
        "space": "character_root_local",
        "weapon_local_origin": "bore axis above trigger",
        "baked_tracks": True,
        "position_track": True,
        "rotation_track": True,
        "track_path": "WeaponAttach",
        "baked_mount_rotation_deg": [0.0, 90.0, 0.0],
        "child_weapon_local_rotation_deg": [0.0, -90.0, 0.0],
        "note": "Baked per-frame actual weapon transform * +90 deg Y mount offset in character root space (same space as Armature/Skeleton3D); parent the weapon scene under WeaponAttach with local rotation -90 deg Y (identity translation) so WeaponAttach * child = actual weapon transform.",
    }
    ev_names: List[str] = []
    for ev in out.get("events", []):
        nm = str(ev.get("event", ""))
        if nm and nm not in ev_names:
            ev_names.append(nm)
    out["event_names"] = ev_names
    out["part_tracks_note"] = "Per-frame arrays sampled at 30 fps from WW1ActionTimeline snapshots (frame i at i/30 s, clamped to the last frame); booleans/round counts are frame-stepped, numeric tracks may be linearly interpolated."
    return out


def _variant_groups(clips: Dict) -> Dict[str, Dict[str, str]]:
    groups: Dict[str, Dict[str, str]] = {}
    for name in sorted(clips.keys()):
        clip = clips[name]
        group = str(clip.get("variant_of", name))
        wid = str(clip.get("weapon_id", ""))
        groups.setdefault(group, {})[wid] = name
    return groups


def build_manifest(src_doc: Dict, library_path: Path, out_dir: Path) -> Dict:
    out_dir.mkdir(parents=True, exist_ok=True)
    lib_bytes = library_path.read_bytes()
    lib_sha = hashlib.sha256(lib_bytes).hexdigest()
    clips = src_doc["clips"]
    order = list(src_doc["clip_order"])
    # Companion license + provenance are written first so their hashes can be recorded.
    license_text = f"""Janus WW1 third-person rifle combat animation library
=====================================================

Asset folder: game/assets/eras/ww1/animations
Library:      ww1_rifle_combat_library.res (AnimationLibrary, {len(clips)} clips)
Built by:     tools/ww1_anim/author_rifle_combat.gd,
              tools/ww1_anim/build_rifle_combat_library.gd,
              tools/ww1_anim/build_manifest.py
Date:         {GENERATED_DATE}

License of the authored output
------------------------------
The project-authored pose data, baked animation tracks, weapon-attach tracks,
event/part schedules, manifest and provenance files are original work released
under CC0-1.0 (public domain dedication).

Basis assets (all CC0-1.0, committed in this repository)
--------------------------------------------------------
- British/German 53-bone MPFB2 game_engine character rigs and grip_poses.json
  v3 weapon_fit solves (game/assets/eras/ww1/characters, CC0-1.0).
- SMLE No.1 MkIII and Gewehr 98 LOD0 weapon meshes, part pivots and sockets
  (game/assets/eras/ww1/weapons, project-authored CC0-1.0).
- Lower-body base motion for rifle_aim_walk, rifle_aim_jog and rifle_death_fall
  is derived from CC0-1.0 clips in game/assets/eras/ww1/animations/
  ww1_animation_library.res (Quaternius UAL1/UAL2 Standard, see LICENSE.txt).

No paid, cloud, account-gated, CC-BY, BBC RemArc, Sonniss or AI-generated
inputs were used. Godot 4.8 is an authoring/validation tool only and not a
runtime dependency added by this folder.

Full CC0 1.0 Universal text: https://creativecommons.org/publicdomain/zero/1.0/legalcode
"""
    license_path = out_dir / "RIFLE_COMBAT_LICENSE.txt"
    license_path.write_text(license_text, encoding="utf-8", newline="\n")

    provenance_lines = [
        "# Provenance - WW1 third-person rifle combat animation library",
        "",
        f"Authored by `tools/ww1_anim/author_rifle_combat.gd`, compiled by `tools/ww1_anim/build_rifle_combat_library.gd` and documented by `tools/ww1_anim/build_rifle_combat_manifest.py`. Output license: **{LICENSE}** (original project work).",
        "",
        "## Inputs and derivation",
        "",
        "| Input | License | Role |",
        "|---|---|---|",
        "| `game/assets/eras/ww1/characters/{british,german}/*_rifleman_lod0.glb` | CC0-1.0 | 53-bone MPFB2 `game_engine` rest rig (British rig for SMLE clips, German rig for G98 clips); not modified |",
        "| `game/assets/eras/ww1/characters/grip_poses.json` v3 | CC0-1.0 | per-weapon `weapon_fit` wrist transforms/hand rotations + finger grip poses; arms/fingers are solved from these each sampled frame |",
        "| `game/assets/eras/ww1/weapons/{smle_no1_mk3,gewehr_98}/*_lod0.glb` | CC0-1.0 | weapon sockets (`bolt_handle`, `magazine_well`, `muzzle`, `ejection`, sight sockets) and moving-part pivots (`Bolt`, `Trigger`, `Magazine`); not modified |",
        "| `game/assets/eras/ww1/animations/ww1_animation_library.res` | CC0-1.0 | lower-body base motion for `rifle_aim_walk` (`walk_fwd`), `rifle_aim_jog` (`jog_fwd`) and `rifle_death_fall` (`death_front`) |",
        "| `game/src/rules/ww1_action_timeline.gd` | Project code | authoritative bolt/reload/fire/bayonet phase timing and event schedule; part tracks and events are sampled from its snapshots |",
        "| Godot 4.8 (authoring/validation tool) | MIT | headless pose solve/bake and Forward+ lab renders; not a new runtime dependency |",
        "",
        "All arm/finger/weapon/torso poses, right-hand bolt/magazine/clip manipulation, recoil/flinch/bayonet overlays, WeaponAttach transforms, event schedules, part motion schedules and manifests are original project-authored CC0 work generated by the scripts above. No external mocap/animation pack was downloaded for this folder.",
        "",
        "## Committed outputs",
        "",
        "| File | Role | Bytes | SHA-256 |",
        "|---|---|---:|---|",
    ]
    prov_path = out_dir / "RIFLE_COMBAT_PROVENANCE.md"
    # Provenance itself is listed in manifest; write placeholder then final after manifest? Build lines with hashes later.
    clip_rows: List[str] = []
    for name in order:
        c = clips[name]
        evs = ", ".join(str(e.get("event", "")) for e in c.get("events", [])) or "-"
        clip_rows.append(
            f"| `{name}` | {c.get('weapon_id','')} | {float(c.get('duration_s', 0.0)):.3f} s | {'loop' if c.get('loop') else 'one-shot'} | {int(c.get('frame_count', 0))} | {c.get('priority','')} | {c.get('variant_of','')} | {evs} |"
        )

    files_for_manifest = [
        {
            "file": library_path.name,
            "role": "Godot 4.8 retained binary AnimationLibrary (53 bone rotations + pelvis position + WeaponAttach position/rotation tracks + event markers)",
            "bytes": len(lib_bytes),
            "sha256": lib_sha,
        },
        {
            "file": license_path.name,
            "role": "CC0-1.0 output notice and basis asset credits",
            "bytes": license_path.stat().st_size,
            "sha256": sha256_file(license_path),
        },
        {
            "file": prov_path.name,
            "role": "provenance and derivation mapping",
            "bytes": 0,
            "sha256": "",
        },
    ]

    gaps = [
        "Clips are baked keyframe solutions on the British (SMLE) and German (G98) rigs; cross-faction playback works structurally because both rigs share 53 bone names, but hand/eye fit is authored per faction/weapon pair and is not re-solved per rig.",
        "No two-handed grenade underhand/overhand throw, running sprint-carry, low-ready/carry idle, prone/crawl, trench peek/duck, ladder/vault or separate aim/lower raise transition clips yet.",
        "Weapon parts are not keyed inside the AnimationLibrary; runtime must apply the manifest part_tracks (bolt/trigger/magazine/stripper clip) and spawn/sync FX/audio from manifest events. WeaponAttach is baked and synchronized.",
        "Fingers use the committed weapon_fit grip/relaxed/closed grasp presets blended by weights; there is no per-digit contact solve on the bolt knob, magazine or stripper clip, and the trigger finger itself stays in the grip curl while the trigger blade rotates.",
        "Crouched aim is an authored standing-to-crouch rifle stance, not derived from a mocap crouch; rifle_aim_crouch has no crouch-walk variant (blend to aim_walk for movement).",
        "rifle_bayonet_thrust moves the rifle/body without a separate Pattern 1907 bayonet mesh; rifle_death_fall is derived from the single generic UAL death_front collapse (no directional deaths/ragdoll).",
        "G98 stripper clip prop and SMLE fresh magazine prop are simple runtime placeholders defined by the manifest; no spent-clip art asset is committed.",
        "No cloth/hair secondary motion, sling swing or facial animation; sling is expected hidden in third-person gameplay. These are project-authored look-dev/P0 combat clips, not a full Gate 2/3 sign-off.",
    ]

    clip_summary = {n: _strip_clip(n, clips[n]) for n in order}
    groups = _variant_groups(clips)
    prev_lib = out_dir / "ww1_animation_library.res"
    pack_bytes = len(lib_bytes) + (prev_lib.stat().st_size if prev_lib.is_file() else 0)
    manifest: Dict = {
        "schema": SCHEMA,
        "title": "WW1 third-person rifle combat animation library (project-authored two-handed SMLE / Gewehr 98 handling clips)",
        "generated_local_date": GENERATED_DATE,
        "status": "lookdev-authored-p0-combat-clips-not-gate-signed-off",
        "license": LICENSE,
        "provenance_file": prov_path.name,
        "license_file": license_path.name,
        "library": {
            "file": library_path.name,
            "resource_type": "AnimationLibrary",
            "format": "Godot 4.8 ResourceSaver binary .res",
            "bytes": len(lib_bytes),
            "sha256": lib_sha,
            "clip_count": len(order),
            "fps": 30,
            "track_root_path": "Armature/Skeleton3D",
            "weapon_attach_node": "WeaponAttach",
            "clip_order": order,
            "max_tracks_per_clip": 56,
            "tracks_per_clip_limit": 100,
            "animation_pack_mb_limit": 15.0,
            "animation_pack_mb_used": round(pack_bytes / (1024 * 1024), 3),
            "event_markers": True,
        },
        "target_rig": {
            "skeleton": "MPFB2 game_engine",
            "bone_count": 53,
            "finger_bone_count": 30,
            "bone_names": src_doc["rigs"]["british"]["bone_names"],
            "authored_pairs": {"smle_no1_mk3": "british_rifleman_lod0", "gewehr_98": "german_rifleman_lod0"},
            "shared_by": ["british_lod0", "british_lod1", "german_lod0", "german_lod1"],
            "note": "Bone names match both LOD0/LOD1 rigs. SMLE clips are solved against the British rest rig and G98 clips against the German rest rig; the rigs differ slightly (approx. 1-2 cm bone rest offsets), so cross-faction playback is structurally valid but exact hand fit is authored for the matching faction/weapon pair.",
        },
        "weapons": src_doc["weapons"],
        "variant_groups": groups,
        "part_contract": PART_CONTRACT,
        "clips": clip_summary,
        "clip_inventory_summary": {
            "p0_clips": [n for n in order if clips[n].get("priority") == "P0"],
            "p1_clips": [n for n in order if clips[n].get("priority") == "P1"],
            "honest_gaps": gaps,
        },
        "provenance": {
            "origin": "project-authored CC0 with SoldierPoser + grip_poses v3 weapon_fit solves on committed CC0 character rigs and project-authored weapon GLBs; timeline events/parts from WW1ActionTimeline; lower-body bases from committed CC0 UAL animation library",
            "tools": [
                "tools/ww1_anim/author_rifle_combat.gd",
                "tools/ww1_anim/build_rifle_combat_library.gd",
                "tools/ww1_anim/build_rifle_combat_manifest.py",
                "lookdev/integrated_bay/soldier_poser.gd",
                "game/src/rules/ww1_action_timeline.gd",
            ],
            "external_sources_downloaded": [],
            "lower_body_base_clips": {
                "rifle_aim_walk": "walk_fwd",
                "rifle_aim_walk_g98": "walk_fwd",
                "rifle_aim_jog": "jog_fwd",
                "rifle_aim_jog_g98": "jog_fwd",
                "rifle_death_fall": "death_front",
                "rifle_death_fall_g98": "death_front",
            },
            "license": LICENSE,
        },
        "files": files_for_manifest,
    }
    # Provisional provenance content to get its hash recorded in manifest.
    def render_provenance(files_in: List[Dict]) -> str:
        lines = list(provenance_lines)
        for item in files_in:
            lines.append(f"| `{item['file']}` | {item['role']} | {item['bytes']} | `{item['sha256']}` |")
        lines += [
            "",
            "## Clip inventory",
            "",
            "| Clip | Weapon | Duration | Loop | Keys | Priority | Group | Events |",
            "|---|---|---:|---|---:|---|---|---|",
        ]
        lines += clip_rows
        lines += [
            "",
            "## Event and part schedule contract",
            "",
            "- Animation clips key 53 bone rotations (`Armature/Skeleton3D:<bone>`), the pelvis position, and two `WeaponAttach` tracks (position + rotation in character root space): 56 tracks/clip at 30 fps, no scale tracks.",
            "- Canonical gameplay events and moving-part tracks live in `rifle_combat_manifest.json` under `clips.<name>.events` / `part_tracks` (sampled from `WW1ActionTimeline`); matching unique Animation markers are also stored inside the library.",
            "- `part_contract` defines the weapon-local axes/signs for `Bolt` lift/travel, `Trigger` pull, SMLE `Magazine` drop/fresh prop, G98 `Clip` prop and muzzle/ejection sockets.",
            "- Commands: see `docs/lookdev/RIFLE_COMBAT_ANIMATIONS.md`.",
            "",
            "## Honest gaps",
            "",
        ]
        for gap in gaps:
            lines.append(f"- {gap}")
        lines.append("")
        return "\n".join(lines)

    # Provenance lists the library + license rows; its own hash is recorded in manifest files[].
    prov_text = render_provenance([files_for_manifest[0], files_for_manifest[1]])
    prov_path.write_text(prov_text, encoding="utf-8", newline="\n")
    files_for_manifest[2]["bytes"] = prov_path.stat().st_size
    files_for_manifest[2]["sha256"] = sha256_file(prov_path)
    manifest["files"] = files_for_manifest
    # Sanity: manifest clip count matches library clip order.
    if len(manifest["clips"]) != len(order):
        raise ValueError("clip count mismatch")
    return manifest


def main(argv: List[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--src", required=True)
    parser.add_argument("--library", required=True)
    parser.add_argument("--out-dir", required=True)
    args = parser.parse_args(argv)
    src = json.loads(Path(args.src).read_text(encoding="utf-8"))
    library = Path(args.library)
    out_dir = Path(args.out_dir)
    manifest = build_manifest(src, library, out_dir)
    manifest_path = out_dir / "rifle_combat_manifest.json"
    manifest_path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8", newline="\n")
    print(
        "RIFLE_MANIFEST_WRITTEN %s clips=%d library_bytes=%d sha256=%s"
        % (manifest_path, manifest["library"]["clip_count"], manifest["library"]["bytes"], manifest["library"]["sha256"])
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
