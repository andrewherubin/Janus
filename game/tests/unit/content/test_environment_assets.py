from __future__ import annotations

import copy
import json
from pathlib import Path
from typing import Any, Callable, Dict

import pytest

from content.environment_assets import (
    ALLOWED_LICENSES,
    EnvironmentAssetError,
    EnvironmentAssetSummary,
    load_environment_assets,
    validate_environment_manifest,
)

JPEG_HEAD = b"\xff\xd8\xff\xe0" + b"0" * 24
PNG_HEAD = b"\x89PNG\r\n\x1a\n" + b"0" * 24


def _write(path: Path, data: bytes) -> int:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(data)
    return len(data)


def _file_entry(root: Path, rel_path: str, data: bytes | None = None) -> Dict[str, Any]:
    import hashlib

    path = root / rel_path
    if data is not None:
        _write(path, data)
    payload = path.read_bytes()
    return {
        "path": rel_path,
        "bytes": len(payload),
        "sha256": hashlib.sha256(payload).hexdigest(),
    }


def _make_manifest(root: Path) -> Dict[str, Any]:
    fallback = root / "game/assets/textures/ground_grass.png"
    _write(fallback, PNG_HEAD)
    texture_id = "test_grass"
    map_files = {
        "albedo": f"game/assets/environment/textures/{texture_id}/{texture_id}_diff_1k.jpg",
        "normal": f"game/assets/environment/textures/{texture_id}/{texture_id}_nor_gl_1k.png",
        "roughness": f"game/assets/environment/textures/{texture_id}/{texture_id}_rough_1k.jpg",
        "ao": f"game/assets/environment/textures/{texture_id}/{texture_id}_ao_1k.jpg",
        "metallic": f"game/assets/environment/textures/{texture_id}/{texture_id}_arm_1k.jpg",
    }
    maps: Dict[str, Any] = {}
    for kind, rel in map_files.items():
        data = PNG_HEAD if rel.endswith(".png") else JPEG_HEAD
        maps[kind] = _file_entry(root, rel, data)
    model_id = "test_tree"
    model_dir = f"game/assets/environment/models/{model_id}"
    gltf_rel = f"{model_dir}/{model_id}_1k.gltf"
    gltf_data = json.dumps({"meshes": [{"primitives": []}], "nodes": [{"mesh": 0}]}).encode()
    _write(root / gltf_rel, gltf_data)
    _write(root / f"{model_dir}/{model_id}.bin", b"glTF" + b"\x00" * 24)
    _write(root / f"{model_dir}/textures/{model_id}_diff_1k.jpg", JPEG_HEAD)
    model_files = [_file_entry(root, rel) for rel in sorted(
        [
            gltf_rel,
            f"{model_dir}/{model_id}.bin",
            f"{model_dir}/textures/{model_id}_diff_1k.jpg",
        ]
    )]
    return {
        "schema_version": 1,
        "license_policy": "CC0-1.0",
        "source": {"site": "Poly Haven", "url": "https://polyhaven.com", "api": "https://api.polyhaven.com"},
        "generated": "2026-12-26",
        "fallback_policy": "Fallback to generated textures/models.",
        "budget": {
            "max_total_bytes": 100_000_000,
            "max_single_file_bytes": 10_000_000,
            "max_texture_dimension": 1024,
            "texture_resolution": 1024,
        },
        "palette": {"grass": "#5a5a45", "mud": "#3f362c"},
        "texture_roles": {"grass": texture_id},
        "world_texture_roles": {"ground_grass": "grass"},
        "sector_themes": {
            "village": {"label": "Bocage village", "palette": ["grass"], "density": "orchards and hedgerows"}
        },
        "textures": [
            {
                "id": texture_id,
                "role": "grass",
                "name": "Test Grass",
                "license": "CC0-1.0",
                "source": "Poly Haven",
                "source_url": "https://polyhaven.com/a/test_grass",
                "authors": ["Tester"],
                "resolution": 1024,
                "tags": ["ground", "grass"],
                "fallback_texture": "game/assets/textures/ground_grass.png",
                "maps": maps,
            }
        ],
        "models": [
            {
                "id": model_id,
                "category": "tree",
                "name": "Test Tree",
                "license": "CC0-1.0",
                "source": "Poly Haven",
                "source_url": "https://polyhaven.com/a/test_tree",
                "authors": ["Tester"],
                "tags": ["vegetation", "tree"],
                "fallback_model": "pine_tree",
                "source_polycount": 1234,
                "scale_hint": 1.0,
                "target_height_m": 5.0,
                "assembly": "largest",
                "collider": "cylinder",
                "collision": "primitive",
                "material_tint": "#cfd0c0",
                "entry": gltf_rel,
                "files": model_files,
            }
        ],
    }


