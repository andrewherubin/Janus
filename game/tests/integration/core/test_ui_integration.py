"""Integration test — UI/app flow, armory capacities and save persistence."""

from __future__ import annotations

import json
import random

import pytest
from app.main import AppFlow, Screen
from content.loaders import load_all_content
from content.ww1_validation import load_all_ww1_content, load_ww1_sector
from core.contracts import generate_offering
from core.roster import ClassCapacity, Mercenary
from platform_services.save import (
    CorruptedSaveError,
    SchemaMismatchError,
    get_profile,
    save_profile,
)


class TestUINavigation:
    def test_complete_flow_deploy_contracts_armory_loading_mission_results_hub(self):
        flow = AppFlow()
        assert flow.current == Screen.HUB
        assert flow.go_to_contracts() is True
        assert flow.go_to_armory() is True
        assert flow.begin_loading() is True
        assert flow.start_mission() is True
        assert flow.finish_mission() is True
        assert flow.return_to_hub() is True
        assert flow.current == Screen.HUB
        assert flow.history == [
            Screen.HUB,
            Screen.CONTRACTS,
            Screen.ARMORY,
            Screen.LOADING,
            Screen.MISSION,
            Screen.RESULTS,
            Screen.HUB,
        ]

    def test_invalid_transition_rejected(self):
        flow = AppFlow()
        assert flow.go_to_armory() is False  # Must visit Contracts first
        assert flow.start_mission() is False  # Must lock contract/armory/loading first
        assert flow.finish_mission() is False
        assert flow.history == [Screen.HUB]

    def test_loading_failure_can_return_to_command_shell(self):
        flow = AppFlow()
        assert flow.go_to_contracts() is True
        assert flow.go_to_armory() is True
        assert flow.begin_loading() is True
        assert flow.return_to_hub() is True
        assert flow.current == Screen.HUB

    def test_can_transition_queries(self):
        flow = AppFlow()
        assert flow.can_transition(Screen.CONTRACTS) is True
        assert flow.can_transition(Screen.ARMORY) is False
        assert flow.can_transition(Screen.MISSION) is False
        assert flow.can_transition(Screen.RESULTS) is False
        assert flow.go_to_contracts() is True
        assert flow.can_transition(Screen.ARMORY) is True
        assert flow.can_transition(Screen.LOADING) is False


class TestArmoryCapacity:
    def test_equipment_capacity_by_class(self):
        assert ClassCapacity.get_class_capacity("vanguard") == 4
        assert ClassCapacity.get_class_capacity("marksman") == 3
        assert ClassCapacity.get_class_capacity("support") == 2
        assert ClassCapacity.get_class_capacity("specialist") == 3

    def test_can_equip_boundaries(self):
        assert ClassCapacity.can_equip("vanguard", 3) is True
        assert ClassCapacity.can_equip("vanguard", 4) is False
        assert ClassCapacity.can_equip("support", 2) is False

    def test_merc_equipment_enforces_capacity(self):
        support = Mercenary(uuid="m3", class_type="support")
        assert support.equip("medkit")
        assert support.equip("bandage")
        assert support.equip("stim") is False


