"""Integration tests - clean v4 janus-company-v1 save helpers."""

from __future__ import annotations

import copy
import json
from pathlib import Path

import pytest

from core.company import (
    found_company,
    retire_merc,
    settle_contract,
    company_to_v4_profile,
)
from platform_services.save import (
    COMPANY_SCHEMA,
    COMPANY_SCHEMA_VERSION,
    CompanySchemaError,
    CorruptedSaveError,
    SaveError,
    company_patron_tier,
    company_profile_summary,
    default_company_profile,
    fresh_company_profile,
    hard_reset_below_v4,
    is_below_company_v4,
    load_company_profile,
    recover_company_from_backup,
    save_company_profile,
    validate_company_profile,
)


def _profile() -> dict:
    return fresh_company_profile(1916)


def _person(seed_suffix: str = "a", tier: str = "volunteer") -> dict:
    profile = _profile()
    person = profile["company"]["intake"]["candidates"][0]
    person = copy.deepcopy(person)
    person["uuid"] = f"merc-00000000000000{seed_suffix}"[-21:].replace("merc-", "merc-", 1)
    person["uuid"] = "merc-" + seed_suffix.rjust(16, "0")
    person["recruit_tier"] = tier
    if tier == "founder":
        person["traits"] = ["stretcher_bearer", "short_sighted"]
        person["kit"]["pattern_id"] = "line"
    return person


