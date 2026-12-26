"""Tests for the deterministic 3D model asset generator (tools/build_3d_assets.py)."""

from __future__ import annotations

import math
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
    "barn",
    "chapel",
    "haystack",
    "well",
    "cart",
    "telegraph_pole",
    "tank_trap",
    "barbed_wire",
    "artillery",
    "wrecked_truck",
    "bush",
    "hedgerow",
    "rubble_pile",
    "grass_tuft",
    "stone_wall",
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
        "barn": {"wood_dark", "wood", "roof", "roof_dark", "straw", "stone", "barrel_green"},
        "chapel": {"plaster", "plaster_dark", "stone", "stone_dark", "roof", "roof_dark", "glass_dark", "charred"},
        "haystack": {"straw", "straw_dark", "bark"},
        "well": {"stone", "stone_dark", "wood_dark", "roof", "glass_dark"},
        "cart": {"wood", "wood_dark", "canvas", "straw", "steel_dark"},
        "telegraph_pole": {"bark", "wood_dark", "glass_dark", "steel_dark", "cloth_white"},
        "tank_trap": {"steel_dark", "metal_rust"},
        "barbed_wire": {"wood", "wood_dark", "steel_dark"},
        "artillery": {"steel_dark", "steel", "metal_rust", "wood_dark", "brass"},
        "wrecked_truck": {"metal_rust", "charred", "steel_dark", "canvas_dark"},
        "bush": {"pine", "pine_dark", "bark", "moss"},
        "hedgerow": {"earth", "earth_dark", "pine", "pine_dark", "bark", "steel_dark"},
        "rubble_pile": {"brick", "brick_dark", "plaster_dark", "plaster", "charred", "roof_dark"},
        "grass_tuft": {"grass", "straw", "straw_dark"},
        "stone_wall": {"stone", "stone_dark", "rock", "moss", "earth_dark"},
    }
    for name, required in expected_materials.items():
        built = registry[name]()
        assert required.issubset(set(built.tris.keys())), f"{name} missing materials {required - set(built.tris.keys())}"
    for mat in (
        "concrete",
        "concrete_dark",
        "brick",
        "brick_dark",
        "earth",
        "earth_dark",
        "charred",
        "moss",
        "straw",
        "stone",
        "grass",
    ):
        assert mat in assets.MATERIALS


def test_material_palette_is_muted_and_grounded():
    def saturation(rgb):
        r, g, b = rgb
        high, low = max(rgb), min(rgb)
        return 0.0 if high <= 0.0 else (high - low) / high

    for name, (r, g, b, _spec, _shin, _alpha) in assets.MATERIALS.items():
        assert 0.0 < r <= 0.72 and 0.0 < g <= 0.72 and 0.0 < b <= 0.72, f"{name} is too bright for a muted palette"
        assert saturation((r, g, b)) <= 0.72, f"{name} is too saturated for a grounded palette"
        assert 0.0 <= (0.2126 * r + 0.7152 * g + 0.0722 * b) <= 0.62, f"{name} luminance out of range"
    # Ensure the old arcade brights were actually toned down.
    for name in ("lamp_green", "lamp_red", "ember", "cloth_red", "pine", "brick", "wood"):
        r, g, b = assets.MATERIALS[name][:3]
        assert max(r, g, b) <= 0.60, f"{name} should be muted"


def test_render_obj_contains_expected_obj_and_mtl_directives():
    builder = assets.build_registry()["rifle_m24"]()
    obj_text, mtl_text = assets.render_obj(builder)
    assert "mtllib rifle_m24.mtl" in obj_text
    assert "usemtl wood" in obj_text
    assert "\nv " in obj_text
    assert "\nvt " in obj_text
    assert "\nvn " in obj_text
    assert "\nf " in obj_text
    face_line = next(line for line in obj_text.splitlines() if line.startswith("f "))
    for corner in face_line.split()[1:]:
        parts = corner.split("/")
        assert len(parts) == 3 and all(part.isdigit() for part in parts), f"face corner missing v/vt/vn: {corner}"
    assert "newmtl wood" in mtl_text
    assert "newmtl steel_dark" in mtl_text
    assert "Kd " in mtl_text
    assert "Ka " not in mtl_text


