class_name WW1TerrainField
extends RefCounted

## Deterministic WW1 Juniper Trench runtime terrain sampler.
##
## Mirrors `tools/ww1_art/pocket_field.py` `Field`:
##   height_at            bilinear 16-bit 0.5 m heightfield (513 x 641)
##   terrain_mesh_height  exact triangle height on the 1.28 m chunked terrain grid
##   strip_height         exact max triangle height on the committed corridor strip mesh
##   ground_height        strip triangle if present else terrain mesh triangle
## `pocket.fixtures.json` carries Python-generated parity samples for all four plus
## slope. Coordinates are pocket-local metres: x in [-128, 128], z in [-160, 160].

const DEFAULT_DIR := "res://game/assets/eras/ww1/pocket"
const HEIGHT_FILE := "pocket.height16.bin"
const STRIP_FILE := "pocket.strip.bin"

const X_MIN := -128.0
const Z_MIN := -160.0
const SIZE_X := 256.0
const SIZE_Z := 320.0
const CELL := 0.5
const NX := 513
const NZ := 641
const MIN_H := -4.0
const MAX_H := 16.0
const HEIGHT_RANGE := MAX_H - MIN_H

const MESH_CELL := 1.28
const MESH_NX := 201
const MESH_NZ := 251

const CAPSULE_RADIUS_M := 0.3
const FLOOR_SNAP_M := 0.35
const MAX_FLOOR_ANGLE_DEG := 46.0
const SIDE_BRITISH := "british_commonwealth"
const SIDE_GERMAN := "german_empire"

var _height_q: PackedByteArray = PackedByteArray()
var _hq: PackedFloat32Array = PackedFloat32Array()
var _mesh_heights: PackedFloat32Array = PackedFloat32Array()
var _strip_pos: PackedVector3Array = PackedVector3Array()
var _strip_idx: PackedInt32Array = PackedInt32Array()
var _strip_buckets: Dictionary = {}
var _strip_tri_count: int = 0
var _loaded: bool = false


func is_loaded() -> bool:
	return _loaded


func load_from_dir(dir_path: String = DEFAULT_DIR) -> int:
	var hpath: String = dir_path.path_join(HEIGHT_FILE)
	if not FileAccess.file_exists(hpath):
		return ERR_FILE_NOT_FOUND
	var hbytes: PackedByteArray = FileAccess.get_file_as_bytes(hpath)
	if hbytes.size() != NX * NZ * 2:
		return ERR_INVALID_DATA
	var spath: String = dir_path.path_join(STRIP_FILE)
	if not FileAccess.file_exists(spath):
		return ERR_FILE_NOT_FOUND
	var sbytes: PackedByteArray = FileAccess.get_file_as_bytes(spath)
	return configure(hbytes, sbytes)


func configure(height_bytes: PackedByteArray, strip_bytes: PackedByteArray) -> int:
	if height_bytes.size() != NX * NZ * 2:
		return ERR_INVALID_DATA
	_height_q = height_bytes.duplicate()
	_hq.resize(NX * NZ)
	for i in range(NX * NZ):
		_hq[i] = MIN_H + float(_height_q.decode_u16(i * 2)) / 65535.0 * HEIGHT_RANGE
	_build_mesh_heights()
	var err: int = _load_strip(strip_bytes)
	if err != OK:
		return err
	_loaded = true
	return OK


func _build_mesh_heights() -> void:
	_mesh_heights.resize(MESH_NX * MESH_NZ)
	for j in range(MESH_NZ):
		var z: float = Z_MIN + float(j) * MESH_CELL
		for i in range(MESH_NX):
			var x: float = X_MIN + float(i) * MESH_CELL
			_mesh_heights[j * MESH_NX + i] = height_at(x, z)


