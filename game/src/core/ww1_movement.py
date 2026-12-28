"""Deterministic WW1 heavy-simulation movement, stamina and traversal rules.

Pure rules only: speed multipliers, stamina-limited sprint, and contextual
vault/mantle/climb/ladder traversals validated against the Gate 0 capsule,
floor-snap and floor-angle constraints.
"""

from __future__ import annotations

import math
from dataclasses import dataclass
from typing import Any, Dict, Mapping, Optional

# Canonical Gate 0 and ww1_standards.json movement values.
WALK_SPEED_MPS = 2.4
CROUCH_SPEED_MPS = 1.4
SPRINT_SPEED_MPS = 4.2
ADS_SPEED_MULTIPLIER = 0.62
WEAPON_HANDLING_MULTIPLIER = 1.25
CAPSULE_RADIUS_M = 0.3
CAPSULE_DIAMETER_M = 0.6
FLOOR_SNAP_M = 0.35
MAX_FLOOR_ANGLE_DEG = 46.0

MAX_STAMINA = 180.0
SPRINT_DRAIN_PER_S = 9.0
SPRINT_RECOVERY_PER_S = 18.0
SPRINT_EXHAUST_COOLDOWN_S = 1.0
SPRINT_MIN_START_STAMINA = 5.0
AIM_RECOVERY_MULTIPLIER = 0.75
CROUCH_RECOVERY_MULTIPLIER = 0.9
STEP_HEIGHT_M = 0.55
JUMP_ENABLED = True
JUMP_VELOCITY_MPS = 5.7
JUMP_GRAVITY_MPS2 = 16.5
JUMP_COYOTE_S = 0.10
JUMP_BUFFER_S = 0.10
FALL_SAFE_HEIGHT_M = 1.8
FALL_DAMAGE_PER_M = 14.0
FALL_DAMAGE_MAX = 60.0
FALL_DAMAGE_MIN_HEALTH = 1.0

STANCES = ("stand", "crouch")
TRAVERSAL_KINDS = ("vault", "ladder", "climb", "mantle")


def _finite(value: Any, label: str) -> float:
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        raise ValueError(f"{label} must be numeric")
    number = float(value)
    if not math.isfinite(number):
        raise ValueError(f"{label} must be finite")
    return number


@dataclass(frozen=True)
class TraversalRule:
    """Constraints and timing formula for one contextual traversal."""

    kind: str
    min_height_m: float
    max_height_m: float
    max_gap_m: float
    min_clearance_m: float
    max_floor_angle_deg: float
    base_duration_s: float
    seconds_per_m: float
    base_stamina: float
    stamina_per_m: float
    mount_s: float = 0.0
    dismount_s: float = 0.0
    requires_ladder: bool = False

    def duration(self, height_m: float) -> float:
        return self.base_duration_s + self.mount_s + self.dismount_s + self.seconds_per_m * height_m

    def stamina_cost(self, height_m: float) -> float:
        return self.base_stamina + self.stamina_per_m * height_m


_TRAVERSAL_RULES: Dict[str, TraversalRule] = {
    "vault": TraversalRule(
        kind="vault",
        min_height_m=0.35,
        max_height_m=1.10,
        max_gap_m=1.6,
        min_clearance_m=CAPSULE_DIAMETER_M,
        max_floor_angle_deg=MAX_FLOOR_ANGLE_DEG,
        base_duration_s=0.55,
        seconds_per_m=0.35,
        base_stamina=4.0,
        stamina_per_m=3.0,
    ),
    "mantle": TraversalRule(
        kind="mantle",
        min_height_m=0.80,
        max_height_m=1.80,
        max_gap_m=0.6,
        min_clearance_m=CAPSULE_DIAMETER_M,
        max_floor_angle_deg=MAX_FLOOR_ANGLE_DEG,
        base_duration_s=0.85,
        seconds_per_m=0.30,
        base_stamina=6.0,
        stamina_per_m=4.0,
    ),
    "climb": TraversalRule(
        kind="climb",
        min_height_m=1.60,
        max_height_m=3.20,
        max_gap_m=0.8,
        min_clearance_m=CAPSULE_DIAMETER_M,
        max_floor_angle_deg=MAX_FLOOR_ANGLE_DEG,
        base_duration_s=1.10,
        seconds_per_m=0.35,
        base_stamina=10.0,
        stamina_per_m=5.0,
    ),
    "ladder": TraversalRule(
        kind="ladder",
        min_height_m=0.50,
        max_height_m=6.0,
        max_gap_m=1.0,
        min_clearance_m=CAPSULE_DIAMETER_M,
        max_floor_angle_deg=MAX_FLOOR_ANGLE_DEG,
        base_duration_s=0.0,
        seconds_per_m=1.0 / 1.1,
        base_stamina=3.0,
        stamina_per_m=1.5,
        mount_s=0.35,
        dismount_s=0.40,
        requires_ladder=True,
    ),
}