def _write_manifest(root: Path, manifest: Dict[str, Any]) -> Path:
    path = root / "game/assets/environment/manifests/environment_assets.json"
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(manifest), encoding="utf-8")
    return path


@pytest.fixture()
def repo(tmp_path: Path) -> Path:
    manifest = _make_manifest(tmp_path)
    _write_manifest(tmp_path, manifest)
    return tmp_path


def _load(root: Path, manifest: Dict[str, Any]) -> EnvironmentAssetSummary:
    path = _write_manifest(root, manifest)
    return load_environment_assets(manifest_path=path, repo_root=root)


def _expect_error(root: Path, manifest: Dict[str, Any], contains: str = "") -> None:
    with pytest.raises(EnvironmentAssetError) as exc_info:
        _load(root, manifest)
    if contains:
        assert contains in str(exc_info.value)


def test_valid_fixture_and_summary(repo: Path) -> None:
    manifest = _make_manifest(repo)
    summary = _load(repo, manifest)
    assert summary.texture_count == 1
    assert summary.model_count == 1
    assert summary.texture_roles == ("grass",)
    assert summary.model_categories == ("tree",)
    assert summary.total_bytes > 0
    assert summary.max_total_bytes == 100_000_000
    # validate_environment_manifest accepts an explicit repo_root and default root path.
    assert validate_environment_manifest(manifest, repo_root=repo).texture_count == 1


def test_committed_manifest_is_valid_and_cc0() -> None:
    summary = load_environment_assets()
    assert summary.texture_count == 14
    assert summary.model_count == 18
    assert "grass" in summary.texture_roles and "rock" in summary.texture_roles
    assert "tree" in summary.model_categories and "crate" in summary.model_categories
    assert summary.total_bytes > 50_000_000
    assert summary.total_bytes <= summary.max_total_bytes <= 200 * 1024 * 1024
    assert "CC0-1.0" in ALLOWED_LICENSES


def test_load_errors_missing_or_invalid_json(repo: Path, tmp_path: Path) -> None:
    with pytest.raises(EnvironmentAssetError, match="not found"):
        load_environment_assets(manifest_path=tmp_path / "missing.json", repo_root=repo)
    bad = tmp_path / "bad.json"
    bad.write_text("{not json", encoding="utf-8")
    with pytest.raises(EnvironmentAssetError, match="Invalid environment asset manifest"):
        load_environment_assets(manifest_path=bad, repo_root=repo)
    bad.write_text("[]", encoding="utf-8")
    with pytest.raises(EnvironmentAssetError, match="must be an object"):
        load_environment_assets(manifest_path=bad, repo_root=repo)


@pytest.mark.parametrize(
    "mutation,contains",
    [
        (lambda m: m.update(schema_version=2), "schema_version"),
        (lambda m: m.update(license_policy="All-Rights-Reserved"), "license_policy"),
        (lambda m: m.pop("source"), "source must be an object"),
        (lambda m: m["source"].pop("site"), "source missing"),
        (lambda m: m["source"].update(url="http://polyhaven.com"), "https URL"),
        (lambda m: m.update(generated=""), "generated"),
        (lambda m: m.update(fallback_policy=""), "fallback_policy"),
    ],
)
def test_manifest_header_validation(repo: Path, mutation: Callable[[Dict[str, Any]], Any], contains: str) -> None:
    manifest = _make_manifest(repo)
    mutation(manifest)
    _expect_error(repo, manifest, contains)


