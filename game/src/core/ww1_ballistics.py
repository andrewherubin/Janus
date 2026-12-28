"""Deterministic WW1 projectile ballistics (pure, engine-independent).

Simplified physics model used by the trench runtime and mirrored in
``game/src/rules/ww1_ballistics_rules.gd``:
- constant downward gravity (9.81 m/s^2) and linear exponential drag
  (``bullet_drag`` is a per-second velocity decay coefficient, not a real
  ballistic coefficient table);
- no wind, no Coriolis/Spin drift, no air-density or temperature variation,
  no ricochet and no fragment/secondary penetration;
- ``zero_range_m`` is recorded as 0.0 (bore-aligned aim, no iron-sight
  elevation compensation), so drop is visible over distance;
- integration uses the closed-form solution for linear drag + gravity per
  substep; substeps are bounded by a maximum straight-line travel so swept
  segment collision queries cannot tunnel through walls or characters.
"""

from __future__ import annotations

import math
from typing import Any, Callable, Dict, List, Mapping, Optional, Sequence, Tuple

Vec3 = Tuple[float, float, float]

DEFAULT_GRAVITY_MPS2 = 9.81
DEFAULT_DRAG_PER_S = 0.35
DEFAULT_MUZZLE_VELOCITY_MPS = 744.0
DEFAULT_LIFETIME_S = 1.5
DEFAULT_RANGE_M = 760.0
DEFAULT_ZERO_RANGE_M = 0.0
MAX_SUBSTEP_TRAVEL_M = 6.0
MAX_SUBSTEPS = 12
PROJECTILE_EPSILON = 1.0e-9

# Mirrors game/data/weapons.json (validated in tests parity/standards checks).
WEAPON_BALLISTICS: Dict[str, Dict[str, float]] = {
    "smle_no1_mk3": {
        "muzzle_velocity_mps": 744.0,
        "gravity_mps2": 9.81,
        "drag_per_second": 0.35,
        "projectile_lifetime_s": 1.5,
        "projectile_range_m": 760.0,
        "zero_range_m": 0.0,
    },
    "gewehr_98": {
        "muzzle_velocity_mps": 878.0,
        "gravity_mps2": 9.81,
        "drag_per_second": 0.33,
        "projectile_lifetime_s": 1.5,
        "projectile_range_m": 800.0,
        "zero_range_m": 0.0,
    },
    "webley_mk6": {
        "muzzle_velocity_mps": 195.0,
        "gravity_mps2": 9.81,
        "drag_per_second": 0.55,
        "projectile_lifetime_s": 0.8,
        "projectile_range_m": 90.0,
        "zero_range_m": 0.0,
    },
    "luger_p08": {
        "muzzle_velocity_mps": 350.0,
        "gravity_mps2": 9.81,
        "drag_per_second": 0.50,
        "projectile_lifetime_s": 0.9,
        "projectile_range_m": 120.0,
        "zero_range_m": 0.0,
    },
    "lewis_gun": {
        "muzzle_velocity_mps": 744.0,
        "gravity_mps2": 9.81,
        "drag_per_second": 0.38,
        "projectile_lifetime_s": 1.3,
        "projectile_range_m": 600.0,
        "zero_range_m": 0.0,
    },
    "mg08_15": {
        "muzzle_velocity_mps": 878.0,
        "gravity_mps2": 9.81,
        "drag_per_second": 0.37,
        "projectile_lifetime_s": 1.35,
        "projectile_range_m": 640.0,
        "zero_range_m": 0.0,
    },
}

DEFAULT_PROFILE: Dict[str, float] = {
    "muzzle_velocity_mps": DEFAULT_MUZZLE_VELOCITY_MPS,
    "gravity_mps2": DEFAULT_GRAVITY_MPS2,
    "drag_per_second": DEFAULT_DRAG_PER_S,
    "projectile_lifetime_s": DEFAULT_LIFETIME_S,
    "projectile_range_m": DEFAULT_RANGE_M,
    "zero_range_m": DEFAULT_ZERO_RANGE_M,
}


