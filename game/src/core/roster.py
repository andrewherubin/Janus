"""Core roster module — pure deterministic logic, no engine dependencies.

Implements mercenary recruitment probabilities, rarity generation, class
equipment capacities, and per-player roster management.
"""

from __future__ import annotations

import random
import uuid as _uuid
from dataclasses import dataclass, field
from typing import Any, Dict, Iterable, List, Optional

from core.identity import (
    IDENTITY_FIELDS,
    fill_identity_fields,
    generate_identity,
    seed_from_uuid,
)

# Rarity distribution (level 1):
#   rare      = 1/15 (~6.67%)  — fixed baseline, per INVARIANTS.md
#   common    = 80%  (reduced by level bonus)
#   uncommon  = remainder (increased by level bonus)
COMMON_BASE_CHANCE = 0.80
RARE_BASE_CHANCE = 1.0 / 15.0
UNCOMMON_BASE_CHANCE = 1.0 - COMMON_BASE_CHANCE - RARE_BASE_CHANCE
MAX_RARITY_BONUS = 0.20

CLASS_CAPACITY: Dict[str, int] = {
    "vanguard": 4,
    "marksman": 3,
    "support": 2,
    "specialist": 3,
}

CLASS_TYPES = tuple(CLASS_CAPACITY.keys())
ROLE_TO_CLASS: Dict[str, str] = {
    "rifleman": "vanguard",
    "bomber": "specialist",
    "sniper": "marksman",
    "signaller": "support",
}
CLASS_TO_ROLE: Dict[str, str] = {class_type: role for role, class_type in ROLE_TO_CLASS.items()}


class ClassCapacity:
    """Equipment capacity rules by mercenary class."""

    CAPACITY: Dict[str, int] = CLASS_CAPACITY

    @classmethod
    def get_class_capacity(cls, class_type: str) -> int:
        """Return the maximum number of equipment items for a class."""
        return cls.CAPACITY.get(class_type, 3)

    @classmethod
    def can_equip(cls, class_type: str, current_item_count: int) -> bool:
        """Return True if a merc of ``class_type`` can equip another item."""
        return current_item_count < cls.get_class_capacity(class_type)


@dataclass
class Mercenary:
    """A single mercenary with persistent state."""

    uuid: str
    class_type: str = "vanguard"
    rarity: str = "common"
    level: int = 1
    xp: int = 0
    max_health: int = 100
    health: int = 100
    bleed_timer: float = 0.0
    state: str = "active"  # active | extracted | dead
    equipment: List[str] = field(default_factory=list)
    name: str = ""
    callsign: str = ""
    origin: str = ""
    background: str = ""
    skin_tone: str = ""
    uniform_palette: str = ""
    helmet_variant: str = ""
    gear_variant: str = ""
    model_variant: str = ""
    origin_era: str = ""

    def __post_init__(self) -> None:
        self.ensure_identity()

    def ensure_identity(self) -> "Mercenary":
        """Fill any missing or invalid identity fields deterministically."""
        fields = fill_identity_fields(self.__dict__, self.class_type, seed_from_uuid(self.uuid))
        for field_name in IDENTITY_FIELDS:
            setattr(self, field_name, fields[field_name])
        return self

    def display_name(self) -> str:
        """Return a readable name with callsign and safe fallbacks."""
        if not self.name:
            return self.uuid or "Unknown"
        if self.callsign:
            return f'{self.name} "{self.callsign}"'
        return self.name

    def to_dict(self) -> Dict[str, Any]:
        """Serialize persistent mercenary state including identity fields."""
        from core.progression import get_unlocked_specializations

        self.ensure_identity()
        payload: Dict[str, Any] = {
            "uuid": self.uuid,
            "class_type": self.class_type,
            "rarity": self.rarity,
            "level": self.level,
            "xp": self.xp,
            "max_health": self.max_health,
            "health": self.health,
            "bleed_timer": self.bleed_timer,
            "state": self.state,
            "equipment": list(self.equipment),
            "unlocked_specializations": get_unlocked_specializations(self.class_type, self.level),
        }
        for field_name in IDENTITY_FIELDS:
            payload[field_name] = getattr(self, field_name)
        return payload

    @classmethod
    def from_dict(cls, data: Dict[str, Any]) -> "Mercenary":
        """Load a mercenary, migrating legacy entries without identity fields."""
        equip_raw = data.get("equipment", [])
        equipment = [str(item) for item in equip_raw] if isinstance(equip_raw, list) else []
        identity_data = {field_name: data.get(field_name) for field_name in IDENTITY_FIELDS}
        identity = fill_identity_fields(
            identity_data,
            str(data.get("class_type", "vanguard")),
            seed_from_uuid(str(data.get("uuid", ""))),
        )
        return cls(
            uuid=str(data.get("uuid", "")),
            class_type=str(data.get("class_type", "vanguard")),
            rarity=str(data.get("rarity", "common")),
            level=int(data.get("level", 1)),
            xp=int(data.get("xp", 0)),
            max_health=int(data.get("max_health", 100)),
            health=int(data.get("health", data.get("max_health", 100))),
            bleed_timer=float(data.get("bleed_timer", 0.0)),
            state=str(data.get("state", "active")),
            equipment=equipment,
            **identity,
        )

    def can_equip(self, item_id: Optional[str] = None) -> bool:
        """Check class capacity before adding equipment."""
        if not ClassCapacity.can_equip(self.class_type, len(self.equipment)):
            return False
        if item_id is not None and item_id in self.equipment:
            return False
        return True

    def equip(self, item_id: str) -> bool:
        """Equip an item id if capacity and uniqueness allow it."""
        if not self.can_equip(item_id):
            return False
        self.equipment.append(item_id)
        return True


