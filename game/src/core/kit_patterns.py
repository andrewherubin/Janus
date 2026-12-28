"""Pure deterministic kit pattern, capability and era-manifest rules.

Stdlib-only rules for universal kit patterns, bonded mod families, era kit
manifests, recipe/trait validation and deterministic kit resolution. The
shared vocabulary lives in game/data/kit_patterns.json; era packs supply a
janus-era-kit-v1 manifest. No era ids, item ids or labels are hardcoded here.
"""

from __future__ import annotations

import math
from typing import Any, Callable, Dict, List, Mapping, Optional, Sequence, Tuple

PATTERNS_SCHEMA = "janus-kit-patterns-v1"
ERA_KIT_SCHEMA = "janus-era-kit-v1"

CAPABILITIES: Tuple[str, ...] = (
    "assault",
    "overwatch",
    "precision",
    "breach",
    "recon",
    "signal",
    "aid",
    "melee",
    "reach",
    "shield",
    "formation",
    "armor",
    "stealth",
    "supply",
)
CAPABILITY_COUNT = 14
MOD_FAMILY_IDS: Tuple[str, ...] = ("sight", "grip", "load", "care", "field", "signal")
MOD_FAMILY_COUNT = 6
PATTERN_IDS: Tuple[str, ...] = (
    "line",
    "marksman",
    "heavy",
    "skirmisher",
    "sapper",
    "signaller",
    "medic",
    "shield_anchor",
    "reach",
    "duelist",
)
PATTERN_COUNT = 10
CREW_TASK_IDS: Tuple[str, ...] = (
    "hold_lane",
    "assault_point",
    "pick_target",
    "breach_obstacle",
    "scout_route",
    "call_support",
    "treat_casualty",
    "break_formation",
    "resupply",
)
CREW_TASK_TEMPLATE_COUNT = 9
TIERS: Tuple[str, ...] = ("issue", "veteran", "signature")
GENERIC_SOURCES: Tuple[str, ...] = ("baseline", "field_store", "prop", "aid_post")
BLACK_POWDER_POLICIES: Tuple[str, ...] = ("none", "siege_only", "issue")

MIN_KIT_ITEMS = 3
MAX_KIT_ITEMS = 7
MAX_MODS = 2
MAX_TRAITS = 3
RATING_MIN = 0
RATING_MAX = 6
MODIFIER_SCALE = 100
MODIFIER_FACTOR_MIN = 75
MODIFIER_FACTOR_MAX = 125
BALANCE_MAX_TOTAL_GAIN = 0.20
BALANCE_MAX_DOMAIN_GAIN = 1
ITEM_KINDS: Tuple[str, ...] = ("weapon", "gear", "upgrade", "protection")
SLOT_ROLES: Tuple[str, ...] = ("main", "offhand", "protection", "utility", "upgrade")
RECIPES_FIELDS: Tuple[str, ...] = ("pattern_id", "tier", "mods", "wear")
MANIFEST_FIELDS: Tuple[str, ...] = (
    "schema",
    "era_id",
    "sides",
    "default_side",
    "tier_labels",
    "balance_policy",
    "black_powder",
    "supported_patterns",
    "pattern_fallbacks",
    "pattern_bindings",
    "items",
    "mod_bindings",
    "crew_tasks",
    "trait_domains",
    "visual_identity",
)

DEFAULT_MOD_FAMILY_MODIFIERS: Dict[str, Dict[str, int]] = {
    "sight": {"precision": 115},
    "grip": {"melee": 112, "overwatch": 106},
    "load": {"supply": 115, "armor": 108},
    "care": {"aid": 115},
    "field": {"breach": 115, "stealth": 108},
    "signal": {"signal": 115},
}

SHARED_TRAITS: Dict[str, Dict[str, Any]] = {
    "steady_nerves": {
        "kind": "positive",
        "modifiers": {"precision": 110, "overwatch": 110},
        "grants": {},
    },
    "keen_eye": {
        "kind": "positive",
        "modifiers": {"precision": 108, "recon": 115},
        "grants": {},
    },
    "strong_back": {
        "kind": "positive",
        "modifiers": {"armor": 112, "supply": 108},
        "grants": {},
    },
    "quick_hands": {
        "kind": "positive",
        "modifiers": {"melee": 110, "supply": 108},
        "grants": {},
    },
    "iron_gut": {
        "kind": "positive",
        "modifiers": {"overwatch": 110, "formation": 110, "shield": 108},
        "grants": {},
    },
    "field_wise": {
        "kind": "positive",
        "modifiers": {"breach": 112, "stealth": 108, "recon": 105},
        "grants": {},
    },
    "gentle_hands": {
        "kind": "positive",
        "modifiers": {"aid": 118},
        "grants": {},
    },
    "stretcher_bearer": {
        "kind": "positive",
        "modifiers": {"aid": 110},
        "grants": {"aid": 2},
    },
    "swift_step": {
        "kind": "positive",
        "modifiers": {"stealth": 110, "assault": 105},
        "grants": {},
    },
    "short_sighted": {
        "kind": "flaw",
        "modifiers": {"precision": 88, "recon": 90},
        "grants": {},
    },
    "hard_of_hearing": {
        "kind": "flaw",
        "modifiers": {"signal": 90, "recon": 85},
        "grants": {},
    },
    "game_leg": {
        "kind": "flaw",
        "modifiers": {"stealth": 88, "assault": 92},
        "grants": {},
    },
    "by_the_book": {
        "kind": "flaw",
        "modifiers": {"overwatch": 106, "assault": 90},
        "grants": {},
    },
    "green": {
        "kind": "flaw",
        "modifiers": {"formation": 88, "overwatch": 90},
        "grants": {},
    },
    "shaky_hands": {
        "kind": "flaw",
        "modifiers": {"precision": 88, "melee": 90},
        "grants": {},
    },
    "loud_footed": {
        "kind": "flaw",
        "modifiers": {"stealth": 80, "recon": 90},
        "grants": {},
    },
}
SHARED_TRAIT_IDS: Tuple[str, ...] = tuple(SHARED_TRAITS)
SHARED_TRAIT_DOMAINS: Dict[str, Tuple[str, ...]] = {
    trait_id: tuple(sorted(set(spec["modifiers"]) | set(spec["grants"])))
    for trait_id, spec in SHARED_TRAITS.items()
}


class KitPatternError(ValueError):
    """Raised when kit patterns, a manifest, recipe or resolution are invalid."""


def _fail(message: str) -> None:
    raise KitPatternError(message)


def _is_number(value: Any) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool)


def _is_int(value: Any) -> bool:
    return isinstance(value, int) and not isinstance(value, bool)


def _require_mapping(value: Any, label: str) -> Mapping[str, Any]:
    if not isinstance(value, Mapping):
        _fail(f"{label} must be an object")
    return value


def _require_list(value: Any, label: str, *, non_empty: bool = False) -> List[Any]:
    if not isinstance(value, (list, tuple)):
        _fail(f"{label} must be a list")
    items = list(value)
    if non_empty and not items:
        _fail(f"{label} must be a non-empty list")
    return items


def _require_str(mapping: Mapping[str, Any], key: str, label: str) -> str:
    value = mapping.get(key)
    if not isinstance(value, str) or not value.strip():
        _fail(f"{label} missing non-empty {key!r}")
    return value


def _require_exact_keys(mapping: Mapping[str, Any], allowed: Sequence[str], label: str) -> None:
    keys = set(mapping.keys())
    extra = sorted(str(key) for key in keys - set(allowed))
    if extra:
        _fail(f"{label} has unknown field(s): {extra}")
    missing = [key for key in allowed if key not in keys]
    if missing:
        _fail(f"{label} missing field(s): {missing}")


