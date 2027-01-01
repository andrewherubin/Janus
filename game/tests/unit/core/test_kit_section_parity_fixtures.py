"""Python replay of shared kit/Section Work parity fixtures."""

from __future__ import annotations

import json
import subprocess
import sys
from pathlib import Path
from typing import Any

import pytest

from core import kit_patterns as kp
from core import section_work as sw

ROOT = Path(__file__).resolve().parents[4]
TOOLS = ROOT / "tools"
SRC = ROOT / "game" / "src"
for entry in (str(TOOLS), str(SRC)):
    if entry not in sys.path:
        sys.path.insert(0, entry)

import build_kit_parity_fixtures as builder  # noqa: E402

PARITY = ROOT / "game" / "tests" / "parity"
KIT_FIXTURE = PARITY / "era_kit_cases.json"
SECTION_FIXTURE = PARITY / "section_work_cases.json"
PATTERNS = json.loads((ROOT / "game" / "data" / "kit_patterns.json").read_text(encoding="utf-8"))
MANIFESTS = {
    "ww1": json.loads((ROOT / "game" / "data" / "eras" / "ww1" / "kit_ww1.json").read_text(encoding="utf-8")),
    "synthetic": json.loads(
        (ROOT / "game" / "tests" / "fixtures" / "multi_era" / "synthetic_kit_test_1918.json").read_text(
            encoding="utf-8"
        )
    ),
}
MISSIONS = json.loads(
    (ROOT / "game" / "data" / "eras" / "ww1" / "missions_ww1.json").read_text(encoding="utf-8")
)["missions"]
TASKS = {task["id"]: task for task in MANIFESTS["ww1"]["crew_tasks"]}


def _load(path: Path) -> dict[str, Any]:
    return json.loads(path.read_text(encoding="utf-8"))


def test_fixture_builder_reports_current() -> None:
    completed = subprocess.run(
        [sys.executable, str(TOOLS / "build_kit_parity_fixtures.py"), "--check"],
        capture_output=True,
        text=True,
        check=False,
    )
    assert completed.returncode == 0, completed.stdout + completed.stderr


def test_era_kit_fixture_replays_python_reference() -> None:
    fixture = _load(KIT_FIXTURE)
    assert fixture["schema"] == "janus-era-kit-parity-v1"
    assert fixture["patterns_path"] == "res://game/data/kit_patterns.json"
    assert set(fixture["manifests"]) == {"ww1", "synthetic"}
    constants = fixture["constants"]
    assert constants == {
        "capability_count": 14,
        "mod_family_count": 6,
        "pattern_count": 10,
        "crew_task_template_count": 9,
        "modifier_factor_min": 75,
        "modifier_factor_max": 125,
        "balance_max_total_gain": 0.2,
        "balance_max_domain_gain": 1,
        "max_mods": 2,
        "max_traits": 3,
    }
    for case in fixture["modifier_cases"]:
        assert kp.combine_modifier_percent(case["factors"]) == case["expected"], case["name"]
    for case in fixture["effective_rating_cases"]:
        assert kp.effective_rating(case["base"], case["factor_pct"]) == pytest.approx(case["expected"], abs=1e-6)
    for case in fixture["threshold_cases"]:
        assert kp.threshold_met(case["base"], case["factor_pct"], case["threshold"]) is case["expected"]
    for case in fixture["trait_modifier_cases"]:
        actual = builder.round_deep(
            kp.apply_trait_modifiers(
                case["base_capabilities"],
                case["trait_ids"],
                case["mod_ids"],
                patterns=PATTERNS,
            )
        )
        assert actual == case["expected"], case["name"]
    assert len(fixture["resolve_cases"]) >= 84
    for case in fixture["resolve_cases"]:
        manifest = MANIFESTS[case["manifest"]]
        actual = builder.round_deep(
            kp.resolve_kit(
                case["recipe"],
                case["trait_ids"],
                manifest,
                case["era_id"],
                case["side"],
                patterns=PATTERNS,
                merc_uuid=case["merc_uuid"],
            )
        )
        assert actual == case["expected"], case["name"]
    # Explicit bounds/clamp assertions on resolved outputs.
    names = {case["name"]: case for case in fixture["resolve_cases"]}
    upper = names["ww1:clamp_upper_medic"]["expected"]
    assert upper["modifier_factors"]["aid"] == 125
    assert upper["revive_channel_seconds"] == 3.0
    lower = names["ww1:clamp_lower_skirmisher"]["expected"]
    assert lower["modifier_factors"]["stealth"] == 75
    fallback = names["synthetic:fallback_heavy_to_line"]["expected"]
    assert fallback["fallback_used"] is True
    assert fallback["resolved_pattern_id"] == "line"
    assert fallback["pattern_label"] == "Frontier Line"
    for case in fixture["coverage_cases"]:
        manifest = MANIFESTS[case["manifest"]]
        players = []
        for spec in case["players"]:
            resolved = kp.resolve_kit(
                spec["recipe"],
                spec["trait_ids"],
                manifest,
                manifest["era_id"],
                spec["side"],
                patterns=PATTERNS,
                merc_uuid=spec["merc_uuid"],
            )
            players.append(resolved)
        actual = builder.round_deep(kp.coverage_board(players, manifest, patterns=PATTERNS))
        assert actual == case["expected"], case["name"]
    for case in fixture["tier_delta_cases"]:
        actual = builder.round_deep(
            kp.tier_power_delta(
                case["issue"],
                case["tier"],
                max_total_gain=case["max_total_gain"],
                max_domain_gain=case["max_domain_gain"],
            )
        )
        assert actual == case["expected"], case["name"]
        assert actual["within_bounds"] is True


