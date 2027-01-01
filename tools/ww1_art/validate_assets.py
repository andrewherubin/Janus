"""Validate committed WW1 weapon look-dev assets against standards and manifest.

Pure standard library (runs with system Python, no Blender needed):
    python tools/ww1_art/validate_assets.py
"""

from __future__ import annotations

import argparse
import hashlib
import json
import struct
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO_ROOT = HERE.parents[1]
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))

from ww1_glb import node_local_matrix, read_glb  # noqa: E402

RIFLES = ("smle_no1_mk3", "gewehr_98")
GRENADES = ("mills_no5",)
ALL_WEAPONS = RIFLES + GRENADES
REQUIRED_SOCKETS = ("muzzle", "ejection", "right_hand_grip", "left_hand_grip", "sight_rear", "sight_front")
REQUIRED_PARTS = ("Bolt", "Trigger", "Magazine", "Sling", "RearSight", "FrontSight")
GRENADE_PARTS = ("Lever", "SafetyPin")
GRENADE_SOCKETS = ("right_hand_grip", "left_hand_grip", "pin_pull", "lever_pivot")


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def png_size(path: Path) -> tuple[int, int]:
    data = path.read_bytes()[:24]
    if data[:8] != b"\x89PNG\r\n\x1a\n" or data[12:16] != b"IHDR":
        raise ValueError(f"{path} is not a PNG")
    return struct.unpack(">II", data[16:24])


def _mul(a, b):
    return [[sum(a[i][k] * b[k][j] for k in range(4)) for j in range(4)] for i in range(4)]


def _ident():
    return [[1.0 if i == j else 0.0 for j in range(4)] for i in range(4)]


def glb_stats(glb_path: Path, root: Path) -> dict:
    doc, binary = read_glb(glb_path)
    nodes = doc.get("nodes", [])
    meshes = doc.get("meshes", [])
    accessors = doc.get("accessors", [])
    materials = doc.get("materials", [])
    images = doc.get("images", [])
    textures = doc.get("textures", [])

    world = {}

    def visit(index, parent):
        mat = _mul(parent, node_local_matrix(nodes[index]))
        world[index] = mat
        for child in nodes[index].get("children", []):
            visit(child, mat)

    for root_index in doc.get("scenes", [{}])[0].get("nodes", []):
        visit(root_index, _ident())

    tri_total = 0
    node_tris = {}
    node_mats = {}
    bounds_lo = [1e9, 1e9, 1e9]
    bounds_hi = [-1e9, -1e9, -1e9]
    node_bounds = {}
    max_slots = 0
    for index, node in enumerate(nodes):
        if "mesh" not in node:
            continue
        mesh = meshes[node["mesh"]]
        prims = mesh.get("primitives", [])
        max_slots = max(max_slots, len(prims))
        tris = 0
        mat_ids = set()
        local_lo = [1e9, 1e9, 1e9]
        local_hi = [-1e9, -1e9, -1e9]
        for prim in prims:
            if prim.get("mode", 4) != 4:
                raise ValueError(f"{glb_path.name}: non-triangle primitive")
            acc = accessors[prim["indices"]]
            tris += acc["count"] // 3
            if "material" in prim:
                mat_ids.add(prim["material"])
            pos = accessors[prim["attributes"]["POSITION"]]
            lo, hi = pos.get("min"), pos.get("max")
            if lo and hi and index in world:
                mat = world[index]
                for cx in (lo[0], hi[0]):
                    for cy in (lo[1], hi[1]):
                        for cz in (lo[2], hi[2]):
                            wx = mat[0][0] * cx + mat[0][1] * cy + mat[0][2] * cz + mat[0][3]
                            wy = mat[1][0] * cx + mat[1][1] * cy + mat[1][2] * cz + mat[1][3]
                            wz = mat[2][0] * cx + mat[2][1] * cy + mat[2][2] * cz + mat[2][3]
                            bounds_lo[0] = min(bounds_lo[0], wx)
                            bounds_lo[1] = min(bounds_lo[1], wy)
                            bounds_lo[2] = min(bounds_lo[2], wz)
                            bounds_hi[0] = max(bounds_hi[0], wx)
                            bounds_hi[1] = max(bounds_hi[1], wy)
                            bounds_hi[2] = max(bounds_hi[2], wz)
                            local_lo[0] = min(local_lo[0], wx)
                            local_lo[1] = min(local_lo[1], wy)
                            local_lo[2] = min(local_lo[2], wz)
                            local_hi[0] = max(local_hi[0], wx)
                            local_hi[1] = max(local_hi[1], wy)
                            local_hi[2] = max(local_hi[2], wz)
        node_bounds[node.get("name", f"node{index}")] = (local_lo, local_hi)
        node_tris[node.get("name", f"node{index}")] = tris
        node_mats[node.get("name", f"node{index}")] = sorted(mat_ids)
        tri_total += tris

    sockets = {}
    for index, node in enumerate(nodes):
        if "mesh" in node:
            continue
        if index in world:
            mat = world[index]
            sockets[node.get("name", "")] = (mat[0][3], mat[1][3], mat[2][3])

    mat_info = []
    for mat in materials:
        pbr = mat.get("pbrMetallicRoughness", {})
        mat_info.append({
            "name": mat.get("name", ""),
            "base_color_tex": "baseColorTexture" in pbr,
            "metallic_roughness_tex": "metallicRoughnessTexture" in pbr,
            "normal_tex": "normalTexture" in mat,
            "occlusion_tex": "occlusionTexture" in mat,
            "double_sided": bool(mat.get("doubleSided", False)),
        })
    image_info = []
    for img in images:
        uri = img.get("uri", "")
        path = (glb_path.parent / uri).resolve() if uri else None
        exists = bool(path and path.is_file() and str(path).startswith(str(root.parent.resolve())))
        px = png_size(path) if exists else None
        embedded = "bufferView" in img
        image_info.append({"name": img.get("name", ""), "uri": uri, "exists": exists, "px": px, "embedded": embedded, "path": path})
    return {
        "tris": tri_total,
        "node_tris": node_tris,
        "node_materials": node_mats,
        "max_material_slots_per_node": max_slots,
        "material_count": len(materials),
        "materials": mat_info,
        "images": image_info,
        "nodes": [n.get("name", "") for n in nodes],
        "sockets": sockets,
        "node_bounds": node_bounds,
        "bounds_lo": [round(v, 4) for v in bounds_lo],
        "bounds_hi": [round(v, 4) for v in bounds_hi],
        "binary_bytes": len(binary),
    }