def _require_unique_str_list(
    value: Any,
    label: str,
    *,
    non_empty: bool = True,
    allowed: Optional[Sequence[str]] = None,
) -> List[str]:
    items = _require_list(value, label, non_empty=non_empty)
    out: List[str] = []
    for item in items:
        if not isinstance(item, str) or not item.strip():
            _fail(f"{label} entries must be non-empty strings")
        if item in out:
            _fail(f"{label} contains duplicate {item!r}")
        if allowed is not None and item not in allowed:
            _fail(f"{label} has unknown entry {item!r}")
        out.append(item)
    return out


def validate_patterns(data: Any) -> None:
    """Validate the shared janus-kit-patterns-v1 catalog."""
    doc = _require_mapping(data, "kit patterns")
    allowed = {
        "schema",
        "capability_count",
        "mod_family_count",
        "pattern_count",
        "crew_task_template_count",
        "kit_tiers",
        "tier_caps",
        "capability_rating_range",
        "modifier_scale",
        "modifier_factor_clamp",
        "min_kit_items",
        "max_kit_items",
        "max_mods_per_kit",
        "max_traits",
        "black_powder_policies",
        "generic_sources",
        "capabilities",
        "mod_families",
        "patterns",
        "crew_task_templates",
    }
    _require_exact_keys(doc, sorted(allowed), "kit patterns")
    if doc.get("schema") != PATTERNS_SCHEMA:
        _fail(f"kit patterns schema must be {PATTERNS_SCHEMA!r}")
    expected_counts = {
        "capability_count": CAPABILITY_COUNT,
        "mod_family_count": MOD_FAMILY_COUNT,
        "pattern_count": PATTERN_COUNT,
        "crew_task_template_count": CREW_TASK_TEMPLATE_COUNT,
        "modifier_scale": MODIFIER_SCALE,
        "min_kit_items": MIN_KIT_ITEMS,
        "max_kit_items": MAX_KIT_ITEMS,
        "max_mods_per_kit": MAX_MODS,
        "max_traits": MAX_TRAITS,
    }
    for key, expected in expected_counts.items():
        if not _is_int(doc.get(key)) or doc[key] != expected:
            _fail(f"kit patterns {key} must be {expected}")
    if _require_list(doc.get("kit_tiers"), "kit patterns kit_tiers") != list(TIERS):
        _fail("kit patterns kit_tiers must match issue/veteran/signature")
    tier_caps = _require_mapping(doc.get("tier_caps"), "kit patterns tier_caps")
    _require_exact_keys(
        tier_caps,
        ["max_tier_total_gain", "max_tier_domain_gain"],
        "kit patterns tier_caps",
    )
    total_gain = tier_caps.get("max_tier_total_gain")
    if not _is_number(total_gain) or abs(float(total_gain) - BALANCE_MAX_TOTAL_GAIN) > 1e-9:
        _fail("kit patterns tier_caps max_tier_total_gain must be 0.20")
    if not _is_int(tier_caps.get("max_tier_domain_gain")) or tier_caps["max_tier_domain_gain"] != BALANCE_MAX_DOMAIN_GAIN:
        _fail("kit patterns tier_caps max_tier_domain_gain must be 1")
    rating_range = _require_list(doc.get("capability_rating_range"), "kit patterns capability_rating_range")
    if rating_range != [RATING_MIN, RATING_MAX]:
        _fail("kit patterns capability_rating_range must be [0, 6]")
    clamp_range = _require_list(doc.get("modifier_factor_clamp"), "kit patterns modifier_factor_clamp")
    if clamp_range != [MODIFIER_FACTOR_MIN, MODIFIER_FACTOR_MAX]:
        _fail("kit patterns modifier_factor_clamp must be [75, 125]")
    if _require_list(doc.get("black_powder_policies"), "kit patterns black_powder_policies") != list(
        BLACK_POWDER_POLICIES
    ):
        _fail("kit patterns black_powder_policies mismatch")
    if _require_list(doc.get("generic_sources"), "kit patterns generic_sources") != list(GENERIC_SOURCES):
        _fail("kit patterns generic_sources mismatch")

    capabilities = _require_list(doc.get("capabilities"), "kit patterns capabilities")
    if len(capabilities) != CAPABILITY_COUNT:
        _fail("kit patterns capabilities must define 14 entries")
    seen_caps: List[str] = []
    for index, raw in enumerate(capabilities):
        entry = _require_mapping(raw, f"capability[{index}]")
        _require_exact_keys(entry, ["id", "label", "kind"], f"capability[{index}]")
        cap_id = _require_str(entry, "id", f"capability[{index}]")
        _require_str(entry, "label", f"capability {cap_id}")
        _require_str(entry, "kind", f"capability {cap_id}")
        if cap_id in seen_caps:
            _fail(f"duplicate capability {cap_id!r}")
        seen_caps.append(cap_id)
    if set(seen_caps) != set(CAPABILITIES):
        _fail("kit patterns capabilities must match the 14 canonical capability ids")

    mod_families = _require_mapping(doc.get("mod_families"), "kit patterns mod_families")
    if set(mod_families.keys()) != set(MOD_FAMILY_IDS):
        _fail("kit patterns mod_families must define the 6 canonical families")
    for family_id in MOD_FAMILY_IDS:
        entry = _require_mapping(mod_families[family_id], f"mod family {family_id}")
        _require_exact_keys(entry, ["id", "label", "modifiers", "summary"], f"mod family {family_id}")
        if _require_str(entry, "id", f"mod family {family_id}") != family_id:
            _fail(f"mod family {family_id} id must match key")
        _require_str(entry, "label", f"mod family {family_id}")
        _require_str(entry, "summary", f"mod family {family_id}")
        modifiers = _require_mapping(entry.get("modifiers"), f"mod family {family_id} modifiers")
        if not modifiers:
            _fail(f"mod family {family_id} modifiers must be non-empty")
        for cap, percent in modifiers.items():
            if cap not in CAPABILITIES:
                _fail(f"mod family {family_id} unknown capability {cap!r}")
            if not _is_int(percent) or percent <= 0:
                _fail(f"mod family {family_id} modifier {cap} must be a positive integer percent")

    patterns = _require_mapping(doc.get("patterns"), "kit patterns patterns")
    if set(patterns.keys()) != set(PATTERN_IDS):
        _fail("kit patterns patterns must define the 10 canonical patterns")
    affinity_ids = set(CAPABILITIES) | set(MOD_FAMILY_IDS)
    for pattern_id in PATTERN_IDS:
        entry = _require_mapping(patterns[pattern_id], f"pattern {pattern_id}")
        _require_exact_keys(
            entry,
            ["id", "label", "summary", "core_caps", "core_any", "default_mods"],
            f"pattern {pattern_id}",
        )
        if _require_str(entry, "id", f"pattern {pattern_id}") != pattern_id:
            _fail(f"pattern {pattern_id} id must match key")
        _require_str(entry, "label", f"pattern {pattern_id}")
        _require_str(entry, "summary", f"pattern {pattern_id}")
        core = _require_mapping(entry.get("core_caps"), f"pattern {pattern_id} core_caps")
        if not core:
            _fail(f"pattern {pattern_id} core_caps must be non-empty")
        for cap, minimum in core.items():
            if cap not in CAPABILITIES:
                _fail(f"pattern {pattern_id} core_caps unknown capability {cap!r}")
            if not _is_int(minimum) or minimum < 1 or minimum > RATING_MAX:
                _fail(f"pattern {pattern_id} core_caps {cap} must be an integer 1..6")
        core_any = _require_list(entry.get("core_any"), f"pattern {pattern_id} core_any", non_empty=False)
        for index, raw_alt in enumerate(core_any):
            alt = _require_mapping(raw_alt, f"pattern {pattern_id} core_any[{index}]")
            if not alt:
                _fail(f"pattern {pattern_id} core_any[{index}] must be non-empty")
            for cap, minimum in alt.items():
                if cap not in CAPABILITIES:
                    _fail(f"pattern {pattern_id} core_any[{index}] unknown capability {cap!r}")
                if not _is_int(minimum) or minimum < 1 or minimum > RATING_MAX:
                    _fail(f"pattern {pattern_id} core_any[{index}] {cap} must be an integer 1..6")
        default_mods = _require_unique_str_list(
            entry.get("default_mods"), f"pattern {pattern_id} default_mods", allowed=sorted(affinity_ids)
        )

    templates = _require_mapping(doc.get("crew_task_templates"), "kit patterns crew_task_templates")
    if set(templates.keys()) != set(CREW_TASK_IDS):
        _fail("kit patterns crew_task_templates must define the 9 canonical templates")
    for task_id in CREW_TASK_IDS:
        entry = _require_mapping(templates[task_id], f"crew task template {task_id}")
        _require_exact_keys(
            entry,
            ["id", "purpose", "default_caps", "fallback_model"],
            f"crew task template {task_id}",
        )
        if _require_str(entry, "id", f"crew task template {task_id}") != task_id:
            _fail(f"crew task template {task_id} id must match key")
        _require_str(entry, "purpose", f"crew task template {task_id}")
        _require_unique_str_list(
            entry.get("default_caps"),
            f"crew task template {task_id} default_caps",
            allowed=CAPABILITIES,
        )
        if _require_str(entry, "fallback_model", f"crew task template {task_id}") != "generic_slower":
            _fail(f"crew task template {task_id} fallback_model must be generic_slower")


