"""Deterministic prototype for the personal-mercenary (Hunter model) spike.

Companion to docs/spikes/MERCENARY_HUNTER_MODEL.md. Models ready-made named
mercenaries with personal signature kit recipes, traits, bonded field
modifications, wounds/scars, a free 3-candidate draft cycle, extraction-gated
company ledger, death/memorial/retirement and era-side kit resolution. It is a
spike artifact only and is not imported by game/src.

Run directly:
    python tools/spikes/mercenary_hunter_model_prototype.py
"""

from __future__ import annotations

import random
from dataclasses import dataclass, field
from typing import Any, Dict, List, Optional, Sequence, Tuple

MAX_ROSTER = 3
DRAFT_SIZE = 3
STARTING_LEDGER = 120
FULL_MAX_HEALTH = 100
WOUNDED_MAX_HEALTH = 70
TREAT_WOUND_COST = 15
DEATH_GRATUITY = 15
STANDARD_FEE = 120
HARD_MULTIPLIER = 1.5
OPTIONAL_BONUS = 30
SPECIALIST_NOTICE_COST = 25
MAX_FIELD_MODS = 2
SECOND_TRAIT_POSITIVE_CHANCE = 0.55
STARTING_FIELD_MOD_CHANCE = 0.25

BRITISH = "british_commonwealth"
GERMAN = "german_empire"
SWORD_NORTH = "north_compact"
SWORD_SOUTH = "south_league"


@dataclass(frozen=True)
class Trait:
    trait_id: str
    label: str
    kind: str
    effect: str
    modifiers: Dict[str, float] = field(default_factory=dict)


@dataclass(frozen=True)
class FieldMod:
    mod_id: str
    label: str
    effect: str
    modifiers: Dict[str, float] = field(default_factory=dict)


@dataclass(frozen=True)
class KitPattern:
    pattern_id: str
    label: str
    primary_family: str
    sidearm_family: str
    gear_families: Tuple[str, str]


@dataclass(frozen=True)
class KitItem:
    item_id: str
    label: str
    slot: str
    era_id: str


@dataclass(frozen=True)
class EraKit:
    era_id: str
    sides: Dict[str, Dict[str, str]]
    items: Dict[str, KitItem]
    patterns: Dict[str, KitPattern]
    fallbacks: Dict[str, str] = field(default_factory=dict)


@dataclass(frozen=True)
class Origin:
    origin_id: str
    label: str
    background: str


@dataclass(frozen=True)
class EraIdentity:
    era_id: str
    origins: Dict[str, Origin]
    first_names: Tuple[str, ...]
    last_names: Tuple[str, ...]
    nicknames: Tuple[str, ...]
    skin_tones: Tuple[str, ...]
    ages: Tuple[str, ...]
    builds: Tuple[str, ...]
    facial_hair: Tuple[str, ...]


TRAITS: Dict[str, Trait] = {
    "steady_hands": Trait(
        "steady_hands", "Steady Hands", "positive",
        "Bolt cycle and aim settle 0.9x.",
        {"bolt_time": 0.9, "aim_time": 0.9},
    ),
    "keen_eye": Trait(
        "keen_eye", "Keen Eye", "positive",
        "Sight spread -15%, spotting range +20%.",
        {"spread": 0.85, "spot_range": 1.2},
    ),
    "wire_wise": Trait(
        "wire_wise", "Wire Wise", "positive",
        "Wire and obstacle work 0.75x even without cutters.",
        {"wire_time": 0.75},
    ),
    "stretcher_bearer": Trait(
        "stretcher_bearer", "Stretcher-Bearer", "positive",
        "May revive without medical kit; revive 0.75x.",
        {"revive_time": 0.75},
    ),
    "keeps_cool": Trait(
        "keeps_cool", "Keeps Cool", "positive",
        "Suppression buildup 0.75x.",
        {"suppression": 0.75},
    ),
    "quick_step": Trait(
        "quick_step", "Quick Step", "positive",
        "Sprint speed +8%, stamina cost -10%.",
        {"sprint_speed": 1.08, "stamina_cost": 0.9},
    ),
    "trench_sense": Trait(
        "trench_sense", "Trench Sense", "positive",
        "Reads barrage and ambush warnings 20% earlier.",
        {"warning_time": 0.8},
    ),
    "scrounger": Trait(
        "scrounger", "Scrounger", "positive",
        "Reserve ammo +10%.",
        {"reserve_ammo": 1.1},
    ),
    "hard_of_hearing": Trait(
        "hard_of_hearing", "Hard of Hearing", "flaw",
        "Hearing and callout range 0.85x.",
        {"hearing": 0.85},
    ),
    "game_leg": Trait(
        "game_leg", "Game Leg", "flaw",
        "Sprint speed 0.9x.",
        {"sprint_speed": 0.9},
    ),
    "short_sighted": Trait(
        "short_sighted", "Short-Sighted", "flaw",
        "Long-range spread +15%.",
        {"spread_long": 1.15},
    ),
    "green": Trait(
        "green", "Green", "flaw",
        "First shock reaction 0.15 s slower.",
        {"shock_delay": 1.15},
    ),
    "shaky_nerves": Trait(
        "shaky_nerves", "Shaky Nerves", "flaw",
        "Suppression recovery 1.15x slower.",
        {"suppression_recovery": 1.15},
    ),
}
POSITIVE_TRAITS: Tuple[str, ...] = tuple(
    trait_id for trait_id, trait in TRAITS.items() if trait.kind == "positive"
)
FLAW_TRAITS: Tuple[str, ...] = tuple(
    trait_id for trait_id, trait in TRAITS.items() if trait.kind == "flaw"
)

FIELD_MODS: Dict[str, FieldMod] = {
    "sighting": FieldMod(
        "sighting", "Sighting", "Primary spread 0.85, spotting range +15%.",
        {"spread": 0.85, "spot_range": 1.15},
    ),
    "wrapped_grip": FieldMod(
        "wrapped_grip", "Wrapped Grip", "Aim settle 0.9x.",
        {"aim_time": 0.9},
    ),
    "extra_pouches": FieldMod(
        "extra_pouches", "Extra Pouches", "Reserve ammo +15%.",
        {"reserve_ammo": 1.15},
    ),
    "wire_gloves": FieldMod(
        "wire_gloves", "Wire Gloves", "Wire work 0.8x.",
        {"wire_time": 0.8},
    ),
    "field_dressing": FieldMod(
        "field_dressing", "Field Dressing", "Revive speed 0.85x.",
        {"revive_time": 0.85},
    ),
    "light_trigger": FieldMod(
        "light_trigger", "Light Trigger", "Bolt cycle 0.92x.",
        {"bolt_time": 0.92},
    ),
}
FIELD_MOD_IDS: Tuple[str, ...] = tuple(FIELD_MODS.keys())

FAMILY_SLOTS: Dict[str, str] = {
    "long_arm": "primary",
    "heavy_weapon": "primary",
    "sidearm": "sidearm",
    "melee_weapon": "sidearm",
    "grenades": "gear",
    "wire_tool": "gear",
    "demolition_kit": "gear",
    "signal_kit": "gear",
    "medical_kit": "gear",
    "optic": "gear",
    "concealment": "gear",
    "ammo_pouch": "gear",
    "smoke": "gear",
}
REQUIRED_FAMILIES: Tuple[str, ...] = tuple(FAMILY_SLOTS.keys())

FAMILY_LABELS: Dict[str, str] = {
    "long_arm": "Long Arm",
    "heavy_weapon": "Heavy Weapon",
    "sidearm": "Sidearm",
    "melee_weapon": "Melee Weapon",
    "grenades": "Grenades",
    "wire_tool": "Wire Tool",
    "demolition_kit": "Demolition Kit",
    "signal_kit": "Signal Kit",
    "medical_kit": "Medical Kit",
    "optic": "Optic",
    "concealment": "Concealment",
    "ammo_pouch": "Ammo Pouch",
    "smoke": "Smoke",
}

