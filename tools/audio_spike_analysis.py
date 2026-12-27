"""Stdlib-only acoustic analysis for the Janus audio spike.

Reads the committed WAV assets and reports loudness, dynamics, spectral
balance, tonal prominence, transient decay and loop statistics so the
synthetic-placeholder character of the current set can be measured instead
of asserted. No third-party packages are used.

Usage:
    python tools/audio_spike_analysis.py
    python tools/audio_spike_analysis.py --json-out report.json
"""

from __future__ import annotations

import argparse
import array
import json
import math
import statistics
import wave
from dataclasses import asdict, dataclass
from pathlib import Path
from typing import Dict, List, Sequence, Tuple

REPO_ROOT = Path(__file__).resolve().parents[1]
DEFAULT_AUDIO_DIR = REPO_ROOT / "game" / "assets" / "audio"
FFT_SIZE = 2048
MAX_SPECTRAL_FRAMES = 256


@dataclass
class FileMetrics:
    name: str
    category: str
    duration_s: float
    sample_rate: int
    channels: int
    peak_dbfs: float
    rms_dbfs: float
    crest_db: float
    approx_lufs: float
    dc_offset: float
    head_energy_pct_50ms: float
    tail_energy_pct_250ms: float
    tail_energy_pct_500ms: float
    time_to_peak_ms: float
    decay_20db_ms: float
    decay_40db_ms: float
    spectral_centroid_hz: float
    rolloff_85_hz: float
    rolloff_95_hz: float
    spectral_flatness: float
    spectral_flux: float
    tonal_peak_hz: float
    tonal_peak_db: float
    band_sub_pct: float
    band_low_pct: float
    band_mid_pct: float
    band_high_pct: float
    band_air_pct: float
    zcr_hz: float
    envelope_modulation_db: float
    active_fraction: float
    loop_seam_delta: float


def _category(name: str) -> str:
    if name.startswith("weapon_") or name.startswith("enemy_"):
        return "weapon_fire"
    if name.startswith(("reload_", "bolt_", "empty_", "ads_")):
        return "weapon_handling"
    if name.startswith(("impact_", "bullet_")):
        return "impact_or_whiz"
    if name.startswith(("footstep_", "jump_", "land_")):
        return "movement"
    if name.startswith(("ui_", "radio_", "briefing_", "extraction_", "hold_", "wave_")):
        return "ui_or_cue"
    if name.startswith(("amb_", "event_")):
        return "ambient"
    if name.startswith("music_"):
        return "music"
    return "other"


def _read_wav(path: Path) -> Tuple[int, int, List[float]]:
    with wave.open(str(path), "rb") as reader:
        channels = reader.getnchannels()
        width = reader.getsampwidth()
        rate = reader.getframerate()
        frames = reader.getnframes()
        raw = reader.readframes(frames)
    if width != 2:
        raise ValueError(f"unsupported sample width {width} in {path.name}")
    ints = array.array("h")
    ints.frombytes(raw)
    if channels == 1:
        return rate, channels, [v / 32768.0 for v in ints]
    mono: List[float] = []
    for i in range(0, len(ints), channels):
        mono.append(sum(ints[i + c] for c in range(channels)) / (channels * 32768.0))
    return rate, channels, mono


def _db(value: float) -> float:
    return 20.0 * math.log10(max(value, 1.0e-9))


def _percentile(sorted_values: Sequence[float], fraction: float) -> float:
    if not sorted_values:
        return 0.0
    index = (len(sorted_values) - 1) * fraction
    low = int(math.floor(index))
    high = int(math.ceil(index))
    if low == high:
        return sorted_values[low]
    blend = index - low
    return sorted_values[low] * (1.0 - blend) + sorted_values[high] * blend


def _fft(values: List[complex]) -> List[complex]:
    n = len(values)
    if n == 1:
        return values
    even = _fft(values[0::2])
    odd = _fft(values[1::2])
    out = [0j] * n
    half = n // 2
    for k in range(half):
        twiddle = complex(math.cos(-math.tau * k / n), math.sin(-math.tau * k / n)) * odd[k]
        out[k] = even[k] + twiddle
        out[k + half] = even[k] - twiddle
    return out