@pytest.mark.parametrize(
    "mutation,contains",
    [
        (lambda m: m.update(budget=[]), "budget must be an object"),
        (lambda m: m["budget"].update(max_total_bytes=0), "max_total_bytes"),
        (lambda m: m["budget"].update(max_total_bytes=True), "max_total_bytes"),
        (lambda m: m["budget"].update(max_total_bytes=300 * 1024 * 1024), "200 MiB"),
        (lambda m: m["budget"].update(max_single_file_bytes=0), "max_single_file_bytes"),
        (lambda m: m["budget"].update(max_texture_dimension=128), "max_texture_dimension"),
        (lambda m: m["budget"].update(max_texture_dimension=4096), "<= 2048"),
        (lambda m: m["budget"].update(texture_resolution=2048), "texture_resolution"),
        (lambda m: m.update(palette=[]), "palette must be an object"),
        (lambda m: m.update(palette={}), "palette must not be empty"),
        (lambda m: m["palette"].update({"": "#ffffff"}), "palette keys"),
        (lambda m: m["palette"].update(grass="green"), "#rrggbb"),
    ],
)
def test_budget_and_palette_validation(repo: Path, mutation: Callable[[Dict[str, Any]], Any], contains: str) -> None:
    manifest = _make_manifest(repo)
    mutation(manifest)
    _expect_error(repo, manifest, contains)


def test_texture_entry_and_role_validation(repo: Path) -> None:
    base = _make_manifest(repo)

    def mutate(fn: Callable[[Dict[str, Any], Dict[str, Any]], Any], contains: str) -> None:
        manifest = copy.deepcopy(base)
        fn(manifest, manifest["textures"][0])
        _expect_error(repo, manifest, contains)

    mutate(lambda m, t: m.update(textures="nope"), "textures must be a list")
    mutate(lambda m, t: m.update(textures=[]), "textures must not be empty")
    mutate(lambda m, t: m["textures"].append("bad"), "textures[1] must be an object")
    mutate(lambda m, t: t.update(id="bad/id"), "unsafe characters")
    mutate(lambda m, t: m["textures"].append(copy.deepcopy(t)), "duplicate texture id")
    mutate(lambda m, t: t.update(role="bad role"), "role contains unsafe")
    manifest_dup_role = copy.deepcopy(base)
    second = copy.deepcopy(manifest_dup_role["textures"][0])
    second["id"] = "test_grass_2"
    manifest_dup_role["textures"].append(second)
    _expect_error(repo, manifest_dup_role, "duplicate texture role")
    mutate(lambda m, t: t.pop("name"), "name")
    mutate(lambda m, t: t.update(license="Proprietary"), "not permissive/CC0")
    mutate(lambda m, t: t.pop("source"), "source")
    mutate(lambda m, t: t.update(source_url="http://polyhaven.com"), "https URL")
    mutate(lambda m, t: t.update(authors=[]), "authors must not be empty")
    mutate(lambda m, t: t.update(authors=[""]), "authors[0]")
    mutate(lambda m, t: t.update(tags=[]), "tags must not be empty")
    mutate(lambda m, t: t.update(tags=[5]), "tags[0]")
    mutate(lambda m, t: t.update(resolution=16), "resolution")
    mutate(lambda m, t: t.update(resolution=2048), "resolution exceeds")
    mutate(lambda m, t: t.update(fallback_texture="../outside.png"), "escapes")
    mutate(lambda m, t: t.update(fallback_texture="/abs.png"), "repo-relative")
    mutate(lambda m, t: t.update(fallback_texture="game\\assets\\x.png"), "repo-relative")
    mutate(lambda m, t: t.update(fallback_texture="game/assets/textures/missing.png"), "fallback texture missing")
    mutate(lambda m, t: t.update(maps=[]), "maps must be an object")
    mutate(lambda m, t: t["maps"].pop("ao"), "missing required map")
    mutate(lambda m, t: t["maps"].update(extra={"path": "x"}), "unknown map")
    mutate(lambda m, t: m.update(texture_roles=[]), "texture_roles must be an object")
    mutate(lambda m, t: m.update(texture_roles={}), "texture_roles must not be empty")
    mutate(lambda m, t: m["texture_roles"].update(grass="ghost"), "unknown texture")
    mutate(lambda m, t: m["texture_roles"].update({"wood": "test_grass"}), "duplicate texture role" if False else "does not match")
    mutate(lambda m, t: m["texture_roles"].pop("grass"), "must not be empty")


