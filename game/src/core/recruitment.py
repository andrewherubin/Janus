"""Deterministic recruitment, free intake, paid notices and portable RNG rules.

All random choices use the portable SplitMix64 stream seeded through FNV-1a
domain separation so Python and GDScript replay the same candidates. Catalogs
are plain dictionaries (or a kit-manifest hook callable) supplied by content or
loaded deterministically from the committed data files for default use.
"""

from __future__ import annotations

import itertools
import json
from dataclasses import dataclass, field
from functools import lru_cache
from pathlib import Path
from typing import Any, Dict, List, Mapping, Optional, Sequence, Tuple

from core.mercenary import (
    KIT_TIERS,
    MAX_MODS,
    MOD_FAMILIES,
    RECRUIT_TIERS,
    UNIVERSAL_PATTERNS,
    DeedEntry,
    KitRecipe,
    Look,
    Mercenary,
    Origin,
    Record,
    Scar,
    make_look,
    make_origin,
    sorted_trait_ids,
    trait_domains,
)

MASK64 = (1 << 64) - 1
DATA_DIR = Path(__file__).resolve().parents[2] / "data"

DEFAULT_WW1_SUPPORTED_PATTERNS: Tuple[str, ...] = (
    "line",
    "marksman",
    "heavy",
    "skirmisher",
    "sapper",
    "signaller",
    "medic",
    "duelist",
)

NOTICE_TIERS: Tuple[str, ...] = ("contractor", "specialist", "renowned")


class SplitMix64:
    """Portable 64-bit SplitMix64 generator mirrored exactly in GDScript."""

    def __init__(self, seed: int) -> None:
        self.state = int(seed) & MASK64

    def next_u64(self) -> int:
        self.state = (self.state + 0x9E3779B97F4A7C15) & MASK64
        z = self.state
        z = ((z ^ (z >> 30)) * 0xBF58476D1CE4E5B9) & MASK64
        z = ((z ^ (z >> 27)) * 0x94D049BB133111EB) & MASK64
        return (z ^ (z >> 31)) & MASK64

    def below(self, n: int) -> int:
        if isinstance(n, bool) or not isinstance(n, int) or n <= 0:
            raise ValueError("n must be a positive integer")
        return self.next_u64() % n

    def randrange(self, stop: int) -> int:
        return self.below(stop)

    def choice(self, seq: Sequence[Any]) -> Any:
        if not seq:
            raise ValueError("cannot choose from empty sequence")
        return seq[self.below(len(seq))]

    def random(self) -> float:
        return (self.next_u64() >> 11) / float(1 << 53)

    def shuffle(self, items: List[Any]) -> None:
        for index in range(len(items) - 1, 0, -1):
            other = self.below(index + 1)
            items[index], items[other] = items[other], items[index]


def seed_for(*parts: Any) -> int:
    value = 0xCBF29CE484222325
    for part in parts:
        for char in str(part):
            value ^= ord(char)
            value = (value * 0x100000001B3) & MASK64
        value ^= 0xFF
        value = (value * 0x100000001B3) & MASK64
    return value


