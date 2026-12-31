"""Build or check shared Python/GDScript kit and Section Work parity fixtures."""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import Any, Dict, List, Mapping

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "game" / "src"
if str(SRC) not in sys.path:
    sys.path.insert(0, str(SRC))

from core import kit_patterns as kp  # noqa: E402
from core import section_work as sw  # noqa: E402

PARITY_DIR = ROOT / "game" / "tests" / "parity"
KIT_CASES_PATH = PARITY_DIR / "era_kit_cases.json"
SECTION_CASES_PATH = PARITY_DIR / "section_work_cases.json"
PATTERNS_PATH = ROOT / "game" / "data" / "kit_patterns.json"
WW1_KIT_PATH = ROOT / "game" / "data" / "eras" / "ww1" / "kit_ww1.json"
SYNTHETIC_KIT_PATH = ROOT / "game" / "tests" / "fixtures" / "multi_era" / "synthetic_kit_test_1918.json"
MISSIONS_PATH = ROOT / "game" / "data" / "eras" / "ww1" / "missions_ww1.json"

REL_PATTERNS_PATH = "res://game/data/kit_patterns.json"
REL_WW1_KIT_PATH = "res://game/data/eras/ww1/kit_ww1.json"
REL_SYNTHETIC_KIT_PATH = "res://game/tests/fixtures/multi_era/synthetic_kit_test_1918.json"
REL_MISSIONS_PATH = "res://game/data/eras/ww1/missions_ww1.json"


def _round(value: float) -> float:
    rounded = round(float(value), 6)
    return 0.0 if rounded == 0.0 else rounded


def round_deep(value: Any) -> Any:
    if isinstance(value, bool) or value is None or isinstance(value, str):
        return value
    if isinstance(value, int):
        return value
    if isinstance(value, float):
        return _round(value)
    if isinstance(value, Mapping):
        return {str(key): round_deep(item) for key, item in value.items()}
    if isinstance(value, (list, tuple)):
        return [round_deep(item) for item in value]
    raise TypeError(f"unsupported fixture value: {type(value)!r}")


def _load(path: Path) -> Dict[str, Any]:
    return json.loads(path.read_text(encoding="utf-8"))


def _resolve(
    manifest: Mapping[str, Any],
    patterns: Mapping[str, Any],
    era_id: str,
    side: str,
    recipe: Dict[str, Any],
    trait_ids: List[str],
    merc_uuid: str,
) -> Dict[str, Any]:
    return kp.resolve_kit(
        recipe,
        trait_ids,
        manifest,
        era_id,
        side,
        patterns=patterns,
        merc_uuid=merc_uuid,
    )