def weapon_ballistics(weapon_id: str) -> Dict[str, Any]:
    profile = dict(WEAPON_BALLISTICS.get(weapon_id, DEFAULT_PROFILE))
    profile["weapon_id"] = str(weapon_id)
    return profile


def _clamp(value: float, low: float, high: float) -> float:
    return max(low, min(high, value))


def _vec_sub(a: Sequence[float], b: Sequence[float]) -> Vec3:
    return (float(a[0]) - float(b[0]), float(a[1]) - float(b[1]), float(a[2]) - float(b[2]))


def _vec_add(a: Sequence[float], b: Sequence[float]) -> Vec3:
    return (float(a[0]) + float(b[0]), float(a[1]) + float(b[1]), float(a[2]) + float(b[2]))


def _vec_scale(a: Sequence[float], s: float) -> Vec3:
    return (float(a[0]) * s, float(a[1]) * s, float(a[2]) * s)


def _vec_dot(a: Sequence[float], b: Sequence[float]) -> float:
    return float(a[0]) * float(b[0]) + float(a[1]) * float(b[1]) + float(a[2]) * float(b[2])


def _vec_length(a: Sequence[float]) -> float:
    return math.sqrt(_vec_dot(a, a))


def _normalize(v: Sequence[float], fallback: Vec3 = (0.0, 0.0, -1.0)) -> Vec3:
    length = _vec_length(v)
    if length <= PROJECTILE_EPSILON:
        return fallback
    return (float(v[0]) / length, float(v[1]) / length, float(v[2]) / length)


def initial_velocity(direction: Sequence[float], speed: float) -> Vec3:
    fwd = _normalize(direction)
    scalar = max(0.0, float(speed))
    return _vec_scale(fwd, scalar)


def launch_projectile(origin: Sequence[float], direction: Sequence[float], weapon_id: str) -> Dict[str, Any]:
    profile = weapon_ballistics(weapon_id)
    velocity = initial_velocity(direction, float(profile["muzzle_velocity_mps"]))
    return {
        "position": (float(origin[0]), float(origin[1]), float(origin[2])),
        "velocity": velocity,
        "age": 0.0,
        "distance": 0.0,
        "weapon_id": str(weapon_id),
        "profile": profile,
    }


def advance_motion(
    position: Sequence[float],
    velocity: Sequence[float],
    delta: float,
    gravity: float = DEFAULT_GRAVITY_MPS2,
    drag: float = DEFAULT_DRAG_PER_S,
) -> Dict[str, Any]:
    """Closed-form linear-drag + constant-gravity integration step."""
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


def substep_count(velocity: Sequence[float], delta: float, max_substep_travel_m: float = MAX_SUBSTEP_TRAVEL_M) -> int:
    dt = max(0.0, float(delta))
    speed = _vec_length(velocity)
    step_m = max(0.1, float(max_substep_travel_m))
    if dt <= 0.0 or speed <= PROJECTILE_EPSILON:
        return 1
    return max(1, min(MAX_SUBSTEPS, int(math.ceil(speed * dt / step_m))))


def substep_projectile(
    position: Sequence[float],
    velocity: Sequence[float],
    delta: float,
    gravity: float = DEFAULT_GRAVITY_MPS2,
    drag: float = DEFAULT_DRAG_PER_S,
    max_substep_travel_m: float = MAX_SUBSTEP_TRAVEL_M,
) -> List[Dict[str, Any]]:
    """Integrate one frame into bounded straight-line substeps."""
    n = substep_count(velocity, delta, max_substep_travel_m)
    dt = max(0.0, float(delta)) / float(n)
    pos = (float(position[0]), float(position[1]), float(position[2]))
    vel = (float(velocity[0]), float(velocity[1]), float(velocity[2]))
    out: List[Dict[str, Any]] = []
    for _ in range(n):
        nxt = advance_motion(pos, vel, dt, gravity, drag)
        new_pos = nxt["position"]
        new_vel = nxt["velocity"]
        out.append({
            "start": pos,
            "end": new_pos,
            "velocity": new_vel,
            "dt": dt,
            "travel": _vec_length(_vec_sub(new_pos, pos)),
        })
        pos = new_pos
        vel = new_vel
    return out