WW1_PATTERNS: Dict[str, KitPattern] = {
    "line_rifleman": KitPattern(
        "line_rifleman", "Line Rifleman", "long_arm", "melee_weapon",
        ("grenades", "wire_tool"),
    ),
    "trench_marksman": KitPattern(
        "trench_marksman", "Trench Marksman", "long_arm", "sidearm",
        ("optic", "concealment"),
    ),
    "trench_bomber": KitPattern(
        "trench_bomber", "Trench Bomber", "long_arm", "melee_weapon",
        ("wire_tool", "demolition_kit"),
    ),
    "signaller": KitPattern(
        "signaller", "Signaller", "long_arm", "sidearm",
        ("signal_kit", "smoke"),
    ),
    "stretcher_bearer": KitPattern(
        "stretcher_bearer", "Stretcher-Bearer", "long_arm", "sidearm",
        ("medical_kit", "smoke"),
    ),
    "machine_gunner": KitPattern(
        "machine_gunner", "Machine Gunner", "heavy_weapon", "sidearm",
        ("ammo_pouch", "wire_tool"),
    ),
}

SWORD_PATTERNS: Dict[str, KitPattern] = {
    "line_halberdier": KitPattern(
        "line_halberdier", "Line Halberdier", "long_arm", "melee_weapon",
        ("grenades", "wire_tool"),
    ),
    "forest_scout": KitPattern(
        "forest_scout", "Forest Scout", "long_arm", "sidearm",
        ("optic", "concealment"),
    ),
    "sapper": KitPattern(
        "sapper", "Sapper", "long_arm", "melee_weapon",
        ("wire_tool", "demolition_kit"),
    ),
    "herald": KitPattern(
        "herald", "Herald", "long_arm", "sidearm",
        ("signal_kit", "smoke"),
    ),
    "barber_surgeon": KitPattern(
        "barber_surgeon", "Barber-Surgeon", "long_arm", "sidearm",
        ("medical_kit", "smoke"),
    ),
    "arbalest_captain": KitPattern(
        "arbalest_captain", "Arbalest Captain", "heavy_weapon", "sidearm",
        ("ammo_pouch", "wire_tool"),
    ),
}


def _ww1_items() -> Dict[str, KitItem]:
    rows = [
        ("smle_no1_mk3", "SMLE No.1 MkIII", "primary"),
        ("gewehr_98", "Gewehr 98", "primary"),
        ("lewis_gun", "Lewis Gun", "primary"),
        ("mg08_15", "MG08/15", "primary"),
        ("webley_mk6", "Webley Mk VI", "sidearm"),
        ("luger_p08", "Luger P08", "sidearm"),
        ("pattern_1907_bayonet", "Pattern 1907 Bayonet", "sidearm"),
        ("trench_club", "Trench Club", "sidearm"),
        ("mills_no5", "Mills No.5", "gear"),
        ("stielhandgranate_m1917", "Stielhandgranate M1917", "gear"),
        ("wire_cutters", "Wire Cutters", "gear"),
        ("demolition_satchel", "Demolition Satchel", "gear"),
        ("field_telephone", "Field Telephone", "gear"),
        ("first_aid_satchel", "First Aid Satchel", "gear"),
        ("binoculars", "Binoculars", "gear"),
        ("scrim", "Scrim Veil", "gear"),
        ("ammo_satchel", "Ammo Satchel", "gear"),
        ("smoke_bomb", "Smoke Bombs", "gear"),
    ]
    return {
        item_id: KitItem(item_id, label, slot, "ww1")
        for item_id, label, slot in rows
    }


def _sword_items() -> Dict[str, KitItem]:
    rows = [
        ("arbalest", "Arbalest", "primary"),
        ("longbow", "War Longbow", "primary"),
        ("heavy_arbalest", "Siege Arbalest", "primary"),
        ("warbow", "Warbow", "primary"),
        ("rondel_dagger", "Rondel Dagger", "sidearm"),
        ("hand_axe", "Hand Axe", "sidearm"),
        ("arming_sword", "Arming Sword", "sidearm"),
        ("falchion", "Falchion", "sidearm"),
        ("firepot", "Firepot", "gear"),
        ("throwing_axes", "Throwing Axes", "gear"),
        ("pry_hook", "Pry Hook", "gear"),
        ("grapple_hook", "Grapple Hook", "gear"),
        ("ram_kit", "Ram Kit", "gear"),
        ("sapper_pick", "Sapper Pick", "gear"),
        ("signal_horn", "Signal Horn", "gear"),
        ("semaphore_flags", "Semaphore Flags", "gear"),
        ("bandage_roll", "Bandage Roll", "gear"),
        ("herb_pouch", "Herb Pouch", "gear"),
        ("spyglass", "Spyglass", "gear"),
        ("far_eye", "Far-Eye Lens", "gear"),
        ("hooded_cloak", "Hooded Cloak", "gear"),
        ("mud_camo", "Mud Camo", "gear"),
        ("quiver", "Quiver", "gear"),
        ("bolt_case", "Bolt Case", "gear"),
        ("smoke_pot", "Smoke Pot", "gear"),
        ("dust_pouch", "Dust Pouch", "gear"),
    ]
    return {
        item_id: KitItem(item_id, label, slot, "sword_era")
        for item_id, label, slot in rows
    }


WW1_SIDES: Dict[str, Dict[str, str]] = {
    BRITISH: {
        "long_arm": "smle_no1_mk3",
        "heavy_weapon": "lewis_gun",
        "sidearm": "webley_mk6",
        "melee_weapon": "pattern_1907_bayonet",
        "grenades": "mills_no5",
        "wire_tool": "wire_cutters",
        "demolition_kit": "demolition_satchel",
        "signal_kit": "field_telephone",
        "medical_kit": "first_aid_satchel",
        "optic": "binoculars",
        "concealment": "scrim",
        "ammo_pouch": "ammo_satchel",
        "smoke": "smoke_bomb",
    },
    GERMAN: {
        "long_arm": "gewehr_98",
        "heavy_weapon": "mg08_15",
        "sidearm": "luger_p08",
        "melee_weapon": "trench_club",
        "grenades": "stielhandgranate_m1917",
        "wire_tool": "wire_cutters",
        "demolition_kit": "demolition_satchel",
        "signal_kit": "field_telephone",
        "medical_kit": "first_aid_satchel",
        "optic": "binoculars",
        "concealment": "scrim",
        "ammo_pouch": "ammo_satchel",
        "smoke": "smoke_bomb",
    },
}

SWORD_SIDES: Dict[str, Dict[str, str]] = {
    SWORD_NORTH: {
        "long_arm": "arbalest",
        "heavy_weapon": "heavy_arbalest",
        "sidearm": "rondel_dagger",
        "melee_weapon": "arming_sword",
        "grenades": "firepot",
        "wire_tool": "pry_hook",
        "demolition_kit": "ram_kit",
        "signal_kit": "signal_horn",
        "medical_kit": "bandage_roll",
        "optic": "spyglass",
        "concealment": "hooded_cloak",
        "ammo_pouch": "quiver",
        "smoke": "smoke_pot",
    },
    SWORD_SOUTH: {
        "long_arm": "longbow",
        "heavy_weapon": "warbow",
        "sidearm": "hand_axe",
        "melee_weapon": "falchion",
        "grenades": "throwing_axes",
        "wire_tool": "grapple_hook",
        "demolition_kit": "sapper_pick",
        "signal_kit": "semaphore_flags",
        "medical_kit": "herb_pouch",
        "optic": "far_eye",
        "concealment": "mud_camo",
        "ammo_pouch": "bolt_case",
        "smoke": "dust_pouch",
    },
}

KIT_CATALOGS: Dict[str, EraKit] = {
    "ww1": EraKit("ww1", WW1_SIDES, _ww1_items(), WW1_PATTERNS),
    "sword_era": EraKit("sword_era", SWORD_SIDES, _sword_items(), SWORD_PATTERNS),
}