def _build_kit_fixture() -> Dict[str, Any]:
    patterns = _load(PATTERNS_PATH)
    manifests = {"ww1": _load(WW1_KIT_PATH), "synthetic": _load(SYNTHETIC_KIT_PATH)}
    resolve_cases: List[Dict[str, Any]] = []
    for manifest_key in ("ww1", "synthetic"):
        manifest = manifests[manifest_key]
        era_id = str(manifest["era_id"])
        for pattern_id in manifest["supported_patterns"]:
            for side in manifest["sides"]:
                for tier in kp.TIERS:
                    recipe = {"pattern_id": pattern_id, "tier": tier, "mods": [], "wear": 0}
                    merc_uuid = f"merc-{manifest_key}-{pattern_id}-{side[:4]}-{tier}"
                    resolved = _resolve(manifest, patterns, era_id, side, recipe, [], merc_uuid)
                    resolve_cases.append(
                        {
                            "name": f"{manifest_key}:{pattern_id}:{side}:{tier}",
                            "manifest": manifest_key,
                            "era_id": era_id,
                            "side": side,
                            "merc_uuid": merc_uuid,
                            "recipe": recipe,
                            "trait_ids": [],
                            "expected": round_deep(resolved),
                        }
                    )
    # Special modifier/trait/fallback resolution cases.
    ww1 = manifests["ww1"]
    synthetic = manifests["synthetic"]
    special_cases = [
        (
            "ww1:trait_stretcher_line_care",
            "ww1",
            "british_commonwealth",
            "merc-special-stretcher",
            {"pattern_id": "line", "tier": "issue", "mods": ["care"], "wear": 2},
            ["stretcher_bearer"],
        ),
        (
            "ww1:clamp_upper_medic",
            "ww1",
            "british_commonwealth",
            "merc-special-clamp-upper",
            {"pattern_id": "medic", "tier": "veteran", "mods": ["care"], "wear": 1},
            ["gentle_hands", "stretcher_bearer"],
        ),
        (
            "ww1:clamp_lower_skirmisher",
            "ww1",
            "german_empire",
            "merc-special-clamp-lower",
            {"pattern_id": "skirmisher", "tier": "issue", "mods": [], "wear": 0},
            ["loud_footed", "game_leg"],
        ),
        (
            "ww1:mods_two_grip_load",
            "ww1",
            "german_empire",
            "merc-special-mods",
            {"pattern_id": "duelist", "tier": "signature", "mods": ["grip", "load"], "wear": 5},
            ["steady_nerves", "strong_back"],
        ),
        (
            "synthetic:trait_mods",
            "synthetic",
            "south_league",
            "merc-special-synthetic",
            {"pattern_id": "marksman", "tier": "signature", "mods": ["sight", "care"], "wear": 0},
            ["steady_nerves", "gentle_hands"],
        ),
        (
            "synthetic:fallback_heavy_to_line",
            "synthetic",
            "north_compact",
            "merc-special-fallback",
            {"pattern_id": "heavy", "tier": "veteran", "mods": ["grip"], "wear": 0},
            [],
        ),
    ]
    for name, manifest_key, side, merc_uuid, recipe, trait_ids in special_cases:
        manifest = manifests[manifest_key]
        era_id = str(manifest["era_id"])
        resolved = _resolve(manifest, patterns, era_id, side, recipe, trait_ids, merc_uuid)
        resolve_cases.append(
            {
                "name": name,
                "manifest": manifest_key,
                "era_id": era_id,
                "side": side,
                "merc_uuid": merc_uuid,
                "recipe": recipe,
                "trait_ids": trait_ids,
                "expected": round_deep(resolved),
            }
        )

    modifier_cases = []
    for name, factors in [
        ("single_110", [110]),
        ("two_110_115", [110, 115]),
        ("three_118_110_115_clamped_high", [118, 110, 115]),
        ("two_80_88_floored_clamped_low", [80, 88]),
        ("two_80_88_with_108", [80, 88, 108]),
        ("neutral_empty", []),
        ("exact_75", [75]),
        ("exact_125", [125]),
    ]:
        modifier_cases.append(
            {
                "name": name,
                "factors": factors,
                "expected": kp.combine_modifier_percent(factors),
            }
        )

    effective_cases = []
    for base, factor in [(3, 110), (4, 125), (2, 75), (5, 88), (6, 100), (0, 125)]:
        effective_cases.append(
            {
                "base": base,
                "factor_pct": factor,
                "expected": round_deep(kp.effective_rating(base, factor)),
            }
        )

    threshold_cases = []
    for base, factor, threshold in [
        (2, 100, 2),
        (2, 110, 2),
        (1, 125, 2),
        (3, 75, 2),
        (2, 99, 2),
        (4, 100, 4),
    ]:
        threshold_cases.append(
            {
                "base": base,
                "factor_pct": factor,
                "threshold": threshold,
                "expected": kp.threshold_met(base, factor, threshold),
            }
        )

    trait_modifier_cases = []
    for name, base_caps, trait_ids, mod_ids in [
        (
            "steady_sight",
            {"assault": 3, "precision": 2, "overwatch": 3},
            ["steady_nerves"],
            ["sight"],
        ),
        (
            "stretcher_grant_care",
            {"assault": 3, "aid": 0},
            ["stretcher_bearer"],
            ["care"],
        ),
        (
            "clamp_high",
            {"aid": 4},
            ["gentle_hands", "stretcher_bearer"],
            ["care"],
        ),
        (
            "clamp_low",
            {"stealth": 2, "assault": 4, "recon": 3},
            ["loud_footed", "game_leg"],
            [],
        ),
        (
            "iron_gut_load",
            {"overwatch": 3, "formation": 2, "supply": 2, "armor": 1},
            ["iron_gut", "strong_back"],
            ["load"],
        ),
        (
            "plain_base",
            {"assault": 5, "breach": 6},
            [],
            [],
        ),
    ]:
        applied = kp.apply_trait_modifiers(
            base_caps, trait_ids, mod_ids, patterns=patterns
        )
        trait_modifier_cases.append(
            {
                "name": name,
                "base_capabilities": base_caps,
                "trait_ids": trait_ids,
                "mod_ids": mod_ids,
                "expected": round_deep(applied),
            }
        )

    coverage_cases = []
    squad_specs = [
        (
            "ww1_solo_line",
            "ww1",
            [
                ("line", "issue", "british_commonwealth", [], [], "merc-cov-line")
            ],
        ),
        (
            "ww1_mixed_four",
            "ww1",
            [
                ("line", "issue", "british_commonwealth", [], [], "P1"),
                ("medic", "issue", "british_commonwealth", ["care"], ["stretcher_bearer"], "P2"),
                ("signaller", "veteran", "german_empire", [], [], "P3"),
                ("sapper", "signature", "german_empire", ["field"], [], "P4"),
            ],
        ),
        (
            "ww1_all_line_three",
            "ww1",
            [
                ("line", "issue", "british_commonwealth", [], [], "A"),
                ("line", "issue", "british_commonwealth", [], [], "B"),
                ("line", "issue", "german_empire", [], [], "C"),
            ],
        ),
        (
            "synthetic_two",
            "synthetic",
            [
                ("line", "issue", "north_compact", [], [], "N1"),
                ("shield_anchor", "veteran", "south_league", [], [], "S1"),
            ],
        ),
    ]
    for name, manifest_key, members in squad_specs:
        manifest = manifests[manifest_key]
        era_id = str(manifest["era_id"])
        players: List[Dict[str, Any]] = []
        player_specs: List[Dict[str, Any]] = []
        for pattern_id, tier, side, mods, traits, merc_uuid in members:
            recipe = {"pattern_id": pattern_id, "tier": tier, "mods": mods, "wear": 0}
            resolved = _resolve(manifest, patterns, era_id, side, recipe, traits, merc_uuid)
            players.append(resolved)
            player_specs.append(
                {
                    "side": side,
                    "merc_uuid": merc_uuid,
                    "recipe": recipe,
                    "trait_ids": traits,
                }
            )
        expected = kp.coverage_board(players, manifest, patterns=patterns)
        coverage_cases.append(
            {
                "name": name,
                "manifest": manifest_key,
                "players": player_specs,
                "expected": round_deep(expected),
            }
        )

    tier_delta_cases = []
    for manifest_key in ("ww1", "synthetic"):
        manifest = manifests[manifest_key]
        era_id = str(manifest["era_id"])
        side = manifest["sides"][0]
        for pattern_id in manifest["supported_patterns"]:
            issue_resolved = _resolve(
                manifest,
                patterns,
                era_id,
                side,
                {"pattern_id": pattern_id, "tier": "issue", "mods": [], "wear": 0},
                [],
                "delta",
            )
            for tier in ("veteran", "signature"):
                tier_resolved = _resolve(
                    manifest,
                    patterns,
                    era_id,
                    side,
                    {"pattern_id": pattern_id, "tier": tier, "mods": [], "wear": 0},
                    [],
                    "delta",
                )
                tier_delta_cases.append(
                    {
                        "name": f"{manifest_key}:{pattern_id}:{side}:{tier}",
                        "issue": issue_resolved["base_capabilities"],
                        "tier": tier_resolved["base_capabilities"],
                        "max_total_gain": 0.2,
                        "max_domain_gain": 1,
                        "expected": round_deep(
                            kp.tier_power_delta(
                                issue_resolved["base_capabilities"],
                                tier_resolved["base_capabilities"],
                                max_total_gain=0.2,
                                max_domain_gain=1,
                            )
                        ),
                    }
                )

    return {
        "schema": "janus-era-kit-parity-v1",
        "patterns_path": REL_PATTERNS_PATH,
        "manifests": {
            "ww1": REL_WW1_KIT_PATH,
            "synthetic": REL_SYNTHETIC_KIT_PATH,
        },
        "constants": {
            "capability_count": kp.CAPABILITY_COUNT,
            "mod_family_count": kp.MOD_FAMILY_COUNT,
            "pattern_count": kp.PATTERN_COUNT,
            "crew_task_template_count": kp.CREW_TASK_TEMPLATE_COUNT,
            "modifier_factor_min": kp.MODIFIER_FACTOR_MIN,
            "modifier_factor_max": kp.MODIFIER_FACTOR_MAX,
            "balance_max_total_gain": kp.BALANCE_MAX_TOTAL_GAIN,
            "balance_max_domain_gain": kp.BALANCE_MAX_DOMAIN_GAIN,
            "max_mods": kp.MAX_MODS,
            "max_traits": kp.MAX_TRAITS,
        },
        "modifier_cases": modifier_cases,
        "effective_rating_cases": effective_cases,
        "threshold_cases": threshold_cases,
        "trait_modifier_cases": trait_modifier_cases,
        "resolve_cases": resolve_cases,
        "coverage_cases": coverage_cases,
        "tier_delta_cases": tier_delta_cases,
    }


