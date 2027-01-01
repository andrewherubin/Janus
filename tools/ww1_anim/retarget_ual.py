"""Retarget CC0 Quaternius Universal Animation Library clips to the WW1 rig.

Pure standard-library Python. Reads the source UAL Standard GLBs from the
local cache and the committed 53-bone WW1 character GLB as the target skeleton
reference, then samples the selected clips at a fixed rate and transfers
rotations/translation to the target rig.

Retarget method:
- Each target bone is mapped to its source bone (identical names except
  root -> Root and Head -> head).
- Rest-pose mismatch (source T-pose vs target A-pose) is resolved with a
  per-bone shortest-arc alignment of the target rest bone axis onto the source
  rest bone axis, preserving the target bone roll.
- At each sample the source bone's world-space rotation delta from its rest is
  applied to the target reference orientation, then converted to target local
  rotations through the target hierarchy.
- Pelvis translation follows scaled source pelvis displacement with a fixed
  height ratio; locomotion clips are in-place (root stays at rest).
- Every clip is sampled uniformly at --fps (default 30) and stored as compact
  per-bone quaternion arrays plus the pelvis position track.

Usage:
  python tools/ww1_anim/retarget_ual.py \
      --char-glb game/assets/eras/ww1/characters/british/british_rifleman_lod0.glb \
      --ual1 "C:/Users/Andrew/.cache/janus-tools/cc0/animations/..." \
      --ual2 "C:/Users/Andrew/.cache/janus-tools/cc0/animations/..." \
      --out C:/Users/Andrew/AppData/Local/Temp/opencode/ww1_anim_work/retargeted.json
"""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import struct
import sys
from dataclasses import dataclass
from pathlib import Path
from typing import Dict, Iterable, List, Optional, Sequence, Tuple

Quat = Tuple[float, float, float, float]
Vec3 = Tuple[float, float, float]

IDENTITY: Quat = (0.0, 0.0, 0.0, 1.0)


@dataclass(frozen=True)
class ClipSpec:
    name: str
    pack: str
    source_clip: str
    loop: bool
    category: str
    tags: Tuple[str, ...]
    description: str
    priority: str
    finger_tracks: bool = True
    ground_align: bool = True


