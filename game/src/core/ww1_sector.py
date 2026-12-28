"""Deterministic WW1 trench sector and mission rules (pure rules, stdlib only).

Models the shared Ancre/Juniper pocket from either playable side: phase clock,
creeping barrage schedule, wire gaps, trench node and strongpoint capture,
dugout charges, counterattack waves, relief handover and compact snapshots.
"""

from __future__ import annotations

import math
from dataclasses import dataclass, field
from typing import Any, Dict, List, Mapping, Optional, Sequence, Tuple

SIDES = ("british_commonwealth", "german_empire")
MISSION_KINDS = ("assault", "defense")
PHASES = ("prep", "barrage", "assault", "consolidate", "counterattack", "relief")
NODE_KINDS = (
    "fire_bay",
    "traverse",
    "strongpoint",
    "support_trench",
    "communication_trench",
    "dugout",
    "listening_post",
    "front_line",
    "rear_staging",
)
WIRE_GAP_KINDS = ("shell_cut", "intact")
LANE_KINDS = ("communication_trench", "sap", "crater_route")
OBJECTIVE_KINDS = ("clear_node", "capture_strongpoint", "bomb_dugout", "hold_node")
SIDE_SELECTORS = ("own", "enemy")
ACTION_ALLOWED_PHASES = ("barrage", "assault", "consolidate", "counterattack")

EPS = 1e-9
MASK64 = (1 << 64) - 1


def _finite(value: Any, label: str) -> float:
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        raise ValueError(f"{label} must be numeric")
    number = float(value)
    if not math.isfinite(number):
        raise ValueError(f"{label} must be finite")
    return number


def _positive(value: Any, label: str) -> float:
    number = _finite(value, label)
    if number <= 0.0:
        raise ValueError(f"{label} must be positive")
    return number


def _non_negative(value: Any, label: str) -> float:
    number = _finite(value, label)
    if number < 0.0:
        raise ValueError(f"{label} must be non-negative")
    return number


@dataclass
class DeterministicRng:
    """Compact SplitMix64 generator with a single-integer snapshot state."""

    state: int = 0

    def __post_init__(self) -> None:
        self.state = int(self.state) & MASK64

    def next_u64(self) -> int:
        self.state = (self.state + 0x9E3779B97F4A7C15) & MASK64
        z = self.state
        z = ((z ^ (z >> 30)) * 0xBF58476D1CE4E5B9) & MASK64
        z = ((z ^ (z >> 27)) * 0x94D049BB133111EB) & MASK64
        return (z ^ (z >> 31)) & MASK64

    def random(self) -> float:
        return (self.next_u64() >> 11) / float(1 << 53)

    def randrange(self, stop: int) -> int:
        if isinstance(stop, bool) or not isinstance(stop, int) or stop <= 0:
            raise ValueError("randrange stop must be a positive integer")
        return self.next_u64() % stop

    def choice(self, sequence: Sequence[Any]) -> Any:
        if not sequence:
            raise ValueError("cannot choose from an empty sequence")
        return sequence[self.randrange(len(sequence))]


@dataclass(frozen=True)
class TrenchNode:
    id: str
    role: str
    side: str
    kind: str
    pos: Tuple[float, float]
    yaw: float
    radius_m: float
    defenders: int
    clear_seconds: float
    capture_seconds: float


@dataclass(frozen=True)
class WireBelt:
    id: str
    role: str
    side: str
    gap_kind: str
    cut_seconds: float
    depth_m: float
    polyline: Tuple[Tuple[float, float], ...]


@dataclass(frozen=True)
class DugoutDef:
    id: str
    role: str
    side: str
    node_role: str
    entry_pos: Tuple[float, float]
    plant_seconds: float
    fuse_seconds: float
    occupants: int


@dataclass(frozen=True)
class SpawnLane:
    id: str
    role: str
    side: str
    kind: str
    pos: Tuple[float, float]
    yaw: float


@dataclass(frozen=True)
class CraterLane:
    id: str
    start: Tuple[float, float]
    end: Tuple[float, float]
    crater_count: int
    flare_exposure: float


@dataclass(frozen=True)
class Landmark:
    id: str
    kind: str
    pos: Tuple[float, float]


@dataclass(frozen=True)
class SectorDefinition:
    id: str
    map_id: str
    label: str
    anchor_side: str
    sides: Tuple[str, ...]
    sector_size_m: float
    frontage_m: float
    depth_m: float
    nominal_pocket_m: float
    nodes: Tuple[TrenchNode, ...]
    links: Tuple[Tuple[str, str], ...]
    wires: Tuple[WireBelt, ...]
    dugouts: Tuple[DugoutDef, ...]
    lanes: Tuple[SpawnLane, ...]
    crater_lanes: Tuple[CraterLane, ...]
    landmarks: Tuple[Landmark, ...]
    _nodes_by_id: Dict[str, TrenchNode] = field(default_factory=dict, repr=False)
    _nodes_by_role_side: Dict[Tuple[str, str], TrenchNode] = field(default_factory=dict, repr=False)
    _dugouts_by_id: Dict[str, DugoutDef] = field(default_factory=dict, repr=False)
    _dugouts_by_role_side: Dict[Tuple[str, str], DugoutDef] = field(default_factory=dict, repr=False)
    _lanes_by_role_side: Dict[Tuple[str, str], SpawnLane] = field(default_factory=dict, repr=False)

    def __post_init__(self) -> None:
        object.__setattr__(self, "_nodes_by_id", {node.id: node for node in self.nodes})
        object.__setattr__(
            self, "_nodes_by_role_side", {(node.role, node.side): node for node in self.nodes}
        )
        object.__setattr__(self, "_dugouts_by_id", {dugout.id: dugout for dugout in self.dugouts})
        object.__setattr__(
            self,
            "_dugouts_by_role_side",
            {(dugout.role, dugout.side): dugout for dugout in self.dugouts},
        )
        object.__setattr__(
            self, "_lanes_by_role_side", {(lane.role, lane.side): lane for lane in self.lanes}
        )

    def node_by_id(self, node_id: str) -> TrenchNode:
        node = self._nodes_by_id.get(node_id)
        if node is None:
            raise ValueError(f"unknown trench node id: {node_id!r}")
        return node

    def node_for(self, role: str, side: str) -> TrenchNode:
        node = self._nodes_by_role_side.get((role, side))
        if node is None:
            raise ValueError(f"no trench node for role {role!r} on side {side!r}")
        return node

    def dugout_by_id(self, dugout_id: str) -> DugoutDef:
        dugout = self._dugouts_by_id.get(dugout_id)
        if dugout is None:
            raise ValueError(f"unknown dugout id: {dugout_id!r}")
        return dugout

    def dugout_for(self, role: str, side: str) -> DugoutDef:
        dugout = self._dugouts_by_role_side.get((role, side))
        if dugout is None:
            raise ValueError(f"no dugout for role {role!r} on side {side!r}")
        return dugout

    def wire_by_id(self, wire_id: str) -> WireBelt:
        for wire in self.wires:
            if wire.id == wire_id:
                return wire
        raise ValueError(f"unknown wire id: {wire_id!r}")

    def wires_for_side(self, side: str) -> Tuple[WireBelt, ...]:
        return tuple(wire for wire in self.wires if wire.side == side)

    def lane_for(self, role: str, side: str) -> SpawnLane:
        lane = self._lanes_by_role_side.get((role, side))
        if lane is None:
            raise ValueError(f"no spawn lane for role {role!r} on side {side!r}")
        return lane


