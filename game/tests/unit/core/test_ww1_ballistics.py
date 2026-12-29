"""Unit tests - deterministic WW1 projectile ballistics rules and parity fixture."""

from __future__ import annotations

import json
import math
from pathlib import Path

import pytest
from core import ww1_ballistics as ballistics

ROOT = Path(__file__).resolve().parents[4]
WEAPONS_PATH = ROOT / "game" / "data" / "weapons.json"
FIXTURE_PATH = ROOT / "game" / "tests" / "parity" / "ww1_ballistics_cases.json"


def _weapons() -> dict:
    return json.loads(WEAPONS_PATH.read_text(encoding="utf-8"))


def test_profiles_match_weapons_json_and_realistic_muzzle_velocities() -> None:
    weapons = _weapons()
    for wid in (
        "smle_no1_mk3",
        "gewehr_98",
        "webley_mk6",
        "luger_p08",
        "lewis_gun",
        "mg08_15",
    ):
        profile = ballistics.weapon_ballistics(wid)
        weapon = weapons[wid]
        assert profile["muzzle_velocity_mps"] == pytest.approx(float(weapon["bullet_speed"]))
        assert profile["drag_per_second"] == pytest.approx(float(weapon["bullet_drag"]))
        assert profile["gravity_mps2"] == pytest.approx(float(weapon["bullet_gravity"]))
        assert profile["projectile_lifetime_s"] == pytest.approx(float(weapon["projectile_lifetime"]))
        assert profile["projectile_range_m"] == pytest.approx(float(weapon["projectile_range"]))
        assert profile["zero_range_m"] == pytest.approx(float(weapon["zero_range_m"]))
    assert ballistics.weapon_ballistics("smle_no1_mk3")["muzzle_velocity_mps"] == pytest.approx(744.0)
    assert ballistics.weapon_ballistics("gewehr_98")["muzzle_velocity_mps"] == pytest.approx(878.0)
    assert 180.0 <= ballistics.weapon_ballistics("webley_mk6")["muzzle_velocity_mps"] <= 250.0
    unknown = ballistics.weapon_ballistics("unknown_weapon")
    assert unknown["muzzle_velocity_mps"] == ballistics.DEFAULT_MUZZLE_VELOCITY_MPS
    assert unknown["weapon_id"] == "unknown_weapon"


def test_flight_time_and_drop_match_expected_ww1_behavior() -> None:
    smle = ballistics.weapon_ballistics("smle_no1_mk3")
    g98 = ballistics.weapon_ballistics("gewehr_98")
    webley = ballistics.weapon_ballistics("webley_mk6")
    t_smle = ballistics.time_of_flight(100.0, smle["muzzle_velocity_mps"], smle["drag_per_second"])
    t_g98 = ballistics.time_of_flight(100.0, g98["muzzle_velocity_mps"], g98["drag_per_second"])
    assert 0.12 <= float(t_smle) <= 0.15
    assert 0.10 <= float(t_g98) <= 0.14
    drop_smle_150 = ballistics.drop_at_distance(
        150.0, smle["muzzle_velocity_mps"], smle["gravity_mps2"], smle["drag_per_second"]
    )
    drop_smle_300 = ballistics.drop_at_distance(
        300.0, smle["muzzle_velocity_mps"], smle["gravity_mps2"], smle["drag_per_second"]
    )
    assert 0.15 <= float(drop_smle_150) <= 0.40
    assert 0.60 <= float(drop_smle_300) <= 1.30
    assert float(drop_smle_300) > float(drop_smle_150)
    drop_pistol_50 = ballistics.drop_at_distance(
        50.0, webley["muzzle_velocity_mps"], webley["gravity_mps2"], webley["drag_per_second"]
    )
    drop_rifle_50 = ballistics.drop_at_distance(
        50.0, smle["muzzle_velocity_mps"], smle["gravity_mps2"], smle["drag_per_second"]
    )
    assert float(drop_pistol_50) > float(drop_rifle_50) * 8.0


