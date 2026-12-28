"""Generate the WW1 character finger-grip + weapon-fit library (stdlib only).

Writes ``game/assets/ww1/characters/grip_poses.json`` with two complementary
layers:

1. ``poses`` - named finger delta presets for all 30 MPFB ``game_engine``
   finger bones (``thumb/index/middle/ring/pinky_01..03_l/r``). Each entry
   stores a rest-local delta rotation per bone relative to the bone rest pose:
   ``pose_local_quat = rest_local_quat * delta_quat``. ``euler_deg`` is XYZ
   order matching Blender ``Euler((x, y, z), 'XYZ')``; ``quat_xyzw`` is
   authoritative.
2. ``weapon_fit`` - per-weapon, per-hand grip solves against the committed
   weapon LOD0 collision meshes. Each ``{weapon_id}.{right|left}`` entry stores
   the hand bone origin ``wrist_pos_m`` and hand bone orientation
   ``hand_rot_quat_xyzw`` in weapon-local glTF coordinates (X right, Y up,
   Z back, metres) plus the name of the pre-solved finger ``pose``. Runtime
   posers place the wrist with IK and set the hand global rotation (do not use
   the legacy hand-direction hint), then apply the referenced pose deltas:

   ``wrist_model = xf * wrist_pos_m``
   ``hand_global_rot_model = xf.basis.get_rotation_quaternion() * hand_rot_quat_xyzw``

   See ``lookdev/integrated_bay/soldier_poser.gd`` (``ik_arm_transform`` /
   ``apply_weapon_fit_arm``).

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
FINGER_TABLE_ORDER = ("index", "middle", "ring", "pinky", "thumb")
SEGMENTS = ("01", "02", "03")
SIDES = ("l", "r")
BONE_ORDER = [f"{f}_{s}_{side}" for side in SIDES for f in ("index", "middle", "pinky", "ring", "thumb") for s in SEGMENTS]


def euler_xyz_to_quat(deg: Tuple[float, float, float]) -> Tuple[float, float, float, float]:
    """Blender XYZ Euler (Rz*Ry*Rx) -> quaternion (x, y, z, w)."""
    rx, ry, rz = (math.radians(a) * 0.5 for a in deg)
    cx, sx = math.cos(rx), math.sin(rx)
    cy, sy = math.cos(ry), math.sin(ry)
    cz, sz = math.cos(rz), math.sin(rz)
    qx = sx * cy * cz - cx * sy * sz
    qy = cx * sy * cz + sx * cy * sz
    qz = cx * cy * sz - sx * sy * cz
    qw = cx * cy * cz + sx * sy * sz
    return (round(qx, 6), round(qy, 6), round(qz, 6), round(qw, 6))


def _neutral() -> Dict[str, List[float]]:
    return {b: [0.0, 0.0, 0.0] for b in BONE_ORDER}


def _side_pose(side: str, table: Dict[str, List[Tuple[float, float, float]]]) -> Dict[str, List[float]]:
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
# Weapon-local grip solves (offline Adam + coordinate polish against the
# committed SMLE / G98 LOD0 meshes in weapon-local glTF coordinates).
# Canonical pairing: SMLE solved with the British hand mesh, G98 with the
# German hand mesh. Per finger: [(seg01 rx,ry,rz), (seg02...), (seg03...)]
# rest-local XYZ Euler degrees; angles are rounded to 0.01 degree.
# wrist_pos_m is the hand bone head; hand_rot_quat_xyzw is the hand bone
# global orientation (x, y, z, w) in weapon-local glTF Y-up space.
# ---------------------------------------------------------------------------
FITTED_HANDS: Dict[str, Dict[str, Dict[str, object]]] = {
    "smle_no1_mk3": {
        "right": {
            "pose": "rifle_right_grip_smle",
            "wrist_pos_m": [0.0357, 0.02732, 0.10382],
            "hand_rot_quat_xyzw": [-0.914198, -0.061484, 0.348252, 0.197944],
            "bones": {
                "index": [(0, 0, -62.31), (0, 0, 0), (0, 0, 0)],
                "middle": [(61.03, 0, -7.19), (36.21, 0, 0), (36.37, 0, 0)],
                "ring": [(55.41, 0, -21.16), (29.18, 0, 0), (36.34, 0, 0)],
                "pinky": [(29.32, 0, 20.47), (27.19, 0, 0), (31.71, 0, 0)],
                "thumb": [(26.42, -5.94, 41.32), (47.16, 78.05, 33.49), (50.96, -42.21, 45.41)],
            },
            "diag": {"cost": 1900.1, "pen_min_mm": -2.1, "pen_below_3": 0},
        },
        "left": {
            "pose": "rifle_left_support_smle",
            "wrist_pos_m": [-0.07327, -0.0312, -0.27919],
            "hand_rot_quat_xyzw": [-0.757239, -0.516325, -0.240074, 0.319942],
            "bones": {
                "index": [(56.35, 0, -17.64), (32.9, 0, 0), (15.27, 0, 0)],
                "middle": [(58.37, 0, 22.7), (35.1, 0, 0), (19.27, 0, 0)],
                "ring": [(56.61, 0, 20.29), (32.33, 0, 0), (8.82, 0, 0)],
                "pinky": [(49.94, 0, 10.13), (21.28, 0, 0), (16.34, 0, 0)],
                "thumb": [(22.34, 22.14, -77.07), (75.95, 14.88, -97.4), (9.21, -12.52, 11.68)],
            },
            "diag": {"cost": 2637.1, "pen_min_mm": -3.1, "pen_below_3": 1},
        },
    },
    "gewehr_98": {
        "right": {
            "pose": "rifle_right_grip_g98",
            "wrist_pos_m": [0.03774, 0.02557, 0.10119],
            "hand_rot_quat_xyzw": [-0.914754, -0.034756, 0.354549, 0.190558],
            "bones": {
                "index": [(0, 0, -58.9), (0, 0, 0), (0, 0, 0)],
                "middle": [(64.94, 0, -12.92), (28.62, 0, 0), (43.88, 0, 0)],
                "ring": [(56.43, 0, -28.08), (23.14, 0, 0), (44.63, 0, 0)],
                "pinky": [(33.09, 0, 4.05), (16.38, 0, 0), (43.14, 0, 0)],
                "thumb": [(23.86, -6.78, 43.72), (50.64, 81.89, 30.03), (48.66, -42.51, 53.02)],
            },
            "diag": {"cost": 1386.5, "pen_min_mm": -1.8, "pen_below_3": 0},
        },
        "left": {
            "pose": "rifle_left_support_g98",
            "wrist_pos_m": [-0.07518, -0.02904, -0.18232],
            "hand_rot_quat_xyzw": [-0.771603, -0.501522, -0.251079, 0.300106],
            "bones": {
                "index": [(58.83, 0, -17.82), (28.24, 0, 0), (11.21, 0, 0)],
                "middle": [(56.28, 0, 16.78), (35.65, 0, 0), (10.4, 0, 0)],
                "ring": [(54.92, 0, 19.4), (31.17, 0, 0), (8.45, 0, 0)],
                "pinky": [(43.16, 0, 11.11), (23.86, 0, 0), (21.12, 0, 0)],
                "thumb": [(-6.13, 23.26, -31.53), (68.74, -14.23, -50.94), (42.89, 3.54, -49.57)],
            },
            "diag": {"cost": 2034.1, "pen_min_mm": -2.2, "pen_below_3": 0},
        },
    },
}


# ---------------------------------------------------------------------------
# Hand-authored secondary pose tables (not weapon-locked): each finger maps to
# [seg01, seg02, seg03] XYZ Euler degrees. +X curls toward the palm.
# ---------------------------------------------------------------------------

RELAXED_HAND = {
    "index": [(16.0, 0.0, 3.0), (24.0, 0.0, 0.0), (16.0, 0.0, 0.0)],
    "middle": [(20.0, 0.0, 0.0), (28.0, 0.0, 0.0), (18.0, 0.0, 0.0)],
    "ring": [(24.0, 0.0, -3.0), (32.0, 0.0, 0.0), (20.0, 0.0, 0.0)],
    "pinky": [(28.0, 0.0, -6.0), (34.0, 0.0, 0.0), (22.0, 0.0, 0.0)],
    "thumb": [(2.0, 12.0, -10.0), (8.0, 4.0, -6.0), (6.0, 0.0, -4.0)],
}

CRATE_REST_HAND = {
    "index": [(3.0, 0.0, 6.0), (5.0, 0.0, 0.0), (4.0, 0.0, 0.0)],
    "middle": [(2.0, 0.0, 0.0), (4.0, 0.0, 0.0), (3.0, 0.0, 0.0)],
    "ring": [(3.0, 0.0, -5.0), (5.0, 0.0, 0.0), (4.0, 0.0, 0.0)],
    "pinky": [(4.0, 0.0, -9.0), (6.0, 0.0, 0.0), (4.0, 0.0, 0.0)],
    "thumb": [(0.0, 16.0, -18.0), (4.0, 8.0, -8.0), (3.0, 0.0, -5.0)],
}

MILLS_HOLD_R = {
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


def _fit_table(entry: Dict[str, object]) -> Dict[str, List[Tuple[float, float, float]]]:
    bones = entry["bones"]
    out: Dict[str, List[Tuple[float, float, float]]] = {}
    for finger in FINGER_TABLE_ORDER:
        segs = bones[finger]  # type: ignore[index]
        out[finger] = [(float(s[0]), float(s[1]), float(s[2])) for s in segs]
    return out


def _pose_out(label: str, description: str, hand: str, bones: Dict[str, List[float]], extra: Dict[str, object] | None = None) -> dict:
    bones_out = {}
    for bone in BONE_ORDER:
        euler = bones[bone]
        bones_out[bone] = {
            "euler_deg": [round(v, 2) for v in euler],
            "quat_xyzw": list(euler_xyz_to_quat(tuple(euler))),
        }
    out = {
        "label": label,
        "description": description,
        "hand": hand,
        "wrist_deg": [0.0, 0.0, 0.0],
        "bones": bones_out,
    }
    if extra:
        out.update(extra)
    return out


def build_document() -> dict:
    neutral = _neutral()
    tables: Dict[str, Dict[str, Dict[str, List[Tuple[float, float, float]]]]] = {}
    for wid, sides in FITTED_HANDS.items():
        tables[wid] = {side: _fit_table(entry) for side, entry in sides.items()}
    poses = {}
    for wid, sides in FITTED_HANDS.items():
        code = "smle" if wid == "smle_no1_mk3" else "g98"
        wlabel = "SMLE No.1 Mk III" if wid == "smle_no1_mk3" else "Gewehr 98"
        r = sides["right"]
        l = sides["left"]
        poses[f"rifle_right_grip_{code}"] = _pose_out(
            f"{wlabel} right-hand trigger grip",
            f"Weapon-fit solve: palm on the stock wrist, middle/ring/pinky wrapped under/around, index pad on the trigger, thumb over the wrist. Use with weapon_fit.{wid}.right.",
            "r", _merge(neutral, _side_pose("r", tables[wid]["right"])),
            {"fit_weapon": wid, "fit_side": "right", "fit_diagnostics": r.get("diag", {})},
        )
        poses[f"rifle_left_support_{code}"] = _pose_out(
            f"{wlabel} left-hand fore-end support grip",
            f"Weapon-fit solve: palm cupped under the fore-end ahead of the magazine, fingers wrapped up the right side, thumb on the left side. Use with weapon_fit.{wid}.left.",
            "l", _merge(neutral, _side_pose("l", tables[wid]["left"])),
            {"fit_weapon": wid, "fit_side": "left", "fit_diagnostics": l.get("diag", {})},
        )
    smle_t = tables["smle_no1_mk3"]
    g98_t = tables["gewehr_98"]
    poses["rifle_right_grip"] = _pose_out(
        "Rifle trigger-hand grip (legacy alias of rifle_right_grip_smle)",
        "Legacy alias kept for callers that apply a generic right-hand preset; prefer weapon_fit + rifle_right_grip_<weapon>.",
        "r", _merge(neutral, _side_pose("r", smle_t["right"])),
    )
    poses["rifle_left_support"] = _pose_out(
        "Rifle fore-end support hand (legacy alias of rifle_left_support_smle)",
        "Legacy alias kept for callers that apply a generic left-hand preset; prefer weapon_fit + rifle_left_support_<weapon>.",
        "l", _merge(neutral, _side_pose("l", smle_t["left"])),
    )
    poses["relaxed"] = _pose_out(
        "Relaxed hand at the side / high port",
        "Both hands: light natural finger curl with a relaxed thumb.",
        "both", _merge(_side_pose("l", RELAXED_HAND), _side_pose("r", RELAXED_HAND)),
    )
    poses["crate_rest"] = _pose_out(
        "Palm resting flat on a crate / sandbag",
        "Both hands: flat palm with slight splay and an open thumb for leaning on a crate lid or parapet.",
        "both", _merge(_side_pose("l", CRATE_REST_HAND), _side_pose("r", CRATE_REST_HAND)),
    )
    poses["mills_hold"] = _pose_out(
        "Mills No.5 two-hand hold",
        "Right hand wraps the bomb body with index on the lever; left hand cups the base/body.",
        "both", _merge(_side_pose("l", MILLS_HOLD_L), _side_pose("r", MILLS_HOLD_R)),
    )
    poses["fp_rifle_grip"] = _pose_out(
        "First-person SMLE two-hand grip",
        "Combined SMLE weapon-fit right trigger grip + left fore-end support grip for the dedicated FP arms rig.",
        "both", _merge(_side_pose("l", smle_t["left"]), _side_pose("r", smle_t["right"])),
        {"fit_weapon": "smle_no1_mk3"},
    )
    poses["fp_rifle_grip_g98"] = _pose_out(
        "First-person Gewehr 98 two-hand grip",
        "Combined Gewehr 98 weapon-fit right trigger grip + left fore-end support grip for the dedicated FP arms rig.",
        "both", _merge(_side_pose("l", g98_t["left"]), _side_pose("r", g98_t["right"])),
        {"fit_weapon": "gewehr_98"},
    )
    weapon_fit = {}
    for wid, sides in FITTED_HANDS.items():
        weapon_fit[wid] = {}
        for side_key in ("right", "left"):
            entry = sides[side_key]
            weapon_fit[wid][side_key] = {
                "pose": entry["pose"],
                "wrist_pos_m": [round(float(v), 5) for v in entry["wrist_pos_m"]],  # type: ignore[union-attr]
                "hand_rot_quat_xyzw": [round(float(v), 6) for v in entry["hand_rot_quat_xyzw"]],  # type: ignore[union-attr]
                "diagnostics": entry.get("diag", {}),
            }
    return {
        "schema": "janus-ww1-character-grips-v1",
        "version": 2,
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
            "wrist": "optional wrist_deg is a hand-local delta applied after the hand is posed by IK: hand_global_quat = hand_global_quat * euler_quat(wrist_deg); fitted poses keep wrist_deg = [0,0,0]",
            "weapon_fit": "per-weapon, per-hand solve in weapon-local glTF coordinates (X right, Y up, Z back, metres): wrist_pos_m is the hand bone head and hand_rot_quat_xyzw is the hand bone global orientation (x,y,z,w). For weapon transform xf in skeleton model space: wrist_model = xf * wrist_pos_m; hand_global_rot_model = xf.basis.get_rotation_quaternion() * hand_rot_quat_xyzw; then apply the referenced pose's finger deltas.",
            "godot_apply": "soldier_poser.gd: poser.apply_weapon_fit_arm(grip_doc, weapon_id, side, xf, pole) (uses ik_arm_transform + apply_grip_pose) then solve_fk(); generic finger presets use apply_grip_pose() after solve_fk()/ik_arm()",
            "blender_apply": "pose_bone.rotation_mode = 'QUATERNION'; pose_bone.rotation_quaternion = Quaternion((w, x, y, z)) from quat_xyzw",
        },
        "poses": poses,
        "weapon_fit": weapon_fit,
    }


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=str(Path(__file__).resolve().parents[2] / "game" / "assets" / "ww1" / "characters" / "grip_poses.json"))
    args = ap.parse_args()
    doc = build_document()
    out = Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(doc, indent=2) + "\n", encoding="utf-8", newline="\n")
    print(f"wrote {out} with {len(doc['poses'])} poses x {len(BONE_ORDER)} finger bones, {len(doc['weapon_fit'])} weapon fits")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
