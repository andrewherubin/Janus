class_name TerrainHeight
extends RefCounted

## Deterministic analytic terrain elevation model for shared maps.
## Mirrors the Python validator in `game/src/content/loaders.py`; parity is
## enforced by `tests/parity/terrain_height_cases.json` and map_elevation_test.gd.

const DEFAULT_CELL_SIZE := 8.0
const DEFAULT_MAX_GRADE_DEGREES := 34.0
const DEFAULT_PAD_FALLOFF_FACTOR := 1.4
const DEFAULT_PAD_RADII := {
	"center": 38.0,
	"staging": 22.0,
	"objective": 14.0,
	"extraction": 12.0,
	"spawn": 4.5,
}
const DEFAULT_ROLLING := {
	"amplitude": 2.0,
	"scale_x": 0.0063,
	"scale_z": 0.0051,
	"diagonal_scale": 0.0042,
	"phase_x": 0.7,
	"phase_z": -0.4,
	"phase_diag": 1.9,
}
const DEFAULT_WATER_CARVE := {
	"pond_depth": 2.6,
	"pond_bank": 8.0,
	"creek_depth": 2.1,
	"creek_core_width": 2.6,
	"creek_falloff": 13.0,
}
const ROAD_CORE_MARGIN := 0.8
const ROAD_SHOULDER := 12.0

var has_elevation := false
var cell_size := DEFAULT_CELL_SIZE
var max_grade_degrees := DEFAULT_MAX_GRADE_DEGREES
var base_height := 0.0
var _rolling: Dictionary = {}
var _hills: Array = []
var _depressions: Array = []
var _roads: Array = []
var _pads: Array = []
var _pond: Dictionary = {}
var _creek: Array = []
var _water_carve: Dictionary = {}
var _layout_sites: Array = []
var _pond_floor := 0.0


func _init(layout: Dictionary = {}) -> void:
	_configure(layout)


static func smooth01(t: float) -> float:
	var c := clampf(t, 0.0, 1.0)
	return c * c * (3.0 - 2.0 * c)


static func point_2d(value: Variant, fallback: Vector2 = Vector2.ZERO) -> Vector2:
	if typeof(value) == TYPE_VECTOR2:
		return value
	if typeof(value) == TYPE_VECTOR3:
		var v: Vector3 = value
		return Vector2(v.x, v.z)
	if typeof(value) == TYPE_ARRAY or typeof(value) == TYPE_PACKED_FLOAT32_ARRAY:
		var arr: Array = value if typeof(value) == TYPE_ARRAY else Array(value)
		if arr.size() >= 2:
			return Vector2(float(arr[0]), float(arr[1]))
	return fallback


static func _segment_distance(px: float, pz: float, ax: float, az: float, bx: float, bz: float) -> Vector2:
	var abx := bx - ax
	var abz := bz - az
	var denom := abx * abx + abz * abz
	if denom <= 1.0e-12:
		return Vector2(sqrt((px - ax) * (px - ax) + (pz - az) * (pz - az)), 0.0)
	var t := ((px - ax) * abx + (pz - az) * abz) / denom
	t = clampf(t, 0.0, 1.0)
	var cx := ax + abx * t
	var cz := az + abz * t
	return Vector2(sqrt((px - cx) * (px - cx) + (pz - cz) * (pz - cz)), t)


