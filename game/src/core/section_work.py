"""Pure deterministic Section Work co-op rules (stdlib + core only).

Soft roles and advisory coverage (never classes/caps/locks), 1-7 player
scaling, crew-task timing with generic fallbacks, overwatch pin and lane
coverage/breach helpers, capability-gated revive, team relief and explicit
abandon-down, capped credits/citations and contract-only field stores.
"""

from __future__ import annotations

from typing import Any, Dict, List, Mapping, Optional, Sequence, Tuple

from core.kit_patterns import CREW_TASK_IDS

BLEEDOUT_SECONDS = 30.0
REVIVE_CHANNEL_STANDARD_S = 4.0
REVIVE_CHANNEL_TRAIT_S = 3.0
REVIVE_AID_THRESHOLD = 2
REVIVE_HP_COST = 25
REVIVE_HEAL = 50
NO_SELF_REVIVE = True
ABANDON_DOWN_HOLD_S = 3.0
RELIEF_REQUIRES_ALL_LIVING = True
PIN_THRESHOLD = 4.0
SPOTTER_BONUS = 1.0
SPOTTER_RECON_THRESHOLD = 3.0
LANE_POWER_WEIGHTS: Dict[str, float] = {
    "overwatch": 1.0,
    "assault": 0.5,
    "shield": 0.5,
    "formation": 0.5,
    "melee": 0.25,
}
CREDIT_UNIT_CAPS: Dict[str, int] = {
    "hold_lane": 4,
    "assault_point": 4,
    "pick_target": 3,
    "breach_obstacle": 3,
    "scout_route": 3,
    "call_support": 2,
    "treat_casualty": 3,
    "break_formation": 3,
    "resupply": 2,
}
CITATION_IDS: Tuple[str, ...] = (
    "no_one_left_behind",
    "wire_and_wire",
    "held_the_line",
    "registered_call",
    "brought_them_in",
)
DEED_IDS: Tuple[str, ...] = (
    "took_strongpoint",
    "bombed_dugout",
    "held_the_line",
    "repelled_the_wave",
    "stopped_the_patrol",
    "recovered_orders",
    "reported_lanes",
    "hard_extraction",
    "wire_under_fire",
    "brought_home",
    "flawless_hold",
    "saved_ally",
    "no_one_left_behind",
)
SCALING_BRACKET_FIELDS: Tuple[str, ...] = (
    "wave_mult",
    "active_lanes",
    "lane_power_mult",
    "defender_mult",
    "frontage",
    "extra_parallel_sites",
)
SCALING_TABLE_KEYS: Tuple[str, ...] = ("1", "2", "3", "4", "5", "6", "7")
SCALING_BRACKETS: Dict[str, Dict[str, Any]] = {
    "1": {
        "wave_mult": 0.40,
        "active_lanes": 1,
        "lane_power_mult": 1.70,
        "defender_mult": 0.70,
        "frontage": 1,
        "extra_parallel_sites": 0,
    },
    "2": {
        "wave_mult": 0.55,
        "active_lanes": 2,
        "lane_power_mult": 1.20,
        "defender_mult": 0.85,
        "frontage": 2,
        "extra_parallel_sites": 0,
    },
    "3": {
        "wave_mult": 0.65,
        "active_lanes": 2,
        "lane_power_mult": 1.00,
        "defender_mult": 0.95,
        "frontage": 2,
        "extra_parallel_sites": 0,
    },
    "4": {
        "wave_mult": 1.00,
        "active_lanes": 3,
        "lane_power_mult": 1.00,
        "defender_mult": 1.00,
        "frontage": 2,
        "extra_parallel_sites": 0,
    },
    "5": {
        "wave_mult": 1.15,
        "active_lanes": 3,
        "lane_power_mult": 1.00,
        "defender_mult": 1.10,
        "frontage": 2,
        "extra_parallel_sites": 1,
    },
    "6": {
        "wave_mult": 1.30,
        "active_lanes": 4,
        "lane_power_mult": 1.00,
        "defender_mult": 1.15,
        "frontage": 2,
        "extra_parallel_sites": 1,
    },
    "7": {
        "wave_mult": 1.45,
        "active_lanes": 4,
        "lane_power_mult": 1.00,
        "defender_mult": 1.20,
        "frontage": 2,
        "extra_parallel_sites": 2,
    },
}
FIELD_STORE_SIDE_SELECTORS: Tuple[str, ...] = ("own", "enemy")
GENERIC_SOURCES: Tuple[str, ...] = ("baseline", "field_store", "prop", "aid_post")


