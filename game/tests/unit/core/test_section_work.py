"""Pure rules tests for Section Work: roles, coverage, scaling, tasks, revive, relief, credits, stores."""

from __future__ import annotations

import copy
import json
from pathlib import Path
from typing import Any, Dict

import pytest

from core import kit_patterns as kp
from core import section_work as sw

ROOT = Path(__file__).resolve().parents[4]
WW1_PATH = ROOT / "game" / "data" / "eras" / "ww1" / "kit_ww1.json"
MISSIONS_PATH = ROOT / "game" / "data" / "eras" / "ww1" / "missions_ww1.json"

WW1 = json.loads(WW1_PATH.read_text(encoding="utf-8"))
MISSIONS = json.loads(MISSIONS_PATH.read_text(encoding="utf-8"))["missions"]
TASKS = {task["id"]: task for task in WW1["crew_tasks"]}


def _mutate(base: Dict[str, Any], path: tuple[Any, ...], value: Any) -> Dict[str, Any]:
    data = copy.deepcopy(base)
    target: Any = data
    for key in path[:-1]:
        target = target[key]
    target[path[-1]] = value
    return data


def test_constants_and_shared_ids() -> None:
    assert sw.BLEEDOUT_SECONDS == 30.0
    assert sw.REVIVE_CHANNEL_STANDARD_S == 4.0
    assert sw.REVIVE_CHANNEL_TRAIT_S == 3.0
    assert sw.REVIVE_HP_COST == 25
    assert sw.REVIVE_HEAL == 50
    assert sw.ABANDON_DOWN_HOLD_S == 3.0
    assert sw.REVIVE_AID_THRESHOLD == 2
    assert len(sw.DEED_IDS) == 13
    assert len(sw.CITATION_IDS) == 5
    assert set(sw.DEED_IDS) >= {"took_strongpoint", "flawless_hold", "saved_ally", "no_one_left_behind"}
    assert set(sw.SCALING_BRACKETS) == set(sw.SCALING_TABLE_KEYS)


def test_derive_roles_and_section_coverage() -> None:
    assert sw.derive_roles({}) == []
    assert sw.derive_roles({"assault": 1.99, "aid": 2.0, "breach": 6.0, "supply": 0.5}) == ["aid", "breach"]
    assert sw.derive_roles({"overwatch": 3, "recon": 2}) == ["overwatch", "recon"]
    with pytest.raises(sw.SectionWorkError):
        sw.derive_roles({"assault": "high"})
    with pytest.raises(sw.SectionWorkError):
        sw.derive_roles([])

    players = [
        {"merc_uuid": "P1", "effective_capabilities": {"assault": 4, "melee": 3}},
        {"id": "P2", "capabilities": {"assault": 5, "aid": 4}},
    ]
    coverage = sw.section_coverage(players)
    assert coverage["advisory"] is True
    assert coverage["blocking"] is False
    assert coverage["player_count"] == 2
    assert coverage["players"] == [
        {"id": "P1", "roles": ["assault", "melee"]},
        {"id": "P2", "roles": ["aid", "assault"]},
    ]
    assert coverage["role_counts"] == {"aid": 1, "assault": 2, "melee": 1}
    default_ids = sw.section_coverage([{"capabilities": {"aid": 2}}])
    assert default_ids["players"][0]["id"] == "P1"
    # Duplicates are allowed (no class caps).
    dup = sw.section_coverage([{"id": "A", "capabilities": {"aid": 3}}, {"id": "B", "capabilities": {"aid": 3}}])
    assert dup["role_counts"] == {"aid": 2}
    with pytest.raises(sw.SectionWorkError):
        sw.section_coverage(["bad"])
    with pytest.raises(sw.SectionWorkError):
        sw.section_coverage([{"capabilities": []}])
    with pytest.raises(sw.SectionWorkError):
        sw.section_coverage([{"capabilities": {"aid": "high"}}])


