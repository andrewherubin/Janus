"""Deterministic section-cooperation prototype for docs/spikes/COOP_WITHOUT_CLASSES.md.

Models soft kit roles, crew tasks with generic fallbacks, overwatch pinning,
wire cutting, dugout charges, phone reports, lane defense, call-fire and
downed/revive for The Push and Stand-to across 1-7 players. Standard library
only; not imported by game/src.

Run directly:
    python tools/spikes/coop_section_prototype.py
"""

from __future__ import annotations

from dataclasses import dataclass, field
from typing import Dict, List, Optional, Sequence, Tuple
import itertools
import math

TICK = 1.0
BLEEDOUT_SECONDS = 30.0
REVIVE_SECONDS = 4.0
DOWNED_RISK = 4.0
PIN_THRESHOLD = 0.70
SPOTTER_BONUS = 0.35
LANE_WEIGHTS: Dict[int, Tuple[float, ...]] = {
    1: (1.0,),
    2: (0.6, 0.4),
    3: (0.4, 0.35, 0.25),
    4: (0.3, 0.27, 0.23, 0.20),
}


@dataclass(frozen=True)
class Kit:
    id: str
    label: str
    role_label: str
    verbs: Dict[str, float] = field(default_factory=dict)
    overwatch: float = 0.35
    spotter: bool = False
    lane_power: float = 3.0
    can_call_fire: bool = False
    can_revive: bool = False


KITS: Dict[str, Kit] = {
    "rifleman": Kit(
        "rifleman", "Rifleman", "Rifleman", {}, 0.35, False, 3.0, False, False
    ),
    "observer": Kit(
        "observer",
        "Scout / Observer",
        "Observer",
        {"recon": 0.4, "stop_patrol": 0.85},
        0.0,
        True,
        2.6,
        False,
        False,
    ),
    "sniper": Kit(
        "sniper",
        "Sniper",
        "Sniper",
        {"recon": 0.6, "stop_patrol": 0.6},
        0.70,
        False,
        2.5,
        False,
        False,
    ),
    "lewis": Kit(
        "lewis",
        "Lewis Gunner",
        "Lewis Gunner",
        {"stop_patrol": 0.8},
        0.72,
        False,
        5.0,
        False,
        False,
    ),
    "bomber": Kit(
        "bomber",
        "Bomber / Sapper",
        "Bomber",
        {"cut_wire": 0.28, "bomb_dugout": 0.375, "stop_patrol": 0.72},
        0.35,
        False,
        3.4,
        False,
        False,
    ),
    "signaller": Kit(
        "signaller",
        "Signaller",
        "Signaller",
        {"report": 0.25, "recon": 0.8, "stop_patrol": 0.9},
        0.35,
        False,
        2.6,
        True,
        False,
    ),
    "stretcher": Kit(
        "stretcher",
        "Stretcher-bearer",
        "Stretcher-bearer",
        {},
        0.35,
        False,
        2.6,
        False,
        True,
    ),
}


@dataclass(frozen=True)
class Bracket:
    players: int
    wave_mult: float
    active_lanes: int
    lane_power_mult: float
    defender_mult: float
    frontage: int


BRACKETS: Dict[int, Bracket] = {
    1: Bracket(1, 0.40, 1, 1.70, 0.70, 1),
    2: Bracket(2, 0.55, 2, 1.20, 0.85, 2),
    3: Bracket(3, 0.65, 2, 1.00, 0.95, 2),
    4: Bracket(4, 1.00, 3, 1.00, 1.00, 2),
    5: Bracket(5, 1.15, 3, 1.00, 1.10, 2),
    6: Bracket(6, 1.30, 4, 1.00, 1.15, 2),
    7: Bracket(7, 1.45, 4, 1.00, 1.20, 2),
}


@dataclass
class Agent:
    name: str
    kit: Kit
    traits: Tuple[str, ...] = ()
    leech: bool = False
    dist: float = 0.0
    target_dist: float = 0.0
    alive: bool = True
    downed: bool = False
    downed_at: float = -1.0
    revive_target: Optional["Agent"] = None
    revive_finish: float = 0.0
    risk: float = 0.0
    exposure_acc: float = 0.0
    pinned_ticks: float = 0.0
    shake_remaining: float = 0.0
    shake_applied: bool = False
    overwatch_duty: bool = False
    credits: Dict[str, int] = field(default_factory=dict)
    downs: int = 0


@dataclass(frozen=True)
class Spec:
    kit: str
    traits: Tuple[str, ...] = ()
    leech: bool = False


@dataclass
class Result:
    mission: str
    label: str
    players: int
    outcome: str
    duration: float
    dead: Tuple[str, ...]
    left_behind: Tuple[str, ...]
    downed_events: int
    revived_events: int
    breaches: float
    calls_fired: int
    credits: Dict[str, Dict[str, int]]
    log: Tuple[Tuple[float, str], ...]

    def time_text(self) -> str:
        total = int(round(self.duration))
        return f"{total // 60:02d}:{total % 60:02d}"


def build_agents(specs: Sequence[Spec]) -> List[Agent]:
    agents: List[Agent] = []
    for index, spec in enumerate(specs):
        agents.append(
            Agent(
                name="P%d" % (index + 1),
                kit=KITS[spec.kit],
                traits=tuple(spec.traits),
                leech=spec.leech,
            )
        )
    return agents


def credit(agent: Agent, key: str, amount: int = 1) -> None:
    agent.credits[key] = agent.credits.get(key, 0) + amount


def agent_can_revive(agent: Agent) -> bool:
    return agent.kit.can_revive or "stretcher_bearer" in agent.traits


