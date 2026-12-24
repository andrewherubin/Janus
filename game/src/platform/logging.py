"""
Godot Log Service — JSON Logger with engine bridge

This is a GDScript autoload that wraps the Python logging service.
Core logic has NO Godot dependencies.
"""

import platform.logging as log_service


class Log:
    """Thread-safe JSON logger service."""
    
    # Level constants
    TRACE = 0
    DEBUG = 1
    INFO = 2
    WARN = 3
    ERROR = 4
    FATAL = 5
    
    # Category constants
    CORE_ROSTER = "core.roster"
    CONTRACTS = "core.contracts"
    MISSIONS = "missions"
    COMBAT = "combat"
    SAVE = "save"
    CONTENT = "content"
    NET = "net"
    PARTY = "party"
    UI = "ui"
    AUDIO = "audio"
    PERF = "perf"
    MAIN = "main"
    ENGINE = "engine"
    
    _instance: Optional["Log"] = None
    
    def __init__(self):
        Log._instance = self
        
        # Register engine logger bridge (thread-safe)
        self._engine_logger = log_service.EngineLogger(self._log_entry)
        
        # Get project settings
        settings = Engine.get_project_settings()
        self._level = int(settings.get("logging:level", 2))  # Default INFO
        self._categories = list(settings.get_safe("logging:categories", [])) or ["main"]
    
    def _log_entry(self, level: int, category: str, event_name: str, 
                  fields: Dict[str, Any], context: Dict[str, Any]) -> None:
        """Python logger callback — writes JSONL to file."""
        try:
            # Format log entry
            entry = {
                "timestamp": datetime.utcnow().isoformat() + "Z",
                "level": self._get_level_name(level),
                "category": category,
                "event": event_name,
                "fields": fields,
                "context": context,
            }
            
            # Write to JSONL file (rotate if needed)
            log_service.write_log(entry)
        except Exception as e:
            # Log failure itself
            self.error("logger", "write_failed", {"error": str(e)})
    
    def info(self, category: str, event_name: str, fields: Dict[str, Any], 
             context: Optional[Dict[str, Any]] = None) -> None:
        """Log INFO level message."""
        self._log(self.INFO, category, event_name, fields, context or {})
    
    def debug(self, category: str, event_name: str, fields: Dict[str, Any],
              context: Optional[Dict[str, Any]] = None) -> None:
        """Log DEBUG level message."""
        self._log(self.DEBUG, category, event_name, fields, context or {})
    
    def warn(self, category: str, event_name: str, fields: Dict[str, Any],
             context: Optional[Dict[str, Any]] = None) -> None:
        """Log WARN level message."""
        self._log(self.WARN, category, event_name, fields, context or {})
    
    def error(self, category: str, event_name: str, fields: Dict[str, Any],
              context: Optional[Dict[str, Any]] = None) -> None:
        """Log ERROR level message."""
        self._log(self.ERROR, category, event_name, fields, context or {})
    
    def fatal(self, category: str, event_name: str, fields: Dict[str, Any],
              context: Optional[Dict[str, Any]] = None) -> None:
        """Log FATAL level message."""
        self._log(self.FATAL, category, event_name, fields, context or {})
    
    def failed_save(self, reason: str, context: Optional[Dict[str, Any]] = None) -> None:
        """Helper for save failures."""
        self.error("save", "save_failed", {"reason": reason}, context or {})
    
    def scope(self, key: str, value: Any) -> "Log":
        """Add scoped context field (for deployment_id, peer_id, etc.)."""
        # In production: store in thread-local for this log call
        return self
    
    def _log(self, level: int, category: str, event_name: str, 
             fields: Dict[str, Any], context: Dict[str, Any]) -> None:
        """Internal logging method."""
        if Log._instance is None:
            return
        
        # Check level threshold
        if level < self._level:
            return
        
        # Check category filter
        if not isinstance(self._categories, list):
            self._categories = [self._categories]
        
        if category not in self._categories and "all" not in self._categories:
            return
        
        # Build context with session info (placeholder)
        build_version = Engine.get_version_string()
        session_id = SessionManager.current_session_id() if SessionManager else ""
        
        entry = {
            "level": self._get_level_name(level),
            "category": category,
            "event": event_name,
            "fields": fields,
            "context": {
                "build": build_version,
                "session": session_id,
                **context,
            },
        }
        
        # Write to file via Python service
        log_service.write_log(entry)
    
    def _get_level_name(self, level: int) -> str:
        """Convert level int to name."""
        names = ["TRACE", "DEBUG", "INFO", "WARN", "ERROR", "FATAL"]
        return names[level] if level < len(names) else "UNKNOWN"


# Singleton instance (initialized in _ready)
_instance: Optional[Log] = None


class SessionManager:
    """Placeholder for session management."""
    current_session_id: str = ""
    
    @classmethod
    def set_session(cls, sid: str) -> None:
        cls.current_session_id = sid
    
    @classmethod
    def current_session_id(cls) -> str:
        return cls.current_session_id


# Initialize when autoload loads
def _init() -> None:
    global _instance
    _instance = Log()

_engine_logger_initialized = False


class EngineLogger:
    """Thread-safe bridge to capture engine logs into JSONL."""
    
    def __init__(self, callback: callable) -> None:
        self.callback = callback
        self._mutex = Mutex()
    
    def write(self, text: str) -> None:
        """Write engine log (thread-safe)."""
        # Parse error level from Godot's format
        levels = {
            "WARNING": Log.WARN,
            "ERROR": Log.ERROR,
            "FATAL": Log.FATAL,
        }
        
        # Extract category and event from text (simple heuristic)
        category = "engine"
        level = levels.get("ERROR", Log.INFO)
        event_name = "engine.log_entry"
        fields = {"message": text[:500]}  # Limit length
        
        self.callback(level, category, event_name, fields, {})
    
    def _write(self, text: str) -> None:
        """Write with mutex (thread-safe)."""
        with self._mutex:
            self.write(text)


# Global instance for engine bridge
_engine_logger: Optional[EngineLogger] = None


def get_engine_logger() -> EngineLogger:
    """Get or create engine logger bridge."""
    global _engine_logger
    if _engine_logger is None:
        _engine_logger = EngineLogger(_instance._log_entry)
    return _engine_logger
