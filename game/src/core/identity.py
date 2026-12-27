"""Pure deterministic mercenary identity and appearance generation."""

from __future__ import annotations

import random
from dataclasses import dataclass
from typing import Any, Dict, Iterable, Optional, Tuple

MAX_IDENTITY_ATTEMPTS = 24

FIRST_NAMES: Tuple[str, ...] = (
    "Ada",
    "Aldric",
    "Bastian",
    "Brenna",
    "Cassian",
    "Dagny",
    "Eamon",
    "Elsa",
    "Fenris",
    "Freya",
    "Gareth",
    "Greta",
    "Halden",
    "Hilde",
    "Ivo",
    "Ingrid",
    "Jorund",
    "Kara",
    "Kestrel",
    "Lucian",
    "Maren",
    "Mira",
    "Nadia",
    "Nolan",
    "Orson",
    "Petra",
    "Rurik",
    "Soren",
    "Talia",
    "Ulrich",
    "Vera",
    "Viktor",
    "Willem",
    "Yorick",
    "Zane",
)

LAST_NAMES: Tuple[str, ...] = (
    "Ashby",
    "Blackwood",
    "Bramwell",
    "Carrow",
    "Crane",
    "Draven",
    "Dunmore",
    "Ellery",
    "Falk",
    "Frost",
    "Graves",
    "Grimm",
    "Hawke",
    "Holloway",
    "Ironwood",
    "Kane",
    "Kessler",
    "Larkin",
    "Lowell",
    "Mercer",
    "North",
    "Oakes",
    "Pike",
    "Quill",
    "Rourke",
    "Stone",
    "Thorne",
    "Vance",
    "Wolfe",
    "Yates",
)

CALLSIGNS: Tuple[str, ...] = (
    "Aces",
    "Badger",
    "Bishop",
    "Brick",
    "Cinder",
    "Cobra",
    "Dingo",
    "Dusty",
    "Echo",
    "Falcon",
    "Flint",
    "Ghost",
    "Grit",
    "Grizzly",
    "Havoc",
    "Hawk",
    "Jackal",
    "Kodiak",
    "Lancer",
    "Maverick",
    "Moose",
    "Nitro",
    "Nomad",
    "Onyx",
    "Ranger",
    "Reaper",
    "Rook",
    "Sparrow",
    "Striker",
    "Talon",
    "Titan",
    "Vandal",
    "Viper",
    "Whiskey",
    "Wraith",
    "Yeti",
    "Zephyr",
)

ORIGIN_IDS: Tuple[str, ...] = (
    "appalachian_farmhand",
    "glasgow_dockworker",
    "normandy_resistance",
    "brooklyn_longshoreman",
    "canadian_timber_camp",
    "london_east_end",
    "polish_cavalry",
    "norwegian_fisherman",
    "sicilian_mechanic",
    "midwest_rail_crew",
    "scottish_highlander",
    "desert_rat",
    "carpathian_guide",
    "dublin_stoker",
    "montana_rancher",
    "australian_outback",
)

ORIGINS: Dict[str, Dict[str, str]] = {
    "appalachian_farmhand": {
        "label": "Appalachian Farmhand",
        "background": "Raised on a hardscrabble farm; learned to shoot and repair engines before enlisting.",
    },
    "glasgow_dockworker": {
        "label": "Glasgow Dockworker",
        "background": "Hauled timber and cargo on the Clyde; tough in a brawl and calm under fire.",
    },
    "normandy_resistance": {
        "label": "Normandy Resistance",
        "background": "Moved supplies by night behind occupied lines and knows every hedgerow.",
    },
    "brooklyn_longshoreman": {
        "label": "Brooklyn Longshoreman",
        "background": "Worked the docks and boxing gyms; loyal to the squad and quick with a joke.",
    },
    "canadian_timber_camp": {
        "label": "Canadian Timber Camp",
        "background": "Felled pines in the northern woods; carries a woodsman's patience and steady aim.",
    },
    "london_east_end": {
        "label": "London East End",
        "background": "Grew up during the Blitz; sharp-eyed, streetwise, and impossible to rattle.",
    },
    "polish_cavalry": {
        "label": "Polish Cavalry",
        "background": "Rode with a cavalry regiment before the war; proud, disciplined, and fearless.",
    },
    "norwegian_fisherman": {
        "label": "Norwegian Fisherman",
        "background": "Skippered a trawler through cold northern fjords; rugged and practical.",
    },
    "sicilian_mechanic": {
        "label": "Sicilian Mechanic",
        "background": "Rebuilt truck engines from scrap; can coax any machine back to life.",
    },
    "midwest_rail_crew": {
        "label": "Midwest Rail Crew",
        "background": "Laid track across the plains; strong-backed and used to long hard days.",
    },
    "scottish_highlander": {
        "label": "Scottish Highlander",
        "background": "Raised in the glens; patient in the hills and deadly with a rifle.",
    },
    "desert_rat": {
        "label": "Desert Rat",
        "background": "Fought across the North African dunes; hardened by heat, sand, and long patrols.",
    },
    "carpathian_guide": {
        "label": "Carpathian Guide",
        "background": "Guided smugglers through mountain passes; reads terrain like a map.",
    },
    "dublin_stoker": {
        "label": "Dublin Stoker",
        "background": "Stoked boilers on merchant ships; fearless in tight spaces and foul weather.",
    },
    "montana_rancher": {
        "label": "Montana Rancher",
        "background": "Rode fence lines and tracked wolves; self-reliant and hard to surprise.",
    },
    "australian_outback": {
        "label": "Australian Outback",
        "background": "Came off a sheep station in the back country; dry humor and a straight shot.",
    },
}

