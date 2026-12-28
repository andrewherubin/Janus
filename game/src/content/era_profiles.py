"""Multi-era profile registry, validation and resolution helpers (stdlib only).

Era profiles are data packs that describe how the shared Janus Company shell
and runtime should present and route a point in space/time. WW1 is the first
profile; future eras add a profile entry plus era pack data/assets without
editing shared UI or flow code.
"""

from __future__ import annotations

import copy
import json
import re
from pathlib import Path
from typing import Any, Dict, List, Mapping, Optional, Tuple

DATA_DIR = Path(__file__).resolve().parents[2] / "data"
PROFILE_FILENAME = "era_profiles.json"
PROFILES_SCHEMA = "janus-era-profiles-v1"
PROFILE_SCHEMA = "janus-era-profile-v1"
CONTRACT_DESCRIPTOR_SCHEMA = "janus-contract-descriptor-v1"
LOADING_PLAN_SCHEMA = "janus-loading-plan-v1"
HEX_COLOR_RE = re.compile(r"^#[0-9A-Fa-f]{6}$")

REQUIRED_COLOR_TOKENS: Tuple[str, ...] = (
    "bg",
    "bg_deep",
    "panel",
    "panel_alt",
    "card",
    "card_hover",
    "card_selected",
    "border",
    "border_soft",
    "border_strong",
    "gold",
    "gold_bright",
    "gold_dark",
    "brass_pale",
    "brass_deep",
    "olive",
    "olive_deep",
    "paper",
    "rust",
    "mud",
    "khaki",
    "feldgrau",
    "text",
    "muted",
    "dim",
    "success",
    "warning",
    "danger",
    "info",
    "focus",
)
REQUIRED_FONT_TOKENS: Tuple[str, ...] = ("display", "title", "heading", "body", "small", "micro")
REQUIRED_GLYPH_TOKENS: Tuple[str, ...] = (
    "company",
    "contract",
    "roster",
    "recruit",
    "kit",
    "mission",
    "briefing",
    "victory",
    "defeat",
    "casualty",
    "extract",
    "lobby",
    "loading",
    "backdrop",
)
REQUIRED_COPY_TEXT_KEYS: Tuple[str, ...] = (
    "era_label",
    "title",
    "tagline",
    "date_label",
    "place_label",
    "setting",
    "loading_title",
)
REQUIRED_CATALOG_KEYS: Tuple[str, ...] = ("weapons", "enemies", "maps", "missions", "roles", "identity", "kit")
DEFAULT_KIT_PATTERNS_PATH = "res://game/data/kit_patterns.json"
REQUIRED_ASSET_ROOTS: Tuple[str, ...] = ("characters", "weapons", "audio")
REQUIRED_AUDIO_KEYS: Tuple[str, ...] = (
    "manifest",
    "schema",
    "runtime_module",
    "bus_profile",
    "ambience_bed",
    "ui_profile",
)
REQUIRED_MAP_KEYS: Tuple[str, ...] = (
    "renderer",
    "map_id",
    "sector_id",
    "region_label",
    "date_label",
    "sector_label",
)
REQUIRED_PRELOAD_KEYS: Tuple[str, ...] = ("content", "shaders", "audio", "scenes")
PRELOAD_STAGE_LABELS: Dict[str, str] = {
    "content": "Reading local content tables",
    "shaders": "Compiling mission shaders",
    "audio": "Loading audio beds and cues",
    "scenes": "Preparing mission scenes and world",
}


class EraProfileError(Exception):
    """Base error for era profile loading and resolution."""


class EraProfileMissingFileError(EraProfileError):
    """Required era profile file is missing."""


class EraProfileValidationError(EraProfileError):
    """Era profile data failed validation."""


def _fail(message: str) -> None:
    raise EraProfileValidationError(message)


def _require_mapping(value: Any, label: str) -> Dict[str, Any]:
    if not isinstance(value, dict):
        _fail(f"{label} must be an object")
    return value


