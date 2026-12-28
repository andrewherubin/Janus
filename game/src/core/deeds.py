"""Pure deeds, Legend eligibility, pensions and retirement keepsake rules.

Shared across eras: era packs bind their mission and Section Work event kinds to
the 13 shared deed ids through ``mission_bindings`` or declare era-local deeds.
"""

from __future__ import annotations

from dataclasses import dataclass
from typing import Any, Dict, Iterable, List, Mapping, Optional, Sequence

from core.mercenary import Mercenary
from core.recruitment import SplitMix64, seed_for

LEGEND_MIN_EXTRACTIONS = 3
LEGEND_MIN_DISTINCT_DEEDS = 3
LEGEND_MIN_NOTABLE_DEEDS = 1
REMARKABLE_MIN_EXTRACTIONS = 2
REMARKABLE_MIN_DISTINCT_DEEDS = 2
VETERAN_MIN_EXTRACTIONS = 1

VETERAN_PENSION_CAP = 40
VETERAN_PER_EXTRA_AFTER_FIRST = 10
VETERAN_PER_HARD_EXTRACTION = 10

LEGEND_PENSION_BASE = 40
LEGEND_PENSION_PER_EXTRACTION = 15
LEGEND_PENSION_PER_HARD = 10
LEGEND_PENSION_PER_DEED = 5
LEGEND_PENSION_CAP = 150

KEEPSAKES = (
    "engraved_pocket_watch",
    "silk_section_scarf",
    "regimental_cufflinks",
    "brass_trench_lighter",
)

LEGEND_TIER_NONE = "NONE"
LEGEND_TIER_VETERAN = "VETERAN"
LEGEND_TIER_REMARKABLE = "REMARKABLE"
LEGEND_TIER_ELECT = "LEGEND-ELECT"


@dataclass(frozen=True)
class DeedDef:
    deed_id: str
    label: str
    description: str
    notable: bool
    solo: bool
    coop_only: bool

    @property
    def id(self) -> str:
        return self.deed_id

    def to_dict(self) -> Dict[str, Any]:
        return {
            "label": self.label,
            "description": self.description,
            "notable": self.notable,
            "solo": self.solo,
            "coop_only": self.coop_only,
        }


DEFAULT_DEED_ROWS = (
    (
        "took_strongpoint",
        "Took the Strongpoint",
        "Assault: capture the strongpoint objective and extract alive.",
        False,
        True,
        False,
    ),
    (
        "bombed_dugout",
        "Bombed the Dugout",
        "Assault: bomb the dugout objective and extract alive.",
        False,
        True,
        False,
    ),
    (
        "held_the_line",
        "Held the Line",
        "Defense: complete all holds and extract alive.",
        False,
        True,
        False,
    ),
    (
        "repelled_the_wave",
        "Repelled the Wave",
        "Defense: repel a counterattack wave and extract alive.",
        False,
        True,
        False,
    ),
    (
        "stopped_the_patrol",
        "Stopped the Patrol",
        "Defense: stop the opposing patrol event and extract alive.",
        False,
        True,
        False,
    ),
    (
        "recovered_orders",
        "Recovered the Orders",
        "Assault optional objective and extract alive.",
        True,
        True,
        False,
    ),
    (
        "reported_lanes",
        "Reported the Lanes",
        "Defense optional objective and extract alive.",
        True,
        True,
        False,
    ),
    (
        "hard_extraction",
        "Hard Extraction",
        "Hard contract, objectives complete and extract alive.",
        True,
        True,
        False,
    ),
    (
        "wire_under_fire",
        "Cut Wire Under Fire",
        "Cut wire while exposed or under fire and extract alive.",
        True,
        True,
        False,
    ),
    (
        "brought_home",
        "Brought Home",
        "Extracted alive after being downed; adds a scar.",
        True,
        True,
        False,
    ),
    (
        "flawless_hold",
        "Flawless Hold",
        "Hard defense, objectives complete, no downs, no lane breach, all waves repelled and extract alive.",
        True,
        True,
        False,
    ),
    (
        "saved_ally",
        "Brought Them Back",
        "Co-op: revive a downed ally.",
        True,
        False,
        True,
    ),
    (
        "no_one_left_behind",
        "No One Left Behind",
        "Co-op with at least two players: all living section members extract together.",
        True,
        False,
        True,
    ),
)

DEEDS: Dict[str, DeedDef] = {
    row[0]: DeedDef(row[0], row[1], row[2], row[3], row[4], row[5])
    for row in DEFAULT_DEED_ROWS
}
DEED_IDS = tuple(DEEDS.keys())

