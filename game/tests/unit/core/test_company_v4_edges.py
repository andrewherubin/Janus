"""Unit tests - additional Phase 1A branch coverage for company/deeds/recruitment."""

from __future__ import annotations

import copy
from types import SimpleNamespace

import pytest

from core import company as company_rules
from core import deeds as deeds_rules
from core import identity as identity_rules
from core import mercenary as merc_rules
from core import recruitment as recruitment_rules
from core.company import (
    Company,
    DiscoveryState,
    IntakeState,
    JournalState,
    Ledger,
    LegacyState,
    NoticeState,
    apply_field_mod,
    found_company,
    settle_contract,
)
from core.deeds import DEEDS, DeedDef, derive_deeds, distinct_deeds, legend_checklist
from core.mercenary import DeedEntry, KitRecipe, Look, Mercenary, Origin, Record
from core.recruitment import (
    SplitMix64,
    default_identity_catalog,
    default_rules_catalog,
    default_traits_catalog,
    ensure_free_floor,
    generate_candidate,
    hire_candidate,
    post_notice,
    roll_intake,
    supported_patterns_for,
)

BRITISH = "british_commonwealth"


def _contract(**overrides):
    base = {
        "id": "c1",
        "mission_id": "m1",
        "label": "Mission",
        "era_id": "ww1",
        "side": BRITISH,
        "hard": False,
        "kind": "assault",
    }
    base.update(overrides)
    return base


def _person(uuid: str = "merc-0000000000000001") -> Mercenary:
    catalog = default_identity_catalog()
    origin_data = next(iter(catalog["origins"].items()))
    return Mercenary(
        uuid=uuid,
        name="Ada Falk",
        nickname="Dusty",
        origin=Origin(
            "ww1",
            origin_data[0],
            origin_data[1]["label"],
            origin_data[1]["background"],
        ),
        look=Look("fair", "young", "lean", "clean"),
        recruit_tier="volunteer",
        traits=["steady_nerves", "short_sighted"],
        kit=KitRecipe("line", "issue", [], 0),
    )


class TestCompanyStateHelpers:
    def test_state_get_methods_and_company_get(self):
        assert NoticeState().get("used") is False
        assert JournalState().get("entries") == []
        assert DiscoveryState().get("entries") == []
        assert LegacyState().get("fixtures") == []
        assert Ledger().get("funds") == 120
        assert IntakeState().get("cycle") == 0
        company = found_company(1)
        assert company.get("ledger") is company.ledger
        assert company.get("missing", "d") == "d"

    def test_found_company_missing_founder_tier(self):
        rules = copy.deepcopy(default_rules_catalog())
        del rules["recruitment"]["tiers"]["founder"]
        with pytest.raises(ValueError):
            found_company(1, rules_catalog=rules)

    def test_field_helper_mapping_and_object(self):
        assert company_rules._field({"a": 1}, ("a",), None) == 1
        assert company_rules._field({"a": None}, ("a",), 5) == 5
        assert company_rules._field(SimpleNamespace(a=2), ("a",), None) == 2
        assert company_rules._field(SimpleNamespace(a=None), ("a", "b"), 7) == 7

    def test_settle_outcome_and_error_branches(self):
        company = found_company(2)
        merc = company.roster[0]
        with pytest.raises(ValueError):
            settle_contract(company, _contract(), merc.uuid, "nonsense")
        with pytest.raises(ValueError):
            settle_contract(company, _contract(), merc.uuid, {"status": "nonsense"})
        with pytest.raises(ValueError):
            settle_contract(company, _contract(), merc.uuid, 42)
        with pytest.raises(ValueError):
            settle_contract(
                company, _contract(), merc.uuid, {"killed": True, "extracted": True}
            )
        # Outcome mapping with explicit events tuple/set and no status.
        result = settle_contract(
            company,
            _contract(),
            merc.uuid,
            {"events": ("wire_under_fire",), "optional_complete": True},
        )
        assert result["status"] == "extracted"
        assert "wire_under_fire" in result["deeds_earned"]
        company2 = found_company(3)
        merc2 = company2.roster[0]
        res2 = settle_contract(company2, _contract(), merc2.uuid, {})
        assert res2["status"] == "extracted"
        assert res2["fee"] == 120
        company3 = found_company(4)
        merc3 = company3.roster[0]
        company3.deployed_uuid = merc3.uuid
        res3 = settle_contract(company3, _contract(), merc3.uuid, "withdrawn")
        assert res3["status"] == "not_extracted"
        assert company3.deployed_uuid is None
        # Field mod applied via settlement.
        company4 = found_company(5)
        merc4 = company4.roster[0]
        offer = company_rules._field_mod_offer(company4, merc4, "c1")
        res4 = settle_contract(
            company4,
            _contract(hard=True),
            merc4.uuid,
            {"extracted": True, "objectives_completed": True, "field_mod_choice": offer[0]},
        )
        assert res4["field_mod_applied"] == offer[0]
        assert apply_field_mod(company4, merc4.uuid, offer[0]) is False
        merc5 = _person()
        merc5.kit.mods = ["sight", "grip"]
        assert company_rules._field_mod_offer(company4, merc5, "c") == []
        company5 = found_company(6)
        merc6 = company5.roster[0]
        merc6.kit.mods = ["sight", "grip"]
        res5 = settle_contract(
            company5,
            _contract(hard=True),
            merc6.uuid,
            {"extracted": True, "objectives_completed": True},
        )
        assert res5["field_mod_offer"] == []


