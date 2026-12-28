"""Pure v4 mercenary person record and kit recipe rules (stdlib only).

A mercenary is a named person with a civilian origin snapshot, a stable look,
an immutable recruitment tier and trait list, a personal kit recipe (pattern,
bounded kit tier, up to two bonded mod families and cosmetic wear) and an
append-only record of deeds, scars and service counters. Legacy class, rarity,
level, XP, equipment and shared-stash fields are rejected by strict validation.
"""

from __future__ import annotations

from dataclasses import dataclass, field
from typing import Any, Dict, Iterable, List, Mapping, Optional, Sequence

MAX_TRAITS = 3
MAX_POSITIVES = 2
MAX_MODS = 2
FULL_MAX_HEALTH = 100
WOUNDED_MAX_HEALTH = 70

RECRUIT_TIERS = ("founder", "volunteer", "contractor", "specialist", "renowned")
KIT_TIERS = ("issue", "veteran", "signature")
MOD_FAMILIES = ("sight", "grip", "load", "care", "field", "signal")
UNIVERSAL_PATTERNS = (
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
CAPABILITY_DOMAINS = (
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

LEGACY_FIELDS = frozenset(
    {
        "class_type",
        "role",
        "rarity",
        "level",
        "xp",
        "specializations",
        "unlocked_specializations",
        "equipment",
        "max_health",
        "health",
        "bleed_timer",
        "state",
        "class_capacity",
        "callsign",
        "origin_era",
        "origin_id",
        "origin_label",
        "background",
        "skin_tone",
        "uniform_palette",
        "helmet_variant",
        "gear_variant",
        "model_variant",
        "player_xp",
        "player_level",
    }
)

PERSON_FIELDS = (
    "uuid",
    "name",
    "nickname",
    "origin",
    "look",
    "recruit_tier",
    "traits",
    "kit",
    "wounded",
    "deeds",
    "scars",
    "record",
)
KIT_FIELDS = ("pattern_id", "tier", "mods", "wear")
ORIGIN_FIELDS = ("era_id", "origin_id", "label", "background")
LOOK_FIELDS = ("skin_tone", "age", "build", "facial_hair")
LOOK_OPTIONAL_FIELDS = ("accessory", "face_seed")
DEED_ENTRY_FIELDS = ("deed_id", "contract_id", "mission_id", "era_id", "side", "hard")
SCAR_FIELDS = ("mission_id", "contract_id", "label", "era_id", "side")
RECORD_INT_FIELDS = (
    "contracts",
    "hard_contracts",
    "extracted",
    "hard_extracted",
    "downed",
    "optional_objectives",
)
RECORD_LAST_FIELDS = ("last_contract_id", "last_mission_id", "last_era_id", "last_side")
RECORD_FIELDS = RECORD_INT_FIELDS + RECORD_LAST_FIELDS


class MercenaryValidationError(ValueError):
    """Strict v4 person/kit/record data failed validation."""


def _fail(message: str) -> None:
    raise MercenaryValidationError(message)


def _require_mapping(value: Any, label: str) -> Mapping[str, Any]:
    if not isinstance(value, Mapping):
        _fail(f"{label} must be an object")
    return value


def _require_exact_keys(
    mapping: Mapping[str, Any],
    allowed: Sequence[str],
    label: str,
    *,
    required: Optional[Sequence[str]] = None,
) -> None:
    keys = set(mapping.keys())
    allowed_set = set(allowed)
    unknown = sorted(str(key) for key in keys - allowed_set)
    if unknown:
        legacy = [key for key in unknown if key in LEGACY_FIELDS]
        if legacy:
            _fail(f"{label} contains legacy field(s): {', '.join(legacy)}")
        _fail(f"{label} contains unknown field(s): {', '.join(unknown)}")
    required_set = set(allowed if required is None else required)
    missing = sorted(required_set - keys)
    if missing:
        _fail(f"{label} missing field(s): {', '.join(missing)}")


def _require_str(mapping: Mapping[str, Any], key: str, label: str, *, allow_empty: bool = False) -> str:
    value = mapping.get(key)
    if not isinstance(value, str):
        _fail(f"{label}.{key} must be a string")
    if not allow_empty and not value.strip():
        _fail(f"{label}.{key} must be non-empty")
    return value


def _require_bool(mapping: Mapping[str, Any], key: str, label: str) -> bool:
    value = mapping.get(key)
    if not isinstance(value, bool):
        _fail(f"{label}.{key} must be a boolean")
    return value


def _require_non_negative_int(mapping: Mapping[str, Any], key: str, label: str) -> int:
    value = mapping.get(key)
    if isinstance(value, bool) or not isinstance(value, int):
        _fail(f"{label}.{key} must be an integer")
    if value < 0:
        _fail(f"{label}.{key} must be non-negative")
    return value


def _require_optional_str(mapping: Mapping[str, Any], key: str, label: str) -> Optional[str]:
    value = mapping.get(key)
    if value is None:
        return None
    if not isinstance(value, str) or not value.strip():
        _fail(f"{label}.{key} must be a non-empty string or null")
    return value


def _check_legacy_keys(mapping: Mapping[str, Any], label: str) -> None:
    legacy = sorted(key for key in mapping.keys() if key in LEGACY_FIELDS)
    if legacy:
        _fail(f"{label} contains legacy field(s): {', '.join(str(key) for key in legacy)}")


@dataclass
class Origin:
    era_id: str
    origin_id: str
    label: str
    background: str

    def to_dict(self) -> Dict[str, str]:
        return {
            "era_id": self.era_id,
            "origin_id": self.origin_id,
            "label": self.label,
            "background": self.background,
        }

    @classmethod
    def from_dict(cls, data: Any) -> "Origin":
        mapping = _require_mapping(data, "origin")
        _require_exact_keys(mapping, ORIGIN_FIELDS, "origin")
        origin = cls(
            era_id=_require_str(mapping, "era_id", "origin"),
            origin_id=_require_str(mapping, "origin_id", "origin"),
            label=_require_str(mapping, "label", "origin"),
            background=_require_str(mapping, "background", "origin"),
        )
        return origin

    def validate(self) -> None:
        if not self.era_id.strip() or not self.origin_id.strip():
            _fail("origin era_id and origin_id must be non-empty")
        if not self.label.strip() or not self.background.strip():
            _fail("origin label and background must be non-empty")


@dataclass
class Look:
    skin_tone: str
    age: str
    build: str
    facial_hair: str
    accessory: Optional[str] = None
    face_seed: Optional[int] = None

    def to_dict(self) -> Dict[str, Any]:
        payload: Dict[str, Any] = {
            "skin_tone": self.skin_tone,
            "age": self.age,
            "build": self.build,
            "facial_hair": self.facial_hair,
        }
        if self.accessory is not None:
            payload["accessory"] = self.accessory
        if self.face_seed is not None:
            payload["face_seed"] = self.face_seed
        return payload

    @classmethod
    def from_dict(cls, data: Any) -> "Look":
        mapping = _require_mapping(data, "look")
        _require_exact_keys(
            mapping,
            LOOK_FIELDS + LOOK_OPTIONAL_FIELDS,
            "look",
            required=LOOK_FIELDS,
        )
        accessory = mapping.get("accessory")
        if accessory is not None and (not isinstance(accessory, str) or not accessory.strip()):
            _fail("look.accessory must be a non-empty string")
        face_seed = mapping.get("face_seed")
        if face_seed is not None and (
            isinstance(face_seed, bool) or not isinstance(face_seed, int) or face_seed < 0
        ):
            _fail("look.face_seed must be a non-negative integer")
        look = cls(
            skin_tone=_require_str(mapping, "skin_tone", "look"),
            age=_require_str(mapping, "age", "look"),
            build=_require_str(mapping, "build", "look"),
            facial_hair=_require_str(mapping, "facial_hair", "look"),
            accessory=accessory,
            face_seed=face_seed,
        )
        look.validate()
        return look

    def validate(self, identity_catalog: Optional[Mapping[str, Any]] = None) -> None:
        if not self.skin_tone.strip() or not self.age.strip():
            _fail("look skin_tone and age must be non-empty")
        if not self.build.strip() or not self.facial_hair.strip():
            _fail("look build and facial_hair must be non-empty")
        if identity_catalog is None:
            return
        look_pools = identity_catalog.get("look", {})
        pools = {
            "skin_tone": look_pools.get("skin_tones", identity_catalog.get("skin_tones", [])),
            "age": look_pools.get("ages", identity_catalog.get("ages", [])),
            "build": look_pools.get("builds", identity_catalog.get("builds", [])),
            "facial_hair": look_pools.get("facial_hair", identity_catalog.get("facial_hair", [])),
        }
        for field_name, options in pools.items():
            if options and getattr(self, field_name) not in options:
                _fail(f"look.{field_name} {getattr(self, field_name)!r} is not in the identity look pool")


def make_origin(era_id: str, origin_id: str, entry: Mapping[str, Any]) -> Origin:
    mapping = _require_mapping(entry, f"origin catalog entry {origin_id!r}")
    origin = Origin(
        era_id=str(era_id),
        origin_id=str(origin_id),
        label=str(mapping.get("label", "")),
        background=str(mapping.get("background", "")),
    )
    origin.validate()
    return origin


def validate_look(look: Look, identity_catalog: Optional[Mapping[str, Any]] = None) -> None:
    look.validate(identity_catalog)


def make_look(
    skin_tone: str,
    age: str,
    build: str,
    facial_hair: str,
    identity_catalog: Optional[Mapping[str, Any]] = None,
    *,
    accessory: Optional[str] = None,
    face_seed: Optional[int] = None,
) -> Look:
    look = Look(
        skin_tone=skin_tone,
        age=age,
        build=build,
        facial_hair=facial_hair,
        accessory=accessory,
        face_seed=face_seed,
    )
    look.validate(identity_catalog)
    return look


@dataclass
class KitRecipe:
    pattern_id: str = "line"
    tier: str = "issue"
    mods: List[str] = field(default_factory=list)
    wear: int = 0

    def to_dict(self) -> Dict[str, Any]:
        recipe = {
            "pattern_id": self.pattern_id,
            "tier": self.tier,
            "mods": list(self.mods),
            "wear": self.wear,
        }
        self.validate()
        return recipe

    @classmethod
    def from_dict(cls, data: Any) -> "KitRecipe":
        mapping = _require_mapping(data, "kit")
        legacy_hits = sorted(
            key
            for key in mapping.keys()
            if key
            in {
                "items",
                "item_ids",
                "item_id",
                "slot",
                "slots",
                "primary",
                "primary_item",
                "sidearm",
                "equipment",
                "gear",
            }
        )
        if legacy_hits:
            _fail(f"kit contains concrete item/slot field(s): {', '.join(legacy_hits)}")
        _require_exact_keys(mapping, KIT_FIELDS, "kit")
        mods = mapping.get("mods")
        if not isinstance(mods, list):
            _fail("kit.mods must be a list")
        recipe = cls(
            pattern_id=_require_str(mapping, "pattern_id", "kit"),
            tier=_require_str(mapping, "tier", "kit"),
            mods=list(mods),
            wear=_require_non_negative_int(mapping, "wear", "kit"),
        )
        recipe.validate()
        return recipe

    def validate(self) -> None:
        if self.pattern_id not in UNIVERSAL_PATTERNS:
            _fail(f"kit.pattern_id {self.pattern_id!r} is not a universal pattern")
        if self.tier not in KIT_TIERS:
            _fail(f"kit.tier {self.tier!r} is not one of {KIT_TIERS}")
        if not isinstance(self.mods, list):
            _fail("kit.mods must be a list")
        if len(self.mods) > MAX_MODS:
            _fail(f"kit.mods may hold at most {MAX_MODS} bonded mods")
        seen: set[str] = set()
        for mod_id in self.mods:
            if not isinstance(mod_id, str) or mod_id not in MOD_FAMILIES:
                _fail(f"kit.mods contains unknown mod family {mod_id!r}")
            if mod_id in seen:
                _fail(f"kit.mods contains duplicate mod family {mod_id!r}")
            seen.add(mod_id)
        if isinstance(self.wear, bool) or not isinstance(self.wear, int) or self.wear < 0:
            _fail("kit.wear must be a non-negative integer")


@dataclass
class DeedEntry:
    deed_id: str
    contract_id: str
    mission_id: str
    era_id: str
    side: str
    hard: bool = False

    def to_dict(self) -> Dict[str, Any]:
        self.validate()
        return {
            "deed_id": self.deed_id,
            "contract_id": self.contract_id,
            "mission_id": self.mission_id,
            "era_id": self.era_id,
            "side": self.side,
            "hard": self.hard,
        }

    @classmethod
    def from_dict(cls, data: Any) -> "DeedEntry":
        mapping = _require_mapping(data, "deed")
        _require_exact_keys(mapping, DEED_ENTRY_FIELDS, "deed")
        entry = cls(
            deed_id=_require_str(mapping, "deed_id", "deed"),
            contract_id=_require_str(mapping, "contract_id", "deed"),
            mission_id=_require_str(mapping, "mission_id", "deed"),
            era_id=_require_str(mapping, "era_id", "deed"),
            side=_require_str(mapping, "side", "deed"),
            hard=_require_bool(mapping, "hard", "deed"),
        )
        entry.validate()
        return entry

    def validate(self) -> None:
        for field_name in ("deed_id", "contract_id", "mission_id", "era_id", "side"):
            value = getattr(self, field_name)
            if not isinstance(value, str) or not value.strip():
                _fail(f"deed.{field_name} must be a non-empty string")
        if not isinstance(self.hard, bool):
            _fail("deed.hard must be a boolean")


@dataclass
class Scar:
    mission_id: str
    contract_id: str
    label: str
    era_id: str
    side: str

    def to_dict(self) -> Dict[str, str]:
        self.validate()
        return {
            "mission_id": self.mission_id,
            "contract_id": self.contract_id,
            "label": self.label,
            "era_id": self.era_id,
            "side": self.side,
        }

    @classmethod
    def from_dict(cls, data: Any) -> "Scar":
        mapping = _require_mapping(data, "scar")
        _require_exact_keys(mapping, SCAR_FIELDS, "scar")
        scar = cls(
            mission_id=_require_str(mapping, "mission_id", "scar"),
            contract_id=_require_str(mapping, "contract_id", "scar"),
            label=_require_str(mapping, "label", "scar"),
            era_id=_require_str(mapping, "era_id", "scar"),
            side=_require_str(mapping, "side", "scar"),
        )
        scar.validate()
        return scar

    def validate(self) -> None:
        for field_name in SCAR_FIELDS:
            value = getattr(self, field_name)
            if not isinstance(value, str) or not value.strip():
                _fail(f"scar.{field_name} must be a non-empty string")


@dataclass
class Record:
    contracts: int = 0
    hard_contracts: int = 0
    extracted: int = 0
    hard_extracted: int = 0
    downed: int = 0
    optional_objectives: int = 0
    last_contract_id: Optional[str] = None
    last_mission_id: Optional[str] = None
    last_era_id: Optional[str] = None
    last_side: Optional[str] = None

    def to_dict(self) -> Dict[str, Any]:
        self.validate()
        return {
            "contracts": self.contracts,
            "hard_contracts": self.hard_contracts,
            "extracted": self.extracted,
            "hard_extracted": self.hard_extracted,
            "downed": self.downed,
            "optional_objectives": self.optional_objectives,
            "last_contract_id": self.last_contract_id,
            "last_mission_id": self.last_mission_id,
            "last_era_id": self.last_era_id,
            "last_side": self.last_side,
        }

    @classmethod
    def from_dict(cls, data: Any) -> "Record":
        mapping = _require_mapping(data, "record")
        _require_exact_keys(mapping, RECORD_FIELDS, "record", required=())
        values: Dict[str, Any] = {}
        for field_name in RECORD_INT_FIELDS:
            if field_name in mapping:
                values[field_name] = _require_non_negative_int(mapping, field_name, "record")
            else:
                values[field_name] = 0
        for field_name in RECORD_LAST_FIELDS:
            if field_name in mapping:
                values[field_name] = _require_optional_str(mapping, field_name, "record")
            else:
                values[field_name] = None
        record = cls(**values)
        record.validate()
        return record

    def validate(self) -> None:
        for field_name in RECORD_INT_FIELDS:
            value = getattr(self, field_name)
            if isinstance(value, bool) or not isinstance(value, int) or value < 0:
                _fail(f"record.{field_name} must be a non-negative integer")
        for field_name in RECORD_LAST_FIELDS:
            value = getattr(self, field_name)
            if value is not None and (not isinstance(value, str) or not value.strip()):
                _fail(f"record.{field_name} must be a non-empty string or null")

    def mark_served(
        self,
        *,
        hard: bool = False,
        optional_objective: bool = False,
        contract_id: Optional[str] = None,
        mission_id: Optional[str] = None,
        era_id: Optional[str] = None,
        side: Optional[str] = None,
    ) -> None:
        self.contracts += 1
        if hard:
            self.hard_contracts += 1
        if optional_objective:
            self.optional_objectives += 1
        self.set_last(contract_id, mission_id, era_id, side)

    def mark_extracted(self, *, hard: bool = False) -> None:
        self.extracted += 1
        if hard:
            self.hard_extracted += 1

    def mark_downed(self) -> None:
        self.downed += 1

    def set_last(
        self,
        contract_id: Optional[str],
        mission_id: Optional[str],
        era_id: Optional[str],
        side: Optional[str],
    ) -> None:
        self.last_contract_id = contract_id
        self.last_mission_id = mission_id
        self.last_era_id = era_id
        self.last_side = side


@dataclass
class Mercenary:
    uuid: str
    name: str
    nickname: str
    origin: Origin
    look: Look
    recruit_tier: str
    traits: List[str]
    kit: KitRecipe
    wounded: bool = False
    deeds: List[DeedEntry] = field(default_factory=list)
    scars: List[Scar] = field(default_factory=list)
    record: Record = field(default_factory=Record)

    def display_name(self) -> str:
        return display_name(self)

    def distinct_deeds(self) -> List[str]:
        seen: List[str] = []
        for entry in self.deeds:
            if entry.deed_id not in seen:
                seen.append(entry.deed_id)
        return seen

    def has_trait(self, trait_id: str) -> bool:
        return trait_id in self.traits

    def effective_max_health(self) -> int:
        return wounded_max_health(self.wounded)

    def to_dict(self) -> Dict[str, Any]:
        self.validate()
        return {
            "uuid": self.uuid,
            "name": self.name,
            "nickname": self.nickname,
            "origin": self.origin.to_dict(),
            "look": self.look.to_dict(),
            "recruit_tier": self.recruit_tier,
            "traits": list(self.traits),
            "kit": self.kit.to_dict(),
            "wounded": self.wounded,
            "deeds": [entry.to_dict() for entry in self.deeds],
            "scars": [scar.to_dict() for scar in self.scars],
            "record": self.record.to_dict(),
        }

    @classmethod
    def from_dict(
        cls,
        data: Any,
        *,
        trait_catalog: Optional[Mapping[str, Any]] = None,
        traits_catalog: Optional[Mapping[str, Any]] = None,
        identity_catalog: Optional[Mapping[str, Any]] = None,
        deeds_catalog: Optional[Mapping[str, Any]] = None,
    ) -> "Mercenary":
        if trait_catalog is None:
            trait_catalog = traits_catalog
        mapping = _require_mapping(data, "mercenary")
        _check_legacy_keys(mapping, "mercenary")
        _require_exact_keys(mapping, PERSON_FIELDS, "mercenary")
        traits_raw = mapping.get("traits")
        if not isinstance(traits_raw, list):
            _fail("mercenary.traits must be a list")
        deeds_raw = mapping.get("deeds")
        if not isinstance(deeds_raw, list):
            _fail("mercenary.deeds must be a list")
        scars_raw = mapping.get("scars")
        if not isinstance(scars_raw, list):
            _fail("mercenary.scars must be a list")
        merc = cls(
            uuid=_require_str(mapping, "uuid", "mercenary"),
            name=_require_str(mapping, "name", "mercenary"),
            nickname=_require_str(mapping, "nickname", "mercenary"),
            origin=Origin.from_dict(mapping.get("origin")),
            look=Look.from_dict(mapping.get("look")),
            recruit_tier=_require_str(mapping, "recruit_tier", "mercenary"),
            traits=list(traits_raw),
            kit=KitRecipe.from_dict(mapping.get("kit")),
            wounded=_require_bool(mapping, "wounded", "mercenary"),
            deeds=[DeedEntry.from_dict(item) for item in deeds_raw],
            scars=[Scar.from_dict(item) for item in scars_raw],
            record=Record.from_dict(mapping.get("record")),
        )
        merc.validate(
            trait_catalog=trait_catalog,
            identity_catalog=identity_catalog,
            deeds_catalog=deeds_catalog,
        )
        return merc

    def validate(
        self,
        *,
        trait_catalog: Optional[Mapping[str, Any]] = None,
        identity_catalog: Optional[Mapping[str, Any]] = None,
        deeds_catalog: Optional[Mapping[str, Any]] = None,
    ) -> None:
        validate_mercenary(
            self,
            trait_catalog=trait_catalog,
            identity_catalog=identity_catalog,
            deeds_catalog=deeds_catalog,
        )


Person = Mercenary


def display_name(merc: Mercenary) -> str:
    if merc.nickname:
        return f'{merc.name} "{merc.nickname}"'
    return merc.name


def wounded_max_health(merc_or_wounded: Any) -> int:
    wounded = (
        merc_or_wounded.wounded
        if isinstance(merc_or_wounded, Mercenary)
        else bool(merc_or_wounded)
    )
    return WOUNDED_MAX_HEALTH if wounded else FULL_MAX_HEALTH


def max_health_for(merc_or_wounded: Any) -> int:
    return wounded_max_health(merc_or_wounded)


def _catalog_traits(trait_catalog: Optional[Mapping[str, Any]]) -> Mapping[str, Any]:
    if trait_catalog is None:
        return {}
    if "traits" in trait_catalog and isinstance(trait_catalog["traits"], Mapping):
        return trait_catalog["traits"]
    return trait_catalog


def _catalog_deeds(deeds_catalog: Optional[Mapping[str, Any]]) -> Mapping[str, Any]:
    if deeds_catalog is None:
        return {}
    if "deeds" in deeds_catalog and isinstance(deeds_catalog["deeds"], Mapping):
        return deeds_catalog["deeds"]
    return deeds_catalog


def validate_mercenary(
    merc: Mercenary,
    *,
    trait_catalog: Optional[Mapping[str, Any]] = None,
    identity_catalog: Optional[Mapping[str, Any]] = None,
    deeds_catalog: Optional[Mapping[str, Any]] = None,
) -> None:
    if not isinstance(merc, Mercenary):
        _fail("expected a Mercenary")
    if (
        not isinstance(merc.uuid, str)
        or len(merc.uuid) != 21
        or not merc.uuid.startswith("merc-")
        or any(char not in "0123456789abcdef" for char in merc.uuid[5:])
    ):
        _fail("mercenary.uuid must look like merc-<16 hex>")
    if not isinstance(merc.name, str) or not merc.name.strip():
        _fail("mercenary.name must be non-empty")
    if not isinstance(merc.nickname, str) or not merc.nickname.strip():
        _fail("mercenary.nickname must be non-empty")
    if not isinstance(merc.origin, Origin):
        _fail("mercenary.origin must be an Origin")
    merc.origin.validate()
    if not isinstance(merc.look, Look):
        _fail("mercenary.look must be a Look")
    merc.look.validate(identity_catalog)
    if merc.recruit_tier not in RECRUIT_TIERS:
        _fail(f"mercenary.recruit_tier {merc.recruit_tier!r} is not valid")
    if not isinstance(merc.traits, (list, tuple)):
        _fail("mercenary.traits must be a list")
    if len(merc.traits) < 2 or len(merc.traits) > MAX_TRAITS:
        _fail(f"mercenary must have 2-{MAX_TRAITS} traits, got {len(merc.traits)}")
    traits_lookup = _catalog_traits(trait_catalog)
    seen_traits: set[str] = set()
    positives = 0
    for trait_id in merc.traits:
        if not isinstance(trait_id, str) or not trait_id.strip():
            _fail("mercenary.traits entries must be non-empty strings")
        if trait_id in seen_traits:
            _fail(f"mercenary.traits contains duplicate trait {trait_id!r}")
        seen_traits.add(trait_id)
        if traits_lookup and trait_id not in traits_lookup:
            _fail(f"mercenary.traits contains unknown trait {trait_id!r}")
        if trait_id in traits_lookup:
            kind = str(traits_lookup[trait_id].get("kind", ""))
            if kind not in ("positive", "flaw"):
                _fail(f"trait {trait_id!r} has invalid kind {kind!r}")
            if kind == "positive":
                positives += 1
    if positives > MAX_POSITIVES:
        _fail(f"mercenary may have at most {MAX_POSITIVES} positive traits")
    if traits_lookup:
        used_domains: set[str] = set()
        for trait_id in merc.traits:
            for domain in trait_domains(trait_id, traits_lookup):
                if domain in used_domains:
                    _fail(f"mercenary traits share capability domain {domain!r}")
                used_domains.add(domain)
    if not isinstance(merc.kit, KitRecipe):
        _fail("mercenary.kit must be a KitRecipe")
    merc.kit.validate()
    if not isinstance(merc.wounded, bool):
        _fail("mercenary.wounded must be a boolean")
    if not isinstance(merc.deeds, list):
        _fail("mercenary.deeds must be a list")
    deeds_lookup = _catalog_deeds(deeds_catalog)
    for entry in merc.deeds:
        if not isinstance(entry, DeedEntry):
            _fail("mercenary.deeds entries must be DeedEntry")
        entry.validate()
        if deeds_lookup and entry.deed_id not in deeds_lookup:
            _fail(f"mercenary.deeds contains unknown deed {entry.deed_id!r}")
    if not isinstance(merc.scars, list):
        _fail("mercenary.scars must be a list")
    for scar in merc.scars:
        if not isinstance(scar, Scar):
            _fail("mercenary.scars entries must be Scar")
        scar.validate()
    if not isinstance(merc.record, Record):
        _fail("mercenary.record must be a Record")
    merc.record.validate()


def distinct_deed_ids(merc: Mercenary) -> List[str]:
    return merc.distinct_deeds()


def trait_domains(trait_id: str, trait_catalog: Mapping[str, Any]) -> List[str]:
    traits_lookup = _catalog_traits(trait_catalog)
    entry = traits_lookup.get(trait_id)
    if not isinstance(entry, Mapping):
        return []
    domains: List[str] = []
    for key in ("capability_modifiers", "capability_grants"):
        block = entry.get(key, {})
        if isinstance(block, Mapping):
            for domain in sorted(block.keys()):
                if domain not in domains:
                    domains.append(domain)
    return domains


def sorted_trait_ids(trait_catalog: Mapping[str, Any], kind: Optional[str] = None) -> List[str]:
    traits_lookup = _catalog_traits(trait_catalog)
    ids: List[str] = []
    for trait_id in sorted(traits_lookup.keys()):
        entry = traits_lookup[trait_id]
        if not isinstance(entry, Mapping):
            continue
        if kind is not None and entry.get("kind") != kind:
            continue
        ids.append(str(trait_id))
    return ids
