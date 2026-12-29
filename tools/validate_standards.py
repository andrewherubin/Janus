"""Validate next-era standards manifest, docs and spike references."""

from __future__ import annotations

import json
import sys
from pathlib import Path
from typing import Any, Dict, List

REPO_ROOT = Path(__file__).resolve().parents[1]
STANDARDS_PATH = "docs/design/ww1_standards.json"

REQUIRED_DOCS: Dict[str, List[str]] = {
    "docs/design/NEXT_ERA_CARRYOVER.md": [
        "Carry Forward",
        "Retire",
        "Migration Rules",
        "Open Decisions",
    ],
    "docs/design/WW1_QUALITY_STANDARDS.md": [
        "Performance",
        "Terrain",
        "Characters",
        "Weapons",
        "Animation",
        "Audio",
        "Licensing",
    ],
    "docs/design/WW1_VERTICAL_SLICE.md": [
        "Juniper Trench",
        "Ancre",
        "Look-Dev",
        "Build Order",
    ],
    "docs/design/MULTI_ERA_ARCHITECTURE.md": [
        "Company",
        "Era Profile",
        "Mission Runtime",
        "Save",
        "Migration",
    ],
    "docs/design/MULTI_ERA_DROP_IN_GUIDE.md": [
        "Checklist",
        "Era Profile",
        "Synthetic",
    ],
    "docs/design/MERCENARY_AND_SECTION_WORK.md": [
        "Mercenary",
        "Section Work",
        "janus-company-v1",
        "Recruitment",
        "Deeds",
        "Legend",
        "Hall of Fame",
        "Protocol v4",
        "Kit Pattern",
    ],
    "docs/design/PLAYTEST_ROADMAP.md": [
        "Phase 0",
        "Phase 1",
        "Phase 2",
        "Phase 3",
        "Phase 4",
        "Phase 5",
        "Exit criteria",
        "MERCENARY_AND_SECTION_WORK.md",
    ],
}
REQUIRED_SPIKES = [
    "docs/spikes/WW1_CORE_GAMEPLAY.md",
    "docs/spikes/WW1_TERRAIN_MAP.md",
    "docs/spikes/REALISTIC_CHARACTERS.md",
    "docs/spikes/REALISTIC_WEAPONS.md",
    "docs/spikes/ANIMATION_FEEL.md",
    "docs/spikes/REALISTIC_AUDIO.md",
    "docs/spikes/RENDERING_PERFORMANCE.md",
]
REQUIRED_AGENT_LINKS = [
    "docs/design/NEXT_ERA_CARRYOVER.md",
    "docs/design/WW1_QUALITY_STANDARDS.md",
    "docs/design/WW1_VERTICAL_SLICE.md",
    "docs/design/ww1_standards.json",
    "docs/design/MULTI_ERA_ARCHITECTURE.md",
    "docs/design/MULTI_ERA_DROP_IN_GUIDE.md",
    "docs/design/MERCENARY_AND_SECTION_WORK.md",
    "docs/design/PLAYTEST_ROADMAP.md",
]


def _load_manifest(repo_root: Path) -> Dict[str, Any]:
    return json.loads((repo_root / STANDARDS_PATH).read_text(encoding="utf-8"))