def validate_trait_catalog(
    catalog: Any,
    capability_ids: Optional[Sequence[str]] = None,
) -> Dict[str, Tuple[str, ...]]:
    """Validate a shared capability-domain trait catalog and return id domains."""
    if callable(catalog):
        catalog = catalog()
    doc = _require_mapping(catalog, "trait catalog")
    allowed_caps = set(capability_ids) if capability_ids is not None else set(CAPABILITIES)
    raw_traits: Any = doc.get("traits", doc)
    entries: List[Mapping[str, Any]] = []
    if isinstance(raw_traits, Mapping):
        for trait_id, value in raw_traits.items():
            if trait_id == "schema":
                continue
            entry = _require_mapping(value, f"trait {trait_id}")
            merged = dict(entry)
            merged.setdefault("id", str(trait_id))
            entries.append(merged)
    else:
        for index, raw in enumerate(_require_list(raw_traits, "trait catalog traits")):
            entries.append(_require_mapping(raw, f"trait[{index}]"))
    domains: Dict[str, Tuple[str, ...]] = {}
    kinds: Dict[str, str] = {}
    for entry in entries:
        label = "trait"
        trait_id = _require_str(entry, "id", label)
        label = f"trait {trait_id}"
        if trait_id in domains:
            _fail(f"duplicate trait id {trait_id!r}")
        kind = _require_str(entry, "kind", label)
        if kind not in ("positive", "flaw"):
            _fail(f"{label} kind must be positive or flaw")
        _require_str(entry, "label", label)
        modifiers_raw = entry.get("capability_modifiers", entry.get("modifiers", {}))
        grants_raw = entry.get("capability_grants", entry.get("grants", {}))
        modifiers = _require_mapping(modifiers_raw, f"{label} modifiers")
        grants = _require_mapping(grants_raw, f"{label} grants")
        if not modifiers and not grants:
            _fail(f"{label} must modify or grant at least one capability domain")
        for cap, percent in modifiers.items():
            if cap not in allowed_caps:
                _fail(f"{label} unknown capability {cap!r}")
            if not _is_int(percent) or percent <= 0:
                _fail(f"{label} modifier {cap} must be a positive integer percent")
        for cap, grant in grants.items():
            if cap not in allowed_caps:
                _fail(f"{label} unknown capability {cap!r}")
            if not _is_number(grant) or float(grant) < 0:
                _fail(f"{label} grant {cap} must be non-negative")
        domains[trait_id] = tuple(sorted(set(modifiers) | set(grants)))
        kinds[trait_id] = kind
    if set(domains) != set(SHARED_TRAIT_IDS):
        _fail("trait catalog must define the 16 canonical shared traits")
    for trait_id, expected_kind in ((tid, SHARED_TRAITS[tid]["kind"]) for tid in SHARED_TRAIT_IDS):
        if kinds[trait_id] != expected_kind:
            _fail(f"trait {trait_id} kind must be {expected_kind}")
    return {trait_id: tuple(sorted(domains[trait_id])) for trait_id in SHARED_TRAIT_IDS}


def _builtin_trait_spec(trait_id: str) -> Dict[str, Any]:
    spec = SHARED_TRAITS[trait_id]
    return {
        "modifiers": dict(spec["modifiers"]),
        "grants": dict(spec["grants"]),
    }


def _trait_specs(
    trait_catalog: Any = None,
) -> Dict[str, Dict[str, Any]]:
    if trait_catalog is None:
        return {trait_id: _builtin_trait_spec(trait_id) for trait_id in SHARED_TRAIT_IDS}
    if callable(trait_catalog):
        trait_catalog = trait_catalog()
    doc = _require_mapping(trait_catalog, "trait catalog")
    raw_traits: Any = doc.get("traits", doc)
    specs: Dict[str, Dict[str, Any]] = {}
    if isinstance(raw_traits, Mapping):
        for trait_id, value in raw_traits.items():
            if trait_id == "schema":
                continue
            entry = _require_mapping(value, f"trait {trait_id}")
            specs[str(trait_id)] = {
                "modifiers": dict(entry.get("capability_modifiers", entry.get("modifiers", {}))),
                "grants": dict(entry.get("capability_grants", entry.get("grants", {}))),
            }
    else:
        for index, raw in enumerate(_require_list(raw_traits, "trait catalog traits")):
            entry = _require_mapping(raw, f"trait[{index}]")
            trait_id = _require_str(entry, "id", "trait")
            specs[trait_id] = {
                "modifiers": dict(entry.get("capability_modifiers", entry.get("modifiers", {}))),
                "grants": dict(entry.get("capability_grants", entry.get("grants", {}))),
            }
    return specs


def _mod_family_modifiers(patterns: Any = None) -> Dict[str, Dict[str, int]]:
    if patterns is None:
        return {family: dict(mods) for family, mods in DEFAULT_MOD_FAMILY_MODIFIERS.items()}
    doc = _require_mapping(patterns, "kit patterns")
    families = _require_mapping(doc.get("mod_families"), "kit patterns mod_families")
    out: Dict[str, Dict[str, int]] = {}
    for family_id in MOD_FAMILY_IDS:
        entry = _require_mapping(families.get(family_id), f"mod family {family_id}")
        modifiers = _require_mapping(entry.get("modifiers"), f"mod family {family_id} modifiers")
        out[family_id] = {str(cap): int(pct) for cap, pct in modifiers.items()}
    return out


def _pattern_defs(patterns: Any = None) -> Dict[str, Dict[str, Any]]:
    if patterns is None:
        return {}
    doc = _require_mapping(patterns, "kit patterns")
    raw_patterns = _require_mapping(doc.get("patterns"), "kit patterns patterns")
    return {str(key): dict(value) for key, value in raw_patterns.items()}


def validate_traits(trait_ids: Any, trait_catalog: Any = None) -> List[str]:
    """Validate a trait id list: known, unique, at most three traits."""
    ids = _require_unique_str_list(trait_ids, "traits", non_empty=False)
    if len(ids) > MAX_TRAITS:
        _fail(f"traits may contain at most {MAX_TRAITS} entries")
    valid = set(_trait_specs(trait_catalog))
    for trait_id in ids:
        if trait_id not in valid:
            _fail(f"unknown trait {trait_id!r}")
    return ids


def is_pattern_deployable(pattern_id: str, manifest: Mapping[str, Any]) -> bool:
    supported = manifest.get("supported_patterns", [])
    if pattern_id in supported:
        return True
    fallbacks = manifest.get("pattern_fallbacks", {})
    if isinstance(fallbacks, Mapping) and pattern_id in fallbacks:
        target = fallbacks[pattern_id]
        return isinstance(target, str) and target in supported
    return False


