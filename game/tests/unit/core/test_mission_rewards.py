"""Unit tests — mission reward breakdown, player progression and specialization parity."""

from __future__ import annotations

import json
import math
from pathlib import Path

import pytest
from core.progression import (
    BASE_MISSION_XP,
    BASE_PLAYER_XP,
    HARD_MISSION_BONUS,
    PARTIAL_PLAYER_XP_SCALE,
    add_player_xp,
    apply_mission_rewards,
    calculate_mission_rewards,
    get_specialization_effect,
    get_unlocked_specializations,
    newly_unlocked_specializations,
    normalize_player_progress,
    player_level_for_xp,
    should_apply_mission_rewards,
    specialization_xp_bonus_percent,
    total_xp_for_level,
)
from core.roster import Mercenary

PARITY_FIXTURE = (
    Path(__file__).resolve().parents[4]
    / "game"
    / "tests"
    / "parity"
    / "rewards_progression_cases.json"
)


def _load_fixture() -> dict:
    return json.loads(PARITY_FIXTURE.read_text(encoding="utf-8"))


def _merc_from_case(data: dict) -> Mercenary:
    merc = Mercenary(
        uuid=str(data["uuid"]),
        class_type=str(data["class_type"]),
        level=int(data["level"]),
        xp=int(data["xp"]),
    )
    merc.state = str(data["state"])
    return merc


class TestParityFixture:
    def test_mission_reward_cases_match_python_reference(self):
        fixture = _load_fixture()
        for case in fixture["mission_reward_cases"]:
            mercs = [_merc_from_case(item) for item in case["mercenaries"]]
            breakdown = calculate_mission_rewards(
                mercs,
                case["outcome"],
                reward_multiplier=float(case["reward_multiplier"]),
                is_hard=bool(case["is_hard"]),
                player_xp=int(case["player_xp"]),
                bonus_xp_percent=float(case.get("bonus_xp_percent", 0.0)),
            )
            expected = case["expected"]
            assert breakdown["rewarded"] is expected["rewarded"], case["name"]
            assert breakdown["mission_factor"] == pytest.approx(expected["mission_factor"])
            for key in (
                "extracted_count",
                "eligible_survivor_count",
                "merc_base_xp",
                "total_merc_xp",
                "total_player_xp",
                "player_xp_before",
                "player_xp_after",
                "player_level_before",
                "player_level_after",
                "player_leveled_up",
                "level_ups",
            ):
                assert breakdown[key] == expected[key], (case["name"], key)
            assert len(breakdown["mercenaries"]) == len(expected["mercenaries"])
            expected_events = []
            for actual, exp_merc in zip(breakdown["mercenaries"], expected["mercenaries"]):
                for key in (
                    "uuid",
                    "xp_gained",
                    "xp_before",
                    "xp_after",
                    "level_before",
                    "level_after",
                    "leveled_up",
                    "specialization_bonus_percent",
                ):
                    assert actual[key] == exp_merc[key], (case["name"], key)
                for key in ("newly_unlocked_specializations", "unlocked_specializations"):
                    assert list(actual[key]) == exp_merc[key], (case["name"], key)
                for spec_id in exp_merc["newly_unlocked_specializations"]:
                    expected_events.append(
                        {"merc_uuid": exp_merc["uuid"], "specialization_id": spec_id}
                    )
            assert breakdown["newly_unlocked_specializations"] == expected_events

    def test_player_progress_normalization_cases(self):
        fixture = _load_fixture()
        for case in fixture["player_progress_cases"]:
            actual = normalize_player_progress(case["raw_xp"], case["raw_level"])
            assert actual == case["expected"], case["name"]

    def test_player_add_xp_cases(self):
        fixture = _load_fixture()
        for case in fixture["player_add_cases"]:
            result = add_player_xp(case["start"], case["amount"])
            assert result["player_xp"] == case["expected_xp"], case["name"]
            assert result["player_level"] == case["expected_level"], case["name"]
            assert result["leveled_up"] is case["leveled_up"], case["name"]


