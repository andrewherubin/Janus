"""Unit tests - deterministic WW1 trench sector and mission rules."""

from __future__ import annotations

import copy
import json
from pathlib import Path

import pytest
from core import ww1_sector as sector_rules
from core.ww1_sector import (
    ActiveSectorAction,
    BarrageHold,
    BarrageSchedule,
    BarrageSpec,
    DeterministicRng,
    MissionDefinition,
    ObjectiveState,
    SectorActionResult,
    SectorDefinition,
    SectorEvent,
    SectorState,
    build_barrage_schedule,
    mission_from_data,
    sector_from_data,
)

ROOT = Path(__file__).resolve().parents[4]
SECTOR_PATH = ROOT / "game" / "data" / "eras" / "ww1" / "sector_ancre_juniper.json"
MISSIONS_PATH = ROOT / "game" / "data" / "eras" / "ww1" / "missions_ww1.json"
BRITISH = "british_commonwealth"
GERMAN = "german_empire"
ASSAULT = "ww1_over_the_top"
DEFENSE = "ww1_stand_to"


def _sector_data():
    return json.loads(SECTOR_PATH.read_text(encoding="utf-8"))


def _missions_doc():
    return json.loads(MISSIONS_PATH.read_text(encoding="utf-8"))


def _mission_dict(mission_id=ASSAULT, doc=None):
    data = doc if doc is not None else _missions_doc()
    return copy.deepcopy(data["missions"][mission_id])


def _state(side=BRITISH, mission_id=ASSAULT, seed=42, sector=None, mission=None):
    sector_data = copy.deepcopy(sector) if sector is not None else _sector_data()
    mission_data = (
        copy.deepcopy(mission) if mission is not None else _mission_dict(mission_id)
    )
    return SectorState.from_data(sector_data, mission_data, player_side=side, seed=seed)


def _drive_assault_to_assault_phase(state):
    state.step(40.0 + state.barrage_lift_time_seconds + 0.01)
    assert state.phase == "assault"


def _complete_assault_objectives(state):
    for objective in state.objectives:
        if objective.kind == "bomb_dugout":
            result = state.begin_dugout_charge(objective.target_id)
            assert result.ok
            state.step(3.0)
            state.step(3.0)
        else:
            result = state.begin_node_action(objective.target_id)
            assert result.ok
            state.step(result.duration)
    state.step(0.0)
    assert state.objectives_complete() is True


class TestDeterministicRng:
    def test_repeatable_and_seedable(self):
        a = DeterministicRng(7)
        b = DeterministicRng(7)
        c = DeterministicRng(8)
        seq_a = [a.next_u64() for _ in range(5)]
        seq_b = [b.next_u64() for _ in range(5)]
        seq_c = [c.next_u64() for _ in range(5)]
        assert seq_a == seq_b
        assert seq_a != seq_c
        assert all(isinstance(value, int) and 0 <= value < (1 << 64) for value in seq_a)
        assert DeterministicRng(-1).state == ((1 << 64) - 1)

    def test_random_choice_and_validation(self):
        rng = DeterministicRng(3)
        for _ in range(20):
            value = rng.random()
            assert 0.0 <= value < 1.0
        assert rng.choice(["a", "b", "c"]) in ("a", "b", "c")
        assert rng.randrange(1) == 0
        with pytest.raises(ValueError):
            rng.randrange(0)
        with pytest.raises(ValueError):
            rng.randrange(-2)
        with pytest.raises(ValueError):
            rng.randrange(True)
        with pytest.raises(ValueError):
            rng.choice([])

    def test_state_restore(self):
        rng = DeterministicRng(11)
        rng.next_u64()
        saved = rng.state
        expected = [rng.next_u64() for _ in range(3)]
        restored = DeterministicRng(saved)
        assert [restored.next_u64() for _ in range(3)] == expected


class TestDefinitionLookups:
    def test_sector_definition_lookups(self):
        sector = sector_from_data(_sector_data())
        assert sector.id == "juniper_pocket"
        assert sector.map_id == "ancre_trois_tilleuls"
        assert sector.node_by_id("british_front_line").role == "front_line"
        assert sector.node_for("front_line", BRITISH).id == "british_front_line"
        assert sector.dugout_by_id("german_front_dugout").role == "front_dugout"
        assert sector.dugout_for("front_dugout", GERMAN).id == "german_front_dugout"
        assert sector.wire_by_id("british_wire_north").gap_kind == "shell_cut"
        assert len(sector.wires_for_side(GERMAN)) == 2
        assert sector.lane_for("sap_head", BRITISH).kind == "sap"
        assert len(sector.crater_lanes) == 2
        assert len(sector.landmarks) == 10
        with pytest.raises(ValueError):
            sector.node_by_id("missing")
        with pytest.raises(ValueError):
            sector.node_for("front_line", "french")
        with pytest.raises(ValueError):
            sector.dugout_by_id("missing")
        with pytest.raises(ValueError):
            sector.dugout_for("front_dugout", "french")
        with pytest.raises(ValueError):
            sector.wire_by_id("missing")
        with pytest.raises(ValueError):
            sector.lane_for("sap_head", "french")

    def test_mission_definition_parsing(self, ):
        assault = mission_from_data(_mission_dict(ASSAULT))
        defense = mission_from_data(_mission_dict(DEFENSE))
        assert assault.kind == "assault"
        assert assault.side_selectable is True
        assert len(assault.objectives) == 5
        assert len(assault.phase_plan) == 6
        assert assault.phase_plan[1].trigger == "barrage_lift"
        assert assault.barrage is not None
        assert assault.barrage.speed_mps == 1.05
        assert defense.kind == "defense"
        assert defense.barrage is None
        assert defense.phase_plan[1].duration_seconds == 180.0
        assert defense.phase_plan[3].waves[0].size == 6


