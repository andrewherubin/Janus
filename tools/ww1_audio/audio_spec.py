"""Shared spec constants for the WW1 audio foundation (stdlib only)."""

from __future__ import annotations

from typing import Dict, List, Tuple

SCHEMA = "janus-ww1-audio-manifest-v1"
ERA = "ww1"
ASSET_PREFIX = "game/assets/ww1/audio/"
MANIFEST_REL_PATH = "game/assets/ww1/audio/ww1_audio_manifest.json"
MANIFEST_RES_PATH = "res://game/assets/ww1/audio/ww1_audio_manifest.json"
REQUIRED_ZONES = ("open", "trench", "dugout", "ruins")
SAMPLE_RATE_HZ = 48000
BIT_DEPTH = 16
ONE_SHOT_CHANNELS = 1
BED_CHANNELS = 2
BED_MIN_DURATION_S = 60.0
BED_MAX_DURATION_S = 120.0
ONE_SHOT_MIN_DURATION_S = 0.04
ONE_SHOT_MAX_DURATION_S = 15.0
STORAGE_BUDGET_MB = 60.0
P0_STORAGE_TARGET_MB = (25.0, 35.0)
MASTER_TRUE_PEAK_MAX_DBTP = -1.0

ALLOWED_LICENSES: Tuple[str, ...] = ("CC0-1.0", "Public Domain", "PD-US", "Original-CC0")
BANNED_SOURCE_MARKERS: Tuple[str, ...] = (
    "bbc",
    "remarc",
    "sonniss",
    "gameaudiogdc",
    "archive.org",
    "freesound.org/people/deleted_user",
)

# class -> target_lufs, allowed loudness window, and max true peak per spec.
CLASS_TARGETS: Dict[str, Dict[str, float]] = {
    "weapon_close": {"target_lufs": -14.0, "min_lufs": -16.0, "max_lufs": -12.0, "max_true_peak_dbtp": -1.0},
    "weapon_far": {"target_lufs": -20.0, "min_lufs": -22.0, "max_lufs": -17.0, "max_true_peak_dbtp": -1.0},
    "weapon_tail": {"target_lufs": -20.0, "min_lufs": -22.0, "max_lufs": -18.0, "max_true_peak_dbtp": -1.0},
    "explosion_near": {"target_lufs": -12.0, "min_lufs": -14.0, "max_lufs": -10.0, "max_true_peak_dbtp": -1.0},
    "explosion_far": {"target_lufs": -18.0, "min_lufs": -20.0, "max_lufs": -16.0, "max_true_peak_dbtp": -1.0},
    "explosion_tail": {"target_lufs": -20.0, "min_lufs": -22.0, "max_lufs": -18.0, "max_true_peak_dbtp": -1.0},
    "mechanical_foley": {"target_lufs": -20.0, "min_lufs": -24.0, "max_lufs": -18.0, "max_true_peak_dbtp": -1.0},
    "footstep_walk": {"target_lufs": -24.0, "min_lufs": -26.0, "max_lufs": -22.0, "max_true_peak_dbtp": -3.0},
    "footstep_sprint": {"target_lufs": -21.0, "min_lufs": -23.0, "max_lufs": -19.0, "max_true_peak_dbtp": -3.0},
    "footstep_crouch": {"target_lufs": -28.0, "min_lufs": -30.0, "max_lufs": -26.0, "max_true_peak_dbtp": -3.0},
    "impact": {"target_lufs": -22.0, "min_lufs": -24.0, "max_lufs": -20.0, "max_true_peak_dbtp": -1.0},
    "whiz_crack": {"target_lufs": -18.0, "min_lufs": -20.0, "max_lufs": -16.0, "max_true_peak_dbtp": -1.0},
    "ui_foley": {"target_lufs": -26.0, "min_lufs": -28.0, "max_lufs": -24.0, "max_true_peak_dbtp": -3.0},
    "ambience_bed": {"target_lufs": -26.0, "min_lufs": -28.0, "max_lufs": -24.0, "max_true_peak_dbtp": -1.0},
    "detail_emitter": {"target_lufs": -24.0, "min_lufs": -27.0, "max_lufs": -22.0, "max_true_peak_dbtp": -3.0},
}

REQUIRED_BUSES: Tuple[str, ...] = (
    "Master",
    "Music",
    "SFX",
    "SFX.Weapons",
    "SFX.Explosions",
    "SFX.Foley",
    "SFX.Impacts",
    "SFX.DistantBattle",
    "Ambient",
    "Ambient.Beds",
    "Ambient.Emitters",
    "UI",
    "World",
    "Occluded",
    "Reverb_Trench",
    "Reverb_Dugout",
    "Reverb_Ruins",
)

REQUIRED_EVENT_FIELDS: Tuple[str, ...] = (
    "event_id",
    "category",
    "priority",
    "status",
    "bus",
    "layer",
    "kind",
    "variants",
    "bus_volume_db",
    "lufs_target",
    "priority_score",
    "max_distance_m",
    "unit_size_m",
    "occlusion_policy",
    "concurrency_cap",
    "random_pitch_pct",
    "random_volume_db",
    "loop",
)

REQUIRED_ASSET_FIELDS: Tuple[str, ...] = (
    "path",
    "event_id",
    "class",
    "kind",
    "duration_s",
    "bytes",
    "sha256",
    "sample_rate_hz",
    "channels",
    "bit_depth",
    "integrated_lufs",
    "true_peak_dbtp",
    "loudness_target_lufs",
    "loudness_tolerance_lu",
    "layer_role",
    "qa_status",
    "provenance",
)

REQUIRED_PROVENANCE_FIELDS: Tuple[str, ...] = (
    "source_id",
    "source_url",
    "author",
    "license",
    "license_url",
    "original_sha256",
    "original_filename",
    "edit_chain",
)

ALLOWED_LAYER_ROLES: Tuple[str, ...] = (
    "recorded-base",
    "processed-recorded",
    "layered-recorded",
)

ALLOWED_KINDS: Tuple[str, ...] = ("one_shot", "bed")
ALLOWED_PRIORITIES: Tuple[str, ...] = ("P0", "P1", "P2")
ALLOWED_OCCLUSION: Tuple[str, ...] = ("none", "raycast")
PLACEHOLDER_QA: Tuple[str, ...] = ("pending-listening", "approved", "rejected")

MAX_SIZE_BYTES_PER_ONESHOT = 4 * 1024 * 1024
MAX_SIZE_BYTES_PER_BED = 4 * 1024 * 1024
MAX_EVENTS = 400
MAX_ASSETS = 800

# Runtime mix/architecture budgets mirrored from docs/design/ww1_standards.json
VOICES_2D_MAX = 24
VOICES_3D_MAX = 64
BEDS_ACTIVE_MAX = 5
DETAIL_EMITTERS_MAX = 8
CONCURRENT_STREAMS_MAX = 80
OCCLUSION_RAYCASTS_PER_SECOND_MAX = 40
REVERB_ZONES: Tuple[str, ...] = ("Reverb_Trench", "Reverb_Dugout", "Reverb_Ruins")
DISTANCE_TIERS_M: Dict[str, List[float]] = {
    "near_end": [35.0],
    "mid_end": [150.0],
    "far_end": [800.0],
}
