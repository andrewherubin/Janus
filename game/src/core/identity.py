"""Pure deterministic mercenary identity and appearance generation (WW1)."""

from __future__ import annotations

import random
from dataclasses import dataclass
from typing import Any, Dict, Iterable, Mapping, Optional, Tuple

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
    "Dusty",
    "Paddy",
    "Taffy",
    "Nobby",
    "Ginger",
    "Snowy",
    "Sapper",
    "Padre",
    "Sandy",
    "Lofty",
    "Buster",
    "Smiler",
    "Jock",
    "Mac",
    "Topper",
    "Tiny",
    "Frost",
    "Brick",
    "Sparrow",
    "Grit",
    "Cobber",
    "Digger",
    "Chalky",
    "Nipper",
)

BRITISH_ORIGINS: Tuple[str, ...] = (
    "scottish_highlander",
    "glasgow_dockworker",
    "london_east_end",
    "dublin_stoker",
    "kent_hop_picker",
    "welsh_collier",
    "canadian_timber_camp",
    "australian_outback",
    "newfoundland_fisherman",
    "south_african_prospector",
)
GERMAN_ORIGINS: Tuple[str, ...] = (
    "silesian_foundryman",
    "bavarian_forester",
    "prussian_landowner",
    "hanover_railman",
    "saxon_mechanic",
    "ruhr_miner",
)

ORIGIN_IDS: Tuple[str, ...] = (
    "scottish_highlander",
    "glasgow_dockworker",
    "london_east_end",
    "dublin_stoker",
    "kent_hop_picker",
    "welsh_collier",
    "canadian_timber_camp",
    "australian_outback",
    "newfoundland_fisherman",
    "south_african_prospector",
    "silesian_foundryman",
    "bavarian_forester",
    "prussian_landowner",
    "hanover_railman",
    "saxon_mechanic",
    "ruhr_miner",
)