IDENTITIES: Dict[str, EraIdentity] = {
    "ww1": EraIdentity(
        "ww1",
        {
            "dublin_stoker": Origin(
                "dublin_stoker", "Dublin Stoker",
                "Stoked boilers on merchant ships; fearless in tight spaces and foul weather.",
            ),
            "kent_hop_picker": Origin(
                "kent_hop_picker", "Kent Hop Picker",
                "Worked the Kentish harvests before the colours called; patient and used to long days.",
            ),
            "glasgow_dockworker": Origin(
                "glasgow_dockworker", "Glasgow Dockworker",
                "Hauled timber and cargo on the Clyde; tough in a brawl and calm under shellfire.",
            ),
            "welsh_collier": Origin(
                "welsh_collier", "Welsh Collier",
                "Cut coal in the Valleys; reads dark ground and keeps his head when the earth shakes.",
            ),
            "silesian_foundryman": Origin(
                "silesian_foundryman", "Silesian Foundryman",
                "Cast steel in a Silesian works; knows machinery and does not flinch at noise.",
            ),
            "bavarian_forester": Origin(
                "bavarian_forester", "Bavarian Forester",
                "Tended alpine woods and hunted deer; quiet on his feet and deadly patient.",
            ),
            "scottish_highlander": Origin(
                "scottish_highlander", "Scottish Highlander",
                "Raised in the glens; steady with a rifle and stubborn in the line.",
            ),
            "newfoundland_fisherman": Origin(
                "newfoundland_fisherman", "Newfoundland Fisherman",
                "Worked the cold Atlantic banks; rugged, practical, and unbothered by rough seas.",
            ),
        },
        ("Ada", "Eamon", "Greta", "Halden", "Ingrid", "Lucian", "Maren", "Nolan",
         "Petra", "Rurik", "Talia", "Viktor", "Willem", "Yorick"),
        ("Ashby", "Bramwell", "Carrow", "Dunmore", "Ellery", "Falk", "Kessler",
         "Larkin", "Mercer", "Oakes", "Pike", "Rourke", "Thorne", "Wolfe"),
        ("Paddy", "Taffy", "Nobby", "Ginger", "Dusty", "Snowy", "Sapper", "Padre",
         "Sandy", "Lofty", "Buster", "Smiler"),
        ("fair", "light", "olive", "tan", "umber", "deep"),
        ("young", "seasoned", "weathered"),
        ("lean", "wiry", "stocky", "broad"),
        ("clean", "moustache", "stubble", "beard"),
    ),
    "sword_era": EraIdentity(
        "sword_era",
        {
            "fen_ranger": Origin(
                "fen_ranger", "Fen Ranger",
                "Guided salt carts through the marsh at night; patient and hard to surprise.",
            ),
            "town_armourer": Origin(
                "town_armourer", "Town Armourer",
                "Mended mail and crossbows in a guild street; steady hands and a short temper.",
            ),
            "hill_shepherd": Origin(
                "hill_shepherd", "Hill Shepherd",
                "Kept sheep on the high downs; long sight and a stubborn streak.",
            ),
            "river_bargeman": Origin(
                "river_bargeman", "River Bargeman",
                "Poled freight through the river towns; strong-backed and used to rough company.",
            ),
        },
        ("Aldis", "Berta", "Corvin", "Dagna", "Eirik", "Hestra", "Ivo", "Merta"),
        ("Ashdown", "Briar", "Cole", "Dunmore", "Fenwick", "Hale", "Marsh", "Rook"),
        ("Rook", "Sparrow", "Ash", "Tanner", "Smith", "Grey"),
        ("fair", "light", "olive", "tan", "umber", "deep"),
        ("young", "seasoned", "weathered"),
        ("lean", "wiry", "stocky", "broad"),
        ("clean", "moustache", "stubble", "beard"),
    ),
}


@dataclass
class KitRecipe:
    pattern_id: str
    primary_family: str
    sidearm_family: str
    gear_families: Tuple[str, str]
    mods: List[str] = field(default_factory=list)
    wear: int = 0


@dataclass
class Mercenary:
    uuid: str
    name: str
    nickname: str
    origin_era_id: str
    origin_id: str
    origin_label: str
    background: str
    look: Dict[str, str]
    traits: Tuple[str, str]
    kit: KitRecipe
    wounded: bool = False
    contracts: int = 0
    hard_contracts: int = 0
    extracted: int = 0
    downed: int = 0
    optional_objectives: int = 0
    scars: List[Dict[str, str]] = field(default_factory=list)
    last_contract_id: str = ""
    last_mission_id: str = ""

    def display_name(self) -> str:
        if self.nickname:
            return f'{self.name} "{self.nickname}"'
        return self.name

    def trait_labels(self) -> str:
        return ", ".join(TRAITS[trait_id].label for trait_id in self.traits)

    def mod_labels(self) -> List[str]:
        return [FIELD_MODS[mod_id].label for mod_id in self.kit.mods]

    def medals(self) -> List[str]:
        earned: List[str] = []
        if self.contracts >= 1:
            earned.append("Baptism of Fire")
        if self.hard_contracts >= 1:
            earned.append("Hard Contract Bar")
        if self.optional_objectives >= 1:
            earned.append("Optional Objective Citation")
        if self.contracts >= 5:
            earned.append("Five Contracts Clasp")
        if self.downed >= 1 and self.extracted >= 1:
            earned.append("Brought Home")
        return earned


@dataclass(frozen=True)
class ResolvedKit:
    era_id: str
    side: str
    items: Tuple[Tuple[str, str], ...]
    item_ids: Tuple[str, ...]
    labels: Tuple[str, ...]

    def has_item(self, item_id: str) -> bool:
        return item_id in self.item_ids


@dataclass(frozen=True)
class Contract:
    contract_id: str
    mission_id: str
    label: str
    era_id: str
    side: str
    hard: bool = False
    base_fee: int = STANDARD_FEE
    optional_bonus: int = OPTIONAL_BONUS
    optional_label: str = "optional task"


@dataclass
class Company:
    seed: int
    ledger: int = STARTING_LEDGER
    ledger_entries: List[Dict[str, Any]] = field(default_factory=list)
    roster: List[Mercenary] = field(default_factory=list)
    memorial: List[Dict[str, Any]] = field(default_factory=list)
    veterans: List[Dict[str, Any]] = field(default_factory=list)
    draft: List[Mercenary] = field(default_factory=list)
    draft_cycle: int = 0
    draft_nonce: int = 0
    draft_era_id: str = "ww1"
    notice_used: bool = False
    contracts_settled: int = 0
    max_roster: int = MAX_ROSTER


def validate_era_kit(era_kit: EraKit) -> None:
    for side, bindings in era_kit.sides.items():
        for family in REQUIRED_FAMILIES:
            if family in bindings:
                item_id = bindings[family]
            elif family in era_kit.fallbacks:
                fallback = era_kit.fallbacks[family]
                item_id = bindings.get(fallback, "")
            else:
                raise ValueError(f"{era_kit.era_id}/{side}: missing family {family}")
            if item_id not in era_kit.items:
                raise ValueError(f"{era_kit.era_id}/{side}: unknown item {item_id}")
            item = era_kit.items[item_id]
            if item.era_id != era_kit.era_id:
                raise ValueError(f"{era_kit.era_id}/{side}: item {item_id} era mismatch")
            if item.slot != FAMILY_SLOTS[family]:
                raise ValueError(f"{era_kit.era_id}/{side}: slot mismatch for {family}")
    for pattern in era_kit.patterns.values():
        for family in (
            pattern.primary_family,
            pattern.sidearm_family,
            pattern.gear_families[0],
            pattern.gear_families[1],
        ):
            if family not in REQUIRED_FAMILIES:
                raise ValueError(f"unknown family in pattern {pattern.pattern_id}")


def resolve_kit(
    merc: Mercenary, era_id: str, side: str, catalogs: Dict[str, EraKit]
) -> ResolvedKit:
    era_kit = catalogs.get(era_id)
    if era_kit is None:
        raise ValueError(f"unknown era {era_id}")
    bindings = era_kit.sides.get(side)
    if bindings is None:
        raise ValueError(f"unknown side {side} for era {era_id}")
    recipe = merc.kit
    families = (
        ("primary", recipe.primary_family),
        ("sidearm", recipe.sidearm_family),
        ("gear", recipe.gear_families[0]),
        ("gear", recipe.gear_families[1]),
    )
    resolved_items: List[Tuple[str, str]] = []
    labels: List[str] = []
    for slot, family in families:
        lookup = family
        seen = set()
        while lookup not in bindings:
            if lookup in era_kit.fallbacks and lookup not in seen:
                seen.add(lookup)
                lookup = era_kit.fallbacks[lookup]
            else:
                raise ValueError(
                    f"{era_kit.era_id}/{side}: family {family} not bound"
                )
        item_id = bindings[lookup]
        item = era_kit.items.get(item_id)
        if item is None:
            raise ValueError(f"{era_kit.era_id}/{side}: unknown item {item_id}")
        if item.era_id != era_id:
            raise ValueError(
                f"cross-era item rejected: {item_id} ({item.era_id}) in {era_id}"
            )
        resolved_items.append((slot, item_id))
        labels.append(item.label)
    return ResolvedKit(
        era_id=era_id,
        side=side,
        items=tuple(resolved_items),
        item_ids=tuple(item_id for _, item_id in resolved_items),
        labels=tuple(labels),
    )


