"""Tests for the adopted WW1 next-era carryover and quality/LOD standards."""

from __future__ import annotations

import json
import shutil
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[4]
TOOLS_DIR = REPO_ROOT / "tools"
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import validate_standards as standards  # noqa: E402


def _manifest() -> dict:
    return json.loads((REPO_ROOT / "docs/design/ww1_standards.json").read_text(encoding="utf-8"))


def test_next_era_manifest_docs_and_spikes_validate():
    result = standards.validate_standards(REPO_ROOT)
    assert result["ok"], result["errors"]
    assert result["summary"]["era"] == "ww1"
    assert result["summary"]["spikes"] == 7
    assert result["summary"]["gates"] >= 6
    for relative in standards.REQUIRED_SPIKES:
        assert (REPO_ROOT / relative).is_file()


def test_manifest_encodes_reconciled_performance_and_lod_limits():
    data = _manifest()
    frame = data["frame_budget_ms"]
    assert frame["target"] == 16.67
    assert frame["gpu_typical_max"] == 13.5
    assert (
        frame["terrain_and_shadows"]
        + frame["props_kit_ruins"]
        + frame["characters_weapons_fx_ui"]
        <= frame["gpu_typical_max"]
    )
    terrain = data["terrain"]
    assert terrain["heightmap_resolution_m"] == 0.5
    assert terrain["shader_texture_samples_max"] <= 8
    assert terrain["transparent_ground_overlay_layers_allowed"] == 0
    assert terrain["ssil_ssr_sdfgi_default"] is False
    assert terrain["trench_kit"]["material_slots_per_module_max"] <= 4
    render = data["render_budget"]
    assert 1 <= render["materials"]["world_palette_max"] <= 50
    assert render["lookdev"]["ground_overlay_layers_allowed"] == 0
    assert render["lookdev"]["mesh_instances_max"] >= 5
    chars = data["characters"]
    assert chars["finger_bones"] == 30
    assert chars["lod0_tris_hard_cap"] <= 40000
    assert chars["material_slots_hard_max"] <= 4
    weapons = data["weapons"]
    assert weapons["hero_lod0_tris_hard_cap"] <= 45000
    assert weapons["material_slots_max"] == 2
    assert weapons["procedural_obj_hero_allowed"] is False
    audio = data["audio"]
    assert audio["sample_rate_hz"] == 48000
    assert audio["storage_budget_mb"] <= 60
    assert audio["synthetic_sine_ui_tones_allowed"] is False
    assert data["licensing"]["provenance_manifest_required"] is True
    assert data["licensing"]["new_runtime_dependencies_allowed"] is False
    multi_era = data["multi_era"]
    assert multi_era["era_profiles_path"] == "game/data/era_profiles.json"
    assert multi_era["profiles_schema"] == "janus-era-profiles-v1"
    assert multi_era["profile_schema"] == "janus-era-profile-v1"
    assert multi_era["company_persistent_across_eras"] is True
    assert multi_era["hardcoded_era_ids_in_shared_components_allowed"] is False
    assert multi_era["next_save_schema"] >= 4
    assert (REPO_ROOT / multi_era["architecture_doc"]).is_file()
    assert (REPO_ROOT / multi_era["drop_in_guide"]).is_file()
    gate0 = data["gate0_decisions"]
    assert gate0["status"] == "recorded"
    assert gate0["movement_mode"] == "heavy_simulation"
    assert gate0["map_reused_by_both_sides"] is True
    assert gate0["side_selectable_contracts"] is True
    assert gate0["save_policy"].startswith("hard reset")
    assert gate0["ww2_disposition"].startswith("delete")
    assert "deferred" in gate0["gas_policy"].lower()
    movement = data["movement"]
    assert movement["sprint_while_aiming"] is False
    assert movement["sprint_while_crouched"] is False
    assert movement["jump_enabled"] is True
    assert movement["stamina_limited_sprint"] is True
    assert movement["max_stamina"] == 180.0
    assert movement["sprint_drain_per_s"] == 9.0
    assert movement["sprint_recovery_per_s"] == 18.0
    assert movement["sprint_exhaust_cooldown_s"] == 1.0
    assert movement["sprint_min_start_stamina"] == 5.0
    assert movement["max_stamina"] / movement["sprint_drain_per_s"] >= 18.0
    assert 0.85 <= movement["jump_apex_m"] <= 1.1
    assert movement["jump_apex_m"] > movement["step_height_m"]
    assert movement["step_height_m"] == 0.55
    assert movement["capsule_radius_m"] == 0.3
    assert movement["capsule_diameter_m"] == 0.6
    assert movement["floor_snap_m"] == 0.35
    assert movement["max_floor_angle_deg"] == 46.0
    assert movement["upper_level_walkable"] is True
    assert movement["step_off_ledges_allowed"] is True
    assert movement["fall_safe_height_m"] == 1.8
    assert movement["fall_damage_per_m"] == 14.0
    assert movement["fall_damage_max"] == 60.0
    assert movement["fall_damage_min_health"] == 1.0
    assert movement["ads_raise_s"] == [0.30, 0.42]
    assert movement["crouch_mode"] == "hold"
    assert movement["stand_eye_height_m"] == 1.60
    assert movement["crouch_eye_height_m"] == 1.15
    assert movement["crouch_requires_clearance_to_stand"] is True
    assert movement["peek_enabled"] is True
    assert 2.7 <= movement["peek_eye_height_m"] <= 3.2
    assert movement["peek_exposes_player"] is True
    assert movement["peek_requires_clearance"] is True
    assert movement["peek_blocks_sprint"] is True
    assert "playtest" in gate0["movement_playtest_update"].lower()
    fairness = data["combat_fairness"]
    assert fairness["enemy_discovery_delay_s"] == [0.60, 1.50]
    assert fairness["enemy_first_shot_miss_mult"] <= 0.5
    assert fairness["enemy_no_same_frame_lethal"] is True
    assert fairness["enemy_requires_discovery_before_fire"] is True
    assert len(fairness["first_contact_warnings"]) >= 3
    assert fairness["garrison_player_range_m"] >= 150.0
    assert fairness["garrison_single_shot_boundary"] == "resolve_incoming_shot"
    zones = data["mission_zones"]
    assert zones["defense_hold_radius_m"]["front_strongpoint"] == 15.0
    assert zones["defense_hold_radius_m"]["front_bay_1"] == 12.0
    assert zones["defense_hold_radius_m"]["front_traverse"] == 10.0
    assert zones["spawn_anchor_role"] == "rear_staging"
    assert zones["extraction_anchor_role"] == "rear_staging"
    assert zones["extraction_required_for_victory"] is True
    assert zones["extraction_radius_m"] == 9.0
    ambient = data["ambient_battle"]
    assert ambient["enabled"] is True
    assert ambient["friendly_actors"] == 18
    assert ambient["enemy_actors"] == 10
    assert ambient["friendly_actors"] + ambient["enemy_actors"] == 28
    assert ambient["rear_friendly_actors"] == 12
    assert ambient["nml_enemy_actors"] == 4
    assert ambient["enemy_trench_garrison_actors"] == 6
    assert ambient["enemy_ridge_outpost_actors"] == 4
    assert ambient["enemy_trench_garrison_actors"] + ambient["enemy_ridge_outpost_actors"] == ambient["enemy_actors"]
    assert ambient["actor_update_far_hz"] <= 12.0
    assert ambient["actor_update_near_distance_m"] <= 35.0
    assert ambient["damage_to_player"] is True
    assert ambient["friendly_ambient_damage_to_player"] is False
    assert ambient["enemy_garrison_damage_to_player"] is True
    assert ambient["enemy_garrison_killable"] is True
    assert ambient["enemy_garrison_uses_shared_shot_boundary"] is True
    assert ambient["enemy_garrison_suppressible"] is True
    assert ambient["enemy_garrison_duck_after_shot"] is True
    assert ambient["enemy_garrison_relocates"] is True
    assert ambient["garrison_respawn_s"] == [10.0, 16.0]
    assert ambient["garrison_player_facing_cos"] == 0.25
    assert "combat_fairness" in data
    assert data["ballistics"]["projectile_pool"] == 128
    assert ambient["counts_as_mission_enemy"] is False
    assert ambient["affects_objectives"] is False
    ballistics = data["ballistics"]
    assert ballistics["model"] == "linear_drag_constant_gravity"
    assert ballistics["gravity_mps2"] == 9.81
    assert ballistics["zero_range_m"] == 0.0
    assert ballistics["projectile_pool"] == 128
    assert ballistics["projectile_trail_pool"] == 128
    assert ballistics["weapons"]["smle_no1_mk3"]["muzzle_velocity_mps"] == 744.0
    assert ballistics["weapons"]["gewehr_98"]["muzzle_velocity_mps"] == 878.0
    assert 180.0 <= ballistics["weapons"]["webley_mk6"]["muzzle_velocity_mps"] <= 250.0
    vs = data["vertical_slice"]
    assert vs["player_sides"] == ["british_commonwealth", "german_empire"]
    assert vs["gas_in_first_slice"] is False


