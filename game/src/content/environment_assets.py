"""Local environment asset manifest loading and provenance validation (stdlib only)."""

from __future__ import annotations

import hashlib
import json
import re
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

REPO_ROOT = Path(__file__).resolve().parents[3]
MANIFEST_RELATIVE_PATH = Path("game/assets/environment/manifests/environment_assets.json")
ENVIRONMENT_RELATIVE_ROOT = Path("game/assets/environment")
ALLOWED_LICENSES = frozenset({"CC0-1.0", "CC-BY-4.0", "CC-BY-3.0", "Public-Domain"})
ALLOWED_MODEL_ASSEMBLY = frozenset({"largest", "merge"})
ALLOWED_COLLIDERS = frozenset({"box", "cylinder", "none"})
ALLOWED_COLLISION_MODES = frozenset({"none", "primitive"})
REQUIRED_TEXTURE_MAPS = ("albedo", "normal", "roughness", "ao")
OPTIONAL_TEXTURE_MAPS = ("metallic",)
IGNORED_SUFFIXES = frozenset({".import", ".uid"})
MAX_BUDGET_BYTES = 200 * 1024 * 1024
HEX_COLOR_PATTERN = re.compile(r"^#[0-9a-fA-F]{6}$")
SAFE_ID_PATTERN = re.compile(r"^[A-Za-z0-9_.-]+$")
SHA256_PATTERN = re.compile(r"^[0-9a-f]{64}$")


class EnvironmentAssetError(Exception):
    """Environment asset manifest or local file failed provenance validation."""


@dataclass(frozen=True)
class EnvironmentAssetSummary:
    texture_count: int
    model_count: int
    texture_roles: Tuple[str, ...]
    model_categories: Tuple[str, ...]
    total_bytes: int
    max_total_bytes: int


def _sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def _require_mapping(value: Any, label: str) -> Dict[str, Any]:
    if not isinstance(value, dict):
        raise EnvironmentAssetError(f"{label} must be an object")
    return value


def _require_list(value: Any, label: str, non_empty: bool = False) -> List[Any]:
    if not isinstance(value, list):
        raise EnvironmentAssetError(f"{label} must be a list")
    if non_empty and not value:
        raise EnvironmentAssetError(f"{label} must not be empty")
    return value


def _require_text(mapping: Dict[str, Any], field: str, label: str) -> str:
    value = mapping.get(field)
    if not isinstance(value, str) or not value.strip():
        raise EnvironmentAssetError(f"{label} missing non-empty {field!r}")
    return value


def _require_int(mapping: Dict[str, Any], field: str, label: str, minimum: int = 0) -> int:
    value = mapping.get(field)
    if isinstance(value, bool) or not isinstance(value, int) or value < minimum:
        raise EnvironmentAssetError(f"{label} {field!r} must be an integer >= {minimum}")
    return value


def _require_number(mapping: Dict[str, Any], field: str, label: str, minimum: float = 0.0) -> float:
    value = mapping.get(field)
    if isinstance(value, bool) or not isinstance(value, (int, float)) or float(value) <= minimum:
        raise EnvironmentAssetError(f"{label} {field!r} must be a number > {minimum}")
    return float(value)


def _require_hex_color(value: Any, label: str) -> str:
    if not isinstance(value, str) or not HEX_COLOR_PATTERN.match(value):
        raise EnvironmentAssetError(f"{label} must be a #rrggbb colour")
    return value


def _require_safe_relative(value: Any, label: str) -> Path:
    if not isinstance(value, str) or not value.strip():
        raise EnvironmentAssetError(f"{label} path must be a non-empty string")
    if "\\" in value or value.startswith("/") or re.match(r"^[A-Za-z]:", value):
        raise EnvironmentAssetError(f"{label} path must be repo-relative with '/' separators: {value!r}")
    relative = Path(value)
    if ".." in relative.parts or relative.is_absolute():
        raise EnvironmentAssetError(f"{label} path escapes the repository: {value!r}")
    return relative


def _require_license(mapping: Dict[str, Any], label: str) -> str:
    license_id = _require_text(mapping, "license", label)
    if license_id not in ALLOWED_LICENSES:
        raise EnvironmentAssetError(f"{label} license {license_id!r} is not permissive/CC0")
    return license_id


def _require_https_url(mapping: Dict[str, Any], field: str, label: str) -> str:
    url = _require_text(mapping, field, label)
    if not url.startswith("https://"):
        raise EnvironmentAssetError(f"{label} {field} must be an https URL")
    return url


