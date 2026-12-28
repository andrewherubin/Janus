"""Build or check shared Python/GDScript company/recruitment parity fixtures."""

from __future__ import annotations

import argparse
import copy
import json
import sys
from pathlib import Path
from typing import Any, Dict, List, Mapping

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "game" / "src"
if str(SRC) not in sys.path:
    sys.path.insert(0, str(SRC))

from core import company as company_rules  # noqa: E402
from core import deeds as deeds_rules  # noqa: E402
from core import recruitment as recruitment_rules  # noqa: E402
from core.mercenary import DeedEntry, Mercenary, Record  # noqa: E402

PARITY_DIR = ROOT / "game" / "tests" / "parity"
COMPANY_PATH = PARITY_DIR / "company_v4_cases.json"
RECRUITMENT_PATH = PARITY_DIR / "recruitment_legends_cases.json"
BRITISH = "british_commonwealth"
GERMAN = "german_empire"


def _round(value: float) -> float:
    rounded = round(float(value), 6)
    return 0.0 if rounded == 0.0 else rounded


def _company_snapshot(company: company_rules.Company) -> Dict[str, Any]:
    snapshot = company.to_dict()
    snapshot["active_era_id"] = company.active_era_id
    return snapshot


def _settle_summary(result: Mapping[str, Any]) -> Dict[str, Any]:
    return {
        "status": result["status"],
        "fee": result["fee"],
        "optional_bonus": result["optional_bonus"],
        "payout": result["payout"],
        "gratuity": result["gratuity"],
        "ledger_before": result["ledger_before"],
        "ledger_after": result["ledger_after"],
        "deeds_earned": list(result["deeds_earned"]),
        "wounded_after": result["wounded_after"],
        "became_legend_elect": result["became_legend_elect"],
        "field_mod_offer": list(result["field_mod_offer"]),
        "field_mod_applied": result["field_mod_applied"],
        "kit_lost": result["kit_lost"],
        "roster_count": result["roster_count"],
        "draft_uuid": result["draft_uuid"],
        "cycle": result["cycle"],
        "legend_tier_after": result["legend_tier_after"],
    }


def _retire_summary(result: Mapping[str, Any]) -> Dict[str, Any]:
    hall = result.get("hall")
    veteran = result.get("veteran")
    return {
        "ok": result.get("ok", False),
        "reason": result.get("reason"),
        "mode": result.get("mode"),
        "pension": result.get("pension", 0),
        "pension_paid": result.get("pension_paid", 0),
        "merc_uuid": result.get("merc_uuid"),
        "ledger_before": result.get("ledger_before"),
        "ledger_after": result.get("ledger_after"),
        "roster_count": result.get("roster_count"),
        "hall_id": hall.get("hall_id") if isinstance(hall, Mapping) else None,
        "keepsake": hall.get("keepsake") if isinstance(hall, Mapping) else None,
        "veteran_retired_cycle": (
            veteran.get("retired_cycle") if isinstance(veteran, Mapping) else None
        ),
    }


def _run_ops(company: company_rules.Company, ops: List[Dict[str, Any]]) -> List[Any]:
    results: List[Any] = []
    for op in ops:
        name = op["op"]
        if name == "settle_contract":
            result = company_rules.settle_contract(
                company,
                op["contract"],
                op["merc_uuid"],
                op.get("outcome"),
                op.get("deeds_events", []),
                **op.get("opts", {}),
            )
            results.append(_settle_summary(result))
        elif name == "treat_wound":
            results.append(
                company_rules.treat_wound(company, op["merc_uuid"])
            )
        elif name == "post_notice":
            results.append(
                recruitment_rules.post_notice(
                    company, op["tier"], op.get("pattern_choice")
                )
            )
        elif name == "hire_candidate":
            hired = recruitment_rules.hire_candidate(company, op["source"], op["index"])
            results.append(hired.uuid if hired is not None else None)
        elif name == "advance_cycle":
            candidates = company_rules.advance_cycle(company)
            results.append([merc.uuid for merc in candidates])
        elif name == "ensure_free_floor":
            results.append(company_rules.ensure_free_floor(company))
        elif name == "retire_merc":
            result = company_rules.retire_merc(
                company,
                op["merc_uuid"],
                as_legend=bool(op.get("as_legend", False)),
                **op.get("opts", {}),
            )
            results.append(_retire_summary(result))
        elif name == "donate_to_fund":
            results.append(company_rules.donate_to_fund(company, int(op["amount"])))
        elif name == "buy_legacy_fixture":
            results.append(company_rules.buy_legacy_fixture(company, op["fixture_id"]))
        elif name == "patron_tier":
            results.append(company_rules.patron_tier(company))
        elif name == "apply_field_mod":
            results.append(
                company_rules.apply_field_mod(company, op["merc_uuid"], op["mod_id"])
            )
        else:
            raise AssertionError(f"unknown op {name}")
    return results