CLIP_SPECS: Tuple[ClipSpec, ...] = (
    ClipSpec(
        "idle_unarmed", "ual1", "Idle_Loop", True, "idle",
        ("p0", "locomotion", "idle"), "Relaxed standing idle with breathing/sway.", "P0",
    ),
    ClipSpec(
        "walk_fwd", "ual1", "Walk_Loop", True, "locomotion",
        ("p0", "locomotion", "forward"), "In-place forward walk cycle.", "P0",
    ),
    ClipSpec(
        "jog_fwd", "ual1", "Jog_Fwd_Loop", True, "locomotion",
        ("p0", "locomotion", "forward"), "In-place forward jog cycle.", "P0",
    ),
    ClipSpec(
        "sprint_fwd", "ual1", "Sprint_Loop", True, "locomotion",
        ("p0", "locomotion", "forward"), "In-place forward sprint cycle.", "P0",
    ),
    ClipSpec(
        "walk_carry_fwd", "ual2", "Walk_Carry_Loop", True, "locomotion",
        ("p1", "locomotion", "carry"), "In-place forward walk with both hands carrying in front.", "P1",
    ),
    ClipSpec(
        "crouch_idle", "ual1", "Crouch_Idle_Loop", True, "idle",
        ("p0", "crouch", "idle"), "Crouched idle loop.", "P0",
    ),
    ClipSpec(
        "crouch_walk_fwd", "ual1", "Crouch_Fwd_Loop", True, "locomotion",
        ("p0", "crouch", "forward"), "In-place crouched forward walk cycle.", "P0",
    ),
    ClipSpec(
        "jump_start", "ual1", "Jump_Start", False, "traversal",
        ("p0", "jump"), "Jump take-off anticipation and launch.", "P0", ground_align=False,
    ),
    ClipSpec(
        "jump_air", "ual1", "Jump_Loop", True, "traversal",
        ("p0", "jump", "air"), "Airborne jump loop.", "P0", ground_align=False,
    ),
    ClipSpec(
        "jump_land", "ual1", "Jump_Land", False, "traversal",
        ("p0", "jump"), "Jump landing and recovery.", "P0", ground_align=False,
    ),
    ClipSpec(
        "climb_up_1m", "ual2", "ClimbUp_1m", False, "traversal",
        ("p0", "climb", "vault"), "One metre ledge climb-up (vault/climb base).", "P0", ground_align=False,
    ),
    ClipSpec(
        "idle_pistol", "ual1", "Pistol_Idle_Loop", True, "combat",
        ("p0", "weapon", "pistol"), "One-handed pistol ready idle loop.", "P0",
    ),
    ClipSpec(
        "aim_pistol", "ual1", "Pistol_Aim_Neutral", False, "combat",
        ("p0", "weapon", "pistol", "aim"), "Pistol aim pose (neutral torso pitch).", "P0",
    ),
    ClipSpec(
        "aim_pistol_up", "ual1", "Pistol_Aim_Up", False, "combat",
        ("p1", "weapon", "pistol", "aim"), "Pistol aim pose angled up.", "P1",
    ),
    ClipSpec(
        "aim_pistol_down", "ual1", "Pistol_Aim_Down", False, "combat",
        ("p1", "weapon", "pistol", "aim"), "Pistol aim pose angled down.", "P1",
    ),
    ClipSpec(
        "shoot_pistol", "ual1", "Pistol_Shoot", False, "combat",
        ("p0", "weapon", "pistol", "shoot"), "Pistol fire recoil and recovery.", "P0",
    ),
    ClipSpec(
        "reload_pistol", "ual1", "Pistol_Reload", False, "combat",
        ("p0", "weapon", "pistol", "reload"), "Pistol magazine reload one-shot.", "P0",
    ),
    ClipSpec(
        "hit_chest", "ual1", "Hit_Chest", False, "reaction",
        ("p0", "hit", "flinch"), "Chest hit flinch.", "P0",
    ),
    ClipSpec(
        "hit_head", "ual1", "Hit_Head", False, "reaction",
        ("p0", "hit", "flinch"), "Head hit flinch.", "P0",
    ),
    ClipSpec(
        "hit_knockback", "ual2", "Hit_Knockback", False, "reaction",
        ("p1", "hit", "stagger"), "Knockback stagger from a heavy hit.", "P1", ground_align=False,
    ),
    ClipSpec(
        "death_front", "ual1", "Death01", False, "reaction",
        ("p0", "death"), "Death collapse one-shot.", "P0", ground_align=False,
    ),
    ClipSpec(
        "melee_hook", "ual2", "Melee_Hook", False, "combat",
        ("p1", "melee"), "Short melee strike (bayonet/club base).", "P1",
    ),
    ClipSpec(
        "melee_hook_recover", "ual2", "Melee_Hook_Rec", False, "combat",
        ("p1", "melee"), "Melee strike recovery.", "P1",
    ),
    ClipSpec(
        "overhand_throw", "ual2", "OverhandThrow", False, "combat",
        ("p0", "throw", "grenade"), "Overhand throw (grenade base).", "P0",
    ),
    ClipSpec(
        "interact", "ual1", "Interact", False, "utility",
        ("p1", "interact"), "Reach out and interact one-shot.", "P1",
    ),
)

EXPECTED_TARGET_BONES = (
    "Root", "pelvis", "spine_01", "spine_02", "spine_03", "clavicle_l", "upperarm_l",
    "lowerarm_l", "hand_l", "index_01_l", "index_02_l", "index_03_l", "middle_01_l",
    "middle_02_l", "middle_03_l", "pinky_01_l", "pinky_02_l", "pinky_03_l", "ring_01_l",
    "ring_02_l", "ring_03_l", "thumb_01_l", "thumb_02_l", "thumb_03_l", "clavicle_r",
    "upperarm_r", "lowerarm_r", "hand_r", "index_01_r", "index_02_r", "index_03_r",
    "middle_01_r", "middle_02_r", "middle_03_r", "pinky_01_r", "pinky_02_r", "pinky_03_r",
    "ring_01_r", "ring_02_r", "ring_03_r", "thumb_01_r", "thumb_02_r", "thumb_03_r",
    "neck_01", "head", "thigh_l", "calf_l", "foot_l", "ball_l", "thigh_r", "calf_r",
    "foot_r", "ball_r",
)

SOURCE_ALIASES: Dict[str, str] = {"Root": "root", "head": "Head"}


def qmul(a: Quat, b: Quat) -> Quat:
    ax, ay, az, aw = a
    bx, by, bz, bw = b
    return (
        aw * bx + ax * bw + ay * bz - az * by,
        aw * by - ax * bz + ay * bw + az * bx,
        aw * bz + ax * by - ay * bx + az * bw,
        aw * bw - ax * bx - ay * by - az * bz,
    )


def qconj(q: Quat) -> Quat:
    return (-q[0], -q[1], -q[2], q[3])


def qnorm(q: Quat) -> Quat:
    length = math.sqrt(q[0] * q[0] + q[1] * q[1] + q[2] * q[2] + q[3] * q[3])
    if length < 1e-12:
        return IDENTITY
    return (q[0] / length, q[1] / length, q[2] / length, q[3] / length)


