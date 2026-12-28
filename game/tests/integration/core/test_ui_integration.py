"""Integration test - 3-tab app flow, content smoke and v4 save persistence."""

from __future__ import annotations

import json

import pytest
from app.main import AppFlow, Screen
from content.loaders import load_all_content
from content.ww1_validation import load_all_ww1_content, load_ww1_sector
from core.contracts import generate_offering
from platform_services.save import (
    CorruptedSaveError,
    SchemaMismatchError,
    fresh_company_profile,
    get_profile,
    save_profile,
)


class TestUINavigation:
    def test_three_tab_shell_and_deployment_flow(self):
        flow = AppFlow()
        assert flow.current == Screen.DEPLOY
        assert flow.go_to_section() is True
        assert flow.go_to_lan() is True
        assert flow.go_to_deploy() is True
        assert flow.go_to_lan() is True
        assert flow.go_to_section() is True
        assert flow.go_to_deploy() is True
        assert flow.begin_loading() is True
        assert flow.start_mission() is True
        assert flow.finish_mission() is True
        assert flow.return_to_deploy() is True
        assert flow.current == Screen.DEPLOY
        assert flow.history == [
            Screen.DEPLOY,
            Screen.SECTION,
            Screen.LAN,
            Screen.DEPLOY,
            Screen.LAN,
            Screen.SECTION,
            Screen.DEPLOY,
            Screen.LOADING,
            Screen.MISSION,
            Screen.RESULTS,
            Screen.DEPLOY,
        ]

    def test_invalid_transitions_rejected(self):
        flow = AppFlow()
        assert flow.start_mission() is False
        assert flow.finish_mission() is False
        assert flow.return_to_deploy() is False
        assert flow.can_transition(Screen.SECTION) is True
        assert flow.can_transition(Screen.LAN) is True
        assert flow.can_transition(Screen.LOADING) is True
        assert flow.can_transition(Screen.MISSION) is False
        assert flow.can_transition(Screen.RESULTS) is False
        assert flow.go_to_section() is True
        assert flow.can_transition(Screen.DEPLOY) is True
        assert flow.can_transition(Screen.LAN) is True
        assert flow.can_transition(Screen.LOADING) is False

    def test_loading_failure_and_results_section_prompt(self):
        flow = AppFlow()
        assert flow.begin_loading() is True
        assert flow.return_to_deploy() is True
        assert flow.current == Screen.DEPLOY
        flow = AppFlow()
        assert flow.begin_loading() and flow.start_mission() and flow.finish_mission()
        assert flow.go_to_section() is True
        assert flow.current == Screen.SECTION


class TestSavePersistenceFlow:
    def test_save_and_reload_v4_profile(self, tmp_path):
        profile = get_profile(tmp_path)
        assert profile["version"] == 4
        assert profile["schema"] == "janus-company-v1"
        assert profile["active_era_id"] == "ww1"
        profile["company"]["ledger"]["funds"] = 200
        save_profile(profile, tmp_path)
        assert get_profile(tmp_path)["company"]["ledger"]["funds"] == 200

    def test_changed_profile_creates_backup(self, tmp_path):
        profile = fresh_company_profile(1916)
        save_profile(profile, tmp_path)
        profile["company"]["ledger"]["funds"] = 150
        save_profile(profile, tmp_path)
        assert len(list(tmp_path.glob("save.bak.*"))) == 1

    def test_corrupted_save_raises(self, tmp_path):
        (tmp_path / "save.json").write_text("{not valid json", encoding="utf-8")
        with pytest.raises(CorruptedSaveError):
            get_profile(tmp_path)

    def test_schema_invalid_save_raises(self, tmp_path):
        (tmp_path / "save.json").write_text(json.dumps({"version": 4}), encoding="utf-8")
        with pytest.raises(SchemaMismatchError):
            get_profile(tmp_path)
        with pytest.raises(SchemaMismatchError):
            save_profile({"version": 2}, tmp_path)
        with pytest.raises(SchemaMismatchError):
            save_profile({"version": 4}, tmp_path)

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
            7, "ww1", 2, sorted(content["missions"]),
            ["british_commonwealth", "german_empire"],
        )
        assert {option.player_side for option in options} == {
            "british_commonwealth",
            "german_empire",
        }
        assert {option.mission_id for option in options} == {
            "ww1_over_the_top",
            "ww1_stand_to",
        }
        for option in options:
            assert option.era == "ww1"
            assert option.risk in ("standard", "hard")
            assert option.base_fee in (120, 180)
            assert option.optional_bonus == 30
            assert option.intel
            assert not hasattr(option, "reward_multiplier")
            assert not hasattr(option, "difficulty_hidden")

    def test_v2_profile_is_hard_reset_on_load(self, tmp_path):
        legacy = {
            "version": 2,
            "profile": {
                "id": "old", "version": 2, "era_pref": "wwii",
                "roster": [{"uuid": "old-merc"}], "player_xp": 300, "player_level": 4,
            },
            "deployment_journal": {"entries": [{"result": "completed"}]},
            "settings": {"difficulty": "normal", "sound_enabled": True},
        }
        (tmp_path / "save.json").write_text(json.dumps(legacy), encoding="utf-8")
        (tmp_path / "save.bak.20260101000000000000").write_text(json.dumps(legacy), encoding="utf-8")
        (tmp_path / "journal.json").write_text(json.dumps([{"event": "extract"}]), encoding="utf-8")
        reloaded = get_profile(tmp_path)
        assert reloaded["version"] == 4
        assert reloaded["schema"] == "janus-company-v1"
        assert reloaded["active_era_id"] == "ww1"
        assert reloaded["company"]["ledger"]["funds"] == 120
        assert len(reloaded["company"]["roster"]) == 1
        assert list(tmp_path.glob("save.bak.*")) == []
        assert not (tmp_path / "journal.json").exists()
