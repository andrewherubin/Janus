"""Deterministic weapon ballistics: recoil, spread, hit zones and falloff."""

from __future__ import annotations

import math
from typing import Any, Dict, Iterable, List, Optional, Sequence, Tuple

from core.combat import ARMOR_REDUCTION_PER_POINT, apply_armor_reduction

Vec3 = Tuple[float, float, float]

HEADSHOT_MULTIPLIER = 2.75
TORSO_MULTIPLIER = 1.0
ARM_MULTIPLIER = 0.70
LEG_MULTIPLIER = 0.65
HEAD_ARMOR_FACTOR = 0.5
ADS_RECOIL_VERTICAL_SCALE = 0.72
ADS_RECOIL_HORIZONTAL_SCALE = 0.80
RECOIL_GROWTH_CAP = 1.6
RECOIL_PATTERN: Tuple[float, ...] = (0.35, -0.45, 0.55, -0.45)
CROUCH_SPREAD_SCALE = 0.80
RECOIL_SNAP_EPSILON = 0.001
DEFAULT_BULLET_SPEED = 600.0
DEFAULT_BULLET_GRAVITY = 9.81
DEFAULT_BULLET_DRAG = 0.0
DEFAULT_PROJECTILE_LIFETIME = 1.2
DEFAULT_PROJECTILE_RANGE = 360.0
PROJECTILE_EPSILON = 1.0e-9
GROUND_HIT_ITERATIONS = 24
FIRE_MODE_SINGLE = "single"
FIRE_MODE_BURST = "burst"
FIRE_MODE_AUTO = "auto"
VALID_FIRE_MODES: Tuple[str, ...] = (FIRE_MODE_SINGLE, FIRE_MODE_BURST, FIRE_MODE_AUTO)
DEFAULT_RESERVE_MAGAZINES = 3
DEFAULT_BURST_ROUNDS = 3

ZONE_MULTIPLIERS: Dict[str, float] = {
    "head": HEADSHOT_MULTIPLIER,
    "torso": TORSO_MULTIPLIER,
    "arm": ARM_MULTIPLIER,
    "leg": LEG_MULTIPLIER,
}
ZONE_PRIORITY: Dict[str, int] = {"head": 4, "torso": 3, "arm": 2, "leg": 1}
VALID_ZONES: Tuple[str, ...] = ("head", "torso", "arm", "leg")

WEAPON_PARAM_DEFAULTS: Dict[str, Any] = {
    "recoil": 0.3,
    "recoil_vertical": 1.5,
    "recoil_horizontal": 0.5,
    "recoil_horizontal_bias": 0.0,
    "recoil_recovery": 9.0,
    "recoil_growth": 0.08,
    "spread_hip": 1.0,
    "spread_ads": 0.2,
    "spread_move": 0.8,
    "spread_bloom": 0.4,
    "spread_max": 3.0,
    "spread_recovery": 4.0,
    "falloff_start": 30.0,
    "falloff_min": 0.6,
    "pellet_count": 1,
    "automatic": False,
    "burst_rounds": DEFAULT_BURST_ROUNDS,
    "bullet_speed": DEFAULT_BULLET_SPEED,
    "bullet_gravity": DEFAULT_BULLET_GRAVITY,
    "bullet_drag": DEFAULT_BULLET_DRAG,
    "projectile_lifetime": DEFAULT_PROJECTILE_LIFETIME,
    "projectile_range": DEFAULT_PROJECTILE_RANGE,
}

HITBOX_SHAPES: Tuple[Dict[str, Any], ...] = (
    {"name": "head", "zone": "head", "kind": "sphere", "center": (0.0, 0.72, 0.0), "radius": 0.16},
    {"name": "torso", "zone": "torso", "kind": "box", "center": (0.0, 0.25, 0.0), "half": (0.24, 0.32, 0.15)},
    {"name": "arm_l", "zone": "arm", "kind": "box", "center": (-0.33, 0.23, 0.0), "half": (0.09, 0.26, 0.10)},
    {"name": "arm_r", "zone": "arm", "kind": "box", "center": (0.33, 0.23, 0.0), "half": (0.09, 0.26, 0.10)},
    {"name": "leg_l", "zone": "leg", "kind": "box", "center": (-0.13, -0.42, 0.0), "half": (0.11, 0.30, 0.12)},
    {"name": "leg_r", "zone": "leg", "kind": "box", "center": (0.13, -0.42, 0.0), "half": (0.11, 0.30, 0.12)},
)


