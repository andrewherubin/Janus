"""Unit tests - recruitment, company ledger/settlement, deeds/Legends and helpers."""

from __future__ import annotations

import copy
from types import SimpleNamespace

import pytest

from core import combat
from core import company as company_rules
from core import contracts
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
    advance_cycle,
    append_ledger_entry,
    apply_field_mod,
    buy_legacy_fixture,
    company_era_bucket_empty,
    company_from_v4_profile,
    company_to_v4_profile,
    donate_to_fund,
    ensure_free_floor,
    find_candidate,
    find_merc,
    found_company,
    ledger_append,
    patron_tier,
    patron_tier_id,
    retire_merc,
    roster_capacity,
    settle_contract,
    treat_wound,
)
from core.deeds import (
    DEEDS,
    DeedDef,
    derive_deeds,
    distinct_deed_ids,
    is_legend_eligible,
    keepsake_for,
    legend_checklist,
    legend_pension,
    legend_tier,
    notable_deed_ids,
    veteran_pension,
)
from core.mercenary import DeedEntry, KitRecipe, Mercenary, Record
from core.recruitment import (
    SplitMix64,
    TierDef,
    advance_cycle as rec_advance_cycle,
    default_deeds_catalog,
    default_identity_catalog,
    default_rules_catalog,
    default_traits_catalog,
    ensure_free_floor as rec_ensure_free_floor,
    generate_candidate,
    hire_candidate,
    post_notice,
    roll_intake,
    seed_for,
    supported_patterns_for,
    tier_defs,
)

BRITISH = "british_commonwealth"
GERMAN = "german_empire"


def _contract(
    *,
    contract_id: str = "c1",
    mission_id: str = "ww1_over_the_top",
    hard: bool = False,
    kind: str = "assault",
    era_id: str = "ww1",
    side: str = BRITISH,
    label: str = "Over the Top",
) -> dict:
    return {
        "id": contract_id,
        "mission_id": mission_id,
        "label": label,
        "era_id": era_id,
        "side": side,
        "hard": hard,
        "kind": kind,
    }