@dataclass(frozen=True)
class MissionObjectiveDef:
    kind: str
    role: str
    side_selector: str


@dataclass(frozen=True)
class WaveSpec:
    delay_seconds: float
    size: int
    repel_seconds: float
    lane_roles: Tuple[str, ...]


@dataclass(frozen=True)
class PhaseSpec:
    phase: str
    duration_seconds: Optional[float] = None
    trigger: Optional[str] = None
    max_seconds: Optional[float] = None
    warning_seconds: float = 0.0
    waves: Tuple[WaveSpec, ...] = ()


@dataclass(frozen=True)
class BarrageHold:
    at_m: float
    hold_seconds: float


@dataclass(frozen=True)
class BarrageSpec:
    start_ahead_m: float
    speed_mps: float
    safety_margin_m: float
    lift_offset_seconds: float = 0.0
    holds: Tuple[BarrageHold, ...] = ()


@dataclass(frozen=True)
class MissionDefinition:
    id: str
    name: str
    kind: str
    sector_id: str
    side_selectable: bool
    player_sides: Tuple[str, ...]
    anchor_side: str
    time_of_day: str
    weather: str
    time_limit_seconds: float
    spawn_role: str
    relief_anchor_role: str
    relief_anchor_selector: str
    extraction_anchor_role: str
    extraction_anchor_selector: str
    extraction_radius_m: float
    extraction_label: str
    objectives: Tuple[MissionObjectiveDef, ...]
    phase_plan: Tuple[PhaseSpec, ...]
    barrage: Optional[BarrageSpec] = None


def _point(raw: Any) -> Tuple[float, float]:
    return (_finite(raw[0], "point x"), _finite(raw[1], "point z"))


def sector_from_data(data: Mapping[str, Any]) -> SectorDefinition:
    """Parse a validated sector mapping into immutable definitions."""
    nodes = tuple(
        TrenchNode(
            id=str(raw["id"]),
            role=str(raw["role"]),
            side=str(raw["side"]),
            kind=str(raw["kind"]),
            pos=_point(raw["pos"]),
            yaw=_finite(raw.get("yaw", 0.0), "node yaw"),
            radius_m=_positive(raw.get("radius_m", 1.0), "node radius_m"),
            defenders=int(raw.get("defenders", 0)),
            clear_seconds=_non_negative(raw.get("clear_seconds", 0.0), "node clear_seconds"),
            capture_seconds=_non_negative(raw.get("capture_seconds", 0.0), "node capture_seconds"),
        )
        for raw in data["trench_nodes"]
    )
    wires = tuple(
        WireBelt(
            id=str(raw["id"]),
            role=str(raw["role"]),
            side=str(raw["side"]),
            gap_kind=str(raw["gap_kind"]),
            cut_seconds=_positive(raw["cut_seconds"], "wire cut_seconds"),
            depth_m=_positive(raw["depth_m"], "wire depth_m"),
            polyline=tuple(_point(point) for point in raw["polyline"]),
        )
        for raw in data["wire_belts"]
    )
    dugouts = tuple(
        DugoutDef(
            id=str(raw["id"]),
            role=str(raw["role"]),
            side=str(raw["side"]),
            node_role=str(raw["node_role"]),
            entry_pos=_point(raw["entry_pos"]),
            plant_seconds=_positive(raw["plant_seconds"], "dugout plant_seconds"),
            fuse_seconds=_positive(raw["fuse_seconds"], "dugout fuse_seconds"),
            occupants=int(raw.get("occupants", 0)),
        )
        for raw in data.get("dugouts", [])
    )
    lanes = tuple(
        SpawnLane(
            id=str(raw["id"]),
            role=str(raw["role"]),
            side=str(raw["side"]),
            kind=str(raw["kind"]),
            pos=_point(raw["pos"]),
            yaw=_finite(raw.get("yaw", 0.0), "lane yaw"),
        )
        for raw in data.get("spawn_lanes", [])
    )
    crater_lanes = tuple(
        CraterLane(
            id=str(raw["id"]),
            start=_point(raw["from"]),
            end=_point(raw["to"]),
            crater_count=int(raw.get("crater_count", 0)),
            flare_exposure=_finite(raw.get("flare_exposure", 0.0), "flare_exposure"),
        )
        for raw in data.get("crater_lanes", [])
    )
    landmarks = tuple(
        Landmark(id=str(raw["id"]), kind=str(raw["kind"]), pos=_point(raw["pos"]))
        for raw in data.get("landmarks", [])
    )
    return SectorDefinition(
        id=str(data["id"]),
        map_id=str(data["map_id"]),
        label=str(data["label"]),
        anchor_side=str(data["anchor_side"]),
        sides=tuple(str(side) for side in data["sides"]),
        sector_size_m=_positive(data["sector_size_m"], "sector_size_m"),
        frontage_m=_positive(data["frontage_m"], "frontage_m"),
        depth_m=_positive(data["depth_m"], "depth_m"),
        nominal_pocket_m=_positive(data["nominal_pocket_m"], "nominal_pocket_m"),
        nodes=nodes,
        links=tuple((str(pair[0]), str(pair[1])) for pair in data.get("trench_links", [])),
        wires=wires,
        dugouts=dugouts,
        lanes=lanes,
        crater_lanes=crater_lanes,
        landmarks=landmarks,
    )


