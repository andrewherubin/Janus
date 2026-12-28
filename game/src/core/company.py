"""Pure v4 company rules: founder, ledger, settlement, treatment and retirement.

The company is the persistent character: a seeded roster of named mercenaries,
an append-only integer GBP ledger, a free Volunteer draft, one paid notice per
cycle, a Hall of Fame, Veterans roll, Roll of Honour and cosmetic legacy sinks.
There are no levels, XP, classes, rarity labels, shared stash or shop.
"""

from __future__ import annotations

from dataclasses import dataclass, field
from typing import Any, Dict, Iterable, List, Mapping, Optional, Sequence

from core import deeds as deeds_rules
from core import recruitment as recruitment_rules
from core.mercenary import (
    FULL_MAX_HEALTH,
    MAX_MODS,
    MOD_FAMILIES,
    WOUNDED_MAX_HEALTH,
    DeedEntry,
    KitRecipe,
    Mercenary,
    Record,
    Scar,
    validate_mercenary,
)
from core.recruitment import SplitMix64, seed_for

DEFAULT_ACTIVE_ERA = "ww1"
DEFAULT_SIDE = "british_commonwealth"


@dataclass
class Ledger:
    funds: int = 120
    entries: List[Dict[str, Any]] = field(default_factory=list)

    def get(self, key: str, default: Any = None) -> Any:
        return getattr(self, key, default)

    def __getitem__(self, key: str) -> Any:
        return getattr(self, key)

    def to_dict(self) -> Dict[str, Any]:
        return {"funds": self.funds, "entries": [dict(entry) for entry in self.entries]}

    @classmethod
    def from_dict(cls, data: Any) -> "Ledger":
        mapping = data if isinstance(data, Mapping) else {}
        funds = mapping.get("funds", 0)
        if isinstance(funds, bool) or not isinstance(funds, int) or funds < 0:
            funds = 0
        entries = mapping.get("entries", [])
        return cls(funds=funds, entries=[dict(entry) for entry in entries if isinstance(entry, Mapping)])


@dataclass
class IntakeState:
    cycle: int = 0
    nonce: int = 0
    era_id: str = DEFAULT_ACTIVE_ERA
    candidates: List[Mercenary] = field(default_factory=list)

    def get(self, key: str, default: Any = None) -> Any:
        return getattr(self, key, default)

    def __getitem__(self, key: str) -> Any:
        return getattr(self, key)

    def to_dict(self) -> Dict[str, Any]:
        return {
            "cycle": self.cycle,
            "nonce": self.nonce,
            "era_id": self.era_id,
            "candidates": [candidate.to_dict() for candidate in self.candidates],
        }

    @classmethod
    def from_dict(cls, data: Any) -> "IntakeState":
        mapping = data if isinstance(data, Mapping) else {}
        candidates = [
            candidate
            if isinstance(candidate, Mercenary)
            else Mercenary.from_dict(candidate)
            for candidate in mapping.get("candidates", [])
        ]
        return cls(
            cycle=int(mapping.get("cycle", 0) or 0),
            nonce=int(mapping.get("nonce", 0) or 0),
            era_id=str(mapping.get("era_id", DEFAULT_ACTIVE_ERA) or DEFAULT_ACTIVE_ERA),
            candidates=candidates,
        )


@dataclass
class NoticeState:
    cycle: int = 0
    used: bool = False
    tier: Optional[str] = None
    cost: int = 0
    pattern_choice: Optional[str] = None
    candidates: List[Mercenary] = field(default_factory=list)

    def get(self, key: str, default: Any = None) -> Any:
        return getattr(self, key, default)

    def __getitem__(self, key: str) -> Any:
        return getattr(self, key)

    def to_dict(self) -> Dict[str, Any]:
        return {
            "cycle": self.cycle,
            "used": self.used,
            "tier": self.tier,
            "cost": self.cost,
            "pattern_choice": self.pattern_choice,
            "candidates": [candidate.to_dict() for candidate in self.candidates],
        }

    @classmethod
    def from_dict(cls, data: Any) -> "NoticeState":
        mapping = data if isinstance(data, Mapping) else {}
        candidates = [
            candidate
            if isinstance(candidate, Mercenary)
            else Mercenary.from_dict(candidate)
            for candidate in mapping.get("candidates", [])
        ]
        return cls(
            cycle=int(mapping.get("cycle", 0) or 0),
            used=bool(mapping.get("used", False)),
            tier=str(mapping["tier"]) if mapping.get("tier") not in (None, "") else None,
            cost=int(mapping.get("cost", 0) or 0),
            pattern_choice=(
                str(mapping["pattern_choice"])
                if mapping.get("pattern_choice") not in (None, "")
                else None
            ),
            candidates=candidates,
        )