def _require_str(mapping: Mapping[str, Any], key: str, label: str) -> str:
    value = mapping.get(key)
    if not isinstance(value, str) or not value.strip():
        _fail(f"{label} missing non-empty {key!r}")
    return value.strip()


def _require_int(mapping: Mapping[str, Any], key: str, label: str) -> int:
    value = mapping.get(key)
    if isinstance(value, bool) or not isinstance(value, int):
        _fail(f"{label} {key!r} must be an integer")
    return value


def _require_int_field(mapping: Mapping[str, Any], key: str, label: str) -> int:
    if key not in mapping:
        _fail(f"{label} missing {key!r}")
    return _require_int(mapping, key, label)


def _require_str_list(
    value: Any,
    label: str,
    *,
    non_empty: bool = False,
) -> List[str]:
    if not isinstance(value, list):
        _fail(f"{label} must be a list")
    if non_empty and not value:
        _fail(f"{label} must be a non-empty list")
    cleaned: List[str] = []
    for index, raw in enumerate(value):
        if not isinstance(raw, str) or not raw.strip():
            _fail(f"{label}[{index}] must be a non-empty string")
        item = raw.strip()
        if item in cleaned:
            _fail(f"{label} contains duplicate {item!r}")
        cleaned.append(item)
    return cleaned


def _require_hex_color(value: Any, label: str) -> str:
    if not isinstance(value, str) or not HEX_COLOR_RE.match(value):
        _fail(f"{label} must be a #RRGGBB hex color")
    return value


def _require_res_path(value: Any, label: str, *, suffix: str = "") -> str:
    if not isinstance(value, str) or not value.strip():
        _fail(f"{label} must be a res:// path")
    text = value.strip()
    if not text.startswith("res://"):
        _fail(f"{label} must start with res://")
    relative = text[len("res://") :]
    if not relative or relative.startswith("/") or "\\" in relative or ".." in relative.split("/"):
        _fail(f"{label} is not a safe res:// path")
    if suffix and not text.endswith(suffix):
        _fail(f"{label} must end with {suffix!r}")
    return text


def _require_res_path_list(
    value: Any,
    label: str,
    *,
    non_empty: bool = False,
    suffix: str = "",
) -> List[str]:
    if not isinstance(value, list):
        _fail(f"{label} must be a list")
    if non_empty and not value:
        _fail(f"{label} must be a non-empty list")
    return [_require_res_path(item, f"{label}[{index}]", suffix=suffix) for index, item in enumerate(value)]


