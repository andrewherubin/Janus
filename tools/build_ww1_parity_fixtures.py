"""Build or check shared Python/GDScript WW1 parity fixtures."""

from __future__ import annotations

import argparse
import copy
import json
import math
import sys
from pathlib import Path
from typing import Any, Callable, Dict, List, Mapping, Tuple

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "game" / "src"
if str(SRC) not in sys.path:
    sys.path.insert(0, str(SRC))

from core import ww1_actions as actions  # noqa: E402
from core import ww1_ballistics as ballistics_rules  # noqa: E402
from core import ww1_movement as movement  # noqa: E402
from core import ww1_sector as sector_rules  # noqa: E402
from core.ww1_sector import (  # noqa: E402
    BarrageHold,
    BarrageSpec,
    DeterministicRng,
    SectorState,
)

PARITY_DIR = ROOT / "game" / "tests" / "parity"
ACTIONS_PATH = PARITY_DIR / "ww1_actions_cases.json"
MOVEMENT_PATH = PARITY_DIR / "ww1_movement_cases.json"
SECTOR_PATH = PARITY_DIR / "ww1_sector_cases.json"
BALLISTICS_PATH = PARITY_DIR / "ww1_ballistics_cases.json"
SECTOR_DATA_PATH = ROOT / "game" / "data" / "eras" / "ww1" / "sector_ancre_juniper.json"
MISSIONS_DATA_PATH = ROOT / "game" / "data" / "eras" / "ww1" / "missions_ww1.json"

ROSTER = (
    "smle_no1_mk3",
    "gewehr_98",
    "webley_mk6",
    "luger_p08",
    "lewis_gun",
    "mg08_15",
    "mills_no5",
    "stielhandgranate_m1917",
    "pattern_1907_bayonet",
    "trench_club",
)
BRITISH = "british_commonwealth"
GERMAN = "german_empire"
ASSAULT = "ww1_over_the_top"
DEFENSE = "ww1_stand_to"
MASK64 = (1 << 64) - 1


def _round(value: float) -> float:
    rounded = round(float(value), 6)
    return 0.0 if rounded == 0.0 else rounded


def round_deep(value: Any) -> Any:
    if isinstance(value, bool) or value is None or isinstance(value, str):
        return value
    if isinstance(value, int):
        return value
    if isinstance(value, float):
        return _round(value)
    if isinstance(value, Mapping):
        return {str(key): round_deep(item) for key, item in value.items()}
    if isinstance(value, (list, tuple)):
        return [round_deep(item) for item in value]
    raise TypeError(f"unsupported fixture value: {type(value)!r}")


def _load_json(path: Path) -> Dict[str, Any]:
    return json.loads(path.read_text(encoding="utf-8"))


def _sector_data() -> Dict[str, Any]:
    return _load_json(SECTOR_DATA_PATH)


def _mission_data(mission_id: str) -> Dict[str, Any]:
    doc = _load_json(MISSIONS_DATA_PATH)
    return copy.deepcopy(doc["missions"][mission_id])


def _action_event_dict(event: actions.EmittedEvent) -> Dict[str, Any]:
    return {"time": event.time, "name": event.name, "action": event.action}


def _action_result_dict(result: actions.ActionResult) -> Dict[str, Any]:
    return {
        "ok": result.ok,
        "reason": result.reason,
        "started": result.started,
        "cancelled": result.cancelled,
        "ready_in": result.ready_in,
        "ammo_in_mag": result.ammo_in_mag,
        "events": [_action_event_dict(item) for item in result.events],
    }


def _action_query(state: actions.WeaponActionState) -> Dict[str, Any]:
    return {
        "time": state.time,
        "aiming": state.aiming,
        "crouched": state.crouched,
        "sprinting": state.sprinting,
        "ammo_in_mag": state.ammo_in_mag,
        "reserve_ammo": state.reserve_ammo,
        "fire_cooldown": state.fire_cooldown,
        "grenades_detonated": state.grenades_detonated,
        "active_kind": state.active_kind,
        "fuse_active": state.fuse_active,
        "is_busy": state.is_busy(),
        "fire_block_reason": state.fire_block_reason(),
        "can_fire": state.can_fire(),
        "sprint_block_reason": state.sprint_block_reason(),
        "can_sprint": state.can_sprint(),
        "aim_block_reason": state.aim_block_reason(),
        "can_aim": state.can_aim(),
        "reload_block_reason": state.reload_block_reason(),
        "can_reload": state.can_reload(),
        "melee_block_reason": state.melee_block_reason(),
        "can_melee": state.can_melee(),
        "grenade_block_reason": state.grenade_block_reason(),
        "can_throw_grenade": state.can_throw_grenade(),
    }


def _build_action_state(case: Mapping[str, Any]) -> actions.WeaponActionState:
    kwargs: Dict[str, Any] = {}
    if case.get("ammo_in_mag") is not None:
        kwargs["ammo_in_mag"] = int(case["ammo_in_mag"])
    if case.get("reserve_ammo") is not None:
        kwargs["reserve_ammo"] = int(case["reserve_ammo"])
    if bool(case.get("crouched", False)):
        kwargs["crouched"] = True
    return actions.WeaponActionState.for_weapon(str(case["weapon_id"]), **kwargs)


def replay_actions_case(case: Mapping[str, Any]) -> List[Dict[str, Any]]:
    state = _build_action_state(case)
    trace: List[Dict[str, Any]] = []
    for op in case["ops"]:
        name = str(op["op"])
        result: Any
        if name == "request_ads":
            result = _action_result_dict(state.request_ads(bool(op["enabled"])))
        elif name == "request_sprint":
            result = _action_result_dict(state.request_sprint(bool(op["enabled"])))
        elif name == "request_fire":
            result = _action_result_dict(state.request_fire())
        elif name == "request_reload":
            result = _action_result_dict(state.request_reload(bool(op.get("force", False))))
        elif name == "request_melee":
            result = _action_result_dict(state.request_melee())
        elif name == "request_grenade":
            result = _action_result_dict(state.request_grenade())
        elif name == "step":
            result = [_action_event_dict(item) for item in state.step(float(op["dt"]))]
        elif name == "query":
            result = _action_query(state)
        elif name == "set_crouched":
            state.crouched = bool(op["value"])
            result = state.crouched
        elif name == "snapshot_round_trip":
            before = state.snapshot()
            raw = json.loads(json.dumps(before))
            restored = actions.WeaponActionState.from_snapshot(raw)
            state = restored
            result = {"before": before, "after": restored.snapshot()}
        else:
            raise ValueError(f"unknown action op: {name}")
        trace.append({"op": name, "result": result})
    return round_deep(trace)


def _action_profile_case(
    weapon_id: str,
    overrides: Mapping[str, Any] | None = None,
    reload_kind: str | None = None,
) -> Dict[str, Any]:
    profile = actions.actions_for(weapon_id, overrides=overrides, reload_kind=reload_kind)
    specs = {key: spec.to_dict() for key, spec in profile.action_specs().items()}
    case: Dict[str, Any] = {
        "weapon_id": weapon_id,
        "overrides": dict(overrides or {}),
        "reload_kind": reload_kind or "",
        "expected_profile": round_deep(profile.to_dict()),
        "expected_specs": round_deep(specs),
    }
    return case


def _action_error_cases() -> List[Dict[str, Any]]:
    cases = [
        {
            "kind": "actions_for_unknown",
            "args": {"weapon_id": "missing_weapon"},
            "call": lambda a: actions.actions_for(a["weapon_id"]),
        },
        {
            "kind": "build_reload_unknown",
            "args": {"reload_kind": "bogus", "duration": 2.0},
            "call": lambda a: actions.build_reload(a["reload_kind"], a["duration"]),
        },
        {
            "kind": "build_ads_raise_range",
            "args": {"duration": 0.1},
            "call": lambda a: actions.build_ads_raise(a["duration"]),
        },
        {
            "kind": "profile_override_range",
            "args": {"weapon_id": "smle_no1_mk3", "overrides": {"ads_raise": 0.1}},
            "call": lambda a: actions.actions_for(a["weapon_id"], overrides=a["overrides"]),
        },
        {
            "kind": "build_bolt_cycle_range",
            "args": {"duration": 0.5},
            "call": lambda a: actions.build_bolt_cycle(a["duration"]),
        },
        {
            "kind": "build_sprint_enter_range",
            "args": {"duration": 0.5},
            "call": lambda a: actions.build_sprint_enter(a["duration"]),
        },
        {
            "kind": "build_melee_unknown",
            "args": {"melee_kind": "kick", "duration": 0.5},
            "call": lambda a: actions.build_melee(a["melee_kind"], a["duration"]),
        },
        {
            "kind": "snapshot_bad_schema",
            "args": {"snapshot": {"schema": "bad"}},
            "call": lambda a: actions.WeaponActionState.from_snapshot(a["snapshot"]),
        },
    ]
    out = []
    for item in cases:
        try:
            item["call"](item["args"])
        except ValueError as exc:
            out.append({
                "kind": item["kind"],
                "args": item["args"],
                "expected_error": str(exc),
            })
            continue
        raise AssertionError(f"expected error case {item['kind']} to raise")
    return out


