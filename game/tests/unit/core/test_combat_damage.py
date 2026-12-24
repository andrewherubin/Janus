"""Unit tests — combat damage, armor, downed/bleed-out and revive rules."""

import random

import pytest

from core.combat import (
    Weapon,
    apply_armor_reduction,
    calculate_base_damage,
    check_downed_state,
    check_friendly_fire,
    check_revive_capability,
    perform_revive,
    update_bleed_timer,
)
from core.roster import Mercenary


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
        assert len(set(first)) > 1  # actually varies across calls/samples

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


class TestDownedAndBleedOut:
    def test_downed_threshold_is_below_25_percent(self):
        merc = Mercenary(uuid="m1", max_health=100, health=25)
        assert not check_downed_state(merc)  # exactly 25% is still standing
        merc.health = 24
        assert check_downed_state(merc)
        merc.health = 0
        assert check_downed_state(merc)

    def test_bleed_out_timer_decreases_and_kills(self):
        merc = Mercenary(uuid="m1", bleed_timer=5.0)
        update_bleed_timer(merc, 2.0)
        assert merc.bleed_timer == pytest.approx(3.0)
        assert merc.state != "dead"
        update_bleed_timer(merc, 3.0)
        assert merc.bleed_timer == pytest.approx(0.0)
        assert merc.state == "dead"


class TestRevive:
    def test_only_support_can_revive(self):
        assert check_revive_capability(Mercenary(uuid="s", class_type="support"))
        assert not check_revive_capability(Mercenary(uuid="v", class_type="vanguard"))

    def test_support_revive_restores_target_and_costs_health(self):
        target = Mercenary(uuid="t1", class_type="vanguard", max_health=100, health=10)
        reviver = Mercenary(uuid="r1", class_type="support", max_health=100, health=100)
        assert perform_revive(reviver, target) is True
        assert target.health == 60  # restored up to 50
        assert reviver.health == 75  # paid 25 health cost

    def test_non_support_cannot_revive(self):
        target = Mercenary(uuid="t1", max_health=100, health=10)
        reviver = Mercenary(uuid="r1", class_type="vanguard", health=100)
        assert perform_revive(reviver, target) is False
        assert target.health == 10

    def test_cannot_revive_non_downed_target(self):
        target = Mercenary(uuid="t1", max_health=100, health=80)
        reviver = Mercenary(uuid="r1", class_type="support", health=100)
        assert perform_revive(reviver, target) is False

    def test_reviver_with_too_low_health_cannot_revive(self):
        target = Mercenary(uuid="t1", max_health=100, health=10)
        reviver = Mercenary(uuid="r1", class_type="support", health=25)
        assert perform_revive(reviver, target) is False

    def test_dead_reviver_or_target_cannot_revive(self):
        target = Mercenary(uuid="t1", max_health=100, health=10)
        dead_reviver = Mercenary(uuid="r1", class_type="support", health=100, state="dead")
        assert perform_revive(dead_reviver, target) is False

        dead_target = Mercenary(uuid="t2", max_health=100, health=0, state="dead")
        reviver = Mercenary(uuid="r2", class_type="support", health=100)
        assert perform_revive(reviver, dead_target) is False

    def test_extract_dead_merc_stays_dead(self):
        from core.combat import extract_merc

        merc = Mercenary(uuid="dead", state="dead")
        extract_merc(merc)
        assert merc.state == "dead"
        alive = Mercenary(uuid="alive")
        extract_merc(alive)
        assert alive.state == "extracted"