def validate_recipe(
    recipe: Any,
    *,
    patterns: Any = None,
    manifest: Any = None,
    trait_ids: Any = None,
    era_id: Optional[str] = None,
    side: Optional[str] = None,
) -> Dict[str, Any]:
    """Validate a kit recipe (pattern/tier/mods/wear only; no concrete items)."""
    mapping = _require_mapping(recipe, "kit recipe")
    allowed = set(RECIPES_FIELDS)
    extra = sorted(str(key) for key in set(mapping.keys()) - allowed)
    if extra:
        _fail(f"kit recipe stores forbidden concrete/unknown fields: {extra}")
    missing = [key for key in RECIPES_FIELDS if key not in mapping]
    if missing:
        _fail(f"kit recipe missing field(s): {missing}")
    pattern_id = _require_str(mapping, "pattern_id", "kit recipe")
    tier = _require_str(mapping, "tier", "kit recipe")
    if tier not in TIERS:
        _fail(f"unknown tier {tier!r}")
    wear = mapping.get("wear")
    if not _is_int(wear) or wear < 0:
        _fail("kit recipe wear must be a non-negative integer")
    mods = _require_unique_str_list(mapping.get("mods"), "kit recipe mods", non_empty=False)
    if len(mods) > MAX_MODS:
        _fail(f"kit recipe may carry at most {MAX_MODS} bonded mods")
    for mod_id in mods:
        if mod_id not in MOD_FAMILY_IDS:
            _fail(f"unknown mod family {mod_id!r}")
    pattern_ids = set(PATTERN_IDS)
    if patterns is not None:
        pattern_ids = set(_pattern_defs(patterns).keys())
    if pattern_id not in pattern_ids:
        _fail(f"unknown pattern {pattern_id!r}")
    if trait_ids is not None:
        validate_traits(trait_ids)
    if manifest is not None:
        doc = _require_mapping(manifest, "era kit manifest")
        manifest_era = _require_str(doc, "era_id", "era kit manifest")
        if era_id is not None and era_id != manifest_era:
            _fail(f"kit recipe era {era_id!r} does not match manifest era {manifest_era!r}")
        sides = _require_unique_str_list(doc.get("sides"), "era kit manifest sides")
        if side is not None and side not in sides:
            _fail(f"unknown side {side!r} for era {manifest_era!r}")
        if not is_pattern_deployable(pattern_id, doc):
            _fail(f"pattern {pattern_id!r} is not supported in era {manifest_era!r}")
        mod_bindings = _require_mapping(doc.get("mod_bindings"), "era kit manifest mod_bindings")
        for mod_id in mods:
            if mod_id not in mod_bindings:
                _fail(f"mod family {mod_id!r} has no binding in era {manifest_era!r}")
    return {
        "pattern_id": pattern_id,
        "tier": tier,
        "mods": mods,
        "wear": wear,
    }


def combine_modifier_percent(factors: Sequence[int]) -> int:
    """Multiply integer percentage factors, floor once, then clamp to 75..125."""
    values = list(factors)
    if not values:
        return MODIFIER_SCALE
    product = 1
    for factor in values:
        if not _is_int(factor) or factor <= 0:
            _fail("modifier factors must be positive integers")
        product *= int(factor)
    denominator = MODIFIER_SCALE ** (len(values) - 1)
    factor_pct = product // denominator
    if factor_pct < MODIFIER_FACTOR_MIN:
        return MODIFIER_FACTOR_MIN
    if factor_pct > MODIFIER_FACTOR_MAX:
        return MODIFIER_FACTOR_MAX
    return factor_pct


def effective_rating(base: float, factor_pct: int) -> float:
    """Return base * factor_pct / 100 rounded half-up to two decimals."""
    if not _is_number(base) or not _is_int(factor_pct):
        _fail("effective_rating expects numeric base and integer factor")
    rounded_hundredths = math.floor(float(base) * int(factor_pct) + 0.5)
    return rounded_hundredths / 100.0


def threshold_met(base: float, factor_pct: int, threshold: float) -> bool:
    """Inclusive integer-threshold check: base * factor_pct >= threshold * 100."""
    if not _is_number(base) or not _is_number(threshold) or not _is_int(factor_pct):
        _fail("threshold_met expects numeric arguments")
    return float(base) * int(factor_pct) >= float(threshold) * MODIFIER_SCALE - 1e-9


def _apply_capability_factors(
    base_capabilities: Mapping[str, Any],
    trait_specs: Sequence[Mapping[str, Any]],
    mod_modifiers: Sequence[Mapping[str, int]],
) -> Tuple[Dict[str, int], Dict[str, float], Dict[str, int]]:
    base_with_grants: Dict[str, int] = {}
    for cap in CAPABILITIES:
        value = base_capabilities.get(cap, 0)
        if isinstance(value, bool) or not isinstance(value, (int, float)):
            _fail(f"base capability {cap} must be numeric")
        base_with_grants[cap] = int(value)
    for spec in trait_specs:
        for cap, grant in spec.get("grants", {}).items():
            if cap not in CAPABILITIES:
                _fail(f"unknown granted capability {cap!r}")
            value = max(base_with_grants[cap], int(grant))
            base_with_grants[cap] = value
    factor_inputs: Dict[str, List[int]] = {cap: [] for cap in CAPABILITIES}
    for spec in trait_specs:
        for cap, percent in spec.get("modifiers", {}).items():
            if cap not in CAPABILITIES:
                _fail(f"unknown modified capability {cap!r}")
            factor_inputs[cap].append(int(percent))
    for modifiers in mod_modifiers:
        for cap, percent in modifiers.items():
            if cap not in CAPABILITIES:
                _fail(f"unknown modified capability {cap!r}")
            factor_inputs[cap].append(int(percent))
    factors: Dict[str, int] = {}
    effective: Dict[str, float] = {}
    for cap in CAPABILITIES:
        factor_pct = combine_modifier_percent(factor_inputs[cap])
        factors[cap] = factor_pct
        effective[cap] = effective_rating(base_with_grants[cap], factor_pct)
    return base_with_grants, effective, factors


def apply_trait_modifiers(
    base_capabilities: Mapping[str, Any],
    trait_ids: Sequence[str],
    mod_ids: Sequence[str] = (),
    *,
    patterns: Any = None,
    trait_catalog: Any = None,
) -> Dict[str, Any]:
    """Apply trait grants/modifiers and bonded mods to base capabilities."""
    ids = validate_traits(trait_ids, trait_catalog)
    mod_list = _require_unique_str_list(list(mod_ids), "mods", non_empty=False)
    if len(mod_list) > MAX_MODS:
        _fail(f"at most {MAX_MODS} bonded mods are allowed")
    family_modifiers = _mod_family_modifiers(patterns)
    specs = _trait_specs(trait_catalog)
    selected_traits = [specs[trait_id] for trait_id in ids]
    mod_modifiers: List[Mapping[str, int]] = []
    for mod_id in mod_list:
        if mod_id not in family_modifiers:
            _fail(f"unknown mod family {mod_id!r}")
        mod_modifiers.append(family_modifiers[mod_id])
    base_with_grants, effective, factors = _apply_capability_factors(
        base_capabilities, selected_traits, mod_modifiers
    )
    return {
        "base_with_grants": base_with_grants,
        "effective_capabilities": effective,
        "factor_pct": factors,
    }