def _scenario(
    name: str, weapon_id: str, ops: List[Dict[str, Any]], **setup: Any
) -> Dict[str, Any]:
    case: Dict[str, Any] = {
        "name": name,
        "weapon_id": weapon_id,
        "ammo_in_mag": setup.get("ammo_in_mag"),
        "reserve_ammo": setup.get("reserve_ammo"),
        "crouched": bool(setup.get("crouched", False)),
        "ops": ops,
    }
    case["expected_trace"] = replay_actions_case(case)
    return case


def build_actions_fixture() -> Dict[str, Any]:
    profile_cases = [_action_profile_case(weapon_id) for weapon_id in ROSTER]
    profile_cases.append(
        _action_profile_case(
            "smle_no1_mk3",
            overrides={"ads_raise": 0.38, "sprint_enter": 0.21},
            reload_kind="detachable_mag",
        )
    )
    profile_cases.append(
        _action_profile_case(
            "webley_mk6",
            overrides={"throw_duration": None, "fuse_seconds": None},
        )
    )

    smle_ops: List[Dict[str, Any]] = [
        {"op": "query"},
        {"op": "request_ads", "enabled": True},
        {"op": "query"},
        {"op": "step", "dt": 0.10},
        {"op": "request_fire"},
        {"op": "query"},
        {"op": "step", "dt": 0.10},
        {"op": "request_ads", "enabled": False},
        {"op": "request_ads", "enabled": True},
        {"op": "query"},
        {"op": "step", "dt": 0.62},
        {"op": "query"},
        {"op": "request_fire"},
        {"op": "step", "dt": 0.20},
        {"op": "request_grenade"},
        {"op": "query"},
        {"op": "step", "dt": 0.55},
        {"op": "query"},
        {"op": "step", "dt": 0.30},
        {"op": "query"},
        {"op": "request_grenade"},
        {"op": "step", "dt": 3.0},
        {"op": "query"},
        {"op": "step", "dt": 1.1},
        {"op": "query"},
        {"op": "request_reload"},
        {"op": "query"},
        {"op": "step", "dt": 0.5},
        {"op": "request_sprint", "enabled": True},
        {"op": "query"},
        {"op": "step", "dt": 0.18},
        {"op": "query"},
        {"op": "request_fire"},
        {"op": "query"},
        {"op": "step", "dt": 0.20},
        {"op": "request_fire"},
        {"op": "step", "dt": 0.20},
        {"op": "query"},
        {"op": "request_sprint", "enabled": False},
        {"op": "request_reload"},
        {"op": "step", "dt": 2.6},
        {"op": "query"},
        {"op": "request_reload"},
        {"op": "step", "dt": 0.5},
        {"op": "request_fire"},
        {"op": "query"},
        {"op": "step", "dt": 0.80},
        {"op": "query"},
        {"op": "request_fire"},
        {"op": "query"},
        {"op": "request_fire"},
        {"op": "query"},
        {"op": "step", "dt": 0.1},
        {"op": "request_ads", "enabled": True},
        {"op": "request_sprint", "enabled": True},
        {"op": "query"},
        {"op": "step", "dt": 0.18},
        {"op": "query"},
        {"op": "request_sprint", "enabled": False},
        {"op": "query"},
        {"op": "step", "dt": 0.36},
        {"op": "query"},
        {"op": "request_melee"},
        {"op": "query"},
        {"op": "step", "dt": 0.78},
        {"op": "query"},
        {"op": "request_grenade"},
        {"op": "step", "dt": 0.80},
        {"op": "query"},
        {"op": "step", "dt": 4.0},
        {"op": "query"},
        {"op": "snapshot_round_trip"},
        {"op": "query"},
    ]
    empty_ops: List[Dict[str, Any]] = [
        {"op": "query"},
        {"op": "request_fire"},
        {"op": "query"},
        {"op": "request_fire"},
        {"op": "step", "dt": 0.1},
        {"op": "query"},
        {"op": "step", "dt": 0.8},
        {"op": "query"},
        {"op": "request_fire"},
        {"op": "request_reload"},
        {"op": "query"},
        {"op": "step", "dt": 0.3},
        {"op": "request_melee"},
        {"op": "query"},
        {"op": "step", "dt": 0.78},
        {"op": "query"},
        {"op": "request_ads", "enabled": True},
        {"op": "step", "dt": 0.05},
        {"op": "request_melee"},
        {"op": "query"},
        {"op": "step", "dt": 0.78},
        {"op": "query"},
        {"op": "request_reload"},
        {"op": "step", "dt": 2.55},
        {"op": "query"},
        {"op": "request_reload"},
        {"op": "snapshot_round_trip"},
    ]
    g98_ops: List[Dict[str, Any]] = [
        {"op": "query"},
        {"op": "request_sprint", "enabled": True},
        {"op": "query"},
        {"op": "request_fire"},
        {"op": "query"},
        {"op": "step", "dt": 0.20},
        {"op": "request_sprint", "enabled": False},
        {"op": "step", "dt": 0.20},
        {"op": "query"},
        {"op": "request_fire"},
        {"op": "step", "dt": 0.20},
        {"op": "request_ads", "enabled": True},
        {"op": "query"},
        {"op": "step", "dt": 0.64},
        {"op": "request_ads", "enabled": True},
        {"op": "query"},
        {"op": "step", "dt": 0.20},
        {"op": "request_ads", "enabled": False},
        {"op": "query"},
        {"op": "step", "dt": 0.10},
        {"op": "request_fire"},
        {"op": "query"},
        {"op": "step", "dt": 0.84},
        {"op": "query"},
        {"op": "request_melee"},
        {"op": "step", "dt": 0.82},
        {"op": "snapshot_round_trip"},
        {"op": "query"},
    ]
    crouch_ops: List[Dict[str, Any]] = [
        {"op": "query"},
        {"op": "request_sprint", "enabled": True},
        {"op": "query"},
        {"op": "request_fire"},
        {"op": "step", "dt": 0.72},
        {"op": "query"},
        {"op": "request_reload"},
        {"op": "step", "dt": 2.60},
        {"op": "query"},
        {"op": "request_reload"},
        {"op": "request_reload", "force": True},
        {"op": "step", "dt": 2.60},
        {"op": "query"},
        {"op": "set_crouched", "value": False},
        {"op": "request_sprint", "enabled": True},
        {"op": "query"},
        {"op": "snapshot_round_trip"},
    ]
    pistol_ops: List[Dict[str, Any]] = [
        {"op": "query"},
        {"op": "request_fire"},
        {"op": "query"},
        {"op": "request_fire"},
        {"op": "step", "dt": 0.19},
        {"op": "request_fire"},
        {"op": "step", "dt": 0.19},
        {"op": "request_fire"},
        {"op": "query"},
        {"op": "step", "dt": 0.38},
        {"op": "query"},
        {"op": "request_reload"},
        {"op": "step", "dt": 1.6},
        {"op": "query"},
        {"op": "snapshot_round_trip"},
    ]
    lmg_ops: List[Dict[str, Any]] = [
        {"op": "query"},
        {"op": "request_fire"},
        {"op": "request_fire"},
        {"op": "step", "dt": 0.05},
        {"op": "request_fire"},
        {"op": "step", "dt": 0.06},
        {"op": "request_fire"},
        {"op": "query"},
        {"op": "request_reload"},
        {"op": "step", "dt": 2.2},
        {"op": "query"},
        {"op": "step", "dt": 2.2},
        {"op": "query"},
        {"op": "snapshot_round_trip"},
    ]
    grenade_ops: List[Dict[str, Any]] = [
        {"op": "query"},
        {"op": "request_fire"},
        {"op": "request_sprint", "enabled": True},
        {"op": "query"},
        {"op": "step", "dt": 0.18},
        {"op": "request_grenade"},
        {"op": "query"},
        {"op": "step", "dt": 0.75},
        {"op": "query"},
        {"op": "request_grenade"},
        {"op": "step", "dt": 3.0},
        {"op": "query"},
        {"op": "step", "dt": 1.0},
        {"op": "query"},
        {"op": "snapshot_round_trip"},
    ]
    bayonet_ops: List[Dict[str, Any]] = [
        {"op": "query"},
        {"op": "request_fire"},
        {"op": "request_ads", "enabled": True},
        {"op": "step", "dt": 0.14},
        {"op": "request_melee"},
        {"op": "query"},
        {"op": "request_sprint", "enabled": True},
        {"op": "step", "dt": 0.36},
        {"op": "query"},
        {"op": "request_grenade"},
        {"op": "query"},
        {"op": "snapshot_round_trip"},
    ]

    scenarios = [
        _scenario("smle_full_handling_sequence", "smle_no1_mk3", smle_ops),
        _scenario(
            "smle_empty_mag_interrupt_and_refill",
            "smle_no1_mk3",
            empty_ops,
            ammo_in_mag=1,
            reserve_ammo=30,
        ),
        _scenario("g98_sprint_out_fire_and_ads", "gewehr_98", g98_ops),
        _scenario(
            "smle_crouched_full_mag_force_reload",
            "smle_no1_mk3",
            crouch_ops,
            crouched=True,
        ),
        _scenario("webley_pistol_cooldown_reload", "webley_mk6", pistol_ops),
        _scenario(
            "lewis_lmg_auto_fire_feed_reload",
            "lewis_gun",
            lmg_ops,
            ammo_in_mag=3,
            reserve_ammo=20,
        ),
        _scenario(
            "mills_grenade_throw_fuse",
            "mills_no5",
            grenade_ops,
        ),
        _scenario(
            "pattern_1907_bayonet_melee_edges",
            "pattern_1907_bayonet",
            bayonet_ops,
        ),
    ]
    return {
        "schema": "janus-ww1-actions-parity-v1",
        "profile_cases": profile_cases,
        "scenarios": scenarios,
        "error_cases": _action_error_cases(),
    }