def work_seconds(agent: Agent, verb: str, base_seconds: float) -> float:
    mult = agent.kit.verbs.get(verb, 1.0)
    if verb == "cut_wire" and "wire_wise" in agent.traits:
        mult = min(mult, 0.75)
    return base_seconds * mult


def is_free(agent: Agent) -> bool:
    return (
        agent.alive
        and not agent.downed
        and agent.revive_target is None
        and not agent.leech
    )


def down_agent(agent: Agent, now: float, log: List[Tuple[float, str]]) -> None:
    if not agent.alive or agent.downed:
        return
    agent.downed = True
    agent.downed_at = now
    agent.downs += 1
    if agent.revive_target is not None:
        agent.revive_target = None
    log.append((now, "%s downed" % agent.name))


def add_risk(agent: Agent, tokens: float, now: float, log: List[Tuple[float, str]]) -> None:
    if not agent.alive or agent.downed:
        return
    agent.risk += tokens
    while agent.risk >= DOWNED_RISK and agent.alive and not agent.downed:
        agent.risk -= DOWNED_RISK
        down_agent(agent, now, log)


def tick_revive(
    agents: Sequence[Agent], now: float, log: List[Tuple[float, str]]
) -> Tuple[int, int]:
    downed_count = 0
    revived_count = 0
    for agent in agents:
        if agent.alive and agent.downed:
            if now - agent.downed_at >= BLEEDOUT_SECONDS:
                agent.downed = False
                agent.alive = False
                log.append((now, "%s bleed out" % agent.name))
            else:
                downed_count += 1
    for target in agents:
        if not target.alive or not target.downed:
            continue
        already = any(
            a.alive and a.revive_target is target for a in agents
        )
        if already:
            continue
        for cand in agents:
            if cand is target or not cand.alive or cand.downed or cand.leech:
                continue
            if cand.revive_target is not None or not agent_can_revive(cand):
                continue
            cand.revive_target = target
            cand.revive_finish = now + REVIVE_SECONDS
            log.append((now, "%s starts revive on %s" % (cand.name, target.name)))
            break
    for agent in agents:
        if agent.revive_target is None:
            continue
        target = agent.revive_target
        if not agent.alive or agent.downed:
            agent.revive_target = None
            continue
        if not target.alive or not target.downed:
            agent.revive_target = None
            continue
        if now >= agent.revive_finish:
            if now - target.downed_at <= BLEEDOUT_SECONDS:
                target.downed = False
                target.downed_at = -1.0
                target.risk = 0.0
                target.exposure_acc = 0.0
                credit(agent, "revive")
                revived_count += 1
                log.append((now, "%s revived %s" % (agent.name, target.name)))
            agent.revive_target = None
    return 0, revived_count


def move_agent(agent: Agent, dt: float, speed: float = 1.0) -> None:
    if not agent.alive or agent.downed or agent.revive_target is not None:
        return
    if agent.shake_remaining > 0.0:
        agent.shake_remaining = max(0.0, agent.shake_remaining - dt)
        return
    if agent.dist < agent.target_dist:
        agent.dist = min(agent.target_dist, agent.dist + dt * speed)
    elif agent.dist > agent.target_dist:
        agent.dist = max(agent.target_dist, agent.dist - dt * speed)


def at_dist(agent: Agent, target: float) -> bool:
    return abs(agent.dist - target) <= 1e-6


def crew_pin(crew: Sequence[Agent]) -> float:
    fire = sum(a.kit.overwatch for a in crew)
    if fire <= 0.0:
        return 0.0
    if any(a.kit.spotter for a in crew):
        fire += SPOTTER_BONUS
    return fire


def choose_overwatch(agents: Sequence[Agent]) -> List[Agent]:
    candidates = [a for a in agents if a.alive and not a.leech]
    if len(candidates) <= 1:
        return []
    best_key: Optional[Tuple[int, float, Tuple[str, ...]]] = None
    best_crew: List[Agent] = []
    max_size = len(candidates) - 1
    for size in range(1, max_size + 1):
        for combo in itertools.combinations(candidates, size):
            pin = crew_pin(combo)
            if pin < PIN_THRESHOLD:
                continue
            key = (size, -pin, tuple(sorted(a.name for a in combo)))
            if best_key is None or key < best_key:
                best_key = key
                best_crew = list(combo)
        if best_crew:
            break
    return best_crew


def assign_lanes(
    defenders: Sequence[Agent], threats: Sequence[float], power_mult: float
) -> Tuple[List[List[Agent]], List[float]]:
    count = len(threats)
    remaining = list(threats)
    lanes: List[List[Agent]] = [[] for _ in range(count)]
    order = sorted(defenders, key=lambda a: (-a.kit.lane_power, a.name))
    for agent in order:
        idx = max(range(count), key=lambda i: (remaining[i], -i))
        if remaining[idx] <= 0.0:
            idx = 0
        lanes[idx].append(agent)
        remaining[idx] -= agent.kit.lane_power * power_mult
    deficits = [max(0.0, remaining[i]) for i in range(count)]
    return lanes, deficits


def pick_caller(agents: Sequence[Agent]) -> Optional[Agent]:
    living = [a for a in agents if is_free(a)]
    if not living:
        living = [a for a in agents if a.alive and not a.downed and not a.leech]
    if not living:
        return None
    for agent in sorted(living, key=lambda a: a.name):
        if agent.kit.can_call_fire:
            return agent
    return sorted(living, key=lambda a: a.name)[0]


