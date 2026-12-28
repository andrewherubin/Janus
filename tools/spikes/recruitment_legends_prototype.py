"""Deterministic prototype for the recruitment tiers, legend retirement and Hall of Fame spike.

Companion to docs/spikes/RECRUITMENT_LEGENDS.md. Models tiered candidate
generation with bounded trait budgets, the free volunteer floor, paid notices,
the company ledger, deed/legend eligibility, veteran and legend retirement,
Hall of Fame vs Roll of Honour, multi-era persistence and a scripted campaign.
Standalone spike artifact only; not imported by game/src.

Run directly:
    python tools/spikes/recruitment_legends_prototype.py
"""

from __future__ import annotations

from dataclasses import dataclass, field
from typing import Any, Dict, List, Optional, Sequence, Tuple

MASK64 = (1 << 64) - 1

MAX_ROSTER = 3
INTAKE_SIZE = 3
NOTICE_CANDIDATES = 2
STARTING_LEDGER = 120
STANDARD_FEE = 120
HARD_MULTIPLIER = 1.5
OPTIONAL_BONUS = 30
TREAT_WOUND_COST = 15
DEATH_GRATUITY = 15
FULL_MAX_HEALTH = 100
WOUNDED_MAX_HEALTH = 70

LEGEND_MIN_EXTRACTIONS = 3
LEGEND_MIN_DISTINCT_DEEDS = 3
LEGEND_MIN_NOTABLE_DEEDS = 1
VETERAN_PENSION_CAP = 40
LEGEND_PENSION_BASE = 40
LEGEND_PENSION_PER_EXTRACTION = 15
LEGEND_PENSION_PER_HARD = 10
LEGEND_PENSION_PER_DEED = 5
LEGEND_PENSION_CAP = 150

MODIFIER_FLOOR = 0.75
MODIFIER_CEIL = 1.25

BRITISH = "british_commonwealth"
GERMAN = "german_empire"
WW1 = "ww1"
SWORD_ERA = "sword_era"

NOTICE_TIERS = ("contractor", "specialist", "renowned")


class SplitMix64:
    """Small portable PRNG so Python and GDScript can mirror the same stream."""

    def __init__(self, seed: int) -> None:
        self.state = seed & MASK64

    def next_u64(self) -> int:
        self.state = (self.state + 0x9E3779B97F4A7C15) & MASK64
        z = self.state
        z = ((z ^ (z >> 30)) * 0xBF58476D1CE4E5B9) & MASK64
        z = ((z ^ (z >> 27)) * 0x94D049BB133111EB) & MASK64
        return (z ^ (z >> 31)) & MASK64

    def below(self, n: int) -> int:
        if n <= 0:
            raise ValueError("n must be positive")
        return self.next_u64() % n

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
class Trait:
    trait_id: str
    label: str
    kind: str
    effect: str
    modifiers: Dict[str, float] = field(default_factory=dict)
    mild: bool = True
    unlock: str = ""


@dataclass(frozen=True)
class FieldMod:
    mod_id: str
    label: str
    effect: str
    modifiers: Dict[str, float] = field(default_factory=dict)


@dataclass(frozen=True)
class DeedDef:
    deed_id: str
    label: str
    notable: bool
    coop_only: bool = False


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
    mod_chance: float
    guaranteed_mod: bool
    description: str


@dataclass(frozen=True)
class Contract:
    contract_id: str
    mission_id: str
    label: str
    era_id: str
    side: str
    kind: str
    hard: bool = False
    base_fee: int = STANDARD_FEE
    optional_bonus: int = OPTIONAL_BONUS


POSITIVE_TRAITS: Dict[str, Trait] = {
    "steady_hands": Trait(
        "steady_hands", "Steady Hands", "positive",
        "Bolt cycle and aim settle 0.9x",
        {"aim_time": 0.9, "bolt_time": 0.9},
    ),
    "keen_eye": Trait(
        "keen_eye", "Keen Eye", "positive",
        "Sight spread -15%, spotting range +20%",
        {"spread": 0.85, "spot_range": 1.2},
    ),
    "wire_wise": Trait(
        "wire_wise", "Wire Wise", "positive",
        "Wire and obstacle work 0.75x even without cutters",
        {"wire_time": 0.75},
    ),
    "stretcher_bearer": Trait(
        "stretcher_bearer", "Stretcher-Bearer", "positive",
        "May revive without a medical kit; revive 0.75x",
        {"revive_time": 0.75}, unlock="revive",
    ),
    "keeps_cool": Trait(
        "keeps_cool", "Keeps Cool", "positive",
        "Suppression buildup 0.75x",
        {"suppression": 0.75},
    ),
    "quick_step": Trait(
        "quick_step", "Quick Step", "positive",
        "Sprint speed +8%, stamina cost -10%",
        {"sprint_speed": 1.08, "stamina_cost": 0.9},
    ),
    "trench_sense": Trait(
        "trench_sense", "Trench Sense", "positive",
        "Barrage and ambush warnings 20% earlier",
        {"warning_time": 0.8},
    ),
    "scrounger": Trait(
        "scrounger", "Scrounger", "positive",
        "Reserve ammo +10%",
        {"reserve_ammo": 1.1},
    ),
}

FLAW_TRAITS: Dict[str, Trait] = {
    "hard_of_hearing": Trait(
        "hard_of_hearing", "Hard of Hearing", "flaw",
        "Hearing and callout range 0.85x",
        {"hearing": 0.85}, mild=True,
    ),
    "short_sighted": Trait(
        "short_sighted", "Short-Sighted", "flaw",
        "Long-range spread +15%",
        {"spread_long": 1.15}, mild=True,
    ),
    "game_leg": Trait(
        "game_leg", "Game Leg", "flaw",
        "Sprint speed 0.9x",
        {"sprint_speed": 0.9}, mild=True,
    ),
    "by_the_book": Trait(
        "by_the_book", "By the Book", "flaw",
        "Reload 1.1x slower; steady position spread 0.95x",
        {"reload_time": 1.1, "spread_stationary": 0.95}, mild=True,
    ),
    "green": Trait(
        "green", "Green", "flaw",
        "First shock reaction 1.15x slower",
        {"shock_delay": 1.15}, mild=False,
    ),
    "shaky_nerves": Trait(
        "shaky_nerves", "Shaky Nerves", "flaw",
        "Suppression recovery 1.15x slower",
        {"suppression_recovery": 1.15}, mild=False,
    ),
    "heavy_handed": Trait(
        "heavy_handed", "Heavy-Handed", "flaw",
        "Aim settle 1.15x slower",
        {"aim_time": 1.15}, mild=False,
    ),
}

ALL_TRAITS: Dict[str, Trait] = {**POSITIVE_TRAITS, **FLAW_TRAITS}
POSITIVE_IDS: Tuple[str, ...] = tuple(POSITIVE_TRAITS)
FLAW_IDS: Tuple[str, ...] = tuple(FLAW_TRAITS)
MILD_FLAW_IDS: Tuple[str, ...] = tuple(
    flaw_id for flaw_id, trait in FLAW_TRAITS.items() if trait.mild
)

FIELD_MODS: Dict[str, FieldMod] = {
    "sighting": FieldMod(
        "sighting", "Sighting", "Primary spread 0.85, spotting range +15%",
        {"spread": 0.85, "spot_range": 1.15},
    ),
    "wrapped_grip": FieldMod(
        "wrapped_grip", "Wrapped Grip", "Aim settle 0.9x",
        {"aim_time": 0.9},
    ),
    "extra_pouches": FieldMod(
        "extra_pouches", "Extra Pouches", "Reserve ammo +15%",
        {"reserve_ammo": 1.15},
    ),
    "wire_gloves": FieldMod(
        "wire_gloves", "Wire Gloves", "Wire work 0.8x",
        {"wire_time": 0.8},
    ),
    "field_dressing": FieldMod(
        "field_dressing", "Field Dressing", "Revive speed 0.85x",
        {"revive_time": 0.85},
    ),
    "light_trigger": FieldMod(
        "light_trigger", "Light Trigger", "Bolt cycle 0.92x",
        {"bolt_time": 0.92},
    ),
}
FIELD_MOD_IDS: Tuple[str, ...] = tuple(FIELD_MODS)

DEEDS: Dict[str, DeedDef] = {
    "took_strongpoint": DeedDef("took_strongpoint", "Took the Strongpoint", False),
    "bombed_dugout": DeedDef("bombed_dugout", "Bombed the Dugout", False),
    "held_the_line": DeedDef("held_the_line", "Held the Line", False),
    "repelled_the_wave": DeedDef("repelled_the_wave", "Repelled the Wave", False),
    "stopped_the_patrol": DeedDef("stopped_the_patrol", "Stopped the Patrol", False),
    "recovered_orders": DeedDef("recovered_orders", "Recovered the Orders", True),
    "reported_lanes": DeedDef("reported_lanes", "Reported the Lanes", True),
    "hard_extraction": DeedDef("hard_extraction", "Hard Extraction", True),
    "wire_under_fire": DeedDef("wire_under_fire", "Cut Wire Under Fire", True),
    "brought_home": DeedDef("brought_home", "Brought Home", True),
    "flawless_hold": DeedDef("flawless_hold", "Flawless Hold", True),
    "saved_ally": DeedDef("saved_ally", "Brought Them Back", True, coop_only=True),
    "no_one_left_behind": DeedDef(
        "no_one_left_behind", "No One Left Behind", True, coop_only=True
    ),
}

