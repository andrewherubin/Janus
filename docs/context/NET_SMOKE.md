# ENet 2-Instance Smoke (Manual / Automated)

**Status:** Automated headless smoke in CI + manual 2-PC checklist
**Last updated:** 2026-12-27

Use this to smoke the real Godot ENet lobby/mission flow after net changes.

## Setup

```bash
python tools/dev.py net-smoke
# or launch both instances:
python tools/dev.py net-smoke --launch
# or run automated headless smoke (real ENet connect/lock/start):
python tools/dev.py net-smoke --auto
# or also load mission, complete objectives, extract, and expect a result:
python tools/dev.py net-smoke --auto --mode mission
```

The command uses `GODOT_BIN`/`--godot` and separate `--user-data-dir` paths under the temp directory.
`--auto` uses `--net-smoke=host/client` command-line args and prints `NET_SMOKE PASS` on success.
CI runs both `--auto` and `--auto --mode mission` after importing project resources.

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
   - Move both players: remote character models should move and face accordingly.
   - Host/client shoot enemies: enemy HP/death should stay consistent.
   - Complete objectives in order and extract.
   - Expected: no duplicate fail/extract transitions; both return to Results.

5. **Disconnect behavior**
   - Repeat and close host (or client) during lobby/mission.
   - Expected: other side receives session error and returns to a safe screen (no hang/crash).

6. **Version mismatch and late join**
   - Host and client built from different `VERSION` files: expected client rejection with a clear version-mismatch error.
   - After mission start, attempt a second client join: expected `late_join` rejection, rejected client error, and existing players/session unaffected.

## Limits (current)

- Automated lobby smoke covers connect/lock/start with matching `VERSION`; automated mission smoke covers
  mission load, objectives, extraction, and result expectation.
- Version-mismatch and late-join rejection decision logic is covered by `tests/unit/session_net_test.gd`;
  manual 2-PC validation of those scenarios is still pending.
- Full real ENet gameplay replication beyond the current RPC/snapshot set
  (interpolation/prediction, late-session reconnect state sync, matchmaking) is
  not implemented.
- Movement replication is basic (position + look yaw sync); manual real 2-PC LAN
  validation is still pending.
- Mid-mission reconnect/session recovery is explicitly deferred out of V1
  (ADR-0003). The Lobby screen does not yet spell out that limitation; document
  it in playtest notes until UI copy is updated.
- Host ENet listens on UDP port 7000 by default; allow it through Windows
  Firewall on the host PC for a 2-PC LAN check.

## Manual 2-PC LAN Sign-Off

Record each run before claiming V1 multiplayer validation. Until this table
has a real completed entry, manual 2-PC LAN validation is **pending**.

| Date | Build VERSION / SHA | Host PC/OS | Client PC/OS | Network | Result | Tester / Notes |
|---|---|---|---|---|---|---|
| _(pending)_ | | | | | | |

Checklist to attach to the sign-off row: host/join, lock-in/start, same
contract/sector on both, movement/yaw sync, firing/tracers/impacts/enemy
damage sync, objective/capture/defense/extract results consistency, downed/
revive/fail/abort consistency, disconnect mid-mission, host close, wrong
VERSION rejection, post-start late-join rejection, and no stuck input/cursor.
