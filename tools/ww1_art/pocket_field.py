"""Deterministic WW1 Juniper Trench pocket terrain model (pure stdlib).

Defines the 256 x 320 m playable pocket compiled inside the 1024 m
`ancre_trois_tilleuls` sector context. Coordinates are pocket-local metres,
identical to the node positions in `game/data/eras/ww1/sector_ancre_juniper.json`:
x in [-128, 128] (frontage) and z in [-160, 160] (depth). British line is at
z=+90 facing No Man's Land (-z), German line is at z=-90 facing +z; the German
side geometry is the exact 180 degree rotation `(x, z) -> (-x, -z)` of the
British side geometry.

The module owns:
  * the corridor polyline network (front/support/comm/sap/dugout/strongpoint)
  * base relief, sunken road, cellars, craters, basin and sumps
  * analytic height + profile evaluation
  * compiled strip / terrain / shadow / apron / water / splat builders
  * `Field`: runtime-parity sampler for heightfield, terrain mesh triangles and
    corridor strip triangles (exact rendered-triangle parity).
"""

from __future__ import annotations

import math
import struct
import sys
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, Dict, Iterable, List, Optional, Sequence, Tuple

_ART_DIR = Path(__file__).resolve().parent
if str(_ART_DIR) not in sys.path:
    sys.path.insert(0, str(_ART_DIR))

import build_terrain as bt  # noqa: E402

clamp = bt.clamp
lerp = bt.lerp
smoothstep = bt.smoothstep
value_noise = bt.value_noise
fbm = bt.fbm
_main_profile = bt._main_profile
_mound = bt._mound
_soft_ramp = bt._soft_ramp
_hash2 = bt._hash2

# ---------------------------------------------------------------------------
# Pocket constants
# ---------------------------------------------------------------------------

SEED = 1916
X_MIN = -128.0
X_MAX = 128.0
Z_MIN = -160.0
Z_MAX = 160.0
SIZE_X = 256.0
SIZE_Z = 320.0
CELL = 0.5
NX = int(round(SIZE_X / CELL)) + 1  # 513
NZ = int(round(SIZE_Z / CELL)) + 1  # 641
MIN_H = -4.0
MAX_H = 16.0

SPLAT_W = 512
SPLAT_H = 640

MESH_CELL = 1.28
MESH_NX = int(round(SIZE_X / MESH_CELL)) + 1  # 201
MESH_NZ = int(round(SIZE_Z / MESH_CELL)) + 1  # 251
CHUNK_SIZE = 64.0
CHUNK_X = 4
CHUNK_Z = 5

SHADOW_CELL = 4.0
SHADOW_NX = int(round(SIZE_X / SHADOW_CELL)) + 1  # 65
SHADOW_NZ = int(round(SIZE_Z / SHADOW_CELL)) + 1  # 81

APRON_STEP = 16.0
APRON_X = 320.0
APRON_Z = 352.0

TRAVERSE_PERIOD = 46.0 / 7.0  # 6.5714 m: bays at x=28 and x=-18 (sector nodes)
STRIP_STEP = 0.6
JUNCTION_RADIUS = 2.65
JUNCTION_SKIP_RADIUS = 2.35
JUNCTION_GRID = 0.25

# Front/support cross-section: depth 2.30 m, floor 1.28 m wide, fire step 0.33 m.
# Uses build_terrain's validated profile constants (BAY_* / PARAPET_* / PARADOS_*).
# Communication trench: 2.15 m deep, 1.12 m floor.
COMM_DEPTH = 2.15
COMM_HALF = 0.56
COMM_SLOPE = 0.52
COMM_TOP = COMM_HALF + COMM_SLOPE
COMM_BERM_W = 0.65
COMM_BERM_H = 0.22
# Sap / listening post: 1.75 m deep, 1.10 m floor.
SAP_DEPTH = 1.75
SAP_HALF = 0.55
SAP_SLOPE = 0.42
SAP_TOP = SAP_HALF + SAP_SLOPE
SAP_BERM_W = 0.42
SAP_BERM_H = 0.14
# Strongpoint bastion trench: 2.30 m deep, 1.40 m floor, 0.45 m berms.
STRONG_DEPTH = 2.30
STRONG_HALF = 0.70
STRONG_SLOPE = 0.56
STRONG_TOP = STRONG_HALF + STRONG_SLOPE
STRONG_BERM_W = 1.10
STRONG_BERM_H = 0.45

CORE_EXTENTS = {
    "front": (-1.30, 1.72),
    "support": (-1.30, 1.72),
    "comm": (-COMM_TOP, COMM_TOP),
    "sap": (-SAP_TOP, SAP_TOP),
}
STRIP_OUTER_MARGIN = 2.00
STRIP_OUTER_STEPS = 3
STRIP_CORE_STEP_TARGET = 0.25

SIDE_BRITISH = "british_commonwealth"
SIDE_GERMAN = "german_empire"
FACING_BRITISH = (0.0, -1.0)
FACING_GERMAN = (0.0, 1.0)

ROAD_HALF = 1.70
ROAD_BANK = 2.20
ROAD_DEPTH = 1.80
ROAD_POINTS = [
    (6.0, 70.0), (4.5, 52.0), (2.0, 34.0), (0.5, 16.0), (0.0, 0.0),
    (-0.5, -16.0), (1.5, -32.0), (3.5, -48.0), (4.5, -62.0), (6.0, -70.0),
]

CELLARS = [
    {"id": "farm_cellar", "x": 90.0, "z": 1.5, "hx": 2.6, "hz": 1.9, "yaw_deg": 12.0, "depth": 1.85, "ramp_len": 3.6, "ramp_half": 0.80},
    {"id": "mill_cellar", "x": -104.0, "z": -151.0, "hx": 3.0, "hz": 2.1, "yaw_deg": -8.0, "depth": 1.85, "ramp_len": 3.8, "ramp_half": 0.85},
]
BASIN_CENTER = (-70.0, -10.0)
BASIN_LEVEL_DROP = 1.25


def rot_x(a: float) -> Tuple[float, float, float]:
    c, s = math.cos(a), math.sin(a)
    return c, s, s


# ---------------------------------------------------------------------------
# Geometry helpers
# ---------------------------------------------------------------------------

def mirror_xz(x: float, z: float) -> Tuple[float, float]:
    return -x, -z


def rot2(x: float, z: float, yaw: float) -> Tuple[float, float]:
    """Right-handed rotation about +Y (Godot R_y convention)."""
    c, s = math.cos(yaw), math.sin(yaw)
    return x * c + z * s, -x * s + z * c


def rot2_inv(x: float, z: float, yaw: float) -> Tuple[float, float]:
    c, s = math.cos(yaw), math.sin(yaw)
    return x * c - z * s, x * s + z * c


def polyline_lengths(points: Sequence[Tuple[float, float]]) -> List[float]:
    out = [0.0]
    for i in range(len(points) - 1):
        out.append(out[-1] + math.hypot(points[i + 1][0] - points[i][0], points[i + 1][1] - points[i][1]))
    return out


def mirror_points(points: Sequence[Tuple[float, float]]) -> List[Tuple[float, float]]:
    return [(-x, -z) for (x, z) in points]


# ---------------------------------------------------------------------------
# Network model
# ---------------------------------------------------------------------------

@dataclass
class Segment:
    ax: float
    az: float
    bx: float
    bz: float
    kind: str
    family: str
    side: str
    polyline_id: str
    scale0: float = 1.0
    scale1: float = 1.0
    symmetric: bool = False
    cap_start: bool = False
    cap_end: bool = False
    tx: float = 0.0
    tz: float = 0.0
    nx: float = 0.0
    nz: float = 0.0
    length: float = 0.0

    def __post_init__(self) -> None:
        dx = self.bx - self.ax
        dz = self.bz - self.az
        self.length = math.hypot(dx, dz)
        if self.length < 1e-9:
            self.tx, self.tz = 1.0, 0.0
        else:
            self.tx, self.tz = dx / self.length, dz / self.length


@dataclass
class Polyline:
    id: str
    side: str
    family: str
    points: List[Tuple[float, float]]
    kinds: List[str]
    scales: List[Tuple[float, float]]
    facing: Tuple[float, float]
    segments: List[Segment] = field(default_factory=list)
    # per-vertex lateral normal (oriented continuously along the polyline)
    vertex_normals: List[Tuple[float, float]] = field(default_factory=list)


def build_british_network() -> List[Polyline]:
    """Author the British trench network (German is the 180-degree rotation)."""
    polylines: List[Polyline] = []
    facing = FACING_BRITISH

    # ---- Front line: crenellated fire bays / traverses + strongpoint bastion ----
    P = TRAVERSE_PERIOD
    bay_len = 3.60
    rear_len = 0.95
    diag_dx = (P - bay_len - rear_len) / 2.0
    z_bay = 90.0 - 0.90
    z_trav = 90.0 + 0.90
    x_start = 26.0 - 16.0 * P  # bay centres 27.8 + (n-16)*P (+ PID offset) -> ~28 and ~-18.2
    ramp_len = 6.0
    pts: List[Tuple[float, float]] = [(round(x_start - ramp_len, 4), round(z_bay, 4))]
    kinds: List[str] = []
    scales: List[Tuple[float, float]] = []

    def seg_to(x: float, z: float, kind: str, scale: Tuple[float, float] = (1.0, 1.0)) -> None:
        nx_, nz_ = round(x, 4), round(z, 4)
        if abs(pts[-1][0] - nx_) < 1e-6 and abs(pts[-1][1] - nz_) < 1e-6:
            return
        kinds.append(kind)
        scales.append(scale)
        pts.append((nx_, nz_))

    # straight 6 m entry ramp down to full trench depth from open ground
    seg_to(x_start, z_bay, "bay", (0.0, 1.0))
    strong_n0, strong_n1 = 20, 21  # bay centres ~54 and ~60.6 around strongpoint node (60, 96)
    x_strong_a = x_start + strong_n0 * P
    x_strong_b = x_start + (strong_n1 + 1) * P
    z_strong = 96.8
    for n in range(25):
        x0 = x_start + n * P
        if n == strong_n0:
            seg_to(x_strong_a, z_strong, "strong", (0.97, 0.97))
            seg_to(x_strong_b, z_strong, "strong")
            seg_to(x_strong_b, z_bay, "strong", (0.97, 1.0))
            continue
        if n == strong_n1:
            continue
        seg_to(x0 + bay_len, z_bay, "bay", (1.0, 1.0))
        seg_to(x0 + bay_len + diag_dx, z_trav, "traverse", (0.97, 0.97))
        seg_to(x0 + bay_len + diag_dx + rear_len, z_trav, "traverse", (0.97, 0.97))
        seg_to(x0 + P, z_bay, "traverse", (0.97, 1.0))
    # Final full bay + straight 6 m exit ramp back up to grade (no abrupt cut cap).
    x_end_bay = x_start + 25.0 * P
    seg_to(x_end_bay + bay_len, z_bay, "bay", (1.0, 1.0))
    seg_to(x_end_bay + bay_len + ramp_len, z_bay, "bay", (1.0, 0.0))
    front = Polyline(
        id="british_front_line", side=SIDE_BRITISH, family="front", points=pts,
        kinds=kinds, scales=scales, facing=facing,
    )
    polylines.append(front)

    # ---- Support line: gentle zigzag at z=112, x -80..80 ----
    sP = 16.0
    s_bay = 10.0
    s_rear = 1.2
    s_dx = (sP - s_bay - s_rear) / 2.0
    sz_bay = 112.0 - 0.70
    sz_trav = 112.0 + 0.70
    spts: List[Tuple[float, float]] = [(-86.0, round(sz_bay, 4))]
    skinds: List[str] = []
    sscales: List[Tuple[float, float]] = []

    def sseg(x: float, z: float, sc0: float, sc1: float) -> None:
        nx_, nz_ = round(x, 4), round(z, 4)
        if abs(spts[-1][0] - nx_) < 1e-6 and abs(spts[-1][1] - nz_) < 1e-6:
            return
        skinds.append("support")
        sscales.append((sc0, sc1))
        spts.append((nx_, nz_))

    # 6 m straight entry ramp
    sseg(-80.0, sz_bay, 0.0, 0.90)
    for n in range(10):
        x0 = -80.0 + n * sP
        sseg(x0 + s_bay, sz_bay, 0.90, 0.90)
        sseg(x0 + s_bay + s_dx, sz_trav, 0.90, 0.90)
        sseg(x0 + s_bay + s_dx + s_rear, sz_trav, 0.90, 0.90)
        sseg(x0 + sP, sz_bay, 0.90, 0.90)
    # final full bay + straight 6 m exit ramp back to grade
    sseg(84.0, sz_bay, 0.90, 0.90)
    sseg(90.0, sz_bay, 0.90, 0.0)
    support = Polyline(
        id="british_support_line", side=SIDE_BRITISH, family="support", points=spts,
        kinds=skinds, scales=sscales, facing=facing,
    )
    polylines.append(support)

    # ---- Communication trenches: rear heads with 8 m entry ramps ----
    def comm_poly(pid: str, ramp_start: Tuple[float, float], ramp_end: Tuple[float, float], tail: Sequence[Tuple[float, float]]) -> Polyline:
        cpts = [ramp_start, ramp_end] + list(tail)
        ckinds: List[str] = ["comm" if i == 0 else "comm" for i in range(len(cpts) - 1)]
        cscales: List[Tuple[float, float]] = [(0.0, 1.0)] + [(1.0, 1.0)] * (len(cpts) - 2)
        return Polyline(id=pid, side=SIDE_BRITISH, family="comm", points=cpts, kinds=ckinds, scales=cscales, facing=facing)

    # central communication: rear ramp (0,146)->(0,138), collinear run to 134,
    # then zigzag to support (0,111.2)
    polylines.append(comm_poly(
        "british_comm_center_rear", (0.0, 146.0), (0.0, 138.0),
        [(0.0, 134.0), (0.55, 128.0), (0.45, 121.0), (-0.35, 115.0), (0.0, 111.2)],
    ))
    # central connector: support (0,111.2) to front bay near x=1.7 (z=89.1)
    polylines.append(Polyline(
        id="british_comm_center_front", side=SIDE_BRITISH, family="comm",
        points=[(0.0, 111.2), (0.45, 104.0), (-0.35, 97.0), (0.3, 92.5), (1.7, 89.1)],
        kinds=["comm"] * 4, scales=[(1.0, 1.0)] * 4, facing=facing,
    ))
    # east / west comm heads at x=+/-70 (support lane positions [70,112], [-70,112])
    polylines.append(comm_poly(
        "british_comm_east", (70.0, 142.0), (70.0, 134.0),
        [(70.0, 130.0), (70.55, 124.0), (69.6, 117.0), (70.3, 113.0), (70.0, 111.2)],
    ))
    polylines.append(comm_poly(
        "british_comm_west", (-70.0, 142.0), (-70.0, 134.0),
        [(-70.0, 130.0), (-70.55, 124.0), (-69.6, 117.0), (-70.3, 113.0), (-70.0, 111.2)],
    ))

    # ---- Saps: from front line to listening post (-50,72) and sap head (15,55) ----
    def nearest_front_point(x: float) -> Tuple[float, float]:
        # Find a point on the front centreline near x by scanning segments.
        best = (x, z_bay)
        best_d = 1e9
        for i in range(len(front.points) - 1):
            ax, az = front.points[i]
            bx, bz = front.points[i + 1]
            if front.kinds[i] == "strong":
                continue
            if not (min(ax, bx) - 1e-6 <= x <= max(ax, bx) + 1e-6) or abs(ax - bx) < 1e-6:
                continue
            t = (x - ax) / (bx - ax)
            z = az + (bz - az) * t
            d = abs(t - 0.5) * 0.0
            if d < best_d:
                best_d = d
                best = (round(x, 4), round(z, 4))
        return best

    lp_start = nearest_front_point(-50.0)
    polylines.append(Polyline(
        id="british_sap_listening", side=SIDE_BRITISH, family="sap",
        points=[lp_start, (-49.9, 80.0), (-49.9, 74.0), (-49.9, 70.5)],
        kinds=["sap"] * 3, scales=[(1.0, 1.0), (1.0, 1.0), (1.0, 0.0)], facing=facing,
    ))
    sap_start = nearest_front_point(15.0)
    polylines.append(Polyline(
        id="british_sap_head", side=SIDE_BRITISH, family="sap",
        points=[sap_start, (15.0, 82.0), (15.0, 70.0), (15.0, 55.0)],
        kinds=["sap"] * 3, scales=[(1.0, 1.0), (1.0, 1.0), (1.0, 0.0)], facing=facing,
    ))

    # ---- Dugout spur from front bay near x=44 to dugout entry (44, 82.5) ----
    spur_start = nearest_front_point(44.0)
    spur = Polyline(
        id="british_front_dugout_spur", side=SIDE_BRITISH, family="comm",
        points=[spur_start, (43.6, 86.0), (44.0, 82.5)],
        kinds=["comm", "comm"], scales=[(1.0, 1.0), (1.0, 1.0)], facing=facing,
    )
    polylines.append(spur)

    for pl in polylines:
        finalize_polyline(pl)
    return polylines