class TestRecruitmentGeneration:
    def test_found_company_fresh_state_and_determinism(self):
        company = found_company(1916)
        assert company.seed == 1916
        assert company.active_era_id == "ww1"
        assert company.ledger.funds == 120
        assert len(company.roster) == 1
        founder = company.roster[0]
        assert founder.recruit_tier == "founder"
        assert founder.kit.pattern_id == "line"
        assert founder.kit.tier == "issue"
        assert len(founder.traits) == 2
        assert len(company.intake.candidates) == 3
        assert all(c.recruit_tier == "volunteer" for c in company.intake.candidates)
        assert len({c.kit.pattern_id for c in company.intake.candidates}) == 3
        assert len({c.uuid for c in company.intake.candidates}) == 3
        assert len({c.name for c in company.intake.candidates}) == 3
        again = found_company(1916)
        assert company.to_dict() == again.to_dict()
        assert company.id == "company-" + f"{seed_for('company', 'ww1', 1916):016x}"
        other = found_company(1917)
        assert other.to_dict()["roster"][0]["uuid"] != founder.uuid

    def test_found_company_custom_id_manifest_and_callable_hook(self):
        patterns = ["line", "medic", "signaller"]
        company = found_company(
            7,
            company_id="custom-id",
            kit_manifest={"supported_patterns": patterns},
        )
        assert company.id == "custom-id"
        assert all(p.kit.pattern_id in patterns for p in company.intake.candidates)
        manifest = {"supported_patterns": patterns}
        hook = lambda era_id: manifest
        company2 = found_company(7, kit_manifest=hook)
        company_dict = company.to_dict()
        company_dict["id"] = company2.id
        assert company2.to_dict() == company_dict
        company3 = found_company(7, supported_patterns=patterns)
        assert company3.to_dict() == company_dict

    def test_supported_patterns_resolution_errors(self):
        assert supported_patterns_for("ww1") == list(recruitment_rules.DEFAULT_WW1_SUPPORTED_PATTERNS)
        assert "shield_anchor" in supported_patterns_for("other_era", None, None)
        assert supported_patterns_for(
            "ww1", {"pattern_bindings": {"line": {}, "medic": {}}}
        ) == ["line", "medic"]
        assert supported_patterns_for("ww1", lambda: ["line"]) == ["line"]
        assert supported_patterns_for(
            "ww1", supported_patterns=["line", "line", "medic"]
        ) == ["line", "medic"]
        with pytest.raises(ValueError):
            supported_patterns_for("ww1", {"supported_patterns": ["laser"]})
        with pytest.raises(ValueError):
            supported_patterns_for("ww1", {"supported_patterns": []})

    def test_tier_defs_properties_and_serialization(self):
        rules = default_rules_catalog()
        defs = tier_defs(rules)
        assert set(defs) == set(recruitment_rules.NOTICE_TIERS) | {"founder", "volunteer"}
        renowned = defs["renowned"]
        assert isinstance(renowned, TierDef)
        assert renowned.cost == 140
        assert renowned.mod_chance == pytest.approx(1.0)
        assert renowned.guaranteed_mod is True
        assert renowned.mild_flaws_only is True
        assert renowned.fixed_pattern is None
        assert defs["founder"].fixed_pattern == "line"
        assert TierDef.from_dict("x", renowned.to_dict()).label == "Renowned"
        custom = TierDef.from_dict(
            "y",
            {
                "label": "Y",
                "cost": 1,
                "candidates": 2,
                "positives": 1,
                "flaws_min": 1,
                "flaws_max": 2,
                "mild_flaws_only": False,
                "mod_chance_percent": 50,
                "guaranteed_mods": 0,
                "kit_tier_odds_percent": {"issue": 50, "veteran": 50, "signature": 0},
                "pattern_choice": False,
                "fixed_pattern": "line",
                "description": "d",
                "obtained": "o",
            },
        )
        assert custom.pattern_choice is False
        assert custom.description == "d"

    def test_tier_sweep_budgets_traits_mods_and_tiers(self):
        rules = default_rules_catalog()
        traits = default_traits_catalog()
        traits_lookup = traits["traits"]
        defs = tier_defs(rules)
        patterns = list(recruitment_rules.DEFAULT_WW1_SUPPORTED_PATTERNS)
        seen_kit_tiers = {tier: set() for tier in defs}
        seen_mods = {tier: set() for tier in defs}
        seen_flaws = set()
        for tier_id, tier in defs.items():
            for index in range(30):
                seed = seed_for("sweep", tier_id, index)
                rng = SplitMix64(seed)
                pattern = "line" if tier.fixed_pattern else None
                candidate = generate_candidate(
                    rng,
                    "ww1",
                    tier_id,
                    used_names=[],
                    used_uuids=[],
                    pattern_id=pattern,
                )
                positives = [
                    trait_id
                    for trait_id in candidate.traits
                    if traits_lookup[trait_id]["kind"] == "positive"
                ]
                flaws = [
                    trait_id
                    for trait_id in candidate.traits
                    if traits_lookup[trait_id]["kind"] == "flaw"
                ]
                assert len(positives) == tier.positives
                assert tier.flaws_min <= len(flaws) <= tier.flaws_max
                assert len(set(candidate.traits)) == len(candidate.traits)
                assert len(candidate.traits) <= 3
                assert candidate.kit.pattern_id in patterns
                if tier.mild_flaws_only:
                    assert all(traits_lookup[flaw]["mild"] for flaw in flaws)
                if tier.fixed_pattern:
                    assert candidate.kit.pattern_id == tier.fixed_pattern
                domains: set[str] = set()
                for trait_id in candidate.traits:
                    trait_domains = set(merc_rules.trait_domains(trait_id, traits))
                    assert not (trait_domains & domains)
                    domains |= trait_domains
                if tier.guaranteed_mods:
                    assert len(candidate.kit.mods) == 1
                elif tier.mod_chance_percent == 0:
                    assert candidate.kit.mods == []
                seen_kit_tiers[tier_id].add(candidate.kit.tier)
                seen_mods[tier_id].add(len(candidate.kit.mods))
                seen_flaws.add(len(flaws))
                candidate.validate(trait_catalog=traits)
        assert "veteran" in seen_kit_tiers["volunteer"]
        assert len(seen_mods["volunteer"]) == 1
        assert seen_mods["contractor"] == {0, 1}
        assert seen_mods["specialist"] == {0, 1}
        assert seen_mods["renowned"] == {1}
        assert seen_flaws == {1, 2}

    def test_generate_candidate_accepts_int_seed_and_all_tier_options(self):
        candidate = generate_candidate(
            1234,
            "ww1",
            "volunteer",
            used_names=["Ada Ashby"],
            used_uuids=["merc-0000000000000001"],
            used_nicknames=["Dusty"],
            supported_patterns=["line", "medic", "signaller"],
        )
        assert candidate.kit.pattern_id in {"line", "medic", "signaller"}
        assert candidate.name != "Ada Ashby"
        assert candidate.nickname != "Dusty"

    def test_generate_candidate_error_paths(self):
        with pytest.raises(ValueError):
            generate_candidate("bad-rng", "ww1", "volunteer")  # type: ignore[arg-type]
        with pytest.raises(ValueError):
            generate_candidate(1, "ww1", "legend")
        with pytest.raises(ValueError):
            generate_candidate(1, "ww1", "founder", pattern_id="medic")
        with pytest.raises(ValueError):
            generate_candidate(
                1,
                "ww1",
                "contractor",
                pattern_id="line",
                pattern_choice="medic",
            )
        with pytest.raises(ValueError):
            generate_candidate(1, "ww1", "volunteer", pattern_id="phantom")
        with pytest.raises(ValueError):
            generate_candidate(1, "ww1", "contractor", pattern_id="line", supported_patterns=[])
        with pytest.raises(ValueError):
            generate_candidate(
                1,
                "ww1",
                "volunteer",
                identity_catalog={"origins": {}, "first_names": ["A"], "last_names": ["B"], "nicknames": ["N"], "look": {}},
            )
        with pytest.raises(ValueError):
            generate_candidate(
                1,
                "ww1",
                "volunteer",
                identity_catalog={
                    "origins": {"o": {"label": "O", "background": "B"}},
                    "first_names": [],
                    "last_names": [],
                    "nicknames": [],
                    "look": {},
                },
            )

    def test_generate_candidate_catalog_edge_cases(self):
        identity = default_identity_catalog()
        traits = default_traits_catalog()
        rules = default_rules_catalog()
        # Insufficient flaws for a custom tier.
        bad_rules = copy.deepcopy(rules)
        bad_rules["recruitment"]["tiers"]["renowned"]["flaws_min"] = 5
        bad_rules["recruitment"]["tiers"]["renowned"]["flaws_max"] = 5
        with pytest.raises(ValueError):
            generate_candidate(
                5,
                "ww1",
                "renowned",
                rules_catalog=bad_rules,
                traits_catalog=traits,
                pattern_id="line",
            )
        # Insufficient disjoint trait combinations.
        overlapping = {
            "schema": "janus-company-traits-v1",
            "traits": {
                "steady_nerves": {
                    "kind": "positive",
                    "mild": False,
                    "label": "A",
                    "summary": "A",
                    "capability_modifiers": {"aid": 110},
                    "capability_grants": {},
                },
                "keen_eye": {
                    "kind": "positive",
                    "mild": False,
                    "label": "B",
                    "summary": "B",
                    "capability_modifiers": {"aid": 110},
                    "capability_grants": {},
                },
                "short_sighted": {
                    "kind": "flaw",
                    "mild": True,
                    "label": "C",
                    "summary": "C",
                    "capability_modifiers": {"aid": 90},
                    "capability_grants": {},
                },
            },
        }
        with pytest.raises(ValueError):
            generate_candidate(
                5,
                "ww1",
                "specialist",
                rules_catalog=rules,
                traits_catalog=overlapping,
                identity_catalog=identity,
                pattern_id="line",
            )

    def test_unique_name_nickname_and_uuid_fallbacks(self):
        class FixedRng:
            def __init__(self, value=0):
                self.value = value

            def choice(self, seq):
                return seq[self.value % len(seq)]

            def next_u64(self):
                return self.value

            def below(self, n):
                return self.value % n

        identity = {
            "first_names": ["Ada"],
            "last_names": ["Ashby"],
            "nicknames": ["Dusty"],
            "origins": {"o": {"label": "O", "background": "B"}},
            "look": {
                "skin_tones": ["fair"],
                "ages": ["young"],
                "builds": ["lean"],
                "facial_hair": ["clean"],
            },
        }
        assert recruitment_rules._unique_name(
            FixedRng(), identity, {"Ada Ashby"}
        ) == "Ada Ashby 2"
        assert recruitment_rules._unique_name(
            FixedRng(), identity, {"Ada Ashby", "Ada Ashby 2"}
        ) == "Ada Ashby 3"
        assert recruitment_rules._unique_nickname(
            FixedRng(), identity, {"Dusty"}
        ) == "Dusty-2"
        assert recruitment_rules._unique_nickname(
            FixedRng(), identity, {"Dusty", "Dusty-2"}
        ) == "Dusty-3"
        with pytest.raises(ValueError):
            recruitment_rules._unique_uuid(FixedRng(), {"merc-0000000000000000"})
        with pytest.raises(ValueError):
            recruitment_rules._unique_name(
                FixedRng(), {"first_names": [], "last_names": []}, set()
            )
        with pytest.raises(ValueError):
            recruitment_rules._unique_nickname(FixedRng(), {"nicknames": []}, set())
        assert recruitment_rules._unique_uuid(FixedRng(1), set()) == "merc-0000000000000001"

    def test_splitmix_helpers(self):
        rng = SplitMix64(1916)
        first = rng.next_u64()
        assert 0 <= first <= recruitment_rules.MASK64
        assert 0.0 <= rng.random() < 1.0
        assert rng.choice(["a"]) == "a"
        assert rng.randrange(3) in (0, 1, 2)
        assert 0 <= rng.below(5) < 5
        with pytest.raises(ValueError):
            rng.below(0)
        with pytest.raises(ValueError):
            rng.below(True)  # type: ignore[arg-type]
        with pytest.raises(ValueError):
            rng.choice([])
        items = [1, 2, 3, 4]
        rng.shuffle(items)
        assert sorted(items) == [1, 2, 3, 4]
        assert seed_for("a", 1) == seed_for("a", 1)
        assert seed_for("a", 1) != seed_for("a", 2)