def weapon_params(config: Dict[str, Any]) -> Dict[str, Any]:
    """Normalize weapon JSON config with combat defaults."""
    out: Dict[str, Any] = {
        "id": str(config.get("id", config.get("weapon_id", "rifle"))),
        "range": float(config.get("range", 80.0)),
        "fire_rate": float(config.get("fire_rate", 0.25)),
        "reload_time": float(config.get("reload_time", 1.5)),
        "magazine_size": int(config.get("magazine_size", 8)),
        "reserve_ammo": int(
            config.get("reserve_ammo", int(config.get("magazine_size", 8)) * DEFAULT_RESERVE_MAGAZINES)
        ),
        "damage_min": int(config.get("damage_min", 20)),
        "damage_max": int(config.get("damage_max", 30)),
    }
    for key, default in WEAPON_PARAM_DEFAULTS.items():
        value = config.get(key, default)
        if key in ("pellet_count", "magazine_size", "burst_rounds"):
            out[key] = max(1, int(value))
        elif key == "automatic":
            out[key] = bool(value)
        else:
            out[key] = float(value)
    return out


def weapon_fire_modes(config: Dict[str, Any]) -> List[str]:
    """Normalize data-driven selectable fire modes; default from automatic flag."""
    raw = config.get("fire_modes")
    modes: List[str] = []
    if isinstance(raw, (list, tuple)):
        for item in raw:
            mode = str(item)
            if mode in VALID_FIRE_MODES and mode not in modes:
                modes.append(mode)
    if not modes:
        modes = [FIRE_MODE_AUTO] if bool(config.get("automatic", False)) else [FIRE_MODE_SINGLE]
    return modes


def reload_result(ammo_in_mag: int, magazine_size: int, reserve_ammo: int) -> Dict[str, int]:
    """Partial magazine reload: move up to the missing rounds from reserve."""
    mag = max(1, int(magazine_size))
    current = max(0, min(mag, int(ammo_in_mag)))
    reserve = max(0, int(reserve_ammo))
    needed = mag - current
    loaded = min(needed, reserve)
    return {
        "ammo_in_mag": current + loaded,
        "reserve_ammo": reserve - loaded,
        "loaded": loaded,
    }


def clamp(value: float, low: float, high: float) -> float:
    return max(low, min(high, value))


def zone_multiplier(zone: str) -> float:
    return ZONE_MULTIPLIERS.get(zone, TORSO_MULTIPLIER)


def is_valid_zone(zone: str) -> bool:
    return zone in ZONE_MULTIPLIERS


def zone_priority(zone: str) -> int:
    return ZONE_PRIORITY.get(zone, 0)


def zone_center_local(zone: str) -> Vec3:
    if zone == "head":
        return (0.0, 0.72, 0.0)
    if zone == "torso":
        return (0.0, 0.25, 0.0)
    if zone == "arm":
        return (0.0, 0.23, 0.0)
    if zone == "leg":
        return (0.0, -0.42, 0.0)
    return (0.0, 0.25, 0.0)


def recoil_impulse(
    recoil_vertical: float,
    recoil_horizontal: float,
    recoil_growth: float,
    shot_index: int,
    aim_blend: float,
    horizontal_roll: float,
    horizontal_bias: float = 0.0,
) -> Dict[str, float]:
    """Per-shot recoil impulse in degrees, deterministic for fixed roll."""
    index = max(0, int(shot_index))
    growth = max(0.0, float(recoil_growth))
    sustained = min(1.0 + index * growth, RECOIL_GROWTH_CAP)
    aim = clamp(float(aim_blend), 0.0, 1.0)
    pattern = RECOIL_PATTERN[index % len(RECOIL_PATTERN)]
    roll = clamp(float(horizontal_roll), -1.0, 1.0)
    bias = clamp(float(horizontal_bias), -1.0, 1.0)
    vertical_scale = 1.0 - aim * (1.0 - ADS_RECOIL_VERTICAL_SCALE)
    horizontal_scale = 1.0 - aim * (1.0 - ADS_RECOIL_HORIZONTAL_SCALE)
    vertical = float(recoil_vertical) * sustained * vertical_scale
    horizontal = (
        float(recoil_horizontal)
        * sustained
        * (pattern * 0.55 + roll * 0.45 + bias)
        * horizontal_scale
    )
    return {"vertical": vertical, "horizontal": horizontal}


