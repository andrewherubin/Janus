"""Tests for the deterministic diagnostic audio generator (tools/build_audio_assets.py)."""

from __future__ import annotations

import functools
import math
import struct
import sys
import wave
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[4]
TOOLS_DIR = REPO_ROOT / "tools"
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import build_audio_assets as audio  # noqa: E402

EXPECTED_SOUNDS = [
    "weapon_rifle_m24",
    "weapon_rifle_30cal",
    "weapon_shotgun_12ga",
    "weapon_pistol_1911",
    "weapon_mg_browning",
    "enemy_rifle_shot",
    "enemy_mg_shot",
    "weapon_mg_burst",
    "reload_rifle",
    "reload_pistol",
    "reload_mg",
    "reload_shotgun",
    "bolt_cycle",
    "bolt_cycle_2",
    "bolt_cycle_3",
    "grenade_pin",
    "grenade_fuse",
    "empty_click",
    "ads_in",
    "impact_dirt",
    "impact_metal",
    "impact_wood",
    "impact_thud",
    "bullet_whiz_1",
    "bullet_whiz_2",
    "footstep_dirt_1",
    "footstep_dirt_2",
    "footstep_dirt_3",
    "footstep_dirt_crouch",
    "footstep_dirt_sprint",
    "footstep_duckboard_1",
    "footstep_duckboard_2",
    "footstep_duckboard_3",
    "jump_gear",
    "land_thud",
    "ui_hover",
    "ui_click",
    "ui_confirm",
    "ui_back",
    "ui_error",
    "radio_beep",
    "briefing_cue",
    "extraction_chime",
    "hold_progress_chime",
    "wave_warning",
    "amb_wind_loop",
    "amb_rain_loop",
    "amb_mud_loop",
    "amb_fire_loop",
    "amb_artillery_loop",
    "amb_remote_gunfire_loop",
    "event_artillery_1",
    "event_artillery_2",
    "event_remote_gunfire_1",
    "event_remote_gunfire_2",
    "event_shell_whistle_1",
    "event_shell_whistle_2",
    "music_drone_loop",
    "music_percussion_loop",
    "music_tension_loop",
    "music_extract_sting",
    "music_debrief_sting",
]

LOOP_SOUNDS = [
    "amb_wind_loop",
    "amb_rain_loop",
    "amb_mud_loop",
    "amb_fire_loop",
    "amb_artillery_loop",
    "amb_remote_gunfire_loop",
    "music_drone_loop",
    "music_percussion_loop",
    "music_tension_loop",
]


@functools.lru_cache(maxsize=None)
def _decode_wav(payload: bytes) -> tuple[int, int, int, list[int]]:
    assert payload[:4] == b"RIFF" and payload[8:12] == b"WAVE"
    with wave.open(__import__("io").BytesIO(payload), "rb") as reader:
        channels = reader.getnchannels()
        width = reader.getsampwidth()
        rate = reader.getframerate()
        frames = reader.getnframes()
        raw = reader.readframes(frames)
    samples = list(struct.unpack("<%dh" % frames, raw))
    return channels, width, rate, samples


_STATS_CACHE: dict[int, tuple[list[int], tuple[float, int, float]]] = {}


def _stats(samples: list[int]) -> tuple[float, int, float]:
    key = id(samples)
    cached = _STATS_CACHE.get(key)
    if cached is not None and cached[0] is samples:
        return cached[1]
    peak = max(max(samples), -min(samples))
    rms = math.sqrt(sum(v * v for v in samples) / len(samples)) / 32768.0
    # DC offset relative to full scale
    dc = abs(sum(samples) / len(samples)) / 32768.0
    result = (rms, peak, dc)
    _STATS_CACHE[key] = (samples, result)
    return result


def test_registry_contains_expected_generated_sounds():
    assert audio.audio_names() == EXPECTED_SOUNDS
    assets = audio.render_audio()
    assert list(assets.keys()) == EXPECTED_SOUNDS
    for name in EXPECTED_SOUNDS:
        payload, duration = assets[name]
        assert duration > 0.04, f"{name} too short"
        channels, width, rate, samples = _decode_wav(payload)
        assert channels == 1 and width == 2 and rate == 22050
        assert len(samples) > 0
        assert len(set(samples)) > 8, f"{name} is silent/flat"