class TestNoticesHiringCycle:
    def test_post_notice_guards_and_state(self):
        company = found_company(42)
        assert post_notice(company, "volunteer") is False
        assert post_notice(company, "renowned", "line") is False  # 140 > 120
        assert company.ledger.funds == 120
        assert company.notice.used is False
        assert post_notice(company, "contractor", "not_a_pattern") is False
        assert post_notice(company, "contractor") is True
        assert company.ledger.funds == 80
        assert company.notice.used is True
        assert company.notice.cycle == 0
        assert company.notice.tier == "contractor"
        assert company.notice.cost == 40
        assert company.notice.pattern_choice == "line"
        assert len(company.notice.candidates) == 2
        assert company.notice.candidates[0].kit.pattern_id == "line"
        assert company.notice.candidates[0].kit.pattern_id != company.notice.candidates[1].kit.pattern_id
        assert company.ledger.entries[-1]["kind"] == "recruitment_notice"
        assert company.ledger.entries[-1]["amount"] == -40
        assert post_notice(company, "contractor", "line") is False
        assert company.ledger.funds == 80

    def test_post_notice_rejects_full_roster_and_existing_candidates(self):
        company = found_company(42)
        while len(company.roster) < 3:
            assert hire_candidate(company, "intake", 0) is not None
        assert post_notice(company, "contractor", "line") is False
        company.notice.used = False
        company.notice.candidates = [company.roster[0]]
        assert post_notice(company, "contractor", "line") is False

    def test_post_notice_stale_notice_cycle_guard(self):
        company = found_company(42)
        company.notice.cycle = 5
        company.notice.used = False
        company.notice.tier = "contractor"
        assert post_notice(company, "contractor", "line") is True

    def test_hire_candidate_sources_and_guards(self):
        company = found_company(42)
        with pytest.raises(ValueError):
            hire_candidate(company, "bogus", 0)
        assert hire_candidate(company, "intake", -1) is None
        assert hire_candidate(company, "intake", 99) is None
        assert hire_candidate(company, "intake", True) is None  # type: ignore[arg-type]
        hired = hire_candidate(company, "intake", 0)
        assert hired is not None
        assert company.roster[1] == hired
        assert len(company.intake.candidates) == 2
        assert post_notice(company, "contractor", "medic") is True
        notice_first = hire_candidate(company, "notice", 0)
        assert notice_first is not None
        assert len(company.roster) == 3
        assert len(company.notice.candidates) == 1
        assert hire_candidate(company, "notice", 0) is None
        assert hire_candidate(company, "intake", 0) is None
        assert find_candidate(company, notice_first.uuid) is None
        assert find_candidate(company, company.intake.candidates[0].uuid) is company.intake.candidates[0]
        company2 = found_company(43)
        assert post_notice(company2, "contractor", "medic") is True
        n1 = hire_candidate(company2, "notice", 0)
        n2 = hire_candidate(company2, "notice", 0)
        assert n1 is not None and n2 is not None
        assert company2.notice.candidates == []
        assert len(company2.roster) == 3

    def test_roll_intake_idempotent_and_validation(self):
        company = found_company(42)
        before = [c.to_dict() for c in company.intake.candidates]
        again = roll_intake(company)
        assert [c.to_dict() for c in again] == before
        with pytest.raises(ValueError):
            roll_intake(company, supported_patterns=["line", "medic"], count=3)
        with pytest.raises(ValueError):
            roll_intake(
                company,
                identity_catalog={"origins": {}, "first_names": [], "last_names": [], "nicknames": [], "look": {}},
                count=1,
            )

    def test_advance_cycle_resets_notice_and_intake(self):
        company = found_company(42)
        assert post_notice(company, "contractor", "line") is True
        company.intake.nonce = 3
        old_uuids = [c.uuid for c in company.intake.candidates]
        rolled = advance_cycle(company)
        assert company.cycle == 1
        assert company.notice.used is False
        assert company.notice.cycle == 1
        assert company.notice.tier is None
        assert company.notice.cost == 0
        assert company.notice.pattern_choice is None
        assert company.notice.candidates == []
        assert company.intake.nonce == 0
        assert company.intake.cycle == 1
        assert [c.uuid for c in rolled] == [c.uuid for c in company.intake.candidates]
        assert [c.uuid for c in rolled] != old_uuids

    def test_ensure_free_floor_paths(self):
        company = found_company(42)
        assert ensure_free_floor(company) is False
        company.roster = []
        company.intake.candidates = []
        company.ledger.funds = 0
        assert ensure_free_floor(company) is True
        assert len(company.intake.candidates) == 3
        entry = company.ledger.entries[-1]
        assert entry["kind"] == "emergency_volunteer_intake"
        assert entry["amount"] == 0
        assert entry["ledger_before"] == 0
        assert entry["ledger_after"] == 0
        assert entry["candidates"] == [c.uuid for c in company.intake.candidates]
        assert ensure_free_floor(company) is False
        company.intake.nonce = 4
        company.intake.candidates = []
        assert ensure_free_floor(company) is True
        assert company.intake.nonce == 5