class TestDeedCatalogEdges:
    def test_deeds_map_catalog_variants_and_helpers(self):
        custom = DeedDef("took_strongpoint", "L", "D", False, True, False)
        assert derive_deeds(
            ["strongpoint_captured"],
            None,
            deed_catalog={"took_strongpoint": custom, "bad": 3},
        ) == ["took_strongpoint"]
        # Non-mapping catalog falls back to default deeds.
        assert derive_deeds(
            ["strongpoint_captured"], None, deed_catalog=123
        ) == ["took_strongpoint"]
        merc = SimpleNamespace(
            uuid="merc-1",
            record=SimpleNamespace(
                extracted=1, hard_extracted=0, contracts=1, hard_contracts=0,
                downed=0, optional_objectives=0,
            ),
            deeds=[DeedEntry("took_strongpoint", "c", "m", "ww1", BRITISH, False)],
        )
        assert distinct_deeds(merc) == ["took_strongpoint"]
        checklist = legend_checklist(
            merc, deed_catalog={"deeds": {"took_strongpoint": custom.to_dict()}}
        )
        assert checklist["distinct_deeds"] == 1

    def test_event_extraction_variants_and_extra_events(self):
        assert derive_deeds("strongpoint_captured") == ["took_strongpoint"]
        assert derive_deeds({"events": {"wire_under_fire": True}}) == ["wire_under_fire"]
        assert derive_deeds(123) == []
        assert derive_deeds(None, None, player_count=0) == []
        assert derive_deeds({"player_count": 0, "mission_kind": "assault"}, None, player_count=0) == [
            "took_strongpoint",
            "bombed_dugout",
        ]
        assert derive_deeds(None, None, wire_under_fire=True) == ["wire_under_fire"]
        assert derive_deeds(None, None, wire_under_fire=False) == []
        assert derive_deeds(
            ["flawless_hold"], {}, hard=True, downed=False
        ) == ["hard_extraction", "flawless_hold"]
        assert derive_deeds(
            ["brought_home"], {}, objectives_completed=False, extracted=True, downed=True
        ) == ["brought_home"]
        assert derive_deeds(
            ["brought_home"],
            {"brought_home": "brought_home"},
            objectives_completed=False,
            extracted=True,
            downed=True,
        ) == ["brought_home"]
        assert derive_deeds(
            ["custom"],
            {"custom": ("took_strongpoint", "held_the_line")},
            objectives_completed=True,
            extracted=True,
        ) == ["took_strongpoint", "held_the_line"]
        # Mapping events active-false keys are dropped; non-string values ignored.
        assert derive_deeds({"events": {"wire_under_fire": False}}) == []
        assert derive_deeds(["wire_under_fire"]) == ["wire_under_fire"]
        assert derive_deeds({"events": [{"x": 1}, "wire_under_fire"]}) == ["wire_under_fire"]
        # Co-op deed skipped for solo, non-coop allowed.
        assert derive_deeds(["saved_ally"], {}, objectives_completed=True, extracted=True, player_count=1) == []
        assert derive_deeds(None, None, objectives_completed=True, extracted=True, player_count=1, optional_complete=False, mission_kind=None) == []

    def test_derive_structured_outcome_events_variants(self):
        # Outcome mapping uses facts["kind"] and no events key.
        assert derive_deeds({"kind": "defense", "optional_done": True}) == [
            "held_the_line",
            "reported_lanes",
        ]
        # No lane breach derived from no_breach event inside defense block.
        assert "flawless_hold" in derive_deeds(
            {"kind": "defense", "hard": True, "events": ["no_breach", "all_waves_repelled", "repelled_the_wave"]}
        )
        # solo tag false in custom catalog with player_count==1.
        custom = {"deeds": {"saved_ally": {"label": "S", "description": "D", "notable": True, "solo": False, "coop_only": False}}}
        assert derive_deeds(["saved_ally"], {}, objectives_completed=True, extracted=True, player_count=2, deed_catalog=custom) == ["saved_ally"]