class TestCompanyProfileValidation:
    def test_fresh_profile_shape_and_determinism(self):
        profile = _profile()
        assert validate_company_profile(profile) is True
        assert profile["version"] == COMPANY_SCHEMA_VERSION == 4
        assert profile["schema"] == COMPANY_SCHEMA == "janus-company-v1"
        assert profile["active_era_id"] == "ww1"
        assert set(profile) == {"version", "schema", "active_era_id", "company", "eras"}
        company = profile["company"]
        assert company["ledger"] == {"funds": 120, "entries": []}
        assert company["cycle"] == 0
        assert len(company["roster"]) == 1
        assert company["roster"][0]["recruit_tier"] == "founder"
        assert company["roster"][0]["kit"] == {
            "pattern_id": "line",
            "tier": "issue",
            "mods": [],
            "wear": 0,
        }
        assert len(company["intake"]["candidates"]) == 3
        assert all(c["recruit_tier"] == "volunteer" for c in company["intake"]["candidates"])
        assert len({c["kit"]["pattern_id"] for c in company["intake"]["candidates"]}) == 3
        assert company["notice"]["used"] is False
        assert company["legacy"] == {"fixtures": [], "benevolent_fund": 0}
        assert set(profile["eras"]["ww1"]) == {
            "completions",
            "discovery",
            "unlocks",
            "onboarding_seen",
            "contracts_completed",
        }
        assert fresh_company_profile(1916) == profile
        assert fresh_company_profile(1917) != profile
        assert default_company_profile(1916) == profile
        custom = fresh_company_profile(5, "synthetic", roster=[_person("1", "founder"), _person("2"), _person("3"), _person("4")])
        assert validate_company_profile(custom) is True
        assert custom["active_era_id"] == "synthetic"
        assert "synthetic" in custom["eras"]

    @pytest.mark.parametrize("bad", [None, [], "profile", 3])
    def test_non_object_rejected(self, bad):
        assert validate_company_profile(bad) is False

    @pytest.mark.parametrize(
        "mutate",
        [
            lambda p: p.pop("schema"),
            lambda p: p.__setitem__("schema", "janus-company-v2"),
            lambda p: p.__setitem__("version", 3),
            lambda p: p.__setitem__("version", True),
            lambda p: p.__setitem__("version", "4"),
            lambda p: p.pop("active_era_id"),
            lambda p: p.__setitem__("active_era_id", ""),
            lambda p: p.__setitem__("active_era_id", "missing"),
            lambda p: p.__setitem__("profile", {}),
            lambda p: p.__setitem__("era_pref", "ww1"),
            lambda p: p.__setitem__("company", []),
            lambda p: p["company"].pop("seed"),
            lambda p: p["company"].__setitem__("unknown", 1),
            lambda p: p["company"].__setitem__("seed", -1),
            lambda p: p["company"].__setitem__("seed", True),
            lambda p: p["company"]["ledger"].__setitem__("funds", -1),
            lambda p: p["company"]["ledger"].__setitem__("entries", ["bad"]),
            lambda p: p["company"]["ledger"].pop("entries"),
            lambda p: p["company"]["roster"].__setitem__(0, "bad"),
            lambda p: p["company"].__setitem__("roster", [p["company"]["roster"][0]] * 4),
            lambda p: p["company"]["roster"].append(copy.deepcopy(p["company"]["roster"][0])),
            lambda p: p["company"].__setitem__("roster", [{"uuid": "merc-0000000000000001"}]),
            lambda p: p["company"].__setitem__("intake", []),
            lambda p: p["company"]["intake"].pop("cycle"),
            lambda p: p["company"]["intake"].__setitem__("nonce", -1),
            lambda p: p["company"]["intake"].__setitem__("era_id", ""),
            lambda p: p["company"]["intake"].__setitem__("candidates", "bad"),
            lambda p: p["company"]["notice"].__setitem__("used", "yes"),
            lambda p: p["company"]["notice"].__setitem__("tier", "wizard"),
            lambda p: p["company"]["notice"].__setitem__("cost", -1),
            lambda p: p["company"]["notice"].__setitem__("pattern_choice", "laser"),
            lambda p: p["company"]["notice"].__setitem__("candidates", "bad"),
            lambda p: p["company"].__setitem__("hall_of_fame", "bad"),
            lambda p: p["company"].__setitem__("veterans", "bad"),
            lambda p: p["company"].__setitem__("memorial", "bad"),
            lambda p: p["company"].__setitem__("legacy", []),
            lambda p: p["company"]["legacy"].__setitem__("fixtures", ["unknown"]),
            lambda p: p["company"]["legacy"].__setitem__("fixtures", ["oak_cabinet", "oak_cabinet"]),
            lambda p: p["company"]["legacy"].__setitem__("benevolent_fund", -5),
            lambda p: p["company"].__setitem__("journal", []),
            lambda p: p["company"]["journal"].__setitem__("entries", {}),
            lambda p: p["company"].__setitem__("discovery", []),
            lambda p: p["company"].__setitem__("settings", []),
            lambda p: p["company"].__setitem__("onboarding", []),
            lambda p: p["eras"].pop("ww1"),
            lambda p: p["eras"]["ww1"].pop("onboarding_seen"),
            lambda p: p["eras"]["ww1"].__setitem__("onboarding_seen", "no"),
            lambda p: p["eras"]["ww1"].__setitem__("contracts_completed", -1),
            lambda p: p["eras"]["ww1"].__setitem__("completions", []),
            lambda p: p.__setitem__("extra_top", 1),
        ],
    )
    def test_structure_rejections(self, mutate):
        profile = _profile()
        mutate(profile)
        assert validate_company_profile(profile) is False

    @pytest.mark.parametrize(
        "mutate",
        [
            lambda person: person.__setitem__("rarity", "rare"),
            lambda person: person.__setitem__("level", 2),
            lambda person: person.__setitem__("xp", 10),
            lambda person: person.__setitem__("class_type", "rifleman"),
            lambda person: person.__setitem__("equipment", []),
            lambda person: person.__setitem__("callsign", "Ghost"),
            lambda person: person.__setitem__("role", "support"),
            lambda person: person.__setitem__("unknown", 1),
            lambda person: person.pop("nickname"),
            lambda person: person.__setitem__("uuid", "merc-1"),
            lambda person: person.__setitem__("uuid", "person-0000000000000001"),
            lambda person: person.__setitem__("name", ""),
            lambda person: person.__setitem__("origin", "bad"),
            lambda person: person["origin"].__setitem__("label", ""),
            lambda person: person["origin"].__setitem__("extra", "x"),
            lambda person: person.__setitem__("look", "bad"),
            lambda person: person["look"].__setitem__("skin_tone", ""),
            lambda person: person["look"].__setitem__("accessory", ""),
            lambda person: person["look"].__setitem__("face_seed", -1),
            lambda person: person["look"].__setitem__("extra", 1),
            lambda person: person.__setitem__("recruit_tier", "legend"),
            lambda person: person.__setitem__("traits", "steady_nerves"),
            lambda person: person.__setitem__("traits", ["steady_nerves"]),
            lambda person: person.__setitem__("traits", ["steady_nerves"] * 2),
            lambda person: person.__setitem__("traits", ["steady_nerves", "missing"]),
            lambda person: person.__setitem__("traits", ["steady_nerves", "keen_eye", "strong_back", "green"]),
            lambda person: person["kit"].__setitem__("pattern_id", "laser"),
            lambda person: person["kit"].__setitem__("tier", "gold"),
            lambda person: person["kit"].__setitem__("mods", "sight"),
            lambda person: person["kit"].__setitem__("mods", ["sight", "sight"]),
            lambda person: person["kit"].__setitem__("mods", ["sight", "grip", "load"]),
            lambda person: person["kit"].__setitem__("mods", ["laser"]),
            lambda person: person["kit"].__setitem__("wear", -1),
            lambda person: person["kit"].__setitem__("items", ["smle_no1_mk3"]),
            lambda person: person["kit"].__setitem__("item_ids", []),
            lambda person: person["kit"].__setitem__("slot", "primary"),
            lambda person: person.__setitem__("wounded", "no"),
            lambda person: person.__setitem__("deeds", "bad"),
            lambda person: person.__setitem__("deeds", ["bad"]),
            lambda person: person["deeds"].append(
                {
                    "deed_id": "took_strongpoint",
                    "contract_id": "c",
                    "mission_id": "m",
                    "era_id": "ww1",
                    "side": "british_commonwealth",
                    "hard": "yes",
                }
            ),
            lambda person: person.__setitem__("scars", "bad"),
            lambda person: person.__setitem__("scars", ["bad"]),
            lambda person: person["scars"].append(
                {
                    "mission_id": "m",
                    "contract_id": "c",
                    "label": "l",
                    "era_id": "ww1",
                    "side": "british_commonwealth",
                    "extra": 1,
                }
            ),
            lambda person: person.__setitem__("record", "bad"),
            lambda person: person["record"].__setitem__("contracts", -1),
            lambda person: person["record"].__setitem__("contracts", True),
            lambda person: person["record"].__setitem__("last_side", ""),
            lambda person: person["record"].__setitem__("extra", 1),
        ],
    )
    def test_person_rejections(self, mutate):
        profile = _profile()
        person = profile["company"]["roster"][0]
        mutate(person)
        assert validate_company_profile(profile) is False

    def test_snapshot_records_validate_and_reject(self):
        profile = company_to_v4_profile(found_company(1916))
        company = found_company(1916)
        founder = company.roster[0]
        founder.record.extracted = 3
        founder.record.contracts = 3
        for deed_id in ("took_strongpoint", "bombed_dugout", "hard_extraction"):
            from core.mercenary import DeedEntry

            founder.deeds.append(DeedEntry(deed_id, "c", "m", "ww1", "british_commonwealth", True))
        retired = retire_merc(company, founder.uuid, as_legend=True)
        assert retired["ok"] is True
        profile = company_to_v4_profile(company)
        assert validate_company_profile(profile) is True
        assert len(profile["company"]["hall_of_fame"]) == 1
        hall_record = profile["company"]["hall_of_fame"][0]
        for mutate in (
            lambda r: r.__setitem__("mode", "veteran"),
            lambda r: r.pop("hall_id"),
            lambda r: r.__setitem__("keepsake", ""),
            lambda r: r.__setitem__("retired_cycle", -1),
            lambda r: r.__setitem__("pension_paid", True),
            lambda r: r["kit"].__setitem__("items", []),
        ):
            bad = copy.deepcopy(profile)
            mutate(bad["company"]["hall_of_fame"][0])
            assert validate_company_profile(bad) is False
        veterans_profile = company_to_v4_profile(found_company(7))
        veteran_company = found_company(7)
        veteran_company.ledger.funds = 0
        res = settle_contract(
            veteran_company,
            {"id": "c", "mission_id": "m", "era_id": "ww1", "side": "british_commonwealth"},
            veteran_company.roster[0].uuid,
            "killed",
        )
        assert res["status"] == "killed"
        memorial_profile = company_to_v4_profile(veteran_company)
        assert validate_company_profile(memorial_profile) is True
        bad_mem = copy.deepcopy(memorial_profile)
        bad_mem["company"]["memorial"][0].pop("killed_contract_id")
        assert validate_company_profile(bad_mem) is False
        bad_mem = copy.deepcopy(memorial_profile)
        bad_mem["company"]["memorial"][0]["legend_elect"] = "yes"
        assert validate_company_profile(bad_mem) is False
        # Veteran retirement snapshot mode checks.
        vet_company = found_company(9)
        assert retire_merc(vet_company, vet_company.roster[0].uuid)["ok"] is True
        vet_profile = company_to_v4_profile(vet_company)
        assert validate_company_profile(vet_profile) is True
        bad_vet = copy.deepcopy(vet_profile)
        bad_vet["company"]["veterans"][0]["mode"] = "legend"
        assert validate_company_profile(bad_vet) is False
        bad_vet = copy.deepcopy(vet_profile)
        bad_vet["company"]["veterans"][0]["pension_paid"] = False
        assert validate_company_profile(bad_vet) is False


