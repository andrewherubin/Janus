"""Pure-Python logging helper (JSON Lines capable, no engine dependencies)."""

from __future__ import annotations

import json
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Dict, Optional

LEVELS = {"TRACE": 0, "DEBUG": 1, "INFO": 2, "WARN": 3, "ERROR": 4, "FATAL": 5}


class Log:
    """Minimal structured logger writing JSON lines to an optional file."""

    TRACE = 0
    DEBUG = 1
    INFO = 2
    WARN = 3
    ERROR = 4
    FATAL = 5

    _level = INFO
    _path: Optional[Path] = None

    @classmethod
    def configure(cls, level: str = "INFO", path: Optional[Path] = None) -> None:
        cls._level = LEVELS.get(level.upper(), cls.INFO)
        cls._path = Path(path) if path is not None else None

    @classmethod
    def _emit(cls, level: int, category: str, event: str,
              fields: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
        entry = {
            "timestamp": datetime.now(timezone.utc).isoformat(),
            "level": level,
            "category": category,
            "event": event,
            "fields": fields or {},
        }
        if level >= cls._level and cls._path is not None:
            cls._path.parent.mkdir(parents=True, exist_ok=True)
            with cls._path.open("a", encoding="utf-8") as handle:
                handle.write(json.dumps(entry, sort_keys=True) + "\n")
        return entry

    @classmethod
    def debug(cls, category: str, event: str, fields: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
        return cls._emit(cls.DEBUG, category, event, fields)

    @classmethod
    def info(cls, category: str, event: str, fields: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
        return cls._emit(cls.INFO, category, event, fields)

    @classmethod
    def warn(cls, category: str, event: str, fields: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
        return cls._emit(cls.WARN, category, event, fields)

    @classmethod
    def error(cls, category: str, event: str, fields: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
        return cls._emit(cls.ERROR, category, event, fields)

    @classmethod
    def fatal(cls, category: str, event: str, fields: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
        return cls._emit(cls.FATAL, category, event, fields)