def test_player_scaling_validation_and_resolution() -> None:
    sw.validate_player_scaling(sw.SCALING_BRACKETS)
    for count in range(1, 8):
        bracket = sw.resolve_scaling(sw.SCALING_BRACKETS, count)
        assert bracket["player_count"] == count
        assert bracket["scaling_bracket"] == count
        assert set(bracket) == {"player_count", "scaling_bracket", *sw.SCALING_BRACKET_FIELDS}
        assert bracket["active_lanes"] >= 1
        assert bracket["frontage"] >= 1
    for bad_count in (0, 8, -1, True, "3", 2.5):
        with pytest.raises(sw.SectionWorkError):
            sw.resolve_scaling(sw.SCALING_BRACKETS, bad_count)
    with pytest.raises(sw.SectionWorkError):
        sw.validate_player_scaling([])
    with pytest.raises(sw.SectionWorkError):
        sw.validate_player_scaling({"1": sw.SCALING_BRACKETS["1"]})
    int_keys = {int(key): value for key, value in sw.SCALING_BRACKETS.items()}
    with pytest.raises(sw.SectionWorkError):
        sw.validate_player_scaling(int_keys)
    for path, value in [
        (("1",), []),
        (("1", "extra"), 1),
        (("1", "active_lanes"), 5),
        (("1", "wave_mult"), 0),
        (("1", "lane_power_mult"), -1),
        (("1", "defender_mult"), 0),
        (("1", "active_lanes"), 0),
        (("1", "frontage"), 0),
        (("1", "extra_parallel_sites"), -1),
        (("2", "wave_mult"), 0.1),
        (("2", "defender_mult"), 0.1),
        (("2", "active_lanes"), 0),
        (("2", "frontage"), 0),
        (("2", "extra_parallel_sites"), -1),
        (("1", "wave_mult"), "fast"),
    ]:
        with pytest.raises(sw.SectionWorkError):
            sw.validate_player_scaling(_mutate(sw.SCALING_BRACKETS, path, value))
    with pytest.raises(sw.SectionWorkError):
        sw.validate_player_scaling({"1": {}, "2": {}})
    missing_field = copy.deepcopy(sw.SCALING_BRACKETS)
    del missing_field["1"]["frontage"]
    with pytest.raises(sw.SectionWorkError):
        sw.validate_player_scaling(missing_field)
    bad_mult = copy.deepcopy(sw.SCALING_BRACKETS)
    bad_mult["1"]["wave_mult"] = "fast"
    with pytest.raises(sw.SectionWorkError):
        sw.validate_player_scaling(bad_mult)
    for field in ("wave_mult", "defender_mult", "active_lanes", "frontage", "extra_parallel_sites"):
        broken = copy.deepcopy(sw.SCALING_BRACKETS)
        broken["2"][field] = broken["1"][field] - 1
        with pytest.raises(sw.SectionWorkError):
            sw.validate_player_scaling(broken)


def test_work_resolution_fast_generic_and_errors() -> None:
    cases = [
        ("hold_lane", {"overwatch": 4.0}, True, 6.0),
        ("hold_lane", {"overwatch": 2.5, "shield": 2.9}, False, 14.0),
        ("assault_point", {"assault": 4.0}, True, 8.0),
        ("breach_obstacle", {"breach": 3.0}, True, 5.0),
        ("call_support", {"signal": 4.0}, True, 4.0),
        ("call_support", {"signal": 3.9}, False, 14.0),
        ("treat_casualty", {"aid": 2.0}, True, 4.0),
        ("treat_casualty", {"aid": 1.9}, False, 18.0),
        ("resupply", {"supply": 2.0}, True, 6.0),
        ("resupply", {}, False, 12.0),
    ]
    for task_id, caps, specialist, seconds in cases:
        resolved = sw.resolve_work(caps, TASKS[task_id])
        assert resolved["task_id"] == task_id
        assert resolved["specialist"] is specialist
        assert resolved["generic"] is (not specialist)
        assert resolved["seconds"] == seconds
        assert resolved["generic_source"] == TASKS[task_id]["generic_source"]
        assert sw.work_seconds(caps, TASKS[task_id]) == seconds
    task = TASKS["hold_lane"]
    with pytest.raises(sw.SectionWorkError):
        sw.resolve_work({}, _mutate(task, ("id",), "missing_task"))
    with pytest.raises(sw.SectionWorkError):
        sw.resolve_work({}, _mutate(task, ("caps",), []))
    with pytest.raises(sw.SectionWorkError):
        sw.resolve_work({}, _mutate(task, ("generic_source",), "magic"))
    with pytest.raises(sw.SectionWorkError):
        sw.resolve_work({}, _mutate(task, ("threshold",), 0))
    with pytest.raises(sw.SectionWorkError):
        sw.resolve_work({}, _mutate(task, ("fast_seconds",), 0))
    with pytest.raises(sw.SectionWorkError):
        sw.resolve_work({}, _mutate(task, ("generic_seconds",), 5.0))
    with pytest.raises(sw.SectionWorkError):
        sw.resolve_work({}, _mutate(task, ("caps",), ["overwatch", ""]))
    with pytest.raises(sw.SectionWorkError):
        sw.resolve_work({"overwatch": "high"}, task)
    with pytest.raises(sw.SectionWorkError):
        sw.resolve_work({}, [])