def derive_active_trait_domains(
    trait_ids: Sequence[str],
    capabilities: Mapping[str, Any],
    *,
    trait_domains: Optional[Sequence[str]] = None,
    trait_catalog: Any = None,
) -> List[str]:
    """Return trait domains active for this kit/era (dead chips are omitted)."""
    ids = validate_traits(trait_ids, trait_catalog)
    specs = _trait_specs(trait_catalog)
    if trait_domains is not None and not isinstance(trait_domains, (list, tuple, set)):
        _fail("trait_domains must be a list")
    era_allowed = set(trait_domains) if trait_domains is not None else set(CAPABILITIES)
    active = set()
    for trait_id in ids:
        spec = specs[trait_id]
        domains = set(spec.get("modifiers", {})) | set(spec.get("grants", {}))
        for cap in domains:
            if cap in era_allowed and float(capabilities.get(cap, 0)) > 0.0:
                active.add(cap)
    return sorted(active)


def _core_contract_met(pattern: Mapping[str, Any], caps: Mapping[str, Any]) -> bool:
    for cap, minimum in pattern.get("core_caps", {}).items():
        if float(caps.get(cap, 0.0)) + 1e-9 < float(minimum):
            return False
    core_any = pattern.get("core_any", [])
    if core_any:
        any_met = False
        for alternative in core_any:
            if all(
                float(caps.get(cap, 0.0)) + 1e-9 >= float(minimum)
                for cap, minimum in alternative.items()
            ):
                any_met = True
                break
        if not any_met:
            return False
    return True


def derive_soft_labels(
    effective_capabilities: Mapping[str, Any],
    manifest: Mapping[str, Any],
    *,
    patterns: Any = None,
    pattern_id: str = "",
    resolved_pattern_id: Optional[str] = None,
    revive_capable: bool = False,
) -> List[str]:
    """Derive additive era pattern labels from effective capabilities."""
    doc = _require_mapping(manifest, "era kit manifest")
    bindings = _require_mapping(doc.get("pattern_bindings"), "era kit manifest pattern_bindings")
    resolved_pattern = resolved_pattern_id or pattern_id
    labels: List[str] = []
    if resolved_pattern and resolved_pattern in bindings:
        label = str(_require_mapping(bindings[resolved_pattern], "pattern binding").get("label", ""))
        if label:
            labels.append(label)
    pattern_defs = _pattern_defs(patterns)
    if pattern_defs:
        supported = doc.get("supported_patterns", [])
        for candidate in supported:
            if candidate == resolved_pattern or candidate not in pattern_defs:
                continue
            definition = pattern_defs[candidate]
            qualified = _core_contract_met(definition, effective_capabilities)
            if candidate == "medic" and revive_capable:
                qualified = True
            if not qualified:
                continue
            candidate_binding = bindings.get(candidate)
            if not isinstance(candidate_binding, Mapping):
                continue
            candidate_label = str(candidate_binding.get("label", ""))
            if candidate_label and candidate_label not in labels:
                labels.append(candidate_label)
    return labels


def validate_black_powder_policy(manifest: Mapping[str, Any]) -> None:
    """Validate firearm policy: no player firearms unless black_powder is issue."""
    doc = _require_mapping(manifest, "era kit manifest")
    policy = doc.get("black_powder")
    if policy not in BLACK_POWDER_POLICIES:
        _fail(f"unknown black_powder policy {policy!r}")
    items = _require_mapping(doc.get("items"), "era kit manifest items")
    for item_id, raw in items.items():
        item = _require_mapping(raw, f"item {item_id}")
        if "firearm" in item and not isinstance(item.get("firearm"), bool):
            _fail(f"item {item_id} firearm must be a boolean")
        if policy == "none" and item.get("firearm") is True:
            _fail(f"item {item_id} is a firearm but black_powder is none")
    if policy == "issue":
        return
    bindings = _require_mapping(doc.get("pattern_bindings"), "era kit manifest pattern_bindings")
    for pattern_id, raw_binding in bindings.items():
        binding = _require_mapping(raw_binding, f"pattern binding {pattern_id}")
        kits = _require_mapping(binding.get("kits"), f"pattern binding {pattern_id} kits")
        for side, raw_side in kits.items():
            side_kits = _require_mapping(raw_side, f"pattern binding {pattern_id} side {side}")
            for tier, raw_tier in side_kits.items():
                tier_binding = _require_mapping(raw_tier, f"pattern binding {pattern_id} {side} {tier}")
                item_ids = _require_list(tier_binding.get("items"), "kit items")
                for item_id in item_ids:
                    item = items.get(item_id)
                    if isinstance(item, Mapping) and item.get("firearm") is True:
                        _fail(
                            f"pattern {pattern_id} {side} {tier} binds firearm item {item_id} "
                            f"under black_powder {policy!r}"
                        )


def _validate_manifest_item_capabilities(item: Mapping[str, Any], label: str) -> None:
    caps = _require_mapping(item.get("capabilities"), f"{label} capabilities")
    if not caps:
        _fail(f"{label} capabilities must be non-empty")
    for cap, rating in caps.items():
        if cap not in CAPABILITIES:
            _fail(f"{label} unknown capability {cap!r}")
        if not _is_int(rating) or rating < RATING_MIN or rating > RATING_MAX:
            _fail(f"{label} capability {cap} rating must be an integer 0..6")


