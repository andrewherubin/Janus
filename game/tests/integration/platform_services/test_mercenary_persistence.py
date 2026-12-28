"""Integration tests - v4 mercenary records persist through local company saves."""

from __future__ import annotations

import copy
import json

import pytest
from core.mercenary import Mercenary
from core.recruitment import generate_candidate, default_identity_catalog, default_traits_catalog, SplitMix64
from platform_services.save import (
    CompanySchemaError,
    fresh_company_profile,
    get_profile,
    save_profile,
    validate_profile,
)


class TestMercenaryIdentityPersistence:
    def test_generated_person_roundtrips_through_v4_save_file(self, tmp_path):
        profile = fresh_company_profile(1916)
        person = copy.deepcopy(profile["company"]["roster"][0])
        profile["company"]["roster"] = [person]
        save_profile(profile, tmp_path)
        reloaded = get_profile(tmp_path)
        assert validate_profile(reloaded) is True
        assert reloaded["version"] == 4
        assert reloaded["schema"] == "janus-company-v1"
        loaded = Mercenary.from_dict(reloaded["company"]["roster"][0])
        assert loaded.to_dict() == person
        assert loaded.origin.era_id == "ww1"
        assert loaded.look.skin_tone in {"fair", "light", "olive", "tan", "umber", "deep"}

    def test_person_traits_kit_wounds_deeds_scars_and_record_roundtrip(self, tmp_path):
        profile = fresh_company_profile(1916)
        person = profile["company"]["roster"][0]
        person["wounded"] = True
        person["kit"] = {"pattern_id": "medic", "tier": "signature", "mods": ["care"], "wear": 3}
        person["deeds"] = [{
            "deed_id": "took_strongpoint", "contract_id": "c1", "mission_id": "m1",
            "era_id": "ww1", "side": "british_commonwealth", "hard": True,
        }]
        person["scars"] = [{
            "mission_id": "m1", "contract_id": "c1", "label": "Over the Top",
            "era_id": "ww1", "side": "british_commonwealth",
        }]
        person["record"]["contracts"] = 2
        person["record"]["extracted"] = 1
        person["record"]["last_side"] = "british_commonwealth"
        save_profile(profile, tmp_path)
        reloaded = get_profile(tmp_path)
        loaded = Mercenary.from_dict(reloaded["company"]["roster"][0])
        assert loaded.to_dict() == person
        assert loaded.wounded is True
        assert loaded.effective_max_health() == 70
        assert loaded.kit.tier == "signature"
        assert loaded.deeds[0].deed_id == "took_strongpoint"
        assert loaded.scars[0].label == "Over the Top"
        assert loaded.record.extracted == 1

    def test_legacy_class_entry_is_rejected_by_v4_save_validation(self, tmp_path):
        profile = fresh_company_profile(1916)
        profile["company"]["roster"][0]["rarity"] = "rare"
        assert validate_profile(profile) is False
        with pytest.raises(CompanySchemaError):
            save_profile(profile, tmp_path)
        assert not (tmp_path / "save.json").exists()

    def test_v3_and_v2_saves_hard_reset_before_mercenary_load(self, tmp_path):
        legacy = {
            "version": 3,
            "profile": {
                "id": "old-profile", "version": 3, "era_pref": "ww1",
                "roster": [{"uuid": "old", "class_type": "support", "level": 4}],
                "player_xp": 400, "player_level": 4,
            },
            "deployment_journal": {"entries": []},
            "settings": {"difficulty": "normal", "sound_enabled": True},
        }
        (tmp_path / "save.json").write_text(json.dumps(legacy), encoding="utf-8")
        (tmp_path / "save.bak.20260101000000000000").write_text(json.dumps(legacy), encoding="utf-8")
        (tmp_path / "journal.json").write_text("[]", encoding="utf-8")
        loaded = get_profile(tmp_path)
        assert validate_profile(loaded) is True
        assert loaded["version"] == 4
        assert loaded["active_era_id"] == "ww1"
        assert len(loaded["company"]["roster"]) == 1
        assert loaded["company"]["roster"][0]["recruit_tier"] == "founder"
        assert list(tmp_path.glob("save.bak.*")) == []
        assert not (tmp_path / "journal.json").exists()
