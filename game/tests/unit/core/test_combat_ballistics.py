"""Unit tests - deterministic recoil, spread, hit zones and location damage."""

from __future__ import annotations

import json
import math
import random
import subprocess
import sys
from pathlib import Path

import pytest
from content.loaders import (
    ValidationFailedError,
    load_enemies,
    load_legacy_ww2_content,
    load_weapons,
    validate_weapons,
)
from core import ballistics as b

ROOT = Path(__file__).resolve().parents[4]
FIXTURE_PATH = ROOT / "game" / "tests" / "parity" / "combat_ballistics_cases.json"


class TestWeaponParams:
    def test_all_five_weapons_have_combat_tuning(self):
        weapons = load_legacy_ww2_content()["weapons"]
        assert {"rifle_m24", "pistol_1911", "mg_browning", "shotgun_12ga", "rifle_30cal"} <= set(weapons)
        for weapon_id, config in weapons.items():
            params = b.weapon_params(config)
            assert params["recoil_vertical"] > 0
            assert params["recoil_horizontal"] >= 0
            assert params["recoil_recovery"] > 0
            assert params["spread_hip"] >= params["spread_ads"] > 0
            assert params["spread_max"] >= params["spread_bloom"] >= 0
            assert 0.0 <= params["falloff_min"] <= 1.0
            assert params["falloff_start"] <= params["range"]
            assert params["pellet_count"] >= 1
            assert params["bullet_speed"] > 0
            assert params["bullet_gravity"] > 0
            assert params["bullet_drag"] >= 0
            assert params["projectile_lifetime"] > 0
            assert params["projectile_range"] > 0
            assert -1.0 <= params["recoil_horizontal_bias"] <= 1.0
        assert b.weapon_params(weapons["shotgun_12ga"])["pellet_count"] == 8
        assert b.weapon_params(weapons["mg_browning"])["automatic"] is True
        assert b.weapon_params(weapons["rifle_m24"])["automatic"] is False
        assert b.weapon_params(weapons["pistol_1911"])["bullet_speed"] < 450
        assert b.weapon_params(weapons["shotgun_12ga"])["bullet_speed"] < 500
        for rifle_id in ("rifle_m24", "rifle_30cal", "mg_browning"):
            assert b.weapon_params(weapons[rifle_id])["bullet_speed"] >= 760
            assert b.weapon_params(weapons[rifle_id])["bullet_gravity"] == pytest.approx(9.81)
        speeds = {wid: b.weapon_params(cfg)["bullet_speed"] for wid, cfg in weapons.items()}
        assert len(set(speeds.values())) >= 4
        biases = {wid: b.weapon_params(cfg)["recoil_horizontal_bias"] for wid, cfg in weapons.items()}
        assert len(set(biases.values())) >= 4

    def test_pistol_snaps_lighter_than_rifle_and_mg_recovers_slower(self):
        weapons = load_legacy_ww2_content()["weapons"]
        pistol = b.weapon_params(weapons["pistol_1911"])
        garand = b.weapon_params(weapons["rifle_m24"])
        mg = b.weapon_params(weapons["mg_browning"])
        shotgun = b.weapon_params(weapons["shotgun_12ga"])
        assert pistol["recoil_vertical"] < garand["recoil_vertical"] < shotgun["recoil_vertical"]
        assert pistol["recoil_recovery"] > garand["recoil_recovery"] > mg["recoil_recovery"]
        assert mg["spread_hip"] > garand["spread_hip"]
        assert shotgun["spread_hip"] > pistol["spread_hip"]

    def test_weapon_defaults_apply_when_fields_missing(self):
        params = b.weapon_params({"id": "fallback", "damage_min": 10, "damage_max": 20})
        assert params["range"] == 80.0
        assert params["pellet_count"] == 1
        assert params["automatic"] is False
        assert params["recoil_vertical"] == 1.5
        assert params["recoil_horizontal_bias"] == 0.0
        assert params["bullet_speed"] == b.DEFAULT_BULLET_SPEED
        assert params["bullet_gravity"] == pytest.approx(9.81)
        assert params["bullet_drag"] == 0.0
        assert params["projectile_lifetime"] == b.DEFAULT_PROJECTILE_LIFETIME
        assert params["projectile_range"] == b.DEFAULT_PROJECTILE_RANGE
        assert params["reserve_ammo"] == 24
        assert params["burst_rounds"] == b.DEFAULT_BURST_ROUNDS

    def test_fire_modes_reserve_ammo_and_reload_result(self):
        weapons = load_legacy_ww2_content()["weapons"]
        assert b.weapon_fire_modes(weapons["rifle_m24"]) == ["single"]
        assert b.weapon_fire_modes(weapons["pistol_1911"]) == ["single"]
        assert b.weapon_fire_modes(weapons["shotgun_12ga"]) == ["single"]
        assert b.weapon_fire_modes(weapons["mg_browning"]) == ["auto"]
        assert b.weapon_fire_modes(weapons["rifle_30cal"]) == ["single", "burst"]
        for weapon_id, config in weapons.items():
            modes = b.weapon_fire_modes(config)
            assert ("auto" in modes) is bool(config["automatic"]), weapon_id
        assert b.weapon_fire_modes({"automatic": True}) == ["auto"]
        assert b.weapon_fire_modes({"automatic": False}) == ["single"]
        assert b.weapon_fire_modes(
            {"automatic": True, "fire_modes": ["auto", "invalid", "auto", "burst"]}
        ) == ["auto", "burst"]
        assert b.weapon_fire_modes({"fire_modes": []}) == ["single"]
        assert b.weapon_params(weapons["rifle_m24"])["reserve_ammo"] == 40
        assert b.weapon_params(weapons["mg_browning"])["reserve_ammo"] == 100
        assert b.weapon_params(weapons["rifle_30cal"])["burst_rounds"] == 3
        assert b.reload_result(2, 8, 5) == {"ammo_in_mag": 7, "reserve_ammo": 0, "loaded": 5}
        assert b.reload_result(6, 8, 10) == {"ammo_in_mag": 8, "reserve_ammo": 8, "loaded": 2}
        assert b.reload_result(8, 8, 10) == {"ammo_in_mag": 8, "reserve_ammo": 10, "loaded": 0}
        assert b.reload_result(0, 8, 0) == {"ammo_in_mag": 0, "reserve_ammo": 0, "loaded": 0}
        assert b.reload_result(-4, 0, -9) == {"ammo_in_mag": 0, "reserve_ammo": 0, "loaded": 0}



