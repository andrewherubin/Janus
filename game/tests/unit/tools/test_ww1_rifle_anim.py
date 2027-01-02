"""Tests for committed WW1 third-person rifle combat animation artifacts."""

from __future__ import annotations

import hashlib
import json
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[4]
ANIM_DIR = REPO_ROOT / "game" / "assets" / "eras" / "ww1" / "animations"
TOOLS_DIR = REPO_ROOT / "tools" / "ww1_anim"
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import build_rifle_combat_manifest as rcm  # noqa: E402


def _manifest() -> dict:
    return json.loads((ANIM_DIR / "rifle_combat_manifest.json").read_text(encoding="utf-8"))


def _sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def test_committed_rifle_combat_files_hashes_and_budget():
    manifest = _manifest()
    assert manifest["schema"] == "janus-ww1-rifle-combat-animation-manifest-v1"
    assert manifest["license"] == "CC0-1.0"
    lib = manifest["library"]
    lib_path = ANIM_DIR / lib["file"]
    assert lib["file"] == "ww1_rifle_combat_library.res"
    assert lib_path.is_file()
    data = lib_path.read_bytes()
    assert len(data) == lib["bytes"]
    assert hashlib.sha256(data).hexdigest() == lib["sha256"]
    assert lib["clip_count"] == len(manifest["clips"]) == 20
    assert len(lib["clip_order"]) == 20
    assert lib["fps"] == 30
    assert lib["max_tracks_per_clip"] == 56 <= 100
    assert lib["tracks_per_clip_limit"] == 100
    assert lib["animation_pack_mb_used"] <= lib["animation_pack_mb_limit"] == 15.0
    assert lib["track_root_path"] == "Armature/Skeleton3D"
    assert lib["weapon_attach_node"] == "WeaponAttach"
    assert len(data) < 5 * 1024 * 1024
    listed = {item["file"] for item in manifest["files"]}
    assert {"ww1_rifle_combat_library.res", "RIFLE_COMBAT_PROVENANCE.md", "RIFLE_COMBAT_LICENSE.txt"} <= listed
    for item in manifest["files"]:
        path = ANIM_DIR / item["file"]
        assert path.is_file(), item["file"]
        assert path.stat().st_size == item["bytes"], item["file"]
        assert _sha256(path) == item["sha256"], item["file"]
    assert "CC0-1.0" in (ANIM_DIR / "RIFLE_COMBAT_LICENSE.txt").read_text(encoding="utf-8")
    assert "cc0" in (ANIM_DIR / "RIFLE_COMBAT_PROVENANCE.md").read_text(encoding="utf-8").lower()
    # Existing 25-clip shared library provenance remains intact beside the new files.
    assert (ANIM_DIR / "ww1_animation_library.res").is_file()
    assert (ANIM_DIR / "manifest.json").is_file()
    committed = [p.name for p in ANIM_DIR.iterdir() if p.is_file()]
    assert not any(name.endswith((".zip", ".fbx", ".glb", ".gltf", ".import", ".uid")) for name in committed), committed