def finalize_polyline(pl: Polyline) -> None:
    """Build segments, oriented lateral normals and vertex normals."""
    facing = pl.facing
    n_pts = len(pl.points)
    segs: List[Segment] = []
    seg_normals: List[Tuple[float, float]] = []
    prev_n: Optional[Tuple[float, float]] = None
    for i in range(n_pts - 1):
        ax, az = pl.points[i]
        bx, bz = pl.points[i + 1]
        kind = pl.kinds[i]
        sc0, sc1 = pl.scales[i]
        sym = kind in ("comm", "sap", "strong")
        dx, dz = bx - ax, bz - az
        L = math.hypot(dx, dz) or 1.0
        tx, tz = dx / L, dz / L
        # consistent right-hand lateral normal along the whole polyline
        nx, nz = tz, -tx
        if not sym and nx * facing[0] + nz * facing[1] < 0.0:
            nx, nz = -nx, -nz
        prev_n = (nx, nz)
        seg_normals.append((nx, nz))
        segs.append(Segment(
            ax=ax, az=az, bx=bx, bz=bz, kind=kind, family=pl.family, side=pl.side,
            polyline_id=pl.id, scale0=sc0, scale1=sc1, symmetric=sym,
            cap_start=(i == 0), cap_end=(i == n_pts - 2),
            tx=tx, tz=tz, nx=nx, nz=nz,
        ))
    pl.segments = segs
    # vertex normals: averaged lateral normals, mitered
    vn: List[Tuple[float, float]] = []
    for i in range(n_pts):
        if i == 0:
            vn.append(seg_normals[0])
        elif i == n_pts - 1:
            vn.append(seg_normals[-1])
        else:
            n0 = seg_normals[i - 1]
            n1 = seg_normals[i]
            bx_ = n0[0] + n1[0]
            bz_ = n0[1] + n1[1]
            bl = math.hypot(bx_, bz_) or 1.0
            vn.append((bx_ / bl, bz_ / bl))
    pl.vertex_normals = vn


def mirror_polyline(pl: Polyline) -> Polyline:
    """180-degree rotation about the pocket origin."""
    facing = (-pl.facing[0], -pl.facing[1])
    pts = mirror_points(pl.points)
    mpl = Polyline(
        id=pl.id.replace("british_", "german_"),
        side=SIDE_GERMAN,
        family=pl.family,
        points=pts,
        kinds=list(pl.kinds),
        scales=list(pl.scales),
        facing=facing,
    )
    finalize_polyline(mpl)
    return mpl


# ---------------------------------------------------------------------------
# Crater model
# ---------------------------------------------------------------------------

@dataclass
class Crater:
    cx: float
    cz: float
    radius: float
    depth: float
    rim: float
    fill: float
    scorch: float
    chalk: float
    phase: Tuple[float, float, float]
    hero: bool = False
    water_level: float = -999.0
    tag: str = ""
    basin: bool = False


def crater_delta(x: float, z: float, c: Crater) -> float:
    dx = x - c.cx
    dz = z - c.cz
    rr = math.hypot(dx, dz)
    if rr > c.radius * 2.75:
        return 0.0
    theta = math.atan2(dz, dx)
    shape = bt._crater_shape(theta, c)  # type: ignore[arg-type]
    re = rr / (c.radius * shape)
    out = 0.0
    if re < 1.0:
        out -= c.depth * (1.0 - re * re) ** 1.25
    if 0.80 < re < 1.34:
        rim_t = (re - 0.80) / 0.54
        out += c.rim * bt._crater_rim_angle(theta, c) * math.sin(math.pi * rim_t)  # type: ignore[arg-type]
    if 1.30 < re < 2.65:
        ap = 1.0 - (re - 1.30) / 1.35
        out += 0.30 * c.rim * ap * ap
        out += 0.08 * c.rim * ap * math.sin(theta * 7.0 + c.phase[1] + rr * 1.7 + 0.5 * math.sin(theta * 3.0 + c.phase[0]))
        gully = max(0.0, math.sin(theta * 9.0 + c.phase[2] + rr * 0.85))
        out -= 0.10 * c.rim * ap * gully * gully * gully
    return out


# ---------------------------------------------------------------------------
# World spec (network + craters + water bodies + cellars + road)
# ---------------------------------------------------------------------------

@dataclass
class Sump:
    x: float
    z: float
    radius: float = 0.45
    depth: float = 0.14
    side: str = ""


@dataclass
class WaterBody:
    kind: str  # basin | crater | sump
    cx: float
    cz: float
    level: float
    rx: float
    rz: float
    grid: float


class WorldSpec:
    def __init__(self) -> None:
        brit = build_british_network()
        germ = [mirror_polyline(pl) for pl in brit]
        self.polylines: List[Polyline] = brit + germ
        self.segments: List[Segment] = []
        for pl in self.polylines:
            self.segments.extend(pl.segments)
            # circular widened joint pads at every interior polyline vertex so
            # the 0.3 m capsule can round corners and 60/90-degree bends cleanly
            pad_depth = {"front": 2.30, "support": 2.30, "comm": 2.15, "sap": 1.75}.get(pl.family, 2.30)
            for vi in range(1, len(pl.points) - 1):
                sa = pl.segments[vi - 1]
                sb = pl.segments[vi]
                # no corner pads adjacent to sloped ramp segments: a circular
                # disc there would cut into the ramp surface
                ra = min(sa.scale0, sa.scale1) < 0.85 or abs(sa.scale0 - sa.scale1) > 0.15
                rb = min(sb.scale0, sb.scale1) < 0.85 or abs(sb.scale0 - sb.scale1) > 0.15
                if ra or rb:
                    continue
                s_prev = sa.scale1
                s_next = sb.scale0
                if s_prev < 0.9 or s_next < 0.9:
                    continue
                px, pz = pl.points[vi]
                sc = min(1.0, min(s_prev, s_next))
                pad = Segment(
                    ax=px, az=pz, bx=px, bz=pz, kind="pad", family="pad", side=pl.side,
                    polyline_id=pl.id + f"#pad{vi}", scale0=sc * pad_depth / 2.30, scale1=sc * pad_depth / 2.30,
                    symmetric=True, cap_start=True, cap_end=True, tx=1.0, tz=0.0, nx=0.0, nz=1.0,
                )
                self.segments.append(pad)
        self.polyline_family: Dict[str, str] = {pl.id: pl.family for pl in self.polylines}
        # segment spatial buckets (8 m)
        self.seg_bucket: Dict[Tuple[int, int], List[Segment]] = {}
        for seg in self.segments:
            reach = 3.3
            x0 = min(seg.ax, seg.bx) - reach
            x1 = max(seg.ax, seg.bx) + reach
            z0 = min(seg.az, seg.bz) - reach
            z1 = max(seg.az, seg.bz) + reach
            for bx in range(int(math.floor((x0 - X_MIN) / 8.0)), int(math.floor((x1 - X_MIN) / 8.0)) + 1):
                for bz in range(int(math.floor((z0 - Z_MIN) / 8.0)), int(math.floor((z1 - Z_MIN) / 8.0)) + 1):
                    self.seg_bucket.setdefault((bx, bz), []).append(seg)
        # road
        self.road_pts = list(ROAD_POINTS)
        self.road_len = polyline_lengths(self.road_pts)
        self.road_total = self.road_len[-1]
        # craters (built after helpers exist)
        self.craters: List[Crater] = []
        self.crater_bucket: Dict[Tuple[int, int], List[Crater]] = {}
        self.basin_level = 0.0
        self._build_craters()
        # sumps along comm trenches (mirrored automatically)
        self.sumps: List[Sump] = []
        for pl in self.polylines:
            if pl.family == "comm" and len(pl.points) >= 4:
                lens = polyline_lengths(pl.points)
                total = lens[-1]
                for frac in (0.42, 0.74) if "rear" in pl.id or pl.id.endswith("_east") or pl.id.endswith("_west") else (0.5,):
                    if total < 12.0:
                        continue
                    target = total * frac
                    p = point_on_polyline(pl.points, lens, target)
                    self.sumps.append(Sump(x=p[0], z=p[1], side=pl.side))
        # water bodies
        self.water_bodies: List[WaterBody] = []
        self.water_bodies.append(WaterBody("basin", BASIN_CENTER[0], BASIN_CENTER[1], self.basin_level, 25.0, 20.0, 0.40))
        flooded = [c for c in self.craters if c.fill > 0.0 and not c.basin]
        flooded.sort(key=lambda c: -c.radius)
        for c in flooded[:20]:
            self.water_bodies.append(WaterBody("crater", c.cx, c.cz, c.water_level, c.radius * 1.55, c.radius * 1.55, 0.35))
        self.sump_levels: List[float] = []
        for s in self.sumps:
            # filled later once height_at is available; placeholder set in finalize()
            self.water_bodies.append(WaterBody("sump", s.x, s.z, 0.0, s.radius, s.radius, 0.15))
        # water lookup buckets for splat proximity
        self.water_bucket: Dict[Tuple[int, int], List[WaterBody]] = {}
        self.crater_buckets_ready = True

    def _build_craters(self) -> None:
        craters: List[Crater] = []
        # basin cluster (shared water level)
        base_at_basin = base_spur(BASIN_CENTER[0], BASIN_CENTER[1]) + micro_sym(BASIN_CENTER[0], BASIN_CENTER[1])
        basin_level = base_at_basin - BASIN_LEVEL_DROP
        self.basin_level = round(basin_level, 5)
        basin_specs = [
            (-70.0, -10.0, 12.0, 2.25, 0.42, 0.62, 0.15, 0.70),
            (-61.0, -5.0, 6.4, 1.38, 0.28, 0.60, 0.20, 0.55),
            (-77.5, -16.0, 5.6, 1.20, 0.24, 0.62, 0.22, 0.50),
            (-68.0, -17.0, 4.2, 0.90, 0.20, 0.58, 0.25, 0.55),
            (-60.5, -14.5, 3.6, 0.78, 0.18, 0.55, 0.20, 0.50),
        ]
        for i, (cx, cz, r, d, rim, fill, scorch, chalk) in enumerate(basin_specs):
            ph = (_hash2(i, 11, SEED + 3) * 6.283, _hash2(i, 12, SEED + 3) * 6.283, _hash2(i, 13, SEED + 3) * 6.283)
            craters.append(Crater(cx, cz, r, d, rim, fill, scorch, chalk, ph, hero=True, water_level=basin_level, tag="basin", basin=True))

        def allowed(x: float, z: float, r: float, ignore: Sequence[Crater] = ()) -> bool:
            if not (X_MIN + r + 2.0 < x < X_MAX - r - 2.0 and Z_MIN + r + 2.0 < z < Z_MAX - r - 2.0):
                return False
            if corridor_sample(self, x, z).dist < r * 2.75 + 3.8:
                return False
            if road_distance(x, z) < r * 1.5 + 1.4:
                return False
            if 55.0 <= abs(z) <= 66.5 and 28.0 <= abs(x) <= 97.0:
                return False
            if math.hypot(x - BASIN_CENTER[0], z - BASIN_CENTER[1]) < r * 2.0 + 19.0:
                return False
            if math.hypot(x - 80.0, z + 45.0) < r * 2.0 + 5.0:
                return False
            if math.hypot(x - 118.0, z - 20.0) < r * 2.0 + 8.0:
                return False
            if math.hypot(x - 90.0, z - 1.5) < r * 2.0 + 11.0:
                return False
            for cel in CELLARS:
                if math.hypot(x - cel["x"], z - cel["z"]) < r * 2.75 + 8.5:
                    return False
            for sx in (-90.0, 90.0):
                for sz in (-150.0, 150.0):
                    if math.hypot(x - sx, z - sz) < r * 2.75 + 10.0:
                        return False
            for other in craters:
                if other in ignore:
                    continue
                if math.hypot(x - other.cx, z - other.cz) < 0.62 * (r + other.radius) + 0.4:
                    return False
            return True

        def add_crater(cx: float, cz: float, r: float, d: float, rim: float, fill: float, scorch: float, chalk: float, tag: str,
                       phase_key: Optional[int] = None) -> None:
            idx = len(craters) if phase_key is None else int(phase_key)
            ph = (_hash2(idx, 21, SEED + 5) * 6.283, _hash2(idx, 22, SEED + 5) * 6.283, _hash2(idx, 23, SEED + 5) * 6.283)
            wl = -999.0
            if fill > 0.0:
                ground_here = base_spur(cx, cz) + micro_sym(cx, cz)
                wl = ground_here - d * (1.0 - fill)
            craters.append(Crater(cx, cz, r, d, rim, fill, scorch, chalk, ph, hero=False, water_level=wl, tag=tag))

        # wire gap shell-cut craters: one authored blast mirrored as an identical
        # 180-degree pair so the cleared wire gap is exactly side-symmetric
        for (gx, gz) in ((58.0, 60.0), (-58.0, -60.0)):
            sx = 1.0 if gx > 0 else -1.0
            add_crater(gx, gz, 2.5, 0.92, 0.24, 0.32, 0.55, 0.45, "wire_gap", phase_key=9101)
            add_crater(gx + 3.4 * sx, gz - 1.1 * sx, 1.5, 0.55, 0.16, 0.0, 0.5, 0.35, "wire_gap", phase_key=9102)

        # crater lanes from the sector data
        lanes = [
            ("north", (40.0, 50.0), (-30.0, -50.0), 16),
            ("south", (-50.0, 50.0), (20.0, -50.0), 14),
        ]
        crossing = self._crossing_lane()
        for lane_id, a, b, count in lanes:
            dx_l, dz_l = b[0] - a[0], b[1] - a[1]
            L = math.hypot(dx_l, dz_l)
            tx, tz = dx_l / L, dz_l / L
            nx, nz = -tz, tx
            for k in range(count):
                t = (k + 0.5) / count
                base_x = a[0] + dx_l * t
                base_z = a[1] + dz_l * t
                for attempt in range(6):
                    h1 = _hash2(k, attempt * 3 + 1, SEED + 71 + (0 if lane_id == "north" else 97))
                    h2 = _hash2(k, attempt * 3 + 2, SEED + 73 + (0 if lane_id == "north" else 97))
                    h3 = _hash2(k, attempt * 3 + 3, SEED + 77 + (0 if lane_id == "north" else 97))
                    side = -1.0 if (k % 2 == 0) else 1.0
                    off = side * (3.4 + h1 * 5.2)
                    along = (h2 - 0.5) * 2.0
                    cx = base_x + nx * off + tx * along
                    cz = base_z + nz * off + tz * along
                    r = 1.65 + h3 * 1.85
                    d = 0.55 + r * 0.30
                    if corridor_sample(self, cx, cz).dist < r * 2.75 + 3.8:
                        continue
                    if polyline_point_distance(crossing, cx, cz) < r * 1.55 + 1.0:
                        continue
                    if road_distance(cx, cz) < r * 1.5 + 1.5:
                        continue
                    if 55.0 <= abs(cz) <= 66.5 and 28.0 <= abs(cx) <= 97.0:
                        continue
                    if math.hypot(cx - BASIN_CENTER[0], cz - BASIN_CENTER[1]) < r * 2.0 + 19.0:
                        continue
                    if math.hypot(cx - 80.0, cz + 45.0) < r * 2.0 + 5.0 or math.hypot(cx - 118.0, cz - 20.0) < r * 2.0 + 8.0:
                        continue
                    if any(math.hypot(cx - sx, cz - sz) < r * 2.75 + 10.0 for sx in (-90.0, 90.0) for sz in (-150.0, 150.0)):
                        continue
                    if any(math.hypot(cx - o.cx, cz - o.cz) < 0.62 * (r + o.radius) + 0.4 for o in craters):
                        continue
                    fill = 0.44 if h2 > 0.66 else 0.0
                    scorch = 0.45 + 0.35 * h1
                    add_crater(cx, cz, r, d, 0.16 + d * 0.25, fill, scorch, 0.35 + 0.35 * h3, "lane_" + lane_id)
                    break

        # deterministic scattered small/big shell holes (denser in NML)
        state = SEED * 7919 + 17

        def nxt() -> float:
            nonlocal state
            state = (state * 1103515245 + 12345) & 0x7FFFFFFF
            return (state >> 8) % 10000 / 10000.0

        target = 112
        tries = 0
        made = 0
        while made < target and tries < 6000:
            tries += 1
            u = nxt()
            v = nxt()
            w = nxt()
            if v < 0.80:
                z = -64.0 + u * 128.0
                x = -116.0 + w * 124.0
            elif v < 0.92:
                z = 63.0 + u * 17.0
                x = -112.0 + w * 224.0
            elif v < 0.97:
                z = -80.0 + u * 17.0
                x = -112.0 + w * 224.0
            else:
                z = (150.0 + u * 10.0) if w > 0.5 else -(150.0 + u * 10.0)
                x = -120.0 + nxt() * 240.0
            r = 0.85 + nxt() * 1.95
            if not allowed(x, z, r):
                continue
            depth = 0.28 + r * 0.42
            rim = 0.08 + depth * 0.27
            fill = 0.45 if (depth > 0.55 and nxt() > 0.68) else 0.0
            scorch = 0.25 + 0.45 * nxt()
            chalk = 0.22 + 0.45 * nxt()
            add_crater(x, z, r, depth, rim, fill, scorch, chalk, "scatter" if v < 0.80 else "rear")
            made += 1

        # authored mid/large craters across No Man's Land and the landmark aprons
        authored = [
            (77.0, 14.0, 3.2, 1.05, 0.30, 0.0, 0.4, 0.6, "farm_apron"),
            (101.0, -13.0, 2.8, 0.90, 0.26, 0.42, 0.3, 0.55, "farm_apron"),
            (108.0, 8.0, 2.2, 0.72, 0.22, 0.0, 0.3, 0.5, "farm_apron"),
            (-88.0, 4.0, 2.6, 0.90, 0.25, 0.45, 0.3, 0.5, "basin_shoulder"),
            (-84.0, -26.0, 2.4, 0.82, 0.23, 0.40, 0.3, 0.5, "basin_shoulder"),
            (-12.0, 40.0, 2.8, 0.95, 0.26, 0.0, 0.4, 0.5, "central_nml"),
            (18.0, 22.0, 2.4, 0.82, 0.24, 0.0, 0.45, 0.5, "central_nml"),
            (-30.0, -8.0, 3.0, 1.00, 0.28, 0.0, 0.4, 0.55, "central_nml"),
            (48.0, 68.0, 3.4, 1.25, 0.34, 0.46, 0.35, 0.6, "crossing_approach"),
            (68.0, 54.0, 3.0, 1.12, 0.32, 0.0, 0.35, 0.6, "crossing_approach"),
            (42.0, 58.0, 2.6, 0.95, 0.28, 0.0, 0.35, 0.55, "crossing_approach"),
            (35.0, 42.0, 3.8, 1.35, 0.38, 0.44, 0.35, 0.6, "crossing_approach"),
            (22.0, 50.0, 3.2, 1.15, 0.32, 0.0, 0.35, 0.55, "central_nml"),
            (62.0, 35.0, 3.6, 1.30, 0.36, 0.0, 0.35, 0.6, "central_nml"),
            (74.0, 22.0, 2.8, 1.02, 0.28, 0.42, 0.3, 0.55, "central_nml"),
            (10.0, 20.0, 4.0, 1.40, 0.40, 0.45, 0.35, 0.65, "central_nml"),
            (-20.0, 25.0, 3.4, 1.20, 0.34, 0.0, 0.35, 0.55, "central_nml"),
            (-45.0, 15.0, 3.8, 1.30, 0.36, 0.0, 0.35, 0.55, "central_nml"),
            (-60.0, 35.0, 3.0, 1.05, 0.30, 0.40, 0.3, 0.5, "central_nml"),
            (28.0, 0.0, 4.2, 1.45, 0.40, 0.0, 0.4, 0.6, "central_nml"),
            (-10.0, -20.0, 3.6, 1.25, 0.36, 0.45, 0.35, 0.55, "central_nml"),
            (42.0, -15.0, 3.2, 1.12, 0.32, 0.0, 0.35, 0.55, "central_nml"),
            (68.0, -20.0, 3.8, 1.32, 0.36, 0.0, 0.35, 0.55, "central_nml"),
            (-25.0, 45.0, 3.0, 1.05, 0.30, 0.0, 0.4, 0.55, "central_nml"),
            (40.0, -42.0, 3.4, 1.20, 0.34, 0.42, 0.35, 0.55, "central_nml"),
        ]
        for (cx, cz, r, d, rim, fill, scorch, chalk, tag) in authored:
            if any(math.hypot(cx - o.cx, cz - o.cz) < 0.62 * (r + o.radius) + 0.4 for o in craters):
                continue
            if corridor_sample(self, cx, cz).dist < r * 2.75 + 3.8:
                continue
            if polyline_point_distance(crossing, cx, cz) < r * 1.6 + 1.0:
                continue
            if road_distance(cx, cz) < r * 1.6 + 1.5:
                continue
            if math.hypot(cx - BASIN_CENTER[0], cz - BASIN_CENTER[1]) < r * 2.0 + 20.0:
                continue
            if math.hypot(cx - 80.0, cz + 45.0) < r * 2.0 + 5.0 or math.hypot(cx - 118.0, cz - 20.0) < r * 2.0 + 8.0:
                continue
            if math.hypot(cx - 90.0, cz - 1.5) < r * 2.0 + 11.0:
                continue
            if any(math.hypot(cx - sx, cz - sz) < r * 2.75 + 10.0 for sx in (-90.0, 90.0) for sz in (-150.0, 150.0)):
                continue
            add_crater(cx, cz, r, d, rim, fill, scorch, chalk, tag)

        self.craters = craters
        self.crater_bucket = {}
        for c in craters:
            reach = c.radius * 2.75
            for bx in range(int(math.floor((c.cx - reach - X_MIN) / 16.0)), int(math.floor((c.cx + reach - X_MIN) / 16.0)) + 1):
                for bz in range(int(math.floor((c.cz - reach - Z_MIN) / 16.0)), int(math.floor((c.cz + reach - Z_MIN) / 16.0)) + 1):
                    self.crater_bucket.setdefault((bx, bz), []).append(c)

    def _crossing_lane(self) -> List[Tuple[float, float]]:
        """Designated wire-gap crossing route (British north gap to German gap)."""
        return [(58.0, 68.0), (58.0, 59.0), (56.0, 52.0), (40.0, 50.0), (-30.0, -50.0), (-54.0, -56.0), (-58.0, -59.0), (-58.0, -68.0)]