def _movement_result(result: movement.MovementActionResult) -> Dict[str, Any]:
    return {
        "ok": result.ok,
        "reason": result.reason,
        "action": result.action,
        "cancelled": result.cancelled,
        "duration": result.duration,
        "stamina_cost": result.stamina_cost,
    }


def _movement_step(result: movement.MovementStepResult) -> Dict[str, Any]:
    return {
        "time": result.time,
        "dx": result.dx,
        "dz": result.dz,
        "distance": result.distance,
        "speed": result.speed,
        "stamina": result.stamina,
        "stance": result.stance,
        "aiming": result.aiming,
        "sprinting": result.sprinting,
        "traversal_active": result.traversal_active,
        "traversal_completed": result.traversal_completed,
        "sprint_exhausted": result.sprint_exhausted,
    }


def _movement_summary(state: movement.MovementState) -> Dict[str, Any]:
    snapshot = state.snapshot()
    return {
        "time": state.time,
        "x": state.x,
        "z": state.z,
        "stance": state.stance,
        "aiming": state.aiming,
        "sprinting": state.sprinting,
        "stamina": state.stamina,
        "sprint_cooldown": state.sprint_cooldown,
        "traversal": snapshot["traversal"],
        "traversal_active": state.traversal_active,
        "current_speed": state.current_speed(),
        "sprint_block_reason": state.sprint_block_reason(),
        "can_sprint": state.can_sprint(),
    }


def replay_movement_case(case: Mapping[str, Any]) -> List[Dict[str, Any]]:
    state = movement.MovementState(**dict(case.get("initial", {})))
    trace: List[Dict[str, Any]] = []
    for op in case["ops"]:
        name = str(op["op"])
        result: Any
        if name == "request_crouch":
            result = _movement_result(state.request_crouch(bool(op["enabled"])))
        elif name == "request_aim":
            result = _movement_result(state.request_aim(bool(op["enabled"])))
        elif name == "request_sprint":
            result = _movement_result(state.request_sprint(bool(op["enabled"])))
        elif name == "request_traversal":
            params = dict(op.get("params", {}))
            result = _movement_result(state.request_traversal(str(op["kind"]), **params))
        elif name == "request_jump":
            result = _movement_result(state.request_jump())
        elif name == "step":
            result = _movement_step(
                state.step(
                    float(op["dt"]),
                    float(op.get("move_x", 0.0)),
                    float(op.get("move_z", 0.0)),
                )
            )
        elif name == "query":
            result = _movement_summary(state)
        elif name == "snapshot_round_trip":
            before = state.snapshot()
            raw = json.loads(json.dumps(before))
            restored = movement.MovementState.from_snapshot(raw)
            state = restored
            result = {"before": before, "after": restored.snapshot()}
        else:
            raise ValueError(f"unknown movement op: {name}")
        trace.append({"op": name, "result": result})
    return round_deep(trace)


def _movement_error_cases() -> List[Dict[str, Any]]:
    cases = [
        {
            "kind": "plan_traversal",
            "args": {"kind": "ladder", "height_m": 2.0, "has_ladder": False},
            "call": lambda a: movement.plan_traversal(a["kind"], **a),
        },
        {
            "kind": "plan_traversal_unknown_kind",
            "args": {"kind": "slide", "height_m": 0.5},
            "call": lambda a: movement.plan_traversal(a["kind"], **a),
        },
        {
            "kind": "plan_traversal_height",
            "args": {"kind": "vault", "height_m": 0.2},
            "call": lambda a: movement.plan_traversal(a["kind"], **a),
        },
        {
            "kind": "movement_speed_bad_stance",
            "args": {"stance": "prone"},
            "call": lambda a: movement.movement_speed(a["stance"]),
        },
        {
            "kind": "effective_handling_time_zero",
            "args": {"base_seconds": 0.0},
            "call": lambda a: movement.effective_handling_time(a["base_seconds"]),
        },
        {
            "kind": "effective_handling_time_type",
            "args": {"base_seconds": "0.4"},
            "call": lambda a: movement.effective_handling_time(a["base_seconds"]),
        },
        {
            "kind": "classify_negative",
            "args": {"height_m": -0.1},
            "call": lambda a: movement.classify_traversal(a["height_m"]),
        },
        {
            "kind": "state_invalid_stance",
            "args": {"options": {"stance": "prone"}},
            "call": lambda a: movement.MovementState(**a["options"]),
        },
        {
            "kind": "snapshot_bad_schema",
            "args": {"snapshot": {"schema": "bad"}},
            "call": lambda a: movement.MovementState.from_snapshot(a["snapshot"]),
        },
    ]
    out = []
    for item in cases:
        args = item["args"]
        try:
            if item["kind"] == "plan_traversal" or item["kind"] == "plan_traversal_unknown_kind" or item["kind"] == "plan_traversal_height":
                movement.plan_traversal(
                    args["kind"],
                    **{key: value for key, value in args.items() if key != "kind"},
                )
            else:
                item["call"](args)
        except ValueError as exc:
            out.append({
                "kind": item["kind"],
                "args": args,
                "expected_error": str(exc),
            })
            continue
        raise AssertionError(f"expected error case {item['kind']} to raise")
    return out


def _move_case(name: str, ops: List[Dict[str, Any]], initial: Dict[str, Any] | None = None) -> Dict[str, Any]:
    case: Dict[str, Any] = {
        "name": name,
        "initial": dict(initial or {}),
        "ops": ops,
    }
    case["expected_trace"] = replay_movement_case(case)
    return case