@dataclass(frozen=True)
class TierDef:
    tier_id: str
    label: str
    cost: int
    candidates: int
    positives: int
    flaws_min: int
    flaws_max: int
    mild_flaws_only: bool
    mod_chance_percent: int
    guaranteed_mods: int
    kit_tier_odds: Mapping[str, int]
    pattern_choice: bool
    fixed_pattern: Optional[str]
    description: str = ""
    obtained: str = ""

    @property
    def mod_chance(self) -> float:
        return self.mod_chance_percent / 100.0

    @property
    def guaranteed_mod(self) -> bool:
        return self.guaranteed_mods > 0

    @classmethod
    def from_dict(cls, tier_id: str, data: Mapping[str, Any]) -> "TierDef":
        odds_raw = data.get("kit_tier_odds_percent", {})
        odds = {
            "issue": int(odds_raw.get("issue", 0)),
            "veteran": int(odds_raw.get("veteran", 0)),
            "signature": int(odds_raw.get("signature", 0)),
        }
        return cls(
            tier_id=str(tier_id),
            label=str(data.get("label", str(tier_id).title())),
            cost=int(data.get("cost", 0)),
            candidates=int(data.get("candidates", 1)),
            positives=int(data.get("positives", 1)),
            flaws_min=int(data.get("flaws_min", 1)),
            flaws_max=int(data.get("flaws_max", 1)),
            mild_flaws_only=bool(data.get("mild_flaws_only", False)),
            mod_chance_percent=int(data.get("mod_chance_percent", 0)),
            guaranteed_mods=int(data.get("guaranteed_mods", 0)),
            kit_tier_odds=odds,
            pattern_choice=bool(data.get("pattern_choice", False)),
            fixed_pattern=(
                str(data["fixed_pattern"])
                if data.get("fixed_pattern") not in (None, "")
                else None
            ),
            description=str(data.get("description", "")),
            obtained=str(data.get("obtained", "")),
        )

    def to_dict(self) -> Dict[str, Any]:
        return {
            "label": self.label,
            "cost": self.cost,
            "candidates": self.candidates,
            "positives": self.positives,
            "flaws_min": self.flaws_min,
            "flaws_max": self.flaws_max,
            "mild_flaws_only": self.mild_flaws_only,
            "mod_chance_percent": self.mod_chance_percent,
            "guaranteed_mods": self.guaranteed_mods,
            "kit_tier_odds_percent": dict(self.kit_tier_odds),
            "pattern_choice": self.pattern_choice,
            "fixed_pattern": self.fixed_pattern,
            "description": self.description,
            "obtained": self.obtained,
        }


def _read_data_json(relative_path: str) -> Dict[str, Any]:
    path = DATA_DIR / relative_path
    return json.loads(path.read_text(encoding="utf-8"))


@lru_cache(maxsize=None)
def _cached_rules() -> Dict[str, Any]:
    return _read_data_json("company_rules.json")


@lru_cache(maxsize=None)
def _cached_traits() -> Dict[str, Any]:
    return _read_data_json("company_traits.json")


@lru_cache(maxsize=None)
def _cached_identity() -> Dict[str, Any]:
    return _read_data_json("eras/ww1/identity_ww1.json")


@lru_cache(maxsize=None)
def _cached_deeds() -> Dict[str, Any]:
    return _read_data_json("deeds.json")


def default_rules_catalog() -> Dict[str, Any]:
    return json.loads(json.dumps(_cached_rules()))


def default_traits_catalog() -> Dict[str, Any]:
    return json.loads(json.dumps(_cached_traits()))


def default_identity_catalog() -> Dict[str, Any]:
    return json.loads(json.dumps(_cached_identity()))


def default_deeds_catalog() -> Dict[str, Any]:
    return json.loads(json.dumps(_cached_deeds()))


def _resolve_rules(rules_catalog: Optional[Mapping[str, Any]]) -> Mapping[str, Any]:
    return rules_catalog if rules_catalog is not None else _cached_rules()


def _resolve_traits(traits_catalog: Optional[Mapping[str, Any]]) -> Mapping[str, Any]:
    return traits_catalog if traits_catalog is not None else _cached_traits()


def _resolve_identity(identity_catalog: Optional[Mapping[str, Any]]) -> Mapping[str, Any]:
    return identity_catalog if identity_catalog is not None else _cached_identity()


def traits_map(catalog: Optional[Mapping[str, Any]]) -> Mapping[str, Mapping[str, Any]]:
    mapping = _resolve_traits(catalog)
    traits = mapping.get("traits", mapping)
    return traits if isinstance(traits, Mapping) else {}


def tier_defs(rules_catalog: Optional[Mapping[str, Any]] = None) -> Dict[str, TierDef]:
    rules = _resolve_rules(rules_catalog)
    tiers_raw = rules.get("recruitment", {}).get("tiers", {})
    result: Dict[str, TierDef] = {}
    for tier_id, tier_data in tiers_raw.items():
        result[str(tier_id)] = TierDef.from_dict(str(tier_id), tier_data)
    return result


