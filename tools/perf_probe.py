"""Reproducible WW1 Forward+ look-dev performance probe.

Launches Godot 4.8 Forward+ windowed at a fixed resolution with vsync disabled,
benchmarks each named station from a station-list JSON, writes a combined JSON
plus a human summary to an output directory outside the repo, and can compare
against a committed same-machine baseline with tolerances.

Headless/no-GPU environments skip cleanly with exit code 0.
"""

from __future__ import annotations

import argparse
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

REPO_ROOT = Path(__file__).resolve().parents[1]
DEFAULT_STATIONS_PATH = REPO_ROOT / "tools" / "perf" / "stations" / "integrated_bay.json"
PROBE_SCHEMA = "janus-perf-probe-v1"
STATION_SCHEMA = "janus-perf-stations-v1"

REQUIRED_STATION_METRICS = (
    "avg_ms",
    "median_ms",
    "p95_ms",
    "p99_ms",
    "avg_fps",
    "one_percent_low_fps",
    "draw_calls_avg",
    "draw_calls_max",
    "primitives_avg",
    "primitives_max",
    "objects_avg",
    "video_mem_mb",
    "texture_mem_mb",
    "buffer_mem_mb",
    "process_ms_avg",
    "physics_ms_avg",
    "active_nodes",
)

DEFAULT_TOLERANCES = {
    "avg_ms": 10.0,
    "p95_ms": 15.0,
    "draw_calls_avg": 10.0,
    "primitives_avg": 10.0,
}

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
    "x11 display",
    "wayland display",
)


def _utc_now() -> str:
    return _dt.datetime.now(_dt.timezone.utc).replace(microsecond=0).isoformat()


def _git_info(repo_root: Path) -> Dict[str, Any]:
    info: Dict[str, Any] = {"commit": "unknown", "dirty": None, "branch": ""}
    for key, args in (
        ("commit", ["rev-parse", "HEAD"]),
        ("branch", ["branch", "--show-current"]),
    ):
        try:
            result = subprocess.run(
                ["git", *args],
                cwd=str(repo_root),
                capture_output=True,
                text=True,
                timeout=10,
            )
            if result.returncode == 0:
                info[key] = result.stdout.strip()
        except (OSError, subprocess.SubprocessError):
            pass
    try:
        result = subprocess.run(
            ["git", "status", "--porcelain"],
            cwd=str(repo_root),
            capture_output=True,
            text=True,
            timeout=10,
        )
        if result.returncode == 0:
            info["dirty"] = bool(result.stdout.strip())
    except (OSError, subprocess.SubprocessError):
        pass
    return info


def _load_stations_file(path: Path) -> Dict[str, Any]:
    if not path.is_file():
        raise ValueError(f"stations file not found: {path}")
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        raise ValueError(f"invalid stations file {path}: {exc}") from exc
    if not isinstance(data, dict):
        raise ValueError("stations file root must be an object")
    if data.get("schema") != STATION_SCHEMA:
        raise ValueError(f"stations schema must be {STATION_SCHEMA!r}")
    if not str(data.get("scene", "")).startswith("res://"):
        raise ValueError("stations must define a res:// scene path")
    raw_stations = data.get("stations")
    if not isinstance(raw_stations, list) or not raw_stations:
        raise ValueError("stations must be a non-empty list")
    normalized: List[Dict[str, str]] = []
    seen = set()
    for entry in raw_stations:
        if isinstance(entry, str):
            name, intent = entry, ""
        elif isinstance(entry, dict):
            name = str(entry.get("name", ""))
            intent = str(entry.get("intent", ""))
        else:
            raise ValueError("station entries must be strings or objects with name/intent")
        if not name:
            raise ValueError("station name cannot be empty")
        if name in seen:
            raise ValueError(f"duplicate station name: {name}")
        seen.add(name)
        normalized.append({"name": name, "intent": intent})
    return {
        "schema": STATION_SCHEMA,
        "id": str(data.get("id", path.stem)),
        "scene": str(data["scene"]),
        "tier": str(data.get("tier", "High")),
        "width": int(data.get("width", 1920)),
        "height": int(data.get("height", 1080)),
        "warmup_frames": int(data.get("warmup_frames", 24)),
        "measured_frames": int(data.get("measured_frames", 150)),
        "monitor_settle_ms": int(data.get("monitor_settle_ms", 0)),
        "vsync": bool(data.get("vsync", False)),
        "caveats": [str(c) for c in data.get("caveats", [])],
        "stations": normalized,
    }