def _k_weight_filters(sample_rate: int) -> Tuple[Tuple[float, float, float, float, float], Tuple[float, float, float, float, float]]:
    # RBJ-style approximations of the BS.1770 K-weighting shelf and high-pass at any rate.
    shelf_f0 = 1681.974450955533
    shelf_gain = 3.999843853973347
    shelf_q = 0.7071752369554196
    a = 10.0 ** (shelf_gain / 40.0)
    w0 = math.tau * shelf_f0 / sample_rate
    alpha = math.sin(w0) / (2.0 * shelf_q)
    cos_w0 = math.cos(w0)
    sqrt_a = math.sqrt(a)
    b0 = a * ((a + 1.0) + (a - 1.0) * cos_w0 + 2.0 * sqrt_a * alpha)
    b1 = -2.0 * a * ((a - 1.0) + (a + 1.0) * cos_w0)
    b2 = a * ((a + 1.0) + (a - 1.0) * cos_w0 - 2.0 * sqrt_a * alpha)
    a0 = (a + 1.0) - (a - 1.0) * cos_w0 + 2.0 * sqrt_a * alpha
    a1 = 2.0 * ((a - 1.0) - (a + 1.0) * cos_w0)
    a2 = (a + 1.0) - (a - 1.0) * cos_w0 - 2.0 * sqrt_a * alpha
    shelf = (b0 / a0, b1 / a0, b2 / a0, a1 / a0, a2 / a0)

    hp_f0 = 38.13547087602444
    hp_q = 0.5003270373238773
    w0 = math.tau * hp_f0 / sample_rate
    alpha = math.sin(w0) / (2.0 * hp_q)
    cos_w0 = math.cos(w0)
    hb0 = (1.0 + cos_w0) / 2.0
    hb1 = -(1.0 + cos_w0)
    hb2 = (1.0 + cos_w0) / 2.0
    ha0 = 1.0 + alpha
    ha1 = -2.0 * cos_w0
    ha2 = 1.0 - alpha
    highpass = (hb0 / ha0, hb1 / ha0, hb2 / ha0, ha1 / ha0, ha2 / ha0)
    return shelf, highpass


def _biquad(samples: Sequence[float], coeffs: Tuple[float, float, float, float, float]) -> List[float]:
    b0, b1, b2, a1, a2 = coeffs
    out: List[float] = []
    z1 = 0.0
    z2 = 0.0
    for x in samples:
        y = b0 * x + z1
        z1 = b1 * x - a1 * y + z2
        z2 = b2 * x - a2 * y
        out.append(y)
    return out


def _approx_lufs(samples: Sequence[float], sample_rate: int) -> float:
    shelf, highpass = _k_weight_filters(sample_rate)
    weighted = _biquad(_biquad(samples, shelf), highpass)
    block = max(1, int(0.4 * sample_rate))
    hop = max(1, int(0.1 * sample_rate))
    if len(weighted) < block:
        power = sum(v * v for v in weighted) / max(1, len(weighted))
        return -0.691 + 10.0 * math.log10(max(power, 1.0e-12))
    block_powers: List[float] = []
    for start in range(0, len(weighted) - block + 1, hop):
        chunk = weighted[start:start + block]
        block_powers.append(sum(v * v for v in chunk) / block)
    absolute = [p for p in block_powers if -0.691 + 10.0 * math.log10(max(p, 1.0e-12)) > -70.0]
    if not absolute:
        return -80.0
    mean_abs = sum(absolute) / len(absolute)
    relative_gate = -0.691 + 10.0 * math.log10(max(mean_abs, 1.0e-12)) - 10.0
    gated = [p for p in absolute if -0.691 + 10.0 * math.log10(max(p, 1.0e-12)) > relative_gate]
    if not gated:
        gated = absolute
    mean_power = sum(gated) / len(gated)
    return -0.691 + 10.0 * math.log10(max(mean_power, 1.0e-12))


