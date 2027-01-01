"""Deterministic WW1 structural performance budget validator.

Reads numeric limits from docs/design/ww1_standards.json and checks committed
terrain, shader, trench kit, character, weapon, integrated-bay look-dev source,
station list and (when present) the committed 1080p baseline. Pure stdlib, no
GPU or Godot required; safe for dev.py verify and headless CI.
"""

from __future__ import annotations

import argparse
import json
import re
import struct
import sys
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

REPO_ROOT = Path(__file__).resolve().parents[2]
STANDARDS_REL = Path("docs/design/ww1_standards.json")
TERRAIN_PREFIX = "terrain_patch_128m"
EXPECTED_STATIONS = [
    "inside_trench_bay",
    "over_the_top",
    "nml_combat",
    "duo_closeup",
    "weapons_gear",
    "first_person_trench",
    "bay1_dugout",
    "overview_bay",
]
RIFLE_PARTS = ("Bolt", "Trigger", "Magazine", "Sling", "RearSight", "FrontSight")
GRENADE_PARTS = ("Lever", "SafetyPin")
GRENADE_SOCKETS = ("right_hand_grip", "left_hand_grip", "pin_pull", "lever_pivot")
REQUIRED_WEAPONS = ("smle_no1_mk3", "gewehr_98", "mills_no5")


def _check(errors: List[str], condition: bool, message: str) -> bool:
    if not condition:
        errors.append(message)
    return bool(condition)


def _load_json(path: Path, errors: List[str], label: str) -> Dict[str, Any]:
    if not path.is_file():
        errors.append(f"{label}: missing {path}")
        return {}
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        errors.append(f"{label}: invalid JSON ({exc})")
        return {}
    if not isinstance(data, dict):
        errors.append(f"{label}: JSON root must be an object")
        return {}
    return data


def _png_size(path: Path) -> Tuple[int, int]:
    header = path.read_bytes()[:24]
    if header[:8] != b"\x89PNG\r\n\x1a\n" or header[12:16] != b"IHDR":
        raise ValueError(f"{path.name} is not a PNG")
    return struct.unpack(">II", header[16:24])


def _jpeg_size(path: Path) -> Tuple[int, int]:
    data = path.read_bytes()
    if data[:2] != b"\xff\xd8":
        raise ValueError(f"{path.name} is not a JPEG")
    i = 2
    n = len(data)
    while i + 9 < n:
        if data[i] != 0xFF:
            i += 1
            continue
        marker = data[i + 1]
        if marker in (0xC0, 0xC1, 0xC2, 0xC3, 0xC5, 0xC6, 0xC7, 0xC9, 0xCA, 0xCB, 0xCD, 0xCE, 0xCF):
            h, w = struct.unpack(">HH", data[i + 5 : i + 9])
            return w, h
        if marker in (0xD8, 0xD9) or 0xD0 <= marker <= 0xD7:
            i += 2
            continue
        seg_len = struct.unpack(">H", data[i + 2 : i + 4])[0]
        if seg_len < 2:
            break
        i += 2 + seg_len
    raise ValueError(f"{path.name} has no JPEG SOF marker")


def _hdr_size(path: Path) -> Tuple[int, int]:
    head = path.read_bytes()[:4096].decode("latin-1", errors="replace")
    match = re.search(r"-Y\s+(\d+)\s+\+X\s+(\d+)", head)
    if match:
        return int(match.group(2)), int(match.group(1))
    match = re.search(r"\+Y\s+(\d+)\s+\+X\s+(\d+)", head)
    if match:
        return int(match.group(2)), int(match.group(1))
    raise ValueError(f"{path.name} has no Radiance resolution line")


def _image_size(path: Path) -> Tuple[int, int]:
    suffix = path.suffix.lower()
    if suffix == ".png":
        return _png_size(path)
    if suffix in (".jpg", ".jpeg"):
        return _jpeg_size(path)
    if suffix == ".hdr":
        return _hdr_size(path)
    raise ValueError(f"unsupported image type: {path.name}")


def _mesh_tris(path: Path, magic: bytes) -> int:
    data = path.read_bytes()
    if data[:4] != magic:
        raise ValueError(f"{path.name}: bad magic {data[:4]!r}")
    vcount, icount = struct.unpack_from("<II", data, 4)
    color_bytes = vcount * 16 if magic == b"JTM1" else 0
    expected = 12 + vcount * 12 + vcount * 12 + color_bytes + icount * 4
    if len(data) != expected:
        raise ValueError(f"{path.name}: size {len(data)} != expected {expected}")
    return icount // 3


def _read_glb_json(path: Path) -> Dict[str, Any]:
    data = path.read_bytes()
    if len(data) < 20:
        raise ValueError(f"{path.name}: GLB too small")
    magic, version, length = struct.unpack_from("<III", data, 0)
    if magic != 0x46546C67 or version != 2:
        raise ValueError(f"{path.name}: not a GLB v2 file")
    offset = 12
    doc: Optional[Dict[str, Any]] = None
    while offset + 8 <= length:
        clen, ctype = struct.unpack_from("<II", data, offset)
        chunk = data[offset + 8 : offset + 8 + clen]
        offset += 8 + clen
        if ctype == 0x4E4F534A:
            doc = json.loads(chunk.decode("utf-8"))
    if doc is None:
        raise ValueError(f"{path.name}: missing JSON chunk")
    return doc