@dataclass(frozen=True)
class TraversalPlan:
    """Resolved deterministic traversal timing and constraints."""

    kind: str
    height_m: float
    clearance_m: float
    gap_m: float
    floor_angle_deg: float
    duration: float
    stamina_cost: float
    capsule_radius_m: float

    def to_dict(self) -> Dict[str, Any]:
        return {
            "kind": self.kind,
            "height_m": self.height_m,
            "clearance_m": self.clearance_m,
            "gap_m": self.gap_m,
            "floor_angle_deg": self.floor_angle_deg,
            "duration": self.duration,
            "stamina_cost": self.stamina_cost,
            "capsule_radius_m": self.capsule_radius_m,
        }

    @classmethod
    def from_dict(cls, data: Mapping[str, Any]) -> "TraversalPlan":
        return cls(**{key: data[key] for key in cls.__dataclass_fields__})


@dataclass(frozen=True)
class MovementActionResult:
    """Result of a stance, sprint, aim, traversal or jump request."""

    ok: bool
    reason: str = ""
    action: str = ""
    cancelled: str = ""
    duration: float = 0.0
    stamina_cost: float = 0.0


@dataclass(frozen=True)
class MovementStepResult:
    """Result snapshot of one deterministic movement step."""

    time: float
    dx: float
    dz: float
    distance: float
    speed: float
    stamina: float
    stance: str
    aiming: bool
    sprinting: bool
    traversal_active: str
    traversal_completed: str
    sprint_exhausted: bool


def traversal_rule(kind: str) -> TraversalRule:
    rule = _TRAVERSAL_RULES.get(kind)
    if rule is None:
        raise ValueError(f"unknown traversal kind: {kind!r}")
    return rule


def validate_traversal_geometry(
    kind: str,
    *,
    height_m: float,
    clearance_m: float = 1.0,
    gap_m: float = 0.0,
    floor_angle_deg: float = 0.0,
    has_ladder: bool = True,
) -> TraversalRule:
    """Validate geometry against a traversal rule or raise ValueError."""
    rule = traversal_rule(kind)
    height = _finite(height_m, "height_m")
    clearance = _finite(clearance_m, "clearance_m")
    gap = _finite(gap_m, "gap_m")
    angle = _finite(floor_angle_deg, "floor_angle_deg")
    if rule.requires_ladder and not has_ladder:
        raise ValueError("ladder traversal requires a ladder support")
    if height < rule.min_height_m - 1e-9 or height > rule.max_height_m + 1e-9:
        raise ValueError(
            f"{kind} height {height} outside [{rule.min_height_m}, {rule.max_height_m}]"
        )
    if gap < 0.0 or gap > rule.max_gap_m + 1e-9:
        raise ValueError(f"{kind} gap {gap} exceeds max {rule.max_gap_m}")
    if clearance < rule.min_clearance_m - 1e-9:
        raise ValueError(f"{kind} clearance below capsule diameter {rule.min_clearance_m}")
    if angle < 0.0 or angle > rule.max_floor_angle_deg + 1e-9:
        raise ValueError(f"{kind} floor angle {angle} exceeds max {rule.max_floor_angle_deg}")
    return rule


