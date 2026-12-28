"""Python-side parity fixture verification for Phase 1A company/recruitment rules."""

from __future__ import annotations

import json
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[4]
TOOLS = ROOT / "tools"
if str(TOOLS) not in sys.path:
    sys.path.insert(0, str(TOOLS))

import build_company_parity_fixtures as builder  # noqa: E402

PARITY = ROOT / "game" / "tests" / "parity"
COMPANY_FIXTURE = PARITY / "company_v4_cases.json"
RECRUITMENT_FIXTURE = PARITY / "recruitment_legends_cases.json"


def test_company_parity_fixture_builder_reports_current() -> None:
    completed = subprocess.run(
        [sys.executable, str(TOOLS / "build_company_parity_fixtures.py"), "--check"],
        capture_output=True,
        text=True,
        check=False,
    )
    assert completed.returncode == 0, completed.stdout + completed.stderr


def test_company_fixture_replays_python_reference() -> None:
    fixture = json.loads(COMPANY_FIXTURE.read_text(encoding="utf-8"))
    assert fixture["schema"] == "janus-company-v4-parity-v1"
    assert len(fixture["fresh_company_cases"]) >= 3
    assert len(fixture["settlement_scenarios"]) >= 4
    assert len(fixture["emergency_floor_cases"]) >= 2
    rebuilt = builder.build_company_fixture()
    assert fixture == json.loads(json.dumps(rebuilt))
    for scenario in fixture["settlement_scenarios"]:
        company = builder.company_rules.found_company(scenario["seed"], scenario["era_id"])
        if "set_starting_funds" in scenario:
            company.ledger.funds = scenario["set_starting_funds"]
        results = builder._run_ops(company, scenario["ops"])
        assert results == scenario["expected_results"]
        assert builder._company_snapshot(company) == scenario["expected_company"]


def test_recruitment_legends_fixture_replays_python_reference() -> None:
    fixture = json.loads(RECRUITMENT_FIXTURE.read_text(encoding="utf-8"))
    assert fixture["schema"] == "janus-recruitment-legends-parity-v1"
    assert len(fixture["rng_cases"]) >= 3
    assert len(fixture["tier_cases"]) >= 8
    assert len(fixture["deed_cases"]) >= 9
    assert len(fixture["legend_cases"]) >= 6
    rebuilt = builder.build_recruitment_fixture()
    assert fixture == json.loads(json.dumps(rebuilt))
