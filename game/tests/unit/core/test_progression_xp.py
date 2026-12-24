"""Unit tests — progression XP curve, level ups and specialization unlocks."""

import pytest

from core.progression import (
    add_xp,
    check_specialization_unlock,
    get_specialization_requirements,
    total_xp_for_level,
    xp_needed_for_level,
)
from core.roster import Mercenary


class TestXPCurve:
    def test_xp_curve_values(self):
        assert xp_needed_for_level(1) == 100
        assert xp_needed_for_level(2) == 150
        assert xp_needed_for_level(3) == 225
        assert xp_needed_for_level(4) == 337  # int(100 * 1.5^3)
        assert total_xp_for_level(1) == 0
        assert total_xp_for_level(2) == 100
        assert total_xp_for_level(3) == 250
        assert total_xp_for_level(4) == 475

    def test_add_xp_levels_up_at_threshold(self):
        merc = Mercenary(uuid="m1")
        assert add_xp(merc, 99) is False
        assert merc.level == 1
        assert add_xp(merc, 1) is True
        assert merc.level == 2
        assert merc.xp == 100

    def test_add_xp_can_level_multiple_times(self):
        merc = Mercenary(uuid="m1")
        assert add_xp(merc, 475) is True
        assert merc.level == 4
        assert merc.xp == 475

    def test_negative_xp_rejected(self):
        with pytest.raises(ValueError):
            add_xp(Mercenary(uuid="m1"), -5)


class TestSpecializations:
    def test_requirements_per_class(self):
        assert get_specialization_requirements("vanguard") == {
            "shield_mastery": 5,
            "weapon_specialist": 10,
        }
        assert get_specialization_requirements("support") == {
            "heal_specialist": 5,
            "supply_master": 10,
        }
        assert get_specialization_requirements("unknown") == {
            "misc_mastery": 3,
            "specialist_ultimate": 6,
        }

    def test_unlock_thresholds(self):
        merc = Mercenary(uuid="m1", class_type="vanguard", level=5)
        assert check_specialization_unlock(merc, "shield_mastery") is True
        assert check_specialization_unlock(merc, "weapon_specialist") is False
        merc.level = 10
        assert check_specialization_unlock(merc, "weapon_specialist") is True
        assert check_specialization_unlock(merc, "does_not_exist") is False

    def test_specialist_unlocks_earlier(self):
        merc = Mercenary(uuid="m1", class_type="specialist", level=3)
        assert check_specialization_unlock(merc, "misc_mastery") is True
        assert check_specialization_unlock(merc, "specialist_ultimate") is False