class TestWW1WeaponCatalog:
    def test_active_ww1_roster_has_balanced_timings_and_ammo(self):
        weapons = load_weapons()
        assert len(weapons) == 10
        assert {"smle_no1_mk3", "gewehr_98", "webley_mk6", "luger_p08", "lewis_gun",
                "mg08_15", "mills_no5", "stielhandgranate_m1917",
                "pattern_1907_bayonet", "trench_club"} == set(weapons)
        for weapon_id, config in weapons.items():
            params = b.weapon_params(config)
            assert params["bullet_speed"] > 0, weapon_id
            assert params["projectile_range"] > 0, weapon_id
            assert params["falloff_start"] <= params["range"], weapon_id
            assert 0.0 <= params["falloff_min"] <= 1.0, weapon_id
        assert b.weapon_fire_modes(weapons["smle_no1_mk3"]) == ["single"]
        assert b.weapon_fire_modes(weapons["gewehr_98"]) == ["single"]
        assert b.weapon_fire_modes(weapons["lewis_gun"]) == ["auto"]
        assert b.weapon_fire_modes(weapons["mg08_15"]) == ["auto"]
        assert b.weapon_params(weapons["smle_no1_mk3"])["reserve_ammo"] == 40
        assert b.weapon_params(weapons["gewehr_98"])["reserve_ammo"] == 30
        assert b.weapon_params(weapons["lewis_gun"])["reserve_ammo"] == 94
        assert b.weapon_params(weapons["mg08_15"])["reserve_ammo"] == 200
        assert b.weapon_params(weapons["webley_mk6"])["bullet_speed"] < 300
        assert b.weapon_params(weapons["smle_no1_mk3"])["bullet_speed"] > 700
        assert b.weapon_params(weapons["gewehr_98"])["bullet_speed"] > 700

    def test_active_ww1_enemies_cover_role_kits_for_both_sides(self):
        enemies = load_enemies()
        assert len(enemies) == 12
        for side in ("british_commonwealth", "german_empire"):
            roles = {entry["role"] for entry in enemies.values() if entry.get("side") == side}
            assert roles == {"rifleman", "bomber", "sniper", "signaller", "sergeant", "mg_gunner"}
        for enemy in enemies.values():
            assert enemy["kit"]
            assert enemy["weapon_id"] in load_weapons()