def plan_traversal(
    kind: str,
    *,
    height_m: float,
    clearance_m: float = 1.0,
    gap_m: float = 0.0,
    floor_angle_deg: float = 0.0,
    has_ladder: bool = True,
) -> TraversalPlan:
    rule = validate_traversal_geometry(
        kind,
        height_m=height_m,
        clearance_m=clearance_m,
        gap_m=gap_m,
        floor_angle_deg=floor_angle_deg,
        has_ladder=has_ladder,
    )
    height = float(height_m)
    return TraversalPlan(
        kind=rule.kind,
        height_m=height,
        clearance_m=float(clearance_m),
        gap_m=float(gap_m),
        floor_angle_deg=float(floor_angle_deg),
        duration=rule.duration(height),
        stamina_cost=rule.stamina_cost(height),
        capsule_radius_m=CAPSULE_RADIUS_M,
    )


def classify_traversal(
    height_m: float,
    *,
    clearance_m: float = 1.0,
    gap_m: float = 0.0,
    floor_angle_deg: float = 0.0,
    has_ladder: bool = False,
) -> str:
    """Pick the contextual traversal verb for an obstacle, or blocked/step."""
    height = _finite(height_m, "height_m")
    clearance = _finite(clearance_m, "clearance_m")
    gap = _finite(gap_m, "gap_m")
    angle = _finite(floor_angle_deg, "floor_angle_deg")
    if height < 0.0:
        raise ValueError("height_m must be non-negative")
    if gap < 0.0:
        raise ValueError("gap_m must be non-negative")
    if angle > MAX_FLOOR_ANGLE_DEG + 1e-9:
        return "blocked"
    if clearance < CAPSULE_DIAMETER_M - 1e-9:
        return "blocked"
    if height <= FLOOR_SNAP_M:
        return "step"
    if has_ladder and height <= _TRAVERSAL_RULES["ladder"].max_height_m + 1e-9:
        return "ladder"
    if 0.35 < height <= _TRAVERSAL_RULES["vault"].max_height_m + 1e-9 and gap <= 1.6 + 1e-9:
        return "vault"
    if 0.80 < height <= _TRAVERSAL_RULES["mantle"].max_height_m + 1e-9 and gap <= 0.6 + 1e-9:
        return "mantle"
    if 1.60 < height <= _TRAVERSAL_RULES["climb"].max_height_m + 1e-9 and gap <= 0.8 + 1e-9:
        return "climb"
    return "blocked"


def movement_speed(
    stance: str = "stand",
    *,
    aiming: bool = False,
    sprinting: bool = False,
    traversing: bool = False,
) -> float:
    """Current nominal speed in m/s; sprinting requires stand + not aiming."""
    if stance not in STANCES:
        raise ValueError(f"unknown stance: {stance!r}")
    if traversing:
        return 0.0
    if sprinting:
        if aiming or stance != "stand":
            return 0.0
        speed = SPRINT_SPEED_MPS
    else:
        speed = CROUCH_SPEED_MPS if stance == "crouch" else WALK_SPEED_MPS
    if aiming:
        speed *= ADS_SPEED_MULTIPLIER
    return speed


def weapon_handling_multiplier() -> float:
    return WEAPON_HANDLING_MULTIPLIER


def jump_apex_height() -> float:
    return JUMP_VELOCITY_MPS * JUMP_VELOCITY_MPS / (2.0 * JUMP_GRAVITY_MPS2)


def fall_damage(fall_height_m: float) -> float:
    """Health loss for a landing after falling fall_height_m; safe below threshold."""
    height = _finite(fall_height_m, "fall_height_m")
    if height < 0.0:
        raise ValueError("fall_height_m must be non-negative")
    if height <= FALL_SAFE_HEIGHT_M:
        return 0.0
    raw = (height - FALL_SAFE_HEIGHT_M) * FALL_DAMAGE_PER_M
    return min(FALL_DAMAGE_MAX, raw)


