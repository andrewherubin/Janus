"""Python-side parity fixture verification for WW1 pure rules."""

from __future__ import annotations

import copy
import json
import sys
from pathlib import Path
from typing import Any

import pytest

ROOT = Path(__file__).resolve().parents[4]
TOOLS = ROOT / "tools"
SRC = ROOT / "game" / "src"
for entry in (str(TOOLS), str(SRC)):
    if entry not in sys.path:
        sys.path.insert(0, entry)

import build_ww1_parity_fixtures as builder  # noqa: E402
from core import ww1_actions as actions  # noqa: E402
from core import ww1_movement as movement  # noqa: E402
from core import ww1_sector as sector_rules  # noqa: E402
from core.ww1_sector import (  # noqa: E402
    BarrageHold,
    BarrageSpec,
    DeterministicRng,
    SectorState,
)

PARITY = ROOT / "game" / "tests" / "parity"
ACTIONS_FIXTURE = PARITY / "ww1_actions_cases.json"
MOVEMENT_FIXTURE = PARITY / "ww1_movement_cases.json"
SECTOR_FIXTURE = PARITY / "ww1_sector_cases.json"
BRITISH = "british_commonwealth"
GERMAN = "german_empire"


def _load(path: Path) -> dict[str, Any]:
    return json.loads(path.read_text(encoding="utf-8"))


def assert_close(actual: Any, expected: Any, path: str = "$", tol: float = 1e-5) -> None:
    if isinstance(expected, bool) or expected is None or isinstance(expected, str):
        assert actual == expected, f"{path}: expected {expected!r}, got {actual!r}"
        return
    if isinstance(expected, (int, float)):
        assert isinstance(actual, (int, float)) and not isinstance(actual, bool), (
            f"{path}: expected number {expected!r}, got {actual!r}"
        )
        assert abs(float(actual) - float(expected)) <= tol, (
            f"{path}: expected {expected!r}, got {actual!r}"
        )
        return
    if isinstance(expected, dict):
        assert isinstance(actual, dict), f"{path}: expected dict, got {type(actual)!r}"
        assert set(actual.keys()) == set(expected.keys()), (
            f"{path}: keys differ: {sorted(actual.keys())} vs {sorted(expected.keys())}"
        )
        for key in expected:
            assert_close(actual[key], expected[key], f"{path}.{key}", tol)
        return
    if isinstance(expected, list):
        assert isinstance(actual, list), f"{path}: expected list, got {type(actual)!r}"
        assert len(actual) == len(expected), (
            f"{path}: length {len(actual)} != {len(expected)}"
        )
        for index, (left, right) in enumerate(zip(actual, expected)):
            assert_close(left, right, f"{path}[{index}]", tol)
        return
    raise AssertionError(f"unsupported expected type at {path}: {type(expected)!r}")


def _actions_error(kind: str, args: dict[str, Any]) -> str:
    try:
        if kind == "actions_for_unknown":
            actions.actions_for(args["weapon_id"])
        elif kind == "build_reload_unknown":
            actions.build_reload(args["reload_kind"], args["duration"])
        elif kind == "build_ads_raise_range":
            actions.build_ads_raise(args["duration"])
        elif kind == "profile_override_range":
            actions.actions_for(args["weapon_id"], overrides=args["overrides"])
        elif kind == "build_bolt_cycle_range":
            actions.build_bolt_cycle(args["duration"])
        elif kind == "build_sprint_enter_range":
            actions.build_sprint_enter(args["duration"])
        elif kind == "build_melee_unknown":
            actions.build_melee(args["melee_kind"], args["duration"])
        elif kind == "snapshot_bad_schema":
            actions.WeaponActionState.from_snapshot(args["snapshot"])
        else:
            raise AssertionError(f"unknown action error kind {kind}")
    except ValueError as exc:
        return str(exc)
    raise AssertionError(f"expected {kind} to raise ValueError")