class SectionWorkError(ValueError):
    """Raised for invalid Section Work inputs, configs or data."""


def _fail(message: str) -> None:
    raise SectionWorkError(message)


def _is_number(value: Any) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool)


def _is_int(value: Any) -> bool:
    return isinstance(value, int) and not isinstance(value, bool)


def _require_mapping(value: Any, label: str) -> Mapping[str, Any]:
    if not isinstance(value, Mapping):
        _fail(f"{label} must be an object")
    return value


def _require_list(value: Any, label: str, *, non_empty: bool = False) -> List[Any]:
    if not isinstance(value, (list, tuple)):
        _fail(f"{label} must be a list")
    items = list(value)
    if non_empty and not items:
        _fail(f"{label} must be a non-empty list")
    return items


def _require_str(mapping: Mapping[str, Any], key: str, label: str) -> str:
    value = mapping.get(key)
    if not isinstance(value, str) or not value.strip():
        _fail(f"{label} missing non-empty {key!r}")
    return value


def _require_exact_keys(mapping: Mapping[str, Any], allowed: Sequence[str], label: str) -> None:
    keys = set(mapping.keys())
    extra = sorted(str(key) for key in keys - set(allowed))
    if extra:
        _fail(f"{label} has unknown field(s): {extra}")
    missing = [key for key in allowed if key not in keys]
    if missing:
        _fail(f"{label} missing field(s): {missing}")


def _caps_of(entity: Mapping[str, Any]) -> Mapping[str, Any]:
    caps = entity.get("effective_capabilities", entity.get("capabilities", {}))
    if not isinstance(caps, Mapping):
        _fail("capabilities must be an object")
    return caps


def derive_roles(capabilities: Mapping[str, Any]) -> List[str]:
    """Advisory soft capability tags (>=2 effective) sorted by capability id."""
    caps = _require_mapping(capabilities, "capabilities")
    roles: List[str] = []
    for cap in sorted(caps.keys()):
        value = caps[cap]
        if not _is_number(value):
            _fail(f"capability {cap} must be numeric")
        if float(value) + 1e-9 >= 2.0:
            roles.append(str(cap))
    return roles


def section_coverage(players: Sequence[Mapping[str, Any]]) -> Dict[str, Any]:
    """Advisory section role summary; no class caps, locks or blocking."""
    player_list = _require_list(players, "players")
    entries: List[Dict[str, Any]] = []
    role_counts: Dict[str, int] = {}
    for index, raw_player in enumerate(player_list):
        player = _require_mapping(raw_player, f"players[{index}]")
        player_id = str(player.get("merc_uuid", player.get("id", f"P{index + 1}")))
        roles = derive_roles(_caps_of(player))
        entries.append({"id": player_id, "roles": roles})
        for role in roles:
            role_counts[role] = role_counts.get(role, 0) + 1
    return {
        "advisory": True,
        "blocking": False,
        "player_count": len(entries),
        "players": entries,
        "role_counts": {role: role_counts[role] for role in sorted(role_counts)},
    }


def validate_player_scaling(table: Any) -> None:
    """Validate a 1-7 bracket table: exact fields, monotonic counts, never HP/aim."""
    doc = _require_mapping(table, "player_scaling")
    keys = sorted(str(key) for key in doc.keys())
    if keys != sorted(SCALING_TABLE_KEYS):
        _fail("player_scaling must define exact player count keys 1..7")
    previous: Optional[Dict[str, Any]] = None
    for key in SCALING_TABLE_KEYS:
        bracket = _require_mapping(doc.get(key), f"player_scaling[{key}]")
        extra = sorted(str(field) for field in set(bracket.keys()) - set(SCALING_BRACKET_FIELDS))
        if extra:
            _fail(f"player_scaling[{key}] has unknown field(s): {extra}")
        missing = [field for field in SCALING_BRACKET_FIELDS if field not in bracket]
        if missing:
            _fail(f"player_scaling[{key}] missing field(s): {missing}")
        for field in ("wave_mult", "lane_power_mult", "defender_mult"):
            value = bracket.get(field)
            if not _is_number(value) or float(value) <= 0.0:
                _fail(f"player_scaling[{key}].{field} must be positive")
        for field in ("active_lanes", "frontage"):
            value = bracket.get(field)
            if not _is_int(value) or int(value) < 1:
                _fail(f"player_scaling[{key}].{field} must be an integer >= 1")
        extra_sites = bracket.get("extra_parallel_sites")
        if not _is_int(extra_sites) or int(extra_sites) < 0:
            _fail(f"player_scaling[{key}].extra_parallel_sites must be an integer >= 0")
        if previous is not None:
            for field in ("wave_mult", "defender_mult"):
                if float(bracket[field]) + 1e-9 < float(previous[field]):
                    _fail(f"player_scaling {field} must be non-decreasing")
            for field in ("active_lanes", "frontage", "extra_parallel_sites"):
                if int(bracket[field]) < int(previous[field]):
                    _fail(f"player_scaling {field} must be non-decreasing")
        previous = dict(bracket)


