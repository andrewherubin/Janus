"""Integration test — complete headless WW1 paper loop over the core modules."""

from __future__ import annotations

import random

from content.loaders import load_all_content
from core.combat import (
    Weapon,
    apply_armor_reduction,
    calculate_base_damage,
    extract_merc,
    kill_merc,
)
from core.contracts import DeploymentManager, generate_offering
from core.missions import MissionManager, determine_end_state, objectives_for_mission
from core.progression import add_xp, apply_mission_rewards, normalize_player_progress
from core.roster import Mercenary, PlayerRoster, recruit_merc
from platform_services.save import get_profile, save_profile


class TestPaperLoop:
    def test_recruitment_is_deterministic_with_seed(self):
        first = recruit_merc(rng_seed=42, level=5)
        second = recruit_merc(rng_seed=42, level=5)
        assert first.uuid == second.uuid
        assert first.rarity == second.rarity
        assert first.origin_era == "ww1"

    def test_roster_capacity_is_enforced(self):
        roster = PlayerRoster("player_001")
        for seed in range(3):
            assert roster.add_merc(recruit_merc(rng_seed=seed, level=5))
        assert roster.can_recruit() is False
        assert roster.add_merc(recruit_merc(rng_seed=99, level=5)) is False

    def test_complete_loop_from_recruit_to_save(self, tmp_path):
        content = load_all_content()
        mission_ids = sorted(content["missions"])
        # 1. Recruit and add to roster.
        roster = PlayerRoster("player_001")
        merc = recruit_merc(rng_seed=42, level=5, class_type="vanguard")
        assert roster.add_merc(merc)

        # 2. Generate a side-selectable WW1 offering and lock in a contract.
        options = generate_offering(
            player_level=5, rng=random.Random(42), count=2,
            mission_ids=mission_ids,
        )
        assert len(options) == 2
        option = options[0]
        assert option.era == "ww1"
        assert option.player_side in ("british_commonwealth", "german_empire")
        manager = DeploymentManager(player_level=5)
        assert manager.select_contract(option, roster)
        assert manager.lock_in(option.id, roster)
        manager.set_all_players_locked(True)
        assert manager.start_deployment(option.id, roster)

        # 3. Build that mission's order objectives and extract.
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
        extract_merc(merc)
        assert determine_end_state(roster.mercs) == "completed"

        # 4. Finalize rewards and award XP.
        rewards = manager.finalize_rewards(True)
        assert rewards["applied"] is True
        assert rewards["multiplier"] > 0
        assert add_xp(merc, 1318) is True
        assert merc.level == 6

        # 5. Persist and reload the v3 profile around the completed deployment.
        profile = get_profile(tmp_path)
        assert profile["version"] == 3
        assert profile["profile"]["era_pref"] == "ww1"
        profile["profile"]["roster"] = [merc.to_dict()]
        profile["deployment_journal"]["entries"].append(
            {
                "contract": option.id,
                "mission_id": option.mission_id,
                "player_side": option.player_side,
                "result": "completed",
                "multiplier": rewards["multiplier"],
            }
        )
        save_profile(profile, tmp_path)
        reloaded = get_profile(tmp_path)
        assert reloaded["profile"]["roster"][0]["uuid"] == merc.uuid
        assert reloaded["deployment_journal"]["entries"][-1]["result"] == "completed"
        assert reloaded["deployment_journal"]["entries"][-1]["player_side"] == option.player_side
        loaded_merc = Mercenary.from_dict(reloaded["profile"]["roster"][0])
        assert loaded_merc.origin_era == "ww1"

    def test_failed_deployment_gives_no_rewards_and_can_kill_merc(self):
        roster = PlayerRoster("player_002")
        merc = Mercenary(uuid="merc_x", class_type="specialist")
        roster.add_merc(merc)

        manager = DeploymentManager(player_level=1)
        option = generate_offering(
            player_level=1, rng=random.Random(1), count=2,
            mission_ids=["ww1_over_the_top", "ww1_stand_to"],
        )[0]
        manager.select_contract(option, roster)
        manager.lock_in(option.id, roster)
        manager.set_all_players_locked(True)
        manager.start_deployment(option.id, roster)
        rewards = manager.finalize_rewards(False)
        assert rewards["multiplier"] == 0.0

        kill_merc(merc)
        assert determine_end_state([merc]) == "all_dead"

    def test_combat_damage_deterministic_and_armor_reduced(self):
        weapon = Weapon(damage_min=35, damage_max=45)
        rng_a = random.Random(42)
        rng_b = random.Random(42)
        first = [apply_armor_reduction(calculate_base_damage(weapon, rng_a), 2) for _ in range(5)]
        second = [apply_armor_reduction(calculate_base_damage(weapon, rng_b), 2) for _ in range(5)]
        assert first == second
        assert all(17 <= value <= 22 for value in first)
        assert apply_armor_reduction(40, 2) == 20

    def test_partial_rewards_permadeath_boundary_and_save_roundtrip(self, tmp_path):
        survivor = Mercenary(uuid="survivor_1", class_type="vanguard")
        survivor.state = "extracted"
        dead = Mercenary(uuid="dead_1", class_type="support")
        dead.state = "dead"
        roster = PlayerRoster("player_003")
        assert roster.add_merc(survivor)
        assert roster.add_merc(dead)
        progress = normalize_player_progress(None, 2)
        breakdown = apply_mission_rewards(
            roster.mercs,
            "partial",
            reward_multiplier=1.1,
            is_hard=True,
            player_xp=progress["player_xp"],
        )
        assert breakdown["extracted_count"] == 1
        assert breakdown["eligible_survivor_count"] == 1
        assert breakdown["mission_factor"] == 1.0
        assert breakdown["merc_base_xp"] == 165
        assert survivor.xp == 165
        assert survivor.level == 2
        assert dead.xp == 0 and dead.level == 1
        assert breakdown["total_player_xp"] == 41
        assert breakdown["player_xp_after"] == 141
        assert breakdown["player_level_after"] == 2

        surviving_roster = [merc for merc in roster.mercs if merc.state != "dead"]
        assert [merc.uuid for merc in surviving_roster] == ["survivor_1"]
        profile = get_profile(tmp_path)
        profile["profile"]["roster"] = [merc.to_dict() for merc in surviving_roster]
        profile["profile"]["player_xp"] = breakdown["player_xp_after"]
        profile["profile"]["player_level"] = breakdown["player_level_after"]
        profile["profile"]["active_merc_uuid"] = survivor.uuid
        profile["last_result"] = "partial"
        profile["last_reward_summary"] = breakdown
        profile["mission_reward_claimed"] = True
        save_profile(profile, tmp_path)

        reloaded = get_profile(tmp_path)
        assert len(reloaded["profile"]["roster"]) == 1
        loaded_survivor = Mercenary.from_dict(reloaded["profile"]["roster"][0])
        assert loaded_survivor.xp == 165
        assert loaded_survivor.level == 2
        assert loaded_survivor.to_dict()["unlocked_specializations"] == []
        assert reloaded["profile"]["player_xp"] == 141
        assert reloaded["profile"]["player_level"] == 2
        assert reloaded["last_reward_summary"]["total_player_xp"] == 41
        assert reloaded["mission_reward_claimed"] is True
