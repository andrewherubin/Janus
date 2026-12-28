"""Optional local bench runner for the WW1 selective-rendering spike probe.

Runs one short-lived Forward+ Godot process per probe mode (baseline, ablations,
cpu, scaling, chunking, fx, ui_backdrop, occlusion), merges the per-mode JSON
results and writes a combined JSON plus a short summary. Skips cleanly on
headless/no-GPU machines (exit code 0). Never runs in CI.
"""

from __future__ import annotations

import argparse
import ctypes
import datetime as _dt
import json
import os
import platform
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any, Dict, Iterable, List, Optional, Tuple

REPO_ROOT = Path(__file__).resolve().parents[2]
PROBE_SCRIPT = "res://lookdev/perf_spike/trench_selective_perf_probe.gd"
PROBE_SCHEMA = "janus-ww1-selective-perf-spike-v1"
RUN_SCHEMA = "janus-ww1-selective-perf-spike-run-v1"
DEFAULT_MODES = (
    "baseline",
    "ablations",
    "cpu",
    "scaling",
    "chunking",
    "fx",
    "ui_backdrop",
    "occlusion",
)
_GPU_SKIP_PATTERNS = (
    "unable to initialize video driver",
    "failed to create window",
    "no display server",
    "cannot open display",
    "could not initialize vulkan",
    "unable to initialize vulkan",
    "vulkan initialization failed",
    "failed to initialize rendering",
    "renderingdevice",
    "dummy renderer",
)


def _utc_now() -> str:
    return _dt.datetime.now(_dt.timezone.utc).replace(microsecond=0).isoformat()


def resolve_godot(explicit: Optional[str]) -> Optional[str]:
    for candidate in (explicit, os.environ.get("GODOT_BIN")):
        if candidate:
            path = Path(candidate)
            return str(path) if path.is_file() else None
    for name in ("godot", "godot4", "godot4.8", "godot4.8-stable"):
        found = shutil.which(name)
        if found:
            return found
    return None


def detect_skip_reason(godot_path: Optional[str], *, headless_flag: bool = False) -> Optional[str]:
    if os.environ.get("JANUS_PERF_SKIP") or os.environ.get("JANUS_PERF_HEADLESS"):
        return "JANUS_PERF_SKIP/JANUS_PERF_HEADLESS is set"
    if headless_flag:
        return "headless/no-GPU run requested"
    if not godot_path or not Path(godot_path).is_file():
        return "Godot 4.8 executable not found (set GODOT_BIN or pass --godot)"
    return None


def build_probe_args(
    godot: str,
    mode: str,
    out_path: Path,
    *,
    width: int,
    height: int,
    frames: int,
    warmup: int,
    stations: Optional[str],
    timeout: int,
) -> List[str]:
    args = [
        godot,
        "--path",
        str(REPO_ROOT),
        "--script",
        PROBE_SCRIPT,
        "--",
        f"--mode={mode}",
        f"--out={out_path}",
        f"--width={width}",
        f"--height={height}",
        f"--frames={frames}",
        f"--warmup={warmup}",
    ]
    if stations:
        args.append(f"--stations={stations}")
    return args


def normalize_probe_result(mode: str, raw: Any, *, returncode: int, output: str) -> Tuple[str, Optional[Dict[str, Any]], Optional[str]]:
    if returncode != 0:
        lower = output.lower()
        if any(pattern in lower for pattern in _GPU_SKIP_PATTERNS):
            return "gpu_unavailable", None, None
        tail = "\n".join(output.splitlines()[-12:])
        return "error", None, f"mode {mode} exited {returncode}: {tail}"
    if not isinstance(raw, dict):
        return "error", None, f"mode {mode} produced non-object JSON"
    if raw.get("schema") != PROBE_SCHEMA:
        return "error", None, f"mode {mode} schema mismatch: {raw.get('schema')!r}"
    if not bool(raw.get("ok", False)):
        errors = raw.get("errors", [])
        return "error", None, f"mode {mode} reported errors: {errors}"
    return "ok", raw, None


