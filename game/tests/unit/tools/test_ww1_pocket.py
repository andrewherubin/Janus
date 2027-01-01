"""Tests for the deterministic WW1 Juniper Trench 256 m pocket compiler/validator."""

from __future__ import annotations

import json
import math
import os
import sys
from pathlib import Path
from typing import Any, Dict, List

import pytest

REPO_ROOT = Path(__file__).resolve().parents[4]
ART_DIR = REPO_ROOT / "tools" / "ww1_art"
if str(ART_DIR) not in sys.path:
    sys.path.insert(0, str(ART_DIR))

import build_pocket as bp  # noqa: E402
import pocket_field as pf  # noqa: E402
import pocket_layout as pl  # noqa: E402
import verify_pocket as vp  # noqa: E402

POCKET_DIR = REPO_ROOT / "game" / "assets" / "eras" / "ww1" / "pocket"
KIT_DIR = REPO_ROOT / "game" / "assets" / "eras" / "ww1" / "trench_kit"


def _read_json(name: str) -> Dict[str, Any]:
    return json.loads((POCKET_DIR / name).read_text(encoding="utf-8"))


def _field() -> pf.Field:
    return pf.Field(
        (POCKET_DIR / "pocket.height16.bin").read_bytes(),
        (POCKET_DIR / "pocket.strip.bin").read_bytes(),
    )


def test_pocket_static_verification_and_budgets() -> None:
    errors, summary = vp.verify_static(POCKET_DIR, KIT_DIR)
    assert errors == []
    assert summary["terrain_tris"] <= 150000
    assert summary["render_total_tris"] <= 300000
    assert summary["shadow_tris_est"] <= 250000
    assert summary["chunks"] == 20
    assert summary["shader_fetches"] <= 8
    assert summary["kit_instances"] <= 8000
    assert summary["kit_modules_used"] >= 40
    assert summary["side_counts"]["british_commonwealth"] == summary["side_counts"]["german_empire"]
    assert summary["side_counts"]["british_commonwealth"] > 400
    assert summary["symmetry_max_y_replay_m"] < 0.6
    assert summary["grounding_worst_float_m"] <= 0.40
    assert summary["grounding_worst_bury_m"] >= -1.20
    assert summary["walk_samples"] >= 2000
    assert summary["walk_clearance_violations"] == 0
    assert summary["crossing_lane_ok"] is True
    assert summary["sunken_road_ok"] is True
    assert summary["cellars_ok"] is True
    measured = summary["trench_measured"]
    assert 2.1 <= measured["bay_depth_median_m"] <= 2.5
    assert 1.0 <= measured["floor_width_median_m"] <= 1.35
    assert measured["fire_step_max_m"] <= 0.34
    assert 5.0 <= measured["traverse_spacing_median_m"] <= 7.0
    meta = _read_json("pocket.meta.json")
    assert "timings" not in meta and "total_build_s" not in meta
    assert meta["strip"]["strip_junction_wall_backfaces"] > 0
    assert meta["strip"]["strip_fallback_tris"] > 0


