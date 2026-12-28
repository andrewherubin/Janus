"""Unit tests - transparent contracts, deterministic offerings and mission objectives."""

from __future__ import annotations

import pytest
from core.contracts import (
    ACTIVE_ERA,
    DEFAULT_PLAYER_SIDE,
    HARD_FEE,
    MAX_OFFERING_OPTIONS,
    MIN_OFFERING_OPTIONS,
    OPTIONAL_BONUS,
    STANDARD_FEE,
    ContractOption,
    ContractState,
    DeploymentManager,
    contract_terms,
    generate_offering,
    hard_modifiers_for_contract,
)
from core.missions import (
    MAX_OBJECTIVES,
    MIN_OBJECTIVES,
    MissionManager,
    Objective,
    default_objectives,
    get_objectives,
    handle_unresolved_contract,
    objectives_for_mission,
)


class TestTransparentContracts:
    def test_contract_option_exposes_terms_without_hidden_flags(self):
        option = ContractOption(id="c1", mission_id="m1", is_hard=True)
        assert option.risk == "hard"
        assert option.base_fee == HARD_FEE == 180
        assert option.optional_bonus == OPTIONAL_BONUS == 30
        assert option.fee() == 180
        terms = option.visible_terms()
        assert terms["risk"] == "hard"
        assert terms["fee"] == 180
        assert terms["base_fee"] == 180
        assert terms["optional_bonus"] == 30
        assert terms["mission_id"] == "m1"
        assert terms["player_side"] == DEFAULT_PLAYER_SIDE
        assert "reward_multiplier" not in terms
        assert "difficulty_hidden" not in terms
        assert "reward_hidden" not in terms
        assert not hasattr(option, "reveal")
        standard = ContractOption(id="c2", mission_id="m2")
        assert standard.risk == "standard"
        assert standard.base_fee == STANDARD_FEE == 120

    def test_contract_terms_reads_mission_details_and_rules(self):
        option = ContractOption(
            id="c1", mission_id="m1", player_side="german_empire", is_hard=True
        )
        mission = {
            "id": "m1", "era": "ww1", "name": "Over the Top",
            "intel": "Mission specific intel", "time_of_day": "dawn",
            "site_id": "juniper_pocket", "optional_label": "recover orders",
        }
        rules = {"ledger": {"standard_fee": 110, "hard_fee": 170, "optional_bonus": 25},
                 "hard_modifiers": ["tighter_relief"]}
        terms = contract_terms(option, mission, rules)
        assert terms["label"] == "Over the Top"
        assert terms["intel"] == "Mission specific intel"
        assert terms["era_time"] == "dawn"
        assert terms["location"] == "juniper_pocket"
        assert terms["optional_label"] == "recover orders"
        assert terms["hard_modifiers"] == ["tighter_relief"]
        assert terms["fee"] == 170
        assert terms["optional_bonus"] == 25
        assert hard_modifiers_for_contract(False) == []
        assert hard_modifiers_for_contract(True) == list(hard_modifiers_for_contract(True, {}))

    def test_generate_offering_is_deterministic_transparent_and_mixed_side(self):
        mission_ids = ["ww1_over_the_top", "ww1_stand_to"]
        first = generate_offering(7, "ww1", 2, mission_ids)
        second = generate_offering(7, "ww1", 2, mission_ids)
        assert len(first) == 2
        assert [(o.id, o.mission_id, o.player_side, o.is_hard) for o in first] == [
            (o.id, o.mission_id, o.player_side, o.is_hard) for o in second
        ]
        assert {o.mission_id for o in first} == set(mission_ids)
        assert {o.player_side for o in first} == {"british_commonwealth", "german_empire"}
        for option in first:
            assert option.era == ACTIVE_ERA
            assert option.risk in ("standard", "hard")
            assert option.base_fee in (STANDARD_FEE, HARD_FEE)
            assert option.optional_bonus == OPTIONAL_BONUS
            assert option.intel
            assert option.hard_modifiers == hard_modifiers_for_contract(option.is_hard)

    def test_generate_offering_bounds_duplicates_and_fallback(self):
        assert MIN_OFFERING_OPTIONS == 2
        assert MAX_OFFERING_OPTIONS == 3
        assert len(generate_offering(1, "ww1", 0)) == 2
        assert len(generate_offering(1, "ww1", 5)) == 3
        assert 2 <= len(generate_offering()) <= 3
        single = generate_offering(4, "ww1", 2, ["only_mission"])
        assert len(single) == 2
        assert {o.id for o in single} == {"only_mission", "only_mission_2"}
        assert [o.mission_id for o in single] == ["only_mission", "only_mission"]
        assert {o.player_side for o in single} == {"british_commonwealth", "german_empire"}
        short = generate_offering(3, "ww1", 3, ["m1", "", "m1", "m2"])
        assert len(short) == 2
        assert {o.mission_id for o in short} == {"m1", "m2"}
        fallback = generate_offering(3, "ww1", 2, [], ["british_commonwealth"])
        assert all(o.mission_id is None for o in fallback)
        assert {o.id for o in fallback} == {"contract_0", "contract_1"}
        assert all(o.player_side == "british_commonwealth" for o in fallback)
        custom_era = generate_offering(3, "custom_era", 2, [], ["north", "south"])
        assert {o.player_side for o in custom_era} == {"north", "south"}