def _movement_error(kind: str, args: dict[str, Any]) -> str:
    try:
        if kind == "plan_traversal":
            movement.plan_traversal(
                args["kind"],
                **{key: value for key, value in args.items() if key != "kind"},
            )
        elif kind == "plan_traversal_unknown_kind":
            movement.plan_traversal(
                args["kind"],
                **{key: value for key, value in args.items() if key != "kind"},
            )
        elif kind == "plan_traversal_height":
            movement.plan_traversal(
                args["kind"],
                **{key: value for key, value in args.items() if key != "kind"},
            )
        elif kind == "movement_speed_bad_stance":
            movement.movement_speed(args["stance"])
        elif kind == "effective_handling_time_zero":
            movement.effective_handling_time(args["base_seconds"])
        elif kind == "effective_handling_time_type":
            movement.effective_handling_time(args["base_seconds"])
        elif kind == "classify_negative":
            movement.classify_traversal(args["height_m"])
        elif kind == "state_invalid_stance":
            movement.MovementState(**args["options"])
        elif kind == "snapshot_bad_schema":
            movement.MovementState.from_snapshot(args["snapshot"])
        else:
            raise AssertionError(f"unknown movement error kind {kind}")
    except ValueError as exc:
        return str(exc)
    raise AssertionError(f"expected {kind} to raise ValueError")


def _sector_error(kind: str, args: dict[str, Any]) -> str:
    sector_data = builder._sector_data()
    assault = builder._mission_data(builder.ASSAULT)
    try:
        if kind == "build_barrage_depth_zero":
            sector_rules.build_barrage_schedule(BarrageSpec(10.0, 1.0, 0.0), 0.0)
        elif kind == "build_barrage_lift_target":
            sector_rules.build_barrage_schedule(
                BarrageSpec(args["start_ahead_m"], 1.0, args["safety_margin_m"]),
                args["depth"],
            )
        elif kind == "build_barrage_hold_outside":
            sector_rules.build_barrage_schedule(
                BarrageSpec(
                    args["start_ahead_m"],
                    1.0,
                    0.0,
                    holds=(BarrageHold(args["at_m"], args["hold_seconds"]),),
                ),
                args["depth"],
            )
        elif kind == "state_create_bad_side":
            SectorState.from_data(
                copy.deepcopy(sector_data),
                copy.deepcopy(assault),
                player_side=args["player_side"],
                seed=1,
            )
        elif kind == "state_create_side_not_allowed":
            mission = copy.deepcopy(assault)
            mission["player_sides"] = [GERMAN]
            SectorState.from_data(
                copy.deepcopy(sector_data),
                mission,
                player_side=args["player_side"],
                seed=1,
            )
        elif kind == "state_create_not_selectable":
            mission = copy.deepcopy(assault)
            mission["side_selectable"] = False
            SectorState.from_data(
                copy.deepcopy(sector_data), mission, player_side=BRITISH, seed=1
            )
        elif kind == "state_create_sector_mismatch":
            mission = copy.deepcopy(assault)
            mission["sector_id"] = args["sector_id"]
            SectorState.from_data(
                copy.deepcopy(sector_data), mission, player_side=BRITISH, seed=1
            )
        elif kind == "state_create_anchor_mismatch":
            mission = copy.deepcopy(assault)
            mission["anchor_side"] = args["anchor_side"]
            SectorState.from_data(
                copy.deepcopy(sector_data), mission, player_side=BRITISH, seed=1
            )
        elif kind == "state_create_empty_plan":
            mission = copy.deepcopy(assault)
            mission["phase_plan"] = []
            SectorState.from_data(
                copy.deepcopy(sector_data), mission, player_side=BRITISH, seed=1
            )
        elif kind == "state_create_missing_barrage":
            mission = copy.deepcopy(assault)
            mission.pop("barrage")
            SectorState.from_data(
                copy.deepcopy(sector_data), mission, player_side=BRITISH, seed=1
            )
        elif kind == "snapshot_bad_schema":
            fresh = SectorState.from_data(
                copy.deepcopy(sector_data), copy.deepcopy(assault), player_side=BRITISH, seed=1
            )
            SectorState.from_snapshot(args["snapshot"], fresh.sector, fresh.mission)
        elif kind == "snapshot_sector_mismatch":
            fresh = SectorState.from_data(
                copy.deepcopy(sector_data), copy.deepcopy(assault), player_side=BRITISH, seed=1
            )
            snap = fresh.snapshot()
            snap["sector_id"] = args["snapshot_sector_id"]
            SectorState.from_snapshot(snap, fresh.sector, fresh.mission)
        elif kind == "snapshot_mission_mismatch":
            fresh = SectorState.from_data(
                copy.deepcopy(sector_data), copy.deepcopy(assault), player_side=BRITISH, seed=1
            )
            snap = fresh.snapshot()
            snap["mission_id"] = args["snapshot_mission_id"]
            SectorState.from_snapshot(snap, fresh.sector, fresh.mission)
        elif kind == "wire_status_unknown":
            fresh = SectorState.from_data(
                copy.deepcopy(sector_data), copy.deepcopy(assault), player_side=BRITISH, seed=1
            )
            fresh.wire_status(args["wire_id"])
        else:
            raise AssertionError(f"unknown sector error kind {kind}")
    except ValueError as exc:
        return str(exc)
    raise AssertionError(f"expected {kind} to raise ValueError")