def merge_mode_results(
    mode_results: Dict[str, Dict[str, Any]],
    *,
    metadata: Dict[str, Any],
) -> Dict[str, Any]:
    combined_results: Dict[str, Any] = {}
    gpu = ""
    renderer = ""
    godot = ""
    errors: List[str] = []
    for mode in DEFAULT_MODES:
        if mode not in mode_results:
            continue
        raw = mode_results[mode]
        if not gpu and raw.get("gpu"):
            gpu = str(raw.get("gpu"))
        if not renderer and raw.get("renderer"):
            renderer = str(raw.get("renderer"))
        if not godot and raw.get("godot"):
            godot = str(raw.get("godot"))
        results = raw.get("results", {})
        if isinstance(results, dict):
            combined_results.update(results)
        for err in raw.get("errors", []) or []:
            errors.append(f"{mode}: {err}")
    meta = dict(metadata)
    meta.update({"gpu": gpu, "renderer": renderer, "godot": godot})
    return {
        "schema": RUN_SCHEMA,
        "ok": not errors,
        "errors": errors,
        "metadata": meta,
        "results": combined_results,
    }


def format_summary(combined: Dict[str, Any]) -> str:
    meta = combined.get("metadata", {})
    lines = [
        "Janus WW1 selective-rendering perf spike",
        f"  gpu: {meta.get('gpu', '')}  renderer: {meta.get('renderer', '')}  godot: {meta.get('godot', '')}",
        f"  size: {meta.get('width')}x{meta.get('height')}  date: {meta.get('date_utc', '')}",
    ]
    baseline = combined.get("results", {}).get("baseline", {})
    if isinstance(baseline, dict):
        for name, rec in baseline.items():
            live = rec.get("live", {}) if isinstance(rec, dict) else {}
            if live:
                lines.append(
                    f"  {name:<26} avg {live.get('avg_ms', 0):>7.3f} ms  p95 {live.get('p95_ms', 0):>7.3f}  "
                    f"draws {live.get('draw_calls_avg', 0):>6.1f}  prims {live.get('primitives_avg', 0):>9}"
                )
    cpu = combined.get("results", {}).get("cpu", {})
    if isinstance(cpu, dict) and cpu.get("advance_total_240f"):
        tot = cpu["advance_total_240f"]
        lines.append(
            f"  cpu advance avg {tot.get('avg_ms', 0):.3f} ms p95 {tot.get('p95_ms', 0):.3f} ms"
        )
    if combined.get("errors"):
        lines.append("  errors:")
        lines.extend(f"    - {e}" for e in combined["errors"])
    return "\n".join(lines) + "\n"


def _raise_priority(proc: subprocess.Popen[str]) -> bool:
    if sys.platform != "win32":
        return False
    try:
        from ctypes import wintypes

        handle = getattr(proc, "_handle", None)
        if handle is None:
            return False
        return bool(ctypes.windll.kernel32.SetPriorityClass(wintypes.HANDLE(int(handle)), 0x00000080))
    except Exception:
        return False