def test_pocket_meta_and_network_symmetry() -> None:
    meta = _read_json("pocket.meta.json")
    bounds = meta["bounds"]
    assert (bounds["x_min"], bounds["x_max"]) == (-128.0, 128.0)
    assert (bounds["z_min"], bounds["z_max"]) == (-160.0, 160.0)
    assert bounds["nominal_playable_pocket_m"] == 256
    assert meta["sides"]["player_sides"] == ["british_commonwealth", "german_empire"]
    assert meta["symmetry"]["matrix"] == [[-1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, -1.0]]

    sp = pf.spec()
    ids = [p.id for p in sp.polylines]
    by_id = {p.id: p for p in sp.polylines}
    assert ids == [p["id"] for p in meta["trench"]["polylines"]]
    for pid in ids:
        if not pid.startswith("british_"):
            continue
        twin = by_id["german_" + pid[len("british_"):]]
        mirrored = pf.mirror_polyline(by_id[pid])
        assert len(mirrored.points) == len(twin.points)
        for (mx, mz), (tx, tz) in zip(mirrored.points, twin.points):
            assert abs(mx - tx) < 0.05 and abs(mz - tz) < 0.05
        assert list(mirrored.kinds) == list(twin.kinds)

    craters = {(round(c.cx, 2), round(c.cz, 2)): c for c in sp.craters if c.tag.startswith("lane_")}
    assert len(craters) >= 20
    gap_a = next(c for c in sp.craters if math.hypot(c.cx - 58.0, c.cz - 60.0) < 0.05)
    gap_b = next(c for c in sp.craters if math.hypot(c.cx + 58.0, c.cz + 60.0) < 0.05)
    assert gap_a.fill > 0.0 and gap_b.fill > 0.0
    assert abs(gap_a.radius - gap_b.radius) < 1e-6
    assert abs(gap_a.depth - gap_b.depth) < 1e-6

    # sunken road is depressed below its banks; both cellars are excavated below grade
    assert pf.road_eval(0.0, 0.0)[0] < -1.0
    for cell in meta["cellars"]:
        delta = pf.cellar_delta(cell["x"], cell["z"])
        assert delta <= -1.2, (cell["id"], delta)
        floor_h = _field().ground_height(cell["x"], cell["z"])
        assert math.isfinite(floor_h)

    # deterministic mirror helpers
    for x, z in ((12.5, -33.25), (-64.0, 88.0), (0.0, 0.0)):
        assert pf.mirror_xz(x, z) == (-x, -z)
        rx, rz = pf.rot2(x, z, math.pi)
        assert abs(rx + x) < 1e-9 and abs(rz + z) < 1e-9
        rx90, rz90 = pf.rot2(x, z, math.pi / 2.0)
        assert abs(rx90 - z) < 1e-9 and abs(rz90 + x) < 1e-9
        rx0, rz0 = pf.rot2(x, z, 0.0)
        assert abs(rx0 - x) < 1e-9 and abs(rz0 - z) < 1e-9
    # terrain base field (spurs/micro relief) is mirror-symmetric
    for x, z in ((33.3, -71.2), (-101.4, 142.8), (5.5, 12.25)):
        assert abs(pf.base_spur(x, z) - pf.base_spur(-x, -z)) < 1e-9
        assert abs(pf.micro_sym(x, z) - pf.micro_sym(-x, -z)) < 1e-9


def test_pocket_fixtures_match_runtime_field() -> None:
    fixtures = _read_json("pocket.fixtures.json")
    assert fixtures["schema"] == "janus-ww1-pocket-fixtures-v1"
    assert fixtures["bounds"] == {"x_min": -128.0, "x_max": 128.0, "z_min": -160.0, "z_max": 160.0}
    samples: List[Dict[str, Any]] = fixtures["samples"]
    assert len(samples) >= 300
    field = _field()
    worst = {"height": 0.0, "terrain": 0.0, "strip": 0.0, "ground": 0.0, "slope": 0.0}
    kinds = set()
    for sample in samples:
        x, z = float(sample["x"]), float(sample["z"])
        kinds.add(str(sample["kind"]))
        assert abs(field.height_bilinear(x, z) - float(sample["height"])) <= 2e-3
        assert abs(field.terrain_height(x, z) - float(sample["terrain"])) <= 2e-3
        expected_strip = sample["strip"]
        actual_strip = field.strip_height(x, z)
        if expected_strip is None:
            assert math.isnan(actual_strip), (x, z, actual_strip)
        else:
            assert not math.isnan(actual_strip)
            assert abs(actual_strip - float(expected_strip)) <= 3e-3
        assert abs(field.ground_height(x, z) - float(sample["ground"])) <= 3e-3
        assert abs(field.slope_deg(x, z) - float(sample["slope_deg"])) <= 0.06
        expected_source = "strip" if expected_strip is not None else "terrain"
        assert field.ground_source(x, z) == expected_source
        worst["height"] = max(worst["height"], abs(field.height_bilinear(x, z) - float(sample["height"])))
        worst["terrain"] = max(worst["terrain"], abs(field.terrain_height(x, z) - float(sample["terrain"])))
        if expected_strip is not None:
            worst["strip"] = max(worst["strip"], abs(actual_strip - float(expected_strip)))
        worst["ground"] = max(worst["ground"], abs(field.ground_height(x, z) - float(sample["ground"])))
        worst["slope"] = max(worst["slope"], abs(field.slope_deg(x, z) - float(sample["slope_deg"])))
    assert {"lattice", "anchor"}.issubset(kinds)
    assert worst["height"] <= 2e-3 and worst["terrain"] <= 2e-3
    assert worst["ground"] <= 3e-3 and worst["slope"] <= 0.06


