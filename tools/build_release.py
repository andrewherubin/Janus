"""Build and verify reproducible versioned Janus release artifacts.

Stdlib-only local packaging tool: creates a deterministic ZIP plus a JSON
manifest and SHA-256 checksum file for a release version. Release versions are
not stored in repository files: pass ``--version`` (auto-release does this) or
fall back to the repo ``VERSION`` file / latest release tag when present. No
network access, third-party packages, or Godot install are required.
"""

from __future__ import annotations

import argparse
import hashlib
import io
import json
import os
import re
import subprocess
import sys
import zipfile
from dataclasses import dataclass
from pathlib import Path
from typing import Dict, Iterable, List, Optional, Sequence, Tuple

try:
    import release_version
except ImportError:  # pragma: no cover - package import fallback
    from tools import release_version  # type: ignore

REPO_ROOT = Path(__file__).resolve().parents[1]

MANIFEST_FORMAT = "janus-release-manifest"
MANIFEST_SCHEMA_VERSION = 1
CHECKSUMS_FILENAME = "SHA256SUMS.txt"
ARCHIVE_TIMESTAMP_TEXT = "1980-01-01T00:00:00Z"
ZIP_FIXED_DATE_TIME = (1980, 1, 1, 0, 0, 0)
ZIP_FIXED_CREATE_SYSTEM = 3
ZIP_FIXED_EXTERNAL_ATTR = (0o100644 << 16)
ZIP_COMPRESSION_LEVEL = 9

REQUIRED_SOURCE_FILES = ("project.godot",)
REQUIRED_RELEASE_FILES = ("VERSION", "project.godot")

EXCLUDED_DIRS = frozenset(
    {
        ".git",
        ".godot",
        ".venv",
        ".worktrees",
        "dist",
        "__pycache__",
        ".pytest_cache",
        "htmlcov",
    }
)
EXCLUDED_FILES = frozenset({".coverage", ".DS_Store"})
EXCLUDED_SUFFIXES = (".import", ".pyc", ".pyo", ".pyd", ".tmp")

_VERSION_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._+-]*$")
_CHECKSUM_LINE_RE = re.compile(r"^([0-9a-f]{64})  (.+)$")
_SHA256_RE = re.compile(r"^[0-9a-f]{64}$")


class ReleaseError(Exception):
    """Raised when release artifacts cannot be built or verified."""


@dataclass(frozen=True)
class ReleaseArtifacts:
    version: str
    out_dir: Path
    package_path: Path
    manifest_path: Path
    checksums_path: Path
    manifest: Dict[str, object]


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def normalize_version(version: str, *, from_file: bool = False) -> str:
    normalized = str(version).strip()
    if not normalized:
        if from_file:
            raise ReleaseError("VERSION file is empty")
        raise ReleaseError("VERSION is empty")
    if not _VERSION_RE.match(normalized):
        raise ReleaseError(f"VERSION contains unsupported characters: {normalized!r}")
    return normalized


def read_version(repo_root: Path, version_override: Optional[str] = None) -> str:
    if version_override is not None:
        return normalize_version(version_override, from_file=False)
    version_path = Path(repo_root) / "VERSION"
    if version_path.is_file():
        return normalize_version(version_path.read_text(encoding="utf-8"), from_file=True)
    latest_tag_version = release_version.latest_release_version(
        release_version.git_tags(Path(repo_root))
    )
    if latest_tag_version is not None:
        return normalize_version(latest_tag_version, from_file=False)
    raise ReleaseError(
        f"VERSION file not found: {version_path} "
        "(pass --version or add a v<version> release tag)"
    )


def resolve_out_dir(repo_root: Path, out_dir: Optional[Path]) -> Path:
    if out_dir is None:
        return (Path(repo_root) / "dist").resolve()
    candidate = Path(out_dir)
    if not candidate.is_absolute():
        candidate = Path(repo_root) / candidate
    return candidate.resolve()


def _run_git(repo_root: Path, *args: str) -> Optional[subprocess.CompletedProcess]:
    try:
        return subprocess.run(
            ["git", "-C", str(repo_root), *args],
            capture_output=True,
            check=False,
        )
    except OSError:
        return None