def test_texture_map_file_validation(repo: Path, tmp_path: Path) -> None:
    base = _make_manifest(repo)

    def mutate(fn: Callable[[Dict[str, Any], Dict[str, Any]], Any], contains: str) -> None:
        manifest = copy.deepcopy(base)
        fn(manifest, manifest["textures"][0]["maps"])
        _expect_error(repo, manifest, contains)

    mutate(lambda m, maps: maps.update(albedo="bad"), "must be an object")
    mutate(lambda m, maps: maps["albedo"].update(path="C:\\x.jpg"), "repo-relative")
    mutate(lambda m, maps: maps["albedo"].update(path="game/assets/textures/ground_grass.png"), "must live under")
    mutate(lambda m, maps: maps["albedo"].update(path="game/assets/environment/textures/test_grass/file.txt"), "unsupported extension")
    mutate(lambda m, maps: maps.update(albedo=copy.deepcopy(maps["normal"])), "duplicate asset file path")
    mutate(lambda m, maps: maps["albedo"].update(bytes=0), "bytes")
    mutate(lambda m, maps: maps["albedo"].update(bytes=True), "bytes")
    mutate(lambda m, maps: maps["albedo"].update(bytes=1), "byte size mismatch")
    mutate(lambda m, maps: maps["albedo"].update(sha256="xyz"), "sha256")
    mutate(lambda m, maps: maps["albedo"].update(sha256="0" * 64), "sha256 mismatch")
    mutate(lambda m, maps: maps["albedo"].update(path="game/assets/environment/textures/test_grass/missing.jpg"), "missing local file")
    mutate(lambda m, maps: maps["albedo"].update(bytes=20_000_000, sha256="0" * 64), "max_single_file_bytes")
    # Corrupt local files to hit HTML / magic / glTF content checks.
    png_path = repo / base["textures"][0]["maps"]["normal"]["path"]
    jpg_path = repo / base["textures"][0]["maps"]["albedo"]["path"]
    original_png = png_path.read_bytes()
    original_jpg = jpg_path.read_bytes()
    try:
        html = b"<!DOCTYPE html><html>error</html>"
        _write(png_path, html)
        info = _file_entry(repo, base["textures"][0]["maps"]["normal"]["path"])
        manifest_html = copy.deepcopy(base)
        manifest_html["textures"][0]["maps"]["normal"] = info
        _expect_error(repo, manifest_html, "HTML error page")
        _write(png_path, PNG_HEAD)
        manifest_png = copy.deepcopy(base)
        manifest_png["textures"][0]["maps"]["normal"] = _file_entry(repo, base["textures"][0]["maps"]["normal"]["path"])
        _write(jpg_path, PNG_HEAD)
        manifest_bad_magic = copy.deepcopy(manifest_png)
        manifest_bad_magic["textures"][0]["maps"]["albedo"] = _file_entry(repo, base["textures"][0]["maps"]["albedo"]["path"])
        _expect_error(repo, manifest_bad_magic, "not a valid JPEG")
        _write(jpg_path, original_jpg)
        _write(png_path, b"not png data at all")
        manifest_bad_png = copy.deepcopy(base)
        manifest_bad_png["textures"][0]["maps"]["normal"] = _file_entry(repo, base["textures"][0]["maps"]["normal"]["path"])
        _expect_error(repo, manifest_bad_png, "not a valid PNG")
    finally:
        _write(png_path, original_png)
        _write(jpg_path, original_jpg)