def supported_patterns_for(
    era_id: str = "ww1",
    kit_manifest: Optional[Any] = None,
    supported_patterns: Optional[Sequence[str]] = None,
) -> List[str]:
    """Resolve an era's supported pattern ids from manifest data or a callable.

    ``kit_manifest`` may be a mapping with ``supported_patterns`` or a callable
    ``kit_hook(era_id) -> list[str]`` (the Phase 1B kit manifest hook). The
    shared rule module never imports era kit modules.
    """
    source: Optional[Sequence[str]] = None
    if supported_patterns is not None:
        source = list(supported_patterns)
    elif callable(kit_manifest):
        try:
            resolved = kit_manifest(era_id)
        except TypeError:
            resolved = kit_manifest()
        if isinstance(resolved, Mapping) and "supported_patterns" in resolved:
            source = list(resolved["supported_patterns"])
        elif isinstance(resolved, (list, tuple)):
            source = list(resolved)
    elif isinstance(kit_manifest, Mapping):
        if "supported_patterns" in kit_manifest:
            source = list(kit_manifest["supported_patterns"])
        elif "pattern_bindings" in kit_manifest and isinstance(kit_manifest["pattern_bindings"], Mapping):
            source = list(kit_manifest["pattern_bindings"].keys())
    if source is None:
        if era_id == "ww1":
            source = list(DEFAULT_WW1_SUPPORTED_PATTERNS)
        else:
            source = list(UNIVERSAL_PATTERNS)
    cleaned: List[str] = []
    for pattern_id in source:
        pattern = str(pattern_id)
        if pattern not in UNIVERSAL_PATTERNS:
            raise ValueError(f"unknown universal pattern {pattern!r}")
        if pattern not in cleaned:
            cleaned.append(pattern)
    if not cleaned:
        raise ValueError("supported pattern list must be non-empty")
    return cleaned


def _identity_look_pools(identity: Mapping[str, Any]) -> Dict[str, List[str]]:
    look = identity.get("look", {})
    if not isinstance(look, Mapping):
        look = {}
    return {
        "skin_tone": list(look.get("skin_tones", identity.get("skin_tones", []))),
        "age": list(look.get("ages", identity.get("ages", []))),
        "build": list(look.get("builds", identity.get("builds", []))),
        "facial_hair": list(look.get("facial_hair", identity.get("facial_hair", []))),
    }


def _identity_nicknames(identity: Mapping[str, Any]) -> List[str]:
    names = identity.get("nicknames")
    if not names:
        names = identity.get("callsigns", [])
    return [str(value) for value in names]


def _record_field(item: Any, field_name: str, default: Any = "") -> Any:
    if isinstance(item, Mapping):
        return item.get(field_name, default)
    return getattr(item, field_name, default)


def _company_records(company: Any, *, include_intake: bool = True) -> List[Any]:
    records: List[Any] = []
    for person in getattr(company, "roster", []):
        records.append(person)
    for source in ("hall_of_fame", "veterans", "memorial"):
        records.extend(getattr(company, source, []) or [])
    if include_intake:
        intake = getattr(company, "intake", None)
        if intake is not None:
            candidates = intake.get("candidates", []) if isinstance(intake, Mapping) else getattr(intake, "candidates", [])
            records.extend(candidates or [])
    notice = getattr(company, "notice", None)
    if notice is not None:
        candidates = notice.get("candidates", []) if isinstance(notice, Mapping) else getattr(notice, "candidates", [])
        records.extend(candidates or [])
    return records


def company_used_names(company: Any, *, include_intake: bool = True) -> List[str]:
    names: List[str] = []
    for record in _company_records(company, include_intake=include_intake):
        value = _record_field(record, "name", "")
        if isinstance(value, str) and value:
            names.append(value)
    return names


def company_used_uuids(company: Any, *, include_intake: bool = True) -> List[str]:
    uuids: List[str] = []
    for record in _company_records(company, include_intake=include_intake):
        value = _record_field(record, "uuid", "")
        if isinstance(value, str) and value:
            uuids.append(value)
    return uuids


def company_used_nicknames(company: Any, *, include_intake: bool = True) -> List[str]:
    nicknames: List[str] = []
    for record in _company_records(company, include_intake=include_intake):
        value = _record_field(record, "nickname", _record_field(record, "callsign", ""))
        if isinstance(value, str) and value:
            nicknames.append(value)
    return nicknames