def _git_toplevel(repo_root: Path) -> Optional[Path]:
    proc = _run_git(repo_root, "rev-parse", "--show-toplevel")
    if proc is None or proc.returncode != 0:
        return None
    raw = proc.stdout.decode("utf-8", errors="replace").strip()
    if not raw:
        return None
    try:
        top = Path(raw).resolve()
    except OSError:
        return None
    if os.path.normcase(str(top)) != os.path.normcase(str(repo_root.resolve())):
        return None
    return top


def _is_excluded(relative: Path) -> bool:
    parts = relative.parts
    if any(part in EXCLUDED_DIRS for part in parts):
        return True
    if relative.name in EXCLUDED_FILES:
        return True
    for suffix in EXCLUDED_SUFFIXES:
        if relative.name.endswith(suffix):
            return True
    return False


def _is_under(path: Path, parent: Path) -> bool:
    try:
        resolved = path.resolve()
        root = parent.resolve()
    except OSError:
        return False
    return resolved == root or root in resolved.parents


def list_release_files(
    repo_root: Path,
    out_dir: Optional[Path] = None,
) -> List[str]:
    repo_root = Path(repo_root).resolve()
    out_resolved = Path(out_dir).resolve() if out_dir is not None else None
    collected: List[str] = []

    if _git_toplevel(repo_root) is not None:
        proc = _run_git(repo_root, "ls-files", "-z")
        if proc is not None and proc.returncode == 0:
            for raw in proc.stdout.split(b"\0"):
                if not raw:
                    continue
                relative = Path(os.fsdecode(raw))
                if relative.is_absolute() or ".." in relative.parts:
                    continue
                if _is_excluded(relative):
                    continue
                full = repo_root / relative
                if not full.is_file():
                    continue
                if out_resolved is not None and _is_under(full, out_resolved):
                    continue
                collected.append(relative.as_posix())
            return sorted(set(collected))

    for dirpath, dirnames, filenames in os.walk(repo_root):
        current = Path(dirpath)
        kept_dirs: List[str] = []
        for name in sorted(dirnames):
            if name in EXCLUDED_DIRS:
                continue
            candidate = current / name
            if out_resolved is not None and _is_under(candidate, out_resolved):
                continue
            kept_dirs.append(name)
        dirnames[:] = kept_dirs
        for name in sorted(filenames):
            full = current / name
            if not full.is_file():
                continue
            relative = full.relative_to(repo_root)
            if _is_excluded(relative):
                continue
            if out_resolved is not None and _is_under(full, out_resolved):
                continue
            collected.append(relative.as_posix())
    return sorted(set(collected))


def _source_metadata(repo_root: Path) -> Dict[str, object]:
    if _git_toplevel(repo_root) is None:
        return {
            "source_state": "unavailable",
            "source_commit": None,
            "source_dirty": None,
        }
    head = _run_git(repo_root, "rev-parse", "HEAD")
    commit: Optional[str] = None
    if head is not None and head.returncode == 0:
        candidate = head.stdout.decode("utf-8", errors="replace").strip()
        if candidate:
            commit = candidate
    status = _run_git(repo_root, "status", "--porcelain")
    dirty: Optional[bool] = None
    if status is not None and status.returncode == 0:
        dirty = bool(status.stdout.strip())
    if commit is None or dirty is None:
        return {
            "source_state": "unavailable",
            "source_commit": None,
            "source_dirty": None,
        }
    return {
        "source_state": "dirty" if dirty else "clean",
        "source_commit": commit,
        "source_dirty": dirty,
    }