def _require_authors(mapping: Dict[str, Any], label: str) -> List[str]:
    authors = _require_list(mapping.get("authors"), f"{label}.authors", non_empty=True)
    for index, author in enumerate(authors):
        if not isinstance(author, str) or not author.strip():
            raise EnvironmentAssetError(f"{label}.authors[{index}] must be a non-empty string")
    return [str(author) for author in authors]


def _require_tags(mapping: Dict[str, Any], label: str) -> List[str]:
    tags = _require_list(mapping.get("tags"), f"{label}.tags", non_empty=True)
    for index, tag in enumerate(tags):
        if not isinstance(tag, str) or not tag.strip():
            raise EnvironmentAssetError(f"{label}.tags[{index}] must be a non-empty string")
    return [str(tag) for tag in tags]


def _check_image_magic(path: Path, data: bytes, label: str) -> None:
    if path.suffix.lower() in {".jpg", ".jpeg"}:
        if not data.startswith(b"\xff\xd8\xff"):
            raise EnvironmentAssetError(f"{label} is not a valid JPEG file")
    elif path.suffix.lower() == ".png":
        if not data.startswith(b"\x89PNG\r\n\x1a\n"):
            raise EnvironmentAssetError(f"{label} is not a valid PNG file")
    else:
        raise EnvironmentAssetError(f"{label} has unsupported image extension {path.suffix!r}")


def _validate_file_entry(
    info: Any,
    *,
    label: str,
    repo_root: Path,
    required_prefix: Path,
    allowed_extensions: frozenset[str],
    max_single_bytes: int,
    seen_paths: set[str],
) -> Tuple[Path, int]:
    mapping = _require_mapping(info, label)
    rel_path = _require_safe_relative(mapping.get("path"), label)
    if required_prefix not in rel_path.parents and rel_path != required_prefix:
        raise EnvironmentAssetError(f"{label} must live under {required_prefix.as_posix()}")
    if rel_path.suffix.lower() not in allowed_extensions:
        raise EnvironmentAssetError(f"{label} has unsupported extension {rel_path.suffix!r}")
    rel_text = rel_path.as_posix()
    if rel_text in seen_paths:
        raise EnvironmentAssetError(f"duplicate asset file path {rel_text}")
    seen_paths.add(rel_text)
    expected_bytes = _require_int(mapping, "bytes", label, minimum=1)
    sha = _require_text(mapping, "sha256", label)
    if not SHA256_PATTERN.match(sha):
        raise EnvironmentAssetError(f"{label} sha256 must be 64 lowercase hex characters")
    if expected_bytes > max_single_bytes:
        raise EnvironmentAssetError(f"{label} exceeds max_single_file_bytes")
    full_path = repo_root / rel_path
    if not full_path.is_file():
        raise EnvironmentAssetError(f"{label} missing local file {rel_text}")
    actual_bytes = full_path.stat().st_size
    if actual_bytes != expected_bytes:
        raise EnvironmentAssetError(f"{label} byte size mismatch for {rel_text} (manifest {expected_bytes}, actual {actual_bytes})")
    if actual_bytes > max_single_bytes:
        raise EnvironmentAssetError(f"{label} local file exceeds max_single_file_bytes")
    if _sha256_file(full_path) != sha:
        raise EnvironmentAssetError(f"{label} sha256 mismatch for {rel_text}")
    with full_path.open("rb") as handle:
        head = handle.read(16)
    if head.lstrip().lower().startswith((b"<!doctype", b"<html")):
        raise EnvironmentAssetError(f"{label} looks like an HTML error page instead of an asset")
    if rel_path.suffix.lower() in {".jpg", ".jpeg", ".png"}:
        _check_image_magic(full_path, head, label)
    elif rel_path.suffix.lower() == ".gltf":
        try:
            gltf = json.loads(full_path.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError) as exc:
            raise EnvironmentAssetError(f"{label} invalid glTF JSON: {exc}") from exc
        meshes = gltf.get("meshes") if isinstance(gltf, dict) else None
        nodes = gltf.get("nodes") if isinstance(gltf, dict) else None
        if not isinstance(meshes, list) or not meshes or not isinstance(nodes, list) or not nodes:
            raise EnvironmentAssetError(f"{label} glTF must contain meshes and nodes")
    return rel_path, actual_bytes


def _validate_palette(data: Dict[str, Any]) -> None:
    palette = _require_mapping(data.get("palette"), "palette")
    if not palette:
        raise EnvironmentAssetError("palette must not be empty")
    for key, value in palette.items():
        if not isinstance(key, str) or not key.strip():
            raise EnvironmentAssetError("palette keys must be non-empty strings")
        _require_hex_color(value, f"palette[{key}]")