SKIN_TONES: Tuple[str, ...] = ("fair", "light", "olive", "tan", "umber", "deep")
SKIN_TONE_COLORS: Dict[str, Tuple[float, float, float]] = {
    "fair": (0.86, 0.73, 0.64),
    "light": (0.80, 0.64, 0.52),
    "olive": (0.68, 0.53, 0.38),
    "tan": (0.57, 0.42, 0.29),
    "umber": (0.42, 0.30, 0.21),
    "deep": (0.28, 0.20, 0.15),
}

ORIGIN_ERAS: Tuple[str, ...] = ("wwii",)
ORIGIN_ERA_LABELS: Dict[str, str] = {
    "wwii": "World War II",
}

UNIFORM_PALETTES: Tuple[str, ...] = ("olive", "khaki", "slate", "sand", "forest", "burgundy")
UNIFORM_PALETTE_COLORS: Dict[str, Tuple[float, float, float]] = {
    "olive": (0.28, 0.31, 0.19),
    "khaki": (0.52, 0.45, 0.28),
    "slate": (0.27, 0.32, 0.38),
    "sand": (0.56, 0.48, 0.33),
    "forest": (0.20, 0.33, 0.20),
    "burgundy": (0.40, 0.20, 0.18),
}

HELMET_VARIANTS: Tuple[str, ...] = ("standard", "netted", "field_cap")
HELMET_LABELS: Dict[str, str] = {
    "standard": "Steel Helmet",
    "netted": "Netted Helmet",
    "field_cap": "Field Cap",
}

CLASS_GEAR_VARIANTS: Dict[str, Tuple[str, ...]] = {
    "vanguard": ("ammo_bandolier", "armor_plate"),
    "marksman": ("binoculars", "camo_veil"),
    "support": ("medic_satchel", "radio_pack"),
    "specialist": ("tool_pack", "demo_charges"),
}

GEAR_LABELS: Dict[str, str] = {
    "ammo_bandolier": "Ammo Bandolier",
    "armor_plate": "Chest Plate",
    "binoculars": "Binoculars",
    "camo_veil": "Camo Veil",
    "medic_satchel": "Medic Satchel",
    "radio_pack": "Radio Pack",
    "tool_pack": "Tool Pack",
    "demo_charges": "Demo Charges",
}

CLASS_MODEL_VARIANTS: Dict[str, str] = {
    "vanguard": "vanguard_assault",
    "marksman": "marksman_scout",
    "support": "support_medic",
    "specialist": "specialist_engineer",
}

CLASS_ROLE_TITLES: Dict[str, str] = {
    "vanguard": "Vanguard - Frontline",
    "marksman": "Marksman - Scout",
    "support": "Support - Field Medic",
    "specialist": "Specialist - Engineer",
}

CLASS_ACCENTS: Dict[str, Tuple[float, float, float]] = {
    "vanguard": (0.82, 0.62, 0.25),
    "marksman": (0.45, 0.72, 0.82),
    "support": (0.80, 0.34, 0.32),
    "specialist": (0.75, 0.55, 0.85),
}

IDENTITY_FIELDS: Tuple[str, ...] = (
    "name",
    "callsign",
    "origin",
    "background",
    "skin_tone",
    "uniform_palette",
    "helmet_variant",
    "gear_variant",
    "model_variant",
    "origin_era",
)