def test_time_of_flight_and_drop_edge_cases() -> None:
    assert ballistics.time_of_flight(0.0, 744.0) == 0.0
    assert ballistics.time_of_flight(100.0, 0.0) is None
    assert ballistics.time_of_flight(0.0, 0.0) == 0.0
    assert ballistics.time_of_flight(100.0, 100.0, 0.0) == pytest.approx(1.0)
    assert ballistics.time_of_flight(100.0, 100.0, 2.0) is None
    assert ballistics.drop_at_distance(100.0, 0.0) is None
    no_drag = ballistics.drop_at_distance(100.0, 200.0, 10.0, 0.0)
    assert no_drag == pytest.approx(0.5 * 10.0 * 0.25)
    assert ballistics.drop_at_distance(0.0, 200.0) == 0.0
    assert ballistics.time_of_flight(0.0, 100.0, 0.5) == 0.0


def test_integration_substeps_and_ground_impact() -> None:
    profile = ballistics.weapon_ballistics("smle_no1_mk3")
    launched = ballistics.launch_projectile((0.0, 1.5, 0.0), (0.0, 0.0, -1.0), "smle_no1_mk3")
    assert launched["velocity"][2] == pytest.approx(-744.0)
    zero_dt = ballistics.advance_motion((0.0, 1.5, 0.0), (0.0, 0.0, -744.0), 0.0)
    assert zero_dt["position"] == (0.0, 1.5, 0.0)
    assert zero_dt["velocity"] == (0.0, 0.0, -744.0)
    no_drag_step = ballistics.advance_motion((0.0, 1.0, 0.0), (10.0, 0.0, 0.0), 0.5, 9.81, 0.0)
    assert no_drag_step["position"][0] == pytest.approx(5.0)
    assert no_drag_step["position"][1] == pytest.approx(1.0 - 0.5 * 9.81 * 0.25)
    subs = ballistics.substep_projectile(
        launched["position"], launched["velocity"], 1.0 / 60.0,
        profile["gravity_mps2"], profile["drag_per_second"],
    )
    assert 1 < len(subs) <= ballistics.MAX_SUBSTEPS
    total_travel = sum(float(item["travel"]) for item in subs)
    assert total_travel == pytest.approx(
        math.dist(subs[0]["start"], subs[-1]["end"])
    )
    assert ballistics.substep_count((0.0, 0.0, 0.0), 0.1) == 1
    assert ballistics.substep_count((5000.0, 0.0, 0.0), 1.0) == ballistics.MAX_SUBSTEPS
    assert len(ballistics.substep_projectile((0.0, 0.0, 0.0), (0.0, 0.0, 0.0), 0.01)) == 1


def test_simulate_trajectory_ground_and_limits() -> None:
    level = ballistics.simulate_trajectory(
        (0.0, 1.5, 0.0), (0.0, 0.0, -1.0), "smle_no1_mk3", 0.05, max_time=0.3
    )
    assert 200.0 <= level["distance"] <= 224.0
    assert level["samples"][-1][1] < 1.5
    ground = ballistics.simulate_trajectory(
        (0.0, 1.5, 0.0), (0.0, 0.0, -1.0), "smle_no1_mk3", 0.05, max_time=2.0, ground_y=0.0
    )
    assert ground["hit_ground"] is True
    assert ground["end_position"][1] == pytest.approx(0.0, abs=1.0e-6)
    limited = ballistics.simulate_trajectory(
        (0.0, 1.5, 0.0), (0.0, 0.0, -1.0), "smle_no1_mk3", 0.05, max_time=2.0, max_range=25.0
    )
    assert limited["distance"] == pytest.approx(25.0, abs=0.5)
    assert limited["hit_ground"] is False
    zero = ballistics.advance_motion((0.0, 0.0, 0.0), (0.0, 0.0, 0.0), 0.1)
    assert zero["position"][0] == 0.0 and zero["position"][2] == 0.0
    assert -0.05 < zero["position"][1] < -0.04
    no_time = ballistics.advance_motion((1.0, 2.0, 3.0), (4.0, 5.0, 6.0), 0.0)
    assert no_time["position"] == (1.0, 2.0, 3.0)


