class_name WorldAssetLibrary
extends RefCounted

## Local CC0 environment asset catalogue and loader for the shared 1 km map.
##
## Reads game/assets/environment/manifests/environment_assets.json, resolves
## local PBR textures and glTF models, assembles single multi-surface meshes
## for MultiMesh scatter, and always falls back cleanly when an asset, map or
## manifest entry is missing. No network access or external runtime dependency.

const ENV_ROOT := "res://game/assets/environment/"
const MANIFEST_PATH := "res://game/assets/environment/manifests/environment_assets.json"
const MAP_KINDS: Array[String] = ["albedo", "normal", "roughness", "ao"]

static var _manifest: Dictionary = {}
static var _manifest_loaded := false
static var _texture_cache: Dictionary = {}
static var _map_set_cache: Dictionary = {}
static var _scene_cache: Dictionary = {}
static var _mesh_cache: Dictionary = {}
static var _scatter_mesh_cache: Dictionary = {}
static var _scatter_material_cache: Dictionary = {}
static var _resolve_cache: Dictionary = {}


static func reset_cache() -> void:
	_manifest = {}
	_manifest_loaded = false
	_texture_cache.clear()
	_map_set_cache.clear()
	_scene_cache.clear()
	_mesh_cache.clear()
	_scatter_mesh_cache.clear()
	_scatter_material_cache.clear()
	_resolve_cache.clear()


static func manifest() -> Dictionary:
	if _manifest_loaded:
		return _manifest
	_manifest_loaded = true
	_manifest = {}
	if not FileAccess.file_exists(MANIFEST_PATH):
		return _manifest
	var text := FileAccess.get_file_as_string(MANIFEST_PATH)
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		_manifest = parsed as Dictionary
	return _manifest


static func manifest_loaded() -> bool:
	return not manifest().is_empty()


static func resolve_path(repo_relative_path: String) -> String:
	if repo_relative_path == "":
		return ""
	if repo_relative_path.begins_with("res://"):
		return repo_relative_path
	if _resolve_cache.has(repo_relative_path):
		return str(_resolve_cache[repo_relative_path])
	var normalized := repo_relative_path.replace("\\", "/")
	while normalized.begins_with("./"):
		normalized = normalized.substr(2)
	var resolved := "res://" + normalized
	_resolve_cache[repo_relative_path] = resolved
	return resolved


static func _array(key: String) -> Array:
	var raw: Variant = manifest().get(key, [])
	if raw is Array:
		return raw as Array
	return []


static func texture_count() -> int:
	return _array("textures").size()


static func model_count() -> int:
	return _array("models").size()


static func texture_roles() -> Array[String]:
	var roles: Array[String] = []
	var raw: Variant = manifest().get("texture_roles", {})
	if raw is Dictionary:
		var keys: Array = (raw as Dictionary).keys()
		keys.sort()
		for key in keys:
			roles.append(str(key))
	for entry in _array("textures"):
		if entry is Dictionary:
			var role := str((entry as Dictionary).get("role", ""))
			if role != "" and not roles.has(role):
				roles.append(role)
	roles.sort()
	return roles


static func texture_entry_for_role(role: String) -> Dictionary:
	for entry in _array("textures"):
		if entry is Dictionary and str((entry as Dictionary).get("role", "")) == role:
			return entry as Dictionary
	return {}


static func texture_entry(asset_id: String) -> Dictionary:
	for entry in _array("textures"):
		if entry is Dictionary and str((entry as Dictionary).get("id", "")) == asset_id:
			return entry as Dictionary
	return {}


static func model_entry(model_id: String) -> Dictionary:
	for entry in _array("models"):
		if entry is Dictionary and str((entry as Dictionary).get("id", "")) == model_id:
			return entry as Dictionary
	return {}


static func model_ids() -> Array[String]:
	var ids: Array[String] = []
	for entry in _array("models"):
		if entry is Dictionary:
			var id := str((entry as Dictionary).get("id", ""))
			if id != "" and not ids.has(id):
				ids.append(id)
	ids.sort()
	return ids


static func models_for_category(category: String) -> Array[String]:
	var ids: Array[String] = []
	for entry in _array("models"):
		if entry is Dictionary and str((entry as Dictionary).get("category", "")) == category:
			var id := str((entry as Dictionary).get("id", ""))
			if id != "" and not ids.has(id):
				ids.append(id)
	ids.sort()
	return ids