# Canonical event kinds emitted by normalized mission results and Section Work.
DEFAULT_EVENT_BINDINGS: Dict[str, str] = {
    "strongpoint_captured": "took_strongpoint",
    "dugout_bombed": "bombed_dugout",
    "line_held": "held_the_line",
    "repelled_the_wave": "repelled_the_wave",
    "stopped_the_patrol": "stopped_the_patrol",
    "orders_recovered": "recovered_orders",
    "lanes_reported": "reported_lanes",
    "wire_under_fire": "wire_under_fire",
    "brought_home": "brought_home",
    "flawless_hold": "flawless_hold",
    "ally_revived": "saved_ally",
    "saved_ally": "saved_ally",
    "section_extracted_together": "no_one_left_behind",
    "no_one_left_behind": "no_one_left_behind",
    "hard_extraction": "hard_extraction",
}


def _deeds_map(catalog: Optional[Any]) -> Dict[str, DeedDef]:
    if catalog is None:
        return dict(DEEDS)
    if isinstance(catalog, Mapping) and "deeds" in catalog and isinstance(catalog["deeds"], Mapping):
        raw = catalog["deeds"]
    elif isinstance(catalog, Mapping):
        raw = catalog
    else:
        return dict(DEEDS)
    result: Dict[str, DeedDef] = {}
    for deed_id, entry in raw.items():
        if isinstance(entry, DeedDef):
            result[str(deed_id)] = entry
            continue
        if not isinstance(entry, Mapping):
            continue
        result[str(deed_id)] = DeedDef(
            deed_id=str(deed_id),
            label=str(entry.get("label", "")),
            description=str(entry.get("description", "")),
            notable=bool(entry.get("notable", False)),
            solo=bool(entry.get("solo", True)),
            coop_only=bool(entry.get("coop_only", False)),
        )
    return result or dict(DEEDS)


def distinct_deed_ids(merc: Mercenary) -> List[str]:
    seen: List[str] = []
    for entry in merc.deeds:
        if entry.deed_id not in seen:
            seen.append(entry.deed_id)
    return seen


def distinct_deeds(merc: Mercenary) -> List[str]:
    return distinct_deed_ids(merc)


def notable_deed_ids(merc: Mercenary, deed_catalog: Optional[Any] = None) -> List[str]:
    deeds = _deeds_map(deed_catalog)
    return [
        deed_id
        for deed_id in distinct_deed_ids(merc)
        if deeds.get(deed_id) is not None and deeds[deed_id].notable
    ]


def _normalize_bindings(
    mission_bindings: Optional[Mapping[str, Any]],
) -> Dict[str, List[str]]:
    bindings: Dict[str, List[str]] = {}
    if not mission_bindings:
        return bindings
    for event_kind, deed_value in mission_bindings.items():
        if isinstance(deed_value, str):
            bindings[str(event_kind)] = [deed_value]
        elif isinstance(deed_value, (list, tuple)):
            bindings[str(event_kind)] = [str(item) for item in deed_value if isinstance(item, str)]
    return bindings


def _extract_events(value: Any) -> List[str]:
    if value is None:
        return []
    if isinstance(value, str):
        return [value]
    if isinstance(value, Mapping):
        return [str(key) for key, active in value.items() if active]
    if isinstance(value, Iterable):
        return [str(item) for item in value if isinstance(item, str)]
    return []


