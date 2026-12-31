"""Generate the Janus deterministic diagnostic audio set (mono 16-bit WAV).

All sounds are synthesized locally from deterministic pseudo-random noise,
oscillators and envelopes using only the Python standard library. No recorded,
network or third-party assets are involved. Output files are compact mono
22050 Hz PCM WAV files so they import cleanly in Godot and stay inside the
repository asset budget.

Usage:
    python tools/build_audio_assets.py --list
    python tools/build_audio_assets.py --out game/assets/audio
    python tools/build_audio_assets.py --check
"""

from __future__ import annotations

import argparse
import functools
import io
import math
import random
import struct
import wave
from collections import OrderedDict
from pathlib import Path
from typing import Callable, Dict, List, Sequence, Tuple

REPO_ROOT = Path(__file__).resolve().parents[1]
DEFAULT_OUT = REPO_ROOT / "game" / "assets" / "audio"
SAMPLE_RATE = 22050
CHANNELS = 1
SAMPLE_WIDTH = 2
BUDGET_BYTES = 15 * 1024 * 1024


def _clamp(value: float, lo: float, hi: float) -> float:
    return lo if value < lo else (hi if value > hi else value)


def _db_to_linear(db: float) -> float:
    return 10.0 ** (db / 20.0)


def _noise(n: int, seed: int) -> List[float]:
    rng = random.Random(seed)
    return [rng.uniform(-1.0, 1.0) for _ in range(n)]


def _lowpass(samples: Sequence[float], cutoff_hz: float, sr: int = SAMPLE_RATE) -> List[float]:
    alpha = 1.0 - math.exp(-2.0 * math.pi * max(1.0, cutoff_hz) / sr)
    out: List[float] = []
    state = 0.0
    for value in samples:
        state += alpha * (value - state)
        out.append(state)
    return out


def _highpass(samples: Sequence[float], cutoff_hz: float, sr: int = SAMPLE_RATE) -> List[float]:
    low = _lowpass(samples, cutoff_hz, sr)
    return [value - low_value for value, low_value in zip(samples, low)]


def _bandpass(samples: Sequence[float], low_hz: float, high_hz: float, sr: int = SAMPLE_RATE) -> List[float]:
    return _highpass(_lowpass(samples, high_hz, sr), low_hz, sr)


def _biquad(samples: Sequence[float], b0: float, b1: float, b2: float, a1: float, a2: float) -> List[float]:
    """Direct-form-II second-order filter (transposed) over a whole buffer."""
    out: List[float] = []
    x1 = 0.0
    x2 = 0.0
    y1 = 0.0
    y2 = 0.0
    for x in samples:
        y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        out.append(y)
        x2 = x1
        x1 = x
        y2 = y1
        y1 = y
    return out


def _biquad_lowpass(samples: Sequence[float], freq: float, q: float = 0.707, sr: int = SAMPLE_RATE) -> List[float]:
    w0 = math.tau * max(1.0, freq) / sr
    cosw = math.cos(w0)
    alpha = math.sin(w0) / (2.0 * q)
    a0 = 1.0 + alpha
    b0 = ((1.0 - cosw) / 2.0) / a0
    b1 = (1.0 - cosw) / a0
    b2 = ((1.0 - cosw) / 2.0) / a0
    a1 = (-2.0 * cosw) / a0
    a2 = (1.0 - alpha) / a0
    return _biquad(samples, b0, b1, b2, a1, a2)


def _biquad_highpass(samples: Sequence[float], freq: float, q: float = 0.707, sr: int = SAMPLE_RATE) -> List[float]:
    w0 = math.tau * max(1.0, freq) / sr
    cosw = math.cos(w0)
    alpha = math.sin(w0) / (2.0 * q)
    a0 = 1.0 + alpha
    b0 = ((1.0 + cosw) / 2.0) / a0
    b1 = (-(1.0 + cosw)) / a0
    b2 = ((1.0 + cosw) / 2.0) / a0
    a1 = (-2.0 * cosw) / a0
    a2 = (1.0 - alpha) / a0
    return _biquad(samples, b0, b1, b2, a1, a2)


def _biquad_bandpass(samples: Sequence[float], freq: float, q: float = 1.0, sr: int = SAMPLE_RATE) -> List[float]:
    w0 = math.tau * max(1.0, freq) / sr
    cosw = math.cos(w0)
    alpha = math.sin(w0) / (2.0 * q)
    a0 = 1.0 + alpha
    b0 = alpha / a0
    b1 = 0.0
    b2 = (-alpha) / a0
    a1 = (-2.0 * cosw) / a0
    a2 = (1.0 - alpha) / a0
    return _biquad(samples, b0, b1, b2, a1, a2)


def _mix_into(dest: List[float], src: Sequence[float], offset: int = 0, gain: float = 1.0) -> None:
    start = max(0, offset)
    end = min(len(dest), start + len(src))
    for i in range(start, end):
        dest[i] += src[i - start] * gain


def _fade_edges(samples: List[float], fade_in_s: float = 0.002, fade_out_s: float = 0.006) -> List[float]:
    n = len(samples)
    if n == 0:
        return samples
    fade_in = min(n, max(1, int(fade_in_s * SAMPLE_RATE)))
    fade_out = min(n, max(1, int(fade_out_s * SAMPLE_RATE)))
    for i in range(fade_in):
        samples[i] *= i / fade_in
    for i in range(fade_out):
        samples[n - 1 - i] *= i / fade_out
    return samples


def _normalize(samples: Sequence[float], peak: float = 0.9) -> List[float]:
    highest = 0.0
    for value in samples:
        magnitude = abs(value)
        if magnitude > highest:
            highest = magnitude
    if highest <= 1.0e-9:
        return [0.0 for _ in samples]
    scale = peak / highest
    return [value * scale for value in samples]


def _soft_clip(samples: Sequence[float], drive: float = 1.4) -> List[float]:
    norm = math.tanh(drive)
    return [math.tanh(value * drive) / norm for value in samples]


def _tone(n: int, freq: float, sr: int = SAMPLE_RATE, phase: float = 0.0) -> List[float]:
    step = math.tau * freq / sr
    return [math.sin(phase + step * i) for i in range(n)]


def _saw(n: int, freq: float, sr: int = SAMPLE_RATE, phase: float = 0.0) -> List[float]:
    out: List[float] = []
    cycles = freq / sr
    for i in range(n):
        x = (phase / math.tau + cycles * i) % 1.0
        out.append(2.0 * x - 1.0)
    return out


def _pitch_env_tone(
    n: int,
    f_start: float,
    f_end: float,
    decay: float,
    sr: int = SAMPLE_RATE,
    curve: float = 4.0,
) -> List[float]:
    out: List[float] = []
    phase = 0.0
    for i in range(n):
        t = i / sr
        k = _clamp(t / max(1.0e-6, n / sr), 0.0, 1.0)
        freq = f_start + (f_end - f_start) * (k ** curve)
        phase += math.tau * freq / sr
        out.append(math.sin(phase) * math.exp(-decay * t))
    return out


def _exp_env(n: int, decay: float, attack_s: float = 0.001, sr: int = SAMPLE_RATE) -> List[float]:
    env: List[float] = []
    attack = max(1, int(attack_s * sr))
    for i in range(n):
        t = i / sr
        a = 1.0 if i >= attack else i / attack
        env.append(a * math.exp(-decay * t))
    return env