class TestBarrageSchedule:
    def test_linear_schedule_and_queries(self):
        barrage = BarrageSpec(start_ahead_m=25.0, speed_mps=1.05, safety_margin_m=15.0, lift_offset_seconds=2.0)
        schedule = build_barrage_schedule(barrage, 180.0)
        assert schedule.lift_target_m == pytest.approx(165.0)
        lift_reach_time = (165.0 - 25.0) / 1.05
        assert schedule.lift_time_s == pytest.approx(lift_reach_time + 2.0)
        assert schedule.final_line_m == pytest.approx(165.0 + 2.0 * 1.05)
        assert schedule.time_to_reach(25.0) == 0.0
        assert schedule.time_to_reach(10.0) == 0.0
        assert schedule.time_to_reach(100.0) == pytest.approx((100.0 - 25.0) / 1.05)
        assert schedule.time_to_reach(170.0) == pytest.approx(
            schedule.lift_time_s + (170.0 - schedule.final_line_m) / 1.05
        )
        assert schedule.line_at(-1.0) == 25.0
        assert schedule.line_at(0.0) == 25.0
        assert schedule.line_at(10.0) == pytest.approx(25.0 + 10.5)
        assert schedule.line_at(schedule.lift_time_s) == pytest.approx(schedule.final_line_m)
        assert schedule.line_at(999.0) == pytest.approx(schedule.final_line_m)

    def test_offset_zero_and_holds(self):
        no_offset = BarrageSpec(start_ahead_m=10.0, speed_mps=2.0, safety_margin_m=5.0, lift_offset_seconds=0.0)
        schedule = build_barrage_schedule(no_offset, 100.0)
        assert schedule.lift_time_s == pytest.approx(42.5)
        assert schedule.final_line_m == pytest.approx(95.0)
        assert schedule.line_at(schedule.lift_time_s) == pytest.approx(95.0)

        with_holds = BarrageSpec(
            start_ahead_m=25.0,
            speed_mps=1.05,
            safety_margin_m=15.0,
            lift_offset_seconds=2.0,
            holds=(BarrageHold(80.0, 10.0), BarrageHold(120.0, 5.0)),
        )
        held = build_barrage_schedule(with_holds, 180.0)
        arrive_80 = (80.0 - 25.0) / 1.05
        leave_80 = arrive_80 + 10.0
        arrive_120 = leave_80 + (120.0 - 80.0) / 1.05
        leave_120 = arrive_120 + 5.0
        lift_reach = leave_120 + (165.0 - 120.0) / 1.05
        assert held.lift_time_s == pytest.approx(lift_reach + 2.0)
        assert held.time_to_reach(80.0) == pytest.approx(arrive_80)
        assert held.time_to_reach(80.0) == pytest.approx(arrive_80)
        assert held.line_at(arrive_80 + 5.0) == pytest.approx(80.0)
        assert held.line_at(leave_120 + 1.0) == pytest.approx(120.0 + 1.05)
        assert held.time_to_reach(90.0) == pytest.approx(leave_80 + (10.0) / 1.05)
        assert held.time_to_reach(130.0) == pytest.approx(leave_120 + (10.0) / 1.05)

    def test_zero_hold_seconds_segment(self):
        barrage = BarrageSpec(
            start_ahead_m=10.0,
            speed_mps=2.0,
            safety_margin_m=5.0,
            holds=(BarrageHold(50.0, 0.0),),
        )
        schedule = build_barrage_schedule(barrage, 100.0)
        assert schedule.line_at(schedule.time_to_reach(50.0)) == pytest.approx(50.0)

    def test_direct_schedule_edge_segments(self):
        zero_segment = BarrageSchedule(
            start_ahead_m=0.0,
            speed_mps=1.0,
            lift_target_m=20.0,
            lift_offset_seconds=0.0,
            segments=((0.5, 0.5, 10.0, 10.0),),
            lift_time_s=1.0,
            final_line_m=10.0,
        )
        assert zero_segment.line_at(0.5) == 10.0
        assert zero_segment.line_at(0.25) == 10.0
        empty_segments = BarrageSchedule(
            start_ahead_m=10.0,
            speed_mps=1.0,
            lift_target_m=20.0,
            lift_offset_seconds=0.0,
            segments=(),
            lift_time_s=10.0,
            final_line_m=20.0,
        )
        assert empty_segments.line_at(1.0) == 20.0

    def test_invalid_geometry(self):
        with pytest.raises(ValueError):
            build_barrage_schedule(
                BarrageSpec(start_ahead_m=10.0, speed_mps=1.0, safety_margin_m=0.0), 0.0
            )
        with pytest.raises(ValueError):
            build_barrage_schedule(
                BarrageSpec(start_ahead_m=90.0, speed_mps=1.0, safety_margin_m=20.0), 100.0
            )
        with pytest.raises(ValueError):
            build_barrage_schedule(
                BarrageSpec(
                    start_ahead_m=10.0,
                    speed_mps=1.0,
                    safety_margin_m=0.0,
                    holds=(BarrageHold(10.0, 1.0),),
                ),
                100.0,
            )
        with pytest.raises(ValueError):
            build_barrage_schedule(
                BarrageSpec(
                    start_ahead_m=10.0,
                    speed_mps=1.0,
                    safety_margin_m=0.0,
                    holds=(BarrageHold(100.0, 1.0),),
                ),
                100.0,
            )