def test_pin_lane_and_breach_helpers() -> None:
    assert sw.pin_strength([]) == 0.0
    assert sw.pin_strength([{"overwatch": 3.0, "recon": 0.0}]) == 3.0
    assert sw.is_pinned([{"overwatch": 3.0}]) is False
    assert sw.pin_strength([{"overwatch": 3.0}, {"recon": 3.0}]) == 4.0
    assert sw.is_pinned([{"overwatch": 4.0}]) is True
    assert sw.pin_strength([{"overwatch": 0.0, "recon": 5.0}]) == 0.0
    with pytest.raises(sw.SectionWorkError):
        sw.pin_strength(["bad"])
    with pytest.raises(sw.SectionWorkError):
        sw.pin_strength([{"overwatch": "high"}])
    with pytest.raises(sw.SectionWorkError):
        sw.is_pinned([{"overwatch": "high"}])

    assert sw.lane_power({"overwatch": 3, "assault": 2}) == 4.0
    assert sw.lane_power({"shield": 3, "formation": 2, "melee": 3}) == 3.25
    with pytest.raises(sw.SectionWorkError):
        sw.lane_power({"overwatch": "high"})
    with pytest.raises(sw.SectionWorkError):
        sw.lane_power([])

    defenders = [
        {"id": "P2", "capabilities": {"overwatch": 3.0}},
        {"id": "P1", "capabilities": {"overwatch": 3.0}},
    ]
    result = sw.lane_coverage(defenders, [3.0, 3.0], 1.0)
    assert result["lanes"] == [["P1"], ["P2"]]
    assert result["covered"] is True
    assert result["breached"] == [False, False]
    assert result["remaining"] == [0.0, 0.0]
    partial = sw.lane_coverage(defenders, [5.0, 5.0], 1.0)
    assert partial["covered"] is False
    assert partial["breached"] == [True, True]
    assert partial["remaining"] == [2.0, 2.0]
    deficit = sw.lane_coverage(
        [{"id": "P1", "capabilities": {"overwatch": 1.0}}], [4.0, 2.0], 0.5
    )
    assert deficit["covered"] is False
    assert deficit["breached"] == [True, True]
    assert deficit["remaining"] == [3.5, 2.0]
    tie = sw.lane_coverage(
        [
            {"merc_uuid": "B", "effective_capabilities": {"overwatch": 2.0}},
            {"merc_uuid": "A", "capabilities": {"overwatch": 2.0}},
        ],
        [4.0],
    )
    assert tie["lanes"] == [["A", "B"]]
    zero = sw.lane_coverage([{"id": "D1", "capabilities": {"overwatch": 3.0}}], [0.0, 0.0])
    assert zero["lanes"] == [["D1"], []]
    assert zero["covered"] is True
    default_id = sw.lane_coverage([{"capabilities": {"overwatch": 1.0}}], [1.0])
    assert default_id["lanes"] == [["D1"]]
    with pytest.raises(sw.SectionWorkError):
        sw.lane_coverage([], [])
    with pytest.raises(sw.SectionWorkError):
        sw.lane_coverage([], [1.0], 0.0)
    with pytest.raises(sw.SectionWorkError):
        sw.lane_coverage(["bad"], [1.0])
    with pytest.raises(sw.SectionWorkError):
        sw.lane_coverage([{"id": "D1", "capabilities": []}], [1.0])
    with pytest.raises(sw.SectionWorkError):
        sw.lane_coverage([{"id": "D1", "capabilities": {"overwatch": "high"}}], [1.0])
    with pytest.raises(sw.SectionWorkError):
        sw.lane_coverage([], "bad")
    with pytest.raises(sw.SectionWorkError):
        sw.lane_coverage([], [-1.0])

    assert sw.lane_is_breached(0.0) is False
    assert sw.lane_is_breached(0.2) is True
    with pytest.raises(sw.SectionWorkError):
        sw.lane_is_breached("x")
    assert sw.breach_pressure(2.0, 1.5) == 3.0
    assert sw.breach_pressure(-1.0, 2.0) == 0.0
    with pytest.raises(sw.SectionWorkError):
        sw.breach_pressure(1.0, -1.0)
    with pytest.raises(sw.SectionWorkError):
        sw.breach_pressure("1", 1.0)
    assert sw.breach_accumulate(1.25, 2.0, 0.5) == 2.25
    with pytest.raises(sw.SectionWorkError):
        sw.breach_accumulate(-1.0, 1.0, 1.0)
    with pytest.raises(sw.SectionWorkError):
        sw.breach_accumulate(1.0, "deficit", 1.0)