def polyline_point_distance(pts: Sequence[Tuple[float, float]], x: float, z: float) -> float:
    best = 1e9
    for i in range(len(pts) - 1):
        ax, az = pts[i]
        bx, bz = pts[i + 1]
        dx, dz = bx - ax, bz - az
        l2 = dx * dx + dz * dz
        t = 0.0 if l2 <= 0.0 else clamp(((x - ax) * dx + (z - az) * dz) / l2, 0.0, 1.0)
        d = math.hypot(x - (ax + dx * t), z - (az + dz * t))
        if d < best:
            best = d
    return best


def polyline_sample(pts: Sequence[Tuple[float, float]], s: float) -> Tuple[float, float, float, float]:
    """Return (x, z, tx, tz) at arclength s along a polyline."""
    lens = polyline_lengths(pts)
    s = clamp(s, 0.0, lens[-1])
    for i in range(len(pts) - 1):
        if s <= lens[i + 1] + 1e-9:
            ax, az = pts[i]
            bx, bz = pts[i + 1]
            L = max(lens[i + 1] - lens[i], 1e-9)
            t = clamp((s - lens[i]) / L, 0.0, 1.0)
            return ax + (bx - ax) * t, az + (bz - az) * t, (bx - ax) / L, (bz - az) / L
    ax, az = pts[-2]
    bx, bz = pts[-1]
    L = max(math.hypot(bx - ax, bz - az), 1e-9)
    return bx, bz, (bx - ax) / L, (bz - az) / L


def point_on_polyline(pts: Sequence[Tuple[float, float]], lens: Optional[Sequence[float]], s: float) -> Tuple[float, float]:
    if lens is None:
        x, z, _, _ = polyline_sample(pts, s)
        return x, z
    s = clamp(s, 0.0, lens[-1])
    for i in range(len(pts) - 1):
        if s <= lens[i + 1] + 1e-9:
            ax, az = pts[i]
            bx, bz = pts[i + 1]
            L = max(lens[i + 1] - lens[i], 1e-9)
            t = clamp((s - lens[i]) / L, 0.0, 1.0)
            return ax + (bx - ax) * t, az + (bz - az) * t
    return pts[-1]


# ---------------------------------------------------------------------------
# Base relief, road, cellars, profile evaluators
# ---------------------------------------------------------------------------

def base_spur(x: float, z: float) -> float:
    """180-degree symmetric rolling plateau + farm/basin flank + rear spur pairs."""
    h = 6.2
    h += 1.60 * math.cos(x * 0.021) * math.cos(z * 0.017)
    h += 0.55 * math.sin(x * 0.019) * math.sin(z * 0.023)
    h += 0.80 * math.cos((x + z) * 0.028)
    h += 0.45 * math.cos((x - z) * 0.036)
    h += 0.20 * math.cos(x * 0.070) * math.cos(z * 0.060)
    # symmetric NML flank spur pair (farm spur at (90,0); mirror hillock at (-90,0))
    h += 3.0 * math.exp(-(((x - 90.0) ** 2 + z ** 2) / (2.0 * 15.0 ** 2)))
    h += 3.0 * math.exp(-(((x + 90.0) ** 2 + z ** 2) / (2.0 * 15.0 ** 2)))
    # rear spur pairs (mill / aid-post corners)
    h += 2.4 * math.exp(-(((x - 100.0) ** 2 + (z - 150.0) ** 2) / (2.0 * 17.0 ** 2)))
    h += 2.4 * math.exp(-(((x + 100.0) ** 2 + (z + 150.0) ** 2) / (2.0 * 17.0 ** 2)))
    # NML sits slightly lower than the rear plateau
    h -= 1.30 * math.exp(-((z / 58.0) ** 2))
    return h


def micro_sym(x: float, z: float) -> float:
    """180-degree symmetric micro relief (heavier churn near NML)."""
    a = 0.5 * (fbm(x * 0.42, z * 0.42, 4, SEED + 11) + fbm(-x * 0.42, -z * 0.42, 4, SEED + 11))
    b = 0.5 * (fbm(x * 1.45, z * 1.45, 3, SEED + 23) + fbm(-x * 1.45, -z * 1.45, 3, SEED + 23))
    m = 0.125 * a + 0.046 * b
    nml = 1.0 - smoothstep(60.0, 92.0, abs(z))
    return m * (0.55 + 0.50 * nml)


_ROAD_CUM: List[float] = [0.0]
for _i in range(len(ROAD_POINTS) - 1):
    _ROAD_CUM.append(_ROAD_CUM[-1] + math.hypot(ROAD_POINTS[_i + 1][0] - ROAD_POINTS[_i][0], ROAD_POINTS[_i + 1][1] - ROAD_POINTS[_i][1]))
_ROAD_TOTAL = _ROAD_CUM[-1]


def road_eval(x: float, z: float) -> Tuple[float, float, float]:
    """Return (delta, rutfactor, lateral_signed) for the sunken road notch."""
    if abs(x) > 16.0:
        return 0.0, 0.0, 0.0
    best_d = 1e9
    best_s = 0.0
    best_lat = 0.0
    for i in range(len(ROAD_POINTS) - 1):
        ax, az = ROAD_POINTS[i]
        bx, bz = ROAD_POINTS[i + 1]
        dx, dz = bx - ax, bz - az
        L = math.hypot(dx, dz)
        ux, uz = dx / L, dz / L
        t = clamp(((x - ax) * dx + (z - az) * dz) / (L * L), 0.0, 1.0)
        px, pz = ax + dx * t, az + dz * t
        d = math.hypot(x - px, z - pz)
        if d < best_d:
            best_d = d
            best_s = _ROAD_CUM[i] + L * t
            best_lat = (x - px) * (-uz) + (z - pz) * ux
    total = _ROAD_TOTAL
    scale = smoothstep(0.0, 10.0, best_s) * smoothstep(0.0, 10.0, total - best_s)
    if best_d <= ROAD_HALF:
        f = 1.0
    elif best_d < ROAD_HALF + ROAD_BANK:
        f = (ROAD_HALF + ROAD_BANK - best_d) / ROAD_BANK
    else:
        f = 0.0
    if f <= 0.0 or scale <= 0.0:
        return 0.0, 0.0, best_lat
    delta = -ROAD_DEPTH * scale * f
    # shallow wheel ruts on the floor
    if f >= 0.999:
        ruts = 0.07 * (math.exp(-(((best_lat - 0.62) / 0.20) ** 2)) + math.exp(-(((best_lat + 0.62) / 0.20) ** 2)))
        delta -= ruts * scale
    return delta, scale * f, best_lat


def road_distance(x: float, z: float) -> float:
    return polyline_point_distance(ROAD_POINTS, x, z)


def cellar_delta(x: float, z: float) -> float:
    best = 0.0
    for cel in CELLARS:
        yaw = math.radians(cel["yaw_deg"])
        dx, dz = x - cel["x"], z - cel["z"]
        lx, lz = rot2_inv(dx, dz, yaw)
        hx, hz = cel["hx"], cel["hz"]
        depth = cel["depth"]
        cx = abs(lx) - hx
        cz = abs(lz) - hz
        band = 0.35
        if cx <= 0.0 and cz <= 0.0:
            d = -depth
        else:
            dist = math.hypot(max(cx, 0.0), max(cz, 0.0))
            d = -depth * (1.0 - dist / band) if dist < band else 0.0
        ramp_len = cel["ramp_len"]
        ramp_half = cel["ramp_half"]
        if lx >= hx - 0.05 and lx <= hx + ramp_len and abs(lz) <= ramp_half:
            rl = clamp((hx + ramp_len - lx) / ramp_len, 0.0, 1.0)
            d2 = -depth * rl
            if d2 < d:
                d = d2
        if d < best:
            best = d
    return best


POCKET_STEP_H = 0.27

# ---------------------------------------------------------------------------
# Fire-bay firing lip
# ---------------------------------------------------------------------------
# The front-line fire bays/strongpoint/listening posts are proper WW1 firing
# positions: a soldier stands on the 0.27-0.34 m fire step and fires over a low
# lip while crouching (or dropping to the trench floor) keeps them protected.
# The lip is lowered to `FIRE_LIP_RISE_M` above the trench floor so a standing
# eye (stand eye 1.60 m above the fire-step tread) clears it by ~0.25 m while a
# crouched eye (1.15 m) stays ~0.2 m below it, without changing the validated
# trench depth (2.1-2.5 m) or fire-step height (<= 0.34 m) standards.
FIRE_LIP_RISE_M = 1.35        # fired-over lip height above the trench floor
FIRE_LIP_HALF_WIDTH_M = 2.0   # notch half-width along the trench line
FIRE_LIP_REACH_M = 4.5        # forward (enemy-facing) reach of the lowered lip
FIRE_LIP_BLEND_M = 1.5        # smooth blend distance at the notch edges


@dataclass
class FireLip:
    x: float
    z: float
    fx: float  # facing direction (toward No Man's Land)
    fz: float
    floor_h: float


_FIRE_LIPS: List[FireLip] = []