def test_fixture_builder_reports_current() -> None:
    completed = __import__("subprocess").run(
        [sys.executable, str(TOOLS / "build_ww1_parity_fixtures.py"), "--check"],
        capture_output=True,
        text=True,
        check=False,
    )
    assert completed.returncode == 0, completed.stdout + completed.stderr


def test_python_reference_values_match_standards_manifest() -> None:
    standards = json.loads(
        (ROOT / "docs" / "design" / "ww1_standards.json").read_text(encoding="utf-8")
    )
    animation = standards["animation"]
    movement_std = standards["movement"]
    assert movement_std["mode"] == standards["vertical_slice"]["movement_mode"]
    assert movement_std["jump_enabled"] is True
    assert movement_std["sprint_while_aiming"] is False
    assert movement_std["sprint_while_crouched"] is False
    assert movement.WALK_SPEED_MPS == movement_std["walk_speed_m_s"]
    assert movement.CROUCH_SPEED_MPS == movement_std["crouch_speed_m_s"]
    assert movement.SPRINT_SPEED_MPS == movement_std["sprint_speed_m_s"]
    assert movement.WEAPON_HANDLING_MULTIPLIER == movement_std["weapon_handling_multiplier"]
    constants = movement.movement_constants()
    for key in (
        "capsule_radius_m", "capsule_diameter_m", "floor_snap_m", "max_floor_angle_deg",
        "step_height_m", "max_stamina", "sprint_drain_per_s", "sprint_recovery_per_s",
        "sprint_exhaust_cooldown_s", "sprint_min_start_stamina", "aim_recovery_multiplier",
        "crouch_recovery_multiplier", "jump_velocity_m_s", "jump_gravity_m_s2",
        "jump_apex_m", "jump_coyote_s", "jump_buffer_s", "ads_speed_multiplier",
    ):
        assert constants[key] == pytest.approx(movement_std[key]), key
    assert constants["jump_enabled"] == movement_std["jump_enabled"]
    assert standards["gate0_decisions"]["movement_playtest_update"]
    assert list(actions.ADS_RAISE_RANGE) == animation["ads_raise_s"] == movement_std["ads_raise_s"]
    assert list(actions.ADS_LOWER_RANGE) == animation["ads_lower_s"] == movement_std["ads_lower_s"]
    assert list(actions.BOLT_CYCLE_RANGE) == animation["bolt_cycle_s"]
    assert actions.SPRINT_OUT_TO_FIRE_MAX == animation["sprint_out_to_fire_s_max"]
    assert animation["sprint_out_to_fire_s_max"] == movement_std["sprint_out_to_fire_s_max"]
    reload_map = {
        "clip": "bolt_stripper_clip",
        "detachable_mag": "detachable_magazine",
        "pistol": "pistol",
        "shotgun_shell": "shotgun_per_shell",
        "mg_feed": "mg_feed",
    }
    for kind, manifest_key in reload_map.items():
        assert list(actions.RELOAD_RANGES[kind]) == animation["reload_s"][manifest_key]
    for weapon_id in builder.ROSTER:
        profile = actions.actions_for(weapon_id)
        assert (
            animation["ads_raise_s"][0]
            <= profile.ads_raise
            <= animation["ads_raise_s"][1]
        ), weapon_id
        assert (
            animation["ads_lower_s"][0]
            <= profile.ads_lower
            <= animation["ads_lower_s"][1]
        ), weapon_id
        assert profile.sprint_out_to_fire <= animation["sprint_out_to_fire_s_max"], weapon_id
        if profile.bolt_cycle is not None:
            assert (
                animation["bolt_cycle_s"][0]
                <= profile.bolt_cycle
                <= animation["bolt_cycle_s"][1]
            ), weapon_id
        if profile.reload_kind != "none":
            bounds = animation["reload_s"][reload_map[profile.reload_kind]]
            assert bounds[0] <= profile.reload_duration <= bounds[1], weapon_id
    traversal_text = standards["gate0_decisions"]["traversal"]
    assert "0.30 m capsule" in traversal_text
    assert "0.35 m floor snap" in traversal_text
    assert "46 degree max floor angle" in traversal_text
    assert movement.CAPSULE_RADIUS_M == 0.3
    assert movement.CAPSULE_DIAMETER_M == 0.6
    assert movement.FLOOR_SNAP_M == 0.35
    assert movement.MAX_FLOOR_ANGLE_DEG == 46.0
    assert movement.FALL_SAFE_HEIGHT_M == movement_std["fall_safe_height_m"] == 1.8
    assert movement.FALL_DAMAGE_PER_M == movement_std["fall_damage_per_m"] == 14.0
    assert movement.FALL_DAMAGE_MAX == movement_std["fall_damage_max"] == 60.0
    assert movement.FALL_DAMAGE_MIN_HEALTH == movement_std["fall_damage_min_health"] == 1.0
    assert movement_std["upper_level_walkable"] is True
    assert movement_std["step_off_ledges_allowed"] is True
    for weapon_id in ("smle_no1_mk3", "gewehr_98"):
        profile = actions.actions_for(weapon_id)
        assert profile.weapon_class == "bolt_rifle"
        assert profile.capacity == (10 if weapon_id == "smle_no1_mk3" else 5)
        assert profile.bolt_cycle == profile.fire_interval