def _loop_crossfade(samples: Sequence[float], loop_len: int, fade_len: int) -> List[float]:
    """Fold a sequence of loop_len + fade_len samples into a seamless loop.

    Uses an equal-power (sine/cosine) crossfade instead of a linear gain ramp so
    the summed power stays roughly constant through the fold and the seam does
    not sag below the surrounding bed level.
    """
    if loop_len <= 0:
        return []
    fade = max(1, min(fade_len, loop_len))
    out: List[float] = []
    for i in range(loop_len):
        if i < fade:
            theta = (i / fade) * (math.pi / 2.0)
            gain_head = math.sin(theta)
            gain_tail = math.cos(theta)
            out.append(samples[i] * gain_head + samples[i + loop_len] * gain_tail)
        else:
            out.append(samples[i] if i < len(samples) else 0.0)
    return out


def _click(seed: int, freq: float = 1400.0, dur: float = 0.045, gain: float = 1.0) -> List[float]:
    n = max(8, int(dur * SAMPLE_RATE))
    noise = _bandpass(_noise(n, seed), freq * 0.6, freq * 2.6)
    ping = _tone(n, freq)
    env = _exp_env(n, 38.0)
    return [(noise[i] * 0.55 + ping[i] * 0.65) * env[i] * gain for i in range(n)]


def _clack(seed: int, freq: float = 520.0, dur: float = 0.09, gain: float = 1.0) -> List[float]:
    n = max(8, int(dur * SAMPLE_RATE))
    noise = _bandpass(_noise(n, seed), freq * 0.35, freq * 1.7)
    body = _pitch_env_tone(n, freq * 1.1, freq * 0.55, 24.0)
    env = _exp_env(n, 30.0)
    return [(noise[i] * 0.7 + body[i] * 0.6) * env[i] * gain for i in range(n)]


def _scrape(seed: int, dur: float, low_hz: float, high_hz: float, gain: float = 1.0) -> List[float]:
    n = max(8, int(dur * SAMPLE_RATE))
    noise = _bandpass(_noise(n, seed), low_hz, high_hz)
    env: List[float] = []
    for i in range(n):
        k = i / max(1, n - 1)
        env.append(math.sin(k * math.pi) ** 0.7)
    return [noise[i] * env[i] * gain for i in range(n)]


def _gunshot(
    seed: int,
    duration: float,
    crack: float,
    boom_freq: float,
    boom_gain: float,
    tail_decay: float,
    bright_hz: float,
    body: float = 0.4,
) -> List[float]:
    """Layered gunshot: sharp broadband crack -> resonant mid "chest" body ->
    low sub-thump -> slow room/tail rolloff.

    All layers are noise/resonance based (no swept tonal "boom") so the result
    reads as a broadband pressure transient rather than a pitch-swept tone. The
    crack uses a fast (sub-ms attack, ~15 ms) envelope and a biquad high-pass
    for a crisp top end; the body and thump use resonant biquad bandpasses
    centred on the weapon's spectral identity; the tail is a low-passed noise
    bed with the slowest decay.
    """
    n = int(duration * SAMPLE_RATE)
    out = [0.0] * n

    # 1) Crack: bright broadband transient, hard onset, very fast decay.
    crack_band = _biquad_highpass(_noise(n, seed), max(500.0, bright_hz * 0.8))
    crack_env = _exp_env(n, 120.0, 0.0002)
    for i in range(n):
        out[i] += crack_band[i] * crack_env[i] * crack * 1.5

    # 2) Body: resonant mid-band chest weight (weapon identity band).
    body_band = _biquad_bandpass(_noise(n, seed + 17), boom_freq, 1.4)
    body_env = _exp_env(n, tail_decay * 2.4, 0.0015)
    for i in range(n):
        out[i] += body_band[i] * body_env[i] * boom_gain * body

    # 3) Thump: low resonant pressure peak (noise + a whisper of damped sine).
    thump_freq = _clamp(boom_freq * 0.55, 42.0, 160.0)
    thump_noise = _biquad_bandpass(_noise(n, seed + 5), thump_freq, 1.1)
    thump_tone = _tone(n, thump_freq, phase=0.3)
    thump_env = _exp_env(n, tail_decay * 1.5, 0.0025)
    for i in range(n):
        out[i] += (thump_noise[i] * 0.8 + thump_tone[i] * 0.35) * thump_env[i] * 0.6

    # 4) Tail: low-mud rumble and rolling reflections (slowest decay).
    tail_band = _biquad_lowpass(_noise(n, seed + 31), 420.0)
    tail_env = _exp_env(n, tail_decay * 0.6, 0.008)
    for i in range(n):
        out[i] += tail_band[i] * tail_env[i] * body * 0.9

    return _fade_edges(_normalize(_soft_clip(out, 1.6), 0.94), 0.0005, 0.012)


def _build_weapon_rifle_m24() -> List[float]:
    return _gunshot(101, 0.42, 1.0, 118.0, 0.95, 9.0, 1900.0)


def _build_weapon_rifle_30cal() -> List[float]:
    return _gunshot(102, 0.4, 0.92, 102.0, 1.0, 8.0, 1500.0, body=0.45)


def _build_weapon_shotgun_12ga() -> List[float]:
    return _gunshot(103, 0.62, 0.82, 74.0, 1.2, 6.2, 900.0, body=0.6)


def _build_weapon_pistol_1911() -> List[float]:
    return _gunshot(104, 0.26, 0.72, 178.0, 0.62, 17.0, 2300.0, body=0.3)


def _build_weapon_mg_browning() -> List[float]:
    return _gunshot(105, 0.2, 0.86, 132.0, 0.7, 19.0, 1700.0, body=0.32)


def _build_enemy_rifle_shot() -> List[float]:
    return _gunshot(106, 0.4, 0.8, 108.0, 0.85, 9.5, 1300.0, body=0.42)


def _build_enemy_mg_shot() -> List[float]:
    return _gunshot(107, 0.2, 0.74, 146.0, 0.66, 20.0, 1200.0, body=0.34)


def _mechanical(duration: float, events: Sequence[Tuple[float, str, float, float, float]]) -> List[float]:
    n = int(duration * SAMPLE_RATE)
    out = [0.0] * n
    for index, (t, kind, freq, gain, extra) in enumerate(events):
        if kind == "click":
            part = _click(300 + index * 7, freq, 0.045, gain)
        elif kind == "clack":
            part = _clack(300 + index * 7, freq, 0.09, gain)
        elif kind == "scrape":
            part = _scrape(300 + index * 7, extra, freq * 0.45, freq * 1.8, gain)
        elif kind == "shell":
            part = _clack(300 + index * 7, freq, 0.06, gain)
            part = [v * 0.8 for v in part]
        else:
            part = _click(300 + index * 7, freq, 0.03, gain)
        _mix_into(out, part, int(t * SAMPLE_RATE))
    return _fade_edges(_normalize(_soft_clip(out, 1.2), 0.82), 0.002, 0.012)


def _build_reload_rifle() -> List[float]:
    return _mechanical(0.62, [
        (0.02, "click", 1500.0, 0.7, 0.0),
        (0.10, "scrape", 900.0, 0.55, 0.16),
        (0.30, "clack", 460.0, 0.9, 0.0),
        (0.40, "shell", 780.0, 0.6, 0.0),
        (0.48, "clack", 620.0, 0.85, 0.0),
        (0.55, "click", 1200.0, 0.55, 0.0),
    ])