@dataclass
class LegacyState:
    fixtures: List[str] = field(default_factory=list)
    benevolent_fund: int = 0

    def get(self, key: str, default: Any = None) -> Any:
        return getattr(self, key, default)

    def __getitem__(self, key: str) -> Any:
        return getattr(self, key)

    def to_dict(self) -> Dict[str, Any]:
        return {"fixtures": list(self.fixtures), "benevolent_fund": self.benevolent_fund}

    @classmethod
    def from_dict(cls, data: Any) -> "LegacyState":
        mapping = data if isinstance(data, Mapping) else {}
        fixtures = [str(item) for item in mapping.get("fixtures", [])]
        fund = mapping.get("benevolent_fund", 0)
        if isinstance(fund, bool) or not isinstance(fund, int) or fund < 0:
            fund = 0
        return cls(fixtures=fixtures, benevolent_fund=fund)


@dataclass
class JournalState:
    entries: List[Dict[str, Any]] = field(default_factory=list)

    def get(self, key: str, default: Any = None) -> Any:
        return getattr(self, key, default)

    def __getitem__(self, key: str) -> Any:
        return getattr(self, key)

    def to_dict(self) -> Dict[str, Any]:
        return {"entries": [dict(entry) for entry in self.entries]}

    @classmethod
    def from_dict(cls, data: Any) -> "JournalState":
        mapping = data if isinstance(data, Mapping) else {}
        return cls(entries=[dict(entry) for entry in mapping.get("entries", []) if isinstance(entry, Mapping)])


@dataclass
class DiscoveryState:
    entries: List[Any] = field(default_factory=list)

    def get(self, key: str, default: Any = None) -> Any:
        return getattr(self, key, default)

    def __getitem__(self, key: str) -> Any:
        return getattr(self, key)

    def to_dict(self) -> Dict[str, Any]:
        return {"entries": list(self.entries)}

    @classmethod
    def from_dict(cls, data: Any) -> "DiscoveryState":
        mapping = data if isinstance(data, Mapping) else {}
        return cls(entries=list(mapping.get("entries", [])))


@dataclass
class Company:
    id: str
    seed: int
    active_era_id: str = DEFAULT_ACTIVE_ERA
    ledger: Ledger = field(default_factory=Ledger)
    cycle: int = 0
    contracts_settled: int = 0
    fees_earned: int = 0
    pension_total_paid: int = 0
    roster: List[Mercenary] = field(default_factory=list)
    intake: IntakeState = field(default_factory=IntakeState)
    notice: NoticeState = field(default_factory=NoticeState)
    hall_of_fame: List[Dict[str, Any]] = field(default_factory=list)
    veterans: List[Dict[str, Any]] = field(default_factory=list)
    memorial: List[Dict[str, Any]] = field(default_factory=list)
    legacy: LegacyState = field(default_factory=LegacyState)
    journal: JournalState = field(default_factory=JournalState)
    discovery: DiscoveryState = field(default_factory=DiscoveryState)
    settings: Dict[str, Any] = field(default_factory=dict)
    onboarding: Dict[str, Any] = field(default_factory=dict)
    max_roster: int = 3
    deployed_uuid: Optional[str] = None

    def get(self, key: str, default: Any = None) -> Any:
        if key in ("deployed_uuid", "active_era_id", "max_roster", "id", "seed"):
            return getattr(self, key, default)
        if hasattr(self, key):
            return getattr(self, key)
        return default

    def __getitem__(self, key: str) -> Any:
        if not hasattr(self, key):
            raise KeyError(key)
        return getattr(self, key)

    @property
    def funds(self) -> int:
        return self.ledger.funds

    def to_dict(self) -> Dict[str, Any]:
        return {
            "id": self.id,
            "seed": self.seed,
            "ledger": self.ledger.to_dict(),
            "cycle": self.cycle,
            "contracts_settled": self.contracts_settled,
            "fees_earned": self.fees_earned,
            "pension_total_paid": self.pension_total_paid,
            "roster": [merc.to_dict() for merc in self.roster],
            "intake": self.intake.to_dict(),
            "notice": self.notice.to_dict(),
            "hall_of_fame": [dict(record) for record in self.hall_of_fame],
            "veterans": [dict(record) for record in self.veterans],
            "memorial": [dict(record) for record in self.memorial],
            "legacy": self.legacy.to_dict(),
            "journal": self.journal.to_dict(),
            "discovery": self.discovery.to_dict(),
            "settings": dict(self.settings),
            "onboarding": dict(self.onboarding),
        }

    @classmethod
    def from_dict(cls, data: Mapping[str, Any]) -> "Company":
        ledger = Ledger.from_dict(data.get("ledger", {}))
        roster = [
            merc if isinstance(merc, Mercenary) else Mercenary.from_dict(merc)
            for merc in data.get("roster", [])
        ]
        return cls(
            id=str(data.get("id", "")),
            seed=int(data.get("seed", 0)),
            active_era_id=str(data.get("active_era_id", DEFAULT_ACTIVE_ERA) or DEFAULT_ACTIVE_ERA),
            ledger=ledger,
            cycle=int(data.get("cycle", 0) or 0),
            contracts_settled=int(data.get("contracts_settled", 0) or 0),
            fees_earned=int(data.get("fees_earned", 0) or 0),
            pension_total_paid=int(data.get("pension_total_paid", 0) or 0),
            roster=roster,
            intake=IntakeState.from_dict(data.get("intake", {})),
            notice=NoticeState.from_dict(data.get("notice", {})),
            hall_of_fame=[dict(record) for record in data.get("hall_of_fame", [])],
            veterans=[dict(record) for record in data.get("veterans", [])],
            memorial=[dict(record) for record in data.get("memorial", [])],
            legacy=LegacyState.from_dict(data.get("legacy", {})),
            journal=JournalState.from_dict(data.get("journal", {})),
            discovery=DiscoveryState.from_dict(data.get("discovery", {})),
            settings=dict(data.get("settings", {})),
            onboarding=dict(data.get("onboarding", {})),
        )


