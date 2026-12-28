"""Map changed repository paths to deterministic, scoped test commands.

The mapping is intentionally transparent and conservative: known source,
content, tool, asset and documentation paths select their focused Python and
GDScript tests, while unrecognized paths fall back to full suites. Static
``python tools/dev.py verify`` checks are always recommended for any change.
"""

from __future__ import annotations

import json
import subprocess
from dataclasses import dataclass
from pathlib import Path
from typing import Dict, Iterable, List, Optional, Sequence, Set, Tuple

GODOT_TEST_DIRS: Tuple[str, ...] = (
    "tests/unit",
    "tests/integration",
    "tests/regression",
    "tests/e2e",
)

PYTEST_ROOTS: Tuple[str, ...] = ("game/tests/unit", "game/tests/integration")

CORE_PY_TESTS = (
    "game/tests/unit/core",
    "game/tests/integration/core",
)

CONTENT_PY_TESTS = (
    "game/tests/unit/content",
    "game/tests/integration/content",
)

CORE_GD_TESTS = (
    "tests/unit/combat_overhaul_test.gd",
    "tests/unit/enemy_squad_ai_test.gd",
    "tests/unit/mission_rules_test.gd",
    "tests/unit/company_v4_rules_test.gd",
    "tests/unit/company_v4_rules_test.gd",
    "tests/unit/session_net_test.gd",
    "tests/unit/ww1_python_parity_test.gd",
)

UI_SHELL_GD_TESTS = (
    "tests/unit/bootstrap_smoke_test.gd",
    "tests/unit/onboarding_help_test.gd",
    "tests/unit/profile_diagnostics_test.gd",
    "tests/unit/settings_accessibility_test.gd",
    "tests/unit/company_ui_v4_test.gd",
    "tests/unit/company_ui_v4_test.gd",
    "tests/unit/ui_theme_test.gd",
    "tests/unit/ww1_ui_theme_test.gd",
)

MISSION_GD_TESTS = (
    "tests/unit/battlefield_test.gd",
    "tests/unit/enemy_squad_ai_test.gd",
    "tests/unit/environment_assets_test.gd",
    "tests/unit/game_state_test.gd",
    "tests/unit/map_elevation_test.gd",
    "tests/unit/map_grounding_geometry_density_test.gd",
    "tests/unit/map_liveliness_test.gd",
    "tests/unit/map_site_layout_test.gd",
    "tests/unit/mission_assault_defense_test.gd",
    "tests/unit/mission_audio_test.gd",
    "tests/unit/mission_graphics_test.gd",
    "tests/unit/mission_hud_test.gd",
    "tests/unit/mission_input_test.gd",
    "tests/unit/mission_performance_test.gd",
    "tests/unit/mission_realism_test.gd",
    "tests/unit/mission_revive_parity_test.gd",
    "tests/unit/mission_rules_test.gd",
    "tests/unit/mission_world_realism_test.gd",
)

PREVIEW_GD_TESTS = (
    "tests/unit/character_asset_library_test.gd",
    "tests/unit/character_materials_test.gd",
    "tests/unit/mercenary_model_preview_test.gd",
    "tests/unit/company_ui_v4_test.gd",
    "tests/unit/mercenary_visuals_test.gd",
    "tests/unit/ww1_ui_theme_test.gd",
)