func _load_strip(data: PackedByteArray) -> int:
	if data.size() < 12 or data.slice(0, 4).get_string_from_ascii() != "JTM1":
		return ERR_INVALID_DATA
	var vcount: int = data.decode_u32(4)
	var icount: int = data.decode_u32(8)
	var expected: int = 12 + vcount * 12 + vcount * 12 + vcount * 16 + icount * 4
	if data.size() != expected:
		return ERR_INVALID_DATA
	var offset: int = 12
	var pos_f: PackedFloat32Array = data.slice(offset, offset + vcount * 12).to_float32_array()
	offset += vcount * 12 + vcount * 12 + vcount * 16
	_strip_idx = data.slice(offset, offset + icount * 4).to_int32_array()
	_strip_pos.resize(vcount)
	for i in range(vcount):
		_strip_pos[i] = Vector3(pos_f[i * 3], pos_f[i * 3 + 1], pos_f[i * 3 + 2])
	_strip_buckets.clear()
	_strip_tri_count = icount / 3
	for t in range(_strip_tri_count):
		var a: Vector3 = _strip_pos[_strip_idx[t * 3]]
		var b: Vector3 = _strip_pos[_strip_idx[t * 3 + 1]]
		var c: Vector3 = _strip_pos[_strip_idx[t * 3 + 2]]
		var minx: int = int(floor(minf(a.x, minf(b.x, c.x)) - 0.001))
		var maxx: int = int(floor(maxf(a.x, maxf(b.x, c.x)) + 0.001))
		var minz: int = int(floor(minf(a.z, minf(b.z, c.z)) - 0.001))
		var maxz: int = int(floor(maxf(a.z, maxf(b.z, c.z)) + 0.001))
		for cx in range(minx, maxx + 1):
			for cz in range(minz, maxz + 1):
				var key: Vector2i = Vector2i(cx, cz)
				if not _strip_buckets.has(key):
					_strip_buckets[key] = []
				var bucket: Array = _strip_buckets[key]
				bucket.append(t)
	return OK


func triangle_count() -> int:
	return _strip_tri_count


func height_at(x: float, z: float) -> float:
	var fx: float = clampf((x - X_MIN) / CELL, 0.0, float(NX - 1))
	var fz: float = clampf((z - Z_MIN) / CELL, 0.0, float(NZ - 1))
	var ix: int = mini(NX - 2, int(floor(fx)))
	var iz: int = mini(NZ - 2, int(floor(fz)))
	var tx: float = fx - float(ix)
	var tz: float = fz - float(iz)
	var h00: float = _hq[iz * NX + ix]
	var h10: float = _hq[iz * NX + ix + 1]
	var h01: float = _hq[(iz + 1) * NX + ix]
	var h11: float = _hq[(iz + 1) * NX + ix + 1]
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)


func terrain_mesh_height(x: float, z: float) -> float:
	var fx: float = clampf((x - X_MIN) / MESH_CELL, 0.0, float(MESH_NX - 1) - 1e-7)
	var fz: float = clampf((z - Z_MIN) / MESH_CELL, 0.0, float(MESH_NZ - 1) - 1e-7)
	var ix: int = int(floor(fx))
	var iz: int = int(floor(fz))
	var tx: float = fx - float(ix)
	var tz: float = fz - float(iz)
	var h00: float = _mesh_heights[iz * MESH_NX + ix]
	var h10: float = _mesh_heights[iz * MESH_NX + ix + 1]
	var h01: float = _mesh_heights[(iz + 1) * MESH_NX + ix]
	var h11: float = _mesh_heights[(iz + 1) * MESH_NX + ix + 1]
	if tx + tz <= 1.0:
		return h00 + (h10 - h00) * tx + (h01 - h00) * tz
	return h11 + (h01 - h11) * (1.0 - tx) + (h10 - h11) * (1.0 - tz)


