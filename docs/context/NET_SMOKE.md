# ENet 2-Instance Smoke (Manual / Automated)

**Status:** Manual checklist + automated headless smoke command (not CI)
**Last updated:** 2026-12-25

Use this to smoke the real Godot ENet lobby/mission skeleton after net changes.

## Setup

```bash
python tools/dev.py net-smoke
# or launch both instances:
python tools/dev.py net-smoke --launch
# or run automated headless smoke (real ENet connect/lock/start):
python tools/dev.py net-smoke --auto
```

The command uses `GODOT_BIN`/`--godot` and separate `--user-data-dir` paths under the temp directory.
`--auto` uses `--net-smoke=host/client` command-line args and prints `NET_SMOKE PASS` on success.

## Checklist

1. **Host starts lobby**
   - Instance A: Hub -> Multiplayer Lobby -> enter name -> Host Session.
   - Expected: status shows connected/host, player list shows host.

2. **Client joins**
   - Instance B: Hub -> Multiplayer Lobby -> enter name/address `127.0.0.1` -> Join Session.
   - Expected: both lobbies show both players.

3. **Lock-in + start**
   - Both toggle Lock-In.
   - Host clicks Start Mission.
   - Expected: both load the 3D mission with the same selected contract/mission context.

4. **Mission sync smoke**
   - Move both players: remote capsules should update.
   - Host/client shoot enemies: enemy HP/death should stay consistent.
   - Complete objectives in order and extract.
   - Expected: no duplicate fail/extract transitions; both return to Results.

5. **Disconnect behavior**
   - Repeat and close host (or client) during lobby/mission.
   - Expected: other side receives session error and returns to a safe screen (no hang/crash).

## Limits (current)

- Automated smoke covers connect/lock/start/mission_started only (not full gameplay).
- Not wired into CI (no two-process Godot job yet).
- Movement replication is basic (position sync only).
- Enemy/player combat simulation is still a skeleton; host authority is partial.