class TestRecoil:
    def test_recoil_is_deterministic_for_fixed_roll(self):
        first = b.recoil_impulse(2.3, 0.65, 0.10, 3, 0.0, 0.25)
        second = b.recoil_impulse(2.3, 0.65, 0.10, 3, 0.0, 0.25)
        assert first == second
        assert first["vertical"] > 0

    def test_sustained_fire_growth_stacks_and_caps(self):
        first = b.recoil_impulse(1.0, 0.4, 0.1, 0, 0.0, 0.0)["vertical"]
        grown = b.recoil_impulse(1.0, 0.4, 0.1, 3, 0.0, 0.0)["vertical"]
        capped = b.recoil_impulse(1.0, 0.4, 0.1, 100, 0.0, 0.0)["vertical"]
        assert grown > first
        assert capped == pytest.approx(b.RECOIL_GROWTH_CAP, abs=1e-6)
        assert b.recoil_impulse(1.0, 0.4, 0.0, 50, 0.0, 0.0)["vertical"] == pytest.approx(1.0)

    def test_ads_reduces_recoil_vertical_and_horizontal(self):
        hip = b.recoil_impulse(2.3, 0.65, 0.1, 1, 0.0, 0.5)
        ads = b.recoil_impulse(2.3, 0.65, 0.1, 1, 1.0, 0.5)
        assert ads["vertical"] == pytest.approx(hip["vertical"] * b.ADS_RECOIL_VERTICAL_SCALE)
        assert abs(ads["horizontal"]) == pytest.approx(abs(hip["horizontal"]) * b.ADS_RECOIL_HORIZONTAL_SCALE)

    def test_horizontal_pattern_alternates_and_is_bounded(self):
        signs = []
        for index in range(4):
            value = b.recoil_impulse(1.5, 0.5, 0.0, index, 0.0, 0.0)["horizontal"]
            signs.append(1 if value > 0 else -1)
            assert abs(value) <= 0.5 + 1e-9
        assert signs == [1, -1, 1, -1]
        extreme = b.recoil_impulse(1.5, 0.5, 0.0, 0, 0.0, 5.0)
        assert abs(extreme["horizontal"]) <= 0.5 * (0.55 * 0.55 + 0.45) + 1e-9
        centered = b.recoil_impulse(1.5, 0.5, 0.0, 0, 0.0, 0.0)
        drifted = b.recoil_impulse(1.5, 0.5, 0.0, 0, 0.0, 0.0, 0.25)
        assert drifted["horizontal"] > centered["horizontal"]
        clamped = b.recoil_impulse(1.5, 0.5, 0.0, 0, 0.0, 0.0, 9.0)
        assert clamped["horizontal"] == pytest.approx(
            b.recoil_impulse(1.5, 0.5, 0.0, 0, 0.0, 0.0, 1.0)["horizontal"]
        )

    def test_recovery_decays_toward_zero_without_permanent_drift(self):
        one = b.recover_recoil(4.0, -2.0, 8.5, 0.1)
        assert 0 < one["pitch"] < 4.0
        assert -2.0 < one["yaw"] < 0
        later = b.recover_recoil(one["pitch"], one["yaw"], 8.5, 0.5)
        assert abs(later["pitch"]) < abs(one["pitch"])
        snapped = b.recover_recoil(0.0004, -0.0004, 9.0, 1.0)
        assert snapped == {"pitch": 0.0, "yaw": 0.0}
        unchanged = b.recover_recoil(1.0, -1.0, 9.0, 0.0)
        assert unchanged == {"pitch": 1.0, "yaw": -1.0}


class TestSpread:
    def test_ads_reduces_spread_and_movement_crouch_bloom_apply(self):
        hip = b.spread_degrees(1.0, 0.2, 0.8, 0.0, False, False, 0.0)
        ads = b.spread_degrees(1.0, 0.2, 0.8, 1.0, False, False, 0.0)
        moving = b.spread_degrees(1.0, 0.2, 0.8, 0.0, True, False, 0.0)
        crouched = b.spread_degrees(1.0, 0.2, 0.8, 0.0, True, True, 0.0)
        bloomed = b.spread_degrees(1.0, 0.2, 0.8, 0.0, False, False, 1.5)
        assert ads < hip
        assert moving > hip
        assert crouched < moving
        assert bloomed == pytest.approx(hip + 1.5)

    def test_mg_bloom_caps_through_mission_params(self):
        params = b.weapon_params(load_legacy_ww2_content()["weapons"]["mg_browning"])
        bloom = 0.0
        for _ in range(40):
            bloom = min(bloom + params["spread_bloom"], params["spread_max"])
        assert bloom == params["spread_max"]
        spread = b.spread_degrees(
            params["spread_hip"],
            params["spread_ads"],
            params["spread_move"],
            0.0,
            False,
            False,
            bloom,
        )
        assert spread > params["spread_hip"]

    def test_cone_spread_direction_is_deterministic_and_bounded(self):
        forward = (0.0, 0.0, -1.0)
        a = b.apply_spread_direction(forward, 4.0, 0.37, 0.81)
        again = b.apply_spread_direction(forward, 4.0, 0.37, 0.81)
        assert a == again
        angle = math.degrees(math.acos(max(-1.0, min(1.0, b._vec_dot(a, forward)))))
        assert 0.0 <= angle <= 4.0 + 1e-6
        assert b.apply_spread_direction(forward, 0.0, 0.9, 0.9) == forward
        vertical = b.apply_spread_direction((0.0, 1.0, 0.0), 2.0, 0.5, 0.5)
        assert vertical[1] > 0.9
        rng_a = random.Random(7)
        rng_b = random.Random(7)
        seq_a = [b.apply_spread_direction(forward, 3.0, rng_a.random(), rng_a.random()) for _ in range(5)]
        seq_b = [b.apply_spread_direction(forward, 3.0, rng_b.random(), rng_b.random()) for _ in range(5)]
        assert seq_a == seq_b


