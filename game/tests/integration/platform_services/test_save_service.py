"""Integration tests - local v4 company save persistence, hard reset and recovery."""

from __future__ import annotations

import copy
import json

import pytest
from platform_services.save import (
    BACKUP_SUFFIX,
    CorruptedSaveError,
    SaveError,
    SchemaMismatchError,
    checksum,
    default_profile,
    fresh_company_profile,
    get_deployment_journal,
    get_profile,
    hard_reset_below_v4,
    is_below_company_v4,
    load_company_profile,
    recover_from_backup,
    recover_company_from_backup,
    save_company_profile,
    save_deployment_journal,
    save_profile,
    validate_profile,
    validate_company_profile,
)


def _legacy_v3() -> dict:
    return {
        "version": 3,
        "profile": {
            "id": "legacy", "version": 3, "era_pref": "ww1", "roster": [{"uuid": "old-merc"}],
            "player_xp": 420, "player_level": 5,
        },
        "deployment_journal": {"entries": [{"result": "completed"}]},
        "settings": {"difficulty": "normal", "sound_enabled": True, "mouse_sensitivity": 1.7},
    }


class TestProfileValidation:
    def test_default_profile_is_valid_v4_company(self):
        profile = default_profile()
        assert validate_profile(profile) is True
        assert validate_company_profile(profile) is True
        assert profile["version"] == 4
        assert profile["schema"] == "janus-company-v1"
        assert profile["active_era_id"] == "ww1"
        assert set(profile) == {"version", "schema", "active_era_id", "company", "eras"}
        assert profile["company"]["ledger"]["funds"] == 120
        assert len(profile["company"]["roster"]) == 1
        assert len(profile["company"]["intake"]["candidates"]) == 3

    def test_roundtrip_preserves_ledger_cycle_roster_and_settings(self, tmp_path):
        profile = default_profile()
        profile["company"]["ledger"]["funds"] = 240
        profile["company"]["cycle"] = 3
        profile["company"]["journal"]["entries"].append({"event": "extract", "data": {"cause": "relief_handover"}})
        save_profile(profile, tmp_path)
        loaded = get_profile(tmp_path)
        assert validate_profile(loaded) is True
        assert loaded == profile
        assert loaded["company"]["ledger"]["funds"] == 240
        assert loaded["company"]["journal"]["entries"][-1]["event"] == "extract"

    def test_legacy_v3_profile_hard_resets_and_clears_backups_and_journal(self, tmp_path):
        legacy = _legacy_v3()
        (tmp_path / "save.json").write_text(json.dumps(legacy), encoding="utf-8")
        (tmp_path / "save.bak.20260101000000000000").write_text(json.dumps(legacy), encoding="utf-8")
        (tmp_path / "save.bak.20260102000000000000").write_text("{broken", encoding="utf-8")
        (tmp_path / "journal.json").write_text(json.dumps([{"event": "extract"}]), encoding="utf-8")
        loaded = get_profile(tmp_path)
        assert validate_profile(loaded) is True
        assert loaded["version"] == 4
        assert loaded["schema"] == "janus-company-v1"
        assert loaded["company"]["ledger"]["funds"] == 120
        assert loaded["company"]["cycle"] == 0
        assert list(tmp_path.glob("save.bak.*")) == []
        assert not (tmp_path / "journal.json").exists()
        persisted = json.loads((tmp_path / "save.json").read_text(encoding="utf-8"))
        assert persisted == loaded

    @pytest.mark.parametrize(
        "data",
        [
            None, [], "profile", {"version": 2}, {"version": 3},
            {"version": 4},
            {"version": 4, "schema": "janus-company-v1"},
            {"version": 4, "schema": "wrong", "active_era_id": "ww1", "company": {}, "eras": {}},
        ],
    )
    def test_invalid_shapes_rejected(self, data):
        assert validate_profile(data) is False

    def test_v4_requires_exact_company_schema_and_types(self, tmp_path):
        for mutate in (
            lambda p: p.__setitem__("version", 3),
            lambda p: p.__setitem__("version", True),
            lambda p: p.__setitem__("version", "4"),
            lambda p: p.__setitem__("schema", "janus-company-v2"),
            lambda p: p.pop("active_era_id"),
            lambda p: p.__setitem__("active_era_id", "missing"),
            lambda p: p["company"]["ledger"].__setitem__("funds", -1),
            lambda p: p["company"].__setitem__("callsign", "Ghost"),
            lambda p: p["company"]["roster"][0].__setitem__("level", 2),
            lambda p: p["company"]["roster"][0].__setitem__("xp", 10),
            lambda p: p["company"]["roster"][0].__setitem__("equipment", []),
            lambda p: p["company"]["roster"][0]["kit"].__setitem__("items", ["smle_no1_mk3"]),
            lambda p: p["company"]["roster"][0].__setitem__("rarity", "rare"),
            lambda p: p["company"]["roster"][0].__setitem__("class_type", "support"),
            lambda p: p.__setitem__("profile", {}),
            lambda p: p.__setitem__("settings", {}),
        ):
            profile = default_profile()
            mutate(profile)
            assert validate_profile(profile) is False

    def test_checksum_is_order_independent(self):
        assert checksum({"a": 1, "b": 2}) == checksum({"b": 2, "a": 1})
        assert checksum({"a": 1}) != checksum({"a": 2})


