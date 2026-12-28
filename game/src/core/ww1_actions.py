"""Deterministic WW1 weapon action timelines (pure rules, stdlib only).

Heavy-simulation weapon handling is expressed as data-driven action specs whose
durations and event offsets are canonical rules. Animations, audio and FX follow
the emitted timeline; they never decide action completion. All numeric defaults
mirror docs/design/ww1_standards.json and are verified against it by tests.
"""

from __future__ import annotations

import math
from dataclasses import dataclass, field
from typing import Any, Dict, FrozenSet, List, Mapping, Optional, Tuple

# Canonical timing ranges from docs/design/ww1_standards.json.
ADS_RAISE_RANGE = (0.30, 0.42)
ADS_LOWER_RANGE = (0.24, 0.34)
BOLT_CYCLE_RANGE = (0.60, 0.85)
SPRINT_ENTER_MAX = 0.25
SPRINT_OUT_TO_FIRE_MAX = 0.45
RELOAD_RANGES: Dict[str, Tuple[float, float]] = {
    "clip": (2.4, 3.0),
    "detachable_mag": (2.0, 2.6),
    "pistol": (1.3, 1.8),
    "shotgun_shell": (0.45, 0.65),
    "mg_feed": (4.0, 5.0),
}
DEFAULT_SPRINT_ENTER = 0.18
DEFAULT_SPRINT_OUT = 0.34

WEAPON_CLASSES = ("bolt_rifle", "pistol", "shotgun", "lmg", "throwable", "melee")
FIREARM_CLASSES = ("bolt_rifle", "pistol", "shotgun", "lmg")
MELEE_KINDS = ("bayonet", "club", "strike")

# Per-weapon override table (canonical defaults live here; data mirrors them).
_WEAPON_OVERRIDES: Dict[str, Dict[str, Any]] = {
    "smle_no1_mk3": {
        "weapon_class": "bolt_rifle",
        "capacity": 10,
        "reserve_ammo": 40,
        "reload_kind": "clip",
        "reload_duration": 2.55,
        "bolt_cycle": 0.72,
        "fire_interval": 0.72,
        "ads_raise": 0.36,
        "ads_lower": 0.28,
        "sprint_enter": DEFAULT_SPRINT_ENTER,
        "sprint_out_to_fire": 0.36,
        "melee_kind": "bayonet",
        "melee_duration": 0.78,
        "throw_duration": 0.80,
        "fuse_seconds": 4.0,
    },
    "gewehr_98": {
        "weapon_class": "bolt_rifle",
        "capacity": 5,
        "reserve_ammo": 30,
        "reload_kind": "clip",
        "reload_duration": 2.90,
        "bolt_cycle": 0.84,
        "fire_interval": 0.84,
        "ads_raise": 0.40,
        "ads_lower": 0.32,
        "sprint_enter": 0.20,
        "sprint_out_to_fire": 0.40,
        "melee_kind": "bayonet",
        "melee_duration": 0.82,
        "throw_duration": 0.86,
        "fuse_seconds": 4.5,
    },
    "webley_mk6": {
        "weapon_class": "pistol",
        "capacity": 6,
        "reserve_ammo": 18,
        "reload_kind": "pistol",
        "reload_duration": 1.60,
        "bolt_cycle": None,
        "fire_interval": 0.38,
        "ads_raise": 0.30,
        "ads_lower": 0.24,
        "sprint_enter": 0.15,
        "sprint_out_to_fire": 0.26,
        "melee_kind": "strike",
        "melee_duration": 0.62,
        "throw_duration": 0.80,
        "fuse_seconds": 4.0,
    },
    "luger_p08": {
        "weapon_class": "pistol",
        "capacity": 8,
        "reserve_ammo": 24,
        "reload_kind": "pistol",
        "reload_duration": 1.45,
        "bolt_cycle": None,
        "fire_interval": 0.18,
        "ads_raise": 0.30,
        "ads_lower": 0.25,
        "sprint_enter": 0.15,
        "sprint_out_to_fire": 0.24,
        "melee_kind": "strike",
        "melee_duration": 0.60,
        "throw_duration": 0.80,
        "fuse_seconds": 4.0,
    },
    "lewis_gun": {
        "weapon_class": "lmg",
        "capacity": 47,
        "reserve_ammo": 94,
        "reload_kind": "mg_feed",
        "reload_duration": 4.40,
        "bolt_cycle": None,
        "fire_interval": 0.11,
        "ads_raise": 0.42,
        "ads_lower": 0.34,
        "sprint_enter": 0.24,
        "sprint_out_to_fire": 0.45,
        "melee_kind": "strike",
        "melee_duration": 0.95,
        "throw_duration": 0.90,
        "fuse_seconds": 4.0,
    },
    "mg08_15": {
        "weapon_class": "lmg",
        "capacity": 100,
        "reserve_ammo": 200,
        "reload_kind": "mg_feed",
        "reload_duration": 4.80,
        "bolt_cycle": None,
        "fire_interval": 0.10,
        "ads_raise": 0.42,
        "ads_lower": 0.34,
        "sprint_enter": 0.24,
        "sprint_out_to_fire": 0.45,
        "melee_kind": "strike",
        "melee_duration": 1.00,
        "throw_duration": 0.90,
        "fuse_seconds": 4.5,
    },
    "mills_no5": {
        "weapon_class": "throwable",
        "capacity": 0,
        "reserve_ammo": 0,
        "reload_kind": "none",
        "reload_duration": 0.0,
        "bolt_cycle": None,
        "fire_interval": 0.0,
        "ads_raise": 0.34,
        "ads_lower": 0.28,
        "sprint_enter": DEFAULT_SPRINT_ENTER,
        "sprint_out_to_fire": 0.30,
        "melee_kind": "strike",
        "melee_duration": 0.70,
        "throw_duration": 0.75,
        "fuse_seconds": 4.0,
    },
    "stielhandgranate_m1917": {
        "weapon_class": "throwable",
        "capacity": 0,
        "reserve_ammo": 0,
        "reload_kind": "none",
        "reload_duration": 0.0,
        "bolt_cycle": None,
        "fire_interval": 0.0,
        "ads_raise": 0.34,
        "ads_lower": 0.28,
        "sprint_enter": DEFAULT_SPRINT_ENTER,
        "sprint_out_to_fire": 0.30,
        "melee_kind": "strike",
        "melee_duration": 0.72,
        "throw_duration": 0.90,
        "fuse_seconds": 4.5,
    },
    "pattern_1907_bayonet": {
        "weapon_class": "melee",
        "capacity": 0,
        "reserve_ammo": 0,
        "reload_kind": "none",
        "reload_duration": 0.0,
        "bolt_cycle": None,
        "fire_interval": 0.0,
        "ads_raise": 0.30,
        "ads_lower": 0.24,
        "sprint_enter": 0.14,
        "sprint_out_to_fire": 0.25,
        "melee_kind": "bayonet",
        "melee_duration": 0.72,
        "throw_duration": 0.80,
        "fuse_seconds": 4.0,
    },
    "trench_club": {
        "weapon_class": "melee",
        "capacity": 0,
        "reserve_ammo": 0,
        "reload_kind": "none",
        "reload_duration": 0.0,
        "bolt_cycle": None,
        "fire_interval": 0.0,
        "ads_raise": 0.30,
        "ads_lower": 0.24,
        "sprint_enter": 0.14,
        "sprint_out_to_fire": 0.28,
        "melee_kind": "club",
        "melee_duration": 0.55,
        "throw_duration": 0.80,
        "fuse_seconds": 4.0,
    },
}