def _unique_name(rng: SplitMix64, identity: Mapping[str, Any], used: set[str]) -> str:
    first_names = [str(value) for value in identity.get("first_names", [])]
    last_names = [str(value) for value in identity.get("last_names", [])]
    if not first_names or not last_names:
        raise ValueError("identity catalog requires first_names and last_names")
    candidate = ""
    for _ in range(64):
        candidate = f"{rng.choice(first_names)} {rng.choice(last_names)}"
        if candidate not in used:
            return candidate
    suffix = 2
    while f"{candidate} {suffix}" in used:
        suffix += 1
    return f"{candidate} {suffix}"


def _unique_uuid(rng: SplitMix64, used: set[str]) -> str:
    for _ in range(64):
        candidate = f"merc-{rng.next_u64():016x}"
        if candidate not in used:
            return candidate
    raise ValueError("unable to allocate unique mercenary uuid")


def _unique_nickname(rng: SplitMix64, identity: Mapping[str, Any], used: set[str]) -> str:
    nicknames = _identity_nicknames(identity)
    if not nicknames:
        raise ValueError("identity catalog requires nicknames")
    candidate = ""
    for _ in range(64):
        candidate = str(rng.choice(nicknames))
        if candidate not in used:
            return candidate
    suffix = 2
    while f"{candidate}-{suffix}" in used:
        suffix += 1
    return f"{candidate}-{suffix}"


def _declared_domains(traits: Mapping[str, Mapping[str, Any]], trait_id: str) -> set[str]:
    entry = traits.get(trait_id, {})
    domains: set[str] = set()
    for key in ("capability_modifiers", "capability_grants"):
        block = entry.get(key, {})
        if isinstance(block, Mapping):
            domains.update(str(domain) for domain in block.keys())
    return domains


def _disjoint_combination(
    traits: Mapping[str, Mapping[str, Any]],
    first_pool: Sequence[str],
    first_count: int,
    second_pool: Sequence[str],
    second_count: int,
) -> List[str]:
    first_combos = list(itertools.combinations(first_pool, first_count))
    second_combos = list(itertools.combinations(second_pool, second_count))
    for positives in first_combos:
        used: set[str] = set()
        ok = True
        for trait_id in positives:
            domains = _declared_domains(traits, trait_id)
            if domains & used:
                ok = False
                break
            used |= domains
        if not ok:
            continue
        for flaws in second_combos:
            if any(trait_id in positives for trait_id in flaws):
                continue
            flaw_domains: set[str] = set()
            flaw_ok = True
            for trait_id in flaws:
                domains = _declared_domains(traits, trait_id)
                if domains & used or domains & flaw_domains:
                    flaw_ok = False
                    break
                flaw_domains |= domains
            if flaw_ok:
                return list(positives) + list(flaws)
    raise ValueError("no disjoint trait combination satisfies the tier budget")


def pick_traits(
    rng: SplitMix64,
    tier: TierDef,
    rules_catalog: Optional[Mapping[str, Any]] = None,
    traits_catalog: Optional[Mapping[str, Any]] = None,
) -> List[str]:
    rules = _resolve_rules(rules_catalog)
    traits = traits_map(traits_catalog)
    positive_pool = sorted_trait_ids(traits, "positive")
    flaw_pool = sorted_trait_ids(traits, "flaw")
    if tier.mild_flaws_only:
        flaw_pool = [
            trait_id
            for trait_id in flaw_pool
            if bool(traits[trait_id].get("mild", False))
        ]
    if len(positive_pool) < tier.positives:
        raise ValueError("not enough positive traits for tier")
    positives_order = list(positive_pool)
    rng.shuffle(positives_order)
    flaw_count = tier.flaws_min
    if tier.flaws_max > tier.flaws_min:
        roll = rng.below(100)
        two_flaw_percent = int(
            rules.get("recruitment", {}).get("volunteer_two_flaw_percent", 35)
        )
        if roll < two_flaw_percent:
            flaw_count = tier.flaws_min + 1
        else:
            flaw_count = tier.flaws_min
        flaw_count = max(tier.flaws_min, min(tier.flaws_max, flaw_count))
    if len(flaw_pool) < flaw_count:
        raise ValueError("not enough flaw traits for tier")
    flaws_order = list(flaw_pool)
    rng.shuffle(flaws_order)
    return _disjoint_combination(
        traits, positives_order, tier.positives, flaws_order, flaw_count
    )