class TestStateConstructionAndQueries:
    def test_init_validation_errors(self):
        with pytest.raises(ValueError):
            _state(side="french")
        mission = _mission_dict(ASSAULT)
        mission["player_sides"] = [GERMAN]
        with pytest.raises(ValueError):
            _state(mission=mission)
        mission = _mission_dict(ASSAULT)
        mission["side_selectable"] = False
        with pytest.raises(ValueError):
            _state(mission=mission)
        mission = _mission_dict(ASSAULT)
        mission["sector_id"] = "other"
        with pytest.raises(ValueError):
            _state(mission=mission)
        mission = _mission_dict(ASSAULT)
        mission["anchor_side"] = GERMAN
        with pytest.raises(ValueError):
            _state(mission=mission)
        mission = _mission_dict(ASSAULT)
        mission["phase_plan"] = []
        with pytest.raises(ValueError):
            _state(mission=mission)
        mission = _mission_dict(ASSAULT)
        mission.pop("barrage")
        with pytest.raises(ValueError):
            _state(mission=mission)
        mission = _mission_dict(DEFENSE)
        mission["phase_plan"][1] = {"phase": "assault", "trigger": "barrage_lift"}
        with pytest.raises(ValueError):
            _state(mission=mission)
        mission = _mission_dict(ASSAULT)
        mission["objectives"][0]["role"] = "missing_role"
        with pytest.raises(ValueError):
            _state(mission=mission)
        mission = _mission_dict(ASSAULT)
        mission["objectives"][0]["side_selector"] = "nobody"
        with pytest.raises(ValueError):
            _state(mission=mission)
        sector = _sector_data()
        for node in sector["trench_nodes"]:
            if node["id"] == "german_front_line":
                node["pos"] = [0, 90]
        with pytest.raises(ValueError):
            _state(sector=sector)
        with pytest.raises(ValueError):
            SectorState._opponent("french")

    def test_initial_queries_and_side_symmetry(self):
        british = _state(BRITISH, ASSAULT, seed=5)
        german = _state(GERMAN, ASSAULT, seed=5)
        for state in (british, german):
            assert state.phase == "prep"
            assert state.time == 0.0
            assert state.phase_elapsed == 0.0
            assert state.outcome == ""
            assert state.is_finished() is False
            assert state.is_victory() is False
            assert state.is_loss() is False
            assert state.barrage_active is False
            assert state.barrage_line_m == 0.0
            assert state.barrage_lift_time_seconds == pytest.approx(135.3333333, rel=1e-5)
            assert state.active_action_kind == ""
            assert state.relief_remaining() == 0.0
            assert state.time_limit_remaining() == pytest.approx(900.0)
            assert state.node_status("unknown_node") == "held"
            assert state.dugout_status("unknown_dugout") == "intact"
            assert len(state.active_wire_ids()) == 2
            assert state.wire_status(state.active_wire_ids()[0]) == "pending"
            with pytest.raises(ValueError):
                state.wire_status("missing_wire")
        assert british.spawn_anchor()["pos"] == german.spawn_anchor()["pos"]
        assert british.spawn_anchor()["yaw"] == german.spawn_anchor()["yaw"]
        assert british.spawn_anchor()["pos"] == [0.0, 130.0]
        assert british.spawn_anchor()["yaw"] == 180.0
        assert british.relief_anchor()["pos"] == german.relief_anchor()["pos"]
        assert british.relief_anchor()["yaw"] == german.relief_anchor()["yaw"]
        assert british.relief_anchor()["pos"] == [-60.0, -96.0]
        assert british.relief_anchor()["yaw"] == 0.0
        assert british.extraction_anchor()["pos"] == [0.0, 130.0]
        assert british.extraction_anchor()["radius_m"] == pytest.approx(9.0)
        assert british.extraction_anchor()["label"] == "Rear Staging Aid Post"
        assert british.extraction_anchor()["pos"] == german.extraction_anchor()["pos"]
        assert british.extraction_ready() is False
        for b_obj, g_obj in zip(british.objectives, german.objectives):
            if b_obj.kind == "bomb_dugout":
                assert b_obj.target_id != g_obj.target_id
                b_entry = british.sector.dugout_by_id(b_obj.target_id).entry_pos
                g_entry = german.sector.dugout_by_id(g_obj.target_id).entry_pos
                assert british._transform_point(b_entry) == german._transform_point(g_entry)
                continue
            b_node = british.node_in_player_frame(british.sector.node_by_id(b_obj.target_id))
            g_node = german.node_in_player_frame(german.sector.node_by_id(g_obj.target_id))
            assert b_node["pos"] == g_node["pos"]
            assert b_node["yaw"] == g_node["yaw"]
            assert b_obj.target_id != g_obj.target_id
        assert british.objectives_complete() is False
        assert british.wire_status("german_wire_north") == "pending"
        assert british.wire_status("german_wire_south") == "intact"

    def test_defense_initial_wire_states_and_lookup_helpers(self):
        state = _state(BRITISH, DEFENSE)
        assert state.phase == "prep"
        assert state.barrage_active is False
        assert state.barrage_line_m == 0.0
        assert state.barrage_lift_time_seconds == 0.0
        assert set(state.active_wire_ids()) == {"british_wire_north", "british_wire_south"}
        assert state.wire_status("british_wire_north") == "open"
        assert state.wire_status("british_wire_south") == "intact"
        assert state.objectives_complete() is True
        state.resolve_side("own")
        state.resolve_side("enemy")
        with pytest.raises(ValueError):
            state.resolve_side("bad")
        lane = state.sector.lane_for("sap_head", GERMAN)
        transformed = state.lane_in_player_frame(lane)
        assert transformed["pos"] == [-15.0, -55.0]
        assert transformed["yaw"] == 0.0
        assert state.lane_in_player_frame(state.sector.lane_for("sap_head", BRITISH))["pos"] == [15.0, 55.0]

    def test_assault_without_barrage_opens_shell_cut_wires(self):
        mission = _mission_dict(ASSAULT)
        mission.pop("barrage")
        mission["phase_plan"] = [
            {"phase": "prep", "duration_seconds": 10.0},
            {"phase": "assault", "trigger": "objectives_complete", "max_seconds": 100.0},
            {"phase": "consolidate", "duration_seconds": 5.0},
            {"phase": "counterattack", "warning_seconds": 1.0, "waves": []},
            {"phase": "relief", "duration_seconds": 5.0},
        ]
        state = _state(BRITISH, mission=mission)
        assert state.wire_status("german_wire_north") == "open"
        assert state.wire_status("german_wire_south") == "intact"
        assert state.barrage_line_m == 0.0

    def test_single_point_wire_polyline_midpoint(self):
        sector = _sector_data()
        for wire in sector["wire_belts"]:
            if wire["id"] == "german_wire_north":
                wire["polyline"] = [[-60, -60]]
        state = _state(BRITISH, ASSAULT, sector=sector)
        assert state.wire_status("german_wire_north") == "pending"