def _glb_stats(path: Path) -> Dict[str, Any]:
    doc = _read_glb_json(path)
    accessors = doc.get("accessors", [])
    tris = 0
    for mesh in doc.get("meshes", []):
        for prim in mesh.get("primitives", []):
            if prim.get("mode", 4) != 4:
                continue
            attrs = prim.get("attributes", {})
            if "indices" in prim:
                tris += int(accessors[prim["indices"]]["count"]) // 3
            elif "POSITION" in attrs:
                tris += int(accessors[attrs["POSITION"]]["count"]) // 3
    nodes = doc.get("nodes", [])
    node_names = [str(n.get("name", "")) for n in nodes]
    socket_names = {str(n.get("name", "")) for n in nodes if "mesh" not in n}
    part_names = {str(n.get("name", "")) for n in nodes if "mesh" in n}
    joint_indices = set()
    for skin in doc.get("skins", []):
        for joint in skin.get("joints", []):
            joint_indices.add(int(joint))
    finger_bones = 0
    for index in joint_indices:
        if 0 <= index < len(nodes):
            name = str(nodes[index].get("name", ""))
            if name.startswith(("thumb_", "index_", "middle_", "ring_", "pinky_")):
                finger_bones += 1
    material_names = [str(m.get("name", "")) for m in doc.get("materials", [])]
    return {
        "doc": doc,
        "tris": tris,
        "node_names": node_names,
        "socket_names": socket_names,
        "part_names": part_names,
        "materials": material_names,
        "bones": len(joint_indices),
        "finger_bones": finger_bones,
        "images": len(doc.get("images", [])),
        "textures": len(doc.get("textures", [])),
    }


def _gd_functions(text: str) -> Dict[str, str]:
    functions: Dict[str, str] = {}
    current = ""
    lines: List[str] = []
    for line in text.splitlines():
        match = re.match(r"^func\s+([A-Za-z_][A-Za-z0-9_]*)\s*\(", line)
        if match:
            if current:
                functions[current] = "\n".join(lines)
            current = match.group(1)
            lines = [line]
        elif current:
            lines.append(line)
    if current:
        functions[current] = "\n".join(lines)
    return functions


def check_terrain_shader(text: str, standards: Dict[str, Any], errors: List[str]) -> Dict[str, int]:
    terrain = standards["terrain"]
    max_samples = int(terrain["shader_texture_samples_max"])
    code = "\n".join(line.split("//", 1)[0] for line in text.splitlines())
    fetches = len(re.findall(r"\btexture(?:Grad|Lod)?\s*\(", code))
    samplers = len(re.findall(r"\buniform\s+sampler2D\b", code))
    _check(errors, fetches <= max_samples, f"terrain shader has {fetches} texture fetches (max {max_samples})")
    _check(errors, samplers <= max_samples, f"terrain shader has {samplers} sampler uniforms (max {max_samples})")
    if terrain.get("fragment_fbm_allowed") is False:
        for banned in ("fbm", "value_noise", "hash21", "hash31", "rand("):
            _check(errors, banned not in code, f"terrain shader contains banned procedural noise {banned!r}")
    _check(errors, "depth_draw_opaque" in code, "terrain shader must use depth_draw_opaque (opaque ground)")
    _check(errors, "discard" not in code, "terrain shader must not discard/alpha-test ground")
    _check(errors, "blend_add" not in code and "blend_sub" not in code, "terrain shader must not be additive/subtractive")
    _check(errors, "ALPHA" not in code, "terrain shader must not write alpha transparency")
    return {"fetches": fetches, "samplers": samplers}


def check_integrated_bay_source(
    text: str,
    standards: Dict[str, Any],
    palette_count: int,
    errors: List[str],
) -> Dict[str, int]:
    render = standards["render_budget"]
    lookdev_budget = render.get("lookdev", {})
    mesh_max = int(lookdev_budget.get("mesh_instances_max", 5))
    overlay_allowed = int(lookdev_budget.get("ground_overlay_layers_allowed", 0))
    world_materials_max = int(render.get("materials", {}).get("world_palette_max", 50))
    for banned in ("ground_patch", "terrain_ground.gdshader", "PlaneMesh.new(", "QuadMesh.new(", "SurfaceTool.new("):
        _check(errors, banned not in text, f"integrated bay source contains banned world/overlay construct {banned!r}")
    mesh_new_calls = len(re.findall(r"\bMeshInstance3D\.new\s*\(", text))
    _check(
        errors,
        mesh_new_calls <= mesh_max,
        f"integrated bay creates {mesh_new_calls} MeshInstance3D nodes (max {mesh_max}; extra overlay meshes are banned)",
    )
    if overlay_allowed == 0:
        _check(errors, "ground_patch" not in text, "integrated bay must not create transparent ground overlays")
    load_calls = re.findall(r"_load_mesh_bin\(([^\n]*)\)", text)
    load_calls = [call for call in load_calls if "path:" not in call]
    _check(
        errors,
        len(load_calls) <= mesh_max,
        f"integrated bay loads {len(load_calls)} binary meshes (max {mesh_max})",
    )
    for call in load_calls:
        _check(
            errors,
            "terrain_patch_128m." in call,
            f"integrated bay binary mesh load must reference committed terrain_patch_128m data, got {call[:80]!r}",
        )
    _check(errors, "SHADER_TERRAIN" in text and "SHADER_WATER" in text, "integrated bay must use terrain + separate water shaders")
    _check(errors, palette_count <= world_materials_max, f"kit palette {palette_count} > world palette cap {world_materials_max}")
    functions = _gd_functions(text)
    material_ctor = re.compile(r"\b(?:ORMMaterial3D|StandardMaterial3D|ShaderMaterial|PanoramaSkyMaterial)\.new\s*\(")
    allowed_material_functions = {"_build_environment", "_build_terrain", "_build_water", "_load_kit_manifest"}
    for fname, body in functions.items():
        if material_ctor.search(body) and fname not in allowed_material_functions:
            errors.append(f"integrated bay creates materials inside disallowed function {fname} (per-instance material explosion)")
    orm_ctors = len(re.findall(r"\bORMMaterial3D\.new\s*\(", text))
    _check(errors, orm_ctors <= 1, f"integrated bay creates ORMMaterial3D in {orm_ctors} places; palette must be shared")
    for fname in ("_spawn_kit", "_spawn_soldier"):
        body = functions.get(fname, "")
        _check(errors, bool(body), f"integrated bay missing shared-instance function {fname}")
        _check(errors, ".duplicate()" in body, f"{fname} must duplicate a cached shared scene/mesh/material")
        _check(errors, not material_ctor.search(body), f"{fname} must not construct materials per instance")
    kit_base = functions.get("_kit_base", "")
    _check(errors, "_kit_scene_cache" in kit_base, "_kit_base must cache and share loaded kit scenes/materials")
    array_mesh_allowed = {"_load_mesh_bin", "_sanitize_character_gear_weights"}
    for fname, body in functions.items():
        if "ArrayMesh.new(" in body and fname not in array_mesh_allowed:
            errors.append(f"integrated bay constructs ArrayMesh in {fname}; world meshes must be committed binaries/GLBs")
    return {
        "mesh_new_calls": mesh_new_calls,
        "binary_mesh_loads": len(load_calls),
        "orm_constructors": orm_ctors,
        "material_functions": len(allowed_material_functions),
    }