def _rules(rules_catalog: Optional[Mapping[str, Any]]) -> Mapping[str, Any]:
    return recruitment_rules._resolve_rules(rules_catalog)


def _deeds_catalog(deeds_catalog: Optional[Mapping[str, Any]]) -> Mapping[str, Any]:
    return deeds_catalog if deeds_catalog is not None else recruitment_rules._cached_deeds()


def _traits_catalog(traits_catalog: Optional[Mapping[str, Any]]) -> Mapping[str, Any]:
    return traits_catalog if traits_catalog is not None else recruitment_rules._cached_traits()


def _ledger_apply(
    company: Company,
    kind: str,
    amount: int,
    **fields: Any,
) -> Dict[str, Any]:
    before = company.ledger.funds
    proposed = before + int(amount)
    after = max(0, proposed)
    actual_delta = after - before
    company.ledger.funds = after
    entry: Dict[str, Any] = {
        "kind": kind,
        "amount": actual_delta,
        "ledger_before": before,
        "ledger_after": after,
    }
    entry.update(fields)
    company.ledger.entries.append(entry)
    return entry


def append_ledger_entry(company: Company, entry: Mapping[str, Any]) -> Dict[str, Any]:
    stored = dict(entry)
    stored.setdefault("ledger_before", company.ledger.funds)
    stored.setdefault("ledger_after", company.ledger.funds)
    company.ledger.entries.append(stored)
    return stored


def ledger_append(company: Company, kind: str, amount: int, **fields: Any) -> Dict[str, Any]:
    return _ledger_apply(company, kind, amount, **fields)


record_ledger_entry = ledger_append


def _company_id(seed: int, era_id: str) -> str:
    return f"company-{seed_for('company', era_id, int(seed)):016x}"


def found_company(
    seed: int = 1916,
    era_id: str = DEFAULT_ACTIVE_ERA,
    *,
    identity_catalog: Optional[Mapping[str, Any]] = None,
    traits_catalog: Optional[Mapping[str, Any]] = None,
    rules_catalog: Optional[Mapping[str, Any]] = None,
    kit_manifest: Optional[Any] = None,
    supported_patterns: Optional[Sequence[str]] = None,
    company_id: Optional[str] = None,
) -> Company:
    """Create a fresh v4 company: 1 Founder, 3 free Volunteers and £120."""
    rules = _rules(rules_catalog)
    defs = recruitment_rules.tier_defs(rules)
    starting_funds = int(rules.get("ledger", {}).get("starting_funds", 120))
    max_roster = int(rules.get("max_roster", 3))
    company = Company(
        id=company_id or _company_id(int(seed), era_id),
        seed=int(seed),
        active_era_id=era_id,
        ledger=Ledger(funds=starting_funds, entries=[]),
        intake=IntakeState(cycle=0, nonce=0, era_id=era_id, candidates=[]),
        notice=NoticeState(cycle=0, used=False, tier=None, cost=0, pattern_choice=None, candidates=[]),
        max_roster=max_roster,
    )
    founder_rng = SplitMix64(seed_for(company.seed, "founder", era_id))
    founder_tier = defs.get("founder")
    if founder_tier is None:
        raise ValueError("rules catalog missing founder tier")
    fixed_pattern = founder_tier.fixed_pattern or "line"
    founder = recruitment_rules.generate_candidate(
        founder_rng,
        era_id,
        "founder",
        [],
        [],
        pattern_id=fixed_pattern,
        used_nicknames=[],
        identity_catalog=identity_catalog,
        traits_catalog=traits_catalog,
        rules_catalog=rules,
        kit_manifest=kit_manifest,
        supported_patterns=supported_patterns,
        tier_defs_override=defs,
    )
    founder.kit.tier = "issue"
    company.roster.append(founder)
    recruitment_rules.roll_intake(
        company,
        identity_catalog=identity_catalog,
        traits_catalog=traits_catalog,
        rules_catalog=rules,
        kit_manifest=kit_manifest,
        supported_patterns=supported_patterns,
    )
    return company


def find_merc(company: Company, merc_uuid: str) -> Optional[Mercenary]:
    for merc in company.roster:
        if merc.uuid == merc_uuid:
            return merc
    return None


def find_candidate(company: Company, merc_uuid: str) -> Optional[Mercenary]:
    for container in (company.intake, company.notice):
        for candidate in container.candidates:
            if candidate.uuid == merc_uuid:
                return candidate
    return None


