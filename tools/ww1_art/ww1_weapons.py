"""Geometry definitions for the WW1 Gate 1 hero weapons.

Each builder returns a dict:
    nodes:   ordered dict of part name -> NodeBuilder (pivot + world-space mesh)
    sockets: dict of socket name -> (x, y, z) Blender world position
    meta:    dimensions, reference notes, LOD targets, texture size
Blender space: +X right, +Y toward muzzle, +Z up, units metres, bore axis z=0
at the trigger (y=0).
"""

from __future__ import annotations

import math
from collections import OrderedDict

from mathutils import Matrix, Vector

from ww1_geom import NodeBuilder, catmull_rom, squircle_points

DEG = math.pi / 180.0


def _xy_squircle(cx, cy, half_w, half_l, power=4.0, segments=24):
    pts = []
    exp = 2.0 / power
    for i in range(segments):
        a = 2.0 * math.pi * i / segments
        ca, sa = math.cos(a), math.sin(a)
        x = cx + half_w * math.copysign(abs(ca) ** exp, ca)
        y = cy + half_l * math.copysign(abs(sa) ** exp, sa)
        pts.append((x, y))
    return pts


def _stock_loft(builder, mat, rows, segments=28, scale_top=None, scale_bot=None):
    sections = []
    for row in rows:
        y, top, bot, width, power = row
        sections.append((y, squircle_points(width, top, bot, power=power, segments=segments)))
    builder.add_loft_y(mat, sections)


def _end_taper_rows(rows, taper=0.006, shrink=0.04):
    """Add slightly inset rows at both ends so lofts get soft/chamfered ends."""
    y0, top0, bot0, w0, p0 = rows[0]
    y1, top1, bot1, w1, p1 = rows[-1]
    mid0 = (top0 + bot0) * 0.5
    mid1 = (top1 + bot1) * 0.5
    first = (y0 - 0.0002, mid0 + (top0 - mid0) * (1 - shrink), mid0 + (bot0 - mid0) * (1 - shrink), w0 * (1 - shrink), p0)
    last = (y1 + 0.0002, mid1 + (top1 - mid1) * (1 - shrink), mid1 + (bot1 - mid1) * (1 - shrink), w1 * (1 - shrink), p1)
    return [first] + list(rows) + [last]


def _refine_rows(rows, subdiv=2):
    """Catmull-Rom subdivide numeric lofts rows (y, top, bot, width, power) for smoother forms."""
    if subdiv <= 1:
        return list(rows)
    cols = list(zip(*rows))
    out_cols = []
    for col in cols:
        pts = list(col)
        ext = [pts[0] + (pts[0] - pts[1])] + pts + [pts[-1] + (pts[-1] - pts[-2])]
        vals = []
        for i in range(1, len(ext) - 2):
            p0, p1, p2, p3 = ext[i - 1], ext[i], ext[i + 1], ext[i + 2]
            for s in range(subdiv):
                t = s / subdiv
                t2, t3 = t * t, t * t * t
                vals.append(0.5 * (2 * p1 + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3))
        vals.append(pts[-1])
        out_cols.append(vals)
    return list(zip(*out_cols))


def _ribbon_path(points, samples=6):
    return catmull_rom(points, samples)


def _buttplate(builder, butt_row, y_face, trap_z, tang_end_y, tang_top_func=None):
    """Steel buttplate with trapdoor boss, screws and comb tang."""
    _, top, bot, width, power = butt_row
    mid = (top + bot) * 0.5
    h = top - bot
    plate_w = width + 0.004
    plate_top = top + 0.003
    plate_bot = bot - 0.004
    sections = [
        (y_face - 0.0075, squircle_points(plate_w * 0.94, mid + (plate_top - mid) * 0.97, mid + (plate_bot - mid) * 0.97, power, 26)),
        (y_face - 0.0060, squircle_points(plate_w, plate_top, plate_bot, power, 26)),
        (y_face + 0.0040, squircle_points(plate_w, plate_top, plate_bot, power, 26)),
    ]
    builder.add_loft_y("dark_steel", sections)
    # trapdoor boss
    builder.add_cyl("dark_steel", (0, y_face - 0.0072, trap_z), (0, y_face - 0.0102, trap_z), 0.0135, 0.0118, segs=20, bevel=0.0008)
    builder.add_screw("dark_steel", (0, y_face - 0.0101, trap_z), (0, -1, 0), 0.0042, height=0.0018, slot_rot=0.5)
    # two retaining screws
    builder.add_screw("dark_steel", (0, y_face - 0.0066, top - h * 0.16), (0, -1, 0), 0.0042, height=0.0020, slot_rot=1.1)
    builder.add_screw("dark_steel", (0, y_face - 0.0066, bot + h * 0.16), (0, -1, 0), 0.0042, height=0.0020, slot_rot=0.2)
    # tang over the comb
    if tang_top_func is not None:
        pts = []
        y = y_face + 0.002
        while y < tang_end_y:
            pts.append((y, tang_top_func(y) + 0.0012))
            y += 0.012
        pts.append((tang_end_y, tang_top_func(tang_end_y) + 0.0012))
        sections = []
        for y, z in pts:
            t = (y - y_face) / max(tang_end_y - y_face, 1e-6)
            w = 0.018 * (1.0 - 0.45 * t)
            sections.append((y, squircle_points(w, z + 0.0022, z - 0.0020, 3.5, 14)))
        builder.add_loft_y("dark_steel", sections)


def _sling_swivel(builder, center, ring_r=0.0105, minor_r=0.0022, axis=(1, 0, 0), base_axis=(0, 0, -1), base_len=0.008, major_segs=18, minor_segs=8):
    c = Vector(center)
    base_dir = Vector(base_axis).normalized()
    builder.add_cyl("dark_steel", c - base_dir * (base_len + 0.004), c - base_dir * 0.004, 0.0042, 0.0042, segs=14, bevel=0.0008)
    builder.add_torus("dark_steel", c, axis, ring_r, minor_r, major_segs=major_segs, minor_segs=minor_segs)


def _trigger_guard(builder, path_yz, front_tang, rear_tang, width=0.012, thickness=0.0045):
    pts = [Vector((0.0, y, z)) for y, z in path_yz]
    builder.add_ribbon("dark_steel", pts, width=width, thickness=thickness, width_axis=(1, 0, 0))
    for tang in (front_tang, rear_tang):
        y, z, length = tang
        builder.add_box("dark_steel", (0, y, z), (width, length, 0.0038), bevel=0.0014, segments=2)


def _screws_row(builder, y, z, axis=(0, 0, -1), radius=0.004, height=0.002, rot=0.4):
    builder.add_screw("dark_steel", (0, y, z), axis, radius, height=height, slot_rot=rot)