def check_baseline(data: Dict[str, Any], standards: Dict[str, Any], errors: List[str]) -> Dict[str, Any]:
    frame = standards["frame_budget_ms"]
    render = standards["render_budget"]
    draws = render["draw_calls"]
    prims = render["primitives"]
    vram = render["texture_vram_mb"]
    nodes = render["nodes"]
    meta = data.get("metadata", {})
    _check(errors, data.get("schema") == "janus-perf-probe-v1", "baseline schema must be janus-perf-probe-v1")
    _check(errors, data.get("skipped") is False, "baseline must not be a skipped probe")
    _check(errors, meta.get("width") == 1920 and meta.get("height") == 1080, "baseline must be 1920x1080")
    _check(errors, meta.get("tier") == "High", "baseline tier must be High")
    _check(errors, meta.get("vsync") is False, "baseline must record vsync off")
    _check(errors, int(meta.get("warmup_frames", 0)) >= 1, "baseline must record warm-up frames")
    _check(errors, int(meta.get("measured_frames", 0)) >= 60, "baseline must measure at least 60 frames")
    _check(errors, bool(meta.get("gpu")), "baseline must record GPU name")
    _check(errors, bool(meta.get("godot_version")), "baseline must record Godot version")
    _check(errors, bool(meta.get("date_utc")), "baseline must record capture date")
    _check(errors, bool(meta.get("caveats")), "baseline must record caveats")
    stations = data.get("stations", [])
    _check(errors, isinstance(stations, list) and len(stations) == len(EXPECTED_STATIONS), "baseline must contain all 8 stations")
    by_name = {str(s.get("station", "")): s for s in stations if isinstance(s, dict)}
    _check(errors, set(by_name) == set(EXPECTED_STATIONS), "baseline station names must match the integrated bay station list")
    for name in EXPECTED_STATIONS:
        station = by_name.get(name)
        if not station:
            continue
        label = f"baseline {name}"
        for key in (
            "avg_ms", "median_ms", "p95_ms", "p99_ms", "avg_fps", "one_percent_low_fps",
            "draw_calls_avg", "draw_calls_max", "primitives_avg", "primitives_max",
            "objects_avg", "video_mem_mb", "texture_mem_mb", "buffer_mem_mb",
            "process_ms_avg", "physics_ms_avg", "active_nodes",
        ):
            _check(errors, key in station, f"{label}: missing metric {key}")
            if key in station:
                _check(errors, isinstance(station[key], (int, float)), f"{label}: metric {key} must be numeric")
        if not all(key in station for key in ("avg_ms", "p95_ms", "p99_ms", "avg_fps")):
            continue
        _check(errors, float(station["avg_ms"]) <= float(frame["target"]), f"{label}: avg_ms exceeds {frame['target']}")
        _check(errors, float(station["p95_ms"]) <= float(frame["p95_max"]), f"{label}: p95_ms exceeds {frame['p95_max']}")
        _check(errors, float(station["p99_ms"]) <= float(frame["p99_hitch_max"]), f"{label}: p99_ms exceeds {frame['p99_hitch_max']}")
        _check(errors, float(station["avg_fps"]) >= float(frame["min_sustained_fps"]), f"{label}: avg_fps below {frame['min_sustained_fps']}")
        _check(errors, float(station.get("draw_calls_avg", 1e9)) <= float(draws["total_avg_high"]), f"{label}: avg draw calls exceed High avg budget")
        _check(errors, float(station.get("draw_calls_max", 1e9)) <= float(draws["total_peak_high"]), f"{label}: peak draw calls exceed High peak budget")
        _check(errors, float(station.get("primitives_avg", 1e12)) <= float(prims["typical_max"]), f"{label}: primitives exceed typical budget")
        _check(errors, float(station.get("primitives_max", 1e12)) <= float(prims["peak_max"]), f"{label}: peak primitives exceed peak budget")
        objects = float(station.get("objects_max", station.get("objects_avg", 1e9)))
        _check(errors, objects <= float(nodes["rendered_geometry_objects_max"]), f"{label}: rendered objects exceed budget")
        _check(errors, float(station.get("active_nodes", 1e9)) <= float(nodes["scene_tree_max"]), f"{label}: active nodes exceed scene tree budget")
        _check(errors, float(station.get("video_mem_mb", 1e9)) <= float(vram["process_total_max"]), f"{label}: video memory exceeds process budget")
        _check(errors, float(station.get("texture_mem_mb", 1e9)) <= float(vram["textures_max"]), f"{label}: texture memory exceeds budget")
        _check(errors, float(station.get("buffer_mem_mb", 1e9)) <= float(vram["buffers_max"]), f"{label}: buffer memory exceeds budget")
    return {
        "stations": len(stations),
        "worst_avg_ms": max((float(s.get("avg_ms", 0.0)) for s in stations if isinstance(s, dict)), default=0.0),
        "worst_p95_ms": max((float(s.get("p95_ms", 0.0)) for s in stations if isinstance(s, dict)), default=0.0),
    }