def recover_recoil(
    pitch: float, yaw: float, recovery_rate: float, delta: float
) -> Dict[str, float]:
    """Exponential recovery of stored recoil offsets toward zero."""
    if delta <= 0.0 or recovery_rate <= 0.0:
        return {"pitch": float(pitch), "yaw": float(yaw)}
    factor = math.exp(-max(0.0, float(recovery_rate)) * float(delta))
    new_pitch = float(pitch) * factor
    new_yaw = float(yaw) * factor
    if abs(new_pitch) < RECOIL_SNAP_EPSILON:
        new_pitch = 0.0
    if abs(new_yaw) < RECOIL_SNAP_EPSILON:
        new_yaw = 0.0
    return {"pitch": new_pitch, "yaw": new_yaw}


def spread_degrees(
    spread_hip: float,
    spread_ads: float,
    spread_move: float,
    aim_blend: float,
    moving: bool,
    crouched: bool,
    bloom: float,
) -> float:
    """Current cone spread in degrees from stance, movement and bloom."""
    aim = clamp(float(aim_blend), 0.0, 1.0)
    base = float(spread_hip) + (float(spread_ads) - float(spread_hip)) * aim
    move = float(spread_move) * (1.0 - aim * 0.45) if moving else 0.0
    crouch_scale = CROUCH_SPREAD_SCALE if crouched else 1.0
    bloom_scale = 1.0 - aim * 0.25
    total = (base + move) * crouch_scale + max(0.0, float(bloom)) * bloom_scale
    return max(0.0, total)


def distance_falloff(
    distance: float, falloff_start: float, weapon_range: float, falloff_min: float
) -> float:
    """Damage multiplier from distance: 1.0 until falloff_start, then min at range."""
    dist = max(0.0, float(distance))
    start = max(0.0, float(falloff_start))
    max_range = max(0.0, float(weapon_range))
    minimum = clamp(float(falloff_min), 0.0, 1.0)
    if dist <= start:
        return 1.0
    if max_range <= start or dist >= max_range:
        return minimum
    t = (dist - start) / (max_range - start)
    return 1.0 + (minimum - 1.0) * t


def calculate_hit_damage(
    base_damage: int,
    zone: str,
    distance: float,
    weapon_range: float,
    falloff_start: float,
    falloff_min: float,
    armor_value: float = 0.0,
) -> int:
    """Apply zone multiplier, range falloff and armor to base damage."""
    base = max(1, int(base_damage))
    mult = zone_multiplier(zone)
    falloff = distance_falloff(distance, falloff_start, weapon_range, falloff_min)
    scaled = int(base * mult * falloff)
    if scaled < 1:
        scaled = 1
    if armor_value <= 0.0:
        return scaled
    effective_armor = float(armor_value) * (
        HEAD_ARMOR_FACTOR if zone == "head" else 1.0
    )
    reduced = scaled - (scaled * ARMOR_REDUCTION_PER_POINT * effective_armor)
    return max(1, int(reduced))


def pellet_damage(base_damage: int, pellet_count: int) -> int:
    """Split a rolled base damage value across shotgun pellets."""
    count = max(1, int(pellet_count))
    return max(1, int(max(1, int(base_damage)) / count))


def is_hit_blocked(hit_distance: float, obstruction_distance: float) -> bool:
    """True when a closer wall/cover distance blocks the zone hit."""
    if obstruction_distance < 0.0:
        return False
    return hit_distance > obstruction_distance + 1.0e-6


def _vec_sub(a: Sequence[float], b: Sequence[float]) -> Vec3:
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def _vec_add(a: Sequence[float], b: Sequence[float]) -> Vec3:
    return (a[0] + b[0], a[1] + b[1], a[2] + b[2])


def _vec_scale(a: Sequence[float], s: float) -> Vec3:
    return (a[0] * s, a[1] * s, a[2] * s)