def validate_weapon(weapon_id: str, root: Path, standards: dict, errors: list[str]) -> dict:
    wstd = standards["weapons"]
    asset_dir = root / weapon_id
    tag = f"{weapon_id}"
    if not asset_dir.is_dir():
        errors.append(f"{tag}: missing asset directory")
        return {}
    manifest_path = asset_dir / "manifest.json"
    if not manifest_path.is_file():
        errors.append(f"{tag}: missing manifest.json")
        return {}
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    if not (asset_dir / "PROVENANCE.md").is_file():
        errors.append(f"{tag}: missing PROVENANCE.md")

    is_grenade = weapon_id in GRENADES
    hero_range = wstd["pistol_grenade_melee_tris"]["hero"] if is_grenade else wstd["hero_lod0_tris_target"]
    lod1_range = wstd["pistol_grenade_melee_tris"]["lod1"] if is_grenade else wstd["lod1_tris"]
    world_range = wstd["pistol_grenade_melee_tris"]["world"] if is_grenade else wstd["world_lod_tris"]
    hard_cap = wstd["pistol_grenade_melee_tris"]["hero"][1] if is_grenade else wstd["hero_lod0_tris_hard_cap"]

    summary = {"id": weapon_id, "lods": {}}
    lod_nodes = {}
    for lod, tri_range, hard in (("lod0", hero_range, hard_cap), ("lod1", lod1_range, None), ("world", world_range, None)):
        info = manifest["lods"].get(lod)
        if not info:
            errors.append(f"{tag}: manifest missing lod {lod}")
            continue
        glb_path = asset_dir / info["file"]
        if not glb_path.is_file():
            errors.append(f"{tag}: missing GLB {info['file']}")
            continue
        stats = glb_stats(glb_path, asset_dir)
        lod_nodes[lod] = [n for n in stats["nodes"]]
        tris = stats["tris"]
        if tris < tri_range[0] or tris > tri_range[1]:
            errors.append(f"{tag}/{lod}: tris {tris} outside target [{tri_range[0]}, {tri_range[1]}]")
        if hard is not None and tris > hard:
            errors.append(f"{tag}/{lod}: tris {tris} above hard cap {hard}")
        if tris != info["tris"]:
            errors.append(f"{tag}/{lod}: manifest tris {info['tris']} != GLB tris {tris}")
        if stats["material_count"] > wstd["material_slots_max"]:
            errors.append(f"{tag}/{lod}: material slots {stats['material_count']} > {wstd['material_slots_max']}")
        if stats["max_material_slots_per_node"] > wstd["material_slots_max"]:
            errors.append(f"{tag}/{lod}: node primitive count {stats['max_material_slots_per_node']} exceeds material cap")
        if stats["material_count"] != 1:
            errors.append(f"{tag}/{lod}: expected 1 material slot, got {stats['material_count']}")
        for mat in stats["materials"]:
            if not (mat["base_color_tex"] and mat["normal_tex"] and mat["occlusion_tex"]):
                errors.append(f"{tag}/{lod}: material {mat['name']} missing PBR maps {mat}")
        if stats["binary_bytes"] > 3_500_000:
            errors.append(f"{tag}/{lod}: GLB binary {stats['binary_bytes']} bytes suggests embedded textures")
        px_limit = wstd["texture_max_px"]
        seen_maps = set()
        for img in stats["images"]:
            if img["embedded"]:
                errors.append(f"{tag}/{lod}: image {img['name']} embedded in GLB (expected external PNG)")
            if not img["exists"]:
                errors.append(f"{tag}/{lod}: image {img['uri']} missing or outside asset dir")
                continue
            w, h = img["px"]
            if max(w, h) > px_limit:
                errors.append(f"{tag}/{lod}: image {img['uri']} {w}x{h} exceeds {px_limit}")
            if w != h or w != info["textures_px"]:
                errors.append(f"{tag}/{lod}: image {img['uri']} {w}x{h} != expected {info['textures_px']}")
            seen_maps.add(img["path"].name)
        for map_name in ("albedo", "normal", "orm"):
            tex = info["textures"].get(map_name)
            if not tex:
                errors.append(f"{tag}/{lod}: manifest missing texture {map_name}")
                continue
            tex_path = asset_dir / tex["file"]
            if not tex_path.is_file():
                errors.append(f"{tag}/{lod}: texture file missing {tex['file']}")
                continue
            if tex_path.name not in seen_maps:
                errors.append(f"{tag}/{lod}: texture {tex['file']} not referenced by GLB material")
            w, h = png_size(tex_path)
            if tex["px"] != w or w != h:
                errors.append(f"{tag}/{lod}: manifest texture px {tex['px']} != PNG {w}x{h}")
            if tex["bytes"] != tex_path.stat().st_size:
                errors.append(f"{tag}/{lod}: manifest bytes mismatch for {tex['file']}")
            if tex["sha256"] != sha256_file(tex_path):
                errors.append(f"{tag}/{lod}: manifest sha256 mismatch for {tex['file']}")

        # sockets must exist as nodes in every LOD
        required_sockets = GRENADE_SOCKETS if is_grenade else REQUIRED_SOCKETS
        for sname in required_sockets:
            if sname not in stats["sockets"]:
                errors.append(f"{tag}/{lod}: missing socket node {sname}")
        required_parts = GRENADE_PARTS if is_grenade else REQUIRED_PARTS
        mesh_nodes = set(stats["node_tris"].keys())
        for part in required_parts:
            if part not in mesh_nodes:
                errors.append(f"{tag}/{lod}: missing part mesh node {part}")
        summary["lods"][lod] = {
            "tris": tris,
            "bytes": glb_path.stat().st_size,
            "materials": stats["material_count"],
            "textures_px": info["textures_px"],
            "tex_bytes": sum(t["bytes"] for t in info["textures"].values()),
            "node_tris": stats["node_tris"],
            "bounds_lo": stats["bounds_lo"],
            "bounds_hi": stats["bounds_hi"],
            "sockets": stats["sockets"],
        }

        if lod == "lod0":
            # orientation and centering checks on LOD0 bounds
            lo, hi = stats["bounds_lo"], stats["bounds_hi"]
            body_lo, body_hi = stats["node_bounds"].get("Body", (lo, hi))
            body_center_x = (body_lo[0] + body_hi[0]) * 0.5
            if abs(body_center_x) > 0.006:
                errors.append(f"{tag}: LOD0 Body not centered on x (center {body_center_x:.4f})")
            if is_grenade:
                expect = manifest["dimensions_m"]
                if abs((hi[1] - lo[1]) - expect["height_y"]) > 0.02:
                    errors.append(f"{tag}: grenade height {hi[1]-lo[1]:.3f} != {expect['height_y']}")
            else:
                # muzzle -Z, stock +Z
                if hi[2] - lo[2] < 1.1 or hi[2] - lo[2] > 1.35:
                    errors.append(f"{tag}: length Z {hi[2]-lo[2]:.3f} outside rifle range")
                if abs(lo[2]) < 0.75:
                    errors.append(f"{tag}: muzzle does not extend to -Z (min z {lo[2]})")
                sockets = stats["sockets"]
                if not (sockets["muzzle"][2] < sockets["sight_front"][2] < sockets["sight_rear"][2] < sockets["right_hand_grip"][2] + 0.2):
                    errors.append(f"{tag}: socket ordering/orientation unexpected: {sockets}")
                if abs(sockets["muzzle"][2] - lo[2]) > 0.02:
                    errors.append(f"{tag}: muzzle socket {sockets['muzzle']} not at geometry front {lo[2]}")
                # manifest sockets vs GLB world positions
                for sname, sdata in manifest["sockets"].items():
                    if sname in sockets:
                        pos = sockets[sname]
                        exp = sdata["pos_m"]
                        if max(abs(pos[i] - exp[i]) for i in range(3)) > 0.002:
                            errors.append(f"{tag}: socket {sname} GLB {pos} != manifest {exp}")

    root_prefix = {"smle_no1_mk3": "SMLE_No1_Mk3_", "gewehr_98": "Gewehr_98_", "mills_no5": "Mills_No5_"}[weapon_id]
    if "lod0" in lod_nodes:
        for lod in ("lod1", "world"):
            if lod in lod_nodes:
                # roots are intentionally named per LOD; compare mesh/part/socket nodes only
                base_set = {n for n in lod_nodes["lod0"] if not n.startswith(root_prefix)}
                other_set = {n for n in lod_nodes[lod] if not n.startswith(root_prefix)}
                if other_set != base_set:
                    errors.append(f"{tag}/{lod}: node set differs from lod0: {sorted(other_set ^ base_set)}")
    summary["package_bytes"] = sum(
        p.stat().st_size for p in asset_dir.rglob("*") if p.is_file()
    )
    return summary


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=REPO_ROOT / "game" / "assets" / "eras" / "ww1" / "weapons")
    parser.add_argument("--standards", type=Path, default=REPO_ROOT / "docs" / "design" / "ww1_standards.json")
    parser.add_argument("--only", nargs="*", default=list(ALL_WEAPONS))
    parser.add_argument("--json", type=Path, default=None)
    args = parser.parse_args()
    standards = json.loads(args.standards.read_text(encoding="utf-8"))
    errors: list[str] = []
    summaries = {}
    for weapon_id in args.only:
        summaries[weapon_id] = validate_weapon(weapon_id, args.root, standards, errors)
    total_bytes = sum(s.get("package_bytes", 0) for s in summaries.values() if s)
    if args.json:
        args.json.write_text(json.dumps({"weapons": summaries, "total_bytes": total_bytes}, indent=2) + "\n", encoding="utf-8")
    for wid, s in summaries.items():
        if not s:
            continue
        parts = []
        for lod in ("lod0", "lod1", "world"):
            li = s["lods"].get(lod)
            if li:
                parts.append(f"{lod}={li['tris']}tris/{li['materials']}mat/{li['textures_px']}px")
        print(f"{wid}: " + ", ".join(parts) + f", package={s['package_bytes']/1e6:.2f} MB")
    print(f"total package bytes: {total_bytes} ({total_bytes/1e6:.2f} MB)")
    if errors:
        print(f"FAIL ({len(errors)} errors)")
        for err in errors:
            print("  - " + err)
        return 1
    print("PASS weapon asset validation")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