def build_movement_fixture() -> Dict[str, Any]:
    classify_cases = []
    for args in [
        {"height_m": 0.2},
        {"height_m": 0.35},
        {"height_m": 0.5},
        {"height_m": 0.5, "gap_m": 1.6},
        {"height_m": 0.5, "gap_m": 1.7},
        {"height_m": 1.3, "gap_m": 0.5},
        {"height_m": 1.3, "gap_m": 0.7},
        {"height_m": 2.0, "gap_m": 0.7},
        {"height_m": 2.0, "gap_m": 0.9},
        {"height_m": 2.0, "has_ladder": True},
        {"height_m": 7.0, "has_ladder": True},
        {"height_m": 0.5, "clearance_m": 0.5},
        {"height_m": 0.5, "floor_angle_deg": 47.0},
        {"height_m": 0.5, "floor_angle_deg": 46.0},
    ]:
        expected = movement.classify_traversal(args["height_m"], **{k: v for k, v in args.items() if k != "height_m"})
        classify_cases.append({**args, "expected": expected})

    plan_cases = []
    for kind, params in [
        ("vault", {"height_m": 0.8, "clearance_m": 1.0, "gap_m": 1.0, "floor_angle_deg": 10.0, "has_ladder": True}),
        ("mantle", {"height_m": 1.2}),
        ("climb", {"height_m": 2.0}),
        ("ladder", {"height_m": 2.2, "has_ladder": True}),
    ]:
        plan = movement.plan_traversal(kind, **params)
        plan_cases.append({
            "kind": kind,
            "params": params,
            "expected": round_deep(plan.to_dict()),
        })

    speed_cases = []
    for stance, aiming, sprinting, traversing in [
        ("stand", False, False, False),
        ("crouch", False, False, False),
        ("stand", True, False, False),
        ("crouch", True, False, False),
        ("stand", False, True, False),
        ("stand", True, True, False),
        ("crouch", False, True, False),
        ("stand", False, True, True),
        ("stand", False, False, True),
    ]:
        expected = movement.movement_speed(
            stance, aiming=aiming, sprinting=sprinting, traversing=traversing
        )
        speed_cases.append({
            "stance": stance,
            "aiming": aiming,
            "sprinting": sprinting,
            "traversing": traversing,
            "expected": expected,
        })

    rule_cases = []
    for kind in ("vault", "mantle", "climb", "ladder"):
        rule = movement.traversal_rule(kind)
        rule_cases.append({
            "kind": kind,
            "expected": round_deep({
                "kind": rule.kind,
                "min_height_m": rule.min_height_m,
                "max_height_m": rule.max_height_m,
                "max_gap_m": rule.max_gap_m,
                "min_clearance_m": rule.min_clearance_m,
                "max_floor_angle_deg": rule.max_floor_angle_deg,
                "base_duration_s": rule.base_duration_s,
                "seconds_per_m": rule.seconds_per_m,
                "base_stamina": rule.base_stamina,
                "stamina_per_m": rule.stamina_per_m,
                "mount_s": rule.mount_s,
                "dismount_s": rule.dismount_s,
                "requires_ladder": rule.requires_ladder,
            }),
        })

    walk_ops = [
        {"op": "query"},
        {"op": "request_aim", "enabled": True},
        {"op": "request_sprint", "enabled": True},
        {"op": "query"},
        {"op": "step", "dt": 1.0, "move_x": 1.0, "move_z": 0.0},
        {"op": "request_aim", "enabled": False},
        {"op": "request_crouch", "enabled": True},
        {"op": "query"},
        {"op": "step", "dt": 0.5, "move_x": 1.0, "move_z": 1.0},
        {"op": "request_crouch", "enabled": True},
        {"op": "request_crouch", "enabled": False},
        {"op": "step", "dt": 0.5, "move_x": 0.5, "move_z": 0.0},
        {"op": "query"},
        {"op": "step", "dt": 0.25, "move_x": 0.0, "move_z": 0.0},
        {"op": "snapshot_round_trip"},
        {"op": "query"},
    ]
    sprint_ops = [
        {"op": "query"},
        {"op": "request_sprint", "enabled": True},
        {"op": "step", "dt": 3.0, "move_x": 1.0, "move_z": 0.0},
        {"op": "query"},
        {"op": "step", "dt": 15.0, "move_x": 1.0, "move_z": 0.0},
        {"op": "query"},
        {"op": "step", "dt": 0.25, "move_x": 1.0, "move_z": 0.0},
        {"op": "query"},
        {"op": "step", "dt": 0.5, "move_x": 1.0, "move_z": 0.0},
        {"op": "request_sprint", "enabled": True},
        {"op": "query"},
        {"op": "step", "dt": 0.6},
        {"op": "request_sprint", "enabled": True},
        {"op": "step", "dt": 0.5},
        {"op": "request_sprint", "enabled": True},
        {"op": "query"},
        {"op": "step", "dt": 0.18},
        {"op": "request_sprint", "enabled": True},
        {"op": "snapshot_round_trip"},
        {"op": "query"},
    ]
    recovery_ops = [
        {"op": "query"},
        {"op": "request_aim", "enabled": True},
        {"op": "step", "dt": 1.0},
        {"op": "query"},
        {"op": "request_aim", "enabled": False},
        {"op": "request_crouch", "enabled": True},
        {"op": "step", "dt": 1.0},
        {"op": "query"},
        {"op": "snapshot_round_trip"},
        {"op": "request_crouch", "enabled": False},
        {"op": "step", "dt": 1.0},
        {"op": "query"},
    ]
    traversal_ops = [
        {"op": "query"},
        {
            "op": "request_traversal",
            "kind": "vault",
            "params": {"height_m": 0.8, "clearance_m": 1.0, "gap_m": 1.0, "floor_angle_deg": 10.0},
        },
        {"op": "query"},
        {"op": "step", "dt": 0.5, "move_x": 1.0, "move_z": 0.0},
        {"op": "request_crouch", "enabled": True},
        {"op": "request_jump"},
        {"op": "query"},
        {"op": "step", "dt": 0.4, "move_x": 1.0, "move_z": 0.0},
        {"op": "query"},
        {"op": "request_aim", "enabled": True},
        {
            "op": "request_traversal",
            "kind": "ladder",
            "params": {"height_m": 2.2, "has_ladder": True},
        },
        {"op": "query"},
        {"op": "step", "dt": 1.0, "move_x": 0.0, "move_z": 1.0},
        {"op": "snapshot_round_trip"},
        {"op": "step", "dt": 2.0, "move_x": 0.0, "move_z": 1.0},
        {"op": "query"},
        {"op": "request_sprint", "enabled": True},
        {"op": "request_aim", "enabled": True},
        {
            "op": "request_traversal",
            "kind": "climb",
            "params": {"height_m": 2.0, "gap_m": 0.5},
        },
        {"op": "query"},
        {"op": "step", "dt": 2.0, "move_x": 1.0, "move_z": 0.0},
        {"op": "request_aim", "enabled": True},
        {
            "op": "request_traversal",
            "kind": "mantle",
            "params": {"height_m": 1.2, "gap_m": 0.4},
        },
        {"op": "step", "dt": 5.0, "move_x": 1.0, "move_z": 0.0},
        {"op": "snapshot_round_trip"},
        {"op": "query"},
    ]
    zero_ops = [
        {"op": "query"},
        {"op": "request_traversal", "kind": "vault", "params": {"height_m": 0.8}},
        {"op": "request_sprint", "enabled": True},
        {"op": "query"},
        {"op": "step", "dt": 1.0, "move_x": 0.0, "move_z": 1.0},
        {"op": "query"},
        {"op": "request_sprint", "enabled": True},
        {"op": "step", "dt": 0.05},
        {"op": "request_sprint", "enabled": True},
        {"op": "snapshot_round_trip"},
    ]
    jump_ops = [
        {"op": "query"},
        {"op": "request_jump"},
        {"op": "query"},
        {"op": "request_aim", "enabled": True},
        {"op": "request_jump"},
        {"op": "request_aim", "enabled": False},
        {"op": "request_crouch", "enabled": True},
        {"op": "request_jump"},
        {"op": "request_crouch", "enabled": False},
        {
            "op": "request_traversal",
            "kind": "vault",
            "params": {"height_m": 0.6, "gap_m": 0.5},
        },
        {"op": "request_jump"},
        {"op": "step", "dt": 0.2, "move_x": 1.0},
        {"op": "query"},
        {"op": "snapshot_round_trip"},
    ]

    scenarios = [
        _move_case("walk_aim_crouch_recovery", walk_ops),
        _move_case("sprint_drain_exhaustion_cooldown_recovery", sprint_ops),
        _move_case("aim_and_crouch_recovery_multipliers", recovery_ops, {"stamina": 50.0}),
        _move_case("traversal_vault_ladder_climb_mantle", traversal_ops),
        _move_case("zero_stamina_blocks_sprint_and_traversal", zero_ops, {"stamina": 0.0}),
        _move_case("jump_request_gating", jump_ops),
    ]
    return {
        "schema": "janus-ww1-movement-parity-v1",
        "movement_constants": round_deep(movement.movement_constants()),
        "capsule_profile": round_deep(movement.capsule_profile()),
        "weapon_handling_multiplier": movement.weapon_handling_multiplier(),
        "effective_handling_time_cases": [
            {"base_seconds": 0.4, "expected": round_deep(movement.effective_handling_time(0.4))},
            {"base_seconds": 2.55, "expected": round_deep(movement.effective_handling_time(2.55))},
        ],
        "rule_cases": rule_cases,
        "classification_cases": classify_cases,
        "plan_cases": plan_cases,
        "speed_cases": speed_cases,
        "fall_damage_cases": [
            {"fall_height_m": h, "expected": round_deep(movement.fall_damage(h))}
            for h in (0.0, 0.9, 1.8, 1.8001, 2.4, 2.9, 4.0, 8.0)
        ],
        "scenarios": scenarios,
        "error_cases": _movement_error_cases(),
    }


def _sector_result(result: sector_rules.SectorActionResult) -> Dict[str, Any]:
    return {
        "ok": result.ok,
        "reason": result.reason,
        "action": result.action,
        "target": result.target,
        "duration": result.duration,
    }


def _sector_event(event: sector_rules.SectorEvent) -> Dict[str, Any]:
    return {"time": event.time, "name": event.name, "data": dict(event.data)}


def _canonical_sector_snapshot(snapshot: Mapping[str, Any]) -> Dict[str, Any]:
    data = copy.deepcopy(dict(snapshot))
    data["rng_state"] = f"{int(data['rng_state']) & MASK64:016x}"
    return data