def resolve_modifiers(
    merc: Mercenary, era_id: str = "ww1", side: str = BRITISH,
    catalogs: Optional[Dict[str, EraKit]] = None,
) -> Dict[str, float]:
    catalog_map = catalogs if catalogs is not None else KIT_CATALOGS
    resolve_kit(merc, era_id, side, catalog_map)
    combined: Dict[str, float] = {}
    for trait_id in merc.traits:
        for key, value in TRAITS[trait_id].modifiers.items():
            combined[key] = combined.get(key, 1.0) * value
    for mod_id in merc.kit.mods:
        for key, value in FIELD_MODS[mod_id].modifiers.items():
            combined[key] = combined.get(key, 1.0) * value
    return {key: round(value, 6) for key, value in sorted(combined.items())}


def can_revive(
    merc: Mercenary, era_id: str = "ww1", side: str = BRITISH,
    catalogs: Optional[Dict[str, EraKit]] = None,
) -> bool:
    catalog_map = catalogs if catalogs is not None else KIT_CATALOGS
    resolve_kit(merc, era_id, side, catalog_map)
    if "stretcher_bearer" in merc.traits:
        return True
    return "medical_kit" in merc.kit.gear_families


def has_gear_family(
    merc: Mercenary, family: str, era_id: str = "ww1", side: str = BRITISH
) -> bool:
    if family in merc.kit.gear_families:
        return True
    if family == merc.kit.primary_family or family == merc.kit.sidearm_family:
        return True
    return False


def max_health(merc: Mercenary) -> int:
    return WOUNDED_MAX_HEALTH if merc.wounded else FULL_MAX_HEALTH


def _unique_name(rng: random.Random, identity: EraIdentity, used: set[str]) -> str:
    for _ in range(32):
        candidate = f"{rng.choice(identity.first_names)} {rng.choice(identity.last_names)}"
        if candidate not in used:
            return candidate
    base = f"{rng.choice(identity.first_names)} {rng.choice(identity.last_names)}"
    suffix = 2
    while f"{base} {suffix}" in used:
        suffix += 1
    return f"{base} {suffix}"


def _unique_uuid(rng: random.Random, used: set[str]) -> str:
    for _ in range(64):
        candidate = f"merc-{rng.getrandbits(64):016x}"
        if candidate not in used:
            return candidate
    raise ValueError("unable to allocate unique mercenary uuid")


def make_mercenary(
    rng: random.Random,
    era_id: str,
    used_names: Sequence[str],
    used_uuids: Sequence[str],
    pattern_id: Optional[str] = None,
) -> Mercenary:
    identity = IDENTITIES.get(era_id)
    era_kit = KIT_CATALOGS.get(era_id)
    if identity is None or era_kit is None:
        raise ValueError(f"missing identity or kit catalog for {era_id}")
    name = _unique_name(rng, identity, set(used_names))
    uuid = _unique_uuid(rng, set(used_uuids))
    origin_ids = tuple(identity.origins.keys())
    origin = identity.origins[rng.choice(origin_ids)]
    pattern_ids = tuple(era_kit.patterns.keys())
    chosen_pattern_id = pattern_id or rng.choice(pattern_ids)
    pattern = era_kit.patterns[chosen_pattern_id]
    first_trait = rng.choice(POSITIVE_TRAITS)
    if rng.random() < SECOND_TRAIT_POSITIVE_CHANCE:
        second_pool = tuple(t for t in POSITIVE_TRAITS if t != first_trait)
    else:
        second_pool = FLAW_TRAITS
    second_trait = rng.choice(second_pool)
    mods: List[str] = []
    if rng.random() < STARTING_FIELD_MOD_CHANCE:
        mods.append(rng.choice(FIELD_MOD_IDS))
    look = {
        "skin_tone": rng.choice(identity.skin_tones),
        "age": rng.choice(identity.ages),
        "build": rng.choice(identity.builds),
        "facial_hair": rng.choice(identity.facial_hair),
    }
    return Mercenary(
        uuid=uuid,
        name=name,
        nickname=rng.choice(identity.nicknames),
        origin_era_id=era_id,
        origin_id=origin.origin_id,
        origin_label=origin.label,
        background=origin.background,
        look=look,
        traits=(first_trait, second_trait),
        kit=KitRecipe(
            pattern_id=pattern.pattern_id,
            primary_family=pattern.primary_family,
            sidearm_family=pattern.sidearm_family,
            gear_families=(pattern.gear_families[0], pattern.gear_families[1]),
            mods=mods,
        ),
    )


def known_names(company: Company) -> List[str]:
    names: List[str] = [person.name for person in company.roster]
    names.extend(str(record.get("name", "")) for record in company.memorial)
    names.extend(str(record.get("name", "")) for record in company.veterans)
    names.extend(person.name for person in company.draft)
    return [name for name in names if name]


def known_uuids(company: Company) -> List[str]:
    uuids: List[str] = [person.uuid for person in company.roster]
    uuids.extend(str(record.get("uuid", "")) for record in company.memorial)
    uuids.extend(str(record.get("uuid", "")) for record in company.veterans)
    uuids.extend(person.uuid for person in company.draft)
    return [uuid for uuid in uuids if uuid]


def roll_draft(
    company: Company,
    catalogs: Optional[Dict[str, EraKit]] = None,
    count: int = DRAFT_SIZE,
) -> List[Mercenary]:
    catalog_map = catalogs if catalogs is not None else KIT_CATALOGS
    era_kit = catalog_map.get(company.draft_era_id)
    if era_kit is None:
        raise ValueError(f"unknown draft era {company.draft_era_id}")
    seed = (
        company.seed * 1000003
        + company.draft_cycle * 7919
        + company.draft_nonce * 104729
        + sum(ord(c) for c in company.draft_era_id) * 31
        + 17
    ) & 0x7FFFFFFF
    rng = random.Random(seed)
    used_names = known_names(company)
    used_uuids = known_uuids(company)
    pattern_ids = list(era_kit.patterns.keys())
    rng.shuffle(pattern_ids)
    candidates: List[Mercenary] = []
    for index in range(count):
        pattern_id = pattern_ids[index % len(pattern_ids)]
        candidate = make_mercenary(
            rng, company.draft_era_id, used_names, used_uuids, pattern_id
        )
        used_names.append(candidate.name)
        used_uuids.append(candidate.uuid)
        candidates.append(candidate)
    company.draft = candidates
    return candidates


def make_founder(
    company: Company, catalogs: Optional[Dict[str, EraKit]] = None
) -> Mercenary:
    catalog_map = catalogs if catalogs is not None else KIT_CATALOGS
    era_kit = catalog_map[company.draft_era_id]
    rng = random.Random((company.seed * 65537 + 101) & 0x7FFFFFFF)
    pattern_id = sorted(era_kit.patterns.keys())[0]
    founder = make_mercenary(
        rng, company.draft_era_id, known_names(company), known_uuids(company),
        pattern_id,
    )
    return founder


def found_company(
    seed: int, catalogs: Optional[Dict[str, EraKit]] = None,
    draft_era_id: str = "ww1",
) -> Company:
    company = Company(seed=seed, draft_era_id=draft_era_id)
    founder = make_founder(company, catalogs)
    company.roster.append(founder)
    roll_draft(company, catalogs)
    return company


def advance_draft(company: Company, catalogs: Optional[Dict[str, EraKit]] = None) -> List[Mercenary]:
    company.draft_cycle += 1
    company.draft_nonce = 0
    company.notice_used = False
    return roll_draft(company, catalogs)


def hire_candidate(company: Company, index: int) -> Optional[Mercenary]:
    if len(company.roster) >= company.max_roster:
        return None
    if index < 0 or index >= len(company.draft):
        return None
    person = company.draft.pop(index)
    company.roster.append(person)
    return person


def specialist_notice(
    company: Company, catalogs: Optional[Dict[str, EraKit]] = None
) -> bool:
    if (
        company.notice_used
        or company.ledger < SPECIALIST_NOTICE_COST
        or len(company.roster) >= company.max_roster
    ):
        return False
    company.ledger -= SPECIALIST_NOTICE_COST
    company.ledger_entries.append(
        {
            "kind": "specialist_notice",
            "amount": -SPECIALIST_NOTICE_COST,
            "ledger_after": company.ledger,
            "cycle": company.draft_cycle,
        }
    )
    company.notice_used = True
    company.draft_nonce += 1
    roll_draft(company, catalogs)
    return True


