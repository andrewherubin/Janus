"""Analyze the WW1 audio foundation with the stdlib spike analyzer.

Uses tools/audio_spike_analysis.py FileMetrics on all committed WW1 WAV
one-shots and on temporary PCM decodes of OGG beds (requires ffmpeg for OGG
decode only), then prints per-group metrics and a comparison against the
legacy WW2 synthetic set. Full JSON can be written outside the repo.

Usage:
    python tools/ww1_audio/analyze_ww1_audio.py --ffmpeg <ffmpeg.exe> --work-dir <temp dir> --json-out <temp.json>
"""

from __future__ import annotations

import argparse
import importlib.util
import json
import statistics
import subprocess
import sys
from pathlib import Path
from typing import Any, Dict, List

REPO_ROOT = Path(__file__).resolve().parents[2]
MANIFEST_PATH = REPO_ROOT / "game" / "assets" / "eras" / "ww1" / "audio" / "ww1_audio_manifest.json"
ANALYZER_PATH = REPO_ROOT / "tools" / "audio_spike_analysis.py"


def _load_analyzer():
    spec = importlib.util.spec_from_file_location("audio_spike_analysis", ANALYZER_PATH)
    module = importlib.util.module_from_spec(spec)
    assert spec and spec.loader
    sys.modules["audio_spike_analysis"] = module
    spec.loader.exec_module(module)
    return module


GROUPS = {
    "weapon_rifle": "weapon_fire",
    "weapon_pistol": "weapon_fire",
    "weapon_mg": "weapon_fire",
    "explosion": "explosion_artillery",
    "artillery": "explosion_artillery",
    "mechanical_foley": "mechanical_handling",
    "weapon_melee": "melee",
    "footstep": "movement",
    "gear": "movement",
    "impact": "impacts_whiz",
    "ui_foley": "ui_foley",
    "ambience_bed": "ambience_beds",
    "detail_emitter": "detail_emitter",
}


def _stats(values: List[float]) -> Dict[str, float]:
    if not values:
        return {"mean": 0.0, "min": 0.0, "max": 0.0}
    return {
        "mean": round(statistics.fmean(values), 2),
        "min": round(min(values), 2),
        "max": round(max(values), 2),
    }


def analyze_new(analyzer, manifest: Dict[str, Any], ffmpeg: Path, work_dir: Path) -> Dict[str, Any]:
    work_dir.mkdir(parents=True, exist_ok=True)
    event_by_id = {event["event_id"]: event for event in manifest["events"]}
    rows: List[Dict[str, Any]] = []
    for rel_path, asset in sorted(manifest["assets"].items()):
        src = REPO_ROOT / rel_path
        if asset["kind"] == "bed":
            decoded = work_dir / (Path(rel_path).stem + ".wav")
            if not decoded.exists():
                completed = subprocess.run(
                    [
                        str(ffmpeg),
                        "-hide_banner",
                        "-y",
                        "-i",
                        str(src),
                        "-ar",
                        "48000",
                        "-ac",
                        "2",
                        "-c:a",
                        "pcm_s16le",
                        str(decoded),
                    ],
                    capture_output=True,
                    text=True,
                    check=False,
                )
                if completed.returncode != 0:
                    raise RuntimeError(completed.stderr[-500:])
            metrics = analyzer.analyze_file(decoded)
        else:
            metrics = analyzer.analyze_file(src)
        event = event_by_id.get(asset["event_id"], {})
        category = event.get("category", asset["class"])
        rows.append(
            {
                "path": rel_path,
                "event_id": asset["event_id"],
                "category": category,
                "group": GROUPS.get(category, "other"),
                "kind": asset["kind"],
                "sample_rate": metrics.sample_rate,
                "channels": metrics.channels,
                "duration_s": metrics.duration_s,
                "approx_lufs": metrics.approx_lufs,
                "true_peak_dbtp": asset["true_peak_dbtp"],
                "ffmpeg_lufs": asset["integrated_lufs"],
                "crest_db": metrics.crest_db,
                "tonal_peak_hz": metrics.tonal_peak_hz,
                "tonal_peak_db": metrics.tonal_peak_db,
                "spectral_centroid_hz": metrics.spectral_centroid_hz,
                "band_air_pct": metrics.band_air_pct,
                "head_energy_pct_50ms": metrics.head_energy_pct_50ms,
                "tail_energy_pct_250ms": metrics.tail_energy_pct_250ms,
                "tail_energy_pct_500ms": metrics.tail_energy_pct_500ms,
                "decay_20db_ms": metrics.decay_20db_ms,
                "loop_seam_delta": metrics.loop_seam_delta,
            }
        )
    groups: Dict[str, Dict[str, Any]] = {}
    for row in rows:
        groups.setdefault(row["group"], {"rows": []})["rows"].append(row)
    summary: Dict[str, Any] = {}
    for group, payload in sorted(groups.items()):
        items = payload["rows"]
        summary[group] = {
            "count": len(items),
            "duration_s": _stats([i["duration_s"] for i in items]),
            "approx_lufs": _stats([i["approx_lufs"] for i in items]),
            "ffmpeg_lufs": _stats([i["ffmpeg_lufs"] for i in items]),
            "true_peak_max_dbtp": round(max(i["true_peak_dbtp"] for i in items), 2),
            "tonal_peak_db": _stats([i["tonal_peak_db"] for i in items]),
            "air_pct": _stats([i["band_air_pct"] for i in items]),
            "tail_energy_pct_250ms": _stats([i["tail_energy_pct_250ms"] for i in items]),
            "tail_energy_pct_500ms": _stats([i["tail_energy_pct_500ms"] for i in items]),
            "spectral_centroid_hz": _stats([i["spectral_centroid_hz"] for i in items]),
        }
        beds = [i for i in items if i["kind"] == "bed"]
        if beds:
            summary[group]["loop_seam_delta"] = _stats([i["loop_seam_delta"] for i in beds])
            summary[group]["bed_duration_s"] = _stats([i["duration_s"] for i in beds])
    beds = [row for row in rows if row["kind"] == "bed"]
    one_shots = [row for row in rows if row["kind"] == "one_shot"]
    overall = {
        "one_shots": len(one_shots),
        "beds": len(beds),
        "sample_rates": sorted({row["sample_rate"] for row in rows}),
        "one_shot_min_duration_s": round(min(row["duration_s"] for row in one_shots), 3),
        "one_shot_max_duration_s": round(max(row["duration_s"] for row in one_shots), 3),
        "one_shot_mean_duration_s": round(statistics.fmean(row["duration_s"] for row in one_shots), 3),
        "max_true_peak_dbtp": round(max(row["true_peak_dbtp"] for row in rows), 2),
        "mean_tonal_peak_db": round(statistics.fmean(row["tonal_peak_db"] for row in rows), 2),
        "bed_duration_min_s": round(min(row["duration_s"] for row in beds), 2),
        "bed_duration_max_s": round(max(row["duration_s"] for row in beds), 2),
        "bed_loop_seam_delta_mean": round(statistics.fmean(row["loop_seam_delta"] for row in beds), 5),
        "bed_loop_seam_delta_max": round(max(row["loop_seam_delta"] for row in beds), 5),
    }
    return {"overall": overall, "groups": summary, "rows": rows}