def _validate_budget(data: Dict[str, Any]) -> Dict[str, int]:
    budget = _require_mapping(data.get("budget"), "budget")
    max_total = _require_int(budget, "max_total_bytes", "budget", minimum=1)
    if max_total > MAX_BUDGET_BYTES:
        raise EnvironmentAssetError(f"budget.max_total_bytes must stay <= {MAX_BUDGET_BYTES} (200 MiB)")
    max_single = _require_int(budget, "max_single_file_bytes", "budget", minimum=1)
    max_dimension = _require_int(budget, "max_texture_dimension", "budget", minimum=256)
    if max_dimension > 2048:
        raise EnvironmentAssetError("budget.max_texture_dimension must stay <= 2048")
    resolution = _require_int(budget, "texture_resolution", "budget", minimum=256)
    if resolution > max_dimension:
        raise EnvironmentAssetError("budget.texture_resolution must be <= max_texture_dimension")
    return {
        "max_total_bytes": max_total,
        "max_single_file_bytes": max_single,
        "max_texture_dimension": max_dimension,
        "texture_resolution": resolution,
    }


def _validate_textures(
    data: Dict[str, Any],
    repo_root: Path,
    budget: Dict[str, int],
    seen_paths: set[str],
) -> Tuple[List[Dict[str, Any]], int]:
    textures = _require_list(data.get("textures"), "textures", non_empty=True)
    roles_map = _require_mapping(data.get("texture_roles"), "texture_roles")
    if not roles_map:
        raise EnvironmentAssetError("texture_roles must not be empty")
    entries_by_id: Dict[str, Dict[str, Any]] = {}
    entries_by_role: Dict[str, Dict[str, Any]] = {}
    total = 0
    for index, raw in enumerate(textures):
        label = f"textures[{index}]"
        entry = _require_mapping(raw, label)
        asset_id = _require_text(entry, "id", label)
        if not SAFE_ID_PATTERN.match(asset_id):
            raise EnvironmentAssetError(f"{label} id contains unsafe characters: {asset_id!r}")
        label = f"texture {asset_id}"
        if asset_id in entries_by_id:
            raise EnvironmentAssetError(f"duplicate texture id {asset_id}")
        role = _require_text(entry, "role", label)
        if not SAFE_ID_PATTERN.match(role):
            raise EnvironmentAssetError(f"{label} role contains unsafe characters: {role!r}")
        if role in entries_by_role:
            raise EnvironmentAssetError(f"duplicate texture role {role}")
        _require_text(entry, "name", label)
        _require_license(entry, label)
        _require_text(entry, "source", label)
        _require_https_url(entry, "source_url", label)
        _require_authors(entry, label)
        _require_tags(entry, label)
        resolution = _require_int(entry, "resolution", label, minimum=32)
        if resolution > budget["max_texture_dimension"]:
            raise EnvironmentAssetError(f"{label} resolution exceeds budget.max_texture_dimension")
        fallback_rel = _require_safe_relative(entry.get("fallback_texture"), f"{label}.fallback_texture")
        fallback_path = repo_root / fallback_rel
        if not fallback_path.is_file():
            raise EnvironmentAssetError(f"{label} fallback texture missing: {fallback_rel.as_posix()}")
        maps = _require_mapping(entry.get("maps"), f"{label}.maps")
        texture_prefix = ENVIRONMENT_RELATIVE_ROOT / "textures" / asset_id
        for map_name in REQUIRED_TEXTURE_MAPS:
            if map_name not in maps:
                raise EnvironmentAssetError(f"{label} missing required map {map_name!r}")
        for map_name, info in maps.items():
            if map_name not in REQUIRED_TEXTURE_MAPS and map_name not in OPTIONAL_TEXTURE_MAPS:
                raise EnvironmentAssetError(f"{label} has unknown map {map_name!r}")
            _, size = _validate_file_entry(
                info,
                label=f"{label}.maps.{map_name}",
                repo_root=repo_root,
                required_prefix=texture_prefix,
                allowed_extensions=frozenset({".jpg", ".jpeg", ".png"}),
                max_single_bytes=budget["max_single_file_bytes"],
                seen_paths=seen_paths,
            )
            total += size
        entries_by_id[asset_id] = entry
        entries_by_role[role] = entry
    for role, texture_id in roles_map.items():
        if not isinstance(role, str) or not isinstance(texture_id, str):
            raise EnvironmentAssetError("texture_roles entries must map strings to strings")
        if texture_id not in entries_by_id:
            raise EnvironmentAssetError(f"texture_roles[{role}] references unknown texture {texture_id!r}")
        if entries_by_id[texture_id].get("role") != role:
            raise EnvironmentAssetError(f"texture_roles[{role}] does not match texture role for {texture_id}")
    if set(roles_map.keys()) != set(entries_by_role.keys()):
        raise EnvironmentAssetError("texture_roles must list every texture role exactly once")
    return [entries_by_id[key] for key in sorted(entries_by_id, key=lambda item: str(entries_by_id[item]["role"]))], total