def test_revive_capability_channel_and_validation() -> None:
    medic = {"effective_capabilities": {"aid": 4.0}, "trait_ids": []}
    stretcher = {"effective_capabilities": {"aid": 2.2}, "trait_ids": ["stretcher_bearer"]}
    flag_only = {"effective_capabilities": {"aid": 2.5}, "has_stretcher_bearer": True}
    plain = {"capabilities": {"aid": 1.99}, "trait_ids": []}
    assert sw.revive_capability(medic) is True
    assert sw.revive_capability(stretcher) is True
    assert sw.revive_capability(plain) is False
    assert sw.revive_channel_s(medic) == 4.0
    assert sw.revive_channel_s(stretcher) == 3.0
    assert sw.revive_channel_s(flag_only) == 3.0
    assert sw.revive_channel_s(plain) == 4.0
    assert sw.revive_channel_s({"trait_ids": "bad"}) == 4.0
    profile = sw.revive_profile(stretcher)
    assert profile == {
        "can_revive": True,
        "channel_seconds": 3.0,
        "hp_cost": 25,
        "heal": 50,
        "bleedout_seconds": 30.0,
        "self_revive": False,
        "requires_other": True,
    }
    with pytest.raises(sw.SectionWorkError):
        sw.revive_capability({"effective_capabilities": []})
    with pytest.raises(sw.SectionWorkError):
        sw.revive_capability({"effective_capabilities": {"aid": "high"}})
    with pytest.raises(sw.SectionWorkError):
        sw.revive_profile([])

    reviver = {"id": "P1", "alive": True, "downed": False, "resolved": medic}
    target = {"id": "P2", "alive": True, "downed": True}
    ok = sw.revive_validation(reviver, target)
    assert ok["ok"] is True
    assert ok["reason"] == ""
    assert ok["channel_seconds"] == 4.0
    assert ok["hp_cost"] == 25
    assert ok["heal"] == 50
    assert ok["bleedout_seconds"] == 30.0
    assert ok["self_revive"] is False
    kit_only = {"id": "P1", "resolved": []}
    with pytest.raises(sw.SectionWorkError):
        sw.revive_validation(kit_only, target)
    checks = [
        ({"id": "P2", "resolved": medic}, {"id": "P2", "downed": True}, True, "self_revive_forbidden"),
        ({"id": "P1", "alive": False, "resolved": medic}, target, True, "reviver_dead"),
        ({"id": "P1", "downed": True, "resolved": medic}, target, True, "reviver_down"),
        ({"id": "P1", "resolved": medic}, {"id": "P2", "alive": False, "downed": True}, True, "target_dead"),
        ({"id": "P1", "resolved": medic}, {"id": "P2", "downed": False}, True, "target_not_downed"),
        ({"id": "P1", "resolved": plain}, target, True, "no_aid_capability"),
        ({"id": "P1", "resolved": medic}, target, False, "out_of_range"),
    ]
    for rev, tgt, in_range, reason in checks:
        result = sw.revive_validation(rev, tgt, in_range=in_range)
        assert result["ok"] is False
        assert result["reason"] == reason
    no_ids_ok = sw.revive_validation({"resolved": stretcher}, {"downed": True})
    assert no_ids_ok["ok"] is True
    assert no_ids_ok["channel_seconds"] == 3.0
    using_kit = sw.revive_validation({"id": "P1", "kit": medic}, target)
    assert using_kit["ok"] is True

    effect = sw.apply_revive_effect(30.0, 80.0, 100.0)
    assert effect == {
        "reviver_hp": 5.0,
        "target_hp": 100.0,
        "target_downed": False,
        "target_bleed_remaining": 0.0,
    }
    assert sw.apply_revive_effect(10.0, 10.0, 100.0)["reviver_hp"] == 0.0
    with pytest.raises(sw.SectionWorkError):
        sw.apply_revive_effect("x", 1.0, 100.0)
    assert sw.bleedout_remaining(10.0, 25.5) == 14.5
    assert sw.bleedout_remaining(10.0, 5.0) == 30.0
    assert sw.bleedout_remaining(10.0, 50.0) == 0.0
    assert sw.bleedout_expired(10.0, 40.0) is True
    assert sw.bleedout_expired(10.0, 39.9) is False
    with pytest.raises(sw.SectionWorkError):
        sw.bleedout_remaining("x", 1.0)
    with pytest.raises(sw.SectionWorkError):
        sw.bleedout_expired("x", 1.0)


