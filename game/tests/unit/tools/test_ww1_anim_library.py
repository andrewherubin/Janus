"""Tests for the WW1 CC0 animation library artifacts and retarget math."""

from __future__ import annotations

import hashlib
import json
import math
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[4]
ANIM_DIR = REPO_ROOT / "game" / "assets" / "eras" / "ww1" / "animations"
TOOLS_DIR = REPO_ROOT / "tools" / "ww1_anim"
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import build_manifest as bm  # noqa: E402
import fetch_cc0_sources as fetch  # noqa: E402
import retarget_ual as rt  # noqa: E402


def _manifest() -> dict:
    return json.loads((ANIM_DIR / "manifest.json").read_text(encoding="utf-8"))


def _sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def test_committed_animation_files_and_hashes_match_manifest():
    manifest = _manifest()
    assert manifest["schema"] == "janus-ww1-animation-library-v1"
    assert manifest["license"] == "CC0-1.0"
    library = ANIM_DIR / manifest["library"]["file"]
    assert library.is_file()
    data = library.read_bytes()
    assert len(data) == manifest["library"]["bytes"]
    assert hashlib.sha256(data).hexdigest() == manifest["library"]["sha256"]
    assert manifest["library"]["clip_count"] == len(manifest["clips"]) == 25
    assert manifest["library"]["max_tracks_per_clip"] <= 100
    assert len(data) / (1024 * 1024) <= 15.0
    listed = {item["file"] for item in manifest["files"]}
    assert {"ww1_animation_library.res", "LICENSE.txt", "PROVENANCE.md"} <= listed
    for item in manifest["files"]:
        path = ANIM_DIR / item["file"]
        assert path.is_file(), item["file"]
        assert path.stat().st_size == item["bytes"], item["file"]
        assert _sha256(path) == item["sha256"], item["file"]
    assert (ANIM_DIR / "PROVENANCE.md").read_text(encoding="utf-8").count("CC0-1.0") >= 2
    assert "CC0 1.0 Universal" in (ANIM_DIR / "LICENSE.txt").read_text(encoding="utf-8")


def test_manifest_sources_licenses_and_raw_commit_policy():
    manifest = _manifest()
    specs = fetch.PACKS
    for key in ("ual1", "ual2"):
        src = manifest["sources"][key]
        spec = specs[key]
        assert src["license"] == "CC0-1.0"
        assert src["author"] == "Quaternius"
        assert src["archive_sha256"] == spec.expected_sha256
        assert src["archive_bytes"] == spec.expected_bytes
        assert src["download_page"] == spec.page_url
        assert src["raw_committed"] is False
        assert src["source_glb_sha256"] and len(src["source_glb_sha256"]) == 64
        assert src["source_clip_count"] == 43
        assert len(manifest["source_clip_inventory_standard_free"][key]) == 43
    assert len(specs["ual1"].expected_sha256) == 64
    assert specs["ual1"].archive_name.endswith("[Standard].zip")
    assert specs["ual2"].archive_name.endswith("[Standard].zip")
    # The committed tree must not contain raw source archives / GLBs.
    committed = [p.name for p in ANIM_DIR.rglob("*") if p.is_file()]
    assert not any(name.endswith((".zip", ".fbx", ".glb", ".gltf")) for name in committed), committed
    assert not any(name.endswith(".zip") for name in committed)


