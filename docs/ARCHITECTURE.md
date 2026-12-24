# Janus Project Structure

This document describes the architecture and module boundaries for Janus.

## Directory Layout

```
game/                          # Godot project root (4.8-stable)
├── project.godot             # Main project configuration
├── src/                      # Pure deterministic core logic
│   ├── core/                # Business rules, no engine dependencies
│   │   ├── roster.py        # Mercenary roster, recruitment, progression
│   │   ├── contracts.py     # Contract generation, offering system
│   │   ├── missions.py      # Mission sequencing, objectives, extraction
│   │   ├── combat.py        # Damage, armor, downed/revive rules
│   │   └── party.py         # Party management, host authority
│   ├── app/                 # Orchestration layer, screen state machine
│   │   ├── hub.py           # Main menu, profile load/save
│   │   ├── armory.py        # Merc selection, equipment UI
│   │   └── mission.py       # In-mission UI overlays
│   ├── platform/            # Platform-specific utilities
│   │   ├── save.py          # Atomic writes, backup, recovery
│   │   ├── logging.py       # Log service (Log autoload)
│   │   └── flags.py         # Runtime flags parser
│   ├── net/                 # Multiplayer transport
│   │   ├── transport.py     # ENetMultiplayerPeer wrapper
│   │   ├── protocol.py      # Message serialization, validation
│   │   └── state_sync.py    # Host-client state replication
│   └── content/             # Data loading and validation
│       ├── loaders.py        # JSON file readers with Schema validation
│       └── schemas/          # JSON Schema definitions (per module)
├── data/                     # Content JSON files
│   ├── eras.json            # Era configurations (WWII, etc.)
│   ├── factions.json        # Faction rosters, weapons
│   ├── classes.json         # Class stats, equipment trees
│   └── weapons.json         # Weapon definitions, damage curves
├── schemas/                  # JSON Schema files (one per module)
└── tests/                    # Test suites mirroring src/
    ├── unit/                 # Unit tests (isolated, headless)
    ├── integration/          # Integration tests (real filesystem)
    └── regression/           # Reproducing known issues
```

## Module Dependencies

### Core modules (pure GDScript, no Godot deps)

| Module | Provides | Depends on |
|--------|----------|------------|
| `core.roster` | Recruit limits, rarity probabilities, progression | None |
| `core.contracts` | Offering generation, difficulty weights | roster, content |
| `core.missions` | Objective sequencing, extraction logic | contracts, party |
| `core.combat` | Damage calculation, armor reduction | None (pure math) |
| `core.party` | Host authority, join gating | net.transport |

### App layer (composes core, minimal Godot deps)

| Module | Provides | Depends on |
|--------|----------|------------|
| `app.hub` | Profile load/save UI | platform.save, platform.logging |
| `app.armory` | Merc selection, loadout UI | core.roster, core.contracts |
| `app.mission` | In-mission screens | core.missions, net.protocol |

### Platform layer (engine-aware)

| Module | Provides | Depends on |
|--------|----------|------------|
| `platform.save` | Atomic writes, backups | OS (file I/O) |
| `platform.logging` | JSONL log service | OS, engine.Logger bridge |
| `platform.flags` | Runtime flag parsing | None |

### Net layer (engine-aware)

| Module | Provides | Depends on |
|--------|----------|------------|
| `net.transport` | ENetMultiplayerPeer wrapper | Godot's MultiplayerServer |
| `net.protocol` | Message serialization, validation | None |
| `net.state_sync` | Host-client state replication | transport, core.party |

### Content layer (pure Python)

| Module | Provides | Depends on |
|--------|----------|------------|
| `content.loaders` | JSON Schema validation | schemas/*.json |

## State Ownership

- **Host** owns: party roster, deployment state, mission state, save file
- **Clients** own: their local health/armor (predicted), input events
- **Shared**: Contract offering (host picks), armory lock-in states

## Design Principles

1. **Pure core:** `src/core/*` has no Godot dependencies; fully testable headlessly
2. **Composition root:** App layer composes core modules; core has no engine deps
3. **Determinism:** Tests use seeded RNG, fake time, isolated fixtures
4. **Error handling:** Try/except for recoverable errors; crash guards for fatal failures
