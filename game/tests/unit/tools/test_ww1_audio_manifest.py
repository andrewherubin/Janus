"""Tests for the WW1 audio foundation manifest, validator and sources lock."""

from __future__ import annotations

import array
import copy
import hashlib
import json
import math
import random
import struct
import subprocess
import sys
import wave
from pathlib import Path

import pytest

REPO_ROOT = Path(__file__).resolve().parents[4]
TOOLS_DIR = REPO_ROOT / "tools"
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

from ww1_audio import audio_spec as spec  # noqa: E402
from ww1_audio import bus_layout as buses  # noqa: E402
from ww1_audio import validate_audio_manifest as validator  # noqa: E402

MANIFEST_REL = Path(spec.MANIFEST_REL_PATH)
SOURCES_REL = Path("tools/ww1_audio/sources.json")


def _write_wav(path: Path, *, rate: int = 48000, channels: int = 1, seconds: float = 0.3, tone: bool = False) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    frames = int(rate * seconds)
    rng = random.Random(1234)
    samples: list[int] = []
    for i in range(frames):
        if tone:
            value = 0.5 * math.sin(2.0 * math.pi * 440.0 * i / rate)
        else:
            t = i / float(rate)
            env = math.exp(-t * 9.0)
            value = env * (rng.uniform(-1.0, 1.0) * 0.75 + 0.1 * math.sin(2.0 * math.pi * 140.0 * t))
        for _ in range(channels):
            samples.append(int(max(-1.0, min(1.0, value)) * 32767))
    data = array.array("h", samples)
    with wave.open(str(path), "wb") as writer:
        writer.setnchannels(channels)
        writer.setsampwidth(2)
        writer.setframerate(rate)
        writer.writeframes(data.tobytes())


def _ogg_pages(seconds: float, channels: int = 2, rate: int = 48000) -> bytes:
    ident = b"\x01vorbis" + struct.pack("<I", 0) + bytes([channels]) + struct.pack("<I", rate)
    ident += struct.pack("<iii", 0, 0, 0) + b"\xb8\x01"

    def page(granule: int, seq: int, payload: bytes) -> bytes:
        segments = [len(payload)]
        header = b"OggS" + bytes([0]) + bytes([0]) + struct.pack("<q", granule)
        header += struct.pack("<I", 1) + struct.pack("<I", seq) + struct.pack("<I", 0)
        header += bytes([len(segments)]) + bytes(segments)
        return header + payload

    return page(0, 0, ident) + page(int(round(seconds * rate)), 1, b"\x00" * 16)


def _write_ogg(path: Path, seconds: float, channels: int = 2, rate: int = 48000) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(_ogg_pages(seconds, channels, rate))


def _provenance() -> dict:
    return {
        "source_id": "fs_test",
        "source_url": "https://freesound.org/people/tester/sounds/123/",
        "author": "tester",
        "license": "CC0-1.0",
        "license_url": "http://creativecommons.org/publicdomain/zero/1.0/",
        "original_sha256": "a" * 64,
        "original_filename": "fs_123.mp3",
        "edit_chain": ["trim", "normalize", "encode"],
    }


def _asset_record(repo: Path, rel: str, kind: str, class_name: str) -> dict:
    target = spec.CLASS_TARGETS[class_name]
    path = repo / rel
    return {
        "path": rel,
        "event_id": "footstep.mud.walk" if kind == "one_shot" else "ambience.rain",
        "class": class_name,
        "kind": kind,
        "duration_s": 0.3 if kind == "one_shot" else 65.0,
        "bytes": path.stat().st_size,
        "sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
        "sample_rate_hz": 48000,
        "channels": 1 if kind == "one_shot" else 2,
        "bit_depth": 16,
        "integrated_lufs": float(target["target_lufs"]),
        "true_peak_dbtp": -6.0,
        "loudness_target_lufs": float(target["target_lufs"]),
        "loudness_tolerance_lu": 2.0,
        "layer_role": "processed-recorded",
        "qa_status": "pending-listening",
        "provenance": [_provenance()],
    }