def validate_era_kit_manifest(
    manifest: Any,
    patterns: Any,
    trait_catalog: Any = None,
) -> None:
    """Strictly validate a janus-era-kit-v1 manifest against the shared catalog."""
    doc = _require_mapping(manifest, "era kit manifest")
    _require_exact_keys(doc, MANIFEST_FIELDS, "era kit manifest")
    if doc.get("schema") != ERA_KIT_SCHEMA:
        _fail(f"era kit manifest schema must be {ERA_KIT_SCHEMA!r}")
    era_id = _require_str(doc, "era_id", "era kit manifest")
    sides = _require_unique_str_list(doc.get("sides"), "era kit manifest sides")
    default_side = _require_str(doc, "default_side", "era kit manifest")
    if default_side not in sides:
        _fail("era kit manifest default_side must be listed in sides")
    tier_labels = _require_mapping(doc.get("tier_labels"), "era kit manifest tier_labels")
    _require_exact_keys(tier_labels, list(TIERS), "era kit manifest tier_labels")
    for tier in TIERS:
        _require_str(tier_labels, tier, "era kit manifest tier_labels")
    balance = _require_mapping(doc.get("balance_policy"), "era kit manifest balance_policy")
    _require_exact_keys(
        balance,
        ["max_tier_total_gain", "max_tier_domain_gain"],
        "era kit manifest balance_policy",
    )
    max_total_gain = balance.get("max_tier_total_gain")
    if not _is_number(max_total_gain) or abs(float(max_total_gain) - BALANCE_MAX_TOTAL_GAIN) > 1e-9:
        _fail("era kit manifest balance_policy max_tier_total_gain must be 0.20")
    max_domain_gain = balance.get("max_tier_domain_gain")
    if not _is_int(max_domain_gain) or max_domain_gain != BALANCE_MAX_DOMAIN_GAIN:
        _fail("era kit manifest balance_policy max_tier_domain_gain must be 1")

    pattern_doc = _require_mapping(patterns, "kit patterns")
    pattern_defs = _pattern_defs(pattern_doc)
    mod_family_modifiers = _mod_family_modifiers(pattern_doc)
    supported = _require_unique_str_list(
        doc.get("supported_patterns"),
        "era kit manifest supported_patterns",
        allowed=sorted(pattern_defs.keys()),
    )
    fallbacks = _require_mapping(doc.get("pattern_fallbacks"), "era kit manifest pattern_fallbacks")
    for source, target in fallbacks.items():
        if source not in pattern_defs:
            _fail(f"pattern fallback source {source!r} is unknown")
        if not isinstance(target, str) or target not in supported:
            _fail(f"pattern fallback target {target!r} must be supported")
        if source in supported:
            _fail(f"pattern fallback source {source!r} is already supported")

    items = _require_mapping(doc.get("items"), "era kit manifest items")
    if not items:
        _fail("era kit manifest items must be non-empty")
    item_fields = {
        "label",
        "sides",
        "era_id",
        "kind",
        "capabilities",
        "slot_role",
        "weapon_id",
        "asset_ref",
        "firearm",
    }
    required_item_fields = {"label", "sides", "era_id", "kind", "capabilities", "slot_role"}
    for item_id, raw_item in items.items():
        item = _require_mapping(raw_item, f"item {item_id}")
        extra = sorted(str(key) for key in set(item.keys()) - item_fields)
        if extra:
            _fail(f"item {item_id} has unknown field(s): {extra}")
        missing = [key for key in required_item_fields if key not in item]
        if missing:
            _fail(f"item {item_id} missing field(s): {missing}")
        _require_str(item, "label", f"item {item_id}")
        item_era = _require_str(item, "era_id", f"item {item_id}")
        if item_era != era_id:
            _fail(f"item {item_id} cross-era {item_era!r} != {era_id!r}")
        _require_unique_str_list(item.get("sides"), f"item {item_id} sides", allowed=sides)
        kind = _require_str(item, "kind", f"item {item_id}")
        if kind not in ITEM_KINDS:
            _fail(f"item {item_id} has invalid kind {kind!r}")
        slot_role = _require_str(item, "slot_role", f"item {item_id}")
        if slot_role not in SLOT_ROLES:
            _fail(f"item {item_id} has invalid slot_role {slot_role!r}")
        _validate_manifest_item_capabilities(item, f"item {item_id}")
        if "firearm" in item and not isinstance(item.get("firearm"), bool):
            _fail(f"item {item_id} firearm must be a boolean")
        if "weapon_id" in item:
            _require_str(item, "weapon_id", f"item {item_id}")
        if "asset_ref" in item:
            ref = _require_str(item, "asset_ref", f"item {item_id}")
            if not ref.startswith("res://"):
                _fail(f"item {item_id} asset_ref must be a res:// path")

    bindings = _require_mapping(doc.get("pattern_bindings"), "era kit manifest pattern_bindings")
    if set(bindings.keys()) != set(supported):
        _fail("era kit manifest pattern_bindings must cover exactly supported_patterns")
    for pattern_id in supported:
        binding = _require_mapping(bindings[pattern_id], f"pattern binding {pattern_id}")
        _require_exact_keys(binding, ["label", "signature", "kits"], f"pattern binding {pattern_id}")
        _require_str(binding, "label", f"pattern binding {pattern_id}")
        _require_str(binding, "signature", f"pattern binding {pattern_id}")
        kits = _require_mapping(binding.get("kits"), f"pattern binding {pattern_id} kits")
        if set(kits.keys()) != set(sides):
            _fail(f"pattern binding {pattern_id} kits must cover every side")
        definition = pattern_defs[pattern_id]
        for side in sides:
            side_kits = _require_mapping(kits[side], f"pattern {pattern_id} side {side}")
            if set(side_kits.keys()) != set(TIERS):
                _fail(f"pattern {pattern_id} side {side} must bind all 3 tiers")
            tier_caps: Dict[str, Dict[str, int]] = {}
            tier_items: Dict[str, List[str]] = {}
            for tier in TIERS:
                tier_raw = _require_mapping(side_kits[tier], f"pattern {pattern_id} {side} {tier}")
                _require_exact_keys(tier_raw, ["items"], f"pattern {pattern_id} {side} {tier}")
                item_ids = _require_unique_str_list(
                    tier_raw.get("items"), f"pattern {pattern_id} {side} {tier} items"
                )
                if not (MIN_KIT_ITEMS <= len(item_ids) <= MAX_KIT_ITEMS):
                    _fail(
                        f"pattern {pattern_id} {side} {tier} must bind "
                        f"{MIN_KIT_ITEMS}-{MAX_KIT_ITEMS} items"
                    )
                caps: Dict[str, int] = {}
                for item_id in item_ids:
                    if item_id not in items:
                        _fail(f"pattern {pattern_id} {side} {tier} unknown item {item_id}")
                    item = items[item_id]
                    if side not in item["sides"]:
                        _fail(f"pattern {pattern_id} {side} {tier} wrong-side item {item_id}")
                    for cap, rating in item["capabilities"].items():
                        caps[cap] = caps.get(cap, 0) + int(rating)
                clamped = {cap: min(RATING_MAX, max(RATING_MIN, caps.get(cap, 0))) for cap in CAPABILITIES}
                if not _core_contract_met(definition, clamped):
                    _fail(f"pattern {pattern_id} {side} {tier} fails pattern core contract")
                tier_caps[tier] = clamped
                tier_items[tier] = list(item_ids)
            issue_items = set(tier_items["issue"])
            veteran_items = set(tier_items["veteran"])
            signature_items = set(tier_items["signature"])
            if any(items[item_id]["kind"] == "upgrade" for item_id in issue_items):
                _fail(f"pattern {pattern_id} {side} issue tier must not include upgrades")
            if not (issue_items < veteran_items < signature_items):
                _fail(f"pattern {pattern_id} {side} tiers must add upgrades monotonically")
            if len(veteran_items - issue_items) != 1 or len(signature_items - veteran_items) != 1:
                _fail(f"pattern {pattern_id} {side} must add one upgrade per tier step")
            issue_caps = tier_caps["issue"]
            for tier in ("veteran", "signature"):
                delta = tier_power_delta(
                    issue_caps, tier_caps[tier], max_total_gain=max_total_gain, max_domain_gain=max_domain_gain
                )
                if not bool(delta["within_total_cap"]):
                    _fail(f"pattern {pattern_id} {side} {tier} exceeds tier total gain cap")
                if not bool(delta["within_domain_cap"]):
                    _fail(f"pattern {pattern_id} {side} {tier} exceeds +{max_domain_gain} per-domain cap")
            for extra_id in (veteran_items - issue_items) | (signature_items - veteran_items):
                upgrade = items[extra_id]
                if upgrade["kind"] != "upgrade":
                    _fail(f"pattern {pattern_id} {side} tier addition {extra_id} must be an upgrade item")
                ratings = list(upgrade["capabilities"].values())
                if len(ratings) != 1 or ratings[0] != 1:
                    _fail(f"pattern {pattern_id} {side} upgrade {extra_id} must add +1 to one capability")

    mod_bindings = _require_mapping(doc.get("mod_bindings"), "era kit manifest mod_bindings")
    if set(mod_bindings.keys()) != set(MOD_FAMILY_IDS):
        _fail("era kit manifest mod_bindings must cover all 6 mod families")
    for family_id in MOD_FAMILY_IDS:
        binding = _require_mapping(mod_bindings[family_id], f"mod binding {family_id}")
        _require_exact_keys(binding, ["label", "visual", "summary"], f"mod binding {family_id}")
        _require_str(binding, "label", f"mod binding {family_id}")
        _require_str(binding, "visual", f"mod binding {family_id}")
        _require_str(binding, "summary", f"mod binding {family_id}")

    trait_domains = _require_unique_str_list(
        doc.get("trait_domains"), "era kit manifest trait_domains", allowed=CAPABILITIES
    )
    domain_set = set(trait_domains)
    for pattern_id in supported:
        definition = pattern_defs[pattern_id]
        for cap in definition.get("core_caps", {}):
            if cap not in domain_set:
                _fail(f"pattern {pattern_id} core capability {cap!r} missing from trait_domains")
    for item_id, item in items.items():
        for cap, rating in item["capabilities"].items():
            if int(rating) > 0 and cap not in domain_set:
                _fail(f"item {item_id} capability {cap!r} missing from trait_domains")
    for family_id in MOD_FAMILY_IDS:
        mod_domains = set(mod_family_modifiers[family_id].keys())
        if not (mod_domains & domain_set):
            _fail(f"mod family {family_id} has no hook in era trait_domains")
    trait_specs = _trait_specs(trait_catalog)
    for trait_id, spec in trait_specs.items():
        domains = set(spec.get("modifiers", {})) | set(spec.get("grants", {}))
        if not (domains & domain_set):
            _fail(f"trait {trait_id} has no hook in era trait_domains")

    crew_tasks = _require_list(doc.get("crew_tasks"), "era kit manifest crew_tasks")
    if not (8 <= len(crew_tasks) <= 9):
        _fail("era kit manifest crew_tasks must declare 8-9 tasks")
    seen_tasks: List[str] = []
    task_fields = {
        "id",
        "label",
        "caps",
        "threshold",
        "fast_seconds",
        "generic_seconds",
        "generic_source",
        "optional",
    }
    for index, raw_task in enumerate(crew_tasks):
        task = _require_mapping(raw_task, f"crew_tasks[{index}]")
        _require_exact_keys(task, sorted(task_fields), f"crew_tasks[{index}]")
        task_id = _require_str(task, "id", f"crew_tasks[{index}]")
        if task_id not in CREW_TASK_IDS:
            _fail(f"unknown crew task id {task_id!r}")
        if task_id in seen_tasks:
            _fail(f"duplicate crew task id {task_id!r}")
        seen_tasks.append(task_id)
        _require_str(task, "label", f"crew task {task_id}")
        caps = _require_unique_str_list(
            task.get("caps"), f"crew task {task_id} caps", allowed=CAPABILITIES
        )
        if not (set(caps) & domain_set):
            _fail(f"crew task {task_id} has no capability hook in trait_domains")
        threshold = task.get("threshold")
        if not _is_number(threshold) or float(threshold) <= 0.0 or float(threshold) > RATING_MAX:
            _fail(f"crew task {task_id} threshold must be in (0, 6]")
        fast_seconds = task.get("fast_seconds")
        generic_seconds = task.get("generic_seconds")
        if not _is_number(fast_seconds) or float(fast_seconds) <= 0.0:
            _fail(f"crew task {task_id} fast_seconds must be positive")
        if not _is_number(generic_seconds) or float(generic_seconds) <= float(fast_seconds):
            _fail(f"crew task {task_id} generic_seconds must exceed fast_seconds")
        source = _require_str(task, "generic_source", f"crew task {task_id}")
        if source not in GENERIC_SOURCES:
            _fail(f"crew task {task_id} generic_source must be one of {GENERIC_SOURCES}")
        optional = task.get("optional")
        if not isinstance(optional, bool):
            _fail(f"crew task {task_id} optional must be a boolean")
        if task_id == "treat_casualty" and not optional:
            _fail("crew task treat_casualty must be optional; revive is never required")
        if not optional and source == "aid_post":
            _fail(f"required crew task {task_id} cannot rely only on aid_post")

    visual = _require_mapping(doc.get("visual_identity"), "era kit manifest visual_identity")
    if set(visual.keys()) != set(sides):
        _fail("era kit manifest visual_identity must cover every side")
    for side in sides:
        side_visual = _require_mapping(visual[side], f"visual identity {side}")
        _require_exact_keys(
            side_visual,
            ["uniform", "headgear", "palette", "insignia", "tier_trim"],
            f"visual identity {side}",
        )
        for key in ("uniform", "headgear", "palette", "insignia"):
            _require_str(side_visual, key, f"visual identity {side}")
        trim = _require_mapping(side_visual.get("tier_trim"), f"visual identity {side} tier_trim")
        _require_exact_keys(trim, list(TIERS), f"visual identity {side} tier_trim")
        for tier in TIERS:
            _require_str(trim, tier, f"visual identity {side} tier_trim")

    validate_black_powder_policy(doc)