def run_defense_wave(
    agents: Sequence[Agent],
    now: float,
    wave_size: int,
    repel_seconds: float,
    lane_count: int,
    bracket: Bracket,
    call_state: Dict[str, object],
    registered: bool,
    log: List[Tuple[float, str]],
    allow_call: bool = True,
) -> Tuple[float, Dict[str, float]]:
    stats = {"downed": 0.0, "revived": 0.0, "breaches": 0.0, "calls": 0.0}
    weights = LANE_WEIGHTS[lane_count]
    threats = [wave_size * w for w in weights]
    if allow_call and not bool(call_state.get("used", False)):
        caller = pick_caller(agents)
        if caller is not None:
            call_state["used"] = True
            hits = 2 if (caller.kit.can_call_fire and registered) else 1
            order = sorted(range(lane_count), key=lambda i: (-threats[i], i))
            for idx in order[:hits]:
                threats[idx] = 0.0
            credit(caller, "called_fire")
            stats["calls"] += 1.0
            log.append((now, "%s called fire on %d lane(s)" % (caller.name, hits)))
    if all(t <= 0.0 for t in threats):
        end = now + repel_seconds * 0.5
        while now < end:
            now = round(now + TICK, 3)
            downed, revived = tick_revive(agents, now, log)
            stats["downed"] += downed
            stats["revived"] += revived
            if all(not a.alive for a in agents):
                break
        return now, stats
    start = now
    token_acc = 0.0
    extra_time = 0.0
    breach_total = 0.0
    credited_lanes = set()
    while True:
        defenders = [a for a in agents if is_free(a)]
        lanes, deficits = assign_lanes(defenders, threats, bracket.lane_power_mult)
        total_deficit = sum(deficits)
        if total_deficit <= 0.0:
            for idx, members in enumerate(lanes):
                if threats[idx] > 0.0 and idx not in credited_lanes:
                    for member in members:
                        credit(member, "held_lane")
                    credited_lanes.add(idx)
        else:
            extra_time = min(40.0, extra_time + total_deficit * 0.6 * TICK)
            breach_total += total_deficit * TICK
            token_acc += total_deficit * TICK / 12.0
            while token_acc >= 1.0:
                token_acc -= 1.0
                candidates = [a for a in agents if a.alive and not a.downed]
                if candidates:
                    target = min(candidates, key=lambda a: (a.risk, a.name))
                    add_risk(target, 1.0, now, log)
        now = round(now + TICK, 3)
        downed, revived = tick_revive(agents, now, log)
        stats["downed"] += downed
        stats["revived"] += revived
        if all(not a.alive for a in agents):
            break
        if now - start >= repel_seconds + extra_time:
            break
    stats["breaches"] = breach_total
    return now, stats


def wait_until(
    agents: Sequence[Agent],
    now: float,
    until: float,
    log: List[Tuple[float, str]],
    stats: Dict[str, float],
    move: bool = True,
) -> float:
    while now < until - 1e-9:
        for agent in agents:
            if move:
                move_agent(agent, TICK)
        now = round(now + TICK, 3)
        downed, revived = tick_revive(agents, now, log)
        stats["downed"] += downed
        stats["revived"] += revived
        if all(not a.alive for a in agents):
            return now
    return now


def collect_credits(agents: Sequence[Agent], prefix: str = "") -> Dict[str, Dict[str, int]]:
    out: Dict[str, Dict[str, int]] = {}
    for agent in agents:
        key = prefix + agent.name
        out[key] = dict(agent.credits)
    return out


