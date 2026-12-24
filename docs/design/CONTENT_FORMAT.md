# Content Format — Janus

**Status:** Implemented (M1)  
**Date:** 2026-12-24

## Overview

Game content is stored as **JSON files** validated against JSON Schema definitions. The `content/loaders.py` module provides typed loaders that parse, validate, and cache data from disk.

## Data Files Structure

```
game/data/
├── eras.json              # Era configurations (WWII, Medieval, Ancient)
├── factions.json          # Faction rosters, weapons per era
├── classes.json           # Class stats, equipment trees
├── weapons.json           # Weapon definitions, damage curves
└── templates.json         # Mission objective sequences, enemy archetypes
```

## JSON Schema Validation

Every data file has a corresponding schema in `game/schemas/`:

- **Required fields:** Enforced at parse time
- **Type checking:** Integers, strings, arrays, booleans
- **Range constraints:** e.g., damage values > 0, rarity probabilities sum to 1.0
- **Cross-reference validation:** Faction IDs must exist in `eras.json`

Example schema (`schemas/eras_schema.json`):
```json
{
  "type": "object",
  "required": ["name", "era", "factions"],
  "properties": {
    "name": {"type": "string"},
    "era": {"type": "string", "enum": ["wwii", "medieval", "ancient"]},
    "factions": {
      "type": "array",
      "items": {
        "$ref": "#/definitions/faction"
      },
      "minItems": 2,
      "maxItems": 5
    }
  }
}
```

## Typed Loaders

The `content/loaders.py` module provides:

- **JSONReader:** Parses JSON with Schema validation, returns typed Python dict
- **Cache layer:** In-memory cache for repeated reads; invalidation on schema bump
- **Error handling:** Clear error messages for missing files, invalid data

Example usage:
```python
from content import loaders

# Load and validate era data
eras = loaders.load("data/eras.json")  # Returns typed dict or raises ValueError

# Validate against schema
if not loaders.validate(eras, "schemas/eras_schema.json"):
    Log.error("content", "validation_failed", {"file": "eras.json"})
    raise ValueError("Invalid era data")
```

## Data Governance Rules

### ID Resolution

- **Unique IDs:** Every entity (faction, weapon, class) has a globally unique ID
- **Resolvable references:** Cross-file references must resolve to existing IDs
- **No hardcoded strings:** All content uses IDs, not literal names

### Unimplemented References

References to non-existent entities are **rejected at load time**:
- Missing faction → validation error
- Non-existent weapon → data integrity violation

### Generation & Testing

- **Content completeness tests:** Load all files; assert required factions/weapons per era
- **Schema validity test:** Every file validates against its schema
- **Generation test:** Randomized generation produces valid contracts/sequences

---

*Generated from project plan at `C:\Users\Andrew\.opencode\plan\game-project-plan.md`*