def test_pocket_kit_layout_rebuild_matches_committed() -> None:
    committed = (POCKET_DIR / "pocket_kit.json").read_text(encoding="utf-8")
    layout = pl.build_kit_layout(_field())
    rebuilt = json.dumps(layout, separators=(",", ":")) + "\n"
    assert rebuilt == committed
    assert layout["schema"] == "janus-ww1-pocket-kit-v1"
    assert layout["symmetry"]["map"] == "(x, y, z) -> (-x, y, -z)"
    assert layout["instance_count"] == len(layout["instances"]) <= 8000
    assert layout["side_counts"] == {"british_commonwealth": 487, "german_empire": 487, "neutral": 259}
    manifest = json.loads((KIT_DIR / "manifest.json").read_text(encoding="utf-8"))
    manifest_ids = {m["id"] for m in manifest["modules"]}
    assert set(layout["module_counts"]).issubset(manifest_ids)
    assert len(layout["module_counts"]) >= 40
    assert layout["module_counts"]["duckboard_2p4_a"] > 50
    assert layout["module_counts"]["sandbag_parapet_4m"] > 20
    assert layout["triangle_total_lod0"] < 700000
    assert layout["shadow_triangle_total"] < 350000

    # deterministic traversal anchors: 12 ladders + 6 vaults, both sides present
    kinds: Dict[str, int] = {}
    for anchor in layout["traversal_anchors"]:
        kinds[anchor["kind"]] = kinds.get(anchor["kind"], 0) + 1
    assert kinds == {"ladder": 12, "vault": 6}
    assert {a["side"] for a in layout["traversal_anchors"]} == {"british_commonwealth", "german_empire"}
    assert len(layout["wire_gaps"]) == 2


def test_pocket_kit_side_symmetry_and_walk_corridor() -> None:
    layout = _read_json("pocket_kit.json")
    instances: List[Dict[str, Any]] = layout["instances"]
    british = [i for i in instances if i["side"] == "british_commonwealth"]
    german = [i for i in instances if i["side"] == "german_empire"]
    assert len(british) == len(german) == 487

    index: Dict[tuple, List[Dict[str, Any]]] = {}
    for inst in german:
        p = inst["p"]
        key = (inst["m"], int(round(-p[0] * 20.0)), int(round(-p[2] * 20.0)))
        index.setdefault(key, []).append(inst)
    unmatched = 0
    for inst in british:
        p = inst["p"]
        b = inst["b"]
        expected = [-b[0], b[1], -b[2], -b[3], b[4], -b[5], -b[6], b[7], -b[8]]
        candidates = index.get((inst["m"], int(round(p[0] * 20.0)), int(round(p[2] * 20.0))), [])
        matched = any(
            abs(c["p"][1] - p[1]) <= 0.6
            and all(abs(c["b"][k] - expected[k]) <= 0.004 for k in range(9))
            for c in candidates
        )
        if not matched:
            unmatched += 1
    assert unmatched == 0

    # every walkable corridor sample sits on strip mesh (no uncovered sliver holes)
    field = _field()
    sp = pf.spec()
    ranges = layout["walk_ranges"]
    checked = 0
    for polyline in sp.polylines:
        for s0, s1 in ranges.get(polyline.id, []):
            s = float(s0)
            while s <= float(s1) + 1e-9:
                x, z, _tx, _tz = pf.polyline_sample(polyline.points, s)
                assert not math.isnan(field.strip_height(x, z)), (polyline.id, x, z)
                checked += 1
                s += 2.0
    assert checked > 500
    for inst in instances:
        x, _y, z = inst["p"]
        assert -128.0 <= x <= 128.0 and -160.0 <= z <= 160.0
        assert math.isfinite(field.ground_height(x, z))