def tier_power_delta(
    issue_capabilities: Mapping[str, Any],
    tier_capabilities: Mapping[str, Any],
    *,
    max_total_gain: float = BALANCE_MAX_TOTAL_GAIN,
    max_domain_gain: int = BALANCE_MAX_DOMAIN_GAIN,
) -> Dict[str, Any]:
    """Compute capability deltas and whether a tier stays inside signed caps."""
    issue_total = 0
    tier_total = 0
    domain_deltas: Dict[str, int] = {}
    monotonic = True
    within_domain = True
    for cap in CAPABILITIES:
        issue_value = int(issue_capabilities.get(cap, 0))
        tier_value = int(tier_capabilities.get(cap, 0))
        delta = tier_value - issue_value
        domain_deltas[cap] = delta
        issue_total += issue_value
        tier_total += tier_value
        if delta < 0:
            monotonic = False
        if delta > max_domain_gain:
            within_domain = False
    within_total = tier_total <= issue_total * (1.0 + max_total_gain) + 1e-9
    return {
        "issue_total": issue_total,
        "tier_total": tier_total,
        "total_delta": tier_total - issue_total,
        "domain_deltas": domain_deltas,
        "monotonic": monotonic,
        "within_total_cap": within_total,
        "within_domain_cap": within_domain,
        "within_bounds": monotonic and within_total and within_domain,
        "max_total_gain": max_total_gain,
        "max_domain_gain": max_domain_gain,
    }