def _roll_kit_tier(rng: SplitMix64, tier: TierDef) -> str:
    roll = rng.below(100)
    issue = int(tier.kit_tier_odds.get("issue", 0))
    veteran = int(tier.kit_tier_odds.get("veteran", 0))
    if roll < issue:
        return "issue"
    if roll < issue + veteran:
        return "veteran"
    return "signature"


def _roll_mods(rng: SplitMix64, tier: TierDef, rules_catalog: Mapping[str, Any]) -> List[str]:
    max_mods = int(rules_catalog.get("trait_rules", {}).get("max_mods", MAX_MODS))
    if tier.guaranteed_mods > 0:
        count = min(max_mods, 1)
        return [str(rng.choice(list(sorted(MOD_FAMILIES))))] if count else []
    roll = rng.below(100)
    if roll < tier.mod_chance_percent:
        return [str(rng.choice(list(sorted(MOD_FAMILIES))))]
    return []


def generate_candidate(
    rng: Any,
    era_id: str = "ww1",
    tier_id: str = "volunteer",
    used_names: Sequence[str] = (),
    used_uuids: Sequence[str] = (),
    pattern_id: Optional[str] = None,
    *,
    used_nicknames: Sequence[str] = (),
    pattern_choice: Optional[str] = None,
    identity_catalog: Optional[Mapping[str, Any]] = None,
    traits_catalog: Optional[Mapping[str, Any]] = None,
    rules_catalog: Optional[Mapping[str, Any]] = None,
    kit_manifest: Optional[Any] = None,
    supported_patterns: Optional[Sequence[str]] = None,
    tier_defs_override: Optional[Mapping[str, TierDef]] = None,
) -> Mercenary:
    """Generate one complete candidate deterministically from ``rng``."""
    if not isinstance(rng, SplitMix64):
        rng = SplitMix64(int(rng))
    identity = _resolve_identity(identity_catalog)
    rules = _resolve_rules(rules_catalog)
    traits = traits_map(traits_catalog)
    defs = tier_defs_override if tier_defs_override is not None else tier_defs(rules)
    if tier_id not in defs:
        raise ValueError(f"unknown recruitment tier {tier_id!r}")
    tier = defs[tier_id]
    requested_pattern = pattern_choice if pattern_choice is not None else pattern_id
    if pattern_choice is not None and pattern_id is not None and pattern_choice != pattern_id:
        raise ValueError("pattern_choice and pattern_id disagree")
    if not isinstance(identity, Mapping):
        raise ValueError("identity catalog must be an object")
    origins = identity.get("origins", {})
    if not isinstance(origins, Mapping) or not origins:
        raise ValueError("identity catalog requires origins")
    look_pools = _identity_look_pools(identity)
    for key, values in look_pools.items():
        if not values:
            raise ValueError(f"identity catalog look pool {key!r} must be non-empty")

    patterns = supported_patterns_for(era_id, kit_manifest, supported_patterns)
    if requested_pattern is None:
        if tier.fixed_pattern:
            requested_pattern = tier.fixed_pattern
        else:
            requested_pattern = str(rng.choice(patterns))
    requested_pattern = str(requested_pattern)
    if requested_pattern not in patterns:
        raise ValueError(f"pattern {requested_pattern!r} is not supported in era {era_id!r}")
    if tier.fixed_pattern and requested_pattern != tier.fixed_pattern:
        raise ValueError(
            f"tier {tier_id!r} requires fixed pattern {tier.fixed_pattern!r}"
        )

    used_name_set = set(str(name) for name in used_names)
    used_uuid_set = set(str(value) for value in used_uuids)
    used_nickname_set = set(str(nickname) for nickname in used_nicknames)

    name = _unique_name(rng, identity, used_name_set)
    merc_uuid = _unique_uuid(rng, used_uuid_set)
    origin_ids = sorted(str(key) for key in origins.keys())
    origin_id = str(rng.choice(origin_ids))
    origin = make_origin(era_id, origin_id, origins[origin_id])
    chosen_pattern = requested_pattern
    kit_tier = _roll_kit_tier(rng, tier)
    trait_ids = pick_traits(rng, tier, rules, traits_catalog)
    mods = _roll_mods(rng, tier, rules)
    look = make_look(
        skin_tone=str(rng.choice(look_pools["skin_tone"])),
        age=str(rng.choice(look_pools["age"])),
        build=str(rng.choice(look_pools["build"])),
        facial_hair=str(rng.choice(look_pools["facial_hair"])),
        identity_catalog=identity,
    )
    nickname = _unique_nickname(rng, identity, used_nickname_set)
    merc = Mercenary(
        uuid=merc_uuid,
        name=name,
        nickname=nickname,
        origin=origin,
        look=look,
        recruit_tier=tier_id,
        traits=trait_ids,
        kit=KitRecipe(pattern_id=chosen_pattern, tier=kit_tier, mods=mods, wear=0),
        wounded=False,
        deeds=[],
        scars=[],
        record=Record(),
    )
    merc.validate(
        trait_catalog=traits_catalog if traits_catalog is not None else _cached_traits(),
        identity_catalog=identity,
    )
    return merc