def _leather_sling(builder, path_points, width, buckle_pos, keeper_ys, width_axis=(0, 0, 1), overlay=True, overlay_range=(0.18, 0.47), samples=6):
    pts = _ribbon_path(path_points, samples=samples)
    builder.add_ribbon("leather", pts, width=width, thickness=0.0032, width_axis=width_axis)
    if overlay:
        sub = [p for p in pts if overlay_range[0] <= p.y <= overlay_range[1]]
        if len(sub) >= 2:
            sub = [p + Vector((-0.0036, 0, 0)) for p in sub]
            builder.add_ribbon("leather", sub, width=width * 0.96, thickness=0.0028, width_axis=width_axis)
    for ky in keeper_ys:
        candidates = [p for p in pts if abs(p.y - ky) < 0.02]
        if not candidates:
            continue
        p = candidates[0]
        builder.add_box("leather", (p.x - 0.0008, p.y, p.z), (0.0085, 0.011, width + 0.008), bevel=0.0016, segments=2)
    if buckle_pos is not None:
        bx, by, bz = buckle_pos
        bw, bh, bt = 0.034, 0.008, 0.0045
        builder.add_box("brass", (bx, by - bw * 0.5 + 0.002, bz), (bt, 0.005, bh), bevel=0.0012, segments=2)
        builder.add_box("brass", (bx, by + bw * 0.5 - 0.002, bz), (bt, 0.005, bh), bevel=0.0012, segments=2)
        builder.add_box("brass", (bx, by, bz + bh * 0.5 - 0.002), (bt, bw, 0.005), bevel=0.0012, segments=2)
        builder.add_box("brass", (bx, by, bz - bh * 0.5 + 0.002), (bt, bw, 0.005), bevel=0.0012, segments=2)
        builder.add_cyl("brass", (bx - 0.001, by, bz - bh * 0.5), (bx - 0.001, by, bz + bh * 0.5), 0.0016, segs=10)
        builder.add_box("brass", (bx - 0.003, by - 0.006, bz), (0.002, 0.012, 0.004), bevel=0.0008, segments=1)


# ---------------------------------------------------------------------------
# SMLE No.1 MkIII
# ---------------------------------------------------------------------------