def resolve_scaling(mission_scaling: Any, player_count: int) -> Dict[str, Any]:
    """Select the exact 1-7 bracket for a mission; counts/lanes/sites only."""
    validate_player_scaling(mission_scaling)
    if not _is_int(player_count) or player_count < 1 or player_count > 7:
        _fail("player_count must be an integer between 1 and 7")
    key = str(player_count)
    bracket = dict(mission_scaling[key])
    result = {
        "player_count": int(player_count),
        "scaling_bracket": int(player_count),
    }
    for field in SCALING_BRACKET_FIELDS:
        result[field] = bracket[field]
    return result


def resolve_work(caps: Mapping[str, Any], task: Mapping[str, Any]) -> Dict[str, Any]:
    """Resolve specialist-fast vs generic-slower work for one crew task."""
    capabilities = _require_mapping(caps, "caps")
    entry = _require_mapping(task, "task")
    task_id = _require_str(entry, "id", "task")
    if task_id not in CREW_TASK_IDS:
        _fail(f"unknown crew task {task_id!r}")
    caps_list = _require_list(entry.get("caps"), f"task {task_id} caps", non_empty=True)
    threshold = entry.get("threshold")
    fast_seconds = entry.get("fast_seconds")
    generic_seconds = entry.get("generic_seconds")
    source = _require_str(entry, "generic_source", f"task {task_id}")
    if source not in GENERIC_SOURCES:
        _fail(f"task {task_id} has invalid generic_source {source!r}")
    if not _is_number(threshold) or float(threshold) <= 0.0:
        _fail(f"task {task_id} threshold must be positive")
    if not _is_number(fast_seconds) or float(fast_seconds) <= 0.0:
        _fail(f"task {task_id} fast_seconds must be positive")
    if not _is_number(generic_seconds) or float(generic_seconds) <= float(fast_seconds):
        _fail(f"task {task_id} generic_seconds must exceed fast_seconds")
    best = 0.0
    for cap in caps_list:
        if not isinstance(cap, str) or not cap.strip():
            _fail(f"task {task_id} caps entries must be non-empty strings")
        value = capabilities.get(cap, 0)
        if not _is_number(value):
            _fail(f"capability {cap} must be numeric")
        best = max(best, float(value))
    specialist = best + 1e-9 >= float(threshold)
    seconds = float(fast_seconds) if specialist else float(generic_seconds)
    return {
        "task_id": task_id,
        "seconds": seconds,
        "specialist": specialist,
        "generic": not specialist,
        "generic_source": source,
        "fast_seconds": float(fast_seconds),
        "generic_seconds": float(generic_seconds),
        "best_capability": best,
        "threshold": float(threshold),
    }


def work_seconds(caps: Mapping[str, Any], task: Mapping[str, Any]) -> float:
    """Return fast specialist seconds or slower generic fallback seconds."""
    return float(resolve_work(caps, task)["seconds"])


def pin_strength(crew_caps: Sequence[Mapping[str, Any]]) -> float:
    """Overwatch pin strength for a crew; recon>=3 spotter adds a bonus."""
    crew = _require_list(crew_caps, "crew_caps")
    fire = 0.0
    has_spotter = False
    for index, raw_caps in enumerate(crew):
        caps = _require_mapping(raw_caps, f"crew_caps[{index}]")
        overwatch = caps.get("overwatch", 0)
        recon = caps.get("recon", 0)
        if not _is_number(overwatch) or not _is_number(recon):
            _fail("crew capabilities must be numeric")
        fire += float(overwatch)
        if float(recon) + 1e-9 >= SPOTTER_RECON_THRESHOLD:
            has_spotter = True
    if fire <= 0.0:
        return 0.0
    if has_spotter:
        fire += SPOTTER_BONUS
    return round(fire, 4)


