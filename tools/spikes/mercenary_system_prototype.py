"""Deterministic prototype for the company/person/kit mercenary redesign.

Spike artifact for docs/spikes/MERCENARY_SYSTEM_CRITIQUE.md. It models the
proposed levels-free, class-free, rarity-free roster: named people with
traits and wounds, kit-defined roles, a shared company locker and ledger,
extraction-gated pay, death gratuity, permanent loss, retirement, a one-draft
cycle and era-scoped kit validation. It is not production game logic and is
not imported by game/src (the shipped game still runs the current
XP/class/rarity rules).

Run directly:
    python tools/spikes/mercenary_system_prototype.py
"""

from __future__ import annotations

import random
from dataclasses import dataclass, field
from typing import Dict, List, Optional, Sequence, Tuple

MAX_ROSTER = 3
DRAFT_SIZE = 3
STARTING_LEDGER = 120
WOUNDED_MAX_HEALTH = 70
FULL_MAX_HEALTH = 100
TREAT_WOUND_COST = 15
DEATH_GRATUITY = 15
STANDARD_FEE = 120
HARD_MULTIPLIER = 1.5
OPTIONAL_BONUS = 30

SLOTS: Tuple[str, ...] = ("primary", "sidearm", "tools", "satchel")


@dataclass(frozen=True)
class KitItem:
    item_id: str
    label: str
    slot: str
    era_id: str
    sides: Tuple[str, ...]
    limited: bool
    verbs: Tuple[str, ...]
    role_label: str
    cost: int = 0


@dataclass(frozen=True)
class Trait:
    trait_id: str
    label: str
    kind: str
    effect: str
    modifiers: Dict[str, float] = field(default_factory=dict)


@dataclass(frozen=True)
class Origin:
    origin_id: str
    label: str
    background: str
    era_id: str = "ww1"


ORIGINS: Dict[str, Origin] = {
    "dublin_stoker": Origin(
        "dublin_stoker",
        "Dublin Stoker",
        "Stoked boilers on merchant ships; fearless in tight spaces and foul weather.",
    ),
    "kent_hop_picker": Origin(
        "kent_hop_picker",
        "Kent Hop Picker",
        "Worked the Kentish harvests before the colours called; patient and used to long days.",
    ),
    "glasgow_dockworker": Origin(
        "glasgow_dockworker",
        "Glasgow Dockworker",
        "Hauled timber and cargo on the Clyde; tough in a brawl and calm under shellfire.",
    ),
    "welsh_collier": Origin(
        "welsh_collier",
        "Welsh Collier",
        "Cut coal in the Valleys; reads dark ground and keeps his head when the earth shakes.",
    ),
    "silesian_foundryman": Origin(
        "silesian_foundryman",
        "Silesian Foundryman",
        "Cast steel in a Silesian works; knows machinery and does not flinch at noise.",
    ),
    "bavarian_forester": Origin(
        "bavarian_forester",
        "Bavarian Forester",
        "Tended alpine woods and hunted deer; quiet on his feet and deadly patient.",
    ),
}

FIRST_NAMES: Tuple[str, ...] = (
    "Ada",
    "Eamon",
    "Greta",
    "Halden",
    "Ingrid",
    "Lucian",
    "Maren",
    "Nolan",
    "Petra",
    "Rurik",
    "Talia",
    "Viktor",
    "Willem",
    "Yorick",
)

LAST_NAMES: Tuple[str, ...] = (
    "Ashby",
    "Bramwell",
    "Carrow",
    "Dunmore",
    "Ellery",
    "Falk",
    "Kessler",
    "Larkin",
    "Mercer",
    "Oakes",
    "Pike",
    "Rourke",
    "Thorne",
    "Wolfe",
)

NICKNAMES: Tuple[str, ...] = (
    "Taffy",
    "Paddy",
    "Nobby",
    "Ginger",
    "Sapper",
    "Padre",
    "Dusty",
    "Snowy",
)