def test_manifest_clip_metadata_is_consistent_and_honest():
    manifest = _manifest()
    clips = manifest["clips"]
    required = {
        "idle_unarmed", "walk_fwd", "jog_fwd", "sprint_fwd", "crouch_idle", "crouch_walk_fwd",
        "aim_pistol", "shoot_pistol", "reload_pistol", "death_front", "hit_chest", "hit_head",
        "climb_up_1m", "overhand_throw", "jump_start", "jump_air", "jump_land", "melee_hook",
    }
    assert required <= set(clips)
    assert manifest["library"]["clip_order"] == [spec.name for spec in rt.CLIP_SPECS]
    for name, clip in clips.items():
        assert clip["source_pack"] in ("ual1", "ual2")
        assert clip["source_license"] == "CC0-1.0"
        assert clip["source_clip"] in {c["name"] for c in manifest["source_clip_inventory_standard_free"][clip["source_pack"]]}
        assert clip["track_count"] == clip["rotation_tracks"] + clip["position_tracks"] == 54
        assert clip["rotation_tracks"] == 53 and clip["position_tracks"] == 1
        assert clip["fps"] == 30
        assert clip["loop_mode"] == (1 if clip["loop"] else 0)
        assert clip["duration_s"] > 0.1
        assert clip["track_root_path"] == "Armature/Skeleton3D"
        assert abs(clip["duration_s"] * 30 - round(clip["duration_s"] * 30)) < 1e-4
    assert clips["aim_pistol"]["source_clip"] == "Pistol_Aim_Neutral"
    assert clips["shoot_pistol"]["source_clip"] == "Pistol_Shoot"
    assert clips["reload_pistol"]["source_clip"] == "Pistol_Reload"
    assert clips["climb_up_1m"]["source_pack"] == "ual2"
    gaps = " ".join(manifest["clip_inventory_summary"]["honest_gaps"]).lower()
    assert "two-handed rifle" in gaps and "strafe" in gaps and "prone" in gaps
    missing = manifest["missing_clips_not_in_free_standard"]
    assert any("rifle_bolt_cycle" in item for item in missing["not_in_free_ual_standard"])
    assert any("strafe_left_right" in item for item in missing["not_in_free_ual_standard"])
    evaluated = {item["source"] for item in manifest["evaluated_sources_not_committed"]}
    assert any("CMU" in name for name in evaluated)
    assert any("Mixamo" in name for name in evaluated)
    assert not manifest["retarget"]["root_motion"].startswith("root-motion")


def test_quaternion_and_alignment_math():
    assert rt.qmul(rt.IDENTITY, rt.IDENTITY) == rt.IDENTITY
    q = rt.qnorm((0.1, -0.2, 0.3, 0.9))
    v = rt.qrot(rt.qmul(rt.IDENTITY, q), (0.0, 1.0, 0.0))
    assert abs(sum(x * x for x in v) - 1.0) < 1e-6
    # qrot with q should equal direct vector rotation formula via conjugate.
    v2 = rt.qrot(rt.qmul(q, rt.IDENTITY), (0.0, 1.0, 0.0))
    assert max(abs(a - b) for a, b in zip(v, v2)) < 1e-9
    qc = rt.qconj(q)
    prod = rt.qmul(q, qc)
    assert all(abs(a - b) < 1e-9 for a, b in zip(prod, rt.IDENTITY))
    # shortest arc maps a onto b, including 180 degree opposite.
    for a, b in [((0, 1, 0), (1, 0, 0)), ((0, 1, 0), (0, 0, -1)), ((1, 0, 0), (-1, 0, 0))]:
        align = rt.shortest_arc(a, b)
        out = rt.qrot(align, a)
        assert max(abs(x - y) for x, y in zip(out, b)) < 1e-6, (a, b, out)
    # slerp endpoints and midpoint unit length.
    qa = rt.qnorm((0.0, 0.0, 0.0, 1.0))
    qb = rt.qaxis_angle((0.0, 1.0, 0.0), math.pi / 2)
    mid = rt.qslerp(qa, qb, 0.5)
    assert abs(sum(x * x for x in mid) - 1.0) < 1e-9
    assert abs(rt.qrot(mid, (1.0, 0.0, 0.0))[2] + math.sqrt(0.5)) < 1e-6
    # glm euler helper is normalized.
    e = rt.q_from_gltf_xyz_euler((10.0, 20.0, 30.0))
    assert abs(sum(x * x for x in e) - 1.0) < 1e-9
    assert abs(sum(x * x for x in rt.qaxis_angle((0.0, 0.0, 1.0), 0.3)) - 1.0) < 1e-9