RULES_GD_TEST_MAP: Dict[str, Tuple[str, ...]] = {
    "audio_rules.gd": ("tests/unit/audio_manager_test.gd", "tests/unit/audio_rules_test.gd"),
    "battlefield_rules.gd": ("tests/unit/battlefield_test.gd",),
    "combat_ballistics.gd": (
        "tests/unit/combat_overhaul_test.gd",
        "tests/unit/combat_rules_test.gd",
        "tests/unit/projectile_ballistics_test.gd",
    ),
    "combat_rules.gd": (
        "tests/unit/combat_overhaul_test.gd",
        "tests/unit/combat_rules_test.gd",
    ),
    "contextual_help.gd": (
        "tests/unit/mission_hud_test.gd",
        "tests/unit/onboarding_help_test.gd",
    ),
    "contract_data.gd": (
        "tests/unit/contract_mission_binding_test.gd",
        "tests/unit/game_state_test.gd",
        "tests/unit/game_state_test.gd",
    ),
    "contract_rules.gd": (
        "tests/unit/contract_mission_binding_test.gd",
        "tests/unit/strategic_map_test.gd",
        "tests/unit/company_ui_v4_test.gd",
    ),
    "enemy_ai_rules.gd": ("tests/unit/enemy_combat_test.gd", "tests/unit/enemy_squad_ai_test.gd"),
    "enemy_combat_rules.gd": ("tests/unit/enemy_combat_test.gd", "tests/unit/enemy_squad_ai_test.gd"),
    "era_profile.gd": ("tests/unit/era_profiles_test.gd", "tests/unit/era_theme_tokens_test.gd"),
    "era_registry.gd": ("tests/unit/era_profiles_test.gd", "tests/unit/era_theme_tokens_test.gd"),
    "identity_rules.gd": (
        "tests/unit/mercenary_identity_test.gd",
        "tests/unit/company_ui_v4_test.gd",
        "tests/unit/ww1_ui_theme_test.gd",
    ),
    "loading_rules.gd": ("tests/unit/loading_screen_test.gd",),
    "map_liveliness_rules.gd": ("tests/unit/map_liveliness_test.gd",),
    "mercenary_data.gd": (
        "tests/unit/game_state_test.gd",
        "tests/unit/mercenary_identity_test.gd",
        "tests/unit/company_ui_v4_test.gd",
    ),
    "mission_input.gd": ("tests/unit/mission_input_test.gd",),
    "mission_layout.gd": (
        "tests/unit/map_site_layout_test.gd",
        "tests/unit/mission_assault_defense_test.gd",
        "tests/unit/mission_world_realism_test.gd",
    ),
    "mission_rules.gd": (
        "tests/unit/contract_mission_binding_test.gd",
        "tests/unit/mission_assault_defense_test.gd",
        "tests/unit/mission_rules_test.gd",
    ),
    "movement_rules.gd": (
        "tests/unit/enemy_squad_ai_test.gd",
        "tests/unit/mission_realism_test.gd",
        "tests/unit/movement_controller_test.gd",
        "tests/unit/player_jump_test.gd",
    ),
    "objective_data.gd": (
        "tests/unit/mission_assault_defense_test.gd",
        "tests/unit/mission_rules_test.gd",
    ),
    "onboarding_rules.gd": ("tests/unit/onboarding_help_test.gd",),
    "progression_rules.gd": ("tests/unit/company_v4_rules_test.gd",),
    "roster_rules.gd": (
        "tests/unit/mercenary_identity_test.gd",
        "tests/unit/company_v4_rules_test.gd",
    ),
    "story_copy.gd": (
        "tests/unit/onboarding_help_test.gd",
        "tests/unit/profile_diagnostics_test.gd",
        "tests/unit/company_ui_v4_test.gd",
        "tests/unit/company_ui_v4_test.gd",
        "tests/unit/ww1_ui_theme_test.gd",
    ),
    "strategic_map_rules.gd": (
        "tests/unit/strategic_map_test.gd",
        "tests/unit/company_ui_v4_test.gd",
        "tests/unit/ww1_ui_theme_test.gd",
    ),
    "terrain_height.gd": ("tests/unit/battlefield_test.gd", "tests/unit/map_elevation_test.gd"),
    "view_motion_rules.gd": (
        "tests/unit/movement_controller_test.gd",
        "tests/unit/view_motion_test.gd",
    ),
    "weapon_data.gd": (
        "tests/unit/combat_rules_test.gd",
        "tests/unit/content_service_test.gd",
        "tests/unit/mission_hud_test.gd",
    ),
    "ww1_action_timeline.gd": (
        "tests/unit/ww1_action_timeline_test.gd",
        "tests/unit/ww1_feel_lab_fixture_test.gd",
        "tests/unit/ww1_feel_manip_runtime_test.gd",
        "tests/unit/ww1_python_parity_test.gd",
    ),
    "ww1_audio_rules.gd": (
        "tests/unit/ww1_audio_runtime_test.gd",
        "tests/unit/ww1_feel_audio_integration_test.gd",
    ),
    "ww1_movement_rules.gd": (
        "tests/unit/movement_controller_test.gd",
        "tests/unit/player_jump_test.gd",
        "tests/unit/ww1_python_parity_test.gd",
    ),
    "ww1_sector_rules.gd": ("tests/unit/ww1_python_parity_test.gd",),
    "ww1_terrain_field.gd": ("tests/unit/ww1_terrain_field_test.gd",),
}

