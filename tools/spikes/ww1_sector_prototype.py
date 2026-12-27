"""Deterministic pacing prototype for a WW1 trench-sector assault mission.

Spike artifact for docs/spikes/WW1_CORE_GAMEPLAY.md. It models the mission
phase clock, creeping barrage lift line, wire-gap choice, trench-node clearing
and counterattack waves with fixed one-second steps. It is not production game
logic and is not imported by game/src.

Run directly:
    python tools/spikes/ww1_sector_prototype.py
"""

from __future__ import annotations

from dataclasses import dataclass, field
from typing import List, Tuple


@dataclass(frozen=True)
class TrenchNode:
    """A trench action node on the German front/support line."""

    node_id: str
    kind: str
    defenders: int
    service_seconds: float
    move_seconds: float = 0.0


@dataclass(frozen=True)
class SectorPlan:
    """Tunable pacing inputs for one assault mission."""

    assembly_seconds: float = 50.0
    no_mans_land_depth: float = 180.0
    barrage_start_ahead: float = 25.0
    barrage_speed_mps: float = 1.05
    barrage_safety_margin: float = 15.0
    cross_seconds: float = 92.0
    flare_stops_seconds: float = 18.0
    wire_cut_seconds: float = 10.0
    mg_pin_seconds: float = 40.0
    trench_nodes: Tuple[TrenchNode, ...] = (
        TrenchNode("juniper_bay_1", "clear_bay", 3, 30.0, 6.0),
        TrenchNode("juniper_dugout", "bomb_dugout", 1, 18.0, 8.0),
        TrenchNode("juniper_traverse", "clear_bay", 2, 24.0, 10.0),
        TrenchNode("juniper_bay_2", "clear_bay", 3, 32.0, 6.0),
        TrenchNode("juniper_keep", "clear_strongpoint", 6, 50.0, 14.0),
        TrenchNode("juniper_report", "consolidate_report", 0, 20.0, 0.0),
    )
    counterattack_warning_seconds: float = 24.0
    counterattack_rounds: Tuple[Tuple[float, int, float], ...] = (
        (0.0, 4, 44.0),
        (30.0, 6, 52.0),
        (26.0, 4, 38.0),
    )
    relief_handover_seconds: float = 20.0


@dataclass
class SimResult:
    variant: str
    events: List[Tuple[float, str]] = field(default_factory=list)
    duration_seconds: float = 0.0
    casualties_risk: int = 0


def _fmt(seconds: float) -> str:
    total = int(round(seconds))
    return f"{total // 60:02d}:{total % 60:02d}"


def simulate(plan: SectorPlan, variant: str = "patient") -> SimResult:
    """Return a deterministic timeline for patient or rush pacing."""
    result = SimResult(variant=variant)
    t = 0.0

    def mark(label: str) -> None:
        result.events.append((t, label))

    mark("assembly bay: briefing and stand-to")
    t += plan.assembly_seconds
    mark("zero hour: own barrage opens, whistle")
    barrage_line = plan.barrage_start_ahead

    def advance(seconds: float) -> None:
        nonlocal t, barrage_line
        remaining = seconds
        while remaining > 0.0:
            t += 1.0
            remaining -= 1.0
            barrage_line += plan.barrage_speed_mps

    def barrage_ready_at_front() -> float:
        target = plan.no_mans_land_depth - plan.barrage_safety_margin
        if barrage_line >= target:
            return t
        return t + (target - barrage_line) / plan.barrage_speed_mps

    # Players step off a few seconds after the whistle.
    advance(6.0)
    mark("section leaves fire step")
    advance(plan.cross_seconds + plan.flare_stops_seconds)

    if variant == "rush":
        # Rush ahead of the creeping barrage: the German MG team is not pinned.
        mark("wire reached ahead of barrage: MG08 pins the section")
        advance(plan.mg_pin_seconds)
        result.casualties_risk += 2

    wire_ready_t = barrage_ready_at_front() + 2.0
    if t < wire_ready_t:
        advance(wire_ready_t - t)
        mark("last crater: wait for the barrage to lift off the front trench")

    if variant == "patient":
        mark("shell-cut gap: enter wire belt behind the barrage")
    else:
        mark("intact gap: Bomber cuts wire")
        advance(plan.wire_cut_seconds)
        result.casualties_risk += 1

    advance(4.0)
    mark("enter German front trench")

    for node in plan.trench_nodes:
        advance(node.move_seconds)
        advance(node.service_seconds)
        mark(f"{node.kind}: {node.node_id} ({node.defenders} defenders)")

    advance(plan.counterattack_warning_seconds)
    mark("telephone warning: counterattack forming up in support trench")
    for index, (delay, size, repel_seconds) in enumerate(plan.counterattack_rounds, start=1):
        if delay > 0.0:
            advance(delay)
        mark(f"counterattack wave {index}: {size} attackers from communication trenches")
        advance(repel_seconds)

    mark("relief party arrives at Juniper Junction")
    advance(plan.relief_handover_seconds)
    mark("relief handover complete: mission ends")
    result.duration_seconds = t
    return result


def self_check() -> None:
    plan = SectorPlan()
    patient = simulate(plan, "patient")
    rush = simulate(plan, "rush")
    assert 570.0 <= patient.duration_seconds <= 900.0, patient.duration_seconds
    assert rush.duration_seconds >= patient.duration_seconds
    assert rush.casualties_risk > patient.casualties_risk
    assert patient.events[-1][0] == patient.duration_seconds
    assert all(patient.events[i][0] <= patient.events[i + 1][0] for i in range(len(patient.events) - 1))


def main() -> None:
    self_check()
    plan = SectorPlan()
    for variant in ("patient", "rush"):
        result = simulate(plan, variant)
        print(f"== {variant}: {_fmt(result.duration_seconds)} ({result.duration_seconds:.0f}s), risk={result.casualties_risk} ==")
        for timestamp, label in result.events:
            print(f"  {_fmt(timestamp)}  {label}")
    print("self-check: PASS")


if __name__ == "__main__":
    main()