def simulate_push(
    specs: Sequence[Spec],
    label: str = "",
    skip_wire_cut: bool = False,
    rush: bool = False,
) -> Result:
    agents = build_agents(specs)
    bracket = BRACKETS[len(agents)]
    route = [0.0, 20.0, 75.0, 115.0, 123.0, 129.0, 137.0, 145.0, 155.0]
    log: List[Tuple[float, str]] = []
    stats = {"downed": 0, "revived": 0, "breaches": 0.0, "calls": 0}
    now = 0.0
    prep = 65.0
    mg_active_until = prep + 95.0
    shell_gap_time = prep + 260.0
    outcome = "completed"
    wire_open = False
    wire_worker: Optional[Agent] = None
    wire_progress = 0.0
    wire_exposure = 0.0
    wire_cut_time = 0.0

    over_crew = choose_overwatch(agents)
    for agent in agents:
        agent.overwatch_duty = agent in over_crew

    # prep phase at assembly
    now = wait_until(agents, now, prep, log, stats)
    log.append((now, "zero hour whistle"))

    # breach phase: assign movement goals
    for agent in agents:
        if agent.overwatch_duty:
            agent.target_dist = route[1]
        elif over_crew:
            agent.target_dist = route[3]
        else:
            agent.target_dist = route[1] if not rush else route[3]

    breach_phase = True
    overwatch_credited = False
    while breach_phase:
        pin = crew_pin(
            [
                a
                for a in agents
                if a.overwatch_duty and a.alive and not a.downed and a.revive_target is None
            ]
        )
        # release overwatch crew once MG is silenced or crossers are in the trench
        crossers_in = any(
            a.alive and not a.overwatch_duty and a.dist >= route[3] - 1e-6
            for a in agents
        )
        if over_crew and (now >= mg_active_until - 1e-9 or crossers_in):
            for agent in over_crew:
                if agent.overwatch_duty:
                    agent.overwatch_duty = False
                    agent.target_dist = route[3]
                    if not overwatch_credited:
                        credit(agent, "overwatch")
            overwatch_credited = True
        # movement + crossing exposure
        for agent in agents:
            if (
                not over_crew
                and not rush
                and agent.alive
                and not agent.downed
                and agent.dist >= route[1] - 1e-6
                and now < mg_active_until - 1e-9
            ):
                agent.target_dist = route[1]
            elif (
                not over_crew
                and not rush
                and agent.alive
                and now >= mg_active_until - 1e-9
                and agent.target_dist < route[3] - 1e-6
            ):
                agent.target_dist = route[3]
            if not wire_open and agent.target_dist > route[2]:
                if agent.dist >= route[2] - 1e-6:
                    agent.target_dist = route[2]
            elif wire_open and agent.target_dist < route[3] and agent.dist >= route[2] - 1e-6:
                agent.target_dist = route[3]
            in_crossing = (
                agent.alive
                and not agent.downed
                and not agent.overwatch_duty
                and route[1] + 1e-6 < agent.dist < route[3] - 1e-6
            )
            pinned = now < mg_active_until - 1e-9 and pin < PIN_THRESHOLD
            if pinned and (in_crossing or (at_dist(agent, route[2]) and not wire_open)):
                speed = 0.2 if in_crossing else 1.0
                move_agent(agent, TICK, speed=speed)
                agent.pinned_ticks += TICK
                agent.exposure_acc += TICK
                while agent.exposure_acc >= 10.0:
                    agent.exposure_acc -= 10.0
                    add_risk(agent, 1.0, now, log)
            else:
                if (
                    agent.pinned_ticks >= 15.0
                    and not agent.shake_applied
                    and now >= mg_active_until - 1e-9
                ):
                    agent.shake_remaining = 20.0
                    agent.shake_applied = True
                move_agent(agent, TICK)
        # wire cutting
        if not wire_open and not skip_wire_cut:
            gathered = [
                a
                for a in agents
                if is_free(a) and a.dist >= route[2] - 1e-6
            ]
            if wire_worker is not None and wire_worker not in gathered:
                wire_worker = None
            if wire_worker is None and gathered:
                wire_worker = min(
                    gathered,
                    key=lambda a: (work_seconds(a, "cut_wire", 9.0), a.name),
                )
            if wire_worker is not None:
                duration = work_seconds(wire_worker, "cut_wire", 9.0)
                under_fire = now < mg_active_until - 1e-9 and pin < PIN_THRESHOLD
                factor = 0.5 if under_fire else 1.0
                wire_progress += TICK / duration * factor
                if under_fire:
                    wire_exposure += TICK
                    while wire_exposure >= 4.0:
                        wire_exposure -= 4.0
                        add_risk(wire_worker, 1.0, now, log)
                if wire_progress >= 1.0:
                    wire_open = True
                    wire_cut_time = now
                    credit(wire_worker, "wire_cut")
                    log.append((now, "%s cut wire" % wire_worker.name))
        if not wire_open and now >= shell_gap_time - 1e-9:
            wire_open = True
            wire_cut_time = now
            log.append((now, "shell-cut gap open"))
        now = round(now + TICK, 3)
        downed, revived = tick_revive(agents, now, log)
        stats["downed"] += downed
        stats["revived"] += revived
        if all(not a.alive for a in agents):
            outcome = "failed"
            breach_phase = False
            break
        if any(a.alive and a.dist >= route[3] - 1e-6 for a in agents):
            breach_phase = False
            log.append((now, "section enters opposing trench"))

    # trench phase
    steps = [
        {"id": "bay1", "node": 4, "kind": "clear", "seconds": 36.0},
        {"id": "dugout", "node": 5, "kind": "dugout", "seconds": 8.0, "fuse": 3.0},
        {"id": "traverse", "node": 6, "kind": "clear", "seconds": 29.0},
        {"id": "bay2", "node": 7, "kind": "clear", "seconds": 38.0},
        {
            "id": "strongpoint",
            "node": 8,
            "kind": "strongpoint",
            "seconds": 46.0,
            "capture": 14.0,
        },
        {"id": "report", "node": 8, "kind": "report", "seconds": 8.0},
    ]
    step_index = 0
    step_progress = 0.0
    capture_progress = 0.0
    step_phase = "work"
    step_wait_until = 0.0
    step_contrib: Dict[str, float] = {}
    report_done_at: Optional[float] = None
    wave0_start = 0.0

    while outcome == "completed" and report_done_at is None:
        step = steps[step_index]
        node_dist = route[int(step["node"])]
        for agent in agents:
            if is_free(agent) or (agent.alive and not agent.downed and agent.revive_target is None):
                if not agent.leech and not agent.overwatch_duty:
                    agent.target_dist = node_dist
        pin = crew_pin(
            [
                a
                for a in agents
                if a.overwatch_duty and a.alive and not a.downed and a.revive_target is None
            ]
        )
        if over_crew and now >= mg_active_until - 1e-9:
            for agent in over_crew:
                if agent.overwatch_duty:
                    agent.overwatch_duty = False
        for agent in agents:
            if is_free(agent) and agent.pinned_ticks >= 15.0 and not agent.shake_applied and now >= mg_active_until - 1e-9:
                agent.shake_remaining = 20.0
                agent.shake_applied = True
            if not agent.overwatch_duty:
                move_agent(agent, TICK)
        now = round(now + TICK, 3)
        downed, revived = tick_revive(agents, now, log)
        stats["downed"] += downed
        stats["revived"] += revived
        if all(not a.alive for a in agents):
            outcome = "failed"
            break
        if now < step_wait_until - 1e-9:
            continue
        present = [a for a in agents if is_free(a) and at_dist(a, node_dist)]
        kind = str(step["kind"])
        progressed = False
        if kind == "clear" or kind == "strongpoint":
            if step_phase == "work":
                total = float(step["seconds"]) * bracket.defender_mult
                workers = sorted(present, key=lambda a: a.name)[: bracket.frontage]
                if workers:
                    bonus = 1.1 if any(a.kit.spotter for a in present) else 1.0
                    for worker in workers:
                        share = TICK / total * bonus
                        step_progress += share
                        step_contrib[worker.name] = step_contrib.get(worker.name, 0.0) + share
                    progressed = True
                if step_progress >= 1.0 - 1e-9:
                    for agent in agents:
                        if step_contrib.get(agent.name, 0.0) >= 0.1:
                            credit(agent, "assault")
                    if kind == "clear":
                        log.append((now, "%s cleared" % step["id"]))
                        step_index += 1
                        step_progress = 0.0
                        step_contrib = {}
                    else:
                        step_phase = "capture"
                        capture_progress = 0.0
                        step_contrib = {}
            else:
                total_capture = float(step["capture"])
                present_sorted = sorted(present, key=lambda a: a.name)
                if present_sorted:
                    capture_progress += TICK / total_capture
                    progressed = True
                    step_contrib[present_sorted[0].name] = step_contrib.get(present_sorted[0].name, 0.0) + TICK / total_capture
                if capture_progress >= 1.0 - 1e-9:
                    for agent in agents:
                        if step_contrib.get(agent.name, 0.0) >= 0.1:
                            credit(agent, "assault")
                    log.append((now, "strongpoint captured"))
                    step_index += 1
                    step_progress = 0.0
                    step_contrib = {}
                    step_phase = "work"
        elif kind == "dugout":
            candidates = sorted(
                present, key=lambda a: (work_seconds(a, "bomb_dugout", 8.0), a.name)
            )
            if candidates:
                worker = candidates[0]
                duration = work_seconds(worker, "bomb_dugout", 8.0)
                step_progress += TICK / duration
                step_contrib[worker.name] = step_contrib.get(worker.name, 0.0) + TICK / duration
                progressed = True
                if step_progress >= 1.0 - 1e-9:
                    credit(worker, "dugout")
                    if len(present) < 2:
                        add_risk(worker, 2.0, now, log)
                    log.append((now, "%s planted dugout charge" % worker.name))
                    step_wait_until = now + float(step["fuse"])
                    step_index += 1
                    step_progress = 0.0
                    step_contrib = {}
        elif kind == "report":
            candidates = sorted(
                present, key=lambda a: (work_seconds(a, "report", 8.0), a.name)
            )
            if candidates:
                worker = candidates[0]
                duration = work_seconds(worker, "report", 8.0)
                step_progress += TICK / duration
                step_contrib[worker.name] = step_contrib.get(worker.name, 0.0) + TICK / duration
                progressed = True
                if step_progress >= 1.0 - 1e-9:
                    credit(worker, "report")
                    log.append((now, "%s reported strongpoint held" % worker.name))
                    report_done_at = now
                    wave0_start = now + 45.0 + 24.0
        if not progressed and step_index >= len(steps):
            break

    # counterattack + relief
    casualties: Tuple[str, ...] = ()
    left_behind: Tuple[str, ...] = ()
    if outcome == "completed":
        for agent in agents:
            if agent.alive and not agent.downed:
                agent.target_dist = route[8]
        now = wait_until(agents, now, wave0_start, log, stats)
        if all(not a.alive for a in agents):
            outcome = "failed"
        waves = [(4, 44.0, 0.0), (6, 52.0, 30.0), (4, 38.0, 26.0)]
        call_state: Dict[str, object] = {"used": False}
        registered = False
        scaled_sizes = [
            max(1, int(math.ceil(base * bracket.wave_mult))) for base, _, _ in waves
        ]
        max_wave_index = max(range(len(scaled_sizes)), key=lambda i: (scaled_sizes[i], i))
        for index, (base_size, repel, delay_after) in enumerate(waves):
            if outcome != "completed":
                break
            if index > 0 and delay_after > 0.0:
                now = wait_until(agents, now, now + delay_after, log, stats)
                if all(not a.alive for a in agents):
                    outcome = "failed"
                    break
            size = scaled_sizes[index]
            lanes = min(4, bracket.active_lanes)
            now, wave_stats = run_defense_wave(
                agents,
                now,
                size,
                repel,
                lanes,
                bracket,
                call_state,
                registered,
                log,
                allow_call=index == max_wave_index,
            )
            stats["downed"] += int(wave_stats["downed"])
            stats["revived"] += int(wave_stats["revived"])
            stats["breaches"] += float(wave_stats["breaches"])
            stats["calls"] += int(wave_stats["calls"])
            if all(not a.alive for a in agents):
                outcome = "failed"
        if outcome == "completed":
            now = wait_until(agents, now, now + 35.0, log, stats)
            left_behind = tuple(a.name for a in agents if a.alive and a.downed)
            for agent in agents:
                if agent.alive and agent.downed:
                    agent.downed = False
                    agent.alive = False
            if all(not a.alive for a in agents):
                outcome = "failed"

    dead = tuple(a.name for a in agents if not a.alive and a.name not in left_behind)
    return Result(
        mission="push",
        label=label,
        players=len(agents),
        outcome=outcome,
        duration=now,
        dead=dead,
        left_behind=left_behind,
        downed_events=sum(a.downs for a in agents),
        revived_events=sum(a.credits.get("revive", 0) for a in agents),
        breaches=round(float(stats["breaches"]), 1),
        calls_fired=int(stats["calls"]),
        credits=collect_credits(agents),
        log=tuple(log),
    )