def build_smle() -> dict:
    nodes: OrderedDict[str, NodeBuilder] = OrderedDict()

    stock_rows = [
        (-0.340, -0.010, -0.128, 0.042, 2.6),
        (-0.332, -0.008, -0.127, 0.043, 2.7),
        (-0.300, -0.004, -0.122, 0.043, 2.9),
        (-0.255, 0.000, -0.112, 0.042, 3.0),
        (-0.205, 0.002, -0.098, 0.040, 3.0),
        (-0.160, 0.000, -0.082, 0.038, 3.1),
        (-0.120, -0.002, -0.066, 0.035, 3.2),
        (-0.090, -0.004, -0.054, 0.0315, 3.35),
        (-0.065, -0.003, -0.048, 0.0290, 3.55),
        (-0.044, 0.001, -0.052, 0.0298, 3.5),
        (-0.020, 0.008, -0.052, 0.0315, 3.4),
        (0.010, 0.010, -0.046, 0.033, 3.4),
        (0.040, 0.011, -0.040, 0.034, 3.5),
        (0.085, 0.012, -0.039, 0.035, 3.6),
        (0.130, 0.012, -0.038, 0.035, 3.7),
        (0.180, 0.011, -0.037, 0.035, 3.8),
        (0.225, 0.008, -0.036, 0.035, 4.0),
        (0.290, 0.004, -0.035, 0.035, 4.0),
        (0.400, 0.003, -0.033, 0.034, 4.0),
        (0.520, 0.003, -0.032, 0.033, 4.0),
        (0.650, 0.003, -0.031, 0.032, 4.0),
        (0.760, 0.003, -0.030, 0.031, 4.0),
        (0.842, 0.003, -0.029, 0.030, 4.0),
    ]

    # ---------------- Body ----------------
    body = NodeBuilder("Body", pivot=(0, 0, 0))
    _stock_loft(body, "wood", _end_taper_rows(_refine_rows(stock_rows, 3), shrink=0.03), segments=40)

    # upper handguard + steel end caps
    hg_rows = [
        (0.356, 0.0195, 0.0048, 0.0285, 2.6),
        (0.368, 0.0218, 0.0035, 0.0305, 2.6),
        (0.460, 0.0220, 0.0030, 0.0308, 2.7),
        (0.570, 0.0216, 0.0030, 0.0304, 2.7),
        (0.680, 0.0212, 0.0030, 0.0298, 2.7),
        (0.780, 0.0208, 0.0030, 0.0290, 2.7),
        (0.800, 0.0202, 0.0034, 0.0280, 2.7),
    ]
    _stock_loft(body, "wood", _refine_rows(hg_rows, 3), segments=32)
    _stock_loft(body, "dark_steel", [
        (0.346, 0.0190, 0.0045, 0.0270, 2.6),
        (0.350, 0.0224, 0.0022, 0.0320, 2.6),
        (0.358, 0.0224, 0.0022, 0.0320, 2.6),
        (0.362, 0.0206, 0.0032, 0.0300, 2.6),
    ], segments=24)

    # barrel with bore recess at muzzle
    barrel_profile = [
        (0.270, 0.0), (0.270, 0.0132), (0.286, 0.0132), (0.292, 0.0118), (0.300, 0.0115),
        (0.360, 0.0106), (0.450, 0.0098), (0.600, 0.0091), (0.760, 0.0086), (0.860, 0.0082),
        (0.900, 0.0080), (0.905, 0.0080), (0.905, 0.0041), (0.882, 0.0041), (0.882, 0.0),
    ]
    body.add_lathe_y("blued", barrel_profile, segs=40)
    body.add_cyl("bore", (0, 0.881, 0), (0, 0.878, 0), 0.0040, segs=18)

    # receiver: lower block, left wall, rear bridge, front ring, charger bridge
    body.add_box("blued", (0, 0.136, -0.007), (0.038, 0.128, 0.030), bevel=0.0045, segments=3)
    body.add_box("blued", (-0.0145, 0.150, 0.010), (0.008, 0.142, 0.016), bevel=0.0024, segments=3)
    body.add_box("blued", (0, 0.092, 0.010), (0.036, 0.022, 0.014), bevel=0.0032, segments=3)
    body.add_lathe_y("blued", [(0.196, 0.0025), (0.197, 0.0176), (0.201, 0.0182), (0.284, 0.0182), (0.290, 0.0164), (0.290, 0.0025)], segs=40)
    # charger bridge arch over bolt
    body.add_box("blued", (0.0145, 0.178, 0.0125), (0.0072, 0.042, 0.017), bevel=0.0022, segments=3)
    body.add_box("blued", (-0.0145, 0.178, 0.0125), (0.0072, 0.042, 0.017), bevel=0.0022, segments=3)
    body.add_box("blued", (0, 0.178, 0.0215), (0.034, 0.042, 0.006), bevel=0.0022, segments=3)
    body.add_box("blued", (0.0105, 0.178, 0.0252), (0.004, 0.038, 0.004), bevel=0.0012, segments=2)
    body.add_box("blued", (-0.0105, 0.178, 0.0252), (0.004, 0.038, 0.004), bevel=0.0012, segments=2)
    # ejector screw, magazine cut-off, cutoff pivot
    body.add_screw("dark_steel", (-0.0183, 0.262, 0.000), (-1, 0, 0), 0.0042, height=0.0022, slot_rot=0.6)
    body.add_box("blued", (0.0198, 0.190, -0.005), (0.0028, 0.036, 0.011), bevel=0.001, segments=2)
    body.add_box("blued", (0.0215, 0.171, 0.002), (0.0036, 0.015, 0.006), bevel=0.001, segments=2)
    body.add_screw("dark_steel", (0.0210, 0.196, -0.005), (1, 0, 0), 0.0038, height=0.0018, slot_rot=1.0)

    # rear barrel band (with sling swivel on left) + band screw
    band_rows = [
        (0.468, 0.0235, -0.0345, 0.0395, 4.0),
        (0.472, 0.0262, -0.0364, 0.0418, 4.0),
        (0.498, 0.0262, -0.0364, 0.0418, 4.0),
        (0.502, 0.0235, -0.0345, 0.0395, 4.0),
    ]
    _stock_loft(body, "dark_steel", band_rows, segments=40)
    body.add_screw("dark_steel", (0.0208, 0.485, -0.004), (1, 0, 0), 0.0040, height=0.0020, slot_rot=0.25)
    body.add_box("dark_steel", (-0.0212, 0.485, -0.012), (0.005, 0.018, 0.022), bevel=0.0015, segments=2)
    _sling_swivel(body, (-0.0255, 0.485, -0.031), ring_r=0.0105, minor_r=0.0022, axis=(1, 0, 0), major_segs=24, minor_segs=10)

    # nose cap with bayonet lug
    nc_rows = [
        (0.800, 0.0085, -0.0295, 0.0320, 4.2),
        (0.807, 0.0122, -0.0340, 0.0355, 4.2),
        (0.846, 0.0122, -0.0340, 0.0355, 4.2),
        (0.856, 0.0098, -0.0312, 0.0322, 4.2),
    ]
    _stock_loft(body, "dark_steel", nc_rows, segments=40)
    body.add_box("dark_steel", (0, 0.836, -0.0388), (0.010, 0.050, 0.010), bevel=0.0022, segments=3)
    body.add_box("dark_steel", (0, 0.850, -0.0462), (0.012, 0.028, 0.006), bevel=0.0018, segments=2)
    body.add_cyl("dark_steel", (-0.0205, 0.824, -0.010), (0.0205, 0.824, -0.010), 0.0030, segs=16, bevel=0.0006)
    body.add_screw("dark_steel", (0.0208, 0.824, -0.010), (1, 0, 0), 0.0042, height=0.0022, slot_rot=0.9)
    _sling_swivel(body, (-0.0220, -0.265, -0.088), ring_r=0.0105, minor_r=0.0022, axis=(1, 0, 0), base_axis=(0, 0, 1), base_len=0.020, major_segs=24, minor_segs=10)

    def smle_comb_top(y):
        for i in range(len(stock_rows) - 1):
            ya, ta, *_ = stock_rows[i]
            yb, tb, *_ = stock_rows[i + 1]
            if ya <= y <= yb:
                t = (y - ya) / (yb - ya)
                return ta + (tb - ta) * t
        return stock_rows[-1][1]

    _buttplate(body, stock_rows[0], -0.340, -0.083, -0.292, smle_comb_top)
    body.add_cyl("brass", (0.0202, -0.215, -0.060), (0.0226, -0.215, -0.060), 0.0124, segs=28, bevel=0.0009)
    body.add_screw("brass", (0.0226, -0.215, -0.060), (1, 0, 0), 0.0040, height=0.0012, slot_rot=0.3)

    # trigger guard, tangs, action screw, magazine catch
    guard_path = [
        (0.082, -0.039), (0.076, -0.043), (0.069, -0.066), (0.050, -0.080), (0.022, -0.0835),
        (-0.008, -0.082), (-0.028, -0.073), (-0.040, -0.057), (-0.045, -0.047), (-0.054, -0.043),
    ]
    _trigger_guard(body, guard_path, (0.072, -0.0385, 0.028), (-0.049, -0.0415, 0.025), width=0.013, thickness=0.0056)
    body.add_screw("dark_steel", (0, 0.070, -0.0395), (0, 0, -1), 0.0042, height=0.0022, slot_rot=0.4)
    body.add_screw("dark_steel", (0, -0.053, -0.043), (0, 0, -1), 0.0036, height=0.0018, slot_rot=1.2)
    body.add_box("dark_steel", (0.0195, 0.098, -0.029), (0.0035, 0.024, 0.008), bevel=0.0012, segments=2)
    body.add_screw("dark_steel", (0.0205, 0.100, -0.029), (1, 0, 0), 0.0034, height=0.0016, slot_rot=0.2)
    # stock cross-bolt (recoil lug bolt) and stock pins
    body.add_cyl("dark_steel", (-0.0182, 0.150, -0.012), (0.0182, 0.150, -0.012), 0.0048, segs=18, bevel=0.0008)
    body.add_screw("dark_steel", (0.0182, 0.150, -0.012), (1, 0, 0), 0.0048, height=0.0016, slot_rot=0.7)
    body.add_screw("dark_steel", (-0.0182, 0.150, -0.012), (-1, 0, 0), 0.0048, height=0.0016, slot_rot=0.7)
    for py, pz in ((0.030, -0.026), (-0.010, -0.030), (0.215, -0.024), (0.070, -0.030), (-0.030, -0.032)):
        body.add_cyl("dark_steel", (-0.0178, py, pz), (0.0178, py, pz), 0.0022, segs=14, bevel=0.0004)
    nodes["Body"] = body

    # ---------------- Bolt ----------------
    bolt = NodeBuilder("Bolt", pivot=(0, 0.070, 0))
    bolt.add_lathe_y(
        "blued",
        [(0.086, 0.0), (0.086, 0.0072), (0.096, 0.0082), (0.150, 0.0082), (0.156, 0.0087),
         (0.280, 0.0087), (0.284, 0.0074), (0.296, 0.0074), (0.298, 0.0060), (0.298, 0.0)],
        segs=34,
    )
    bolt.add_box("blued", (0.0070, 0.187, 0.0005), (0.009, 0.028, 0.016), bevel=0.002, segments=2)
    handle_pts = catmull_rom(
        [(0.006, 0.186, 0.001), (0.024, 0.187, 0.000), (0.040, 0.183, -0.008), (0.050, 0.173, -0.021), (0.055, 0.165, -0.031)],
        samples_per_segment=5,
    )
    bolt.add_tube("blued", handle_pts, lambda t: 0.0066 - 0.0009 * t, segs=18)
    bolt.add_box("blued", (0.0080, 0.240, 0.0020), (0.0028, 0.072, 0.0065), bevel=0.0010, segments=2)
    bolt.add_lathe_y("blued", [(0.292, 0.0), (0.292, 0.0076), (0.296, 0.0080), (0.301, 0.0074), (0.304, 0.0058), (0.304, 0.0)], segs=28)
    bolt.add_sphere("blued", (0.0565, 0.163, -0.0345), 0.0128, u_segs=28, v_segs=18, scale=(1.0, 1.0, 0.96))
    bolt.add_cyl("blued", (0.001, 0.186, 0.001), (0.008, 0.186, 0.001), 0.0096, 0.0086, segs=18, bevel=0.0014)
    # rear shroud + cocking piece
    bolt.add_lathe_y(
        "blued",
        [(0.046, 0.0), (0.046, 0.0084), (0.050, 0.0110), (0.062, 0.0110), (0.066, 0.0092),
         (0.082, 0.0092), (0.086, 0.0076), (0.090, 0.0)],
        segs=34,
    )
    bolt.add_lathe_y(
        "blued",
        [(0.028, 0.0), (0.028, 0.0062), (0.032, 0.0080), (0.032, 0.0080)],
        segs=20,
    )
    bolt.add_lathe_y(
        "blued",
        [(0.034, 0.0), (0.034, 0.0082), (0.037, 0.0088), (0.046, 0.0088), (0.049, 0.0078), (0.049, 0.0)],
        segs=22,
    )
    for gy in (0.037, 0.041, 0.045):
        bolt.add_lathe_y("blued", [(gy - 0.0007, 0.0088), (gy, 0.0093), (gy + 0.0007, 0.0088)], segs=22)
    bolt.add_box("blued", (0, 0.060, -0.0118), (0.0090, 0.017, 0.008), bevel=0.0018, segments=2)
    nodes["Bolt"] = bolt

    # ---------------- Trigger ----------------
    trigger = NodeBuilder("Trigger", pivot=(0, 0.016, -0.040))
    trig_outline = [
        (0.021, -0.039), (0.0105, -0.039), (0.0090, -0.049), (0.0068, -0.061),
        (0.0045, -0.0715), (0.0112, -0.0730), (0.0158, -0.062), (0.0190, -0.050), (0.022, -0.039),
    ]
    trigger.add_extrude_x("blued", trig_outline, -0.0036, 0.0036, bevel=0.0013, segments=3)
    nodes["Trigger"] = trigger

    # ---------------- Magazine ----------------
    mag = NodeBuilder("Magazine", pivot=(0, 0.164, -0.036))
    mag_sections = [
        (-0.030, _xy_squircle(0, 0.164, 0.0150, 0.082, 4.2, 32)),
        (-0.058, _xy_squircle(0, 0.164, 0.0147, 0.081, 4.2, 32)),
        (-0.074, _xy_squircle(0, 0.164, 0.0140, 0.076, 3.8, 32)),
        (-0.083, _xy_squircle(0, 0.164, 0.0124, 0.066, 3.4, 32)),
    ]
    mag.add_loft_z("blued", mag_sections)
    mag.add_box("dark_steel", (0, 0.164, -0.0855), (0.0300, 0.146, 0.0055), bevel=0.0020, segments=3)
    mag.add_box("dark_steel", (0, 0.0945, -0.0835), (0.022, 0.010, 0.008), bevel=0.0018, segments=2)
    # pressed horizontal reinforcing rib around the lower body
    for sx in (-1, 1):
        mag.add_box("blued", (sx * 0.0152, 0.164, -0.064), (0.0022, 0.138, 0.0075), bevel=0.0012, segments=2)
    mag.add_box("blued", (0, 0.0848, -0.064), (0.026, 0.0022, 0.0075), bevel=0.0012, segments=2)
    mag.add_box("blued", (0, 0.2432, -0.064), (0.026, 0.0022, 0.0075), bevel=0.0012, segments=2)
    nodes["Magazine"] = mag

    # ---------------- RearSight ----------------
    rear_sight = NodeBuilder("RearSight", pivot=(0, 0.346, 0.016))
    rear_sight.add_box("blued", (0, 0.322, 0.0080), (0.0185, 0.064, 0.0165), bevel=0.0030, segments=3)
    rear_sight.add_box("blued", (0, 0.324, 0.0015), (0.023, 0.034, 0.007), bevel=0.002, segments=2)
    ear_outline = [(0.294, 0.014), (0.294, 0.0260), (0.297, 0.0292), (0.305, 0.0292), (0.311, 0.0252), (0.311, 0.014)]
    rear_sight.add_extrude_x("blued", ear_outline, 0.0108, 0.0120, bevel=0.0007, segments=3)
    rear_sight.add_extrude_x("blued", ear_outline, -0.0120, -0.0108, bevel=0.0007, segments=3)
    leaf_outline = [
        (-0.0058, 0.015), (0.0058, 0.015), (0.0058, 0.0466), (0.0022, 0.0466),
        (0.0, 0.0400), (-0.0022, 0.0466), (-0.0058, 0.0466), (-0.0058, 0.015),
    ]
    rear_sight.add_extrude_y("blued", leaf_outline, 0.3352, 0.3392, bevel=0.0009, segments=3)
    rear_sight.add_box("blued", (0, 0.321, 0.0190), (0.005, 0.052, 0.004), bevel=0.0012, segments=2)
    rear_sight.add_cyl("dark_steel", (-0.0128, 0.346, 0.0150), (0.0128, 0.346, 0.0150), 0.0026, segs=16, bevel=0.0005)
    for gy in (0.3375, 0.3415, 0.3455):
        rear_sight.add_box("blued", (0.0062, gy, 0.022 + (gy - 0.3375) * 0.55), (0.0012, 0.0018, 0.0022), bevel=0.0003, segments=1)
    nodes["RearSight"] = rear_sight

    # ---------------- FrontSight ----------------
    front_sight = NodeBuilder("FrontSight", pivot=(0, 0.882, 0.008))
    front_sight.add_box("blued", (0, 0.882, 0.0118), (0.0195, 0.036, 0.0125), bevel=0.0022, segments=3)
    front_sight.add_box("blued", (0, 0.882, 0.0040), (0.023, 0.022, 0.0065), bevel=0.0020, segments=2)
    wing_outline = [(0.871, 0.014), (0.871, 0.0330), (0.874, 0.0382), (0.877, 0.0382), (0.8795, 0.0336), (0.8795, 0.014)]
    front_sight.add_extrude_x("blued", wing_outline, 0.0082, 0.0094, bevel=0.0007, segments=3)
    front_sight.add_extrude_x("blued", wing_outline, -0.0094, -0.0082, bevel=0.0007, segments=3)
    blade_outline = [(0.8775, 0.014), (0.8775, 0.0460), (0.8816, 0.0460), (0.8860, 0.019), (0.8860, 0.014)]
    front_sight.add_extrude_x("blued", blade_outline, -0.0015, 0.0015, bevel=0.0004, segments=1)
    front_sight.add_cyl("dark_steel", (-0.0102, 0.882, 0.0118), (0.0102, 0.882, 0.0118), 0.0024, segs=14)
    nodes["FrontSight"] = front_sight

    # ---------------- Sling ----------------
    sling = NodeBuilder("Sling", pivot=(-0.0255, 0.485, -0.036))
    sling_path = [
        (-0.0255, 0.485, -0.034), (-0.0240, 0.476, -0.049), (-0.0215, 0.450, -0.050),
        (-0.0205, 0.360, -0.047), (-0.0205, 0.230, -0.046), (-0.0205, 0.090, -0.047),
        (-0.0210, -0.040, -0.050), (-0.0225, -0.140, -0.060), (-0.0245, -0.225, -0.078),
        (-0.0240, -0.258, -0.092), (-0.0230, -0.270, -0.082),
    ]
    _leather_sling(sling, sling_path, width=0.021, buckle_pos=(-0.0235, 0.310, -0.048), keeper_ys=(0.150, 0.245, 0.365, 0.430), samples=10)
    nodes["Sling"] = sling

    sockets = {
        "muzzle": (0.0, 0.905, 0.0),
        "ejection": (0.020, 0.176, 0.007),
        "right_hand_grip": (0.0, -0.060, -0.026),
        "left_hand_grip": (0.0, 0.430, -0.032),
        "sight_rear": (0.0, 0.336, 0.0466),
        "sight_front": (0.0, 0.881, 0.0466),
        "sling_front": (-0.0255, 0.485, -0.031),
        "sling_rear": (-0.022, -0.265, -0.088),
        "bolt_handle": (0.0565, 0.163, -0.0345),
        "magazine_well": (0.0, 0.164, -0.040),
    }
    meta = {
        "id": "smle_no1_mk3",
        "display_name": "Lee-Enfield SMLE No.1 MkIII",
        "faction": "british_commonwealth",
        "caliber": ".303 British",
        "dimensions_m": {"length": 1.245, "height": 0.190, "width": 0.094},
        "part_nodes": ["Body", "Bolt", "Trigger", "Magazine", "RearSight", "FrontSight", "Sling"],
        "texture_px": {"lod0": 2048, "lod1": 1024, "world": 512},
        "lod_targets": {
            "lod0": [25000, 38000],
            "lod1": [8000, 12000],
            "world": [1500, 4000],
        },
        "reference_notes": [
            "Overall length 1.245 m, barrel 640 mm, 10-round detachable box magazine",
            "Distinctive short carbine-like forend ending in steel nose cap with P1907 bayonet lug",
            "Bent bolt handle with ball knob, charger bridge, magazine cut-off, brass stock marking disc",
            "Protected blade front sight with wings, tangent leaf rear sight with V-notch",
        ],
    }
    return {"nodes": nodes, "sockets": sockets, "meta": meta}