def _finite_number(value: Any) -> float:
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        raise ValueError("timing values must be numeric")
    number = float(value)
    if not math.isfinite(number):
        raise ValueError("timing values must be finite")
    return number


def _check_range(value: float, low: float, high: float, label: str) -> None:
    if value < low - 1e-9 or value > high + 1e-9:
        raise ValueError(f"{label} must be in [{low}, {high}], got {value}")


@dataclass(frozen=True)
class ActionEventSpec:
    """A named timeline event at an offset from the action start."""

    offset: float
    name: str

    def __post_init__(self) -> None:
        offset = _finite_number(self.offset)
        if offset < 0.0:
            raise ValueError("event offset must be non-negative")
        if not self.name:
            raise ValueError("event name must be non-empty")
        object.__setattr__(self, "offset", offset)

    def to_dict(self) -> Dict[str, Any]:
        return {"offset": self.offset, "name": self.name}

    @classmethod
    def from_dict(cls, data: Mapping[str, Any]) -> "ActionEventSpec":
        return cls(offset=float(data["offset"]), name=str(data["name"]))


@dataclass(frozen=True)
class ActionSpec:
    """A deterministic action with ordered timeline events."""

    kind: str
    duration: float
    events: Tuple[ActionEventSpec, ...]
    interruptible_by: FrozenSet[str] = field(default_factory=frozenset)
    blocks_fire: bool = False

    def __post_init__(self) -> None:
        if not self.kind:
            raise ValueError("action kind must be non-empty")
        duration = _finite_number(self.duration)
        if duration <= 0.0:
            raise ValueError("action duration must be positive")
        if not self.events:
            raise ValueError("action must define at least one event")
        previous = -1.0
        for event in self.events:
            if event.offset < previous - 1e-9:
                raise ValueError("action events must be ordered by offset")
            if event.offset > duration + 1e-9:
                raise ValueError("action event offset exceeds action duration")
            previous = event.offset
        object.__setattr__(self, "duration", duration)
        object.__setattr__(self, "interruptible_by", frozenset(self.interruptible_by))

    def event_names(self) -> Tuple[str, ...]:
        return tuple(event.name for event in self.events)

    def event_offset(self, name: str) -> float:
        for event in self.events:
            if event.name == name:
                return event.offset
        raise KeyError(name)

    def to_dict(self) -> Dict[str, Any]:
        return {
            "kind": self.kind,
            "duration": self.duration,
            "events": [event.to_dict() for event in self.events],
            "interruptible_by": sorted(self.interruptible_by),
            "blocks_fire": self.blocks_fire,
        }

    @classmethod
    def from_dict(cls, data: Mapping[str, Any]) -> "ActionSpec":
        events = tuple(ActionEventSpec.from_dict(raw) for raw in data["events"])
        return cls(
            kind=str(data["kind"]),
            duration=float(data["duration"]),
            events=events,
            interruptible_by=frozenset(str(item) for item in data.get("interruptible_by", ())),
            blocks_fire=bool(data.get("blocks_fire", False)),
        )