def _vec_dot(a: Sequence[float], b: Sequence[float]) -> float:
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def _vec_length(a: Sequence[float]) -> float:
    return math.sqrt(_vec_dot(a, a))


def _normalize(a: Sequence[float]) -> Vec3:
    length = _vec_length(a)
    if length <= 1.0e-9:
        return (0.0, 0.0, -1.0)
    return (a[0] / length, a[1] / length, a[2] / length)


def world_to_local_point(point: Sequence[float], target_pos: Sequence[float], yaw_deg: float) -> Vec3:
    delta = _vec_sub(point, target_pos)
    yaw = math.radians(yaw_deg)
    c = math.cos(yaw)
    s = math.sin(yaw)
    return (delta[0] * c - delta[2] * s, delta[1], delta[0] * s + delta[2] * c)


def local_to_world_point(local: Sequence[float], target_pos: Sequence[float], yaw_deg: float) -> Vec3:
    yaw = math.radians(yaw_deg)
    c = math.cos(yaw)
    s = math.sin(yaw)
    world = (local[0] * c + local[2] * s, local[1], -local[0] * s + local[2] * c)
    return _vec_add(world, target_pos)


def world_to_local_dir(direction: Sequence[float], yaw_deg: float) -> Vec3:
    yaw = math.radians(yaw_deg)
    c = math.cos(yaw)
    s = math.sin(yaw)
    return (direction[0] * c - direction[2] * s, direction[1], direction[0] * s + direction[2] * c)


def _ray_sphere(origin: Vec3, direction: Vec3, center: Vec3, radius: float) -> Optional[float]:
    oc = _vec_sub(origin, center)
    b = _vec_dot(oc, direction)
    c = _vec_dot(oc, oc) - radius * radius
    disc = b * b - c
    if disc < 0.0:
        return None
    sqrt_disc = math.sqrt(disc)
    t = -b - sqrt_disc
    if t < 0.0:
        t = -b + sqrt_disc
    if t < 0.0:
        return None
    return t


def _ray_box(origin: Vec3, direction: Vec3, center: Vec3, half: Vec3) -> Optional[float]:
    tmin = 0.0
    tmax = 1.0e12
    for axis in range(3):
        o = origin[axis] - center[axis]
        d = direction[axis]
        h = half[axis]
        if abs(d) < 1.0e-9:
            if o < -h or o > h:
                return None
            continue
        t1 = (-h - o) / d
        t2 = (h - o) / d
        if t1 > t2:
            t1, t2 = t2, t1
        if t1 > tmin:
            tmin = t1
        if t2 < tmax:
            tmax = t2
        if tmin > tmax:
            return None
    if tmax < 0.0:
        return None
    if tmin < 0.0:
        return 0.0
    return tmin


def locate_hit(
    origin: Sequence[float],
    direction: Sequence[float],
    target_pos: Sequence[float],
    target_yaw_deg: float,
    max_distance: float = 1.0e9,
    alive: bool = True,
) -> Optional[Dict[str, Any]]:
    """Intersect a world ray against enemy-local hit zones; nearest wins."""
    if not alive:
        return None
    dir_world = _normalize(direction)
    if max_distance < 0.0:
        return None
    local_origin = world_to_local_point(origin, target_pos, target_yaw_deg)
    local_dir = world_to_local_dir(dir_world, target_yaw_deg)
    best_t: Optional[float] = None
    best_shape: Optional[Dict[str, Any]] = None
    for shape in HITBOX_SHAPES:
        center = shape["center"]
        if shape["kind"] == "sphere":
            t = _ray_sphere(local_origin, local_dir, center, float(shape["radius"]))
        else:
            t = _ray_box(local_origin, local_dir, center, shape["half"])
        if t is None or t < 0.0 or t > max_distance:
            continue
        if best_t is None or t < best_t:
            best_t = t
            best_shape = shape
    if best_t is None or best_shape is None:
        return None
    point = _vec_add(origin, _vec_scale(dir_world, best_t))
    return {
        "zone": best_shape["zone"],
        "part": best_shape["name"],
        "distance": best_t,
        "point": point,
        "normal": _vec_scale(dir_world, -1.0),
    }