class TestHitZonesAndDamage:
    def test_zone_multipliers_and_priority(self):
        assert b.zone_multiplier("head") == b.HEADSHOT_MULTIPLIER == pytest.approx(2.75)
        assert b.zone_multiplier("torso") == 1.0
        assert b.zone_multiplier("arm") == pytest.approx(0.70)
        assert b.zone_multiplier("leg") == pytest.approx(0.65)
        assert b.zone_multiplier("unknown") == 1.0
        assert b.is_valid_zone("head")
        assert not b.is_valid_zone("tail")
        assert b.zone_priority("head") > b.zone_priority("torso") > b.zone_priority("arm")

    def test_falloff_curve_and_bounds(self):
        assert b.distance_falloff(0.0, 50.0, 80.0, 0.6) == 1.0
        assert b.distance_falloff(50.0, 50.0, 80.0, 0.6) == 1.0
        assert b.distance_falloff(65.0, 50.0, 80.0, 0.6) == pytest.approx(0.8)
        assert b.distance_falloff(80.0, 50.0, 80.0, 0.6) == pytest.approx(0.6)
        assert b.distance_falloff(150.0, 50.0, 80.0, 0.6) == pytest.approx(0.6)
        assert b.distance_falloff(10.0, 50.0, 40.0, 0.5) == 1.0
        assert b.distance_falloff(60.0, 50.0, 40.0, 0.5) == pytest.approx(0.5)

    def test_headshot_kills_standard_infantry_but_sergeant_may_survive(self):
        weapons = load_legacy_ww2_content()["weapons"]
        enemies = load_legacy_ww2_content()["enemies"]
        garand = b.weapon_params(weapons["rifle_m24"])
        soldier = enemies["german_soldier"]
        sergeant = enemies["german_sergeant"]
        for roll in (35, 40, 45):
            dmg = b.calculate_hit_damage(
                roll,
                "head",
                5.0,
                garand["range"],
                garand["falloff_start"],
                garand["falloff_min"],
                soldier["armor_value"],
            )
            assert dmg >= soldier["health"], f"standard infantry headshot should kill at roll {roll}"
        low_sergeant = b.calculate_hit_damage(
            35, "head", 5.0, garand["range"], garand["falloff_start"], garand["falloff_min"], sergeant["armor_value"]
        )
        high_sergeant = b.calculate_hit_damage(
            45, "head", 5.0, garand["range"], garand["falloff_start"], garand["falloff_min"], sergeant["armor_value"]
        )
        assert low_sergeant < sergeant["health"]
        assert high_sergeant >= sergeant["health"]

    def test_torso_arms_legs_and_armor_reduction_order(self):
        torso = b.calculate_hit_damage(40, "torso", 5.0, 80.0, 50.0, 0.62, 2.0)
        arm = b.calculate_hit_damage(40, "arm", 5.0, 80.0, 50.0, 0.62, 2.0)
        leg = b.calculate_hit_damage(40, "leg", 5.0, 80.0, 50.0, 0.62, 2.0)
        assert torso == 20
        assert arm < torso
        assert leg < arm
        assert b.calculate_hit_damage(40, "torso", 5.0, 80.0, 50.0, 0.62, 0.0) == 40
        assert b.calculate_hit_damage(40, "head", 5.0, 80.0, 50.0, 0.62, 2.0) == 82
        assert b.calculate_hit_damage(1, "leg", 999.0, 10.0, 1.0, 0.01, 4.0) == 1

    def test_shotgun_pellet_split(self):
        assert b.pellet_damage(60, 8) == 7
        assert b.pellet_damage(40, 8) == 5
        assert b.pellet_damage(45, 1) == 45
        assert b.pellet_damage(1, 8) == 1