def build_ads_raise(duration: float) -> ActionSpec:
    value = _finite_number(duration)
    _check_range(value, ADS_RAISE_RANGE[0], ADS_RAISE_RANGE[1], "ads_raise")
    return ActionSpec(
        kind="ads_raise",
        duration=value,
        events=(
            ActionEventSpec(0.0, "ads_raise_start"),
            ActionEventSpec(value, "ads_raised"),
        ),
        interruptible_by=frozenset({"reload", "melee", "throw", "fire"}),
        blocks_fire=False,
    )


def build_ads_lower(duration: float) -> ActionSpec:
    value = _finite_number(duration)
    _check_range(value, ADS_LOWER_RANGE[0], ADS_LOWER_RANGE[1], "ads_lower")
    return ActionSpec(
        kind="ads_lower",
        duration=value,
        events=(
            ActionEventSpec(0.0, "ads_lower_start"),
            ActionEventSpec(value, "ads_lowered"),
        ),
        interruptible_by=frozenset({"sprint", "reload", "melee", "throw", "fire", "ads"}),
        blocks_fire=False,
    )


def build_sprint_enter(duration: float) -> ActionSpec:
    value = _finite_number(duration)
    if value <= 0.0 or value > SPRINT_ENTER_MAX + 1e-9:
        raise ValueError(f"sprint_enter must be in (0, {SPRINT_ENTER_MAX}], got {value}")
    return ActionSpec(
        kind="sprint_enter",
        duration=value,
        events=(
            ActionEventSpec(0.0, "sprint_enter_start"),
            ActionEventSpec(value, "sprint_ready"),
        ),
        interruptible_by=frozenset({"fire", "sprint_stop", "melee"}),
        blocks_fire=True,
    )


def build_sprint_exit(duration: float) -> ActionSpec:
    value = _finite_number(duration)
    if value <= 0.0 or value > SPRINT_OUT_TO_FIRE_MAX + 1e-9:
        raise ValueError(
            f"sprint_out_to_fire must be in (0, {SPRINT_OUT_TO_FIRE_MAX}], got {value}"
        )
    return ActionSpec(
        kind="sprint_exit",
        duration=value,
        events=(
            ActionEventSpec(0.0, "sprint_exit_start"),
            ActionEventSpec(value, "sprint_exited"),
        ),
        interruptible_by=frozenset(),
        blocks_fire=True,
    )


def build_bolt_cycle(duration: float) -> ActionSpec:
    value = _finite_number(duration)
    _check_range(value, BOLT_CYCLE_RANGE[0], BOLT_CYCLE_RANGE[1], "bolt_cycle")
    return ActionSpec(
        kind="bolt_cycle",
        duration=value,
        events=(
            ActionEventSpec(0.0, "bolt_unlock"),
            ActionEventSpec(value * 0.22, "bolt_back"),
            ActionEventSpec(value * 0.28, "eject"),
            ActionEventSpec(value * 0.58, "bolt_forward"),
            ActionEventSpec(value * 0.82, "bolt_lock"),
            ActionEventSpec(value, "ready"),
        ),
        interruptible_by=frozenset({"reload", "sprint", "melee", "throw"}),
        blocks_fire=True,
    )


_RELOAD_TEMPLATES: Dict[str, Tuple[Tuple[float, str], ...]] = {
    "clip": (
        (0.0, "reload_start"),
        (0.18, "clip_in"),
        (0.56, "clip_out"),
        (0.82, "bolt_close"),
        (1.0, "ready"),
    ),
    "detachable_mag": (
        (0.0, "reload_start"),
        (0.12, "mag_release"),
        (0.28, "mag_out"),
        (0.58, "mag_in"),
        (0.80, "mag_seat"),
        (1.0, "ready"),
    ),
    "pistol": (
        (0.0, "reload_start"),
        (0.18, "pistol_open"),
        (0.55, "rounds_loaded"),
        (0.80, "pistol_close"),
        (1.0, "ready"),
    ),
    "shotgun_shell": (
        (0.0, "reload_start"),
        (0.42, "shell_insert"),
        (0.85, "shell_seated"),
        (1.0, "ready"),
    ),
    "mg_feed": (
        (0.0, "reload_start"),
        (0.14, "feed_cover_open"),
        (0.30, "feed_out"),
        (0.60, "feed_in"),
        (0.84, "feed_cover_close"),
        (1.0, "ready"),
    ),
}