TRAITS: Dict[str, Trait] = {
    "steady_hands": Trait(
        "steady_hands",
        "Steady Hands",
        "positive",
        "Bolt cycle and aim settle 0.9x.",
        {"aim_time": 0.9, "bolt_time": 0.9},
    ),
    "keen_eye": Trait(
        "keen_eye",
        "Keen Eye",
        "positive",
        "Sight spread -15%, spotting range +20%.",
        {"spread": 0.85, "spot_range": 1.2},
    ),
    "wire_wise": Trait(
        "wire_wise",
        "Wire Wise",
        "positive",
        "Wire and obstacles cut in 0.75x time even without cutters.",
        {"wire_time": 0.75},
    ),
    "stretcher_bearer": Trait(
        "stretcher_bearer",
        "Stretcher-Bearer",
        "positive",
        "Can revive without a satchel; revive 25% faster.",
        {"revive_time": 0.75},
    ),
    "keeps_cool": Trait(
        "keeps_cool",
        "Keeps Cool",
        "positive",
        "Suppression buildup 0.75x.",
        {"suppression": 0.75},
    ),
    "quick_step": Trait(
        "quick_step",
        "Quick Step",
        "positive",
        "Sprint speed +8%, stamina cost -10%.",
        {"sprint_speed": 1.08, "stamina_cost": 0.9},
    ),
    "hard_of_hearing": Trait(
        "hard_of_hearing",
        "Hard of Hearing",
        "flaw",
        "Hearing and callout range 0.85x.",
        {"hearing": 0.85},
    ),
    "game_leg": Trait(
        "game_leg",
        "Game Leg",
        "flaw",
        "Sprint speed 0.9x.",
        {"sprint_speed": 0.9},
    ),
    "short_sighted": Trait(
        "short_sighted",
        "Short-Sighted",
        "flaw",
        "Long-range spread +15%.",
        {"spread": 1.15},
    ),
    "green": Trait(
        "green",
        "Green",
        "flaw",
        "Reacting to the first barrage or whistle is 0.15 s slower.",
        {"first_shock": 1.15},
    ),
}

POSITIVE_TRAITS: Tuple[str, ...] = tuple(
    trait_id for trait_id, trait in TRAITS.items() if trait.kind == "positive"
)
FLAW_TRAITS: Tuple[str, ...] = tuple(
    trait_id for trait_id, trait in TRAITS.items() if trait.kind == "flaw"
)

BRITISH = "british_commonwealth"
GERMAN = "german_empire"

KIT_ITEMS: Dict[str, KitItem] = {
    "smle_no1_mk3": KitItem(
        "smle_no1_mk3", "SMLE No.1 MkIII", "primary", "ww1", (BRITISH,), False,
        ("rifle",), "Rifleman",
    ),
    "gewehr_98": KitItem(
        "gewehr_98", "Gewehr 98", "primary", "ww1", (GERMAN,), False,
        ("rifle",), "Rifleman",
    ),
    "smle_scoped": KitItem(
        "smle_scoped", "Scoped SMLE", "primary", "ww1", (BRITISH,), True,
        ("scoped",), "Sniper", 45,
    ),
    "gewehr_scoped": KitItem(
        "gewehr_scoped", "Scoped Gewehr 98", "primary", "ww1", (GERMAN,), True,
        ("scoped",), "Sniper", 45,
    ),
    "lewis_gun": KitItem(
        "lewis_gun", "Lewis Gun", "primary", "ww1", (BRITISH,), True,
        ("lmg",), "Machine Gunner", 90,
    ),
    "mg08_15": KitItem(
        "mg08_15", "MG08/15", "primary", "ww1", (GERMAN,), True,
        ("lmg",), "Machine Gunner", 90,
    ),
    "webley_mk6": KitItem(
        "webley_mk6", "Webley Mk VI", "sidearm", "ww1", (BRITISH,), False,
        ("pistol",), "Rifleman",
    ),
    "luger_p08": KitItem(
        "luger_p08", "Luger P08", "sidearm", "ww1", (GERMAN,), False,
        ("pistol",), "Rifleman",
    ),
    "pattern_1907_bayonet": KitItem(
        "pattern_1907_bayonet", "Pattern 1907 Bayonet", "sidearm", "ww1", (BRITISH,), False,
        ("melee",), "Rifleman",
    ),
    "trench_club": KitItem(
        "trench_club", "Trench Club", "sidearm", "ww1", (GERMAN,), False,
        ("melee",), "Rifleman",
    ),
    "wire_cutters": KitItem(
        "wire_cutters", "Wire Cutters", "tools", "ww1", (BRITISH, GERMAN), True,
        ("wire",), "Bomber", 15,
    ),
    "demolition_satchel": KitItem(
        "demolition_satchel", "Demolition Satchel", "tools", "ww1", (BRITISH, GERMAN), True,
        ("demolition",), "Bomber", 30,
    ),
    "field_telephone": KitItem(
        "field_telephone", "Field Telephone", "tools", "ww1", (BRITISH, GERMAN), True,
        ("signal",), "Signaller", 20,
    ),
    "binoculars": KitItem(
        "binoculars", "Binoculars", "tools", "ww1", (BRITISH, GERMAN), True,
        ("spot",), "Scout", 15,
    ),
    "first_aid_satchel": KitItem(
        "first_aid_satchel", "First Aid Satchel", "satchel", "ww1", (BRITISH, GERMAN), True,
        ("revive",), "Stretcher-bearer", 25,
    ),
    "smoke_bomb": KitItem(
        "smoke_bomb", "Smoke Bombs", "satchel", "ww1", (BRITISH, GERMAN), True,
        ("smoke",), "Bomber", 10,
    ),
}