def test_actions_fixture_profiles_specs_and_errors() -> None:
    fixture = _load(ACTIONS_FIXTURE)
    assert fixture["schema"] == "janus-ww1-actions-parity-v1"
    assert len(fixture["profile_cases"]) >= 11
    for case in fixture["profile_cases"]:
        overrides = case.get("overrides") or None
        reload_kind = case.get("reload_kind") or None
        profile = actions.actions_for(
            case["weapon_id"], overrides=overrides, reload_kind=reload_kind
        )
        assert_close(
            builder.round_deep(profile.to_dict()),
            case["expected_profile"],
            f"profile:{case['weapon_id']}",
        )
        specs = {
            key: builder.round_deep(spec.to_dict())
            for key, spec in profile.action_specs().items()
        }
        assert_close(specs, case["expected_specs"], f"specs:{case['weapon_id']}")
    for weapon_id in builder.ROSTER:
        profile = actions.actions_for(weapon_id)
        for spec in profile.action_specs().values():
            assert spec.duration > 0.0
            offsets = [event.offset for event in spec.events]
            assert offsets == sorted(offsets)
            assert offsets[-1] <= spec.duration + 1e-9
        assert profile.ads_raise_spec().kind == "ads_raise"
        assert profile.ads_lower_spec().kind == "ads_lower"
        assert profile.melee_spec().kind == "melee"
        assert profile.action_specs()["grenade_fuse"].event_names()[-1] == "detonate"
    for case in fixture["error_cases"]:
        assert _actions_error(case["kind"], case["args"]) == case["expected_error"]