def qrot(q: Quat, v: Vec3) -> Vec3:
    x, y, z, w = q
    vx, vy, vz = v
    ix = w * vx + y * vz - z * vy
    iy = w * vy + z * vx - x * vz
    iz = w * vz + x * vy - y * vx
    iw = -x * vx - y * vy - z * vz
    return (
        ix * w + iw * -x + iy * -z - iz * -y,
        iy * w + iw * -y + iz * -x - ix * -z,
        iz * w + iw * -z + ix * -y - iy * -x,
    )


def qslerp(a: Quat, b: Quat, t: float) -> Quat:
    dot = a[0] * b[0] + a[1] * b[1] + a[2] * b[2] + a[3] * b[3]
    if dot < 0.0:
        b = (-b[0], -b[1], -b[2], -b[3])
        dot = -dot
    if dot > 0.9995:
        return qnorm((
            a[0] + (b[0] - a[0]) * t,
            a[1] + (b[1] - a[1]) * t,
            a[2] + (b[2] - a[2]) * t,
            a[3] + (b[3] - a[3]) * t,
        ))
    theta0 = math.acos(max(-1.0, min(1.0, dot)))
    theta = theta0 * t
    sin_theta0 = math.sin(theta0)
    s0 = math.sin(theta0 - theta) / sin_theta0
    s1 = math.sin(theta) / sin_theta0
    return qnorm((
        a[0] * s0 + b[0] * s1,
        a[1] * s0 + b[1] * s1,
        a[2] * s0 + b[2] * s1,
        a[3] * s0 + b[3] * s1,
    ))


def shortest_arc(a: Vec3, b: Vec3) -> Quat:
    """Return the shortest rotation taking unit vector a to unit vector b."""
    la = math.sqrt(a[0] * a[0] + a[1] * a[1] + a[2] * a[2])
    lb = math.sqrt(b[0] * b[0] + b[1] * b[1] + b[2] * b[2])
    if la < 1e-9 or lb < 1e-9:
        return IDENTITY
    ax, ay, az = a[0] / la, a[1] / la, a[2] / la
    bx, by, bz = b[0] / lb, b[1] / lb, b[2] / lb
    dot = max(-1.0, min(1.0, ax * bx + ay * by + az * bz))
    if dot > 0.999999:
        return IDENTITY
    if dot < -0.999999:
        # 180 degree turn around any axis perpendicular to a
        px, py, pz = 1.0, 0.0, 0.0
        if abs(ax) > 0.9:
            px, py, pz = 0.0, 1.0, 0.0
        cx = ay * pz - az * py
        cy = az * px - ax * pz
        cz = ax * py - ay * px
        cl = math.sqrt(cx * cx + cy * cy + cz * cz)
        return (cx / cl, cy / cl, cz / cl, 0.0)
    cx = ay * bz - az * by
    cy = az * bx - ax * bz
    cz = ax * by - ay * bx
    q = (cx, cy, cz, 1.0 + dot)
    return qnorm(q)


def qaxis_angle(axis: Vec3, radians: float) -> Quat:
    l = math.sqrt(axis[0] * axis[0] + axis[1] * axis[1] + axis[2] * axis[2])
    if l < 1e-12:
        return IDENTITY
    s = math.sin(radians * 0.5) / l
    return (axis[0] * s, axis[1] * s, axis[2] * s, math.cos(radians * 0.5))


def q_from_gltf_xyz_euler(deg: Vec3) -> Quat:
    x, y, z = (math.radians(v) * 0.5 for v in deg)
    cx, sx = math.cos(x), math.sin(x)
    cy, sy = math.cos(y), math.sin(y)
    cz, sz = math.cos(z), math.sin(z)
    return qnorm((
        sx * cy * cz + cx * sy * sz,
        cx * sy * cz - sx * cy * sz,
        cx * cy * sz + sx * sy * cz,
        cx * cy * cz - sx * sy * sz,
    ))


def read_glb(path: Path, load_buffer: bool = True) -> Tuple[dict, bytes]:
    data = path.read_bytes()
    if len(data) < 20:
        raise ValueError(f"{path}: not a GLB file")
    magic, version, length = struct.unpack_from("<4sII", data, 0)
    if magic != b"glTF" or version != 2:
        raise ValueError(f"{path}: unsupported GLB header")
    offset = 12
    document = None
    binary = b""
    while offset < min(length, len(data)):
        chunk_len, chunk_type = struct.unpack_from("<II", data, offset)
        chunk = data[offset + 8: offset + 8 + chunk_len]
        if chunk_type == 0x4E4F534A:
            document = json.loads(chunk.decode("utf-8"))
        elif chunk_type == 0x004E4942 and load_buffer:
            binary = chunk
        offset += 8 + chunk_len
    if document is None:
        raise ValueError(f"{path}: JSON chunk missing")
    return document, binary