class TestHitGeometry:
    def test_rays_hit_expected_body_zones(self):
        cases = [
            ((0.0, 0.72, 5.0), (0.0, 0.0, -1.0), "head", "head", 4.84),
            ((0.0, 0.25, 5.0), (0.0, 0.0, -1.0), "torso", "torso", 4.85),
            ((-0.33, 0.23, 5.0), (0.0, 0.0, -1.0), "arm", "arm_l", 4.90),
            ((0.33, 0.23, 5.0), (0.0, 0.0, -1.0), "arm", "arm_r", 4.90),
            ((-0.13, -0.42, 5.0), (0.0, 0.0, -1.0), "leg", "leg_l", 4.88),
            ((0.13, -0.42, 5.0), (0.0, 0.0, -1.0), "leg", "leg_r", 4.88),
        ]
        for origin, direction, zone, part, distance in cases:
            hit = b.locate_hit(origin, direction, (0.0, 0.0, 0.0), 0.0)
            assert hit is not None
            assert hit["zone"] == zone
            assert hit["part"] == part
            assert hit["distance"] == pytest.approx(distance, abs=1e-5)
            assert hit["point"][2] == pytest.approx(5.0 - distance, abs=1e-5)

    def test_misses_dead_targets_and_wall_obstruction(self):
        assert b.locate_hit((0.0, 1.3, 5.0), (0.0, 0.0, -1.0), (0.0, 0.0, 0.0), 0.0) is None
        assert b.locate_hit((0.0, -0.42, 5.0), (0.0, 0.0, -1.0), (0.0, 0.0, 0.0), 0.0) is None
        assert b.locate_hit((0.0, 0.72, 5.0), (0.0, 0.0, 1.0), (0.0, 0.0, 0.0), 0.0) is None
        assert b.locate_hit((0.0, 0.72, 5.0), (0.0, 0.0, -1.0), (0.0, 0.0, 0.0), 0.0, alive=False) is None
        blocked = b.locate_hit((0.0, 0.72, 5.0), (0.0, 0.0, -1.0), (0.0, 0.0, 0.0), 0.0, max_distance=3.0)
        assert blocked is None
        assert b.is_hit_blocked(4.84, 3.0)
        assert not b.is_hit_blocked(2.0, 3.0)
        assert not b.is_hit_blocked(2.0, -1.0)

    def test_yaw_rotation_and_offset_target(self):
        hit = b.locate_hit((10.0, 0.25, 0.33), (0.0, 0.0, -1.0), (10.0, 0.0, 0.0), 90.0)
        assert hit is not None
        assert hit["zone"] == "arm"
        x_rot = math.sqrt(0.5) * 5.0
        angled = b.locate_hit(
            (10.0 + x_rot, 0.72, 5.0 + x_rot),
            (-math.sqrt(0.5), 0.0, -math.sqrt(0.5)),
            (10.0, 0.0, 5.0),
            45.0,
        )
        assert angled is not None
        assert angled["zone"] == "head"
        assert angled["distance"] == pytest.approx(4.84, abs=1e-4)


