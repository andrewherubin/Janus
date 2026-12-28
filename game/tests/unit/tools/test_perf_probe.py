"""Tests for tools/perf_probe.py station loading, comparison and skip paths."""

from __future__ import annotations

import json
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[4]
TOOLS_DIR = REPO_ROOT / "tools"
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import perf_probe  # noqa: E402


def _station(name: str, **overrides) -> dict:
    station = {
        "station": name,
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
    station.update(overrides)
    return station


def _result(stations: list[dict]) -> dict:
    return {
        "schema": "janus-perf-probe-v1",
        "skipped": False,
        "metadata": {
            "scene_id": "integrated_bay",
            "scene": "res://lookdev/integrated_bay/integrated_bay.tscn",
            "godot_version": "4.8.stable.official",
            "gpu": "NVIDIA GeForce GTX 1070 Ti",
            "renderer": "forward_plus",
            "width": 1920,
            "height": 1080,
            "tier": "High",
            "vsync": False,
            "warmup_frames": 24,
            "measured_frames": 150,
            "repo_commit": "d877017",
            "repo_dirty": False,
            "date_utc": "2026-12-27T00:00:00+00:00",
            "caveats": ["test"],
        },
        "stations": stations,
    }


def test_default_station_file_defines_all_integrated_bay_stations():
    config = perf_probe._load_stations_file(REPO_ROOT / "tools/perf/stations/integrated_bay.json")
    assert config["schema"] == "janus-perf-stations-v1"
    assert config["scene"] == "res://lookdev/integrated_bay/integrated_bay.tscn"
    assert config["width"] == 1920
    assert config["height"] == 1080
    assert config["tier"] == "High"
    assert config["vsync"] is False
    assert config["warmup_frames"] == 24
    assert config["measured_frames"] == 150
    assert [s["name"] for s in config["stations"]] == [
        "inside_trench_bay",
        "over_the_top",
        "nml_combat",
        "duo_closeup",
        "weapons_gear",
        "first_person_trench",
        "bay1_dugout",
        "overview_bay",
    ]
    assert all(s["intent"] for s in config["stations"])
    assert config["caveats"]


def test_station_file_validation_rejects_bad_schema_and_duplicates(tmp_path):
    bad = tmp_path / "bad.json"
    bad.write_text(json.dumps({"schema": "nope", "scene": "res://x.tscn", "stations": ["a"]}), encoding="utf-8")
    try:
        perf_probe._load_stations_file(bad)
        assert False, "expected ValueError"
    except ValueError as exc:
        assert "schema" in str(exc)

    duplicate = tmp_path / "dup.json"
    duplicate.write_text(
        json.dumps(
            {
                "schema": "janus-perf-stations-v1",
                "scene": "res://x.tscn",
                "stations": [{"name": "a"}, {"name": "a"}],
            }
        ),
        encoding="utf-8",
    )
    try:
        perf_probe._load_stations_file(duplicate)
        assert False, "expected ValueError"
    except ValueError as exc:
        assert "duplicate" in str(exc)


def test_compare_results_enforces_avg_p95_draw_and_primitive_tolerances():
    names = ["a", "b"]
    baseline = _result([_station(name) for name in names])
    current_pass = _result(
        [
            _station("a", avg_ms=6.5, p95_ms=7.9, draw_calls_avg=430.0, primitives_avg=1_500_000),
            _station("b", avg_ms=5.5, p95_ms=6.0, draw_calls_avg=350.0, primitives_avg=1_200_000),
        ]
    )
    result = perf_probe.compare_results(current_pass, baseline)
    assert result["ok"], result["failures"]
    assert len(result["rows"]) == 8

    current_fail = _result([_station("a", avg_ms=6.7), _station("b", p95_ms=8.1)])
    failing = perf_probe.compare_results(current_fail, baseline)
    assert not failing["ok"]
    joined = " | ".join(failing["failures"])
    assert "a: avg_ms" in joined
    assert "b: p95_ms" in joined

    draw = perf_probe.compare_results(_result([_station("a", draw_calls_avg=450.0), _station("b")]), baseline)
    assert not draw["ok"]
    assert any("draw_calls_avg" in f for f in draw["failures"])

    prims = perf_probe.compare_results(_result([_station("a", primitives_avg=1_600_000), _station("b")]), baseline)
    assert not prims["ok"]
    assert any("primitives_avg" in f for f in prims["failures"])

    missing = perf_probe.compare_results(_result([_station("a")]), baseline)
    assert not missing["ok"]
    assert any("missing from current" in f for f in missing["failures"])

    extra = perf_probe.compare_results(_result([_station("a"), _station("b"), _station("c")]), baseline)
    assert extra["ok"]
    assert extra["extra_stations"] == ["c"]

    custom = perf_probe.compare_results(
        _result([_station("a", avg_ms=6.7), _station("b")]), baseline, {"avg_ms": 20.0}
    )
    assert custom["ok"]


def test_summary_and_skip_detection_headless_safe(tmp_path):
    skipped = {
        "schema": "janus-perf-probe-v1",
        "skipped": True,
        "skip_reason": "no display server (headless environment)",
    }
    assert "SKIP perf probe" in perf_probe.format_summary(skipped)

    result = _result([_station("inside_trench_bay")])
    summary = perf_probe.format_summary(result)
    assert "inside_trench_bay" in summary
    assert "avg ms" in summary
    assert "NVIDIA GeForce GTX 1070 Ti" in summary
    assert "1920x1080" in summary
    assert "vsync: False" in summary

    missing_godot = str(tmp_path / "missing_godot.exe")
    assert "Godot 4.8 executable not found" in (perf_probe.detect_skip_reason(missing_godot, platform_name="win32", env={}) or "")
    fake_godot = tmp_path / "godot.exe"
    fake_godot.write_text("", encoding="utf-8")
    assert perf_probe.detect_skip_reason(str(fake_godot), platform_name="win32", env={}) is None
    assert "no display server" in (perf_probe.detect_skip_reason(str(fake_godot), platform_name="linux", env={}) or "")
    assert perf_probe.detect_skip_reason(str(fake_godot), platform_name="linux", env={"DISPLAY": ":0"}) is None
    assert "headless" in (perf_probe.detect_skip_reason(str(fake_godot), headless_flag=True, env={}) or "")
    assert perf_probe.detect_skip_reason(str(fake_godot), platform_name="win32", env={"JANUS_PERF_SKIP": "1"}) is not None

    out_dir = tmp_path / "probe_out"
    code = perf_probe.main(["--godot", missing_godot, "--out", str(out_dir)])
    assert code == 0
    data = json.loads((out_dir / "perf_probe.json").read_text(encoding="utf-8"))
    assert data["skipped"] is True
    assert "Godot" in data["skip_reason"] or "display" in data["skip_reason"]
    assert "SKIP perf probe" in (out_dir / "summary.txt").read_text(encoding="utf-8")