class TestSettlement:
    def test_clean_standard_extraction_with_optional_and_mod_offer(self):
        company = found_company(1916)
        founder = company.roster[0]
        result = settle_contract(
            company,
            _contract(),
            founder.uuid,
            {
                "extracted": True,
                "objectives_completed": True,
                "optional_complete": True,
                "downed": False,
            },
            ["wire_under_fire"],
        )
        assert result["status"] == "extracted"
        assert result["fee"] == 120
        assert result["optional_bonus"] == 30
        assert result["payout"] == 150
        assert result["ledger_before"] == 120
        assert result["ledger_after"] == 270
        assert company.ledger.funds == 270
        assert company.fees_earned == 150
        assert result["deeds_earned"] == [
            "took_strongpoint",
            "bombed_dugout",
            "recovered_orders",
            "wire_under_fire",
        ]
        assert result["wounded_after"] is False
        assert result["kit_lost"] is False
        assert len(result["field_mod_offer"]) == 2
        assert founder.kit.wear == 1
        assert founder.record.contracts == 1
        assert founder.record.extracted == 1
        assert founder.record.optional_objectives == 1
        assert founder.record.last_contract_id == "c1"
        assert company.cycle == 1
        assert len(company.intake.candidates) == 3
        assert result["draft_uuid"] == company.intake.candidates[0].uuid
        assert find_merc(company, founder.uuid) is founder
        assert company.ledger.entries[-1]["kind"] == "contract_extracted"

    def test_objectives_incomplete_and_not_extracted_and_abort(self):
        company = found_company(1916)
        founder = company.roster[0]
        result = settle_contract(
            company,
            _contract(contract_id="c_inc"),
            founder.uuid,
            {"extracted": True, "objectives_completed": False, "optional_complete": True},
        )
        assert result["status"] == "extracted"
        assert result["fee"] == 0
        assert result["payout"] == 0
        assert founder.record.contracts == 1
        assert founder.record.extracted == 0
        assert founder.record.optional_objectives == 1
        assert founder.kit.wear == 1
        assert founder.record.downed == 0
        result2 = settle_contract(
            company,
            _contract(contract_id="c_no"),
            founder.uuid,
            "withdrawn",
        )
        assert result2["status"] == "not_extracted"
        assert result2["payout"] == 0
        assert founder.record.contracts == 1  # unchanged
        assert company.ledger.funds == 120
        assert company.ledger.entries[-1]["kind"] == "contract_not_extracted"

    def test_hard_fee_wounded_scar_and_clean_clears_wound(self):
        company = found_company(1916)
        founder = company.roster[0]
        hard_contract = _contract(contract_id="hard", hard=True, kind="defense", mission_id="ww1_stand_to")
        result = settle_contract(
            company,
            hard_contract,
            founder.uuid,
            {"extracted": True, "objectives_completed": True, "downed": True},
        )
        assert result["fee"] == 180
        assert result["optional_bonus"] == 0
        assert founder.wounded is True
        assert founder.record.downed == 1
        assert len(founder.scars) == 1
        assert result["deeds_earned"] == [
            "held_the_line",
            "hard_extraction",
            "brought_home",
        ]
        clean = settle_contract(
            company,
            _contract(contract_id="clean", kind="defense", mission_id="ww1_stand_to"),
            founder.uuid,
            {"extracted": True, "objectives_completed": True, "downed": False},
        )
        assert founder.wounded is False
        assert founder.record.downed == 1
        assert len(founder.scars) == 1
        assert clean["scars_added"] == []

    def test_field_mod_offer_choice_and_limits(self):
        company = found_company(1916)
        founder = company.roster[0]
        expected_offer = company_rules._field_mod_offer(company, founder, "hard")
        assert len(expected_offer) == 2
        result = settle_contract(
            company,
            _contract(contract_id="hard", hard=True),
            founder.uuid,
            {
                "extracted": True,
                "objectives_completed": True,
                "optional_complete": False,
                "downed": False,
                "field_mod_choice": "sight"
                if "sight" in expected_offer
                else "not_offered",
            },
        )
        assert result["field_mod_offer"] == expected_offer
        if "sight" in expected_offer:
            assert result["field_mod_applied"] == "sight"
        else:
            assert result["field_mod_applied"] == ""
        company2 = found_company(1917)
        founder2 = company2.roster[0]
        offer2 = company_rules._field_mod_offer(company2, founder2, "hard2")
        second = settle_contract(
            company2,
            _contract(contract_id="hard2", hard=True),
            founder2.uuid,
            {
                "extracted": True,
                "objectives_completed": True,
                "optional_complete": False,
                "field_mod_choice": offer2[0],
            },
        )
        assert second["field_mod_applied"] == offer2[0]
        assert founder2.kit.mods == [offer2[0]]
        founder.kit.mods = ["sight", "grip"]
        third = settle_contract(
            company,
            _contract(contract_id="hard3", hard=True),
            founder.uuid,
            {"extracted": True, "objectives_completed": True},
        )
        assert third["field_mod_offer"] == []
        assert apply_field_mod(company, founder.uuid, "sight") is False
        assert apply_field_mod(company, founder.uuid, "unknown") is False
        assert apply_field_mod(company, "missing", "sight") is False

    def test_killed_gratuity_memorial_and_no_deeds(self):
        company = found_company(7)
        founder = company.roster[0]
        founder.kit.mods = ["sight"]
        company.ledger.funds = 5
        result = settle_contract(
            company,
            _contract(contract_id="death", hard=True, kind="assault"),
            founder.uuid,
            {
                "killed": True,
                "objectives_completed": True,
                "optional_complete": True,
            },
            ["wire_under_fire"],
        )
        assert result["status"] == "killed"
        assert result["fee"] == 0
        assert result["gratuity"] == 5
        assert result["ledger_after"] == 0
        assert result["deeds_earned"] == []
        assert result["kit_lost"] is True
        assert result["mods_lost"] == ["sight"]
        assert result["memorial"]["killed_contract_id"] == "death"
        assert result["memorial"]["contracts_served"] == 1
        assert result["memorial"]["legend_elect"] is False
        assert result["memorial"]["legend_tier_at_death"] == "NONE"
        assert find_merc(company, founder.uuid) is None
        assert len(company.memorial) == 1
        assert company.roster == []
        assert company.ledger.funds == 0
        assert len(company.intake.candidates) == 3

    def test_killed_with_zero_funds_and_legend_elect_flag(self):
        company = found_company(7)
        founder = company.roster[0]
        founder.record.extracted = 3
        founder.record.contracts = 3
        for deed_id in ("took_strongpoint", "bombed_dugout", "hard_extraction"):
            founder.deeds.append(
                DeedEntry(deed_id, "old", "m", "ww1", BRITISH, True)
            )
        company.ledger.funds = 0
        result = settle_contract(
            company,
            _contract(contract_id="death"),
            founder.uuid,
            {"killed": True},
        )
        assert result["gratuity"] == 0
        assert result["memorial"]["legend_elect"] is True
        assert result["memorial"]["legend_tier_at_death"] == "LEGEND-ELECT"
        assert result["ledger_after"] == 0

    def test_settle_contract_outcome_formats_errors_and_object_contracts(self):
        company = found_company(11)
        founder = company.roster[0]
        contract_obj = SimpleNamespace(
            contract_id="obj-c",
            mission_id="obj-m",
            label="Obj Mission",
            era_id="ww1",
            side=GERMAN,
            is_hard=True,
            kind="defense",
            no_lane_breach=True,
            all_waves_repelled=True,
        )
        result = settle_contract(
            company,
            contract_obj,
            founder.uuid,
            {
                "status": "extracted",
                "objectives_completed": True,
                "downed": False,
            },
            ["repelled_the_wave", "no_breach", "all_waves_repelled"],
        )
        assert result["status"] == "extracted"
        assert result["fee"] == 180
        assert "flawless_hold" in result["deeds_earned"]
        assert result["contract_id"] == "obj-c"
        assert result["mission_id"] == "obj-m"

        company2 = found_company(12)
        merc = company2.roster[0]
        assert settle_contract(company2, {"id": "m"}, merc.uuid, {"objectives_completed": False, "extracted": False})["status"] == "not_extracted"
        assert settle_contract(company2, {"id": "m"}, merc.uuid, "killed")["status"] == "killed"
        with pytest.raises(ValueError):
            settle_contract(company2, {"id": "m"}, "missing", "extracted")
        with pytest.raises(ValueError):
            settle_contract(company2, {"id": "m"}, company2.roster[0].uuid if company2.roster else merc.uuid, {"killed": True, "extracted": True})
        with pytest.raises(ValueError):
            settle_contract(company2, {"id": "m"}, merc.uuid, 42)
        with pytest.raises(ValueError):
            settle_contract(company2, {"id": "m"}, merc.uuid, "nonsense")
        # contract mapping with no ids uses empty strings gracefully
        company3 = found_company(13)
        res = settle_contract(company3, {}, company3.roster[0].uuid, "extracted")
        assert res["status"] == "extracted"


