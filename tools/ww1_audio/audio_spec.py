"""Shared spec constants for the WW1 audio foundation (stdlib only)."""

from __future__ import annotations

from typing import Dict, List, Tuple

SCHEMA = "janus-ww1-audio-manifest-v1"
ERA = "ww1"
ASSET_PREFIX = "game/assets/eras/ww1/audio/"
MANIFEST_REL_PATH = "game/assets/eras/ww1/audio/ww1_audio_manifest.json"
MANIFEST_RES_PATH = "res://game/assets/eras/ww1/audio/ww1_audio_manifest.json"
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

# Playtest-2 soft-mix pass: subtle, muted, minimal mix defaults. Bus trims are
# applied in addition to the user volume settings; event trims/caps damp the
# roughest foley/weapon/impact cues without adding or replacing CC0 assets.
SOFT_MIX_TOP_LEVEL_BUS_TRIMS_DB: Dict[str, float] = {
    "Master": -2.0,
    "Music": -8.0,
    "SFX": -4.0,
    "Ambient": -12.0,
    "UI": -8.0,
}
SOFT_MIX_SUB_BUS_TRIMS_DB: Dict[str, float] = {
    "SFX.Weapons": -2.5,
    "SFX.Explosions": -3.5,
    "SFX.Foley": -4.0,
    "SFX.Impacts": -4.5,
    "SFX.DistantBattle": -3.0,
    "Occluded": -12.0,
}
SOFT_MIX_LOWPASS_HZ: Dict[str, float] = {
    "Music": 4500.0,
    "UI": 5200.0,
    "Ambient": 2600.0,
    "SFX": 8500.0,
    "SFX.Weapons": 6000.0,
    "SFX.Explosions": 3800.0,
    "SFX.Foley": 4200.0,
    "SFX.Impacts": 4800.0,
    "SFX.DistantBattle": 1100.0,
    "Occluded": 800.0,
}
SOFT_MIX_CATEGORY_DEFAULTS: Dict[str, Dict[str, float]] = {
    "weapon_rifle": {"gain_db": -1.5, "random_volume_db": 0.5, "random_pitch_pct": 1.0, "concurrency_cap": 4, "cooldown_ms": 80},
    "weapon_pistol": {"gain_db": -2.0, "random_volume_db": 0.5, "random_pitch_pct": 1.0, "concurrency_cap": 3, "cooldown_ms": 100},
    "weapon_mg": {"gain_db": -2.5, "random_volume_db": 0.5, "random_pitch_pct": 0.8, "concurrency_cap": 4, "cooldown_ms": 80},
    "weapon_melee": {"gain_db": -3.0, "random_volume_db": 0.5, "random_pitch_pct": 1.0, "concurrency_cap": 2, "cooldown_ms": 150},
    "explosion": {"gain_db": -1.5, "random_volume_db": 0.5, "random_pitch_pct": 1.0, "concurrency_cap": 4, "cooldown_ms": 140},
    "artillery": {"gain_db": -3.0, "random_volume_db": 0.5, "random_pitch_pct": 1.2, "concurrency_cap": 3, "cooldown_ms": 250},
    "footstep": {"gain_db": -2.0, "random_volume_db": 0.5, "random_pitch_pct": 1.0, "concurrency_cap": 3, "cooldown_ms": 90},
    "impact": {"gain_db": -3.0, "random_volume_db": 0.5, "random_pitch_pct": 1.0, "concurrency_cap": 3, "cooldown_ms": 90},
    "gear": {"gain_db": -4.0, "random_volume_db": 0.5, "random_pitch_pct": 1.0, "concurrency_cap": 2, "cooldown_ms": 180},
    "mechanical_foley": {"gain_db": -3.0, "random_volume_db": 0.5, "random_pitch_pct": 1.0, "concurrency_cap": 1, "cooldown_ms": 150},
    "ui_foley": {"gain_db": -3.0, "random_volume_db": 0.25, "random_pitch_pct": 0.5, "concurrency_cap": 1, "cooldown_ms": 90},
    "detail_emitter": {"gain_db": -4.0, "random_volume_db": 0.5, "random_pitch_pct": 1.0, "concurrency_cap": 1, "cooldown_ms": 1500},
    "ambience_bed": {"gain_db": -6.0, "random_volume_db": 0.0, "random_pitch_pct": 0.0, "concurrency_cap": 1, "cooldown_ms": 0},
}
SOFT_MIX_EVENT_OVERRIDES: Dict[str, Dict[str, Any]] = {
    "weapon.smle.fire.close": {"gain_db": -1.0},
    "weapon.gew98.fire.close": {"gain_db": -1.0},
    "weapon.pistol.fire.close": {"gain_db": -2.0},
    "weapon.mg.fire.burst": {"gain_db": -2.0},
    "weapon.mg.fire.shot": {"gain_db": -2.5},
    "weapon.smle.fire.tail": {"gain_db": -3.0},
    "weapon.gew98.fire.tail": {"gain_db": -3.0},
    "weapon.mg.tail": {"gain_db": -4.0},
    "weapon.smle.fire.mid": {"gain_db": -2.0},
    "weapon.gew98.fire.mid": {"gain_db": -2.0},
    "weapon.smle.fire.far": {"gain_db": -3.0},
    "weapon.gew98.fire.far": {"gain_db": -3.0},
    "weapon.mg.fire.far": {"gain_db": -3.0},
    "weapon.pistol.fire.far": {"gain_db": -3.0},
    "weapon.smle.bolt.cycle": {"gain_db": -3.0, "cooldown_ms": 200},
    "weapon.gew98.bolt.cycle": {"gain_db": -3.0, "cooldown_ms": 200},
    "weapon.smle.clip.insert": {"gain_db": -3.5, "cooldown_ms": 260},
    "weapon.gew98.clip.insert": {"gain_db": -3.5, "cooldown_ms": 260},
    "weapon.mg.handling.feed": {"gain_db": -3.5, "cooldown_ms": 170},
    "explosion.debris": {"gain_db": -3.5},
    "explosion.grenade.far": {"gain_db": -3.5, "bus": "SFX.DistantBattle"},
    "artillery.gun.near": {"gain_db": -5.0},
    "artillery.distant.boom": {"gain_db": -4.0, "cooldown_ms": 300},
    "impact.whiz.crack": {"gain_db": -2.5},
    "impact.metal": {"gain_db": -4.0},
    "impact.ricochet": {"gain_db": -3.5},
}


