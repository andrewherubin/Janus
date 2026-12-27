"""Integration test — combat rules composed with content data and missions."""

from __future__ import annotations

import random

from content.loaders import (
    load_all_content,
    load_enemy_config,
    load_era_config,
    load_weapon_config,
)
from core.combat import (
    Weapon,
    apply_armor_reduction,
    calculate_base_damage,
    check_downed_state,
    check_friendly_fire,
)
from core.contracts import generate_offering
from core.missions import MissionManager
from core.roster import Mercenary


class TestContentLoading:
    def test_all_content_files_load_and_validate(self):
        content = load_all_content()
        assert set(content) == {"eras", "weapons", "enemies", "maps", "missions"}
        assert {"wwii", "ancient", "medieval"} <= set(content["eras"])
        assert {"rifle_m24", "pistol_1911", "mg_browning", "shotgun_12ga", "rifle_30cal"} <= set(
            content["weapons"]
        )
        assert {"german_soldier", "german_sergeant", "ally_soldier"} <= set(content["enemies"])
        assert {"wwii_shared_front"} <= set(content["maps"])
        assert {"wwii_patrol", "wwii_strongpoint", "wwii_supply_raid", "wwii_woodland_ambush"} <= set(
            content["missions"]
        )

    def test_era_weapon_enemy_configs(self):
        wwii = load_era_config("wwii")
        assert wwii is not None
        assert len(wwii["factions"]) == 2
        weapon = load_weapon_config("rifle_m24")
        assert weapon is not None
        assert weapon["damage_min"] == 35
        enemy = load_enemy_config("german_soldier")
        assert enemy is not None
        assert enemy["health"] == 60

    def test_wwii_mission_records_bind_to_generated_offering(self):
        content = load_all_content()
        era_missions = [
            mission_id
            for mission_id, mission in content["missions"].items()
            if mission["era"] == "wwii"
        ]
        options = generate_offering(
            1, rng=random.Random(5), count=3, mission_ids=era_missions
        )
        assert len(options) == 3
        assert len({option.mission_id for option in options}) == 3
        assert all(option.mission_id in content["missions"] for option in options)


class TestCombatContentIntegration:
    def test_weapon_damage_deterministic_with_seed(self):
        config = load_weapon_config("rifle_m24")
        weapon = Weapon(
            id=config["id"],
            name=config["name"],
            damage_min=config["damage_min"],
            damage_max=config["damage_max"],
            fire_rate=config["fire_rate"],
            range=config["range"],
            accuracy=config["accuracy"],
        )
        first = [calculate_base_damage(weapon, random.Random(42)) for _ in range(5)]
        second = [calculate_base_damage(weapon, random.Random(42)) for _ in range(5)]
        assert first == second
        assert all(35 <= damage <= 45 for damage in first)

    def test_armor_reduction_formula(self):
        assert apply_armor_reduction(100, 3) == 25
        assert apply_armor_reduction(100, 2) == 50
        assert apply_armor_reduction(1, 4) == 1

    def test_friendly_fire_invariant(self):
        assert check_friendly_fire("player_a", "player_b") is False

    def test_downed_threshold(self):
        merc = Mercenary(uuid="m1", max_health=100, health=25)
        assert check_downed_state(merc) is False
        merc.health = 24
        assert check_downed_state(merc) is True

    def test_enemy_dies_after_sustained_fire_with_armor(self):
        enemy = load_enemy_config("german_soldier")
        health = enemy["health"]
        rng = random.Random(42)
        weapon = Weapon(damage_min=35, damage_max=45)
        while health > 0:
            damage = calculate_base_damage(weapon, rng)
            health -= apply_armor_reduction(damage, enemy["armor_value"])
        assert health <= 0

    def test_mission_objectives_and_extraction_for_squad(self):
        missions = MissionManager("contract_test_001")
        assert missions.start_objective_sequence()
        objectives = missions.get_objectives()
        assert len(objectives) >= 2
        assert missions.merc_completed_required("merc_001") is False
        squad = [Mercenary(uuid="merc_001"), Mercenary(uuid="merc_002")]
        for objective in objectives:
            for merc in squad:
                assert missions.complete_objective(objective.id, merc.uuid)
        for merc in squad:
            assert missions.attempt_extraction(merc.uuid)

    def test_extraction_fails_without_all_objectives(self):
        missions = MissionManager("contract_test_002")
        missions.start_objective_sequence()
        objectives = missions.get_objectives()
        missions.complete_objective(objectives[0].id, "merc_001")
        assert missions.attempt_extraction("merc_001") is False