UI_GD_TEST_MAP: Dict[str, Tuple[str, ...]] = {
    "battlefield_runtime.gd": (
        "tests/unit/battlefield_test.gd",
        "tests/unit/mission_performance_test.gd",
    ),
    "boot.gd": (
        "tests/unit/bootstrap_smoke_test.gd",
        "tests/unit/loading_screen_test.gd",
        "tests/unit/onboarding_help_test.gd",
        "tests/unit/company_ui_v4_test.gd",
        "tests/unit/updater_launcher_test.gd",
    ),
    "character_actor.gd": (
        "tests/unit/character_asset_library_test.gd",
        "tests/unit/mission_realism_test.gd",
        "tests/unit/model_assets_test.gd",
    ),
    "character_asset_library.gd": (
        "tests/unit/character_asset_library_test.gd",
        "tests/unit/character_materials_test.gd",
        "tests/unit/mercenary_model_preview_test.gd",
    ),
    "character_material_library.gd": (
        "tests/unit/character_asset_library_test.gd",
        "tests/unit/character_materials_test.gd",
    ),
    "command_backdrop.gd": (
        "tests/unit/company_ui_v4_test.gd",
        "tests/unit/ui_theme_test.gd",
        "tests/unit/ww1_ui_theme_test.gd",
    ),
    "command_emblem.gd": (
        "tests/unit/company_ui_v4_test.gd",
        "tests/unit/ui_theme_test.gd",
        "tests/unit/ww1_ui_theme_test.gd",
    ),
    "command_glyph.gd": (
        "tests/unit/company_ui_v4_test.gd",
        "tests/unit/ui_theme_test.gd",
        "tests/unit/ww1_ui_theme_test.gd",
    ),
    "era_theme_tokens.gd": (
        "tests/unit/era_profiles_test.gd",
        "tests/unit/era_theme_tokens_test.gd",
        "tests/unit/ww1_ui_theme_test.gd",
    ),
    "hub.gd": (
        "tests/unit/loading_screen_test.gd",
        "tests/unit/company_ui_v4_test.gd",
        "tests/unit/onboarding_help_test.gd",
        "tests/unit/profile_diagnostics_test.gd",
        "tests/unit/strategic_map_test.gd",
        "tests/unit/company_ui_v4_test.gd",
        "tests/unit/company_ui_v4_test.gd",
        "tests/unit/company_ui_v4_test.gd",
        "tests/unit/ww1_ui_theme_test.gd",
    ),
    "loading.gd": (
        "tests/unit/bootstrap_smoke_test.gd",
        "tests/unit/loading_screen_test.gd",
        "tests/unit/company_ui_v4_test.gd",
        "tests/unit/company_ui_v4_test.gd",
    ),
    "lobby.gd": (
        "tests/unit/loading_screen_test.gd",
        "tests/unit/session_net_test.gd",
        "tests/unit/company_ui_v4_test.gd",
        "tests/unit/company_ui_v4_test.gd",
        "tests/unit/company_ui_v4_test.gd",
    ),
    "lobby_panel.gd": (
        "tests/unit/loading_screen_test.gd",
        "tests/unit/session_net_test.gd",
        "tests/unit/company_ui_v4_test.gd",
        "tests/unit/company_ui_v4_test.gd",
        "tests/unit/company_ui_v4_test.gd",
    ),
    "map_liveliness_builder.gd": (
        "tests/unit/map_grounding_geometry_density_test.gd",
        "tests/unit/map_liveliness_test.gd",
        "tests/unit/mission_performance_test.gd",
        "tests/unit/mission_world_realism_test.gd",
    ),
    "mercenary_model_preview.gd": (
        "tests/unit/character_materials_test.gd",
        "tests/unit/mercenary_model_preview_test.gd",
        "tests/unit/mercenary_visuals_test.gd",
        "tests/unit/ww1_ui_theme_test.gd",
    ),
    "mercenary_portrait.gd": (
        "tests/unit/company_ui_v4_test.gd",
        "tests/unit/company_ui_v4_test.gd",
        "tests/unit/ww1_ui_theme_test.gd",
    ),
    "mission.gd": MISSION_GD_TESTS,
    "mission_hud.gd": (
        "tests/unit/mission_graphics_test.gd",
        "tests/unit/mission_hud_test.gd",
        "tests/unit/mission_input_test.gd",
        "tests/unit/company_ui_v4_test.gd",
    ),
    "onboarding_overlay.gd": (
        "tests/unit/onboarding_help_test.gd",
        "tests/unit/company_ui_v4_test.gd",
        "tests/unit/company_ui_v4_test.gd",
    ),
    "perf_overlay.gd": ("tests/unit/perf_overlay_test.gd",),
    "platform_bay.gd": (
        "tests/unit/mercenary_model_preview_test.gd",
        "tests/unit/company_ui_v4_test.gd",
        "tests/unit/company_ui_v4_test.gd",
        "tests/unit/ww1_ui_theme_test.gd",
    ),
    "profile.gd": (
        "tests/unit/onboarding_help_test.gd",
        "tests/unit/profile_diagnostics_test.gd",
        "tests/unit/settings_accessibility_test.gd",
        "tests/unit/company_ui_v4_test.gd",
    ),
    "results.gd": (
        "tests/unit/game_state_test.gd",
        "tests/unit/mission_assault_defense_test.gd",
        "tests/unit/company_ui_v4_test.gd",
        "tests/unit/company_ui_v4_test.gd",
    ),
    "settings.gd": (
        "tests/unit/onboarding_help_test.gd",
        "tests/unit/settings_accessibility_test.gd",
        "tests/unit/company_ui_v4_test.gd",
        "tests/unit/company_ui_v4_test.gd",
    ),
    "tactical_map.gd": (
        "tests/unit/strategic_map_test.gd",
        "tests/unit/company_ui_v4_test.gd",
        "tests/unit/ww1_ui_theme_test.gd",
    ),
    "ui_theme.gd": (
        "tests/unit/company_ui_v4_test.gd",
        "tests/unit/company_ui_v4_test.gd",
        "tests/unit/ui_theme_test.gd",
        "tests/unit/ww1_ui_theme_test.gd",
    ),
    "updater_launcher.gd": (
        "tests/unit/bootstrap_smoke_test.gd",
        "tests/unit/updater_launcher_test.gd",
    ),
    "viewmodel_rig.gd": (
        "tests/unit/ads_sight_picture_test.gd",
        "tests/unit/view_motion_test.gd",
        "tests/unit/viewmodel_quality_test.gd",
    ),
    "world_asset_library.gd": (
        "tests/unit/character_asset_library_test.gd",
        "tests/unit/environment_assets_test.gd",
        "tests/unit/model_assets_test.gd",
        "tests/unit/mission_world_realism_test.gd",
    ),
    "ww1_character_library.gd": (
        "tests/unit/character_asset_library_test.gd",
        "tests/unit/character_materials_test.gd",
        "tests/unit/mercenary_model_preview_test.gd",
        "tests/unit/mercenary_visuals_test.gd",
        "tests/unit/ww1_ui_theme_test.gd",
    ),
    "ww1_pocket_world.gd": (
        "tests/unit/environment_assets_test.gd",
        "tests/unit/ww1_terrain_field_test.gd",
    ),
    "ww1_soldier_poser.gd": (
        "tests/unit/character_materials_test.gd",
        "tests/unit/mercenary_model_preview_test.gd",
        "tests/unit/mercenary_visuals_test.gd",
        "tests/unit/ww1_ui_theme_test.gd",
    ),
}