# ---------------------------------------------------------------------------
# Gewehr 98
# ---------------------------------------------------------------------------

def build_gew98() -> dict:
    nodes: OrderedDict[str, NodeBuilder] = OrderedDict()

    stock_rows = [
        (-0.340, -0.012, -0.134, 0.041, 2.6),
        (-0.332, -0.010, -0.133, 0.042, 2.7),
        (-0.290, -0.006, -0.125, 0.042, 2.9),
        (-0.240, -0.002, -0.113, 0.041, 3.0),
        (-0.185, 0.001, -0.096, 0.039, 3.0),
        (-0.140, 0.000, -0.078, 0.036, 3.1),
        (-0.105, -0.002, -0.062, 0.0335, 3.2),
        (-0.078, -0.004, -0.050, 0.0310, 3.4),
        (-0.055, -0.004, -0.047, 0.0290, 3.55),
        (-0.034, 0.000, -0.056, 0.0300, 3.5),
        (-0.012, 0.006, -0.057, 0.0318, 3.4),
        (0.012, 0.010, -0.050, 0.033, 3.4),
        (0.045, 0.011, -0.043, 0.034, 3.5),
        (0.090, 0.012, -0.040, 0.035, 3.6),
        (0.140, 0.012, -0.039, 0.035, 3.7),
        (0.190, 0.010, -0.038, 0.035, 3.8),
        (0.235, 0.006, -0.037, 0.035, 4.0),
        (0.300, 0.003, -0.036, 0.034, 4.0),
        (0.420, 0.003, -0.034, 0.033, 4.0),
        (0.560, 0.003, -0.033, 0.032, 4.0),
        (0.700, 0.003, -0.032, 0.031, 4.0),
        (0.820, 0.003, -0.031, 0.030, 4.0),
        (0.862, 0.003, -0.030, 0.029, 4.0),
    ]

    # ---------------- Body ----------------
    body = NodeBuilder("Body", pivot=(0, 0, 0))
    _stock_loft(body, "wood", _end_taper_rows(_refine_rows(stock_rows, 3), shrink=0.03), segments=40)

    hg_rows = [
        (0.366, 0.0195, 0.0048, 0.0285, 2.6),
        (0.378, 0.0218, 0.0035, 0.0305, 2.6),
        (0.480, 0.0220, 0.0030, 0.0308, 2.7),
        (0.560, 0.0214, 0.0030, 0.0300, 2.7),
        (0.622, 0.0208, 0.0032, 0.0290, 2.7),
    ]
    _stock_loft(body, "wood", _refine_rows(hg_rows, 3), segments=32)
    _stock_loft(body, "dark_steel", [
        (0.358, 0.0190, 0.0045, 0.0270, 2.6),
        (0.362, 0.0224, 0.0022, 0.0320, 2.6),
        (0.370, 0.0224, 0.0022, 0.0320, 2.6),
        (0.374, 0.0206, 0.0032, 0.0300, 2.6),
    ], segments=24)

    barrel_profile = [
        (0.170, 0.0), (0.170, 0.0178), (0.200, 0.0178), (0.206, 0.0148), (0.240, 0.0124),
        (0.300, 0.0110), (0.400, 0.0099), (0.550, 0.0091), (0.700, 0.0086), (0.840, 0.0081),
        (0.905, 0.0078), (0.910, 0.0078), (0.910, 0.0040), (0.886, 0.0040), (0.886, 0.0),
    ]
    body.add_lathe_y("blued", barrel_profile, segs=40)
    body.add_cyl("bore", (0, 0.885, 0), (0, 0.882, 0), 0.0039, segs=18)

    # Mauser 98 receiver: rear bridge, front ring, U-shaped mid body, clip guide
    body.add_lathe_y("blued", [(0.050, 0.0025), (0.051, 0.0160), (0.056, 0.0178), (0.098, 0.0178), (0.104, 0.0166), (0.104, 0.0025)], segs=40)
    body.add_lathe_y("blued", [(0.160, 0.0), (0.160, 0.0176), (0.166, 0.0187), (0.200, 0.0187), (0.206, 0.0170), (0.212, 0.0170), (0.212, 0.0)], segs=40)
    u_outline = [
        (-0.0182, 0.0105), (-0.0112, 0.0105), (-0.0112, -0.0105), (0.0112, -0.0105),
        (0.0112, 0.0015), (0.0182, 0.0015), (0.0182, -0.0182), (-0.0182, -0.0182),
    ]
    body.add_extrude_y("blued", u_outline, 0.092, 0.170, bevel=0.0020, segments=3)
    # stripper clip guide ears on rear bridge
    body.add_box("blued", (0.0088, 0.078, 0.0198), (0.0062, 0.026, 0.006), bevel=0.0016, segments=2)
    body.add_box("blued", (-0.0088, 0.078, 0.0198), (0.0062, 0.026, 0.006), bevel=0.0016, segments=2)
    body.add_box("blued", (0, 0.070, 0.0190), (0.030, 0.008, 0.004), bevel=0.0012, segments=2)
    # bolt stop / ejector housing on left
    body.add_box("blued", (-0.0192, 0.130, -0.004), (0.0062, 0.048, 0.017), bevel=0.0022, segments=3)
    body.add_screw("dark_steel", (-0.0224, 0.146, -0.004), (-1, 0, 0), 0.0038, height=0.0018, slot_rot=0.7)
    # receiver tang screw
    body.add_screw("dark_steel", (0, 0.046, 0.0155), (0, 0, 1), 0.0038, height=0.0018, slot_rot=0.3)

    # rear barrel band with left sling swivel
    band_rows = [
        (0.588, 0.0235, -0.0345, 0.0388, 4.0),
        (0.592, 0.0262, -0.0362, 0.0408, 4.0),
        (0.618, 0.0262, -0.0362, 0.0408, 4.0),
        (0.622, 0.0235, -0.0345, 0.0388, 4.0),
    ]
    _stock_loft(body, "dark_steel", band_rows, segments=40)
    body.add_screw("dark_steel", (0.0204, 0.605, -0.004), (1, 0, 0), 0.0038, height=0.0018, slot_rot=0.35)
    body.add_box("dark_steel", (-0.0206, 0.605, -0.014), (0.005, 0.018, 0.022), bevel=0.0015, segments=2)
    _sling_swivel(body, (-0.0250, 0.605, -0.032), ring_r=0.0100, minor_r=0.0022, axis=(1, 0, 0), major_segs=24, minor_segs=10)

    # nose cap with H-style bayonet lug
    nc_rows = [
        (0.822, 0.0085, -0.0308, 0.0320, 4.2),
        (0.829, 0.0120, -0.0350, 0.0352, 4.2),
        (0.864, 0.0120, -0.0350, 0.0352, 4.2),
        (0.873, 0.0096, -0.0322, 0.0320, 4.2),
    ]
    _stock_loft(body, "dark_steel", nc_rows, segments=40)
    body.add_box("dark_steel", (0, 0.850, -0.0398), (0.011, 0.042, 0.010), bevel=0.0022, segments=3)
    body.add_box("dark_steel", (0, 0.852, -0.0472), (0.024, 0.008, 0.008), bevel=0.0018, segments=2)
    body.add_cyl("dark_steel", (-0.0205, 0.840, -0.008), (0.0205, 0.840, -0.008), 0.0030, segs=16, bevel=0.0006)
    body.add_screw("dark_steel", (0.0206, 0.840, -0.008), (1, 0, 0), 0.0040, height=0.0020, slot_rot=0.6)
    # buttstock sling slot (left side) with steel escutcheons
    body.add_box("bore", (-0.0208, -0.225, -0.047), (0.0022, 0.044, 0.010), bevel=0.0008, segments=1)
    for sy in (-0.247, -0.203):
        body.add_box("dark_steel", (-0.0206, sy, -0.047), (0.0030, 0.005, 0.016), bevel=0.0008, segments=1)

    def g98_comb_top(y):
        for i in range(len(stock_rows) - 1):
            ya, ta, *_ = stock_rows[i]
            yb, tb, *_ = stock_rows[i + 1]
            if ya <= y <= yb:
                t = (y - ya) / (yb - ya)
                return ta + (tb - ta) * t
        return stock_rows[-1][1]

    _buttplate(body, stock_rows[0], -0.340, -0.086, -0.290, g98_comb_top)

    # trigger guard, long floorplate, internal magazine box, screws
    guard_path = [
        (0.022, -0.042), (0.018, -0.060), (0.008, -0.077), (-0.010, -0.0835), (-0.028, -0.079),
        (-0.042, -0.066), (-0.048, -0.054), (-0.052, -0.046),
    ]
    _trigger_guard(body, guard_path, (0.030, -0.0395, 0.026), (-0.052, -0.0435, 0.020), width=0.013, thickness=0.0054)
    body.add_box("dark_steel", (0, 0.056, -0.0405), (0.026, 0.096, 0.006), bevel=0.0020, segments=3)
    body.add_screw("dark_steel", (0, 0.094, -0.0438), (0, 0, -1), 0.0042, height=0.0022, slot_rot=0.5)
    body.add_screw("dark_steel", (0, 0.022, -0.0438), (0, 0, -1), 0.0042, height=0.0022, slot_rot=1.0)
    body.add_box("dark_steel", (0, 0.030, -0.0505), (0.014, 0.010, 0.006), bevel=0.0015, segments=2)
    # stock cross-bolt and reinforcing pins
    body.add_cyl("dark_steel", (-0.0180, 0.170, -0.012), (0.0180, 0.170, -0.012), 0.0048, segs=18, bevel=0.0008)
    body.add_screw("dark_steel", (0.0180, 0.170, -0.012), (1, 0, 0), 0.0048, height=0.0016, slot_rot=0.6)
    body.add_screw("dark_steel", (-0.0180, 0.170, -0.012), (-1, 0, 0), 0.0048, height=0.0016, slot_rot=0.6)
    for py, pz in ((0.052, -0.026), (0.012, -0.030), (0.235, -0.023)):
        body.add_cyl("dark_steel", (-0.0178, py, pz), (0.0178, py, pz), 0.0022, segs=12, bevel=0.0004)
    # magazine follower / trigger guard rivets
    for ry in (0.005, 0.035, 0.065):
        body.add_cyl("dark_steel", (-0.0132, ry, -0.0405), (0.0132, ry, -0.0405), 0.0026, segs=12, bevel=0.0004)
    nodes["Body"] = body

    # ---------------- Bolt ----------------
    bolt = NodeBuilder("Bolt", pivot=(0, 0.060, 0))
    bolt.add_lathe_y(
        "blued",
        [(0.072, 0.0), (0.072, 0.0074), (0.080, 0.0084), (0.120, 0.0084), (0.128, 0.0088),
         (0.204, 0.0088), (0.208, 0.0076), (0.212, 0.0076), (0.212, 0.0062), (0.212, 0.0)],
        segs=34,
    )
    bolt.add_box("blued", (0.0072, 0.140, -0.001), (0.0092, 0.030, 0.016), bevel=0.0020, segments=2)
    bolt.add_sphere("blued", (0.0075, 0.140, -0.001), 0.0096, u_segs=16, v_segs=12)
    handle_pts = catmull_rom([(0.007, 0.140, -0.001), (0.030, 0.1385, -0.004), (0.052, 0.136, -0.0085)], samples_per_segment=3)
    bolt.add_tube("blued", handle_pts, lambda t: 0.0066 - 0.0010 * t, segs=18)
    bolt.add_box("blued", (0.0078, 0.175, 0.0015), (0.0030, 0.060, 0.0068), bevel=0.0010, segments=2)
    bolt.add_lathe_y("blued", [(0.206, 0.0), (0.206, 0.0080), (0.210, 0.0084), (0.216, 0.0078), (0.219, 0.0060), (0.219, 0.0)], segs=28)
    bolt.add_sphere("blued", (0.060, 0.135, -0.0098), 0.0134, u_segs=28, v_segs=18)
    # bolt shroud + cocking piece
    bolt.add_lathe_y(
        "blued",
        [(0.030, 0.0), (0.030, 0.0064), (0.036, 0.0088), (0.050, 0.0096), (0.066, 0.0102),
         (0.074, 0.0088), (0.078, 0.0)],
        segs=34,
    )
    bolt.add_box("blued", (0, 0.048, -0.0112), (0.0088, 0.019, 0.0085), bevel=0.0018, segments=2)
    nodes["Bolt"] = bolt

    # ---------------- Safety ----------------
    safety = NodeBuilder("Safety", pivot=(0, 0.044, 0.006))
    safety.add_cyl("blued", (0, 0.036, 0.0), (0, 0.052, 0.0), 0.0104, 0.0104, segs=24, bevel=0.0012)
    safety.add_box("blued", (-0.011, 0.044, 0.0105), (0.024, 0.0046, 0.010), bevel=0.0013, segments=2, rot=Matrix.Rotation(-28 * DEG, 3, "Y"))
    safety.add_sphere("blued", (-0.0235, 0.044, 0.0165), 0.0060, u_segs=16, v_segs=12)
    nodes["Safety"] = safety

    # ---------------- Trigger ----------------
    trigger = NodeBuilder("Trigger", pivot=(0, 0.010, -0.043))
    trig_outline = [
        (0.012, -0.042), (0.0038, -0.042), (0.0022, -0.052), (0.0006, -0.062),
        (-0.0016, -0.0720), (0.0048, -0.0732), (0.0086, -0.062), (0.0116, -0.051), (0.014, -0.042),
    ]
    trigger.add_extrude_x("blued", trig_outline, -0.0034, 0.0034, bevel=0.0012, segments=3)
    nodes["Trigger"] = trigger

    # ---------------- Magazine (internal box + floorplate) ----------------
    mag = NodeBuilder("Magazine", pivot=(0, 0.060, -0.049))
    mag.add_box("dark_steel", (0, 0.060, -0.0495), (0.0255, 0.070, 0.015), bevel=0.0035, segments=3)
    mag.add_box("dark_steel", (0, 0.056, -0.0412), (0.0250, 0.094, 0.0055), bevel=0.0020, segments=3)
    mag.add_box("dark_steel", (0, 0.032, -0.0572), (0.010, 0.010, 0.004), bevel=0.0012, segments=2)
    mag.add_box("dark_steel", (0, 0.060, -0.0568), (0.020, 0.064, 0.0022), bevel=0.0010, segments=2)
    nodes["Magazine"] = mag

    # ---------------- RearSight (Lange Visier) ----------------
    rear_sight = NodeBuilder("RearSight", pivot=(0, 0.358, 0.016))
    # low slim sight base clamped on the barrel ahead of the receiver ring
    rear_sight.add_box("blued", (0, 0.292, 0.0065), (0.019, 0.138, 0.011), bevel=0.0028, segments=3)
    rear_sight.add_box("blued", (0, 0.236, 0.0015), (0.0210, 0.024, 0.015), bevel=0.0028, segments=3)
    rear_sight.add_box("blued", (0, 0.346, 0.0015), (0.0210, 0.024, 0.015), bevel=0.0028, segments=3)
    rear_sight.add_box("blued", (0, 0.352, 0.0135), (0.0170, 0.016, 0.007), bevel=0.0018, segments=2)
    rear_sight.add_cyl("dark_steel", (-0.0105, 0.354, 0.0135), (0.0105, 0.354, 0.0135), 0.0024, segs=16, bevel=0.0004)

    def leaf_top(y: float) -> float:
        t_leaf = (y - 0.232) / (0.356 - 0.232)
        t_leaf = max(0.0, min(1.0, t_leaf))
        return 0.0338 - 0.0203 * (t_leaf ** 1.55)

    leaf_ys = [0.232 + (0.356 - 0.232) * i / 22 for i in range(23)]
    leaf_outline = ([(y, leaf_top(y) - 0.0028) for y in reversed(leaf_ys)]
                    + [(y, leaf_top(y)) for y in leaf_ys])
    rear_sight.add_extrude_x("blued", leaf_outline, -0.0042, 0.0042, bevel=0.0008, segments=2)
    rail_ys = [0.232 + (0.356 - 0.232) * i / 20 for i in range(21)]
    rail_outline = ([(y, leaf_top(y) - 0.0060) for y in reversed(rail_ys)]
                    + [(y, leaf_top(y) + 0.0018) for y in rail_ys])
    rear_sight.add_extrude_x("blued", rail_outline, 0.0046, 0.0062, bevel=0.0007, segments=2)
    rear_sight.add_extrude_x("blued", rail_outline, -0.0062, -0.0046, bevel=0.0007, segments=2)
    # range graduation ridges along the outside of both rails
    for k in range(9):
        gy = 0.266 + k * 0.0098
        gz = leaf_top(gy) - 0.0004
        rear_sight.add_box("blued", (0.0070, gy, gz), (0.0014, 0.0034, 0.0052), bevel=0.0004, segments=1)
        rear_sight.add_box("blued", (-0.0070, gy, gz), (0.0014, 0.0034, 0.0052), bevel=0.0004, segments=1)
    # rear slider: a small block with an open V-notch cut into its top edge
    slider_outline = [
        (-0.0068, 0.0288), (0.0068, 0.0288), (0.0068, 0.0390), (0.0062, 0.0395),
        (0.0028, 0.0395), (0.0004, 0.0338), (-0.0004, 0.0338), (-0.0028, 0.0395),
        (-0.0062, 0.0395), (-0.0068, 0.0390),
    ]
    rear_sight.add_extrude_y("blued", slider_outline, 0.2242, 0.2445, bevel=0.0009, segments=2)
    # knurled thumb wheels either side of the slider
    for sx in (-1, 1):
        rear_sight.add_cyl("dark_steel", (sx * 0.0066, 0.2335, 0.0344), (sx * 0.0098, 0.2335, 0.0344), 0.0046, segs=24, bevel=0.0007)
        for kr in range(12):
            ang = 2.0 * math.pi * kr / 12.0
            ry = 0.2335 + math.cos(ang) * 0.0046
            rz = 0.0344 + math.sin(ang) * 0.0046
            rot = Matrix.Rotation(ang, 3, "X")
            rear_sight.add_box("dark_steel", (sx * 0.0082, ry, rz), (0.0020, 0.0009, 0.0011), bevel=0.0002, segments=1, rot=rot)
    # rear roller on slim cheeks behind the slider
    for sx in (-1, 1):
        rear_sight.add_box("blued", (sx * 0.0054, 0.2218, 0.0342), (0.0016, 0.0072, 0.0066), bevel=0.0005, segments=1)
    rear_sight.add_cyl("dark_steel", (-0.0066, 0.2192, 0.0346), (0.0066, 0.2192, 0.0346), 0.0027, segs=20, bevel=0.0005)
    nodes["RearSight"] = rear_sight

    # ---------------- FrontSight ----------------
    front_sight = NodeBuilder("FrontSight", pivot=(0, 0.898, 0.008))
    front_sight.add_box("blued", (0, 0.898, 0.0108), (0.0170, 0.032, 0.012), bevel=0.0022, segments=3)
    front_sight.add_box("blued", (0, 0.898, 0.0035), (0.0205, 0.018, 0.006), bevel=0.0018, segments=2)
    wing_outline = [(0.8925, 0.0145), (0.8925, 0.0300), (0.8950, 0.0338), (0.8985, 0.0338), (0.9010, 0.0300), (0.9010, 0.0145)]
    front_sight.add_extrude_x("blued", wing_outline, 0.0058, 0.0070, bevel=0.0006, segments=2)
    front_sight.add_extrude_x("blued", wing_outline, -0.0070, -0.0058, bevel=0.0006, segments=2)
    blade_outline = [(0.8940, 0.0130), (0.8940, 0.0400), (0.8972, 0.0400), (0.9015, 0.0180), (0.9015, 0.0130)]
    front_sight.add_extrude_x("blued", blade_outline, -0.0015, 0.0015, bevel=0.0004, segments=1)
    front_sight.add_cyl("dark_steel", (-0.0098, 0.898, 0.0108), (0.0098, 0.898, 0.0108), 0.0021, segs=14)
    nodes["FrontSight"] = front_sight

    # ---------------- Sling ----------------
    sling = NodeBuilder("Sling", pivot=(-0.0250, 0.605, -0.032))
    sling_path = [
        (-0.0250, 0.605, -0.032), (-0.0225, 0.592, -0.041), (-0.0200, 0.540, -0.049),
        (-0.0190, 0.430, -0.046), (-0.0188, 0.300, -0.043), (-0.0188, 0.150, -0.041),
        (-0.0190, 0.030, -0.043), (-0.0200, -0.070, -0.046), (-0.0220, -0.150, -0.047),
        (-0.0245, -0.225, -0.047), (-0.0245, -0.258, -0.046),
    ]
    _leather_sling(sling, sling_path, width=0.024, buckle_pos=(-0.0225, 0.200, -0.042), keeper_ys=(-0.196, 0.300), overlay_range=(0.02, 0.58), samples=9)
    nodes["Sling"] = sling

    sockets = {
        "muzzle": (0.0, 0.910, 0.0),
        "ejection": (0.020, 0.120, 0.008),
        "right_hand_grip": (0.0, -0.052, -0.028),
        "left_hand_grip": (0.0, 0.455, -0.033),
        "sight_rear": (0.0, 0.234, 0.0405),
        "sight_front": (0.0, 0.8956, 0.0405),
        "sling_front": (-0.0250, 0.605, -0.032),
        "sling_rear": (-0.0245, -0.225, -0.047),
        "bolt_handle": (0.060, 0.135, -0.0098),
        "magazine_well": (0.0, 0.060, -0.050),
    }
    meta = {
        "id": "gewehr_98",
        "display_name": "Gewehr 98",
        "faction": "german_empire",
        "caliber": "7.92x57mm Mauser",
        "dimensions_m": {"length": 1.250, "height": 0.200, "width": 0.086},
        "part_nodes": ["Body", "Bolt", "Safety", "Trigger", "Magazine", "RearSight", "FrontSight", "Sling"],
        "texture_px": {"lod0": 2048, "lod1": 1024, "world": 512},
        "lod_targets": {
            "lod0": [25000, 38000],
            "lod1": [8000, 12000],
            "world": [1500, 4000],
        },
        "reference_notes": [
            "Overall length 1.250 m, barrel 740 mm, internal 5-round magazine with long steel floorplate",
            "Straight bolt handle with large ball knob, flag safety on bolt shroud, stripper clip guide",
            "Lange Visier low curved tangent ramp sight with slim rails, open V-notch slider, thumb wheels and roller",
            "Full-length stock, long exposed barrel ahead of short handguard, H-style bayonet lug",
            "Low tapered front blade with minimal protective wings; sight line 0.0405 m above bore",
            "Left-side leather sling through buttstock slot to rear band swivel",
        ],
    }
    return {"nodes": nodes, "sockets": sockets, "meta": meta}