def deploy_snapshot(
    company: Company, merc_uuid: str, contract: Contract,
    catalogs: Optional[Dict[str, EraKit]] = None,
) -> Dict[str, Any]:
    catalog_map = catalogs if catalogs is not None else KIT_CATALOGS
    person = next((p for p in company.roster if p.uuid == merc_uuid), None)
    if person is None:
        raise ValueError("mercenary not in roster")
    resolved = resolve_kit(person, contract.era_id, contract.side, catalog_map)
    return {
        "uuid": person.uuid,
        "name": person.display_name(),
        "era_id": contract.era_id,
        "side": contract.side,
        "kit_items": list(resolved.items),
        "traits": list(person.traits),
        "mods": list(person.kit.mods),
        "wounded": person.wounded,
        "max_health": max_health(person),
        "modifiers": resolve_modifiers(
            person, contract.era_id, contract.side, catalog_map
        ),
        "can_revive": can_revive(person, contract.era_id, contract.side, catalog_map),
        "look": dict(person.look),
    }


def _field_mod_offer(
    company: Company, person: Mercenary, contract: Contract
) -> List[str]:
    owned = set(person.kit.mods)
    if len(owned) >= MAX_FIELD_MODS:
        return []
    pool = [mod_id for mod_id in FIELD_MOD_IDS if mod_id not in owned]
    if not pool:
        return []
    seed = (
        company.seed * 31337
        + company.contracts_settled * 997
        + sum(ord(c) for c in person.uuid) * 13
        + sum(ord(c) for c in contract.contract_id)
    ) & 0x7FFFFFFF
    rng = random.Random(seed)
    rng.shuffle(pool)
    return pool[: min(2, len(pool))]


def apply_field_mod(
    company: Company, merc_uuid: str, mod_id: str
) -> bool:
    person = next((p for p in company.roster if p.uuid == merc_uuid), None)
    if person is None or mod_id not in FIELD_MODS:
        return False
    if len(person.kit.mods) >= MAX_FIELD_MODS or mod_id in person.kit.mods:
        return False
    person.kit.mods.append(mod_id)
    company.ledger_entries.append(
        {
            "kind": "field_mod",
            "amount": 0,
            "merc": person.uuid,
            "mod_id": mod_id,
            "ledger_after": company.ledger,
        }
    )
    return True


def settle_contract(
    company: Company,
    contract: Contract,
    merc_uuid: str,
    objectives_completed: bool,
    extracted: bool,
    downed: bool,
    optional_done: bool = False,
    killed: bool = False,
    field_mod_choice: Optional[str] = None,
    catalogs: Optional[Dict[str, EraKit]] = None,
) -> Dict[str, Any]:
    catalog_map = catalogs if catalogs is not None else KIT_CATALOGS
    person = next((p for p in company.roster if p.uuid == merc_uuid), None)
    if person is None:
        raise ValueError("unknown mercenary")
    if killed and extracted:
        raise ValueError("a mercenary cannot be extracted and killed")
    if killed and downed is False:
        downed = True
    resolved = resolve_kit(person, contract.era_id, contract.side, catalog_map)
    ledger_before = company.ledger
    base_fee = 0
    optional_bonus = 0
    if extracted and objectives_completed:
        base_fee = int(round(contract.base_fee * (HARD_MULTIPLIER if contract.hard else 1.0)))
        if optional_done:
            optional_bonus = contract.optional_bonus
    total_payout = base_fee + optional_bonus
    gratuity = 0
    lost_kit: List[str] = []
    scars_added: List[str] = []
    field_offer: List[str] = []
    field_applied = ""
    result: Dict[str, Any]

    if killed:
        gratuity = min(DEATH_GRATUITY, max(0, ledger_before))
        company.ledger = max(0, ledger_before - gratuity)
        person.contracts += 1
        if contract.hard:
            person.hard_contracts += 1
        if optional_done:
            person.optional_objectives += 1
        lost_kit = list(resolved.labels) + [
            f"Mod: {FIELD_MODS[mod_id].label}" for mod_id in person.kit.mods
        ]
        company.roster.remove(person)
        memorial_record = {
            "uuid": person.uuid,
            "name": person.name,
            "nickname": person.nickname,
            "origin": person.origin_label,
            "origin_era_id": person.origin_era_id,
            "era_id": contract.era_id,
            "mission_id": contract.mission_id,
            "contract_id": contract.contract_id,
            "side": contract.side,
            "contracts_served": person.contracts,
            "hard_contracts": person.hard_contracts,
            "scars": list(person.scars),
            "traits": list(person.traits),
            "kit_lost": list(lost_kit),
            "medals": person.medals(),
            "look": dict(person.look),
        }
        company.memorial.append(memorial_record)
        entry = {
            "kind": "contract_killed",
            "contract_id": contract.contract_id,
            "merc_uuid": person.uuid,
            "amount": -gratuity,
            "fee": 0,
            "optional_bonus": 0,
            "gratuity": gratuity,
            "ledger_before": ledger_before,
            "ledger_after": company.ledger,
            "lost_kit": list(lost_kit),
        }
        company.ledger_entries.append(entry)
        result = {
            "status": "killed",
            "contract_id": contract.contract_id,
            "merc": _person_summary(person, resolved, catalog_map),
            "fee": 0,
            "optional_bonus": 0,
            "total_fee": 0,
            "gratuity": gratuity,
            "ledger_before": ledger_before,
            "ledger_after": company.ledger,
            "lost_kit": lost_kit,
            "scars_added": [],
            "wounded_after": False,
            "field_mod_offer": [],
            "field_mod_applied": "",
            "memorial": memorial_record,
            "draft_uuid": "",
        }
    elif extracted:
        person.contracts += 1
        if contract.hard:
            person.hard_contracts += 1
        if optional_done:
            person.optional_objectives += 1
        person.extracted += 1
        person.last_contract_id = contract.contract_id
        person.last_mission_id = contract.mission_id
        person.kit.wear += 1
        if downed:
            person.downed += 1
            scar = {
                "mission_id": contract.mission_id,
                "contract_id": contract.contract_id,
                "label": contract.label,
                "era_id": contract.era_id,
                "side": contract.side,
            }
            person.scars.append(scar)
            scars_added.append(contract.label)
            person.wounded = True
        else:
            person.wounded = False
        company.ledger = ledger_before + total_payout
        entry = {
            "kind": "contract_extracted",
            "contract_id": contract.contract_id,
            "merc_uuid": person.uuid,
            "amount": total_payout,
            "fee": base_fee,
            "optional_bonus": optional_bonus,
            "gratuity": 0,
            "ledger_before": ledger_before,
            "ledger_after": company.ledger,
            "lost_kit": [],
        }
        company.ledger_entries.append(entry)
        if objectives_completed and (contract.hard or optional_done):
            field_offer = _field_mod_offer(company, person, contract)
            if field_mod_choice is not None:
                if field_mod_choice in field_offer and apply_field_mod(
                    company, person.uuid, field_mod_choice
                ):
                    field_applied = field_mod_choice
        result = {
            "status": "extracted",
            "contract_id": contract.contract_id,
            "merc": _person_summary(person, resolved, catalog_map),
            "fee": base_fee,
            "optional_bonus": optional_bonus,
            "total_fee": total_payout,
            "gratuity": 0,
            "ledger_before": ledger_before,
            "ledger_after": company.ledger,
            "lost_kit": [],
            "scars_added": scars_added,
            "wounded_after": person.wounded,
            "field_mod_offer": field_offer,
            "field_mod_applied": field_applied,
            "memorial": None,
            "draft_uuid": "",
        }
    else:
        person.last_contract_id = contract.contract_id
        person.last_mission_id = contract.mission_id
        company.ledger = ledger_before
        company.ledger_entries.append(
            {
                "kind": "contract_not_extracted",
                "contract_id": contract.contract_id,
                "merc_uuid": person.uuid,
                "amount": 0,
                "fee": 0,
                "optional_bonus": 0,
                "gratuity": 0,
                "ledger_before": ledger_before,
                "ledger_after": company.ledger,
                "lost_kit": [],
            }
        )
        result = {
            "status": "not_extracted",
            "contract_id": contract.contract_id,
            "merc": _person_summary(person, resolved, catalog_map),
            "fee": 0,
            "optional_bonus": 0,
            "total_fee": 0,
            "gratuity": 0,
            "ledger_before": ledger_before,
            "ledger_after": company.ledger,
            "lost_kit": [],
            "scars_added": [],
            "wounded_after": person.wounded,
            "field_mod_offer": [],
            "field_mod_applied": "",
            "memorial": None,
            "draft_uuid": "",
        }

    company.contracts_settled += 1
    advance_draft(company, catalog_map)
    if company.draft:
        result["draft_uuid"] = company.draft[0].uuid
    return result


