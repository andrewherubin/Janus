class_name WW1KitColliders
extends RefCounted

## Deterministic runtime collision/support proxies derived from the committed
## trench-kit manifest colliders + pocket_kit.json instance transforms.
## Wire belts stay owned by the mission wire-gap proxy and ladders by traversal
## anchors. Trench revetment panels lean against wall faces whose steep terrain
## (46 deg/slope + capsule rules) already blocks movement, so their thick
## leaning collider boxes are skipped to keep fire steps/duckboards walkable.
## Low walkable pieces (duckboards, firestep boards, low sandbags) act as
## step-up support surfaces; tall kit pieces (parapets, crates, barrels, ruin
## walls, trees, dugouts) block the player capsule.

const CELL_SIZE := 4.0
const BROAD_MARGIN := 0.75
const SKIP_MODULES := {
	"wire_picket_screw": true,
	"wire_belt_straight_4m": true,
	"wire_belt_concertina_4m": true,
	"wire_belt_broken_4m": true,
	"trench_ladder_2p4m": true,
}

var _colliders: Array = []
var _cells: Dictionary = {}
var collider_count: int = 0
var skipped_instances: int = 0
var max_top: float = -1.0e18


func load_from_data(kit_layout: Dictionary, kit_manifest: Dictionary) -> int:
	_colliders.clear()
	_cells.clear()
	collider_count = 0
	skipped_instances = 0
	max_top = -1.0e18
	var modules: Dictionary = {}
	for mod_v in (kit_manifest.get("modules", []) as Array):
		var mod: Dictionary = mod_v as Dictionary
		modules[str(mod.get("id", ""))] = mod
	for inst_v in (kit_layout.get("instances", []) as Array):
		var inst: Dictionary = inst_v as Dictionary
		var mid: String = str(inst.get("m", ""))
		if SKIP_MODULES.has(mid) or mid.begins_with("revet_"):
			skipped_instances += 1
			continue
		if not modules.has(mid):
			continue
		var mod: Dictionary = modules[mid] as Dictionary
		var prims: Array = mod.get("colliders", []) as Array
		if prims.is_empty():
			continue
		var b_arr: Array = inst.get("b", []) as Array
		var p_arr: Array = inst.get("p", []) as Array
		if b_arr.size() != 9 or p_arr.size() != 3:
			continue
		var basis: Basis = Basis(
			Vector3(float(b_arr[0]), float(b_arr[1]), float(b_arr[2])),
			Vector3(float(b_arr[3]), float(b_arr[4]), float(b_arr[5])),
			Vector3(float(b_arr[6]), float(b_arr[7]), float(b_arr[8]))
		)
		var scale: float = basis.x.length()
		if scale <= 0.0001 or not is_finite(scale):
			continue
		var origin: Vector3 = Vector3(float(p_arr[0]), float(p_arr[1]), float(p_arr[2]))
		var inv_basis: Basis = basis.inverse()
		for prim_v in prims:
			var prim: Dictionary = prim_v as Dictionary
			var shape: String = str(prim.get("shape", "box"))
			var c_arr: Array = prim.get("center", [0.0, 0.0, 0.0]) as Array
			var center: Vector3 = Vector3(float(c_arr[0]), float(c_arr[1]), float(c_arr[2]))
			var half := Vector3.ZERO
			var radius: float = 0.0
			var half_h: float = 0.0
			if shape == "cylinder":
				radius = float(prim.get("radius", 0.25))
				half_h = float(prim.get("height", 0.5)) * 0.5
				half = Vector3(radius, half_h, radius)
			else:
				var s_arr: Array = prim.get("size", [1.0, 1.0, 1.0]) as Array
				half = Vector3(float(s_arr[0]), float(s_arr[1]), float(s_arr[2])) * 0.5
			var top: float = -1.0e18
			var bottom: float = 1.0e18
			var top_mid: float = (basis * (center + Vector3(0.0, half.y, 0.0)) + origin).y
			var min_x: float = 1.0e18
			var max_x: float = -1.0e18
			var min_z: float = 1.0e18
			var max_z: float = -1.0e18
			for sx in [-1.0, 1.0]:
				for sy in [-1.0, 1.0]:
					for sz in [-1.0, 1.0]:
						var corner: Vector3 = center + Vector3(half.x * float(sx), half.y * float(sy), half.z * float(sz))
						var world: Vector3 = basis * corner + origin
						top = maxf(top, world.y)
						bottom = minf(bottom, world.y)
						min_x = minf(min_x, world.x)
						max_x = maxf(max_x, world.x)
						min_z = minf(min_z, world.z)
						max_z = maxf(max_z, world.z)
			if top < bottom:
				continue
			if top > max_top:
				max_top = top
			var entry: Dictionary = {
				"module": mid,
				"shape": shape,
				"origin": origin,
				"inv": inv_basis,
				"scale": scale,
				"center": center,
				"half": half,
				"radius": radius,
				"half_h": half_h,
				"top": top,
				"top_mid": top_mid,
				"bottom": bottom,
				"aabb_min": Vector2(min_x, min_z),
				"aabb_max": Vector2(max_x, max_z),
			}
			var idx: int = _colliders.size()
			_colliders.append(entry)
			_index_entry(idx, min_x, max_x, min_z, max_z)
			collider_count += 1
	return collider_count