def register_fire_lips(anchors: Sequence[Tuple[float, float, float, float]]) -> None:
    """Register fire-position lips. The anchor stays at the sector node position;
    `floor_h` is the local trench-floor minimum around it (read with the lip set
    empty) so the target lip height is relative to the actual floor. A wide
    lateral half-width covers each node's modest snapped-centreline offset."""
    global _FIRE_LIPS
    _FIRE_LIPS = []
    out: List[FireLip] = []
    for (x, z, fx, fz) in anchors:
        floor_h = _local_floor_height(float(x), float(z))
        out.append(FireLip(float(x), float(z), float(fx), float(fz), floor_h))
    _FIRE_LIPS = out


def _local_floor_height(x: float, z: float, radius: float = 2.0) -> float:
    best = height_at(x, z)
    steps = (-radius, -radius * 0.5, 0.0, radius * 0.5, radius)
    for dx in steps:
        for dz in steps:
            v = height_at(x + dx, z + dz)
            if v < best:
                best = v
    return best


def _smooth_band(d: float, inner: float, outer: float) -> float:
    a = abs(d)
    if inner >= outer:
        return 1.0 if a <= inner else 0.0
    if a <= inner:
        return 1.0
    if a >= outer:
        return 0.0
    t = (a - inner) / (outer - inner)
    return 1.0 - t * t * (3.0 - 2.0 * t)


def _fire_lip_apply(x: float, z: float, h: float) -> float:
    """Lower the fire-bay front lip: anything above the fired-over lip height in
    the notch region in front of a registered fire position is pulled down."""
    if not _FIRE_LIPS:
        return h
    for lip in _FIRE_LIPS:
        rx = x - lip.x
        rz = z - lip.z
        if abs(rx) > 7.0 or abs(rz) > 7.0:
            continue
        along = rx * (-lip.fz) + rz * lip.fx
        fwd = rx * lip.fx + rz * lip.fz
        if fwd < 0.3:
            continue
        lip_h = lip.floor_h + FIRE_LIP_RISE_M
        if h <= lip_h:
            continue
        lat_w = _smooth_band(along, FIRE_LIP_HALF_WIDTH_M, FIRE_LIP_HALF_WIDTH_M + FIRE_LIP_BLEND_M)
        fwd_w = _smooth_band(fwd, FIRE_LIP_REACH_M, FIRE_LIP_REACH_M + FIRE_LIP_BLEND_M)
        w = lat_w * fwd_w
        if w <= 0.0:
            continue
        h += (lip_h - h) * w
    return h


def pocket_main_profile(d: float, scale: float) -> Tuple[float, float]:
    """Fire-bay / traverse cross-section (same validated grammar as the 128 m
    look-dev patch, with a 0.305 m fire step so the cross-slope measured step
    stays <= 0.34 m on the rolling pocket terrain)."""
    if scale <= 0.0:
        return 0.0, 0.0
    depth = bt.BAY_DEPTH * scale
    step_h = POCKET_STEP_H * scale
    if d < bt.BAY_TOP_REAR or d > bt.BAY_TOP_FRONT:
        if d < bt.BAY_TOP_REAR:
            t = (bt.BAY_TOP_REAR - d) / bt.PARADOS_WIDTH
            spoil = bt.PARADOS_HEIGHT * scale * _mound(t, 0.30, 0.65, 1.35)
        else:
            t = (d - bt.BAY_TOP_FRONT) / bt.PARAPET_WIDTH
            spoil = bt.PARAPET_HEIGHT * scale * _mound(t, 0.26, 0.62, 1.30)
        return 0.0, spoil
    if d <= bt.BAY_FLOOR_REAR:
        r = (d - bt.BAY_TOP_REAR) / (bt.BAY_FLOOR_REAR - bt.BAY_TOP_REAR)
        return -depth * _soft_ramp(r), 0.0
    if d <= bt.BAY_FLOOR_FRONT:
        return -depth, 0.0
    step_riser_end = bt.BAY_FLOOR_FRONT + bt.BAY_STEP_RUN
    if d <= step_riser_end:
        r = (d - bt.BAY_FLOOR_FRONT) / bt.BAY_STEP_RUN
        return -depth + step_h * r, 0.0
    step_tread_end = step_riser_end + bt.BAY_STEP_WIDTH
    if d <= step_tread_end:
        return -depth + step_h, 0.0
    r = (d - step_tread_end) / (bt.BAY_TOP_FRONT - step_tread_end)
    return (-depth + step_h) * (1.0 - _soft_ramp(r)), 0.0


def comm_profile(d: float, scale: float) -> Tuple[float, float]:
    if scale <= 0.0:
        return 0.0, 0.0
    depth = COMM_DEPTH * scale
    ad = abs(d)
    if ad <= COMM_HALF:
        return -depth, 0.0
    if ad <= COMM_TOP:
        r = (ad - COMM_HALF) / (COMM_TOP - COMM_HALF)
        return -depth * (1.0 - _soft_ramp(r)), 0.0
    if ad <= COMM_TOP + COMM_BERM_W:
        t = (ad - COMM_TOP) / COMM_BERM_W
        return 0.0, COMM_BERM_H * scale * _mound(t, 0.35, 0.65, 1.30)
    return 0.0, 0.0


def sap_profile(d: float, scale: float) -> Tuple[float, float]:
    if scale <= 0.0:
        return 0.0, 0.0
    depth = SAP_DEPTH * scale
    ad = abs(d)
    if ad <= SAP_HALF:
        return -depth, 0.0
    if ad <= SAP_TOP:
        r = (ad - SAP_HALF) / (SAP_TOP - SAP_HALF)
        return -depth * (1.0 - _soft_ramp(r)), 0.0
    if ad <= SAP_TOP + SAP_BERM_W:
        t = (ad - SAP_TOP) / SAP_BERM_W
        return 0.0, SAP_BERM_H * scale * _mound(t, 0.35, 0.65, 1.30)
    return 0.0, 0.0


def strong_profile(d: float, scale: float) -> Tuple[float, float]:
    if scale <= 0.0:
        return 0.0, 0.0
    depth = STRONG_DEPTH * scale
    ad = abs(d)
    if ad <= STRONG_HALF:
        return -depth, 0.0
    if ad <= STRONG_TOP:
        r = (ad - STRONG_HALF) / (STRONG_TOP - STRONG_HALF)
        return -depth * (1.0 - _soft_ramp(r)), 0.0
    if ad <= STRONG_TOP + STRONG_BERM_W:
        t = (ad - STRONG_TOP) / STRONG_BERM_W
        return 0.0, STRONG_BERM_H * scale * _mound(t, 0.32, 0.62, 1.30)
    return 0.0, 0.0


def _wobble_raw(x: float, z: float, seed: int) -> float:
    n = value_noise(x * 0.42 + 3.1, z * 0.42 - 1.7, seed) - 0.5
    n += 0.35 * (value_noise(x * 0.95 - 2.3, z * 0.95 + 4.1, seed + 7) - 0.5)
    return n


def edge_wobble(x: float, z: float) -> float:
    """180-degree symmetric low-frequency edge wobble (range about +/-0.68)."""
    seed = SEED + 61
    return 0.5 * (_wobble_raw(x, z, seed) + _wobble_raw(-x, -z, seed))


def _seg_profile(seg: Segment, d_signed: float, scale: float, wob_main: float, wob_small: float) -> Tuple[float, float, int, bool]:
    """Return (cut, spoil, zone, wall) for one segment: zone 0=outside, 1=floor, 2=wall/step, 3=spoil."""
    if seg.family in ("front", "support"):
        if seg.kind == "strong":
            cut, spoil = strong_profile(d_signed + wob_small, scale)
            ad = abs(d_signed)
            zone = 1 if ad <= STRONG_HALF else (2 if ad <= STRONG_TOP else (3 if spoil > 0.0 else 0))
            wall = cut < 0.0 and ad > STRONG_HALF
            return cut, spoil, zone, wall
        cut, spoil = pocket_main_profile(d_signed + wob_main, scale)
        zone = 0
        wall = False
        if cut < 0.0:
            zone = 1 if bt.BAY_FLOOR_REAR <= d_signed <= bt.BAY_FLOOR_FRONT else 2
            wall = d_signed < bt.BAY_FLOOR_REAR or d_signed > bt.BAY_STEP_FRONT_EDGE
        elif spoil > 0.0:
            zone = 3
        return cut, spoil, zone, wall
    if seg.family == "comm":
        cut, spoil = comm_profile(d_signed + wob_small, scale)
        ad = abs(d_signed)
        zone = 1 if ad <= COMM_HALF else (2 if ad <= COMM_TOP else (3 if spoil > 0.0 else 0))
        return cut, spoil, zone, cut < 0.0 and ad > COMM_HALF
    if seg.family == "sap":
        cut, spoil = sap_profile(d_signed + wob_small, scale)
        ad = abs(d_signed)
        zone = 1 if ad <= SAP_HALF else (2 if ad <= SAP_TOP else (3 if spoil > 0.0 else 0))
        return cut, spoil, zone, cut < 0.0 and ad > SAP_HALF
    if seg.family == "pad":
        r = abs(d_signed)
        depth = 2.30 * scale
        if r <= 0.62:
            return -depth, 0.0, 1, False
        if r <= 1.16:
            rn = (r - 0.62) / 0.54
            return -depth * (1.0 - _soft_ramp(rn)), 0.0, 2, True
        return 0.0, 0.0, 0, False
    return 0.0, 0.0, 0, False


# ---------------------------------------------------------------------------
# Corridor evaluation (union of segment profiles)
# ---------------------------------------------------------------------------

@dataclass
class CorridorSample:
    cut: float
    spoil: float
    dist: float  # radial distance to nearest corridor centreline
    zone: int  # 0 outside, 1 floor, 2 wall/step, 3 spoil
    nearest: Optional[Segment]
    nearest_d: float
    wall: bool = False


def corridor_sample(spec: WorldSpec, x: float, z: float, wobble: Optional[float] = None) -> CorridorSample:
    bx = int(math.floor((x - X_MIN) / 8.0))
    bz = int(math.floor((z - Z_MIN) / 8.0))
    segs = spec.seg_bucket.get((bx, bz))
    if not segs:
        return CorridorSample(0.0, 0.0, 99.0, 0, None, 0.0)
    if wobble is None:
        wobble = edge_wobble(x, z)
    min_cut = 0.0
    max_spoil = 0.0
    best_dist = 1e9
    best_seg: Optional[Segment] = None
    best_d = 0.0
    best_zone = 0
    best_wall = False
    best_abs_depth = 0.0
    for seg in segs:
        wx = x - seg.ax
        wz = z - seg.az
        u = wx * seg.tx + wz * seg.tz
        L = seg.length
        if u < 0.0:
            uc = 0.0
            px, pz = seg.ax, seg.az
            beyond = True
        elif u > L:
            uc = L
            px, pz = seg.bx, seg.bz
            beyond = True
        else:
            uc = u
            px, pz = seg.ax + seg.tx * u, seg.az + seg.tz * u
            beyond = False
        dx, dz = x - px, z - pz
        dist = math.hypot(dx, dz)
        if dist < best_dist:
            best_dist = dist
        if dist > 3.4:
            continue
        # Only circular joint pads extend radially beyond their zero-length
        # segment; regular corridor segments are rectangular strips so no
        # round end caps can bulge into neighbouring cuts or leave strip holes.
        if beyond and seg.family != "pad":
            continue
        d_signed = dx * seg.nx + dz * seg.nz
        if beyond:
            d_prof = math.copysign(dist, d_signed if abs(d_signed) > 1e-9 else 1.0)
        else:
            d_prof = d_signed
        scale = seg.scale0 + (seg.scale1 - seg.scale0) * (uc / L if L > 0 else 0.0)
        cut, spoil, zone, wall = _seg_profile(seg, d_prof, scale, wobble * 0.10, wobble * 0.05)
        if cut < min_cut:
            min_cut = cut
            if -cut >= best_abs_depth:
                best_abs_depth = -cut
                best_seg = seg
                best_d = d_prof
                best_zone = zone
                best_wall = wall
        if spoil > max_spoil:
            max_spoil = spoil
            if min_cut == 0.0 and best_seg is None:
                best_zone = 3
                best_seg = seg
                best_d = d_prof
    return CorridorSample(min_cut, max_spoil, best_dist if best_dist < 1e9 else 99.0, best_zone, best_seg, best_d, best_wall)


def corridor_distance(x: float, z: float) -> float:
    return corridor_sample(spec(), x, z).dist


_OWNER_PRIORITY = {"comm": 1, "sap": 2, "front": 3, "support": 4}


def corridor_owner(sp: WorldSpec, x: float, z: float) -> Optional[str]:
    """Owning corridor polyline id at a point inside a core trench cut.

    Narrow connectors (comm/sap) own their cut before front/support trenches so
    coarse wider-corridor strip cells never bridge across a junction opening.
    """
    bx = int(math.floor((x - X_MIN) / 8.0))
    bz = int(math.floor((z - Z_MIN) / 8.0))
    segs = sp.seg_bucket.get((bx, bz))
    if not segs:
        return None
    wobble = edge_wobble(x, z)
    best_id: Optional[str] = None
    best_pri = 99
    for seg in segs:
        wx = x - seg.ax
        wz = z - seg.az
        u = wx * seg.tx + wz * seg.tz
        L = seg.length
        if u < 0.0:
            uc = 0.0
            px, pz = seg.ax, seg.az
            beyond = True
        elif u > L:
            uc = L
            px, pz = seg.bx, seg.bz
            beyond = True
        else:
            uc = u
            px, pz = seg.ax + seg.tx * u, seg.az + seg.tz * u
            beyond = False
        dx, dz = x - px, z - pz
        dist = math.hypot(dx, dz)
        if dist > 3.4:
            continue
        if beyond and seg.family != "pad":
            continue
        d_signed = dx * seg.nx + dz * seg.nz
        d_prof = math.copysign(dist, d_signed if abs(d_signed) > 1e-9 else 1.0) if beyond else d_signed
        scale = seg.scale0 + (seg.scale1 - seg.scale0) * (uc / L if L > 0 else 0.0)
        cut, _spoil, _zone, _wall = _seg_profile(seg, d_prof, scale, wobble * 0.10, wobble * 0.05)
        if cut >= -0.04:
            continue
        base_id = seg.polyline_id.split("#")[0]
        fam = sp.polyline_family.get(base_id, "front")
        pri = _OWNER_PRIORITY.get(fam, 5)
        if pri < best_pri:
            best_pri = pri
            best_id = base_id
    return best_id


def sump_delta(x: float, z: float) -> float:
    best = 0.0
    for s in spec().sumps:
        dx = x - s.x
        dz = z - s.z
        q = (dx * dx + dz * dz) / (s.radius * s.radius)
        if q < 1.0:
            d = -s.depth * (1.0 - q) ** 1.3
            if d < best:
                best = d
    return best


def crater_delta_sum(x: float, z: float) -> float:
    sp = spec()
    bx = int(math.floor((x - X_MIN) / 16.0))
    bz = int(math.floor((z - Z_MIN) / 16.0))
    crs = sp.crater_bucket.get((bx, bz))
    if not crs:
        return 0.0
    total = 0.0
    for c in crs:
        total += crater_delta(x, z, c)
    return total


# ---------------------------------------------------------------------------
# Height field
# ---------------------------------------------------------------------------

_SPEC: Optional[WorldSpec] = None


def spec() -> WorldSpec:
    global _SPEC
    if _SPEC is None:
        _SPEC = WorldSpec()
        # sump water levels need height model; set after spec exists
        base_idx = len([b for b in _SPEC.water_bodies if b.kind in ("basin", "crater")])
        for i, s in enumerate(_SPEC.sumps):
            wb = _SPEC.water_bodies[base_idx + i]
            wb.level = round(height_at(s.x, s.z) + 0.055, 5)
    return _SPEC


def reset_spec_cache() -> None:
    global _SPEC
    _SPEC = None