APP_GD_TEST_MAP: Dict[str, Tuple[str, ...]] = {
    "audio_manager.gd": (
        "tests/unit/audio_manager_test.gd",
        "tests/unit/mission_audio_test.gd",
        "tests/unit/company_ui_v4_test.gd",
    ),
    "content_service.gd": (
        "tests/unit/content_service_test.gd",
        "tests/unit/contract_mission_binding_test.gd",
        "tests/unit/era_profiles_test.gd",
        "tests/unit/game_state_test.gd",
        "tests/unit/strategic_map_test.gd",
        "tests/unit/company_ui_v4_test.gd",
    ),
    "game_state.gd": (
        "tests/unit/game_state_test.gd",
        "tests/unit/game_state_test.gd",
        "tests/unit/loading_screen_test.gd",
        "tests/unit/onboarding_help_test.gd",
        "tests/unit/profile_diagnostics_test.gd",
        "tests/unit/save_service_test.gd",
        "tests/unit/settings_accessibility_test.gd",
        "tests/unit/company_ui_v4_test.gd",
    ),
    "net_smoke_driver.gd": ("tests/unit/session_net_test.gd",),
    "save_service.gd": (
        "tests/unit/game_state_test.gd",
        "tests/unit/profile_diagnostics_test.gd",
        "tests/unit/save_service_test.gd",
        "tests/unit/settings_accessibility_test.gd",
        "tests/unit/company_ui_v4_test.gd",
    ),
    "ww1_audio_runtime.gd": (
        "tests/unit/mission_audio_test.gd",
        "tests/unit/ww1_audio_runtime_test.gd",
        "tests/unit/ww1_feel_audio_integration_test.gd",
    ),
}

NET_GD_TEST_MAP: Dict[str, Tuple[str, ...]] = {
    "session_net.gd": (
        "tests/unit/loading_screen_test.gd",
        "tests/unit/session_net_test.gd",
        "tests/unit/company_ui_v4_test.gd",
    ),
}

TOOL_TEST_MAP: Dict[str, Tuple[str, ...]] = {
    "tools/playtest_check.py": ("game/tests/unit/tools/test_playtest_check.py",),
    "tools/check_architecture.py": ("game/tests/unit/tools/test_repo_guardrails.py",),
    "tools/validate_content.py": (
        "game/tests/unit/tools/test_repo_guardrails.py",
        "game/tests/unit/content",
        "game/tests/integration/content",
    ),
    "tools/validate_standards.py": (
        "game/tests/unit/tools/test_next_era_standards.py",
        "game/tests/unit/tools/test_repo_guardrails.py",
        "game/tests/unit/tools/test_ww1_perf_budgets.py",
    ),
    "tools/build_release.py": (
        "game/tests/unit/tools/test_build_release.py",
        "game/tests/unit/tools/test_release_docs.py",
    ),
    "tools/build_3d_assets.py": ("game/tests/unit/tools/test_build_3d_assets.py",),
    "tools/build_audio_assets.py": ("game/tests/unit/tools/test_build_audio_assets.py",),
    "tools/build_textures.py": ("game/tests/unit/tools/test_build_textures.py",),
    "tools/dev.py": (
        "game/tests/unit/tools/test_dev_tooling.py",
        "game/tests/unit/tools/test_playtest_check.py",
        "game/tests/unit/tools/test_release_docs.py",
    ),
    "tools/test_impact.py": ("game/tests/unit/tools/test_test_impact.py",),
    "tools/test_shards.py": ("game/tests/unit/tools/test_dev_tooling.py",),
    "tools/perf_probe.py": ("game/tests/unit/tools/test_perf_probe.py",),
    "tools/build_combat_parity_fixtures.py": (
        "game/tests/unit/core/test_combat_ballistics.py",
        "game/tests/unit/tools/test_repo_guardrails.py",
    ),
    "tools/build_ww1_parity_fixtures.py": (
        "game/tests/unit/core/test_ww1_parity_fixtures.py",
    ),
    "tools/ww1_audio/validate_audio_manifest.py": (
        "game/tests/unit/tools/test_ww1_audio_manifest.py",
    ),
    "tools/ww1_perf/validate_perf_budgets.py": (
        "game/tests/unit/tools/test_ww1_perf_budgets.py",
    ),
}

DOC_PY_TESTS = (
    "game/tests/unit/tools/test_release_docs.py",
    "game/tests/unit/tools/test_next_era_standards.py",
)


@dataclass(frozen=True)
class ImpactPlan:
    static: bool = True
    python_paths: Tuple[str, ...] = ()
    python_full: bool = False
    godot_files: Tuple[str, ...] = ()
    godot_full: bool = False
    harness: bool = False
    net_smoke: bool = False
    unknown_paths: Tuple[str, ...] = ()
    reasons: Tuple[str, ...] = ()


def _expand(repo_root: Optional[Path], candidates: Iterable[str]) -> List[str]:
    root = Path(repo_root) if repo_root is not None else None
    result: List[str] = []
    seen: Set[str] = set()
    for raw in candidates:
        entry = str(raw).replace("\\", "/")
        if root is None:
            expanded = [entry]
        else:
            candidate = root / entry
            if candidate.is_dir():
                expanded = [
                    path.relative_to(root).as_posix()
                    for path in sorted(candidate.rglob("*"))
                    if path.is_file()
                    and (
                        path.suffix == ".gd"
                        or (
                            path.suffix == ".py"
                            and (path.name.startswith("test_") or path.name.endswith("_test.py"))
                        )
                    )
                ]
            elif candidate.is_file():
                expanded = [entry]
            else:
                expanded = []
        for item in expanded:
            if item not in seen:
                seen.add(item)
                result.append(item)
    return sorted(result)


