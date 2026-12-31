"""Deterministic trench-kit placement for the WW1 Juniper Trench pocket.

Builds the side-symmetric (180-degree rotation) British/German trench kit plan
plus neutral No Man's Land landmarks from the 42-module kit manifest, grounded
on `pocket_field.Field` (strip triangles inside trenches, terrain mesh
triangles outside). The German side is an exact 180-degree rotation of the
authored British side; neutral landmark pairs (concrete pillbox emplacements)
are placed as an explicit rotated pair.
"""

from __future__ import annotations

import json
import math
from pathlib import Path
from typing import Any, Dict, Iterable, List, Optional, Sequence, Tuple

import pocket_field as pf

SCRIPT_DIR = Path(__file__).resolve().parent
REPO_ROOT = SCRIPT_DIR.parents[1]
KIT_DIR = REPO_ROOT / "game" / "assets" / "eras" / "ww1" / "trench_kit"
SECTOR_PATH = REPO_ROOT / "game" / "data" / "eras" / "ww1" / "sector_ancre_juniper.json"

SIDE_B = pf.SIDE_BRITISH
SIDE_G = pf.SIDE_GERMAN
NEUTRAL = "neutral"

FLOOR_OK = {
    "duckboard_2p4_a", "duckboard_2p4_b_broken", "duckboard_2p4_c_sunk", "duckboard_stack_a",
    "debris_scatter_a", "debris_scatter_b",
}
NO_SHADOW = {
    "sandbag_single_a", "sandbag_cluster_parapet_a", "sandbag_cluster_parapet_b", "sandbag_cluster_low_a",
    "duckboard_2p4_a", "duckboard_2p4_b_broken", "duckboard_2p4_c_sunk", "debris_scatter_a", "debris_scatter_b",
    "wire_picket_screw", "wire_belt_straight_4m", "wire_belt_concertina_4m", "wire_belt_broken_4m",
    "crater_rim_debris_a", "crater_rim_debris_b", "crater_rim_rubble_a", "tree_branches_a",
    "firestep_boards_3m", "petrol_can_a",
}


def _h(k: int, salt: int = 0) -> float:
    return pf._hash2(k, salt, pf.SEED + 300)


# ---------------------------------------------------------------------------
# Vector / basis helpers (columns = local X, Y, Z axes in world space)
# ---------------------------------------------------------------------------

def v_add(a, b):
    return (a[0] + b[0], a[1] + b[1], a[2] + b[2])


def v_sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def v_mul(a, s):
    return (a[0] * s, a[1] * s, a[2] * s)


def v_dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def v_cross(a, b):
    return (
        a[1] * b[2] - a[2] * b[1],
        a[2] * b[0] - a[0] * b[2],
        a[0] * b[1] - a[1] * b[0],
    )


def v_norm(a):
    l = math.sqrt(v_dot(a, a))
    if l < 1e-12:
        return (0.0, 1.0, 0.0)
    return (a[0] / l, a[1] / l, a[2] / l)


def rot_y_axes(yaw_deg: float):
    a = math.radians(yaw_deg)
    c, s = math.cos(a), math.sin(a)
    return ((c, 0.0, -s), (0.0, 1.0, 0.0), (s, 0.0, c))


def axes_mul(a, b):
    """Compose two column-axis bases: result columns = a * (b column)."""
    cols = []
    for j in range(3):
        v = b[j]
        cols.append((
            a[0][0] * v[0] + a[1][0] * v[1] + a[2][0] * v[2],
            a[0][1] * v[0] + a[1][1] * v[1] + a[2][1] * v[2],
            a[0][2] * v[0] + a[1][2] * v[1] + a[2][2] * v[2],
        ))
    return tuple(cols)


def tilt_local_x(axes, angle_deg: float):
    """Rotate about local X axis: positive angle leans local +Y toward local +Z."""
    a = math.radians(angle_deg)
    c, s = math.cos(a), math.sin(a)
    x, y, z = axes
    y2 = v_add(v_mul(y, c), v_mul(z, s))
    z2 = v_add(v_mul(y, -s), v_mul(z, c))
    return (x, y2, z2)


def flatten_axes(axes) -> List[float]:
    x, y, z = axes
    return [round(x[0], 5), round(x[1], 5), round(x[2], 5),
            round(y[0], 5), round(y[1], 5), round(y[2], 5),
            round(z[0], 5), round(z[1], 5), round(z[2], 5)]


def mirror_axes(axes):
    x, y, z = axes
    return (
        (-x[0], x[1], -x[2]),
        (-y[0], y[1], -y[2]),
        (-z[0], z[1], -z[2]),
    )


def yaw_align(t: Tuple[float, float]) -> float:
    """Yaw so module local +X maps to horizontal tangent (tx, tz)."""
    return math.degrees(math.atan2(-t[1], t[0]))


def yaw_face(dir_xz: Tuple[float, float]) -> float:
    """Yaw so module local +Z maps to direction (dx, dz)."""
    return math.degrees(math.atan2(dir_xz[0], dir_xz[1]))


# ---------------------------------------------------------------------------
# Layout builder
# ---------------------------------------------------------------------------