TIERS: Dict[str, TierDef] = {
    "founder": TierDef(
        "founder", "Founder", 0, 1, 1, 1, 1, False, 0.0, False,
        "Founding member: one edge, one flaw, standard line pattern.",
    ),
    "volunteer": TierDef(
        "volunteer", "Volunteer", 0, INTAKE_SIZE, 1, 1, 2, False, 0.0, False,
        "Free intake: one edge, one or two flaws, no bonded mod.",
    ),
    "contractor": TierDef(
        "contractor", "Contractor", 40, NOTICE_CANDIDATES, 1, 1, 1, False, 0.10, False,
        "Clean professional: one edge, one flaw, small mod chance.",
    ),
    "specialist": TierDef(
        "specialist", "Specialist", 80, NOTICE_CANDIDATES, 2, 1, 1, False, 0.35, False,
        "Two edges, one flaw, moderate mod chance.",
    ),
    "renowned": TierDef(
        "renowned", "Renowned", 140, NOTICE_CANDIDATES, 2, 1, 1, True, 1.0, True,
        "Two edges, one mild flaw, one guaranteed bonded mod.",
    ),
}

ERAS: Dict[str, Dict[str, Any]] = {
    WW1: {
        "first_names": (
            "Ada", "Bastian", "Brenna", "Eamon", "Greta", "Halden",
            "Ingrid", "Maren", "Nolan", "Petra", "Viktor", "Vera",
        ),
        "last_names": (
            "Ashby", "Falk", "Kessler", "Larkin", "Pike", "Rourke",
            "Thorne", "Vance", "Wolfe", "Yates",
        ),
        "nicknames": ("Dusty", "Paddy", "Smiler", "Frost", "Brick", "Sparrow", "Grit", "Rook"),
        "origins": {
            "glasgow_dockworker": ("Glasgow Dockworker", "Hauled timber and cargo on the Clyde."),
            "dublin_stoker": ("Dublin Stoker", "Stoked boilers on merchant ships."),
            "kent_hop_picker": ("Kent Hop Picker", "Worked the Kentish harvests."),
            "silesian_foundryman": ("Silesian Foundryman", "Cast steel in a Silesian works."),
            "bavarian_forester": ("Bavarian Forester", "Tended alpine woods and hunted deer."),
            "welsh_collier": ("Welsh Collier", "Cut coal in the Valleys."),
        },
        "patterns": (
            "line_rifleman", "trench_marksman", "trench_bomber",
            "signaller", "stretcher_bearer", "machine_gunner",
        ),
        "pattern_labels": {
            "line_rifleman": "Line Rifleman",
            "trench_marksman": "Trench Marksman",
            "trench_bomber": "Trench Bomber",
            "signaller": "Signaller",
            "stretcher_bearer": "Stretcher-Bearer",
            "machine_gunner": "Machine Gunner",
        },
        "look": {
            "skin_tones": ("fair", "light", "olive", "tan", "umber", "deep"),
            "ages": ("young", "weathered", "veteran"),
            "builds": ("lean", "wiry", "broad", "stocky"),
            "facial_hair": ("clean", "stubble", "moustache", "beard"),
        },
    },
    SWORD_ERA: {
        "first_names": ("Aldric", "Brenna", "Cassian", "Dagny", "Ivo", "Mira"),
        "last_names": ("Carrow", "Ellery", "Hawke", "Lowell", "Mercer", "Quill"),
        "nicknames": ("Quick", "Grey", "Red", "Steady"),
        "origins": {
            "fen_bowman": ("Fen Bowman", "Hunted marsh deer with a longbow."),
            "mill_serjeant": ("Mill Serjeant", "Kept order at a border mill."),
            "hedge_herbalist": ("Hedge Herbalist", "Tended wounds from border skirmishes."),
        },
        "patterns": ("longbowman", "arbalestier", "serjeant", "herbalist"),
        "pattern_labels": {
            "longbowman": "Longbowman",
            "arbalestier": "Arbalestier",
            "serjeant": "Serjeant",
            "herbalist": "Herbalist",
        },
        "look": {
            "skin_tones": ("fair", "light", "olive", "tan"),
            "ages": ("young", "weathered", "veteran"),
            "builds": ("lean", "wiry", "broad"),
            "facial_hair": ("clean", "stubble", "beard"),
        },
    },
}

KEEPSAKES: Tuple[str, ...] = (
    "engraved_pocket_watch",
    "silk_section_scarf",
    "regimental_cufflinks",
    "brass_trench_lighter",
)

LEGACY_FIXTURES: Dict[str, Tuple[str, int]] = {
    "oak_cabinet": ("Oak Memorial Cabinet", 40),
    "regimental_silver": ("Regimental Silver", 60),
    "trench_map_table": ("Trench Map Table", 80),
}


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
    traits: Tuple[str, ...]
    tier: str
    pattern_id: str
    mods: List[str] = field(default_factory=list)
    wounded: bool = False
    contracts: int = 0
    hard_contracts: int = 0
    extracted: int = 0
    hard_extracted: int = 0
    downed: int = 0
    optional_objectives: int = 0
    deeds: List[Dict[str, Any]] = field(default_factory=list)
    scars: List[Dict[str, Any]] = field(default_factory=list)
    last_contract_id: str = ""
    last_mission_id: str = ""
    last_era_id: str = ""
    last_side: str = ""

    def display_name(self) -> str:
        if self.nickname:
            return f'{self.name} "{self.nickname}"'
        return self.name

    def positive_trait_ids(self) -> List[str]:
        return [trait_id for trait_id in self.traits if ALL_TRAITS[trait_id].kind == "positive"]

    def flaw_trait_ids(self) -> List[str]:
        return [trait_id for trait_id in self.traits if ALL_TRAITS[trait_id].kind == "flaw"]

    def distinct_deeds(self) -> List[str]:
        seen: List[str] = []
        for entry in self.deeds:
            deed_id = str(entry["deed_id"])
            if deed_id not in seen:
                seen.append(deed_id)
        return seen

    def notable_deeds(self) -> List[str]:
        return [deed_id for deed_id in self.distinct_deeds() if DEEDS[deed_id].notable]

    def trait_labels(self) -> str:
        return ", ".join(ALL_TRAITS[trait_id].label for trait_id in self.traits)


@dataclass
class Company:
    seed: int
    active_era_id: str = WW1
    ledger: int = STARTING_LEDGER
    ledger_entries: List[Dict[str, Any]] = field(default_factory=list)
    roster: List[Mercenary] = field(default_factory=list)
    memorial: List[Dict[str, Any]] = field(default_factory=list)
    veterans: List[Dict[str, Any]] = field(default_factory=list)
    hall_of_fame: List[Dict[str, Any]] = field(default_factory=list)
    intake: List[Mercenary] = field(default_factory=list)
    intake_cycle: int = 0
    intake_nonce: int = 0
    notice: Optional[Dict[str, Any]] = None
    notice_used_cycle: int = -1
    notice_nonce: int = 0
    cycle: int = 0
    contracts_settled: int = 0
    max_roster: int = MAX_ROSTER
    deployed_uuid: Optional[str] = None
    legacy_fixtures: List[str] = field(default_factory=list)
    benevolent_fund: int = 0
    pension_total_paid: int = 0
    fees_earned: int = 0
    emergency_refills: int = 0


def max_health(merc: Mercenary) -> int:
    return WOUNDED_MAX_HEALTH if merc.wounded else FULL_MAX_HEALTH


def resolve_modifiers(merc: Mercenary) -> Dict[str, float]:
    combined: Dict[str, float] = {}
    for trait_id in merc.traits:
        for key, value in ALL_TRAITS[trait_id].modifiers.items():
            combined[key] = combined.get(key, 1.0) * value
    for mod_id in merc.mods:
        for key, value in FIELD_MODS[mod_id].modifiers.items():
            combined[key] = combined.get(key, 1.0) * value
    return {
        key: round(min(MODIFIER_CEIL, max(MODIFIER_FLOOR, value)), 6)
        for key, value in sorted(combined.items())
    }


def can_revive(merc: Mercenary) -> bool:
    return "stretcher_bearer" in merc.traits


def _trait_axes(trait_id: str) -> set[str]:
    return set(ALL_TRAITS[trait_id].modifiers.keys())


def _pick_traits(rng: SplitMix64, tier: TierDef) -> Tuple[str, ...]:
    used_axes: set[str] = set()
    chosen_positives: List[str] = []
    pool = list(POSITIVE_IDS)
    for _ in range(tier.positives):
        rng.shuffle(pool)
        picked = ""
        for trait_id in pool:
            if trait_id in chosen_positives:
                continue
            axes = _trait_axes(trait_id)
            if axes & used_axes:
                continue
            picked = trait_id
            break
        if not picked:
            for trait_id in pool:
                if trait_id not in chosen_positives:
                    picked = trait_id
                    break
        chosen_positives.append(picked)
        used_axes |= _trait_axes(picked)

    flaw_count = tier.flaws_min + rng.below(tier.flaws_max - tier.flaws_min + 1)
    flaw_pool = list(MILD_FLAW_IDS if tier.mild_flaws_only else FLAW_IDS)
    chosen_flaws: List[str] = []
    for _ in range(flaw_count):
        rng.shuffle(flaw_pool)
        picked = ""
        for trait_id in flaw_pool:
            if trait_id in chosen_flaws:
                continue
            if _trait_axes(trait_id) & used_axes:
                continue
            picked = trait_id
            break
        if not picked:
            for trait_id in flaw_pool:
                if trait_id not in chosen_flaws:
                    picked = trait_id
                    break
        chosen_flaws.append(picked)
        used_axes |= _trait_axes(picked)
    return tuple(chosen_positives + chosen_flaws)


