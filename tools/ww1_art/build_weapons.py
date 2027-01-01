"""Build the Gate 1 WW1 hero weapon assets (SMLE No.1 MkIII, Gewehr 98, Mills No.5).

Run inside Blender 4.2 LTS (headless) with:
    blender --background --python tools/ww1_art/build_weapons.py -- --cache <cc0 cache> --out game/assets/eras/ww1/weapons

Produces per weapon: <id>_lod0.glb, <id>_lod1.glb, <id>_world.glb,
textures/<id>_{lod0,lod1,world}_{albedo,normal,orm}.png, manifest.json and
PROVENANCE.md. See docs/lookdev/WEAPONS_LAB.md for the pipeline description.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import sys
import tempfile
import time
from pathlib import Path

import bpy

HERE = Path(__file__).resolve().parent
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))

from ww1_bake import (  # noqa: E402
    assign_final_material,
    bake_maps,
    export_glb,
    load_source_maps,
    make_final_material,
    save_texture_set,
)
from ww1_geom import SRC_KEYS  # noqa: E402
from ww1_glb import externalize_images  # noqa: E402
from ww1_weapons import BUILDERS  # noqa: E402

ROOT_NAMES = {
    "smle_no1_mk3": "SMLE_No1_Mk3",
    "gewehr_98": "Gewehr_98",
    "mills_no5": "Mills_No5",
}

LOD_TARGETS = {
    "smle_no1_mk3": {"lod1": 10200, "world": 2700},
    "gewehr_98": {"lod1": 10200, "world": 2700},
    "mills_no5": {"lod1": 4200, "world": 1500},
}

SOCKET_NOTES = {
    "muzzle": "bore axis at muzzle crown; FX/flash spawn, -Z aimed",
    "ejection": "casing ejection origin at right side of action",
    "right_hand_grip": "trigger-hand web/grip contact point",
    "left_hand_grip": "support-hand palm under fore-end",
    "sight_rear": "rear sight notch / aperture aim point",
    "sight_front": "front sight blade tip aim point",
    "sling_front": "front sling swivel",
    "sling_rear": "rear sling swivel / buttstock slot",
    "bolt_handle": "bolt handle knob centre (bolt-cycle IK target)",
    "magazine_well": "magazine well / floorplate anchor",
    "pin_pull": "safety pin pull ring centre",
    "lever_pivot": "striker lever hinge pin axis",
}

NODE_ROLES = {
    "Body": "static weapon body: stock, barrel, receiver, bands, guard, fittings",
    "Bolt": "moving bolt group: bolt body, bent/straight handle, knob, shroud, cocking piece",
    "Safety": "moving flag safety on bolt shroud",
    "Trigger": "moving trigger blade",
    "Magazine": "moving magazine box (SMLE) / internal floorplate assembly (G98)",
    "RearSight": "rear sight assembly (leaf/tangent) pivoting at hinge",
    "FrontSight": "front sight base, blade and protective wings",
    "Sling": "leather sling strap, keepers and brass buckle",
    "Lever": "Mills striker lever (hinged at pivot)",
    "SafetyPin": "Mills safety pin and split-ring pull",
}


def log(msg: str) -> None:
    print(msg, flush=True)


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def mesh_stats(mesh) -> tuple[int, int]:
    mesh.calc_loop_triangles()
    return len(mesh.loop_triangles), len(mesh.vertices)


def total_tris(objs) -> int:
    return sum(mesh_stats(o.data)[0] for o in objs)


def world_bounds(objs) -> tuple[list[float], list[float]]:
    lo = [1e9, 1e9, 1e9]
    hi = [-1e9, -1e9, -1e9]
    for obj in objs:
        mat = obj.matrix_world
        for v in obj.data.vertices:
            w = mat @ v.co
            gl = (w.x, w.z, -w.y)
            for i in range(3):
                lo[i] = min(lo[i], gl[i])
                hi[i] = max(hi[i], gl[i])
    return [round(v, 4) for v in lo], [round(v, 4) for v in hi]


def to_gltf(p) -> list[float]:
    return [round(float(p[0]), 4), round(float(p[2]), 4), round(float(-p[1]), 4)]


def unwrap_atlas(objs) -> None:
    """Unwrap all node meshes into one shared 0-1 atlas.

    Blender's pack_islands step does not pack UV islands across multiple
    objects in background mode, so the node meshes are concatenated into a
    temporary proxy object, unwrapped/packed once, then the loop UVs are
    copied back onto each node mesh in loop order.
    """
    import bmesh

    combined = bpy.data.meshes.new("_uv_proxy_mesh")
    bm = bmesh.new()
    for obj in objs:
        bm.from_mesh(obj.data)
    bm.to_mesh(combined)
    bm.free()
    proxy = bpy.data.objects.new("_uv_proxy", combined)
    bpy.context.scene.collection.objects.link(proxy)

    bpy.ops.object.select_all(action="DESELECT")
    proxy.select_set(True)
    bpy.context.view_layer.objects.active = proxy
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66.0), island_margin=0.002, area_weight=0.0, correct_aspect=True, scale_to_bounds=False)
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.average_islands_scale()
    bpy.ops.uv.pack_islands(rotate=True, margin=0.0075, scale=True)
    bpy.ops.object.mode_set(mode="OBJECT")

    uv_layer = combined.uv_layers.active
    all_uvs = [tuple(d.uv) for d in uv_layer.data]
    total_loops = sum(len(o.data.loops) for o in objs)
    if len(all_uvs) != total_loops:
        raise RuntimeError(f"UV proxy loop mismatch {len(all_uvs)} vs {total_loops}")
    # sanity: combined vertex stream must match concatenated node vertices
    idx = 0
    for obj in objs:
        mesh = obj.data
        layer = mesh.uv_layers.get("UVMap") or mesh.uv_layers.new(name="UVMap")
        count = len(mesh.loops)
        for i in range(count):
            layer.data[i].uv = all_uvs[idx + i]
        idx += count
    bpy.data.objects.remove(proxy, do_unlink=True)
    bpy.data.meshes.remove(combined)


def duplicate_and_decimate(objs, name_suffix: str, ratio: float, root):
    dups = []
    for obj in objs:
        dup = obj.copy()
        dup.data = obj.data.copy()
        dup.name = obj.name + name_suffix
        dup.data.name = dup.name + "_mesh"
        bpy.context.scene.collection.objects.link(dup)
        if ratio < 0.999:
            mod = dup.modifiers.new("Decimate", "DECIMATE")
            mod.decimate_type = "COLLAPSE"
            mod.ratio = ratio
            mod.use_collapse_triangulate = True
            bpy.ops.object.select_all(action="DESELECT")
            dup.select_set(True)
            bpy.context.view_layer.objects.active = dup
            bpy.ops.object.modifier_apply(modifier=mod.name)
            clean_decimated_mesh(dup)
        dup.parent = root
        dup.matrix_parent_inverse.identity()
        dups.append(dup)
    return dups



def clean_mesh(obj, *, aggressive: bool = False) -> None:
    """Remove degenerate/loose/non-manifold geometry and validate the mesh."""
    import bmesh

    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=1e-5)
    bmesh.ops.dissolve_degenerate(bm, edges=list(bm.edges), dist=1e-5)
    # delete zero-area faces that can survive as degenerate triangles
    zero = [f for f in bm.faces if f.calc_area() <= 1e-10]
    if zero:
        bmesh.ops.delete(bm, geom=zero, context="FACES_ONLY")
    loose_faces = [f for f in bm.faces if all(len(v.link_faces) <= 1 for v in f.verts)]
    # don't delete legitimate faces; loose_faces heuristic unused, keep only loose verts/edges
    loose = [v for v in bm.verts if not v.link_faces]
    if loose:
        bmesh.ops.delete(bm, geom=loose, context="VERTS")
    loose_edges = [e for e in bm.edges if not e.link_faces]
    if loose_edges:
        bmesh.ops.delete(bm, geom=loose_edges, context="EDGES")
    # split edges shared by >2 faces (non-manifold) so they become manifold/boundary
    nm = [e for e in bm.edges if len(e.link_faces) > 2]
    if nm:
        bmesh.ops.split_edges(bm, edges=nm)
        # after splitting, merge only the originally-shared vertices are already shared;
        # remove doubles would re-merge, so skip. loose verts may appear.
        loose2 = [v for v in bm.verts if not v.link_faces]
        if loose2:
            bmesh.ops.delete(bm, geom=loose2, context="VERTS")
    # ensure face normals are consistent
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.validate(verbose=False)
    obj.data.update()


def clean_decimated_mesh(obj) -> None:
    clean_mesh(obj, aggressive=True)


def fit_decimation(src_objs, root, name_suffix: str, target_tris: int, base_total: int, min_ratio: float = 0.03):
    """Decimate to approximate target; returns (dups, total_tris)."""
    ratio = max(min_ratio, target_tris / float(base_total))
    best = None
    for attempt in range(2):
        dups = duplicate_and_decimate(src_objs, name_suffix, ratio, root)
        total = total_tris(dups)
        if best is not None:
            for d in best[0]:
                bpy.data.objects.remove(d, do_unlink=True)
        best = (dups, total)
        if abs(total - target_tris) <= target_tris * 0.08 or attempt == 1:
            break
        ratio = min(0.99, max(min_ratio, ratio * target_tris / max(total, 1)))
    return best


def export_lod(objs, root, root_final_name: str, sockets_parent, socket_objs, material, glb_path: Path, tex_files: dict) -> dict:
    assign_final_material(objs, material)
    # stash every mesh child of the shared root so the export set can take the
    # contract node names (Body, Bolt, ...) without Blender adding .001 suffixes
    stash = [(o, o.name) for o in root.children if o.type == "MESH"]
    for o, nm in stash:
        o.name = nm.split("__")[0] + "__stash_" + nm.replace(".", "_")
    for o in objs:
        o.name = o.name.split("__")[0]
    saved_root_name = root.name
    root.name = root_final_name
    export_glb([root] + list(objs) + list(socket_objs), glb_path)
    root.name = saved_root_name
    for o, nm in stash:
        o.name = nm
    uri_by_image = {Path(p).stem: f"textures/{Path(p).name}" for p in tex_files.values()}
    doc = externalize_images(glb_path, uri_by_image)
    return doc


def build_weapon(weapon_id: str, cache_dir: Path, out_root: Path, res_div: int = 1) -> dict:
    t0 = time.time()
    log(f"=== building {weapon_id} ===")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    maps = load_source_maps(cache_dir)
    spec = BUILDERS[weapon_id]()
    meta = spec["meta"]
    nodes = spec["nodes"]
    sockets = spec["sockets"]
    out_dir = out_root / weapon_id
    tex_dir = out_dir / "textures"
    tex_dir.mkdir(parents=True, exist_ok=True)

    # placeholder materials for object construction (slots must match SRC_KEYS order)
    placeholders = {}
    for key in SRC_KEYS:
        mat = bpy.data.materials.new(f"placeholder_{key}")
        placeholders[key] = mat

    root = bpy.data.objects.new(f"Root_{weapon_id}", None)
    root.empty_display_size = 0.05
    bpy.context.scene.collection.objects.link(root)

    lod0_objs = []
    for name, builder in nodes.items():
        obj = builder.to_object(placeholders)
        obj.parent = root
        obj.matrix_parent_inverse.identity()
        lod0_objs.append(obj)

    socket_objs = []
    for sname, pos in sockets.items():
        empty = bpy.data.objects.new(sname, None)
        empty.empty_display_type = "PLAIN_AXES"
        empty.empty_display_size = 0.02
        empty.location = pos
        bpy.context.scene.collection.objects.link(empty)
        empty.parent = root
        empty.matrix_parent_inverse.identity()
        socket_objs.append(empty)

    for obj in lod0_objs:
        clean_mesh(obj)
    lod0_tris = total_tris(lod0_objs)
    log(f"LOD0 raw tris: {lod0_tris} per node: " + ", ".join(f"{o.name}={mesh_stats(o.data)[0]}" for o in lod0_objs))

    unwrap_atlas(lod0_objs)
    log(f"UV unwrap done ({time.time() - t0:.1f}s)")

    # ------------------------------------------------------------------ bake
    cfg = {
        "id": weapon_id,
        "mud_lo": meta.get("mud_lo", -0.050),
        "mud_hi": meta.get("mud_hi", -0.108),
        "mud_amount": meta.get("mud_amount", 0.9),
        "wood_tint": meta.get("wood_tint", (0.50, 0.365, 0.25, 1.0)),
        "wood_edge": meta.get("wood_edge", (0.40, 0.285, 0.175, 1.0)),
        "blued_tint": meta.get("blued_tint", (0.58, 0.65, 0.84, 1.0)),
    }
    tex_px = {k: max(64, v // res_div) for k, v in meta["texture_px"].items()}
    bake_res = tex_px["lod0"]
    maps_u8 = bake_maps(lod0_objs, bake_res, cfg, maps, log=log)

    suffixes = {"lod0": "lod0", "lod1": "lod1", "world": "world"}
    tex_by_lod = {}
    for lod in ("lod0", "lod1", "world"):
        log(f"writing {lod} textures ({tex_px[lod]}px)")
        tex_by_lod[lod] = save_texture_set(maps_u8, tex_dir, weapon_id, tex_px[lod], suffixes[lod], log=log)

    # ------------------------------------------------------------------ LOD copies
    base_total = total_tris(lod0_objs)
    targets = LOD_TARGETS[weapon_id]
    lod1_objs, lod1_tris = fit_decimation(lod0_objs, root, "__lod1", targets["lod1"], base_total)
    log(f"LOD1 tris: {lod1_tris}")
    world_objs, world_tris = fit_decimation(lod0_objs, root, "__world", targets["world"], base_total)
    log(f"World tris: {world_tris}")

    # ------------------------------------------------------------------ exports
    lods_info = {}
    glbs = {}
    root_name = ROOT_NAMES[weapon_id]
    for lod, objs, tris in (("lod0", lod0_objs, lod0_tris), ("lod1", lod1_objs, lod1_tris), ("world", world_objs, world_tris)):
        suffix = "world" if lod == "world" else lod
        glb_name = f"{weapon_id}_{suffix}.glb"
        glb_path = out_dir / glb_name
        mat = make_final_material(f"{weapon_id}_{suffix}_pbr", tex_by_lod[lod], "textures")
        export_lod(objs, root, f"{root_name}_{suffix}", root, socket_objs, mat, glb_path, tex_by_lod[lod])
        glbs[lod] = glb_name
        node_tris = {}
        for o in objs:
            node_tris[o.name.split("__")[0]] = mesh_stats(o.data)[0]
        tex_info = {}
        for map_name, p in tex_by_lod[lod].items():
            tex_info[map_name] = {
                "file": f"textures/{p.name}",
                "px": tex_px[lod],
                "bytes": p.stat().st_size,
                "sha256": sha256_file(p),
            }
        lods_info[lod] = {
            "file": glb_name,
            "bytes": glb_path.stat().st_size,
            "sha256": sha256_file(glb_path),
            "tris": tris,
            "node_tris": node_tris,
            "material_slots": 1,
            "material_name": f"{weapon_id}_{suffix}_pbr",
            "textures_px": tex_px[lod],
            "textures": tex_info,
        }
        log(f"exported {glb_name} tris={tris} bytes={glb_path.stat().st_size}")

    bounds_lo, bounds_hi = world_bounds(lod0_objs)
    size = [round(bounds_hi[i] - bounds_lo[i], 4) for i in range(3)]

    manifest = {
        "schema": "janus-ww1-weapon-manifest-v1",
        "id": weapon_id,
        "display_name": meta["display_name"],
        "faction": meta["faction"],
        "caliber": meta["caliber"],
        "status": "lookdev-gate1-hero-candidate",
        "units": "meters",
        "coordinate_system": {
            "engine": "glTF 2.0 / Godot 4 (Y up)",
            "muzzle": "-Z",
            "stock": "+Z",
            "right": "+X",
            "up": "+Y",
            "origin": "bore axis directly above trigger (Body pivot at 0,0,0)",
            "centered_x": True,
        },
        "dimensions_m": {"length_z": size[2], "height_y": size[1], "width_x": size[0]},
        "bounds_m": {"min": bounds_lo, "max": bounds_hi},
        "lod_files": glbs,
        "lods": lods_info,
        "root_node_names": {lod: f"{root_name}_{'world' if lod == 'world' else lod}" for lod in ("lod0", "lod1", "world")},
        "part_nodes": {
            name: {
                "role": NODE_ROLES.get(name, "weapon part"),
                "pivot_m": to_gltf(nodes[name].pivot),
                "lod0_tris": lods_info["lod0"]["node_tris"].get(name, 0),
                "moving": name not in ("Body",),
            }
            for name in nodes
        },
        "sockets": {
            name: {"pos_m": to_gltf(pos), "description": SOCKET_NOTES.get(name, "")}
            for name, pos in sockets.items()
        },
        "required_part_nodes": ["Bolt", "Trigger", "Magazine", "Sling", "RearSight", "FrontSight"],
        "required_sockets": ["muzzle", "ejection", "right_hand_grip", "left_hand_grip", "sight_rear", "sight_front"],
        "contract_note": meta.get("contract_note", "Rifle contract: all required sockets present."),
        "reference_notes": meta["reference_notes"],
        "source_maps": SOURCE_MAP_CREDITS,
        "generator": {
            "tool": "Blender 4.2.9 LTS (headless, Cycles CPU bake)",
            "scripts": [
                "tools/ww1_art/build_weapons.py",
                "tools/ww1_art/ww1_weapons.py",
                "tools/ww1_art/ww1_geom.py",
                "tools/ww1_art/ww1_bake.py",
                "tools/ww1_art/ww1_glb.py",
                "tools/ww1_art/fetch_cc0_textures.py",
            ],
            "texture_bake": "unique 0-1 atlas per LOD0; LOD1/world reuse the LOD0 atlas layout downsampled",
        },
    }
    if weapon_id == "mills_no5":
        manifest["required_part_nodes"] = ["Lever", "SafetyPin"]
        manifest["required_sockets"] = ["right_hand_grip", "left_hand_grip", "pin_pull", "lever_pivot"]
        manifest["contract_note"] = (
            "Grenade contract: no muzzle/ejection/iron sights; sockets cover body grip, lever top, "
            "lever pivot and safety-pin pull ring."
        )
    (out_dir / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    write_provenance(out_dir, manifest)
    log(f"=== {weapon_id} done in {time.time() - t0:.1f}s ===")
    return manifest


SOURCE_MAP_CREDITS = [
    {
        "asset": "ambientCG Wood067",
        "role": "walnut stock base Color/Roughness",
        "page": "https://ambientcg.com/view?id=Wood067",
        "license": "CC0-1.0",
        "sha256_2k_zip": "cace817abff41053c8a5781609baca1dcaec769148bccf47f4e2cb56613d7c96",
    },
    {
        "asset": "ambientCG Wood049",
        "role": "worn beech/lighter wood variation",
        "page": "https://ambientcg.com/view?id=Wood049",
        "license": "CC0-1.0",
        "sha256_2k_zip": "a9dd578788a1e05434d126f5cb66b15520f98f5108ac535790145905fc176c54",
    },
    {
        "asset": "ambientCG Metal032",
        "role": "fine blued steel micro-surface",
        "page": "https://ambientcg.com/view?id=Metal032",
        "license": "CC0-1.0",
        "sha256_2k_zip": "4b8884843c490963d5734be036c35639d064e7a817eb61145322f69c6c19895a",
    },
    {
        "asset": "ambientCG Metal046B",
        "role": "oxidised/aged steel base",
        "page": "https://ambientcg.com/view?id=Metal046B",
        "license": "CC0-1.0",
        "sha256_2k_zip": "b10bffa3d74ce925ee12b9425b077609a1775e1aeebdc2dab2a750c55b882521",
    },
    {
        "asset": "ambientCG Metal055A",
        "role": "scratched bare-steel wear edges",
        "page": "https://ambientcg.com/view?id=Metal055A",
        "license": "CC0-1.0",
        "sha256_2k_zip": "f3d4d3e7b5fbe47ee311f760b22d81fbd677a824f04c2c93a9d9aaa57fc4614f",
    },
    {
        "asset": "ambientCG Metal048A",
        "role": "brass fittings",
        "page": "https://ambientcg.com/view?id=Metal048A",
        "license": "CC0-1.0",
        "sha256_2k_zip": "9de59c0c606592aa8ae13f35bf298cd9ff24efa08f72852e499208139cead1ec",
    },
    {
        "asset": "ambientCG Leather030",
        "role": "leather sling",
        "page": "https://ambientcg.com/view?id=Leather030",
        "license": "CC0-1.0",
        "sha256_2k_zip": "4060fd715c5afac0ddebf4675f9e2fd02fd53592d00731fbe214f6367eeeafd6",
    },
]


def write_provenance(out_dir: Path, manifest: dict) -> None:
    lod0 = manifest["lods"]["lod0"]
    lod1 = manifest["lods"]["lod1"]
    world = manifest["lods"]["world"]
    tex_lines = []
    for lod in ("lod0", "lod1", "world"):
        for map_name, info in manifest["lods"][lod]["textures"].items():
            tex_lines.append(f"| `{info['file']}` | {lod} {map_name} | {info['px']}x{info['px']} | {info['bytes']:,} | `{info['sha256'][:16]}...` |")
    source_lines = [f"| {s['asset']} | {s['role']} | {s['license']} | {s['page']} | `{s['sha256_2k_zip']}` |" for s in SOURCE_MAP_CREDITS]
    text = f"""# Provenance — {manifest['display_name']} (`{manifest['id']}`)