def analyze_legacy(analyzer) -> Dict[str, Any]:
    legacy_dir = REPO_ROOT / "game" / "assets" / "audio"
    if not legacy_dir.is_dir():
        return {"present": False}
    metrics, summary, total_bytes = analyzer.analyze_directory(legacy_dir)
    rates = sorted({item.sample_rate for item in metrics})
    weapons = [m for m in metrics if m.category == "weapon_fire"]
    ui = [m for m in metrics if m.category == "ui_or_cue"]
    ambient = [m for m in metrics if m.category == "ambient"]
    return {
        "present": True,
        "files": len(metrics),
        "bytes": total_bytes,
        "sample_rates": rates,
        "total_duration_s": round(sum(m.duration_s for m in metrics), 2),
        "weapon_fire": {
            "count": len(weapons),
            "mean_duration_s": round(statistics.fmean(m.duration_s for m in weapons), 3),
            "mean_lufs": round(statistics.fmean(m.approx_lufs for m in weapons), 2),
            "mean_tail_energy_pct_250ms": round(statistics.fmean(m.tail_energy_pct_250ms for m in weapons), 2),
            "mean_tonal_peak_db": round(statistics.fmean(m.tonal_peak_db for m in weapons), 2),
        },
        "ui_or_cue": {
            "count": len(ui),
            "mean_tonal_peak_db": round(statistics.fmean(m.tonal_peak_db for m in ui), 2),
            "max_tonal_peak_db": round(max(m.tonal_peak_db for m in ui), 2),
            "mean_air_pct": round(statistics.fmean(m.band_air_pct for m in ui), 2),
        },
        "ambient": {
            "count": len(ambient),
            "mean_duration_s": round(statistics.fmean(m.duration_s for m in ambient), 2),
            "channels": sorted({m.channels for m in ambient}),
        },
        "summary": summary,
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--ffmpeg", type=Path, required=True)
    parser.add_argument("--work-dir", type=Path, required=True)
    parser.add_argument("--manifest", type=Path, default=MANIFEST_PATH)
    parser.add_argument("--json-out", type=Path, default=None)
    args = parser.parse_args()
    analyzer = _load_analyzer()
    manifest = json.loads(args.manifest.read_text(encoding="utf-8"))
    new_report = analyze_new(analyzer, manifest, args.ffmpeg, args.work_dir)
    legacy = analyze_legacy(analyzer)
    payload = {"ww1": new_report, "legacy_ww2": legacy}
    print("== WW1 audio overall ==")
    for key, value in new_report["overall"].items():
        print(f"  {key}: {value}")
    print("== WW1 group summary ==")
    header = f"{'group':22} {'n':>4} {'dur_s':>7} {'lufs(fm)':>14} {'tp_max':>7} {'tonal_db':>9} {'air%':>7} {'tail250%':>9} {'tail500%':>9} {'centroid':>9}"
    print(header)
    for group, values in new_report["groups"].items():
        print(
            f"{group:22} {values['count']:>4} {values['duration_s']['mean']:>7.2f} "
            f"{values['ffmpeg_lufs']['min']:>6.1f}..{values['ffmpeg_lufs']['max']:<6.1f} "
            f"{values['true_peak_max_dbtp']:>7.2f} "
            f"{values['tonal_peak_db']['mean']:>9.1f} {values['air_pct']['mean']:>7.2f} "
            f"{values['tail_energy_pct_250ms']['mean']:>9.2f} {values['tail_energy_pct_500ms']['mean']:>9.2f} "
            f"{values['spectral_centroid_hz']['mean']:>9.0f}"
        )
        if "loop_seam_delta" in values:
            print(
                f"  beds seam delta mean={values['loop_seam_delta']['mean']} max={values['loop_seam_delta']['max']} "
                f"duration {values['bed_duration_s']['min']:.1f}..{values['bed_duration_s']['max']:.1f}s"
            )
    if legacy.get("present"):
        print("== Legacy WW2 synthetic baseline ==")
        print(json.dumps({k: v for k, v in legacy.items() if k != "summary"}, indent=2))
    if args.json_out:
        args.json_out.parent.mkdir(parents=True, exist_ok=True)
        args.json_out.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")
        print(f"Wrote {args.json_out}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