def _person_summary(
    person: Mercenary, resolved: ResolvedKit, catalogs: Dict[str, EraKit]
) -> Dict[str, Any]:
    return {
        "uuid": person.uuid,
        "name": person.display_name(),
        "origin": person.origin_label,
        "origin_era_id": person.origin_era_id,
        "wounded": person.wounded,
        "traits": [TRAITS[t].label for t in person.traits],
        "kit_labels": list(resolved.labels),
        "mods": person.mod_labels(),
        "contracts": person.contracts,
        "hard_contracts": person.hard_contracts,
        "scars": [scar["label"] for scar in person.scars],
        "medals": person.medals(),
        "wear": person.kit.wear,
    }


def treat_wound(company: Company, merc_uuid: str) -> bool:
    person = next((p for p in company.roster if p.uuid == merc_uuid), None)
    if person is None or not person.wounded:
        return False
    cost = min(TREAT_WOUND_COST, company.ledger)
    company.ledger -= cost
    company.ledger_entries.append(
        {
            "kind": "wound_treatment",
            "amount": -cost,
            "merc": person.uuid,
            "ledger_after": company.ledger,
        }
    )
    person.wounded = False
    return True


def retire_person(company: Company, merc_uuid: str) -> bool:
    person = next((p for p in company.roster if p.uuid == merc_uuid), None)
    if person is None:
        return False
    company.roster.remove(person)
    company.veterans.append(
        {
            "uuid": person.uuid,
            "name": person.name,
            "nickname": person.nickname,
            "origin": person.origin_label,
            "origin_era_id": person.origin_era_id,
            "contracts": person.contracts,
            "hard_contracts": person.hard_contracts,
            "scars": list(person.scars),
            "traits": list(person.traits),
            "pattern_id": person.kit.pattern_id,
            "mods": list(person.kit.mods),
            "medals": person.medals(),
        }
    )
    return True


def format_person_card(
    person: Mercenary, era_id: str, side: str,
    catalogs: Optional[Dict[str, EraKit]] = None,
) -> str:
    catalog_map = catalogs if catalogs is not None else KIT_CATALOGS
    resolved = resolve_kit(person, era_id, side, catalog_map)
    trait_lines = "; ".join(
        f"{TRAITS[trait_id].label} ({TRAITS[trait_id].effect.rstrip('.')})"
        for trait_id in person.traits
    )
    mod_text = ", ".join(person.mod_labels()) or "none"
    condition = "WOUNDED 70 max HP" if person.wounded else "FIT 100 max HP"
    scar_text = ", ".join(scar["label"] for scar in person.scars) or "none"
    medals = ", ".join(person.medals()) or "none"
    look = person.look
    return (
        f"{person.display_name()} - {person.origin_label} [{person.origin_era_id}]\n"
        f"  {person.background}\n"
        f"  Look: {look['age']}, {look['build']}, {look['facial_hair']}, {look['skin_tone']} skin\n"
        f"  Traits: {trait_lines}\n"
        f"  Condition: {condition}\n"
        f"  Kit ({era_id} / {side}): {' | '.join(resolved.labels)}\n"
        f"  Bonded mods ({len(person.kit.mods)}/{MAX_FIELD_MODS}): {mod_text}\n"
        f"  Record: {person.contracts} contracts ({person.hard_contracts} hard), "
        f"{person.optional_objectives} optional, {person.downed} downed, "
        f"wear {person.kit.wear}\n"
        f"  Scars: {scar_text} | Medals: {medals}"
    )


def format_result_card(result: Dict[str, Any], contract: Contract) -> str:
    merc = result["merc"]
    lines = [
        f"AFTER-ACTION: {contract.label} [{contract.era_id} / {contract.side}]",
        f"  {merc['name']} - {merc['origin']} - {result['status'].upper()}",
    ]
    if result["status"] == "killed":
        lines.append(
            f"  Lost personal kit: {', '.join(result['lost_kit'])}"
        )
        lines.append(
            f"  Ledger: {result['ledger_before']} -> {result['ledger_after']} "
            f"(fee +{result['fee']}, gratuity -{result['gratuity']})"
        )
        lines.append(
            f"  Roll of Honour: {result['memorial']['name']} "
            f"({result['memorial']['contracts_served']} contracts, "
            f"{len(result['memorial']['scars'])} scars)"
        )
    else:
        scar_text = ", ".join(result["scars_added"]) or "none"
        lines.append(
            f"  Wounded after: {result['wounded_after']} | Scar added: {scar_text}"
        )
        lines.append(
            f"  Ledger: {result['ledger_before']} -> {result['ledger_after']} "
            f"(fee +{result['fee']}, optional +{result['optional_bonus']}, "
            f"payout +{result['total_fee']})"
        )
        if result["field_mod_offer"]:
            labels = [FIELD_MODS[m].label for m in result["field_mod_offer"]]
            lines.append(f"  Field mod offer: {' / '.join(labels)}")
            if result["field_mod_applied"]:
                lines.append(
                    f"  Field mod applied: {FIELD_MODS[result['field_mod_applied']].label}"
                )
    lines.append(
        f"  Next draft cycle: 3 candidates ready (first {result.get('draft_uuid', '')})"
    )
    return "\n".join(lines)


def simulate_campaign(seed: int = 1916) -> Dict[str, Any]:
    company = found_company(seed)
    founder = company.roster[0]
    hired = hire_candidate(company, 0)
    assert hired is not None
    hired_card = format_person_card(hired, "ww1", BRITISH)
    over_the_top = Contract(
        "ww1_over_the_top", "ww1_over_the_top", "Over the Top", "ww1", BRITISH,
        optional_label="recover strongpoint orders",
    )
    stand_to_british = Contract(
        "ww1_stand_to", "ww1_stand_to", "Stand-to", "ww1", BRITISH, hard=True,
        optional_label="report assembly lanes",
    )
    stand_to_german = Contract(
        "ww1_stand_to", "ww1_stand_to", "Stand-to", "ww1", GERMAN, hard=True,
        optional_label="report assembly lanes",
    )
    first = settle_contract(
        company, over_the_top, founder.uuid,
        objectives_completed=True, extracted=True, downed=True,
        optional_done=True,
    )
    treated = treat_wound(company, founder.uuid)
    assert treated
    second = settle_contract(
        company, stand_to_german, founder.uuid,
        objectives_completed=True, extracted=True, downed=False,
        optional_done=False,
    )
    if second["field_mod_offer"]:
        chosen_mod = second["field_mod_offer"][0]
        assert apply_field_mod(company, founder.uuid, chosen_mod)
        second["field_mod_applied"] = chosen_mod
    third = settle_contract(
        company, stand_to_british, hired.uuid,
        objectives_completed=True, extracted=False, downed=True,
        optional_done=False, killed=True,
    )
    replacement = hire_candidate(company, 0)
    assert replacement is not None
    notice_before = company.ledger
    notice_ok = specialist_notice(company)
    after_notice = company.ledger
    assert notice_before - after_notice == SPECIALIST_NOTICE_COST
    return {
        "company": company,
        "founder": founder,
        "hired": hired,
        "hired_card": hired_card,
        "replacement": replacement,
        "contracts": [over_the_top, stand_to_british, stand_to_german],
        "results": [first, second, third],
        "notice_ok": notice_ok,
    }