class TestDeploymentManager:
    def test_select_lock_start_and_finalize(self):
        company = {"roster": [{"uuid": "merc-1"}]}
        option = generate_offering(2, "ww1", 2)[0]
        manager = DeploymentManager()
        assert manager.state == ContractState.OFFERED
        assert manager.select_contract(None, company) is False
        assert manager.select_contract(ContractOption(id="bad", player_side="wrong"), company) is False
        assert manager.select_contract(option, {"roster": []}) is False
        assert manager.select_contract(option, company) is True
        assert manager.state == ContractState.LOCKING
        assert manager.select_contract(option, company) is True
        assert manager.lock_in("wrong", company) is False
        assert manager.lock_in(option.id, {"roster": []}) is False
        assert manager.lock_in(option.id, company) is True
        assert manager.start_deployment(option.id, company) is False  # not all locked
        assert manager.start_deployment("wrong", company) is False
        manager.set_all_players_locked(True)
        assert manager.start_deployment(option.id, {"roster": []}) is False
        assert manager.start_deployment(option.id, company) is True
        assert manager.state == ContractState.DEPLOYED
        assert manager.start_deployment(option.id, company) is False  # wrong state
        rewards = manager.finalize_rewards(True)
        assert rewards["applied"] is True
        assert rewards["success"] is True
        assert rewards["fee"] == option.base_fee
        assert rewards["optional_bonus"] == 0
        assert rewards["payout"] == option.base_fee
        assert manager.state == ContractState.COMPLETED
        assert manager.finalize_rewards(True) == {"applied": False, "reason": "not_deployed"}

    def test_failed_deployment_zeroes_reward_and_abort_policy(self):
        manager = DeploymentManager()
        assert manager.abort_unresolved() is True
        assert manager.state == ContractState.ABORTED
        assert manager.finalize_rewards(True)["applied"] is False
        manager2 = DeploymentManager()
        company = {"roster": []}
        manager2.state = ContractState.DEPLOYED
        assert manager2.finalize_rewards(False) == {
            "applied": True, "success": False, "fee": 0, "optional_bonus": 0, "payout": 0
        }
        assert manager2.state == ContractState.ABORTED
        # Roster object with .roster and object with .mercs and bare sequence all count.
        option = ContractOption(id="c", player_side="british_commonwealth")
        from types import SimpleNamespace
        assert DeploymentManager().select_contract(option, SimpleNamespace(roster=["a"])) is True
        assert DeploymentManager().select_contract(option, SimpleNamespace(mercs=["a"])) is True
        assert DeploymentManager().select_contract(option, ["a"]) is True
        assert DeploymentManager().select_contract(option, 5) is False


