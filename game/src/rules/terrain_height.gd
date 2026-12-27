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
const GRID_CELL := 32.0

var has_elevation := false
var half_extent := 1024.0
var cell_size := DEFAULT_CELL_SIZE
var max_grade_degrees := DEFAULT_MAX_GRADE_DEGREES
var base_height := 0.0
var _mesh_steps := 0
var _mesh_grid := PackedFloat64Array()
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
var _road_grid: Dictionary = {}
var _pad_grid: Dictionary = {}

var _roll_amp := 2.0
var _roll_sx := 0.0063
var _roll_sz := 0.0051
var _roll_diag := 0.0042
var _roll_px := 0.7
var _roll_pz := -0.4
var _roll_pd := 1.9

var _h_cx := PackedFloat64Array()
var _h_cz := PackedFloat64Array()
var _h_limit := PackedFloat64Array()
var _h_limit2 := PackedFloat64Array()
var _h_falloff := PackedFloat64Array()
var _h_height := PackedFloat64Array()

var _d_cx := PackedFloat64Array()
var _d_cz := PackedFloat64Array()
var _d_inv_rx := PackedFloat64Array()
var _d_inv_rz := PackedFloat64Array()
var _d_band := PackedFloat64Array()
var _d_depth := PackedFloat64Array()

var _r_ax := PackedFloat64Array()
var _r_az := PackedFloat64Array()
var _r_bx := PackedFloat64Array()
var _r_bz := PackedFloat64Array()
var _r_core := PackedFloat64Array()
var _r_limit := PackedFloat64Array()

var _p_cx := PackedFloat64Array()
var _p_cz := PackedFloat64Array()
var _p_radius := PackedFloat64Array()
var _p_falloff := PackedFloat64Array()
var _p_limit := PackedFloat64Array()
var _p_limit2 := PackedFloat64Array()
var _p_target := PackedFloat64Array()

var _pond_cx := 0.0
var _pond_cz := 0.0
var _pond_rx := 0.0
var _pond_rz := 0.0
var _pond_band := 0.0
var _pond_active := false