def validate_era_profile(profile: Any, era_id: Optional[str] = None) -> None:
    """Validate a single era profile object against the v1 schema."""
    label = f"Era profile {era_id!r}" if era_id is not None else "Era profile"
    mapping = _require_mapping(profile, label)
    if mapping.get("schema") != PROFILE_SCHEMA:
        _fail(f"{label} schema must be {PROFILE_SCHEMA!r}")
    declared_id = _require_str(mapping, "era_id", label)
    if era_id is not None and declared_id != era_id:
        _fail(f"{label} era_id must match its registry key")

    world = _require_mapping(mapping.get("world"), f"{label} world")
    _require_str(world, "period", f"{label} world")
    _require_str(world, "region", f"{label} world")
    _require_str(world, "sector_id", f"{label} world")
    _require_int_field(world, "year", f"{label} world")

    copy_block = _require_mapping(mapping.get("copy"), f"{label} copy")
    for key in REQUIRED_COPY_TEXT_KEYS:
        _require_str(copy_block, key, f"{label} copy")
    _require_str_list(
        copy_block.get("boot_tags"),
        f"{label} copy.boot_tags",
        non_empty=True,
    )

    theme = _require_mapping(mapping.get("theme"), f"{label} theme")
    for key in ("id", "backdrop", "emblem", "map_renderer", "era_badge", "audio_bed"):
        _require_str(theme, key, f"{label} theme")
    tokens = _require_mapping(theme.get("tokens"), f"{label} theme.tokens")
    for key in REQUIRED_COLOR_TOKENS:
        _require_hex_color(tokens.get(key), f"{label} theme.tokens.{key}")
    fonts = _require_mapping(theme.get("fonts"), f"{label} theme.fonts")
    for key in REQUIRED_FONT_TOKENS:
        size = _require_int(fonts, key, f"{label} theme.fonts")
        if size <= 0:
            _fail(f"{label} theme.fonts.{key} must be positive")
    glyphs = _require_mapping(theme.get("glyphs"), f"{label} theme.glyphs")
    for key in REQUIRED_GLYPH_TOKENS:
        _require_str(glyphs, key, f"{label} theme.glyphs")

    factions = _require_mapping(mapping.get("factions"), f"{label} factions")
    sides = _require_mapping(factions.get("sides"), f"{label} factions.sides")
    if not sides:
        _fail(f"{label} factions.sides must be non-empty")
    for side_id, raw_side in sides.items():
        if not isinstance(side_id, str) or not side_id.strip():
            _fail(f"{label} factions.sides has an empty side id")
        side_label = f"{label} side {side_id!r}"
        side = _require_mapping(raw_side, side_label)
        _require_str(side, "label", side_label)
        _require_str(side, "short_label", side_label)
        _require_hex_color(side.get("color"), f"{side_label} color")
        if "faction_key" in side:
            _require_str(side, "faction_key", side_label)
        if "order" in side:
            _require_int(side, "order", side_label)
    player_sides = _require_str_list(
        factions.get("player_sides"),
        f"{label} factions.player_sides",
        non_empty=True,
    )
    for side_id in player_sides:
        if side_id not in sides:
            _fail(f"{label} player_sides references unknown side {side_id!r}")
    default_side = _require_str(factions, "default_side", f"{label} factions")
    if default_side not in sides or default_side not in player_sides:
        _fail(f"{label} default_side must be a selectable side")

    content = _require_mapping(mapping.get("content"), f"{label} content")
    _require_str(content, "pack_id", f"{label} content")
    _require_str(content, "layout", f"{label} content")
    _require_res_path(content.get("data_root"), f"{label} content.data_root")
    catalogs = _require_mapping(content.get("catalogs"), f"{label} content.catalogs")
    for key in REQUIRED_CATALOG_KEYS:
        if key not in catalogs:
            _fail(f"{label} content.catalogs missing {key!r}")
        _require_res_path(catalogs.get(key), f"{label} content.catalogs.{key}")
    asset_roots = _require_mapping(content.get("asset_roots"), f"{label} content.asset_roots")
    for key in REQUIRED_ASSET_ROOTS:
        if key not in asset_roots:
            _fail(f"{label} content.asset_roots missing {key!r}")
        _require_res_path(asset_roots.get(key), f"{label} content.asset_roots.{key}")
    if "manifests" in content:
        manifests = _require_mapping(content["manifests"], f"{label} content.manifests")
        for key, raw_path in manifests.items():
            _require_res_path(raw_path, f"{label} content.manifests.{key}")
    if "provenance" in content:
        _require_res_path_list(content["provenance"], f"{label} content.provenance")

    map_block = _require_mapping(mapping.get("map"), f"{label} map")
    for key in REQUIRED_MAP_KEYS:
        _require_str(map_block, key, f"{label} map")
    if map_block["renderer"].strip() != theme["map_renderer"].strip():
        _fail(f"{label} map.renderer must match theme.map_renderer")

    audio = _require_mapping(mapping.get("audio"), f"{label} audio")
    for key in REQUIRED_AUDIO_KEYS:
        _require_str(audio, key, f"{label} audio")
    _require_res_path(audio.get("manifest"), f"{label} audio.manifest")

    runtime = _require_mapping(mapping.get("runtime"), f"{label} runtime")
    runtime_kind = _require_str(runtime, "kind", f"{label} runtime")
    scenes = _require_mapping(runtime.get("mission_runtime_scenes"), f"{label} runtime.mission_runtime_scenes")
    if not scenes:
        _fail(f"{label} runtime.mission_runtime_scenes must be non-empty")
    for kind, raw_scene in scenes.items():
        if not isinstance(kind, str) or not kind.strip():
            _fail(f"{label} runtime.mission_runtime_scenes has an empty runtime kind")
        _require_res_path(raw_scene, f"{label} runtime scene {kind!r}", suffix=".tscn")
    if runtime_kind not in scenes:
        _fail(f"{label} runtime.kind must be present in mission_runtime_scenes")
    mission_ids = _require_str_list(
        runtime.get("mission_ids"),
        f"{label} runtime.mission_ids",
        non_empty=True,
    )
    default_mission = _require_str(runtime, "default_mission_id", f"{label} runtime")
    if default_mission not in mission_ids:
        _fail(f"{label} runtime.default_mission_id must be listed in mission_ids")
    for mapping_key in ("mission_kind_runtime", "mission_overrides"):
        if mapping_key in runtime:
            mapping_block = _require_mapping(runtime[mapping_key], f"{label} runtime.{mapping_key}")
            for key, raw_kind in mapping_block.items():
                if not isinstance(key, str) or not key.strip():
                    _fail(f"{label} runtime.{mapping_key} has an empty key")
                kind = _require_str({key: raw_kind}, key, f"{label} runtime.{mapping_key}")
                if kind not in scenes:
                    _fail(f"{label} runtime.{mapping_key}[{key!r}] references unknown runtime kind {kind!r}")
    if "legacy_fallback_scene" in runtime:
        _require_res_path(runtime["legacy_fallback_scene"], f"{label} runtime.legacy_fallback_scene", suffix=".tscn")
    preload = _require_mapping(runtime.get("preload"), f"{label} runtime.preload")
    for key in REQUIRED_PRELOAD_KEYS:
        if key not in preload:
            _fail(f"{label} runtime.preload missing {key!r}")
        _require_res_path_list(
            preload[key],
            f"{label} runtime.preload.{key}",
            non_empty=key == "content",
        )

    save = _require_mapping(mapping.get("save"), f"{label} save")
    expected_schema = _require_int_field(save, "expected_schema", f"{label} save")
    if expected_schema < 1:
        _fail(f"{label} save.expected_schema must be >= 1")
    reset_below = _require_int_field(save, "hard_reset_below_schema", f"{label} save")
    if reset_below < 0 or reset_below > expected_schema:
        _fail(f"{label} save.hard_reset_below_schema must be between 0 and expected_schema")
    _require_str(save, "active_era_field", f"{label} save")
    _require_str_list(save.get("company_global_fields"), f"{label} save.company_global_fields", non_empty=True)
    _require_str_list(save.get("era_scoped_fields"), f"{label} save.era_scoped_fields")