def _field(source: Any, names: Sequence[str], default: Any = None) -> Any:
    if isinstance(source, Mapping):
        for name in names:
            if name in source and source[name] is not None:
                return source[name]
        return default
    for name in names:
        if hasattr(source, name):
            value = getattr(source, name)
            if value is not None:
                return value
    return default


def _outcome_facts(outcome: Any, explicit: Mapping[str, Any]) -> Dict[str, Any]:
    facts: Dict[str, Any] = {
        "objectives_completed": None,
        "extracted": None,
        "downed": None,
        "optional_complete": None,
        "killed": None,
        "hard": None,
        "player_count": 1,
        "events": [],
        "field_mod_choice": None,
        "mission_bindings": None,
        "mission_kind": None,
    }
    if isinstance(outcome, str):
        status = outcome.strip().lower()
        if status in ("killed", "dead", "left_behind"):
            facts["killed"] = True
            facts["extracted"] = False
        elif status in ("extracted", "completed", "victory"):
            facts["extracted"] = True
        elif status in ("not_extracted", "withdrawn", "aborted", "failed"):
            facts["extracted"] = False
        elif status:
            raise ValueError(f"unknown settlement outcome {outcome!r}")
    elif isinstance(outcome, Mapping):
        status_raw = outcome.get("status")
        if isinstance(status_raw, str) and status_raw.strip():
            status_facts = _outcome_facts(status_raw, {})
            facts.update({k: v for k, v in status_facts.items() if v is not None})
        for key, target in (
            ("objectives_completed", "objectives_completed"),
            ("objectives_complete", "objectives_completed"),
            ("objectives", "objectives_completed"),
            ("extracted", "extracted"),
            ("survived", "extracted"),
            ("downed", "downed"),
            ("optional_complete", "optional_complete"),
            ("optional_done", "optional_complete"),
            ("optional_objectives_complete", "optional_complete"),
            ("killed", "killed"),
            ("dead", "killed"),
            ("left_behind", "killed"),
            ("hard", "hard"),
            ("is_hard", "hard"),
            ("player_count", "player_count"),
            ("field_mod_choice", "field_mod_choice"),
            ("mission_bindings", "mission_bindings"),
            ("mission_kind", "mission_kind"),
            ("kind", "mission_kind"),
        ):
            if key in outcome and outcome[key] is not None:
                facts[target] = outcome[key]
        for key in ("events", "deeds_events", "outcome_events"):
            if isinstance(outcome.get(key), (list, tuple, set)):
                facts["events"].extend(str(item) for item in outcome[key])
    elif outcome is not None:
        raise ValueError("settlement outcome must be a mapping, status string or None")
    for key, value in explicit.items():
        if value is not None:
            facts[key] = value
    if facts["killed"]:
        if facts["extracted"]:
            raise ValueError("a mercenary cannot be extracted and killed")
        facts["extracted"] = False
    if facts["extracted"] is None:
        facts["extracted"] = not bool(facts["killed"])
    if facts["objectives_completed"] is None:
        facts["objectives_completed"] = bool(facts["extracted"])
    facts["player_count"] = int(facts["player_count"] or 1)
    return facts


def _field_mod_offer(
    company: Company, merc: Mercenary, contract_id: str
) -> List[str]:
    if len(merc.kit.mods) >= MAX_MODS:
        return []
    owned = set(merc.kit.mods)
    pool = [mod_id for mod_id in sorted(MOD_FAMILIES) if mod_id not in owned]
    if not pool:
        return []
    rng = SplitMix64(
        seed_for(company.seed, "field_mod", company.contracts_settled, merc.uuid, contract_id)
    )
    rng.shuffle(pool)
    return pool[: min(2, len(pool))]


def apply_field_mod(company: Company, merc_uuid: str, mod_id: str) -> bool:
    merc = find_merc(company, merc_uuid)
    if merc is None or mod_id not in MOD_FAMILIES:
        return False
    if mod_id in merc.kit.mods or len(merc.kit.mods) >= MAX_MODS:
        return False
    merc.kit.mods.append(mod_id)
    append_ledger_entry(
        company,
        {
            "kind": "field_mod",
            "amount": 0,
            "merc_uuid": merc.uuid,
            "mod_id": mod_id,
            "ledger_before": company.ledger.funds,
            "ledger_after": company.ledger.funds,
        },
    )
    return True