static func texture_path_for_role(role: String, map_kind: String = "albedo") -> String:
	var entry := texture_entry_for_role(role)
	if entry.is_empty():
		return ""
	var maps: Variant = entry.get("maps", {})
	if not (maps is Dictionary):
		return ""
	var info: Variant = (maps as Dictionary).get(map_kind, {})
	if not (info is Dictionary):
		return ""
	return resolve_path(str((info as Dictionary).get("path", "")))


static func has_role_maps(role: String) -> bool:
	for kind in MAP_KINDS:
		var path := texture_path_for_role(role, kind)
		if path == "" or not ResourceLoader.exists(path):
			return false
	return true


static func load_role_texture(role: String, map_kind: String = "albedo") -> Texture2D:
	var cache_key := "%s|%s" % [role, map_kind]
	if _texture_cache.has(cache_key):
		return _texture_cache[cache_key] as Texture2D
	var path := texture_path_for_role(role, map_kind)
	var tex: Texture2D = null
	if path != "" and ResourceLoader.exists(path):
		var res: Variant = load(path)
		if res is Texture2D:
			tex = res as Texture2D
	_texture_cache[cache_key] = tex
	return tex


static func map_set_for_role(role: String) -> Dictionary:
	if _map_set_cache.has(role):
		return _map_set_cache[role] as Dictionary
	var result := {
		"albedo": load_role_texture(role, "albedo"),
		"normal": load_role_texture(role, "normal"),
		"roughness": load_role_texture(role, "roughness"),
		"ao": load_role_texture(role, "ao"),
		"metallic": load_role_texture(role, "metallic"),
	}
	result["complete"] = result["albedo"] != null and result["normal"] != null and result["roughness"] != null and result["ao"] != null
	_map_set_cache[role] = result
	return result


static func role_for_world_texture(tex_key: String) -> String:
	var raw: Variant = manifest().get("world_texture_roles", {})
	if raw is Dictionary and (raw as Dictionary).has(tex_key):
		return str((raw as Dictionary)[tex_key])
	return ""


static func load_model_scene(model_id: String) -> PackedScene:
	var entry := model_entry(model_id)
	if entry.is_empty():
		return null
	var res_path := resolve_path(str(entry.get("entry", "")))
	if res_path == "" or not ResourceLoader.exists(res_path):
		return null
	if _scene_cache.has(res_path):
		return _scene_cache[res_path] as PackedScene
	var packed: PackedScene = null
	var res: Variant = load(res_path)
	if res is PackedScene:
		packed = res as PackedScene
	_scene_cache[res_path] = packed
	return packed


static func _hex_color(hex: String, fallback: Color = Color.WHITE) -> Color:
	if hex == "" or not hex.is_valid_html_color():
		return fallback
	return Color.html(hex)


static func palette() -> Dictionary:
	var raw: Variant = manifest().get("palette", {})
	if raw is Dictionary:
		return raw as Dictionary
	return {}


static func palette_color(role: String) -> Color:
	var colors := palette()
	if colors.has(role):
		return _hex_color(str(colors[role]), Color(0.5, 0.5, 0.45, 1.0))
	return Color(0.5, 0.5, 0.45, 1.0)


static func sector_theme(profile: String) -> Dictionary:
	var raw: Variant = manifest().get("sector_themes", {})
	if raw is Dictionary:
		var themes := raw as Dictionary
		if themes.has(profile) and themes[profile] is Dictionary:
			return themes[profile] as Dictionary
	return {}


static func asset_summary() -> Dictionary:
	var texture_total := 0
	for entry in _array("textures"):
		if entry is Dictionary:
			var maps: Variant = (entry as Dictionary).get("maps", {})
			if maps is Dictionary:
				for info in (maps as Dictionary).values():
					if info is Dictionary:
						texture_total += int((info as Dictionary).get("bytes", 0))
	var model_total := 0
	for entry in _array("models"):
		if entry is Dictionary:
			var files: Variant = (entry as Dictionary).get("files", [])
			if files is Array:
				for info in files as Array:
					if info is Dictionary:
						model_total += int((info as Dictionary).get("bytes", 0))
	return {
		"texture_count": texture_count(),
		"model_count": model_count(),
		"texture_bytes": texture_total,
		"model_bytes": model_total,
		"total_bytes": texture_total + model_total,
		"license_policy": str(manifest().get("license_policy", "")),
		"budget_bytes": int(((manifest().get("budget", {}) as Dictionary).get("max_total_bytes", 0) if manifest().get("budget", {}) is Dictionary else 0)),
	}