def apply_spread_direction(
    forward: Sequence[float],
    spread_deg: float,
    roll_u: float,
    roll_v: float,
) -> Vec3:
    """Cone spread as pure deterministic math using two uniform [0,1) rolls."""
    fwd = _normalize(forward)
    if spread_deg <= 0.0:
        return fwd
    angle = math.radians(spread_deg) * math.sqrt(clamp(roll_u, 0.0, 1.0))
    roll = clamp(roll_v, 0.0, 1.0) * math.tau
    right = (0.0 * fwd[1] - fwd[2] * 1.0, fwd[2] * 0.0 - fwd[0] * 0.0, fwd[0] * 1.0 - fwd[1] * 0.0)
    if _vec_length(right) < 1.0e-6:
        right = (1.0, 0.0, 0.0)
    right = _normalize(right)
    up = _normalize(
        (
            right[1] * fwd[2] - right[2] * fwd[1],
            right[2] * fwd[0] - right[0] * fwd[2],
            right[0] * fwd[1] - right[1] * fwd[0],
        )
    )
    tangent = math.tan(angle)
    offset = _vec_add(
        _vec_scale(right, tangent * math.cos(roll)),
        _vec_scale(up, tangent * math.sin(roll)),
    )
    return _normalize(_vec_add(fwd, offset))


def locate_hit_segment(
    start: Sequence[float],
    end: Sequence[float],
    target_pos: Sequence[float],
    target_yaw_deg: float,
    alive: bool = True,
) -> Optional[Dict[str, Any]]:
    """Intersect a swept world segment against enemy-local hit zones."""
    if not alive:
        return None
    start_v = (float(start[0]), float(start[1]), float(start[2]))
    end_v = (float(end[0]), float(end[1]), float(end[2]))
    segment = _vec_sub(end_v, start_v)
    length = _vec_length(segment)
    if length <= PROJECTILE_EPSILON:
        return None
    direction = _vec_scale(segment, 1.0 / length)
    return locate_hit(start_v, direction, target_pos, target_yaw_deg, length, alive)


def initial_projectile_velocity(direction: Sequence[float], speed: float) -> Vec3:
    """Convert aim direction and muzzle speed into initial projectile velocity."""
    fwd = _normalize(direction)
    scalar = max(0.0, float(speed))
    return _vec_scale(fwd, scalar)


def advance_projectile(
    position: Sequence[float],
    velocity: Sequence[float],
    delta: float,
    gravity: float = DEFAULT_BULLET_GRAVITY,
    drag: float = DEFAULT_BULLET_DRAG,
) -> Dict[str, Vec3]:
    """Exact analytic motion step for linear drag plus constant gravity."""
    pos = (float(position[0]), float(position[1]), float(position[2]))
    vel = (float(velocity[0]), float(velocity[1]), float(velocity[2]))
    dt = max(0.0, float(delta))
    g = max(0.0, float(gravity))
    k = max(0.0, float(drag))
    if dt <= 0.0:
        return {"position": pos, "velocity": vel}
    ay = -g
    if k <= PROJECTILE_EPSILON:
        half_dt2 = 0.5 * dt * dt
        new_pos = (
            pos[0] + vel[0] * dt,
            pos[1] + vel[1] * dt + ay * half_dt2,
            pos[2] + vel[2] * dt,
        )
        new_vel = (vel[0], vel[1] + ay * dt, vel[2])
        return {"position": new_pos, "velocity": new_vel}
    decay = math.exp(-k * dt)
    factor = (1.0 - decay) / k
    pos_factor = (dt - factor) / k
    new_pos = (
        pos[0] + vel[0] * factor,
        pos[1] + vel[1] * factor + ay * pos_factor,
        pos[2] + vel[2] * factor,
    )
    new_vel = (vel[0] * decay, vel[1] * decay + ay * factor, vel[2] * decay)
    return {"position": new_pos, "velocity": new_vel}


def projectile_reach_time(distance: float, speed: float, drag: float = DEFAULT_BULLET_DRAG) -> Optional[float]:
    """Time for a horizontal launch to cover ``distance``; None if unreachable."""
    dist = max(0.0, float(distance))
    v = max(0.0, float(speed))
    k = max(0.0, float(drag))
    if v <= PROJECTILE_EPSILON:
        if dist <= 0.0:
            return 0.0
        return None
    if dist <= 0.0:
        return 0.0
    if k <= PROJECTILE_EPSILON:
        return dist / v
    ratio = dist * k / v
    if ratio >= 1.0:
        return None
    return -math.log(1.0 - ratio) / k