def time_of_flight(distance: float, speed: float, drag: float = DEFAULT_DRAG_PER_S) -> Optional[float]:
    dist = max(0.0, float(distance))
    v = max(0.0, float(speed))
    k = max(0.0, float(drag))
    if v <= PROJECTILE_EPSILON:
        return 0.0 if dist <= 0.0 else None
    if dist <= 0.0:
        return 0.0
    if k <= PROJECTILE_EPSILON:
        return dist / v
    ratio = dist * k / v
    if ratio >= 1.0:
        return None
    return -math.log(1.0 - ratio) / k


def drop_at_distance(
    distance: float,
    speed: float,
    gravity: float = DEFAULT_GRAVITY_MPS2,
    drag: float = DEFAULT_DRAG_PER_S,
) -> Optional[float]:
    flight = time_of_flight(distance, speed, drag)
    if flight is None:
        return None
    t = float(flight)
    g = max(0.0, float(gravity))
    k = max(0.0, float(drag))
    if k <= PROJECTILE_EPSILON:
        return 0.5 * g * t * t
    factor = (1.0 - math.exp(-k * t)) / k
    return g * (t - factor) / k


def simulate_trajectory(
    origin: Sequence[float],
    direction: Sequence[float],
    weapon_id: str,
    step_dt: float = 1.0 / 120.0,
    max_time: Optional[float] = None,
    max_range: Optional[float] = None,
    ground_y: Optional[float] = None,
) -> Dict[str, Any]:
    profile = weapon_ballistics(weapon_id)
    pos = (float(origin[0]), float(origin[1]), float(origin[2]))
    vel = initial_velocity(direction, float(profile["muzzle_velocity_mps"]))
    gravity = float(profile["gravity_mps2"])
    drag = float(profile["drag_per_second"])
    limit_t = float(profile["projectile_lifetime_s"]) if max_time is None else max(0.0, float(max_time))
    limit_r = float(profile["projectile_range_m"]) if max_range is None else max(0.0, float(max_range))
    step = max(1.0e-4, float(step_dt))
    t = 0.0
    travelled = 0.0
    samples: List[Vec3] = [pos]
    times: List[float] = [0.0]
    hit_ground = False
    while t < limit_t - PROJECTILE_EPSILON and travelled < limit_r - PROJECTILE_EPSILON:
        dt = min(step, limit_t - t)
        nxt = advance_motion(pos, vel, dt, gravity, drag)
        new_pos = nxt["position"]
        new_vel = nxt["velocity"]
        seg_len = _vec_length(_vec_sub(new_pos, pos))
        if seg_len <= PROJECTILE_EPSILON:
            break
        end_dt = dt
        hit_ground_step = False
        if ground_y is not None and new_pos[1] <= float(ground_y):
            lo = 0.0
            hi = dt
            for _ in range(24):
                mid = 0.5 * (lo + hi)
                mid_pos = advance_motion(pos, vel, mid, gravity, drag)["position"]
                if mid_pos[1] <= float(ground_y):
                    hi = mid
                else:
                    lo = mid
            grounded = advance_motion(pos, vel, hi, gravity, drag)
            hit_pos = grounded["position"]
            ground = float(ground_y)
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
            frac = _clamp(remaining / seg_len, 0.0, 1.0)
            if frac < 1.0 - PROJECTILE_EPSILON:
                clipped = advance_motion(pos, vel, end_dt * frac, gravity, drag)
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