def settle_contract(
    company: Company,
    contract: Any,
    merc_uuid: str,
    outcome: Any = None,
    deeds_events: Optional[Sequence[str]] = None,
    *,
    objectives_completed: Optional[bool] = None,
    extracted: Optional[bool] = None,
    downed: Optional[bool] = None,
    optional_complete: Optional[bool] = None,
    killed: Optional[bool] = None,
    hard: Optional[bool] = None,
    player_count: Optional[int] = None,
    field_mod_choice: Optional[str] = None,
    mission_bindings: Optional[Mapping[str, Any]] = None,
    mission_kind: Optional[str] = None,
    traits_catalog: Optional[Mapping[str, Any]] = None,
    rules_catalog: Optional[Mapping[str, Any]] = None,
    deeds_catalog: Optional[Mapping[str, Any]] = None,
    identity_catalog: Optional[Mapping[str, Any]] = None,
    kit_manifest: Optional[Any] = None,
    supported_patterns: Optional[Sequence[str]] = None,
) -> Dict[str, Any]:
    """Settle one deployed mercenary's contract outcome (host-authoritative)."""
    merc = find_merc(company, merc_uuid)
    if merc is None:
        raise ValueError(f"mercenary {merc_uuid!r} is not in the roster")
    explicit = {
        "objectives_completed": objectives_completed,
        "extracted": extracted,
        "downed": downed,
        "optional_complete": optional_complete,
        "killed": killed,
        "hard": hard,
        "player_count": player_count,
        "field_mod_choice": field_mod_choice,
        "mission_bindings": mission_bindings,
        "mission_kind": mission_kind,
    }
    facts = _outcome_facts(outcome, explicit)
    events: List[str] = []
    if deeds_events:
        events.extend(str(event) for event in deeds_events)
    events.extend(str(event) for event in facts.get("events", []))
    # dedupe preserving order
    events = list(dict.fromkeys(events))

    rules = _rules(rules_catalog)
    deeds_catalog_resolved = _deeds_catalog(deeds_catalog)
    traits_resolved = _traits_catalog(traits_catalog)
    ledger_rules = rules.get("ledger", {})
    hard = bool(facts["hard"]) if facts["hard"] is not None else bool(
        _field(contract, ("hard", "is_hard"), False)
    )
    contract_id = str(
        _field(contract, ("contract_id", "id"), facts.get("contract_id", "")) or ""
    )
    mission_id = str(
        _field(contract, ("mission_id", "id"), contract_id) or contract_id
    )
    contract_label = str(
        _field(contract, ("label", "name"), mission_id) or mission_id
    )
    era_id = str(_field(contract, ("era_id", "era"), "ww1") or "ww1")
    side = str(_field(contract, ("side", "player_side"), DEFAULT_SIDE) or DEFAULT_SIDE)
    kind = facts.get("mission_kind") or _field(contract, ("kind", "mission_kind"), None)

    eligible_before = deeds_rules.is_legend_eligible(merc, rules)
    ledger_before = company.ledger.funds
    base_fee = 0
    optional_bonus = 0
    payout = 0
    if facts["extracted"] and facts["objectives_completed"]:
        base_fee = int(
            ledger_rules.get("hard_fee", 180)
            if hard
            else ledger_rules.get("standard_fee", 120)
        )
        if facts["optional_complete"]:
            optional_bonus = int(ledger_rules.get("optional_bonus", 30))
        payout = base_fee + optional_bonus

    deeds_earned: List[str] = []
    field_offer: List[str] = []
    field_applied = ""
    memorial_record: Optional[Dict[str, Any]] = None
    status = "not_extracted"
    reason = "not_extracted"

    if facts["killed"]:
        status = "killed"
        reason = "killed"
        gratuity_cap = int(ledger_rules.get("death_gratuity", 15))
        gratuity = min(gratuity_cap, max(0, ledger_before))
        merc.record.mark_served(
            hard=hard,
            optional_objective=bool(facts["optional_complete"]),
            contract_id=contract_id,
            mission_id=mission_id,
            era_id=era_id,
            side=side,
        )
        merc.record.last_contract_id = contract_id
        merc.record.last_mission_id = mission_id
        merc.record.last_era_id = era_id
        merc.record.last_side = side
        tier_at_death = deeds_rules.legend_tier(merc, rules)
        memorial_record = merc.to_dict()
        memorial_record.update(
            {
                "killed_contract_id": contract_id,
                "killed_mission_id": mission_id,
                "killed_era_id": era_id,
                "killed_side": side,
                "killed_hard": hard,
                "contracts_served": merc.record.contracts,
                "legend_elect": eligible_before,
                "legend_tier_at_death": tier_at_death,
                "kit_lost": True,
                "killed_cycle": company.cycle,
            }
        )
        company.roster = [person for person in company.roster if person.uuid != merc_uuid]
        company.memorial.append(memorial_record)
        _ledger_apply(
            company,
            "contract_killed",
            -gratuity,
            contract_id=contract_id,
            mission_id=mission_id,
            merc_uuid=merc.uuid,
            fee=0,
            optional_bonus=0,
            payout=0,
            gratuity=gratuity,
            lost_kit=True,
        )
        result = {
            "status": "killed",
            "outcome": "killed",
            "merc_uuid": merc.uuid,
            "merc_name": merc.display_name(),
            "contract_id": contract_id,
            "mission_id": mission_id,
            "fee": 0,
            "optional_bonus": 0,
            "payout": 0,
            "gratuity": gratuity,
            "ledger_before": ledger_before,
            "ledger_after": company.ledger.funds,
            "deeds_earned": [],
            "deeds": [],
            "wounded_after": False,
            "wounded": False,
            "scars_added": [],
            "kit_lost": True,
            "mods_lost": list(merc.kit.mods),
            "field_mod_offer": [],
            "field_mod_applied": "",
            "legend_tier_after": tier_at_death,
            "became_legend_elect": False,
            "legend_elect_at_death": eligible_before,
            "memorial": memorial_record,
            "roster_count": len(company.roster),
        }
    elif facts["extracted"]:
        status = "extracted"
        reason = "extracted"
        clean = not bool(facts["downed"])
        merc.record.contracts += 1
        if hard:
            merc.record.hard_contracts += 1
        if facts["optional_complete"]:
            merc.record.optional_objectives += 1
        if facts["objectives_completed"]:
            merc.record.mark_extracted(hard=hard)
        merc.record.last_contract_id = contract_id
        merc.record.last_mission_id = mission_id
        merc.record.last_era_id = era_id
        merc.record.last_side = side
        merc.kit.wear += 1
        scars_added: List[str] = []
        if not clean:
            merc.record.mark_downed()
            merc.wounded = True
            scar = Scar(
                mission_id=mission_id,
                contract_id=contract_id,
                label=contract_label,
                era_id=era_id,
                side=side,
            )
            merc.scars.append(scar)
            scars_added.append(contract_label)
        else:
            merc.wounded = False
        deeds_earned = deeds_rules.derive_deeds(
            events,
            facts.get("mission_bindings")
            if facts.get("mission_bindings") is not None
            else mission_bindings,
            objectives_completed=bool(facts["objectives_completed"]),
            extracted=True,
            optional_complete=bool(facts["optional_complete"]),
            downed=bool(facts["downed"]),
            hard=hard,
            killed=False,
            mission_kind=kind,
            player_count=int(facts["player_count"]),
            no_lane_breach=bool(
                _field(contract, ("no_lane_breach", "no_breach"), False)
            ),
            all_waves_repelled=bool(
                _field(contract, ("all_waves_repelled",), False)
            ),
            deed_catalog=deeds_catalog_resolved,
        )
        for deed_id in deeds_earned:
            merc.deeds.append(
                DeedEntry(
                    deed_id=deed_id,
                    contract_id=contract_id,
                    mission_id=mission_id,
                    era_id=era_id,
                    side=side,
                    hard=hard,
                )
            )
        _ledger_apply(
            company,
            "contract_extracted",
            payout,
            contract_id=contract_id,
            mission_id=mission_id,
            merc_uuid=merc.uuid,
            fee=base_fee,
            optional_bonus=optional_bonus,
            payout=payout,
            gratuity=0,
            lost_kit=False,
        )
        company.fees_earned += payout
        if (
            facts["objectives_completed"]
            and (hard or bool(facts["optional_complete"]))
            and len(merc.kit.mods) < MAX_MODS
        ):
            field_offer = _field_mod_offer(company, merc, contract_id)
            chosen = facts.get("field_mod_choice")
            if chosen is not None and chosen in field_offer:
                if apply_field_mod(company, merc.uuid, str(chosen)):
                    field_applied = str(chosen)
        legend_tier_after = deeds_rules.legend_tier(merc, rules)
        result = {
            "status": "extracted",
            "outcome": "extracted",
            "merc_uuid": merc.uuid,
            "merc_name": merc.display_name(),
            "contract_id": contract_id,
            "mission_id": mission_id,
            "objectives_completed": bool(facts["objectives_completed"]),
            "optional_complete": bool(facts["optional_complete"]),
            "fee": base_fee,
            "optional_bonus": optional_bonus,
            "payout": payout,
            "gratuity": 0,
            "ledger_before": ledger_before,
            "ledger_after": company.ledger.funds,
            "deeds_earned": deeds_earned,
            "deeds": deeds_earned,
            "wounded_after": merc.wounded,
            "wounded": merc.wounded,
            "scars_added": scars_added,
            "kit_lost": False,
            "mods_lost": [],
            "field_mod_offer": field_offer,
            "field_mod_applied": field_applied,
            "legend_tier_after": legend_tier_after,
            "became_legend_elect": (
                not eligible_before and deeds_rules.is_legend_eligible(merc, rules)
            ),
            "legend_elect_at_death": False,
            "memorial": None,
            "roster_count": len(company.roster),
        }
    else:
        _ledger_apply(
            company,
            "contract_not_extracted",
            0,
            contract_id=contract_id,
            mission_id=mission_id,
            merc_uuid=merc.uuid,
            fee=0,
            optional_bonus=0,
            payout=0,
            gratuity=0,
            lost_kit=False,
        )
        result = {
            "status": "not_extracted",
            "outcome": "not_extracted",
            "merc_uuid": merc.uuid,
            "merc_name": merc.display_name(),
            "contract_id": contract_id,
            "mission_id": mission_id,
            "fee": 0,
            "optional_bonus": 0,
            "payout": 0,
            "gratuity": 0,
            "ledger_before": ledger_before,
            "ledger_after": company.ledger.funds,
            "deeds_earned": [],
            "deeds": [],
            "wounded_after": merc.wounded,
            "wounded": merc.wounded,
            "scars_added": [],
            "kit_lost": False,
            "mods_lost": [],
            "field_mod_offer": [],
            "field_mod_applied": "",
            "legend_tier_after": deeds_rules.legend_tier(merc, rules),
            "became_legend_elect": False,
            "legend_elect_at_death": False,
            "memorial": None,
            "roster_count": len(company.roster),
        }

    if company.deployed_uuid == merc_uuid:
        company.deployed_uuid = None
    company.contracts_settled += 1
    recruitment_rules.advance_cycle(
        company,
        identity_catalog=identity_catalog,
        traits_catalog=traits_catalog,
        rules_catalog=rules,
        kit_manifest=kit_manifest,
        supported_patterns=supported_patterns,
    )
    recruitment_rules.ensure_free_floor(
        company,
        identity_catalog=identity_catalog,
        traits_catalog=traits_catalog,
        rules_catalog=rules,
        kit_manifest=kit_manifest,
        supported_patterns=supported_patterns,
    )
    result["cycle"] = company.cycle
    result["draft_uuid"] = company.intake.candidates[0].uuid if company.intake.candidates else ""
    result["roster_count"] = len(company.roster)
    return result