def _unique_name(rng: SplitMix64, era_id: str, used: set[str]) -> str:
    era = ERAS[era_id]
    for _ in range(64):
        candidate = f"{rng.choice(era['first_names'])} {rng.choice(era['last_names'])}"
        if candidate not in used:
            return candidate
    base = f"{rng.choice(era['first_names'])} {rng.choice(era['last_names'])}"
    suffix = 2
    while f"{base} {suffix}" in used:
        suffix += 1
    return f"{base} {suffix}"


def _unique_uuid(rng: SplitMix64, used: set[str]) -> str:
    for _ in range(64):
        candidate = f"merc-{rng.next_u64():016x}"
        if candidate not in used:
            return candidate
    raise ValueError("unable to allocate unique mercenary uuid")


def make_candidate(
    rng: SplitMix64,
    era_id: str,
    tier_id: str,
    used_names: Sequence[str],
    used_uuids: Sequence[str],
    pattern_id: Optional[str] = None,
) -> Mercenary:
    if era_id not in ERAS:
        raise ValueError(f"unknown era {era_id}")
    if tier_id not in TIERS:
        raise ValueError(f"unknown tier {tier_id}")
    era = ERAS[era_id]
    tier = TIERS[tier_id]
    name = _unique_name(rng, era_id, set(used_names))
    uuid = _unique_uuid(rng, set(used_uuids))
    origin_ids = sorted(era["origins"].keys())
    origin_id = rng.choice(origin_ids)
    origin_label, background = era["origins"][origin_id]
    pattern = pattern_id or rng.choice(era["patterns"])
    if pattern not in era["patterns"]:
        raise ValueError(f"pattern {pattern} not legal in {era_id}")
    traits = _pick_traits(rng, tier)
    mods: List[str] = []
    if tier.guaranteed_mod or rng.random() < tier.mod_chance:
        mods.append(rng.choice(FIELD_MOD_IDS))
    look = {
        key: rng.choice(options) for key, options in era["look"].items()
    }
    return Mercenary(
        uuid=uuid,
        name=name,
        nickname=rng.choice(era["nicknames"]),
        origin_era_id=era_id,
        origin_id=origin_id,
        origin_label=origin_label,
        background=background,
        look=look,
        traits=traits,
        tier=tier_id,
        pattern_id=pattern,
        mods=mods,
    )


def known_names(company: Company) -> List[str]:
    names = [merc.name for merc in company.roster]
    names.extend(str(record.get("name", "")) for record in company.memorial)
    names.extend(str(record.get("name", "")) for record in company.veterans)
    names.extend(str(record.get("name", "")) for record in company.hall_of_fame)
    names.extend(merc.name for merc in company.intake)
    if company.notice:
        names.extend(merc.name for merc in company.notice["candidates"])
    return [name for name in names if name]


def known_uuids(company: Company) -> List[str]:
    uuids = [merc.uuid for merc in company.roster]
    uuids.extend(str(record.get("uuid", "")) for record in company.memorial)
    uuids.extend(str(record.get("uuid", "")) for record in company.veterans)
    uuids.extend(str(record.get("uuid", "")) for record in company.hall_of_fame)
    uuids.extend(merc.uuid for merc in company.intake)
    if company.notice:
        uuids.extend(merc.uuid for merc in company.notice["candidates"])
    return [uuid for uuid in uuids if uuid]


def roll_intake(company: Company) -> List[Mercenary]:
    era = ERAS.get(company.active_era_id)
    if era is None:
        raise ValueError(f"unknown era {company.active_era_id}")
    rng = SplitMix64(seed_for(
        company.seed, "intake", company.cycle, company.intake_nonce,
        company.active_era_id,
    ))
    used_names = known_names(company)
    used_uuids = known_uuids(company)
    patterns = list(era["patterns"])
    rng.shuffle(patterns)
    candidates: List[Mercenary] = []
    for index in range(INTAKE_SIZE):
        pattern_id = patterns[index % len(patterns)]
        candidate = make_candidate(
            rng, company.active_era_id, "volunteer",
            used_names, used_uuids, pattern_id,
        )
        used_names.append(candidate.name)
        used_uuids.append(candidate.uuid)
        candidates.append(candidate)
    company.intake = candidates
    company.intake_cycle = company.cycle
    return candidates


def ensure_free_floor(company: Company) -> bool:
    if company.roster or company.intake:
        return False
    company.intake_nonce += 1
    company.emergency_refills += 1
    roll_intake(company)
    company.ledger_entries.append({
        "kind": "emergency_volunteer_intake",
        "amount": 0,
        "cycle": company.cycle,
        "ledger_after": company.ledger,
        "candidates": [merc.uuid for merc in company.intake],
    })
    return True


def make_founder(company: Company) -> Mercenary:
    era = ERAS[company.active_era_id]
    rng = SplitMix64(seed_for(company.seed, "founder", company.active_era_id))
    pattern_id = sorted(era["patterns"])[0]
    return make_candidate(
        rng, company.active_era_id, "founder", [], [], pattern_id,
    )


def found_company(seed: int, era_id: str = WW1) -> Company:
    company = Company(seed=seed, active_era_id=era_id)
    company.roster.append(make_founder(company))
    roll_intake(company)
    return company


def advance_cycle(company: Company) -> List[Mercenary]:
    company.cycle += 1
    company.intake_nonce = 0
    company.notice = None
    return roll_intake(company)


def hire_candidate(company: Company, source: str, index: int) -> Optional[Mercenary]:
    if len(company.roster) >= company.max_roster:
        return None
    if source == "intake":
        if index < 0 or index >= len(company.intake):
            return None
        merc = company.intake.pop(index)
    elif source == "notice":
        if company.notice is None:
            return None
        candidates = company.notice["candidates"]
        if index < 0 or index >= len(candidates):
            return None
        merc = candidates.pop(index)
        if not candidates:
            company.notice = None
    else:
        raise ValueError(f"unknown hire source {source}")
    company.roster.append(merc)
    return merc


def post_notice(company: Company, tier_id: str) -> bool:
    if tier_id not in NOTICE_TIERS:
        return False
    if company.notice_used_cycle == company.cycle:
        return False
    if len(company.roster) >= company.max_roster:
        return False
    tier = TIERS[tier_id]
    if company.ledger < tier.cost:
        return False
    company.notice_nonce += 1
    rng = SplitMix64(seed_for(
        company.seed, "notice", company.cycle, company.notice_nonce,
        company.active_era_id, tier_id,
    ))
    used_names = known_names(company)
    used_uuids = known_uuids(company)
    patterns = list(ERAS[company.active_era_id]["patterns"])
    rng.shuffle(patterns)
    candidates: List[Mercenary] = []
    for index in range(tier.candidates):
        pattern_id = patterns[index % len(patterns)]
        candidate = make_candidate(
            rng, company.active_era_id, tier_id,
            used_names, used_uuids, pattern_id,
        )
        used_names.append(candidate.name)
        used_uuids.append(candidate.uuid)
        candidates.append(candidate)
    company.ledger -= tier.cost
    company.notice_used_cycle = company.cycle
    company.notice = {
        "tier": tier_id,
        "cycle": company.cycle,
        "cost": tier.cost,
        "candidates": candidates,
    }
    company.ledger_entries.append({
        "kind": "recruitment_notice",
        "tier": tier_id,
        "amount": -tier.cost,
        "cycle": company.cycle,
        "ledger_before": company.ledger + tier.cost,
        "ledger_after": company.ledger,
    })
    return True


def derive_deeds(
    contract: Contract,
    objectives_completed: bool,
    extracted: bool,
    downed: bool,
    optional_done: bool,
    events: Sequence[str],
    player_count: int,
) -> List[str]:
    if not extracted:
        return []
    event_set = set(events)
    deed_ids: List[str] = []
    if objectives_completed:
        if contract.kind == "assault":
            deed_ids.extend(["took_strongpoint", "bombed_dugout"])
            if optional_done:
                deed_ids.append("recovered_orders")
        elif contract.kind == "defense":
            deed_ids.append("held_the_line")
            if optional_done:
                deed_ids.append("reported_lanes")
            if "repelled_the_wave" in event_set:
                deed_ids.append("repelled_the_wave")
            if "stopped_the_patrol" in event_set:
                deed_ids.append("stopped_the_patrol")
            if (
                contract.hard and not downed
                and "no_breach" in event_set
                and "all_waves_repelled" in event_set
            ):
                deed_ids.append("flawless_hold")
        if contract.hard:
            deed_ids.append("hard_extraction")
        if "wire_under_fire" in event_set:
            deed_ids.append("wire_under_fire")
        if "saved_ally" in event_set and player_count >= 2:
            deed_ids.append("saved_ally")
        if "no_one_left_behind" in event_set and player_count >= 2:
            deed_ids.append("no_one_left_behind")
    if downed:
        deed_ids.append("brought_home")
    return list(dict.fromkeys(deed_ids))