def _build_zip_bytes(entries: Sequence[Tuple[str, bytes]]) -> bytes:
    buffer = io.BytesIO()
    with zipfile.ZipFile(
        buffer,
        mode="w",
        compression=zipfile.ZIP_DEFLATED,
        compresslevel=ZIP_COMPRESSION_LEVEL,
    ) as archive:
        archive.comment = b""
        for name, data in entries:
            info = zipfile.ZipInfo(filename=name, date_time=ZIP_FIXED_DATE_TIME)
            info.compress_type = zipfile.ZIP_DEFLATED
            info.create_system = ZIP_FIXED_CREATE_SYSTEM
            info.external_attr = ZIP_FIXED_EXTERNAL_ATTR
            info.internal_attr = 0
            info.extra = b""
            info.comment = b""
            info.flag_bits = 0
            archive.writestr(
                info,
                data,
                compress_type=zipfile.ZIP_DEFLATED,
                compresslevel=ZIP_COMPRESSION_LEVEL,
            )
    return buffer.getvalue()


def _serialize_manifest(manifest: Dict[str, object]) -> bytes:
    text = json.dumps(manifest, indent=2, sort_keys=True, ensure_ascii=False) + "\n"
    return text.encode("utf-8")


def _serialize_checksums(entries: Iterable[Tuple[str, str]]) -> bytes:
    lines = sorted(entries)
    text = "".join(f"{digest}  {name}\n" for name, digest in lines)
    return text.encode("utf-8")


def _write_atomic(path: Path, data: bytes) -> None:
    temp_path = path.with_name(f"{path.name}.tmp")
    temp_path.write_bytes(data)
    os.replace(temp_path, path)


def artifact_names(version: str) -> Tuple[str, str, str]:
    return (
        f"Janus-{version}.zip",
        f"Janus-{version}.json",
        CHECKSUMS_FILENAME,
    )


def build_release(
    repo_root: Path,
    out_dir: Optional[Path] = None,
    version_override: Optional[str] = None,
) -> ReleaseArtifacts:
    repo_root = Path(repo_root).resolve()
    if not repo_root.is_dir():
        raise ReleaseError(f"repository root not found: {repo_root}")
    version = read_version(repo_root, version_override)
    resolved_out = resolve_out_dir(repo_root, out_dir)
    relative_files = list_release_files(repo_root, resolved_out)
    relative_set = set(relative_files)
    missing_required = [
        name for name in REQUIRED_SOURCE_FILES if name not in relative_set
    ]
    if missing_required:
        raise ReleaseError(
            "release package is missing required files: "
            + ", ".join(missing_required)
        )
    if "VERSION" not in relative_set:
        relative_files = sorted([*relative_files, "VERSION"])

    entries: List[Tuple[str, bytes]] = []
    file_records: List[Dict[str, object]] = []
    version_bytes = (version + "\n").encode("utf-8")
    for relative in relative_files:
        if relative == "VERSION":
            data = version_bytes
        else:
            data = (repo_root / relative).read_bytes()
        entries.append((relative, data))
        file_records.append(
            {
                "path": relative,
                "size": len(data),
                "sha256": sha256_bytes(data),
            }
        )

    package_name, manifest_name, _ = artifact_names(version)
    package_bytes = _build_zip_bytes(entries)
    package_sha = sha256_bytes(package_bytes)
    source = _source_metadata(repo_root)
    manifest: Dict[str, object] = {
        "schema_version": MANIFEST_SCHEMA_VERSION,
        "format": MANIFEST_FORMAT,
        "version": version,
        "reproducible": True,
        "archive_timestamp": ARCHIVE_TIMESTAMP_TEXT,
        "file_count": len(file_records),
        "total_file_bytes": sum(int(record["size"]) for record in file_records),
        "package": {
            "filename": package_name,
            "size": len(package_bytes),
            "sha256": package_sha,
        },
        "files": file_records,
    }
    manifest.update(source)
    manifest_bytes = _serialize_manifest(manifest)
    manifest_sha = sha256_bytes(manifest_bytes)
    checksums_bytes = _serialize_checksums(
        [
            (package_name, package_sha),
            (manifest_name, manifest_sha),
        ]
    )

    resolved_out.mkdir(parents=True, exist_ok=True)
    package_path = resolved_out / package_name
    manifest_path = resolved_out / manifest_name
    checksums_path = resolved_out / CHECKSUMS_FILENAME
    _write_atomic(package_path, package_bytes)
    _write_atomic(manifest_path, manifest_bytes)
    _write_atomic(checksums_path, checksums_bytes)
    return ReleaseArtifacts(
        version=version,
        out_dir=resolved_out,
        package_path=package_path,
        manifest_path=manifest_path,
        checksums_path=checksums_path,
        manifest=manifest,
    )