def test_segment_collision_helpers() -> None:
    hit = ballistics.segment_sphere_t((0.0, 1.0, 0.0), (0.0, 1.0, -20.0), (0.0, 1.0, -10.0), 0.5)
    assert hit == pytest.approx((10.0 - 0.5) / 20.0)
    assert ballistics.segment_sphere_t((0.0, 1.0, 0.0), (0.0, 1.0, -20.0), (0.0, 2.0, -10.0), 0.5) == -1.0
    assert ballistics.segment_sphere_t((0.0, 1.0, 0.0), (0.0, 1.0, 0.0), (0.0, 1.0, 0.0), 1.0) == -1.0
    assert ballistics.segment_sphere_t((0.0, 1.0, 0.0), (0.0, 1.0, -20.0), (0.0, 1.0, -10.0), 0.0) == -1.0
    # Segment starts inside sphere -> second root is clamped into [0,1].
    inside = ballistics.segment_sphere_t((0.0, 1.0, -10.0), (0.0, 1.0, -9.0), (0.0, 1.0, -10.0), 0.5)
    assert 0.0 <= inside <= 1.0
    behind = ballistics.segment_sphere_t((0.0, 1.0, 0.0), (0.0, 1.0, -1.0), (0.0, 1.0, -10.0), 0.5)
    assert behind == -1.0
    capsule = ballistics.segment_capsule_t(
        (0.0, 1.0, 0.0), (0.0, 1.0, -20.0), (0.0, 0.2, -10.0), (0.0, 1.6, -10.0), 0.32
    )
    assert capsule == pytest.approx((10.0 - 0.32) / 20.0)
    assert ballistics.segment_capsule_t(
        (0.0, 2.5, 0.0), (0.0, 2.5, -20.0), (0.0, 0.2, -10.0), (0.0, 1.6, -10.0), 0.32
    ) == -1.0
    assert ballistics.segment_capsule_t((0.0, 1.0, 0.0), (0.0, 1.0, -1.0), (0.0, 0.2, 0.0), (0.0, 1.6, 0.0), 0.0) == -1.0
    # Segment hitting only a capsule end cap.
    cap = ballistics.segment_capsule_t(
        (0.0, 1.75, 0.0), (0.0, 1.75, -20.0), (0.0, 0.2, -10.0), (0.0, 1.6, -10.0), 0.25
    )
    assert 0.0 <= cap <= 1.0


def test_dispersion_direction_deterministic_and_bounded() -> None:
    base = ballistics.disperse_direction((0.0, 0.0, -1.0), 0.0, 0.5, 0.5)
    assert base == (0.0, 0.0, -1.0)
    a = ballistics.disperse_direction((0.0, 0.0, -1.0), 2.0, 0.4, 0.7)
    b = ballistics.disperse_direction((0.0, 0.0, -1.0), 2.0, 0.4, 0.7)
    assert a == b
    assert abs(sum(v * v for v in a) - 1.0) < 1e-9
    deg = math.degrees(math.acos(max(-1.0, min(1.0, -a[2]))))
    assert deg <= 2.0 + 1e-6
    assert ballistics.disperse_direction((0.0, 0.0, 0.0), 1.0, 0.2, 0.3)[2] < 0.0
    right_axis = ballistics.disperse_direction((0.0, 1.0, 0.0), 1.0, 0.5, 0.1)
    assert right_axis[1] > 0.9
    assert ballistics.disperse_direction((1.0, 0.0, 0.0), 1.0, 0.5, 0.1)[0] > 0.9


def test_ballistics_fixture_schema_and_reference_values() -> None:
    fixture = json.loads(FIXTURE_PATH.read_text(encoding="utf-8"))
    assert fixture["schema"] == "janus-ww1-ballistics-parity-v1"
    assert fixture["profiles"]["smle_no1_mk3"]["muzzle_velocity_mps"] == pytest.approx(744.0)
    assert fixture["profiles"]["gewehr_98"]["muzzle_velocity_mps"] == pytest.approx(878.0)
    assert len(fixture["drop_cases"]) >= 8
    assert len(fixture["motion_cases"]) >= 4
    assert len(fixture["substep_cases"]) >= 3
    assert len(fixture["trajectory_cases"]) >= 4
    assert len(fixture["collision_cases"]) >= 4
    assert len(fixture["dispersion_cases"]) >= 3
    smle_100 = next(
        c for c in fixture["drop_cases"]
        if c["weapon_id"] == "smle_no1_mk3" and c["distance_m"] == 100.0
    )
    assert 0.12 <= smle_100["time_of_flight_s"] <= 0.15
    assert any(c["expected_t"] >= 0.0 for c in fixture["collision_cases"])
    assert any(c["expected_t"] < 0.0 for c in fixture["collision_cases"])