def test_rifle_combat_clip_inventory_variants_and_events():
    manifest = _manifest()
    clips = manifest["clips"]
    groups = manifest["variant_groups"]
    expected = {
        "rifle_aim_idle", "rifle_aim_crouch", "rifle_aim_walk", "rifle_aim_jog",
        "rifle_fire_recoil", "rifle_bolt_cycle", "rifle_reload_smle", "rifle_hit_flinch",
        "rifle_bayonet_thrust", "rifle_death_fall",
        "rifle_aim_idle_g98", "rifle_aim_crouch_g98", "rifle_aim_walk_g98", "rifle_aim_jog_g98",
        "rifle_fire_recoil_g98", "rifle_bolt_cycle_g98", "rifle_reload_g98", "rifle_hit_flinch_g98",
        "rifle_bayonet_thrust_g98", "rifle_death_fall_g98",
    }
    assert set(clips) == expected
    assert manifest["library"]["clip_order"] == [
        "rifle_aim_idle", "rifle_aim_crouch", "rifle_aim_walk", "rifle_aim_jog",
        "rifle_fire_recoil", "rifle_bolt_cycle", "rifle_reload_smle", "rifle_hit_flinch",
        "rifle_bayonet_thrust", "rifle_death_fall",
        "rifle_aim_idle_g98", "rifle_aim_crouch_g98", "rifle_aim_walk_g98", "rifle_aim_jog_g98",
        "rifle_fire_recoil_g98", "rifle_bolt_cycle_g98", "rifle_reload_g98", "rifle_hit_flinch_g98",
        "rifle_bayonet_thrust_g98", "rifle_death_fall_g98",
    ]
    loop_clips = {"rifle_aim_idle", "rifle_aim_crouch", "rifle_aim_walk", "rifle_aim_jog",
                  "rifle_aim_idle_g98", "rifle_aim_crouch_g98", "rifle_aim_walk_g98", "rifle_aim_jog_g98"}
    for name, clip in clips.items():
        assert clip["clip_name"] == name
        assert clip["weapon_id"] in ("smle_no1_mk3", "gewehr_98")
        assert clip["faction"] in ("british", "german")
        assert clip["priority"] in ("P0", "P1")
        assert clip["loop"] is (name in loop_clips)
        assert clip["fps"] == 30
        assert clip["track_count"] == 56
        assert clip["rotation_tracks"] == 53
        assert clip["position_tracks"] == 1
        assert clip["weapon_attach_tracks"] == 2
        assert clip["duration_s"] > 0.2
        assert clip["duration_s"] * 30 > 5
        assert clip["weapon_attach"]["node_path"] == "WeaponAttach"
        assert clip["weapon_attach"]["baked_tracks"] is True
        assert clip["weapon_attach"]["space"] == "character_root_local"
        assert "rotations" not in clip and "positions" not in clip
        assert clip["events"] == sorted(clip["events"], key=lambda e: e["t"])
        for event in clip["events"]:
            assert 0.0 <= event["t"] <= clip["duration_s"] + 1e-6
            assert event["event"]
            assert event["part"] in ("trigger", "muzzle", "bolt", "ejection", "magazine", "clip", "bayonet", "body")
        if name.endswith("_g98"):
            assert clip["weapon_id"] == "gewehr_98" and clip["faction"] == "german"
        else:
            assert clip["weapon_id"] == "smle_no1_mk3" and clip["faction"] == "british"
    assert groups["rifle_reload"] == {"smle_no1_mk3": "rifle_reload_smle", "gewehr_98": "rifle_reload_g98"}
    for group in ("rifle_aim_idle", "rifle_aim_crouch", "rifle_aim_walk", "rifle_aim_jog", "rifle_fire_recoil", "rifle_bolt_cycle", "rifle_hit_flinch", "rifle_bayonet_thrust", "rifle_death_fall"):
        assert set(groups[group]) == {"smle_no1_mk3", "gewehr_98"}
    # Timeline event schedules and part track values.
    bolt_names = ["bolt_cycle_start", "bolt_unlock", "bolt_back", "casing_eject", "bolt_forward", "bolt_lock"]
    for cname in ("rifle_bolt_cycle", "rifle_bolt_cycle_g98"):
        ev = clips[cname]["events"]
        assert [e["event"] for e in ev] == bolt_names
        assert [e["t"] for e in ev] == [0.0, 0.15, 0.36, 0.36, 0.55, 0.72]
        pt = clips[cname]["part_tracks"]
        assert max(pt["bolt_lift_deg"]) == 62.0
        assert max(pt["bolt_travel_m"]) >= 0.084
        assert pt["trigger_pull"] == [0.0] * len(pt["trigger_pull"])
    for cname in ("rifle_fire_recoil", "rifle_fire_recoil_g98"):
        ev = clips[cname]["events"]
        assert [e["event"] for e in ev] == ["trigger_pull", "shot_fired"]
        assert [e["t"] for e in ev] == [0.0, 0.04]
        pt = clips[cname]["part_tracks"]
        assert max(pt["trigger_pull"]) > 0.7
        assert clips[cname]["duration_s"] == 0.4
    smle = clips["rifle_reload_smle"]
    assert smle["duration_s"] == 2.45
    assert [e["event"] for e in smle["events"]] == [
        "reload_start", "bolt_unlock", "bolt_back", "bolt_open", "mag_release", "mag_drop",
        "mag_fetch", "mag_insert", "mag_seated", "bolt_forward", "bolt_lock", "reload_ready",
    ]
    pt = smle["part_tracks"]
    assert max(pt["mag_drop_m"]) == 0.14
    assert sum(1 for v in pt["fresh_magazine_visible"] if v) > 10
    fresh_positions = [p for p, vis in zip(pt["fresh_magazine_pos"], pt["fresh_magazine_visible"]) if vis]
    assert fresh_positions and min(p[1] for p in fresh_positions) < -0.1
    g98 = clips["rifle_reload_g98"]
    assert g98["duration_s"] == 2.62
    g98_names = [e["event"] for e in g98["events"]]
    assert g98_names.count("round_push") == 5
    assert g98_names[0] == "reload_start" and g98_names[-1] == "reload_ready"
    assert "clip_guide" in g98_names and "clip_insert" in g98_names and "clip_eject" in g98_names
    assert sum(1 for v in g98["part_tracks"]["clip_visible"] if v) > 20
    assert max(g98["part_tracks"]["clip_rounds_pushed"]) == 5
    for cname in ("rifle_hit_flinch", "rifle_hit_flinch_g98"):
        assert [e["event"] for e in clips[cname]["events"]] == ["hit", "flinch_peak", "flinch_recover"]
    assert [e["t"] for e in clips["rifle_bayonet_thrust"]["events"]] == [0.0, 0.15, 0.22, 0.45]
    assert "death_start" in [e["event"] for e in clips["rifle_death_fall"]["events"]]


