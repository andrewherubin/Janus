"""Minimal pure-stdlib GLB reader/writer helpers for the WW1 weapon pipeline.

Used by build_weapons.py (inside Blender) to externalise baked PNG textures out
of the GLB binary and by validate_assets.py to inspect committed GLBs.
"""

from __future__ import annotations

import json
import struct
from pathlib import Path

GLB_MAGIC = 0x46546C67
CHUNK_JSON = 0x4E4F534A
CHUNK_BIN = 0x004E4942


def read_glb(path: Path) -> tuple[dict, bytes]:
    data = Path(path).read_bytes()
    magic, version, length = struct.unpack_from("<4sII", data, 0)
    if magic != b"glTF" or version != 2 or length != len(data):
        raise ValueError(f"{path}: not a valid GLB v2 container")
    offset = 12
    doc = None
    binary = b""
    while offset < length:
        chunk_len, chunk_type = struct.unpack_from("<II", data, offset)
        chunk = data[offset + 8 : offset + 8 + chunk_len]
        offset += 8 + chunk_len
        if chunk_type == CHUNK_JSON:
            doc = json.loads(chunk.decode("utf-8"))
        elif chunk_type == CHUNK_BIN:
            binary = chunk
    if doc is None:
        raise ValueError(f"{path}: missing JSON chunk")
    return doc, binary


def write_glb(path: Path, doc: dict, binary: bytes) -> None:
    json_bytes = json.dumps(doc, separators=(",", ":")).encode("utf-8")
    json_bytes += b" " * ((4 - len(json_bytes) % 4) % 4)
    bin_bytes = bytes(binary) + b"\x00" * ((4 - len(binary) % 4) % 4)
    total = 12 + 8 + len(json_bytes) + (8 + len(bin_bytes) if bin_bytes else 0)
    out = bytearray()
    out += struct.pack("<4sII", b"glTF", 2, total)
    out += struct.pack("<II", len(json_bytes), CHUNK_JSON) + json_bytes
    if bin_bytes:
        out += struct.pack("<II", len(bin_bytes), CHUNK_BIN) + bin_bytes
    Path(path).write_bytes(bytes(out))


def externalize_images(glb_path: Path, uri_by_image_name: dict[str, str]) -> dict:
    """Move embedded image bufferViews out of the GLB and reference PNG URIs."""
    path = Path(glb_path)
    doc, binary = read_glb(path)
    images = doc.get("images", [])
    removed = set()
    for img in images:
        if "bufferView" in img:
            name = img.get("name", "")
            if name not in uri_by_image_name:
                raise KeyError(f"no external URI mapping for image {name!r}")
            removed.add(img["bufferView"])
            del img["bufferView"]
            img["uri"] = uri_by_image_name[name]
    if not removed:
        return doc

    # any other reference to removed views (extensions) is rejected loudly
    referenced = set()
    for acc in doc.get("accessors", []):
        if "bufferView" in acc:
            referenced.add(acc["bufferView"])
        sparse = acc.get("sparse")
        if sparse:
            referenced.add(sparse["indices"]["bufferView"])
            referenced.add(sparse["values"]["bufferView"])
    for skin in doc.get("skins", []):
        if "inverseBindMatrices" in skin:
            referenced.add(skin["inverseBindMatrices"])
    stray = removed & referenced
    if stray:
        raise ValueError(f"removed image bufferViews still referenced: {sorted(stray)}")

    old_views = doc.get("bufferViews", [])
    new_views = []
    new_binary = bytearray()
    remap = {}
    for old_index, view in enumerate(old_views):
        if old_index in removed and old_index not in referenced:
            continue
        if old_index in removed:
            raise ValueError("internal error: referenced view in removed set")
        start = view.get("byteOffset", 0)
        length = view["byteLength"]
        pad = (4 - len(new_binary) % 4) % 4
        new_binary += b"\x00" * pad
        remap[old_index] = len(new_views)
        chunk = binary[start : start + length]
        if "byteStride" in view:
            new_view = dict(view)
            new_view["byteOffset"] = len(new_binary)
        else:
            new_view = dict(view)
            new_view["byteOffset"] = len(new_binary)
        new_views.append(new_view)
        new_binary += chunk
    for acc in doc.get("accessors", []):
        if "bufferView" in acc:
            acc["bufferView"] = remap[acc["bufferView"]]
    for skin in doc.get("skins", []):
        if "inverseBindMatrices" in skin:
            skin["inverseBindMatrices"] = remap[skin["inverseBindMatrices"]]
    doc["bufferViews"] = new_views
    if doc.get("buffers"):
        doc["buffers"][0]["byteLength"] = len(new_binary)
        doc["buffers"][0].pop("uri", None)
    write_glb(path, doc, bytes(new_binary))
    return doc


def node_local_matrix(node: dict):
    """Return a 4x4 row-major list for a glTF node's local transform."""
    if "matrix" in node:
        m = node["matrix"]
        return [[m[c * 4 + r] for c in range(4)] for r in range(4)]

    def ident():
        return [[1.0 if i == j else 0.0 for j in range(4)] for i in range(4)]

    def mul(a, b):
        return [[sum(a[i][k] * b[k][j] for k in range(4)) for j in range(4)] for i in range(4)]

    out = ident()
    if "translation" in node:
        tx, ty, tz = node["translation"]
        out = mul(out, [[1, 0, 0, tx], [0, 1, 0, ty], [0, 0, 1, tz], [0, 0, 0, 1]])
    if "rotation" in node:
        x, y, z, w = node["rotation"]
        rot = [
            [1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w), 0],
            [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w), 0],
            [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y), 0],
            [0, 0, 0, 1],
        ]
        out = mul(out, rot)
    if "scale" in node:
        sx, sy, sz = node["scale"]
        out = mul(out, [[sx, 0, 0, 0], [0, sy, 0, 0], [0, 0, sz, 0], [0, 0, 0, 1]])
    return out


def node_world_positions(doc: dict) -> dict[str, tuple[float, float, float]]:
    nodes = doc.get("nodes", [])
    world: dict[int, list[list[float]]] = {}

    def visit(index: int, parent_mat):
        node = nodes[index]
        local = node_local_matrix(node)
        mat = [[sum(parent_mat[i][k] * local[k][j] for k in range(4)) for j in range(4)] for i in range(4)]
        world[index] = mat
        for child in node.get("children", []):
            visit(child, mat)

    def ident():
        return [[1.0 if i == j else 0.0 for j in range(4)] for i in range(4)]

    scenes = doc.get("scenes", [])
    if scenes:
        for root in scenes[0].get("nodes", []):
            visit(root, ident())
    else:
        for child in doc.get("scenes", [{}])[0].get("nodes", []):
            visit(child, ident())
    result = {}
    for index, node in enumerate(nodes):
        if index in world:
            mat = world[index]
            result[node.get("name", f"node{index}")] = (mat[0][3], mat[1][3], mat[2][3])
    return result