INITIAL_LOCKER: Dict[str, int] = {
    "first_aid_satchel": 1,
    "wire_cutters": 2,
    "demolition_satchel": 1,
    "field_telephone": 1,
    "binoculars": 1,
    "smoke_bomb": 1,
    "smle_scoped": 1,
    "gewehr_scoped": 1,
    "lewis_gun": 1,
    "mg08_15": 1,
}


@dataclass(frozen=True)
class Contract:
    contract_id: str
    label: str
    era_id: str
    mission_id: str
    side: str
    hard: bool = False
    base_fee: int = STANDARD_FEE
    optional_bonus: int = OPTIONAL_BONUS
    optional_label: str = "optional task"


@dataclass
class Person:
    uuid: str
    name: str
    nickname: str
    origin_id: str
    origin_label: str
    background: str
    origin_era: str
    traits: Tuple[str, ...]
    kit: Dict[str, str] = field(default_factory=dict)
    wounded: bool = False
    contracts: int = 0
    hard_contracts: int = 0
    downed_count: int = 0
    scars: List[str] = field(default_factory=list)
    status: str = "active"

    def display_name(self) -> str:
        return f'{self.name} "{self.nickname}"' if self.nickname else self.name


@dataclass
class Company:
    seed: int
    roster: List[Person] = field(default_factory=list)
    locker: Dict[str, int] = field(default_factory=dict)
    ledger: int = STARTING_LEDGER
    ledger_entries: List[Dict[str, object]] = field(default_factory=list)
    memorial: List[Dict[str, object]] = field(default_factory=list)
    veterans: List[Dict[str, object]] = field(default_factory=list)
    draft: List[Person] = field(default_factory=list)
    draft_cycle: int = 0
    max_roster: int = MAX_ROSTER


def known_names(company: Company) -> List[str]:
    names: List[str] = []
    for person in company.roster:
        names.append(person.name)
    for record in company.memorial + company.veterans:
        names.append(str(record.get("name", "")))
    for candidate in company.draft:
        names.append(candidate.name)
    return [name for name in names if name]


def make_person(
    rng: random.Random,
    used_names: Sequence[str] = (),
    used_uuids: Sequence[str] = (),
    second_trait_positive: bool = False,
) -> Person:
    used = set(used_names)
    used_ids = set(used_uuids)
    name = ""
    for _ in range(24):
        candidate = f"{rng.choice(FIRST_NAMES)} {rng.choice(LAST_NAMES)}"
        if candidate not in used:
            name = candidate
            break
    if name == "":
        name = f"{rng.choice(FIRST_NAMES)} {rng.choice(LAST_NAMES)}"
        suffix = 2
        while f"{name} {suffix}" in used:
            suffix += 1
        name = f"{name} {suffix}"
    uuid = ""
    while uuid == "" or uuid in used_ids:
        uuid = f"merc-{rng.getrandbits(64):016x}"
    origin = ORIGINS[rng.choice(tuple(ORIGINS.keys()))]
    first = rng.choice(POSITIVE_TRAITS)
    if second_trait_positive:
        rest = [trait_id for trait_id in POSITIVE_TRAITS if trait_id != first]
        second = rng.choice(rest)
    else:
        pool = tuple(trait_id for trait_id in TRAITS if trait_id != first)
        second = rng.choice(pool)
    return Person(
        uuid=uuid,
        name=name,
        nickname=rng.choice(NICKNAMES),
        origin_id=origin.origin_id,
        origin_label=origin.label,
        background=origin.background,
        origin_era=origin.era_id,
        traits=(first, second),
    )