def _resolve_godot(explicit: Optional[str]) -> Optional[str]:
    for candidate in (explicit, os.environ.get("GODOT_BIN")):
        if candidate:
            path = Path(candidate)
            if path.is_file():
                return str(path)
            return None
    for name in ("godot", "godot4", "godot4.8", "godot4.8-stable"):
        found = shutil.which(name)
        if found:
            return found
    return None


def detect_skip_reason(
    godot_path: Optional[str],
    *,
    headless_flag: bool = False,
    platform_name: Optional[str] = None,
    env: Optional[Dict[str, str]] = None,
) -> Optional[str]:
    env_map = os.environ if env is None else env
    plat = platform_name if platform_name is not None else sys.platform
    if env_map.get("JANUS_PERF_SKIP"):
        return "JANUS_PERF_SKIP is set"
    if headless_flag:
        return "headless/no-GPU run requested"
    if env_map.get("JANUS_PERF_HEADLESS"):
        return "JANUS_PERF_HEADLESS is set"
    if plat.startswith("linux") and not env_map.get("DISPLAY") and not env_map.get("WAYLAND_DISPLAY"):
        return "no display server (headless environment)"
    if not godot_path or not Path(godot_path).is_file():
        return "Godot 4.8 executable not found (set GODOT_BIN or pass --godot)"
    return None


def _godot_version(godot: str) -> str:
    try:
        result = subprocess.run(
            [godot, "--version"],
            capture_output=True,
            text=True,
            timeout=20,
        )
        if result.returncode == 0:
            return result.stdout.strip().splitlines()[0] if result.stdout.strip() else "unknown"
    except (OSError, subprocess.SubprocessError):
        pass
    return "unknown"


def _sky_import_present(repo_root: Path) -> bool:
    imported = repo_root / ".godot" / "imported"
    if not imported.is_dir():
        return False
    return bool(list(imported.glob("*sky_overcast_soil_2k.hdr*")))


def _ensure_import_preflight(godot: str, repo_root: Path, raw_dir: Path) -> bool:
    if _sky_import_present(repo_root):
        return False
    raw_dir.mkdir(parents=True, exist_ok=True)
    log_path = raw_dir / "import.log"
    cmd = [godot, "--headless", "--path", str(repo_root), "--import", "--quit"]
    try:
        result = subprocess.run(
            cmd,
            cwd=str(repo_root),
            capture_output=True,
            text=True,
            timeout=240,
        )
        log_path.write_text((result.stdout or "") + "\n" + (result.stderr or ""), encoding="utf-8")
    except (OSError, subprocess.SubprocessError) as exc:
        log_path.write_text(f"import preflight failed: {exc}\n", encoding="utf-8")
    return True


def _looks_like_gpu_unavailable(output: str) -> bool:
    lower = output.lower()
    return any(pattern in lower for pattern in _GPU_SKIP_PATTERNS)


def _raise_process_priority(proc: subprocess.Popen[str]) -> bool:
    if sys.platform != "win32":
        return False
    try:
        import ctypes
        from ctypes import wintypes

        handle = getattr(proc, "_handle", None)
        if handle is None:
            return False
        return bool(ctypes.windll.kernel32.SetPriorityClass(wintypes.HANDLE(int(handle)), 0x00000080))
    except Exception:
        return False


