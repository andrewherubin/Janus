"""Unit tests — contracts, deployment lock-in and sequential missions."""

import random

import pytest
from core.contracts import (
    ContractState,
    DeploymentManager,
    generate_offering,
    reward_multiplier_for_level,
)
from core.missions import (
    MAX_OBJECTIVES,
    MIN_OBJECTIVES,
    MissionManager,
    Objective,
    determine_end_state,
    get_objectives,
    handle_unresolved_contract,
    objectives_for_mission,
)
from core.roster import Mercenary, PlayerRoster


def _roster() -> PlayerRoster:
    roster = PlayerRoster("player_1")
    roster.add_merc(Mercenary(uuid="merc_1"))
    return roster


class TestContractOffering:
    def test_offering_has_two_to_three_distinct_hidden_options(self):
        rng = random.Random(7)
        for _ in range(20):
            options = generate_offering(player_level=1, rng=rng)
            assert 2 <= len(options) <= 3
            assert len({o.id for o in options}) == len(options)
            for option in options:
                assert option.difficulty_hidden is True
                assert option.reward_hidden is True

    def test_reward_multiplier_scales_and_caps(self):
        assert reward_multiplier_for_level(1) == pytest.approx(1.0)
        assert reward_multiplier_for_level(2) == pytest.approx(1.1)
        assert reward_multiplier_for_level(6) == pytest.approx(1.5)
        assert reward_multiplier_for_level(50) == pytest.approx(1.5)

    def test_offering_deterministic_with_seed(self):
        a = generate_offering(3, rng=random.Random(42))
        b = generate_offering(3, rng=random.Random(42))
        assert [(o.id, o.is_hard, o.reward_multiplier) for o in a] == [
            (o.id, o.is_hard, o.reward_multiplier) for o in b
        ]

    def test_offering_binds_distinct_mission_ids_when_available(self):
        mission_ids = ["wwii_patrol", "wwii_strongpoint", "wwii_supply_raid"]
        options = generate_offering(2, rng=random.Random(11), count=3, mission_ids=mission_ids)
        assert len(options) == 3
        assert {o.mission_id for o in options} == set(mission_ids)
        assert len({o.id for o in options}) == 3
        assert {o.id for o in options} == set(mission_ids)
        for option in options:
            assert option.difficulty_hidden is True
            assert option.reward_hidden is True
            assert option.id == option.mission_id
        revealed = options[0].reveal()
        assert revealed["mission_id"] == options[0].mission_id

    def test_offering_mission_binding_deterministic_with_seed(self):
        mission_ids = ["wwii_patrol", "wwii_strongpoint", "wwii_supply_raid"]
        a = generate_offering(2, rng=random.Random(9), count=2, mission_ids=mission_ids)
        b = generate_offering(2, rng=random.Random(9), count=2, mission_ids=mission_ids)
        assert [(o.id, o.mission_id, o.is_hard) for o in a] == [
            (o.id, o.mission_id, o.is_hard) for o in b
        ]
        assert len({o.mission_id for o in a}) == 2

    def test_offering_handles_short_or_duplicate_mission_pools(self):
        duplicate_pool = generate_offering(
            1, rng=random.Random(3), count=3, mission_ids=["wwii_patrol", "", "wwii_patrol", "wwii_supply_raid"]
        )
        assert len(duplicate_pool) == 2
        assert len({o.id for o in duplicate_pool}) == 2
        assert {o.mission_id for o in duplicate_pool} == {"wwii_patrol", "wwii_supply_raid"}
        single = generate_offering(1, rng=random.Random(4), count=2, mission_ids=["only_mission"])
        assert len(single) == 2
        assert {o.id for o in single} == {"only_mission", "only_mission_2"}
        assert all(o.mission_id == "only_mission" for o in single)

    def test_offering_without_missions_keeps_fallback_contract_ids(self):
        options = generate_offering(1, rng=random.Random(1), count=2, mission_ids=[])
        assert [o.id for o in options] == ["contract_0", "contract_1"]
        assert all(o.mission_id is None for o in options)
        assert options[0].reveal()["mission_id"] is None
        default_options = generate_offering(1, rng=random.Random(1), count=2)
        assert all(o.mission_id is None for o in default_options)

    def test_reveal_unhides_difficulty_and_reward(self):
        option = generate_offering(2, rng=random.Random(1))[0]
        revealed = option.reveal()
        assert option.difficulty_hidden is False
        assert option.reward_hidden is False
        assert revealed["id"] == option.id

    def test_offering_count_is_clamped_and_default_rng_works(self):
        assert len(generate_offering(1, rng=random.Random(1), count=0)) == 2
        assert len(generate_offering(1, rng=random.Random(1), count=5)) == 3
        assert len(generate_offering(1, rng=random.Random(1), count=2)) == 2
        assert 2 <= len(generate_offering()) <= 3