func _configure(layout: Dictionary) -> void:
	_rolling = DEFAULT_ROLLING.duplicate(true)
	_water_carve = DEFAULT_WATER_CARVE.duplicate(true)
	has_elevation = false
	_hills.clear()
	_depressions.clear()
	_roads.clear()
	_pads.clear()
	_pond = {}
	_creek.clear()
	_layout_sites = []
	_pond_floor = 0.0
	var elevation: Variant = layout.get("elevation", {})
	if typeof(elevation) != TYPE_DICTIONARY or (elevation as Dictionary).is_empty():
		base_height = 0.0
		cell_size = DEFAULT_CELL_SIZE
		max_grade_degrees = DEFAULT_MAX_GRADE_DEGREES
		return
	var raw_layout_sites: Variant = layout.get("sites", [])
	if typeof(raw_layout_sites) == TYPE_ARRAY:
		_layout_sites = raw_layout_sites
	var elev: Dictionary = elevation
	has_elevation = true
	cell_size = float(elev.get("cell_size", DEFAULT_CELL_SIZE))
	max_grade_degrees = float(elev.get("max_grade_degrees", DEFAULT_MAX_GRADE_DEGREES))
	base_height = float(elev.get("base_height", 0.0))
	var rolling: Variant = elev.get("rolling", {})
	if typeof(rolling) == TYPE_DICTIONARY:
		for key in DEFAULT_ROLLING.keys():
			_rolling[key] = float((rolling as Dictionary).get(key, DEFAULT_ROLLING[key]))
	for raw in elev.get("hills", []):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var hill: Dictionary = raw
		var center := point_2d(hill.get("center", []))
		_hills.append({
			"id": str(hill.get("id", "")),
			"cx": center.x,
			"cz": center.y,
			"radius": float(hill.get("radius", 1.0)),
			"falloff": float(hill.get("falloff", 1.0)),
			"height": float(hill.get("height", 0.0)),
		})
	_hills.sort_custom(func(a, b): return str(a.get("id", "")) < str(b.get("id", "")))
	for raw in elev.get("depressions", []):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var depression: Dictionary = raw
		var center2 := point_2d(depression.get("center", []))
		var radii := point_2d(depression.get("radii", [1.0, 1.0]), Vector2.ONE)
		_depressions.append({
			"id": str(depression.get("id", "")),
			"cx": center2.x,
			"cz": center2.y,
			"rx": maxf(0.001, radii.x),
			"rz": maxf(0.001, radii.y),
			"depth": float(depression.get("depth", 0.0)),
			"falloff": float(depression.get("falloff", 1.0)),
		})
	_depressions.sort_custom(func(a, b): return str(a.get("id", "")) < str(b.get("id", "")))
	var pad_radii: Dictionary = DEFAULT_PAD_RADII.duplicate(true)
	var raw_pad_radii: Variant = elev.get("pad_radii", {})
	if typeof(raw_pad_radii) == TYPE_DICTIONARY:
		for key in DEFAULT_PAD_RADII.keys():
			pad_radii[key] = float((raw_pad_radii as Dictionary).get(key, DEFAULT_PAD_RADII[key]))
	var pad_falloff_factor := float(elev.get("pad_falloff_factor", DEFAULT_PAD_FALLOFF_FACTOR))
	var explicit_pads: Array = []
	for raw in elev.get("pads", []):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var pad: Dictionary = raw
		var center3 := point_2d(pad.get("center", []))
		var radius := float(pad.get("radius", 1.0))
		explicit_pads.append({
			"id": str(pad.get("id", "")),
			"cx": center3.x,
			"cz": center3.y,
			"radius": radius,
			"falloff": float(pad.get("falloff", radius * pad_falloff_factor)),
		})
	var water_carve: Variant = elev.get("water_carve", {})
	if typeof(water_carve) == TYPE_DICTIONARY:
		for key in DEFAULT_WATER_CARVE.keys():
			_water_carve[key] = float((water_carve as Dictionary).get(key, DEFAULT_WATER_CARVE[key]))
	var pond: Variant = layout.get("pond", {})
	if typeof(pond) == TYPE_DICTIONARY and not (pond as Dictionary).is_empty():
		var pc := point_2d((pond as Dictionary).get("center", []))
		var pr := point_2d((pond as Dictionary).get("radii", [1.0, 1.0]), Vector2.ONE)
		_pond = {"cx": pc.x, "cz": pc.y, "rx": pr.x, "rz": pr.y}
	var creek: Variant = layout.get("creek", [])
	if typeof(creek) == TYPE_ARRAY:
		for raw_point in creek:
			_creek.append(point_2d(raw_point))
	for raw_road in layout.get("roads", []):
		if typeof(raw_road) != TYPE_DICTIONARY:
			continue
		var road: Dictionary = raw_road
		var a := point_2d(road.get("a", road.get("from", [])))
		var b := point_2d(road.get("b", road.get("to", [])))
		_roads.append({
			"id": str(road.get("id", "")),
			"ax": a.x,
			"az": a.y,
			"bx": b.x,
			"bz": b.y,
			"width": float(road.get("width", 4.0)),
		})
	_roads.sort_custom(func(a, b): return str(a.get("id", "")) < str(b.get("id", "")))
	_prepare(pad_radii, pad_falloff_factor, explicit_pads)


