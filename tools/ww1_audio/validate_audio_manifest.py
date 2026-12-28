"""Stdlib validator for the WW1 audio manifest and committed assets.

Checks manifest schema, event/layer definitions, asset formats (48 kHz 16-bit
PCM mono WAV one-shots, 48 kHz stereo OGG Vorbis beds), duration and size
budgets, loudness/true-peak targets, CC0/PD provenance, absence of synthetic
sine placeholders and unmanifested files.

Usage:
    python tools/ww1_audio/validate_audio_manifest.py
    python tools/ww1_audio/validate_audio_manifest.py --json
"""

from __future__ import annotations

import argparse
import array
import hashlib
import json
import math
import re
import struct
import sys
import wave
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

sys.path.insert(0, str(Path(__file__).resolve().parent))
import audio_spec as spec  # noqa: E402
import bus_layout as bus_layout  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parents[2]
DEFAULT_MANIFEST = REPO_ROOT / spec.MANIFEST_REL_PATH

_HEX64 = re.compile(r"^[0-9a-f]{64}$")
_PATH_SAFE = re.compile(r"^[A-Za-z0-9_./-]+$")


def _add_error(errors: List[str], path: str, message: str) -> None:
    errors.append(f"{path}: {message}")


def _wav_info(path: Path) -> Dict[str, Any]:
    with wave.open(str(path), "rb") as reader:
        channels = reader.getnchannels()
        width = reader.getsampwidth()
        rate = reader.getframerate()
        frames = reader.getnframes()
        raw = reader.readframes(frames)
    duration = frames / float(rate) if rate else 0.0
    peak = 0.0
    rms = 0.0
    crossings: List[float] = []
    if width == 2 and frames > 0:
        ints = array.array("h")
        ints.frombytes(raw)
        if channels > 1:
            mono = [
                sum(ints[i + c] for c in range(channels)) / (channels * 32768.0)
                for i in range(0, len(ints), channels)
            ]
        else:
            mono = [value / 32768.0 for value in ints]
        if mono:
            peak = max(abs(value) for value in mono)
            rms = math.sqrt(sum(value * value for value in mono) / len(mono))
            last_sign = 0
            last_index = -1
            for index, value in enumerate(mono):
                if abs(value) < 0.002:
                    continue
                sign = 1 if value > 0 else -1
                if last_sign and sign != last_sign:
                    crossings.append(float(index - last_index))
                last_sign = sign
                last_index = index
    return {
        "channels": channels,
        "sample_width": width,
        "sample_rate_hz": rate,
        "frames": frames,
        "duration_s": duration,
        "peak": peak,
        "rms": rms,
        "crossings": crossings,
    }