class TestAssaultFlowAndInteractions:
    def test_phase_clock_and_barrage_progression(self):
        state = _state(BRITISH, ASSAULT, seed=9)
        first = state.step(0.0)
        assert [(event.time, event.name) for event in first] == [(0.0, "phase_started")]
        assert state.step(0.0) == []
        events = state.step(40.0)
        assert [event.name for event in events] == ["phase_changed", "zero_hour"]
        assert state.phase == "barrage"
        assert state.barrage_active is True
        assert state.barrage_line_m == pytest.approx(25.0)
        state.step(10.0)
        assert state.barrage_line_m == pytest.approx(25.0 + 10.0 * 1.05)
        events = state.step(140.0)
        names = [event.name for event in events]
        assert "wire_gap_open" in names
        assert "barrage_lift" in names
        assert state.phase == "assault"
        assert state.barrage_active is False
        assert state.barrage_line_m == pytest.approx(167.1)
        assert state.wire_status("german_wire_north") == "open"
        assert state.wire_status("german_wire_south") == "intact"

    def test_wire_cut_and_action_blocks(self):
        state = _state(BRITISH, ASSAULT, seed=1)
        assert state.begin_wire_cut("german_wire_north").reason == "wrong_phase"
        assert state.begin_node_action("german_front_bay_1").reason == "wrong_phase"
        assert state.begin_dugout_charge("german_front_dugout").reason == "wrong_phase"
        state.step(50.0)
        assert state.begin_wire_cut("german_wire_north").reason == "shell_cut_pending"
        assert state.begin_wire_cut("missing").reason == "unknown_wire"
        start = state.begin_wire_cut("german_wire_south")
        assert start.ok is True
        assert start.duration == pytest.approx(9.0)
        assert state.begin_wire_cut("german_wire_south").reason == "busy"
        cancelled = state.cancel_action()
        assert cancelled.ok is True
        assert cancelled.action == "cancel"
        assert cancelled.reason == "wire_cut"
        assert state.wire_status("german_wire_south") == "intact"
        assert state.cancel_action().reason == "no_action"
        with pytest.raises(ValueError):
            state.begin_wire_cut("german_wire_south", cut_seconds=0.0)
        with pytest.raises(ValueError):
            state.begin_wire_cut("german_wire_south", cut_seconds="fast")
        override = state.begin_wire_cut("german_wire_south", cut_seconds=4.0)
        assert override.ok is True
        assert override.duration == pytest.approx(4.0)
        events = state.step(4.0)
        assert [event.name for event in events] == ["wire_gap_open"]
        assert events[0].time == pytest.approx(54.0)
        assert events[0].data == {"wire_id": "german_wire_south", "cause": "cut"}
        assert state.wire_status("german_wire_south") == "open"
        assert state.begin_wire_cut("german_wire_south").reason == "already_open"

    def test_shell_cut_wire_opens_on_barrage_and_lift_fallback(self):
        state = _state(BRITISH, ASSAULT)
        events = state.step(40.0 + 119.0)
        assert "wire_gap_open" not in [event.name for event in events]
        events = state.step(0.1)
        opens = [event for event in events if event.name == "wire_gap_open"]
        assert len(opens) == 1
        assert opens[0].data["cause"] == "barrage"
        assert state.wire_status("german_wire_north") == "open"

        sector = _sector_data()
        for wire in sector["wire_belts"]:
            if wire["id"] == "german_wire_north":
                wire["polyline"] = [[-60, -80]]
        late = _state(BRITISH, ASSAULT, sector=sector)
        late.step(40.0)
        lift_events = late.step(140.0)
        opens = [event for event in lift_events if event.name == "wire_gap_open"]
        assert len(opens) == 1
        assert opens[0].data["cause"] == "barrage_lift"
        assert late.wire_status("german_wire_north") == "open"

    def test_node_capture_strongpoint_and_dugout_actions(self):
        state = _state(BRITISH, ASSAULT)
        _drive_assault_to_assault_phase(state)
        objectives = {obj.role: obj for obj in state.objectives}
        assert state.begin_node_action("missing_node").reason == "not_objective"
        bay = state.begin_node_action(objectives["front_bay_1"].target_id)
        assert bay.ok is True
        assert bay.duration == pytest.approx(30.0)
        assert state.begin_node_action(objectives["front_bay_1"].target_id).reason == "busy"
        assert state.step(10.0) == []
        assert state.node_status(objectives["front_bay_1"].target_id) == "held"
        events = state.step(20.0)
        assert [event.name for event in events] == ["node_cleared", "node_captured"]
        assert state.node_status(objectives["front_bay_1"].target_id) == "captured"
        assert state.objective_done(objectives["front_bay_1"]) is True
        assert state.begin_node_action(objectives["front_bay_1"].target_id).reason == "already_captured"

        strong = state.begin_node_action(objectives["front_strongpoint"].target_id)
        assert strong.duration == pytest.approx(50.0)
        clear_events = state.step(38.0)
        assert [event.name for event in clear_events] == ["node_cleared"]
        assert state.node_status(objectives["front_strongpoint"].target_id) == "cleared"
        capture_events = state.step(12.0)
        assert [event.name for event in capture_events] == ["node_captured"]
        assert state.node_status(objectives["front_strongpoint"].target_id) == "captured"

        assert state.begin_dugout_charge("missing_dugout").reason == "not_objective"
        charge = state.begin_dugout_charge(objectives["front_dugout"].target_id)
        assert charge.ok is True
        assert charge.duration == pytest.approx(3.0)
        assert state.begin_dugout_charge(objectives["front_dugout"].target_id).reason == "busy"
        plant_events = state.step(3.0)
        assert [event.name for event in plant_events] == ["dugout_charge_planted"]
        assert state.dugout_status(objectives["front_dugout"].target_id) == "charge_planted"
        assert state.begin_dugout_charge(objectives["front_dugout"].target_id).reason == "already_planted"
        boom_events = state.step(3.0)
        assert [event.name for event in boom_events] == ["dugout_detonated"]
        assert state.dugout_status(objectives["front_dugout"].target_id) == "destroyed"
        assert state.begin_dugout_charge(objectives["front_dugout"].target_id).reason == "already_destroyed"
        assert state.objective_done(objectives["front_dugout"]) is True

    def test_action_cancel_for_node_and_dugout(self):
        state = _state(BRITISH, ASSAULT)
        _drive_assault_to_assault_phase(state)
        objectives = {obj.role: obj for obj in state.objectives}
        node_id = objectives["front_bay_2"].target_id
        state.begin_node_action(node_id)
        state.step(5.0)
        assert state.node_status(node_id) == "held"
        cancelled = state.cancel_action()
        assert cancelled.ok is True
        assert state.node_status(node_id) == "held"
        assert state.active_action_kind == ""
        dugout_id = objectives["front_dugout"].target_id
        state.begin_dugout_charge(dugout_id)
        state.step(1.0)
        state.cancel_action()
        assert state.dugout_status(dugout_id) == "intact"
        state.step(5.0)
        assert state.dugout_status(dugout_id) == "intact"

    def test_full_assault_victory_and_counterattack_events(self):
        state = _state(BRITISH, ASSAULT, seed=42)
        _drive_assault_to_assault_phase(state)
        _complete_assault_objectives(state)
        assert state.phase == "consolidate"
        consolidate_events = state.step(20.0)
        assert state.phase == "counterattack"
        warning = [event for event in consolidate_events if event.name == "counterattack_warning"]
        assert len(warning) == 1
        assert warning[0].data == {"waves": 3, "warning_seconds": 18.0}
        events = state.step(18.0)
        spawns = [event for event in events if event.name == "wave_spawned"]
        assert len(spawns) == 1
        assert spawns[0].data["index"] == 0
        assert spawns[0].data["size"] == 4
        assert spawns[0].data["side"] == GERMAN
        assert len(spawns[0].data["lanes"]) == 4
        assert state.wave_lane_picks(0) == tuple(spawns[0].data["lanes"])
        assert all(lane.startswith("german_") for lane in state.wave_lane_picks(0))
        assert state.waves_spawned == 1
        assert state.waves_repelled == 0
        wave_zero_time = state.time
        later = state.step(190.0)
        wave_events = [
            (round(event.time - wave_zero_time, 3), event.name, event.data.get("index"))
            for event in later
            if event.name.startswith("wave_")
        ]
        assert wave_events == [
            (44.0, "wave_repelled", 0),
            (68.0, "wave_spawned", 1),
            (120.0, "wave_repelled", 1),
            (140.0, "wave_spawned", 2),
            (178.0, "wave_repelled", 2),
        ]
        assert state.phase == "relief"
        assert state.waves_spawned == 3
        assert state.waves_repelled == 3
        assert state.relief_remaining() > 0.0
        relief_arrived = [event for event in later if event.name == "relief_arrived"]
        assert len(relief_arrived) == 1
        assert relief_arrived[0].data["node_id"] == "german_front_strongpoint"
        assert relief_arrived[0].data["pos"] == [-60.0, -96.0]
        assert state.extraction_ready() is True
        # Relief phase alone does not auto-complete: the player must reach the
        # rear-staging extraction point.
        state.step(20.0)
        assert state.phase == "relief"
        assert state.outcome == ""
        assert state.is_finished() is False
        result = state.complete_extraction()
        assert result.ok is True
        assert result.action == "extract"
        assert state.outcome == "victory"
        assert state.outcome_reason == "relief_handover"
        assert state.is_victory() is True
        assert state.is_finished() is True
        assert state.relief_remaining() == 0.0
        assert state.time_limit_remaining() > 0.0
        finish = state.step(0.0)
        ended = [event for event in finish if event.name == "mission_ended"]
        assert len(ended) == 1
        assert ended[0].data == {"outcome": "victory", "reason": "relief_handover"}
        assert state.complete_extraction().reason == "already_finished"
        frozen_time = state.time
        assert state.step(10.0) == []
        assert state.time == frozen_time

    def test_complete_extraction_requires_relief_phase(self):
        state = _state(BRITISH, ASSAULT)
        result = state.complete_extraction()
        assert result.ok is False
        assert result.reason == "not_in_relief"
        state.fail_mission("done")
        assert state.complete_extraction().reason == "already_finished"

    def test_relief_remaining_decreases(self):
        state = _state(BRITISH, DEFENSE)
        state.step(611.0)
        assert state.phase == "relief"
        assert state.relief_remaining() == pytest.approx(60.0)
        state.step(10.0)
        assert state.relief_remaining() == pytest.approx(50.0)
        state.step(50.0)
        assert state.phase == "relief"
        assert state.outcome == ""
        assert state.relief_remaining() == 0.0
        assert state.complete_extraction().ok is True
        assert state.outcome == "victory"
        assert state.outcome_reason == "relief_handover"

    def test_seeded_wave_lane_picks_repeatable_and_respected_by_snapshot(self):
        a = _state(BRITISH, DEFENSE, seed=123)
        b = _state(BRITISH, DEFENSE, seed=123)
        a.step(500.0)
        b.step(500.0)
        picks_a = a.wave_lane_picks(0)
        picks_b = b.wave_lane_picks(0)
        assert picks_a == picks_b
        restored = SectorState.from_snapshot(a.snapshot(), a.sector, a.mission)
        a.step(300.0)
        restored.step(300.0)
        assert a.snapshot() == restored.snapshot()

    def test_step_validation(self):
        state = _state(BRITISH, ASSAULT)
        with pytest.raises(ValueError):
            state.step(-0.1)
        with pytest.raises(ValueError):
            state.step("1.0")
        with pytest.raises(ValueError):
            state.step(float("nan"))

    def test_action_request_blocks_after_outcome_and_hold_nodes(self):
        state = _state(BRITISH, ASSAULT)
        state.fail_mission("done")
        assert state.begin_node_action("german_front_bay_1").reason == "mission_finished"
        defense = _state(BRITISH, DEFENSE)
        defense.step(60.0)
        hold_id = defense.objectives[0].target_id
        assert defense.begin_node_action(hold_id).reason == "not_actionable"
        sector = _sector_data()
        for node in sector["trench_nodes"]:
            if node["id"] == "german_front_bay_1":
                node["clear_seconds"] = 0
                node["capture_seconds"] = 0
        no_duration = _state(BRITISH, ASSAULT, sector=sector)
        _drive_assault_to_assault_phase(no_duration)
        assert no_duration.begin_node_action("german_front_bay_1").reason == "no_action_duration"

    def test_active_node_action_idle_while_wire_opens(self):
        state = _state(BRITISH, ASSAULT)
        state.step(158.9)
        target = [obj.target_id for obj in state.objectives if obj.role == "front_bay_1"][0]
        started = state.begin_node_action(target)
        assert started.ok is True
        events = state.step(1.0)
        assert any(event.name == "wire_gap_open" for event in events)
        assert state.active_action_kind == "node_action"
        assert state.cancel_action().ok is True

    def test_relief_without_duration(self):
        mission = {
            "id": "relief_without_duration",
            "name": "Relief",
            "kind": "defense",
            "sector_id": "juniper_pocket",
            "side_selectable": True,
            "player_sides": [BRITISH, GERMAN],
            "anchor_side": BRITISH,
            "time_limit_seconds": 100.0,
            "spawn_role": "rear_staging",
            "relief_anchor": {"role": "front_strongpoint", "side_selector": "own"},
            "objectives": [{"kind": "hold_node", "role": "front_bay_1", "side_selector": "own"}],
            "phase_plan": [
                {"phase": "prep", "duration_seconds": 1.0},
                {"phase": "relief"},
            ],
        }
        state = _state(BRITISH, mission=mission)
        state.step(2.0)
        assert state.phase == "relief"
        assert state.outcome == ""
        assert state.relief_remaining() == 0.0
        state.step(float(mission["time_limit_seconds"]))
        assert state.outcome == "loss"
        assert state.outcome_reason == "timeout"

    def test_counterattack_snapshot_done_state_transitions(self):
        state = _state(BRITISH, DEFENSE)
        state.step(330.0)
        assert state.phase == "counterattack"
        snapshot = state.snapshot()
        snapshot["ca_state"] = "done"
        snapshot["ca_deadline_at"] = snapshot["time"]
        restored = SectorState.from_snapshot(snapshot, state.sector, state.mission)
        events = restored.step(0.0)
        assert restored.phase == "relief"
        assert any(event.name == "relief_arrived" for event in events)

    def test_step_deadline_fallback_and_guard(self):
        state = _state(BRITISH, ASSAULT)
        state._next_deadline = lambda: state.time  # type: ignore[method-assign]
        with pytest.raises(RuntimeError, match="did not converge"):
            state.step(1.0)
        zero = _state(BRITISH, ASSAULT)
        zero._next_deadline = lambda: zero.time  # type: ignore[method-assign]
        events = zero.step(0.0)
        assert [event.name for event in events] == ["phase_started"]