def _sector_query(state: SectorState) -> Dict[str, Any]:
    snapshot = state.snapshot()
    wire_states = {}
    for wire_id in state.active_wire_ids():
        wire_states[wire_id] = state.wire_status(wire_id)
    return {
        "time": state.time,
        "phase": state.phase,
        "phase_index": state.phase_index,
        "phase_started_at": state.phase_started_at,
        "phase_elapsed": state.phase_elapsed,
        "outcome": state.outcome,
        "outcome_reason": state.outcome_reason,
        "is_finished": state.is_finished(),
        "is_victory": state.is_victory(),
        "is_loss": state.is_loss(),
        "barrage_active": state.barrage_active,
        "barrage_line_m": state.barrage_line_m,
        "barrage_lift_time_seconds": state.barrage_lift_time_seconds,
        "active_action_kind": state.active_action_kind,
        "waves_spawned": state.waves_spawned,
        "waves_repelled": state.waves_repelled,
        "wave_picks": [list(picks) for picks in state.wave_picks],
        "relief_remaining": state.relief_remaining(),
        "time_limit_remaining": state.time_limit_remaining(),
        "spawn_anchor": state.spawn_anchor(),
        "relief_anchor": state.relief_anchor(),
        "extraction_anchor": state.extraction_anchor(),
        "extraction_ready": state.extraction_ready(),
        "active_wire_ids": list(state.active_wire_ids()),
        "wire_states": wire_states,
        "node_states": dict(state.node_states),
        "dugout_states": dict(state.dugout_states),
        "dugout_fuses": {
            key: value for key, value in sorted(state.dugout_fuses.items())
        },
        "objectives": [
            {
                "kind": objective.kind,
                "role": objective.role,
                "side_selector": objective.side_selector,
                "side": objective.side,
                "target_id": objective.target_id,
                "done": state.objective_done(objective),
            }
            for objective in state.objectives
        ],
        "objectives_complete": state.objectives_complete(),
        "snapshot_schema": snapshot["schema"],
    }


def _load_scenario_state(case: Mapping[str, Any]) -> SectorState:
    sector_data = _load_json(ROOT / str(case["sector_path"]))
    mission_data = (
        copy.deepcopy(case["mission_data"])
        if "mission_data" in case
        else _mission_data(str(case["mission_id"]))
    )
    return SectorState.from_data(
        sector_data,
        mission_data,
        player_side=str(case["player_side"]),
        seed=int(case.get("seed", 0)),
    )


def replay_sector_case(case: Mapping[str, Any]) -> List[Dict[str, Any]]:
    state = _load_scenario_state(case)
    trace: List[Dict[str, Any]] = []
    for op in case["ops"]:
        name = str(op["op"])
        result: Any
        if name == "step":
            result = [_sector_event(event) for event in state.step(float(op["dt"]))]
        elif name == "begin_node_action":
            result = _sector_result(state.begin_node_action(str(op["node_id"])))
        elif name == "begin_wire_cut":
            cut = op.get("cut_seconds")
            result = _sector_result(
                state.begin_wire_cut(
                    str(op["wire_id"]), cut_seconds=None if cut is None else float(cut)
                )
            )
        elif name == "begin_dugout_charge":
            result = _sector_result(state.begin_dugout_charge(str(op["dugout_id"])))
        elif name == "cancel_action":
            result = _sector_result(state.cancel_action())
        elif name == "breach_node":
            result = _sector_result(state.breach_node(str(op["node_id"])))
        elif name == "fail_mission":
            result = _sector_result(state.fail_mission(str(op["reason"])))
        elif name == "complete_extraction":
            result = _sector_result(state.complete_extraction())
        elif name == "query":
            result = _sector_query(state)
        elif name == "snapshot_round_trip":
            before = state.snapshot()
            raw = json.loads(json.dumps(before))
            restored = SectorState.from_snapshot(raw, state.sector, state.mission)
            result = {
                "before": _canonical_sector_snapshot(before),
                "after": _canonical_sector_snapshot(restored.snapshot()),
            }
            state = restored
        else:
            raise ValueError(f"unknown sector op: {name}")
        trace.append({"op": name, "result": result})
    return round_deep(trace)


def _sector_scenario(
    name: str,
    player_side: str,
    ops: List[Dict[str, Any]],
    *,
    mission_id: str | None = None,
    mission_data: Mapping[str, Any] | None = None,
    seed: int = 0,
) -> Dict[str, Any]:
    case: Dict[str, Any] = {
        "name": name,
        "sector_path": "game/data/eras/ww1/sector_ancre_juniper.json",
        "player_side": player_side,
        "seed": seed,
        "ops": ops,
    }
    if mission_data is not None:
        case["mission_data"] = copy.deepcopy(dict(mission_data))
    else:
        case["mission_id"] = str(mission_id)
    case["expected_trace"] = replay_sector_case(case)
    return case


def _resolved_targets(case: Mapping[str, Any]) -> List[Dict[str, Any]]:
    state = _load_scenario_state(case)
    out = []
    for objective in state.objectives:
        node = None
        if objective.kind != "bomb_dugout":
            node = state.sector.node_by_id(objective.target_id)
        out.append({
            "kind": objective.kind,
            "role": objective.role,
            "target_id": objective.target_id,
            "duration": (node.clear_seconds + node.capture_seconds) if node else 0.0,
            "dugout_plant": 3.0,
        })
    return out


def _full_assault_ops(side: str, seed: int) -> List[Dict[str, Any]]:
    base_case = {
        "sector_path": "game/data/eras/ww1/sector_ancre_juniper.json",
        "mission_id": ASSAULT,
        "player_side": side,
        "seed": seed,
        "ops": [],
    }
    targets = _resolved_targets(base_case)
    ops: List[Dict[str, Any]] = [
        {"op": "query"},
        {"op": "step", "dt": 0.0},
        {"op": "step", "dt": 50.0},
        {"op": "query"},
        {"op": "step", "dt": 140.0},
        {"op": "query"},
    ]
    for item in targets:
        if item["kind"] == "bomb_dugout":
            ops.append({"op": "begin_dugout_charge", "dugout_id": item["target_id"]})
            ops.append({"op": "step", "dt": 3.0})
            ops.append({"op": "query"})
            ops.append({"op": "step", "dt": 3.0})
            ops.append({"op": "query"})
        else:
            ops.append({"op": "begin_node_action", "node_id": item["target_id"]})
            ops.append({"op": "step", "dt": float(item["duration"])})
            ops.append({"op": "query"})
    ops.extend([
        {"op": "step", "dt": 0.0},
        {"op": "query"},
        {"op": "snapshot_round_trip"},
        {"op": "query"},
        {"op": "step", "dt": 250.0},
        {"op": "query"},
        {"op": "snapshot_round_trip"},
        {"op": "query"},
        {"op": "complete_extraction"},
        {"op": "step", "dt": 0.0},
        {"op": "query"},
        {"op": "complete_extraction"},
        {"op": "step", "dt": 5.0},
        {"op": "query"},
    ])
    return ops


def _full_defense_ops() -> List[Dict[str, Any]]:
    return [
        {"op": "query"},
        {"op": "step", "dt": 0.0},
        {"op": "step", "dt": 60.0},
        {"op": "query"},
        {"op": "step", "dt": 600.0},
        {"op": "query"},
        {"op": "snapshot_round_trip"},
        {"op": "query"},
        {"op": "complete_extraction"},
        {"op": "step", "dt": 0.0},
        {"op": "query"},
        {"op": "step", "dt": 5.0},
        {"op": "query"},
    ]