def _build_reload_pistol() -> List[float]:
    return _mechanical(0.45, [
        (0.02, "click", 1700.0, 0.65, 0.0),
        (0.07, "scrape", 1100.0, 0.5, 0.11),
        (0.20, "shell", 880.0, 0.55, 0.0),
        (0.28, "clack", 700.0, 0.9, 0.0),
        (0.36, "click", 1300.0, 0.55, 0.0),
    ])


def _build_reload_mg() -> List[float]:
    return _mechanical(0.8, [
        (0.02, "clack", 380.0, 0.85, 0.0),
        (0.10, "scrape", 700.0, 0.6, 0.24),
        (0.38, "clack", 420.0, 0.95, 0.0),
        (0.50, "shell", 720.0, 0.6, 0.0),
        (0.60, "clack", 560.0, 0.8, 0.0),
        (0.70, "click", 1150.0, 0.5, 0.0),
    ])


def _build_reload_shotgun() -> List[float]:
    return _mechanical(0.6, [
        (0.02, "scrape", 800.0, 0.5, 0.14),
        (0.16, "shell", 820.0, 0.6, 0.0),
        (0.28, "shell", 800.0, 0.62, 0.0),
        (0.40, "clack", 480.0, 0.88, 0.0),
        (0.47, "scrape", 650.0, 0.55, 0.1),
        (0.55, "clack", 560.0, 0.72, 0.0),
    ])


def _build_bolt_cycle() -> List[float]:
    return _mechanical(0.3, [
        (0.01, "clack", 640.0, 0.75, 0.0),
        (0.06, "scrape", 760.0, 0.5, 0.12),
        (0.19, "clack", 520.0, 0.9, 0.0),
    ])


def _build_empty_click() -> List[float]:
    return _mechanical(0.12, [
        (0.005, "click", 2100.0, 0.9, 0.0),
        (0.035, "click", 1400.0, 0.45, 0.0),
    ])


def _build_ads_in() -> List[float]:
    n = int(0.16 * SAMPLE_RATE)
    out = _scrape(410, 0.16, 500.0, 1800.0, 0.7)
    _mix_into(out, _click(411, 1700.0, 0.035, 0.5), int(0.085 * SAMPLE_RATE))
    return _fade_edges(_normalize(out, 0.45), 0.004, 0.02)


def _thud(seed: int, duration: float, freq: float, decay: float, noise_gain: float, body_gain: float) -> List[float]:
    n = int(duration * SAMPLE_RATE)
    body = _pitch_env_tone(n, freq * 1.6, freq * 0.55, decay, curve=2.5)
    env = _exp_env(n, decay * 0.9, 0.001)
    noise = _lowpass(_noise(n, seed), 900.0)
    out: List[float] = []
    for i in range(n):
        out.append(body[i] * env[i] * body_gain + noise[i] * env[i] * noise_gain)
    return out


def _build_impact_dirt() -> List[float]:
    n = int(0.24 * SAMPLE_RATE)
    out = _thud(501, 0.24, 96.0, 26.0, 1.0, 0.55)
    debris = _bandpass(_noise(n, 502), 900.0, 4200.0)
    env = _exp_env(n, 32.0, 0.002)
    for i in range(n):
        out[i] += debris[i] * env[i] * 0.55
    return _fade_edges(_normalize(out, 0.76), 0.001, 0.02)


def _build_impact_metal() -> List[float]:
    n = int(0.34 * SAMPLE_RATE)
    out = [0.0] * n
    tick = _highpass(_noise(n, 511), 1800.0)
    env = _exp_env(n, 60.0, 0.0005)
    for i in range(n):
        out[i] += tick[i] * env[i] * 0.8
    for ratio, gain, decay in ((1.0, 0.55, 12.0), (2.41, 0.3, 17.0), (3.83, 0.2, 22.0)):
        partial = _tone(n, 1480.0 * ratio)
        p_env = _exp_env(n, decay, 0.0008)
        for i in range(n):
            out[i] += partial[i] * p_env[i] * gain
    low = _thud(512, 0.34, 140.0, 28.0, 0.0, 1.0)[:n]
    for i in range(n):
        out[i] += low[i] * 0.35
    return _fade_edges(_normalize(_soft_clip(out, 1.2), 0.8), 0.001, 0.02)


def _build_impact_wood() -> List[float]:
    n = int(0.22 * SAMPLE_RATE)
    out = _thud(521, 0.22, 210.0, 30.0, 0.6, 0.9)
    crackle = _bandpass(_noise(n, 522), 600.0, 2400.0)
    env = _exp_env(n, 42.0, 0.001)
    for i in range(n):
        out[i] += crackle[i] * env[i] * 0.7
    return _fade_edges(_normalize(out, 0.74), 0.001, 0.02)


def _build_impact_thud() -> List[float]:
    n = int(0.2 * SAMPLE_RATE)
    out = _thud(531, 0.2, 88.0, 24.0, 0.7, 1.0)
    cloth = _bandpass(_noise(n, 532), 250.0, 1200.0)
    env = _exp_env(n, 36.0, 0.002)
    for i in range(n):
        out[i] += cloth[i] * env[i] * 0.55
    return _fade_edges(_normalize(out, 0.75), 0.001, 0.02)


def _whiz(seed: int, duration: float, f_start: float, f_end: float, base_freq: float) -> List[float]:
    n = int(duration * SAMPLE_RATE)
    noise = _noise(n, seed)
    out: List[float] = []
    band_state = 0.0
    phase = 0.0
    for i in range(n):
        k = i / max(1, n - 1)
        freq = f_start + (f_end - f_start) * k
        phase += math.tau * base_freq * (0.6 + 0.6 * math.sin(k * math.pi)) / SAMPLE_RATE
        alpha = _clamp(freq / (SAMPLE_RATE * 0.5), 0.02, 0.85)
        band_state += alpha * (noise[i] - band_state)
        envelope = math.sin(k * math.pi) ** 1.6
        out.append((band_state * 0.45 + math.sin(phase) * 0.35) * envelope)
    return _fade_edges(_normalize(out, 0.66), 0.004, 0.02)


def _build_bullet_whiz_1() -> List[float]:
    return _whiz(601, 0.26, 3800.0, 900.0, 1250.0)


def _build_bullet_whiz_2() -> List[float]:
    return _whiz(602, 0.3, 3000.0, 700.0, 900.0)


def _footstep(seed: int, duration: float, low_hz: float, mid_hz: float, grain: float, peak: float) -> List[float]:
    n = int(duration * SAMPLE_RATE)
    raw = _noise(n, seed)
    low = _lowpass(raw, low_hz)
    mid = _bandpass(_noise(n, seed + 3), 350.0, mid_hz)
    env = _exp_env(n, 24.0, 0.004)
    out: List[float] = []
    for i in range(n):
        grit = 1.0 + grain * math.sin(i * 0.37 + seed)
        out.append((low[i] * 0.75 + mid[i] * 0.45) * env[i] * grit)
    thump = _thud(seed + 9, duration, 78.0, 34.0, 0.0, 0.55)
    _mix_into(out, thump, 0, 0.65)
    return _fade_edges(_normalize(out, peak), 0.003, 0.015)


def _build_footstep_dirt_1() -> List[float]:
    return _footstep(701, 0.17, 420.0, 1700.0, 0.18, 0.58)


def _build_footstep_dirt_2() -> List[float]:
    return _footstep(702, 0.16, 380.0, 1550.0, 0.22, 0.55)