class KitBuilder:
    def __init__(self, field: pf.Field) -> None:
        self.field = field
        self.sp = pf.spec()
        self.manifest = json.loads((KIT_DIR / "manifest.json").read_text(encoding="utf-8"))
        self.modules: Dict[str, Dict[str, Any]] = {m["id"]: m for m in self.manifest["modules"]}
        self.instances: List[Dict[str, Any]] = []
        self.traversal_anchors: List[Dict[str, Any]] = []
        self.cellars_meta: List[Dict[str, Any]] = []
        self.junctions: List[Tuple[float, float]] = pf.find_junctions(self.sp)

    def near_junction(self, x: float, z: float, radius: float) -> bool:
        return any(math.hypot(x - jx, z - jz) < radius for (jx, jz) in self.junctions)

    def ground(self, x: float, z: float) -> float:
        return self.field.ground_height(x, z)

    def emit(self, mid: str, p: Sequence[float], axes, sec: str, side: str, sh: Optional[bool] = None,
             scale: float = 1.0) -> None:
        if mid not in self.modules:
            raise KeyError(f"unknown kit module {mid}")
        mod = self.modules[mid]
        if sh is None:
            sh = mid not in NO_SHADOW
        if scale != 1.0:
            axes = tuple(v_mul(a, scale) for a in axes)
        self.instances.append({
            "m": mid,
            "p": [round(float(p[0]), 4), round(float(p[1]), 4), round(float(p[2]), 4)],
            "b": flatten_axes(axes),
            "s": sec,
            "side": side,
            "sh": bool(sh),
        })

    # -- transform constructors --
    def flat(self, x: float, z: float, yaw: float, y_off: float = 0.0, tilt: float = 0.0, side: str = NEUTRAL):
        axes = rot_y_axes(yaw)
        if tilt != 0.0:
            axes = tilt_local_x(axes, tilt)
        return axes, (x, self.ground(x, z) + y_off, z)

    def fit(self, x: float, z: float, yaw_deg: float, half_x: float, half_z: float,
            y_off: float = 0.0, local_tilt: float = 0.0, side: str = NEUTRAL, no_cross: bool = False):
        b = rot_y_axes(yaw_deg)
        dx = b[0]
        dz = b[2]
        hc = self.ground(x, z)
        hx1 = self.ground(x + dx[0] * half_x, z + dx[2] * half_x)
        hx0 = self.ground(x - dx[0] * half_x, z - dx[2] * half_x)
        sx = max(-0.32, min(0.32, (hx1 - hx0) / (2.0 * max(half_x, 0.01))))
        if no_cross:
            sz = 0.0
        else:
            hz1 = self.ground(x + dz[0] * half_z, z + dz[2] * half_z)
            hz0 = self.ground(x - dz[0] * half_z, z - dz[2] * half_z)
            sz = max(-0.32, min(0.32, (hz1 - hz0) / (2.0 * max(half_z, 0.01))))
        xw = v_norm(v_add(dx, (0.0, sx, 0.0)))
        zw = v_norm(v_add(dz, (0.0, sz, 0.0)))
        zw = v_norm(v_sub(zw, v_mul(xw, v_dot(zw, xw))))
        yw = v_norm(v_cross(zw, xw))
        axes = (xw, yw, zw)
        if local_tilt != 0.0:
            axes = tilt_local_x(axes, local_tilt)
        return axes, (x, hc + y_off, z)

    def gate_ok(self, x: float, z: float, yaw: float, hx: float, hz: float,
                max_var: float = 0.42, cut_margin: float = 0.04, allow_cut: bool = False) -> bool:
        """Reject a placement footprint that crosses a trench cut or rough spoil."""
        b = rot_y_axes(yaw)
        ax = b[0]
        az = b[2]
        g0 = self.ground(x, z)
        for lx, lz in ((0.0, 0.0), (hx, hz), (hx, -hz), (-hx, hz), (-hx, -hz)):
            wx = x + ax[0] * lx + az[0] * lz
            wz = z + ax[2] * lx + az[2] * lz
            if not allow_cut and pf.corridor_sample(self.sp, wx, wz).cut < -cut_margin:
                return False
            if abs(self.ground(wx, wz) - g0) > max_var:
                return False
        return True

    def gated_fit(self, mid: str, x: float, z: float, yaw: float, half_x: float, half_z: float,
                  sec: str, side: str = NEUTRAL, y_off: float = 0.0, local_tilt: float = 0.0,
                  sh: Optional[bool] = None, scale: float = 1.0,
                  gate_hx: Optional[float] = None, gate_hz: Optional[float] = None,
                  max_var: float = 0.42, allow_cut: bool = False, max_corner_gap: float = 0.30,
                  no_cross: bool = False, max_corner_bury: float = -1.2) -> bool:
        ghx = half_x if gate_hx is None else gate_hx
        ghz = half_z if gate_hz is None else gate_hz
        if not self.gate_ok(x, z, yaw, ghx, ghz, max_var=max_var, allow_cut=allow_cut):
            return False
        axes, p = self.fit(x, z, yaw, half_x, half_z, y_off, local_tilt, no_cross=no_cross)
        if scale != 1.0:
            axes = tuple(v_mul(a, scale) for a in axes)
        # reject placements whose bottom footprint corners would visibly float
        mod = self.modules[mid]
        bb0 = mod.get("bbox_min", [-0.5, -0.05, -0.5])
        bb1 = mod.get("bbox_max", [0.5, 0.5, 0.5])
        xa, ya, za = axes
        px, py, pz = p
        by = float(bb0[1])
        for lx, lz in ((float(bb0[0]) * 0.85, float(bb0[2]) * 0.85),
                       (float(bb1[0]) * 0.85, float(bb0[2]) * 0.85),
                       (float(bb0[0]) * 0.85, float(bb1[2]) * 0.85),
                       (float(bb1[0]) * 0.85, float(bb1[2]) * 0.85)):
            wx = lx * xa[0] + by * ya[0] + lz * za[0] + px
            wy = lx * xa[1] + by * ya[1] + lz * za[1] + py
            wz = lx * xa[2] + by * ya[2] + lz * za[2] + pz
            gap = wy - self.ground(wx, wz)
            if gap > max_corner_gap or gap < max_corner_bury:
                return False
        self.emit(mid, p, axes, sec, side, sh, scale=1.0)
        return True

    def place_ring(self, mid: str, cx: float, cz: float, ring_radius: float, yaw: float, sec: str, side: str = NEUTRAL) -> None:
        """Place a crater-rim debris ring centred on a crater using the median rim height."""
        vals: List[float] = []
        for i in range(12):
            a = i * math.tau / 12.0
            vals.append(self.ground(cx + math.cos(a) * ring_radius, cz + math.sin(a) * ring_radius))
        vals.sort()
        ry = vals[len(vals) // 2] - 0.06
        self.emit(mid, (cx, ry, cz), rot_y_axes(yaw), sec, side)
        self.instances[-1]["ring_r"] = round(float(ring_radius), 3)

    def place_flat(self, mid: str, x: float, z: float, yaw: float, sec: str, side: str = NEUTRAL,
                   y_off: float = 0.0, tilt: float = 0.0, sh: Optional[bool] = None, scale: float = 1.0) -> None:
        axes, p = self.flat(x, z, yaw, y_off, tilt)
        self.emit(mid, p, axes, sec, side, sh, scale)

    def place_fit(self, mid: str, x: float, z: float, yaw: float, half_x: float, half_z: float,
                  sec: str, side: str = NEUTRAL, y_off: float = 0.0, local_tilt: float = 0.0,
                  sh: Optional[bool] = None, scale: float = 1.0) -> None:
        axes, p = self.fit(x, z, yaw, half_x, half_z, y_off, local_tilt)
        self.emit(mid, p, axes, sec, side, sh, scale)

    # ------------------------------------------------------------------
    # Side layer (British authored; German mirrored at the end)
    # ------------------------------------------------------------------
    def build_side_layer(self) -> None:
        sp = self.sp
        side = SIDE_B
        pls = {pl.id: pl for pl in sp.polylines if pl.side == SIDE_B}

        self._front_line(pls["british_front_line"], side)
        self._support_line(pls["british_support_line"], side)
        for pid in ("british_comm_center_rear", "british_comm_center_front", "british_comm_east", "british_comm_west"):
            self._comm_trench(pls[pid], side, pid)
        for pid in ("british_sap_listening", "british_sap_head"):
            self._sap_trench(pls[pid], side, pid)
        self._dugout_spur(pls["british_front_dugout_spur"], side)
        self._wire_belts(side)
        self._aid_post(side)

    def _duck_variant(self, k: int) -> str:
        r = _h(k, 1)
        if r < 0.56:
            return "duckboard_2p4_a"
        if r < 0.82:
            return "duckboard_2p4_b_broken"
        return "duckboard_2p4_c_sunk"

    def _front_line(self, front: pf.Polyline, side: str) -> None:
        sec = "front_line"
        ladders_done: List[float] = []
        bay_i = 0
        trav_i = 0
        for seg in front.segments:
            t = (seg.tx, seg.tz)
            n = (seg.nx, seg.nz)
            cx, cz = (seg.ax + seg.bx) * 0.5, (seg.az + seg.bz) * 0.5
            if seg.kind == "bay":
                if seg.length < 2.5:
                    bay_i += 1
                    continue
                full = seg.scale0 >= 0.999 and seg.scale1 >= 0.999
                yaw_t = yaw_align(t)
                if full:
                    # duckboard on floor centre
                    dv = self._duck_variant(bay_i)
                    self.gated_fit(dv, cx, cz, yaw_t, 1.12, 0.42, sec, side,
                                   y_off=0.015 if dv != "duckboard_2p4_c_sunk" else -0.005,
                                   gate_hx=0.90, gate_hz=0.32, max_var=0.30, allow_cut=True)
                    # firestep timber boards on step tread
                    sx = cx + n[0] * 0.88
                    sz = cz + n[1] * 0.88
                    if not self.near_junction(sx, sz, 2.4):
                        self.gated_fit("firestep_boards_3m", sx, sz, yaw_t, 1.35, 0.27, sec, side, y_off=-0.03,
                                       gate_hx=1.15, gate_hz=0.20, max_var=0.25, allow_cut=True)
                    # rear revetment (foot on floor edge, leaning back to wall)
                    rx = cx - n[0] * 0.74
                    rz = cz - n[1] * 0.74
                    rear_mods = ["revet_corrugated_4m", "revet_timber_4m", "revet_hurdle_4m", "revet_corrugated_broken_4m"]
                    rmid = rear_mods[(bay_i * 3 + 1) % 4]
                    if not self.near_junction(rx, rz, 3.1):
                        self.gated_fit(rmid, rx, rz, yaw_face(n), 1.38, 0.03, sec, side, y_off=-0.06, local_tilt=-14.0, scale=0.75,
                                       gate_hx=1.26, gate_hz=0.12, max_var=1.0, allow_cut=True, no_cross=True)
                    # front revetment against the NML-side step/wall
                    fx = cx + n[0] * 1.06
                    fz = cz + n[1] * 1.06
                    front_mods = ["revet_timber_4m", "revet_corrugated_4m", "revet_hurdle_4m", "revet_corrugated_broken_4m"]
                    fmid = front_mods[(bay_i * 5 + 2) % 4]
                    if not self.near_junction(fx, fz, 3.1):
                        self.gated_fit(fmid, fx, fz, yaw_face((-n[0], -n[1])), 1.38, 0.03, sec, side, y_off=-0.06, local_tilt=-14.0, scale=0.75,
                                       gate_hx=1.26, gate_hz=0.12, max_var=1.0, allow_cut=True, no_cross=True)
                    # sandbag parapet run on the NML crest
                    px = cx + n[0] * 2.045
                    pz = cz + n[1] * 2.045
                    if bay_i % 2 == 0:
                        self.gated_fit("sandbag_parapet_4m", px, pz, yaw_face(n), 1.55, 0.22, sec, side, y_off=-0.12, scale=0.88,
                                       gate_hx=1.38, gate_hz=0.18, max_var=0.36)
                    else:
                        # alternate with two shorter clusters to break repetition
                        for off in (-0.9, 0.9):
                            bx = px + t[0] * off
                            bz = pz + t[1] * off
                            cmid = "sandbag_cluster_parapet_a" if off < 0 else "sandbag_cluster_parapet_b"
                            self.gated_fit(cmid, bx, bz, yaw_face(n), 0.55, 0.20, sec, side, y_off=-0.04,
                                           gate_hx=0.45, gate_hz=0.15, max_var=0.34)
                    # parados sandbag run behind the bay
                    qx = cx - n[0] * 1.62
                    qz = cz - n[1] * 1.62
                    self.gated_fit("sandbag_parados_3m", qx, qz, yaw_face((-n[0], -n[1])), 1.15, 0.14, sec, side,
                                   y_off=-0.23, scale=0.80, gate_hx=1.05, gate_hz=0.14, max_var=0.34)
                    # occasional supplies tucked on the fire step at a bay end
                    if bay_i % 5 == 2:
                        ax = cx + t[0] * 1.25 + n[0] * 0.95
                        az = cz + t[1] * 1.25 + n[1] * 0.95
                        self.place_flat("crate_ammo_a", ax, az, yaw_t + 4.0, sec, side, y_off=0.0)
                        if bay_i % 10 == 2:
                            self.place_flat("petrol_can_a", ax + t[0] * 0.55, az + t[1] * 0.55, yaw_t + 25.0, sec, side, y_off=0.0)
                    elif bay_i % 7 == 3:
                        ax = cx - t[0] * 1.2 + n[0] * 0.95
                        az = cz - t[1] * 1.2 + n[1] * 0.95
                        self.place_flat("crate_grenade_b", ax, az, yaw_t - 5.0, sec, side, y_off=0.0)
                    # small debris scatter on the floor edge
                    if bay_i % 4 == 1:
                        dx = cx + t[0] * (-1.1) - n[0] * 0.2
                        dz = cz + t[1] * (-1.1) - n[1] * 0.2
                        self.gated_fit("debris_scatter_a" if bay_i % 8 == 1 else "debris_scatter_b",
                                       dx, dz, yaw_t + 35.0, 0.45, 0.35, sec, side, y_off=-0.01,
                                       gate_hx=0.35, gate_hz=0.25, max_var=0.28, allow_cut=True, max_corner_gap=0.26,
                                       max_corner_bury=-0.40)
                # ladders on selected full bays (front wall / fire step)
                bay_centres = [27.8 + (i - 16) * pf.TRAVERSE_PERIOD for i in range(25)]
                for lad_i, bay_n in enumerate((4, 10, 14, 22)):
                    if bay_i == bay_n and full and self.gate_ok(cx + n[0] * 0.95, cz + n[1] * 0.95, yaw_face(n), 0.22, 0.10, max_var=0.22, allow_cut=True):
                        lx = cx + n[0] * 0.95
                        lz = cz + n[1] * 0.95
                        axes, p = self.fit(lx, lz, yaw_face(n), 0.24, 0.10, -0.03, local_tilt=14.0)
                        self.emit("trench_ladder_2p4m", p, axes, "front_line", side)
                        top = v_add((p[0], p[1], p[2]), v_mul(axes[1], 2.47))
                        self.traversal_anchors.append({
                            "id": f"ladder_british_{lad_i}",
                            "kind": "ladder",
                            "side": side,
                            "module": "trench_ladder_2p4m",
                            "pos": [round(p[0], 4), round(p[1], 4), round(p[2], 4)],
                            "top": [round(top[0], 4), round(top[1], 4), round(top[2], 4)],
                            "height_m": 2.47,
                            "gap_m": 0.35,
                            "clearance_m": 0.85,
                            "floor_angle_deg": round(self.field.slope_deg(p[0], p[2]), 2),
                            "has_ladder": True,
                        })
                        ladders_done.append(cx)
                bay_i += 1
            elif seg.kind == "traverse":
                if abs(seg.tz) < 1e-6 and seg.az > 91.0 and seg.length < 1.6:
                    # rear traverse: sandbag pile or clusters on the parados
                    if trav_i % 2 == 0:
                        self.gated_fit("sandbag_pile_a", cx - n[0] * 1.55, cz - n[1] * 1.55, yaw_face((-n[0], -n[1])),
                                       0.9, 0.45, sec, side, y_off=-0.06, gate_hx=0.75, gate_hz=0.35, max_var=0.40)
                    else:
                        self.gated_fit("sandbag_cluster_low_a", cx - n[0] * 1.55, cz - n[1] * 1.55, yaw_face((-n[0], -n[1])),
                                       0.40, 0.15, sec, side, y_off=-0.05, gate_hx=0.35, gate_hz=0.12, max_var=0.34)
                    trav_i += 1
                elif seg.length >= 1.4:
                    # diagonal traverse: crest bags are covered by bay parapets / corner
                    # pads; keep the NML crest clear to avoid corner overhang
                    trav_i += 1
            elif seg.kind == "strong":
                self._strong_segment(seg, side)

    def _strong_segment(self, seg: pf.Segment, side: str) -> None:
        sec = "strongpoint"
        t = (seg.tx, seg.tz)
        n = (seg.nx, seg.nz)
        yaw_t = yaw_align(t)
        cx, cz = (seg.ax + seg.bx) * 0.5, (seg.az + seg.bz) * 0.5
        # outer side of the bastion is opposite the bastion interior; figure it
        # out from the strongpoint centre (60, 96): outer = away from (60, 96)
        out = (cx - 60.0, cz - 96.0)
        # lateral direction on the outside: choose sign of n matching out
        sign = 1.0 if (n[0] * out[0] + n[1] * out[1]) >= 0.0 else -1.0
        n_out = (n[0] * sign, n[1] * sign)
        yaw_out = yaw_face(n_out)
        n_len = int(seg.length // 2.4)
        for k in range(n_len):
            along = -seg.length * 0.5 + 1.2 + k * 2.4
            if along > seg.length * 0.5 - 0.4:
                break
            dx = cx + t[0] * along
            dz = cz + t[1] * along
            dv = self._duck_variant(k + int(abs(cx)))
            self.place_fit(dv, dx, dz, yaw_t, 1.12, 0.42, sec, side, y_off=0.015 if dv != "duckboard_2p4_c_sunk" else -0.005)
        # crest sandbags outside the bastion
        if seg.length >= 8.0:
            for along in (-seg.length * 0.24, seg.length * 0.24):
                px = cx + t[0] * along + n_out[0] * 1.90
                pz = cz + t[1] * along + n_out[1] * 1.90
                self.gated_fit("sandbag_parapet_4m", px, pz, yaw_out, 1.55, 0.22, sec, side, y_off=-0.12, scale=0.88,
                               gate_hx=1.38, gate_hz=0.18, max_var=0.36)
        else:
            self.gated_fit("sandbag_parapet_4m", cx + n_out[0] * 1.90, cz + n_out[1] * 1.90, yaw_out, 1.55, 0.22, sec, side, y_off=-0.12, scale=0.88,
                           gate_hx=1.38, gate_hz=0.18, max_var=0.36)
            for along in (-seg.length * 0.42, seg.length * 0.42):
                self.gated_fit("sandbag_cluster_parapet_b", cx + t[0] * along + n_out[0] * 1.85,
                               cz + t[1] * along + n_out[1] * 1.85, yaw_out, 0.55, 0.20, sec, side, y_off=-0.04,
                               gate_hx=0.42, gate_hz=0.14, max_var=0.34)

    def _support_line(self, support: pf.Polyline, side: str) -> None:
        sec = "support_line"
        bay_i = 0
        trav_i = 0
        for seg in support.segments:
            t = (seg.tx, seg.tz)
            n = (seg.nx, seg.nz)
            cx, cz = (seg.ax + seg.bx) * 0.5, (seg.az + seg.bz) * 0.5
            full = seg.scale0 >= 0.85 and seg.scale1 >= 0.85
            if seg.length >= 6.0:
                yaw_t = yaw_align(t)
                if full:
                    for off in (-1.35, 1.25):
                        dv = self._duck_variant(bay_i * 3 + int(off * 10))
                        self.gated_fit(dv, cx + t[0] * off, cz + t[1] * off, yaw_t, 1.12, 0.42, sec, side,
                                       y_off=0.015 if dv != "duckboard_2p4_c_sunk" else -0.005,
                                       gate_hx=0.90, gate_hz=0.32, max_var=0.30, allow_cut=True)
                    if not self.near_junction(cx + n[0] * 0.88, cz + n[1] * 0.88, 2.4):
                        self.gated_fit("firestep_boards_3m", cx + n[0] * 0.88, cz + n[1] * 0.88, yaw_t, 1.35, 0.27, sec, side, y_off=-0.03,
                                       gate_hx=1.15, gate_hz=0.20, max_var=0.25, allow_cut=True)
                    rear_mods = ["revet_corrugated_4m", "revet_timber_4m", "revet_hurdle_4m", "revet_corrugated_broken_4m"]
                    if not self.near_junction(cx - n[0] * 0.74, cz - n[1] * 0.74, 3.1):
                        self.gated_fit(rear_mods[bay_i % 4], cx - n[0] * 0.74, cz - n[1] * 0.74, yaw_face(n), 1.38, 0.03, sec, side, y_off=-0.06, local_tilt=-14.0, scale=0.75,
                                       gate_hx=1.26, gate_hz=0.12, max_var=1.0, allow_cut=True, no_cross=True)
                    if not self.near_junction(cx + n[0] * 1.06, cz + n[1] * 1.06, 3.1):
                        self.gated_fit(rear_mods[(bay_i + 2) % 4], cx + n[0] * 1.06, cz + n[1] * 1.06, yaw_face((-n[0], -n[1])), 1.38, 0.03, sec, side, y_off=-0.06, local_tilt=-14.0, scale=0.75,
                                       gate_hx=1.26, gate_hz=0.12, max_var=1.0, allow_cut=True, no_cross=True)
                    self.gated_fit("sandbag_parapet_4m", cx + n[0] * 2.045, cz + n[1] * 2.045, yaw_face(n), 1.55, 0.22, sec, side, y_off=-0.12, scale=0.88,
                                   gate_hx=1.38, gate_hz=0.18, max_var=0.36)
                    for off in (-3.3, 3.3):
                        cm = "sandbag_cluster_parapet_a" if off < 0 else "sandbag_cluster_parapet_b"
                        self.gated_fit(cm, cx + t[0] * off + n[0] * 2.0, cz + t[1] * off + n[1] * 2.02, yaw_face(n), 0.55, 0.20, sec, side, y_off=-0.04,
                                       gate_hx=0.42, gate_hz=0.14, max_var=0.34)
                    self.gated_fit("sandbag_parados_3m", cx - n[0] * 1.62, cz - n[1] * 1.62, yaw_face((-n[0], -n[1])), 1.15, 0.14, sec, side,
                                   y_off=-0.23, scale=0.80, gate_hx=1.05, gate_hz=0.14, max_var=0.34)
                    for off in (-2.7, 2.6):
                        cm = "sandbag_cluster_low_a" if bay_i % 2 == 0 else "sandbag_cluster_parapet_a"
                        self.gated_fit(cm, cx + t[0] * off - n[0] * 1.58, cz + t[1] * off - n[1] * 1.58, yaw_face((-n[0], -n[1])), 0.55, 0.20, sec, side,
                                       y_off=-0.04, gate_hx=0.42, gate_hz=0.14, max_var=0.34)
                    if bay_i % 3 == 1:
                        ax = cx + t[0] * 2.6 + n[0] * 0.95
                        az = cz + t[1] * 2.6 + n[1] * 0.95
                        if self.gate_ok(ax, az, yaw_t, 0.35, 0.20, max_var=0.18):
                            self.place_flat("crate_grenade_b", ax, az, yaw_t + 3.0, sec, side, y_off=0.0)
                    if bay_i % 4 == 2:
                        self.gated_fit("debris_scatter_b", cx - t[0] * 0.8 - n[0] * 0.2, cz - t[1] * 0.8 - n[1] * 0.2,
                                       yaw_t + 28.0, 0.45, 0.35, sec, side, y_off=-0.01, gate_hx=0.4, gate_hz=0.3, max_var=0.3)
                    # ladders on support bays 2 and 7
                    if bay_i in (2, 7) and self.gate_ok(cx + n[0] * 0.95, cz + n[1] * 0.95, yaw_face(n), 0.22, 0.10, max_var=0.22, allow_cut=True):
                        lx = cx + n[0] * 0.95
                        lz = cz + n[1] * 0.95
                        axes, p = self.fit(lx, lz, yaw_face(n), 0.24, 0.10, -0.03, local_tilt=14.0)
                        self.emit("trench_ladder_2p4m", p, axes, sec, side)
                        top = v_add((p[0], p[1], p[2]), v_mul(axes[1], 2.47))
                        self.traversal_anchors.append({
                            "id": f"ladder_british_support_{bay_i}",
                            "kind": "ladder", "side": side, "module": "trench_ladder_2p4m",
                            "pos": [round(p[0], 4), round(p[1], 4), round(p[2], 4)],
                            "top": [round(top[0], 4), round(top[1], 4), round(top[2], 4)],
                            "height_m": 2.47, "gap_m": 0.35, "clearance_m": 0.85,
                            "floor_angle_deg": round(self.field.slope_deg(p[0], p[2]), 2),
                            "has_ladder": True,
                        })
                bay_i += 1
            elif seg.length >= 1.0 and abs(seg.tz) < 1e-6 and seg.az > 112.0 and seg.length < 1.6:
                # short horizontal rear traverse: one low bag cluster on the parados
                self.gated_fit("sandbag_cluster_low_a", cx - n[0] * 1.55, cz - n[1] * 1.55, yaw_face((-n[0], -n[1])), 0.40, 0.15, sec, side,
                               y_off=-0.05, gate_hx=0.35, gate_hz=0.12, max_var=0.34)
                trav_i += 1

    def _comm_trench(self, pl: pf.Polyline, side: str, pid: str) -> None:
        sec = "communication"
        lens = pf.polyline_lengths(pl.points)
        total = lens[-1]
        is_ramp_head = "rear" in pid or pid.endswith("_east") or pid.endswith("_west")
        revet_mods = ["revet_timber_4m", "revet_hurdle_4m", "revet_corrugated_4m", "revet_corrugated_broken_4m"]

        def tangent_at(s: float) -> Tuple[float, float, float, float]:
            return pf.polyline_sample(pl.points, s)

        def perp(tx: float, tz: float) -> Tuple[float, float]:
            nx, nz = -tz, tx
            # keep consistent with polyline vertex normals sign
            vn = pl.vertex_normals[0]
            if nx * vn[0] + nz * vn[1] < 0.0:
                nx, nz = -nx, -nz
            return nx, nz

        # duckboards along the floor
        s = 1.2 if not is_ramp_head else 8.8
        k = 0
        while s < total - 1.0:
            px, pz, tx, tz = tangent_at(s)
            depth = -pf.corridor_sample(self.sp, px, pz).cut
            if depth > 1.75:
                dv = self._duck_variant(k + int(total * 3))
                self.gated_fit(dv, px, pz, yaw_align((tx, tz)), 1.12, 0.42, sec, side,
                               y_off=0.015 if dv != "duckboard_2p4_c_sunk" else -0.005,
                               gate_hx=0.85, gate_hz=0.30, max_var=0.30, allow_cut=True)
                k += 1
            s += 2.55
        # revetments alternating walls (only where a 4 m panel stays on one straight run)
        seg_bounds = []
        acc = 0.0
        for i in range(len(pl.points) - 1):
            L = lens[i + 1] - lens[i]
            seg_bounds.append((acc, acc + L))
            acc += L
        s = 9.6 if is_ramp_head else 2.5
        k = 0
        while s < total - 2.2:
            px, pz, tx, tz = tangent_at(s)
            depth = -pf.corridor_sample(self.sp, px, pz).cut
            on_straight = any(a + 1.95 <= s <= b - 1.95 for (a, b) in seg_bounds)
            if depth > 1.7 and on_straight:
                nx, nz = perp(tx, tz)
                side_sign = 1.0 if k % 2 == 0 else -1.0
                lat = 0.66 * side_sign
                rx = px + nx * lat
                rz = pz + nz * lat
                floor_dir = (-nx * side_sign, -nz * side_sign)
                if not self.near_junction(rx, rz, 3.1):
                    self.gated_fit(revet_mods[(k + len(pid)) % 4], rx, rz, yaw_face(floor_dir), 1.38, 0.03, sec, side,
                                   y_off=-0.05, local_tilt=-14.0, scale=0.75, gate_hx=1.26, gate_hz=0.12, max_var=1.0, allow_cut=True, no_cross=True)
                k += 1
            s += 5.2
        # ramp mouth flanking clusters
        if is_ramp_head:
            hx, hz = pl.points[0]
            tx, tz = pl.segments[0].tx, pl.segments[0].tz
            nx, nz = -tz, tx
            for sgn in (-1.0, 1.0):
                bx = hx + nx * 1.45 * sgn + tx * 1.0
                bz = hz + nz * 1.45 * sgn + tz * 1.0
                self.gated_fit("sandbag_cluster_low_a", bx, bz, yaw_align((tx, tz)), 0.55, 0.20, sec, side, y_off=-0.03,
                               gate_hx=0.4, gate_hz=0.15, max_var=0.34)
            # vault anchor on the entry ramp (height ~0.92 m)
            ramp_len = math.hypot(pl.points[1][0] - pl.points[0][0], pl.points[1][1] - pl.points[0][1])
            s_v = ramp_len * 0.43
            vx, vz, vtx, vtz = tangent_at(s_v)
            vnx, vnz = -vtz, vtx
            h_floor = self.field.ground_height(vx, vz)
            h_out = self.field.ground_height(vx + vnx * 1.8, vz + vnz * 1.8)
            self.traversal_anchors.append({
                "id": "vault_" + pid.replace("british_", ""),
                "kind": "vault",
                "side": side,
                "pos": [round(vx, 4), round(h_floor, 4), round(vz, 4)],
                "land_pos": [round(vx + vnx * 1.6, 4), round(h_out, 4), round(vz + vnz * 1.6, 4)],
                "height_m": round(h_out - h_floor, 3),
                "gap_m": 0.45,
                "clearance_m": 0.90,
                "floor_angle_deg": round(self.field.slope_deg(vx, vz), 2),
                "has_ladder": False,
            })

    def _sap_trench(self, pl: pf.Polyline, side: str, pid: str) -> None:
        sec = "saps"
        lens = pf.polyline_lengths(pl.points)
        total = lens[-1]
        revet_mods = ["revet_hurdle_4m", "revet_timber_4m", "revet_corrugated_broken_4m"]

        def tangent_at(s: float) -> Tuple[float, float, float, float]:
            return pf.polyline_sample(pl.points, s)

        seg_bounds = []
        acc = 0.0
        for i in range(len(pl.points) - 1):
            L = lens[i + 1] - lens[i]
            seg_bounds.append((acc, acc + L))
            acc += L
        s = 1.4
        k = 0
        while s < total - 5.5:
            px, pz, tx, tz = tangent_at(s)
            depth = -pf.corridor_sample(self.sp, px, pz).cut
            if depth > 1.35:
                dv = self._duck_variant(k + 7)
                self.gated_fit(dv, px, pz, yaw_align((tx, tz)), 1.12, 0.40, sec, side,
                               y_off=0.015 if dv != "duckboard_2p4_c_sunk" else -0.005,
                               gate_hx=0.82, gate_hz=0.28, max_var=0.28, allow_cut=True)
            s += 2.7
            k += 1
        s = 3.2
        k = 0
        while s < total - 4.5:
            px, pz, tx, tz = tangent_at(s)
            depth = -pf.corridor_sample(self.sp, px, pz).cut
            on_straight = any(a + 1.95 <= s <= b - 1.95 for (a, b) in seg_bounds)
            if depth > 1.2 and on_straight:
                nx, nz = -tz, tx
                sgn = 1.0 if k % 2 == 0 else -1.0
                rx = px + nx * 0.65 * sgn
                rz = pz + nz * 0.65 * sgn
                if not self.near_junction(rx, rz, 3.1):
                    self.gated_fit(revet_mods[(k + 1) % 3], rx, rz, yaw_face((-nx * sgn, -nz * sgn)), 1.38, 0.03, sec, side,
                                   y_off=-0.05, local_tilt=-14.0, scale=0.75, gate_hx=1.26, gate_hz=0.12, max_var=1.0, allow_cut=True, no_cross=True)
            s += 6.0
            k += 1
        # berm clusters along the sap
        for frac in (0.3, 0.52):
            s_c = total * frac
            if not any(a + 1.0 <= s_c <= b - 1.0 for (a, b) in seg_bounds):
                continue
            px, pz, tx, tz = tangent_at(s_c)
            nx, nz = -tz, tx
            for sgn in (-1.0, 1.0):
                bx = px + nx * 1.15 * sgn
                bz = pz + nz * 1.15 * sgn
                self.gated_fit("sandbag_cluster_low_a", bx, bz, yaw_align((tx, tz)), 0.55, 0.20, sec, side,
                               y_off=-0.05, gate_hx=0.35, gate_hz=0.12, max_var=0.34)
        # low sandbag breastwork just beyond the listening-post head
        ex, ez = pl.points[-1]
        ptx, ptz = pl.segments[-1].tx, pl.segments[-1].tz
        bx = ex + ptx * 1.35
        bz = ez + ptz * 1.35
        self.gated_fit("sandbag_pile_a", bx, bz, yaw_face((ptx, ptz)), 0.9, 0.45, sec, side, y_off=-0.06,
                       gate_hx=0.72, gate_hz=0.35, max_var=0.40)
        self.gated_fit("sandbag_cluster_parapet_a", bx + (-ptz) * 1.1, bz + ptx * 1.1, yaw_face((ptx, ptz)), 0.55, 0.20, sec, side,
                       y_off=-0.04, gate_hx=0.4, gate_hz=0.14, max_var=0.34)
        self.gated_fit("sandbag_cluster_parapet_b", bx - (-ptz) * 1.1, bz - ptx * 1.1, yaw_face((ptx, ptz)), 0.55, 0.20, sec, side,
                       y_off=-0.04, gate_hx=0.4, gate_hz=0.14, max_var=0.34)
        self.place_fit("debris_scatter_a", ex + ptx * 2.1, ez + ptz * 2.1, yaw_align((ptx, ptz)) + 20.0, 0.45, 0.35, sec, side, y_off=-0.01)

    def _dugout_spur(self, pl: pf.Polyline, side: str) -> None:
        sec = "dugouts"
        lens = pf.polyline_lengths(pl.points)
        total = lens[-1]
        for off, k in ((2.0, 0), (4.2, 1)):
            px, pz, tx, tz = pf.polyline_sample(pl.points, off)
            dv = "duckboard_2p4_a" if k == 0 else "duckboard_2p4_b_broken"
            self.gated_fit(dv, px, pz, yaw_align((tx, tz)), 1.12, 0.40, sec, side, y_off=0.015,
                           gate_hx=0.82, gate_hz=0.28, max_var=0.28, allow_cut=True)
        # dugout portal set into the trench end bank (opening faces back down the spur)
        ex, ez = pl.points[-1]
        tx, tz = pl.segments[-1].tx, pl.segments[-1].tz
        open_dir = (-tx, -tz)
        axes, p = self.flat(ex, ez, yaw_face(open_dir), y_off=-0.04)
        self.emit("dugout_entrance_a", p, axes, sec, side)
        self.place_fit("debris_scatter_b", ex + tx * 1.6 - tz * 1.2, ez + tz * 1.6 + tx * 1.2, yaw_face(open_dir) + 15.0,
                       0.45, 0.35, sec, side, y_off=-0.01)

    def _wire_belts(self, side: str) -> None:
        sec = "wire_belts"
        belts = [
            ("british_wire_north", 30.0, 95.0, 60.0, True, 58.0),
            ("british_wire_south", -95.0, -30.0, 60.0, False, 0.0),
        ]
        wire_mods = ["wire_belt_concertina_4m", "wire_belt_straight_4m", "wire_belt_concertina_4m", "wire_belt_broken_4m"]
        for belt_id, x0, x1, zc, shell_cut, gap_x in belts:
            n_mods = int(math.ceil((x1 - x0) / 3.87))
            for row_i, zr in enumerate((zc - 1.4, zc + 1.4)):
                for k in range(n_mods):
                    x = x0 + 1.935 + (x1 - x0 - 3.87) * k / max(n_mods - 1, 1)
                    if shell_cut and abs(x - gap_x) < 4.2:
                        continue
                    mod = wire_mods[(k + row_i * 2 + (0 if shell_cut else 1)) % 4]
                    yaw = 2.5 * math.sin(k * 1.7 + row_i * 0.9)
                    zj = zr + 0.22 * math.sin(k * 2.3 + row_i * 1.1)
                    self.place_fit(mod, x, zj, yaw, 1.80, 0.35, sec, side, y_off=-0.07)
            # screw pickets along the belt
            n_p = int(round((x1 - x0) / 2.75))
            for k in range(n_p + 1):
                px = x0 + (x1 - x0) * k / n_p
                if shell_cut and abs(px - gap_x) < 3.6:
                    continue
                pz = zc + (1.4 if k % 2 == 0 else -1.4) + 0.25 * math.sin(k * 1.9)
                self.place_flat("wire_picket_screw", px, pz, 17.0 * k, sec, side, y_off=-0.06, tilt=3.0 * math.sin(k * 0.7))
            if shell_cut:
                # blown-open wire ends flanking the cleared gap
                self.place_fit("wire_belt_broken_4m", gap_x - 5.3, zc + 0.3, 26.0, 1.80, 0.35, sec, side, y_off=-0.07)
                self.place_fit("wire_belt_broken_4m", gap_x + 5.3, zc - 0.3, -24.0, 1.80, 0.35, sec, side, y_off=-0.07)
                self.place_fit("wire_belt_broken_4m", gap_x - 3.4, zc - 2.0, 68.0, 1.80, 0.35, sec, side, y_off=-0.07)
                self.place_fit("wire_belt_broken_4m", gap_x + 3.6, zc + 2.1, -62.0, 1.80, 0.35, sec, side, y_off=-0.07)

    def _aid_post(self, side: str) -> None:
        sec = "aid_post"
        cx, cz = 90.0, 150.0
        # dugout portal facing the front line (-Z)
        axes, p = self.flat(cx, cz, 180.0, y_off=-0.05)
        self.emit("dugout_entrance_a", p, axes, sec, side)
        # flanking sandbag walls and overhead protection pile
        self.place_fit("sandbag_parapet_4m", cx - 3.2, cz + 1.7, -65.0, 1.75, 0.30, sec, side, y_off=-0.09)
        self.place_fit("sandbag_parapet_4m", cx + 3.3, cz + 1.8, 62.0, 1.75, 0.30, sec, side, y_off=-0.09)
        self.place_fit("sandbag_pile_a", cx + 3.9, cz - 1.4, 14.0, 0.9, 0.45, sec, side, y_off=-0.06)
        for off, cm in ((-2.35, "sandbag_cluster_parapet_a"), (2.35, "sandbag_cluster_parapet_b")):
            self.place_fit(cm, cx + off, cz - 0.9, 180.0 + off * 8.0, 0.55, 0.20, sec, side, y_off=-0.04)
        # duckboard path toward the front
        for i, dz in enumerate((2.3, 4.7)):
            self.place_fit("duckboard_2p4_a" if i == 0 else "duckboard_2p4_b_broken", cx, cz - 2.2 - dz + 2.2,
                           90.0, 1.12, 0.42, sec, side, y_off=0.015)
        self.place_fit("duckboard_2p4_c_sunk", cx - 0.9, cz + 0.6, 40.0, 1.0, 0.38, sec, side, y_off=-0.01)
        # stores: crates, barrels, petrol, debris
        self.place_flat("crate_ammo_a", cx + 2.35, cz + 0.55, 12.0, sec, side, y_off=-0.01)
        self.place_flat("crate_grenade_b", cx - 2.25, cz + 0.45, -16.0, sec, side, y_off=-0.01)
        self.place_flat("barrel_a", cx - 3.15, cz - 0.45, 21.0, sec, side, y_off=-0.01)
        self.place_flat("barrel_a", cx + 3.05, cz + 0.15, -8.0, sec, side, y_off=-0.01)
        self.place_flat("petrol_can_a", cx + 2.95, cz + 0.95, 30.0, sec, side, y_off=0.0)
        for i, (dx, dz) in enumerate(((-1.9, -1.1), (1.7, -1.2), (0.6, 1.9), (-3.4, 1.1))):
            self.place_fit("debris_scatter_a" if i % 2 == 0 else "debris_scatter_b", cx + dx, cz + dz,
                           25.0 * i + 10.0, 0.45, 0.35, sec, side, y_off=-0.01)

    # ------------------------------------------------------------------
    # Neutral No Man's Land landmarks
    # ------------------------------------------------------------------
    def build_neutral(self) -> None:
        self._ruined_farm()
        self._ruined_mill()
        self._flooded_basin()
        self._orchard()
        self._graveyard()
        self._lone_tree()
        self._sunken_road()
        self._crater_debris_and_trees()
        self._pillbox_pair()

    def _local_to_world(self, cx: float, cz: float, yaw_deg: float, lx: float, lz: float) -> Tuple[float, float]:
        yaw = math.radians(yaw_deg)
        dx, dz = pf.rot2(lx, lz, yaw)
        return cx + dx, cz + dz

    def _ruin_compound(self, cx: float, cz: float, yaw_deg: float, sec: str, scale: float = 1.0,
                       extra_walls: bool = False) -> None:
        # Walls arranged around the cellar; ramp exits toward local +X and is kept clear.
        walls = [
            # lx, lz, module, yaw_offset, half_x, half_z
            (-3.3, -3.55, "ruin_wall_brick_a", 0.0, 1.4, 0.45),
            (0.15, -3.62, "ruin_wall_low_c", 2.0, 1.1, 0.38),
            (3.35, -3.55, "ruin_wall_brick_a", -3.0, 1.4, 0.45),
            (-4.95, -1.7, "ruin_wall_corner_b", -90.0, 1.2, 0.75),
            (-5.0, 1.55, "ruin_wall_brick_a", 90.0, 1.4, 0.45),
            (-3.35, 3.55, "ruin_wall_brick_a", 2.0, 1.4, 0.45),
            (0.1, 3.62, "ruin_wall_low_c", -3.0, 1.1, 0.38),
            (3.3, 3.55, "ruin_wall_brick_a", 4.0, 1.4, 0.45),
            (5.25, 3.45, "ruin_wall_corner_b", 95.0, 1.2, 0.75),
            (-4.05, -0.05, "ruin_wall_low_c", 88.0, 1.1, 0.38),
        ]
        if extra_walls:
            walls.extend([
                (3.65, -1.2, "ruin_wall_low_c", 92.0, 1.1, 0.38),
                (-6.4, 0.0, "ruin_wall_low_c", 90.0, 1.1, 0.38),
            ])
        for i, (lx, lz, mid, yaw_off, hx, hz) in enumerate(walls):
            wx, wz = self._local_to_world(cx, cz, yaw_deg, lx * scale, lz * scale)
            self.gated_fit(mid, wx, wz, yaw_deg + yaw_off, hx * scale, hz * scale, sec, NEUTRAL, y_off=-0.06,
                           gate_hx=hx * scale, gate_hz=hz * scale, max_var=0.75, max_corner_gap=0.32)
        rubble = [(-2.6, -3.15, 20.0), (2.5, -3.2, -15.0), (2.7, 3.15, 110.0), (-2.5, 3.15, 75.0), (0.1, -3.35, 5.0)]
        for i, (lx, lz, yaw_off) in enumerate(rubble):
            wx, wz = self._local_to_world(cx, cz, yaw_deg, lx * scale, lz * scale)
            self.gated_fit("ruin_rubble_pile_a", wx, wz, yaw_deg + yaw_off, 1.15 * scale, 0.65 * scale, sec, NEUTRAL, y_off=-0.04,
                           gate_hx=1.05 * scale, gate_hz=0.6 * scale, max_var=0.55, max_corner_gap=0.34)
        # sandbag fighting position facing local -Z (No Man's Land side) and broken wire
        for lx, lz, yaw_off in ((-2.0, -4.6, 0.0), (1.8, -4.65, 3.0)):
            wx, wz = self._local_to_world(cx, cz, yaw_deg, lx * scale, lz * scale)
            self.place_fit("sandbag_parapet_4m", wx, wz, yaw_deg + yaw_off, 1.80, 0.30, sec, NEUTRAL, y_off=-0.10)
        for lx, lz, yaw_off, mid in ((-3.4, -6.2, 12.0, "wire_belt_broken_4m"), (2.6, -6.4, -9.0, "wire_belt_straight_4m"),
                                     (4.8, -5.6, 34.0, "wire_belt_broken_4m")):
            wx, wz = self._local_to_world(cx, cz, yaw_deg, lx * scale, lz * scale)
            self.place_fit(mid, wx, wz, yaw_deg + yaw_off, 1.80, 0.35, sec, NEUTRAL, y_off=-0.07)
        # broken trees inside the compound + debris
        for lx, lz, mid, yaw_off in ((-1.0, 2.9, "tree_trunk_shattered_a", 30.0), (4.2, -2.9, "tree_trunk_leaning_b", -20.0),
                                     (-4.7, 2.7, "tree_stump_a", 0.0)):
            wx, wz = self._local_to_world(cx, cz, yaw_deg, lx * scale, lz * scale)
            self.gated_fit(mid, wx, wz, yaw_deg + yaw_off, 0.35 * scale, 0.35 * scale, sec, NEUTRAL, y_off=-0.08,
                           gate_hx=0.32 * scale, gate_hz=0.32 * scale, max_var=0.34, max_corner_gap=0.30)
        for i in range(7):
            lx = -4.2 + (i * 1.4)
            lz = -2.5 + ((i * 1.7) % 2) * 5.0
            wx, wz = self._local_to_world(cx, cz, yaw_deg, lx * scale, lz * scale)
            self.gated_fit("debris_scatter_a" if i % 2 == 0 else "debris_scatter_b", wx, wz, 25.0 * i,
                           0.45, 0.35, sec, NEUTRAL, y_off=-0.01,
                           gate_hx=0.32 * scale, gate_hz=0.24 * scale, max_var=0.28, max_corner_gap=0.30)
        # crates at the back wall edge (outside ramp lane)
        wx, wz = self._local_to_world(cx, cz, yaw_deg, -1.8 * scale, -0.3 * scale)
        self.place_flat("crate_ammo_a", wx, wz, yaw_deg + 15.0, sec, NEUTRAL, y_off=-0.02)
        wx, wz = self._local_to_world(cx, cz, yaw_deg, 0.9 * scale, 2.9 * scale)
        self.place_flat("barrel_a", wx, wz, yaw_deg - 20.0, sec, NEUTRAL, y_off=-0.04)

    def _ruined_farm(self) -> None:
        cel = pf.CELLARS[0]
        self._ruin_compound(cel["x"], cel["z"], cel["yaw_deg"], "ruined_farm", 1.0, extra_walls=False)
        # orchard/wall fragments and a shattered trunk at the farm apron
        self.gated_fit("tree_branches_a", cel["x"] - 7.6, cel["z"] + 2.2, 35.0, 0.9, 0.9, "ruined_farm", NEUTRAL, y_off=-0.04,
                       gate_hx=0.7, gate_hz=0.7, max_var=0.34, max_corner_gap=0.30)
        self.gated_fit("tree_trunk_shattered_a", cel["x"] + 6.9, cel["z"] - 4.6, -22.0, 0.35, 0.35, "ruined_farm", NEUTRAL, y_off=-0.08,
                       gate_hx=0.3, gate_hz=0.3, max_var=0.3, max_corner_gap=0.30)
        self.gated_fit("tree_log_fallen_a", cel["x"] - 8.2, cel["z"] - 3.0, 25.0, 1.60, 0.30, "ruined_farm", NEUTRAL, y_off=-0.04,
                       gate_hx=1.45, gate_hz=0.26, max_var=0.34, max_corner_gap=0.30)

    def _ruined_mill(self) -> None:
        cel = pf.CELLARS[1]
        self._ruin_compound(cel["x"], cel["z"], cel["yaw_deg"], "ruined_mill", 1.12, extra_walls=True)
        self.gated_fit("ruin_wall_brick_a", cel["x"] - 3.0, cel["z"] - 5.9, 6.0, 1.4, 0.45, "ruined_mill", NEUTRAL, y_off=-0.06,
                       gate_hx=1.35, gate_hz=0.4, max_var=0.75, max_corner_gap=0.32)
        self.gated_fit("ruin_wall_low_c", cel["x"] + 5.6, cel["z"] - 4.6, 100.0, 1.1, 0.38, "ruined_mill", NEUTRAL, y_off=-0.06,
                       gate_hx=1.05, gate_hz=0.35, max_var=0.75, max_corner_gap=0.32)
        self.gated_fit("tree_trunk_shattered_a", cel["x"] + 6.4, cel["z"] + 5.6, 55.0, 0.35, 0.35, "ruined_mill", NEUTRAL, y_off=-0.08,
                       gate_hx=0.3, gate_hz=0.3, max_var=0.3, max_corner_gap=0.30)
        self.gated_fit("tree_branches_a", cel["x"] - 7.0, cel["z"] - 4.2, -15.0, 0.9, 0.9, "ruined_mill", NEUTRAL, y_off=-0.04,
                       gate_hx=0.7, gate_hz=0.7, max_var=0.34, max_corner_gap=0.30)
        self.gated_fit("debris_scatter_b", cel["x"] + 5.2, cel["z"] + 3.0, 40.0, 0.45, 0.35, "ruined_mill", NEUTRAL, y_off=-0.01,
                       gate_hx=0.32, gate_hz=0.24, max_var=0.28, max_corner_gap=0.30)

    def _flooded_basin(self) -> None:
        sec = "flooded_basin"
        sp = self.sp
        cx, cz = pf.BASIN_CENTER
        level = sp.basin_level
        # find shoreline points around the basin ellipse where ground ~ water level
        shore: List[Tuple[float, float, float]] = []
        for ang_i in range(72):
            ang = ang_i * math.tau / 72.0
            for rad in (8.0, 9.5, 11.0, 12.5, 14.0, 15.5, 17.0, 18.5, 20.0):
                px = cx + math.cos(ang) * rad
                pz = cz + math.sin(ang) * rad * 0.82
                if pf.corridor_sample(sp, px, pz).dist < 4.0 or pf.road_distance(px, pz) < 5.0:
                    continue
                h = self.ground(px, pz)
                if abs(h - level) < 0.22:
                    shore.append((px, pz, ang))
                    break
        # pick spread-out shore points deterministically
        chosen: List[Tuple[float, float, float]] = []
        for px, pz, ang in shore:
            if all(math.hypot(px - q[0], pz - q[1]) > 3.6 for q in chosen):
                chosen.append((px, pz, ang))
        mods = ["duckboard_2p4_c_sunk", "duckboard_stack_a", "duckboard_2p4_b_broken", "duckboard_2p4_c_sunk",
                "debris_scatter_a", "tree_log_fallen_a", "tree_stump_a", "tree_trunk_leaning_b", "sandbag_cluster_low_a",
                "debris_scatter_b", "duckboard_2p4_a", "debris_scatter_a"]
        for i, (px, pz, ang) in enumerate(chosen[:14]):
            mid = mods[i % len(mods)]
            yaw = math.degrees(ang) + 35.0 * i
            if mid in ("duckboard_2p4_c_sunk", "duckboard_2p4_b_broken", "duckboard_2p4_a"):
                self.place_fit(mid, px, pz, yaw + 90.0, 1.10, 0.40, sec, NEUTRAL, y_off=-0.02)
            elif mid == "duckboard_stack_a":
                self.place_fit(mid, px, pz, yaw, 1.15, 0.46, sec, NEUTRAL, y_off=-0.02)
            elif mid == "tree_log_fallen_a":
                self.place_fit(mid, px, pz, yaw + 15.0, 1.9, 0.36, sec, NEUTRAL, y_off=-0.04)
            elif mid in ("tree_stump_a", "tree_trunk_leaning_b"):
                self.place_fit(mid, px, pz, yaw, 0.38, 0.38, sec, NEUTRAL, y_off=-0.08)
            elif mid.startswith("sandbag"):
                self.place_fit(mid, px, pz, yaw, 0.55, 0.20, sec, NEUTRAL, y_off=-0.04)
            elif mid.startswith("crater_rim"):
                self.place_fit(mid, px, pz, yaw, 1.1, 0.7, sec, NEUTRAL, y_off=-0.05)
            else:
                self.place_fit(mid, px, pz, yaw, 0.45, 0.35, sec, NEUTRAL, y_off=-0.01)
        # extra shore debris scatter
        for i in range(6):
            ang = i * 1.07 + 0.4
            for rad in (10.5, 13.0, 16.0, 19.0):
                px = cx + math.cos(ang) * rad
                pz = cz + math.sin(ang) * rad * 0.82
                if pf.corridor_sample(sp, px, pz).dist > 4.2 and pf.road_distance(px, pz) > 5.0 and abs(self.ground(px, pz) - level) < 0.5:
                    self.place_fit("debris_scatter_a" if i % 2 == 0 else "debris_scatter_b", px, pz, 40.0 * i, 0.45, 0.35, sec, NEUTRAL, y_off=-0.01)
                    break

    def _orchard(self) -> None:
        sec = "orchard"
        cx, cz = 118.0, 20.0
        k = 0
        for row in range(4):
            for col in range(5):
                px = cx - 6.0 + col * 3.0 + 0.35 * math.sin((row * 5 + col) * 1.3)
                pz = cz - 4.2 + row * 2.8 + 0.30 * math.cos((row * 3 + col) * 1.7)
                if math.hypot(px - 114.0, pz - 18.0) < 1.2:
                    continue
                if k % 7 == 3:
                    mid = "tree_trunk_shattered_a"
                    self.place_fit(mid, px, pz, 37.0 * k % 360.0, 0.33, 0.33, sec, NEUTRAL, y_off=-0.08)
                elif k % 9 == 5:
                    mid = "tree_trunk_leaning_b"
                    self.place_fit(mid, px, pz, 53.0 * k % 360.0, 0.36, 0.36, sec, NEUTRAL, y_off=-0.08)
                else:
                    mid = "tree_stump_a"
                    self.place_fit(mid, px, pz, 41.0 * k % 360.0, 0.40, 0.40, sec, NEUTRAL, y_off=-0.07)
                k += 1
        self.place_fit("ruin_wall_low_c", cx - 7.2, cz + 2.6, 12.0, 1.1, 0.38, sec, NEUTRAL, y_off=-0.06)
        self.place_fit("ruin_wall_low_c", cx - 4.8, cz + 5.9, 84.0, 1.1, 0.38, sec, NEUTRAL, y_off=-0.06)
        self.place_fit("tree_log_fallen_a", cx + 4.6, cz - 5.6, 28.0, 1.6, 0.30, sec, NEUTRAL, y_off=-0.04)
        self.place_fit("tree_branches_a", cx + 1.2, cz + 5.2, 15.0, 0.9, 0.9, sec, NEUTRAL, y_off=-0.04)
        for i in range(6):
            self.place_fit("debris_scatter_a" if i % 2 == 0 else "debris_scatter_b",
                           cx - 5.5 + i * 2.1, cz - 5.0 + (i % 3) * 2.4, 31.0 * i, 0.45, 0.35, sec, NEUTRAL, y_off=-0.01)

    def _graveyard(self) -> None:
        sec = "graveyard"
        cx, cz = 80.0, -45.0
        # ruined low boundary walls (the 42-module kit has no headstone module)
        for lx, lz, yaw in ((-3.0, -2.4, 0.0), (0.2, -2.6, 3.0), (3.1, -2.3, -2.0), (-2.6, 2.5, 178.0),
                            (1.0, 2.7, 184.0), (3.4, 2.2, 170.0)):
            wx, wz = self._local_to_world(cx, cz, 12.0, lx, lz)
            self.place_fit("ruin_wall_low_c", wx, wz, 12.0 + yaw, 1.10, 0.38, sec, NEUTRAL, y_off=-0.07)
        self.place_fit("ruin_rubble_pile_a", cx + 0.8, cz + 0.6, 25.0, 1.05, 0.60, sec, NEUTRAL, y_off=-0.05)
        self.place_fit("tree_trunk_leaning_b", cx - 2.2, cz - 0.6, -28.0, 0.36, 0.36, sec, NEUTRAL, y_off=-0.08)
        self.place_fit("tree_branches_a", cx + 2.4, cz - 0.2, 40.0, 0.85, 0.85, sec, NEUTRAL, y_off=-0.04)
        for i in range(5):
            self.place_fit("debris_scatter_a" if i % 2 == 0 else "debris_scatter_b",
                           cx - 3.4 + i * 1.7, cz - 1.2 + (i % 2) * 2.3, 33.0 * i, 0.42, 0.32, sec, NEUTRAL, y_off=-0.01)

    def _lone_tree(self) -> None:
        sec = "lone_tree"
        cx, cz = -110.0, 30.0
        self.place_fit("tree_trunk_shattered_a", cx, cz, 22.0, 0.36, 0.36, sec, NEUTRAL, y_off=-0.08)
        self.place_fit("tree_stump_a", cx + 1.5, cz - 1.1, 55.0, 0.40, 0.40, sec, NEUTRAL, y_off=-0.07)
        self.place_fit("tree_branches_a", cx - 1.7, cz + 1.3, -20.0, 0.9, 0.9, sec, NEUTRAL, y_off=-0.04)
        self.place_fit("tree_log_fallen_a", cx + 0.9, cz + 2.6, 64.0, 1.6, 0.30, sec, NEUTRAL, y_off=-0.04)
        for i in range(4):
            self.place_fit("debris_scatter_a" if i % 2 == 0 else "debris_scatter_b",
                           cx - 2.0 + i * 1.3, cz - 2.1 + (i % 2) * 1.4, 37.0 * i, 0.42, 0.32, sec, NEUTRAL, y_off=-0.01)

    def _sunken_road(self) -> None:
        sec = "sunken_road"
        pts = pf.ROAD_POINTS
        lens = pf.polyline_lengths(pts)
        total = lens[-1]
        # road centreline anchors & props on the banks / shoulders (clear of the 1.7 m floor)
        for k, frac in enumerate((0.12, 0.26, 0.42, 0.55, 0.68, 0.82)):
            s = total * frac
            px, pz, tx, tz = pf.polyline_sample(pts, s)
            nx, nz = -tz, tx
            sgn = 1.0 if k % 2 == 0 else -1.0
            # bank debris / crater rim / broken tree just on top of the bank
            lat = 4.5 + 0.6 * math.sin(k * 1.9)
            wx = px + nx * lat * sgn
            wz = pz + nz * lat * sgn
            if k % 3 == 0:
                self.place_fit("crater_rim_debris_a" if k % 2 == 0 else "crater_rim_debris_b", wx, wz, 40.0 * k, 1.1, 0.7, sec, NEUTRAL, y_off=-0.05)
            elif k % 3 == 1:
                self.place_fit("tree_stump_a", wx, wz, 30.0 * k, 0.40, 0.40, sec, NEUTRAL, y_off=-0.07)
            else:
                self.place_fit("tree_trunk_leaning_b", wx, wz, 25.0 * k, 0.34, 0.34, sec, NEUTRAL, y_off=-0.08)
            # debris scatter on the opposite shoulder closer to the road edge
            wx2 = px - nx * 2.9 * sgn
            wz2 = pz - nz * 2.9 * sgn
            self.place_fit("debris_scatter_b" if k % 2 == 0 else "debris_scatter_a", wx2, wz2, 27.0 * k + 12.0, 0.42, 0.32, sec, NEUTRAL, y_off=-0.01)
        # sunken duckboard fragments on the muddy road floor (flat, walkable)
        for k, frac in enumerate((0.2, 0.37, 0.62, 0.79)):
            s = total * frac
            px, pz, tx, tz = pf.polyline_sample(pts, s)
            nx, nz = -tz, tx
            lat = 1.05 if k % 2 == 0 else -1.05
            self.place_fit("duckboard_2p4_c_sunk" if k % 2 == 0 else "duckboard_2p4_b_broken",
                           px + nx * lat, pz + nz * lat, yaw_align((tx, tz)) + 8.0 * (1 if k % 2 else -1), 1.1, 0.40, sec, NEUTRAL, y_off=-0.015)
        # road centre anchor point marker prop: broken wire on bank near NML centre
        px, pz, tx, tz = pf.polyline_sample(pts, total * 0.48)
        nx, nz = -tz, tx
        self.gated_fit("wire_belt_broken_4m", px + nx * 3.9, pz + nz * 3.9, 20.0, 1.8, 0.35, sec, NEUTRAL, y_off=-0.07,
                       gate_hx=1.5, gate_hz=0.3, max_var=0.5, max_corner_gap=0.30)

    def _crater_debris_and_trees(self) -> None:
        sp = self.sp
        sec = "nml_craters"
        sp_pl = next(pl for pl in sp.polylines if pl.id == "british_sap_head")
        crossing = sp._crossing_lane()
        k = 0
        for c in sp.craters:
            if c.basin or c.radius < 1.1:
                continue
            if k >= 30:
                break
            if pf.corridor_sample(sp, c.cx, c.cz).dist < c.radius + 4.5:
                continue
            if pf.road_distance(c.cx, c.cz) < c.radius + 4.0:
                continue
            if pf.polyline_point_distance(crossing, c.cx, c.cz) < c.radius + 2.5:
                continue
            ang = pf._hash2(int(c.cx * 13 + c.cz * 7), 5, pf.SEED) * math.tau
            if pf.corridor_sample(sp, c.cx, c.cz).dist < c.radius + 4.2 or pf.road_distance(c.cx, c.cz) < c.radius + 3.6:
                continue
            mid = ("crater_rim_debris_a", "crater_rim_debris_b", "crater_rim_rubble_a")[k % 3]
            self.place_ring(mid, c.cx, c.cz, max(1.25, c.radius * 0.85), math.degrees(ang) + 60.0 * k, sec, NEUTRAL)
            if k % 3 == 0:
                px = c.cx + math.cos(ang) * c.radius * 1.9
                pz = c.cz + math.sin(ang) * c.radius * 1.9
                if pf.corridor_sample(sp, px, pz).dist > 3.8 and pf.road_distance(px, pz) > 3.8:
                    self.gated_fit("debris_scatter_a" if k % 2 == 0 else "debris_scatter_b", px, pz,
                                   35.0 * k, 0.42, 0.32, sec, NEUTRAL, y_off=-0.01,
                                   gate_hx=0.32, gate_hz=0.24, max_var=0.28)
            k += 1
        # shattered trees and debris scattered across No Man's Land
        placed = 0
        idx = 0
        while placed < 16 and idx < 400:
            idx += 1
            x = -112.0 + pf._hash2(idx, 1, pf.SEED + 909) * 224.0
            z = -58.0 + pf._hash2(idx, 2, pf.SEED + 909) * 116.0
            if pf.corridor_sample(sp, x, z).dist < 4.6:
                continue
            if pf.road_distance(x, z) < 4.6:
                continue
            if pf.polyline_point_distance(crossing, x, z) < 2.4:
                continue
            if math.hypot(x - 90.0, z - 1.5) < 12.5 or math.hypot(x + 104.0, z + 151.0) < 12.5:
                continue
            if math.hypot(x + 70.0, z + 10.0) < 20.0 or math.hypot(x - 118.0, z - 20.0) < 10.0:
                continue
            if math.hypot(x - 80.0, z + 45.0) < 7.5:
                continue
            mid = ("tree_trunk_shattered_a", "tree_stump_a", "tree_trunk_leaning_b", "tree_log_fallen_a", "tree_branches_a",
                   "debris_scatter_a", "debris_scatter_b")[placed % 7]
            yaw = pf._hash2(idx, 3, pf.SEED + 909) * 360.0
            if mid == "tree_log_fallen_a":
                ok = self.gated_fit(mid, x, z, yaw, 1.6, 0.32, sec, NEUTRAL, y_off=-0.04,
                                    gate_hx=1.45, gate_hz=0.26, max_var=0.34)
            elif mid == "tree_branches_a":
                ok = self.gated_fit(mid, x, z, yaw, 0.9, 0.9, sec, NEUTRAL, y_off=-0.04,
                                    gate_hx=0.7, gate_hz=0.7, max_var=0.32)
            elif mid == "tree_trunk_shattered_a":
                ok = self.gated_fit(mid, x, z, yaw, 0.36, 0.36, sec, NEUTRAL, y_off=-0.08,
                                    gate_hx=0.3, gate_hz=0.3, max_var=0.26)
            elif mid == "tree_stump_a":
                ok = self.gated_fit(mid, x, z, yaw, 0.40, 0.40, sec, NEUTRAL, y_off=-0.07,
                                    gate_hx=0.34, gate_hz=0.34, max_var=0.28)
            elif mid == "tree_trunk_leaning_b":
                ok = self.gated_fit(mid, x, z, yaw, 0.36, 0.36, sec, NEUTRAL, y_off=-0.08,
                                    gate_hx=0.3, gate_hz=0.3, max_var=0.26)
            else:
                ok = self.gated_fit(mid, x, z, yaw, 0.42, 0.32, sec, NEUTRAL, y_off=-0.01,
                                    gate_hx=0.32, gate_hz=0.24, max_var=0.26)
            if ok:
                placed += 1
        # extra floor debris scatter (NML, crater rims, far from corridors)
        spread = 0
        idx = 0
        while spread < 34 and idx < 500:
            idx += 1
            x = -116.0 + pf._hash2(idx, 11, pf.SEED + 1201) * 232.0
            z = -62.0 + pf._hash2(idx, 12, pf.SEED + 1201) * 124.0
            if pf.corridor_sample(sp, x, z).dist < 3.7 or pf.road_distance(x, z) < 3.4:
                continue
            if pf.polyline_point_distance(crossing, x, z) < 2.2:
                continue
            if abs(abs(z) - 60.0) < 5.0 and 28.0 < abs(x) < 97.0:
                continue
            ok = self.gated_fit("debris_scatter_a" if spread % 2 == 0 else "debris_scatter_b", x, z,
                                41.0 * spread, 0.42, 0.32, sec, NEUTRAL, y_off=-0.01,
                                gate_hx=0.32, gate_hz=0.24, max_var=0.28, max_corner_gap=0.30)
            if ok:
                spread += 1
            elif idx > 480:
                break

    def _pillbox_emplacement(self, cx: float, cz: float, facing: Tuple[float, float], yaw_deg: float, sec: str) -> None:
        # Concrete MG emplacement assembled from three pillbox embrasure modules.
        def local(lx: float, lz: float) -> Tuple[float, float]:
            return self._local_to_world(cx, cz, yaw_deg, lx, lz)

        wx, wz = local(0.0, 0.0)
        self.place_flat("pillbox_embrasure_a", wx, wz, yaw_deg, sec, NEUTRAL, y_off=-0.26)
        for sgn, yaw_off in ((-1.0, 16.0), (1.0, -16.0)):
            wx, wz = local(1.58 * sgn, -0.30)
            self.place_flat("pillbox_embrasure_a", wx, wz, yaw_deg + yaw_off, sec, NEUTRAL, y_off=-0.30)
        for sgn in (-1.0, 1.0):
            wx, wz = local(3.0 * sgn, -0.95)
            self.gated_fit("sandbag_cluster_parapet_a" if sgn < 0 else "sandbag_cluster_parapet_b", wx, wz,
                           yaw_deg, 0.55, 0.20, sec, NEUTRAL, y_off=-0.04, gate_hx=0.42, gate_hz=0.14, max_var=0.35)
            wx, wz = local(2.7 * sgn, -2.25)
            if self.gate_ok(wx, wz, yaw_deg + 20.0 * sgn, 0.35, 0.25, max_var=0.25):
                self.place_flat("barrel_a" if sgn < 0 else "crate_ammo_a", wx, wz, yaw_deg + 20.0 * sgn, sec, NEUTRAL, y_off=-0.02)
        wx, wz = local(1.5, -2.9)
        self.gated_fit("wire_belt_broken_4m", wx, wz, yaw_deg + 18.0, 1.8, 0.35, sec, NEUTRAL, y_off=-0.07,
                       gate_hx=1.5, gate_hz=0.3, max_var=0.6, max_corner_gap=0.30)
        wx, wz = local(-2.7, -2.8)
        self.gated_fit("debris_scatter_a", wx, wz, yaw_deg - 30.0, 0.45, 0.35, sec, NEUTRAL, y_off=-0.01,
                       gate_hx=0.32, gate_hz=0.24, max_var=0.28, max_corner_gap=0.30)
        wx, wz = local(-0.5, -2.9)
        self.place_fit("debris_scatter_b", wx, wz, yaw_deg + 12.0, 0.45, 0.35, sec, NEUTRAL, y_off=-0.01)

    def _pillbox_pair(self) -> None:
        sec = "pillbox"
        # landmark juniper_pillbox at (-50,-95) on the German line (faces +Z toward NML)
        self._pillbox_emplacement(-45.8, -95.0, (0.0, 1.0), 0.0, sec)
        # side-parity counterpart at the 180-degree rotated British position (faces -Z)
        self._pillbox_emplacement(45.8, 95.0, (0.0, -1.0), 180.0, sec)

    # ------------------------------------------------------------------
    # Mirror side layer to the German side
    # ------------------------------------------------------------------
    def mirror_side_layer(self) -> None:
        authored = [inst for inst in self.instances if inst["side"] == SIDE_B]
        for inst in authored:
            b = inst["b"]
            axes = ((b[0], b[1], b[2]), (b[3], b[4], b[5]), (b[6], b[7], b[8]))
            mx = mirror_axes(axes)
            p = inst["p"]
            ox, oy, oz = p
            # keep the authored ground offset on the mirrored terrain sample
            off = oy - self.ground(ox, oz)
            mx_x, mx_z = -ox, -oz
            my = self.ground(mx_x, mx_z) + off
            self.instances.append({
                "m": inst["m"],
                "p": [round(mx_x, 4), round(my, 4), round(mx_z, 4)],
                "b": flatten_axes(mx),
                "s": inst["s"],
                "side": SIDE_G,
                "sh": inst["sh"],
            })
        # mirror ladder anchors
        lad = [a for a in self.traversal_anchors if a["kind"] == "ladder"]
        for a in lad:
            mp = [-a["pos"][0], a["pos"][1], -a["pos"][2]]
            mt = [-a["top"][0], a["top"][1], -a["top"][2]]
            self.traversal_anchors.append({
                **a,
                "id": a["id"].replace("british", "german"),
                "side": SIDE_G,
                "pos": [round(mp[0], 4), round(mp[1], 4), round(mp[2], 4)],
                "top": [round(mt[0], 4), round(mt[1], 4), round(mt[2], 4)],
            })

    def mirror_vault_anchors(self) -> None:
        """Vault anchors are generated for British comm ramps; add rotated German copies."""
        vs = [a for a in self.traversal_anchors if a["kind"] == "vault" and a["side"] == SIDE_B]
        for a in vs:
            p = a["pos"]
            lp = a["land_pos"]
            suffix = a["id"][len("vault_"):] if a["id"].startswith("vault_") else a["id"]
            self.traversal_anchors.append({
                **a,
                "id": "vault_german_" + suffix,
                "side": SIDE_G,
                "pos": [round(-p[0], 4), p[1], round(-p[2], 4)],
                "land_pos": [round(-lp[0], 4), lp[1], round(-lp[2], 4)],
            })

    # ------------------------------------------------------------------
    # Anchors, walk ranges, assembly
    # ------------------------------------------------------------------
    def walk_ranges(self) -> Dict[str, List[List[float]]]:
        ranges: Dict[str, List[List[float]]] = {}
        for pl in self.sp.polylines:
            lens = pf.polyline_lengths(pl.points)
            total = lens[-1]
            s0, s1 = 0.3, total - 0.3
            if pl.id.endswith("dugout_spur"):
                s1 = total - 1.45
            if pl.family == "sap":
                s1 = total - 0.4
            if s0 >= s1:
                continue
            ranges[pl.id] = [[round(s0, 3), round(s1, 3)]]
        return ranges

    def build_walk_samples(self, ranges: Dict[str, List[List[float]]]) -> List[Tuple[float, float, float, float, str]]:
        out: List[Tuple[float, float, float, float, str]] = []
        for pl in self.sp.polylines:
            rg = ranges.get(pl.id)
            if not rg:
                continue
            lens = pf.polyline_lengths(pl.points)
            cmin, cmax = pf.CORE_EXTENTS[pl.family]
            if pl.family in ("front", "support"):
                floor_off = (pf.bt.BAY_FLOOR_REAR + pf.bt.BAY_FLOOR_FRONT) * 0.5
            else:
                floor_off = 0.0
            for (s0, s1) in rg:
                s = s0
                while s <= s1 + 1e-9:
                    px, pz, tx, tz = pf.polyline_sample(pl.points, s)
                    # lateral floor direction: facing normal for front/support, right-hand for symmetric
                    if pl.family in ("front", "support"):
                        nx, nz = -tz, tx
                        if nx * pl.facing[0] + nz * pl.facing[1] < 0.0:
                            nx, nz = -nx, -nz
                        if abs(nx * pl.facing[0] + nz * pl.facing[1]) < 1e-6:
                            # near-perpendicular strongpoint sides: find nearest segment normal
                            nx, nz = 0.0, 0.0
                            bestd = 1e9
                            for seg in pl.segments:
                                ux = px - seg.ax
                                uz = pz - seg.az
                                t = max(0.0, min(seg.length, ux * seg.tx + uz * seg.tz))
                                d = math.hypot(px - (seg.ax + seg.tx * t), pz - (seg.az + seg.tz * t))
                                if d < bestd:
                                    bestd = d
                                    nx, nz = seg.nx, seg.nz
                    else:
                        nx, nz = -tz, tx
                    wx = px + nx * floor_off
                    wz = pz + nz * floor_off
                    gy = self.field.ground_height(wx, wz)
                    # slope only checked when snapped/used for anchors
                    out.append((wx, wz, gy, 0.0, pl.id + f"@{s:.2f}"))
                    s += 0.25
        return out

    def build_anchors(self, walk: List[Tuple[float, float, float, float, str]], ranges: Dict[str, List[List[float]]]) -> List[Dict[str, Any]]:
        sector = json.loads(SECTOR_PATH.read_text(encoding="utf-8"))
        anchors: List[Dict[str, Any]] = []

        def snap(pos: Sequence[float], prefer_centerline: bool = True, max_dist: float = 10.0) -> Dict[str, Any]:
            tx, tz = float(pos[0]), float(pos[1])
            if prefer_centerline and walk:
                best = None
                best_d = 1e9
                for (wx, wz, gy, _sl, src) in walk:
                    d = math.hypot(wx - tx, wz - tz)
                    if d < best_d:
                        best_d = d
                        best = (wx, wz, gy, src)
                if best is not None and best_d <= max_dist:
                    slope = self.field.slope_deg(best[0], best[1])
                    ok = slope <= 46.0
                    return {
                        "pos": [round(best[0], 4), round(self.field.ground_height(best[0], best[1]), 4), round(best[1], 4)],
                        "sector_pos": [round(tx, 4), round(tz, 4)],
                        "snap_error_m": round(best_d, 3),
                        "snap_source": "centerline",
                        "walkable": bool(ok),
                        "slope_deg": round(slope, 2),
                        "ground_source": self.field.ground_source(best[0], best[1]),
                    }
            gy = self.field.ground_height(tx, tz)
            slope = self.field.slope_deg(tx, tz)
            return {
                "pos": [round(tx, 4), round(gy, 4), round(tz, 4)],
                "sector_pos": [round(tx, 4), round(tz, 4)],
                "snap_error_m": 0.0,
                "snap_source": "terrain",
                "walkable": bool(slope <= 46.0),
                "slope_deg": round(slope, 2),
                "ground_source": self.field.ground_source(tx, tz),
            }

        for node in sector.get("trench_nodes", []):
            rad = float(node.get("radius_m", 5.0))
            info = snap(node["pos"], True, max(6.0, rad + 4.0))
            anchors.append({"id": node["id"], "category": "trench_node", "role": node.get("role"), "side": node.get("side"), "kind": node.get("kind"), **info})
        for lane in sector.get("spawn_lanes", []):
            info = snap(lane["pos"], True, 6.0)
            anchors.append({"id": lane["id"], "category": "spawn_lane", "role": lane.get("role"), "side": lane.get("side"), "kind": lane.get("kind"), **info})
        for dg in sector.get("dugouts", []):
            info = snap(dg["entry_pos"], True, 8.0)
            anchors.append({"id": dg["id"], "category": "dugout", "role": dg.get("role"), "side": dg.get("side"), "kind": "dugout", **info})
        for lm in sector.get("landmarks", []):
            prefer = lm["kind"] not in ("flooded_crater_basin", "ruined_farm", "ruined_mill", "sunken_road")
            info = snap(lm["pos"], prefer, 10.0)
            anchors.append({"id": lm["id"], "category": "landmark", "role": lm["kind"], "side": "neutral", "kind": lm["kind"], **info})
        # cellars: floor + ramp top anchors
        for cel in pf.CELLARS:
            fx, fz = cel["x"], cel["z"]
            fy = self.field.ground_height(fx, fz)
            yaw = math.radians(cel["yaw_deg"])
            rx, rz = cel["x"] + pf.rot2(cel["hx"] + cel["ramp_len"] + 0.35, 0.0, yaw)[0], cel["z"] + pf.rot2(cel["hx"] + cel["ramp_len"] + 0.35, 0.0, yaw)[1]
            anchors.append({
                "id": cel["id"] + "_floor", "category": "cellar", "role": "cellar_floor", "side": "neutral", "kind": "cellar",
                "pos": [round(fx, 4), round(fy, 4), round(fz, 4)], "sector_pos": [round(fx, 4), round(fz, 4)],
                "snap_error_m": 0.0, "snap_source": "terrain", "walkable": True,
                "slope_deg": round(self.field.slope_deg(fx, fz), 2), "ground_source": self.field.ground_source(fx, fz),
            })
            anchors.append({
                "id": cel["id"] + "_ramp_top", "category": "cellar", "role": "cellar_ramp_top", "side": "neutral", "kind": "cellar_ramp",
                "pos": [round(rx, 4), round(self.field.ground_height(rx, rz), 4), round(rz, 4)],
                "sector_pos": [round(rx, 4), round(rz, 4)], "snap_error_m": 0.0, "snap_source": "terrain",
                "walkable": True, "slope_deg": round(self.field.slope_deg(rx, rz), 2),
                "ground_source": self.field.ground_source(rx, rz),
            })
        # wire gaps (British north shell-cut gap and its 180-degree German counterpart)
        for gid, gx, gz, side in (("wire_gap_british_north", 58.0, 60.0, SIDE_B), ("wire_gap_german_north", -58.0, -60.0, SIDE_G)):
            info = snap((gx, gz), False)
            anchors.append({"id": gid, "category": "wire_gap", "role": "wire_gap", "side": side, "kind": "wire_gap", **info})
        # sunken road centre & basin causeway/intel points
        for aid, ax, az, role in (("sunken_road_center", 0.0, 0.0, "sunken_road"), ("basin_causeway", -58.0, -22.0, "flooded_basin")):
            info = snap((ax, az), False)
            anchors.append({"id": aid, "category": "landmark", "role": role, "side": "neutral", "kind": role, **info})
        return anchors

    def assemble(self) -> Dict[str, Any]:
        self.build_side_layer()
        self.build_neutral()
        self.mirror_side_layer()
        self.mirror_vault_anchors()
        ranges = self.walk_ranges()
        walk = self.build_walk_samples(ranges)
        anchors = self.build_anchors(walk, ranges)
        # deterministic ordering: side, section, module, x, z
        side_order = {SIDE_B: 0, SIDE_G: 1, NEUTRAL: 2}
        self.instances.sort(key=lambda i: (side_order[i["side"]], i["s"], i["m"], i["p"][0], i["p"][2], i["p"][1]))
        self.traversal_anchors.sort(key=lambda a: (a["kind"], a["side"], a["id"]))
        section_counts: Dict[str, int] = {}
        module_counts: Dict[str, int] = {}
        side_counts: Dict[str, int] = {}
        tri_total = 0
        tri_shadow = 0
        for inst in self.instances:
            section_counts[inst["s"]] = section_counts.get(inst["s"], 0) + 1
            module_counts[inst["m"]] = module_counts.get(inst["m"], 0) + 1
            side_counts[inst["side"]] = side_counts.get(inst["side"], 0) + 1
            tris = int(self.modules[inst["m"]]["tris"])
            tri_total += tris
            if inst["sh"]:
                tri_shadow += tris
        gaps = []
        for side, sx in ((SIDE_B, 1.0), (SIDE_G, -1.0)):
            gaps.append({"id": f"wire_gap_{'british' if side == SIDE_B else 'german'}_north", "side": side,
                         "belt": f"{'british' if side == SIDE_B else 'german'}_wire_north",
                         "center": [58.0 * sx, 60.0 * sx], "gap_width_m": 8.4, "clear_half_width_m": 4.0})
        crossing = self.sp._crossing_lane()
        lanes = [
            {"id": "north_gap_lane", "kind": "wire_gap_crossing", "points": [list(p) for p in crossing], "clear_half_width_m": 0.8},
            {"id": "sunken_road_lane", "kind": "sunken_road", "points": [list(p) for p in pf.ROAD_POINTS], "clear_half_width_m": 1.2},
        ]
        kit = {
            "schema": "janus-ww1-pocket-kit-v1",
            "manifest": "res://game/assets/eras/ww1/trench_kit/manifest.json",
            "symmetry": {
                "transform": "rotate_180_about_y_origin",
                "map": "(x, y, z) -> (-x, y, -z)",
                "yaw_offset_deg": 180.0,
                "matrix": [[-1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, -1.0]],
            },
            "instance_count": len(self.instances),
            "side_counts": side_counts,
            "section_counts": dict(sorted(section_counts.items())),
            "module_counts": dict(sorted(module_counts.items())),
            "triangle_total_lod0": tri_total,
            "shadow_triangle_total": tri_shadow,
            "instances": self.instances,
            "anchors": anchors,
            "traversal_anchors": self.traversal_anchors,
            "wire_gaps": gaps,
            "crossing_lanes": lanes,
            "walk_ranges": ranges,
            "floor_ok_modules": sorted(FLOOR_OK),
            "no_shadow_modules": sorted(NO_SHADOW),
        }
        return kit


def build_kit_layout(field: pf.Field) -> Dict[str, Any]:
    kb = KitBuilder(field)
    return kb.assemble()