def treat_wound(
    company: Company,
    merc_uuid: str,
    *,
    rules_catalog: Optional[Mapping[str, Any]] = None,
) -> bool:
    merc = find_merc(company, merc_uuid)
    if merc is None or not merc.wounded:
        return False
    rules = _rules(rules_catalog)
    cost_cap = int(rules.get("ledger", {}).get("wound_treatment_cost", 15))
    cost = min(cost_cap, max(0, company.ledger.funds))
    _ledger_apply(
        company,
        "wound_treatment",
        -cost,
        merc_uuid=merc.uuid,
        cost=cost,
    )
    merc.wounded = False
    return True


def retire_merc(
    company: Company,
    merc_uuid: str,
    as_legend: bool = False,
    *,
    deployed: bool = False,
    deployed_uuid: Optional[str] = None,
    era_id: Optional[str] = None,
    side: Optional[str] = None,
    rules_catalog: Optional[Mapping[str, Any]] = None,
    deeds_catalog: Optional[Mapping[str, Any]] = None,
    keepsakes: Optional[Sequence[str]] = None,
) -> Dict[str, Any]:
    merc = find_merc(company, merc_uuid)
    if merc is None:
        return {"ok": False, "reason": "not_in_roster"}
    if (
        deployed
        or company.deployed_uuid == merc_uuid
        or (deployed_uuid is not None and deployed_uuid == merc_uuid)
    ):
        return {"ok": False, "reason": "deployed"}
    rules = _rules(rules_catalog)
    eligible = deeds_rules.is_legend_eligible(merc, rules)
    if as_legend and not eligible:
        return {"ok": False, "reason": "not_legend_eligible"}
    mode = "legend" if as_legend else "veteran"
    pension = (
        deeds_rules.legend_pension(merc, rules)
        if as_legend
        else deeds_rules.veteran_pension(merc, rules)
    )
    ledger_before = company.ledger.funds
    retired_era_id = merc.record.last_era_id or era_id or company.active_era_id
    retired_side = merc.record.last_side or side or DEFAULT_SIDE
    record = merc.to_dict()
    record.update(
        {
            "retired_era_id": retired_era_id,
            "retired_side": retired_side,
            "retired_cycle": company.cycle,
            "mode": mode,
            "pension_paid": pension,
            "legend_tier_at_retirement": deeds_rules.legend_tier(merc, rules),
            "contracts_served": merc.record.contracts,
        }
    )
    company.roster = [person for person in company.roster if person.uuid != merc_uuid]
    if as_legend:
        record["hall_id"] = f"hall-{len(company.hall_of_fame) + 1:03d}"
        keepsake_pool = list(keepsakes) if keepsakes else list(rules.get("keepsakes", deeds_rules.KEEPSAKES))
        record["keepsake"] = deeds_rules.keepsake_for(
            merc, seed=company.seed, keepsakes=keepsake_pool
        )
        company.hall_of_fame.append(record)
        entry_kind = "legend_pension"
    else:
        company.veterans.append(record)
        entry_kind = "veteran_pension"
    if pension:
        company.pension_total_paid += pension
    _ledger_apply(
        company,
        entry_kind,
        pension,
        merc_uuid=merc.uuid,
        cycle=company.cycle,
        pension=pension,
        mode=mode,
    )
    recruitment_rules.ensure_free_floor(company)
    return {
        "ok": True,
        "mode": mode,
        "merc_uuid": merc.uuid,
        "merc_name": merc.display_name(),
        "pension": pension,
        "pension_paid": pension,
        "hall": record if as_legend else None,
        "veteran": None if as_legend else record,
        "ledger_before": ledger_before,
        "ledger_after": company.ledger.funds,
        "roster_count": len(company.roster),
    }