def parse_checksums(text: str) -> Dict[str, str]:
    entries: Dict[str, str] = {}
    for line in text.splitlines():
        match = _CHECKSUM_LINE_RE.match(line)
        if not match:
            raise ReleaseError(f"invalid checksum line: {line!r}")
        digest, filename = match.groups()
        if filename in entries:
            raise ReleaseError(f"duplicate checksum entry: {filename}")
        entries[filename] = digest
    return entries


def _require_str(value: object, label: str) -> str:
    if not isinstance(value, str) or not value:
        raise ReleaseError(f"manifest field {label} must be a non-empty string")
    return value


def _require_int(value: object, label: str) -> int:
    if type(value) is not int or value < 0:
        raise ReleaseError(f"manifest field {label} must be a non-negative integer")
    return value


def _validate_manifest_header(manifest: object, version: str) -> Dict[str, object]:
    if not isinstance(manifest, dict):
        raise ReleaseError("manifest root must be a JSON object")
    schema_version = manifest.get("schema_version")
    if type(schema_version) is not int or schema_version != MANIFEST_SCHEMA_VERSION:
        raise ReleaseError(
            f"unsupported manifest schema_version: {schema_version!r}"
        )
    if manifest.get("format") != MANIFEST_FORMAT:
        raise ReleaseError(f"unexpected manifest format: {manifest.get('format')!r}")
    if manifest.get("version") != version:
        raise ReleaseError(
            f"manifest version {manifest.get('version')!r} does not match release version {version!r}"
        )
    if manifest.get("reproducible") is not True:
        raise ReleaseError("manifest must declare reproducible=true")
    if manifest.get("archive_timestamp") != ARCHIVE_TIMESTAMP_TEXT:
        raise ReleaseError(
            f"manifest archive_timestamp must be {ARCHIVE_TIMESTAMP_TEXT!r}"
        )

    state = manifest.get("source_state")
    commit = manifest.get("source_commit")
    dirty = manifest.get("source_dirty")
    if state not in {"clean", "dirty", "unavailable"}:
        raise ReleaseError(f"invalid manifest source_state: {state!r}")
    if state == "unavailable":
        if commit is not None or dirty is not None:
            raise ReleaseError(
                "unavailable source state must have null commit and dirty fields"
            )
    else:
        _require_str(commit, "source_commit")
        if type(dirty) is not bool:
            raise ReleaseError("manifest field source_dirty must be a boolean")
        if state == "clean" and dirty:
            raise ReleaseError("source_state clean conflicts with source_dirty=true")
        if state == "dirty" and not dirty:
            raise ReleaseError("source_state dirty conflicts with source_dirty=false")
    return manifest


