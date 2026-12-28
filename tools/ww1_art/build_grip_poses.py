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
            "wrist_pos_m": [0.03366, 0.03006, 0.09471],
            "hand_rot_quat_xyzw": [-0.918333, -0.040417, 0.358652, 0.162483],
            "bones": {
                "index": [(0, 0, -67.25), (0, 0, 0), (0, 0, 0)],
                "middle": [(66.57, 0, 26.72), (29.61, 0, 0), (54.97, 0, 0)],
                "ring": [(52.79, 0, 23.72), (34.55, 0, 0), (41.18, 0, 0)],
                "pinky": [(27.07, 0, 17.04), (17.96, 0, 0), (52.76, 0, 0)],
                "thumb": [(26.72, -12.43, 45.69), (34.27, 62.84, 4.68), (59.46, -37.09, 23.91)],
            },
            "diag": {"cost": 1049.6, "pen_min_mm": -3.6, "pen_below_3": 1},
        },
        "left": {
            "pose": "rifle_left_support_smle",
            "wrist_pos_m": [-0.0721, -0.02799, -0.28349],
            "hand_rot_quat_xyzw": [-0.754125, -0.539344, -0.246475, 0.282231],
            "bones": {
                "index": [(61.5, 0, -31.51), (31.86, 0, 0), (13.92, 0, 0)],
                "middle": [(62.78, 0, -31.51), (38.01, 0, 0), (27, 0, 0)],
                "ring": [(57.49, 0, -31.51), (33.12, 0, 0), (19.83, 0, 0)],
                "pinky": [(40.63, 0, 11.97), (39.87, 0, 0), (7.06, 0, 0)],
                "thumb": [(9.42, 19.93, -41.22), (56.96, -6.86, 5.34), (34.5, -9.82, 8.78)],
            },
            "diag": {"cost": 1441.9, "pen_min_mm": -4.7, "pen_below_3": 2},
        },
    },
    "gewehr_98": {
        "right": {
            "pose": "rifle_right_grip_g98",
            "wrist_pos_m": [0.03705, 0.02516, 0.09763],
            "hand_rot_quat_xyzw": [-0.915788, -0.022071, 0.3583, 0.180181],
            "bones": {
                "index": [(0, 0, -63.03), (0, 0, 0), (0, 0, 0)],
                "middle": [(69.18, 0, 24.98), (26.67, 0, 0), (53.06, 0, 0)],
                "ring": [(58.72, 0, -31.51), (30.05, 0, 0), (33.35, 0, 0)],
                "pinky": [(9.28, 0, 10.78), (88.45, 0, 0), (77.35, 0, 0)],
                "thumb": [(27.51, -3.4, 57.09), (40.52, 78.17, -0.07), (44.88, -27.55, 42.2)],
            },
            "diag": {"cost": 1536.5, "pen_min_mm": -3.9, "pen_below_3": 2},
        },
        "left": {
            "pose": "rifle_left_support_g98",
            "wrist_pos_m": [-0.07274, -0.02663, -0.18109],
            "hand_rot_quat_xyzw": [-0.77603, -0.512538, -0.246683, 0.272451],
            "bones": {
                "index": [(63.02, 0, -31.51), (28.53, 0, 0), (9.11, 0, 0)],
                "middle": [(59.52, 0, -31.51), (39.21, 0, 0), (9.14, 0, 0)],
                "ring": [(60.37, 0, -31.51), (27.67, 0, 0), (13.11, 0, 0)],
                "pinky": [(39.78, 0, 3.58), (37.45, 0, 0), (11.8, 0, 0)],
                "thumb": [(-9.96, 56.42, -23.27), (0.69, -61.17, -24.27), (30.92, -48.39, 9.05)],
            },
            "diag": {"cost": 1416.5, "pen_min_mm": -5.0, "pen_below_3": 2},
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