def is_pinned(crew_caps: Sequence[Mapping[str, Any]]) -> bool:
    return pin_strength(crew_caps) + 1e-9 >= PIN_THRESHOLD


def lane_power(capabilities: Mapping[str, Any]) -> float:
    caps = _require_mapping(capabilities, "capabilities")
    total = 0.0
    for field, weight in LANE_POWER_WEIGHTS.items():
        value = caps.get(field, 0)
        if not _is_number(value):
            _fail(f"capability {field} must be numeric")
        total += weight * float(value)
    return round(total, 4)


def lane_coverage(
    defenders: Sequence[Mapping[str, Any]],
    lane_threats: Sequence[float],
    lane_power_mult: float = 1.0,
) -> Dict[str, Any]:
    """Deterministically assign defenders to the highest remaining threat lane."""
    threats = _require_list(lane_threats, "lane_threats", non_empty=True)
    for index, threat in enumerate(threats):
        if not _is_number(threat) or float(threat) < 0.0:
            _fail(f"lane_threats[{index}] must be non-negative")
    if not _is_number(lane_power_mult) or float(lane_power_mult) <= 0.0:
        _fail("lane_power_mult must be positive")
    entries: List[Tuple[str, float]] = []
    for index, raw_defender in enumerate(_require_list(defenders, "defenders")):
        defender = _require_mapping(raw_defender, f"defenders[{index}]")
        defender_id = str(defender.get("id", defender.get("merc_uuid", f"D{index + 1}")))
        caps = _caps_of(defender)
        entries.append((defender_id, lane_power(caps)))
    entries.sort(key=lambda item: (-item[1], item[0]))
    remaining = [float(threat) for threat in threats]
    lanes: List[List[str]] = [[] for _ in threats]
    for defender_id, power in entries:
        best_index = 0
        for idx in range(len(remaining)):
            if remaining[idx] > remaining[best_index]:
                best_index = idx
        if remaining[best_index] <= 0.0:
            best_index = 0
        lanes[best_index].append(defender_id)
        remaining[best_index] -= power * float(lane_power_mult)
    deficits = [max(0.0, round(value, 6)) for value in remaining]
    breached = [value > 1e-9 for value in deficits]
    return {
        "lanes": lanes,
        "remaining": deficits,
        "breached": breached,
        "covered": not any(breached),
        "total_deficit": round(sum(deficits), 6),
    }


def lane_is_breached(deficit: float) -> bool:
    if not _is_number(deficit):
        _fail("deficit must be numeric")
    return float(deficit) > 1e-9


def breach_pressure(deficit: float, dt: float) -> float:
    if not _is_number(deficit) or not _is_number(dt) or float(dt) < 0.0:
        _fail("breach_pressure expects numeric deficit and non-negative dt")
    return max(0.0, float(deficit)) * float(dt)


def breach_accumulate(current_breach: float, deficit: float, dt: float) -> float:
    if not _is_number(current_breach) or float(current_breach) < 0.0:
        _fail("current_breach must be non-negative")
    return round(float(current_breach) + breach_pressure(deficit, dt), 6)


def revive_capability(resolved: Mapping[str, Any]) -> bool:
    """Effective aid >= 2 qualifies a rescuer (medic kit or Stretcher trait)."""
    kit = _require_mapping(resolved, "resolved kit")
    caps = _caps_of(kit)
    aid = caps.get("aid", 0)
    if not _is_number(aid):
        _fail("aid capability must be numeric")
    return float(aid) + 1e-9 >= float(REVIVE_AID_THRESHOLD)


def revive_channel_s(resolved: Mapping[str, Any]) -> float:
    """Revive channel: 4.0 s standard, 3.0 s with Stretcher-Bearer."""
    kit = _require_mapping(resolved, "resolved kit")
    trait_ids = kit.get("trait_ids", [])
    if isinstance(trait_ids, (list, tuple)) and "stretcher_bearer" in trait_ids:
        return REVIVE_CHANNEL_TRAIT_S
    if bool(kit.get("has_stretcher_bearer", False)):
        return REVIVE_CHANNEL_TRAIT_S
    return REVIVE_CHANNEL_STANDARD_S