class TestCompanySaveFiles:
    def test_missing_file_returns_fresh_profile_without_creating(self, tmp_path):
        profile = load_company_profile(tmp_path)
        assert validate_company_profile(profile) is True
        assert not (tmp_path / "save.json").exists()

    def test_roundtrip_save_load_and_backup_rotation(self, tmp_path):
        profile = _profile()
        save_company_profile(profile, tmp_path)
        loaded = load_company_profile(tmp_path)
        assert loaded == profile
        save_company_profile(profile, tmp_path)
        assert list(tmp_path.glob("save.bak.*")) == []
        changed = copy.deepcopy(profile)
        changed["company"]["ledger"]["funds"] = 150
        save_company_profile(changed, tmp_path)
        backups = list(tmp_path.glob("save.bak.*"))
        assert len(backups) == 1
        assert json.loads(backups[0].read_text(encoding="utf-8"))["company"]["ledger"]["funds"] == 120
        assert load_company_profile(tmp_path)["company"]["ledger"]["funds"] == 150
        recovered = recover_company_from_backup(tmp_path)
        assert recovered is not None
        assert recovered["company"]["ledger"]["funds"] == 120

    def test_corrupt_and_invalid_save_errors(self, tmp_path):
        (tmp_path / "save.json").write_text("{broken", encoding="utf-8")
        with pytest.raises(CorruptedSaveError):
            load_company_profile(tmp_path)
        bad = _profile()
        bad["company"]["ledger"]["funds"] = -1
        (tmp_path / "save.json").write_text(json.dumps(bad), encoding="utf-8")
        with pytest.raises(CompanySchemaError):
            load_company_profile(tmp_path)
        with pytest.raises(CompanySchemaError):
            save_company_profile(bad, tmp_path)
        with pytest.raises(SaveError):
            save_company_profile({"bad": object()}, tmp_path)

    def test_v3_and_v2_saves_hard_reset_below_v4_clearing_backups_journal(self, tmp_path):
        legacy_v3 = {
            "version": 3,
            "profile": {
                "id": "old",
                "version": 3,
                "era_pref": "ww1",
                "roster": [{"uuid": "old-merc"}],
                "player_xp": 500,
                "player_level": 4,
            },
            "deployment_journal": {"entries": [{"result": "completed"}]},
            "settings": {"difficulty": "normal"},
        }
        (tmp_path / "save.json").write_text(json.dumps(legacy_v3), encoding="utf-8")
        (tmp_path / "save.bak.20260101000000000000").write_text(json.dumps(legacy_v3), encoding="utf-8")
        (tmp_path / "journal.json").write_text(json.dumps([{"event": "x"}]), encoding="utf-8")
        loaded = load_company_profile(tmp_path)
        assert validate_company_profile(loaded) is True
        assert loaded["schema"] == "janus-company-v1"
        assert list(tmp_path.glob("save.bak.*")) == []
        assert not (tmp_path / "journal.json").exists()
        persisted = json.loads((tmp_path / "save.json").read_text(encoding="utf-8"))
        assert persisted == loaded

        legacy_v2 = {
            "version": 2,
            "profile": {"id": "legacy", "version": 2, "era_pref": "wwii", "roster": []},
            "deployment_journal": {"entries": []},
            "settings": {},
        }
        (tmp_path / "save.json").write_text(json.dumps(legacy_v2), encoding="utf-8")
        loaded2 = load_company_profile(tmp_path)
        assert validate_company_profile(loaded2) is True
        assert is_below_company_v4(legacy_v2) is True
        assert is_below_company_v4(legacy_v3) is True
        assert is_below_company_v4(loaded2) is False
        assert is_below_company_v4("bad") is False

    def test_saving_v4_over_legacy_clears_legacy_backups_and_journal(self, tmp_path):
        legacy_v3 = {"version": 3, "profile": {"version": 3, "era_pref": "ww1"}}
        (tmp_path / "save.json").write_text(json.dumps(legacy_v3), encoding="utf-8")
        (tmp_path / "save.bak.20260101000000000000").write_text(json.dumps(legacy_v3), encoding="utf-8")
        (tmp_path / "journal.json").write_text("[]", encoding="utf-8")
        save_company_profile(_profile(), tmp_path)
        assert list(tmp_path.glob("save.bak.*")) == []
        assert not (tmp_path / "journal.json").exists()

    def test_hard_reset_below_v4_helper_clears_and_writes(self, tmp_path):
        (tmp_path / "save.json").write_text("{broken", encoding="utf-8")
        (tmp_path / "save.json.tmp").write_text("{}", encoding="utf-8")
        (tmp_path / "save.tmp").write_text("{}", encoding="utf-8")
        (tmp_path / "journal.json").write_text("[]", encoding="utf-8")
        (tmp_path / "journal.tmp").write_text("[]", encoding="utf-8")
        (tmp_path / "save.bak.20260101000000000000").write_text("{}", encoding="utf-8")
        fresh = hard_reset_below_v4(tmp_path, seed=42)
        assert validate_company_profile(fresh) is True
        assert fresh["company"]["seed"] == 42
        assert not (tmp_path / "save.tmp").exists()
        assert not (tmp_path / "journal.json").exists()
        assert list(tmp_path.glob("save.bak.*")) == []

    def test_recover_from_backup_skips_invalid_and_v3(self, tmp_path):
        older = _profile()
        newer = copy.deepcopy(older)
        newer["company"]["ledger"]["funds"] = 222
        legacy = {"version": 3, "profile": {"version": 3, "era_pref": "ww1"}}
        (tmp_path / "save.bak.20260101000000000000").write_text(json.dumps(older), encoding="utf-8")
        (tmp_path / "save.bak.20260102000000000000").write_text(json.dumps(newer), encoding="utf-8")
        (tmp_path / "save.bak.20260103000000000000").write_text(json.dumps(legacy), encoding="utf-8")
        (tmp_path / "save.bak.20260104000000000000").write_text("{broken", encoding="utf-8")
        recovered = recover_company_from_backup(tmp_path)
        assert recovered is not None
        assert recovered["company"]["ledger"]["funds"] == 222

    def test_write_failure_cleans_temp_file(self, tmp_path, monkeypatch):
        def fail_replace(src, dst):
            raise OSError("disk full")

        monkeypatch.setattr("platform_services.save.os.replace", fail_replace)
        with pytest.raises(SaveError):
            save_company_profile(_profile(), tmp_path)
        assert not (tmp_path / "save.tmp").exists()

    def test_core_company_v4_profile_roundtrip_and_diagnostics(self, tmp_path):
        company = found_company(1916)
        profile = company_to_v4_profile(company)
        assert validate_company_profile(profile) is True
        save_company_profile(profile, tmp_path)
        loaded = load_company_profile(tmp_path)
        assert loaded == profile
        summary = company_profile_summary(loaded)
        assert summary["version"] == 4
        assert summary["schema"] == "janus-company-v1"
        assert summary["active_era_id"] == "ww1"
        assert summary["era_ids"] == ["ww1"]
        assert summary["company_id"] == company.id
        assert summary["seed"] == 1916
        assert summary["ledger_funds"] == 120
        assert summary["roster_count"] == 1
        assert summary["intake_count"] == 3
        assert summary["notice_used"] is False
        assert summary["hall_of_fame_count"] == 0
        assert summary["veterans_count"] == 0
        assert summary["memorial_count"] == 0
        assert summary["patron_tier"] == "None"
        assert company_patron_tier(loaded) == "None"
        company.legacy.benevolent_fund = 100
        assert company_patron_tier(company_to_v4_profile(company)) == "Benefactor"
        assert company_profile_summary("bad")["ledger_funds"] == 0