def simulate_stand_to(
    specs: Sequence[Spec],
    label: str = "",
    skip_patrol: bool = False,
    skip_recon: bool = False,
    disable_call_fire: bool = False,
) -> Result:
    agents = build_agents(specs)
    bracket = BRACKETS[len(agents)]
    route = [0.0, 6.0, 14.0, 30.0]  # bay, traverse, strongpoint, sap head
    log: List[Tuple[float, str]] = []
    stats = {"downed": 0, "revived": 0, "breaches": 0.0, "calls": 0}
    now = 0.0
    outcome = "completed"
    left_behind: Tuple[str, ...] = ()
    prep_end = 75.0
    assault_end = 265.0
    consolidate_end = 360.0

    now = wait_until(agents, now, prep_end, log, stats)
    # assault phase: stop the wire-cutting patrol at the sap head
    patrol_worker: Optional[Agent] = None
    if not skip_patrol:
        candidates = sorted(
            [a for a in agents if is_free(a)],
            key=lambda a: (work_seconds(a, "stop_patrol", 25.0), a.name),
        )
        if candidates:
            patrol_worker = candidates[0]
    for agent in agents:
        if agent.leech:
            agent.target_dist = 0.0
        elif agent is patrol_worker:
            agent.target_dist = route[3]
        else:
            agent.target_dist = route[2]
    patrol_progress = 0.0
    patrol_stopped = False
    while now < assault_end - 1e-9:
        for agent in agents:
            move_agent(agent, TICK)
        if patrol_worker is not None and is_free(patrol_worker) and at_dist(patrol_worker, route[3]):
            duration = work_seconds(patrol_worker, "stop_patrol", 25.0)
            patrol_progress += TICK / duration
            if patrol_progress >= 1.0 - 1e-9 and not patrol_stopped:
                patrol_stopped = True
                credit(patrol_worker, "stopped_patrol")
                log.append((now, "%s stopped the patrol" % patrol_worker.name))
                patrol_worker.target_dist = route[2]
        now = round(now + TICK, 3)
        downed, revived = tick_revive(agents, now, log)
        stats["downed"] += downed
        stats["revived"] += revived
        if all(not a.alive for a in agents):
            outcome = "failed"
            break
    wire_cut = not patrol_stopped
    if wire_cut:
        log.append((now, "opposing patrol cut the wire"))

    # consolidate: optional recon of assembly lanes
    registered = False
    if outcome == "completed":
        for agent in agents:
            if agent.leech:
                agent.target_dist = 0.0
            else:
                agent.target_dist = route[2]
        recon_worker: Optional[Agent] = None
        if not skip_recon:
            candidates = sorted(
                [a for a in agents if is_free(a)],
                key=lambda a: (work_seconds(a, "recon", 20.0), a.name),
            )
            if candidates:
                recon_worker = candidates[0]
        recon_progress = 0.0
        while now < consolidate_end - 1e-9:
            for agent in agents:
                move_agent(agent, TICK)
            if (
                recon_worker is not None
                and is_free(recon_worker)
                and at_dist(recon_worker, route[2])
            ):
                duration = work_seconds(recon_worker, "recon", 20.0)
                recon_progress += TICK / duration
                if recon_progress >= 1.0 - 1e-9 and not registered:
                    registered = True
                    credit(recon_worker, "recon")
                    log.append((now, "%s reported assembly lanes" % recon_worker.name))
            now = round(now + TICK, 3)
            downed, revived = tick_revive(agents, now, log)
            stats["downed"] += downed
            stats["revived"] += revived
            if all(not a.alive for a in agents):
                outcome = "failed"
                break

    # counterattack
    if outcome == "completed":
        warning_end = consolidate_end + 15.0
        for agent in agents:
            if not agent.leech:
                agent.target_dist = route[2]
        now = wait_until(agents, now, warning_end, log, stats)
        waves = [(6, 70.0, 25.0), (8, 80.0, 20.0), (12, 95.0, 0.0)]
        call_state: Dict[str, object] = {"used": False}
        scaled_sizes = []
        for base, _, _ in waves:
            value = max(1, int(math.ceil(base * bracket.wave_mult)))
            if wire_cut:
                value = max(1, int(math.ceil(value * 1.25)))
            scaled_sizes.append(value)
        max_wave_index = max(range(len(scaled_sizes)), key=lambda i: (scaled_sizes[i], i))
        for index, (base_size, repel, delay_after) in enumerate(waves):
            if outcome != "completed":
                break
            if index > 0 and delay_after > 0.0:
                now = wait_until(agents, now, now + delay_after, log, stats)
                if all(not a.alive for a in agents):
                    outcome = "failed"
                    break
            size = scaled_sizes[index]
            lanes = min(4, bracket.active_lanes + (1 if wire_cut else 0))
            now, wave_stats = run_defense_wave(
                agents,
                now,
                size,
                repel,
                lanes,
                bracket,
                call_state,
                registered,
                log,
                allow_call=(index == max_wave_index and not disable_call_fire),
            )
            stats["downed"] += int(wave_stats["downed"])
            stats["revived"] += int(wave_stats["revived"])
            stats["breaches"] += float(wave_stats["breaches"])
            stats["calls"] += int(wave_stats["calls"])
            if all(not a.alive for a in agents):
                outcome = "failed"
        if outcome == "completed":
            now = wait_until(agents, now, now + 70.0, log, stats)
            left_behind = tuple(a.name for a in agents if a.alive and a.downed)
            for agent in agents:
                if agent.alive and agent.downed:
                    agent.downed = False
                    agent.alive = False
            if all(not a.alive for a in agents):
                outcome = "failed"

    dead = tuple(a.name for a in agents if not a.alive and a.name not in left_behind)
    return Result(
        mission="stand_to",
        label=label,
        players=len(agents),
        outcome=outcome,
        duration=now,
        dead=dead,
        left_behind=left_behind,
        downed_events=sum(a.downs for a in agents),
        revived_events=sum(a.credits.get("revive", 0) for a in agents),
        breaches=round(float(stats["breaches"]), 1),
        calls_fired=int(stats["calls"]),
        credits=collect_credits(agents),
        log=tuple(log),
    )