def projectile_drop_at_distance(
    distance: float,
    speed: float,
    gravity: float = DEFAULT_BULLET_GRAVITY,
    drag: float = DEFAULT_BULLET_DRAG,
) -> Optional[float]:
    """Vertical drop in metres for a level shot at a given horizontal distance."""
    flight = projectile_reach_time(distance, speed, drag)
    if flight is None:
        return None
    g = max(0.0, float(gravity))
    k = max(0.0, float(drag))
    if k <= PROJECTILE_EPSILON:
        return 0.5 * g * flight * flight
    factor = (1.0 - math.exp(-k * flight)) / k
    return g * (flight - factor) / k


def simulate_projectile(
    origin: Sequence[float],
    direction: Sequence[float],
    speed: float,
    gravity: float = DEFAULT_BULLET_GRAVITY,
    drag: float = DEFAULT_BULLET_DRAG,
    delta: float = 0.05,
    max_time: float = 2.0,
    max_range: float = 1000.0,
    ground_y: Optional[float] = None,
) -> Dict[str, Any]:
    """Sample a deterministic projectile flight until time/range/ground limits."""
    pos = (float(origin[0]), float(origin[1]), float(origin[2]))
    vel = initial_projectile_velocity(direction, speed)
    samples: List[Vec3] = [pos]
    times: List[float] = [0.0]
    t = 0.0
    travelled = 0.0
    hit_ground = False
    step_dt = max(1.0e-4, float(delta))
    limit_t = max(0.0, float(max_time))
    limit_r = max(0.0, float(max_range))
    ground = None if ground_y is None else float(ground_y)
    while t < limit_t - PROJECTILE_EPSILON and travelled < limit_r - PROJECTILE_EPSILON:
        dt = min(step_dt, limit_t - t)
        nxt = advance_projectile(pos, vel, dt, gravity, drag)
        new_pos = nxt["position"]
        new_vel = nxt["velocity"]
        seg_len = _vec_length(_vec_sub(new_pos, pos))
        if seg_len <= PROJECTILE_EPSILON:
            break
        end_dt = dt
        hit_ground_step = False
        if ground is not None and new_pos[1] <= ground:
            lo = 0.0
            hi = dt
            for _ in range(GROUND_HIT_ITERATIONS):
                mid = 0.5 * (lo + hi)
                mid_pos = advance_projectile(pos, vel, mid, gravity, drag)["position"]
                if mid_pos[1] <= ground:
                    hi = mid
                else:
                    lo = mid
            grounded = advance_projectile(pos, vel, hi, gravity, drag)
            hit_pos = grounded["position"]
            if hit_pos[1] > ground:
                hit_pos = (hit_pos[0], ground, hit_pos[2])
            end_dt = hi
            new_pos = hit_pos
            new_vel = grounded["velocity"]
            seg_len = _vec_length(_vec_sub(new_pos, pos))
            hit_ground_step = True
        remaining = limit_r - travelled
        hit_range_step = False
        if seg_len >= remaining:
            frac = clamp(remaining / seg_len, 0.0, 1.0)
            if frac < 1.0 - PROJECTILE_EPSILON:
                clipped = advance_projectile(pos, vel, end_dt * frac, gravity, drag)
                new_pos = clipped["position"]
                new_vel = clipped["velocity"]
                end_dt *= frac
                seg_len = remaining
                hit_ground_step = False
            hit_range_step = True
            seg_len = min(seg_len, remaining)
        pos = new_pos
        vel = new_vel
        t += end_dt
        travelled = min(limit_r, travelled + seg_len)
        samples.append(pos)
        times.append(t)
        if hit_ground_step:
            hit_ground = True
            break
        if hit_range_step:
            break
    return {
        "samples": samples,
        "times": times,
        "end_position": pos,
        "end_velocity": vel,
        "flight_time": t,
        "distance": travelled,
        "hit_ground": hit_ground,
    }