def test_valid_wav_headers_and_audio_levels():
    assets = audio.render_audio()
    for name, (payload, duration) in assets.items():
        channels, width, rate, samples = _decode_wav(payload)
        assert len(samples) == int(round(duration * rate))
        header = payload[:44]
        assert header[12:16] == b"fmt " and header[36:40] == b"data"
        riff_size = struct.unpack("<I", payload[4:8])[0]
        assert riff_size == len(payload) - 8
        rms, peak, dc = _stats(samples)
        assert rms > 0.01, f"{name} is effectively silent (rms={rms})"
        assert peak <= 32200, f"{name} clips (peak={peak})"
        assert dc < 0.06, f"{name} has a large DC offset ({dc})"
        if name not in LOOP_SOUNDS:
            assert samples[0] == 0 and samples[-1] == 0, f"{name} should be faded to zero at the edges"


def test_loops_are_long_enough_and_seamless_enough():
    assets = audio.render_audio()
    for name in LOOP_SOUNDS:
        assert name in assets
        _, duration = assets[name]
        assert duration >= 4.9, f"loop {name} too short ({duration}s)"
    assert set(audio.LOOP_SOUNDS) == set(LOOP_SOUNDS)
    for name in LOOP_SOUNDS:
        _payload, _duration = assets[name]
        _channels, _width, rate, samples = _decode_wav(_payload)
        # Seam jump (last sample -> first sample) compared to the typical internal
        # sample-to-sample delta; a hard discontinuity would be far larger.
        internal = [abs(samples[i + 1] - samples[i]) for i in range(0, len(samples) - 1, 97)]
        mean_delta = sum(internal) / len(internal)
        seam_delta = abs(samples[-1] - samples[0])
        assert seam_delta <= max(256.0, mean_delta * 6.0), f"{name} has a loud loop seam ({seam_delta} vs {mean_delta})"


def test_weapon_and_enemy_gunshots_are_distinct_and_punchy():
    assets = audio.render_audio()
    weapon_sounds = [
        "weapon_rifle_m24",
        "weapon_rifle_30cal",
        "weapon_shotgun_12ga",
        "weapon_pistol_1911",
        "weapon_mg_browning",
        "enemy_rifle_shot",
        "enemy_mg_shot",
    ]
    payloads = {}
    for name in weapon_sounds:
        payload, duration = assets[name]
        payloads[name] = payload
        _channels, _width, _rate, samples = _decode_wav(payload)
        rms, peak, _dc = _stats(samples)
        assert peak >= 28000, f"{name} should be a strong transient"
        assert rms > 0.05
        # Fast onset: energy in the first 50 ms dominates compared to the last 50 ms.
        head = samples[: int(0.05 * 22050)]
        tail = samples[-int(0.05 * 22050):]
        head_rms = math.sqrt(sum(v * v for v in head) / len(head))
        tail_rms = math.sqrt(sum(v * v for v in tail) / len(tail))
        assert head_rms > tail_rms * 1.5, f"{name} should decay quickly"
    assert len(set(payloads.values())) == len(weapon_sounds), "each weapon variant should be unique"
    shotgun_duration = assets["weapon_shotgun_12ga"][1]
    pistol_duration = assets["weapon_pistol_1911"][1]
    assert shotgun_duration > pistol_duration, "shotgun boom should last longer than the pistol pop"
    assert assets["weapon_mg_browning"][1] <= 0.25, "MG shot must stay short for sustained fire"