def _build_fixture(tmp_path: Path) -> tuple[Path, Path, dict]:
    repo = tmp_path / "repo"
    wav_rel = f"{spec.ASSET_PREFIX}footsteps/test.wav"
    ogg_rel = f"{spec.ASSET_PREFIX}ambience/test.ogg"
    _write_wav(repo / wav_rel)
    _write_ogg(repo / ogg_rel, 65.0)
    buses_list = [{"name": name, "parent": "Master", "volume_db": 0.0, "effects": []} for name in spec.REQUIRED_BUSES]
    manifest = {
        "schema": spec.SCHEMA,
        "era": spec.ERA,
        "format": {
            "sample_rate_hz": 48000,
            "bit_depth": 16,
            "one_shot_channels": 1,
            "bed_channels": 2,
            "bed_codec": "ogg-vorbis",
        },
        "budgets": {
            "storage_budget_mb": 60.0,
            "master_true_peak_dbtp_max": -1.0,
            "synthetic_sine_tones_allowed": False,
        },
        "buses": buses_list,
        "zones": copy.deepcopy(buses.ZONE_REVERB),
        "class_targets": copy.deepcopy(spec.CLASS_TARGETS),
        "events": [
            {
                "event_id": "footstep.mud.walk",
                "category": "footstep",
                "priority": "P0",
                "status": "sourced",
                "bus": "SFX.Foley",
                "layer": "surface_walk",
                "kind": "one_shot",
                "variants": [wav_rel],
                "bus_volume_db": 0.0,
                "lufs_target": -24.0,
                "priority_score": 40.0,
                "max_distance_m": 35.0,
                "unit_size_m": 1.8,
                "occlusion_policy": "raycast",
                "concurrency_cap": 6,
                "random_pitch_pct": 2.0,
                "random_volume_db": 1.0,
                "loop": False,
            },
            {
                "event_id": "ambience.rain",
                "category": "ambience_bed",
                "priority": "P0",
                "status": "sourced",
                "bus": "Ambient.Beds",
                "layer": "bed",
                "kind": "bed",
                "variants": [ogg_rel],
                "bus_volume_db": 0.0,
                "lufs_target": -26.0,
                "priority_score": 20.0,
                "max_distance_m": 0.0,
                "unit_size_m": 0.0,
                "occlusion_policy": "none",
                "concurrency_cap": 1,
                "random_pitch_pct": 0.0,
                "random_volume_db": 0.0,
                "loop": True,
            },
        ],
        "assets": {
            wav_rel: _asset_record(repo, wav_rel, "one_shot", "footstep_walk"),
            ogg_rel: _asset_record(repo, ogg_rel, "bed", "ambience_bed"),
        },
    }
    manifest_path = repo / spec.MANIFEST_REL_PATH
    manifest_path.parent.mkdir(parents=True, exist_ok=True)
    manifest_path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    return repo, manifest_path, manifest


def _rewrite(manifest_path: Path, manifest: dict) -> None:
    manifest_path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")


def test_committed_manifest_buses_and_events_match_soft_mix_policy():
    manifest = json.loads((REPO_ROOT / MANIFEST_REL).read_text(encoding="utf-8"))
    assert manifest["buses"] == buses.BUS_LAYOUT
    assert manifest["zones"] == buses.ZONE_REVERB
    for bus in manifest["buses"]:
        assert bus["volume_db"] <= 0.0
        if bus["name"] in ("Music", "UI", "Ambient", "SFX"):
            assert bus["volume_db"] <= -4.0
        elif bus["name"] == "Master":
            assert bus["volume_db"] == 0.0
        if bus["name"] in spec.SOFT_MIX_LOWPASS_HZ:
            effect_types = [effect["type"] for effect in bus["effects"]]
            assert "AudioEffectLowPassFilter" in effect_types, bus["name"]
    mix = manifest["events"]
    assert len(mix) == 65
    max_volume_by_category = {
        "weapon_rifle": -1.0,
        "weapon_pistol": -1.0,
        "weapon_mg": -1.0,
        "footstep": -2.0,
        "weapon_melee": -3.0,
        "mechanical_foley": -3.0,
        "gear": -4.0,
        "impact": -2.5,
        "explosion": -1.5,
        "artillery": -3.0,
        "ui_foley": -3.0,
        "detail_emitter": -4.0,
        "ambience_bed": -6.0,
    }
    for event in manifest["events"]:
        category = event["category"]
        assert event["bus_volume_db"] <= max_volume_by_category[category] + 0.001, event["event_id"]
        assert abs(event["random_volume_db"]) <= 0.5
        assert abs(event["random_pitch_pct"]) <= 1.2
        if event["kind"] == "one_shot":
            assert event["cooldown_ms"] > 0
        expected = spec.soft_mix_event(copy.deepcopy(event))
        assert expected["bus_volume_db"] == event["bus_volume_db"]
        assert expected["random_volume_db"] == event["random_volume_db"]
        assert expected["random_pitch_pct"] == event["random_pitch_pct"]
        assert expected["concurrency_cap"] == event["concurrency_cap"]
        if event["kind"] == "one_shot":
            assert expected["cooldown_ms"] == event["cooldown_ms"]
    standards = json.loads((REPO_ROOT / "docs/design/ww1_standards.json").read_text(encoding="utf-8"))
    standard_mix = standards["audio"]["mix_profile"]
    for name, key in (("Master", "master_trim_db"), ("Music", "music_trim_db"), ("SFX", "sfx_trim_db"), ("Ambient", "ambient_trim_db"), ("UI", "ui_trim_db")):
        assert standard_mix[key] == spec.SOFT_MIX_TOP_LEVEL_BUS_TRIMS_DB[name]
    assert standard_mix["bus_trims_db"] == spec.SOFT_MIX_SUB_BUS_TRIMS_DB
    assert standard_mix["lowpass_hz"] == spec.SOFT_MIX_LOWPASS_HZ
    assert standard_mix["trench_constant_beds"] == 2
    assert standard_mix["trench_detail_emitters"] == 2