func _prepare(pad_radii: Dictionary, pad_falloff_factor: float, explicit_pads: Array) -> void:
	if _pond.has("rx") and float(_pond.get("rx", 0.0)) > 0.0 and float(_pond.get("rz", 0.0)) > 0.0:
		_pond_floor = _raw_land(float(_pond["cx"]), float(_pond["cz"])) - float(_water_carve["pond_depth"])
	var pads: Array = []
	for pad in explicit_pads:
		pads.append((pad as Dictionary).duplicate(true))
	var sites: Array = _layout_sites.duplicate()
	sites.sort_custom(func(a, b): return str(a.get("id", "")) < str(b.get("id", "")))
	for raw_site in sites:
		var site: Dictionary = raw_site
		var site_id := str(site.get("id", ""))
		var center := point_2d(site.get("center", []))
		pads.append(_derived_pad("site:%s:center" % site_id, center, "center", pad_radii, pad_falloff_factor))
		var staging := point_2d(site.get("staging_center", center))
		pads.append(_derived_pad("site:%s:staging" % site_id, staging, "staging", pad_radii, pad_falloff_factor))
		var objectives: Array = site.get("objectives", [])
		for index in range(objectives.size()):
			pads.append(_derived_pad("site:%s:objective:%d" % [site_id, index], point_2d(objectives[index]), "objective", pad_radii, pad_falloff_factor))
		var extraction := point_2d(site.get("extraction", center))
		pads.append(_derived_pad("site:%s:extraction" % site_id, extraction, "extraction", pad_radii, pad_falloff_factor))
		var enemy_spawns: Array = site.get("enemy_spawns", [])
		for index in range(enemy_spawns.size()):
			pads.append(_derived_pad("site:%s:enemy:%d" % [site_id, index], point_2d(enemy_spawns[index]), "spawn", pad_radii, pad_falloff_factor))
		var reinforcements: Array = site.get("reinforcement_spawns", [])
		for index in range(reinforcements.size()):
			pads.append(_derived_pad("site:%s:reinforcement:%d" % [site_id, index], point_2d(reinforcements[index]), "spawn", pad_radii, pad_falloff_factor))
	pads.sort_custom(func(a, b): return str(a.get("id", "")) < str(b.get("id", "")))
	for pad in pads:
		var p: Dictionary = pad
		p["target"] = _raw_height(float(p["cx"]), float(p["cz"]))
	_pads = pads


func _derived_pad(pad_id: String, center: Vector2, kind: String, pad_radii: Dictionary, pad_falloff_factor: float) -> Dictionary:
	var radius := float(pad_radii.get(kind, 1.0))
	return {
		"id": pad_id,
		"cx": center.x,
		"cz": center.y,
		"radius": radius,
		"falloff": radius * pad_falloff_factor,
	}


func _raw_land(x: float, z: float) -> float:
	var amplitude := float(_rolling["amplitude"])
	var h := base_height
	h += amplitude * (
		sin(x * float(_rolling["scale_x"]) + float(_rolling["phase_x"]))
		* cos(z * float(_rolling["scale_z"]) + float(_rolling["phase_z"]))
		+ 0.45 * sin((x + z) * float(_rolling["diagonal_scale"]) + float(_rolling["phase_diag"]))
	)
	for raw_hill in _hills:
		var hill: Dictionary = raw_hill
		var dx := x - float(hill["cx"])
		var dz := z - float(hill["cz"])
		var dist := sqrt(dx * dx + dz * dz)
		var limit := float(hill["radius"]) + float(hill["falloff"])
		var falloff := float(hill["falloff"])
		if dist < limit and falloff > 0.0:
			var s := (limit - dist) / falloff
			h += float(hill["height"]) * smooth01(s)
	for raw_depression in _depressions:
		var depression: Dictionary = raw_depression
		var ex := (x - float(depression["cx"])) / float(depression["rx"])
		var ez := (z - float(depression["cz"])) / float(depression["rz"])
		var e := sqrt(ex * ex + ez * ez)
		var avg_r := maxf(1.0, (float(depression["rx"]) + float(depression["rz"])) * 0.5)
		var band := float(depression["falloff"]) / avg_r
		if band > 0.0 and e < 1.0 + band:
			var s2 := (1.0 + band - e) / band
			h -= float(depression["depth"]) * smooth01(s2)
	return h