class TestDefenseFlowAndOutcomes:
    def test_defense_phase_clock_to_victory(self):
        state = _state(BRITISH, DEFENSE, seed=42)
        first = state.step(0.0)
        assert [event.name for event in first] == ["phase_started"]
        events = state.step(48.0)
        assert state.phase == "assault"
        assert "phase_changed" in [event.name for event in events]
        assert state.barrage_active is False
        state.step(180.0)
        assert state.phase == "consolidate"
        state.step(90.0)
        assert state.phase == "counterattack"
        assert state.phase_elapsed == 0.0
        warning_events = state.step(12.0)
        assert state.waves_spawned == 1
        wave_events = [event for event in warning_events if event.name == "wave_spawned"]
        assert len(wave_events) == 1
        assert wave_events[0].time == pytest.approx(330.0)
        assert wave_events[0].data["size"] == 6
        assert all(lane.startswith("german_") for lane in wave_events[0].data["lanes"])
        final = state.step(320.0)
        assert state.phase == "relief"
        assert state.outcome == ""
        assert any(event.name == "relief_arrived" for event in final)
        assert state.waves_spawned == 3
        assert state.waves_repelled == 3
        assert state.extraction_ready() is True
        assert state.complete_extraction().ok is True
        ended = state.step(0.0)
        assert [event.name for event in ended][-1] == "mission_ended"
        assert state.outcome == "victory"
        assert state.outcome_reason == "relief_handover"

    def test_breach_node_partial_and_full_loss(self):
        state = _state(BRITISH, DEFENSE)
        assert state.breach_node("british_front_line").reason == "not_defendable"
        hold_targets = [obj.target_id for obj in state.objectives]
        first = state.breach_node(hold_targets[0])
        assert first.ok is True
        assert state.node_status(hold_targets[0]) == "lost"
        assert state.breach_node(hold_targets[0]).reason == "already_lost"
        events = state.step(0.0)
        assert any(event.name == "node_lost" for event in events)
        assert state.outcome == ""
        state.step(700.0)
        assert state.phase == "relief"
        assert state.outcome == ""
        assert state.complete_extraction().ok is True
        assert state.outcome == "victory"

        losing = _state(BRITISH, DEFENSE)
        for node_id in hold_targets:
            assert losing.breach_node(node_id).ok is True
        assert losing.outcome == "loss"
        assert losing.outcome_reason == "line_breached"
        assert losing.is_loss() is True
        queued = losing.step(0.0)
        names = [event.name for event in queued]
        assert "node_lost" in names
        assert "mission_ended" in names
        assert queued[-1].data == {"outcome": "loss", "reason": "line_breached"}
        assert losing.breach_node("missing").reason == "already_finished"
        assert losing.fail_mission("late").reason == "already_finished"
        frozen = losing.time
        assert losing.step(5.0) == []
        assert losing.time == frozen

    def test_assault_breach_not_defendable_and_fail_mission(self):
        state = _state(BRITISH, ASSAULT)
        assert state.breach_node("german_front_bay_1").reason == "not_defendable"
        result = state.fail_mission("section_wiped")
        assert result.ok is True
        assert state.outcome == "loss"
        assert state.outcome_reason == "section_wiped"
        events = state.step(0.0)
        assert events[-1].name == "mission_ended"
        assert events[-1].data == {"outcome": "loss", "reason": "section_wiped"}

    def test_mission_timeout(self):
        mission = _mission_dict(DEFENSE)
        mission["time_limit_seconds"] = 100.0
        state = _state(BRITISH, mission=mission)
        events = state.step(1000.0)
        assert state.outcome == "loss"
        assert state.outcome_reason == "timeout"
        assert state.time == pytest.approx(100.0)
        assert events[-1].name == "mission_ended"
        assert events[-1].data == {"outcome": "loss", "reason": "timeout"}
        assert state.time_limit_remaining() == 0.0

    def test_assault_phase_timeout(self):
        state = _state(BRITISH, ASSAULT)
        _drive_assault_to_assault_phase(state)
        assault_started = state.phase_started_at
        events = state.step(1000.0)
        assert state.outcome == "loss"
        assert state.outcome_reason == "phase_timeout"
        assert state.time == pytest.approx(assault_started + 420.0)
        assert events[-1].data == {"outcome": "loss", "reason": "phase_timeout"}

    def test_phase_plan_complete_without_relief(self):
        mission = {
            "id": "custom_plan",
            "name": "Custom",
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
        state = _state(BRITISH, mission=mission)
        events = state.step(6.0)
        assert state.outcome == "victory"
        assert state.outcome_reason == "phase_plan_complete"
        assert events[-1].data == {"outcome": "victory", "reason": "phase_plan_complete"}

    def test_counterattack_with_no_waves_and_wave_without_lanes(self):
        mission = _mission_dict(DEFENSE)
        mission["phase_plan"][3]["waves"] = []
        mission["phase_plan"][3]["warning_seconds"] = 0.0
        state = _state(BRITISH, mission=mission)
        state.step(340.0)
        assert state.phase == "relief"
        state.step(400.0)
        assert state.phase == "relief"
        assert state.outcome == ""
        assert state.complete_extraction().ok is True
        assert state.outcome == "victory"
        assert state.waves_spawned == 0

        bad = _mission_dict(DEFENSE)
        bad["phase_plan"][3]["waves"][0]["lane_roles"] = []
        bad_state = _state(BRITISH, mission=bad)
        with pytest.raises(ValueError, match="no lanes"):
            bad_state.step(400.0)

    def test_barrage_holds_shift_lift_and_wire_times(self):
        mission = _mission_dict(ASSAULT)
        mission["barrage"]["holds"] = [{"at_m": 80.0, "hold_seconds": 10.0}]
        state = _state(BRITISH, mission=mission)
        assert state.barrage_lift_time_seconds == pytest.approx(145.3333333, rel=1e-5)
        state.step(40.0)
        arrive = (80.0 - 25.0) / 1.05
        state.step(arrive + 5.0)
        assert state.barrage_line_m == pytest.approx(80.0)
        state.step(5.0)
        assert state.barrage_line_m == pytest.approx(80.0)
        state.step(1.0)
        assert state.barrage_line_m > 80.0

    def test_wire_open_time_with_holds_custom_schedule(self):
        barrage = BarrageSpec(
            start_ahead_m=20.0,
            speed_mps=2.0,
            safety_margin_m=10.0,
            holds=(BarrageHold(100.0, 8.0),),
        )
        schedule = build_barrage_schedule(barrage, 200.0)
        assert schedule.time_to_reach(150.0) == pytest.approx(
            (100.0 - 20.0) / 2.0 + 8.0 + (50.0) / 2.0
        )


class TestSnapshots:
    def test_snapshot_round_trip_mid_action_and_barrage(self):
        state = _state(BRITISH, ASSAULT, seed=11)
        state.step(50.0)
        state.step(30.0)
        objectives = state.objectives
        # Start a wire cut on the intact wire during barrage (allowed phase).
        state.begin_wire_cut("german_wire_south", cut_seconds=9.0)
        state.step(2.0)
        raw = json.loads(json.dumps(state.snapshot()))
        restored = SectorState.from_snapshot(raw, state.sector, state.mission)
        assert restored.snapshot() == state.snapshot()
        left = state.step(130.0)
        right = restored.step(130.0)
        assert left == right
        assert restored.snapshot() == state.snapshot()
        assert state.wire_status("german_wire_south") == "open"

    def test_snapshot_round_trip_counterattack_and_rng(self):
        state = _state(BRITISH, ASSAULT, seed=77)
        _drive_assault_to_assault_phase(state)
        _complete_assault_objectives(state)
        state.step(20.0)
        state.step(24.0)
        assert state.waves_spawned == 1
        raw = json.loads(json.dumps(state.snapshot()))
        restored = SectorState.from_snapshot(raw, state.sector, state.mission)
        assert restored.snapshot() == state.snapshot()
        assert restored.wave_lane_picks(0) == state.wave_lane_picks(0)
        left = state.step(450.0)
        right = restored.step(450.0)
        assert left == right
        assert restored.snapshot() == state.snapshot()
        assert state.phase == "relief"
        assert state.outcome == ""
        assert state.complete_extraction().ok is True
        assert restored.complete_extraction().ok is True
        assert state.step(0.0) == restored.step(0.0)
        assert state.outcome == "victory"

    def test_snapshot_with_fuse_and_pending_events(self):
        state = _state(BRITISH, ASSAULT, seed=3)
        _drive_assault_to_assault_phase(state)
        dugout_id = [obj for obj in state.objectives if obj.kind == "bomb_dugout"][0].target_id
        state.begin_dugout_charge(dugout_id)
        state.step(3.0)
        raw = json.loads(json.dumps(state.snapshot()))
        restored = SectorState.from_snapshot(raw, state.sector, state.mission)
        assert restored.snapshot() == state.snapshot()
        assert state.dugout_status(dugout_id) == "charge_planted"
        left = state.step(3.5)
        right = restored.step(3.5)
        assert left == right
        assert restored.snapshot() == state.snapshot()

        defense = _state(BRITISH, DEFENSE)
        defense.breach_node(defense.objectives[0].target_id)
        pending_raw = json.loads(json.dumps(defense.snapshot()))
        pending_restored = SectorState.from_snapshot(pending_raw, defense.sector, defense.mission)
        assert pending_restored.snapshot() == defense.snapshot()
        assert defense.step(0.0) == pending_restored.step(0.0)

    def test_snapshot_validation_and_helper_round_trips(self):
        state = _state(BRITISH, ASSAULT)
        snapshot = state.snapshot()
        with pytest.raises(ValueError):
            SectorState.from_snapshot({"schema": "bad"}, state.sector, state.mission)
        bad_sector = dict(snapshot)
        bad_sector["sector_id"] = "other"
        with pytest.raises(ValueError):
            SectorState.from_snapshot(bad_sector, state.sector, state.mission)
        bad_mission = dict(snapshot)
        bad_mission["mission_id"] = "other"
        with pytest.raises(ValueError):
            SectorState.from_snapshot(bad_mission, state.sector, state.mission)

        action = ActiveSectorAction(
            kind="node_action",
            target_id="x",
            started_at=1.0,
            duration=10.0,
            clear_duration=6.0,
            capture_duration=4.0,
            cleared=True,
            captured=False,
        )
        assert ActiveSectorAction.from_dict(action.to_dict()) == action
        event = SectorEvent(1.5, "test", {"a": 1})
        assert SectorEvent.from_dict(event.to_dict()) == event
        assert event.to_dict() == {"time": 1.5, "name": "test", "data": {"a": 1}}

    def test_snapshot_at_outcome_and_empty_runs(self):
        state = _state(BRITISH, DEFENSE, seed=1)
        state.step(700.0)
        assert state.phase == "relief"
        assert state.outcome == ""
        assert state.complete_extraction().ok is True
        assert state.outcome == "victory"
        state.step(0.0)
        restored = SectorState.from_snapshot(state.snapshot(), state.sector, state.mission)
        assert restored.snapshot() == state.snapshot()
        assert restored.step(5.0) == []
        assert restored.outcome == "victory"


class TestSideSymmetry:
    def test_full_assault_timeline_symmetric_between_sides(self):
        results = []
        for side in (BRITISH, GERMAN):
            state = _state(side, ASSAULT, seed=2024)
            events = []
            events.extend(state.step(40.0 + state.barrage_lift_time_seconds + 0.01))
            for objective in state.objectives:
                if objective.kind == "bomb_dugout":
                    result = state.begin_dugout_charge(objective.target_id)
                    assert result.ok
                    events.extend(state.step(3.0))
                    events.extend(state.step(3.0))
                else:
                    result = state.begin_node_action(objective.target_id)
                    assert result.ok
                    events.extend(state.step(result.duration))
            events.extend(state.step(250.0))
            assert state.phase == "relief"
            assert state.outcome == ""
            assert state.extraction_ready() is True
            assert state.complete_extraction().ok is True
            events.extend(state.step(0.0))
            results.append(
                {
                    "side": side,
                    "outcome": state.outcome,
                    "reason": state.outcome_reason,
                    "time": round(state.time, 6),
                    "phase": state.phase,
                    "spawn": state.spawn_anchor(),
                    "relief": state.relief_anchor(),
                    "event_names_times": [
                        (round(event.time, 6), event.name) for event in events
                    ],
                    "wave_times": [
                        (round(event.time, 6), event.name, event.data.get("index"), event.data.get("size"))
                        for event in events
                        if event.name.startswith("wave_")
                    ],
                    "picks": state.wave_lane_picks(0),
                }
            )
        assert results[0]["outcome"] == results[1]["outcome"] == "victory"
        assert results[0]["reason"] == results[1]["reason"] == "relief_handover"
        assert results[0]["time"] == results[1]["time"]
        assert results[0]["spawn"]["pos"] == results[1]["spawn"]["pos"]
        assert results[0]["spawn"]["yaw"] == results[1]["spawn"]["yaw"]
        assert results[0]["relief"]["pos"] == results[1]["relief"]["pos"]
        assert results[0]["relief"]["yaw"] == results[1]["relief"]["yaw"]
        assert results[0]["event_names_times"] == results[1]["event_names_times"]
        assert results[0]["wave_times"] == results[1]["wave_times"]
        mapped = [
            lane.replace("german_", "SIDE_").replace("british_", "SIDE_")
            for lane in results[0]["picks"]
        ]
        mapped_other = [
            lane.replace("german_", "SIDE_").replace("british_", "SIDE_")
            for lane in results[1]["picks"]
        ]
        assert mapped == mapped_other

    def test_defense_timeline_symmetric_and_no_side_reuse_without_flag(self):
        for side in (BRITISH, GERMAN):
            state = _state(side, DEFENSE, seed=555)
            events = state.step(700.0)
            assert state.phase == "relief"
            assert state.outcome == ""
            assert state.extraction_ready() is True
            assert state.complete_extraction().ok is True
            events.extend(state.step(0.0))
            assert state.outcome == "victory"
            assert state.time == pytest.approx(700.0)
            assert any(event.name == "relief_arrived" for event in events)
            assert any(event.name == "mission_ended" for event in events)
            for lane in state.wave_lane_picks(0):
                assert ("german_" in lane) if side == BRITISH else ("british_" in lane)
            assert state.spawn_anchor()["pos"] == [0.0, 130.0]
