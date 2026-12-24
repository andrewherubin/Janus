# Main — App State Machine

**Status:** Implemented (M1)  
**Date:** 2026-12-24

## Purpose

The `Main` autoload implements the game's screen state machine, orchestrating Hub → Armory → Mission → Results flow. It composes core modules and manages navigation between screens.

## Screen States

| State | Entry | Exit | Actions |
|-------|-------|------|---------|
| `HUB` | Start, load profile | User selects "Armory" or "Quit" | Load profile, show menu |
| `ARMORY` | User from Hub → Armory | User selects "Continue Mission", "New Contract", "Quit" | Show roster, contract board, armory UI |
| `MISSION` | Host starts deployment (after lock-in) | Extraction complete or merc death | Show mission objectives, health HUD |
| `RESULTS` | Mission ends | User selects "Hub" | Apply rewards, show outcome per merc |

## Flow Diagram

```
[Start] → Load Profile → [HUB]
           ↓
     [Armory] ← User selects new contract
           ↓
     Lock-in Complete → [MISSION]
           ↓
    Extraction/Death → [RESULTS]
           ↓
         Apply Rewards → [HUB]
```

## Screen Navigation

- **Hub → Armory:** "Go to Armory" button
- **Armory → Mission:** All players lock-in, host starts mission
- **Mission → Results:** Deployment complete (extraction or death)
- **Results → Hub:** Apply rewards, return to main menu

## Implementation Location

`game/src/app/main.py`

---

*Generated from project plan at `C:\Users\Andrew\.opencode\plan\game-project-plan.md`*