def test_manifest_encodes_signed_mercenary_section_work_contract():
    data = _manifest()
    mercenary = data["mercenary_section_work"]
    assert mercenary["status"] == "signed-off-design-implementation-pending"
    assert mercenary["design_doc"] == "docs/design/MERCENARY_AND_SECTION_WORK.md"
    assert mercenary["roadmap_doc"] == "docs/design/PLAYTEST_ROADMAP.md"
    assert mercenary["save_schema"] == 4
    assert mercenary["save_schema_id"] == "janus-company-v1"
    assert mercenary["save_migration_policy"] == "hard-reset-no-migration"
    assert mercenary["roster_size"] == 3
    assert mercenary["deployed_per_player"] == 1
    assert mercenary["max_traits"] == 3
    assert mercenary["max_positives"] == 2
    assert mercenary["max_bonded_mods"] == 2
    assert mercenary["capability_modifier_clamp"] == [0.75, 1.25]
    assert mercenary["universal_patterns"] == 10
    assert mercenary["ww1_patterns"] == 8
    assert mercenary["capability_domains"] == 14
    assert mercenary["mod_families"] == 6
    assert mercenary["kit_tiers"] == ["issue", "veteran", "signature"]
    assert mercenary["signature_max_total_gain"] == 0.20
    assert mercenary["signature_max_single_domain_gain"] == 1
    assert mercenary["kit_tier_odds_free"] == [0.60, 0.32, 0.08]
    assert mercenary["kit_tier_odds_notice"] == [0.20, 0.50, 0.30]
    tiers = mercenary["recruit_tiers"]
    assert set(tiers) == {"founder", "volunteer", "contractor", "specialist", "renowned"}
    assert {k: v["cost"] for k, v in tiers.items()} == {
        "founder": 0, "volunteer": 0, "contractor": 40, "specialist": 80, "renowned": 140,
    }
    assert {k: v["positives"] for k, v in tiers.items()} == {
        "founder": 1, "volunteer": 1, "contractor": 1, "specialist": 2, "renowned": 2,
    }
    assert mercenary["starting_ledger"] == 120
    assert (mercenary["standard_fee"], mercenary["hard_fee"], mercenary["optional_bonus"]) == (120, 180, 30)
    assert (mercenary["wound_treatment"], mercenary["death_gratuity"]) == (15, 15)
    assert (mercenary["veteran_pension_cap"], mercenary["legend_pension_cap"]) == (40, 150)
    assert mercenary["legacy_fixture_costs"] == [40, 60, 80]
    assert mercenary["benevolent_fund_increment"] == 25
    assert mercenary["deed_count"] == 13
    assert (mercenary["legend_min_extractions"], mercenary["legend_min_distinct_deeds"], mercenary["legend_min_notable_deeds"]) == (3, 3, 1)
    revive = mercenary["revive"]
    assert (revive["channel_s"], revive["trait_channel_s"], revive["hp_cost"], revive["heal"], revive["bleed_out_s"]) == (4.0, 3.0, 25, 50, 30)
    assert revive["self_revive"] is False
    assert mercenary["abandon_downed_hold_s"] == 3
    assert mercenary["scaling_player_counts"] == [1, 2, 3, 4, 5, 6, 7]
    assert set(mercenary["scaling_levers"]) == {"enemy_counts", "active_lanes", "frontage", "extra_sites"}
    assert mercenary["crew_tasks_per_era_range"] == [8, 9]
    assert mercenary["canonical_crew_tasks"] == 9
    assert mercenary["field_stores_persisted"] is False
    assert mercenary["session_protocol"] == 4
    assert mercenary["tabs"] == ["deploy", "section", "lan"]
    assert mercenary["hall_global_across_eras"] is True
    assert mercenary["hall_stacking_perks"] is False
    assert mercenary["paid_real_money"] is False
    for relative in mercenary["source_spikes"] + mercenary["source_prototypes"]:
        assert (REPO_ROOT / relative).is_file(), relative
    for doc in (mercenary["design_doc"], mercenary["roadmap_doc"]):
        assert (REPO_ROOT / doc).is_file(), doc