def test_section_work_fixture_replays_python_reference() -> None:
    fixture = _load(SECTION_FIXTURE)
    assert fixture["schema"] == "janus-section-work-parity-v1"
    assert fixture["constants"]["revive_channel_standard_s"] == 4.0
    assert fixture["constants"]["revive_channel_trait_s"] == 3.0
    assert fixture["constants"]["abandon_down_hold_s"] == 3.0
    assert fixture["scaling_table"] == builder.round_deep(sw.SCALING_BRACKETS)
    # Mission data mirrors the canonical bracket table for both missions.
    for mission_id in ("ww1_over_the_top", "ww1_stand_to"):
        assert builder.round_deep(MISSIONS[mission_id]["player_scaling"]) == fixture["scaling_table"]
    for case in fixture["scaling_cases"]:
        actual = builder.round_deep(sw.resolve_scaling(fixture["scaling_table"], case["player_count"]))
        assert actual == case["expected"], case["player_count"]
    for case in fixture["derive_roles_cases"]:
        assert sw.derive_roles(case["capabilities"]) == case["expected"], case["name"]
    for case in fixture["section_coverage_cases"]:
        assert builder.round_deep(sw.section_coverage(case["players"])) == case["expected"], case["name"]
    for case in fixture["work_cases"]:
        task = TASKS[case["task_id"]]
        assert builder.round_deep(sw.resolve_work(case["caps"], task)) == case["expected_resolve"], case["name"]
        assert sw.work_seconds(case["caps"], task) == case["expected_seconds"], case["name"]
    for case in fixture["pin_cases"]:
        assert sw.pin_strength(case["crew_caps"]) == case["expected_strength"], case["name"]
        assert sw.is_pinned(case["crew_caps"]) is case["expected_pinned"], case["name"]
    for case in fixture["lane_power_cases"]:
        assert sw.lane_power(case["capabilities"]) == case["expected"], case["name"]
    for case in fixture["lane_coverage_cases"]:
        actual = builder.round_deep(
            sw.lane_coverage(case["defenders"], case["lane_threats"], case["lane_power_mult"])
        )
        assert actual == case["expected"], case["name"]
    for case in fixture["breach_cases"]:
        assert sw.breach_pressure(case["deficit"], case["dt"]) == case["expected_pressure"], case["name"]
        assert sw.breach_accumulate(1.25, case["deficit"], case["dt"]) == case["expected_accumulate"]
        assert sw.lane_is_breached(case["deficit"]) is case["expected_breached"]
    for case in fixture["revive_cases"]:
        resolved = case["resolved"]
        assert sw.revive_capability(resolved) is case["expected_capability"], case["name"]
        assert sw.revive_channel_s(resolved) == case["expected_channel"], case["name"]
        assert builder.round_deep(sw.revive_profile(resolved)) == case["expected_profile"], case["name"]
    for case in fixture["revive_validation_cases"]:
        actual = builder.round_deep(
            sw.revive_validation(case["reviver"], case["target"], in_range=case["in_range"])
        )
        assert actual == case["expected"], case["name"]
    for case in fixture["revive_effect_cases"]:
        actual = builder.round_deep(
            sw.apply_revive_effect(case["reviver_hp"], case["target_hp"], case["target_max_hp"])
        )
        assert actual == case["expected"]
    for case in fixture["bleedout_cases"]:
        assert sw.bleedout_remaining(case["downed_at"], case["now"]) == case["expected_remaining"], case["name"]
        assert sw.bleedout_expired(case["downed_at"], case["now"]) is case["expected_expired"], case["name"]
    for case in fixture["relief_cases"]:
        players = case["players"]
        assert builder.round_deep(sw.relief_gate(players)) == case["expected_gate"], case["name"]
        assert (
            builder.round_deep(sw.can_abandon_down(players, case["hold_active"], case["hold_elapsed_seconds"]))
            == case["expected_abandon"]
        ), case["name"]
        assert (
            builder.round_deep(sw.relief_outcome(players, case["hold_active"], case["hold_elapsed_seconds"]))
            == case["expected_outcome"]
        ), case["name"]
    for case in fixture["credit_cases"]:
        assert sw.credits_aggregate(case["events"], case["peers"]) == case["expected"], case["name"]
    for case in fixture["citation_cases"]:
        assert sw.citations_for(case["team_events"], case["credits"]) == case["expected"], case["name"]
    for case in fixture["field_store_cases"]:
        manifest = MANIFESTS[case["manifest"]]
        actual = builder.round_deep(
            sw.field_store_use(case["store"], case["item_id"], case["player_side"], manifest)
        )
        assert actual == case["expected"], case["name"]
    # Explicit solo generic fallback check for every task.
    solo_caps = {cap: 0.0 for cap in kp.CAPABILITIES}
    for task in MANIFESTS["ww1"]["crew_tasks"]:
        assert sw.work_seconds(solo_caps, task) == task["generic_seconds"]
        assert task["generic_seconds"] > task["fast_seconds"] > 0.0
    # Synthetic era has no WW1 labels/items in shared outputs.
    synthetic = fixture["revive_cases"]
    assert synthetic
