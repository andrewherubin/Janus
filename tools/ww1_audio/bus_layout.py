"""Canonical WW1 audio bus graph/effect layout (shared by manifest + probe)."""

from __future__ import annotations

from typing import Any, Dict, List


def _lowpass(cutoff_hz: float) -> Dict[str, Any]:
    return {
        "type": "AudioEffectLowPassFilter",
        "params": {"cutoff_hz": cutoff_hz, "resonance": 0.5},
    }


def _compressor(threshold: float, ratio: float, attack_us: float, release_ms: float) -> Dict[str, Any]:
    return {
        "type": "AudioEffectCompressor",
        "params": {
            "threshold": threshold,
            "ratio": ratio,
            "attack_us": attack_us,
            "release_ms": release_ms,
        },
    }


def _highpass(cutoff_hz: float) -> Dict[str, Any]:
    return {
        "type": "AudioEffectHighPassFilter",
        "params": {"cutoff_hz": cutoff_hz, "resonance": 0.5},
    }


# Playtest-2 soft mix: every bus gets a gentle top-end roll-off and a slow
# attack/long release compressor so harsh rough transients are smoothed, plus
# conservative bus trims (-2 to -12 dB) leaving the Master limiter headroom.
BUS_LAYOUT: List[Dict[str, Any]] = [
    {
        "name": "Master",
        "parent": "",
        "volume_db": 0.0,
        "effects": [
            {
                "type": "AudioEffectHardLimiter",
                "params": {"ceiling_db": -1.0, "pre_gain_db": 0.0, "release": 0.1},
            }
        ],
    },
    {
        "name": "Music",
        "parent": "Master",
        "volume_db": -8.0,
        "effects": [
            _lowpass(4500.0),
            _compressor(-24.0, 2.0, 40000.0, 600.0),
        ],
    },
    {
        "name": "UI",
        "parent": "Master",
        "volume_db": -8.0,
        "effects": [
            _lowpass(5200.0),
            _compressor(-22.0, 2.0, 20000.0, 260.0),
        ],
    },
    {
        "name": "Ambient",
        "parent": "Master",
        "volume_db": -12.0,
        "effects": [
            _lowpass(2600.0),
            _compressor(-24.0, 2.0, 120000.0, 700.0),
        ],
    },
    {"name": "Ambient.Beds", "parent": "Ambient", "volume_db": 0.0, "effects": []},
    {"name": "Ambient.Emitters", "parent": "Ambient", "volume_db": 0.0, "effects": []},
    {
        "name": "SFX",
        "parent": "Master",
        "volume_db": -4.0,
        "effects": [
            _lowpass(8500.0),
            _compressor(-20.0, 2.2, 30000.0, 350.0),
        ],
    },
    {
        "name": "SFX.Weapons",
        "parent": "SFX",
        "volume_db": -2.5,
        "effects": [
            _lowpass(6000.0),
            _compressor(-16.0, 2.8, 12000.0, 240.0),
        ],
    },
    {
        "name": "SFX.Explosions",
        "parent": "SFX",
        "volume_db": -3.5,
        "effects": [
            _lowpass(3800.0),
            _compressor(-18.0, 2.5, 35000.0, 450.0),
        ],
    },
    {
        "name": "SFX.Foley",
        "parent": "SFX",
        "volume_db": -4.0,
        "effects": [
            _lowpass(4200.0),
            _compressor(-22.0, 2.0, 22000.0, 280.0),
        ],
    },
    {
        "name": "SFX.Impacts",
        "parent": "SFX",
        "volume_db": -4.5,
        "effects": [
            _lowpass(4800.0),
            _compressor(-22.0, 2.0, 18000.0, 240.0),
        ],
    },
    {
        "name": "SFX.DistantBattle",
        "parent": "SFX",
        "volume_db": -3.0,
        "effects": [
            _lowpass(1100.0),
            _highpass(30.0),
            _compressor(-20.0, 2.0, 60000.0, 650.0),
        ],
    },
    {
        "name": "Occluded",
        "parent": "SFX",
        "volume_db": -12.0,
        "effects": [
            _lowpass(800.0),
        ],
    },
    {"name": "World", "parent": "Master", "volume_db": 0.0, "effects": []},
    {
        "name": "Reverb_Trench",
        "parent": "Master",
        "volume_db": -6.0,
        "effects": [
            _highpass(200.0),
            _lowpass(6500.0),
            {
                "type": "AudioEffectReverb",
                "params": {
                    "room_size": 0.34,
                    "damping": 0.75,
                    "spread": 0.9,
                    "predelay_msec": 20.0,
                    "hipass": 0.25,
                    "dry": 0.0,
                    "wet": 1.0,
                },
            },
        ],
    },
    {
        "name": "Reverb_Dugout",
        "parent": "Master",
        "volume_db": -6.0,
        "effects": [
            _highpass(180.0),
            _lowpass(4200.0),
            {
                "type": "AudioEffectReverb",
                "params": {
                    "room_size": 0.52,
                    "damping": 0.8,
                    "spread": 0.9,
                    "predelay_msec": 28.0,
                    "hipass": 0.2,
                    "dry": 0.0,
                    "wet": 1.0,
                },
            },
        ],
    },
    {
        "name": "Reverb_Ruins",
        "parent": "Master",
        "volume_db": -6.0,
        "effects": [
            _highpass(200.0),
            _lowpass(6000.0),
            {
                "type": "AudioEffectReverb",
                "params": {
                    "room_size": 0.82,
                    "damping": 0.7,
                    "spread": 1.0,
                    "predelay_msec": 18.0,
                    "hipass": 0.2,
                    "dry": 0.0,
                    "wet": 1.0,
                },
            },
        ],
    },
]

# Zone -> reverb send bus + amount, matching Area3D reverb_bus_* setup.
# Wet amounts are intentionally low (playtest-2 soft mix).
ZONE_REVERB: Dict[str, Dict[str, Any]] = {
    "open": {"reverb_bus": "", "amount": 0.0, "bus": "World"},
    "trench": {"reverb_bus": "Reverb_Trench", "amount": 0.22, "bus": "World"},
    "dugout": {"reverb_bus": "Reverb_Dugout", "amount": 0.32, "bus": "World"},
    "ruins": {"reverb_bus": "Reverb_Ruins", "amount": 0.28, "bus": "World"},
}