def test_actions_fixture_scenarios_replay_python_reference() -> None:
    fixture = _load(ACTIONS_FIXTURE)
    assert fixture["scenarios"]
    names = {case["name"] for case in fixture["scenarios"]}
    assert {
        "smle_full_handling_sequence",
        "smle_empty_mag_interrupt_and_refill",
        "g98_sprint_out_fire_and_ads",
        "smle_crouched_full_mag_force_reload",
    } <= names
    for case in fixture["scenarios"]:
        trace = builder.replay_actions_case(case)
        assert_close(trace, case["expected_trace"], f"actions:{case['name']}")
        events = [
            event
            for entry in trace
            if entry["op"] == "step"
            for event in entry["result"]
        ]
        times = [float(event["time"]) for event in events]
        assert times == sorted(times), case["name"]
    # Interrupt / empty / cooldown / reload edge coverage represented in fixtures.
    smle = next(c for c in fixture["scenarios"] if c["name"] == "smle_full_handling_sequence")
    reasons = {
        entry["result"].get("reason")
        for entry in smle["expected_trace"]
        if entry["op"].startswith("request_")
    }
    assert "action_busy:bolt_cycle" in reasons or "action_busy:reload" in reasons
    assert "fuse_active" in reasons
    assert "sprint_out" in reasons
    assert "magazine_full" in reasons
    empty = next(
        c for c in fixture["scenarios"] if c["name"] == "smle_empty_mag_interrupt_and_refill"
    )
    empty_reasons = {
        entry["result"].get("reason")
        for entry in empty["expected_trace"]
        if entry["op"].startswith("request_")
    }
    assert "magazine_empty" in empty_reasons
    pistol = next(
        c for c in fixture["scenarios"] if c["name"] == "webley_pistol_cooldown_reload"
    )
    pistol_reasons = {
        entry["result"].get("reason")
        for entry in pistol["expected_trace"]
        if entry["op"].startswith("request_")
    }
    assert "cooldown" in pistol_reasons
    # Snapshots restore identical state mid-sequence.
    for case in fixture["scenarios"]:
        for entry in case["expected_trace"]:
            if entry["op"] == "snapshot_round_trip":
                assert_close(entry["result"]["before"], entry["result"]["after"])


def test_movement_fixture_replays_python_reference() -> None:
    fixture = _load(MOVEMENT_FIXTURE)
    assert fixture["schema"] == "janus-ww1-movement-parity-v1"
    assert_close(builder.round_deep(movement.capsule_profile()), fixture["capsule_profile"])
    assert fixture["weapon_handling_multiplier"] == movement.weapon_handling_multiplier()
    for case in fixture["effective_handling_time_cases"]:
        actual = builder.round_deep(
            movement.effective_handling_time(case["base_seconds"])
        )
        assert_close(actual, case["expected"])
    for case in fixture["rule_cases"]:
        rule = movement.traversal_rule(case["kind"])
        actual = builder.round_deep(
            {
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
            }
        )
        assert_close(actual, case["expected"], f"rule:{case['kind']}")
    for case in fixture["classification_cases"]:
        args = {k: v for k, v in case.items() if k != "expected"}
        actual = movement.classify_traversal(
            args["height_m"], **{k: v for k, v in args.items() if k != "height_m"}
        )
        assert actual == case["expected"]
    for case in fixture["plan_cases"]:
        plan = movement.plan_traversal(case["kind"], **case["params"])
        assert_close(builder.round_deep(plan.to_dict()), case["expected"])
    for case in fixture["speed_cases"]:
        actual = movement.movement_speed(
            case["stance"],
            aiming=case["aiming"],
            sprinting=case["sprinting"],
            traversing=case["traversing"],
        )
        assert actual == pytest.approx(case["expected"], abs=1e-9)
    assert fixture["fall_damage_cases"]
    for case in fixture["fall_damage_cases"]:
        actual = movement.fall_damage(case["fall_height_m"])
        assert actual == pytest.approx(case["expected"], abs=1e-9)
    for case in fixture["error_cases"]:
        assert _movement_error(case["kind"], case["args"]) == case["expected_error"]
    for case in fixture["scenarios"]:
        trace = builder.replay_movement_case(case)
        assert_close(trace, case["expected_trace"], f"movement:{case['name']}")
        for entry in trace:
            if entry["op"] == "snapshot_round_trip":
                assert_close(entry["result"]["before"], entry["result"]["after"])
    assert any(case["name"] == "sprint_drain_exhaustion_cooldown_recovery" for case in fixture["scenarios"])
    sprint_scenario = next(
        case for case in fixture["scenarios"]
        if case["name"] == "sprint_drain_exhaustion_cooldown_recovery"
    )
    exhausted = [
        entry["result"]
        for entry in sprint_scenario["expected_trace"]
        if entry["op"] == "step" and bool(entry["result"]["sprint_exhausted"])
    ]
    assert exhausted, "exhaustion must be covered by fixture"
    cooldown_reasons = [
        entry["result"].get("reason")
        for entry in sprint_scenario["expected_trace"]
        if entry["op"] == "request_sprint"
    ]
    assert "cooldown" in cooldown_reasons
    zero_scenario = next(
        case for case in fixture["scenarios"]
        if case["name"] == "zero_stamina_blocks_sprint_and_traversal"
    )
    zero_reasons = [
        entry["result"].get("reason")
        for entry in zero_scenario["expected_trace"]
        if entry["op"] in ("request_sprint", "request_traversal")
    ]
    assert "exhausted" in zero_reasons
    traversal_scenario = next(
        case for case in fixture["scenarios"]
        if case["name"] == "traversal_vault_ladder_climb_mantle"
    )
    traversal_kinds = {
        entry["result"].get("action")
        for entry in traversal_scenario["expected_trace"]
        if entry["op"] == "request_traversal"
    }
    assert {"vault", "ladder", "climb", "mantle"} <= traversal_kinds
    jump_entries = [
        entry["result"]
        for entry in traversal_scenario["expected_trace"]
        if entry["op"] == "request_jump"
    ]
    assert jump_entries and jump_entries[0]["reason"] == "traversal"
    jump_scenario = next(
        case for case in fixture["scenarios"] if case["name"] == "jump_request_gating"
    )
    jump_reasons = [
        entry["result"]
        for entry in jump_scenario["expected_trace"]
        if entry["op"] == "request_jump"
    ]
    assert jump_reasons[0]["ok"] is True and jump_reasons[0]["action"] == "jump"
    assert jump_reasons[1]["reason"] == "aiming"
    assert jump_reasons[2]["reason"] == "crouched"
    assert jump_reasons[3]["reason"] == "traversal"