class TestRewardFormula:
    def test_constants(self):
        assert BASE_MISSION_XP == 120
        assert BASE_PLAYER_XP == 60
        assert HARD_MISSION_BONUS == pytest.approx(1.25)
        assert PARTIAL_PLAYER_XP_SCALE == pytest.approx(0.5)

    def test_idempotency_guard_allows_only_started_unclaimed_missions(self):
        assert should_apply_mission_rewards(True, False) is True
        assert should_apply_mission_rewards(True, True) is False
        assert should_apply_mission_rewards(False, False) is False
        assert should_apply_mission_rewards(False, True) is False

    def test_completed_beats_partial_for_player_xp(self):
        completed_merc = Mercenary(uuid="m1")
        completed_merc.state = "extracted"
        partial_merc = Mercenary(uuid="m2")
        partial_merc.state = "extracted"
        reserve = Mercenary(uuid="m3")
        reserve.state = "active"
        completed = calculate_mission_rewards([completed_merc], "completed")
        partial = calculate_mission_rewards([partial_merc, reserve], "partial")
        assert completed["total_player_xp"] == 60
        assert partial["total_player_xp"] == 15
        assert completed["total_player_xp"] > partial["total_player_xp"]

    def test_hard_contract_scales_mercenary_and_player_xp(self):
        merc = Mercenary(uuid="m1")
        merc.state = "extracted"
        breakdown = calculate_mission_rewards(
            [merc], "completed", reward_multiplier=1.2, is_hard=True, player_xp=0
        )
        assert breakdown["merc_base_xp"] == 180
        assert breakdown["total_merc_xp"] == 180
        assert breakdown["total_player_xp"] == 90

    def test_failed_all_dead_aborted_and_unknown_grant_zero(self):
        for outcome in ("failed", "all_dead", "aborted", "unknown"):
            merc = Mercenary(uuid="m1", level=3, xp=300)
            merc.state = "extracted"
            breakdown = apply_mission_rewards(
                [merc], outcome, reward_multiplier=1.5, is_hard=True, player_xp=250
            )
            assert breakdown["rewarded"] is False
            assert breakdown["total_merc_xp"] == 0
            assert breakdown["total_player_xp"] == 0
            assert breakdown["player_xp_before"] == 250
            assert breakdown["player_xp_after"] == 250
            assert breakdown["player_level_before"] == 3
            assert breakdown["player_level_after"] == 3
            assert breakdown["level_ups"] == 0
            assert merc.xp == 300 and merc.level == 3

    def test_completed_with_empty_or_all_dead_roster_zero(self):
        empty_completed = calculate_mission_rewards([], "completed")
        assert empty_completed["mission_factor"] == 0.0
        assert empty_completed["player_factor"] == 0.0
        assert empty_completed["total_merc_xp"] == 0
        assert empty_completed["total_player_xp"] == 0

        dead = Mercenary(uuid="d1")
        dead.state = "dead"
        dead_partial = calculate_mission_rewards([dead], "partial", player_xp=100)
        assert dead_partial["eligible_survivor_count"] == 0
        assert dead_partial["mission_factor"] == 0.0
        assert dead_partial["total_merc_xp"] == 0
        assert dead_partial["total_player_xp"] == 0

    def test_defense_bonus_multiplies_mercenary_and_player_xp(self):
        merc = Mercenary(uuid="m1")
        merc.state = "extracted"
        base = calculate_mission_rewards([merc], "completed")
        boosted = calculate_mission_rewards(
            [merc], "completed", bonus_xp_percent=0.25
        )
        assert base["total_merc_xp"] == 120
        assert boosted["total_merc_xp"] == 150
        assert base["total_player_xp"] == 60
        assert boosted["total_player_xp"] == 75
        assert boosted["bonus_xp_percent"] == pytest.approx(0.25)
        assert boosted["defense_bonus_applied"] is True
        assert base["defense_bonus_applied"] is False
        # Failed/aborted outcomes still grant no defense bonus XP.
        for outcome in ("failed", "all_dead", "aborted"):
            denied = calculate_mission_rewards(
                [merc], outcome, bonus_xp_percent=0.25
            )
            assert denied["total_merc_xp"] == 0
            assert denied["total_player_xp"] == 0
            assert denied["rewarded"] is False
        # Negative bonus is clamped to zero.
        negative = calculate_mission_rewards(
            [merc], "completed", bonus_xp_percent=-1.0
        )
        assert negative["bonus_xp_percent"] == 0.0
        assert negative["total_merc_xp"] == 120

    def test_partial_with_no_extracted_survivors_grants_zero(self):
        active = Mercenary(uuid="a1")
        active.state = "active"
        breakdown = calculate_mission_rewards([active], "partial")
        assert breakdown["rewarded"] is True
        assert breakdown["mission_factor"] == 0.0
        assert breakdown["merc_base_xp"] == 0
        assert breakdown["total_player_xp"] == 0

    def test_negative_reward_multiplier_clamps_to_zero(self):
        merc = Mercenary(uuid="m1")
        merc.state = "extracted"
        breakdown = calculate_mission_rewards([merc], "completed", reward_multiplier=-2.0)
        assert breakdown["reward_multiplier"] == 0.0
        assert breakdown["combined_multiplier"] == 0.0
        assert breakdown["total_merc_xp"] == 0
        assert breakdown["total_player_xp"] == 0

    def test_apply_mission_rewards_mutates_and_matches_breakdown(self):
        merc = Mercenary(uuid="m1", class_type="vanguard", level=1, xp=0)
        merc.state = "extracted"
        breakdown = apply_mission_rewards([merc], "completed", player_xp=60)
        entry = breakdown["mercenaries"][0]
        assert merc.xp == entry["xp_after"] == 120
        assert merc.level == entry["level_after"] == 2
        assert entry["leveled_up"] is True
        assert breakdown["player_xp_before"] == 60
        assert breakdown["player_xp_after"] == 120
        assert breakdown["player_level_before"] == 1
        assert breakdown["player_level_after"] == 2
        assert breakdown["player_leveled_up"] is True

    def test_multi_level_reward_and_specialization_unlocks(self):
        merc = Mercenary(uuid="m1", class_type="vanguard", level=1, xp=0)
        merc.state = "extracted"
        breakdown = apply_mission_rewards([merc], "completed", reward_multiplier=10.0)
        assert merc.level == 5
        entry = breakdown["mercenaries"][0]
        assert entry["newly_unlocked_specializations"] == ["shield_mastery"]
        assert entry["unlocked_specializations"] == ["shield_mastery"]
        assert breakdown["newly_unlocked_specializations"] == [
            {"merc_uuid": "m1", "specialization_id": "shield_mastery"}
        ]

    def test_specialized_mercenary_gets_bonus_based_on_pre_reward_level(self):
        merc = Mercenary(uuid="m1", class_type="marksman", level=5, xp=250)
        merc.state = "extracted"
        assert specialization_xp_bonus_percent("marksman", 5) == 5
        assert specialization_xp_bonus_percent("marksman", 10) == 15
        breakdown = apply_mission_rewards([merc], "completed")
        entry = breakdown["mercenaries"][0]
        assert entry["specialization_bonus_percent"] == 5
        assert entry["xp_gained"] == 126  # floor(120 * 1.05)
        assert merc.xp == 376

        # Level 9 -> 10 unlock does not apply the new bonus until the next mission.
        veteran = Mercenary(uuid="v2", class_type="marksman", level=9, xp=7386)
        veteran.state = "extracted"
        veteran_breakdown = apply_mission_rewards([veteran], "completed")
        veteran_entry = veteran_breakdown["mercenaries"][0]
        assert veteran_entry["level_before"] == 9
        assert veteran_entry["level_after"] == 10
        assert veteran_entry["specialization_bonus_percent"] == 5
        assert veteran_entry["xp_gained"] == 126
        assert veteran_entry["xp_after"] == 7512
        assert veteran_entry["newly_unlocked_specializations"] == ["shot_specialist"]