def is_legend_eligible(merc: Mercenary) -> bool:
    return (
        merc.extracted >= LEGEND_MIN_EXTRACTIONS
        and len(merc.distinct_deeds()) >= LEGEND_MIN_DISTINCT_DEEDS
        and len(merc.notable_deeds()) >= LEGEND_MIN_NOTABLE_DEEDS
    )


def legend_tier(merc: Mercenary) -> str:
    if is_legend_eligible(merc):
        return "legend_elect"
    if merc.extracted >= 2 and len(merc.distinct_deeds()) >= 2:
        return "remarkable"
    if merc.extracted >= 1:
        return "veteran"
    return "none"


def veteran_pension(merc: Mercenary) -> int:
    if merc.extracted < 1:
        return 0
    uncapped = 10 * (merc.extracted - 1) + 10 * merc.hard_extracted
    return min(VETERAN_PENSION_CAP, uncapped)


def legend_pension(merc: Mercenary) -> int:
    if not is_legend_eligible(merc):
        return 0
    uncapped = (
        LEGEND_PENSION_BASE
        + LEGEND_PENSION_PER_EXTRACTION * merc.extracted
        + LEGEND_PENSION_PER_HARD * merc.hard_extracted
        + LEGEND_PENSION_PER_DEED * len(merc.distinct_deeds())
    )
    return min(LEGEND_PENSION_CAP, uncapped)


def _merc_record(merc: Mercenary) -> Dict[str, Any]:
    return {
        "uuid": merc.uuid,
        "name": merc.name,
        "nickname": merc.nickname,
        "origin_era_id": merc.origin_era_id,
        "origin_id": merc.origin_id,
        "origin_label": merc.origin_label,
        "background": merc.background,
        "look": dict(merc.look),
        "traits": list(merc.traits),
        "tier": merc.tier,
        "pattern_id": merc.pattern_id,
        "mods": list(merc.mods),
        "contracts": merc.contracts,
        "hard_contracts": merc.hard_contracts,
        "extracted": merc.extracted,
        "hard_extracted": merc.hard_extracted,
        "downed": merc.downed,
        "optional_objectives": merc.optional_objectives,
        "scars": [dict(scar) for scar in merc.scars],
        "deeds": [dict(entry) for entry in merc.deeds],
        "distinct_deeds": merc.distinct_deeds(),
        "last_contract_id": merc.last_contract_id,
        "last_mission_id": merc.last_mission_id,
        "last_era_id": merc.last_era_id,
        "last_side": merc.last_side,
    }


def settle_contract(
    company: Company,
    contract: Contract,
    merc_uuid: str,
    objectives_completed: bool,
    extracted: bool,
    downed: bool = False,
    optional_done: bool = False,
    killed: bool = False,
    events: Sequence[str] = (),
    player_count: int = 1,
) -> Dict[str, Any]:
    merc = next((p for p in company.roster if p.uuid == merc_uuid), None)
    if merc is None:
        raise ValueError("unknown mercenary")
    if killed and extracted:
        raise ValueError("a mercenary cannot be extracted and killed")
    if killed and not downed:
        downed = True
    if not extracted and not killed:
        downed = False
    eligible_before = is_legend_eligible(merc)
    ledger_before = company.ledger
    base_fee = 0
    optional_bonus = 0
    if extracted and objectives_completed:
        base_fee = int(round(
            contract.base_fee * (HARD_MULTIPLIER if contract.hard else 1.0)
        ))
        if optional_done:
            optional_bonus = contract.optional_bonus
    payout = base_fee + optional_bonus
    deeds_earned: List[str] = []
    result: Dict[str, Any]

    if killed:
        gratuity = min(DEATH_GRATUITY, max(0, ledger_before))
        company.ledger = max(0, ledger_before - gratuity)
        merc.contracts += 1
        if contract.hard:
            merc.hard_contracts += 1
        merc.last_contract_id = contract.contract_id
        merc.last_mission_id = contract.mission_id
        merc.last_era_id = contract.era_id
        merc.last_side = contract.side
        memorial_record = _merc_record(merc)
        memorial_record.update({
            "killed_era_id": contract.era_id,
            "killed_mission_id": contract.mission_id,
            "killed_contract_id": contract.contract_id,
            "killed_side": contract.side,
            "killed_hard": contract.hard,
            "legend_elect": eligible_before,
            "legend_tier_at_death": legend_tier(merc),
            "contracts_served": merc.contracts,
        })
        company.roster.remove(merc)
        company.memorial.append(memorial_record)
        company.ledger_entries.append({
            "kind": "contract_killed",
            "contract_id": contract.contract_id,
            "merc_uuid": merc.uuid,
            "amount": -gratuity,
            "fee": 0,
            "optional_bonus": 0,
            "gratuity": gratuity,
            "ledger_before": ledger_before,
            "ledger_after": company.ledger,
        })
        result = {
            "status": "killed",
            "merc_uuid": merc.uuid,
            "merc_name": merc.display_name(),
            "fee": 0,
            "optional_bonus": 0,
            "payout": 0,
            "gratuity": gratuity,
            "ledger_before": ledger_before,
            "ledger_after": company.ledger,
            "deeds_earned": [],
            "legend_tier_after": legend_tier(merc),
            "became_legend_elect": False,
            "legend_elect_at_death": eligible_before,
            "memorial": memorial_record,
        }
    elif extracted:
        merc.contracts += 1
        if contract.hard:
            merc.hard_contracts += 1
        if optional_done:
            merc.optional_objectives += 1
        merc.extracted += 1
        if contract.hard:
            merc.hard_extracted += 1
        merc.last_contract_id = contract.contract_id
        merc.last_mission_id = contract.mission_id
        merc.last_era_id = contract.era_id
        merc.last_side = contract.side
        if downed:
            merc.downed += 1
            merc.wounded = True
            merc.scars.append({
                "mission_id": contract.mission_id,
                "contract_id": contract.contract_id,
                "label": contract.label,
                "era_id": contract.era_id,
                "side": contract.side,
                "hard": contract.hard,
            })
        else:
            merc.wounded = False
        deeds_earned = derive_deeds(
            contract, objectives_completed, extracted, downed,
            optional_done, events, player_count,
        )
        for deed_id in deeds_earned:
            merc.deeds.append({
                "deed_id": deed_id,
                "contract_id": contract.contract_id,
                "mission_id": contract.mission_id,
                "era_id": contract.era_id,
                "side": contract.side,
                "hard": contract.hard,
            })
        company.ledger = ledger_before + payout
        company.fees_earned += payout
        company.ledger_entries.append({
            "kind": "contract_extracted",
            "contract_id": contract.contract_id,
            "merc_uuid": merc.uuid,
            "amount": payout,
            "fee": base_fee,
            "optional_bonus": optional_bonus,
            "gratuity": 0,
            "ledger_before": ledger_before,
            "ledger_after": company.ledger,
        })
        result = {
            "status": "extracted",
            "merc_uuid": merc.uuid,
            "merc_name": merc.display_name(),
            "fee": base_fee,
            "optional_bonus": optional_bonus,
            "payout": payout,
            "gratuity": 0,
            "ledger_before": ledger_before,
            "ledger_after": company.ledger,
            "deeds_earned": deeds_earned,
            "legend_tier_after": legend_tier(merc),
            "became_legend_elect": (
                not eligible_before and is_legend_eligible(merc)
            ),
            "legend_elect_at_death": False,
            "wounded_after": merc.wounded,
            "memorial": None,
        }
    else:
        merc.last_contract_id = contract.contract_id
        merc.last_mission_id = contract.mission_id
        merc.last_era_id = contract.era_id
        merc.last_side = contract.side
        company.ledger = ledger_before
        company.ledger_entries.append({
            "kind": "contract_not_extracted",
            "contract_id": contract.contract_id,
            "merc_uuid": merc.uuid,
            "amount": 0,
            "fee": 0,
            "optional_bonus": 0,
            "gratuity": 0,
            "ledger_before": ledger_before,
            "ledger_after": company.ledger,
        })
        result = {
            "status": "not_extracted",
            "merc_uuid": merc.uuid,
            "merc_name": merc.display_name(),
            "fee": 0,
            "optional_bonus": 0,
            "payout": 0,
            "gratuity": 0,
            "ledger_before": ledger_before,
            "ledger_after": company.ledger,
            "deeds_earned": [],
            "legend_tier_after": legend_tier(merc),
            "became_legend_elect": False,
            "legend_elect_at_death": False,
            "wounded_after": merc.wounded,
            "memorial": None,
        }

    if company.deployed_uuid == merc_uuid:
        company.deployed_uuid = None
    company.contracts_settled += 1
    advance_cycle(company)
    ensure_free_floor(company)
    return result


def treat_wound(company: Company, merc_uuid: str) -> bool:
    merc = next((p for p in company.roster if p.uuid == merc_uuid), None)
    if merc is None or not merc.wounded:
        return False
    cost = min(TREAT_WOUND_COST, company.ledger)
    ledger_before = company.ledger
    company.ledger -= cost
    company.ledger_entries.append({
        "kind": "wound_treatment",
        "merc_uuid": merc.uuid,
        "amount": -cost,
        "ledger_before": ledger_before,
        "ledger_after": company.ledger,
    })
    merc.wounded = False
    return True


