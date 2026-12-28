"""Generate the WW1 character finger-grip preset library (deterministic, stdlib only).

Writes ``game/assets/ww1/characters/grip_poses.json``: for each named pose it
stores a delta rotation for all 30 MPFB ``game_engine`` finger bones (and an
optional wrist delta) so runtime posers can curl hands into a rifle trigger
grip, fore-end support, relaxed/crate-rest hand or Mills bomb hold without
re-solving IK for every finger.

Conventions
-----------
* Bone names are the MPFB2 ``game_engine`` rig names
  (``thumb/index/middle/ring/pinky_01..03_l/r``).
* Each ``bones[bone]`` entry stores a delta rotation relative to the bone's
  rest pose, expressed in the bone's rest-local axes:
  ``pose_local_quat = rest_local_quat * delta_quat``
  (Blender: ``pose_bone.rotation_quaternion = delta_quat_wxyz``).
* ``euler_deg`` is XYZ order matching Blender ``Euler((x, y, z), 'XYZ')``
  (``Rz * Ry * Rx``); ``quat_xyzw`` is authoritative and stored alongside it.
* Local +X is the curl axis for every finger (rotating +X curls the finger
  toward the palm for both hands).
* Optional ``wrist_deg`` is a delta applied on the already IK-posed hand bone
  in hand-local axes (``hand_global_quat = hand_global_quat * wrist_delta``).

Usage:
  python tools/ww1_art/build_grip_poses.py --out game/assets/ww1/characters/grip_poses.json
"""
from __future__ import annotations

import argparse
import json
import math
from pathlib import Path
from typing import Dict, List, Tuple

FINGERS = ("thumb", "index", "middle", "ring", "pinky")
SEGMENTS = ("01", "02", "03")
SIDES = ("l", "r")
BONE_ORDER = [f"{f}_{s}_{side}" for side in SIDES for f in ("index", "middle", "pinky", "ring", "thumb") for s in SEGMENTS]


def euler_xyz_to_quat(deg: Tuple[float, float, float]) -> Tuple[float, float, float, float]:
    """Blender XYZ Euler (Rz*Ry*Rx) -> quaternion (x, y, z, w)."""
    rx, ry, rz = (math.radians(a) * 0.5 for a in deg)
    cx, sx = math.cos(rx), math.sin(rx)
    cy, sy = math.cos(ry), math.sin(ry)
    cz, sz = math.cos(rz), math.sin(rz)
    # q = qz * qy * qx
    qx = sx * cy * cz - cx * sy * sz
    qy = cx * sy * cz + sx * cy * sz
    qz = cx * cy * sz - sx * sy * cz
    qw = cx * cy * cz + sx * sy * sz
    return (round(qx, 6), round(qy, 6), round(qz, 6), round(qw, 6))


def _neutral() -> Dict[str, List[float]]:
    return {b: [0.0, 0.0, 0.0] for b in BONE_ORDER}


def _side_pose(side: str, table: Dict[str, Tuple[float, float, float]]) -> Dict[str, List[float]]:
    out = _neutral()
    for finger, segs in table.items():
        for si, seg in enumerate(SEGMENTS):
            out[f"{finger}_{seg}_{side}"] = [float(v) for v in segs[si]]
    return out


def _merge(*tables: Dict[str, List[float]]) -> Dict[str, List[float]]:
    out: Dict[str, List[float]] = {}
    for t in tables:
        out.update(t)
    return out


# ---------------------------------------------------------------------------
# Pose tables: each finger maps to [seg01, seg02, seg03] XYZ Euler degrees.
# +X curls the finger toward the palm; Y/Z add splay / thumb opposition.
# ---------------------------------------------------------------------------

RIGHT_RIFLE_GRIP = {
    # Trigger finger lies along the stock wrist and rests on the trigger blade.
    "index": [(19.0, 0.0, -4.0), (31.0, 0.0, -2.0), (21.0, 0.0, 0.0)],
    # Middle/ring/pinky wrap the narrow small of the stock.
    "middle": [(52.0, 0.0, 3.0), (74.0, 0.0, 0.0), (48.0, 0.0, 0.0)],
    "ring": [(56.0, 0.0, -1.0), (82.0, 0.0, 0.0), (54.0, 0.0, 0.0)],
    "pinky": [(60.0, 0.0, -5.0), (84.0, 0.0, 0.0), (52.0, 0.0, 0.0)],
    # Thumb curls down over the top/left of the stock wrist.
    "thumb": [(34.0, -4.0, 0.0), (24.0, 0.0, 0.0), (16.0, 0.0, 0.0)],
}