static func _part_aabb(mesh: Mesh, xf: Transform3D) -> AABB:
	# Compute exact bounds from transformed vertices: transforming the mesh AABB
	# corners inflates bounds for rotated meshes (e.g. Poly Haven sapling parts).
	var out := AABB()
	var first := true
	for surf in range(mesh.get_surface_count()):
		var arrays: Array = mesh.surface_get_arrays(surf)
		if arrays.is_empty():
			continue
		var raw_verts: Variant = arrays[Mesh.ARRAY_VERTEX]
		if not (raw_verts is PackedVector3Array):
			continue
		for vertex in raw_verts as PackedVector3Array:
			var world_corner := xf * vertex
			if first:
				out = AABB(world_corner, Vector3.ZERO)
				first = false
			else:
				out = out.expand(world_corner)
	return out


static func _collect_parts(node: Node, parent_xf: Transform3D, out: Array) -> void:
	var local_xf := parent_xf
	if node is Node3D:
		local_xf = parent_xf * (node as Node3D).transform
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			out.append({
				"mesh": mi.mesh,
				"transform": local_xf,
				"aabb": _part_aabb(mi.mesh, local_xf),
			})
	for child in node.get_children():
		_collect_parts(child, local_xf, out)


static func _combine_parts(parts: Array, norm_xf: Transform3D, tint: Color) -> ArrayMesh:
	var out_mesh := ArrayMesh.new()
	for raw_part in parts:
		var part := raw_part as Dictionary
		var mesh := part.get("mesh") as Mesh
		if mesh == null:
			continue
		var full_xf: Transform3D = norm_xf * (part.get("transform", Transform3D.IDENTITY) as Transform3D)
		var basis := full_xf.basis
		for surf in range(mesh.get_surface_count()):
			var arrays: Array = mesh.surface_get_arrays(surf)
			if arrays.is_empty():
				continue
			var raw_verts: Variant = arrays[Mesh.ARRAY_VERTEX]
			if not (raw_verts is PackedVector3Array):
				continue
			var verts := raw_verts as PackedVector3Array
			for i in range(verts.size()):
				verts[i] = full_xf * verts[i]
			arrays[Mesh.ARRAY_VERTEX] = verts
			var raw_normals: Variant = arrays[Mesh.ARRAY_NORMAL]
			if raw_normals is PackedVector3Array:
				var normals := raw_normals as PackedVector3Array
				for i in range(normals.size()):
					var n := basis * normals[i]
					normals[i] = n.normalized() if n.length_squared() > 1.0e-10 else Vector3.UP
				arrays[Mesh.ARRAY_NORMAL] = normals
			var raw_tangents: Variant = arrays[Mesh.ARRAY_TANGENT]
			if raw_tangents is PackedFloat32Array:
				var tangents := raw_tangents as PackedFloat32Array
				var tangent_count := tangents.size() / 4
				for i in range(tangent_count):
					var t := Vector3(tangents[i * 4], tangents[i * 4 + 1], tangents[i * 4 + 2])
					var wt := basis * t
					wt = wt.normalized() if wt.length_squared() > 1.0e-10 else Vector3.RIGHT
					tangents[i * 4] = wt.x
					tangents[i * 4 + 1] = wt.y
					tangents[i * 4 + 2] = wt.z
				arrays[Mesh.ARRAY_TANGENT] = tangents
			out_mesh.add_surface_from_arrays(mesh.surface_get_primitive_type(surf), arrays)
			var new_index := out_mesh.get_surface_count() - 1
			var source_mat: Material = mesh.surface_get_material(surf)
			if source_mat is StandardMaterial3D:
				var tuned := (source_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
				var base := tuned.albedo_color
				tuned.albedo_color = Color(base.r * tint.r, base.g * tint.g, base.b * tint.b, base.a)
				tuned.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
				out_mesh.surface_set_material(new_index, tuned)
			elif source_mat != null:
				out_mesh.surface_set_material(new_index, source_mat)
			else:
				var fallback := StandardMaterial3D.new()
				fallback.albedo_color = tint
				fallback.roughness = 0.92
				out_mesh.surface_set_material(new_index, fallback)
	return out_mesh


static func model_mesh(model_id: String) -> ArrayMesh:
	if _mesh_cache.has(model_id):
		return _mesh_cache[model_id] as ArrayMesh
	_mesh_cache[model_id] = null
	var entry := model_entry(model_id)
	if entry.is_empty():
		return null
	var packed := load_model_scene(model_id)
	if packed == null:
		return null
	var instance: Node = packed.instantiate()
	if instance == null:
		return null
	var parts: Array = []
	_collect_parts(instance, Transform3D.IDENTITY, parts)
	instance.free()
	if parts.is_empty():
		return null
	var selected: Array = []
	if str(entry.get("assembly", "largest")) == "merge":
		selected = parts
	else:
		var best := -1.0
		var best_part: Dictionary = {}
		for raw_part in parts:
			var part := raw_part as Dictionary
			var aabb: AABB = part.get("aabb", AABB())
			var diagonal := aabb.size.length()
			if diagonal > best:
				best = diagonal
				best_part = part
		if not best_part.is_empty():
			selected.append(best_part)
	if selected.is_empty():
		return null
	var combined := AABB()
	var first := true
	for raw_part in selected:
		var aabb: AABB = (raw_part as Dictionary).get("aabb", AABB())
		if first:
			combined = aabb
			first = false
		else:
			combined = combined.merge(aabb)
	var height := combined.size.y
	if height <= 0.0001:
		return null
	var target_height := float(entry.get("target_height_m", 1.0))
	if target_height <= 0.0001:
		target_height = height
	var scale_factor := target_height / height
	var center_x := combined.position.x + combined.size.x * 0.5
	var center_z := combined.position.z + combined.size.z * 0.5
	var norm_xf := Transform3D(
		Basis.IDENTITY.scaled(Vector3(scale_factor, scale_factor, scale_factor)),
		Vector3(-center_x * scale_factor, -combined.position.y * scale_factor, -center_z * scale_factor)
	)
	var tint := _hex_color(str(entry.get("material_tint", "#ffffff")), Color.WHITE)
	var mesh := _combine_parts(selected, norm_xf, tint)
	if mesh.get_surface_count() <= 0:
		return null
	_mesh_cache[model_id] = mesh
	return mesh


static func model_collider_type(model_id: String) -> String:
	var entry := model_entry(model_id)
	if entry.is_empty():
		return "none"
	return str(entry.get("collider", "none"))


static func _scatter_material(role: String, tint: Color) -> StandardMaterial3D:
	var key := "%s|%s" % [role, tint.to_html(true)]
	if _scatter_material_cache.has(key):
		return _scatter_material_cache[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = 0.92
	mat.metallic = 0.0
	var maps := map_set_for_role(role)
	var albedo: Variant = maps.get("albedo", null)
	if albedo is Texture2D:
		mat.albedo_texture = albedo as Texture2D
		mat.albedo_color = tint.lerp(Color(0.94, 0.93, 0.89, 1.0), 0.76)
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		mat.uv1_scale = Vector3(1.6, 1.6, 1.6)
		var rough: Variant = maps.get("roughness", null)
		if rough is Texture2D:
			mat.roughness_texture = rough as Texture2D
			mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		var ao: Variant = maps.get("ao", null)
		if ao is Texture2D:
			mat.ao_enabled = true
			mat.ao_texture = ao as Texture2D
			mat.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
			mat.ao_light_affect = 0.28
	_scatter_material_cache[key] = mat
	return mat


static func _scatter_tint(category: String) -> Color:
	var pal := palette()
	match category:
		"tree", "shrub", "fern", "grass_clump", "ground_cover":
			var foliage := _hex_color(str(pal.get("foliage", "#454f38")), Color(0.27, 0.31, 0.22, 1.0))
			return foliage.darkened(0.08)
		"rock", "boulder":
			var rock := _hex_color(str(pal.get("rock", "#5d574d")), Color(0.36, 0.34, 0.30, 1.0))
			return rock.lerp(Color(0.42, 0.40, 0.37, 1.0), 0.25)
		"deadwood", "crate", "barrel", "prop":
			var wood := _hex_color(str(pal.get("wood", "#5c4e3d")), Color(0.36, 0.31, 0.24, 1.0))
			return wood.lerp(Color(0.42, 0.36, 0.28, 1.0), 0.25)
		"lantern":
			return _hex_color(str(pal.get("metal", "#555a58")), Color(0.33, 0.35, 0.34, 1.0))
		_:
			return _hex_color(str(pal.get("dirt", "#6a5c48")), Color(0.42, 0.36, 0.28, 1.0))


static func _scatter_role(category: String) -> String:
	match category:
		"tree", "shrub", "fern", "ground_cover":
			return "forest_floor"
		"grass_clump":
			return "grass"
		"rock", "boulder":
			return "rock"
		"deadwood", "crate", "barrel", "prop":
			return "wood"
		"lantern":
			return "metal"
		_:
			return "wood"


static func _scatter_part(mesh: PrimitiveMesh, mat: Material, pos: Vector3, scale_v: Vector3 = Vector3.ONE, rot: Vector3 = Vector3.ZERO) -> Dictionary:
	var arrays := mesh.get_mesh_arrays()
	var surface := ArrayMesh.new()
	surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	surface.surface_set_material(0, mat)
	return {
		"mesh": surface,
		"transform": Transform3D(Basis.from_euler(rot).scaled(scale_v), pos),
	}


static func _scatter_cylinder(top_radius: float, bottom_radius: float, height: float, segments: int = 6, rings: int = 1) -> CylinderMesh:
	var cyl := CylinderMesh.new()
	cyl.top_radius = top_radius
	cyl.bottom_radius = bottom_radius
	cyl.height = height
	cyl.radial_segments = segments
	cyl.rings = rings
	return cyl


static func _scatter_sphere(segments: int = 6, rings: int = 3) -> SphereMesh:
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	sphere.radial_segments = segments
	sphere.rings = rings
	return sphere


static func _build_scatter_parts(model_id: String, category: String, mat: Material) -> Array:
	var entry := model_entry(model_id)
	var h := maxf(0.16, float(entry.get("target_height_m", 1.0)))
	var parts: Array = []
	match category:
		"tree":
			var radius := h * 0.27
			parts.append(_scatter_part(_scatter_cylinder(radius * 0.12, radius * 0.20, h * 0.42, 6), mat, Vector3(0.0, h * 0.21, 0.0)))
			for level in range(3):
				var lv := float(level)
				var cone_h := h * (0.44 - lv * 0.07)
				var cone_r := radius * (1.0 - lv * 0.24)
				var base_y := h * (0.28 + lv * 0.21)
				parts.append(_scatter_part(_scatter_cylinder(0.02, cone_r, cone_h, 8), mat, Vector3(0.0, base_y + cone_h * 0.5, 0.0), Vector3.ONE, Vector3(0.0, lv * 0.8, 0.0)))
		"shrub":
			var blobs := [
				[Vector3(0.0, h * 0.46, 0.0), h * 0.82],
				[Vector3(h * 0.24, h * 0.32, h * 0.10), h * 0.52],
				[Vector3(-h * 0.22, h * 0.30, -h * 0.13), h * 0.48],
			]
			for blob in blobs:
				var bp: Vector3 = blob[0]
				var bd := float(blob[1])
				parts.append(_scatter_part(_scatter_sphere(6, 3), mat, bp, Vector3(bd, bd * 0.92, bd)))
		"fern":
			for i in range(3):
				var ang := float(i) * TAU / 3.0
				var off := Vector3(cos(ang) * h * 0.26, h * 0.16, sin(ang) * h * 0.26)
				parts.append(_scatter_part(_scatter_sphere(5, 2), mat, off, Vector3(h * 0.85, h * 0.30, h * 0.70), Vector3(0.0, ang, 0.25)))
		"grass_clump":
			for i in range(2):
				var gx := (float(i) - 0.5) * h * 0.28
				parts.append(_scatter_part(_scatter_cylinder(0.015, h * 0.34, h, 5), mat, Vector3(gx, h * 0.5, 0.0), Vector3.ONE, Vector3(0.0, float(i) * 1.3, 0.16 if i == 0 else -0.14)))
		"ground_cover":
			parts.append(_scatter_part(_scatter_cylinder(h * 1.8, h * 2.25, h * 0.42, 8), mat, Vector3(0.0, h * 0.21, 0.0)))
			parts.append(_scatter_part(_scatter_cylinder(h * 1.1, h * 1.5, h * 0.34, 7), mat, Vector3(h * 0.9, h * 0.17, h * 0.4)))
		"rock", "boulder":
			var rw := h * (1.18 if category == "boulder" else 1.05)
			parts.append(_scatter_part(_scatter_sphere(7, 3), mat, Vector3(0.0, h * 0.42, 0.0), Vector3(rw, h * 1.02, h * 0.92), Vector3(0.0, h, 0.0)))
			parts.append(_scatter_part(_scatter_sphere(6, 2), mat, Vector3(rw * 0.28, h * 0.26, h * 0.10), Vector3(rw * 0.58, h * 0.56, h * 0.54), Vector3(0.3, 1.1, 0.0)))
		"deadwood":
			parts.append(_scatter_part(_scatter_cylinder(h * 0.09, h * 0.16, h * 0.86, 6), mat, Vector3(0.0, h * 0.43, 0.0), Vector3.ONE, Vector3(0.0, 0.0, 0.10)))
			parts.append(_scatter_part(_scatter_cylinder(h * 0.035, h * 0.06, h * 0.48, 5), mat, Vector3(h * 0.22, h * 0.58, h * 0.05), Vector3.ONE, Vector3(0.2, 0.0, -0.95)))
			parts.append(_scatter_part(_scatter_cylinder(h * 0.03, h * 0.05, h * 0.34, 5), mat, Vector3(-h * 0.16, h * 0.42, -h * 0.04), Vector3.ONE, Vector3(-0.3, 0.0, 1.05)))
		"crate":
			var crate := BoxMesh.new()
			crate.size = Vector3(h * 1.45, h, h * 1.10)
			parts.append(_scatter_part(crate, mat, Vector3(0.0, h * 0.5, 0.0)))
			var lid := BoxMesh.new()
			lid.size = Vector3(h * 1.5, h * 0.10, h * 1.15)
			parts.append(_scatter_part(lid, mat, Vector3(0.0, h * 1.0, 0.0)))
		"barrel":
			parts.append(_scatter_part(_scatter_cylinder(h * 0.34, h * 0.37, h, 8), mat, Vector3(0.0, h * 0.5, 0.0)))
			for band_y in [h * 0.24, h * 0.76]:
				parts.append(_scatter_part(_scatter_cylinder(h * 0.375, h * 0.375, h * 0.07, 8), mat, Vector3(0.0, float(band_y), 0.0)))
		"prop":
			var rail_w := maxf(0.34, h * 0.24)
			for side in [-1.0, 1.0]:
				var rail := BoxMesh.new()
				rail.size = Vector3(h * 0.025, h, h * 0.03)
				parts.append(_scatter_part(rail, mat, Vector3(float(side) * rail_w * 0.5, h * 0.5, 0.0)))
			for rung in range(5):
				var rung_mesh := BoxMesh.new()
				rung_mesh.size = Vector3(rail_w, h * 0.022, h * 0.028)
				parts.append(_scatter_part(rung_mesh, mat, Vector3(0.0, h * (0.14 + float(rung) * 0.18), 0.0)))
		"lantern":
			var body := BoxMesh.new()
			body.size = Vector3(h * 0.52, h * 0.58, h * 0.52)
			parts.append(_scatter_part(body, mat, Vector3(0.0, h * 0.36, 0.0)))
			var cap := BoxMesh.new()
			cap.size = Vector3(h * 0.68, h * 0.12, h * 0.68)
			parts.append(_scatter_part(cap, mat, Vector3(0.0, h * 0.80, 0.0), Vector3.ONE, Vector3(0.0, PI * 0.25, 0.0)))
			var top := BoxMesh.new()
			top.size = Vector3(h * 0.30, h * 0.14, h * 0.30)
			parts.append(_scatter_part(top, mat, Vector3(0.0, h * 0.95, 0.0)))
		_:
			var box := BoxMesh.new()
			box.size = Vector3(h * 0.8, h, h * 0.8)
			parts.append(_scatter_part(box, mat, Vector3(0.0, h * 0.5, 0.0)))
	return parts


static func scatter_mesh(model_id: String) -> ArrayMesh:
	if _scatter_mesh_cache.has(model_id):
		return _scatter_mesh_cache[model_id] as ArrayMesh
	var entry := model_entry(model_id)
	if entry.is_empty():
		_scatter_mesh_cache[model_id] = null
		return null
	var category := str(entry.get("category", ""))
	var mat := _scatter_material(_scatter_role(category), _scatter_tint(category))
	var parts := _build_scatter_parts(model_id, category, mat)
	var mesh := _combine_parts(parts, Transform3D.IDENTITY, Color.WHITE)
	if mesh.get_surface_count() <= 0:
		_scatter_mesh_cache[model_id] = null
		return null
	_scatter_mesh_cache[model_id] = mesh
	return mesh


static func proxy_mesh_for_base(base: ArrayMesh, style: String = "hedge") -> ArrayMesh:
	if base == null or base.get_surface_count() <= 0:
		return null
	var aabb := base.get_aabb()
	var mat: Material = base.surface_get_material(0)
	var size := aabb.size
	var center := aabb.position + size * 0.5
	var parts: Array = []
	if style == "hedge":
		var main_scale := Vector3(maxf(0.5, size.x * 0.98), maxf(0.3, size.y), maxf(0.3, size.z * 0.94))
		parts.append(_scatter_part(_scatter_sphere(8, 4), mat, Vector3(center.x, aabb.position.y + main_scale.y * 0.5, center.z), main_scale))
		var side_scale := Vector3(maxf(0.35, size.x * 0.42), maxf(0.25, size.y * 0.78), maxf(0.25, size.z * 0.9))
		parts.append(_scatter_part(_scatter_sphere(6, 3), mat, Vector3(center.x - size.x * 0.24, aabb.position.y + side_scale.y * 0.5, center.z + size.z * 0.06), side_scale))
		parts.append(_scatter_part(_scatter_sphere(6, 3), mat, Vector3(center.x + size.x * 0.22, aabb.position.y + side_scale.y * 0.5, center.z - size.z * 0.05), side_scale))
	elif style == "conifer":
		var h := maxf(0.8, size.y)
		var radius := maxf(0.25, minf(size.x, size.z) * 0.5)
		var base_y := aabb.position.y
		parts.append(_scatter_part(_scatter_cylinder(radius * 0.09, radius * 0.15, h * 0.34, 5), mat, Vector3(center.x, base_y + h * 0.17, center.z)))
		for level in range(3):
			var lv := float(level)
			var cone_h := h * (0.48 - lv * 0.06)
			var cone_r := radius * (1.0 - lv * 0.24)
			parts.append(_scatter_part(_scatter_cylinder(0.02, cone_r, cone_h, 7), mat, Vector3(center.x, base_y + h * (0.32 + lv * 0.20) + cone_h * 0.5, center.z)))
	elif style == "wall":
		var wall := BoxMesh.new()
		wall.size = Vector3(maxf(0.3, size.x), maxf(0.2, size.y), maxf(0.2, size.z))
		parts.append(_scatter_part(wall, mat, Vector3(center.x, aabb.position.y + wall.size.y * 0.5, center.z)))
	elif style == "fence":
		var fh := maxf(0.4, size.y)
		var fw := maxf(0.5, size.x)
		for side in [-1.0, 1.0]:
			var post := BoxMesh.new()
			post.size = Vector3(maxf(0.08, size.z * 0.45), fh, maxf(0.08, size.z * 0.45))
			parts.append(_scatter_part(post, mat, Vector3(center.x + float(side) * fw * 0.42, aabb.position.y + fh * 0.5, center.z)))
		for rail_y in [0.36, 0.74]:
			var rail := BoxMesh.new()
			rail.size = Vector3(fw, maxf(0.06, fh * 0.08), maxf(0.05, size.z * 0.28))
			parts.append(_scatter_part(rail, mat, Vector3(center.x, aabb.position.y + fh * float(rail_y), center.z)))
	elif style == "pole":
		var ph := maxf(1.0, size.y)
		var pr := maxf(0.04, minf(size.x, size.z) * 0.16)
		parts.append(_scatter_part(_scatter_cylinder(pr * 0.80, pr, ph * 0.94, 6), mat, Vector3(center.x, aabb.position.y + ph * 0.47, center.z)))
		var arm := BoxMesh.new()
		arm.size = Vector3(maxf(1.0, size.x * 1.5), maxf(0.08, ph * 0.018), maxf(0.08, size.z * 0.22))
		parts.append(_scatter_part(arm, mat, Vector3(center.x, aabb.position.y + ph * 0.82, center.z)))
	else:
		parts.append(_scatter_part(_scatter_sphere(6, 3), mat, Vector3(center.x, aabb.position.y + maxf(0.3, size.y) * 0.5, center.z), Vector3(maxf(0.4, size.x), maxf(0.3, size.y), maxf(0.4, size.z))))
	return _combine_parts(parts, Transform3D.IDENTITY, Color.WHITE)