def height_at(x: float, z: float) -> float:
    sp = spec()
    cs = corridor_sample(sp, x, z)
    base = base_spur(x, z)
    micro = micro_sym(x, z)
    if cs.cut < -1e-7:
        h = base + cs.cut + sump_delta(x, z)
        h += 0.010 * micro
        # wall clumping on clod walls/soft soil (not on the flat fire-step tread)
        if cs.wall:
            edge_fade = smoothstep(0.0, 0.45, -cs.cut)
            clump = 0.05 * fbm(x * 2.4, z * 2.4, 2, SEED + 79) + 0.04 * fbm(x * 0.85, z * 0.85, 2, SEED + 81)
            h += edge_fade * clump
        return _fire_lip_apply(x, z, h)
    corr_fade = smoothstep(1.4, 4.4, cs.dist)
    h = base + micro * (0.30 + 0.70 * corr_fade)
    h += road_eval(x, z)[0]
    h += cellar_delta(x, z)
    if cs.spoil > 0.0:
        noise_mul = 0.80 + 0.30 * value_noise(x * 0.55, z * 0.55, SEED + 41) + 0.24 * fbm(x * 1.15, z * 1.15, 3, SEED + 43)
        h += cs.spoil * noise_mul
        clod_w = clamp(cs.spoil * 3.0, 0.0, 1.0)
        h += 0.075 * fbm(x * 2.3, z * 2.3, 2, SEED + 83) * clod_w
    if corr_fade > 0.0:
        h += crater_delta_sum(x, z) * smoothstep(2.6, 3.8, cs.dist)
    return _fire_lip_apply(x, z, h)


def in_cut_region(x: float, z: float) -> bool:
    return corridor_sample(spec(), x, z).cut < -1e-4


# ---------------------------------------------------------------------------
# Quantization
# ---------------------------------------------------------------------------

def quantize_height(h: float) -> int:
    t = (h - MIN_H) / (MAX_H - MIN_H)
    return int(clamp(round(t * 65535.0), 0, 65535))


def dequantize_height(q: int) -> float:
    return MIN_H + (q / 65535.0) * (MAX_H - MIN_H)


# ---------------------------------------------------------------------------
# Compiled grid / mesh builders
# ---------------------------------------------------------------------------

def build_heightfield() -> Tuple[List[int], List[float]]:
    q: List[int] = [0] * (NX * NZ)
    for j in range(NZ):
        z = Z_MIN + j * CELL
        row = j * NX
        for i in range(NX):
            x = X_MIN + i * CELL
            q[row + i] = quantize_height(height_at(x, z))
    hq = [dequantize_height(v) for v in q]
    return q, hq


def bilinear_from_list(values: Sequence[float], x: float, z: float) -> float:
    fx = clamp((x - X_MIN) / CELL, 0.0, NX - 1.0)
    fz = clamp((z - Z_MIN) / CELL, 0.0, NZ - 1.0)
    ix = min(NX - 2, int(math.floor(fx)))
    iz = min(NZ - 2, int(math.floor(fz)))
    tx = fx - ix
    tz = fz - iz
    v00 = values[iz * NX + ix]
    v10 = values[iz * NX + ix + 1]
    v01 = values[(iz + 1) * NX + ix]
    v11 = values[(iz + 1) * NX + ix + 1]
    return lerp(lerp(v00, v10, tx), lerp(v01, v11, tx), tz)


def mesh_grid_heights(hq: Sequence[float]) -> List[float]:
    out = [0.0] * (MESH_NX * MESH_NZ)
    for j in range(MESH_NZ):
        z = Z_MIN + j * MESH_CELL
        for i in range(MESH_NX):
            x = X_MIN + i * MESH_CELL
            out[j * MESH_NX + i] = bilinear_from_list(hq, x, z)
    return out


def mesh_triangle_height(mesh_heights: Sequence[float], x: float, z: float) -> float:
    fx = clamp((x - X_MIN) / MESH_CELL, 0.0, MESH_NX - 1.0 - 1e-7)
    fz = clamp((z - Z_MIN) / MESH_CELL, 0.0, MESH_NZ - 1.0 - 1e-7)
    ix = int(math.floor(fx))
    iz = int(math.floor(fz))
    tx = fx - ix
    tz = fz - iz
    h00 = mesh_heights[iz * MESH_NX + ix]
    h10 = mesh_heights[iz * MESH_NX + ix + 1]
    h01 = mesh_heights[(iz + 1) * MESH_NX + ix]
    h11 = mesh_heights[(iz + 1) * MESH_NX + ix + 1]
    if tx + tz <= 1.0:
        return h00 + (h10 - h00) * tx + (h01 - h00) * tz
    return h11 + (h01 - h11) * (1.0 - tx) + (h10 - h11) * (1.0 - tz)


def _central_normals_grid(heights: Sequence[float], nx: int, nz: int, cell: float,
                         origin_x: float, origin_z: float) -> List[Tuple[float, float, float]]:
    out: List[Tuple[float, float, float]] = [(0.0, 1.0, 0.0)] * (nx * nz)
    for j in range(nz):
        jm = max(0, j - 1)
        jp = min(nz - 1, j + 1)
        for i in range(nx):
            im = max(0, i - 1)
            ip = min(nx - 1, i + 1)
            dx = (heights[j * nx + ip] - heights[j * nx + im]) / ((ip - im) * cell)
            dz = (heights[jp * nx + i] - heights[jm * nx + i]) / ((jp - jm) * cell)
            inv = 1.0 / math.sqrt(dx * dx + 1.0 + dz * dz)
            out[j * nx + i] = (-dx * inv, inv, -dz * inv)
    return out


_AO_DIRS = [(math.cos(k * math.pi / 4.0 + 0.2), math.sin(k * math.pi / 4.0 + 0.2)) for k in range(8)]
_AO_STEPS = [(0.75, 1.0), (1.6, 0.75), (3.1, 0.5)]


def compute_ao_grid(heights: Sequence[float], nx: int, nz: int, cell: float,
                    origin_x: float, origin_z: float) -> List[float]:
    ao: List[float] = [1.0] * (nx * nz)
    for j in range(nz):
        z = origin_z + j * cell
        for i in range(nx):
            x = origin_x + i * cell
            h = heights[j * nx + i]
            occ = 0.0
            for dx, dz in _AO_DIRS:
                best = 0.0
                for radius, weight in _AO_STEPS:
                    sx = clamp(x + dx * radius, origin_x, origin_x + (nx - 1) * cell)
                    sz = clamp(z + dz * radius, origin_z, origin_z + (nz - 1) * cell)
                    fx = (sx - origin_x) / cell
                    fz = (sz - origin_z) / cell
                    ix = min(nx - 2, max(0, int(math.floor(fx))))
                    iz = min(nz - 2, max(0, int(math.floor(fz))))
                    tx = clamp(fx - ix, 0.0, 1.0)
                    tz = clamp(fz - iz, 0.0, 1.0)
                    hs = lerp(lerp(heights[iz * nx + ix], heights[iz * nx + ix + 1], tx),
                              lerp(heights[(iz + 1) * nx + ix], heights[(iz + 1) * nx + ix + 1], tx), tz)
                    dh = hs - h
                    s = dh / math.sqrt(radius * radius + dh * dh)
                    if s * weight > best:
                        best = s * weight
                occ += best
            occ /= len(_AO_DIRS)
            ao[j * nx + i] = 1.0 - clamp(occ * 1.35, 0.0, 0.80)
    return ao


def sample_ao_bilinear(ao: Sequence[float], nx: int, nz: int, x: float, z: float) -> float:
    fx = clamp((x - X_MIN) / MESH_CELL, 0.0, nx - 1.0)
    fz = clamp((z - Z_MIN) / MESH_CELL, 0.0, nz - 1.0)
    ix = min(nx - 2, int(math.floor(fx)))
    iz = min(nz - 2, int(math.floor(fz)))
    tx = fx - ix
    tz = fz - iz
    return lerp(lerp(ao[iz * nx + ix], ao[iz * nx + ix + 1], tx),
                lerp(ao[(iz + 1) * nx + ix], ao[(iz + 1) * nx + ix + 1], tx), tz)


def sample_normal_bilinear(normals: Sequence[Tuple[float, float, float]], nx: int, nz: int, x: float, z: float) -> Tuple[float, float, float]:
    fx = clamp((x - X_MIN) / MESH_CELL, 0.0, nx - 1.0)
    fz = clamp((z - Z_MIN) / MESH_CELL, 0.0, nz - 1.0)
    ix = min(nx - 2, int(math.floor(fx)))
    iz = min(nz - 2, int(math.floor(fz)))
    tx = fx - ix
    tz = fz - iz
    n00 = normals[iz * nx + ix]
    n10 = normals[iz * nx + ix + 1]
    n01 = normals[(iz + 1) * nx + ix]
    n11 = normals[(iz + 1) * nx + ix + 1]
    ox = lerp(lerp(n00[0], n10[0], tx), lerp(n01[0], n11[0], tx), tz)
    oy = lerp(lerp(n00[1], n10[1], tx), lerp(n01[1], n11[1], tx), tz)
    oz = lerp(lerp(n00[2], n10[2], tx), lerp(n01[2], n11[2], tx), tz)
    inv = 1.0 / math.sqrt(ox * ox + oy * oy + oz * oz)
    return ox * inv, oy * inv, oz * inv


def pack_mesh(vertices: Sequence[Tuple[float, float, float]], normals: Sequence[Tuple[float, float, float]],
              colors: Sequence[Tuple[float, float, float, float]], indices: Sequence[int]) -> bytes:
    return bt._pack_mesh(vertices, normals, colors, indices)


def cell_in_cut(x0: float, z0: float, cell: float) -> bool:
    sp = spec()
    for fi in (0.0, 0.5, 1.0):
        px = x0 + cell * fi
        for fj in (0.0, 0.5, 1.0):
            pz = z0 + cell * fj
            if corridor_sample(sp, px, pz).cut < -1e-4:
                return True
    return False


def strip_lateral_offsets(family: str) -> List[float]:
    cmin, cmax = CORE_EXTENTS[family]
    core_w = cmax - cmin
    core_n = max(2, int(round(core_w / STRIP_CORE_STEP_TARGET)))
    core = [cmin + core_w * k / core_n for k in range(core_n + 1)]
    outer_step = STRIP_OUTER_MARGIN / STRIP_OUTER_STEPS
    left = [cmin - outer_step * k for k in range(STRIP_OUTER_STEPS, 0, -1)]
    right = [cmax + outer_step * k for k in range(1, STRIP_OUTER_STEPS + 1)]
    cols = left + core + right
    # ensure a vertex row exactly on the centreline (closes corner fan origins)
    if not any(abs(v) < 1e-6 for v in cols):
        cols = [v for v in cols if v != 0.0]
        ins = 0
        while ins < len(cols) and cols[ins] < 0.0:
            ins += 1
        cols.insert(ins, 0.0)
    return cols


def strip_outer_margin(family: str) -> float:
    return STRIP_OUTER_MARGIN


def find_junctions(sp: WorldSpec) -> List[Tuple[float, float]]:
    """Polyline junctions (T-junctions / shared endpoints) between corridors."""
    cands: List[Tuple[float, float]] = []
    for pl in sp.polylines:
        for (vx, vz) in pl.points:
            for other in sp.polylines:
                if other.id == pl.id:
                    continue
                # distance from vertex to other polyline segments
                best = 1e9
                for i in range(len(other.points) - 1):
                    ax, az = other.points[i]
                    bx, bz = other.points[i + 1]
                    dx, dz = bx - ax, bz - az
                    l2 = dx * dx + dz * dz
                    t = 0.0 if l2 <= 0.0 else clamp(((vx - ax) * dx + (vz - az) * dz) / l2, 0.0, 1.0)
                    d = math.hypot(vx - (ax + dx * t), vz - (az + dz * t))
                    if d < best:
                        best = d
                if best < 0.3:
                    cands.append((vx, vz))
                    break
    # cluster within 0.6 m
    centers: List[Tuple[float, float]] = []
    for (x, z) in cands:
        for i, (cx, cz) in enumerate(centers):
            if math.hypot(x - cx, z - cz) < 0.6:
                break
        else:
            centers.append((x, z))
    return centers


