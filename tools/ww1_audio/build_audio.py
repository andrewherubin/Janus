"""Build WW1 audio assets from verified CC0 sources with local ffmpeg.

Dev-only pipeline: reads tools/ww1_audio/sources.json (Freesound CC0 lock),
converts selected sources into committed assets under game/assets/eras/ww1/audio/
(48 kHz 16-bit PCM mono WAV one-shots, 48 kHz stereo OGG Vorbis loop beds),
normalises loudness per asset class with ffmpeg ebur128/limiter, records
provenance/edit chains and writes game/assets/eras/ww1/audio/ww1_audio_manifest.json.

Raw downloads stay outside the repository in --cache-dir; intermediate files
stay in --work-dir.

Usage:
    python tools/ww1_audio/build_audio.py --ffmpeg <ffmpeg.exe> --ffprobe <ffprobe.exe> \
        --cache-dir <raw cache> --work-dir <temp work dir>
"""

from __future__ import annotations

import argparse
import array
import hashlib
import json
import math
import shutil
import subprocess
import sys
import wave
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Dict, List, Optional, Sequence, Tuple

sys.path.insert(0, str(Path(__file__).resolve().parent))
import audio_spec as spec  # noqa: E402
import bus_layout as buses  # noqa: E402
import recipe_ww1_p0  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parents[2]
SOURCES_PATH = REPO_ROOT / "tools" / "ww1_audio" / "sources.json"
MANIFEST_PATH = REPO_ROOT / spec.MANIFEST_REL_PATH
ASSET_ROOT = REPO_ROOT / spec.ASSET_PREFIX


class FfmpegError(RuntimeError):
    pass