func _pond_weight(x: float, z: float) -> float:
	if _pond.is_empty():
		return 0.0
	var rx := float(_pond.get("rx", 0.0))
	var rz := float(_pond.get("rz", 0.0))
	if rx <= 0.0 or rz <= 0.0:
		return 0.0
	var ex := (x - float(_pond["cx"])) / rx
	var ez := (z - float(_pond["cz"])) / rz
	var e := sqrt(ex * ex + ez * ez)
	var band := float(_water_carve["pond_bank"]) / maxf(1.0, minf(rx, rz))
	if band <= 0.0 or e >= 1.0 + band:
		return 0.0
	return smooth01((1.0 + band - e) / band)


func _creek_weight(x: float, z: float) -> float:
	if _creek.size() < 2:
		return 0.0
	var core := float(_water_carve["creek_core_width"])
	var falloff := float(_water_carve["creek_falloff"])
	var limit := core + falloff
	var best := 0.0
	for i in range(_creek.size() - 1):
		var a: Vector2 = _creek[i]
		var b: Vector2 = _creek[i + 1]
		var info := _segment_distance(x, z, a.x, a.y, b.x, b.y)
		if info.x < limit and falloff > 0.0:
			var w := smooth01((limit - info.x) / falloff)
			if w > best:
				best = w
	return best


func _raw_height(x: float, z: float) -> float:
	if not has_elevation:
		return 0.0
	var h := _raw_land(x, z)
	var pond_w := _pond_weight(x, z)
	if pond_w > 0.0:
		h = h * (1.0 - pond_w) + _pond_floor * pond_w
	var creek_w := _creek_weight(x, z)
	if creek_w > 0.0:
		h -= float(_water_carve["creek_depth"]) * creek_w
	return h


func _apply_roads(x: float, z: float, h_in: float) -> float:
	var h := h_in
	for raw_road in _roads:
		var road: Dictionary = raw_road
		var info := _segment_distance(x, z, float(road["ax"]), float(road["az"]), float(road["bx"]), float(road["bz"]))
		var core := float(road["width"]) * 0.5 + ROAD_CORE_MARGIN
		var limit := core + ROAD_SHOULDER
		if info.x >= limit:
			continue
		var t := info.y
		var center_x := float(road["ax"]) + (float(road["bx"]) - float(road["ax"])) * t
		var center_z := float(road["az"]) + (float(road["bz"]) - float(road["az"])) * t
		var road_y := _raw_height(center_x, center_z)
		var weight := 1.0
		if info.x > core:
			weight = smooth01((limit - info.x) / ROAD_SHOULDER)
		h = h * (1.0 - weight) + road_y * weight
	return h


func _apply_pads(x: float, z: float, h_in: float) -> float:
	var h := h_in
	for raw_pad in _pads:
		var pad: Dictionary = raw_pad
		var dx := x - float(pad["cx"])
		var dz := z - float(pad["cz"])
		var dist := sqrt(dx * dx + dz * dz)
		var radius := float(pad["radius"])
		var falloff := float(pad["falloff"])
		var limit := radius + falloff
		if dist >= limit:
			continue
		var weight := 1.0
		if dist > radius:
			if falloff <= 0.0:
				weight = 0.0
			else:
				weight = smooth01((limit - dist) / falloff)
		h = h * (1.0 - weight) + float(pad["target"]) * weight
	return h


func height_at(x: float, z: float) -> float:
	if not has_elevation:
		return 0.0
	var h := _raw_height(x, z)
	h = _apply_roads(x, z, h)
	h = _apply_pads(x, z, h)
	return h


func slope_degrees_at(x: float, z: float, sample: float = 1.5) -> float:
	if sample <= 0.0:
		sample = 1.5
	var dx := (height_at(x + sample, z) - height_at(x - sample, z)) / (2.0 * sample)
	var dz := (height_at(x, z + sample) - height_at(x, z - sample)) / (2.0 * sample)
	return rad_to_deg(atan(sqrt(dx * dx + dz * dz)))


func pad_flat_coverage(x: float, z: float) -> bool:
	for raw_pad in _pads:
		var pad: Dictionary = raw_pad
		var dx := x - float(pad["cx"])
		var dz := z - float(pad["cz"])
		if sqrt(dx * dx + dz * dz) <= float(pad["radius"]) + 1.0e-6:
			return true
	return false


func pond_water_level() -> float:
	if not has_elevation or _pond.is_empty():
		return 0.0
	return _pond_floor + float(_water_carve["pond_depth"]) * 0.54


func creek_depth() -> float:
	if not has_elevation:
		return 0.0
	return float(_water_carve["creek_depth"])