def _parse_barrage(raw: Any) -> Optional[BarrageSpec]:
    if raw is None:
        return None
    holds = tuple(
        BarrageHold(
            at_m=_finite(item["at_m"], "barrage hold at_m"),
            hold_seconds=_non_negative(item["hold_seconds"], "barrage hold hold_seconds"),
        )
        for item in raw.get("holds", [])
    )
    return BarrageSpec(
        start_ahead_m=_non_negative(raw["start_ahead_m"], "barrage start_ahead_m"),
        speed_mps=_positive(raw["speed_mps"], "barrage speed_mps"),
        safety_margin_m=_non_negative(raw["safety_margin_m"], "barrage safety_margin_m"),
        lift_offset_seconds=_non_negative(
            raw.get("lift_offset_seconds", 0.0), "barrage lift_offset_seconds"
        ),
        holds=holds,
    )


def mission_from_data(data: Mapping[str, Any]) -> MissionDefinition:
    """Parse a validated mission mapping into immutable definitions."""
    objectives = tuple(
        MissionObjectiveDef(
            kind=str(raw["kind"]),
            role=str(raw["role"]),
            side_selector=str(raw["side_selector"]),
        )
        for raw in data["objectives"]
    )
    phase_plan: List[PhaseSpec] = []
    for raw in data["phase_plan"]:
        waves = tuple(
            WaveSpec(
                delay_seconds=_non_negative(wave["delay_seconds"], "wave delay_seconds"),
                size=int(wave["size"]),
                repel_seconds=_positive(wave["repel_seconds"], "wave repel_seconds"),
                lane_roles=tuple(str(role) for role in wave["lane_roles"]),
            )
            for wave in raw.get("waves", [])
        )
        phase_plan.append(
            PhaseSpec(
                phase=str(raw["phase"]),
                duration_seconds=(
                    _positive(raw["duration_seconds"], "phase duration_seconds")
                    if raw.get("duration_seconds") is not None
                    else None
                ),
                trigger=str(raw["trigger"]) if raw.get("trigger") is not None else None,
                max_seconds=(
                    _positive(raw["max_seconds"], "phase max_seconds")
                    if raw.get("max_seconds") is not None
                    else None
                ),
                warning_seconds=_non_negative(raw.get("warning_seconds", 0.0), "phase warning_seconds"),
                waves=waves,
            )
        )
    anchor = data["relief_anchor"]
    extraction = data.get("extraction_anchor") or anchor
    return MissionDefinition(
        id=str(data["id"]),
        name=str(data["name"]),
        kind=str(data["kind"]),
        sector_id=str(data["sector_id"]),
        side_selectable=bool(data.get("side_selectable", False)),
        player_sides=tuple(str(side) for side in data.get("player_sides", SIDES)),
        anchor_side=str(data.get("anchor_side", "british_commonwealth")),
        time_of_day=str(data.get("time_of_day", "dawn")),
        weather=str(data.get("weather", "overcast")),
        time_limit_seconds=_positive(data["time_limit_seconds"], "time_limit_seconds"),
        spawn_role=str(data["spawn_role"]),
        relief_anchor_role=str(anchor["role"]),
        relief_anchor_selector=str(anchor["side_selector"]),
        extraction_anchor_role=str(extraction["role"]),
        extraction_anchor_selector=str(extraction["side_selector"]),
        extraction_radius_m=_positive(extraction.get("radius_m", 6.0), "extraction radius_m"),
        extraction_label=str(extraction.get("label", "Extraction Point")),
        objectives=objectives,
        phase_plan=tuple(phase_plan),
        barrage=_parse_barrage(data.get("barrage")),
    )


@dataclass(frozen=True)
class SectorEvent:
    time: float
    name: str
    data: Dict[str, Any] = field(default_factory=dict)

    def to_dict(self) -> Dict[str, Any]:
        return {"time": self.time, "name": self.name, "data": dict(self.data)}

    @classmethod
    def from_dict(cls, raw: Mapping[str, Any]) -> "SectorEvent":
        return cls(
            time=float(raw["time"]),
            name=str(raw["name"]),
            data=dict(raw.get("data", {})),
        )


@dataclass(frozen=True)
class SectorActionResult:
    ok: bool
    reason: str = ""
    action: str = ""
    target: str = ""
    duration: float = 0.0


@dataclass(frozen=True)
class ObjectiveState:
    kind: str
    role: str
    side_selector: str
    side: str
    target_id: str


@dataclass
class ActiveSectorAction:
    kind: str
    target_id: str
    started_at: float
    duration: float
    clear_duration: float = 0.0
    capture_duration: float = 0.0
    cleared: bool = False
    captured: bool = False

    def to_dict(self) -> Dict[str, Any]:
        return {
            "kind": self.kind,
            "target_id": self.target_id,
            "started_at": self.started_at,
            "duration": self.duration,
            "clear_duration": self.clear_duration,
            "capture_duration": self.capture_duration,
            "cleared": self.cleared,
            "captured": self.captured,
        }

    @classmethod
    def from_dict(cls, raw: Mapping[str, Any]) -> "ActiveSectorAction":
        return cls(
            kind=str(raw["kind"]),
            target_id=str(raw["target_id"]),
            started_at=float(raw["started_at"]),
            duration=float(raw["duration"]),
            clear_duration=float(raw.get("clear_duration", 0.0)),
            capture_duration=float(raw.get("capture_duration", 0.0)),
            cleared=bool(raw.get("cleared", False)),
            captured=bool(raw.get("captured", False)),
        )


@dataclass(frozen=True)
class BarrageSchedule:
    start_ahead_m: float
    speed_mps: float
    lift_target_m: float
    lift_offset_seconds: float
    segments: Tuple[Tuple[float, float, float, float], ...]
    lift_time_s: float
    final_line_m: float

    def line_at(self, elapsed: float) -> float:
        if elapsed <= 0.0:
            return self.start_ahead_m
        if elapsed >= self.lift_time_s:
            return self.final_line_m
        for start_t, end_t, start_line, end_line in self.segments:
            if elapsed <= end_t + EPS:
                if end_t - start_t <= EPS:
                    return start_line
                fraction = (elapsed - start_t) / (end_t - start_t)
                return start_line + (end_line - start_line) * fraction
        return self.final_line_m

    def time_to_reach(self, distance: float) -> float:
        if distance <= self.start_ahead_m:
            return 0.0
        for start_t, end_t, start_line, end_line in self.segments:
            if end_line > start_line + EPS and distance <= end_line + EPS:
                fraction = (distance - start_line) / (end_line - start_line)
                return start_t + fraction * (end_t - start_t)
        return self.lift_time_s + (distance - self.final_line_m) / self.speed_mps