def test_soft_mix_event_helper_handles_missing_fields_and_unknown_category():
    minimal = {"event_id": "x.custom", "category": "custom", "kind": "one_shot"}
    result = spec.soft_mix_event(dict(minimal))
    assert "bus_volume_db" not in result
    assert "cooldown_ms" not in result
    capped = spec.soft_mix_event({"event_id": "footstep.mud.walk", "category": "footstep", "kind": "one_shot", "concurrency_cap": 9})
    assert capped["concurrency_cap"] == 3
    lower = spec.soft_mix_event({"event_id": "footstep.mud.walk", "category": "footstep", "kind": "one_shot", "concurrency_cap": 2})
    assert lower["concurrency_cap"] == 2
    assert spec.soft_mix_event(dict(lower)) == lower
    bed = spec.soft_mix_event({"event_id": "ambience.rain", "category": "ambience_bed", "kind": "bed"})
    assert bed["bus_volume_db"] == -6.0
    assert "cooldown_ms" not in bed
    far = spec.soft_mix_event({"event_id": "explosion.grenade.far", "category": "explosion", "bus": "SFX.Explosions"})
    assert far["bus"] == "SFX.DistantBattle"
    assert far["bus_volume_db"] == -3.5


def test_committed_manifest_validates_with_expected_p0_coverage():
    result = validator.validate_manifest(REPO_ROOT, REPO_ROOT / MANIFEST_REL)
    assert result["ok"], result["errors"]
    summary = result["summary"]
    assert summary["schema"] == spec.SCHEMA
    assert summary["beds"] == 8
    assert summary["one_shots"] >= 150
    assert summary["total_mb"] <= spec.STORAGE_BUDGET_MB
    assert summary["licenses"] == {"CC0-1.0": summary["licenses"]["CC0-1.0"]}
    manifest = json.loads((REPO_ROOT / MANIFEST_REL).read_text(encoding="utf-8"))
    events = {event["event_id"]: event for event in manifest["events"]}
    categories = {event["category"] for event in manifest["events"]}
    for category in [
        "weapon_rifle",
        "weapon_pistol",
        "weapon_mg",
        "weapon_melee",
        "explosion",
        "artillery",
        "footstep",
        "impact",
        "ambience_bed",
        "detail_emitter",
        "ui_foley",
        "mechanical_foley",
        "gear",
    ]:
        assert category in categories, category
    for surface in ["mud", "duckboard", "gravel", "rubble", "water"]:
        event = events[f"footstep.{surface}.walk"]
        assert len(event["variants"]) >= 4
        assert event["lufs_target"] == -24.0
    assert len(events["weapon.smle.fire.close"]["variants"]) >= 5
    assert len(events["weapon.gew98.fire.close"]["variants"]) >= 5
    assert len(events["explosion.grenade.near"]["variants"]) >= 5
    assert len(events["explosion.grenade.far"]["variants"]) >= 4
    assert len(events["impact.whiz.crack"]["variants"]) >= 4
    for event in manifest["events"]:
        if event["kind"] == "bed":
            assert event["bus"] == "Ambient.Beds"
            assert event["loop"] is True
            assert len(event["variants"]) == 1
            assert event["variants"][0].endswith(".ogg")
    assert manifest["budgets"]["synthetic_sine_tones_allowed"] is False
    for asset in manifest["assets"].values():
        assert asset["qa_status"] == "pending-listening"
        assert asset["provenance"][0]["license"] == "CC0-1.0"
        assert asset["provenance"][0]["license_cc0_verified"] is True


