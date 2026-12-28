"""Core contracts module - transparent deterministic offerings and deployment state.

All terms (risk, fee, optional bonus, side, intel, hard modifiers) are visible
upfront. There are no hidden flags, reward multipliers, level scaling, lock-in
or class-based roster requirements.
"""

from __future__ import annotations

from dataclasses import dataclass, field
from enum import Enum
from typing import Any, Dict, Iterable, List, Mapping, Optional, Sequence

from core.recruitment import SplitMix64

HARD_CONTRACT_CHANCE = 0.40
MIN_OFFERING_OPTIONS = 2
MAX_OFFERING_OPTIONS = 3
ACTIVE_ERA = "ww1"
DEFAULT_PLAYER_SIDE = "british_commonwealth"
PLAYER_SIDES = ("british_commonwealth", "german_empire")

STANDARD_FEE = 120
HARD_FEE = 180
OPTIONAL_BONUS = 30
RISK_STANDARD = "standard"
RISK_HARD = "hard"
DEFAULT_HARD_MODIFIERS = (
    "no_preliminary_barrage",
    "stronger_garrison",
    "tighter_relief",
    "extra_patrol_wire",
)
HARD_INTEL_TEXT = (
    "Hard: no preliminary barrage, stronger garrison, tighter relief and extra patrol or wire."
)
STANDARD_INTEL_TEXT = "Standard: prepared fire plan and normal garrison."


class ContractState(str, Enum):
    OFFERED = "offered"
    LOCKING = "locking"
    DEPLOYED = "deployed"
    COMPLETED = "completed"
    ABORTED = "aborted"


@dataclass
class ContractOption:
    """A transparent contract option shown on the Deploy orders board."""

    id: str
    era: str = ACTIVE_ERA
    is_hard: bool = False
    mission_id: Optional[str] = None
    player_side: str = DEFAULT_PLAYER_SIDE
    risk: str = ""
    intel: str = ""
    base_fee: Optional[int] = None
    optional_bonus: Optional[int] = None
    optional_label: str = "optional objective"
    hard_modifiers: List[str] = field(default_factory=list)
    era_time: str = ""
    location: str = ""
    label: str = ""

    def __post_init__(self) -> None:
        if not self.risk:
            self.risk = risk_for_contract(self.is_hard)
        if not self.intel:
            self.intel = intel_for_contract(self.is_hard)
        if self.base_fee is None:
            self.base_fee = fee_for_contract(self.is_hard)
        if self.optional_bonus is None:
            self.optional_bonus = OPTIONAL_BONUS
        if not self.hard_modifiers:
            self.hard_modifiers = hard_modifiers_for_contract(self.is_hard)
        if not self.label:
            self.label = self.mission_id or self.id

    def fee(self) -> int:
        return int(self.base_fee)

    def terms(self) -> Dict[str, Any]:
        return contract_terms(self)

    def visible_terms(self) -> Dict[str, Any]:
        return contract_terms(self)


def risk_for_contract(is_hard: bool) -> str:
    return RISK_HARD if is_hard else RISK_STANDARD


def fee_for_contract(is_hard: bool, rules_catalog: Optional[Mapping[str, Any]] = None) -> int:
    ledger = (rules_catalog or {}).get("ledger", {}) if isinstance(rules_catalog, Mapping) else {}
    if is_hard:
        return int(ledger.get("hard_fee", HARD_FEE))
    return int(ledger.get("standard_fee", STANDARD_FEE))


def optional_bonus_for_outcome(
    objectives_complete: bool,
    extracted: bool,
    optional_complete: bool,
    rules_catalog: Optional[Mapping[str, Any]] = None,
) -> int:
    if not (objectives_complete and extracted and optional_complete):
        return 0
    ledger = (rules_catalog or {}).get("ledger", {}) if isinstance(rules_catalog, Mapping) else {}
    return int(ledger.get("optional_bonus", OPTIONAL_BONUS))


def hard_modifiers_for_contract(
    is_hard: bool, rules_catalog: Optional[Mapping[str, Any]] = None
) -> List[str]:
    if not is_hard:
        return []
    if isinstance(rules_catalog, Mapping):
        modifiers = rules_catalog.get("hard_modifiers")
        if isinstance(modifiers, (list, tuple)) and modifiers:
            return [str(item) for item in modifiers]
    return list(DEFAULT_HARD_MODIFIERS)