class TestSavePersistenceFlow:
    def test_save_and_reload_profile(self, tmp_path):
        profile = get_profile(tmp_path)
        assert profile["version"] == 3
        assert profile["profile"]["era_pref"] == "ww1"
        profile["profile"]["roster"] = ["merc_001"]
        save_profile(profile, tmp_path)
        reloaded = get_profile(tmp_path)
        assert reloaded["profile"]["roster"] == ["merc_001"]
        assert reloaded["settings"]["sound_enabled"] is True

    def test_changed_profile_creates_backup(self, tmp_path):
        profile = get_profile(tmp_path)
        save_profile(profile, tmp_path)
        profile["profile"]["roster"] = ["merc_002"]
        save_profile(profile, tmp_path)
        backups = list(tmp_path.glob("save.bak.*"))
        assert len(backups) == 1

    def test_corrupted_save_raises(self, tmp_path):
        (tmp_path / "save.json").write_text("{not valid json", encoding="utf-8")
        with pytest.raises(CorruptedSaveError):
            get_profile(tmp_path)

    def test_schema_invalid_save_raises(self, tmp_path):
        (tmp_path / "save.json").write_text(json.dumps({"version": 3}), encoding="utf-8")
        with pytest.raises(SchemaMismatchError):
            get_profile(tmp_path)
        with pytest.raises(SchemaMismatchError):
            save_profile({"version": 2}, tmp_path)
        with pytest.raises(SchemaMismatchError):
            save_profile({"version": 3}, tmp_path)

    def test_ww1_active_content_trench_sector_and_side_selectable_orders(self):
        content = load_all_content()
        assert set(content["eras"]) == {"ww1"}
        era = content["eras"]["ww1"]
        assert "1916" in era["setting"]
        assert {faction["id"] for faction in era["factions"]} == {
            "british_commonwealth",
            "german_empire",
        }
        assert set(content["weapons"]) == {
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
        }
        assert set(content["maps"]) == {"ancre_trois_tilleuls"}
        sector = content["maps"]["ancre_trois_tilleuls"]
        assert "juniper_pocket" in sector["sites"]
        landmark_ids = {entry["id"] for entry in sector["landmarks"]}
        assert {
            "ferme_des_trois_tilleuls",
            "flooded_crater_basin",
            "juniper_pillbox",
            "aid_post_dugout",
        } <= landmark_ids
        assert set(content["missions"]) == {"ww1_over_the_top", "ww1_stand_to"}
        for mission in content["missions"].values():
            assert mission["shared_sector"] is True
            assert mission["side_selectable"] is True
            assert mission["player_sides"] == ["british_commonwealth", "german_empire"]
            assert mission["map_id"] == "ancre_trois_tilleuls"
        ww1_content = load_all_ww1_content()
        assert {"roles", "sector", "missions", "identity"} <= set(ww1_content)
        assert {entry["id"] for entry in load_ww1_sector()["landmarks"]} >= {
            "ferme_des_trois_tilleuls",
            "flooded_crater_basin",
            "juniper_pillbox",
            "ruined_mill_ancre",
            "aid_post_dugout",
        }
        options = generate_offering(
            player_level=2,
            rng=random.Random(7),
            era="ww1",
            count=2,
            mission_ids=sorted(content["missions"]),
            player_sides=["british_commonwealth", "german_empire"],
        )
        assert {option.player_side for option in options} == {
            "british_commonwealth",
            "german_empire",
        }
        assert {option.mission_id for option in options} == {
            "ww1_over_the_top",
            "ww1_stand_to",
        }
        assert all(option.era == "ww1" and option.difficulty_hidden for option in options)

    def test_v2_profile_is_hard_reset_on_load(self, tmp_path):
        legacy = {
            "version": 2,
            "profile": {
                "id": "old",
                "version": 2,
                "era_pref": "wwii",
                "roster": [{"uuid": "old-merc"}],
                "player_xp": 300,
                "player_level": 4,
            },
            "deployment_journal": {"entries": [{"result": "completed"}]},
            "settings": {"difficulty": "normal", "sound_enabled": True},
        }
        (tmp_path / "save.json").write_text(json.dumps(legacy), encoding="utf-8")
        (tmp_path / "save.bak.20260101000000000000").write_text(json.dumps(legacy), encoding="utf-8")
        (tmp_path / "journal.json").write_text(json.dumps([{"event": "extract"}]), encoding="utf-8")
        reloaded = get_profile(tmp_path)
        assert reloaded["version"] == 3
        assert reloaded["profile"]["era_pref"] == "ww1"
        assert reloaded["profile"]["roster"] == []
        assert reloaded["profile"]["player_xp"] == 0
        assert reloaded["settings"] == {"difficulty": "normal", "sound_enabled": True}
        assert list(tmp_path.glob("save.bak.*")) == []
        assert not (tmp_path / "journal.json").exists()