def test_manifest_has_single_canonical_game_asset_path():
    assert MANIFEST_REL == Path(spec.MANIFEST_REL_PATH)
    assert spec.MANIFEST_REL_PATH == "game/assets/eras/ww1/audio/ww1_audio_manifest.json"
    assert spec.MANIFEST_RES_PATH == "res://" + spec.MANIFEST_REL_PATH
    assert (REPO_ROOT / MANIFEST_REL).is_file()
    assert not (REPO_ROOT / "tools/ww1_audio/audio_manifest.json").exists()
    assert validator.DEFAULT_MANIFEST == REPO_ROOT / spec.MANIFEST_REL_PATH
    manifest = json.loads((REPO_ROOT / MANIFEST_REL).read_text(encoding="utf-8"))
    assert manifest["zones"] == buses.ZONE_REVERB


def test_sources_lock_is_verified_cc0_only():
    sources = json.loads((REPO_ROOT / SOURCES_REL).read_text(encoding="utf-8"))
    assert len(sources) >= 80
    ids = set()
    for entry in sources:
        assert entry["source_id"] not in ids
        ids.add(entry["source_id"])
        assert entry["license"] == "CC0-1.0"
        assert entry["license_cc0_verified"] is True
        assert entry["page_url"].startswith("https://freesound.org/people/")
        assert "publicdomain/zero/1.0" in entry["license_url"]
        assert entry["preview_format"] == "mp3_hq"
        assert len(entry["original_sha256"]) == 64
        lowered = (entry["page_url"] + " " + entry["uploader"]).lower()
        for banned in ["bbc", "remarc", "sonniss", "deleted_user"]:
            assert banned not in lowered
    manifest = json.loads((REPO_ROOT / MANIFEST_REL).read_text(encoding="utf-8"))
    used = set()
    for asset in manifest["assets"].values():
        for prov in asset["provenance"]:
            used.add(prov["source_id"])
    assert used.issubset(ids)


def test_validator_accepts_minimal_fixture(tmp_path):
    repo, manifest_path, _ = _build_fixture(tmp_path)
    result = validator.validate_manifest(repo, manifest_path)
    assert result["ok"], result["errors"]
    assert result["summary"]["beds"] == 1
    assert result["summary"]["one_shots"] == 1


def test_validator_rejects_wrong_format_missing_file_and_unmanifested(tmp_path):
    repo, manifest_path, manifest = _build_fixture(tmp_path)
    rel = f"{spec.ASSET_PREFIX}footsteps/test.wav"
    _write_wav(repo / rel, rate=44100)
    manifest["assets"][rel]["bytes"] = (repo / rel).stat().st_size
    manifest["assets"][rel]["sha256"] = hashlib.sha256((repo / rel).read_bytes()).hexdigest()
    _rewrite(manifest_path, manifest)
    result = validator.validate_manifest(repo, manifest_path)
    assert not result["ok"]
    assert any("sample rate" in error or "header sample rate" in error for error in result["errors"])

    repo2, manifest_path2, manifest2 = _build_fixture(tmp_path / "second")
    rel2 = f"{spec.ASSET_PREFIX}footsteps/test.wav"
    (repo2 / rel2).unlink()
    _rewrite(manifest_path2, manifest2)
    result2 = validator.validate_manifest(repo2, manifest_path2)
    assert not result2["ok"]
    assert any("missing file" in error for error in result2["errors"])

    repo3, manifest_path3, manifest3 = _build_fixture(tmp_path / "third")
    stray = repo3 / spec.ASSET_PREFIX / "stray.wav"
    stray.parent.mkdir(parents=True, exist_ok=True)
    _write_wav(stray)
    _rewrite(manifest_path3, manifest3)
    result3 = validator.validate_manifest(repo3, manifest_path3)
    assert not result3["ok"]
    assert any("unmanifested" in error for error in result3["errors"])