def _validate_world_mappings(data: Dict[str, Any], roles: set[str]) -> None:
    world_roles = _require_mapping(data.get("world_texture_roles"), "world_texture_roles")
    if not world_roles:
        raise EnvironmentAssetError("world_texture_roles must not be empty")
    for key, role in world_roles.items():
        if not isinstance(key, str) or not key.strip() or not isinstance(role, str) or role not in roles:
            raise EnvironmentAssetError(f"world_texture_roles[{key!r}] references an unknown role")
    themes = _require_mapping(data.get("sector_themes"), "sector_themes")
    if not themes:
        raise EnvironmentAssetError("sector_themes must not be empty")
    for profile, raw_theme in themes.items():
        theme = _require_mapping(raw_theme, f"sector_themes[{profile}]")
        _require_text(theme, "label", f"sector_themes[{profile}]")
        _require_text(theme, "density", f"sector_themes[{profile}]")
        palette_roles = _require_list(theme.get("palette"), f"sector_themes[{profile}].palette", non_empty=True)
        for index, role in enumerate(palette_roles):
            if not isinstance(role, str) or role not in roles:
                raise EnvironmentAssetError(f"sector_themes[{profile}].palette[{index}] references unknown role")


def _validate_models(
    data: Dict[str, Any],
    repo_root: Path,
    budget: Dict[str, int],
    seen_paths: set[str],
) -> Tuple[List[Dict[str, Any]], int, Tuple[str, ...]]:
    models = _require_list(data.get("models"), "models", non_empty=True)
    entries_by_id: Dict[str, Dict[str, Any]] = {}
    categories: set[str] = set()
    total = 0
    for index, raw in enumerate(models):
        label = f"models[{index}]"
        entry = _require_mapping(raw, label)
        model_id = _require_text(entry, "id", label)
        if not SAFE_ID_PATTERN.match(model_id):
            raise EnvironmentAssetError(f"{label} id contains unsafe characters: {model_id!r}")
        label = f"model {model_id}"
        if model_id in entries_by_id:
            raise EnvironmentAssetError(f"duplicate model id {model_id}")
        category = _require_text(entry, "category", label)
        if not SAFE_ID_PATTERN.match(category):
            raise EnvironmentAssetError(f"{label} category contains unsafe characters: {category!r}")
        categories.add(category)
        _require_text(entry, "name", label)
        _require_license(entry, label)
        _require_text(entry, "source", label)
        _require_https_url(entry, "source_url", label)
        _require_authors(entry, label)
        _require_tags(entry, label)
        _require_text(entry, "fallback_model", label)
        _require_int(entry, "source_polycount", label, minimum=0)
        _require_number(entry, "scale_hint", label, minimum=0.0)
        target_height = _require_number(entry, "target_height_m", label, minimum=0.0)
        if target_height > 30.0:
            raise EnvironmentAssetError(f"{label} target_height_m is implausibly large")
        assembly = _require_text(entry, "assembly", label)
        if assembly not in ALLOWED_MODEL_ASSEMBLY:
            raise EnvironmentAssetError(f"{label} assembly must be one of {sorted(ALLOWED_MODEL_ASSEMBLY)}")
        collider = _require_text(entry, "collider", label)
        if collider not in ALLOWED_COLLIDERS:
            raise EnvironmentAssetError(f"{label} collider must be one of {sorted(ALLOWED_COLLIDERS)}")
        collision_mode = _require_text(entry, "collision", label)
        if collision_mode not in ALLOWED_COLLISION_MODES:
            raise EnvironmentAssetError(f"{label} collision must be one of {sorted(ALLOWED_COLLISION_MODES)}")
        if (collider == "none") != (collision_mode == "none"):
            raise EnvironmentAssetError(f"{label} collider and collision mode disagree")
        _require_hex_color(entry.get("material_tint"), f"{label}.material_tint")
        entry_rel = _require_safe_relative(entry.get("entry"), f"{label}.entry")
        model_prefix = ENVIRONMENT_RELATIVE_ROOT / "models" / model_id
        if model_prefix not in entry_rel.parents or entry_rel.suffix.lower() != ".gltf":
            raise EnvironmentAssetError(f"{label} entry must be a .gltf under {model_prefix.as_posix()}")
        files = _require_list(entry.get("files"), f"{label}.files", non_empty=True)
        listed_paths: set[str] = set()
        file_total = 0
        for file_index, info in enumerate(files):
            rel_path, size = _validate_file_entry(
                info,
                label=f"{label}.files[{file_index}]",
                repo_root=repo_root,
                required_prefix=model_prefix,
                allowed_extensions=frozenset({".gltf", ".bin", ".jpg", ".jpeg", ".png"}),
                max_single_bytes=budget["max_single_file_bytes"],
                seen_paths=seen_paths,
            )
            listed_paths.add(rel_path.as_posix())
            file_total += size
        if entry_rel.as_posix() not in listed_paths:
            raise EnvironmentAssetError(f"{label} entry {entry_rel.as_posix()} is missing from files")
        model_dir = repo_root / model_prefix
        actual_paths = {
            path.relative_to(repo_root).as_posix()
            for path in model_dir.rglob("*")
            if path.is_file() and path.suffix.lower() not in IGNORED_SUFFIXES
        }
        if actual_paths != listed_paths:
            extra = sorted(actual_paths - listed_paths)
            missing = sorted(listed_paths - actual_paths)
            raise EnvironmentAssetError(f"{label} files list does not match local directory (extra={extra}, missing={missing})")
        total += file_total
        entries_by_id[model_id] = entry
    return [entries_by_id[key] for key in sorted(entries_by_id)], total, tuple(sorted(categories))