def build_reload(reload_kind: str, duration: float) -> ActionSpec:
    if reload_kind not in RELOAD_RANGES:
        raise ValueError(f"unknown reload kind: {reload_kind!r}")
    value = _finite_number(duration)
    low, high = RELOAD_RANGES[reload_kind]
    _check_range(value, low, high, f"reload[{reload_kind}]")
    events = tuple(ActionEventSpec(value * fraction, name) for fraction, name in _RELOAD_TEMPLATES[reload_kind])
    return ActionSpec(
        kind="reload",
        duration=value,
        events=events,
        interruptible_by=frozenset({"sprint", "melee"}),
        blocks_fire=True,
    )


def build_melee(melee_kind: str, duration: float) -> ActionSpec:
    if melee_kind not in MELEE_KINDS:
        raise ValueError(f"unknown melee kind: {melee_kind!r}")
    value = _finite_number(duration)
    if value <= 0.0:
        raise ValueError("melee duration must be positive")
    return ActionSpec(
        kind="melee",
        duration=value,
        events=(
            ActionEventSpec(0.0, "melee_start"),
            ActionEventSpec(value * 0.22, "melee_windup"),
            ActionEventSpec(value * 0.48, "melee_hit"),
            ActionEventSpec(value * 0.78, "melee_recover"),
            ActionEventSpec(value, "ready"),
        ),
        interruptible_by=frozenset(),
        blocks_fire=True,
    )


def build_grenade_throw(duration: float) -> ActionSpec:
    value = _finite_number(duration)
    if value <= 0.0:
        raise ValueError("grenade throw duration must be positive")
    return ActionSpec(
        kind="grenade_throw",
        duration=value,
        events=(
            ActionEventSpec(0.0, "throw_start"),
            ActionEventSpec(value * 0.18, "pin_pull"),
            ActionEventSpec(value * 0.50, "throw_swing"),
            ActionEventSpec(value * 0.68, "grenade_release"),
            ActionEventSpec(value * 0.86, "throw_recover"),
            ActionEventSpec(value, "ready"),
        ),
        interruptible_by=frozenset(),
        blocks_fire=True,
    )


def build_grenade_fuse(duration: float) -> ActionSpec:
    value = _finite_number(duration)
    if value <= 0.0:
        raise ValueError("grenade fuse duration must be positive")
    warning = max(0.0, value - 1.0)
    events = [
        ActionEventSpec(0.0, "fuse_start"),
        ActionEventSpec(warning, "fuse_warning"),
        ActionEventSpec(value, "detonate"),
    ]
    events.sort(key=lambda event: event.offset)
    return ActionSpec(
        kind="grenade_fuse",
        duration=value,
        events=tuple(events),
        interruptible_by=frozenset(),
        blocks_fire=False,
    )