# ---------------------------------------------------------------------------
# Mills No.5 grenade
# ---------------------------------------------------------------------------

def build_mills() -> dict:
    nodes: OrderedDict[str, NodeBuilder] = OrderedDict()
    rx, ry = 0.0295, 0.0318

    body = NodeBuilder("Body", pivot=(0, 0, 0))
    core_sections = [
        (-0.047, _xy_squircle(0, 0, 0.020, 0.0215, 2.0, 32)),
        (-0.041, _xy_squircle(0, 0, 0.0275, 0.0295, 2.0, 32)),
        (-0.030, _xy_squircle(0, 0, 0.0292, 0.0315, 2.0, 32)),
        (0.000, _xy_squircle(0, 0, 0.0298, 0.0320, 2.0, 32)),
        (0.030, _xy_squircle(0, 0, 0.0290, 0.0312, 2.0, 32)),
        (0.041, _xy_squircle(0, 0, 0.0258, 0.0278, 2.0, 32)),
        (0.047, _xy_squircle(0, 0, 0.0180, 0.0195, 2.0, 32)),
    ]
    body.add_loft_z("iron", core_sections)

    # segmented cast-iron body: 4 rows x 8 columns of beveled blocks
    rows = [(-0.0332, 0.945, 0.0146), (-0.0166, 0.985, 0.0149), (0.0000, 1.000, 0.0150),
            (0.0166, 0.985, 0.0149), (0.0332, 0.945, 0.0146)]
    for rz, scale, block_h in rows:
        for col in range(8):
            ang = (col + 0.5) * (2.0 * math.pi / 8.0)
            px = math.cos(ang) * (rx * scale - 0.0016)
            py = math.sin(ang) * (ry * scale - 0.0016)
            rot = Matrix.Rotation(ang, 3, "Z")
            body.add_box("iron", (px, py, rz), (0.0210, 0.0078, block_h), bevel=0.0014, segments=2, rot=rot)
    # top plate, brass filler collar and striker well
    body.add_cyl("iron", (0, 0, 0.0425), (0, 0, 0.0485), 0.0200, 0.0180, segs=24, bevel=0.0014)
    body.add_cyl("brass", (0, 0, 0.0475), (0, 0, 0.0555), 0.0128, 0.0122, segs=20, bevel=0.0014)
    body.add_cyl("brass", (0, 0, 0.0550), (0, 0, 0.0585), 0.0086, 0.0080, segs=18, bevel=0.0010)
    body.add_cyl("bore", (0, 0, 0.0560), (0, 0, 0.0590), 0.0040, segs=14)
    # lever hinge ears
    for sx in (-1, 1):
        body.add_box("iron", (sx * 0.0082, 0.0165, 0.0515), (0.0038, 0.010, 0.013), bevel=0.0014, segments=2)
    # base plug (brass) with ring lip and slot
    body.add_cyl("brass", (0, 0, -0.0475), (0, 0, -0.0430), 0.0165, 0.0175, segs=24, bevel=0.0012)
    body.add_cyl("brass", (0, 0, -0.0535), (0, 0, -0.0465), 0.0128, 0.0128, segs=20, bevel=0.0014)
    body.add_box("bore", (0, 0, -0.0538), (0.017, 0.0032, 0.0014), bevel=0.0003, segments=1)
    # casting marks: small raised blocks on top plate seam
    for ang_deg in (35, 145, 215, 325):
        a = ang_deg * DEG
        body.add_box("iron", (math.cos(a) * 0.0185, math.sin(a) * 0.0198, 0.0442), (0.006, 0.0045, 0.0035), bevel=0.0010, segments=1, rot=Matrix.Rotation(a, 3, "Z"))
    nodes["Body"] = body

    hinge = (0.0, 0.0165, 0.0525)

    lever = NodeBuilder("Lever", pivot=hinge)
    lever.add_cyl("dark_steel", (-0.0085, hinge[1], hinge[2]), (0.0085, hinge[1], hinge[2]), 0.0042, segs=14, bevel=0.0008)
    lever_path = catmull_rom(
        [(0.0, 0.0165, 0.0550), (0.0, 0.024, 0.0590), (0.0, 0.033, 0.0555), (0.0, 0.039, 0.0455),
         (0.0, 0.0405, 0.0300), (0.0, 0.0395, 0.0120), (0.0, 0.0375, -0.0020)],
        samples_per_segment=4,
    )
    lever.add_ribbon("dark_steel", lever_path, width=0.0092, thickness=0.0026, width_axis=(1, 0, 0))
    lever.add_box("dark_steel", (0.0, 0.0385, 0.0115), (0.0136, 0.0038, 0.0235), bevel=0.0016, segments=2)
    # thumb lip at the bottom of the spoon
    lever.add_box("dark_steel", (0.0, 0.0342, -0.0040), (0.0120, 0.0096, 0.0040), bevel=0.0015, segments=2, rot=Matrix.Rotation(18 * DEG, 3, "X"))
    nodes["Lever"] = lever

    pin = NodeBuilder("SafetyPin", pivot=(0.0, hinge[1], hinge[2]))
    pin.add_cyl("dark_steel", (-0.0135, hinge[1], hinge[2]), (0.0135, hinge[1], hinge[2]), 0.0017, segs=12, bevel=0.0004)
    # split ring pull hanging on the left side, plus retaining loop and tag bead
    pin.add_torus("dark_steel", (-0.0245, 0.0135, 0.0440), (0.94, -0.34, 0.0), 0.0115, 0.0018, major_segs=28, minor_segs=10)
    pin.add_torus("dark_steel", (-0.0155, hinge[1], hinge[2]), (0.0, 1.0, 0.0), 0.0052, 0.0014, major_segs=14, minor_segs=6)
    pin.add_sphere("dark_steel", (-0.0135, hinge[1], hinge[2]), 0.0026, u_segs=12, v_segs=8)
    nodes["SafetyPin"] = pin

    sockets = {
        "right_hand_grip": (0.0, -0.004, -0.008),
        "left_hand_grip": (0.0, 0.024, 0.046),
        "pin_pull": (-0.0245, 0.0135, 0.0440),
        "lever_pivot": hinge,
    }
    meta = {
        "id": "mills_no5",
        "display_name": "Mills Bomb No.5",
        "faction": "british_commonwealth",
        "caliber": "grenade (Mills No.5)",
        "dimensions_m": {"length": 0.112, "height": 0.112, "width": 0.066},
        "part_nodes": ["Body", "Lever", "SafetyPin"],
        "texture_px": {"lod0": 1024, "lod1": 512, "world": 512},
        "lod_targets": {
            "lod0": [6000, 15000],
            "lod1": [3000, 6000],
            "world": [800, 2000],
        },
        "reference_notes": [
            "Cast-iron segmented body ~61 mm diameter, ~100 mm body height, ~0.77 kg",
            "Brass filler plug and base plug, steel striker lever, safety pin with split ring pull",
            "Grenade contract: no muzzle/ejection/sights; sockets cover handle, lever pivot and pin pull",
        ],
    }
    return {"nodes": nodes, "sockets": sockets, "meta": meta}


BUILDERS = {
    "smle_no1_mk3": build_smle,
    "gewehr_98": build_gew98,
    "mills_no5": build_mills,
}
