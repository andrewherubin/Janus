"""Validate the committed WW1 trench kit manifest, GLBs, budgets and provenance.

Pure standard library; safe to run in CI or locally with system Python:
    python tools/ww1_art/validate_trench_kit.py
"""

from __future__ import annotations

import hashlib
import json
import struct
import sys
from pathlib import Path
from typing import Any, Dict, List, Tuple

REPO_ROOT = Path(__file__).resolve().parents[2]
KIT_DIR = REPO_ROOT / "game" / "assets" / "eras" / "ww1" / "trench_kit"
STANDARDS_PATH = REPO_ROOT / "docs" / "design" / "ww1_standards.json"

GLB_MAGIC = 0x46546C67
CHUNK_JSON = 0x4E4F534A
REQUIRED_ATTRS = ("POSITION", "NORMAL", "TANGENT", "TEXCOORD_0", "COLOR_0")


class Report:
    def __init__(self) -> None:
        self.errors: List[str] = []
        self.lines: List[str] = []

    def check(self, condition: bool, message: str) -> bool:
        if not condition:
            self.errors.append(message)
        return bool(condition)

    def info(self, message: str) -> None:
        self.lines.append(message)


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def parse_glb(path: Path) -> Dict[str, Any]:
    data = path.read_bytes()
    if len(data) < 20:
        raise ValueError("file too small")
    magic, version, length = struct.unpack_from("<III", data, 0)
    if magic != GLB_MAGIC or version != 2:
        raise ValueError("not a GLB v2 file")
    offset = 12
    doc = None
    while offset < length:
        clen, ctype = struct.unpack_from("<II", data, offset)
        chunk = data[offset + 8: offset + 8 + clen]
        offset += 8 + clen
        if ctype == CHUNK_JSON:
            doc = json.loads(chunk.decode("utf-8"))
    if doc is None:
        raise ValueError("missing JSON chunk")
    return doc


def glb_summary(path: Path) -> Dict[str, Any]:
    doc = parse_glb(path)
    accessors = doc.get("accessors", [])
    materials = [m.get("name", "") for m in doc.get("materials", [])]
    prims: List[Dict[str, Any]] = []
    bmin = [1e9, 1e9, 1e9]
    bmax = [-1e9, -1e9, -1e9]
    total_tris = 0
    for mesh in doc.get("meshes", []):
        for prim in mesh.get("primitives", []):
            attrs = prim.get("attributes", {})
            if "POSITION" in attrs and "indices" in prim:
                tris = int(accessors[prim["indices"]]["count"]) // 3
            elif "POSITION" in attrs:
                tris = int(accessors[attrs["POSITION"]]["count"]) // 3
            else:
                tris = 0
            total_tris += tris
            pos_acc = accessors[attrs["POSITION"]] if "POSITION" in attrs else {}
            if "min" in pos_acc and "max" in pos_acc:
                for i in range(3):
                    bmin[i] = min(bmin[i], float(pos_acc["min"][i]))
                    bmax[i] = max(bmax[i], float(pos_acc["max"][i]))
            prims.append({
                "tris": tris,
                "attributes": sorted(attrs.keys()),
                "material": materials[prim["material"]] if "material" in prim else "",
                "mode": prim.get("mode", 4),
            })
    return {
        "doc": doc,
        "tris": total_tris,
        "prims": prims,
        "materials": materials,
        "images": len(doc.get("images", [])),
        "textures": len(doc.get("textures", [])),
        "bbox_min": bmin,
        "bbox_max": bmax,
        "node_names": [n.get("name", "") for n in doc.get("nodes", [])],
    }