class TestSpecializationHelpers:
    def test_unlocked_and_newly_unlocked_order(self):
        assert get_unlocked_specializations("vanguard", 1) == []
        assert get_unlocked_specializations("vanguard", 5) == ["shield_mastery"]
        assert get_unlocked_specializations("vanguard", 10) == [
            "shield_mastery",
            "weapon_specialist",
        ]
        assert newly_unlocked_specializations("vanguard", 1, 5) == ["shield_mastery"]
        assert newly_unlocked_specializations("vanguard", 5, 4) == []
        assert newly_unlocked_specializations("vanguard", 9, 10) == ["weapon_specialist"]
        assert get_unlocked_specializations("unknown", 3) == ["misc_mastery"]

    def test_effect_lookup_and_unknown_fallback(self):
        assert get_specialization_effect("shield_mastery") == {
            "name": "Shield Mastery",
            "xp_bonus_percent": 5,
        }
        assert get_specialization_effect("weapon_specialist")["xp_bonus_percent"] == 10
        assert get_specialization_effect("missing_spec") == {
            "name": "missing_spec",
            "xp_bonus_percent": 0,
        }
        assert specialization_xp_bonus_percent("support", 10) == 15

    def test_mercenary_to_dict_persists_derived_unlocks(self):
        merc = Mercenary(uuid="m1", class_type="specialist", level=3)
        payload = merc.to_dict()
        assert payload["unlocked_specializations"] == ["misc_mastery"]


class TestPlayerProgression:
    def test_player_level_for_xp(self):
        assert player_level_for_xp(-50) == 1
        assert player_level_for_xp(0) == 1
        assert player_level_for_xp(99) == 1
        assert player_level_for_xp(100) == 2
        assert player_level_for_xp(250) == 3
        assert player_level_for_xp(total_xp_for_level(4)) == 4

    def test_add_player_xp_multiple_levels_and_negative_rejected(self):
        result = add_player_xp(0, 500)
        assert result == {
            "player_xp": 500,
            "player_level": 4,
            "gained": 500,
            "leveled_up": True,
        }
        no_level = add_player_xp(0, 10)
        assert no_level["player_level"] == 1
        assert no_level["leveled_up"] is False
        with pytest.raises(ValueError):
            add_player_xp(0, -1)

    @pytest.mark.parametrize(
        "raw_xp,raw_level,expected",
        [
            (None, None, {"player_xp": 0, "player_level": 1}),
            (None, 4, {"player_xp": 475, "player_level": 4}),
            (120, 5, {"player_xp": 812, "player_level": 5}),
            (120, 2, {"player_xp": 120, "player_level": 2}),
            ("100", "2", {"player_xp": 0, "player_level": 1}),
            (True, False, {"player_xp": 0, "player_level": 1}),
            (-10, -1, {"player_xp": 0, "player_level": 1}),
            (1.5, 2.5, {"player_xp": 0, "player_level": 1}),
            (math.nan, math.inf, {"player_xp": 0, "player_level": 1}),
            (100.0, 2.0, {"player_xp": 100, "player_level": 2}),
            ([], {}, {"player_xp": 0, "player_level": 1}),
        ],
    )
    def test_normalize_player_progress_sanitizes(self, raw_xp, raw_level, expected):
        assert normalize_player_progress(raw_xp, raw_level) == expected
