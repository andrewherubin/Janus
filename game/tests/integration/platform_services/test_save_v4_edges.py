"""Integration tests - additional v4 save validation/generator branch coverage."""

from __future__ import annotations

import copy
import json

import pytest

from platform_services import save as save_mod
from platform_services.save import (
    CompanySchemaError,
    SaveError,
    company_patron_tier,
    fresh_company_profile,
    recover_company_from_backup,
    save_company_profile,
    validate_company_profile,
)


def _profile():
    return fresh_company_profile(1916)


class TestCompanyV4ValidationEdges:
    def test_person_traits_three_positives_and_valid_deeds_scars(self):
        profile = _profile()
        person = profile["company"]["roster"][0]
        person["traits"] = ["steady_nerves", "strong_back", "gentle_hands"]
        assert validate_company_profile(profile) is False

        profile = _profile()
        person = profile["company"]["roster"][0]
        person["deeds"] = [
            {
                "deed_id": "took_strongpoint",
                "contract_id": "c1",
                "mission_id": "m1",
                "era_id": "ww1",
                "side": "british_commonwealth",
                "hard": False,
            }
        ]
        person["scars"] = [
            {
                "mission_id": "m1",
                "contract_id": "c1",
                "label": "Over the Top",
                "era_id": "ww1",
                "side": "british_commonwealth",
            }
        ]
        assert validate_company_profile(profile) is True

    def test_notice_candidates_and_tier_branches(self):
        profile = _profile()
        notice = profile["company"]["notice"]
        notice["used"] = True
        notice["tier"] = "contractor"
        notice["cost"] = 40
        notice["pattern_choice"] = "line"
        notice["candidates"] = [copy.deepcopy(profile["company"]["intake"]["candidates"][0])]
        assert validate_company_profile(profile) is True

        bad = copy.deepcopy(profile)
        bad["company"]["notice"]["tier"] = "wizard"
        assert validate_company_profile(bad) is False
        bad = copy.deepcopy(profile)
        bad["company"]["notice"]["tier"] = None
        bad["company"]["notice"]["candidates"] = [{"uuid": "bad"}]
        assert validate_company_profile(bad) is False

    def test_snapshot_required_fields_and_bool_fields(self):
        # Build a profile with one valid hall, veteran and memorial snapshot.
        profile = _profile()
        person = copy.deepcopy(profile["company"]["roster"][0])
        hall = copy.deepcopy(person)
        hall.update(
            {
                "retired_era_id": "ww1",
                "retired_side": "british_commonwealth",
                "retired_cycle": 1,
                "mode": "legend",
                "pension_paid": 100,
                "legend_tier_at_retirement": "LEGEND-ELECT",
                "contracts_served": 3,
                "hall_id": "hall-001",
                "keepsake": "engraved_pocket_watch",
            }
        )
        veteran = copy.deepcopy(person)
        veteran.update(
            {
                "retired_era_id": "ww1",
                "retired_side": "british_commonwealth",
                "retired_cycle": 1,
                "mode": "veteran",
                "pension_paid": 0,
                "legend_tier_at_retirement": "VETERAN",
                "contracts_served": 1,
            }
        )
        memorial = copy.deepcopy(person)
        memorial.update(
            {
                "killed_contract_id": "c2",
                "killed_mission_id": "m2",
                "killed_era_id": "ww1",
                "killed_side": "german_empire",
                "killed_hard": True,
                "contracts_served": 2,
                "legend_elect": False,
                "legend_tier_at_death": "VETERAN",
                "kit_lost": True,
                "killed_cycle": 2,
            }
        )
        profile["company"]["hall_of_fame"] = [hall]
        profile["company"]["veterans"] = [veteran]
        profile["company"]["memorial"] = [memorial]
        assert validate_company_profile(profile) is True
        for collection, field in (
            ("hall_of_fame", "keepsake"),
            ("hall_of_fame", "pension_paid"),
            ("veterans", "mode"),
            ("memorial", "killed_hard"),
            ("memorial", "legend_elect"),
            ("memorial", "kit_lost"),
        ):
            bad = copy.deepcopy(profile)
            target = bad["company"][collection][0]
            if field in ("pension_paid",):
                target.pop(field)
            elif field == "keepsake":
                target.pop(field)
            else:
                target[field] = "not-valid"
            assert validate_company_profile(bad) is False, (collection, field)

    def test_fresh_company_profile_rejects_invalid_roster(self):
        with pytest.raises(CompanySchemaError):
            fresh_company_profile(1, roster=[{"uuid": "bad"}])

    def test_combination_and_fresh_generator_branches(self):
        assert save_mod._combinations(("a", "b"), 0) == [()]
        gens = save_mod._combinations(("a", "b"), 2)
        assert len(gens) == 1
        # Exercise notice-tier branches and mod chance branches of the standalone fresh generator.
        for tier in ("contractor", "specialist", "renowned"):
            for seed in range(6):
                rng = save_mod._CompanyFreshRng(seed + 1)
                person = save_mod._cf_person(
                    rng, tier, "line", set(), set(), set()
                )
                assert person["recruit_tier"] == tier
        # Name/duplicate and nickname suffix paths by exhausting pools.
        rng = save_mod._CompanyFreshRng(7)
        names = set()
        uuids = set()
        nicks = set()
        for _ in range(3):
            save_mod._cf_person(rng, "volunteer", "line", names, uuids, nicks)
        assert len(names) == 3

    def test_data_version_and_patron_edge_cases(self):
        assert save_mod.is_below_company_v4({"schema": "janus-company-v1", "version": "4"}) is False
        assert save_mod.is_below_company_v4({"profile": {"version": 3}, "version": 3}) is True
        assert save_mod.is_below_company_v4(None) is False
        profile = _profile()
        profile["company"]["legacy"]["benevolent_fund"] = True
        assert company_patron_tier(profile) == "None"
        assert company_patron_tier({"legacy": {"benevolent_fund": 250}}) == "Grand Benefactor"
        assert company_patron_tier({"legacy": {"benevolent_fund": 25}}) == "Well-Wisher"
        assert company_patron_tier({"legacy": {"benevolent_fund": 50}}) == "Patron"
        assert company_patron_tier({"legacy": {"benevolent_fund": 100}}) == "Benefactor"
        assert company_patron_tier({}) == "None"


class TestCompanyV4SaveEdges:
    def test_recover_without_backups_returns_none(self, tmp_path):
        assert recover_company_from_backup(tmp_path) is None

    def test_save_over_corrupt_existing_rotates_backup_and_succeeds(self, tmp_path):
        (tmp_path / "save.json").write_text("{broken", encoding="utf-8")
        profile = _profile()
        save_company_profile(profile, tmp_path)
        assert len(list(tmp_path.glob("save.bak.*"))) == 1
        assert json.loads((tmp_path / "save.json").read_text(encoding="utf-8")) == profile

    def test_unserializable_valid_profile_cleans_temp_and_raises(self, tmp_path):
        profile = _profile()
        profile["company"]["settings"] = {"bad": object()}
        with pytest.raises(SaveError):
            save_company_profile(profile, tmp_path)
        assert not (tmp_path / "save.tmp").exists()