class TestSaveProfile:
    def test_saving_identical_profile_does_not_create_backup(self, tmp_path):
        profile = get_profile(tmp_path)
        save_profile(profile, tmp_path)
        save_profile(profile, tmp_path)
        assert list(tmp_path.glob("save.bak.*")) == []

    def test_changed_profile_rotates_backup(self, tmp_path):
        profile = get_profile(tmp_path)
        save_profile(profile, tmp_path)
        changed = copy.deepcopy(profile)
        changed["company"]["ledger"]["funds"] = 150
        save_profile(changed, tmp_path)
        backups = list(tmp_path.glob("save.bak.*"))
        assert len(backups) == 1
        assert json.loads(backups[0].read_text(encoding="utf-8"))["company"]["ledger"]["funds"] == 120
        assert json.loads((tmp_path / "save.json").read_text(encoding="utf-8"))["company"]["ledger"]["funds"] == 150

    def test_saving_over_legacy_v3_clears_backups_and_journal_without_keeping(self, tmp_path):
        legacy = _legacy_v3()
        (tmp_path / "save.json").write_text(json.dumps(legacy), encoding="utf-8")
        (tmp_path / "save.bak.20260101000000000000").write_text(json.dumps(legacy), encoding="utf-8")
        (tmp_path / "journal.json").write_text("[]", encoding="utf-8")
        fresh = fresh_company_profile(7)
        save_profile(fresh, tmp_path)
        assert list(tmp_path.glob("save.bak.*")) == []
        assert not (tmp_path / "journal.json").exists()
        assert get_profile(tmp_path) == fresh

    def test_write_failure_cleans_temp_file_and_raises_save_error(self, tmp_path, monkeypatch):
        def fail_replace(src, dst):
            raise OSError("disk full")

        monkeypatch.setattr("platform_services.save.os.replace", fail_replace)
        with pytest.raises(SaveError):
            save_company_profile(fresh_company_profile(1), tmp_path)
        assert not (tmp_path / "save.tmp").exists()

    def test_unserializable_profile_raises_save_error(self, tmp_path):
        profile = default_profile()
        profile["company"]["settings"]["bad"] = object()
        with pytest.raises(SaveError):
            save_company_profile(profile, tmp_path)
        assert not (tmp_path / "save.tmp").exists()

    def test_get_profile_wraps_corruption_and_schema_errors(self, tmp_path):
        (tmp_path / "save.json").write_text("{broken", encoding="utf-8")
        with pytest.raises(CorruptedSaveError):
            get_profile(tmp_path)
        (tmp_path / "save.json").write_text(json.dumps({"version": 4}), encoding="utf-8")
        with pytest.raises(SchemaMismatchError):
            get_profile(tmp_path)

    def test_invalid_existing_save_is_rejected_and_not_backed_up(self, tmp_path):
        (tmp_path / "save.json").write_text(json.dumps({"version": 4}), encoding="utf-8")
        with pytest.raises(SchemaMismatchError):
            get_profile(tmp_path)


class TestDeploymentJournal:
    def test_missing_journal_returns_empty_list(self, tmp_path):
        assert get_deployment_journal(tmp_path) == []

    def test_journal_round_trip(self, tmp_path):
        entries = [{"contract": "ww1_over_the_top", "result": "completed", "player_side": "german_empire"}]
        save_deployment_journal(entries, tmp_path)
        assert get_deployment_journal(tmp_path) == entries

    def test_corrupted_or_non_list_journal_returns_empty_list(self, tmp_path):
        journal = tmp_path / "journal.json"
        journal.write_text("{broken", encoding="utf-8")
        assert get_deployment_journal(tmp_path) == []
        journal.write_text(json.dumps({"entries": []}), encoding="utf-8")
        assert get_deployment_journal(tmp_path) == []


class TestBackupRecovery:
    def test_no_backups_returns_none(self, tmp_path):
        assert recover_from_backup(tmp_path) is None

    def test_newest_valid_v4_backup_is_returned_and_legacy_skipped(self, tmp_path):
        older = fresh_company_profile(1)
        newer = fresh_company_profile(2)
        (tmp_path / "save.bak.20260101000000000000").write_text(json.dumps(older), encoding="utf-8")
        (tmp_path / "save.bak.20260102000000000000").write_text(json.dumps(newer), encoding="utf-8")
        (tmp_path / "save.bak.20260103000000000000").write_text(json.dumps(_legacy_v3()), encoding="utf-8")
        recovered = recover_from_backup(tmp_path)
        assert recovered is not None
        assert recovered["company"]["seed"] == 2
        assert recovered["version"] == 4
        assert recover_company_from_backup(tmp_path) == newer

    def test_invalid_newer_backups_are_skipped(self, tmp_path):
        older = fresh_company_profile(1)
        (tmp_path / "save.bak.20260101000000000000").write_text(json.dumps(older), encoding="utf-8")
        (tmp_path / "save.bak.20260102000000000000").write_text("{broken", encoding="utf-8")
        (tmp_path / "save.bak.20260103000000000000").write_text(json.dumps({"version": 3}), encoding="utf-8")
        assert recover_from_backup(tmp_path) == older

    def test_helpers_and_below_v4_detection(self, tmp_path):
        assert is_below_company_v4({"version": 3}) is True
        assert is_below_company_v4({"version": 4, "schema": "janus-company-v1"}) is False
        assert is_below_company_v4(fresh_company_profile()) is False
        assert BACKUP_SUFFIX == ".bak"
        fresh = hard_reset_below_v4(tmp_path, seed=42)
        assert fresh["company"]["seed"] == 42
        assert load_company_profile(tmp_path) == fresh
        assert (tmp_path / "save.json").exists()