def test_rifle_combat_attach_part_contract_and_provenance():
    manifest = _manifest()
    pc = manifest["part_contract"]
    wa = pc["weapon_attach"]
    assert wa["node_name"] == "WeaponAttach"
    assert wa["baked_mount_rotation_deg"] == [0.0, 90.0, 0.0]
    assert wa["child_weapon_local_rotation_deg"] == [0.0, -90.0, 0.0]
    assert abs(wa["baked_mount_rotation_quat_xyzw"][1] - 0.70710678) < 1e-4
    assert abs(wa["baked_mount_rotation_quat_xyzw"][3] - 0.70710678) < 1e-4
    assert pc["Bolt"]["lift_rest_to_open_deg"] == 62.0
    assert pc["Bolt"]["travel_rest_to_open_m"] == 0.085
    assert pc["Bolt"]["lift_axis"] == [0, 0, 1]
    assert pc["Trigger"]["pull_deg"] == -16.0
    assert pc["Magazine"]["drop_axis"] == [0, -1, 0]
    assert pc["Clip"]["round_count"] == 5
    assert pc["Muzzle"]["socket"] == "muzzle" and pc["Ejection"]["socket"] == "ejection"
    for wid in ("smle_no1_mk3", "gewehr_98"):
        w = manifest["weapons"][wid]
        assert w["glb"].endswith(f"{wid}_lod0.glb")
        assert w["glb_lod1"].endswith(f"{wid}_lod1.glb")
        for part in ("Bolt", "Trigger", "Magazine"):
            assert part in w["parts"]
        for sock in ("muzzle", "ejection", "bolt_handle", "magazine_well", "sight_rear", "sight_front", "right_hand_grip", "left_hand_grip"):
            assert sock in w["sockets"]
    prov = manifest["provenance"]
    assert prov["license"] == "CC0-1.0"
    assert prov["external_sources_downloaded"] == []
    assert prov["lower_body_base_clips"]["rifle_aim_walk"] == "walk_fwd"
    assert prov["lower_body_base_clips"]["rifle_aim_jog"] == "jog_fwd"
    assert prov["lower_body_base_clips"]["rifle_death_fall"] == "death_front"
    for tool in ("author_rifle_combat.gd", "build_rifle_combat_library.gd", "build_rifle_combat_manifest.py"):
        assert (TOOLS_DIR / tool).is_file(), tool
    gaps = " ".join(manifest["clip_inventory_summary"]["honest_gaps"]).lower()
    for needle in ("grenade", "fingers", "prone", "ragdoll"):
        assert needle in gaps, needle
    rig = manifest["target_rig"]
    assert rig["bone_count"] == 53 and rig["finger_bone_count"] == 30 and len(rig["bone_names"]) == 53
    assert rig["authored_pairs"] == {"smle_no1_mk3": "british_rifleman_lod0", "gewehr_98": "german_rifleman_lod0"}
    # Source tools stay stdlib only (no third-party Python deps).
    src = (TOOLS_DIR / "build_rifle_combat_manifest.py").read_text(encoding="utf-8")
    for forbidden in ("import numpy", "import PIL", "requests", "import bpy"):
        assert forbidden not in src


