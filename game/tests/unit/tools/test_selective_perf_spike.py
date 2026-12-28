"""Tests for the selective-rendering spike bench runner helpers."""

from __future__ import annotations

import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[4]
TOOLS_DIR = REPO_ROOT / "tools" / "perf_spike"
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import run_selective_perf as runner  # noqa: E402


def test_build_probe_args_includes_mode_and_overrides(tmp_path):
    args = runner.build_probe_args(
        "godot",
        "baseline",
        tmp_path / "out.json",
        width=1600,
        height=900,
        frames=30,
        warmup=5,
        stations="a,b",
        timeout=60,
    )
    assert args[:5] == ["godot", "--path", str(runner.REPO_ROOT), "--script", runner.PROBE_SCRIPT]
    assert "--mode=baseline" in args
    assert f"--out={tmp_path / 'out.json'}" in args
    assert "--width=1600" in args
    assert "--height=900" in args
    assert "--frames=30" in args
    assert "--warmup=5" in args
    assert "--stations=a,b" in args


def test_normalize_probe_result_accepts_valid_and_detects_gpu_skip():
    raw = {"schema": runner.PROBE_SCHEMA, "ok": True, "errors": [], "results": {"a": 1}}
    status, result, error = runner.normalize_probe_result("baseline", raw, returncode=0, output="")
    assert status == "ok"
    assert result is raw
    assert error is None

    status2, result2, error2 = runner.normalize_probe_result(
        "baseline", None, returncode=1, output="Vulkan initialization failed"
    )
    assert status2 == "gpu_unavailable"
    assert result2 is None
    assert error2 is None

    status3, _, error3 = runner.normalize_probe_result(
        "baseline", {"schema": "wrong"}, returncode=0, output=""
    )
    assert status3 == "error"
    assert "schema" in (error3 or "")

    status4, _, error4 = runner.normalize_probe_result(
        "baseline", {"schema": runner.PROBE_SCHEMA, "ok": False, "errors": ["boom"]}, returncode=0, output=""
    )
    assert status4 == "error"
    assert "boom" in (error4 or "")


def test_merge_mode_results_combines_results_and_metadata():
    modes = {
        "baseline": {
            "schema": runner.PROBE_SCHEMA,
            "ok": True,
            "gpu": "GPU",
            "renderer": "forward_plus",
            "godot": "4.8",
            "errors": [],
            "results": {"baseline": {"nml": {}}},
        },
        "cpu": {
            "schema": runner.PROBE_SCHEMA,
            "ok": True,
            "gpu": "GPU",
            "renderer": "forward_plus",
            "godot": "4.8",
            "errors": [],
            "results": {"cpu": {"advance_total_240f": {"avg_ms": 10.0}}},
        },
    }
    combined = runner.merge_mode_results(modes, metadata={"width": 1920})
    assert combined["schema"] == runner.RUN_SCHEMA
    assert combined["ok"] is True
    assert combined["metadata"]["gpu"] == "GPU"
    assert combined["metadata"]["width"] == 1920
    assert set(combined["results"]) == {"baseline", "cpu"}
    summary = runner.format_summary(combined)
    assert "Janus WW1 selective-rendering perf spike" in summary
    assert "cpu advance" in summary


def test_detect_skip_reason_paths(monkeypatch):
    monkeypatch.delenv("JANUS_PERF_SKIP", raising=False)
    monkeypatch.delenv("JANUS_PERF_HEADLESS", raising=False)
    assert runner.detect_skip_reason(None, headless_flag=True) is not None
    assert runner.detect_skip_reason(None, headless_flag=False) is not None
    monkeypatch.setenv("JANUS_PERF_SKIP", "1")
    assert runner.detect_skip_reason("godot", headless_flag=False) is not None