class TestTreatmentRetirementAndLegacy:
    def test_treat_wound_clamped_and_guards(self):
        company = found_company(1)
        founder = company.roster[0]
        assert treat_wound(company, founder.uuid) is False
        assert treat_wound(company, "missing") is False
        founder.wounded = True
        company.ledger.funds = 7
        assert treat_wound(company, founder.uuid) is True
        assert founder.wounded is False
        assert company.ledger.funds == 0
        entry = company.ledger.entries[-1]
        assert entry["kind"] == "wound_treatment"
        assert entry["amount"] == -7
        founder.wounded = True
        company.ledger.funds = 0
        assert treat_wound(company, founder.uuid) is True
        assert company.ledger.entries[-1]["amount"] == 0

    def test_veteran_retirement_and_blocked_deployed(self):
        company = found_company(1)
        founder = company.roster[0]
        assert retire_merc(company, "missing")["reason"] == "not_in_roster"
        company.deployed_uuid = founder.uuid
        blocked = retire_merc(company, founder.uuid)
        assert blocked == {"ok": False, "reason": "deployed"}
        company.deployed_uuid = None
        assert retire_merc(company, founder.uuid, deployed=True)["reason"] == "deployed"
        assert retire_merc(company, founder.uuid, deployed_uuid=founder.uuid)["reason"] == "deployed"
        result = retire_merc(company, founder.uuid, side=GERMAN, era_id="ww1")
        assert result["ok"] is True
        assert result["mode"] == "veteran"
        assert result["pension"] == 0
        assert len(company.veterans) == 1
        assert company.hall_of_fame == []
        assert company.veterans[0]["retired_side"] == GERMAN
        assert company.veterans[0]["retired_era_id"] == "ww1"
        assert find_merc(company, founder.uuid) is None
        assert company.ledger.funds == 120
        assert company.ledger.entries[-1]["kind"] == "veteran_pension"
        assert company.veterans[0]["kit"]["pattern_id"] == "line"

    def test_veteran_pension_formula_cap_and_legend_retirement(self):
        company = found_company(2)
        founder = company.roster[0]
        founder.record.extracted = 2
        founder.record.hard_extracted = 1
        founder.record.contracts = 2
        before = company.ledger.funds
        retired = retire_merc(company, founder.uuid)
        assert retired["pension"] == 20
        assert company.ledger.funds == before + 20
        assert company.pension_total_paid == 20
        assert company.veterans[0]["pension_paid"] == 20

        company2 = found_company(3)
        merc = company2.roster[0]
        merc.record.extracted = 4
        merc.record.hard_extracted = 4
        merc.record.contracts = 4
        for deed_id in ("took_strongpoint", "bombed_dugout", "hard_extraction"):
            merc.deeds.append(DeedEntry(deed_id, "c", "m", "ww1", BRITISH, True))
        assert retire_merc(company2, merc.uuid, as_legend=True, deployed=True)["ok"] is False
        result = retire_merc(company2, merc.uuid, as_legend=True)
        assert result["ok"] is True
        assert result["mode"] == "legend"
        assert result["pension"] == min(150, 40 + 15 * 4 + 10 * 4 + 5 * 3)
        assert result["hall"]["hall_id"] == "hall-001"
        assert result["hall"]["keepsake"] in deeds_rules.KEEPSAKES
        assert result["hall"]["retired_side"] == BRITISH
        assert result["hall"]["mode"] == "legend"
        assert len(company2.hall_of_fame) == 1
        assert company2.veterans == []
        assert find_merc(company2, merc.uuid) is None
        assert company2.ledger.entries[-1]["kind"] == "legend_pension"
        assert company2.pension_total_paid == result["pension"]

    def test_legend_retirement_rejected_when_not_eligible_and_hall_sequential(self):
        company = found_company(4)
        merc = company.roster[0]
        assert retire_merc(company, merc.uuid, as_legend=True) == {
            "ok": False,
            "reason": "not_legend_eligible",
        }
        merc.record.extracted = 3
        merc.record.contracts = 3
        for deed_id in ("took_strongpoint", "bombed_dugout", "hard_extraction"):
            merc.deeds.append(DeedEntry(deed_id, "c", "m", "ww1", BRITISH, False))
        first = retire_merc(company, merc.uuid, as_legend=True)
        assert first["ok"] is True
        second_candidate = hire_candidate(company, "intake", 0)
        assert second_candidate is not None
        second_candidate.record.extracted = 3
        second_candidate.record.contracts = 3
        for deed_id in ("took_strongpoint", "bombed_dugout", "hard_extraction"):
            second_candidate.deeds.append(DeedEntry(deed_id, "c", "m", "ww1", BRITISH, True))
        second = retire_merc(company, second_candidate.uuid, as_legend=True)
        assert second["hall"]["hall_id"] == "hall-002"
        assert second["hall"]["keepsake"] in deeds_rules.KEEPSAKES

    def test_retire_last_merc_triggers_free_floor_only_when_intake_empty(self):
        company = found_company(5)
        founder = company.roster[0]
        company.intake.candidates = []
        result = retire_merc(company, founder.uuid)
        assert result["roster_count"] == 0
        assert len(company.intake.candidates) == 3

    def test_churn_does_not_profit_and_pensions_bounded_by_fees(self):
        company = found_company(6)
        starting = company.ledger.funds
        for _ in range(20):
            if not company.roster:
                ensure_free_floor(company)
                if not company.roster and company.intake.candidates:
                    hire_candidate(company, "intake", 0)
            if not company.roster:
                break
            merc = company.roster[0]
            retire_merc(company, merc.uuid)
            if company.intake.nonce > 20:
                break
        assert company.ledger.funds <= starting
        assert company.pension_total_paid == 0

        campaign = found_company(8)
        founder = campaign.roster[0]
        for _ in range(4):
            settle_contract(
                campaign,
                _contract(hard=True),
                founder.uuid,
                {"extracted": True, "objectives_completed": True},
            )
        founder.record.extracted = 4
        founder.record.hard_extracted = 4
        for deed_id in ("took_strongpoint", "bombed_dugout", "hard_extraction"):
            founder.deeds.append(DeedEntry(deed_id, "c", "m", "ww1", BRITISH, True))
        assert retire_merc(campaign, founder.uuid, as_legend=True)["ok"] is True
        assert campaign.pension_total_paid <= campaign.fees_earned

    def test_legacy_fund_patron_tiers_and_fixtures(self):
        company = found_company(9)
        company.ledger.funds = 1000
        assert patron_tier(company) == "None"
        assert patron_tier_id(company) == "none"
        for amount in (25, 25, 50, 100):
            assert donate_to_fund(company, amount) is True
        assert company.legacy.benevolent_fund == 200
        assert patron_tier(company) == "Benefactor"
        assert patron_tier_id(company) == "benefactor"
        assert donate_to_fund(company, 50) is True
        assert patron_tier(company) == "Grand Benefactor"
        assert donate_to_fund(company, 10) is False
        assert donate_to_fund(company, 0) is False
        assert donate_to_fund(company, -25) is False
        assert donate_to_fund(company, 10000) is False
        company.legacy.benevolent_fund = 25
        assert patron_tier(company) == "Well-Wisher"
        assert patron_tier_id(company) == "well_wisher"
        company.legacy.benevolent_fund = 50
        assert patron_tier(company) == "Patron"
        assert patron_tier_id(company) == "patron"

        rich = found_company(10)
        rich.ledger.funds = 500
        assert buy_legacy_fixture(rich, "oak_cabinet") is True
        assert buy_legacy_fixture(rich, "oak_cabinet") is False
        assert buy_legacy_fixture(rich, "regimental_silver") is True
        assert buy_legacy_fixture(rich, "trench_map_table") is True
        assert buy_legacy_fixture(rich, "unknown") is False
        assert rich.ledger.funds == 320
        assert rich.legacy.fixtures == ["oak_cabinet", "regimental_silver", "trench_map_table"]
        assert rich.ledger.entries[-1]["kind"] == "legacy_fixture"
        poor = found_company(11)
        poor.ledger.funds = 0
        assert buy_legacy_fixture(poor, "oak_cabinet") is False


