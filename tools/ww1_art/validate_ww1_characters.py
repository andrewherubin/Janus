"""Validate the WW1 look-dev character GLBs against docs/design/ww1_standards.json.

Pure Python stdlib (no Blender / Godot needed). Parses embedded GLB JSON/BIN
chunks, checks triangles, material slots, skeleton/finger bones, 4-weight
influence cap, embedded texture dimensions, manifest/provenance files and LOD
budget compliance.

Usage:
  python tools/ww1_art/validate_ww1_characters.py --dir game/assets/ww1/characters
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import struct
import sys
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

REPO_ROOT = Path(__file__).resolve().parents[2]
STANDARDS_PATH = REPO_ROOT / "docs" / "design" / "ww1_standards.json"

COMP_TYPES = {5120: ("b", 1), 5121: ("B", 1), 5122: ("h", 2), 5123: ("H", 2), 5125: ("I", 4), 5126: ("f", 4)}
TYPE_COUNTS = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


@dataclass
class GlbInfo:
    path: str
    bytes: int = 0
    triangles: int = 0
    vertices: int = 0
    surfaces: int = 0
    materials: List[str] = field(default_factory=list)
    bones: int = 0
    finger_bones: int = 0
    images: List[dict] = field(default_factory=list)
    max_influences: int = 0
    unweighted_vertices: int = 0
    has_joints: bool = False
    skinned: bool = False


def read_glb(path: str) -> Tuple[dict, bytes]:
    with open(path, "rb") as f:
        data = f.read()
    magic, version, length = struct.unpack("<3I", data[:12])
    if magic != 0x46546C67:
        raise ValueError("not a GLB")
    offset = 12
    gltf: dict = {}
    bin_chunk = b""
    while offset < length:
        clen, ctype = struct.unpack("<2I", data[offset : offset + 8])
        payload = data[offset + 8 : offset + 8 + clen]
        if ctype == 0x4E4F534A:
            gltf = json.loads(payload.decode("utf-8"))
        elif ctype == 0x004E4942:
            bin_chunk = payload
        offset += 8 + clen
    return gltf, bin_chunk


def accessor_values(gltf: dict, binary: bytes, acc_index: int) -> List[Tuple[float, ...]]:
    acc = gltf["accessors"][acc_index]
    bv = gltf["bufferViews"][acc["bufferView"]]
    fmt, size = COMP_TYPES[acc["componentType"]]
    ncomp = TYPE_COUNTS[acc["type"]]
    count = acc["count"]
    stride = bv.get("byteStride", size * ncomp)
    base = bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
    out: List[Tuple[float, ...]] = []
    for i in range(count):
        off = base + i * stride
        vals = struct.unpack_from("<" + fmt * ncomp, binary, off)
        out.append(tuple(float(v) for v in vals))
    return out


def image_dimensions(data: bytes) -> Tuple[str, int, int]:
    if data[:8] == b"\x89PNG\r\n\x1a\n":
        w, h = struct.unpack(">II", data[16:24])
        return "png", w, h
    if data[:2] == b"\xff\xd8":
        i = 2
        n = len(data)
        while i + 9 < n:
            if data[i] != 0xFF:
                i += 1
                continue
            marker = data[i + 1]
            if marker in (0xC0, 0xC1, 0xC2, 0xC3, 0xC5, 0xC6, 0xC7, 0xC9, 0xCA, 0xCB, 0xCD, 0xCE, 0xCF):
                h, w = struct.unpack(">HH", data[i + 5 : i + 9])
                return "jpeg", w, h
            if marker in (0xD8, 0xD9) or 0xD0 <= marker <= 0xD7:
                i += 2
                continue
            seg_len = struct.unpack(">H", data[i + 2 : i + 4])[0]
            i += 2 + seg_len
    return "unknown", 0, 0


def inspect_glb(path: str) -> GlbInfo:
    gltf, binary = read_glb(path)
    info = GlbInfo(path=path, bytes=os.path.getsize(path))
    info.materials = [m.get("name", "") for m in gltf.get("materials", [])]
    # bones / fingers
    nodes = gltf.get("nodes", [])
    joint_indices = set()
    for skin in gltf.get("skins", []):
        for j in skin.get("joints", []):
            joint_indices.add(j)
    info.bones = len(joint_indices)
    for j in joint_indices:
        name = nodes[j].get("name", "") if j < len(nodes) else ""
        if name.startswith(("thumb_", "index_", "middle_", "ring_", "pinky_")):
            info.finger_bones += 1
    # meshes
    for mesh in gltf.get("meshes", []):
        for prim in mesh.get("primitives", []):
            info.surfaces += 1
            attrs = prim.get("attributes", {})
            pos_acc = attrs.get("POSITION")
            if pos_acc is not None:
                info.vertices += gltf["accessors"][pos_acc]["count"]
            if "indices" in prim:
                info.triangles += gltf["accessors"][prim["indices"]]["count"] // 3
            elif pos_acc is not None:
                info.triangles += gltf["accessors"][pos_acc]["count"] // 3
            if "JOINTS_0" in attrs and "WEIGHTS_0" in attrs:
                info.has_joints = True
                weights = accessor_values(gltf, binary, attrs["WEIGHTS_0"])
                joints = accessor_values(gltf, binary, attrs["JOINTS_0"])
                acc = gltf["accessors"][attrs["WEIGHTS_0"]]
                norm = 1.0
                if acc.get("normalized") and acc["componentType"] == 5121:
                    norm = 255.0
                elif acc.get("normalized") and acc["componentType"] == 5123:
                    norm = 65535.0
                max_inf = 0
                for w, j in zip(weights, joints):
                    active = sum(1 for wk, jk in zip(w, j) if wk > 0 and jk != 0 or wk > 0)
                    if active > max_inf:
                        max_inf = active
                    if abs(sum(w)) < 1e-6:
                        info.unweighted_vertices += 1
                info.max_influences = max(info.max_influences, max_inf)
    info.skinned = bool(gltf.get("skins")) and info.has_joints
    # images
    for img in gltf.get("images", []):
        bv_index = img.get("bufferView")
        if bv_index is None:
            continue
        bv = gltf["bufferViews"][bv_index]
        off = bv.get("byteOffset", 0)
        blob = binary[off : off + bv["byteLength"]]
        fmt, w, h = image_dimensions(blob)
        info.images.append({"name": img.get("name", ""), "format": fmt, "w": w, "h": h, "bytes": len(blob)})
    return info


def sha256_file(path: str) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def validate_faction(root: Path, faction: str, standards: dict, errors: List[str], report: dict) -> None:
    chars = standards["characters"]
    fdir = root / faction
    if not fdir.is_dir():
        errors.append(f"{faction}: missing folder {fdir}")
        return
    for req in ("manifest.json", "LICENSE.txt", "PROVENANCE.md"):
        if not (fdir / req).is_file():
            errors.append(f"{faction}: missing {req}")
    manifest_path = fdir / "manifest.json"
    manifest = json.loads(manifest_path.read_text(encoding="utf-8")) if manifest_path.is_file() else {}
    if manifest.get("schema") != "janus-ww1-character-lookdev-v1":
        errors.append(f"{faction}: manifest schema missing/unexpected")
    prov_path = fdir / "PROVENANCE.md"
    if prov_path.is_file():
        prov_txt = prov_path.read_text(encoding="utf-8")
        for needle in ("MPFB2 2.0.18", "CC0", "poly_wool_herringbone", "hessian_380", "brown_leather", "rusty_painted_metal", "green_metal_rust", "https://polyhaven.com/a/"):
            if needle not in prov_txt:
                errors.append(f"{faction}: PROVENANCE.md missing {needle}")
    lic_path = fdir / "LICENSE.txt"
    if lic_path.is_file() and "CC0" not in lic_path.read_text(encoding="utf-8"):
        errors.append(f"{faction}: LICENSE.txt does not mention CC0")
    specs = {
        "lod0": (chars["lod0_tris_target"][0], chars["lod0_tris_target"][1], chars["lod0_tris_hard_cap"], chars["material_slots_hard_max"], chars["material_slots_target_max"], chars["texture_max_px"]["lod0"]),
        "lod1": (chars["lod_tris"]["lod1"][0], chars["lod_tris"]["lod1"][1], chars["lod_tris"]["lod1"][1], chars["material_slots_target_max"], chars["material_slots_target_max"], chars["texture_max_px"]["lod1_lod2"]),
        "lod2": (chars["lod_tris"]["lod2"][0], chars["lod_tris"]["lod2"][1], chars["lod_tris"]["lod2"][1], 2, 2, chars["texture_max_px"]["lod1_lod2"]),
    }
    f_repo: Dict[str, Any] = {"manifest_lods": manifest.get("lods", {}), "files": {}}
    for lod, spec in specs.items():
        path = fdir / f"{faction}_{ {'british':'rifleman','german':'rifleman'}[faction] }_{lod}.glb".replace(" ", "")
        # manifest gives exact file name; fall back to glob
        if not path.is_file():
            cands = sorted(fdir.glob(f"*_{lod}.glb"))
            if cands:
                path = cands[0]
        if not path.is_file():
            errors.append(f"{faction}: missing {lod} GLB")
            continue
        info = inspect_glb(str(path))
        tmin, tmax, hard, mhard, mtarget, texmax = spec
        if info.triangles < tmin or info.triangles > tmax:
            if lod == "lod0" and info.triangles <= hard:
                errors.append(f"{faction} {lod}: tris {info.triangles} outside target {tmin}-{tmax} (below hard cap {hard})")
            else:
                errors.append(f"{faction} {lod}: tris {info.triangles} outside {tmin}-{tmax}")
        if len(info.materials) > mhard:
            errors.append(f"{faction} {lod}: {len(info.materials)} material slots > hard cap {mhard}")
        if info.bones < chars["skeleton_bones_min"] or info.bones > chars["skeleton_bones_max"]:
            errors.append(f"{faction} {lod}: bones {info.bones} outside {chars['skeleton_bones_min']}-{chars['skeleton_bones_max']}")
        if info.finger_bones != chars["finger_bones"]:
            errors.append(f"{faction} {lod}: finger bones {info.finger_bones} != {chars['finger_bones']}")
        if not info.skinned or not info.has_joints:
            errors.append(f"{faction} {lod}: missing skin/joints/weights")
        if info.max_influences > chars["weights_per_vertex_max"]:
            errors.append(f"{faction} {lod}: {info.max_influences} weights/vertex > {chars['weights_per_vertex_max']}")
        if info.unweighted_vertices > 0:
            errors.append(f"{faction} {lod}: {info.unweighted_vertices} unweighted vertices")
        for img in info.images:
            if img["w"] > texmax or img["h"] > texmax:
                errors.append(f"{faction} {lod}: texture {img['name']} {img['w']}x{img['h']} > {texmax}")
        f_repo["files"][lod] = {
            "file": path.name, "bytes": info.bytes, "triangles": info.triangles, "vertices": info.vertices,
            "surfaces": info.surfaces, "materials": info.materials, "bones": info.bones, "finger_bones": info.finger_bones,
            "max_influences": info.max_influences, "images": info.images,
        }
    # fp arms optional
    fp_path = next(iter(sorted(fdir.glob("*_fp_arms.glb"))), None)
    if fp_path is not None:
        finfo = inspect_glb(str(fp_path))
        if finfo.triangles < chars["first_person_arms_tris_target"][0] or finfo.triangles > chars["first_person_arms_tris_hard_cap"]:
            errors.append(f"{faction} fp_arms: tris {finfo.triangles} outside {chars['first_person_arms_tris_target'][0]}-{chars['first_person_arms_tris_hard_cap']}")
        if len(finfo.materials) > 2:
            errors.append(f"{faction} fp_arms: {len(finfo.materials)} materials > 2")
        if finfo.bones < chars["skeleton_bones_min"] or finfo.finger_bones != chars["finger_bones"]:
            errors.append(f"{faction} fp_arms: rig incomplete ({finfo.bones} bones / {finfo.finger_bones} finger)")
        f_repo["files"]["fp_arms"] = {
            "file": fp_path.name, "bytes": finfo.bytes, "triangles": finfo.triangles, "vertices": finfo.vertices,
            "surfaces": finfo.surfaces, "materials": finfo.materials, "bones": finfo.bones, "finger_bones": finfo.finger_bones,
            "max_influences": finfo.max_influences, "images": finfo.images,
        }
    # manifest file hashes
    for entry in manifest.get("files", []):
        p = fdir / entry["file"]
        if not p.is_file():
            errors.append(f"{faction}: manifest file missing {entry['file']}")
            continue
        if p.stat().st_size != entry["bytes"]:
            errors.append(f"{faction}: manifest size mismatch {entry['file']}")
        if sha256_file(str(p)) != entry["sha256"]:
            errors.append(f"{faction}: manifest sha256 mismatch {entry['file']}")
    # texture files sizes / count
    tex_files = [p for p in (fdir / "textures").glob("*") if p.suffix.lower() in (".png", ".jpg", ".jpeg")]
    f_repo["texture_files"] = len(tex_files)
    f_repo["texture_bytes"] = sum(p.stat().st_size for p in tex_files)
    report[faction] = f_repo


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--dir", default=str(REPO_ROOT / "game" / "assets" / "ww1" / "characters"))
    ap.add_argument("--json-out", default="")
    args = ap.parse_args()
    standards = json.loads(STANDARDS_PATH.read_text(encoding="utf-8"))
    root = Path(args.dir)
    errors: List[str] = []
    report: Dict[str, Any] = {}
    for faction in ("british", "german"):
        validate_faction(root, faction, standards, errors, report)
    grip_path = root / "grip_poses.json"
    if grip_path.is_file():
        grip = json.loads(grip_path.read_text(encoding="utf-8"))
        if grip.get("schema") != "janus-ww1-character-grips-v1":
            errors.append("grip_poses.json: unexpected schema")
        finger_names = [str(n) for n in grip.get("rig", {}).get("finger_bone_names", [])]
        if len(finger_names) != standards["characters"]["finger_bones"]:
            errors.append(f"grip_poses.json: expected {standards['characters']['finger_bones']} finger bones, found {len(finger_names)}")
        poses = grip.get("poses", {})
        if not poses:
            errors.append("grip_poses.json: no poses defined")
        for pname, pose in poses.items():
            bones = pose.get("bones", {})
            missing = [b for b in finger_names if b not in bones]
            if missing:
                errors.append(f"grip_poses.json: pose {pname} missing finger bones {missing[:3]}")
            for bname, entry in bones.items():
                q = entry.get("quat_xyzw")
                if not isinstance(q, list) or len(q) != 4:
                    errors.append(f"grip_poses.json: pose {pname} bone {bname} missing quat_xyzw")
        wf = grip.get("weapon_fit", {})
        wf_report: Dict[str, Any] = {}
        if wf:
            if not isinstance(wf, dict):
                errors.append("grip_poses.json: weapon_fit must be an object")
                wf = {}
            for wid, sides in wf.items():
                if not isinstance(sides, dict):
                    errors.append(f"grip_poses.json: weapon_fit {wid} must be an object")
                    continue
                side_keys = sorted(sides.keys())
                wf_report[wid] = {"sides": side_keys}
                for side in ("left", "right"):
                    entry = sides.get(side)
                    if not isinstance(entry, dict):
                        errors.append(f"grip_poses.json: weapon_fit {wid} missing {side} entry")
                        continue
                    wp = entry.get("wrist_pos_m")
                    if not isinstance(wp, list) or len(wp) != 3 or not all(isinstance(v, (int, float)) for v in wp):
                        errors.append(f"grip_poses.json: weapon_fit {wid}.{side} wrist_pos_m must be 3 numbers")
                    hr = entry.get("hand_rot_quat_xyzw")
                    if not isinstance(hr, list) or len(hr) != 4 or not all(isinstance(v, (int, float)) for v in hr):
                        errors.append(f"grip_poses.json: weapon_fit {wid}.{side} hand_rot_quat_xyzw must be 4 numbers")
                    else:
                        norm = sum(float(v) * float(v) for v in hr) ** 0.5
                        if abs(norm - 1.0) > 1e-3:
                            errors.append(f"grip_poses.json: weapon_fit {wid}.{side} hand_rot_quat_xyzw not unit (|q|={norm:.4f})")
                    pose_name = entry.get("pose")
                    if not isinstance(pose_name, str) or pose_name not in poses:
                        errors.append(f"grip_poses.json: weapon_fit {wid}.{side} references unknown pose {pose_name!r}")
        report["grip_poses"] = {"poses": sorted(poses.keys()), "finger_bones": len(finger_names), "weapon_fit": wf_report}
    print(json.dumps({"ok": not errors, "errors": errors, "report": report}, indent=2))
    if args.json_out:
        Path(args.json_out).write_text(json.dumps({"ok": not errors, "errors": errors, "report": report}, indent=2), encoding="utf-8")
    return 0 if not errors else 1


if __name__ == "__main__":
    raise SystemExit(main())
