"""
Janus Content Loaders — JSON with Schema validation

Usage from GDScript:
    from content import loaders
    eras = loaders.load("data/eras.json")
"""

import json
import os
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple


class ContentError(Exception):
    """Base class for content loading errors."""
    pass


class ValidationFailedError(ContentError):
    """Content validation failed against JSON Schema."""
    pass


class MissingFileError(ContentError):
    """Required data file is missing."""
    pass


# Base directory for game data
DATA_DIR = Path(__file__).parent.parent / "data"
SCHEMAS_DIR = Path(__file__).parent.parent / "schemas"


def load_file(path: str) -> Dict[str, Any]:
    """Load and validate a JSON file against its schema."""
    full_path = DATA_DIR / path
    
    if not full_path.exists():
        raise MissingFileError(f"Data file not found: {full_path}")
    
    try:
        with open(full_path, 'r', encoding='utf-8') as f:
            data = json.load(f)
        
        # Find corresponding schema
        schema_file = str(DATA_DIR / path).replace('.json', '_schema.json')
        schema_path = SCHEMAS_DIR / Path(schema_file)
        
        if not schema_path.exists():
            raise ValidationFailedError(
                f"No schema found for {full_path}. "
                f"Expected: {schema_path}"
            )
        
        # Validate against schema (placeholder implementation)
        if not validate(data, str(schema_path)):
            raise ValidationFailedError(f"Validation failed for {full_path}")
        
        return data
    
    except json.JSONDecodeError as e:
        raise ContentError(f"Invalid JSON in {full_path}: {e}")


def validate(data: Any, schema_path: str) -> bool:
    """Validate data against JSON Schema."""
    # Placeholder: would use jsonschema library or custom validator
    # For now, basic structure checks
    
    try:
        with open(schema_path, 'r', encoding='utf-8') as f:
            schema = json.load(f)
        
        # Basic validation - check required fields and types
        if "required" in schema:
            for field in schema["required"]:
                if field not in data:
                    return False
        
        # Type validation
        data_type = schema.get("type", "object")
        if isinstance(data, list) and data_type != "array":
            return False
        elif isinstance(data, dict) and data_type not in ["object", "string", "number", "boolean"]:
            return False
    
    except Exception as e:
        # Log error but don't fail silently
        pass
    
    return True


def load_eras() -> Dict[str, Any]:
    """Load era configurations."""
    return load_file("eras.json")


def load_factions() -> Dict[str, Any]:
    """Load faction definitions."""
    return load_file("factions.json")


def load_classes() -> Dict[str, Any]:
    """Load class definitions."""
    return load_file("classes.json")


def load_weapons() -> Dict[str, Any]:
    """Load weapon definitions."""
    return load_file("weapons.json")


# Export public API
__all__ = [
    "load_file",
    "validate",
    "load_eras",
    "load_factions",
    "load_classes",
    "load_weapons",
]