def _build_footstep_dirt_3() -> List[float]:
    return _footstep(703, 0.18, 460.0, 1850.0, 0.16, 0.56)


def _build_footstep_dirt_crouch() -> List[float]:
    n = int(0.12 * SAMPLE_RATE)
    out = _scrape(711, 0.12, 220.0, 1100.0, 0.8)
    _mix_into(out, _thud(712, 0.12, 70.0, 40.0, 0.0, 1.0), 0, 0.35)
    return _fade_edges(_normalize(out, 0.32), 0.004, 0.015)


def _build_footstep_dirt_sprint() -> List[float]:
    return _footstep(721, 0.19, 360.0, 2000.0, 0.22, 0.74)


def _build_jump_gear() -> List[float]:
    n = int(0.22 * SAMPLE_RATE)
    out = _scrape(731, 0.22, 300.0, 1600.0, 0.8)
    for i in range(n):
        k = i / max(1, n - 1)
        out[i] *= 0.8 + 0.2 * math.sin(k * math.tau * 3.0)
    _mix_into(out, _click(732, 950.0, 0.03, 0.25), int(0.04 * SAMPLE_RATE))
    return _fade_edges(_normalize(out, 0.42), 0.005, 0.02)


def _build_land_thud() -> List[float]:
    n = int(0.3 * SAMPLE_RATE)
    out = _thud(741, 0.3, 64.0, 20.0, 0.9, 1.0)
    crunch = _bandpass(_noise(n, 742), 240.0, 1500.0)
    env = _exp_env(n, 24.0, 0.003)
    for i in range(n):
        out[i] += crunch[i] * env[i] * 0.55
    return _fade_edges(_normalize(out, 0.78), 0.002, 0.02)


def _build_ui_hover() -> List[float]:
    n = int(0.06 * SAMPLE_RATE)
    tone = _tone(n, 1040.0)
    env = _exp_env(n, 70.0, 0.002)
    out = [tone[i] * env[i] * 0.9 + _noise(n, 801)[i] * env[i] * 0.08 for i in range(n)]
    return _fade_edges(_normalize(out, 0.3), 0.002, 0.012)


def _build_ui_click() -> List[float]:
    n = int(0.075 * SAMPLE_RATE)
    out = [0.0] * n
    _mix_into(out, _click(811, 760.0, 0.05, 0.8), 0)
    _mix_into(out, _tone(n, 420.0), 0, 0.3)
    for i in range(n):
        out[i] *= math.exp(-42.0 * i / SAMPLE_RATE)
    return _fade_edges(_normalize(out, 0.45), 0.001, 0.008)


def _build_ui_confirm() -> List[float]:
    n = int(0.18 * SAMPLE_RATE)
    out = [0.0] * n
    for idx, (start_s, freq) in enumerate(((0.0, 660.0), (0.07, 990.0))):
        part_n = n - int(start_s * SAMPLE_RATE)
        env = _exp_env(part_n, 20.0, 0.004)
        part = [_tone(part_n, freq)[i] * env[i] + _tone(part_n, freq * 2.0)[i] * env[i] * 0.25 for i in range(part_n)]
        _mix_into(out, part, int(start_s * SAMPLE_RATE), 0.8)
    return _fade_edges(_normalize(out, 0.5), 0.002, 0.02)


def _build_ui_back() -> List[float]:
    n = int(0.15 * SAMPLE_RATE)
    out = [0.0] * n
    for start_s, freq in ((0.0, 760.0), (0.06, 500.0)):
        part_n = n - int(start_s * SAMPLE_RATE)
        env = _exp_env(part_n, 24.0, 0.004)
        part = [_tone(part_n, freq)[i] * env[i] for i in range(part_n)]
        _mix_into(out, part, int(start_s * SAMPLE_RATE), 0.7)
    return _fade_edges(_normalize(out, 0.45), 0.002, 0.02)


def _build_ui_error() -> List[float]:
    n = int(0.24 * SAMPLE_RATE)
    out = [0.0] * n
    for start_s in (0.0, 0.1):
        part_n = int(0.08 * SAMPLE_RATE)
        a = _tone(part_n, 196.0)
        b = _tone(part_n, 185.0)
        env = _exp_env(part_n, 22.0, 0.003)
        part = [(a[i] + b[i]) * 0.5 * env[i] for i in range(part_n)]
        _mix_into(out, part, int(start_s * SAMPLE_RATE), 0.8)
    return _fade_edges(_normalize(_soft_clip(out, 1.3), 0.5), 0.002, 0.02)


def _build_radio_beep() -> List[float]:
    n = int(0.24 * SAMPLE_RATE)
    out = [0.0] * n
    static = _bandpass(_noise(n, 901), 600.0, 3200.0)
    static_env = _exp_env(n, 26.0, 0.002)
    for i in range(n):
        out[i] += static[i] * static_env[i] * 0.28
    beep_n = int(0.11 * SAMPLE_RATE)
    beep = _tone(beep_n, 1180.0)
    b_env = _exp_env(beep_n, 6.0, 0.004)
    for i in range(beep_n):
        out[i] += beep[i] * b_env[i] * 0.7
    return _fade_edges(_normalize(out, 0.58), 0.003, 0.02)


def _build_briefing_cue() -> List[float]:
    duration = 1.05
    n = int(duration * SAMPLE_RATE)
    out = [0.0] * n
    notes = ((0.0, 146.83, 0.75), (0.26, 174.61, 0.7), (0.52, 220.0, 0.72), (0.78, 293.66, 0.6))
    for idx, (start_s, freq, amp) in enumerate(notes):
        offset = int(start_s * SAMPLE_RATE)
        part_n = n - offset
        env: List[float] = []
        attack = int(0.03 * SAMPLE_RATE)
        for i in range(part_n):
            t = i / SAMPLE_RATE
            a = 1.0 if i >= attack else i / attack
            env.append(a * math.exp(-2.2 * t))
        tone_a = _tone(part_n, freq)
        tone_b = _tone(part_n, freq * 1.5)
        tone_c = _saw(part_n, freq * 0.5)
        part = [
            (tone_a[i] * 0.55 + tone_b[i] * 0.18 + tone_c[i] * 0.12) * env[i] * amp
            for i in range(part_n)
        ]
        _mix_into(out, part, offset, 1.0)
    _mix_into(out, _click(911, 900.0, 0.035, 0.5), 0, 0.4)
    return _fade_edges(_normalize(out, 0.62), 0.003, 0.05)


def _chime(seed: int, notes: Sequence[Tuple[float, float]], duration: float, peak: float) -> List[float]:
    n = int(duration * SAMPLE_RATE)
    out = [0.0] * n
    for start_s, freq in notes:
        offset = int(start_s * SAMPLE_RATE)
        part_n = n - offset
        env = _exp_env(part_n, 4.2, 0.006)
        tone_a = _tone(part_n, freq)
        tone_b = _tone(part_n, freq * 2.0)
        part = [(tone_a[i] * 0.8 + tone_b[i] * 0.22) * env[i] for i in range(part_n)]
        _mix_into(out, part, offset, 0.7)
    _mix_into(out, _click(seed, 1250.0, 0.03, 0.25), 0, 0.3)
    return _fade_edges(_normalize(out, peak), 0.003, 0.04)


def _build_extraction_chime() -> List[float]:
    return _chime(921, ((0.0, 440.0), (0.16, 554.37), (0.32, 659.25), (0.48, 880.0)), 0.95, 0.62)


