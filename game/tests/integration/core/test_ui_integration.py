"""Integration test — UI/app flow, armory capacities and save persistence."""

from __future__ import annotations

import json

import pytest
from app.main import AppFlow, Screen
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
        assert profile["version"] == 2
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
        (tmp_path / "save.json").write_text(json.dumps({"version": 2}), encoding="utf-8")
        with pytest.raises(SchemaMismatchError):
            get_profile(tmp_path)
        with pytest.raises(SchemaMismatchError):
            save_profile({"version": 2}, tmp_path)