@dataclass(frozen=True)
class WeaponActionProfile:
    """Validated per-weapon action timing profile."""

    weapon_id: str
    weapon_class: str
    capacity: int
    reserve_ammo: int
    reload_kind: str
    reload_duration: float
    bolt_cycle: Optional[float]
    fire_interval: float
    ads_raise: float
    ads_lower: float
    sprint_enter: float
    sprint_out_to_fire: float
    melee_kind: str
    melee_duration: float
    throw_duration: Optional[float] = None
    fuse_seconds: Optional[float] = None

    def __post_init__(self) -> None:
        if not self.weapon_id:
            raise ValueError("weapon_id must be non-empty")
        if self.weapon_class not in WEAPON_CLASSES:
            raise ValueError(f"unknown weapon class: {self.weapon_class!r}")
        if self.weapon_class in FIREARM_CLASSES:
            if isinstance(self.capacity, bool) or not isinstance(self.capacity, int) or self.capacity < 1:
                raise ValueError("firearm capacity must be a positive integer")
            if isinstance(self.reserve_ammo, bool) or not isinstance(self.reserve_ammo, int) or self.reserve_ammo < 0:
                raise ValueError("firearm reserve_ammo must be a non-negative integer")
            if self.reload_kind not in RELOAD_RANGES:
                raise ValueError(f"firearm reload kind must be known, got {self.reload_kind!r}")
            build_reload(self.reload_kind, self.reload_duration)
            fire_interval = _finite_number(self.fire_interval)
            if fire_interval <= 0.0:
                raise ValueError("firearm fire_interval must be positive")
            if self.weapon_class == "bolt_rifle":
                if self.bolt_cycle is None:
                    raise ValueError("bolt rifle requires bolt_cycle")
                build_bolt_cycle(self.bolt_cycle)
            elif self.bolt_cycle is not None:
                raise ValueError("only bolt rifles define bolt_cycle")
        else:
            if self.capacity != 0 or self.reserve_ammo != 0:
                raise ValueError("non-firearm weapons have no magazine capacity")
            if self.reload_kind != "none" or self.reload_duration != 0.0:
                raise ValueError("non-firearm weapons do not reload")
            if self.bolt_cycle is not None:
                raise ValueError("non-firearm weapons do not bolt cycle")
            if _finite_number(self.fire_interval) != 0.0:
                raise ValueError("non-firearm weapons do not have a fire interval")
        build_ads_raise(self.ads_raise)
        build_ads_lower(self.ads_lower)
        build_sprint_enter(self.sprint_enter)
        build_sprint_exit(self.sprint_out_to_fire)
        build_melee(self.melee_kind, self.melee_duration)
        if self.throw_duration is not None:
            build_grenade_throw(self.throw_duration)
        if self.fuse_seconds is not None:
            build_grenade_fuse(self.fuse_seconds)

    def ads_raise_spec(self) -> ActionSpec:
        return build_ads_raise(self.ads_raise)

    def ads_lower_spec(self) -> ActionSpec:
        return build_ads_lower(self.ads_lower)

    def sprint_enter_spec(self) -> ActionSpec:
        return build_sprint_enter(self.sprint_enter)

    def sprint_exit_spec(self) -> ActionSpec:
        return build_sprint_exit(self.sprint_out_to_fire)

    def bolt_cycle_spec(self) -> Optional[ActionSpec]:
        return build_bolt_cycle(self.bolt_cycle) if self.bolt_cycle is not None else None

    def reload_spec(self) -> Optional[ActionSpec]:
        if self.reload_kind == "none":
            return None
        return build_reload(self.reload_kind, self.reload_duration)

    def melee_spec(self) -> ActionSpec:
        return build_melee(self.melee_kind, self.melee_duration)

    def throw_spec(self) -> Optional[ActionSpec]:
        if self.throw_duration is None:
            return None
        return build_grenade_throw(self.throw_duration)

    def fuse_spec(self) -> Optional[ActionSpec]:
        if self.fuse_seconds is None:
            return None
        return build_grenade_fuse(self.fuse_seconds)

    def action_specs(self) -> Dict[str, ActionSpec]:
        specs: Dict[str, ActionSpec] = {
            "ads_raise": self.ads_raise_spec(),
            "ads_lower": self.ads_lower_spec(),
            "sprint_enter": self.sprint_enter_spec(),
            "sprint_exit": self.sprint_exit_spec(),
            "melee": self.melee_spec(),
        }
        reload_spec = self.reload_spec()
        if reload_spec is not None:
            specs["reload"] = reload_spec
        bolt_spec = self.bolt_cycle_spec()
        if bolt_spec is not None:
            specs["bolt_cycle"] = bolt_spec
        throw_spec = self.throw_spec()
        if throw_spec is not None:
            specs["grenade_throw"] = throw_spec
        fuse_spec = self.fuse_spec()
        if fuse_spec is not None:
            specs["grenade_fuse"] = fuse_spec
        return specs

    def to_dict(self) -> Dict[str, Any]:
        return {
            "weapon_id": self.weapon_id,
            "weapon_class": self.weapon_class,
            "capacity": self.capacity,
            "reserve_ammo": self.reserve_ammo,
            "reload_kind": self.reload_kind,
            "reload_duration": self.reload_duration,
            "bolt_cycle": self.bolt_cycle,
            "fire_interval": self.fire_interval,
            "ads_raise": self.ads_raise,
            "ads_lower": self.ads_lower,
            "sprint_enter": self.sprint_enter,
            "sprint_out_to_fire": self.sprint_out_to_fire,
            "melee_kind": self.melee_kind,
            "melee_duration": self.melee_duration,
            "throw_duration": self.throw_duration,
            "fuse_seconds": self.fuse_seconds,
        }

    @classmethod
    def from_dict(cls, data: Mapping[str, Any]) -> "WeaponActionProfile":
        return cls(**{key: data[key] for key in cls.__dataclass_fields__})


def actions_for(
    weapon_id: str,
    *,
    overrides: Optional[Mapping[str, Any]] = None,
    reload_kind: Optional[str] = None,
) -> WeaponActionProfile:
    """Build a validated action profile for a WW1 roster weapon."""
    base = _WEAPON_OVERRIDES.get(weapon_id)
    if base is None:
        raise ValueError(f"unknown WW1 weapon id: {weapon_id!r}")
    merged: Dict[str, Any] = dict(base)
    if reload_kind is not None:
        merged["reload_kind"] = reload_kind
    if overrides is not None:
        merged.update(overrides)
    merged["weapon_id"] = weapon_id
    return WeaponActionProfile(**merged)


@dataclass(frozen=True)
class EmittedEvent:
    """An absolute-timestamp event produced by the weapon timeline."""

    time: float
    name: str
    action: str


@dataclass(frozen=True)
class ActionResult:
    """Result of a request against the weapon action state machine."""

    ok: bool
    reason: str = ""
    started: str = ""
    cancelled: str = ""
    ready_in: float = 0.0
    ammo_in_mag: int = 0
    events: Tuple[EmittedEvent, ...] = ()


@dataclass
class _TimelineRun:
    spec: ActionSpec
    started_at: float
    event_index: int = 0


