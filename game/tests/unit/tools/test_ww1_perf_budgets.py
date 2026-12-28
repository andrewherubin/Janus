"""Tests for the deterministic WW1 structural performance budget validator."""

from __future__ import annotations

import json
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[4]
PERF_TOOLS_DIR = REPO_ROOT / "tools" / "ww1_perf"
if str(PERF_TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(PERF_TOOLS_DIR))

import validate_perf_budgets as budgets  # noqa: E402


def _standards() -> dict:
    return json.loads((REPO_ROOT / "docs/design/ww1_standards.json").read_text(encoding="utf-8"))


def _valid_baseline() -> dict:
    station = {
        "station": "inside_trench_bay",
        "avg_ms": 6.0,
        "median_ms": 5.9,
        "p95_ms": 7.0,
        "p99_ms": 7.5,
        "avg_fps": 160.0,
        "one_percent_low_fps": 120.0,
        "draw_calls_avg": 400.0,
        "draw_calls_max": 460,
        "primitives_avg": 1_400_000,
        "primitives_max": 1_450_000,
        "objects_avg": 600.0,
        "objects_max": 650,
        "video_mem_mb": 588.5,
        "texture_mem_mb": 514.0,
        "buffer_mem_mb": 39.4,
        "process_ms_avg": 2.0,
        "physics_ms_avg": 1.0,
        "active_nodes": 900,
    }
    stations = []
    for name in budgets.EXPECTED_STATIONS:
        item = dict(station)
        item["station"] = name
        stations.append(item)
    return {
        "schema": "janus-perf-probe-v1",
        "skipped": False,
        "metadata": {
            "width": 1920,
            "height": 1080,
            "tier": "High",
            "vsync": False,
            "warmup_frames": 24,
            "measured_frames": 150,
            "gpu": "NVIDIA GeForce GTX 1070 Ti",
            "godot_version": "4.8.stable.official",
            "date_utc": "2026-12-27T00:00:00+00:00",
            "caveats": ["test fixture"],
        },
        "stations": stations,
    }


def test_committed_ww1_lookdev_passes_structural_budgets():
    result = budgets.validate_perf_budgets(REPO_ROOT)
    assert result["ok"], result["errors"]
    summary = result["summary"]
    assert summary["terrain_tris"] <= 150_000
    assert summary["terrain_render_tris"] <= 150_000
    assert summary["terrain_shader_fetches"] <= 8
    assert summary["terrain_shadow_tris_est"] <= 250_000
    assert summary["kit_modules"] >= 30
    assert summary["kit_palette_materials"] <= 50
    assert summary["character_lods_checked"] == 8
    assert summary["weapon_lods_checked"] == 9
    assert summary["integrated_bay"]["mesh_new_calls"] <= 5
    assert summary["integrated_bay"]["binary_mesh_loads"] <= 5
    assert summary["station_list_count"] == 8


def test_terrain_shader_budget_rejects_fetch_fbm_and_transparency():
    standards = _standards()
    good = (REPO_ROOT / "game/shaders/ww1/terrain_ww1.gdshader").read_text(encoding="utf-8")
    errors: list[str] = []
    info = budgets.check_terrain_shader(good, standards, errors)
    assert not errors
    assert info["fetches"] <= 8

    extra_fetch = good.replace("void fragment() {", "void fragment() {\n\tvec4 extra = texture(hero_albedo, vec2(0.5));")
    errors = []
    budgets.check_terrain_shader(extra_fetch, standards, errors)
    assert any("texture fetches" in e for e in errors)

    with_fbm = good.replace("void fragment() {", "float fbm(vec2 p) { return 0.0; }\nvoid fragment() {")
    errors = []
    budgets.check_terrain_shader(with_fbm, standards, errors)
    assert any("fbm" in e for e in errors)

    transparent = good.replace("depth_draw_opaque", "depth_draw_never")
    errors = []
    budgets.check_terrain_shader(transparent, standards, errors)
    assert any("depth_draw_opaque" in e for e in errors)

    discard = good.replace("void fragment() {", "void fragment() {\n\tif (true) discard;")
    errors = []
    budgets.check_terrain_shader(discard, standards, errors)
    assert any("discard" in e for e in errors)


def test_integrated_bay_source_budget_rejects_overlays_and_material_explosion():
    standards = _standards()
    good = (REPO_ROOT / "lookdev/integrated_bay/integrated_bay_lab.gd").read_text(encoding="utf-8")
    errors: list[str] = []
    budgets.check_integrated_bay_source(good, standards, palette_count=9, errors=errors)
    assert not errors

    overlay = good + "\nfunc _spawn_overlay() -> void:\n\tvar m: MeshInstance3D = MeshInstance3D.new()\n\tvar mat := StandardMaterial3D.new()\n\tm.material_override = mat\n"
    errors = []
    budgets.check_integrated_bay_source(overlay, standards, palette_count=9, errors=errors)
    assert any("MeshInstance3D" in e for e in errors)
    assert any("disallowed function _spawn_overlay" in e for e in errors)

    banned = good + "\nvar _legacy_overlay := \"ground_patch\"\n"
    errors = []
    budgets.check_integrated_bay_source(banned, standards, palette_count=9, errors=errors)
    assert any("ground_patch" in e for e in errors)

    errors = []
    budgets.check_integrated_bay_source(good.replace("_kit_mats = {}", "_kit_mats = {}\n# _kit_mats"), standards, palette_count=60, errors=errors)
    assert any("world palette cap" in e for e in errors)

    mesh_heavy = good + "\nfunc _extra() -> void:\n\tvar m: MeshInstance3D = MeshInstance3D.new()\n"
    errors = []
    budgets.check_integrated_bay_source(mesh_heavy, standards, palette_count=9, errors=errors)
    assert any("MeshInstance3D" in e for e in errors)


def test_baseline_budget_validation_passes_and_rejects_regressions():
    standards = _standards()
    data = _valid_baseline()
    errors: list[str] = []
    info = budgets.check_baseline(data, standards, errors)
    assert not errors, errors
    assert info["stations"] == 8

    slow = _valid_baseline()
    slow["stations"][0]["avg_ms"] = 20.0
    errors = []
    budgets.check_baseline(slow, standards, errors)
    assert any("avg_ms exceeds" in e for e in errors)

    missing = _valid_baseline()
    missing["stations"].pop()
    errors = []
    budgets.check_baseline(missing, standards, errors)
    assert any("8 stations" in e or "station names" in e for e in errors)

    vsync = _valid_baseline()
    vsync["metadata"]["vsync"] = True
    errors = []
    budgets.check_baseline(vsync, standards, errors)
    assert any("vsync off" in e for e in errors)

    drawy = _valid_baseline()
    drawy["stations"][1]["draw_calls_avg"] = 900.0
    errors = []
    budgets.check_baseline(drawy, standards, errors)
    assert any("avg draw calls" in e for e in errors)


def test_validator_cli_and_inconsistent_standards_fail_fast(tmp_path):
    assert budgets.main(["--repo-root", str(REPO_ROOT)]) == 0
    (tmp_path / "docs" / "design").mkdir(parents=True)
    standards = _standards()
    standards["terrain"]["shader_texture_samples_max"] = 12
    (tmp_path / "docs/design/ww1_standards.json").write_text(json.dumps(standards), encoding="utf-8")
    result = budgets.validate_perf_budgets(tmp_path)
    assert not result["ok"]
    assert any("missing" in e or "shader" in e for e in result["errors"])
