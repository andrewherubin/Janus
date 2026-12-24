# INVARIANTS — Janus Game Rules

**Status:** Stable (unbreakable rules)  
**Last updated:** 2026-12-24

## Core Pillars

These invariants **must never be broken**:

1. **Permadeath with progression loss** — Dead mercenaries are permanently lost along with their earned XP, equipment, and specialization.

2. **No regeneration** — Mercenaries do not regenerate health. Downed mercs must be revived (Support only) or bleed out naturally.

3. **Host-authoritative multiplayer** — Host decides all state transitions; clients predict but cannot override. All client inputs validated by host.

4. **Friendly fire disabled** — Players never damage teammates, even in "friendly fire" scenarios.

5. **Local saves only** — No cloud backup, no accounts, no telemetry. Save files live in `user://` equivalent local directory.

6. **$0 recurring cost** — No paid APIs, analytics, crash reporting, or account-based services.

## State Ownership Rules

| State | Owner | Notes |
|-------|-------|-------|
| Player roster | Host | Max 3 mercenaries per player, recruitment probabilities deterministic |
| Contract offering | Host | 2–3 options, difficulty/reward hidden until selection |
| Armory lock-in | Host | Players change loadout until locked; host enforces capacity rules |
| Mission state | Host | Objectives, outcomes, extraction state |
| Save file | Host | Atomic writes with backup; recovery on startup |

## Multiplayer Edge Cases (ADR-0006)

The following edge cases are **documented but not yet implemented**. Each requires an ADR before code changes:

1. **Host disconnect/crash** — Deployment either aborts (pre-deployment state restored, no rewards) or completes based on ADR decision
2. **Non-host reconnect while deployed** — Frozen merc removed; on reconnect restore host-held state per documented rules
3. **Disconnect during mission** — Merc frozen in place, mission outcome applies to remaining players
4. **Late join after deployment start** — Rejected (no late joins once mission begins)

## Content Constraints

- **Rarity baseline:** 1/15 probability for rare recruits (documented in `core/contracts.py`)
- **Offering options:** Exactly 2–3 distinct options per contract per era rules
- **Equipment capacity:** Class-defined; loadout respects eligibility and capacity limits
- **Objective templates:** Data-driven, not hardcoded; same template system across eras

---

*Generated from project plan at `C:\Users\Andrew\.opencode\plan\game-project-plan.md`*
