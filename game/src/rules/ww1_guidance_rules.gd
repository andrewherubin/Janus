class_name WW1GuidanceRules
extends RefCounted

## Pure deterministic guidance helpers for the WW1 trench mission: briefing
## copy, objective sequencing, compass/pointer layout and distance formatting.
## No engine nodes or mission state mutation here.

const ASSAULT_STEPS := [
	"1  March up from rear staging  — follow the trench and brass beacon to the front",
	"2  Clear Fire Bay II  — cross No Man's Land behind the creeping barrage",
	"3  Clear the Traverse  — work along the enemy trench in one sweep",
	"4  Clear Fire Bay I, then bomb the Dugout  — HOLD F to plant the charge",
	"5  Take the Strongpoint  — clear defenders, then HOLD F to capture",
	"6  Hold the Strongpoint against the counterattack, then withdraw to extraction",
]
const DEFENSE_STEPS := [
	"1  March up from rear staging to the front line",
	"2  Hold Fire Bay I, the Traverse and the Strongpoint",
	"3  Repel the probes, then three staged counterattack waves",
	"4  After relief arrives, reach the rear staging extraction point to hand over",
]


static func assault_active_index(done_flags: Array) -> int:
	for i in range(done_flags.size()):
		if not bool(done_flags[i]):
			return i
	return -1


static func defense_active_index(threat_flags: Array, lost_flags: Array, fallback: int = 0) -> int:
	if lost_flags.is_empty():
		return -1
	for i in range(threat_flags.size()):
		if i < lost_flags.size() and bool(lost_flags[i]):
			continue
		if bool(threat_flags[i]):
			return i
	for i in range(lost_flags.size()):
		if not bool(lost_flags[i]):
			return i
	if fallback >= 0 and fallback < lost_flags.size() and not bool(lost_flags[fallback]):
		return fallback
	return -1


static func route_steps(kind: String) -> Array:
	if kind == "defense":
		return (DEFENSE_STEPS as Array).duplicate()
	return (ASSAULT_STEPS as Array).duplicate()


static func briefing_summary(kind: String) -> String:
	if kind == "defense":
		return (
			"Dawn stand-to on the Juniper line. You start safe at rear staging — march up the "
			+ "communication trench to the front. Hold Fire Bay I, the Traverse and the Strongpoint "
			+ "through staged enemy probes and three counterattack waves, then reach the rear staging "
			+ "extraction point when relief arrives to hand over — when a point is threatened, "
			+ "the beacon turns red."
		)
	return (
		"Zero hour is coming. You start safe at rear staging — march up the communication trench "
		+ "to the front, then cross No Man's Land behind the creeping barrage and clear the enemy "
		+ "trench in order. Follow the brass beacon and compass marker, HOLD F at each objective, "
		+ "and after the counterattack is broken withdraw to the rear staging extraction point."
	)


static func briefing_route_text(kind: String) -> String:
	return "\n".join(route_steps(kind))


static func briefing_controls_text() -> String:
	return (
		"WASD move · Mouse look · Space jump · Shift sprint · C/Ctrl crouch (hold) - release to stand\n"
		+ "LMB fire · RMB aim · R reload · G grenade · V bayonet · Q/E lean / F interact (hold) · Esc free mouse\n"
		+ "Bullets fly and drop over distance · Use cover and fire from the trench"
	)


static func format_distance(distance_m: float) -> String:
	var m: int = maxi(0, int(round(distance_m)))
	return "%d m" % m


static func in_zone(px: float, pz: float, cx: float, cz: float, radius_m: float) -> bool:
	if radius_m <= 0.0:
		return false
	return Vector2(px - cx, pz - cz).length() <= radius_m


static func in_corridor(
	px: float, pz: float, ax: float, az: float, bx: float, bz: float,
	margin_m: float = 0.0, end_margin_m: float = -1.0
) -> bool:
	var a: Vector2 = Vector2(ax, az)
	var b: Vector2 = Vector2(bx, bz)
	var axis: Vector2 = b - a
	var total: float = axis.length()
	if total < 0.01:
		return false
	var dir: Vector2 = axis / total
	var along: float = (Vector2(px, pz) - a).dot(dir)
	var start_margin: float = clampf(margin_m, 0.0, total * 0.45)
	var end_m: float = margin_m if end_margin_m < 0.0 else end_margin_m
	var end_margin: float = clampf(end_m, 0.0, total * 0.45)
	return along >= start_margin and along <= total - end_margin


static func pointer_layout(
	view_size: Vector2,
	safe_rect: Rect2,
	camera_local: Vector3,
	in_front: bool,
	projected: Vector2
) -> Dictionary:
	var d: Vector2 = Vector2(camera_local.x, -camera_local.y)
	if not in_front:
		# Behind the player: point to the nearer shoulder to turn toward.
		var side_x: float = camera_local.x if absf(camera_local.x) > 0.0001 else 1.0
		d = Vector2(1.0 if side_x >= 0.0 else -1.0, 0.0)
	elif d.length() < 0.0001:
		d = Vector2(1.0, 0.0)
	d = d.normalized()
	var on_screen: bool = (
		in_front
		and projected.x >= safe_rect.position.x
		and projected.x <= safe_rect.position.x + safe_rect.size.x
		and projected.y >= safe_rect.position.y
		and projected.y <= safe_rect.position.y + safe_rect.size.y
	)
	if on_screen:
		return {"mode": "onscreen", "pos": projected, "dir": d}
	var safe_center: Vector2 = safe_rect.get_center()
	var half: Vector2 = safe_rect.size * 0.5
	var tx: float = INF
	var ty: float = INF
	if absf(d.x) > 0.00001:
		tx = half.x / absf(d.x)
	if absf(d.y) > 0.00001:
		ty = half.y / absf(d.y)
	var t: float = minf(tx, ty)
	if is_inf(t):
		t = 0.0
	var pos: Vector2 = safe_center + d * t
	pos.x = clampf(pos.x, safe_rect.position.x, safe_rect.position.x + safe_rect.size.x)
	pos.y = clampf(pos.y, safe_rect.position.y, safe_rect.position.y + safe_rect.size.y)
	return {"mode": "edge", "pos": pos, "dir": d}