def _build_hold_progress_chime() -> List[float]:
    return _chime(922, ((0.0, 523.25), (0.14, 659.25)), 0.55, 0.52)


def _build_wave_warning() -> List[float]:
    n = int(0.95 * SAMPLE_RATE)
    out = [0.0] * n
    for start_s, freq in ((0.0, 466.16), (0.2, 349.23), (0.44, 466.16), (0.64, 349.23)):
        part_n = int(0.18 * SAMPLE_RATE)
        env = _exp_env(part_n, 5.5, 0.01)
        raw = _tone(part_n, freq)
        soft = _bandpass(_noise(part_n, 931 + int(start_s * 100)), freq * 0.8, freq * 1.5)
        part = [(raw[i] * 0.75 + soft[i] * 0.3) * env[i] for i in range(part_n)]
        _mix_into(out, part, int(start_s * SAMPLE_RATE), 0.65)
    rumble = _lowpass(_noise(n, 932), 110.0)
    r_env = _exp_env(n, 2.4, 0.04)
    for i in range(n):
        out[i] += rumble[i] * r_env[i] * 1.2
    return _fade_edges(_normalize(_soft_clip(out, 1.25), 0.78), 0.004, 0.05)


def _periodic_lfo(n: int, cycles_per_loop: int, phase: float = 0.0, sr: int = SAMPLE_RATE) -> List[float]:
    duration = n / sr
    freq = cycles_per_loop / max(1.0e-6, duration)
    return [0.5 + 0.5 * math.sin(phase + math.tau * freq * (i / sr)) for i in range(n)]


def _build_amb_wind_loop() -> List[float]:
    loop_seconds = 8.0
    loop_n = int(loop_seconds * SAMPLE_RATE)
    fade_n = int(0.6 * SAMPLE_RATE)
    total = loop_n + fade_n
    raw = _noise(total, 1001)
    low = _lowpass(raw, 380.0)
    mid = _bandpass(_noise(total, 1002), 420.0, 1200.0)
    lfo_a = _periodic_lfo(total, 2, 0.0)
    lfo_b = _periodic_lfo(total, 3, 1.7)
    mixed = [0.0] * total
    for i in range(total):
        gust = 0.35 + 0.65 * lfo_a[i]
        whistle = 0.25 * lfo_b[i]
        mixed[i] = (low[i] * 1.1 + mid[i] * (0.25 + whistle)) * gust
    loop = _loop_crossfade(mixed, loop_n, fade_n)
    return _normalize(loop, 0.42)


def _build_amb_rain_loop() -> List[float]:
    loop_seconds = 6.0
    loop_n = int(loop_seconds * SAMPLE_RATE)
    fade_n = int(0.4 * SAMPLE_RATE)
    total = loop_n + fade_n
    hiss = _highpass(_noise(total, 1011), 1400.0)
    mid = _bandpass(_noise(total, 1012), 500.0, 2400.0)
    lfo = _periodic_lfo(total, 4, 0.6)
    mixed: List[float] = []
    for i in range(total):
        mixed.append((hiss[i] * 0.75 + mid[i] * 0.35) * (0.72 + 0.28 * lfo[i]))
    rng = random.Random(1013)
    drops = 90
    for _ in range(drops):
        offset = rng.randrange(0, loop_n)
        drop = _click(1014 + offset % 97, freq=1700.0 + rng.random() * 1400.0, dur=0.02, gain=0.35)
        for j, value in enumerate(drop):
            mixed[(offset + j) % total] += value
    loop = _loop_crossfade(mixed, loop_n, fade_n)
    return _normalize(loop, 0.38)


def _build_amb_mud_loop() -> List[float]:
    loop_seconds = 5.0
    loop_n = int(loop_seconds * SAMPLE_RATE)
    fade_n = int(0.35 * SAMPLE_RATE)
    total = loop_n + fade_n
    squelch = _bandpass(_noise(total, 1021), 180.0, 700.0)
    lfo = _periodic_lfo(total, 5, 0.9)
    mixed: List[float] = []
    for i in range(total):
        pulse = 0.25 + 0.75 * (lfo[i] ** 3)
        mixed.append(squelch[i] * pulse)
    loop = _loop_crossfade(mixed, loop_n, fade_n)
    return _normalize(loop, 0.28)


def _build_amb_fire_loop() -> List[float]:
    loop_seconds = 5.0
    loop_n = int(loop_seconds * SAMPLE_RATE)
    fade_n = int(0.3 * SAMPLE_RATE)
    total = loop_n + fade_n
    roar = _lowpass(_noise(total, 1031), 240.0)
    lfo = _periodic_lfo(total, 3, 0.4)
    mixed: List[float] = []
    for i in range(total):
        mixed.append(roar[i] * (0.55 + 0.45 * lfo[i]) * 1.3)
    rng = random.Random(1032)
    for _ in range(70):
        offset = rng.randrange(0, loop_n)
        pop = _click(1033 + offset % 53, freq=1200.0 + rng.random() * 1800.0, dur=0.03, gain=0.28 + rng.random() * 0.25)
        for j, value in enumerate(pop):
            mixed[(offset + j) % total] += value
    loop = _loop_crossfade(mixed, loop_n, fade_n)
    return _normalize(loop, 0.45)


def _build_amb_artillery_loop() -> List[float]:
    loop_seconds = 8.0
    loop_n = int(loop_seconds * SAMPLE_RATE)
    fade_n = int(0.5 * SAMPLE_RATE)
    total = loop_n + fade_n
    rumble = _lowpass(_noise(total, 1041), 90.0)
    lfo = _periodic_lfo(total, 2, 1.1)
    mixed = [rumble[i] * (0.3 + 0.3 * lfo[i]) for i in range(total)]
    for index, start_s in enumerate((0.6, 3.7, 6.1)):
        boom = _thud(1042 + index, 1.3, 44.0 + index * 4.0, 3.0, 0.8, 1.0)
        _mix_into_wrapped(mixed, boom, int(start_s * SAMPLE_RATE), 0.8)
    loop = _loop_crossfade(mixed, loop_n, fade_n)
    return _normalize(loop, 0.45)


def _mix_into_wrapped(dest: List[float], src: Sequence[float], offset: int, gain: float = 1.0) -> None:
    n = len(dest)
    for i, value in enumerate(src):
        dest[(offset + i) % n] += value * gain


def _build_amb_remote_gunfire_loop() -> List[float]:
    loop_seconds = 8.0
    loop_n = int(loop_seconds * SAMPLE_RATE)
    fade_n = int(0.4 * SAMPLE_RATE)
    total = loop_n + fade_n
    bed = _lowpass(_noise(total, 1051), 180.0)
    mixed = [bed[i] * 0.35 for i in range(total)]
    rng = random.Random(1052)
    for burst in range(5):
        start = int((0.4 + burst * 1.52 + rng.random() * 0.4) * SAMPLE_RATE)
        for shot in range(rng.randrange(2, 5)):
            offset = start + int(shot * 0.14 * SAMPLE_RATE)
            shot_len = int(0.32 * SAMPLE_RATE)
            shot = _lowpass(_noise(shot_len, 1053 + burst * 11 + shot), 700.0)
            env = _exp_env(shot_len, 14.0, 0.002)
            part = [shot[i] * env[i] * 0.9 for i in range(shot_len)]
            _mix_into_wrapped(mixed, part, offset % loop_n, 0.55)
    loop = _loop_crossfade(mixed, loop_n, fade_n)
    return _normalize(loop, 0.44)