def roll_draft(company: Company, count: int = DRAFT_SIZE) -> List[Person]:
    seed = (company.seed * 1000003 + company.draft_cycle * 7919 + 17) & 0x7FFFFFFF
    rng = random.Random(seed)
    used_names = known_names(company)
    used_uuids = [person.uuid for person in company.roster]
    candidates: List[Person] = []
    for _ in range(count):
        candidate = make_person(rng, used_names, used_uuids)
        used_names.append(candidate.name)
        used_uuids.append(candidate.uuid)
        candidates.append(candidate)
    company.draft = candidates
    return candidates


def advance_draft(company: Company) -> List[Person]:
    company.draft_cycle += 1
    return roll_draft(company)


def hire_candidate(company: Company, index: int) -> Optional[Person]:
    if len(company.roster) >= company.max_roster:
        return None
    if index < 0 or index >= len(company.draft):
        return None
    person = company.draft.pop(index)
    company.roster.append(person)
    return person


def equip_item(
    company: Company, person_uuid: str, item_id: str, side: str, era_id: str = "ww1"
) -> bool:
    person = next((p for p in company.roster if p.uuid == person_uuid), None)
    item = KIT_ITEMS.get(item_id)
    if person is None or item is None:
        return False
    if side not in item.sides:
        return False
    if item.era_id != era_id:
        return False
    if item.limited and company.locker.get(item_id, 0) <= 0:
        return False
    previous = person.kit.get(item.slot)
    if previous is not None:
        previous_item = KIT_ITEMS[previous]
        if previous_item.limited:
            company.locker[previous] = company.locker.get(previous, 0) + 1
    if item.limited:
        company.locker[item_id] = company.locker.get(item_id, 0) - 1
    person.kit[item.slot] = item_id
    return True


def return_kit(company: Company, person: Person) -> List[str]:
    returned: List[str] = []
    for item_id in person.kit.values():
        item = KIT_ITEMS[item_id]
        if item.limited:
            company.locker[item_id] = company.locker.get(item_id, 0) + 1
        returned.append(item.label)
    person.kit.clear()
    return returned


def derive_role_labels(person: Person) -> Tuple[str, ...]:
    labels: List[str] = []
    verbs = set()
    for item_id in person.kit.values():
        item = KIT_ITEMS[item_id]
        verbs.update(item.verbs)
        if item.role_label not in labels:
            labels.append(item.role_label)
    traits = set(person.traits)
    if "stretcher_bearer" in traits and "Stretcher-bearer" not in labels:
        labels.append("Stretcher-bearer")
    if "wire_wise" in traits and "wire" in verbs and "Bomber" not in labels:
        labels.append("Bomber")
    if not labels:
        return ("Rifleman",)
    return tuple(labels)


def can_revive(person: Person) -> bool:
    return "first_aid_satchel" in person.kit.values() or "stretcher_bearer" in person.traits


def wire_cut_multiplier(person: Person) -> float:
    if "wire_cutters" in person.kit.values():
        return 0.55
    if "wire_wise" in person.traits:
        return 0.75
    return 1.8


def deployment_max_health(person: Person) -> int:
    return WOUNDED_MAX_HEALTH if person.wounded else FULL_MAX_HEALTH


def treat_wound(company: Company, person_uuid: str) -> bool:
    person = next((p for p in company.roster if p.uuid == person_uuid), None)
    if person is None or not person.wounded:
        return False
    cost = min(TREAT_WOUND_COST, company.ledger)
    company.ledger -= cost
    company.ledger_entries.append({"kind": "wound_treatment", "amount": -cost, "merc": person.uuid})
    person.wounded = False
    return True