def _state_get(state: Any, key: str, default: Any = None) -> Any:
    if isinstance(state, Mapping):
        return state.get(key, default)
    return getattr(state, key, default)


def _state_set(state: Any, key: str, value: Any) -> None:
    if isinstance(state, Mapping):
        state[key] = value
    else:
        setattr(state, key, value)


def _candidates_list(state: Any) -> List[Mercenary]:
    return _state_get(state, "candidates", []) or []


def _ledger_funds(company: Any) -> int:
    ledger = company.ledger
    if isinstance(ledger, Mapping):
        return int(ledger.get("funds", 0))
    return int(getattr(ledger, "funds", 0))


def _ledger_append(company: Any, entry: Dict[str, Any]) -> None:
    ledger = company.ledger
    if isinstance(ledger, Mapping):
        ledger.setdefault("entries", []).append(entry)
    else:
        ledger.entries.append(entry)


def roll_intake(
    company: Any,
    *,
    identity_catalog: Optional[Mapping[str, Any]] = None,
    traits_catalog: Optional[Mapping[str, Any]] = None,
    rules_catalog: Optional[Mapping[str, Any]] = None,
    kit_manifest: Optional[Any] = None,
    supported_patterns: Optional[Sequence[str]] = None,
    count: Optional[int] = None,
) -> List[Mercenary]:
    """Roll the persisted free Volunteer intake (3 distinct patterns)."""
    rules = _resolve_rules(rules_catalog)
    era_id = str(getattr(company, "active_era_id", "ww1"))
    intake = company.intake
    cycle = int(getattr(company, "cycle", 0))
    nonce = int(_state_get(intake, "nonce", 0))
    intake_count = int(count if count is not None else rules.get("recruitment", {}).get("intake_count", 3))
    patterns = supported_patterns_for(era_id, kit_manifest, supported_patterns)
    if len(patterns) < intake_count:
        raise ValueError(
            f"era {era_id!r} supports {len(patterns)} patterns, need {intake_count} distinct intake patterns"
        )
    rng = SplitMix64(seed_for(company.seed, "intake", cycle, nonce, era_id))
    patterns_order = list(patterns)
    rng.shuffle(patterns_order)
    used_names = company_used_names(company, include_intake=False)
    used_uuids = company_used_uuids(company, include_intake=False)
    used_nicknames = company_used_nicknames(company, include_intake=False)
    defs = tier_defs(rules)
    if "volunteer" not in defs:
        raise ValueError("rules catalog missing volunteer tier")
    candidates: List[Mercenary] = []
    for index in range(intake_count):
        candidate = generate_candidate(
            rng,
            era_id,
            "volunteer",
            used_names,
            used_uuids,
            pattern_id=patterns_order[index % len(patterns_order)],
            used_nicknames=used_nicknames,
            identity_catalog=identity_catalog,
            traits_catalog=traits_catalog,
            rules_catalog=rules,
            kit_manifest=kit_manifest,
            supported_patterns=supported_patterns,
            tier_defs_override=defs,
        )
        used_names.append(candidate.name)
        used_uuids.append(candidate.uuid)
        used_nicknames.append(candidate.nickname)
        candidates.append(candidate)
    _state_set(intake, "candidates", candidates)
    _state_set(intake, "cycle", cycle)
    _state_set(intake, "era_id", era_id)
    return candidates