def test_world_mappings_and_sector_theme_validation(repo: Path) -> None:
    base = _make_manifest(repo)

    def mutate(fn: Callable[[Dict[str, Any]], Any], contains: str) -> None:
        manifest = copy.deepcopy(base)
        fn(manifest)
        _expect_error(repo, manifest, contains)

    mutate(lambda m: m.pop("world_texture_roles"), "world_texture_roles must be an object")
    mutate(lambda m: m.update(world_texture_roles={}), "world_texture_roles must not be empty")
    mutate(lambda m: m["world_texture_roles"].update(ground_grass="missing"), "unknown role")
    mutate(lambda m: m["world_texture_roles"].update({"": "grass"}), "unknown role")
    mutate(lambda m: m.pop("sector_themes"), "sector_themes must be an object")
    mutate(lambda m: m.update(sector_themes={}), "sector_themes must not be empty")
    mutate(lambda m: m["sector_themes"].update(village=[]), "must be an object")
    mutate(lambda m: m["sector_themes"]["village"].pop("label"), "label")
    mutate(lambda m: m["sector_themes"]["village"].pop("density"), "density")
    mutate(lambda m: m["sector_themes"]["village"].update(palette=[]), "must not be empty")
    mutate(lambda m: m["sector_themes"]["village"].update(palette="grass"), "palette must be a list")
    mutate(lambda m: m["sector_themes"]["village"].update(palette=["ghost"]), "unknown role")


def test_model_entry_and_field_validation(repo: Path) -> None:
    base = _make_manifest(repo)

    def mutate(fn: Callable[[Dict[str, Any], Dict[str, Any]], Any], contains: str) -> None:
        manifest = copy.deepcopy(base)
        fn(manifest, manifest["models"][0])
        _expect_error(repo, manifest, contains)

    mutate(lambda m, t: m.update(models="nope"), "models must be a list")
    mutate(lambda m, t: m.update(models=[]), "models must not be empty")
    mutate(lambda m, t: m["models"].append("bad"), "models[1] must be an object")
    mutate(lambda m, t: t.update(id="bad/id"), "unsafe characters")
    mutate(lambda m, t: m["models"].append(copy.deepcopy(t)), "duplicate model id")
    mutate(lambda m, t: t.update(category="bad cat"), "category contains unsafe")
    mutate(lambda m, t: t.pop("name"), "name")
    mutate(lambda m, t: t.update(license="None"), "not permissive/CC0")
    mutate(lambda m, t: t.pop("source"), "source")
    mutate(lambda m, t: t.update(source_url="http://x"), "https URL")
    mutate(lambda m, t: t.update(authors=[]), "authors")
    mutate(lambda m, t: t.update(tags=[]), "tags")
    mutate(lambda m, t: t.pop("fallback_model"), "fallback_model")
    mutate(lambda m, t: t.update(source_polycount=-1), "source_polycount")
    mutate(lambda m, t: t.update(scale_hint=0.0), "scale_hint")
    mutate(lambda m, t: t.update(scale_hint=True), "scale_hint")
    mutate(lambda m, t: t.update(target_height_m=0.0), "target_height_m")
    mutate(lambda m, t: t.update(target_height_m=31.0), "implausibly large")
    mutate(lambda m, t: t.update(assembly="merge_all"), "assembly must be one of")
    mutate(lambda m, t: t.update(collider="capsule"), "collider must be one of")
    mutate(lambda m, t: t.update(collision="mesh"), "collision must be one of")
    mutate(lambda m, t: t.update(collider="none", collision="primitive"), "disagree")
    mutate(lambda m, t: t.update(material_tint="white"), "material_tint")
    mutate(lambda m, t: t.update(entry="../escape.gltf"), "escapes")
    mutate(lambda m, t: t.update(entry="game/assets/environment/models/test_tree/tree.obj"), "entry must be a .gltf")
    mutate(lambda m, t: t.update(entry="game/assets/environment/models/other/test_tree_1k.gltf"), "entry must be a .gltf")
    mutate(lambda m, t: t.update(files=[]), "files must not be empty")
    def _drop_gltf(m: Dict[str, Any], t: Dict[str, Any]) -> None:
        t["files"] = [entry for entry in t["files"] if not str(entry["path"]).endswith(".gltf")]
    mutate(_drop_gltf, "missing from files")