class _PlanBuilder:
    def __init__(self, repo_root: Optional[Path]) -> None:
        self.repo_root = repo_root
        self.static = False
        self.python: Set[str] = set()
        self.python_full = False
        self.godot: Set[str] = set()
        self.godot_full = False
        self.harness = False
        self.net_smoke = False
        self.unknown: Set[str] = set()
        self.reasons: List[str] = []

    def py(self, *candidates: str) -> None:
        self.python.update(_expand(self.repo_root, candidates))

    def gd(self, *candidates: str) -> None:
        self.godot.update(_expand(self.repo_root, candidates))

    def note(self, text: str) -> None:
        self.reasons.append(text)


def _map_tool(path: str, builder: _PlanBuilder) -> bool:
    if path in TOOL_TEST_MAP:
        builder.py(*TOOL_TEST_MAP[path])
        return True
    if path.startswith("tools/ww1_art/"):
        stem = Path(path).stem
        if "pocket" in stem:
            builder.py("game/tests/unit/tools/test_ww1_pocket.py")
            return True
        if "trench" in stem:
            builder.py("game/tests/unit/tools/test_ww1_perf_budgets.py")
            return True
        if "ww1_char" in stem or "ww1_weapon" in stem or stem in {"build_ww1_characters.py", "build_weapons.py"}:
            builder.py("game/tests/unit/tools/test_next_era_standards.py", "game/tests/unit/tools/test_ww1_perf_budgets.py")
            return True
        if stem.startswith(("ww1_", "build_", "validate_", "verify_", "fetch_", "render_")):
            builder.py("game/tests/unit/tools/test_next_era_standards.py")
            return True
    if path.startswith("tools/ww1_audio/"):
        builder.py("game/tests/unit/tools/test_ww1_audio_manifest.py")
        return True
    if path.startswith("tools/ww1_anim/"):
        builder.py("game/tests/unit/tools/test_ww1_anim_library.py")
        return True
    if path.startswith("tools/ww1_perf/"):
        builder.py("game/tests/unit/tools/test_ww1_perf_budgets.py")
        return True
    if path.startswith("tools/spikes/"):
        builder.py("game/tests/unit/tools/test_next_era_standards.py")
        return True
    if path == "tools/audio_spike_analysis.py":
        builder.py("game/tests/unit/tools/test_next_era_standards.py")
        return True
    if path == "tools/requirements.txt":
        builder.py("game/tests/unit/tools/test_repo_guardrails.py")
        return True
    if path.endswith(".py") and path.startswith("tools/"):
        builder.python_full = True
        builder.unknown.add(path)
        builder.note(f"{path}: unknown tool -> full Python suite")
        return True
    return False


def _map_assets(path: str, builder: _PlanBuilder) -> bool:
    if not path.startswith("game/assets/"):
        return False
    if path.startswith("game/assets/ww1/audio/"):
        builder.py(
            "game/tests/unit/tools/test_ww1_audio_manifest.py",
            "game/tests/unit/tools/test_build_audio_assets.py",
        )
        builder.gd(
            "tests/unit/audio_rules_test.gd",
            "tests/unit/mission_audio_test.gd",
            "tests/unit/ww1_audio_runtime_test.gd",
            "tests/unit/ww1_feel_audio_integration_test.gd",
        )
        return True
    if path.startswith("game/assets/ww1/animations/"):
        builder.py("game/tests/unit/tools/test_ww1_anim_library.py")
        builder.gd(
            "tests/unit/ww1_animation_library_test.gd",
            "tests/unit/ww1_anim_drill_test.gd",
            "tests/unit/ww1_feel_lab_fixture_test.gd",
        )
        return True
    if path.startswith("game/assets/ww1/pocket/"):
        builder.py("game/tests/unit/tools/test_ww1_pocket.py")
        builder.gd("tests/unit/ww1_terrain_field_test.gd")
        return True
    if path.startswith("game/assets/ww1/"):
        builder.py(
            "game/tests/unit/tools/test_next_era_standards.py",
            "game/tests/unit/tools/test_ww1_perf_budgets.py",
            "game/tests/unit/tools/test_ww1_anim_library.py",
        )
        builder.gd(
            "tests/unit/character_asset_library_test.gd",
            "tests/unit/character_materials_test.gd",
            "tests/unit/environment_assets_test.gd",
            "tests/unit/model_assets_test.gd",
            "tests/unit/ww1_terrain_field_test.gd",
            "tests/unit/ww1_ui_theme_test.gd",
        )
        return True
    if path.startswith("game/assets/models/"):
        builder.py(
            "game/tests/unit/tools/test_build_3d_assets.py",
            "game/tests/unit/content/test_environment_assets.py",
        )
        builder.gd(
            "tests/unit/character_asset_library_test.gd",
            "tests/unit/character_materials_test.gd",
            "tests/unit/environment_assets_test.gd",
            "tests/unit/model_assets_test.gd",
        )
        return True
    if path.startswith("game/assets/textures/") or path.startswith("game/assets/environment/"):
        builder.py(
            "game/tests/unit/tools/test_build_textures.py",
            "game/tests/unit/content/test_environment_assets.py",
        )
        builder.gd("tests/unit/environment_assets_test.gd")
        return True
    if path.startswith("game/assets/audio/"):
        builder.py("game/tests/unit/tools/test_build_audio_assets.py")
        builder.gd(
            "tests/unit/audio_assets_test.gd",
            "tests/unit/audio_manager_test.gd",
            "tests/unit/audio_rules_test.gd",
            "tests/unit/mission_audio_test.gd",
            "tests/unit/company_ui_v4_test.gd",
        )
        return True
    if path.startswith("game/assets/characters/"):
        builder.gd(
            "tests/unit/character_asset_library_test.gd",
            "tests/unit/character_materials_test.gd",
            "tests/unit/mercenary_model_preview_test.gd",
            "tests/unit/mercenary_visuals_test.gd",
            "tests/unit/model_assets_test.gd",
        )
        return True
    return False