def build_barrage_schedule(barrage: BarrageSpec, nml_depth_m: float) -> BarrageSchedule:
    """Build the piecewise barrage line schedule for a mission's NML depth."""
    depth = _positive(nml_depth_m, "nml_depth_m")
    lift_target = depth - barrage.safety_margin_m
    if lift_target <= barrage.start_ahead_m + EPS:
        raise ValueError("barrage lift target must exceed start_ahead_m")
    line = barrage.start_ahead_m
    elapsed = 0.0
    segments: List[Tuple[float, float, float, float]] = []
    for hold in barrage.holds:
        if hold.at_m <= line + EPS or hold.at_m >= lift_target - EPS:
            raise ValueError("barrage hold distance must be inside the travel span")
        travel = (hold.at_m - line) / barrage.speed_mps
        segments.append((elapsed, elapsed + travel, line, hold.at_m))
        elapsed += travel
        line = hold.at_m
        segments.append((elapsed, elapsed + hold.hold_seconds, line, line))
        elapsed += hold.hold_seconds
    travel = (lift_target - line) / barrage.speed_mps
    segments.append((elapsed, elapsed + travel, line, lift_target))
    elapsed += travel
    lift_time = elapsed + barrage.lift_offset_seconds
    final_line = lift_target + barrage.speed_mps * barrage.lift_offset_seconds
    if barrage.lift_offset_seconds > 0.0:
        segments.append((elapsed, lift_time, lift_target, final_line))
    return BarrageSchedule(
        start_ahead_m=barrage.start_ahead_m,
        speed_mps=barrage.speed_mps,
        lift_target_m=lift_target,
        lift_offset_seconds=barrage.lift_offset_seconds,
        segments=tuple(segments),
        lift_time_s=lift_time,
        final_line_m=final_line,
    )