Status: Gate 1 look-dev hero candidate. Not integrated into gameplay code
or mission content yet. See `docs/lookdev/WEAPONS_LAB.md`.

## Authorship and licence

- Geometry, UV atlas, baked PBR maps, node/socket layout and manifest were
  generated in-house by the scripted Blender 4.2.9 LTS pipeline under
  `tools/ww1_art/` (original work, committed with the repository licence).
- The only external inputs are the CC0-1.0 ambientCG texture sources listed
  below. CC0 requires no attribution; credits are recorded for traceability.
  No paid, CC-BY, cloud or account-gated assets were used.
- Raw 2K JPG source downloads are cached outside the repository and are not
  committed; the committed runtime PNGs below are baked, packed and
  downsampled derivatives (albedo sRGB + OpenGL tangent normal + ORM).

## CC0 source maps

| Asset | Role | Licence | Source | 2K zip SHA-256 |
|---|---|---|---|---|
{chr(10).join(source_lines)}

## Generated files (measured)

| File | Kind | Resolution | Bytes | SHA-256 (prefix) |
|---|---|---:|---:|---|
| `{lod0['file']}` | LOD0 GLB | - | {lod0['bytes']:,} | `{lod0['sha256'][:16]}...` |
| `{lod1['file']}` | LOD1 GLB | - | {lod1['bytes']:,} | `{lod1['sha256'][:16]}...` |
| `{world['file']}` | world GLB | - | {world['bytes']:,} | `{world['sha256'][:16]}...` |
{chr(10).join(tex_lines)}