def _validate_terrain(root: Path, standards: Dict[str, Any], errors: List[str], summary: Dict[str, Any]) -> None:
    terrain_std = standards["terrain"]
    terrain_dir = root / "game" / "assets" / "eras" / "ww1" / "terrain"
    meta = _load_json(terrain_dir / f"{TERRAIN_PREFIX}.meta.json", errors, "terrain meta")
    if not meta:
        return
    _check(errors, meta.get("schema") == "janus-ww1-terrain-patch-v1", "terrain meta schema mismatch")
    _check(errors, float(meta.get("height_cell_m", 0.0)) == float(terrain_std["heightmap_resolution_m"]), "terrain height resolution drift")
    _check(errors, int(meta.get("height_bits", 0)) == int(terrain_std["heightmap_bits"]), "terrain height bits drift")
    _check(errors, int(meta.get("height_samples", 0)) == 257, "terrain height sample count mismatch")
    try:
        terrain_tris = _mesh_tris(terrain_dir / f"{TERRAIN_PREFIX}.mesh.bin", b"JTM1")
        strip_tris = _mesh_tris(terrain_dir / f"{TERRAIN_PREFIX}.strip.bin", b"JTM1")
        apron_tris = _mesh_tris(terrain_dir / f"{TERRAIN_PREFIX}.apron.bin", b"JTM1")
        shadow_tris = _mesh_tris(terrain_dir / f"{TERRAIN_PREFIX}.shadow.bin", b"JTM1")
        water_tris = _mesh_tris(terrain_dir / f"{TERRAIN_PREFIX}.water.bin", b"JTW1")
    except (OSError, ValueError, struct.error) as exc:
        errors.append(f"terrain mesh parse failed: {exc}")
        return
    typical_max = int(terrain_std["terrain_tris_typical_max"])
    worst_max = int(terrain_std["terrain_tris_worst_max"])
    _check(errors, terrain_tris <= typical_max, f"terrain mesh {terrain_tris} tris > typical max {typical_max}")
    _check(errors, terrain_tris <= worst_max, f"terrain mesh {terrain_tris} tris > hard max {worst_max}")
    render_total = terrain_tris + strip_tris + apron_tris
    _check(errors, render_total <= typical_max, f"terrain render total {render_total} tris > typical max {typical_max}")
    shadow_budget = int(standards["render_budget"]["primitives"]["shadow_triangles_max"])
    shadow_est = (shadow_tris + strip_tris) * 2
    _check(errors, shadow_est <= shadow_budget, f"terrain shadow estimate {shadow_est} > {shadow_budget}")
    _check(errors, water_tris > 0, "separate water mesh is missing/empty")
    if terrain_std.get("separate_water_mesh_required"):
        _check(errors, (terrain_dir / f"{TERRAIN_PREFIX}.water.bin").is_file(), "standards require a separate water mesh")

    runtime_max_px = int(terrain_std["runtime_texture_max_px"])
    for name in ("hero_albedo_rough.png", "hero_normal_height_ao.png", "sec_albedo_rough.png", "sky_overcast_soil_2k.hdr"):
        path = terrain_dir / name
        if not _check(errors, path.is_file(), f"terrain texture missing: {name}"):
            continue
        try:
            w, h = _image_size(path)
        except (OSError, ValueError) as exc:
            errors.append(f"terrain texture unreadable {name}: {exc}")
            continue
        _check(errors, max(w, h) <= runtime_max_px, f"terrain runtime texture {name} {w}x{h} > {runtime_max_px}px")
    for name in (f"{TERRAIN_PREFIX}.splat_hero.bin", f"{TERRAIN_PREFIX}.splat_extra.bin", f"{TERRAIN_PREFIX}.noise.bin"):
        path = terrain_dir / name
        _check(errors, path.is_file() and path.stat().st_size == 512 * 512 * 4, f"{name} control texture must be 512x512 RGBA")
    manifest = _load_json(terrain_dir / "manifest.json", errors, "terrain manifest")
    if manifest:
        layers = manifest.get("layers", [])
        hero = [l for l in layers if l.get("role") == "hero"]
        secondary = [l for l in layers if l.get("role") == "secondary"]
        _check(errors, len(hero) == int(terrain_std["material_layers_hero_2k"]), f"terrain hero layers {len(hero)} != {terrain_std['material_layers_hero_2k']}")
        _check(errors, len(secondary) <= int(terrain_std["material_layers_secondary_1k_max"]), "terrain secondary layers exceed cap")
        _check(errors, len(layers) <= int(terrain_std["material_layers_total_max"]), "terrain material layers exceed total cap")
        _check(errors, len(layers) >= 8, "terrain material layers below adopted 8-layer baseline")
    shader_path = root / "game" / "shaders" / "ww1" / "terrain_ww1.gdshader"
    if _check(errors, shader_path.is_file(), "missing WW1 terrain shader"):
        shader_text = shader_path.read_text(encoding="utf-8")
        shader_info = check_terrain_shader(shader_text, standards, errors)
    else:
        shader_info = {"fetches": 0, "samplers": 0}
    water_shader = root / "game" / "shaders" / "ww1" / "water_puddle.gdshader"
    if _check(errors, water_shader.is_file(), "missing separate WW1 water shader"):
        water_text = water_shader.read_text(encoding="utf-8")
        _check(errors, "hint_depth_texture" in water_text, "water shader must depth-fade shorelines")
        _check(errors, "ALPHA" in water_text, "water shader must blend alpha only on the separate water mesh")
    summary["terrain_tris"] = terrain_tris
    summary["terrain_render_tris"] = render_total
    summary["terrain_shadow_tris_est"] = shadow_est
    summary["terrain_shader_fetches"] = shader_info["fetches"]