func strip_height(x: float, z: float) -> float:
	var key: Vector2i = Vector2i(int(floor(x)), int(floor(z)))
	if not _strip_buckets.has(key):
		return NAN
	var bucket: Array = _strip_buckets[key]
	var best: float = -1.0e18
	var found: bool = false
	for item in bucket:
		var t: int = int(item)
		var a: Vector3 = _strip_pos[_strip_idx[t * 3]]
		var b: Vector3 = _strip_pos[_strip_idx[t * 3 + 1]]
		var c: Vector3 = _strip_pos[_strip_idx[t * 3 + 2]]
		var det: float = (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z)
		if absf(det) < 1e-12:
			continue
		var u: float = ((b.z - c.z) * (x - c.x) + (c.x - b.x) * (z - c.z)) / det
		var v: float = ((c.z - a.z) * (x - c.x) + (a.x - c.x) * (z - c.z)) / det
		var w: float = 1.0 - u - v
		if u < -1e-4 or v < -1e-4 or w < -1e-4:
			continue
		var y: float = u * a.y + v * b.y + w * c.y
		if not found or y > best:
			best = y
			found = true
	return best if found else NAN


func ground_height(x: float, z: float) -> float:
	var s: float = strip_height(x, z)
	if not is_nan(s):
		return s
	return terrain_mesh_height(x, z)


func ground_source(x: float, z: float) -> String:
	return "strip" if not is_nan(strip_height(x, z)) else "terrain"


func normal_at(x: float, z: float, eps: float = 0.18) -> Vector3:
	var hx1: float = ground_height(x + eps, z)
	var hx0: float = ground_height(x - eps, z)
	var hz1: float = ground_height(x, z + eps)
	var hz0: float = ground_height(x, z - eps)
	var dx: float = (hx1 - hx0) / (2.0 * eps)
	var dz: float = (hz1 - hz0) / (2.0 * eps)
	return Vector3(-dx, 1.0, -dz).normalized()


func slope_deg(x: float, z: float, eps: float = 0.18) -> float:
	var n: Vector3 = normal_at(x, z, eps)
	return rad_to_deg(acos(clampf(n.y, -1.0, 1.0)))


func floor_info(x: float, z: float) -> Dictionary:
	var h: float = ground_height(x, z)
	var n: Vector3 = normal_at(x, z)
	var angle: float = rad_to_deg(acos(clampf(n.y, -1.0, 1.0)))
	return {
		"height": h,
		"normal": n,
		"angle_deg": angle,
		"walkable": angle <= MAX_FLOOR_ANGLE_DEG + 1e-6,
		"source": ground_source(x, z),
	}


func capsule_standable(x: float, z: float, radius: float = CAPSULE_RADIUS_M, max_step: float = FLOOR_SNAP_M) -> bool:
	var h: float = ground_height(x, z)
	if slope_deg(x, z) > MAX_FLOOR_ANGLE_DEG + 0.05:
		return false
	for k in range(8):
		var ang: float = float(k) * TAU / 8.0
		var rh: float = ground_height(x + cos(ang) * radius, z + sin(ang) * radius)
		if absf(rh - h) > max_step:
			return false
	return true


func capsule_clear_of_rise(x: float, z: float, radius: float, ref_y: float, max_rise: float) -> bool:
	## Wall/step collision for a capsule that is allowed to overhang ledges: only
	## ring samples rising above ref_y + max_rise block movement.
	for k in range(8):
		var ang: float = float(k) * TAU / 8.0
		var rh: float = ground_height(x + cos(ang) * radius, z + sin(ang) * radius)
		if rh - ref_y > max_rise:
			return false
	return true


func build_chunk_heightmap(ix: int, iz: int, chunk_m: float = 64.0, res_m: float = 1.0) -> Dictionary:
	## Deterministic per-chunk height grid for optional HeightMapShape3D collision.
	var n: int = int(round(chunk_m / res_m)) + 1
	var x0: float = X_MIN + float(ix) * chunk_m
	var z0: float = Z_MIN + float(iz) * chunk_m
	var data: PackedFloat32Array = PackedFloat32Array()
	data.resize(n * n)
	for j in range(n):
		for i in range(n):
			data[j * n + i] = ground_height(x0 + float(i) * res_m, z0 + float(j) * res_m)
	return {
		"width": n,
		"depth": n,
		"heights": data,
		"origin": Vector3(x0, 0.0, z0),
		"cell_m": res_m,
		"chunk_m": chunk_m,
		"ix": ix,
		"iz": iz,
	}


