class_name WW1LeanRules
extends RefCounted

## Pure deterministic horizontal-lean helpers for the WW1 trench player.
##
## Lean is a first-person Q/E shoulder shift around cover edges: the eye and
## weapon move sideways (-1 = left, +1 = right) without ever raising the eye.
## It is intentionally independent of the (removed) vertical peek-over-parapet
## mechanic. Every function here is stdlib-pure and unit-testable without a
## scene or terrain.

const LEAN_MAX_OFFSET_M := 0.33
## Upper bound on the horizontal eye/muzzle shift, metres.

const LEAN_BLEND_RATE := 8.0
## Exponential blend rate toward the requested lean (1/s).

const LEAN_ROLL_DEG := 4.0
## Camera roll toward the lean side at full lean (degrees).

const LEAN_ACTIVE_THRESHOLD := 0.05
## |lean| values at or above this threshold count as "leaning".

const LEAN_CLEAR_STEPS := 6
## Clearance probe steps (coarse deterministic sweep from full offset inward).


static func lean_target(left: bool, right: bool) -> float:
	## Requested lean from the two key inputs: -1 left, +1 right, 0 neither.
	if left and not right:
		return -1.0
	if right and not left:
		return 1.0
	return 0.0


static func blend(current: float, target: float, delta: float) -> float:
	## Exponential approach of the current lean toward the target over `delta`.
	var dt := maxf(0.0, delta)
	if dt <= 0.0:
		return current
	return lerpf(current, target, 1.0 - exp(-LEAN_BLEND_RATE * dt))


static func roll_deg(lean: float) -> float:
	## Signed camera roll (degrees) for the current lean amount.
	return LEAN_ROLL_DEG * clampf(lean, -1.0, 1.0)


static func offset_m(lean: float) -> float:
	## Signed lateral eye/weapon shift (metres) for the current lean amount.
	return LEAN_MAX_OFFSET_M * clampf(lean, -1.0, 1.0)


static func is_leaning(lean: float) -> bool:
	return absf(lean) >= LEAN_ACTIVE_THRESHOLD


static func clamp_lean(
	lean: float,
	base: Vector3,
	right: Vector3,
	clearance: Callable
) -> float:
	## Clamp the desired lean so the shifted eye/muzzle stays clear of solid
	## cover. `right` is the world-space unit vector of the lean direction
	## (+x = right); `clearance` is a Callable(Vector3 probe_pos) -> bool that
	## returns true when a probe position is clear of solid cover. Sweeps from
	## the full offset inward and returns the largest clear signed lean [-1,1].
	var desired := clampf(lean, -1.0, 1.0)
	if desired == 0.0:
		return 0.0
	var dir := right.normalized()
	if dir.length_squared() < 0.0001:
		return desired
	if not clearance.is_valid():
		return desired
	for i in range(LEAN_CLEAR_STEPS, -1, -1):
		var frac := float(i) / float(LEAN_CLEAR_STEPS)
		var probe := base + dir * (desired * LEAN_MAX_OFFSET_M * frac)
		if bool(clearance.call(probe)):
			return desired * frac
	return 0.0