def test_relief_gate_abandon_down_and_outcomes() -> None:
    solo_in = [{"id": "P1", "alive": True, "connected": True, "in_zone": True}]
    gate = sw.relief_gate(solo_in)
    assert gate == {
        "can_relieve": True,
        "waiting_ids": [],
        "living_count": 1,
        "connected_living_count": 1,
        "all_living_in_zone": True,
    }
    duo = [
        {"id": "P1", "in_zone": True},
        {"id": "P2", "in_zone": False},
    ]
    waiting = sw.relief_gate(duo)
    assert waiting["can_relieve"] is False
    assert waiting["waiting_ids"] == ["P2"]
    dead_or_offline = [
        {"id": "P1", "in_zone": True},
        {"id": "P2", "alive": False, "in_zone": False},
        {"id": "P3", "left_behind": True, "in_zone": False},
        {"id": "P4", "connected": False, "in_zone": False},
    ]
    res = sw.relief_gate(dead_or_offline)
    assert res["can_relieve"] is True
    assert res["living_count"] == 2
    assert res["connected_living_count"] == 1
    assert sw.relief_gate([])["can_relieve"] is False
    with pytest.raises(sw.SectionWorkError):
        sw.relief_gate(["bad"])

    down_scene = [
        {"id": "P1", "alive": True, "connected": True, "in_zone": True},
        {"id": "P2", "alive": True, "connected": True, "downed": True, "in_zone": False},
    ]
    partial = sw.can_abandon_down(down_scene, True, 2.5)
    assert partial["can_abandon"] is False
    assert partial["ready"] is False
    assert partial["remaining_seconds"] == 0.5
    assert partial["downed_ids"] == ["P2"]
    assert partial["left_behind_ids"] == []
    ready = sw.can_abandon_down(down_scene, True, 3.0)
    assert ready["can_abandon"] is True
    assert ready["ready"] is True
    assert ready["remaining_seconds"] == 0.0
    assert ready["left_behind_ids"] == ["P2"]
    assert ready["blockers"] == []
    no_hold = sw.can_abandon_down(down_scene, False, 5.0)
    assert no_hold["can_abandon"] is False
    assert no_hold["blockers"] == ["hold_not_active"]
    no_downed = sw.can_abandon_down([{"id": "P1", "in_zone": True}], True, 3.0)
    assert no_downed["blockers"] == ["no_downed_casualty"]
    no_survivor = sw.can_abandon_down(
        [{"id": "P1", "downed": True, "in_zone": False}], True, 3.0
    )
    assert no_survivor["blockers"] == ["no_living_survivor"]
    survivor_away = sw.can_abandon_down(
        [
            {"id": "P1", "in_zone": False},
            {"id": "P2", "downed": True, "in_zone": False},
        ],
        True,
        3.0,
    )
    assert survivor_away["blockers"] == ["survivors_not_at_relief"]
    only_connected = sw.can_abandon_down(
        [
            {"id": "P1", "connected": False},
            {"id": "P2", "downed": True, "in_zone": False},
        ],
        True,
        3.0,
    )
    assert only_connected["blockers"] == ["no_living_survivor"]
    with pytest.raises(sw.SectionWorkError):
        sw.can_abandon_down(down_scene, True, -1.0)
    with pytest.raises(sw.SectionWorkError):
        sw.can_abandon_down(["bad"], True, 1.0)

    assert sw.relief_outcome(solo_in)["status"] == "relief"
    abandon_out = sw.relief_outcome(down_scene, True, 3.0)
    assert abandon_out["status"] == "abandon_withdraw"
    assert abandon_out["outcome"] == "withdrawn"
    assert abandon_out["left_behind_ids"] == ["P2"]
    assert abandon_out["survivor_ids"] == ["P1"]
    abandon_with_dead = sw.relief_outcome(
        [
            {"id": "P1", "alive": True, "connected": True, "in_zone": True},
            {"id": "P2", "alive": True, "connected": True, "downed": True, "in_zone": False},
            {"id": "P3", "alive": False, "connected": True, "in_zone": False},
            {"id": "P4", "alive": True, "left_behind": True, "in_zone": False},
        ],
        True,
        3.0,
    )
    assert abandon_with_dead["survivor_ids"] == ["P1"]
    wait_out = sw.relief_outcome(down_scene, True, 1.0)
    assert wait_out["status"] == "waiting"
    assert wait_out["outcome"] == ""
    assert wait_out["blockers"] == []
    with pytest.raises(sw.SectionWorkError):
        sw.relief_outcome(["bad"])