def _envelope_metrics(samples: Sequence[float], sample_rate: int) -> Tuple[float, float]:
    window = max(1, int(0.01 * sample_rate))
    peaks: List[float] = []
    for start in range(0, len(samples) - window + 1, window):
        chunk = samples[start:start + window]
        peaks.append(math.sqrt(sum(v * v for v in chunk) / window))
    if not peaks:
        return 0.0, 1.0
    highest = max(peaks)
    if highest <= 1.0e-8:
        return 0.0, 1.0
    db_values = sorted(_db(v / highest) for v in peaks)
    modulation = _percentile(db_values, 0.9) - _percentile(db_values, 0.1)
    active = sum(1 for db in db_values if db > -40.0) / len(db_values)
    return modulation, active


def analyze_file(path: Path) -> FileMetrics:
    rate, channels, samples = _read_wav(path)
    n = len(samples)
    duration = n / rate
    peak = max(abs(v) for v in samples) if samples else 0.0
    rms = math.sqrt(sum(v * v for v in samples) / max(1, n))
    peak_index = max(range(n), key=lambda i: abs(samples[i])) if samples else 0
    time_to_peak_ms = peak_index * 1000.0 / rate
    head_end = min(n, int(0.05 * rate))
    total_energy = sum(v * v for v in samples) or 1.0e-12
    head_energy = 100.0 * sum(v * v for v in samples[:head_end]) / total_energy
    tail_250 = 100.0 * sum(v * v for v in samples[int(0.25 * rate):]) / total_energy
    tail_500 = 100.0 * sum(v * v for v in samples[int(0.5 * rate):]) / total_energy
    env_window = max(1, int(0.005 * rate))
    peak_rms = math.sqrt(sum(v * v for v in samples[peak_index:peak_index + env_window]) / max(1, min(env_window, n - peak_index)))
    if peak_rms <= 1.0e-9:
        peak_rms = peak
    decay_20 = duration * 1000.0 - time_to_peak_ms
    decay_40 = decay_20
    for start in range(peak_index, n - env_window + 1, env_window):
        chunk = samples[start:start + env_window]
        value = math.sqrt(sum(v * v for v in chunk) / env_window)
        if value >= peak_rms * 0.1:
            decay_20 = (start + env_window) * 1000.0 / rate - time_to_peak_ms
        if value >= peak_rms * 0.01:
            decay_40 = (start + env_window) * 1000.0 / rate - time_to_peak_ms
    decay_20 = max(0.0, decay_20)
    decay_40 = max(0.0, decay_40)

    window = [0.5 - 0.5 * math.cos(math.tau * i / (FFT_SIZE - 1)) for i in range(FFT_SIZE)]
    usable = max(1, n - FFT_SIZE)
    hop = FFT_SIZE if n <= FFT_SIZE * MAX_SPECTRAL_FRAMES else max(FFT_SIZE, usable // MAX_SPECTRAL_FRAMES)
    power_sum = [0.0] * (FFT_SIZE // 2)
    frame_count = 0
    flux_total = 0.0
    previous: List[float] | None = None
    zcr = 0
    for i in range(1, n):
        if (samples[i - 1] < 0.0) != (samples[i] < 0.0):
            zcr += 1
    for start in range(0, max(1, n - FFT_SIZE + 1), hop):
        frame = samples[start:start + FFT_SIZE]
        if len(frame) < FFT_SIZE:
            frame = frame + [0.0] * (FFT_SIZE - len(frame))
        spectrum = _fft([complex(frame[i] * window[i], 0.0) for i in range(FFT_SIZE)])
        magnitudes = [abs(spectrum[k]) for k in range(FFT_SIZE // 2)]
        for k in range(FFT_SIZE // 2):
            value = magnitudes[k]
            power_sum[k] += value * value
        if previous is not None:
            magnitude_sum = sum(magnitudes)
            if magnitude_sum > 1.0e-6:
                diff = sum(abs(magnitudes[k] - previous[k]) for k in range(FFT_SIZE // 2))
                flux_total += min(2.0, diff / magnitude_sum)
        previous = magnitudes
        frame_count += 1
    frame_count = max(1, frame_count)
    freqs = [k * rate / FFT_SIZE for k in range(FFT_SIZE // 2)]
    total_power = sum(power_sum) or 1.0e-12
    centroid = sum(freqs[k] * power_sum[k] for k in range(len(freqs))) / total_power
    cumulative = 0.0
    rolloff_85 = freqs[-1]
    rolloff_95 = freqs[-1]
    for k in range(len(freqs)):
        cumulative += power_sum[k]
        if rolloff_85 == freqs[-1] and cumulative >= total_power * 0.85:
            rolloff_85 = freqs[k]
        if cumulative >= total_power * 0.95:
            rolloff_95 = freqs[k]
            break
    eps = total_power / len(power_sum) * 1.0e-12
    log_mean = sum(math.log(power_sum[k] + eps) for k in range(len(power_sum))) / len(power_sum)
    arithmetic_mean = total_power / len(power_sum)
    flatness = math.exp(log_mean) / max(arithmetic_mean, 1.0e-12)
    sorted_power = sorted(power_sum)
    median_power = sorted_power[len(sorted_power) // 2]
    peak_bin = max(range(len(power_sum)), key=lambda k: power_sum[k])
    tonal_peak_hz = freqs[peak_bin]
    tonal_peak_db = 10.0 * math.log10(max(power_sum[peak_bin], 1.0e-12) / max(median_power, 1.0e-12))
    bands = {"sub": 0.0, "low": 0.0, "mid": 0.0, "high": 0.0, "air": 0.0}
    for k, freq in enumerate(freqs):
        if freq < 120.0:
            bands["sub"] += power_sum[k]
        elif freq < 500.0:
            bands["low"] += power_sum[k]
        elif freq < 2000.0:
            bands["mid"] += power_sum[k]
        elif freq < 6000.0:
            bands["high"] += power_sum[k]
        else:
            bands["air"] += power_sum[k]
    modulation, active = _envelope_metrics(samples, rate)
    seam = abs(samples[-1] - samples[0]) if samples else 0.0
    return FileMetrics(
        name=path.stem,
        category=_category(path.stem),
        duration_s=round(duration, 4),
        sample_rate=rate,
        channels=channels,
        peak_dbfs=round(_db(peak), 2),
        rms_dbfs=round(_db(rms), 2),
        crest_db=round(_db(peak) - _db(rms), 2),
        approx_lufs=round(_approx_lufs(samples, rate), 2),
        dc_offset=round(abs(sum(samples) / max(1, n)), 5),
        head_energy_pct_50ms=round(head_energy, 2),
        tail_energy_pct_250ms=round(tail_250, 2),
        tail_energy_pct_500ms=round(tail_500, 2),
        time_to_peak_ms=round(time_to_peak_ms, 2),
        decay_20db_ms=round(decay_20, 2),
        decay_40db_ms=round(decay_40, 2),
        spectral_centroid_hz=round(centroid, 1),
        rolloff_85_hz=round(rolloff_85, 1),
        rolloff_95_hz=round(rolloff_95, 1),
        spectral_flatness=round(flatness, 6),
        spectral_flux=round(flux_total / max(1, frame_count - 1), 4),
        tonal_peak_hz=round(tonal_peak_hz, 1),
        tonal_peak_db=round(tonal_peak_db, 2),
        band_sub_pct=round(100.0 * bands["sub"] / total_power, 2),
        band_low_pct=round(100.0 * bands["low"] / total_power, 2),
        band_mid_pct=round(100.0 * bands["mid"] / total_power, 2),
        band_high_pct=round(100.0 * bands["high"] / total_power, 2),
        band_air_pct=round(100.0 * bands["air"] / total_power, 2),
        zcr_hz=round(zcr / max(0.001, duration), 1),
        envelope_modulation_db=round(modulation, 2),
        active_fraction=round(active, 3),
        loop_seam_delta=round(seam, 5),
    )


def summarize(metrics: Sequence[FileMetrics]) -> Dict[str, Dict[str, float]]:
    categories: Dict[str, List[FileMetrics]] = {}
    for item in metrics:
        categories.setdefault(item.category, []).append(item)
    summary: Dict[str, Dict[str, float]] = {}
    for category, items in sorted(categories.items()):
        summary[category] = {
            "count": float(len(items)),
            "mean_duration_s": round(statistics.fmean(m.duration_s for m in items), 3),
            "mean_lufs": round(statistics.fmean(m.approx_lufs for m in items), 2),
            "min_lufs": round(min(m.approx_lufs for m in items), 2),
            "max_lufs": round(max(m.approx_lufs for m in items), 2),
            "mean_crest_db": round(statistics.fmean(m.crest_db for m in items), 2),
            "mean_tonal_peak_db": round(statistics.fmean(m.tonal_peak_db for m in items), 2),
            "mean_spectral_centroid_hz": round(statistics.fmean(m.spectral_centroid_hz for m in items), 1),
            "mean_air_pct": round(statistics.fmean(m.band_air_pct for m in items), 2),
            "mean_tail_energy_pct_250ms": round(statistics.fmean(m.tail_energy_pct_250ms for m in items), 2),
        }
    return summary


def format_table(metrics: Sequence[FileMetrics]) -> str:
    headers = [
        "name", "cat", "dur", "peak", "rms", "crest", "lufs", "tonal_hz", "tonal_db",
        "cent_hz", "air%", "head50%", "tail250%", "dec20ms", "flat", "flux", "seam",
    ]
    rows = []
    for m in metrics:
        rows.append([
            m.name, m.category[:10], f"{m.duration_s:.2f}", f"{m.peak_dbfs:.1f}", f"{m.rms_dbfs:.1f}",
            f"{m.crest_db:.1f}", f"{m.approx_lufs:.1f}", f"{m.tonal_peak_hz:.0f}", f"{m.tonal_peak_db:.1f}",
            f"{m.spectral_centroid_hz:.0f}", f"{m.band_air_pct:.1f}", f"{m.head_energy_pct_50ms:.1f}",
            f"{m.tail_energy_pct_250ms:.1f}", f"{m.decay_20db_ms:.0f}", f"{m.spectral_flatness:.4f}",
            f"{m.spectral_flux:.3f}", f"{m.loop_seam_delta:.4f}",
        ])
    widths = [max(len(headers[i]), *(len(row[i]) for row in rows)) for i in range(len(headers))]
    lines = ["  ".join(headers[i].ljust(widths[i]) for i in range(len(headers)))]
    lines.append("  ".join("-" * widths[i] for i in range(len(headers))))
    for row in rows:
        lines.append("  ".join(row[i].ljust(widths[i]) for i in range(len(headers))))
    return "\n".join(lines)


def analyze_directory(audio_dir: Path) -> Tuple[List[FileMetrics], Dict[str, Dict[str, float]], int]:
    paths = sorted(audio_dir.glob("*.wav"))
    metrics = [analyze_file(path) for path in paths]
    total_bytes = sum(path.stat().st_size for path in paths)
    return metrics, summarize(metrics), total_bytes


def main() -> int:
    parser = argparse.ArgumentParser(description="Analyze Janus WAV audio assets with the Python standard library.")
    parser.add_argument("--audio-dir", default=str(DEFAULT_AUDIO_DIR), help="Directory containing WAV files")
    parser.add_argument("--json-out", default="", help="Optional path for the full JSON report")
    args = parser.parse_args()
    audio_dir = Path(args.audio_dir)
    metrics, summary, total_bytes = analyze_directory(audio_dir)
    print(f"files={len(metrics)} bytes={total_bytes} total_duration_s={sum(m.duration_s for m in metrics):.2f}")
    print(format_table(metrics))
    print("category summary:")
    for category, values in summary.items():
        parts = [f"{key}={value}" for key, value in values.items()]
        print(f"  {category}: " + " ".join(parts))
    if args.json_out:
        payload = {
            "audio_dir": str(audio_dir),
            "total_bytes": total_bytes,
            "summary": summary,
            "files": [asdict(m) for m in metrics],
        }
        Path(args.json_out).write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