def intel_for_contract(
    is_hard: bool,
    mission_intel: str = "",
    rules_catalog: Optional[Mapping[str, Any]] = None,
) -> str:
    if mission_intel.strip():
        return mission_intel.strip()
    if not is_hard:
        return STANDARD_INTEL_TEXT
    modifiers = hard_modifiers_for_contract(True, rules_catalog)
    labels = [modifier.replace("_", " ") for modifier in modifiers]
    return "Hard: " + ", ".join(labels) + "."


def _contract_field(source: Any, names: Sequence[str], default: Any = None) -> Any:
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


def contract_terms(
    contract: Any,
    mission: Optional[Mapping[str, Any]] = None,
    rules_catalog: Optional[Mapping[str, Any]] = None,
) -> Dict[str, Any]:
    """Build transparent upfront contract terms (risk, fee, optional, intel)."""
    is_hard = bool(_contract_field(contract, ("is_hard", "hard"), False))
    mission_map = mission if isinstance(mission, Mapping) else {}
    base_fee = fee_for_contract(is_hard, rules_catalog)
    optional_bonus = optional_bonus_for_outcome(True, True, True, rules_catalog)
    mission_id = str(
        _contract_field(contract, ("mission_id",), mission_map.get("id", "")) or ""
    )
    contract_id = str(_contract_field(contract, ("id", "contract_id"), mission_id) or mission_id)
    era_id = str(
        _contract_field(contract, ("era", "era_id"), mission_map.get("era", ACTIVE_ERA))
        or ACTIVE_ERA
    )
    player_side = str(
        _contract_field(contract, ("player_side", "side"), DEFAULT_PLAYER_SIDE)
        or DEFAULT_PLAYER_SIDE
    )
    mission_intel = str(
        mission_map.get("hard_intel" if is_hard else "intel", "")
        or mission_map.get("intel", "")
        or ""
    )
    if not mission_intel:
        mission_intel = str(_contract_field(contract, "intel", "") or "")
    optional_label = str(
        mission_map.get("optional_label", "")
        or _contract_field(contract, ("optional_label",), "")
        or "optional objective"
    )
    mission_name = str(mission_map.get("name", "") or "").strip()
    label_text = mission_name or str(
        _contract_field(contract, ("label", "name"), "") or ""
    ).strip() or mission_id
    era_time = str(
        _contract_field(contract, ("era_time",), "")
        or mission_map.get("time_of_day", "")
        or ""
    )
    location = str(
        _contract_field(contract, ("location",), "")
        or mission_map.get("site_id", mission_map.get("map_id", ""))
        or ""
    )
    return {
        "contract_id": contract_id,
        "mission_id": mission_id,
        "label": label_text,
        "era_id": era_id,
        "player_side": player_side,
        "risk": risk_for_contract(is_hard),
        "is_hard": is_hard,
        "fee": base_fee,
        "base_fee": base_fee,
        "optional_bonus": optional_bonus,
        "optional_label": optional_label,
        "intel": intel_for_contract(is_hard, mission_intel, rules_catalog),
        "hard_modifiers": hard_modifiers_for_contract(is_hard, rules_catalog),
        "era_time": era_time,
        "location": location,
    }


def _unique_mission_ids(mission_ids: Optional[Iterable[str]]) -> List[str]:
    if mission_ids is None:
        return []
    pool: List[str] = []
    for raw in mission_ids:
        mission_id = str(raw)
        if mission_id and mission_id not in pool:
            pool.append(mission_id)
    return pool


def _unique_sides(sides: Optional[Sequence[str]], era: str) -> List[str]:
    if sides is None:
        if era == ACTIVE_ERA:
            return list(PLAYER_SIDES)
        return [DEFAULT_PLAYER_SIDE]
    pool: List[str] = []
    for raw in sides:
        side = str(raw)
        if side and (era != ACTIVE_ERA or side in PLAYER_SIDES) and side not in pool:
            pool.append(side)
    return pool