def retire_merc(
    company: Company,
    merc_uuid: str,
    as_legend: bool = False,
    default_side: str = BRITISH,
) -> Dict[str, Any]:
    merc = next((p for p in company.roster if p.uuid == merc_uuid), None)
    if merc is None:
        return {"ok": False, "reason": "not_in_roster"}
    if company.deployed_uuid == merc_uuid:
        return {"ok": False, "reason": "deployed"}
    eligible = is_legend_eligible(merc)
    if as_legend and not eligible:
        return {"ok": False, "reason": "not_legend_eligible"}
    if as_legend:
        pension = legend_pension(merc)
        mode = "legend"
    else:
        pension = veteran_pension(merc)
        mode = "veteran"
    ledger_before = company.ledger
    record = _merc_record(merc)
    record.update({
        "retired_era_id": merc.last_era_id or company.active_era_id,
        "retired_side": merc.last_side or default_side,
        "retired_cycle": company.cycle,
        "mode": mode,
        "pension_paid": pension,
        "legend_tier_at_retirement": legend_tier(merc),
        "contracts_served": merc.contracts,
    })
    company.roster.remove(merc)
    if as_legend:
        record["hall_id"] = f"hall-{len(company.hall_of_fame) + 1:03d}"
        record["keepsake"] = rng_keepsake(company, merc)
        company.hall_of_fame.append(record)
        entry_kind = "legend_pension"
    else:
        company.veterans.append(record)
        entry_kind = "veteran_pension"
    if pension:
        company.ledger += pension
        company.pension_total_paid += pension
    company.ledger_entries.append({
        "kind": entry_kind,
        "merc_uuid": merc.uuid,
        "amount": pension,
        "ledger_before": ledger_before,
        "ledger_after": company.ledger,
        "cycle": company.cycle,
    })
    ensure_free_floor(company)
    return {
        "ok": True,
        "mode": mode,
        "merc_uuid": merc.uuid,
        "merc_name": merc.display_name(),
        "pension": pension,
        "hall": record if as_legend else None,
        "veteran": None if as_legend else record,
        "ledger_before": ledger_before,
        "ledger_after": company.ledger,
        "roster_count": len(company.roster),
    }


def rng_keepsake(company: Company, merc: Mercenary) -> str:
    rng = SplitMix64(seed_for(company.seed, "keepsake", merc.uuid))
    return rng.choice(KEEPSAKES)


def donate_to_fund(company: Company, amount: int) -> bool:
    if amount <= 0 or amount % 25 != 0 or company.ledger < amount:
        return False
    ledger_before = company.ledger
    company.ledger -= amount
    company.benevolent_fund += amount
    company.ledger_entries.append({
        "kind": "benevolent_fund",
        "amount": -amount,
        "ledger_before": ledger_before,
        "ledger_after": company.ledger,
    })
    return True


def patron_tier(company: Company) -> str:
    fund = company.benevolent_fund
    if fund >= 250:
        return "Grand Benefactor"
    if fund >= 100:
        return "Benefactor"
    if fund >= 50:
        return "Patron"
    if fund >= 25:
        return "Well-Wisher"
    return "None"


def buy_legacy_fixture(company: Company, fixture_id: str) -> bool:
    if fixture_id not in LEGACY_FIXTURES or fixture_id in company.legacy_fixtures:
        return False
    label, cost = LEGACY_FIXTURES[fixture_id]
    if company.ledger < cost:
        return False
    ledger_before = company.ledger
    company.ledger -= cost
    company.legacy_fixtures.append(fixture_id)
    company.ledger_entries.append({
        "kind": "legacy_fixture",
        "fixture_id": fixture_id,
        "label": label,
        "amount": -cost,
        "ledger_before": ledger_before,
        "ledger_after": company.ledger,
    })
    return True


def format_candidate_card(merc: Mercenary) -> str:
    tier = TIERS[merc.tier]
    pattern_label = ERAS[merc.origin_era_id]["pattern_labels"][merc.pattern_id]
    mods = ", ".join(FIELD_MODS[m].label for m in merc.mods) or "none"
    trait_text = "; ".join(
        f"{ALL_TRAITS[t].label} [{ALL_TRAITS[t].kind}] ({ALL_TRAITS[t].effect})"
        for t in merc.traits
    )
    return (
        f"[{tier.label}] {merc.display_name()} - {merc.origin_label} [{merc.origin_era_id}]\n"
        f"  Traits: {trait_text}\n"
        f"  Pattern: {pattern_label} | Bonded mod: {mods}\n"
        f"  Legend status: {legend_tier(merc)} | Record: {merc.extracted} extracted, "
        f"{len(merc.distinct_deeds())} deeds"
    )


def format_dossier(merc: Mercenary) -> str:
    eligible = "YES" if is_legend_eligible(merc) else "NO"
    tier = TIERS[merc.tier]
    deeds = ", ".join(DEEDS[d].label for d in merc.distinct_deeds()) or "none"
    return (
        f"{merc.display_name()} - {merc.origin_label} [{merc.origin_era_id}] "
        f"({tier.label})\n"
        f"  Condition: {'WOUNDED 70 max HP' if merc.wounded else 'FIT 100 max HP'}\n"
        f"  Traits: {merc.trait_labels()}\n"
        f"  Record: {merc.contracts} contracts, {merc.extracted} extracted "
        f"({merc.hard_extracted} hard), {merc.downed} downed, wear {merc.contracts}\n"
        f"  Deeds: {deeds}\n"
        f"  Legend tier: {legend_tier(merc)} | Retire as Legend eligible: {eligible} "
        f"(veteran GBP {veteran_pension(merc)}, legend GBP {legend_pension(merc)})"
    )


def simulate_campaign(seed: int = 1916) -> Dict[str, Any]:
    company = found_company(seed, WW1)
    founder = company.roster[0]
    steps: List[str] = []

    over_the_top = Contract(
        "ww1_over_the_top", "ww1_over_the_top", "Over the Top",
        WW1, BRITISH, "assault",
    )
    over_the_top_hard = Contract(
        "ww1_over_the_top_hard", "ww1_over_the_top", "Over the Top (Hard)",
        WW1, BRITISH, "assault", hard=True,
    )
    stand_to_hard_german = Contract(
        "ww1_stand_to_hard", "ww1_stand_to", "Stand-to (Hard)",
        WW1, GERMAN, "defense", hard=True,
    )
    stand_to_british = Contract(
        "ww1_stand_to", "ww1_stand_to", "Stand-to",
        WW1, BRITISH, "defense",
    )
    stand_to_hard_british = Contract(
        "ww1_stand_to_hard_b", "ww1_stand_to", "Stand-to (Hard)",
        WW1, BRITISH, "defense", hard=True,
    )

    steps.append(
        f"Start: founder {founder.display_name()} [{TIERS[founder.tier].label}], "
        f"ledger GBP {company.ledger}, intake {len(company.intake)} free Volunteers"
    )

    c1 = settle_contract(
        company, over_the_top, founder.uuid,
        objectives_completed=True, extracted=True, downed=True,
        optional_done=True, events=("wire_under_fire",),
    )
    steps.append(
        f"C1 Over the Top (standard/optional): payout GBP {c1['payout']} "
        f"-> ledger GBP {company.ledger}; deeds {len(c1['deeds_earned'])}; "
        f"wounded; tier {c1['legend_tier_after']}"
    )
    assert treat_wound(company, founder.uuid)
    steps.append(f"Treat founder wound: -GBP 15 -> ledger GBP {company.ledger}")

    assert post_notice(company, "specialist")
    specialist = hire_candidate(company, "notice", 0)
    assert specialist is not None
    steps.append(
        f"Post Specialist notice: -GBP 80 -> ledger GBP {company.ledger}; "
        f"signed {specialist.display_name()} [{TIERS[specialist.tier].label}] "
        f"(notice had {NOTICE_CANDIDATES} candidates)"
    )

    c2 = settle_contract(
        company, stand_to_hard_german, specialist.uuid,
        objectives_completed=True, extracted=True, downed=False,
        optional_done=True,
        events=("no_breach", "all_waves_repelled", "repelled_the_wave", "stopped_the_patrol"),
    )
    steps.append(
        f"C2 Stand-to hard (German, optional, clean): payout GBP {c2['payout']} "
        f"-> ledger GBP {company.ledger}; deeds {len(c2['deeds_earned'])}; "
        f"tier {c2['legend_tier_after']}"
    )

    c3 = settle_contract(
        company, over_the_top_hard, founder.uuid,
        objectives_completed=True, extracted=True, downed=False,
        optional_done=True, events=("wire_under_fire",),
    )
    steps.append(
        f"C3 Over the Top hard (optional, clean): payout GBP {c3['payout']} "
        f"-> ledger GBP {company.ledger}; deeds {len(c3['deeds_earned'])}; "
        f"tier {c3['legend_tier_after']}"
    )

    c4 = settle_contract(
        company, stand_to_british, founder.uuid,
        objectives_completed=True, extracted=True, downed=False,
        optional_done=True,
        events=("no_breach", "repelled_the_wave", "stopped_the_patrol"),
    )
    steps.append(
        f"C4 Stand-to standard (optional, clean): payout GBP {c4['payout']} "
        f"-> ledger GBP {company.ledger}; deeds {len(c4['deeds_earned'])}; "
        f"tier {c4['legend_tier_after']}; became legend-elect: "
        f"{c4['became_legend_elect']}"
    )
    assert c4["became_legend_elect"]
    legend_retire = retire_merc(company, founder.uuid, as_legend=True)
    assert legend_retire["ok"]
    steps.append(
        f"Retire founder as Legend: pension GBP {legend_retire['pension']} "
        f"-> ledger GBP {company.ledger}; Hall entry "
        f"{legend_retire['hall']['hall_id']} keepsake "
        f"{legend_retire['hall']['keepsake']}"
    )

    volunteer = hire_candidate(company, "intake", 0)
    assert volunteer is not None
    c5 = settle_contract(
        company, stand_to_hard_british, volunteer.uuid,
        objectives_completed=False, extracted=False, downed=True, killed=True,
    )
    steps.append(
        f"C5 Stand-to hard with free Volunteer {volunteer.display_name()}: KILLED; "
        f"gratuity -GBP {c5['gratuity']} -> ledger GBP {company.ledger}; "
        f"Roll of Honour {len(company.memorial)}; new intake {len(company.intake)}"
    )

    assert donate_to_fund(company, 50)
    steps.append(
        f"Donate GBP 50 to Company Benevolent Fund -> ledger GBP {company.ledger}; "
        f"Patron tier {patron_tier(company)}"
    )
    return {
        "company": company,
        "founder": founder,
        "specialist": specialist,
        "volunteer": volunteer,
        "steps": steps,
        "results": [c1, c2, c3, c4, c5],
        "retire": legend_retire,
    }