def _validate_trench_kit(root: Path, standards: Dict[str, Any], errors: List[str], summary: Dict[str, Any]) -> int:
    kit_dir = root / "game" / "assets" / "eras" / "ww1" / "trench_kit"
    manifest = _load_json(kit_dir / "manifest.json", errors, "trench kit manifest")
    if not manifest:
        return 0
    kit_std = standards["terrain"]["trench_kit"]
    limits = {
        "repeated_module": int(kit_std["module_tris_max"]),
        "sandbag_cluster": int(kit_std["sandbag_cluster_tris_max"]),
        "duckboard": int(kit_std["duckboard_tris_max"]),
        "revetment_panel": int(kit_std["revetment_panel_tris_max"]),
        "unique_ruin_piece": int(kit_std["unique_ruin_piece_tris_max"]),
    }
    max_colliders = int(kit_std["colliders_per_module_max"])
    max_material_slots = int(kit_std.get("material_slots_per_module_max", 3))
    runtime_max_px = int(standards["terrain"]["runtime_texture_max_px"])
    world_materials_max = int(standards["render_budget"].get("materials", {}).get("world_palette_max", 50))
    materials = manifest.get("materials", {})
    _check(errors, len(materials) <= world_materials_max, f"kit palette {len(materials)} > world palette max {world_materials_max}")
    policy_px = int(manifest.get("texture_policy", {}).get("max_resolution_px", runtime_max_px))
    _check(errors, policy_px <= runtime_max_px, f"kit texture policy {policy_px}px > runtime texture max {runtime_max_px}px")
    for mname, mat in materials.items():
        outputs = mat.get("outputs", {})
        for role in ("albedo", "normal", "orm"):
            out = outputs.get(role, {})
            path = kit_dir / str(out.get("file", ""))
            if not _check(errors, path.is_file(), f"kit material {mname}: missing {role} texture"):
                continue
            try:
                w, h = _image_size(path)
            except (OSError, ValueError) as exc:
                errors.append(f"kit material {mname}: unreadable {role} texture ({exc})")
                continue
            _check(errors, max(w, h) <= policy_px, f"kit material {mname}: {role} texture {w}x{h} > {policy_px}px")
    modules = manifest.get("modules", [])
    _check(errors, len(modules) >= 30, f"expected >=30 kit modules, found {len(modules)}")
    seen_ids = set()
    total_tris = 0
    for mod in modules:
        mid = str(mod.get("id", ""))
        _check(errors, mid not in seen_ids, f"duplicate kit module id {mid}")
        seen_ids.add(mid)
        kind = str(mod.get("budget", {}).get("kind", ""))
        if kind not in limits:
            errors.append(f"kit module {mid}: unknown budget kind {kind!r}")
            continue
        limit = limits[kind]
        tris = int(mod.get("tris", 0))
        summary["kit_modules"] = int(summary.get("kit_modules", 0)) + 1
        total_tris += tris
        _check(errors, tris <= limit, f"kit module {mid}: {tris} tris > {kind} limit {limit}")
        slots = int(mod.get("material_slots", 0))
        _check(errors, 1 <= slots <= max_material_slots, f"kit module {mid}: material slots {slots} outside 1..{max_material_slots}")
        _check(errors, slots == len(mod.get("materials", [])), f"kit module {mid}: material slot count mismatch")
        _check(errors, len(mod.get("colliders", [])) <= max_colliders, f"kit module {mid}: {len(mod.get('colliders', []))} colliders > {max_colliders}")
        glb_path = kit_dir / str(mod.get("glb", ""))
        if not _check(errors, glb_path.is_file(), f"kit module {mid}: missing GLB {mod.get('glb')}"):
            continue
        try:
            stats = _glb_stats(glb_path)
        except (OSError, ValueError, json.JSONDecodeError, KeyError, struct.error) as exc:
            errors.append(f"kit module {mid}: GLB parse failed ({exc})")
            continue
        _check(errors, stats["tris"] == tris, f"kit module {mid}: GLB tris {stats['tris']} != manifest {tris}")
        _check(errors, sorted(stats["materials"]) == sorted(str(m) for m in mod.get("materials", [])), f"kit module {mid}: GLB materials differ from manifest")
        _check(errors, len(stats["materials"]) <= max_material_slots, f"kit module {mid}: GLB material slots exceed {max_material_slots}")
        _check(errors, stats["images"] == 0 and stats["textures"] == 0, f"kit module {mid}: GLB must bind shared external textures only")
        for mat_name in stats["materials"]:
            _check(errors, mat_name in materials, f"kit module {mid}: material {mat_name} not in shared palette")
        lod1 = mod.get("lod1")
        if isinstance(lod1, dict) and lod1.get("glb"):
            lod1_path = kit_dir / str(lod1["glb"])
            if _check(errors, lod1_path.is_file(), f"kit module {mid}: missing LOD1 {lod1['glb']}"):
                try:
                    lod1_stats = _glb_stats(lod1_path)
                except (OSError, ValueError, json.JSONDecodeError, KeyError, struct.error) as exc:
                    errors.append(f"kit module {mid}: LOD1 parse failed ({exc})")
                else:
                    _check(errors, lod1_stats["tris"] < tris, f"kit module {mid}: LOD1 not lighter than LOD0")
                    _check(errors, lod1_stats["tris"] == int(lod1.get("tris", -1)), f"kit module {mid}: LOD1 tris mismatch")
                    _check(errors, set(lod1_stats["materials"]).issubset(set(stats["materials"])), f"kit module {mid}: LOD1 adds materials")
    summary["kit_total_tris"] = total_tris
    summary["kit_palette_materials"] = len(materials)
    return len(materials)