def _scenario(
    name: str,
    seed: int,
    ops: List[Dict[str, Any]],
    *,
    era_id: str = "ww1",
) -> Dict[str, Any]:
    company = company_rules.found_company(seed, era_id)
    results = _run_ops(company, ops)
    return {
        "name": name,
        "seed": seed,
        "era_id": era_id,
        "ops": ops,
        "expected_results": results,
        "expected_company": _company_snapshot(company),
    }


def build_company_fixture() -> Dict[str, Any]:
    fresh_cases = []
    for seed in (1916, 7, 42):
        company = company_rules.found_company(seed, "ww1")
        fresh_cases.append(
            {
                "seed": seed,
                "era_id": "ww1",
                "expected_company": _company_snapshot(company),
            }
        )
    seed = 1916
    base = company_rules.found_company(seed, "ww1")
    founder_uuid = base.roster[0].uuid
    ops_one: List[Dict[str, Any]] = [
        {
            "op": "settle_contract",
            "contract": {
                "id": "c_assault_standard",
                "mission_id": "ww1_over_the_top",
                "label": "Over the Top",
                "era_id": "ww1",
                "side": BRITISH,
                "hard": False,
                "kind": "assault",
            },
            "merc_uuid": founder_uuid,
            "outcome": {
                "extracted": True,
                "objectives_completed": True,
                "optional_complete": True,
                "downed": True,
            },
            "deeds_events": ["wire_under_fire"],
        },
        {"op": "treat_wound", "merc_uuid": founder_uuid},
        {"op": "post_notice", "tier": "specialist", "pattern_choice": "line"},
        {"op": "hire_candidate", "source": "notice", "index": 0},
    ]
    after_notice = company_rules.found_company(seed, "ww1")
    _run_ops(after_notice, ops_one)
    specialist_uuid = after_notice.notice.candidates[0].uuid if False else None
    # Re-derive hired specialist uuid deterministically from replay state.
    hired = after_notice.roster[1]
    specialist_uuid = hired.uuid
    ops_one.extend(
        [
            {
                "op": "settle_contract",
                "contract": {
                    "id": "c_defense_hard",
                    "mission_id": "ww1_stand_to",
                    "label": "Stand-to",
                    "era_id": "ww1",
                    "side": GERMAN,
                    "hard": True,
                    "kind": "defense",
                },
                "merc_uuid": specialist_uuid,
                "outcome": {
                    "extracted": True,
                    "objectives_completed": True,
                    "optional_complete": True,
                    "downed": False,
                },
                "deeds_events": [
                    "no_breach",
                    "all_waves_repelled",
                    "repelled_the_wave",
                    "stopped_the_patrol",
                ],
            },
            {
                "op": "settle_contract",
                "contract": {
                    "id": "c_assault_hard",
                    "mission_id": "ww1_over_the_top",
                    "label": "Over the Top",
                    "era_id": "ww1",
                    "side": BRITISH,
                    "hard": True,
                    "kind": "assault",
                },
                "merc_uuid": founder_uuid,
                "outcome": {
                    "extracted": True,
                    "objectives_completed": True,
                    "optional_complete": True,
                    "downed": False,
                },
                "deeds_events": ["wire_under_fire"],
            },
            {
                "op": "settle_contract",
                "contract": {
                    "id": "c_defense_std",
                    "mission_id": "ww1_stand_to",
                    "label": "Stand-to",
                    "era_id": "ww1",
                    "side": BRITISH,
                    "hard": False,
                    "kind": "defense",
                },
                "merc_uuid": founder_uuid,
                "outcome": {
                    "extracted": True,
                    "objectives_completed": True,
                    "optional_complete": True,
                    "downed": False,
                },
                "deeds_events": ["repelled_the_wave", "stopped_the_patrol"],
            },
            {"op": "retire_merc", "merc_uuid": founder_uuid, "as_legend": True, "opts": {"deployed": True}},
            {"op": "retire_merc", "merc_uuid": founder_uuid, "as_legend": True},
            {"op": "apply_field_mod", "merc_uuid": specialist_uuid, "mod_id": "grip"},
            {"op": "donate_to_fund", "amount": 50},
            {"op": "patron_tier"},
            {"op": "buy_legacy_fixture", "fixture_id": "oak_cabinet"},
            {"op": "buy_legacy_fixture", "fixture_id": "oak_cabinet"},
        ]
    )
    scenarios = [_scenario("full_cycle_retirement_and_legacy", seed, ops_one)]

    death_company = company_rules.found_company(7, "ww1")
    founder_death = death_company.roster[0].uuid
    ops_death = [
        {
            "op": "settle_contract",
            "contract": {
                "id": "c_death",
                "mission_id": "ww1_over_the_top",
                "label": "Over the Top",
                "era_id": "ww1",
                "side": BRITISH,
                "hard": False,
                "kind": "assault",
            },
            "merc_uuid": founder_death,
            "outcome": {"killed": True, "extracted": False, "objectives_completed": False},
            "deeds_events": ["wire_under_fire"],
        },
        {"op": "hire_candidate", "source": "intake", "index": 0},
    ]
    _run_ops(company_rules.found_company(7, "ww1"), ops_death)
    # Add withdrawal and veteran retirement for the hired volunteer.
    tmp_company = company_rules.found_company(7, "ww1")
    tmp_company.ledger.funds = 10
    # Recompute death with funds 10? Keep canonical scenario separate below.
    death_tmp = company_rules.found_company(7, "ww1")
    _run_ops(death_tmp, ops_death[:1])
    hired_after_death = death_tmp.roster[0].uuid if death_tmp.roster else None
    if hired_after_death is None:
        ops_death = ops_death[:1] + [
            {"op": "hire_candidate", "source": "intake", "index": 0},
        ]
        hired_state = company_rules.found_company(7, "ww1")
        _run_ops(hired_state, ops_death[:1])
        # find hired uuid after state
        hired_temp = company_rules.found_company(7, "ww1")
        _run_ops(hired_temp, ops_death[:1])
        hired_uuid = hired_temp.intake.candidates[0].uuid if False else None
        candidate_uuid = hired_temp.intake.candidates[0].uuid
        ops_death = ops_death + [
            {
                "op": "settle_contract",
                "contract": {
                    "id": "c_withdraw",
                    "mission_id": "ww1_stand_to",
                    "label": "Stand-to",
                    "era_id": "ww1",
                    "side": BRITISH,
                    "hard": False,
                    "kind": "defense",
                },
                "merc_uuid": candidate_uuid,
                "outcome": {"extracted": False, "objectives_completed": False},
            },
            {"op": "retire_merc", "merc_uuid": candidate_uuid, "as_legend": False},
            {"op": "retire_merc", "merc_uuid": candidate_uuid, "as_legend": False},
        ]
    scenarios.append(_scenario("death_gratuity_floor_and_veteran_zero_pension", 7, ops_death))

    # Zero-funds death gratuity clamp scenario.
    zero_company = company_rules.found_company(99, "ww1")
    zero_uuid = zero_company.roster[0].uuid
    zero_ops = [
        {
            "op": "settle_contract",
            "contract": {
                "id": "c_killed_broke",
                "mission_id": "ww1_stand_to",
                "label": "Stand-to",
                "era_id": "ww1",
                "side": GERMAN,
                "hard": True,
                "kind": "defense",
            },
            "merc_uuid": zero_uuid,
            "outcome": {"killed": True, "optional_complete": False},
            "opts": {"hard": True},
        }
    ]
    zero_state = company_rules.found_company(99, "ww1")
    zero_state.ledger.funds = 0
    zero_results = _run_ops(zero_state, zero_ops)
    scenarios.append(
        {
            "name": "killed_with_zero_funds_clamps_gratuity",
            "seed": 99,
            "era_id": "ww1",
            "set_starting_funds": 0,
            "ops": zero_ops,
            "expected_results": zero_results,
            "expected_company": _company_snapshot(zero_state),
        }
    )

    # Notice guards, roster-full signing, emergency floor and hire.
    guard_state = company_rules.found_company(42, "ww1")
    guard_ops: List[Dict[str, Any]] = [
        {"op": "post_notice", "tier": "renowned", "pattern_choice": "line"},
        {"op": "post_notice", "tier": "contractor", "pattern_choice": "not_a_pattern"},
        {"op": "post_notice", "tier": "contractor", "pattern_choice": "line"},
        {"op": "post_notice", "tier": "specialist", "pattern_choice": "line"},
        {"op": "hire_candidate", "source": "notice", "index": 0},
    ]
    after_guard = company_rules.found_company(42, "ww1")
    _run_ops(after_guard, guard_ops)
    # Fill roster and check blocked signing/notice.
    guard_ops.append({"op": "hire_candidate", "source": "intake", "index": 0})
    guard_ops.append({"op": "hire_candidate", "source": "intake", "index": 0})
    guard_ops.append({"op": "post_notice", "tier": "contractor", "pattern_choice": "line"})
    scenarios.append(_scenario("notice_guards_and_roster_cap", 42, guard_ops))

    emergency_cases = []
    for seed_value, funds in ((1916, 120), (7, 0)):
        company = company_rules.found_company(seed_value, "ww1")
        company.roster = []
        company.intake.candidates = []
        company.ledger.funds = funds
        triggered = company_rules.ensure_free_floor(company)
        emergency_cases.append(
            {
                "seed": seed_value,
                "era_id": "ww1",
                "starting_funds": funds,
                "expected_triggered": triggered,
                "expected_company": _company_snapshot(company),
            }
        )

    return {
        "schema": "janus-company-v4-parity-v1",
        "fresh_company_cases": fresh_cases,
        "settlement_scenarios": scenarios,
        "emergency_floor_cases": emergency_cases,
    }


