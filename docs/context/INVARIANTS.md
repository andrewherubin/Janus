# INVARIANTS — Janus Game Rules

**Status:** Stable (unbreakable rules)
**Last updated:** 2026-12-26

## Core Pillars

These invariants **must never be broken**:

1. **Permadeath with progression loss** — Dead mercenaries are permanently lost along with their earned XP, equipment, and specialization.
   *Signed-off redesign amendment (design only, not live until Phase 1/3):*
   no levels/XP/skill trees/classes/rarity/shared stash; permadeath removes
   the person plus their personal kit recipe, bonded mods, deeds/scars record
   (Roll of Honour) and opens a roster slot; see
   `docs/design/MERCENARY_AND_SECTION_WORK.md`.

2. **No regeneration** — Mercenaries do not regenerate health. Downed mercs must be revived (Support only) or bleed out naturally.
   *Signed-off redesign amendment (design only, not live until Phase 3):*
   replace "Support only" with effective `aid` capability (first-aid
   satchel/medic kit or Stretcher-Bearer trait), 4 s/3 s channel, 25 HP cost,
   +50 heal, 30 s bleed-out, no self-revive; see
   `docs/design/MERCENARY_AND_SECTION_WORK.md` §5.3. Current code still
   enforces Support-only revive.

3. **Host-authoritative multiplayer** — Host decides all state transitions; clients predict but cannot override. All client inputs validated by host.

4. **Friendly fire disabled** — Players never damage teammates, even in "friendly fire" scenarios.

5. **Local saves only** - No cloud backup, no accounts, no telemetry. Save files live in local storage (`JANUS_SAVE_DIR` or `~/.janus` for Python; Godot `user://` in the client).

6. **$0 recurring cost** — No paid APIs, analytics, crash reporting, or account-based services.

## State Ownership Rules

| State | Owner | Notes |
|-------|-------|-------|
| Player roster | Host | Max 3 mercenaries per player, recruitment probabilities deterministic |
| Contract offering | Host | 2–3 options, difficulty/reward hidden until selection *(signed redesign, design only: show risk/standard-hard + intel, fee, optional bonus upfront; remove hidden flags and player-level multiplier — `MERCENARY_AND_SECTION_WORK.md` §3.2)* |
| Armory lock-in | Host | Players change loadout until locked; host enforces capacity rules *(signed redesign, design only: no armory/equip/lock-in/class capacity; personal kit recipe resolves to a host-validated snapshot at deploy — §2/§7)* |
| Mission state | Host | Objectives, outcomes, extraction state |
| Save file | Local player | Atomic writes with backup; recovery on startup |

## Multiplayer Edge Cases

These rules are implemented and tested in the pure-Python in-process session model (`game/src/net/transport.py`) and enforced in the Godot ENet session wrapper (`game/src/net/session_net.gd`). Any change to these rules requires tests and updated context docs; full gameplay replication/reconnect beyond the current basic transform/snapshot sync still requires an ADR.

1. **Host disconnect/crash** — Deployment either aborts (pre-deployment state restored, no rewards) or completes based on ADR decision
2. **Non-host reconnect while deployed** — Frozen merc removed; on reconnect restore host-held state per documented rules
3. **Disconnect during mission** — Merc frozen in place, mission outcome applies to remaining players
4. **Late join after deployment start** — Rejected (no late joins once mission begins)

## Content Constraints

- **Rarity baseline:** 1/15 probability for rare recruits (documented in `core/roster.py`)
- **Offering options:** Exactly 2–3 distinct options per contract per era rules
- **Equipment capacity:** Class-defined; loadout respects eligibility and capacity limits
- **Objective templates:** Data-driven, not hardcoded; same template system across eras

*Signed redesign amendment (design only, not live until roadmap phases land):*
rarity and class capacities are removed; recruitment uses Founder/Volunteer/
Contractor/Specialist/Renowned tiers with max 3 traits/max 2 bonded mods and
profile notes/effects; kit is a personal pattern/tier/manifest recipe (no
shared stash/locker/shop); see `docs/design/MERCENARY_AND_SECTION_WORK.md` and
`docs/design/PLAYTEST_ROADMAP.md`.

---

*Maintained in this repository; update alongside code and tests when an invariant changes.*