def test_ui_step_and_ambient_sounds_are_level_balanced_and_varied():
    assets = audio.render_audio()
    ui_peak = []
    for name in ("ui_hover", "ui_click", "ui_confirm", "ui_back", "ui_error"):
        _payload, duration = assets[name]
        _channels, _width, _rate, samples = _decode_wav(_payload)
        rms, peak, _dc = _stats(samples)
        ui_peak.append(peak)
        assert duration <= 0.3
        assert rms > 0.015
    hover_peak = _stats(_decode_wav(assets["ui_hover"][0])[3])[1]
    click_peak = _stats(_decode_wav(assets["ui_click"][0])[3])[1]
    assert hover_peak < click_peak, "hover cue should be quieter than click"
    assert min(ui_peak) > 5000

    footsteps = [
        assets["footstep_dirt_1"][0],
        assets["footstep_dirt_2"][0],
        assets["footstep_dirt_3"][0],
    ]
    assert len(set(footsteps)) == 3, "footstep variants should differ"
    crouch_rms = _stats(_decode_wav(assets["footstep_dirt_crouch"][0])[3])[0]
    sprint_rms = _stats(_decode_wav(assets["footstep_dirt_sprint"][0])[3])[0]
    assert crouch_rms < sprint_rms, "crouch steps should be softer than sprint steps"
    assert assets["land_thud"][1] > assets["jump_gear"][1], "landing thud should last longer than gear rustle"

    # Ambient/music loops should be lower-energy beds than gunshots, not flat tones.
    for name in LOOP_SOUNDS:
        _ch, _w, rate, samples = _decode_wav(assets[name][0])
        rms, peak, _dc = _stats(samples)
        assert 0.02 < rms < 0.45, f"{name} loop RMS out of bed range ({rms})"
        assert peak < 28000, f"{name} music/ambient bed should leave headroom"
        # spectral variety proxy: zero-crossing rate should not be a pure sine
        crossings = sum(1 for i in range(1, len(samples)) if (samples[i - 1] < 0) != (samples[i] < 0))
        assert crossings / (len(samples) / rate) > 20.0, f"{name} looks like a static tone"


def test_generator_is_deterministic_and_build_check_roundtrips(tmp_path):
    first = audio.render_audio()
    first_bytes = {name: payload for name, (payload, _duration) in first.items()}
    for name in ("weapon_rifle_m24", "amb_wind_loop", "music_drone_loop", "ui_click", "reload_rifle"):
        builder = audio.AUDIO_BUILDERS[name]
        rerendered = audio.encode_wav(builder())
        assert rerendered == first_bytes[name], f"{name} render is not deterministic"
    written = audio.build_all(tmp_path)
    assert len(written) == len(EXPECTED_SOUNDS)
    for name in EXPECTED_SOUNDS:
        path = tmp_path / f"{name}.wav"
        assert path.is_file()
        assert path.read_bytes() == first_bytes[name]
    checked = audio.build_all(tmp_path, check=True)
    assert len(checked) == len(written)
    (tmp_path / "ui_click.wav").write_bytes(b"stale")
    try:
        audio.build_all(tmp_path, check=True)
    except SystemExit as exc:
        assert "Out-of-date generated audio" in str(exc)
    else:
        raise AssertionError("check mode should fail when audio drifts")
    (tmp_path / "ui_click.wav").write_bytes(first_bytes["ui_click"])
    (tmp_path / "orphan.wav").write_bytes(b"x")
    try:
        audio.build_all(tmp_path, check=True)
    except SystemExit as exc:
        assert "unexpected wav files" in str(exc)
    else:
        raise AssertionError("check mode should fail on unexpected wav files")


def test_committed_audio_matches_generator_and_stays_in_budget():
    audio_dir = REPO_ROOT / "game" / "assets" / "audio"
    assert audio_dir.is_dir()
    checked = audio.build_all(audio_dir, check=True)
    assert len(checked) == len(EXPECTED_SOUNDS)
    total_bytes = 0
    for name in EXPECTED_SOUNDS:
        path = audio_dir / f"{name}.wav"
        total_bytes += path.stat().st_size
        channels, width, rate, samples = _decode_wav(path.read_bytes())
        assert channels == 1 and width == 2 and rate == 22050
        assert len(samples) > 0
    assert total_bytes <= audio.BUDGET_BYTES, f"audio set exceeds budget: {total_bytes}"
    wav_names = sorted(path.name for path in audio_dir.glob("*.wav"))
    assert wav_names == sorted(f"{name}.wav" for name in EXPECTED_SOUNDS), "no stray or missing wav files in audio asset directory"


def _zero_cross_rate(samples: list[int], sr: int = 22050) -> float:
    crossings = sum(
        1 for i in range(1, len(samples))
        if (samples[i - 1] < 0) != (samples[i] < 0)
    )
    return crossings / (len(samples) / sr)