def _build_event_artillery_1() -> List[float]:
    n = int(1.4 * SAMPLE_RATE)
    out = _thud(1061, 1.4, 46.0, 2.8, 1.0, 1.0)
    rumble = _lowpass(_noise(n, 1062), 120.0)
    env = _exp_env(n, 2.2, 0.02)
    crackle = _lowpass(_noise(n, 1063), 1600.0)
    c_env = _exp_env(n, 28.0, 0.002)
    for i in range(n):
        out[i] += rumble[i] * env[i] * 0.8 + crackle[i] * c_env[i] * 0.35
    return _fade_edges(_normalize(out, 0.8), 0.005, 0.1)


def _build_event_artillery_2() -> List[float]:
    n = int(1.6 * SAMPLE_RATE)
    out = _thud(1065, 1.6, 38.0, 2.2, 1.0, 1.0)
    rumble = _lowpass(_noise(n, 1066), 100.0)
    env = _exp_env(n, 1.8, 0.03)
    crackle = _lowpass(_noise(n, 1067), 1400.0)
    c_env = _exp_env(n, 24.0, 0.002)
    for i in range(n):
        out[i] += rumble[i] * env[i] * 0.85 + crackle[i] * c_env[i] * 0.3
    return _fade_edges(_normalize(out, 0.78), 0.005, 0.12)


def _build_event_remote_gunfire_1() -> List[float]:
    n = int(0.9 * SAMPLE_RATE)
    out = [0.0] * n
    rng = random.Random(1071)
    for shot in range(5):
        offset = int(shot * 0.13 * SAMPLE_RATE + rng.random() * 0.01 * SAMPLE_RATE)
        part = _lowpass(_noise(int(0.28 * SAMPLE_RATE), 1072 + shot), 780.0)
        env = _exp_env(len(part), 15.0, 0.002)
        _mix_into(out, [part[i] * env[i] * 1.1 for i in range(len(part))], offset, 0.75)
    return _fade_edges(_normalize(out, 0.6), 0.004, 0.08)


def _build_event_remote_gunfire_2() -> List[float]:
    n = int(1.0 * SAMPLE_RATE)
    out = [0.0] * n
    rng = random.Random(1075)
    for shot in range(4):
        offset = int(shot * 0.17 * SAMPLE_RATE + rng.random() * 0.02 * SAMPLE_RATE)
        part = _lowpass(_noise(int(0.3 * SAMPLE_RATE), 1076 + shot), 680.0)
        env = _exp_env(len(part), 13.0, 0.002)
        _mix_into(out, [part[i] * env[i] * 1.1 for i in range(len(part))], offset, 0.7)
    return _fade_edges(_normalize(out, 0.58), 0.004, 0.09)


def _build_music_drone_loop() -> List[float]:
    loop_seconds = 8.0
    loop_n = int(loop_seconds * SAMPLE_RATE)
    out = [0.0] * loop_n
    partials = (
        (55.0, 0.55, 0.0, 0.22),
        (82.5, 0.24, 1.3, 0.18),
        (110.0, 0.32, 2.1, 0.26),
        (164.81, 0.13, 0.7, 0.35),
        (220.0, 0.07, 3.3, 0.42),
    )
    for freq, amp, phase, lfo_depth in partials:
        cycles = round(freq * loop_seconds)
        actual = cycles / loop_seconds
        tone = _tone(loop_n, actual, phase=phase)
        lfo = _periodic_lfo(loop_n, 1 if freq < 100.0 else 2, phase * 0.5)
        for i in range(loop_n):
            out[i] += tone[i] * amp * (1.0 - lfo_depth + lfo_depth * lfo[i])
    pad = _lowpass(_noise(loop_n, 1081), 220.0)
    pad_lfo = _periodic_lfo(loop_n, 2, 0.9)
    for i in range(loop_n):
        out[i] += pad[i] * 0.22 * (0.4 + 0.6 * pad_lfo[i])
    return _normalize(out, 0.46)


def _build_music_percussion_loop() -> List[float]:
    loop_seconds = 8.0
    loop_n = int(loop_seconds * SAMPLE_RATE)
    out = [0.0] * loop_n
    beat = loop_seconds / 12.0
    pattern = ("low", "soft", "low", "mid", "low", "soft", "low", "mid", "low", "soft", "low", "mid")
    for index, hit in enumerate(pattern):
        offset = int(index * beat * SAMPLE_RATE)
        if hit == "low":
            body = _pitch_env_tone(int(0.34 * SAMPLE_RATE), 82.0, 44.0, 11.0, curve=3.0)
            env = _exp_env(len(body), 7.0, 0.002)
            part = [body[i] * env[i] for i in range(len(body))]
            gain = 0.95 if index % 4 == 0 else 0.65
        elif hit == "mid":
            part = _clack(1101 + index, 240.0, 0.11, 0.55)
            gain = 0.6
        else:
            part = _scrape(1111 + index, 0.08, 900.0, 2200.0, 0.5)
            gain = 0.28
        _mix_into_wrapped(out, part, offset, gain)
    return _normalize(out, 0.5)


def _build_music_tension_loop() -> List[float]:
    loop_seconds = 8.0
    loop_n = int(loop_seconds * SAMPLE_RATE)
    out = [0.0] * loop_n
    pulse_hz = 1.5
    pulse = [0.35 + 0.65 * (max(0.0, math.sin(math.tau * pulse_hz * i / SAMPLE_RATE)) ** 2.2) for i in range(loop_n)]
    for freq, amp, phase in ((146.83, 0.36, 0.0), (155.56, 0.26, 0.8), (220.0, 0.28, 2.0), (293.66, 0.16, 1.2)):
        cycles = round(freq * loop_seconds)
        actual = cycles / loop_seconds
        raw = _saw(loop_n, actual, phase=phase)
        filtered = _lowpass(raw, 520.0)
        for i in range(loop_n):
            out[i] += filtered[i] * amp * pulse[i]
    breath = _bandpass(_noise(loop_n, 1091), 300.0, 900.0)
    swell = _periodic_lfo(loop_n, 2, 0.2)
    for i in range(loop_n):
        out[i] += breath[i] * 0.18 * (0.25 + 0.75 * swell[i] ** 2)
    return _normalize(out, 0.46)


def _build_music_extract_sting() -> List[float]:
    duration = 2.6
    n = int(duration * SAMPLE_RATE)
    out = [0.0] * n
    for freq, amp in ((146.83, 0.5), (220.0, 0.32), (293.66, 0.28), (440.0, 0.16)):
        tone = _tone(n, freq)
        env: List[float] = []
        for i in range(n):
            t = i / SAMPLE_RATE
            if t < 0.5:
                e = (t / 0.5) ** 1.4
            elif t < 1.6:
                e = 1.0
            else:
                e = max(0.0, 1.0 - (t - 1.6) / 1.0)
            env.append(e)
        for i in range(n):
            out[i] += tone[i] * amp * env[i]
    for start_s, gain in ((0.0, 0.9), (0.48, 0.7), (0.96, 0.55)):
        offset = int(start_s * SAMPLE_RATE)
        body = _pitch_env_tone(int(0.45 * SAMPLE_RATE), 84.0, 42.0, 7.0, curve=3.0)
        env = _exp_env(len(body), 6.0, 0.003)
        _mix_into(out, [body[i] * env[i] * gain for i in range(len(body))], offset, 0.6)
    return _fade_edges(_normalize(_soft_clip(out, 1.1), 0.78), 0.03, 0.2)