def accessor_values(document: dict, binary: bytes, accessor_index: int) -> List[Tuple[float, ...]]:
    accessor = document["accessors"][accessor_index]
    view = document["bufferViews"][accessor["bufferView"]]
    base = view.get("byteOffset", 0) + accessor.get("byteOffset", 0)
    component_type = accessor["componentType"]
    if component_type != 5126:
        raise ValueError(f"unsupported animation accessor component type {component_type}")
    ncomp = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[accessor["type"]]
    stride = view.get("byteStride", ncomp * 4)
    values: List[Tuple[float, ...]] = []
    for i in range(accessor["count"]):
        raw = struct.unpack_from("<" + "f" * ncomp, binary, base + i * stride)
        values.append(tuple(float(x) for x in raw))
    return values


@dataclass
class GltfSkeleton:
    path: Path
    document: dict
    binary: bytes
    node_names: List[str]
    parent: Dict[int, int]
    order: List[int]
    rest_t: Dict[int, Vec3]
    rest_r: Dict[int, Quat]
    name_to_node: Dict[str, int]
    joint_nodes: List[int]

    @classmethod
    def load(cls, path: Path) -> "GltfSkeleton":
        document, binary = read_glb(path)
        nodes = document["nodes"]
        parent: Dict[int, int] = {}
        order: List[int] = []
        for index, node in enumerate(nodes):
            for child in node.get("children", []):
                parent[child] = index
        stack = list(document["scenes"][document.get("scene", 0)]["nodes"])
        stack.reverse()
        while stack:
            node_idx = stack.pop()
            order.append(node_idx)
            children = nodes[node_idx].get("children", [])
            stack.extend(reversed(children))
        rest_t: Dict[int, Vec3] = {}
        rest_r: Dict[int, Quat] = {}
        for index, node in enumerate(nodes):
            t = node.get("translation", [0.0, 0.0, 0.0])
            r = node.get("rotation", [0.0, 0.0, 0.0, 1.0])
            rest_t[index] = (float(t[0]), float(t[1]), float(t[2]))
            rest_r[index] = qnorm((float(r[0]), float(r[1]), float(r[2]), float(r[3])))
        name_to_node: Dict[str, int] = {}
        for index, node in enumerate(nodes):
            name = node.get("name")
            if name is not None and name not in name_to_node:
                name_to_node[str(name)] = index
        joint_nodes: List[int] = []
        skins = document.get("skins", [])
        if skins:
            joint_nodes = [int(j) for j in skins[0].get("joints", [])]
        return cls(
            path=path, document=document, binary=binary, node_names=[str(n.get("name", "")) for n in nodes],
            parent=parent, order=order, rest_t=rest_t, rest_r=rest_r, name_to_node=name_to_node,
            joint_nodes=joint_nodes,
        )

    def rest_world(self) -> Tuple[Dict[int, Vec3], Dict[int, Quat]]:
        wpos: Dict[int, Vec3] = {}
        wrot: Dict[int, Quat] = {}
        for node in self.order:
            t = self.rest_t[node]
            r = self.rest_r[node]
            p = self.parent.get(node)
            if p is None:
                wpos[node] = t
                wrot[node] = r
            else:
                pr = wrot[p]
                rotated = qrot(pr, t)
                pp = wpos[p]
                wpos[node] = (pp[0] + rotated[0], pp[1] + rotated[1], pp[2] + rotated[2])
                wrot[node] = qmul(pr, r)
        return wpos, wrot

    def animation(self, name: str) -> dict:
        for anim in self.document.get("animations", []):
            if anim.get("name") == name:
                return anim
        raise KeyError(f"animation {name!r} not found in {self.path.name}")

    def clip_duration(self, name: str) -> float:
        anim = self.animation(name)
        duration = 0.0
        for sampler in anim["samplers"]:
            accessor = self.document["accessors"][sampler["input"]]
            mx = accessor.get("max")
            if mx:
                duration = max(duration, float(mx[0]))
        return duration

    def sample_clip(self, name: str, times: Sequence[float]) -> Tuple[Dict[int, Vec3], Dict[int, Quat]]:
        anim = self.animation(name)
        channels: Dict[Tuple[int, str], Tuple[List[float], List[Tuple[float, ...]]]] = {}
        for channel in anim["channels"]:
            target = channel["target"]
            sampler = anim["samplers"][channel["sampler"]]
            interpolation = sampler.get("interpolation", "LINEAR")
            if interpolation != "LINEAR":
                raise ValueError(f"{name}: unsupported interpolation {interpolation}")
            path = target["path"]
            if path not in ("translation", "rotation"):
                continue
            node = int(target["node"])
            key_times = [float(v[0]) for v in accessor_values(self.document, self.binary, sampler["input"])]
            key_values = accessor_values(self.document, self.binary, sampler["output"])
            channels[(node, path)] = (key_times, key_values)

        def eval_channel(key_times: List[float], key_values: List[Tuple[float, ...]], t: float, is_rot: bool):
            if t <= key_times[0]:
                value = key_values[0]
                return qnorm((value[0], value[1], value[2], value[3])) if is_rot else (value[0], value[1], value[2])
            if t >= key_times[-1]:
                value = key_values[-1]
                return qnorm((value[0], value[1], value[2], value[3])) if is_rot else (value[0], value[1], value[2])
            lo = 0
            hi = len(key_times) - 1
            while hi - lo > 1:
                mid = (lo + hi) // 2
                if key_times[mid] <= t:
                    lo = mid
                else:
                    hi = mid
            span = key_times[hi] - key_times[lo]
            alpha = 0.0 if span <= 1e-9 else (t - key_times[lo]) / span
            a = key_values[lo]
            b = key_values[hi]
            if is_rot:
                qa = qnorm((a[0], a[1], a[2], a[3]))
                qb = qnorm((b[0], b[1], b[2], b[3]))
                return qslerp(qa, qb, alpha)
            return (
                a[0] + (b[0] - a[0]) * alpha,
                a[1] + (b[1] - a[1]) * alpha,
                a[2] + (b[2] - a[2]) * alpha,
            )

        local_t: List[Dict[int, Vec3]] = []
        local_r: List[Dict[int, Quat]] = []
        for t in times:
            lt = dict(self.rest_t)
            lr = dict(self.rest_r)
            for (node, path), (key_times, key_values) in channels.items():
                if path == "translation":
                    lt[node] = eval_channel(key_times, key_values, t, False)
                else:
                    lr[node] = eval_channel(key_times, key_values, t, True)
            local_t.append(lt)
            local_r.append(lr)

        world_t: Dict[int, Vec3] = {}
        world_r: Dict[int, Quat] = {}
        result_pos: List[Dict[int, Vec3]] = []
        result_rot: List[Dict[int, Quat]] = []
        for frame in range(len(times)):
            lt = local_t[frame]
            lr = local_r[frame]
            for node in self.order:
                t = lt[node]
                r = lr[node]
                p = self.parent.get(node)
                if p is None:
                    world_t[node] = t
                    world_r[node] = r
                else:
                    rotated = qrot(world_r[p], t)
                    pp = world_t[p]
                    world_t[node] = (pp[0] + rotated[0], pp[1] + rotated[1], pp[2] + rotated[2])
                    world_r[node] = qmul(world_r[p], r)
            result_pos.append(dict(world_t))
            result_rot.append(dict(world_r))
        return result_pos, result_rot