def test_shell_whistle_descends_in_pitch_for_an_incoming_round():
    assets = audio.render_audio()
    for name in ("event_shell_whistle_1", "event_shell_whistle_2"):
        payload, duration = assets[name]
        _channels, _width, _rate, samples = _decode_wav(payload)
        assert 1.5 <= duration <= 3.0, f"{name} should be a short incoming whistle"
        # Descending Doppler whistle: pitch falls, so zero-cross rate is higher
        # early (high pitch) than late (low pitch).
        quarter = len(samples) // 4
        early = _zero_cross_rate(samples[:quarter])
        late = _zero_cross_rate(samples[2 * quarter:3 * quarter])
        assert early > late * 1.2, f"{name} should descend in pitch"
        rms, peak, _dc = _stats(samples)
        assert peak >= 22000 and rms > 0.02
        # Bounded: not a full-scale blast, quieter than a gunshot.
        assert peak < 32000
    assert assets["event_shell_whistle_1"][0] != assets["event_shell_whistle_2"][0]


def test_grenade_pin_and_fuse_are_distinct_metal_foley():
    assets = audio.render_audio()
    pin_payload, pin_duration = assets["grenade_pin"]
    fuse_payload, _fuse_duration = assets["grenade_fuse"]
    assert pin_duration <= 0.5
    assert pin_payload != fuse_payload
    _c, _w, rate, pin = _decode_wav(pin_payload)
    _c, _w, rate, fuse = _decode_wav(fuse_payload)
    assert len(pin) < len(fuse), "pin/spoon release is a short click, fuse is longer"
    # Fuse is a sustained high-band hiss/spark; pin is a short metallic transient.
    assert _zero_cross_rate(fuse) > _zero_cross_rate(pin) * 1.2, "fuse hiss should be brighter than the pin click"
    for name in ("grenade_pin", "grenade_fuse"):
        _c, _w, _r, samples = _decode_wav(assets[name][0])
        rms, peak, _dc = _stats(samples)
        assert rms > 0.01 and peak >= 8000, f"{name} should be audible foley"


def test_bolt_cycle_variants_are_distinct():
    assets = audio.render_audio()
    payloads = {
        name: assets[name][0]
        for name in ("bolt_cycle", "bolt_cycle_2", "bolt_cycle_3")
    }
    assert len(set(payloads.values())) == 3, "bolt-cycle variants should differ"
    for name, payload in payloads.items():
        _c, _w, _r, samples = _decode_wav(payload)
        assert assets[name][1] <= 0.4, f"{name} is a short mechanical sequence"


def test_duckboard_footsteps_are_distinct_from_dirt_steps():
    assets = audio.render_audio()
    duck_payloads = [
        assets[f"footstep_duckboard_{i}"][0] for i in (1, 2, 3)
    ]
    assert len(set(duck_payloads)) == 3, "duckboard variants should differ"
    dirt_payload = assets["footstep_dirt_1"][0]
    for payload in duck_payloads:
        _c, _w, _r, samples = _decode_wav(payload)
        rms, peak, _dc = _stats(samples)
        assert 0.01 < rms < 0.4 and peak >= 8000
        assert assets[f"footstep_duckboard_{1}"][1] <= 0.25, "duckboard steps are short one-shots"
        assert payload != dirt_payload, "hollow timber steps should differ from packed dirt"


def test_mg_burst_is_longer_and_has_multiple_transients():
    assets = audio.render_audio()
    burst_payload, burst_duration = assets["weapon_mg_burst"]
    single_duration = assets["weapon_mg_browning"][1]
    assert burst_duration > single_duration * 3, "a burst should span several cyclic shots"
    assert burst_duration <= 3.7, "burst stays within the one-shot budget"
    _c, _w, rate, samples = _decode_wav(burst_payload)
    # Multiple discrete onsets: count distinct amplitude peaks above half-scale.
    threshold = 16000
    peaks = 0
    for i in range(1, len(samples) - 1):
        if samples[i] > threshold and samples[i - 1] <= samples[i] and samples[i + 1] < samples[i]:
            peaks += 1
    assert peaks >= 5, f"MG burst should contain several discrete shots (got {peaks})"


def test_cli_list_out_and_check(tmp_path, capsys):
    assert audio.main(["--list"]) == 0
    listed = [line.strip() for line in capsys.readouterr().out.splitlines() if line.strip()]
    assert listed == EXPECTED_SOUNDS

    out_dir = tmp_path / "audio"
    assert audio.main(["--out", str(out_dir), "--list"]) == 0
    assert not out_dir.exists()
    assert audio.main(["--out", str(out_dir)]) == 0
    assert len(list(out_dir.iterdir())) == len(EXPECTED_SOUNDS)
    assert audio.main(["--out", str(out_dir), "--check"]) == 0