def _build_music_debrief_sting() -> List[float]:
    duration = 3.0
    n = int(duration * SAMPLE_RATE)
    out = [0.0] * n
    for freq, amp in ((73.42, 0.5), (110.0, 0.34), (146.83, 0.3), (185.0, 0.14)):
        tone = _tone(n, freq)
        env: List[float] = []
        for i in range(n):
            t = i / SAMPLE_RATE
            if t < 0.35:
                e = (t / 0.35) ** 1.3
            elif t < 1.8:
                e = 1.0
            else:
                e = max(0.0, 1.0 - (t - 1.8) / 1.2)
            env.append(e)
        for i in range(n):
            out[i] += tone[i] * amp * env[i]
    body = _pitch_env_tone(int(1.1 * SAMPLE_RATE), 62.0, 36.0, 3.0, curve=2.5)
    env = _exp_env(len(body), 2.8, 0.004)
    _mix_into(out, [body[i] * env[i] for i in range(len(body))], 0, 0.75)
    return _fade_edges(_normalize(_soft_clip(out, 1.1), 0.76), 0.03, 0.25)


# ---------------------------------------------------------------------------
# WW1 field-sound one-shots (synthesized): incoming shell whistle, grenade
# pin/spoon + fuse foley, extra bolt-cycle variants, duckboard footsteps and a
# short machine-gun burst. These fill gaps that have no legally committable CC0
# period recording (Gewehr 98 / MG08 / Lewis / Chauchat model-specific shots)
# or that are trivial local foley. All are deterministic + stdlib-only.
# ---------------------------------------------------------------------------


def _shell_whistle(seed: int, duration: float, f_start: float, f_end: float, peak: float) -> List[float]:
    """Incoming-shell scream: descending pitch, rising amplitude, sharp cutoff."""
    n = int(duration * SAMPLE_RATE)
    out: List[float] = []
    phase = 0.0
    for i in range(n):
        k = i / max(1, n - 1)
        freq = f_start + (f_end - f_start) * k
        phase += math.tau * freq / SAMPLE_RATE
        warble = 1.0 + 0.06 * math.sin(phase * 0.11)
        out.append(math.sin(phase) * warble * (k ** 1.6))
    rush = _biquad_bandpass(_noise(n, seed + 1), (f_start + f_end) / 2.0, 0.7)
    for i in range(n):
        k = i / max(1, n - 1)
        out[i] += rush[i] * (k ** 2.2) * 0.35
    # Short fade-in (distant approach) and near-instant cutoff at impact.
    return _fade_edges(_normalize(out, peak), 0.04, 0.012)


def _build_event_shell_whistle_1() -> List[float]:
    return _shell_whistle(1201, 2.4, 2600.0, 720.0, 0.72)


def _build_event_shell_whistle_2() -> List[float]:
    return _shell_whistle(1202, 1.9, 2100.0, 560.0, 0.68)


def _build_grenade_pin() -> List[float]:
    """Mills-style pin pull + spoon release: ring scrape, detent click, spring ping."""
    n = int(0.34 * SAMPLE_RATE)
    out = [0.0] * n
    _mix_into(out, _scrape(1221, 0.12, 700.0, 2200.0, 0.6), 0)
    _mix_into(out, _click(1222, 1900.0, 0.03, 0.5), int(0.10 * SAMPLE_RATE))
    ping_n = int(0.2 * SAMPLE_RATE)
    ping = [0.0] * ping_n
    for ratio, gain, decay in ((1.0, 0.55, 26.0), (2.76, 0.28, 34.0), (4.83, 0.18, 42.0)):
        partial = _tone(ping_n, 2100.0 * ratio)
        p_env = _exp_env(ping_n, decay, 0.0008)
        for i in range(ping_n):
            ping[i] += partial[i] * p_env[i] * gain
    _mix_into(out, ping, int(0.08 * SAMPLE_RATE), 0.85)
    _mix_into(out, _clack(1223, 1300.0, 0.06, 0.4), int(0.12 * SAMPLE_RATE))
    return _fade_edges(_normalize(out, 0.62), 0.001, 0.02)


def _build_grenade_fuse() -> List[float]:
    """Short fuse sputter: airy hiss with crackling spark pops."""
    n = int(0.9 * SAMPLE_RATE)
    rng = random.Random(1234)
    out: List[float] = []
    hiss = _biquad_highpass(_noise(n, 1235), 2200.0)
    env = _exp_env(n, 2.2, 0.06)
    out = [hiss[i] * env[i] * 0.5 for i in range(n)]
    for _ in range(40):
        off = rng.randrange(0, max(1, n - 60))
        pop = _click(1236 + off % 61, freq=2400.0 + rng.random() * 2600.0, dur=0.02, gain=0.3 + rng.random() * 0.25)
        _mix_into(out, pop, off, 0.5)
    return _fade_edges(_normalize(out, 0.4), 0.01, 0.03)


def _build_bolt_cycle_2() -> List[float]:
    return _mechanical(0.32, [
        (0.01, "clack", 700.0, 0.7, 0.0),
        (0.07, "scrape", 840.0, 0.45, 0.13),
        (0.20, "clack", 560.0, 0.85, 0.0),
        (0.26, "click", 1500.0, 0.4, 0.0),
    ])


def _build_bolt_cycle_3() -> List[float]:
    return _mechanical(0.28, [
        (0.01, "clack", 580.0, 0.8, 0.0),
        (0.06, "scrape", 700.0, 0.5, 0.11),
        (0.17, "clack", 480.0, 0.9, 0.0),
    ])


def _footstep_wood(seed: int, duration: float, knock_freq: float, peak: float) -> List[float]:
    """Hollow timber footstep (duckboard): resonant knock, wood partials, low thud, creak."""
    n = int(duration * SAMPLE_RATE)
    out = [0.0] * n
    knock = _biquad_bandpass(_noise(n, seed), knock_freq, 2.2)
    knock_env = _exp_env(n, 40.0, 0.002)
    for i in range(n):
        out[i] += knock[i] * knock_env[i] * 1.0
    for ratio, gain, decay in ((1.0, 0.5, 30.0), (1.9, 0.3, 40.0), (2.9, 0.18, 52.0)):
        partial = _tone(n, knock_freq * ratio)
        p_env = _exp_env(n, decay, 0.0006)
        for i in range(n):
            out[i] += partial[i] * p_env[i] * gain
    low = _thud(seed + 9, duration, 96.0, 40.0, 0.0, 0.6)
    _mix_into(out, low, 0, 0.7)
    creak = _bandpass(_noise(n, seed + 3), 400.0, 900.0)
    creak_env = _exp_env(n, 55.0, 0.001)
    for i in range(n):
        out[i] += creak[i] * creak_env[i] * 0.25
    return _fade_edges(_normalize(out, peak), 0.003, 0.015)


def _build_footstep_duckboard_1() -> List[float]:
    return _footstep_wood(751, 0.16, 620.0, 0.6)


def _build_footstep_duckboard_2() -> List[float]:
    return _footstep_wood(752, 0.15, 540.0, 0.58)


def _build_footstep_duckboard_3() -> List[float]:
    return _footstep_wood(753, 0.17, 700.0, 0.62)