def plan_impact(changed: Sequence[str], repo_root: Optional[Path] = None) -> ImpactPlan:
    """Return a deterministic scoped test plan for ``changed`` repo paths."""
    root = Path(repo_root) if repo_root is not None else None
    builder = _PlanBuilder(root)
    cleaned: Set[str] = set()
    for raw in changed:
        path = str(raw).strip().replace("\\", "/")
        while path.startswith("./"):
            path = path[2:]
        if path:
            cleaned.add(path)
    normalized = sorted(cleaned)
    if not normalized:
        return ImpactPlan(static=False)

    builder.static = True
    for path in normalized:
        handled = False
        if path.startswith("game/src/core/"):
            builder.py(*CORE_PY_TESTS)
            if path.endswith("ww1_actions.py"):
                builder.gd("tests/unit/ww1_action_timeline_test.gd", "tests/unit/ww1_python_parity_test.gd")
            elif path.endswith("ww1_movement.py"):
                builder.gd("tests/unit/ww1_python_parity_test.gd", "tests/unit/movement_controller_test.gd")
            elif path.endswith("ww1_sector.py"):
                builder.gd("tests/unit/ww1_python_parity_test.gd")
            elif path.endswith("ballistics.py"):
                builder.gd("tests/unit/combat_overhaul_test.gd", "tests/unit/combat_rules_test.gd")
            elif path.endswith(("mercenary.py", "company.py", "recruitment.py", "deeds.py")):
                builder.py(
                    "game/tests/integration/platform_services/test_mercenary_persistence.py",
                    "game/tests/integration/platform_services/test_save_service.py",
                )
            builder.note(f"{path}: Python core -> core unit/integration tests")
            handled = True
        elif path.startswith("game/src/net/") and path.endswith(".py"):
            builder.py(
                "game/tests/unit/core/test_net_session.py",
                "game/tests/integration/core/test_paper_loop.py",
            )
            builder.gd(*NET_GD_TEST_MAP["session_net.gd"])
            builder.harness = True
            builder.net_smoke = True
            builder.note(f"{path}: network rules -> net unit tests, harness, session_net GDScript, net smoke")
            handled = True
        elif path.startswith("game/src/content/"):
            builder.py(*CONTENT_PY_TESTS)
            if path.endswith("era_profiles.py"):
                builder.gd("tests/unit/era_profiles_test.gd", "tests/unit/era_theme_tokens_test.gd")
            elif path.endswith("loaders.py") or path.endswith("ww1_validation.py"):
                builder.gd(
                    "tests/unit/content_service_test.gd",
                    "tests/unit/era_profiles_test.gd",
                    "tests/unit/contract_mission_binding_test.gd",
                )
            else:
                builder.gd("tests/unit/environment_assets_test.gd", "tests/unit/content_service_test.gd")
            builder.note(f"{path}: content loader/validator -> content tests")
            handled = True
        elif path.startswith("game/src/platform_services/"):
            builder.py(
                "game/tests/unit/platform_services",
                "game/tests/integration/platform_services",
                "game/tests/integration/core/test_paper_loop.py",
                "game/tests/integration/core/test_ui_integration.py",
            )
            builder.gd(
                "tests/unit/save_service_test.gd",
                "tests/unit/game_state_test.gd",
                "tests/unit/profile_diagnostics_test.gd",
                "tests/unit/settings_accessibility_test.gd",
            )
            builder.note(f"{path}: platform service -> persistence/save tests")
            handled = True
        elif path.startswith("game/src/app/") and path.endswith(".py"):
            builder.py("game/tests/integration/core", "game/tests/unit/core")
            builder.note(f"{path}: Python app flow -> integration/unit Python tests")
            handled = True
        elif path.startswith("game/data/"):
            builder.py(
                *CONTENT_PY_TESTS,
                "game/tests/integration/core",
                "game/tests/unit/core/test_contracts_missions.py",
                "game/tests/unit/core/test_ww1_parity_fixtures.py",
            )
            builder.gd(
                "tests/unit/content_service_test.gd",
                "tests/unit/era_profiles_test.gd",
                "tests/unit/contract_mission_binding_test.gd",
                "tests/unit/strategic_map_test.gd",
                "tests/unit/mission_rules_test.gd",
                "tests/unit/game_state_test.gd",
                "tests/unit/ww1_python_parity_test.gd",
            )
            builder.note(f"{path}: content data -> Python content/core + GDScript content tests")
            handled = True
        elif path.startswith("game/src/rules/") and path.endswith(".gd"):
            name = Path(path).name
            if name in RULES_GD_TEST_MAP:
                builder.gd(*RULES_GD_TEST_MAP[name])
                builder.note(f"{path}: GDScript rule -> mapped GDScript tests")
            else:
                builder.godot_full = True
                builder.unknown.add(path)
                builder.note(f"{path}: unmapped GDScript rule -> full GDScript suite")
            handled = True
        elif path.startswith("game/src/ui/") and path.endswith(".gd"):
            name = Path(path).name
            if name in UI_GD_TEST_MAP:
                builder.gd(*UI_GD_TEST_MAP[name])
                builder.note(f"{path}: UI script -> mapped GDScript tests")
            else:
                builder.godot_full = True
                builder.unknown.add(path)
                builder.note(f"{path}: unmapped UI script -> full GDScript suite")
            handled = True
        elif path.startswith("game/src/app/") and path.endswith(".gd"):
            name = Path(path).name
            if name in APP_GD_TEST_MAP:
                builder.gd(*APP_GD_TEST_MAP[name])
                if name == "net_smoke_driver.gd":
                    builder.net_smoke = True
                builder.note(f"{path}: app script -> mapped GDScript tests")
            else:
                builder.godot_full = True
                builder.unknown.add(path)
                builder.note(f"{path}: unmapped app script -> full GDScript suite")
            handled = True
        elif path.startswith("game/src/net/") and path.endswith(".gd"):
            name = Path(path).name
            if name in NET_GD_TEST_MAP:
                builder.gd(*NET_GD_TEST_MAP[name])
            else:
                builder.godot_full = True
                builder.unknown.add(path)
            builder.harness = True
            builder.net_smoke = True
            builder.note(f"{path}: Godot network script -> session GDScript tests, harness, net smoke")
            handled = True
        elif path.startswith("game/src/") and path.endswith(".gd"):
            builder.godot_full = True
            builder.unknown.add(path)
            builder.note(f"{path}: unmapped GDScript source -> full GDScript suite")
            handled = True
        elif path.startswith("game/assets/"):
            handled = _map_assets(path, builder)
        elif path.startswith("game/tests/unit/tools/") and path.endswith(".py"):
            builder.py(path)
            builder.note(f"{path}: Python tool test -> itself")
            handled = True
        elif path.startswith("game/tests/") and path.endswith(".py"):
            if "/fixtures/" in path or path.endswith("conftest.py"):
                builder.python_full = True
                builder.note(f"{path}: shared Python test fixture -> full Python suite")
            else:
                builder.py(path)
                builder.note(f"{path}: Python test -> itself")
            handled = True
        elif path.startswith("game/tests/parity/"):
            builder.py(
                "game/tests/unit/core/test_combat_ballistics.py",
                "game/tests/unit/core/test_progression_xp.py",
                "game/tests/unit/core/test_ww1_parity_fixtures.py",
            )
            builder.gd(
                "tests/unit/combat_overhaul_test.gd",
                "tests/unit/company_v4_rules_test.gd",
                "tests/unit/ww1_python_parity_test.gd",
            )
            builder.note(f"{path}: parity fixture -> Python + GDScript parity tests")
            handled = True
        elif path.startswith("tests/framework/") or path == "tests/run_tests.gd":
            builder.godot_full = True
            builder.note(f"{path}: GDScript runner/framework -> full GDScript suite")
            handled = True
        elif path.startswith("tests/") and path.endswith(".gd"):
            if "/fixtures/" in path:
                builder.godot_full = True
                builder.note(f"{path}: shared GDScript test fixture -> full GDScript suite")
            else:
                builder.gd(path)
                builder.note(f"{path}: GDScript test -> itself")
            handled = True
        elif path.startswith("docs/"):
            builder.py(*DOC_PY_TESTS)
            if path == "docs/design/ww1_standards.json" or path == "docs/design/WW1_PERF_GATE.md":
                builder.py("game/tests/unit/tools/test_ww1_perf_budgets.py")
            builder.note(f"{path}: docs -> docs/standards validators")
            handled = True
        elif path.startswith("site/"):
            builder.py(
                "game/tests/unit/tools/test_release_docs.py",
                "game/tests/unit/tools/test_brand_assets.py",
            )
            builder.note(f"{path}: site artifact -> release docs/brand tests")
            handled = True
        elif path == "README.md":
            builder.py(*DOC_PY_TESTS)
            builder.note(f"{path}: public docs -> release docs/standards tests")
            handled = True
        elif path in {"AGENTS.md", "CONTRIBUTING.md"}:
            builder.py(
                "game/tests/unit/tools/test_repo_guardrails.py",
                "game/tests/unit/tools/test_next_era_standards.py",
            )
            builder.note(f"{path}: agent/contributor contract -> guardrail/standards tests")
            handled = True
        elif path in {"pytest.ini", ".coveragerc"}:
            builder.python_full = True
            builder.py("game/tests/unit/tools/test_repo_guardrails.py")
            builder.note(f"{path}: Python test/coverage config -> full Python suite + guardrails")
            handled = True
        elif path == "project.godot":
            builder.godot_full = True
            builder.note(f"{path}: Godot project config -> full GDScript suite")
            handled = True
        elif path == ".github/workflows/ci.yml":
            builder.py(
                "game/tests/unit/tools/test_dev_tooling.py",
                "game/tests/unit/tools/test_release_docs.py",
                "game/tests/unit/tools/test_playtest_check.py",
            )
            builder.note(f"{path}: CI workflow -> dev/docs/QA tooling tests")
            handled = True
        elif path == "VERSION":
            builder.py("game/tests/unit/tools/test_release_docs.py", "game/tests/unit/tools/test_build_release.py")
            builder.note(f"{path}: version -> release docs/build tests")
            handled = True
        elif path in {"update.ps1", "update.cmd", "install.ps1", "install.cmd"}:
            builder.py(
                "game/tests/unit/tools/test_updater_scripts.py",
                "game/tests/unit/tools/test_brand_assets.py",
            )
            builder.note(f"{path}: updater/installer script -> script tests")
            handled = True
        elif path in {"launch.ps1", "launch.cmd", "launch.vbs", "launch-hidden.vbs", "Play-Janus.cmd"}:
            builder.py("game/tests/unit/tools/test_launch_scripts.py")
            builder.note(f"{path}: launcher script -> launcher tests")
            handled = True
        elif path.startswith("tools/"):
            handled = _map_tool(path, builder)
        elif path.endswith(".md"):
            builder.py(*DOC_PY_TESTS)
            builder.note(f"{path}: markdown doc -> docs/standards tests")
            handled = True

        if not handled:
            if path.startswith("game/assets/"):
                builder.python_full = True
                builder.godot_full = True
                builder.note(f"{path}: unmapped asset -> full Python + GDScript suites")
            else:
                builder.python_full = True
                builder.godot_full = True
                builder.note(f"{path}: unmapped path -> full Python + GDScript suites")
            builder.unknown.add(path)

    python_paths = tuple(sorted(builder.python))
    godot_files = tuple(sorted(builder.godot))
    if builder.python_full:
        python_paths = ()
    if builder.godot_full:
        godot_files = ()
    return ImpactPlan(
        static=builder.static,
        python_paths=python_paths,
        python_full=builder.python_full,
        godot_files=godot_files,
        godot_full=builder.godot_full,
        harness=builder.harness,
        net_smoke=builder.net_smoke,
        unknown_paths=tuple(sorted(builder.unknown)),
        reasons=tuple(builder.reasons),
    )