var _creek_count := 0
var _c_ax := PackedFloat64Array()
var _c_az := PackedFloat64Array()
var _c_bx := PackedFloat64Array()
var _c_bz := PackedFloat64Array()
var _c_minx := PackedFloat64Array()
var _c_maxx := PackedFloat64Array()
var _c_minz := PackedFloat64Array()
var _c_maxz := PackedFloat64Array()
var _creek_limit := 0.0
var _creek_falloff := 0.0
var _creek_depth := 0.0
var _creek_active := false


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
	_road_grid.clear()
	_pad_grid.clear()
	_pond_active = false
	_creek_active = false
	_creek_count = 0
	_mesh_steps = 0
	_mesh_grid = PackedFloat64Array()
	half_extent = float(layout.get("half_extent", 1024.0))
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
	_roll_amp = float(_rolling["amplitude"])
	_roll_sx = float(_rolling["scale_x"])
	_roll_sz = float(_rolling["scale_z"])
	_roll_diag = float(_rolling["diagonal_scale"])
	_roll_px = float(_rolling["phase_x"])
	_roll_pz = float(_rolling["phase_z"])
	_roll_pd = float(_rolling["phase_diag"])
	_h_cx = PackedFloat64Array()
	_h_cz = PackedFloat64Array()
	_h_limit = PackedFloat64Array()
	_h_limit2 = PackedFloat64Array()
	_h_falloff = PackedFloat64Array()
	_h_height = PackedFloat64Array()
	for raw in elev.get("hills", []):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var hill: Dictionary = raw
		var center := point_2d(hill.get("center", []))
		var radius := float(hill.get("radius", 1.0))
		var falloff := float(hill.get("falloff", 1.0))
		var height := float(hill.get("height", 0.0))
		_hills.append({
			"id": str(hill.get("id", "")),
			"cx": center.x,
			"cz": center.y,
			"radius": radius,
			"falloff": falloff,
			"height": height,
		})
	_hills.sort_custom(func(a, b): return str(a.get("id", "")) < str(b.get("id", "")))
	for raw_hill in _hills:
		var h: Dictionary = raw_hill
		if float(h["falloff"]) <= 0.0:
			continue
		var lim := float(h["radius"]) + float(h["falloff"])
		_h_cx.append(float(h["cx"]))
		_h_cz.append(float(h["cz"]))
		_h_limit.append(lim)
		_h_limit2.append(lim * lim)
		_h_falloff.append(float(h["falloff"]))
		_h_height.append(float(h["height"]))
	_d_cx = PackedFloat64Array()
	_d_cz = PackedFloat64Array()
	_d_inv_rx = PackedFloat64Array()
	_d_inv_rz = PackedFloat64Array()
	_d_band = PackedFloat64Array()
	_d_depth = PackedFloat64Array()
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
	for raw_dep in _depressions:
		var d: Dictionary = raw_dep
		var avg_r := maxf(1.0, (float(d["rx"]) + float(d["rz"])) * 0.5)
		var band := float(d["falloff"]) / avg_r
		if band <= 0.0:
			continue
		_d_cx.append(float(d["cx"]))
		_d_cz.append(float(d["cz"]))
		_d_inv_rx.append(1.0 / float(d["rx"]))
		_d_inv_rz.append(1.0 / float(d["rz"]))
		_d_band.append(band)
		_d_depth.append(float(d["depth"]))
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
	_pond_active = false
	if typeof(pond) == TYPE_DICTIONARY and not (pond as Dictionary).is_empty():
		var pc := point_2d((pond as Dictionary).get("center", []))
		var pr := point_2d((pond as Dictionary).get("radii", [1.0, 1.0]), Vector2.ONE)
		_pond = {"cx": pc.x, "cz": pc.y, "rx": pr.x, "rz": pr.y}
		_pond_cx = pc.x
		_pond_cz = pc.y
		_pond_rx = pr.x
		_pond_rz = pr.y
		_pond_band = float(_water_carve["pond_bank"]) / maxf(1.0, minf(pr.x, pr.y))
		_pond_active = pr.x > 0.0 and pr.y > 0.0 and _pond_band > 0.0
	var creek: Variant = layout.get("creek", [])
	_c_ax = PackedFloat64Array()
	_c_az = PackedFloat64Array()
	_c_bx = PackedFloat64Array()
	_c_bz = PackedFloat64Array()
	_c_minx = PackedFloat64Array()
	_c_maxx = PackedFloat64Array()
	_c_minz = PackedFloat64Array()
	_c_maxz = PackedFloat64Array()
	_creek_count = 0
	if typeof(creek) == TYPE_ARRAY:
		for raw_point in creek:
			_creek.append(point_2d(raw_point))
	_creek_depth = float(_water_carve["creek_depth"])
	_creek_limit = float(_water_carve["creek_core_width"]) + float(_water_carve["creek_falloff"])
	_creek_falloff = float(_water_carve["creek_falloff"])
	_creek_active = _creek.size() >= 2 and _creek_falloff > 0.0
	if _creek_active:
		_creek_count = _creek.size() - 1
		for i in range(_creek_count):
			var a: Vector2 = _creek[i]
			var b: Vector2 = _creek[i + 1]
			_c_ax.append(a.x)
			_c_az.append(a.y)
			_c_bx.append(b.x)
			_c_bz.append(b.y)
			_c_minx.append(minf(a.x, b.x) - _creek_limit)
			_c_maxx.append(maxf(a.x, b.x) + _creek_limit)
			_c_minz.append(minf(a.y, b.y) - _creek_limit)
			_c_maxz.append(maxf(a.y, b.y) + _creek_limit)
	_r_ax = PackedFloat64Array()
	_r_az = PackedFloat64Array()
	_r_bx = PackedFloat64Array()
	_r_bz = PackedFloat64Array()
	_r_core = PackedFloat64Array()
	_r_limit = PackedFloat64Array()
	for raw_road in layout.get("roads", []):
		if typeof(raw_road) != TYPE_DICTIONARY:
			continue
		var road: Dictionary = raw_road
		var a2 := point_2d(road.get("a", road.get("from", [])))
		var b2 := point_2d(road.get("b", road.get("to", [])))
		_roads.append({
			"id": str(road.get("id", "")),
			"ax": a2.x,
			"az": a2.y,
			"bx": b2.x,
			"bz": b2.y,
			"width": float(road.get("width", 4.0)),
		})
	_roads.sort_custom(func(a, b): return str(a.get("id", "")) < str(b.get("id", "")))
	for raw_road2 in _roads:
		var r: Dictionary = raw_road2
		var core := float(r["width"]) * 0.5 + ROAD_CORE_MARGIN
		_r_ax.append(float(r["ax"]))
		_r_az.append(float(r["az"]))
		_r_bx.append(float(r["bx"]))
		_r_bz.append(float(r["bz"]))
		_r_core.append(core)
		_r_limit.append(core + ROAD_SHOULDER)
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
	_p_cx = PackedFloat64Array()
	_p_cz = PackedFloat64Array()
	_p_radius = PackedFloat64Array()
	_p_falloff = PackedFloat64Array()
	_p_limit = PackedFloat64Array()
	_p_limit2 = PackedFloat64Array()
	_p_target = PackedFloat64Array()
	for raw_pad in _pads:
		var pd: Dictionary = raw_pad
		var lim2 := float(pd["radius"]) + float(pd["falloff"])
		_p_cx.append(float(pd["cx"]))
		_p_cz.append(float(pd["cz"]))
		_p_radius.append(float(pd["radius"]))
		_p_falloff.append(float(pd["falloff"]))
		_p_limit.append(lim2)
		_p_limit2.append(lim2 * lim2)
		_p_target.append(float(pd["target"]))
	_build_grids()
	_build_mesh_grid()