class WeaponActionState:
    """Deterministic snapshot-able weapon action state machine."""

    def __init__(
        self,
        profile: WeaponActionProfile,
        *,
        ammo_in_mag: Optional[int] = None,
        reserve_ammo: Optional[int] = None,
        crouched: bool = False,
    ) -> None:
        self.profile = profile
        self.time = 0.0
        self.aiming = False
        self.crouched = bool(crouched)
        self.sprinting = False
        self.ammo_in_mag = profile.capacity if ammo_in_mag is None else ammo_in_mag
        self.reserve_ammo = profile.reserve_ammo if reserve_ammo is None else reserve_ammo
        if (
            isinstance(self.ammo_in_mag, bool)
            or not isinstance(self.ammo_in_mag, int)
            or self.ammo_in_mag < 0
            or self.ammo_in_mag > profile.capacity
        ):
            raise ValueError("ammo_in_mag out of range")
        if (
            isinstance(self.reserve_ammo, bool)
            or not isinstance(self.reserve_ammo, int)
            or self.reserve_ammo < 0
        ):
            raise ValueError("reserve_ammo must be a non-negative integer")
        self.fire_cooldown = 0.0
        self.active: Optional[_TimelineRun] = None
        self.fuse: Optional[_TimelineRun] = None
        self.grenades_detonated = 0

    @classmethod
    def for_weapon(cls, weapon_id: str, **kwargs: Any) -> "WeaponActionState":
        return cls(actions_for(weapon_id), **kwargs)

    @property
    def active_kind(self) -> str:
        return self.active.spec.kind if self.active is not None else ""

    @property
    def fuse_active(self) -> bool:
        return self.fuse is not None

    def is_busy(self) -> bool:
        return self.active is not None

    def _start(self, spec: ActionSpec) -> None:
        self.active = _TimelineRun(spec=spec, started_at=self.time)

    def _cancel_active(self) -> str:
        active = self.active
        assert active is not None
        self.active = None
        return active.spec.kind

    def _remaining_active(self) -> float:
        active = self.active
        assert active is not None
        return max(0.0, active.spec.duration - (self.time - active.started_at))

    def fire_block_reason(self) -> str:
        if self.profile.weapon_class not in FIREARM_CLASSES:
            return "not_firearm"
        if self.sprinting:
            return "sprinting"
        if self.active is not None and self.active.spec.blocks_fire:
            return f"action_busy:{self.active.spec.kind}"
        if self.fire_cooldown > 0.0:
            return "cooldown"
        if self.ammo_in_mag <= 0:
            return "magazine_empty"
        return ""

    def can_fire(self) -> bool:
        return self.fire_block_reason() == ""

    def sprint_block_reason(self) -> str:
        if self.sprinting:
            return "already_sprinting"
        if self.aiming:
            return "aiming"
        if self.crouched:
            return "crouched"
        if self.active is not None and "sprint" not in self.active.spec.interruptible_by:
            return f"action_busy:{self.active.spec.kind}"
        return ""

    def can_sprint(self) -> bool:
        return self.sprint_block_reason() == ""

    def aim_block_reason(self) -> str:
        if self.sprinting:
            return "sprinting"
        if self.active is not None:
            kind = self.active.spec.kind
            if kind in ("ads_raise", "ads_lower"):
                return ""
            return f"action_busy:{kind}"
        return ""

    def can_aim(self) -> bool:
        return self.aim_block_reason() == ""

    def reload_block_reason(self, force: bool = False) -> str:
        if self.profile.reload_kind == "none":
            return "cannot_reload"
        if self.sprinting:
            return "sprinting"
        if self.active is not None:
            kind = self.active.spec.kind
            if kind == "reload":
                return "action_busy:reload"
            if "reload" not in self.active.spec.interruptible_by:
                return f"action_busy:{kind}"
        if self.reserve_ammo <= 0:
            return "no_reserve"
        if not force and self.ammo_in_mag >= self.profile.capacity:
            return "magazine_full"
        return ""

    def can_reload(self, force: bool = False) -> bool:
        return self.reload_block_reason(force) == ""

    def melee_block_reason(self) -> str:
        if self.active is not None:
            kind = self.active.spec.kind
            if kind == "melee":
                return "action_busy:melee"
            if "melee" not in self.active.spec.interruptible_by:
                return f"action_busy:{kind}"
        return ""

    def can_melee(self) -> bool:
        return self.melee_block_reason() == ""

    def grenade_block_reason(self) -> str:
        if self.profile.throw_duration is None or self.profile.fuse_seconds is None:
            return "no_grenade"
        if self.sprinting:
            return "sprinting"
        if self.fuse is not None:
            return "fuse_active"
        if self.active is not None:
            kind = self.active.spec.kind
            if kind == "grenade_throw":
                return "action_busy:grenade_throw"
            if "throw" not in self.active.spec.interruptible_by:
                return f"action_busy:{kind}"
        return ""

    def can_throw_grenade(self) -> bool:
        return self.grenade_block_reason() == ""

    def _base_result(self, ok: bool, reason: str = "", **kwargs: Any) -> ActionResult:
        return ActionResult(ok=ok, reason=reason, ammo_in_mag=self.ammo_in_mag, **kwargs)

    def request_ads(self, enabled: bool) -> ActionResult:
        if enabled:
            if self.aiming:
                return self._base_result(True, "already_aiming")
            reason = self.aim_block_reason()
            if reason:
                return self._base_result(False, reason)
            cancelled = self._cancel_active() if self.active is not None else ""
            self.aiming = True
            spec = self.profile.ads_raise_spec()
            self._start(spec)
            return self._base_result(True, started=spec.kind, cancelled=cancelled)
        if not self.aiming:
            return self._base_result(True, "not_aiming")
        cancelled = ""
        if self.active is not None and self.active.spec.kind != "ads_raise":
            return self._base_result(False, f"action_busy:{self.active.spec.kind}")
        if self.active is not None:
            cancelled = self._cancel_active()
        self.aiming = False
        spec = self.profile.ads_lower_spec()
        self._start(spec)
        return self._base_result(True, started=spec.kind, cancelled=cancelled)

    def request_sprint(self, enabled: bool) -> ActionResult:
        if enabled:
            if self.sprinting:
                return self._base_result(True, "already_sprinting")
            reason = self.sprint_block_reason()
            if reason:
                return self._base_result(False, reason)
            cancelled = self._cancel_active() if self.active is not None else ""
            self.sprinting = True
            spec = self.profile.sprint_enter_spec()
            self._start(spec)
            return self._base_result(True, started=spec.kind, cancelled=cancelled)
        if not self.sprinting:
            return self._base_result(True, "not_sprinting")
        cancelled = ""
        if self.active is not None and self.active.spec.kind == "sprint_enter":
            cancelled = self._cancel_active()
        if self.active is not None and self.active.spec.kind == "sprint_exit":
            return self._base_result(True, "already_exiting", cancelled=cancelled, ready_in=self._remaining_active())
        spec = self.profile.sprint_exit_spec()
        self._start(spec)
        return self._base_result(
            True, started=spec.kind, cancelled=cancelled, ready_in=spec.duration
        )

    def request_fire(self) -> ActionResult:
        reason = self.fire_block_reason()
        if reason == "sprinting":
            if self.active is not None and self.active.spec.kind == "sprint_exit":
                return self._base_result(False, "sprint_out", ready_in=self._remaining_active())
            cancelled = ""
            if self.active is not None and self.active.spec.kind == "sprint_enter":
                cancelled = self._cancel_active()
            spec = self.profile.sprint_exit_spec()
            self._start(spec)
            return self._base_result(
                False,
                "sprint_out",
                started=spec.kind,
                cancelled=cancelled,
                ready_in=spec.duration,
            )
        if reason:
            return self._base_result(False, reason)
        cancelled = ""
        if self.active is not None and self.active.spec.kind in ("ads_raise", "ads_lower"):
            cancelled = self._cancel_active()
            self.aiming = False
        self.ammo_in_mag -= 1
        self.fire_cooldown = self.profile.fire_interval
        event = EmittedEvent(self.time, "fire", "fire")
        started = ""
        if self.profile.weapon_class == "bolt_rifle":
            bolt_spec = self.profile.bolt_cycle_spec()
            assert bolt_spec is not None
            self._start(bolt_spec)
            started = bolt_spec.kind
        return self._base_result(
            True, started=started, cancelled=cancelled, events=(event,)
        )

    def request_reload(self, force: bool = False) -> ActionResult:
        reason = self.reload_block_reason(force)
        if reason:
            return self._base_result(False, reason)
        cancelled = self._cancel_active() if self.active is not None else ""
        self.aiming = False
        spec = self.profile.reload_spec()
        assert spec is not None
        self._start(spec)
        return self._base_result(True, started=spec.kind, cancelled=cancelled)

    def request_melee(self) -> ActionResult:
        reason = self.melee_block_reason()
        if reason:
            return self._base_result(False, reason)
        was_sprinting = self.sprinting
        cancelled = self._cancel_active() if self.active is not None else ""
        if was_sprinting and not cancelled:
            cancelled = "sprint"
        self.sprinting = False
        self.aiming = False
        spec = self.profile.melee_spec()
        self._start(spec)
        return self._base_result(True, started=spec.kind, cancelled=cancelled)

    def request_grenade(self) -> ActionResult:
        reason = self.grenade_block_reason()
        if reason:
            return self._base_result(False, reason)
        cancelled = self._cancel_active() if self.active is not None else ""
        self.aiming = False
        spec = self.profile.throw_spec()
        assert spec is not None
        self._start(spec)
        return self._base_result(True, started=spec.kind, cancelled=cancelled)

    def _emit_due(self, run: _TimelineRun, events: List[EmittedEvent], *, force: bool = False) -> bool:
        emitted = False
        elapsed = self.time - run.started_at
        while run.event_index < len(run.spec.events):
            event = run.spec.events[run.event_index]
            if not force and event.offset > elapsed + 1e-9:
                break
            events.append(
                EmittedEvent(
                    time=run.started_at + event.offset,
                    name=event.name,
                    action=run.spec.kind,
                )
            )
            run.event_index += 1
            emitted = True
        return emitted

    def _next_run_time(self, run: _TimelineRun) -> float:
        next_time = run.started_at + run.spec.duration
        if run.event_index < len(run.spec.events):
            event = run.spec.events[run.event_index]
            next_time = min(next_time, run.started_at + event.offset)
        return next_time

    def _complete_active(self, events: List[EmittedEvent]) -> None:
        active = self.active
        assert active is not None
        spec = active.spec
        self.active = None
        if spec.kind == "reload":
            self._apply_reload()
        elif spec.kind == "sprint_exit":
            self.sprinting = False
        elif spec.kind == "grenade_throw":
            fuse_seconds = self.profile.fuse_seconds
            assert fuse_seconds is not None
            self.fuse = _TimelineRun(
                spec=build_grenade_fuse(fuse_seconds),
                started_at=self.time,
            )

    def _apply_reload(self) -> None:
        if self.profile.reload_kind == "shotgun_shell":
            if self.reserve_ammo > 0 and self.ammo_in_mag < self.profile.capacity:
                self.ammo_in_mag += 1
                self.reserve_ammo -= 1
            return
        needed = self.profile.capacity - self.ammo_in_mag
        transfer = min(needed, self.reserve_ammo)
        if transfer > 0:
            self.ammo_in_mag += transfer
            self.reserve_ammo -= transfer

    def step(self, dt: float) -> List[EmittedEvent]:
        """Advance time by dt seconds and return events in chronological order."""
        delta = _finite_number(dt)
        if delta < 0.0:
            raise ValueError("dt must be non-negative")
        events: List[EmittedEvent] = []
        self.fire_cooldown = max(0.0, self.fire_cooldown - delta)
        target_time = self.time + delta
        guard = 0
        while True:
            guard += 1
            if guard > 256:
                raise RuntimeError("weapon timeline step did not converge")
            next_time = target_time
            if self.active is not None:
                next_time = min(next_time, self._next_run_time(self.active))
            if self.fuse is not None:
                next_time = min(next_time, self._next_run_time(self.fuse))
            if next_time > self.time + 1e-12:
                self.time = next_time
            emitted = False
            if self.active is not None:
                emitted = self._emit_due(self.active, events) or emitted
            if self.fuse is not None:
                emitted = self._emit_due(self.fuse, events) or emitted
            completed = False
            if self.active is not None and self.time - self.active.started_at >= self.active.spec.duration - 1e-9:
                self._emit_due(self.active, events, force=True)
                self._complete_active(events)
                completed = True
            if self.fuse is not None and self.time - self.fuse.started_at >= self.fuse.spec.duration - 1e-9:
                self._emit_due(self.fuse, events, force=True)
                self.fuse = None
                self.grenades_detonated += 1
                completed = True
            if self.time >= target_time - 1e-9:
                if delta == 0.0 and not emitted and not completed:
                    if self.active is not None:
                        self._emit_due(self.active, events)
                    if self.fuse is not None:
                        self._emit_due(self.fuse, events)
                self.time = target_time
                break
        events.sort(key=lambda item: item.time)
        return events

    def snapshot(self) -> Dict[str, Any]:
        return {
            "schema": "janus-ww1-actions-state-v1",
            "profile": self.profile.to_dict(),
            "time": self.time,
            "aiming": self.aiming,
            "crouched": self.crouched,
            "sprinting": self.sprinting,
            "ammo_in_mag": self.ammo_in_mag,
            "reserve_ammo": self.reserve_ammo,
            "fire_cooldown": self.fire_cooldown,
            "grenades_detonated": self.grenades_detonated,
            "active": self._run_to_dict(self.active),
            "fuse": self._run_to_dict(self.fuse),
        }

    @staticmethod
    def _run_to_dict(run: Optional[_TimelineRun]) -> Optional[Dict[str, Any]]:
        if run is None:
            return None
        return {
            "spec": run.spec.to_dict(),
            "started_at": run.started_at,
            "event_index": run.event_index,
        }

    @staticmethod
    def _run_from_dict(data: Optional[Mapping[str, Any]]) -> Optional[_TimelineRun]:
        if data is None:
            return None
        return _TimelineRun(
            spec=ActionSpec.from_dict(data["spec"]),
            started_at=float(data["started_at"]),
            event_index=int(data["event_index"]),
        )

    @classmethod
    def from_snapshot(cls, data: Mapping[str, Any]) -> "WeaponActionState":
        if data.get("schema") != "janus-ww1-actions-state-v1":
            raise ValueError("unsupported weapon action snapshot schema")
        profile = WeaponActionProfile.from_dict(data["profile"])
        state = cls(
            profile,
            ammo_in_mag=int(data["ammo_in_mag"]),
            reserve_ammo=int(data["reserve_ammo"]),
            crouched=bool(data.get("crouched", False)),
        )
        state.time = float(data["time"])
        state.aiming = bool(data["aiming"])
        state.sprinting = bool(data["sprinting"])
        state.fire_cooldown = float(data["fire_cooldown"])
        state.grenades_detonated = int(data.get("grenades_detonated", 0))
        state.active = cls._run_from_dict(data.get("active"))
        state.fuse = cls._run_from_dict(data.get("fuse"))
        return state
