"""Integration tests - local v3 save persistence, hard reset, backups and recovery."""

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


def _legacy_v2(marker: str = "old_merc") -> dict:
    return {
        "version": 2,
        "profile": {
            "id": "legacy",
            "version": 2,
            "era_pref": "wwii",
            "roster": [marker],
            "player_xp": 420,
            "player_level": 5,
        },
        "deployment_journal": {"entries": [{"result": "completed"}]},
        "settings": {"difficulty": "normal", "sound_enabled": True, "mouse_sensitivity": 1.7},
    }


class TestProfileValidation:
    def test_default_profile_is_valid_v3_ww1(self):
        profile = default_profile()
        assert validate_profile(profile) is True
        assert profile["version"] == 3
        assert profile["profile"]["version"] == 3
        assert profile["profile"]["era_pref"] == "ww1"
        assert profile["profile"]["player_xp"] == 0
        assert profile["profile"]["player_level"] == 1
        assert profile["profile"]["roster"] == []

    def test_roundtrip_preserves_player_progression_and_reward_summary(self, tmp_path):
        profile = default_profile()
        profile["profile"]["player_xp"] = 120
        profile["profile"]["player_level"] = 2
        profile["last_reward_summary"] = {
            "outcome": "completed",
            "total_merc_xp": 120,
            "total_player_xp": 60,
            "player_level_after": 2,
        }
        profile["mission_reward_claimed"] = True
        save_profile(profile, tmp_path)
        loaded = get_profile(tmp_path)
        assert validate_profile(loaded) is True
        assert loaded["profile"]["player_xp"] == 120
        assert loaded["profile"]["player_level"] == 2
        assert loaded["last_reward_summary"]["total_player_xp"] == 60
        assert loaded["mission_reward_claimed"] is True

    def test_legacy_v2_profile_hard_resets_and_clears_backups_and_journal(self, tmp_path):
        legacy = _legacy_v2("old_merc")
        (tmp_path / "save.json").write_text(json.dumps(legacy), encoding="utf-8")
        (tmp_path / "save.bak.20260101000000000000").write_text(
            json.dumps(_legacy_v2("older_merc")), encoding="utf-8"
        )
        (tmp_path / "save.bak.20260102000000000000").write_text("{broken", encoding="utf-8")
        (tmp_path / "journal.json").write_text(json.dumps([{"event": "extract"}]), encoding="utf-8")
        loaded = get_profile(tmp_path)
        assert validate_profile(loaded) is True
        assert loaded["version"] == 3
        assert loaded["profile"]["version"] == 3
        assert loaded["profile"]["era_pref"] == "ww1"
        assert loaded["profile"]["roster"] == []
        assert loaded["profile"]["player_xp"] == 0
        assert loaded["profile"]["player_level"] == 1
        assert loaded["settings"] == {"difficulty": "normal", "sound_enabled": True}
        assert list(tmp_path.glob("save.bak.*")) == []
        assert not (tmp_path / "journal.json").exists()
        # The fresh v3 profile was persisted and reloads cleanly.
        persisted = json.loads((tmp_path / "save.json").read_text(encoding="utf-8"))
        assert validate_profile(persisted)
        assert persisted["profile"]["roster"] == []

    @pytest.mark.parametrize(
        "data",
        [
            None,
            [],
            "profile",
            {"version": 2},
            {"version": 3},
            {"version": 4},
            {"version": 3, "profile": {}, "deployment_journal": {}, "settings": {}},
        ],
    )
    def test_invalid_shapes_rejected(self, data):
        assert validate_profile(data) is False

    def test_profile_field_must_be_object(self):
        profile = default_profile()
        profile["profile"] = []
        assert validate_profile(profile) is False

    def test_v3_requires_ww1_version_fields_and_types(self):
        for mutation in (
            lambda p: p["profile"].__setitem__("era_pref", "wwii"),
            lambda p: p["profile"].__setitem__("version", 2),
            lambda p: p.__setitem__("version", "3"),
            lambda p: p["profile"].__setitem__("roster", "bad"),
            lambda p: p["profile"].__setitem__("player_xp", -1),
            lambda p: p["profile"].__setitem__("player_xp", True),
            lambda p: p["profile"].__setitem__("player_level", 0),
            lambda p: p.__setitem__("settings", []),
            lambda p: p.__setitem__("deployment_journal", []),
        ):
            profile = default_profile()
            mutation(profile)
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
        (tmp_path / "save.json").write_text(json.dumps({"version": 3}), encoding="utf-8")
        save_profile(_valid_profile(), tmp_path)
        assert len(list(tmp_path.glob("save.bak.*"))) == 1

    def test_saving_v3_over_legacy_v2_clears_v2_backups_without_keeping_them(self, tmp_path):
        (tmp_path / "save.json").write_text(json.dumps(_legacy_v2()), encoding="utf-8")
        (tmp_path / "save.bak.20260101000000000000").write_text(
            json.dumps(_legacy_v2()), encoding="utf-8"
        )
        save_profile(_valid_profile("fresh"), tmp_path)
        assert list(tmp_path.glob("save.bak.*")) == []
        assert get_profile(tmp_path)["profile"]["roster"] == ["fresh"]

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
        (tmp_path / "save.json").write_text(json.dumps({"version": 3}), encoding="utf-8")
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

    def test_newest_valid_v3_backup_is_returned_and_legacy_v2_skipped(self, tmp_path):
        older = _valid_profile("older")
        newer = _valid_profile("newer")
        (tmp_path / "save.bak.20260101000000000000").write_text(
            json.dumps(older), encoding="utf-8"
        )
        (tmp_path / "save.bak.20260102000000000000").write_text(
            json.dumps(newer), encoding="utf-8"
        )
        (tmp_path / "save.bak.20260103000000000000").write_text(
            json.dumps(_legacy_v2("legacy")), encoding="utf-8"
        )
        recovered = recover_from_backup(tmp_path)
        assert recovered is not None
        assert recovered["profile"]["roster"] == ["newer"]
        assert recovered["version"] == 3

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
