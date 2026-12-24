"""Integration tests - local save persistence, backups and recovery."""

from __future__ import annotations

import json

import pytest

from platform_services.save import (
    CorruptedSaveError,
    SaveError,
    SchemaMismatchError,
    checksum,
    default_profile,
    get_deployment_journal,
    get_profile,
    recover_from_backup,
    save_deployment_journal,
    save_profile,
    validate_profile,
)


def _valid_profile(marker: str = "merc_1") -> dict:
    profile = default_profile()
    profile["profile"]["roster"] = [marker]
    return profile


class TestProfileValidation:
    def test_default_profile_is_valid(self):
        profile = default_profile()
        assert validate_profile(profile) is True
        assert profile["version"] == 2

    @pytest.mark.parametrize("data", [None, [], "profile", {"version": 2}])
    def test_invalid_shapes_rejected(self, data):
        assert validate_profile(data) is False

    def test_profile_field_must_be_object(self):
        profile = default_profile()
        profile["profile"] = []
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

    def test_saving_corrupted_existing_save_still_rotates_backup(self, tmp_path):
        (tmp_path / "save.json").write_text("{broken", encoding="utf-8")
        profile = _valid_profile()
        save_profile(profile, tmp_path)
        assert len(list(tmp_path.glob("save.bak.*"))) == 1
        assert get_profile(tmp_path)["profile"]["roster"] == ["merc_1"]

    def test_invalid_profile_existing_with_wrong_schema_is_replaced_with_backup(self, tmp_path):
        (tmp_path / "save.json").write_text(json.dumps({"version": 2}), encoding="utf-8")
        save_profile(_valid_profile(), tmp_path)
        assert len(list(tmp_path.glob("save.bak.*"))) == 1

    def test_write_failure_cleans_temp_file_and_raises_save_error(self, tmp_path, monkeypatch):
        def fail_replace(src, dst):
            raise OSError("disk full")

        monkeypatch.setattr("platform_services.save.os.replace", fail_replace)
        with pytest.raises(SaveError):
            save_profile(_valid_profile(), tmp_path)
        assert not (tmp_path / "save.tmp").exists()

    def test_unserializable_profile_raises_save_error(self, tmp_path):
        profile = _valid_profile()
        profile["settings"]["bad"] = object()
        with pytest.raises(SaveError):
            save_profile(profile, tmp_path)
        assert not (tmp_path / "save.tmp").exists()

    def test_get_profile_wraps_corruption_and_schema_errors(self, tmp_path):
        (tmp_path / "save.json").write_text("{broken", encoding="utf-8")
        with pytest.raises(CorruptedSaveError):
            get_profile(tmp_path)
        (tmp_path / "save.json").write_text(json.dumps({"version": 2}), encoding="utf-8")
        with pytest.raises(SchemaMismatchError):
            get_profile(tmp_path)


class TestDeploymentJournal:
    def test_missing_journal_returns_empty_list(self, tmp_path):
        assert get_deployment_journal(tmp_path) == []

    def test_journal_round_trip(self, tmp_path):
        entries = [{"contract": "c1", "result": "completed"}]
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

    def test_newest_valid_backup_is_returned(self, tmp_path):
        older = _valid_profile("older")
        newer = _valid_profile("newer")
        (tmp_path / "save.bak.20260101000000000000").write_text(
            json.dumps(older), encoding="utf-8"
        )
        (tmp_path / "save.bak.20260102000000000000").write_text(
            json.dumps(newer), encoding="utf-8"
        )
        recovered = recover_from_backup(tmp_path)
        assert recovered is not None
        assert recovered["profile"]["roster"] == ["newer"]

    def test_invalid_newer_backups_are_skipped(self, tmp_path):
        older = _valid_profile("older")
        (tmp_path / "save.bak.20260101000000000000").write_text(
            json.dumps(older), encoding="utf-8"
        )
        (tmp_path / "save.bak.20260102000000000000").write_text("{broken", encoding="utf-8")
        (tmp_path / "save.bak.20260103000000000000").write_text(
            json.dumps({"version": 2}), encoding="utf-8"
        )
        recovered = recover_from_backup(tmp_path)
        assert recovered is not None
        assert recovered["profile"]["roster"] == ["older"]