def revive_profile(resolved: Mapping[str, Any]) -> Dict[str, Any]:
    kit = _require_mapping(resolved, "resolved kit")
    return {
        "can_revive": revive_capability(kit),
        "channel_seconds": revive_channel_s(kit),
        "hp_cost": REVIVE_HP_COST,
        "heal": REVIVE_HEAL,
        "bleedout_seconds": BLEEDOUT_SECONDS,
        "self_revive": False,
        "requires_other": True,
    }


def revive_validation(
    reviver: Mapping[str, Any],
    target: Mapping[str, Any],
    *,
    in_range: bool = True,
) -> Dict[str, Any]:
    """Host-side revive request check (capability, alive, range, no self-revive)."""
    reviver_doc = _require_mapping(reviver, "reviver")
    target_doc = _require_mapping(target, "target")
    resolved = _require_mapping(reviver_doc.get("resolved", reviver_doc.get("kit", {})), "reviver resolved")
    channel = revive_channel_s(resolved)
    base = {
        "channel_seconds": channel,
        "hp_cost": REVIVE_HP_COST,
        "heal": REVIVE_HEAL,
        "bleedout_seconds": BLEEDOUT_SECONDS,
        "self_revive": False,
    }
    reviver_id = reviver_doc.get("id", reviver_doc.get("merc_uuid"))
    target_id = target_doc.get("id", target_doc.get("merc_uuid"))
    reason = ""
    if reviver_id is not None and target_id is not None and str(reviver_id) == str(target_id):
        reason = "self_revive_forbidden"
    elif not bool(reviver_doc.get("alive", True)):
        reason = "reviver_dead"
    elif bool(reviver_doc.get("downed", False)):
        reason = "reviver_down"
    elif not bool(target_doc.get("alive", True)):
        reason = "target_dead"
    elif not bool(target_doc.get("downed", False)):
        reason = "target_not_downed"
    elif not revive_capability(resolved):
        reason = "no_aid_capability"
    elif not bool(in_range):
        reason = "out_of_range"
    return {"ok": reason == "", "reason": reason, **base}


def apply_revive_effect(reviver_hp: float, target_hp: float, target_max_hp: float) -> Dict[str, Any]:
    for label, value in (
        ("reviver_hp", reviver_hp),
        ("target_hp", target_hp),
        ("target_max_hp", target_max_hp),
    ):
        if not _is_number(value):
            _fail(f"{label} must be numeric")
    reviver_after = max(0.0, float(reviver_hp) - REVIVE_HP_COST)
    target_after = min(float(target_max_hp), max(0.0, float(target_hp) + REVIVE_HEAL))
    return {
        "reviver_hp": reviver_after,
        "target_hp": target_after,
        "target_downed": False,
        "target_bleed_remaining": 0.0,
    }


def bleedout_remaining(downed_at: float, now: float) -> float:
    if not _is_number(downed_at) or not _is_number(now):
        _fail("bleedout times must be numeric")
    elapsed = max(0.0, float(now) - float(downed_at))
    return max(0.0, round(BLEEDOUT_SECONDS - elapsed, 6))


def bleedout_expired(downed_at: float, now: float) -> bool:
    return bleedout_remaining(downed_at, now) <= 1e-9


def _player_list(players: Sequence[Mapping[str, Any]]) -> List[Mapping[str, Any]]:
    result: List[Mapping[str, Any]] = []
    for index, raw in enumerate(_require_list(players, "players")):
        result.append(_require_mapping(raw, f"players[{index}]"))
    return result


def _player_id(player: Mapping[str, Any], index: int) -> str:
    return str(player.get("id", player.get("merc_uuid", f"P{index + 1}")))


def relief_gate(players: Sequence[Mapping[str, Any]]) -> Dict[str, Any]:
    """Team relief: all living connected players must be in the relief zone."""
    parsed = _player_list(players)
    living_ids: List[str] = []
    connected_living: List[Tuple[str, bool]] = []
    for index, player in enumerate(parsed):
        player_id = _player_id(player, index)
        if not bool(player.get("alive", True)):
            continue
        if bool(player.get("left_behind", False)):
            continue
        living_ids.append(player_id)
        if bool(player.get("connected", True)):
            connected_living.append((player_id, bool(player.get("in_zone", False))))
    waiting = sorted(player_id for player_id, in_zone in connected_living if not in_zone)
    can_relieve = bool(connected_living) and not waiting
    return {
        "can_relieve": can_relieve,
        "waiting_ids": waiting,
        "living_count": len(living_ids),
        "connected_living_count": len(connected_living),
        "all_living_in_zone": can_relieve,
    }