def movement_constants() -> Dict[str, Any]:
    return {
        "walk_speed_m_s": WALK_SPEED_MPS,
        "crouch_speed_m_s": CROUCH_SPEED_MPS,
        "sprint_speed_m_s": SPRINT_SPEED_MPS,
        "ads_speed_multiplier": ADS_SPEED_MULTIPLIER,
        "weapon_handling_multiplier": WEAPON_HANDLING_MULTIPLIER,
        "capsule_radius_m": CAPSULE_RADIUS_M,
        "capsule_diameter_m": CAPSULE_DIAMETER_M,
        "floor_snap_m": FLOOR_SNAP_M,
        "max_floor_angle_deg": MAX_FLOOR_ANGLE_DEG,
        "max_stamina": MAX_STAMINA,
        "sprint_drain_per_s": SPRINT_DRAIN_PER_S,
        "sprint_recovery_per_s": SPRINT_RECOVERY_PER_S,
        "sprint_exhaust_cooldown_s": SPRINT_EXHAUST_COOLDOWN_S,
        "sprint_min_start_stamina": SPRINT_MIN_START_STAMINA,
        "aim_recovery_multiplier": AIM_RECOVERY_MULTIPLIER,
        "crouch_recovery_multiplier": CROUCH_RECOVERY_MULTIPLIER,
        "jump_enabled": JUMP_ENABLED,
        "jump_velocity_m_s": JUMP_VELOCITY_MPS,
        "jump_gravity_m_s2": JUMP_GRAVITY_MPS2,
        "jump_apex_m": jump_apex_height(),
        "jump_coyote_s": JUMP_COYOTE_S,
        "jump_buffer_s": JUMP_BUFFER_S,
        "fall_safe_height_m": FALL_SAFE_HEIGHT_M,
        "fall_damage_per_m": FALL_DAMAGE_PER_M,
        "fall_damage_max": FALL_DAMAGE_MAX,
        "fall_damage_min_health": FALL_DAMAGE_MIN_HEALTH,
        "step_height_m": STEP_HEIGHT_M,
    }


def effective_handling_time(base_seconds: float) -> float:
    base = _finite(base_seconds, "base_seconds")
    if base <= 0.0:
        raise ValueError("base_seconds must be positive")
    return base * WEAPON_HANDLING_MULTIPLIER


def capsule_profile() -> Dict[str, Any]:
    return {
        "radius_m": CAPSULE_RADIUS_M,
        "diameter_m": CAPSULE_DIAMETER_M,
        "floor_snap_m": FLOOR_SNAP_M,
        "max_floor_angle_deg": MAX_FLOOR_ANGLE_DEG,
        "weapon_handling_multiplier": WEAPON_HANDLING_MULTIPLIER,
        "step_height_m": STEP_HEIGHT_M,
        "jump_enabled": JUMP_ENABLED,
        "jump_velocity_m_s": JUMP_VELOCITY_MPS,
        "jump_gravity_m_s2": JUMP_GRAVITY_MPS2,
        "jump_apex_m": jump_apex_height(),
        "fall_safe_height_m": FALL_SAFE_HEIGHT_M,
        "fall_damage_per_m": FALL_DAMAGE_PER_M,
        "fall_damage_max": FALL_DAMAGE_MAX,
        "fall_damage_min_health": FALL_DAMAGE_MIN_HEALTH,
    }


@dataclass
class ActiveTraversal:
    plan: TraversalPlan
    started_at: float

    def to_dict(self) -> Dict[str, Any]:
        return {"plan": self.plan.to_dict(), "started_at": self.started_at}

    @classmethod
    def from_dict(cls, data: Mapping[str, Any]) -> "ActiveTraversal":
        return cls(
            plan=TraversalPlan.from_dict(data["plan"]),
            started_at=float(data["started_at"]),
        )