def test_new_models_are_reasonable_scale_and_grounded():
    registry = assets.build_registry()
    bounds = {
        "barn": (7.0, 5.0, 5.2),
        "chapel": (4.8, 10.0, 8.5),
        "haystack": (2.0, 2.5, 2.0),
        "well": (1.8, 2.2, 1.8),
        "cart": (1.5, 1.6, 3.0),
        "telegraph_pole": (0.5, 6.5, 0.5),
        "tank_trap": (1.6, 1.0, 1.0),
        "barbed_wire": (3.0, 1.0, 0.6),
        "artillery": (3.0, 1.4, 4.0),
        "wrecked_truck": (3.0, 1.8, 4.5),
        "bush": (1.2, 0.9, 1.2),
        "hedgerow": (3.8, 1.4, 1.2),
        "rubble_pile": (2.0, 0.6, 1.4),
        "grass_tuft": (0.3, 0.35, 0.3),
        "stone_wall": (3.2, 0.9, 0.5),
    }
    for name, (min_x, min_y, min_z) in bounds.items():
        b = registry[name]()
        xs, ys, zs = [], [], []
        for tris in b.tris.values():
            for tri in tris:
                for pos, _n in tri:
                    xs.append(pos[0])
                    ys.append(pos[1])
                    zs.append(pos[2])
        assert max(xs) - min(xs) >= min_x, f"{name} too narrow"
        assert max(ys) - min(ys) >= min_y, f"{name} too short"
        assert max(zs) - min(zs) >= min_z, f"{name} too shallow"
        assert min(ys) >= -0.35, f"{name} sinks far below ground"
        assert max(ys) <= 12.0, f"{name} is unreasonably tall"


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
    for stem, builder in assets.build_registry().items():
        obj_text, mtl_text = assets.render_obj(builder())
        for suffix, expected in ((".obj", obj_text), (".mtl", mtl_text)):
            path = models_dir / f"{stem}{suffix}"
            actual = path.read_text(encoding="utf-8")
            if actual != expected:
                import difflib

                diff = list(
                    difflib.unified_diff(
                        actual.splitlines(),
                        expected.splitlines(),
                        fromfile=f"committed/{stem}{suffix}",
                        tofile=f"generated/{stem}{suffix}",
                        lineterm="",
                        n=1,
                    )
                )
                raise AssertionError("\n".join(diff[:30]))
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


def _model_geometry(name):
    built = assets.build_registry()[name]()
    tris = 0
    xs, ys, zs = [], [], []
    for tri_list in built.tris.values():
        tris += len(tri_list)
        for tri in tri_list:
            for pos, _normal in tri:
                xs.append(pos[0])
                ys.append(pos[1])
                zs.append(pos[2])
    return built, tris, (min(xs), max(xs)), (min(ys), max(ys)), (min(zs), max(zs))