def build_strip_mesh(mesh_heights: Sequence[float], ao_grid: Sequence[float],
                     terrain_normals: Sequence[Tuple[float, float, float]]) -> Tuple[bytes, Dict[str, Any]]:
    """Parametric corridor strip mesh (0.25 m across, 0.55 m along) plus fine
    0.25 m junction patches at T-junctions / shared corridor ends."""
    sp = spec()
    family_lift = {"front": 0.0310, "support": 0.0305, "comm": 0.0300, "sap": 0.0295}
    vertices: List[Tuple[float, float, float]] = []
    normals: List[Tuple[float, float, float]] = []
    colors: List[Tuple[float, float, float, float]] = []
    indices: List[int] = []
    poly_stats: Dict[str, int] = {}
    total_rows = 0
    junctions = find_junctions(sp)
    for pl in sp.polylines:
        fam = pl.family
        offsets = strip_lateral_offsets(fam)
        cmin, cmax = CORE_EXTENTS[fam]
        n_cols = len(offsets)
        lift = family_lift[fam]
        # Build row world positions and heights.
        rows_xz: List[List[Tuple[float, float]]] = []
        rows_outer: List[List[float]] = []
        n_pts = len(pl.points)
        vn = pl.vertex_normals
        def append_row(cx: float, cz: float, nx: float, nz: float) -> None:
            row_xz: List[Tuple[float, float]] = []
            row_outer: List[float] = []
            for idx, v in enumerate(offsets):
                wx = cx + nx * v
                wz = cz + nz * v
                row_xz.append((wx, wz))
                if v < cmin:
                    ot = (cmin - v) / STRIP_OUTER_MARGIN
                elif v > cmax:
                    ot = (v - cmax) / STRIP_OUTER_MARGIN
                else:
                    ot = 0.0
                row_outer.append(clamp(ot, 0.0, 1.0))
            rows_xz.append(row_xz)
            rows_outer.append(row_outer)

        arc_step = math.radians(22.0)
        # extend strip coverage ~1.2 m beyond both polyline endpoints so terrain
        # hole cells straddling ramp heads / dead ends never expose sky slivers
        seg_first = pl.segments[0]
        sx0, sz0 = pl.points[0]
        for ext in (1.2, 0.6):
            append_row(sx0 - seg_first.tx * ext, sz0 - seg_first.tz * ext, seg_first.nx, seg_first.nz)
        for i in range(n_pts - 1):
            ax, az = pl.points[i]
            bx, bz = pl.points[i + 1]
            seg_len = math.hypot(bx - ax, bz - az)
            n_sub = max(1, int(round(seg_len / STRIP_STEP)))
            # constant per-segment lateral normal; at joints a small angular
            # fan of rows around the shared vertex keeps the bracket around
            # corners tight (no long lateral chords bridging neighbouring cuts)
            seg_obj = pl.segments[i]
            nx = seg_obj.nx
            nz = seg_obj.nz
            for k in range(n_sub + 1):
                t = k / n_sub
                append_row(ax + (bx - ax) * t, az + (bz - az) * t, nx, nz)
            if i < n_pts - 2:
                nxt = pl.segments[i + 1]
                dot = max(-1.0, min(1.0, nx * nxt.nx + nz * nxt.nz))
                ang = math.acos(dot)
                if ang > math.radians(8.0):
                    steps = max(1, int(math.ceil(ang / arc_step)) - 1)
                    cross = nx * nxt.nz - nz * nxt.nx
                    sign = 1.0 if cross >= 0.0 else -1.0
                    for j in range(1, steps + 1):
                        a = ang * j / (steps + 1) * sign
                        ca, sa = math.cos(a), math.sin(a)
                        rnx = nx * ca - nz * sa
                        rnz = nx * sa + nz * ca
                        append_row(bx, bz, rnx, rnz)
        seg_last = pl.segments[-1]
        ex0, ez0 = pl.points[-1]
        for ext in (0.6, 1.2):
            append_row(ex0 + seg_last.tx * ext, ez0 + seg_last.tz * ext, seg_last.nx, seg_last.nz)
        # Heights per row/col (needs depth at point)
        n_rows = len(rows_xz)
        grid_y: List[List[float]] = [[0.0] * n_cols for _ in range(n_rows)]
        grid_depth: List[List[float]] = [[0.0] * n_cols for _ in range(n_rows)]
        grid_ot_raw: List[List[float]] = [list(row) for row in rows_outer]
        for r in range(n_rows):
            for c in range(n_cols):
                wx, wz = rows_xz[r][c]
                ot = rows_outer[r][c]
                cs = corridor_sample(sp, wx, wz)
                h_an = height_at(wx, wz)
                depth = -min(cs.cut, 0.0)
                grid_depth[r][c] = depth
                lift_scale = smoothstep(0.015, 0.22, depth)
                # outer-margin blending to the terrain mesh is disabled inside
                # any trench cut so a neighbouring polyline's outer margin can
                # never drape over (or above) another corridor's floor.
                deep_fade = 1.0 - smoothstep(0.02, 0.35, depth)
                rows_outer[r][c] = ot * deep_fade
                t_blend = max(ot * deep_fade, 1.0 - lift_scale)
                t_blend = t_blend * t_blend * (3.0 - 2.0 * t_blend)
                h_tri = mesh_triangle_height(mesh_heights, wx, wz)
                h = lerp(h_an + lift, h_tri + 0.0015, t_blend)
                grid_y[r][c] = h
        base = len(vertices)
        for r in range(n_rows):
            for c in range(n_cols):
                wx, wz = rows_xz[r][c]
                vertices.append((wx, grid_y[r][c], wz))
                ot = rows_outer[r][c]
                # normal from grid central differences
                r0 = max(0, r - 1)
                r1 = min(n_rows - 1, r + 1)
                c0 = max(0, c - 1)
                c1 = min(n_cols - 1, c + 1)
                p_r0 = (rows_xz[r0][c][0], grid_y[r0][c], rows_xz[r0][c][1])
                p_r1 = (rows_xz[r1][c][0], grid_y[r1][c], rows_xz[r1][c][1])
                p_c0 = (rows_xz[r][c0][0], grid_y[r][c0], rows_xz[r][c0][1])
                p_c1 = (rows_xz[r][c1][0], grid_y[r][c1], rows_xz[r][c1][1])
                ar = (p_r1[0] - p_r0[0], p_r1[1] - p_r0[1], p_r1[2] - p_r0[2])
                ac = (p_c1[0] - p_c0[0], p_c1[1] - p_c0[1], p_c1[2] - p_c0[2])
                nx = ar[1] * ac[2] - ar[2] * ac[1]
                ny = ar[2] * ac[0] - ar[0] * ac[2]
                nz = ar[0] * ac[1] - ar[1] * ac[0]
                if ny < 0.0:
                    nx, ny, nz = -nx, -ny, -nz
                ln = math.sqrt(nx * nx + ny * ny + nz * nz) or 1.0
                sn = (nx / ln, ny / ln, nz / ln)
                if ot > 0.0:
                    tn = sample_normal_bilinear(terrain_normals, MESH_NX, MESH_NZ, wx, wz)
                    ox = lerp(sn[0], tn[0], ot)
                    oy = lerp(sn[1], tn[1], ot)
                    oz = lerp(sn[2], tn[2], ot)
                    ol = math.sqrt(ox * ox + oy * oy + oz * oz) or 1.0
                    sn = (ox / ol, oy / ol, oz / ol)
                normals.append(sn)
                a = clamp(sample_ao_bilinear(ao_grid, MESH_NX, MESH_NZ, wx, wz) * 1.02, 0.0, 1.0)
                colors.append((a, 1.0, 1.0, 1.0))
        # indices per quad, dynamic winding for Godot clockwise front faces
        quads = 0
        for r in range(n_rows - 1):
            for c in range(n_cols - 1):
                # Never let an outer-margin cell bridge across a deep cut of
                # another corridor (or another segment of this polyline): the
                # owning corridor's core strip covers that region.
                corners = ((r, c), (r, c + 1), (r + 1, c), (r + 1, c + 1))
                # quad-centre ownership: inside a core cut only the owning
                # corridor emits strip cells (connectors beat wide trenches)
                mx = 0.25 * sum(rows_xz[rr][cc][0] for (rr, cc) in corners)
                mz = 0.25 * sum(rows_xz[rr][cc][1] for (rr, cc) in corners)
                own = corridor_owner(sp, mx, mz)
                skip = False
                if own is not None and own != pl.id:
                    skip = True
                elif any(math.hypot(mx - jx, mz - jz) < JUNCTION_SKIP_RADIUS for (jx, jz) in junctions) and corridor_sample(sp, mx, mz).cut < -0.002:
                    skip = True
                else:
                    all_outer = all(grid_ot_raw[rr][cc] > 1e-4 for (rr, cc) in corners)
                    if all_outer and any(grid_depth[rr][cc] > 0.30 for (rr, cc) in corners):
                        skip = True
                if skip:
                    continue
                v00 = base + r * n_cols + c
                v01 = base + r * n_cols + c + 1
                v10 = base + (r + 1) * n_cols + c
                v11 = base + (r + 1) * n_cols + c + 1
                p00 = vertices[v00]
                p01 = vertices[v01]
                p10 = vertices[v10]
                ax, ay, az = p01[0] - p00[0], p01[1] - p00[1], p01[2] - p00[2]
                bx, by, bz = p10[0] - p00[0], p10[1] - p00[1], p10[2] - p00[2]
                cy = az * bx - ax * bz
                if cy <= 0.0:
                    indices.extend((v00, v01, v10, v01, v11, v10))
                else:
                    indices.extend((v00, v10, v01, v01, v10, v11))
                quads += 1
        total_rows += n_rows
        poly_stats[pl.id] = quads * 2
    # ---- fine 0.25 m junction patches (exact analytic trench cut interior) ----
    junc_lift = 0.0310
    patch_quads = 0
    patch_wall_tris = 0
    for (jx, jz) in junctions:
        step = JUNCTION_GRID
        n = int(math.ceil(2.0 * JUNCTION_RADIUS / step)) + 2
        x0 = jx - (n - 1) * step * 0.5
        z0 = jz - (n - 1) * step * 0.5
        # emit every 0.25 m cell that touches a cut near the junction (centre or
        # any corner) so shallow rim slivers can never fall between patch cells
        cell_on = [[False] * (n - 1) for _ in range(n - 1)]
        for j in range(n - 1):
            for i in range(n - 1):
                cx = x0 + (i + 0.5) * step
                cz = z0 + (j + 0.5) * step
                if math.hypot(cx - jx, cz - jz) > JUNCTION_RADIUS + 0.2:
                    continue
                near_cut = corridor_sample(sp, cx, cz).cut < -0.002
                if not near_cut:
                    for (px_, pz_) in ((x0 + i * step, z0 + j * step), (x0 + (i + 1) * step, z0 + j * step),
                                       (x0 + i * step, z0 + (j + 1) * step), (x0 + (i + 1) * step, z0 + (j + 1) * step)):
                        if corridor_sample(sp, px_, pz_).cut < -0.002:
                            near_cut = True
                            break
                if near_cut:
                    cell_on[j][i] = True
        vmap: Dict[Tuple[int, int], int] = {}
        used = [[False] * n for _ in range(n)]
        for j in range(n - 1):
            for i in range(n - 1):
                if cell_on[j][i]:
                    used[j][i] = used[j][i + 1] = used[j + 1][i] = used[j + 1][i + 1] = True
        for j in range(n):
            wz = z0 + j * step
            for i in range(n):
                if not used[j][i]:
                    continue
                wx = x0 + i * step
                vmap[(i, j)] = len(vertices)
                cs = corridor_sample(sp, wx, wz)
                h_an = height_at(wx, wz)
                depth = -min(cs.cut, 0.0)
                lift_scale = smoothstep(0.015, 0.22, depth)
                y = h_an + lerp(0.0015, junc_lift, lift_scale)
                vertices.append((wx, y, wz))
                # normal from analytic central differences
                ex = 0.15
                hx1 = height_at(wx + ex, wz)
                hx0 = height_at(wx - ex, wz)
                hz1 = height_at(wx, wz + ex)
                hz0 = height_at(wx, wz - ex)
                dx = (hx1 - hx0) / (2.0 * ex)
                dz = (hz1 - hz0) / (2.0 * ex)
                inv = 1.0 / math.sqrt(dx * dx + 1.0 + dz * dz)
                normals.append((-dx * inv, inv, -dz * inv))
                a = clamp(sample_ao_bilinear(ao_grid, MESH_NX, MESH_NZ, wx, wz) * 1.02, 0.0, 1.0)
                colors.append((a, 1.0, 1.0, 1.0))
        def emit_patch_tri(ia: int, ib: int, ic: int) -> None:
            nonlocal patch_wall_tris
            indices.extend((ia, ib, ic))
            pa, pb, pc = vertices[ia], vertices[ib], vertices[ic]
            abx, aby, abz = pb[0] - pa[0], pb[1] - pa[1], pb[2] - pa[2]
            acx, acy, acz = pc[0] - pa[0], pc[1] - pa[1], pc[2] - pa[2]
            nx = aby * acz - abz * acy
            ny = abz * acx - abx * acz
            nz = abx * acy - aby * acx
            ln = math.sqrt(nx * nx + ny * ny + nz * nz)
            # Steep patch faces are trench walls: also emit the reversed winding
            # so they remain visible from inside the trench as well as above.
            if ln > 1e-12 and abs(ny) < 0.70 * ln:
                indices.extend((ia, ic, ib))
                patch_wall_tris += 1

        for j in range(n - 1):
            for i in range(n - 1):
                if not cell_on[j][i]:
                    continue
                v00 = vmap[(i, j)]
                v10 = vmap[(i + 1, j)]
                v01 = vmap[(i, j + 1)]
                v11 = vmap[(i + 1, j + 1)]
                p00 = vertices[v00]
                p10 = vertices[v10]
                ax, ay, az = p10[0] - p00[0], p10[1] - p00[1], p10[2] - p00[2]
                bxx, byy, bzz = p01[0] - p00[0], p01[1] - p00[1], p01[2] - p00[2]
                cy = az * bxx - ax * bzz
                if cy <= 0.0:
                    emit_patch_tri(v00, v10, v01)
                    emit_patch_tri(v10, v11, v01)
                else:
                    emit_patch_tri(v00, v01, v10)
                    emit_patch_tri(v01, v11, v10)
                patch_quads += 1
    # ---- analytic front-facing gap fill over terrain hole cells ----
    # Terrain chunks skip cells touching a corridor cut, so the strip must cover
    # every such cell from above. Warped row/junction quads can leave tiny
    # uncovered or back-facing slivers; detect any uncovered 0.32 m subcell and
    # emit an up-facing fallback sheet from the exact analytic height below the
    # hero strip so overview/sky holes can never open.
    fb_grid = 0.32
    fb_sub = int(round(MESH_CELL / fb_grid))
    fb_nx = int(round(SIZE_X / fb_grid))
    fb_nz = int(round(SIZE_Z / fb_grid))
    fb_offset = 0.015
    front_buckets: Dict[Tuple[int, int], List[int]] = {}
    front_tris: List[Tuple[float, float, float, float, float, float]] = []
    for ti in range(len(indices) // 3):
        ia, ib, ic = indices[ti * 3], indices[ti * 3 + 1], indices[ti * 3 + 2]
        ax_, ay_, az_ = vertices[ia]
        bx_, by_, bz_ = vertices[ib]
        cx_, cy_, cz_ = vertices[ic]
        ny = (bz_ - az_) * (cx_ - ax_) - (bx_ - ax_) * (cz_ - az_)
        if ny >= -1e-7:
            continue
        tri_idx = len(front_tris)
        front_tris.append((ax_, az_, bx_, bz_, cx_, cz_))
        for gx in range(int(math.floor(min(ax_, bx_, cx_))), int(math.floor(max(ax_, bx_, cx_))) + 1):
            for gz in range(int(math.floor(min(az_, bz_, cz_))), int(math.floor(max(az_, bz_, cz_))) + 1):
                front_buckets.setdefault((gx, gz), []).append(tri_idx)

    def front_covered(px: float, pz: float) -> bool:
        for fti in front_buckets.get((int(math.floor(px)), int(math.floor(pz))), []):
            ax_, az_, bx_, bz_, cx_, cz_ = front_tris[fti]
            det = (bz_ - cz_) * (ax_ - cx_) + (cx_ - bx_) * (az_ - cz_)
            if abs(det) < 1e-12:
                continue
            u = ((bz_ - cz_) * (px - cx_) + (cx_ - bx_) * (pz - cz_)) / det
            v = ((cz_ - az_) * (px - cx_) + (ax_ - cx_) * (pz - cz_)) / det
            w = 1.0 - u - v
            if u >= -1e-5 and v >= -1e-5 and w >= -1e-5:
                return True
        return False

    need_sub: Dict[Tuple[int, int], bool] = {}
    for j in range(MESH_NZ - 1):
        z0 = Z_MIN + j * MESH_CELL
        for i in range(MESH_NX - 1):
            x0 = X_MIN + i * MESH_CELL
            if not cell_in_cut(x0, z0, MESH_CELL):
                continue
            kx0 = i * fb_sub
            kz0 = j * fb_sub
            for a in range(fb_sub + 1):
                px = X_MIN + (kx0 + a) * fb_grid
                for b in range(fb_sub + 1):
                    pz = Z_MIN + (kz0 + b) * fb_grid
                    if front_covered(px, pz):
                        continue
                    for da in (-1, 0):
                        for db in (-1, 0):
                            kx = kx0 + a + da
                            kz = kz0 + b + db
                            if 0 <= kx < fb_nx and 0 <= kz < fb_nz:
                                need_sub[(kx, kz)] = True
    fb_vertex: Dict[Tuple[int, int], int] = {}

    def fb_vertex_index(kx: int, kz: int) -> int:
        key = (kx, kz)
        got = fb_vertex.get(key)
        if got is not None:
            return got
        wx = X_MIN + kx * fb_grid
        wz = Z_MIN + kz * fb_grid
        wy = height_at(wx, wz) - fb_offset
        ex = 0.14
        dx = (height_at(wx + ex, wz) - height_at(wx - ex, wz)) / (2.0 * ex)
        dz = (height_at(wx, wz + ex) - height_at(wx, wz - ex)) / (2.0 * ex)
        inv = 1.0 / math.sqrt(dx * dx + 1.0 + dz * dz)
        vi = len(vertices)
        vertices.append((wx, wy, wz))
        normals.append((-dx * inv, inv, -dz * inv))
        ao_v = clamp(sample_ao_bilinear(ao_grid, MESH_NX, MESH_NZ, wx, wz) * 1.02, 0.0, 1.0)
        colors.append((ao_v, 1.0, 1.0, 1.0))
        fb_vertex[key] = vi
        return vi

    fallback_quads = 0
    for (kx, kz) in sorted(need_sub.keys()):
        v00 = fb_vertex_index(kx, kz)
        v10 = fb_vertex_index(kx + 1, kz)
        v01 = fb_vertex_index(kx, kz + 1)
        v11 = fb_vertex_index(kx + 1, kz + 1)
        indices.extend((v00, v10, v01, v10, v11, v01))
        fallback_quads += 1
    info = {
        "strip_tris": len(indices) // 3,
        "strip_verts": len(vertices),
        "strip_rows": total_rows,
        "strip_polylines": len(sp.polylines),
        "strip_junctions": len(junctions),
        "strip_junction_tris": patch_quads * 2,
        "strip_junction_wall_backfaces": patch_wall_tris,
        "strip_fallback_tris": fallback_quads * 2,
    }
    return pack_mesh(vertices, normals, colors, indices), info


def build_terrain_chunks(mesh_heights: Sequence[float], mesh_normals: Sequence[Tuple[float, float, float]],
                         ao_grid: Sequence[float]) -> Tuple[bytes, Dict[str, Any]]:
    """Chunked 1.28 m terrain mesh (4x5 x 64 m chunks) with corridor holes."""
    hole = [[False] * (MESH_NX - 1) for _ in range(MESH_NZ - 1)]
    cells_total = 0
    for j in range(MESH_NZ - 1):
        z0 = Z_MIN + j * MESH_CELL
        for i in range(MESH_NX - 1):
            x0 = X_MIN + i * MESH_CELL
            if cell_in_cut(x0, z0, MESH_CELL):
                hole[j][i] = True
            else:
                cells_total += 1
    # build per-chunk meshes
    chunks: List[Dict[str, Any]] = []
    total_tris = 0
    for cz in range(CHUNK_Z):
        z_lo = Z_MIN + cz * CHUNK_SIZE
        z_hi = z_lo + CHUNK_SIZE
        for cx in range(CHUNK_X):
            x_lo = X_MIN + cx * CHUNK_SIZE
            x_hi = x_lo + CHUNK_SIZE
            i0 = int(round((x_lo - X_MIN) / MESH_CELL))
            i1 = int(round((x_hi - X_MIN) / MESH_CELL))
            j0 = int(round((z_lo - Z_MIN) / MESH_CELL))
            j1 = int(round((z_hi - Z_MIN) / MESH_CELL))
            local_map: Dict[Tuple[int, int], int] = {}
            verts: List[Tuple[float, float, float]] = []
            nrms: List[Tuple[float, float, float]] = []
            cols: List[Tuple[float, float, float, float]] = []
            idx: List[int] = []

            def vid(g_i: int, g_j: int) -> int:
                key = (g_i, g_j)
                v = local_map.get(key)
                if v is None:
                    v = len(verts)
                    local_map[key] = v
                    x = X_MIN + g_i * MESH_CELL
                    z = Z_MIN + g_j * MESH_CELL
                    verts.append((x, mesh_heights[g_j * MESH_NX + g_i], z))
                    nrms.append(mesh_normals[g_j * MESH_NX + g_i])
                    a = ao_grid[g_j * MESH_NX + g_i]
                    cols.append((a, 1.0, 1.0, 1.0))
                return v

            for j in range(j0, j1):
                for i in range(i0, i1):
                    if hole[j][i]:
                        continue
                    v00 = vid(i, j)
                    v10 = vid(i + 1, j)
                    v01 = vid(i, j + 1)
                    v11 = vid(i + 1, j + 1)
                    idx.extend((v00, v10, v01, v10, v11, v01))
            tris = len(idx) // 3
            total_tris += tris
            chunks.append({
                "ix": cx, "iz": cz, "x_min": x_lo, "z_min": z_lo, "x_max": x_hi, "z_max": z_hi,
                "verts": verts, "normals": nrms, "colors": cols, "indices": idx, "tris": tris,
            })
    # pack container JPT1
    out = bytearray()
    out.extend(b"JPT1")
    out.extend(struct.pack("<II", len(chunks), total_tris))
    for ch in chunks:
        verts = ch["verts"]
        nrms = ch["normals"]
        cols = ch["colors"]
        idx = ch["indices"]
        out.extend(struct.pack("<hhII", ch["ix"], ch["iz"], len(verts), len(idx)))
        for x, y, z in verts:
            out.extend(struct.pack("<fff", x, y, z))
        for nx, ny, nz in nrms:
            out.extend(struct.pack("<fff", nx, ny, nz))
        for r, g, b, a in cols:
            out.extend(struct.pack("<ffff", r, g, b, a))
        out.extend(struct.pack(f"<{len(idx)}I", *idx))
    info = {"terrain_tris": total_tris, "terrain_chunks": len(chunks), "terrain_cells": cells_total}
    return bytes(out), info


def build_shadow_proxy(hq: Sequence[float]) -> Tuple[bytes, Dict[str, Any]]:
    """3.2 m reduced-LOD shadow-only terrain proxy, corridor excluded (strip casts)."""
    nx, nz = SHADOW_NX, SHADOW_NZ
    heights = [0.0] * (nx * nz)
    for j in range(nz):
        z = Z_MIN + j * SHADOW_CELL
        for i in range(nx):
            x = X_MIN + i * SHADOW_CELL
            heights[j * nx + i] = bilinear_from_list(hq, x, z)
    normals = _central_normals_grid(heights, nx, nz, SHADOW_CELL, X_MIN, Z_MIN)
    sp = spec()
    verts: List[Tuple[float, float, float]] = []
    nrms: List[Tuple[float, float, float]] = []
    cols: List[Tuple[float, float, float, float]] = []
    idx: List[int] = []
    for j in range(nz - 1):
        z0 = Z_MIN + j * SHADOW_CELL
        for i in range(nx - 1):
            x0 = X_MIN + i * SHADOW_CELL
            cxm, czm = x0 + SHADOW_CELL * 0.5, z0 + SHADOW_CELL * 0.5
            if corridor_sample(sp, cxm, czm).dist < 2.0:
                continue
            v00 = j * nx + i
            v10 = v00 + 1
            v01 = (j + 1) * nx + i
            v11 = v01 + 1
            idx.extend((v00, v10, v01, v10, v11, v01))
    for j in range(nz):
        z = Z_MIN + j * SHADOW_CELL
        for i in range(nx):
            verts.append((X_MIN + i * SHADOW_CELL, heights[j * nx + i], z))
            nrms.append(normals[j * nx + i])
            cols.append((1.0, 1.0, 1.0, 1.0))
    return pack_mesh(verts, nrms, cols, idx), {"shadow_proxy_tris": len(idx) // 3, "shadow_proxy_verts": len(verts)}


def build_apron(hq: Sequence[float]) -> Tuple[bytes, Dict[str, Any]]:
    """16 m coarse outer apron ring with 16 m boundary tuck under the pocket."""
    step = APRON_STEP
    ex, ez = APRON_X, APRON_Z
    nx = int(round(2 * ex / step)) + 1
    nz = int(round(2 * ez / step)) + 1
    tuck = 0.45

    def coord_x(i: int) -> float:
        return -ex + i * step

    def coord_z(j: int) -> float:
        return -ez + j * step

    def apron_height(x: float, z: float) -> float:
        cx = clamp(x, X_MIN, X_MAX)
        cz = clamp(z, Z_MIN, Z_MAX)
        edge = bilinear_from_list(hq, cx, cz) - tuck
        dx_out = (X_MIN - x) if x < X_MIN else ((x - X_MAX) if x > X_MAX else -1.0)
        dz_out = (Z_MIN - z) if z < Z_MIN else ((z - Z_MAX) if z > Z_MAX else -1.0)
        bd = max(dx_out, dz_out)
        if bd <= 0.0:
            return edge
        far = base_spur(x, z) + 0.35 * micro_sym(x, z) + 1.30 * fbm(x * 0.018, z * 0.018, 3, SEED + 91)
        t = smoothstep(0.0, 44.0, bd)
        return lerp(edge, far, t)

    grid = [0.0] * (nx * nz)
    for j in range(nz):
        z = coord_z(j)
        for i in range(nx):
            grid[j * nx + i] = apron_height(coord_x(i), z)
    normals = _central_normals_grid(grid, nx, nz, step, -ex, -ez)
    verts: List[Tuple[float, float, float]] = []
    nrms: List[Tuple[float, float, float]] = []
    cols: List[Tuple[float, float, float, float]] = []
    vmap: Dict[Tuple[int, int], int] = {}
    idx: List[int] = []

    def skipped(i: int, j: int) -> bool:
        x0, x1 = coord_x(i), coord_x(i + 1)
        z0, z1 = coord_z(j), coord_z(j + 1)
        return x0 >= X_MIN + step and x1 <= X_MAX - step and z0 >= Z_MIN + step and z1 <= Z_MAX - step

    for j in range(nz - 1):
        for i in range(nx - 1):
            if skipped(i, j):
                continue
            for (ii, jj) in ((i, j), (i + 1, j), (i, j + 1), (i + 1, j + 1)):
                if (ii, jj) not in vmap:
                    vmap[(ii, jj)] = len(verts)
                    verts.append((coord_x(ii), grid[jj * nx + ii], coord_z(jj)))
                    nrms.append(normals[jj * nx + ii])
                    cols.append((1.0, 1.0, 1.0, 1.0))
            v00 = vmap[(i, j)]
            v10 = vmap[(i + 1, j)]
            v01 = vmap[(i, j + 1)]
            v11 = vmap[(i + 1, j + 1)]
            idx.extend((v00, v10, v01, v10, v11, v01))
    return pack_mesh(verts, nrms, cols, idx), {"apron_tris": len(idx) // 3, "apron_verts": len(verts)}


def build_water(hq: Sequence[float]) -> Tuple[bytes, Dict[str, Any]]:
    sp = spec()
    vertices: List[float] = []
    indices: List[int] = []
    area_total = 0.0
    bodies_info: List[Dict[str, Any]] = []
    for wb in sp.water_bodies:
        res = wb.grid
        rx, rz = wb.rx, wb.rz
        cx, cz = wb.cx, wb.cz
        nx = max(2, int(math.ceil(2.0 * rx / res)))
        nz = max(2, int(math.ceil(2.0 * rz / res)))
        x0 = cx - nx * res * 0.5
        z0 = cz - nz * res * 0.5
        level = wb.level
        corner_under = [[False] * (nx + 1) for _ in range(nz + 1)]
        for jz in range(nz + 1):
            z = z0 + jz * res
            for ix in range(nx + 1):
                x = x0 + ix * res
                ell = 1.0
                if wb.kind != "sump":
                    ell = ((x - cx) / (rx + 1e-6)) ** 2 + ((z - cz) / (rz + 1e-6)) ** 2
                if ell > 1.0:
                    corner_under[jz][ix] = False
                    continue
                hf = bilinear_from_list(hq, clamp(x, X_MIN, X_MAX), clamp(z, Z_MIN, Z_MAX))
                corner_under[jz][ix] = hf < level + 0.05
        cell_under = [[False] * nx for _ in range(nz)]
        used = [[False] * (nx + 1) for _ in range(nz + 1)]
        area = 0.0
        for jz in range(nz):
            for ix in range(nx):
                under = corner_under[jz][ix] or corner_under[jz][ix + 1] or corner_under[jz + 1][ix] or corner_under[jz + 1][ix + 1]
                if under:
                    cell_under[jz][ix] = True
                    used[jz][ix] = used[jz][ix + 1] = used[jz + 1][ix] = used[jz + 1][ix + 1] = True
                    area += res * res
        if area <= 0.0:
            continue
        base_index = len(vertices) // 3
        imap: Dict[Tuple[int, int], int] = {}
        for jz in range(nz + 1):
            for ix in range(nx + 1):
                if used[jz][ix]:
                    x = x0 + ix * res
                    z = z0 + jz * res
                    imap[(ix, jz)] = base_index + len(imap)
                    vertices.extend((x, level, z))
        for jz in range(nz):
            for ix in range(nx):
                if not cell_under[jz][ix]:
                    continue
                a = imap[(ix, jz)]
                b = imap[(ix, jz + 1)]
                c = imap[(ix + 1, jz)]
                d = imap[(ix + 1, jz + 1)]
                indices.extend((a, c, b, b, c, d))
        area_total += area
        bodies_info.append({"kind": wb.kind, "cx": round(cx, 3), "cz": round(cz, 3), "level": round(level, 4), "rx": round(rx, 3), "rz": round(rz, 3), "area_m2": round(area, 2)})
    vcount = len(vertices) // 3
    header = b"JTW1" + struct.pack("<II", vcount, len(indices))
    pos = bytearray()
    nor = bytearray()
    for k in range(vcount):
        pos.extend(struct.pack("<fff", vertices[k * 3], vertices[k * 3 + 1], vertices[k * 3 + 2]))
        nor.extend(struct.pack("<fff", 0.0, 1.0, 0.0))
    idx = struct.pack(f"<{len(indices)}I", *indices) if indices else b""
    info = {"water_tris": len(indices) // 3, "water_area_m2": round(area_total, 2), "bodies": bodies_info}
    return header + bytes(pos) + bytes(nor) + idx, info


def build_splat(hq: Sequence[float]) -> Tuple[bytes, bytes, Dict[str, float], Dict[str, Any]]:
    """512x640 RGBA8 control maps at 0.5 m/px using the shared 8-layer shader."""
    sp = spec()
    w, h = SPLAT_W, SPLAT_H
    n_px = w * h
    px_size = SIZE_X / w  # 0.5 m (z uses 320/640 = 0.5)
    pz_size = SIZE_Z / h
    hero = bytearray(n_px * 4)
    extra = bytearray(n_px * 4)
    stats = {"mud": 0.0, "clay": 0.0, "earth": 0.0, "grass": 0.0, "scorch": 0.0, "gravel": 0.0, "rubble": 0.0, "subsoil": 0.0, "wet": 0.0}
    # precompute crater masks at splat resolution (only craters with fill or large)
    bowl = [0.0] * n_px
    rim = [0.0] * n_px
    apron = [0.0] * n_px
    scorch_c = [0.0] * n_px
    chalk_c = [0.0] * n_px
    for c in sp.craters:
        reach = c.radius * 2.7
        ix0 = max(0, int(math.floor((c.cx - reach - X_MIN) / px_size)))
        ix1 = min(w - 1, int(math.ceil((c.cx + reach - X_MIN) / px_size)))
        iz0 = max(0, int(math.floor((c.cz - reach - Z_MIN) / pz_size)))
        iz1 = min(h - 1, int(math.ceil((c.cz + reach - Z_MIN) / pz_size)))
        for pz in range(iz0, iz1 + 1):
            z = Z_MIN + (pz + 0.5) * pz_size
            dz = z - c.cz
            for px in range(ix0, ix1 + 1):
                x = X_MIN + (px + 0.5) * px_size
                dx = x - c.cx
                rr = math.hypot(dx, dz)
                if rr > reach:
                    continue
                theta = math.atan2(dz, dx)
                shape = bt._crater_shape(theta, c)  # type: ignore[arg-type]
                re = rr / (c.radius * shape)
                idx = pz * w + px
                if re < 1.05:
                    b = clamp(1.0 - re * re, 0.0, 1.0)
                    if b > bowl[idx]:
                        bowl[idx] = b
                if 0.70 < re < 1.36:
                    rim_ang = clamp(0.68 + 0.32 * bt._crater_rim_angle(theta, c), 0.35, 1.25)  # type: ignore[arg-type]
                    rv = math.sin(math.pi * clamp((re - 0.70) / 0.66, 0.0, 1.0)) * rim_ang
                    if rv > rim[idx]:
                        rim[idx] = rv
                    if c.chalk > 0.0 and rv * c.chalk > chalk_c[idx]:
                        chalk_c[idx] = rv * c.chalk
                if 1.20 < re < 2.70:
                    av = clamp(1.0 - (re - 1.20) / 1.50, 0.0, 1.0)
                    av = av * av * (3.0 - 2.0 * av)
                    if av > apron[idx]:
                        apron[idx] = av
                    if c.chalk > 0.0 and av * c.chalk * 0.75 > chalk_c[idx]:
                        chalk_c[idx] = av * c.chalk * 0.75
                if c.scorch > 0.0 and re < 2.3:
                    sv = 1.0 - smoothstep(0.55, 2.2, re)
                    sv *= c.scorch
                    if sv > scorch_c[idx]:
                        scorch_c[idx] = sv
    # ruin / landmark paint patches
    ruin_patches = [
        (90.0, 1.5, 8.5, 6.5, 0.20),     # farm
        (-104.0, -151.0, 9.5, 7.0, -0.14),  # mill
        (-50.0, -95.0, 6.0, 4.5, 0.35),  # pillbox emplacement
        (50.0, 95.0, 6.0, 4.5, 0.35),    # mirrored concrete emplacement
        (80.0, -45.0, 6.0, 5.0, 0.0),    # graveyard plot
    ]
    wire_specs = [
        (60.0, 30.0, 95.0, 58.0, 65.0),
        (60.0, -95.0, -30.0, 58.0, 65.0),
        (-60.0, -95.0, -30.0, -65.0, -58.0),
        (-60.0, 30.0, 95.0, -65.0, -58.0),
    ]
    for pz in range(h):
        z = Z_MIN + (pz + 0.5) * pz_size
        for px in range(w):
            x = X_MIN + (px + 0.5) * px_size
            idx = pz * w + px
            cs = corridor_sample(sp, x, z)
            n1 = value_noise(x * 0.085 + 1.3, z * 0.085 - 2.1, SEED + 201)
            n2 = value_noise(x * 0.21 - 4.7, z * 0.21 + 0.9, SEED + 202)
            n3 = value_noise(x * 0.47 + 9.1, z * 0.47 + 3.3, SEED + 203)
            n4 = value_noise(x * 1.35, z * 1.35, SEED + 204)
            ncomp = n1 * 0.55 + n2 * 0.30 + n3 * 0.15
            b = bowl[idx]
            r_ = rim[idx]
            a_ = apron[idx]
            ch = chalk_c[idx]
            sk = scorch_c[idx]
            nml = 1.0 - smoothstep(56.0, 76.0, abs(z) + (ncomp - 0.5) * 6.0)
            rear = smoothstep(100.0, 140.0, abs(z))
            # background weights
            earth = 0.10 + 0.10 * rear + nml * (0.36 + 0.22 * n2) + a_ * 0.55 + r_ * 0.42 + ch * 0.18
            mud = 0.06 + nml * (0.26 + 0.24 * n3) + b * 0.72 + a_ * 0.14
            clay = 0.04 + ch * 0.26 + r_ * 0.06 + b * 0.02
            grass = (1.0 - nml) * (0.18 + 0.34 * rear) * (0.28 + 0.72 * smoothstep(0.40, 0.68, ncomp * 0.70 + n4 * 0.30))
            grass += nml * 0.07 * smoothstep(0.60, 0.86, n2 * 0.6 + n4 * 0.4)
            grass = max(0.0, grass - 0.28 * a_ - 0.30 * b)
            # wire belt churn
            wire_w = 0.0
            for (wz0, wx0, wx1, zlo, zhi) in wire_specs:
                if wx0 <= x <= wx1 and min(zlo, zhi) - 2.0 <= z <= max(zlo, zhi) + 2.0:
                    zc = 0.5 * (zlo + zhi)
                    dzc = abs(z - zc)
                    if dzc < 4.5:
                        wire_w = max(wire_w, 1.0 - smoothstep(2.2, 4.5, dzc))
            if wire_w > 0.0:
                mud += wire_w * 0.18 * (0.5 + 0.5 * n3)
                earth += wire_w * 0.10
                grass *= 1.0 - 0.7 * wire_w
            # rubble patches near ruins / graveyard / cellars
            rubble_raw = 0.0
            for rx, rz, rw, rh, ang in ruin_patches:
                ca, sa = math.cos(ang), math.sin(ang)
                lx = ((x - rx) * ca + (z - rz) * sa) / rw
                lz = (-(x - rx) * sa + (z - rz) * ca) / rh
                q = math.sqrt(lx * lx + lz * lz) + (n4 - 0.5) * 0.45
                rubble_raw = max(rubble_raw, 1.0 - smoothstep(0.55, 1.05, q))
            # road gravel / mud
            road_d, road_f, road_lat = road_eval(x, z)
            gravel_raw = 0.0
            if road_f > 0.02:
                gravel_raw = road_f * (0.62 + 0.22 * n3)
                mud = max(mud, road_f * 0.30)
                grass *= 1.0 - 0.8 * road_f
            # trench corridor override
            tw = 0.0
            if cs.dist < 3.3 and cs.cut < 0.0:
                tw = 1.0 - smoothstep(2.6, 3.3, cs.dist)
                if cs.zone == 1:
                    tm, tc, te, tg = 0.86, 0.07, 0.07, 0.0
                elif cs.zone == 2:
                    depth = clamp(-cs.cut / 2.3, 0.0, 1.0)
                    tm, tc, te, tg = lerp(0.46, 0.78, depth), lerp(0.32, 0.14, depth), lerp(0.28, 0.18, depth), 0.0
                else:
                    tm, tc, te, tg = 0.30, 0.12, 0.46, 0.05
            elif cs.spoil > 0.02:
                tw = clamp(cs.spoil * 5.0, 0.0, 1.0) * (1.0 - smoothstep(2.8, 3.3, cs.dist))
                tm = 0.30 - 0.05 * smoothstep(0.42, 0.80, n2 + 0.25 * n3)
                tc = 0.11 + 0.10 * smoothstep(0.42, 0.80, n2 + 0.25 * n3)
                te = 0.58 - 0.08 * smoothstep(0.42, 0.80, n2 + 0.25 * n3)
                tg = 0.02 + 0.04 * (1.0 - smoothstep(0.42, 0.80, n2 + 0.25 * n3))
            else:
                tm = tc = te = tg = 0.0
            if tw > 0.0:
                tot0 = max(earth + mud + clay + grass, 1e-6)
                earth, mud, clay, grass = earth / tot0, mud / tot0, clay / tot0, grass / tot0
                earth = lerp(earth, te, tw)
                mud = lerp(mud, tm, tw)
                clay = lerp(clay, tc, tw)
                grass = lerp(grass, tg, tw)
            # road re-apply gravel after corridor (road never touches corridors)
            earth *= 0.86 + 0.28 * n4
            mud *= 0.86 + 0.28 * n3
            clay *= 0.86 + 0.28 * n4
            grass *= 0.80 + 0.36 * n2
            earth = max(0.0, earth)
            mud = max(0.0, mud)
            clay = max(0.0, clay)
            grass = max(0.0, grass)
            tot = earth + mud + clay + grass
            if tot < 1e-6:
                earth, tot = 1.0, 1.0
            mud_w, clay_w, earth_w, grass_w = mud / tot, clay / tot, earth / tot, grass / tot
            # secondary layers
            rim_scatter = (r_ * 0.70 + a_ * 0.40) * smoothstep(0.52, 0.84, n4 * 0.55 + n3 * 0.45)
            gravel_raw = max(gravel_raw, rim_scatter * 0.60)
            if road_f <= 0.02 and cs.spoil > 0.05 and n4 > 0.62:
                gravel_raw = max(gravel_raw, 0.22 * cs.spoil)
            subsoil_raw = clamp(ch * 0.30 * (0.5 + 0.5 * n2) + a_ * 0.24 * (1.0 if n1 > 0.45 else 0.0) + (clamp(cs.spoil, 0, 1) * 0.10), 0.0, 0.85)
            subsoil_raw *= 0.55 + 0.45 * n2
            scorch_raw = clamp(sk * 0.80 + (0.36 * smoothstep(0.62, 0.82, n1) * smoothstep(0.15, 0.55, nml) if (b > 0.05 or a_ > 0.2) else 0.0), 0.0, 0.85)
            if cs.cut < -0.1:
                scorch_raw *= 0.25
            gravel_raw = clamp(gravel_raw * 0.82, 0.0, 0.85)
            rubble_raw = clamp(rubble_raw * 0.84, 0.0, 0.85)
            sec_sum = gravel_raw + rubble_raw + subsoil_raw + scorch_raw
            if sec_sum > 0.88:
                k = 0.88 / sec_sum
                gravel_raw *= k
                rubble_raw *= k
                subsoil_raw *= k
                scorch_raw *= k
            # wetness
            wet = 0.18 + 0.18 * n3 + 0.28 * nml * (mud_w + 0.4 * earth_w)
            if tw > 0.0 and cs.zone == 1:
                wet = max(wet, 0.86)
            elif tw > 0.0 and cs.zone == 2:
                wet = max(wet, 0.50 + 0.22 * n3 + 0.06 * n4)
            wet += 0.55 * b
            wet += 0.35 * road_f * (0.5 + 0.5 * n3)
            # near water (basin ellipse + water craters)
            bx_w, bz_w = BASIN_CENTER
            qb = math.hypot((x - bx_w) / 23.0, (z - bz_w) / 18.0)
            near_water = 1.0 - smoothstep(0.62, 1.05, qb) if qb < 1.05 else 0.0
            if near_water > 0.0:
                wet += 0.45 * near_water
            wet = clamp(wet, 0.0, 1.0)
            o = idx * 4
            hero[o] = int(clamp(round(mud_w * 255.0), 0, 255))
            hero[o + 1] = int(clamp(round(clay_w * 255.0), 0, 255))
            hero[o + 2] = int(clamp(round(earth_w * 255.0), 0, 255))
            hero[o + 3] = int(clamp(round(wet * 255.0), 0, 255))
            extra[o] = int(clamp(round(scorch_raw * 255.0), 0, 255))
            extra[o + 1] = int(clamp(round(gravel_raw * 255.0), 0, 255))
            extra[o + 2] = int(clamp(round(rubble_raw * 255.0), 0, 255))
            extra[o + 3] = int(clamp(round(subsoil_raw * 255.0), 0, 255))
            stats["mud"] += mud_w
            stats["clay"] += clay_w
            stats["earth"] += earth_w
            stats["grass"] += grass_w
            stats["scorch"] += scorch_raw
            stats["gravel"] += gravel_raw
            stats["rubble"] += rubble_raw
            stats["subsoil"] += subsoil_raw
            stats["wet"] += wet
    inv = 1.0 / n_px
    for k in stats:
        stats[k] = round(stats[k] * inv, 4)
    return bytes(hero), bytes(extra), stats, {"splat_w": w, "splat_h": h, "splat_px_size_m": round(px_size, 4)}


# ---------------------------------------------------------------------------
# Runtime-parity field sampler (exact rendered triangle mesh parity)
# ---------------------------------------------------------------------------

class Field:
    """Sampler over the compiled heightfield, terrain mesh grid and strip mesh.

    `height_at`      bilinear 16-bit heightfield (0.5 m)
    `terrain_height` exact triangulation of the 1.28 m terrain render grid
    `strip_height`   exact max triangle height of the committed strip mesh
    `ground_height`  strip if present else terrain mesh (the rendered surface)
    """

    def __init__(self, height16: bytes, strip_mesh: Optional[bytes] = None,
                 mesh_nx: int = MESH_NX, mesh_nz: int = MESH_NZ, mesh_cell: float = MESH_CELL) -> None:
        if len(height16) != NX * NZ * 2:
            raise ValueError(f"heightfield size {len(height16)} != {NX * NZ * 2}")
        self.height16 = bytes(height16)
        self.q = struct.unpack(f"<{NX * NZ}H", self.height16)
        self.hq = [dequantize_height(v) for v in self.q]
        self.mesh_nx = mesh_nx
        self.mesh_nz = mesh_nz
        self.mesh_cell = mesh_cell
        self.mesh_heights = mesh_grid_heights(self.hq)
        self.strip_tris: List[Tuple[Tuple[float, float, float], Tuple[float, float, float], Tuple[float, float, float]]] = []
        self.strip_buckets: Dict[Tuple[int, int], List[int]] = {}
        if strip_mesh:
            self._load_strip(strip_mesh)

    def _load_strip(self, data: bytes) -> None:
        if data[:4] != b"JTM1":
            raise ValueError("strip mesh bad magic")
        vcount, icount = struct.unpack_from("<II", data, 4)
        offset = 12
        pos_f = struct.unpack_from(f"<{vcount * 3}f", data, offset)
        offset += vcount * 12
        offset += vcount * 12  # normals
        offset += vcount * 16  # colors
        idx = struct.unpack_from(f"<{icount}I", data, offset)
        pos = [(pos_f[i * 3], pos_f[i * 3 + 1], pos_f[i * 3 + 2]) for i in range(vcount)]
        for t in range(icount // 3):
            a = pos[idx[t * 3]]
            b = pos[idx[t * 3 + 1]]
            c = pos[idx[t * 3 + 2]]
            ti = len(self.strip_tris)
            self.strip_tris.append((a, b, c))
            minx = int(math.floor(min(a[0], b[0], c[0]) - 0.001))
            maxx = int(math.floor(max(a[0], b[0], c[0]) + 0.001))
            minz = int(math.floor(min(a[2], b[2], c[2]) - 0.001))
            maxz = int(math.floor(max(a[2], b[2], c[2]) + 0.001))
            for cx in range(minx, maxx + 1):
                for cz in range(minz, maxz + 1):
                    self.strip_buckets.setdefault((cx, cz), []).append(ti)

    def height_bilinear(self, x: float, z: float) -> float:
        return bilinear_from_list(self.hq, x, z)

    def terrain_height(self, x: float, z: float) -> float:
        return mesh_triangle_height(self.mesh_heights, x, z)

    def strip_height(self, x: float, z: float) -> float:
        if not self.strip_buckets:
            return float("nan")
        bucket = self.strip_buckets.get((int(math.floor(x)), int(math.floor(z))))
        if not bucket:
            return float("nan")
        best = -1e18
        found = False
        for ti in bucket:
            a, b, c = self.strip_tris[ti]
            det = (b[2] - c[2]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[2] - c[2])
            if abs(det) < 1e-12:
                continue
            u = ((b[2] - c[2]) * (x - c[0]) + (c[0] - b[0]) * (z - c[2])) / det
            v = ((c[2] - a[2]) * (x - c[0]) + (a[0] - c[0]) * (z - c[2])) / det
            w = 1.0 - u - v
            if u < -1e-4 or v < -1e-4 or w < -1e-4:
                continue
            y = u * a[1] + v * b[1] + w * c[1]
            if not found or y > best:
                best = y
                found = True
        return best if found else float("nan")

    def ground_height(self, x: float, z: float) -> float:
        s = self.strip_height(x, z)
        if s == s:  # NaN check
            return s
        return self.terrain_height(x, z)

    def ground_source(self, x: float, z: float) -> str:
        s = self.strip_height(x, z)
        return "strip" if s == s else "terrain"

    def normal_at(self, x: float, z: float, eps: float = 0.18) -> Tuple[float, float, float]:
        hx1 = self.ground_height(x + eps, z)
        hx0 = self.ground_height(x - eps, z)
        hz1 = self.ground_height(x, z + eps)
        hz0 = self.ground_height(x, z - eps)
        dx = (hx1 - hx0) / (2.0 * eps)
        dz = (hz1 - hz0) / (2.0 * eps)
        inv = 1.0 / math.sqrt(dx * dx + 1.0 + dz * dz)
        return -dx * inv, inv, -dz * inv

    def slope_deg(self, x: float, z: float, eps: float = 0.18) -> float:
        n = self.normal_at(x, z, eps)
        return math.degrees(math.acos(clamp(n[1], -1.0, 1.0)))


# ---------------------------------------------------------------------------
# Fixtures
# ---------------------------------------------------------------------------

def build_fixtures(field: Field, extra_points: Sequence[Tuple[float, float]] = ()) -> Dict[str, Any]:
    points: List[Tuple[float, float, str]] = []
    # deterministic lattice in playable area + NML detail
    for jz in range(8, NZ, 41):
        for ix in range(8, NX, 37):
            points.append((X_MIN + ix * CELL, Z_MIN + jz * CELL, "lattice"))
    # deterministic pseudo-random samples
    state = SEED * 2654435761 + 7
    for k in range(90):
        state = (state * 1103515245 + 12345) & 0x7FFFFFFF
        x = X_MIN + 4.0 + ((state >> 8) % 10000 / 10000.0) * (SIZE_X - 8.0)
        state = (state * 1103515245 + 12345) & 0x7FFFFFFF
        z = Z_MIN + 4.0 + ((state >> 8) % 10000 / 10000.0) * (SIZE_Z - 8.0)
        points.append((round(x, 3), round(z, 3), "random"))
    # trench centreline samples (covers strip triangles) and mirror pairs
    sp = spec()
    for pl in sp.polylines:
        if pl.family == "front" and pl.side == SIDE_BRITISH:
            lens = polyline_lengths(pl.points)
            total = lens[-1]
            for frac in (0.02, 0.11, 0.23, 0.37, 0.52, 0.66, 0.79, 0.91):
                x, z = point_on_polyline(pl.points, lens, total * frac)
                points.append((round(x, 3), round(z, 3), "front_center"))
                points.append((round(-x, 3), round(-z, 3), "front_center_mirror"))
    for name, (x, z) in [
        ("road_center", (0.0, 0.0)), ("road_mid", (2.0, 34.0)), ("basin", BASIN_CENTER),
        ("basin_shore", (-58.0, -22.0)), ("farm", (90.0, 1.5)), ("mill", (-104.0, -151.0)),
        ("pillbox", (-50.0, -95.0)), ("wire_gap", (58.0, 60.0)), ("sap_head", (15.0, 55.0)),
    ]:
        points.append((x, z, name))
    for x, z in extra_points:
        points.append((x, z, "anchor"))
    samples = []
    seen = set()
    for x, z, kind in points:
        key = (round(x, 4), round(z, 4))
        if key in seen:
            continue
        seen.add(key)
        sh = field.strip_height(x, z)
        samples.append({
            "x": round(x, 4),
            "z": round(z, 4),
            "kind": kind,
            "height": round(field.height_bilinear(x, z), 5),
            "terrain": round(field.terrain_height(x, z), 5),
            "strip": None if sh != sh else round(sh, 5),
            "ground": round(field.ground_height(x, z), 5),
            "slope_deg": round(field.slope_deg(x, z), 3),
        })
    return {
        "schema": "janus-ww1-pocket-fixtures-v1",
        "bounds": {"x_min": X_MIN, "x_max": X_MAX, "z_min": Z_MIN, "z_max": Z_MAX},
        "height_cell_m": CELL,
        "mesh_cell_m": MESH_CELL,
        "mesh_nx": MESH_NX,
        "mesh_nz": MESH_NZ,
        "height_min_m": MIN_H,
        "height_max_m": MAX_H,
        "samples": samples,
    }