def test_credits_citations_and_withdraw_config() -> None:
    events = [
        {"peer_id": "P1", "task_id": "hold_lane", "instance_id": "e1", "units": 1},
        {"peer_id": "P1", "task_id": "hold_lane", "instance_id": "e1", "units": 2},
        {"peer_id": "P1", "task_id": "hold_lane", "instance_id": "e2", "units": 2},
        {"peer_id": "P1", "task_id": "hold_lane", "instance_id": "e3", "units": 2},
        {"peer_id": "P2", "task_id": "call_support", "instance_id": "c1", "units": 5},
        {"peer_id": "P2", "task_id": "call_support", "instance_id": "c2", "units": 1},
        {"peer_id": "P3", "task_id": "treat_casualty", "instance_id": "t1", "units": 0},
    ]
    credits = sw.credits_aggregate(events, ["P1", "P2", "P3", "P4"])
    assert credits["P1"] == {"hold_lane": 4}
    assert credits["P2"] == {"call_support": 2}
    assert credits["P3"] == {}
    assert credits["P4"] == {}
    default_units = sw.credits_aggregate(
        [{"peer_id": "P1", "task_id": "resupply", "instance_id": "a1"}]
    )
    assert default_units == {"P1": {"resupply": 1}}
    with pytest.raises(sw.SectionWorkError):
        sw.credits_aggregate(["bad"])
    with pytest.raises(sw.SectionWorkError):
        sw.credits_aggregate([{"peer_id": "P1", "task_id": "resupply"}])
    with pytest.raises(sw.SectionWorkError):
        sw.credits_aggregate([{"peer_id": "P1", "task_id": "unknown", "instance_id": "x"}])
    with pytest.raises(sw.SectionWorkError):
        sw.credits_aggregate([{"peer_id": "P1", "task_id": "resupply", "instance_id": "x", "units": -1}])
    with pytest.raises(sw.SectionWorkError):
        sw.credits_aggregate([{"peer_id": "", "task_id": "resupply", "instance_id": "x"}])

    assert sw.citations_for({"outcome": "failed", "player_count": 1}) == []
    full = sw.citations_for(
        {
            "outcome": "extracted",
            "player_count": 4,
            "all_living_extracted": True,
            "left_behind_ids": [],
            "wire_cuts": 2,
            "waves_total": 3,
            "waves_repelled": 3,
            "lane_breaches": 0,
            "registered_call": True,
            "revives": 1,
        }
    )
    assert full == ["no_one_left_behind", "wire_and_wire", "held_the_line", "registered_call", "brought_them_in"]
    via_credits = sw.citations_for(
        {
            "outcome": "completed",
            "player_count": 1,
            "all_living_extracted": True,
            "wire_cuts": 0,
            "waves_total": 1,
            "waves_repelled": 1,
            "lane_breaches": 0,
        },
        credits={"P1": {"breach_obstacle": 2}},
    )
    assert "no_one_left_behind" not in via_credits
    assert "wire_and_wire" in via_credits
    assert "held_the_line" in via_credits
    with pytest.raises(sw.SectionWorkError):
        sw.citations_for([])

    withdraw = MISSIONS["ww1_over_the_top"]["withdraw"]
    sw.validate_withdraw_config(withdraw)
    with pytest.raises(sw.SectionWorkError):
        sw.validate_withdraw_config([])
    for path, value in [
        (("team_relief", "requires_all_living"), False),
        (("team_relief", "allow_single_yank"), True),
        (("abandon_down", "hold_seconds"), 2.0),
        (("abandon_down", "downed_outcome"), "dead"),
        (("abandon_down", "no_auto_abandon"), False),
        (("abandon_down", "permadeath"), False),
        (("disconnect_freeze",), False),
        (("late_join_rejected",), False),
        (("extra",), True),
    ]:
        with pytest.raises(sw.SectionWorkError):
            sw.validate_withdraw_config(_mutate(withdraw, path, value))
    with pytest.raises(sw.SectionWorkError):
        sw.validate_withdraw_config(_mutate(withdraw, ("team_relief",), []))
    with pytest.raises(sw.SectionWorkError):
        sw.validate_withdraw_config(_mutate(withdraw, ("abandon_down",), {}))