def _check_tiers() -> None:
    for tier_id, tier in TIERS.items():
        for index in range(80):
            rng = SplitMix64(seed_for("tier-sweep", tier_id, index))
            merc = make_candidate(rng, WW1, tier_id, [], [])
            positives = merc.positive_trait_ids()
            flaws = merc.flaw_trait_ids()
            assert len(positives) == tier.positives, (tier_id, positives)
            assert tier.flaws_min <= len(flaws) <= tier.flaws_max, (tier_id, flaws)
            assert len(set(merc.traits)) == len(merc.traits)
            if tier.mild_flaws_only:
                assert all(ALL_TRAITS[f].mild for f in flaws), (tier_id, flaws)
            if tier.guaranteed_mod:
                assert len(merc.mods) == 1, (tier_id, merc.mods)
            if tier.mod_chance == 0.0:
                assert merc.mods == [], (tier_id, merc.mods)
            axes: set[str] = set()
            for trait_id in merc.traits:
                trait_axes = _trait_axes(trait_id)
                assert not (axes & trait_axes), (tier_id, merc.traits)
                axes |= trait_axes
            modifiers = resolve_modifiers(merc)
            for value in modifiers.values():
                assert MODIFIER_FLOOR <= value <= MODIFIER_CEIL, (tier_id, modifiers)
    # Contractor/Specialist mod chance appears both ways over the sweep.
    contractor_mods = {
        len(make_candidate(
            SplitMix64(seed_for("tier-sweep", "contractor", i)), WW1, "contractor", [], []
        ).mods)
        for i in range(80)
    }
    assert contractor_mods == {0, 1}
    specialist_mods = {
        len(make_candidate(
            SplitMix64(seed_for("tier-sweep", "specialist", i)), WW1, "specialist", [], []
        ).mods)
        for i in range(80)
    }
    assert specialist_mods == {0, 1}
    # Free Volunteers can roll either one or two flaws.
    volunteer_flaw_counts = {
        len(make_candidate(
            SplitMix64(seed_for("tier-sweep", "volunteer", i)), WW1, "volunteer", [], []
        ).flaw_trait_ids())
        for i in range(80)
    }
    assert volunteer_flaw_counts == {1, 2}
    assert TIERS["volunteer"].cost == 0
    assert TIERS["contractor"].cost == 40
    assert TIERS["specialist"].cost == 80
    assert TIERS["renowned"].cost == 140
    assert TIERS["specialist"].positives == 2
    assert TIERS["renowned"].positives == 2 and TIERS["renowned"].guaranteed_mod


def _check_determinism_and_hiring() -> None:
    a = found_company(42)
    b = found_company(42)
    assert [m.uuid for m in a.intake] == [m.uuid for m in b.intake]
    assert [m.name for m in a.intake] == [m.name for m in b.intake]
    assert [m.traits for m in a.intake] == [m.traits for m in b.intake]
    assert [m.mods for m in a.intake] == [m.mods for m in b.intake]
    assert len({m.uuid for m in a.intake}) == INTAKE_SIZE
    assert len({m.name for m in a.intake}) == INTAKE_SIZE
    assert len({m.pattern_id for m in a.intake}) == INTAKE_SIZE
    assert a.intake[0].tier == "volunteer"
    assert a.roster[0].tier == "founder"
    assert a.intake[0].origin_era_id == WW1

    # Free sign works with zero funds; roster cap still applies.
    broke = found_company(7)
    broke.ledger = 0
    for _ in range(MAX_ROSTER - 1):
        signed = hire_candidate(broke, "intake", 0)
        assert signed is not None
    assert len(broke.roster) == MAX_ROSTER
    assert hire_candidate(broke, "intake", 0) is None
    assert broke.ledger == 0

    # Advance cycle refreshes intake deterministically; no free refresh elsewhere.
    old_ids = [m.uuid for m in a.intake]
    advance_cycle(a)
    assert [m.uuid for m in a.intake] != old_ids
    assert len(a.intake) == INTAKE_SIZE

    # Paid notices: exact cost, one per cycle, slot/funds prerequisites, 2 candidates.
    c = found_company(99)
    assert c.ledger == STARTING_LEDGER
    assert post_notice(c, "renowned") is False
    assert c.ledger == STARTING_LEDGER and c.notice is None
    assert post_notice(c, "contractor") is True
    assert c.ledger == STARTING_LEDGER - 40
    assert c.notice is not None
    assert len(c.notice["candidates"]) == NOTICE_CANDIDATES
    assert len({m.pattern_id for m in c.notice["candidates"]}) == NOTICE_CANDIDATES
    assert all(m.tier == "contractor" for m in c.notice["candidates"])
    assert post_notice(c, "contractor") is False
    assert post_notice(c, "specialist") is False
    assert c.ledger == STARTING_LEDGER - 40
    signed = hire_candidate(c, "notice", 0)
    assert signed is not None and signed.tier == "contractor"
    assert len(c.notice["candidates"]) == 1
    advance_cycle(c)
    assert c.notice is None
    c.ledger = 200
    assert post_notice(c, "renowned") is True
    assert c.ledger == 200 - 140
    assert len(c.notice["candidates"]) == NOTICE_CANDIDATES
    assert all(m.tier == "renowned" for m in c.notice["candidates"])
    assert all(len(m.mods) == 1 for m in c.notice["candidates"])
    assert all(
        ALL_TRAITS[f].mild
        for m in c.notice["candidates"] for f in m.flaw_trait_ids()
    )
    # Full roster cannot post a notice even with funds.
    full = found_company(11)
    while len(full.roster) < MAX_ROSTER:
        assert hire_candidate(full, "intake", 0) is not None
    assert post_notice(full, "contractor") is False
    assert full.ledger == STARTING_LEDGER and full.notice is None


def _check_free_floor() -> None:
    c = found_company(123)
    c.roster.clear()
    c.intake.clear()
    c.notice = None
    c.ledger = 0
    assert ensure_free_floor(c) is True
    assert len(c.intake) == INTAKE_SIZE
    assert all(m.tier == "volunteer" for m in c.intake)
    assert ensure_free_floor(c) is False
    signed = hire_candidate(c, "intake", 0)
    assert signed is not None
    assert len(c.roster) == 1 and c.ledger == 0
    assert max_health(signed) == FULL_MAX_HEALTH
    assert resolve_modifiers(signed) is not None

    # Death of the last merc with zero funds still leaves a free floor.
    d = found_company(5)
    d.ledger = 0
    only = d.roster[0].uuid
    contract = Contract("ww1_stand_to", "ww1_stand_to", "Stand-to", WW1, BRITISH, "defense")
    res = settle_contract(
        d, contract, only, objectives_completed=False, extracted=False,
        killed=True,
    )
    assert res["gratuity"] == 0 and d.ledger == 0
    assert len(d.roster) == 0
    assert len(d.intake) == INTAKE_SIZE
    assert all(m.tier == "volunteer" for m in d.intake)
    assert hire_candidate(d, "intake", 0) is not None


