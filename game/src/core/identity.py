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

CLASS_GEAR_VARIANTS: Dict[str, Tuple[str, ...]] = {
    "vanguard": ("ammo_bandolier", "wire_cutters", "entrenching_tool"),
    "marksman": ("binoculars", "scrim"),
    "support": ("field_telephone", "first_aid_satchel"),
    "specialist": ("demolition_satchel", "smoke_bomb", "wire_cutters"),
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

CLASS_MODEL_VARIANTS: Dict[str, str] = {
    "vanguard": "rifleman_1916",
    "marksman": "sniper_1916",
    "support": "signaller_1916",
    "specialist": "bomber_1916",
}

CLASS_ROLE_TITLES: Dict[str, str] = {
    "vanguard": "Rifleman - Line Section",
    "marksman": "Sniper - Scout",
    "support": "Signaller - Bearer",
    "specialist": "Bomber - Sapper",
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
    side_is_german = origin_id in GERMAN_ORIGINS
    palette_options = (
        ("feldgrau", "slate", "field_brown")
        if side_is_german
        else ("khaki", "sand", "field_brown")
    )
    helmet_options = (
        ("stahlhelm", "stahlhelm_netted")
        if side_is_german
        else ("brodie", "brodie_netted")
    )
    uniform_palette = _pick(rng, palette_options)
    helmet_variant = _pick(rng, helmet_options)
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