def test_rifle_combat_manifest_builder_is_deterministic(tmp_path):
    clip = {
        "clip_name": "test_clip",
        "weapon_id": "smle_no1_mk3",
        "faction": "british",
        "variant_of": "test_clip",
        "priority": "P0",
        "duration_s": 0.5,
        "loop": False,
        "frame_count": 16,
        "fps": 30,
        "description": "synthetic test clip",
        "base_lower_body_clip": "",
        "events": [{"t": 0.0, "event": "hit", "part": "body", "fx": "", "audio": "", "data": {}}],
        "part_tracks": {"fps": 30, "frame_count": 16, "trigger_pull": [0.0] * 16},
        "stats": {"max_arm_target_error_m": 0.0},
        "sample_times": [0.0, 0.5],
        "rotations": {"pelvis": [[0, 0, 0, 1], [0, 0, 0, 1]]},
        "positions": {"pelvis": [[0, 0, 0], [0, 0, 0]]},
        "weapon_attach": {"positions": [[0, 0, 0], [0, 0, 0]], "quaternions": [[0, 0, 0, 1], [0, 0, 0, 1]]},
    }
    src_doc = {
        "fps": 30,
        "clip_order": ["test_clip"],
        "clips": {"test_clip": clip},
        "rigs": {"british": {"bone_names": ["pelvis"]}},
        "weapons": {"smle_no1_mk3": {"glb": "x.glb", "glb_lod1": "x_lod1.glb", "parts": {}, "sockets": {}}},
    }
    lib = tmp_path / "synthetic.res"
    lib.write_bytes(b"synthetic-animation-library-bytes")
    out_a = tmp_path / "a"
    out_b = tmp_path / "b"
    built_a = rcm.build_manifest(src_doc, lib, out_a)
    built_b = rcm.build_manifest(src_doc, lib, out_b)
    assert built_a == built_b
    assert built_a["library"]["clip_count"] == 1
    assert built_a["variant_groups"] == {"test_clip": {"smle_no1_mk3": "test_clip"}}
    for fname in ("RIFLE_COMBAT_PROVENANCE.md", "RIFLE_COMBAT_LICENSE.txt"):
        assert (out_a / fname).is_file()
    prov_a = (out_a / "RIFLE_COMBAT_PROVENANCE.md").read_bytes()
    prov_b = (out_b / "RIFLE_COMBAT_PROVENANCE.md").read_bytes()
    assert prov_a == prov_b
    assert built_a["files"][0]["bytes"] == lib.stat().st_size
    assert built_a["files"][0]["sha256"] == _sha256(lib)