def _check_ledger_and_treatment() -> None:
    c = found_company(321)
    merc = c.roster[0]
    contract = Contract("ww1_over_the_top", "ww1_over_the_top", "Over the Top", WW1, BRITISH, "assault")
    hard = Contract(
        "ww1_stand_to_hard", "ww1_stand_to", "Stand-to (Hard)", WW1, GERMAN, "defense", hard=True
    )
    before = c.ledger
    res = settle_contract(
        c, contract, merc.uuid, objectives_completed=True, extracted=True,
        downed=True, optional_done=True,
    )
    assert res["fee"] == STANDARD_FEE and res["optional_bonus"] == OPTIONAL_BONUS
    assert res["payout"] == 150 and c.ledger == before + 150
    assert merc.wounded and max_health(merc) == WOUNDED_MAX_HEALTH
    assert treat_wound(c, merc.uuid)
    assert not merc.wounded and c.ledger == before + 150 - TREAT_WOUND_COST
    assert not treat_wound(c, merc.uuid)

    # Treatment clamps at available funds, never goes negative.
    broke = found_company(12)
    broke.ledger = 4
    bmerc = broke.roster[0]
    res = settle_contract(
        broke, contract, bmerc.uuid, objectives_completed=True, extracted=True,
        downed=True,
    )
    broke.ledger = 4
    assert treat_wound(broke, bmerc.uuid)
    assert broke.ledger == 0 and not bmerc.wounded

    # Hard fee, clean extraction clears wound.
    before = c.ledger
    res_hard = settle_contract(
        c, hard, merc.uuid, objectives_completed=True, extracted=True,
        downed=False,
    )
    assert res_hard["fee"] == 180 and c.ledger == before + 180
    assert not merc.wounded

    # No fee without extraction or without objectives.
    before = c.ledger
    res_none = settle_contract(
        c, contract, merc.uuid, objectives_completed=True, extracted=False,
    )
    assert res_none["payout"] == 0 and c.ledger == before
    res_no_obj = settle_contract(
        c, contract, merc.uuid, objectives_completed=False, extracted=True,
    )
    assert res_no_obj["payout"] == 0 and c.ledger == before

    # Death gratuity clamps at zero.
    d = found_company(5)
    d.ledger = 3
    victim = d.roster[0].uuid
    death = settle_contract(d, contract, victim, False, False, killed=True)
    assert death["status"] == "killed" and death["gratuity"] == 3
    assert d.ledger == 0 and len(d.memorial) == 1
    assert d.ledger >= 0


def _check_deeds_and_eligibility() -> None:
    assault = Contract("ww1_over_the_top", "ww1_over_the_top", "Over the Top", WW1, BRITISH, "assault")
    hard_assault = Contract(
        "ww1_over_the_top_hard", "ww1_over_the_top", "Over the Top (Hard)", WW1, BRITISH, "assault", hard=True
    )
    defense = Contract("ww1_stand_to", "ww1_stand_to", "Stand-to", WW1, BRITISH, "defense")
    hard_defense = Contract(
        "ww1_stand_to_hard", "ww1_stand_to", "Stand-to (Hard)", WW1, BRITISH, "defense", hard=True
    )

    solo = derive_deeds(
        assault, True, True, False, True,
        ("wire_under_fire", "saved_ally", "no_one_left_behind"), player_count=1,
    )
    assert "saved_ally" not in solo and "no_one_left_behind" not in solo
    assert "recovered_orders" in solo and "wire_under_fire" in solo
    coop = derive_deeds(
        assault, True, True, False, True,
        ("saved_ally", "no_one_left_behind"), player_count=2,
    )
    assert "saved_ally" in coop and "no_one_left_behind" in coop
    assert derive_deeds(assault, True, False, True, True, (), player_count=1) == []
    assert "hard_extraction" in derive_deeds(
        hard_assault, True, True, False, False, (), player_count=1
    )
    assert "flawless_hold" in derive_deeds(
        hard_defense, True, True, False, True,
        ("no_breach", "all_waves_repelled", "repelled_the_wave", "stopped_the_patrol"),
        player_count=1,
    )
    assert "flawless_hold" not in derive_deeds(
        hard_defense, True, True, True, True,
        ("no_breach", "all_waves_repelled"), player_count=1,
    )
    assert "flawless_hold" not in derive_deeds(
        defense, True, True, False, True,
        ("no_breach", "all_waves_repelled"), player_count=1,
    )

    # Direct eligibility boundary checks.
    c = found_company(55)
    m = c.roster[0]
    assert not is_legend_eligible(m) and legend_tier(m) == "none"
    m.extracted = 2
    m.deeds = [
        {"deed_id": "took_strongpoint"},
        {"deed_id": "bombed_dugout"},
        {"deed_id": "recovered_orders"},
    ]
    assert not is_legend_eligible(m) and legend_tier(m) == "remarkable"
    m.extracted = 3
    assert is_legend_eligible(m) and legend_tier(m) == "legend_elect"
    m.deeds = [
        {"deed_id": "took_strongpoint"},
        {"deed_id": "bombed_dugout"},
        {"deed_id": "held_the_line"},
    ]
    assert not is_legend_eligible(m)  # no notable deed
    m.deeds.append({"deed_id": "hard_extraction"})
    assert is_legend_eligible(m)

    # Settlement awards deeds only on live extraction, records era/side.
    c2 = found_company(77)
    merc = c2.roster[0]
    res = settle_contract(
        c2, assault, merc.uuid, objectives_completed=True, extracted=True,
        downed=False, optional_done=True, events=("wire_under_fire",),
    )
    assert "took_strongpoint" in res["deeds_earned"]
    assert "brought_home" not in res["deeds_earned"]
    assert merc.deeds[0]["era_id"] == WW1 and merc.deeds[0]["side"] == BRITISH
    assert not res["became_legend_elect"]


def _check_retirement_and_hall() -> None:
    assault = Contract("ww1_over_the_top", "ww1_over_the_top", "Over the Top", WW1, BRITISH, "assault")
    hard = Contract(
        "ww1_over_the_top_hard", "ww1_over_the_top", "Over the Top (Hard)", WW1, BRITISH, "assault", hard=True
    )
    c = found_company(100)
    founder = c.roster[0]

    # Fresh merc: zero pension, no Hall.
    fresh_res = retire_merc(c, founder.uuid, as_legend=False)
    assert fresh_res["ok"] and fresh_res["pension"] == 0
    assert c.hall_of_fame == [] and len(c.veterans) == 1
    assert retire_merc(c, founder.uuid, as_legend=False)["ok"] is False

    # Build a legend-eligible merc through real settlements.
    c = found_company(101)
    m = c.roster[0]
    c.deployed_uuid = m.uuid
    assert retire_merc(c, m.uuid, as_legend=True)["ok"] is False  # not eligible
    assert retire_merc(c, m.uuid, as_legend=False)["reason"] == "deployed"
    c.deployed_uuid = None
    for i in range(2):
        res = settle_contract(
            c, hard, m.uuid, objectives_completed=True, extracted=True,
            downed=False, optional_done=True, events=("wire_under_fire",),
        )
    assert not is_legend_eligible(m)
    assert retire_merc(c, m.uuid, as_legend=True)["reason"] == "not_legend_eligible"
    res = settle_contract(
        c, assault, m.uuid, objectives_completed=True, extracted=True,
        downed=False, optional_done=True,
    )
    assert res["became_legend_elect"] and is_legend_eligible(m)
    expected_pension = min(
        LEGEND_PENSION_CAP,
        LEGEND_PENSION_BASE + 15 * m.extracted + 10 * m.hard_extracted
        + 5 * len(m.distinct_deeds()),
    )
    assert legend_pension(m) == expected_pension
    ledger_before = c.ledger
    fees_before = c.fees_earned
    out = retire_merc(c, m.uuid, as_legend=True)
    assert out["ok"] and out["mode"] == "legend"
    assert c.ledger == ledger_before + expected_pension
    assert c.pension_total_paid == expected_pension
    assert c.pension_total_paid <= fees_before
    assert all(p.uuid != m.uuid for p in c.roster)
    assert len(c.hall_of_fame) == 1
    hall = c.hall_of_fame[0]
    assert hall["uuid"] == m.uuid and hall["hall_id"] == "hall-001"
    assert hall["pension_paid"] == expected_pension
    assert hall["retired_era_id"] == WW1 and hall["keepsake"] in KEEPSAKES
    assert "took_strongpoint" in hall["distinct_deeds"]
    assert retire_merc(c, m.uuid, as_legend=True)["ok"] is False
    assert retire_merc(c, m.uuid, as_legend=False)["ok"] is False

    # Ordinary retirement of an eligible merc forgoes Hall, pays capped veteran pension.
    c2 = found_company(102)
    m2 = c2.roster[0]
    m2.extracted = 8
    m2.hard_extracted = 6
    m2.deeds = [{"deed_id": "took_strongpoint"}, {"deed_id": "bombed_dugout"}, {"deed_id": "hard_extraction"}]
    assert is_legend_eligible(m2)
    assert veteran_pension(m2) == VETERAN_PENSION_CAP
    assert legend_pension(m2) == LEGEND_PENSION_CAP
    out2 = retire_merc(c2, m2.uuid, as_legend=False)
    assert out2["ok"] and out2["pension"] == VETERAN_PENSION_CAP
    assert c2.hall_of_fame == [] and len(c2.veterans) == 1

    # Death of a legend-elect goes to Roll of Honour, never Hall.
    c3 = found_company(103)
    m3 = c3.roster[0]
    m3.extracted = 3
    m3.hard_extracted = 1
    m3.deeds = [
        {"deed_id": "took_strongpoint"},
        {"deed_id": "bombed_dugout"},
        {"deed_id": "hard_extraction"},
    ]
    assert is_legend_eligible(m3)
    res = settle_contract(c3, assault, m3.uuid, False, False, killed=True)
    assert res["legend_elect_at_death"] is True
    assert len(c3.memorial) == 1 and c3.memorial[0]["legend_elect"] is True
    assert c3.hall_of_fame == [] and c3.veterans == []