def soft_mix_event(event: Dict[str, Any]) -> Dict[str, Any]:
    """Apply the canonical soft-mix trims/caps/cooldowns to one event dict."""
    event_id = str(event.get("event_id", ""))
    category = str(event.get("category", ""))
    policy: Dict[str, float] = dict(SOFT_MIX_CATEGORY_DEFAULTS.get(category, {}))
    if event_id in SOFT_MIX_EVENT_OVERRIDES:
        policy.update(SOFT_MIX_EVENT_OVERRIDES[event_id])
    if "gain_db" in policy:
        event["bus_volume_db"] = round(float(policy["gain_db"]), 2)
    if "bus" in policy:
        event["bus"] = str(policy["bus"])
    if "random_volume_db" in policy:
        event["random_volume_db"] = round(float(policy["random_volume_db"]), 2)
    if "random_pitch_pct" in policy:
        event["random_pitch_pct"] = round(float(policy["random_pitch_pct"]), 2)
    if "concurrency_cap" in policy:
        cap = max(1, int(policy["concurrency_cap"]))
        if "concurrency_cap" in event:
            cap = min(cap, int(event.get("concurrency_cap", cap)))
        event["concurrency_cap"] = cap
    cooldown = int(policy.get("cooldown_ms", 0))
    if cooldown > 0:
        event["cooldown_ms"] = cooldown
    return event