ORIGINS: Dict[str, Dict[str, str]] = {
    "scottish_highlander": {
        "label": "Scottish Highlander",
        "background": "Raised in the glens; steady with a rifle and stubborn in the line.",
    },
    "glasgow_dockworker": {
        "label": "Glasgow Dockworker",
        "background": "Hauled timber and cargo on the Clyde; tough in a brawl and calm under shellfire.",
    },
    "london_east_end": {
        "label": "London East End",
        "background": "Grew up in the crowded streets of the East End; sharp-eyed, streetwise, and hard to rattle.",
    },
    "dublin_stoker": {
        "label": "Dublin Stoker",
        "background": "Stoked boilers on merchant ships; fearless in tight spaces and foul weather.",
    },
    "kent_hop_picker": {
        "label": "Kent Hop Picker",
        "background": "Worked the Kentish harvests before the colours called; patient and used to long days.",
    },
    "welsh_collier": {
        "label": "Welsh Collier",
        "background": "Cut coal in the Valleys; reads dark ground and keeps his head when the earth shakes.",
    },
    "canadian_timber_camp": {
        "label": "Canadian Timber Camp",
        "background": "Felled pines in the northern woods; carries a woodsman's patience and steady aim.",
    },
    "australian_outback": {
        "label": "Australian Outback",
        "background": "Came off a sheep station in the back country; dry humour and a straight shot.",
    },
    "newfoundland_fisherman": {
        "label": "Newfoundland Fisherman",
        "background": "Worked the cold Atlantic banks; rugged, practical, and unbothered by rough seas.",
    },
    "south_african_prospector": {
        "label": "South African Prospector",
        "background": "Prospected the veld before the war; can track a trail and stretch a ration.",
    },
    "silesian_foundryman": {
        "label": "Silesian Foundryman",
        "background": "Cast steel in a Silesian works; knows machinery and does not flinch at noise.",
    },
    "bavarian_forester": {
        "label": "Bavarian Forester",
        "background": "Tended alpine woods and hunted deer; quiet on his feet and deadly patient.",
    },
    "prussian_landowner": {
        "label": "Prussian Landowner",
        "background": "Raised on an East Prussian estate; proud, disciplined, and schooled in the drill book.",
    },
    "hanover_railman": {
        "label": "Hanover Railman",
        "background": "Worked the Hanover rail yards; keeps timetables in his head and never wastes a round.",
    },
    "saxon_mechanic": {
        "label": "Saxon Mechanic",
        "background": "Repaired farm engines in Saxony; can coax any machine back to life.",
    },
    "ruhr_miner": {
        "label": "Ruhr Miner",
        "background": "Dug seams in the Ruhr; strong-backed, suspicious of officers, and steady underground.",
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

ORIGIN_ERAS: Tuple[str, ...] = ("ww1",)
ORIGIN_ERA_LABELS: Dict[str, str] = {
    "ww1": "World War I",
}

UNIFORM_PALETTES: Tuple[str, ...] = (
    "khaki",
    "feldgrau",
    "olive",
    "slate",
    "sand",
    "field_brown",
)
UNIFORM_PALETTE_COLORS: Dict[str, Tuple[float, float, float]] = {
    "khaki": (0.48, 0.42, 0.28),
    "feldgrau": (0.36, 0.40, 0.36),
    "olive": (0.28, 0.31, 0.19),
    "slate": (0.27, 0.32, 0.38),
    "sand": (0.56, 0.48, 0.33),
    "field_brown": (0.34, 0.27, 0.18),
}

HELMET_VARIANTS: Tuple[str, ...] = (
    "brodie",
    "stahlhelm",
    "brodie_netted",
    "stahlhelm_netted",
)
HELMET_LABELS: Dict[str, str] = {
    "brodie": "Brodie Helmet",
    "stahlhelm": "Stahlhelm",
    "brodie_netted": "Netted Brodie Helmet",
    "stahlhelm_netted": "Netted Stahlhelm",
}

GEAR_LABELS: Dict[str, str] = {
    "ammo_bandolier": "Ammo Bandolier",
    "wire_cutters": "Wire Cutters",
    "entrenching_tool": "Entrenching Tool",
    "binoculars": "Binoculars",
    "scrim": "Scrim Veil",
    "field_telephone": "Field Telephone",
    "first_aid_satchel": "First Aid Satchel",
    "demolition_satchel": "Demolition Satchel",
    "smoke_bomb": "Smoke Bombs",
}

SIDE_PALETTES: Dict[str, str] = {
    "british_commonwealth": "khaki",
    "german_empire": "feldgrau",
}
SIDE_ACCENTS: Dict[str, Tuple[float, float, float]] = {
    "british_commonwealth": (0.82, 0.68, 0.36),
    "german_empire": (0.62, 0.72, 0.68),
}
PATTERN_GEAR_MARKERS: Dict[str, str] = {
    "line": "ammo_bandolier",
    "marksman": "binoculars",
    "heavy": "ammo_bandolier",
    "skirmisher": "camo_veil",
    "sapper": "demo_charges",
    "signaller": "field_telephone",
    "medic": "medic_satchel",
    "shield_anchor": "armor_plate",
    "reach": "entrenching_tool",
    "duelist": "wire_cutters",
}


def seed_from_uuid(merc_uuid: str) -> int:
    """Return a stable, portable 31-bit seed derived from a mercenary uuid."""
    value = 2166136261
    for character in merc_uuid:
        value = ((value ^ ord(character)) * 16777619) & 0x7FFFFFFF
    return value


def side_palette(side: str) -> str:
    return SIDE_PALETTES.get(side, "khaki")


def side_accent(side: str) -> Tuple[float, float, float]:
    return SIDE_ACCENTS.get(side, SIDE_ACCENTS["british_commonwealth"])


def helmet_variant_for_side(side: str, kit_tier: str = "issue") -> str:
    german = side in ("german_empire", "german", "germany")
    netted = kit_tier in ("veteran", "signature")
    if german:
        return "stahlhelm_netted" if netted else "stahlhelm"
    return "brodie_netted" if netted else "brodie"


def pattern_gear_marker(pattern_id: str) -> str:
    return PATTERN_GEAR_MARKERS.get(pattern_id, "ammo_bandolier")


def origin_label(origin_id: str) -> str:
    entry = ORIGINS.get(origin_id)
    return str(entry["label"]) if entry else origin_id


def origin_background(origin_id: str) -> str:
    entry = ORIGINS.get(origin_id)
    return str(entry["background"]) if entry else ""


def origin_era_label(era_id: str) -> str:
    return ORIGIN_ERA_LABELS.get(era_id, era_id)


def helmet_label(helmet_variant: str) -> str:
    return HELMET_LABELS.get(helmet_variant, "Steel Helmet")


def gear_label(gear_variant: str) -> str:
    return GEAR_LABELS.get(gear_variant, gear_variant.capitalize())


def look_summary(look: Mapping[str, Any]) -> str:
    if not isinstance(look, Mapping):
        return ""
    return (
        f"{str(look.get('age', '')).capitalize()}, {look.get('build', '')} build, "
        f"{str(look.get('facial_hair', '')).replace('_', ' ')}, {look.get('skin_tone', '')} skin"
    )


def appearance_summary(
    look: Mapping[str, Any],
    side: str = "british_commonwealth",
    kit_tier: str = "issue",
    side_visuals: Optional[Mapping[str, Any]] = None,
) -> str:
    visuals = side_visuals if isinstance(side_visuals, Mapping) else {}
    uniform = str(visuals.get("uniform", f"{side_palette(side)} uniform"))
    headgear = str(visuals.get("headgear", helmet_label(helmet_variant_for_side(side, kit_tier))))
    return f"{uniform}, {headgear}, {look_summary(look)}"


def catalog_look_pools(catalog: Mapping[str, Any]) -> Dict[str, Tuple[str, ...]]:
    """Return the four personal look pools from an era identity catalog."""
    look = catalog.get("look", {})
    if not isinstance(look, Mapping):
        look = {}
    return {
        "skin_tone": tuple(str(value) for value in look.get("skin_tones", catalog.get("skin_tones", ()))),
        "age": tuple(str(value) for value in look.get("ages", catalog.get("ages", ()))),
        "build": tuple(str(value) for value in look.get("builds", catalog.get("builds", ()))),
        "facial_hair": tuple(str(value) for value in look.get("facial_hair", catalog.get("facial_hair", ()))),
    }


def catalog_nicknames(catalog: Mapping[str, Any]) -> Tuple[str, ...]:
    options = catalog.get("nicknames")
    if not options:
        options = catalog.get("callsigns", ())
    return tuple(str(value) for value in options)


def _catalog_pick(rng: Any, options: Tuple[str, ...], label: str) -> str:
    if not options:
        raise ValueError(f"identity catalog requires non-empty {label}")
    if hasattr(rng, "randrange"):
        return options[int(rng.randrange(len(options))) % len(options)]
    if hasattr(rng, "below"):
        return options[int(rng.below(len(options))) % len(options)]
    if hasattr(rng, "randi_range"):
        return options[int(rng.randi_range(0, len(options) - 1))]
    raise TypeError("rng must provide randrange/below/randi_range")


def select_catalog_name(
    rng: Any,
    catalog: Mapping[str, Any],
    used_names: Optional[Iterable[str]] = None,
    max_attempts: int = MAX_IDENTITY_ATTEMPTS,
) -> str:
    first_names = tuple(str(value) for value in catalog.get("first_names", ()))
    last_names = tuple(str(value) for value in catalog.get("last_names", ()))
    if not first_names or not last_names:
        raise ValueError("identity catalog requires first_names and last_names")
    used = set(used_names or ())
    candidate = ""
    for _ in range(max_attempts):
        candidate = (
            f"{_catalog_pick(rng, first_names, 'first_names')} "
            f"{_catalog_pick(rng, last_names, 'last_names')}"
        )
        if candidate not in used:
            return candidate
    base = candidate
    suffix = 2
    while f"{base} {suffix}" in used:
        suffix += 1
    return f"{base} {suffix}"


def select_catalog_nickname(
    rng: Any,
    catalog: Mapping[str, Any],
    used_nicknames: Optional[Iterable[str]] = None,
    max_attempts: int = MAX_IDENTITY_ATTEMPTS,
) -> str:
    nicknames = catalog_nicknames(catalog)
    if not nicknames:
        raise ValueError("identity catalog requires nicknames")
    used = set(used_nicknames or ())
    candidate = ""
    for _ in range(max_attempts):
        candidate = _catalog_pick(rng, nicknames, "nicknames")
        if candidate not in used:
            return candidate
    base = candidate
    suffix = 2
    while f"{base}-{suffix}" in used:
        suffix += 1
    return f"{base}-{suffix}"


def select_catalog_origin(
    rng: Any,
    catalog: Mapping[str, Any],
    era_id: str = "ww1",
    era_field: str = "era_id",
) -> Dict[str, str]:
    origins = catalog.get("origins", {})
    if not isinstance(origins, Mapping) or not origins:
        raise ValueError("identity catalog requires origins")
    keys = tuple(sorted(str(key) for key in origins.keys()))
    origin_id = _catalog_pick(rng, keys, "origins")
    entry = origins[origin_id]
    if not isinstance(entry, Mapping):
        raise ValueError(f"identity origin {origin_id!r} must be an object")
    return {
        era_field: str(era_id),
        "origin_id": origin_id,
        "label": str(entry.get("label", "")),
        "background": str(entry.get("background", "")),
    }


def select_catalog_look(rng: Any, catalog: Mapping[str, Any]) -> Dict[str, str]:
    pools = catalog_look_pools(catalog)
    return {
        "skin_tone": _catalog_pick(rng, pools["skin_tone"], "look.skin_tones"),
        "age": _catalog_pick(rng, pools["age"], "look.ages"),
        "build": _catalog_pick(rng, pools["build"], "look.builds"),
        "facial_hair": _catalog_pick(rng, pools["facial_hair"], "look.facial_hair"),
    }


def generate_catalog_identity(
    rng: Any,
    catalog: Mapping[str, Any],
    era_id: str = "ww1",
    used_names: Optional[Iterable[str]] = None,
    used_nicknames: Optional[Iterable[str]] = None,
) -> Dict[str, Any]:
    """Generate catalog-driven name/nickname/origin snapshot/look fields."""
    return {
        "name": select_catalog_name(rng, catalog, used_names),
        "nickname": select_catalog_nickname(rng, catalog, used_nicknames),
        "origin": select_catalog_origin(rng, catalog, era_id),
        "look": select_catalog_look(rng, catalog),
    }


def fallback_identity_from_uuid(
    merc_uuid: str,
    catalog: Mapping[str, Any],
    era_id: str = "ww1",
    used_names: Optional[Iterable[str]] = None,
    used_nicknames: Optional[Iterable[str]] = None,
) -> Dict[str, Any]:
    """Deterministically rebuild catalog identity fields from a stable uuid."""
    from core.recruitment import SplitMix64, seed_for

    rng = SplitMix64(seed_for("identity", merc_uuid))
    return generate_catalog_identity(
        rng, catalog, era_id, used_names=used_names, used_nicknames=used_nicknames
    )


def side_visual_identity(catalog: Mapping[str, Any], side: str) -> Dict[str, Any]:
    visual = catalog.get("visual_identity", {})
    if not isinstance(visual, Mapping) or side not in visual:
        raise ValueError(f"identity catalog has no visual_identity for side {side!r}")
    entry = visual[side]
    if not isinstance(entry, Mapping):
        raise ValueError(f"visual_identity[{side!r}] must be an object")
    return dict(entry)