def _build_sector_fixture_parts() -> Tuple[
    Dict[str, Any], List[Dict[str, Any]], List[Dict[str, Any]]
]:
    sector_data = _sector_data()
    mission_doc = _load_json(MISSIONS_DATA_PATH)

    scenario_cases: List[Dict[str, Any]] = []
    scenario_cases.append(
        _sector_scenario(
            "ww1_over_the_top_assault_british",
            BRITISH,
            _full_assault_ops(BRITISH, 2024),
            mission_id=ASSAULT,
            seed=2024,
        )
    )
    scenario_cases.append(
        _sector_scenario(
            "ww1_over_the_top_assault_german",
            GERMAN,
            _full_assault_ops(GERMAN, 2024),
            mission_id=ASSAULT,
            seed=2024,
        )
    )
    scenario_cases.append(
        _sector_scenario(
            "ww1_stand_to_defense_british",
            BRITISH,
            _full_defense_ops(),
            mission_id=DEFENSE,
            seed=555,
        )
    )
    scenario_cases.append(
        _sector_scenario(
            "ww1_stand_to_defense_german",
            GERMAN,
            _full_defense_ops(),
            mission_id=DEFENSE,
            seed=555,
        )
    )

    assault_holds = copy.deepcopy(mission_doc["missions"][ASSAULT])
    assault_holds["barrage"]["holds"] = [{"at_m": 80.0, "hold_seconds": 10.0}]
    holds_ops: List[Dict[str, Any]] = [
        {"op": "query"},
        {"op": "step", "dt": 0.0},
        {"op": "begin_wire_cut", "wire_id": "german_wire_north"},
        {"op": "query"},
        {"op": "step", "dt": 50.0},
        {"op": "query"},
        {"op": "begin_wire_cut", "wire_id": "german_wire_north"},
        {"op": "begin_wire_cut", "wire_id": "missing_wire"},
        {"op": "begin_wire_cut", "wire_id": "german_wire_south", "cut_seconds": 4.0},
        {"op": "query"},
        {"op": "step", "dt": 2.0},
        {"op": "query"},
        {"op": "snapshot_round_trip"},
        {"op": "step", "dt": 2.0},
        {"op": "query"},
        {"op": "begin_wire_cut", "wire_id": "german_wire_south"},
        {"op": "step", "dt": 50.0},
        {"op": "query"},
        {"op": "begin_wire_cut", "wire_id": "german_wire_north"},
        {"op": "step", "dt": 10.0},
        {"op": "query"},
        {"op": "step", "dt": 100.0},
        {"op": "query"},
        {"op": "begin_node_action", "node_id": "german_front_bay_1"},
        {"op": "step", "dt": 10.0},
        {"op": "query"},
        {"op": "cancel_action"},
        {"op": "query"},
        {"op": "begin_dugout_charge", "dugout_id": "german_front_dugout"},
        {"op": "step", "dt": 1.0},
        {"op": "query"},
        {"op": "cancel_action"},
        {"op": "query"},
        {"op": "begin_dugout_charge", "dugout_id": "german_front_dugout"},
        {"op": "step", "dt": 3.0},
        {"op": "query"},
        {"op": "snapshot_round_trip"},
        {"op": "step", "dt": 1.0},
        {"op": "query"},
        {"op": "step", "dt": 2.0},
        {"op": "query"},
        {"op": "fail_mission", "reason": "section_wiped"},
        {"op": "step", "dt": 0.0},
        {"op": "query"},
        {"op": "step", "dt": 10.0},
        {"op": "query"},
        {"op": "begin_node_action", "node_id": "german_front_bay_1"},
        {"op": "query"},
    ]
    scenario_cases.append(
        _sector_scenario(
            "assault_with_barrage_holds_wire_cut_and_fail",
            BRITISH,
            holds_ops,
            mission_data=assault_holds,
            seed=42,
        )
    )

    breach_ops: List[Dict[str, Any]] = [
        {"op": "query"},
        {"op": "step", "dt": 0.0},
        {"op": "step", "dt": 60.0},
        {"op": "breach_node", "node_id": "british_front_line"},
        {"op": "breach_node", "node_id": "british_front_bay_1"},
        {"op": "breach_node", "node_id": "british_front_bay_1"},
        {"op": "step", "dt": 0.0},
        {"op": "query"},
        {"op": "breach_node", "node_id": "british_front_traverse"},
        {"op": "breach_node", "node_id": "british_front_strongpoint"},
        {"op": "step", "dt": 0.0},
        {"op": "query"},
        {"op": "breach_node", "node_id": "missing_node"},
        {"op": "fail_mission", "reason": "late"},
        {"op": "step", "dt": 5.0},
        {"op": "query"},
        {"op": "snapshot_round_trip"},
    ]
    scenario_cases.append(
        _sector_scenario(
            "defense_breach_line_loss_edges",
            BRITISH,
            breach_ops,
            mission_id=DEFENSE,
            seed=17,
        )
    )

    timeout_ops = [
        {"op": "query"},
        {"op": "step", "dt": 50.0},
        {"op": "step", "dt": 140.0},
        {"op": "query"},
        {"op": "step", "dt": 1000.0},
        {"op": "query"},
        {"op": "snapshot_round_trip"},
        {"op": "step", "dt": 5.0},
        {"op": "query"},
    ]
    scenario_cases.append(
        _sector_scenario(
            "assault_phase_timeout",
            BRITISH,
            timeout_ops,
            mission_id=ASSAULT,
            seed=9,
        )
    )

    timed_out = copy.deepcopy(mission_doc["missions"][DEFENSE])
    timed_out["time_limit_seconds"] = 100.0
    mission_timeout_ops = [
        {"op": "query"},
        {"op": "step", "dt": 0.0},
        {"op": "step", "dt": 1000.0},
        {"op": "query"},
        {"op": "snapshot_round_trip"},
        {"op": "step", "dt": 5.0},
        {"op": "query"},
    ]
    scenario_cases.append(
        _sector_scenario(
            "defense_mission_time_limit_loss",
            BRITISH,
            mission_timeout_ops,
            mission_data=timed_out,
            seed=23,
        )
    )

    phase_complete_mission = {
        "id": "custom_phase_complete",
        "name": "Custom Phase Complete",
        "kind": "defense",
        "sector_id": "juniper_pocket",
        "side_selectable": True,
        "player_sides": [BRITISH, GERMAN],
        "anchor_side": BRITISH,
        "time_limit_seconds": 100.0,
        "spawn_role": "rear_staging",
        "relief_anchor": {"role": "front_strongpoint", "side_selector": "own"},
        "objectives": [{"kind": "hold_node", "role": "front_bay_1", "side_selector": "own"}],
        "phase_plan": [{"phase": "prep", "duration_seconds": 5.0}],
    }
    scenario_cases.append(
        _sector_scenario(
            "custom_phase_plan_complete",
            BRITISH,
            [
                {"op": "query"},
                {"op": "step", "dt": 0.0},
                {"op": "step", "dt": 6.0},
                {"op": "query"},
                {"op": "snapshot_round_trip"},
                {"op": "step", "dt": 5.0},
                {"op": "query"},
            ],
            mission_data=phase_complete_mission,
            seed=31,
        )
    )

    no_wave_mission = copy.deepcopy(mission_doc["missions"][DEFENSE])
    no_wave_mission["phase_plan"] = [
        {"phase": "prep", "duration_seconds": 1.0},
        {"phase": "assault", "duration_seconds": 1.0},
        {"phase": "consolidate", "duration_seconds": 1.0},
        {"phase": "counterattack", "warning_seconds": 0.0, "waves": []},
        {"phase": "relief", "duration_seconds": 1.0},
    ]
    scenario_cases.append(
        _sector_scenario(
            "custom_counterattack_with_no_waves",
            BRITISH,
            [
                {"op": "query"},
                {"op": "step", "dt": 0.0},
                {"op": "step", "dt": 10.0},
                {"op": "query"},
                {"op": "snapshot_round_trip"},
                {"op": "step", "dt": 5.0},
                {"op": "query"},
            ],
            mission_data=no_wave_mission,
            seed=44,
        )
    )

    counter_snapshot_ops = [
        {"op": "query"},
        {"op": "step", "dt": 0.0},
        {"op": "step", "dt": 340.0},
        {"op": "query"},
        {"op": "step", "dt": 5.0},
        {"op": "query"},
        {"op": "snapshot_round_trip"},
        {"op": "step", "dt": 300.0},
        {"op": "query"},
        {"op": "step", "dt": 100.0},
        {"op": "query"},
        {"op": "snapshot_round_trip"},
        {"op": "step", "dt": 5.0},
        {"op": "query"},
    ]
    scenario_cases.append(
        _sector_scenario(
            "defense_counterattack_wave_snapshot_round_trip",
            BRITISH,
            counter_snapshot_ops,
            mission_id=DEFENSE,
            seed=123,
        )
    )

    no_barrage_mission = copy.deepcopy(mission_doc["missions"][ASSAULT])
    no_barrage_mission.pop("barrage", None)
    no_barrage_mission["phase_plan"] = [
        {"phase": "prep", "duration_seconds": 10.0},
        {"phase": "assault", "trigger": "objectives_complete", "max_seconds": 100.0},
        {"phase": "consolidate", "duration_seconds": 5.0},
        {"phase": "counterattack", "warning_seconds": 1.0, "waves": []},
        {"phase": "relief", "duration_seconds": 5.0},
    ]
    scenario_cases.append(
        _sector_scenario(
            "assault_without_barrage_wire_states",
            BRITISH,
            [
                {"op": "query"},
                {"op": "step", "dt": 0.0},
                {"op": "step", "dt": 11.0},
                {"op": "query"},
                {"op": "begin_node_action", "node_id": "german_front_bay_1"},
                {"op": "step", "dt": 30.0},
                {"op": "query"},
                {"op": "snapshot_round_trip"},
                {"op": "step", "dt": 200.0},
                {"op": "query"},
            ],
            mission_data=no_barrage_mission,
            seed=8,
        )
    )

    rng_cases = []
    for seed, ops in [
        (
            7,
            [
                *[{"op": "next_u64"} for _ in range(5)],
                *[{"op": "random"} for _ in range(3)],
                *[{"op": "randrange", "stop": 3} for _ in range(5)],
            ],
        ),
        (
            2024,
            [
                *[{"op": "next_u64"} for _ in range(3)],
                *[{"op": "randrange", "stop": 6} for _ in range(8)],
                *[{"op": "random"} for _ in range(2)],
            ],
        ),
        (
            -1,
            [{"op": "next_u64"}, {"op": "next_u64"}, {"op": "randrange", "stop": 17}],
        ),
    ]:
        rng = DeterministicRng(seed)
        trace = []
        for op in ops:
            if op["op"] == "next_u64":
                trace.append({
                    "op": "next_u64",
                    "result": f"{rng.next_u64():016x}",
                })
            elif op["op"] == "random":
                trace.append({"op": "random", "result": _round(rng.random())})
            else:
                stop = int(op["stop"])
                trace.append({
                    "op": "randrange",
                    "stop": stop,
                    "result": rng.randrange(stop),
                })
        rng_cases.append({"seed": seed, "ops": ops, "expected_trace": trace})

    barrage_cases = []
    for name, barrage_dict, depth, query_lines, query_distances in [
        (
            "linear_with_offset",
            {
                "start_ahead_m": 25.0,
                "speed_mps": 1.05,
                "safety_margin_m": 15.0,
                "lift_offset_seconds": 2.0,
                "holds": [],
            },
            180.0,
            [-1.0, 0.0, 10.0, 45.0, 999.0],
            [25.0, 10.0, 100.0, 170.0],
        ),
        (
            "linear_no_offset",
            {
                "start_ahead_m": 10.0,
                "speed_mps": 2.0,
                "safety_margin_m": 5.0,
                "lift_offset_seconds": 0.0,
                "holds": [],
            },
            100.0,
            [0.0, 21.25, 42.5, 50.0],
            [10.0, 50.0, 90.0],
        ),
        (
            "with_holds",
            {
                "start_ahead_m": 25.0,
                "speed_mps": 1.05,
                "safety_margin_m": 15.0,
                "lift_offset_seconds": 2.0,
                "holds": [
                    {"at_m": 80.0, "hold_seconds": 10.0},
                    {"at_m": 120.0, "hold_seconds": 5.0},
                ],
            },
            180.0,
            [0.0, 52.380952, 57.380952, 94.761904, 99.761904, 150.0, 200.0],
            [25.0, 80.0, 90.0, 120.0, 130.0, 170.0],
        ),
    ]:
        barrage = BarrageSpec(
            start_ahead_m=float(barrage_dict["start_ahead_m"]),
            speed_mps=float(barrage_dict["speed_mps"]),
            safety_margin_m=float(barrage_dict["safety_margin_m"]),
            lift_offset_seconds=float(barrage_dict["lift_offset_seconds"]),
            holds=tuple(
                BarrageHold(at_m=float(item["at_m"]), hold_seconds=float(item["hold_seconds"]))
                for item in barrage_dict["holds"]
            ),
        )
        schedule = sector_rules.build_barrage_schedule(barrage, depth)
        barrage_cases.append({
            "name": name,
            "barrage": barrage_dict,
            "nml_depth_m": depth,
            "line_queries": query_lines,
            "reach_queries": query_distances,
            "expected_schedule": round_deep({
                "start_ahead_m": schedule.start_ahead_m,
                "speed_mps": schedule.speed_mps,
                "lift_target_m": schedule.lift_target_m,
                "lift_offset_seconds": schedule.lift_offset_seconds,
                "segments": [list(segment) for segment in schedule.segments],
                "lift_time_s": schedule.lift_time_s,
                "final_line_m": schedule.final_line_m,
            }),
            "expected_line_results": [
                _round(schedule.line_at(elapsed)) for elapsed in query_lines
            ],
            "expected_reach_results": [
                _round(schedule.time_to_reach(distance)) for distance in query_distances
            ],
        })

    error_cases = []
    mission_assault = copy.deepcopy(mission_doc["missions"][ASSAULT])
    error_probes: List[Tuple[str, Dict[str, Any], Callable[[], Any]]] = [
        (
            "build_barrage_depth_zero",
            {"depth": 0.0},
            lambda: sector_rules.build_barrage_schedule(
                BarrageSpec(10.0, 1.0, 0.0), 0.0
            ),
        ),
        (
            "build_barrage_lift_target",
            {"start_ahead_m": 90.0, "safety_margin_m": 20.0, "depth": 100.0},
            lambda: sector_rules.build_barrage_schedule(
                BarrageSpec(90.0, 1.0, 20.0), 100.0
            ),
        ),
        (
            "build_barrage_hold_outside",
            {"start_ahead_m": 10.0, "at_m": 10.0, "hold_seconds": 1.0, "depth": 100.0},
            lambda: sector_rules.build_barrage_schedule(
                BarrageSpec(
                    10.0,
                    1.0,
                    0.0,
                    holds=(BarrageHold(10.0, 1.0),),
                ),
                100.0,
            ),
        ),
    ]
    for kind, args, call in error_probes:
        try:
            call()
        except ValueError as exc:
            error_cases.append({"kind": kind, "args": args, "expected_error": str(exc)})
        else:
            raise AssertionError(f"expected sector error for {kind}")

    def _try_state_error(kind: str, args: Dict[str, Any], mutate: Callable[[], Any]) -> None:
        try:
            mutate()
        except ValueError as exc:
            error_cases.append({"kind": kind, "args": args, "expected_error": str(exc)})
        else:
            raise AssertionError(f"expected sector state error for {kind}")

    _try_state_error(
        "state_create_bad_side",
        {"player_side": "french"},
        lambda: SectorState.from_data(
            _sector_data(), copy.deepcopy(mission_assault), player_side="french", seed=1
        ),
    )
    restricted = copy.deepcopy(mission_assault)
    restricted["player_sides"] = [GERMAN]
    _try_state_error(
        "state_create_side_not_allowed",
        {"player_side": BRITISH},
        lambda: SectorState.from_data(
            _sector_data(), copy.deepcopy(restricted), player_side=BRITISH, seed=1
        ),
    )
    not_selectable = copy.deepcopy(mission_assault)
    not_selectable["side_selectable"] = False
    _try_state_error(
        "state_create_not_selectable",
        {},
        lambda: SectorState.from_data(
            _sector_data(), copy.deepcopy(not_selectable), player_side=BRITISH, seed=1
        ),
    )
    mismatch = copy.deepcopy(mission_assault)
    mismatch["sector_id"] = "other"
    _try_state_error(
        "state_create_sector_mismatch",
        {"sector_id": "other"},
        lambda: SectorState.from_data(
            _sector_data(), copy.deepcopy(mismatch), player_side=BRITISH, seed=1
        ),
    )
    anchor_mismatch = copy.deepcopy(mission_assault)
    anchor_mismatch["anchor_side"] = GERMAN
    _try_state_error(
        "state_create_anchor_mismatch",
        {"anchor_side": GERMAN},
        lambda: SectorState.from_data(
            _sector_data(), copy.deepcopy(anchor_mismatch), player_side=BRITISH, seed=1
        ),
    )
    empty_plan = copy.deepcopy(mission_assault)
    empty_plan["phase_plan"] = []
    _try_state_error(
        "state_create_empty_plan",
        {},
        lambda: SectorState.from_data(
            _sector_data(), copy.deepcopy(empty_plan), player_side=BRITISH, seed=1
        ),
    )
    missing_barrage = copy.deepcopy(mission_assault)
    missing_barrage.pop("barrage", None)
    _try_state_error(
        "state_create_missing_barrage",
        {},
        lambda: SectorState.from_data(
            _sector_data(), copy.deepcopy(missing_barrage), player_side=BRITISH, seed=1
        ),
    )
    fresh = SectorState.from_data(
        _sector_data(), copy.deepcopy(mission_assault), player_side=BRITISH, seed=1
    )
    _try_state_error(
        "snapshot_bad_schema",
        {"snapshot": {"schema": "bad"}},
        lambda: SectorState.from_snapshot({"schema": "bad"}, fresh.sector, fresh.mission),
    )
    bad_sector_snapshot = fresh.snapshot()
    bad_sector_snapshot["sector_id"] = "other"
    _try_state_error(
        "snapshot_sector_mismatch",
        {"snapshot_sector_id": "other"},
        lambda: SectorState.from_snapshot(bad_sector_snapshot, fresh.sector, fresh.mission),
    )
    bad_mission_snapshot = fresh.snapshot()
    bad_mission_snapshot["mission_id"] = "other"
    _try_state_error(
        "snapshot_mission_mismatch",
        {"snapshot_mission_id": "other"},
        lambda: SectorState.from_snapshot(bad_mission_snapshot, fresh.sector, fresh.mission),
    )
    _try_state_error(
        "wire_status_unknown",
        {"wire_id": "missing_wire"},
        lambda: fresh.wire_status("missing_wire"),
    )

    return (
        {"rng_cases": rng_cases, "barrage_cases": barrage_cases},
        scenario_cases,
        error_cases,
    )