def can_abandon_down(
    players: Sequence[Mapping[str, Any]],
    hold_active: bool,
    hold_elapsed_seconds: float,
) -> Dict[str, Any]:
    """Explicit 3 s abandon-down hold at relief; never silent auto-abandon."""
    parsed = _player_list(players)
    if not _is_number(hold_elapsed_seconds) or float(hold_elapsed_seconds) < 0.0:
        _fail("hold_elapsed_seconds must be non-negative")
    downed_ids: List[str] = []
    survivor_ids: List[str] = []
    survivors_out_of_zone: List[str] = []
    for index, player in enumerate(parsed):
        player_id = _player_id(player, index)
        if not bool(player.get("alive", True)) or bool(player.get("left_behind", False)):
            continue
        if not bool(player.get("connected", True)):
            continue
        if bool(player.get("downed", False)):
            downed_ids.append(player_id)
        else:
            survivor_ids.append(player_id)
            if not bool(player.get("in_zone", False)):
                survivors_out_of_zone.append(player_id)
    blockers: List[str] = []
    if not downed_ids:
        blockers.append("no_downed_casualty")
    if not survivor_ids:
        blockers.append("no_living_survivor")
    elif survivors_out_of_zone:
        blockers.append("survivors_not_at_relief")
    if not bool(hold_active):
        blockers.append("hold_not_active")
    elapsed = float(hold_elapsed_seconds)
    remaining = max(0.0, round(ABANDON_DOWN_HOLD_S - elapsed, 6))
    ready = not blockers and elapsed + 1e-9 >= ABANDON_DOWN_HOLD_S
    return {
        "can_abandon": ready,
        "ready": ready,
        "hold_seconds": ABANDON_DOWN_HOLD_S,
        "held_seconds": round(elapsed, 6),
        "remaining_seconds": remaining,
        "downed_ids": sorted(downed_ids),
        "left_behind_ids": sorted(downed_ids) if ready else [],
        "blockers": blockers,
    }


def relief_outcome(
    players: Sequence[Mapping[str, Any]],
    hold_active: bool = False,
    hold_elapsed_seconds: float = 0.0,
) -> Dict[str, Any]:
    gate = relief_gate(players)
    if gate["can_relieve"]:
        return {
            "status": "relief",
            "outcome": "extracted",
            "left_behind_ids": [],
            "waiting_ids": [],
        }
    abandon = can_abandon_down(players, hold_active, hold_elapsed_seconds)
    if abandon["can_abandon"]:
        survivors: List[str] = []
        for index, player in enumerate(_player_list(players)):
            if not bool(player.get("alive", True)) or bool(player.get("left_behind", False)):
                continue
            if bool(player.get("downed", False)):
                continue
            survivors.append(_player_id(player, index))
        return {
            "status": "abandon_withdraw",
            "outcome": "withdrawn",
            "left_behind_ids": abandon["left_behind_ids"],
            "survivor_ids": sorted(survivors),
            "waiting_ids": gate["waiting_ids"],
        }
    return {
        "status": "waiting",
        "outcome": "",
        "left_behind_ids": [],
        "waiting_ids": gate["waiting_ids"],
        "blockers": abandon["blockers"],
    }


def credits_aggregate(
    events: Sequence[Mapping[str, Any]],
    peers: Sequence[str] = (),
) -> Dict[str, Dict[str, int]]:
    """Aggregate capped Section Work credits per peer/task/instance (no score)."""
    totals: Dict[str, Dict[str, int]] = {}
    for peer in peers:
        totals[str(peer)] = {}
    seen: set[Tuple[str, str, str]] = set()
    for index, raw_event in enumerate(_require_list(events, "credit events")):
        event = _require_mapping(raw_event, f"credit event[{index}]")
        peer_id = _require_str(event, "peer_id", f"credit event[{index}]")
        task_id = _require_str(event, "task_id", f"credit event[{index}]")
        instance_id = _require_str(event, "instance_id", f"credit event[{index}]")
        if task_id not in CREW_TASK_IDS:
            _fail(f"credit event[{index}] unknown crew task {task_id!r}")
        units = event.get("units", 1)
        if not _is_int(units) or units < 0:
            _fail(f"credit event[{index}] units must be a non-negative integer")
        player_bucket = totals.setdefault(peer_id, {})
        key = (peer_id, task_id, instance_id)
        if key in seen or units == 0:
            continue
        seen.add(key)
        current = player_bucket.get(task_id, 0)
        cap = CREDIT_UNIT_CAPS[task_id]
        player_bucket[task_id] = min(cap, current + int(units))
    return {peer: dict(totals[peer]) for peer in sorted(totals)}


