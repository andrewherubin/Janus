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
    can_revive_capabilities,
    can_revive_key,
    can_revive_profile,
    can_revive_resolved,
    check_friendly_fire,
    is_downed_health,
    revive_channel_seconds,
    revive_health_result,
    revive_heal_amount,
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