func _index_entry(idx: int, min_x: float, max_x: float, min_z: float, max_z: float) -> void:
	var cx0: int = int(floor((min_x - BROAD_MARGIN) / CELL_SIZE))
	var cx1: int = int(floor((max_x + BROAD_MARGIN) / CELL_SIZE))
	var cz0: int = int(floor((min_z - BROAD_MARGIN) / CELL_SIZE))
	var cz1: int = int(floor((max_z + BROAD_MARGIN) / CELL_SIZE))
	for cx in range(cx0, cx1 + 1):
		for cz in range(cz0, cz1 + 1):
			var key := Vector2i(cx, cz)
			if not _cells.has(key):
				_cells[key] = []
			(_cells[key] as Array).append(idx)


func _candidate_indices(x: float, z: float) -> Array:
	var key := Vector2i(int(floor(x / CELL_SIZE)), int(floor(z / CELL_SIZE)))
	if _cells.has(key):
		return _cells[key] as Array
	return []


static func _local_point(col: Dictionary, world: Vector3) -> Vector3:
	var origin: Vector3 = col["origin"] as Vector3
	var inv: Basis = col["inv"] as Basis
	return inv * (world - origin)


static func _point_within(col: Dictionary, world: Vector3, radius: float) -> bool:
	var local: Vector3 = _local_point(col, world)
	var center: Vector3 = col["center"] as Vector3
	var scale: float = float(col["scale"])
	var r_local: float = radius / maxf(scale, 0.0001)
	var shape: String = str(col["shape"])
	if shape == "cylinder":
		var rad: float = float(col["radius"])
		var dxz: float = Vector2(local.x - center.x, local.z - center.z).length() - rad
		var dy: float = absf(local.y - center.y) - float(col["half_h"])
		var dx: float = maxf(dxz, 0.0)
		var dy0: float = maxf(dy, 0.0)
		return dx * dx + dy0 * dy0 <= r_local * r_local
	var half: Vector3 = col["half"] as Vector3
	var clamped: Vector3 = Vector3(
		clampf(local.x, center.x - half.x, center.x + half.x),
		clampf(local.y, center.y - half.y, center.y + half.y),
		clampf(local.z, center.z - half.z, center.z + half.z)
	)
	return local.distance_to(clamped) <= r_local


static func _vertical_top_at(col: Dictionary, x: float, z: float) -> float:
	## Exact height of the collider's top surface along the world vertical line
	## crossing (x, z), or -1e18 when the line misses the collider footprint.
	var origin: Vector3 = col["origin"] as Vector3
	var inv: Basis = col["inv"] as Basis
	var a: Vector3 = inv * (Vector3(x, 0.0, z) - origin)
	var b: Vector3 = inv * Vector3(0.0, 1.0, 0.0)
	var center: Vector3 = col["center"] as Vector3
	var half: Vector3 = col["half"] as Vector3
	var ymin: float = -1.0e18
	var ymax: float = 1.0e18
	for axis in range(3):
		var a_i: float = a.x if axis == 0 else (a.y if axis == 1 else a.z)
		var b_i: float = b.x if axis == 0 else (b.y if axis == 1 else b.z)
		var c_i: float = center.x if axis == 0 else (center.y if axis == 1 else center.z)
		var h_i: float = half.x if axis == 0 else (half.y if axis == 1 else half.z)
		var lo: float = c_i - h_i
		var hi: float = c_i + h_i
		if absf(b_i) < 1.0e-9:
			if a_i < lo - 1.0e-5 or a_i > hi + 1.0e-5:
				return -1.0e18
			continue
		var t1: float = (lo - a_i) / b_i
		var t2: float = (hi - a_i) / b_i
		if t1 > t2:
			var tmp: float = t1
			t1 = t2
			t2 = tmp
		ymin = maxf(ymin, t1)
		ymax = minf(ymax, t2)
		if ymin > ymax + 1.0e-6:
			return -1.0e18
	return ymax


static func _footprint_contains(col: Dictionary, x: float, z: float, radius: float, top_y: float) -> bool:
	var local: Vector3 = _local_point(col, Vector3(x, top_y, z))
	var center: Vector3 = col["center"] as Vector3
	var scale: float = float(col["scale"])
	var r_local: float = radius / maxf(scale, 0.0001)
	if str(col["shape"]) == "cylinder":
		return Vector2(local.x - center.x, local.z - center.z).length() <= float(col["radius"]) + r_local
	var half: Vector3 = col["half"] as Vector3
	var dx: float = maxf(absf(local.x - center.x) - half.x, 0.0)
	var dz: float = maxf(absf(local.z - center.z) - half.z, 0.0)
	return dx * dx + dz * dz <= r_local * r_local