class TestRecruitmentEdgeBranches:
    def test_supported_patterns_hook_variants(self):
        assert supported_patterns_for("ww1", lambda era: ["line"]) == ["line"]
        assert supported_patterns_for("ww1", {"pattern_bindings": {"medic": {}}}) == ["medic"]
        assert supported_patterns_for("other", None, ["line"]) == ["line"]

    def test_look_pool_fallback_and_company_record_helpers(self):
        pools = recruitment_rules._identity_look_pools(
            {"look": [], "skin_tones": ["fair"], "ages": ["young"], "builds": ["lean"], "facial_hair": ["clean"]}
        )
        assert pools["skin_tone"] == ["fair"]
        fake = SimpleNamespace(
            roster=[SimpleNamespace(name="", uuid=1, nickname=3)],
            hall_of_fame=[{"name": "Hall", "uuid": "u1", "callsign": "Old"}],
            veterans=[],
            memorial=[],
        )
        assert "Hall" in recruitment_rules.company_used_names(fake)
        assert "u1" in recruitment_rules.company_used_uuids(fake)
        assert "Old" in recruitment_rules.company_used_nicknames(fake)
        fake.intake = None
        fake.notice = None
        assert recruitment_rules._company_records(fake)
        # Mapping-based intake/notice states and ledger for portable helpers.
        class AttrDict(dict):
            def __getattr__(self, key):
                try:
                    return self[key]
                except KeyError as exc:
                    raise AttributeError(key) from exc

        company = AttrDict(
            seed=1916,
            active_era_id="ww1",
            cycle=0,
            roster=[],
            max_roster=3,
            ledger={"funds": 120, "entries": []},
            intake={"cycle": 0, "nonce": 0, "era_id": "ww1", "candidates": []},
            notice={
                "cycle": 0, "used": False, "tier": None, "cost": 0,
                "pattern_choice": None, "candidates": [],
            },
        )
        rolled = roll_intake(company)
        assert len(rolled) == 3
        assert post_notice(company, "contractor", "line") is True
        assert company["ledger"]["funds"] == 80
        company["roster"] = []
        company["intake"]["candidates"] = []
        company["ledger"]["funds"] = 0
        assert ensure_free_floor(company) is True
        assert company["ledger"]["entries"][-1]["kind"] == "emergency_volunteer_intake"

    def test_pick_traits_errors_and_bad_trait_shapes(self):
        rules = default_rules_catalog()
        traits = default_traits_catalog()
        bad = {
            "traits": {
                "a": {
                    "kind": "positive", "mild": False, "label": "A", "summary": "A",
                    "capability_modifiers": "bad", "capability_grants": {},
                }
            }
        }
        tier = recruitment_rules.TierDef.from_dict(
            "specialist",
            rules["recruitment"]["tiers"]["specialist"],
        )
        with pytest.raises(ValueError):
            recruitment_rules.pick_traits(SplitMix64(1), tier, rules, bad)
        with pytest.raises(ValueError):
            recruitment_rules.pick_traits(SplitMix64(1), tier, rules, {"traits": {}})
        assert recruitment_rules._declared_domains({"a": {"capability_modifiers": []}}, "a") == set()
        assert recruitment_rules.sorted_trait_ids({"traits": {"a": "bad", "b": {"kind": "flaw"}}}) == ["b"]

    def test_generate_candidate_identity_validation_and_default_fixed_pattern(self):
        with pytest.raises(ValueError):
            generate_candidate(1, "ww1", "volunteer", identity_catalog=[])  # type: ignore[arg-type]
        founder = generate_candidate(1, "ww1", "founder")
        assert founder.kit.pattern_id == "line"
        assert founder.kit.tier == "issue"
        # Missing fixed pattern? custom founder tier without fixed pattern chooses rng choice.
        rules = copy.deepcopy(default_rules_catalog())
        rules["recruitment"]["tiers"]["founder"]["fixed_pattern"] = None
        custom = generate_candidate(1, "ww1", "founder", rules_catalog=rules)
        assert custom.kit.pattern_id in recruitment_rules.DEFAULT_WW1_SUPPORTED_PATTERNS

    def test_roll_intake_missing_volunteer_tier_and_notice_fallbacks(self):
        company = found_company(1)
        rules = copy.deepcopy(default_rules_catalog())
        del rules["recruitment"]["tiers"]["volunteer"]
        with pytest.raises(ValueError):
            roll_intake(company, rules_catalog=rules)
        rules2 = copy.deepcopy(default_rules_catalog())
        rules2["recruitment"]["notice_tiers"] = ["contractor"]
        del rules2["recruitment"]["tiers"]["contractor"]
        template = copy.deepcopy(rules2)
        # tier_defs missing contractor but notice_tiers lists it => False path.
        assert post_notice(company, "contractor", "line", rules_catalog=template) is False
        # Notice stale same-cycle tier but used false path.
        company.notice.used = False
        company.notice.cycle = 0
        company.notice.tier = "contractor"
        assert post_notice(company, "contractor", "line") is False
        company.notice.tier = None
        company.notice.cycle = -1
        company.notice.candidates = [company.roster[0]]
        assert post_notice(company, "contractor", "line") is False
        company.notice.candidates = []
        # Pattern sequence not enough patterns for notice candidates count.
        assert post_notice(company, "contractor", "line", supported_patterns=["line"]) is False
        # Pattern choice on a notice tier that has pattern_choice false (custom founder-like notice tier).
        rules3 = copy.deepcopy(default_rules_catalog())
        rules3["recruitment"]["tiers"]["volunteer"]["cost"] = 40
        rules3["recruitment"]["notice_tiers"] = ["contractor"]
        rules3["recruitment"]["tiers"]["contractor"]["pattern_choice"] = False
        company2 = found_company(2)
        assert post_notice(company2, "contractor", "line", rules_catalog=rules3) is True

    def test_hiring_branches(self):
        company = found_company(1)
        assert hire_candidate(company, "intake", 5) is None
        company.notice.candidates = []
        assert hire_candidate(company, "notice", 0) is None