def validate_environment_manifest(data: Any, repo_root: Optional[Path] = None) -> EnvironmentAssetSummary:
    """Validate the environment asset manifest and every local file/hash it lists."""
    root = Path(repo_root) if repo_root is not None else REPO_ROOT
    manifest = _require_mapping(data, "environment manifest")
    if manifest.get("schema_version") != 1:
        raise EnvironmentAssetError("environment manifest schema_version must be 1")
    policy = _require_text(manifest, "license_policy", "manifest")
    if policy not in ALLOWED_LICENSES:
        raise EnvironmentAssetError(f"manifest license_policy {policy!r} is not permissive/CC0")
    source = _require_mapping(manifest.get("source"), "source")
    _require_text(source, "site", "source")
    _require_https_url(source, "url", "source")
    _require_text(manifest, "generated", "manifest")
    _require_text(manifest, "fallback_policy", "manifest")
    budget = _validate_budget(manifest)
    _validate_palette(manifest)
    seen_paths: set[str] = set()
    textures, texture_total = _validate_textures(manifest, root, budget, seen_paths)
    roles = {str(entry["role"]) for entry in textures}
    _validate_world_mappings(manifest, roles)
    models, model_total, categories = _validate_models(manifest, root, budget, seen_paths)
    total_bytes = texture_total + model_total
    if total_bytes > budget["max_total_bytes"]:
        raise EnvironmentAssetError(f"environment assets exceed budget ({total_bytes} > {budget['max_total_bytes']} bytes)")
    env_root = root / ENVIRONMENT_RELATIVE_ROOT
    if env_root.is_dir():
        actual_total = sum(
            path.stat().st_size
            for path in env_root.rglob("*")
            if path.is_file() and path.suffix.lower() not in IGNORED_SUFFIXES
        )
        if actual_total > budget["max_total_bytes"]:
            raise EnvironmentAssetError(f"local environment directory exceeds budget ({actual_total} bytes)")
    return EnvironmentAssetSummary(
        texture_count=len(textures),
        model_count=len(models),
        texture_roles=tuple(sorted(roles)),
        model_categories=categories,
        total_bytes=total_bytes,
        max_total_bytes=budget["max_total_bytes"],
    )


def load_environment_assets(
    manifest_path: Optional[Path] = None,
    repo_root: Optional[Path] = None,
) -> EnvironmentAssetSummary:
    """Load and validate the committed environment asset manifest."""
    root = Path(repo_root) if repo_root is not None else REPO_ROOT
    path = Path(manifest_path) if manifest_path is not None else root / MANIFEST_RELATIVE_PATH
    if not path.is_file():
        raise EnvironmentAssetError(f"Environment asset manifest not found: {path}")
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        raise EnvironmentAssetError(f"Invalid environment asset manifest {path}: {exc}") from exc
    return validate_environment_manifest(data, repo_root=root)