def _validate_characters(root: Path, standards: Dict[str, Any], errors: List[str], summary: Dict[str, Any]) -> None:
    chars_std = standards["characters"]
    chars_root = root / "game" / "assets" / "eras" / "ww1" / "characters"
    runtime_max_px = int(standards["terrain"]["runtime_texture_max_px"])
    bmin = int(chars_std["skeleton_bones_min"])
    bmax = int(chars_std["skeleton_bones_max"])
    fingers = int(chars_std["finger_bones"])
    lod_specs = (
        ("lod0", tuple(chars_std["lod0_tris_target"]), int(chars_std["lod0_tris_hard_cap"]), int(chars_std["material_slots_hard_max"]), int(chars_std["texture_max_px"]["lod0"])),
        ("lod1", tuple(chars_std["lod_tris"]["lod1"]), int(chars_std["lod_tris"]["lod1"][1]), int(chars_std["material_slots_target_max"]), int(chars_std["texture_max_px"]["lod1_lod2"])),
        ("lod2", tuple(chars_std["lod_tris"]["lod2"]), int(chars_std["lod_tris"]["lod2"][1]), 2, int(chars_std["texture_max_px"]["lod1_lod2"])),
    )
    checked = 0
    for faction in ("british", "german"):
        fdir = chars_root / faction
        manifest = _load_json(fdir / "manifest.json", errors, f"{faction} character manifest")
        if not manifest:
            continue
        skel = manifest.get("skeleton", {})
        _check(errors, bmin <= int(skel.get("bone_count", 0)) <= bmax, f"{faction}: skeleton bone_count outside {bmin}..{bmax}")
        _check(errors, int(skel.get("finger_bone_count", 0)) == fingers, f"{faction}: finger bone count must be {fingers}")
        _check(errors, int(skel.get("weight_influences_max", 99)) <= int(chars_std["weights_per_vertex_max"]), f"{faction}: weight influences exceed cap")
        lods = manifest.get("lods", {})
        for lod, target, hard, mat_cap, tex_cap in lod_specs:
            info = lods.get(lod)
            if not isinstance(info, dict):
                errors.append(f"{faction}: manifest missing {lod}")
                continue
            glb_path = fdir / str(info.get("file", ""))
            if not _check(errors, glb_path.is_file(), f"{faction}/{lod}: missing GLB {info.get('file')}"):
                continue
            try:
                stats = _glb_stats(glb_path)
            except (OSError, ValueError, json.JSONDecodeError, KeyError, struct.error) as exc:
                errors.append(f"{faction}/{lod}: GLB parse failed ({exc})")
                continue
            tris = stats["tris"]
            checked += 1
            _check(errors, tris == int(info.get("triangles", -1)), f"{faction}/{lod}: GLB tris {tris} != manifest {info.get('triangles')}")
            _check(errors, target[0] <= tris <= target[1] and tris <= hard, f"{faction}/{lod}: {tris} tris outside target {target[0]}..{target[1]} / hard {hard}")
            mats = len(stats["materials"])
            _check(errors, mats == int(info.get("materials", -1)), f"{faction}/{lod}: GLB material count {mats} != manifest {info.get('materials')}")
            _check(errors, 1 <= mats <= mat_cap, f"{faction}/{lod}: material slots {mats} outside 1..{mat_cap}")
            _check(errors, bmin <= stats["bones"] <= bmax, f"{faction}/{lod}: skeleton bones {stats['bones']} outside {bmin}..{bmax}")
            _check(errors, stats["finger_bones"] == fingers, f"{faction}/{lod}: finger bones {stats['finger_bones']} != {fingers}")
            declared_px = int(info.get("texture_px_max", 0))
            _check(errors, 0 < declared_px <= tex_cap <= runtime_max_px, f"{faction}/{lod}: texture cap {declared_px} invalid for LOD")
        fp_info = lods.get("fp_arms")
        if isinstance(fp_info, dict) and fp_info.get("file"):
            fp_path = fdir / str(fp_info["file"])
            if _check(errors, fp_path.is_file(), f"{faction}: missing FP arms GLB {fp_info['file']}"):
                try:
                    fp_stats = _glb_stats(fp_path)
                except (OSError, ValueError, json.JSONDecodeError, KeyError, struct.error) as exc:
                    errors.append(f"{faction}/fp_arms: GLB parse failed ({exc})")
                else:
                    arm_target = chars_std["first_person_arms_tris_target"]
                    arm_hard = int(chars_std["first_person_arms_tris_hard_cap"])
                    checked += 1
                    _check(errors, fp_stats["tris"] == int(fp_info.get("triangles", -1)), f"{faction}/fp_arms: GLB tris != manifest")
                    _check(errors, arm_target[0] <= fp_stats["tris"] <= arm_hard, f"{faction}/fp_arms: tris {fp_stats['tris']} outside {arm_target[0]}..{arm_hard}")
                    _check(errors, 1 <= len(fp_stats["materials"]) <= 2, f"{faction}/fp_arms: materials {len(fp_stats['materials'])} > 2")
                    _check(errors, bmin <= fp_stats["bones"] <= bmax and fp_stats["finger_bones"] == fingers, f"{faction}/fp_arms: rig incomplete")
        tex_dir = fdir / "textures"
        for tex in sorted(tex_dir.glob("*")):
            if tex.suffix.lower() not in (".png", ".jpg", ".jpeg"):
                continue
            try:
                w, h = _image_size(tex)
            except (OSError, ValueError) as exc:
                errors.append(f"{faction}: unreadable texture {tex.name} ({exc})")
                continue
            name_lower = tex.name.lower()
            limit = int(chars_std["texture_max_px"]["lod1_lod2"]) if ("lod1" in name_lower or "lod2" in name_lower) else int(chars_std["texture_max_px"]["lod0"])
            _check(errors, max(w, h) <= min(limit, runtime_max_px), f"{faction}: texture {tex.name} {w}x{h} > {limit}px")
    summary["character_lods_checked"] = checked