class TestProjectileBallistics:
    def test_initial_velocity_and_analytic_advance(self):
        vel = b.initial_projectile_velocity((0.0, 0.0, -1.0), 820.0)
        assert vel == pytest.approx((0.0, 0.0, -820.0))
        fallback = b.initial_projectile_velocity((0.0, 0.0, 0.0), 100.0)
        assert fallback == pytest.approx((0.0, 0.0, -100.0))
        assert b.initial_projectile_velocity((0.0, 0.0, -1.0), -50.0) == pytest.approx((0.0, 0.0, -0.0))

        same = b.advance_projectile((1.0, 2.0, 3.0), (10.0, 0.0, -5.0), 0.0, 9.81, 0.02)
        assert same["position"] == pytest.approx((1.0, 2.0, 3.0))
        assert same["velocity"] == pytest.approx((10.0, 0.0, -5.0))

        dragless = b.advance_projectile((0.0, 1.5, 0.0), (0.0, 0.0, -400.0), 0.5, 9.81, 0.0)
        assert dragless["position"][0] == 0.0
        assert dragless["position"][1] == pytest.approx(1.5 - 0.5 * 9.81 * 0.25)
        assert dragless["position"][2] == pytest.approx(-200.0)
        assert dragless["velocity"][1] == pytest.approx(-9.81 * 0.5)
        assert dragless["velocity"][2] == pytest.approx(-400.0)

        dragged = b.advance_projectile((0.0, 1.5, 0.0), (0.0, 0.0, -400.0), 0.5, 9.81, 0.2)
        repeat = b.advance_projectile((0.0, 1.5, 0.0), (0.0, 0.0, -400.0), 0.5, 9.81, 0.2)
        assert dragged == repeat
        assert abs(dragged["position"][2]) < abs(dragless["position"][2])
        assert dragged["velocity"][2] > dragless["velocity"][2]
        assert dragged["position"][1] < 1.5
        clamped = b.advance_projectile((1.0, 1.0, 0.0), (5.0, 0.0, 0.0), 0.2, -9.81, -1.0)
        assert clamped["position"][1] == pytest.approx(1.0)
        assert clamped["position"][0] == pytest.approx(2.0)

    def test_reach_time_and_drop_differ_by_weapon_speed(self):
        assert b.projectile_reach_time(0.0, 380.0) == 0.0
        assert b.projectile_reach_time(100.0, 0.0) is None
        assert b.projectile_reach_time(0.0, 0.0) == 0.0
        assert b.projectile_reach_time(100.0, 500.0, 0.0) == pytest.approx(0.2)
        dragged = b.projectile_reach_time(100.0, 500.0, 0.05)
        assert dragged is not None and dragged > 0.2
        assert b.projectile_reach_time(100.0, 50.0, 1.0) is None

        no_drag = b.projectile_drop_at_distance(100.0, 500.0, 9.81, 0.0)
        assert no_drag == pytest.approx(0.5 * 9.81 * 0.2 * 0.2)
        drag_drop = b.projectile_drop_at_distance(100.0, 500.0, 9.81, 0.05)
        assert drag_drop is not None and drag_drop > no_drag
        assert b.projectile_drop_at_distance(100.0, 50.0, 9.81, 1.0) is None
        assert b.projectile_drop_at_distance(0.0, 380.0, 9.81, 0.03) == 0.0

        pistol = b.projectile_drop_at_distance(100.0, 380.0, 9.81, 0.03)
        garand = b.projectile_drop_at_distance(100.0, 820.0, 9.81, 0.012)
        assert pistol is not None and garand is not None
        assert pistol > garand * 2.0
        assert b.projectile_drop_at_distance(200.0, 380.0, 9.81, 0.03) > pistol

    def test_simulate_projectile_range_time_and_ground_limits(self):
        level = b.simulate_projectile((0.0, 1.5, 0.0), (0.0, 0.0, -1.0), 500.0, 9.81, 0.0, 0.05, 1.0, 100.0)
        assert level["distance"] == pytest.approx(100.0, abs=1e-4)
        assert level["hit_ground"] is False
        assert level["flight_time"] == pytest.approx(0.2, abs=1e-3)
        assert level["end_position"][2] == pytest.approx(-100.0, abs=1e-3)
        assert len(level["samples"]) == len(level["times"])
        assert level["samples"][0] == pytest.approx((0.0, 1.5, 0.0))
        assert level["samples"][-1] == pytest.approx(level["end_position"])

        ground = b.simulate_projectile((0.0, 1.5, 0.0), (0.0, 0.0, -1.0), 380.0, 9.81, 0.03, 0.05, 3.0, 500.0, 0.0)
        assert ground["hit_ground"] is True
        assert ground["end_position"][1] == pytest.approx(0.0, abs=1e-4)
        assert ground["distance"] < 500.0
        assert ground["flight_time"] > 0.0

        timed = b.simulate_projectile((0.0, 1.0, 0.0), (0.0, 0.0, -1.0), 600.0, 9.81, 0.0, 0.05, 0.05, 1000.0)
        assert timed["flight_time"] == pytest.approx(0.05)
        assert timed["distance"] == pytest.approx(30.0)

        none = b.simulate_projectile((0.0, 1.0, 0.0), (0.0, 0.0, -1.0), 600.0, 9.81, 0.0, 0.05, 1.0, 0.0)
        assert none["distance"] == 0.0
        assert len(none["samples"]) == 1
        assert none["hit_ground"] is False

        upward = b.simulate_projectile((0.0, 1.0, 0.0), (0.0, 1.0, 0.0), 5.0, 9.81, 0.0, 0.1, 1.0, 1000.0)
        assert upward["end_position"][1] > 1.0
        assert upward["end_velocity"][1] < 0.0

    def test_locate_hit_segment_prevents_tunneling(self):
        head = b.locate_hit_segment((0.0, 0.72, 5.0), (0.0, 0.72, -2.0), (0.0, 0.0, 0.0), 0.0)
        assert head is not None
        assert head["zone"] == "head"
        assert head["distance"] == pytest.approx(4.84, abs=1e-5)
        assert b.locate_hit_segment((0.0, 0.72, 5.0), (0.0, 0.72, 0.5), (0.0, 0.0, 0.0), 0.0) is None
        assert b.locate_hit_segment((0.0, 0.72, 5.0), (0.0, 0.72, 5.0), (0.0, 0.0, 0.0), 0.0) is None
        assert b.locate_hit_segment((0.0, 0.72, 5.0), (0.0, 0.72, 2.0), (0.0, 0.0, 0.0), 0.0, alive=False) is None
        # A 41 m single-tick segment at rifle speed still crosses the target.
        fast = b.locate_hit_segment((0.0, 0.72, 30.0), (0.0, 0.72, -11.0), (0.0, 0.0, 0.0), 0.0)
        assert fast is not None
        assert fast["zone"] == "head"