def _run_station_process(
    godot: str,
    repo_root: Path,
    scene: str,
    station: Dict[str, str],
    config: Dict[str, Any],
    raw_path: Path,
    log_path: Path,
    timeout_s: int,
    high_priority: bool = False,
) -> Tuple[str, Optional[Dict[str, Any]], Optional[str]]:
    raw_path.parent.mkdir(parents=True, exist_ok=True)
    log_path.parent.mkdir(parents=True, exist_ok=True)
    if raw_path.exists():
        raw_path.unlink()
    cmd = [
        godot,
        "--path",
        str(repo_root),
        scene,
        "--",
        f"--station={station['name']}",
        f"--width={config['width']}",
        f"--height={config['height']}",
        f"--frames={config['measured_frames']}",
        f"--warmup={config['warmup_frames']}",
        f"--tier={config['tier']}",
        f"--bench={raw_path}",
    ]
    proc = subprocess.Popen(
        cmd,
        cwd=str(repo_root),
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        encoding="utf-8",
        errors="replace",
    )
    if high_priority:
        _raise_process_priority(proc)
    output = ""
    try:
        output, _ = proc.communicate(timeout=timeout_s)
    except subprocess.TimeoutExpired:
        proc.kill()
        try:
            output, _ = proc.communicate(timeout=10)
        except subprocess.SubprocessError:
            output = ""
        log_path.write_text(output, encoding="utf-8")
        return "timeout", None, f"station {station['name']} timed out after {timeout_s}s"
    except Exception as exc:  # pragma: no cover - defensive process cleanup
        proc.kill()
        try:
            proc.communicate(timeout=10)
        except Exception:
            pass
        return "error", None, f"station {station['name']} launch failed: {exc}"
    finally:
        if proc.poll() is None:
            proc.kill()
            try:
                proc.wait(timeout=10)
            except Exception:
                pass
    log_path.write_text(output, encoding="utf-8")
    if proc.returncode != 0:
        if _looks_like_gpu_unavailable(output):
            return "gpu_unavailable", None, None
        tail = "\n".join(output.splitlines()[-12:])
        return "error", None, f"station {station['name']} exited {proc.returncode}: {tail}"
    if not raw_path.is_file():
        if _looks_like_gpu_unavailable(output):
            return "gpu_unavailable", None, None
        return "error", None, f"station {station['name']} produced no bench JSON"
    try:
        raw = json.loads(raw_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        return "error", None, f"station {station['name']} bench JSON invalid: {exc}"
    if not isinstance(raw, dict):
        return "error", None, f"station {station['name']} bench JSON root must be an object"
    record = dict(raw)
    record["station"] = station["name"]
    if station.get("intent"):
        record["intent"] = station["intent"]
    record.setdefault("tier", config["tier"])
    record["vsync"] = False
    record["width"] = config["width"]
    record["height"] = config["height"]
    record["resolution"] = f"{config['width']}x{config['height']}"
    record["scene"] = scene
    record.setdefault("active_chunks", None)
    missing = [metric for metric in REQUIRED_STATION_METRICS if metric not in record]
    if missing:
        return "error", None, f"station {station['name']} bench JSON missing metrics: {missing}"
    record["sky_fallback"] = "INTEGRATED_SKY fallback" in output
    if record["sky_fallback"]:
        record["caveats"] = list(record.get("caveats", [])) + [
            "Sky HDRI import fallback was active during this station run."
        ]
    return "ok", record, None


def compare_results(
    current: Dict[str, Any],
    baseline: Dict[str, Any],
    tolerances: Optional[Dict[str, float]] = None,
) -> Dict[str, Any]:
    tols = dict(DEFAULT_TOLERANCES if tolerances is None else tolerances)
    current_by = {str(s.get("station", "")): s for s in current.get("stations", []) if isinstance(s, dict)}
    baseline_by = {str(s.get("station", "")): s for s in baseline.get("stations", []) if isinstance(s, dict)}
    failures: List[str] = []
    rows: List[Dict[str, Any]] = []
    if not baseline_by:
        failures.append("baseline has no stations")
    for name, base in baseline_by.items():
        cur = current_by.get(name)
        if cur is None:
            failures.append(f"{name}: missing from current probe results")
            continue
        for metric, tolerance_pct in tols.items():
            if metric not in base or metric not in cur:
                continue
            base_val = float(base[metric])
            cur_val = float(cur[metric])
            if base_val <= 0.0:
                continue
            limit = base_val * (1.0 + float(tolerance_pct) / 100.0)
            delta_pct = (cur_val - base_val) / base_val * 100.0
            passed = cur_val <= limit + 1e-9
            row = {
                "station": name,
                "metric": metric,
                "baseline": base_val,
                "current": cur_val,
                "delta_pct": round(delta_pct, 2),
                "limit": round(limit, 3),
                "tolerance_pct": float(tolerance_pct),
                "ok": passed,
            }
            rows.append(row)
            if not passed:
                failures.append(
                    f"{name}: {metric} {cur_val:.3f} exceeds baseline {base_val:.3f} "
                    f"+{tolerance_pct:.1f}% (limit {limit:.3f})"
                )
    extra = sorted(name for name in current_by if name not in baseline_by)
    return {
        "ok": not failures,
        "failures": failures,
        "rows": rows,
        "tolerances": tols,
        "extra_stations": extra,
    }


def format_summary(result: Dict[str, Any], comparison: Optional[Dict[str, Any]] = None) -> str:
    if result.get("skipped"):
        return f"SKIP perf probe: {result.get('skip_reason', 'skipped')}\n"
    meta = result.get("metadata", {})
    lines = [
        f"Janus WW1 perf probe ({meta.get('scene_id', 'scene')})",
        f"  scene: {meta.get('scene', '')}",
        f"  godot: {meta.get('godot_version', 'unknown')}  gpu: {meta.get('gpu', 'unknown')}  renderer: {meta.get('renderer', 'unknown')}",
        f"  resolution: {meta.get('width')}x{meta.get('height')}  tier: {meta.get('tier')}  vsync: {meta.get('vsync')}  "
        f"warmup: {meta.get('warmup_frames')}  frames: {meta.get('measured_frames')}",
        f"  commit: {meta.get('repo_commit', 'unknown')}  dirty: {meta.get('repo_dirty')}  date: {meta.get('date_utc', '')}",
        "",
        f"{'station':<22} {'avg ms':>8} {'med ms':>8} {'p95 ms':>8} {'p99 ms':>8} {'1% low':>8} {'fps':>7} "
        f"{'draws':>7} {'draw max':>8} {'prims':>10} {'objs':>6} {'vram':>7} {'tex':>7} {'buf':>6} "
        f"{'proc':>6} {'phys':>6} {'nodes':>6}",
    ]
    for station in result.get("stations", []):
        lines.append(
            f"{str(station.get('station', '')):<22} "
            f"{float(station.get('avg_ms', 0.0)):>8.3f} "
            f"{float(station.get('median_ms', 0.0)):>8.3f} "
            f"{float(station.get('p95_ms', 0.0)):>8.3f} "
            f"{float(station.get('p99_ms', 0.0)):>8.3f} "
            f"{float(station.get('one_percent_low_fps', 0.0)):>8.1f} "
            f"{float(station.get('avg_fps', 0.0)):>7.1f} "
            f"{float(station.get('draw_calls_avg', 0.0)):>7.1f} "
            f"{float(station.get('draw_calls_max', 0)):>8.0f} "
            f"{float(station.get('primitives_avg', 0)):>10.0f} "
            f"{float(station.get('objects_avg', 0.0)):>6.1f} "
            f"{float(station.get('video_mem_mb', 0.0)):>7.1f} "
            f"{float(station.get('texture_mem_mb', 0.0)):>7.1f} "
            f"{float(station.get('buffer_mem_mb', 0.0)):>6.1f} "
            f"{float(station.get('process_ms_avg', 0.0)):>6.2f} "
            f"{float(station.get('physics_ms_avg', 0.0)):>6.2f} "
            f"{float(station.get('active_nodes', 0)):>6.0f}"
        )
    caveats = meta.get("caveats", [])
    if caveats:
        lines.extend(["", "Caveats:"])
        lines.extend(f"  - {caveat}" for caveat in caveats)
    if comparison is not None:
        lines.extend(["", f"Baseline comparison: {'PASS' if comparison.get('ok') else 'FAIL'}"])
        for row in comparison.get("rows", []):
            status = "PASS" if row.get("ok") else "FAIL"
            lines.append(
                f"  {status} {row['station']}.{row['metric']}: current {row['current']:.3f} "
                f"vs baseline {row['baseline']:.3f} ({row['delta_pct']:+.2f}%, tol +{row['tolerance_pct']:.0f}%)"
            )
        for failure in comparison.get("failures", []):
            lines.append(f"  FAIL {failure}")
        for name in comparison.get("extra_stations", []):
            lines.append(f"  NOTE extra station not in baseline: {name}")
    return "\n".join(lines) + "\n"


def _write_outputs(
    out_dir: Path,
    result: Dict[str, Any],
    summary: str,
) -> Tuple[Path, Path]:
    out_dir.mkdir(parents=True, exist_ok=True)
    json_path = out_dir / "perf_probe.json"
    summary_path = out_dir / "summary.txt"
    json_path.write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
    summary_path.write_text(summary, encoding="utf-8")
    return json_path, summary_path


def _default_out_dir(scene_id: str) -> Path:
    stamp = _dt.datetime.now().strftime("%Y%m%d_%H%M%S")
    return Path(tempfile.gettempdir()) / "opencode" / "janus-perf" / f"{scene_id}_{stamp}"


def run_probe(args: argparse.Namespace) -> int:
    stations_path = Path(args.stations).resolve()
    try:
        config = _load_stations_file(stations_path)
    except ValueError as exc:
        print(f"FAIL {exc}")
        return 2
    if args.scene:
        config["scene"] = str(args.scene)
    if args.width is not None:
        config["width"] = int(args.width)
    if args.height is not None:
        config["height"] = int(args.height)
    if args.warmup is not None:
        config["warmup_frames"] = int(args.warmup)
    if args.frames is not None:
        config["measured_frames"] = int(args.frames)
    if args.tier:
        config["tier"] = str(args.tier)
    if args.station_filter:
        wanted = [s.strip() for s in args.station_filter.split(",") if s.strip()]
        known = {s["name"] for s in config["stations"]}
        unknown = [w for w in wanted if w not in known]
        if unknown:
            print(f"FAIL unknown stations: {unknown}")
            return 2
        config["stations"] = [s for s in config["stations"] if s["name"] in wanted]
    out_dir = Path(args.out).resolve() if args.out else _default_out_dir(config["id"])
    raw_dir = out_dir / "raw"
    godot = _resolve_godot(args.godot)
    skip_reason = detect_skip_reason(godot, headless_flag=bool(args.headless))
    if skip_reason:
        result = {
            "schema": PROBE_SCHEMA,
            "skipped": True,
            "skip_reason": skip_reason,
            "metadata": {
                "scene_id": config["id"],
                "scene": config["scene"],
                "date_utc": _utc_now(),
                "width": config["width"],
                "height": config["height"],
                "tier": config["tier"],
                "vsync": False,
            },
        }
        json_path, summary_path = _write_outputs(out_dir, result, format_summary(result))
        print(f"SKIP perf probe: {skip_reason}")
        print(f"  output: {json_path}")
        return 0
    assert godot is not None
    import_ran = _ensure_import_preflight(godot, REPO_ROOT, raw_dir)
    godot_version = _godot_version(godot)
    git_info = _git_info(REPO_ROOT)
    caveats = list(config.get("caveats", []))
    if args.note:
        caveats.extend(str(n) for n in args.note)
    stations_out: List[Dict[str, Any]] = []
    errors: List[str] = []
    skipped_gpu = False
    for station in config["stations"]:
        name = station["name"]
        raw_path = raw_dir / f"{name}.json"
        log_path = raw_dir / f"{name}.log"
        status, record, error = _run_station_process(
            godot,
            REPO_ROOT,
            config["scene"],
            station,
            config,
            raw_path,
            log_path,
            int(args.timeout),
            bool(args.high_priority),
        )
        if status == "gpu_unavailable":
            skipped_gpu = True
            break
        if status != "ok" or record is None:
            errors.append(error or f"station {name} failed")
            continue
        if record.get("sky_fallback"):
            caveat = "Sky HDRI import fallback was active during this probe run."
            if caveat not in caveats:
                caveats.append(caveat)
        stations_out.append(record)
    if skipped_gpu:
        result = {
            "schema": PROBE_SCHEMA,
            "skipped": True,
            "skip_reason": "Godot could not initialize a GPU/video device",
            "metadata": {
                "scene_id": config["id"],
                "scene": config["scene"],
                "date_utc": _utc_now(),
                "width": config["width"],
                "height": config["height"],
                "tier": config["tier"],
                "vsync": False,
            },
        }
        json_path, summary_path = _write_outputs(out_dir, result, format_summary(result))
        print("SKIP perf probe: Godot could not initialize a GPU/video device")
        print(f"  output: {json_path}")
        return 0
    if errors or not stations_out:
        result = {
            "schema": PROBE_SCHEMA,
            "skipped": False,
            "ok": False,
            "errors": errors or ["no stations completed"],
            "metadata": {
                "scene_id": config["id"],
                "scene": config["scene"],
                "date_utc": _utc_now(),
                "width": config["width"],
                "height": config["height"],
                "tier": config["tier"],
                "vsync": False,
            },
            "stations": stations_out,
        }
        summary = "FAIL perf probe\n" + "\n".join(f"  - {e}" for e in result["errors"]) + "\n"
        json_path, summary_path = _write_outputs(out_dir, result, summary)
        print(summary, end="")
        print(f"  output: {json_path}")
        return 1
    first = stations_out[0]
    metadata = {
        "tool": "tools/perf_probe.py",
        "monitor_settle_ms": int(config.get("monitor_settle_ms", 0)),
        "scene_id": config["id"],
        "scene": config["scene"],
        "scene_file": str(stations_path.relative_to(REPO_ROOT)).replace("\\", "/")
        if stations_path.is_relative_to(REPO_ROOT)
        else str(stations_path),
        "date_utc": _utc_now(),
        "godot_version": godot_version,
        "gpu": first.get("gpu", ""),
        "renderer": first.get("renderer", ""),
        "platform": platform.platform(),
        "width": config["width"],
        "height": config["height"],
        "tier": config["tier"],
        "vsync": False,
        "render_scale": first.get("render_scale", 1.0),
        "warmup_frames": config["warmup_frames"],
        "measured_frames": config["measured_frames"],
        "stations": [s["name"] for s in config["stations"]],
        "commit": git_info.get("commit", "unknown"),
        "repo_commit": git_info.get("commit", "unknown"),
        "repo_dirty": git_info.get("dirty"),
        "repo_branch": git_info.get("branch", ""),
        "import_preflight_ran": import_ran,
        "high_priority": bool(args.high_priority),
        "caveats": caveats,
        "command": " ".join(sys.argv),
    }
    station_summary = {
        "station_count": len(stations_out),
        "worst_avg_ms": max(float(s.get("avg_ms", 0.0)) for s in stations_out),
        "worst_p95_ms": max(float(s.get("p95_ms", 0.0)) for s in stations_out),
        "worst_p99_ms": max(float(s.get("p99_ms", 0.0)) for s in stations_out),
        "worst_draw_calls_avg": max(float(s.get("draw_calls_avg", 0.0)) for s in stations_out),
        "worst_draw_calls_max": max(float(s.get("draw_calls_max", 0.0)) for s in stations_out),
        "worst_primitives_avg": max(float(s.get("primitives_avg", 0.0)) for s in stations_out),
        "worst_primitives_max": max(float(s.get("primitives_max", 0.0)) for s in stations_out),
        "max_video_mem_mb": max(float(s.get("video_mem_mb", 0.0)) for s in stations_out),
        "max_texture_mem_mb": max(float(s.get("texture_mem_mb", 0.0)) for s in stations_out),
        "max_buffer_mem_mb": max(float(s.get("buffer_mem_mb", 0.0)) for s in stations_out),
    }
    result = {
        "schema": PROBE_SCHEMA,
        "skipped": False,
        "ok": True,
        "metadata": metadata,
        "stations": stations_out,
        "summary": station_summary,
    }
    comparison: Optional[Dict[str, Any]] = None
    if args.compare:
        compare_path = Path(args.compare).resolve()
        try:
            baseline = json.loads(compare_path.read_text(encoding="utf-8"))
            if not isinstance(baseline, dict):
                raise ValueError("baseline root must be an object")
        except (OSError, json.JSONDecodeError, ValueError) as exc:
            print(f"FAIL cannot load baseline {compare_path}: {exc}")
            return 2
        tols = dict(DEFAULT_TOLERANCES)
        if args.tol_avg is not None:
            tols["avg_ms"] = float(args.tol_avg)
        if args.tol_p95 is not None:
            tols["p95_ms"] = float(args.tol_p95)
        if args.tol_draws is not None:
            tols["draw_calls_avg"] = float(args.tol_draws)
        if args.tol_prims is not None:
            tols["primitives_avg"] = float(args.tol_prims)
        comparison = compare_results(result, baseline, tols)
        result["comparison"] = comparison
        result["ok"] = bool(comparison.get("ok"))
    summary = format_summary(result, comparison)
    json_path, summary_path = _write_outputs(out_dir, result, summary)
    print(summary, end="")
    print(f"  output: {json_path}")
    print(f"  summary: {summary_path}")
    return 0 if result.get("ok", False) else 1


def _build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description="Reproducible WW1 Forward+ performance probe")
    parser.add_argument("--stations", default=str(DEFAULT_STATIONS_PATH), help="station-list JSON path")
    parser.add_argument("--scene", default=None, help="override res:// scene path")
    parser.add_argument("--out", default=None, help="output directory (default: temp dir outside repo)")
    parser.add_argument("--width", type=int, default=None, help="override window width")
    parser.add_argument("--height", type=int, default=None, help="override window height")
    parser.add_argument("--warmup", type=int, default=None, help="override warm-up frame count")
    parser.add_argument("--frames", type=int, default=None, help="override measured frame count")
    parser.add_argument("--tier", default=None, help="override quality tier label")
    parser.add_argument("--stations-filter", dest="station_filter", default=None, help="comma-separated station subset")
    parser.add_argument("--godot", default=None, help="Godot 4.8 executable (or set GODOT_BIN)")
    parser.add_argument("--timeout", type=int, default=180, help="per-station process timeout seconds")
    parser.add_argument("--compare", default=None, help="baseline JSON to compare against")
    parser.add_argument("--tol-avg", type=float, default=None, help="avg ms tolerance percent (default 10)")
    parser.add_argument("--tol-p95", type=float, default=None, help="p95 ms tolerance percent (default 15)")
    parser.add_argument("--tol-draws", type=float, default=None, help="draw-call tolerance percent (default 10)")
    parser.add_argument("--tol-prims", type=float, default=None, help="primitives tolerance percent (default 10)")
    parser.add_argument("--note", action="append", default=[], help="extra caveat note recorded in metadata")
    parser.add_argument("--high-priority", action="store_true", help="raise each Godot bench child process priority (Windows HIGH_PRIORITY_CLASS)")
    parser.add_argument("--headless", action="store_true", help="force graceful skip (CI/headless mode)")
    return parser


def main(argv: Optional[Iterable[str]] = None) -> int:
    parser = _build_parser()
    args = parser.parse_args(list(argv) if argv is not None else None)
    return run_probe(args)


if __name__ == "__main__":
    raise SystemExit(main())