def derive_deeds(
    outcome_events: Any = None,
    mission_bindings: Optional[Mapping[str, Any]] = None,
    *,
    objectives_completed: Optional[bool] = None,
    extracted: Optional[bool] = None,
    optional_complete: Optional[bool] = None,
    downed: Optional[bool] = None,
    hard: Optional[bool] = None,
    killed: Optional[bool] = None,
    mission_kind: Optional[str] = None,
    player_count: int = 1,
    no_lane_breach: Optional[bool] = None,
    all_waves_repelled: Optional[bool] = None,
    deed_catalog: Optional[Any] = None,
    **extra_events: Any,
) -> List[str]:
    """Derive shared deed ids from outcome facts and event kinds.

    ``outcome_events`` may be a list/set of event kinds or a mapping holding
    outcome facts (``extracted``, ``objectives_completed``, ``downed``, ...)
    plus an ``events`` list. ``mission_bindings`` maps era event kinds to deed
    ids (string or list of strings). Fatal or non-extracted outcomes award no
    deeds. Co-op-only deeds require ``player_count >= 2``.
    """
    facts: Dict[str, Any] = {}
    events_raw: Any = outcome_events
    if isinstance(outcome_events, Mapping):
        facts = dict(outcome_events)
        events_raw = facts.get("events", facts.get("deeds_events", []))
    events = _extract_events(events_raw)
    for key, active in extra_events.items():
        if active:
            events.append(key)

    if extracted is None:
        extracted = facts.get("extracted", True)
    if killed is None:
        killed = bool(facts.get("killed", False) or facts.get("left_behind", False))
    if objectives_completed is None:
        objectives_completed = facts.get(
            "objectives_completed", facts.get("objectives_complete", True)
        )
    if optional_complete is None:
        optional_complete = facts.get(
            "optional_complete",
            facts.get("optional_done", facts.get("optional_objectives_complete", False)),
        )
    if downed is None:
        downed = bool(facts.get("downed", False))
    if hard is None:
        hard = bool(facts.get("hard", facts.get("is_hard", False)))
    if mission_kind is None:
        mission_kind = facts.get("mission_kind", facts.get("kind"))
    if not player_count:
        player_count = int(facts.get("player_count", 1) or 1)
    if no_lane_breach is None:
        no_lane_breach = bool(
            facts.get("no_lane_breach", facts.get("no_breach", False))
            or "no_breach" in events
            or "no_lane_breach" in events
        )
    if all_waves_repelled is None:
        all_waves_repelled = bool(
            facts.get("all_waves_repelled", False) or "all_waves_repelled" in events
        )

    if killed or not extracted:
        return []

    deeds_lookup = _deeds_map(deed_catalog)
    bindings = dict(DEFAULT_EVENT_BINDINGS)
    bindings.update(_normalize_bindings(mission_bindings))
    event_set = set(events)
    deed_ids: List[str] = []

    def add(deed_id: str) -> None:
        defn = deeds_lookup.get(deed_id)
        if defn is None:
            return
        if defn.coop_only and player_count < 2:
            return
        if deed_id not in deed_ids:
            deed_ids.append(deed_id)

    if objectives_completed:
        kind = str(mission_kind or "").lower()
        if kind == "assault":
            add("took_strongpoint")
            add("bombed_dugout")
            if optional_complete or "orders_recovered" in event_set or "recovered_orders" in event_set:
                add("recovered_orders")
        elif kind == "defense":
            add("held_the_line")
            if optional_complete or "lanes_reported" in event_set or "reported_lanes" in event_set:
                add("reported_lanes")
            if "repelled_the_wave" in event_set or "wave_repelled" in event_set:
                add("repelled_the_wave")
            if "stopped_the_patrol" in event_set or "patrol_stopped" in event_set:
                add("stopped_the_patrol")
            if hard and not downed and no_lane_breach and all_waves_repelled:
                add("flawless_hold")
        if hard:
            add("hard_extraction")
        if event_set & {"wire_under_fire", "cut_wire_under_fire"}:
            add("wire_under_fire")
        if "flawless_hold" in event_set and hard and not downed:
            add("flawless_hold")

    for event_name in sorted(event_set):
        mapped = bindings.get(event_name)
        if mapped is None:
            continue
        if isinstance(mapped, str):
            mapped_list = [mapped]
        else:
            mapped_list = list(mapped)
        for deed_id in mapped_list:
            # Bound mission deeds require objectives complete unless already
            # covered by the explicit brought_home exception below.
            if deed_id == "brought_home":
                if downed or "brought_home" in event_set:
                    add(deed_id)
                continue
            if objectives_completed or event_name in ("brought_home",):
                add(deed_id)

    if downed or "brought_home" in event_set:
        add("brought_home")

    return deed_ids


def legend_tier(merc: Mercenary, rules: Optional[Mapping[str, Any]] = None) -> str:
    thresholds = (rules or {}).get("deeds", {}) if isinstance(rules, Mapping) else {}
    min_extractions = int(thresholds.get("legend_min_extractions", LEGEND_MIN_EXTRACTIONS))
    min_deeds = int(thresholds.get("legend_min_distinct_deeds", LEGEND_MIN_DISTINCT_DEEDS))
    min_notable = int(thresholds.get("legend_min_notable_deeds", LEGEND_MIN_NOTABLE_DEEDS))
    remarkable_extractions = int(
        thresholds.get("remarkable_min_extractions", REMARKABLE_MIN_EXTRACTIONS)
    )
    remarkable_deeds = int(
        thresholds.get("remarkable_min_distinct_deeds", REMARKABLE_MIN_DISTINCT_DEEDS)
    )
    extracted = merc.record.extracted
    deeds = distinct_deed_ids(merc)
    notable = [
        deed_id
        for deed_id in deeds
        if DEEDS.get(deed_id) is not None and DEEDS[deed_id].notable
    ]
    if extracted >= min_extractions and len(deeds) >= min_deeds and len(notable) >= min_notable:
        return LEGEND_TIER_ELECT
    if extracted >= remarkable_extractions and len(deeds) >= remarkable_deeds:
        return LEGEND_TIER_REMARKABLE
    if extracted >= int(thresholds.get("veteran_min_extractions", VETERAN_MIN_EXTRACTIONS)):
        return LEGEND_TIER_VETERAN
    return LEGEND_TIER_NONE