class TestCompanyAndLedgerHelpers:
    def test_company_mapping_access_and_serialization_roundtrip(self):
        company = found_company(21)
        assert company["seed"] == 21
        assert company.get("seed") == 21
        assert company.get("missing", "fallback") == "fallback"
        with pytest.raises(KeyError):
            _ = company["missing"]
        assert company.funds == 120
        payload = company.to_dict()
        restored = Company.from_dict(
            {**payload, "active_era_id": "ww1"}
        )
        assert restored.to_dict() == payload
        assert restored.active_era_id == "ww1"
        profile = company_to_v4_profile(company)
        assert profile["version"] == 4
        assert profile["schema"] == "janus-company-v1"
        assert profile["active_era_id"] == "ww1"
        assert "ww1" in profile["eras"]
        with_other = company_to_v4_profile(company, active_era_id="other", eras={"ww1": company_era_bucket_empty()})
        assert "other" in with_other["eras"]
        assert company_from_v4_profile(profile).to_dict() == payload
        assert roster_capacity(company) == 3
        assert roster_capacity(company, default_rules_catalog()) == 3

    def test_state_containers_from_dict_and_mapping_access(self):
        ledger = Ledger.from_dict({"funds": -5, "entries": ["bad", {"a": 1}]})
        assert ledger.funds == 0
        assert ledger.entries == [{"a": 1}]
        assert ledger["funds"] == 0
        assert ledger.get("funds") == 0
        assert Ledger.from_dict("bad").funds == 0
        intake = IntakeState.from_dict(
            {
                "cycle": 2,
                "nonce": 3,
                "era_id": "ww1",
                "candidates": [
                    {
                        **_valid_person_dict("merc-00000000000000aa"),
                    }
                ],
            }
        )
        assert intake.cycle == 2 and intake.nonce == 3
        assert isinstance(intake.candidates[0], Mercenary)
        assert intake["cycle"] == 2
        assert intake.get("nonce") == 3
        assert IntakeState.from_dict("bad").era_id == "ww1"
        notice = NoticeState.from_dict(
            {
                "cycle": 1,
                "used": True,
                "tier": "contractor",
                "cost": 40,
                "pattern_choice": "line",
                "candidates": [],
            }
        )
        assert notice.used and notice.tier == "contractor"
        assert notice["tier"] == "contractor"
        assert NoticeState.from_dict("bad").used is False
        legacy = LegacyState.from_dict({"fixtures": ["oak_cabinet"], "benevolent_fund": 25})
        assert legacy.fixtures == ["oak_cabinet"]
        assert legacy["benevolent_fund"] == 25
        assert LegacyState.from_dict({"benevolent_fund": True}).benevolent_fund == 0
        assert JournalState.from_dict({"entries": [{"x": 1}, "bad"]}).entries == [{"x": 1}]
        assert JournalState.from_dict("bad").entries == []
        assert DiscoveryState.from_dict({"entries": ["a"]}).entries == ["a"]
        assert DiscoveryState.from_dict("bad").entries == []
        assert LegacyState().get("fixtures") == []
        assert JournalState()["entries"] == []
        assert DiscoveryState()["entries"] == []
        assert NoticeState()["used"] is False
        assert IntakeState()["cycle"] == 0

    def test_ledger_append_helpers(self):
        company = found_company(22)
        entry = ledger_append(company, "custom", -20, note="test")
        assert entry["amount"] == -20
        assert company.ledger.funds == 100
        assert company.ledger.entries[-1]["note"] == "test"
        clamped = ledger_append(company, "custom_overdraw", -500)
        assert clamped["amount"] == -100
        assert company.ledger.funds == 0
        manual = append_ledger_entry(company, {"kind": "manual", "amount": 0})
        assert manual["ledger_before"] == 0
        assert manual["ledger_after"] == 0


def _valid_person_dict(uuid: str) -> dict:
    return {
        "uuid": uuid,
        "name": "Ada Falk",
        "nickname": "Dusty",
        "origin": {
            "era_id": "ww1",
            "origin_id": "glasgow_dockworker",
            "label": "Glasgow Dockworker",
            "background": "Clyde docks.",
        },
        "look": {"skin_tone": "fair", "age": "young", "build": "lean", "facial_hair": "clean"},
        "recruit_tier": "volunteer",
        "traits": ["steady_nerves", "short_sighted"],
        "kit": {"pattern_id": "line", "tier": "issue", "mods": [], "wear": 0},
        "wounded": False,
        "deeds": [],
        "scars": [],
        "record": Record().to_dict(),
    }