def retire_person(company: Company, person_uuid: str) -> bool:
    person = next((p for p in company.roster if p.uuid == person_uuid), None)
    if person is None:
        return False
    returned = return_kit(company, person)
    company.roster.remove(person)
    company.veterans.append(
        {
            "uuid": person.uuid,
            "name": person.name,
            "origin": person.origin_label,
            "contracts": person.contracts,
            "hard_contracts": person.hard_contracts,
            "scars": list(person.scars),
            "kit_returned": returned,
        }
    )
    return True


def settle_contract(
    company: Company,
    contract: Contract,
    person_uuid: str,
    objectives_completed: bool,
    extracted: bool,
    downed: bool,
    optional_done: bool = False,
    killed: bool = False,
) -> Dict[str, object]:
    person = next((p for p in company.roster if p.uuid == person_uuid), None)
    if person is None:
        raise ValueError("unknown mercenary")
    if killed and extracted:
        raise ValueError("a mercenary cannot be both extracted and killed")
    ledger_before = company.ledger
    fee = 0
    if extracted and objectives_completed:
        fee = int(round(contract.base_fee * (HARD_MULTIPLIER if contract.hard else 1.0)))
        if optional_done:
            fee += contract.optional_bonus
    lost_kit: List[str] = []
    returned_kit: List[str] = []
    if killed:
        for item_id in person.kit.values():
            item = KIT_ITEMS[item_id]
            if item.limited:
                lost_kit.append(item.label)
            else:
                returned_kit.append(item.label)
        person.kit.clear()
    else:
        returned_kit = return_kit(company, person)
    gratuity = 0
    if killed:
        gratuity = min(DEATH_GRATUITY, company.ledger + fee)
    company.ledger = max(0, ledger_before + fee - gratuity)
    entry: Dict[str, object] = {
        "contract_id": contract.contract_id,
        "era_id": contract.era_id,
        "side": contract.side,
        "merc_uuid": person.uuid,
        "fee": fee,
        "gratuity": -gratuity,
        "optional_done": optional_done,
        "ledger_before": ledger_before,
        "ledger_after": company.ledger,
        "lost_kit": lost_kit,
    }
    company.ledger_entries.append(entry)
    if killed:
        person.status = "dead"
        company.roster.remove(person)
        company.memorial.append(
            {
                "uuid": person.uuid,
                "name": person.name,
                "origin": person.origin_label,
                "era_id": contract.era_id,
                "mission_id": contract.mission_id,
                "contract_id": contract.contract_id,
                "side": contract.side,
                "contracts_served": person.contracts,
                "scars": list(person.scars),
                "kit_lost": list(lost_kit),
            }
        )
        return {
            "status": "killed",
            "fee": fee,
            "gratuity": gratuity,
            "ledger_before": ledger_before,
            "ledger_after": company.ledger,
            "lost_kit": lost_kit,
            "returned_kit": returned_kit,
            "wounded_after": False,
            "scar_added": "",
            "memorial": company.memorial[-1],
        }
    scar_added = ""
    if extracted:
        person.contracts += 1
        if contract.hard:
            person.hard_contracts += 1
        if downed:
            person.downed_count += 1
            scar_added = f"{contract.label} ({contract.mission_id}): downed"
            person.scars.append(scar_added)
        person.wounded = bool(downed)
        person.status = "active"
    return {
        "status": "extracted" if extracted else "not_extracted",
        "fee": fee,
        "gratuity": gratuity,
        "ledger_before": ledger_before,
        "ledger_after": company.ledger,
        "lost_kit": lost_kit,
        "returned_kit": returned_kit,
        "wounded_after": person.wounded,
        "scar_added": scar_added,
        "memorial": None,
    }


def era_appearance(person: Person, era_id: str, side: str) -> Dict[str, str]:
    seed = f"{person.uuid}:{era_id}:{side}"
    value = 2166136261
    for character in seed:
        value = ((value ^ ord(character)) * 16777619) & 0x7FFFFFFF
    return {
        "era_id": era_id,
        "side": side,
        "uniform_key": f"{side}_{era_id}_{value % 4}",
        "appearance_seed": str(value),
    }


