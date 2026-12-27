extends RefCounted

const LivelinessRules = preload("res://game/src/rules/map_liveliness_rules.gd")

## Builds deterministic lightweight merged-mesh landmark clusters and their
## primitive colliders for the general map-liveliness pass. Geometry is baked
## into local cluster coordinates (one ArrayMesh, a few cached PBR surfaces
## per cluster) so dozens of authored story clusters add no MultiMesh instances
## and few draw calls. Placement/clearance is handled by mission.gd.

const PAINTS := {
	"wood": ["wood", Color(0.27, 0.22, 0.15, 1.0), 0.90, 0.0],
	"wood_dark": ["wood", Color(0.16, 0.12, 0.08, 1.0), 0.92, 0.0],
	"wood_pale": ["wood", Color(0.34, 0.29, 0.21, 1.0), 0.90, 0.0],
	"canvas": ["fabric", Color(0.12, 0.12, 0.08, 1.0), 0.94, 0.0],
	"canvas_olive": ["fabric", Color(0.07, 0.10, 0.05, 1.0), 0.94, 0.0],
	"canvas_white": ["fabric", Color(0.26, 0.26, 0.22, 1.0), 0.94, 0.0],
	"canvas_dark": ["fabric", Color(0.10, 0.09, 0.07, 1.0), 0.94, 0.0],
	"sandbag": ["fabric", Color(0.11, 0.10, 0.07, 1.0), 0.93, 0.0],
	"hay": ["fabric", Color(0.18, 0.14, 0.07, 1.0), 0.95, 0.0],
	"cloth_red": ["fabric", Color(0.22, 0.08, 0.07, 1.0), 0.93, 0.0],
	"flag_olive": ["fabric", Color(0.07, 0.10, 0.05, 1.0), 0.93, 0.0],
	"flag_white": ["fabric", Color(0.26, 0.26, 0.22, 1.0), 0.93, 0.0],
	"foliage": ["fabric", Color(0.05, 0.08, 0.04, 1.0), 0.96, 0.0],
	"earth": ["ground_dirt", Color(0.18, 0.15, 0.11, 1.0), 0.97, 0.0],
	"charred": ["ground_dirt", Color(0.07, 0.06, 0.06, 1.0), 0.98, 0.0],
	"metal": ["metal", Color(0.15, 0.16, 0.15, 1.0), 0.62, 0.30],
	"metal_rust": ["metal", Color(0.21, 0.15, 0.10, 1.0), 0.78, 0.18],
	"metal_olive": ["metal", Color(0.15, 0.18, 0.12, 1.0), 0.66, 0.26],
	"barrel_metal": ["metal", Color(0.18, 0.17, 0.13, 1.0), 0.70, 0.20],
	"stone": ["rock", Color(0.20, 0.20, 0.17, 1.0), 0.94, 0.0],
	"stone_dark": ["rock", Color(0.20, 0.19, 0.17, 1.0), 0.94, 0.0],
	"brick": ["brick", Color(0.19, 0.12, 0.08, 1.0), 0.94, 0.0],
	"plaster": ["plaster", Color(0.38, 0.36, 0.30, 1.0), 0.94, 0.0],
	"concrete": ["concrete", Color(0.33, 0.32, 0.28, 1.0), 0.92, 0.0],
	"roof": ["roof", Color(0.18, 0.16, 0.14, 1.0), 0.86, 0.08],
	"glass": ["metal", Color(0.08, 0.11, 0.11, 1.0), 0.30, 0.25],
}

var terrain: TerrainHeight
var anchor: Vector3 = Vector3.ZERO
var yaw: float = 0.0
var variant: int = 0
var meta: Dictionary = {}
var colliders: Array = []

var _surfaces: Dictionary = {}

const BOX_CORNERS: Array[Vector3] = [
	Vector3(-0.5, -0.5, -0.5), Vector3(0.5, -0.5, -0.5), Vector3(0.5, 0.5, -0.5), Vector3(-0.5, 0.5, -0.5),
	Vector3(-0.5, -0.5, 0.5), Vector3(0.5, -0.5, 0.5), Vector3(0.5, 0.5, 0.5), Vector3(-0.5, 0.5, 0.5),
]
const BOX_FACES: Array = [
	[1, 5, 6, 2, Vector3(1, 0, 0)],
	[4, 0, 3, 7, Vector3(-1, 0, 0)],
	[3, 2, 6, 7, Vector3(0, 1, 0)],
	[0, 4, 5, 1, Vector3(0, -1, 0)],
	[4, 7, 6, 5, Vector3(0, 0, 1)],
	[0, 1, 2, 3, Vector3(0, 0, -1)],
]


func setup(terrain_ref: TerrainHeight, anchor_pos: Vector3, yaw_rad: float, variant_index: int) -> void:
	terrain = terrain_ref
	anchor = anchor_pos
	yaw = yaw_rad
	variant = variant_index
	meta = {"fires": [], "lights": [], "smokes": [], "flag": null, "sentry": null}
	colliders = []
	_surfaces = {}


func ground(lx: float, lz: float) -> float:
	if terrain == null:
		return 0.0
	var cy := cos(yaw)
	var sy := sin(yaw)
	var wx := anchor.x + lx * cy + lz * sy
	var wz := anchor.z - lx * sy + lz * cy
	return terrain.height_at(wx, wz) - anchor.y


func local_to_world(local_pos: Vector3) -> Vector3:
	var cy := cos(yaw)
	var sy := sin(yaw)
	return Vector3(
		anchor.x + local_pos.x * cy + local_pos.z * sy,
		anchor.y + local_pos.y,
		anchor.z - local_pos.x * sy + local_pos.z * cy
	)


func _surface(paint: String) -> Dictionary:
	if not PAINTS.has(paint):
		paint = "wood"
	if not _surfaces.has(paint):
		_surfaces[paint] = {"verts": [], "normals": [], "uvs": [], "indices": []}
	return _surfaces[paint] as Dictionary


func _basis_for_rot(rot_deg: Vector3) -> Basis:
	return Basis.from_euler(Vector3(deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y), deg_to_rad(rot_deg.z)))


func _push_vertex(surf: Dictionary, pos: Vector3, normal: Vector3, uv: Vector2) -> int:
	var verts: Array = surf["verts"]
	verts.append(pos)
	(surf["normals"] as Array).append(normal)
	(surf["uvs"] as Array).append(uv)
	return verts.size() - 1


func _push_quad(surf: Dictionary, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3) -> void:
	var ia := _push_vertex(surf, a, normal, Vector2(0.0, 0.0))
	var ib := _push_vertex(surf, b, normal, Vector2(1.0, 0.0))
	var ic := _push_vertex(surf, c, normal, Vector2(1.0, 1.0))
	var id := _push_vertex(surf, d, normal, Vector2(0.0, 1.0))
	var indices: Array = surf["indices"]
	indices.append_array([ia, ib, ic, ia, ic, id])


func _push_tri(surf: Dictionary, a: Vector3, b: Vector3, c: Vector3, normal: Vector3) -> void:
	var ia := _push_vertex(surf, a, normal, Vector2(0.0, 0.0))
	var ib := _push_vertex(surf, b, normal, Vector2(1.0, 0.0))
	var ic := _push_vertex(surf, c, normal, Vector2(0.5, 1.0))
	(surf["indices"] as Array).append_array([ia, ib, ic])


func add_oriented_box(paint: String, xf: Transform3D, size: Vector3) -> void:
	var surf := _surface(paint)
	var half := size * 0.5
	var corners: Array[Vector3] = []
	for corner in BOX_CORNERS:
		corners.append(xf * Vector3(corner.x * half.x * 2.0, corner.y * half.y * 2.0, corner.z * half.z * 2.0))
	for raw_face in BOX_FACES:
		var face: Array = raw_face
		var n: Vector3 = (xf.basis * (face[4] as Vector3)).normalized()
		_push_quad(surf, corners[int(face[0])], corners[int(face[1])], corners[int(face[2])], corners[int(face[3])], n)