def _validate_manifest_files(
    manifest: Dict[str, object],
) -> List[Dict[str, object]]:
    files = manifest.get("files")
    if not isinstance(files, list) or not files:
        raise ReleaseError("manifest files must be a non-empty list")
    record_list: List[Dict[str, object]] = []
    seen_paths: set[str] = set()
    previous = ""
    for index, raw_record in enumerate(files):
        if not isinstance(raw_record, dict):
            raise ReleaseError(f"manifest files[{index}] must be an object")
        path = _require_str(raw_record.get("path"), f"files[{index}].path")
        if path.startswith("/") or "\\" in path:
            raise ReleaseError(f"invalid release path: {path!r}")
        relative = Path(path)
        if relative.is_absolute() or ".." in relative.parts or relative.as_posix() != path:
            raise ReleaseError(f"invalid release path: {path!r}")
        if _is_excluded(relative):
            raise ReleaseError(f"excluded path present in manifest: {path!r}")
        if path in seen_paths:
            raise ReleaseError(f"duplicate manifest file path: {path!r}")
        if path <= previous:
            raise ReleaseError("manifest files must be sorted by path")
        previous = path
        seen_paths.add(path)
        size = _require_int(raw_record.get("size"), f"files[{index}].size")
        digest = raw_record.get("sha256")
        if not isinstance(digest, str) or not _SHA256_RE.match(digest):
            raise ReleaseError(f"manifest files[{index}].sha256 is not a SHA-256 hex digest")
        record_list.append({"path": path, "size": size, "sha256": digest})

    missing_required = [
        name for name in REQUIRED_RELEASE_FILES if name not in seen_paths
    ]
    if missing_required:
        raise ReleaseError(
            "manifest is missing required files: " + ", ".join(missing_required)
        )
    file_count = _require_int(manifest.get("file_count"), "file_count")
    if file_count != len(record_list):
        raise ReleaseError("manifest file_count does not match files length")
    total_bytes = _require_int(manifest.get("total_file_bytes"), "total_file_bytes")
    if total_bytes != sum(int(record["size"]) for record in record_list):
        raise ReleaseError("manifest total_file_bytes does not match files")
    return record_list


def _verify_zip(
    package_bytes: bytes,
    manifest: Dict[str, object],
    record_list: Sequence[Dict[str, object]],
    version: str,
) -> None:
    package = manifest.get("package")
    if not isinstance(package, dict):
        raise ReleaseError("manifest package must be an object")
    package_name = manifest.get("version")
    expected_name = f"Janus-{package_name}.zip"
    if package.get("filename") != expected_name:
        raise ReleaseError("manifest package filename is incorrect")
    if _require_int(package.get("size"), "package.size") != len(package_bytes):
        raise ReleaseError("manifest package size does not match archive")
    package_sha = package.get("sha256")
    if not isinstance(package_sha, str) or not _SHA256_RE.match(package_sha):
        raise ReleaseError("manifest package sha256 is not a SHA-256 hex digest")
    if package_sha != sha256_bytes(package_bytes):
        raise ReleaseError("manifest package sha256 does not match archive")

    try:
        with zipfile.ZipFile(io.BytesIO(package_bytes), mode="r") as archive:
            bad_member = archive.testzip()
            if bad_member is not None:
                raise ReleaseError(f"archive CRC failure for {bad_member}")
            infos = archive.infolist()
            names = [info.filename for info in infos]
            if len(names) != len(set(names)):
                raise ReleaseError("archive contains duplicate entries")
            if any(name.endswith("/") for name in names):
                raise ReleaseError("archive must not contain directory entries")
            for info in infos:
                if info.date_time != ZIP_FIXED_DATE_TIME:
                    raise ReleaseError(f"non-deterministic timestamp for {info.filename}")
                if info.create_system != ZIP_FIXED_CREATE_SYSTEM:
                    raise ReleaseError(f"non-deterministic create_system for {info.filename}")
                if info.external_attr != ZIP_FIXED_EXTERNAL_ATTR:
                    raise ReleaseError(f"non-deterministic permissions for {info.filename}")
                if info.compress_type != zipfile.ZIP_DEFLATED:
                    raise ReleaseError(f"non-deterministic compression for {info.filename}")
                if info.extra or info.comment:
                    raise ReleaseError(f"unexpected metadata for {info.filename}")

            expected_paths = [str(record["path"]) for record in record_list]
            if names != expected_paths:
                raise ReleaseError("archive entries do not match manifest files")
            for info, record in zip(infos, record_list):
                data = archive.read(info)
                if len(data) != record["size"]:
                    raise ReleaseError(f"file size mismatch for {info.filename}")
                if sha256_bytes(data) != record["sha256"]:
                    raise ReleaseError(f"file checksum mismatch for {info.filename}")
            version_bytes = archive.read("VERSION")
            if version_bytes.decode("utf-8").strip() != version:
                raise ReleaseError("packaged VERSION does not match manifest version")
    except zipfile.BadZipFile as exc:
        raise ReleaseError(f"invalid release archive: {exc}") from exc


