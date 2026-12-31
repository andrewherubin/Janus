"""Tests for versioned release packaging and manifests (tools/build_release.py)."""

from __future__ import annotations

import hashlib
import io
import json
import shutil
import subprocess
import sys
import zipfile
from pathlib import Path
from typing import Dict, List

import pytest

REPO_ROOT = Path(__file__).resolve().parents[4]
TOOLS_DIR = REPO_ROOT / "tools"
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import build_release as release  # noqa: E402

VERSION = "1.2.3-rc.1"
EXPECTED_TRACKED = [
    "LICENSE",
    "README.md",
    "VERSION",
    "game/assets/models/a.obj",
    "game/data/content.json",
    "game/src/ui/menu.gd.uid",
    "game/tests/unit/test_example.py",
    "project.godot",
    "tools/example.py",
]


def _write(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8", newline="\n")


def _make_repo(tmp_path: Path, name: str = "repo") -> Path:
    repo = tmp_path / name
    repo.mkdir()
    _write(repo / "VERSION", VERSION + "\n")
    _write(repo / "project.godot", "config_version=5\n")
    _write(repo / "README.md", "# Janus\n")
    _write(repo / "LICENSE", "MIT\n")
    _write(repo / "game/data/content.json", '{"items": []}\n')
    _write(repo / "game/assets/models/a.obj", "v 0 0 0\n")
    _write(repo / "game/src/ui/menu.gd.uid", "uid://example\n")
    _write(repo / "game/tests/unit/test_example.py", "def test_ok():\n    assert True\n")
    _write(repo / "tools/example.py", "print('ok')\n")
    return repo


def _add_noise(repo: Path) -> None:
    _write(repo / ".git/HEAD", "ref: refs/heads/main\n")
    _write(repo / ".godot/imported/cache.bin", "cache")
    _write(repo / ".venv/lib/site.py", "ignored")
    _write(repo / ".worktrees/other/VERSION", "0.0.0\n")
    _write(repo / "dist/Janus-old.zip", "old")
    _write(repo / "game/src/__pycache__/menu.cpython-313.pyc", "bytecode")
    _write(repo / ".pytest_cache/README.md", "cache")
    _write(repo / "game/assets/models/a.obj.import", "[remap]\n")
    _write(repo / "game/assets/models/generated.png.import", "[remap]\n")
    _write(repo / "htmlcov/index.html", "coverage")
    _write(repo / ".coverage", "coverage")


def _hash_file(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def _rewrite_checksums(out_dir: Path, version: str) -> None:
    package_name, manifest_name, _ = release.artifact_names(version)
    lines = sorted(
        [
            (package_name, _hash_file(out_dir / package_name)),
            (manifest_name, _hash_file(out_dir / manifest_name)),
        ]
    )
    text = "".join(f"{digest}  {name}\n" for name, digest in lines)
    (out_dir / release.CHECKSUMS_FILENAME).write_bytes(text.encode("utf-8"))


def _git(repo: Path, *args: str) -> subprocess.CompletedProcess:
    return subprocess.run(
        ["git", "-C", str(repo), *args],
        capture_output=True,
        text=True,
        check=True,
    )


def _init_git_repo(repo: Path, files: List[str]) -> None:
    _git(repo, "init", "-q")
    _git(repo, "config", "user.email", "tests@example.invalid")
    _git(repo, "config", "user.name", "Janus Tests")
    _git(repo, "config", "commit.gpgsign", "false")
    for relative in files:
        _git(repo, "add", relative)
    _git(repo, "commit", "-q", "-m", "fixture")


def test_fallback_build_is_reproducible_and_deterministic(tmp_path):
    repo = _make_repo(tmp_path)
    _add_noise(repo)
    out_a = tmp_path / "out-a"
    out_b = tmp_path / "out-b"

    first = release.build_release(repo, out_a)
    second = release.build_release(repo, out_b)

    assert first.version == VERSION
    assert first.package_path.name == f"Janus-{VERSION}.zip"
    assert first.manifest_path.name == f"Janus-{VERSION}.json"
    assert first.checksums_path.name == "SHA256SUMS.txt"
    for name in (first.package_path.name, first.manifest_path.name, "SHA256SUMS.txt"):
        assert (out_a / name).read_bytes() == (out_b / name).read_bytes(), name
    assert first.manifest == second.manifest
    assert first.manifest["source_state"] == "unavailable"
    assert first.manifest["source_commit"] is None
    assert first.manifest["source_dirty"] is None

    with zipfile.ZipFile(first.package_path) as archive:
        for info in archive.infolist():
            assert info.date_time == (1980, 1, 1, 0, 0, 0)
            assert info.create_system == 3
            assert info.external_attr == (0o100644 << 16)
            assert info.extra == b""
            assert info.compress_type == zipfile.ZIP_DEFLATED

    verified = release.verify_release(repo, out_a)
    assert verified == first.manifest


def test_include_exclude_rules_and_out_dir_inside_repo(tmp_path):
    repo = _make_repo(tmp_path)
    _add_noise(repo)
    out_dir = repo / "release-out"
    _write(out_dir / "stale.zip", "stale")

    artifacts = release.build_release(repo, out_dir)
    with zipfile.ZipFile(artifacts.package_path) as archive:
        names = archive.namelist()
        assert names == sorted(EXPECTED_TRACKED)
        assert archive.read("VERSION").decode("utf-8").strip() == VERSION

    forbidden_fragments = (
        ".git/",
        ".godot/",
        ".venv/",
        ".worktrees/",
        "dist/",
        "__pycache__/",
        ".pytest_cache/",
        "htmlcov/",
        "release-out/",
    )
    for name in names:
        assert not name.endswith(".import")
        assert not name.endswith(".pyc")
        assert not any(fragment in name for fragment in forbidden_fragments), name
    assert "game/src/ui/menu.gd.uid" in names
    assert ".coverage" not in names
    assert release.verify_release(repo, out_dir)["files"] == artifacts.manifest["files"]


@pytest.mark.skipif(shutil.which("git") is None, reason="git is required for VCS packaging test")
def test_git_tracked_selection_and_source_state(tmp_path):
    repo = _make_repo(tmp_path)
    _init_git_repo(repo, EXPECTED_TRACKED)
    # Untracked/generated noise must never leak into the tracked release set.
    _write(repo / "game/assets/models/generated.png.import", "[remap]\n")
    _write(repo / "dist/Janus-old.zip", "old")
    _write(repo / "untracked-scratch.txt", "scratch\n")
    head = _git(repo, "rev-parse", "HEAD").stdout.strip()

    out_dir = tmp_path / "git-out"
    artifacts = release.build_release(repo, out_dir)
    manifest = artifacts.manifest
    # Untracked scratch makes the source tree dirty; last commit SHA is still recorded.
    assert manifest["source_commit"] == head
    assert manifest["source_dirty"] is True
    assert manifest["source_state"] == "dirty"
    with zipfile.ZipFile(artifacts.package_path) as archive:
        names = archive.namelist()
    assert names == sorted(EXPECTED_TRACKED)
    assert "untracked-scratch.txt" not in names
    assert "game/src/ui/menu.gd.uid" in names
    assert "game/assets/models/generated.png.import" not in names

    (repo / "untracked-scratch.txt").unlink()
    (repo / "game/assets/models/generated.png.import").unlink()
    (repo / "dist/Janus-old.zip").unlink()
    clean_out = tmp_path / "git-clean-out"
    clean = release.build_release(repo, clean_out)
    assert clean.manifest["source_state"] == "clean"
    assert clean.manifest["source_commit"] == head
    assert clean.manifest["source_dirty"] is False
    assert release.verify_release(repo, clean_out) == clean.manifest


def test_manifest_and_checksum_contents(tmp_path):
    repo = _make_repo(tmp_path)
    out_dir = tmp_path / "out"
    artifacts = release.build_release(repo, out_dir)
    manifest_path = out_dir / f"Janus-{VERSION}.json"
    package_path = out_dir / f"Janus-{VERSION}.zip"
    checksums_path = out_dir / "SHA256SUMS.txt"

    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    assert manifest["schema_version"] == 1
    assert manifest["format"] == "janus-release-manifest"
    assert manifest["version"] == VERSION
    assert manifest["reproducible"] is True
    assert manifest["archive_timestamp"] == "1980-01-01T00:00:00Z"
    assert manifest["file_count"] == len(EXPECTED_TRACKED)
    assert manifest["total_file_bytes"] == sum(
        (repo / name).stat().st_size for name in EXPECTED_TRACKED
    )
    assert manifest["package"] == {
        "filename": f"Janus-{VERSION}.zip",
        "size": package_path.stat().st_size,
        "sha256": _hash_file(package_path),
    }
    assert [item["path"] for item in manifest["files"]] == sorted(EXPECTED_TRACKED)
    for item in manifest["files"]:
        source = repo / item["path"]
        assert item["size"] == source.stat().st_size
        assert item["sha256"] == _hash_file(source)

    raw_checksums = checksums_path.read_bytes()
    assert b"\r" not in raw_checksums
    lines = raw_checksums.decode("utf-8").splitlines()
    assert lines == sorted(lines)
    parsed: Dict[str, str] = {}
    for line in lines:
        digest, name = line.split("  ", 1)
        parsed[name] = digest
    assert parsed == {
        f"Janus-{VERSION}.json": _hash_file(manifest_path),
        f"Janus-{VERSION}.zip": _hash_file(package_path),
    }
    assert release.parse_checksums(raw_checksums.decode("utf-8")) == parsed


def test_verify_detects_artifact_and_manifest_tampering(tmp_path):
    repo = _make_repo(tmp_path)
    base_out = tmp_path / "base"
    release.build_release(repo, base_out)
    assert release.verify_release(repo, base_out)["version"] == VERSION

    # Direct byte tampering of the package fails checksum verification.
    tampered_zip_out = tmp_path / "tampered-zip"
    shutil.copytree(base_out, tampered_zip_out)
    zip_path = tampered_zip_out / f"Janus-{VERSION}.zip"
    zip_path.write_bytes(zip_path.read_bytes() + b"junk")
    with pytest.raises(release.ReleaseError, match="checksum mismatch"):
        release.verify_release(repo, tampered_zip_out)

    # Tampering the manifest alone fails checksum verification.
    tampered_manifest_out = tmp_path / "tampered-manifest"
    shutil.copytree(base_out, tampered_manifest_out)
    manifest_path = tampered_manifest_out / f"Janus-{VERSION}.json"
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    manifest["version"] = "9.9.9"
    manifest_path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    with pytest.raises(release.ReleaseError, match="checksum mismatch for release manifest"):
        release.verify_release(repo, tampered_manifest_out)

    # Even with checksums recomputed, manifest/file-list tampering is detected.
    internal_manifest_out = tmp_path / "internal-manifest"
    shutil.copytree(base_out, internal_manifest_out)
    internal_manifest_path = internal_manifest_out / f"Janus-{VERSION}.json"
    internal_manifest = json.loads(internal_manifest_path.read_text(encoding="utf-8"))
    internal_manifest["files"][0]["sha256"] = "0" * 64
    internal_manifest_path.write_text(
        json.dumps(internal_manifest, indent=2) + "\n",
        encoding="utf-8",
    )
    _rewrite_checksums(internal_manifest_out, VERSION)
    with pytest.raises(release.ReleaseError, match="checksum mismatch for|file checksum mismatch|sorted|schema"):
        release.verify_release(repo, internal_manifest_out)


def test_verify_detects_rehashed_zip_tampering_and_missing_artifacts(tmp_path):
    repo = _make_repo(tmp_path)
    base_out = tmp_path / "base"
    release.build_release(repo, base_out)

    # Replace the archive with a different extra-entry archive and re-sign
    # manifest package hash + checksums; file list still must match entries.
    zip_out = tmp_path / "zip-tamper"
    shutil.copytree(base_out, zip_out)
    package_path = zip_out / f"Janus-{VERSION}.zip"
    buffer = io.BytesIO()
    with zipfile.ZipFile(package_path) as source, zipfile.ZipFile(
        buffer, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=9
    ) as target:
        for info in source.infolist():
            data = source.read(info)
            new_info = zipfile.ZipInfo(info.filename, date_time=(1980, 1, 1, 0, 0, 0))
            new_info.compress_type = zipfile.ZIP_DEFLATED
            new_info.create_system = 3
            new_info.external_attr = (0o100644 << 16)
            target.writestr(new_info, data)
        extra = zipfile.ZipInfo("extra.txt", date_time=(1980, 1, 1, 0, 0, 0))
        extra.compress_type = zipfile.ZIP_DEFLATED
        extra.create_system = 3
        extra.external_attr = (0o100644 << 16)
        target.writestr(extra, b"extra")
    package_path.write_bytes(buffer.getvalue())
    manifest_path = zip_out / f"Janus-{VERSION}.json"
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    manifest["package"]["size"] = package_path.stat().st_size
    manifest["package"]["sha256"] = _hash_file(package_path)
    manifest_path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    _rewrite_checksums(zip_out, VERSION)
    with pytest.raises(release.ReleaseError, match="archive entries do not match manifest files"):
        release.verify_release(repo, zip_out)

    missing_zip = tmp_path / "missing-zip"
    shutil.copytree(base_out, missing_zip)
    (missing_zip / f"Janus-{VERSION}.zip").unlink()
    with pytest.raises(release.ReleaseError, match="missing release artifact"):
        release.verify_release(repo, missing_zip)

    missing_manifest = tmp_path / "missing-manifest"
    shutil.copytree(base_out, missing_manifest)
    (missing_manifest / f"Janus-{VERSION}.json").unlink()
    with pytest.raises(release.ReleaseError, match="missing release artifact"):
        release.verify_release(repo, missing_manifest)

    bad_checksums = tmp_path / "bad-checksums"
    shutil.copytree(base_out, bad_checksums)
    (bad_checksums / "SHA256SUMS.txt").write_bytes(b"not a checksum\n")
    with pytest.raises(release.ReleaseError, match="invalid checksum line"):
        release.verify_release(repo, bad_checksums)


def test_verify_detects_non_deterministic_archive_metadata(tmp_path):
    repo = _make_repo(tmp_path)
    base_out = tmp_path / "base"
    release.build_release(repo, base_out)
    zip_out = tmp_path / "metadata-tamper"
    shutil.copytree(base_out, zip_out)
    package_path = zip_out / f"Janus-{VERSION}.zip"
    buffer = io.BytesIO()
    with zipfile.ZipFile(package_path) as source, zipfile.ZipFile(
        buffer, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=9
    ) as target:
        for info in source.infolist():
            data = source.read(info)
            new_info = zipfile.ZipInfo(info.filename, date_time=(2026, 12, 26, 12, 0, 0))
            new_info.compress_type = zipfile.ZIP_DEFLATED
            new_info.create_system = 3
            new_info.external_attr = (0o100644 << 16)
            target.writestr(new_info, data)
    package_path.write_bytes(buffer.getvalue())
    manifest_path = zip_out / f"Janus-{VERSION}.json"
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    manifest["package"]["size"] = package_path.stat().st_size
    manifest["package"]["sha256"] = _hash_file(package_path)
    manifest_path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    _rewrite_checksums(zip_out, VERSION)
    with pytest.raises(release.ReleaseError, match="non-deterministic timestamp"):
        release.verify_release(repo, zip_out)


def test_cli_build_and_verify(tmp_path, capsys):
    repo = _make_repo(tmp_path)
    out_dir = tmp_path / "cli-out"

    assert (
        release.main(
            ["--repo-root", str(repo), "--out-dir", str(out_dir)]
        )
        == 0
    )
    build_output = capsys.readouterr().out
    assert "PASS release build" in build_output
    assert f"version={VERSION}" in build_output
    assert (out_dir / f"Janus-{VERSION}.zip").is_file()
    assert (out_dir / f"Janus-{VERSION}.json").is_file()
    assert (out_dir / "SHA256SUMS.txt").is_file()

    assert (
        release.main(
            ["--repo-root", str(repo), "--out-dir", str(out_dir), "--verify"]
        )
        == 0
    )
    verify_output = capsys.readouterr().out
    assert "PASS release verification" in verify_output
    assert f"version={VERSION}" in verify_output
    assert f"files={len(EXPECTED_TRACKED)}" in verify_output

    with zipfile.ZipFile(out_dir / f"Janus-{VERSION}.zip") as archive:
        archive_bytes = archive.namelist()
    assert archive_bytes == sorted(EXPECTED_TRACKED)

    # Tamper via CLI and ensure non-zero exit plus failure message.
    (out_dir / "SHA256SUMS.txt").write_bytes(b"broken\n")
    assert (
        release.main(
            ["--repo-root", str(repo), "--out-dir", str(out_dir), "--verify"]
        )
        == 1
    )
    assert "FAIL release:" in capsys.readouterr().out


def test_validation_errors(tmp_path):
    empty_repo = tmp_path / "empty"
    empty_repo.mkdir()
    with pytest.raises(release.ReleaseError, match="VERSION file not found"):
        release.read_version(empty_repo)

    bad_version_repo = _make_repo(tmp_path, "bad-version")
    _write(bad_version_repo / "VERSION", "../escape\n")
    with pytest.raises(release.ReleaseError, match="unsupported characters"):
        release.read_version(bad_version_repo)

    blank_repo = _make_repo(tmp_path, "blank-version")
    _write(blank_repo / "VERSION", "\n")
    with pytest.raises(release.ReleaseError, match="VERSION file is empty"):
        release.read_version(blank_repo)

    no_project = _make_repo(tmp_path, "no-project")
    (no_project / "project.godot").unlink()
    with pytest.raises(release.ReleaseError, match="missing required files"):
        release.build_release(no_project, tmp_path / "out-no-project")

    with pytest.raises(release.ReleaseError, match="repository root not found"):
        release.build_release(tmp_path / "does-not-exist")

    with pytest.raises(release.ReleaseError, match="repository root not found"):
        release.verify_release(tmp_path / "does-not-exist")

    repo = _make_repo(tmp_path, "verify-missing")
    with pytest.raises(release.ReleaseError, match="missing release artifact"):
        release.verify_release(repo, tmp_path / "nothing-here")

    # Corrupt manifest JSON and recomputed checksums.
    out_dir = tmp_path / "corrupt-json"
    release.build_release(repo, out_dir)
    manifest_path = out_dir / f"Janus-{VERSION}.json"
    manifest_path.write_text("{not json", encoding="utf-8")
    _rewrite_checksums(out_dir, VERSION)
    with pytest.raises(release.ReleaseError, match="manifest is not valid UTF-8 JSON"):
        release.verify_release(repo, out_dir)


def test_manifest_schema_and_source_state_validation(tmp_path):
    repo = _make_repo(tmp_path)
    base_out = tmp_path / "base"
    release.build_release(repo, base_out)
    manifest_path = base_out / f"Janus-{VERSION}.json"
    original = json.loads(manifest_path.read_text(encoding="utf-8"))

    counter = 0

    def _check_variant(mutator, match: str) -> None:
        nonlocal counter
        counter += 1
        variant = tmp_path / f"variant-{counter}"
        shutil.copytree(base_out, variant)
        path = variant / f"Janus-{VERSION}.json"
        payload = json.loads(json.dumps(original, indent=2) + "\n")
        mutator(payload)
        path.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")
        _rewrite_checksums(variant, VERSION)
        with pytest.raises(release.ReleaseError, match=match):
            release.verify_release(repo, variant)

    _check_variant(lambda m: m.update(schema_version=2), "unsupported manifest schema_version")
    _check_variant(lambda m: m.update(format="other"), "unexpected manifest format")
    _check_variant(lambda m: m.update(version="9.9.9"), "does not match release version")
    _check_variant(lambda m: m.update(reproducible=False), "reproducible=true")
    _check_variant(lambda m: m.update(archive_timestamp="now"), "archive_timestamp")
    _check_variant(
        lambda m: m.update(source_state="unavailable", source_commit="abc"),
        "unavailable source state",
    )
    _check_variant(
        lambda m: m.update(
            source_state="clean", source_commit="abc", source_dirty=True
        ),
        "source_state clean conflicts",
    )
    _check_variant(
        lambda m: m.update(
            source_state="dirty", source_commit="abc", source_dirty=False
        ),
        "source_state dirty conflicts",
    )
    _check_variant(lambda m: m.update(source_state="bogus"), "invalid manifest source_state")
    _check_variant(lambda m: m.update(files=[]), "non-empty list")
    _check_variant(lambda m: m.update(file_count=999), "file_count does not match")
    _check_variant(lambda m: m.update(total_file_bytes=999), "total_file_bytes does not match")
    _check_variant(lambda m: m["package"].update(filename="other.zip"), "package filename")
    _check_variant(lambda m: m["package"].update(size=1), "package size")
    _check_variant(lambda m: m["package"].update(sha256="not-a-hash"), "SHA-256")
    _check_variant(lambda m: m["files"][0].update(path="../escape"), "invalid release path")
    _check_variant(lambda m: m["files"][0].update(path="dist/a.txt"), "excluded path")
    _check_variant(lambda m: m["files"][0].update(size=-1), "non-negative integer")
    _check_variant(lambda m: m["files"][0].update(sha256="zz"), "SHA-256")

    # Duplicate / unsorted file entries.
    def _duplicate(m: dict) -> None:
        m["files"] = [m["files"][0], dict(m["files"][0])] + m["files"][1:]
        m["file_count"] = len(m["files"])
        m["total_file_bytes"] = sum(item["size"] for item in m["files"])

    _check_variant(_duplicate, "sorted|manifest files must be sorted|duplicate")

    # Checksums with CRLF or missing coverage are rejected.
    crlf_out = tmp_path / "crlf"
    shutil.copytree(base_out, crlf_out)
    crlf_path = crlf_out / "SHA256SUMS.txt"
    crlf_path.write_bytes(crlf_path.read_bytes().replace(b"\n", b"\r\n"))
    with pytest.raises(release.ReleaseError, match="LF line endings"):
        release.verify_release(repo, crlf_out)

    coverage_out = tmp_path / "coverage-missing"
    shutil.copytree(base_out, coverage_out)
    package_name = f"Janus-{VERSION}.zip"
    coverage_path = coverage_out / "SHA256SUMS.txt"
    coverage_path.write_bytes(
        (
            f"{_hash_file(coverage_out / package_name)}  {package_name}\n"
        ).encode("utf-8")
    )
    with pytest.raises(release.ReleaseError, match="must cover exactly"):
        release.verify_release(repo, coverage_out)


def test_build_release_injects_generated_version_without_repo_version_file(tmp_path, capsys):
    repo = _make_repo(tmp_path, "no-version")
    (repo / "VERSION").unlink()
    out_dir = tmp_path / "generated-version-out"

    artifacts = release.build_release(repo, out_dir, version_override=VERSION)

    assert artifacts.version == VERSION
    assert artifacts.package_path.name == f"Janus-{VERSION}.zip"
    manifest_paths = [record["path"] for record in artifacts.manifest["files"]]
    assert "VERSION" in manifest_paths
    version_record = next(
        record for record in artifacts.manifest["files"] if record["path"] == "VERSION"
    )
    assert version_record["size"] == len((VERSION + "\n").encode("utf-8"))
    with zipfile.ZipFile(artifacts.package_path) as archive:
        assert archive.read("VERSION").decode("utf-8") == VERSION + "\n"
    assert release.verify_release(repo, out_dir, version_override=VERSION)["version"] == VERSION

    cli_out = tmp_path / "generated-version-cli"
    assert (
        release.main(
            [
                "--repo-root",
                str(repo),
                "--out-dir",
                str(cli_out),
                "--version",
                VERSION,
            ]
        )
        == 0
    )
    assert f"version={VERSION}" in capsys.readouterr().out
    assert (
        release.main(
            [
                "--repo-root",
                str(repo),
                "--out-dir",
                str(cli_out),
                "--verify",
                "--version",
                VERSION,
            ]
        )
        == 0
    )
    assert f"version={VERSION}" in capsys.readouterr().out
    with pytest.raises(release.ReleaseError, match="VERSION file not found"):
        release.verify_release(repo, cli_out)


def test_build_release_falls_back_to_latest_release_tag(tmp_path):
    repo = tmp_path / "tagged"
    repo.mkdir()
    _write(repo / "project.godot", "config_version=5\n")
    _write(repo / "README.md", "# Janus\n")
    _init_git_repo(repo, ["project.godot", "README.md"])
    _git(repo, "tag", "v1.4.0-playtest.2")
    _git(repo, "tag", "v1.4.0-playtest.5")
    _git(repo, "tag", "not-a-release")

    out_dir = tmp_path / "tag-fallback-out"
    artifacts = release.build_release(repo, out_dir)

    assert artifacts.version == "1.4.0-playtest.5"
    assert (out_dir / "Janus-1.4.0-playtest.5.zip").is_file()
    assert release.verify_release(repo, out_dir)["version"] == "1.4.0-playtest.5"
    assert release.read_version(repo, "2.0.0-rc.1") == "2.0.0-rc.1"
