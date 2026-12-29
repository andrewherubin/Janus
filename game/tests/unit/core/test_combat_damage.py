"""Unit tests - combat damage, armor, downed threshold and capability revive rules."""

from __future__ import annotations

import random

import pytest
from core.combat import (
    REVIVE_AID_THRESHOLD,
    REVIVE_BLEEDOUT_SECONDS,
    REVIVE_CHANNEL_STANDARD_S,
    REVIVE_CHANNEL_TRAIT_S,
    REVIVE_HEALTH_COST,
    REVIVE_MAX_HEAL,
    Weapon,
    apply_armor_reduction,
    calculate_base_damage,
    calculate_hit_damage,
    can_revive_capabilities,
    can_revive_key,
    can_revive_profile,
    can_revive_resolved,
    check_friendly_fire,
    distance_falloff,
    is_downed_health,
    is_valid_zone,
    revive_channel_seconds,
    revive_health_result,
    revive_heal_amount,
    zone_multiplier,
)


class TestDamage:
    def test_damage_within_weapon_bounds(self):
        weapon = Weapon(damage_min=35, damage_max=45)
        rng = random.Random(1)
        for _ in range(200):
            assert 35 <= calculate_base_damage(weapon, rng) <= 45

    def test_damage_is_deterministic_with_seed(self):
        weapon = Weapon(damage_min=10, damage_max=100)
        rng_a = random.Random(42)
        rng_b = random.Random(42)
        first = [calculate_base_damage(weapon, rng_a) for _ in range(10)]
        second = [calculate_base_damage(weapon, rng_b) for _ in range(10)]
        assert first == second
        assert len(set(first)) > 1

    def test_invalid_weapon_bounds_rejected(self):
        with pytest.raises(ValueError):
            Weapon(damage_min=10, damage_max=5)

    @pytest.mark.parametrize(
        "base,armor,expected",
        [(100, 0, 100), (100, 1, 75), (100, 2, 50), (100, 3, 25), (100, 4, 1), (10, 1, 7)],
    )
    def test_armor_reduction_formula(self, base, armor, expected):
        assert apply_armor_reduction(base, armor) == expected


class TestHitZoneDamage:
    @pytest.mark.parametrize(
        "zone,expected",
        [("head", 2.75), ("torso", 1.0), ("arm", 0.70), ("leg", 0.65)],
    )
    def test_zone_multipliers(self, zone, expected):
        assert zone_multiplier(zone) == pytest.approx(expected)

    def test_zone_multiplier_defaults_to_torso(self):
        assert zone_multiplier("unknown") == pytest.approx(1.0)
        assert zone_multiplier("") == pytest.approx(1.0)

    @pytest.mark.parametrize(
        "zone,expected",
        [("head", True), ("torso", True), ("arm", True), ("leg", True), ("unknown", False), ("", False)],
    )
    def test_is_valid_zone(self, zone, expected):
        assert is_valid_zone(zone) is expected

    @pytest.mark.parametrize(
        "distance,start,weapon_range,falloff_min,expected",
        [
            (0.0, 55.0, 240.0, 0.62, 1.0),
            (55.0, 55.0, 240.0, 0.62, 1.0),
            (100.0, 55.0, 240.0, 0.62, pytest.approx(0.908, abs=1e-3)),
            (240.0, 55.0, 240.0, 0.62, 0.62),
            (400.0, 55.0, 240.0, 0.62, 0.62),
        ],
    )
    def test_distance_falloff(self, distance, start, weapon_range, falloff_min, expected):
        assert distance_falloff(distance, start, weapon_range, falloff_min) == pytest.approx(expected)

    @pytest.mark.parametrize(
        "base,zone,distance,expected",
        [
            # Torso reference at point blank.
            (50, "torso", 0.0, 50),
            # Headshot is ~2.75x torso.
            (50, "head", 0.0, 137),
            # Limb hits are weaker.
            (50, "arm", 0.0, 35),
            (50, "leg", 0.0, 32),
            # Distance falloff reduces damage.
            (50, "torso", 240.0, 31),
            # Every hit still registers (floor at 1): tiny damage at long range.
            (1, "leg", 400.0, 1),
        ],
    )
    def test_calculate_hit_damage(self, base, zone, distance, expected):
        assert calculate_hit_damage(base, zone, distance, 240.0, 55.0, 0.62) == expected

    def test_headshot_lethal_at_range_while_limb_is_not(self):
        # Same rifle, same range: head kills where a limb hit wounds.
        head = calculate_hit_damage(50, "head", 120.0, 240.0, 55.0, 0.62)
        torso = calculate_hit_damage(50, "torso", 120.0, 240.0, 55.0, 0.62)
        leg = calculate_hit_damage(50, "leg", 120.0, 240.0, 55.0, 0.62)
        assert head > torso > leg
        assert head >= 80  # headshot puts a 50-damage rifle into lethal territory
        assert leg < torso

    def test_armor_reduces_damage(self):
        unarmored = calculate_hit_damage(100, "torso", 10.0, 240.0, 55.0, 0.62, 0.0)
        armored = calculate_hit_damage(100, "torso", 10.0, 240.0, 55.0, 0.62, 2.0)
        assert 1 <= armored < unarmored