def run_modes(args: argparse.Namespace) -> int:
    godot = resolve_godot(args.godot)
    skip_reason = detect_skip_reason(godot, headless_flag=bool(args.headless))
    if args.out:
        combined_out = Path(args.out).resolve()
    else:
        combined_out = Path(tempfile.gettempdir()) / "opencode" / "perf-spike" / "selective_perf_results.json"
    modes = [m.strip() for m in str(args.modes).split(",") if m.strip()]
    unknown = [m for m in modes if m not in DEFAULT_MODES]
    if unknown:
        print(f"FAIL unknown modes: {unknown}")
        return 2
    if not modes:
        print("FAIL no modes selected")
        return 2
    metadata: Dict[str, Any] = {
        "tool": "tools/perf_spike/run_selective_perf.py",
        "date_utc": _utc_now(),
        "platform": platform.platform(),
        "width": int(args.width),
        "height": int(args.height),
        "frames": int(args.frames),
        "warmup": int(args.warmup),
        "modes": modes,
        "mode_results": {},
        "caveats": [
            "Local Forward+ GPU bench; not run in CI. Shared-machine load can add noise; use same-run deltas.",
            "Frame deltas are end-to-end frame_post_draw throughput, not isolated GPU timestamps.",
            "Occlusion mode only culls when project setting rendering/occlusion_culling/use_occlusion_culling is enabled.",
        ],
    }
    if skip_reason is not None:
        combined = {
            "schema": RUN_SCHEMA,
            "skipped": True,
            "skip_reason": skip_reason,
            "ok": True,
            "errors": [],
            "metadata": metadata,
            "results": {},
        }
        combined_out.parent.mkdir(parents=True, exist_ok=True)
        combined_out.write_text(json.dumps(combined, indent=2) + "\n", encoding="utf-8")
        print(f"SKIP selective perf spike: {skip_reason}")
        print(f"  output: {combined_out}")
        return 0
    assert godot is not None
    out_dir = Path(args.out_dir).resolve() if args.out_dir else combined_out.parent / (combined_out.stem + "_raw")
    out_dir.mkdir(parents=True, exist_ok=True)
    mode_results: Dict[str, Dict[str, Any]] = {}
    errors: List[str] = []
    skipped_gpu = False
    for mode in modes:
        mode_out = out_dir / f"{mode}.json"
        if mode_out.exists():
            mode_out.unlink()
        cmd = build_probe_args(
            godot,
            mode,
            mode_out,
            width=int(args.width),
            height=int(args.height),
            frames=int(args.frames),
            warmup=int(args.warmup),
            stations=args.stations,
            timeout=int(args.timeout),
        )
        proc = subprocess.Popen(
            cmd,
            cwd=str(REPO_ROOT),
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            encoding="utf-8",
            errors="replace",
        )
        high_priority = _raise_priority(proc) if bool(args.high_priority) else False
        metadata["high_priority"] = bool(args.high_priority and high_priority)
        try:
            output, _ = proc.communicate(timeout=int(args.timeout))
        except subprocess.TimeoutExpired:
            proc.kill()
            try:
                output, _ = proc.communicate(timeout=10)
            except subprocess.SubprocessError:
                output = ""
            errors.append(f"mode {mode} timed out after {args.timeout}s")
            (out_dir / f"{mode}.log").write_text(output or "", encoding="utf-8")
            continue
        (out_dir / f"{mode}.log").write_text(output or "", encoding="utf-8")
        raw: Any = None
        if mode_out.is_file():
            try:
                raw = json.loads(mode_out.read_text(encoding="utf-8"))
            except (OSError, json.JSONDecodeError) as exc:
                errors.append(f"mode {mode} invalid JSON: {exc}")
        status, result, error = normalize_probe_result(mode, raw, returncode=int(proc.returncode), output=output or "")
        if status == "gpu_unavailable":
            skipped_gpu = True
            break
        if status != "ok" or result is None:
            errors.append(error or f"mode {mode} failed")
            continue
        mode_results[mode] = result
        metadata["mode_results"][mode] = str(mode_out)
        print(f"  mode {mode}: ok")
    if skipped_gpu:
        combined = {
            "schema": RUN_SCHEMA,
            "skipped": True,
            "skip_reason": "Godot could not initialize a GPU/video device",
            "ok": True,
            "errors": [],
            "metadata": metadata,
            "results": {},
        }
        combined_out.parent.mkdir(parents=True, exist_ok=True)
        combined_out.write_text(json.dumps(combined, indent=2) + "\n", encoding="utf-8")
        print("SKIP selective perf spike: Godot could not initialize a GPU/video device")
        print(f"  output: {combined_out}")
        return 0
    combined = merge_mode_results(mode_results, metadata=metadata)
    if errors:
        combined["ok"] = False
        combined["errors"] = list(combined.get("errors", [])) + errors
    combined_out.parent.mkdir(parents=True, exist_ok=True)
    combined_out.write_text(json.dumps(combined, indent=2) + "\n", encoding="utf-8")
    print(format_summary(combined), end="")
    print(f"  output: {combined_out}")
    return 0 if bool(combined.get("ok", False)) else 1


def _build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description="Run the WW1 selective-rendering perf spike probe")
    parser.add_argument("--godot", default=None, help="Godot 4.8 executable (or set GODOT_BIN)")
    parser.add_argument("--out", default=None, help="combined results JSON path (outside repo recommended)")
    parser.add_argument("--out-dir", default=None, help="directory for per-mode JSON/log outputs")
    parser.add_argument("--modes", default=",".join(DEFAULT_MODES), help="comma-separated probe modes")
    parser.add_argument("--width", type=int, default=1920)
    parser.add_argument("--height", type=int, default=1080)
    parser.add_argument("--frames", type=int, default=120)
    parser.add_argument("--warmup", type=int, default=24)
    parser.add_argument("--stations", default=None, help="comma-separated station filter")
    parser.add_argument("--timeout", type=int, default=600, help="per-mode timeout seconds")
    parser.add_argument("--high-priority", action="store_true", help="raise Godot child priority on Windows")
    parser.add_argument("--headless", action="store_true", help="force graceful skip")
    return parser


def main(argv: Optional[Iterable[str]] = None) -> int:
    args = _build_parser().parse_args(list(argv) if argv is not None else None)
    return run_modes(args)


if __name__ == "__main__":
    raise SystemExit(main())