class TestMissions:
    def test_fallback_and_mission_data_objectives(self):
        objectives = get_objectives("contract_1")
        assert len(objectives) == 2
        assert len(objectives) <= MAX_OBJECTIVES
        assert MIN_OBJECTIVES == 4
        assert MAX_OBJECTIVES == 8
        assert default_objectives("c1")[0].kind == "capture"
        mission_def = {
            "objective_template": ["clear", "destroy", "retrieve", "defend", "capture", "extract"],
            "objective_descriptions": ["Clear", "Destroy", "Optional intel", "Hold", "Seize", "Extract"],
            "objectives": [
                {"kind": "clear", "description": "Clear"},
                {"kind": "destroy", "description": "Destroy"},
                {"kind": "retrieve", "description": "Optional intel", "optional": True},
                {"kind": "defend", "description": "Hold"},
                {"kind": "capture", "description": "Seize"},
                {"kind": "extract", "description": "Extract"},
            ],
        }
        objectives = objectives_for_mission("m1", mission_def)
        assert [o.kind for o in objectives] == [
            "clear", "destroy", "retrieve", "defend", "capture", "extract"
        ]
        assert objectives[2].optional is True
        optional_indices = objectives_for_mission(
            "m2",
            {
                "objective_template": ["clear", "capture", "retrieve", "extract"],
                "objective_descriptions": ["Clear", "Take", "Recover orders", "Withdraw"],
                "optional_objective_indices": [2],
            },
        )
        assert [o.optional for o in optional_indices] == [False, False, True, False]
        assert optional_indices[2].description == "Recover orders"
        assert objectives_for_mission("c", {})[0].description == "Seize the objective"
        minimal = objectives_for_mission(
            "min", {"objective_template": ["clear"], "objectives": [{}], "objective_descriptions": []}
        )
        assert minimal[0].description == "Objective 1"

    def test_sequence_optional_order_and_extraction(self):
        objectives = [
            Objective(id="clear", kind="clear"),
            Objective(id="intel", kind="retrieve", optional=True),
            Objective(id="capture", kind="capture"),
            Objective(id="extract", kind="extract"),
        ]
        manager = MissionManager("m_optional", objectives)
        assert manager.complete_objective("clear", "merc_1") is False
        assert manager.start_objective_sequence() is True
        assert manager.complete_objective("intel", "merc_1") is True
        assert manager.complete_objective("capture", "merc_1") is False
        assert manager.complete_objective("clear", "merc_1") is True
        assert manager.complete_objective("unknown", "merc_1") is False
        assert manager.complete_objective("capture", "merc_1") is True
        assert manager.attempt_extraction("merc_1") is False
        assert manager.merc_completed_all("merc_1") is False
        assert manager.complete_objective("extract", "merc_1") is True
        assert manager.attempt_extraction("merc_1") is True
        assert manager.merc_completed_all("merc_1") is True
        assert manager.attempt_extraction("other_merc") is False

    def test_default_sequence_extraction_and_objective_property(self):
        manager = MissionManager("contract_1")
        objectives = manager.get_objectives()
        manager.start_objective_sequence()
        assert manager.complete_objective(objectives[1].id, "merc_1") is False
        for obj in objectives[:-1]:
            assert manager.complete_objective(obj.id, "merc_1") is True
        assert manager.attempt_extraction("merc_1") is False
        assert manager.complete_objective(objectives[-1].id, "merc_1") is True
        assert manager.attempt_extraction("merc_1") is True
        objective = Objective(id="a")
        assert objective.completed is False
        objective.completed_mercs.add("m1")
        assert objective.completed is True
        assert handle_unresolved_contract() == "aborted"
        empty = MissionManager("c3", [])
        assert empty.start_objective_sequence() is False
        assert empty.merc_completed_all("m1") is False
        assert empty.attempt_extraction("m1") is False
        custom = MissionManager("c2", [Objective(id="a"), Objective(id="b")])
        assert custom.start_objective_sequence() is True
        assert custom.complete_objective("a", "m1") is True
        assert custom.complete_objective("b", "m1") is True
        assert custom.attempt_extraction("m1") is True