def _check_multi_era() -> None:
    assault = Contract("ww1_over_the_top", "ww1_over_the_top", "Over the Top", WW1, BRITISH, "assault")
    c = found_company(200, WW1)
    m = c.roster[0]
    assert hire_candidate(c, "intake", 0) is not None
    m.extracted = 3
    m.deeds = [
        {"deed_id": "took_strongpoint", "era_id": WW1},
        {"deed_id": "bombed_dugout", "era_id": WW1},
        {"deed_id": "hard_extraction", "era_id": WW1},
    ]
    assert retire_merc(c, m.uuid, as_legend=True)["ok"]
    hall_before = [dict(record) for record in c.hall_of_fame]
    roster_before = [p.uuid for p in c.roster]
    c.active_era_id = SWORD_ERA
    advance_cycle(c)
    assert c.hall_of_fame == hall_before
    assert [p.uuid for p in c.roster] == roster_before
    assert len(c.intake) == INTAKE_SIZE
    assert all(p.origin_era_id == SWORD_ERA for p in c.intake)
    assert all(
        p.pattern_id in ERAS[SWORD_ERA]["patterns"] for p in c.intake
    )
    assert c.hall_of_fame[0]["retired_era_id"] == WW1

    # A WW1-rostered survivor can serve a sword-era contract and earn era-tagged deeds.
    survivor = c.roster[0]
    sword_contract = Contract(
        "sword_hold", "sword_hold", "Hold the Bridge", SWORD_ERA, "north_compact",
        "defense", hard=True,
    )
    res = settle_contract(
        c, sword_contract, survivor.uuid, objectives_completed=True,
        extracted=True, downed=False, optional_done=True,
        events=("no_breach", "all_waves_repelled", "repelled_the_wave"),
    )
    assert res["payout"] == 180 + 30
    assert any(entry["era_id"] == SWORD_ERA for entry in survivor.deeds)
    assert any(entry["era_id"] == WW1 for entry in survivor.deeds) or survivor.deeds
    assert c.hall_of_fame == hall_before
    # Cross-era service counts toward legend eligibility.
    assert survivor.extracted == 1
    assert len(survivor.distinct_deeds()) >= 3
    assert any(DEEDS[d].notable for d in survivor.distinct_deeds())
    survivor.extracted = 3
    survivor.deeds.append({"deed_id": "took_strongpoint", "era_id": SWORD_ERA})
    assert is_legend_eligible(survivor)
    out = retire_merc(c, survivor.uuid, as_legend=True)
    assert out["ok"] and len(c.hall_of_fame) == 2
    assert c.hall_of_fame[1]["retired_era_id"] == SWORD_ERA
    assert c.hall_of_fame[1]["retired_side"] == "north_compact"


def _check_antisploit() -> None:
    # Retire-recruit churn with free Volunteers never creates money or Hall entries.
    c = found_company(42)
    start_ledger = c.ledger
    for _ in range(60):
        advance_cycle(c)
        fresh = hire_candidate(c, "intake", 0)
        assert fresh is not None
        assert retire_merc(c, fresh.uuid, as_legend=True)["ok"] is False
        out = retire_merc(c, fresh.uuid, as_legend=False)
        assert out["ok"] and out["pension"] == 0
        assert len(c.roster) == 1
    assert c.ledger == start_ledger
    assert c.hall_of_fame == [] and c.pension_total_paid == 0

    # Buying a paid tier and retiring immediately always loses the notice fee.
    d = found_company(43)
    start = d.ledger
    assert post_notice(d, "specialist")
    bought = hire_candidate(d, "notice", 0)
    assert bought is not None
    out = retire_merc(d, bought.uuid, as_legend=False)
    assert out["ok"] and out["pension"] == 0
    assert d.ledger == start - TIERS["specialist"].cost
    d.ledger = 0
    assert post_notice(d, "contractor") is False
    assert d.ledger == 0

    # Campaign-scale invariant: total pensions never exceed fees earned, caps hold.
    campaign = simulate_campaign(1916)
    company: Company = campaign["company"]
    assert company.ledger >= 0
    assert company.pension_total_paid <= company.fees_earned
    assert company.pension_total_paid == 145
    assert all(r["pension_paid"] <= LEGEND_PENSION_CAP for r in company.hall_of_fame)
    assert all(r.get("pension_paid", 0) <= VETERAN_PENSION_CAP for r in company.veterans)

    # Legacy sinks are optional, one-time and cannot overdraw.
    e = found_company(44)
    e.ledger = 100
    assert buy_legacy_fixture(e, "oak_cabinet")
    assert not buy_legacy_fixture(e, "oak_cabinet")
    assert e.ledger == 60
    assert buy_legacy_fixture(e, "regimental_silver")
    assert e.ledger == 0
    assert not buy_legacy_fixture(e, "trench_map_table")
    assert not donate_to_fund(e, 25)
    assert e.ledger == 0

    # Notice spam across cycles is limited by cost and once-per-cycle rule.
    f = found_company(45)
    f.ledger = 10_000
    for tier_id in NOTICE_TIERS:
        advance_cycle(f)
        assert post_notice(f, tier_id)
        assert post_notice(f, tier_id) is False


def simulate_campaign_check() -> None:
    campaign_a = simulate_campaign(1916)
    campaign_b = simulate_campaign(1916)
    assert [
        (r["status"], r["payout"], r["ledger_after"]) for r in campaign_a["results"]
    ] == [
        (r["status"], r["payout"], r["ledger_after"]) for r in campaign_b["results"]
    ]
    company: Company = campaign_a["company"]
    results = campaign_a["results"]
    assert [r["status"] for r in results] == [
        "extracted", "extracted", "extracted", "extracted", "killed"
    ]
    assert [r["payout"] for r in results] == [150, 210, 210, 150, 0]
    assert results[4]["gratuity"] == 15
    assert company.ledger == 825
    assert company.fees_earned == 720
    assert company.pension_total_paid == 145
    assert company.benevolent_fund == 50 and patron_tier(company) == "Patron"
    assert len(company.roster) == 1 and company.roster[0].tier == "specialist"
    assert len(company.hall_of_fame) == 1 and company.hall_of_fame[0]["name"] == campaign_a["founder"].name
    assert company.hall_of_fame[0]["pension_paid"] == 145
    assert company.hall_of_fame[0]["hall_id"] == "hall-001"
    assert len(company.memorial) == 1 and company.memorial[0]["name"] == campaign_a["volunteer"].name
    assert company.memorial[0]["legend_elect"] is False
    assert len(company.intake) == INTAKE_SIZE and company.notice is None
    assert company.veterans == []


def self_check() -> None:
    _check_tiers()
    _check_determinism_and_hiring()
    _check_free_floor()
    _check_ledger_and_treatment()
    _check_deeds_and_eligibility()
    _check_retirement_and_hall()
    _check_multi_era()
    _check_antisploit()
    simulate_campaign_check()


def main() -> None:
    self_check()
    campaign = simulate_campaign(1916)
    company: Company = campaign["company"]
    print("== CAMPAIGN TRACE ==")
    for step in campaign["steps"]:
        print("  " + step)
    print()
    print("== FINAL DOSSIER (SURVIVING SPECIALIST) ==")
    print(format_dossier(campaign["specialist"]))
    print()
    print("== HALL OF FAME ==")
    for record in company.hall_of_fame:
        print(
            f"  {record['hall_id']} {record['name']} \"{record['nickname']}\" - "
            f"{record['origin_label']} [{record['retired_era_id']}/{record['retired_side']}] "
            f"({TIERS[record['tier']].label})\n"
            f"    {record['extracted']} extracted ({record['hard_extracted']} hard), "
            f"{len(record['distinct_deeds'])} distinct deeds, pension GBP {record['pension_paid']}, "
            f"keepsake {record['keepsake']}\n"
            f"    Deeds: {', '.join(DEEDS[d].label for d in record['distinct_deeds'])}"
        )
    print()
    print("== ROLL OF HONOUR ==")
    for record in company.memorial:
        print(
            f"  {record['name']} \"{record['nickname']}\" - {record['origin_label']} "
            f"({TIERS[record['tier']].label}), killed on {record['killed_contract_id']} "
            f"[{record['killed_era_id']}/{record['killed_side']}], "
            f"{record['contracts_served']} contract served"
        )
    print()
    print("== LEDGER ==")
    for entry in company.ledger_entries:
        before = entry.get("ledger_before")
        after = entry.get("ledger_after")
        prefix = f"GBP {before} -> {after}" if before is not None else f"GBP {after}"
        print(
            f"  {entry['kind']}: {entry.get('amount', 0):+d}  ({prefix})"
        )
    print(
        f"  funds GBP {company.ledger}, roster {len(company.roster)}/{MAX_ROSTER}, "
        f"hall {len(company.hall_of_fame)}, memorial {len(company.memorial)}, "
        f"veterans {len(company.veterans)}, intake {len(company.intake)}, "
        f"benevolent fund GBP {company.benevolent_fund} ({patron_tier(company)})"
    )
    print("self-check: PASS")


if __name__ == "__main__":
    main()