def test_retarget_specs_are_well_formed():
    names = [spec.name for spec in rt.CLIP_SPECS]
    assert len(names) == len(set(names)) == 25
    for spec in rt.CLIP_SPECS:
        assert spec.pack in ("ual1", "ual2")
        assert spec.priority in ("P0", "P1", "P2")
        assert spec.category in ("idle", "locomotion", "traversal", "combat", "reaction", "utility")
        assert spec.tags and spec.description
    # Locomotion must be in-place and grounded; airborne/traversal clips must not be ground-clamped.
    by_name = {spec.name: spec for spec in rt.CLIP_SPECS}
    for name in ("idle_unarmed", "walk_fwd", "jog_fwd", "sprint_fwd", "crouch_idle", "crouch_walk_fwd"):
        assert by_name[name].loop is True
        assert by_name[name].ground_align is True
    for name in ("jump_start", "jump_air", "jump_land", "climb_up_1m", "death_front"):
        assert by_name[name].ground_align is False
    assert len(rt.EXPECTED_TARGET_BONES) == 53
    assert sum(1 for b in rt.EXPECTED_TARGET_BONES if rt.is_finger_bone(b)) == 30
    assert rt.SOURCE_ALIASES == {"Root": "root", "head": "Head"}


def test_manifest_builder_is_deterministic_on_fixture(tmp_path):
    manifest = _manifest()
    library = ANIM_DIR / manifest["library"]["file"]
    # Build the manifest from the committed provenance metadata and verify the deterministic fields.
    sources = {}
    for key in ("ual1", "ual2"):
        src = manifest["sources"][key]
        sources[key] = {
            "sha256": src["source_glb_sha256"],
            "generator": src["source_glb_generator"],
            "joint_count": src["source_joint_count"],
            "clip_count": src["source_clip_count"],
            "clips": [
                {"name": item["name"], "duration": item["duration_s"]}
                for item in manifest["source_clip_inventory_standard_free"][key]
            ],
        }
    # Minimal retarget doc sufficient for build_manifest; use manifest clip metadata to reconstruct clip records.
    clips = {}
    for name in manifest["library"]["clip_order"]:
        c = manifest["clips"][name]
        clips[name] = {
            "source_pack": c["source_pack"], "source_clip": c["source_clip"], "source_file": c["source_file"],
            "source_sha256": c["source_sha256"], "source_clip_duration": c["source_clip_duration_s"],
            "duration": c["duration_s"], "fps": c["fps"], "frame_count": c["frame_count"],
            "loop": c["loop"], "loop_mode": c["loop_mode"], "category": c["category"],
            "priority": c["priority"], "tags": c["tags"], "description": c["description"],
            "finger_tracks": c["finger_tracks_included"], "track_count": c["track_count"],
            "rotations": {b: [] for b in manifest["target_rig"]["bone_names"]},
            "positions": {"pelvis": []},
            "frame_count": c["frame_count"],
        }
    src_doc = {
        "fps": manifest["library"]["fps"],
        "clips": clips,
        "sources": sources,
        "target": {
            "skeleton": manifest["target_rig"]["skeleton"],
            "bone_count": manifest["target_rig"]["bone_count"],
            "bone_order": manifest["target_rig"]["bone_names"],
            "rest_pelvis_world": manifest["target_rig"]["rest_pelvis_world"],
            "source_pelvis_rest_world": manifest["target_rig"]["source_pelvis_rest_world"],
            "height_scale": manifest["target_rig"]["height_scale"],
            "track_root_path": manifest["target_rig"]["node_path"],
            "source_alias": manifest["target_rig"]["source_alias"],
        },
    }
    out_a = tmp_path / "a"
    out_b = tmp_path / "b"
    for out in (out_a, out_b):
        out.mkdir()
        (out / "LICENSE.txt").write_text("test license", encoding="utf-8")
    built_a = bm.build_manifest(src_doc, library, out_a)
    built_b = bm.build_manifest(src_doc, library, out_b)
    assert built_a["library"]["sha256"] == built_b["library"]["sha256"] == manifest["library"]["sha256"]
    assert built_a["clips"] == built_b["clips"]
    assert built_a["clip_inventory_summary"] == built_b["clip_inventory_summary"]
    assert built_a["library"]["clip_count"] == 25
    # Retarget specs and manifest clips stay in sync.
    assert list(built_a["clips"]) == [spec.name for spec in rt.CLIP_SPECS]
    assert len(rt.CLIP_SPECS) == len(manifest["clips"]) == 25