LEFT_RIFLE_SUPPORT = {
    # Cupped support hand under the fore-end: fingers curl up around the far side.
    "index": [(24.0, 0.0, 4.0), (38.0, 0.0, 0.0), (26.0, 0.0, 0.0)],
    "middle": [(34.0, 0.0, 1.0), (50.0, 0.0, 0.0), (32.0, 0.0, 0.0)],
    "ring": [(40.0, 0.0, -2.0), (56.0, 0.0, 0.0), (34.0, 0.0, 0.0)],
    "pinky": [(46.0, 0.0, -5.0), (60.0, 0.0, 0.0), (36.0, 0.0, 0.0)],
    # Thumb wraps up the near (left) side of the fore-end.
    "thumb": [(6.0, 30.0, -20.0), (14.0, 12.0, -12.0), (10.0, 0.0, -8.0)],
}

RELAXED_HAND = {
    "index": [(16.0, 0.0, 3.0), (24.0, 0.0, 0.0), (16.0, 0.0, 0.0)],
    "middle": [(20.0, 0.0, 0.0), (28.0, 0.0, 0.0), (18.0, 0.0, 0.0)],
    "ring": [(24.0, 0.0, -3.0), (32.0, 0.0, 0.0), (20.0, 0.0, 0.0)],
    "pinky": [(28.0, 0.0, -6.0), (34.0, 0.0, 0.0), (22.0, 0.0, 0.0)],
    "thumb": [(2.0, 12.0, -10.0), (8.0, 4.0, -6.0), (6.0, 0.0, -4.0)],
}

CRATE_REST_HAND = {
    # Flat palm resting on a crate lid / sandbag, fingers slightly splayed.
    "index": [(3.0, 0.0, 6.0), (5.0, 0.0, 0.0), (4.0, 0.0, 0.0)],
    "middle": [(2.0, 0.0, 0.0), (4.0, 0.0, 0.0), (3.0, 0.0, 0.0)],
    "ring": [(3.0, 0.0, -5.0), (5.0, 0.0, 0.0), (4.0, 0.0, 0.0)],
    "pinky": [(4.0, 0.0, -9.0), (6.0, 0.0, 0.0), (4.0, 0.0, 0.0)],
    "thumb": [(0.0, 16.0, -18.0), (4.0, 8.0, -8.0), (3.0, 0.0, -5.0)],
}

MILLS_HOLD_R = {
    # Right hand wrapped around the Mills No.5 body, trigger finger on the lever.
    "index": [(38.0, 0.0, -2.0), (52.0, 0.0, 0.0), (34.0, 0.0, 0.0)],
    "middle": [(44.0, 0.0, 1.0), (62.0, 0.0, 0.0), (40.0, 0.0, 0.0)],
    "ring": [(48.0, 0.0, -1.0), (66.0, 0.0, 0.0), (42.0, 0.0, 0.0)],
    "pinky": [(50.0, 0.0, -4.0), (66.0, 0.0, 0.0), (40.0, 0.0, 0.0)],
    "thumb": [(26.0, -6.0, 0.0), (18.0, 0.0, 0.0), (14.0, 0.0, 0.0)],
}

MILLS_HOLD_L = {
    "index": [(30.0, 0.0, 3.0), (44.0, 0.0, 0.0), (28.0, 0.0, 0.0)],
    "middle": [(38.0, 0.0, 0.0), (52.0, 0.0, 0.0), (34.0, 0.0, 0.0)],
    "ring": [(44.0, 0.0, -2.0), (58.0, 0.0, 0.0), (36.0, 0.0, 0.0)],
    "pinky": [(48.0, 0.0, -5.0), (60.0, 0.0, 0.0), (38.0, 0.0, 0.0)],
    "thumb": [(6.0, 26.0, -18.0), (14.0, 10.0, -10.0), (10.0, 0.0, -6.0)],
}