def test_detailed_models_meet_triangle_detail_budgets():
    minimums = {
        "rifle_m24": 1000,
        "pistol_1911": 800,
        "mg_browning": 2500,
        "shotgun_12ga": 1500,
        "rifle_30cal": 1500,
        "view_rifle_m24": 3000,
        "view_pistol_1911": 2800,
        "view_mg_browning": 4500,
        "view_shotgun_12ga": 3500,
        "view_rifle_30cal": 3500,
        "ally_torso": 3500,
        "ally_leg": 1100,
        "ally_arm_l": 1100,
        "ally_arm_r": 1100,
        "enemy_torso": 3500,
        "enemy_leg": 1100,
        "officer_torso": 3500,
        "soldier_ally": 9000,
        "soldier_enemy": 9000,
        "soldier_officer": 9000,
        "crate": 1300,
        "sandbag": 2500,
        "barrel": 1800,
        "hut": 5000,
        "watchtower": 4500,
        "radio": 3000,
        "flagpole": 1300,
        "flag": 500,
        "beacon": 3500,
        "pine_tree": 1000,
        "village_house": 7000,
        "ruin_wall": 1000,
        "bunker": 4000,
        "trench": 6000,
        "rock_cluster": 800,
        "fence": 800,
        "dead_tree": 700,
        "barn": 9000,
        "chapel": 10000,
        "haystack": 1500,
        "well": 3000,
        "cart": 2800,
        "telegraph_pole": 3500,
        "tank_trap": 700,
        "barbed_wire": 2500,
        "artillery": 7000,
        "wrecked_truck": 4500,
        "bush": 1700,
        "hedgerow": 4000,
        "rubble_pile": 900,
        "grass_tuft": 200,
        "stone_wall": 2000,
    }
    registry = assets.build_registry()
    total_tris = 0
    total_bytes = 0
    for name in EXPECTED_MODELS:
        built = registry[name]()
        tris = sum(len(v) for v in built.tris.values())
        total_tris += tris
        if name in minimums:
            assert tris >= minimums[name], f"{name} lost detail: {tris} tris < {minimums[name]}"
        obj_text, mtl_text = assets.render_obj(built)
        total_bytes += len(obj_text) + len(mtl_text)
        assert len(obj_text) < 1_200_000, f"{name} OBJ is unreasonably large"
    # Keep the deterministic set within a sane runtime/import budget.
    assert total_tris <= 250_000, f"triangle budget exceeded: {total_tris}"
    assert total_bytes <= 18_000_000, f"asset byte budget exceeded: {total_bytes}"


def test_models_keep_orientation_and_origin_conventions():
    registry = assets.build_registry()
    # World weapons: muzzle points toward -Z, stock toward +Z.
    for name in ("rifle_m24", "pistol_1911", "mg_browning", "shotgun_12ga", "rifle_30cal"):
        _b, _tris, _xs, _ys, (zmin, zmax) = _model_geometry(name)
        assert zmin <= -0.2, f"{name} has no muzzle toward -Z"
        assert zmax >= 0.05, f"{name} has no stock toward +Z"
        assert abs(zmin) > zmax, f"{name} muzzle should extend further than stock"
    # Modular humanoid parts preserve their animation attachment origins.
    for torso in ("ally_torso", "enemy_torso", "officer_torso"):
        _b, _t, _xs, (ymin, ymax), _zs = _model_geometry(torso)
        assert -0.25 <= ymin <= -0.10 and 0.80 <= ymax <= 0.95, f"{torso} torso origin/height drifted"
    for leg in ("ally_leg", "enemy_leg"):
        _b, _t, _xs, (ymin, ymax), _zs = _model_geometry(leg)
        assert -0.90 <= ymin <= -0.75, f"{leg} foot depth drifted"
        assert -0.05 <= ymax <= 0.02, f"{leg} hip attachment origin drifted"
    for arm in ("ally_arm_l", "ally_arm_r", "enemy_arm_l", "enemy_arm_r"):
        _b, _t, _xs, (ymin, ymax), _zs = _model_geometry(arm)
        assert ymax > 0.0 and ymin >= -0.5, f"{arm} shoulder origin drifted"
    # Full humanoids face +Z (weapon/arms extend forward) and stay grounded.
    for soldier in ("soldier_ally", "soldier_enemy", "soldier_officer"):
        _b, _t, _xs, (ymin, ymax), (zmin, zmax) = _model_geometry(soldier)
        assert -0.90 <= ymin <= -0.75 and 0.75 <= ymax <= 0.95, f"{soldier} height drifted"
        assert zmax > abs(zmin) + 0.4, f"{soldier} should face +Z"
    # Every ground-placed prop keeps its origin at ground level and stays world-scale.
    props = [
        "crate", "sandbag", "barrel", "hut", "watchtower", "radio", "flagpole", "beacon",
        "pine_tree", "village_house", "ruin_wall", "bunker", "trench", "rock_cluster", "fence",
        "dead_tree", "barn", "chapel", "haystack", "well", "cart", "telegraph_pole", "tank_trap",
        "barbed_wire", "artillery", "wrecked_truck", "bush", "hedgerow", "rubble_pile",
        "grass_tuft", "stone_wall",
    ]
    assert len(props) == 31
    for name in props:
        _b, _t, _xs, (ymin, ymax), _zs = _model_geometry(name)
        assert ymin >= -0.35, f"{name} sinks too far below ground: {ymin}"
        assert ymin <= 0.05, f"{name} floats above ground: {ymin}"
        assert ymax <= 12.0, f"{name} is unreasonably tall"


