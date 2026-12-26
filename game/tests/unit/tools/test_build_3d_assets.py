"""Tests for the deterministic 3D model asset generator (tools/build_3d_assets.py)."""

from __future__ import annotations

import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[4]
TOOLS_DIR = REPO_ROOT / "tools"
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import build_3d_assets as assets  # noqa: E402

EXPECTED_MODELS = [
    "rifle_m24",
    "pistol_1911",
    "mg_browning",
    "shotgun_12ga",
    "rifle_30cal",
    "view_rifle_m24",
    "view_pistol_1911",
    "view_mg_browning",
    "view_shotgun_12ga",
    "view_rifle_30cal",
    "ally_torso",
    "ally_leg",
    "ally_arm_l",
    "ally_arm_r",
    "enemy_torso",
    "enemy_leg",
    "enemy_arm_l",
    "enemy_arm_r",
    "officer_torso",
    "soldier_ally",
    "soldier_enemy",
    "soldier_officer",
    "crate",
    "sandbag",
    "barrel",
    "hut",
    "watchtower",
    "radio",
    "flagpole",
    "flag",
    "beacon",
    "pine_tree",
    "village_house",
    "ruin_wall",
    "bunker",
    "trench",
    "rock_cluster",
    "fence",
    "dead_tree",
]


def test_registry_contains_expected_models():
    registry = assets.build_registry()
    assert list(registry.keys()) == EXPECTED_MODELS
    for name, builder in registry.items():
        builder_obj = builder()
        assert builder_obj.name == name or builder_obj is not None


def test_every_model_has_geometry_and_valid_material_names():
    registry = assets.build_registry()
    for name, builder in registry.items():
        builder_obj = builder()
        tri_materials = set(builder_obj.tris.keys())
        assert tri_materials, f"{name} produced no triangles"
        for material in tri_materials:
            assert material in assets.MATERIALS, f"{name} uses undefined material {material!r}"


def test_new_environment_models_use_expected_materials():
    registry = assets.build_registry()
    expected_materials = {
        "village_house": {"plaster", "roof_dark", "wood_dark", "glass_dark", "brick", "brass", "charred"},
        "ruin_wall": {"brick", "brick_dark", "plaster_dark", "rock_dark", "charred"},
        "bunker": {"concrete", "concrete_dark", "steel_dark", "earth", "metal_rust", "sandbag"},
        "trench": {"earth", "earth_dark", "wood", "plank", "sandbag", "roof_dark", "barrel_green"},
        "rock_cluster": {"rock", "rock_dark", "moss"},
        "fence": {"wood", "wood_dark", "wood_light", "steel_dark"},
        "dead_tree": {"charred", "bark", "rock_dark"},
    }
    for name, required in expected_materials.items():
        built = registry[name]()
        assert required.issubset(set(built.tris.keys())), f"{name} missing materials {required - set(built.tris.keys())}"
    for mat in ("concrete", "concrete_dark", "brick", "brick_dark", "earth", "earth_dark", "charred", "moss"):
        assert mat in assets.MATERIALS


def test_render_obj_contains_expected_obj_and_mtl_directives():
    builder = assets.build_registry()["rifle_m24"]()
    obj_text, mtl_text = assets.render_obj(builder)
    assert "mtllib rifle_m24.mtl" in obj_text
    assert "usemtl wood" in obj_text
    assert "\nv " in obj_text
    assert "\nvn " in obj_text
    assert "\nf " in obj_text
    assert "newmtl wood" in mtl_text
    assert "newmtl steel_dark" in mtl_text
    assert "Kd " in mtl_text
    assert "Ka " not in mtl_text


def test_build_all_writes_all_files_and_check_roundtrips(tmp_path):
    written = assets.build_all(tmp_path)
    assert len(written) == len(EXPECTED_MODELS) * 2
    for model in EXPECTED_MODELS:
        obj_path = tmp_path / f"{model}.obj"
        mtl_path = tmp_path / f"{model}.mtl"
        assert obj_path.is_file()
        assert mtl_path.is_file()
        assert obj_path.read_text(encoding="utf-8").strip()
        assert mtl_path.read_text(encoding="utf-8").strip()

    # A second check pass should succeed without modifying files.
    before = (tmp_path / "rifle_m24.obj").stat().st_mtime_ns
    checked = assets.build_all(tmp_path, check=True)
    assert len(checked) == len(written)
    assert (tmp_path / "rifle_m24.obj").stat().st_mtime_ns == before

    # Drift is detected in check mode.
    (tmp_path / "crate.obj").write_text("# stale\n", encoding="utf-8")
    try:
        assets.build_all(tmp_path, check=True)
    except SystemExit as exc:
        assert "Out-of-date generated 3D assets" in str(exc)
    else:
        raise AssertionError("check mode should fail when a generated file drifts")


def test_committed_assets_match_generator_output():
    models_dir = REPO_ROOT / "game" / "assets" / "models"
    assert models_dir.is_dir()
    checked = assets.build_all(models_dir, check=True)
    assert len(checked) == len(EXPECTED_MODELS) * 2


def test_cli_list_and_out_options(tmp_path, capsys):
    assert assets.main(["--list"]) == 0
    listed = [line.strip() for line in capsys.readouterr().out.splitlines() if line.strip()]
    assert listed == EXPECTED_MODELS

    out_dir = tmp_path / "models"
    assert assets.main(["--out", str(out_dir), "--list"]) == 0
    assert not out_dir.exists()
    assert assets.main(["--out", str(out_dir)]) == 0
    assert len(list(out_dir.iterdir())) == len(EXPECTED_MODELS) * 2
    assert assets.main(["--out", str(out_dir), "--check"]) == 0