def _resolved_for_sw(
    manifest: Mapping[str, Any],
    patterns: Mapping[str, Any],
    pattern_id: str,
    tier: str,
    side: str,
    mods: List[str],
    traits: List[str],
    merc_uuid: str,
) -> Dict[str, Any]:
    return kp.resolve_kit(
        {"pattern_id": pattern_id, "tier": tier, "mods": mods, "wear": 0},
        traits,
        manifest,
        str(manifest["era_id"]),
        side,
        patterns=patterns,
        merc_uuid=merc_uuid,
    )


def _build_section_fixture() -> Dict[str, Any]:
    patterns = _load(PATTERNS_PATH)
    ww1 = _load(WW1_KIT_PATH)
    missions = _load(MISSIONS_PATH)["missions"]
    tasks = {task["id"]: task for task in ww1["crew_tasks"]}
    medic = _resolved_for_sw(
        ww1, patterns, "medic", "issue", "british_commonwealth", [], [], "medic-1"
    )
    stretcher = _resolved_for_sw(
        ww1, patterns, "line", "issue", "british_commonwealth", [], ["stretcher_bearer"], "stretcher-1"
    )
    plain = _resolved_for_sw(
        ww1, patterns, "line", "issue", "german_empire", [], [], "plain-1"
    )
    signaller = _resolved_for_sw(
        ww1, patterns, "signaller", "signature", "british_commonwealth", [], [], "signaller-1"
    )

    resolve_caps_cases = [
        {"name": "medic_caps", "caps": medic["effective_capabilities"]},
        {"name": "stretcher_caps", "caps": stretcher["effective_capabilities"]},
        {"name": "plain_caps", "caps": plain["effective_capabilities"]},
        {"name": "signaller_caps", "caps": signaller["effective_capabilities"]},
    ]
    derive_roles_cases = []
    for case in resolve_caps_cases:
        derive_roles_cases.append(
            {
                "name": case["name"],
                "capabilities": case["caps"],
                "expected": sw.derive_roles(case["caps"]),
            }
        )
    derive_roles_cases.append(
        {
            "name": "empty_caps",
            "capabilities": {},
            "expected": [],
        }
    )
    derive_roles_cases.append(
        {
            "name": "boundary_values",
            "capabilities": {"assault": 1.99, "aid": 2.0, "breach": 6.0, "supply": 0.0},
            "expected": sw.derive_roles(
                {"assault": 1.99, "aid": 2.0, "breach": 6.0, "supply": 0.0}
            ),
        }
    )

    coverage_players = [
        {"merc_uuid": "P1", "effective_capabilities": plain["effective_capabilities"]},
        {"merc_uuid": "P2", "effective_capabilities": medic["effective_capabilities"]},
        {"merc_uuid": "P3", "effective_capabilities": signaller["effective_capabilities"]},
    ]
    section_coverage_cases = [
        {
            "name": "solo_plain",
            "players": [{"merc_uuid": "S1", "effective_capabilities": plain["effective_capabilities"]}],
            "expected": sw.section_coverage(
                [{"merc_uuid": "S1", "effective_capabilities": plain["effective_capabilities"]}]
            ),
        },
        {
            "name": "mixed_three_duplicates_allowed",
            "players": coverage_players,
            "expected": sw.section_coverage(coverage_players),
        },
    ]

    scaling_cases = []
    for count in range(1, 8):
        scaling_cases.append(
            {
                "player_count": count,
                "expected": sw.resolve_scaling(sw.SCALING_BRACKETS, count),
            }
        )

    work_cases = []
    work_specs = [
        ("hold_lane", plain["effective_capabilities"]),
        ("hold_lane", {"overwatch": 2.99}),
        ("hold_lane", {"shield": 3.0}),
        ("assault_point", signaller["effective_capabilities"]),
        ("pick_target", {"precision": 2.99}),
        ("breach_obstacle", plain["effective_capabilities"]),
        ("breach_obstacle", {"breach": 2.99}),
        ("scout_route", {"recon": 3.0}),
        ("call_support", signaller["effective_capabilities"]),
        ("call_support", {"signal": 3.99}),
        ("treat_casualty", medic["effective_capabilities"]),
        ("treat_casualty", stretcher["effective_capabilities"]),
        ("treat_casualty", {"aid": 1.99}),
        ("resupply", {"supply": 2.0}),
        ("resupply", {}),
    ]
    for index, (task_id, caps) in enumerate(work_specs):
        task = tasks[task_id]
        resolved_work = sw.resolve_work(caps, task)
        work_cases.append(
            {
                "name": f"work_{task_id}_{index}",
                "task_id": task_id,
                "caps": caps,
                "expected_resolve": round_deep(resolved_work),
                "expected_seconds": round_deep(sw.work_seconds(caps, task)),
            }
        )

    pin_cases = []
    for name, crew in [
        ("solo_line_no_spotter", [{"overwatch": 3.0, "recon": 0.0}]),
        ("line_plus_scout_spotter", [{"overwatch": 3.0}, {"recon": 3.0}]),
        ("heavy_pins", [{"overwatch": 4.0}]),
        ("two_line", [{"overwatch": 3.0}, {"overwatch": 3.0}]),
        ("recon_only_no_fire", [{"overwatch": 0.0, "recon": 5.0}]),
        ("empty_crew", []),
    ]:
        pin_cases.append(
            {
                "name": name,
                "crew_caps": crew,
                "expected_strength": sw.pin_strength(crew),
                "expected_pinned": sw.is_pinned(crew),
            }
        )

    lane_power_cases = []
    for name, caps in [
        ("plain", {"overwatch": 3.0, "assault": 4.0, "melee": 2.0}),
        ("shield_anchor", {"shield": 3.0, "formation": 2.0, "melee": 3.0}),
        ("mixed", {"overwatch": 1.0, "assault": 1.0, "shield": 1.0, "formation": 1.0, "melee": 1.0}),
    ]:
        lane_power_cases.append(
            {"name": name, "capabilities": caps, "expected": sw.lane_power(caps)}
        )

    lane_coverage_cases = []
    lane_specs = [
        (
            "two_defenders_one_threat",
            [
                {"id": "P1", "capabilities": {"overwatch": 3.0, "assault": 4.0}},
                {"id": "P2", "capabilities": {"overwatch": 4.0, "assault": 2.0}},
            ],
            [10.0],
            1.0,
        ),
        (
            "two_lanes_balanced",
            [
                {"id": "P1", "capabilities": {"overwatch": 3.0, "assault": 4.0}},
                {"id": "P2", "capabilities": {"overwatch": 3.0, "melee": 3.0}},
            ],
            [4.0, 4.0],
            1.0,
        ),
        (
            "three_lanes_deficit",
            [
                {"id": "P3", "capabilities": {"overwatch": 2.0}},
                {"id": "P1", "capabilities": {"overwatch": 3.0}},
            ],
            [6.0, 3.0, 2.0],
            0.8,
        ),
        (
            "tie_break_id",
            [
                {"id": "B", "capabilities": {"overwatch": 2.0}},
                {"id": "A", "capabilities": {"overwatch": 2.0}},
            ],
            [4.0, 4.0],
            1.0,
        ),
        (
            "zero_threats",
            [{"id": "P1", "capabilities": {"overwatch": 3.0}}],
            [0.0, 0.0],
            1.0,
        ),
    ]
    for name, defenders, threats, mult in lane_specs:
        lane_coverage_cases.append(
            {
                "name": name,
                "defenders": defenders,
                "lane_threats": threats,
                "lane_power_mult": mult,
                "expected": round_deep(sw.lane_coverage(defenders, threats, mult)),
            }
        )

    breach_cases = []
    for name, deficit, dt in [("positive", 2.5, 1.2), ("zero", 0.0, 3.0), ("negative_clamped", -1.0, 2.0)]:
        breach_cases.append(
            {
                "name": name,
                "deficit": deficit,
                "dt": dt,
                "expected_pressure": round_deep(sw.breach_pressure(deficit, dt)),
                "expected_accumulate": round_deep(sw.breach_accumulate(1.25, deficit, dt)),
                "expected_breached": sw.lane_is_breached(deficit),
            }
        )

    revive_cases = []
    for name, resolved in [
        ("medic_issue", medic),
        ("stretcher_line", stretcher),
        ("plain_line", plain),
        ("low_aid", {"effective_capabilities": {"aid": 1.99}, "trait_ids": []}),
        ("stretcher_flag_only", {"effective_capabilities": {"aid": 2.5}, "has_stretcher_bearer": True}),
    ]:
        revive_cases.append(
            {
                "name": name,
                "resolved": {
                    "effective_capabilities": resolved.get("effective_capabilities", {}),
                    "trait_ids": resolved.get("trait_ids", []),
                    "has_stretcher_bearer": bool(resolved.get("has_stretcher_bearer", False)),
                },
                "expected_capability": sw.revive_capability(resolved),
                "expected_channel": sw.revive_channel_s(resolved),
                "expected_profile": round_deep(sw.revive_profile(resolved)),
            }
        )

    revive_validation_cases = []
    for (
        name,
        resolved,
        reviver_alive,
        reviver_downed,
        reviver_id,
        target_downed_flag_unused,
        target_id,
        target_alive,
        target_downed,
        in_range,
    ) in [
        (
            "medic_revives_plain",
            medic,
            True,
            False,
            "P1",
            False,
            "P2",
            True,
            True,
            True,
        ),
        (
            "stretcher_revives",
            stretcher,
            True,
            False,
            "P3",
            False,
            "P2",
            True,
            True,
            True,
        ),
        (
            "plain_cannot_revive",
            plain,
            True,
            False,
            "P1",
            False,
            "P2",
            True,
            True,
            True,
        ),
        (
            "self_revive_forbidden",
            medic,
            True,
            False,
            "P1",
            False,
            "P1",
            True,
            True,
            True,
        ),
        (
            "reviver_dead",
            medic,
            False,
            True,
            "P1",
            False,
            "P2",
            True,
            True,
            True,
        ),
        (
            "reviver_down",
            medic,
            True,
            True,
            "P1",
            False,
            "P2",
            True,
            True,
            True,
        ),
        (
            "target_dead",
            medic,
            True,
            False,
            "P1",
            False,
            "P2",
            False,
            True,
            True,
        ),
        (
            "target_not_downed",
            medic,
            True,
            False,
            "P1",
            False,
            "P2",
            True,
            False,
            True,
        ),
        (
            "out_of_range",
            medic,
            True,
            False,
            "P1",
            False,
            "P2",
            True,
            True,
            False,
        ),
    ]:
        reviver = {
            "id": reviver_id,
            "alive": reviver_alive,
            "downed": reviver_downed,
            "resolved": {
                "effective_capabilities": resolved.get("effective_capabilities", {}),
                "trait_ids": resolved.get("trait_ids", []),
                "has_stretcher_bearer": bool(resolved.get("has_stretcher_bearer", False)),
            },
        }
        target = {"id": target_id, "alive": target_alive, "downed": target_downed}
        expected = sw.revive_validation(reviver, target, in_range=in_range)
        revive_validation_cases.append(
            {
                "name": name,
                "reviver": reviver,
                "target": target,
                "in_range": in_range,
                "expected": round_deep(expected),
            }
        )

    revive_effect_cases = []
    for regen in [(100.0, 20.0, 100.0), (30.0, 80.0, 100.0), (20.0, 0.0, 100.0), (25.0, 100.0, 100.0)]:
        revive_effect_cases.append(
            {
                "reviver_hp": regen[0],
                "target_hp": regen[1],
                "target_max_hp": regen[2],
                "expected": round_deep(sw.apply_revive_effect(*regen)),
            }
        )

    bleedout_cases = []
    for name, downed_at, now in [
        ("start", 10.0, 10.0),
        ("mid", 10.0, 25.5),
        ("exact_expiry", 10.0, 40.0),
        ("after_expiry", 10.0, 45.0),
        ("before_reset_clamped", 10.0, 5.0),
    ]:
        bleedout_cases.append(
            {
                "name": name,
                "downed_at": downed_at,
                "now": now,
                "expected_remaining": sw.bleedout_remaining(downed_at, now),
                "expected_expired": sw.bleedout_expired(downed_at, now),
            }
        )

    relief_cases = []
    relief_specs = [
        (
            "solo_in_zone",
            [{"id": "P1", "alive": True, "connected": True, "in_zone": True}],
            False,
            0.0,
        ),
        (
            "solo_not_in_zone",
            [{"id": "P1", "alive": True, "connected": True, "in_zone": False}],
            False,
            0.0,
        ),
        (
            "duo_waiting",
            [
                {"id": "P1", "alive": True, "connected": True, "in_zone": True},
                {"id": "P2", "alive": True, "connected": True, "in_zone": False},
            ],
            False,
            0.0,
        ),
        (
            "duo_all_in_zone_dead_ignored",
            [
                {"id": "P1", "alive": True, "connected": True, "in_zone": True},
                {"id": "P2", "alive": True, "connected": True, "in_zone": True},
                {"id": "P3", "alive": False, "connected": True, "in_zone": False},
            ],
            False,
            0.0,
        ),
        (
            "disconnected_ignored_brought_in",
            [
                {"id": "P1", "alive": True, "connected": True, "in_zone": True},
                {"id": "P2", "alive": True, "connected": False, "in_zone": False},
            ],
            False,
            0.0,
        ),
        (
            "abandon_hold_partial",
            [
                {"id": "P1", "alive": True, "connected": True, "in_zone": True},
                {"id": "P2", "alive": True, "connected": True, "downed": True, "in_zone": False},
            ],
            True,
            2.5,
        ),
        (
            "abandon_hold_complete",
            [
                {"id": "P1", "alive": True, "connected": True, "in_zone": True},
                {"id": "P2", "alive": True, "connected": True, "downed": True, "in_zone": False},
            ],
            True,
            3.0,
        ),
        (
            "abandon_no_hold",
            [
                {"id": "P1", "alive": True, "connected": True, "in_zone": True},
                {"id": "P2", "alive": True, "connected": True, "downed": True, "in_zone": False},
            ],
            False,
            3.0,
        ),
        (
            "abandon_survivor_not_at_relief",
            [
                {"id": "P1", "alive": True, "connected": True, "in_zone": False},
                {"id": "P2", "alive": True, "connected": True, "downed": True, "in_zone": False},
            ],
            True,
            3.0,
        ),
        (
            "abandon_no_downed",
            [{"id": "P1", "alive": True, "connected": True, "in_zone": True}],
            True,
            3.0,
        ),
        (
            "downed_only_connected",
            [
                {"id": "P1", "alive": True, "connected": True, "downed": True, "in_zone": False},
            ],
            True,
            3.0,
        ),
    ]
    for name, players, hold_active, elapsed in relief_specs:
        relief_cases.append(
            {
                "name": name,
                "players": players,
                "hold_active": hold_active,
                "hold_elapsed_seconds": elapsed,
                "expected_gate": round_deep(sw.relief_gate(players)),
                "expected_abandon": round_deep(sw.can_abandon_down(players, hold_active, elapsed)),
                "expected_outcome": round_deep(sw.relief_outcome(players, hold_active, elapsed)),
            }
        )

    credit_cases = []
    credit_specs = [
        (
            "mixed_credits",
            [
                {"peer_id": "P1", "task_id": "hold_lane", "instance_id": "east_wave1", "units": 1},
                {"peer_id": "P1", "task_id": "hold_lane", "instance_id": "east_wave1", "units": 3},
                {"peer_id": "P1", "task_id": "hold_lane", "instance_id": "west_wave1", "units": 2},
                {"peer_id": "P2", "task_id": "breach_obstacle", "instance_id": "wire_south", "units": 1},
                {"peer_id": "P2", "task_id": "breach_obstacle", "instance_id": "wire_north", "units": 1},
                {"peer_id": "P2", "task_id": "breach_obstacle", "instance_id": "wire_north", "units": 1},
                {"peer_id": "P3", "task_id": "call_support", "instance_id": "call_fire_1", "units": 5},
                {"peer_id": "P3", "task_id": "call_support", "instance_id": "call_fire_2", "units": 1},
            ],
            ["P1", "P2", "P3", "P4"],
        ),
        (
            "zero_units_and_unknown_peer",
            [
                {"peer_id": "P1", "task_id": "treat_casualty", "instance_id": "revive_1", "units": 0},
                {"peer_id": "P9", "task_id": "resupply", "instance_id": "ammo_1"},
            ],
            [],
        ),
    ]
    for name, events, peers in credit_specs:
        credit_cases.append(
            {
                "name": name,
                "events": events,
                "peers": peers,
                "expected": sw.credits_aggregate(events, peers),
            }
        )

    citation_cases = []
    citation_specs = [
        (
            "no_citations",
            {"outcome": "failed", "player_count": 1},
            None,
        ),
        (
            "coop_all_living",
            {
                "outcome": "extracted",
                "player_count": 4,
                "all_living_extracted": True,
                "left_behind_ids": [],
                "wire_cuts": 2,
                "waves_total": 3,
                "waves_repelled": 3,
                "lane_breaches": 0,
                "registered_call": True,
                "revives": 1,
            },
            None,
        ),
        (
            "solo_not_no_one_left_behind",
            {
                "outcome": "completed",
                "player_count": 1,
                "all_living_extracted": True,
                "wire_cuts": 1,
                "waves_total": 2,
                "waves_repelled": 2,
                "lane_breaches": 1,
            },
            None,
        ),
        (
            "left_behind_blocks_citation",
            {
                "outcome": "extracted",
                "player_count": 3,
                "all_living_extracted": False,
                "left_behind_ids": ["P2"],
                "wire_cuts": 0,
                "waves_total": 1,
                "waves_repelled": 1,
            },
            {"P1": {"breach_obstacle": 2}},
        ),
    ]
    for name, team_events, credits in citation_specs:
        citation_cases.append(
            {
                "name": name,
                "team_events": team_events,
                "credits": credits,
                "expected": sw.citations_for(team_events, credits),
            }
        )

    push_stores = {store["id"]: store for store in missions["ww1_over_the_top"]["field_stores"]}
    stand_stores = {store["id"]: store for store in missions["ww1_stand_to"]["field_stores"]}
    field_store_cases = []
    for name, store, item_id, player_side in [
        ("assembly_wire_cutters_british", push_stores["assembly_store"], "wire_cutters", "british_commonwealth"),
        ("assembly_charge_german", push_stores["assembly_store"], "demolition_satchel", "german_empire"),
        ("strongpoint_phone_german", push_stores["strongpoint_store"], "field_telephone", "german_empire"),
        ("stand_to_aid_british", stand_stores["stand_to_store"], "first_aid_satchel", "british_commonwealth"),
        ("stand_to_flares_german", stand_stores["stand_to_store"], "flare_pistol", "german_empire"),
        ("missing_item", push_stores["assembly_store"], "bandolier", "british_commonwealth"),
        ("wrong_side_item", push_stores["assembly_store"], "smle_no1_mk3", "german_empire"),
    ]:
        field_store_cases.append(
            {
                "name": name,
                "store": store,
                "item_id": item_id,
                "player_side": player_side,
                "manifest": "ww1",
                "expected": round_deep(sw.field_store_use(store, item_id, player_side, ww1)),
            }
        )

    return {
        "schema": "janus-section-work-parity-v1",
        "patterns_path": REL_PATTERNS_PATH,
        "manifests": {
            "ww1": REL_WW1_KIT_PATH,
            "synthetic": REL_SYNTHETIC_KIT_PATH,
        },
        "missions_path": REL_MISSIONS_PATH,
        "constants": {
            "bleedout_seconds": sw.BLEEDOUT_SECONDS,
            "revive_channel_standard_s": sw.REVIVE_CHANNEL_STANDARD_S,
            "revive_channel_trait_s": sw.REVIVE_CHANNEL_TRAIT_S,
            "revive_aid_threshold": sw.REVIVE_AID_THRESHOLD,
            "revive_hp_cost": sw.REVIVE_HP_COST,
            "revive_heal": sw.REVIVE_HEAL,
            "abandon_down_hold_s": sw.ABANDON_DOWN_HOLD_S,
            "pin_threshold": sw.PIN_THRESHOLD,
            "spotter_bonus": sw.SPOTTER_BONUS,
        },
        "scaling_table": round_deep(sw.SCALING_BRACKETS),
        "scaling_cases": scaling_cases,
        "derive_roles_cases": derive_roles_cases,
        "section_coverage_cases": section_coverage_cases,
        "work_cases": work_cases,
        "pin_cases": pin_cases,
        "lane_power_cases": lane_power_cases,
        "lane_coverage_cases": lane_coverage_cases,
        "breach_cases": breach_cases,
        "revive_cases": revive_cases,
        "revive_validation_cases": revive_validation_cases,
        "revive_effect_cases": revive_effect_cases,
        "bleedout_cases": bleedout_cases,
        "relief_cases": relief_cases,
        "credit_cases": credit_cases,
        "citation_cases": citation_cases,
        "field_store_cases": field_store_cases,
    }


def render_fixture(fixture: Mapping[str, Any]) -> str:
    return json.dumps(fixture, indent=2) + "\n"


def _write_or_check(path: Path, fixture: Mapping[str, Any], check: bool) -> bool:
    rendered = render_fixture(fixture)
    if check:
        if not path.exists():
            print(f"MISSING {path}")
            return False
        if path.read_text(encoding="utf-8") != rendered:
            print(f"DRIFT {path}")
            return False
        print(f"OK {path}")
        return True
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(rendered, encoding="utf-8", newline="\n")
    print(f"wrote {path}")
    return True


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    results = [
        _write_or_check(KIT_CASES_PATH, _build_kit_fixture(), args.check),
        _write_or_check(SECTION_CASES_PATH, _build_section_fixture(), args.check),
    ]
    return 0 if all(results) else 1


if __name__ == "__main__":
    sys.exit(main())