def test_validator_rejects_bad_license_banned_source_and_synthetic_tone(tmp_path):
    repo, manifest_path, manifest = _build_fixture(tmp_path)
    rel = f"{spec.ASSET_PREFIX}footsteps/test.wav"
    bad = copy.deepcopy(manifest)
    bad["assets"][rel]["provenance"][0]["license"] = "CC-BY-4.0"
    _rewrite(manifest_path, bad)
    result = validator.validate_manifest(repo, manifest_path)
    assert not result["ok"]
    assert any("disallowed license" in error for error in result["errors"])

    banned = copy.deepcopy(manifest)
    banned["assets"][rel]["provenance"][0]["source_url"] = "https://example.org/bbc-remarc/test"
    _rewrite(manifest_path, banned)
    result = validator.validate_manifest(repo, manifest_path)
    assert not result["ok"]
    assert any("banned source" in error for error in result["errors"])

    _write_wav(repo / rel, tone=True)
    tone_manifest = copy.deepcopy(manifest)
    tone_manifest["assets"][rel]["bytes"] = (repo / rel).stat().st_size
    tone_manifest["assets"][rel]["sha256"] = hashlib.sha256((repo / rel).read_bytes()).hexdigest()
    _rewrite(manifest_path, tone_manifest)
    result = validator.validate_manifest(repo, manifest_path)
    assert not result["ok"]
    assert any("synthetic pure-tone" in error for error in result["errors"])


def test_validator_rejects_loudness_true_peak_and_bed_length(tmp_path):
    repo, manifest_path, manifest = _build_fixture(tmp_path)
    rel = f"{spec.ASSET_PREFIX}footsteps/test.wav"
    loud = copy.deepcopy(manifest)
    loud["assets"][rel]["integrated_lufs"] = -10.0
    _rewrite(manifest_path, loud)
    result = validator.validate_manifest(repo, manifest_path)
    assert not result["ok"]
    assert any("outside class window" in error for error in result["errors"])

    peak = copy.deepcopy(manifest)
    peak["assets"][rel]["true_peak_dbtp"] = -0.2
    _rewrite(manifest_path, peak)
    result = validator.validate_manifest(repo, manifest_path)
    assert not result["ok"]
    assert any("above -1 dBTP" in error for error in result["errors"])

    ogg_rel = f"{spec.ASSET_PREFIX}ambience/test.ogg"
    _write_ogg(repo / ogg_rel, 30.0)
    short = copy.deepcopy(manifest)
    short["assets"][ogg_rel]["bytes"] = (repo / ogg_rel).stat().st_size
    short["assets"][ogg_rel]["sha256"] = hashlib.sha256((repo / ogg_rel).read_bytes()).hexdigest()
    short["assets"][ogg_rel]["duration_s"] = 30.0
    _rewrite(manifest_path, short)
    result = validator.validate_manifest(repo, manifest_path)
    assert not result["ok"]
    assert any("outside 60-120s" in error for error in result["errors"])


def test_validator_rejects_bad_zones_and_manifest_cannot_be_unmanifested(tmp_path):
    repo, manifest_path, manifest = _build_fixture(tmp_path)
    result = validator.validate_manifest(repo, manifest_path)
    assert result["ok"], result["errors"]

    bad = copy.deepcopy(manifest)
    bad["zones"]["trench"]["reverb_bus"] = "Reverb_Missing"
    _rewrite(manifest_path, bad)
    result = validator.validate_manifest(repo, manifest_path)
    assert not result["ok"]
    assert any("unknown reverb bus" in error for error in result["errors"])

    missing = copy.deepcopy(manifest)
    del missing["zones"]["dugout"]
    _rewrite(manifest_path, missing)
    result = validator.validate_manifest(repo, manifest_path)
    assert not result["ok"]
    assert any("missing required zone" in error for error in result["errors"])

    bad_event = copy.deepcopy(manifest)
    bad_event["events"][0]["layer"] = ""
    bad_event["events"][0]["category"] = ""
    _rewrite(manifest_path, bad_event)
    result = validator.validate_manifest(repo, manifest_path)
    assert not result["ok"]
    assert any("category must be a non-empty string" in error for error in result["errors"])
    assert any("layer must be a non-empty string" in error for error in result["errors"])


def test_validator_cli_passes_on_repo():
    completed = subprocess.run(
        [sys.executable, str(REPO_ROOT / "tools/ww1_audio/validate_audio_manifest.py")],
        cwd=str(REPO_ROOT),
        capture_output=True,
        text=True,
        check=False,
    )
    assert completed.returncode == 0, completed.stdout + completed.stderr
    assert "PASS ww1 audio manifest" in completed.stdout