func _build_mesh_grid() -> void:
	_mesh_steps = maxi(4, int(round(half_extent * 2.0 / maxf(0.001, cell_size))))
	_mesh_grid = PackedFloat64Array()
	_mesh_grid.resize((_mesh_steps + 1) * (_mesh_steps + 1))
	for iz in range(_mesh_steps + 1):
		var z := -half_extent + float(iz) * cell_size
		for ix in range(_mesh_steps + 1):
			var x := -half_extent + float(ix) * cell_size
			_mesh_grid[iz * (_mesh_steps + 1) + ix] = _analytic_height(x, z)


func _build_grids() -> void:
	_road_grid.clear()
	_pad_grid.clear()
	for i in range(_r_ax.size()):
		var limit := _r_limit[i]
		var min_x := minf(_r_ax[i], _r_bx[i]) - limit
		var max_x := maxf(_r_ax[i], _r_bx[i]) + limit
		var min_z := minf(_r_az[i], _r_bz[i]) - limit
		var max_z := maxf(_r_az[i], _r_bz[i]) + limit
		for cx in range(int(floor(min_x / GRID_CELL)), int(floor(max_x / GRID_CELL)) + 1):
			for cz in range(int(floor(min_z / GRID_CELL)), int(floor(max_z / GRID_CELL)) + 1):
				var key := Vector2i(cx, cz)
				if not _road_grid.has(key):
					_road_grid[key] = []
				(_road_grid[key] as Array).append(i)
	for key in _road_grid.keys():
		_road_grid[key] = PackedInt32Array(_road_grid[key])
	for i in range(_p_cx.size()):
		var limit2 := _p_limit[i]
		for cx in range(int(floor((_p_cx[i] - limit2) / GRID_CELL)), int(floor((_p_cx[i] + limit2) / GRID_CELL)) + 1):
			for cz in range(int(floor((_p_cz[i] - limit2) / GRID_CELL)), int(floor((_p_cz[i] + limit2) / GRID_CELL)) + 1):
				var key2 := Vector2i(cx, cz)
				if not _pad_grid.has(key2):
					_pad_grid[key2] = []
				(_pad_grid[key2] as Array).append(i)
	for key2 in _pad_grid.keys():
		_pad_grid[key2] = PackedInt32Array(_pad_grid[key2])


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
	var h := base_height
	h += _roll_amp * (
		sin(x * _roll_sx + _roll_px) * cos(z * _roll_sz + _roll_pz)
		+ 0.45 * sin((x + z) * _roll_diag + _roll_pd)
	)
	for i in range(_h_cx.size()):
		var dx := x - _h_cx[i]
		var dz := z - _h_cz[i]
		var dist_sq := dx * dx + dz * dz
		if dist_sq < _h_limit2[i]:
			var s := (_h_limit[i] - sqrt(dist_sq)) / _h_falloff[i]
			h += _h_height[i] * smooth01(s)
	for i in range(_d_cx.size()):
		var ex := (x - _d_cx[i]) * _d_inv_rx[i]
		var ez := (z - _d_cz[i]) * _d_inv_rz[i]
		var band := _d_band[i]
		var limit_e := 1.0 + band
		var e_sq := ex * ex + ez * ez
		if e_sq < limit_e * limit_e:
			var s2 := (limit_e - sqrt(e_sq)) / band
			h -= _d_depth[i] * smooth01(s2)
	return h


func _pond_weight(x: float, z: float) -> float:
	if not _pond_active:
		return 0.0
	var ex := (x - _pond_cx) / _pond_rx
	var ez := (z - _pond_cz) / _pond_rz
	var limit_e := 1.0 + _pond_band
	var e_sq := ex * ex + ez * ez
	if e_sq >= limit_e * limit_e:
		return 0.0
	return smooth01((limit_e - sqrt(e_sq)) / _pond_band)


func _creek_weight(x: float, z: float) -> float:
	if not _creek_active:
		return 0.0
	var best := 0.0
	for i in range(_creek_count):
		if x < _c_minx[i] or x > _c_maxx[i] or z < _c_minz[i] or z > _c_maxz[i]:
			continue
		var info := _segment_distance(x, z, _c_ax[i], _c_az[i], _c_bx[i], _c_bz[i])
		if info.x < _creek_limit:
			var w := smooth01((_creek_limit - info.x) / _creek_falloff)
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
		h -= _creek_depth * creek_w
	return h