def test_sector_fixture_rng_and_barrage_match_python() -> None:
    fixture = _load(SECTOR_FIXTURE)
    assert fixture["schema"] == "janus-ww1-sector-parity-v1"
    for case in fixture["rng_cases"]:
        rng = DeterministicRng(int(case["seed"]))
        trace = []
        for op in case["ops"]:
            if op["op"] == "next_u64":
                trace.append({"op": "next_u64", "result": f"{rng.next_u64():016x}"})
            elif op["op"] == "random":
                trace.append({"op": "random", "result": builder._round(rng.random())})
            else:
                stop = int(op["stop"])
                trace.append({"op": "randrange", "stop": stop, "result": rng.randrange(stop)})
        assert trace == case["expected_trace"]
    for case in fixture["barrage_cases"]:
        raw = case["barrage"]
        barrage = BarrageSpec(
            start_ahead_m=raw["start_ahead_m"],
            speed_mps=raw["speed_mps"],
            safety_margin_m=raw["safety_margin_m"],
            lift_offset_seconds=raw.get("lift_offset_seconds", 0.0),
            holds=tuple(
                BarrageHold(item["at_m"], item["hold_seconds"])
                for item in raw.get("holds", [])
            ),
        )
        schedule = sector_rules.build_barrage_schedule(barrage, case["nml_depth_m"])
        actual_schedule = builder.round_deep(
            {
                "start_ahead_m": schedule.start_ahead_m,
                "speed_mps": schedule.speed_mps,
                "lift_target_m": schedule.lift_target_m,
                "lift_offset_seconds": schedule.lift_offset_seconds,
                "segments": [list(segment) for segment in schedule.segments],
                "lift_time_s": schedule.lift_time_s,
                "final_line_m": schedule.final_line_m,
            }
        )
        assert_close(actual_schedule, case["expected_schedule"], case["name"])
        for elapsed, expected in zip(
            case["line_queries"], case["expected_line_results"]
        ):
            assert schedule.line_at(elapsed) == pytest.approx(expected, abs=1e-5)
        for distance, expected in zip(
            case["reach_queries"], case["expected_reach_results"]
        ):
            assert schedule.time_to_reach(distance) == pytest.approx(expected, abs=1e-5)