def test_validator_rejects_inconsistent_budget_and_missing_docs(tmp_path):
    shutil.copytree(REPO_ROOT / "docs/design", tmp_path / "docs/design")
    shutil.copytree(REPO_ROOT / "docs/spikes", tmp_path / "docs/spikes")
    shutil.copy(REPO_ROOT / "AGENTS.md", tmp_path / "AGENTS.md")
    manifest_path = tmp_path / "docs/design/ww1_standards.json"
    data = json.loads(manifest_path.read_text(encoding="utf-8"))
    data["frame_budget_ms"]["gpu_typical_max"] = 25.0
    data["multi_era"]["company_persistent_across_eras"] = False
    data["mercenary_section_work"]["max_traits"] = 4
    data["mercenary_section_work"]["revive"]["self_revive"] = True
    manifest_path.write_text(json.dumps(data, indent=2), encoding="utf-8")
    (tmp_path / "docs/design/WW1_VERTICAL_SLICE.md").unlink()
    result = standards.validate_standards(tmp_path)
    assert not result["ok"]
    joined = " | ".join(result["errors"])
    assert "gpu_typical_max" in joined
    assert "company persistent across eras" in joined
    assert "max_traits" in joined
    assert "revive" in joined
    assert "WW1_VERTICAL_SLICE.md" in joined or "missing standards doc" in joined