class MovementState:
    """Deterministic movement/stamina state with snapshot support."""

    def __init__(
        self,
        *,
        stance: str = "stand",
        stamina: float = MAX_STAMINA,
        x: float = 0.0,
        z: float = 0.0,
        aiming: bool = False,
        sprinting: bool = False,
    ) -> None:
        if stance not in STANCES:
            raise ValueError(f"unknown stance: {stance!r}")
        stamina_value = _finite(stamina, "stamina")
        if stamina_value < 0.0 or stamina_value > MAX_STAMINA + 1e-9:
            raise ValueError(f"stamina must be in [0, {MAX_STAMINA}]")
        self.time = 0.0
        self.x = _finite(x, "x")
        self.z = _finite(z, "z")
        self.stance = stance
        self.aiming = bool(aiming)
        self.sprinting = bool(sprinting) and not aiming and stance == "stand"
        self.stamina = float(stamina_value)
        self.sprint_cooldown = 0.0
        self.traversal: Optional[ActiveTraversal] = None

    @property
    def traversal_active(self) -> str:
        return self.traversal.plan.kind if self.traversal is not None else ""

    def sprint_block_reason(self) -> str:
        if self.traversal is not None:
            return "traversal"
        if self.aiming:
            return "aiming"
        if self.stance == "crouch":
            return "crouched"
        if self.sprint_cooldown > 0.0:
            return "cooldown"
        if self.stamina < SPRINT_MIN_START_STAMINA - 1e-9:
            return "exhausted"
        return ""

    def can_sprint(self) -> bool:
        return self.sprint_block_reason() == ""

    def current_speed(self) -> float:
        return movement_speed(
            self.stance,
            aiming=self.aiming,
            sprinting=self.sprinting,
            traversing=self.traversal is not None,
        )

    def request_crouch(self, enabled: bool) -> MovementActionResult:
        target = "crouch" if enabled else "stand"
        if self.traversal is not None:
            return MovementActionResult(False, "traversal")
        if self.stance == target:
            return MovementActionResult(True, "already_crouched" if enabled else "already_standing")
        cancelled = ""
        if enabled and self.sprinting:
            self.sprinting = False
            cancelled = "sprint"
        self.stance = target
        return MovementActionResult(True, action=target, cancelled=cancelled)

    def request_aim(self, enabled: bool) -> MovementActionResult:
        if enabled:
            if self.traversal is not None:
                return MovementActionResult(False, "traversal")
            if self.aiming:
                return MovementActionResult(True, "already_aiming")
            cancelled = ""
            if self.sprinting:
                self.sprinting = False
                cancelled = "sprint"
            self.aiming = True
            return MovementActionResult(True, action="aim", cancelled=cancelled)
        if not self.aiming:
            return MovementActionResult(True, "not_aiming")
        self.aiming = False
        return MovementActionResult(True, action="lower_aim")

    def request_sprint(self, enabled: bool) -> MovementActionResult:
        if enabled:
            if self.sprinting:
                return MovementActionResult(True, "already_sprinting")
            reason = self.sprint_block_reason()
            if reason:
                return MovementActionResult(False, reason)
            self.sprinting = True
            return MovementActionResult(True, action="sprint_start")
        if not self.sprinting:
            return MovementActionResult(True, "not_sprinting")
        self.sprinting = False
        return MovementActionResult(True, action="sprint_stop")

    def request_traversal(
        self,
        kind: str,
        *,
        height_m: float,
        clearance_m: float = 1.0,
        gap_m: float = 0.0,
        floor_angle_deg: float = 0.0,
        has_ladder: bool = False,
    ) -> MovementActionResult:
        if self.traversal is not None:
            return MovementActionResult(False, "busy")
        if self.stamina <= 0.0:
            return MovementActionResult(False, "exhausted")
        plan = plan_traversal(
            kind,
            height_m=height_m,
            clearance_m=clearance_m,
            gap_m=gap_m,
            floor_angle_deg=floor_angle_deg,
            has_ladder=has_ladder,
        )
        cancelled = ""
        if self.sprinting:
            self.sprinting = False
            cancelled = "sprint"
        if self.aiming:
            self.aiming = False
            cancelled = "aim" if not cancelled else f"{cancelled}+aim"
        self.stamina = max(0.0, self.stamina - plan.stamina_cost)
        self.traversal = ActiveTraversal(plan=plan, started_at=self.time)
        return MovementActionResult(
            True,
            action=plan.kind,
            cancelled=cancelled,
            duration=plan.duration,
            stamina_cost=plan.stamina_cost,
        )

    def request_jump(self) -> MovementActionResult:
        if not JUMP_ENABLED:
            return MovementActionResult(False, "jump_disabled")
        if self.traversal is not None:
            return MovementActionResult(False, "traversal")
        if self.aiming:
            return MovementActionResult(False, "aiming")
        if self.stance == "crouch":
            return MovementActionResult(False, "crouched")
        return MovementActionResult(True, action="jump")

    def _recovery_multiplier(self) -> float:
        if self.aiming:
            return AIM_RECOVERY_MULTIPLIER
        if self.stance == "crouch":
            return CROUCH_RECOVERY_MULTIPLIER
        return 1.0

    def _normalize_move(self, move_x: float, move_z: float) -> tuple[float, float, float]:
        mx = _finite(move_x, "move_x")
        mz = _finite(move_z, "move_z")
        magnitude = math.hypot(mx, mz)
        if magnitude <= 0.0:
            return 0.0, 0.0, 0.0
        scale = min(magnitude, 1.0)
        return mx / magnitude, mz / magnitude, scale

    def step(
        self,
        dt: float,
        move_x: float = 0.0,
        move_z: float = 0.0,
    ) -> MovementStepResult:
        delta = _finite(dt, "dt")
        if delta < 0.0:
            raise ValueError("dt must be non-negative")
        unit_x, unit_z, move_scale = self._normalize_move(move_x, move_z)
        if self.sprinting and (self.aiming or self.stance != "stand"):
            self.sprinting = False
        self.sprint_cooldown = max(0.0, self.sprint_cooldown - delta)
        remaining = delta
        start_x = self.x
        start_z = self.z
        traversal_completed = ""
        sprint_exhausted = False

        if self.traversal is not None:
            end_at = self.traversal.started_at + self.traversal.plan.duration
            consume = min(remaining, max(0.0, end_at - self.time))
            self.time += consume
            remaining -= consume
            if self.time >= end_at - 1e-9:
                traversal_completed = self.traversal.plan.kind
                self.traversal = None
                self.time = max(self.time, end_at)

        if self.traversal is None and remaining > 0.0:
            base_distance = 0.0
            if self.sprinting:
                drain_time = self.stamina / SPRINT_DRAIN_PER_S if self.stamina > 0.0 else 0.0
                sprint_time = min(remaining, drain_time)
                base_distance += SPRINT_SPEED_MPS * sprint_time
                self.stamina = max(0.0, self.stamina - SPRINT_DRAIN_PER_S * sprint_time)
                leftover = remaining - sprint_time
                if self.stamina <= 1e-9:
                    self.sprinting = False
                    sprint_exhausted = True
                    self.sprint_cooldown = max(0.0, SPRINT_EXHAUST_COOLDOWN_S - leftover)
                if leftover > 0.0:
                    recovery = SPRINT_RECOVERY_PER_S * self._recovery_multiplier() * leftover
                    self.stamina = min(MAX_STAMINA, self.stamina + recovery)
                    base_distance += movement_speed(
                        self.stance, aiming=self.aiming, sprinting=False
                    ) * leftover
            else:
                recovery = SPRINT_RECOVERY_PER_S * self._recovery_multiplier() * remaining
                self.stamina = min(MAX_STAMINA, self.stamina + recovery)
                base_distance += self.current_speed() * remaining
            distance = base_distance * move_scale
            self.x += unit_x * distance
            self.z += unit_z * distance
            self.time += remaining
        return MovementStepResult(
            time=self.time,
            dx=self.x - start_x,
            dz=self.z - start_z,
            distance=math.hypot(self.x - start_x, self.z - start_z),
            speed=self.current_speed(),
            stamina=self.stamina,
            stance=self.stance,
            aiming=self.aiming,
            sprinting=self.sprinting,
            traversal_active=self.traversal_active,
            traversal_completed=traversal_completed,
            sprint_exhausted=sprint_exhausted,
        )

    def snapshot(self) -> Dict[str, Any]:
        return {
            "schema": "janus-ww1-movement-state-v1",
            "time": self.time,
            "x": self.x,
            "z": self.z,
            "stance": self.stance,
            "aiming": self.aiming,
            "sprinting": self.sprinting,
            "stamina": self.stamina,
            "sprint_cooldown": self.sprint_cooldown,
            "traversal": self.traversal.to_dict() if self.traversal is not None else None,
        }

    @classmethod
    def from_snapshot(cls, data: Mapping[str, Any]) -> "MovementState":
        if data.get("schema") != "janus-ww1-movement-state-v1":
            raise ValueError("unsupported movement snapshot schema")
        state = cls(
            stance=str(data["stance"]),
            stamina=float(data["stamina"]),
            x=float(data["x"]),
            z=float(data["z"]),
            aiming=bool(data["aiming"]),
            sprinting=bool(data["sprinting"]),
        )
        state.time = float(data["time"])
        state.sprint_cooldown = float(data["sprint_cooldown"])
        raw_traversal = data.get("traversal")
        state.traversal = (
            ActiveTraversal.from_dict(raw_traversal) if raw_traversal is not None else None
        )
        return state
