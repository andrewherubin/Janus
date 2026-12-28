"""Integration test - complete headless WW1 v4 paper loop over core modules."""

from __future__ import annotations

import random

from content.loaders import load_all_content
from core.combat import Weapon, apply_armor_reduction, calculate_base_damage, is_downed_health
from core.company import (
    found_company,
    company_to_v4_profile,
    roster_capacity,
    settle_contract,
    treat_wound,
)
from core.contracts import DeploymentManager, generate_offering
from core.missions import MissionManager, objectives_for_mission
from core.recruitment import generate_candidate, hire_candidate
from platform_services.save import get_profile, save_profile


class TestPaperLoop:
    def test_recruitment_is_deterministic_with_seed(self):
        first = found_company(1916)
        second = found_company(1916)
        assert first.id == second.id
        assert first.roster[0].uuid == second.roster[0].uuid
        assert first.roster[0].to_dict() == second.roster[0].to_dict()
        assert first.roster[0].origin.era_id == "ww1"
        other = found_company(1917)
        assert other.id != first.id
        assert len(first.intake.candidates) == 3

    def test_roster_capacity_is_enforced(self):
        company = found_company(1916)
        assert roster_capacity(company) == 3
        assert len(company.roster) == 1
        for index in range(2):
            assert hire_candidate(company, "intake", 0) is not None
        assert len(company.roster) == 3
        assert roster_capacity(company) == 3
        assert hire_candidate(company, "intake", 0) is None

    def test_complete_loop_from_order_to_save(self, tmp_path):
        content = load_all_content()
        mission_ids = sorted(content["missions"])
        company = found_company(1916)
        merc = company.roster[0]
        options = generate_offering(42, "ww1", 2, mission_ids)
        assert len(options) == 2
        option = options[0]
        assert option.era == "ww1"
        assert option.player_side in ("british_commonwealth", "german_empire")
        manager = DeploymentManager()
        assert manager.select_contract(option, company) is True
        assert manager.lock_in(option.id, company) is True
        manager.set_all_players_locked(True)
        assert manager.start_deployment(option.id, company) is True

        missions = MissionManager(
            option.id,
            objectives_for_mission(option.id, content["missions"][option.mission_id]),
        )
        assert missions.start_objective_sequence()
        for objective in missions.get_objectives():
            if objective.optional:
                continue
            assert missions.complete_objective(objective.id, merc.uuid)
        assert missions.attempt_extraction(merc.uuid)
        rewards = manager.finalize_rewards(True)
        assert rewards["applied"] is True
        assert rewards["fee"] == option.base_fee
        assert rewards["payout"] == option.base_fee

        ledger_before = company.ledger.funds
        result = settle_contract(
            company,
            option,
            merc.uuid,
            {
                "objectives_completed": True,
                "extracted": True,
                "optional_complete": False,
                "downed": False,
            },
        )
        assert result["status"] == "extracted"
        assert result["fee"] == option.base_fee
        assert result["optional_bonus"] == 0
        assert result["payout"] == option.base_fee
        assert result["ledger_after"] == ledger_before + option.base_fee
        assert result["ledger_after"] - result["ledger_before"] == option.base_fee
        assert merc.record.extracted == 1
        assert merc.record.contracts == 1

        profile = company_to_v4_profile(company)
        profile["company"]["journal"]["entries"].append({
            "event": "extract", "timestamp_unix": 1,
            "data": {"cause": "relief_handover", "mission_id": option.mission_id, "player_side": option.player_side},
        })
        save_profile(profile, tmp_path)
        reloaded = get_profile(tmp_path)
        assert reloaded["company"]["roster"][0]["uuid"] == merc.uuid
        assert reloaded["company"]["roster"][0]["record"]["extracted"] == 1
        assert reloaded["company"]["journal"]["entries"][-1]["data"]["player_side"] == option.player_side
        assert reloaded["version"] == 4

    def test_failed_deployment_gives_no_fee_and_kills_deployed_merc(self):
        company = found_company(1916)
        merc = company.roster[0]
        result = settle_contract(
            company,
            {"id": "c1", "mission_id": "m1", "era_id": "ww1", "side": "british_commonwealth"},
            merc.uuid,
            {"objectives_completed": False, "extracted": False, "killed": True},
        )
        assert result["status"] == "killed"
        assert result["payout"] == 0
        assert result["fee"] == 0
        assert result["gratuity"] == 15
        assert result["kit_lost"] is True
        assert result["roster_count"] == 0
        assert len(company.roster) == 0
        assert len(company.memorial) == 1

    def test_combat_damage_deterministic_and_armor_reduced(self):
        weapon = Weapon(damage_min=35, damage_max=45)
        first = [apply_armor_reduction(calculate_base_damage(weapon, random.Random(42)), 2) for _ in range(5)]
        second = [apply_armor_reduction(calculate_base_damage(weapon, random.Random(42)), 2) for _ in range(5)]
        assert first == second
        assert all(17 <= value <= 22 for value in first)
        assert apply_armor_reduction(40, 2) == 20
        assert is_downed_health(24, 100) is True
        assert is_downed_health(25, 100) is False

    def test_wounded_treatment_optional_bonus_permadeath_and_save_roundtrip(self, tmp_path):
        company = found_company(1916)
        merc = company.roster[0]
        contract = {"id": "c1", "mission_id": "m1", "era_id": "ww1", "side": "british_commonwealth"}
        result = settle_contract(
            company,
            contract,
            merc.uuid,
            {"objectives_completed": True, "extracted": True, "optional_complete": True, "downed": True},
        )
        assert result["payout"] == 150
        assert result["wounded_after"] is True
        assert result["scars_added"] == ["m1"]
        assert merc.wounded is True
        assert merc.effective_max_health() == 70
        funds_after = company.ledger.funds
        assert treat_wound(company, merc.uuid) is True
        assert merc.wounded is False
        assert company.ledger.funds == funds_after - 15
        profile = company_to_v4_profile(company)
        profile["eras"]["ww1"]["completions"]["m1"] = True
        profile["eras"]["ww1"]["contracts_completed"] = 1
        save_profile(profile, tmp_path)
        reloaded = get_profile(tmp_path)
        assert reloaded["company"]["roster"][0]["wounded"] is False
        assert reloaded["company"]["roster"][0]["scars"][0]["label"] == "m1"
        assert reloaded["eras"]["ww1"]["completions"]["m1"] is True
        assert reloaded["eras"]["ww1"]["contracts_completed"] == 1
