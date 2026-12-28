# Multiplayer Session and Harness

**Status:** Partially implemented - pure-Python session rules + deterministic
in-process harness exist; real ENet transport and Godot clients pending

## Implemented (`game/src/net/transport.py`)

`GameSession` models host-authoritative party rules:

- Host plus up to 6 clients (`MAX_CLIENTS=6`, `MAX_PLAYERS=7`)
- Handshake rejects protocol version, app version, or content version mismatch
- Duplicate connected player id rejected; full party rejects with `party_full`
- States: `lobby`, `mission`, `ended`
- `lock_in`/`unlock` allowed only in lobby for connected players
- `start_mission(contract_id, by_player_id=None)`:
  - only host may start when caller id is provided
  - requires all connected players locked in
  - transitions to `mission`
- Late join after mission start rejected (`late_join_rejected`)
- Host disconnect ends session (`session_ended`, end reason
  `host_disconnected`); client disconnect during mission returns `merc_frozen`
  and mission continues
- `complete_mission()` transitions to `ended` with reason `mission_complete`

These are in-process state rules, not a network transport implementation.

## Deterministic Harness (`game/tests/harness/test_multiplayer.py`)

Pure-Python CLI, repeatable `--scenario`, no Godot/socket dependency:

| Scenario ID | Verifies |
|-------------|----------|
| `test_01_single_client_connect` | 1 host + 1 client connects |
| `test_02_lockin_enforced` | Mission blocked until all lock in |
| `test_03_mission_start_6_players` | 6 clients connect, overflow rejected, mission starts |
| `test_04_late_join_rejected` | Join after mission start rejected |
| `test_05_host_loss_session_end` | Host disconnect ends session |

Aliases from older doc names are accepted by the harness.

## Planned (Not Implemented)

- Real ENet peer/transport wrapper, message protocol/serialization
- Multi-process client harness, reconnect state sync, artifact collection
- Godot lobby/network scenes

## WW1 Protocol v3 & Side Selectable Contract Payload (Implemented 2026-12-28)

- Python `net.transport.PROTOCOL_VERSION = 3` and Godot
  `SessionNet.PROTOCOL_VERSION = "3"`; mismatched clients/hosts still reject
  clearly.
- Host contract/start payload includes `mission_id` and `player_side`
  (`british_commonwealth`/`german_empire`) in addition to id/era/difficulty/
  reward; clients construct the same `ContractData` (era default `ww1`) and
  emit mission start. `net_smoke_driver` starts WW1 mission ids/orders and ENet
  lobby + mission smokes pass.

## Godot ENet Mission Replication Additions (Implemented)

- `mission.gd` snapshot payloads include `enemies` fields (`id`, `pos`, `role`,
  `home`, `leash_center`), `battlefield` (compact `BattlefieldRules.net_snapshot`
  of hotspots/members) and `defense` (phase, wave index, wave enemy indices,
  wave delay, bonus/completed flags); send/broadcast/apply keep defaults for
  older callers.
- `BattlefieldRuntime` (`Mission/Battlefield`) steps rules only on host/solo
  and broadcasts compact snapshots at 4 Hz via reliable authority RPC
  `_net_battlefield_snapshot`; clients apply them and never step rules.
- Defense choice/product flow is host-authoritative: hold-E request RPC
  `_request_start_defense_rpc` -> host validation (alive, near assault
  position, capture complete) -> `_begin_defense`; wave spawns/repel/finish are
  replicated by `_net_defense_state` (spawn specs, indices, phase) and the
  mission snapshot. Bonus XP is applied once by `GameState.extract_all` on the
  host and replicated via the existing `_apply_extract_result` flow; clients
  receive the completed result after host extraction.
- `net_smoke_driver.gd` clears the designated mission force for `capture`
  objectives before completing capture, then completes `extract`; automated
  lobby and mission ENet smokes pass on this branch.