# Backwards-compatible alias for the historical misspelling.
Merenary = Mercenary


class RecruitProbability:
    """Rarity roller with an injectable RNG for deterministic tests."""

    def __init__(self, seed: Optional[int] = None, level: int = 1,
                 rng: Optional[random.Random] = None):
        self.rng = rng if rng is not None else random.Random(seed)
        self.level = max(1, int(level))

    @property
    def rarity_bonus(self) -> float:
        """Level bonus shifting probability from common to uncommon."""
        return min(MAX_RARITY_BONUS, (self.level - 1) * 0.05)

    @property
    def rare_chance(self) -> float:
        return RARE_BASE_CHANCE

    @property
    def common_chance(self) -> float:
        return COMMON_BASE_CHANCE - self.rarity_bonus

    @property
    def uncommon_chance(self) -> float:
        return 1.0 - self.common_chance - self.rare_chance

    def roll_for_rarity(self) -> str:
        """Roll a rarity: ``rare``, ``common`` or ``uncommon``."""
        roll = self.rng.random()
        if roll < self.rare_chance:
            return "rare"
        if roll < self.rare_chance + self.common_chance:
            return "common"
        return "uncommon"


class PlayerRoster:
    """A player's mercenary roster, capped at ``max_size`` (default 3)."""

    def __init__(self, player_id: str, max_size: int = 3):
        self.player_id = player_id
        self.max_size = max_size
        self.mercs: List[Mercenary] = []

    @property
    def mercenaries(self) -> List[Mercenary]:
        return self.mercs

    def add_merc(self, merc: Mercenary) -> bool:
        if len(self.mercs) >= self.max_size:
            return False
        self.mercs.append(merc)
        return True

    def get_count(self) -> int:
        return len(self.mercs)

    def can_recruit(self) -> bool:
        return len(self.mercs) < self.max_size

    def get_merc(self, merc_uuid: str) -> Optional[Mercenary]:
        for merc in self.mercs:
            if merc.uuid == merc_uuid:
                return merc
        return None


def recruit_merc(rng_seed: Optional[int] = None, level: int = 1,
                 class_type: str = "vanguard",
                 used_names: Optional[Iterable[str]] = None,
                 used_callsigns: Optional[Iterable[str]] = None) -> Mercenary:
    """Generate a mercenary. Same ``rng_seed`` yields the same mercenary."""
    if class_type not in CLASS_CAPACITY:
        raise ValueError(f"Unknown class_type: {class_type!r}")

    seed = rng_seed if rng_seed is not None else random.SystemRandom().getrandbits(64)
    rng = random.Random(seed)
    rarity = RecruitProbability(rng=rng, level=level).roll_for_rarity()
    merc_uuid = f"merc-{rng.getrandbits(64):016x}" if rng_seed is not None else str(_uuid.uuid4())
    identity = generate_identity(rng, class_type, used_names, used_callsigns)
    return Mercenary(
        uuid=merc_uuid,
        class_type=class_type,
        rarity=rarity,
        level=level,
        **identity.as_dict(),
    )