def _validate_weapons(root: Path, standards: Dict[str, Any], errors: List[str], summary: Dict[str, Any]) -> None:
    weapons_std = standards["weapons"]
    weapons_root = root / "game" / "assets" / "eras" / "ww1" / "weapons"
    if weapons_root.is_dir():
        objs = [str(p.relative_to(weapons_root)) for p in weapons_root.rglob("*.obj")]
        _check(errors, not objs, f"procedural OBJ hero weapon files are banned: {objs[:3]}")
    max_px = int(weapons_std["texture_max_px"])
    mat_slots_max = int(weapons_std["material_slots_max"])
    package_bytes_total = 0
    checked = 0
    for wid in REQUIRED_WEAPONS:
        wdir = weapons_root / wid
        manifest = _load_json(wdir / "manifest.json", errors, f"{wid} weapon manifest")
        if not manifest:
            continue
        is_grenade = wid == "mills_no5"
        if is_grenade:
            hero_range = list(weapons_std["pistol_grenade_melee_tris"]["hero"])
            lod1_range = list(weapons_std["pistol_grenade_melee_tris"]["lod1"])
            world_range = list(weapons_std["pistol_grenade_melee_tris"]["world"])
            hard_cap = int(hero_range[1])
            required_parts = GRENADE_PARTS
            required_sockets: Tuple[str, ...] = GRENADE_SOCKETS
        else:
            hero_range = list(weapons_std["hero_lod0_tris_target"])
            lod1_range = list(weapons_std["lod1_tris"])
            world_range = list(weapons_std["world_lod_tris"])
            hard_cap = int(weapons_std["hero_lod0_tris_hard_cap"])
            required_parts = RIFLE_PARTS
            required_sockets = tuple(str(s) for s in weapons_std["required_sockets"])
        specs = (("lod0", hero_range, hard_cap), ("lod1", lod1_range, int(lod1_range[1])), ("world", world_range, int(world_range[1])))
        for lod, target, hard in specs:
            info = manifest.get("lods", {}).get(lod)
            if not isinstance(info, dict):
                errors.append(f"{wid}: manifest missing {lod}")
                continue
            glb_path = wdir / str(info.get("file", ""))
            if not _check(errors, glb_path.is_file(), f"{wid}/{lod}: missing GLB {info.get('file')}"):
                continue
            try:
                stats = _glb_stats(glb_path)
            except (OSError, ValueError, json.JSONDecodeError, KeyError, struct.error) as exc:
                errors.append(f"{wid}/{lod}: GLB parse failed ({exc})")
                continue
            checked += 1
            tris = stats["tris"]
            _check(errors, tris == int(info.get("tris", -1)), f"{wid}/{lod}: GLB tris {tris} != manifest {info.get('tris')}")
            _check(errors, target[0] <= tris <= target[1] and tris <= hard, f"{wid}/{lod}: {tris} tris outside {target[0]}..{target[1]} / hard {hard}")
            mats = len(stats["materials"])
            _check(errors, mats == int(info.get("material_slots", -1)), f"{wid}/{lod}: GLB material count {mats} != manifest {info.get('material_slots')}")
            _check(errors, 1 <= mats <= mat_slots_max, f"{wid}/{lod}: material slots {mats} > {mat_slots_max}")
            declared_px = int(info.get("textures_px", 0))
            _check(errors, 0 < declared_px <= max_px, f"{wid}/{lod}: texture px {declared_px} > {max_px}")
            textures = info.get("textures", {})
            for role in ("albedo", "normal", "orm"):
                tex = textures.get(role)
                if not isinstance(tex, dict):
                    errors.append(f"{wid}/{lod}: manifest missing {role} texture")
                    continue
                tex_path = wdir / str(tex.get("file", ""))
                if not _check(errors, tex_path.is_file(), f"{wid}/{lod}: missing {role} texture {tex.get('file')}"):
                    continue
                try:
                    w, h = _image_size(tex_path)
                except (OSError, ValueError) as exc:
                    errors.append(f"{wid}/{lod}: unreadable {role} texture ({exc})")
                    continue
                _check(errors, max(w, h) <= max_px, f"{wid}/{lod}: {role} texture {w}x{h} > {max_px}px")
                _check(errors, int(tex.get("px", 0)) == w and w == h, f"{wid}/{lod}: {role} texture dimensions differ from manifest")
            for part in required_parts:
                _check(errors, part in stats["part_names"], f"{wid}/{lod}: missing required part node {part}")
            for socket in required_sockets:
                _check(errors, socket in stats["socket_names"], f"{wid}/{lod}: missing required socket node {socket}")
        for socket in manifest.get("sockets", {}):
            # Manifest-declared sockets must exist as nodes in every LOD.
            for lod, _, _ in specs:
                info = manifest.get("lods", {}).get(lod)
                if not isinstance(info, dict) or not info.get("file"):
                    continue
                glb_path = wdir / str(info["file"])
                if not glb_path.is_file():
                    continue
                try:
                    names = set(_glb_stats(glb_path)["socket_names"])
                except Exception:
                    continue
                _check(errors, socket in names, f"{wid}/{lod}: manifest socket {socket} missing from GLB")
        package_bytes_total += sum(p.stat().st_size for p in wdir.rglob("*") if p.is_file())
    text_budget_bytes = int(float(weapons_std["hero_texture_budget_mib_max"]) * 1024 * 1024)
    _check(errors, package_bytes_total <= text_budget_bytes, f"weapon packages {package_bytes_total} bytes > hero budget {text_budget_bytes}")
    summary["weapon_lods_checked"] = checked
    summary["weapon_package_mb"] = round(package_bytes_total / (1024 * 1024), 2)