def validate_standards(repo_root: Path | None = None) -> Dict[str, Any]:
    root = repo_root or REPO_ROOT
    errors: List[str] = []

    manifest_path = root / STANDARDS_PATH
    if not manifest_path.is_file():
        return {"ok": False, "errors": [f"missing {STANDARDS_PATH}"], "summary": {}}
    try:
        data = _load_manifest(root)
    except (OSError, json.JSONDecodeError) as exc:
        return {"ok": False, "errors": [f"invalid {STANDARDS_PATH}: {exc}"], "summary": {}}

    def expect(condition: bool, message: str) -> None:
        if not condition:
            errors.append(message)

    expect(data.get("schema") == "janus-era-standards-v1", "schema must be janus-era-standards-v1")
    expect(data.get("era_id") == "ww1", "era_id must be ww1")
    expect(
        data.get("status") == "adopted-standards-implementation-pending",
        "standards status must truthfully say implementation pending",
    )

    multi_era = data.get("multi_era", {})
    expect(isinstance(multi_era, dict) and bool(multi_era), "missing multi_era block")
    if isinstance(multi_era, dict):
        expect(
            multi_era.get("architecture_doc") == "docs/design/MULTI_ERA_ARCHITECTURE.md",
            "multi_era architecture_doc must point at the canonical multi-era doc",
        )
        expect(
            multi_era.get("drop_in_guide") == "docs/design/MULTI_ERA_DROP_IN_GUIDE.md",
            "multi_era drop_in_guide must point at the drop-in guide",
        )
        expect(
            multi_era.get("era_profiles_path") == "game/data/era_profiles.json",
            "multi_era era_profiles_path must point at game/data/era_profiles.json",
        )
        expect(
            multi_era.get("profiles_schema") == "janus-era-profiles-v1",
            "multi_era profiles_schema must be janus-era-profiles-v1",
        )
        expect(
            multi_era.get("profile_schema") == "janus-era-profile-v1",
            "multi_era profile_schema must be janus-era-profile-v1",
        )
        expect(bool(multi_era.get("default_era")), "multi_era default_era must be set")
        expect(
            multi_era.get("company_persistent_across_eras") is True,
            "multi_era must keep the company persistent across eras",
        )
        expect(
            multi_era.get("hardcoded_era_ids_in_shared_components_allowed") is False,
            "shared components must not hardcode era ids",
        )
        expect(
            isinstance(multi_era.get("next_save_schema"), int) and multi_era.get("next_save_schema", 0) >= 4,
            "multi_era next_save_schema must be at least 4",
        )
        profiles_path = root / str(multi_era.get("era_profiles_path", ""))
        if not profiles_path.is_file():
            errors.append(f"missing multi-era profile registry {multi_era.get('era_profiles_path')}")
        else:
            try:
                profiles = json.loads(profiles_path.read_text(encoding="utf-8"))
            except (OSError, json.JSONDecodeError) as exc:
                errors.append(f"invalid multi-era profile registry: {exc}")
            else:
                expect(
                    profiles.get("schema") == multi_era.get("profiles_schema"),
                    "era_profiles.json schema does not match multi_era manifest",
                )
                expect(
                    profiles.get("default_era") == multi_era.get("default_era"),
                    "era_profiles.json default_era does not match multi_era manifest",
                )

    mercenary = data.get("mercenary_section_work", {})
    expect(isinstance(mercenary, dict) and bool(mercenary), "missing mercenary_section_work block")
    if isinstance(mercenary, dict):
        expect(
            mercenary.get("design_doc") == "docs/design/MERCENARY_AND_SECTION_WORK.md",
            "mercenary_section_work design_doc must point at the canonical design doc",
        )
        expect(
            mercenary.get("roadmap_doc") == "docs/design/PLAYTEST_ROADMAP.md",
            "mercenary_section_work roadmap_doc must point at the playtest roadmap",
        )
        expect(
            mercenary.get("status") == "signed-off-design-implementation-pending",
            "mercenary_section_work status must say signed-off design implementation pending",
        )
        expect(mercenary.get("save_schema") == 4, "mercenary_section_work save_schema must be 4")
        expect(
            mercenary.get("save_schema_id") == "janus-company-v1",
            "mercenary_section_work save_schema_id must be janus-company-v1",
        )
        expect(
            mercenary.get("save_migration_policy") == "hard-reset-no-migration",
            "mercenary_section_work save policy must be hard-reset-no-migration",
        )
        expect(mercenary.get("roster_size") == 3, "mercenary_section_work roster_size must be 3")
        expect(mercenary.get("deployed_per_player") == 1, "mercenary_section_work deployed_per_player must be 1")
        expect(mercenary.get("max_traits") == 3, "mercenary_section_work max_traits must be 3")
        expect(mercenary.get("max_positives") == 2, "mercenary_section_work max_positives must be 2")
        expect(mercenary.get("max_bonded_mods") == 2, "mercenary_section_work max_bonded_mods must be 2")
        expect(
            mercenary.get("capability_modifier_clamp") == [0.75, 1.25],
            "mercenary_section_work capability_modifier_clamp must be [0.75, 1.25]",
        )
        expect(mercenary.get("universal_patterns") == 10, "mercenary_section_work universal_patterns must be 10")
        expect(mercenary.get("ww1_patterns") == 8, "mercenary_section_work ww1_patterns must be 8")
        expect(mercenary.get("capability_domains") == 14, "mercenary_section_work capability_domains must be 14")
        expect(mercenary.get("mod_families") == 6, "mercenary_section_work mod_families must be 6")
        expect(
            mercenary.get("kit_tiers") == ["issue", "veteran", "signature"],
            "mercenary_section_work kit_tiers must be issue/veteran/signature",
        )
        for key in ("kit_tier_odds_free", "kit_tier_odds_notice"):
            odds = mercenary.get(key, [])
            expect(
                isinstance(odds, list) and len(odds) == 3 and abs(sum(x for x in odds if isinstance(x, (int, float))) - 1.0) < 0.001,
                f"mercenary_section_work {key} must be 3 odds summing to 1",
            )
        expect(
            mercenary.get("kit_tier_odds_free") == [0.6, 0.32, 0.08],
            "mercenary_section_work free kit tier odds must be 60/32/8",
        )
        expect(
            mercenary.get("kit_tier_odds_notice") == [0.2, 0.5, 0.3],
            "mercenary_section_work notice kit tier odds must be 20/50/30",
        )
        expect(
            mercenary.get("signature_max_total_gain") == 0.2,
            "mercenary_section_work signature_max_total_gain must be 0.20",
        )
        expect(
            mercenary.get("signature_max_single_domain_gain") == 1,
            "mercenary_section_work signature_max_single_domain_gain must be 1",
        )
        tiers = mercenary.get("recruit_tiers", {})
        expect(isinstance(tiers, dict), "mercenary_section_work recruit_tiers must be an object")
        if isinstance(tiers, dict):
            expect(
                set(tiers) == {"founder", "volunteer", "contractor", "specialist", "renowned"},
                "mercenary_section_work recruit_tiers must define the five canonical tiers",
            )
            expected_costs = {"founder": 0, "volunteer": 0, "contractor": 40, "specialist": 80, "renowned": 140}
            expected_pos = {"founder": 1, "volunteer": 1, "contractor": 1, "specialist": 2, "renowned": 2}
            expected_mod = {"founder": 0, "volunteer": 0, "contractor": 0.1, "specialist": 0.35, "renowned": 1.0}
            for tier_id, cost in expected_costs.items():
                tier = tiers.get(tier_id, {}) if isinstance(tiers.get(tier_id), dict) else {}
                expect(tier.get("cost") == cost, f"mercenary_section_work {tier_id} cost must be {cost}")
                expect(tier.get("positives") == expected_pos[tier_id], f"mercenary_section_work {tier_id} positives must be {expected_pos[tier_id]}")
                expect(
                    tier.get("starting_mod_chance") == expected_mod[tier_id],
                    f"mercenary_section_work {tier_id} starting_mod_chance must be {expected_mod[tier_id]}",
                )
        for key, value in (
            ("notice_limit_per_cycle", 1),
            ("notice_candidates", 2),
            ("free_intake_candidates", 3),
            ("starting_ledger", 120),
            ("standard_fee", 120),
            ("hard_fee", 180),
            ("optional_bonus", 30),
            ("wound_treatment", 15),
            ("death_gratuity", 15),
            ("fit_max_health", 100),
            ("wounded_max_health", 70),
            ("veteran_pension_cap", 40),
            ("legend_pension_cap", 150),
            ("benevolent_fund_increment", 25),
            ("deed_count", 13),
            ("legend_min_extractions", 3),
            ("legend_min_distinct_deeds", 3),
            ("legend_min_notable_deeds", 1),
            ("abandon_downed_hold_s", 3),
            ("canonical_crew_tasks", 9),
            ("session_protocol", 4),
        ):
            expect(mercenary.get(key) == value, f"mercenary_section_work {key} must be {value}")
        expect(
            mercenary.get("legacy_fixture_costs") == [40, 60, 80],
            "mercenary_section_work legacy_fixture_costs must be [40, 60, 80]",
        )
        expect(
            mercenary.get("retirement_paths") == ["keep_serving", "veteran", "legend"],
            "mercenary_section_work retirement_paths must be keep_serving/veteran/legend",
        )
        revive = mercenary.get("revive", {})
        expect(
            isinstance(revive, dict)
            and revive.get("capability") == "aid"
            and revive.get("min_effective_aid") == 2
            and revive.get("channel_s") == 4.0
            and revive.get("trait_channel_s") == 3.0
            and revive.get("hp_cost") == 25
            and revive.get("heal") == 50
            and revive.get("bleed_out_s") == 30
            and revive.get("self_revive") is False,
            "mercenary_section_work revive block must match the signed aid capability/channel/HP/bleed rules",
        )
        expect(
            mercenary.get("scaling_player_counts") == [1, 2, 3, 4, 5, 6, 7],
            "mercenary_section_work scaling_player_counts must cover 1..7",
        )
        expect(
            set(mercenary.get("scaling_levers", []))
            == {"enemy_counts", "active_lanes", "frontage", "extra_sites"},
            "mercenary_section_work scaling_levers must be counts/lanes/frontage/sites only",
        )
        expect(
            set(mercenary.get("scaling_forbids", []))
            == {"enemy_hp", "enemy_accuracy", "enemy_damage", "telegraph_timing"},
            "mercenary_section_work scaling_forbids must forbid HP/accuracy/damage/telegraph scaling",
        )
        expect(
            mercenary.get("crew_tasks_per_era_range") == [8, 9],
            "mercenary_section_work crew_tasks_per_era_range must be [8, 9]",
        )
        expect(
            mercenary.get("field_stores_persisted") is False,
            "mercenary_section_work field stores must not persist",
        )
        expect(mercenary.get("tabs") == ["deploy", "section", "lan"], "mercenary_section_work tabs must be deploy/section/lan")
        expect(mercenary.get("hall_global_across_eras") is True, "mercenary_section_work hall must be global across eras")
        expect(mercenary.get("hall_stacking_perks") is False, "mercenary_section_work Hall must not stack perks")
        expect(mercenary.get("paid_real_money") is False, "mercenary_section_work must forbid paid real-money")
        rejected = mercenary.get("rejected_mechanics", [])
        for mechanic in (
            "levels", "xp", "skill_trees", "class_locks", "class_capacities",
            "rarity_labels", "shared_stash", "gear_shop", "per_mission_kit_assembly", "paid_real_money",
        ):
            expect(mechanic in rejected, f"mercenary_section_work must reject {mechanic}")
        for relative in list(mercenary.get("source_spikes", [])) + list(mercenary.get("source_prototypes", [])):
            expect((root / relative).is_file(), f"missing mercenary_section_work source {relative}")
        expect(len(mercenary.get("source_spikes", [])) >= 5, "mercenary_section_work must index the five follow-up spikes")

    gate0 = data.get("gate0_decisions", {})
    expect(gate0.get("status") == "recorded", "Gate 0 decisions must be recorded")
    for key in (
        "setting", "player_sides", "map_reused_by_both_sides", "side_selectable_contracts",
        "janus_framing", "visual_bar", "art_pipeline", "save_policy", "movement_mode",
        "solo_viability", "slice_scope", "ww2_disposition", "gas_policy", "spend_policy",
        "tooling_policy",
    ):
        expect(bool(gate0.get(key)), f"missing Gate 0 decision {key}")
    expect(gate0.get("movement_mode") == "heavy_simulation", "movement decision must be heavy_simulation")
    expect(gate0.get("save_policy", "").startswith("hard reset"), "save decision must be hard reset")
    expect(gate0.get("ww2_disposition", "").startswith("delete"), "WW2 content decision must be delete")
    expect("deferred" in gate0.get("gas_policy", "").lower(), "gas decision must be deferred first slice")
    movement = data.get("movement", {})
    expect(movement.get("mode") == "heavy_simulation", "movement block must be heavy_simulation")
    expect(movement.get("stamina_limited_sprint") is True, "heavy simulation requires stamina-limited sprint")
    expect(movement.get("sprint_while_aiming") is False, "heavy simulation disables sprint while aiming")
    expect(movement.get("sprint_while_crouched") is False, "heavy simulation disables sprint while crouched")
    expect(movement.get("jump_enabled") is True, "playtest movement decision enables a grounded jump")
    expect(movement.get("walk_speed_m_s", 99) <= movement.get("sprint_speed_m_s", 0), "movement speeds inconsistent")
    expect(
        0.28 <= movement.get("capsule_radius_m", 0.0) <= 0.32,
        "movement capsule radius must stay in the 0.28-0.32 m playtest band",
    )
    expect(
        movement.get("capsule_radius_m") == 0.3 and movement.get("capsule_diameter_m") == 0.6,
        "movement capsule must be 0.30 m radius / 0.60 m diameter",
    )
    expect(movement.get("floor_snap_m") == 0.35, "movement floor snap must stay 0.35 m")
    expect(movement.get("max_floor_angle_deg") == 46.0, "movement max floor angle must stay 46 deg")
    expect(0.45 <= movement.get("step_height_m", 0.0) <= 0.55, "step height must stay in 0.45-0.55 m")
    expect(movement.get("max_stamina", 0.0) >= 150.0, "sprint stamina must be comfortable for playtest")
    expect(0.0 < movement.get("sprint_drain_per_s", 0.0) <= 10.0, "sprint drain must give a long sprint")
    expect(movement.get("sprint_recovery_per_s", 0.0) >= 15.0, "sprint recovery must be brisk")
    expect(0.0 < movement.get("sprint_exhaust_cooldown_s", 9.0) <= 1.2, "exhaustion cooldown must be short")
    expect(movement.get("sprint_min_start_stamina", 0.0) == 5.0, "sprint restart threshold must be 5")
    expect(movement.get("max_stamina", 0.0) / max(movement.get("sprint_drain_per_s", 1.0), 0.001) >= 18.0, "full sprint must last at least 18 s")
    jump_apex = movement.get("jump_apex_m", 0.0)
    expect(0.85 <= jump_apex <= 1.1, "grounded jump apex must clear low steps without clearing trench walls")
    expect(movement.get("jump_velocity_m_s", 0.0) > 0.0 and movement.get("jump_gravity_m_s2", 0.0) > 0.0, "jump velocity/gravity must be positive")
    expect(
        abs(
            movement.get("jump_velocity_m_s", 0.0) ** 2
            / (2.0 * max(movement.get("jump_gravity_m_s2", 1.0), 0.001))
            - jump_apex
        ) <= 0.01,
        "jump apex must match velocity/gravity",
    )
    expect(jump_apex > movement.get("step_height_m", 0.0), "jump must reach above step height")
    expect(jump_apex < 2.0, "jump must not clear 2.3 m trench walls")
    expect(movement.get("jump_coyote_s", 0.0) > 0.0 and movement.get("jump_buffer_s", 0.0) > 0.0, "jump coyote/buffer timers required")
    expect(movement.get("upper_level_walkable") is True, "upper trench/parapet level must stay walkable")
    expect(movement.get("step_off_ledges_allowed") is True, "players must be able to step off ledges into trenches")
    safe_fall = movement.get("fall_safe_height_m", 0.0)
    expect(1.4 <= safe_fall <= 2.2, "safe fall height must sit in the 1.4-2.2 m band")
    expect(1.0 <= movement.get("fall_damage_per_m", 0.0) <= 30.0, "fall damage per metre out of range")
    expect(20.0 <= movement.get("fall_damage_max", 0.0) <= 80.0, "fall damage cap out of range")
    expect(
        movement.get("fall_damage_min_health") == 1.0,
        "fall damage must leave at least 1 health (never directly down/kill)",
    )
    expect(movement.get("crouch_mode") == "hold", "playtest-3 crouch must be hold-to-crouch")
    expect(movement.get("crouch_eye_height_m") == 1.15, "crouch eye height must stay 1.15 m")
    expect(movement.get("stand_eye_height_m") == 1.6, "stand eye height must stay 1.60 m")
    expect(movement.get("crouch_requires_clearance_to_stand") is True, "standing from crouch must require clearance")
    expect(movement.get("peek_enabled") is True, "trench peek stance must be enabled")
    expect(
        2.7 <= movement.get("peek_eye_height_m", 0.0) <= 3.2,
        "peek eye height must clear the ~5.8 m sandbag parapet from the trench floor",
    )
    expect(0.0 < movement.get("peek_forward_lean_m", 0.0) <= 0.35, "peek forward lean out of range")
    expect(movement.get("peek_lateral_lean_m", 0.0) >= 0.0, "peek lateral lean must be non-negative")
    expect(0.08 <= movement.get("peek_transition_s", 0.0) <= 0.3, "peek transition out of range")
    expect(movement.get("peek_exposes_player") is True, "peeking must expose the player to enemy fire")
    expect(movement.get("peek_requires_clearance") is True, "peek must respect overhead clearance")
    expect(movement.get("peek_blocks_sprint") is True, "peeking must block sprint")
    expect(bool(gate0.get("movement_playtest_update", "")), "Gate 0 movement playtest revision must be recorded")

    fairness = data.get("combat_fairness", {})
    expect(isinstance(fairness, dict) and bool(fairness), "missing combat_fairness block")
    if isinstance(fairness, dict):
        discovery = fairness.get("enemy_discovery_delay_s", [])
        expect(
            isinstance(discovery, list) and len(discovery) == 2 and discovery[0] >= 0.6 and discovery[1] <= 1.5 and discovery[0] <= discovery[1],
            "enemy discovery/reaction delay must stay in the 0.6-1.5 s band",
        )
        settle = fairness.get("enemy_aim_settle_s", [])
        expect(
            isinstance(settle, list) and len(settle) == 2 and 0.5 <= settle[0] <= settle[1] <= 2.0,
            "enemy aim settle ramp range invalid",
        )
        expect(0.0 < fairness.get("enemy_first_shot_miss_mult", 0.0) <= 0.5, "first-shot accuracy penalty required")
        expect(0.0 < fairness.get("enemy_aim_floor", 0.0) <= 0.25, "aim floor out of range")
        expect(0.0 < fairness.get("enemy_suppression_accuracy_mult", 1.0) < 1.0, "suppression must reduce accuracy")
        expect(fairness.get("enemy_no_same_frame_lethal") is True, "no same-frame lethal enemy hits allowed")
        expect(fairness.get("enemy_requires_discovery_before_fire") is True, "enemies must discover before firing")
        warnings = fairness.get("first_contact_warnings", [])
        expect(isinstance(warnings, list) and len(warnings) >= 3, "first-contact warning cues required")
        expect(fairness.get("garrison_player_range_m", 0.0) >= 150.0, "garrison must cover No Man's Land")
        expect(fairness.get("garrison_fire_settle_s", 0.0) > 0.0, "garrison fire settle required")
        expect(0.0 < fairness.get("garrison_player_hit_cap", 0.0) <= 0.35, "garrison long-range hit cap out of range")
        expect(fairness.get("garrison_single_shot_boundary") == "resolve_incoming_shot", "enemy shots must share one resolution boundary")

    zones = data.get("mission_zones", {})
    expect(isinstance(zones, dict) and bool(zones), "missing mission_zones block")
    if isinstance(zones, dict):
        hold = zones.get("defense_hold_radius_m", {})
        expect(isinstance(hold, dict), "mission_zones defense_hold_radius_m must be an object")
        if isinstance(hold, dict):
            for role in ("front_bay_1", "front_bay_2", "front_traverse", "front_strongpoint"):
                radius = hold.get(role, 0.0)
                expect(10.0 <= radius <= 20.0, f"defense hold radius for {role} must be 10-20 m")
            expect(
                hold.get("front_strongpoint", 0.0) >= hold.get("front_bay_1", 0.0),
                "strongpoint hold zone must be at least as large as a fire bay zone",
            )
        expect(0.0 <= zones.get("zone_grace_m", 99.0) <= 1.0, "zone grace margin must stay <= 1 m")
        expect(zones.get("enemy_breach_seconds") == 3.0, "enemy breach time must stay 3 s")
        sector_path = root / "game" / "data" / "ww1" / "sector_ancre_juniper.json"
        expect(sector_path.is_file(), "missing sector data for mission_zones validation")
        if sector_path.is_file():
            try:
                sector = json.loads(sector_path.read_text(encoding="utf-8"))
            except (OSError, json.JSONDecodeError) as exc:
                errors.append(f"invalid sector data for mission_zones: {exc}")
            else:
                nodes = sector.get("trench_nodes", [])
                for node in nodes:
                    if not isinstance(node, dict):
                        continue
                    role = str(node.get("role", ""))
                    radius_value = float(node.get("radius_m", 0.0))
                    if role in hold and isinstance(hold, dict):
                        expect(
                            abs(radius_value - float(hold.get(role, -1.0))) <= 1e-6,
                            f"trench node {node.get('id')} radius_m must match mission_zones defense_hold_radius_m",
                        )
                    assault_map = zones.get("assault_node_radius_m", {})
                    if isinstance(assault_map, dict) and role in assault_map:
                        expect(
                            abs(radius_value - float(assault_map.get(role, -1.0))) <= 1e-6,
                            f"trench node {node.get('id')} radius_m must match mission_zones assault_node_radius_m",
                        )

        expect(
            zones.get("spawn_anchor_role") == "rear_staging",
            "mission_zones spawn_anchor_role must be rear_staging",
        )
        expect(
            float(zones.get("spawn_behind_front_min_m", 0.0)) >= 25.0,
            "mission_zones spawn must sit at least 25 m behind the front line",
        )
        expect(
            zones.get("extraction_anchor_role") == "rear_staging"
            and zones.get("extraction_side_selector") == "own",
            "mission_zones extraction anchor must be own rear_staging",
        )
        expect(
            4.0 <= float(zones.get("extraction_radius_m", 0.0)) <= 20.0,
            "mission_zones extraction radius must be 4-20 m",
        )
        expect(
            zones.get("extraction_required_for_victory") is True,
            "mission_zones extraction must be required for victory",
        )
        expect(
            zones.get("extraction_trigger_phase") == "relief",
            "mission_zones extraction must trigger during relief",
        )
        missions_path = root / "game" / "data" / "ww1" / "missions_ww1.json"
        expect(missions_path.is_file(), "missing mission data for mission_zones validation")
        if missions_path.is_file():
            try:
                missions_doc = json.loads(missions_path.read_text(encoding="utf-8"))
            except (OSError, json.JSONDecodeError) as exc:
                errors.append(f"invalid mission data for mission_zones: {exc}")
            else:
                for mid, mission in (missions_doc.get("missions", {}) or {}).items():
                    if not isinstance(mission, dict):
                        continue
                    expect(
                        mission.get("spawn_role") == zones.get("spawn_anchor_role"),
                        f"mission {mid} spawn_role must match mission_zones spawn_anchor_role",
                    )
                    ex = mission.get("extraction_anchor", {})
                    if isinstance(ex, dict):
                        expect(
                            ex.get("role") == zones.get("extraction_anchor_role")
                            and ex.get("side_selector") == zones.get("extraction_side_selector"),
                            f"mission {mid} extraction_anchor must match mission_zones",
                        )
                        expect(
                            abs(float(ex.get("radius_m", -1.0)) - float(zones.get("extraction_radius_m", -2.0))) <= 1e-6,
                            f"mission {mid} extraction radius must match mission_zones",
                        )

    ambient = data.get("ambient_battle", {})
    expect(isinstance(ambient, dict) and bool(ambient), "missing ambient_battle block")
    if isinstance(ambient, dict):
        expect(ambient.get("enabled") is True, "ambient battle layer must be enabled")
        friendly_n = int(ambient.get("friendly_actors", 0))
        enemy_n = int(ambient.get("enemy_actors", 0))
        trench_garrison = int(ambient.get("enemy_trench_garrison_actors", 0))
        ridge_garrison = int(ambient.get("enemy_ridge_outpost_actors", 0))
        total_actors = friendly_n + enemy_n
        expect(20 <= total_actors <= 32, "ambient battle actor count must stay in the 20-32 budget")
        expect(friendly_n >= 12 and friendly_n >= enemy_n, "ambient battle must be friendly-rear weighted")
        expect(enemy_n >= 8, "ambient battle needs opposing presence across NML and trenches")
        expect(int(ambient.get("rear_friendly_actors", 0)) >= 10, "ambient battle needs rear/spawn friendly NPCs")
        expect(int(ambient.get("nml_enemy_actors", 0)) >= 3, "ambient battle needs NML/opposing-line enemy activity")
        expect(6 <= trench_garrison <= 12, "opposing trench garrison must have 6-12 riflemen")
        expect(ridge_garrison >= 2 and trench_garrison + ridge_garrison == enemy_n, "enemy garrison split invalid")
        expect(float(ambient.get("actor_update_far_hz", 0.0)) <= 12.0 and float(ambient.get("actor_update_far_hz", 0.0)) > 0.0, "ambient far-actor update throttle must be <= 12 Hz")
        expect(10.0 <= float(ambient.get("actor_update_near_distance_m", 0.0)) <= 35.0, "ambient near full-rate actor radius must stay 10-35 m")
        expect(float(ambient.get("actor_update_near_hz", 99.0)) <= 20.0, "ambient near-actor update rate must be <= 20 Hz")
        expect(float(ambient.get("actor_lod_near_max_m", 99.0)) <= 35.0, "ambient near LOD1 radius must stay <= 35 m")
        expect(ambient.get("friendly_ambient_damage_to_player") is False, "friendly ambient actors must never damage the player")
        expect(ambient.get("enemy_garrison_damage_to_player") is True, "opposing trench garrison must be able to damage an exposed player")
        expect(ambient.get("enemy_garrison_killable") is True, "opposing trench garrison must be killable")
        expect(ambient.get("enemy_garrison_uses_shared_shot_boundary") is True, "garrison shots must use the shared incoming-shot boundary")
        expect(ambient.get("enemy_garrison_duck_after_shot") is True, "garrison must duck after firing")
        expect(ambient.get("enemy_garrison_relocates") is True, "garrison must relocate when unengaged")
        expect(ambient.get("enemy_garrison_suppressible") is True, "garrison must be suppressible")
        expect(ambient.get("counts_as_mission_enemy") is False, "ambient/garrison actors must not count as mission enemies")
        expect(ambient.get("affects_objectives") is False, "ambient/garrison actors must not affect objectives")
        expect(ambient.get("affects_wave_or_probe_counts") is False, "ambient/garrison actors must not affect wave/probe counts")
        expect(int(ambient.get("distant_tracer_pool", 0)) >= 8, "distant tracer pool too small")
        expect(int(ambient.get("distant_flash_pool", 0)) >= 8, "distant flash pool too small")
        for key in ("distant_shell_interval_s", "distant_tracer_interval_s", "ambient_burst_gap_s", "ambient_shot_gap_s"):
            span = ambient.get(key, [])
            expect(
                isinstance(span, list) and len(span) == 2 and 0.0 < span[0] <= span[1],
                f"ambient_battle {key} must be an increasing positive range",
            )

    ballistics = data.get("ballistics", {})
    expect(isinstance(ballistics, dict) and bool(ballistics), "missing ballistics block")
    if isinstance(ballistics, dict):
        expect(
            ballistics.get("model") == "linear_drag_constant_gravity",
            "ballistics model must document linear drag + constant gravity",
        )
        expect(
            abs(float(ballistics.get("gravity_mps2", 0.0)) - 9.81) <= 1e-6,
            "ballistics gravity must be 9.81 m/s^2",
        )
        expect(
            float(ballistics.get("zero_range_m", 0.0)) == 0.0,
            "ballistics zero_range_m must be 0 (bore-aligned aim)",
        )
        expect(
            1.0 <= float(ballistics.get("max_substep_travel_m", 0.0)) <= 12.0,
            "ballistics substep travel cap must be 1-12 m",
        )
        expect(
            64 <= int(ballistics.get("projectile_pool", 0)) <= 256,
            "projectile pool must be pooled within 64-256",
        )
        expect(
            int(ballistics.get("projectile_pool", 0)) == int(ballistics.get("projectile_trail_pool", -1)),
            "projectile trail pool must match projectile pool",
        )
        weapons_block = ballistics.get("weapons", {})
        expect(isinstance(weapons_block, dict) and bool(weapons_block), "ballistics weapons must be an object")
        weapons_path = root / "game" / "data" / "weapons.json"
        expect(weapons_path.is_file(), "missing weapons.json for ballistics validation")
        if weapons_path.is_file() and isinstance(weapons_block, dict):
            try:
                weapons = json.loads(weapons_path.read_text(encoding="utf-8"))
            except (OSError, json.JSONDecodeError) as exc:
                errors.append(f"invalid weapons data for ballistics: {exc}")
            else:
                for wid, spec in weapons_block.items():
                    w = weapons.get(wid, {})
                    if not isinstance(w, dict) or not isinstance(spec, dict):
                        errors.append(f"ballistics weapon {wid} missing from weapons.json")
                        continue
                    expect(
                        abs(float(w.get("bullet_speed", -1.0)) - float(spec.get("muzzle_velocity_mps", -2.0))) <= 1e-6,
                        f"ballistics weapon {wid} muzzle velocity must match weapons.json bullet_speed",
                    )
                    expect(
                        abs(float(w.get("bullet_drag", -1.0)) - float(spec.get("drag_per_second", -2.0))) <= 1e-6,
                        f"ballistics weapon {wid} drag must match weapons.json bullet_drag",
                    )
                    expect(
                        abs(float(w.get("bullet_gravity", -1.0)) - 9.81) <= 1e-6,
                        f"ballistics weapon {wid} gravity must match weapons.json",
                    )
                    expect(
                        abs(float(w.get("projectile_lifetime", -1.0)) - float(spec.get("projectile_lifetime_s", -2.0))) <= 1e-6,
                        f"ballistics weapon {wid} lifetime must match weapons.json",
                    )
                    expect(
                        abs(float(w.get("projectile_range", -1.0)) - float(spec.get("projectile_range_m", -2.0))) <= 1e-6,
                        f"ballistics weapon {wid} range must match weapons.json",
                    )
                    expect(
                        float(w.get("zero_range_m", 0.0)) == float(spec.get("zero_range_m", 0.0)),
                        f"ballistics weapon {wid} zero range must match weapons.json",
                    )
                roster = (data.get("vertical_slice", {}) or {}).get("weapon_roster", [])
                for wid in ("smle_no1_mk3", "gewehr_98", "webley_mk6", "luger_p08", "lewis_gun", "mg08_15"):
                    expect(wid in weapons_block, f"ballistics missing {wid}")
                expect(isinstance(roster, list) and len(roster) >= 10, "vertical_slice weapon roster missing")

    frame = data.get("frame_budget_ms", {})
    gpu_parts = (
        frame.get("terrain_and_shadows", 0)
        + frame.get("props_kit_ruins", 0)
        + frame.get("characters_weapons_fx_ui", 0)
    )
    expect(gpu_parts <= frame.get("gpu_typical_max", 0), "GPU sub-budgets exceed gpu_typical_max")
    expect(
        frame.get("gpu_typical_max", 0) + frame.get("gpu_headroom_min", 0)
        <= frame.get("target", 0) + 0.01,
        "gpu_typical_max + gpu_headroom_min exceeds frame target",
    )
    expect(frame.get("p95_max", 99) <= 20.0, "p95 frame budget must stay near 60 fps")
    expect(frame.get("cpu_physics_tick_max", 99) <= frame.get("cpu_typical_max", 0), "physics budget exceeds CPU budget")
    expect(frame.get("mission_ready_warm_s_max", 99) <= frame.get("mission_ready_cold_s_max", 0), "warm load target exceeds cold")

    render = data.get("render_budget", {})
    draws = render.get("draw_calls", {})
    expect(draws.get("main_pass_typical", 999) <= draws.get("main_pass_hard", 0), "main-pass draw target exceeds hard cap")
    expect(draws.get("total_avg_high", 999) <= draws.get("total_peak_high", 0), "High draw avg exceeds peak")
    expect(draws.get("total_peak_low", 999) <= draws.get("total_peak_medium", 0), "Low draw peak exceeds Medium")
    expect(draws.get("total_peak_medium", 999) <= draws.get("total_peak_high", 0), "Medium draw peak exceeds High")
    expect(render.get("primitives", {}).get("typical_max", 1) <= render.get("primitives", {}).get("peak_max", 0), "primitive typical exceeds peak")
    expect(render.get("primitives", {}).get("peak_max", 0) <= 2500000, "primitive peak cap too high")
    vram = render.get("texture_vram_mb", {})
    expect(vram.get("textures_max", 1) <= vram.get("process_total_max", 0), "texture VRAM exceeds process VMEM")
    expect(vram.get("terrain_max", 1) <= vram.get("textures_max", 0), "terrain VRAM exceeds texture VRAM")
    expect(render.get("nodes", {}).get("scene_tree_max", 99999) <= 2500, "scene tree cap too high")
    materials = render.get("materials", {})
    expect(1 <= materials.get("world_palette_max", 0) <= 50, "world material palette cap must be 1..50")
    lookdev = render.get("lookdev", {})
    expect(lookdev.get("ground_overlay_layers_allowed") == 0, "lookdev ground overlay layers must be 0")
    expect(5 <= lookdev.get("mesh_instances_max", 0) <= 8, "lookdev mesh instance cap must preserve the 5-mesh terrain baseline")
    shadows = render.get("shadows", {})
    expect(shadows.get("high_atlas_px") == 2048, "default High sun shadow atlas must be 2048")
    expect(shadows.get("high_splits", 9) <= 2, "default High sun shadow splits must be <=2")
    expect(shadows.get("ultra_atlas_px") == 4096, "Ultra shadow atlas should be 4096")
    render_json = json.dumps(render)
    expect("3000" not in render_json, "render budget must not keep 3000-node world graph target")

    terrain = data.get("terrain", {})
    expect(terrain.get("heightmap_resolution_m") == 0.5, "terrain heightmap resolution must be 0.5 m")
    expect(terrain.get("heightmap_bits") == 16, "terrain heightmap must be 16-bit")
    expect(terrain.get("shader_texture_samples_max", 99) <= 8, "terrain shader sample cap must be <=8")
    expect(terrain.get("fragment_fbm_allowed") is False, "terrain fragment fbm must be disallowed")
    expect(terrain.get("transparent_ground_overlay_layers_allowed") == 0, "transparent ground overlay layers must be 0")
    expect(terrain.get("runtime_texture_max_px", 9999) <= 2048, "terrain runtime textures must stay <=2K")
    expect(terrain.get("ssil_ssr_sdfgi_default") is False, "SSIL/SSR/SDFGI must be off by default")
    expect(terrain.get("synchronous_world_build_allowed") is False, "synchronous world builds must be disallowed")
    expect(
        terrain.get("material_layers_hero_2k", 99) + terrain.get("material_layers_secondary_1k_max", 99)
        <= terrain.get("material_layers_total_max", 0),
        "terrain material layer totals inconsistent",
    )
    expect(terrain.get("terrain_tris_typical_max", 1) <= terrain.get("terrain_tris_worst_max", 0), "terrain typical tris exceed worst cap")
    expect(terrain.get("trench_kit", {}).get("visible_multimesh_instances_max", 99999) <= 8000, "visible MultiMesh cap too high")
    expect(1 <= terrain.get("trench_kit", {}).get("material_slots_per_module_max", 0) <= 4, "kit material slot cap invalid")

    chars = data.get("characters", {})
    expect(chars.get("skeleton_bones_min", 0) <= chars.get("skeleton_bones_max", 0), "character bone range invalid")
    expect(chars.get("finger_bones") == 30, "character rig must reserve 30 finger bones")
    expect(chars.get("skeleton_bones_min", 0) >= 50, "character skeleton minimum too low")
    expect(chars.get("weights_per_vertex_max") == 4, "character skin weights must be capped at 4")
    lod0 = chars.get("lod0_tris_target", [])
    expect(len(lod0) == 2 and lod0[0] <= lod0[1] <= chars.get("lod0_tris_hard_cap", 0), "character LOD0 target invalid")
    expect(chars.get("lod0_tris_hard_cap", 999999) <= 40000, "character LOD0 hard cap too high")
    lods = chars.get("lod_tris", {})
    expect(lods.get("lod1", [999, 0])[1] < lod0[1], "character LOD1 target must reduce triangles")
    expect(lods.get("lod2", [999, 0])[1] < lods.get("lod1", [0, 999])[0], "character LOD2 target must reduce triangles")
    expect(lods.get("lod3_or_impostor", [0, 0])[1] <= 2500, "character far LOD too heavy")
    expect(chars.get("material_slots_target_max", 99) <= chars.get("material_slots_hard_max", 0), "character material target exceeds cap")
    expect(chars.get("material_slots_hard_max", 99) <= 4, "character material hard cap too high")
    expect(chars.get("roster_texture_vram_mib_max", 9999) <= 120, "character roster texture VRAM cap too high")
    expect(chars.get("full_rate_animation_actors_max", 99) <= 12, "too many full-rate animated actors")
    arms = chars.get("first_person_arms_tris_target", [])
    expect(len(arms) == 2 and arms[1] <= chars.get("first_person_arms_tris_hard_cap", 0), "FP arm triangle budget invalid")

    weapons = data.get("weapons", {})
    hero = weapons.get("hero_lod0_tris_target", [])
    expect(len(hero) == 2 and hero[0] <= hero[1] <= weapons.get("hero_lod0_tris_hard_cap", 0), "weapon hero triangle budget invalid")
    expect(weapons.get("hero_lod0_tris_hard_cap", 999999) <= 45000, "weapon hero hard cap too high")
    expect(weapons.get("lod1_tris", [99999, 0])[1] < hero[0], "weapon LOD1 not below hero LOD0")
    expect(weapons.get("world_lod_tris", [99999, 0])[1] < weapons.get("lod1_tris", [0, 99999])[0], "weapon world LOD not below LOD1")
    expect(weapons.get("material_slots_max", 99) <= 2, "hero weapon material slot cap must be <=2")
    expect(weapons.get("procedural_obj_hero_allowed") is False, "procedural OBJ hero weapons must be disallowed")
    expect(hero[1] + arms[1] <= weapons.get("first_person_assembly_tris_target_max", 0), "FP assembly target sum inconsistent")
    expect(
        weapons.get("hero_lod0_tris_hard_cap", 0) + chars.get("first_person_arms_tris_hard_cap", 0)
        <= weapons.get("first_person_assembly_tris_hard_cap", 0),
        "FP assembly hard cap inconsistent with weapon + arm hard caps",
    )
    expect(len(weapons.get("required_part_nodes", [])) >= 5, "weapon moving-part node contract incomplete")
    expect(len(weapons.get("required_sockets", [])) >= 6, "weapon socket contract incomplete")

    animation = data.get("animation", {})
    expect(animation.get("clip_fps") == 30, "animation clips should be authored at 30 fps")
    expect(animation.get("tracks_per_clip_max", 999) <= 100, "clip track cap too high")
    expect(animation.get("animation_cpu_ms_max", 99) <= 1.0, "animation CPU budget too high")
    expect(animation.get("gameplay_timing_authority") == "pure-deterministic-rules", "gameplay timing authority must be pure rules")
    expect(animation.get("timer_only_action_completion_allowed") is False, "timer-only actions must be disallowed")
    expect(animation.get("timer_only_actions_allowed") is None, "unexpected legacy animation key")
    for key in ("ads_raise_s", "bolt_cycle_s"):
        bounds = animation.get(key, [])
        expect(len(bounds) == 2 and bounds[0] <= bounds[1], f"invalid animation timing range {key}")
    expect(animation.get("foot_slide_m_max", 99) <= 0.05, "foot slide tolerance too loose")

    audio = data.get("audio", {})
    expect(audio.get("sample_rate_hz") == 48000, "audio sample rate must be 48 kHz")
    expect(audio.get("bit_depth") == 16, "one-shot bit depth must be 16-bit")
    expect(audio.get("one_shot_channels") == 1, "3D one-shots must be mono")
    expect(audio.get("bed_format") == "stereo-ogg-vorbis", "ambience beds must be stereo OGG Vorbis")
    expect(audio.get("storage_budget_mb", 0) <= 60, "audio storage budget must stay <=60 MB")
    p0 = audio.get("p0_storage_mb", [])
    expect(len(p0) == 2 and p0[1] <= audio.get("storage_budget_mb", 0), "P0 audio budget exceeds total")
    expect(audio.get("master_true_peak_dbtp_max", 0) <= -1.0, "master true peak must be <=-1 dBTP")
    expect(audio.get("voices_3d_max", 999) <= 64, "3D voice cap too high")
    expect(audio.get("concurrent_streams_max", 999) <= 80, "concurrent stream cap too high")
    expect(audio.get("synthetic_sine_ui_tones_allowed") is False, "synthetic sine UI tones must be disallowed")
    mix = audio.get("mix_profile", {})
    expect(isinstance(mix, dict), "audio.mix_profile must be an object")
    if isinstance(mix, dict):
        for key in ("master_trim_db", "music_trim_db", "sfx_trim_db", "ambient_trim_db", "ui_trim_db"):
            value = mix.get(key)
            expect(isinstance(value, (int, float)) and -18.0 <= float(value) <= 0.0 and float(value) < 0.0, f"audio mix trim {key} must be in -18..0 dB")
        sub = mix.get("bus_trims_db", {})
        expect(isinstance(sub, dict), "audio.mix_profile.bus_trims_db must be an object")
        if isinstance(sub, dict):
            for key in ("SFX.Weapons", "SFX.Explosions", "SFX.Foley", "SFX.Impacts", "SFX.DistantBattle", "Occluded"):
                value = sub.get(key)
                expect(isinstance(value, (int, float)) and -18.0 <= float(value) <= 0.0 and float(value) < 0.0, f"audio mix sub-bus trim {key} must be in -18..0 dB")
        lowpass = mix.get("lowpass_hz", {})
        expect(isinstance(lowpass, dict) and float(lowpass.get("SFX.DistantBattle", 0.0)) <= 1600.0, "distant battle bus must be low-passed")
        beds = mix.get("trench_constant_beds", 0)
        expect(isinstance(beds, int) and 0 <= beds <= 5, "trench_constant_beds must be an int in 0..5")
        expect(mix.get("trench_detail_emitters") == 2, "trench mission must run 2 soft detail emitters")
        for key in ("distant_artillery_interval_s", "distant_battle_interval_s"):
            bounds = mix.get(key, [])
            expect(isinstance(bounds, list) and len(bounds) == 2 and 2.0 <= float(bounds[0]) <= float(bounds[1]) <= 60.0, f"audio mix {key} range invalid")
        expect(float(mix.get("max_event_random_volume_db", 99.0)) <= 0.5, "event random volume jitter too wide")
        expect(float(mix.get("max_event_random_pitch_pct", 99.0)) <= 1.2, "event random pitch jitter too wide")
    feel = data.get("weapon_feel", {})
    expect(isinstance(feel, dict), "weapon_feel must be an object")
    if isinstance(feel, dict):
        for key in ("ads_eye_relief_m", "ads_screen_offset_max_pct_viewport", "ads_live_align_error_max_m", "ads_live_align_angle_max_deg"):
            value = feel.get(key)
            expect(isinstance(value, (int, float)) and float(value) > 0.0, f"weapon_feel {key} must be positive")
        expect(float(feel.get("ads_screen_offset_max_pct_viewport", 99.0)) <= 2.0, "ADS screen alignment tolerance too loose")
        for key in ("hip_forward_yaw_max_deg", "hip_forward_pitch_max_deg", "hip_cant_max_deg", "sprint_forward_yaw_max_deg"):
            value = feel.get(key)
            expect(isinstance(value, (int, float)) and 1.0 <= float(value) <= 20.0, f"weapon_feel {key} out of range")
        expect(float(feel.get("sprint_forward_pitch_max_deg", 1.0)) < 0.0, "sprint pose must be lowered")

    licensing = data.get("licensing", {})
    expect("CC0-1.0" in licensing.get("default_allowed", []), "CC0 must be default allowed license")
    expect("Public Domain" in licensing.get("default_allowed", []), "public domain must be allowed")
    expect(licensing.get("provenance_manifest_required") is True, "provenance manifest must be required")
    expect(licensing.get("new_runtime_dependencies_allowed") is False, "new runtime deps must be disallowed")

    for spike in data.get("source_spikes", []):
        expect((root / spike).is_file(), f"missing spike report {spike}")
    for spike in REQUIRED_SPIKES:
        expect(spike in data.get("source_spikes", []), f"manifest missing spike {spike}")
        expect((root / spike).is_file(), f"missing required spike {spike}")

    for relative, terms in REQUIRED_DOCS.items():
        path = root / relative
        if not path.is_file():
            errors.append(f"missing standards doc {relative}")
            continue
        text = path.read_text(encoding="utf-8")
        for term in terms:
            expect(term.lower() in text.lower(), f"{relative} missing required section/term {term!r}")
        expect(STANDARDS_PATH in text, f"{relative} must reference {STANDARDS_PATH}")

    agents_path = root / "AGENTS.md"
    if agents_path.is_file():
        agents_text = agents_path.read_text(encoding="utf-8")
        for link in REQUIRED_AGENT_LINKS:
            expect(link in agents_text, f"AGENTS.md must reference {link}")
    else:
        errors.append("missing AGENTS.md")

    vs = data.get("vertical_slice", {})
    expect(vs.get("map_reused_by_both_sides") is True, "vertical slice must reuse map for both sides")
    expect(vs.get("side_selectable_contracts") is True, "vertical slice must support side-selectable contracts")
    expect(len(vs.get("player_sides", [])) >= 2, "vertical slice must support British and German player sides")
    expect(vs.get("gas_in_first_slice") is False, "gas must be deferred from first slice")
    expect(vs.get("ww2_content_policy") == "delete", "WW2 content policy must be delete")
    expect(vs.get("save_policy") == "hard_reset", "save policy must be hard_reset")
    gates = data.get("quality_gates", [])
    expect(len(gates) >= 6, "at least six quality gates required")
    for gate in gates:
        expect(bool(gate.get("id")) and bool(gate.get("criteria")), "quality gate missing id/criteria")

    summary = {
        "spikes": len(data.get("source_spikes", [])),
        "gates": len(gates),
        "era": data.get("era_id", ""),
    }
    return {"ok": not errors, "errors": errors, "summary": summary}


def main() -> int:
    result = validate_standards(REPO_ROOT)
    if not result["ok"]:
        for error in result["errors"]:
            print(f"FAIL {error}")
        return 1
    summary = result["summary"]
    print(
        f"PASS next-era standards validation (era={summary['era']}, "
        f"spikes={summary['spikes']}, gates={summary['gates']})"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