def donate_to_fund(
    company: Company,
    amount: int,
    *,
    rules_catalog: Optional[Mapping[str, Any]] = None,
) -> bool:
    rules = _rules(rules_catalog)
    fund_block = rules.get("legacy", {}).get("benevolent_fund", {})
    increment = int(fund_block.get("increment", 25))
    if (
        isinstance(amount, bool)
        or not isinstance(amount, int)
        or amount <= 0
        or amount % increment != 0
        or company.ledger.funds < amount
    ):
        return False
    company.legacy.benevolent_fund += amount
    _ledger_apply(company, "benevolent_fund", -amount, fund_total=company.legacy.benevolent_fund)
    return True


def patron_tier(
    company: Company,
    *,
    rules_catalog: Optional[Mapping[str, Any]] = None,
) -> str:
    rules = _rules(rules_catalog)
    tiers = rules.get("legacy", {}).get("benevolent_fund", {}).get("patron_tiers", [])
    fund = company.legacy.benevolent_fund
    ordered = sorted(tiers, key=lambda item: int(item.get("threshold", 0)), reverse=True)
    for tier in ordered:
        if fund >= int(tier.get("threshold", 0)):
            return str(tier.get("label", "None"))
    return "None"


def patron_tier_id(
    company: Company,
    *,
    rules_catalog: Optional[Mapping[str, Any]] = None,
) -> str:
    rules = _rules(rules_catalog)
    tiers = rules.get("legacy", {}).get("benevolent_fund", {}).get("patron_tiers", [])
    fund = company.legacy.benevolent_fund
    ordered = sorted(tiers, key=lambda item: int(item.get("threshold", 0)), reverse=True)
    for tier in ordered:
        if fund >= int(tier.get("threshold", 0)):
            return str(tier.get("id", "none"))
    return "none"


