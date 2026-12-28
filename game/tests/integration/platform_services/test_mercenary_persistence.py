"""Integration tests - mercenary identity persistence through the local save."""

from __future__ import annotations

import json

from core.roster import Mercenary, recruit_merc
from platform_services.save import get_profile, save_profile, validate_profile


class TestMercenaryIdentityPersistence:
    def test_generated_identity_roundtrips_through_v3_save_file(self, tmp_path):
        merc = recruit_merc(rng_seed=314, level=2, class_type="specialist")
        profile = get_profile(tmp_path)
        profile["profile"]["roster"] = [merc.to_dict()]
        profile["profile"]["active_merc_uuid"] = merc.uuid
        save_profile(profile, tmp_path)

        reloaded = get_profile(tmp_path)
        assert validate_profile(reloaded) is True
        assert reloaded["version"] == 3
        assert reloaded["profile"]["active_merc_uuid"] == merc.uuid
        loaded = Mercenary.from_dict(reloaded["profile"]["roster"][0])
        assert loaded.to_dict() == merc.to_dict()
        assert loaded.origin_era == "ww1"

    def test_generated_specialization_unlocks_are_serialized_and_reloaded(self, tmp_path):
        merc = recruit_merc(rng_seed=733, level=3, class_type="specialist")
        payload = merc.to_dict()
        assert payload["unlocked_specializations"] == ["misc_mastery"]
        profile = get_profile(tmp_path)
        profile["profile"]["roster"] = [payload]
        save_profile(profile, tmp_path)

        reloaded = get_profile(tmp_path)
        loaded = Mercenary.from_dict(reloaded["profile"]["roster"][0])
        assert loaded.level == 3
        assert loaded.to_dict()["unlocked_specializations"] == ["misc_mastery"]

    def test_legacy_v3_mercenary_entry_without_identity_loads_and_migrates(self, tmp_path):
        profile = get_profile(tmp_path)
        profile["profile"]["roster"] = [
            {
                "uuid": "merc-00000000deadbeef",
                "class_type": "marksman",
                "rarity": "common",
                "level": 2,
                "xp": 150,
                "max_health": 100,
                "health": 100,
                "bleed_timer": 0.0,
                "state": "active",
                "equipment": [],
            }
        ]
        save_profile(profile, tmp_path)

        reloaded = get_profile(tmp_path)
        assert validate_profile(reloaded) is True
        assert "name" not in reloaded["profile"]["roster"][0]
        migrated = Mercenary.from_dict(reloaded["profile"]["roster"][0])
        assert migrated.name and migrated.callsign
        assert migrated.model_variant == "sniper_1916"
        assert migrated.origin_era == "ww1"
        assert migrated.origin

        reloaded["profile"]["roster"] = [migrated.to_dict()]
        save_profile(reloaded, tmp_path)
        again = get_profile(tmp_path)
        restored = Mercenary.from_dict(again["profile"]["roster"][0])
        assert restored.to_dict() == migrated.to_dict()

    def test_v2_save_is_hard_reset_before_mercenary_load(self, tmp_path):
        legacy_save = {
            "version": 2,
            "profile": {
                "id": "legacy-profile",
                "version": 2,
                "era_pref": "wwii",
                "roster": [{"uuid": "old-merc", "class_type": "support", "level": 4}],
                "player_xp": 400,
                "player_level": 4,
            },
            "deployment_journal": {"entries": []},
            "settings": {"difficulty": "normal", "sound_enabled": True},
        }
        (tmp_path / "save.json").write_text(json.dumps(legacy_save), encoding="utf-8")
        loaded = get_profile(tmp_path)
        assert validate_profile(loaded) is True
        assert loaded["version"] == 3
        assert loaded["profile"]["era_pref"] == "ww1"
        assert loaded["profile"]["roster"] == []
        assert loaded["profile"]["player_xp"] == 0

    def test_v3_save_without_active_merc_field_still_validates(self, tmp_path):
        legacy_save = {
            "version": 3,
            "profile": {
                "id": "legacy-profile",
                "version": 3,
                "era_pref": "ww1",
                "roster": [],
                "player_xp": 0,
                "player_level": 1,
            },
            "deployment_journal": {"entries": []},
            "settings": {"difficulty": "normal", "sound_enabled": True},
        }
        (tmp_path / "save.json").write_text(json.dumps(legacy_save), encoding="utf-8")
        loaded = get_profile(tmp_path)
        assert validate_profile(loaded) is True
        assert loaded["profile"]["roster"] == []