class TestDeploymentLifecycle:
    def test_select_requires_option_and_non_empty_roster(self):
        manager = DeploymentManager()
        option = generate_offering(1, rng=random.Random(1))[0]
        assert manager.select_contract(None, _roster()) is False
        assert manager.select_contract(option, PlayerRoster("empty")) is False

    def test_select_rejected_after_deployment_completes(self):
        roster = _roster()
        option = generate_offering(1, rng=random.Random(3))[0]
        manager = DeploymentManager()
        assert manager.select_contract(option, roster) is True
        assert manager.lock_in(option.id, roster) is True
        manager.set_all_players_locked(True)
        assert manager.start_deployment(option.id, roster) is True
        assert manager.finalize_rewards(True)["success"] is True
        assert manager.select_contract(option, roster) is False

    def test_lock_in_gating_blocks_start_until_all_locked(self):
        roster = _roster()
        option = generate_offering(1, rng=random.Random(2))[0]
        manager = DeploymentManager(player_level=1)
        assert manager.select_contract(option, roster) is True
        assert manager.state == ContractState.LOCKING
        assert manager.lock_in(option.id, roster) is True

        assert manager.start_deployment(option.id, roster) is False  # not all locked
        manager.set_all_players_locked(True)
        assert manager.start_deployment("wrong_id", roster) is False
        assert manager.start_deployment(option.id, roster) is True
        assert manager.state == ContractState.DEPLOYED

    def test_finalize_rewards_success_and_failure(self):
        roster = _roster()
        option = generate_offering(3, rng=random.Random(2))[0]
        manager = DeploymentManager(player_level=3)
        manager.select_contract(option, roster)
        manager.lock_in(option.id, roster)
        manager.set_all_players_locked(True)
        manager.start_deployment(option.id, roster)
        rewards = manager.finalize_rewards(True)
        assert rewards["applied"] is True
        assert rewards["success"] is True
        assert rewards["multiplier"] == pytest.approx(1.2)
        assert manager.state == ContractState.COMPLETED

        failed = DeploymentManager()
        failed.select_contract(option, roster)
        failed.set_all_players_locked(True)
        failed.lock_in(option.id, roster)
        failed.start_deployment(option.id, roster)
        assert failed.finalize_rewards(False)["multiplier"] == 0.0
        assert failed.state == ContractState.ABORTED

    def test_abort_unresolved_restores_aborted_state(self):
        manager = DeploymentManager()
        option = generate_offering(1, rng=random.Random(1))[0]
        manager.select_contract(option, _roster())
        assert manager.abort_unresolved() is True
        assert manager.state == ContractState.ABORTED

    def test_lock_in_requires_matching_contract_and_non_empty_roster(self):
        manager = DeploymentManager()
        option = generate_offering(1, rng=random.Random(4))[0]
        assert manager.lock_in(option.id, _roster()) is False  # nothing selected
        manager.select_contract(option, _roster())
        assert manager.lock_in("wrong_id", _roster()) is False
        assert manager.lock_in(option.id, PlayerRoster("empty")) is False

    def test_start_deployment_guards_state_and_roster(self):
        roster = _roster()
        option = generate_offering(1, rng=random.Random(5))[0]
        manager = DeploymentManager()
        manager.select_contract(option, roster)
        manager.set_all_players_locked(True)
        assert manager.start_deployment(option.id, PlayerRoster("empty")) is False
        assert manager.start_deployment(option.id, roster) is True
        assert manager.start_deployment(option.id, roster) is False  # already deployed

    def test_finalize_rewards_requires_deployed_state(self):
        manager = DeploymentManager()
        assert manager.finalize_rewards(True) == {"applied": False, "reason": "not_deployed"}

    def test_finalize_rewards_falls_back_to_level_multiplier_without_selection(self):
        roster = _roster()
        option = generate_offering(1, rng=random.Random(6))[0]
        manager = DeploymentManager(player_level=4)
        manager.select_contract(option, roster)
        manager.set_all_players_locked(True)
        manager.start_deployment(option.id, roster)
        manager.selected = None
        rewards = manager.finalize_rewards(True)
        assert rewards["multiplier"] == pytest.approx(1.3)


