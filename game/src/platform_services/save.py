"""Local save system — atomic writes, backups and recovery (local files only)."""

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
        "version": 2,
        "profile": {
            "id": str(uuid.uuid4()),
            "version": 2,
            "era_pref": "wwii",
            "roster": [],
            "player_xp": 0,
            "player_level": 1,
        },
        "deployment_journal": {"entries": []},
        "settings": {"difficulty": "normal", "sound_enabled": True},
    }


def validate_profile(data: Any) -> bool:
    """Check required top-level fields and basic types."""
    if not isinstance(data, dict):
        return False
    for field in ("version", "profile", "deployment_journal", "settings"):
        if field not in data:
            return False
    return isinstance(data.get("profile"), dict)


def _canonical(data: Any) -> str:
    return json.dumps(data, sort_keys=True, separators=(",", ":"))


def checksum(data: Any) -> str:
    return hashlib.sha256(_canonical(data).encode("utf-8")).hexdigest()


def get_profile(save_dir: Optional[Path] = None) -> Dict[str, Any]:
    """Load profile; create a default one if no save exists."""
    path = _save_file(save_dir)
    if not path.exists():
        return default_profile()
    try:
        with path.open("r", encoding="utf-8") as handle:
            data = json.load(handle)
    except json.JSONDecodeError as exc:
        raise CorruptedSaveError(f"Corrupted save file: {exc}") from exc
    if not validate_profile(data):
        raise SchemaMismatchError("Save file failed schema validation")
    return data


def save_profile(profile: Dict[str, Any], save_dir: Optional[Path] = None) -> None:
    """Atomically write profile, rotating a timestamped backup when it changes."""
    if not validate_profile(profile):
        raise SchemaMismatchError("Profile failed schema validation")
    path = _save_file(save_dir)
    temp_path = path.with_suffix(".tmp")
    try:
        with temp_path.open("w", encoding="utf-8") as handle:
            json.dump(profile, handle, sort_keys=True, indent=2)
        if path.exists():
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
    """Return the newest valid backup, or None if recovery is not possible."""
    directory = _resolve_dir(save_dir)
    backups = sorted(directory.glob(f"save{BACKUP_SUFFIX}.*"), reverse=True)
    for backup in backups:
        try:
            data = json.loads(backup.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError):
            continue
        if validate_profile(data):
            return data
    return None