def self_check() -> None:
    # Era catalogs bind every shared family and never cross eras.
    for era_id, era_kit in KIT_CATALOGS.items():
        validate_era_kit(era_kit)
        for side in era_kit.sides:
            for family in REQUIRED_FAMILIES:
                item_id = era_kit.sides[side][family]
                assert era_kit.items[item_id].era_id == era_id

    company_a = found_company(42)
    company_b = found_company(42)
    assert [p.uuid for p in company_a.draft] == [p.uuid for p in company_b.draft]
    assert [p.name for p in company_a.draft] == [p.name for p in company_b.draft]
    assert [p.traits for p in company_a.draft] == [p.traits for p in company_b.draft]
    assert [p.kit for p in company_a.draft] == [p.kit for p in company_b.draft]
    assert len({p.name for p in company_a.draft}) == DRAFT_SIZE
    assert len({p.uuid for p in company_a.draft}) == DRAFT_SIZE
    assert len({p.kit.pattern_id for p in company_a.draft}) == DRAFT_SIZE

    fields = set(Mercenary.__dataclass_fields__)
    for forbidden in (
        "level", "xp", "rarity", "class_type", "specializations", "equipment",
        "class_capacity",
    ):
        assert forbidden not in fields, forbidden
    assert not any("level" in name or "xp" in name for name in fields)
    assert not any("class" in name for name in fields)

    # Every candidate is complete and era/side legal in both eras.
    for candidate in company_a.draft + company_a.roster:
        for era_id in KIT_CATALOGS:
            for side in KIT_CATALOGS[era_id].sides:
                resolved = resolve_kit(candidate, era_id, side, KIT_CATALOGS)
                assert len(resolved.item_ids) == 4
                for item_id in resolved.item_ids:
                    assert KIT_CATALOGS[era_id].items[item_id].era_id == era_id
        assert len(candidate.traits) == 2
        assert candidate.traits[0] in POSITIVE_TRAITS
        assert candidate.traits[0] != candidate.traits[1]

    # Free sign, roster cap, no free refresh, deterministic advance, paid notice.
    for index in (0, 0):
        signed = hire_candidate(company_a, index)
        assert signed is not None
    assert len(company_a.roster) == MAX_ROSTER
    assert hire_candidate(company_a, 0) is None
    draft_ids = [p.uuid for p in company_a.draft]
    assert len(draft_ids) == DRAFT_SIZE - 2
    advanced = advance_draft(company_a)
    assert len(advanced) == DRAFT_SIZE
    assert [p.uuid for p in advanced] != draft_ids
    notice_company = found_company(7)
    notice_company.ledger = 10
    assert not specialist_notice(notice_company)
    assert len(notice_company.draft) == DRAFT_SIZE
    notice_company.ledger = 40
    old_draft = [p.uuid for p in notice_company.draft]
    assert specialist_notice(notice_company)
    assert notice_company.ledger == 40 - SPECIALIST_NOTICE_COST
    assert [p.uuid for p in notice_company.draft] != old_draft
    assert not specialist_notice(notice_company)

    # Kit resolution: side-specific, era-safe, rejects unknown era/side.
    merc = company_a.roster[0]
    british = resolve_kit(merc, "ww1", BRITISH, KIT_CATALOGS)
    german = resolve_kit(merc, "ww1", GERMAN, KIT_CATALOGS)
    assert british.item_ids != german.item_ids
    assert "smle_no1_mk3" in british.item_ids or "webley_mk6" in british.item_ids or "lewis_gun" in british.item_ids
    sword = resolve_kit(merc, "sword_era", SWORD_NORTH, KIT_CATALOGS)
    ww1_all_ids = set(KIT_CATALOGS["ww1"].items.keys())
    assert not any(item_id in ww1_all_ids for item_id in sword.item_ids)
    for item_id in sword.item_ids:
        assert KIT_CATALOGS["sword_era"].items[item_id].era_id == "sword_era"
    try:
        resolve_kit(merc, "unknown_era", BRITISH, KIT_CATALOGS)
        raise AssertionError("unknown era should fail")
    except ValueError:
        pass
    try:
        resolve_kit(merc, "ww1", SWORD_NORTH, KIT_CATALOGS)
        raise AssertionError("wrong-era side should fail")
    except ValueError:
        pass
    # No persisted concrete item id on the person; only families and mods.
    assert set(merc.kit.__dataclass_fields__) == {
        "pattern_id", "primary_family", "sidearm_family", "gear_families",
        "mods", "wear",
    }
    assert sword.item_ids != british.item_ids

    # Deploy snapshot validates against era/side and resolves modifiers.
    snapshot = deploy_snapshot(company_a, merc.uuid, Contract(
        "c", "m", "Contract", "sword_era", SWORD_SOUTH
    ))
    assert snapshot["era_id"] == "sword_era"
    assert all(
        KIT_CATALOGS["sword_era"].items[item_id].era_id == "sword_era"
        for _, item_id in snapshot["kit_items"]
    )

    # Traits and mods combine deterministically; revive from kit or trait.
    steady = Mercenary(
        "merc-test", "Test", "", "ww1", "dublin_stoker", "Dublin Stoker", "",
        {}, ("steady_hands", "stretcher_bearer"),
        KitRecipe("signaller", "long_arm", "sidearm", ("signal_kit", "smoke")),
    )
    mods = resolve_modifiers(steady, "ww1", BRITISH)
    assert mods["aim_time"] == 0.9 and mods["bolt_time"] == 0.9
    steady.kit.mods.append("wrapped_grip")
    mods = resolve_modifiers(steady, "ww1", BRITISH)
    assert mods["aim_time"] == 0.81
    assert can_revive(steady)
    bearer = Mercenary(
        "merc-aid", "Aid", "", "ww1", "kent_hop_picker", "Kent Hop Picker", "",
        {}, ("keeps_cool", "hard_of_hearing"),
        KitRecipe("stretcher_bearer", "long_arm", "sidearm", ("medical_kit", "smoke")),
    )
    assert can_revive(bearer)
    no_aid = Mercenary(
        "merc-no", "No", "", "ww1", "kent_hop_picker", "Kent Hop Picker", "",
        {}, ("keeps_cool", "hard_of_hearing"),
        KitRecipe("signaller", "long_arm", "sidearm", ("signal_kit", "smoke")),
    )
    assert not can_revive(no_aid)
    combined = Mercenary(
        "merc-comb", "Comb", "", "ww1", "kent_hop_picker", "Kent Hop Picker", "",
        {}, ("quick_step", "game_leg"),
        KitRecipe("line_rifleman", "long_arm", "melee_weapon", ("grenades", "wire_tool")),
    )
    assert resolve_modifiers(combined, "ww1", BRITISH)["sprint_speed"] == 0.972
    assert not can_revive(no_aid, "sword_era", SWORD_NORTH, KIT_CATALOGS)

    # Wounds, treatment, extraction-gated fee, hard multiplier, scars, field mods.
    c = found_company(99)
    p = c.roster[0]
    assert max_health(p) == FULL_MAX_HEALTH
    contract = Contract("ww1_over_the_top", "ww1_over_the_top", "Over the Top", "ww1", BRITISH)
    ledger_before = c.ledger
    res = settle_contract(
        c, contract, p.uuid, objectives_completed=True, extracted=True,
        downed=True, optional_done=True,
    )
    assert res["fee"] == STANDARD_FEE
    assert res["optional_bonus"] == OPTIONAL_BONUS
    assert res["total_fee"] == STANDARD_FEE + OPTIONAL_BONUS
    assert c.ledger == ledger_before + STANDARD_FEE + OPTIONAL_BONUS
    assert p.wounded and max_health(p) == WOUNDED_MAX_HEALTH
    assert len(p.scars) == 1 and p.contracts == 1 and p.downed == 1
    assert "Baptism of Fire" in p.medals()
    assert res["field_mod_offer"] and len(res["field_mod_offer"]) == 2
    assert res["field_mod_applied"] == ""
    assert c.ledger_entries[-1]["kind"] == "contract_extracted"
    # Cycle advanced after settlement; draft is fresh.
    assert len(c.draft) == DRAFT_SIZE
    assert treat_wound(c, p.uuid)
    assert not p.wounded and max_health(p) == FULL_MAX_HEALTH
    ledger_after_treat = c.ledger
    assert ledger_after_treat == ledger_before + STANDARD_FEE + OPTIONAL_BONUS - TREAT_WOUND_COST
    assert not treat_wound(c, p.uuid)

    hard_contract = Contract(
        "ww1_stand_to", "ww1_stand_to", "Stand-to", "ww1", BRITISH, hard=True,
    )
    ledger_before = c.ledger
    res_hard = settle_contract(
        c, hard_contract, p.uuid, objectives_completed=True, extracted=True,
        downed=True, optional_done=False,
    )
    assert res_hard["fee"] == int(round(STANDARD_FEE * HARD_MULTIPLIER))
    assert c.ledger == ledger_before + res_hard["fee"]
    assert res_hard["field_mod_offer"]
    assert res_hard["field_mod_applied"] == ""
    chosen_hard = res_hard["field_mod_offer"][0]
    assert apply_field_mod(c, p.uuid, chosen_hard)
    assert chosen_hard in p.kit.mods
    # Field mod choice is accepted only from the offer and only when a slot is free.
    offer_test = found_company(321)
    offer_merc = offer_test.roster[0]
    offer_merc.kit.mods.clear()
    offered_result = settle_contract(
        offer_test, contract, offer_merc.uuid, objectives_completed=True,
        extracted=True, downed=False, optional_done=True,
    )
    offer_ids = offered_result["field_mod_offer"]
    assert offer_ids and len(offer_ids) == 2
    rejected_choice = next(
        (mod_id for mod_id in FIELD_MOD_IDS if mod_id not in offer_ids), None
    )
    if rejected_choice is not None:
        rejected_result = settle_contract(
            offer_test, contract, offer_merc.uuid, objectives_completed=True,
            extracted=True, downed=False, optional_done=True,
            field_mod_choice=rejected_choice,
        )
        assert rejected_result["field_mod_applied"] == ""
        assert rejected_choice not in offer_merc.kit.mods
    second_choice = offer_ids[0]
    assert apply_field_mod(offer_test, offer_merc.uuid, second_choice)
    assert len(offer_merc.kit.mods) == 1
    # Fill the second slot with a different mod.
    other_choice = next(
        mod_id for mod_id in FIELD_MOD_IDS if mod_id != second_choice
    )
    assert apply_field_mod(offer_test, offer_merc.uuid, other_choice)
    assert len(offer_merc.kit.mods) == MAX_FIELD_MODS
    offered_full = settle_contract(
        offer_test, contract, offer_merc.uuid, objectives_completed=True,
        extracted=True, downed=False, optional_done=True,
    )
    assert offered_full["field_mod_offer"] == []
    assert offered_full["field_mod_applied"] == ""
    assert p.wounded and p.hard_contracts == 1
    assert "Hard Contract Bar" in p.medals()
    # Wounded carry over; clean extraction clears it.
    ledger_before = c.ledger
    res_clean = settle_contract(
        c, contract, p.uuid, objectives_completed=True, extracted=True, downed=False,
    )
    assert res_clean["fee"] == STANDARD_FEE
    assert not p.wounded
    assert c.ledger == ledger_before + STANDARD_FEE
    # Objectives complete but not extracted -> no fee, no wound change.
    ledger_before = c.ledger
    res_none = settle_contract(
        c, contract, p.uuid, objectives_completed=True, extracted=False, downed=False,
    )
    assert res_none["fee"] == 0 and c.ledger == ledger_before
    # Extracted without objectives -> no fee.
    res_no_obj = settle_contract(
        c, contract, p.uuid, objectives_completed=False, extracted=True, downed=False,
    )
    assert res_no_obj["fee"] == 0
    # Field mod cap and duplicate rejection.
    assert apply_field_mod(c, p.uuid, "wrapped_grip")
    assert len(p.kit.mods) == MAX_FIELD_MODS
    assert not apply_field_mod(c, p.uuid, "light_trigger")
    assert not apply_field_mod(c, p.uuid, "wrapped_grip")

    # Death: personal kit/mods lost, gratuity clamped, memorial, roster removal.
    d = found_company(123)
    victim = d.roster[0]
    victim.kit.mods.append("field_dressing")
    assert hire_candidate(d, 0) is not None
    ledger_before = d.ledger
    death = settle_contract(
        d, contract, victim.uuid, objectives_completed=True, extracted=False,
        downed=True, killed=True,
    )
    assert death["status"] == "killed" and death["fee"] == 0
    assert death["gratuity"] == DEATH_GRATUITY
    assert d.ledger == ledger_before - DEATH_GRATUITY
    assert any("Field Dressing" in label for label in death["lost_kit"])
    assert all(m.uuid != victim.uuid for m in d.roster)
    assert len(d.memorial) == 1 and d.memorial[0]["uuid"] == victim.uuid
    assert d.memorial[0]["contracts_served"] == 1
    # Gratuity clamps at zero when broke.
    broke = found_company(5)
    broke.ledger = 3
    broke_victim = broke.roster[0]
    death_broke = settle_contract(
        broke, contract, broke_victim.uuid, objectives_completed=False,
        extracted=False, downed=True, killed=True,
    )
    assert death_broke["gratuity"] == 3 and broke.ledger == 0
    # A failed but living merc returns, fee zero, no memorial.
    alive = d.roster[0]
    fail = settle_contract(
        d, contract, alive.uuid, objectives_completed=False, extracted=False,
        downed=False, killed=False,
    )
    assert fail["status"] == "not_extracted" and alive.uuid in [m.uuid for m in d.roster]
    try:
        settle_contract(d, contract, alive.uuid, True, True, False, killed=True)
        raise AssertionError("killed and extracted must fail")
    except ValueError:
        pass

    # Retirement moves a living merc to Veterans; no stash/gear return exists.
    r = found_company(11)
    retiring = r.roster[0]
    ledger_before = r.ledger
    assert retire_person(r, retiring.uuid)
    assert all(m.uuid != retiring.uuid for m in r.roster)
    assert r.veterans[-1]["uuid"] == retiring.uuid
    assert r.ledger == ledger_before
    assert not retire_person(r, retiring.uuid)
    assert hire_candidate(r, 0) is not None

    # Scripted campaign determinism and expected outcome.
    campaign_a = simulate_campaign(1916)
    campaign_b = simulate_campaign(1916)
    assert [res["ledger_after"] for res in campaign_a["results"]] == [
        res["ledger_after"] for res in campaign_b["results"]
    ]
    results = campaign_a["results"]
    assert results[0]["status"] == "extracted"
    assert results[0]["fee"] == 120 and results[0]["optional_bonus"] == 30
    assert results[0]["total_fee"] == 150
    assert results[0]["field_mod_offer"]
    assert results[1]["status"] == "extracted" and results[1]["fee"] == 180
    assert results[1]["field_mod_offer"] and results[1]["field_mod_applied"]
    assert results[2]["status"] == "killed" and results[2]["fee"] == 0
    company = campaign_a["company"]
    assert len(company.memorial) == 1
    assert len(company.roster) == 2
    assert company.ledger == 120 + 150 - 15 + 180 - 15 - 25
    assert len(company.ledger_entries) > 0