def post_notice(
    company: Any,
    tier_id: str,
    pattern_choice: Optional[str] = None,
    *,
    identity_catalog: Optional[Mapping[str, Any]] = None,
    traits_catalog: Optional[Mapping[str, Any]] = None,
    rules_catalog: Optional[Mapping[str, Any]] = None,
    kit_manifest: Optional[Any] = None,
    supported_patterns: Optional[Sequence[str]] = None,
) -> bool:
    """Post the once-per-cycle paid notice; returns False without charging."""
    rules = _resolve_rules(rules_catalog)
    rec = rules.get("recruitment", {})
    notice_tiers = list(rec.get("notice_tiers", NOTICE_TIERS))
    if tier_id not in notice_tiers:
        return False
    defs = tier_defs(rules)
    if tier_id not in defs:
        return False
    tier = defs[tier_id]
    notice = company.notice
    if bool(_state_get(notice, "used", False)):
        return False
    if int(_state_get(notice, "cycle", -1)) == int(getattr(company, "cycle", 0)) and _state_get(
        notice, "tier", None
    ) not in (None, ""):
        return False
    max_roster = int(rules.get("max_roster", 3))
    if len(getattr(company, "roster", [])) >= max_roster:
        return False
    if len(_candidates_list(notice)) > 0:
        return False
    if _ledger_funds(company) < tier.cost:
        return False
    era_id = str(getattr(company, "active_era_id", "ww1"))
    patterns = supported_patterns_for(era_id, kit_manifest, supported_patterns)
    if pattern_choice is None:
        chosen_pattern = patterns[0]
    else:
        chosen_pattern = str(pattern_choice)
        if chosen_pattern not in patterns:
            return False
    ledger_before = _ledger_funds(company)
    cycle = int(getattr(company, "cycle", 0))
    rng = SplitMix64(
        seed_for(company.seed, "notice", cycle, era_id, tier_id, chosen_pattern)
    )
    candidates_count = int(tier.candidates if tier.candidates else rec.get("notice_candidates", 2))
    if len(patterns) < candidates_count:
        return False
    other_patterns = [p for p in patterns if p != chosen_pattern]
    rng.shuffle(other_patterns)
    pattern_sequence = [chosen_pattern] + other_patterns[: candidates_count - 1]
    used_names = company_used_names(company)
    used_uuids = company_used_uuids(company)
    used_nicknames = company_used_nicknames(company)
    candidates: List[Mercenary] = []
    for index in range(candidates_count):
        candidate = generate_candidate(
            rng,
            era_id,
            tier_id,
            used_names,
            used_uuids,
            pattern_id=pattern_sequence[index],
            used_nicknames=used_nicknames,
            identity_catalog=identity_catalog,
            traits_catalog=traits_catalog,
            rules_catalog=rules,
            kit_manifest=kit_manifest,
            supported_patterns=supported_patterns,
            tier_defs_override=defs,
        )
        used_names.append(candidate.name)
        used_uuids.append(candidate.uuid)
        used_nicknames.append(candidate.nickname)
        candidates.append(candidate)

    ledger = company.ledger
    if isinstance(ledger, Mapping):
        ledger["funds"] = ledger_before - tier.cost
    else:
        ledger.funds = ledger_before - tier.cost
    _ledger_append(
        company,
        {
            "kind": "recruitment_notice",
            "tier": tier_id,
            "amount": -tier.cost,
            "cycle": cycle,
            "ledger_before": ledger_before,
            "ledger_after": ledger_before - tier.cost,
        },
    )
    _state_set(notice, "used", True)
    _state_set(notice, "cycle", cycle)
    _state_set(notice, "tier", tier_id)
    _state_set(notice, "cost", tier.cost)
    _state_set(notice, "pattern_choice", chosen_pattern)
    _state_set(notice, "candidates", candidates)
    return True