func add_box(paint: String, center: Vector3, size: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> void:
	var xf := Transform3D(_basis_for_rot(rot_deg), center)
	add_oriented_box(paint, xf, size)


func put_box(paint: String, lx: float, lz: float, sx: float, sy: float, sz: float, base_h: float = 0.0, yaw_deg: float = 0.0, fit: bool = true) -> void:
	var gy := ground(lx, lz) if fit else 0.0
	add_box(paint, Vector3(lx, gy + base_h + sy * 0.5, lz), Vector3(sx, sy, sz), Vector3(0.0, yaw_deg, 0.0))


func add_prism(paint: String, center_base: Vector3, size: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> void:
	# Gable/tent prism: width along local x, height up, ridge runs along local z.
	var surf := _surface(paint)
	var b := _basis_for_rot(rot_deg)
	var xf := Transform3D(b, center_base)
	var hw := size.x * 0.5
	var hd := size.z * 0.5
	var h := size.y
	var a := xf * Vector3(-hw, 0.0, -hd)
	var bb := xf * Vector3(hw, 0.0, -hd)
	var c := xf * Vector3(hw, 0.0, hd)
	var d := xf * Vector3(-hw, 0.0, hd)
	var e := xf * Vector3(0.0, h, -hd)
	var f := xf * Vector3(0.0, h, hd)
	var left_n := (b * Vector3(-h, hw, 0.0)).normalized()
	var right_n := (b * Vector3(h, hw, 0.0)).normalized()
	_push_quad(surf, a, e, f, d, left_n)
	_push_quad(surf, bb, c, f, e, right_n)
	_push_tri(surf, a, bb, e, (b * Vector3(0.0, 0.0, -1.0)).normalized())
	_push_tri(surf, d, f, c, (b * Vector3(0.0, 0.0, 1.0)).normalized())


func put_prism(paint: String, lx: float, lz: float, sx: float, sy: float, sz: float, base_h: float = 0.0, yaw_deg: float = 0.0) -> void:
	add_prism(paint, Vector3(lx, ground(lx, lz) + base_h, lz), Vector3(sx, sy, sz), Vector3(0.0, yaw_deg, 0.0))


func add_cylinder(paint: String, xf: Transform3D, radius_bottom: float, radius_top: float, height: float, segments: int = 8, cap_bottom: bool = true, cap_top: bool = true) -> void:
	var surf := _surface(paint)
	var half := height * 0.5
	var ring_b: Array[Vector3] = []
	var ring_t: Array[Vector3] = []
	var ring_b_local: Array[Vector3] = []
	var ring_t_local: Array[Vector3] = []
	for i in range(segments):
		var ang := TAU * float(i) / float(segments)
		var cx := cos(ang)
		var sz := sin(ang)
		var lb := Vector3(cx * radius_bottom, -half, sz * radius_bottom)
		var lt := Vector3(cx * radius_top, half, sz * radius_top)
		ring_b_local.append(lb)
		ring_t_local.append(lt)
		ring_b.append(xf * lb)
		ring_t.append(xf * lt)
	for i in range(segments):
		var j := (i + 1) % segments
		var n := (xf.basis * Vector3(cos(TAU * (float(i) + 0.5) / float(segments)), 0.0, sin(TAU * (float(i) + 0.5) / float(segments)))).normalized()
		_push_quad(surf, ring_b[i], ring_b[j], ring_t[j], ring_t[i], n)
	var up_n := (xf.basis * Vector3(0.0, 1.0, 0.0)).normalized()
	var down_n := (xf.basis * Vector3(0.0, -1.0, 0.0)).normalized()
	if cap_top and radius_top > 0.001:
		var top_center := xf * Vector3(0.0, half, 0.0)
		for i in range(segments):
			var j := (i + 1) % segments
			_push_tri(surf, ring_t[i], ring_t[j], top_center, up_n)
	if cap_bottom and radius_bottom > 0.001:
		var bottom_center := xf * Vector3(0.0, -half, 0.0)
		for i in range(segments):
			var j := (i + 1) % segments
			_push_tri(surf, ring_b[j], ring_b[i], bottom_center, down_n)


func put_cylinder(paint: String, lx: float, lz: float, radius: float, height: float, base_h: float = 0.0, top_radius: float = -1.0, segments: int = 8, fit: bool = true) -> void:
	var gy := ground(lx, lz) if fit else 0.0
	var tr := radius if top_radius < 0.0 else top_radius
	var xf := Transform3D(Basis.IDENTITY, Vector3(lx, gy + base_h + height * 0.5, lz))
	add_cylinder(paint, xf, radius, tr, height, segments)


func add_sphere(paint: String, center: Vector3, radii: Vector3, segments: int = 6, rings: int = 3, yaw_deg: float = 0.0) -> void:
	var surf := _surface(paint)
	var b := Basis(Vector3.UP, deg_to_rad(yaw_deg))
	var rows: Array = []
	for r in range(rings + 1):
		var phi := PI * float(r) / float(rings)
		var row: Array[Vector3] = []
		for s in range(segments):
			var theta := TAU * float(s) / float(segments)
			var p := Vector3(sin(phi) * cos(theta) * radii.x, cos(phi) * radii.y, sin(phi) * sin(theta) * radii.z)
			row.append(center + b * p)
		rows.append(row)
	for r in range(rings):
		for s in range(segments):
			var s2 := (s + 1) % segments
			var a: Vector3 = rows[r][s]
			var bb: Vector3 = rows[r][s2]
			var c: Vector3 = rows[r + 1][s2]
			var d: Vector3 = rows[r + 1][s]
			var mid := ((a + bb + c + d) * 0.25) - center
			var n := mid.normalized()
			if (a - bb).length() < 0.001 and (c - d).length() < 0.001:
				continue
			if a.distance_to(bb) < 0.001 and c.distance_to(d) < 0.001:
				continue
			if a.distance_to(bb) < 0.001:
				_push_tri(surf, a, c, d, n)
			elif c.distance_to(d) < 0.001:
				_push_tri(surf, a, bb, c, n)
			else:
				_push_quad(surf, a, bb, c, d, n)


func add_collider_box(center: Vector3, size: Vector3, yaw_deg: float = 0.0) -> void:
	colliders.append({"shape": "box", "pos": center, "size": size, "yaw": deg_to_rad(yaw_deg)})


func add_collider_cyl(center: Vector3, radius: float, height: float) -> void:
	colliders.append({"shape": "cyl", "pos": center, "radius": radius, "height": height})


func add_fire(lx: float, lz: float, scale_v: float, height: float = 0.45) -> void:
	(meta["fires"] as Array).append({"pos": Vector3(lx, ground(lx, lz) + height, lz), "scale": scale_v})


func add_light(lx: float, lz: float, energy: float, light_range: float, height: float = 0.9) -> void:
	(meta["lights"] as Array).append({"pos": Vector3(lx, ground(lx, lz) + height, lz), "energy": energy, "range": light_range})


func add_smoke(lx: float, lz: float, amount: int, scale_v: float, height: float = 1.0) -> void:
	(meta["smokes"] as Array).append({"pos": Vector3(lx, ground(lx, lz) + height, lz), "amount": amount, "scale": scale_v})


func finalize_surfaces() -> Array:
	var out: Array = []
	for paint in _surfaces.keys():
		var surf: Dictionary = _surfaces[paint]
		if (surf["indices"] as Array).is_empty():
			continue
		var def: Array = PAINTS.get(paint, PAINTS["wood"])
		out.append({
			"paint": str(paint),
			"kind": str(def[0]),
			"color": def[1] as Color,
			"roughness": float(def[2]),
			"metallic": float(def[3]),
			"verts": PackedVector3Array(surf["verts"] as Array),
			"normals": PackedVector3Array(surf["normals"] as Array),
			"uvs": PackedVector2Array(surf["uvs"] as Array),
			"indices": PackedInt32Array(surf["indices"] as Array),
		})
	return out


# ---- Reusable cluster dressing helpers -------------------------------------

func _sandbag_wall(wx: float, wz: float, length: float, wall_yaw_deg: float, rows: int = 3, base_h: float = 0.0) -> void:
	var wr := deg_to_rad(wall_yaw_deg)
	var dir := Vector2(cos(wr), -sin(wr))
	var count := maxi(2, int(round(length / 0.66)))
	var bag_len := length / float(count) * 0.94
	var gy := ground(wx, wz)
	var bag_h := 0.24
	for row in range(rows):
		var row_off := (0.33 if row % 2 == 1 else 0.0)
		var row_count := count if row % 2 == 1 else maxi(1, count - (1 if row == 2 else 0))
		for i in range(row_count):
			var t := (float(i) + 0.5) / float(row_count) - 0.5
			var off := t * length + (row_off if row % 2 == 1 and row_count == count else 0.0)
			if row % 2 == 1 and row_count == count:
				off *= 0.86
			var px := wx + dir.x * off
			var pz := wz + dir.y * off
			add_box("sandbag", Vector3(px, gy + base_h + bag_h * 0.5 + float(row) * bag_h, pz), Vector3(bag_len, bag_h * 0.92, 0.36), Vector3(0.0, wall_yaw_deg, 0.0))
	add_collider_box(Vector3(wx, gy + base_h + bag_h * float(rows) * 0.5, wz), Vector3(length * 0.92, bag_h * float(rows) + 0.08, 0.56), wall_yaw_deg)


func _stone_wall(wx: float, wz: float, length: float, wall_yaw_deg: float, height: float = 1.15, thickness: float = 0.55, base_h: float = 0.0, broken: bool = false) -> void:
	var wr := deg_to_rad(wall_yaw_deg)
	var dir := Vector2(cos(wr), -sin(wr))
	var count := maxi(1, int(round(length / 1.7)))
	var seg_len := length / float(count)
	var gy := ground(wx, wz)
	for i in range(count):
		var t := (float(i) + 0.5) / float(count) - 0.5
		var px := wx + dir.x * t * length
		var pz := wz + dir.y * t * length
		var seg_h := height
		if broken and i == count - 1:
			seg_h = height * 0.55
		elif broken and i == 0:
			seg_h = height * 0.8
		elif i % 2 == 1:
			seg_h = height * 0.94
		var paint := "stone" if i % 2 == 0 else "stone_dark"
		add_box(paint, Vector3(px, gy + base_h + seg_h * 0.5, pz), Vector3(seg_len * 0.97, seg_h, thickness), Vector3(0.0, wall_yaw_deg, 0.0))
		if i % 2 == 0:
			add_box("stone_dark", Vector3(px, gy + base_h + seg_h + 0.06, pz), Vector3(seg_len * 0.86, 0.12, thickness * 1.08), Vector3(0.0, wall_yaw_deg, 0.0))
	if broken:
		add_collider_box(Vector3(wx, gy + base_h + height * 0.42, wz), Vector3(length * 0.86, height * 0.84, thickness + 0.1), wall_yaw_deg)
	else:
		add_collider_box(Vector3(wx, gy + base_h + height * 0.5, wz), Vector3(length * 0.94, height + 0.1, thickness + 0.1), wall_yaw_deg)


func _fence_line(wx: float, wz: float, length: float, fence_yaw_deg: float, base_h: float = 0.0) -> void:
	var wr := deg_to_rad(fence_yaw_deg)
	var dir := Vector2(cos(wr), -sin(wr))
	var gy := ground(wx, wz)
	var posts := maxi(2, int(round(length / 1.5)) + 1)
	for i in range(posts):
		var t := (float(i) / float(posts - 1) - 0.5) * length
		var px := wx + dir.x * t
		var pz := wz + dir.y * t
		add_box("wood_dark", Vector3(px, gy + base_h + 0.58, pz), Vector3(0.10, 1.16, 0.10), Vector3(0.0, fence_yaw_deg, 0.0))
	for rail_y in [0.42, 0.86]:
		add_box("wood", Vector3(wx, gy + base_h + float(rail_y), wz), Vector3(length, 0.09, 0.05), Vector3(0.0, fence_yaw_deg, 0.0))
	add_collider_box(Vector3(wx, gy + base_h + 0.55, wz), Vector3(length * 0.94, 1.05, 0.22), fence_yaw_deg)


func _crate_stack(cx: float, cz: float, pattern: int = 0, yaw_deg: float = 0.0) -> void:
	var gy := ground(cx, cz)
	var cr := deg_to_rad(yaw_deg)
	var dir := Vector2(cos(cr), -sin(cr))
	var side := Vector2(sin(cr), cos(cr))
	if pattern == 0:
		put_box("wood", cx + dir.x * -0.48, cz + dir.y * -0.48, 1.0, 0.86, 0.9, 0.0, yaw_deg + 6.0)
		put_box("wood_dark", cx + dir.x * 0.58 + side.x * 0.08, cz + dir.y * 0.58 + side.y * 0.08, 0.92, 0.78, 0.86, 0.0, yaw_deg - 12.0)
		add_box("wood_pale", Vector3(cx + dir.x * -0.46, gy + 0.98, cz + dir.y * -0.46), Vector3(0.8, 0.62, 0.72), Vector3(0.0, yaw_deg + 14.0, 0.0))
		put_box("wood_dark", cx + dir.x * 0.4 + side.x * 1.05, cz + dir.y * 0.4 + side.y * 1.05, 0.62, 0.42, 0.48, 0.0, yaw_deg + 28.0)
		add_collider_box(Vector3(cx, gy + 0.55, cz), Vector3(2.0, 1.1, 1.6), yaw_deg)
	elif pattern == 1:
		put_box("wood", cx - 0.42, cz, 1.15, 0.96, 1.0, 0.0, yaw_deg + 4.0)
		put_box("wood_pale", cx + 0.35, cz + 0.55, 0.8, 0.66, 0.78, 0.0, yaw_deg - 16.0)
		put_box("wood_dark", cx + 0.5, cz - 0.6, 0.74, 0.54, 0.6, 0.0, yaw_deg + 22.0)
		add_collider_box(Vector3(cx, gy + 0.5, cz), Vector3(1.8, 1.0, 1.5), yaw_deg)
	elif pattern == 2:
		put_box("wood", cx, cz, 1.1, 0.92, 1.0, 0.0, yaw_deg)
		put_box("wood_dark", cx - 0.08, cz + 0.06, 0.86, 0.72, 0.8, 0.92, yaw_deg + 16.0)
		add_box("wood_pale", Vector3(cx + 0.12, gy + 1.75, cz - 0.05), Vector3(0.56, 0.42, 0.52), Vector3(0.0, yaw_deg - 12.0, 0.0))
		add_collider_box(Vector3(cx, gy + 0.8, cz), Vector3(1.35, 1.6, 1.25), yaw_deg)
	else:
		put_box("wood_dark", cx, cz, 0.9, 0.72, 0.82, 0.0, yaw_deg + 10.0)
		put_box("wood", cx + 0.85, cz + 0.35, 0.72, 0.56, 0.68, 0.0, yaw_deg - 18.0)
		add_collider_box(Vector3(cx + 0.3, gy + 0.42, cz + 0.12), Vector3(1.7, 0.84, 1.2), yaw_deg)


func _barrels(cx: float, cz: float, count: int = 2, yaw_deg: float = 0.0) -> void:
	var gy := ground(cx, cz)
	var cr := deg_to_rad(yaw_deg)
	var dir := Vector2(cos(cr), -sin(cr))
	var side := Vector2(sin(cr), cos(cr))
	var offsets := [Vector2(0, 0), Vector2(0.78, 0.24), Vector2(-0.22, 0.82), Vector2(0.62, -0.62)]
	for i in range(mini(count, offsets.size())):
		var off: Vector2 = offsets[i]
		var px := cx + dir.x * off.x + side.x * off.y
		var pz := cz + dir.y * off.x + side.y * off.y
		var paint := "barrel_metal" if i % 2 == 0 else "metal_rust"
		add_cylinder(paint, Transform3D(Basis.IDENTITY, Vector3(px, gy + 0.5, pz)), 0.32, 0.32, 0.95, 8)
		add_cylinder("charred", Transform3D(Basis.IDENTITY, Vector3(px, gy + 0.72, pz)), 0.335, 0.335, 0.07, 8, false, false)
	if count > 0:
		add_collider_cyl(Vector3(cx, gy + 0.48, cz), 0.42 if count == 1 else 0.58, 0.95)


func _tent(cx: float, cz: float, tent_yaw_deg: float, w: float = 2.8, d: float = 3.4, h: float = 2.1, paint: String = "canvas", open_front: bool = true) -> void:
	var gy := ground(cx, cz)
	add_prism(paint, Vector3(cx, gy, cz), Vector3(w, h, d), Vector3(0.0, tent_yaw_deg, 0.0))
	var cr := deg_to_rad(tent_yaw_deg)
	var ridge_dir := Vector2(sin(cr), cos(cr))
	add_box("wood_dark", Vector3(cx, gy + h + 0.03, cz), Vector3(0.09, 0.09, d + 0.28), Vector3(0.0, tent_yaw_deg, 0.0))
	if open_front:
		var fwd := ridge_dir * (d * 0.5 + 0.035)
		var door_h := minf(1.25, h * 0.62)
		add_box("charred", Vector3(cx + fwd.x, gy + door_h * 0.5, cz + fwd.y), Vector3(w * 0.40, door_h, 0.045), Vector3(0.0, tent_yaw_deg, 0.0))
		# Guy line pegs at the front corners.
		for side_x in [-1.0, 1.0]:
			var corner := Vector3(cx, gy + 0.05, cz) + Basis(Vector3.UP, cr) * Vector3(float(side_x) * w * 0.55, 0.0, d * 0.62)
			add_box("wood_dark", Vector3(corner.x, corner.y + 0.18, corner.z), Vector3(0.07, 0.36, 0.07), Vector3(0.0, tent_yaw_deg, 0.0))
	add_collider_box(Vector3(cx, gy + h * 0.42, cz), Vector3(w * 0.86, h * 0.82, d * 0.9), tent_yaw_deg)


func _haystack(cx: float, cz: float, scale_v: float = 1.0) -> void:
	var gy := ground(cx, cz)
	add_cylinder("hay", Transform3D(Basis.IDENTITY, Vector3(cx, gy + 0.72 * scale_v, cz)), 1.28 * scale_v, 1.02 * scale_v, 1.44 * scale_v, 8)
	add_cylinder("hay", Transform3D(Basis.IDENTITY, Vector3(cx, gy + (1.44 + 0.72) * scale_v, cz)), 1.02 * scale_v, 0.10 * scale_v, 1.44 * scale_v, 8, false, true)
	add_collider_cyl(Vector3(cx, gy + 1.0 * scale_v, cz), 1.05 * scale_v, 2.0 * scale_v)


func _cart(cx: float, cz: float, cart_yaw_deg: float, load_hay: bool = false) -> void:
	var gy := ground(cx, cz)
	var cr := deg_to_rad(cart_yaw_deg)
	var b := Basis(Vector3.UP, cr)
	var base := Vector3(cx, gy, cz)
	add_box("wood", base + b * Vector3(0.0, 0.92, 0.0), Vector3(1.55, 0.16, 2.5), Vector3(0.0, cart_yaw_deg, 0.0))
	for sx in [-0.78, 0.78]:
		add_box("wood_dark", base + b * Vector3(sx, 1.15, 0.0), Vector3(0.08, 0.42, 2.35), Vector3(0.0, cart_yaw_deg, 0.0))
	add_box("wood_dark", base + b * Vector3(0.0, 0.62, 0.3), Vector3(1.7, 0.14, 0.16), Vector3(0.0, cart_yaw_deg, 0.0))
	for sx in [-0.98, 0.98]:
		for sz in [-0.78, 0.78]:
			var wheel_xf := Transform3D(Basis(Vector3.UP, cr) * Basis(Vector3(0, 0, 1), PI * 0.5), base + b * Vector3(sx, 0.56, sz))
			add_cylinder("wood_dark", wheel_xf, 0.56, 0.56, 0.12, 10)
			add_cylinder("metal_rust", wheel_xf, 0.17, 0.17, 0.15, 6)
	for sx in [-0.48, 0.48]:
		add_box("wood_dark", base + b * Vector3(sx, 0.92, 1.85), Vector3(0.08, 0.08, 1.25), Vector3(0.0, cart_yaw_deg, 0.0))
	if load_hay:
		add_prism("hay", base + b * Vector3(0.0, 1.0, 0.0), Vector3(1.5, 0.9, 2.24), Vector3(0.0, cart_yaw_deg, 0.0))
	add_collider_box(Vector3(cx, gy + 0.95, cz), Vector3(1.9, 1.7, 2.9), cart_yaw_deg)


func _well(cx: float, cz: float) -> void:
	var gy := ground(cx, cz)
	add_cylinder("stone", Transform3D(Basis.IDENTITY, Vector3(cx, gy + 0.42, cz)), 0.86, 0.86, 0.84, 10)
	add_cylinder("stone_dark", Transform3D(Basis.IDENTITY, Vector3(cx, gy + 0.87, cz)), 0.95, 0.95, 0.14, 10)
	add_cylinder("charred", Transform3D(Basis.IDENTITY, Vector3(cx, gy + 0.84, cz)), 0.68, 0.68, 0.06, 10)
	for sx in [-0.86, 0.86]:
		add_box("wood_dark", Vector3(cx + float(sx), gy + 1.72, cz), Vector3(0.12, 1.76, 0.12))
	add_prism("roof", Vector3(cx, gy + 2.5, cz), Vector3(2.25, 0.62, 1.85), Vector3.ZERO)
	add_collider_cyl(Vector3(cx, gy + 0.62, cz), 0.95, 1.25)


func _trough(cx: float, cz: float, trough_yaw_deg: float) -> void:
	var gy := ground(cx, cz)
	var cr := deg_to_rad(trough_yaw_deg)
	var b := Basis(Vector3.UP, cr)
	add_box("wood_dark", Vector3(cx, gy + 0.42, cz), Vector3(1.9, 0.46, 0.62), Vector3(0.0, trough_yaw_deg, 0.0))
	add_box("charred", Vector3(cx, gy + 0.64, cz), Vector3(1.64, 0.05, 0.42), Vector3(0.0, trough_yaw_deg, 0.0))
	for sz in [-0.24, 0.24]:
		add_box("wood", Vector3(cx, gy + 0.66, cz) + b * Vector3(0.0, 0.0, sz), Vector3(1.96, 0.08, 0.08), Vector3(0.0, trough_yaw_deg, 0.0))
	for sx in [-0.68, 0.68]:
		add_box("wood_dark", Vector3(cx, gy + 0.13, cz) + b * Vector3(sx, 0.0, 0.0), Vector3(0.16, 0.26, 0.66), Vector3(0.0, trough_yaw_deg, 0.0))
	add_collider_box(Vector3(cx, gy + 0.38, cz), Vector3(1.95, 0.76, 0.7), trough_yaw_deg)


func _scarecrow(cx: float, cz: float, yaw_deg: float) -> void:
	var gy := ground(cx, cz)
	var cr := deg_to_rad(yaw_deg)
	var b := Basis(Vector3.UP, cr)
	var base := Vector3(cx, gy, cz)
	add_box("wood_dark", base + Vector3(0.0, 1.05, 0.0), Vector3(0.12, 2.1, 0.12), Vector3(0.0, yaw_deg, 0.0))
	add_box("wood_dark", base + b * Vector3(0.0, 1.62, 0.0), Vector3(1.42, 0.10, 0.10), Vector3(0.0, yaw_deg, 0.0))
	add_box("canvas_dark", base + b * Vector3(0.0, 1.42, 0.0), Vector3(0.58, 0.82, 0.24), Vector3(0.0, yaw_deg, 0.0))
	add_box("hay", base + b * Vector3(0.0, 1.16, 0.0), Vector3(0.62, 0.12, 0.26), Vector3(0.0, yaw_deg, 0.0))
	add_sphere("canvas_white", base + b * Vector3(0.0, 1.98, 0.0), Vector3(0.22, 0.26, 0.22), 6, 3, yaw_deg)
	add_cylinder("roof", Transform3D(Basis(Vector3.UP, cr), base + b * Vector3(0.0, 2.22, 0.0)), 0.42, 0.05, 0.26, 8)
	add_collider_cyl(base + Vector3(0.0, 1.0, 0.0), 0.18, 2.0)


func _rubble(cx: float, cz: float, radius: float, pieces: int = 5, charred_bias: bool = false) -> void:
	var gy := ground(cx, cz)
	for i in range(pieces):
		var ang := float(i) * 2.399963 + float(variant) * 0.37
		var rr := radius * (0.25 + 0.55 * fmod(float(i) * 0.37 + 0.2, 1.0))
		var px := cx + cos(ang) * rr
		var pz := cz + sin(ang) * rr
		var s := 0.45 + 0.35 * fmod(float(i) * 0.61 + 0.15, 1.0)
		var paint := "charred" if charred_bias or i % 3 == 0 else ("brick" if i % 3 == 1 else "stone_dark")
		add_box(paint, Vector3(px, gy + s * 0.36, pz), Vector3(s * 1.4, s * 0.72, s * 1.05), Vector3(float(i % 3) * 9.0, float(i) * 31.0, float(i % 2) * 12.0))


func _campfire_stones(cx: float, cz: float) -> void:
	var gy := ground(cx, cz)
	for i in range(5):
		var ang := TAU * float(i) / 5.0
		add_box("stone_dark", Vector3(cx + cos(ang) * 0.48, gy + 0.09, cz + sin(ang) * 0.48), Vector3(0.28, 0.18, 0.24), Vector3(0.0, rad_to_deg(ang), 0.0))
	add_box("charred", Vector3(cx, gy + 0.14, cz), Vector3(0.95, 0.12, 0.14), Vector3(0.0, 24.0, 0.0))
	add_box("charred", Vector3(cx, gy + 0.17, cz), Vector3(0.14, 0.12, 0.95), Vector3(0.0, -18.0, 0.0))


func _truck(cx: float, cz: float, truck_yaw_deg: float, tilt_deg: float = 0.0, cargo_paint: String = "canvas_olive", has_canvas: bool = true, body_paint: String = "metal_olive") -> void:
	var gy := ground(cx, cz)
	var tilt_basis := Basis(Vector3(0, 0, 1), deg_to_rad(tilt_deg))
	var base_basis := Basis(Vector3.UP, deg_to_rad(truck_yaw_deg)) * tilt_basis
	var base_y := gy + (0.18 if absf(tilt_deg) > 2.0 else 0.0)
	var base_xf := Transform3D(base_basis, Vector3(cx, base_y, cz))

	_truck_box_part(base_xf, "metal", Vector3(0.0, 0.86, 0.0), Vector3(1.9, 0.30, 4.9))
	_truck_box_part(base_xf, body_paint, Vector3(0.0, 1.35, 2.28), Vector3(1.78, 0.78, 0.98))
	_truck_box_part(base_xf, body_paint, Vector3(0.0, 1.72, 1.62), Vector3(1.84, 1.22, 1.32))
	_truck_box_part(base_xf, "glass", Vector3(0.0, 1.98, 2.29), Vector3(1.56, 0.44, 0.06))
	_truck_box_part(base_xf, "metal", Vector3(0.0, 0.78, 2.88), Vector3(2.02, 0.16, 0.22))
	_truck_box_part(base_xf, "wood_dark", Vector3(0.0, 1.12, -1.02), Vector3(2.02, 0.22, 2.95))
	for sx in [-0.96, 0.96]:
		_truck_box_part(base_xf, "wood", Vector3(float(sx), 1.55, -1.02), Vector3(0.11, 0.72, 2.9))
	_truck_box_part(base_xf, "wood_dark", Vector3(0.0, 1.52, -2.5), Vector3(2.02, 0.74, 0.11))
	if has_canvas:
		var canvas_basis := base_basis * Basis.from_euler(Vector3(0.0, deg_to_rad(0.0), 0.0))
		var canvas_xf := Transform3D(canvas_basis, base_xf * Vector3(0.0, 1.86, -1.02))
		add_prism(cargo_paint, Vector3(canvas_xf.origin.x, canvas_xf.origin.y, canvas_xf.origin.z), Vector3(2.0, 0.82, 2.82), Vector3(0.0, truck_yaw_deg, 0.0))
	else:
		_truck_box_part(base_xf, "metal", Vector3(0.0, 1.90, -1.02), Vector3(0.12, 0.61, 0.12))
		for rib_z in [-0.25, -0.85, -1.45, -1.95]:
			_truck_box_part(base_xf, "metal", Vector3(0.0, 1.86, float(rib_z)), Vector3(1.9, 0.07, 0.07))
	# Wheels: cylinder axis rotated from local Y to local X.
	for sx in [-0.98, 0.98]:
		for wz in [1.58, -1.36]:
			var wheel_local := base_xf * Vector3(float(sx), 0.50, float(wz))
			var wheel_basis := base_basis * Basis(Vector3(0, 0, 1), PI * 0.5)
			add_cylinder("charred", Transform3D(wheel_basis, wheel_local), 0.47, 0.47, 0.28, 10)
			add_cylinder("metal_rust", Transform3D(wheel_basis, wheel_local), 0.17, 0.17, 0.32, 6)
	add_collider_box(Vector3(cx, gy + 1.0, cz), Vector3(2.15, 2.15, 5.15), truck_yaw_deg)


func _truck_box_part(base_xf: Transform3D, paint: String, local_pos: Vector3, size: Vector3) -> void:
	var xf := Transform3D(base_xf.basis, base_xf.origin) * Transform3D(Basis.IDENTITY, local_pos)
	add_oriented_box(paint, xf, size)


func _artillery_gun(cx: float, cz: float, gun_yaw_deg: float) -> void:
	var gy := ground(cx, cz)
	var cr := deg_to_rad(gun_yaw_deg)
	var base := Vector3(cx, gy, cz)
	var b := Basis(Vector3.UP, cr)
	for sx in [-0.33, 0.33]:
		add_box("metal_olive", base + b * Vector3(sx, 0.26, -1.55), Vector3(0.15, 0.15, 3.05), Vector3(0.0, gun_yaw_deg + (float(sx) * 18.0), 0.0))
	add_box("metal", base + b * Vector3(0.0, 0.66, 0.1), Vector3(1.7, 0.22, 0.28), Vector3(0.0, gun_yaw_deg, 0.0))
	for sx in [-0.86, 0.86]:
		var wheel_xf := Transform3D(b * Basis(Vector3(0, 0, 1), PI * 0.5), base + b * Vector3(float(sx), 0.62, 0.1))
		add_cylinder("charred", wheel_xf, 0.63, 0.63, 0.18, 10)
		add_cylinder("metal_rust", wheel_xf, 0.25, 0.25, 0.22, 8)
	add_box("metal_olive", base + b * Vector3(0.0, 0.92, 0.1), Vector3(1.2, 0.52, 1.25), Vector3(0.0, gun_yaw_deg, 0.0))
	add_box("metal_olive", base + b * Vector3(0.0, 1.24, 0.52), Vector3(1.92, 1.14, 0.10), Vector3(-8.0, gun_yaw_deg, 0.0))
	var barrel_xf := Transform3D(b * Basis.from_euler(Vector3(deg_to_rad(82.0), 0.0, 0.0)), base + b * Vector3(0.0, 1.46, 1.25))
	add_cylinder("metal", barrel_xf, 0.105, 0.085, 2.75, 8)
	add_cylinder("metal_rust", Transform3D(b * Basis.from_euler(Vector3(deg_to_rad(82.0), 0.0, 0.0)), base + b * Vector3(0.0, 1.35, 0.55)), 0.16, 0.16, 0.72, 8)
	add_collider_box(Vector3(cx, gy + 0.86, cz), Vector3(1.95, 1.65, 3.55), gun_yaw_deg)


func _mortar(cx: float, cz: float, mortar_yaw_deg: float) -> void:
	var gy := ground(cx, cz)
	var cr := deg_to_rad(mortar_yaw_deg)
	var base := Vector3(cx, gy, cz)
	var b := Basis(Vector3.UP, cr)
	add_cylinder("metal", Transform3D(Basis.IDENTITY, base + Vector3(0.0, 0.08, 0.0)), 0.44, 0.40, 0.15, 10)
	var tube_xf := Transform3D(b * Basis.from_euler(Vector3(deg_to_rad(68.0), 0.0, 0.0)), base + b * Vector3(0.0, 0.66, 0.18))
	add_cylinder("metal", tube_xf, 0.095, 0.085, 1.34, 8)
	for sx in [-0.28, 0.28]:
		add_box("metal_olive", base + b * Vector3(float(sx), 0.48, 0.44), Vector3(0.07, 0.94, 0.07), Vector3(-18.0, mortar_yaw_deg, 0.0))
	add_box("metal_olive", base + b * Vector3(0.0, 0.66, 0.42), Vector3(0.66, 0.07, 0.07), Vector3(0.0, mortar_yaw_deg, 0.0))
	add_box("wood", base + b * Vector3(0.78, 0.19, -0.35), Vector3(0.72, 0.38, 0.48), Vector3(0.0, mortar_yaw_deg + 18.0, 0.0))
	add_box("wood_dark", base + b * Vector3(-0.72, 0.17, 0.35), Vector3(0.62, 0.34, 0.42), Vector3(0.0, mortar_yaw_deg - 14.0, 0.0))
	add_collider_box(Vector3(cx, gy + 0.42, cz), Vector3(1.35, 0.84, 1.25), mortar_yaw_deg)


func _glider(cx: float, cz: float, glider_yaw_deg: float) -> void:
	var gy := ground(cx, cz)
	var cr := deg_to_rad(glider_yaw_deg)
	var b := Basis(Vector3.UP, cr)
	var base := Vector3(cx, gy, cz)
	var roll := Basis(Vector3(0, 0, 1), deg_to_rad(-7.0))
	var gb := b * roll
	var gb_plain := b
	# Fuselage, cockpit and broken nose.
	add_box("canvas_olive", base + gb * Vector3(0.0, 1.22, 2.15), Vector3(1.24, 0.96, 1.8), Vector3(-4.0, glider_yaw_deg, -7.0))
	add_box("canvas", base + gb * Vector3(0.0, 1.40, 0.35), Vector3(1.30, 1.10, 2.9), Vector3(0.0, glider_yaw_deg, -7.0))
	add_box("glass", base + gb * Vector3(0.0, 1.96, 1.42), Vector3(0.94, 0.48, 0.84), Vector3(0.0, glider_yaw_deg, -7.0))
	add_box("canvas_olive", base + gb * Vector3(0.0, 1.34, -2.05), Vector3(0.92, 0.82, 2.15), Vector3(2.0, glider_yaw_deg, -7.0))
	add_box("wood_dark", base + gb * Vector3(0.0, 1.58, -3.35), Vector3(0.34, 0.34, 2.15), Vector3(0.0, glider_yaw_deg, -7.0))
	# Main wing plus snapped outer wing panel on the ground.
	add_box("canvas_olive", base + gb * Vector3(-0.45, 1.55, 0.45), Vector3(6.2, 0.20, 1.86), Vector3(0.0, glider_yaw_deg + 2.0, -7.0))
	add_box("canvas", base + b * Vector3(4.35, 0.34, 0.95), Vector3(2.7, 0.17, 1.65), Vector3(0.0, glider_yaw_deg + 18.0, 7.0))
	add_box("wood_dark", base + b * Vector3(4.0, 0.22, 1.8), Vector3(0.95, 0.12, 0.14), Vector3(0.0, glider_yaw_deg + 32.0, 4.0))
	# Tailplane and fin.
	add_box("canvas_olive", base + gb * Vector3(0.0, 1.68, -4.28), Vector3(2.85, 0.12, 0.92), Vector3(0.0, glider_yaw_deg, -7.0))
	add_box("canvas", base + gb * Vector3(0.0, 2.20, -4.28), Vector3(0.12, 1.16, 0.92), Vector3(0.0, glider_yaw_deg, -7.0))
	add_box("flag_white", base + gb * Vector3(0.02, 2.20, -4.28), Vector3(0.14, 0.22, 0.30), Vector3(0.0, glider_yaw_deg, -7.0))
	# Landing skid / wheel strut.
	add_box("wood_dark", base + gb * Vector3(0.0, 0.56, 1.55), Vector3(0.10, 0.80, 0.12), Vector3(8.0, glider_yaw_deg, -7.0))
	var wheel_xf := Transform3D((gb_plain) * Basis(Vector3(0, 0, 1), PI * 0.5), base + gb * Vector3(0.0, 0.42, 1.55))
	add_cylinder("charred", wheel_xf, 0.32, 0.32, 0.16, 8)
	add_collider_box(Vector3(cx, gy + 0.95, cz) + b * Vector3(0.0, 0.0, 0.3), Vector3(1.5, 1.7, 6.4), glider_yaw_deg)
	add_collider_box(Vector3(cx, gy + 0.62, cz) + b * Vector3(-0.4, 0.0, 0.45), Vector3(5.8, 1.0, 1.9), glider_yaw_deg)


func _road_sign(cx: float, cz: float, sign_yaw_deg: float) -> void:
	var gy := ground(cx, cz)
	var cr := deg_to_rad(sign_yaw_deg)
	var b := Basis(Vector3.UP, cr)
	var base := Vector3(cx, gy, cz)
	add_box("wood_dark", base + Vector3(0.0, 1.25, 0.0), Vector3(0.12, 2.5, 0.12), Vector3(0.0, sign_yaw_deg, 0.0))
	add_box("wood_pale", base + b * Vector3(0.0, 1.95, 0.07), Vector3(1.22, 0.44, 0.08), Vector3(0.0, sign_yaw_deg, 0.0))
	add_box("wood_dark", base + b * Vector3(0.0, 1.42, 0.07), Vector3(0.92, 0.26, 0.08), Vector3(0.0, sign_yaw_deg, 0.0))
	add_collider_cyl(base + Vector3(0.0, 1.2, 0.0), 0.14, 2.4)


func _camo_net(cx: float, cz: float, yaw_deg: float, w: float = 4.2, d: float = 3.8, h: float = 2.45) -> void:
	var gy := ground(cx, cz)
	var cr := deg_to_rad(yaw_deg)
	var b := Basis(Vector3.UP, cr)
	var base := Vector3(cx, gy, cz)
	for sx in [-0.5, 0.5]:
		for sz in [-0.5, 0.5]:
			add_box("wood_dark", base + b * Vector3(float(sx) * w, h * 0.5, float(sz) * d), Vector3(0.09, h, 0.09))
	add_box("canvas_olive", base + b * Vector3(0.0, h + 0.04, 0.0), Vector3(w + 0.55, 0.05, d + 0.55), Vector3(4.0, yaw_deg, 2.0))


# ---- Cluster stories --------------------------------------------------------

func build_kind(kind: String) -> void:
	match kind:
		"checkpoint":
			_build_checkpoint()
		"field_kitchen":
			_build_field_kitchen()
		"aid_post":
			_build_aid_post()
		"supply_dump":
			_build_supply_dump()
		"mortar_pit":
			_build_mortar_pit()
		"aa_post":
			_build_aa_post()
		"artillery_pit":
			_build_artillery_pit()
		"bivouac":
			_build_bivouac()
		"farmstead":
			_build_farmstead()
		"ruined_farm":
			_build_ruined_farm()
		"glider_wreck":
			_build_glider_wreck()
		"convoy":
			_build_convoy()
		"roadside_shrine":
			_build_shrine()
		"bocage_gate":
			_build_bocage_gate()
		"dugout_trench":
			_build_dugout_trench()
		"wreck_truck":
			_build_wreck_truck()
		_:
			_build_checkpoint()
	if LivelinessRules.FLAG_ANCHOR_LOCAL.has(kind):
		var f: Vector2 = LivelinessRules.FLAG_ANCHOR_LOCAL[kind]
		meta["flag"] = Vector2(f.x, f.y)
	if LivelinessRules.SENTRY_ANCHOR_LOCAL.has(kind):
		var s: Vector2 = LivelinessRules.SENTRY_ANCHOR_LOCAL[kind]
		meta["sentry"] = Vector2(s.x, s.y)


func _build_checkpoint() -> void:
	# Sandbag chicane with a barrier boom, signpost, supply stack and brazier.
	_sandbag_wall(-1.35, 1.25, 3.1, 18.0, 3)
	_sandbag_wall(1.55, -1.15, 3.0, -16.0, 3)
	add_box("wood_dark", Vector3(-2.75, ground(-2.75, 0.1) + 1.05, 0.1), Vector3(0.16, 1.35, 0.16))
	add_box("wood_dark", Vector3(2.25, ground(2.25, -0.85) + 1.05, -0.85), Vector3(0.16, 1.35, 0.16))
	var gy_mid := ground(0.0, 0.0)
	add_box("wood_pale", Vector3(0.0, gy_mid + 1.02, -0.35), Vector3(4.95, 0.16, 0.13), Vector3(0.0, 0.0, 4.0))
	add_box("cloth_red", Vector3(0.0, gy_mid + 1.04, -0.34), Vector3(0.72, 0.18, 0.15), Vector3(0.0, 0.0, 4.0))
	add_collider_box(Vector3(0.0, gy_mid + 1.0, -0.35), Vector3(4.5, 0.24, 0.26))
	_road_sign(-3.5, -0.9, 24.0)
	add_box("wood_dark", Vector3(-3.2, ground(-3.2, -2.6) + 1.95, -2.6), Vector3(0.10, 3.9, 0.10))
	_crate_stack(2.95, 2.2, 1, 14.0)
	_barrels(3.3, -2.1, 2, 28.0)
	add_cylinder("charred", Transform3D(Basis.IDENTITY, Vector3(-1.9, ground(-1.9, -1.9) + 0.52, -1.9)), 0.35, 0.42, 0.46, 8)
	add_fire(-1.9, -1.9, 0.42, 0.62)


func _build_field_kitchen() -> void:
	_tent(-1.1, -0.9, 12.0, 3.2, 3.9, 2.25, "canvas_olive", true)
	# Field stove and chimney beside the tent.
	var gy := ground(1.65, 0.55)
	add_box("metal", Vector3(1.65, gy + 0.48, 0.55), Vector3(1.1, 0.95, 0.86), Vector3(0.0, -8.0, 0.0))
	add_box("metal_rust", Vector3(1.65, gy + 0.96, 0.55), Vector3(1.2, 0.10, 0.96), Vector3(0.0, -8.0, 0.0))
	add_cylinder("metal", Transform3D(Basis.IDENTITY, Vector3(1.9, gy + 2.25, 0.42)), 0.11, 0.11, 2.7, 8)
	add_cylinder("metal_rust", Transform3D(Basis.IDENTITY, Vector3(1.9, gy + 3.65, 0.42)), 0.22, 0.10, 0.28, 8)
	add_cylinder("metal", Transform3D(Basis.IDENTITY, Vector3(1.3, gy + 1.03, 0.68)), 0.26, 0.22, 0.22, 8)
	add_collider_box(Vector3(1.65, gy + 0.55, 0.55), Vector3(1.2, 1.1, 0.95), -8.0)
	# Mess table, benches and stacked rations.
	add_box("wood", Vector3(-0.1, ground(-0.1, 2.15) + 0.78, 2.15), Vector3(2.2, 0.12, 0.78), Vector3(0.0, 6.0, 0.0))
	for sx in [-0.86, 0.86]:
		add_box("wood_dark", Vector3(float(sx), ground(float(sx), 2.15) + 0.39, 2.15), Vector3(0.13, 0.78, 0.62))
		add_box("wood", Vector3(float(sx) * 1.02, ground(float(sx), 2.9) + 0.44, 2.9), Vector3(1.5, 0.10, 0.3))
		add_box("wood_dark", Vector3(float(sx), ground(float(sx), 2.9) + 0.22, 2.9), Vector3(0.12, 0.44, 0.34))
	add_collider_box(Vector3(-0.1, ground(0.0, 2.3) + 0.5, 2.3), Vector3(2.25, 1.0, 1.4), 6.0)
	_crate_stack(2.7, 2.9, 0, 24.0)
	_barrels(-3.0, 2.2, 2, 16.0)
	add_box("wood_dark", Vector3(2.9, ground(2.9, -3.0) + 1.95, -3.0), Vector3(0.10, 3.9, 0.10))
	add_fire(1.25, 0.72, 0.5, 0.72)
	add_light(1.4, 0.8, 0.9, 8.5, 1.2)
	add_smoke(1.9, 0.42, 12, 0.6, 3.9)


func _build_aid_post() -> void:
	_tent(-0.7, -0.4, 8.0, 3.3, 4.2, 2.32, "canvas_white", true)
	# Muted red cross on both long sides of the white canvas tent.
	for side_x in [-1.58, 1.58]:
		var gy_s := ground(side_x, -0.4) + 1.45
		add_box("cloth_red", Vector3(float(side_x), gy_s, -0.4), Vector3(0.06, 0.2, 0.72), Vector3(0.0, 8.0, 0.0))
		add_box("cloth_red", Vector3(float(side_x), gy_s, -0.4), Vector3(0.06, 0.72, 0.2), Vector3(0.0, 8.0, 0.0))
	# Stretcher, medical crates and lantern post.
	add_box("wood_dark", Vector3(2.8, ground(2.8, 1.4) + 0.34, 1.4), Vector3(0.10, 0.08, 2.05), Vector3(0.0, 22.0, 0.0))
	add_box("wood_dark", Vector3(2.3, ground(2.3, 1.65) + 0.34, 1.65), Vector3(0.10, 0.08, 2.05), Vector3(0.0, 22.0, 0.0))
	add_box("canvas", Vector3(2.55, ground(2.55, 1.52) + 0.39, 1.52), Vector3(0.52, 0.05, 1.86), Vector3(0.0, 22.0, 0.0))
	_crate_stack(2.5, -2.2, 3, -14.0)
	_barrels(-3.0, 2.0, 2, 0.0)
	add_box("wood_dark", Vector3(3.15, ground(3.15, -0.2) + 1.9, -0.2), Vector3(0.09, 3.8, 0.09))
	add_box("wood_dark", Vector3(3.15, ground(3.15, -0.2) + 3.55, -0.2), Vector3(0.55, 0.08, 0.08))
	add_box("charred", Vector3(2.9, ground(2.9, -0.2) + 3.28, -0.2), Vector3(0.18, 0.28, 0.18))
	add_fire(2.9, -0.2, 0.36, 0.65)
	add_light(2.85, -0.2, 0.78, 8.0, 3.0)


func _build_supply_dump() -> void:
	_crate_stack(-2.0, -0.6, 0, 8.0)
	_crate_stack(1.35, -1.5, 2, -12.0)
	_crate_stack(1.9, 1.7, 1, 24.0)
	_barrels(-1.8, 2.2, 3, 12.0)
	_barrels(3.1, -0.3, 2, 70.0)
	# Tarpaulin-covered pallet pile.
	var gy := ground(-0.1, 1.2)
	add_box("wood_dark", Vector3(-0.1, gy + 0.18, 1.2), Vector3(2.0, 0.14, 1.5), Vector3(0.0, -8.0, 0.0))
	add_prism("canvas_olive", Vector3(-0.1, gy + 0.26, 1.2), Vector3(1.9, 0.72, 1.42), Vector3(0.0, -8.0, 0.0))
	add_collider_box(Vector3(-0.1, gy + 0.56, 1.2), Vector3(2.05, 1.05, 1.55), -8.0)
	# Loose ammo crates and a lantern.
	for i in range(3):
		add_box("wood_pale", Vector3(-2.9 + float(i) * 0.55, ground(-2.6, -2.4) + 0.22, -2.4 + float(i % 2) * 0.36), Vector3(0.48, 0.42, 0.32), Vector3(0.0, float(i) * 22.0, 0.0))
	add_box("wood_dark", Vector3(3.3, ground(3.3, 2.5) + 1.9, 2.5), Vector3(0.09, 3.8, 0.09))
	add_box("charred", Vector3(3.3, ground(3.3, 2.5) + 3.43, 2.5), Vector3(0.18, 0.26, 0.18))
	add_fire(3.3, 2.5, 0.34, 0.65)
	add_light(3.25, 2.5, 0.72, 8.0, 2.95)


func _build_mortar_pit() -> void:
	_sandbag_wall(-1.65, 1.25, 2.9, 28.0, 3)
	_sandbag_wall(1.45, 1.35, 2.8, -24.0, 3)
	_sandbag_wall(0.0, -1.85, 3.0, 2.0, 2)
	_mortar(-0.1, 0.1, 18.0)
	_crate_stack(-2.9, -1.1, 1, 18.0)
	_barrels(2.75, -1.45, 2, 38.0)
	add_box("wood_pale", Vector3(1.1, ground(1.1, -2.3) + 0.0, -2.3), Vector3(0.8, 0.4, 0.5))
	add_collider_box(Vector3(1.1, ground(1.1, -2.3) + 0.2, -2.3), Vector3(0.8, 0.4, 0.5))


func _build_aa_post() -> void:
	_sandbag_wall(-1.75, 1.05, 3.1, 34.0, 3)
	_sandbag_wall(1.55, 1.25, 3.0, -28.0, 3)
	_sandbag_wall(0.0, -2.05, 3.2, 0.0, 2)
	var gy := ground(0.0, 0.1)
	add_cylinder("metal", Transform3D(Basis.IDENTITY, Vector3(0.0, gy + 0.32, 0.1)), 0.42, 0.32, 0.64, 8)
	add_box("metal_olive", Vector3(0.0, gy + 0.92, 0.1), Vector3(0.74, 0.62, 0.82), Vector3(0.0, 14.0, 0.0))
	for sx in [-0.26, 0.26]:
		var barrel_xf := Transform3D(Basis.from_euler(Vector3(deg_to_rad(-58.0), deg_to_rad(12.0), 0.0)), Vector3(float(sx), gy + 1.7, 0.62))
		add_cylinder("metal", barrel_xf, 0.075, 0.065, 1.8, 8)
	add_box("metal", Vector3(0.0, gy + 1.35, 0.18), Vector3(1.0, 0.5, 0.09), Vector3(0.0, 14.0, 0.0))
	add_box("metal_rust", Vector3(0.0, gy + 0.78, -0.58), Vector3(0.75, 0.36, 0.5), Vector3(0.0, 14.0, 0.0))
	add_collider_box(Vector3(0.0, gy + 0.95, 0.1), Vector3(1.15, 1.9, 1.35), 14.0)
	_camo_net(0.0, 0.45, 16.0, 3.4, 3.4, 2.55)
	_crate_stack(2.95, -1.35, 3, 12.0)
	_barrels(-2.85, -1.55, 2, 20.0)


func _build_artillery_pit() -> void:
	_sandbag_wall(-2.15, 0.35, 3.3, 74.0, 3)
	_sandbag_wall(2.15, 0.45, 3.3, 106.0, 3)
	_sandbag_wall(0.0, 2.45, 3.4, 2.0, 2)
	_artillery_gun(0.0, 0.25, 14.0)
	_camo_net(0.2, 0.7, 18.0, 4.4, 4.2, 2.7)
	_crate_stack(-3.0, -1.35, 2, 22.0)
	_crate_stack(2.95, -1.55, 1, -18.0)
	_barrels(1.05, -2.45, 2, 28.0)


func _build_bivouac() -> void:
	_tent(-1.75, -1.25, 16.0, 2.65, 3.3, 1.95, "canvas_olive", true)
	_tent(1.85, -1.45, -18.0, 2.55, 3.15, 1.88, "canvas", true)
	_campfire_stones(-0.05, 1.55)
	var gy := ground(0.0, 0.8)
	for sx in [-0.85, 0.85]:
		var log_xf := Transform3D(Basis(Vector3.UP, deg_to_rad(18.0 + float(sx) * 12.0)) * Basis(Vector3(0, 0, 1), PI * 0.5), Vector3(float(sx) * 1.0, gy + 0.19, 0.75))
		add_cylinder("wood_dark", log_xf, 0.18, 0.18, 1.5, 8)
	_crate_stack(3.05, 1.15, 3, 34.0)
	_barrels(-3.1, 2.1, 2, 12.0)
	# Rifle rack.
	add_box("wood_dark", Vector3(2.45, ground(2.45, 2.55) + 0.7, 2.55), Vector3(0.08, 1.4, 0.08))
	add_box("wood_dark", Vector3(3.25, ground(3.25, 2.55) + 0.7, 2.55), Vector3(0.08, 1.4, 0.08))
	add_box("wood", Vector3(2.85, ground(2.85, 2.55) + 1.28, 2.55), Vector3(1.0, 0.09, 0.09))
	for i in range(2):
		add_box("wood_dark", Vector3(2.65 + float(i) * 0.38, ground(2.65, 2.55) + 0.95, 2.55), Vector3(0.06, 1.15, 0.08), Vector3(0.0, 0.0, 9.0))
	add_box("wood_dark", Vector3(3.4, ground(3.4, -3.0) + 1.95, -3.0), Vector3(0.10, 3.9, 0.10))
	add_fire(-0.05, 1.55, 0.62, 0.28)
	add_light(-0.05, 1.35, 0.82, 7.8, 0.8)
	add_smoke(-0.05, 1.55, 10, 0.46, 0.55)


func _build_farmstead() -> void:
	_cart(-0.4, -0.3, 28.0, true)
	_haystack(2.95, -1.55, 1.0)
	_haystack(-3.1, -1.65, 0.86)
	_trough(2.35, 1.85, -12.0)
	_well(-2.45, 1.65)
	_scarecrow(4.15, 2.85, 18.0)
	_fence_line(-0.1, 3.35, 3.8, 4.0)
	_stone_wall(-3.3, -3.15, 2.6, 84.0, 1.05, 0.5, 0.0, true)
	_crate_stack(0.8, 2.65, 1, 16.0)
	_barrels(1.45, -2.85, 2, -24.0)
	# Small chicken coop with a plank ramp.
	add_box("wood_dark", Vector3(-0.9, ground(-0.9, -3.0) + 0.55, -3.0), Vector3(1.35, 0.9, 1.0), Vector3(0.0, 12.0, 0.0))
	add_prism("roof", Vector3(-0.9, ground(-0.9, -3.0) + 1.0, -3.0), Vector3(1.55, 0.48, 1.18), Vector3(0.0, 12.0, 0.0))
	add_box("wood", Vector3(-1.45, ground(-1.45, -2.1) + 0.28, -2.1), Vector3(0.5, 0.06, 1.05), Vector3(28.0, 12.0, 0.0))
	add_collider_box(Vector3(-0.9, ground(-0.9, -3.0) + 0.56, -3.0), Vector3(1.4, 1.1, 1.05), 12.0)


func _build_ruined_farm() -> void:
	# Standing gable wall and broken flank walls around a burned-out farmhouse.
	var gy := ground(0.0, -0.8)
	add_box("brick", Vector3(0.0, gy + 1.45, -1.65), Vector3(4.8, 2.9, 0.48), Vector3(0.0, 4.0, 0.0))
	add_prism("brick", Vector3(0.0, gy + 2.9, -1.65), Vector3(4.8, 1.55, 0.48), Vector3(0.0, 4.0, 0.0))
	add_box("plaster", Vector3(1.15, gy + 1.55, -1.48), Vector3(1.5, 1.55, 0.10), Vector3(0.0, 4.0, 0.0))
	add_collider_box(Vector3(0.0, gy + 1.45, -1.65), Vector3(4.85, 2.95, 0.6), 4.0)
	_stone_wall(-2.45, 0.1, 2.6, 88.0, 2.15, 0.52, 0.0, true)
	_stone_wall(2.5, 0.55, 2.3, 84.0, 1.55, 0.5, 0.0, true)
	# Charred roof timbers and collapsed rafters.
	add_box("charred", Vector3(0.35, gy + 0.62, 0.35), Vector3(0.18, 0.18, 3.55), Vector3(12.0, 28.0, 4.0))
	add_box("charred", Vector3(-0.75, gy + 0.48, 0.62), Vector3(0.16, 0.16, 2.75), Vector3(8.0, -36.0, 0.0))
	add_box("charred", Vector3(1.35, gy + 0.42, 0.15), Vector3(3.3, 0.18, 0.18), Vector3(0.0, 26.0, 9.0))
	add_box("charred", Vector3(-0.2, gy + 1.05, -1.2), Vector3(0.15, 2.25, 0.15), Vector3(0.0, 8.0, 12.0))
	_rubble(0.55, 0.95, 2.5, 7, true)
	_rubble(-1.85, 1.45, 1.5, 4, false)
	_barrels(-3.15, -1.85, 2, 24.0)
	_crate_stack(3.25, -1.35, 3, 12.0)
	add_fire(0.5, 0.9, 0.48, 0.35)
	add_smoke(0.35, 0.65, 14, 0.7, 0.9)


func _build_glider_wreck() -> void:
	_glider(-0.7, 0.0, 22.0)
	# Scattered cargo and broken crates spilled from the wreck.
	_crate_stack(4.4, -2.6, 1, 36.0)
	_crate_stack(4.9, 2.6, 3, -24.0)
	_barrels(5.4, 0.4, 2, 12.0)
	_rubble(-3.5, 3.0, 2.0, 5, false)
	_rubble(2.2, -3.8, 1.5, 4, false)
	add_box("canvas_olive", Vector3(2.6, ground(2.6, -2.7) + 0.14, -2.7), Vector3(2.2, 0.06, 1.35), Vector3(4.0, 34.0, 8.0))
	add_box("wood_dark", Vector3(-3.8, ground(-3.8, -2.3) + 0.12, -2.3), Vector3(1.7, 0.1, 0.22), Vector3(0.0, 58.0, 12.0))
	add_collider_box(Vector3(4.4, ground(4.4, -2.6) + 0.55, -2.6), Vector3(1.9, 1.0, 1.6), 36.0)
	add_fire(2.6, 0.8, 0.42, 0.4)
	add_smoke(3.3, 0.5, 12, 0.6, 0.8)


func _build_convoy() -> void:
	var gy := ground(0.0, 0.0)
	_truck(-1.55, -2.35, 8.0, 0.0, "canvas_olive", true, "metal_olive")
	_truck(1.65, 2.25, -14.0, 11.0, "canvas", false, "metal")
	_crate_stack(3.2, -1.0, 1, 28.0)
	_crate_stack(-3.1, 1.45, 3, -16.0)
	_barrels(0.45, 0.15, 3, 18.0)
	_rubble(-2.5, 4.0, 1.6, 4, true)
	add_box("wood_dark", Vector3(0.7, gy + 0.35, -0.8), Vector3(0.85, 0.5, 0.7), Vector3(0.0, 26.0, 12.0))
	if variant % 2 == 0:
		add_fire(1.65, 1.5, 0.42, 0.55)
		add_smoke(1.65, 1.6, 12, 0.6, 1.0)
	else:
		add_smoke(0.6, 0.4, 10, 0.5, 0.9)


func _build_shrine() -> void:
	var gy := ground(0.0, 0.0)
	# Stone plinth, weathered cross, low kerb wall and candle box.
	add_box("stone", Vector3(0.0, gy + 0.32, 0.0), Vector3(1.25, 0.64, 1.25), Vector3(0.0, 12.0, 0.0))
	add_box("stone_dark", Vector3(0.0, gy + 0.68, 0.0), Vector3(1.02, 0.12, 1.02), Vector3(0.0, 12.0, 0.0))
	add_box("stone", Vector3(0.0, gy + 1.75, 0.0), Vector3(0.28, 2.15, 0.28), Vector3(0.0, 12.0, 0.0))
	add_box("stone", Vector3(0.0, gy + 2.08, 0.0), Vector3(1.22, 0.26, 0.26), Vector3(0.0, 12.0, 0.0))
	add_box("metal_rust", Vector3(0.0, gy + 2.08, 0.17), Vector3(0.22, 0.3, 0.05), Vector3(0.0, 12.0, 0.0))
	add_collider_box(Vector3(0.0, gy + 0.66, 0.0), Vector3(1.3, 1.32, 1.3), 12.0)
	_stone_wall(-0.35, 1.65, 2.5, 8.0, 0.62, 0.42)
	_stone_wall(2.6, -0.35, 2.2, 84.0, 0.55, 0.4, 0.0, true)
	for i in range(3):
		add_box("plaster", Vector3(0.82 + float(i) * 0.28, gy + 0.28, 0.46 + float(i % 2) * 0.14), Vector3(0.22, 0.36, 0.2), Vector3(0.0, 18.0 + float(i) * 16.0, 0.0))
	# Patch of muted wildflowers.
	for i in range(6):
		var ang := float(i) * 1.13
		var rr := 1.35 + float(i % 3) * 0.36
		add_box("foliage", Vector3(cos(ang) * rr, gy + 0.13, sin(ang) * rr), Vector3(0.26, 0.24, 0.24), Vector3(0.0, rad_to_deg(ang), 0.0))


func _build_bocage_gate() -> void:
	# Stone wall stubs, open timber field gate and a dark hedgerow plug.
	_stone_wall(-2.65, 0.15, 2.6, 88.0, 1.12, 0.54, 0.0, true)
	_stone_wall(2.75, 0.15, 2.5, 92.0, 1.12, 0.54, 0.0, true)
	for sx in [-1.18, 1.18]:
		add_box("wood_dark", Vector3(float(sx), ground(float(sx), 0.1) + 0.95, 0.1), Vector3(0.22, 1.9, 0.22))
		add_collider_cyl(Vector3(float(sx), ground(float(sx), 0.1) + 0.95, 0.1), 0.16, 1.9)
	# Gate leaf swung open.
	var gate_base := Vector3(1.12, ground(1.12, 0.15), 0.1)
	var gb := Basis(Vector3.UP, deg_to_rad(72.0))
	for rail in [0.42, 0.94, 1.44]:
		add_box("wood", gate_base + gb * Vector3(0.0, float(rail), 0.98), Vector3(0.10, 0.13, 1.95), Vector3(0.0, 72.0, 0.0))
	for post_z in [0.22, 1.72]:
		add_box("wood_dark", gate_base + gb * Vector3(0.0, 0.95, float(post_z)), Vector3(0.12, 1.35, 0.12), Vector3(0.0, 72.0, 0.0))
	add_box("wood", gate_base + gb * Vector3(0.0, 0.95, 0.98), Vector3(0.09, 0.11, 2.05), Vector3(38.0, 72.0, 0.0))
	add_collider_box(gate_base + gb * Vector3(0.0, 0.8, 0.95), Vector3(0.32, 1.55, 2.0), 72.0)
	# Hedgerow mass flanking the wall stubs.
	for i in range(3):
		var hz := -0.55 + float(i) * 0.55
		add_sphere("foliage", Vector3(-3.05, ground(-3.05, hz) + 1.0, hz), Vector3(0.85, 1.0, 0.9), 7, 3, 14.0)
		add_sphere("foliage", Vector3(3.05, ground(3.05, hz) + 0.98, hz), Vector3(0.85, 0.98, 0.88), 7, 3, -18.0)
	_road_sign(-0.1, -2.35, 8.0)
	for i in range(2):
		add_cylinder("barrel_metal", Transform3D(Basis.IDENTITY, Vector3(2.1 + float(i) * 0.42, ground(2.1, 2.1) + 0.36, 2.1)), 0.19, 0.19, 0.62, 8)
	add_collider_box(Vector3(3.05, ground(3.05, -0.3) + 0.95, -0.3), Vector3(1.5, 1.8, 1.6), 0.0)
	_rubble(0.1, 2.1, 1.1, 3, false)


func _build_dugout_trench() -> void:
	# Low earth parapet with timber revetment, sandbag fire step and a light MG.
	var gy := ground(0.0, -0.6)
	add_box("earth", Vector3(-1.35, gy + 0.34, -0.9), Vector3(3.3, 0.68, 0.85), Vector3(0.0, 16.0, 0.0))
	add_box("earth", Vector3(1.55, gy + 0.32, -0.45), Vector3(3.0, 0.64, 0.82), Vector3(0.0, -14.0, 0.0))
	add_box("wood_dark", Vector3(-1.2, gy + 0.42, 0.05), Vector3(2.7, 0.16, 0.22), Vector3(0.0, 16.0, 0.0))
	add_box("wood_dark", Vector3(1.35, gy + 0.38, 0.42), Vector3(2.5, 0.16, 0.22), Vector3(0.0, -14.0, 0.0))
	add_collider_box(Vector3(-1.35, gy + 0.34, -0.9), Vector3(3.3, 0.7, 0.85), 16.0)
	add_collider_box(Vector3(1.55, gy + 0.32, -0.45), Vector3(3.0, 0.66, 0.82), -14.0)
	_sandbag_wall(0.05, 0.75, 2.75, -2.0, 2)
	# Tripod machine-gun position.
	var mg_gy := ground(0.1, 0.25)
	var base := Vector3(0.1, mg_gy, 0.25)
	add_box("metal", base + Vector3(0.0, 0.95, 0.0), Vector3(0.16, 0.16, 1.15), Vector3(-4.0, 14.0, 0.0))
	add_cylinder("metal", Transform3D(Basis.from_euler(Vector3(deg_to_rad(88.0), deg_to_rad(14.0), 0.0)), base + Vector3(0.1, 0.98, 0.62)), 0.045, 0.04, 0.82, 6)
	for leg in range(3):
		var ang := TAU * float(leg) / 3.0 + 0.4
		add_box("metal_olive", base + Vector3(cos(ang) * 0.24, 0.42, sin(ang) * 0.24), Vector3(0.06, 0.86, 0.06), Vector3(sin(ang) * 24.0, rad_to_deg(ang), cos(ang) * 24.0))
	_crate_stack(-3.15, 1.65, 1, 18.0)
	_barrels(2.85, 1.65, 2, -22.0)
	_rubble(-2.6, -2.35, 1.3, 4, true)


func _build_wreck_truck() -> void:
	var tilt := 13.0 if variant % 2 == 0 else -11.0
	_truck(-0.2, 0.0, 24.0, tilt, "canvas_olive", false, "metal_olive")
	_crate_stack(3.0, -1.75, 1, 36.0)
	_barrels(2.7, 1.95, 2, -12.0)
	_rubble(-2.6, 2.0, 1.6, 4, true)
	add_box("canvas_olive", Vector3(-1.9, ground(-1.9, 2.75) + 0.12, 2.75), Vector3(2.1, 0.06, 1.45), Vector3(2.0, 20.0, 6.0))
	if variant % 2 == 0:
		add_smoke(0.2, -0.2, 12, 0.6, 1.15)
		add_fire(0.2, 0.0, 0.42, 0.55)