def build_retarget(
    target: GltfSkeleton,
    sources: Dict[str, GltfSkeleton],
    fps: int,
    specs: Sequence[ClipSpec] = CLIP_SPECS,
    round_digits: int = 5,
) -> dict:
    target_bone_nodes = target.joint_nodes
    target_bone_names = [target.node_names[node] for node in target_bone_nodes]
    if tuple(target_bone_names) != EXPECTED_TARGET_BONES and sorted(target_bone_names) != sorted(EXPECTED_TARGET_BONES):
        missing = set(EXPECTED_TARGET_BONES) - set(target_bone_names)
        extra = set(target_bone_names) - set(EXPECTED_TARGET_BONES)
        raise ValueError(f"target skeleton mismatch: missing={sorted(missing)} extra={sorted(extra)}")

    t_rest_pos, t_rest_rot = target.rest_world()
    source_rest: Dict[str, Tuple[Dict[int, Vec3], Dict[int, Quat]]] = {
        key: src.rest_world() for key, src in sources.items()
    }

    target_rest_dir: Dict[str, Vec3] = {}
    align: Dict[str, Quat] = {}
    ref_rot: Dict[str, Quat] = {}
    for bone in target_bone_names:
        node = target.name_to_node[bone]
        direction = qrot(t_rest_rot[node], (0.0, 1.0, 0.0))
        target_rest_dir[bone] = direction
        source_key = next(key for key, src in sources.items() if SOURCE_ALIASES.get(bone, bone) in src.name_to_node)
        src = sources[source_key]
        src_node = src.name_to_node[SOURCE_ALIASES.get(bone, bone)]
        _, s_rest_rot = source_rest[source_key]
        source_direction = qrot(s_rest_rot[src_node], (0.0, 1.0, 0.0))
        q_align = shortest_arc(direction, source_direction)
        align[bone] = q_align
        ref_rot[bone] = qnorm(qmul(q_align, t_rest_rot[node]))

    pelvis_node = target.name_to_node["pelvis"]
    root_node = target.name_to_node["Root"]
    source_pack_for_bone: Dict[str, str] = {}
    source_node_for_bone: Dict[str, int] = {}
    for bone in target_bone_names:
        src_key = next(key for key, src in sources.items() if SOURCE_ALIASES.get(bone, bone) in src.name_to_node)
        source_pack_for_bone[bone] = src_key
        source_node_for_bone[bone] = sources[src_key].name_to_node[SOURCE_ALIASES.get(bone, bone)]

    pelvis_rest_world_source: Dict[str, Vec3] = {}
    for key, src in sources.items():
        s_rest_pos, _ = source_rest[key]
        pelvis_rest_world_source[key] = s_rest_pos[src.name_to_node["pelvis"]]

    pelvis_rest_world_target = t_rest_pos[pelvis_node]
    root_world_target = t_rest_pos[root_node]
    rest_ground_y = min(
        t_rest_pos[target.name_to_node[bone]][1]
        for bone in ("foot_l", "foot_r", "ball_l", "ball_r")
    )
    scale = pelvis_rest_world_target[1] / pelvis_rest_world_source["ual1"][1]
    for key in sources:
        if abs(source_rest[key][0][sources[key].name_to_node["pelvis"]][1] - pelvis_rest_world_source[key][1]) > 1e-6:
            raise ValueError("inconsistent pelvis rest height across source packs")

    clips_out: Dict[str, dict] = {}
    report: Dict[str, dict] = {}
    for spec in specs:
        if spec.pack not in sources:
            raise KeyError(f"clip {spec.name}: pack {spec.pack} not loaded")
        src = sources[spec.pack]
        if spec.source_clip not in {a.get("name") for a in src.document.get("animations", [])}:
            raise KeyError(f"clip {spec.name}: source clip {spec.source_clip!r} missing from {spec.pack}")
        duration = src.clip_duration(spec.source_clip)
        frame_count = int(round(duration * fps))
        duration = round(frame_count / fps, 6)
        times = [i / fps for i in range(frame_count + 1)]
        src_world_pos, src_world_rot = src.sample_clip(spec.source_clip, times)
        _, s_rest_rot = source_rest[spec.pack]
        pelvis_src = src.name_to_node["pelvis"]

        bone_list = [b for b in target_bone_names if spec.finger_tracks or not is_finger_bone(b)]
        rotations: Dict[str, List[List[float]]] = {bone: [] for bone in bone_list}
        positions: Dict[str, List[List[float]]] = {"pelvis": []}
        desired_roots: List[Quat] = []
        prev_q: Dict[str, Quat] = {}
        for frame, t in enumerate(times):
            desired_world: Dict[str, Quat] = {}
            for bone in target_bone_names:
                s_key = source_pack_for_bone[bone]
                node = source_node_for_bone[bone]
                src_r = src_world_rot[frame][node]
                delta = qmul(src_r, qconj(s_rest_rot[node]))
                desired_world[bone] = qnorm(qmul(delta, ref_rot[bone]))
            desired_roots.append(desired_world["Root"])
            for bone in target_bone_names:
                node = target.name_to_node[bone]
                parent = target.parent.get(node)
                parent_bone = target.node_names[parent] if parent is not None and parent in target_bone_nodes else None
                if parent_bone is None:
                    local_q = desired_world[bone]
                else:
                    local_q = qnorm(qmul(qconj(desired_world[parent_bone]), desired_world[bone]))
                if bone in prev_q and (local_q[0] * prev_q[bone][0] + local_q[1] * prev_q[bone][1] +
                                       local_q[2] * prev_q[bone][2] + local_q[3] * prev_q[bone][3]) < 0.0:
                    local_q = (-local_q[0], -local_q[1], -local_q[2], -local_q[3])
                prev_q[bone] = local_q
                if bone in rotations:
                    rotations[bone].append([round(x, round_digits) for x in local_q])
            # pelvis translation: follow scaled source displacement from rest
            sp = src_world_pos[frame][pelvis_src]
            sr = pelvis_rest_world_source[spec.pack]
            desired_pelvis_world = (
                pelvis_rest_world_target[0] + scale * (sp[0] - sr[0]),
                pelvis_rest_world_target[1] + scale * (sp[1] - sr[1]),
                pelvis_rest_world_target[2] + scale * (sp[2] - sr[2]),
            )
            rel = (
                desired_pelvis_world[0] - root_world_target[0],
                desired_pelvis_world[1] - root_world_target[1],
                desired_pelvis_world[2] - root_world_target[2],
            )
            pelvis_local = qrot(qconj(desired_world["Root"]), rel)
            positions["pelvis"].append([round(x, round_digits) for x in pelvis_local])

        # Ground alignment: shift the pelvis vertically for grounded clips so the
        # lowest foot/ball joint matches the target rest ground contact height.
        ground_shift = 0.0
        if spec.ground_align:
            pre_local = build_target_local_frames(target, target_bone_names, rotations, positions, len(times))
            pre_min, _ = target_foot_extents(target, target_bone_names, pre_local)
            ground_shift = rest_ground_y - pre_min
            if abs(ground_shift) > 0.0005:
                for frame in range(len(times)):
                    delta_local = qrot(qconj(desired_roots[frame]), (0.0, ground_shift, 0.0))
                    positions["pelvis"][frame] = [
                        round(positions["pelvis"][frame][k] + delta_local[k], round_digits) for k in range(3)
                    ]

        if spec.loop:
            for bone in bone_list:
                rotations[bone][-1] = list(rotations[bone][0])
            positions["pelvis"][-1] = list(positions["pelvis"][0])

        # Analytical target foot/ground metrics from retargeted local transforms.
        target_local = build_target_local_frames(target, target_bone_names, rotations, positions, len(times))
        foot_min, foot_max = target_foot_extents(target, target_bone_names, target_local)
        clips_out[spec.name] = {
            "source_pack": spec.pack,
            "source_clip": spec.source_clip,
            "source_file": src.path.name,
            "source_sha256": sha256_file(src.path),
            "source_clip_duration": round(src.clip_duration(spec.source_clip), 6),
            "duration": duration,
            "fps": fps,
            "loop": spec.loop,
            "loop_mode": 1 if spec.loop else 0,
            "category": spec.category,
            "priority": spec.priority,
            "tags": list(spec.tags),
            "description": spec.description,
            "finger_tracks": spec.finger_tracks,
            "frame_count": len(times),
            "track_count": len(bone_list) + len(positions),
            "rotations": rotations,
            "positions": positions,
        }
        report[spec.name] = {
            "duration": duration,
            "frames": len(times),
            "tracks": len(bone_list) + len(positions),
            "loop": spec.loop,
            "ground_shift_m": round(ground_shift, 4),
            "foot_min_y": round(foot_min, 4),
            "foot_max_y": round(foot_max, 4),
        }

    return {
        "schema": "janus-ww1-animation-retarget-src-v1",
        "fps": fps,
        "target": {
            "skeleton": "MPFB2 game_engine (53 bones, 30 finger bones)",
            "bone_count": len(target_bone_names),
            "bone_order": target_bone_names,
            "rest_pelvis_world": [round(x, 6) for x in pelvis_rest_world_target],
            "source_pelvis_rest_world": {k: [round(x, 6) for x in v] for k, v in pelvis_rest_world_source.items()},
            "height_scale": round(scale, 6),
            "track_root_path": "Armature/Skeleton3D",
            "source_alias": SOURCE_ALIASES,
        },
        "sources": {
            key: {
                "file": src.path.name,
                "sha256": sha256_file(src.path),
                "generator": src.document.get("asset", {}).get("generator", ""),
                "joint_count": len(src.joint_nodes),
                "clip_count": len(src.document.get("animations", [])),
                "clips": [
                    {
                        "name": anim.get("name", ""),
                        "duration": round(src.clip_duration(anim.get("name", "")), 6),
                    }
                    for anim in src.document.get("animations", [])
                ],
            }
            for key, src in sources.items()
        },
        "clips": clips_out,
        "report": report,
    }


