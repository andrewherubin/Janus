"""Integration test — combat rules composed with active WW1 content data and missions."""

from __future__ import annotations

import random

from content.loaders import (
    get_weapon_by_class,
    load_all_content,
    load_enemy_config,
    load_era_config,
    load_weapon_config,
)
from content.ww1_validation import load_all_ww1_content, validate_ww1_active_orders
from core.combat import (
    Weapon,
    apply_armor_reduction,
    calculate_base_damage,
    check_downed_state,
    check_friendly_fire,
)
from core.contracts import generate_offering
from core.missions import MissionManager, objectives_for_mission
from core.roster import Mercenary


class TestContentLoading:
    def test_all_content_files_load_and_validate(self):
        content = load_all_content()
        assert set(content) == {"eras", "weapons", "enemies", "maps", "missions"}
        assert set(content["eras"]) == {"ww1"}
        assert content["eras"]["ww1"]["active"] is True
        assert {"british_commonwealth", "german_empire"} == {
            faction["id"] for faction in content["eras"]["ww1"]["factions"]
        }
        assert len(content["weapons"]) == 10
        assert {
            "smle_no1_mk3",
            "gewehr_98",
            "webley_mk6",
            "luger_p08",
            "lewis_gun",
            "mg08_15",
            "mills_no5",
            "stielhandgranate_m1917",
            "pattern_1907_bayonet",
            "trench_club",
        } <= set(content["weapons"])
        assert len(content["enemies"]) == 8
        assert {"british_rifleman", "german_rifleman"} <= set(content["enemies"])
        assert set(content["maps"]) == {"ancre_trois_tilleuls"}
        assert set(content["missions"]) == {"ww1_over_the_top", "ww1_stand_to"}
        ww1 = load_all_ww1_content()
        validate_ww1_active_orders(content["missions"], ww1["missions"], ww1["sector"], ww1["roles"])

    def test_era_weapon_enemy_configs(self):
        ww1 = load_era_config("ww1")
        assert ww1 is not None
        assert ww1["active"] is True
        assert len(ww1["factions"]) == 2
        assert set(ww1["weather_presets"]) == {"overcast_dawn", "mud_rain", "misty_dawn"}
        assert "dawn" in ww1["time_presets"]
        weapon = load_weapon_config("smle_no1_mk3")
        assert weapon is not None
        assert weapon["damage_min"] == 46
        assert weapon["magazine_size"] == 10
        enemy = load_enemy_config("german_rifleman")
        assert enemy is not None
        assert enemy["health"] == 64
        assert enemy["side"] == "german_empire"
        assert enemy["weapon_id"] == "gewehr_98"

    def test_class_weapons_are_side_aware(self):
        assert get_weapon_by_class("support")["id"] == "webley_mk6"
        assert get_weapon_by_class("support", player_side="german_empire")["id"] == "luger_p08"
        assert get_weapon_by_class("vanguard", player_side="german_empire")["id"] == "gewehr_98"
        assert get_weapon_by_class("unknown_class")["id"] == "smle_no1_mk3"

    def test_ww1_mission_records_bind_to_generated_side_selectable_offering(self):
        content = load_all_content()
        era_missions = [
            mission_id
            for mission_id, mission in content["missions"].items()
            if mission["era"] == "ww1"
        ]
        options = generate_offering(
            1, rng=random.Random(5), count=2, mission_ids=era_missions
        )
        assert len(options) == 2
        assert {option.mission_id for option in options} == set(era_missions)
        assert {option.player_side for option in options} == {
            "british_commonwealth",
            "german_empire",
        }
        assert all(option.era == "ww1" for option in options)
        assert all(option.mission_id in content["missions"] for option in options)
        for option in options:
            order = content["missions"][option.mission_id]
            enemies = order["enemy_ids_by_player_side"][option.player_side]
            assert all(enemy_id in content["enemies"] for enemy_id in enemies)


class TestCombatContentIntegration:
    def test_weapon_damage_deterministic_with_seed(self):
        config = load_weapon_config("smle_no1_mk3")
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
        assert all(46 <= damage <= 62 for damage in first)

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
        enemy = load_enemy_config("german_rifleman")
        health = enemy["health"]
        rng = random.Random(42)
        weapon = Weapon(damage_min=46, damage_max=62)
        while health > 0:
            damage = calculate_base_damage(weapon, rng)
            health -= apply_armor_reduction(damage, enemy["armor_value"])
        assert health <= 0

    def test_mission_objectives_and_extraction_for_squad(self):
        content = load_all_content()
        mission_def = content["missions"]["ww1_over_the_top"]
        objectives = objectives_for_mission("ww1_over_the_top", mission_def)
        assert len(objectives) >= 4
        assert objectives[-1].kind == "extract"
        assert any(objective.optional for objective in objectives)
        missions = MissionManager("ww1_over_the_top", objectives)
        assert missions.start_objective_sequence()
        squad = [Mercenary(uuid="merc_001"), Mercenary(uuid="merc_002")]
        for objective in objectives:
            if objective.optional:
                continue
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
