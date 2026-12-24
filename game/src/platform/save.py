"""
Janus Save Service — Atomic writes, backups, recovery

Usage from GDScript:
    import platform.save as SaveStore
    profile = SaveStore.get_profile()
    SaveStore.save_profile(profile)
"""

import json
import hashlib
import os
import shutil
import tempfile
from pathlib import Path
from datetime import datetime
from typing import Any, Dict, List, Optional, Tuple
import logging

# Python logger bridge to Godot Log service
logger = logging.getLogger(__name__)


class SaveError(Exception):
    """Base class for save system errors."""
    pass


class CorruptedSaveError(SaveError):
    """Save file is corrupted or invalid JSON."""
    pass


class SchemaMismatchError(SaveError):
    """Save schema version mismatch or migration failed."""
    pass


# Constants
SAVE_DIR = Path(os.environ.get("USER_DATA_DIR", os.path.expanduser("~/.janus")))
SAVE_FILE = SAVE_DIR / "save.json"
BACKUP_SUFFIX = ".bak"
JSON_SCHEMA_PATH = "game/schemas/save_schema.json"


def _ensure_dir() -> None:
    """Create save directory if it doesn't exist."""
    SAVE_DIR.mkdir(parents=True, exist_ok=True)


def _get_canonical_json(data: Any) -> str:
    """Convert data to canonical JSON string (sorted keys, consistent formatting)."""
    return json.dumps(data, sort_keys=True, separators=(',', ':'))


def _sha256(data: Any) -> str:
    """Compute SHA-256 hash of data."""
    return hashlib.sha256(_get_canonical_json(data).encode('utf-8')).hexdigest()


def _rotate_logs(max_size_mb: int = 5, max_files: int = 10, max_total_mb: int = 50) -> None:
    """Rotate log files based on size or count limits."""
    # This would be called from Python logging configuration
    pass


def get_profile() -> Dict[str, Any]:
    """Load and migrate profile from save file."""
    _ensure_dir()
    
    if not SAVE_FILE.exists():
        return {
            "version": 1,
            "profile": {
                "id": generate_uuid(),
                "version": 1,
                "era_pref": "wwii",
                "roster": [],
            },
            "deployment_journal": {"entries": []},
            "settings": {"difficulty": "normal", "sound_enabled": True},
        }
    
    try:
        with open(SAVE_FILE, 'r', encoding='utf-8') as f:
            data = json.load(f)
        
        # Apply migrations if needed
        migration_applied = apply_migrations(data)
        if migration_applied:
            _save_profile(data)  # Save migrated version
        
        return data
    
    except json.JSONDecodeError as e:
        logger.error("save", "corrupted_save", {"error": str(e)})
        raise CorruptedSaveError(f"Corrupted save file: {e}")


def apply_migrations(data: Dict[str, Any]) -> bool:
    """Apply schema migrations if version differs."""
    # Placeholder for migration logic
    # Would check data["version"] vs expected and apply fixtures from data/fixtures/
    return False


def save_profile(profile: Dict[str, Any]) -> None:
    """Save profile with atomic write protocol."""
    _ensure_dir()
    
    # Write to temp file first
    temp_path = SAVE_FILE.with_suffix('.tmp')
    
    try:
        with open(temp_path, 'w', encoding='utf-8') as f:
            json.dump(profile, f, sort_keys=True)
        
        # Validate JSON Schema
        if not validate_json(profile, JSON_SCHEMA_PATH):
            logger.error("save", "schema_validation_failed", {"profile": profile})
            raise SchemaMismatchError("Profile validation failed")
        
        # Compare checksum with existing save
        old_checksum = None
        if SAVE_FILE.exists():
            with open(SAVE_FILE, 'r', encoding='utf-8') as f:
                old_checksum = _sha256(json.load(f))
        
        new_checksum = _sha256(profile)
        
        # Only replace if different
        if old_checksum and new_checksum == old_checksum:
            # No change, skip backup
            logger.debug("save", "no_change", {"checksum": new_checksum})
        else:
            # Create backup
            backup_path = SAVE_FILE.with_suffix(f'{BACKUP_SUFFIX}.{datetime.now().strftime("%Y%m%d%H%M%S")}')
            shutil.copy2(SAVE_FILE, backup_path)
            logger.info("save", "backup_created", {"backup": str(backup_path)})
        
        # Atomic replace
        os.replace(temp_path, SAVE_FILE)
        
        # Log success
        logger.info("save", "profile_saved", {
            "version": profile.get("version"),
            "bytes": len(json.dumps(profile))
        })
    
    except Exception as e:
        logger.error("save", "write_failed", {"error": str(e)})
        raise SaveError(f"Failed to save profile: {e}")


def get_deployment_journal() -> List[Dict[str, Any]]:
    """Load deployment journal entries."""
    _ensure_dir()
    
    journal_file = SAVE_FILE.with_suffix('.journal.json')
    
    if not journal_file.exists():
        return []
    
    try:
        with open(journal_file, 'r', encoding='utf-8') as f:
            return json.load(f)
    except json.JSONDecodeError:
        logger.error("save", "journal_corrupted", {"file": str(journal_file)})
        return []


def save_deployment_journal(entries: List[Dict[str, Any]]) -> None:
    """Save deployment journal with atomic write."""
    _ensure_dir()
    
    temp_path = SAVE_FILE.with_suffix('.journal.tmp')
    
    try:
        with open(temp_path, 'w', encoding='utf-8') as f:
            json.dump(entries, f, indent=2)
        
        # Atomic replace
        os.replace(temp_path, journal_file)
        
        logger.info("save", "journal_saved", {"entries": len(entries)})
    
    except Exception as e:
        logger.error("save", "journal_write_failed", {"error": str(e)})
        raise SaveError(f"Failed to save journal: {e}")


def recover_from_backup() -> Optional[Dict[str, Any]]:
    """Attempt to recover from backup if save is corrupted."""
    _ensure_dir()
    
    # Find latest backup
    backups = sorted(
        [f for f in SAVE_DIR.glob(f'*{BACKUP_SUFFIX}.*')],
        reverse=True
    )
    
    if not backups:
        return None
    
    try:
        with open(backups[0], 'r', encoding='utf-8') as f:
            data = json.load(f)
        
        # Validate backup content
        if validate_json(data, JSON_SCHEMA_PATH):
            logger.info("save", "recovered_from_backup", {"backup": str(backups[0])})
            return data
    except Exception as e:
        logger.error("save", "backup_recovery_failed", {"error": str(e)})
    
    return None


def generate_uuid() -> str:
    """Generate a UUID-like string."""
    import uuid
    return str(uuid.uuid4())


def validate_json(data: Any, schema_path: str) -> bool:
    """Validate data against JSON Schema (placeholder for implementation)."""
    # Placeholder: would use jsonschema library or custom validator
    # For now, just check basic structure
    if not isinstance(data, dict):
        return False
    
    required = ["profile", "deployment_journal", "settings"]
    for field in required:
        if field not in data:
            return False
    
    return True