def git_changed_paths(
    repo_root: Path,
    base: Optional[str] = None,
    runner=subprocess.run,
) -> List[str]:
    """Return changed tracked + untracked paths relative to a base ref."""
    root = Path(repo_root)

    def _git(args: Sequence[str]) -> Optional[str]:
        try:
            completed = runner(
                ["git", *args],
                cwd=str(root),
                capture_output=True,
                text=True,
                timeout=60,
            )
        except Exception:
            return None
        if completed.returncode != 0:
            return None
        return completed.stdout

    base_ref = base
    if base_ref is None:
        for candidate in ("origin/main", "main", "HEAD"):
            merge = _git(["merge-base", "HEAD", candidate])
            if merge and merge.strip():
                base_ref = merge.strip().splitlines()[0]
                break
    diff_args = ["diff", "--name-only", "--diff-filter=ACMD"]
    if base_ref:
        diff_args.append(base_ref)
    diff_args.append("--")
    tracked = _git(diff_args) or ""
    untracked = _git(["ls-files", "--others", "--exclude-standard"]) or ""
    paths = {
        line.strip().replace("\\", "/")
        for text in (tracked, untracked)
        for line in text.splitlines()
        if line.strip()
    }
    return sorted(paths)


def plan_to_dict(plan: ImpactPlan) -> Dict[str, object]:
    return {
        "static": plan.static,
        "python_full": plan.python_full,
        "python_paths": list(plan.python_paths),
        "godot_full": plan.godot_full,
        "godot_files": list(plan.godot_files),
        "harness": plan.harness,
        "net_smoke": plan.net_smoke,
        "unknown_paths": list(plan.unknown_paths),
        "reasons": list(plan.reasons),
    }