def coverage_rows(specs: Sequence[Spec]) -> List[str]:
    agents = build_agents(specs)
    rows: List[str] = []
    checks = [
        ("wire cut", "cut_wire", 9.0),
        ("dugout charge", "bomb_dugout", 8.0),
        ("phone report", "report", 8.0),
        ("stop patrol", "stop_patrol", 25.0),
        ("recon lanes", "recon", 20.0),
    ]
    for label, verb, base in checks:
        parts: List[str] = []
        best = min(work_seconds(a, verb, base) for a in agents)
        carriers = [
            a.name for a in sorted(agents, key=lambda x: x.name)
            if abs(work_seconds(a, verb, base) - best) < 1e-6
        ]
        parts.append("%s %.1fs" % ("+".join(carriers), best))
        parts.append("generic %.1fs" % base)
        rows.append("%s: %s" % (label, ", ".join(parts)))
    pin_candidates = [
        "%s %.2f" % (a.name, a.kit.overwatch + (SPOTTER_BONUS if a.kit.spotter else 0.0))
        for a in agents
    ]
    rows.append("overwatch: " + ", ".join(pin_candidates) + " (pin >= %.2f)" % PIN_THRESHOLD)
    revivers = [a.name for a in agents if agent_can_revive(a)]
    rows.append("revive: " + (", ".join(revivers) if revivers else "none (solo/no satchel)"))
    callers = [a.name for a in agents if a.kit.can_call_fire]
    rows.append("call fire fast: " + (", ".join(callers) if callers else "none (generic only)"))
    return rows