def main() -> None:
    self_check()
    campaign = simulate_campaign(1916)
    company: Company = campaign["company"]
    founder: Mercenary = campaign["founder"]
    hired: Mercenary = campaign["hired"]
    replacement: Mercenary = campaign["replacement"]
    contracts: List[Contract] = campaign["contracts"]
    results: List[Dict[str, Any]] = campaign["results"]

    print("== SAMPLE MERCENARY CARDS ==")
    print(format_person_card(founder, "ww1", BRITISH))
    print()
    print(str(campaign["hired_card"]))
    print()
    print(format_person_card(replacement, "ww1", GERMAN))
    print()
    print("== SAMPLE CROSS-ERA ISSUE ==")
    print(format_person_card(founder, "sword_era", SWORD_NORTH))
    print()
    print("== SAMPLE CONTRACT OUTCOMES ==")
    print(format_result_card(results[0], contracts[0]))
    print()
    print(format_result_card(results[1], contracts[2]))
    print()
    print(format_result_card(results[2], contracts[1]))
    print()
    print("== COMPANY LEDGER ==")
    for entry in company.ledger_entries:
        print(
            f"  {entry['kind']}: amount {entry.get('amount', 0):+}, "
            f"ledger {entry.get('ledger_before', '-')} -> {entry.get('ledger_after')}"
        )
    print(f"  funds: {company.ledger}, roster {len(company.roster)}/{MAX_ROSTER}, "
          f"memorial {len(company.memorial)}, veterans {len(company.veterans)}, "
          f"draft {len(company.draft)}")
    print("== MEMORIAL ==")
    for record in company.memorial:
        print(
            f"  {record['name']} \"{record['nickname']}\" - {record['origin']} "
            f"[{record['origin_era_id']}], killed on {record['contract_id']} "
            f"({record['era_id']}/{record['side']}), {record['contracts_served']} "
            f"contracts served, kit lost: {', '.join(record['kit_lost'])}"
        )
    print("self-check: PASS")


if __name__ == "__main__":
    main()