def _build_weapon_mg_burst() -> List[float]:
    """Short automatic burst (~460 rpm) of discrete MG shots with a shared tail."""
    n = int(1.2 * SAMPLE_RATE)
    out = [0.0] * n
    rng = random.Random(811)
    for shot in range(8):
        off = int(shot * 0.13 * SAMPLE_RATE + rng.random() * 0.02 * SAMPLE_RATE)
        part = _gunshot(812 + shot, 0.26, 0.8, 150.0, 0.55, 18.0, 1500.0, body=0.3)
        _mix_into(out, part, off, 0.9)
    return _fade_edges(_normalize(_soft_clip(out, 1.4), 0.94), 0.003, 0.05)


AUDIO_BUILDERS: "OrderedDict[str, Callable[[], List[float]]]" = OrderedDict(
    [
        ("weapon_rifle_m24", _build_weapon_rifle_m24),
        ("weapon_rifle_30cal", _build_weapon_rifle_30cal),
        ("weapon_shotgun_12ga", _build_weapon_shotgun_12ga),
        ("weapon_pistol_1911", _build_weapon_pistol_1911),
        ("weapon_mg_browning", _build_weapon_mg_browning),
        ("enemy_rifle_shot", _build_enemy_rifle_shot),
        ("enemy_mg_shot", _build_enemy_mg_shot),
        ("weapon_mg_burst", _build_weapon_mg_burst),
        ("reload_rifle", _build_reload_rifle),
        ("reload_pistol", _build_reload_pistol),
        ("reload_mg", _build_reload_mg),
        ("reload_shotgun", _build_reload_shotgun),
        ("bolt_cycle", _build_bolt_cycle),
        ("bolt_cycle_2", _build_bolt_cycle_2),
        ("bolt_cycle_3", _build_bolt_cycle_3),
        ("grenade_pin", _build_grenade_pin),
        ("grenade_fuse", _build_grenade_fuse),
        ("empty_click", _build_empty_click),
        ("ads_in", _build_ads_in),
        ("impact_dirt", _build_impact_dirt),
        ("impact_metal", _build_impact_metal),
        ("impact_wood", _build_impact_wood),
        ("impact_thud", _build_impact_thud),
        ("bullet_whiz_1", _build_bullet_whiz_1),
        ("bullet_whiz_2", _build_bullet_whiz_2),
        ("footstep_dirt_1", _build_footstep_dirt_1),
        ("footstep_dirt_2", _build_footstep_dirt_2),
        ("footstep_dirt_3", _build_footstep_dirt_3),
        ("footstep_dirt_crouch", _build_footstep_dirt_crouch),
        ("footstep_dirt_sprint", _build_footstep_dirt_sprint),
        ("footstep_duckboard_1", _build_footstep_duckboard_1),
        ("footstep_duckboard_2", _build_footstep_duckboard_2),
        ("footstep_duckboard_3", _build_footstep_duckboard_3),
        ("jump_gear", _build_jump_gear),
        ("land_thud", _build_land_thud),
        ("ui_hover", _build_ui_hover),
        ("ui_click", _build_ui_click),
        ("ui_confirm", _build_ui_confirm),
        ("ui_back", _build_ui_back),
        ("ui_error", _build_ui_error),
        ("radio_beep", _build_radio_beep),
        ("briefing_cue", _build_briefing_cue),
        ("extraction_chime", _build_extraction_chime),
        ("hold_progress_chime", _build_hold_progress_chime),
        ("wave_warning", _build_wave_warning),
        ("amb_wind_loop", _build_amb_wind_loop),
        ("amb_rain_loop", _build_amb_rain_loop),
        ("amb_mud_loop", _build_amb_mud_loop),
        ("amb_fire_loop", _build_amb_fire_loop),
        ("amb_artillery_loop", _build_amb_artillery_loop),
        ("amb_remote_gunfire_loop", _build_amb_remote_gunfire_loop),
        ("event_artillery_1", _build_event_artillery_1),
        ("event_artillery_2", _build_event_artillery_2),
        ("event_remote_gunfire_1", _build_event_remote_gunfire_1),
        ("event_remote_gunfire_2", _build_event_remote_gunfire_2),
        ("event_shell_whistle_1", _build_event_shell_whistle_1),
        ("event_shell_whistle_2", _build_event_shell_whistle_2),
        ("music_drone_loop", _build_music_drone_loop),
        ("music_percussion_loop", _build_music_percussion_loop),
        ("music_tension_loop", _build_music_tension_loop),
        ("music_extract_sting", _build_music_extract_sting),
        ("music_debrief_sting", _build_music_debrief_sting),
    ]
)

LOOP_SOUNDS = frozenset(
    {
        "amb_wind_loop",
        "amb_rain_loop",
        "amb_mud_loop",
        "amb_fire_loop",
        "amb_artillery_loop",
        "amb_remote_gunfire_loop",
        "music_drone_loop",
        "music_percussion_loop",
        "music_tension_loop",
    }
)


def audio_names() -> List[str]:
    return list(AUDIO_BUILDERS.keys())


def encode_wav(samples: Sequence[float]) -> bytes:
    ints = [max(-32768, min(32767, int(round(_clamp(value, -1.0, 1.0) * 32767.0)))) for value in samples]
    buffer = io.BytesIO()
    with wave.open(buffer, "wb") as writer:
        writer.setnchannels(CHANNELS)
        writer.setsampwidth(SAMPLE_WIDTH)
        writer.setframerate(SAMPLE_RATE)
        writer.writeframes(struct.pack("<%dh" % len(ints), *ints))
    return buffer.getvalue()


@functools.lru_cache(maxsize=None)
def render_audio() -> "OrderedDict[str, Tuple[bytes, float]]":
    """Render all sounds once: name -> (wav bytes, duration seconds)."""
    out: "OrderedDict[str, Tuple[bytes, float]]" = OrderedDict()
    for name, builder in AUDIO_BUILDERS.items():
        samples = builder()
        out[name] = (encode_wav(samples), len(samples) / SAMPLE_RATE)
    return out


def total_bytes() -> int:
    return sum(len(payload) for payload, _ in render_audio().values())


def build_all(out_dir: Path, check: bool = False) -> List[Path]:
    out_dir.mkdir(parents=True, exist_ok=True)
    assets = render_audio()
    written: List[Path] = []
    failures: List[str] = []
    for name, (payload, _duration) in assets.items():
        path = out_dir / f"{name}.wav"
        if check:
            if not path.exists() or path.read_bytes() != payload:
                failures.append(str(path))
        else:
            path.write_bytes(payload)
        written.append(path)
    if check:
        stale = [p.name for p in out_dir.glob("*.wav") if p.stem not in assets]
        if stale:
            failures.append("unexpected wav files: " + ", ".join(sorted(stale)))
    if check and failures:
        raise SystemExit("Out-of-date generated audio:\n" + "\n".join(failures))
    return written


def main(argv: Sequence[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Generate Janus deterministic mono WAV audio assets.")
    parser.add_argument("--out", default=str(DEFAULT_OUT), help="Output directory (default: game/assets/audio)")
    parser.add_argument("--check", action="store_true", help="Verify files match generator output without writing")
    parser.add_argument("--list", action="store_true", help="List sound names")
    args = parser.parse_args(argv)
    if args.list:
        print("\n".join(audio_names()))
        return 0
    out_dir = Path(args.out)
    written = build_all(out_dir, check=args.check)
    verb = "Verified" if args.check else "Wrote"
    print(f"{verb} {len(written)} audio files in {out_dir}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