def hire_candidate(company: Any, source: str, index: int) -> Optional[Mercenary]:
    """Sign candidate ``index`` from ``intake`` or ``notice`` (free)."""
    rules = _resolve_rules(None)
    max_roster = int(getattr(company, "max_roster", rules.get("max_roster", 3)))
    if len(getattr(company, "roster", [])) >= max_roster:
        return None
    if isinstance(index, bool) or not isinstance(index, int) or index < 0:
        return None
    if source == "intake":
        container = company.intake
    elif source == "notice":
        container = company.notice
    else:
        raise ValueError(f"unknown hire source {source!r}")
    candidates = _candidates_list(container)
    if index >= len(candidates):
        return None
    merc = candidates.pop(index)
    _state_set(container, "candidates", candidates)
    company.roster.append(merc)
    return merc


def advance_cycle(
    company: Any,
    *,
    identity_catalog: Optional[Mapping[str, Any]] = None,
    traits_catalog: Optional[Mapping[str, Any]] = None,
    rules_catalog: Optional[Mapping[str, Any]] = None,
    kit_manifest: Optional[Any] = None,
    supported_patterns: Optional[Sequence[str]] = None,
    count: Optional[int] = None,
) -> List[Mercenary]:
    """Advance one contract cycle: clear notice and roll fresh free intake."""
    company.cycle = int(getattr(company, "cycle", 0)) + 1
    notice = company.notice
    _state_set(notice, "cycle", company.cycle)
    _state_set(notice, "used", False)
    _state_set(notice, "tier", None)
    _state_set(notice, "cost", 0)
    _state_set(notice, "pattern_choice", None)
    _state_set(notice, "candidates", [])
    intake = company.intake
    _state_set(intake, "nonce", 0)
    _state_set(intake, "cycle", company.cycle)
    _state_set(intake, "era_id", str(getattr(company, "active_era_id", "ww1")))
    return roll_intake(
        company,
        identity_catalog=identity_catalog,
        traits_catalog=traits_catalog,
        rules_catalog=rules_catalog,
        kit_manifest=kit_manifest,
        supported_patterns=supported_patterns,
        count=count,
    )


def ensure_free_floor(
    company: Any,
    *,
    identity_catalog: Optional[Mapping[str, Any]] = None,
    traits_catalog: Optional[Mapping[str, Any]] = None,
    rules_catalog: Optional[Mapping[str, Any]] = None,
    kit_manifest: Optional[Any] = None,
    supported_patterns: Optional[Sequence[str]] = None,
    count: Optional[int] = None,
) -> bool:
    """Emergency £0 refill when roster is empty and intake has no candidates."""
    if getattr(company, "roster", []):
        return False
    intake = company.intake
    if _candidates_list(intake):
        return False
    rules = _resolve_rules(rules_catalog)
    refill_count = int(
        count
        if count is not None
        else rules.get("recruitment", {}).get("emergency_refill_count", 3)
    )
    _state_set(intake, "nonce", int(_state_get(intake, "nonce", 0)) + 1)
    _state_set(intake, "era_id", str(getattr(company, "active_era_id", "ww1")))
    candidates = roll_intake(
        company,
        identity_catalog=identity_catalog,
        traits_catalog=traits_catalog,
        rules_catalog=rules_catalog,
        kit_manifest=kit_manifest,
        supported_patterns=supported_patterns,
        count=refill_count,
    )
    ledger_before = _ledger_funds(company)
    _ledger_append(
        company,
        {
            "kind": "emergency_volunteer_intake",
            "amount": 0,
            "cycle": int(getattr(company, "cycle", 0)),
            "ledger_before": ledger_before,
            "ledger_after": ledger_before,
            "candidates": [merc.uuid for merc in candidates],
        },
    )
    return True