def format_person_card(person: Person) -> str:
    trait_text = ", ".join(TRAITS[trait_id].label for trait_id in person.traits)
    roles = " / ".join(derive_role_labels(person))
    condition = "WOUNDED" if person.wounded else "FIT"
    kit = ", ".join(KIT_ITEMS[item_id].label for item_id in person.kit.values()) or "no kit"
    record = f"{person.contracts} contracts ({person.hard_contracts} hard)"
    return (
        f"{person.display_name()} - {person.origin_label} [{person.origin_era}]\n"
        f"  {person.background}\n"
        f"  Traits: {trait_text}\n"
        f"  Role (kit): {roles} | Condition: {condition} | Max HP {deployment_max_health(person)}\n"
        f"  Kit: {kit}\n"
        f"  Record: {record} | Scars: {len(person.scars)}"
    )


def simulate_campaign(seed: int = 1916) -> Dict[str, object]:
    company = Company(seed=seed, locker=dict(INITIAL_LOCKER))
    roll_draft(company)
    eamon = hire_candidate(company, 0)
    assert eamon is not None
    company.max_roster = MAX_ROSTER
    # Rename for a readable sample without changing deterministic selection.
    eamon.name = "Eamon Rourke"
    eamon.nickname = "Paddy"
    eamon.origin_id = "dublin_stoker"
    eamon.origin_label = ORIGINS["dublin_stoker"].label
    eamon.background = ORIGINS["dublin_stoker"].background
    eamon.traits = ("steady_hands", "stretcher_bearer")
    assert equip_item(company, eamon.uuid, "smle_no1_mk3", BRITISH)
    assert equip_item(company, eamon.uuid, "webley_mk6", BRITISH)
    assert equip_item(company, eamon.uuid, "first_aid_satchel", BRITISH)
    assert equip_item(company, eamon.uuid, "wire_cutters", BRITISH)

    over_the_top = Contract(
        "ww1_over_the_top", "Over the Top", "ww1", "ww1_over_the_top", BRITISH,
        optional_label="recover strongpoint orders",
    )
    stand_to = Contract(
        "ww1_stand_to", "Stand-to", "ww1", "ww1_stand_to", BRITISH, hard=True,
        optional_label="report assembly lanes",
    )
    first = settle_contract(
        company, over_the_top, eamon.uuid,
        objectives_completed=True, extracted=True, downed=True, optional_done=True,
    )
    second = settle_contract(
        company, stand_to, eamon.uuid,
        objectives_completed=True, extracted=True, downed=False, optional_done=False,
    )
    candidate_two = hire_candidate(company, 0)
    assert candidate_two is not None
    candidate_two.name = "Viktor Falk"
    candidate_two.nickname = "Fritz"
    candidate_two.origin_id = "silesian_foundryman"
    candidate_two.origin_label = ORIGINS["silesian_foundryman"].label
    candidate_two.background = ORIGINS["silesian_foundryman"].background
    candidate_two.traits = ("keeps_cool", "game_leg")
    assert equip_item(company, candidate_two.uuid, "smle_no1_mk3", BRITISH)
    assert equip_item(company, candidate_two.uuid, "demolition_satchel", BRITISH)
    third = settle_contract(
        company, stand_to, candidate_two.uuid,
        objectives_completed=True, extracted=False, downed=True, optional_done=False,
        killed=True,
    )
    advance_draft(company)
    replacement = hire_candidate(company, 0)
    assert replacement is not None
    replacement.name = "Nolan Ashby"
    replacement.nickname = "Nobby"
    return {
        "company": company,
        "settlements": [first, second, third],
        "eamon": eamon,
        "replacement": replacement,
        "contracts": [over_the_top, stand_to],
    }