class TestMercenaryEdgesAndIdentityHelpers:
    def test_mercenary_validation_direct_object_branches(self):
        merc = _person()
        merc.name = ""
        with pytest.raises(merc_rules.MercenaryValidationError):
            merc.validate()
        merc = _person()
        merc.nickname = ""
        with pytest.raises(merc_rules.MercenaryValidationError):
            merc.validate()
        merc = _person()
        merc.traits = "bad"  # type: ignore[assignment]
        with pytest.raises(merc_rules.MercenaryValidationError):
            merc.validate()
        merc = _person()
        merc.traits = ["steady_nerves", "strong_back", "gentle_hands"]
        with pytest.raises(merc_rules.MercenaryValidationError):
            merc.validate(trait_catalog=default_traits_catalog())
        merc = _person()
        merc.wounded = "no"  # type: ignore[assignment]
        with pytest.raises(merc_rules.MercenaryValidationError):
            merc.validate()
        merc = _person()
        merc.deeds = "bad"  # type: ignore[assignment]
        with pytest.raises(merc_rules.MercenaryValidationError):
            merc.validate()
        merc = _person()
        merc.scars = "bad"  # type: ignore[assignment]
        with pytest.raises(merc_rules.MercenaryValidationError):
            merc.validate()
        merc = _person()
        merc.kit.wear = -1
        with pytest.raises(merc_rules.MercenaryValidationError):
            merc.validate()
        origin = Origin("", "o", "L", "B")
        with pytest.raises(merc_rules.MercenaryValidationError):
            origin.validate()
        look = Look("fair", "young", "lean", "clean")
        with pytest.raises(merc_rules.MercenaryValidationError):
            Look.from_dict({**look.to_dict(), "callsign": "Ghost"})
        # Deeds catalog passed directly without wrapper.
        merc = _person()
        merc.deeds.append(DeedEntry("took_strongpoint", "c", "m", "ww1", BRITISH, False))
        merc.validate(deeds_catalog={"took_strongpoint": {"label": "T"}})
        merc.validate(deeds_catalog=default_recruitment_deeds())
        with pytest.raises(merc_rules.MercenaryValidationError):
            merc.validate(deeds_catalog={"other": {}})

    def test_identity_catalog_helper_edges(self):
        catalog = default_identity_catalog()
        assert identity_rules.catalog_look_pools({"look": []})["skin_tone"] == ()
        below_rng = SimpleNamespace(below=lambda n: 1)
        assert identity_rules._catalog_pick(below_rng, ("a", "b"), "x") == "b"
        randi_rng = SimpleNamespace(randi_range=lambda a, b: b)
        assert identity_rules._catalog_pick(randi_rng, ("a", "b"), "x") == "b"
        long_used = [f"Ada Ashby {n}" for n in range(2, 30)]
        assert identity_rules.select_catalog_name(
            SimpleNamespace(randrange=lambda n: 0),
            catalog,
            used_names=["Ada Ashby"] + long_used,
            max_attempts=1,
        ) == "Ada Ashby 30"
        long_nick = [f"Dusty-{n}" for n in range(2, 30)]
        assert identity_rules.select_catalog_nickname(
            SimpleNamespace(randrange=lambda n: 0),
            catalog,
            used_nicknames=["Dusty"] + long_nick,
            max_attempts=1,
        ) == "Dusty-30"
        with pytest.raises(ValueError):
            identity_rules.side_visual_identity(
                {"visual_identity": {"british_commonwealth": "bad"}}, "british_commonwealth"
            )


def default_recruitment_deeds():
    return recruitment_rules.default_deeds_catalog()