def spec_list(*items: Tuple[object, ...]) -> List[Spec]:
    out: List[Spec] = []
    for item in items:
        if isinstance(item, Spec):
            out.append(item)
        elif isinstance(item, str):
            if item.endswith(":leech"):
                out.append(Spec(item.split(":")[0], (), True))
            else:
                out.append(Spec(item))
        else:
            out.append(Spec(*item))  # type: ignore[arg-type]
    return out


SOLO = spec_list("rifleman")
DUO = spec_list("rifleman", "bomber")
TRIO = spec_list("rifleman", "bomber", "signaller")
MIXED4 = spec_list("rifleman", "bomber", "lewis", "signaller")
MIXED4_AID = spec_list("rifleman", "bomber", "lewis", "stretcher")
ALL_RIFLE4 = spec_list("rifleman", "rifleman", "rifleman", "rifleman")
AID_RIFLE4 = spec_list(
    "rifleman", "rifleman", "rifleman", Spec("rifleman", ("stretcher_bearer",))
)
LEECH4 = spec_list("rifleman", "bomber", "lewis", "rifleman:leech")
MIXED7 = spec_list(
    "rifleman", "bomber", "lewis", "signaller", "observer", "sniper", "stretcher"
)
MIXED6 = spec_list("rifleman", "bomber", "lewis", "signaller", "observer", "stretcher")


def run_all() -> List[Result]:
    results: List[Result] = []
    results.append(simulate_push(SOLO, "solo rifleman"))
    results.append(simulate_push(SOLO, "solo rifleman rush", rush=True))
    results.append(simulate_push(DUO, "duo rifle+bomber"))
    results.append(simulate_push(TRIO, "trio rifle+bomber+signaller"))
    results.append(simulate_push(MIXED4, "4 mixed"))
    results.append(simulate_push(ALL_RIFLE4, "4 riflemen"))
    results.append(simulate_push(LEECH4, "4 mixed + leech"))
    results.append(simulate_push(MIXED7, "7 mixed"))
    results.append(simulate_stand_to(SOLO, "solo rifleman"))
    results.append(simulate_stand_to(SOLO, "solo skips patrol", skip_patrol=True))
    results.append(simulate_stand_to(DUO, "duo rifle+bomber"))
    results.append(simulate_stand_to(TRIO, "trio rifle+bomber+signaller"))
    results.append(simulate_stand_to(MIXED4_AID, "4 mixed + aid"))
    results.append(simulate_stand_to(ALL_RIFLE4, "4 riflemen"))
    results.append(
        simulate_stand_to(
            AID_RIFLE4, "4 riflemen no call + aid", disable_call_fire=True
        )
    )
    results.append(simulate_stand_to(LEECH4, "4 mixed + leech"))
    results.append(simulate_stand_to(MIXED6, "6 mixed"))
    results.append(simulate_stand_to(MIXED7, "7 mixed"))
    return results