def self_check() -> None:
    company_a = Company(seed=42, locker=dict(INITIAL_LOCKER))
    company_b = Company(seed=42, locker=dict(INITIAL_LOCKER))
    draft_a = roll_draft(company_a)
    draft_b = roll_draft(company_b)
    assert [p.uuid for p in draft_a] == [p.uuid for p in draft_b]
    assert [p.traits for p in draft_a] == [p.traits for p in draft_b]
    assert [p.name for p in draft_a] == [p.name for p in draft_b]
    assert len({p.name for p in draft_a}) == DRAFT_SIZE
    fields = set(Person.__dataclass_fields__)
    for forbidden in ("level", "xp", "rarity", "class_type", "specializations"):
        assert forbidden not in fields, forbidden
    assert not any("level" in name or "xp" in name for name in fields)

    first = hire_candidate(company_a, 0)
    assert first is not None
    assert len(first.traits) == 2
    assert can_revive(first) == ("stretcher_bearer" in first.traits)
    assert equip_item(company_a, first.uuid, "smle_no1_mk3", BRITISH)
    assert not equip_item(company_a, first.uuid, "gewehr_98", BRITISH)
    assert not equip_item(company_a, first.uuid, "webley_mk6", GERMAN)
    assert not equip_item(
        company_a, first.uuid, "first_aid_satchel", BRITISH, "synthetic_test_era"
    )
    assert company_a.locker["first_aid_satchel"] == 1
    assert equip_item(company_a, first.uuid, "first_aid_satchel", BRITISH)
    assert can_revive(first)
    assert company_a.locker["first_aid_satchel"] == 0
    second = hire_candidate(company_a, 0)
    assert second is not None
    assert not equip_item(company_a, second.uuid, "first_aid_satchel", BRITISH)
    assert "Stretcher-bearer" in derive_role_labels(first)
    other_kit = Person(
        uuid="p-test", name="Test", nickname="", origin_id="kent_hop_picker",
        origin_label="Kent Hop Picker", background="", origin_era="ww1", traits=("steady_hands",),
    )
    assert not can_revive(other_kit)
    assert wire_cut_multiplier(other_kit) == 1.8
    other_kit.kit["tools"] = "wire_cutters"
    assert wire_cut_multiplier(other_kit) == 0.55
    wire_trait = Person(
        uuid="p-wire", name="Wire", nickname="", origin_id="welsh_collier",
        origin_label="Welsh Collier", background="", origin_era="ww1", traits=("wire_wise",),
    )
    assert wire_cut_multiplier(wire_trait) == 0.75
    assert can_revive(first) is True
    stretcher_only = Person(
        uuid="p-aid", name="Aid", nickname="", origin_id="kent_hop_picker",
        origin_label="Kent Hop Picker", background="", origin_era="ww1", traits=("stretcher_bearer",),
    )
    assert can_revive(stretcher_only)

    # Era persistence and era-scoped kit validation.
    before = era_appearance(first, "ww1", BRITISH)
    future = era_appearance(first, "synthetic_test_era", BRITISH)
    assert before != future
    assert before["era_id"] == "ww1" and future["era_id"] == "synthetic_test_era"
    assert first.uuid.startswith("merc-") and len(first.traits) == 2
    assert not equip_item(company_a, first.uuid, "lewis_gun", GERMAN)
    assert not equip_item(company_a, first.uuid, "unknown_item", BRITISH)

    # Wounds, treatment, extraction-gated pay and gratuity.
    company = Company(seed=7, locker=dict(INITIAL_LOCKER))
    roll_draft(company)
    merc = hire_candidate(company, 0)
    assert merc is not None
    assert deployment_max_health(merc) == 100
    assert equip_item(company, merc.uuid, "smle_no1_mk3", BRITISH)
    assert equip_item(company, merc.uuid, "first_aid_satchel", BRITISH)
    contract = Contract("c1", "Over the Top", "ww1", "ww1_over_the_top", BRITISH)
    start_ledger = company.ledger
    result = settle_contract(
        company, contract, merc.uuid,
        objectives_completed=True, extracted=True, downed=True, optional_done=True,
    )
    assert result["fee"] == STANDARD_FEE + OPTIONAL_BONUS
    assert company.ledger == start_ledger + STANDARD_FEE + OPTIONAL_BONUS
    assert merc.wounded is True and deployment_max_health(merc) == WOUNDED_MAX_HEALTH
    assert len(merc.scars) == 1 and merc.contracts == 1
    assert company.locker["first_aid_satchel"] == 1
    assert merc.kit == {}
    assert treat_wound(company, merc.uuid)
    assert merc.wounded is False
    assert company.ledger == start_ledger + STANDARD_FEE + OPTIONAL_BONUS - TREAT_WOUND_COST

    # Hard contract, downed again, then clean extraction clears wound.
    hard = Contract("c2", "Stand-to", "ww1", "ww1_stand_to", BRITISH, hard=True)
    ledger_before = company.ledger
    result_hard = settle_contract(
        company, hard, merc.uuid,
        objectives_completed=True, extracted=True, downed=False, optional_done=False,
    )
    assert result_hard["fee"] == int(STANDARD_FEE * HARD_MULTIPLIER)
    assert company.ledger == ledger_before + result_hard["fee"]
    assert merc.contracts == 2 and merc.hard_contracts == 1
    result_downed = settle_contract(
        company, contract, merc.uuid,
        objectives_completed=True, extracted=True, downed=True,
    )
    assert merc.wounded is True
    result_clean = settle_contract(
        company, contract, merc.uuid,
        objectives_completed=False, extracted=True, downed=False,
    )
    assert result_clean["fee"] == 0
    assert merc.wounded is False

    # Failed/unextracted completed objectives pay nothing.
    ledger_before = company.ledger
    result_none = settle_contract(
        company, contract, merc.uuid,
        objectives_completed=True, extracted=False, downed=False,
    )
    assert result_none["fee"] == 0 and company.ledger == ledger_before

    # Death: kit loss, gratuity, memorial, roster removal, replacement draft.
    assert company.locker["first_aid_satchel"] == 1
    assert equip_item(company, merc.uuid, "smle_no1_mk3", BRITISH)
    assert equip_item(company, merc.uuid, "first_aid_satchel", BRITISH)
    assert company.locker["first_aid_satchel"] == 0
    ledger_before = company.ledger
    death = settle_contract(
        company, contract, merc.uuid,
        objectives_completed=True, extracted=False, downed=True, killed=True,
    )
    assert death["fee"] == 0
    assert death["gratuity"] == min(DEATH_GRATUITY, ledger_before)
    assert company.ledger == ledger_before - min(DEATH_GRATUITY, ledger_before)
    assert "First Aid Satchel" in death["lost_kit"]
    assert company.locker["first_aid_satchel"] == 0
    assert all(p.uuid != merc.uuid for p in company.roster)
    assert company.memorial[-1]["uuid"] == merc.uuid
    assert len(company.memorial) == 1

    # Roster cap, retirement returns kit, one draft cycle per advance.
    company2 = Company(seed=99, locker=dict(INITIAL_LOCKER))
    roll_draft(company2)
    hired = [hire_candidate(company2, 0) for _ in range(3)]
    assert all(p is not None for p in hired)
    assert len(company2.roster) == MAX_ROSTER
    assert hire_candidate(company2, 0) is None
    keep = hired[0]
    assert equip_item(company2, keep.uuid, "wire_cutters", BRITISH)
    assert company2.locker["wire_cutters"] == 1
    assert retire_person(company2, keep.uuid)
    assert company2.locker["wire_cutters"] == 2
    assert company2.veterans[-1]["uuid"] == keep.uuid
    assert len(company2.roster) == 2
    draft_before = [p.uuid for p in company2.draft]
    draft_after = [p.uuid for p in advance_draft(company2)]
    assert draft_before != draft_after

    campaign = simulate_campaign()
    settlements = campaign["settlements"]
    assert settlements[0]["fee"] == 150
    assert settlements[1]["fee"] == 180
    assert settlements[2]["status"] == "killed"
    company3 = campaign["company"]
    assert len(company3.memorial) == 1
    assert len(company3.roster) == 2


def main() -> None:
    self_check()
    campaign = simulate_campaign()
    company: Company = campaign["company"]  # type: ignore[assignment]
    print("== SAMPLE SECTION ==")
    for person in company.roster:
        print(format_person_card(person))
    print("== LEDGER ==")
    for entry in company.ledger_entries:
        print(
            f"  {entry['contract_id']}: fee +{entry['fee']}, gratuity {entry['gratuity']}, "
            f"ledger {entry['ledger_before']} -> {entry['ledger_after']}, "
            f"lost={entry['lost_kit']}"
        )
    print("== MEMORIAL ==")
    for record in company.memorial:
        print(
            f"  {record['name']} ({record['origin']}), {record['mission_id']}, "
            f"side {record['side']}, contracts {record['contracts_served']}, "
            f"kit lost {record['kit_lost']}"
        )
    print(f"ledger balance: {company.ledger}")
    print("self-check: PASS")


if __name__ == "__main__":
    main()