class TestFriendlyFireInvariant:
    def test_friendly_fire_is_always_disabled(self):
        assert check_friendly_fire(1, 2) is False
        assert check_friendly_fire(1, 1) is False
        assert check_friendly_fire("a", "b") is False


class TestDownedThreshold:
    @pytest.mark.parametrize(
        "health,max_health,expected",
        [(25, 100, False), (24, 100, True), (0, 100, True), (17, 70, True), (18, 70, False)],
    )
    def test_downed_below_25_percent(self, health, max_health, expected):
        assert is_downed_health(health, max_health) is expected


class TestReviveRules:
    def test_constants(self):
        assert REVIVE_HEALTH_COST == 25
        assert REVIVE_MAX_HEAL == 50
        assert REVIVE_BLEEDOUT_SECONDS == 30.0
        assert REVIVE_CHANNEL_STANDARD_S == 4.0
        assert REVIVE_CHANNEL_TRAIT_S == 3.0
        assert REVIVE_AID_THRESHOLD == 2.0

    def test_revive_health_result_costs_and_caps(self):
        standard = revive_health_result(100, 10, 100)
        assert standard == {"reviver_health": 75, "target_health": 60, "heal": 50}
        capped = revive_health_result(100, 0, 40)
        assert capped == {"reviver_health": 75, "target_health": 40, "heal": 40}
        low = revive_health_result(26, 0, 100)
        assert low["reviver_health"] == 1
        assert revive_heal_amount(110, 100) == 0
        assert revive_heal_amount(90, 100) == 10

    def test_capability_revive_requires_aid_two(self):
        assert can_revive_capabilities({"aid": 2}) is True
        assert can_revive_capabilities({"aid": 4.2}) is True
        assert can_revive_capabilities({"aid": 1.99}) is False
        assert can_revive_capabilities({"aid": True}) is False
        assert can_revive_capabilities({}) is False
        assert can_revive_capabilities(None) is False

    def test_resolved_and_profile_snapshots(self):
        assert can_revive_resolved({"effective_capabilities": {"aid": 2}}) is True
        assert can_revive_resolved({"revive_capable": True}) is True
        assert can_revive_resolved({"capabilities": {"aid": 3}}) is True
        assert can_revive_resolved({"effective_capabilities": {"aid": 1}}) is False
        assert can_revive_resolved({}) is False
        assert can_revive_profile({"resolved_kit": {"effective_capabilities": {"aid": 3}}}) is True
        assert can_revive_profile({"effective_capabilities": {"aid": 2}}) is True
        assert can_revive_profile({"revive_capable": True}) is True
        assert can_revive_profile({"capabilities": {"aid": 1}}) is False
        assert can_revive_profile({}) is False

    def test_role_key_and_channel_seconds(self):
        assert can_revive_key("medic") is True
        assert can_revive_key("line+stretcher_bearer") is True
        assert can_revive_key("support") is True
        assert can_revive_key("line") is False
        assert can_revive_key("") is False
        assert revive_channel_seconds(False) == 4.0
        assert revive_channel_seconds(True) == 3.0
        assert revive_channel_seconds({"has_stretcher_bearer": True}) == 3.0
        assert revive_channel_seconds({"revive_channel_seconds": 2.5}) == 2.5
        assert revive_channel_seconds({"has_stretcher_bearer": False}) == 4.0
        assert revive_channel_seconds(None) == 4.0