def buy_legacy_fixture(
    company: Company,
    fixture_id: str,
    *,
    rules_catalog: Optional[Mapping[str, Any]] = None,
) -> bool:
    rules = _rules(rules_catalog)
    fixtures = rules.get("legacy", {}).get("fixtures", {})
    if fixture_id not in fixtures or fixture_id in company.legacy.fixtures:
        return False
    entry = fixtures[fixture_id]
    cost = int(entry.get("cost", 0))
    if company.ledger.funds < cost:
        return False
    company.legacy.fixtures.append(fixture_id)
    _ledger_apply(
        company,
        "legacy_fixture",
        -cost,
        fixture_id=fixture_id,
        label=str(entry.get("label", fixture_id)),
    )
    return True


def advance_cycle(
    company: Company,
    *,
    identity_catalog: Optional[Mapping[str, Any]] = None,
    traits_catalog: Optional[Mapping[str, Any]] = None,
    rules_catalog: Optional[Mapping[str, Any]] = None,
    kit_manifest: Optional[Any] = None,
    supported_patterns: Optional[Sequence[str]] = None,
    count: Optional[int] = None,
) -> List[Mercenary]:
    return recruitment_rules.advance_cycle(
        company,
        identity_catalog=identity_catalog,
        traits_catalog=traits_catalog,
        rules_catalog=rules_catalog,
        kit_manifest=kit_manifest,
        supported_patterns=supported_patterns,
        count=count,
    )


def ensure_free_floor(
    company: Company,
    *,
    identity_catalog: Optional[Mapping[str, Any]] = None,
    traits_catalog: Optional[Mapping[str, Any]] = None,
    rules_catalog: Optional[Mapping[str, Any]] = None,
    kit_manifest: Optional[Any] = None,
    supported_patterns: Optional[Sequence[str]] = None,
    count: Optional[int] = None,
) -> bool:
    return recruitment_rules.ensure_free_floor(
        company,
        identity_catalog=identity_catalog,
        traits_catalog=traits_catalog,
        rules_catalog=rules_catalog,
        kit_manifest=kit_manifest,
        supported_patterns=supported_patterns,
        count=count,
    )


def company_era_bucket_empty() -> Dict[str, Any]:
    return {
        "completions": {},
        "discovery": {},
        "unlocks": {},
        "onboarding_seen": False,
        "contracts_completed": 0,
    }


def company_to_v4_profile(
    company: Company,
    *,
    active_era_id: Optional[str] = None,
    eras: Optional[Mapping[str, Any]] = None,
) -> Dict[str, Any]:
    era_id = active_era_id or company.active_era_id
    company_dict = company.to_dict()
    era_buckets = dict(eras) if eras is not None else {era_id: company_era_bucket_empty()}
    if era_id not in era_buckets:
        era_buckets[era_id] = company_era_bucket_empty()
    return {
        "version": 4,
        "schema": "janus-company-v1",
        "active_era_id": era_id,
        "company": company_dict,
        "eras": era_buckets,
    }


def company_from_v4_profile(profile: Mapping[str, Any]) -> Company:
    company_data = dict(profile.get("company", {}))
    company_data["active_era_id"] = profile.get("active_era_id", DEFAULT_ACTIVE_ERA)
    return Company.from_dict(company_data)


def roster_capacity(company: Company, rules_catalog: Optional[Mapping[str, Any]] = None) -> int:
    if rules_catalog is None:
        return company.max_roster
    return int(_rules(rules_catalog).get("max_roster", company.max_roster))