def build_sector_fixture() -> Dict[str, Any]:
    parts, scenarios, error_cases = _build_sector_fixture_parts()
    return {
        "schema": "janus-ww1-sector-parity-v1",
        "rng_cases": parts["rng_cases"],
        "barrage_cases": parts["barrage_cases"],
        "scenarios": scenarios,
        "error_cases": error_cases,
    }


def _vec_list(v: Any) -> List[float]:
    return [float(v[0]), float(v[1]), float(v[2])]


def build_ballistics_fixture() -> Dict[str, Any]:
    profiles = {
        wid: ballistics_rules.weapon_ballistics(wid)
        for wid in (
            "smle_no1_mk3", "gewehr_98", "webley_mk6",
            "luger_p08", "lewis_gun", "mg08_15",
        )
    }
    drop_cases: List[Dict[str, Any]] = []
    for wid, distances in (
        ("smle_no1_mk3", (50.0, 100.0, 150.0, 300.0)),
        ("gewehr_98", (50.0, 100.0, 150.0, 300.0)),
        ("webley_mk6", (10.0, 30.0, 50.0, 80.0)),
        ("luger_p08", (20.0, 50.0, 100.0)),
    ):
        profile = profiles[wid]
        for dist in distances:
            drop_cases.append({
                "weapon_id": wid,
                "distance_m": dist,
                "time_of_flight_s": ballistics_rules.time_of_flight(
                    dist, profile["muzzle_velocity_mps"], profile["drag_per_second"]
                ),
                "drop_m": ballistics_rules.drop_at_distance(
                    dist, profile["muzzle_velocity_mps"], profile["gravity_mps2"],
                    profile["drag_per_second"],
                ),
            })
    motion_cases: List[Dict[str, Any]] = []
    for pos, vel, dt, gravity, drag in (
        ((0.0, 1.5, 0.0), (0.0, 0.0, -744.0), 0.05, 9.81, 0.35),
        ((1.0, 2.0, 3.0), (12.0, 5.0, -30.0), 0.1, 9.81, 0.5),
        ((0.0, 1.0, 0.0), (10.0, 0.0, 0.0), 0.05, 9.81, 0.0),
        ((0.0, 1.0, 0.0), (0.0, 0.0, -744.0), 0.0, 9.81, 0.35),
    ):
        res = ballistics_rules.advance_motion(pos, vel, dt, gravity, drag)
        motion_cases.append({
            "position": _vec_list(pos), "velocity": _vec_list(vel),
            "dt": dt, "gravity": gravity, "drag": drag,
            "expected": {
                "position": _vec_list(res["position"]),
                "velocity": _vec_list(res["velocity"]),
            },
        })
    substep_cases: List[Dict[str, Any]] = []
    for pos, vel, dt, gravity, drag in (
        ((0.0, 1.5, 0.0), (0.0, 0.0, -744.0), 1.0 / 60.0, 9.81, 0.35),
        ((0.0, 1.5, 0.0), (0.0, 0.0, -878.0), 0.05, 9.81, 0.33),
        ((0.0, 1.0, 0.0), (0.0, 0.0, -195.0), 1.0 / 30.0, 9.81, 0.55),
    ):
        count = ballistics_rules.substep_count(vel, dt)
        subs = ballistics_rules.substep_projectile(pos, vel, dt, gravity, drag)
        substep_cases.append({
            "position": _vec_list(pos), "velocity": _vec_list(vel),
            "dt": dt, "gravity": gravity, "drag": drag,
            "expected_count": count,
            "expected": [
                {
                    "start": _vec_list(item["start"]),
                    "end": _vec_list(item["end"]),
                    "velocity": _vec_list(item["velocity"]),
                    "dt": item["dt"],
                    "travel": item["travel"],
                }
                for item in subs
            ],
        })
    trajectory_cases: List[Dict[str, Any]] = []
    for wid, origin, direction, step_dt, max_time, ground_y in (
        ("smle_no1_mk3", (0.0, 1.5, 0.0), (0.0, 0.0, -1.0), 0.05, 0.30, None),
        ("gewehr_98", (0.0, 1.5, 0.0), (0.0, 0.0, -1.0), 0.05, 0.30, None),
        ("smle_no1_mk3", (0.0, 1.5, 0.0), (0.0, 0.0, -1.0), 0.05, 2.0, 0.0),
        ("webley_mk6", (0.0, 1.2, 0.0), (0.0, 0.1, -1.0), 0.03, 2.0, 0.0),
    ):
        sim = ballistics_rules.simulate_trajectory(
            origin, direction, wid, step_dt, max_time=max_time, ground_y=ground_y
        )
        trajectory_cases.append({
            "weapon_id": wid, "origin": _vec_list(origin), "direction": _vec_list(direction),
            "step_dt": step_dt, "max_time": max_time, "ground_y": ground_y,
            "expected": {
                "end_position": _vec_list(sim["end_position"]),
                "end_velocity": _vec_list(sim["end_velocity"]),
                "flight_time": sim["flight_time"],
                "distance": sim["distance"],
                "hit_ground": sim["hit_ground"],
                "sample_count": len(sim["samples"]),
                "samples": [_vec_list(p) for p in sim["samples"]],
            },
        })
    collision_cases = [
        {
            "kind": "sphere", "start": [0.0, 1.0, 0.0], "end": [0.0, 1.0, -20.0],
            "center": [0.0, 1.0, -10.0], "radius": 0.5,
            "expected_t": ballistics_rules.segment_sphere_t(
                (0.0, 1.0, 0.0), (0.0, 1.0, -20.0), (0.0, 1.0, -10.0), 0.5
            ),
        },
        {
            "kind": "sphere", "start": [0.0, 1.0, 0.0], "end": [0.0, 1.0, -20.0],
            "center": [0.0, 2.0, -10.0], "radius": 0.5,
            "expected_t": ballistics_rules.segment_sphere_t(
                (0.0, 1.0, 0.0), (0.0, 1.0, -20.0), (0.0, 2.0, -10.0), 0.5
            ),
        },
        {
            "kind": "capsule", "start": [0.0, 1.0, 0.0], "end": [0.0, 1.0, -20.0],
            "a": [0.0, 0.2, -10.0], "b": [0.0, 1.6, -10.0], "radius": 0.32,
            "expected_t": ballistics_rules.segment_capsule_t(
                (0.0, 1.0, 0.0), (0.0, 1.0, -20.0),
                (0.0, 0.2, -10.0), (0.0, 1.6, -10.0), 0.32,
            ),
        },
        {
            "kind": "capsule", "start": [0.0, 2.5, 0.0], "end": [0.0, 2.5, -20.0],
            "a": [0.0, 0.2, -10.0], "b": [0.0, 1.6, -10.0], "radius": 0.32,
            "expected_t": ballistics_rules.segment_capsule_t(
                (0.0, 2.5, 0.0), (0.0, 2.5, -20.0),
                (0.0, 0.2, -10.0), (0.0, 1.6, -10.0), 0.32,
            ),
        },
    ]
    dispersion_cases: List[Dict[str, Any]] = []
    for forward, spread, roll_u, roll_v in (
        ((0.0, 0.0, -1.0), 1.0, 0.5, 0.25),
        ((1.0, 0.0, 0.0), 2.5, 0.8, 0.6),
        ((0.0, 0.0, -1.0), 0.0, 0.4, 0.9),
    ):
        result = ballistics_rules.disperse_direction(forward, spread, roll_u, roll_v)
        dispersion_cases.append({
            "forward": _vec_list(forward), "spread_deg": spread,
            "roll_u": roll_u, "roll_v": roll_v,
            "expected": _vec_list(result),
        })
    return round_deep({
        "schema": "janus-ww1-ballistics-parity-v1",
        "profiles": profiles,
        "drop_cases": drop_cases,
        "motion_cases": motion_cases,
        "substep_cases": substep_cases,
        "trajectory_cases": trajectory_cases,
        "collision_cases": collision_cases,
        "dispersion_cases": dispersion_cases,
    })


def render_fixture(fixture: Mapping[str, Any]) -> str:
    return json.dumps(fixture, indent=2) + "\n"


def _write_or_check(path: Path, fixture: Mapping[str, Any], check: bool) -> bool:
    rendered = render_fixture(fixture)
    if check:
        if not path.exists():
            print(f"MISSING {path}")
            return False
        current = path.read_text(encoding="utf-8")
        if current != rendered:
            print(f"DRIFT {path}")
            return False
        print(f"OK {path}")
        return True
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(rendered, encoding="utf-8", newline="\n")
    print(f"wrote {path}")
    return True


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    results = [
        _write_or_check(ACTIONS_PATH, build_actions_fixture(), args.check),
        _write_or_check(MOVEMENT_PATH, build_movement_fixture(), args.check),
        _write_or_check(SECTOR_PATH, build_sector_fixture(), args.check),
        _write_or_check(BALLISTICS_PATH, build_ballistics_fixture(), args.check),
    ]
    return 0 if all(results) else 1


if __name__ == "__main__":
    sys.exit(main())
