"""Local save system — atomic writes, backups and recovery (local files only).

Schema v3 is the WW1 hard-reset profile schema (fresh British/German Somme
profile, era_pref ww1). Existing v2 profiles and their backups are cleared on
first activation instead of migrating WW2 progress.
"""

from __future__ import annotations

import hashlib
import json
import os
import shutil
import uuid
from datetime import datetime
from pathlib import Path
from typing import Any, Dict, List, Optional

DEFAULT_SAVE_DIR = Path(
    os.environ.get("JANUS_SAVE_DIR", str(Path.home() / ".janus"))
)
BACKUP_SUFFIX = ".bak"
BACKUP_PATTERNS = ("save.bak.*", "save.json.bak.*")
SCHEMA_VERSION = 3
ACTIVE_ERA = "ww1"


class SaveError(Exception):
    """Base class for save-system errors."""


class CorruptedSaveError(SaveError):
    """Save file contains invalid JSON."""


class SchemaMismatchError(SaveError):
    """Save data failed basic schema validation."""


def _resolve_dir(save_dir: Optional[Path] = None) -> Path:
    directory = Path(save_dir) if save_dir is not None else DEFAULT_SAVE_DIR
    directory.mkdir(parents=True, exist_ok=True)
    return directory


def _save_file(save_dir: Optional[Path] = None) -> Path:
    return _resolve_dir(save_dir) / "save.json"


def _journal_file(save_dir: Optional[Path] = None) -> Path:
    return _resolve_dir(save_dir) / "journal.json"


def default_profile() -> Dict[str, Any]:
    return {
        "version": SCHEMA_VERSION,
        "profile": {
            "id": str(uuid.uuid4()),
            "version": SCHEMA_VERSION,
            "era_pref": ACTIVE_ERA,
            "roster": [],
            "player_xp": 0,
            "player_level": 1,
        },
        "deployment_journal": {"entries": []},
        "settings": {"difficulty": "normal", "sound_enabled": True},
    }


def validate_profile(data: Any) -> bool:
    """Check v3 profile shape and required fields."""
    if not isinstance(data, dict):
        return False
    for field in ("version", "profile", "deployment_journal", "settings"):
        if field not in data:
            return False
    version = data.get("version")
    if isinstance(version, bool) or not isinstance(version, int) or version != SCHEMA_VERSION:
        return False
    profile = data.get("profile")
    if not isinstance(profile, dict):
        return False
    profile_version = profile.get("version")
    if (
        isinstance(profile_version, bool)
        or not isinstance(profile_version, int)
        or profile_version != SCHEMA_VERSION
    ):
        return False
    if profile.get("era_pref") != ACTIVE_ERA:
        return False
    if not isinstance(profile.get("roster"), list):
        return False
    player_xp = profile.get("player_xp")
    if isinstance(player_xp, bool) or not isinstance(player_xp, int) or player_xp < 0:
        return False
    player_level = profile.get("player_level")
    if isinstance(player_level, bool) or not isinstance(player_level, int) or player_level < 1:
        return False
    if not isinstance(data.get("deployment_journal"), dict):
        return False
    if not isinstance(data.get("settings"), dict):
        return False
    return True


def _legacy_version(data: Any) -> Optional[int]:
    if not isinstance(data, dict):
        return None
    raw_version = data.get("version")
    profile = data.get("profile")
    candidates: List[int] = []
    if isinstance(raw_version, int) and not isinstance(raw_version, bool):
        candidates.append(raw_version)
    if isinstance(profile, dict):
        profile_version = profile.get("version")
        if isinstance(profile_version, int) and not isinstance(profile_version, bool):
            candidates.append(profile_version)
    if not candidates:
        return None
    return min(candidates)


def _is_legacy_profile(data: Any) -> bool:
    version = _legacy_version(data)
    return version is not None and version < SCHEMA_VERSION


def _clear_legacy_state(save_dir: Optional[Path]) -> None:
    directory = _resolve_dir(save_dir)
    for name in ("save.json", "save.tmp", "save.json.tmp", "journal.json", "journal.tmp"):
        path = directory / name
        if path.exists():
            path.unlink()
    for pattern in BACKUP_PATTERNS:
        for backup in directory.glob(pattern):
            try:
                backup.unlink()
            except OSError:
                continue