def test_pocket_strip_covers_terrain_holes_from_above() -> None:
    # Regression: terrain chunks skip cells touching corridor cuts, so every
    # sample inside a hole cell must be covered by a front-facing strip triangle
    # (a warped/back-facing strip quad used to expose sky in the overview).
    strip = (POCKET_DIR / "pocket.strip.bin").read_bytes()
    vcount, icount = int.from_bytes(strip[4:8], "little"), int.from_bytes(strip[8:12], "little")
    import struct

    posf = struct.unpack(f"<{vcount * 3}f", strip[12:12 + vcount * 12])
    off = 12 + vcount * 12 + vcount * 12 + vcount * 16
    idx = struct.unpack(f"<{icount}I", strip[off:off + icount * 4])

    def tri(t: int) -> List[tuple]:
        return [tuple(posf[idx[t * 3 + k] * 3:idx[t * 3 + k] * 3 + 3]) for k in range(3)]

    front: Dict[tuple, List[int]] = {}
    tris: List[tuple] = []
    for t in range(icount // 3):
        a, b, c = tri(t)
        ny = (b[2] - a[2]) * (c[0] - a[0]) - (b[0] - a[0]) * (c[2] - a[2])
        if ny >= -1e-7:
            continue
        ti = len(tris)
        tris.append((a, b, c))
        for gx in range(int(math.floor(min(a[0], b[0], c[0]))), int(math.floor(max(a[0], b[0], c[0]))) + 1):
            for gz in range(int(math.floor(min(a[2], b[2], c[2]))), int(math.floor(max(a[2], b[2], c[2]))) + 1):
                front.setdefault((gx, gz), []).append(ti)

    def covered(px: float, pz: float) -> bool:
        for ti in front.get((int(math.floor(px)), int(math.floor(pz))), []):
            a, b, c = tris[ti]
            det = (b[2] - c[2]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[2] - c[2])
            if abs(det) < 1e-12:
                continue
            u = ((b[2] - c[2]) * (px - c[0]) + (c[0] - b[0]) * (pz - c[2])) / det
            v = ((c[2] - a[2]) * (px - c[0]) + (a[0] - c[0]) * (pz - c[2])) / det
            w = 1.0 - u - v
            if u >= -1e-4 and v >= -1e-4 and w >= -1e-4:
                return True
        return False

    holes = 0
    for j in range(pf.MESH_NZ - 1):
        z0 = pf.Z_MIN + j * pf.MESH_CELL
        for i in range(pf.MESH_NX - 1):
            x0 = pf.X_MIN + i * pf.MESH_CELL
            if not pf.cell_in_cut(x0, z0, pf.MESH_CELL):
                continue
            for a in range(5):
                for b in range(5):
                    if not covered(x0 + a * 0.25 * pf.MESH_CELL, z0 + b * 0.25 * pf.MESH_CELL):
                        holes += 1
    assert holes == 0, f"{holes} uncovered strip samples over terrain hole cells"


@pytest.mark.skipif(
    os.environ.get("JANUS_POCKET_REBUILD") != "1",
    reason="slow deterministic full compiler rebuild; set JANUS_POCKET_REBUILD=1 to run",
)
def test_pocket_full_rebuild_is_byte_identical(tmp_path: Path) -> None:
    out_dir = tmp_path / "pocket"
    meta = bp.build_all(out_dir)
    assert meta["render_grid"]["terrain_tris"] <= 150000
    committed = sorted(p.name for p in POCKET_DIR.iterdir() if p.is_file())
    built = sorted(p.name for p in out_dir.iterdir() if p.is_file())
    assert built == committed
    for name in committed:
        assert (out_dir / name).read_bytes() == (POCKET_DIR / name).read_bytes(), name
    errors, _summary = vp.verify_static(out_dir, KIT_DIR)
    assert errors == []