def self_check(results: Sequence[Result]) -> None:
    by_label = {(r.mission, r.label): r for r in results}
    # determinism
    a = simulate_push(MIXED4, "repeat")
    b = simulate_push(MIXED4, "repeat")
    assert a.duration == b.duration and a.credits == b.credits and a.log == b.log
    assert simulate_stand_to(MIXED4_AID, "repeat").credits == simulate_stand_to(MIXED4_AID, "repeat").credits
    # every required crew task has a generic fallback and no task is hard locked
    assert work_seconds(build_agents(SOLO)[0], "cut_wire", 9.0) == 9.0
    assert work_seconds(build_agents(SOLO)[0], "bomb_dugout", 8.0) == 8.0
    assert work_seconds(build_agents(SOLO)[0], "report", 8.0) == 8.0
    assert work_seconds(build_agents(SOLO)[0], "stop_patrol", 25.0) == 25.0
    assert work_seconds(build_agents(SOLO)[0], "recon", 20.0) == 20.0
    # overwatch synergy
    rifle = build_agents(spec_list("rifleman"))[0]
    observer = build_agents(spec_list("observer"))[0]
    sniper = build_agents(spec_list("sniper"))[0]
    lewis = build_agents(spec_list("lewis"))[0]
    assert crew_pin([rifle]) < PIN_THRESHOLD
    assert crew_pin([rifle, observer]) >= PIN_THRESHOLD
    assert crew_pin([sniper]) >= PIN_THRESHOLD
    assert crew_pin([lewis]) >= PIN_THRESHOLD
    assert observer.kit.overwatch == 0.0
    # revive requires satchel or stretcher trait; no self-revive; solo bleeds out
    unit_log: List[Tuple[float, str]] = []
    rescue = build_agents(spec_list("rifleman", "stretcher", "rifleman"))
    down_agent(rescue[0], 0.0, unit_log)
    for step in range(1, 8):
        tick_revive(rescue, float(step), unit_log)
    assert rescue[0].alive and not rescue[0].downed
    assert rescue[1].credits.get("revive") == 1
    no_rescue = build_agents(spec_list("rifleman", "rifleman"))
    down_agent(no_rescue[0], 0.0, unit_log)
    for step in range(1, 8):
        tick_revive(no_rescue, float(step), unit_log)
    assert no_rescue[0].alive and no_rescue[0].downed
    for step in range(8, 35):
        tick_revive(no_rescue, float(step), unit_log)
    assert not no_rescue[0].alive
    trait_only = build_agents(spec_list(Spec("rifleman", ("stretcher_bearer",)), "rifleman"))
    assert agent_can_revive(trait_only[0])
    assert "wire_wise" in ("wire_wise",)
    assert work_seconds(build_agents(spec_list(Spec("rifleman", ("wire_wise",))))[0], "cut_wire", 9.0) == 6.75
    # solo viability
    solo_push = by_label[("push", "solo rifleman")]
    assert solo_push.outcome == "completed" and solo_push.duration <= 900.0
    assert not solo_push.dead and not solo_push.left_behind
    solo_st = by_label[("stand_to", "solo rifleman")]
    assert solo_st.outcome == "completed" and solo_st.duration <= 840.0
    assert not solo_st.dead
    # teamwork benefits
    mixed4 = by_label[("push", "4 mixed")]
    assert mixed4.outcome == "completed" and mixed4.duration < solo_push.duration
    assert mixed4.breaches == 0.0
    assert mixed4.credits["P2"].get("wire_cut", 0) == 1
    assert mixed4.credits["P3"].get("overwatch", 0) == 1
    assert mixed4.credits["P4"].get("report", 0) == 1
    # all-rifle team completes via generic fallbacks/call fire
    all4 = by_label[("push", "4 riflemen")]
    assert all4.outcome == "completed"
    all4_st = by_label[("stand_to", "4 riflemen")]
    assert all4_st.outcome == "completed"
    # 1-7 scaling stays non-trivial and larger sections face more enemies
    assert mixed4.duration >= 600.0
    seven = by_label[("stand_to", "7 mixed")]
    assert seven.outcome == "completed" and seven.players == 7
    aid_run = by_label[("stand_to", "4 riflemen no call + aid")]
    assert aid_run.outcome == "completed"
    assert aid_run.revived_events >= 1 and aid_run.credits["P4"].get("revive", 0) >= 1
    # rushing solo trades risk for nothing
    rush = by_label[("push", "solo rifleman rush")]
    assert rush.downed_events > 0 or rush.dead or rush.left_behind
    # leech earns nothing and does not speed the team
    leech = by_label[("push", "4 mixed + leech")]
    assert leech.credits.get("P4") == {}
    assert leech.duration >= mixed4.duration
    # skipped patrol endangers solo defense
    skipped = by_label[("stand_to", "solo skips patrol")]
    assert skipped.downed_events > 0 or skipped.dead or skipped.breaches > 0.0


def print_results(results: Sequence[Result]) -> None:
    header = (
        f"{'mission':8} {'scenario':26} {'n':>2} {'time':>5} {'outcome':<9} "
        f"{'down':>4} {'rev':>3} {'breach':>7} {'dead/behind':<12} credits"
    )
    print(header)
    print("-" * len(header))
    for result in results:
        casualty = "/".join(result.dead) or "-"
        behind = "/".join(result.left_behind) or "-"
        credit_parts: List[str] = []
        for name in sorted(result.credits):
            items = result.credits[name]
            if not items:
                continue
            labels = ",".join("%s=%d" % (k, v) for k, v in sorted(items.items()))
            credit_parts.append("%s[%s]" % (name, labels))
        print(
            f"{result.mission:8} {result.label:26} {result.players:>2} {result.time_text():>5} "
            f"{result.outcome:<9} {result.downed_events:>4} {result.revived_events:>3} "
            f"{result.breaches:>7.1f} {(casualty + ' / ' + behind)[:12]:<12} "
            + " ".join(credit_parts)
        )


def main() -> None:
    results = run_all()
    print_results(results)
    print()
    for title, specs in (
        ("solo rifleman", SOLO),
        ("4 mixed", MIXED4),
        ("7 mixed", MIXED7),
    ):
        print(f"== coverage: {title} ==")
        for row in coverage_rows(specs):
            print("  " + row)
    self_check(results)
    print()
    print("self-check: PASS")


if __name__ == "__main__":
    main()