def _looks_like_synthetic_tone(info: Dict[str, Any]) -> bool:
    crossings = info["crossings"]
    peak = info["peak"]
    rms = info["rms"]
    if len(crossings) < 24 or peak <= 0.0:
        return False
    crest_db = 20.0 * math.log10(max(peak, 1.0e-9) / max(rms, 1.0e-9))
    if crest_db > 4.5:
        return False
    ordered = sorted(crossings)
    median = ordered[len(ordered) // 2]
    if median <= 0:
        return False
    close = sum(1 for value in crossings if abs(value - median) <= 0.05 * median)
    return close / len(crossings) >= 0.9


def _ogg_vorbis_info(path: Path) -> Dict[str, Any]:
    data = path.read_bytes()
    if not data.startswith(b"OggS"):
        return {"ok": False, "error": "missing OggS capture pattern"}
    offset = 0
    channels = 0
    sample_rate = 0
    last_granule = -1
    pages = 0
    while offset + 27 <= len(data):
        if data[offset : offset + 4] != b"OggS":
            return {"ok": False, "error": f"bad Ogg page sync at byte {offset}"}
        granule = struct.unpack_from("<q", data, offset + 6)[0]
        segment_count = data[offset + 26]
        table_end = offset + 27 + segment_count
        if table_end > len(data):
            return {"ok": False, "error": "truncated Ogg segment table"}
        payload_size = sum(data[offset + 27 : table_end])
        payload_start = table_end
        payload_end = payload_start + payload_size
        if payload_end > len(data):
            return {"ok": False, "error": "truncated Ogg page payload"}
        if granule >= 0:
            last_granule = granule
        if channels == 0:
            payload = data[payload_start:payload_end]
            marker = payload.find(b"\x01vorbis")
            if marker >= 0 and marker + 16 <= len(payload):
                channels = payload[marker + 11]
                sample_rate = struct.unpack_from("<I", payload, marker + 12)[0]
        pages += 1
        offset = payload_end
    if channels == 0 or sample_rate == 0:
        return {"ok": False, "error": "missing Vorbis identification header"}
    duration = last_granule / float(sample_rate) if last_granule > 0 else 0.0
    return {
        "ok": True,
        "channels": channels,
        "sample_rate_hz": sample_rate,
        "duration_s": duration,
        "pages": pages,
    }


def _check_relative_asset_path(path_value: Any, errors: List[str], where: str) -> Optional[str]:
    if not isinstance(path_value, str) or not path_value:
        _add_error(errors, where, "asset path must be a non-empty string")
        return None
    if ".." in path_value or "\\" in path_value or not _PATH_SAFE.match(path_value):
        _add_error(errors, where, f"unsafe asset path {path_value!r}")
        return None
    if not path_value.startswith(spec.ASSET_PREFIX):
        _add_error(errors, where, f"asset path must start with {spec.ASSET_PREFIX}")
        return None
    return path_value


def _check_provenance(
    provenance: Any, errors: List[str], where: str, seen_sources: Dict[str, Dict[str, Any]]
) -> None:
    if not isinstance(provenance, list) or not provenance:
        _add_error(errors, where, "provenance must be a non-empty list")
        return
    for index, entry in enumerate(provenance):
        entry_where = f"{where}.provenance[{index}]"
        if not isinstance(entry, dict):
            _add_error(errors, entry_where, "provenance entry must be an object")
            continue
        for field in spec.REQUIRED_PROVENANCE_FIELDS:
            if field not in entry:
                _add_error(errors, entry_where, f"missing field {field!r}")
        license_name = entry.get("license")
        if license_name not in spec.ALLOWED_LICENSES:
            _add_error(errors, entry_where, f"disallowed license {license_name!r}")
        source_url = str(entry.get("source_url", ""))
        author = str(entry.get("author", ""))
        if not (source_url.startswith("https://") or source_url.startswith("http://")):
            _add_error(errors, entry_where, "source_url must be http(s)")
        lowered = f"{source_url} {author}".lower()
        for marker in spec.BANNED_SOURCE_MARKERS:
            if marker in lowered:
                _add_error(errors, entry_where, f"banned source marker {marker!r}")
        license_url = str(entry.get("license_url", ""))
        if not (license_url.startswith("https://") or license_url.startswith("http://")):
            _add_error(errors, entry_where, "license_url must be http(s)")
        original_hash = str(entry.get("original_sha256", ""))
        if not _HEX64.match(original_hash):
            _add_error(errors, entry_where, "original_sha256 must be 64 lowercase hex chars")
        edit_chain = entry.get("edit_chain")
        if not isinstance(edit_chain, list) or not edit_chain:
            _add_error(errors, entry_where, "edit_chain must be a non-empty list")
        source_id = str(entry.get("source_id", ""))
        if source_id:
            seen_sources.setdefault(source_id, entry)


def _check_one_shot_asset(
    asset: Dict[str, Any],
    file_path: Path,
    errors: List[str],
    where: str,
) -> Optional[Dict[str, Any]]:
    target = spec.CLASS_TARGETS.get(asset.get("class", ""))
    if target is None:
        _add_error(errors, where, f"unknown asset class {asset.get('class')!r}")
    if asset.get("sample_rate_hz") != spec.SAMPLE_RATE_HZ:
        _add_error(errors, where, f"one-shot sample rate must be {spec.SAMPLE_RATE_HZ}")
    if asset.get("bit_depth") != spec.BIT_DEPTH:
        _add_error(errors, where, f"one-shot bit depth must be {spec.BIT_DEPTH}")
    if asset.get("channels") != spec.ONE_SHOT_CHANNELS:
        _add_error(errors, where, f"one-shot must be mono ({spec.ONE_SHOT_CHANNELS} channel)")
    if not file_path.is_file():
        _add_error(errors, where, f"missing file {file_path}")
        return None
    try:
        info = _wav_info(file_path)
    except (wave.Error, EOFError, OSError) as error:
        _add_error(errors, where, f"unreadable WAV: {error}")
        return None
    if info["sample_rate_hz"] != spec.SAMPLE_RATE_HZ:
        _add_error(errors, where, f"WAV header sample rate {info['sample_rate_hz']} != 48000")
    if info["sample_width"] != 2:
        _add_error(errors, where, "WAV header sample width must be 16-bit (2 bytes)")
    if info["channels"] != spec.ONE_SHOT_CHANNELS:
        _add_error(errors, where, f"WAV header channels {info['channels']} != 1")
    duration = info["duration_s"]
    if duration < spec.ONE_SHOT_MIN_DURATION_S:
        _add_error(errors, where, f"one-shot duration {duration:.3f}s below {spec.ONE_SHOT_MIN_DURATION_S}s")
    if duration > spec.ONE_SHOT_MAX_DURATION_S:
        _add_error(errors, where, f"one-shot duration {duration:.3f}s above {spec.ONE_SHOT_MAX_DURATION_S}s")
    manifest_duration = float(asset.get("duration_s", -1.0))
    if abs(manifest_duration - duration) > 0.02:
        _add_error(errors, where, f"manifest duration {manifest_duration:.3f}s != file {duration:.3f}s")
    size = file_path.stat().st_size
    if size > spec.MAX_SIZE_BYTES_PER_ONESHOT:
        _add_error(errors, where, f"one-shot file size {size} exceeds per-file cap")
    if asset.get("bytes") != size:
        _add_error(errors, where, f"manifest bytes {asset.get('bytes')} != file {size}")
    digest = hashlib.sha256(file_path.read_bytes()).hexdigest()
    if asset.get("sha256") != digest:
        _add_error(errors, where, "manifest sha256 does not match file")
    if info["rms"] <= 1.0e-4:
        _add_error(errors, where, "asset is silent (RMS below -80 dBFS)")
    if _looks_like_synthetic_tone(info):
        _add_error(errors, where, "asset looks like a synthetic pure-tone placeholder")
    _check_loudness(asset, target, errors, where)
    return info


def _check_bed_asset(
    asset: Dict[str, Any],
    file_path: Path,
    errors: List[str],
    where: str,
) -> Optional[Dict[str, Any]]:
    target = spec.CLASS_TARGETS.get(asset.get("class", ""))
    if target is None:
        _add_error(errors, where, f"unknown asset class {asset.get('class')!r}")
    if asset.get("sample_rate_hz") != spec.SAMPLE_RATE_HZ:
        _add_error(errors, where, f"bed sample rate must be {spec.SAMPLE_RATE_HZ}")
    if asset.get("channels") != spec.BED_CHANNELS:
        _add_error(errors, where, f"bed must be stereo ({spec.BED_CHANNELS} channels)")
    if not file_path.is_file():
        _add_error(errors, where, f"missing file {file_path}")
        return None
    if file_path.suffix.lower() != ".ogg":
        _add_error(errors, where, "bed file must be .ogg")
    info = _ogg_vorbis_info(file_path)
    if not info.get("ok"):
        _add_error(errors, where, f"invalid OGG Vorbis: {info.get('error')}")
        return None
    if info["sample_rate_hz"] != spec.SAMPLE_RATE_HZ:
        _add_error(errors, where, f"OGG sample rate {info['sample_rate_hz']} != 48000")
    if info["channels"] != spec.BED_CHANNELS:
        _add_error(errors, where, f"OGG channels {info['channels']} != 2")
    duration = info["duration_s"]
    if duration < spec.BED_MIN_DURATION_S or duration > spec.BED_MAX_DURATION_S:
        _add_error(
            errors,
            where,
            f"bed duration {duration:.2f}s outside {spec.BED_MIN_DURATION_S:.0f}-{spec.BED_MAX_DURATION_S:.0f}s",
        )
    manifest_duration = float(asset.get("duration_s", -1.0))
    if abs(manifest_duration - duration) > 0.25:
        _add_error(errors, where, f"manifest bed duration {manifest_duration:.2f}s != OGG {duration:.2f}s")
    size = file_path.stat().st_size
    if size > spec.MAX_SIZE_BYTES_PER_BED:
        _add_error(errors, where, f"bed file size {size} exceeds per-file cap")
    if asset.get("bytes") != size:
        _add_error(errors, where, f"manifest bytes {asset.get('bytes')} != file {size}")
    digest = hashlib.sha256(file_path.read_bytes()).hexdigest()
    if asset.get("sha256") != digest:
        _add_error(errors, where, "manifest sha256 does not match file")
    if info["pages"] < 2:
        _add_error(errors, where, "OGG has too few pages to be a valid stream")
    _check_loudness(asset, target, errors, where)
    return info


def _check_loudness(
    asset: Dict[str, Any], target: Dict[str, float], errors: List[str], where: str
) -> None:
    try:
        lufs = float(asset.get("integrated_lufs"))
        true_peak = float(asset.get("true_peak_dbtp"))
    except (TypeError, ValueError):
        _add_error(errors, where, "integrated_lufs and true_peak_dbtp must be numeric")
        return
    if not math.isfinite(lufs) or not math.isfinite(true_peak):
        _add_error(errors, where, "loudness metrics must be finite")
        return
    if lufs > -1.0 or lufs < -45.0:
        _add_error(errors, where, f"integrated LUFS {lufs:.2f} outside sane range")
    if true_peak > spec.MASTER_TRUE_PEAK_MAX_DBTP:
        _add_error(errors, where, f"true peak {true_peak:.2f} dBTP above -1 dBTP")
    if true_peak > float(target["max_true_peak_dbtp"]):
        _add_error(
            errors,
            where,
            f"true peak {true_peak:.2f} dBTP above class max {target['max_true_peak_dbtp']}",
        )
    declared_target = float(asset.get("loudness_target_lufs", 0.0))
    tolerance = float(asset.get("loudness_tolerance_lu", 0.0))
    if abs(declared_target - float(target["target_lufs"])) > 2.01:
        _add_error(
            errors,
            where,
            f"asset loudness_target_lufs {declared_target} disagrees with class target {target['target_lufs']}",
        )
    if tolerance <= 0.0 or tolerance > 6.0:
        _add_error(errors, where, f"loudness_tolerance_lu {tolerance} out of range")
    if lufs < float(target["min_lufs"]) - 0.05 or lufs > float(target["max_lufs"]) + 0.05:
        _add_error(
            errors,
            where,
            f"integrated LUFS {lufs:.2f} outside class window "
            f"{target['min_lufs']}..{target['max_lufs']} LUFS",
        )


def validate_manifest(
    repo_root: Path,
    manifest_path: Path,
) -> Dict[str, Any]:
    errors: List[str] = []
    warnings: List[str] = []
    summary: Dict[str, Any] = {}
    try:
        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        return {"ok": False, "errors": [f"manifest unreadable: {error}"], "warnings": [], "summary": {}}
    if not isinstance(manifest, dict):
        return {"ok": False, "errors": ["manifest root must be an object"], "warnings": [], "summary": {}}

    for key in ("schema", "era", "format", "budgets", "buses", "zones", "class_targets", "events", "assets"):
        if key not in manifest:
            _add_error(errors, "root", f"missing top-level field {key!r}")
    if manifest.get("schema") != spec.SCHEMA:
        _add_error(errors, "root", f"schema must be {spec.SCHEMA!r}")
    if manifest.get("era") != spec.ERA:
        _add_error(errors, "root", f"era must be {spec.ERA!r}")

    fmt = manifest.get("format", {})
    if isinstance(fmt, dict):
        if fmt.get("sample_rate_hz") != spec.SAMPLE_RATE_HZ:
            _add_error(errors, "format", "sample_rate_hz must be 48000")
        if fmt.get("bit_depth") != spec.BIT_DEPTH:
            _add_error(errors, "format", "bit_depth must be 16")
        if fmt.get("one_shot_channels") != spec.ONE_SHOT_CHANNELS:
            _add_error(errors, "format", "one_shot_channels must be 1")
        if fmt.get("bed_channels") != spec.BED_CHANNELS:
            _add_error(errors, "format", "bed_channels must be 2")
        if fmt.get("bed_codec") != "ogg-vorbis":
            _add_error(errors, "format", "bed_codec must be ogg-vorbis")
    else:
        _add_error(errors, "format", "format must be an object")

    budgets = manifest.get("budgets", {})
    if isinstance(budgets, dict):
        if float(budgets.get("storage_budget_mb", 0)) != spec.STORAGE_BUDGET_MB:
            _add_error(errors, "budgets", "storage_budget_mb must be 60")
        if budgets.get("synthetic_sine_tones_allowed") is not False:
            _add_error(errors, "budgets", "synthetic_sine_tones_allowed must be false")
        if budgets.get("master_true_peak_dbtp_max") != spec.MASTER_TRUE_PEAK_MAX_DBTP:
            _add_error(errors, "budgets", "master_true_peak_dbtp_max must be -1.0")
    else:
        _add_error(errors, "budgets", "budgets must be an object")

    buses = manifest.get("buses", [])
    bus_names = set()
    if isinstance(buses, list):
        for index, entry in enumerate(buses):
            if not isinstance(entry, dict) or "name" not in entry:
                _add_error(errors, f"buses[{index}]", "bus entry must be an object with name")
                continue
            bus_names.add(entry["name"])
        for required in spec.REQUIRED_BUSES:
            if required not in bus_names:
                _add_error(errors, "buses", f"missing required bus {required!r}")
    else:
        _add_error(errors, "buses", "buses must be a list")

    zones = manifest.get("zones", {})
    if not isinstance(zones, dict):
        _add_error(errors, "zones", "zones must be an object")
    else:
        for zone_name in spec.REQUIRED_ZONES:
            entry = zones.get(zone_name)
            if not isinstance(entry, dict):
                _add_error(errors, "zones", f"missing required zone {zone_name!r}")
                continue
            reverb_bus = entry.get("reverb_bus", "")
            if reverb_bus and reverb_bus not in bus_names:
                _add_error(errors, f"zones[{zone_name}]", f"unknown reverb bus {reverb_bus!r}")
            if entry.get("bus") not in bus_names:
                _add_error(errors, f"zones[{zone_name}]", f"unknown audio bus {entry.get('bus')!r}")
            amount = entry.get("amount")
            if not isinstance(amount, (int, float)) or isinstance(amount, bool) or not (0.0 <= float(amount) <= 1.0):
                _add_error(errors, f"zones[{zone_name}]", "amount must be numeric in 0..1")
        if zones != bus_layout.ZONE_REVERB:
            _add_error(errors, "zones", "zones must match tools/ww1_audio/bus_layout.py ZONE_REVERB")

    class_targets = manifest.get("class_targets", {})
    if isinstance(class_targets, dict):
        for class_name, target in spec.CLASS_TARGETS.items():
            entry = class_targets.get(class_name)
            if not isinstance(entry, dict):
                _add_error(errors, "class_targets", f"missing class {class_name!r}")
                continue
            if abs(float(entry.get("target_lufs", 999)) - target["target_lufs"]) > 0.01:
                _add_error(errors, "class_targets", f"{class_name} target_lufs mismatch")
            if abs(float(entry.get("min_lufs", 999)) - target["min_lufs"]) > 0.01:
                _add_error(errors, "class_targets", f"{class_name} min_lufs mismatch")
            if abs(float(entry.get("max_lufs", -999)) - target["max_lufs"]) > 0.01:
                _add_error(errors, "class_targets", f"{class_name} max_lufs mismatch")
            if abs(float(entry.get("max_true_peak_dbtp", 0)) - target["max_true_peak_dbtp"]) > 0.01:
                _add_error(errors, "class_targets", f"{class_name} max_true_peak_dbtp mismatch")
    else:
        _add_error(errors, "class_targets", "class_targets must be an object")

    assets_root = (repo_root / spec.ASSET_PREFIX).resolve()
    assets = manifest.get("assets", {})
    events = manifest.get("events", [])
    if not isinstance(assets, dict):
        _add_error(errors, "assets", "assets must be an object keyed by asset path")
        assets = {}
    if not isinstance(events, list):
        _add_error(errors, "events", "events must be a list")
        events = []
    if len(events) > spec.MAX_EVENTS:
        _add_error(errors, "events", f"too many events ({len(events)} > {spec.MAX_EVENTS})")
    if len(assets) > spec.MAX_ASSETS:
        _add_error(errors, "assets", f"too many assets ({len(assets)} > {spec.MAX_ASSETS})")

    seen_sources: Dict[str, Dict[str, Any]] = {}
    asset_bytes = 0
    class_counts: Dict[str, int] = {}
    license_counts: Dict[str, int] = {}
    total_duration = 0.0
    one_shot_count = 0
    bed_count = 0
    for asset_key in sorted(assets.keys()):
        asset = assets[asset_key]
        where = f"assets[{asset_key}]"
        if not isinstance(asset, dict):
            _add_error(errors, where, "asset must be an object")
            continue
        for field in spec.REQUIRED_ASSET_FIELDS:
            if field not in asset:
                _add_error(errors, where, f"missing field {field!r}")
        path_value = asset.get("path")
        if path_value != asset_key:
            _add_error(errors, where, "asset key must equal its path field")
        checked_path = _check_relative_asset_path(path_value, errors, where)
        if asset.get("layer_role") not in spec.ALLOWED_LAYER_ROLES:
            _add_error(errors, where, f"invalid layer_role {asset.get('layer_role')!r}")
        if asset.get("qa_status") not in spec.PLACEHOLDER_QA:
            _add_error(errors, where, f"invalid qa_status {asset.get('qa_status')!r}")
        _check_provenance(asset.get("provenance"), errors, where, seen_sources)
        if not checked_path:
            continue
        file_path = repo_root / checked_path
        try:
            file_path.resolve().relative_to(assets_root)
        except ValueError:
            _add_error(errors, where, "asset path escapes the ww1 audio directory")
            continue
        kind = asset.get("kind")
        if kind == "one_shot":
            info = _check_one_shot_asset(asset, file_path, errors, where)
            one_shot_count += 1
        elif kind == "bed":
            info = _check_bed_asset(asset, file_path, errors, where)
            bed_count += 1
        else:
            _add_error(errors, where, f"invalid kind {kind!r}")
            info = None
        asset_bytes += file_path.stat().st_size if file_path.is_file() else 0
        total_duration += float(asset.get("duration_s", 0.0) or 0.0)
        class_name = str(asset.get("class", "unknown"))
        class_counts[class_name] = class_counts.get(class_name, 0) + 1
        for prov in asset.get("provenance", []) if isinstance(asset.get("provenance"), list) else []:
            if isinstance(prov, dict):
                lic = str(prov.get("license", "unknown"))
                license_counts[lic] = license_counts.get(lic, 0) + 1

    seen_events = set()
    for index, event in enumerate(events):
        where = f"events[{index}]"
        if not isinstance(event, dict):
            _add_error(errors, where, "event must be an object")
            continue
        event_id = str(event.get("event_id", ""))
        where = f"events[{event_id or index}]"
        for field in spec.REQUIRED_EVENT_FIELDS:
            if field not in event:
                _add_error(errors, where, f"missing field {field!r}")
        if not event_id:
            _add_error(errors, where, "event_id must be non-empty")
        if event_id in seen_events:
            _add_error(errors, where, "duplicate event_id")
        seen_events.add(event_id)
        for text_field in ("category", "layer", "status"):
            text_value = event.get(text_field)
            if not isinstance(text_value, str) or not text_value:
                _add_error(errors, where, f"{text_field} must be a non-empty string")
        if event.get("priority") not in spec.ALLOWED_PRIORITIES:
            _add_error(errors, where, f"invalid priority {event.get('priority')!r}")
        if event.get("kind") not in spec.ALLOWED_KINDS:
            _add_error(errors, where, f"invalid kind {event.get('kind')!r}")
        if event.get("bus") not in bus_names:
            _add_error(errors, where, f"unknown bus {event.get('bus')!r}")
        if event.get("occlusion_policy") not in spec.ALLOWED_OCCLUSION:
            _add_error(errors, where, f"invalid occlusion_policy {event.get('occlusion_policy')!r}")
        if not isinstance(event.get("loop"), bool):
            _add_error(errors, where, "loop must be boolean")
        if event.get("kind") == "bed" and event.get("loop") is not True:
            _add_error(errors, where, "bed events must set loop=true")
        if event.get("kind") == "one_shot" and event.get("loop") is not False:
            _add_error(errors, where, "one_shot events must set loop=false")
        for numeric_field in (
            "bus_volume_db",
            "lufs_target",
            "priority_score",
            "max_distance_m",
            "unit_size_m",
            "concurrency_cap",
            "random_pitch_pct",
            "random_volume_db",
        ):
            value = event.get(numeric_field)
            if not isinstance(value, (int, float)) or isinstance(value, bool):
                _add_error(errors, where, f"{numeric_field} must be numeric")
        max_distance = event.get("max_distance_m", 0)
        if isinstance(max_distance, (int, float)):
            if event.get("kind") == "bed" and max_distance != 0:
                _add_error(errors, where, "bed events must use max_distance_m=0 (2D bus)")
            if event.get("kind") == "one_shot" and max_distance < 0:
                _add_error(errors, where, "max_distance_m cannot be negative")
            if max_distance > 2500:
                _add_error(errors, where, "max_distance_m exceeds far-emitter ceiling 2500 m")
        variants = event.get("variants")
        if not isinstance(variants, list) or not variants:
            _add_error(errors, where, "variants must be a non-empty list")
            continue
        for variant in variants:
            if not isinstance(variant, str) or variant not in assets:
                _add_error(errors, where, f"variant {variant!r} has no asset record")
                continue
            asset = assets[variant]
            if asset.get("kind") != event.get("kind"):
                _add_error(errors, where, f"variant {variant!r} kind mismatch")
            if asset.get("event_id") != event_id:
                _add_error(errors, where, f"variant {variant!r} asset.event_id mismatch")
            if event.get("kind") == "one_shot":
                tolerance = 0.01
                if isinstance(event.get("lufs_target"), (int, float)):
                    if abs(float(asset.get("loudness_target_lufs", 0)) - float(event["lufs_target"])) > tolerance:
                        _add_error(errors, where, f"variant {variant!r} loudness target != event lufs_target")

    if not events:
        _add_error(errors, "events", "manifest must define at least one event")
    if not assets:
        _add_error(errors, "assets", "manifest must define at least one asset")

    # Orphan assets (asset exists but no event references it) are a manifest drift bug.
    referenced = set()
    for event in events:
        if isinstance(event, dict) and isinstance(event.get("variants"), list):
            referenced.update(v for v in event["variants"] if isinstance(v, str))
    for asset_key in sorted(assets.keys()):
        if asset_key not in referenced:
            _add_error(errors, f"assets[{asset_key}]", "orphan asset is not referenced by any event")

    # Unmanifested files in the asset directory (the manifest itself is allowed).
    manifest_resolved = manifest_path.resolve()
    if assets_root.is_dir():
        for file_path in sorted(assets_root.rglob("*")):
            if not file_path.is_file():
                continue
            if file_path.suffix.lower() in (".import", ".uid"):
                continue
            if file_path.resolve() == manifest_resolved:
                continue
            relative = file_path.relative_to(repo_root).as_posix()
            if relative not in assets:
                _add_error(errors, "assets_dir", f"unmanifested file {relative}")

    total_mb = asset_bytes / (1024.0 * 1024.0)
    if total_mb > spec.STORAGE_BUDGET_MB:
        _add_error(
            errors,
            "budgets",
            f"total audio size {total_mb:.2f} MB exceeds {spec.STORAGE_BUDGET_MB:.0f} MB budget",
        )
    low, high = spec.P0_STORAGE_TARGET_MB
    if total_mb < low:
        warnings.append(
            f"partial pack: total size {total_mb:.2f} MB below P0 target {low:.0f}-{high:.0f} MB"
        )
    elif total_mb > high:
        warnings.append(
            f"pack size {total_mb:.2f} MB above P0 target {low:.0f}-{high:.0f} MB (within 60 MB hard cap)"
        )

    summary = {
        "schema": manifest.get("schema"),
        "events": len(events),
        "assets": len(assets),
        "one_shots": one_shot_count,
        "beds": bed_count,
        "total_duration_s": round(total_duration, 2),
        "total_bytes": asset_bytes,
        "total_mb": round(total_mb, 2),
        "p0_target_mb": [low, high],
        "budget_mb": spec.STORAGE_BUDGET_MB,
        "licenses": license_counts,
        "classes": class_counts,
        "verified_sources": len(seen_sources),
    }
    return {"ok": not errors, "errors": errors, "warnings": warnings, "summary": summary}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo-root", type=Path, default=REPO_ROOT)
    parser.add_argument("--manifest", type=Path, default=None)
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args()
    manifest_path = args.manifest or (args.repo_root / spec.MANIFEST_REL_PATH)
    result = validate_manifest(args.repo_root, manifest_path)
    if args.json:
        print(json.dumps(result, indent=2))
    else:
        for warning in result["warnings"]:
            print(f"WARN {warning}")
        if result["ok"]:
            s = result["summary"]
            print(
                "PASS ww1 audio manifest: "
                f"{s['events']} events, {s['one_shots']} one-shots, {s['beds']} beds, "
                f"{s['total_duration_s']:.1f}s, {s['total_mb']:.2f} MB, "
                f"sources={s['verified_sources']}, licenses={s['licenses']}"
            )
        else:
            for error in result["errors"]:
                print(f"FAIL {error}")
            print(f"FAILED with {len(result['errors'])} error(s)")
    return 0 if result["ok"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