def is_finger_bone(bone: str) -> bool:
    return any(bone.startswith(prefix) for prefix in (
        "thumb_", "index_", "middle_", "ring_", "pinky_",
    ))


def build_target_local_frames(
    target: GltfSkeleton,
    bone_names: Sequence[str],
    rotations: Dict[str, List[List[float]]],
    positions: Dict[str, List[List[float]]],
    frame_count: int,
) -> List[Dict[str, Tuple[Vec3, Quat]]]:
    """Return per-frame local T/R for the target bones (unlisted bones use rest)."""
    frames: List[Dict[str, Tuple[Vec3, Quat]]] = []
    for frame in range(frame_count):
        local: Dict[str, Tuple[Vec3, Quat]] = {}
        for bone in bone_names:
            node = target.name_to_node[bone]
            if bone in positions:
                vals = positions[bone][frame]
                t = (float(vals[0]), float(vals[1]), float(vals[2]))
            else:
                t = target.rest_t[node]
            if bone in rotations:
                vals = rotations[bone][frame]
                r = qnorm((float(vals[0]), float(vals[1]), float(vals[2]), float(vals[3])))
            else:
                r = target.rest_r[node]
            local[bone] = (t, r)
        frames.append(local)
    return frames


def target_foot_extents(
    target: GltfSkeleton,
    bone_names: Sequence[str],
    local_frames: Sequence[Dict[str, Tuple[Vec3, Quat]]],
) -> Tuple[float, float]:
    watch = ("foot_l", "foot_r", "ball_l", "ball_r")
    joint_set = set(target.joint_nodes)
    minimum = 1e9
    maximum = -1e9
    for local in local_frames:
        world_pos: Dict[str, Vec3] = {}
        world_rot: Dict[str, Quat] = {}
        for bone in bone_names:
            node = target.name_to_node[bone]
            parent = target.parent.get(node)
            parent_bone = target.node_names[parent] if parent is not None and parent in joint_set else None
            if parent_bone is None or parent_bone not in world_pos:
                world_pos[bone] = local[bone][0]
                world_rot[bone] = local[bone][1]
            else:
                rotated = qrot(world_rot[parent_bone], local[bone][0])
                pp = world_pos[parent_bone]
                world_pos[bone] = (pp[0] + rotated[0], pp[1] + rotated[1], pp[2] + rotated[2])
                world_rot[bone] = qmul(world_rot[parent_bone], local[bone][1])
        for bone in watch:
            if bone in world_pos:
                minimum = min(minimum, world_pos[bone][1])
                maximum = max(maximum, world_pos[bone][1])
    return minimum, maximum


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def default_cache() -> Path:
    return Path(r"C:\Users\Andrew\.cache\janus-tools\cc0\animations")