def _validate_station_list(root: Path, errors: List[str], summary: Dict[str, Any]) -> None:
    path = root / "tools" / "perf" / "stations" / "integrated_bay.json"
    data = _load_json(path, errors, "integrated bay station list")
    if not data:
        return
    _check(errors, data.get("schema") == "janus-perf-stations-v1", "station list schema mismatch")
    _check(errors, str(data.get("scene", "")).startswith("res://"), "station list must reference a res:// scene")
    _check(errors, data.get("width") == 1920 and data.get("height") == 1080, "station list default resolution must be 1920x1080")
    _check(errors, data.get("tier") == "High", "station list default tier must be High")
    _check(errors, data.get("vsync") is False, "station list must disable vsync")
    _check(errors, int(data.get("warmup_frames", 0)) >= 1, "station list must define warm-up frames")
    _check(errors, int(data.get("measured_frames", 0)) >= 60, "station list must define measured frames")
    _check(errors, int(data.get("monitor_settle_ms", 0)) >= 1000, "station list must allow monitor settle time")
    stations = data.get("stations", [])
    names = [str(s.get("name", "")) if isinstance(s, dict) else str(s) for s in stations]
    _check(errors, names == EXPECTED_STATIONS, f"station list must contain the 8 integrated bay stations in order, got {names}")
    _check(errors, bool(data.get("caveats")), "station list must record caveats")
    summary["station_list_count"] = len(names)


def validate_perf_budgets(repo_root: Optional[Path] = None) -> Dict[str, Any]:
    root = Path(repo_root) if repo_root is not None else REPO_ROOT
    errors: List[str] = []
    summary: Dict[str, Any] = {}
    standards_path = root / STANDARDS_REL
    if not standards_path.is_file():
        return {"ok": False, "errors": [f"missing {STANDARDS_REL}"], "summary": summary}
    try:
        standards = json.loads(standards_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        return {"ok": False, "errors": [f"invalid {STANDARDS_REL}: {exc}"], "summary": summary}
    try:
        _validate_terrain(root, standards, errors, summary)
        palette_count = _validate_trench_kit(root, standards, errors, summary)
        _validate_characters(root, standards, errors, summary)
        _validate_weapons(root, standards, errors, summary)
        lab_path = root / "lookdev" / "integrated_bay" / "integrated_bay_lab.gd"
        if _check(errors, lab_path.is_file(), "missing integrated bay lab script"):
            lab_text = lab_path.read_text(encoding="utf-8")
            summary["integrated_bay"] = check_integrated_bay_source(lab_text, standards, palette_count, errors)
        for gd in sorted((root / "lookdev").rglob("*.gd")) if (root / "lookdev").is_dir() else []:
            text = gd.read_text(encoding="utf-8")
            if "ground_patch" in text or "terrain_ground.gdshader" in text:
                errors.append(f"{gd.relative_to(root)} references banned WW2 transparent ground overlays")
        _validate_station_list(root, errors, summary)
        baseline_path = root / "lookdev" / "perf_baselines" / "integrated_bay_1920x1080.json"
        if baseline_path.is_file():
            data = _load_json(baseline_path, errors, "integrated bay baseline")
            if data:
                summary["baseline"] = check_baseline(data, standards, errors)
        else:
            summary["baseline_present"] = False
    except (KeyError, TypeError, ValueError) as exc:
        errors.append(f"validator could not evaluate standards/assets: {exc}")
    return {"ok": not errors, "errors": errors, "summary": summary}


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="Validate WW1 structural performance budgets.")
    parser.add_argument("--repo-root", default=str(REPO_ROOT), help="repository root to validate")
    args = parser.parse_args(argv)
    result = validate_perf_budgets(Path(args.repo_root))
    if not result["ok"]:
        print(f"FAIL WW1 performance budget validation ({len(result['errors'])} errors)")
        for error in result["errors"]:
            print(f"  - {error}")
        return 1
    summary = result["summary"]
    print(
        "PASS WW1 performance budget validation "
        f"(terrain_tris={summary.get('terrain_tris')}, terrain_render_tris={summary.get('terrain_render_tris')}, "
        f"shader_fetches={summary.get('terrain_shader_fetches')}, kit_modules={summary.get('kit_modules')}, "
        f"weapon_lods={summary.get('weapon_lods_checked')}, character_lods={summary.get('character_lods_checked')}, "
        f"baseline_stations={summary.get('baseline', {}).get('stations', 'pending')})"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
