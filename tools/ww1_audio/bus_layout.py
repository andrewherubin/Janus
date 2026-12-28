"""Canonical WW1 audio bus graph/effect layout (shared by manifest + probe)."""

from __future__ import annotations

from typing import Any, Dict, List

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
        "volume_db": 0.0,
        "effects": [
            {
                "type": "AudioEffectCompressor",
                "params": {
                    "threshold": -20.0,
                    "ratio": 2.0,
                    "attack_us": 20000.0,
                    "release_ms": 400.0,
                },
            }
        ],
    },
    {
        "name": "UI",
        "parent": "Master",
        "volume_db": 0.0,
        "effects": [
            {
                "type": "AudioEffectCompressor",
                "params": {
                    "threshold": -16.0,
                    "ratio": 2.0,
                    "attack_us": 10000.0,
                    "release_ms": 200.0,
                },
            }
        ],
    },
    {
        "name": "Ambient",
        "parent": "Master",
        "volume_db": 0.0,
        "effects": [
            {
                "type": "AudioEffectCompressor",
                "params": {
                    "threshold": -18.0,
                    "ratio": 2.0,
                    "attack_us": 80000.0,
                    "release_ms": 600.0,
                },
            }
        ],
    },
    {"name": "Ambient.Beds", "parent": "Ambient", "volume_db": 0.0, "effects": []},
    {"name": "Ambient.Emitters", "parent": "Ambient", "volume_db": 0.0, "effects": []},
    {
        "name": "SFX",
        "parent": "Master",
        "volume_db": 0.0,
        "effects": [
            {
                "type": "AudioEffectCompressor",
                "params": {
                    "threshold": -12.0,
                    "ratio": 2.5,
                    "attack_us": 15000.0,
                    "release_ms": 220.0,
                },
            }
        ],
    },
    {
        "name": "SFX.Weapons",
        "parent": "SFX",
        "volume_db": 0.0,
        "effects": [
            {
                "type": "AudioEffectCompressor",
                "params": {
                    "threshold": -10.0,
                    "ratio": 3.0,
                    "attack_us": 5000.0,
                    "release_ms": 120.0,
                },
            }
        ],
    },
    {
        "name": "SFX.Explosions",
        "parent": "SFX",
        "volume_db": 0.0,
        "effects": [
            {
                "type": "AudioEffectCompressor",
                "params": {
                    "threshold": -10.0,
                    "ratio": 2.5,
                    "attack_us": 20000.0,
                    "release_ms": 400.0,
                },
            }
        ],
    },
    {
        "name": "SFX.Foley",
        "parent": "SFX",
        "volume_db": 0.0,
        "effects": [
            {
                "type": "AudioEffectCompressor",
                "params": {
                    "threshold": -16.0,
                    "ratio": 2.0,
                    "attack_us": 12000.0,
                    "release_ms": 180.0,
                },
            }
        ],
    },
    {
        "name": "SFX.Impacts",
        "parent": "SFX",
        "volume_db": 0.0,
        "effects": [
            {
                "type": "AudioEffectCompressor",
                "params": {
                    "threshold": -16.0,
                    "ratio": 1.8,
                    "attack_us": 8000.0,
                    "release_ms": 150.0,
                },
            }
        ],
    },
    {
        "name": "SFX.DistantBattle",
        "parent": "SFX",
        "volume_db": 0.0,
        "effects": [
            {
                "type": "AudioEffectLowPassFilter",
                "params": {"cutoff_hz": 1800.0, "resonance": 0.5},
            },
            {
                "type": "AudioEffectHighPassFilter",
                "params": {"cutoff_hz": 30.0, "resonance": 0.5},
            },
        ],
    },
    {
        "name": "Occluded",
        "parent": "SFX",
        "volume_db": -8.0,
        "effects": [
            {
                "type": "AudioEffectLowPassFilter",
                "params": {"cutoff_hz": 1100.0, "resonance": 0.5},
            }
        ],
    },
    {"name": "World", "parent": "Master", "volume_db": 0.0, "effects": []},
    {
        "name": "Reverb_Trench",
        "parent": "Master",
        "volume_db": 0.0,
        "effects": [
            {
                "type": "AudioEffectHighPassFilter",
                "params": {"cutoff_hz": 200.0, "resonance": 0.5},
            },
            {
                "type": "AudioEffectLowPassFilter",
                "params": {"cutoff_hz": 6500.0, "resonance": 0.5},
            },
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
        "volume_db": 0.0,
        "effects": [
            {
                "type": "AudioEffectHighPassFilter",
                "params": {"cutoff_hz": 180.0, "resonance": 0.5},
            },
            {
                "type": "AudioEffectLowPassFilter",
                "params": {"cutoff_hz": 4200.0, "resonance": 0.5},
            },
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
        "volume_db": 0.0,
        "effects": [
            {
                "type": "AudioEffectHighPassFilter",
                "params": {"cutoff_hz": 200.0, "resonance": 0.5},
            },
            {
                "type": "AudioEffectLowPassFilter",
                "params": {"cutoff_hz": 6000.0, "resonance": 0.5},
            },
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
ZONE_REVERB: Dict[str, Dict[str, Any]] = {
    "open": {"reverb_bus": "", "amount": 0.0, "bus": "World"},
    "trench": {"reverb_bus": "Reverb_Trench", "amount": 0.55, "bus": "World"},
    "dugout": {"reverb_bus": "Reverb_Dugout", "amount": 0.8, "bus": "World"},
    "ruins": {"reverb_bus": "Reverb_Ruins", "amount": 0.7, "bus": "World"},
}