def validate(kit_dir: Path = KIT_DIR) -> Tuple[int, str]:
    rep = Report()
    manifest_path = kit_dir / "manifest.json"
    if not rep.check(manifest_path.is_file(), f"missing {manifest_path}"):
        return 1, "\n".join(rep.errors)
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    rep.check(manifest.get("schema") == "janus-ww1-trench-kit-manifest-v1", "manifest schema mismatch")
    rep.check(manifest.get("era") == "ww1" and manifest.get("kit") == "trench_kit", "manifest era/kit mismatch")

    standards = json.loads(STANDARDS_PATH.read_text(encoding="utf-8"))
    kit_budget = standards["terrain"]["trench_kit"]
    limits = {
        "repeated_module": int(kit_budget["module_tris_max"]),
        "sandbag_cluster": int(kit_budget["sandbag_cluster_tris_max"]),
        "duckboard": int(kit_budget["duckboard_tris_max"]),
        "revetment_panel": int(kit_budget["revetment_panel_tris_max"]),
        "unique_ruin_piece": int(kit_budget["unique_ruin_piece_tris_max"]),
    }
    max_colliders = int(kit_budget["colliders_per_module_max"])
    max_material_slots = int(kit_budget.get("material_slots_per_module_max", 3))
    rep.check(manifest["budgets"].get("material_slots_per_module_max") == max_material_slots, "material slot budget drift vs standards")
    rep.check(manifest["budgets"]["revetment_panel_tris_max"] == limits["revetment_panel"], "revetment budget drift vs standards")
    rep.check(manifest["budgets"]["sandbag_cluster_tris_max"] == limits["sandbag_cluster"], "sandbag budget drift vs standards")
    rep.check(manifest["budgets"]["duckboard_tris_max"] == limits["duckboard"], "duckboard budget drift vs standards")
    rep.check(manifest["budgets"]["repeated_module_tris_max"] == limits["repeated_module"], "module budget drift vs standards")
    rep.check(manifest["budgets"]["unique_ruin_piece_tris_max"] == limits["unique_ruin_piece"], "ruin budget drift vs standards")
    rep.check(manifest["budgets"]["colliders_per_module_max"] == max_colliders, "collider budget drift vs standards")

    # --- materials / textures / provenance ---
    materials = manifest.get("materials", {})
    rep.check(len(materials) >= 8, f"expected >=8 shared materials, found {len(materials)}")
    total_tex_bytes = 0
    for mname, m in materials.items():
        rep.check(m.get("license") == "CC0-1.0", f"{mname}: license is not CC0-1.0")
        rep.check(str(m.get("source_url", "")).startswith("https://polyhaven.com/a/"), f"{mname}: missing Poly Haven source URL")
        rep.check(bool(m.get("authors")), f"{mname}: missing authors")
        for role in ("albedo", "normal", "orm"):
            out = m["outputs"][role]
            path = kit_dir / out["file"]
            if not rep.check(path.is_file(), f"{mname}: missing {out['file']}"):
                continue
            total_tex_bytes += path.stat().st_size
            rep.check(sha256_file(path) == out["sha256"], f"{mname}: {role} sha256 mismatch")
            rep.check(path.stat().st_size == out["bytes"], f"{mname}: {role} byte size mismatch")
        rep.check(m["outputs"]["normal"]["file"].endswith("_normal.jpg"), f"{mname}: bad normal filename")
        for role, src in m.get("source_files", {}).items():
            rep.check(len(src.get("sha256", "")) == 64, f"{mname}: source {role} hash missing")
            rep.check("url" in src and src["url"].startswith("https://"), f"{mname}: source {role} URL missing")

    # --- modules / GLBs ---
    modules = manifest.get("modules", [])
    rep.check(len(modules) >= 30, f"expected >=30 modules, found {len(modules)}")
    ids = [m["id"] for m in modules]
    rep.check(len(ids) == len(set(ids)), "duplicate module ids")
    referenced_glbs = set()
    total_tris = 0
    total_lod1 = 0
    max_slots = 0
    for mod in modules:
        mid = mod["id"]
        kind = mod["budget"]["kind"]
        limit = limits[kind]
        rep.check(mod["budget"]["tris_max"] == limit, f"{mid}: budget limit mismatch")
        rep.check(mod["budget"]["ok"] is True, f"{mid}: manifest budget.ok is false")
        rep.check(mod["tris"] <= limit, f"{mid}: {mod['tris']} tris exceeds {kind} limit {limit}")
        rep.check(mod["material_slots"] <= max_material_slots, f"{mid}: {mod['material_slots']} material slots > {max_material_slots}")
        rep.check(mod["material_slots"] == len(mod["materials"]), f"{mid}: material slot count mismatch")
        rep.check(len(mod["colliders"]) <= max_colliders, f"{mid}: {len(mod['colliders'])} colliders > {max_colliders}")
        for c in mod["colliders"]:
            rep.check(c.get("shape") in ("box", "cylinder"), f"{mid}: unknown collider shape {c.get('shape')}")
            if c.get("shape") == "box":
                rep.check(isinstance(c.get("size"), list) and len(c["size"]) == 3 and all(float(v) > 0 for v in c["size"]),
                          f"{mid}: bad box collider size")
            elif c.get("shape") == "cylinder":
                rep.check(float(c.get("radius", 0)) > 0 and float(c.get("height", 0)) > 0, f"{mid}: bad cylinder collider")
            rep.check(isinstance(c.get("center"), list) and len(c["center"]) == 3, f"{mid}: collider center missing")
        glb_path = kit_dir / mod["glb"]
        referenced_glbs.add(glb_path.name)
        if not rep.check(glb_path.is_file(), f"{mid}: missing {mod['glb']}"):
            continue
        rep.check(glb_path.stat().st_size == mod["glb_bytes"], f"{mid}: glb_bytes mismatch")
        try:
            g = glb_summary(glb_path)
        except Exception as exc:
            rep.errors.append(f"{mid}: GLB parse failed: {exc}")
            continue
        rep.check(g["tris"] == mod["tris"], f"{mid}: GLB tris {g['tris']} != manifest {mod['tris']}")
        rep.check(g["images"] == 0 and g["textures"] == 0, f"{mid}: GLB embeds images/textures (should bind shared textures externally)")
        rep.check(sorted(set(g["materials"])) == sorted(mod["materials"]), f"{mid}: GLB materials {g['materials']} != manifest {mod['materials']}")
        for prim in g["prims"]:
            rep.check(prim["mode"] == 4, f"{mid}: non-triangle primitive")
            for attr in REQUIRED_ATTRS:
                rep.check(attr in prim["attributes"], f"{mid}: primitive missing {attr} (has {prim['attributes']})")
            rep.check(prim["material"] in materials, f"{mid}: primitive material {prim['material']} not in palette")
        for i in range(3):
            rep.check(abs(g["bbox_min"][i] - mod["bbox_min"][i]) <= 0.011, f"{mid}: bbox_min[{i}] {g['bbox_min'][i]} != {mod['bbox_min'][i]}")
            rep.check(abs(g["bbox_max"][i] - mod["bbox_max"][i]) <= 0.011, f"{mid}: bbox_max[{i}] {g['bbox_max'][i]} != {mod['bbox_max'][i]}")
        rep.check(any(mid in n for n in g["node_names"]), f"{mid}: GLB node name does not contain module id")
        rep.check(mod["glb"].endswith(f"{mid}.glb"), f"{mid}: glb path naming")
        total_tris += g["tris"]
        max_slots = max(max_slots, mod["material_slots"])
        lod1 = mod.get("lod1")
        if lod1:
            lod_path = kit_dir / lod1["glb"]
            referenced_glbs.add(lod_path.name)
            if rep.check(lod_path.is_file(), f"{mid}: missing LOD1 {lod1['glb']}"):
                rep.check(lod_path.stat().st_size == lod1["glb_bytes"], f"{mid}: LOD1 glb_bytes mismatch")
                try:
                    gl = glb_summary(lod_path)
                except Exception as exc:
                    rep.errors.append(f"{mid}: LOD1 parse failed: {exc}")
                    gl = None
                if gl:
                    rep.check(gl["tris"] == lod1["tris"], f"{mid}: LOD1 tris {gl['tris']} != manifest {lod1['tris']}")
                    rep.check(gl["tris"] < mod["tris"], f"{mid}: LOD1 is not lighter than LOD0")
                    rep.check(set(gl["materials"]).issubset(set(mod["materials"])), f"{mid}: LOD1 adds materials")
                    for prim in gl["prims"]:
                        for attr in REQUIRED_ATTRS:
                            rep.check(attr in prim["attributes"], f"{mid}: LOD1 primitive missing {attr}")
                    total_lod1 += gl["tris"]

    on_disk = {p.name for p in (kit_dir / "glb").glob("*.glb")}
    rep.check(on_disk == referenced_glbs, f"orphan/unreferenced GLBs: {sorted(on_disk ^ referenced_glbs)}")

    # --- stray editor/temp files and provenance doc ---
    bad_suffixes = (".import", ".uid", ".tmp", ".blend1", ".pyc")
    stray = [str(p.relative_to(kit_dir)) for p in kit_dir.rglob("*") if p.is_file() and p.suffix in bad_suffixes]
    rep.check(not stray, f"stray editor/temp files in kit dir: {stray}")
    rep.check((kit_dir / "PROVENANCE.md").is_file(), "missing PROVENANCE.md")
    prov = (kit_dir / "PROVENANCE.md").read_text(encoding="utf-8") if (kit_dir / "PROVENANCE.md").is_file() else ""
    for mname, m in materials.items():
        rep.check(m["source_url"] in prov, f"PROVENANCE.md missing source URL for {mname}")
        rep.check("CC0-1.0" in prov, "PROVENANCE.md missing CC0-1.0 declaration")

    # --- summary consistency ---
    summary = manifest.get("summary", {})
    rep.check(summary.get("module_count") == len(modules), "summary module_count mismatch")
    rep.check(summary.get("total_tris_lod0") == total_tris, "summary total_tris_lod0 mismatch")
    rep.check(summary.get("over_budget") == [], "summary over_budget not empty")
    rep.check(summary.get("max_material_slots") == max_slots and max_slots <= max_material_slots, "summary max_material_slots mismatch")
    rep.check(summary.get("max_colliders_per_module", 99) <= max_colliders, "summary max colliders exceeds limit")
    rep.check(summary.get("total_glb_bytes") == sum(m["glb_bytes"] for m in modules), "summary total_glb_bytes mismatch")
    rep.check(summary.get("lod1_count") == sum(1 for m in modules if m.get("lod1")), "summary lod1_count mismatch")

    categories: Dict[str, int] = {}
    for mod in modules:
        categories[mod["category"]] = categories.get(mod["category"], 0) + 1

    rep.info(f"modules={len(modules)} categories={categories}")
    rep.info(f"tris_lod0_total={total_tris} tris_lod1_total={total_lod1} max_material_slots={max_slots}")
    rep.info(f"glb_bytes={sum(m['glb_bytes'] for m in modules)} lod1_glb_bytes={summary.get('total_lod1_glb_bytes')} texture_bytes={total_tex_bytes}")
    rep.info(f"lod1_modules={summary.get('lod1_count')} colliders_max={summary.get('max_colliders_per_module')}")
    if rep.errors:
        rep.info(f"FAIL {len(rep.errors)} error(s):")
        rep.lines.extend(f"  - {e}" for e in rep.errors)
        return 1, "\n".join(rep.lines)
    rep.info("PASS trench kit manifest, GLBs, budgets, textures and provenance validated")
    return 0, "\n".join(rep.lines)


def main() -> int:
    code, text = validate()
    print(text)
    return code


if __name__ == "__main__":
    sys.exit(main())