def build_document() -> dict:
    neutral = _neutral()
    poses_raw = {
        "rifle_right_grip": {
            "label": "Rifle trigger-hand grip (SMLE / Gewehr 98)",
            "description": "Right hand: index finger rests on the trigger, middle/ring/pinky wrap the stock wrist, thumb closes over the wrist.",
            "hand": "r",
            "bones": _merge(neutral, _side_pose("r", RIGHT_RIFLE_GRIP)),
            "wrist_deg": [0.0, 0.0, 0.0],
        },
        "rifle_left_support": {
            "label": "Rifle fore-end support hand (cupped)",
            "description": "Left hand: cupped under the fore-end, fingers curl up the far side, thumb closes on the near side.",
            "hand": "l",
            "bones": _merge(neutral, _side_pose("l", LEFT_RIFLE_SUPPORT)),
            "wrist_deg": [0.0, 0.0, 0.0],
        },
        "relaxed": {
            "label": "Relaxed hand at the side / high port",
            "description": "Both hands: light natural finger curl with a relaxed thumb.",
            "hand": "both",
            "bones": _merge(_side_pose("l", RELAXED_HAND), _side_pose("r", RELAXED_HAND)),
            "wrist_deg": [0.0, 0.0, 0.0],
        },
        "crate_rest": {
            "label": "Palm resting flat on a crate / sandbag",
            "description": "Both hands: flat palm with slight splay and an open thumb for leaning on a crate lid or parapet.",
            "hand": "both",
            "bones": _merge(_side_pose("l", CRATE_REST_HAND), _side_pose("r", CRATE_REST_HAND)),
            "wrist_deg": [0.0, 0.0, 0.0],
        },
        "mills_hold": {
            "label": "Mills No.5 two-hand hold",
            "description": "Right hand wraps the bomb body with index on the lever; left hand cups the base/body.",
            "hand": "both",
            "bones": _merge(_side_pose("l", MILLS_HOLD_L), _side_pose("r", MILLS_HOLD_R)),
            "wrist_deg": [0.0, 0.0, 0.0],
        },
        "fp_rifle_grip": {
            "label": "First-person SMLE/G98 two-hand grip",
            "description": "Combined right-hand trigger grip + left-hand fore-end support for the dedicated FP arms rig.",
            "hand": "both",
            "bones": _merge(_side_pose("l", LEFT_RIFLE_SUPPORT), _side_pose("r", RIGHT_RIFLE_GRIP)),
            "wrist_deg": [0.0, 0.0, 0.0],
        },
    }
    poses = {}
    for name, raw in poses_raw.items():
        bones_out = {}
        for bone in BONE_ORDER:
            euler = raw["bones"][bone]
            bones_out[bone] = {
                "euler_deg": [round(v, 2) for v in euler],
                "quat_xyzw": list(euler_xyz_to_quat(tuple(euler))),
            }
        poses[name] = {
            "label": raw["label"],
            "description": raw["description"],
            "hand": raw["hand"],
            "wrist_deg": raw["wrist_deg"],
            "bones": bones_out,
        }
    return {
        "schema": "janus-ww1-character-grips-v1",
        "version": 1,
        "rig": {
            "preset": "MPFB2 game_engine",
            "bone_count": 53,
            "finger_bone_count": 30,
            "finger_bone_names": BONE_ORDER,
        },
        "conventions": {
            "delta_space": "bone rest-local axes: pose_local_quat = rest_local_quat * delta_quat",
            "euler_order": "XYZ (Rz*Ry*Rx), matching Blender Euler('XYZ'); quat_xyzw is authoritative",
            "quat_layout": "[x, y, z, w]",
            "curl_axis": "local +X for every finger bone curls toward the palm on both hands",
            "wrist": "optional wrist_deg is a hand-local delta applied after the hand is posed by IK: hand_global_quat = hand_global_quat * euler_quat(wrist_deg)",
            "godot_apply": "soldier_poser.gd applies a pose after solve_fk()/ik_arm(): set _override_rot[i] = parent_global * (rest_local_rot[i] * delta_quat) for each listed finger bone, then call solve_fk()",
            "blender_apply": "pose_bone.rotation_mode = 'QUATERNION'; pose_bone.rotation_quaternion = Quaternion((w, x, y, z)) from quat_xyzw",
        },
        "poses": poses,
    }


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=str(Path(__file__).resolve().parents[2] / "game" / "assets" / "ww1" / "characters" / "grip_poses.json"))
    args = ap.parse_args()
    doc = build_document()
    out = Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(doc, indent=2) + "\n", encoding="utf-8", newline="\n")
    print(f"wrote {out} with {len(doc['poses'])} poses x {len(BONE_ORDER)} finger bones")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