class TestDeedsModule:
    def test_deed_def_and_catalog_helpers(self):
        assert DEEDS["took_strongpoint"].id == "took_strongpoint"
        assert DEEDS["took_strongpoint"].to_dict()["label"] == "Took the Strongpoint"
        custom = {
            "deeds": {
                "took_strongpoint": {
                    "label": "Custom",
                    "description": "Desc",
                    "notable": False,
                    "solo": True,
                    "coop_only": False,
                }
            }
        }
        merc = SimpleNamespace(
            uuid="merc-1",
            record=SimpleNamespace(
                extracted=1, hard_extracted=0, contracts=1, hard_contracts=0,
                downed=0, optional_objectives=0,
            ),
            deeds=[DeedEntry("took_strongpoint", "c", "m", "ww1", BRITISH, False)],
        )
        assert derive_deeds(["strongpoint_captured"], None, deed_catalog=custom) == [
            "took_strongpoint"
        ]
        assert notable_deed_ids(merc) == []
        assert distinct_deed_ids(merc) == ["took_strongpoint"]

    def test_derive_deeds_all_paths_and_edges(self):
        # Each of the 13 deeds is derivable.
        assert derive_deeds(
            ["wire_under_fire", "saved_ally", "no_one_left_behind"],
            None,
            objectives_completed=True,
            extracted=True,
            optional_complete=True,
            hard=True,
            mission_kind="assault",
            player_count=2,
        ) == [
            "took_strongpoint",
            "bombed_dugout",
            "recovered_orders",
            "hard_extraction",
            "wire_under_fire",
            "no_one_left_behind",
            "saved_ally",
        ]
        assert derive_deeds(
            ["repelled_the_wave", "stopped_the_patrol", "no_breach", "all_waves_repelled"],
            None,
            objectives_completed=True,
            extracted=True,
            optional_complete=True,
            hard=True,
            downed=False,
            mission_kind="defense",
            player_count=1,
        ) == [
            "held_the_line",
            "reported_lanes",
            "repelled_the_wave",
            "stopped_the_patrol",
            "flawless_hold",
            "hard_extraction",
        ]
        assert derive_deeds(
            [],
            None,
            objectives_completed=True,
            extracted=True,
            optional_complete=False,
            downed=True,
            hard=False,
            mission_kind="assault",
            player_count=1,
        ) == ["took_strongpoint", "bombed_dugout", "brought_home"]
        assert derive_deeds([], None, extracted=False) == []
        assert derive_deeds([], None, killed=True) == []
        assert derive_deeds(
            ["brought_home"],
            None,
            objectives_completed=False,
            extracted=True,
            downed=True,
        ) == ["brought_home"]
        # Custom bindings string and list; unknown deed ignored; solo gating.
        assert derive_deeds(
            ["custom_a", "custom_b", "saved_ally"],
            {"custom_a": "took_strongpoint", "custom_b": ["held_the_line", "unknown"], "saved_ally": ["saved_ally"]},
            objectives_completed=True,
            extracted=True,
            player_count=1,
        ) == ["took_strongpoint", "held_the_line"]
        # Outcome mapping input and extra event kwargs.
        structured = {
            "extracted": True,
            "objectives_completed": True,
            "optional_complete": True,
            "mission_kind": "assault",
            "hard": False,
            "downed": False,
            "events": ["wire_under_fire"],
            "player_count": 1,
        }
        assert "recovered_orders" in derive_deeds(structured)
        assert "wire_under_fire" in derive_deeds(structured)
        assert derive_deeds(None, None, saved_ally=True, player_count=2) == ["saved_ally"]
        # Outcome default with event list.
        assert derive_deeds({"events": ["wire_under_fire"]}, None) == ["wire_under_fire"]
        # Outcome mapping no events key.
        assert derive_deeds({"extracted": True, "mission_kind": "assault"}, None) == [
            "took_strongpoint",
            "bombed_dugout",
        ]

    def test_legend_tiers_pensions_checklists_and_keepsakes(self):
        def merc(extracted, hard, deed_ids, uuid="merc-1"):
            return SimpleNamespace(
                uuid=uuid,
                record=SimpleNamespace(
                    extracted=extracted,
                    hard_extracted=hard,
                    contracts=max(extracted, 1),
                    hard_contracts=hard,
                    downed=0,
                    optional_objectives=0,
                ),
                deeds=[DeedEntry(d, "c", "m", "ww1", BRITISH, False) for d in deed_ids],
            )

        fresh = merc(0, 0, [])
        assert legend_tier(fresh) == "NONE"
        assert is_legend_eligible(fresh) is False
        assert veteran_pension(fresh) == 0
        assert legend_pension(fresh) == 0
        checklist = legend_checklist(fresh)
        assert checklist["complete"] is False
        assert checklist["next"] == "3 more extraction(s)"
        veteran = merc(1, 0, [])
        assert legend_tier(veteran) == "VETERAN"
        assert veteran_pension(veteran) == 0
        assert legend_checklist(veteran)["next"] == "2 more extraction(s)"
        remarkable = merc(2, 0, ["took_strongpoint", "bombed_dugout"])
        assert legend_tier(remarkable) == "REMARKABLE"
        assert legend_checklist(remarkable)["next"] == "1 more extraction(s)"
        two_exp_few_deeds = merc(2, 0, ["took_strongpoint"])
        assert legend_tier(two_exp_few_deeds) == "VETERAN"
        assert legend_checklist(two_exp_few_deeds)["next"] == "1 more extraction(s)"
        three_exp_one_deed = merc(3, 0, ["took_strongpoint"])
        assert legend_checklist(three_exp_one_deed)["next"] == "2 more distinct deed(s)"
        missing_notable = merc(3, 0, ["took_strongpoint", "bombed_dugout", "held_the_line"])
        assert legend_tier(missing_notable) == "REMARKABLE"
        assert legend_checklist(missing_notable)["next"] == "1 more notable deed(s)"
        elect = merc(3, 2, ["took_strongpoint", "bombed_dugout", "hard_extraction"])
        assert legend_tier(elect) == "LEGEND-ELECT"
        assert is_legend_eligible(elect) is True
        assert veteran_pension(elect) == 40
        assert legend_pension(elect) == 120
        assert legend_checklist(elect)["next"] == ""
        capped = merc(50, 50, list(DEEDS.keys()))
        assert veteran_pension(capped) == 40
        assert legend_pension(capped) == 150
        custom_rules = {
            "deeds": {
                "legend_min_extractions": 1,
                "legend_min_distinct_deeds": 1,
                "legend_min_notable_deeds": 1,
                "remarkable_min_extractions": 1,
                "remarkable_min_distinct_deeds": 1,
                "veteran_min_extractions": 1,
            },
            "pensions": {
                "veteran": {"cap": 10, "per_extra_after_first": 2, "per_hard_extraction": 3},
                "legend": {
                    "base": 5,
                    "per_extraction": 1,
                    "per_hard_extraction": 2,
                    "per_distinct_deed": 3,
                    "cap": 20,
                },
            },
        }
        assert legend_tier(merc(1, 0, ["hard_extraction"]), custom_rules) == "LEGEND-ELECT"
        assert legend_pension(merc(1, 0, ["hard_extraction"]), custom_rules) == 9
        assert veteran_pension(merc(2, 1, []), custom_rules) == 5

        assert keepsake_for(elect, 1916) in deeds_rules.KEEPSAKES
        assert keepsake_for("merc-1", 1916) == keepsake_for(elect, 1916)
        assert keepsake_for(elect, 1916, ["only"]) == "only"
        assert keepsake_for(elect, SimpleNamespace(seed=1916)) == keepsake_for(elect, 1916)
        with pytest.raises(ValueError):
            keepsake_for(elect, 1, [])

    def test_derive_deeds_catalog_edge_cases(self):
        assert derive_deeds(
            ["strongpoint_captured"], {}, deed_catalog={}
        ) == ["took_strongpoint"]
        assert derive_deeds(
            ["saved_ally"], {}, player_count=1, deed_catalog={"deeds": {}}
        ) == []