def cache_glb_paths(cache_dir: Path) -> Dict[str, Path]:
    return {
        "ual1": cache_dir / "Universal Animation Library[Standard]" / "Universal Animation Library[Standard]"
        / "Unreal-Godot" / "UAL1_Standard.glb",
        "ual2": cache_dir / "Universal Animation Library 2[Standard]" / "Universal Animation Library 2[Standard]"
        / "Unreal-Godot" / "UAL2_Standard.glb",
    }


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--char-glb",
        default="game/assets/eras/ww1/characters/british/british_rifleman_lod0.glb",
        help="Target character GLB used for the 53-bone skeleton reference.",
    )
    parser.add_argument("--cache", default=str(default_cache()))
    parser.add_argument("--ual1", default="")
    parser.add_argument("--ual2", default="")
    parser.add_argument("--out", default="retargeted_ual.json")
    parser.add_argument("--fps", type=int, default=30)
    parser.add_argument("--clips", nargs="*", default=[], help="Optional subset of output clip names.")
    parser.add_argument("--report", action="store_true")
    args = parser.parse_args(argv)

    cache_dir = Path(args.cache)
    paths = cache_glb_paths(cache_dir)
    if args.ual1:
        paths["ual1"] = Path(args.ual1)
    if args.ual2:
        paths["ual2"] = Path(args.ual2)
    missing = [f"{k}={p}" for k, p in paths.items() if not p.is_file()]
    if missing:
        print("ERROR missing source GLB(s): " + ", ".join(missing), file=sys.stderr)
        print("Run tools/ww1_anim/fetch_cc0_sources.py --cache <dir> first.", file=sys.stderr)
        return 1

    target = GltfSkeleton.load(Path(args.char_glb))
    sources = {key: GltfSkeleton.load(path) for key, path in paths.items()}
    specs = list(CLIP_SPECS)
    if args.clips:
        wanted = set(args.clips)
        specs = [spec for spec in specs if spec.name in wanted]
        unknown = wanted - {spec.name for spec in specs}
        if unknown:
            print(f"ERROR unknown clip names: {sorted(unknown)}", file=sys.stderr)
            return 1
    result = build_retarget(target, sources, args.fps, specs)
    out_path = Path(args.out)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(json.dumps(result, separators=(",", ":"), sort_keys=False), encoding="utf-8")
    print(f"Wrote {out_path} ({out_path.stat().st_size} bytes), clips={len(result['clips'])}, height_scale={result['target']['height_scale']}")
    if args.report:
        for name, info in result["report"].items():
            print(f"  {name:22s} dur={info['duration']:5.2f}s frames={info['frames']:3d} tracks={info['tracks']} "
                  f"loop={info['loop']} ground_shift={info['ground_shift_m']:+.4f} "
                  f"foot_y=[{info['foot_min_y']},{info['foot_max_y']}]")
    return 0


if __name__ == "__main__":
    sys.exit(main())
