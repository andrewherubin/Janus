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
    assert movement["capsule_radius_m"] == 0.4
    assert movement["floor_snap_m"] == 0.35
    assert movement["max_floor_angle_deg"] == 46.0
    assert movement["ads_raise_s"] == [0.30, 0.42]
    assert "playtest" in gate0["movement_playtest_update"].lower()
    vs = data["vertical_slice"]
    assert vs["player_sides"] == ["british_commonwealth", "german_empire"]
    assert vs["gas_in_first_slice"] is False


def test_validator_rejects_inconsistent_budget_and_missing_docs(tmp_path):
    shutil.copytree(REPO_ROOT / "docs/design", tmp_path / "docs/design")
    shutil.copytree(REPO_ROOT / "docs/spikes", tmp_path / "docs/spikes")
    shutil.copy(REPO_ROOT / "AGENTS.md", tmp_path / "AGENTS.md")
    manifest_path = tmp_path / "docs/design/ww1_standards.json"
    data = json.loads(manifest_path.read_text(encoding="utf-8"))
    data["frame_budget_ms"]["gpu_typical_max"] = 25.0
    data["multi_era"]["company_persistent_across_eras"] = False
    manifest_path.write_text(json.dumps(data, indent=2), encoding="utf-8")
    (tmp_path / "docs/design/WW1_VERTICAL_SLICE.md").unlink()
    result = standards.validate_standards(tmp_path)
    assert not result["ok"]
    joined = " | ".join(result["errors"])
    assert "gpu_typical_max" in joined
    assert "company persistent across eras" in joined
    assert "WW1_VERTICAL_SLICE.md" in joined or "missing standards doc" in joined
