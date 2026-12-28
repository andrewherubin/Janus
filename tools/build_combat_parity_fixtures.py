"""Build or check the shared Python/GDScript combat ballistics parity fixture."""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "game" / "src"
if str(SRC) not in sys.path:
    sys.path.insert(0, str(SRC))

from content.loaders import load_legacy_ww2_content  # noqa: E402
from core import ballistics as b  # noqa: E402

FIXTURE_PATH = ROOT / "game" / "tests" / "parity" / "combat_ballistics_cases.json"


def _round(value: float) -> float:
    rounded = round(float(value), 6)
    return 0.0 if rounded == 0.0 else rounded


def _round_vec(values: tuple[float, float, float]) -> list[float]:
    return [_round(values[0]), _round(values[1]), _round(values[2])]


def build_fixture() -> dict:
    weapons = load_legacy_ww2_content()["weapons"]
    weapon_param_cases = []
    for weapon_id in sorted(weapons.keys()):
        params = b.weapon_params(weapons[weapon_id])
        expected = {}
        for key in sorted(params.keys()):
            value = params[key]
            if isinstance(value, bool):
                expected[key] = value
            elif isinstance(value, int):
                expected[key] = value
            elif isinstance(value, float):
                expected[key] = _round(value)
            else:
                expected[key] = value
        weapon_param_cases.append({"id": weapon_id, "expected": expected})

    recoil_inputs = [
        ("rifle_hip_first", 2.3, 0.65, 0.10, 0, 0.0, 0.0, 0.15),
        ("rifle_hip_sixth_growth", 2.3, 0.65, 0.10, 5, 0.0, 0.75, 0.15),
        ("rifle_ads_first", 2.3, 0.65, 0.10, 0, 1.0, -0.5, 0.15),
        ("rifle_half_ads", 2.3, 0.65, 0.10, 2, 0.5, 0.25, 0.0),
        ("mg_sustained_cap", 0.85, 0.70, 0.075, 12, 0.0, 0.3, 0.05),
        ("shotgun_ads_third", 3.6, 0.95, 0.10, 2, 1.0, -1.0, -0.20),
        ("pistol_second", 1.25, 0.42, 0.05, 1, 0.0, 1.0, 0.20),
        ("negative_index_clamped", 1.5, 0.5, 0.08, -3, 0.0, -0.2, 0.0),
        ("bias_clamped", 1.5, 0.5, 0.0, 0, 0.0, 0.0, 5.0),
    ]
    recoil_cases = []
    for name, vertical, horizontal, growth, index, aim, roll, bias in recoil_inputs:
        result = b.recoil_impulse(vertical, horizontal, growth, index, aim, roll, bias)
        recoil_cases.append({
            "name": name,
            "vertical": vertical,
            "horizontal": horizontal,
            "growth": growth,
            "shot_index": index,
            "aim_blend": aim,
            "horizontal_roll": roll,
            "horizontal_bias": bias,
            "expected": {
                "vertical": _round(result["vertical"]),
                "horizontal": _round(result["horizontal"]),
            },
        })

    recovery_inputs = [
        ("rifle_decay", 4.2, -1.3, 8.5, 0.1),
        ("mg_decay", -2.0, 3.0, 6.5, 0.25),
        ("zero_delta", 2.0, 1.0, 9.0, 0.0),
        ("snap_to_zero", 0.0012, -0.0012, 12.0, 1.0),
        ("zero_rate", 2.0, -1.0, 0.0, 0.5),
    ]
    recovery_cases = []
    for name, pitch, yaw, rate, delta in recovery_inputs:
        result = b.recover_recoil(pitch, yaw, rate, delta)
        recovery_cases.append({
            "name": name,
            "pitch": pitch,
            "yaw": yaw,
            "recovery_rate": rate,
            "delta": delta,
            "expected": {"pitch": _round(result["pitch"]), "yaw": _round(result["yaw"])},
        })

    spread_inputs = [
        ("rifle_hip_standing", 0.55, 0.08, 0.9, 0.0, False, False, 0.0),
        ("rifle_ads_standing", 0.55, 0.08, 0.9, 1.0, False, False, 0.0),
        ("rifle_hip_moving", 0.55, 0.08, 0.9, 0.0, True, False, 0.0),
        ("rifle_hip_moving_crouched", 0.55, 0.08, 0.9, 0.0, True, True, 0.0),
        ("mg_bloomed_hip", 1.8, 0.42, 1.4, 0.0, False, False, 3.5),
        ("mg_bloomed_ads_moving", 1.8, 0.42, 1.4, 1.0, True, False, 2.0),
        ("shotgun_hip", 2.6, 1.9, 1.0, 0.0, False, False, 0.5),
    ]
    spread_cases = []
    for name, hip, ads, move, aim, moving, crouched, bloom in spread_inputs:
        result = b.spread_degrees(hip, ads, move, aim, moving, crouched, bloom)
        spread_cases.append({
            "name": name,
            "spread_hip": hip,
            "spread_ads": ads,
            "spread_move": move,
            "aim_blend": aim,
            "moving": moving,
            "crouched": crouched,
            "bloom": bloom,
            "expected": _round(result),
        })

    damage_specs = [
        ("m24_torso_close_armor2", 40, "torso", 10.0, 80.0, 50.0, 0.62, 2.0),
        ("m24_torso_falloff_start", 40, "torso", 50.0, 80.0, 50.0, 0.62, 2.0),
        ("m24_torso_falloff_mid", 40, "torso", 65.0, 80.0, 50.0, 0.62, 2.0),
        ("m24_torso_at_range", 40, "torso", 80.0, 80.0, 50.0, 0.62, 2.0),
        ("m24_torso_beyond_range", 40, "torso", 120.0, 80.0, 50.0, 0.62, 2.0),
        ("m24_head_close_unarmored", 40, "head", 10.0, 80.0, 50.0, 0.62, 0.0),
        ("m24_head_close_armor2", 40, "head", 10.0, 80.0, 50.0, 0.62, 2.0),
        ("m24_head_min_roll_armor2", 35, "head", 5.0, 80.0, 50.0, 0.62, 2.0),
        ("sergeant_head_low_roll", 35, "head", 5.0, 80.0, 50.0, 0.62, 2.5),
        ("sergeant_head_max_roll", 45, "head", 5.0, 80.0, 50.0, 0.62, 2.5),
        ("pistol_torso_close_armor2", 25, "torso", 5.0, 30.0, 14.0, 0.42, 2.0),
        ("pistol_head_close_armor2", 25, "head", 5.0, 30.0, 14.0, 0.42, 2.0),
        ("pistol_torso_far", 25, "torso", 30.0, 30.0, 14.0, 0.42, 0.0),
        ("mg_torso_sustained", 30, "torso", 40.0, 60.0, 32.0, 0.55, 2.0),
        ("shotgun_pellet_torso", 7, "torso", 3.0, 20.0, 7.0, 0.25, 2.0),
        ("shotgun_pellet_head", 7, "head", 3.0, 20.0, 7.0, 0.25, 2.0),
        ("arm_torso_compare_armor2", 40, "arm", 10.0, 80.0, 50.0, 0.62, 2.0),
        ("leg_torso_compare_armor2", 40, "leg", 10.0, 80.0, 50.0, 0.62, 2.0),
        ("min_damage_never_zero", 1, "leg", 999.0, 10.0, 1.0, 0.01, 4.0),
        ("unknown_zone_falls_back_torso", 40, "tail", 10.0, 80.0, 50.0, 0.62, 0.0),
    ]
    damage_cases = []
    for name, base, zone, dist, wrange, fstart, fmin, armor in damage_specs:
        damage_cases.append({
            "name": name,
            "base_damage": base,
            "zone": zone,
            "distance": dist,
            "weapon_range": wrange,
            "falloff_start": fstart,
            "falloff_min": fmin,
            "armor_value": armor,
            "expected": b.calculate_hit_damage(base, zone, dist, wrange, fstart, fmin, armor),
        })

    pellet_cases = []
    for base, pellets, expected in [(60, 8, 7), (40, 8, 5), (45, 1, 45), (1, 8, 1), (39, 8, 4)]:
        pellet_cases.append({
            "base_damage": base,
            "pellet_count": pellets,
            "expected": b.pellet_damage(base, pellets),
        })

    hit_specs = [
        ("front_head", [0.0, 0.72, 5.0], [0.0, 0.0, -1.0], [0.0, 0.0, 0.0], 0.0, 1.0e9, True),
        ("front_torso", [0.0, 0.25, 5.0], [0.0, 0.0, -1.0], [0.0, 0.0, 0.0], 0.0, 1.0e9, True),
        ("front_arm_left", [-0.33, 0.23, 5.0], [0.0, 0.0, -1.0], [0.0, 0.0, 0.0], 0.0, 1.0e9, True),
        ("front_arm_right", [0.33, 0.23, 5.0], [0.0, 0.0, -1.0], [0.0, 0.0, 0.0], 0.0, 1.0e9, True),
        ("front_leg_left", [-0.13, -0.42, 5.0], [0.0, 0.0, -1.0], [0.0, 0.0, 0.0], 0.0, 1.0e9, True),
        ("front_leg_right", [0.13, -0.42, 5.0], [0.0, 0.0, -1.0], [0.0, 0.0, 0.0], 0.0, 1.0e9, True),
        ("over_head_miss", [0.0, 1.3, 5.0], [0.0, 0.0, -1.0], [0.0, 0.0, 0.0], 0.0, 1.0e9, True),
        ("between_legs_miss", [0.0, -0.42, 5.0], [0.0, 0.0, -1.0], [0.0, 0.0, 0.0], 0.0, 1.0e9, True),
        ("yaw45_head", [13.535534, 0.72, 8.535534], [-0.707107, 0.0, -0.707107], [10.0, 0.0, 5.0], 45.0, 1.0e9, True),
        ("yaw90_arm", [10.0, 0.23, 0.33], [0.0, 0.0, -1.0], [10.0, 0.0, 0.0], 90.0, 1.0e9, True),
        ("wall_blocks_before_target", [0.0, 0.72, 5.0], [0.0, 0.0, -1.0], [0.0, 0.0, 0.0], 0.0, 3.0, True),
        ("dead_target_ignored", [0.0, 0.72, 5.0], [0.0, 0.0, -1.0], [0.0, 0.0, 0.0], 0.0, 1.0e9, False),
        ("behind_target_miss", [0.0, 0.72, 5.0], [0.0, 0.0, 1.0], [0.0, 0.0, 0.0], 0.0, 1.0e9, True),
    ]
    hit_cases = []
    for name, origin, direction, target, yaw, max_dist, alive in hit_specs:
        result = b.locate_hit(origin, direction, target, yaw, max_dist, alive)
        if result is None:
            expected = {"hit": False, "zone": "", "part": "", "distance": 0.0, "point": [0.0, 0.0, 0.0]}
        else:
            expected = {
                "hit": True,
                "zone": result["zone"],
                "part": result["part"],
                "distance": _round(result["distance"]),
                "point": _round_vec(result["point"]),
            }
        hit_cases.append({
            "name": name,
            "origin": origin,
            "direction": direction,
            "target_pos": target,
            "target_yaw": yaw,
            "max_distance": max_dist,
            "alive": alive,
            "expected": expected,
        })

    spread_dir_specs = [
        ("zero_spread", [0.0, 0.0, -1.0], 0.0, 0.0, 0.0),
        ("mild", [0.0, 0.0, -1.0], 2.0, 0.25, 0.6),
        ("wide", [0.0, 0.0, -1.0], 6.0, 0.9, 0.1),
        ("up_fallback", [0.0, 1.0, 0.0], 3.0, 0.5, 0.5),
    ]
    spread_dir_cases = []
    for name, forward, spread, ru, rv in spread_dir_specs:
        result = b.apply_spread_direction(forward, spread, ru, rv)
        spread_dir_cases.append({
            "name": name,
            "forward": forward,
            "spread": spread,
            "roll_u": ru,
            "roll_v": rv,
            "expected": _round_vec(result),
        })

    segment_specs = [
        ("swept_head", [0.0, 0.72, 5.0], [0.0, 0.72, -2.0], [0.0, 0.0, 0.0], 0.0, True),
        ("swept_too_short", [0.0, 0.72, 5.0], [0.0, 0.72, 0.5], [0.0, 0.0, 0.0], 0.0, True),
        ("swept_through_torso", [0.0, 0.25, 5.0], [0.0, 0.25, -5.0], [0.0, 0.0, 0.0], 0.0, True),
        ("swept_yaw45_torso", [13.535534, 0.23, 3.535534], [6.464466, 0.23, -3.535534], [10.0, 0.0, 0.0], 45.0, True),
        ("swept_zero_length", [0.0, 0.72, 5.0], [0.0, 0.72, 5.0], [0.0, 0.0, 0.0], 0.0, True),
        ("swept_dead_ignored", [0.0, 0.72, 5.0], [0.0, 0.72, -2.0], [0.0, 0.0, 0.0], 0.0, False),
    ]
    segment_cases = []
    for name, start, end, target, yaw, alive in segment_specs:
        result = b.locate_hit_segment(start, end, target, yaw, alive)
        if result is None:
            expected = {"hit": False, "zone": "", "part": "", "distance": 0.0, "point": [0.0, 0.0, 0.0]}
        else:
            expected = {
                "hit": True,
                "zone": result["zone"],
                "part": result["part"],
                "distance": _round(result["distance"]),
                "point": _round_vec(result["point"]),
            }
        segment_cases.append({
            "name": name,
            "start": start,
            "end": end,
            "target_pos": target,
            "target_yaw": yaw,
            "alive": alive,
            "expected": expected,
        })

    projectile_step_specs = [
        ("rifle_level_drag", [0.0, 1.5, 0.0], [0.0, 0.0, -1.0], 820.0, 9.81, 0.012, 0.05, 6),
        ("pistol_level_drag", [0.0, 1.4, 0.0], [0.0, 0.0, -1.0], 380.0, 9.81, 0.03, 0.05, 10),
        ("shotgun_arc_drag", [0.0, 1.4, 0.0], [0.0, 0.1, -1.0], 400.0, 9.81, 0.10, 0.04, 8),
        ("zero_drag_fall", [0.0, 2.0, 0.0], [0.0, 0.5, -1.0], 500.0, 9.81, 0.0, 0.1, 5),
        ("zero_delta", [1.0, 2.0, 3.0], [0.0, 0.0, -1.0], 700.0, 9.81, 0.02, 0.0, 4),
        ("upward_shot", [0.0, 1.0, 0.0], [0.0, 1.0, 0.0], 300.0, 9.81, 0.05, 0.25, 8),
    ]
    projectile_step_cases = []
    for name, origin, direction, speed, gravity, drag, delta, steps in projectile_step_specs:
        pos = (float(origin[0]), float(origin[1]), float(origin[2]))
        vel = b.initial_projectile_velocity(direction, speed)
        initial_velocity = vel
        for _ in range(steps):
            step = b.advance_projectile(pos, vel, delta, gravity, drag)
            pos = step["position"]
            vel = step["velocity"]
        projectile_step_cases.append({
            "name": name,
            "origin": origin,
            "direction": direction,
            "speed": speed,
            "gravity": gravity,
            "drag": drag,
            "delta": delta,
            "steps": steps,
            "expected": {
                "initial_velocity": _round_vec(initial_velocity),
                "position": _round_vec(pos),
                "velocity": _round_vec(vel),
            },
        })

    drop_specs = [
        ("rifle_100m", 100.0, 820.0, 9.81, 0.012),
        ("pistol_100m", 100.0, 380.0, 9.81, 0.03),
        ("shotgun_60m", 60.0, 400.0, 9.81, 0.10),
        ("no_drag_300m", 300.0, 780.0, 9.81, 0.0),
        ("unreachable_high_drag", 100.0, 50.0, 9.81, 1.0),
        ("zero_distance", 0.0, 380.0, 9.81, 0.03),
    ]
    drop_cases = []
    for name, dist, speed, gravity, drag in drop_specs:
        reach = b.projectile_reach_time(dist, speed, drag)
        drop = b.projectile_drop_at_distance(dist, speed, gravity, drag)
        drop_cases.append({
            "name": name,
            "distance": dist,
            "speed": speed,
            "gravity": gravity,
            "drag": drag,
            "expected": {
                "reach_valid": reach is not None,
                "reach_time": None if reach is None else _round(reach),
                "drop_valid": drop is not None,
                "drop": None if drop is None else _round(drop),
            },
        })

    trajectory_specs = [
        ("rifle_range_clip_100m", [0.0, 1.5, 0.0], [0.0, 0.0, -1.0], 820.0, 9.81, 0.012, 0.02, 1.0, 100.0, None),
        ("pistol_range_clip_120m", [0.0, 1.4, 0.0], [0.0, 0.0, -1.0], 380.0, 9.81, 0.03, 0.05, 1.0, 120.0, None),
        ("pistol_ground_hit", [0.0, 1.5, 0.0], [0.0, 0.0, -1.0], 380.0, 9.81, 0.03, 0.05, 3.0, 500.0, 0.0),
        ("dragless_ground_hit", [0.0, 2.0, 0.0], [0.0, 0.0, -1.0], 500.0, 9.81, 0.0, 0.05, 3.0, 500.0, 0.0),
        ("time_limit", [0.0, 1.0, 0.0], [0.0, 0.0, -1.0], 600.0, 9.81, 0.0, 0.05, 0.05, 1000.0, None),
        ("zero_range", [0.0, 1.0, 0.0], [0.0, 0.0, -1.0], 600.0, 9.81, 0.0, 0.05, 1.0, 0.0, None),
        ("upward_arc", [0.0, 1.0, 0.0], [0.0, 1.0, 0.0], 300.0, 9.81, 0.05, 0.1, 1.0, 1000.0, None),
    ]
    trajectory_cases = []
    for name, origin, direction, speed, gravity, drag, delta, max_time, max_range, ground_y in trajectory_specs:
        result = b.simulate_projectile(
            origin, direction, speed, gravity, drag, delta, max_time, max_range, ground_y
        )
        trajectory_cases.append({
            "name": name,
            "origin": origin,
            "direction": direction,
            "speed": speed,
            "gravity": gravity,
            "drag": drag,
            "delta": delta,
            "max_time": max_time,
            "max_range": max_range,
            "ground_y": ground_y,
            "expected": {
                "end_position": _round_vec(result["end_position"]),
                "end_velocity": _round_vec(result["end_velocity"]),
                "flight_time": _round(result["flight_time"]),
                "distance": _round(result["distance"]),
                "hit_ground": result["hit_ground"],
                "samples": len(result["samples"]),
                "times": len(result["times"]),
            },
        })

    return {
        "weapon_param_cases": weapon_param_cases,
        "recoil_cases": recoil_cases,
        "recovery_cases": recovery_cases,
        "spread_cases": spread_cases,
        "damage_cases": damage_cases,
        "pellet_cases": pellet_cases,
        "hit_cases": hit_cases,
        "spread_dir_cases": spread_dir_cases,
        "segment_cases": segment_cases,
        "projectile_step_cases": projectile_step_cases,
        "drop_cases": drop_cases,
        "trajectory_cases": trajectory_cases,
    }


def render_fixture(fixture: dict) -> str:
    return json.dumps(fixture, indent=2) + "\n"


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    rendered = render_fixture(build_fixture())
    if args.check:
        if not FIXTURE_PATH.exists():
            print(f"missing parity fixture: {FIXTURE_PATH}")
            return 1
        existing = FIXTURE_PATH.read_text(encoding="utf-8")
        if existing.replace("\r\n", "\n") != rendered:
            print("combat ballistics parity fixture is out of date")
            return 1
        print("combat ballistics parity fixture is current")
        return 0
    FIXTURE_PATH.parent.mkdir(parents=True, exist_ok=True)
    FIXTURE_PATH.write_text(rendered, encoding="utf-8", newline="\n")
    print(f"wrote {FIXTURE_PATH}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