def test_field_store_validation_and_use() -> None:
    assembly = MISSIONS["ww1_over_the_top"]["field_stores"][0]
    sw.validate_field_store(assembly, WW1)
    no_task = copy.deepcopy(assembly)
    del no_task["items"][0]["task_id"]
    sw.validate_field_store(no_task, WW1)
    sw.validate_field_stores(MISSIONS["ww1_over_the_top"]["field_stores"], WW1, ["british_commonwealth", "german_empire"])
    use = sw.field_store_use(assembly, "wire_cutters", "british_commonwealth", WW1)
    assert use["ok"] is True
    assert use["use_seconds"] == 9.0
    assert use["task_id"] == "breach_obstacle"
    assert use["source"] == "field_store"
    assert use["capabilities"] == {"breach": 2}
    assert use["label"] == "Wire Cutters"
    missing = sw.field_store_use(assembly, "bandolier", "british_commonwealth", WW1)
    assert missing == {"ok": False, "reason": "not_in_store", "item_id": "bandolier"}
    unknown = sw.field_store_use(assembly, "missing_item", "british_commonwealth", WW1)
    assert unknown == {"ok": False, "reason": "unknown_item", "item_id": "missing_item"}
    unknown_side = sw.field_store_use(assembly, "wire_cutters", "other", WW1)
    assert unknown_side == {"ok": False, "reason": "unknown_side", "item_id": "wire_cutters"}
    wrong_side_item = sw.field_store_use(
        assembly, "smle_no1_mk3", "german_empire", WW1
    )
    assert wrong_side_item == {"ok": False, "reason": "wrong_side", "item_id": "smle_no1_mk3"}
    bad_manifest = copy.deepcopy(WW1)
    bad_manifest["items"] = []
    with pytest.raises(sw.SectionWorkError):
        sw.field_store_use(assembly, "wire_cutters", "british_commonwealth", bad_manifest)
    with pytest.raises(sw.SectionWorkError):
        sw.field_store_use({"items": "bad"}, "wire_cutters", "british_commonwealth", WW1)
    with pytest.raises(sw.SectionWorkError):
        sw.field_store_use({"items": ["bad"]}, "wire_cutters", "british_commonwealth", WW1)
    assert sw.field_store_use(assembly, "wire_cutters", "british_commonwealth", {"items": {}})["reason"] == "unknown_item"
    bad_sides = copy.deepcopy(WW1)
    bad_sides["sides"] = "bad"
    assert sw.field_store_use(assembly, "wire_cutters", "british_commonwealth", bad_sides)["reason"] == "unknown_side"
    bad_item_sides = copy.deepcopy(WW1)
    bad_item_sides["items"]["wire_cutters"]["sides"] = "british_commonwealth"
    assert sw.field_store_use(assembly, "wire_cutters", "british_commonwealth", bad_item_sides)["reason"] == "wrong_side"

    mutations = [
        (("id",), ""),
        (("label",), ""),
        (("anchor_id",), ""),
        (("side_selector",), "any"),
        (("items",), []),
        (("items", 0, "item_id"), ""),
        (("items", 0, "item_id"), "demolition_satchel"),
        (("items", 0, "uses"), 0),
        (("items", 0, "use_seconds"), 0),
        (("items", 0, "task_id"), "missing_task"),
        (("items", 0, "extra"), 1),
        (("items", 1, "item_id"), "wire_cutters"),
    ]
    for path, value in mutations:
        with pytest.raises(sw.SectionWorkError):
            sw.validate_field_store(_mutate(assembly, path, value), WW1)
    with pytest.raises(sw.SectionWorkError):
        sw.validate_field_store([], WW1)
    with pytest.raises(sw.SectionWorkError):
        sw.validate_field_store("bad", WW1)
    for path, value in [
        (("items", 0, "item_id"), "missing_item"),
        (("items", 0, "item_id"), "smle_no1_mk3"),
    ]:
        bad = _mutate(assembly, path, value)
        with pytest.raises(sw.SectionWorkError):
            sw.validate_field_store(
                bad, WW1, ["british_commonwealth", "german_empire"]
            )
    with pytest.raises(sw.SectionWorkError):
        sw.validate_field_store(assembly, WW1, ["french"])
    bad_era_manifest = copy.deepcopy(WW1)
    bad_era_manifest["items"]["wire_cutters"]["era_id"] = "other"
    with pytest.raises(sw.SectionWorkError):
        sw.validate_field_store(assembly, bad_era_manifest)
    with pytest.raises(sw.SectionWorkError):
        sw.validate_field_stores([], WW1)
    with pytest.raises(sw.SectionWorkError):
        sw.validate_field_stores([assembly, assembly], WW1)
    with pytest.raises(sw.SectionWorkError):
        sw.validate_field_stores([assembly, assembly, assembly], WW1)
    bad_items_manifest = copy.deepcopy(WW1)
    bad_items_manifest["items"] = []
    with pytest.raises(sw.SectionWorkError):
        sw.validate_field_store(assembly, bad_items_manifest)
    bad_entry_shape = copy.deepcopy(assembly)
    bad_entry_shape["items"][0] = []
    with pytest.raises(sw.SectionWorkError):
        sw.validate_field_store(bad_entry_shape, WW1)
    no_uses = copy.deepcopy(assembly)
    del no_uses["items"][0]["uses"]
    with pytest.raises(sw.SectionWorkError):
        sw.validate_field_store(no_uses, WW1)
    with pytest.raises(sw.SectionWorkError):
        sw.validate_field_store(assembly, [])