def validate_era_profiles(data: Any) -> None:
    """Validate the full era_profiles.json registry document."""
    root = _require_mapping(data, "era_profiles.json")
    if root.get("schema") != PROFILES_SCHEMA:
        _fail(f"era_profiles.json schema must be {PROFILES_SCHEMA!r}")
    default_era = _require_str(root, "default_era", "era_profiles.json")
    profiles = _require_mapping(root.get("profiles"), "era_profiles.json profiles")
    if not profiles:
        _fail("era_profiles.json profiles must be non-empty")
    for era_id, raw_profile in profiles.items():
        if not isinstance(era_id, str) or not era_id.strip():
            _fail("era_profiles.json has an empty profile key")
        validate_era_profile(raw_profile, era_id)
    if default_era not in profiles:
        _fail(f"era_profiles.json default_era {default_era!r} is not in profiles")


def load_json_file(path: Path, label: str) -> Any:
    if not path.exists():
        raise EraProfileMissingFileError(f"{label} not found: {path}")
    try:
        with path.open("r", encoding="utf-8") as handle:
            return json.load(handle)
    except json.JSONDecodeError as exc:
        raise EraProfileError(f"Invalid JSON in {path}: {exc}") from exc


def load_era_profiles(data_dir: Optional[Path] = None) -> Dict[str, Any]:
    base = Path(data_dir) if data_dir is not None else DATA_DIR
    data = load_json_file(base / PROFILE_FILENAME, PROFILE_FILENAME)
    validate_era_profiles(data)
    return data


