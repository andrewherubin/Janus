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
    MissionManager,
    Objective,
    determine_end_state,
    get_objectives,
    handle_unresolved_contract,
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

    def test_reveal_unhides_difficulty_and_reward(self):
        option = generate_offering(2, rng=random.Random(1))[0]
        revealed = option.reveal()
        assert option.difficulty_hidden is False
        assert option.reward_hidden is False
        assert revealed["id"] == option.id


class TestDeploymentLifecycle:
    def test_select_requires_non_empty_roster(self):
        manager = DeploymentManager()
        option = generate_offering(1, rng=random.Random(1))[0]
        assert manager.select_contract(option, PlayerRoster("empty")) is False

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


class TestMissions:
    def test_contracts_have_two_to_three_objectives(self):
        objectives = get_objectives("contract_1")
        assert 2 <= len(objectives) <= 3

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