class TestMissions:
    def test_legacy_contract_fallback_and_objective_range_constants(self):
        objectives = get_objectives("contract_1")
        assert len(objectives) == 2
        assert len(objectives) <= MAX_OBJECTIVES
        assert MIN_OBJECTIVES == 4
        assert MAX_OBJECTIVES == 8

    def test_objectives_for_mission_reads_varied_kinds_and_optional_side_objectives(self):
        mission_def = {
            "objective_template": ["clear", "destroy", "retrieve", "defend", "capture", "extract"],
            "objective_descriptions": ["Clear", "Destroy", "Optional intel", "Hold", "Seize", "Extract"],
            "objectives": [
                {"kind": "clear", "description": "Clear", "label": "Checkpoint"},
                {"kind": "destroy", "description": "Destroy", "label": "Cache"},
                {"kind": "retrieve", "description": "Optional intel", "label": "Intel", "optional": True},
                {"kind": "defend", "description": "Hold", "label": "Hold"},
                {"kind": "capture", "description": "Seize", "label": "Seize"},
                {"kind": "extract", "description": "Extract", "label": "Extract"},
            ],
        }
        objectives = objectives_for_mission("m1", mission_def)
        assert [objective.kind for objective in objectives] == [
            "clear", "destroy", "retrieve", "defend", "capture", "extract"
        ]
        assert MIN_OBJECTIVES <= len(objectives) <= MAX_OBJECTIVES
        assert objectives[2].optional is True
        manager = MissionManager("m1", objectives)
        assert manager.start_objective_sequence() is True
        for objective in objectives:
            if not objective.optional:
                assert manager.complete_objective(objective.id, "merc_1") is True
        assert manager.attempt_extraction("merc_1") is True
        assert manager.merc_completed_all("merc_1") is False
        assert manager.complete_objective(objectives[2].id, "merc_1") is True
        assert manager.merc_completed_all("merc_1") is True

    def test_optional_objective_can_complete_out_of_order_and_does_not_unlock_required(self):
        objectives = [
            Objective(id="clear", kind="clear"),
            Objective(id="intel", kind="retrieve", optional=True),
            Objective(id="capture", kind="capture"),
            Objective(id="extract", kind="extract"),
        ]
        manager = MissionManager("m_optional", objectives)
        manager.start_objective_sequence()
        assert manager.complete_objective("intel", "merc_1") is True
        assert manager.complete_objective("capture", "merc_1") is False
        assert manager.complete_objective("clear", "merc_1") is True
        assert manager.complete_objective("capture", "merc_1") is True
        assert manager.attempt_extraction("merc_1") is False
        assert manager.complete_objective("extract", "merc_1") is True
        assert manager.attempt_extraction("merc_1") is True

    def test_objectives_must_be_completed_in_sequence(self):
        missions = MissionManager("contract_1")
        objectives = missions.get_objectives()
        # Cannot complete before starting
        assert missions.complete_objective(objectives[0].id, "merc_1") is False
        assert missions.start_objective_sequence() is True
        # Cannot skip ahead
        assert missions.complete_objective(objectives[1].id, "merc_1") is False
        for obj in objectives:
            assert missions.complete_objective(obj.id, "merc_1") is True

    def test_extraction_requires_all_objectives(self):
        missions = MissionManager("contract_1")
        objectives = missions.get_objectives()
        missions.start_objective_sequence()
        assert missions.attempt_extraction("merc_1") is False
        for obj in objectives[:-1]:
            missions.complete_objective(obj.id, "merc_1")
        assert missions.attempt_extraction("merc_1") is False
        missions.complete_objective(objectives[-1].id, "merc_1")
        assert missions.attempt_extraction("merc_1") is True
        assert missions.attempt_extraction("other_merc") is False

    def test_end_states(self):
        extracted = Mercenary(uuid="a", state="extracted")
        dead = Mercenary(uuid="b", state="dead")
        active = Mercenary(uuid="c", state="active")
        assert determine_end_state([extracted]) == "completed"
        assert determine_end_state([dead]) == "all_dead"
        assert determine_end_state([extracted, dead]) == "partial"
        assert determine_end_state([active]) == "partial"
        assert determine_end_state([]) == "all_dead"

    def test_unresolved_contract_policy_is_aborted(self):
        assert handle_unresolved_contract() == "aborted"

    def test_custom_objectives_supported(self):
        missions = MissionManager(
            "c2", [Objective(id="a"), Objective(id="b")]
        )
        missions.start_objective_sequence()
        assert missions.complete_objective("a", "m1")
        assert missions.complete_objective("b", "m1")
        assert missions.attempt_extraction("m1")

    def test_objective_completed_property(self):
        objective = Objective(id="a")
        assert objective.completed is False
        objective.completed_mercs.add("m1")
        assert objective.completed is True

    def test_empty_objective_list_cannot_start_or_extract(self):
        missions = MissionManager("c3", [])
        assert missions.start_objective_sequence() is False
        assert missions.merc_completed_all("m1") is False
        assert missions.attempt_extraction("m1") is False

    def test_unknown_objective_and_extraction_before_start_rejected(self):
        missions = MissionManager("c4")
        assert missions.complete_objective("does_not_exist", "m1") is False
        assert missions.attempt_extraction("m1") is False
        missions.start_objective_sequence()
        assert missions.complete_objective("does_not_exist", "m1") is False