def segment_sphere_t(
    start: Sequence[float],
    end: Sequence[float],
    center: Sequence[float],
    radius: float,
) -> float:
    """Fraction [0,1] of first segment/sphere intersection, or -1.0."""
    p0 = (float(start[0]), float(start[1]), float(start[2]))
    p1 = (float(end[0]), float(end[1]), float(end[2]))
    d = _vec_sub(p1, p0)
    seg_len = _vec_length(d)
    if seg_len <= PROJECTILE_EPSILON or radius <= 0.0:
        return -1.0
    m = _vec_sub(p0, center)
    a = _vec_dot(d, d)
    b = 2.0 * _vec_dot(m, d)
    c = _vec_dot(m, m) - float(radius) * float(radius)
    disc = b * b - 4.0 * a * c
    if disc < 0.0:
        return -1.0
    root = math.sqrt(disc)
    # t is parameter along p0 + t*d with t in [0,1].
    t1 = (-b - root) / (2.0 * a)
    t2 = (-b + root) / (2.0 * a)
    if t1 >= 0.0 and t1 <= 1.0:
        return _clamp(t1, 0.0, 1.0)
    if t2 < 0.0 or t2 > 1.0:
        return -1.0
    return _clamp(t2, 0.0, 1.0)


def segment_capsule_t(
    start: Sequence[float],
    end: Sequence[float],
    a: Sequence[float],
    b: Sequence[float],
    radius: float,
) -> float:
    """Approximate first intersection with a vertical capsule (Y-aligned)."""
    if radius <= 0.0:
        return -1.0
    p0 = (float(start[0]), float(start[1]), float(start[2]))
    p1 = (float(end[0]), float(end[1]), float(end[2]))
    ax = float(a[0])
    az = float(a[2])
    ay0 = min(float(a[1]), float(b[1]))
    ay1 = max(float(a[1]), float(b[1]))
    # Infinite cylinder in XZ; solve quadratic for first crossing, then check
    # the Y range; check end-cap spheres when the segment enters from the ends.
    dx = p1[0] - p0[0]
    dz = p1[2] - p0[2]
    fx = p0[0] - ax
    fz = p0[2] - az
    qa = dx * dx + dz * dz
    t_hit = -1.0
    if qa > PROJECTILE_EPSILON:
        qb = 2.0 * (fx * dx + fz * dz)
        qc = fx * fx + fz * fz - float(radius) * float(radius)
        disc = qb * qb - 4.0 * qa * qc
        if disc >= 0.0:
            root = math.sqrt(disc)
            for t in ((-qb - root) / (2.0 * qa), (-qb + root) / (2.0 * qa)):
                if 0.0 <= t <= 1.0:
                    y = p0[1] + (p1[1] - p0[1]) * t
                    if ay0 <= y <= ay1:
                        t_hit = t
                        break
    if t_hit < 0.0:
        cap_a = segment_sphere_t(p0, p1, (ax, ay0, az), float(radius))
        cap_b = segment_sphere_t(p0, p1, (ax, ay1, az), float(radius))
        if cap_a >= 0.0 and cap_b >= 0.0:
            t_hit = min(cap_a, cap_b)
        elif cap_a >= 0.0:
            t_hit = cap_a
        elif cap_b >= 0.0:
            t_hit = cap_b
    # The cylinder test ignored Y, so a segment could enter outside the Y span
    # before crossing the capsule; evaluate the nearest valid candidate.
    return t_hit


def disperse_direction(
    forward: Sequence[float],
    spread_deg: float,
    roll_u: float,
    roll_v: float,
) -> Vec3:
    fwd = _normalize(forward)
    if spread_deg <= 0.0:
        return fwd
    angle = math.radians(float(spread_deg)) * math.sqrt(_clamp(float(roll_u), 0.0, 1.0))
    roll = _clamp(float(roll_v), 0.0, 1.0) * math.tau
    right = (0.0 * fwd[1] - fwd[2] * 1.0, fwd[2] * 0.0 - fwd[0] * 0.0, fwd[0] * 1.0 - fwd[1] * 0.0)
    if _vec_length(right) < 1.0e-6:
        right = (1.0, 0.0, 0.0)
    right = _normalize(right, (1.0, 0.0, 0.0))
    up = _normalize((
        right[1] * fwd[2] - right[2] * fwd[1],
        right[2] * fwd[0] - right[0] * fwd[2],
        right[0] * fwd[1] - right[1] * fwd[0],
    ))
    tangent = math.tan(angle)
    offset = _vec_add(_vec_scale(right, tangent * math.cos(roll)), _vec_scale(up, tangent * math.sin(roll)))
    return _normalize(_vec_add(fwd, offset), fwd)