def citations_for(
    team_events: Mapping[str, Any],
    credits: Optional[Mapping[str, Mapping[str, int]]] = None,
) -> List[str]:
    """Cosmetic team-level citations; notable-only, never ranking or bonuses."""
    events = _require_mapping(team_events, "team_events")
    outcome = str(events.get("outcome", ""))
    extracted = outcome in ("extracted", "completed", "victory")
    player_count = int(events.get("player_count", 1))
    citations: List[str] = []
    if (
        player_count >= 2
        and extracted
        and bool(events.get("all_living_extracted", False))
        and not list(events.get("left_behind_ids", []))
    ):
        citations.append("no_one_left_behind")
    wire_cuts = int(events.get("wire_cuts", 0))
    if wire_cuts == 0 and credits is not None:
        wire_cuts = sum(int(bucket.get("breach_obstacle", 0)) for bucket in credits.values())
    if extracted and wire_cuts >= 2:
        citations.append("wire_and_wire")
    waves_total = int(events.get("waves_total", 0))
    waves_repelled = int(events.get("waves_repelled", 0))
    if (
        extracted
        and waves_total >= 1
        and waves_repelled >= waves_total
        and int(events.get("lane_breaches", 0)) == 0
    ):
        citations.append("held_the_line")
    if extracted and bool(events.get("registered_call", False)):
        citations.append("registered_call")
    if extracted and int(events.get("revives", 0)) >= 1:
        citations.append("brought_them_in")
    return citations


def validate_withdraw_config(withdraw: Any) -> None:
    """Validate mission withdraw rules: team relief and explicit 3 s abandon-down."""
    doc = _require_mapping(withdraw, "withdraw")
    _require_exact_keys(
        doc,
        ["team_relief", "abandon_down", "disconnect_freeze", "late_join_rejected"],
        "withdraw",
    )
    team_relief = _require_mapping(doc.get("team_relief"), "withdraw team_relief")
    _require_exact_keys(team_relief, ["requires_all_living", "allow_single_yank"], "withdraw team_relief")
    if team_relief.get("requires_all_living") is not True:
        _fail("withdraw team_relief requires_all_living must be true")
    if team_relief.get("allow_single_yank") is not False:
        _fail("withdraw team_relief allow_single_yank must be false")
    abandon = _require_mapping(doc.get("abandon_down"), "withdraw abandon_down")
    _require_exact_keys(
        abandon,
        ["hold_seconds", "downed_outcome", "no_auto_abandon", "permadeath"],
        "withdraw abandon_down",
    )
    hold = abandon.get("hold_seconds")
    if not _is_number(hold) or abs(float(hold) - ABANDON_DOWN_HOLD_S) > 1e-9:
        _fail("withdraw abandon_down hold_seconds must be 3.0")
    if abandon.get("downed_outcome") != "left_behind":
        _fail("withdraw abandon_down downed_outcome must be left_behind")
    if abandon.get("no_auto_abandon") is not True:
        _fail("withdraw abandon_down no_auto_abandon must be true")
    if abandon.get("permadeath") is not True:
        _fail("withdraw abandon_down permadeath must be true")
    if doc.get("disconnect_freeze") is not True:
        _fail("withdraw disconnect_freeze must be true")
    if doc.get("late_join_rejected") is not True:
        _fail("withdraw late_join_rejected must be true")