class SectorState:
    """Deterministic host-authoritative trench sector state machine."""

    def __init__(
        self,
        sector: SectorDefinition,
        mission: MissionDefinition,
        *,
        player_side: str,
        seed: int = 0,
    ) -> None:
        if player_side not in SIDES:
            raise ValueError(f"unknown player_side: {player_side!r}")
        if player_side not in mission.player_sides:
            raise ValueError(f"mission {mission.id!r} does not allow player_side {player_side!r}")
        if not mission.side_selectable:
            raise ValueError("WW1 mission must be side-selectable")
        if mission.sector_id != sector.id:
            raise ValueError("mission sector_id does not match sector definition")
        if mission.anchor_side != sector.anchor_side:
            raise ValueError("mission anchor_side does not match sector definition")
        if not mission.phase_plan:
            raise ValueError("mission phase plan must not be empty")
        self.sector = sector
        self.mission = mission
        self.player_side = player_side
        self.enemy_side = self._opponent(player_side)
        self.rng = DeterministicRng(seed)
        self.started_emitted = False
        self.time = 0.0
        self.outcome = ""
        self.outcome_reason = ""
        self.pending_events: List[SectorEvent] = []
        self.active: Optional[ActiveSectorAction] = None

        self._barrage_phase_index = -1
        for index, spec in enumerate(mission.phase_plan):
            if spec.phase == "barrage":
                self._barrage_phase_index = index
                if mission.barrage is None:
                    raise ValueError("barrage phase requires mission barrage spec")
                break
        for spec in mission.phase_plan:
            if spec.trigger == "barrage_lift" and mission.barrage is None:
                raise ValueError("barrage_lift trigger requires mission barrage spec")

        self.objectives = self._resolve_objectives()
        self.node_states: Dict[str, str] = {}
        self.dugout_states: Dict[str, str] = {}
        self.dugout_fuses: Dict[str, float] = {}
        for objective in self.objectives:
            if objective.kind == "bomb_dugout":
                self.dugout_states[objective.target_id] = "intact"
            else:
                self.node_states[objective.target_id] = "held"
        self._hold_targets = tuple(
            objective.target_id for objective in self.objectives if objective.kind == "hold_node"
        )
        self._actionable_node_targets = tuple(
            objective.target_id
            for objective in self.objectives
            if objective.kind in ("clear_node", "capture_strongpoint")
        )
        self._dugout_objective_ids = tuple(self.dugout_states)

        self.own_front = self.node_in_player_frame(self._own_node("front_line"))
        self.enemy_front = self.node_in_player_frame(self._enemy_node("front_line"))
        attack_vec = (
            self.enemy_front["pos"][0] - self.own_front["pos"][0],
            self.enemy_front["pos"][1] - self.own_front["pos"][1],
        )
        attack_len = math.hypot(attack_vec[0], attack_vec[1])
        if attack_len <= EPS:
            raise ValueError("own and enemy front_line anchors must be distinct")
        self._attack_dir = (attack_vec[0] / attack_len, attack_vec[1] / attack_len)
        self.nml_depth_m = attack_len

        self.defender_side = self.enemy_side if mission.kind == "assault" else self.player_side
        self._barrage_schedule: Optional[BarrageSchedule] = None
        if mission.barrage is not None:
            self._barrage_schedule = build_barrage_schedule(mission.barrage, self.nml_depth_m)
        self.wire_states: Dict[str, str] = {}
        self._wire_open_times: Dict[str, float] = {}
        self._wire_midpoints: Dict[str, Tuple[float, float]] = {}
        for wire in sector.wires_for_side(self.defender_side):
            midpoint = self._transform_point(self._polyline_midpoint(wire.polyline))
            self._wire_midpoints[wire.id] = midpoint
            if wire.gap_kind == "shell_cut":
                if mission.kind == "assault" and mission.barrage is not None:
                    self.wire_states[wire.id] = "pending"
                    distance = self._distance_ahead(midpoint)
                    assert self._barrage_schedule is not None
                    self._wire_open_times[wire.id] = self._barrage_schedule.time_to_reach(distance)
                else:
                    self.wire_states[wire.id] = "open"
            else:
                self.wire_states[wire.id] = "intact"

        self.phase_index = 0
        self.phase_started_at = 0.0
        self.ca_state = ""
        self.ca_deadline_at: Optional[float] = None
        self.waves_spawned = 0
        self.waves_repelled = 0
        self.wave_picks: List[List[str]] = []
        self._setup_phase(0)

    @classmethod
    def from_data(
        cls,
        sector_data: Mapping[str, Any],
        mission_data: Mapping[str, Any],
        *,
        player_side: str,
        seed: int = 0,
    ) -> "SectorState":
        return cls(
            sector_from_data(sector_data),
            mission_from_data(mission_data),
            player_side=player_side,
            seed=seed,
        )

    @staticmethod
    def _opponent(side: str) -> str:
        if side not in SIDES:
            raise ValueError(f"unknown side: {side!r}")
        return SIDES[1] if side == SIDES[0] else SIDES[0]

    def _resolve_objectives(self) -> Tuple[ObjectiveState, ...]:
        resolved: List[ObjectiveState] = []
        for objective in self.mission.objectives:
            side = self.resolve_side(objective.side_selector)
            if objective.kind == "bomb_dugout":
                target_id = self.sector.dugout_for(objective.role, side).id
            else:
                target_id = self.sector.node_for(objective.role, side).id
            resolved.append(
                ObjectiveState(
                    kind=objective.kind,
                    role=objective.role,
                    side_selector=objective.side_selector,
                    side=side,
                    target_id=target_id,
                )
            )
        return tuple(resolved)

    def _own_node(self, role: str) -> TrenchNode:
        return self.sector.node_for(role, self.player_side)

    def _enemy_node(self, role: str) -> TrenchNode:
        return self.sector.node_for(role, self.enemy_side)

    def resolve_side(self, selector: str) -> str:
        if selector == "own":
            return self.player_side
        if selector == "enemy":
            return self.enemy_side
        raise ValueError(f"unknown side selector: {selector!r}")

    def _transform_point(self, point: Tuple[float, float]) -> Tuple[float, float]:
        if self.player_side == self.sector.anchor_side:
            return (point[0], point[1])
        return (-point[0], -point[1])

    def _transform_yaw(self, yaw: float) -> float:
        if self.player_side == self.sector.anchor_side:
            return yaw % 360.0
        return (yaw + 180.0) % 360.0

    def node_in_player_frame(self, node: TrenchNode) -> Dict[str, Any]:
        pos = self._transform_point(node.pos)
        return {
            "id": node.id,
            "role": node.role,
            "side": node.side,
            "kind": node.kind,
            "pos": [pos[0], pos[1]],
            "yaw": self._transform_yaw(node.yaw),
        }

    def lane_in_player_frame(self, lane: SpawnLane) -> Dict[str, Any]:
        pos = self._transform_point(lane.pos)
        return {
            "id": lane.id,
            "role": lane.role,
            "side": lane.side,
            "kind": lane.kind,
            "pos": [pos[0], pos[1]],
            "yaw": self._transform_yaw(lane.yaw),
        }

    @staticmethod
    def _polyline_midpoint(points: Tuple[Tuple[float, float], ...]) -> Tuple[float, float]:
        if len(points) == 1:
            return points[0]
        return (
            sum(point[0] for point in points) / len(points),
            sum(point[1] for point in points) / len(points),
        )

    def _distance_ahead(self, point: Tuple[float, float]) -> float:
        dx = point[0] - self.own_front["pos"][0]
        dz = point[1] - self.own_front["pos"][1]
        return dx * self._attack_dir[0] + dz * self._attack_dir[1]

    @property
    def phase(self) -> str:
        return self.mission.phase_plan[self.phase_index].phase

    @property
    def phase_elapsed(self) -> float:
        return self.time - self.phase_started_at

    @property
    def active_action_kind(self) -> str:
        return self.active.kind if self.active is not None else ""

    @property
    def barrage_active(self) -> bool:
        return self.phase == "barrage" and self._barrage_schedule is not None

    @property
    def barrage_line_m(self) -> float:
        schedule = self._barrage_schedule
        if schedule is None:
            return 0.0
        if self._barrage_phase_index < 0 or self.phase_index < self._barrage_phase_index:
            return 0.0
        if self.phase == "barrage":
            return schedule.line_at(self.phase_elapsed)
        return schedule.final_line_m

    @property
    def barrage_lift_time_seconds(self) -> float:
        return self._barrage_schedule.lift_time_s if self._barrage_schedule is not None else 0.0

    def is_finished(self) -> bool:
        return bool(self.outcome)

    def is_victory(self) -> bool:
        return self.outcome == "victory"

    def is_loss(self) -> bool:
        return self.outcome == "loss"

    def spawn_anchor(self) -> Dict[str, Any]:
        node = self._own_node(self.mission.spawn_role)
        return self.node_in_player_frame(node)

    def relief_anchor(self) -> Dict[str, Any]:
        side = self.resolve_side(self.mission.relief_anchor_selector)
        node = self.sector.node_for(self.mission.relief_anchor_role, side)
        return self.node_in_player_frame(node)

    def extraction_anchor(self) -> Dict[str, Any]:
        side = self.resolve_side(self.mission.extraction_anchor_selector)
        node = self.sector.node_for(self.mission.extraction_anchor_role, side)
        out = self.node_in_player_frame(node)
        out["radius_m"] = self.mission.extraction_radius_m
        out["label"] = self.mission.extraction_label
        return out

    def extraction_ready(self) -> bool:
        return not self.outcome and self.phase == "relief"

    def complete_extraction(self) -> SectorActionResult:
        if self.outcome:
            return SectorActionResult(False, "already_finished")
        if self.phase != "relief":
            return SectorActionResult(False, "not_in_relief")
        self._set_victory("relief_handover", self.pending_events)
        return SectorActionResult(True, action="extract", target="relief_handover")

    def objective_done(self, objective: ObjectiveState) -> bool:
        if objective.kind == "bomb_dugout":
            return self.dugout_states.get(objective.target_id) == "destroyed"
        if objective.kind == "hold_node":
            return self.node_states.get(objective.target_id) == "held"
        return self.node_states.get(objective.target_id) == "captured"

    def objectives_complete(self) -> bool:
        return all(self.objective_done(objective) for objective in self.objectives)

    def node_status(self, node_id: str) -> str:
        return self.node_states.get(node_id, "held")

    def dugout_status(self, dugout_id: str) -> str:
        return self.dugout_states.get(dugout_id, "intact")

    def wire_status(self, wire_id: str) -> str:
        if wire_id not in self.wire_states:
            raise ValueError(f"wire {wire_id!r} is not active for this mission side")
        return self.wire_states[wire_id]

    def active_wire_ids(self) -> Tuple[str, ...]:
        return tuple(self.wire_states.keys())

    def wave_lane_picks(self, wave_index: int) -> Tuple[str, ...]:
        return tuple(self.wave_picks[wave_index])

    def relief_remaining(self) -> float:
        if self.outcome or self.phase != "relief":
            return 0.0
        spec = self.mission.phase_plan[self.phase_index]
        if spec.duration_seconds is None:
            return 0.0
        return max(0.0, self.phase_started_at + spec.duration_seconds - self.time)

    def time_limit_remaining(self) -> float:
        return max(0.0, self.mission.time_limit_seconds - self.time)

    def _setup_phase(self, index: int) -> None:
        spec = self.mission.phase_plan[index]
        self.phase_index = index
        self.phase_started_at = self.time
        self.ca_state = ""
        self.ca_deadline_at = None
        if spec.phase == "counterattack":
            if not spec.waves:
                self.ca_state = "done"
            else:
                self.ca_state = "warning"
                self.ca_deadline_at = self.time + spec.warning_seconds

    def _queue_event(self, name: str, data: Dict[str, Any]) -> None:
        self.pending_events.append(SectorEvent(self.time, name, data))

    def _set_victory(self, reason: str, events: List[SectorEvent]) -> None:
        self.outcome = "victory"
        self.outcome_reason = reason
        self.active = None
        events.append(
            SectorEvent(self.time, "mission_ended", {"outcome": "victory", "reason": reason})
        )

    def _set_loss(self, reason: str, events: List[SectorEvent]) -> None:
        self.outcome = "loss"
        self.outcome_reason = reason
        self.active = None
        events.append(SectorEvent(self.time, "mission_ended", {"outcome": "loss", "reason": reason}))

    def fail_mission(self, reason: str) -> SectorActionResult:
        if self.outcome:
            return SectorActionResult(False, "already_finished")
        self._set_loss(reason, self.pending_events)
        return SectorActionResult(True, action="fail", target=reason)

    def breach_node(self, node_id: str) -> SectorActionResult:
        if self.outcome:
            return SectorActionResult(False, "already_finished")
        if self.mission.kind != "defense" or node_id not in self._hold_targets:
            return SectorActionResult(False, "not_defendable")
        if self.node_states.get(node_id) == "lost":
            return SectorActionResult(True, "already_lost", target=node_id)
        self.node_states[node_id] = "lost"
        self._queue_event("node_lost", {"node_id": node_id})
        if all(self.node_states.get(target) == "lost" for target in self._hold_targets):
            self._set_loss("line_breached", self.pending_events)
        return SectorActionResult(True, action="breach", target=node_id)

    def _action_block_reason(self) -> str:
        if self.outcome:
            return "mission_finished"
        if self.active is not None:
            return "busy"
        if self.phase not in ACTION_ALLOWED_PHASES:
            return "wrong_phase"
        return ""

    def begin_node_action(self, node_id: str) -> SectorActionResult:
        reason = self._action_block_reason()
        if reason:
            return SectorActionResult(False, reason)
        if node_id not in self._actionable_node_targets:
            if node_id in self.node_states and node_id in self._hold_targets:
                return SectorActionResult(False, "not_actionable")
            return SectorActionResult(False, "not_objective")
        if self.node_states.get(node_id) == "captured":
            return SectorActionResult(False, "already_captured")
        node = self.sector.node_by_id(node_id)
        total = node.clear_seconds + node.capture_seconds
        if total <= 0.0:
            return SectorActionResult(False, "no_action_duration")
        self.active = ActiveSectorAction(
            kind="node_action",
            target_id=node_id,
            started_at=self.time,
            duration=total,
            clear_duration=node.clear_seconds,
            capture_duration=node.capture_seconds,
        )
        return SectorActionResult(True, action="node_action", target=node_id, duration=total)

    def begin_wire_cut(
        self, wire_id: str, cut_seconds: Optional[float] = None
    ) -> SectorActionResult:
        reason = self._action_block_reason()
        if reason:
            return SectorActionResult(False, reason)
        if wire_id not in self.wire_states:
            return SectorActionResult(False, "unknown_wire")
        state = self.wire_states[wire_id]
        if state == "open":
            return SectorActionResult(False, "already_open")
        if state == "pending":
            return SectorActionResult(False, "shell_cut_pending")
        wire = self.sector.wire_by_id(wire_id)
        if cut_seconds is None:
            duration = wire.cut_seconds
        else:
            duration = _positive(cut_seconds, "cut_seconds")
        self.active = ActiveSectorAction(
            kind="wire_cut",
            target_id=wire_id,
            started_at=self.time,
            duration=duration,
        )
        return SectorActionResult(True, action="wire_cut", target=wire_id, duration=duration)

    def begin_dugout_charge(self, dugout_id: str) -> SectorActionResult:
        reason = self._action_block_reason()
        if reason:
            return SectorActionResult(False, reason)
        if dugout_id not in self.dugout_states:
            return SectorActionResult(False, "not_objective")
        status = self.dugout_states[dugout_id]
        if status == "charge_planted":
            return SectorActionResult(False, "already_planted")
        if status == "destroyed":
            return SectorActionResult(False, "already_destroyed")
        dugout = self.sector.dugout_by_id(dugout_id)
        self.active = ActiveSectorAction(
            kind="dugout_charge",
            target_id=dugout_id,
            started_at=self.time,
            duration=dugout.plant_seconds,
        )
        return SectorActionResult(
            True, action="dugout_charge", target=dugout_id, duration=dugout.plant_seconds
        )

    def cancel_action(self) -> SectorActionResult:
        if self.active is None:
            return SectorActionResult(False, "no_action")
        cancelled = self.active.kind
        target = self.active.target_id
        self.active = None
        return SectorActionResult(True, action="cancel", target=target, reason=cancelled)

    def _active_action_deadline(self) -> Optional[float]:
        action = self.active
        if action is None:
            return None
        if action.kind == "node_action":
            if not action.cleared:
                return action.started_at + action.clear_duration
            return action.started_at + action.clear_duration + action.capture_duration
        return action.started_at + action.duration

    def _process_active_action(self, events: List[SectorEvent]) -> bool:
        action = self.active
        if action is None:
            return False
        deadline = self._active_action_deadline()
        if deadline is None or self.time < deadline - EPS:
            return False
        if action.kind == "wire_cut":
            self.wire_states[action.target_id] = "open"
            events.append(
                SectorEvent(
                    self.time,
                    "wire_gap_open",
                    {"wire_id": action.target_id, "cause": "cut"},
                )
            )
            self.active = None
            return True
        if action.kind == "dugout_charge":
            dugout = self.sector.dugout_by_id(action.target_id)
            self.dugout_states[action.target_id] = "charge_planted"
            self.dugout_fuses[action.target_id] = self.time + dugout.fuse_seconds
            events.append(
                SectorEvent(
                    self.time,
                    "dugout_charge_planted",
                    {"dugout_id": action.target_id, "fuse_seconds": dugout.fuse_seconds},
                )
            )
            self.active = None
            return True
        node = self.sector.node_by_id(action.target_id)
        if not action.cleared:
            self.node_states[action.target_id] = "cleared"
            action.cleared = True
            events.append(
                SectorEvent(
                    self.time,
                    "node_cleared",
                    {"node_id": action.target_id, "role": node.role},
                )
            )
            if action.capture_duration <= EPS:
                self.node_states[action.target_id] = "captured"
                action.captured = True
                events.append(
                    SectorEvent(
                        self.time,
                        "node_captured",
                        {"node_id": action.target_id, "role": node.role},
                    )
                )
                self.active = None
            return True
        self.node_states[action.target_id] = "captured"
        action.captured = True
        events.append(
            SectorEvent(
                self.time,
                "node_captured",
                {"node_id": action.target_id, "role": node.role},
            )
        )
        self.active = None
        return True

    def _process_fuses(self, events: List[SectorEvent]) -> bool:
        for dugout_id in sorted(self.dugout_fuses):
            end_at = self.dugout_fuses[dugout_id]
            if self.time >= end_at - EPS:
                del self.dugout_fuses[dugout_id]
                self.dugout_states[dugout_id] = "destroyed"
                dugout = self.sector.dugout_by_id(dugout_id)
                events.append(
                    SectorEvent(
                        self.time,
                        "dugout_detonated",
                        {"dugout_id": dugout_id, "role": dugout.role},
                    )
                )
                return True
        return False

    def _spawn_wave(self, wave_index: int, events: List[SectorEvent]) -> None:
        spec = self.mission.phase_plan[self.phase_index]
        wave = spec.waves[wave_index]
        lane_ids: List[str] = []
        for role in wave.lane_roles:
            lane_ids.append(self.sector.lane_for(role, self.enemy_side).id)
        if not lane_ids:
            raise ValueError("counterattack wave has no lanes")
        picks = [lane_ids[self.rng.randrange(len(lane_ids))] for _ in range(wave.size)]
        self.wave_picks.append(picks)
        self.waves_spawned += 1
        self.ca_state = "active"
        self.ca_deadline_at = self.time + wave.repel_seconds
        events.append(
            SectorEvent(
                self.time,
                "wave_spawned",
                {
                    "index": wave_index,
                    "size": wave.size,
                    "lanes": picks,
                    "side": self.enemy_side,
                },
            )
        )

    def _process_counterattack(self, events: List[SectorEvent]) -> bool:
        if self.phase != "counterattack":
            return False
        if self.ca_deadline_at is None:
            return False
        if self.time < self.ca_deadline_at - EPS:
            return False
        spec = self.mission.phase_plan[self.phase_index]
        if self.ca_state == "warning":
            self._spawn_wave(0, events)
            return True
        if self.ca_state == "delay":
            self._spawn_wave(self.waves_spawned, events)
            return True
        if self.ca_state == "active":
            wave_index = self.waves_repelled
            wave = spec.waves[wave_index]
            self.waves_repelled += 1
            events.append(
                SectorEvent(
                    self.time,
                    "wave_repelled",
                    {"index": wave_index, "size": wave.size},
                )
            )
            if self.waves_repelled >= len(spec.waves):
                self.ca_state = "done"
                self.ca_deadline_at = None
            else:
                next_wave = spec.waves[self.waves_spawned]
                self.ca_state = "delay"
                self.ca_deadline_at = self.time + next_wave.delay_seconds
            return True
        return False

    def _process_wire_opens(self, events: List[SectorEvent]) -> bool:
        if self.phase != "barrage":
            return False
        for wire_id in sorted(self.wire_states):
            if self.wire_states[wire_id] != "pending":
                continue
            open_time = self._wire_open_times[wire_id]
            if self.phase_elapsed >= open_time - EPS:
                self.wire_states[wire_id] = "open"
                events.append(
                    SectorEvent(
                        self.time,
                        "wire_gap_open",
                        {"wire_id": wire_id, "cause": "barrage"},
                    )
                )
                return True
        return False

    def _phase_completion_due(self) -> bool:
        spec = self.mission.phase_plan[self.phase_index]
        if spec.phase == "counterattack":
            return self.ca_state == "done"
        if spec.phase == "relief":
            return False
        if spec.trigger == "barrage_lift":
            schedule = self._barrage_schedule
            return (
                self.phase == "barrage"
                and schedule is not None
                and self.phase_elapsed >= schedule.lift_time_s - EPS
            )
        if spec.trigger == "objectives_complete":
            return self.objectives_complete()
        if spec.duration_seconds is not None:
            return self.phase_elapsed >= spec.duration_seconds - EPS
        return False

    def _complete_phase(self, events: List[SectorEvent]) -> bool:
        spec = self.mission.phase_plan[self.phase_index]
        phase_name = spec.phase
        if phase_name == "barrage":
            for wire_id in sorted(self.wire_states):
                if self.wire_states[wire_id] == "pending":
                    self.wire_states[wire_id] = "open"
                    events.append(
                        SectorEvent(
                            self.time,
                            "wire_gap_open",
                            {"wire_id": wire_id, "cause": "barrage_lift"},
                        )
                    )
            events.append(
                SectorEvent(self.time, "barrage_lift", {"line_m": self.barrage_line_m})
            )
        next_index = self.phase_index + 1
        if next_index >= len(self.mission.phase_plan):
            self._set_victory("phase_plan_complete", events)
            return True
        next_spec = self.mission.phase_plan[next_index]
        self._setup_phase(next_index)
        events.append(
            SectorEvent(
                self.time,
                "phase_changed",
                {"from": phase_name, "to": next_spec.phase, "index": next_index},
            )
        )
        if next_spec.phase == "barrage":
            events.append(SectorEvent(self.time, "zero_hour", {"phase": "barrage"}))
        if next_spec.phase == "counterattack":
            events.append(
                SectorEvent(
                    self.time,
                    "counterattack_warning",
                    {
                        "waves": len(next_spec.waves),
                        "warning_seconds": next_spec.warning_seconds,
                    },
                )
            )
        if next_spec.phase == "relief":
            anchor = self.relief_anchor()
            events.append(
                SectorEvent(
                    self.time,
                    "relief_arrived",
                    {
                        "node_id": anchor["id"],
                        "role": anchor["role"],
                        "side": anchor["side"],
                        "pos": anchor["pos"],
                    },
                )
            )
        return True

    def _process_due(self, events: List[SectorEvent]) -> bool:
        if self.time >= self.mission.time_limit_seconds - EPS:
            self._set_loss("timeout", events)
            return True
        spec = self.mission.phase_plan[self.phase_index]
        if (
            spec.max_seconds is not None
            and spec.trigger == "objectives_complete"
            and not self.objectives_complete()
            and self.time >= self.phase_started_at + spec.max_seconds - EPS
        ):
            self._set_loss("phase_timeout", events)
            return True
        if self._process_active_action(events):
            return True
        if self._process_fuses(events):
            return True
        if self._process_counterattack(events):
            return True
        if self._process_wire_opens(events):
            return True
        if self._phase_completion_due():
            return self._complete_phase(events)
        return False

    def _next_deadline(self) -> Optional[float]:
        candidates: List[float] = [self.mission.time_limit_seconds]
        spec = self.mission.phase_plan[self.phase_index]
        complete = self.objectives_complete()
        if spec.max_seconds is not None and spec.trigger == "objectives_complete" and not complete:
            candidates.append(self.phase_started_at + spec.max_seconds)
        action_deadline = self._active_action_deadline()
        if action_deadline is not None:
            candidates.append(action_deadline)
        candidates.extend(self.dugout_fuses.values())
        if self.phase == "barrage":
            for wire_id in sorted(self.wire_states):
                if self.wire_states[wire_id] == "pending":
                    candidates.append(self.phase_started_at + self._wire_open_times[wire_id])
        if spec.phase == "counterattack":
            assert self.ca_state != "done"
            assert self.ca_deadline_at is not None
            candidates.append(self.ca_deadline_at)
        elif spec.phase == "relief":
            pass
        elif spec.trigger == "barrage_lift":
            schedule = self._barrage_schedule
            assert schedule is not None
            candidates.append(self.phase_started_at + schedule.lift_time_s)
        elif spec.duration_seconds is not None:
            candidates.append(self.phase_started_at + spec.duration_seconds)
        return min(candidates)

    def step(self, dt: float) -> List[SectorEvent]:
        """Advance the sector clock by dt seconds and return ordered events."""
        delta = _non_negative(dt, "dt")
        events: List[SectorEvent] = list(self.pending_events)
        self.pending_events = []
        if self.outcome:
            return events
        if not self.started_emitted:
            self.started_emitted = True
            events.append(
                SectorEvent(
                    0.0,
                    "phase_started",
                    {"index": self.phase_index, "phase": self.phase},
                )
            )
        target_time = self.time + delta
        guard = 0
        while True:
            guard += 1
            if guard > 5000:
                raise RuntimeError("sector timeline step did not converge")
            while not self.outcome and self._process_due(events):
                pass
            if self.outcome:
                break
            next_deadline = self._next_deadline()
            if next_deadline is None or next_deadline > target_time + EPS:
                self.time = target_time
                break
            if next_deadline > self.time + 1e-12:
                self.time = next_deadline
                continue
            if target_time <= self.time + 1e-12:
                break
            self.time = min(target_time, self.time + 1e-9)
        return events

    def snapshot(self) -> Dict[str, Any]:
        return {
            "schema": "janus-ww1-sector-state-v1",
            "sector_id": self.sector.id,
            "mission_id": self.mission.id,
            "player_side": self.player_side,
            "rng_state": self.rng.state,
            "started_emitted": self.started_emitted,
            "time": self.time,
            "phase_index": self.phase_index,
            "phase_started_at": self.phase_started_at,
            "outcome": self.outcome,
            "outcome_reason": self.outcome_reason,
            "node_states": dict(self.node_states),
            "dugout_states": dict(self.dugout_states),
            "dugout_fuses": {key: value for key, value in sorted(self.dugout_fuses.items())},
            "wire_states": dict(self.wire_states),
            "active": self.active.to_dict() if self.active is not None else None,
            "ca_state": self.ca_state,
            "ca_deadline_at": self.ca_deadline_at,
            "waves_spawned": self.waves_spawned,
            "waves_repelled": self.waves_repelled,
            "wave_picks": [list(picks) for picks in self.wave_picks],
            "pending_events": [event.to_dict() for event in self.pending_events],
        }

    @classmethod
    def from_snapshot(
        cls,
        snapshot: Mapping[str, Any],
        sector: SectorDefinition,
        mission: MissionDefinition,
    ) -> "SectorState":
        if snapshot.get("schema") != "janus-ww1-sector-state-v1":
            raise ValueError("unsupported sector snapshot schema")
        if snapshot.get("sector_id") != sector.id:
            raise ValueError("snapshot sector_id mismatch")
        if snapshot.get("mission_id") != mission.id:
            raise ValueError("snapshot mission_id mismatch")
        state = cls(
            sector,
            mission,
            player_side=str(snapshot["player_side"]),
            seed=0,
        )
        state.rng = DeterministicRng(int(snapshot["rng_state"]))
        state.started_emitted = bool(snapshot["started_emitted"])
        state.time = float(snapshot["time"])
        state.phase_index = int(snapshot["phase_index"])
        state.phase_started_at = float(snapshot["phase_started_at"])
        state.outcome = str(snapshot["outcome"])
        state.outcome_reason = str(snapshot["outcome_reason"])
        state.node_states = {str(key): str(value) for key, value in snapshot["node_states"].items()}
        state.dugout_states = {
            str(key): str(value) for key, value in snapshot["dugout_states"].items()
        }
        state.dugout_fuses = {
            str(key): float(value) for key, value in snapshot["dugout_fuses"].items()
        }
        state.wire_states = {str(key): str(value) for key, value in snapshot["wire_states"].items()}
        raw_active = snapshot.get("active")
        state.active = ActiveSectorAction.from_dict(raw_active) if raw_active is not None else None
        state.ca_state = str(snapshot["ca_state"])
        raw_deadline = snapshot.get("ca_deadline_at")
        state.ca_deadline_at = float(raw_deadline) if raw_deadline is not None else None
        state.waves_spawned = int(snapshot["waves_spawned"])
        state.waves_repelled = int(snapshot["waves_repelled"])
        state.wave_picks = [
            [str(lane) for lane in picks] for picks in snapshot.get("wave_picks", [])
        ]
        state.pending_events = [
            SectorEvent.from_dict(raw) for raw in snapshot.get("pending_events", [])
        ]
        return state