def test_model_file_and_directory_validation(repo: Path) -> None:
    base = _make_manifest(repo)
    manifest = copy.deepcopy(base)
    # Entry missing from files list.
    manifest["models"][0]["files"] = [
        entry for entry in manifest["models"][0]["files"] if not entry["path"].endswith(".gltf")
    ]
    _expect_error(repo, manifest, "missing from files")
    # Extra file on disk not present in manifest.
    extra = repo / "game/assets/environment/models/test_tree/extra.bin"
    _write(extra, b"glTF" + b"0" * 10)
    try:
        _expect_error(repo, copy.deepcopy(base), "does not match local directory")
    finally:
        extra.unlink()
    # Listed file missing from disk.
    missing_manifest = copy.deepcopy(base)
    missing_manifest["models"][0]["files"].append(
        {"path": "game/assets/environment/models/test_tree/ghost.bin", "bytes": 4, "sha256": "0" * 64}
    )
    _expect_error(repo, missing_manifest, "missing local file")
    # Bad glTF JSON / missing meshes and nodes.
    gltf_path = repo / base["models"][0]["entry"]
    original = gltf_path.read_bytes()
    try:
        _write(gltf_path, b"{not json")
        m_bad = copy.deepcopy(base)
        m_bad["models"][0]["files"] = [_file_entry(repo, entry["path"]) for entry in base["models"][0]["files"]]
        _expect_error(repo, m_bad, "invalid glTF JSON")
        _write(gltf_path, b'{"meshes": [], "nodes": []}')
        m_empty = copy.deepcopy(base)
        m_empty["models"][0]["files"] = [_file_entry(repo, entry["path"]) for entry in base["models"][0]["files"]]
        _expect_error(repo, m_empty, "must contain meshes and nodes")
    finally:
        _write(gltf_path, original)
    # Supported .bin file does not need image magic; unsupported extension rejected.
    bin_manifest = copy.deepcopy(base)
    bad_ext = copy.deepcopy(base)
    bad_ext["models"][0]["files"].append(
        {"path": "game/assets/environment/models/test_tree/blob.txt", "bytes": 4, "sha256": "0" * 64}
    )
    _expect_error(repo, bad_ext, "unsupported extension")
    # Budget exceeded by manifest totals and by actual directory size.
    budget_manifest = copy.deepcopy(base)
    budget_manifest["budget"]["max_total_bytes"] = 10
    _expect_error(repo, budget_manifest, "exceed budget")
    local_budget = copy.deepcopy(base)
    local_budget["budget"]["max_total_bytes"] = sum(
        entry["bytes"] for entry in base["models"][0]["files"]
    ) + sum(m["bytes"] for m in base["textures"][0]["maps"].values()) + 5
    _expect_error(repo, local_budget, "exceeds budget")


def test_manifest_total_bytes_cap_and_duplicate_sha(repo: Path) -> None:
    base = _make_manifest(repo)
    # Duplicate path across models/textures is rejected.
    dup = copy.deepcopy(base)
    dup["textures"][0]["maps"]["ao"] = copy.deepcopy(dup["textures"][0]["maps"]["albedo"])
    _expect_error(repo, dup, "duplicate asset file path")
    # A file that passes manifest totals but makes the on-disk env dir too large.
    manifest = copy.deepcopy(base)
    manifest_path = _write_manifest(repo, manifest)
    env_root = repo / "game/assets/environment"
    total = sum(p.stat().st_size for p in env_root.rglob("*") if p.is_file() and p.suffix not in {".import", ".uid"})
    stray = env_root / "textures/test_grass/stray.dat"
    _write(stray, b"x" * max(16, total))
    manifest["budget"]["max_total_bytes"] = total + 1024
    try:
        _expect_error(repo, manifest, "local environment directory exceeds budget")
    finally:
        stray.unlink()
    assert manifest_path.exists()


def test_texture_roles_must_cover_every_texture_role(repo: Path) -> None:
    manifest = _make_manifest(repo)
    second = copy.deepcopy(manifest["textures"][0])
    second["id"] = "test_mud"
    second["role"] = "mud"
    second["name"] = "Test Mud"
    for kind, info in second["maps"].items():
        new_rel = f"game/assets/environment/textures/test_mud/{Path(info['path']).name.replace('test_grass', 'test_mud')}"
        data = PNG_HEAD if new_rel.endswith(".png") else JPEG_HEAD
        second["maps"][kind] = _file_entry(repo, new_rel, data)
    manifest["textures"].append(second)
    # texture_roles only covers grass, so the extra mud role must be rejected.
    _expect_error(repo, manifest, "must list every texture role")
    manifest["texture_roles"]["mud"] = "test_mud"
    summary = _load(repo, manifest)
    assert summary.texture_roles == ("grass", "mud")
    assert summary.texture_count == 2