class TestParityFixture:
    def test_fixture_matches_python_ballistics(self):
        fixture = json.loads(FIXTURE_PATH.read_text(encoding="utf-8"))
        weapons = load_legacy_ww2_content()["weapons"]
        for case in fixture["weapon_param_cases"]:
            params = b.weapon_params(weapons[case["id"]])
            for key, expected in case["expected"].items():
                if isinstance(expected, float):
                    assert params[key] == pytest.approx(expected, abs=1e-4), f"{case['id']}:{key}"
                else:
                    assert params[key] == expected, f"{case['id']}:{key}"
        for case in fixture["recoil_cases"]:
            result = b.recoil_impulse(
                case["vertical"],
                case["horizontal"],
                case["growth"],
                case["shot_index"],
                case["aim_blend"],
                case["horizontal_roll"],
                case.get("horizontal_bias", 0.0),
            )
            assert result["vertical"] == pytest.approx(case["expected"]["vertical"], abs=1e-4)
            assert result["horizontal"] == pytest.approx(case["expected"]["horizontal"], abs=1e-4)
        for case in fixture["recovery_cases"]:
            result = b.recover_recoil(case["pitch"], case["yaw"], case["recovery_rate"], case["delta"])
            assert result["pitch"] == pytest.approx(case["expected"]["pitch"], abs=1e-4)
            assert result["yaw"] == pytest.approx(case["expected"]["yaw"], abs=1e-4)
        for case in fixture["spread_cases"]:
            result = b.spread_degrees(
                case["spread_hip"],
                case["spread_ads"],
                case["spread_move"],
                case["aim_blend"],
                case["moving"],
                case["crouched"],
                case["bloom"],
            )
            assert result == pytest.approx(case["expected"], abs=1e-4)
        for case in fixture["damage_cases"]:
            result = b.calculate_hit_damage(
                case["base_damage"],
                case["zone"],
                case["distance"],
                case["weapon_range"],
                case["falloff_start"],
                case["falloff_min"],
                case["armor_value"],
            )
            assert result == case["expected"], case["name"]
        for case in fixture["pellet_cases"]:
            assert b.pellet_damage(case["base_damage"], case["pellet_count"]) == case["expected"]
        for case in fixture["hit_cases"]:
            hit = b.locate_hit(
                case["origin"],
                case["direction"],
                case["target_pos"],
                case["target_yaw"],
                case["max_distance"],
                case["alive"],
            )
            expected = case["expected"]
            if not expected["hit"]:
                assert hit is None, case["name"]
                continue
            assert hit is not None, case["name"]
            assert hit["zone"] == expected["zone"], case["name"]
            assert hit["part"] == expected["part"], case["name"]
            assert hit["distance"] == pytest.approx(expected["distance"], abs=1e-4), case["name"]
            for i in range(3):
                assert hit["point"][i] == pytest.approx(expected["point"][i], abs=1e-4), case["name"]
        for case in fixture["spread_dir_cases"]:
            result = b.apply_spread_direction(case["forward"], case["spread"], case["roll_u"], case["roll_v"])
            for i in range(3):
                assert result[i] == pytest.approx(case["expected"][i], abs=1e-4), case["name"]
        for case in fixture["segment_cases"]:
            hit = b.locate_hit_segment(
                case["start"], case["end"], case["target_pos"], case["target_yaw"], case["alive"]
            )
            expected = case["expected"]
            if not expected["hit"]:
                assert hit is None, case["name"]
                continue
            assert hit is not None, case["name"]
            assert hit["zone"] == expected["zone"], case["name"]
            assert hit["part"] == expected["part"], case["name"]
            assert hit["distance"] == pytest.approx(expected["distance"], abs=1e-4), case["name"]
            for i in range(3):
                assert hit["point"][i] == pytest.approx(expected["point"][i], abs=1e-4), case["name"]
        for case in fixture["projectile_step_cases"]:
            velocity = b.initial_projectile_velocity(case["direction"], case["speed"])
            position = tuple(float(v) for v in case["origin"])
            expected = case["expected"]
            for i in range(3):
                assert velocity[i] == pytest.approx(expected["initial_velocity"][i], abs=1e-4), case["name"]
            for _ in range(int(case["steps"])):
                stepped = b.advance_projectile(
                    position, velocity, case["delta"], case["gravity"], case["drag"]
                )
                position = stepped["position"]
                velocity = stepped["velocity"]
            for i in range(3):
                assert position[i] == pytest.approx(expected["position"][i], abs=1e-4), case["name"]
                assert velocity[i] == pytest.approx(expected["velocity"][i], abs=1e-4), case["name"]
        for case in fixture["drop_cases"]:
            reach = b.projectile_reach_time(case["distance"], case["speed"], case["drag"])
            drop = b.projectile_drop_at_distance(
                case["distance"], case["speed"], case["gravity"], case["drag"]
            )
            expected = case["expected"]
            if expected["reach_valid"]:
                assert reach is not None, case["name"]
                assert reach == pytest.approx(expected["reach_time"], abs=1e-4), case["name"]
            else:
                assert reach is None, case["name"]
            if expected["drop_valid"]:
                assert drop is not None, case["name"]
                assert drop == pytest.approx(expected["drop"], abs=1e-4), case["name"]
            else:
                assert drop is None, case["name"]
        for case in fixture["trajectory_cases"]:
            result = b.simulate_projectile(
                case["origin"],
                case["direction"],
                case["speed"],
                case["gravity"],
                case["drag"],
                case["delta"],
                case["max_time"],
                case["max_range"],
                case["ground_y"],
            )
            expected = case["expected"]
            for i in range(3):
                assert result["end_position"][i] == pytest.approx(expected["end_position"][i], abs=1e-3), case["name"]
                assert result["end_velocity"][i] == pytest.approx(expected["end_velocity"][i], abs=1e-3), case["name"]
            assert result["flight_time"] == pytest.approx(expected["flight_time"], abs=1e-3), case["name"]
            assert result["distance"] == pytest.approx(expected["distance"], abs=1e-3), case["name"]
            assert result["hit_ground"] == expected["hit_ground"], case["name"]
            assert len(result["samples"]) == expected["samples"], case["name"]
            assert len(result["times"]) == expected["times"], case["name"]

    def test_fixture_builder_reports_current(self):
        completed = subprocess.run(
            [sys.executable, str(ROOT / "tools" / "build_combat_parity_fixtures.py"), "--check"],
            capture_output=True,
            text=True,
            check=False,
        )
        assert completed.returncode == 0, completed.stdout + completed.stderr