def validate_field_store(
    store: Any,
    manifest: Mapping[str, Any],
    player_sides: Optional[Sequence[str]] = None,
) -> None:
    """Strict contract-only field store validation against era/side manifest items."""
    doc = _require_mapping(manifest, "era kit manifest")
    store_doc = _require_mapping(store, "field store")
    _require_exact_keys(store_doc, ["id", "label", "anchor_id", "side_selector", "items"], "field store")
    _require_str(store_doc, "id", "field store")
    _require_str(store_doc, "label", "field store")
    _require_str(store_doc, "anchor_id", "field store")
    selector = _require_str(store_doc, "side_selector", "field store")
    if selector not in FIELD_STORE_SIDE_SELECTORS:
        _fail(f"field store side_selector must be one of {FIELD_STORE_SIDE_SELECTORS}")
    era_id = _require_str(doc, "era_id", "era kit manifest")
    manifest_sides = doc.get("sides", [])
    required_sides = list(player_sides) if player_sides is not None else list(manifest_sides)
    items_map = _require_mapping(doc.get("items"), "era kit manifest items")
    entries = _require_list(store_doc.get("items"), "field store items", non_empty=True)
    seen_items: List[str] = []
    for index, raw_entry in enumerate(entries):
        entry = _require_mapping(raw_entry, f"field store items[{index}]")
        allowed = ["item_id", "uses", "use_seconds", "task_id"]
        extra = sorted(str(key) for key in set(entry.keys()) - set(allowed))
        if extra:
            _fail(f"field store item[{index}] has unknown field(s): {extra}")
        item_id = _require_str(entry, "item_id", f"field store item[{index}]")
        if item_id in seen_items:
            _fail(f"field store duplicate item {item_id!r}")
        seen_items.append(item_id)
        uses = entry.get("uses")
        if not _is_int(uses) or uses < 1:
            _fail(f"field store item {item_id} uses must be an integer >= 1")
        use_seconds = entry.get("use_seconds")
        if not _is_number(use_seconds) or float(use_seconds) <= 0.0:
            _fail(f"field store item {item_id} use_seconds must be positive")
        if "task_id" in entry:
            task_id = _require_str(entry, "task_id", f"field store item {item_id}")
            if task_id not in CREW_TASK_IDS:
                _fail(f"field store item {item_id} unknown task_id {task_id!r}")
        item = items_map.get(item_id)
        if not isinstance(item, Mapping):
            _fail(f"field store references unknown item {item_id!r}")
        if item.get("era_id") != era_id:
            _fail(f"field store item {item_id} cross-era {item.get('era_id')!r} != {era_id!r}")
        item_sides = item.get("sides", [])
        for side in required_sides:
            if side not in item_sides:
                _fail(f"field store item {item_id} wrong-side for {side!r}")


def validate_field_stores(
    stores: Any,
    manifest: Mapping[str, Any],
    player_sides: Optional[Sequence[str]] = None,
) -> None:
    entries = _require_list(stores, "field_stores", non_empty=True)
    if len(entries) < 1 or len(entries) > 2:
        _fail("each mission must define 1-2 field stores")
    seen_ids: List[str] = []
    for raw_store in entries:
        store = _require_mapping(raw_store, "field store")
        store_id = _require_str(store, "id", "field store")
        if store_id in seen_ids:
            _fail(f"duplicate field store id {store_id!r}")
        seen_ids.append(store_id)
        validate_field_store(store, manifest, player_sides)


def field_store_use(
    store: Mapping[str, Any],
    item_id: str,
    player_side: str,
    manifest: Mapping[str, Any],
) -> Dict[str, Any]:
    """Resolve using a field-store item; slower than personal kit, side-validated."""
    store_doc = _require_mapping(store, "field store")
    manifest_doc = _require_mapping(manifest, "era kit manifest")
    items_map = _require_mapping(manifest_doc.get("items"), "era kit manifest items")
    item = items_map.get(item_id)
    if not isinstance(item, Mapping):
        return {"ok": False, "reason": "unknown_item", "item_id": item_id}
    manifest_sides = manifest_doc.get("sides", [])
    if not isinstance(manifest_sides, (list, tuple)) or player_side not in manifest_sides:
        return {"ok": False, "reason": "unknown_side", "item_id": item_id}
    item_sides = item.get("sides", [])
    if not isinstance(item_sides, (list, tuple)) or player_side not in item_sides:
        return {"ok": False, "reason": "wrong_side", "item_id": item_id}
    entry_match: Optional[Mapping[str, Any]] = None
    for raw_entry in _require_list(store_doc.get("items"), "field store items"):
        entry = _require_mapping(raw_entry, "field store item")
        if entry.get("item_id") == item_id:
            entry_match = entry
            break
    if entry_match is None:
        return {"ok": False, "reason": "not_in_store", "item_id": item_id}
    task_id = entry_match.get("task_id", "")
    return {
        "ok": True,
        "reason": "",
        "item_id": item_id,
        "label": str(item.get("label", "")),
        "use_seconds": float(entry_match.get("use_seconds", 0.0)),
        "uses": int(entry_match.get("uses", 1)),
        "task_id": str(task_id) if task_id else "",
        "source": "field_store",
        "capabilities": dict(item.get("capabilities", {})),
    }