class TestContractsCombatIdentityAdditive:
    def test_contract_terms_and_helpers(self):
        assert contracts.risk_for_contract(False) == "standard"
        assert contracts.risk_for_contract(True) == "hard"
        assert contracts.fee_for_contract(False) == 120
        assert contracts.fee_for_contract(True) == 180
        rules = default_rules_catalog()
        assert contracts.fee_for_contract(True, rules) == 180
        assert contracts.optional_bonus_for_outcome(True, True, True) == 30
        assert contracts.optional_bonus_for_outcome(True, False, True) == 0
        assert contracts.optional_bonus_for_outcome(True, True, False) == 0
        assert contracts.optional_bonus_for_outcome(True, True, True, rules) == 30
        assert contracts.hard_modifiers_for_contract(False) == []
        assert contracts.hard_modifiers_for_contract(True, rules) == rules["hard_modifiers"]
        assert contracts.hard_modifiers_for_contract(True) == list(contracts.DEFAULT_HARD_MODIFIERS)
        assert "no preliminary barrage" in contracts.intel_for_contract(True)
        assert contracts.intel_for_contract(False) == contracts.STANDARD_INTEL_TEXT
        assert contracts.intel_for_contract(False, "custom intel") == "custom intel"
        option = contracts.ContractOption(
            id="c1",
            mission_id="m1",
            player_side=GERMAN,
            is_hard=True,
            optional_label="recover orders",
        )
        terms = option.visible_terms()
        assert terms["risk"] == "hard"
        assert terms["fee"] == 180
        assert terms["optional_bonus"] == 30
        assert terms["player_side"] == GERMAN
        assert terms["intel"]
        assert "difficulty_hidden" not in terms
        assert "reward_multiplier" not in terms
        mission = {
            "id": "m1",
            "era": "ww1",
            "kind": "assault",
            "intel": "Mission specific intel",
            "time_of_day": "dawn",
            "site_id": "juniper_pocket",
            "optional_label": "recover orders",
        }
        terms2 = contracts.contract_terms(option, mission, rules)
        assert terms2["intel"] == "Mission specific intel"
        assert terms2["era_time"] == "dawn"
        assert terms2["location"] == "juniper_pocket"
        option2 = contracts.generate_offering(1, era="ww1", count=2)[0]
        assert option2.risk in ("standard", "hard")
        assert option2.base_fee in (120, 180)
        assert option2.intel
        assert option2.hard_modifiers == (
            contracts.hard_modifiers_for_contract(option2.is_hard)
        )

    def test_capability_revive_helpers_use_effective_aid(self):
        assert combat.REVIVE_CHANNEL_STANDARD_S == 4.0
        assert combat.REVIVE_CHANNEL_TRAIT_S == 3.0
        assert combat.REVIVE_BLEEDOUT_SECONDS == 30.0
        assert combat.REVIVE_HEALTH_COST == 25
        assert combat.REVIVE_MAX_HEAL == 50
        assert combat.revive_channel_seconds() == 4.0
        assert combat.revive_channel_seconds(True) == 3.0
        assert combat.revive_channel_seconds({"has_stretcher_bearer": True}) == 3.0
        assert combat.revive_channel_seconds({"revive_channel_seconds": 2.5}) == 2.5
        assert combat.revive_channel_seconds({"has_stretcher_bearer": False}) == 4.0
        assert combat.revive_channel_seconds(None) == 4.0
        assert combat.can_revive_capabilities({"aid": 2.0}) is True
        assert combat.can_revive_capabilities({"aid": 4.2}) is True
        assert combat.can_revive_capabilities({"aid": 1.9}) is False
        assert combat.can_revive_capabilities({"aid": True}) is False
        assert combat.can_revive_capabilities(None) is False
        assert combat.can_revive_resolved({"effective_capabilities": {"aid": 2}}) is True
        assert combat.can_revive_resolved({"revive_capable": True}) is True
        assert combat.can_revive_resolved({"capabilities": {"aid": 3}}) is True
        assert combat.can_revive_resolved({"effective_capabilities": {"aid": 1}}) is False
        assert combat.can_revive_resolved({}) is False
        assert combat.can_revive_profile({"resolved_kit": {"effective_capabilities": {"aid": 3}}}) is True
        assert combat.can_revive_profile({"effective_capabilities": {"aid": 2}}) is True
        assert combat.can_revive_profile({"revive_capable": True}) is True
        assert combat.can_revive_profile({"effective_capabilities": {"aid": 1}}) is False
        assert combat.can_revive_profile({}) is False
        assert combat.can_revive_key("medic") is True
        assert combat.can_revive_key("line+stretcher_bearer") is True
        assert combat.can_revive_key("support") is True
        assert combat.can_revive_key("line") is False
        assert combat.can_revive_key("") is False
        timing = combat.revive_timing(True)
        assert timing["channel_seconds"] == 3.0
        assert timing["bleed_seconds"] == 30.0
        assert timing["allow_self_revive"] is False
        assert combat.revive_heal_amount(40, 100) == 50
        assert combat.revive_heal_amount(90, 100) == 10
        assert combat.revive_heal_amount(110, 100) == 0

    def test_identity_catalog_helpers(self):
        catalog = default_identity_catalog()
        assert catalog["schema"] == "janus-identity-v1"
        assert len(catalog["nicknames"]) >= 20
        assert "Nitro" not in catalog["nicknames"]
        pools = identity_rules.catalog_look_pools(catalog)
        assert set(pools) == {"skin_tone", "age", "build", "facial_hair"}
        assert identity_rules.catalog_nicknames(catalog) == tuple(catalog["nicknames"])
        assert identity_rules.catalog_nicknames({"callsigns": ["Dusty"]}) == ("Dusty",)
        rng = SplitMix64(seed_for("identity-test"))
        identity = identity_rules.generate_catalog_identity(
            rng,
            catalog,
            "ww1",
            used_names=["Ada Ashby"],
            used_nicknames=["Dusty"],
        )
        assert set(identity) == {"name", "nickname", "origin", "look"}
        assert identity["origin"]["era_id"] == "ww1"
        assert identity["origin"]["origin_id"] in catalog["origins"]
        assert identity["look"]["skin_tone"] in pools["skin_tone"]
        assert identity["name"] != "Ada Ashby"
        assert identity["nickname"] != "Dusty"
        fallback = identity_rules.fallback_identity_from_uuid("merc-1234", catalog)
        assert fallback == identity_rules.fallback_identity_from_uuid("merc-1234", catalog)
        assert identity_rules.select_catalog_name(
            SplitMix64(1), catalog, used_names=[f"{a} {b}" for a in catalog["first_names"] for b in catalog["last_names"]]
        ).endswith(" 2")
        assert identity_rules.select_catalog_nickname(
            SplitMix64(1), catalog, used_nicknames=[n for n in catalog["nicknames"]]
        ).endswith("-2")
        visual = identity_rules.side_visual_identity(catalog, BRITISH)
        assert visual["headgear"] == "Brodie Mk I with scrim net"
        with pytest.raises(ValueError):
            identity_rules.side_visual_identity(catalog, "unknown")
        with pytest.raises(ValueError):
            identity_rules.select_catalog_name(SplitMix64(1), {"first_names": [], "last_names": []})
        with pytest.raises(ValueError):
            identity_rules.select_catalog_nickname(SplitMix64(1), {"nicknames": []})
        with pytest.raises(ValueError):
            identity_rules.select_catalog_origin(SplitMix64(1), {"origins": {}})
        with pytest.raises(ValueError):
            identity_rules.select_catalog_origin(
                SplitMix64(1), {"origins": {"o": "bad"}}
            )
        with pytest.raises(ValueError):
            identity_rules.select_catalog_look(SplitMix64(1), {})
        with pytest.raises(TypeError):
            identity_rules._catalog_pick(object(), ("a",), "x")