def resolve_game_path(res_path: str, repo_root: Path | str) -> Path:
    """Map a validated res:// path to a local filesystem path under repo_root."""
    safe = _require_res_path(res_path, "res path")
    relative = safe[len("res://") :]
    parts = [part for part in relative.split("/") if part]
    return Path(repo_root).joinpath(*parts)


def _contract_field(contract: Any, key: str, default: Any) -> Any:
    if isinstance(contract, Mapping):
        return contract.get(key, default)
    if contract is None:
        return default
    return getattr(contract, key, default)


class EraRegistry:
    """Validated registry of era profiles with theme/copy/routing resolution."""

    def __init__(self, data: Mapping[str, Any], *, validate: bool = True) -> None:
        if validate:
            validate_era_profiles(data)
        self._data: Dict[str, Any] = copy.deepcopy(dict(data))
        self._profiles: Dict[str, Dict[str, Any]] = self._data["profiles"]
        self._default_era: str = str(self._data["default_era"])

    @classmethod
    def from_file(cls, data_dir: Optional[Path] = None) -> "EraRegistry":
        return cls(load_era_profiles(data_dir))

    @property
    def default_era_id(self) -> str:
        return self._default_era

    def era_ids(self) -> List[str]:
        return sorted(self._profiles.keys())

    def has_era(self, era_id: str) -> bool:
        return era_id in self._profiles

    def _profile_id(self, era_id: Optional[str]) -> str:
        if era_id is None or era_id == "":
            return self._default_era
        if era_id not in self._profiles:
            raise EraProfileError(f"Unknown era {era_id!r}")
        return era_id

    def profile(self, era_id: Optional[str] = None) -> Dict[str, Any]:
        return copy.deepcopy(self._profiles[self._profile_id(era_id)])

    def resolve(self, era_id: Optional[str] = None, *, allow_fallback: bool = False) -> Dict[str, Any]:
        requested = "" if era_id is None else str(era_id)
        fallback_used = False
        if requested == "":
            resolved = self._default_era
        elif requested in self._profiles:
            resolved = requested
        elif allow_fallback:
            resolved = self._default_era
            fallback_used = True
        else:
            raise EraProfileError(f"Unknown era {requested!r}")
        return {
            "requested_era_id": requested,
            "era_id": resolved,
            "fallback_used": fallback_used,
            "profile": copy.deepcopy(self._profiles[resolved]),
        }

    def theme(self, era_id: Optional[str] = None) -> Dict[str, Any]:
        return copy.deepcopy(self.profile(era_id)["theme"])

    def theme_tokens(self, era_id: Optional[str] = None) -> Dict[str, str]:
        return dict(self.theme(era_id)["tokens"])

    def copy_tokens(self, era_id: Optional[str] = None) -> Dict[str, Any]:
        return copy.deepcopy(self.profile(era_id)["copy"])

    def copy_value(self, key: str, era_id: Optional[str] = None, default: Any = "") -> Any:
        return copy.deepcopy(self.profile(era_id)["copy"].get(key, default))

    def factions(self, era_id: Optional[str] = None) -> Dict[str, Any]:
        return copy.deepcopy(self.profile(era_id)["factions"])

    def sides(self, era_id: Optional[str] = None) -> Dict[str, Any]:
        return copy.deepcopy(self.profile(era_id)["factions"]["sides"])

    def player_sides(self, era_id: Optional[str] = None) -> List[str]:
        return list(self.profile(era_id)["factions"]["player_sides"])

    def default_side(self, era_id: Optional[str] = None) -> str:
        return str(self.profile(era_id)["factions"]["default_side"])

    def side(self, side_id: str, era_id: Optional[str] = None) -> Dict[str, Any]:
        resolved_era = self._profile_id(era_id)
        sides = self._profiles[resolved_era]["factions"]["sides"]
        if side_id not in sides:
            raise EraProfileError(f"Unknown side {side_id!r} for era {resolved_era!r}")
        return copy.deepcopy(sides[side_id])

    def map_config(self, era_id: Optional[str] = None) -> Dict[str, Any]:
        return copy.deepcopy(self.profile(era_id)["map"])

    def map_renderer(self, era_id: Optional[str] = None) -> str:
        return str(self.profile(era_id)["map"]["renderer"])

    def catalog_path(self, key: str, era_id: Optional[str] = None) -> str:
        resolved_era = self._profile_id(era_id)
        catalogs = self._profiles[resolved_era]["content"]["catalogs"]
        if key not in catalogs:
            raise EraProfileError(f"Unknown catalog {key!r} for era {resolved_era!r}")
        return str(catalogs[key])

    def kit_manifest_path(self, era_id: Optional[str] = None) -> str:
        return self.catalog_path("kit", era_id)

    def kit_patterns_path(self, era_id: Optional[str] = None) -> str:
        resolved_era = self._profile_id(era_id)
        catalogs = self._profiles[resolved_era]["content"]["catalogs"]
        return str(catalogs.get("kit_patterns", DEFAULT_KIT_PATTERNS_PATH))

    def asset_root(self, key: str, era_id: Optional[str] = None) -> str:
        resolved_era = self._profile_id(era_id)
        roots = self._profiles[resolved_era]["content"]["asset_roots"]
        if key not in roots:
            raise EraProfileError(f"Unknown asset root {key!r} for era {resolved_era!r}")
        return str(roots[key])

    def audio_manifest(self, era_id: Optional[str] = None) -> str:
        return str(self.profile(era_id)["audio"]["manifest"])

    def save_config(self, era_id: Optional[str] = None) -> Dict[str, Any]:
        return copy.deepcopy(self.profile(era_id)["save"])

    def preload_manifest(self, era_id: Optional[str] = None) -> Dict[str, List[str]]:
        return copy.deepcopy(self.profile(era_id)["runtime"]["preload"])

    def _resolve_runtime_kind(
        self,
        era_id: Optional[str],
        *,
        mission_def: Mapping[str, Any],
        mission_id: str = "",
        runtime_kind: str = "",
    ) -> str:
        profile = self._profiles[self._profile_id(era_id)]
        runtime = profile["runtime"]
        scenes = runtime["mission_runtime_scenes"]
        explicit = runtime_kind.strip() if isinstance(runtime_kind, str) else ""
        if explicit:
            if explicit not in scenes:
                raise EraProfileError(f"Unknown runtime kind {explicit!r}")
            return explicit
        mission_map: Mapping[str, Any] = mission_def
        def_kind = mission_map.get("runtime_kind")
        if isinstance(def_kind, str) and def_kind.strip():
            def_kind = def_kind.strip()
            if def_kind not in scenes:
                raise EraProfileError(f"Unknown runtime kind {def_kind!r}")
            return def_kind
        resolved_mission_id = mission_id.strip() if mission_id else str(mission_map.get("id", "")).strip()
        overrides = runtime.get("mission_overrides", {})
        if resolved_mission_id and resolved_mission_id in overrides:
            return str(overrides[resolved_mission_id])
        mission_kind = str(mission_map.get("kind", "")).strip()
        kind_map = runtime.get("mission_kind_runtime", {})
        if mission_kind and mission_kind in kind_map:
            return str(kind_map[mission_kind])
        return str(runtime["kind"])

    def resolve_mission(
        self,
        mission_def: Mapping[str, Any],
        era_id: Optional[str] = None,
        runtime_kind: str = "",
    ) -> Dict[str, Any]:
        if not isinstance(mission_def, Mapping):
            raise EraProfileError("mission definition must be an object")
        requested_era = "" if era_id is None else str(era_id).strip()
        mission_era = str(mission_def.get("era", "")).strip()
        if requested_era and mission_era and requested_era != mission_era:
            raise EraProfileError(
                f"Mission era {mission_era!r} does not match requested era {requested_era!r}"
            )
        effective_era = requested_era or mission_era or None
        resolved_era = self._profile_id(effective_era)
        profile = self._profiles[resolved_era]
        resolved_kind = self._resolve_runtime_kind(
            resolved_era,
            mission_def=mission_def,
            mission_id=str(mission_def.get("id", "")),
            runtime_kind=runtime_kind,
        )
        scene = str(profile["runtime"]["mission_runtime_scenes"][resolved_kind])
        default_side = str(profile["factions"]["default_side"])
        default_map_id = str(profile["map"]["map_id"])
        default_site_id = str(profile["map"]["sector_id"])
        return {
            "schema": CONTRACT_DESCRIPTOR_SCHEMA,
            "era_id": resolved_era,
            "mission_id": str(mission_def.get("id", "")),
            "mission_kind": str(mission_def.get("kind", "")),
            "runtime_kind": resolved_kind,
            "mission_scene": scene,
            "map_id": str(mission_def.get("map_id", default_map_id)),
            "site_id": str(mission_def.get("site_id", default_site_id)),
            "map_renderer": str(profile["theme"]["map_renderer"]),
            "default_side": default_side,
            "theme_id": str(profile["theme"]["id"]),
            "audio_bed": str(profile["audio"]["ambience_bed"]),
        }

    def resolve_contract(
        self,
        contract: Any,
        mission_def: Optional[Mapping[str, Any]] = None,
        era_id: Optional[str] = None,
    ) -> Dict[str, Any]:
        mission_map = mission_def if isinstance(mission_def, Mapping) else {}
        raw_era = ""
        if era_id is not None and str(era_id).strip():
            raw_era = str(era_id).strip()
        else:
            raw_era = str(_contract_field(contract, "era", "") or "").strip()
        mission_era = str(mission_map.get("era", "")).strip()
        if not raw_era and mission_era:
            raw_era = mission_era
        resolved_era = self._profile_id(raw_era or None)
        profile = self._profiles[resolved_era]
        if mission_era and mission_era != resolved_era:
            raise EraProfileError(
                f"Mission era {mission_era!r} does not match contract era {resolved_era!r}"
            )
        mission_id = str(_contract_field(contract, "mission_id", "") or "").strip()
        if mission_map:
            if not mission_id:
                mission_id = str(mission_map.get("id", "")).strip()
            mission_descriptor = self.resolve_mission(
                dict(mission_map, id=mission_id),
                resolved_era,
            )
        else:
            mission_descriptor = self.resolve_mission(
                {"id": mission_id, "era": resolved_era},
                resolved_era,
            )
        raw_side = str(_contract_field(contract, "player_side", "") or "").strip()
        side_id = raw_side or str(profile["factions"]["default_side"])
        factions = profile["factions"]
        if side_id not in factions["sides"] or side_id not in factions["player_sides"]:
            raise EraProfileError(f"Invalid player side {side_id!r} for era {resolved_era!r}")
        side_meta = factions["sides"][side_id]
        is_hard = bool(_contract_field(contract, "is_hard", False))
        fee_value = _contract_field(contract, "base_fee", None)
        if fee_value is None:
            fee_value = _contract_field(contract, "fee", None)
        if fee_value is None:
            fee_value = 180 if is_hard else 120
        optional_bonus = _contract_field(contract, "optional_bonus", None)
        if optional_bonus is None:
            optional_bonus = 30
        optional_label = _contract_field(contract, "optional_label", "") or mission_map.get(
            "optional_label", ""
        ) or "optional objective"
        risk = str(_contract_field(contract, "risk", "") or "").strip()
        if not risk:
            risk = "hard" if is_hard else "standard"
        hard_mods_value = _contract_field(contract, "hard_modifiers", None)
        hard_mods = [str(item) for item in hard_mods_value] if isinstance(hard_mods_value, (list, tuple)) else []
        intel = str(_contract_field(contract, "intel", "") or mission_map.get("intel", "") or "")
        era_time = str(_contract_field(contract, "era_time", "") or mission_map.get("time_of_day", "") or "")
        location = str(_contract_field(contract, "location", "") or mission_map.get("site_id", "") or "")
        return {
            "schema": CONTRACT_DESCRIPTOR_SCHEMA,
            "contract_id": str(_contract_field(contract, "id", "") or ""),
            "era_id": resolved_era,
            "mission_id": mission_id,
            "mission_kind": mission_descriptor["mission_kind"],
            "runtime_kind": mission_descriptor["runtime_kind"],
            "mission_scene": mission_descriptor["mission_scene"],
            "map_renderer": mission_descriptor["map_renderer"],
            "map_id": mission_descriptor["map_id"],
            "site_id": mission_descriptor["site_id"],
            "player_side": side_id,
            "player_side_label": str(side_meta["label"]),
            "player_side_short": str(side_meta["short_label"]),
            "player_side_color": str(side_meta["color"]),
            "faction_key": str(side_meta.get("faction_key", side_id)),
            "is_hard": is_hard,
            "risk": risk,
            "base_fee": int(fee_value),
            "fee": int(fee_value),
            "optional_bonus": int(optional_bonus),
            "optional_label": str(optional_label),
            "intel": intel,
            "hard_modifiers": hard_mods,
            "era_time": era_time,
            "location": location,
            "theme_id": str(profile["theme"]["id"]),
            "audio_bed": str(profile["audio"]["ambience_bed"]),
        }

    def build_loading_plan(
        self,
        mission_def: Optional[Mapping[str, Any]] = None,
        contract: Any = None,
        era_id: Optional[str] = None,
    ) -> Dict[str, Any]:
        mission_map = mission_def if isinstance(mission_def, Mapping) else {}
        raw_era = ""
        if era_id is not None and str(era_id).strip():
            raw_era = str(era_id).strip()
        elif contract is not None:
            raw_era = str(_contract_field(contract, "era", "") or "").strip()
        if not raw_era:
            raw_era = str(mission_map.get("era", "")).strip()
        resolved_era = self._profile_id(raw_era or None)
        profile = self._profiles[resolved_era]
        mission_descriptor = self.resolve_mission(
            dict(mission_map, era=resolved_era),
            resolved_era,
        )
        preload = profile["runtime"]["preload"]
        units: List[Dict[str, str]] = []
        for kind in REQUIRED_PRELOAD_KEYS:
            for path in preload[kind]:
                units.append(
                    {
                        "path": path,
                        "kind": kind,
                        "stage": PRELOAD_STAGE_LABELS[kind],
                    }
                )
        return {
            "schema": LOADING_PLAN_SCHEMA,
            "era_id": resolved_era,
            "mission_id": mission_descriptor["mission_id"],
            "runtime_kind": mission_descriptor["runtime_kind"],
            "mission_scene": mission_descriptor["mission_scene"],
            "theme_id": str(profile["theme"]["id"]),
            "title": str(profile["copy"]["loading_title"]),
            "era_badge": str(profile["theme"]["era_badge"]),
            "audio_bed": str(profile["audio"]["ambience_bed"]),
            "kit_manifest": str(profile["content"]["catalogs"]["kit"]),
            "kit_patterns": self.kit_patterns_path(resolved_era),
            "units": units,
        }