func support_height(x: float, z: float, max_top: float, radius: float = 0.22) -> float:
	var best: float = -1.0e18
	for idx_v in _candidate_indices(x, z):
		var col: Dictionary = _colliders[int(idx_v)] as Dictionary
		var top: float = _vertical_top_at(col, x, z)
		if top < -1.0e17 or top > max_top + 1.0e-4:
			continue
		if top <= best:
			continue
		if not _footprint_contains(col, x, z, radius, top):
			continue
		best = top
	return best


func overlaps_capsule(
	x: float,
	z: float,
	base_y: float,
	height: float,
	radius: float = 0.4,
	ignore_top_below: float = -1.0e18
) -> bool:
	var top_y: float = base_y + maxf(height, 0.1)
	var candidates: Array = _candidate_indices(x, z)
	if candidates.is_empty():
		return false
	var samples: int = 5
	for idx_v in candidates:
		var col: Dictionary = _colliders[int(idx_v)] as Dictionary
		var col_top: float = float(col["top"])
		if col_top <= base_y + 0.001:
			continue
		if float(col["top_mid"]) <= ignore_top_below and col_top <= ignore_top_below + 0.12:
			continue
		if float(col["bottom"]) >= top_y:
			continue
		for k in range(samples):
			var t: float = float(k) / float(samples - 1)
			var p: Vector3 = Vector3(x, lerpf(base_y, top_y, t), z)
			if _point_within(col, p, radius):
				return true
	return false


func counts() -> Dictionary:
	return {"colliders": collider_count, "skipped_instances": skipped_instances}


static func _segment_local_aabb_t(
	from_local: Vector3, to_local: Vector3, center: Vector3, half: Vector3
) -> float:
	var seg: Vector3 = to_local - from_local
	var tmin: float = 0.0
	var tmax: float = 1.0
	for axis in range(3):
		var o: float = from_local[axis] - center[axis]
		var d: float = seg[axis]
		var h: float = half[axis]
		if absf(d) < 1.0e-9:
			if o < -h or o > h:
				return -1.0
			continue
		var t1: float = (-h - o) / d
		var t2: float = (h - o) / d
		if t1 > t2:
			var tmp: float = t1
			t1 = t2
			t2 = tmp
		if t1 > tmin:
			tmin = t1
		if t2 < tmax:
			tmax = t2
		if tmin > tmax:
			return -1.0
	if tmax < 0.0 or tmin > 1.0:
		return -1.0
	return clampf(tmin, 0.0, 1.0)


## First kit-collider hit along the world-space segment from -> to as a
## fraction [0,1], or -1.0 when clear. Box/cylinder proxies are inflated by
## radius (bullet radius) and evaluated in each collider's local space.
func segment_blocked_t(from: Vector3, to: Vector3, radius: float = 0.015) -> float:
	if _colliders.is_empty():
		return -1.0
	if minf(from.y, to.y) > max_top + radius:
		return -1.0
	var max_y_seg: float = maxf(from.y, to.y)
	var min_y_seg: float = minf(from.y, to.y)
	var min_x: float = minf(from.x, to.x) - radius
	var max_x: float = maxf(from.x, to.x) + radius
	var min_z: float = minf(from.z, to.z) - radius
	var max_z: float = maxf(from.z, to.z) + radius
	var cx0: int = int(floor(min_x / CELL_SIZE))
	var cx1: int = int(floor(max_x / CELL_SIZE))
	var cz0: int = int(floor(min_z / CELL_SIZE))
	var cz1: int = int(floor(max_z / CELL_SIZE))
	if (cx1 - cx0 + 1) * (cz1 - cz0 + 1) > 4096:
		return -1.0
	var seen: Dictionary = {}
	var best: float = -1.0
	for cx in range(cx0, cx1 + 1):
		for cz in range(cz0, cz1 + 1):
			var key := Vector2i(cx, cz)
			if not _cells.has(key):
				continue
			for idx_v in (_cells[key] as Array):
				var idx: int = int(idx_v)
				if seen.has(idx):
					continue
				seen[idx] = true
				var col: Dictionary = _colliders[idx] as Dictionary
				if max_y_seg < float(col["bottom"]) - radius or min_y_seg > float(col["top"]) + radius:
					continue
				var origin: Vector3 = col["origin"] as Vector3
				var inv: Basis = col["inv"] as Basis
				var scale_f: float = maxf(float(col["scale"]), 0.0001)
				var r_local: float = radius / scale_f
				var a_local: Vector3 = inv * (from - origin)
				var b_local: Vector3 = inv * (to - origin)
				var center: Vector3 = col["center"] as Vector3
				var half: Vector3 = col["half"] as Vector3
				var inflate := Vector3(r_local, r_local, r_local)
				var t: float = _segment_local_aabb_t(a_local, b_local, center, half + inflate)
				if t < 0.0:
					continue
				if best < 0.0 or t < best:
					best = t
	return best
