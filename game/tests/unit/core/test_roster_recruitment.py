"""Unit tests — roster, recruitment probabilities and equipment capacity."""

import random

import pytest
from core.roster import (
    CLASS_TO_ROLE,
    ROLE_TO_CLASS,
    ClassCapacity,
    Mercenary,
    PlayerRoster,
    RecruitProbability,
    recruit_merc,
)


class FixedRNG:
    """Deterministic RNG returning a fixed float."""

    def __init__(self, value: float):
        self.value = value
        self.calls = 0

    def random(self) -> float:
        self.calls += 1
        return self.value


class TestRecruitProbability:
    def test_common_rarity_baseline_about_80_percent(self):
        rng = random.Random(12345)
        roller = RecruitProbability(rng=rng, level=1)
        counts = {"common": 0, "uncommon": 0, "rare": 0}
        for _ in range(15000):
            counts[roller.roll_for_rarity()] += 1

        assert 0.78 <= counts["common"] / 15000 <= 0.82
        assert 0.05 <= counts["rare"] / 15000 <= 0.085
        assert counts["common"] + counts["uncommon"] + counts["rare"] == 15000

    def test_rare_rarity_baseline_is_one_in_fifteen(self):
        rng = random.Random(2026)
        roller = RecruitProbability(rng=rng, level=1)
        rare_count = sum(1 for _ in range(15000) if roller.roll_for_rarity() == "rare")
        assert 850 <= rare_count <= 1150  # 1/15 of 15000 = 1000

    def test_thresholds_at_level_one(self):
        assert RecruitProbability(rng=FixedRNG(0.01), level=1).roll_for_rarity() == "rare"
        assert RecruitProbability(rng=FixedRNG(0.50), level=1).roll_for_rarity() == "common"
        assert RecruitProbability(rng=FixedRNG(0.95), level=1).roll_for_rarity() == "uncommon"

    def test_level_bonus_shifts_common_to_uncommon(self):
        level_one = RecruitProbability(rng=FixedRNG(0.70), level=1)
        level_five = RecruitProbability(rng=FixedRNG(0.70), level=5)
        assert level_one.roll_for_rarity() == "common"
        assert level_five.roll_for_rarity() == "uncommon"
        assert level_five.rarity_bonus == pytest.approx(0.20)
        assert level_five.common_chance == pytest.approx(0.60)
        assert level_five.rare_chance == pytest.approx(1.0 / 15.0)

    def test_roll_for_rarity_returns_valid_rarity(self):
        roller = RecruitProbability(seed=7)
        for _ in range(100):
            assert roller.roll_for_rarity() in {"common", "uncommon", "rare"}

    def test_probability_properties_sum_to_one(self):
        roller = RecruitProbability(seed=7, level=3)
        assert roller.rare_chance + roller.common_chance + roller.uncommon_chance == pytest.approx(1.0)
        assert roller.uncommon_chance == pytest.approx(1.0 - roller.common_chance - roller.rare_chance)


class TestRecruitMerc:
    def test_seeded_recruitment_is_deterministic(self):
        first = recruit_merc(rng_seed=42, level=2, class_type="marksman")
        second = recruit_merc(rng_seed=42, level=2, class_type="marksman")
        assert first.uuid == second.uuid
        assert first.rarity == second.rarity
        assert first.class_type == "marksman"
        assert first.level == 2

    def test_unknown_class_rejected(self):
        with pytest.raises(ValueError):
            recruit_merc(rng_seed=1, class_type="wizard")

    def test_unseeded_recruitment_returns_uuid(self):
        first = recruit_merc(class_type="support")
        second = recruit_merc(class_type="support")
        assert first.uuid and second.uuid
        assert first.uuid != second.uuid
        assert first.rarity in {"common", "uncommon", "rare"}


class TestClassCapacity:
    @pytest.mark.parametrize(
        "class_type,expected",
        [("vanguard", 4), ("marksman", 3), ("support", 2), ("specialist", 3)],
    )
    def test_capacity_values(self, class_type, expected):
        assert ClassCapacity.get_class_capacity(class_type) == expected

    def test_unknown_class_defaults_to_three(self):
        assert ClassCapacity.get_class_capacity("unknown") == 3

    def test_ww1_role_to_class_mapping_matches_capacity_slots(self):
        assert ROLE_TO_CLASS == {
            "rifleman": "vanguard",
            "bomber": "specialist",
            "sniper": "marksman",
            "signaller": "support",
        }
        assert CLASS_TO_ROLE == {value: key for key, value in ROLE_TO_CLASS.items()}
        assert ClassCapacity.get_class_capacity(ROLE_TO_CLASS["rifleman"]) == 4
        assert ClassCapacity.get_class_capacity(ROLE_TO_CLASS["bomber"]) == 3
        assert ClassCapacity.get_class_capacity(ROLE_TO_CLASS["sniper"]) == 3
        assert ClassCapacity.get_class_capacity(ROLE_TO_CLASS["signaller"]) == 2

    def test_equip_respects_capacity_and_uniqueness(self):
        merc = Mercenary(uuid="m1", class_type="support")
        assert merc.equip("item_a")
        assert merc.equip("item_a") is False  # duplicate while capacity remains
        assert merc.equip("item_b")
        assert not merc.equip("item_c")  # capacity 2 reached
        assert not merc.equip("item_a")  # duplicates rejected

    def test_can_equip_without_item_id_allows_slot_check(self):
        merc = Mercenary(uuid="m1", class_type="support")
        assert merc.can_equip() is True
        assert merc.equip("a") and merc.equip("b")
        assert merc.can_equip() is False

    def test_vanguard_can_equip_four(self):
        merc = Mercenary(uuid="m2", class_type="vanguard")
        for i in range(4):
            assert merc.equip(f"item_{i}")
        assert not merc.equip("item_4")


class TestPlayerRoster:
    def test_roster_cap_is_three(self):
        roster = PlayerRoster("player_1")
        for i in range(3):
            assert roster.add_merc(Mercenary(uuid=f"m{i}"))
        assert roster.get_count() == 3
        assert not roster.can_recruit()
        assert not roster.add_merc(Mercenary(uuid="m3"))

    def test_get_merc_by_uuid(self):
        roster = PlayerRoster("player_1")
        merc = Mercenary(uuid="m1")
        roster.add_merc(merc)
        assert roster.get_merc("m1") is merc
        assert roster.get_merc("missing") is None

    def test_mercenaries_property_returns_backing_list(self):
        roster = PlayerRoster("player_1")
        merc = Mercenary(uuid="m1")
        roster.add_merc(merc)
        assert roster.mercenaries == [merc]
        assert roster.mercenaries is roster.mercs