## Dimensions and budgets

- Bounds (m, glTF Y-up): min {manifest['bounds_m']['min']} max {manifest['bounds_m']['max']}
- LOD0: {lod0['tris']:,} tris, 1 material slot, {lod0['textures_px']} px maps
- LOD1: {lod1['tris']:,} tris, 1 material slot, {lod1['textures_px']} px maps
- World: {world['tris']:,} tris, 1 material slot, {world['textures_px']} px maps
- Node hierarchy and sockets: see `manifest.json`.

## Regeneration

1. `python tools/ww1_art/fetch_cc0_textures.py`
2. `blender --background --python tools/ww1_art/build_weapons.py -- --out game/assets/eras/ww1/weapons --only {manifest['id']}`
3. `python tools/ww1_art/validate_assets.py`
"""
    (out_dir / "PROVENANCE.md").write_text(text, encoding="utf-8")


def main() -> int:
    argv = sys.argv
    argv = argv[argv.index("--") + 1 :] if "--" in argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--cache", type=Path, default=Path(tempfile.gettempdir()) / "opencode" / "ww1_art_cache")
    parser.add_argument("--out", type=Path, default=HERE.parents[1] / "game" / "assets" / "eras" / "ww1" / "weapons")
    parser.add_argument("--only", nargs="*", default=list(BUILDERS.keys()))
    parser.add_argument("--res-div", type=int, default=1)
    args = parser.parse_args(argv)
    out_root = args.out.resolve()
    out_root.mkdir(parents=True, exist_ok=True)
    for weapon_id in args.only:
        build_weapon(weapon_id, args.cache, out_root, args.res_div)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

