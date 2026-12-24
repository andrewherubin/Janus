# State Ownership - Janus

**Last updated:** 2026-12-24

## Ownership Rules (Design Invariants)

| State | Owner | Rules |
|-------|-------|-------|
| Player profile / roster | Host | Max 3 mercenaries per player; recruit probabilities deterministic with seeded RNG |
| Contract offering | Host | 2-3 hidden options; difficulty/reward revealed only after selection |
| Armory lock-in | Host | All connected players must lock in before mission start |
| Mission objectives / extraction | Host | Sequential objectives; extraction only after all objectives for that merc |
| Combat outcomes / downs / death | Host | 25% armor reduction/point, downed below 25% health, support-only revive, no regen |
| Session membership | Host | Host + up to 6 clients; late joins rejected after mission start |
| Save file | Local player | Local filesystem only; atomic writes with backups; no cloud/telemetry |

## Implementation Mapping

| Rule area | Implemented in | Notes |
|-----------|----------------|-------|
| Roster, recruitment, capacity | `game/src/core/roster.py` | Pure deterministic Python |
| Combat | `game/src/core/combat.py` | Pure Python, no engine deps |
| Contract offering/deployment | `game/src/core/contracts.py` | Host-side state machine |
| Mission sequencing | `game/src/core/missions.py` | Pure Python |
| Progression/XP | `game/src/core/progression.py` | Pure Python |
| Session membership/lock-in/host loss | `game/src/net/transport.py` | In-process host-authoritative model; real ENet wrapper pending |
| Local save/logging | `game/src/platform_services/` | Local FS only |
| Screen flow | `game/src/app/main.py` | UI integration state machine; Godot screens pending |

## Boundary Rules

- `core` is the source of truth for rules and depends only on itself/stdlib.
- `content` loads/validates data and depends only on stdlib.
- `platform_services` handles local I/O and logging; no core business rules.
- `net` models host authority and may depend on `core`, not on `app`/platform.
- `app` composes layers; `core` must never import `app`, `net`, or platform code.

If ownership or boundaries change, update this file and
`docs/ARCHITECTURE.md` in the same PR.