static func mirror_point(p: Vector3) -> Vector3:
	## 180-degree rotation about +Y at the pocket origin (British <-> German).
	return Vector3(-p.x, p.y, -p.z)


static func mirror_yaw_deg(yaw_deg: float) -> float:
	return fposmod(yaw_deg + 180.0, 360.0)


static func view_yaw_deg_for_side(side: String) -> float:
	return 0.0 if side == SIDE_BRITISH else 180.0


## Fire-sector sightline & cover constants/geometry. Pure deterministic helpers
## mirrored from the WW1 trench mission runtime so tests can assert that a
## standing soldier can see and fire over a fire-bay lip (while crouched stays
## shielded) and that cover classification lines up with the compiled terrain.
const STAND_EYE_M := 1.60
const CROUCH_EYE_M := 1.15
const FIRE_STEP_RISE_M := 0.33
const FIRE_LIP_RISE_M := 1.35
const COVER_SAMPLE_RADIUS_M := 2.6
const COVER_NORMALIZE_M := 1.5
const LOS_SAMPLE_STEP_M := 2.0
const LOS_GROUND_CLEARANCE_M := 0.18


## Highest ground height along a forward (or arbitrary) 2-D ray between
## `min_d`..`max_d`, used to measure the parapet/fire-lip crest a muzzle must
## clear. `dir` is normalized.
func forward_crest(
	x: float, z: float, dir: Vector2, min_d: float, max_d: float, step: float = 0.5
) -> float:
	var crest: float = -INF
	var d: float = maxf(0.0, min_d)
	var limit: float = maxf(max_d, 0.0)
	while d <= limit + 1e-6:
		crest = maxf(crest, ground_height(x + dir.x * d, z + dir.y * d))
		d += step
	return crest


## Normalized 4-sample terrain cover at a point: the maximum ground rise in the
## four cardinal directions divided by `normalize`, clamped to [0, 1]. Mirrors
## the mission runtime `_terrain_cover_at` classification (1.0 = deep cover).
func cover_normalized(
	x: float, z: float, radius: float = COVER_SAMPLE_RADIUS_M, normalize: float = COVER_NORMALIZE_M
) -> float:
	var y: float = ground_height(x, z)
	var max_rise: float = 0.0
	for off in [Vector2(radius, 0.0), Vector2(-radius, 0.0), Vector2(0.0, radius), Vector2(0.0, -radius)]:
		max_rise = maxf(max_rise, ground_height(x + off.x, z + off.y) - y)
	if normalize <= 0.0:
		return 0.0
	return clampf(max_rise / normalize, 0.0, 1.0)


## Terrain-only line of sight between two elevated points: false if any sampled
## ground column rises above the sightline plus `clearance`. Mirrors the mission
## runtime `_has_los` (no kit colliders, by design).
func los_clear(
	ax: float, ay: float, az: float, bx: float, by: float, bz: float,
	step: float = LOS_SAMPLE_STEP_M, clearance: float = LOS_GROUND_CLEARANCE_M
) -> bool:
	var dx: float = bx - ax
	var dy: float = by - ay
	var dz: float = bz - az
	var dist: float = sqrt(dx * dx + dy * dy + dz * dz)
	if dist < 0.5:
		return true
	var ux: float = dx / dist
	var uy: float = dy / dist
	var uz: float = dz / dist
	var t: float = step
	while t < dist - 0.5:
		var px: float = ax + ux * t
		var py: float = ay + uy * t
		var pz: float = az + uz * t
		if ground_height(px, pz) > py + clearance:
			return false
		t += step
	return true