def generate_offering(
    seed_value: int = 1916,
    era: str = "",
    count: int = -1,
    mission_ids: Optional[Sequence[str]] = None,
    player_sides: Optional[Sequence[str]] = None,
    rules_catalog: Optional[Mapping[str, Any]] = None,
) -> List[ContractOption]:
    """Generate 2-3 deterministic transparent contract options."""
    resolved_era = (era or "").strip() or ACTIVE_ERA
    rng = SplitMix64(int(seed_value))
    n = count
    if n < 0:
        n = MIN_OFFERING_OPTIONS + rng.below(MAX_OFFERING_OPTIONS - MIN_OFFERING_OPTIONS + 1)
    n = max(MIN_OFFERING_OPTIONS, min(MAX_OFFERING_OPTIONS, n))
    pool = _unique_mission_ids(mission_ids)
    if len(pool) >= MIN_OFFERING_OPTIONS:
        n = min(n, len(pool))
    rng.shuffle(pool)
    side_pool = _unique_sides(player_sides, resolved_era)
    if not side_pool:
        side_pool = [DEFAULT_PLAYER_SIDE]
    if len(side_pool) > 1:
        rng.shuffle(side_pool)
    options: List[ContractOption] = []
    used_ids: set[str] = set()
    for index in range(n):
        is_hard = (float(rng.below(100)) / 100.0) < HARD_CONTRACT_CHANCE
        mission_id: Optional[str] = None
        if pool:
            mission_id = pool[index % len(pool)]
        option_id = f"contract_{index}"
        if mission_id is not None:
            option_id = mission_id if mission_id not in used_ids else f"{mission_id}_{index + 1}"
        used_ids.add(option_id)
        player_side = side_pool[index % len(side_pool)]
        options.append(
            ContractOption(
                id=option_id,
                era=resolved_era,
                is_hard=is_hard,
                mission_id=mission_id,
                player_side=player_side,
                risk=risk_for_contract(is_hard),
                intel=intel_for_contract(is_hard, "", rules_catalog),
                base_fee=fee_for_contract(is_hard, rules_catalog),
                optional_bonus=optional_bonus_for_outcome(True, True, True, rules_catalog),
                hard_modifiers=hard_modifiers_for_contract(is_hard, rules_catalog),
                label=mission_id or option_id,
            )
        )
    return options


def _roster_size(company_or_roster: Any) -> int:
    if isinstance(company_or_roster, Mapping):
        roster = company_or_roster.get("roster", [])
    elif hasattr(company_or_roster, "roster"):
        roster = getattr(company_or_roster, "roster")
    elif hasattr(company_or_roster, "mercs"):
        roster = getattr(company_or_roster, "mercs")
    else:
        roster = company_or_roster or []
    try:
        return len(roster)
    except TypeError:
        return 0


class DeploymentManager:
    """Transparent single-order deployment state machine (host authoritative)."""

    def __init__(self) -> None:
        self.state = ContractState.OFFERED
        self.selected: Optional[ContractOption] = None
        self.all_players_locked = False

    def set_all_players_locked(self, locked: bool) -> None:
        self.all_players_locked = bool(locked)

    def select_contract(self, option: Optional[ContractOption], roster: Any) -> bool:
        if option is None:
            return False
        if option.player_side not in ("", *PLAYER_SIDES):
            return False
        if _roster_size(roster) == 0:
            return False
        if self.state not in (ContractState.OFFERED, ContractState.LOCKING):
            return False
        self.selected = option
        self.state = ContractState.LOCKING
        return True

    def lock_in(self, contract_id: str, roster: Any) -> bool:
        if self.selected is None or self.selected.id != contract_id:
            return False
        if _roster_size(roster) == 0:
            return False
        self.state = ContractState.LOCKING
        return True

    def start_deployment(self, contract_id: str, roster: Any) -> bool:
        if self.selected is None or self.selected.id != contract_id:
            return False
        if not self.all_players_locked:
            return False
        if _roster_size(roster) == 0:
            return False
        if self.state != ContractState.LOCKING:
            return False
        self.state = ContractState.DEPLOYED
        return True

    def finalize_rewards(self, success: bool) -> Dict[str, object]:
        if self.state != ContractState.DEPLOYED:
            return {"applied": False, "reason": "not_deployed"}
        self.state = ContractState.COMPLETED if success else ContractState.ABORTED
        if not success:
            return {
                "applied": True,
                "success": False,
                "fee": 0,
                "optional_bonus": 0,
                "payout": 0,
            }
        fee = self.selected.fee() if self.selected is not None else 0
        return {
            "applied": True,
            "success": True,
            "fee": fee,
            "optional_bonus": 0,
            "payout": fee,
        }

    def abort_unresolved(self) -> bool:
        self.state = ContractState.ABORTED
        return True
