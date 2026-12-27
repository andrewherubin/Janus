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
static var _resolve_cache: Dictionary = {}


static func reset_cache() -> void:
	_manifest = {}
	_manifest_loaded = false
	_texture_cache.clear()
	_map_set_cache.clear()
	_scene_cache.clear()
	_mesh_cache.clear()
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