def resolve_kit(
    recipe: Mapping[str, Any],
    trait_ids: Sequence[str],
    manifest: Mapping[str, Any],
    era_id: str,
    side: str,
    *,
    patterns: Any = None,
    trait_catalog: Any = None,
    merc_uuid: str = "merc-preview",
) -> Dict[str, Any]:
    """Resolve a kit recipe through an era manifest with zero cross-era/wrong-side leaks."""
    doc = _require_mapping(manifest, "era kit manifest")
    manifest_era = _require_str(doc, "era_id", "era kit manifest")
    if era_id != manifest_era:
        _fail(f"resolve era {era_id!r} does not match manifest era {manifest_era!r}")
    validated = validate_recipe(
        recipe,
        patterns=patterns,
        manifest=doc,
        trait_ids=trait_ids,
        era_id=era_id,
        side=side,
    )
    pattern_id = validated["pattern_id"]
    tier = validated["tier"]
    mods = validated["mods"]
    fallbacks = doc.get("pattern_fallbacks", {})
    fallback_used = pattern_id not in doc["supported_patterns"]
    resolved_pattern = pattern_id
    if fallback_used:
        resolved_pattern = str(fallbacks[pattern_id])
    bindings = _require_mapping(doc.get("pattern_bindings"), "era kit manifest pattern_bindings")
    binding = _require_mapping(bindings.get(resolved_pattern), f"pattern binding {resolved_pattern}")
    kits = _require_mapping(binding.get("kits"), f"pattern binding {resolved_pattern} kits")
    if side not in kits:
        _fail(f"unknown side {side!r} for era {manifest_era!r}")
    side_kits = _require_mapping(kits[side], f"pattern binding {resolved_pattern} side {side}")
    if tier not in side_kits:
        _fail(f"tier {tier!r} is not bound for pattern {resolved_pattern} side {side}")
    tier_binding = _require_mapping(side_kits[tier], "tier binding")
    item_ids = _require_unique_str_list(tier_binding.get("items"), "tier binding items")
    items_map = _require_mapping(doc.get("items"), "era kit manifest items")
    item_labels: List[str] = []
    sums: Dict[str, int] = {cap: 0 for cap in CAPABILITIES}
    for item_id in item_ids:
        if item_id not in items_map:
            _fail(f"kit references unknown item {item_id!r}")
        item = _require_mapping(items_map[item_id], f"item {item_id}")
        item_era = _require_str(item, "era_id", f"item {item_id}")
        if item_era != era_id:
            _fail(f"cross-era item {item_id!r} ({item_era!r}) in era {era_id!r}")
        item_sides = item.get("sides", [])
        if side not in item_sides:
            _fail(f"wrong-side item {item_id!r} for side {side!r}")
        item_labels.append(_require_str(item, "label", f"item {item_id}"))
        caps = _require_mapping(item.get("capabilities"), f"item {item_id} capabilities")
        for cap, rating in caps.items():
            if cap not in CAPABILITIES:
                _fail(f"item {item_id} unknown capability {cap!r}")
            if not _is_int(rating) or rating < RATING_MIN or rating > RATING_MAX:
                _fail(f"item {item_id} capability {cap} rating must be an integer 0..6")
            sums[cap] += int(rating)
    base_capabilities = {cap: min(RATING_MAX, max(RATING_MIN, sums[cap])) for cap in CAPABILITIES}

    trait_specs = _trait_specs(trait_catalog)
    trait_list = list(validate_traits(trait_ids, trait_catalog))
    selected_traits = [trait_specs[item] for item in trait_list]
    family_modifiers = _mod_family_modifiers(patterns)
    mod_bindings = _require_mapping(doc.get("mod_bindings"), "era kit manifest mod_bindings")
    mod_labels: List[str] = []
    mod_modifiers: List[Mapping[str, int]] = []
    for mod_id in mods:
        mod_binding = _require_mapping(mod_bindings.get(mod_id), f"mod binding {mod_id}")
        mod_labels.append(_require_str(mod_binding, "label", f"mod binding {mod_id}"))
        mod_modifiers.append(family_modifiers[mod_id])
    base_with_grants, effective, factors = _apply_capability_factors(
        base_capabilities, selected_traits, mod_modifiers
    )
    era_trait_domains = doc.get("trait_domains")
    active_domains = derive_active_trait_domains(
        trait_list,
        base_with_grants,
        trait_domains=era_trait_domains,
        trait_catalog=trait_catalog,
    )
    revive_capable = threshold_met(base_with_grants["aid"], factors["aid"], 2)
    soft_labels = derive_soft_labels(
        effective,
        doc,
        patterns=patterns,
        pattern_id=pattern_id,
        resolved_pattern_id=resolved_pattern,
        revive_capable=revive_capable,
    )
    pattern_label = _require_str(binding, "label", f"pattern binding {resolved_pattern}")
    visual_map = _require_mapping(doc.get("visual_identity"), "era kit manifest visual_identity")
    side_visual = dict(_require_mapping(visual_map.get(side), f"visual identity {side}"))
    tier_trim = _require_mapping(side_visual.get("tier_trim"), f"visual identity {side} tier_trim")
    visual = {
        "uniform": _require_str(side_visual, "uniform", f"visual identity {side}"),
        "headgear": _require_str(side_visual, "headgear", f"visual identity {side}"),
        "palette": _require_str(side_visual, "palette", f"visual identity {side}"),
        "insignia": _require_str(side_visual, "insignia", f"visual identity {side}"),
        "tier_trim": str(tier_trim.get(tier, "")),
        "pattern_label": pattern_label,
        "signature": str(binding.get("signature", "")),
    }
    tier_labels = _require_mapping(doc.get("tier_labels"), "era kit manifest tier_labels")
    return {
        "merc_uuid": merc_uuid,
        "era_id": era_id,
        "side": side,
        "pattern_id": pattern_id,
        "resolved_pattern_id": resolved_pattern,
        "pattern_label": pattern_label,
        "tier": tier,
        "tier_label": _require_str(tier_labels, tier, "era kit manifest tier_labels"),
        "mods": list(mods),
        "mod_labels": mod_labels,
        "items": list(item_ids),
        "labels": item_labels,
        "base_capabilities": base_capabilities,
        "base_with_grants": base_with_grants,
        "modifier_factors": factors,
        "effective_capabilities": effective,
        "trait_ids": trait_list,
        "active_trait_domains": active_domains,
        "revive_capable": bool(revive_capable),
        "revive_channel_seconds": 3.0 if "stretcher_bearer" in trait_list else 4.0,
        "has_stretcher_bearer": "stretcher_bearer" in trait_list,
        "soft_labels": soft_labels,
        "fallback_used": fallback_used,
        "visual": visual,
        "errors": [],
    }


def resolve_candidate_preview(
    recipe: Mapping[str, Any],
    trait_ids: Sequence[str],
    manifest: Mapping[str, Any],
    era_id: str,
    side: Optional[str] = None,
    *,
    patterns: Any = None,
    trait_catalog: Any = None,
    merc_uuid: str = "merc-preview",
) -> Dict[str, Any]:
    """Resolve a hiring/roster preview through the era manifest."""
    doc = _require_mapping(manifest, "era kit manifest")
    chosen_side = side if side is not None else _require_str(doc, "default_side", "era kit manifest")
    return resolve_kit(
        recipe,
        trait_ids,
        doc,
        era_id,
        chosen_side,
        patterns=patterns,
        trait_catalog=trait_catalog,
        merc_uuid=merc_uuid,
    )


def _seconds_text(value: float) -> str:
    rounded = round(float(value), 2)
    if abs(rounded - round(rounded)) < 1e-9:
        return str(int(round(rounded)))
    return f"{rounded:.2f}".rstrip("0").rstrip(".")


def _task_specialist_seconds(effective_caps: Mapping[str, Any], task: Mapping[str, Any]) -> Tuple[bool, float]:
    caps = task.get("caps", [])
    best = max((float(effective_caps.get(cap, 0.0)) for cap in caps), default=0.0)
    threshold = float(task.get("threshold", 0.0))
    if best + 1e-9 >= threshold:
        return True, float(task.get("fast_seconds", 0.0))
    return False, float(task.get("generic_seconds", 0.0))


def coverage_board(
    players: Sequence[Mapping[str, Any]],
    manifest: Mapping[str, Any],
    patterns: Any = None,
) -> Dict[str, Any]:
    """Advisory per-task coverage board; never ranks or blocks players."""
    doc = _require_mapping(manifest, "era kit manifest")
    tasks = _require_list(doc.get("crew_tasks"), "era kit manifest crew_tasks")
    rows: List[Dict[str, Any]] = []
    warnings: List[str] = []
    any_reviver = any(bool(player.get("revive_capable", False)) for player in players)
    for raw_task in tasks:
        task = _require_mapping(raw_task, "crew task")
        task_id = str(task.get("id", ""))
        label = str(task.get("label", task_id))
        carriers: List[Dict[str, Any]] = []
        fastest = float(task.get("generic_seconds", 0.0))
        for player in players:
            effective = _require_mapping(
                player.get("effective_capabilities", player.get("capabilities", {})),
                "resolved capabilities",
            )
            specialist, seconds = _task_specialist_seconds(effective, task)
            if specialist:
                carriers.append(
                    {
                        "merc_uuid": str(player.get("merc_uuid", "")),
                        "pattern_label": str(player.get("pattern_label", "")),
                        "seconds": seconds,
                    }
                )
                fastest = min(fastest, seconds)
        carriers.sort(key=lambda entry: (float(entry["seconds"]), str(entry["merc_uuid"])))
        generic_seconds = float(task.get("generic_seconds", 0.0))
        generic_source = str(task.get("generic_source", ""))
        generic_fallback = not carriers
        if generic_fallback:
            if task_id == "treat_casualty":
                warnings.append("no qualified reviver: downed casualties cannot be recovered")
            else:
                warnings.append(
                    f"no fast {label.lower()}: generic {_seconds_text(generic_seconds)}s via {generic_source}"
                )
        rows.append(
            {
                "task_id": task_id,
                "label": label,
                "optional": bool(task.get("optional", False)),
                "carriers": carriers,
                "fastest_seconds": round(fastest, 2),
                "generic_seconds": round(generic_seconds, 2),
                "generic_source": generic_source,
                "generic_fallback": generic_fallback,
            }
        )
    has_treat = any(str(task.get("id", "")) == "treat_casualty" for task in tasks)
    if has_treat and not any_reviver and "no qualified reviver: downed casualties cannot be recovered" not in warnings:
        warnings.append("no qualified reviver: downed casualties cannot be recovered")
    return {
        "era_id": str(doc.get("era_id", "")),
        "rows": rows,
        "warnings": warnings,
    }