def format_plan(plan: ImpactPlan, changed: Optional[Sequence[str]] = None) -> str:
    """Render a human-readable summary of an impact plan."""
    lines: List[str] = []
    if changed is not None:
        lines.append(f"Changed paths ({len(changed)}):")
        for path in changed:
            lines.append(f"  - {path}")
    lines.append("Impact plan:")
    lines.append(f"  static verify: {'yes' if plan.static else 'no'}")
    if plan.python_full:
        lines.append("  Python tests: full suite (game/tests/unit + game/tests/integration)")
    elif plan.python_paths:
        lines.append(f"  Python tests ({len(plan.python_paths)}):")
        for path in plan.python_paths:
            lines.append(f"    - {path}")
    else:
        lines.append("  Python tests: none")
    if plan.godot_full:
        lines.append("  GDScript tests: full suite")
    elif plan.godot_files:
        lines.append(f"  GDScript tests ({len(plan.godot_files)}):")
        for path in plan.godot_files:
            lines.append(f"    - {path}")
    else:
        lines.append("  GDScript tests: none")
    lines.append(f"  multiplayer harness: {'yes' if plan.harness else 'no'}")
    lines.append(f"  ENet net smoke: {'yes' if plan.net_smoke else 'no'}")
    if plan.reasons:
        lines.append("Reasons:")
        for reason in plan.reasons:
            lines.append(f"  - {reason}")
    return "\n".join(lines)


def plan_json(plan: ImpactPlan, changed: Optional[Sequence[str]] = None) -> str:
    payload = plan_to_dict(plan)
    if changed is not None:
        payload["changed_paths"] = list(changed)
    return json.dumps(payload, indent=2, sort_keys=True)