def _hard_reset_legacy_profile(save_dir: Optional[Path]) -> Dict[str, Any]:
    _clear_legacy_state(save_dir)
    fresh = default_profile()
    save_profile(fresh, save_dir)
    return fresh


def _canonical(data: Any) -> str:
    return json.dumps(data, sort_keys=True, separators=(",", ":"))


def checksum(data: Any) -> str:
    return hashlib.sha256(_canonical(data).encode("utf-8")).hexdigest()


def get_profile(save_dir: Optional[Path] = None) -> Dict[str, Any]:
    """Load profile; create a default one if no save exists.

    Legacy v2 saves trigger the Gate 0 hard reset: v2 profile progress, its
    backups and the deployment journal are cleared and a fresh v3 profile is
    written. Settings reset to v3 defaults with the fresh profile.
    """
    path = _save_file(save_dir)
    if not path.exists():
        return default_profile()
    try:
        with path.open("r", encoding="utf-8") as handle:
            data = json.load(handle)
    except json.JSONDecodeError as exc:
        raise CorruptedSaveError(f"Corrupted save file: {exc}") from exc
    if _is_legacy_profile(data):
        return _hard_reset_legacy_profile(save_dir)
    if not validate_profile(data):
        raise SchemaMismatchError("Save file failed schema validation")
    return data


def save_profile(profile: Dict[str, Any], save_dir: Optional[Path] = None) -> None:
    """Atomically write profile, rotating a timestamped backup when it changes."""
    if not validate_profile(profile):
        raise SchemaMismatchError("Profile failed schema validation")
    path = _save_file(save_dir)
    temp_path = path.with_suffix(".tmp")
    legacy_existing = False
    if path.exists():
        try:
            with path.open("r", encoding="utf-8") as handle:
                old_data = json.load(handle)
        except Exception:
            old_data = None
        if _is_legacy_profile(old_data):
            legacy_existing = True
            _clear_legacy_state(save_dir)
            path.parent.mkdir(parents=True, exist_ok=True)
    try:
        with temp_path.open("w", encoding="utf-8") as handle:
            json.dump(profile, handle, sort_keys=True, indent=2)
        if path.exists() and not legacy_existing:
            try:
                old_data = json.loads(path.read_text(encoding="utf-8"))
                old_checksum = checksum(old_data)
            except Exception:
                old_checksum = None
            if old_checksum != checksum(profile):
                stamp = datetime.now().strftime("%Y%m%d%H%M%S%f")
                backup = path.with_name(f"save{BACKUP_SUFFIX}.{stamp}")
                shutil.copy2(path, backup)
        os.replace(temp_path, path)
    except Exception as exc:
        if temp_path.exists():
            temp_path.unlink()
        if isinstance(exc, SaveError):
            raise
        raise SaveError(f"Failed to save profile: {exc}") from exc


def get_deployment_journal(save_dir: Optional[Path] = None) -> List[Dict[str, Any]]:
    path = _journal_file(save_dir)
    if not path.exists():
        return []
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
        return data if isinstance(data, list) else []
    except json.JSONDecodeError:
        return []


def save_deployment_journal(entries: List[Dict[str, Any]], save_dir: Optional[Path] = None) -> None:
    directory = _resolve_dir(save_dir)
    path = _journal_file(save_dir)
    temp_path = directory / "journal.tmp"
    with temp_path.open("w", encoding="utf-8") as handle:
        json.dump(entries, handle, indent=2, sort_keys=True)
    os.replace(temp_path, path)


def recover_from_backup(save_dir: Optional[Path] = None) -> Optional[Dict[str, Any]]:
    """Return the newest valid v3 backup, or None if recovery is not possible."""
    directory = _resolve_dir(save_dir)
    backups: List[Path] = []
    for pattern in BACKUP_PATTERNS:
        backups.extend(directory.glob(pattern))
    backups.sort(reverse=True)
    for backup in backups:
        try:
            data = json.loads(backup.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError):
            continue
        if validate_profile(data):
            return data
    return None