def _merc_dict_for_legend(
    uuid: str, extracted: int, hard_extracted: int, deed_ids: List[str]
) -> Dict[str, Any]:
    return {
        "uuid": uuid,
        "name": "Test Merc",
        "nickname": "Dusty",
        "record": {
            "contracts": max(extracted, 1),
            "hard_contracts": hard_extracted,
            "extracted": extracted,
            "hard_extracted": hard_extracted,
            "downed": 0,
            "optional_objectives": 0,
            "last_contract_id": None,
            "last_mission_id": None,
            "last_era_id": None,
            "last_side": None,
        },
        "deeds": [
            {
                "deed_id": deed_id,
                "contract_id": "c1",
                "mission_id": "m1",
                "era_id": "ww1",
                "side": BRITISH,
                "hard": False,
            }
            for deed_id in deed_ids
        ],
    }


def build_recruitment_fixture() -> Dict[str, Any]:
    rules = recruitment_rules.default_rules_catalog()
    seed_for_cases = []
    for parts in (
        ["intake", 1916, 0, 0, "ww1"],
        ["notice", 42, 1, "ww1", "specialist", "line"],
        ["keepsake", 1916, "merc-deadbeefcafebabe"],
        ["company", "ww1", 1916],
    ):
        seed_for_cases.append(
            {
                "parts": parts,
                "expected_hex": f"{recruitment_rules.seed_for(*parts):016x}",
            }
        )
    rng_cases = []
    for seed_value in (1, 1916, 424242):
        rng = recruitment_rules.SplitMix64(seed_value)
        next_values = [f"{rng.next_u64():016x}" for _ in range(3)]
        below_values = [rng.below(7), rng.below(100), rng.below(2)]
        random_value = _round(rng.random())
        shuffle_list = ["a", "b", "c", "d", "e"]
        rng.shuffle(shuffle_list)
        rng_cases.append(
            {
                "seed": seed_value,
                "expected_next_u64_hex": next_values,
                "expected_below": below_values,
                "expected_random": random_value,
                "expected_shuffle": shuffle_list,
            }
        )

    tier_cases = []
    tier_specs = (
        ("founder", 1, "line", 1),
        ("volunteer", 2, "", 1),
        ("volunteer", 3, "", 2),
        ("volunteer", 4, "", 3),
        ("contractor", 5, "marksman", 1),
        ("specialist", 6, "medic", 1),
        ("renowned", 7, "duelist", 1),
        ("renowned", 8, "signaller", 2),
    )
    for tier_id, seed_value, pattern_id, index in tier_specs:
        rng = recruitment_rules.SplitMix64(
            recruitment_rules.seed_for("tier-case", tier_id, seed_value)
        )
        candidate = recruitment_rules.generate_candidate(
            rng,
            "ww1",
            tier_id,
            used_names=[f"Used Name {index}"],
            used_uuids=[f"merc-{index:016x}"],
            pattern_id=pattern_id or None,
            used_nicknames=["Dusty"] if index % 2 == 0 else [],
        )
        tier_cases.append(
            {
                "name": f"{tier_id}_{seed_value}",
                "seed_for_parts": ["tier-case", tier_id, seed_value],
                "era_id": "ww1",
                "tier_id": tier_id,
                "pattern_id": pattern_id,
                "used_names": [f"Used Name {index}"],
                "used_uuids": [f"merc-{index:016x}"],
                "used_nicknames": ["Dusty"] if index % 2 == 0 else [],
                "expected": candidate.to_dict(),
            }
        )

    deed_cases = []
    deed_inputs = [
        (
            "assault_complete_optional",
            ["wire_under_fire"],
            {},
            {
                "objectives_completed": True,
                "extracted": True,
                "optional_complete": True,
                "downed": False,
                "hard": False,
                "mission_kind": "assault",
                "player_count": 1,
            },
        ),
        (
            "assault_hard_downed_solo",
            ["wire_under_fire", "saved_ally", "no_one_left_behind"],
            {},
            {
                "objectives_completed": True,
                "extracted": True,
                "optional_complete": False,
                "downed": True,
                "hard": True,
                "mission_kind": "assault",
                "player_count": 1,
            },
        ),
        (
            "defense_complete_optional_events",
            ["repelled_the_wave", "stopped_the_patrol"],
            {},
            {
                "objectives_completed": True,
                "extracted": True,
                "optional_complete": True,
                "downed": False,
                "hard": False,
                "mission_kind": "defense",
                "player_count": 1,
            },
        ),
        (
            "defense_hard_flawless_hold",
            ["repelled_the_wave", "no_breach", "all_waves_repelled"],
            {},
            {
                "objectives_completed": True,
                "extracted": True,
                "optional_complete": False,
                "downed": False,
                "hard": True,
                "mission_kind": "defense",
                "player_count": 1,
                "no_lane_breach": True,
                "all_waves_repelled": True,
            },
        ),
        (
            "coop_two_players_ally_deeds",
            ["saved_ally", "no_one_left_behind"],
            {},
            {
                "objectives_completed": True,
                "extracted": True,
                "optional_complete": False,
                "downed": False,
                "hard": False,
                "mission_kind": None,
                "player_count": 2,
            },
        ),
        (
            "downed_extracted_objectives_incomplete_brought_home",
            [],
            {},
            {
                "objectives_completed": False,
                "extracted": True,
                "optional_complete": False,
                "downed": True,
                "hard": False,
                "mission_kind": "assault",
                "player_count": 1,
            },
        ),
        (
            "killed_no_deeds",
            ["wire_under_fire"],
            {},
            {
                "objectives_completed": True,
                "extracted": False,
                "killed": True,
                "downed": True,
                "hard": True,
                "mission_kind": "assault",
                "player_count": 2,
            },
        ),
        (
            "withdrawn_no_deeds",
            ["saved_ally"],
            {},
            {
                "objectives_completed": False,
                "extracted": False,
                "downed": False,
                "hard": False,
                "mission_kind": "defense",
                "player_count": 1,
            },
        ),
        (
            "era_binding_custom_event",
            ["trench_raid_won"],
            {"trench_raid_won": "took_strongpoint"},
            {
                "objectives_completed": True,
                "extracted": True,
                "optional_complete": False,
                "downed": False,
                "hard": False,
                "mission_kind": None,
                "player_count": 1,
            },
        ),
    ]
    for name, events, bindings, opts in deed_inputs:
        expected = deeds_rules.derive_deeds(events, bindings, **opts)
        deed_cases.append(
            {
                "name": name,
                "outcome_events": events,
                "mission_bindings": bindings,
                "opts": opts,
                "expected_deeds": expected,
            }
        )
    structured_outcome = {
        "extracted": True,
        "objectives_completed": True,
        "optional_complete": True,
        "mission_kind": "assault",
        "events": ["wire_under_fire"],
    }
    deed_cases.append(
        {
            "name": "structured_outcome_mapping",
            "outcome_events": structured_outcome,
            "mission_bindings": {},
            "opts": {},
            "expected_deeds": deeds_rules.derive_deeds(structured_outcome, {}),
        }
    )

    legend_cases = []
    legend_inputs = [
        ("fresh", "merc-0000000000000001", 0, 0, [], 1916),
        (
            "veteran_one_extraction",
            "merc-0000000000000002",
            1,
            0,
            [],
            1916,
        ),
        (
            "remarkable_two_extractions_two_deeds",
            "merc-0000000000000003",
            2,
            1,
            ["took_strongpoint", "held_the_line"],
            1977,
        ),
        (
            "legend_elect_three_extractions_three_deeds_notable",
            "merc-0000000000000004",
            3,
            2,
            ["took_strongpoint", "hard_extraction", "held_the_line"],
            1916,
        ),
        (
            "not_legend_missing_notable_deed",
            "merc-0000000000000005",
            5,
            0,
            ["took_strongpoint", "bombed_dugout", "held_the_line"],
            1916,
        ),
        (
            "legend_pension_cap_and_veteran_cap",
            "merc-0000000000000006",
            20,
            20,
            list(deeds_rules.DEED_IDS),
            2001,
        ),
    ]
    from types import SimpleNamespace

    for name, uuid, extracted, hard_extracted, deed_ids, keep_seed in legend_inputs:
        merc_dict = _merc_dict_for_legend(uuid, extracted, hard_extracted, deed_ids)
        merc_obj = SimpleNamespace(
            uuid=uuid,
            record=SimpleNamespace(
                contracts=extracted,
                hard_contracts=hard_extracted,
                extracted=extracted,
                hard_extracted=hard_extracted,
                downed=0,
                optional_objectives=0,
            ),
            deeds=[
                DeedEntry(
                    deed_id=deed_id,
                    contract_id="c1",
                    mission_id="m1",
                    era_id="ww1",
                    side=BRITISH,
                    hard=False,
                )
                for deed_id in deed_ids
            ],
        )
        legend_cases.append(
            {
                "name": name,
                "merc": merc_dict,
                "keepsake_seed": keep_seed,
                "expected": {
                    "tier": deeds_rules.legend_tier(merc_obj),
                    "eligible": deeds_rules.is_legend_eligible(merc_obj),
                    "veteran_pension": deeds_rules.veteran_pension(merc_obj),
                    "legend_pension": deeds_rules.legend_pension(merc_obj),
                    "checklist": deeds_rules.legend_checklist(merc_obj),
                    "keepsake": deeds_rules.keepsake_for(merc_obj.uuid, keep_seed),
                },
            }
        )

    return {
        "schema": "janus-recruitment-legends-parity-v1",
        "seed_for_cases": seed_for_cases,
        "rng_cases": rng_cases,
        "tier_cases": tier_cases,
        "deed_cases": deed_cases,
        "legend_cases": legend_cases,
    }


def _dump(data: Any) -> str:
    return json.dumps(data, indent=2, sort_keys=True, ensure_ascii=False) + "\n"


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    outputs = {
        COMPANY_PATH: _dump(build_company_fixture()),
        RECRUITMENT_PATH: _dump(build_recruitment_fixture()),
    }
    if args.check:
        for path, expected in outputs.items():
            if not path.is_file():
                print(f"MISSING {path}")
                return 1
            actual = path.read_text(encoding="utf-8")
            if actual != expected:
                print(f"OUTDATED {path}")
                return 1
        print("PASS company parity fixtures current")
        return 0
    PARITY_DIR.mkdir(parents=True, exist_ok=True)
    for path, content in outputs.items():
        path.write_text(content, encoding="utf-8", newline="\n")
        print(f"WROTE {path}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
