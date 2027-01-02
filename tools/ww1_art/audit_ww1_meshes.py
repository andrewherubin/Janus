"""Blender headless mesh-integrity audit for the WW1 look-dev character GLBs.

Run:
  blender --background --python tools/ww1_art/audit_ww1_meshes.py -- \
      --dir game/assets/eras/ww1/characters [--json-out audit.json]

Reports per GLB: degenerate/zero-area triangles, exact duplicate triangles,
loose vertices, non-manifold / boundary edges (after position welding),
inconsistent-winding edges, UV outliers, and non-adjacent self-intersecting
triangle pairs from a BVH overlap check (split into same-material and
cross-material pairs; intentional layered garment/gear overlaps are included,
so this is a diagnostic gauge rather than a hard failure).
"""
from __future__ import annotations

import argparse
import json
import math
import os
import sys
from typing import Dict, List, Tuple

import bmesh
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree


def parse_args() -> argparse.Namespace:
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    ap = argparse.ArgumentParser()
    ap.add_argument("--dir", required=True)
    ap.add_argument("--json-out", default="")
    ap.add_argument("--skip-overlap", action="store_true")
    return ap.parse_args(argv)


def audit_glb(path: str, skip_overlap: bool = False) -> Dict[str, object]:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    result: Dict[str, object] = {"file": os.path.basename(path), "mesh_objects": len(meshes), "objects": []}
    if not meshes:
        return result
    obj = max(meshes, key=lambda o: len(o.data.polygons))
    me = obj.data
    me.calc_loop_triangles()
    tris = list(me.loop_triangles)
    verts = [v.co.copy() for v in me.vertices]
    mat_names = [m.name if m else "" for m in me.materials]

    zero_area = 0
    non_finite = 0
    for v in verts:
        if not all(math.isfinite(c) for c in (v.x, v.y, v.z)):
            non_finite += 1
    tri_centers: List[Tuple[int, int, int]] = []
    tri_mats: List[int] = []
    tri_pos: List[Tuple[Tuple[int, int, int], Tuple[int, int, int], Tuple[int, int, int]]] = []
    for t in tris:
        a, b, c = (verts[i] for i in t.vertices)
        area = 0.5 * (b - a).cross(c - a).length
        if area < 1e-10:
            zero_area += 1
        key = tuple(sorted((round(a.x, 4), round(a.y, 4), round(a.z, 4)) for a in (a, b, c)))
        tri_centers.append(key)  # type: ignore[arg-type]
        tri_mats.append(t.material_index)
        tri_pos.append(key)  # type: ignore[arg-type]
    from collections import Counter

    dup_faces = sum(n - 1 for n in Counter(tri_centers).values() if n > 1)

    # UV outliers
    uv_out = 0
    uv_checked = 0
    if me.uv_layers:
        uvl = me.uv_layers.active or me.uv_layers[0]
        for t in tris:
            for li in t.loops:
                uv = uvl.data[li].uv
                uv_checked += 1
                if not (-0.02 <= uv.x <= 1.02 and -0.02 <= uv.y <= 1.02):
                    uv_out += 1

    # welded topology checks
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=1e-5)
    bm.verts.ensure_lookup_table()
    bm.edges.ensure_lookup_table()
    bm.faces.ensure_lookup_table()
    loose = sum(1 for v in bm.verts if not v.link_edges)
    non_manifold = sum(1 for e in bm.edges if len(e.link_faces) > 2)
    boundary = sum(1 for e in bm.edges if len(e.link_faces) == 1)
    inconsistent = 0
    for e in bm.edges:
        if len(e.link_faces) != 2:
            continue
        l0, l1 = e.link_loops
        # consistent winding traverses the shared edge in opposite directions
        if l0.vert == l1.vert:
            inconsistent += 1
    bm.free()

    # BVH overlap (non-adjacent triangle pairs)
    overlap_same = 0
    overlap_cross = 0
    if not skip_overlap:
        coords = [(v.x, v.y, v.z) for v in verts]
        faces_idx = [tuple(t.vertices) for t in tris]
        try:
            bvh = BVHTree.FromPolygons(coords, faces_idx, all_triangles=True)
            pairs = bvh.overlap(bvh)
            pos_keys = [
                {tuple(round(c, 4) for c in coords[i]) for i in f}
                for f in faces_idx
            ]
            for i, j in pairs:
                if i >= j:
                    continue
                if pos_keys[i] & pos_keys[j]:
                    continue
                if tri_mats[i] == tri_mats[j]:
                    overlap_same += 1
                else:
                    overlap_cross += 1
        except Exception as exc:  # pragma: no cover - diagnostic only
            result["overlap_error"] = str(exc)

    result["objects"].append(
        {
            "name": obj.name,
            "triangles": len(tris),
            "materials": mat_names,
            "degenerate_triangles": zero_area,
            "duplicate_triangles": dup_faces,
            "non_finite_vertices": non_finite,
            "loose_vertices": loose,
            "non_manifold_edges": non_manifold,
            "boundary_edges": boundary,
            "inconsistent_winding_edges": inconsistent,
            "uv_outliers": uv_out,
            "uv_loops_checked": uv_checked,
            "self_overlap_pairs_same_material": overlap_same,
            "self_overlap_pairs_cross_material": overlap_cross,
        }
    )
    return result


def main() -> int:
    args = parse_args()
    root = os.path.abspath(args.dir)
    report: Dict[str, object] = {"root": root, "files": {}}
    for faction in ("british", "german"):
        fdir = os.path.join(root, faction)
        if not os.path.isdir(fdir):
            continue
        for name in sorted(os.listdir(fdir)):
            if not name.endswith(".glb"):
                continue
            res = audit_glb(os.path.join(fdir, name), skip_overlap=args.skip_overlap)
            report["files"][f"{faction}/{name}"] = res  # type: ignore[index]
            for o in res["objects"]:
                print(
                    f"AUDIT {faction}/{name}: tris={o['triangles']} degenerate={o['degenerate_triangles']} "
                    f"dup={o['duplicate_triangles']} loose={o['loose_vertices']} nonmanifold={o['non_manifold_edges']} "
                    f"boundary={o['boundary_edges']} winding={o['inconsistent_winding_edges']} uv_out={o['uv_outliers']} "
                    f"overlap_same={o['self_overlap_pairs_same_material']} overlap_cross={o['self_overlap_pairs_cross_material']}"
                )
    if args.json_out:
        with open(args.json_out, "w", encoding="utf-8", newline="\n") as f:
            json.dump(report, f, indent=2)
            f.write("\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