class TestWeaponDataValidation:
    def test_new_optional_fields_accept_valid_and_reject_invalid(self):
        validate_weapons({
            "rifle": {
                "damage_min": 10,
                "damage_max": 20,
                "recoil_vertical": 1.5,
                "recoil_horizontal": 0.4,
                "recoil_recovery": 8.0,
                "recoil_growth": 0.05,
                "spread_hip": 0.8,
                "spread_ads": 0.1,
                "spread_move": 0.7,
                "spread_bloom": 0.4,
                "spread_max": 2.0,
                "spread_recovery": 4.0,
                "falloff_start": 20,
                "falloff_min": 0.5,
                "pellet_count": 1,
                "automatic": False,
                "fire_modes": ["single", "burst"],
                "reserve_ammo": 24,
                "burst_rounds": 3,
                "range": 50,
                "fire_rate": 0.2,
                "reload_time": 1.2,
                "magazine_size": 8,
                "recoil_horizontal_bias": -0.15,
                "bullet_speed": 700,
                "bullet_gravity": 9.81,
                "bullet_drag": 0.02,
                "projectile_lifetime": 1.0,
                "projectile_range": 450,
            }
        })
        invalid_entries = [
            {"recoil_vertical": -1},
            {"recoil_horizontal": "high"},
            {"recoil_recovery": 0},
            {"recoil_growth": -0.1},
            {"spread_hip": True},
            {"spread_ads": -0.2},
            {"spread_max": -2},
            {"falloff_start": -1},
            {"falloff_min": 1.5},
            {"pellet_count": 0},
            {"pellet_count": 2.5},
            {"automatic": "yes"},
            {"range": 0},
            {"fire_rate": -0.1},
            {"reload_time": 0},
            {"magazine_size": 0},
            {"recoil_horizontal_bias": 1.5},
            {"recoil_horizontal_bias": "right"},
            {"bullet_speed": 0},
            {"bullet_speed": -10},
            {"bullet_gravity": 0},
            {"bullet_drag": -0.01},
            {"bullet_drag": "none"},
            {"projectile_lifetime": 0},
            {"projectile_range": -5},
            {"fire_modes": []},
            {"fire_modes": "single"},
            {"fire_modes": ["invalid"]},
            {"fire_modes": ["single", "single"]},
            {"fire_modes": ["auto"], "automatic": False},
            {"fire_modes": ["single"], "automatic": True},
            {"reserve_ammo": 0},
            {"reserve_ammo": -3},
            {"reserve_ammo": 2.5},
            {"reserve_ammo": True},
            {"burst_rounds": 0},
            {"burst_rounds": 11},
            {"burst_rounds": "3"},
        ]
        for extra in invalid_entries:
            weapon = {"damage_min": 10, "damage_max": 20}
            weapon.update(extra)
            with pytest.raises(ValidationFailedError):
                validate_weapons({"rifle": weapon})