func _apply_roads(x: float, z: float, h_in: float) -> float:
	var h := h_in
	var candidates: Variant = _road_grid.get(Vector2i(int(floor(x / GRID_CELL)), int(floor(z / GRID_CELL))), null)
	if candidates == null:
		return h
	for raw_index in candidates:
		var i := int(raw_index)
		var info := _segment_distance(x, z, _r_ax[i], _r_az[i], _r_bx[i], _r_bz[i])
		if info.x >= _r_limit[i]:
			continue
		var t := info.y
		var center_x := _r_ax[i] + (_r_bx[i] - _r_ax[i]) * t
		var center_z := _r_az[i] + (_r_bz[i] - _r_az[i]) * t
		var road_y := _raw_height(center_x, center_z)
		var weight := 1.0
		if info.x > _r_core[i]:
			weight = smooth01((_r_limit[i] - info.x) / ROAD_SHOULDER)
		h = h * (1.0 - weight) + road_y * weight
	return h


func _apply_pads(x: float, z: float, h_in: float) -> float:
	var h := h_in
	var candidates: Variant = _pad_grid.get(Vector2i(int(floor(x / GRID_CELL)), int(floor(z / GRID_CELL))), null)
	if candidates == null:
		return h
	for raw_index in candidates:
		var i := int(raw_index)
		var dx := x - _p_cx[i]
		var dz := z - _p_cz[i]
		var dist_sq := dx * dx + dz * dz
		if dist_sq >= _p_limit2[i]:
			continue
		var dist := sqrt(dist_sq)
		var weight := 1.0
		if dist > _p_radius[i]:
			if _p_falloff[i] <= 0.0:
				weight = 0.0
			else:
				weight = smooth01((_p_limit[i] - dist) / _p_falloff[i])
		h = h * (1.0 - weight) + _p_target[i] * weight
	return h


func _water_protect_weight(x: float, z: float) -> float:
	var protect := 0.0
	if _pond_active:
		var ex := (x - _pond_cx) / _pond_rx
		var ez := (z - _pond_cz) / _pond_rz
		var e := sqrt(ex * ex + ez * ez)
		var start := 1.0 + _pond_band
		var end := start + 0.35
		if e <= start:
			protect = 1.0
		elif e < end:
			protect = smooth01((end - e) / 0.35)
	if protect < 1.0:
		var creek_w := _creek_weight(x, z)
		if creek_w > 0.0:
			protect = maxf(protect, minf(1.0, creek_w * 1.4))
	return protect


func _analytic_height(x: float, z: float) -> float:
	if not has_elevation:
		return 0.0
	var h_raw := _raw_height(x, z)
	var h := _apply_roads(x, z, h_raw)
	h = _apply_pads(x, z, h)
	var protect := _water_protect_weight(x, z)
	if protect > 0.0:
		h = h * (1.0 - protect) + h_raw * protect
	return h


func _mesh_height(x: float, z: float) -> float:
	var steps := _mesh_steps
	var fx := (x + half_extent) / cell_size
	var fz := (z + half_extent) / cell_size
	if fx >= 0.0 and fx <= float(steps) and fz >= 0.0 and fz <= float(steps):
		var ix := clampi(int(floor(fx)), 0, steps - 1)
		var iz := clampi(int(floor(fz)), 0, steps - 1)
		var u := clampf(fx - float(ix), 0.0, 1.0)
		var v := clampf(fz - float(iz), 0.0, 1.0)
		var row := steps + 1
		var i0 := iz * row + ix
		var h00 := _mesh_grid[i0]
		var h10 := _mesh_grid[i0 + 1]
		var h01 := _mesh_grid[i0 + row]
		var h11 := _mesh_grid[i0 + row + 1]
		if u + v <= 1.0:
			return h00 + u * (h10 - h00) + v * (h01 - h00)
		return h11 + (1.0 - u) * (h01 - h11) + (1.0 - v) * (h10 - h11)
	return _analytic_height(x, z)


func height_at(x: float, z: float) -> float:
	if not has_elevation:
		return 0.0
	if _mesh_steps <= 0 or _mesh_grid.is_empty():
		return _analytic_height(x, z)
	return _mesh_height(x, z)


func slope_degrees_at(x: float, z: float, sample: float = 1.5) -> float:
	if sample <= 0.0:
		sample = 1.5
	var dx := (height_at(x + sample, z) - height_at(x - sample, z)) / (2.0 * sample)
	var dz := (height_at(x, z + sample) - height_at(x, z - sample)) / (2.0 * sample)
	return rad_to_deg(atan(sqrt(dx * dx + dz * dz)))


func pad_flat_coverage(x: float, z: float) -> bool:
	for i in range(_p_cx.size()):
		var dx := x - _p_cx[i]
		var dz := z - _p_cz[i]
		if sqrt(dx * dx + dz * dz) <= _p_radius[i] + 1.0e-6:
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