class Builder:
    def __init__(
        self,
        ffmpeg: Path,
        ffprobe: Path,
        cache_dir: Path,
        work_dir: Path,
        only_prefix: Optional[str] = None,
        sources_path: Path = SOURCES_PATH,
    ) -> None:
        self.ffmpeg = str(ffmpeg)
        self.ffprobe = str(ffprobe)
        self.cache_dir = cache_dir
        self.work_dir = work_dir
        self.only_prefix = only_prefix
        self.decode_dir = work_dir / "decoded"
        self.extract_dir = work_dir / "extract"
        self.render_dir = work_dir / "render"
        for directory in (self.decode_dir, self.extract_dir, self.render_dir):
            directory.mkdir(parents=True, exist_ok=True)
        self.sources = {
            entry["source_id"]: entry
            for entry in json.loads(sources_path.read_text(encoding="utf-8"))
        }
        self._segments_cache: Dict[Tuple[Any, ...], List[Dict[str, float]]] = {}
        self._decode_cache: Dict[Tuple[str, int], Path] = {}
        self.events: List[Dict[str, Any]] = []
        self.assets: Dict[str, Dict[str, Any]] = {}
        self._counter = 0

    # -- ffmpeg helpers -------------------------------------------------
    def run(self, args: Sequence[str]) -> subprocess.CompletedProcess:
        result = subprocess.run(
            args,
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            check=False,
        )
        if result.returncode != 0:
            raise FfmpegError(
                f"command failed ({result.returncode}): {' '.join(args[:6])}...\n{result.stderr[-1200:]}"
            )
        return result

    def ffmpeg_version(self) -> str:
        result = self.run([self.ffmpeg, "-hide_banner", "-version"])
        return result.stdout.splitlines()[0].strip()

    def decode(self, source_id: str, channels: int) -> Path:
        key = (source_id, channels)
        if key in self._decode_cache:
            return self._decode_cache[key]
        if source_id not in self.sources:
            raise KeyError(f"unknown source {source_id}")
        raw = self.cache_dir / self.sources[source_id]["cache_filename"]
        if not raw.is_file():
            raise FileNotFoundError(f"missing cached raw source {raw}")
        out = self.decode_dir / f"{source_id}_{channels}ch.wav"
        if not out.is_file():
            self.run(
                [
                    self.ffmpeg,
                    "-hide_banner",
                    "-y",
                    "-i",
                    str(raw),
                    "-ar",
                    str(spec.SAMPLE_RATE_HZ),
                    "-ac",
                    str(channels),
                    "-c:a",
                    "pcm_s16le",
                    str(out),
                ]
            )
        self._decode_cache[key] = out
        return out

    @staticmethod
    def _read_wave(path: Path) -> Tuple[int, int, array.array]:
        with wave.open(str(path), "rb") as reader:
            channels = reader.getnchannels()
            rate = reader.getframerate()
            frames = reader.getnframes()
            if reader.getsampwidth() != 2:
                raise ValueError(f"expected 16-bit wav {path}")
            raw = reader.readframes(frames)
        ints = array.array("h")
        ints.frombytes(raw)
        return rate, channels, ints

    @staticmethod
    def _write_mono(path: Path, rate: int, samples: Sequence[float]) -> None:
        ints = array.array("h", (max(-32768, min(32767, int(round(v * 32768.0)))) for v in samples))
        with wave.open(str(path), "wb") as writer:
            writer.setnchannels(1)
            writer.setsampwidth(2)
            writer.setframerate(rate)
            writer.writeframes(ints.tobytes())

    @staticmethod
    def _write_stereo(path: Path, rate: int, interleaved: Sequence[float]) -> None:
        ints = array.array("h", (max(-32768, min(32767, int(round(v * 32768.0)))) for v in interleaved))
        with wave.open(str(path), "wb") as writer:
            writer.setnchannels(2)
            writer.setsampwidth(2)
            writer.setframerate(rate)
            writer.writeframes(ints.tobytes())

    # -- segment detection ---------------------------------------------
    def detect_segments(
        self,
        source_id: str,
        threshold_db: float = -42.0,
        min_s: float = 0.08,
        max_s: float = 3.2,
        pre_s: float = 0.012,
        post_s: float = 0.05,
        min_gap_s: float = 0.12,
        relative: float = 0.08,
        merge_gap_s: float = 0.08,
    ) -> List[Dict[str, float]]:
        key = (
            source_id,
            threshold_db,
            min_s,
            max_s,
            pre_s,
            post_s,
            min_gap_s,
            relative,
            merge_gap_s,
        )
        if key in self._segments_cache:
            return self._segments_cache[key]
        path = self.decode(source_id, 1)
        rate, _, ints = self._read_wave(path)
        samples = [v / 32768.0 for v in ints]
        win = max(1, int(rate * 0.01))
        frame_rms: List[float] = []
        for start in range(0, len(samples), win):
            chunk = samples[start : start + win]
            if not chunk:
                break
            frame_rms.append(math.sqrt(sum(v * v for v in chunk) / len(chunk)))
        if not frame_rms:
            self._segments_cache[key] = []
            return []
        peak_rms = max(frame_rms)
        threshold = max(10.0 ** (threshold_db / 20.0), peak_rms * relative)
        active = [rms > threshold for rms in frame_rms]
        runs: List[List[int]] = []
        index = 0
        while index < len(active):
            if not active[index]:
                index += 1
                continue
            start = index
            while index < len(active) and active[index]:
                index += 1
            end = index
            if runs and (start - runs[-1][1]) * 0.01 <= merge_gap_s:
                runs[-1][1] = end
            else:
                runs.append([start, end])
        segments: List[Dict[str, float]] = []
        total_s = len(samples) / float(rate)
        for start_frame, end_frame in runs:
            start_s = max(0.0, start_frame * 0.01 - pre_s)
            end_s = min(total_s, end_frame * 0.01 + post_s)
            duration = end_s - start_s
            if duration < min_s or duration > max_s:
                continue
            lo = int(start_s * rate)
            hi = int(end_s * rate)
            chunk = samples[lo:hi]
            if not chunk:
                continue
            peak = max(abs(v) for v in chunk)
            rms = math.sqrt(sum(v * v for v in chunk) / len(chunk))
            segments.append(
                {
                    "start_s": round(start_s, 4),
                    "end_s": round(end_s, 4),
                    "duration_s": round(duration, 4),
                    "peak": round(peak, 5),
                    "rms": round(rms, 5),
                }
            )
        self._segments_cache[key] = segments
        return segments

    # -- one-shot extraction -------------------------------------------
    def _extract_slice(
        self,
        source_id: str,
        start_s: float,
        end_s: float,
        trim_silence: Optional[float],
    ) -> Tuple[Path, str]:
        path = self.decode(source_id, 1)
        rate, _, ints = self._read_wave(path)
        lo = max(0, int(round(start_s * rate)))
        hi = min(len(ints), int(round(end_s * rate)))
        chunk = [v / 32768.0 for v in ints[lo:hi]]
        if not chunk:
            raise ValueError(f"empty extraction for {source_id} {start_s}-{end_s}")
        if trim_silence is not None:
            threshold = 10.0 ** (trim_silence / 20.0)
            first = next((i for i, v in enumerate(chunk) if abs(v) > threshold), None)
            last = next((i for i in range(len(chunk) - 1, -1, -1) if abs(chunk[i]) > threshold), None)
            if first is not None and last is not None:
                head = max(0, first - int(0.004 * rate))
                tail = min(len(chunk), last + int(0.03 * rate))
                chunk = chunk[head:tail]
        self._counter += 1
        out = self.extract_dir / f"extract_{source_id}_{self._counter:05d}.wav"
        self._write_mono(out, rate, chunk)
        return out, f"slice {start_s:.3f}-{end_s:.3f}s"

    def extract_variant(
        self, variant: Dict[str, Any]
    ) -> Tuple[Path, str, str]:
        source_id = variant["source"]
        extract = variant.get("extract", {"mode": "full"})
        mode = extract.get("mode", "full")
        if mode == "full":
            path = self.decode(source_id, 1)
            rate, _, ints = self._read_wave(path)
            duration = len(ints) / float(rate)
            return self._extract_slice(
                source_id, 0.0, duration, extract.get("trim_silence_db")
            )
        if mode == "window":
            end = extract.get("end")
            if end is None:
                path = self.decode(source_id, 1)
                rate, _, ints = self._read_wave(path)
                end = len(ints) / float(rate)
            start = float(extract.get("start", 0.0))
            return self._extract_slice(
                source_id,
                start,
                float(end),
                extract.get("trim_silence_db"),
            )
        if mode == "segments":
            params = extract.get("params", {})
            segments = self.detect_segments(source_id, **params)
            select = extract.get("select", "time")
            if select == "top":
                ordered = sorted(
                    segments, key=lambda item: item["peak"], reverse=True
                )
            else:
                ordered = segments
            index = int(extract.get("index", 0))
            if index >= len(ordered):
                raise IndexError(
                    f"{source_id}: requested segment {index} of {len(ordered)} "
                    f"(params={params})"
                )
            chosen = ordered[index]
            return self._extract_slice(
                source_id,
                chosen["start_s"],
                chosen["end_s"],
                extract.get("trim_silence_db"),
            )
        raise ValueError(f"unknown extract mode {mode}")

    # -- loudness measurement / render ---------------------------------
    def measure(self, path: Path) -> Dict[str, float]:
        result = self.run(
            [
                self.ffmpeg,
                "-hide_banner",
                "-nostats",
                "-i",
                str(path),
                "-af",
                "apad=pad_dur=0.5,ebur128=peak=true:framelog=quiet",
                "-f",
                "null",
                "-",
            ]
        )
        text = result.stderr
        summary_index = text.rfind("Summary:")
        chunk = text[summary_index:] if summary_index >= 0 else text
        integrated = None
        peak = None
        for line in chunk.splitlines():
            stripped = line.strip()
            if stripped.startswith("I:"):
                integrated = float(stripped.split()[1])
            elif stripped.startswith("Peak:"):
                peak = float(stripped.split()[1])
        if integrated is None or peak is None:
            raise FfmpegError(f"could not parse ebur128 output for {path}")
        return {"integrated_lufs": integrated, "true_peak_dbtp": peak}

    def ffprobe_duration(self, path: Path) -> float:
        result = self.run(
            [
                self.ffprobe,
                "-v",
                "error",
                "-show_entries",
                "format=duration",
                "-of",
                "default=nw=1:nk=1",
                str(path),
            ]
        )
        return float(result.stdout.strip().splitlines()[0])

    def _render_normalized(
        self,
        input_wav: Path,
        output_wav: Path,
        filters: List[str],
        target: Dict[str, float],
        channels: int,
        fade_in_s: float = 0.003,
        fade_out_s: float = 0.018,
    ) -> Tuple[Dict[str, float], List[str]]:
        duration = self._duration_wav(input_wav)
        chain = [item for item in filters if item]
        if fade_in_s > 0:
            chain.append(f"afade=t=in:st=0:d={fade_in_s:.4f}")
        if fade_out_s > 0:
            out_start = max(0.0, duration - fade_out_s)
            chain.append(f"afade=t=out:st={out_start:.4f}:d={fade_out_s:.4f}")
        pre_filters = ",".join(chain) if chain else "anull"
        pre_measure = self.measure_with_filters(input_wav, pre_filters)
        target_lufs = float(target["target_lufs"])
        max_tp = float(target["max_true_peak_dbtp"])
        notes: List[str] = []
        gain_db = target_lufs - pre_measure["integrated_lufs"]
        limiter_margin = 0.35
        force_limiter = (pre_measure["true_peak_dbtp"] + gain_db) > (max_tp - 0.05)
        final_measure: Optional[Dict[str, float]] = None
        used_limiter = False
        for attempt in range(7):
            chain_run = list(chain)
            chain_run.append(f"volume={gain_db:.3f}dB")
            need_limit = force_limiter or ((pre_measure["true_peak_dbtp"] + gain_db) > (max_tp - 0.05))
            if need_limit:
                used_limiter = True
                ceiling = 10.0 ** ((max_tp - limiter_margin) / 20.0)
                chain_run.append(
                    f"alimiter=limit={ceiling:.6f}:attack=1:release=10:asc=1:level=0:latency=1"
                )
            filter_expr = ",".join(chain_run)
            self.run(
                [
                    self.ffmpeg,
                    "-hide_banner",
                    "-y",
                    "-i",
                    str(input_wav),
                    "-af",
                    filter_expr,
                    "-ar",
                    str(spec.SAMPLE_RATE_HZ),
                    "-ac",
                    str(channels),
                    "-c:a",
                    "pcm_s16le",
                    str(output_wav),
                ]
            )
            final_measure = self.measure(output_wav)
            lufs = final_measure["integrated_lufs"]
            peak = final_measure["true_peak_dbtp"]
            peak_ok = peak <= max_tp + 0.02
            loud_ok = target["min_lufs"] <= lufs <= target["max_lufs"]
            if peak_ok and loud_ok:
                break
            if not peak_ok:
                force_limiter = True
                if need_limit:
                    limiter_margin += max(0.25, peak - max_tp + 0.15)
                else:
                    gain_db -= peak - max_tp + 0.1
            elif lufs < target["min_lufs"]:
                force_limiter = True
                gain_db += target_lufs - lufs
            else:
                gain_db -= lufs - target_lufs
        assert final_measure is not None
        notes.append(
            f"normalize: ebur128 input {pre_measure['integrated_lufs']:.2f} LUFS / "
            f"{pre_measure['true_peak_dbtp']:.2f} dBTP -> gain {gain_db:+.2f} dB"
            + (
                f" + alimiter margin {limiter_margin:.2f} dB below {max_tp} dBTP ceiling"
                if used_limiter
                else ""
            )
            + f" -> {final_measure['integrated_lufs']:.2f} LUFS / "
            f"{final_measure['true_peak_dbtp']:.2f} dBTP"
        )
        if final_measure["true_peak_dbtp"] > max_tp + 0.05:
            raise FfmpegError(
                f"{output_wav.name}: true peak {final_measure['true_peak_dbtp']:.2f} "
                f"exceeds {max_tp}"
            )
        if not (target["min_lufs"] - 0.05 <= final_measure["integrated_lufs"] <= target["max_lufs"] + 0.05):
            raise FfmpegError(
                f"{output_wav.name}: integrated {final_measure['integrated_lufs']:.2f} "
                f"outside {target['min_lufs']}..{target['max_lufs']} (pre {pre_measure}, gain {gain_db})"
            )
        return final_measure, notes

    def measure_with_filters(self, path: Path, filter_expr: str) -> Dict[str, float]:
        result = self.run(
            [
                self.ffmpeg,
                "-hide_banner",
                "-nostats",
                "-i",
                str(path),
                "-af",
                f"{filter_expr},apad=pad_dur=0.5,ebur128=peak=true:framelog=quiet",
                "-f",
                "null",
                "-",
            ]
        )
        text = result.stderr
        summary_index = text.rfind("Summary:")
        chunk = text[summary_index:] if summary_index >= 0 else text
        integrated = None
        peak = None
        for line in chunk.splitlines():
            stripped = line.strip()
            if stripped.startswith("I:"):
                integrated = float(stripped.split()[1])
            elif stripped.startswith("Peak:"):
                peak = float(stripped.split()[1])
        if integrated is None or peak is None:
            raise FfmpegError(f"could not parse ebur128 filters for {path}")
        return {"integrated_lufs": integrated, "true_peak_dbtp": peak}

    @staticmethod
    def _duration_wav(path: Path) -> float:
        with wave.open(str(path), "rb") as reader:
            return reader.getnframes() / float(reader.getframerate())

    # -- provenance -----------------------------------------------------
    def _provenance(
        self,
        source_ids: Sequence[str],
        edit_chain: List[str],
        origin: str,
    ) -> List[Dict[str, Any]]:
        entries: List[Dict[str, Any]] = []
        seen = set()
        for source_id in source_ids:
            if source_id in seen:
                continue
            seen.add(source_id)
            source = self.sources[source_id]
            entries.append(
                {
                    "source_id": source_id,
                    "freesound_id": source["freesound_id"],
                    "title": source["title"],
                    "source_url": source["page_url"],
                    "author": source["uploader"],
                    "license": source["license"],
                    "license_url": source["license_url"],
                    "license_cc0_verified": bool(source.get("license_cc0_verified", True)),
                    "license_verified_utc": source["page_verified_utc"],
                    "original_sha256": source["original_sha256"],
                    "original_filename": source["cache_filename"],
                    "original_preview_url": source["preview_url"],
                    "original_preview_format": source["preview_format"],
                    "origin": origin,
                    "edit_chain": edit_chain,
                }
            )
        return entries

    # -- events ---------------------------------------------------------
    def add_one_shot_event(
        self,
        event_id: str,
        category: str,
        class_name: str,
        bus: str,
        layer: str,
        variants: List[Dict[str, Any]],
        lufs_target: Optional[float] = None,
        priority: str = "P0",
        status: str = "sourced",
        bus_volume_db: float = 0.0,
        priority_score: float = 50.0,
        max_distance_m: float = 0.0,
        unit_size_m: float = 0.0,
        occlusion_policy: str = "none",
        concurrency_cap: int = 4,
        random_pitch_pct: float = 1.5,
        random_volume_db: float = 1.0,
        notes: str = "",
        layer_role: str = "processed-recorded",
    ) -> None:
        if self.only_prefix and not event_id.startswith(self.only_prefix):
            return
        target = dict(spec.CLASS_TARGETS[class_name])
        if lufs_target is None:
            lufs_target = target["target_lufs"]
        target["target_lufs"] = float(lufs_target)
        asset_paths: List[str] = []
        for variant in variants:
            rel_out = variant["out"].lstrip("/")
            asset_rel = f"{spec.ASSET_PREFIX}{rel_out}"
            out_path = ASSET_ROOT / rel_out
            out_path.parent.mkdir(parents=True, exist_ok=True)
            extract_path, slice_note = self.extract_variant(variant)
            filters = list(variant.get("filters", []))
            measure, notes = self._render_normalized(
                extract_path,
                out_path,
                filters,
                target,
                channels=spec.ONE_SHOT_CHANNELS,
            )
            duration = self._duration_wav(out_path)
            size = out_path.stat().st_size
            sha = hashlib.sha256(out_path.read_bytes()).hexdigest()
            edit_chain = [f"source preview {self.sources[variant['source']]['preview_format']} -> 48k mono decode", slice_note]
            if filters:
                edit_chain.append("ffmpeg filters: " + "; ".join(filters))
            edit_chain.append("fades: 3ms in / 18ms out")
            edit_chain.extend(notes)
            edit_chain.append("encode: 48 kHz 16-bit PCM mono WAV")
            self.assets[asset_rel] = {
                "path": asset_rel,
                "event_id": event_id,
                "class": class_name,
                "kind": "one_shot",
                "duration_s": round(duration, 4),
                "bytes": size,
                "sha256": sha,
                "sample_rate_hz": spec.SAMPLE_RATE_HZ,
                "channels": spec.ONE_SHOT_CHANNELS,
                "bit_depth": spec.BIT_DEPTH,
                "integrated_lufs": round(measure["integrated_lufs"], 2),
                "true_peak_dbtp": round(measure["true_peak_dbtp"], 2),
                "loudness_target_lufs": round(float(lufs_target), 2),
                "loudness_tolerance_lu": round(
                    float(lufs_target) - float(target["min_lufs"]), 2
                ),
                "layer_role": variant.get("layer_role", layer_role),
                "qa_status": "pending-listening",
                "provenance": self._provenance(
                    [variant["source"]],
                    edit_chain,
                    "freesound-cc0-preview-mp3",
                ),
            }
            asset_paths.append(asset_rel)
        self.events.append(
            spec.soft_mix_event(
                {
                    "event_id": event_id,
                    "category": category,
                    "priority": priority,
                    "status": status,
                    "bus": bus,
                    "layer": layer,
                    "kind": "one_shot",
                    "variants": asset_paths,
                    "bus_volume_db": bus_volume_db,
                    "lufs_target": round(float(lufs_target), 2),
                    "priority_score": priority_score,
                    "max_distance_m": max_distance_m,
                    "unit_size_m": unit_size_m,
                    "occlusion_policy": occlusion_policy,
                    "concurrency_cap": concurrency_cap,
                    "random_pitch_pct": random_pitch_pct,
                    "random_volume_db": random_volume_db,
                    "loop": False,
                    "notes": notes,
                }
            )
        )

    def _build_loop_wav(
        self,
        source_id: str,
        start_s: float,
        length_s: float,
        crossfade_s: float,
    ) -> Path:
        path = self.decode(source_id, 2)
        rate, channels, ints = self._read_wave(path)
        if channels != 2:
            raise ValueError("bed source must decode to stereo")
        total_frames = len(ints) // 2
        start_frame = int(round(start_s * rate))
        length_frames = int(round(length_s * rate))
        xfade_frames = int(round(crossfade_s * rate))
        if start_frame + length_frames + xfade_frames > total_frames:
            available = (total_frames - start_frame) / float(rate)
            raise ValueError(
                f"{source_id}: not enough audio for loop start={start_s} "
                f"length={length_s}+xfade={crossfade_s} (available {available:.2f}s)"
            )
        base = start_frame
        loud = [v / 32768.0 for v in ints]

        def frame(index: int) -> Tuple[float, float]:
            left = loud[(base + index) * 2]
            right = loud[(base + index) * 2 + 1]
            return left, right

        main_frames = length_frames - xfade_frames
        out: List[float] = []
        for i in range(main_frames):
            left, right = frame(xfade_frames + i)
            out.extend((left, right))
        for i in range(xfade_frames):
            t = i / float(max(1, xfade_frames - 1))
            fade_in = 0.5 - 0.5 * math.cos(math.pi * t)
            fade_out = 1.0 - fade_in
            tail_left, tail_right = frame(length_frames + i)
            head_left, head_right = frame(i)
            out.extend(
                (
                    tail_left * fade_out + head_left * fade_in,
                    tail_right * fade_out + head_right * fade_in,
                )
            )
        loop_path = self.extract_dir / f"loop_{source_id}_{int(start_s)}_{int(length_s)}.wav"
        self._write_stereo(loop_path, rate, out)
        return loop_path

    def add_bed_event(
        self,
        event_id: str,
        category: str,
        bus: str,
        layer: str,
        out_rel: str,
        source_ids: Sequence[str],
        bed: Dict[str, Any],
        filters: List[str],
        priority: str = "P0",
        status: str = "sourced",
        bus_volume_db: float = 0.0,
        priority_score: float = 20.0,
        notes: str = "",
    ) -> None:
        if self.only_prefix and not event_id.startswith(self.only_prefix):
            return
        class_name = "ambience_bed"
        target = dict(spec.CLASS_TARGETS[class_name])
        asset_rel = f"{spec.ASSET_PREFIX}{out_rel.lstrip('/')}"
        out_path = ASSET_ROOT / out_rel.lstrip("/")
        out_path.parent.mkdir(parents=True, exist_ok=True)
        loop_path = self._build_loop_wav(
            bed["source"], float(bed["start_s"]), float(bed["length_s"]), float(bed["crossfade_s"])
        )
        temp_wav = self.render_dir / f"{out_path.stem}_norm.wav"
        measure, loud_notes = self._render_normalized(
            loop_path,
            temp_wav,
            filters,
            target,
            channels=spec.BED_CHANNELS,
            fade_in_s=0.0,
            fade_out_s=0.0,
        )
        ogg_target = out_path
        encode_attempt = 0
        while True:
            self.run(
                [
                    self.ffmpeg,
                    "-hide_banner",
                    "-y",
                    "-i",
                    str(temp_wav),
                    "-ar",
                    str(spec.SAMPLE_RATE_HZ),
                    "-ac",
                    str(spec.BED_CHANNELS),
                    "-c:a",
                    "libvorbis",
                    "-q:a",
                    "5",
                    str(ogg_target),
                ]
            )
            ogg_measure = self.measure(ogg_target)
            peak_ok = ogg_measure["true_peak_dbtp"] <= target["max_true_peak_dbtp"] + 0.02
            loud_ok = target["min_lufs"] <= ogg_measure["integrated_lufs"] <= target["max_lufs"]
            if (peak_ok and loud_ok) or encode_attempt >= 2:
                break
            delta = 0.0
            if not peak_ok:
                delta -= ogg_measure["true_peak_dbtp"] - target["max_true_peak_dbtp"] + 0.15
            if not loud_ok:
                delta -= ogg_measure["integrated_lufs"] - target["target_lufs"]
            self.run(
                [
                    self.ffmpeg,
                    "-hide_banner",
                    "-y",
                    "-i",
                    str(temp_wav),
                    "-af",
                    f"volume={delta:.3f}dB",
                    "-ar",
                    str(spec.SAMPLE_RATE_HZ),
                    "-ac",
                    str(spec.BED_CHANNELS),
                    "-c:a",
                    "pcm_s16le",
                    str(temp_wav) + ".adj.wav",
                ]
            )
            shutil.move(str(temp_wav) + ".adj.wav", str(temp_wav))
            encode_attempt += 1
        if not (ogg_measure["true_peak_dbtp"] <= target["max_true_peak_dbtp"] + 0.05):
            raise FfmpegError(
                f"{out_path.name}: OGG true peak {ogg_measure['true_peak_dbtp']:.2f} exceeds class max"
            )
        if not (target["min_lufs"] - 0.05 <= ogg_measure["integrated_lufs"] <= target["max_lufs"] + 0.05):
            raise FfmpegError(
                f"{out_path.name}: OGG integrated {ogg_measure['integrated_lufs']:.2f} outside class window"
            )
        duration = self.ffprobe_duration(out_path)
        size = out_path.stat().st_size
        sha = hashlib.sha256(out_path.read_bytes()).hexdigest()
        edit_chain = [
            f"loop build: start {bed['start_s']}s length {bed['length_s']}s crossfade {bed['crossfade_s']}s (seam-matched)",
            "stereo decode 48 kHz",
        ]
        if filters:
            edit_chain.append("ffmpeg filters: " + "; ".join(filters))
        edit_chain.extend(loud_notes)
        edit_chain.append("encode: 48 kHz stereo OGG Vorbis q5")
        self.assets[asset_rel] = {
            "path": asset_rel,
            "event_id": event_id,
            "class": class_name,
            "kind": "bed",
            "duration_s": round(duration, 3),
            "bytes": size,
            "sha256": sha,
            "sample_rate_hz": spec.SAMPLE_RATE_HZ,
            "channels": spec.BED_CHANNELS,
            "bit_depth": spec.BIT_DEPTH,
            "integrated_lufs": round(ogg_measure["integrated_lufs"], 2),
            "true_peak_dbtp": round(ogg_measure["true_peak_dbtp"], 2),
            "loudness_target_lufs": round(float(target["target_lufs"]), 2),
            "loudness_tolerance_lu": round(
                float(target["target_lufs"]) - float(target["min_lufs"]), 2
            ),
            "layer_role": "processed-recorded",
            "qa_status": "pending-listening",
            "provenance": self._provenance(
                source_ids,
                edit_chain,
                "freesound-cc0-preview-mp3",
            ),
        }
        self.events.append(
            spec.soft_mix_event(
                {
                    "event_id": event_id,
                    "category": category,
                    "priority": priority,
                    "status": status,
                    "bus": bus,
                    "layer": layer,
                    "kind": "bed",
                    "variants": [asset_rel],
                    "bus_volume_db": bus_volume_db,
                    "lufs_target": round(float(target["target_lufs"]), 2),
                    "priority_score": priority_score,
                    "max_distance_m": 0,
                    "unit_size_m": 0,
                    "occlusion_policy": "none",
                    "concurrency_cap": 1,
                    "random_pitch_pct": 0.0,
                    "random_volume_db": 0.0,
                    "loop": True,
                    "notes": notes,
                }
            )
        )

    def write_manifest(self, manifest_path: Path) -> None:
        manifest = {
            "schema": spec.SCHEMA,
            "era": spec.ERA,
            "generated_utc": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
            "tooling": {
                "build_script": "tools/ww1_audio/build_audio.py",
                "sourcing_script": "tools/ww1_audio/source_freesound.py",
                "validator": "tools/ww1_audio/validate_audio_manifest.py",
                "ffmpeg": self.ffmpeg_version(),
                "source_format_note": (
                    "Sources are Freesound CC0 pages downloaded as public HQ preview MP3s "
                    "(lossy transcode of the CC0 recording); raw MP3s are cached outside the repo."
                ),
            },
            "format": {
                "sample_rate_hz": spec.SAMPLE_RATE_HZ,
                "bit_depth": spec.BIT_DEPTH,
                "one_shot_channels": spec.ONE_SHOT_CHANNELS,
                "one_shot_codec": "pcm_s16le-wav",
                "bed_channels": spec.BED_CHANNELS,
                "bed_codec": "ogg-vorbis",
                "bed_quality": 5,
                "bed_duration_s": [spec.BED_MIN_DURATION_S, spec.BED_MAX_DURATION_S],
            },
            "budgets": {
                "storage_budget_mb": spec.STORAGE_BUDGET_MB,
                "p0_storage_mb": list(spec.P0_STORAGE_TARGET_MB),
                "master_true_peak_dbtp_max": spec.MASTER_TRUE_PEAK_MAX_DBTP,
                "voices_2d_max": spec.VOICES_2D_MAX,
                "voices_3d_max": spec.VOICES_3D_MAX,
                "beds_active_max": spec.BEDS_ACTIVE_MAX,
                "detail_emitters_active_max": spec.DETAIL_EMITTERS_MAX,
                "concurrent_streams_max": spec.CONCURRENT_STREAMS_MAX,
                "occlusion_raycasts_per_second_max": spec.OCCLUSION_RAYCASTS_PER_SECOND_MAX,
                "synthetic_sine_tones_allowed": False,
                "distant_tiers_m": spec.DISTANCE_TIERS_M,
            },
            "buses": buses.BUS_LAYOUT,
            "zones": buses.ZONE_REVERB,
            "class_targets": {
                name: {
                    "target_lufs": values["target_lufs"],
                    "min_lufs": values["min_lufs"],
                    "max_lufs": values["max_lufs"],
                    "max_true_peak_dbtp": values["max_true_peak_dbtp"],
                }
                for name, values in spec.CLASS_TARGETS.items()
            },
            "events": self.events,
            "assets": self.assets,
        }
        manifest_path.parent.mkdir(parents=True, exist_ok=True)
        manifest_path.write_text(
            json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8"
        )


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--ffmpeg", type=Path, required=True)
    parser.add_argument("--ffprobe", type=Path, required=True)
    parser.add_argument("--cache-dir", type=Path, required=True)
    parser.add_argument("--work-dir", type=Path, required=True)
    parser.add_argument("--only-prefix", default=None)
    parser.add_argument("--clean-assets", action="store_true")
    parser.add_argument("--manifest", type=Path, default=MANIFEST_PATH)
    parser.add_argument("--sources", type=Path, default=SOURCES_PATH)
    args = parser.parse_args()
    if args.clean_assets and ASSET_ROOT.exists():
        shutil.rmtree(ASSET_ROOT)
    builder = Builder(
        args.ffmpeg,
        args.ffprobe,
        args.cache_dir,
        args.work_dir,
        only_prefix=args.only_prefix,
        sources_path=args.sources,
    )
    recipe_ww1_p0.build_catalog(builder)
    builder.write_manifest(args.manifest)
    total_bytes = sum(asset["bytes"] for asset in builder.assets.values())
    print(
        f"Built {len(builder.events)} events / {len(builder.assets)} assets, "
        f"{total_bytes / (1024.0 * 1024.0):.2f} MB -> {args.manifest}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