def test_sector_fixture_scenarios_replay_python_reference() -> None:
    fixture = _load(SECTOR_FIXTURE)
    names = {case["name"] for case in fixture["scenarios"]}
    assert {
        "ww1_over_the_top_assault_british",
        "ww1_over_the_top_assault_german",
        "ww1_stand_to_defense_british",
        "ww1_stand_to_defense_german",
        "assault_with_barrage_holds_wire_cut_and_fail",
        "defense_breach_line_loss_edges",
        "defense_counterattack_wave_snapshot_round_trip",
    } <= names
    for case in fixture["scenarios"]:
        trace = builder.replay_sector_case(case)
        assert_close(trace, case["expected_trace"], f"sector:{case['name']}")
        for entry in trace:
            if entry["op"] == "snapshot_round_trip":
                assert_close(entry["result"]["before"], entry["result"]["after"])
                assert isinstance(entry["result"]["before"]["rng_state"], str)
                assert len(entry["result"]["before"]["rng_state"]) == 16
    for case in fixture["error_cases"]:
        assert _sector_error(case["kind"], case["args"]) == case["expected_error"]
    for side in (BRITISH, GERMAN):
        name = "ww1_over_the_top_assault_british" if side == BRITISH else "ww1_over_the_top_assault_german"
        case = next(item for item in fixture["scenarios"] if item["name"] == name)
        queries = [entry["result"] for entry in case["expected_trace"] if entry["op"] == "query"]
        final = queries[-1]
        assert final["outcome"] == "victory"
        assert final["outcome_reason"] == "relief_handover"
        assert final["waves_spawned"] == 3
        assert final["waves_repelled"] == 3
        assert final["spawn_anchor"]["pos"] == [0.0, 130.0]
        assert final["relief_anchor"]["pos"] == [-60.0, -96.0]


def test_sector_full_mission_timelines_are_side_symmetric() -> None:
    fixture = _load(SECTOR_FIXTURE)
    scenarios = {case["name"]: case for case in fixture["scenarios"]}
    for mission, name_british, name_german in [
        ("ww1_over_the_top", "ww1_over_the_top_assault_british", "ww1_over_the_top_assault_german"),
        ("ww1_stand_to", "ww1_stand_to_defense_british", "ww1_stand_to_defense_german"),
    ]:
        british = scenarios[name_british]
        german = scenarios[name_german]
        assert british["seed"] == german["seed"]
        assert _side_normalize(british["ops"]) == _side_normalize(german["ops"])
        british_trace = british["expected_trace"]
        german_trace = german["expected_trace"]
        for left, right in zip(british_trace, german_trace):
            assert left["op"] == right["op"]
            if left["op"] == "snapshot_round_trip":
                continue
            assert_close(
                _side_normalize(left["result"]),
                _side_normalize(right["result"]),
                f"{mission}:{left['op']}",
            )
        # All 3 counterattack waves spawned and repelled before relief handover.
        final_british = [
            entry["result"] for entry in british_trace if entry["op"] == "query"
        ][-1]
        final_german = [
            entry["result"] for entry in german_trace if entry["op"] == "query"
        ][-1]
        assert final_british["outcome"] == final_german["outcome"] == "victory"
        assert final_british["outcome_reason"] == final_german["outcome_reason"] == "relief_handover"
        assert final_british["time"] == final_german["time"]
        assert final_british["waves_spawned"] == final_german["waves_spawned"] == 3
        assert final_british["waves_repelled"] == final_german["waves_repelled"] == 3
        british_events = _flatten_events(british_trace)
        german_events = _flatten_events(german_trace)
        assert [event["name"] for event in british_events] == [
            event["name"] for event in german_events
        ]
        for left, right in zip(british_events, german_events):
            assert abs(left["time"] - right["time"]) <= 1e-4
        assert len(british_events) >= 12


def _side_normalize(value: Any) -> Any:
    if isinstance(value, str):
        return (
            value.replace("german_empire", "SIDE")
            .replace("british_commonwealth", "SIDE")
            .replace("german_", "SIDE_")
            .replace("british_", "SIDE_")
        )
    if isinstance(value, list):
        return [_side_normalize(item) for item in value]
    if isinstance(value, dict):
        return {
            _side_normalize(str(key)): _side_normalize(item)
            for key, item in value.items()
        }
    return value


def _flatten_events(trace: list[dict[str, Any]]) -> list[dict[str, Any]]:
    events = []
    for entry in trace:
        if entry["op"] == "step":
            events.extend(entry["result"])
    return events