def is_legend_eligible(merc: Mercenary, rules: Optional[Mapping[str, Any]] = None) -> bool:
    return legend_tier(merc, rules) == LEGEND_TIER_ELECT


def veteran_pension(merc: Mercenary, rules: Optional[Mapping[str, Any]] = None) -> int:
    extracted = merc.record.extracted
    if extracted < 1:
        return 0
    block = ((rules or {}).get("pensions", {}) or {}).get("veteran", {})
    cap = int(block.get("cap", VETERAN_PENSION_CAP))
    per_extra = int(block.get("per_extra_after_first", VETERAN_PER_EXTRA_AFTER_FIRST))
    per_hard = int(block.get("per_hard_extraction", VETERAN_PER_HARD_EXTRACTION))
    uncapped = per_extra * (extracted - 1) + per_hard * merc.record.hard_extracted
    return max(0, min(cap, uncapped))


def legend_pension(merc: Mercenary, rules: Optional[Mapping[str, Any]] = None) -> int:
    if not is_legend_eligible(merc, rules):
        return 0
    block = ((rules or {}).get("pensions", {}) or {}).get("legend", {})
    base = int(block.get("base", LEGEND_PENSION_BASE))
    per_extraction = int(block.get("per_extraction", LEGEND_PENSION_PER_EXTRACTION))
    per_hard = int(block.get("per_hard_extraction", LEGEND_PENSION_PER_HARD))
    per_deed = int(block.get("per_distinct_deed", LEGEND_PENSION_PER_DEED))
    cap = int(block.get("cap", LEGEND_PENSION_CAP))
    uncapped = (
        base
        + per_extraction * merc.record.extracted
        + per_hard * merc.record.hard_extracted
        + per_deed * len(distinct_deed_ids(merc))
    )
    return max(0, min(cap, uncapped))


def legend_checklist(
    merc: Mercenary,
    rules: Optional[Mapping[str, Any]] = None,
    deed_catalog: Optional[Any] = None,
) -> Dict[str, Any]:
    thresholds = (rules or {}).get("deeds", {}) if isinstance(rules, Mapping) else {}
    extractions_target = int(thresholds.get("legend_min_extractions", LEGEND_MIN_EXTRACTIONS))
    deeds_target = int(thresholds.get("legend_min_distinct_deeds", LEGEND_MIN_DISTINCT_DEEDS))
    notable_target = int(thresholds.get("legend_min_notable_deeds", LEGEND_MIN_NOTABLE_DEEDS))
    extracted = merc.record.extracted
    deed_ids = distinct_deed_ids(merc)
    deeds_lookup = _deeds_map(deed_catalog)
    notable = [
        deed_id
        for deed_id in deed_ids
        if deeds_lookup.get(deed_id) is not None and deeds_lookup[deed_id].notable
    ]
    extractions_complete = extracted >= extractions_target
    deeds_complete = len(deed_ids) >= deeds_target
    notable_complete = len(notable) >= notable_target
    complete = extractions_complete and deeds_complete and notable_complete
    next_needed = ""
    if not extractions_complete:
        next_needed = f"{extractions_target - extracted} more extraction(s)"
    elif not deeds_complete:
        next_needed = f"{deeds_target - len(deed_ids)} more distinct deed(s)"
    elif not notable_complete:
        next_needed = f"{notable_target - len(notable)} more notable deed(s)"
    return {
        "extractions": extracted,
        "extractions_target": extractions_target,
        "extractions_complete": extractions_complete,
        "distinct_deeds": len(deed_ids),
        "distinct_deeds_target": deeds_target,
        "distinct_deeds_complete": deeds_complete,
        "notable_deeds": len(notable),
        "notable_deeds_target": notable_target,
        "notable_complete": notable_complete,
        "hard_extractions": merc.record.hard_extracted,
        "complete": complete,
        "eligible": complete,
        "tier": legend_tier(merc, rules),
        "next": next_needed,
    }


def keepsake_for(
    merc_or_uuid: Any,
    seed: Any = 0,
    keepsakes: Optional[Sequence[str]] = None,
) -> str:
    if isinstance(merc_or_uuid, Mercenary):
        uuid_value = merc_or_uuid.uuid
    elif hasattr(merc_or_uuid, "uuid"):
        uuid_value = str(merc_or_uuid.uuid)
    else:
        uuid_value = str(merc_or_uuid)
    if hasattr(seed, "seed"):
        seed_value = int(seed.seed)
    else:
        seed_value = int(seed or 0)
    pool = list(keepsakes) if keepsakes is not None else list(KEEPSAKES)
    if not pool:
        raise ValueError("keepsake pool must be non-empty")
    rng = SplitMix64(seed_for(seed_value, "keepsake", uuid_value))
    return str(rng.choice(pool))