_FIELD_CHOICES: Dict[str, Tuple[str, ...]] = {
    "origin": ORIGIN_IDS,
    "skin_tone": SKIN_TONES,
    "uniform_palette": UNIFORM_PALETTES,
    "helmet_variant": HELMET_VARIANTS,
    "gear_variant": tuple(GEAR_LABELS.keys()),
    "model_variant": tuple(CLASS_MODEL_VARIANTS.values()),
    "origin_era": ORIGIN_ERAS,
}


@dataclass(frozen=True)
class MercenaryIdentity:
    """Generated identity and appearance for a mercenary."""

    name: str
    callsign: str
    origin: str
    background: str
    skin_tone: str
    uniform_palette: str
    helmet_variant: str
    gear_variant: str
    model_variant: str
    origin_era: str

    def as_dict(self) -> Dict[str, str]:
        return {field: getattr(self, field) for field in IDENTITY_FIELDS}


def _pick(rng: Any, options: Tuple[str, ...]) -> str:
    return options[rng.randrange(len(options))]


def _unique_name(rng: Any, used_names: Iterable[str]) -> str:
    used = set(used_names)
    candidate = ""
    for _ in range(MAX_IDENTITY_ATTEMPTS):
        candidate = f"{_pick(rng, FIRST_NAMES)} {_pick(rng, LAST_NAMES)}"
        if candidate not in used:
            return candidate
    suffix = 2
    while f"{candidate} {suffix}" in used:
        suffix += 1
    return f"{candidate} {suffix}"


def _unique_callsign(rng: Any, used_callsigns: Iterable[str]) -> str:
    used = set(used_callsigns)
    candidate = ""
    for _ in range(MAX_IDENTITY_ATTEMPTS):
        candidate = _pick(rng, CALLSIGNS)
        if candidate not in used:
            return candidate
    suffix = 2
    while f"{candidate}-{suffix}" in used:
        suffix += 1
    return f"{candidate}-{suffix}"


def seed_from_uuid(merc_uuid: str) -> int:
    """Return a stable, portable 31-bit seed derived from a mercenary uuid."""
    value = 2166136261
    for character in merc_uuid:
        value = ((value ^ ord(character)) * 16777619) & 0x7FFFFFFF
    return value


def generate_identity(
    rng: Any,
    class_type: str = "vanguard",
    used_names: Optional[Iterable[str]] = None,
    used_callsigns: Optional[Iterable[str]] = None,
) -> MercenaryIdentity:
    """Generate deterministic identity/appearance using injected RNG state."""
    used_name_set = set(used_names) if used_names is not None else set()
    used_callsign_set = set(used_callsigns) if used_callsigns is not None else set()
    gear_options = CLASS_GEAR_VARIANTS.get(class_type, CLASS_GEAR_VARIANTS["vanguard"])
    model_variant = CLASS_MODEL_VARIANTS.get(class_type, CLASS_MODEL_VARIANTS["vanguard"])
    name = _unique_name(rng, used_name_set)
    callsign = _unique_callsign(rng, used_callsign_set)
    origin_id = _pick(rng, ORIGIN_IDS)
    skin_tone = _pick(rng, SKIN_TONES)
    uniform_palette = _pick(rng, UNIFORM_PALETTES)
    helmet_variant = _pick(rng, HELMET_VARIANTS)
    gear_variant = _pick(rng, gear_options)
    origin_era = ORIGIN_ERAS[0] if len(ORIGIN_ERAS) == 1 else _pick(rng, ORIGIN_ERAS)
    return MercenaryIdentity(
        name=name,
        callsign=callsign,
        origin=origin_id,
        background=ORIGINS[origin_id]["background"],
        skin_tone=skin_tone,
        uniform_palette=uniform_palette,
        helmet_variant=helmet_variant,
        gear_variant=gear_variant,
        model_variant=model_variant,
        origin_era=origin_era,
    )


def _is_valid_field(field: str, value: Any) -> bool:
    if not isinstance(value, str) or not value.strip():
        return False
    choices = _FIELD_CHOICES.get(field)
    if choices is None:
        return True
    return value in choices


def fill_identity_fields(data: Dict[str, Any], class_type: str, seed: int) -> Dict[str, str]:
    """Fill missing or invalid identity fields from deterministic seed state."""
    generated = generate_identity(random.Random(seed), class_type).as_dict()
    result: Dict[str, str] = {}
    for field in IDENTITY_FIELDS:
        existing = data.get(field)
        if _is_valid_field(field, existing):
            result[field] = existing
        else:
            result[field] = generated[field]
    return result