def verify_release(
    repo_root: Path,
    out_dir: Optional[Path] = None,
    version_override: Optional[str] = None,
) -> Dict[str, object]:
    repo_root = Path(repo_root).resolve()
    if not repo_root.is_dir():
        raise ReleaseError(f"repository root not found: {repo_root}")
    version = read_version(repo_root, version_override)
    resolved_out = resolve_out_dir(repo_root, out_dir)
    package_name, manifest_name, checksums_name = artifact_names(version)
    package_path = resolved_out / package_name
    manifest_path = resolved_out / manifest_name
    checksums_path = resolved_out / checksums_name
    for required_path in (package_path, manifest_path, checksums_path):
        if not required_path.is_file():
            raise ReleaseError(f"missing release artifact: {required_path.name}")

    checksums_raw = checksums_path.read_bytes()
    if b"\r" in checksums_raw:
        raise ReleaseError("checksums file must use LF line endings")
    try:
        checksums_text = checksums_raw.decode("utf-8")
    except UnicodeDecodeError as exc:
        raise ReleaseError(f"checksums file is not UTF-8: {exc}") from exc
    checksums = parse_checksums(checksums_text)
    expected_names = {package_name, manifest_name}
    if set(checksums) != expected_names:
        raise ReleaseError(
            "checksums file must cover exactly the package and manifest artifacts"
        )

    package_bytes = package_path.read_bytes()
    manifest_bytes = manifest_path.read_bytes()
    package_sha = sha256_bytes(package_bytes)
    manifest_sha = sha256_bytes(manifest_bytes)
    if checksums[package_name] != package_sha:
        raise ReleaseError("checksum mismatch for release package")
    if checksums[manifest_name] != manifest_sha:
        raise ReleaseError("checksum mismatch for release manifest")

    try:
        manifest_raw = json.loads(manifest_bytes.decode("utf-8"))
    except (UnicodeDecodeError, json.JSONDecodeError) as exc:
        raise ReleaseError(f"manifest is not valid UTF-8 JSON: {exc}") from exc
    manifest = _validate_manifest_header(manifest_raw, version)
    record_list = _validate_manifest_files(manifest)
    package = manifest.get("package")
    if not isinstance(package, dict) or package.get("filename") != package_name:
        raise ReleaseError("manifest package filename does not match artifacts")
    _verify_zip(package_bytes, manifest, record_list, version)
    return manifest


def main(argv: Optional[Sequence[str]] = None) -> int:
    parser = argparse.ArgumentParser(
        description="Build or verify reproducible versioned Janus release artifacts."
    )
    parser.add_argument(
        "--repo-root",
        default=str(REPO_ROOT),
        help="Repository root (default: tool repository root)",
    )
    parser.add_argument(
        "--out-dir",
        default=None,
        help="Output directory (default: <repo-root>/dist)",
    )
    parser.add_argument(
        "--verify",
        action="store_true",
        help="Verify artifacts already present in the output directory",
    )
    parser.add_argument(
        "--version",
        default=None,
        help="Release version (used for auto-release builds; generated VERSION is injected into the package)",
    )
    args = parser.parse_args(list(argv) if argv is not None else None)
    repo_root = Path(args.repo_root)
    out_dir = Path(args.out_dir) if args.out_dir else None
    version_override = args.version
    try:
        if args.verify:
            manifest = verify_release(repo_root, out_dir, version_override=version_override)
            resolved_out = resolve_out_dir(repo_root, out_dir)
            package_name = f"Janus-{manifest['version']}.zip"
            print(
                f"PASS release verification version={manifest['version']} "
                f"package={package_name} files={manifest['file_count']} "
                f"out={resolved_out}"
            )
        else:
            artifacts = build_release(repo_root, out_dir, version_override=version_override)
            print(
                f"PASS release build version={artifacts.version} "
                f"package={artifacts.package_path.name} "
                f"files={artifacts.manifest['file_count']} out={artifacts.out_dir}"
            )
    except ReleaseError as exc:
        print(f"FAIL release: {exc}")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