class TestWW1SideContracts:
    def test_active_era_and_default_player_side(self):
        from core.contracts import ACTIVE_ERA, DEFAULT_PLAYER_SIDE
        option = generate_offering(1, rng=random.Random(5), count=2, mission_ids=["ww1_over_the_top", "ww1_stand_to"])[0]
        assert option.era == "ww1"
        assert option.era == ACTIVE_ERA
        assert option.player_side in ("british_commonwealth", "german_empire")
        assert DEFAULT_PLAYER_SIDE in ("british_commonwealth", "german_empire")
        revealed = option.reveal()
        assert revealed["player_side"] == option.player_side

    def test_offering_mixes_both_player_sides_deterministically(self):
        a = generate_offering(
            2, rng=random.Random(9), count=2,
            mission_ids=["ww1_over_the_top", "ww1_stand_to"],
        )
        b = generate_offering(
            2, rng=random.Random(9), count=2,
            mission_ids=["ww1_over_the_top", "ww1_stand_to"],
        )
        assert [(o.id, o.mission_id, o.player_side, o.is_hard) for o in a] == [
            (o.id, o.mission_id, o.player_side, o.is_hard) for o in b
        ]
        assert {o.mission_id for o in a} == {"ww1_over_the_top", "ww1_stand_to"}
        assert {o.player_side for o in a} == {"british_commonwealth", "german_empire"}

    def test_single_mission_offer_can_offer_both_sides(self):
        options = generate_offering(
            1, rng=random.Random(4), count=2, mission_ids=["ww1_over_the_top"],
        )
        assert len(options) == 2
        assert {o.id for o in options} == {"ww1_over_the_top", "ww1_over_the_top_2"}
        assert [o.mission_id for o in options] == ["ww1_over_the_top", "ww1_over_the_top"]
        assert {o.player_side for o in options} == {"british_commonwealth", "german_empire"}

    def test_mission_objectives_support_optional_indices_without_raw_entries(self):
        mission_def = {
            "objective_template": ["clear", "capture", "retrieve", "extract"],
            "objective_descriptions": ["Clear", "Take", "Recover orders", "Withdraw"],
            "optional_objective_indices": [2],
        }
        objectives = objectives_for_mission("ww1_contract", mission_def)
        assert [objective.kind for objective in objectives] == ["clear", "capture", "retrieve", "extract"]
        assert [objective.optional for objective in objectives] == [False, False, True, False]
        assert objectives[2].description == "Recover orders"