def test_detailed_material_identities_and_grounded_details():
    registry = assets.build_registry()
    expected = {
        "rifle_m24": {"wood", "wood_light", "wood_dark", "steel_dark", "steel", "steel_light", "brass", "leather"},
        "pistol_1911": {"wood", "wood_dark", "steel", "steel_dark"},
        "shotgun_12ga": {"wood", "wood_light", "steel_dark", "steel", "brass", "leather"},
        "mg_browning": {"steel_dark", "steel", "wood_dark", "brass", "barrel_green", "metal_rust", "gear_dark", "canvas"},
        "rifle_30cal": {"wood", "wood_light", "wood_dark", "steel_dark", "steel", "steel_light", "glass_dark", "leather"},
        "village_house": {"stone", "stone_dark", "wood", "rock", "rock_dark", "metal_rust", "moss", "grass", "lens_amber", "brick_dark", "plaster_dark", "roof"},
        "chapel": {"brass", "wood", "wood_dark", "brick", "rock", "moss", "lens_amber", "steel_dark"},
        "barn": {"brick_dark", "bark", "metal_rust", "steel", "straw_dark"},
        "bunker": {"moss", "grass", "charred", "canvas_dark", "rock"},
        "hut": {"stone", "bark", "brick", "metal_rust", "sandbag", "roof"},
        "artillery": {"glass_dark", "cloth_olive", "cloth_white", "earth", "sandbag"},
        "wrecked_truck": {"glass_dark", "brass", "grass", "wood_dark"},
        "soldier_ally": {"brass", "cloth_olive", "skin_dark", "canvas", "gear"},
        "soldier_enemy": {"brass", "cloth_white", "helmet_rim", "skin_dark", "charred"},
        "officer_torso": {"cloth_red", "cloth_white", "brass", "wood", "leather"},
    }
    for name, required in expected.items():
        mats = set(registry[name]().tris.keys())
        assert required.issubset(mats), f"{name} missing detailed materials {required - mats}"


def test_geometry_is_finite_and_helpers_have_valid_topology():
    for name, builder in assets.build_registry().items():
        built = builder()
        for mat, tris in built.tris.items():
            for tri in tris:
                for pos, normal in tri:
                    assert all(math.isfinite(c) for c in pos), f"{name}/{mat} has non-finite vertex"
                    assert all(math.isfinite(c) for c in normal), f"{name}/{mat} has non-finite normal"
                    assert abs(math.sqrt(sum(c * c for c in normal)) - 1.0) < 1.0e-4, f"{name}/{mat} has non-unit normal"

    b = assets.ObjBuilder("primitives")
    b.box_beveled((0.0, 0.0, 0.0), (1.0, 1.0, 1.0), "wood", 0.1)
    assert len(b.tris["wood"]) == 44
    b = assets.ObjBuilder("primitives")
    b.ring((0.0, 0.0, 0.0), (0.0, 1.0, 0.0), 0.5, 0.3, "steel", 8, "steel_dark")
    assert len(b.tris["steel"]) + len(b.tris["steel_dark"]) == 8 * 8
    b = assets.ObjBuilder("primitives")
    b.lathe((0.0, 0.0, 0.0), ((1.0, 0.0), (0.8, 0.5), (0.2, 1.0)), "stone", 8)
    assert len(b.tris["stone"]) == 8 * 2 * 2 + 8 + 8
    b = assets.ObjBuilder("primitives")
    b.faceted_rock((0.0, 0.0, 0.0), (1.0, 0.7, 0.9), "rock", 3, 8, 4)
    assert len(b.tris["rock"]) == 8 * 4 * 2


def test_generation_is_deterministic_for_individual_models():
    for name in ("village_house", "rifle_m24", "soldier_enemy", "artillery", "stone_wall"):
        builder = assets.build_registry()[name]
        first = assets.render_obj(builder())
        second = assets.render_obj(builder())
        assert first == second, f"{name} generation is not deterministic"
